-- Synthetic schema-1 fixtures. No third-party database is needed for this test.
local S = {}
AllSetCore={Scenarios=S}
local locale, enabled, combat, loads = "zhCN", true, false, {}
local db={
    meta={schema=1},
    item={
        [13246]={"Argent Avenger",3,0,62,2,7,13,100,-1},
        [1]={"Test",2,25,30,4,2,16,101,8},
        [2]={nil,nil,nil,nil,4,1,12,102},
        [3]={"Smith",3,50,55,4,3,20,103},
        [4]={"Tradeskill",2,40,42,4,3,8,104,nil,164,200},
        [5]={"Food",1,1,1,0,5,0,110},
        [6]={"Other",2,20,30,4,1,8,108},
        [7]={"Unknown",2,20,30,4,1,8,109},
        [8]={"Box",1,1,1,0,0,0,123},
        [9]={nil,nil,nil,nil,4,1,11,112},
    },
    ieff={[13246]={{17352,2}}, [2]={{17},{17},{18}}},
    rew={[13246]={5265}},
    qrw={[5265]={0,0,{13246,88,89}}, [12]={0,0,nil,{6}}},
    qx={[5265]={[3]={5264},[11]=44}},
    qg={[5265]={"c300"}},
    quest={[5265]={"Test Quest",60,55}, [5264]={"Before"}, [12]={"Side Quest"}},
    vend={[1]={200}}, repitem={[51]={[4]={1}}},
    drop={[1]={200,0},[2]={301,1}},odrop={[2]={304,10}},idrop={[2]={8,1}},
    rmade={[3]={600}},recipe={[600]={s=164,l=275,i={4}}},
    spm={c200={[123]={400,610}}},
}
local names={
    item={[13246]="银色复仇者",[2]="护符",[4]="配方",[8]="箱子"},
    quest={[5265]="银色黎明宝箱"},npc={[300]="接任务人",[200]="商贩",[301]="首领"},
    obj={[304]="宝藏"},spell={[17]="坐骑速度",[18]="跑速",[17352]="银色复仇者"},
    faction={[51]="阵营"},skill={[164]="锻造"},uimap={[123]="集市"},area={[44]="东瘟疫之地"},
}
function GetLocale() return locale end
function InCombatLockdown() return combat end
C_AddOns={
    DoesAddOnExist=function() return true end,
    GetAddOnEnableState=function() return enabled and 2 or 0 end,
    LoadAddOn=function(name)
        loads[#loads+1]=name
        if name=="ForeverDB" then ForeverDB=db
        elseif name=="ForeverDB_Locales" then ForeverDBLocale={loc={zhCN=names}} end
    end,
}
C_Item={
    IsItemDataCachedByID=function(id) return id==9 end,
    GetItemNameByID=function(id) assert(id==9) return "缓存戒指" end,
    RequestLoadItemDataByID=function() error("the index must not query the server") end,
}
dofile("AllSet_Scenarios/World.lua")
assert(not S.WorldIndex(false) and not S.WorldSource(13246) and #loads==0)
combat=true
assert(not S.WorldIndex() and #loads==0)
combat=false
enabled=false
assert(not S.WorldIndex(true) and #loads==0)
enabled=true
local all = assert(S.WorldIndex(true))
assert(#loads==2 and loads[1]=="ForeverDB" and loads[2]=="ForeverDB_Locales")
assert(all==S.WorldIndex() and all==S.WorldIndex(false) and #loads==2)
assert(not all[5] and not all[8] and all[7] and not S.WorldSource(7))
assert(all[9].name=="缓存戒指")
local sword=all[13246]
assert(sword.name=="银色复仇者" and sword.english=="Argent Avenger" and sword.invType==13 and sword.slot==16)
assert(sword.questID==5265 and sword.spell==17352 and not sword.source)
assert(all[1].classMask==8 and all[1].slot==15 and all[1].minLevel==25)
assert(all[2].name=="护符" and all[2].effect=="坐骑速度 · 跑速" and all[2].slot==13)
assert(all[3].slot==5)
local function check(id,...)
    local text=S.WorldSource(id)
    for _,query in ipairs({...}) do assert(text and text:find(query,1,true),query) end
    assert(S.WorldSource(id)==text)
end
check(13246,"3 选 1","银色黎明宝箱 #5265","前置 Before #5264","55 级","东瘟疫之地","接任务人")
check(1,"商人","商贩","集市 40.0, 61.0","声望","阵营","友善")
assert(not S.WorldSource(1):find("掉落",1,true))
check(2,"掉落","首领","宝藏","箱子")
check(3,"制造","锻造","275","配方")
check(4,"需要 锻造 200")
check(6,"任务奖励","Side Quest #12")
assert(not db.item[13246].source and not db.item[2][1],"provider tables are read-only")
locale="enUS"
local english=S.WorldIndex(true)
assert(english~=all and english[13246].name=="Argent Avenger" and #loads==2)
print("scenarios_world_spec: ok")
