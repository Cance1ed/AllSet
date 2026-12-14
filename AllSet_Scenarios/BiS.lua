-- Optional, read-only integration. In particular, do not call LoadBisAuto:
-- that would replace the player's selected list in Naowh.
local G, S = AllSetCore, AllSetCore.Scenarios
local empty = {}
local aliases = {beastmastery="beast-mastery", feralcat="feral-dps", feralbear="feral-tank"}
local function field(t, key)
    if type(t) == "table" then return rawget(t, key) end
    return nil
end

local function ranking(data, spec)
    local key = (aliases[spec.spec] or spec.spec) .. "-" .. spec.class:lower()
    for _, row in ipairs(field(data, "specs") or empty) do
        if row.class == spec.class and row.key == key then return row end
    end
end

local function slotFor(id, j, db)
    local read = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if read then
        local _, _, _, loc = read(id)
        local indices = loc and G.locations[loc:gsub("^INVTYPE_", "")]
        if indices then return G.inventorySlots[indices[1]] end
    end
    local facts = field(field(j, "ItemStats"), id)
    local item = field(field(db, "item"), id)
    return S.InventoryTypeSlot[(facts and facts[1]) or (item and item[7])]
end

local labels = {
    ["World drop"]="世界掉落", Crafted="制造", Quest="任务", ["Quest Reward"]="任务奖励",
    ["Quest (Horde)"]="部落任务", ["Quest (Alliance)"]="联盟任务", Reputation="声望",
    Leatherworking="制皮", Tailoring="裁缝", Blacksmithing="锻造", Engineering="工程学",
    ["Hyjal Summit"]="海加尔峰", ["The Barrow Deeps"]="深穴", ["Onyxia's Lair"]="奥妮克希亚的巢穴",
}
local function sourceFor(n, data, id)
    local source = field(field(data, "sources"), id)
    local english = source
    local read = field(n, "BiSSource")
    if type(read) == "function" then
        local ok, text = pcall(read, id)
        if ok and type(text) == "string" then source = text end
    end
    local spot = field(field(n, "BiSSpots"), id)
    if not source and spot then source = spot.name end
    if S.LocalizeSource then
        english = english or source
        source = S.LocalizeSource(source, id)
    elseif type(source) == "string" then
        local who, where = source:match("^(.+) · (.+)$")
        if who then source = (labels[who] or who) .. " · " .. (labels[where] or where) end
        source = labels[source] or source
    end
    if spot and spot.x and spot.y then
        source = ("%s (%.1f, %.1f)"):format(source or "位置", spot.x, spot.y)
    end
    return source, type(english) == "string" and english or nil
end

