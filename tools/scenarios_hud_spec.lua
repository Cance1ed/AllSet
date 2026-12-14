-- Lua 5.1. Exercise the HUD and the real All Set theme registry without a WoW client.
local noop=function() end
local Widget={}
local function widget(kind,parent)
    return setmetatable({kind=kind,parent=parent,scripts={},shown=true,events={},children={}}, {__index=Widget})
end
function CreateFrame(kind,name,parent)
    local w=widget(kind,parent)
    if parent then table.insert(parent.children,w) end
    if name then _G[name]=w end
    return w
end
function Widget:SetScript(name,cb) self.scripts[name]=cb end
function Widget:HookScript(name,cb)
    local old=self.scripts[name]
    self.scripts[name]=function(...) if old then old(...) end; cb(...) end
end
function Widget:fire(name,...) return assert(self.scripts[name],name)(self,...) end
function Widget:SetShown(shown)
    self.shown=shown
    if not shown and self.scripts.OnHide then self:fire("OnHide") end
end
function Widget:Show() self:SetShown(true) end
function Widget:Hide() self:SetShown(false) end
function Widget:IsShown() return self.shown end
function Widget:SetEnabled(v) self.disabled=not v end
function Widget:IsEnabled() return not self.disabled end
function Widget:SetSize(w,h) self.w,self.h=w,h end
function Widget:GetWidth() return self.w end
function Widget:GetHeight() return self.h end
function Widget:GetCenter() return self.x,self.y end
function Widget:SetPoint(side,other,at,x,y)
    self.point=side
    if at=="BOTTOMLEFT" and other==UIParent then self.x,self.y=x,y end
end
function Widget:SetTexture(id) self.texture=id end
function Widget:SetColorTexture(...) self.color={...} end
function Widget:SetText(t) self.text=t end
function Widget:GetUnboundedStringWidth() return #self.text*4 end
function Widget:RegisterEvent(e) self.events[e]=true end
function Widget:UnregisterAllEvents() self.events={} end
function Widget:GetFrameLevel() return 1 end
function Widget:IsMouseOver() return self.over end
function Widget:StartMoving() self.moving=true end
function Widget:StopMovingOrSizing() self.moving=nil end
function Widget:CreateTexture() return widget("Texture",self) end
Widget.CreateFontString=Widget.CreateTexture
Widget.CreateAnimationGroup=Widget.CreateTexture
Widget.CreateAnimation=Widget.CreateTexture
function CreateFont() return widget("Font") end
function Widget:IsOwned(owner) return self.owner==owner end
function Widget:SetOwner(owner) self.owner=owner end
for name in ("SetAllPoints SetWidth SetHeight SetMovable SetClampedToScreen EnableMouse EnableMouseWheel "..
    "SetFrameStrata SetDrawLayer SetFrameLevel RegisterForClicks RegisterForDrag SetFont SetFontObject SetTextColor "..
    "SetShadowColor SetShadowOffset SetWordWrap SetJustifyH SetVertexColor SetTexCoord SetAlpha SetBlendMode "..
    "SetFromAlpha SetToAlpha SetDuration ClearAllPoints SetHorizTile SetVertTile SetUserPlaced SetDesaturated "..
    "IsPlaying AddLine"):gmatch("%S+") do Widget[name]=noop end

UIParent=widget("Frame")
function Widget:SetAlpha(a) self.alpha=a end
function Widget:EnableMouse(value) self.mouse=value end
UIParent:SetSize(1300,760)
GameTooltip=widget("Tooltip")
local db,enabled,combat={},false,false
local state={scene="亡灵",name="方案 1",icon=987,auto=false,busy=false,entries={}}
for i=1,9 do
    state.entries[i]={key="set"..i,name="方案 "..i,icon=100+i,detail="特攻",active=i==1}
end
local chosen,opened
local S={DB=function() return db end, HUDState=function() return state end,
    SelectOutfit=function(key) chosen=key end, OpenPanel=function() opened=true end,
    SetAutomatic=function(auto) state.auto=auto end}
