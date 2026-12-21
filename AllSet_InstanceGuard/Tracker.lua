local _, I = ...
AllSetCore.InstanceGuard = I

-- Store wall-clock times. GetTime() restarts on login and is not suitable for saved runs.
function I.Now()
    return GetServerTime and GetServerTime() or time()
end

function I.Character()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

function I.DB()
    -- Auction scans replace AllSetGlobalDB, so the ledger has its own account table.
    AllSetInstanceDB = AllSetInstanceDB or {runs={}, raids={}, nextID=1}
    AllSetDB.instanceGuard = AllSetDB.instanceGuard or {}
    local cfg = AllSetDB.instanceGuard
    if not cfg.limit then cfg.limit=2 end
    if cfg.showHUD == nil then cfg.showHUD=true end
    return AllSetInstanceDB, AllSetDB.instanceGuard
end

local families = {[189]="血色修道院",[349]="玛拉顿",[429]="厄运之槌",[229]="黑石塔",[329]="斯坦索姆"}
local familyNames = {"血色修道院","玛拉顿","厄运之槌","黑石塔","斯坦索姆"}
local excluded = {["战歌峡谷"]=true,["阿拉希盆地"]=true,["奥特兰克山谷"]=true,["暗矛群岛"]=true}

local function family(zone)
    if families[zone.map] then return families[zone.map] end
    for _,key in ipairs(familyNames) do
        if zone.name:find(key,1,true)==1 then return key end
    end
    return zone.name
end

local function lastRun(db, cfg)
    if not cfg.lastID then return end
    for i=#db.runs,1,-1 do
        if db.runs[i].id == cfg.lastID and db.runs[i].owner==I.Character() then return db.runs[i] end
    end
end

-- Compare peers, not the player or party leader. Losing a single teammate or
-- changing leader is not evidence of a different instance.
local function changedParty(previous, current)
    if not previous or not current then return false end
    if not next(previous) and not next(current) then return false end
    for guid in pairs(previous) do if current[guid] then return false end end
    return true
end

