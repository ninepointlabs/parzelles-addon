-- Settings: General · Mage buttons · Supplies · Tooltips & bags · Reminders · About the data · About.
local _, ns = ...
local UI = ns.UI

UI.SettingsSections = UI.SettingsSections or {}
local S = UI.SettingsSections

local TABS = { "General", "Mage buttons", "Supplies", "Tooltips & bags", "Reminders", "About the data", "About" }
local tab = "General"

S.General = function(L, c)
    local g, ch = ns.db.global, ns.db.char
    L:Label("Specs & dual spec")
    for _, id in ipairs(ns.DB.PROFILE_IDS) do
        local p = ns.DB.Profile(id)
        local items = {}
        for _, spec in ipairs(ns.SPEC_ORDER) do
            table.insert(items, { label = spec, active = p.spec == spec, onClick = function()
                ns.DB.SetSpec(spec, id)
                UI.Refresh()
            end })
        end
        L:Text(("Profile %s · talent spec %s%s"):format(id, id == "A" and "1" or "2", ns.DB.ActiveId() == id and (UI.Hex(UI.C.good) .. "  (active)|r") or ""))
        L:Buttons(items, 110)
    end
    local cb = L:Check("Switch profile automatically with my talent spec", ch.autoSwitch, function(v)
        ch.autoSwitch = v
        if v then ns.DualSpec.Sync() end
        UI.Refresh()
    end, "Swapping talent specs (dual spec, level 40) swaps the addon profile: spec 1 -> A, spec 2 -> B.")
    if not ns.DualSpec.IsAvailable() then
        cb:Disable()
        L:Text(UI.Hex(UI.C.dim) .. "This client doesn't expose the talent-group API.|r", { size = 12, indent = 30 })
    else
        local grp = ns.DualSpec.ActiveGroup()
        L:Text(UI.Hex(UI.C.dim) .. (ns.DualSpec.HasDualSpec() and ("Dual spec learned. Active talent spec: " .. tostring(grp or "?") .. ".")
            or "Dual spec not learned yet (level 40, at your class trainer). Profile B is ready for it.") .. "|r", { size = 12, indent = 30 })
    end

    L:Label("Rotation helper & fight summary")
    L:Check("Show the on-screen rotation helper", ch.rotation.enabled, function(v) ch.rotation.enabled = v ns.Fire("HUD_TOGGLE") end)
    L:Check("Only in combat", ch.rotation.showInCombatOnly, function(v) ch.rotation.showInCombatOnly = v ns.Fire("HUD_TOGGLE") end)
    L:Check("Post-fight summary in chat", ch.summary.enabled, function(v) ch.summary.enabled = v end)
    L:Buttons({ { label = "Reset helper position", onClick = function() ch.rotation.point = nil ns.Fire("HUD_RESET") end } })

    L:Label("Window")
    L:Check("Show minimap button", not g.minimap.hide, function(v) g.minimap.hide = not v ns.Fire("MINIMAP_TOGGLE") end)
    L:Check("Debug messages", g.debug, function(v) g.debug = v end)
    L:Text(UI.Hex(UI.C.dim) .. "Slash: /parzelle (or /mage) · /parzelle spec arcane|fire|frost · /parzelle rotation · /parzelle portals · /parzelle conjure|buff key · /parzelle share · /parzelle supplies|r", { size = 12 })
end

-- Cycle a setting through steps (button label "Keep 20" -> next value).
local function cycle(cfgT, key, steps, after)
    return function()
        local nextV = steps[1]
        for i, v in ipairs(steps) do if v == cfgT[key] then nextV = steps[i + 1] or steps[1] end end
        cfgT[key] = nextV
        if after then after() end
        UI.Refresh()
    end
end

local function keyRow(L, key, what, startCapture, clear)
    L:Row({ title = what .. " key", sub = key and "Pressing it presses the button, even if the key is bound to something else in Blizzard's menu." or "No key set (none by default).",
        right = key and (UI.Hex(UI.C.good) .. key .. "|r") or (UI.Hex(UI.C.dim) .. "none|r") })
    L:Buttons({
        { label = "Set key", onClick = startCapture, tip = "Press any key (Shift/Ctrl/Alt combos work). Esc cancels." },
        { label = "Clear key", onClick = function() clear(nil) UI.Refresh() end },
    })
