-- Run from the addon root with Lua 5.1. No game files or saved variables are written.
local G = {}
local function loadAddon(name) assert(loadfile(name .. ".lua"))("AllSet", G) end
local noop = function() end
local scanEvent
function CreateFrame()
    return {RegisterEvent = noop, SetScript = function(_, script, fn)
        if script == "OnEvent" then scanEvent = fn end
    end}
end
SlashCmdList = {}
function InCombatLockdown() return false end
function UnitClass() return "潜行者", "ROGUE" end
function UnitLevel() return 60 end
function time() return 123 end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function GetInventoryItemLink() end
function GetInventoryItemID() end
C_Item = {}
G.UI = {}
for _, file in ipairs({"Modules", "Gear", "Data_Prep", "Prep", "SupplyPlan", "Scan", "Window"}) do loadAddon(file) end
for _, suffix in ipairs({"Gear", "Supplies", "Enchants"}) do
    local name = "AllSet_" .. suffix
    local private = {}
    for line in io.lines(name .. "/" .. name .. ".toc") do
        if line:match("%.lua$") then assert(loadfile(name .. "/" .. line))(name, private) end
    end
end

do
    local oldSpell, oldLocale, oldItem, oldSearch = C_Spell, GetLocale, C_Item, G.RunAuctionatorSearch
    GetLocale = function() return "zhCN" end
    local spellName
    C_Spell = {GetSpellInfo = function() return {name=spellName} end}
    for id, suffix in pairs({[1248636]="强效治疗能量", [1248607]="强效法术能量", [1248668]="力量"}) do
        local ench = G.ENCHANT_DB[id]
        for _, name in ipairs({"", "Enchant 2H Weapon - Strength", "Enchant 2H Weapon – Strength"}) do
            spellName = name
            assert(G.GetEnchantDisplayName(ench) == "附魔双手武器 - " .. suffix)
        end
        spellName = "客户端中文名称"
        assert(G.GetEnchantDisplayName(ench) == spellName)
    end
    C_Item = {GetItemInfo = function() return "Sniper Scope", nil, 1, 1, 0, nil, nil, nil, nil, 1 end}
    local scope = {kind="item",itemID=10548}
    assert(G.GetEnchantDisplayName(scope) == "狙击瞄准镜")
    G.RunAuctionatorSearch = function(map)
        assert(map["狙击瞄准镜"].baseName == "Sniper Scope" and map["狙击瞄准镜"].id == 10548)
    end
    G.SearchSingleEnchant(scope, 1)
    GetLocale = function() return "enUS" end
    C_Item.GetItemInfo = function() return "Large Brilliant Shard", nil, 1, 1, 0, nil, nil, nil, nil, 1 end
    assert(G.GetPrepItemMeta(14344).name == "Large Brilliant Shard")
    for _, catalog in ipairs({G.ENCHANT_DB, G.RAID_CONSUMABLES, G.PREP_ITEM_NAMES}) do
        for id, entry in pairs(catalog) do
            local name = type(entry) == "table" and entry.name or entry
            assert(name:find("[\228-\233][\128-\191][\128-\191]"), "Missing Chinese name for " .. id)
        end
    end
    C_Spell, GetLocale, C_Item, G.RunAuctionatorSearch = oldSpell, oldLocale, oldItem, oldSearch
    print("PASS: verified Chinese names survive cold caches and English API results; localized names take priority")
end

do
    -- Forever 1.60.1.71346 and the Dec 12 CN alchemy hotfix. Only stat elixirs changed.
    local items = G.RAID_CONSUMABLES
    for _, id in ipairs({13452,250351,250350,250328,9264,250343,21546,6373,17708,250333,
        250341,250336,250337,250348,250338,250329,250335,9155,250342,247754,250354,
        250353,250347,250334,250340,250339,247755}) do
        assert(items[id].desc:find("持续1小时",1,true) and items[id].defaultQty == 5, id)
    end
    for _, id in ipairs({12820,246948}) do
        assert(items[id].desc:find("持续30分钟",1,true) and G.RaidUsageHint(items[id]):find("30分钟",1,true))
    end
    assert(G.RAID_CHOICE_GROUPS.ap_firewater.summary:find("30分钟",1,true))
    assert(G.RaidUsageHint(items[12460]):find("10分钟",1,true))
    assert(items[12451].desc:find("30分钟",1,true) and items[250943].desc:find("30秒",1,true))
    assert(items[5206].desc:find("10分钟",1,true) and items[13454].desc:find("1小时",1,true))
    local arcanum = G.ENCHANT_DB[15389]
    assert(arcanum.itemID == 11642 and arcanum.effect == 1503 and arcanum.stats == "+150生命")
    assert(arcanum.slots.head and arcanum.slots.legs and arcanum.questFee == 300000)
    assert(items[11952].desc == "恢复492–570点生命和394–456点法力")
    assert(items[15723].desc == "恢复1313–2188点生命和1050–1750点法力")
    assert(items[19301].desc:find("5302点生命值和4240点法力值",1,true))
    assert(items[13724].desc:find("2585点生命值和4240点法力值",1,true))
    print("PASS: Forever raid durations, recovery values, unchanged mana and arcanum identity")
end

do
    -- WoW Forever lists total healing; the simulator splits spell power and bonus healing.
    local expected = {
        [1248636] = "+34法伤 +100治疗", [22750] = "+19法伤 +55治疗",
        [25079] = "+12法伤 +35治疗", [23802] = "+8法伤 +24治疗",
        [1249058] = "+4法伤 +11治疗", [1248607] = "+55法术强度",
        [24420] = "+33治疗", [1213622] = "+20神圣伤",
    }
    for id, stats in pairs(expected) do assert(G.ENCHANT_DB[id].stats == stats, id) end

    local function assertReagent(spell, id, count, bound)
        for _, rg in ipairs(G.ENCHANT_DB[spell].reagents) do
            if rg.id == id then
                assert(rg.count == count and (rg.bop or false) == bound, spell)
                return
            end
        end
        error(("Missing reagent %d for %d"):format(id, spell))
    end
    assertReagent(15340, 8424, 1, true)
    assertReagent(15391, 11734, 1, false)
    assertReagent(15391, 11564, 4, true)
    assertReagent(15394, 11736, 1, false)
    for _, id in ipairs({15397,15400,15402,15404,15406}) do
        assertReagent(id, 11563, 4, true)
    end
    -- Cold item cache: use the reward's name even when several rewards share a spell name.
    local prevMeta, prevSpell = G.GetPrepItemMeta, C_Spell
    G.GetPrepItemMeta = function() return {ready=false} end
    C_Spell = {GetSpellInfo=function() return {name="次级奥术融合"} end}
    assert(G.GetEnchantDisplayName(G.ENCHANT_DB[15340]) == "次级冥思秘药")
    G.GetPrepItemMeta, C_Spell = prevMeta, prevSpell
    print("PASS: Forever enchant totals, quest materials and arcanum names")
end

