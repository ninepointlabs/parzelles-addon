-- Hand out conjured food and water with as little effort as Blizzard allows.
--
-- What the client lets an addon do (checked against Blizzard's Forever UI
-- source, wow-ui-source@forever, API documentation):
--   * InitiateTrade(unit): opens a trade. Not restricted; we only call it from
--     your click on "Refreshments trade" (right-click a player) or the optional
--     Hand out button. Those trades fill themselves; ordinary trades stay empty
--     unless share.autoFill is on (off by default since v0.2.2).
--   * C_Container.PickupContainerItem / SplitContainerItem + ClickTradeButton:
--     put a stack (or part of one) into a trade slot. Not restricted in the
--     docs; ClickTradeButton isn't in the generated docs at all, so whether
--     Forever lets an addon call it outside a click is unconfirmed. If an
--     automatic fill is refused, the "Add food & water" button on the trade
--     window does the same thing from your click.
--   * AcceptTrade is restricted (C_SecureTransfer, HasRestrictions): the final
--     "Trade" click is always yours. We never press it.
--   * SendChatMessage is restricted: the optional party / whisper line is only
--     sent from your click, and is off by default.
--   * Trade range is about 11 yards (CheckInteractDistance index 2).
--
-- Class rules (v0.2.0): each class gets its own water / food amounts (a Priest
-- 60 water, a Warrior none, ...; Settings > Supplies). The trade partner's class
-- comes from the trade unit, or else by matching their name against your
-- target, mouseover, focus, group, guild, friends and the classes the addon has
-- seen before (WoW Forever names can be "First Last" while some APIs give only
-- the first word). Unknown class: the flat amounts, and no water for classes
-- without mana.
local _, ns = ...

local Share = {}
ns.Share = Share

Share.SLOTS = 6 -- tradable slots (MAX_TRADABLE_ITEMS); slot 7 is "will not be traded"
Share.SERVED_TTL = 15 * 60 -- the queue forgets who it served after 15 minutes
Share.TRADE_RANGE = 2 -- CheckInteractDistance index for trading

local served = {}  -- guid -> GetTime() of the last completed trade with them
local trade = nil  -- the open trade: { guid, name, filled, accepted }
local pending = nil -- trade we asked for: { guid, name, at }

-- ---------------------------------------------------------------------------
-- Pure helpers (tested headless)

-- Plan what to put in the trade window.
-- stacks: { {bag, slot, kind = "water"|"food", count, minLevel} ... }
-- opts:   { level = recipient level (nil = unknown), water = n, food = n,
--           manaUser = bool, slots = free trade slots }
-- Returns items { {bag, slot, count, kind, split} ... } and totals { water, food },
-- plus a list of kinds we wanted but had nothing usable for.
function Share.Plan(stacks, opts)
    local items, totals, short = {}, { water = 0, food = 0 }, {}
    local free = opts.slots or Share.SLOTS
    local want = { water = opts.manaUser == false and 0 or (opts.water or 0), food = opts.food or 0 }
    for _, kind in ipairs({ "water", "food" }) do
        if want[kind] > 0 then
            local usable = {}
            for _, s in ipairs(stacks) do
                if s.kind == kind and (s.count or 0) > 0 and (not opts.level or not s.minLevel or s.minLevel <= opts.level) then
                    table.insert(usable, s)
                end
            end
            -- Best rank they can use first (known level beats unknown), then fullest stack.
            table.sort(usable, function(a, b)
                local al, bl = a.minLevel or -1, b.minLevel or -1
                if al ~= bl then return al > bl end
                return (a.count or 0) > (b.count or 0)
            end)
            local left = want[kind]
            for _, s in ipairs(usable) do
                if left <= 0 or free <= 0 then break end
                local n = math.min(left, s.count)
                table.insert(items, { bag = s.bag, slot = s.slot, count = n, kind = kind, split = n < s.count })
                totals[kind] = totals[kind] + n
                left = left - n
                free = free - 1
            end
            if totals[kind] == 0 then table.insert(short, kind) end
        end
    end
    return items, totals, short
end

-- Class label for chat and settings.
Share.CLASS_LABELS = { PRIEST = "Priest", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid", PALADIN = "Paladin",
    SHAMAN = "Shaman", HUNTER = "Hunter", WARRIOR = "Warrior", ROGUE = "Rogue" }
Share.CLASS_ORDER = { "PRIEST", "MAGE", "WARLOCK", "DRUID", "PALADIN", "SHAMAN", "HUNTER", "WARRIOR", "ROGUE" }

