-- After an equipment change the open candidate lists are reused. The result
-- must match a complete ranking for every spec, armor scale and weapon setup.
local G, class, level, worn = {}, "PALADIN", 60, {}
AllSetCore = G
function UnitClass() return class, class end
function UnitLevel() return level end
function GetInventoryItemLink(_, slot) return worn[slot] and worn[slot].link end
function strtrim(s) return s end
local byLink = {}
C_Item = {
    GetItemInfoInstant=function(link) local it=byLink[link]; return it.id,nil,nil,"INVTYPE_"..it.loc,1,it.classID,it.subClassID end,
    GetItemInfo=function(link) return byLink[link].name,link,3,50,1 end,
    GetItemStats=function(link) return byLink[link].stats end,
}
for _,file in ipairs({"Gear","AllSet_Gear/Ranking"}) do assert(loadfile(file..".lua"))("AllSet",G) end
G.IsModuleEnabled=function() return true end
G.NormalizeStats=function(s) return s end
G.Rank=G.RankGear

math.randomseed(7)
local kinds={{"HEAD",4,4},{"SHOULDER",4,2},{"CLOAK",4,1},{"CHEST",4,4},{"WAIST",4,1},{"LEGS",4,3},{"FINGER",4,0},
    {"TRINKET",4,0},{"WEAPON",2,4},{"WEAPONMAINHAND",2,7},{"2HWEAPON",2,5},{"SHIELD",4,6},{"HOLDABLE",4,0}}
