-- Consumables: one bag scanner for the Quick Bar, the buff button's buff food
-- and weapon oil offers, and the Supplies settings.
--
-- Every bag item gets a category (or none):
--   health · mana · food · buffFood · water · healthstone · bandage · scroll · elixir · oil
-- Known vanilla item IDs are matched first (these are classic-era IDs; Forever
-- may add its own, which the tooltip rules below still catch). Anything else is
-- read from its tooltip: what the "Use:" line restores, "Well Fed", the name.
-- Raw meat and fish, crafting materials and the Hearthstone never get a category.
--
-- Nothing here uses an item: the Quick Bar and the buff button are secure
-- buttons, and every use is your click or key press.
local _, ns = ...

local Cons = {}
ns.Consumables = Cons

Cons.CATEGORIES = { "health", "mana", "food", "buffFood", "water", "healthstone", "bandage", "scroll", "elixir", "oil" }
Cons.LABELS = {
    health = "Health Potion", mana = "Mana Potion", food = "Food", buffFood = "Buff Food", water = "Water",
    healthstone = "Healthstone", bandage = "Bandage", scroll = "Scroll", elixir = "Elixir", oil = "Weapon Oil",
}
Cons.ICONS = {
    health = "Interface\\Icons\\INV_Potion_51", mana = "Interface\\Icons\\INV_Potion_76",
    food = "Interface\\Icons\\INV_Misc_Food_15", buffFood = "Interface\\Icons\\INV_Misc_Food_65",
    water = "Interface\\Icons\\INV_Drink_07", healthstone = "Interface\\Icons\\INV_Stone_04",
    bandage = "Interface\\Icons\\INV_Misc_Bandage_15", scroll = "Interface\\Icons\\INV_Scroll_07",
    elixir = "Interface\\Icons\\INV_Potion_45", oil = "Interface\\Icons\\INV_Potion_99",
}

Cons.HEARTHSTONE = 6948
Cons.ARCANE_POWDER = 17020

-- Known items: id -> tier (higher = stronger) per category.
Cons.KNOWN = {
    health = { [118] = 1, [858] = 2, [4596] = 2, [929] = 3, [1710] = 4, [3928] = 5, [18839] = 5, [13446] = 6 },
    mana = { [2455] = 1, [3385] = 2, [3827] = 3, [6149] = 4, [13443] = 5, [18841] = 5, [13444] = 6 },
    healthstone = { [5512] = 1, [19004] = 1, [19005] = 1, [5511] = 2, [19006] = 2, [19007] = 2, [5509] = 3, [19008] = 3,
        [19009] = 3, [5510] = 4, [19010] = 4, [19011] = 4, [9421] = 5, [19012] = 5, [19013] = 5 },
    bandage = { [1251] = 1, [2581] = 2, [3530] = 3, [3531] = 4, [6450] = 5, [6451] = 6, [8544] = 7, [8545] = 8, [14529] = 9, [14530] = 10 },
    scroll = { [955] = 1, [2290] = 2, [4419] = 3, [10308] = 4, [1180] = 1, [1711] = 2, [4422] = 3, [10307] = 4,
        [1181] = 1, [1712] = 2, [4424] = 3, [10306] = 4, [3013] = 1, [1478] = 2, [4421] = 3, [10305] = 4 },
}

