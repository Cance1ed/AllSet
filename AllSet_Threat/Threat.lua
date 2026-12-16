local _, T = ...
local G = AllSetCore
G.Threat = T
local events = CreateFrame("Frame")
local TARGET, ALSO_AGGRO, ALL = 0, 1, 2
local defaults = {threshold=75, minThreat=2000, forecast=2,
    amount=true, scope=ALSO_AGGRO, hideTank=true, sound=false, layout=1}
T.limits = {threshold={1,99}, minThreat={0,50000}, forecast={0,2}, scope={TARGET,ALL},
    size={16,36}, opacity={30,100}, effect={0,2}, layout={1,3}, motion={1,4}}

local colors={"FFD45E","FF8C33","FF4A38","FF402E"}
local function option(key,value,default)
    if type(value)~=type(default) or value~=value then return default end
    local limits=T.limits[key]
    if limits then return math.max(limits[1],math.min(limits[2],math.floor(value))) end
    return value
end

local function normalizeStyle(s,level,legacy)
    s.size=option("size",s.size,option("size",legacy.size,24))
    s.opacity=option("opacity",s.opacity,option("opacity",legacy.opacity,95))
    s.effect=option("effect",s.effect,option("effect",legacy.effect,1))
    s.motion=option("motion",s.motion,level)
    if type(s.color)~="string" or not s.color:match("^%x%x%x%x%x%x$") then s.color=colors[level] end
    return s
end

function T.ResetStyle(level)
    AllSetDB.threat.stages[level]=normalizeStyle({},level,{})
end

function T.Options()
    if type(AllSetDB.threat)~="table" then AllSetDB.threat={} end
    local db=AllSetDB.threat
    if db.scope==nil then db.scope=db.multi==true and ALL or ALSO_AGGRO end
    db.multi=nil
    for key,default in pairs(defaults) do db[key]=option(key,db[key],default) end
    -- Old characters used a single font, opacity and motion intensity.
    if type(db.stages)~="table" then db.stages={} end
    for i=1,4 do
        local s=db.stages[i]
        db.stages[i]=normalizeStyle(type(s)=="table" and s or {},i,db)
    end
    db.size,db.opacity,db.effect=nil,nil,nil
    return db
end

