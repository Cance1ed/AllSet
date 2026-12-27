local _, I = ...
AllSetCore.InstanceGuard = I

-- Store wall-clock times. GetTime() restarts on login and is not suitable for saved runs.
function I.Now()
    return GetServerTime and GetServerTime() or time()
end

function I.Character()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- Keep dungeon owner keys stable for running timers. Forever returns a
-- surname separately and can leave GetRealmName() empty.
function I.PlayerName()
    local first,last=UnitName("player")
    if (issecretvalue and issecretvalue(first)) or not first or first=="" then return end
    if not (issecretvalue and issecretvalue(last)) and type(last)=="string" and last~="" then
        return first.." "..last
    end
    local realm=GetRealmName()
    if realm and realm~="" then return first.."-"..realm end
    local full=GetUnitName and GetUnitName("player",true)
    if not (issecretvalue and issecretvalue(full)) and type(full)=="string" and full~="" then
        return full
    end
    return first
end

function I.OwnerLabel(run)
    return run.player or (run.owner:gsub("%-$",""))
end

-- Only the current visit belongs to the character. Adopt the first
-- character's preferences once, never replace them on later logins.
function I.DB()
    local db=AllSetCore.InstanceLedger()
    local old=AllSetDB.instanceGuard
    if not db.settings then
        local cfg=old or {}
        db.settings={
            limit=cfg.limit or 2, fromEnter=cfg.fromEnter==true, extraWarn=cfg.extraWarn==true,
            showHUD=cfg.showHUD~=false, locked=cfg.locked==true, sound=cfg.sound==true,
            x=cfg.x, y=cfg.y,
        }
        db.blockedUntil=db.blockedUntil or cfg.blockedUntil
    end
    if not AllSetDB.instanceGuardVisit then
        local visit=old or {}
        AllSetDB.instanceGuardVisit={lastID=visit.lastID,group=visit.group,reset=visit.reset,
            reentry=visit.reentry,departed=visit.departed}
    end
    AllSetDB.instanceGuard=nil
    return db,db.settings,AllSetDB.instanceGuardVisit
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

-- Older entries only have the short owner key. New entries include the
-- surname, so two characters sharing a first name cannot affect each other.
local function mine(run,owner,player)
    if run.player then return run.player==player end
    return run.owner==owner
end

local function lastRun(db, visit)
    if not visit.lastID then return end
    for i=#db.runs,1,-1 do
        if db.runs[i].id == visit.lastID and mine(db.runs[i],I.Character(),I.PlayerName()) then return db.runs[i] end
    end
end

local function sameDifficulty(a,b)
    return not a.difficulty or not b.difficulty or a.difficulty==b.difficulty
end

local function raidLock(db,zone,now)
    for _,r in ipairs(db.raids[I.PlayerName()] or {}) do
        if r.expires>now and (r.map==zone.map or r.name==zone.name) and sameDifficulty(r,zone) then
            return r.lockout
        end
    end
end