end

S["Mage buttons"] = function(L, c)
    local cfg, ai, bf = ns.db.char.conjure, ns.db.char.intellect, ns.db.char.buffs
    L:Text("Conjure, Refresh and Buff side by side on one small bar (plus Hand out, if you turn it on in Settings > Supplies). Each shows up once you know its spell. The bar is locked; press Move bar to drag it.", { size = 13 })
    L:Buttons({
        { label = ns.MageBar.IsLocked() and "Move bar" or "Done", onClick = function() ns.MageBar.SetLocked(not ns.MageBar.IsLocked()) UI.Refresh() end,
            tip = "Unlocked, the bar shows a drag strip and every button, even idle ones. /parzelle bar move · /parzelle bar done" },
        { label = "Reset bar position", onClick = function() ns.MageBar.ResetPosition() end },
    })

    -- Conjure
    L:Label("Conjure")
    L:Text("One button for both: left-click conjures food, right-click conjures water, Shift+click a mana gem. Its icon is split the same way (food left, water right); a half lights up while you're below its target. Your key, or a middle-click, makes whatever you're shortest on: a mana gem if you have none, then water, then food.", { size = 12 })
    L:Check("Show the Conjure button", cfg.enabled, function(v)
        if InCombatLockdown() then ns.Print("Out of combat only.") return end
        cfg.enabled = v
        ns.ConjureButton.Refresh()
    end)
    L:Check("Remind me after login when I'm low", cfg.loginNudge, function(v) cfg.loginNudge = v end)
    local counts = ns.Conjure.Counts()
    for _, kind in ipairs({ "water", "food", "gem" }) do
        local spell = ns.Conjure.KnownSpell(kind)
        L:Row({ icon = ns.Conjure.ICONS[kind], title = (ns.Conjure.LABELS[kind]:gsub("^%l", string.upper)) .. ": " .. (counts[kind] or 0) .. " in bags",
            sub = spell and ("Casts " .. spell) or "You don't know this conjure spell yet.",
            button = { label = "Keep " .. (cfg[kind] or 0), onClick = cycle(cfg, kind, kind == "gem" and { 0, 1 } or { 0, 10, 20, 40, 60, 80, 120, 200 },
                function() if not InCombatLockdown() then ns.ConjureButton.Update() ns.SupplyControl.Update() end end) } })
    end
    L:Text(UI.Hex(UI.C.dim) .. "Big stockpiles (say 200 water and 80 food) work too: click Keep to step through.|r", { size = 12 })
    keyRow(L, cfg.key, "Conjure", ns.ConjureButton.StartKeyCapture, ns.ConjureButton.SetKey)

    -- Refresh
    local rf = ns.db.char.refresh
    L:Label("Refresh button")
    L:Text("Eat and drink from your bags: left-click eats, right-click drinks, middle-click (or your key) does both. Its icon shows the food on the left and the drink on the right; it uses the best you can, never your buff food.", { size = 12 })
    L:Check("Show the Refresh button", rf.enabled, function(v)
        if InCombatLockdown() then ns.Print("Out of combat only.") return end
        rf.enabled = v
        ns.RefreshButton.Refresh()
    end)
    keyRow(L, rf.key, "Refresh (eat and drink)", ns.RefreshButton.StartKeyCapture, ns.RefreshButton.SetKey)

    -- Buffs
    L:Label("Buff button")
    L:Text("One press does the next thing on the list: your own buffs first (missing, or about to run out), then your buff food and weapon oil, then the next friendly player who needs Arcane Intellect: your group, your target, then players with friendly nameplates shown (Shift+V). Shift-click skips something for 2 minutes. Out of combat only.", { size = 12 })
    L:Check("Show the buff button", ai.enabled, function(v)
        if InCombatLockdown() then ns.Print("Out of combat only.") return end
        ai.enabled = v
        ns.BuffButton.Refresh()
        ns.Fire("REMINDERS_CHANGED")
    end)
    L:Check("Buff other players too", bf.others, function(v) bf.others = v end,
        "Out of combat. Strangers only get Arcane Intellect, never someone flagged for PvP unless you are. Warriors and Rogues don't get Intellect.")
    L:Check("Hide the button when there's nothing to do", bf.hideIdle, function(v)
        bf.hideIdle = v
        if not InCombatLockdown() then ns.BuffButton.Refresh() end
    end, "It still shows while the bar is unlocked (Move bar), or with /parzelle buff test.")
    L:Check("Play a sound when one of my buffs drops", bf.sound, function(v) bf.sound = v end)
    L:Check("Ding when Camp Benefits lands", bf.campDing, function(v) bf.campDing = v end, "A sound and a short chat line when you sit by a camp fire and the buff starts.")
    L:Row({ title = "Warn before a buff runs out", sub = "Rebuff yourself when this much time is left.",
        button = { label = bf.warn .. " sec", onClick = cycle(bf, "warn", ns.Buffs.WARN_STEPS) } })

    L:Label("Which buffs")
    local w = bf.watch
    local function watch(label, key, tip)
        L:Check(label, w[key], function(v) w[key] = v ns.Fire("REMINDERS_CHANGED") end, tip)
    end
    watch("Arcane Intellect (you and others)", "intellect")
    watch("Armor (you)", "armor")
    watch("Ice Barrier (you, Frost only)", "iceBarrier", "Only while your active profile is Frost and you know Ice Barrier; waits for its cooldown.")
    watch("Amplify Magic (you and your group)", "amplify", "Off by default: situational.")
    watch("Dampen Magic (you and your group)", "dampen", "Off by default: situational. Amplify and Dampen don't stack, so only one is kept up.")
    local armors = { { label = "Auto", active = bf.armor == "auto", onClick = function() bf.armor = "auto" UI.Refresh() end,
        tip = "Ice Armor (or Frost Armor) for safety; Mage Armor when your profile is Arcane." } }
    for _, n in ipairs(ns.Buffs.ARMORS) do
        table.insert(armors, { label = n .. (ns.Buffs.Knows(n) and "" or " (not known)"), active = bf.armor == n,
            onClick = function() bf.armor = n UI.Refresh() end })
    end
    L:Text("Armor to keep up (one at a time):", { size = 12 })
    L:Buttons(armors)
    L:Check("Use Arcane Brilliance when " .. ai.brillianceMin .. "+ of my party need Intellect", ai.brilliance, function(v) ai.brilliance = v end,
        "Only if your spellbook has Arcane Brilliance and you carry Arcane Powder. Party only, not raids.")
    L:Note("Arcane Brilliance: no WoW Forever source mentions it (only a Burning Crusade level-70 trainer list does). The button uses it only if your spellbook has it.")
    L:Text(UI.Hex(UI.C.dim) .. "Mana Shield, Fire Ward and Frost Ward are short combat shields, so they're not on the button.|r", { size = 12 })

    L:Label("Buff food & weapon")
    L:Check("Offer buff food when Well Fed is missing", bf.food, function(v) bf.food = v end, "Out of combat and not mounted. The best buff food in your bags.")
    L:Check("While leveling, experience food first", bf.xpFood, function(v) bf.xpFood = v end, "Food that adds experience from kills beats stat food below the level cap (biggest % wins).")
    local order = bf.statOrder or ns.Consumables.DefaultStatOrder(ns.DB.ActiveSpec())
    local items = {}
    for i, key in ipairs(order) do
        table.insert(items, { label = i .. ". " .. (ns.Consumables.STAT_LABELS[key] or key), onClick = function()
            if i == 1 then return end
            local o = {}
            for j, k in ipairs(order) do o[j] = k end
            o[i - 1], o[i] = o[i], o[i - 1]
            bf.statOrder = o
            UI.Refresh()
        end, tip = "Click to move it up." })
    end
    L:Text("Stat order for buff food (click a stat to move it up):", { size = 12 })
    L:Buttons(items)
    L:Buttons({ { label = "Default order for my spec", onClick = function() bf.statOrder = nil UI.Refresh() end } })
    L:Check("Offer weapon oils and stones", bf.weapon, function(v) bf.weapon = v end, "Wizard and mana oils first for a caster; stones only if they suit your weapon.")
    L:Check("Fishing lures on a fishing pole", bf.lures, function(v) bf.lures = v end)
    L:Check("Tell me when I've used my last crafted one", bf.craftNote, function(v) bf.craftNote = v end, "\"You can make more with Enchanting\", if you know the profession.")
    L:Buttons({ { label = "Preview the button", onClick = function()
        if InCombatLockdown() then return end
        ns.BuffButton.TogglePreview()
    end, tip = "Keeps the buff button on the bar even when there's nothing to do (/parzelle buff test)." } })
    keyRow(L, ai.key, "Buff button", ns.BuffButton.StartKeyCapture, ns.BuffButton.SetKey)

    L:Space(6)
    L:Text(UI.Hex(UI.C.dim) .. "Pick keys your desktop doesn't use (on Omarchy, Super combos belong to the desktop, so they're never offered). What the secure buttons cast and their keys only change out of combat (Blizzard rule).|r", { size = 12 })
    for _, cf in ipairs(ns.Data.Conflicts or {}) do
        local t = (cf.topic or ""):lower()
        if t:find("gem") or t:find("conjure") then L:Note(cf.topic .. ": " .. cf.detail) end
    end
    L:Note("Conjured items are recognised by their tooltip ('Conjured Item' plus what they restore), because Forever's conjured food and water names aren't in the research yet.")
    L:Note("Ritual of Refreshment (the conjured table) isn't included: the only source is a Burning Crusade level-70 trainer list, nothing for Forever.")
