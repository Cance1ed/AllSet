-- Run from the addon root: lua tools/custom_raid_pack_spec.lua
local G = { UI = {} }
local function noop() end
function CreateFrame() return { RegisterEvent = noop, SetScript = noop } end
function UnitClass() return "潜行者", "ROGUE" end
function UnitLevel() return 60 end
function GetInventoryItemLink() end
function GetInventoryItemID() end
function time() return 123 end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
C_Item, SlashCmdList = { GetItemInfo = noop, GetItemInfoInstant = noop }, {}
for _, file in ipairs({"Modules", "Gear", "Data_Prep", "Prep", "SupplyPlan", "Scan", "Window"}) do
    assert(loadfile(file .. ".lua"))("AllSet", G)
end
assert(loadfile("AllSet_Supplies/Ranking.lua"))("AllSet_Supplies", {})
assert(loadfile("AllSet_Supplies/Tab_Supplies.lua"))("AllSet_Supplies", {})
local function upvalue(fn, name)
    for i = 1, 50 do
        local key, value = debug.getupvalue(fn, i)
        if key == name then return value end
        if not key then break end
    end
    error("Missing upvalue: " .. name)
end
-- Use the actual dropdown's transition and the production shopping list.
local selectPack = upvalue(G.Tabs.supply.Build, "BrowsePack")
local item, extra = 13452, 13446
local owned = {[item] = 1}
G.RaidWeaponHands = function() return "sharp" end
G.GetPrepEffectiveOwned = function(id) return owned[id] or 0, owned[id] or 0, 0 end
G.GetSupplyMarketPrice = function() return 100, 99 end
local refreshedPlan
G.RefreshUI = function() refreshedPlan = G.GetUnifiedPlan(true) end
AllSetDB = {prepSpecAuto = false, prepSpecKey = "ROGUE:combat", raidScene = "raid",
    supplySubMode = "raid", gearSpecKey = "ROGUE:combat", autoProfile = false,
    prepRaidChecked = {[item] = true}, prepRaidQty = {[item] = 6}}
G.EnsureDefaults()
G.RefreshRaidSupplies()
local defaultKey = G.GetDefaultRaidPackKey()
local function row(id)
    for _, candidate in ipairs(G.BuildRaidPlan().candidates) do
        if #candidate.members == 1 and candidate.members[1].id == id then return candidate end
    end
    error("Missing row: " .. id)
end
local function shopping(id, plan)
    for _, entry in ipairs((plan or G.BuildUnifiedShoppingList()).rows) do
        if entry.id == id and entry.kind == "raid" then return entry end
    end
end
local function assertQty(target, plan)
    local e = assert(shopping(item, plan))
    assert(e.totalQty == target and e.needQty == math.max(0, target - owned[item]),
        ("cart expected %d, got %s"):format(target, tostring(e.totalQty)))
    assert(G.RaidPlanQty(row(item).members[1]) == target, "plan quantity differs from cart")
end

-- A and B use the same item but different targets, plus a B-only item.
G.SetRaidPlanQty(row(item), 2)
local a = assert(G.CreateCustomRaidPack("常规", true))
assertQty(2)
assert(AllSetGlobalDB.customRaidPacks[1].qty[item] == 2)
do
    local B={}
    assert(loadfile("AllSet_Supplies/Town.lua"))("AllSet_Supplies",B)
    local original=G.DetectPrepSpecKey
    G.DetectPrepSpecKey=function()return "ROGUE:subtlety" end
    B.Town.Config().profiles={["ROGUE:subtlety/raid"]={[item]={target=99,custom=true}}}
    local stock=B.Town.Snapshot()
    assert(stock.byID[item].target==2 and stock.key==a,"track the selected custom pack, not the player's spec")
    assert(AllSetGlobalDB.customRaidPacks[1].qty[item]==2)
    G.DetectPrepSpecKey=original
