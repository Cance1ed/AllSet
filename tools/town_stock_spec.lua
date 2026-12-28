-- Integrate the real plan aggregator, Auctionator entry point and town monitor.
dofile("tools/prep_plan_spec.lua")
local G,db,B={},{},{}
AllSetDB,AllSetGlobalDB=db,{}
local function load(file,name,t)assert(loadfile(file..".lua"))(name or "AllSet",t or G)end
local level,role,gear,zone=60,"PALADIN:holy","PALADIN:protection",1455
local counts,stored={[13444]=3,[13446]=4,[21177]=2,[13933]=11},{[13444]=2,[13446]=6,[21177]=3}
function UnitLevel()return level end
function UnitClass()return "骑士","PALADIN" end
function UnitName()return "王" end
function InCombatLockdown()return false end
function IsInInstance()return false,"none" end
C_Map={GetBestMapForUnit=function()return zone end}
C_Item={GetItemInfo=function(id)return "物品"..id,"item:"..id,2,1,1,nil,nil,nil,nil,id,nil,nil,nil,id==555 and 1 or 0 end,
    GetItemInfoInstant=function(id)return id,nil,nil,nil,id end,
    GetItemCount=function(id,bank)return (counts[id] or 0)+(bank and (stored[id] or 0) or 0) end}
