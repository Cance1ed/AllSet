-- Two game talent groups, each containing the same three trees in a different build.
local current,unlocked=1,2
local S={Group=function()return current end}
AllSetCore={Scenarios=S}
local trees={
    {groupID=17,displayName="敏锐",orderIndex=2,icon=1003},
    {groupID=29,displayName="刺杀",orderIndex=0,icon=1001},
    {groupID=12,displayName="战斗",orderIndex=1,icon=1002},
}
local points={[81]={[17]=5,[29]=15,[12]=31},[82]={[17]=30,[29]=21,[12]=0}}
function GetNumSpecGroups()return unlocked end
C_SpecializationInfo={
    GetActiveSpecGroup=S.Group,
    GetCombatConfigIDForSpecGroup=function(group)return 80+group end,
}
C_Traits={
    GetConfigInfo=function(config)return {treeIDs={config+100}} end,
    GetGroupDisplayInfoByTreeID=function(tree)assert(tree==181 or tree==182);return trees end,
    GetGroupCurrencyInfo=function(config,ids)
        assert(#ids==3)
        local rows={}
        for id,value in pairs(points[config]) do
            rows[#rows+1]={traitNodeGroupID=id,currencyInfos={{spent=value}}}
        end
        return rows
    end,
}
dofile("AllSet_Scenarios/TalentGroups.lua")
local a,b=S.TalentGroupInfo(1),S.TalentGroupInfo(2)
assert(a.group==1 and a.available and a.active and a.name=="战斗" and a.points=="15/31/5" and a.icon==1002)
assert(b.group==2 and b.available and not b.active and b.name=="敏锐" and b.points=="21/0/30" and b.icon==1003)
assert(trees[1].groupID==17,"must not reorder the game's shared group list")
local combat,busy,casting,calls=false,false,false,0
function InCombatLockdown()return combat end
function S.Busy()return busy end
function UnitCastingInfo()if casting then return "切换天赋" end end
C_SpecializationInfo.SetActiveSpecGroup=function(group)
    calls=calls+1
    assert(group==2)
end
assert(not S.ActivateTalentGroup(1))
assert(not S.ActivateTalentGroup(3))
unlocked=1
assert(not S.TalentGroupInfo(2).available and S.TalentGroupInfo(2).name=="未解锁")
assert(not S.ActivateTalentGroup(2))
unlocked=2
combat=true;assert(not S.ActivateTalentGroup(2));combat=false
busy=true;assert(not S.ActivateTalentGroup(2));busy=false
casting=true;assert(not S.ActivateTalentGroup(2));casting=false
assert(calls==0)
assert(S.ActivateTalentGroup(2))
assert(calls==1 and S.TalentGroupInfo(1).active,"the cast is not a completed switch")
current=2
assert(S.TalentGroupInfo(2).active and not S.TalentGroupInfo(1).active)
assert(not S.ActivateTalentGroup(2) and calls==1)
-- Unavailable data must never borrow the other group's tree or its icon.
points[81]={[17]=0,[29]=0,[12]=0}
local blank=S.TalentGroupInfo(1)
assert(blank.name=="未加点" and blank.points=="0/0/0" and blank.icon and blank.icon~=1003)
points[81]={[17]=1,[29]=25,[12]=25}
assert(S.TalentGroupInfo(1).name=="刺杀","ties use stable display order")
C_Traits.GetGroupCurrencyInfo=function()error("pending tree data")end
assert(S.TalentGroupInfo(1).name=="主要天赋" and not S.TalentGroupInfo(1).points)
C_SpecializationInfo.SetActiveSpecGroup=function()error("client rejected switch")end
assert(not S.ActivateTalentGroup(1))
C_SpecializationInfo.SetActiveSpecGroup=function()return false end
assert(not S.ActivateTalentGroup(1))
GetNumSpecGroups=nil
assert(S.TalentGroupInfo(1).available)
C_SpecializationInfo=nil
assert(not S.ActivateTalentGroup(1))
assert(S.TalentGroupInfo(2).available and S.TalentGroupInfo(2).active)
print("scenarios_groups_spec passed")