AllSetCore={Scenarios=S,IsModuleEnabled=function(key) assert(key=="scenarios") return enabled end}
function InCombatLockdown() return combat end
AllSetDB,AllSetGlobalDB={},{}
assert(loadfile("UIKit.lua"))("AllSet",AllSetCore)
dofile("AllSet_Scenarios/HUD.lua")
S.RefreshHUD()
assert(not AllSetSceneHUD)
enabled=true
S.RefreshHUD()
local h=assert(AllSetSceneHUD)
assert(h:IsShown() and h.icon.texture==987 and h.scene.text=="亡灵" and h.mode.text=="手动")
assert(not h.popup:IsShown())
do
    local lookups,enemy=0,"亡灵"
    S.SceneContext=function() lookups=lookups+1;return enemy end
    S.UpdateHUDScene=function(s,name) s.scene=name;s.icon=name=="亡灵" and 987 or 654 end
    combat=true
    for i=1,40 do S.RefreshCombatTarget() end
    enemy="恶魔"
    h:fire("OnUpdate",0.016)
    assert(lookups==1 and h.scene.text==enemy and h.icon.texture==654 and not h.scripts.OnUpdate)
    enemy="亡灵"
    S.RefreshCombatTarget()
    h:fire("OnUpdate",0.016)
    assert(lookups==2 and h.scene.text==enemy and h.icon.texture==987 and not h.scripts.OnUpdate)
    combat=false
end
h:fire("OnEnter")
assert(h.popup:IsShown() and h.popup.rows[1].label.text=="方案 1")
state.rideTags={mount=true,desert=true}
function S.RideSpeed()return 219 end
function S.RideStatus(tags)
    assert(tags.desert)
    return {actual=219,normal=179,fast=219,bonus=19,missing=7,need="玫瑰",gift=true,remaining=3660,justice=0}
end
S.RefreshHUD()
assert(h.speed:IsShown() and h.speed.text=="219.0%")
local sampler=h.scripts.OnUpdate
S.RefreshCombatTarget()
h:fire("OnUpdate",0.016)
assert(h.scripts.OnUpdate==sampler and h.speed:IsShown(),"target refresh must return control to the speed display")
local lines=h.popup.speedLines
assert(lines[1].text:find("+19%",1,true) and lines[1].text:find("179%%") and lines[1].text:find("219%%"))
assert(lines[2].text:find("玫瑰") and lines[3].text:find("1小时"))
function S.RideSpeed()return nil end
h:fire("OnUpdate",0.25)
assert(h.speed.text=="移速未测")
state.rideTags=nil
S.RefreshHUD()
assert(not h.speed:IsShown() and not lines[1]:IsShown() and not h.scripts.OnUpdate)
h.popup.over=true
h.popup:fire("OnUpdate",0.5)
assert(h.popup:IsShown(),"popup must remain clickable while moving onto a child")
local function click(row)
    row:fire("OnMouseDown","LeftButton")
    row:fire("OnClick","LeftButton")
end
click(h.popup.rows[2])
assert(chosen=="set2" and not h.popup:IsShown())

-- Dragging to the bottom right stores an unclipped relative anchor across resolutions.
local p,b=h.popup,h.grip
b:fire("OnEnter")
assert(GameTooltip.owner==b and GameTooltip.shown)
b:fire("OnDragStart")
assert(h.moving and not GameTooltip.shown and not p:IsShown())
h.x,h.y=1248,38
b:fire("OnDragStop")
assert(not h.moving and db.hud.x==0.96 and db.hud.y==0.05)
UIParent:SetSize(1000,700)
h:fire("OnEvent","DISPLAY_SIZE_CHANGED")
assert(h.x==960 and h.y==35)
h:fire("OnEnter")
assert(p.point=="TOPRIGHT")
p.over=false
p:fire("OnUpdate",0.14)
assert(p:IsShown())
p:fire("OnUpdate",0.16)
assert(not p:IsShown())
b:fire("OnClick","RightButton")
assert(p:IsShown() and p.rows[2].active:IsShown() and not p.rows[3]:IsShown())
h:fire("OnEnter")
click(p.rows[1])
S.RefreshHUD()
assert(state.auto and h.auto:IsShown() and not h.manual:IsShown() and h.mode.text=="自动")
b:fire("OnClick","RightButton")
click(p.rows[2])
S.RefreshHUD()
assert(not state.auto and not h.auto:IsShown() and h.manual:IsShown())

-- Never apply the wrong row after a scene change or a scroll between press and release.
h:fire("OnEnter")
chosen=nil
p.rows[2]:fire("OnMouseDown")
p:fire("OnMouseWheel",-1)
p.rows[2]:fire("OnClick")
assert(not chosen and p.rows[2].label.text=="方案 8")
assert(not p.rows[4]:IsShown() and p.count.text=="2 / 2")
p.prev:fire("OnClick")
assert(p.count.text=="1 / 2")
p.next:fire("OnClick")
combat=true
h:fire("OnEvent","PLAYER_REGEN_DISABLED")
click(p.rows[2])
assert(not chosen and p.hint.text:find("战斗中"))
combat,state.busy=false,true
h:fire("OnEvent","PLAYER_REGEN_ENABLED")
click(p.rows[2])
assert(not chosen and p.hint.text:find("正在换装"))
state.busy=false
S.RefreshHUD()
click(p.rows[2])
assert(chosen=="set8")