Syndicator=nil
for _,file in ipairs({"Modules","Gear","Data_Prep","Prep","SupplyPlan","Scan","UIKit","Window","AuctionSuggestions"}) do load(file) end
G.EnsureDefaults()
G.EnsurePrepDB()
G.IsModuleEnabled=function(key)return key=="supply" end
G.DetectPrepSpecKey=function()return role end
G.GetActivePrepSpec=function()return {key=gear,class="PALADIN"} end
G.GetSupplyMarketPrice=function()return 500 end
G.prepEnchantSlots={}
G.RefreshUI=function()end
G.prepActivePack={key=gear.."/raid",entries={{id=13933,def={}}},meta={name="防骑"}}
G.PlayerBuffPack=function()error("buff presets must not populate checked supplies")end
G.SuggestLevelingSupplies=function()error("leveling recommendations are not checked supplies")end
load("AllSet_Supplies/Town","AllSet_Supplies",B)
local T=G.Town
assert(T and B.Town==T and not T.Enabled())
local c=T.Config()
local legacy={[13444]={min=1,target=110,custom=true,route="vendor"},[21177]={target=100,custom=true}}
c.enabled,c.follow,c.profiles=true,false,{[role.."/raid"]=legacy}
db.townOrders={[13444]={target=50},[21177]={target=90,vendor=true}}
local function find(rows,id)for _,r in ipairs(rows)do if r.id==id then return r end end end
local function plan()return G.BuildUnifiedShoppingList()end
local function suggestions()return G.BuildAuctionSuggestions(plan())end
local function rows()return T.Snapshot(plan())end
local function selectRaid(id,qty) db.prepRaidChecked[id],db.prepRaidQty[id]=true,qty end
assert(T.Enabled() and #rows()==0 and #plan().rows==0 and #suggestions()==0,"nothing checked")
assert(not next(db.prepRaidChecked) and not next(db.cart),"visiting must not select anything")
selectRaid(13444,10)
selectRaid(13446,10)
db.prepIncludeBank=true
local r=rows()
assert(#r==2 and r.low==2 and r.withdraw==2 and r.orders==1)
assert(r.byID[13444].buy==5 and r.byID[13444].take==2 and r.byID[13444].target==10)
assert(r.byID[13446].buy==0 and r.byID[13446].take==6)
assert(not r.byID[21177] and legacy[13444].target==110 and db.townOrders[13444].target==50)
assert(#suggestions()==1 and suggestions()[1].source=="清单" and suggestions()[1].needQty==5)
assert(#plan().buyable==1 and plan().totalCost==2500 and plan().supplyCount==2)
local requests
G.RunAuctionatorSearch=function(terms) requests=terms;return true end
assert(T.Search() and requests["物品13444"].quantity==5 and not requests["物品13446"])
c.storage=false
assert(rows().byID[13444].take==0 and rows().byID[13444].buy==7)
assert(T.Search(13444) and requests["物品13444"].quantity==7 and not requests["物品13446"])
assert(db.prepIncludeBank and plan().buyable[1].needQty==5,"town options do not rewrite cart settings")
c.storage=true
db.prepDeductOwned=false
assert(plan().buyable[1].needQty==10 and rows().byID[13444].buy==5,"inventory is deducted once")
db.prepDeductOwned=true
Syndicator={API={IsReady=function() return true end,GetCurrentCharacter=function()return "王-测试" end,
    GetInventoryInfoByItemID=function()return {characters={{character="王",realmNormalized="测试",bank=2,mail=3,bags=3}}}end}}
assert(rows().byID[13444].take==5 and rows().byID[13444].buy==2)
Syndicator=nil
counts[13444]=8
assert(rows().byID[13444].buy==0 and rows().byID[13444].take==2)
counts[13444]=10
assert(not rows().byID[13444].low)
counts[13444]=3
db.prepRaidQty[13444]=7
assert(rows().byID[13444].buy==2)
db.prepRaidChecked[13444]=nil
assert(not rows().byID[13444] and not find(plan().rows,13444),"uncheck removes legacy order too")
for _,id in ipairs({12217,3824,3829}) do
    assert(not rows().byID[id])
    selectRaid(id,7)
    assert(rows().byID[id].target==7,"explicit manual-only item")
    db.prepRaidChecked[id]=nil
end
db.cart["supply:27"]={id=13444,name="物品13444",kind="supply",slot=27,qty=8}
db.cart.gear={id=1234,name="装备",kind="gear",slot=4,qty=1}
db.cart.trade={id=13444,name="材料",kind="supply",slot=48,qty=2,tradeEnchant="测试"}
db.cart.material={id=777,name="材料",kind="supply",slot=49,qty=1,tradeEnchant="测试"}
assert(#rows()==2 and rows().byID[13444].target==8 and rows().byID[13444].buy==3,"exclude non-supply sources")
selectRaid(13444,2)
assert(#rows()==2 and rows().byID[13444].target==10 and rows().byID[13444].buy==5,"one row, one stock deduction")
db.cart["supply:27"]=nil
db.prepRaidQty[13444]=10
assert(rows().byID[13444].target==10)
db.cart["supply:25"]={id=21177,name="物品21177",kind="supply",slot=25,qty=20}
db.cart["supply:24"]={id=555,name="物品555",kind="supply",slot=24,qty=1}
assert(rows().byID[555].route=="self" and rows().byID[21177].vendor==15)
assert(#plan().vendors==1 and plan().vendors[1].id==21177 and find(plan().bop,555))
assert(not find(suggestions(),555) and not find(suggestions(),21177))
assert(plan().supplyCount==4 and #rows()==4)
assert(T.Search() and not requests["物品555"] and not requests["物品21177"])
T.Ignore(13444)
assert(not rows().byID[13444].low and rows().byID[13444].buy==0)
assert(db.prepRaidChecked[13444] and find(plan().rows,13444),"ignoring a reminder never edits the cart")
T.ClearIgnored()
assert(rows().byID[13444].buy==5)
G.ClearAllUnifiedSelections()
assert(#rows()==0 and #plan().rows==0)
selectRaid(13444,10)
assert(T.InCity())
zone=1411
assert(not T.InCity())
local notices,now=0,200
DEFAULT_CHAT_FRAME={AddMessage=function()notices=notices+1 end}
GetServerTime=function()return now end
c.chat,c.popup=true,false
local create,listener,events=CreateFrame,nil,{}
function CreateFrame(...)
    local f=create(...)
    listener=f
    f.RegisterEvent=function(_,event) events[event]=true end
    f.UnregisterAllEvents=function() events={} end
    return f
end
load("AllSet_Supplies/TownPanel","AllSet_Supplies",B)
CreateFrame=create
local function fire(event,...)
    assert(events[event],event)
    listener.scripts.OnEvent(listener,event,...)
end
T.Apply()
assert(notices==0)
zone=1455
local combat=true
InCombatLockdown=function() return combat end
T.CheckCity()
assert(notices==0)
combat=false
T.CheckCity()
T.CheckCity()
assert(notices==1)
T.Ignore(13444)
zone=1411
T.CheckCity()
assert(rows().byID[13444].buy==5)
zone=1455
T.CheckCity()
assert(notices==1)
now=500
zone=1411
T.CheckCity()
zone=1455
T.CheckCity()
assert(notices==2)
c.enabled=false
T.Apply()
T.CheckCity()
assert(notices==2 and not next(events))
c.lastNotice=nil
c.popup,c.chat,c.enabled=true,false,true
T.Apply()
assert(T.notice and T.notice:IsShown())
local f=T.notice
assert(f.rows[1].need.text=="取2 · 买5")
assert(T.Advice({low=true,take=3,shortage=15,route="vendor"})=="取3 · 商人15")
assert(T.Advice({low=true,take=0,shortage=1,route="self"})=="自备1")
assert(T.Advice({low=true,take=2,shortage=1,pending=true})=="取2 · 读取中")
db.prepRaidQty[13444]=7
T.RefreshNotice()
assert(f.rows[1].need.text=="取2 · 买2")
db.prepRaidChecked[13444]=nil
T.RefreshNotice()
assert(not f:IsShown(),"unchecking the last item closes the notice")
selectRaid(13444,10)
local function returnToCity()
    zone=1411;fire("ZONE_CHANGED_NEW_AREA")
    now=now+180
    zone=1455;fire("ZONE_CHANGED_NEW_AREA")
end
returnToCity()
assert(f:IsShown())
counts[13444]=8
fire("BAG_UPDATE_DELAYED")
assert(f.rows[1].need.text=="取2" and notices==2)
combat=true;fire("PLAYER_REGEN_DISABLED")
assert(not f:IsShown())
combat=false;fire("PLAYER_REGEN_ENABLED")
assert(f:IsShown() and notices==2,"resuming after combat is not a second arrival")
f.close.scripts.OnClick(f.close)
T.CheckCity()
T.RefreshNotice()
fire("BAG_UPDATE_DELAYED")
fire("ZONE_CHANGED_INDOORS")
assert(not f:IsShown(),"a dismissed popup must stay dismissed")
local opened
G.OpenTownSupplies=function() opened="supply" end
G.ToggleWindow=function(tab) opened=tab end
G.SelectTab=function(tab) opened="selected:"..tab end
AllSetWindow=nil
returnToCity()
f.open.scripts.OnClick(f.open)
assert(not f:IsShown() and opened=="supply")
returnToCity()
f.cart.scripts.OnClick(f.cart)
assert(not f:IsShown() and opened=="cart")
AllSetWindow={IsShown=function()return true end}
returnToCity()
f.cart.scripts.OnClick(f.cart)
assert(opened=="selected:cart" and #plan().rows==1 and db.prepRaidQty[13444]==10 and not next(db.cart))
returnToCity()
counts[13444]=10
fire("BAG_UPDATE_DELAYED")
assert(not f:IsShown(),"meeting the target closes the popup")
counts[13444]=3
returnToCity()
assert(f:IsShown())
local callbacks={}
C_Timer.After=function(_,fn) callbacks[#callbacks+1]=fn end
fire("MAIL_INBOX_UPDATE")
fire("PLAYERBANKSLOTS_CHANGED")
fire("BAG_UPDATE_DELAYED")
assert(#callbacks==1,"coalesce inventory updates")
f:Hide()
callbacks[1]()
assert(not f:IsShown(),"a queued inventory event must not reopen a dismissed popup")
zone=1411
T.CheckCity()
zone,now=1455,now+180
fire("ZONE_CHANGED_NEW_AREA")
assert(#callbacks==2)
G.IsModuleEnabled=function()return false end
T.Apply()
callbacks[2]()
assert(not f:IsShown() and not next(events),"turning off supplies unbinds all town events")
print("PASS: town gap, banking, vendor, shopping priority, deduplication")