-- How much water and food to offer. class = class token or nil (unknown).
-- c = the share settings. Returns water, food, fromRule.
function Share.Amounts(class, c, manaUser)
    local rule = c.useClassRules and class and c.classRules and c.classRules[class]
    if rule then return rule.water or 0, rule.food or 0, true end
    local water = c.water or 0
    if manaUser == false or (class and ns.Auras.NO_MANA[class]) then water = 0 end
    return water, c.food or 0, false
end

-- Name matching for WoW Forever: "Tilly Brightwater", "Tilly", "Tilly-Realm"
-- all match each other. Returns a list of keys to compare.
function Share.NameKeys(name)
    if type(name) ~= "string" or name == "" then return {} end
    local n = name:gsub("%-.*$", ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local first = n:match("^(%S+)")
    local keys = { n }
    if first and first ~= n then table.insert(keys, first) end
    return keys
end

function Share.NamesMatch(a, b)
    local ka, kb = Share.NameKeys(a), Share.NameKeys(b)
    if not ka[1] or not kb[1] then return false end
    if ka[1] == kb[1] then return true end
    -- First word against a one-word name ("Tilly" vs "Tilly Brightwater").
    local fa, fb = ka[2] or ka[1], kb[2] or kb[1]
    return (not ka[2] or not kb[2]) and fa == fb
end

-- Order the group for handing out: not yet served first, then mana users by
-- lowest mana, then everyone else. entries: { name, manaUser, manaPct, served }
function Share.Sort(entries)
    table.sort(entries, function(a, b)
        if (a.served and 1 or 0) ~= (b.served and 1 or 0) then return not a.served end
        if (a.manaUser and 0 or 1) ~= (b.manaUser and 0 or 1) then return a.manaUser end
        local am, bm = a.manaPct or 101, b.manaPct or 101
        if am ~= bm then return am < bm end
        return (a.name or "") < (b.name or "")
    end)
    return entries
end

-- ---------------------------------------------------------------------------
-- Client readers

local function cfg() return ns.db.char.share end

local function safe(fn, ...)
    local ok, a, b, c, d, e = pcall(fn, ...)
    if ok then return a, b, c, d, e end
    return nil
end

local function itemMinLevel(link)
    local getInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
    if not getInfo then return nil end
    local _, _, _, _, minLevel = safe(getInfo, link)
    if type(minLevel) ~= "number" or ns.Auras.IsSecret(minLevel) then return nil end
    return minLevel
end

-- Conjured water and food stacks in your bags.
function Share.Stacks()
    local out = {}
    if not C_Container then return out end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = safe(C_Container.GetContainerNumSlots, bag) or 0
        for slot = 1, n do
            local info = safe(C_Container.GetContainerItemInfo, bag, slot)
            if info and info.hyperlink and not info.isLocked then
                local kind = ns.Conjure.ItemKind(info.itemID, info.hyperlink)
                if kind == "water" or kind == "food" then
                    table.insert(out, { bag = bag, slot = slot, kind = kind, count = info.stackCount or 1,
                        minLevel = itemMinLevel(info.hyperlink), link = info.hyperlink })
                end
            end
        end
    end
    return out
end

function Share.Totals(stacks)
    local t = { water = 0, food = 0 }
    for _, s in ipairs(stacks or Share.Stacks()) do t[s.kind] = t[s.kind] + (s.count or 0) end
    return t
end

local function groupUnits()
    local list = {}
    if IsInRaid() then
        for i = 1, 40 do table.insert(list, "raid" .. i) end
    elseif IsInGroup() then
        for i = 1, 4 do table.insert(list, "party" .. i) end
    end
    return list
end

function Share.InTradeRange(unit)
    if not CheckInteractDistance then return nil end
    local ok, r = pcall(CheckInteractDistance, unit, Share.TRADE_RANGE)
    if not ok or ns.Auras.IsSecret(r) then return nil end
    return r and true or false
end

function Share.IsServed(guid, now)
    local t = guid and served[guid]
    return t ~= nil and ((now or GetTime()) - t) < Share.SERVED_TTL
end

function Share.MarkServed(guid) if guid then served[guid] = GetTime() end end
function Share.ResetQueue() served = {} end

-- Group members (not you) in hand-out order.
function Share.Queue()
    local out, now = {}, GetTime()
    for _, u in ipairs(groupUnits()) do
        local guid = UnitExists(u) and UnitGUID(u)
        if guid and not ns.Auras.IsSecret(guid) and not UnitIsUnit(u, "player") and UnitIsPlayer(u) then
            local manaUser = ns.Auras.UsesMana(u)
            table.insert(out, {
                unit = u, guid = guid, name = UnitName(u), level = UnitLevel(u),
                manaUser = manaUser, manaPct = manaUser and ns.Auras.PowerPct(u) or nil,
                served = Share.IsServed(guid, now), dead = UnitIsDeadOrGhost(u), offline = not UnitIsConnected(u),
                inRange = Share.InTradeRange(u),
            })
        end
    end
    return Share.Sort(out)
end

-- Who the Hand out button trades next: your target if it's a friendly player,
-- else the first group member not yet served (alive, online).
function Share.Next()
    if UnitExists("target") and UnitIsPlayer("target") and UnitCanAssist("player", "target") and not UnitIsUnit("target", "player") then
        return { unit = "target", guid = UnitGUID("target"), name = UnitName("target"), level = UnitLevel("target"),
            manaUser = ns.Auras.UsesMana("target"), inRange = Share.InTradeRange("target"), fromTarget = true }
    end
    for _, e in ipairs(Share.Queue()) do
        if not e.served and not e.dead and not e.offline then return e end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- Actions (from your clicks)

local function send(msg, chatType, target)
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or rawget(_G, "SendChatMessage")
    if not fn then return false end
    return pcall(fn, msg, chatType, nil, target)
end

-- "Water's up" line to your party/raid. Click only; off unless enabled.
function Share.Announce()
    local c = cfg()
    if not c.announce then return false end
    local channel = IsInRaid() and "RAID" or (IsInGroup() and "PARTY" or nil)
    if not channel then ns.Print("You're not in a group.") return false end
    return send(c.message, channel)
end

-- Open a trade with a unit (your click). The fill happens when the trade window opens.
function Share.TradeWith(unit, entry)
    if not unit or not UnitExists(unit) then ns.Print("Nobody to hand out to.") return false end
    local name = UnitName(unit) or "?"
    local totals = Share.Totals()
    if totals.water + totals.food == 0 then
        ns.Print("No conjured food or water in your bags. Press the Conjure button first.")
        return false
    end
    if Share.InTradeRange(unit) == false then
        ns.Print(name .. " is too far away to trade (about 10 yards).")
        if cfg().announce and UnitIsPlayer(unit) then
            local full = (GetUnitName and safe(GetUnitName, unit, true)) or name
            send(cfg().message, "WHISPER", full)
        end
        return false
    end
    pending = { guid = UnitGUID(unit), name = name, at = GetTime() }
    local ok = pcall(InitiateTrade, unit)
    if not ok then ns.Print("The game didn't open a trade with " .. name .. ".") return false end
    return true
end

-- Who a right-click menu (Menu.ModifyMenu context) is about, as a unit you can
-- trade: its own unit, or a chat name matched against target, focus,
-- mouseover and your group. nil for yourself, enemies, NPCs and strangers.
local function tradeable(u)
    return UnitExists(u) and UnitIsPlayer(u) and not UnitIsUnit(u, "player") and UnitCanAssist("player", u) and true or false
end

function Share.UnitForMenu(context)
    if type(context) ~= "table" then return nil end
    local unit = context.unit
    if type(unit) == "string" and not ns.Auras.IsSecret(unit) then
        local ok, yes = pcall(tradeable, unit)
        if ok and yes then return unit end
        return nil
    end
    local name = context.name
    if type(name) ~= "string" or name == "" or ns.Auras.IsSecret(name) then return nil end
    name = name:match("^[^%-]+") or name
    local units = { "target", "focus", "mouseover" }
    for _, u in ipairs(groupUnits()) do table.insert(units, u) end
    for _, u in ipairs(units) do
        local ok, yes = pcall(tradeable, u)
        if ok and yes then
            local un = UnitName(u)
            if type(un) == "string" and not ns.Auras.IsSecret(un) and Share.NamesMatch(un, name) then return u end
        end
    end
    return nil
end

-- "Refreshments trade" on the right-click menu (your click).
function Share.RefreshmentsTrade(unit)
    if InCombatLockdown() then ns.Print("You can't trade in combat.") return false end
    return Share.TradeWith(unit)
end

-- Left-click on Hand out.
function Share.HandOut()
    local nxt = Share.Next()
    if not nxt then
        if IsInGroup() then ns.Print("Everyone in your group has had food and water (Hand out > right-click > Start over).")
        else ns.Print("Target a player, or join a group, to hand out food and water.") end
        return false
    end
    return Share.TradeWith(nxt.unit, nxt)
end

-- ---------------------------------------------------------------------------
-- Filling the trade window

local function freeTradeSlots()
    local free = {}
    for i = 1, Share.SLOTS do
        local name = GetTradePlayerItemInfo and safe(GetTradePlayerItemInfo, i)
        if not name then table.insert(free, i) end
    end
    return free
end

function Share.IsTrading() return trade ~= nil end

-- ---------------------------------------------------------------------------
-- Who's the trade partner's class?

local function token(class)
    if type(class) ~= "string" or ns.Auras.IsSecret(class) or class == "" then return nil end
    if Share.CLASS_LABELS[class] then return class end
    -- A localized name ("Priest") -> token.
    for tok, lbl in pairs(Share.CLASS_LABELS) do if lbl:lower() == class:lower() then return tok end end
    local loc = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
    for tok, lbl in pairs(loc or {}) do if lbl == class then return tok end end
    return nil
end

local function cache() return ns.db.global.classCache end

-- Remember a unit's class by name (group, target, ...), for later trades.
function Share.Remember(unit)
    if not UnitExists(unit) or not UnitIsPlayer(unit) then return end
    local ok, _, class = pcall(UnitClass, unit)
    local name = UnitName(unit)
    class = ok and token(class)
    if class and type(name) == "string" and not ns.Auras.IsSecret(name) then cache()[name] = class end
end

function Share.RememberGroup()
    for _, u in ipairs(groupUnits()) do Share.Remember(u) end
    Share.Remember("target")
end

-- Find a class for a name. Returns class token and where it came from.
function Share.ClassForName(name)
    if not name then return nil end
    local units = { "target", "mouseover", "focus" }
    for _, u in ipairs(groupUnits()) do table.insert(units, u) end
    for _, u in ipairs(units) do
        if UnitExists(u) and UnitIsPlayer(u) then
            local n = UnitName(u)
            if Share.NamesMatch(n, name) then
                local ok, _, class = pcall(UnitClass, u)
                local t = ok and token(class)
                if t then return t, u end
            end
        end
    end
    local numGuild = rawget(_G, "GetNumGuildMembers") and safe(GetNumGuildMembers) or 0
    for i = 1, (numGuild or 0) do
        local ok, n, _, _, _, _, _, _, _, _, _, classFile = pcall(GetGuildRosterInfo, i)
        if ok and Share.NamesMatch(n, name) and token(classFile) then return token(classFile), "guild" end
    end
    local fl = rawget(_G, "C_FriendList")
    if fl and fl.GetNumFriends then
        for i = 1, (safe(fl.GetNumFriends) or 0) do
            local info = safe(fl.GetFriendInfoByIndex, i)
            if info and Share.NamesMatch(info.name, name) and token(info.className) then return token(info.className), "friends" end
        end
    end
    for n, class in pairs(cache()) do
        if Share.NamesMatch(n, name) then return class, "remembered" end
    end
    return nil
end

-- The partner's class: from the trade unit, else by name.
function Share.PartnerClass()
    local ok, _, class = pcall(UnitClass, "NPC")
    local t = ok and token(class)
    local name = UnitName("NPC")
    if (not name or ns.Auras.IsSecret(name)) and rawget(_G, "TradeFrameRecipientNameText") then
        name = safe(TradeFrameRecipientNameText.GetText, TradeFrameRecipientNameText)
    end
    if t then
        if name then cache()[name] = t end
        return t, "trade", name
    end
    local found, from = Share.ClassForName(name)
    return found, from, name
end

-- Put the planned stacks into the trade window. fromClick = the player pressed
-- the trade-window button (always fills, even if auto-offer is off).
function Share.Fill(fromClick)
    if not trade then return false, "no trade open" end
    if trade.filled and not fromClick then return false, "already filled" end
    local c = cfg()
    local free = freeTradeSlots()
    local level = UnitLevel("NPC")
    if type(level) ~= "number" or level <= 0 or ns.Auras.IsSecret(level) then level = nil end
    local class, _, pname = Share.PartnerClass()
    if pname and (not trade.name or trade.name == "?") then trade.name = pname end
    local manaUser = class and not ns.Auras.NO_MANA[class] or (not class and ns.Auras.UsesMana("NPC"))
    local water, food, fromRule = Share.Amounts(class, c, manaUser)
    trade.class = class
    if not class then
        ns.Print(("Couldn't tell %s's class: offering your usual %d water / %d food%s."):format(trade.name or "?", water, food,
            (c.water or 0) > water and " (no water: they may not use mana)" or ""))
    end
    if water + food == 0 then
        trade.filled = true
        ns.Print(("Nothing to add for %s: your %s rule is 0 water and 0 food."):format(trade.name or "?", Share.CLASS_LABELS[class] or "class"))
        return false, "rule is zero"
    end
    local stacks = Share.Stacks()
    local items, totals, short = Share.Plan(stacks, { level = level, water = water, food = food, manaUser = true, slots = #free })
    trade.filled = true
    if #items == 0 then
        local why = (#free == 0) and "the trade window is full" or
            ((level and #short > 0) and ("nothing conjured that a level " .. level .. " can use") or "no conjured food or water in your bags")
        ns.Print("Nothing added for " .. (trade.name or "?") .. ": " .. why .. ".")
        return false, why
    end
    local step = 0
    local function place()
        step = step + 1
        local it = items[step]
        if not it or not trade then return end
        if CursorHasItem and CursorHasItem() then ClearCursor() end
        local ok
        if it.split then ok = pcall(C_Container.SplitContainerItem, it.bag, it.slot, it.count)
        else ok = pcall(C_Container.PickupContainerItem, it.bag, it.slot) end
        if ok then ok = pcall(ClickTradeButton, free[step]) end
        if CursorHasItem and CursorHasItem() then ClearCursor() end
        if not ok then
            ns.Print("The game didn't let the addon add items. Drag them in yourself, or press \"Add food & water\" on the trade window.")
            return
        end
        if step < #items then C_Timer.After(0.15, place) end
    end
    place()
    local parts = {}
    if totals.water > 0 then table.insert(parts, totals.water .. " water") end
    if totals.food > 0 then table.insert(parts, totals.food .. " food") end
    local who = (trade.name or "?") .. (class and (" (" .. Share.CLASS_LABELS[class] .. ")") or "")
    local note = (class and fromRule and water == 0 and (c.water or 0) > 0) and " (no water for this class)" or ""
    ns.Print(("Offered %s to %s%s. Press Trade to finish."):format(table.concat(parts, " + "), who, note))
    local missing = {}
    if totals.water < water then table.insert(missing, ("%d of %d water"):format(totals.water, water)) end
    if totals.food < food then table.insert(missing, ("%d of %d food"):format(totals.food, food)) end
    if #missing > 0 then
        ns.Print("Not enough stock (or trade slots): only " .. table.concat(missing, " and ") .. ". The Conjure button makes more.")
    end
    return true, totals
end

function Share.OnTradeShow()
    local guid, name = UnitGUID("NPC"), UnitName("NPC")
    trade = { guid = guid, name = name, filled = false }
    local asked = pending and pending.guid == guid and (GetTime() - pending.at) < 30
    pending = nil
    local c = cfg()
    ns.Fire("SHARE_TRADE_SHOWN")
    -- Trades you opened with Refreshments trade (or Hand out) fill with the
    -- partner's class amounts; ordinary trades only if share.autoFill is on.
    -- You still press Trade.
    if asked or c.autoFill then
        C_Timer.After(0.2, function() Share.Fill(false) end)
    end
end

ns.On("WOW_TRADE_SHOW", Share.OnTradeShow)
ns.On("WOW_TRADE_ACCEPT_UPDATE", function(player, target)
    if trade and player == 1 and target == 1 then trade.accepted = true end
end)
-- "Trade complete." can arrive just after TRADE_CLOSED, so remember the last
-- closed trade for a moment.
local lastClosed
ns.On("WOW_UI_INFO_MESSAGE", function(_, message)
    local done = rawget(_G, "ERR_TRADE_COMPLETE")
    if not done or message ~= done then return end
    if trade then trade.accepted = true
    elseif lastClosed and GetTime() - lastClosed.at < 3 then Share.MarkServed(lastClosed.guid) end
end)
ns.On("WOW_TRADE_CLOSED", function()
    if trade then
        if trade.accepted then Share.MarkServed(trade.guid) end
        lastClosed = { guid = trade.guid, at = GetTime() }
    end
    trade = nil
    ns.Fire("SHARE_TRADE_CLOSED")
end)
