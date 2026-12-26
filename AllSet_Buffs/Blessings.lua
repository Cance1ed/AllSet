local _,B=...
local P={}
B.Blessings=P

-- Cast IDs and all aura ranks in the same family. A different blessing,
-- even from another paladin, does not satisfy this assignment.
P.order={"might","wisdom","kings"}
P.spells={
    might={label="力量",normal={25291,19838,19837,19836,19835,19834,19740},greater={25916,25782}},
    wisdom={label="智慧",normal={25290,19854,19853,19852,19850,19742},greater={25918,25894}},
    kings={label="王者",normal={20217},greater={25898}},
}
P.classes={"WARRIOR","ROGUE","HUNTER","PALADIN","PRIEST","MAGE","WARLOCK","SHAMAN","DRUID"}
P.names={WARRIOR="战士",ROGUE="潜行者",HUNTER="猎人",PALADIN="圣骑士",PRIEST="牧师",
    MAGE="法师",WARLOCK="术士",SHAMAN="萨满",DRUID="德鲁伊"}
local physical={WARRIOR=true,ROGUE=true,HUNTER=true}
local family={}
for key,def in pairs(P.spells) do
    for _,list in ipairs({def.normal,def.greater}) do
        for _,id in ipairs(list) do family[id]=key end
    end
end
function P.IsPaladin() return select(2,UnitClass("player"))=="PALADIN" end

function P.Config()
    local c=B.Options()
    c.blessings=c.blessings or {classes={},players={}}
    return c.blessings
end

function P.Assign(who,key,individual)
    if InCombatLockdown() or not who or (key and key~="skip" and not P.spells[key]) then return false end
    local cfg=P.Config()
    local choices=individual and cfg.players or cfg.classes
    choices[who]=key
    if B.Invalidate then B.Invalidate() end
    return true
end

local function learned(ids)
    for _,id in ipairs(ids) do if B.KnownSpell(id) then return id end end
end

function P.Default(class,plan)
    local override=P.Config().classes[class]
    if override then return override end
    local preferred=physical[class] and "might" or "wisdom"
    local function has(key)
        if plan then return plan[key].normal end
        return learned(P.spells[key].normal)
    end
    if has(preferred) then return preferred end
    if has("kings") then return "kings" end
    if has("might") then return "might" end
    return preferred
end

local function inRange(id,unit)
    if unit=="player" then return true end
    local check=C_Spell and C_Spell.IsSpellInRange
    if not check then return true end
    local ok,near=pcall(check,id,unit)
    return ok and not (issecretvalue and issecretvalue(near)) and near~=false and near~=0
end

local cache={}
function P.Clear(unit)
    if unit then cache[unit]=nil else cache={} end
end