do
    -- WoW Forever hotfix 2026-12-08 (Wowhead "Massive Crafting Cost Nerfs"): full reagent lists after the change.
    local expected = {
        [1249019] = {{11175,4}, {11176,10}, {11178,2}, {249410,4}, {249425,4}},      -- 附魔项链 - 力量
        [1249059] = {{11175,2}, {11176,6}, {11178,2}, {249410,4}, {249430,2}},       -- 附魔项链 - 敏捷
        [1249057] = {{11175,5}, {11176,8}, {11178,2}, {249409,2}, {249430,2}},       -- 附魔项链 - 法术强度
        [1249058] = {{11175,3}, {11176,4}, {11178,2}, {249391,4}, {249424,4}},       -- 附魔项链 - 治疗强度
        [1249060] = {{11175,8}, {11176,2}, {11178,2}, {249409,2}, {249430,2}},       -- 附魔项链 - 偏斜
        [1248640] = {{7076,2}, {16203,8}, {20725,4}},                                -- 附魔手套 - 超强力量
        [1213622] = {{12735,1,true}, {13180,2,true}, {14344,5}, {20725,2}},          -- 附魔手套 - 神圣能量
        [1213626] = {{12753,1,true}, {14344,5}, {20725,2}},                          -- 附魔手套 - 奥术强化
        [1248607] = {{7076,4}, {12808,4}, {16203,6}, {20725,2}, {248819,2}, {248820,2}}, -- Mighty Spell Power
        [1248805] = {{11082,2}, {11083,8}, {11084,6}, {249409,2}, {249410,4}},       -- 附魔武器 - 启示
    }
    for spell, list in pairs(expected) do
        local got = G.ENCHANT_DB[spell].reagents
        assert(#got == #list, "reagent list length changed for " .. spell)
        for i, want in ipairs(list) do
            local rg = got[i]
            assert(rg.id == want[1] and rg.count == want[2] and (rg.bop or false) == (want[3] or false),
                ("hotfix reagent %d/%d: got %d x%d"):format(spell, want[1], rg.id, rg.count))
        end
    end
    -- Cost estimates multiply these counts: 2 Large Radiant Shards + 2 Magenta Dye now, BoP mats excluded.
    local oldPrice = G.GetSupplyMarketPrice
    G.GetSupplyMarketPrice = function(id) return ({[11178]=1000, [249430]=100})[id] end
    assert(G.GetEnchantCost(G.ENCHANT_DB[1249059]) == 2 * 1000 + 2 * 100)
    local holyCost, _, holyBop = G.GetEnchantCost(G.ENCHANT_DB[1213622])
    assert(holyCost == 0 and holyBop)
    G.GetSupplyMarketPrice = oldPrice
    print("PASS: 2026-12-08 hotfix enchant reagent counts and cost estimates")
end

AllSetDB = { onlyUpgrades = false, autoProfile = false, gearSpecKey = "ROGUE:combat" }
G.EnsureDefaults()
assert(AllSetDB.onlyUpgrades)
assert(AllSetDB.showPlayerModels == false and AllSetDB.wardrobeBeta == false)
do
    local account, character = AllSetGlobalDB, AllSetDB
    local gear = {id=123, name="Sword of Power", key="123:Power", link="item:123:1", qty=2,
        price=400, second=500, stats={STR=5}, twoHand=false, classes={WARRIOR=true}, extra="kept"}
    local variant = {id=123, name="Sword of Agility", key="123:Agility", link="item:123:2", stats={AGI=5}}
    AllSetGlobalDB = {items={}, uiTheme="glass", browseScannedAt=30, browsePrices={[123]={price=200}}}
    AllSetDB = {cart={chosen=true}, _catalogFallback={scanned=20, items={a=gear, b=variant},
        consumables={[456]={price=40}}, consumablesScannedAt=20, browsePrices={}, browseScannedAt=10}}
    G.RestoreAuctionCatalog()
    local items, saved = AllSetGlobalDB.items, {}
    assert(AllSetDB.cart.chosen and not AllSetDB._catalogFallback and AllSetGlobalDB.uiTheme=="glass")
    assert(AllSetGlobalDB.consumables[456].price==40 and AllSetGlobalDB.browsePrices[123].price==200)
    for field, value in pairs(gear) do assert(items.a[field]==value, field) end
    for field, value in pairs(variant) do assert(items.b[field]==value, field) end
    items.a.price, items.a.qty, items.a.second = 300, 1, nil
    for k, v in pairs(items.a) do saved[k]=v end -- SavedVariables serializes raw fields only.
    assert(saved[1]==123 and not rawget(saved,"price"))
    items.a = saved
    AllSetDB._catalogFallback = {scanned=10, items={old=variant}, consumablesScannedAt=40, consumables={newer=true}}
    G.RestoreAuctionCatalog()
    assert(items.a==saved and saved.id==123 and saved.price==300 and saved.qty==1 and saved.second==nil)
    assert(saved.extra=="kept" and saved.classes.WARRIOR and saved.twoHand==false and saved.stats.STR==5)
    assert(not items.old and not AllSetDB._catalogFallback and AllSetGlobalDB.consumables.newer)
    AllSetGlobalDB, AllSetDB = account, character
    print("PASS: compact auction variants, newest snapshots, cart preservation and SavedVariables round trip")
end
do
    local rank, supplies, prep, init = G.Rank, G.RankSupplies, G.RefreshPrepData, G.InitUI
    local gearRuns, supplyRuns = 0, 0
    G.Rank = function() gearRuns=gearRuns+1 end
    G.RankSupplies = function() supplyRuns=supplyRuns+1 end
    G.RefreshPrepData, G.InitUI = noop, noop
    scanEvent(nil,"PLAYER_LOGIN")
    assert(gearRuns==0 and supplyRuns==0)
    assert(G.FlushPendingPrep(true) and not G.FlushPendingPrep(true))
    assert(gearRuns==0 and supplyRuns==1)
    assert(G.FlushPendingPrep() and not G.FlushPendingPrep() and gearRuns==1)
    G.Rank, G.RankSupplies, G.RefreshPrepData, G.InitUI = rank, supplies, prep, init
    print("PASS: login defers ranking; tooltip leaves gear pending for first open")
end
do
    local oldRank, oldPrep, oldUI = G.RankSupplies, G.RefreshPrepData, G.RefreshUI
    local ranks, preps, draws, timers = 0, 0, 0, {}
    G.RankSupplies = function() ranks = ranks + 1 end
    G.RefreshPrepData = function() preps = preps + 1 end
    G.RefreshUI = function() draws = draws + 1 end
    local visible, combat = false, true
    AllSetWindow = {IsShown = function() return visible end}
    InCombatLockdown = function() return combat end
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    for i = 1, 100 do scanEvent(nil, "BAG_UPDATE_DELAYED") end
    assert(ranks == 0 and preps == 0 and draws == 0 and #timers == 0)
    visible, combat = true, false
    assert(G.FlushPendingPrep() and not G.FlushPendingPrep())
    assert(ranks == 1 and preps == 1)
    combat = true
    for i = 1, 100 do scanEvent(nil, "BAG_UPDATE_DELAYED") end
    assert(#timers == 0)
    combat = false
    scanEvent(nil, "PLAYER_REGEN_ENABLED")
    for i = 1, 100 do scanEvent(nil, "BAG_UPDATE_DELAYED") end
    assert(#timers == 1)
    timers[1]()
    assert(ranks == 2 and preps == 2 and draws == 1)
    local oldGearRank, gearRanks = G.Rank, 0
    G.Rank = function() gearRanks = gearRanks + 1 end
    scanEvent(nil, "PLAYER_EQUIPMENT_CHANGED", 16, true)
    scanEvent(nil, "PLAYER_EQUIPMENT_CHANGED", 17, false)
    scanEvent(nil, "BAG_UPDATE_DELAYED")
    assert(#timers == 2)
    timers[2]()
    assert(gearRanks == 1 and preps == 3 and draws == 2)
    G.Rank = oldGearRank
    print("PASS: changing equipped hands refreshes gear ranking, preparation data and visible UI once")
    G.RankSupplies, G.RefreshPrepData, G.RefreshUI = oldRank, oldPrep, oldUI
    AllSetWindow, C_Timer = nil, nil
    print("PASS: hidden and combat bag events defer work; demand and combat exit each rebuild once")
end
AllSetDB.onlyUpgrades = false
G.EnsureDefaults()
assert(not AllSetDB.onlyUpgrades, "subsequent login must preserve the switch")
AllSetDB.onlyUpgrades = true
local db = G.EnsurePrepDB()
db.prepSpecAuto = false
local prices = {}
local marketPrice = G.GetSupplyMarketPrice
G.GetSupplyMarketPrice = function(id) return prices[id] or 1000, 3 end
G.GetPrepItemMeta = function(id)
    local def = G.RAID_CONSUMABLES[id]
    return {name = def and def.name or ("item" .. id), desc = def and def.desc or "", icon = 1}
end
G.GetPrepEffectiveOwned = function(id)
    local owned = id == 250943 and 3 or 0
    return owned, owned, 0
end
G.IsPlayerEngineer = function() return false end
do
    local oldID, oldInfo = GetInventoryItemID, C_Item.GetItemInfoInstant
    local gear = {[16]=1,[17]=2}
    GetInventoryItemID = function(_,slot) return gear[slot] end
    C_Item.GetItemInfoInstant = function(id)
        if id==1 then return id,nil,nil,"INVTYPE_WEAPON",nil,2,7 end
        if id==2 then return id,nil,nil,"INVTYPE_WEAPON",nil,2,4 end
        if id==3 then return id,nil,nil,"INVTYPE_SHIELD",nil,4,6 end
        if id==4 then return id,nil,nil,"INVTYPE_2HWEAPON",nil,2,10 end
    end
    local main, off = G.RaidWeaponHands()
    assert(main=="sharp" and off=="blunt")
    gear[17]=3
    main,off=G.RaidWeaponHands()
    assert(main=="sharp" and not off)
    gear[16],gear[17]=4,nil
    main,off=G.RaidWeaponHands()
    assert(main=="blunt" and not off)
    GetInventoryItemID, C_Item.GetItemInfoInstant = oldID, oldInfo
end
local equippedMain, equippedOff = "sharp", nil
G.RaidWeaponHands = function() return equippedMain, equippedOff end

local function plan(spec, scene)
    db.prepSpecKey, db.raidScene = spec, scene
    G.RefreshRaidSupplies()
    return G.BuildRaidPlan()
end
local function included(p)
    local ids = {}
    for _, row in ipairs(p.overview) do
        for _, e in ipairs(row.members) do
            assert(not ids[e.id], "duplicate in overview")
            ids[e.id] = true
        end
    end
    return ids
end
for _, spec in ipairs(G.PREP_SPECS) do
    for _, scene in ipairs({"raid", "dungeon"}) do
        local p = plan(spec.key, scene)
        local ids = included(p)
        assert(not ids[3824] and not ids[3829], spec.key .. "/" .. scene .. " proc oils are manual only")
        if spec.key == "PALADIN:protection" or spec.key == "PALADIN:retribution" then
            assert(ids[20750], "paladin spell setup uses Wizard Oil")
        end
        local preset = G.SPEC_CONSUMABLES[spec.key]
        for _, id in ipairs(scene == "raid" and preset.core or preset.dungeon) do
            assert(ids[id], spec.key .. "/" .. scene .. " missing core item " .. id)
        end
        local seenCandidates = {}
        for _, row in ipairs(p.candidates) do
            local members = {}
            for _, e in ipairs(row.members) do
                members[#members + 1] = e.id
                assert(not e.def.class or e.def.class == spec.class)
                assert(not e.def.eng and (e.def.phase or 1) == 1)
            end
            table.sort(members)
            local key = row.purpose .. "/" .. table.concat(members, ",")
            assert(not seenCandidates[key], spec.key .. "/" .. scene .. " duplicate candidate " .. key)
            seenCandidates[key] = true
        end
    end
end
assert(not next(db.prepRaidChecked), "opening the list must be read-only")
do
    local spec = "WARRIOR:arms"
    db.raidPlanStrategy = "price"
    plan(spec,"raid")
    local picks = db.raidPlanPicks[spec .. "/raid/price"]
    prices[12820], prices[246948] = 100, 200
    local p = plan(spec, "raid")
    assert(#p.bySlot.firewater == 3 and p.bySlot.firewater[1].members[1].id == 12820)
    assert(p.bySlot.firewater[1].current and p.bySlot.firewater[1].automatic)
    assert(p.bySlot.weapon[1].members[1].id == 12404 and p.bySlot.weapon[1].current)
    picks.firewater = "winterfall" -- fixed choice saved before deduplication
    p = plan(spec, "raid")
    assert(p.bySlot.firewater[1].current and not p.bySlot.firewater[1].automatic)
    prices[246948] = 50
    p = plan(spec, "raid")
    assert(p.bySlot.firewater[2].key == "winterfall" and p.bySlot.firewater[2].current)
    picks.firewater = "auto" -- saved automatic choice follows changes in price
    p = plan(spec, "raid")
    assert(p.bySlot.firewater[1].members[1].id == 246948 and p.bySlot.firewater[1].current)
    equippedOff = "blunt"
    local stones = plan(spec, "raid").bySlot.stone
    assert(#stones == 4 and #stones[1].members == 2 and #stones[2].members == 1 and #stones[3].members == 1 and #stones[4].members == 1)
    equippedOff = nil
    prices[12820], prices[246948], picks.firewater, db.raidPlanStrategy = nil, nil, nil, nil
end
local p = plan("WARRIOR:arms", "raid")
local function rowByKey(p, key)
    for _, row in ipairs(p.candidates) do if row.key == key then return row end end
    error("Missing option " .. key)
end
local a,b = rowByKey(p, "mongoose_str"),rowByKey(p, "grizzly_agi")
G.CheckRaidPlanRow(p, a, true, true)
G.RefreshRaidSupplies()
p = G.BuildRaidPlan()
G.CheckRaidPlanRow(p, b, true, true)
assert(db.prepRaidChecked[250351] and db.prepRaidChecked[9187])
assert(not db.prepRaidChecked[13452] and not db.prepRaidChecked[9206])
G.RefreshRaidSupplies()
p = G.BuildRaidPlan()
assert(rowByKey(p, "grizzly_agi").current)
assert(included(p)[12820], "compatible firewater must survive swapping elixirs")
G.StepRaidPlanQty(rowByKey(p, "grizzly_agi"), 1)
assert(db.prepRaidQty[250351] == 6 and db.prepRaidQty[9187] == 6)
G.SetRaidPlanQty(rowByKey(p, "grizzly_agi"), 17)
assert(db.prepRaidQty[250351] == 17 and db.prepRaidQty[9187] == 17)
db.prepRaidChecked = {}
p = plan("ROGUE:combat", "raid")
assert(included(p)[250943] and included(p)[7676])
local burst = rowByKey(p, "250943")
G.CheckRaidPlanRow(p, burst, true)
G.RefreshRaidSupplies()
local cart = G.BuildUnifiedShoppingList()
assert(#cart.buyable == 1 and cart.buyable[1].needQty == 7)
local dungeon = plan("ROGUE:combat", "dungeon")
assert(not included(dungeon)[250943] and included(dungeon)[7676])
assert(db.prepRaidChecked[250943], "browsing another scene must preserve the shopping list")
assert(G.RaidPlanQty(rowByKey(dungeon, "7676").members[1]) == 5)
G.CheckRaidPlanRow(dungeon, rowByKey(dungeon, "7676"), true)
assert(db.prepRaidQty[7676] == 5)
p = plan("ROGUE:combat", "raid")
assert(G.RaidPlanQty(rowByKey(p,"7676").members[1]) == 10 and db.prepRaidQty[7676] == 5)

-- Compare the planner, per-item subtotals and the actual checkout payload after
-- choosing every visible recommendation. Prices are in copper; inventory is mocked.
do
    local oldOwned, oldPrice = G.GetPrepEffectiveOwned, G.GetSupplyMarketPrice
    local owned, unit = {}, {}
    G.GetPrepEffectiveOwned = function(id)
        local n = owned[id] or 0
        return n, n, 0
    end
    G.GetSupplyMarketPrice = function(id) return unit[id] or 1000, 99 end
    local function reset()
        db.raidPlanStrategy = nil
        db.prepRaidChecked, db.prepRaidQty, db.raidPlanPicks, db.raidPlanQty = {}, {}, {}, {}
        db.prepShowOptional, db.prepIncludeP2 = false, false
        equippedMain, equippedOff = "sharp", nil
    end
    local function selectID(p, id)
        for _,row in ipairs(p.candidates) do
            if #row.members == 1 and row.members[1].id == id then
                G.CheckRaidPlanRow(p, row, true, true)
                G.RefreshRaidSupplies()
                return G.BuildRaidPlan()
            end
        end
        error("Missing candidate "..id)
    end
    local function assertCart(want)
        G.RefreshRaidSupplies()
        local result = G.BuildUnifiedShoppingList()
        local expected, count, selfCount = 0, 0, 0
        local seen = {}
        for _, row in ipairs(result.rows) do
            assert(want[row.id], "unexpected item "..row.id)
            assert(not seen[row.id] and row.totalQty == want[row.id], "wrong target "..row.id)
            seen[row.id] = true
            local need = math.max(0, want[row.id] - (owned[row.id] or 0))
            assert(row.needQty == need)
            local bop = G.RAID_CONSUMABLES[row.id].bop
            local subtotal = bop and 0 or need * (unit[row.id] or 1000)
            assert(row.subtotal == subtotal and (not bop or row.bop))
            expected = expected + subtotal
            if bop then selfCount = selfCount+1 elseif need > 0 then count = count+1 end
        end
        for id in pairs(want) do assert(seen[id], "missing from cart "..id) end
        assert(#result.buyable == count and #result.bop == selfCount)
        for _, row in ipairs(result.buyable) do assert(not G.RAID_CONSUMABLES[row.id].bop and row.needQty > 0) end
        assert(result.totalCost == expected and G.prepRaidStats.estCost == expected)
        assert(G.prepRaidStats.needItems == count)
        return result
    end
    -- Verify that the independent reminders consume the resolved pack,
    -- including both raid and dungeon variants, without adding purchases.
    do
        local B,oldClass,oldCount={},UnitClass,C_Item.GetItemCount
        assert(loadfile("AllSet_Buffs/Catalog.lua"))("AllSet_Buffs",B)
        assert(loadfile("AllSet_Buffs/Tracker.lua"))("AllSet_Buffs",B)
        local oldDetect=G.DetectPrepSpecKey
        local actual="PALADIN:holy"
        G.DetectPrepSpecKey=function() return actual end
        UnitClass=function() return "圣骑士","PALADIN" end
        C_Item.GetItemCount=function(id) return id==249870 and 20 or 0 end
        reset()
        local preview=plan("PALADIN:protection","raid")
        local pack=G.prepActivePack
        assert(pack.itemSet[250068] and not pack.itemSet[249870])
        local byKey={}
        for _,r in ipairs(B.Plan()) do byKey[r.key]=r end
        assert(byKey.food.item==249870 and byKey.food.count==20,"holy reminder must use carried Sage Tea during tank preview")
        assert(byKey.heal and byKey.mp5 and byKey.int and not byKey.agi and not byKey.ap and not byKey.arthas)
        assert(loadfile("AllSet_Buffs/Display.lua"))("AllSet_Buffs",B)
        local attrs={}
        B.Bind({SetAttribute=function(_,k,v) attrs[k]=v end},byKey.food)
        assert(attrs.type1=="item" and attrs.item1=="item:249870","actual click must use the healer food")
        assert(B.raidPack.key=="PALADIN:holy/raid" and B.Profile()==db.buffManager.profiles["PALADIN:holy/raid"])
        assert(db.prepSpecKey=="PALADIN:protection" and G.prepActivePack==pack and G.BuildRaidPlan()==preview)
        assert(not next(db.prepRaidChecked) and not db.prepSpecAuto)
        do
            -- Switch the live talent tree twice without changing the preview.
            local oldCT,oldT=C_ClassTalents,C_Traits
            G.DetectPrepSpecKey=oldDetect
            local active=1
            C_ClassTalents={GetActiveConfigID=function()return 17 end}
            C_Traits={
                GetConfigInfo=function()return {treeIDs={4}} end,
                GetTreeNodes=function()return {1,2,3} end,
                GetNodeInfo=function(_,id)return {posX=id*100,ranksPurchased=active==id and 31 or 0} end,
            }
            local function liveFood(tab)
                active=tab
                G.InvalidateSpecCache()
                for _,candidate in ipairs(B.Plan()) do
                    if candidate.key=="food" then return candidate.item end
                end
            end
            assert(liveFood(1)==249870)
            assert(liveFood(2)==250068)
            assert(liveFood(1)==249870 and G.prepActivePack==pack and G.BuildRaidPlan()==preview)
            C_ClassTalents,C_Traits=oldCT,oldT
            G.InvalidateSpecCache()
            G.DetectPrepSpecKey=function() return actual end
        end
        C_Item.GetItemCount=function() return 3 end
        for _,sp in ipairs(G.PREP_SPECS) do
            actual=sp.key
            UnitClass=function() return sp.class,sp.class end
            for _,scene in ipairs({"raid","dungeon"}) do
                reset()
                if sp.class=="ROGUE" then equippedOff="sharp" end
                local p=plan(sp.key,scene)
                local actions,catalog=B.Plan()
                local items,shortcuts={},{}
                for _,r in ipairs(catalog) do
                    if r.group.quick then
                        assert(not r.enabled,sp.key.." pinned an instant item without a manual selection")
                        shortcuts[r.item]=true
                    end
                end
                for _,r in ipairs(actions) do
                    if r.item then
                        assert(G.prepActivePack.itemSet[r.item],sp.key.." injected supply "..r.item)
                        items[r.item]=true
                    end
                end
                for id in pairs(G.prepActivePack.itemSet) do
                    if B.items[id] and B.items[id].quick then
                        assert(shortcuts[id] and not items[id],sp.key.." missing optional combat shortcut "..id)
                    elseif id~=274387 and id~=274388 then
                        assert(items[id],sp.key.." missing reminder "..id)
                    end
                end
                assert(not next(db.prepRaidChecked) and p.packKey==G.prepActivePack.key)
                local other=sp.class=="MAGE" and "ROGUE:combat" or "MAGE:frost"
                local preview=plan(other,scene)
                local saved=G.prepActivePack
                local observed={}
                for _,r in ipairs(B.Plan()) do
                    if r.item then observed[r.item]=true;assert(items[r.item],sp.key.." took preview "..r.item) end
                end
                for id in pairs(items) do assert(observed[id],sp.key.." lost reminder "..id) end
                assert(db.prepSpecKey==other and G.prepActivePack==saved and G.BuildRaidPlan()==preview)
            end
        end
        UnitClass,C_Item.GetItemCount,G.DetectPrepSpecKey=oldClass,oldCount,oldDetect
    end
    for _, strategy in ipairs({"recommended","price"}) do
        for _, sp in ipairs(G.PREP_SPECS) do
            for _, scene in ipairs({"dungeon","raid"}) do
                for _, optional in ipairs({false,true}) do
                    for _, includeLater in ipairs({false,true}) do
                        reset()
                        db.raidPlanStrategy = strategy
                        db.prepShowOptional, db.prepIncludeP2 = optional, includeLater
                        local overview = plan(sp.key, scene)
                        local want, drinkCount = {}, 0
                        assert(not next(db.prepRaidChecked))
                        for _, row in ipairs(overview.overview) do
                            if row.slot == "drink" then drinkCount = drinkCount + 1 end
                            for _, e in ipairs(row.members) do
                                assert(e.id ~= 12217, sp.key .. "/" .. scene .. " should not recommend Dragonbreath Chili")
                                assert(e.id ~= 3824 and e.id ~= 3829, sp.key .. "/" .. scene .. " proc oil leaked into plan")
                                assert(not want[e.id])
                                want[e.id] = G.RaidPlanQty(e)
                                owned[e.id] = e.id % 4
                                unit[e.id] = 50 + e.id % 55
                            end
                            G.CheckRaidPlanRow(overview, row, true)
                        end
                        assert(drinkCount == 1, sp.key .. "/" .. scene .. " alcohol slot")
                        if sp.key == "PALADIN:holy" then
                            assert(want[21151] == (scene == "raid" and 10 or 5) and want[249870])
                        elseif sp.key == "PRIEST:holy" then
                            assert(want[18284] and not want[21151])
                        end
                        assertCart(want)
                    end
                end
            end
        end
    end
    -- Reference fixtures are independent of the generated presets.
    do
        local previousClass, gear = UnitClass, G.equipped
        UnitClass = function() return "圣骑士", "PALADIN" end
        reset()
        G.equipped = { [15]={stats={STRENGTH=32,ATTACK_POWER=30}} }
        local ret = included(plan("PALADIN:retribution", "raid"))
        assert(ret[18262] and not ret[20750], "physical retribution uses a stone")
        db.raidPlanStrategy = "price"
        assert(included(plan("PALADIN:retribution", "dungeon"))[12404])
        G.ApplyRaidPreset("dungeon")
        assert(db.prepRaidChecked[12404] and not db.prepRaidChecked[20750])
        G.equipped = { [15]={stats={SPELL_POWER=26, SPELL_DAMAGE_DONE=26}}, [1]={stats={HOLY_DAMAGE_DONE=20}} }
        assert(included(plan("PALADIN:retribution", "raid"))[20750])
        G.equipped = { [15]={stats={STRENGTH=48}} }
        assert(included(plan("PALADIN:protection", "raid"))[20750])
        UnitClass, G.equipped = previousClass, gear
        reset()
    end
    for _, scene in ipairs({"dungeon", "raid"}) do
        for _, key in ipairs({"WARRIOR:arms","WARRIOR:fury","ROGUE:subtlety","ROGUE:assassination","ROGUE:combat","HUNTER:survival","SHAMAN:enhancement"}) do
            reset()
            equippedMain = "blunt"
            local high = included(plan(key, scene))
            assert(high[18262] and not high[12643], key .. " should recommend elemental stones without P2")
            db.raidPlanStrategy = "price"
            local low = included(plan(key, scene))
            assert(low[12643] and not low[18262], key .. " should use the matching dense stone")
            equippedMain, equippedOff = "sharp", "blunt"
            local pair = included(plan(key, scene))
            assert(pair[12404] and pair[12643] and not pair[18262])
        end
        for _, key in ipairs({"DRUID:feralcat","DRUID:feralbear","WARRIOR:protection"}) do
            reset()
            equippedMain = "blunt"
            local stable = included(plan(key, scene))
            assert(stable[12643] and not stable[18262])
        end
    end
    local guideItems = {
        ["PALADIN:holy"]={13511,250337,20747,249870}, ["PALADIN:protection"]={20750,9088,21546},
        ["PALADIN:retribution"]={20750,13512,250937}, ["PRIEST:discipline"]={250348,18284},
        ["PRIEST:holy"]={250348,18284}, ["PRIEST:shadow"]={9264,13446,20520},
        ["DRUID:balance"]={250343,250337}, ["DRUID:feralcat"]={7676,250341},
        ["DRUID:feralbear"]={13510,13455,9088}, ["DRUID:restoration"]={8424,250338,3826},
        ["SHAMAN:elemental"]={250343,6373,8423}, ["SHAMAN:enhancement"]={18262,13928,250351},
        ["SHAMAN:restoration"]={8424,18284,3826}, ["MAGE:frost"]={17708,277502,8008},
        ["MAGE:fire"]={6373,277500,8008}, ["MAGE:arcane"]={277502,8423,8008},
        ["WARLOCK:affliction"]={13603,20750,9421}, ["WARLOCK:demonology"]={13603,6373,9264},
        ["WARLOCK:destruction"]={13701,20750,6373}, ["HUNTER:beastmastery"]={274387,20747,250072},
        ["HUNTER:marksmanship"]={274387,20747,250341}, ["HUNTER:survival"]={9206,18262,250072},
        ["ROGUE:combat"]={8928,8985,7676}, ["ROGUE:assassination"]={8928,8985,7676},
        ["ROGUE:subtlety"]={8928,8985,8412}, ["WARRIOR:arms"]={247755,13510,11951},
        ["WARRIOR:fury"]={247755,11951,8410}, ["WARRIOR:protection"]={9088,8411,247755},
    }
    reset()
    for _, spec in ipairs(G.PREP_SPECS) do
        local p = plan(spec.key,"raid")
        local got = included(p)
        for _, id in ipairs(assert(guideItems[spec.key])) do assert(got[id], spec.key.." guide item "..id) end
        assert(G.GetActiveRaidPackKey() == spec.key.."/raid")
        assert(not next(db.prepRaidChecked))
    end
    do
        local oldClass,oldInv,oldInfo = UnitClass,GetInventoryItemID,C_Item.GetItemInfoInstant
        UnitClass = function() return "猎人","HUNTER" end
        GetInventoryItemID = function(_,slot) return slot == 18 and 999 end
        C_Item.GetItemInfoInstant = function() return 999,nil,nil,"INVTYPE_RANGEDRIGHT",nil,2,3 end
        for _,scene in ipairs({"raid","dungeon"}) do
            local ammo = included(plan("HUNTER:marksmanship",scene))
            assert(ammo[274388] and not ammo[274387])
        end
        UnitClass,GetInventoryItemID,C_Item.GetItemInfoInstant = oldClass,oldInv,oldInfo
    end
    for _, scene in ipairs({"dungeon","raid"}) do
        reset()
        owned, unit = {}, {[12404]=320}
        local p = plan("ROGUE:combat",scene)
        local coat, main, off = rowByKey(p,"sharp"), rowByKey(p,"8928"), rowByKey(p,"8985")
        assert(main.current and off.current and main.slot ~= off.slot and main.purpose ~= coat.purpose)
        assert(G.RaidRowHint(main,p):find("主手毒药",1,true) and G.RaidRowHint(off,p):find("副手毒药",1,true))
        for _,row in ipairs({coat,main,off}) do G.CheckRaidPlanRow(p,row,true) end
        local q = scene=="raid" and 5 or 3
        local v = scene=="raid" and 20 or 10
        local c = assertCart({[12404]=q,[8928]=v,[8985]=v})
        assert(#c.bop==2 and #c.buyable==1 and c.totalCost==q*320)
        local search,previous = {}, Auctionator
        Auctionator = {API={v1={
            ConvertToSearchString=function(_,term) search[#search+1]=term; return term.searchString end,
            CreateShoppingList=function() end,
        }}}
        assert(G.SavePrepAuctionatorList(c))
        assert(#search==1 and search[1].searchString==G.RAID_CONSUMABLES[12404].name and search[1].quantity==q)
        Auctionator=previous
    end
    do
        reset()
        local p = plan("WARLOCK:demonology","raid")
        local imbue, oil = rowByKey(p,"13603"), rowByKey(p,"20750")
        assert(imbue.purpose ~= oil.purpose and imbue.current and oil.current)
        selectID(p,13603)
        selectID(G.BuildRaidPlan(),13701)
        assertCart({[13701]=1})
        reset()
        local mage = plan("MAGE:fire","raid")
        mage=selectID(mage,250937)
        mage=selectID(mage,250954)
        mage=selectID(mage,13444)
        assertCart({[250937]=10,[250954]=5,[13444]=15})
        assert(G.RaidUsageHint(rowByKey(mage,"8008").members[1].def):find("符文组",1,true))
        assert(G.RaidUsageHint(rowByKey(mage,"277499").members[1].def):find("1分钟",1,true))
        assert(G.RaidUsageHint(G.RAID_CONSUMABLES[7676]):find("5分钟",1,true))
        reset()
    end
    print("PASS: 28 independent guide fixtures, hunter ammo, weapon imbues and both rogue poison exports")
    reset()
    db.raidPlanStrategy = "price"
    owned, unit = {[13452]=2}, {[13452]=12,[250351]=15,[9187]=200,[9206]=300,[12460]=999}
    local w = plan("WARRIOR:fury","raid")
    local pair = rowByKey(w,"mongoose_grizzly")
    assert(pair.current and G.RaidRowHint(pair,w):find("只计一次",1,true))
    G.CheckRaidPlanRow(w,pair,true,true)
    assertCart({[13452]=5,[250351]=5})
    -- 3 Mongoose at 12 copper + 5 Grizzly at 15 copper.
    assert(G.BuildUnifiedShoppingList().totalCost == 111)
    unit[13452] = 22
    local simulatedPrice = G.GetSupplyMarketPrice
    G.GetSupplyMarketPrice = marketPrice
    G.shoppingQuotes[13452], G.shoppingQuotes[250351] = {price=22,qty=9}, {price=15,qty=9}
    local quoted = assertCart({[13452]=5,[250351]=5})
    assert(quoted.totalCost == 141 and quoted.buyable[1].livePrice and quoted.buyable[2].livePrice)
    G.shoppingQuotes[13452], G.shoppingQuotes[250351] = nil,nil
    G.GetSupplyMarketPrice = simulatedPrice
    w = selectID(w,12820)
    w = selectID(w,12460)
    local cart = assertCart({[13452]=5,[250351]=5,[12460]=5})
    assert(cart.bop[1].id == 12460)
    local search = {}
    local previous = Auctionator
    Auctionator = {API={v1={
        ConvertToSearchString=function(_,t) search[t.searchString] = t.quantity; return t.searchString end,
        CreateShoppingList=function() end,
    }}}
    assert(G.SavePrepAuctionatorList(cart))
    assert(search[G.RAID_CONSUMABLES[13452].name]==3 and search[G.RAID_CONSUMABLES[250351].name]==5)
    assert(not search[G.RAID_CONSUMABLES[12460].name])
    Auctionator = previous
    reset()
    local w = plan("WARRIOR:fury","raid")
    G.CheckRaidPlanRow(w,rowByKey(w,"mongoose_str"),true,true)
    w = selectID(w,12451)
    assertCart({[12451]=5,[13452]=5})
    assert(included(w)[13452] and not included(w)[9206])
    reset()
    local h = plan("PALADIN:holy","dungeon")
    h = selectID(h,13452)
    local grey = rowByKey(h,"250351")
    assert(G.RaidRowHint(grey,h):find("暴击已覆盖",1,true))
    h = selectID(h,250351)
    assertCart({[13452]=3,[250351]=3})
    for _,id in ipairs({8410,8411,8412,8423,8424}) do
        h=selectID(h,id)
        G.SetRaidPlanQty(rowByKey(h,tostring(id)),99)
        assertCart({[13452]=3,[250351]=3,[id]=1})
    end
    reset()
    h=plan("PALADIN:holy","raid")
    h=selectID(h,13452)
    h=selectID(h,250351)
    assertCart({[13452]=5,[250351]=5})
    assert(included(h)[13452] and included(h)[250351])
    local priest = included(plan("PRIEST:holy","raid"))
    assert(priest[250348] and not priest[13452] and not priest[250351])
    assert(db.prepRaidChecked[13452] and db.prepRaidChecked[250351])
    -- The recommendation is for the selected rogue. When a paladin previews it,
    -- neither the equipped mace nor the shield determines the rogue's weapons.
    local oldClass = UnitClass
    UnitClass = function() return "圣骑士", "PALADIN" end
    for _, scene in ipairs({"raid", "dungeon"}) do
        reset()
        equippedMain, equippedOff = "blunt", nil
        local preview = plan("ROGUE:combat",scene)
        assert(preview.previewWeapons and not included(preview)[12643] and not included(preview)[12404])
        assert(not next(db.prepRaidChecked))
        for _, key in ipairs({"sharp","blunt","mixed"}) do
            assert(G.RaidRowHint(rowByKey(preview,key),preview):find("涂毒",1,true))
        end
        G.CheckRaidPlanRow(preview,rowByKey(preview,"mixed"),true,true)
        assert(db.prepRaidChecked[12404] and db.prepRaidChecked[12643])
        local q = scene == "raid" and 5 or 3
        assertCart({[12404]=q,[12643]=q})
    end
    UnitClass = oldClass
    reset()
    equippedMain, equippedOff = "blunt", "blunt"
    local rogue = plan("ROGUE:combat","raid")
    assert(not rogue.previewWeapons)
    assert(G.RaidRowHint(rowByKey(rogue,"blunt"),rogue):find("主副手各可用一份",1,true))
    equippedOff = "sharp"
    rogue = plan("ROGUE:combat","raid")
    local mixedHint = G.RaidRowHint(rowByKey(rogue,"mixed"),rogue)
    assert(mixedHint:find("主手：致密平衡石",1,true) and mixedHint:find("副手：致密磨刀石",1,true))
    assert(mixedHint:find("同时涂毒",1,true))
    equippedOff = nil
    rogue = plan("ROGUE:combat","raid")
    assert(G.RaidRowHint(rowByKey(rogue,"blunt"),rogue) == "主手可用，可同时涂毒")
    print("PASS: rogue hand-specific coating hints, real dual wield, and cross-class shopping preview")
    reset()
    local ret = plan("PALADIN:retribution","raid")
    assert(ret.bySlot.chili[1].members[1].id == 12217, "keep chili available for manual selection")
    local ids = included(ret)
    assert(ids[20750] and ids[13512] and ids[250937] and not ids[12217] and (ids[13933] or ids[13935]))
    ret = selectID(ret,3824)
    ret = selectID(ret,12404)
    assertCart({[12404]=5})
    equippedMain, equippedOff = "sharp","blunt"
    local dual = plan("ROGUE:combat","raid")
    dual = selectID(dual,3829)
    dual = selectID(dual,12643)
    dual = selectID(dual,8928)
    assertCart({[3829]=5,[12643]=5,[8928]=20})
    dual = selectID(dual,12404)
    assertCart({[12404]=5,[8928]=20})
    for _, key in ipairs({"DRUID:feralcat","DRUID:feralbear"}) do
        for _, sc in ipairs({"raid","dungeon"}) do
            reset()
            equippedMain = "blunt"
            local feral = plan(key,sc)
            assert(included(feral)[12643] and rowByKey(feral,"13442"))
        end
    end
    reset()
    db.prepIncludeP2 = true
    h=plan("PALADIN:holy","raid")
    assert(not G.RaidClassAllowed(G.RAID_CONSUMABLES[13442],"PALADIN"))
    for _,id in ipairs({250949,13444,20520}) do h=selectID(h,id) end
    assertCart({[250949]=10,[13444]=15,[20520]=10})
    assert(G.RaidUsageHint(G.RAID_CONSUMABLES[250949])==G.RaidUsageHint(G.RAID_CONSUMABLES[13444]))
    assert(G.RaidUsageHint(G.RAID_CONSUMABLES[20520])~=G.RaidUsageHint(G.RAID_CONSUMABLES[13444]))
    assert(not G.RaidUsageHint(G.RAID_CONSUMABLES[19440]))
    for _,id in ipairs({274273,274274,274275,274276}) do
        assert(G.RaidRowHint(rowByKey(h,tostring(id)),h):find("海加尔山、海加尔峰和深穴",1,true))
    end
    reset()
    db.prepRaidChecked = {[12820]=true,[12460]=true,[8410]=true,[8423]=true,[13452]=true,[250351]=true}
    db.prepRaidQty, db.raidPlanQty = {[8410]=7}, {raid={[8410]=7},dungeon={[8410]=2}}
    db.raidStackRulesVersion = nil
    G.EnsurePrepDB()
    assert(db.prepRaidChecked[8410] and not db.prepRaidChecked[8423] and not db.prepRaidChecked[12460])
    assert(db.prepRaidQty[8410]==1 and db.raidPlanQty.dungeon[8410]==1)
    assertCart({[8410]=1,[12820]=5,[13452]=5,[250351]=5})
    reset()
    plan("PALADIN:holy","raid")
    local oldPack = db.activeRaidPackKey
    G.SetRaidItemChecked(13452,true)
    local key = assert(G.CreateCustomRaidPack("回归测试",true))
    for _,id in ipairs({12820,12460,8410,8423,13452,250351,12217}) do
        assert(G.AddItemToActiveRaidPack(id,false))
    end
    local pack = G.ResolveRaidPack(key)
    assert(pack.totalCount==5 and pack.itemSet[12217] and pack.itemSet[12460] and pack.itemSet[8423])
    assert(not pack.itemSet[12820] and not pack.itemSet[8410])
    G.ApplyActiveRaidPack()
    assertCart({[12460]=5,[8423]=1,[13452]=5,[250351]=5,[12217]=10})
    G.ResetOrDeleteActiveRaidPack()
    db.activeRaidPackKey=oldPack
    reset()
    h=plan("PRIEST:shadow","dungeon")
    for _,id in ipairs({13454,9264,21151,12217}) do h=selectID(h,id) end
    local food=(included(h)[13933] and 13933) or 13935
    h=selectID(h,food)
    assertCart({[13454]=3,[9264]=3,[21151]=5,[12217]=5,[food]=10})
    reset()
    G.GetPrepEffectiveOwned, G.GetSupplyMarketPrice = oldOwned, oldPrice
    print("PASS: 448 strategy/spec/scene/optional/phase cart totals, effect stacking, both hands, zone caps, cooldowns, migration and Auctionator export")
end

local spec = {key="fixture"}
G.GetActiveGearSpec = function() return spec end
G.IsItemEligibleForSlot = function() return true end
G.ScoreItemForSlot = function(item) return item.score end
local rankLevel = G.RankSupplies
G.RankSupplies = nil
local function item(key, loc, score, price, second)
    return {id = score, key=key, name=key, loc=loc, score=score, price=price, second=second,
        icon=1, twoHand=loc=="2HWEAPON", reqLevel=60, stats={}, quality=3}
end
local belt, alt = item("belt", "WAIST", 124, 50), item("alt", "WAIST", 103, 10)
local ring, sword = item("ring", "FINGER", 140, 100, 200), item("sword", "WEAPON", 125, 80, 90)
local axe = item("axe", "2HWEAPON", 210, 100)
local eqBelt, eqHead = item("worn", "WAIST", 100, 0), item("head", "HEAD", 100, 0)
eqBelt.isEquipped, eqHead.isEquipped = true, true
G.ReadEquippedGear = function() return {[8]=eqBelt, [1]=eqHead} end
AllSetGlobalDB.items = {belt=belt, alt=alt, ring=ring, sword=sword, axe=axe}
G.Rank()
assert(not G.lists)
local rows = G.GetFilteredCandidates(0, "腰", true)
assert(#rows == 1 and rows[1].item == belt and not G.lists)
assert(#G.GetFilteredCandidates(0,"腰")==2 and #G.GetFilteredCandidates(0,"ring")==1)
assert(#G.GetFilteredCandidates(8, "") == 2 and G.lists)
assert(G.chosen[11] == ring and G.chosen[12] == ring and G.slotCost[12] == 200)
db.onlyUpgrades = false
assert(G.GetFilteredCandidates(0, "head", true)[1].retained)
assert(#G.GetFilteredCandidates(0, "head")==0,"a worn item without an offer is not a search result")
db.onlyUpgrades = true
db.cart = {belt={name="belt", kind="gear", slot=8, price=50, manual=true},
    old={name="old", kind="wardrobe",slot=1, price=5}}
G.PickGearCandidate(G.GetFilteredCandidates(8,"alt")[1])
assert(not db.cart.belt and G.chosen[8] == alt and G.IsItemInCart(alt,8))
G.CheckGearPlanSlot(11,true); G.CheckGearPlanSlot(12,true)
assert(G.IsItemInCart(ring,11) and G.IsItemInCart(ring,12))
local combined
for _, r in ipairs(G.BuildUnifiedShoppingList().buyable) do
    if r.name == "ring" then combined = r end
end
assert(combined and combined.needQty == 2 and combined.subtotal == 300)
G.SetPlanSlotQty(11, ring, 3)
for _, r in ipairs(G.BuildUnifiedShoppingList().buyable) do
    if r.name == "ring" then assert(r.needQty == 4 and r.subtotal == 700) end
end
G.SetPlanSlotQty(11, ring, 1)
G.CheckGearPlanSlot(15,true); G.CheckGearPlanSlot(16,true)
G.PickGearCandidate(G.GetFilteredCandidates(15,"axe")[1])
assert(G.chosen[15] == axe and not G.chosen[16] and not G.IsItemInCart(sword,16))
assert(db.cart.old, "changing gear must preserve wardrobe entries")
G.CheckGearPlanSlot(11,false)
assert(not G.IsItemInCart(ring,11) and G.IsItemInCart(ring,12))
assert(db.cart["gear:12"].price == ring.price, "single copy uses the first offer")
print("PASS: 28 specs × 2 scenes, grouped replacements, stock, gear pairs, legacy defaults and cart")

-- Exercise the actual page builders, widget callbacks and refresh paths with frame fixtures.
local frames, methods = {}, {}
local function Frame(kind)
    local f = {kind=kind, scripts={}, shown=true}
    frames[#frames + 1] = f
    return setmetatable(f, {__index=function(_, k)
        if methods[k] then return methods[k] end
        if k:match("^Create") then return function() return Frame(k) end end
        if k:match("^Get") then return noop end
        if k:match("^Set") or k:match("^Enable") or k:match("^Register") or k:match("^Clear") or k:match("^Stop") then return noop end
    end})
end
function methods:SetScript(event, fn) self.scripts[event]=fn end
function methods:HookScript(event, fn)
    local previous = self.scripts[event]
    self.scripts[event] = previous and function(...) previous(...); fn(...) end or fn
end
function methods:SetPoint(point,relative,relativePoint)
    self.anchors = self.anchors or {}
    self.anchors[point] = {relative,relativePoint}
end
function methods:ClearAllPoints() self.anchors = nil end
function methods:SetSize(w,h) self.width,self.height=w,h end
function methods:SetWidth(w) self.width=w end
function methods:GetWidth() return self.width or 500 end
function methods:GetHeight() return self.height or 490 end
function methods:GetFrameLevel() return 1 end
function methods:GetEffectiveScale() return 1 end
function methods:GetStringWidth() return #(self.text or "")*4 end
function methods:IsEnabled() return self.enabled ~= false end
function methods:SetEnabled(v) self.enabled = v end
function methods:SetShown(v) self.shown=v end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:IsShown() return self.shown end
methods.IsVisible = methods.IsShown
methods.Play = noop
function methods:IsPlaying() return false end
function methods:SetText(t) self.text=t end
function methods:GetText() return self.text or "" end
function methods:SetFocus() self.focus = true; if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end end
function methods:ClearFocus()
    if not self.focus then return end
    self.focus = false
    if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function methods:HasFocus() return self.focus end
methods.HighlightText = noop
function methods:GetParent() return UIParent end
function methods:GetName() return "Test" end
function methods:GetScale() return 1 end
CreateFrame,CreateFont = Frame,Frame
UIParent=Frame("UIParent")
GameTooltip=Frame("Tooltip")
C_Timer={After=function(_,fn)fn()end}
function GetTime()return 10 end
function GetInventoryItemTexture()return nil end
function IsShiftKeyDown() return false end
function GetItemQualityColor()return 1,1,1,"ffffffff" end
function GetInventorySlotInfo()return 1,1 end
function GetScreenHeight() return 1080 end
function GetPhysicalScreenSize() return 1920,1080 end
loadAddon("UIKit"); loadAddon("Window")
for _, suffix in ipairs({"Enchants", "Gear", "Supplies"}) do
    local addon = "AllSet_" .. suffix
    assert(loadfile(addon .. "/Tab_" .. suffix .. ".lua"))(addon, {})
end
local function upvalue(fn, key)
    for i=1,100 do
        local name,value=debug.getupvalue(fn,i)
        if name==key then return value end
        if not name then break end
    end
    error("missing " .. key)
end
local function click(frame,button) frame.scripts.OnClick(frame,button or "LeftButton") end
local function build(mod)
    local page=Frame("Frame")
    mod.Build(page)
    G.RefreshUI=mod.Refresh
    if page.scripts.OnShow then page.scripts.OnShow(page) end
    mod.Refresh()
    return upvalue(mod.Refresh,"ui"),page
end
local gear,page=build(G.Tabs.gear)
assert(#gear.slotRows==17 and gear.slotRows[14]._invSlot==14)
assert(gear.slotRows[8].stBadge.shown and gear.slotRows[8].stBadge.txt.text=="★" and not gear.slotRows[1].stBadge.shown)
local function checkNativeSlots(buttons)
    local expected={1,2,3,15,5,4,19,9,10,6,7,8,11,12,13,14,16,17,18}
    assert(#buttons==#expected)
    for i, id in ipairs(expected) do
        assert(buttons[i]._invSlot==id and buttons[i]._col==math.ceil(i/8) and buttons[i]._idx==(i-1)%8+1)
    end
end
checkNativeSlots(gear.pdSlots)
do
    gear.search:SetText("belt")
    G.Tabs.gear.Refresh()
    assert(gear.rows[1]._cand.item==belt and gear.rows[1].buyBtn.label.text=="单买")
    assert(not gear.swOnlyUp.shown and db.onlyUpgrades)
    G.Tabs.gear.CheckPlan()
    assert(not G.IsItemInCart(belt,8),"search must not bulk-select an alternative")
    click(gear.rows[1])
    assert(G.chosen[8]==belt and G.IsItemInCart(belt,8),"pick the actual search result")
    click(gear.rows[1])
    local relic=item("灌注圣契","RELIC",0,700)
    relic.id=279248
    AllSetGlobalDB.items.relic=relic
    G.Rank(true)
    gear.search:SetText("279248")
    G.Tabs.gear.Refresh()
    local row=gear.rows[1]
    assert(row._cand.item==relic and row.line2.text:find("未评分") and not G.chosen[17])
    click(row)
    assert(G.chosen[17]==relic and G.IsItemInCart(relic,17))
    gear.search:SetText("")
    G.Tabs.gear.Refresh()
    assert(not G.chosen[17] and not gear.slotRows[17].stBadge.shown and G.IsItemInCart(relic,17))
    gear.search:SetText("279248")
    G.Tabs.gear.Refresh()
    click(row)
    assert(not G.IsItemInCart(relic,17),"a manually added item can still be unchecked without a recommendation")
    db.gearPicks[spec.key][17]=nil
    AllSetGlobalDB.items.relic=nil
    local off=item("暗影先知宝珠","HOLDABLE",300,50)
    local oldEquip,oldSearch,oldCap=G.ReadEquippedGear,G.SearchSingleItem,db.maxItemGold
    local staff=item("staff","2HWEAPON",140,0)
    staff.isEquipped=true
    local queried
    G.ReadEquippedGear=function() return {[15]=staff} end
    G.SearchSingleItem=function(it) queried=it end
    AllSetGlobalDB.items.off=off
    db.maxItemGold=0.006
    G.Rank(true)
    gear.search:SetText("暗影先知")
    G.Tabs.gear.Refresh()
    assert(row._cand.item==off and row.line2.text:find("单手主手") and not row.check.shown)
    click(row.buyBtn)
    assert(queried==off and not G.IsItemInCart(off,16) and not G.chosen[16])
    G.ReadEquippedGear,G.SearchSingleItem,db.maxItemGold=oldEquip,oldSearch,oldCap
    AllSetGlobalDB.items.off=nil
    G.Rank(true)
    gear.search:SetText("")
    G.Tabs.gear.Refresh()
    assert(gear.swOnlyUp.shown)
end
do
    -- A search can deliberately buy a downgrade. Leaving search should
    -- recover the upgrade without changing what the player clicked.
    local old=item("older belt","WAIST",91,9)
    AllSetGlobalDB.items.old=old
    G.Rank(true)
    gear.search:SetText("older belt")
    G.Tabs.gear.Refresh()
    click(gear.rows[1])
    assert(G.IsItemInCart(old,8) and not G.IsItemInCart(belt,8))
    gear.search:SetText("")
    G.Tabs.gear.Refresh()
    assert(G.chosen[8]==belt and G.IsItemInCart(old,8) and gear.slotRows[8].stBadge.shown)
    click(gear.swOnlyUp)
    assert(not db.onlyUpgrades and G.chosen[8]==old)
    click(gear.swOnlyUp)
    assert(db.onlyUpgrades and G.chosen[8]==belt and G.IsItemInCart(old,8))
    gear.search:SetText("older belt")
    G.Tabs.gear.Refresh()
    click(gear.rows[1])
    assert(not G.IsItemInCart(old,8))
    gear.search:SetText("")
    AllSetGlobalDB.items.old=nil
    db.gearPicks[spec.key][8]=nil
    G.Rank(true)
    G.Tabs.gear.Refresh()
end
click(gear.slotRows[8])
assert(gear.back.label.text == "返回总览" and gear.rows[2]._cand and gear.rows[2]._cand.slotIndex==8)
do
    local original=G.lists[8]
    local choices={}
    for i=1,60 do
        local row={}
        for k,v in pairs(original[1]) do row[k]=v end
        row.sortPct=i
        choices[i]=row
    end
    G.lists[8]=choices
    G.Tabs.gear.Refresh()
    local first=gear.rows[1]._cand
    local filter,model=G.GetFilteredCandidates,G.UI.RefreshPlayerModel
    local sorts,models=0,0
    G.GetFilteredCandidates=function(...)sorts=sorts+1;return filter(...)end
    G.UI.RefreshPlayerModel=function(...)models=models+1;return model(...)end
    local host=gear.listHost
    for i=1,10 do host.scripts.OnMouseWheel(host,-1) end
    assert(sorts==0 and models==0,"scroll only the filtered rows, without rebuilding the paper doll")
    assert(first~=gear.rows[1]._cand)
    G.GetFilteredCandidates,G.UI.RefreshPlayerModel=filter,model
    G.lists[8]=original
    G.Tabs.gear.Refresh()
    assert(gear.rows[1]._cand==original[1])
end
click(gear.rows[1])
click(gear.back)
assert(gear.back.label.text == "查看清单" and G.IsItemInCart(belt,8))
local function edit(box, text, event)
    box:SetFocus()
    box:SetText(text)
    box.scripts[event or "OnEnterPressed"](box)
end
for _, r in ipairs(gear.rows) do
    if r.shown and r._cand.item == belt then
        click(r)
        assert(gear.back.label.text == "查看清单" and not G.IsItemInCart(belt,8))
        edit(r.quantity, "3")
        assert(not G.IsItemInCart(belt,8))
        click(r)
        assert(db.cart["gear:8"].qty == 3)
        edit(r.quantity, "50", "OnEscapePressed")
        assert(db.cart["gear:8"].qty == 3 and r.quantity:GetText() == "3")
        r.quantity:SetFocus(); r.quantity:SetText("7"); G.Tabs.gear.Refresh()
        assert(r.quantity:GetText() == "7")
        r.quantity:ClearFocus()
        assert(db.cart["gear:8"].qty == 7)
        click(r.buyBtn)
        local other = gear.rows[2]
        assert(other._cand.item ~= belt)
        edit(other.quantity, "4")
        assert(db.cart["gear:8"].qty == 7 and not other.check._checked)
        click(gear.back)
        edit(r.quantity, "1")
    end
end
click(gear.slotRows[8]); page.scripts.OnShow(page)
assert(gear.back.label.text == "查看清单")
db.cart={}
G.Tabs.gear.CheckPlan()
assert(G.IsItemInCart(belt,8) and not G.IsItemInCart(alt,8))
db.onlyUpgrades=false
click(gear.resetFilterBtn)
assert(db.onlyUpgrades and gear.back.label.text=="查看清单")
db.cart={}; db.prepRaidChecked={}
db.supplySubMode="raid"
plan("ROGUE:combat","raid")
local sup,spage=build(G.Tabs.supply)
assert(sup.rows[1]._entry.planRow and not sup.packBar.shown and not next(db.prepRaidChecked))
do
    for id, name in pairs({[3824]="暗影之油",[3829]="冰霜之油",[12217]="龙息红椒"}) do
        sup.search:SetText(name)
        G.Tabs.supply.Refresh()
        assert(sup.rows[1].shown and sup.rows[1]._entry.id == id, name .. " should be searchable")
        G.Tabs.supply.CheckPlan()
        assert(not db.prepRaidChecked[id], name .. " should not be auto-checked by search")
    end
    sup.search:SetText("")
    G.Tabs.supply.Refresh()
end
do
    -- Hover the actual button repeatedly. Bank stock and purchase settings cannot satisfy attunement.
    local count, inventory, addLine = C_Item.GetItemCount, GetInventoryItemID, GameTooltip.AddLine
    local lines, carried, neck = {}, 0, 16888 -- unfinished amulet
    C_Item.GetItemCount = function(id, bank)
        assert(id == 16309 and not bank)
        return carried
    end
    GetInventoryItemID = function(unit, slot)
        assert(unit == "player" and slot == 2)
        return neck
    end
    GameTooltip.AddLine = function(_, line) lines[#lines+1] = line end
    local function hover(expected)
        lines = {}
        local button = sup.btnModeRaid
        button.scripts.OnEnter(button)
        local text = table.concat(lines, " ")
        assert(text:find("深穴",1,true) and text:find("海加尔峰",1,true) and text:find("奥妮克希亚",1,true))
        assert(text:find("龙火护符",1,true) and text:find(expected,1,true), text)
        assert(text:find("世界增益",1,true) and text:find("自然合剂",1,true))
        button.scripts.OnLeave(button)
        assert(not GameTooltip.shown and not next(db.prepRaidChecked) and not next(db.cart))
    end
    hover("未携带")
    carried = 1
    hover("已携带")
    carried, neck = 0, 16309
    hover("已携带")
    neck, C_Item.GetItemCount = nil, nil
    hover("请确认")
    C_Item.GetItemCount, GetInventoryItemID, GameTooltip.AddLine = count, inventory, addLine
    print("PASS: raid preparation hover checks the actual character without touching the cart")
end
G.SelectRaidPack(G.GetActiveRaidPackKey())
assert(not next(db.prepRaidChecked), "previewing a recommended pack must not fill the cart")
do
    local key,group=next(G.RAID_CHOICE_GROUPS)
    G.SetRaidPackGroupChoice(nil,key,group.options[1].key)
    assert(not next(db.prepRaidChecked))
    G.ResetOrDeleteActiveRaidPack()
    assert(not next(db.prepRaidChecked))
end
do
    local oldClass = UnitClass
    UnitClass = function() return "圣骑士","PALADIN" end
    equippedMain,equippedOff = "blunt",nil
    plan("ROGUE:combat","raid")
    G.Tabs.supply.Refresh()
    assert(sup.mainSub.text:find("跨职业预览",1,true))
    click(sup.catBtns[8])
    local visible = {}
    for _,r in ipairs(sup.rows) do
        if r.shown and r._entry and (r._entry.hint or ""):find("涂毒",1,true) and r.line2.text==r._entry.def.desc then visible[r._entry.id]=true end
    end
    assert(visible[12404] and visible[12643])
    assert(not next(db.prepRaidChecked))
    click(sup.catBtns[8])
    UnitClass = oldClass
    equippedMain,equippedOff = "sharp",nil
    plan("ROGUE:combat","raid")
    G.Tabs.supply.Refresh()
    assert(not sup.mainSub.text:find("跨职业预览",1,true))
end
local first=sup.rows[1]._entry
click(sup.rows[1].buyBtn)
assert(sup.headSubBtn.label.text=="返回总览" and sup.rows[1]._entry.planRow.slot==first.planRow.slot)
click(sup.rows[1])
click(sup.headSubBtn)
assert(sup.rows[1]._entry.checked)
click(sup.catBtns[4]); click(sup.catBtns[4])
assert(sup.headSubBtn.label.text=="查看清单")
local beforeTitle, beforeCount, beforeItem = sup.mainTitle.text, sup.ovBtn.badge.text, sup.rows[1]._entry.id
click(sup.packBtn)
assert(sup.packBar.shown and sup.mainTitle.text==beforeTitle and sup.ovBtn.badge.text==beforeCount)
assert(sup.packBtn.right.text:find(beforeCount,1,true) and sup.rows[1]._entry.id==beforeItem)
assert(sup.packBtn.bar.shown and not sup.roleHeal)
click(sup.packBtn); assert(not sup.packBar.shown and sup.mainTitle.text==beforeTitle)
click(sup.packBtn); assert(sup.packBar.shown)
spage.scripts.OnShow(spage); assert(not sup.packBar.shown)
local function chooseScene(index)
    click(sup.sceneFilter)
    local menu=upvalue(G.UI.ShowDropdown,"activeDropdown")
    assert(menu.anchor==sup.sceneFilter and #menu.entries==2 and menu.blocker:IsShown())
    for i, entry in ipairs(menu.entries) do
        assert(menu.rows[i].check:IsShown()==(entry.text==sup.sceneFilter.label.text))
    end
    local label=menu.entries[index].text
    click(menu.rows[index])
    assert(not menu.blocker:IsShown() and sup.sceneFilter.label.text==label)
end
assert(sup.strategy:IsShown() and sup.strategy._kind=="primary")
assert(sup.strategy.anchors.RIGHT[1]==G.Town.strip.toggle and sup.strategy.anchors.RIGHT[2]=="LEFT")
assert(G.Town.strip.toggle.anchors.RIGHT[1]==sup.headSubBtn and not G.Town.strip:IsShown())
assert(sup.sceneFilter.anchors.LEFT[1]==sup.specBtn and sup.sceneFilter.anchors.LEFT[2]=="RIGHT")
assert(sup.mainTitle.anchors.RIGHT[1]==sup.strategy and sup.mainSub.anchors.RIGHT[1]==sup.strategy)
do
    click(sup.strategy)
    local menu=upvalue(G.UI.ShowDropdown,"activeDropdown")
    for i, title in ipairs({"按推荐", "按价格"}) do
        local row = menu.rows[i]
        assert(row.label:GetText() == title and row.label:GetWidth() >= row.label:GetStringWidth())
        assert(row.sub.anchors.LEFT[1] == row.label and not row.label.anchors.RIGHT)
    end
    click(menu.rows[1])
end
chooseScene(1)
assert(db.raidScene=="dungeon" and sup.headSubBtn.label.text=="查看清单")
chooseScene(2)
assert(db.raidScene=="raid" and sup.mainTitle.text==beforeTitle)
-- Follow the visible overview button, including both directions of an actual swap.
do
    local oldPrice, oldDrop = G.GetSupplyMarketPrice, G.UI.ShowDropdown
    local price = {[13452]=120, [250337]=840, [250348]=620, [250351]=480}
    G.GetSupplyMarketPrice = function(id) return price[id], 20 end
    local menu
    G.UI.ShowDropdown = function(_, entries) menu=entries end
    db.prepRaidChecked, db.prepRaidQty, db.raidPlanPicks, db.raidPlanQty = {},{},{},{}
    local function visible(id)
        for _,r in ipairs(sup.rows) do if r.shown and r._entry.id==id then return r end end
        error("missing visible supply row "..id)
    end
    local function strategy(label)
        click(sup.strategy)
        for _, option in ipairs(menu) do
            if option.text == label then option.onClick(); return end
        end
        error("missing strategy " .. label)
    end
    plan("PALADIN:holy","raid")
    G.Tabs.supply.Refresh()
    assert(sup.strategy.label.text=="按推荐" and not visible(250333).buyBtn.shown)
    assert(visible(250333).line2.text:find("40",1,true))
    assert(visible(250337).buyBtn.shown and visible(250337).buyBtn.label.text=="换选")
    strategy("按价格")
    assert(visible(13452) and not next(db.prepRaidChecked))
    click(visible(13452).buyBtn)
    assert(sup.rows[1]._entry.id==13452 and visible(250338)._entry.planRow.cost == nil)
    assert(visible(13452).line2.text:find("敏捷",1,true) and visible(250337).line2.text:find("智力",1,true))
    strategy("按推荐")
    local owl = visible(250337)
    edit(owl.quantity,"8")
    click(owl)
    local c = G.BuildUnifiedShoppingList()
    assert(#c.buyable==1 and c.buyable[1].id==250337 and c.totalCost==6720)
    strategy("按价格")
    c=G.BuildUnifiedShoppingList()
    assert(visible(13452) and c.buyable[1].id==250337 and c.totalCost==6720 and not db.prepRaidChecked[13452])
    strategy("按推荐")
    click(visible(250337).buyBtn)
    assert(visible(250337).packActBtn.label.text=="已选用" and visible(13452).packActBtn.label.text=="选用")
    click(visible(13452).packActBtn)
    c=G.BuildUnifiedShoppingList()
    assert(#c.buyable==1 and c.buyable[1].id==13452 and c.buyable[1].needQty==8 and c.totalCost==960)
    assert(visible(13452).quantity.value==8 and not db.prepRaidChecked[250337])
    assert(not included(plan("PALADIN:holy","dungeon"))[13452])
    assert(included(plan("PRIEST:holy","raid"))[250348])
    assert(included(plan("PALADIN:holy","raid"))[13452])
    price[250337]=10
    strategy("按价格")
    assert(visible(250337))
    for id in pairs(price) do price[id]=nil end
    strategy("按价格")
    assert(visible(250337))
    -- Unquoted stock that already covers the target is a known zero subtotal.
    local stock = G.GetPrepEffectiveOwned
    G.GetPrepEffectiveOwned = function(id)
        if id == 250351 then return 5,5,0 end
        return stock(id)
    end
    strategy("按价格")
    assert(visible(250351)._entry.planRow.cost == 0)
    assert(db.prepRaidChecked[13452] and not db.prepRaidChecked[250351])
    G.GetPrepEffectiveOwned = stock
    strategy("按推荐")
    assert(visible(13452))
    click(sup.catBtns[6])
    for id, value in pairs({[20520]="900", [12662]="900",[9421]="1800",[11951]="875–1125",[11952]="492–570",[15723]="1313–2188"}) do
        local rune=visible(id)
        assert(rune.line2.text:find(value,1,true) and not rune.line2.text:find("冷却",1,true))
        assert(rune._entry.hint:find("冷却",1,true))
    end
    click(sup.headSubBtn)
    db.prepRaidChecked, db.prepRaidQty, db.raidPlanPicks, db.raidPlanQty = {},{},{},{}
    local warrior=plan("WARRIOR:arms","raid")
    local old, new = rowByKey(warrior,"mongoose_str"), rowByKey(warrior,"grizzly_agi")
    assert(old.current and G.ReplaceRaidPlanRow(warrior, old, new))
    assert(not next(db.prepRaidChecked) and rowByKey(G.BuildRaidPlan(),"grizzly_agi").current)
    db.raidPlanPicks={}
    G.GetSupplyMarketPrice, G.UI.ShowDropdown = oldPrice,oldDrop
    print("PASS: holy paladin recommendation/price plans, singleton actions, item effects, manual swaps and cart preservation")
end
-- Holy paladin's five-player supplies are all on the raid list, at different quantities.
plan("PALADIN:holy","raid")
db.prepRaidChecked = {}
G.RefreshRaidSupplies()
G.Tabs.supply.Refresh()
G.Tabs.supply.CheckPlan()
local raidCount = G.prepRaidStats.checked
chooseScene(1)
assert(raidCount > 5 and G.prepRaidStats.checked == raidCount)
assert(sup.ovBtn.badge.text == "五人本已选 6/6" and sup.mainSub.text:find(sup.ovBtn.badge.text, 1, true))
assert(sup.packBtn.sub.text == "管理套餐")
local smaller = sup.rows[1]._entry
assert(smaller.checked and smaller.desc == smaller.def.desc)
assert(sup.catBtns[smaller.purpose].chkBadge.shown)
assert(db.prepRaidQty[smaller.id] > G.RaidPlanQty(smaller.members[1]))
edit(sup.rows[1].quantity, "14")
assert(db.prepRaidQty[smaller.id] == 14 and sup.rows[1]._entry.targetQty == 14)
click(sup.rows[1])
assert(sup.headSubBtn.label.text == "查看清单")
assert(not sup.catBtns[smaller.purpose].chkBadge.shown and sup.catBtns[smaller.purpose].stBadge.shown)
assert(sup.ovBtn.badge.text == "五人本已选 5/6" and sup.mainSub.text:find(sup.ovBtn.badge.text, 1, true))
click(sup.catBtns[smaller.purpose], "RightButton")
assert(sup.catBtns[smaller.purpose].chkBadge.shown and not sup.catBtns[smaller.purpose].stBadge.shown)
C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.RequestLoadItemDataByID = noop, noop, noop
G.RankSupplies = rankLevel
G.RankSupplies()
click(sup.btnModeLevel)
assert(sup.strategy:IsShown() and sup.mainTitle.anchors.RIGHT[1]==sup.strategy and sup.mainSub.anchors.RIGHT[1]==sup.strategy)
do
    local previousSpec, previousGear, previousProfile = G.GetActiveGearSpec, G.equipped, db.profileKey
    G.GetActiveGearSpec = function() return G.GEAR_SPEC_BY_KEY["ROGUE:combat"] end
    G.equipped, db.profileKey = {[15]={classID=2,subClassID=7}}, "agi_dw"
    click(sup.strategy)
    click(upvalue(G.UI.ShowDropdown, "activeDropdown").rows[2])
    assert(sup.strategy.label.text == "按价格" and G.supplyChosen[3].item.id == 12404)
    click(sup.strategy)
    click(upvalue(G.UI.ShowDropdown, "activeDropdown").rows[1])
    assert(sup.strategy.label.text == "按推荐" and G.supplyChosen[3].item.id == 18262)
    G.GetActiveGearSpec, G.equipped, db.profileKey = previousSpec, previousGear, previousProfile
    G.RankSupplies()
    G.Tabs.supply.Refresh()
end
assert(sup.headSubBtn.label.text=="查看清单" and sup.catBtns[10].shown)
assert(sup.catBtns[6].slotLbl.text == "红药" and not sup.catBtns[7].shown, "rogue has no mana tile")
assert(sup.catBtns[12].slotLbl.text == "功能药水")
local level = sup.rows[1]._entry
click(sup.rows[1]); assert(sup.headSubBtn.label.text == "查看清单")
click(sup.rows[1].buyBtn); assert(sup.headSubBtn.label.text == "返回总览")
local replacement = sup.rows[2]._entry
assert(replacement and replacement.item.id ~= level.item.id)
click(sup.rows[2]); click(sup.headSubBtn)
local found = false
for _, r in ipairs(sup.rows) do
    if r.shown and r._entry.catIndex == level.catIndex then
        assert(r._entry.item.id == replacement.item.id)
        found = true
    end
end
assert(found)
G.Tabs.supply.CheckPlan()
assert(G.IsItemInCart(replacement.item, 20 + level.catIndex))
do
    local oldSpec, oldClass, oldProfile = G.GetActiveGearSpec, UnitClass, db.profileKey
    local follow, preview, auto, cart = db.followLevel, db.previewLevel, db.autoProfile, db.cart
    G.GetActiveGearSpec = function() return G.GEAR_SPEC_BY_KEY["MAGE:fire"] end
    UnitClass = function() return "法师", "MAGE" end
    db.profileKey, db.followLevel, db.previewLevel, db.autoProfile, db.cart = "caster_dps", false, 27, true, {}
    G.RankSupplies()
    G.Tabs.supply.Refresh()
    assert(sup.profBtn.label.text == "火焰法师" and sup.catBtns[7].shown)
    assert(sup.rows[1]._entry.item.id == 1710 and sup.rows[2]._entry.item.id == 3827)
    click(sup.catBtns[9], "RightButton")
    assert(db.cart["supply:32"].id == 250342 and db.cart["supply:34"].id == 6373)
    assert(sup.catBtns[9].chkBadge.shown)
    sup.search:SetText("次级奥法药剂")
    G.Tabs.supply.Refresh()
    assert(sup.rows[1]._entry.item.id == 250342)
    click(sup.rows[1].buyBtn)
    assert(sup.rows[1]._entry.item.id == 250342 and sup.rows[2]._entry.item.id == 247754 and not sup.rows[3].shown)
    click(sup.rows[2])
    assert(db.cart["supply:32"].id == 247754 and db.cart["supply:34"].id == 6373)
    click(sup.headSubBtn)
    click(sup.catBtns[9], "RightButton")
    assert(not next(db.cart))
    G.GetActiveGearSpec, UnitClass, db.profileKey = oldSpec, oldClass, oldProfile
    db.followLevel, db.previewLevel, db.autoProfile, db.cart = follow, preview, auto, cart
    G.RankSupplies()
    G.Tabs.supply.Refresh()
end
print("PASS: actual gear and supply widgets, details, return, shopping toggles and secondary packs")

do
    -- Changing list rows must discard a draft instead of applying it to the new item.
    local r = sup.rows[1]
    local oldKey = r.quantity.key
    r.quantity:SetFocus(); r.quantity:SetText("195")
    r.quantity:Bind("another item", 4)
    assert(not r.quantity:HasFocus() and r.quantity:GetText() == "4")
    assert(G.GetPlanSlotQty(20 + r._entry.catIndex, r._entry.item) ~= 195)
    G.Tabs.supply.Refresh()
    assert(r.quantity.key == oldKey)

    db.cart, db.prepRaidChecked, db.prepEnchantChecked = {}, {}, {}
    local cand = {ench={spell=101,effect=8217,kind="enchant", reagents={{id=250943,count=2}}}, spell=101,
        rank=1, tier="fallback", name="测试附魔", stats="", cost=2000, hasPrice=true, icon=1}
    local slot = {key="head", index=1, slotName="头部", slotShort="头", status="missing",
        candidates={cand}, selected=cand, enchantable=true}
    G.prepEnchantSlots, G.prepEnchantByKey = {slot}, {head=slot}
    G.RefreshEnchantAudit = function()
        slot.checked = db.prepEnchantChecked.head == cand.spell
        slot.cartCandidate = slot.checked and cand or nil
        G.prepEnchantStats = {ok=0, alt=0, missing=1, checked=slot.checked and 1 or 0}
    end
    G.RefreshEnchantAudit()
    function UnitName() return "测试" end
    local ench = build(G.Tabs.enchant)
    checkNativeSlots(ench.pdSlots)
    assert(ench.strategy.shown and ench.strategy.label.text=="按推荐")
    click(ench.strategy)
    local menu=upvalue(G.UI.ShowDropdown,"activeDropdown")
    click(menu.rows[2])
    assert(ench.strategy.label.text=="按价格" and db.enchantPlanStrategy=="price" and not slot.checked)
    click(ench.strategy); click(menu.rows[1])
    assert(db.enchantPlanStrategy==nil and ench.mainTitle.anchors.RIGHT[1]==ench.strategy)
    local first = ench.rows[1]
    assert(first.line1.text:find("部位备选",1,true))
    slot.equipped={enchantID=8217,name="测试武器",quality=1}
    slot.status="ok"
    G.Tabs.enchant.Refresh()
    assert(first.price.text:find("已满足",1,true) and first.actBtn:IsEnabled())
    click(first.actBtn)
    assert(not first.actBtn:IsEnabled() and not ench.headActRight:IsEnabled())
    local oldSearch=G.RunAuctionatorSearch
    G.RunAuctionatorSearch=function() error("satisfied enchant triggered an AH search") end
    click(first,"RightButton")
    edit(first.quantity,"2")
    assert(first.actBtn:IsEnabled() and ench.headActRight:IsEnabled())
    assert(first.line2.text:find("×2",1,true))
    edit(first.quantity,"4")
    local shortage
    G.RunAuctionatorSearch=function(map) shortage=map[G.GetPrepItemMeta(250943).name].quantity end
    click(first.actBtn)
    assert(shortage==3) -- (4 targets - 1 installed) * 2 materials - 3 already in the bags
    click(ench.headBackBtn)
    G.RunAuctionatorSearch=oldSearch
    slot.equipped,slot.status=nil,"missing"
    edit(first.quantity, "4")
    assert(not slot.checked)
    click(first)
    assert(slot.checked and first._mode == "overview" and first.line2.text:find("×8", 1, true))
    local needs = G.BuildUnifiedShoppingList().buyable
    assert(#needs == 1 and needs[1].totalQty == 8 and needs[1].needQty == 5)
    click(first.actBtn)
    assert(first._mode == "detail" and first.quantity:GetText() == "4" and not ench.strategy.shown)
    assert(first.line1.text:find("部位备选",1,true))
    local search, captured = G.RunAuctionatorSearch
    G.RunAuctionatorSearch = function(terms) captured = terms end
    click(first.actBtn)
    assert(captured[G.GetPrepItemMeta(250943).name].quantity == 5)
    G.RunAuctionatorSearch = search
    edit(first.quantity, "")
    assert(first.quantity:GetText() == "4")
    edit(first.quantity, "999")
    assert(first.quantity:GetText() == "200")
    click(first); assert(not slot.checked)
    click(ench.headBackBtn); assert(first._mode == "overview")
    print("PASS: four-column plan interactions, quantity editing, recycled rows, paired gear and enchant reagents")
end

-- Exercise the real grip and positioning code on a scaled UIParent.
G.Tabs, UISpecialFrames = {}, {}
UIParent:SetSize(2100, 1100)
UIParent.GetEffectiveScale = function() return 0.8 end
UIParent.GetLeft, UIParent.GetBottom = function() return 0 end, function() return 0 end
UIParent.GetTop, UIParent.GetRight = methods.GetHeight, methods.GetWidth
function methods:SetScale(value) self.scale = value end
function methods:GetScale() return self.scale or 1 end
local panel = upvalue(G.ToggleWindow, "EnsureWindow")()
do
    G.GetFilteredCandidates(8, "")
    assert(G.lists)
    local chosen, cart = G.chosen, db.cart
    panel.scripts.OnHide(panel)
    assert(not G.lists and G.chosen == chosen and db.cart == cart)
    assert(#G.GetFilteredCandidates(8, "") > 0 and G.lists)
    print("PASS: closing releases candidate lists; reopening a slot rebuilds from the retained snapshot")
end
do
    local plan,scan=G.GetUnifiedPlan,G.GetScanButtonState
    local render=upvalue(G.SelectTab,"RefreshHeaderAndFooter")
    local cart={rows={},buyable={},totalCost=0,enchantCount=0,raidCount=0,gearCount=0}
    G.GetUnifiedPlan=function() return cart end
    G.GetScanButtonState=function() return false,"扫描拍卖行" end
    render()
    assert(panel.buyBtn.label.text=="保存采购清单" and not panel.buyBtn.enabled)
    cart.buyable={{hasPrice=true}}
    cart.totalCost=693700
    render()
    assert(panel.buyBtn.label.text=="保存采购清单 1 项 · 约 "..G.UI.MoneyIcons(cart.totalCost))
    AuctionHouseFrame=Frame("AuctionHouse")
    render()
    assert(panel.buyBtn.label.text=="一键采购 1 项 · 约 "..G.UI.MoneyIcons(cart.totalCost))
    cart.buyable[2]={hasPrice=false}
    render()
    assert(panel.buyBtn.label.text=="一键采购 2 项 · 已知 "..G.UI.MoneyIcons(cart.totalCost))
    cart.buyable={{hasPrice=false}};cart.totalCost=0
    render()
    assert(panel.buyBtn.label.text=="一键采购 1 项 · 价格待查")
    AuctionHouseFrame=nil
    local save,toast,auctionator=G.SavePrepAuctionatorList,G.Toast,Auctionator
    Auctionator = {}
    local message
    G.Toast=function(s) message=s end
    G.SavePrepAuctionatorList=function() return false,"保存失败" end
    assert(not G.ExecuteUnifiedBuy() and message=="保存失败")
    G.SavePrepAuctionatorList,G.Toast,Auctionator=save,toast,auctionator
    G.GetUnifiedPlan,G.GetScanButtonState=plan,scan
    print("PASS: checkout label reflects the cart total and distinguishes missing prices")
end
local place = upvalue(panel.scripts.OnShow, "PlaceWindow")
local grip = panel.scaleGrip
assert(not panel.scripts.OnDragStart and not panel.scripts.OnMouseDown)
assert(panel.header.scripts.OnMouseDown and panel.header.scripts.OnMouseUp)
function panel:GetEffectiveScale() return self:GetScale() * UIParent:GetEffectiveScale() end
function panel:SetPoint(p, rel, rp, x, y)
    self.point = {p,rel,rp,x,y}
    if p == "CENTER" then
        self.left = (UIParent:GetWidth() / self:GetScale() - self:GetWidth()) / 2
        self.top = (UIParent:GetHeight() / self:GetScale() + self:GetHeight()) / 2 + rp
    else
        local ratio = rel:GetEffectiveScale() / self:GetEffectiveScale()
        self.left = (rp == "TOPRIGHT" and rel:GetRight() or rel:GetLeft()) * ratio + x
        self.top = rel:GetTop() * ratio + y
    end
end
function panel:GetPoint() return unpack(self.point) end
function panel:GetLeft() return self.left end
function panel:GetTop() return self.top end
function panel:GetRight() return self.left + self:GetWidth() end
function panel:GetBottom() return self.top - self:GetHeight() end
local cx, cy, held = 1100, 300, true
function GetCursorPosition() return cx, cy end
function IsMouseButtonDown() return held end
local function near(a,b) return math.abs(a-b) < 0.001 end
panel:Show()
place(true)
local initial = panel:GetScale()
assert(initial > 1 and initial * panel:GetHeight() < UIParent:GetHeight())
local left, top = panel:GetLeft()*initial, panel:GetTop()*initial
grip.scripts.OnMouseDown(grip,"LeftButton")
cx,cy = cx+70,cy-40
grip.scripts.OnUpdate(grip)
assert(panel:GetScale() > initial and near(panel:GetLeft()*panel:GetScale(),left) and near(panel:GetTop()*panel:GetScale(),top))
grip.scripts.OnMouseUp(grip,"LeftButton")
local saved = db.windowScale
place(true)
assert(near(panel:GetScale(),saved) and near(panel:GetLeft()*saved,left) and not grip.scripts.OnUpdate)
UIParent:SetSize(850,510)
panel.scripts.OnEvent(panel,"DISPLAY_SIZE_CHANGED")
assert(panel:GetScale()*panel:GetWidth() <= 850 and db.windowScale==saved)
UIParent:SetSize(2100,1100)
panel.scripts.OnEvent(panel,"UI_SCALE_CHANGED")
assert(near(panel:GetScale(),saved))
AuctionHouseFrame = Frame("AuctionHouse")
AuctionHouseFrame.GetLeft, AuctionHouseFrame.GetBottom = UIParent.GetLeft, UIParent.GetBottom
AuctionHouseFrame.GetEffectiveScale = UIParent.GetEffectiveScale
AuctionHouseFrame.GetRight = function() return 1050 end
AuctionHouseFrame.GetTop = function() return 900 end
place(true)
assert(panel.point[2] == AuctionHouseFrame and panel:GetScale() < saved and db.windowScale == saved)
assert(panel:GetRight()*panel:GetScale() <= UIParent:GetWidth() and panel:GetBottom() >= 0)
local docked = panel:GetScale()
grip.scripts.OnMouseDown(grip,"LeftButton")
cx,cy = cx-60,cy+40
grip.scripts.OnUpdate(grip)
grip.scripts.OnMouseUp(grip,"LeftButton")
assert(panel.point[2] == AuctionHouseFrame and db.windowScale < docked and near(panel:GetScale(),db.windowScale))
AuctionHouseFrame = nil
place(true)
grip.scripts.OnMouseDown(grip,"LeftButton")
cx,cy = cx-3000,cy+3000
grip.scripts.OnUpdate(grip)
held=false
grip.scripts.OnUpdate(grip)
assert(near(db.windowScale,0.65) and not grip.scripts.OnUpdate)
held=true
grip.scripts.OnMouseDown(grip,"LeftButton")
cx,cy = cx+8000,cy-8000
grip.scripts.OnUpdate(grip)
assert(panel:GetRight()*panel:GetScale() <= UIParent:GetWidth()+0.001 and panel:GetBottom() >= -0.001)
grip.scripts.OnHide(grip)
assert(not grip.scripts.OnUpdate and near(db.windowScale,panel:GetScale()))
grip.scripts.OnMouseDown(grip,"RightButton")
assert(db.windowScale == nil and near(panel:GetScale(),initial))
print("PASS: screen fit, diagonal resizing, stable anchor, saved scale, docking and reset")

-- The AH side button lives inside the AH's strata, so panels raised over the AH also cover it.
do
    local attach = upvalue(G.InitUI, "AttachToAuctionHouse")
    local relayout = upvalue(attach, "RelayoutBesideAH")
    local hooked = {}
    hooksecurefunc = function(frame, name, fn) hooked[name] = fn end
    local ah = Frame("AuctionHouse")
    ah.GetFrameStrata = function() return "MEDIUM" end
    ah.GetFrameLevel = function() return 7 end
    AuctionHouseFrame = ah
    function methods:SetParent(p) self.parent = p end
    function methods:GetParent() return self.parent or UIParent end
    function methods:SetFrameStrata(v) self.strata = v end
    function methods:SetFrameLevel(v) self.level = v end
    attach()
    local btn = upvalue(relayout, "sideBtn")
    assert(btn and btn.shown and btn:GetParent() == ah)
    assert(btn.strata == "MEDIUM" and btn.level == 17, "button follows the AH layer, not HIGH")
    assert(not btn.scripts.OnUpdate, "no polling relayout")
    assert(hooked.SetPoint == relayout and ah.scripts.OnSizeChanged == relayout)
    ah.scripts.OnHide(ah)
    assert(not btn.shown)
    AuctionHouseFrame, hooksecurefunc = nil, nil
    methods.SetParent, methods.SetFrameStrata, methods.SetFrameLevel = nil, nil, nil
    function methods:GetParent() return UIParent end
end
print("PASS: AH side button follows the AH frame layer and relayouts on AH events only")

-- Exercise hot switching on the same frames, including clients without nine-slice art.
do
    local UI = G.UI
    db.cart = {}
    function methods:SetDrawLayer(layer, depth) self.layer, self.depth = layer, depth end
    NineSliceUtil = {
        GetLayout = function(name) return name == "SimplePanelTemplate" or name == "InsetFrameTemplate" end,
        ApplyLayoutByName = function(frame, name) frame.layout = name end,
    }
    local paintTabs = upvalue(G.SelectTab, "RefreshTabStyles")
    local tabs = upvalue(paintTabs, "tabButtons")
    local surfaces = upvalue(UI.RefreshTheme, "themedSurfaces")
    local titleBar = surfaces[panel.header].bgTex
    local left, top, width, height, scale = panel:GetLeft(), panel:GetTop(), panel:GetWidth(), panel:GetHeight(), panel:GetScale()
    local tabWidth, tabHeight = tabs.enchant:GetWidth(), tabs.enchant:GetHeight()
    local function checkLayout()
        assert(panel:GetLeft() == left and panel:GetTop() == top and panel:GetScale() == scale)
        assert(panel:GetWidth() == width and panel:GetHeight() == height)
        assert(tabs.enchant:GetWidth() == tabWidth and tabs.enchant:GetHeight() == tabHeight)
    end
    UI.SetTheme("blizz_modern")
    paintTabs(true)
    local chrome = panel._blizzChrome
    local rim = chrome.modernBorder
    assert(titleBar.shown and tabs.enchant.metalFace.shown and rim.shown and rim.layout == "SimplePanelTemplate")
    assert(gear.leftCard._blizzChrome.modernBorder.layout == "InsetFrameTemplate")
    assert(chrome.tile.shown and panel.bg.depth == -8)
    checkLayout()
    NineSliceUtil = nil
    local fallback = UI.MakeGlassCard(UIParent)
    assert(fallback._agpBorder[1].shown and fallback._blizzChrome.tile.shown and not fallback._blizzChrome.modernBorder)
    for _, target in ipairs({"glass", "blizz_modern", "blizz_classic", "blizz_modern"}) do
        UI.SetTheme(target)
        paintTabs(true)
        local modern = target == "blizz_modern"
        assert(titleBar.shown == modern and tabs.enchant.metalFace.shown == modern and rim.shown == modern)
        assert(panel.bg.depth == (modern and -8 or -4) and fallback.bg.depth == (modern and -8 or 0))
        assert(chrome.modernBorder == rim and db.uiTheme == target and AllSetGlobalDB.uiTheme == target)
        checkLayout()
    end
    print("PASS: modern skin, native and fallback borders, three-way hot switching and window geometry")
end

do
    local refreshUI, scanState = G.RefreshUI, G.GetScanButtonState
    loadAddon("Tab_Settings")
    local enabled, builds = false, 0
    G.Wardrobe = {ApplyEnabled = function() enabled = AllSetDB.wardrobeBeta end}
    G.RegisterModule("wardrobe", "AllSet_Wardrobe")
    G.Tabs.wardrobe = {Build = function() builds = builds + 1 end}
    G.RefreshUI = noop
    G.GetScanButtonState = function() return false, "扫描拍卖行" end
    G.SelectTab("wardrobe", true)
    assert(G.GetActiveTab() == "settings" and builds == 0)
    local switches = upvalue(G.Tabs.settings.Refresh, "switches")
    local function toggle(key)
        local sw = switches[key]
        sw.scripts.OnClick(sw)
    end
    local host = G.UI.MakePlayerModel(Frame("Frame"))
    G.UI.RefreshPlayerModel(host)
    assert(not host.preview)
    toggle("showPlayerModels")
    assert(host.preview and host.preview:IsShown() and not enabled)
    local model = host.preview
    toggle("showPlayerModels")
    assert(not model:IsShown() and host.hint:IsShown())
    toggle("wardrobeBeta")
    G.EnsureDefaults()
    assert(enabled and db.wardrobeBeta and not db.showPlayerModels)
    G.SelectTab("wardrobe", true)
    assert(G.GetActiveTab() == "wardrobe" and builds == 1)
    G.SelectTab("settings", true)
    toggle("wardrobeBeta")
    G.SelectTab("wardrobe", true)
    assert(not enabled and G.GetActiveTab() == "settings" and builds == 1)
    G.RefreshUI, G.GetScanButtonState = refreshUI, scanState
    print("PASS: settings independently gate lazy 3D models and the Beta tab on an existing character")
end

-- Keep high-frequency progress events off the data refresh path.
do
    local refresh,button,timeFn=G.RefreshUI,G.GetScanButtonState,GetTime
    G.RefreshUI=G.draw
    local status=upvalue(scanEvent,"SetStatus")
    local builds,draws,clock=0,0,20
    local build=G.BuildUnifiedShoppingList
    G.BuildUnifiedShoppingList=function(...) builds=builds+1;return build(...) end
    G.GetScanButtonState=function() return false,G.scanInProgress and "扫描中" or "扫描拍卖行" end
    function GetTime()return clock end
    local settings=G.Tabs.settings
    local draw=settings.Refresh
    settings.Refresh=function(...)draws=draws+1;return draw(...)end
    panel:Show()
    G.SelectTab("settings",true)
    builds,draws=0,0
    panel.scripts.OnShow(panel)
    assert(draws==1 and builds==1,"show the active page once")
    builds,draws=0,0
    G.scanInProgress=true
    for i=1,50 do
        clock=clock+0.11
        status("progress "..i,i/100,false)
    end
    assert(draws==0 and builds==0,"auction progress should only update the header and footer")
    assert(panel.scanBar:IsShown() and panel.summaryText.text:find("progress 50"))
    G.scanInProgress=false
    status(nil,0,true)
    assert(draws==1 and builds==1,"a finished scan must publish a fresh plan and page")
    assert(not panel.scanBar:IsShown())
    clock=clock+7
    panel.scripts.OnUpdate(panel,1)
    assert(draws==1 and builds==1)
    G.RefreshUI,G.GetScanButtonState,GetTime=refresh,button,timeFn
    settings.Refresh,G.BuildUnifiedShoppingList=draw,build
    print("PASS: opening, scan progress, completion and footer-only updates")
end
