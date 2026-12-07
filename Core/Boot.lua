-- Events, slash commands, startup. Loaded last.
local ADDON, ns = ...

local f = CreateFrame("Frame")
ns.EventFrame = f

-- Conjure, buff and Hand out buttons (out of combat only).
function ns.RefreshMageBar()
    pcall(ns.ConjureButton.Refresh)
    pcall(ns.RefreshButton.Refresh)
    pcall(ns.BuffButton.Refresh)
    pcall(ns.ShareButton.Refresh)
end

-- Supply control and Quick Bar (out of combat; they defer themselves in combat).
function ns.RefreshSupplies()
    pcall(ns.SupplyControl.Refresh)
    pcall(ns.QuickBar.Refresh)
end

local function OnLogin()
    if ns.disabled then
        ns.Print(("This addon is for WoW Forever only (needs WOW_PROJECT_ID %d, this client reports %s). It will stay off."):format(
            ns.FOREVER_PROJECT_ID, tostring(WOW_PROJECT_ID)))
        return
    end
    ParzellesAddonDB, ParzellesAddonCharDB = ns.DB.Init(ParzellesAddonDB, ParzellesAddonCharDB)
    local _, class = UnitClass("player")
    ns.isMage = (class == "MAGE")

    ns.UI.MinimapButton()
    ns.UI.RegisterSettings()
    ns.Tooltip.Install() -- gear tips follow the active profile's spec
    pcall(ns.Bags.Install)
    pcall(ns.Consumables.Scan)
    ns.RefreshMageBar()
    ns.RefreshSupplies()
    pcall(ns.Share.RememberGroup)
    if ns.isMage then pcall(ns.ShareButton.InstallMenus) end
    ns.DualSpec.Register(f)

    for _, ev in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UNIT_AURA",
        "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED", "GET_ITEM_INFO_RECEIVED", "GROUP_ROSTER_UPDATE",
        "UI_ERROR_MESSAGE", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN",
        "TRADE_SHOW", "TRADE_CLOSED", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE" }) do
        pcall(f.RegisterEvent, f, ev)
    end
    pcall(f.RegisterEvent, f, "NAME_PLATE_UNIT_ADDED")
    pcall(f.RegisterEvent, f, "PLAYER_FOCUS_CHANGED")
    pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "player")
    pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SENT", "player")
    pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_FAILED", "player")

    if not ns.isMage then
        ns.Print("You're not a Mage; the window still works for reading. Tooltip tips use the active profile's spec.")
    end
    ns.db.char.lastLevel = UnitLevel("player")
    C_Timer.After(2, function() pcall(ns.Buffs.WatchAuras) end) -- first look: no sound or ding for what's already up

    if ns.isMage and not ns.DB.HasChosenSpec() then
        C_Timer.After(3, function()
            local lvl = UnitLevel("player") or 1
            if lvl < 10 then
                ns.Print(("Welcome! Talents start at level 10. Pick Arcane, Fire or Frost any time; for leveling the research recommends %s (safest). (/parzelle)"):format(ns.RECOMMENDED_LEVELING_SPEC))
            else
                ns.Print("Welcome! Pick Arcane, Fire or Frost to tailor everything. (/parzelle)")
            end
            ns.UI.ShowPicker()
        end)
    end
    -- "Conjure when you log in": one nudge per login if stock is low.
    if ns.isMage and ns.db.char.conjure.loginNudge then
        C_Timer.After(8, function()
            local low = ns.Conjure.LowStock()
            if #low > 0 then
                ns.Print("Low on conjured " .. table.concat(low, ", ") .. ". Press the Conjure button (Settings > Conjure button) before you head out.")
            end
        end)
    end
    local unread = ns.Changes.UnreadCount()
    if unread > 0 then
        C_Timer.After(5, function() ns.Print(("%d unread in What's new. /parzelle news"):format(unread)) end)
    end
    ns.Hud.Refresh()
    -- Upgrades already sitting in the bags: one summary line, no toast spam.
    C_Timer.After(6, function()
        local found = ns.Bags.Scan(true)
        if #found > 0 then
            ns.Print(("|cff3fdc5a%d upgrade(s) in your bags|r for %s, highlighted in your bags: %s"):format(#found, ns.DB.ActiveSpec(), found[1].link .. (#found > 1 and " ..." or "")))
        end
        ns.Bags.RefreshAll()
    end)
end

-- Reminder toast, throttled; out of combat only.
local lastReminder = 0
local function CheckReminders(force)
    if InCombatLockdown() or not ns.db then return end
    local now = GetTime()
    if not force and now - lastReminder < 60 then return end
    local miss = ns.Reminders.Missing()
    if #miss > 0 then
        lastReminder = now
        local names = {}
        for _, r in ipairs(miss) do table.insert(names, r.label) end
        ns.Hud.Toast("Reminder", "Missing: " .. table.concat(names, ", "), miss[1].icon)
    end
end
ns.CheckReminders = CheckReminders

local refreshPending
local function SoftRefresh()
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(0.5, function()
        refreshPending = false
        ns.UI.Refresh()
        ns.UI.UpdateMinimap()
    end)
end

-- Bags: re-check highlights and announce new upgrades (throttled, out of combat).
local bagPending
local function BagRefresh()
    if bagPending then return end
    bagPending = true
    C_Timer.After(0.7, function()
        bagPending = false
        pcall(ns.Bags.RefreshAll)
        if not InCombatLockdown() then pcall(ns.Bags.Scan, false) end
    end)
end
ns.BagRefresh = BagRefresh

f:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... == ADDON then f:UnregisterEvent("ADDON_LOADED") end
        return
    end
    if event == "PLAYER_LOGIN" then
        OnLogin()
        return
    end
    if ns.disabled or not ns.db then return end
    ns.Fire("WOW_" .. event, ...)
    if event == "PLAYER_LEVEL_UP" then
        local level = ...
        ns.Training.OnLevelUp(level)
        ns.db.char.lastLevel = level
        ns.Consumables.QueueScan()
        SoftRefresh()
        BagRefresh()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.db.char.summary.enabled then ns.Summary.Start(GetTime(), ns.Auras.PowerPct("player")) end
        ns.Hud.Refresh()
    elseif event == "PLAYER_REGEN_ENABLED" then
        local fight = ns.Summary.Finish(GetTime(), ns.Auras.PowerPct("player"))
        if fight and ns.db.char.summary.enabled then
            ns.Print(("Fight %ds: %s"):format(fight.duration, ns.Summary.Text(fight)))
            for _, t in ipairs(fight.tips) do print("  |cffffd200>|r " .. t) end
        end
        ns.Hud.Refresh()
        ns.RefreshMageBar()
        C_Timer.After(1, function() pcall(ns.Buffs.WatchAuras) end)
        C_Timer.After(2, function() CheckReminders(false) end)
        SoftRefresh()
        BagRefresh()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit == "player" then
            ns.Summary.OnCast(spellID)
            pcall(ns.CC.OnCast, spellID)
        end
    elseif event == "SPELLS_CHANGED" then
        ns.RefreshMageBar()
        pcall(ns.SupplyControl.Refresh)
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" or event == "NAME_PLATE_UNIT_ADDED" then
        pcall(ns.CC.Scan)
        if event == "PLAYER_TARGET_CHANGED" then pcall(ns.Share.Remember, "target") end
    elseif event == "UNIT_AURA" then
        local unit = ...
        if unit == "player" then
            SoftRefresh()
            if not InCombatLockdown() then pcall(ns.Buffs.WatchAuras) end
        else
            pcall(ns.CC.OnAura, unit)
        end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        ns.Stats.ClearCache()
        SoftRefresh()
        BagRefresh()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        SoftRefresh() -- uncached items were never stored in the stat cache, so no clear needed
        BagRefresh()
        ns.Consumables.QueueScan() -- items whose tooltip wasn't ready get a category now
    elseif event == "BAG_UPDATE_DELAYED" then
        SoftRefresh()
        BagRefresh()
        if not InCombatLockdown() then pcall(ns.ConjureButton.Update) end
        pcall(ns.ShareButton.Update)
        pcall(ns.SupplyControl.Update)
        ns.Consumables.QueueScan()
        pcall(ns.Buffs.CheckCraftNote)
    elseif event == "GROUP_ROSTER_UPDATE" then
        if not InCombatLockdown() then pcall(ns.BuffButton.Update) end
        pcall(ns.ShareButton.Update)
        pcall(ns.Share.RememberGroup)
    end
end)
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")

ns.On("SPEC_CHANGED", function()
    ns.Stats.ClearCache()
    ns.Bags.Reset()
    BagRefresh()
    if ns.UI.UpdateMinimap then ns.UI.UpdateMinimap() end
    ns.Hud.Refresh()
end)
ns.On("HUD_TOGGLE", function() ns.Hud.Refresh() end)
ns.On("HUD_RESET", function() ns.Hud.Place() end)
ns.On("MINIMAP_TOGGLE", function() ns.UI.MinimapButton() end)
ns.On("CHANGES_READ", function() ns.UI.UpdateMinimap() end)
ns.On("TOAST", function(title, text, icon) ns.Hud.Toast(title, text, icon) end)
ns.On("CONJURE_KEY_CHANGED", function() ns.UI.Refresh() end)
ns.On("REMINDERS_CHANGED", function() CheckReminders(true) end)

local function Slash(msg)
    if ns.disabled then
        ns.Print("Disabled: WoW Forever only.")
        return
    end
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local cmd, arg = msg:match("^(%S*)%s*(.*)$")
    local tabs = { home = "home", overview = "home", rotation = "rotation", leveling = "leveling", talents = "talents",
        gear = "gear", quests = "quests", trainer = "trainer", riding = "riding", training = "training", spells = "training", mounts = "mounts", gold = "mounts",
        reminders = "reminders", news = "news", changes = "news", sources = "sources", about = "about", settings = "settings", options = "settings", config = "settings",
        portals = "portals", portal = "portals", teleports = "portals", teleport = "portals", cc = "cc", sheep = "cc", mana = "mana",
        supplies = "supplies" }
    if cmd == "" then
        ns.UI.Toggle()
    elseif cmd == "spec" then
        local want = arg ~= "" and (arg:sub(1, 1):upper() .. arg:sub(2)) or nil
        if want and ns.Specs[want] then
            ns.DB.SetSpec(want)
            ns.Print("Profile " .. ns.DB.ActiveId() .. " is now " .. want .. ".")
        else
            ns.UI.ShowPicker()
        end
    elseif cmd == "profile" or cmd == "swap" then
        local id = arg ~= "" and arg:upper() or ns.DB.OtherProfileId()
        if ns.DB.SwitchProfile(id) then ns.Print("Switched to profile " .. id .. " (" .. (ns.DB.ActiveSpec() or "no spec") .. ").") end
    elseif cmd == "hud" then
        ns.db.char.rotation.enabled = not ns.db.char.rotation.enabled
        ns.Hud.Refresh()
    elseif cmd == "reset-hud" then
        ns.db.char.rotation.point = nil
        ns.Hud.Place()
    elseif cmd == "conjure" or cmd == "water" then
        if arg == "key" then ns.ConjureButton.StartKeyCapture()
        elseif arg == "debug" then ns.ConjureButton.Debug()
        else
            local cfg = ns.db.char.conjure
            if InCombatLockdown() then ns.Print("Can't show or hide the Conjure button in combat.") return end
            cfg.enabled = not cfg.enabled
            ns.ConjureButton.Refresh()
            ns.Print("Conjure button " .. (cfg.enabled and "shown" or "hidden") .. ".")
        end
    elseif cmd == "refresh" or cmd == "eat" then
        if arg == "key" then ns.RefreshButton.StartKeyCapture()
        elseif arg == "debug" then ns.RefreshButton.Debug()
        else
            local cfg = ns.db.char.refresh
            if InCombatLockdown() then ns.Print("Can't show or hide the Refresh button in combat.") return end
            cfg.enabled = not cfg.enabled
            ns.RefreshButton.Refresh()
            ns.Print("Refresh button " .. (cfg.enabled and "shown" or "hidden") .. ".")
        end
    elseif cmd == "buff" or cmd == "buffs" or cmd == "int" or cmd == "ai" then
        if arg == "key" then ns.BuffButton.StartKeyCapture()
        elseif arg == "debug" then ns.BuffButton.Debug()
        elseif arg == "test" or arg == "preview" then
            if InCombatLockdown() then ns.Print("Out of combat only.") return end
            ns.Print("Buff button preview " .. (ns.BuffButton.TogglePreview() and "on: it stays on the bar even with nothing to do." or "off."))
        else
            local cfg = ns.db.char.intellect
            if InCombatLockdown() then ns.Print("Can't show or hide the buff button in combat.") return end
            cfg.enabled = not cfg.enabled
            ns.BuffButton.Refresh()
            ns.Print("Buff button " .. (cfg.enabled and "shown" or "hidden") .. ".")
        end
    elseif cmd == "share" or cmd == "handout" or cmd == "give" then
        if arg == "menu" or arg == "list" then ns.ShareButton.ShowMenu()
        elseif arg == "reset" then ns.Share.ResetQueue() ns.Print("Hand-out list starts over.")
        elseif arg == "toggle" then
            local cfg = ns.db.char.share
            if InCombatLockdown() then ns.Print("Can't show or hide the Hand out button in combat.") return end
            cfg.button = not cfg.button
            ns.ShareButton.Refresh()
            ns.Print("Hand out button " .. (cfg.button and "shown" or "hidden") .. ".")
        else ns.Share.HandOut() end
    elseif cmd == "bar" then
        if arg == "move" or arg == "unlock" then
            if ns.MageBar.SetLocked(false) then ns.Print("Mage bar unlocked: drag the strip above it. /parzelle bar done when you're happy.") end
        elseif arg == "done" or arg == "lock" then
            if ns.MageBar.SetLocked(true) then ns.Print("Mage bar locked.") end
        else
            ns.MageBar.ResetPosition()
            ns.Print("Mage buttons moved back to the default spot.")
        end
    elseif cmd == "quickbar" or cmd == "qb" then
        if InCombatLockdown() then ns.Print("Out of combat only.") return end
        local q = ns.db.char.quickBar
        if arg == "reset" then ns.QuickBar.ResetPosition() ns.Print("Quick Bar moved back to the default spot.") return end
        q.enabled = not q.enabled
        ns.QuickBar.Refresh()
        ns.Print("Quick Bar " .. (q.enabled and "shown" or "hidden") .. ".")
    elseif cmd == "scan" then
        ns.Consumables.Scan()
        ns.Print("Bags rescanned for consumables.")
    elseif cmd == "remind" then
        CheckReminders(true)
    elseif tabs[cmd] then
        ns.UI.Open(tabs[cmd])
    else
        ns.Print("/parzelle [home|rotation|gear|leveling|talents|news|settings] · also: trainer quests riding portals cc mana reminders sources about")
        ns.Print("/parzelle spec [arcane|fire|frost] · /parzelle profile [A|B] · /parzelle hud · /parzelle reset-hud · /parzelle remind")
        ns.Print("/parzelle conjure [key|debug] · /parzelle refresh [key|debug] · /parzelle buff [key|debug|test] · /parzelle share [menu|reset|toggle] · /parzelle bar [move|done] (no word: reset position)")
        ns.Print("/parzelle supplies · /parzelle quickbar [reset] · /parzelle scan (rescan bags)")
    end
end

SLASH_PARZELLESADDON1 = "/parzelle"
SLASH_PARZELLESADDON2 = "/mage"
SlashCmdList.PARZELLESADDON = Slash