local function scanMember(unit,plan)
    if not UnitExists(unit) then return end
    local guid=UnitGUID(unit)
    if (issecretvalue and issecretvalue(guid)) or not guid then plan.incomplete=true;return end
    if plan.seen[guid] then return end
    plan.seen[guid]=true
    local _,class=UnitClass(unit)
    if not class then plan.incomplete=true;return end
    local name,realm=UnitName(unit)
    if issecretvalue and (issecretvalue(name) or issecretvalue(realm)) then name,realm="?",nil end
    local override=plan.config.players[guid]
    local key=override or P.Default(class,plan)
    if unit=="player" and not override and not plan.config.classes[class] then
        key=family[B.Profile().blessing] or key
    end
    local fullName=name or "?"
    if realm and realm~="" then fullName=fullName.."-"..realm end
    local member={unit=unit,guid=guid,class=class,name=fullName,key=key,override=override}
    plan.members[#plan.members+1]=member
    local group=plan.groups[class] or {}
    plan.groups[class]=group
    group[#group+1]=member
    local action=plan[key]
    -- A player can be skipped for casting and still have another paladin's buff.
    if action then action.total=action.total+1 end
    if not UnitIsConnected(unit) then member.status="offline";return end
    if UnitIsDeadOrGhost(unit) then member.status="dead";return end
    if unit~="player" and not UnitIsVisible(unit) then member.status="far";return end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
        member.status="unknown";return
    end
    local cached=cache[unit]
    if not cached or cached.guid~=guid or plan.now-cached.at>=10 then
        local auras=B.ReadAuras(unit)
        local covered,spells={},{}
        for id,t in pairs(auras) do
            local k=family[id]
            if k then
                local finish=t==0 and math.huge or t
                if not covered[k] or finish>covered[k] then
                    covered[k],spells[k]=finish,id
                end
            end
        end
        cached={at=plan.now,guid=guid,covered=covered,spells=spells,unknown=auras.unknown}
        cache[unit]=cached
    end
    member.observed=cached
    local left=0
    for _,k in ipairs(P.order) do
        local expiration=cached.covered[k]
        if expiration and expiration>plan.now then
            plan[k].covered=plan[k].covered+1
            local label=P.spells[k].label
            member.active=member.active and (member.active.."·"..label) or label
            if k==key then left=expiration-plan.now end
        end
    end
    if not action then member.status="skip";return end
    if left and left>plan.threshold then
        if left<math.huge then member.remaining=left end
        member.status="ready"
        action.ready=action.ready+1
        return
    end
    if cached.unknown then member.status="unknown";return end
    member.left=left or 0
    action.due=action.due+1
    if not action.normal then member.status="unlearned";return end
    if not inRange(action.normal,unit) then member.status="far";return end
    member.status=member.left>0 and "soon" or "missing"
    if not action.unit or member.left<action.left then
        action.unit,action.guid,action.left,action.name=unit,guid,member.left,member.name
        action.spell,action.class,action.targets=action.normal,class,1
    end
end

-- A greater blessing also hits people who aren't the direct target.
-- Never let it override a player exception, an existing healthy buff,
-- or an unreadable assignment. A mixed class stays single-target.
local function upgrade(plan,action)
    if plan.config.preferGreater==false or plan.incomplete or not action.unit or not action.greater or not plan.canGreater then return end
    local group=plan.groups[action.class]
    local targets=0
    for _,member in ipairs(group) do
        if member.key~=action.key then return end
        if member.status=="missing" or member.status=="soon" then
            if not inRange(action.greater,member.unit) then return end
            targets=targets+1
        elseif member.status~="dead" and member.status~="offline" then return end
    end
    if targets>=2 then action.spell,action.targets=action.greater,targets end
end

function P.Survey(fresh)
    if InCombatLockdown() or not P.IsPaladin() then return end
    if fresh then P.Clear() end
    local plan={config=P.Config(),now=GetTime(),threshold=B.Threshold(),
        members={},groups={},seen={}}
    plan.symbols=B.Count(21177)
    plan.free=B.KnownSpell(1225503)
    plan.canGreater=plan.symbols>0 or plan.free
    for _,key in ipairs(P.order) do
        local def=P.spells[key]
        plan[key]={key=key,label=def.label,normal=learned(def.normal),greater=learned(def.greater),
            total=0,due=0,ready=0,covered=0}
    end
    scanMember("player",plan)
    local prefix=IsInRaid and IsInRaid() and "raid" or "party"
    local count=GetNumGroupMembers and GetNumGroupMembers() or 0
    for i=1,(prefix=="raid" and count or count-1) do scanMember(prefix..i,plan) end
    if #plan.members<count then plan.incomplete=true end
    for _,key in ipairs(P.order) do upgrade(plan,plan[key]) end
    return plan
end

-- This is a view of observed auras, independent of the local cast queue.
-- Use absolute expiration times so a hover can update without rescanning.
function P.Coverage(plan,key)
    if not plan or not P.spells[key] then return end
    local result={byClass={},classes={},total=0,covered=0,missing=0,unknown=0}
    local now=GetTime()
    for _,class in ipairs(P.classes) do
        local members=plan.groups[class]
        if members then
            local row={class=class,total=#members,covered=0,missing=0,unknown=0}
            result.byClass[class]=row
            result.classes[#result.classes+1]=row
            for _,member in ipairs(members) do
                local seen=member.observed
                local finish=seen and seen.covered[key]
                if finish and finish>now then
                    row.covered=row.covered+1
                    if not row.spell or (finish<math.huge and (not row.remaining or finish-now<row.remaining)) then
                        row.spell=seen.spells[key]
                        if finish<math.huge then row.remaining=finish-now end
                    end
                elseif not seen or seen.unknown then
                    row.unknown=row.unknown+1
                else
                    row.missing=row.missing+1
                end
            end
            row.soon=row.remaining and row.remaining<=plan.threshold
            result.total=result.total+row.total
            result.covered=result.covered+row.covered
            result.missing=result.missing+row.missing
            result.unknown=result.unknown+row.unknown
        end
    end
    return result
end

function P.Enabled()
    if not P.IsPaladin() then return false end
    local enabled=P.Config().enabled
    if enabled~=nil then return enabled end
    return B.Options().team~=false and B.Profile().blessing~=false
end

function P.Actions(plan)
    local rows={}
    local any=false
    if not plan then return rows end
    for i,key in ipairs(P.order) do
        local a=plan[key]
        if a.due>0 then any=true end
        rows[i]={key="bless:"..key,bless=key,label=a.label,spell=a.spell,
            iconSpell=a.normal or P.spells[key].normal[1],unit=a.unit,guid=a.guid,
            name=a.name,class=a.class,count=a.due,targets=a.targets,ready=a.ready,total=a.total,covered=a.covered,
            learned=a.normal,free=plan.free,symbols=plan.symbols,
            state=a.unit and (a.left>0 and "soon" or "missing") or "active"}
    end
    if any or plan.config.pinned or B.Options().always then return rows end
    return {}
end

-- Do not silently redirect a click after a roster change. Recheck the exact
-- unit, player, assignment, eligible ranks and reagents at the point of use.
function P.Valid(r)
    if InCombatLockdown() or not r.spell or not r.unit or not P.Enabled() then return false end
    local snapshot=P.Survey(true)
    local nextAction=snapshot and snapshot[r.bless]
    return nextAction and nextAction.unit==r.unit and nextAction.guid==r.guid and nextAction.spell==r.spell
end