-- Keep the icon and open menu synchronized with the actual three core skins.
state.entries={}
state.scene,state.icon="骑乘中",900
S.RefreshHUD()
assert(h.icon.texture==900 and h.scene.text=="骑乘中")
state.scene="黑石深渊暗炉城北门"
S.RefreshHUD()
assert(h:GetHeight()>61,"long scene labels must not be clipped to a single short line")
state.scene="骑乘中"
h:fire("OnEnter")
assert(h.scene.text=="骑乘中" and h:GetHeight()==61)
assert(p:IsShown() and not p.rows[1]:IsShown() and p.hint.text:find("保存"))
for _,theme in ipairs({"blizz_classic","blizz_modern","glass"}) do
    AllSetCore.UI.SetTheme(theme)
    assert(h.bg.color[1]==AllSetCore.UI.P.pop[1] and p.bg.color[2]==AllSetCore.UI.P.pop[2])
end
h:fire("OnClick")
assert(opened and not p:IsShown())
h:fire("OnEnter")
enabled=false
S.RefreshHUD()
assert(not h:IsShown() and not p:IsShown() and not next(h.events))
enabled=true
S.RefreshHUD()
assert(h:IsShown() and not p:IsShown() and #UIParent.children==1)

-- The real saved-outfit reader only exposes enabled outfits and matches worn GUIDs.
local worn="hatA"
db.groups={}
db.outfits={
    savedA={label="亡灵套",kind="special",enabled=true,icon=42,items={[1]={guid="hatA"}}},
    savedB={label="骑速套",kind="mount",enabled=true,icon=43,items={[1]={guid="hatB"}}},
    savedC={label="已停用",kind="custom",icon=44,enabled=false,items={[1]={guid="hatA"}}},
}
S.Tags={undead="亡灵"}
S.Context=function() return {group=1,tags={undead=true}} end
S.Busy=function() return false end
ItemLocation={CreateFromEquipmentSlot=function(_,slot) return slot end}
C_Item={GetItemGUID=function(slot) assert(slot==1); return worn end}
dofile("AllSet_Scenarios/Outfits.lua")
assert(#S.HUDState().entries==0)
db.features={special=true}
assert(#S.HUDState().entries==1 and S.HUDState().entries[1].key=="savedA")
db.features.mount=true
S.RefreshHUD()
h:fire("OnEnter")
assert(h.scene.text=="亡灵" and h.icon.texture==42 and not p.rows[3]:IsShown())
worn="hatB"
S.RefreshHUD()
assert(h.icon.texture==43 and p.rows[1].active:IsShown() and not p.rows[2].active:IsShown())
p:fire("OnUpdate",0.3)
h.x,h.y=450,350
S.ShowSwapNotice({outfitKey="savedA",automatic=true},2)
local notice=h.notice
assert(notice:IsShown() and notice.point=="TOP" and notice.mouse==false and notice.icon.texture==42)
assert(notice.name.text=="亡灵套" and notice.title.text:find("2 件") and notice.alpha==1)
h:fire("OnEnter")
assert(p:IsShown() and notice.point=="TOPRIGHT")
p:fire("OnUpdate",0.5)
assert(not p:IsShown() and notice.point=="TOP")
for _,theme in ipairs({"blizz_classic","blizz_modern","glass"}) do
    AllSetCore.UI.SetTheme(theme)
    assert(notice.bg.color[1]==AllSetCore.UI.P.pop[1])
end
notice:fire("OnUpdate",1)
S.RefreshHUD()
assert(notice.alpha==1)
notice:fire("OnUpdate",1.1)
assert(notice.alpha<1 and notice.alpha>0)
S.ShowSwapNotice({restore=true},1)
assert(h.notice==notice and notice.alpha==1 and notice.title.text:find("还原") and notice.title.text:find("1 件"))
S.ShowSwapNotice({restore=true,activeDefense=true},1)
assert(notice.name.text:find("主动防御") and notice.title.text:find("还原"))
notice:fire("OnUpdate",3)
assert(not notice:IsShown() and h:IsShown())
h.y=34
S.ShowSwapNotice({outfitKey="savedB"},1)
assert(notice.point=="BOTTOM" and notice.name.text=="骑速套")
enabled=false
S.RefreshHUD()
assert(not h:IsShown() and not notice:IsShown())
enabled=true
S.RefreshHUD()
assert(not notice:IsShown())
print("PASS: scene HUD, hover, drag, mode, pagination, stale click, combat, skins and disable")
