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

-- Results are ordered by when each scan read the market.
G.RefreshUI=function() end
local price=0
C_AuctionHouse.GetReplicateItemInfo=function()
    return "怜悯",nil,1,nil,nil,60,"REQ_LEVEL_ABBR",nil,nil,price,nil,nil,nil,"Seller","Seller-Realm",0,14553
end
local function drain()
    local count=0
    while #timers>0 do count=count+1; assert(count<500); table.remove(timers,1)() end
end
local function quick(count,cost)
    now=now+1
    local out={}
    for i=1,count do out[i]={itemKey={itemID=14553,itemSuffix=0,itemLevel=0},minPrice=cost,totalQuantity=1} end
    frame:ReceiveEvent("DONE",out)
end
local function full(cost)
    now,price=now+2000,cost
    frame.event(frame,"REPLICATE_ITEM_LIST_UPDATE")
    assert(G.scanInProgress)
end
local function expect(cost,why)
    local db=AllSetGlobalDB
    assert(item().price==cost and db.browsePrices[14553].price==cost,why..": "..tostring(item().price))
    assert(not G.scanInProgress,why..": scan left running")
end

quick(9000,400)
full(500)
frame.event(frame,"AUCTION_HOUSE_CLOSED")
drain()
expect(400,"an aborted full scan discarded a finished quick scan")

local getInfo=C_Item.GetItemInfo
for _,count in ipairs({5,9000}) do
    C_Item.GetItemInfo=function() end
    full(600)
    local fullAt=now
    table.remove(timers,1)()
    quick(count,700+count)
    assert(G.scanInProgress)
    C_Item.GetItemInfo=getInfo
    drain()
    expect(700+count,"an older full scan replaced newer quick prices")
    assert(AllSetGlobalDB.fullGearScannedAt==fullAt and AllSetGlobalDB.browseScannedAt==now)
end
full(800)
drain()
expect(800,"a later full scan must win again")

-- Auctionator reads the market from ScanStart, long before it hands over rows.
Auctionator={FullScan={Events={ScanStart="START",ScanComplete="ROWS",ScanFailed="FAILED"}},
    IncrementalScan={Events={ScanComplete="DONE"}},EventBus={Register=function() end}}
frame.event(frame,"PLAYER_LOGIN")
local function handOver(cost)
    frame:ReceiveEvent("ROWS",{{itemLink=select(2,getInfo(14553)),replicateInfo={"怜悯",nil,1,nil,nil,60,"REQ_LEVEL_ABBR",
        nil,nil,cost,nil,nil,nil,"Seller","Seller-Realm",0,14553}}})
end
now=now+2000
frame:ReceiveEvent("START")
quick(5,910)
handOver(900)
drain()
expect(910,"an older Auctionator scan replaced newer quick prices")
frame:ReceiveEvent("START")
quick(5,920)
frame:ReceiveEvent("FAILED")
drain()
expect(920,"a failed Auctionator scan discarded quick prices")
frame:ReceiveEvent("START")
handOver(930)
drain()
expect(930,"a later Auctionator scan must win")
print("PASS: overlapping scans keep the newest prices")
