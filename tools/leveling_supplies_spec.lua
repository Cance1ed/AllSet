-- Run from the addon root with Lua 5.1.
local G = { UI = {} }
local level, class, spec = 27, "MAGE", "MAGE:fire"
local function noop() end
function CreateFrame() return { RegisterEvent = noop, SetScript = noop } end
function UnitClass() return class, class end
function UnitLevel() return level end
function GetInventoryItemLink() end
function GetInventoryItemID() end
function time() return 123 end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
C_Item = { GetItemInfo = noop, GetItemInfoInstant = noop, RequestLoadItemDataByID = noop }
SlashCmdList = {}
for _, file in ipairs({"Modules", "Gear", "Data_Prep", "Prep", "SupplyPlan", "Scan", "Window"}) do
    assert(loadfile(file .. ".lua"))("AllSet", G)
end
for file in io.lines("AllSet_Supplies/AllSet_Supplies.toc") do
    local path = file:match("^(%S+%.lua)%s*$")
    if path then assert(loadfile("AllSet_Supplies/" .. path))("AllSet_Supplies", {}) end
end
local prices = {}
G.GetSupplyMarketPrice = function(id) return prices[id], prices[id] and 2 end
G.DetectBestGearSpecKey = function() return spec end
AllSetDB = { autoProfile = true, followLevel = true, supplySubMode = "level" }
G.EnsureDefaults()
local function rank(key, lv)
    level, spec, class = lv, key, G.GEAR_SPEC_BY_KEY[key].class
    AllSetDB.profileKey = G.DetectBestProfileKey()
    G.RankLevelingSupplies()
    local byID = {}
    for _, e in ipairs(G.GetFilteredSupplies(0, "")) do
        assert(e.reqLevel <= G.GetTargetLevel(), e.item.name)
        byID[e.item.id] = e
    end
    return byID
end

