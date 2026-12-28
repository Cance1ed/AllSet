local _,B=...
local R={}
B.Raid=R

function R.Config()
    local db=B.DB()
    db.raidTeam=db.raidTeam or {}
    local c=db.raidTeam
    c.checks=c.checks or {}
    c.extra=c.extra or {}
    c.skills=c.skills or {}
    return c
end

function R.Public(v)
    if issecretvalue and issecretvalue(v) then return false end
    if canaccessvalue and not canaccessvalue(v) then return false end
    return type(v)~="table" or not canaccesstable or canaccesstable(v)
end
local public=R.Public
function R.Read(fn,...)
    if not fn then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) then
        if public(b) then return a,b end
        return a
    end
end
local read=R.Read
local function blocked(fn,...)
    if not fn then return false end
    local ok,v=pcall(fn,...)
    return not ok or not public(v) or v==true or v==1
end
function R.Paused(check)
    local types=Enum and Enum.AddOnRestrictionType
    if types and types.Encounter and C_RestrictedActions
        and blocked(C_RestrictedActions.IsAddOnRestrictionActive,types.Encounter) then return true end
    if check then return InCombatLockdown() or blocked(C_Secrets and C_Secrets.ShouldAurasBeSecret) end
    return blocked(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown)
        or blocked(C_Secrets and C_Secrets.ShouldSpellCooldownsBeSecret)
end

