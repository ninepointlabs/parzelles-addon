-- Quick Bar: one button per consumable category (health potion, mana potion,
-- food, buff food, water, healthstone, bandage, scroll, elixir, weapon oil),
-- each showing the best item you carry for it, with a count and cooldown.
--
--   Click: use that exact stack. The button runs "/use <bag> <slot>" so it
--          uses the stack it shows (an item ID alone can't pick a stack).
--   The little tab at the end collapses or expands the bar.
--
-- Movable when unlocked, horizontal or vertical, categories can be hidden
-- (Settings > Supplies). Buff food is only ever eaten when you click its own
-- button: the Food button never picks it.
--
-- Secure buttons: what each one uses, and the layout, only change out of
-- combat. In combat the counts still update; a new pick waits for combat to end.
local _, ns = ...
local UI = ns.UI

local QB = {}
ns.QuickBar = QB
QB.SIZE, QB.GAP = 34, 4

local frame, toggle
local buttons = {} -- cat -> button
local picks = {}   -- cat -> the bag entry its button uses
local pending

local function cfg() return ns.db.char.quickBar end

local function makeButton(cat)
    local b = CreateFrame("Button", "ParzellesQuickBar_" .. cat, frame, "SecureActionButtonTemplate, BackdropTemplate")
    b:SetSize(QB.SIZE, QB.SIZE)
    UI.Backdrop(b, { 0, 0, 0, 0.7 }, UI.C.border)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.icon:SetTexture(ns.Consumables.ICONS[cat])
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.count = UI.Text(b, 11)
    UI.Font(b.count, 11, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.count:SetJustifyH("RIGHT")
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b.cat = cat
    b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        local entry = picks[cat]
        if entry and entry.link then
            GameTooltip:SetHyperlink(entry.link)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Quick Bar · " .. ns.Consumables.LABELS[cat] .. ": click to use this stack.", 0.6, 0.6, 0.6, true)
        else
            GameTooltip:SetText(ns.Consumables.LABELS[cat], 1, 0.82, 0)
            GameTooltip:AddLine("None in your bags.", 0.7, 0.7, 0.7)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:HookScript("PostClick", function(_, _, down) if not down then ns.Consumables.QueueScan() end end)
    return b
end

function QB.Build()
    if frame then return frame end
    frame = CreateFrame("Frame", "ParzellesQuickBar", UIParent, "BackdropTemplate")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    UI.Backdrop(frame, { 0.05, 0.05, 0.08, 0.85 }, UI.C.softBorder)
    frame:SetScript("OnDragStart", function() if not InCombatLockdown() and not cfg().locked then frame:StartMoving() end end)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, rel, x, y = frame:GetPoint()
        cfg().point = { point, rel, x, y }
    end)
    for _, cat in ipairs(ns.Consumables.CATEGORIES) do buttons[cat] = makeButton(cat) end
    toggle = CreateFrame("Button", nil, frame, "BackdropTemplate")
    toggle:SetSize(12, QB.SIZE)
    UI.Backdrop(toggle, { 0.15, 0.15, 0.2, 0.9 }, { 0, 0, 0, 0 })
    toggle.text = UI.Text(toggle, 11, UI.C.dim)
    toggle.text:SetPoint("CENTER")
    toggle:SetScript("OnClick", function()
        if InCombatLockdown() then ns.Print("The Quick Bar can't change in combat.") return end
        cfg().collapsed = not cfg().collapsed
        QB.Refresh()
    end)
    toggle:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Quick Bar", 1, 1, 1)
        GameTooltip:AddLine((cfg().collapsed and "Expand" or "Collapse") .. ". " .. (cfg().locked and "Unlock in Settings > Supplies to move it." or "Drag the bar to move it."), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    QB.Place()
    frame:Hide()
    return frame
end

function QB.Place()
    if not frame then return end
    frame:ClearAllPoints()
    local p = cfg().point
    if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else frame:SetPoint("CENTER", UIParent, "CENTER", 0, -250) end
end

function QB.ResetPosition()
    cfg().point = nil
    QB.Place()
end

-- Which categories get a button right now (pure-ish: reads the last scan).
function QB.Visible()
    local c, out = cfg(), {}
    if c.collapsed then return out end
    for _, cat in ipairs(ns.Consumables.CATEGORIES) do
        if c.show[cat] then
            local best = ns.Consumables.BestFor(cat)
            if best or c.keepEmpty then table.insert(out, { cat = cat, entry = best }) end
        end
    end
    return out
end

-- Counts and cooldowns (safe in combat).
function QB.Update()
    if not frame or not frame:IsShown() then return end
    for cat, b in pairs(buttons) do
        local entry = picks[cat]
        if entry then
            local n = 0
            for _, e in ipairs(ns.Consumables.Last().byCat[cat] or {}) do if e.itemID == entry.itemID then n = n + (e.count or 0) end end
            b.count:SetText(n > 1 and n or (n == 1 and "" or UI.Hex(UI.C.bad) .. "0|r"))
            if C_Container and C_Container.GetContainerItemCooldown then
                local ok, start, dur, enable = pcall(C_Container.GetContainerItemCooldown, entry.bag, entry.slot)
                if ok and type(start) == "number" and not ns.Auras.IsSecret(start) and enable ~= 0 and b.cd.SetCooldown then
                    b.cd:SetCooldown(start, dur or 0)
                end
            end
        else
            b.count:SetText("")
        end
    end
end

-- Layout, picks and show/hide (out of combat; deferred otherwise).
function QB.Refresh()
    if InCombatLockdown() then pending = true QB.Update() return end
    pending = false
    QB.Build()
    local c = cfg()
    if not c.enabled then frame:Hide() return end
    frame:SetScale(math.max(0.6, math.min(2, c.scale or 1)))
    local list = QB.Visible()
    for _, b in pairs(buttons) do b:Hide() end
    picks = {}
    local step = QB.SIZE + QB.GAP
    for i, v in ipairs(list) do
        local b = buttons[v.cat]
        picks[v.cat] = v.entry
        b:ClearAllPoints()
        if c.vertical then b:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4 - (i - 1) * step)
        else b:SetPoint("TOPLEFT", frame, "TOPLEFT", 4 + (i - 1) * step, -4) end
        if v.entry then
            b:SetAttribute("type", "macro")
            b:SetAttribute("macrotext", ("/use %d %d"):format(v.entry.bag, v.entry.slot))
            local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(v.entry.itemID)
            b.icon:SetTexture(icon or ns.Consumables.ICONS[v.cat])
            b.icon:SetDesaturated(false)
        else
            b:SetAttribute("type", nil)
            b:SetAttribute("macrotext", nil)
            b.icon:SetTexture(ns.Consumables.ICONS[v.cat])
            b.icon:SetDesaturated(true)
        end
        b:Show()
    end
    local n = #list
    toggle:ClearAllPoints()
    toggle.text:SetText(c.collapsed and "+" or "-")
    if c.vertical then
        toggle:SetSize(QB.SIZE, 12)
        toggle:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4 - n * step)
        frame:SetSize(QB.SIZE + 8, n * step + 12 + 8)
    else
        toggle:SetSize(12, QB.SIZE)
        toggle:SetPoint("TOPLEFT", frame, "TOPLEFT", 4 + n * step, -4)
        frame:SetSize(n * step + 12 + 8, QB.SIZE + 8)
    end
    frame:Show()
    QB.Update()
    return list
end

ns.On("CONSUMABLES_SCANNED", function() if ns.db and cfg().enabled then QB.Refresh() end end)
ns.On("WOW_PLAYER_REGEN_ENABLED", function() if pending then QB.Refresh() end end)
