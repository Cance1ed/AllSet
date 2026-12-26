-- Optional reminders stay outside shopping packs. Actions requiring a
-- deliberate choice of ally, food or demon are information only.
local _,B=...
local G=AllSetCore
-- Subscribe only to events needed by the enabled optional rows.
B.SupportEvents={
    PLAYER_TARGET_CHANGED="huntMark",MINIMAP_UPDATE_TRACKING="tracking",
    UNIT_PET="pet",UNIT_HAPPINESS="feedPet",PET_BAR_UPDATE="feedPet",
    TRADE_SKILL_SHOW="recipe",TRADE_SKILL_LIST_UPDATE="recipe",TRADE_SKILL_CLOSE="recipe",
}
function B.SupportSubscriptions(listener,plan)
    local active={}
    for _,r in ipairs(plan) do
        if r.support then
            active[r.key]=true
            if r.group.recipe then active.recipe=true end
        end
    end
    active.pet=active.link or active.feedPet
    for event,key in pairs(B.SupportEvents) do
        if active[key] then pcall(listener.RegisterEvent,listener,event)
        elseif listener.UnregisterEvent then
            pcall(listener.UnregisterEvent,listener,event)
        end
    end
end
local definitions={}
local function add(key,label,help,opts)
    local g=opts or {}
    g.key,g.label,g.help=key,label,help
    g.noCombatAction,g.category=true,"更多"
    definitions[#definitions+1]=g
end
local function learned(list)
    for _,id in ipairs(list or {}) do if B.KnownSpell(id) then return id end end
end
local function owned(list)
    for _,id in ipairs(list or {}) do if B.Count(id)>0 then return id end end
end
local function living(unit)
    return UnitExists and UnitExists(unit) and not UnitIsDeadOrGhost(unit)
end
local function readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local soul={20765,20764,20763,20762,20707}
B.ownershipIDs={[1328548]=true}
for _,id in ipairs(soul) do B.ownershipIDs[id]=true end
add("oath","圣光誓约","组队时检查你施加的圣光誓约。自行选择受保护的队友。",
    {class="PALADIN",known={1328548},watch={1328548},needsGroup=true})
add("manaGem","制造法力宝石","背包里没有任何等级的法力宝石时，点击制造已学的最高等级。",
    {class="MAGE",known={10054,10053,3552,759},supply={8008,8007,5513,5514}})
add("link","灵魂链接","有存活的恶魔且未建立链接时提醒。与牺牲提醒二选一。",
    {class="WARLOCK",known={19028},auras={19028,25228}})
add("sacrifice","恶魔牺牲","检查四种牺牲效果。只提醒，不会牺牲宠物。与灵魂链接提醒二选一。",
    {class="WARLOCK",known={18788},auras={18789,18790,18791,18792},info=true})
add("soulstone","灵魂石","检查自己施放的灵魂石。缺石时点击制造，有石时请手动选择目标。",
    {class="WARLOCK",known={20757,20756,20755,20752,693},watch=soul,supply={16896,16895,16893,16892,5232}})
add("makeStone","制造武器石","缺少可用的武器石且主手未灌注时，点击制造已学的法术石或火焰石。",
    {class="WARLOCK",known={17728,17727,2362,17953,17952,17951,6366},supply={13603,13602,5522,13701,13700,13699,1254}})

add("feedPet","宠物喂食","宠物不开心时提醒。请自行选择合适的食物。",{class="HUNTER",known={6991},info=true})
add("huntMark","猎人印记","脱战选中可攻击的精英或首领时，提示目标是否缺少印记。",
    {class="HUNTER",known={14325,14324,14323,1130},info=true})
add("powder","闪光粉","学会消失后在休息区检查库存。",{class="ROGUE",known={1856,1857,26889},picture=5140,info=true})
add("windTotem","风怒图腾","萨满可点击施放。近战队员仅在同小队有萨满时提示。",
    {icon=8512,auras={10612,10609,8515},short=true})
add("tracking","追踪","没有开启采集或猎人追踪时提示。点击使用已学的追踪技能。",
    {known={2383,2580,1494,19879,19878,19880,19882,19884,19883,19885},tracking=true})
add("study","专注研习","野外技能冷却完成时提示，点击使用。",{known={1225469},profession=true})
add("arcanite","转化：奥金","已学配方且冷却完成时提示。打开专业面板可刷新配方状态。",
    {recipe=17187,icon=17187,profession=true,info=true})
add("mooncloth","月布","已学配方且冷却完成时提示。打开专业面板可刷新配方状态。",
    {recipe=18560,icon=18560,profession=true,info=true})
add("salt","筛盐器","背包里有筛盐器且冷却完成时提示。",{item=15846,profession=true,info=true})
add("awareness","魔法感知","检测奥术香炉与元素吸引器，只提示背包中已有的道具。",
    {use={275730,281371},auras={1297774},outdoors=true})
add("guile","魂能之诈","背包里有玛艾里的容器时提醒。",{use={12458},auras={16327}})
add("bloodDodge","血藻闪避药剂","背包有货且未生效时提醒。",{use={22192},auras={27653}})
add("bloodResist","血藻抗性药剂","背包有货且未生效时提醒。",{use={22193},auras={27652}})
add("hitFood","命中食物","黑色欲望与火烤甜面包共用一个提醒。",{use={22237,23327},auras={27723,29332}})
add("mistletoe","槲寄生","有库存且效果缺失时提示，使用前请自行选择目标。",{use={21519},auras={26004},info=true})

local function samePartyShaman(units)
    for _,u in ipairs(units) do
        if (not IsInRaid or not IsInRaid() or (UnitInParty and UnitInParty(u))) and select(2,UnitClass(u))=="SHAMAN" then
            return true
        end
    end
end

function B.SupportPlan(out,catalog,choices,class,spec,units)
    for _,g in ipairs(definitions) do
        if not g.class or class==g.class then
            local spell=learned(g.known)
            local wind=g.key=="windTotem"
            local receiver
            if wind then
                if class=="SHAMAN" then spell=learned({10614,10613,8512})
                elseif class=="WARRIOR" or class=="ROGUE" or spec=="PALADIN:protection" or spec=="PALADIN:retribution"
                    or spec=="DRUID:feralcat" or spec=="DRUID:feralbear" then
                    receiver=samePartyShaman(units)
                end
            end
            if (not g.known or spell) and (not wind or spell or receiver) then
                if g.key=="makeStone" and spec=="WARLOCK:destruction" then
                    spell=learned({17953,17952,17951,6366}) or spell
                end
                local r={key=g.key,label=g.label,group=g,support=true,iconSpell=spell or g.icon,
                    enabled=choices[g.key]==true,spell=spell,infoOnly=g.info,grouped=#units>0,
                    supportIcon=g.item or g.picture}
                if wind and not spell then r.infoOnly=true end
                if g.use then
                    r.item=owned(g.use)
                    r.count=r.item and B.Count(r.item) or 0
                    r.supportIcon=r.item or g.use[1]
                end
                catalog[#catalog+1]=r
                if r.enabled then out[#out+1]=r end
            end
        end
    end
end

local function active(r,t,now)
    r.remaining=t>0 and t-now or nil
    r.state=r.remaining and r.remaining<=r.warn and "soon" or "active"
end
local function cooldown(g,spell,now)
    if g.recipe then
        local api=C_TradeSkillUI
        if api and api.GetRecipeInfo and api.GetRecipeCooldown
            and (not api.IsTradeSkillReady or api.IsTradeSkillReady())
            and not (api.IsTradeSkillLinked and api.IsTradeSkillLinked())
            and not (api.IsTradeSkillGuild and api.IsTradeSkillGuild())
            and not (api.IsNPCCrafting and api.IsNPCCrafting()) then
            local info=api.GetRecipeInfo(g.recipe)
            if info and info.learned then return api.GetRecipeCooldown(g.recipe) or 0 end
        end
        if not B.KnownSpell(g.recipe) then return end
        spell=g.recipe
    end
    local start,duration
    if g.item then
        if B.Count(g.item)==0 then return end
        local api=C_Container and C_Container.GetItemCooldown or C_Item and C_Item.GetItemCooldown or GetItemCooldown
        if api then start,duration=api(g.item) end
    elseif C_Spell and C_Spell.GetSpellCooldown then
        start=C_Spell.GetSpellCooldown(spell)
    elseif GetSpellCooldown then start,duration=GetSpellCooldown(spell) end
    if not readable(start) then return end
    if type(start)=="table" then start,duration=start.startTime,start.duration end
    if readable(start) and readable(duration) and type(start)=="number" and type(duration)=="number" then
        return math.max(0,start+duration-now)
    end
end

local tracked={}
for _,g in ipairs(definitions) do
    if g.tracking then for _,id in ipairs(g.known) do tracked[id]=true end end
end
local function trackState()
    local api=C_Minimap
    local total=api and api.GetNumTrackingTypes or GetNumTrackingTypes
    local get=api and api.GetTrackingInfo or GetTrackingInfo
    if not total or not get then return "unknown" end
    for i=1,total() do
        local info,_,on=get(i)
        if type(info)=="table" then on=info.active end
        if not readable(on) then return "unknown" end
        if on and on~=0 then
            if type(info)~="table" then return "satisfied" end
            if not readable(info.spellID) then return "unknown" end
            if not info.spellID or tracked[info.spellID] then return "satisfied" end
        end
    end
    return "missing"
end
local marks={[1130]=true,[14323]=true,[14324]=true,[14325]=true,[1213268]=true}
local function markState()
    if not living("target") or not UnitCanAttack or not UnitCanAttack("player","target") then return "unavailable" end
    local kind=UnitClassification and UnitClassification("target")
    if kind~="elite" and kind~="rareelite" and kind~="worldboss" then return "unavailable" end
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return "unknown" end
    for i=1,128 do
        local ok,a=pcall(get,"target",i,"HARMFUL")
        if not ok or not readable(a) then return "unknown" end
        if not a then return "missing" end
        if not readable(a.spellId) then return "unknown" end
        if marks[a.spellId] then return "satisfied" end
    end
    return "unknown"
end

local function check(r,scan,hands,now)
    local g=r.group
    if (g.outdoors or g.profession) and B.Zone()~="none" then return "unavailable" end
    if g.use and not r.item then return "unavailable" end
    if g.key=="guile" and B.Count(12384)==0 then return "unavailable" end
    if g.key=="huntMark" then
        local state=markState()
        if state=="missing" or state=="satisfied" then r.recheck=3 end
        return state
    elseif g.key=="feedPet" then
        local api=C_PetInfo and C_PetInfo.GetPetHappiness or GetPetHappiness
        if not api or not living("pet") then return "unavailable" end
        local value=api()
        if not readable(value) or not value then return "unknown" end
        r.recheck=15
        return value<3 and "missing" or "satisfied"
    elseif g.key=="powder" then
        if not IsResting or not IsResting() then return "unavailable" end
        return B.Count(5140)>0 and "satisfied" or "missing"
    elseif g.tracking then return trackState()
    elseif g.profession then
        local ok,seconds=pcall(cooldown,g,r.spell,now)
        if not ok or not readable(seconds) or type(seconds)~="number" then return "unavailable" end
        if seconds>0 then r.recheck=seconds;return "satisfied" end
        r.note="冷却已完成"
        return "missing"
    end
    if g.needsGroup and not r.grouped then return "unavailable" end
    if g.watch then
        local t,unknown=B.TeamAura(g.watch,scan,now)
        r.recheck=r.grouped and 4 or nil
        if t then active(r,t,now);r.infoOnly=true;return r.state end
        if unknown then return "unknown" end
        if g.key=="oath" or owned(g.supply) then
            r.infoOnly=true
            r.note=g.key=="oath" and "队伍中缺少你的誓约" or "已备好灵魂石，请选择队友施放"
        else r.note="缺少灵魂石，点击制造" end
        return "missing"
    end
    if g.key=="link" then
        if not living("pet") or scan[18789] or scan[18790] or scan[18791] or scan[18792] then return "unavailable" end
    elseif g.key=="sacrifice" then
        if scan[19028] or scan[25228] then return "unavailable" end
    elseif g.key=="makeStone" then
        local hand=hands[16] or {}
        if hand.unknown then return "unknown" end
        if not G.RaidWeaponHands() then return "unavailable" end
        if hand.imbue then return "satisfied" end
        for _,id in ipairs(B.byKey.imbue.enchant) do if hand[id] then return "satisfied" end end
    end
    if g.supply then return owned(g.supply) and "satisfied" or "missing" end
    return r.state
end
function B.CheckSupport(r,scan,hands,now)
    if not r.enabled or InCombatLockdown() or UnitIsDeadOrGhost("player") then
        r.state="unavailable";return
    end
    r.state=check(r,scan,hands,now)
end
