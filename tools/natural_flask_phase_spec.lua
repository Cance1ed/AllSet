-- Run from the addon root: lua tools/natural_flask_phase_spec.lua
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

local naturalIDs = {274273, 274274, 274275, 274276}
local item, future = naturalIDs[1], 23122 -- Consecrated Sharpening Stone, still P2+.
G.RaidWeaponHands = function() return "sharp" end
G.GetPrepEffectiveOwned = function(id)
    local n = id == item and 2 or 0
    return n, n, 0
end
G.GetSupplyMarketPrice = function() return 100, 99 end
AllSetDB = {prepSpecAuto = false, prepSpecKey = "ROGUE:combat", raidScene = "raid",
    supplySubMode = "raid", gearSpecKey = "ROGUE:combat", autoProfile = false}
G.EnsureDefaults()

local function candidate(plan, id)
    for _, row in ipairs(plan.candidates) do
        if #row.members == 1 and row.members[1].id == id then return row end
    end
end
local function visible(id)
    for _, entry in ipairs(G.prepRaidAll) do
        if entry.id == id then return entry end
    end
end
local function refresh(optional, later)
    AllSetDB.prepShowOptional, AllSetDB.prepIncludeP2 = optional, later
    G.RefreshRaidSupplies()
    return G.BuildRaidPlan()
end

local plan = refresh(false, false)
assert(candidate(plan, 18262), "Elemental Sharpening Stone must not require P2+")
for _, id in ipairs(naturalIDs) do
    assert(not visible(id), "unchecked flask must remain optional: " .. id)
    assert(not AllSetDB.prepRaidChecked[id])
end
plan = refresh(true, false)
for _, id in ipairs(naturalIDs) do
    local entry = assert(visible(id), "available optional flask hidden by phase filter: " .. id)
    local row = assert(candidate(plan, id))
    assert(row.optional and not entry.checked and entry.def.defaultQty == 2)
    assert(G.RaidRowHint(row, plan) == "额外属性仅在海加尔山、海加尔峰和深穴生效")
end
assert(G.RAID_CONSUMABLES[future].phase > 1)
assert(not visible(future) and not candidate(plan, future))
plan = refresh(true, true)
assert(G.prepRaidByID[future] and candidate(plan, future), "the phase control must work both ways")

-- Saved flask quantities and stock-aware export are independent of the phase switch.
plan = refresh(true, false)
local defaultPack = G.GetDefaultRaidPackKey()
G.CheckRaidPlanRow(plan, assert(candidate(plan, item)), true)
G.SetRaidPlanQty(assert(candidate(G.BuildRaidPlan(), item)), 2)
local a = assert(G.CreateCustomRaidPack("常规", true))
G.SetRaidPlanQty(assert(candidate(G.BuildRaidPlan(), item)), 10)
local b = assert(G.CreateCustomRaidPack("开荒", true))

local function assertPlan(key, target)
    G.SelectRaidPack(defaultPack, true)
    G.SelectRaidPack(key, true)
    local row = assert(candidate(G.BuildRaidPlan(), item))
    assert(row.members[1].checked and G.RaidPlanQty(row.members[1]) == target)
    local plan = G.BuildUnifiedShoppingList()
    assert(#plan.rows == 1 and plan.rows[1].id == item)
    assert(plan.rows[1].totalQty == target and plan.rows[1].needQty == target - 2)
    return plan
end

assert(#assertPlan(a, 2).buyable == 0)
local buy = assertPlan(b, 10)
local captured = {}
Auctionator = {API={v1={
    ConvertToSearchString=function(_, term) captured[#captured+1] = term; return term.searchString end,
    CreateShoppingList=function() end,
}}}
assert(G.SavePrepAuctionatorList(buy))
assert(#captured == 1 and captured[1].quantity == 8 and captured[1].searchString == G.RAID_CONSUMABLES[item].name)
assert(#assertPlan(a, 2).buyable == 0)
print("PASS: Natural Flasks stay optional, bypass the P2+ filter, retain their zone hint, and preserve saved quantities and export")
