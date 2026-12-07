-- Supply control: a compact, movable pair of buttons for when you want the
-- conjure spells on their own (Settings > Supplies; off by default, because
-- the mage bar's Conjure button already does food on left-click, water on right).
--
--   Left button:  Conjure Water (highest rank you know).
--   Right button: Conjure Food.
--   Badges:       your conjured stock against your targets.
--
-- Same rules as every Parzelle button: secure "/cast" buttons, each cast is
-- your click; showing, hiding and moving wait until combat ends.
local _, ns = ...
local UI = ns.UI

local SC = {}
ns.SupplyControl = SC
SC.SIZE = 36

local frame, buttons = nil, {}
local pendingRefresh

local function cfg() return ns.db.char.supply end

local function makeButton(kind, x)
    local b = CreateFrame("Button", "ParzellesSupply" .. (kind == "water" and "Water" or "Food"), frame, "SecureActionButtonTemplate, BackdropTemplate")
    b:SetSize(SC.SIZE, SC.SIZE)
    b:SetPoint("TOPLEFT", x, -10)
    UI.Backdrop(b, { 0, 0, 0, 0.7 }, UI.C.border)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.icon:SetTexture(ns.Conjure.ICONS[kind])
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.badge = UI.Text(b, 11)
    UI.Font(b.badge, 11, "OUTLINE")
    b.badge:SetPoint("BOTTOMRIGHT", -2, 2)
    b.badge:SetJustifyH("RIGHT")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b.kind = kind
    b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        local spell = ns.Conjure.KnownSpell(kind)
        GameTooltip:SetText(spell or ("Conjure " .. kind), 1, 0.82, 0)
        local counts, targets = ns.Conjure.Counts(), ns.Conjure.Targets()
        GameTooltip:AddLine(("%d in bags · keep %d"):format(counts[kind] or 0, targets[kind] or 0), 1, 1, 1)
        if not spell then GameTooltip:AddLine("You don't know this spell yet.", 0.7, 0.7, 0.7) end
        GameTooltip:AddLine("Drag the strip above to move (unlock in Settings > Supplies).", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("PostClick", function(_, _, down)
        if not down then C_Timer.After(0.5, function() pcall(SC.Update) end) end
    end)
    return b
end

function SC.Build()
    if frame then return frame end
    frame = CreateFrame("Frame", "ParzellesSupplyControl", UIParent, "BackdropTemplate")
    frame:SetSize(SC.SIZE * 2 + 18, SC.SIZE + 16)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    UI.Backdrop(frame, { 0.05, 0.05, 0.08, 0.85 }, UI.C.softBorder)
    frame.handle = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.handle:SetHeight(6)
    frame.handle:SetPoint("TOPLEFT", 6, -1)
    frame.handle:SetPoint("TOPRIGHT", -6, -1)
    UI.Backdrop(frame.handle, { 0.2, 0.2, 0.25, 0.8 }, { 0, 0, 0, 0 })
    frame.handle:EnableMouse(true)
    frame.handle:RegisterForDrag("LeftButton")
    frame.handle:SetScript("OnDragStart", function() if not InCombatLockdown() and not cfg().locked then frame:StartMoving() end end)
    frame.handle:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, rel, x, y = frame:GetPoint()
        cfg().point = { point, rel, x, y }
    end)
    buttons.water = makeButton("water", 6)
    buttons.food = makeButton("food", 12 + SC.SIZE)
    SC.Place()
    frame:Hide()
    return frame
end

function SC.Place()
    if not frame then return end
    frame:ClearAllPoints()
    local p = cfg().point
    if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else frame:SetPoint("CENTER", UIParent, "CENTER", -160, -280) end
end

function SC.ResetPosition()
    cfg().point = nil
    SC.Place()
end

-- Stock badges (safe in combat: plain text only).
function SC.Update()
    if not frame then return end
    local counts, targets = ns.Conjure.Counts(), ns.Conjure.Targets()
    for kind, b in pairs(buttons) do
        local have, want = counts[kind] or 0, targets[kind] or 0
        b.badge:SetText(cfg().badges and ((want > 0 and have < want) and UI.Hex(UI.C.warn) or UI.Hex(UI.C.good)) .. have .. "|r" or "")
        b.icon:SetDesaturated(ns.Conjure.KnownSpell(kind) == nil)
    end
end

function SC.ShouldShow()
    local c = ns.db and cfg()
    return c and c.enabled and ns.isMage and (ns.Conjure.KnownSpell("water") or ns.Conjure.KnownSpell("food")) ~= nil or false
end

-- Show/hide, scale, lock and spells (out of combat; deferred otherwise).
function SC.Refresh()
    if InCombatLockdown() then pendingRefresh = true return end
    pendingRefresh = false
    SC.Build()
    local c = cfg()
    frame:SetScale(math.max(0.6, math.min(2, c.scale or 1)))
    frame.handle:SetShown(not c.locked)
    for kind, b in pairs(buttons) do
        local spell = ns.Conjure.KnownSpell(kind)
        b:SetAttribute("type", spell and "macro" or nil)
        b:SetAttribute("macrotext", spell and ns.MageBar.CastText(spell) or nil)
    end
    frame:SetShown(SC.ShouldShow())
    SC.Update()
end

ns.On("WOW_PLAYER_REGEN_ENABLED", function() if pendingRefresh then SC.Refresh() end end)
