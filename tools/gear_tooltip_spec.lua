-- Load the real dual comparison controller against a delayed item cache.
local function noop() end
local G={UI={HEX={up="ff0aff00",dim="ff999999"},Money=tostring,ColoredItemName=function(it)return it.name end},
    slots={[10]="脚部"},inventorySlots={[10]=8},equipped={}}
SlashCmdList={}
UIParent={GetWidth=function()return 1920 end,GetHeight=function()return 1080 end,GetEffectiveScale=function()return 1 end}
GameTooltip={Hide=noop}
function GetCursorPosition()return 456,581 end
function GetTime()return 10 end
local events,queue,asked,ready={},{},{},{}
C_Timer={After=function(_,fn)queue[#queue+1]=fn end}
local function flush()
    local q=queue;queue={}
    for _,fn in ipairs(q) do fn() end
end
local function notify(id)
    ready[id]=true
    for _,ev in ipairs({"GET_ITEM_INFO_RECEIVED","ITEM_DATA_LOAD_RESULT"}) do
        if events[ev] then events[ev].cb(events[ev],ev,id,true) end
    end
    flush()
end
local worn="item:204:75"
function GetInventoryItemLink()return worn end
function GetInventoryItemID()return worn and tonumber(worn:match("item:(%d+)")) end
C_Item={IsItemDataCachedByID=function(id)return ready[id] or false end,
    RequestLoadItemDataByID=function(id)asked[id]=(asked[id] or 0)+1 end}
function CreateFrame(kind,name)
    local f={lines={},draws=0}
    if name then _G[name]=f;_G[name.."TextLeft1"]={GetText=function()return f.lines[1] end} end
    function f:GetName()return name end
    function f:SetScript(k,v) if k=="OnEvent" then self.cb=v end end
    function f:RegisterEvent(e) events[e]=self end
    function f:UnregisterAllEvents() events={} end
    function f:SetOwner(o) self.owner=o end
    function f:IsOwned(o)return self.owner==o end
    function f:ClearLines() self.lines={} end
    function f:NumLines() return #self.lines end
    function f:SetText(t) self.lines={t} end
    function f:SetHyperlink(link)
        self.draws=self.draws+1
        local id=tonumber(link:match("item:(%d+)"))
        self.lines={ready[id] and ("已就绪 "..link) or "|cffff0000正在获取物品信息|r"}
    end
    function f:SetInventoryItem() self:SetHyperlink(worn) end
    function f:AddLine(t)self.lines[#self.lines+1]=t end
    f.AddDoubleLine=f.AddLine
    function f:Show() self.shown=true end
    function f:Hide() self.shown=false end
    function f:IsShown() return self.shown end
    function f:GetWidth()return 230 end
    function f:GetHeight()return 105 end
    f.ClearAllPoints,f.SetPoint=noop,noop
    return f
end
assert(loadfile("Window.lua"))("AllSet",G)
local item={id=101,name="候选长靴",link="item:101:0:0:0:0:0:271",price=3800,stats={STAMINA=10}}
local eq={id=204,name="身上长靴",link=worn,score=20}
G.equipped[10]=eq
local row={item=item,slotIndex=10,score=28,pct=40}
local owner={_cand=row,IsVisible=function()return true end,IsMouseOver=function()return true end}
G.ShowDualTooltips(owner,item,10,row)
local l,r=AllSetAuctionTip,AllSetEquippedTip
assert(asked[101]==1 and asked[204]==1,"request both uncached items")
assert(l.lines[1]:find(item.name) and r.lines[1]:find(eq.name),"use the scanned item name while loading")
notify(101);notify(204)
assert(l.lines[1]=="已就绪 "..item.link and r.lines[1]=="已就绪 "..worn)
assert(#r.lines==3,"no duplicated comparison footer")
assert(asked[101]==1 and asked[204]==1)
local n=l.draws
flush();notify(101);assert(l.draws==n)
ready[101]=false
G.ShowDualTooltips(owner,item,10,row)
G.HideAllTooltips()
notify(101)
assert(not l.shown and not r.shown,"never reopen after leaving")
ready[101]=false
G.ShowDualTooltips(owner,item,10,row)
owner._cand={item={id=222},slotIndex=10}
notify(101)
assert(not l.shown and not r.shown,"discard callbacks for a recycled row")
owner._cand=row
worn="item:319:82"
ready[319]=true
G.ShowDualTooltips(owner,item,10,row)
assert(r.lines[1]=="已就绪 "..worn,"equipped slot changed")
worn=nil
G.ShowDualTooltips(owner,item,10,row)
assert(r.lines[2]:find("未装备"))
print("PASS: cold auction links, equipped links, row recycling, hover cancellation")
local cold={id=333,link="item:333:0:0:0:0:0:107",name="随机词缀长靴",quality=2}
owner._cand={item=cold,slotIndex=10,score=32}
G.ShowDualTooltips(owner,cold,10,owner._cand)
assert(l.lines[1]==cold.name)
local previous=l.draws
for _=1,12 do flush() end
assert(l.draws==previous+5 and not next(events) and asked[333]==1,"retry budget is bounded")
G.ShowDualTooltips(owner,cold,10,owner._cand)
assert(asked[333]==1,"do not repeatedly request an unavailable item")
ready[333]=true
flush()
assert(l.lines[1]=="已就绪 "..cold.link,"resolve late hyperlinks even without completion events")
local sync={id=444,link="item:444:0:0:0:0:0:777",name="同步缓存",quality=3}
owner._cand={item=sync,slotIndex=10}
C_Item.RequestLoadItemDataByID=function(id) notify(id) end
G.ShowDualTooltips(owner,sync,10,owner._cand)
flush()
assert(l.lines[1]=="已就绪 "..sync.link,"synchronous load notifications must not recurse")
G.HideAllTooltips()
