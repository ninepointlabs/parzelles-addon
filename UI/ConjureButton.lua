-- Conjure button: one button for both, and it shows your conjured stock.
--
--   Left-click:   Conjure Food.         Right-click: Conjure Water.
--   Shift+click:  Conjure Mana Gem.     Key / middle-click: whatever you're
--                                       shortest on (gem, then water, then food).
--
-- The icon is split to match: food on the left half, water on the right, each
-- half bright while you're below its target and dimmed once you're stocked.
-- A small gem in the corner means you're out of mana gems. Always the highest
-- rank you know.
--
-- Rules this follows (lessons from Andric's Addon on Forever):
--   * A secure action button (SecureActionButtonTemplate) does the cast; every
--     cast needs your click or key press. The addon never casts by itself.
--   * It casts through the button's own "/cast <spell>" line (type "macro"):
--     on Forever Andric's type "spell" button didn't cast, the /cast line did.
--     Not a player macro and no /click (Forever's /click refuses addon buttons).
--   * What the button casts only changes out of combat; in combat it's disarmed
--     (conjuring is an out-of-combat job anyway).
--   * The key is an override binding that clicks the button directly
--     (Settings > Mage buttons > Set key), per character, out of combat. No key
--     is bound by default.
--   * It sits on the mage bar (UI/MageBar.lua) with the buff button.
local _, ns = ...
local UI = ns.UI

local CB = {}
ns.ConjureButton = CB

CB.NAME = "ParzellesConjureButton"
CB.CLICK = CB.NAME

local btn, cell, current


-- Stock line under the button: "W 12 · F 20 · G 1" (only kinds you can conjure).
function CB.StockText(counts, targets, knownSpell)
    knownSpell = knownSpell or ns.Conjure.KnownSpell
    local parts = {}
    for _, kind in ipairs({ "water", "food", "gem" }) do
        if knownSpell(kind) then
            local have, want = counts[kind] or 0, targets[kind] or 0
            local col = (want > 0 and have < want) and UI.Hex(UI.C.warn) or UI.Hex(UI.C.good)
            table.insert(parts, col .. kind:sub(1, 1):upper() .. " " .. have .. "|r")
        end
    end
    return table.concat(parts, UI.Hex(UI.C.dim) .. " · |r")
end

-- Split icon look: each half bright while that kind is below its target.
local function setHalves(counts, targets)
    local any = false
    for kind, tex in pairs({ food = btn.icon, water = btn.icon2 }) do
        local known = ns.Conjure.KnownSpell(kind) ~= nil
        local need = known and (targets[kind] or 0) > 0 and (counts[kind] or 0) < targets[kind]
        any = any or need
        tex:SetDesaturated(not need)
        tex:SetAlpha(need and 1 or (known and 0.55 or 0.25))
    end
    local gemNeed = ns.Conjure.KnownSpell("gem") ~= nil and (targets.gem or 0) > 0 and (counts.gem or 0) < targets.gem
    btn.gem:SetShown(gemNeed and true or false)
    any = any or gemNeed
    btn:SetBackdropBorderColor(unpack(any and UI.Accent() or UI.C.border))
end

-- Which spell each click casts: { left, right, shift, auto } (pure, for tests).
function CB.Actions(knownSpell, pick)
    knownSpell = knownSpell or ns.Conjure.KnownSpell
    return {
        left = knownSpell("food"),
        right = knownSpell("water"),
        shift = knownSpell("gem"),
        auto = pick and pick.spell or nil,
    }
end

local function arm(suffix, spell)
    btn:SetAttribute("type" .. suffix, spell and "macro" or nil)
    btn:SetAttribute("macrotext" .. suffix, spell and ns.MageBar.CastText(spell) or nil)
end

-- Re-aim the secure button (out of combat only).
function CB.Update()
    if not btn then return end
    local counts, targets = ns.Conjure.Counts(), ns.Conjure.Targets()
    btn.stock:SetText(CB.StockText(counts, targets))
    setHalves(counts, targets)
    if InCombatLockdown() then
        btn.status:SetText(UI.Hex(UI.C.dim) .. "in combat|r")
        return
    end
    local pick, reason = ns.Conjure.Next(counts, targets)
    current = pick
    local act = CB.Actions(nil, pick)
    -- No plain "type": every click has its own action (a stale fallback could cast the wrong thing).
    arm("", nil)
    arm("1", act.left)                -- left: food
    arm("2", act.right)               -- right: water
    arm("3", act.auto)                -- middle-click and the key: what you're shortest on
    -- Shift: mana gem; without the gem spell, shift-clicks do what plain clicks do.
    arm("shift-", nil)
    btn:SetAttribute("shift-type1", act.shift and "macro" or nil)
    btn:SetAttribute("shift-macrotext1", act.shift and ns.MageBar.CastText(act.shift) or nil)
    btn:SetAttribute("shift-type2", act.shift and "macro" or nil)
    btn:SetAttribute("shift-macrotext2", act.shift and ns.MageBar.CastText(act.shift) or nil)
    if pick then
        btn.status:SetText(ns.Conjure.LABELS[pick.kind] .. UI.Hex(UI.C.dim) .. (" %d/%d|r"):format(pick.have, pick.want))
    else
        btn.status:SetText(UI.Hex(UI.C.dim) .. (reason == "stocked up" and "stocked up" or "nothing yet") .. "|r")
    end
    btn.reason = reason
    if GameTooltip:IsShown() and GameTooltip:GetOwner() == btn then btn:GetScript("OnEnter")(btn) end
end

function CB.ShouldShow()
    local cfg = ns.db and ns.db.char.conjure
    if not (cfg and cfg.enabled) then return false end
    return (ns.Conjure.KnownSpell("water") or ns.Conjure.KnownSpell("food") or ns.Conjure.KnownSpell("gem")) ~= nil
end

function CB.Place() ns.MageBar.Place() end

function CB.Build()
    if btn then return btn end
    cell = ns.MageBar.Cell("conjure", 1)
    btn = CreateFrame("Button", CB.NAME, cell, "SecureActionButtonTemplate, BackdropTemplate")
    ns.MageBar.Decorate(btn, cell, ns.Conjure.ICONS.food)
    -- Split icon: food on the left half (left-click), water on the right (right-click).
    btn.icon:ClearAllPoints()
    btn.icon:SetPoint("TOPLEFT", 1, -1)
    btn.icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOM", 0, 1)
    btn.icon:SetTexCoord(0.25, 0.75, 0.07, 0.93)
    btn.icon2 = btn:CreateTexture(nil, "ARTWORK")
    btn.icon2:SetPoint("TOPLEFT", btn, "TOP", 0, -1)
    btn.icon2:SetPoint("BOTTOMRIGHT", -1, 1)
    btn.icon2:SetTexCoord(0.25, 0.75, 0.07, 0.93)
    btn.icon2:SetTexture(ns.Conjure.ICONS.water)
    btn.divider = btn:CreateTexture(nil, "OVERLAY")
    btn.divider:SetColorTexture(0, 0, 0, 0.9)
    btn.divider:SetPoint("TOP", 0, -1)
    btn.divider:SetPoint("BOTTOM", 0, 1)
    btn.divider:SetWidth(2)
    btn.gem = btn:CreateTexture(nil, "OVERLAY")
    btn.gem:SetSize(14, 14)
    btn.gem:SetPoint("BOTTOMLEFT", 2, 2)
    btn.gem:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    btn.gem:SetTexture(ns.Conjure.ICONS.gem)
    btn.gem:Hide()
    -- Mouse and key binding act on release (same as Andric's working button).
    btn:RegisterForClicks("AnyUp", "AnyDown")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:SetText("Conjure food & water", 1, 0.82, 0)
        local counts, targets = ns.Conjure.Counts(), ns.Conjure.Targets()
        for _, kind in ipairs({ "gem", "water", "food" }) do
            local spell = ns.Conjure.KnownSpell(kind)
            if spell then
                GameTooltip:AddDoubleLine(ns.Conjure.LABELS[kind]:gsub("^%l", string.upper), ("%d / %d"):format(counts[kind] or 0, targets[kind] or 0), 1, 1, 1, 1, 1, 1)
            end
        end
        local act = CB.Actions(nil, current)
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Left-click", act.left or "(Conjure Food not known yet)", 0.6, 0.8, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine("Right-click", act.right or "(Conjure Water not known yet)", 0.6, 0.8, 1, 1, 1, 1)
        if act.shift then GameTooltip:AddDoubleLine("Shift+click", act.shift, 0.6, 0.8, 1, 1, 1, 1) end
        GameTooltip:AddDoubleLine((CB.Key() and (CB.Key() .. " / ") or "") .. "Middle-click", act.auto or ("nothing: " .. (s.reason or "?")), 0.6, 0.8, 1, 1, 1, 1)
        GameTooltip:AddLine("A half lights up while you're below its target (Settings > Mage buttons); the key and middle-click make whatever you're shortest on: mana gem, then water, then food.", 0.6, 0.6, 0.6, true)
        if InCombatLockdown() then GameTooltip:AddLine("Out of combat only.", 1, 0.5, 0.3, true) end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- After a press: give the bags a moment, then re-aim.
    btn:HookScript("PostClick", function(_, _, down)
        if down then return end
        C_Timer.After(0.5, function() if not InCombatLockdown() then CB.Update() end end)
    end)
    return btn
end

function CB.Refresh()
    if InCombatLockdown() then return end -- show/hide of secure frames is blocked in combat
    CB.Build()
    local show = CB.ShouldShow()
    cell.want = show and true or false
    ns.MageBar.Layout()
    if show then CB.Update() end
    CB.ApplyKey()
end

-- /parzelle conjure debug
function CB.Debug()
    CB.Build()
    local function a(n) return tostring(btn:GetAttribute(n)) end
    local counts = ns.Conjure.Counts()
    ns.Print("Conjure button debug:")
    print(("  shown=%s combat=%s enabled=%s"):format(tostring(cell:IsShown()), tostring(InCombatLockdown()), tostring(ns.db.char.conjure.enabled)))
    print(("  left=%s right=%s shift=%s key/middle=%s useOnKeyDown=%s"):format(a("macrotext1"), a("macrotext2"), a("shift-macrotext1"), a("macrotext3"), a("useOnKeyDown")))
    print(("  stock water=%d food=%d gem=%d"):format(counts.water, counts.food, counts.gem))
    for _, kind in ipairs({ "water", "food", "gem" }) do print(("  %s spell: %s"):format(kind, tostring(ns.Conjure.KnownSpell(kind)))) end
    print("  key: " .. tostring(CB.Key()))
end

-- Key binding: an override binding that clicks the button directly. Stored
-- per character, applied out of combat, doesn't touch Blizzard's binding sets.
function CB.Key()
    return ns.db and ns.db.char.conjure.key
end

function CB.ApplyKey()
    if not btn then return end
    ns.MageBar.ApplyKey(btn, CB.CLICK, CB.Key(), "MiddleButton") -- the key makes whatever you're shortest on
end

function CB.SetKey(key)
    if InCombatLockdown() then ns.Print("Can't change key bindings in combat.") return end
    CB.Build()
    ns.db.char.conjure.key = key
    CB.ApplyKey()
    ns.Print(key and ("Conjure button bound to " .. key .. ".") or "Conjure button key cleared.")
    ns.Fire("CONJURE_KEY_CHANGED")
end

CB.KeyString = function(key) return ns.MageBar.KeyString(key) end

function CB.StartKeyCapture()
    ns.MageBar.CaptureKey("Conjure button", CB.SetKey)
end
