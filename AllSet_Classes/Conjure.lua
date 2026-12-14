local W = AllSetCore.Workshop
local Gifts = {}
W.Gifts = Gifts

-- Forever 1.60.1. The recipient's item requirement differs from the spell's
-- training level. Healthstone variants are ordered by Improved Healthstone.
local ranks = {
    MAGE = {
        { level=1,  spell=5504,  items={5350} },
        { level=5,  spell=5505,  items={2288} },
        { level=15, spell=5506,  items={2136} },
        { level=25, spell=6127,  items={3772} },
        { level=35, spell=10138, items={8077} },
        { level=45, spell=10139, items={8078} },
        { level=55, spell=10140, items={8079} },
    },
    WARLOCK = {
        { level=1,  spell=6201,  items={5512,19004,19005} },
        { level=12, spell=6202,  items={5511,19006,19007} },
        { level=24, spell=5699,  items={5509,19008,19009} },
        { level=36, spell=11729, items={5510,19010,19011} },
        { level=48, spell=11730, items={9421,19012,19013} },
    },
}
local items = {}
for role, list in pairs(ranks) do
    for index, row in ipairs(list) do
        row.rank = index
        for quality, id in ipairs(row.items) do
            items[id] = { role=role, rank=index, level=row.level, quality=quality }
        end
    end
end

local function Read(f, ...)
    if not f then return end
    local ok, value = pcall(f, ...)
    if ok and not W.IsSecret(value) then return value end
end

function Gifts.Role()
    local _, role = UnitClass("player")
    if ranks[role] then return role end
end

local function Name(unit)
    local name = Read(GetUnitName, unit, true) or Read(UnitName, unit)
    if name and name ~= "" and name ~= UNKNOWNOBJECT then return name end
end

local function Level(unit)
    local n = Read(UnitLevel, unit)
    if type(n) == "number" and n > 0 then return n end
end

-- An arbitrary selected target must never set the rank during a trade.
local function Recipient(trade)
    if not trade then
        if Read(UnitIsPlayer, "target") and Read(UnitIsFriend, "player", "target") then
            return Read(UnitGUID, "target") or Name("target"), Level("target"), Name("target")
        end
        return "player", Level("player"), Name("player")
    end
    local guid, name = Read(UnitGUID, "npc"), Name("npc")
    if not name and TradeFrameRecipientNameText then
        local displayed = Read(TradeFrameRecipientNameText.GetText, TradeFrameRecipientNameText)
        if displayed and displayed ~= "" and displayed ~= UNKNOWNOBJECT then name = displayed end
    end
    local level = Level("npc")
    if not level and (guid or name) then
        local function Match(unit)
            if Read(UnitIsUnit, "npc", unit) or (guid and guid == Read(UnitGUID, unit))
                or (not guid and name and name == Name(unit)) then
                return Level(unit)
            end
        end
        level = Match("target")
        if not level and Read(IsInGroup) then
            local group = Read(IsInRaid) and "raid" or "party"
            for i=1, Read(GetNumGroupMembers) or 0 do
                level = Match(group .. i)
                if level then break end
            end
        end
    end
    return guid or name, level, name
end

local function Knows(id)
    return W:IsSpellKnown(id) or Read(IsPlayerSpell, id)
        or Read(C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook, id)
        or Read(C_SpellBook and C_SpellBook.IsSpellInSpellBook, id)
end

local function Slot(index)
    local name, icon = GetTradePlayerItemInfo(index)
    if W.IsSecret(name) or W.IsSecret(icon) then return true end
    local link = Read(GetTradePlayerItemLink, index)
    if not (name or icon or link) then return false end
    local id = link and tonumber(link:match("item:(%d+)"))
    return true, items[id]
end

local function FindSpace(role)
    local empty
    for index=1,6 do
        local occupied, item = Slot(index)
        if not occupied and not empty then empty = index end
        if role == "WARLOCK" and item and item.role == role then return nil, "offered" end
    end
    if not empty then return nil, "full" end
    return empty
end

local function ScanBags(plan)
    if not C_Container then return end
    local best
    for bag=W.FIRST_BAG,W.LAST_BAG do
        for slot=1,C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and not W.IsSecret(info.itemID) and info.itemID
            local item = items[id]
            if item and item.role == plan.role and item.level <= plan.level and not W.IsSecret(info.isLocked)
                and not info.isLocked and not W.IsSecret(info.isBound) and not info.isBound
                and not W.IsSecret(info.stackCount) then
                local count = info.stackCount or 1
                if count > 0 and (not best or item.rank > best.rank or (item.rank == best.rank
                    and (item.quality > best.quality or item.quality == best.quality and count > best.count))) then
                    best = { id=id, rank=item.rank, quality=item.quality, count=count, bag=bag, slot=slot }
                end
            end
        end
    end
    plan.stock = best
end

function Gifts.Plan(trade)
    local role = Gifts.Role()
    if not role or not W.classesActive or not W.db or InCombatLockdown() then return end
    local trading = TradeFrame and TradeFrame:IsShown() or false
    if trading ~= trade or (trade and not W.db.tradeGifts) then return end
    local who, level, name = Recipient(trade)
    local plan = {role=role, who=who, level=level, name=name, trade=trade}
    if not who or not level then plan.reason = "unknown" return plan end
    local list = ranks[role]
    for i=#list,1,-1 do
        local rank = list[i]
        if rank.level <= level and Knows(rank.spell) then plan.recipe = rank break end
    end
    ScanBags(plan)
    if trade then plan.space, plan.reason = FindSpace(role) end
    return plan
end

function Gifts.Same(a, b, giving)
    if not a or not b or not a.who or a.who ~= b.who or a.level ~= b.level or a.role ~= b.role
        or a.trade ~= b.trade then return false end
    if not giving then return a.recipe and a.recipe == b.recipe end
    local from, to = a.stock, b.stock
    return a.space and a.space == b.space and from and to and from.id == to.id
        and from.bag == to.bag and from.slot == to.slot and from.count == to.count
end

-- Only called from the player's click. Never accept a trade or use slot 7.
function Gifts.Place(shown)
    local now = Gifts.Plan(true)
    if not Gifts.Same(shown, now, true) then return false, "changed" end
    if GetCursorInfo() then return false, "cursor" end
    local s = now.stock
    if now.role == "WARLOCK" and s.count > 1 then
        C_Container.SplitContainerItem(s.bag, s.slot, 1)
    else
        C_Container.PickupContainerItem(s.bag, s.slot)
    end
    local kind, itemID = GetCursorInfo()
    local who, level = Recipient(true)
    if kind ~= "item" or W.IsSecret(itemID) or itemID ~= s.id or not TradeFrame:IsShown()
        or who ~= now.who or level ~= now.level or Slot(now.space) then
        if kind == "item" then ClearCursor() end
        return false, "changed"
    end
    ClickTradeButton(now.space)
    if GetCursorInfo() then ClearCursor() return false, "failed" end
    return true
end
