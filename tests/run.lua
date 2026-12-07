-- Headless tests. Run from the repo root:  lua5.1 tests/run.lua
package.path = "./tests/?.lua;" .. package.path
local M = require("wow_mock")
M.Install()
local S = M.state

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1 io.stderr:write("FAIL " .. name .. ": " .. tostring(err) .. "\n") end
end
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
local function near(a, b, msg) if math.abs(a - b) > 1e-6 then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end
local function truthy(v, msg) if not v then error(msg or "expected truthy", 2) end end
local function textHas(pattern)
    for _, t in ipairs(M.texts) do if t:find(pattern, 1, true) then return true end end
    return false
end

local ns = M.LoadAddon("ParzellesAddon_Forever.toc", ".")

-- Mark a spell as known by name (by research ID when there is one, else by name).
local function know(name)
    local id = ns.Rotation.SpellId(name)
    if id then S.known[id] = true end
    S.knownNames[name] = true
end
local function forget()
    S.known, S.knownNames = {}, {}
end

local function renderAll(label)
    for _, key in ipairs(ns.PanelOrder) do
        M.texts = {}
        ns.UI.Open(key)
        for _, t in ipairs(M.texts) do
            if t:find("This panel hit an error", 1, true) then error(label .. "/" .. key .. ": " .. t) end
        end
    end
end

local SUBS = {
    leveling = { "Path", "Zones & dungeons", "Trainer", "Class quests", "Riding & gold", "Portals & teleports" },
    gear = { "For my level", "Best overall", "By bracket", "Consumables", "Weights" },
    settings = { "General", "Mage buttons", "Supplies", "Tooltips & bags", "Reminders", "About the data", "About" },
    rotation = { "Solo", "Dungeon", "Raid", "Crowd control", "Mana" },
}
local function renderSubs(label)
    for key, list in pairs(SUBS) do
        for _, sub in ipairs(list) do
            M.texts = {}
            ns.UI.Open(key, sub)
            for _, t in ipairs(M.texts) do
                if t:find("This panel hit an error", 1, true) then error(label .. "/" .. key .. "/" .. sub .. ": " .. t) end
            end
        end
    end
    ns.UI.Open("rotation", "Solo")
end

test("toc files match between plain and _Forever", function()
    local a, b = io.open("ParzellesAddon.toc"):read("*a"), io.open("ParzellesAddon_Forever.toc"):read("*a")
    eq(a, b)
    truthy(a:find("## Interface: 16001", 1, true), "interface")
    truthy(a:find("## X-Website: https://github.com/ninepointlabs/parzelles-addon", 1, true), "website")
    truthy(a:find("## Title: Parzelle's Addon", 1, true), "title")
    truthy(a:find("## SavedVariables: ParzellesAddonDB", 1, true), "saved variables")
end)

