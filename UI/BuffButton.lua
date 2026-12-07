-- The buff button (second button on the mage bar): one press does the next
-- thing on the buff queue (Modules/Buffs.lua). Your own buffs first, then
-- your buff food and weapon oil, then the next friendly player who needs
-- Arcane Intellect (or Amplify/Dampen Magic, if you ticked them).
--
--   Click / key:   cast or use what the button shows.
--   Shift-click:   skip it for 2 minutes and move on.
--
-- Blizzard rules this follows:
--   * A secure action button does the cast or use; every one is your click or
--     key press. The addon never casts by itself.
--   * What the button does only changes out of combat. In combat it keeps the
--     last thing it had (and says so). Nothing reads buffs in combat.
--   * It casts through its own "/cast [@unit,help,nodead] Spell" line, which
--     Andric's Addon confirmed works on Forever (a type "spell" button didn't).
--     Strangers are reached with /targetexact (Forever ignores [@nameplateN]),
--     and your target is restored afterwards.
--   * Items: "/use <bag> <slot>" for buff food; a weapon oil adds "/use 16"
--     (main hand) or "/use 17" (off hand) to put it on the weapon.
local _, ns = ...
local UI = ns.UI

local BB = {}
ns.BuffButton = BB

BB.NAME = "ParzellesBuffButton"
BB.CLICK = BB.NAME
BB.ICON = "Interface\\Icons\\Spell_Holy_MagicalSentry"

local btn, cell, current
local queue = {}
local preview = false

local DIRECT = { player = true, target = true, focus = true }
function BB.IsDirectUnit(unit)
    return DIRECT[unit] or unit:match("^party%d+$") ~= nil or unit:match("^raid%d+$") ~= nil
end

-- The button's macro line for a queue entry.
function BB.MacroText(e, name, hadTarget)
    if e.kind == "item" then
        local use = ("/use %d %d"):format(e.item.bag, e.item.slot)
        if e.key == "weapon" then use = use .. "\n/use " .. (e.slot or 16) end
        return use
    end
    local spell = e.cast or e.spell
    if BB.IsDirectUnit(e.unit) or not name then return ns.MageBar.CastText(spell, e.unit) end
    return ("/targetexact %s\n/cast [@target,help,nodead] %s\n%s"):format(name, spell, hadTarget and "/targetlasttarget" or "/cleartarget")
end

-- Full name (with realm for other-realm players) for /targetexact.
local function fullName(unit)
    if GetUnitName then
        local ok, n = pcall(GetUnitName, unit, true)
        if ok and n and not ns.Auras.IsSecret(n) then return n end
    end
    return UnitName(unit)
end

function BB.ShouldShow()
    local cfg = ns.db and ns.db.char.intellect
    if not (cfg and cfg.enabled) then return false end
    for _, b in ipairs(ns.Buffs.SPELLS) do
        if (b.spell and ns.Buffs.Knows(b.spell)) then return true end
    end
    return ns.Buffs.ArmorChoice() ~= nil or ns.db.char.buffs.food or ns.db.char.buffs.weapon
end

-- Shown on the bar: there's something to do, or you asked to see it.
local function wanted()
    if not BB.ShouldShow() then return false end
    if current or preview or not ns.db.char.buffs.hideIdle or not ns.db.char.mageBar.locked then return true end
    return false
end

local function label(e)
    if e.kind == "item" then return e.key == "food" and "eat" or (e.slot == 17 and "off hand" or "main hand") end
    if e.self then return "you" end
    return e.name or "?"
end

