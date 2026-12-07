-- Refresh button: eat and drink from your bags with one button on the mage bar.
--
--   Left-click:          eat (the best food you can use).
--   Right-click:         drink (the best water you can use).
--   Middle-click / key:  both at once.
--
-- The icon is split like the Conjure button's, and shows the actual items it
-- will use: food on the left half, drink on the right. A half dims when you
-- have nothing of that kind. The line below shows how many you carry.
--
-- What it picks is the Quick Bar's pick (Modules/Consumables.lua): the highest
-- rank you can use, smallest stack first if "use small stacks first" is on.
-- Buff food is never eaten here (the buff button handles it).
--
-- Secure "/use <bag> <slot>" lines, so it uses exactly the stack it shows.
-- What it uses only changes out of combat (you can't eat in combat anyway).
local _, ns = ...
local UI = ns.UI

local RB = {}
ns.RefreshButton = RB

RB.NAME = "ParzellesRefreshButton"
RB.CLICK = RB.NAME

local btn, cell, pending
local picks = {} -- food / water -> bag entry

local function cfg() return ns.db.char.refresh end

local function useLine(e) return ("/use %d %d"):format(e.bag, e.slot) end

-- Macro text per click for the food and water picks (pure, for tests).
function RB.Actions(food, water)
    local both
    if food and water then both = useLine(food) .. "\n" .. useLine(water)
    else both = (food and useLine(food)) or (water and useLine(water)) or nil end
    return {
        left = food and useLine(food) or nil,
        right = water and useLine(water) or nil,
        both = both,
    }
end

local function arm(suffix, text)
    btn:SetAttribute("type" .. suffix, text and "macro" or nil)
    btn:SetAttribute("macrotext" .. suffix, text)
end

local function itemIcon(e, fallback)
    local icon = e and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.itemID)
    return icon or fallback
end

-- Counts and the icon (safe in combat: textures and text only).
function RB.Look()
    if not btn then return end
    local f, w = ns.Consumables.Count("food"), ns.Consumables.Count("water")
    local function col(n) return (n > 0 and UI.Hex(UI.C.good) or UI.Hex(UI.C.dim)) end
    btn.stock:SetText(col(f) .. "F " .. f .. "|r" .. UI.Hex(UI.C.dim) .. " · |r" .. col(w) .. "W " .. w .. "|r")
    for kind, tex in pairs({ food = btn.icon, water = btn.icon2 }) do
        local have = picks[kind] ~= nil
        tex:SetDesaturated(not have)
        tex:SetAlpha(have and 1 or 0.3)
    end
end

-- Re-aim (out of combat; deferred otherwise).
function RB.Update()
    if not btn then return end
    if InCombatLockdown() then pending = true RB.Look() return end
    pending = false
    picks = { food = ns.Consumables.BestFor("food"), water = ns.Consumables.BestFor("water") }
    local act = RB.Actions(picks.food, picks.water)
    arm("", nil)            -- no plain fallback: each click has its own action
    arm("1", act.left)      -- left: eat
    arm("2", act.right)     -- right: drink
    arm("3", act.both)      -- middle and the key: both
    btn.icon:SetTexture(itemIcon(picks.food, ns.Conjure.ICONS.food))
    btn.icon2:SetTexture(itemIcon(picks.water, ns.Conjure.ICONS.water))
    btn.status:SetText(act.both and "Refresh" or (UI.Hex(UI.C.dim) .. "nothing to eat|r"))
    RB.Look()
    if GameTooltip:IsShown() and GameTooltip:GetOwner() == btn then btn:GetScript("OnEnter")(btn) end
end

function RB.ShouldShow()
    local c = ns.db and cfg()
    return c and c.enabled and true or false
end

function RB.Build()
    if btn then return btn end
    cell = ns.MageBar.Cell("refresh", 2)
    btn = CreateFrame("Button", RB.NAME, cell, "SecureActionButtonTemplate, BackdropTemplate")
    ns.MageBar.Decorate(btn, cell, ns.Conjure.ICONS.food)
    -- Split icon: food on the left half (left-click), drink on the right (right-click).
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
    btn:RegisterForClicks("AnyUp", "AnyDown")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:SetText("Refresh: eat & drink", 1, 0.82, 0)
        GameTooltip:AddLine(" ")
        local function name(e, none) return e and ((e.name or "?") .. " (" .. ns.Consumables.Count(e == picks.food and "food" or "water") .. ")") or none end
        GameTooltip:AddDoubleLine("Left-click: eat", name(picks.food, "no food"), 0.6, 0.8, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine("Right-click: drink", name(picks.water, "no water"), 0.6, 0.8, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine((RB.Key() and (RB.Key() .. " / ") or "") .. "Middle-click", "both", 0.6, 0.8, 1, 1, 1, 1)
        GameTooltip:AddLine("The best you can use from your bags. Buff food is left for the buff button.", 0.6, 0.6, 0.6, true)
        if InCombatLockdown() then GameTooltip:AddLine("You can't eat or drink in combat.", 1, 0.5, 0.3, true) end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    btn:HookScript("PostClick", function(_, _, down) if not down then ns.Consumables.QueueScan() end end)
    return btn
end

function RB.Refresh()
    if InCombatLockdown() then pending = true return end
    RB.Build()
    local show = RB.ShouldShow()
    cell.want = show
    ns.MageBar.Layout()
    if show then RB.Update() end
    RB.ApplyKey()
end

-- /parzelle refresh debug
function RB.Debug()
    RB.Build()
    local function a(n) return tostring(btn:GetAttribute(n)) end
    ns.Print("Refresh button debug:")
    print(("  shown=%s combat=%s enabled=%s"):format(tostring(cell:IsShown()), tostring(InCombatLockdown()), tostring(cfg().enabled)))
    print(("  left=%s right=%s middle/key=%s"):format(a("macrotext1"), a("macrotext2"), a("macrotext3")))
    print(("  food=%s water=%s"):format(tostring(picks.food and picks.food.name), tostring(picks.water and picks.water.name)))
    print("  key: " .. tostring(RB.Key()))
end

-- Key: an override binding that middle-clicks the button (both), out of combat.
function RB.Key() return ns.db and cfg().key end

function RB.ApplyKey()
    if not btn then return end
    ns.MageBar.ApplyKey(btn, RB.CLICK, RB.Key(), "MiddleButton")
end

function RB.SetKey(key)
    if InCombatLockdown() then ns.Print("Can't change key bindings in combat.") return end
    RB.Build()
    cfg().key = key
    RB.ApplyKey()
    ns.Print(key and ("Refresh button bound to " .. key .. " (eat and drink).") or "Refresh button key cleared.")
end

function RB.StartKeyCapture()
    ns.MageBar.CaptureKey("Refresh button", RB.SetKey)
end

ns.On("CONSUMABLES_SCANNED", function() if btn and RB.ShouldShow() then RB.Update() end end)
ns.On("WOW_PLAYER_REGEN_ENABLED", function() if pending then RB.Refresh() end end)