test("generated data present", function()
    truthy(#ns.Data.Spells >= 30, "spells")
    for _, spec in ipairs(ns.SPEC_ORDER) do
        truthy(ns.Data.Play and ns.Data.Play.rotation and ns.Data.Play.rotation[spec] and ns.Data.Play.rotation[spec].solo, "rotation " .. spec)
        truthy(ns.Data.StatPriority[spec], "stat priority " .. spec)
    end
    eq(ns.Data.Meta.toc_interface, 16001)
    truthy(ns.Rotation.SpellId("Frostbolt"), "Frostbolt id")
    truthy(ns.Rotation.SpellId("Polymorph"), "Polymorph id")
end)

-- Login: Parzelle, level 8, no talents, no spec.
S.level = 8
M.Fire("ADDON_LOADED", "ParzellesAddon")
M.Fire("PLAYER_LOGIN")
M.RunTimers()

test("login creates profile A/B with no spec", function()
    truthy(ns.db and ns.db.char.profiles.A and ns.db.char.profiles.B)
    eq(ns.DB.ActiveSpec(), nil)
    truthy(SlashCmdList.PARZELLESADDON, "slash")
    eq(SLASH_PARZELLESADDON1, "/parzelle")
    eq(SLASH_PARZELLESADDON2, "/mage")
    eq(ns.isMage, true)
    eq(ns.Progress.PlayerRace(), "Skyborne")
end)

test("level 8, no talents, no spec: every screen renders and the picker recommends a leveling spec", function()
    S.level = 8
    renderAll("no spec")
    renderSubs("no spec")
    M.texts = {}
    ns.UI.ShowPicker()
    truthy(textHas("talents start at 10"), "picker explains no talents yet")
    truthy(textHas("recommended for leveling"), "recommended badge")
    truthy(textHas(ns.RECOMMENDED_LEVELING_SPEC .. " (safest)"))
    M.texts = {}
    ns.UI.Open("home")
    truthy(textHas("No talents yet"), "home nudge")
    M.texts = {}
    ns.UI.Open("talents")
    truthy(textHas("Pick a spec first"))
end)

test("dual-spec ready profiles", function()
    local fired = 0
    ns.On("SPEC_CHANGED", function() fired = fired + 1 end)
    ns.DB.SetSpec("Frost")
    ns.DB.SetSpec("Fire", "B")
    eq(ns.DB.ActiveSpec(), "Frost")
    truthy(ns.DB.SwitchProfile("B"))
    eq(ns.DB.ActiveSpec(), "Fire")
    eq(ns.DB.SwitchProfile("B"), false)
    ns.DB.SwitchProfile("A")
    eq(fired, 3, "SPEC_CHANGED fires on active changes only")
    truthy(M.events.ACTIVE_TALENT_GROUP_CHANGED, "dual-spec event registered")
    eq(ns.db.char.autoSwitch, true)
    S.numSpecGroups, S.specGroup = 2, 2
    eq(ns.DualSpec.HasDualSpec(), true)
    M.Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    eq(ns.DB.ActiveId(), "B")
    eq(ns.DB.ActiveSpec(), "Fire")
    S.specGroup = 1
    M.Fire("ACTIVE_TALENT_GROUP_CHANGED", 1, 2)
    eq(ns.DB.ActiveId(), "A")
    ns.db.char.autoSwitch = false
    M.Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    eq(ns.DB.ActiveId(), "A", "no switch when disabled")
    ns.db.char.autoSwitch = true
    S.specGroup = 2
    truthy(ns.DualSpec.Sync(), "sync to active group")
    eq(ns.DB.ActiveId(), "B")
    S.specGroup = 1
    ns.DualSpec.Sync()
    S.numSpecGroups = 1
end)

test("DB.Init keeps saved values and fills defaults", function()
    local acc, ch = ns.DB.Init({ percentScale = 14 }, { active = "B", profiles = { B = { spec = "Arcane" } } })
    eq(acc.percentScale, 14)
    eq(ch.active, "B")
    eq(ch.profiles.B.spec, "Arcane")
    eq(ch.profiles.A.rotationContext, "solo")
    eq(ch.conjure.water, 20)
    eq(ch.conjure.key, nil, "no key bound by default")
    ns.DB.Init(ParzellesAddonDB, ParzellesAddonCharDB)
end)

test("DB migration v1 -> v2 keeps every saved value, fills new keys, leaves learn alone", function()
    local acc = { schema = 1, minimap = { angle = 90, hide = true }, percentScale = 12, changesRead = { a = true } }
    local ch = {
        schema = 1, active = "B", profiles = { A = { spec = "Frost" }, B = { spec = "Arcane" } },
        reminders = { enabled = false, intellect = false, armor = true },
        learn = { hints = false, seenSpells = { Frostbolt = true }, readLessons = { l1 = true } },
        conjure = { enabled = true, water = 35, food = 15, gem = 0, key = "SHIFT-F", point = { "CENTER", "CENTER", 10, 20 } },
        intellect = { enabled = true, key = "ALT-B", brilliance = false, brillianceMin = 4 },
        share = { water = 10, food = 5, autoOffer = false, announce = true },
        mageBar = { point = { "TOP", "TOP", 0, -100 } },
        window = { tab = "learn" },
    }
    acc, ch = ns.DB.Init(acc, ch)
    eq(ch.schema, 3); eq(acc.schema, 2)
    eq(acc.minimap.angle, 90); eq(acc.minimap.hide, true); eq(acc.percentScale, 12); eq(acc.changesRead.a, true)
    eq(ch.active, "B"); eq(ch.profiles.A.spec, "Frost"); eq(ch.profiles.B.spec, "Arcane")
    eq(ch.reminders.enabled, false); eq(ch.reminders.intellect, false)
    eq(ch.learn.hints, false); eq(ch.learn.seenSpells.Frostbolt, true); eq(ch.learn.readLessons.l1, true, "learn kept for downgrades")
    eq(ch.conjure.water, 35); eq(ch.conjure.food, 15); eq(ch.conjure.gem, 0, "targets not rewritten to 200/80")
    eq(ch.conjure.key, "SHIFT-F"); eq(ch.conjure.point[3], 10)
    eq(ch.intellect.key, "ALT-B", "buff button keeps the Intellect key"); eq(ch.intellect.brilliance, false); eq(ch.intellect.brillianceMin, 4)
    eq(ch.share.water, 10); eq(ch.share.food, 5); eq(ch.share.autoOffer, false); eq(ch.share.announce, true)
    eq(ch.mageBar.point[1], "TOP"); eq(ch.mageBar.locked, true)
    eq(ch.window.tab, "home", "a saved Learn tab opens Home")
    -- new keys
    eq(ch.share.autoFill, false, "ordinary trades stay empty (v0.2.2)"); eq(ch.share.useClassRules, true)
    eq(ch.share.classRules.PRIEST.water, 60); eq(ch.share.classRules.WARRIOR.water, 0); eq(ch.share.classRules.HUNTER.food, 40)
    truthy(ch.share.classRules ~= ns.DB.CLASS_RULES and ch.share.classRules.PRIEST ~= ns.DB.CLASS_RULES.PRIEST, "a copy, not the defaults table")
    eq(ch.buffs.others, true); eq(ch.buffs.warn, 60); eq(ch.buffs.watch.amplify, false); eq(ch.buffs.watch.dampen, false)
    eq(ch.buffs.watch.iceBarrier, true); eq(ch.buffs.campDing, true); eq(ch.buffs.sound, true)
    eq(ch.quickBar.enabled, true); eq(ch.quickBar.smartStacks, true); eq(ch.quickBar.show.oil, true)
    eq(ch.supply.enabled, false)
    eq(type(acc.classCache), "table")
    -- running again changes nothing
    ch.share.classRules.PRIEST.water = 80
    acc, ch = ns.DB.Init(acc, ch)
    eq(ch.share.classRules.PRIEST.water, 80, "edited rule kept")
    -- v0.2.0/v0.2.1 saved autoFill = true by default: switched off once (schema 3), then the player's choice sticks
    local _, c2 = ns.DB.Init({}, { schema = 2, share = { autoFill = true, water = 7 } })
    eq(c2.schema, 3); eq(c2.share.autoFill, false, "ordinary trades stay empty after the update"); eq(c2.share.water, 7)
    c2.share.autoFill = true
    _, c2 = ns.DB.Init({}, c2)
    eq(c2.share.autoFill, true, "turning it back on sticks")
    ns.DB.Init(ParzellesAddonDB, ParzellesAddonCharDB)
end)

test("stat parsing and per-spec school damage", function()
    local raw = ns.Stats.ParseLines({
        "Robe of Testing", "+7 Intellect", "+5 Spirit", "+4 Stamina",
        "Equip: Increases damage and healing done by magical spells and effects by up to 12.",
        "Equip: Improves your chance to get a critical strike with spells by 1%.",
        "Equip: Improves your chance to hit with spells by 2%.",
        "Equip: Restores 3 mana per 5 sec.",
        "Equip: Increases damage done by Fire spells and effects by up to 6.",
        "Equip: Increases damage done by Frost spells and effects by up to 9.",
        "(2) Set: +10 Intellect", "Use: Restores 375 mana.",
        "|cff00ff00Equip: Increases damage done by magical spells and effects by up to 4.|r",
        "Equip: Increases healing done by magical spells and effects by up to 20.",
    })
    eq(raw.INT, 7); eq(raw.SPI, 5); eq(raw.STA, 4); eq(raw.SPELL_POWER, 12)
    eq(raw.SPELL_CRIT, 1); eq(raw.SPELL_HIT, 2); eq(raw.MP5, 3); eq(raw.FIRE_DAMAGE, 6); eq(raw.FROST_DAMAGE, 9); eq(raw.SPELL_DAMAGE, 4)
    local fire = ns.Stats.Derive(raw, "Fire")
    eq(fire.DAMAGE, 12 + 4 + 6, "fire counts fire damage"); eq(fire.OFF_SCHOOL, 9)
    local frost = ns.Stats.Derive(raw, "Frost")
    eq(frost.DAMAGE, 12 + 4 + 9); eq(frost.OFF_SCHOOL, 6)
    eq(ns.Stats.Derive(raw, "Arcane").DAMAGE, 16, "healing power doesn't count for a mage")
    eq(ns.Stats.ParseLines({ "x", "(16.5 damage per second)" }).WAND_DPS, 16.5)
end)

test("weights derive from priority order", function()
    for _, spec in ipairs(ns.SPEC_ORDER) do
        local prio = ns.Data.StatPriority[spec]
        local w = ns.Stats.Weights(spec, 10)
        local n = #prio.keys
        for r, k in ipairs(prio.keys) do
            local expect = (n - r + 1) / n
            if ns.Stats.PERCENT_KEYS[k] then expect = expect * 10 end
            near(w[k], expect, spec .. " " .. k)
        end
        eq(ns.Stats.WeightSetName(spec, 30, {}), spec)
    end
end)

-- Item fixtures
local NEW, OLD, RING1, RING2, PLATE, SWORD = "item:1001", "item:1002", "item:1003", "item:1004", "item:1005", "item:1007"
S.itemInfo[1001] = { equipLoc = "INVTYPE_CHEST", classID = 4, subclassID = 1 }
S.itemInfo[1002] = { equipLoc = "INVTYPE_ROBE", classID = 4, subclassID = 1 }
S.itemInfo[1003] = { equipLoc = "INVTYPE_FINGER", classID = 4, subclassID = 0 }
S.itemInfo[1004] = { equipLoc = "INVTYPE_FINGER", classID = 4, subclassID = 0 }
S.itemInfo[1005] = { equipLoc = "INVTYPE_CHEST", classID = 4, subclassID = 4 }
S.itemInfo[1007] = { equipLoc = "INVTYPE_WEAPON", classID = 2, subclassID = 7 }
S.itemLines[NEW] = { "New", "+10 Intellect", "Equip: Increases damage done by Frost spells and effects by up to 12." }
S.itemLines[OLD] = { "Old", "+10 Intellect", "+10 Spirit" }
S.itemLines[RING1] = { "R1", "+3 Intellect" }
S.itemLines[RING2] = { "R2", "+8 Intellect" }
S.itemLines[PLATE] = { "Plate", "+20 Stamina" }
S.itemLines[SWORD] = { "Sword", "+5 Intellect" }
S.equipped[5] = OLD
S.equipped[11] = RING1
S.equipped[12] = RING2

test("compare: school matters, plate unusable, swords usable", function()
    ns.Stats.ClearCache()
    local frost = ns.Stats.Compare(NEW, "Frost", 30, {}, 10)
    truthy(frost.delta > 0, "frost robe is a frost upgrade")
    local fire = ns.Stats.Compare(NEW, "Fire", 30, {}, 10)
    truthy(fire.delta < frost.delta, "worth less to fire")
    eq(ns.Stats.Compare(PLATE, "Frost", 30, {}, 10).unusable, true)
    truthy(not ns.Stats.Compare(SWORD, "Frost", 30, {}, 10).unusable, "mages use one-hand swords")
end)

test("compare: rings replace the weaker ring", function()
    eq(ns.Stats.Compare(OLD, "Frost", 30, {}, 10).isEquipped, true)
    S.itemInfo[1006] = { equipLoc = "INVTYPE_FINGER", classID = 4, subclassID = 0 }
    S.itemLines["item:1006"] = { "R3", "+5 Intellect" }
    local res = ns.Stats.Compare("item:1006", "Frost", 30, {}, 10)
    eq(res.against.slot, 11, "compares to weaker ring")
    truthy(res.delta > 0)
end)

test("tooltip lines", function()
    local all = table.concat(ns.Tooltip.LinesFor(NEW, "Frost", {}, 30, 10), "\n")
    truthy(all:find("Spell damage (your school)", 1, true), all)
    truthy(all:find("addon assumption", 1, true))
    truthy(M.tooltipHook, "tooltip hook installed via TooltipDataProcessor")
    all = table.concat(ns.Tooltip.LinesFor(PLATE, "Frost", {}, 30, 10), "\n")
    truthy(all:find("Mages can't use this", 1, true))
    all = table.concat(ns.Tooltip.LinesFor(NEW, "Fire", {}, 30, 10), "\n")
    truthy(all:find("not your school", 1, true), "frost damage is off-school for fire")
end)

test("training: faction and talent filtering", function()
    local seenHorde, seenAlliance = false, false
    for lvl = 1, 60 do
        for _, e in ipairs(ns.Training.At(lvl, "Frost", "Alliance")) do
            if e.spell.faction == "Horde" then seenHorde = true end
            if e.spell.faction == "Alliance" then seenAlliance = true end
            if e.spell.talent then eq(e.spell.talent_tree, "Frost", "only Frost talent spells for Frost: " .. e.spell.name) end
        end
    end
    eq(seenHorde, false, "no Horde teleports/portals for an Alliance mage")
    truthy(seenAlliance, "Alliance teleports listed")
    truthy(ns.Training.NextLevel(8, "Frost"), "a next trainer level after 8")
    eq(ns.Training.NextLevel(60, "Frost"), nil)
end)

test("quests: Skyborne Alliance mage sees Boughs in the Wind, not Horde quests", function()
    local list = ns.Progress.ClassQuests("Skyborne", "Alliance")
    local boughs = false
    for _, q in ipairs(list) do
        if q.name == "Boughs in the Wind" then boughs = true eq(q.level, 10) end
        truthy(q.faction ~= "Horde", "no Horde quest: " .. q.name)
    end
    truthy(boughs, "Boughs in the Wind listed")
    local nextQ = ns.Progress.NextClassQuest("Skyborne", "Alliance", 8)
    truthy(nextQ, "next class quest at level 8")
end)

test("gold goals from research", function()
    local g = ns.Progress.GoldGoals()
    eq(g[1].gold, 100); eq(g[1].level, 40)
    eq(g[2].gold, 1000); eq(g[2].level, 60)
end)

-- Rotation engine with a fake state
local function fakeState(o)
    return {
        inCombat = function() return o.combat or false end,
        hasTarget = function() return o.target ~= false end,
        spellName = function(n) return n end,
        playerBuff = function(n) return o.buffs and o.buffs[n] or false end,
        playerDebuff = function(n) return o.debuffs and o.debuffs[n] or false end,
        playerStacks = function(n) return o.stacks and o.stacks[n] or 0 end,
        targetDebuff = function(n) return o.tdebuffs and o.tdebuffs[n] or false end,
        targetFrozen = function() return o.frozen or false end,
        cooldown = function(n) return o.cds and o.cds[n] or 0 end,
        manaPct = function() return o.mana or 100 end,
        targetHpPct = function() return o.hp or 100 end,
        known = function(n) return o.known == nil or o.known[n] == true end,
    }
end

test("rotation: every step uses a supported condition and a researched spell", function()
    for spec, ctxs in pairs(ns.Data.Play.rotation) do
        for ctxName, ctx in pairs(ctxs) do
            truthy(#ctx.priority > 0, spec .. "/" .. ctxName .. " empty")
            for _, step in ipairs(ctx.priority) do
                local r = ns.Rotation.Check(step, fakeState({}))
                truthy(r ~= nil, ("%s/%s: condition %s unsupported"):format(spec, ctxName, tostring(step.when)))
                truthy(step.spell == "Wand" or ns.Rotation.IsKnownName(step.spell), ("%s/%s: unknown spell %s"):format(spec, ctxName, step.spell))
            end
        end
    end
end)

test("rotation: conditions", function()
    local C = ns.Rotation.Check
    eq(C({ spell = "Ice Lance", when = "frozen_or_proc:Fingers of Frost" }, fakeState({ frozen = true })), true)
    eq(C({ spell = "Ice Lance", when = "frozen_or_proc:Fingers of Frost" }, fakeState({ buffs = { ["Fingers of Frost"] = true } })), true)
    eq(C({ spell = "Ice Lance", when = "frozen_or_proc:Fingers of Frost" }, fakeState({})), false)
    eq(C({ spell = "Arcane Blast", when = "stacks_below:Arcane Blast:4" }, fakeState({ stacks = { ["Arcane Blast"] = 2 } })), true)
    eq(C({ spell = "Arcane Blast", when = "stacks_below:Arcane Blast:4" }, fakeState({ stacks = { ["Arcane Blast"] = 4 } })), false)
    eq(C({ spell = "Arcane Missiles", when = "stacks_at_least:Arcane Blast:4" }, fakeState({ stacks = { ["Arcane Blast"] = 4 } })), true)
    eq(C({ spell = "Blizzard", when = "manual" }, fakeState({})), false)
    eq(C({ spell = "Frost Nova", when = "target_frozen" }, fakeState({ frozen = true })), true)
    eq(C({ spell = "Evocation", when = "mana_below:20" }, fakeState({ mana = 10 })), true)
end)

test("rotation: frost solo suggestion follows state", function()
    local ctx = ns.Rotation.Context("Frost", "solo")
    -- Everything known, nothing on cooldown, buffs up: the first unconditional nuke wins.
    local buffs = {}
    for _, step in ipairs(ctx.priority) do if step.when == "buff_missing" then buffs[step.spell] = true end end
    local s = ns.Rotation.Suggest("Frost", "solo", fakeState({ buffs = buffs, mana = 80 }), 3)
    truthy(#s > 0, "something suggested")
    for _, step in ipairs(s) do truthy(step.when ~= "buff_missing" and step.when ~= "manual", "no satisfied buff steps / manual steps suggested") end
    -- Only Frostbolt known: Frostbolt it is.
    local only = ns.Rotation.Suggest("Frost", "solo", fakeState({ known = { Frostbolt = true }, buffs = buffs }), 1)
    eq(only[1] and only[1].spell, "Frostbolt")
end)

test("rotation shows only spells usable at your level (level 8, no talents)", function()
    local savedLevel = S.level
    S.level = 8
    forget()
    know("Frostbolt"); know("Fireball"); know("Arcane Missiles")
    eq(ns.Rotation.Availability("Frostbolt", 8, "Skyborne", "Alliance"), "known")
    eq(ns.Rotation.Availability("Blizzard", 8, "Skyborne", "Alliance"), nil, "Blizzard not before its level")
    eq(ns.Rotation.Availability("Ice Lance", 8, "Skyborne", "Alliance"), nil, "talent not taken")
    -- other faction's teleport never shows
    for _, sp in ipairs(ns.Data.Spells) do
        if sp.faction == "Horde" then eq(ns.Rotation.Availability(sp.name, 60, "Skyborne", "Alliance"), nil, sp.name) end
    end
    ns.DB.SetSpec("Frost")
    ns.DB.Profile().rotationContext = "solo"
    M.texts = {}
    ns.UI.Open("rotation", "Solo")
    truthy(textHas(". Frostbolt"), "Frostbolt step shown")
    truthy(not textHas(". Blizzard"), "Blizzard hidden at 8")
    truthy(textHas("unlock with levels or talents"))
    forget()
    S.level = savedLevel
end)

test("conjure: classify tooltips, count stock, pick what's needed", function()
    local K = ns.Conjure.Classify
    eq(K({ "Conjured Water", "Conjured Item", "Use: Restores 1344 mana over 30 sec." }), "water")
    eq(K({ "Conjured Bread", "Conjured Item", "Use: Restores 874 health over 27 sec." }), "food")
    eq(K({ "Mana Agate", "Conjured Item", "Use: Restores 375 to 425 mana." }), "gem")
    eq(K({ "Refreshing Spring Water", "Use: Restores 151 mana over 18 sec." }), nil, "bought water isn't conjured")
    S.itemLines["item:9001"] = { "Conjured Water", "Conjured Item", "Use: Restores 1344 mana over 30 sec." }
    S.itemLines["item:9002"] = { "Conjured Bread", "Conjured Item", "Use: Restores 874 health over 27 sec." }
    S.bagSlots = { [0] = { "item:9001", "item:9002" } }
    S.bagStacks = { ["item:9001"] = 12, ["item:9002"] = 20 }
    ns.Conjure.ClearCache()
    local c = ns.Conjure.Counts()
    eq(c.water, 12); eq(c.food, 20); eq(c.gem, 0)
    local knowsAll = function() return "Conjure X" end
    local nxt = ns.Conjure.Next(c, { water = 20, food = 20, gem = 1 }, knowsAll)
    eq(nxt.kind, "gem", "gem first when missing")
    nxt = ns.Conjure.Next(c, { water = 20, food = 20, gem = 0 }, knowsAll)
    eq(nxt.kind, "water"); eq(nxt.have, 12)
    local _, reason = ns.Conjure.Next({ water = 20, food = 20, gem = 1 }, { water = 20, food = 20, gem = 1 }, knowsAll)
    eq(reason, "stocked up")
    _, reason = ns.Conjure.Next(c, nil, function() return nil end)
    eq(reason, "no conjure spells known yet")
    eq(ns.Conjure.KindOfSpell("Conjure Water"), "water")
    eq(ns.Conjure.KindOfSpell("Conjure Mana Agate"), "gem")
    eq(ns.Conjure.KindOfSpell("Conjure Food"), "food")
    eq(#ns.Conjure.LowStock(c, { water = 20, food = 20, gem = 0 }, knowsAll), 1)
end)

test("conjure button: secure /cast button, highest rank by name, key binding, combat freeze", function()
    forget()
    eq(ns.ConjureButton.ShouldShow(), false, "hidden until you know a conjure spell")
    local water = ns.Conjure.Spells("water")[1]
    truthy(water, "a conjure water spell in the research")
    know(water.display)
    ns.ConjureButton.Refresh()
    local b = _G.ParzellesConjureButton
    truthy(b, "button exists")
    eq(b:GetAttribute("type"), nil, "no plain fallback action")
    eq(b:GetAttribute("type2"), "macro")
    eq(b:GetAttribute("macrotext2"), "/cast " .. water.display, "right-click: water, by name (highest known rank)")
    eq(b:GetAttribute("macrotext3"), "/cast " .. water.display, "key/middle: what you're shortest on")
    eq(b:GetAttribute("type1"), nil, "no food spell: left-click does nothing")
    eq(b:GetAttribute("useOnKeyDown"), nil, "acts on release")
    truthy(b.stock:GetText():find("W 12", 1, true), "stock count shown")
    -- stocked up: right-click still conjures water; the key/middle has nothing to do
    ns.db.char.conjure.water = 10
    ns.ConjureButton.Update()
    eq(b:GetAttribute("type3"), nil, "nothing needed -> key disarmed")
    eq(b:GetAttribute("macrotext2"), "/cast " .. water.display, "right-click still water")
    ns.db.char.conjure.water = 20
    -- combat: frozen
    S.combat = true
    ns.db.char.conjure.water = 10
    ns.ConjureButton.Update()
    eq(b:GetAttribute("type3"), nil, "doesn't re-aim in combat")
    S.combat = false
    ns.db.char.conjure.water = 20
    ns.ConjureButton.Update()
    eq(b:GetAttribute("type3"), "macro")
    truthy(_G.ParzellesMageBar:IsShown(), "mage bar shown")
    -- key binding via override click; Super/Meta refused; no key by default
    eq(ns.db.char.conjure.key, nil)
    eq(ns.ConjureButton.KeyString("LSHIFT"), nil, "modifier alone ignored")
    S.meta = true
    eq(ns.ConjureButton.KeyString("F"), nil, "Super/Meta combos refused (Omarchy)")
    S.meta = false
    S.shift = true
    eq(ns.ConjureButton.KeyString("F"), "SHIFT-F")
    S.shift = false
    ns.ConjureButton.SetKey("SHIFT-F")
    eq(M.overrides["SHIFT-F"], "ParzellesConjureButton:MiddleButton", "the key makes what you're shortest on")
    eq(b.hotkey:GetText(), "SHIFT-F")
    ns.ConjureButton.SetKey(nil)
    eq(next(M.overrides), nil, "cleared")
    S.combat = true
    ns.ConjureButton.SetKey("G")
    eq(ns.db.char.conjure.key, nil, "can't rebind in combat")
    S.combat = false
    ns.ConjureButton.StartKeyCapture()
    local cap = _G.ParzellesKeyCapture
    cap.__scripts.OnKeyDown(cap, "G")
    eq(ns.db.char.conjure.key, "G", "captured key saved")
    ns.ConjureButton.SetKey(nil)
    ns.ConjureButton.Debug()
    for _, m in ipairs(M.macros) do error("no macros may be created: " .. m.name) end
    forget()
end)

test("consumables: categories, best pick, buff food, weapon items", function()
    local C = ns.Consumables.Classify
    eq(C({ id = 929, name = "Healing Potion" }), "health")
    eq(C({ id = 3827, name = "Mana Potion" }), "mana")
    eq(C({ id = 6948, name = "Hearthstone" }), nil, "never the Hearthstone")
    eq(C({ name = "Some Draught", classID = 0, lines = { "Some Draught", "Use: Restores 700 to 900 health." } }), "health")
    eq(C({ name = "Mana Agate", classID = 0, lines = { "Mana Agate", "Conjured Item", "Use: Restores 375 to 425 mana." } }), nil, "gems are the Conjure button's")
    eq(C({ name = "Dark Healthstone", classID = 0, lines = { "x", "Conjured Item", "Use: Instantly restores 500 to 600 health." } }), nil)
    eq(C({ name = "Greater Healthstone", classID = 0, lines = { "x", "Conjured Item", "Use: Restores 500 to 600 health." } }), "healthstone")
    eq(C({ name = "Conjured Water", classID = 0, lines = { "x", "Conjured Item", "Use: Restores 1344 mana over 30 sec." } }), "water")
    eq(C({ name = "Moist Cornbread", classID = 0, lines = { "x", "Use: Restores 552 health over 21 sec." } }), "food")
    eq(C({ name = "Spiced Wolf Stew", classID = 0, lines = { "x", "Use: Restores 552 health over 21 sec. ... become well fed and gain 6 Stamina and Spirit for 15 min." } }), "buffFood")
    eq(C({ name = "Raw Brilliant Smallfish", classID = 0, lines = { "x", "Use: Restores 61 health over 18 sec." } }), nil, "raw fish isn't food here")
    eq(C({ name = "Chunk of Boar Meat", classID = 7, lines = { "x" } }), nil, "trade goods")
    eq(C({ name = "Runecloth Bandage Plus", classID = 0, lines = { "x", "Use: Heals 2000 damage over 8 sec." } }), "bandage")
    eq(C({ name = "Scroll of Agility V", classID = 0, lines = { "x", "Use: Increases Agility." } }), "scroll")
    eq(C({ name = "Elixir of Wisdom", classID = 0, lines = { "x", "Use: Increases your Intellect by 6 for 1 hour." } }), "elixir")
    eq(C({ id = 20749, name = "Brilliant Wizard Oil" }), "oil")
    eq(C({ id = 6533, name = "Aquadynamic Fish Attractor" }), nil, "lures aren't on the Quick Bar")
    -- Well Fed effects
    local e = ns.Consumables.ParseWellFed({ "Use: ... become well fed and gain 6 Stamina and Spirit for 15 min." })
    eq(e.stats.Stamina, 6); eq(e.stats.Spirit, 6)
    e = ns.Consumables.ParseWellFed({ "Use: ... well fed and gain 10% more experience from killing monsters." })
    eq(e.xp, 10)
    e = ns.Consumables.ParseWellFed({ "Use: ... well fed and increases damage and healing done by magical spells and effects by up to 22 for 10 min." })
    eq(e.stats.spell, 22)
    -- best pick: strongest, then smallest stack with smart stacks on
    local list = { { bag = 0, slot = 1, minLevel = 25, count = 5 }, { bag = 0, slot = 2, minLevel = 25, count = 2 }, { bag = 0, slot = 3, minLevel = 45, count = 9 } }
    eq(ns.Consumables.BestOf(list, 40, true).slot, 2, "level 45 unusable at 40; smallest stack of the rest")
    eq(ns.Consumables.BestOf(list, 40, false).slot, 1, "smart stacks off: biggest stack")
    eq(ns.Consumables.BestOf(list, 50, true).slot, 3, "strongest usable")
    -- buff food choice: favorites, xp, stat order
    local foods = {
        { bag = 0, slot = 1, itemID = 1, effect = { stats = { Stamina = 6, Spirit = 6 } } },
        { bag = 0, slot = 2, itemID = 2, effect = { stats = { spell = 22 } } },
        { bag = 0, slot = 3, itemID = 3, effect = { stats = {}, xp = 10 } },
    }
    local order = ns.Consumables.DefaultStatOrder("Fire")
    eq(ns.Consumables.BestFood(foods, { order = order }).itemID, 2, "spell damage first for a caster")
    eq(ns.Consumables.BestFood(foods, { order = order, xpFood = true }).itemID, 3, "leveling: xp food")
    eq(ns.Consumables.BestFood(foods, { order = order, favorites = { [1] = true } }).itemID, 1, "favorite first")
    eq(ns.Consumables.BestFood(foods, { order = ns.Consumables.PROFILES.tank }).itemID, 1, "tank: stamina")
    -- weapon items
    local W = ns.Consumables.WEAPON_ITEMS
    local items = { { weapon = W[20746] }, { weapon = W[3241] }, { weapon = W[2871] }, { weapon = W[6533] } }
    eq(ns.Consumables.BestWeaponItem(items, { subclass = 10 }).weapon, W[20746], "staff: wizard oil over a weightstone")
    eq(ns.Consumables.BestWeaponItem({ items[2], items[3] }, { subclass = 10 }).weapon, W[3241], "staff: blunt stone, not sharp")
    eq(ns.Consumables.BestWeaponItem(items, { subclass = 20 }).weapon, W[6533], "fishing pole: lure")
    eq(ns.Consumables.BestWeaponItem(items, { subclass = 20 }, { lures = false }), nil, "lures off")
end)

test("quick bar: best item per kind, secure /use bag slot, hidden when off", function()
    S.level = 30
    S.itemLines["item:929"] = { "Healing Potion", "Use: Restores 455 to 585 health." }
    S.itemLines["item:7101"] = { "Spiced Wolf Stew", "Use: Restores 552 health over 21 sec. ... become well fed and gain 6 Stamina and Spirit for 15 min." }
    S.itemLines["item:7103"] = { "Moist Cornbread", "Use: Restores 552 health over 21 sec." }
    S.itemLines["item:6948"] = { "Hearthstone", "Use: Returns you to your home." }
    S.itemInfo[929] = { minLevel = 12, classID = 0 }; S.itemInfo[7101] = { minLevel = 20, classID = 0 }
    S.itemInfo[7103] = { minLevel = 15, classID = 0 }; S.itemInfo[6948] = { classID = 15 }
    S.bagSlots = { [0] = { "item:929", "item:7101", "item:7103", "item:6948" } }
    S.bagStacks = { ["0:1"] = 3, ["0:2"] = 4, ["0:3"] = 10 }
    ns.Consumables.ClearCache()
    ns.Consumables.Scan()
    local list = ns.QuickBar.Refresh()
    local cats = {}
    for _, v in ipairs(list) do cats[v.cat] = v.entry end
    truthy(cats.health and cats.food and cats.buffFood, "health, food and buff food shown")
    eq(cats.food.itemID, 7103, "the Food button never picks buff food")
    eq(cats.water, nil, "empty kinds hidden")
    eq(_G.ParzellesQuickBar_health:GetAttribute("macrotext"), "/use 0 1", "uses that exact stack")
    eq(_G.ParzellesQuickBar_health:GetAttribute("type"), "macro")
    truthy(_G.ParzellesQuickBar:IsShown())
    ns.db.char.quickBar.show.health = false
    list = ns.QuickBar.Refresh()
    for _, v in ipairs(list) do truthy(v.cat ~= "health", "hidden kind") end
    ns.db.char.quickBar.show.health = true
    ns.db.char.quickBar.keepEmpty = true
    eq(#ns.QuickBar.Refresh(), #ns.Consumables.CATEGORIES, "keep empty: all kinds")
    ns.db.char.quickBar.keepEmpty = false
    S.combat = true
    ns.db.char.quickBar.vertical = true
    ns.QuickBar.Refresh() -- deferred
    S.combat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    ns.db.char.quickBar.vertical = false
    ns.db.char.quickBar.enabled = false
    ns.QuickBar.Refresh()
    truthy(not _G.ParzellesQuickBar:IsShown(), "disabled = hidden")
    ns.db.char.quickBar.enabled = true
    S.bagSlots, S.bagStacks, S.level = {}, nil, 24
    ns.Consumables.ClearCache()
    ns.Consumables.Scan()
    for _, m in ipairs(M.macros) do error("no macros may be created: " .. m.name) end
end)

test("refresh button: left eats, right drinks, middle/key both, never buff food", function()
    S.level = 30
    S.itemLines["item:7101"] = { "Spiced Wolf Stew", "Use: Restores 552 health over 21 sec. ... become well fed and gain 6 Stamina and Spirit for 15 min." }
    S.itemLines["item:7103"] = { "Moist Cornbread", "Use: Restores 552 health over 21 sec." }
    S.itemLines["item:1645"] = { "Moonberry Juice", "Use: Restores 1992 mana over 30 sec." }
    S.itemInfo[7101] = { minLevel = 20, classID = 0 }; S.itemInfo[7103] = { minLevel = 15, classID = 0 }
    S.itemInfo[1645] = { minLevel = 25, classID = 0 }
    S.bagSlots = { [0] = { "item:7101", "item:7103" }, [1] = { "item:1645" } }
    S.bagStacks = { ["0:1"] = 4, ["0:2"] = 10, ["1:1"] = 5 }
    ns.Consumables.ClearCache()
    ns.Consumables.Scan()
    ns.RefreshButton.Refresh()
    local b = _G.ParzellesRefreshButton
    truthy(b, "button exists")
    truthy(ns.MageBar.Shown().refresh, "on the mage bar")
    eq(b:GetAttribute("type"), nil, "no plain fallback")
    eq(b:GetAttribute("macrotext1"), "/use 0 2", "left: eat the cornbread, not the buff food")
    eq(b:GetAttribute("macrotext2"), "/use 1 1", "right: drink")
    eq(b:GetAttribute("macrotext3"), "/use 0 2\n/use 1 1", "middle / key: both")
    truthy(b.stock:GetText():find("F 10", 1, true) and b.stock:GetText():find("W 5", 1, true), "counts shown")
    -- no water: right-click does nothing, middle just eats
    S.bagSlots = { [0] = { "item:7101", "item:7103" } }
    ns.Consumables.Scan()
    eq(b:GetAttribute("type2"), nil); eq(b:GetAttribute("macrotext3"), "/use 0 2")
    -- combat: no re-aim until it ends
    S.combat = true
    S.bagSlots = { [0] = { "item:7101", "item:7103" }, [1] = { "item:1645" } }
    ns.Consumables.Scan()
    eq(b:GetAttribute("type2"), nil, "frozen in combat")
    S.combat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    eq(b:GetAttribute("macrotext2"), "/use 1 1", "re-aimed after combat")
    -- the key middle-clicks (both)
    ns.RefreshButton.SetKey("SHIFT-R")
    eq(M.overrides["SHIFT-R"], "ParzellesRefreshButton:MiddleButton")
    ns.RefreshButton.SetKey(nil)
    local act = ns.RefreshButton.Actions(nil, nil)
    eq(act.both, nil, "nothing to use: disarmed")
    ns.db.char.refresh.enabled = false
    ns.RefreshButton.Refresh()
    eq(ns.MageBar.Shown().refresh, nil, "hidden when turned off")
    ns.db.char.refresh.enabled = true
    S.bagSlots, S.bagStacks, S.level = {}, nil, 24
    ns.Consumables.ClearCache()
    ns.Consumables.Scan()
end)

test("supply control and conjure button: explicit water and food", function()
    forget()
    local water, food = ns.Conjure.Spells("water")[1].display, ns.Conjure.Spells("food")[1].display
    know(water); know(food)
    ns.SupplyControl.Refresh()
    truthy(not _G.ParzellesSupplyControl:IsShown(), "off by default")
    ns.db.char.supply.enabled = true
    ns.SupplyControl.Refresh()
    truthy(_G.ParzellesSupplyControl:IsShown())
    eq(_G.ParzellesSupplyWater:GetAttribute("macrotext"), "/cast " .. water)
    eq(_G.ParzellesSupplyFood:GetAttribute("macrotext"), "/cast " .. food)
    S.combat = true
    ns.db.char.supply.enabled = false
    ns.SupplyControl.Refresh()
    truthy(_G.ParzellesSupplyControl:IsShown(), "no hiding in combat")
    S.combat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    truthy(not _G.ParzellesSupplyControl:IsShown(), "hidden once combat ends")
    -- the Conjure button (v0.2.3): left = food, right = water, shift = mana gem, key/middle = next needed
    ns.ConjureButton.Refresh()
    local b = _G.ParzellesConjureButton
    eq(b:GetAttribute("macrotext1"), "/cast " .. food, "left-click: food")
    eq(b:GetAttribute("macrotext2"), "/cast " .. water, "right-click: water")
    eq(b:GetAttribute("shift-type1"), nil, "no gem spell: shift-click does the plain click")
    local gem = ns.Conjure.Spells("gem")[1]
    if gem then
        know(gem.display)
        ns.ConjureButton.Update()
        eq(b:GetAttribute("shift-macrotext1"), "/cast " .. gem.display, "shift+click: mana gem")
        eq(b:GetAttribute("shift-macrotext2"), "/cast " .. gem.display)
    end
    local act = ns.ConjureButton.Actions(function(k) return k == "water" and "W" or (k == "food" and "F" or nil) end, { spell = "W" })
    eq(act.left, "F"); eq(act.right, "W"); eq(act.shift, nil); eq(act.auto, "W")
    local nxt = ns.Conjure.Next({ water = 5, food = 0, gem = 0 }, { water = 20, food = 20, gem = 1 }, function(k) return k ~= "gem" and "x" or nil end)
    eq(nxt.kind, "water", "gem unknown: water first")
    nxt = ns.Conjure.Next({ water = 20, food = 0, gem = 0 }, { water = 20, food = 20, gem = 1 }, function() return "x" end)
    eq(nxt.kind, "gem", "gem before food")
    forget()
end)

test("buff button: Arcane Intellect on the next player, skips warriors, brilliance only if known", function()
    forget()
    ns.Buffs.ClearSkips()
    ns.db.char.buffs.food, ns.db.char.buffs.weapon = false, false
    eq(ns.BuffButton.ShouldShow(), false, "hidden until you know a buff")
    know("Arcane Intellect")
    S.spellNames = { [ns.Rotation.SpellId("Arcane Intellect")] = "Arcane Intellect" }
    S.auras["Arcane Intellect"] = true -- you're buffed
    S.target = false
    S.units = {
        party1 = { guid = "G1", name = "Brann", player = true, friend = true, range = true, class = "WARRIOR", buffs = {} },
        party2 = { guid = "G2", name = "Tilly", player = true, friend = true, range = true, class = "PRIEST", buffs = {} },
        party3 = { guid = "G3", name = "Far", player = true, friend = true, range = false, class = "MAGE", buffs = {} },
    }
    ns.BuffButton.Refresh()
    local b = _G.ParzellesBuffButton
    truthy(b, "button exists")
    eq(b:GetAttribute("type"), "macro")
    eq(b:GetAttribute("macrotext"), "/cast [@party2,help,nodead] Arcane Intellect", "warrior skipped, priest next")
    eq(b:GetAttribute("useOnKeyDown"), nil, "acts on release")
    eq(b:GetAttribute("shift-type1"), "stop", "shift-click casts nothing")
    truthy(ns.MageBar.Shown().buff, "on the mage bar")
    -- everyone buffed / out of range: hidden when idle (bar locked)
    S.units.party2.buffs["Arcane Intellect"] = true
    ns.BuffButton.Update()
    eq(b:GetAttribute("type"), nil, "nobody to buff -> disarmed")
    eq(b.reason, "1 need a buff but are out of range")
    truthy(not ns.MageBar.Shown().buff, "nothing to do: hidden")
    ns.MageBar.SetLocked(false)
    truthy(ns.MageBar.Shown().buff, "bar unlocked: shown for placing")
    ns.MageBar.SetLocked(true)
    -- Brilliance: only when known, with Arcane Powder, and 3+ of the party need it
    S.units.party2.buffs = {}
    S.units.party3.range = true
    S.auras["Arcane Intellect"] = nil
    ns.BuffButton.Update()
    eq(b:GetAttribute("macrotext"), "/cast [@player,help,nodead] Arcane Intellect", "me first; Brilliance not known")
    know("Arcane Brilliance")
    ns.BuffButton.Update()
    truthy(b:GetAttribute("macrotext"):find("Arcane Intellect", 1, true), "no Arcane Powder -> Intellect")
    S.bags[17020] = 5
    ns.BuffButton.Update()
    eq(b:GetAttribute("macrotext"), "/cast [@player,help,nodead] Arcane Brilliance", "3 need it + known + powder -> Brilliance")
    ns.db.char.intellect.brilliance = false
    ns.BuffButton.Update()
    truthy(b:GetAttribute("macrotext"):find("Arcane Intellect", 1, true), "Brilliance turned off")
    ns.db.char.intellect.brilliance = true
    S.bags[17020] = nil
    -- combat: keeps what it had, reads nothing
    S.combat = true
    S.auras["Arcane Intellect"] = true
    eq(ns.Buffs.Queue(), nil, "no aura reads in combat")
    ns.BuffButton.Update()
    truthy(b:GetAttribute("macrotext"):find("@player", 1, true), "doesn't re-aim in combat")
    S.combat = false
    -- strangers by name
    eq(ns.BuffButton.MacroText({ kind = "spell", spell = "Arcane Intellect", cast = "Arcane Intellect", unit = "nameplate3" }, "Zed", true),
        "/targetexact Zed\n/cast [@target,help,nodead] Arcane Intellect\n/targetlasttarget")
    -- key (kept where v0.1 saved the Arcane Intellect key)
    ns.BuffButton.SetKey("ALT-B")
    eq(M.overrides["ALT-B"], "ParzellesBuffButton:LeftButton")
    eq(ns.db.char.intellect.key, "ALT-B")
    ns.BuffButton.SetKey(nil)
    ns.BuffButton.Debug()
    for _, m in ipairs(M.macros) do error("no macros may be created: " .. m.name) end
    S.units, S.auras, S.target = {}, {}, true
    S.spellNames = nil
    ns.db.char.buffs.food, ns.db.char.buffs.weapon = true, true
    forget()
end)

test("buff queue: me first, armor family, expiring, ranks, PvP, party-only, skip", function()
    forget()
    ns.Buffs.ClearSkips()
    ns.Buffs.ResetWatch()
    local B = ns.Buffs
    ns.db.char.buffs.food, ns.db.char.buffs.weapon = false, false
    know("Arcane Intellect"); know("Frost Armor"); know("Ice Armor"); know("Amplify Magic")
    S.level = 40
    S.target = false
    S.auras = { ["Arcane Intellect"] = true }
    S.units = {
        party1 = { guid = "G1", name = "Tilly", player = true, friend = true, range = true, class = "PRIEST", level = 40, buffs = {} },
    }
    -- armor missing: mine first, before Tilly
    local q = B.Queue()
    eq(q[1].key, "armor"); eq(q[1].spell, "Ice Armor", "auto picks Ice Armor over Frost Armor")
    eq(q[2].unit, "party1"); eq(q[2].spell, "Arcane Intellect")
    -- one armor of the family up: no other armor offered
    S.auras["Frost Armor"] = true
    q = B.Queue()
    eq(q[1].unit, "party1", "Frost Armor up counts for the family")
    -- expiring (under the warning time): rebuff the one that's up
    S.auras["Frost Armor"] = { expirationTime = 1000 + 30 }
    q = B.Queue()
    eq(q[1].key, "armor"); eq(q[1].spell, "Frost Armor"); eq(q[1].state, "expiring")
    ns.db.char.buffs.warn = 30
    q = B.Queue()
    eq(q[1].unit, "party1", "30s left is fine with a 30s warning")
    ns.db.char.buffs.warn = 60
    S.auras["Frost Armor"] = true
    -- armor choice
    ns.db.char.buffs.armor = "Frost Armor"
    S.auras["Frost Armor"] = nil
    eq(B.Queue()[1].spell, "Frost Armor", "your choice wins")
    ns.db.char.buffs.armor = "auto"
    S.auras["Ice Armor"] = true
    -- a scroll's "Intellect" counts as covered
    S.auras["Arcane Intellect"] = nil
    S.auras["Intellect"] = true
    q = B.Queue()
    for _, e in ipairs(q) do truthy(not (e.self and e.key == "intellect"), "Scroll of Intellect covers you") end
    S.auras["Intellect"] = nil
    S.auras["Arcane Intellect"] = true
    -- rank that lands: a level 12 can't take the level 28+ ranks
    eq(B.RankFor({ 1, 14, 28, 42, 56 }, 40, 12), 2)
    eq(B.RankFor({ 1, 14, 28, 42, 56 }, 40, 40), nil, "same level: highest you know (cast by name)")
    eq(B.RankFor({ 1, 14, 28, 42, 56 }, 40, nil), nil)
    S.units.party1.level = 12
    q = B.Queue()
    eq(q[1].cast, "Arcane Intellect(Rank 2)")
    truthy(B.Explain(q[1]):find("Rank 2", 1, true), "debug explains the rank")
    S.units.party1.level = 40
    -- Warriors/Rogues skipped; PvP-flagged strangers and group skipped unless I'm flagged
    S.units.party1.pvp = true
    eq(#B.Queue(), 0, "PvP-flagged and I'm not")
    S.pvp = true
    eq(B.Queue()[1].unit, "party1", "both flagged: fine")
    S.pvp, S.units.party1.pvp = false, nil
    -- Amplify Magic: off by default; when on, group only
    eq(ns.db.char.buffs.watch.amplify, false)
    ns.db.char.buffs.watch.amplify = true
    S.units.party1.buffs["Arcane Intellect"] = true
    S.auras["Amplify Magic"] = true
    S.units.nameplate1 = { guid = "N1", name = "Stranger", player = true, friend = true, range = true, class = "MAGE", buffs = { ["Arcane Intellect"] = true } }
    q = B.Queue()
    eq(#q, 1, "Tilly gets Amplify, the stranger doesn't"); eq(q[1].unit, "party1"); eq(q[1].key, "amplify")
    ns.db.char.buffs.watch.amplify = false
    S.units.nameplate1.buffs = {}
    q = B.Queue()
    eq(q[1].unit, "nameplate1", "strangers still get Intellect")
    -- buff others off
    ns.db.char.buffs.others = false
    eq(#B.Queue(), 0, "only me")
    ns.db.char.buffs.others = true
    -- shift-click skips for 2 minutes
    ns.BuffButton.Refresh()
    local b = _G.ParzellesBuffButton
    eq(ns.BuffButton.Current().unit, "nameplate1")
    S.shift = true
    b.__scripts.PostClick(b, "LeftButton", false)
    S.shift = false
    M.RunTimers()
    eq(B.Queue()[1], nil, "skipped")
    S.time = 1000 + 121
    eq(B.Queue()[1].unit, "nameplate1", "back after 2 minutes")
    S.time = nil
    -- sound when my buff drops (out of combat), not at first look
    M.sounds = {}
    B.WatchAuras()
    eq(#M.sounds, 0)
    S.auras["Ice Armor"] = nil
    B.WatchAuras()
    eq(#M.sounds, 1, "dropped buff -> sound")
    S.auras["Ice Armor"] = true
    B.WatchAuras()
    -- Camp Benefits: ding when it lands, not when it was already up
    M.sounds = {}
    B.ResetWatch()
    S.auras["Camp Benefits"] = true
    B.WatchAuras()
    eq(#M.sounds, 0, "up at the first look: no ding")
    S.auras["Camp Benefits"] = nil
    B.WatchAuras()
    S.auras["Camp Benefits"] = true
    M.texts = {}
    B.WatchAuras()
    eq(#M.sounds, 1, "landed -> ding")
    S.combat = true
    S.auras["Camp Benefits"] = nil
    B.WatchAuras()
    S.combat = false
    S.units, S.auras, S.target, S.level = {}, {}, true, 24
    ns.Buffs.ClearSkips()
    ns.db.char.buffs.food, ns.db.char.buffs.weapon = true, true
    forget()
end)

test("buff queue: buff food and weapon oil (out of combat, not mounted)", function()
    forget()
    ns.Buffs.ClearSkips()
    S.level = 40
    S.target = false
    S.units = {}
    -- bags: stat food, xp food, wizard oil; a staff in the main hand
    S.itemLines["item:7101"] = { "Spiced Wolf Stew", "Use: Restores 552 health over 21 sec. Must remain seated while eating. If you spend at least 10 seconds eating you will become well fed and gain 6 Stamina and Spirit for 15 min." }
    S.itemLines["item:7102"] = { "Hunter's Feast", "Use: Restores 874 health over 27 sec. Must remain seated while eating. If you spend at least 10 seconds eating you will become well fed and gain 10% more experience from killing monsters for 15 min." }
    S.itemLines["item:20746"] = { "Lesser Wizard Oil", "Use: When applied to a melee weapon it increases spell damage by up to 16 for 30 min." }
    S.itemInfo[7101] = { minLevel = 20, classID = 0 }
    S.itemInfo[7102] = { minLevel = 30, classID = 0 }
    S.itemInfo[20746] = { minLevel = 30, classID = 0 }
    S.itemInfo[9901] = { classID = 2, subclassID = 10 } -- staff
    S.equipped[16] = "item:9901"
    S.bagSlots = { [0] = { "item:7101", "item:7102", "item:20746" } }
    S.bagStacks = {}
    ns.Consumables.ClearCache()
    ns.Consumables.Scan()
    S.auras = { ["Arcane Intellect"] = true }
    local q = ns.Buffs.Queue()
    local sc = ns.Consumables.Last()
    truthy(q[1], "queue has food: scanned " .. #sc.items .. " items, buffFood " .. #sc.byCat.buffFood .. ", oil " .. #sc.weapon)
    eq(q[1].key, "food"); eq(q[1].item.itemID, 7102, "leveling: experience food first")
    eq(q[2].key, "weapon"); eq(q[2].item.itemID, 20746)
    eq(ns.BuffButton.MacroText(q[1]), "/use 0 2")
    eq(ns.BuffButton.MacroText(q[2]), "/use 0 3\n/use 16", "oil goes on the main hand")
    ns.db.char.buffs.xpFood = false
    eq(ns.Buffs.Queue()[1].item.itemID, 7101, "xp food off: stat food")
    ns.db.char.buffs.xpFood = true
    S.mounted = true
    eq(#ns.Buffs.Queue(), 0, "mounted: no food or oil")
    S.mounted = false
    S.auras["Well Fed"] = true
    S.enchants = { mh = 20 * 60 * 1000 }
    eq(#ns.Buffs.Queue(), 0, "fed and oiled")
    S.enchants = { mh = 20 * 1000 }
    eq(ns.Buffs.Queue()[1].key, "weapon", "oil running out")
    -- fishing pole: lures
    S.itemInfo[9901] = { classID = 2, subclassID = 20 }
    eq(#ns.Buffs.Queue(), 0, "a wizard oil doesn't go on a fishing pole; no lure in bags")
    S.enchants, S.equipped[16] = nil, nil
    S.bagSlots, S.bagStacks, S.auras, S.units, S.target, S.level = {}, nil, {}, {}, true, 24
    ns.Consumables.ClearCache()
    ns.Consumables.Scan()
    forget()
end)

test("hand out: plan picks usable ranks and amounts, queue by mana, trade fills, final click is yours", function()
    local P = ns.Share.Plan
    local stacks = {
        { bag = 0, slot = 1, kind = "water", count = 20, minLevel = 35 },
        { bag = 0, slot = 2, kind = "water", count = 20, minLevel = 15 },
        { bag = 0, slot = 3, kind = "water", count = 5, minLevel = 15 },
        { bag = 0, slot = 4, kind = "food", count = 20, minLevel = 15 },
    }
    local items, totals = P(stacks, { level = 40, water = 20, food = 20, manaUser = true })
    eq(items[1].slot, 1, "best rank they can use first"); eq(items[1].split, false)
    eq(totals.water, 20); eq(totals.food, 20)
    items, totals = P(stacks, { level = 20, water = 22, food = 0, manaUser = true })
    eq(items[1].slot, 2, "level 20 can't use the level 35 water"); eq(items[2].count, 2); eq(items[2].split, true)
    eq(totals.water, 22); eq(totals.food, 0)
    items, totals = P(stacks, { level = 40, water = 20, food = 20, manaUser = false })
    eq(totals.water, 0, "no water for warriors and rogues"); eq(totals.food, 20)
    local _, _, short = P(stacks, { level = 10, water = 20, food = 20, manaUser = true })
    eq(#short, 2, "nothing low enough for level 10")
    items = P(stacks, { level = 40, water = 60, food = 20, manaUser = true, slots = 2 })
    eq(#items, 2, "never more than the free trade slots")

    local q = ns.Share.Sort({ { name = "A", manaUser = false }, { name = "B", manaUser = true, manaPct = 80 },
        { name = "C", manaUser = true, manaPct = 10 }, { name = "D", manaUser = true, manaPct = 5, served = true } })
    eq(q[1].name, "C"); eq(q[2].name, "B"); eq(q[3].name, "A"); eq(q[4].name, "D")

    -- In game: bags with conjured water/food, a party, a trade.
    forget()
    know(ns.Conjure.Spells("water")[1].display)
    S.itemLines["item:9001"] = { "Conjured Water", "Conjured Item", "Use: Restores 1344 mana over 30 sec." }
    S.itemLines["item:9002"] = { "Conjured Bread", "Conjured Item", "Use: Restores 874 health over 27 sec." }
    S.itemInfo[9001] = { minLevel = 15 }; S.itemInfo[9002] = { minLevel = 15 }
    S.bagSlots = { [0] = { "item:9001", "item:9002" } }
    S.bagStacks = { ["item:9001"] = 30, ["item:9002"] = 20 }
    ns.Conjure.ClearCache()
    S.target = false
    S.units = {
        party1 = { guid = "G1", name = "Brann", player = true, friend = true, class = "WARRIOR", level = 24 },
        party2 = { guid = "G2", name = "Tilly", player = true, friend = true, class = "PRIEST", level = 24, mana = 20 },
    }
    ns.ShareButton.Refresh()
    eq(ns.MageBar.Shown().share, nil, "Hand out button off by default (v0.2.1)")
    ns.db.char.share.button = true
    ns.ShareButton.Refresh()
    truthy(_G.ParzellesHandOutButton, "hand out button exists")
    truthy(ns.MageBar.Shown().share, "on the mage bar")
    eq(ns.Share.Next().name, "Tilly", "lowest mana first")
    M.trades = {}
    _G.ParzellesHandOutButton.__scripts.OnClick(_G.ParzellesHandOutButton, "LeftButton")
    eq(M.trades[1], "party2", "one click opens the trade")
    -- the trade window opens: it fills itself
    S.units.NPC = S.units.party2
    S.tradeSlots = {}
    ns.db.char.share.useClassRules = false -- v0.1 flat amounts first
    M.Fire("TRADE_SHOW")
    M.RunTimers(); M.RunTimers()
    truthy(S.tradeSlots[1] and S.tradeSlots[1].count == 20, "20 water split off the stack of 30")
    truthy(S.tradeSlots[2] and S.tradeSlots[2].count == "all", "whole stack of 20 food")
    ns.db.char.share.useClassRules = true
    M.Fire("TRADE_ACCEPT_UPDATE", 1, 1)
    M.Fire("TRADE_CLOSED")
    truthy(ns.Share.IsServed("G2"), "Tilly marked done after the trade completes")
    eq(ns.Share.Next().name, "Brann", "next in the list")
    -- an ordinary trade stays empty (v0.2.2); the trade-window button fills it
    S.units.NPC = { guid = "X", name = "Stranger", player = true, friend = true, level = 30 }
    S.tradeSlots = {}
    M.Fire("TRADE_SHOW")
    M.RunTimers(); M.RunTimers(); M.RunTimers()
    eq(S.tradeSlots[1], nil, "ordinary trade stays empty")
    ns.Share.Fill(true)
    M.RunTimers(); M.RunTimers()
    truthy(S.tradeSlots[1], "the trade-window button fills it")
    M.Fire("TRADE_CLOSED")
    truthy(not ns.Share.IsServed("X"), "cancelled trade isn't marked")
    -- too far: no trade; whisper only if the line is turned on
    S.units.party1.tradeRange = false
    M.trades, M.chat = {}, {}
    ns.Share.TradeWith("party1")
    eq(#M.trades, 0, "too far: no trade")
    eq(#M.chat, 0, "no whisper unless turned on")
    ns.db.char.share.announce = true
    ns.Share.TradeWith("party1")
    eq(M.chat[1].chatType, "WHISPER")
    ns.Share.Announce()
    eq(M.chat[2].chatType, "PARTY")
    ns.db.char.share.announce = false
    local rows = ns.ShareButton.ShowMenu()
    truthy(#rows >= 3, "menu lists the group + actions")
    ns.Share.ResetQueue()
    eq(ns.Share.IsServed("G2"), false)
    for _, m in ipairs(M.macros) do error("no macros may be created: " .. m.name) end
    S.units, S.target, S.tradeSlots = {}, true, {}
    S.bagSlots, S.bagStacks = {}, nil
    ns.Conjure.ClearCache()
    forget()
end)

test("hand out: class rules, partner class by name, auto-fill toggle", function()
    local A = ns.Share.Amounts
    local c = { useClassRules = true, classRules = ns.DB.CLASS_RULES, water = 20, food = 20 }
    local w, f = A("PRIEST", c); eq(w, 60); eq(f, 20)
    w, f = A("WARRIOR", c); eq(w, 0, "0 = none"); eq(f, 40)
    w, f = A("HUNTER", c); eq(w, 20); eq(f, 40)
    w, f = A("MAGE", c); eq(w, 40); eq(f, 20)
    w, f = A(nil, c, true); eq(w, 20, "unknown class: flat amounts"); eq(f, 20)
    w, f = A(nil, c, false); eq(w, 0, "unknown class, no mana: no water")
    c.useClassRules = false
    w, f = A("PRIEST", c); eq(w, 20, "rules off: flat")
    w = A("ROGUE", c); eq(w, 0, "rules off: still no water for rogues")
    -- WoW Forever names
    truthy(ns.Share.NamesMatch("Tilly Brightwater", "Tilly"))
    truthy(ns.Share.NamesMatch("Tilly-Realm", "tilly"))
    truthy(not ns.Share.NamesMatch("Tilly Brightwater", "Tilly Moonfire"))
    truthy(not ns.Share.NamesMatch("Tilly", "Brann"))

    forget()
    know(ns.Conjure.Spells("water")[1].display)
    S.itemLines["item:9001"] = { "Conjured Water", "Conjured Item", "Use: Restores 1344 mana over 30 sec." }
    S.itemLines["item:9002"] = { "Conjured Bread", "Conjured Item", "Use: Restores 874 health over 27 sec." }
    S.itemInfo[9001] = { minLevel = 15 }; S.itemInfo[9002] = { minLevel = 15 }
    S.bagSlots = { [0] = { "item:9001", "item:9001", "item:9001", "item:9002", "item:9002" } }
    S.bagStacks = { ["0:1"] = 20, ["0:2"] = 20, ["0:3"] = 20, ["0:4"] = 20, ["0:5"] = 20 }
    ns.Conjure.ClearCache()
    S.target = false
    S.units = {
        party1 = { guid = "G1", name = "Brann", player = true, friend = true, class = "WARRIOR", level = 24 },
        party2 = { guid = "G2", name = "Tilly Brightwater", player = true, friend = true, class = "PRIEST", level = 24 },
    }
    local lines = {}
    local realPrint = ns.Print
    ns.Print = function(m) table.insert(lines, tostring(m)) end
    -- right-click Tilly > Refreshments trade: the trade opens and fills, 60 water + 20 food
    ns.ShareButton.InstallMenus()
    truthy(M.menus.MENU_UNIT_PARTY and M.menus.MENU_UNIT_TARGET and M.menus.MENU_UNIT_FRIEND, "menu hooks on portraits, party frames, chat names")
    eq(#M.OpenMenu("MENU_UNIT_PLAYER", { unit = "player" }), 0, "not on yourself")
    S.units.boar = { guid = "B1", name = "Boar", player = false, friend = false }
    eq(#M.OpenMenu("MENU_UNIT_TARGET", { unit = "boar" }), 0, "not on NPCs")
    eq(#M.OpenMenu("MENU_UNIT_FRIEND", { name = "Nobody" }), 0, "not on a chat name nobody near matches")
    local items = M.OpenMenu("MENU_UNIT_FRIEND", { name = "Tilly-Server" })
    eq(items[1] and items[1].text, "Refreshments trade", "chat name matched to the party member")
    items = M.OpenMenu("MENU_UNIT_PARTY", { unit = "party2" })
    eq(#items, 1); eq(items[1].text, "Refreshments trade")
    M.trades = {}
    items[1].fn()
    eq(M.trades[1], "party2", "the menu opens the trade")
    S.units.NPC = S.units.party2
    S.tradeSlots = {}
    M.Fire("TRADE_SHOW"); M.RunTimers(); M.RunTimers(); M.RunTimers(); M.RunTimers()
    local water, food = 0, 0
    for i = 1, 6 do
        local t = S.tradeSlots[i]
        if t then if t.slot <= 3 then water = water + 20 else food = food + 20 end end
    end
    eq(water, 60, "Priest: 60 water"); eq(food, 20, "Priest: 20 food")
    truthy(lines[#lines]:find("(Priest)", 1, true), "chat names the class")
    M.Fire("TRADE_CLOSED")
    -- "Also fill ordinary trades" on: a Warrior opens one: no water, 40 food
    ns.db.char.share.autoFill = true
    S.units.NPC = S.units.party1
    S.tradeSlots = {}
    M.Fire("TRADE_SHOW"); M.RunTimers(); M.RunTimers(); M.RunTimers()
    water, food = 0, 0
    for i = 1, 6 do
        local t = S.tradeSlots[i]
        if t then if t.slot <= 3 then water = water + 20 else food = food + 20 end end
    end
    eq(water, 0, "Warrior: no water"); eq(food, 40, "Warrior: 40 food")
    M.Fire("TRADE_CLOSED")
    -- the trade unit hides the class: matched by name against the group ("Tilly" = "Tilly Brightwater")
    S.units.NPC = { guid = "G2", name = "Tilly", player = true, friend = true, level = 24, noClass = true }
    S.tradeSlots = {}
    M.Fire("TRADE_SHOW")
    eq((ns.Share.PartnerClass()), "PRIEST", "class found by first name in the group")
    M.Fire("TRADE_CLOSED")
    -- not in the group any more: remembered from before
    ns.Share.RememberGroup()
    S.units.party2 = nil
    eq((ns.Share.PartnerClass()), "PRIEST", "class remembered")
    -- nobody knows: flat amounts and a chat line
    S.units.NPC = { guid = "Z", name = "Zed", player = true, friend = true, level = 24, noClass = true }
    lines = {}
    S.tradeSlots = {}
    M.Fire("TRADE_SHOW"); M.RunTimers(); M.RunTimers() -- still "Also fill ordinary trades"
    truthy(lines[1] and lines[1]:find("Couldn't tell Zed's class", 1, true), "unknown class said once")
    truthy(S.tradeSlots[1] and S.tradeSlots[1].count == "all", "flat 20 water")
    M.Fire("TRADE_CLOSED")
    -- option off again: an ordinary trade stays empty; the trade-window button still works
    ns.db.char.share.autoFill = false
    S.units.NPC = S.units.party1
    S.tradeSlots = {}
    M.Fire("TRADE_SHOW"); M.RunTimers()
    eq(S.tradeSlots[1], nil, "auto-fill off")
    ns.Share.Fill(true); M.RunTimers(); M.RunTimers()
    truthy(S.tradeSlots[1], "your click fills it")
    M.Fire("TRADE_CLOSED")
    ns.db.char.share.button = false
    ns.Print = realPrint
    S.units, S.target, S.tradeSlots = {}, true, {}
    S.bagSlots, S.bagStacks = {}, nil
    ns.db.global.classCache = {}
    ns.Conjure.ClearCache()
    forget()
end)

test("portals & teleports: own faction only, travel bar of secure buttons", function()
    forget()
    S.level = 40
    local t = ns.Travel.ForFaction("Alliance", 40)
    truthy(#t.teleport > 0, "Alliance teleports in research")
    for _, kind in ipairs({ "teleport", "portal" }) do
        for _, e in ipairs(t[kind]) do truthy(e.rec.faction ~= "Horde", "no Horde: " .. e.rec.name) end
    end
    eq(#ns.Travel.ForFaction("Alliance", 40).teleport, #t.teleport)
    know(t.teleport[1].rec.name)
    ns.TravelBar.Show()
    truthy(ns.TravelBar.IsShown(), "bar shown")
    local b1 = _G.ParzellesTravelButton1
    eq(b1:GetAttribute("type"), "macro")
    eq(b1:GetAttribute("macrotext"), "/cast " .. t.teleport[1].rec.name)
    S.bind = t.teleport[1].rec.city or t.teleport[1].rec.name:match(":%s*(.+)$")
    local refreshed = ns.Travel.ForFaction("Alliance", 40)
    truthy(ns.Travel.HearthHint(refreshed.teleport), "hearth hint when bound to a teleport city")
    S.bind = nil
    M.texts = {}
    ns.UI.Open("leveling", "Portals & teleports")
    truthy(textHas("Travel bar"))
    local dal
    for _, e in ipairs(refreshed.teleport) do if e.rec.name == "Teleport: Dalaran" then dal = e.rec end end
    truthy(dal and dal.unconfirmed, "Teleport: Dalaran kept but flagged unconfirmed")
    truthy(textHas("single db.icy-veins page"), "flag shown in game")
    for _, txt in ipairs(M.texts) do truthy(not txt:find("Orgrimmar", 1, true), "Horde city shown: " .. txt) end
    S.combat = true
    ns.TravelBar.Hide()
    truthy(ns.TravelBar.IsShown(), "can't close secure bar in combat")
    S.combat = false
    ns.TravelBar.Hide()
    truthy(not ns.TravelBar.IsShown())
    forget()
    S.level = 24
end)

test("CC tracker: polymorph timer and early break warning", function()
    forget()
    know("Polymorph")
    local polyId = ns.Rotation.SpellId("Polymorph")
    S.spellNames = { [polyId] = "Polymorph" }
    S.target, S.targetName, S.targetGUID = true, "Kobold", "MOB1"
    S.targetAuras = {}
    S.time = 2000
    M.Fire("UNIT_SPELLCAST_SENT", "player", "Kobold", "cast", polyId)
    ns.CC.OnCast(polyId, 2000)
    S.targetAuras = { Polymorph = { expirationTime = 2050 } }
    ns.CC.Scan(2001)
    eq(ns.CC.Current().state, "active")
    truthy(ns.CC.StatusText(2010):find("Kobold 40s", 1, true), ns.CC.StatusText(2010))
    local said = {}
    local realPrint = ns.Print
    ns.Print = function(m) table.insert(said, tostring(m)) end
    S.targetAuras = {}
    ns.CC.Scan(2010)
    ns.Print = realPrint
    eq(ns.CC.Current().state, "broken")
    truthy(table.concat(said, "\n"):find("broke early", 1, true), "break warning")
    -- hidden auras degrade gracefully
    ns.CC.OnCast(polyId, 2100)
    local realFind = ns.Auras.Find
    ns.Auras.Find = function() return nil end
    ns.CC.Scan(2101)
    eq(ns.CC.Current().state, "hidden")
    truthy(ns.CC.StatusText(2101):find("hidden", 1, true))
    ns.Auras.Find = realFind
    ns.CC.Reset()
    S.spellNames, S.targetName, S.targetGUID, S.time = nil, nil, nil, nil
    forget()
end)

test("summary tips", function()
    local knows = function() return true end
    local f = { duration = 20, manaStart = 90, manaEnd = 10, casts = { ["Arcane Blast"] = 6 }, order = { "Arcane Blast" }, hidden = 0 }
    local tips = table.concat(ns.Summary.Tips(f, "Arcane", "solo", knows), "\n")
    truthy(tips:find("Arcane Missiles", 1, true), tips)
    truthy(tips:find("wand", 1, true), "wand tip at low mana")
    f = { duration = 20, manaStart = 90, manaEnd = 60, casts = { ["Frost Nova"] = 1, Frostbolt = 4 }, order = {}, hidden = 0 }
    truthy(table.concat(ns.Summary.Tips(f, "Frost", "solo", knows), "\n"):find("Ice Lance", 1, true))
    f = { duration = 20, manaStart = 90, manaEnd = 10, casts = { Fireball = 5 }, order = {}, hidden = 2 }
    tips = table.concat(ns.Summary.Tips(f, "Fire", "dungeon", knows, 1), "\n")
    truthy(tips:find("Pyroblast", 1, true)); truthy(tips:find("mana gem", 1, true)); truthy(tips:find("hidden", 1, true))
    ns.Summary.Start(0, 90)
    eq(ns.Summary.Finish(2, 90), nil, "too short")
end)

test("changes: research baseline unread, mark read", function()
    local n = ns.Changes.UnreadCount()
    truthy(n >= 3, "research changes")
    ns.Changes.MarkRead(ns.Changes.All()[1])
    eq(ns.Changes.UnreadCount(), n - 1)
    ns.Changes.MarkAllRead()
    eq(ns.Changes.UnreadCount(), 0)
end)

test("learn the mage is gone: no tab, no slash, no toasts, no shipped lessons", function()
    eq(ns.Learn, nil, "no Learn module")
    eq(ns.Data.Learn, nil, "no Data/Learn.lua")
    eq(ns.Panels.learn, nil, "no Learn panel")
    for _, group in ipairs(ns.UI.NAV) do
        for _, key in ipairs(group.keys) do truthy(key ~= "learn", "no Learn in the sidebar") end
        truthy(group.title ~= "Learn", "no Learn group")
    end
    for line in io.lines("ParzellesAddon.toc") do
        truthy(not line:find("Learn", 1, true), "toc still loads: " .. line)
    end
    local printed = {}
    local realPrint = ns.Print
    ns.Print = function(m) table.insert(printed, tostring(m)) end
    SlashCmdList.PARZELLESADDON("learn")
    ns.Print = realPrint
    truthy(printed[1] and printed[1]:find("talents|news|settings]", 1, true) and not printed[1]:find("learn", 1, true),
        "learn is no longer a command: help shows instead")
    -- a level-up shows no "New lesson" toast
    M.texts = {}
    M.Fire("PLAYER_LEVEL_UP", 24)
    M.RunTimers()
    truthy(not textHas("New lesson"), "no lesson toast")
    -- search jumps to the Trainer for spells
    local hit = ns.UI.Search("frostbolt")[1]
    truthy(hit and hit.kind == "Spell")
    hit.open()
    eq(ns.db.char.window.tab, "leveling")
end)

test("reminders", function()
    forget()
    know("Arcane Intellect"); know("Frost Armor")
    S.auras = { ["Frost Armor"] = true }
    S.level = 24
    local miss = ns.Reminders.Missing()
    local labels = {}
    for _, r in ipairs(miss) do labels[r.label] = true end
    truthy(not labels["Arcane Intellect"], "AI is the buff button's job: no second pop-up")
    truthy(labels["Wand equipped"], "wand missing")
    truthy(not labels["Armor spell"], "armor up")
    ns.db.char.intellect.enabled = false
    labels = {}
    for _, r in ipairs(ns.Reminders.Missing()) do labels[r.label] = true end
    truthy(labels["Arcane Intellect"], "buff button off: the reminder takes over")
    ns.db.char.intellect.enabled = true
    ns.db.char.buffs.watch.intellect = false
    labels = {}
    for _, r in ipairs(ns.Reminders.Missing()) do labels[r.label] = true end
    truthy(labels["Arcane Intellect"], "not watched on the button: reminder")
    ns.db.char.buffs.watch.intellect = true
    S.auras = {}
    forget()
end)

test("every panel and sub-tab renders for every spec (level 24 and level 8)", function()
    for _, lvl in ipairs({ 24, 8, 60 }) do
        S.level = lvl
        for _, spec in ipairs(ns.SPEC_ORDER) do
            ns.DB.SetSpec(spec)
            renderAll(spec .. "@" .. lvl)
            renderSubs(spec .. "@" .. lvl)
        end
    end
    S.level = 24
    eq(#ns.PanelOrder, 7, "7 screens (the Learn tab is gone)")
    for _, old in ipairs({ "overview", "training", "quests", "mounts", "reminders", "sources", "options", "changes", "portals", "cc", "mana", "conjure" }) do
        ns.UI.Open(old)
    end
    truthy(#ns.UI.Search("frost") > 0, "search finds Frost spells")
    eq(#ns.UI.Search("f"), 0, "search needs 2+ characters")
end)

test("no Priest or Andric text anywhere in the window", function()
    local bad = {}
    for _, spec in ipairs(ns.SPEC_ORDER) do
        ns.DB.SetSpec(spec)
        for key, list in pairs(SUBS) do
            for _, sub in ipairs(list) do
                M.texts = {}
                ns.UI.Open(key, sub)
                for _, t in ipairs(M.texts) do
                    -- The hand-out class table and its reset tip name the Priest class on purpose.
                    local classRow = t == "Priest" or t:find("^Priest 60/20;")
                    if t:find("Andric", 1, true) or (t:find("Priest", 1, true) and not classRow) then bad[#bad + 1] = key .. "/" .. sub .. ": " .. t end
                end
            end
        end
    end
    eq(#bad, 0, table.concat(bad, "\n"))
end)

test("talent builds decode onto Forever's trees", function()
    eq(#ns.Data.TalentTrees, 3, "three trees")
    local valid, valid60 = 0, 0
    for _, b in ipairs(ns.Data.DecodedBuilds) do
        if b.valid then
            valid = valid + 1
            for ti, tree in ipairs(ns.Data.TalentTrees) do
                eq(#b.trees[ti].points, #tree.talents, "points per talent")
                for i, t in ipairs(tree.talents) do truthy(b.trees[ti].points[i] <= t.max_rank) end
            end
            if b.level == 60 then valid60 = valid60 + 1 eq(b.total, 51) end
            truthy(b.total <= 51)
        else
            truthy(b.reason and b.reason ~= "", "invalid builds say why")
        end
    end
    truthy(valid > 0, "at least one build draws")
    for _, spec in ipairs(ns.SPEC_ORDER) do
        ns.DB.SetSpec(spec)
        M.texts = {}
        ns.UI.Open("talents")
        truthy(textHas("points (level"), spec .. " build summary line")
    end
end)

test("gear: the other faction's items aren't suggested", function()
    eq(ns.GearOtherFaction({ faction = "Horde" }), true, "Alliance player, Horde-only item")
    eq(ns.GearOtherFaction({ faction = "Alliance" }), false)
    eq(ns.GearOtherFaction({ faction = "Both" }), false)
    eq(ns.GearOtherFaction({}), false)
    local staff
    for _, list in pairs(ns.Data.GearBrackets) do for _, g in ipairs(list) do if g.name == "Staff of Orgrimmar" then staff = g end end end
    truthy(staff and staff.faction == "Horde", "research marks Staff of Orgrimmar Horde-only")
end)

test("gear: my-level view vs best overall", function()
    S.level = 24
    ns.Data.GearBrackets["level 20"] = ns.Data.GearBrackets["level 20"] or {}
    table.insert(ns.Data.GearBrackets["level 20"], { name = "Testing Robe Low", item_id = 8801, source = "Test Dungeon" })
    table.insert(ns.Data.GearBrackets["level 20"], { name = "Testing Robe High", item_id = 8802, source = "Test Dungeon" })
    S.itemInfo[8801] = { equipLoc = "INVTYPE_ROBE", classID = 4, subclassID = 1, minLevel = 18 }
    S.itemInfo[8802] = { equipLoc = "INVTYPE_ROBE", classID = 4, subclassID = 1, minLevel = 31 }
    S.itemLines["item:8801"] = { "Robe", "+6 Intellect", "+5 Spirit" }
    S.itemLines["item:8802"] = { "Robe", "+40 Intellect", "+30 Spirit" }
    ns.Stats.ClearCache()
    ns.DB.SetSpec("Frost")
    ns.UI.SetGearView("mine")
    M.texts = {}
    ns.UI.Open("gear")
    truthy(not textHas("Testing Robe High"), "level-31 item hidden at 24")
    ns.UI.SetGearView("best")
    M.texts = {}
    ns.UI.Refresh()
    truthy(textHas("Testing Robe High"), "best overall includes higher-level items")
    ns.UI.SetGearView("mine")
end)

test("bags: highlight + one-time announcement", function()
    ns.DB.SetSpec("Frost")
    S.level = 30
    S.bagSlots = { [0] = { NEW, PLATE } }
    S.bagStacks = {}
    ns.Bags.Reset()
    local printed = 0
    local realPrint = ns.Print
    ns.Print = function(m) if tostring(m):find("Upgrade in your bags", 1, true) then printed = printed + 1 end end
    local found = ns.Bags.Scan(false)
    eq(#found, 1, "robe is an upgrade, plate is not")
    ns.Bags.Scan(false)
    eq(printed, 1, "announced once")
    ns.Print = realPrint
    ns.Bags.RefreshAll()
    truthy(rawget(M.bagButtons[1], "ParzellesUpgrade") and rawget(M.bagButtons[1], "ParzellesUpgrade").__shown, "upgrade highlighted")
    truthy(not (rawget(M.bagButtons[2], "ParzellesUpgrade") and rawget(M.bagButtons[2], "ParzellesUpgrade").__shown), "plate not highlighted")
    S.bagSlots = {}
end)

test("map pin helpers", function()
    local e = ns.Map.FindDungeonEntrance("Wailing Caverns")
    truthy(e, "entrance from client map data")
    M.waypoints = {}
    truthy(ns.Map.SetWaypoint(e.mapID, e.x, e.y, "WC"))
    eq(M.waypoints[1].mapID, 10); eq(M.superTracked, true)
end)

test("About names Parzelle Starfall", function()
    M.texts = {}
    SlashCmdList.PARZELLESADDON("about")
    truthy(textHas("Parzelle Starfall"), "About tab shows Parzelle's full name")
    truthy(textHas("parzelles-addon.myazerothlife.com"), "website link")
end)

test("slash commands", function()
    SlashCmdList.PARZELLESADDON("spec fire")
    eq(ns.DB.ActiveSpec(), "Fire")
    SlashCmdList.PARZELLESADDON("profile")
    eq(ns.DB.ActiveId(), "B")
    SlashCmdList.PARZELLESADDON("profile A")
    for _, cmd in ipairs({ "gear", "portals", "cc", "mana", "conjure", "conjure debug", "buff debug", "share menu", "share reset", "bar", "bogus", "" }) do SlashCmdList.PARZELLESADDON(cmd) end
end)

test("events: level up, combat, casts", function()
    S.level = 26
    M.Fire("PLAYER_LEVEL_UP", 26)
    S.combat = true
    M.Fire("PLAYER_REGEN_DISABLED")
    M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", ns.Rotation.SpellId("Frostbolt"))
    S.time = 1030
    S.combat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    M.Fire("SPELLS_CHANGED")
    M.Fire("UNIT_AURA", "player")
    M.Fire("UNIT_AURA", "target")
    M.Fire("PLAYER_TARGET_CHANGED")
    M.Fire("PLAYER_EQUIPMENT_CHANGED")
    M.Fire("BAG_UPDATE_DELAYED")
    M.RunTimers()
    S.time = nil
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