-- Keep the player once, including in raids. Missing or incomplete unit
-- tokens are not invented as members and cannot submit cooldown data.
function R.Roster()
    local team={classes={},byUnit={},byGuid={},names={}}
    local function addName(s,m)
        if not s or s=="" then return end
        if team.names[s]~=nil and team.names[s]~=m then team.names[s]=false else team.names[s]=m end
    end
    local function add(unit)
        if not read(UnitExists,unit) then return end
        local guid=read(UnitGUID,unit)
        if guid and team.byGuid[guid] then team.byUnit[unit]=team.byGuid[guid];return end
        if unit~="player" and read(UnitIsUnit,unit,"player") then team.byUnit[unit]=team.byUnit.player;return end
        local _,class=read(UnitClass,unit)
        local name,realm=read(UnitName,unit)
        local full=read(GetUnitName,unit,true)
        if not name or name=="" then name="未知成员" end
        local label=realm and realm~="" and (name.."-"..realm) or name
        local m={unit=unit,guid=guid,class=class,name=label,me=unit=="player"}
        team[#team+1]=m
        team.byUnit[unit]=m
        if guid then team.byGuid[guid]=m end
        if class then team.classes[class]=true end
        addName(name,m);addName(label,m);addName(full,m)
        if realm and realm~="" then addName(name.." "..realm,m) end
    end
    add("player")
    local raid=read(IsInRaid)
    local count=read(GetNumGroupMembers) or 0
    for i=1,(raid and math.min(40,count) or math.min(4,count-1)) do add((raid and "raid" or "party")..i) end
    return team
end

function R.Unavailable(m,check)
    if not m.guid or not m.class then return "unknown" end
    local online=read(UnitIsConnected,m.unit)
    if online==false then return "offline" end
    if online==nil then return "unknown" end
    local ok,dead=pcall(UnitIsDeadOrGhost,m.unit)
    if not ok or not public(dead) then return "unknown" end
    if dead then return "dead" end
    if check and not m.me then
        local visible=read(UnitIsVisible,m.unit)
        if visible==nil then return "unknown" end
        if not visible then return "far" end
    end
end

local function ids(keys,extra)
    local index,all={},{}
    local function add(id)
        if not index[id] then index[id]=true;all[#all+1]=id end
    end
    for _,key in ipairs(keys) do
        for _,id in ipairs(B.byKey[key].auras or {}) do add(id) end
    end
    for _,id in ipairs(extra or {}) do add(id) end
    return all
end
-- Only active effects count. Scroll use is distinct from equivalent stats
-- supplied by a class spell or an elixir, and from a weapon imbue cast.
local scrollKeys={"scroll1","scroll2","scroll3","scroll4","scroll5","scroll6"}
local scrollStats={}
for _,key in ipairs(scrollKeys) do
    local group=B.byKey[key]
    for stat,value in pairs(B.bonuses[group.items[1]]) do
        scrollStats[#scrollStats+1]={stat=stat,label=group.label:gsub("卷轴",""),ids=B.AtLeast(stat,value)}
    end
end
local defs={
    {key="flask",label="合剂",ids=ids({"flask"}),icon=17626,
        hint="经典及海加尔山长效合剂，不含石化合剂。"},
    {key="elixir",label="药剂（小药）",ids=ids({"agi","str","ap","melee","power","shadow","holy","fire","frost","nature",
        "heal","mp5","int","spirit","health","armor","hp5","arthas","zone","ember","chill"},
        {11328,3160,3164,3219,2374,2367,3166,673,3220,3222,11406,11349,8212,26276,16327,
         1250984,1250922,1250924,1250925,1250974,1250976,1250978,
         1327736,1327737,1327738,1327751,1327753,1328032}),icon=17538,multi=true,
        hint="任一药剂或小药即可，含火酒、魂能、赞扎和诅咒之地增益。多种并存时优先显示最早到期的一种。"},
    {key="scroll",label="属性卷轴",ids=ids(scrollKeys,{8091,8094,8095,8096,8097,8098,8099,8100,8101,
        8112,8113,8114,8115,8116,8117,8118,8119,8120,1327754}),icon=12174,optional=true,multi=true,
        hint="统计保护、精神、耐力、智力、敏捷、力量卷轴和无尽坚韧卷轴。其他来源的同档属性仅供参考，不计为使用卷轴。"},
    {key="food",label="食物（饱食）",ids=ids({"food"},{18141,18194,18222,22730}),icon=24870,
        hint="只认进食后获得的增益，不含酒类。正在进食的成员暂不计为缺失。"},
    {key="familiar",label="魔宠卷轴",ids=ids({"familiar"}),icon=1302303,optional=true,class="MAGE",
        hint="仅检查法师的猫、青蛙或老鼠魔宠。魔宠不代替药剂。"},
    {key="fort",label="耐力",ids=ids({"fort"}),provider="PRIEST",icon=1243},
    {key="wild",label="野性印记",ids=ids({"wild"}),provider="DRUID",icon=1126},
    {key="intellect",label="奥术智慧",ids=ids({"intellect"}),provider="MAGE",mana=true,icon=1459},
    {key="blessing",label="任意祝福",ids=ids({"blessing"}),provider="PALADIN",icon=25898},
    {key="divineSpirit",label="神圣之灵",ids=ids({"divineSpirit"}),provider="PRIEST",mana=true,optional=true,icon=14752},
    {key="shadowWard",label="暗影防护",ids=ids({"shadowWard"}),provider="PRIEST",optional=true,icon=976},
    {key="protection",label="防护药水",ids={17543,17544,17545,17546,17548,17549,7233,7239,7242,7245,7254},optional=true,icon=17543},
}
for _,key in ipairs({"might","wisdom","kings"}) do
    local def=B.Blessings and B.Blessings.spells[key]
    if def then
        local list={}
        for _,group in ipairs({def.normal,def.greater}) do
            for _,id in ipairs(group) do list[#list+1]=id end
        end
        defs[#defs+1]={key=key,label=def.label.."祝福",ids=list,provider="PALADIN",optional=true,
            mana=key=="wisdom",physical=key=="might",icon=def.greater[1]}
    end
end
function R.Checks()
    local all={}
    for i,d in ipairs(defs) do all[i]=d end
    for _,id in ipairs(R.Config().extra) do
        local label=read(C_Spell and C_Spell.GetSpellName or GetSpellInfo,id)
        all[#all+1]={key="custom"..id,label=label or ("法术 "..id),ids={id},custom=id,icon=id}
    end
    return all
end
function R.AddCheck(id)
    id=tonumber(id)
    if not id or id~=math.floor(id) or id<1 or id>2147483647 then return false end
    if C_Spell and C_Spell.DoesSpellExist and not read(C_Spell.DoesSpellExist,id) then return false end
    local c=R.Config()
    if #c.extra>=12 then return false end
    for _,n in ipairs(c.extra) do if n==id then return false end end
    c.extra[#c.extra+1]=id
    return true
end
function R.RemoveCheck(id)
    local c=R.Config()
    for i,n in ipairs(c.extra) do if n==id then table.remove(c.extra,i);c.checks["custom"..id]=nil;return end end
end
local cache={}
function R.Invalidate(unit)
    if unit then cache[unit]=nil else cache={} end
end

local function expiresFirst(a,b)
    if a.left==b.left then return a.id<b.id end
    return (a.left or math.huge)<(b.left or math.huge)
end
local function equivalent(auras,now,noMana,physical)
    local labels={}
    for _,g in ipairs(scrollStats) do
        if not (noMana and (g.stat=="int" or g.stat=="spirit")) and
            not (not physical and (g.stat=="str" or g.stat=="agi")) then
            for _,id in ipairs(g.ids) do
                if auras[id]==0 or (auras[id] or 0)>now then
                    labels[#labels+1]=g.label
                    break
                end
            end
        end
    end
    return table.concat(labels,"、")
end
local function classify(d,auras,now,limit,r)
    local best
    for _,id in ipairs(d.ids) do
        local t=auras[id]
        if t and (t==0 or t>now) then
            if d.hint then
                r.effects=r.effects or {}
                r.effects[#r.effects+1]={id=id,left=t>0 and t-now or nil}
            elseif not best or t==0 or (best>0 and t>best) then best=t end
        end
    end
    if r.effects then
        r.count=#r.effects
        r.partial=auras.unknown or auras.truncated
        if r.count>1 then table.sort(r.effects,expiresFirst) end
        -- Independent elixirs/scrolls may need a refresh even if another
        -- remains. Interchangeable food/flask effects use the longest timer.
        r.primary=r.effects[d.multi and 1 or r.count]
        local left=r.primary.left
        return left and left<=limit and "soon" or "ok",left
    end
    if best==0 then return "ok" end
    if best then return best-now<=limit and "soon" or "ok",best-now end
    if d.key=="food" and auras.mealEnd and auras.mealEnd>now then
        return "eating",auras.mealEnd-now
    end
    return (auras.unknown or auras.truncated) and "unknown" or "missing"
end
function R.Audit(team,force)
    if R.Paused(true) then return nil end
    local now,limit=GetTime(),B.Threshold()
    local out={byKey={},team=team,now=now,members={},complete=0,incomplete=0}
    local settings=R.Config().checks
    for _,d in ipairs(R.Checks()) do
        local choice=settings[d.key]
        local enabled=choice==true or (choice==nil and not d.optional and (not d.provider or team.classes[d.provider]))
        local row={def=d,enabled=enabled or false,total=0,ok=0,missing=0,unknown=0,soon=0,detail={}}
        out[#out+1]=row
        out.byKey[d.key]=row
    end
    for _,m in ipairs(team) do
        local unavailable=R.Unavailable(m,true)
        if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex or UnitBuff) then unavailable=unavailable or "unknown" end
        local missing,soon,unknown={},{},{}
        local checked=0
        local c=cache[m.unit]
        if unavailable then
            R.Invalidate(m.unit)
        elseif not c or force or c.guid~=m.guid or now-c.at>=4 then
            local ok,auras=pcall(B.ReadAuras,m.unit)
            c={guid=m.guid,at=now,auras=ok and auras or {unknown=true}}
            cache[m.unit]=c
        end
        local noMana=m.class=="WARRIOR" or m.class=="ROGUE"
        local physical=noMana or m.class=="HUNTER" or m.class=="PALADIN" or m.class=="SHAMAN" or m.class=="DRUID"
        for _,row in ipairs(out) do
            local d=row.def
            if not (d.mana and noMana) and not (d.physical and not physical) and (not d.class or d.class==m.class) then
                local state,left=unavailable
                local r={member=m}
                if not state then
                    state,left=classify(d,c.auras,now,limit,r)
                    if d.key=="scroll" and state=="missing" then
                        r.equivalent=equivalent(c.auras,now,noMana,physical)
                    end
                end
                if row.enabled then
                    checked=checked+1
                    if state=="missing" then missing[#missing+1]=d.label
                    elseif state=="soon" then soon[#soon+1]=d.label
                    elseif state~="ok" then unknown[#unknown+1]=d.label end
                end
                r.state,r.left=state,left
                row.detail[#row.detail+1]=r
                row.total=row.total+1
                if state=="missing" then row.missing=row.missing+1
                elseif state=="soon" or state=="ok" then
                    row.ok=row.ok+1
                    if state=="soon" then row.soon=row.soon+1 end
                else row.unknown=row.unknown+1 end
            end
        end
        local state=unavailable or (#missing>0 and "missing" or (#unknown>0 or checked==0) and "unknown"
            or #soon>0 and "soon" or "ok")
        if state=="ok" then out.complete=out.complete+1 end
        if state=="missing" then out.incomplete=out.incomplete+1 end
        out.members[#out.members+1]={member=m,state=state,missingText=table.concat(missing,"、"),
            hasUnknown=#unknown>0 or state=="unknown",hasSoon=#soon>0,
            unknownText=table.concat(unknown,"、"),soonText=table.concat(soon,"、"),missing=#missing}
    end
    return out
end
