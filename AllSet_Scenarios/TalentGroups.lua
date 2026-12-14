local S=AllSetCore.Scenarios

local function read(fn,...)
    if not fn then return end
    local ok,value=pcall(fn,...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end

-- On Forever a spec group selects a build, not a talent tree. Each build
-- has its own combat config, with three trait groups in display order.
local function describe(configID)
    local config=C_Traits.GetConfigInfo(configID)
    local treeID=config and config.treeIDs and config.treeIDs[1]
    if not treeID then return end
    local trees,ids,points={},{},{}
    for i,tree in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(treeID)) do
        trees[i]=tree
    end
    table.sort(trees,function(a,b)return a.orderIndex<b.orderIndex end)
    for i,tree in ipairs(trees) do ids[i]=tree.groupID end
    if #ids==0 then return end
    local spent={}
    for _,row in ipairs(C_Traits.GetGroupCurrencyInfo(configID,ids)) do
        local cost=row.currencyInfos and row.currencyInfos[1]
        if cost then spent[row.traitNodeGroupID]=cost.spent end
    end
    if not next(spent) then return end
    local best,lead=0,nil
    for i,tree in ipairs(trees) do
        local n=spent[tree.groupID] or 0
        points[i]=tostring(n)
        if n>best then best,lead=n,tree end
    end
    return {name=lead and lead.displayName or "未加点",icon=lead and lead.icon,points=table.concat(points,"/")}
end

function S.TalentGroupInfo(group)
    if group~=1 and group~=2 then return end
    local active=read(S.Group)==group
    local count=read(GetNumSpecGroups)
    local api=C_SpecializationInfo
    local configID
    if active or not count or group<=count then
        configID=read(api and api.GetCombatConfigIDForSpecGroup,group)
    end
    local available=active or (count and group<=count) or (not count and configID~=nil)
    local info=configID and C_Traits and read(describe,configID) or {}
    info.group,info.active,info.available=group,active,available
    info.name=info.name or (not available and "未解锁" or group==1 and "主要天赋" or "次要天赋")
    if not info.icon or info.icon==0 then
        info.icon=group==1 and "Interface\\Icons\\INV_Misc_Book_09" or "Interface\\Icons\\INV_Misc_Book_07"
    end
    return info
end

-- Only called by a player click. The game casts the switch; the existing
-- ACTIVE_TALENT_GROUP_CHANGED handler owns gear changes once it completes.
function S.ActivateTalentGroup(group)
    if group~=1 and group~=2 then return false,"请选择主天赋或副天赋。" end
    if InCombatLockdown() or UnitAffectingCombat and UnitAffectingCombat("player") then
        return false,"战斗中无法切换天赋。"
    end
    if S.Busy() then return false,"请等换装完成后再切换天赋。" end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") or UnitOnTaxi and UnitOnTaxi("player") then
        return false,"当前角色状态无法切换天赋。"
    end
    if UnitCastingInfo and UnitCastingInfo("player") or UnitChannelInfo and UnitChannelInfo("player") then
        return false,"请等施法结束后再切换天赋。"
    end
    local api=C_SpecializationInfo
    if not (api and api.SetActiveSpecGroup) then return false,"当前客户端无法切换天赋。" end
    local info=S.TalentGroupInfo(group)
    if info.active then return false,"已在使用这栏天赋。" end
    if not info.available then return false,"尚未解锁这栏天赋。" end
    local ok,result=pcall(api.SetActiveSpecGroup,group)
    if not ok or result==false then return false,"未能切换天赋，请稍后重试。" end
    return true,"已请求切换到"..(group==1 and "主要天赋" or "次要天赋").."，请等读条完成。"
end