-- Weapon items for the buff button. kind: "spell" oils suit a caster's weapon;
-- "sharp" stones bladed weapons, "blunt" stones maces and staves; "lure" a fishing pole.
-- craft = the profession that makes it (for the "you can make more" note).
Cons.WEAPON_ITEMS = {
    [20744] = { kind = "spell", tier = 1, name = "Minor Wizard Oil", craft = "Enchanting" },
    [20746] = { kind = "spell", tier = 3, name = "Lesser Wizard Oil", craft = "Enchanting" },
    [20750] = { kind = "spell", tier = 5, name = "Wizard Oil", craft = "Enchanting" },
    [20749] = { kind = "spell", tier = 7, name = "Brilliant Wizard Oil", craft = "Enchanting" },
    [20745] = { kind = "spell", tier = 0, name = "Minor Mana Oil", craft = "Enchanting" },
    [20747] = { kind = "spell", tier = 2, name = "Lesser Mana Oil", craft = "Enchanting" },
    [20748] = { kind = "spell", tier = 6, name = "Brilliant Mana Oil", craft = "Enchanting" },
    [2862] = { kind = "sharp", tier = 1, craft = "Blacksmithing" }, [2863] = { kind = "sharp", tier = 2, craft = "Blacksmithing" },
    [2871] = { kind = "sharp", tier = 3, craft = "Blacksmithing" }, [7964] = { kind = "sharp", tier = 4, craft = "Blacksmithing" },
    [12404] = { kind = "sharp", tier = 5, craft = "Blacksmithing" }, [18262] = { kind = "sharp", tier = 6, craft = "Blacksmithing" },
    [3239] = { kind = "blunt", tier = 1, craft = "Blacksmithing" }, [3240] = { kind = "blunt", tier = 2, craft = "Blacksmithing" },
    [3241] = { kind = "blunt", tier = 3, craft = "Blacksmithing" }, [7965] = { kind = "blunt", tier = 4, craft = "Blacksmithing" },
    [12643] = { kind = "blunt", tier = 5, craft = "Blacksmithing" },
    [6529] = { kind = "lure", tier = 1 }, [6530] = { kind = "lure", tier = 2 }, [6811] = { kind = "lure", tier = 2 },
    [6532] = { kind = "lure", tier = 3 }, [7307] = { kind = "lure", tier = 3 }, [6533] = { kind = "lure", tier = 4 },
}
-- Weapon subclasses (item class 2) by stone kind; 20 = fishing pole.
Cons.SHARP = { [0] = true, [1] = true, [7] = true, [8] = true, [13] = true, [15] = true }
Cons.BLUNT = { [4] = true, [5] = true, [10] = true }
Cons.FISHING_POLE = 20

-- ---------------------------------------------------------------------------
-- Pure helpers (tested headless)