end
G.SetRaidPlanQty(row(item), 10)
G.SetRaidItemChecked(extra, true)
G.SetRaidItemQty(extra, 3)
local b = assert(G.CreateCustomRaidPack("开荒", true))
assertQty(10)
assert(shopping(extra).totalQty == 3)
assert(AllSetGlobalDB.customRaidPacks[1].qty[item] == 2)
assert(AllSetGlobalDB.customRaidPacks[2].qty[item] == 10)
assert(AllSetDB.raidPlanQty.raid[item] == 2, "custom edits changed built-in quantity")
selectPack(a)
assertQty(2, refreshedPlan)
assert(not shopping(extra, refreshedPlan), "B's shopping item leaked into A")
assert(not G.Town.Snapshot().byID[extra] and G.Town.Snapshot().byID[item].target==2)
selectPack(b)
assertQty(10, refreshedPlan)
assert(shopping(extra, refreshedPlan).totalQty == 3)
assert(G.Town.Snapshot().byID[extra].target==3 and G.Town.Snapshot().byID[item].target==10)

-- Unsaved adjustments are not written into a different plan or saved on switch.
G.StepRaidPlanQty(row(item), 1)
assertQty(11)
assert(G.Town.Snapshot().byID[item].target==11)
selectPack(a)
assertQty(2)
selectPack(b)
assertQty(10)
G.SetRaidPlanQty(row(item), 12)
G.SetRaidItemChecked(extra, false)
assert(G.SyncCheckedToActiveRaidPack() == 1)
assert(AllSetGlobalDB.customRaidPacks[2].qty[item] == 12)
assert(AllSetGlobalDB.customRaidPacks[2].qty[extra] == nil)
selectPack(defaultKey)
assertQty(2, refreshedPlan)
assert(AllSetDB.raidPackWorking == nil)
selectPack(b)
assertQty(12)

-- Simulate reload with separate tables (no in-memory references required).
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for key, val in pairs(v) do out[key] = copy(val) end
    return out
end
AllSetDB, AllSetGlobalDB = copy(AllSetDB), copy(AllSetGlobalDB)
G.RefreshRaidSupplies()
assertQty(12)
selectPack(a)
assertQty(2)

-- Legacy custom packs without qty follow character/scene defaults until saved.
local legacy = "custom_legacy"
table.insert(AllSetGlobalDB.customRaidPacks, {key = legacy, name = "旧套餐", items = {[item] = true}})
selectPack(defaultKey)
G.SetRaidPlanQty(row(item), 6)
selectPack(legacy)
assertQty(6)
assert(AllSetGlobalDB.customRaidPacks[3].qty == nil)
G.SetRaidPlanQty(row(item), 7)
assert(G.SyncCheckedToActiveRaidPack() == 1)
assert(AllSetGlobalDB.customRaidPacks[3].qty[item] == 7)
assert(G.ResetOrDeleteActiveRaidPack())
assertQty(6)
selectPack(b)
assertQty(12)
selectPack(defaultKey)
assertQty(6)
-- Existing manual-only oils and chili retain their original quantities across
-- strategy changes and re-selection. No equipment defaults enter custom packs.
for _, oil in ipairs({3824, 3829}) do
    local saved = {key="custom_oil_"..oil, name="自备武器油", items={[oil]=true,[12217]=true},
        qty={[oil]=7,[12217]=11}}
    table.insert(AllSetGlobalDB.customRaidPacks, saved)
    for _, strategy in ipairs({"recommended", "price"}) do
        AllSetDB.raidPlanStrategy = strategy
        selectPack(saved.key)
        assert(shopping(oil).totalQty == 7 and shopping(12217).totalQty == 11)
        local stock=G.Town.Snapshot()
        assert(stock.byID[oil].target==7 and stock.byID[12217].target==11)
        local pack = G.ResolveRaidPack(saved.key)
        assert(pack.totalCount == 2 and pack.itemSet[oil] and pack.itemSet[12217])
        selectPack(defaultKey)
        assert(saved.items[oil] and saved.items[12217] and saved.qty[oil] == 7 and saved.qty[12217] == 11)
        assert(not saved.items[18262] and not saved.items[12404])
    end
end
print("PASS: custom raid packs save and restore items & quantities, isolate edits, preserve legacy/default behavior and update stock-aware cart")
