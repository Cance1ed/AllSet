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

local function sameDungeon(a,b)
    return a and a.map==b.map and (a.kind or "party")==b.kind
        and (not a.difficulty or not b.difficulty or a.difficulty==b.difficulty)
end

local function sameWing(a,b)
    return not a.wing or not b.wing or a.wing==b.wing
end

local function keepKills(to,from,since)
    for id,at in pairs(from.kills or {}) do
        if not since or at>=since then
            to.kills=to.kills or {}
            to.kills[id]=math.max(to.kills[id] or 0,at)
            if since then from.kills[id]=nil end
        end
    end
end

-- Only reconcile past, positively identified duplicates. Preserve saved
-- manual corrections, confirmed resets, different characters and old timers.
local function reconcile(db,visit)
    local seen={}
    local player=I.PlayerName()
    for _,run in ipairs(db.runs) do
        if run.kind=="party" and run.player==player and player and run.uid and run.uid~="0"
            and not run.ignored and not run.splitFrom then
            local previous=seen[run.uid]
            if previous and sameDungeon(previous,run) and sameWing(previous,run) and previous.left
                and previous.left<=run.entered and I.Expires(previous,db.settings)>run.entered
                and (run.reason=="队伍变化" or run.reason=="新实例" or run.reason=="进入副本") then
                previous.ignored=true
                run.entered=previous.entered
                keepKills(run,previous)
                if visit.lastID==previous.id then visit.lastID=run.id end
            end
            seen[run.uid]=run
        end
    end
end

-- Only the current visit belongs to the character. Adopt the first
-- character's preferences once, never replace them on later logins.
local checkedVisit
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
    local visit=AllSetDB.instanceGuardVisit
    -- Previous versions could leave a character inside a raid visit.
    -- Detach only that obsolete cursor. Keep the account's saved lockouts.
    if checkedVisit~=visit then
        checkedVisit=visit
        reconcile(db,visit)
        if visit.lastID then
            for _,run in ipairs(db.runs) do
                if run.id==visit.lastID and run.kind=="raid" then
                    visit.lastID,visit.group,visit.reset,visit.reentry,visit.departed=nil,nil,nil,nil,nil
                    break
                end
            end
        end
    end
    return db,db.settings,visit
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

-- Compare peers, not the player or party leader. Losing a single teammate or
-- changing leader is not evidence of a different instance.
local function changedParty(previous, current)
    if not previous or not current or not next(previous) or not next(current) then return false end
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
        series=family(zone),reason=reason,wing=zone.wing})
    visit.lastID, visit.group = run.id, zone.group
    visit.reset, db.blockedUntil, visit.reentry, visit.departed = nil, nil, nil, nil
    visit.corpse=nil
    return "new"
end

function I.Suspend()
    local db,_,visit=I.DB()
    local last=lastRun(db,visit)
    if last and not last.left then last.suspended=I.Now() end
end