end

S.Supplies = function(L, c)
    local sh, sc, q = ns.db.char.share, ns.db.char.supply, ns.db.char.quickBar

    -- Hand out
    L:Label("Hand out food & water")
    L:Text("Right-click a player (their portrait, party or raid frame, or name in chat) and choose Refreshments trade. The trade opens and fills itself with that player's class amounts below; you press Trade. Ordinary trades stay empty.", { size = 12 })
    L:Check("Also fill ordinary trades", sh.autoFill, function(v) sh.autoFill = v end,
        "Off by default. On: every trade window fills itself, whoever opens it. \"Add food & water\" on the trade window fills one when you want it.")
    L:Check("Hand out button on the mage bar", sh.button, function(v)
        if InCombatLockdown() then ns.Print("Out of combat only.") return end
        sh.button = v
        sh.enabled = true
        ns.ShareButton.Refresh()
    end, "Optional. Left-click opens a trade with your target or the next person in your group; right-click picks someone (with their mana).")
    L:Check("Amounts by class", sh.useClassRules, function(v) sh.useClassRules = v UI.Refresh() end,
        "Off: everyone gets the same amounts (below), and no water for classes without mana.")

    if sh.useClassRules then
        L:Label("Per class (water · food; 0 = none)")
        L:Columns({ 0.5, 0.5 })
        local half = math.ceil(#ns.Share.CLASS_ORDER / 2)
        for i, class in ipairs(ns.Share.CLASS_ORDER) do
            if i == half + 1 then L:NextColumn() end
            local rule = sh.classRules[class]
            L:Text(ns.Share.CLASS_LABELS[class], { size = 12 })
            L:Buttons({
                { label = "Water " .. rule.water, onClick = cycle(rule, "water", { 0, 10, 20, 40, 60, 80, 100 }) },
                { label = "Food " .. rule.food, onClick = cycle(rule, "food", { 0, 10, 20, 40, 60 }) },
            })
        end
        L:EndColumns()
        L:Buttons({ { label = "Reset class amounts to defaults", onClick = function()
            for class, d in pairs(ns.DB.CLASS_RULES) do sh.classRules[class] = { water = d.water, food = d.food } end
            UI.Refresh()
        end, tip = "Priest 60/20; Mage, Warlock, Druid, Paladin, Shaman 40/20; Hunter 20/40; Warrior, Rogue 0/40." } })
    end
    local totals = ns.Share.Totals()
    L:Label(sh.useClassRules and "When the class is unknown" or "Per trade")
    L:Row({ icon = ns.Conjure.ICONS.water, title = "Water", sub = totals.water .. " conjured water in your bags. Never given to Warriors or Rogues.",
        button = { label = "Give " .. sh.water, onClick = cycle(sh, "water", { 0, 5, 10, 20, 40, 60 }) } })
    L:Row({ icon = ns.Conjure.ICONS.food, title = "Food", sub = totals.food .. " conjured food in your bags.",
        button = { label = "Give " .. sh.food, onClick = cycle(sh, "food", { 0, 5, 10, 20, 40 }) } })
    L:Check("Group line (Hand out menu > Tell the group; whispers people who are too far)", sh.announce, function(v) sh.announce = v end,
        "Off by default. Only ever sent when you click.")
    L:Text(UI.Hex(UI.C.dim) .. "The line: \"" .. sh.message .. "\"|r", { size = 12, indent = 30 })
    L:Text(UI.Hex(UI.C.dim) .. "Each person gets the best rank they can use (the item's required level). The class comes from the trade, or by matching the name against your target, group, guild, friends and players seen before. The final Trade click is always yours (Blizzard rule).|r", { size = 12 })

    -- Supply control
    L:Label("Supply control")
    L:Text("A small separate pair of buttons: Conjure Water and Conjure Food, with your stock on them. Handy if you want them apart from the mage bar.", { size = 12 })
    local function scRefresh() if InCombatLockdown() then ns.Print("Changes apply when combat ends.") end ns.SupplyControl.Refresh() end
    L:Check("Show the supply control", sc.enabled, function(v) sc.enabled = v scRefresh() end)
    L:Check("Locked", sc.locked, function(v) sc.locked = v scRefresh() end, "Unlock to drag it by the strip on top.")
    L:Check("Stock badges", sc.badges, function(v) sc.badges = v ns.SupplyControl.Update() end)
    L:Buttons({
        { label = "Size " .. math.floor((sc.scale or 1) * 100) .. "%", onClick = cycle(sc, "scale", { 0.8, 1, 1.2, 1.5 }, scRefresh) },
        { label = "Reset position", onClick = function() ns.SupplyControl.ResetPosition() end },
    })

    -- Quick Bar
    L:Label("Quick Bar")
    L:Text("One button per kind of consumable, showing the best one in your bags. Click to use that stack. Buff food is only eaten from its own button.", { size = 12 })
    local function qbRefresh() if InCombatLockdown() then ns.Print("Changes apply when combat ends.") end ns.QuickBar.Refresh() end
    L:Check("Show the Quick Bar", q.enabled, function(v) q.enabled = v qbRefresh() end, "Hidden and not updating while off; its place and layout are kept.")
    L:Check("Locked", q.locked, function(v) q.locked = v end, "Unlock to drag the bar.")
    L:Check("Vertical", q.vertical, function(v) q.vertical = v qbRefresh() end)
    L:Check("Keep empty kinds (greyed out)", q.keepEmpty, function(v) q.keepEmpty = v qbRefresh() end)
    L:Check("Use the smallest stack first", q.smartStacks, function(v) q.smartStacks = v qbRefresh() end, "When two stacks are equally good, finish the small one first so your bags stay tidy.")
    L:Columns({ 0.5, 0.5 })
    for i, cat in ipairs(ns.Consumables.CATEGORIES) do
        if i == 6 then L:NextColumn() end
        L:Check(ns.Consumables.LABELS[cat] .. UI.Hex(UI.C.dim) .. " (" .. ns.Consumables.Count(cat) .. ")|r", q.show[cat], function(v) q.show[cat] = v qbRefresh() end)
    end
    L:EndColumns()
    local profiles = {}
    for _, key in ipairs(ns.Consumables.PROFILE_ORDER) do
        table.insert(profiles, { label = ns.Consumables.PROFILE_LABELS[key], active = q.profile == key, onClick = function() q.profile = key qbRefresh() UI.Refresh() end })
    end
    L:Text("Buff food on the Quick Bar is picked for:", { size = 12 })
    L:Buttons(profiles)
    local foods, seen = {}, {}
    for _, e in ipairs(ns.Consumables.Last().byCat.buffFood or {}) do
        if not seen[e.itemID] then seen[e.itemID] = true table.insert(foods, e) end
    end
    if #foods > 0 then
        L:Text("Favorite buff foods (always picked first):", { size = 12 })
        for _, e in ipairs(foods) do
            L:Check((e.name or ("Item " .. e.itemID)), q.favorites[e.itemID], function(v) q.favorites[e.itemID] = v or nil qbRefresh() end)
        end
    end
    L:Buttons({
        { label = "Rescan bags", onClick = function() ns.Consumables.Scan() UI.Refresh() end },
        { label = "Reset Quick Bar position", onClick = function() ns.QuickBar.ResetPosition() end },
    })
    L:Note("Consumables are found by known item IDs (classic-era) plus their tooltip, so new Forever items still show up. Raw meat, crafting materials and the Hearthstone are left out.")
    L:Text(UI.Hex(UI.C.dim) .. "Using Pocket Buffs or ForeverConsumables too? Turn them off, or you'll get two buff buttons and two trade fills.|r", { size = 12 })
end

S["Tooltips & bags"] = function(L, c)
    local g = ns.db.global
    L:Check("Upgrade tips on item tooltips", g.tooltip.enabled, function(v) g.tooltip.enabled = v end)
    L:Check("Show what improves (stat changes) in tooltips", g.tooltip.showStats, function(v) g.tooltip.showStats = v end)
    L:Check("Highlight upgrades in my bags", g.bags.highlight, function(v) g.bags.highlight = v ns.Bags.RefreshAll() end,
        "Glow + arrow on bag items that beat what you're wearing for your active spec and that you can equip now.")
    L:Check("Tell me when an upgrade lands in my bags", g.bags.toast, function(v) g.bags.toast = v end)
    L:Space(6)
    L:Row({ title = "Hit/crit value", sub = "How many points of spell power/healing 1% hit or crit is worth. An addon assumption, not from the research.",
        button = { label = g.percentScale .. " per 1%", onClick = function()
            local steps = { 5, 8, 10, 12, 14, 20 }
            local nextV = steps[1]
            for i, v in ipairs(steps) do if v == g.percentScale then nextV = steps[i + 1] or steps[1] end end
            g.percentScale = nextV
            ns.Stats.ClearCache()
            UI.Refresh()
        end } })
end

S.About = function(L, c)
    local version = tostring(ns.VERSION)
    if not version:match("^v") then version = "v" .. version end
    L:Row({ icon = ns.NEUTRAL_ICON, title = ns.TITLE .. " " .. version,
        sub = "The do-everything Mage companion for World of Warcraft: Forever." })
    L:Label("Named for")
    L:Row({ icon = "Interface\\Icons\\Spell_Arcane_StarFire", title = "Parzelle Starfall",
        sub = "The High Order Skyborne Mage who started it all, out of Zephras Isle. This addon was built for her and tested on her." })
    L:Text(UI.Hex(UI.C.dim) .. "If you see a Skyborne Mage handing out water and opening portals, say hello.|r", { size = 12 })
    L:Label("Links")
    L:Link("Website", "https://parzelles-addon.myazerothlife.com")
    L:Link("Source, releases and issues", "https://github.com/ninepointlabs/parzelles-addon")
    L:Label("Credits")
    L:Row({ title = "Made by Nine Point Labs", sub = "Free and open source, MIT licence." })
    L:Row({ title = "Information from Blizzard, Icy Veins and Wowhead", sub = "Credited per fact: see About the data, or the Sources & notes link on each screen." })
    L:Text(UI.Hex(UI.C.dim) .. "Parzelle's Addon is an unofficial fan project, not affiliated with or endorsed by Blizzard Entertainment. World of Warcraft and Warcraft are trademarks of Blizzard Entertainment, Inc.|r", { size = 11 })
end

UI.RegisterPanel({
    key = "settings", label = "Settings",
    setSub = function(sub) for _, t in ipairs(TABS) do if t == sub then tab = sub end end end,
    render = function(L, c)
        L:Title("Settings")
        local items = {}
        for _, t in ipairs(TABS) do
            table.insert(items, { label = t, active = tab == t, onClick = function() tab = t UI.Refresh() end })
        end
        L:Tabs(items)
        local fn = S[tab] or S.General
        fn(L, c)
    end,
})
