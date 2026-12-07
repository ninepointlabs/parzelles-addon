-- The buff queue behind the buff button: one next action at a time.
--
--   1. Me first: a watched buff of mine that's missing, or has less time left
--      than the warning time (armor, Arcane Intellect, Ice Barrier for Frost,
--      Amplify/Dampen Magic if ticked).
--   2. Then my consumables, out of combat and not mounted: buff food when Well
--      Fed is missing, a weapon oil (or a fishing lure on a pole).
--   3. Then other players, out of combat and only if "buff others" is on: my
--      group (nearest first), my target, then friendly players with a visible
--      nameplate. Strangers only ever get Arcane Intellect; Amplify/Dampen are
--      for the group. Intellect is skipped on classes without mana, and PvP-
--      flagged players are skipped unless I'm flagged too.
--
-- Rules it keeps (Blizzard's, and WoW Forever's):
--   * No casting or using here. UI/BuffButton.lua is a secure button; every
--     cast or use is your click or key press.
--   * Nothing is read in combat: Forever hides buff details in combat and the
--     secure button can't be re-aimed then anyway. The button keeps what it had.
--   * A rank has to land: never more than 10 levels above the target's level.
--   * Only spells this character knows (spellbook, any rank).
local _, ns = ...

local Buffs = {}
ns.Buffs = Buffs

Buffs.SKIP_SECONDS = 120     -- shift-click skip / refused cast
Buffs.RECENT_SECONDS = 4     -- just cast on them: wait for the aura to show
Buffs.RANK_REACH = 10        -- a rank lands on targets at most 10 levels below its learn level
Buffs.BRILLIANCE = "Arcane Brilliance" -- unconfirmed for Forever: used only once the spellbook has it
Buffs.WARN_STEPS = { 30, 60, 120 }
Buffs.ARMORS = { "Ice Armor", "Frost Armor", "Mage Armor" } -- one family: one at a time
Buffs.CAMP = "Camp Benefits"
Buffs.WELL_FED = "Well Fed"

-- Spell buffs. who: "self" (me only), "group" (me + my group), "all" (anyone friendly).
Buffs.SPELLS = {
    { key = "armor", names = Buffs.ARMORS, who = "self", label = "Armor" },
    { key = "intellect", spell = "Arcane Intellect", names = { "Arcane Intellect", "Arcane Brilliance", "Intellect" },
        who = "all", manaOnly = true, label = "Arcane Intellect" },
    { key = "iceBarrier", spell = "Ice Barrier", names = { "Ice Barrier" }, who = "self", spec = "Frost", cooldown = true, label = "Ice Barrier" },
    { key = "amplify", spell = "Amplify Magic", names = { "Amplify Magic", "Dampen Magic" }, who = "group", label = "Amplify Magic" },
    { key = "dampen", spell = "Dampen Magic", names = { "Dampen Magic", "Amplify Magic" }, who = "group", label = "Dampen Magic" },
}
Buffs.BY_KEY = {}
for _, b in ipairs(Buffs.SPELLS) do Buffs.BY_KEY[b.key] = b end

local skipped = {} -- id -> GetTime() when skipped
local recent = {}  -- guid -> GetTime() of our last cast on them

local function cfg() return ns.db.char.buffs end
local function now() return GetTime() end

local function safe(fn, ...)
    local r = { pcall(fn, ...) }
    if r[1] then return unpack(r, 2, table.maxn(r)) end
    return nil
end

-- ---------------------------------------------------------------------------
-- Pure helpers (tested headless)

-- Highest rank whose learn level is <= the caster's level and reaches the target.
-- Returns rank (or nil = cast by name, i.e. the highest you know).
function Buffs.RankFor(levels, casterLevel, targetLevel)
    if not levels or #levels == 0 then return nil end
    local top, fit
    for r, lvl in ipairs(levels) do
        if lvl <= casterLevel then
            top = r
            if not targetLevel or lvl <= targetLevel + Buffs.RANK_REACH then fit = r end
        end
    end
    if not top or fit == top then return nil end
    return fit or 1
end

function Buffs.CastName(spell, rank)
    if rank then return ("%s(Rank %d)"):format(spell, rank) end
    return spell
end