local function append(db, run)
    run.id, db.nextID = db.nextID, db.nextID + 1
    db.runs[#db.runs+1] = run
    if #db.runs > 500 then table.remove(db.runs,1) end
    return run
end

local function start(db, cfg, zone, now, reason)
    local run = append(db, {owner=I.Character(),map=zone.map,name=zone.name,entered=now,
        series=family(zone),reason=reason,wing=zone.wing})
    cfg.lastID, cfg.group = run.id, zone.group
    cfg.reset, cfg.blockedUntil, cfg.reentry, cfg.departed = nil, nil, nil, nil
    return "new"
end

function I.Suspend()
    local db,cfg=I.DB()
    local last=lastRun(db,cfg)
    if last and not last.left then last.suspended=I.Now() end
end

function I.Visit(zone)
    local db, cfg = I.DB()
    local now, last = I.Now(), lastRun(db, cfg)
    for i=#db.runs,1,-1 do
        local run = db.runs[i]
        if (run.left or run.entered) <= now-86400 and (run ~= last or run.left) then
            table.remove(db.runs, i)
        end
    end
    local dungeon = zone.kind == "party" and zone.map and zone.map > 0 and not excluded[zone.name]
    if last and not last.left then
        if dungeon and last.map == zone.map then
            if last.suspended then last.suspended=nil; return "resume" end
            return "stay"
        end
        local exiting=not last.ignored and not last.suspended
        last.left = last.suspended or now
        last.suspended = nil
        cfg.reentry = nil
        if not dungeon and exiting then return "exit" end
    end
    if not dungeon then return "outside" end
    if not last or last.ignored or last.map ~= zone.map then return start(db,cfg,zone,now,"进入副本") end
    if cfg.reset then return start(db,cfg,zone,now,"重置后进入") end
    if changedParty(cfg.group,zone.group) or (cfg.departed and zone.group and not next(zone.group)) then
        return start(db,cfg,zone,now,"队伍变化")
    end
    if not zone.ghost and last.wing and zone.wing and last.wing ~= zone.wing then
        return start(db,cfg,zone,now,"切换分区")
    end
    if now-last.left >= 3600 and not zone.ghost then return start(db,cfg,zone,now,"间隔一小时") end
    cfg.reentry = {left=last.left,entered=now}
    cfg.group, cfg.departed = zone.group or cfg.group, nil
    last.left = nil
    return "return"
end

-- Map IDs identify the dungeon, not the copy. A stable, readable zone UID
-- from the first matching creature is useful only across separate visits.
function I.ObserveInstance(uid)
    local db, cfg = I.DB()
    local last = lastRun(db,cfg)
    if not last or last.left or not uid or uid=="0" then return end
    local reentry=cfg.reentry
    if last.uid and reentry and last.uid~=uid then
        last.left = reentry.left
        start(db,cfg,{map=last.map,name=last.name,wing=last.wing,group=cfg.group},reentry.entered,"新实例")
        lastRun(db,cfg).uid=uid
        return true
    end
    if not last.uid then last.uid=uid end
    cfg.reentry=nil
end

function I.Message(text,leaving)
    if (issecretvalue and issecretvalue(text)) or type(text)~="string" then return end
    local db,cfg=I.DB()
    local lower=text:lower()
    if lower:find("too many instances",1,true) or text:find("副本太多",1,true)
        or text:find("副本次数过多",1,true) or text:find("副本的次数过多",1,true)
        or text:find("短时间内进入了过多的副本",1,true)
        or text:find("进入副本次数已达上限",1,true) or text:find("短时间内进入副本",1,true)
        or text:find("无法进入更多副本",1,true) then
        local now = I.Now()
        local s = I.Status()
        cfg.blockedUntil = s.readyAt or s.nextAt or now+3600
        return "blocked"
    end
    local last=lastRun(db,cfg)
    if not last or (not last.left and not leaving) then return end
    if text:find("无法重置",1,true) or text:find("重置失败",1,true) or lower:find("cannot reset",1,true) then return end
    if not (text:find(last.name,1,true) or text:find(last.series,1,true)
        or text:find("所有副本",1,true) or lower:find("all instances",1,true)) then return end
    if text:find("已被重置",1,true) or text:find("已经被重置",1,true) or text:find("已经重置",1,true)
        or text:find("已重置",1,true) or lower:find("has been reset",1,true) then
        -- The server may confirm a reset before the delayed zone callback runs.
        if not last.left then I.Visit({kind="none"}) end
        cfg.reset=true
        return "reset"
    end
end

function I.Expires(run, cfg)
    local start = cfg.fromEnter and run.entered or run.left or run.suspended
    return start and start + 3600
end

function I.Correct(delta)
    local db,cfg=I.DB()
    local owner,now=I.Character(),I.Now()
    if delta==-1 then
        for i=#db.runs,1,-1 do
            local row=db.runs[i]
            if row.owner==owner and not row.ignored and (row.left or now)>now-86400 then
                -- Keep a tombstone for the current stay so a reload cannot undo the correction.
                if row.id==cfg.lastID then row.ignored=true else table.remove(db.runs,i) end
                return true
            end
        end
        return false
    end
    if delta~=1 then return false end
    local last=lastRun(db,cfg)
    if last and not last.left and last.ignored then
        last.ignored=nil
    else
        append(db,{owner=owner,entered=now,left=now,reason="手动补记",name="手动补记"})
    end
    return true
end

function I.Status()
    local db, cfg = I.DB()
    local now, owner = I.Now(), I.Character()
    local s = {used=0, daily=0, limit=cfg.limit, history={}, series={}}
    s.blocked = cfg.blockedUntil and cfg.blockedUntil > now
    local recoveries = {}
    for i=#db.runs,1,-1 do
        local run = db.runs[i]
        if not run.ignored and (cfg.shared or run.owner == owner) and (run.left or run.entered) > now-86400 then
            s.history[#s.history+1] = run
            if run.entered > now-86400 then s.daily = s.daily + 1 end
            if run.owner == owner and not run.left and not run.suspended then s.inside = run end
            local expires = I.Expires(run, cfg)
            if not expires or expires > now then
                s.used = s.used + 1
                if expires then recoveries[#recoveries+1] = expires end
                if run.series then s.series[run.series] = (s.series[run.series] or 0) + 1 end
            end
        end
    end
    table.sort(recoveries)
    s.nextAt = recoveries[1]
    s.remaining = math.max(0, s.limit-s.used)
    if s.remaining == 0 then s.readyAt = recoveries[s.used-s.limit+1] end
    return s
end
