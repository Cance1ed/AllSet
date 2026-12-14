-- Exercise the live panel renderer by observing the same UI properties that
-- are painted onto the paper doll. No auction module is loaded.
local G={}
assert(loadfile("Gear.lua"))("AllSet",G)
local function noop()end
G.UI={LayoutPaperDollSlots=noop,RefreshPlayerModel=noop,
    QualityColor=function(q)return q,0,0 end,
    SetBorderColor=function(b,r,g,blue,a)b.border=r;b.borderAlpha=a end}
AllSetCore=G
function G.EmptyInvSlotTexture(s)return "empty"..s end
function GetInventoryItemTexture(_,s)if s==4 then return 2004 end end
function GetInventoryItemQuality(_,s)if s==4 then return 1 end end
function UnitLevel()return 60 end
function UnitClass()return "潜行者","ROGUE",4 end
dofile("AllSet_Scenarios/Context.lua")
dofile("AllSet_Scenarios/Planner.lua")
dofile("AllSet_Scenarios/ItemDisplay.lua")
dofile("AllSet_Scenarios/PaperDoll.lua")
local S=G.Scenarios
local function widget()
    return {
        SetText=function(self,text)self.text=text end, SetTextColor=noop, SetColorTexture=noop,
        SetTexture=function(self,icon)self.texture=icon end, SetAlpha=function(self,a)self.alpha=a end,
        SetDesaturated=function(self,v)self.dim=v end, SetShown=function(self,v)self.shown=v end,
        Hide=function(self)self.shown=false end,
    }
end
local f={overview={label=widget()},badge=widget(),legend=widget(),slots={}}
for i=1,19 do
    local b={_invSlot=i,icon=widget(),stBadge=widget(),chkBadge=widget(),selGlow=widget()}
    b.stBadge.bg,b.stBadge.txt=widget(),widget()
    f.slots[i]=b
end
local inv={ctx={tags={},class="ROGUE",spec={name="战斗",weights={ATTACK_POWER=1},role="melee"}},worn={}}
for _,slot in ipairs({1,8,10,13,14,15}) do
    inv.worn[slot]={id=slot+300,icon=1000+slot,quality=3}
end
local s=f.slots
local swap={id=600,icon=500,quality=4,guid="new",before=inv.worn[10]}
local p={changes={[10]=swap},count=1,blocked={},warnings={}}
S.PaintScenarioSlots(f,inv,p,"talent",10)
assert(s[1].border==3 and s[1].icon.texture==1001 and not s[1].icon.dim)
assert(s[4].border==1 and s[4].icon.texture==2004)
assert(s[10].border==3 and s[10].icon.texture==1010 and not s[10].scenePreview)
assert(s[10].selGlow.shown and s[10].stBadge.txt.text=="改" and s[10].stBadge.shown)
inv.worn[10]={id=226828,icon=984,quality=4,guid="darkmantle"}
S.PaintScenarioSlots(f,inv,p,"talent",10)
assert(s[10].icon.texture==984 and s[10].border==4 and not s[10].scenePreview)
assert(s[19].icon.dim and s[19].icon.texture=="empty19")

-- The wardrobe reflects the player's equipment, not the replacement texture.
-- A real swap in slot 14 must not light both slots when the row is for slot 13.
local carrot={id=11122,icon=705,quality=2,guid="carrot",before=inv.worn[14],data={kind="mount",tags={"mount"},value=3}}
local boot={id=7969,slot=8,data={enchant=464,tags={"mount"},kind="mount",value=4}}
local rose={id=274648,slot=13,data={tags={"mount","desert"},all=true,kind="mount",value=7}}
local forest={id=270275,slot=13,data={tags={"forest"},kind="attack",value=28}}
local riding={changes={[14]=carrot},count=1,blocked={},warnings={}}
f.guideRows={{id=11122,slot=13,item=carrot,data=carrot.data},boot,rose,forest}
S.PaintScenarioSlots(f,inv,riding,"mount",nil,"mount")
assert(s[14].icon.texture==1014 and not s[14].icon.dim and s[14].border==3)
assert(s[14].stBadge.shown and s[14].stBadge.txt.text=="★" and s[14].scenePreview==carrot)
assert(s[8].sceneGuideRow==boot and not s[8].icon.dim and s[8].stBadge.txt.text=="升")
assert(s[13].icon.dim and not s[13].stBadge.shown and s[13].icon.alpha==0.6)
assert(s[10].icon.dim and not s[10].selGlow.shown and not s[10].scenePreview)
assert(s[1].icon.dim and s[1].border==3 and s[1].borderAlpha<1)
inv.ctx.tags.desert=true
S.PaintScenarioSlots(f,inv,riding,"mount",nil,"mount")
assert(s[13].sceneGuideRow==rose and not s[13].icon.dim)
inv.worn[8].enhancement=boot.data
S.PaintScenarioSlots(f,inv,riding,"mount",nil,"mount")
assert(not s[8].sceneGuideRow and s[8].icon.dim)
f.guideRows={}
S.PaintScenarioSlots(f,inv,riding,"mount",nil,"mount")
assert(s[14].icon.dim and not s[14].scenePreview and not s[13].sceneGuideRow)
f.guideRows=nil
S.PaintScenarioSlots(f,inv,riding,"mount",nil,"mount")
assert(s[14].scenePreview==carrot and not s[14].icon.dim and s[13].icon.dim)

