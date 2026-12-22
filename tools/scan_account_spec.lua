-- Scans must keep player choices, notice talent changes and never read a
-- large batch in one frame. Reuses the mock client of auction_gear_spec.
dofile("tools/auction_gear_spec.lua")
local G, frame = AllSetCore, CreateFrame()
local timers, now = {}, 100000
C_Timer = {After=function(_, fn) timers[#timers+1]=fn end}
function time() return now end
function InCombatLockdown() return false end
local function drain(each)
    local n=0
    while #timers>0 do
        n=n+1
        assert(n<500)
        table.remove(timers,1)()
        if each then each() end
    end
    return n
end
local function fullScan()
    now=now+2000
    frame.event(frame,"REPLICATE_ITEM_LIST_UPDATE")
    assert(G.scanInProgress)
end
local function account()
    return {items={}, uiTheme="glass", customRaidPacks={{key="custom_1",name="常规"}},
        raidPackMods={a={added={[1]=true}}}, raidPackChoices={a={flask="price"}}}
end
local function assertChoices(db)
    assert(AllSetGlobalDB==db and db.uiTheme=="glass" and db.customRaidPacks[1].name=="常规"
        and db.raidPackMods.a.added[1] and db.raidPackChoices.a.flask=="price","a scan erased player choices")
end

local db=account()
AllSetGlobalDB=db
fullScan()
drain()
assertChoices(db)
assert(next(db.items) and db.fullGearScannedAt==now and not G.scanInProgress)

-- The legacy per-character catalog moves into the same table.
local legacy
for _,item in pairs(db.items) do if item.id==14553 then legacy=item end end
db=account()
AllSetGlobalDB=db
AllSetDB.items={[legacy.link]={link=legacy.link,price=5,qty=1}}
AllSetDB.scanned=77
frame.event(frame,"PLAYER_LOGIN")
drain()
assertChoices(db)
assert(next(db.items) and db.scanned==77 and not AllSetDB.items)
print("PASS: custom raid packs, plan edits and theme survive full scans and catalog migration")

-- Talent changes must reach the ranking even while a scan is running.
local invalidated, prepared = 0, 0
local invalidate=G.InvalidateSpecCache
G.InvalidateSpecCache=function() invalidated=invalidated+1; invalidate() end
G.RankSupplies,G.RefreshUI=function() end,function() end
G.RefreshPrepData=function() prepared=prepared+1 end
G.FlushPendingPrep()
invalidated=0
fullScan()
frame.event(frame,"PLAYER_TALENT_UPDATE")
drain()
assert(invalidated==1,"talent change lost during a scan")
-- A bag change during a scan that never completes is refreshed afterwards.
AllSetWindow={IsShown=function() return true end}
fullScan()
frame.event(frame,"BAG_UPDATE_DELAYED")
prepared=0
frame.event(frame,"AUCTION_HOUSE_CLOSED")
assert(not G.scanInProgress)
drain()
assert(prepared==1,"bag change lost after an aborted scan")
AllSetWindow=nil
print("PASS: talent and bag changes during completed and aborted scans")

-- Missing links: bounded work per frame, one load request per item and pass.
local total, reads, requests, most = 9000, 0, 0, 0
local info=C_AuctionHouse.GetReplicateItemInfo
C_AuctionHouse.GetNumReplicateItems=function() return total end
C_AuctionHouse.GetReplicateItemInfo=function(i) reads=reads+1; return info(i%3) end
C_AuctionHouse.GetReplicateItemLink=function() end
C_Item.RequestLoadItemDataByID=function() requests=requests+1 end
fullScan()
drain(function() most=math.max(most,reads); reads=0 end)
assert(most<=4000,"one frame read "..most.." rows")
assert(requests==3*4,"expected one request per item and pass, got "..requests)
assert(AllSetGlobalDB.missing==total and not G.scanInProgress)

-- The fast scan is read in slices too, and only the newest result is kept.
local calls=0
local instant=C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant=function(id) calls=calls+1; return instant(id) end
G.IsModuleEnabled=function() return false end
local function rows(count, price)
    local out={}
    for i=1,count do out[i]={itemKey={itemID=14553,itemSuffix=0,itemLevel=0},minPrice=price,totalQuantity=1} end
    return out
end
G.Rank=function() end
frame:ReceiveEvent("DONE",rows(9000,10))
assert(calls<=4000 and #timers==1,"fast scan was read in one frame")
frame:ReceiveEvent("DONE",rows(5,20))
drain()
assert(AllSetGlobalDB.browsePrices[14553].price==20 and AllSetGlobalDB.browsePrices[14553].qty==5)
assertChoices(db)
print("PASS: bounded link recovery and fast scan import")
