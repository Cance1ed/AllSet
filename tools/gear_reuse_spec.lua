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
