-- Test secure bindings and hover/click behavior using the real display and catalog.
local B,frames,after,stock={},{},{},{}
local combat,hidden=false,false
local function noop() end
local methods={}
local mt={__index=function(_,k)
    if methods[k] then return methods[k] end
    if k:match("^Set") or k:match("^Enable") or k:match("^Register") or k:match("^Clear") then return noop end
end}
function CreateFrame(_,name,parent,template)
    local f=setmetatable({parent=parent,template=template,attrs={},scripts={},visible=true},mt)
    if name then frames[name]=f end
    return f
end
function methods:CreateTexture() return CreateFrame() end
function methods:SetAttribute(k,v)
    assert(not combat and self.template=="SecureActionButtonTemplate","protected attribute write")
    self.attrs[k]=v
end
function methods:SetPoint(...) self.point={...} end
function methods:SetText(t) self.text=t end
function methods:SetColorTexture(...) self.color={...} end
function methods:SetScript(k,v) self.scripts[k]=v end
methods.HookScript=methods.SetScript
function methods:Show() assert(not combat or not self.template);self.visible=true end
function methods:Hide() assert(not combat or not self.template);self.visible=false end
function methods:SetShown(v) self.visible=v end
function methods:IsShown() return self.visible end
function methods:IsMouseOver() return self.over end
function methods:IsVisible() return self.visible and (not self.parent or self.parent:IsVisible()) end
function methods:fire(event,...) return self.scripts[event](self,...) end
function RegisterStateDriver(h,_,driver) h.driver=driver;h:Show() end
function InCombatLockdown() return combat end
function GetTime() return 100 end
function UnitClass() return "战士","WARRIOR" end
function UnitLevel() return 60 end
GameTooltip=CreateFrame()
function GameTooltip:AddLine(t) self.lines=(self.lines or "")..t end
UIParent=CreateFrame()
C_Timer={After=function(_,fn) after[#after+1]=fn end}
local function drain() local q=after;after={};for _,fn in ipairs(q) do fn() end end
C_Item={GetItemCount=function(id) return stock[id] or 0 end,GetItemIconByID=function(id) return id end}
local G={UI={MakeLabel=function() return CreateFrame() end,RegisterSurface=noop,Accent=function() return .5,.7,1 end}}
AllSetCore,AllSetDB=G,{}
assert(loadfile("Data_Prep.lua"))("AllSet",G)
for _,file in ipairs({"Catalog","Tracker","Display","QuickBar"}) do
    assert(loadfile("AllSet_Buffs/"..file..".lua"))("AllSet_Buffs",B)
end
B.SuppressConsumables=function() return hidden end
local cfg=B.DB()
local function item(key,id,n,items)
    local g=B.byKey[key]
    stock[id]=n
    return {key=key,item=id,count=n,items=items or g.items,group=g,slot=g.slot,label=g.label,state="missing",enabled=true}
end
local food=item("food",13928,4,{13928,13935})
local agi=item("agi",13452,3,{9187,13452})
local str=item("str",9206,5,{9206,13453})
local mh=item("coat16",18262,2,{3824,3829,18262,12404})
local oh=item("coat17",12404,6,{12404})
local flask=item("flask",13512,2)
local scroll=item("scroll3",10307,1)
local drink=item("drink",21151,2)
local extra=item("ember",12455,2)
local hp=item("quick13446",13446,2)
local shout={key="shout",group=B.byKey.shout,spell=25289,state="missing",label="战斗怒吼"}
local bag={key="sleepingBag",group=B.sleepingBag,item=B.sleepingBag.id,count=1,state="missing",stacks=0}
local tent={key="tent",group=B.tent,toy=B.tent.id,state="missing"}
stock[9187],stock[13935],stock[3824],stock[3829],stock[12217],stock[10308]=8,5,5,4,7,50
extra.state,hp.state,str.state,str.remaining="active","quick","soon",72
local visible={bag,tent,food,agi,str,mh,oh,flask,scroll,drink,extra,shout}
local rows={unpack(visible)}
rows[#rows+1]=hp
B.Render(rows,visible,false,false)
local main,deck=frames.AllSetBuffBar,frames.AllSetBuffCombat
assert(main.cells[3].attrs.item1=="item:13928" and main.cells[4].attrs.item1=="item:13452")
cfg.categoryBar=true
B.Render(rows,visible,false,false)
assert(visible[3]==food and main.cells[1].row==bag and main.cells[2].row==tent)
for i,k in ipairs({"elixir","flask","food","scroll","main","off","misc"}) do
    local c=main.cells[i+2]
    assert(c.row.categoryKey==k and not c.attrs.type1,k)
end
assert(main.cells[10].attrs.spell1==25289 and not main.cells[11]:IsShown())
cfg.always=true
assert(B.QuickBar.Group({extra,agi},cfg)[1]==extra,"keep active buffs when the user requests them")
cfg.always=nil
assert(deck.cells[1].attrs.item1=="item:13928" and deck.cells[deck.keys.quick13446].attrs.item1=="item:13446")
local elixir=main.cells[3]
elixir:fire("OnEnter")
local popup=assert(frames.AllSetBuffPopup)
assert(popup.parent==main and main.driver:find("combat") and popup:IsVisible() and popup.point[1]=="BOTTOM")
for i,id in ipairs({13452,9206,9187}) do
    local c=popup.cells[i]
    assert(c.attrs.item1=="item:"..id and c.attrs.type1=="item" and c.attrs.unit1=="player")
    assert(c.stock.text==tostring(stock[id]) and (not not c.row.recommended)==(i<3))
end
assert(not popup.cells[4])
elixir:fire("OnLeave")
popup.over=true
drain()
assert(popup:IsShown(),"hover may cross the gap")
local menu
B.Menu=function(_,r) menu=r end
popup.cells[3]:fire("OnClick","RightButton",false)
assert(menu==agi,"change the tracked row, not its temporary alternative")
popup.over=false
popup:fire("OnLeave")
drain()
assert(not popup:IsShown())
cfg.popOnClick=true
cfg.categoryOrder={"off","main","off","bad"}
B.Render(rows,visible,false,false)
local off,mainHand=main.cells[3],main.cells[4]
off:fire("OnEnter")
assert(not popup:IsShown())
for direction,point in pairs({UP="BOTTOM",DOWN="TOP",LEFT="RIGHT",RIGHT="LEFT"}) do
    cfg.popDirection=direction
    off:fire("OnClick","LeftButton",false)
    assert(popup:IsVisible() and popup.point[1]==point and popup.cells[1].attrs["target-slot1"]==17)
    off:fire("OnClick","LeftButton",false)
    assert(not popup:IsVisible())
end
mainHand:fire("OnClick","LeftButton",false)
assert(popup.cells[1].attrs["target-slot1"]==16 and popup.cells[2].attrs["target-slot1"]==16)
assert(not popup.cells[3]:IsShown() and not popup.cells[3].attrs.type1,"no proc oils or stale actions")
combat,main.visible=true,false -- secure state driver
B.Render(rows,visible,true,false)
assert(not popup:IsVisible())
popup.cells[1]:fire("OnLeave")
mainHand:fire("OnClick","LeftButton",false)
drain()
combat,main.visible=false,true
B.Render(rows,visible,false,false)
assert(not popup:IsShown(),"do not restore an old menu after combat")
hidden=true
B.Render(rows,{shout},false,false)
assert(deck.keys.shout and not deck.keys.quick13446 and not deck.keys.food)
hidden=false
flask.conflict,flask.infoOnly,flask.state=17626,true,"conflict"
B.Render({flask},{flask},false,false)
local c=main.cells[1]
assert(not c.attrs.type1 and not deck.keys.flask and c.timer.text=="!")
c:fire("OnClick","LeftButton",false)
assert(not popup:IsShown())
food.state,food.progressEnd="eating",110
B.Render({food,extra},{food,extra},false,false)
assert(c.row==food and not c.attrs.type1 and not main.cells[2]:IsShown())
mh=item("coat16",3824,2,{3824,3829})
mh.manual=true
B.Render({mh},{mh},false,false)
c:fire("OnClick","LeftButton",false)
assert(popup.cells[1].attrs.item1=="item:3824" and not popup.cells[2]:IsShown())
B.HideBars()
assert(not popup:IsShown() and not popup.cells[1].attrs.type1)

-- Changes during lockdown can cover an existing binding, but must not
-- rebuild it. Unknown aura fallbacks also respect the current scene.
cfg.categoryBar=false
flask.conflict,flask.infoOnly,flask.state=nil,nil,"missing"
agi.state="missing"
rows={flask,agi,shout,hp}
B.Render(rows,{flask,agi,shout},false,false)
local potion=deck.cells[deck.keys.quick13446]
local bottle=deck.cells[deck.keys.flask]
combat,hidden=true,true
agi.state="unknown"
B.Render(rows,{shout},true,false,{agi=true})
assert(potion.cover:IsShown() and bottle.cover:IsShown() and not deck.cells[deck.keys.shout].cover:IsShown())
assert(not frames.AllSetBuffAlerts:IsShown(),"suppressed consumables must not reappear through unknown aura fallback")
hidden=false
flask.conflict,flask.infoOnly,flask.state=17626,true,"conflict"
B.Render(rows,{shout,flask},true,false,{agi=true})
assert(not potion.cover:IsShown() and bottle.cover:IsShown() and bottle.attrs.item1=="item:13512")
assert(frames.AllSetBuffAlerts.cells[1].timer.text=="!","combat conflict is read-only")
combat=false
cfg.categoryBar=true
agi.state="missing"
B.Render({agi},{agi},false,false)
c:fire("OnClick","LeftButton",false)
assert(popup:IsShown() and popup.cells[2].attrs.item1=="item:9187")
stock[9187]=0
B.Render({agi},{agi},false,false)
assert(not popup:IsShown() and not popup.cells[2].attrs.type1,"a bag change may not swap actions under the cursor")
stock[13452],agi.count=0,0
B.Render({agi},{agi},false,false)
c:fire("OnClick","LeftButton",false)
assert(not popup:IsShown() and not c.attrs.type1)
assert(c.stock.text=="0","out-of-stock reminders remain visible when the planner allows them")
local rogue=item("poison16",8928,2)
local custom={custom=1,key="custom1",group={category="自定义"},item=13452,count=0,state="missing"}
local disabled=item("int",9179,1)
disabled.enabled=false
local grouped=B.QuickBar.Group({disabled,rogue,custom,shout},cfg)
assert(#grouped==3 and grouped[1]==rogue and grouped[2]==custom and grouped[3]==shout)
cfg.categoryBar=nil
B.Render({flask},{flask},false,false)
assert(c.timer.text=="!" and not c.attrs.type1 and not deck.keys.flask)
flask.conflict,flask.infoOnly,flask.state=nil,nil,"missing"
B.Render({flask},{flask},false,false)
assert(c.attrs.item1=="item:13512")
flask.conflict,flask.infoOnly,flask.state=17626,true,"conflict"
B.Render({flask},{flask},false,false)
assert(not c.attrs.type1,"remove a stale binding even if the caller reused a row")

-- The normal header represents both unavailable items. Unknown combat
-- status must retain both read-only reminders, in the original order.
cfg.categoryBar=true
str.count,stock[9206]=0,0
B.Render({agi,str},{agi,str},false,false)
assert(not main.cells[2]:IsShown())
local unknownA={key=agi.key,item=agi.item,count=0,group=agi.group,state="unknown"}
local unknownS={key=str.key,item=str.item,count=0,group=str.group,state="unknown"}
combat=true
B.Render({unknownA,unknownS},{},true,false,{agi=true,str=true})
local alerts=frames.AllSetBuffAlerts
assert(alerts.cells[1].row==unknownA and alerts.cells[2].row==unknownS)
