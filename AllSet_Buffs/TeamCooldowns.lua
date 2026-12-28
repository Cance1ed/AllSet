local _,B=...
local R=B.Raid
local read,public=R.Read,R.Public
R.skills,R.skillsByID={},{}
R.prefix="AllSetCD1"
-- These are baselines for observed casts, never a claim about a peer's
-- talents. Only the owner can report an actual cooldown.
local function skill(class,label,cd,ids,category,optional)
    local d={class=class,label=label,cd=cd,ids=ids,id=ids[1],category=category,optional=optional}
    R.skills[#R.skills+1]=d
    for _,id in ipairs(ids) do R.skillsByID[id]=d end
end
skill("DRUID","复生",1800,{20484,20739,20742,20747,20748},"支援")
skill("DRUID","激活",360,{29166},"支援")
skill("PRIEST","能量灌注",180,{10060},"支援")
skill("DRUID","宁静",300,{740,8918,9862,9863},"支援")
skill("SHAMAN","法力之潮图腾",300,{16190,17354,17359,1325256},"支援")
skill("PALADIN","圣疗术",1200,{633,2800,10310},"支援")
skill("WARLOCK","灵魂石复活",1800,{20707,20762,20763,20764,20765},"支援")
skill("SHAMAN","复生",3600,{20608,21169},"支援")
skill("PALADIN","神圣干涉",3600,{19752},"支援",true)
skill("PALADIN","保护祝福",300,{1022,5599,10278},"减伤")
skill("PALADIN","自由祝福",20,{1044},"减伤")
skill("PRIEST","防护恐惧结界",180,{6346},"减伤")
skill("WARRIOR","盾墙",900,{871},"减伤")
skill("WARRIOR","破釜沉舟",180,{12975},"减伤")
skill("DRUID","树皮术",60,{22812},"减伤")
skill("DRUID","狂暴回复",180,{22842,22895,22896},"减伤")
skill("PALADIN","圣殿骑士壁垒",300,{1311015},"减伤")
skill("PALADIN","圣盾术",300,{642,1020},"减伤")
skill("MAGE","寒冰屏障",300,{11958},"减伤")
skill("ROGUE","闪避",300,{5277},"减伤",true)
skill("HUNTER","威慑",300,{19263},"减伤",true)
skill("WARRIOR","挑战怒吼",600,{1161},"控场")
skill("DRUID","挑战咆哮",600,{5209},"控场")
skill("MAGE","法术反制",30,{2139},"控场",true)
skill("ROGUE","脚踢",10,{1766,1767,1768,1769},"控场",true)
skill("WARRIOR","拳击",10,{6552,6554},"控场",true)
skill("PALADIN","制裁之锤",60,{853,5588,5589,10308},"控场",true)
skill("HUNTER","冰冻陷阱",30,{1499,14310,14311},"控场",true)

function R.Tracking(d)
    local pick=R.Config().skills[d.id]
    if pick==nil then return not d.optional end
    return pick
end
local events,peers={},{}
local lastSent,lastText,registered
function R.PauseCooldowns()
    events,peers,lastSent,lastText={},{},nil,nil
end
function R.SetTeam(team)
    R.team=team
    for guid in pairs(events) do if not team.byGuid[guid] then events[guid]=nil end end
    for guid in pairs(peers) do if not team.byGuid[guid] then peers[guid]=nil end end
end
function R.RecordCast(unit,id)
    if not public(unit) or not public(id) or type(id)~="number" or R.Paused() then return false end
    local d=R.skillsByID[id]
    local m=R.team and R.team.byUnit[unit]
    if not m or not m.guid or not d or d.class~=m.class or read(UnitGUID,unit)~=m.guid then return false end
    local data=events[m.guid] or {}
    events[m.guid]=data
    data[d.id]=GetTime()
    return true
end
local function own(d,now)
    local id
    for i=#d.ids,1,-1 do
        local ok,known=pcall(B.KnownSpell,d.ids[i])
        if ok and public(known) and known then id=d.ids[i];break end
    end
    if not id then
        if d.id==20707 or not (IsPlayerSpell or IsSpellKnown or C_SpellBook) then return "unknown" end
        return "unlearned"
    end
    if C_Secrets and C_Secrets.ShouldSpellCooldownBeSecret then
        local secret=read(C_Secrets.ShouldSpellCooldownBeSecret,id)
        if secret~=false then return "unknown" end
    end
    local fn=C_Spell and C_Spell.GetSpellCooldown or GetSpellCooldown
    if not fn then return "unknown" end
    local ok,start,duration,enabled=pcall(fn,id)
    if not ok or not public(start) then return "unknown" end
    if type(start)=="table" then
        duration,enabled,start=start.duration,start.isEnabled,start.startTime
    end
    if not public(start) or not public(duration) or not public(enabled)
        or type(start)~="number" or type(duration)~="number" or enabled==false or enabled==0 then
        return "unknown"
    end
    if duration>1.6 and start+duration>now then return "cooling",start+duration-now end
    return "ready",0
end
local function availability(m)
    local absent=R.Unavailable(m,false)
    if absent then return absent end
    if read(UnitGUID,m.unit)~=m.guid then return "unknown" end
end
local function sample(m,d,now,absent)
    if absent then return absent end
    local stamp=events[m.guid] and events[m.guid][d.id]
    local estimate=stamp and stamp+d.cd-now
    if m.me then
        local status,left=own(d,now)
        if status=="cooling" or (status=="ready" and not (stamp and now-stamp<1)) then return status,left,"self" end
        if not estimate or estimate<=0 then return status,nil,"self" end
    elseif R.Config().sync~=false then
        local data=peers[m.guid] and peers[m.guid][d.id]
        if data and (not stamp or data.at>stamp) then
            if data.ends>now then return "cooling",data.ends-now,"sync" end
            if now-data.at<45 then return "ready",0,"sync" end
            return "unknown"
        end
    end
    if estimate and estimate>0 then return "estimate",estimate,"cast" end
    return "unknown"
end
function R.Cooldown(m,d,now)
    if R.Paused() then return "paused" end
    return sample(m,d,now,availability(m))
end

local function channel()
    if not R.team or #R.team<2 then return end
    if LE_PARTY_CATEGORY_INSTANCE and read(IsInGroup,LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if read(IsInRaid) then return "RAID" end
    if read(IsInGroup) then return "PARTY" end
end
function R.Register()
    if registered then return true end
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        local ok,v=pcall(C_ChatInfo.RegisterAddonMessagePrefix,R.prefix)
        registered=ok and v~=false
    end
    return registered
end
function R.Send(force)
    if R.Config().sync==false or R.Paused() or not R.Register() then return end
    local where=channel()
    local me=R.team and R.team.byUnit.player
    if not where or not me or not me.guid or not C_ChatInfo.SendAddonMessage then return end
    local now=GetTime()
    if lastSent and now-lastSent<2 then return end
    local values={}
    for _,d in ipairs(R.skills) do
        if d.class==me.class then
            local state,left=R.Cooldown(me,d,now)
            if state=="ready" or state=="cooling" then
                values[#values+1]=d.id.."="..math.ceil(left)
            end
        end
    end
    if #values==0 then return end
    local msg="1;"..table.concat(values,";")
    if #msg>230 or (not force and msg==lastText and lastSent and now-lastSent<25) then return end
    local ok,res=pcall(C_ChatInfo.SendAddonMessage,R.prefix,msg,where)
    if ok and res~=false then lastSent,lastText=now,msg end
end

-- A sender can only report their own class spells. No transmitted GUIDs,
-- target names, commands or account identifiers.
function R.Receive(prefix,text,where,sender)
    if not public(prefix) or prefix~=R.prefix or not public(text) or type(text)~="string"
        or #text>230 or not public(where) or not public(sender) or type(sender)~="string"
        or R.Config().sync==false or R.Paused() or not where or where~=channel() then return false end
    local m=R.team.names[sender]
    if m==nil then
        local short,realm=sender:match("^([^%-]+)%-(.+)$")
        if realm and (realm==read(GetNormalizedRealmName) or realm==read(GetRealmName)) then m=R.team.names[short] end
    end
    if not m or m.me or not m.guid or read(UnitGUID,m.unit)~=m.guid then return false end
    if not text:match("^1;%d") or text:find(";;",1,true) or text:sub(-1)==";" then return false end
    local received,now={},GetTime()
    for item in text:sub(3):gmatch("[^;]+") do
        local id,left=item:match("^(%d+)=(%d+)$")
        id,left=tonumber(id),tonumber(left)
        local d=R.skillsByID[id]
        if not d or id~=d.id or received[id] or d.class~=m.class or left>math.max(d.cd*2,120) then return false end
        received[id]={at=now,ends=now+left}
    end
    if not next(received) then return false end
    peers[m.guid]=received
    return true
end

function R.CooldownRows(team)
    local now,rows=GetTime(),{}
    local paused=R.Paused()
    local status={}
    for _,m in ipairs(team) do status[m]=paused and "paused" or availability(m) end
    for _,d in ipairs(R.skills) do
        if R.Tracking(d) then
            for _,m in ipairs(team) do
                if d.class==m.class then
                    local state,left,source=sample(m,d,now,status[m])
                    if state~="unlearned" then
                        rows[#rows+1]={skill=d,member=m,state=state,left=left,source=source}
                    end
                end
            end
        end
    end
    local function order(r)
        if r.state=="cooling" or r.state=="estimate" then return 1 end
        return r.state=="ready" and 2 or 3
    end
    table.sort(rows,function(a,b)
        local x,y=order(a),order(b)
        if x~=y then return x<y end
        if a.left~=b.left then return (a.left or 0)<(b.left or 0) end
        if a.skill.id~=b.skill.id then return a.skill.id<b.skill.id end
        return a.member.name<b.member.name
    end)
    rows.bySkill={}
    for _,r in ipairs(rows) do
        local record=rows.bySkill[r.skill]
        if not record then
            record={def=r.skill,list={},ok=0,total=0,active=0}
            rows.bySkill[r.skill]=record
        end
        record.list[#record.list+1]=r
        record.total=record.total+1
        if r.state=="ready" then record.ok=record.ok+1 end
        if r.state=="estimate" or r.state=="cooling" then record.active=record.active+1 end
    end
    return rows
end