do
    G.equipped = {[15]={classID=2,subClassID=8,twoHand=true,ilvl=60}}
    local arms = rank("WARRIOR:arms", 35)
    assert(arms[12404] and not G.supplyChosen[4], "one two-handed weapon cannot take both a stone and an oil")
    assert(#G.GetFilteredSupplies(0, "暗影之油") == 1 and #G.GetFilteredSupplies(0, "冰霜之油") == 1)
    assert(#G.GetFilteredSupplies(0, "暗影之油", nil, true) == 0)
    local function choose(cat, id)
        for _, entry in ipairs(G.GetFilteredSupplies(cat, "")) do
            if entry.item.id == id then
                G.CheckLevelingSupply(entry, true, true)
                return
            end
        end
        error("missing candidate " .. id)
    end
    G.CheckLevelingSupply(arms[12404], true)
    choose(4, 3824)
    assert(G.supplyChosen[4].item.id == 3824 and not G.supplyChosen[3], "manual oil must displace the stone")
    assert(AllSetDB.cart["supply:24"].id == 3824 and not AllSetDB.cart["supply:23"])
    choose(3, 12404)
    assert(not G.supplyChosen[4] and not AllSetDB.cart["supply:24"])
    AllSetDB.levelSupplyPicks, AllSetDB.cart = nil, {}
    G.equipped = {[15]={classID=2,subClassID=7},[16]={classID=2,subClassID=4}}
    rank("ROGUE:combat", 40)
    choose(4, 3829)
    assert(G.supplyChosen[4].item.id == 3829 and G.supplyChosen[3].item.id == 12643, "oil leaves the off-hand free")
    AllSetDB.levelSupplyPicks, AllSetDB.cart = nil, {}
    G.equipped = {}
end
do
    G.equipped = {[15]={classID=2,subClassID=5,twoHand=true,stats={STRENGTH=28}}}
    prices[12643], prices[3824], prices[3829] = 500, 1, 1
    for _, key in ipairs({"PALADIN:retribution","ROGUE:combat","SHAMAN:enhancement","WARRIOR:arms","HUNTER:survival"}) do
        AllSetDB.raidPlanStrategy = nil
        assert(rank(key,49)[12643] and not G.supplyChosen[4])
        assert(rank(key,50)[18262] and not G.supplyChosen[4], key .. " should prefer elemental on a mace from Lv50")
        AllSetDB.raidPlanStrategy = "price"
        assert(rank(key,60)[12643] and not G.supplyChosen[4], key .. " should prefer weightstone on a budget")
    end
    AllSetDB.raidPlanStrategy = nil
    for _, key in ipairs({"WARRIOR:protection","DRUID:feralcat","DRUID:feralbear"}) do
        assert(rank(key,60)[12643] and not G.supplyChosen[4], key)
    end
    for _, key in ipairs({"HUNTER:marksmanship","HUNTER:beastmastery"}) do
        assert(rank(key,60)[20747] and not G.supplyChosen[3], key)
    end
    assert(rank("PALADIN:protection",60)[20750] and not G.supplyChosen[3])
    G.equipped[15].stats = {SPELL_POWER=48}
    assert(rank("PALADIN:retribution",60)[20750] and not G.supplyChosen[3])
    G.equipped, prices = {}, {}
end
local rec = rank("MAGE:fire", 27)
assert(rec[1710] and rec[3827], "Lv27 needs Greater Healing and Mana Potion even without cached item data")
assert(rec[1710].catIndex ~= rec[3827].catIndex)
assert(G.supplyChosen[1] and G.supplyChosen[2] and G.supplyChosen[4], "keep food, kits and oil")

assert(rec[250342] and rec[6373] and rec[250340], "fire stacks with general damage and mana regen")
assert(not rec[250331] and not rec[8949], "no healing or agility for a fire mage")
rec = rank("MAGE:frost", 28)
assert(rec[17708] and not rec[6373] and rec[250342], "same profile, different school")
rec = rank("PRIEST:holy", 27)
assert(rec[250331] and rec[250340] and not rec[250342], "healing, not damage")
rec = rank("ROGUE:combat", 27)
assert(rec[8949] and rec[3391] and rec[1710] and #G.GetFilteredSupplies(7, "") == 0)
assert(not rec[250340] and not rec[250353] and not rec[250345])
rec = rank("WARRIOR:protection", 60)
assert(rec[250329] and not rec[250335] and not rec[13445], "health + armor occupies both")
assert(rec[250351] and rec[9187] and not rec[13452], "only one crit bonus")
rec = rank("DRUID:feralbear", 60)
assert(rec[13452] and rec[9206] and rec[250329] and rec[13444], "bear uses agility and can use mana")

local function contains(list, id)
    for _, e in ipairs(list) do if e.item.id == id then return e end end
end
rec = rank("MAGE:fire", 27)
assert(rec[250934] and not rec[250940] and not rec[250946], "spell burst, not attack or healing")
assert(contains(G.GetFilteredSupplies(6, ""), 247241) and not rec[247241], "risky healing is manual")
assert(contains(G.GetFilteredSupplies(7, ""), 2456) and not rec[2456], "mixed potions in alternatives")
assert(contains(G.GetFilteredSupplies(12, ""), 2459) and not rec[2459], "utility is optional")
rec = rank("WARRIOR:fury", 25)
assert(rec[250940] and rec[5633] and not rec[3827] and not rec[250934])
rec = rank("PRIEST:holy", 35)
assert(rec[250947] and not rec[5633] and rec[3928] and rec[6149], "right tier, healer burst")

rec = rank("ROGUE:combat", 60)
local swaps = G.GetFilteredSupplies(8, "", 13452)
assert(contains(swaps, 9187) and contains(swaps, 250351) and not contains(swaps, 9206),
    "Mongoose swaps match agility or shared crit, not unrelated effects")
local hint = G.GetLevelingSwapHint(contains(swaps, 250351))
assert(hint:find("猫鼬药剂", 1, true) and hint:find("强效力量药剂", 1, true))
assert(not G.GetLevelingSwapHint(rec[13452]))
G.SetPlanSlotQty(20 + rec[13452].catIndex, rec[13452].item, 3)
G.CheckLevelingSupply(rec[13452], true)
G.CheckLevelingSupply(rec[9206], true)
G.CheckLevelingSupply(rec[13446], true)
assert(G.FindCartItem(rec[13452].item, 20 + rec[13452].catIndex).qty == 3)
G.CheckLevelingSupply(contains(swaps, 250351), true, true)
rec = rank("ROGUE:combat", 60)
assert(rec[250351] and rec[9187] and not rec[13452] and not rec[9206], "manual crit replaces conflicts only")
local ids = {}
for _, m in pairs(AllSetDB.cart) do ids[m.id] = true end
assert(ids[250351] and ids[13446] and not ids[13452] and not ids[9206])
rec = rank("ROGUE:subtlety", 60)
assert(rec[13452] and not rec[250351], "manual overrides are spec-specific")
rec = rank("ROGUE:combat", 60)
G.CheckLevelingSupply(rec[250351], false, true)
assert(rank("ROGUE:combat", 60)[13452], "unpick in detail to restore automatic ranking")

-- Preview, unavailable prices, quantity and shopping list are shared with the other supplies.
AllSetDB.cart, AllSetDB.levelAlchemyPicks = {}, nil
AllSetDB.followLevel, AllSetDB.previewLevel = false, 27
rec = rank("MAGE:fire", 60)
assert(rec[1710] and rec[3827] and rec[6373] and not rec[13446])
assert(not contains(G.GetFilteredSupplies(7, ""), 6149))
prices[1710], prices[929], AllSetDB.maxItemGold = 20000, 600, 1
rec = rank("MAGE:fire", 60)
assert(rec[929] and not rec[1710] and rec[929].price == 600)
assert(not contains(G.GetFilteredSupplies(0, "强效治疗药水"), 1710))
G.SetPlanSlotQty(26, rec[929].item, 7)
G.CheckLevelingSupply(rec[929], true)
G.CheckLevelingSupply(rec[3827], true)
G.CheckLevelingSupply(rec[250342], true)
G.CheckLevelingSupply(rec[6373], true)
G.GetPrepEffectiveOwned = function(id)
    local count = id == 929 and 2 or 0
    return count, count, 0
end
local shopping = {}
for _, row in ipairs(G.BuildUnifiedShoppingList().rows) do shopping[row.id] = row end
assert(shopping[929].totalQty == 7 and shopping[929].needQty == 5 and shopping[929].subtotal == 3000)
assert(shopping[3827] and shopping[250342] and shopping[6373])
assert(contains(G.GetFilteredSupplies(0, "透明"), 247241))
assert(#G.GetFilteredSupplies(0, "透明", nil, true) == 0, "bulk selection skips unchosen search hits")
AllSetDB.followLevel, AllSetDB.maxItemGold = true, 0
assert(rank("MAGE:fire", 60)[13446])

local function tier(lv, items)
    for i = #items, 1, -1 do
        if items[i][1] <= lv then return items[i][2] end
    end
end
local hp = {{1,118},{3,858},{12,929},{21,1710},{35,3928},{45,13446}}
local mp = {{5,2455},{14,3385},{22,3827},{31,6149},{41,13443},{49,13444}}
local T=assert(G.Town)
AllSetDB.cart={}
local checked, seen = 0, {}
for _, sp in ipairs(G.GEAR_SPECS) do
    local mana = sp.class ~= "WARRIOR" and sp.class ~= "ROGUE"
    for lv = 1, 60 do
        local items = rank(sp.key, lv)
        local reason = sp.key .. " Lv " .. lv
        assert(not items[3824] and not items[3829], reason .. " triggered oil must be manual")
        assert(not (G.supplyChosen[3] and G.supplyChosen[4]), reason .. " only one weapon in the preview")
        local expectedMana = mana and tier(lv, mp)
        if lv==1 or lv==15 or lv==27 or lv==38 or lv==44 or lv==59 then
            assert(#T.Snapshot()==0,reason.." recommendations do not select anything")
            local hpEntry=items[tier(lv,hp)]
            G.CheckLevelingSupply(hpEntry,true)
            if expectedMana then G.CheckLevelingSupply(items[expectedMana],true) end
            local stock=T.Snapshot()
            assert(stock.byID[tier(lv,hp)] and (not expectedMana or stock.byID[expectedMana]),reason.." restock")
            AllSetDB.cart={}
            assert(not stock.byID[3824] and not stock.byID[3829] and not stock.byID[12217])
            for _,r in ipairs(stock) do assert(not r.pending,reason.." cold cache "..r.id) end
        end
        assert(items[tier(lv, hp)], reason)
        if expectedMana then
            assert(items[expectedMana], reason)
        else
            assert(not G.supplyChosen[7] and #G.supplyLists[7] == 0, reason)
        end
        local effects = {}
        for _, e in pairs(items) do
            if e.pickKey then
                local d = e.def
                assert(not effects[d.slot] and not effects[d.secondary], reason .. " overlap " .. d.name)
                effects[d.slot] = true
                if d.secondary then effects[d.secondary] = true end
            end
        end
        for i = 6, 12 do
            for _, e in ipairs(G.supplyLists[i]) do
                assert(e.reqLevel <= lv and e.purpose == i and G.supplyByID[e.item.id] == e.def, reason)
                seen[e.item.id] = true
            end
        end
        checked = checked + 1
    end
end
local count = 0
for id, def in pairs(G.supplyByID) do
    if def.slot then
        assert(seen[id], "unreachable " .. def.name)
        count = count + 1
    end
end
assert(checked >= 1680 and count >= 147)
print("All specs and levels", checked, "items", count)

local frost = rank("MAGE:frost", 40)
assert(frost[17708] and not frost[6373])
assert(contains(G.GetFilteredSupplies(9, "", 17708), 6373), "mage can switch school manually")
assert(not contains(G.GetFilteredSupplies(9, "", 17708), 9264), "no shadow elixir offered to mage")
local seenPrice = false
G.GetSupplyMarketPrice = function(id) if id == 1710 then seenPrice = true end end
AllSetDB.supplySubMode = "raid"
G.RankSupplies()
assert(not seenPrice, "raid mode must skip leveling potion scans")
