local group,db=1,{groups={},outfits={},features={mount=true,special=true}}
local ctx={tags={},group=1,zone="暴风城",profileID="1/rogue",profile={pins={}},floor=0}
local G={inventorySlots={1,13},shortSlots={"头部","饰品"},IsModuleEnabled=function()return true end}
AllSetCore=G
local live={}
function GetInventoryItemID(_,s) return live[s] and live[s].id end
ItemLocation={CreateFromEquipmentSlot=function(_,s)return live[s] end}
C_Item={GetItemGUID=function(v) return v.guid end}
local S={slotIndex={[1]=1,[13]=2},Tags={mount="野外骑乘",undead="亡灵"},
    DB=function() return db end,Group=function()return group end,Context=function()return ctx end,
    Originals=function()return {} end,Busy=function()return false end,Score=function()return 0 end,
    Eligible=function()return true end,Queue=function()end,Notify=function()end}
G.Scenarios=S
function InCombatLockdown()return false end
dofile("AllSet_Scenarios/Planner.lua")
dofile("AllSet_Scenarios/Talents.lua")
dofile("AllSet_Scenarios/Outfits.lua")
local a={guid="A",id=99,slot=1,name="帽子"}
local b={guid="B",id=101,bag=0,index=1,name="替换"}
local inv={worn={[1]=a},byGuid={A=a,B=b},ctx=ctx,owned={}}
live=inv.worn
db.groups[1]=assert(S.CaptureGroup(inv))
assert(#S.HUDState().entries==1)
assert(S.EditSaved("group:1","主天赋",4321,true))
local t=S.HUDState()
assert(#t.entries==1 and t.entries[1].detail=="天赋换装" and t.entries[1].active)
assert(S.EditSaved("group:1","主天赋",4321,false))
assert(#S.HUDState().entries==0 and not S.GroupPlan(inv))
assert(S.EditSaved("group:1","主天赋",4321,true))
assert(S.HUDState().icon==4321)
local key=S.SaveOutfit(inv,nil,"打本",593,true)
assert(key and #S.HUDState().entries==2)
assert(S.EditSaved(key,"另一套",594,false) and #S.HUDState().entries==1)
assert(not S.SavedPlan(inv,key))
assert(S.EditSaved(key,"另一套",594,true))
assert(S.SavedPlan(inv,key).count==0)
assert(S.RemoveSaved(key) and #S.HUDState().entries==1)
ctx.tags.undead=true
local special=S.SaveOutfit(inv,{changes={[1]=b},blocked={}},"亡灵套",123,true,"undead")
assert(special)
S.SetPreferred(ctx,special)
local pins,chosen=S.Preferred(ctx)
assert(chosen==special and pins[1]==b.guid)
ctx.tags.mount=true
assert(not S.Preferred(ctx))
ctx.tags.mount=nil
assert(S.EditSaved(special,"亡灵套",123,false))
assert(not S.Preferred(ctx) and not S.SavedPlan(inv,special))
assert(S.EditSaved(special,"亡灵套",123,true))
ctx.tags.undead=nil
assert(S.SavedPlan(inv,special).warnings[1]:find("未触发"))
local opened
function G.IsModuleEnabled()return true end
function S.Scan()return inv end
function S.OpenPanel()opened=true end
function S.PreviewSaved(k) assert(opened and k==special)end
function S.Run()error("unsafe HUD plan")end
S.SelectOutfit(special)
assert(opened)

-- Equipment Manager controls a binding's icon even if an older version saved
-- a different local icon. The display label never changes the identity check.
local set={id=0,name="角色方案",icon=321}
local reads=0
C_EquipmentSet={
    GetEquipmentSetInfo=function(id)
        assert(id==0)
        reads=reads+1
        return set.name,set.icon,set.id,true,1,1,0,0
    end,
    GetItemIDs=function()return {[1]=99} end,
    GetIgnoredSlots=function()return {} end,
}
assert(S.BindGroup(ctx,0,set.name))
local binding=db.groups[1]
assert(S.EditSaved("group:1","本地别名",987,true))
assert(binding.icon==321 and binding.label=="本地别名" and binding.name==set.name)
binding.icon=999
set.icon="Interface\\Icons\\INV_Helmet_01"
reads=0
local hud=S.HUDState()
assert(hud.icon==set.icon and hud.entries[1].icon==set.icon and hud.entries[1].active and reads==1)
assert(S.OutfitIcon(binding)==set.icon and S.OutfitIcon(S.Saved(special))==123)
local current=set.icon
set.id,set.icon=1,987
assert(S.OutfitIcon(binding)==current and not S.HUDState().entries[1].active)
set.id,set.name=0,"复用编号"
assert(S.OutfitIcon(binding)==current and not S.HUDState().entries[1].active)
C_EquipmentSet=nil
assert(S.EditSaved("group:1","改名",555,true) and binding.icon==current)
assert(S.OutfitList()[1].icon==current and not S.HUDState().entries[1].active)
print("scenarios_outfits_spec: ok")