-- Phase 1 T1 quests and token locations. Do not assume a boss drops the
-- finished piece, or infer hidden drops from neighbouring item IDs.
-- https://www.method.gg/wow-forever/all-wow-forever-tier-one-raid-sets-sources-and-quests
local tierClass = {
    [2098]="MAGE",
    [2099]="ROGUE",[2100]="WARLOCK",[2101]="HUNTER",[2102]="WARRIOR",[2103]="WARRIOR",
    [2104]="PRIEST",[2105]="PRIEST",[2106]="PALADIN",[2107]="PALADIN",[2108]="PALADIN",
    [2109]="SHAMAN",[2110]="SHAMAN",[2111]="SHAMAN",
    [2112]="DRUID",[2113]="DRUID",[2114]="DRUID",[2115]="DRUID",
}
local tierQuest = {
    [1]={"奥妮克希亚","黑石塔上层"}, [3]={"海加尔峰 · 卡斯里斯","斯坦索姆"},
    [5]={"海加尔峰 · 荒野之王","塑造者平台"}, [8]={"海加尔峰 · 追踪者静风","通灵学院"},
    [7]={"腿部兑换物来源待确认","厄运之槌北"}, [10]={"手部兑换物来源待确认","厄运之槌西"},
}
local function build(spec, n, data, j, df, db)
    local row = ranking(data, spec)
    local out = {items={}, count=0, raidCount=0, updated=row and row.updated}
    local providers = {}
    local notYet = field(j, "NotYet") or empty
    local function itemFor(id, preferred)
        if type(id) ~= "number" or id <= 0 or notYet[id] then return end
        if out.items[id] then return out.items[id] end
        local slot = preferred or slotFor(id, j, db)
        if not slot then return end
        local item = {slot=slot}
        out.items[id], out.count = item, out.count + 1
        return item
    end
    if row then
        providers.Naowh = true
        local function include(ids, slot, key)
            for rank, id in ipairs(ids or empty) do
                local item = itemFor(id, slot)
                if item then
                    if not item[key] or rank < item[key] then
                        item[key] = rank
                        if key == "rank" then item.slot = slot end
                    end
                end
            end
        end
        for _, slot in ipairs(G.inventorySlots) do
            include(row.slots and row.slots[slot], slot, "rank")
            include(row.raid and row.raid[slot], slot, "raidRank")
            include(row.preRaid and row.preRaid[slot], slot, "preRank")
        end
        include(row.trinkets, 13, "simRank")
        for id, item in pairs(out.items) do
            item.rank = item.rank or item.raidRank or item.preRank or item.simRank
            item.source, item.sourceEnglish = sourceFor(n, data, id)
        end
    end
    local function raidItem(item)
        if not item.raid then item.raid, out.raidCount = true, out.raidCount + 1 end
    end
    S.ForEachRaidDrop(function(id, instance, raid, boss, npc, provider, token)
        local set = token and S.ItemSet(id)
        if set and set.class and set.class ~= spec.class then return end
        local item = itemFor(id)
        if not item or item.raid then return end
        providers[provider] = true
        raidItem(item)
        item.instance, item.npc, item.token = instance, npc, token
        item.source = (labels[raid] or raid or "团本") .. " · " .. (boss or "首领待确认")
        if S.SourceLabel then
            item.sourceEnglish = (item.sourceEnglish or "").." "..(raid or "").." "..(boss or "")
            item.source = (S.SourceLabel(raid) or "团本").." · "..
                (S.SourceLabel(boss) or (npc and "首领 #"..npc) or "首领待确认")
        end
        if token then item.source = item.source .. " · 兑换物 #" .. token end
    end)
    local function tier(setID, items, source)
        if tierClass[setID] ~= spec.class then return end
        for _, id in ipairs(items or empty) do
            local item = itemFor(id)
            local route = item and tierQuest[item.slot]
            if route and not item.tier then
                item.tier = setID
                providers[source] = true
                raidItem(item)
                local npc = "Loren Ravenlock"
                item.sourceEnglish = (item.sourceEnglish or "").." "..npc
                item.source = (item.token and item.source or route[1]) ..
                    " → 海加尔山塔楼邮箱旁 " .. (S.SourceLabel and S.SourceLabel(npc) or npc) ..
                    " → " .. route[2] .. "任务"
            end
        end
    end
    for _, set in ipairs(field(field(df, "RaidSetData"), "sets") or empty) do
        if set.revealed ~= false then tier(set.id, set.ids, "无限副本手册") end
    end
    for id, set in pairs(field(db, "iset") or empty) do tier(id, set.items, "ForeverDB") end
    if out.count == 0 then return nil end
    local names = {}
    for _, name in ipairs({"Naowh","无限副本手册","ForeverDB"}) do
        if providers[name] then names[#names+1] = name end
    end
    out.name = table.concat(names, " + ")
    return out
end

local function request(name)
    local api = C_AddOns or empty
    if api.DoesAddOnExist and not api.DoesAddOnExist(name) then return end
    if api.GetAddOnEnableState and api.GetAddOnEnableState(name, UnitName and UnitName("player")) == 0 then return end
    if api.IsAddOnLoaded and api.IsAddOnLoaded(name) then return end
    local loadAddon = api.LoadAddOn or LoadAddOn
    if loadAddon then loadAddon(name) end
end

local function sync()
    if InCombatLockdown and InCombatLockdown() then return end
    -- Load enabled providers, never enable a disabled one. Failure in one
    -- (missing, wrong client version, etc.) must not suppress the others.
    if not field(_G.NaowhForever, "BiSData") then
        if not field(_G.NaowhForever, "BiS") then pcall(request, "NaowhForever_BiS") end
        if field(_G.NaowhForever, "BiS") then pcall(request, "NaowhForever_BiSData") end
    end
    if not field(_G.NaowhForever, "Journal") then pcall(request, "NaowhForever_DungeonJournal") end
    if not _G.DF_NS then pcall(request, "DungeonsForever") end
    if not _G.ForeverDB then pcall(request, "ForeverDB") end
end

local cache
function S.ReadBiS(specKey, classToken, load)
    local spec = G.GEAR_SPEC_BY_KEY[specKey]
    if not spec or spec.class ~= classToken then return nil end
    -- Naowh installs a lazy __index that loads an addon on a normal field
    -- read. Use rawget until the player explicitly requests extra data.
    if load == true then sync() end
    local n = _G.NaowhForever
    local j, df = field(n, "Journal"), _G.DF_NS
    local data, db = field(n, "BiSData"), _G.ForeverDB
    if not load and cache and cache.spec == spec and cache.data == data and cache.j == j
        and cache.df == df and cache.db == db then return cache.result end
    local result = build(spec, n, data, j, df, db)
    cache = {spec=spec, data=data, j=j, df=df, db=db, result=result}
    return result
end
