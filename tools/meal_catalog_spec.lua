-- Exercise every recommendation with a cold item-spell cache. No DB addon
-- or game is required by these tests.
local G,B={UI={}},{}
AllSetDB,AllSetGlobalDB={},{}
local now=100
function GetTime() return now end
function UnitLevel() return 46 end
function UnitClass() return "法师","MAGE" end
function InCombatLockdown() return false end
function UnitIsDeadOrGhost() return false end
function IsInInstance() return false,"none" end
function GetInventoryItemID() end
local bag,auras={},{}
C_Item={GetItemCount=function(id) return bag[id] or 0 end,GetItemSpell=function() end}
C_UnitAuras={GetAuraDataByIndex=function(_,i) return auras[i] end}
for _,f in ipairs({"Modules","Gear","Data_Prep","Prep"}) do
    assert(loadfile(f..".lua"))("AllSet",G)
end
for _,f in ipairs({"Catalog","Tracker","Display"}) do
    assert(loadfile("AllSet_Buffs/"..f..".lua"))("AllSet_Buffs",B)
end
local function contains(t,k)
    for _,v in ipairs(t) do if v==k then return true end end
end
local levelItems,raidItems,union={},{},{}
for _,d in ipairs(G.supplyCatalog) do
    if d.cat=="food" then levelItems[d.id]=true;union[d.id]=true end
end
for id,d in pairs(G.RAID_CONSUMABLES) do
    if d.cat=="food" and d.tags and d.tags.food then raidItems[id]=true;union[id]=true end
end
assert(not union[2679] and not union[5478],"plain recovery food cannot grant Well Fed")
assert(G.supplyByID[2679] and G.supplyByID[5478],"old cart IDs must still resolve")
assert(G.supplyByID[3662].estLv==5 and G.supplyByID[12212].estLv==35,"verified fallback levels")
assert(not G.supplyByID[21023].fallbackDesc:find("5%%经验"),"do not promise XP on the stamina-only meal")
assert(G.supplyByID[13928].fallbackDesc:find("爆击"),"squid grants critical strike")
assert(not contains(B.LevelGroups()[1].items,5478))

local function progress(item,source,seconds)
    local group=B.byKey.food
    local entry={key="food",label="饱食",item=item,count=3,group=group,enabled=true}
    auras=source
    local rows=B.Evaluate({entry},B.ReadAuras("player"),{},now)
    local displayed=B.Visible(rows,false,false)
    local r=displayed[1]
    if not seconds then
        assert(not r or not r.progressEnd,"unexpected timer for "..item)
        return
    end
    assert(r and r.state=="eating" and r.progressEnd==now+seconds,"missing or wrong progress for "..item)
    local attrs={}
    B.Bind({SetAttribute=function(_,k,v)attrs[k]=v end},r)
    assert(not attrs.type1 and not attrs.item1,"meal progress cannot bind a second click")
end
local function aura(spell,length,elapsed)
    return {spellId=spell,duration=length,expirationTime=now+length-elapsed}
end
progress(2680,{aura(433,18,2)},8)
progress(21072,{aura(434,21,3)},7)
progress(3664,{aura(435,24,4)},6)
progress(274971,{aura(1127,27,5)},5)
progress(18254,{aura(1129,30,6)},4)
progress(13928,{aura(1131,30,7)},3)
progress(21023,{aura(25660,30,8)},2)
progress(2679,{aura(433,18,3)})
progress(5478,{aura(435,24,1)})

local function size(set) local n=0;for _ in pairs(set) do n=n+1 end;return n end
local function allMeals()
    local tested=0
    for item in pairs(union) do
        local spell=assert(B.mealByItem[item],"no fallback for "..item)
        assert(contains(B.LevelGroups()[1].items,item))
        if raidItems[item] then assert(contains(B.byKey.food.items,item)) end
    end
    for item,spell in pairs(B.mealByItem) do
        B.ResetMeal()
        local seconds=assert(B.eating[spell])
        progress(item,{aura(spell,seconds,3)},7)
        progress(item,{aura(spell,seconds,10)})
        local base=B.channelForSpell[spell]
        if base then
            local length=assert(B.channelLength[base])
            if B.drinkChannels[base] then progress(item,{aura(base,length,2)}) end
            B.NoteMeal(spell)
            progress(item,{aura(base,length,2)},8)
            progress(item,{aura(base,length,10)})
            progress(item,{aura(base,length,1),aura(spell,seconds,4)},6)
            progress(item,{})
        end
        tested=tested+1
    end
    assert(tested>=130 and size(union)>=89)
    print("Meal item mappings",tested,"level",size(levelItems),"raid",size(raidItems),"unique",size(union))
