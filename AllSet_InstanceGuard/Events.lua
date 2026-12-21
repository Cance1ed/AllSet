local _, I = ...
local G = AllSetCore
local listener=CreateFrame("Frame")
local active, generation, observing, pending = false, 0, nil, false
local lastAlert={}

local function safe(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function read(fn,...)
    if not fn then return nil end
    local ok,value=pcall(fn,...)
    if ok then return safe(value) end
end

local function party()
    local grouped=read(IsInGroup)
    if grouped==nil then return nil end
    if not grouped then return {} end
    local peers={}
    local raid=read(IsInRaid)
    local me=read(UnitGUID,"player")
    local count=read(GetNumGroupMembers) or 0
    for i=1,(raid and count or math.min(4,count-1)) do
        local id=read(UnitGUID,(raid and "raid" or "party")..i)
        if id and id~=me then peers[id]=true end
    end
    -- Grouped but roster not yet available during a loading screen.
    if next(peers) then return peers end
end

-- Only treat explicit wing names as entrances. A subzone change inside a
-- dungeon (for example crossing a boss room) never makes a new run.
local wings={"血色修道院","厄运之槌","斯坦索姆","黑石塔","玛拉顿"}
local function wing(name)
    for _,prefix in ipairs(wings) do
        if name:find(prefix,1,true)==1 and #name>#prefix then
            return name:sub(#prefix+1):gsub("：",""):gsub("[:%s]","")
        end
    end
end

local function location()
    if read(IsPlayerInWorld)==false then return end
    local inside,kind=IsInInstance()
    inside,kind=safe(inside),safe(kind)
    if inside==nil or not kind then return end
    if not inside or kind~="party" then return {kind="none"} end
    local name,typ,_,_,_,_,_,map=GetInstanceInfo()
    name,typ,map=safe(name),safe(typ),safe(map)
    if typ~="party" or not name or name=="" or not map or map<=0 then return end
    return {name=name,map=map,kind=kind,group=party(),wing=wing(name),ghost=read(UnitIsDeadOrGhost,"player")}
end

function I.Raids()
    local db=I.DB()
    local now,rows=I.Now(),{}
    for _,saved in pairs(db.raids) do
        for _,r in ipairs(saved) do
            if r.expires>now then rows[#rows+1]=r end
        end
    end
    table.sort(rows,function(a,b)
        if a.expires~=b.expires then return a.expires<b.expires end
        if a.owner~=b.owner then return a.owner<b.owner end
        return a.name<b.name
    end)
    return rows
end

local function syncRaids()
    local count=read(GetNumSavedInstances)
    if not count or not GetSavedInstanceInfo then return end
    local db=I.DB()
    local rows,now,owner={},I.Now(),I.Character()
    for i=1,count do
        local ok,name,_,seconds,_,locked,extended,_,raid,_,_,total,done=pcall(GetSavedInstanceInfo,i)
        if not ok or not safe(name) then return end
        if safe(raid) and (safe(locked) or safe(extended)) and (safe(seconds) or 0)>0 then
            rows[#rows+1]={owner=owner,name=name,expires=now+seconds,done=safe(done) or 0,total=safe(total) or 0}
        end
    end
    db.raids[owner]=rows
    I.Refresh()
end

local function warn(key,message)
    local now=I.Now()
    if lastAlert[key] and now-lastAlert[key]<8 then return end
    lastAlert[key]=now
    I.Alert(key,message)
end

local function announce()
    local s=I.Status()
    if not s.inside then return end
    local _,cfg=I.DB()
    local key,message
    if s.remaining==0 then
        key,message="full","预计已达上限，重置或换队前请检查恢复时间。"
    elseif s.remaining==1 then
        key,message="last","预计还可新开 1 次副本，重置前请留意。"
    end
    if cfg.extraWarn then
        local count=s.series[s.inside.series] or 0
        if count>1 then
            key=key or "series"
            message=(message or "")..s.inside.series.."本小时已记 "..count.." 次。"
        end
        if s.daily>=30 then
            key=key or "daily"
            message=(message or "").."近 24 小时已记 "..s.daily.." 次。"
        end
    end
    if key then warn(key,message) end
end

local function watch(map)
    if observing==map then return end
    observing=map
    if map then
        listener:RegisterEvent("PLAYER_TARGET_CHANGED")
    else
        listener:UnregisterEvent("PLAYER_TARGET_CHANGED")
    end
end

local function observe()
    if not observing then return end
    local guid=read(UnitGUID,"target")
    if not guid then return end
    local kind,map,id=guid:match("^(%a+)%-%d+%-%d+%-(%d+)%-(%d+)%-")
    if (kind=="Creature" or kind=="Vehicle") and tonumber(map)==observing and id~="0" then
        watch(nil)
        if I.ObserveInstance(id) then announce(); I.Refresh() end
    end
end

local function visit(zone)
    local transition=I.Visit(zone)
    if transition=="stay" then return end
    if transition=="new" then announce() end
    if transition=="exit" then
        local s=I.Status()
        if s.readyAt and not s.blocked then
            local minutes=math.ceil((s.readyAt-I.Now())/60)
            warn("wait","预计还需 "..minutes.." 分钟才能新开副本，请留意重置和换队。")
        end
    end
    watch(zone.map)
    I.Refresh()
end

local function queueVisit(retry)
    if pending then return end
    pending=true
    local token=generation
    C_Timer.After(retry and 0.6 or 0.3,function()
        if token~=generation or not active then return end
        pending=false
        local zone=location()
        if zone then
            visit(zone)
        elseif (retry or 0)<3 then
            queueVisit((retry or 0)+1)
        end
    end)
end

local function checkParty(event)
    local _,cfg=I.DB()
    if not cfg.group or not next(cfg.group) then return end
    local s=I.Status()
    if not s.inside and s.used==0 then return end
    if event=="GROUP_LEFT" then cfg.departed=true end
    if event=="GROUP_LEFT" or read(IsInGroup)==false then
        if read(UnitIsDeadOrGhost,"player") then
            warn("ghost","已离队，独自跑尸进门可能新开副本。建议先回原队。")
        elseif event=="GROUP_LEFT" then
            warn("leave","已离队，再次进门可能新开副本。")
        end
    end
end

local function onEvent(_,event,a,b)
    if not active then return end
    if event=="PLAYER_TARGET_CHANGED" then observe()
    elseif event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA" then queueVisit()
    elseif event=="UPDATE_INSTANCE_INFO" then syncRaids()
    elseif event=="PLAYER_LOGOUT" then I.Suspend()
    elseif event=="GROUP_LEFT" or event=="PLAYER_DEAD" or event=="PLAYER_UNGHOST" then checkParty(event)
    else
        local msg=event=="CHAT_MSG_SYSTEM" and safe(a) or safe(b)
        local kind=I.Message(msg,pending and read(IsInInstance)==false)
        if kind=="blocked" then
            warn(kind,"服务器已拒绝进本，恢复时间仅供参考。")
            I.Refresh()
        elseif kind=="reset" then
            warn(kind,"已检测到副本重置，下次进入将计为新本。")
            I.Refresh()
        end
    end
end

listener:SetScript("OnEvent",onEvent)
function I.ApplyEnabled()
    local enabled=G.IsModuleEnabled("guard")
    if active and not enabled then I.Suspend() end
    active,generation,pending,observing=enabled,generation+1,false,nil
    listener:UnregisterAllEvents()
    if active then
        for _,event in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","UPDATE_INSTANCE_INFO",
            "PLAYER_LOGOUT","CHAT_MSG_SYSTEM","UI_ERROR_MESSAGE","UI_INFO_MESSAGE","GROUP_LEFT",
            "PLAYER_DEAD","PLAYER_UNGHOST"}) do
            pcall(listener.RegisterEvent,listener,event)
        end
        queueVisit()
        if not InCombatLockdown() then read(RequestRaidInfo) end
    end
    I.Refresh()
end