-- Special previews remain independent of the riding page while mounted.
-- A single forest trinket should only brighten the weaker slot. A class-
-- restricted piece, a non-matching effect or a plain BiS row is not a lead.
local none={changes={},count=0,blocked={},warnings={}}
local priest={id=100,slot=1,data={tags={"forest"},kind="attack",value=9,classMask=16}}
local plate={id=200,slot=10,data={tags={"forest"},kind="attack",value=17},world={class=4,subclass=4}}
inv.ctx.tags={mount=true,forest=true}
inv.worn[13].data={tags={"forest"},kind="attack",value=30}
f.guideRows={forest,boot,priest,plate,{id=123,slot=15}}
S.PaintScenarioSlots(f,inv,none,"special",13,nil)
assert(s[14].sceneGuideRow==forest and not s[14].icon.dim and not s[14].scenePreview)
assert(s[13].icon.dim and s[13].selGlow.shown and s[8].icon.dim)
assert(s[1].icon.dim and s[10].icon.dim and s[15].icon.dim)
S.PaintScenarioSlots(f,inv,none,"special",nil,"undead")
assert(s[14].icon.dim and not s[14].sceneGuideRow and f.badge.text=="无升级")
S.PaintScenarioSlots(f,inv,none,"saved",nil,nil)
assert(not s[13].icon.dim and s[13].borderAlpha==1 and not s[14].icon.dim)
assert(not s[14].stBadge.shown and not s[14].sceneGuideRow)

-- Use the shipped catalog and the same guide rows that feed the counter.
C_Item={}
dofile("AllSet_Scenarios/Catalog.lua")
dofile("AllSet_Scenarios/Guide.lua")
inv.ctx.tags={}
inv.worn,inv.owned,inv.byGuid={},{},{}
f.guideRows=S.Guide(inv,"mount","","match")
S.PaintScenarioSlots(f,inv,none,"mount",nil,"mount")
assert(s[8].sceneGuideRow.id==7969 and s[10].sceneGuideRow.id==273543)
assert(s[13].sceneGuideRow.id==11122 and not s[14].sceneGuideRow)
assert(not s[15].sceneGuideRow and s[1].icon.dim)
f.guideRows=S.Guide(inv,"forest","270275","match")
S.PaintScenarioSlots(f,inv,none,"special",nil,"forest")
assert(s[13].sceneGuideRow.id==270275 and s[14].icon.dim and s[8].icon.dim)
inv.worn[10]={id=287010,icon=1100,quality=3,data=S.Catalog[287010]}
f.guideRows=S.Guide(inv,"mount","","match")
S.PaintScenarioSlots(f,inv,none,"mount",nil,"mount")
assert(not s[10].sceneGuideRow,"an existing 5% riding bonus cannot be improved by a 2% enchant")
inv.ctx.tags.winter=true
S.PaintScenarioSlots(f,inv,none,"mount",nil,"mount")
assert(s[10].sceneGuideRow.id==284266,"winter's 6% gloves can improve 5%")
-- A caster reward already selected cannot make the melee choice an upgrade.
inv.owned[19812]={{guid="rune",slot=14}}
f.guideRows=S.Guide(inv,"undead","13209","match")
assert(#f.guideRows==1 and f.guideRows[1].status=="互斥")
S.PaintScenarioSlots(f,inv,none,"special",nil,"undead")
assert(not s[13].sceneGuideRow and not s[14].sceneGuideRow,"no upgrade marker for an exclusive reward")
inv.owned[19812]=nil
inv.ctx.spec.weights.SPELL_POWER=1
f.guideRows=S.Guide(inv,"undead","5213","match")
assert(#f.guideRows==2)
S.PaintScenarioSlots(f,inv,none,"special",nil,"undead")
assert(s[13].sceneGuideRow and not s[14].sceneGuideRow,"only one trinket slot for the Dawn choices")
assert(#S.Guide(inv,"undead","5213","goal")==1,"one Dawn target even with mixed stat weights")
f.guideRows=nil
riding.warnings={"需要确认"}
S.PaintScenarioSlots(f,inv,riding,"mount",nil,"mount")
assert(s[14].stBadge.txt.text=="换" and not f.badge.text:find("推荐"))
print("scenarios_doll_spec: ok")