end
allMeals()
-- The 45 minute feast and the extra Strength variant must clear the
-- normal food reminder when the resulting buff arrives.
for _,pair in ipairs({{1225774,1225782},{1302066,1302064},{470362,470361},{470369,470367}}) do
    B.ResetMeal()
    progress(21217,{aura(pair[1],B.eating[pair[1]],1)},9)
    assert(contains(B.byKey.food.auras,pair[2]))
    auras={aura(pair[2],900,0)}
    local done=B.Evaluate({{key="food",group=B.byKey.food,item=21217,count=1}},B.ReadAuras("player"),{},now)
    assert(done[1].state=="active" and #B.Visible(done,false,false)==0)
end
for _,id in ipairs({12217,21151,18284,21114,227286,18269,2679,5478,8079,13810,13813}) do
    assert(not B.mealByItem[id],"no timed Well Fed on "..id)
end

-- A different recipe than the displayed recommendation is eaten from the
-- bag. Neither the item spell nor the nutritious aura is available.
function GetNumGroupMembers()return 1 end
function UnitExists(u)return u=="player" end
G.RaidWeaponHands=function() return "sharp" end
G.CarriedLevelingSupplies=function()return {[21217]=true} end
C_Container={GetContainerNumSlots=function(i)return i==0 and 3 or 0 end,
    GetContainerItemID=function(_,i)return ({21217,13928,249865})[i] end}
bag={[21217]=16,[13928]=1,[249865]=2}
B.running=true
B.ResetMeal()
B.rows=B.Plan()
bag[13928]=0
B.CheckMealStock()
auras={aura(1131,30,4)}
local rows=B.Evaluate(B.Plan(),B.ReadAuras("player"),{},now)
local current
for _,r in ipairs(rows) do if r.key=="food" then current=r end end
assert(current.item==21217 and current.progressItem==13928 and current.progressEnd==now+6,"last squid instead of planned fish")
assert(B.Name(current)=="烤鱿鱼")
assert(B.Profile().food==nil and not B.DB().mode)
bag[249865]=1
B.CheckMealStock()
auras={aura(430,18,5)}
rows=B.Evaluate(B.Plan(),B.ReadAuras("player"),{},now)
for _,r in ipairs(rows) do if r.key=="food" then current=r end end
assert(current.progressItem==249865 and current.progressEnd==now+5,"a bag-only tea not present in the preset")
assert(B.Profile().food==nil)
print("PASS: bag meals follow the item in use without replacing the selected meal")

-- Same recovery spell as Sagefish Delight, but that fish did not leave the
-- bag. The plain stew must not show a Well Fed countdown.
B.ResetMeal()
bag[5478]=1
C_Container.GetContainerItemID=function(_,i)return ({21217,5478,249865})[i] end
B.ClearMealStock()
B.rows=B.Plan()
bag[5478]=0
B.CheckMealStock()
B.rows=B.Plan()
progress(21217,{aura(435,24,4)})
bag[21217]=15
B.CheckMealStock()
B.rows=B.Plan()
progress(21217,{aura(435,24,4)},6)
progress(21217,{})
progress(21217,{aura(435,24,1)})
print("PASS: suppressed an unrelated meal sharing the same restoration effect")

-- Exercise the recovery-only path with actual bag changes and no active
-- recommendation for this recipe, in both leveling and raid modes.
local slot=0
C_Container.GetContainerNumSlots=function(i) return i==0 and 1 or 0 end
C_Container.GetContainerItemID=function()return slot end
G.prepActivePack={key="test",itemSet={}}
local checks=0
for _,level in ipairs({46,60}) do
    UnitLevel=function() return level end
    for item,spell in pairs(B.mealByItem) do
        B.ResetMeal()
        slot,bag=item,{[item]=1}
        B.ClearMealStock()
        B.rows=B.Plan()
        slot,bag=nil,{}
        B.CheckMealStock()
        local base=B.channelForSpell[spell] or spell
        local duration=B.channelLength[base] or B.eating[spell]
        auras={aura(base,duration,4)}
        local plan=B.Plan()
        local live=B.Visible(B.Evaluate(plan,B.ReadAuras("player"),{},now),false,false)
        local count=0
        for _,r in ipairs(live) do
            if r.key=="food" then
                assert(r.progressItem==item and r.progressEnd==now+6)
                count=count+1
            end
        end
        assert(count==1,"last serving at level "..level.." item "..item)
        checks=checks+1
    end
end
print("PASS: last-serving bag tests",checks)
