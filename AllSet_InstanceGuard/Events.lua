local _, I = ...
local G = AllSetCore
local listener=CreateFrame("Frame")
local active, generation, observing, pending = false, 0, nil, false
local raidQueued,raidDeferred,wasRaiding,firstWorld
local lastAlert={}

local function safe(value)
    if issecretvalue and issecretvalue(value) then return nil end
    if canaccessvalue and not canaccessvalue(value) then return nil end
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
    if not inside or kind~="party" then return {kind="none",ghost=read(UnitIsDeadOrGhost,"player")} end
    local name,typ,difficulty,_,_,_,_,map=GetInstanceInfo()
    name,typ,map=safe(name),safe(typ),safe(map)
    if typ~=kind or not name or name=="" or not map or map<=0 then return end
    return {name=name,map=map,kind=kind,difficulty=safe(difficulty),group=party(),
        wing=wing(name),ghost=read(UnitIsDeadOrGhost,"player")}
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

local function syncRaids(cached)
    local count=read(GetNumSavedInstances)
    if not count or not GetSavedInstanceInfo then return end
    local db=I.DB()
    local rows,now,owner={},I.Now(),I.PlayerName()
    if not owner then return end
    for i=1,count do
        local ok,name,id,seconds,difficulty,locked,extended,_,raid,_,_,total,done,_,map=pcall(GetSavedInstanceInfo,i)
        if not ok or not safe(name) then return end
        if issecretvalue and (issecretvalue(raid) or issecretvalue(locked) or issecretvalue(extended)
            or issecretvalue(seconds) or issecretvalue(total) or issecretvalue(done)) then return end
        if safe(raid) and (safe(locked) or safe(extended)) and (safe(seconds) or 0)>0 then
            id=safe(id)
            rows[#rows+1]={owner=owner,name=name,difficulty=safe(difficulty),map=safe(map),
                lockout=id and id~=0 and id or nil,expires=now+seconds,done=done or 0,total=total or 0}
        end
    end
    -- Login/logout can expose a partial client cache. Only a server update
    -- should replace a complete list. Keep different difficulties separate.
    if cached then
        for _,previous in ipairs(db.raids[owner] or {}) do
            if previous.expires>now then
                local found=false
                for i,row in ipairs(rows) do
                    if previous.name==row.name and (not previous.difficulty or previous.difficulty==row.difficulty) then
                        if previous.done>row.done then rows[i]=previous end
                        found=true
                        break
                    end
                end
                if not found then rows[#rows+1]=previous end
            end
        end
    end
    db.raids[owner]=#rows>0 and rows or nil
    return true
end

function I.RequestRaids()
    if not active then return end
    raidDeferred=InCombatLockdown()
    if not raidDeferred then read(RequestRaidInfo) end
end

local function inRaidInstance()
    local inside,kind=IsInInstance()
    return safe(inside)==true and safe(kind)=="raid"
end

local function afterKill()
    if raidQueued then return end
    raidQueued=true
    local token=generation
    C_Timer.After(1,function()
        if not active or token~=generation then return end
        raidQueued=false
        I.RequestRaids()
    end)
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

-- Only listen for a copy identifier until one usable sample is found.
-- In particular, healers may never target an NPC on the first visit.
local sources={
    PLAYER_TARGET_CHANGED="target", UPDATE_MOUSEOVER_UNIT="mouseover",
    NAME_PLATE_UNIT_ADDED="unit", UNIT_SPELLCAST_SENT="sent",
    UNIT_SPELLCAST_START="cast", UNIT_SPELLCAST_SUCCEEDED="cast",
    UNIT_SPELLCAST_CHANNEL_START="cast",
}
local function watch(map)
    if observing==map then return end
    observing=map
    for event,source in pairs(sources) do
        if not map then
            pcall(listener.UnregisterEvent,listener,event)
        elseif (source=="cast" or source=="sent") and listener.RegisterUnitEvent then
            pcall(listener.RegisterUnitEvent,listener,event,"player")
        else
            pcall(listener.RegisterEvent,listener,event)
        end
    end
end

local copyKinds={Creature=true,Vehicle=true,Pet=true,GameObject=true,Cast=true}
local function observe(guid)
    if not observing or type(guid)~="string" then return end
    local kind,map,id=guid:match("^(%a+)%-%d+%-%d+%-(%d+)%-(%d+)%-")
    if not copyKinds[kind] or tonumber(map)~=observing or tonumber(id)==0 then return end
    watch(nil)
    local added,rejoined=I.ObserveInstance(id)
    if added then announce() end
    if added or rejoined then I.Refresh() end
end

local function sampleUnit(unit)
    if observing and type(unit)=="string" then observe(read(UnitGUID,unit)) end
end

local function sampleEntry()
    sampleUnit("target")
    sampleUnit("mouseover")
    sampleUnit("pet")
    if not observing then return end
    -- Some nameplates were added before the delayed zone check finished.
    local plates=read(C_NamePlate and C_NamePlate.GetNamePlates)
    if type(plates)~="table" or (canaccesstable and not canaccesstable(plates)) then return end
    for _,plate in ipairs(plates) do
        if safe(plate) and type(plate)=="table" and (not canaccesstable or canaccesstable(plate)) then
            sampleUnit(safe(plate.unitToken))
        end
        if not observing then break end
    end
end

local function visit(zone)
    local transition=I.Visit(zone)
    if transition=="stay" then return end
    local started=transition=="new" and select(3,I.DB()).lastID
    if transition=="exit" then
        local s=I.Status()
        if s.readyAt and not s.blocked then
            local minutes=math.ceil((s.readyAt-I.Now())/60)
            warn("wait","预计还需 "..minutes.." 分钟才能新开副本，请留意重置和换队。")
        end
    end
    watch(zone.map)
    if observing then sampleEntry() end
    if started and started==select(3,I.DB()).lastID then announce() end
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
    if inRaidInstance() then return end
    local _,_,visit=I.DB()
    if not visit.group or not next(visit.group) then return end
    local s=I.Status()
    if not s.inside and not s.ownActive then return end
    if event=="GROUP_LEFT" then visit.departed=true end
    if event=="GROUP_LEFT" or read(IsInGroup)==false then
        if read(UnitIsDeadOrGhost,"player") then
            warn("ghost","已离队，独自跑尸进门可能新开副本。建议先回原队。")
        elseif event=="GROUP_LEFT" then
            warn("leave","已离队，再次进门可能新开副本。")
        end
    end
end

local function onEvent(_,event,a,b,third,groupSize,success)
    if not active then return end
    local source=sources[event]
    if source then
        if source=="sent" or source=="cast" then
            if safe(a)=="player" then
                if source=="sent" then observe(safe(third)) else observe(safe(b)) end
            end
        elseif source=="unit" then sampleUnit(safe(a))
        else sampleUnit(source) end
    elseif event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA" then
        queueVisit()
        local raiding=inRaidInstance()
        local retry=firstWorld and event=="PLAYER_ENTERING_WORLD" and not I.lastRaidSync
        if event=="PLAYER_ENTERING_WORLD" then firstWorld=false end
        if (retry or raiding~=wasRaiding) and not raidQueued then I.RequestRaids() end
        wasRaiding=raiding
    elseif event=="UPDATE_INSTANCE_INFO" then
        if syncRaids() then I.lastRaidSync=I.Now() end
        I.Refresh()
    elseif event=="BOSS_KILL" or event=="ENCOUNTER_END" then
        if event=="BOSS_KILL" or safe(success)==1 then
            local inside,kind=IsInInstance()
            if not safe(inside) then return end
            if safe(kind)=="raid" then afterKill()
            elseif safe(kind)=="party" and I.DungeonKill(safe(a)) then announce(); I.Refresh() end
        end
    elseif event=="PLAYER_REGEN_ENABLED" then
        if raidDeferred then I.RequestRaids() end
    elseif event=="PLAYER_LOGOUT" then syncRaids(true); I.Suspend()
    elseif event=="GROUP_LEFT" or event=="PLAYER_DEAD" or event=="PLAYER_UNGHOST" then checkParty(event)
    else
        local msg=event=="CHAT_MSG_SYSTEM" and safe(a) or safe(b)
        local kind=I.Message(msg,read(IsInInstance)==false)
        if kind=="blocked" then
            warn(kind,"服务器已拒绝进本，恢复时间仅供参考。")
            I.Refresh()
        elseif kind=="reset" then
            watch(nil)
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
    raidQueued,raidDeferred,wasRaiding,firstWorld=false,false,false,true
    I.lastRaidSync=nil
    listener:UnregisterAllEvents()
    if active then
        for _,event in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","UPDATE_INSTANCE_INFO",
            "PLAYER_LOGOUT","CHAT_MSG_SYSTEM","UI_ERROR_MESSAGE","UI_INFO_MESSAGE","GROUP_LEFT",
            "PLAYER_DEAD","PLAYER_UNGHOST","BOSS_KILL","ENCOUNTER_END","PLAYER_REGEN_ENABLED"}) do
            pcall(listener.RegisterEvent,listener,event)
        end
        queueVisit()
        syncRaids(true)
        I.RequestRaids()
    end
    I.Refresh()
end
