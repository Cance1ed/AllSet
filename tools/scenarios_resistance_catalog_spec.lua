-- Replay the priest report without a journal, cached item tooltips or a BiS addon.
local G={UI={}}
AllSetCore,AllSetDB=G,{}
assert(loadfile("Gear.lua"))("AllSet",G)
function UnitClass()return "牧师","PRIEST",5 end
function UnitLevel()return 60 end
function GetHitModifier()return 0 end
function GetCombatRatingBonus()return 0 end
function GetCombatRating()return 0 end
CR_HIT_MELEE=6
C_Item={}
local noop=function()end
G.UI.LayoutPaperDollSlots=noop
G.UI.RefreshPlayerModel=noop
G.UI.QualityColor=function()return 1,1,1 end
G.UI.SetBorderColor=noop
function G.EmptyInvSlotTexture()return 1 end
function GetInventoryItemTexture()return 1 end
for _,name in ipairs({"Context","Catalog","RaidSources","ResistanceItems","Resistance","Inventory","Planner","Guide","ItemDisplay","PaperDoll"}) do
    dofile("AllSet_Scenarios/"..name..".lua")
end
local S=G.Scenarios
local ctx={class="PRIEST",spec=G.GEAR_SPEC_BY_KEY["PRIEST:holy"],floor=0,tags={},mode="heal",profile={pins={}}}
local neck={id=16309,name="龙火护符",guid="one",indices={S.slotIndex[2]},stats={FIRE_RESISTANCE=15},hit=0,bag=0,index=1,reqLevel=50}
local inv={ctx=ctx,worn={},owned={[16309]={neck}},bags={neck},byGuid={one=neck}}
function S.Score()return 0 end
local function view(focus,q,filter)return S.Guide(inv,focus,q or "",filter or "match") end
local function widget()
    return {SetText=function(s,t)s.text=t end,SetTexture=noop,SetAlpha=noop,SetColorTexture=noop,
        SetDesaturated=function(s,v)s.grey=v end,SetTextColor=noop,Hide=noop,SetShown=function(s,b)s.shown=b end}
end
local f={overview={label=widget()},badge=widget(),legend=widget(),slots={}}
for i=1,19 do
    local b={_invSlot=i,icon=widget(),selGlow=widget(),chkBadge=widget(),stBadge=widget()}
    b.stBadge.txt,b.stBadge.bg=widget(),widget()
    f.slots[i]=b
end
local total
local sources,encounters={},0
for _,tag in ipairs(S.ResistOrder) do
    for _,scene in ipairs(S.Resistances[tag].scenes) do
        assert(scene[1] and scene[2] and scene[3] and type(scene[4])=="number" and scene[4]>0)
        sources[scene[1]]=true
        encounters=encounters+1
    end
end
assert(encounters>=72 and sources["黑石深渊"] and sources["奥卡兹监狱"] and sources["深穴"] and sources["黑喉要塞"])
for _,floor in ipairs({0,8,17.5}) do
    ctx.floor=floor
    local rows=view("resFire")
    local ids,slots={},{}
    for _,r in ipairs(rows) do
        assert(not ids[r.id] and r.data.value>0 and r.name:find("[\228-\233]"),r.id)
        assert(not (r.data.classID==4 and r.data.subClassID>=2 and r.data.subClassID<=6),"wrong armor for priest")
        ids[r.id],slots[r.slot]=r,true
    end
    assert(#rows>=35 and (not total or total==#rows),"must not depend on hit threshold")
    total=#rows
    for _,slot in ipairs({1,2,3,8,9,10,11,13,15,17}) do assert(slots[slot],"missing slot "..slot) end
    assert(ids[11808].data.value==15 and ids[22268].data.value==15 and ids[12929].data.value==7)
    assert(ids[16309].item==neck and ids[16309].data.value==15 and ids[18406].data.value==25)
    assert(ids[12344] and ids[17001] and ids[11811] and ids[14134] and ids[16979])
    assert(#view("resFire","","owned")==1 and #view("resFire","","missing")==total-1)
    local p=S.Plan(inv,"resFire")
    assert(p.count==1 and p.afterResist==15 and p.changes[2].guid=="one")
    f.guideRows=rows
    S.PaintScenarioSlots(f,inv,p,"resistance",nil,"resFire")
    assert(f.slots[2].stBadge.txt.text=="★")
    for _,slot in ipairs({1,3,8,9,10,11,12,13,14,15})do
        assert(not f.slots[slot].icon.grey and f.slots[slot].stBadge.txt.text=="升","unlit slot "..slot)
    end
    assert(ids[16980].data.value==24 and ids[18398].data.metadata.rewardGroup==ids[18399].data.metadata.rewardGroup)
    assert(f.slots[11].sceneGuideRow.data.metadata.rewardGroup~=f.slots[12].sceneGuideRow.data.metadata.rewardGroup)
    print("PRIEST:holy",floor,#rows,S.SlotCoverage(inv,true).resFire.total,p.count,p.afterResist)
end
assert(#view("resFire","晋升印章")==1 and #view("resFrost","12344")==1 and #view("resShadow","12344")==0)
assert(#view("resFire","黑石深渊")>0 and #view("resFire","裁缝")>0)
for _,tag in ipairs(S.ResistOrder)do assert(#view(tag)>3,tag) end
NaowhForever={Journal={ItemStats={[22268]={12,51},[119999]={12,51}}}}
assert(#view("resFire","22268")==1)
local unknown=view("resFire","119999")[1]
assert(unknown and not unknown.data.value and not unknown.item)
local copy={id=22268,name="龙人能量徽章",guid="cold",indices={S.slotIndex[13]},stats={},incomplete=true,noTip=true,reqLevel=58,hit=0}
inv.owned[22268]={copy}
inv.bags[2]=copy
local check=view("resFire","22268")
assert(#check==1 and check[1].item==copy and check[1].data.pending and not check[1].data.value)
assert(S.Plan(inv,"resFire").count==1,"an unresolved lead must not equip")
copy.incomplete,copy.noTip,copy.stats.FIRE_RESISTANCE=false,false,19
check=view("resFire","22268")
assert(#check==1 and check[1].item==copy and check[1].data.value==19,"prefer the actual item")
assert(S.Plan(inv,"resFire").afterResist==34)
do
    local n=0
    for _,spec in ipairs(G.GEAR_SPECS) do
        local classId=({WARRIOR=1,PALADIN=2,HUNTER=3,ROGUE=4,PRIEST=5,SHAMAN=7,MAGE=8,WARLOCK=9,DRUID=11})[spec.class]
        UnitClass=function()return spec.class,spec.class,classId end
        ctx.class,ctx.spec=spec.class,spec
        inv.owned,inv.bags,inv.byGuid={},{},{}
        for _,tag in ipairs(S.ResistOrder) do
            local rows=view(tag)
            assert(#rows>4 and S.Plan(inv,tag).count==0,spec.key..tag)
            local used={}
            for _,row in ipairs(rows) do
                local meta=row.data.metadata
                assert(not used[row.id])
                used[row.id]=true
                if meta then
                    assert(row.data.value==meta[tag] and meta[tag]>0)
                    assert(not meta.classMask or math.floor(meta.classMask/2^(classId-1))%2==1)
                end
            end
        end
        n=n+1
    end
    assert(n==28)
end
print("PASS: offline resistance catalog, real priest, source search, paired slots, hit independence and client priority")