local function read(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end
local function valid(n)
    return type(n)=="number" and n>=0 and n<math.huge
end
local function tank()
    if GetPartyAssignment and read(GetPartyAssignment("MAINTANK","player")) then return true end
    local role=UnitGroupRolesAssigned and read(UnitGroupRolesAssigned("player"))
    if role=="TANK" then return true end
    if role=="HEALER" or role=="DAMAGER" then return false end
    local spec=G.GEAR_SPEC_BY_KEY[G.DetectBestGearSpecKey()]
    return spec and spec.role=="tank"
end

local cfg, fighting, muted, lastAggro, lastSound
local plates, bosses={},{}
for i=1,MAX_BOSS_FRAMES or 5 do bosses[i]="boss"..i end
local function track(unit)
    if cfg.scope~=TARGET and type(unit)=="string" and (unit:match("^nameplate%d+$") or unit:match("^boss%d+$")) then
        plates[unit]=true
        return true
    end
end
local function seedPlates()
    wipe(plates)
    if cfg.scope==TARGET then return end
    for _,unit in ipairs(bosses) do plates[unit]=true end
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for _,plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        track(read(plate.namePlateUnitToken))
    end
end

local function situation(unit)
    if not UnitThreatSituation then return end
    local ok,state=pcall(UnitThreatSituation,"player",unit)
    if ok then return read(state) end
end
local function details(unit)
    if not UnitDetailedThreatSituation then return end
    local ok,hasAggro,status,pct,raw,value=pcall(UnitDetailedThreatSituation,"player",unit)
    if ok then return read(hasAggro),read(status),read(pct),read(raw),read(value) end
end
local function targetsPlayer(unit)
    if not UnitIsUnit or (UnitAffectingCombat and read(UnitAffectingCombat(unit))==false) then return false end
    local ok,match=pcall(UnitIsUnit,unit.."target","player")
    return ok and read(match)==true
end

-- Nameplate threat states are usable even when detailed figures are not.
-- Status 3 or explicit tanking confirms aggro. A target-of-target match
-- alone can be a temporary fixate, never call that OT or sound the alarm.
local best, progress, points, pulled, previous, ranged, signal, priority
local function prefer(unit,rank,pct)
    if not best or rank~=priority then return not best or rank>priority end
    if pct~=progress then return (pct or 0)>(progress or 0) end
    return best~="target" and unit==previous
end
local function consider(unit,onlyAggro)
    if not read(UnitExists(unit)) or not read(UnitCanAttack("player",unit))
        or read(UnitIsPlayer(unit)) or read(UnitIsDeadOrGhost(unit)) then return end
    local state=situation(unit)
    local hasAggro,status,pct,raw,value=details(unit)
    local aggro=hasAggro==true or state==3 or status==3
    if onlyAggro and not aggro then return end
    if not valid(value) then value=nil end
    pct=valid(pct) and math.min(100,pct) or nil
    local kind,rank
    if aggro then
        pct,rank=100,4
    elseif state==2 or status==2 then
        kind,rank="near",3
        if pct==0 then pct=nil end
    elseif pct and pct>cfg.threshold and (cfg.minThreat==0 or not value or value>cfg.minThreat) then
        rank=2
    elseif targetsPlayer(unit) then
        kind,rank,pct="targeted",1,nil
    else
        return
    end
    if not prefer(unit,rank,pct) then return aggro end
    best,progress,points,pulled=unit,pct,value,aggro
    signal,priority=kind,rank
    ranged=pct and valid(raw) and raw/pct>1.2
    return aggro
end

-- The scaled percentage already includes the melee/ranged pull multiplier.
-- Infer the moving pull threshold from our own sample without scanning the raid.
function T.PullGap(value,pct)
    if not value or value<=0 or not pct or pct<=0 or pct>=100 then return end
    return math.max(1,math.floor(value*(100-pct)/pct+.5))
end

-- Measure how fast the remaining gap actually closes, including tank gains.
-- Only keep the displayed enemy's history. Warm up for one second, then
-- smooth the rate over four seconds without a timer or per-sample allocation.
local trend={}
local window=4
local function forecast(guid)
    local gap=cfg.forecast>0 and T.PullGap(points,progress) or nil
    if not gap or cfg.forecast~=2 or not guid then
        trend.guid=nil
        return gap
    end
    local now=GetTime()
    local limit=points+gap
    if trend.guid~=guid or trend.ranged~=ranged or points<trend.points
        or limit<trend.limit*.99 or now-trend.lastGain>=window then
        trend.guid,trend.ranged=guid,ranged
        trend.start,trend.firstGap,trend.lastGain=now,gap,now
        trend.time,trend.gap,trend.rate,trend.seconds=now,gap,0,nil
    else
        if points>trend.points then trend.lastGain=now end
        -- Combine interleaved tank/player hits so individual swings don't
        -- toggle the ETA. Keep updating the gap on every threat event.
        local elapsed,dt=now-trend.start,now-trend.time
        if dt>=.9 and gap~=trend.gap then
            local closed=trend.gap-gap
            if elapsed<=window then
                trend.rate=(trend.firstGap-gap)/elapsed
            else
                local rate=closed/dt
                trend.rate=trend.rate+(rate-trend.rate)*math.min(1,dt/window)
            end
            trend.time,trend.gap,trend.seconds=now,gap,nil
            if closed>0 and trend.rate>0 then
                local seconds=math.floor(gap/trend.rate+.5)
                if seconds<100 then trend.seconds=math.max(1,seconds) end
            end
        elseif dt>=1.5 then
            trend.seconds=nil
        end
    end
    trend.points,trend.limit=points,limit
    return gap,trend.seconds
end

local function reset(immediate)
    lastAggro,previous,trend.guid=nil,nil,nil
    T.Clear(immediate)
end
local function sample()
    if muted or read(UnitIsDeadOrGhost("player")) then
        reset(true)
        return
    end
    best,pulled=nil,nil
    consider("target")
    if cfg.scope~=TARGET and not pulled then
        local onlyAggro=cfg.scope==ALSO_AGGRO
        for unit in pairs(plates) do
            -- In target + OT mode, recheck only active attackers and units
            -- flagged by a fresh nameplate or threat event.
            if not consider(unit,onlyAggro) and onlyAggro then plates[unit]=nil end
        end
    end
    if not best then reset(false); return end
    local name=(cfg.scope==ALL or best~="target") and read(UnitName(best)) or nil
    if best~="target" and not name then name="其他敌人" end
    local guid=read(UnitGUID(best))
    local gap,seconds=forecast(guid)
    T.Display(progress,cfg.amount and points or nil,name,pulled,guid or best,gap,seconds,signal)
    if pulled and not lastAggro and cfg.sound then
        local now=GetTime()
        if not lastSound or now-lastSound>=6 then
            lastSound=now
            PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959,"SFX")
        end
    end
    previous,lastAggro=best,pulled
    return true