local function clean(line)
    return tostring(line or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
end
local function num(s) return tonumber((tostring(s or ""):gsub(",", ""))) end

-- Category for one item. info = { id, name, lines, classID }. Returns category or nil.
function Cons.Classify(info)
    local id, name = info.id, info.name or (info.lines and info.lines[1]) or ""
    if id == Cons.HEARTHSTONE or name:find("Hearthstone", 1, true) then return nil end
    for cat, list in pairs(Cons.KNOWN) do
        if id and list[id] then return cat end
    end
    local w = id and Cons.WEAPON_ITEMS[id]
    if w then return w.kind ~= "lure" and "oil" or nil end
    if name:find("^Raw ") then return nil end
    if info.classID ~= nil and info.classID ~= 0 then return nil end -- consumables only (no trade goods, quest items)
    local conjured, wellFed, water, food, heal, mana, bandage, applied = false, false, false, false, false, false, false, false
    for _, line in ipairs(info.lines or {}) do
        local t = clean(line)
        if t == "conjured item" then conjured = true end
        if t:find("well fed", 1, true) then wellFed = true end
        if t:find("^use: restores [%d%.,]+ mana over") or t:find("^use: restores [%d%.,]+ health and [%d%.,]+ mana over") then water = true end
        if t:find("^use: restores [%d%.,]+ health over") then food = true end
        if t:find("^use: restores [%d%.,]+ to [%d%.,]+ health") then heal = true end
        if t:find("^use: restores [%d%.,]+ to [%d%.,]+ mana") then mana = true end
        if t:find("^use: heals [%d%.,]+ damage over") then bandage = true end
        if t:find("applied to a [%a%s]*weapon") or t:find("^use: when applied to") then applied = true end
    end
    if wellFed then return "buffFood" end
    if water then return "water" end
    if food then return "food" end
    if heal then return (conjured or name:find("Healthstone", 1, true)) and "healthstone" or "health" end
    if mana then return (not conjured) and "mana" or nil end -- conjured mana gems belong to the Conjure button
    if bandage then return "bandage" end
    if name:find("^Scroll of ") then return "scroll" end
    if name:find("Elixir", 1, true) or name:find("Flask", 1, true) then return "elixir" end
    if applied or name:find("Oil$") or name:find("Sharpening Stone", 1, true) or name:find("Weightstone", 1, true) then return "oil" end
    return nil
end

-- Biggest number in the "Use:" line (what it restores), for comparing unknown items.
function Cons.Amount(lines)
    local best
    for _, line in ipairs(lines or {}) do
        local t = clean(line)
        if t:find("^use:") then
            for n in t:gmatch("([%d,]+)") do
                local v = num(n)
                if v and (not best or v > best) then best = v end
            end
        end
    end
    return best
end

-- Well Fed effects in a buff food tooltip: { stats = { key = value }, xp = percent }.
Cons.STAT_WORDS = {
    { key = "spell", words = { "damage and healing done by magical spells", "spell damage", "spell power" } },
    { key = "healing", words = { "healing" } },
    { key = "mp5", words = { "mana every 5 seconds", "mana per 5", "mana every five seconds" } },
    { key = "ap", words = { "attack power" } },
    { key = "crit", words = { "critical strike" } },
    { key = "fishing", words = { "fishing" } },
    { key = "Stamina", words = { "stamina" } }, { key = "Spirit", words = { "spirit" } },
    { key = "Intellect", words = { "intellect" } }, { key = "Agility", words = { "agility" } },
    { key = "Strength", words = { "strength" } },
}
function Cons.ParseWellFed(lines)
    local stats, xp = {}, nil
    for _, line in ipairs(lines or {}) do
        local t = clean(line)
        local x = t:match("(%d+)%%[^%d]-experience") or t:match("experience[^%d]-(%d+)%%")
        if x then xp = math.max(xp or 0, num(x)) end
        if t:find("well fed", 1, true) or t:find("^use:") then
            -- "6 stamina and spirit": the same number for both stats.
            local n, a, b = t:match("(%d+) (%a+) and (%a+)")
            for _, sw in ipairs(Cons.STAT_WORDS) do
                for _, word in ipairs(sw.words) do
                    local v = t:match("(%d+) " .. word) or t:match(word .. "[%a%s]-by up to (%d+)") or t:match(word .. "[%a%s]-by (%d+)")
                    if not v and n and (a == word or b == word) then v = n end
                    if v then stats[sw.key] = math.max(stats[sw.key] or 0, num(v)) end
                end
            end
        end
    end
    return { stats = stats, xp = xp }
end

-- Stat orders for scoring buff food. The Mage's specs are all caster DPS.
Cons.PROFILES = {
    dps = { "spell", "Intellect", "crit", "Spirit", "mp5", "Stamina" },
    healer = { "healing", "mp5", "Spirit", "Intellect", "Stamina" },
    tank = { "Stamina", "Agility", "Strength", "Spirit" },
    fishing = { "fishing" },
}
Cons.PROFILE_LABELS = { auto = "Automatic", tank = "Tank", dps = "DPS", healer = "Healer", fishing = "Fishing" }
Cons.PROFILE_ORDER = { "auto", "tank", "dps", "healer", "fishing" }
Cons.STAT_LABELS = { spell = "Spell damage", healing = "Healing", mp5 = "Mana per 5", ap = "Attack power", crit = "Crit",
    fishing = "Fishing", Stamina = "Stamina", Spirit = "Spirit", Intellect = "Intellect", Agility = "Agility", Strength = "Strength" }

-- Default stat order for the buff button's food (Settings can reorder it).
function Cons.DefaultStatOrder(spec)
    if spec == "Arcane" then return { "Intellect", "spell", "Spirit", "mp5", "crit", "Stamina" } end
    return { "spell", "Intellect", "crit", "Spirit", "mp5", "Stamina" }
end

function Cons.ProfileOrder(profile, spec)
    if profile == nil or profile == "auto" then return Cons.DefaultStatOrder(spec) end
    return Cons.PROFILES[profile] or Cons.DefaultStatOrder(spec)
end

-- Score a parsed Well Fed effect against a stat order (earlier stats weigh more).
function Cons.FoodScore(effect, order)
    local score, n = 0, #order
    for i, key in ipairs(order) do
        local v = effect.stats[key]
        if v then score = score + v * (n - i + 1) ^ 2 end
    end
    return score
end

-- Is entry a better pick than other within one category? (strength, then stacks)
function Cons.Better(a, b, smartStacks)
    if a.tier and b.tier and a.tier ~= b.tier then return a.tier > b.tier end
    if (a.minLevel or 0) ~= (b.minLevel or 0) then return (a.minLevel or 0) > (b.minLevel or 0) end
    if (a.itemLevel or 0) ~= (b.itemLevel or 0) then return (a.itemLevel or 0) > (b.itemLevel or 0) end
    if (a.amount or 0) ~= (b.amount or 0) then return (a.amount or 0) > (b.amount or 0) end
    if (a.count or 0) ~= (b.count or 0) then
        if smartStacks then return (a.count or 0) < (b.count or 0) end -- use the smallest stack up first
        return (a.count or 0) > (b.count or 0)
    end
    return (a.bag * 100 + a.slot) < (b.bag * 100 + b.slot)
end

-- Best usable entry from a list (entries at or below level).
function Cons.BestOf(list, level, smartStacks)
    local best
    for _, e in ipairs(list or {}) do
        if (not level or not e.minLevel or e.minLevel <= level) and (not best or Cons.Better(e, best, smartStacks)) then best = e end
    end
    return best
end

-- Buff food pick: favorites first, then (leveling + xpFood) experience food by
-- biggest %, then stat score. Returns entry or nil.
function Cons.BestFood(list, opts)
    local fav, xpBest, statBest, sBest
    for _, e in ipairs(list or {}) do
        if not opts.level or not e.minLevel or e.minLevel <= opts.level then
            if opts.favorites and opts.favorites[e.itemID] and (not fav or Cons.Better(e, fav, opts.smartStacks)) then fav = e end
            local eff = e.effect or { stats = {} }
            if opts.xpFood and eff.xp and (not xpBest or eff.xp > xpBest.effect.xp) then xpBest = e end
            local s = Cons.FoodScore(eff, opts.order)
            if s > 0 and (not statBest or s > sBest or (s == sBest and Cons.Better(e, statBest, opts.smartStacks))) then statBest, sBest = e, s end
        end
    end
    return fav or xpBest or statBest
end

-- Best weapon item for a weapon. weapon = { subclass }; items = entries with .weapon (WEAPON_ITEMS row or tooltip guess).
function Cons.BestWeaponItem(items, weapon, opts)
    opts = opts or {}
    local best
    for _, e in ipairs(items or {}) do
        local w = e.weapon
        local fits
        if weapon.subclass == Cons.FISHING_POLE then fits = w.kind == "lure" and opts.lures ~= false
        else
            fits = w.kind == "spell" or (w.kind == "sharp" and Cons.SHARP[weapon.subclass]) or (w.kind == "blunt" and Cons.BLUNT[weapon.subclass])
        end
        if fits and (not opts.level or not e.minLevel or e.minLevel <= opts.level) then
            -- Spell oils beat stones for a caster; then tier.
            local rank = (w.kind == "spell" and 100 or 0) + (w.tier or 0)
            if not best or rank > best.rank then best = { entry = e, rank = rank } end
        end
    end
    return best and best.entry
end

-- ---------------------------------------------------------------------------
-- Client: bag scan (queued; one pass per burst of bag events)

local function safe(fn, ...)
    local ok, a, b, c, d, e, f, g = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g end
    return nil
end

local cache = {} -- itemID -> { cat = string|false, ... } (false = not a consumable)
local scan = { items = {}, byCat = {}, weapon = {}, at = 0 }

function Cons.ClearCache() cache = {} end

local function itemInfo(itemID, link)
    local c = cache[itemID]
    if c then return c end
    local lines = ns.Stats.LinesForLink(link)
    if not lines or #lines < 1 then return nil end -- tooltip not cached yet: next scan
    local getInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
    local name, _, _, itemLevel, minLevel = nil, nil, nil, nil, nil
    if getInfo then
        local n, _, _, il, ml = safe(getInfo, link)
        name, itemLevel, minLevel = n, il, ml
    end
    local classID
    if C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, _, _, cid = safe(C_Item.GetItemInfoInstant, link)
        classID = cid
    end
    if type(name) ~= "string" or name == "Item" then name = lines[1] end
    local cat = Cons.Classify({ id = itemID, name = name, lines = lines, classID = classID })
    c = { cat = cat or false, name = name, itemLevel = type(itemLevel) == "number" and itemLevel or nil,
        minLevel = type(minLevel) == "number" and minLevel or nil, amount = Cons.Amount(lines) }
    for k, list in pairs(Cons.KNOWN) do if list[itemID] then c.tier = list[itemID] end end
    if cat == "buffFood" then c.effect = Cons.ParseWellFed(lines) end
    local w = Cons.WEAPON_ITEMS[itemID]
    if w then c.weapon, c.tier = w, w.tier
    elseif cat == "oil" then
        local lname = tostring(name):lower()
        c.weapon = { kind = lname:find("wizard") and "spell" or (lname:find("mana oil") and "spell")
            or (lname:find("weightstone") and "blunt") or (lname:find("sharpening") and "sharp") or "spell", tier = 0 }
    end
    cache[itemID] = c
    return c
end

-- Scan the bags now. Returns the scan table { items, byCat, weapon }.
function Cons.Scan()
    local items, byCat, weapon = {}, {}, {}
    for _, cat in ipairs(Cons.CATEGORIES) do byCat[cat] = {} end
    if C_Container then
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            local n = safe(C_Container.GetContainerNumSlots, bag) or 0
            for slot = 1, n do
                local info = safe(C_Container.GetContainerItemInfo, bag, slot)
                if info and info.hyperlink and info.itemID then
                    local c = itemInfo(info.itemID, info.hyperlink)
                    if c and (c.cat or c.weapon) then
                        local e = { bag = bag, slot = slot, itemID = info.itemID, link = info.hyperlink, count = info.stackCount or 1,
                            cat = c.cat or nil, name = c.name, minLevel = c.minLevel, itemLevel = c.itemLevel, tier = c.tier,
                            amount = c.amount, effect = c.effect, weapon = c.weapon }
                        table.insert(items, e)
                        if e.cat then table.insert(byCat[e.cat], e) end
                        if e.weapon then table.insert(weapon, e) end
                    end
                end
            end
        end
    end
    scan = { items = items, byCat = byCat, weapon = weapon, at = GetTime() }
    ns.Fire("CONSUMABLES_SCANNED")
    return scan
end

function Cons.Last() return scan end

local pending
function Cons.QueueScan()
    if pending then return end
    pending = true
    C_Timer.After(0.4, function()
        pending = false
        pcall(Cons.Scan)
    end)
end

-- Total count in a category.
function Cons.Count(cat)
    local n = 0
    for _, e in ipairs(scan.byCat[cat] or {}) do n = n + (e.count or 0) end
    return n
end

local function quickCfg() return ns.db.char.quickBar end

-- What the Quick Bar shows for a category.
function Cons.BestFor(cat)
    local q = quickCfg()
    local level = UnitLevel("player")
    if cat == "buffFood" then
        return Cons.BestFood(scan.byCat.buffFood, { level = level, favorites = q.favorites, smartStacks = q.smartStacks,
            order = Cons.ProfileOrder(q.profile, ns.DB.ActiveSpec()), xpFood = false })
            or Cons.BestOf(scan.byCat.buffFood, level, q.smartStacks)
    end
    return Cons.BestOf(scan.byCat[cat], level, q.smartStacks)
end

-- The buff button's food pick (its own stat order and the XP-food rule).
function Cons.BuffFoodPick()
    local b = ns.db.char.buffs
    local level = UnitLevel("player") or 1
    local maxLevel = (ns.Data.Meta and ns.Data.Meta.max_level) or 60
    return Cons.BestFood(scan.byCat.buffFood, { level = level, favorites = ns.db.char.quickBar.favorites,
        smartStacks = ns.db.char.quickBar.smartStacks, order = b.statOrder or Cons.DefaultStatOrder(ns.DB.ActiveSpec()),
        xpFood = b.xpFood and level < maxLevel })
end
