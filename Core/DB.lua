-- SavedVariables and the dual-spec-ready profile model.
--
-- ParzellesAddonDB      (account)        minimap, read "What's changed" ids, global toggles
-- ParzellesAddonCharDB  (per character)  two spec profiles A/B + active pointer, reminders,
--                                      mage bar, buffs, supplies, Quick Bar
--
-- Schema history (DB.Migrate): 1 = v0.1.x; 2 = v0.2.0 (buff queue, supplies,
-- Quick Bar; the Learn tab is gone); 3 = v0.2.2 (ordinary trades stay empty:
-- share.autoFill switched off once, Tim's call after testing v0.2.1). Migrations only add or move keys: they
-- never delete or reset what's saved.
--
-- Every spec-aware feature asks ns.DB.ActiveSpec(); switching profile (manually
-- now, automatically later via Core/DualSpec.lua) re-fires "SPEC_CHANGED".
local _, ns = ...

local DB = {}
ns.DB = DB

DB.SCHEMA = 3
DB.PROFILE_IDS = { "A", "B" }

local function deepDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then target[k] = {} end
            deepDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end
DB.deepDefaults = deepDefaults

function DB.NewProfile()
    return {
        spec = nil,               -- "Arcane" | "Fire" | "Frost"; nil until picked
        levelingWeights = nil,    -- nil = spec default (see Modules/Stats.lua)
        weights = {},             -- per-stat overrides of the derived weights
        rotationContext = "solo", -- "solo" | "dungeon" | "raid"
    }
end

DB.accountDefaults = {
    schema = DB.SCHEMA,
    minimap = { angle = 215, hide = false },
    changesRead = {},
    tooltip = { enabled = true, showStats = true },
    bags = { highlight = true, toast = true },
    percentScale = 10, -- points per 1% hit/crit: addon assumption, editable, flagged in-game
    debug = false,
    -- Trade partner class by name (filled from group, target, guild, friends),
    -- for players whose class the trade window doesn't give us.
    classCache = {},
}

-- Hand out per-class amounts (0 = none of that kind). Defaults only: the
-- flat share.water / share.food stay as the fallback when the class is unknown.
DB.CLASS_RULES = {
    PRIEST = { water = 60, food = 20 },
    MAGE = { water = 40, food = 20 }, WARLOCK = { water = 40, food = 20 }, DRUID = { water = 40, food = 20 },
    PALADIN = { water = 40, food = 20 }, SHAMAN = { water = 40, food = 20 },
    HUNTER = { water = 20, food = 40 },
    WARRIOR = { water = 0, food = 40 }, ROGUE = { water = 0, food = 40 },
}

DB.charDefaults = {
    schema = DB.SCHEMA,
    active = "A",
    profiles = {},
    autoSwitch = true, -- follow the active talent spec (Core/DualSpec.lua): group 1 = A, group 2 = B
    reminders = {
        enabled = true, intellect = true, armor = true, iceBarrier = true,
        conjured = true, reagents = true, reagentMin = 5, wand = true, dampen = true,
    },
    rotation = { enabled = true, showInCombatOnly = false, scale = 1, point = nil },
    summary = { enabled = true },
    -- Conjure button: stock targets are per character (Settings > Conjure button).
    conjure = { enabled = true, point = nil, key = nil, water = 20, food = 20, gem = 1, loginNudge = true },
    -- Refresh button (v0.2.4): left eat, right drink, middle / key both.
    refresh = { enabled = true, key = nil },
    -- The buff button keeps v0.1's "intellect" keys: enabled = show the button,
    -- key = its key binding, brilliance / brillianceMin = the group version.
    intellect = { enabled = true, key = nil, brilliance = true, brillianceMin = 3 },
    buffs = {
        others = true,      -- buff other players (out of combat)
        warn = 60,          -- seconds left that count as "about to expire" (30 / 60 / 120)
        sound = true,       -- sound when one of my own buffs drops
        hideIdle = true,    -- hide the button when nothing needs doing (bar unlocked shows it)
        armor = "auto",     -- "auto" | "Frost Armor" | "Ice Armor" | "Mage Armor"
        watch = { intellect = true, armor = true, iceBarrier = true, amplify = false, dampen = false },
        food = true,        -- offer buff food when Well Fed is missing
        xpFood = true,      -- while leveling, experience food beats stat food
        statOrder = nil,    -- nil = the spec default (Modules/Consumables.lua)
        weapon = true,      -- weapon oils / stones
        lures = true,       -- fishing lures on a fishing pole
        craftNote = true,   -- "you can make more" when a crafted one runs out
        campDing = true,    -- sound + chat line when Camp Benefits lands
    },
    -- Refreshments trade (right-click a player) opens a trade that fills itself.
    -- autoFill: also fill every ordinary trade (off since v0.2.2: they stay empty).
    -- button: the mage bar's Hand out button (off since v0.2.1).
    share = { enabled = true, button = false, water = 20, food = 20, announce = false,
        message = "Water's up! Open a trade with me and I'll fill it.",
        autoFill = false, useClassRules = true, classRules = DB.CLASS_RULES },
    mageBar = { point = nil, locked = true },
    -- Compact Conjure Water / Conjure Food control (off by default: the mage bar's Conjure button covers it).
    supply = { enabled = false, locked = true, scale = 1, badges = true, point = nil },
    quickBar = {
        enabled = true, locked = true, vertical = false, collapsed = false, scale = 1, point = nil,
        keepEmpty = false, smartStacks = true, profile = "auto", favorites = {},
        show = { health = true, mana = true, food = true, buffFood = true, water = true, healthstone = true,
            bandage = true, scroll = true, elixir = true, oil = true },
    },
    cc = { enabled = true },
    travelBar = { shown = false, point = nil },
    window = { tab = "overview" },
    lastLevel = nil,
}

-- Forward migrations, run after the defaults are filled. Additive only.
function DB.Migrate(account, char)
    if (char.schema or 1) < 2 then
        -- v0.2.0: the Learn tab is gone. char.learn stays saved (a downgrade still works).
        if char.window and char.window.tab == "learn" then char.window.tab = "home" end
        char.schema = 2
    end
    if char.schema < 3 then
        -- v0.2.2: ordinary trades stay empty; "Refreshments trade" on the right-click
        -- menu fills. v0.2.0/v0.2.1 saved autoFill = true by default, so reset it once.
        if type(char.share) == "table" then char.share.autoFill = false end
        char.schema = 3
    end
    if (account.schema or 1) < 2 then account.schema = 2 end
end

-- Wire up (or create) the saved tables. Pure function of its inputs so tests can
-- drive it without a client.
function DB.Init(account, char)
    account = deepDefaults(account or {}, DB.accountDefaults)
    char = deepDefaults(char or {}, DB.charDefaults)
    for _, id in ipairs(DB.PROFILE_IDS) do
        char.profiles[id] = deepDefaults(char.profiles[id] or {}, DB.NewProfile())
    end
    if not char.profiles[char.active] then char.active = "A" end
    DB.Migrate(account, char)
    DB.global, DB.char = account, char
    ns.db = { global = account, char = char }
    return account, char
end

function DB.Profile(id)
    return DB.char.profiles[id or DB.char.active]
end

function DB.ActiveId()
    return DB.char.active
end

function DB.ActiveSpec()
    local p = DB.Profile()
    return p and p.spec
end

function DB.HasChosenSpec()
    return DB.ActiveSpec() ~= nil
end

function DB.SetSpec(spec, id)
    assert(ns.Specs[spec], "unknown spec " .. tostring(spec))
    local p = DB.Profile(id)
    local changed = p.spec ~= spec
    p.spec = spec
    if changed and (id == nil or id == DB.char.active) then ns.Fire("SPEC_CHANGED", spec) end
end

function DB.SwitchProfile(id)
    if not DB.char.profiles[id] or DB.char.active == id then return false end
    DB.char.active = id
    ns.Fire("SPEC_CHANGED", DB.ActiveSpec())
    return true
end

function DB.OtherProfileId()
    return DB.char.active == "A" and "B" or "A"
end
