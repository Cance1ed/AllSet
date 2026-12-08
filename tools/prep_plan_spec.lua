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
function UnitClass() return "潜行者", "ROGUE" end
function UnitLevel() return 60 end
function time() return 123 end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function GetInventoryItemLink() end
function GetInventoryItemID() end
C_Item = {}
G.UI = {}
for _, file in ipairs({"Gear", "Data_Prep", "Prep", "SupplyPlan", "Scan", "Window"}) do loadAddon(file) end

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
G.DetectPlayerMeleeWeaponKinds = function() return true, false end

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
    local spec = "PALADIN:retribution"
    local picks = db.raidPlanPicks[spec .. "/raid"]
    prices[12820], prices[246948] = 100, 200
    local p = plan(spec, "raid")
    assert(#p.bySlot.firewater == 2 and p.bySlot.firewater[1].members[1].id == 12820)
    assert(p.bySlot.firewater[1].current and p.bySlot.firewater[1].automatic)
    assert(#p.bySlot.stone == 1 and p.bySlot.stone[1].members[1].id == 12404)
    picks.firewater = "winterfall" -- fixed choice saved before deduplication
    p = plan(spec, "raid")
    assert(p.bySlot.firewater[1].current and not p.bySlot.firewater[1].automatic)
    prices[246948] = 50
    p = plan(spec, "raid")
    assert(p.bySlot.firewater[2].key == "winterfall" and p.bySlot.firewater[2].current)
    picks.firewater = "auto" -- saved automatic choice follows changes in price
    p = plan(spec, "raid")
    assert(p.bySlot.firewater[1].members[1].id == 246948 and p.bySlot.firewater[1].current)
    local detect = G.DetectPlayerMeleeWeaponKinds
    G.DetectPlayerMeleeWeaponKinds = function() return true, true end
    local stones = plan(spec, "raid").bySlot.stone
    assert(#stones == 3 and #stones[1].members == 2 and #stones[2].members == 1 and #stones[3].members == 1)
    G.DetectPlayerMeleeWeaponKinds = detect
    prices[12820], prices[246948], picks.firewater = nil, nil, nil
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
local rows = G.GetFilteredCandidates(0, "腰")
assert(#rows == 1 and rows[1].item == belt and not G.lists)
assert(#G.GetFilteredCandidates(8, "") == 2 and G.lists)
assert(G.chosen[11] == ring and G.chosen[12] == ring and G.slotCost[12] == 200)
db.onlyUpgrades = false
assert(G.GetFilteredCandidates(0, "head")[1].retained)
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
function methods:SetSize(w,h) self.width,self.height=w,h end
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
loadAddon("UIKit"); loadAddon("Window"); loadAddon("Tab_Enchants"); loadAddon("Tab_Gear"); loadAddon("Tab_Supplies")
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
click(gear.slotRows[8])
assert(gear.back.label.text == "返回总览" and gear.rows[2]._cand and gear.rows[2]._cand.slotIndex==8)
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
G.SelectRaidPack(G.GetActiveRaidPackKey())
assert(not next(db.prepRaidChecked), "previewing a recommended pack must not fill the cart")
do
    local key,group=next(G.RAID_CHOICE_GROUPS)
    G.SetRaidPackGroupChoice(nil,key,group.options[1].key)
    assert(not next(db.prepRaidChecked))
    G.ResetOrDeleteActiveRaidPack()
    assert(not next(db.prepRaidChecked))
end
local first=sup.rows[1]._entry
click(sup.rows[1].buyBtn)
assert(sup.headSubBtn.label.text=="返回总览" and sup.rows[1]._entry.planRow.slot==first.planRow.slot)
click(sup.rows[1])
click(sup.headSubBtn)
assert(sup.rows[1]._entry.checked)
click(sup.catBtns[4]); click(sup.catBtns[4])
assert(sup.headSubBtn.label.text=="查看清单")
click(sup.packBtn); assert(sup.packBar.shown)
spage.scripts.OnShow(spage); assert(not sup.packBar.shown)
click(sup.presetDung); assert(db.raidScene=="dungeon" and sup.headSubBtn.label.text=="查看清单")
-- Holy paladin's five-player supplies are all on the raid list, at different quantities.
plan("PALADIN:holy","raid")
db.prepRaidChecked = {}
G.RefreshRaidSupplies()
G.Tabs.supply.Refresh()
G.Tabs.supply.CheckPlan()
local raidCount = G.prepRaidStats.checked
click(sup.presetDung)
assert(raidCount > 5 and G.prepRaidStats.checked == raidCount)
assert(sup.ovBtn.badge.text == "五人本已选 5/5" and sup.mainSub.text:find(sup.ovBtn.badge.text, 1, true))
assert(sup.packBtn.sub.text == "管理套餐")
local smaller = sup.rows[1]._entry
assert(smaller.checked and smaller.desc:find("清单", 1, true))
assert(sup.catBtns[smaller.purpose].chkBadge.shown)
assert(db.prepRaidQty[smaller.id] > G.RaidPlanQty(smaller.members[1]))
edit(sup.rows[1].quantity, "14")
assert(db.prepRaidQty[smaller.id] == 14 and sup.rows[1]._entry.targetQty == 14)
click(sup.rows[1])
assert(sup.headSubBtn.label.text == "查看清单")
assert(not sup.catBtns[smaller.purpose].chkBadge.shown and sup.catBtns[smaller.purpose].stBadge.shown)
assert(sup.ovBtn.badge.text == "五人本已选 4/5" and sup.mainSub.text:find(sup.ovBtn.badge.text, 1, true))
click(sup.catBtns[smaller.purpose], "RightButton")
assert(sup.catBtns[smaller.purpose].chkBadge.shown and not sup.catBtns[smaller.purpose].stBadge.shown)
C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.RequestLoadItemDataByID = noop, noop, noop
G.RankSupplies = rankLevel
G.RankSupplies()
click(sup.btnModeLevel)
assert(sup.headSubBtn.label.text=="查看清单" and not sup.catBtns[10].shown)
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
    local cand = {ench={kind="enchant", reagents={{id=250943,count=2}}}, spell=101,
        rank=1, name="测试附魔", stats="", cost=2000, hasPrice=true, icon=1}
    local slot = {key="head", index=1, slotName="头部", slotShort="头", status="missing",
        candidates={cand}, selected=cand, enchantable=true}
    G.prepEnchantSlots, G.prepEnchantByKey = {slot}, {head=slot}
    G.RefreshEnchantAudit = function()
        slot.checked = db.prepEnchantChecked.head == true
        G.prepEnchantStats = {ok=0, alt=0, missing=1, checked=slot.checked and 1 or 0}
    end
    G.RefreshEnchantAudit()
    function UnitName() return "测试" end
    local ench = build(G.Tabs.enchant)
    checkNativeSlots(ench.pdSlots)
    local first = ench.rows[1]
    edit(first.quantity, "4")
    assert(not slot.checked)
    click(first)
    assert(slot.checked and first._mode == "overview" and first.line2.text:find("×8", 1, true))
    local needs = G.BuildUnifiedShoppingList().buyable
    assert(#needs == 1 and needs[1].totalQty == 8 and needs[1].needQty == 5)
    click(first.actBtn)
    assert(first._mode == "detail" and first.quantity:GetText() == "4")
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
    local save,toast=G.SavePrepAuctionatorList,G.Toast
    local message
    G.Toast=function(s) message=s end
    G.SavePrepAuctionatorList=function() return false,"保存失败" end
    assert(not G.ExecuteUnifiedBuy() and message=="保存失败")
    G.SavePrepAuctionatorList,G.Toast=save,toast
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
    loadAddon("Tab_Settings")
    local enabled, builds = false, 0
    G.Wardrobe = {ApplyEnabled = function() enabled = AllSetDB.wardrobeBeta end}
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
    print("PASS: settings independently gate lazy 3D models and the Beta tab on an existing character")
end