-- The most recently visited map is not necessarily the one we are
-- returning to. Only reuse an unexpired copy owned by this character.
local function priorVisit(db,zone,now,uid)
    local owner,player=I.Character(),I.PlayerName()
    for i=#db.runs,1,-1 do
        local run=db.runs[i]
        if run.left and not run.ignored and run.kind=="party" and sameDungeon(run,zone)
            and sameWing(run,zone) and (not uid or run.uid==uid)
            and mine(run,owner,player) and I.Expires(run,db.settings)>now then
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
    -- A direct transfer to a raid still closes the previous dungeon.
    local dungeon = zone.kind=="party" and zone.map and zone.map>0 and not excluded[zone.name]
    local same=sameDungeon(last,zone)
    if last and not last.left then
        if dungeon and same then
            if last.suspended then last.suspended=nil; return "resume" end
            return "stay"
        end
        local exiting=not last.ignored and not last.suspended
        last.left = last.suspended or now
        last.suspended = nil
        visit.reentry = nil
        visit.corpse=zone.ghost or nil
        if not dungeon and exiting then return "exit" end
    end
    if not dungeon then return "outside" end
    if same and visit.reset then return start(db,visit,zone,now,"重置后进入") end
    if not same then
        last=not visit.reset and priorVisit(db,zone,now)
        if not last then return start(db,visit,zone,now,"进入副本") end
        visit.lastID,visit.group,visit.departed,visit.corpse=last.id,nil,nil,nil
    elseif last.ignored then return start(db,visit,zone,now,"进入副本") end
    -- Resurrection can happen before the delayed load callback. A transient
    -- solo roster during zoning must never erase the last known party.
    local ghost=not visit.departed and (zone.ghost or visit.corpse)
    local group=zone.group
    local incomplete=not visit.departed and visit.group and next(visit.group) and (not group or not next(group))
    if not ghost and not sameWing(last,zone) then return start(db,visit,zone,now,"切换分区") end
    if not ghost and I.Expires(last,cfg)<=now then return start(db,visit,zone,now,"间隔一小时") end
    local full=I.Status().remaining==0
    if not ghost and ((visit.departed and group and not next(group))
        or (changedParty(visit.group,group) and (visit.departed or not full))) then
        return start(db,visit,zone,now,"队伍变化")
    end
    visit.reentry = {left=last.left,entered=now,waitForKill=full or incomplete,ghost=ghost,unknownCopy=not last.uid,
        previousReturn=last.returnedAt}
    if group and next(group) and not ghost then visit.group=group end
    visit.departed,visit.corpse=nil,nil
    last.left,last.returnedAt=nil,now
    return "return"
end

-- Restore the first exit and the actual next entry, even if the new
-- copy is only identified well into the second run.
local function splitReturn(db,visit,last,uid,reason)
    local back=visit.reentry
    last.left,last.returnedAt=back.left,back.previousReturn
    if back.unknownCopy then last.uid=nil end
    start(db,visit,{map=last.map,name=last.name,kind=last.kind,difficulty=last.difficulty,
        wing=last.wing,group=visit.group},back.entered,reason)
    local current=lastRun(db,visit)
    current.uid=uid
    keepKills(current,last,back.entered)
    return current
end

-- Map IDs identify the dungeon, not the copy. Compare zone UIDs only
-- across separate visits, never across individual mobs or spell casts.
function I.ObserveInstance(uid)
    local db, _, visit = I.DB()
    local last = lastRun(db,visit)
    if not last or last.left or last.ignored or not uid or uid=="0" then return end
    local reentry=visit.reentry
    if reentry and reentry.ghost then
        if not last.uid then last.uid=uid end
        visit.reentry=nil
        return
    end
    if last.uid~=uid and (reentry or not last.uid and last.reason=="队伍变化") then
        local old=priorVisit(db,last,reentry and reentry.entered or last.entered,uid)
        if old then
            if reentry then
                last.left,last.returnedAt=reentry.left,reentry.previousReturn
                keepKills(old,last,reentry.entered)
            else
                -- A roster change was provisional until the copy was seen.
                last.ignored,last.left=true,last.entered
                keepKills(old,last)
            end
            old.left,old.suspended,old.returnedAt=nil,nil,reentry and reentry.entered or last.entered
            visit.lastID,visit.reentry=old.id,nil
            return false,true
        end
    end
    if reentry and reentry.unknownCopy then
        last.uid=uid
        return
    end
    if last.uid and reentry and last.uid~=uid then
        -- A single sample at capacity or during a roster gap is not
        -- sufficient proof. A later repeated boss kill can confirm it.
        if reentry.waitForKill then reentry.candidate=uid;return end
        splitReturn(db,visit,last,uid,"新实例")
        return true
    end
    if not last.uid then last.uid=uid end
    visit.reentry=nil
end

-- Fallback for non-leaders when the reset message and a comparable
-- instance ID are both missing. Wipes and duplicate kill events do not count.
function I.DungeonKill(id)
    if type(id)~="number" or id<=0 then return end
    local db,_,visit=I.DB()
    local run=lastRun(db,visit)
    if not run or run.kind~="party" or run.left or run.ignored or run.suspended then return end
    local back=visit.reentry
    local previous=run.kills and run.kills[id]
    local fresh=back and not back.ghost and previous and previous<back.entered
    if fresh then
        run=splitReturn(db,visit,run,back.candidate or back.unknownCopy and run.uid or nil,"重新击败首领")
    end
    run.kills=run.kills or {}
    run.kills[id]=I.Now()
    return fresh