local stats={"INTELLECT","STRENGTH","AGILITY","STAMINA","SPELL_HEALING_DONE","ATTACK_POWER"}
local function make(id)
    local kind=kinds[math.random(#kinds)]
    local it={id=id,loc=kind[1],classID=kind[2],subClassID=kind[3],name="item "..id,link="|Hitem:"..id.."|h[item "..id.."]|h",
        reqLevel=math.random(1,60),quality=math.random(2,4),twoHand=kind[1]=="2HWEAPON",offWeapon=kind[1]=="WEAPON",
        stats={ARMOR=math.random(20,300),DAMAGE_PER_SECOND=kind[2]==2 and math.random(10,60) or nil},
        group=math.random(6)==1 and "cat:"..math.random(3) or nil}
    for _=1,3 do it.stats[stats[math.random(#stats)]]=math.random(1,40) end
    byLink[it.link]=it
    return it
end
local items, spare = {}, {}
for id=1,400 do
    local it=make(id)
    items[id]=G.NewAuctionGearItem(it,"k"..id,10000+id*37,2,20000+id*37)
end
for id=1001,1300 do spare[#spare+1]=make(id) end
AllSetDB={primaryArmorOnly=false,onlyUpgrades=true}
AllSetGlobalDB={items=items}

local fields={"score","unscored","baseScore","delta","pct","sortPct","isEmptySlot","value","price","reqLevel","alreadyUnique","needsMainHand"}
local function snapshot()
    local out={}
    for s=1,#G.slots do
        for _,cand in ipairs(G.lists[s]) do
            local row={}
            for i,f in ipairs(fields) do row[i]=tostring(cand[f]) end
            out[s..":"..cand.item.id]=table.concat(row,"|")
        end
        out["pick"..s]=table.concat({tostring(G.chosen[s] and G.chosen[s].id),tostring(G.slotGain[s]),tostring(G.slotPct[s]),
            tostring(G.slotCost[s]),tostring(G.slotArmorRef[s])},"|")
    end
    return out
end
local function same(a,b,why)
    for k,v in pairs(a) do assert(b[k]==v,why.." / "..k..": "..v.." vs "..tostring(b[k])) end
    for k in pairs(b) do assert(a[k],why.." / extra "..k) end
end

local scored, score = 0, G.ScoreItemForSlot
G.ScoreItemForSlot=function(...) scored=scored+1; return score(...) end
local reusedCalls, fullCalls = 0, 0
for _,spec in ipairs(G.GEAR_SPECS) do
    class,AllSetDB.gearSpecKey,worn=spec.class,spec.key,{}
    G.Rank(true)
    for step=1,6 do
        local it=spare[math.random(#spare)]
        local slots=G.locations[it.loc]
        worn[G.inventorySlots[slots[math.random(#slots)]]]=step%5~=0 and it or nil
        scored=0
        G.Rank(true,true)
        reusedCalls=reusedCalls+scored
        local reused=snapshot()
        scored=0
        G.Rank(true)
        fullCalls=fullCalls+scored
        same(snapshot(),reused,spec.key.." step "..step)
    end
end
assert(reusedCalls*2<fullCalls,"equipment changes still rescore the catalog")

-- Filters, level and a replaced catalog are never served from old lists.
local function rebuilt(why, change)
    G.Rank(true)
    local before=G.lists
    G.Rank(true,true)
    assert(G.lists==before,why..": unchanged state must reuse")
    change()
    G.Rank(true,true)
    assert(G.lists~=before,why.." must rebuild")
end
rebuilt("filter",function() AllSetDB.blueEpicOnly=true end)
rebuilt("price",function() AllSetDB.maxItemGold=2 end)
rebuilt("level",function() level=40 end)
rebuilt("catalog",function() AllSetGlobalDB.items={[1]=items[1]} end)
G.Rank()
assert(not G.lists,"closed window must release candidates")
print(("PASS: reused gear lists match full ranking (%d vs %d score calls)"):format(reusedCalls,fullCalls))

-- A level 38 Enhancement shaman chose a hammer and a shoulder piece before
-- equipping them. The same offers are still in the auction snapshot.
do
    local spec = "SHAMAN:enhancement"
    class,level,worn = "SHAMAN",38,{}
    local market,picks = {},{}
    AllSetDB={gearSpecKey=spec,primaryArmorOnly=true,onlyUpgrades=true,gearPicks={[spec]=picks}}
    AllSetGlobalDB={items=market}
    local function list(id,loc,stats,subclass)
        local weapon=loc=="2HWEAPON"
        local it={id=id,loc=loc,name="offer "..id,link="|Hitem:"..id.."|h[offer "..id.."]|h",
            reqLevel=35,quality=3,classID=weapon and 2 or 4,subClassID=subclass or 2,
            twoHand=weapon,stats=stats}
        byLink[it.link]=it
        market[id]=G.NewAuctionGearItem(it,"k"..id,10000+id,2,20000+id)
        return market[id]
    end
    for slot,loc in ipairs({"HEAD","NECK","SHOULDER","CLOAK","CHEST","WRIST","HAND","WAIST","LEGS","FEET","FINGER"}) do
        list(slot,loc,{STRENGTH=14})
    end
    local shoulders=list(50,"SHOULDER",{STRENGTH=9})
    local hammer=list(51,"2HWEAPON",{DAMAGE_PER_SECOND=34.025},5)
    local axe=list(52,"2HWEAPON",{DAMAGE_PER_SECOND=40.42,STRENGTH=15},1)
    local budget=list(53,"2HWEAPON",{DAMAGE_PER_SECOND=35.27,STRENGTH=20},5)
    for id=54,72 do list(id,"2HWEAPON",{DAMAGE_PER_SECOND=34.5+(id-54)*0.15},1) end
    G.GetWeaponSpeed=function(it) return it.id==axe.id and 3.5 or 3.3 end
    picks[3],picks[15]=shoulders.key,hammer.key
    G.Rank(true)
    assert(G.chosen[3]==shoulders and G.chosen[15]==hammer,"valid manual choices take priority")
    worn[G.inventorySlots[3]],worn[G.inventorySlots[15]]=shoulders,hammer
    G.Rank(true,true)
    local main=G.GetFilteredCandidates(15,"")
    assert(#main==21 and main[1].item==axe and main[1].pct==35)
    local function checkOverview()
        local rows=G.GetFilteredCandidates(0,"")
        local stars=0
        for s=1,#G.slots do if G.chosen[s] then stars=stars+1 end end
        assert(#rows==13 and stars==#rows,("expected 13 upgrades, got %d stars, %d rows and %d main-hand candidates"):format(stars,#rows,#main))
        assert(rows[3].item==market[3] and rows[13].item==axe and not G.chosen[16])
        assert(G.GetFilteredCandidates(0,"",true)[13].item==axe,"select-all must match the overview")
    end
    checkOverview()
    G.Rank()
    checkOverview()
    assert(picks[3]==shoulders.key and picks[15]==hammer.key,"preserve manual choices")
    AllSetDB.onlyUpgrades=false
    G.Rank(true)
    assert(G.chosen[3]==shoulders and G.chosen[15]==hammer)
    AllSetDB.onlyUpgrades=true
    picks[15]=budget.key
    G.RefreshGearPlan()
    assert(G.chosen[15]==budget and G.gearPairChanges[15].upgraded,"keep a cheaper upgrade")
    worn[G.inventorySlots[15]]=axe
    worn[G.inventorySlots[3]]=market[3]
    picks[3]=market[3].key
    G.Rank(true,true)
    assert(not G.chosen[3],"the best listed item is already worn")
    assert(not G.chosen[15] and not G.chosen[16],"no star or duplicate purchase when already best equipped")
    worn[G.inventorySlots[11]]=market[11]
    picks[11]=market[11].key
    G.Rank(true,true)
    assert(not G.chosen[11] and G.chosen[12]==market[11],"a free second ring slot must not trigger buying the first copy again")
end

-- A pair can still improve the outfit even when the main hand alone
-- would not. If the entire pair falls behind, allow a new two-hander.
do
    local spec="ROGUE:combat"
    class,level,worn="ROGUE",60,{}
    local picks={}
    AllSetDB={gearSpecKey=spec,onlyUpgrades=true,gearPicks={[spec]=picks}}
    local function weapon(key,loc,score)
        return {name=key,key=key,loc=loc,twoHand=loc=="2HWEAPON",stats={STRENGTH=score},price=10}
    end
    local main=weapon("main","WEAPONMAINHAND",90)
    local off=weapon("off","WEAPONOFFHAND",130)
    local better=weapon("two","2HWEAPON",290)
    local left,right=weapon("worn1","WEAPONMAINHAND",100),weapon("worn2","WEAPONOFFHAND",100)
    left.isEquipped,right.isEquipped=true,true
    G.ReadEquippedGear=function() return {[15]=left,[16]=right} end
    G.ScoreItemForSlot=function(it) return it.stats.STRENGTH end
    G.IsItemEligibleForSlot=function() return true end
    AllSetGlobalDB={items={main=main,off=off,better=better}}
    picks[15],picks[16]=main.key,off.key
    G.Rank(true)
    assert(G.chosen[15]==main and G.chosen[16]==off and G.gearPairChanges[15].gain==20)
    right.stats.STRENGTH=140
    G.Rank(true,true)
    assert(G.chosen[15]==better and not G.chosen[16] and G.gearPairChanges[15].gain==50)
    assert(#G.GetFilteredCandidates(0,"")==1 and #G.GetFilteredCandidates(0,"",true)==1)
    -- An obsolete ring must not invalidate an affordable upgrade in the other slot.
    local big=weapon("big","FINGER",150)
    local small=weapon("small","FINGER",110)
    local stale=weapon("stale","FINGER",40)
    G.ReadEquippedGear=function() return {[11]=left,[12]=left} end
    AllSetGlobalDB={items={big=big,small=small,stale=stale}}
    picks[11],picks[12]=small.key,stale.key
    G.Rank(true)
    assert(G.chosen[11]==small and G.chosen[12]==big,"keep the valid pick when its partner is stale")
end