-- State of a buff: "up", "expiring", "missing", or nil (can't tell right now).
-- found: aura data / false / nil (from ns.Auras.Find); warn: seconds.
function Buffs.State(found, warn, t)
    if found == nil then return nil end
    if not found then return "missing" end
    local exp = found.expirationTime
    if type(exp) == "number" and not ns.Auras.IsSecret(exp) and exp > 0 then
        local left = exp - (t or now())
        if left < (warn or 60) then return "expiring", left end
        return "up", left
    end
    return "up"
end

-- State over a family of names: the best one wins (up > expiring > missing).
function Buffs.FamilyState(unit, names, warn)
    local best, bestLeft, bestName, unknown = nil, nil, nil, false
    local rankOf = { up = 3, expiring = 2, missing = 1 }
    for _, n in ipairs(names) do
        local st, left = Buffs.State(ns.Auras.Find(unit, n, "HELPFUL"), warn)
        if st == nil then unknown = true
        elseif not best or rankOf[st] > rankOf[best] then best, bestLeft, bestName = st, left, n end
    end
    if best == "up" or best == "expiring" then return best, bestLeft, bestName end
    if unknown then return nil end
    return best or "missing"
end

-- Queue order: me, my consumables, then others (confirmed in range first, group order, distance).
function Buffs.Sort(list)
    table.sort(list, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.tier == 3 then
            -- Others: confirmed in range first, then group / target / nameplates, then distance.
            local ak, bk = (a.rangeKnown and 0 or 1), (b.rangeKnown and 0 or 1)
            if ak ~= bk then return ak < bk end
            if (a.order or 0) ~= (b.order or 0) then return (a.order or 0) < (b.order or 0) end
            if a.dist and b.dist and a.dist ~= b.dist then return a.dist < b.dist end
            if a.guid ~= b.guid then return tostring(a.guid) < tostring(b.guid) end
        end
        return (a.prio or 0) < (b.prio or 0)
    end)
    return list
end

-- ---------------------------------------------------------------------------
-- Skips

function Buffs.Skip(id) if id then skipped[id] = now() end end
function Buffs.IsSkipped(id, t)
    local at = id and skipped[id]
    return at ~= nil and ((t or now()) - at) < Buffs.SKIP_SECONDS
end
function Buffs.ClearSkips() skipped = {} end
function Buffs.MarkRecent(guid) if guid then recent[guid] = now() end end
local function isRecent(guid, t) return guid and recent[guid] and (t - recent[guid]) < Buffs.RECENT_SECONDS end

-- ---------------------------------------------------------------------------
-- Client readers

function Buffs.Knows(name) return ns.Progress.Knows(name) end

-- Which armor to put up: your choice if you know it, else Ice > Frost, Mage Armor for Arcane.
function Buffs.ArmorChoice()
    local want = cfg().armor
    if want and want ~= "auto" and Buffs.Knows(want) then return want end
    if ns.DB.ActiveSpec() == "Arcane" and Buffs.Knows("Mage Armor") then return "Mage Armor" end
    for _, n in ipairs({ "Ice Armor", "Frost Armor", "Mage Armor" }) do
        if Buffs.Knows(n) then return n end
    end
    return nil
end

local function spellLevels(name)
    local rec = ns.Rotation.SpellRecord(name)
    return rec and rec.rank_learn_levels
end

local function unitLevel(unit)
    local l = safe(UnitLevel, unit)
    if type(l) ~= "number" or ns.Auras.IsSecret(l) or l <= 0 then return nil end
    return l
end

-- The cast for a spell on a unit, picking a rank that lands.
function Buffs.Cast(spell, unit)
    local rank = Buffs.RankFor(spellLevels(spell), UnitLevel("player") or 1, unit and not UnitIsUnit(unit, "player") and unitLevel(unit) or nil)
    return Buffs.CastName(spell, rank), rank
end

function Buffs.InRange(spell, unit)
    if UnitIsUnit("player", unit) then return true end
    if C_Spell and C_Spell.IsSpellInRange then
        local r = safe(C_Spell.IsSpellInRange, ns.Rotation.SpellId(spell) or spell, unit)
        if r ~= nil and not ns.Auras.IsSecret(r) then return r and true or false end
        r = safe(C_Spell.IsSpellInRange, spell, unit)
        if r ~= nil and not ns.Auras.IsSecret(r) then return r and true or false end
    end
    return nil
end

local function isPvP(unit)
    local f = rawget(_G, "UnitIsPVP")
    if not f then return false end
    local v = safe(f, unit)
    return v and not ns.Auras.IsSecret(v) and true or false
end

-- Unit tokens to look at, "nearest first": group, target, nameplates (you come first separately).
function Buffs.Candidates()
    local list, group = {}, {}
    if IsInRaid() then
        for i = 1, 40 do table.insert(group, "raid" .. i) end
    elseif IsInGroup() then
        for i = 1, 4 do table.insert(group, "party" .. i) end
    end
    for _, u in ipairs(group) do
        if UnitExists(u) then
            local d, checked = nil, false
            if UnitDistanceSquared then d, checked = safe(UnitDistanceSquared, u) end
            local dist = (checked and type(d) == "number" and not ns.Auras.IsSecret(d)) and d or nil
            table.insert(list, { unit = u, order = 1, dist = dist, group = true })
        end
    end
    table.insert(list, { unit = "target", order = 2 })
    for i = 1, 40 do
        local u = "nameplate" .. i
        if UnitExists(u) then table.insert(list, { unit = u, order = 3 }) end
    end
    return list
end

local function isGroupGuid(guid)
    if not guid then return false end
    local units = {}
    if IsInRaid() then for i = 1, 40 do units[#units + 1] = "raid" .. i end
    elseif IsInGroup() then for i = 1, 4 do units[#units + 1] = "party" .. i end end
    for _, u in ipairs(units) do
        if UnitExists(u) and UnitGUID(u) == guid then return true end
    end
    return false
end

local function watched(key)
    local w = cfg().watch
    return w and w[key]
end

local function iconFor(spell) return ns.Rotation.Icon(spell) end

-- 1. My own buffs.
function Buffs.SelfNeeds(t)
    local out, warn = {}, cfg().warn or 60
    local spec = ns.DB.ActiveSpec()
    for i, b in ipairs(Buffs.SPELLS) do
        local id = "self:" .. b.key
        if watched(b.key) and not Buffs.IsSkipped(id, t) and not (b.spec and spec ~= b.spec) then
            local spell = b.spell
            if b.key == "armor" then spell = Buffs.ArmorChoice() end
            if spell and Buffs.Knows(spell) then
                local st, left, upName = Buffs.FamilyState("player", b.names or { spell }, warn)
                if b.key == "armor" and st == "expiring" and upName and Buffs.Knows(upName) then spell = upName end
                local ready = true
                if b.cooldown then
                    local cd = ns.Auras.CooldownLeft(spell)
                    ready = cd == nil or cd <= 0
                end
                if (st == "missing" or st == "expiring") and ready then
                    table.insert(out, { tier = 1, prio = i, kind = "spell", key = b.key, spell = spell, cast = spell, unit = "player",
                        name = UnitName("player"), guid = UnitGUID("player"), id = id, self = true, state = st, left = left,
                        icon = iconFor(spell), rangeKnown = true })
                end
            end
        end
    end
    return out
end

-- 2. My consumables: buff food and weapon items (out of combat, not mounted).
local function enchantInfo()
    local f = rawget(_G, "GetWeaponEnchantInfo")
    if not f then return nil end
    local ok, hasMH, mhExp, _, _, hasOH, ohExp = pcall(f)
    if not ok then return nil end
    return { [16] = { has = hasMH, left = type(mhExp) == "number" and mhExp / 1000 or nil },
        [17] = { has = hasOH, left = type(ohExp) == "number" and ohExp / 1000 or nil } }
end

local function weaponIn(slot)
    local link = GetInventoryItemLink("player", slot)
    if not link or not (C_Item and C_Item.GetItemInfoInstant) then return nil end
    local _, _, _, _, _, classID, subclassID = safe(C_Item.GetItemInfoInstant, link)
    if classID ~= 2 then return nil end -- off-hand frills and shields aren't weapons
    return { slot = slot, subclass = subclassID, link = link }
end

function Buffs.ConsumableNeeds(t)
    local out, c, warn = {}, cfg(), cfg().warn or 60
    local mounted = rawget(_G, "IsMounted") and safe(IsMounted)
    if mounted then return out end
    local scan = ns.Consumables.Last()
    if c.food and not Buffs.IsSkipped("food", t) then
        local st = Buffs.State(ns.Auras.Find("player", Buffs.WELL_FED, "HELPFUL"), warn, t)
        if st == "missing" or st == "expiring" then
            local e = ns.Consumables.BuffFoodPick()
            if e then
                table.insert(out, { tier = 2, prio = 1, kind = "item", key = "food", id = "food", item = e, unit = "player", self = true,
                    state = st, label = e.name or "Buff food", icon = C_Item.GetItemIconByID and safe(C_Item.GetItemIconByID, e.itemID) or ns.Consumables.ICONS.buffFood,
                    rangeKnown = true })
            end
        end
    end
    if c.weapon then
        local ench = enchantInfo()
        for _, slot in ipairs({ 16, 17 }) do
            local w = weaponIn(slot)
            local id = "weapon:" .. slot
            if w and ench and not Buffs.IsSkipped(id, t) and not (w.subclass == ns.Consumables.FISHING_POLE and not c.lures) then
                local e_ = ench[slot]
                local need = not e_.has or (e_.left and e_.left < warn)
                if need then
                    local e = ns.Consumables.BestWeaponItem(scan.weapon, w, { level = UnitLevel("player"), lures = c.lures })
                    if e then
                        table.insert(out, { tier = 2, prio = 1 + slot, kind = "item", key = "weapon", id = id, item = e, slot = slot,
                            unit = "player", self = true, state = e_.has and "expiring" or "missing", label = e.name or "Weapon oil",
                            icon = C_Item.GetItemIconByID and safe(C_Item.GetItemIconByID, e.itemID) or ns.Consumables.ICONS.oil, rangeKnown = true })
                    end
                end
            end
        end
    end
    return out
end

-- 3. Other players. Returns needs, how many were out of range, and how many
-- in my group (me included) need Intellect (for Brilliance).
function Buffs.OtherNeeds(t)
    local out, outOfRange, groupNeed = {}, 0, 0
    local c, warn = cfg(), cfg().warn or 60
    local mePvP = isPvP("player")
    local seen = { [UnitGUID("player") or "?"] = true }
    for _, cand in ipairs(Buffs.Candidates()) do
        local u = cand.unit
        local guid = UnitExists(u) and UnitGUID(u)
        if guid and not ns.Auras.IsSecret(guid) and not seen[guid] then
            seen[guid] = true
            local ok = UnitIsPlayer(u) and UnitCanAssist("player", u) and not UnitIsDeadOrGhost(u) and UnitIsConnected(u)
                and not isRecent(guid, t) and not (isPvP(u) and not mePvP)
            local inGroup = cand.group or isGroupGuid(guid)
            if ok then
                for i, b in ipairs(Buffs.SPELLS) do
                    local id = guid .. ":" .. b.key
                    local allowed = (b.who == "all") or (b.who == "group" and inGroup)
                    if allowed and watched(b.key) and Buffs.Knows(b.spell) and not Buffs.IsSkipped(id, t)
                        and not (b.manaOnly and not ns.Auras.UsesMana(u)) then
                        local st = Buffs.FamilyState(u, b.names, warn)
                        if st == "missing" or st == "expiring" then
                            local range = Buffs.InRange(b.spell, u)
                            if range == false then
                                outOfRange = outOfRange + 1
                            else
                                if b.key == "intellect" and inGroup then groupNeed = groupNeed + 1 end
                                table.insert(out, { tier = 3, prio = i, kind = "spell", key = b.key, spell = b.spell, unit = u, guid = guid,
                                    name = UnitName(u), id = id, order = inGroup and 1 or cand.order, dist = cand.dist, group = inGroup,
                                    state = st, icon = iconFor(b.spell), rangeKnown = range == true })
                            end
                        end
                    end
                end
            end
        end
    end
    return out, outOfRange, groupNeed
end

local function powderCount()
    if C_Item and C_Item.GetItemCount then return safe(C_Item.GetItemCount, ns.Consumables.ARCANE_POWDER) or 0 end
    return 0
end

-- Arcane Brilliance instead of Intellect: known, reagent in bags, a party (not a
-- raid: research can't say if Forever's is party- or raid-wide), enough need it.
function Buffs.UseBrilliance(groupNeed)
    local ai = ns.db.char.intellect
    return ai.brilliance and IsInGroup() and not IsInRaid() and (groupNeed or 0) >= (ai.brillianceMin or 3)
        and Buffs.Knows(Buffs.BRILLIANCE) and powderCount() > 0 or false
end

-- The whole queue (out of combat only). Returns list, reason-if-empty, outOfRange.
function Buffs.Queue(t)
    t = t or now()
    if InCombatLockdown() then return nil, "in combat" end
    local list = {}
    for _, e in ipairs(Buffs.SelfNeeds(t)) do table.insert(list, e) end
    for _, e in ipairs(Buffs.ConsumableNeeds(t)) do table.insert(list, e) end
    local others, outOfRange, groupNeed = {}, 0, 0
    if cfg().others then others, outOfRange, groupNeed = Buffs.OtherNeeds(t) end
    for _, e in ipairs(list) do if e.key == "intellect" then groupNeed = groupNeed + 1 end end
    for _, e in ipairs(others) do table.insert(list, e) end
    Buffs.Sort(list)
    -- Group version: one Brilliance on yourself covers the party.
    if Buffs.UseBrilliance(groupNeed) then
        for _, e in ipairs(list) do
            if e.key == "intellect" and (e.self or e.group) then
                e.spell, e.unit, e.name, e.guid, e.brilliance = Buffs.BRILLIANCE, "player", UnitName("player"), UnitGUID("player"), true
                e.icon = iconFor(Buffs.BRILLIANCE)
                break
            end
        end
    end
    for _, e in ipairs(list) do
        if e.kind == "spell" then e.cast = Buffs.Cast(e.spell, e.unit) end
    end
    local reason
    if #list == 0 then
        reason = outOfRange > 0 and (outOfRange .. " need a buff but are out of range") or "everyone is buffed"
    end
    return list, reason, outOfRange
end

-- One line, in plain words: what's next and why.
function Buffs.Explain(e)
    if not e then return "nothing to do" end
    local why = e.state == "expiring" and ("runs out in " .. math.floor(e.left or 0) .. "s") or "it's missing"
    if e.key == "food" then return ("Eat %s: Well Fed %s."):format(e.label or "buff food", e.state == "expiring" and "is about to run out" or "is missing") end
    if e.key == "weapon" then return ("Put %s on your %s: %s."):format(e.label or "an oil", e.slot == 17 and "off hand" or "main hand",
        e.state == "expiring" and "the current one is about to run out" or "nothing's on it") end
    local who = e.self and "you" or (e.name or "?")
    local extra = ""
    if e.brilliance then extra = " Arcane Brilliance covers the party in one cast." end
    if e.cast ~= e.spell then extra = extra .. (" %s is used so it lands on a level %s."):format(e.cast, tostring(unitLevel(e.unit) or "?")) end
    if e.self then return ("%s on you: %s.%s"):format(e.spell, why, extra) end
    return ("%s on %s: %s (%s).%s"):format(e.spell, who, why, e.group and "your group" or (e.order == 2 and "your target" or "nameplate"), extra)
end

-- ---------------------------------------------------------------------------
-- Own buff drops (sound) and Camp Benefits (ding). Out of combat only.

local wasUp = {}
local campUp -- nil until the first look (no ding for a buff that was up at login)

local function playSound(kit, fallback)
    local ps = rawget(_G, "PlaySound")
    local kits = rawget(_G, "SOUNDKIT")
    if ps then pcall(ps, (kits and kits[kit]) or fallback, "Master") end
end

function Buffs.WatchAuras()
    if InCombatLockdown() or not ns.db then return end
    local c = cfg()
    local dropped
    for _, b in ipairs(Buffs.SPELLS) do
        local spell = b.spell or Buffs.ArmorChoice()
        if watched(b.key) and spell and Buffs.Knows(spell) then
            local st = Buffs.FamilyState("player", b.names, 0)
            if st ~= nil then
                if wasUp[b.key] and st == "missing" then dropped = b.label end
                wasUp[b.key] = (st ~= "missing")
            end
        end
    end
    if dropped and c.sound then playSound("RAID_WARNING", 8959) end
    local camp = ns.Auras.Find("player", Buffs.CAMP, "HELPFUL")
    if camp ~= nil then
        local up = camp and true or false
        if campUp == false and up and c.campDing then
            playSound("READY_CHECK", 8960)
            ns.Print("|cff3fdc5aCamp Benefits|r: you're rested up by the fire.")
        end
        campUp = up
    end
    return dropped
end

function Buffs.ResetWatch() wasUp, campUp = {}, nil end

-- "You can make more": when the last of a crafted weapon item is used up.
local lastWeaponItem
function Buffs.NoteWeaponItem(e) lastWeaponItem = e and e.itemID end
function Buffs.CheckCraftNote()
    if not lastWeaponItem or not cfg().craftNote then return end
    local w = ns.Consumables.WEAPON_ITEMS[lastWeaponItem]
    local count = C_Item and C_Item.GetItemCount and safe(C_Item.GetItemCount, lastWeaponItem) or 0
    if (count or 0) == 0 then
        if w and w.craft and Buffs.Knows(w.craft) then
            ns.Print(("That was your last %s. You can make more with %s."):format(w.name or "one", w.craft))
        end
        lastWeaponItem = nil
    end
end