end

local function resetLine(template,text,last)
    if type(template)~="string" or template=="" then return false end
    local function matches(name)
        local line=template:gsub("%%1%$s",function() return name end)
        line=line:gsub("%%s",function() return name end)
        return line==text
    end
    return matches(last.name) or (last.series and last.series~=last.name and matches(last.series))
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
    if resetLine(INSTANCE_RESET_FAILED,text,last) or resetLine(INSTANCE_RESET_FAILED_ZONING,text,last)
        or resetLine(INSTANCE_RESET_FAILED_OFFLINE,text,last)
        or text:find("无法重置",1,true) or text:find("重置失败",1,true) or lower:find("cannot reset",1,true) then return end
    local named=text:find(last.name,1,true) or (last.series and text:find(last.series,1,true))
        or text:find("所有副本",1,true) or lower:find("all instances",1,true)
    if resetLine(INSTANCE_RESET_SUCCESS,text,last) or (named and (text:find("已被重置",1,true)
        or text:find("已经被重置",1,true) or text:find("已经重置",1,true)
        or text:find("已重置",1,true) or lower:find("has been reset",1,true))) then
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

local function secondsOfDay(value)
    local h,m,s=value:match("^(%d%d?):(%d%d):(%d%d)$")
    if not h or tonumber(h)>23 or tonumber(m)>59 or tonumber(s)>59 then return end
    return tonumber(h)*3600+tonumber(m)*60+tonumber(s)
end

-- Repair a completed visit when an older version merged two copies. Use
-- the character's local clock, including runs that cross midnight.
function I.SplitLast(name,exitTime,entryTime)
    local db,_,visit=I.DB()
    local run=lastRun(db,visit)
    if not run or run.ignored or run.kind~="party" or not run.left or not name
        or run.name:lower()~=name:lower() or run.entered<=I.Now()-86400 then return false end
    local first,second=secondsOfDay(exitTime or ""),secondsOfDay(entryTime or "")
    if not first or not second then return false end
    local origin=secondsOfDay(date("%H:%M:%S",run.entered))
    local left=run.entered+(first-origin)%86400
    local entered=run.entered+(second-origin)%86400
    if not (run.entered<left and left<entered and entered<run.left) then return false end
    -- A later manual correction may already have accounted for this run.
    for i=#db.runs,1,-1 do
        local other=db.runs[i]
        if other==run then break end
        if other.kind~="raid" and not other.ignored and mine(other,I.Character(),I.PlayerName()) then return false end
    end
    local nextRun=append(db,{owner=run.owner,kind=run.kind,map=run.map,name=run.name,series=run.series,
        wing=run.wing,difficulty=run.difficulty,entered=entered,left=run.left,splitFrom=run.id,reason="手动拆分"})
    run.left=left
    visit.lastID=nextRun.id
    return true
end

function I.Correct(delta)
    local db,_,visit=I.DB()
    local owner,now,player=I.Character(),I.Now(),I.PlayerName()
    if delta==-1 then
        for i=#db.runs,1,-1 do
            local row=db.runs[i]
            if row.kind~="raid" and mine(row,owner,player) and not row.ignored and (row.left or now)>now-86400 then
                if row.splitFrom and row.left and row.id==visit.lastID then
                    for j=i-1,1,-1 do
                        local original=db.runs[j]
                        if original.id==row.splitFrom and mine(original,owner,player) then
                            original.left,visit.lastID=row.left,original.id
                            table.remove(db.runs,i)
                            return true
                        end
                    end
                end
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
        -- Old dungeon rows and manual corrections may have no kind.
        if run.kind~="raid" and not run.ignored and (run.left or run.entered) > now-86400 then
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
    -- The HUD describes occupied slots. Manual entries, explicit resets
    -- and lowering the limit can produce more real records than slots.
    s.occupied = math.min(s.used,s.limit)
    s.remaining = math.max(0, s.limit-s.used)
    if s.remaining == 0 then s.readyAt = recoveries[s.used-s.limit+1] end
    return s
end