-- Re-aim the secure button (out of combat only).
function BB.Update()
    if not btn then return end
    if InCombatLockdown() then
        btn.status:SetText(UI.Hex(UI.C.dim) .. "in combat" .. (current and (": " .. label(current)) or "") .. "|r")
        return
    end
    local list, reason = ns.Buffs.Queue()
    queue = list or {}
    current = queue[1]
    if current then
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("macrotext", BB.MacroText(current, current.unit and fullName(current.unit), UnitExists("target")))
        btn:SetAttribute("unit", current.unit)
        btn.icon:SetTexture(current.icon or BB.ICON)
        btn.status:SetText(label(current) .. (#queue > 1 and (UI.Hex(UI.C.dim) .. " +" .. (#queue - 1) .. "|r") or ""))
        local what = current.kind == "item" and (current.label or "") or (current.brilliance and "Brilliance" or current.spell)
        btn.stock:SetText(UI.Hex(current.state == "expiring" and UI.C.warn or UI.C.info) .. (what or "") .. "|r")
        ns.MageBar.SetLook(btn, true)
    else
        btn:SetAttribute("type", nil)
        btn:SetAttribute("macrotext", nil)
        btn:SetAttribute("unit", nil)
        btn.icon:SetTexture(BB.ICON)
        btn.status:SetText(UI.Hex(UI.C.dim) .. (preview and "preview" or (reason == "everyone is buffed" and "all buffed" or "none in range")) .. "|r")
        btn.stock:SetText("")
        ns.MageBar.SetLook(btn, false)
    end
    btn.reason = reason
    local want = wanted()
    if cell.want ~= want then
        cell.want = want
        ns.MageBar.Layout()
    end
    if GameTooltip:IsShown() and GameTooltip:GetOwner() == btn then btn:GetScript("OnEnter")(btn) end
end

function BB.Current() return current end
function BB.QueueList() return queue end

local function tooltip(s)
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:SetText("Buff next" .. (current and (": " .. (current.kind == "item" and (current.label or "") or (current.cast or current.spell))) or ""), 1, 0.82, 0)
    if current then
        GameTooltip:AddLine(ns.Buffs.Explain(current), 1, 1, 1, true)
        for i = 2, math.min(#queue, 6) do
            local e = queue[i]
            GameTooltip:AddDoubleLine(UI.Hex(UI.C.dim) .. (e.kind == "item" and (e.label or "") or e.spell) .. "|r", UI.Hex(UI.C.dim) .. label(e) .. "|r")
        end
        if #queue > 6 then GameTooltip:AddLine("+" .. (#queue - 6) .. " more", 0.6, 0.6, 0.6) end
    else
        GameTooltip:AddLine("Nothing to do: " .. (s.reason or "?"), 0.7, 0.7, 0.7, true)
    end
    GameTooltip:AddLine("Click or press " .. (BB.Key() or "your key (Settings > Mage buttons)") .. ": one cast per press. Shift-click: skip for 2 minutes.", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("You first, then your group, your target, and players with friendly nameplates shown (Shift+V). Warriors and Rogues don't get Intellect.", 0.6, 0.6, 0.6, true)
    if InCombatLockdown() then GameTooltip:AddLine("In combat the button can't change until combat ends.", 1, 0.5, 0.3, true) end
    GameTooltip:Show()
end

function BB.Build()
    if btn then return btn end
    cell = ns.MageBar.Cell("buff", 2)
    btn = CreateFrame("Button", BB.NAME, cell, "SecureActionButtonTemplate, BackdropTemplate")
    ns.MageBar.Decorate(btn, cell, BB.ICON)
    -- Mouse and key binding act on release (see SecureActionButton_OnClick).
    btn:RegisterForClicks("AnyUp", "AnyDown")
    btn:SetAttribute("useOnKeyDown", false)
    -- Shift-click does nothing secure ("stop" only cancels a targeting cursor); PostClick skips.
    btn:SetAttribute("shift-type1", "stop")
    btn:SetScript("OnEnter", tooltip)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    btn:HookScript("PostClick", function(_, _, down)
        if down then return end -- the action fires on release; ignore the press half
        local e = current
        if e and IsShiftKeyDown() then
            ns.Buffs.Skip(e.id)
            ns.Print("Skipping " .. (e.kind == "item" and (e.label or "that") or (e.spell .. " on " .. label(e))) .. " for 2 minutes.")
        elseif e then
            if e.guid and not e.self then ns.Buffs.MarkRecent(e.guid) end
            if e.key == "weapon" then ns.Buffs.NoteWeaponItem(e.item) end
            BB.Watch(e)
        end
        C_Timer.After(0.3, function() if not InCombatLockdown() then BB.Update() end end)
    end)
    return btn
end

local ticker
function BB.Refresh()
    if InCombatLockdown() then return end -- show/hide of secure frames is blocked in combat
    BB.Build()
    local show = BB.ShouldShow()
    if show and not ticker then
        ticker = C_Timer.NewTicker(0.5, function() pcall(BB.Update) end)
    elseif not show and ticker then
        ticker:Cancel()
        ticker = nil
    end
    if show then BB.Update() end
    cell.want = wanted()
    ns.MageBar.Layout()
    BB.ApplyKey()
end

-- Preview: keep the button on the bar even when there's nothing to do.
function BB.TogglePreview()
    preview = not preview
    BB.Refresh()
    return preview
end

-- Click diagnostics: for ~1.5s after a press, report whether a cast started,
-- failed (red error text) or was blocked by the client. A refused cast (not
-- "out of mana") skips that buff/person for 2 minutes.
local watch
function BB.ConditionCheck(unit)
    if not unit or not SecureCmdOptionParse then return "n/a" end
    local ok, action, target = pcall(SecureCmdOptionParse, "[@" .. unit .. ",help,nodead] x")
    if not ok then return "error" end
    if action then return "pass (" .. tostring(target) .. ")" end
    return "FAIL"
end

local function isOutOfMana(msg)
    local m = rawget(_G, "ERR_OUT_OF_MANA") or rawget(_G, "SPELL_FAILED_NO_POWER")
    return (m and msg == m) or tostring(msg):lower():find("not enough mana", 1, true) ~= nil
end

function BB.Watch(e)
    if e.kind ~= "spell" then return end
    watch = { e = e, name = label(e), unit = e.unit, spell = e.cast or e.spell }
    watch.cond = BB.ConditionCheck(watch.unit)
    C_Timer.After(1.5, function()
        local w = watch
        watch = nil
        if not w then return end
        if w.sent or w.succeeded then
            if ns.db.global.debug then ns.Print(w.spell .. " on " .. w.name .. (w.succeeded and " landed." or " started.")) end
        elseif w.error then
            if not isOutOfMana(w.error) then
                ns.Buffs.Skip(w.e.id)
                ns.Print("|cffff5050" .. w.spell .. " on " .. w.name .. " didn't work:|r " .. w.error .. ". Skipping it for 2 minutes.")
            else
                ns.Print("|cffff5050Out of mana|r for " .. w.spell .. ".")
            end
        elseif w.blocked then
            ns.Print("|cffff5050The game blocked the buff button|r (" .. w.blocked .. "). /parzelle buff debug shows details.")
        else
            ns.Print("|cffff5050Buff button pressed but no cast started|r (" .. w.spell .. " on " .. w.name .. ", " .. tostring(w.unit)
                .. ", macro condition " .. tostring(w.cond) .. "). Please share this line and /parzelle buff debug.")
        end
    end)
end

local function isOurs(spellID)
    local n = spellID and ns.Auras.SpellName(spellID)
    if not n then return false end
    for _, b in ipairs(ns.Buffs.SPELLS) do
        if n == b.spell then return true end
        for _, x in ipairs(b.names or {}) do if n == x then return true end end
    end
    return n == ns.Buffs.BRILLIANCE
end
ns.On("WOW_UNIT_SPELLCAST_SENT", function(unit, targetName, _, spellID)
    if unit ~= "player" or not isOurs(spellID) then return end
    if watch then watch.sent = true end
    -- Casts from the action bar don't fire PostClick: skip whoever we just buffed.
    if current and current.guid and not current.self and (targetName == nil or targetName == current.name
        or (current.name and tostring(targetName):find("^" .. current.name))) then
        ns.Buffs.MarkRecent(current.guid)
    end
    C_Timer.After(0.3, function() if btn and not InCombatLockdown() then BB.Update() end end)
end)
ns.On("WOW_UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if watch and unit == "player" and isOurs(spellID) then watch.succeeded = true end
end)
ns.On("WOW_UNIT_SPELLCAST_FAILED", function(unit, _, spellID)
    if watch and unit == "player" and isOurs(spellID) and not watch.error then watch.error = "spell failed" end
end)
ns.On("WOW_UI_ERROR_MESSAGE", function(_, message)
    if watch and type(message) == "string" then watch.error = message end
end)
local function blocked(addon, func)
    if watch then watch.blocked = tostring(addon) .. ": " .. tostring(func) end
end
ns.On("WOW_ADDON_ACTION_BLOCKED", blocked)
ns.On("WOW_ADDON_ACTION_FORBIDDEN", blocked)

-- /parzelle buff debug: what's next and why, in plain words.
function BB.Debug()
    BB.Build()
    if not InCombatLockdown() then BB.Update() end
    local function a(n) return tostring(btn:GetAttribute(n)) end
    ns.Print("Buff button: " .. (current and ns.Buffs.Explain(current) or ("nothing to do (" .. tostring(btn.reason) .. ").")))
    print(("  shown=%s combat=%s enabled=%s buffOthers=%s warn=%ss armor=%s"):format(tostring(cell:IsShown()), tostring(InCombatLockdown()),
        tostring(ns.db.char.intellect.enabled), tostring(ns.db.char.buffs.others), tostring(ns.db.char.buffs.warn), tostring(ns.Buffs.ArmorChoice())))
    print("  macro: " .. a("macrotext"):gsub("\n", " | "))
    if current and current.kind == "spell" then
        print("  macro condition [@" .. current.unit .. ",help,nodead]: " .. BB.ConditionCheck(current.unit))
    end
    for i, e in ipairs(queue) do
        if i > 1 and i <= 8 then print(("  then: %s"):format(ns.Buffs.Explain(e))) end
    end
    print("  key: " .. tostring(BB.Key()) .. " · Brilliance known: " .. tostring(ns.Buffs.Knows(ns.Buffs.BRILLIANCE)))
    local plates = BB.FriendlyNameplates()
    if plates == false then print("  Friendly nameplates are off, so players outside your group aren't seen. Shift+V turns them on.") end
end

-- Are friendly player nameplates on? (Forever's CVar name first, then the older one.) nil = can't tell.
function BB.FriendlyNameplates()
    if not GetCVarBool then return nil end
    for _, cvar in ipairs({ "nameplateShowFriendlyPlayers", "nameplateShowFriends" }) do
        local ok, v = pcall(GetCVarBool, cvar)
        if ok and v ~= nil then
            if v then return true end
        end
    end
    return false
end

-- Key binding (same as the Conjure button): override binding that clicks the
-- button, per character, out of combat. None by default. Saved where v0.1 kept
-- the Arcane Intellect key, so an existing key keeps working.
function BB.Key()
    return ns.db and ns.db.char.intellect.key
end

function BB.ApplyKey()
    if not btn then return end
    ns.MageBar.ApplyKey(btn, BB.CLICK, BB.Key())
end

function BB.SetKey(key)
    if InCombatLockdown() then ns.Print("Can't change key bindings in combat.") return end
    BB.Build()
    ns.db.char.intellect.key = key
    BB.ApplyKey()
    ns.Print(key and ("Buff button bound to " .. key .. ".") or "Buff button key cleared.")
    ns.Fire("CONJURE_KEY_CHANGED")
end

function BB.StartKeyCapture()
    ns.MageBar.CaptureKey("buff button", BB.SetKey)
end
