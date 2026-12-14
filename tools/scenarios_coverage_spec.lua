local S={slotIndex={[1]=1,[5]=2,[11]=3,[12]=4,[13]=5,[14]=6,[15]=7}}
AllSetCore={Scenarios=S,inventorySlots={1,5,11,12,13,14,15}}
dofile("AllSet_Scenarios/Guide.lua")
S.Catalog={
    [100]={slot=1,tags={"forest","undead"}},
    [101]={slot=1,tags={"forest"}},
    [102]={slot=5,tags={"forest"}},
    [103]={slot=13,tags={"forest"}},
    [104]={slot=13,tags={"forest"}},
    [105]={slot=15,tags={"forest"},classMask=1},
    [106]={slot=11,tags={"forest","mount"}},
    [107]={slot=15,tags={"undead"},enchant=107},
}
S.discovered={[102]={slot=5,tags={"forest"}},[213]={slot=15,tags={"fire"}}}
S.JournalEffects=function()return {[998]={slot=5,tags={"undead"}}} end
local ctx={class="ROGUE",tags={forest=true,undead=true}}
local inv={ctx=ctx,owned={
 [100]={{guid="a",slot=1}},[101]={{guid="b",bag=0}},[103]={{guid="c",slot=14}},
 [106]={{guid="r",bag=0}},[202]={{guid="d",bag=0,indices={7},data={tags={"lava"}}}},
}}
local res=S.SlotCoverage(inv)
assert(res.forest.have==2 and res.forest.total==4,"head, chest, two trinkets")
assert(res.undead.have==1 and res.undead.total==2)
assert(res.mount.have==1 and res.mount.total==1)
assert(res.fire.have==0 and res.fire.total==1)
assert(res.lava.have==1 and res.lava.total==1)
assert(res.current.have==2 and res.current.total==4)
inv.owned[104]={{guid="e",bag=2}}
assert(S.SlotCoverage(inv).forest.have==3)
inv.owned[103][1].unique,inv.owned[104][1].unique="same","same"
assert(S.SlotCoverage(inv).forest.have==2)
S.Catalog={
    [13209]={slot=13,tags={"undead"},uniqueGroup="黎明饰品"},
    [19812]={slot=13,tags={"undead"},uniqueGroup="黎明饰品"},
}
inv.owned={[13209]={{guid="seal"}},[19812]={{guid="rune"}}}
local paired=S.SlotCoverage(inv).undead.slots[13]
assert(paired.total==1 and paired.have==1,"one slot for mutually exclusive choices")
S.Catalog[13544]={slot=13,tags={"undead"}}
inv.owned[13544]={{guid="other"}}
paired=S.SlotCoverage(inv).undead.slots[13]
assert(paired.total==2 and paired.have==2,"another compatible trinket still counts")
print("scenarios_coverage_spec: ok")
