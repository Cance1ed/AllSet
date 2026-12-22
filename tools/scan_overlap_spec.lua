-- A sliced quick scan that started before a newer native full scan must
-- not overwrite the newer catalog after the native scan finishes.
dofile("tools/auction_gear_spec.lua")
local G, frame = AllSetCore, CreateFrame()
local timers, now = {}, 50000
C_Timer = {After=function(_, fn) timers[#timers+1]=fn end}
function time() return now end
function InCombatLockdown() return false end
C_AuctionHouse.GetNumReplicateItems=function() return 1 end
local info=C_AuctionHouse.GetReplicateItemInfo
C_AuctionHouse.GetReplicateItemInfo=function() return info(1) end
C_AuctionHouse.GetReplicateItemLink=function() return select(2,C_Item.GetItemInfo(14553)) end
local function item()
    for _,v in pairs(AllSetGlobalDB.items) do if v.id==14553 then return v end end
end
local rows={}
for i=1,9000 do
    rows[i]={itemKey={itemID=14553,itemSuffix=0,itemLevel=0},minPrice=10,totalQuantity=1}
end
frame:ReceiveEvent("DONE",rows)
assert(#timers==1,"expected a pending sliced quick import")
now=now+2000
frame.event(frame,"REPLICATE_ITEM_LIST_UPDATE")
assert(G.scanInProgress)
table.remove(timers,1)()
table.remove(timers,1)()
assert(AllSetGlobalDB.fullGearScannedAt==now and item().price==123456,
    "newer native scan should have published")
local n=0
while #timers>0 do
    n=n+1; assert(n<500); table.remove(timers,1)()
end
assert(item().price==123456 and item().qty==1 and AllSetGlobalDB.browseScannedAt==now
    and AllSetGlobalDB.browsePrices[14553].price==123456,
    "obsolete quick scan overwrote newer native catalog")
assert(not G.scanInProgress)
print("PASS: obsolete sliced quick scan cannot overwrite newer native catalog")