-- A new raid may acquire its lockout only after the first kill. Attach it
-- to the visit in progress without turning a saved-instance update into an entry.
function I.BindRaidLock()
    local db,_,visit=I.DB()
    local run=lastRun(db,visit)
    if run and run.kind=="raid" and not run.left and not run.lockout then
        run.lockout=raidLock(db,run,I.Now())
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
    run.player=I.PlayerName()
    run.id, db.nextID = db.nextID, db.nextID + 1
    db.runs[#db.runs+1] = run
    if #db.runs > 500 then table.remove(db.runs,1) end
    return run
end

local function start(db, visit, zone, now, reason)
    local run = append(db, {owner=I.Character(),map=zone.map,name=zone.name,entered=now,
        kind=zone.kind,difficulty=zone.difficulty,
        lockout=zone.kind=="raid" and raidLock(db,zone,now) or nil,
        series=family(zone),reason=reason,wing=zone.wing})
    visit.lastID, visit.group = run.id, zone.group
    visit.reset, db.blockedUntil, visit.reentry, visit.departed = nil, nil, nil, nil
    return "new"
end

function I.Suspend()
    local db,_,visit=I.DB()
    local last=lastRun(db,visit)
    if last and not last.left then last.suspended=I.Now() end
end

-- The same lockout can be revisited with a different roster or after
-- visiting another instance. Only reuse a visit within its counting window.
local function recentRaid(db,cfg,zone,now,lockout)
    local owner,player=I.Character(),I.PlayerName()
    for i=#db.runs,1,-1 do
        local run=db.runs[i]
        if run.kind=="raid" and run.map==zone.map and run.lockout==lockout and sameDifficulty(run,zone)
            and mine(run,owner,player) and not run.ignored and run.left and (zone.ghost or I.Expires(run,cfg)>now) then
            return run
        end
    end
end

function I.Visit(zone)
    local db, cfg, visit = I.DB()
    local now, last = I.Now(), lastRun(db, visit)
    for i=#db.runs,1,-1 do
        local run = db.runs[i]
        if (run.left or run.entered) <= now-86400 and (run ~= last or run.left) then
            table.remove(db.runs, i)
        end
    end
    local raid=zone.kind=="raid"
    local dungeon = (zone.kind=="party" or raid) and zone.map and zone.map>0 and not excluded[zone.name]
    local same=last and last.map==zone.map and (last.kind or "party")==zone.kind
        and (not raid or sameDifficulty(last,zone))
    if last and not last.left then
        if dungeon and same then
            if last.suspended then last.suspended=nil; return "resume" end
            return "stay"
        end
        local exiting=not last.ignored and not last.suspended
        last.left = last.suspended or now
        last.suspended = nil
        visit.reentry = nil
        if not dungeon and exiting then return "exit" end
    end
    if not dungeon then return "outside" end
    local lockout=raid and raidLock(db,zone,now)
    local prior=lockout and recentRaid(db,cfg,zone,now,lockout)
    if prior then
        prior.left=nil
        visit.lastID,visit.group=prior.id,zone.group
        visit.reentry,visit.departed,visit.reset,db.blockedUntil=nil,nil,nil,nil
        return "return"
    end
    if not same or last.ignored then return start(db,visit,zone,now,"进入副本") end
    if lockout and last.lockout and lockout~=last.lockout then return start(db,visit,zone,now,"新团本进度") end
    if visit.reset then return start(db,visit,zone,now,"重置后进入") end
    if not (raid and zone.ghost) and (changedParty(visit.group,zone.group) or (visit.departed and zone.group and not next(zone.group))) then
        return start(db,visit,zone,now,"队伍变化")
    end
    if not zone.ghost and last.wing and zone.wing and last.wing ~= zone.wing then
        return start(db,visit,zone,now,"切换分区")
    end
    if not zone.ghost and I.Expires(last,cfg)<=now then return start(db,visit,zone,now,"间隔一小时") end
    visit.reentry = not (raid and zone.ghost) and {left=last.left,entered=now} or nil
    visit.group, visit.departed = zone.group or visit.group, nil
    last.left = nil
    return "return"
end

-- Map IDs identify the dungeon, not the copy. A stable, readable zone UID
-- from the first matching creature is useful only across separate visits.
function I.ObserveInstance(uid)
    local db, _, visit = I.DB()
    local last = lastRun(db,visit)
    if not last or last.left or not uid or uid=="0" then return end
    local reentry=visit.reentry
    if last.uid and reentry and last.uid~=uid then
        last.left = reentry.left
        start(db,visit,{map=last.map,name=last.name,kind=last.kind,difficulty=last.difficulty,
            wing=last.wing,group=visit.group},reentry.entered,"新实例")
        lastRun(db,visit).uid=uid
        return true
    end
    if not last.uid then last.uid=uid end
    visit.reentry=nil
end

function I.Message(text,leaving)
    if (issecretvalue and issecretvalue(text)) or type(text)~="string" then return end
    local db,_,visit=I.DB()
    local lower=text:lower()
    if lower:find("too many instances",1,true) or text:find("副本太多",1,true)
        or text:find("副本次数过多",1,true) or text:find("副本的次数过多",1,true)
        or text:find("短时间内进入了过多的副本",1,true)
        or text:find("进入副本次数已达上限",1,true) or text:find("短时间内进入副本",1,true)
        or text:find("无法进入更多副本",1,true) then
        local now = I.Now()
        local s = I.Status()
        db.blockedUntil = s.readyAt or s.nextAt or now+3600
        return "blocked"
    end
    local last=lastRun(db,visit)
    if not last or (not last.left and not leaving) then return end
    if text:find("无法重置",1,true) or text:find("重置失败",1,true) or lower:find("cannot reset",1,true) then return end
    if not (text:find(last.name,1,true) or text:find(last.series,1,true)
        or text:find("所有副本",1,true) or lower:find("all instances",1,true)) then return end
    if text:find("已被重置",1,true) or text:find("已经被重置",1,true) or text:find("已经重置",1,true)
        or text:find("已重置",1,true) or lower:find("has been reset",1,true) then
        -- The server may confirm a reset before the delayed zone callback runs.
        if not last.left then I.Visit({kind="none"}) end
        visit.reset=true
        return "reset"
    end
end

function I.Expires(run, cfg)
    local start = cfg.fromEnter and run.entered or run.left or run.suspended
    return start and start + 3600
end

function I.Correct(delta)
    local db,_,visit=I.DB()
    local owner,now,player=I.Character(),I.Now(),I.PlayerName()
    if delta==-1 then
        for i=#db.runs,1,-1 do
            local row=db.runs[i]
            if mine(row,owner,player) and not row.ignored and (row.left or now)>now-86400 then
                -- Keep a tombstone for the current stay so a reload cannot undo the correction.
                if row.id==visit.lastID then row.ignored=true else table.remove(db.runs,i) end
                return true
            end
        end
        return false
    end
    if delta~=1 then return false end
    local last=lastRun(db,visit)
    if last and not last.left and last.ignored then
        last.ignored=nil
    else
        append(db,{owner=owner,entered=now,left=now,reason="手动补记",name="手动补记"})
    end
    return true
end

function I.Status()
    local db, cfg, visit = I.DB()
    local now, owner, player = I.Now(), I.Character(), I.PlayerName()
    local s = {used=0, daily=0, limit=cfg.limit, history={}, series={}}
    s.blockedUntil,s.reset=db.blockedUntil,visit.reset
    s.blocked = db.blockedUntil and db.blockedUntil > now
    s.canUndo=false
    local recoveries = {}
    for i=#db.runs,1,-1 do
        local run = db.runs[i]
        local own=mine(run,owner,player)
        if not run.ignored and (run.left or run.entered) > now-86400 then
            if own then s.canUndo=true end
            s.history[#s.history+1] = run
            if run.entered > now-86400 then s.daily = s.daily + 1 end
            if own and not run.left and not run.suspended then s.inside = run end
            local expires = I.Expires(run, cfg)
            if not expires or expires > now then
                s.used = s.used + 1
                if own then s.ownActive=true end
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