end

-- Coalesce a burst of nameplate/target events into a single read. The
-- Retry once after combat starts (threat can arrive late), then only
-- while a warning is visible. Dropped tickets cannot restart the loop.
local ticket,watch,opening
local function queue()
    if not fighting or muted or ticket then return end
    local id={}
    ticket=id
    C_Timer.After(0.10,function()
        if ticket~=id then return end
        ticket=nil
        local retry=opening
        opening=nil
        if sample() or retry then
            if not watch then
                watch=id
                C_Timer.After(0.45,function()
                    if watch==id then watch=nil; queue() end
                end)
            end
        else watch=nil end
    end)
end
T.RequestRefresh=queue

local function stop()
    fighting,muted,ticket,watch,opening=nil,nil,nil,nil,nil
    wipe(plates)
    reset(true)
end
local function refreshRole()
    muted=cfg.hideTank and tank()
    if muted then reset(true) else queue() end
end
local function start()
    T.EndPreview()
    trend.guid=nil
    fighting,opening=true,true
    seedPlates()
    refreshRole()
end

-- Instance type describes the map even when solo or in an outdoor raid group.
local function supportedInstance()
    local inside,kind=IsInInstance()
    if not inside then return false end
    if kind=="raid" then return true end
    if kind~="party" then return false end
    local capacity=GetInstanceInfo and read(select(5,GetInstanceInfo()))
    return not valid(capacity) or capacity<=5
end

local activeZone
local function onEvent(_,event,unit)
    if event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA" then
        stop()
        T.Reconfigure()
    elseif event=="PLAYER_LEAVING_WORLD" then
        -- Ignore late combat and resurrection events from the previous map.
        stop()
        activeZone=false
        events:UnregisterAllEvents()
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
        events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    elseif event=="PLAYER_REGEN_DISABLED" then
        if supportedInstance()~=activeZone then T.Reconfigure()
        elseif activeZone then start() end
    elseif event=="PLAYER_ALIVE" then
        if InCombatLockdown() then start() else stop() end
    elseif event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_DEAD" then
        stop()
    elseif not fighting then return
    elseif event=="PLAYER_ROLES_ASSIGNED" or event=="GROUP_ROSTER_UPDATE"
        or event=="ACTIVE_TALENT_GROUP_CHANGED" or event=="UPDATE_SHAPESHIFT_FORM" then
        refreshRole()
    elseif event=="NAME_PLATE_UNIT_ADDED" or event=="UNIT_THREAT_LIST_UPDATE"
        or event=="UNIT_THREAT_SITUATION_UPDATE" or event=="UNIT_TARGET" then
        unit=read(unit)
        local tracked=track(unit)
        if event=="UNIT_TARGET" and unit~="target" and not tracked then return end
        queue()
    elseif event=="INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
        for _,boss in ipairs(bosses) do plates[boss]=true end
        queue()
    elseif event=="NAME_PLATE_UNIT_REMOVED" then
        unit=read(unit)
        if unit then plates[unit]=nil end
        queue()
    elseif event=="PLAYER_TARGET_CHANGED" then
        if cfg.scope==TARGET or best=="target" then reset(true) end
        queue()
    else queue() end
end

events:SetScript("OnEvent",onEvent)
function T.Reconfigure()
    cfg=T.Options()
    events:UnregisterAllEvents()
    activeZone=false
    if not G.IsModuleEnabled("threat") then
        T.EndPreview()
        stop()
        return
    end
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    activeZone=supportedInstance()
    if not activeZone then
        stop()
        return
    end
    for _,event in ipairs({"PLAYER_REGEN_ENABLED","PLAYER_LEAVING_WORLD",
        "PLAYER_DEAD","PLAYER_ALIVE","PLAYER_TARGET_CHANGED","UNIT_TARGET","UNIT_THREAT_LIST_UPDATE","UNIT_THREAT_SITUATION_UPDATE",
        "PLAYER_ROLES_ASSIGNED","GROUP_ROSTER_UPDATE","ACTIVE_TALENT_GROUP_CHANGED","UPDATE_SHAPESHIFT_FORM"}) do
        pcall(events.RegisterEvent,events,event)
    end
    if events.RegisterUnitEvent then pcall(events.RegisterUnitEvent,events,"UNIT_HEALTH","player") end
    if cfg.scope~=TARGET then
        events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
        events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
        events:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    end
    if InCombatLockdown() then start() else stop() end
end
T.ApplyEnabled=T.Reconfigure
