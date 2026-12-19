-- Exercise the real incremental scan listener and the normal gear page without external item lists.
local G, frame, timers = {}, {}, {}
AllSetCore = G
local function noop() end
function frame:RegisterEvent() end
function frame:SetScript(_, fn) self.event = fn end
function CreateFrame() return frame end
function UnitClass() return "圣骑士", "PALADIN" end
function UnitLevel() return 60 end
function GetInventoryItemLink(_,slot)
    if slot==1 then return "|Hitem:252561|h[生命头冠]|h" end
    if slot==6 then return "|Hitem:14553|h[怜悯]|h" end
end
function time() return 12345 end
function GetTime() return 23 end
function strtrim(s) return s:match("^%s*(.-)%s*$") end
C_Timer = {After=function(_,f) timers[#timers+1]=f end}
local function drain()
    local n=0
    while #timers>0 do n=n+1;assert(n<100);table.remove(timers,1)() end
end
local gear = {
    [252561]={"生命头冠","HEAD",2},[14553]={"怜悯","WAIST",2},
    [279262]={"常青之盾","SHIELD",6},[279248]={"灌注圣契","RELIC",7},
    [88]={"绑定装备","WAIST",2},[89]={"护腕","WRIST",2},[90]={"旧披风","CLOAK",1},
    [91]={"护肩","SHOULDER",2},[92]={"护手","HAND",2},
}
local function idOf(value) return tonumber(value) or tonumber(value:match("item:(%d+)")) end
local cold = {}
C_Item = {}
function C_Item.GetItemInfoInstant(value)
    local id=idOf(value)
    local g=gear[id]
    return id,nil,nil,"INVTYPE_"..g[2],456,4,g[3]
end
function C_Item.GetItemNameByID(id) if not cold[id] then return gear[idOf(id)][1] end end
function C_Item.GetItemInfo(value)
    local id=idOf(value)
    if cold[id] then return end
    local g=gear[id]
    return g[1],"|Hitem:"..id.."|h["..g[1].."]|h",4,65,60,nil,nil,1,"INVTYPE_"..g[2],456,0,4,g[3],id==88 and 1 or 2
end
function C_Item.GetItemStats(link) if idOf(link)==279248 then return {} end return {ITEM_MOD_INTELLECT_SHORT=20} end
function C_Item.RequestLoadItemDataByID(id) assert(cold[id]) end
C_AuctionHouse={GetItemKeyInfo=function(key)
    if not cold[key.itemID] then return {itemName=key.name or gear[key.itemID][1]} end
end}
Auctionator={IncrementalScan={Events={ScanComplete="DONE"}},EventBus={Register=noop}}
for _,file in ipairs({"Gear","Scan","AllSet_Gear/Ranking"}) do assert(loadfile(file..".lua"))("AllSet",G) end
G.EnsureDefaults, G.StartModules = noop,noop
G.GetAuctionFeatureBlock=function() if not Auctionator then return "missing Auctionator" end end
G.IsModuleEnabled=function() return true end
G.Rank=function() G.RankGear(true) end
AllSetDB={gearSpecKey="PALADIN:holy",previewLevel=60,onlyUpgrades=true}
AllSetGlobalDB={items={},fullGearScannedAt=500}
frame.event(frame,"PLAYER_LOGIN")
local function offer(id,qty,price,suffix,name,level)
    return {itemKey={itemID=id,itemSuffix=suffix or 0,itemLevel=level or 0,name=name},minPrice=price or 4000,totalQuantity=qty or 1}
end
local rows={offer(252561,2),offer(14553,5),offer(279262,10,2399800),offer(279248,9,1866666),
    offer(88),offer(89,1,500,43),offer(90,1,600,0,"治疗之旧披风"),offer(91,1,700,0,nil,45),
    offer(92),offer(92,1,2000,99,"法力之护手")}
local function scan(data) frame:ReceiveEvent("DONE",data) end
local function entry(id) for _,it in pairs(AllSetGlobalDB.items) do if it.id==id then return it end end end
cold[279262]=true
scan(rows)
table.remove(timers,1)()
assert(not entry(279262))
cold[279262]=nil
drain()
assert(entry(279262) and entry(279262).price==2399800 and entry(279262).qty==10,"new shield missing from fast scan")
assert(G.chosen[16] and G.chosen[16].id==279262,"shield must reach normal scored recommendations")
assert(entry(279248) and entry(279248).qty==9,"no attribute data must not drop a listed relic")
assert(not G.chosen[17],"no stat gain can be inferred from an effect")
local function find(slot, text, id)
    local matches = G.GetFilteredCandidates(slot, text)
    for _,row in ipairs(matches) do if row.item.id==id then return row end end
end
assert(not find(17,"",279248))
assert(find(0,"灌注",279248).unscored and find(0,"279248",279248).slotIndex==17)
assert(find(0,"生命头冠",252561) and find(0,"怜悯",14553))
assert(not find(0,"",252561) and not find(0,"",14553) and AllSetDB.onlyUpgrades)
assert(find(0,"常青",279262) and find(16,"",279262))
AllSetDB.maxItemGold=200
G.Rank()
assert(not find(0,"常青",279262) and find(0,"灌注",279248))
AllSetDB.maxItemGold=0
AllSetDB.onlyUpgrades=false
G.Rank()
assert(find(17,"",279248) and find(8,"",14553))
AllSetDB.onlyUpgrades=true
for i=88,92 do assert(not entry(i),"unsafe item or variant "..i) end
scan(rows);drain()
assert(entry(14553).qty==5 and entry(279262).qty==10 and AllSetGlobalDB.fullGearScannedAt==500)
AllSetGlobalDB.items={}
cold[279262]=true
scan({offer(279262)})
scan({offer(14553)})
cold[279262]=nil
drain()
assert(not entry(279262) and entry(14553),"outdated completion modified the next snapshot")
print("PASS: incremental gear enrichment, cold cache, variants and superseded offers")

-- Rebuild the catalog through Blizzard's native full scan, with no other add-on loaded.
Auctionator=nil
AuctionHouseFrame={IsShown=function() return true end}
function UnitName() return "Player" end
function GetNormalizedRealmName() return "Realm" end
local nativeRows={252561,14553,279262,279248,88}
local requested=false
C_AuctionHouse.ReplicateItems=function() requested=true end
C_AuctionHouse.GetNumReplicateItems=function() return requested and #nativeRows or 0 end
C_AuctionHouse.GetReplicateItemInfo=function(idx)
    local id=nativeRows[idx+1]
    return gear[id][1],nil,1,nil,nil,60,"REQ_LEVEL_ABBR",nil,nil,123456,nil,nil,nil,"Seller","Seller-Realm",0,id
end
local late=true
C_AuctionHouse.GetReplicateItemLink=function(idx)
    local id=nativeRows[idx+1]
    if id==279262 and late then late=false; return nil end
    return select(2,C_Item.GetItemInfo(id))
end
function C_Item.GetItemStats(link)
    if idOf(link)==279248 then return nil end
    return {ITEM_MOD_INTELLECT_SHORT=20}
end
function C_Item.RequestLoadItemDataByID() end
AllSetGlobalDB={items={}}
AllSetDB.auctionSearchEnabled=false
assert(not G.StartScan() and not requested,"respect the disabled auction preference")
AllSetDB.auctionSearchEnabled=true
assert(G.StartScan() and requested,"native full auction updates must work independently")
frame.event(frame,"REPLICATE_ITEM_LIST_UPDATE")
drain()
for _,id in ipairs({252561,14553,279262,279248}) do
    assert(find(0,tostring(id),id) and entry(id).qty==1 and AllSetGlobalDB.browsePrices[id].qty==1,"native listing "..id)
end
assert(not G.chosen[17] and not entry(88))
print("PASS: standalone auction data, delayed links, equipped alternatives, unscored effects and normal filters")
