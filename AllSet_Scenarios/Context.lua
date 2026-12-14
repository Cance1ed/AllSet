local G = AllSetCore
local S = {}
G.Scenarios = S
S.slotIndex = {}
for i, slot in ipairs(G.inventorySlots) do S.slotIndex[slot] = i end

function S.DB()
    local db = AllSetDB.scenarios or {}
    AllSetDB.scenarios = db
    db.profiles, db.groups = db.profiles or {}, db.groups or {}
    return db
end

function S.Group()
    local api = C_SpecializationInfo
    local read = api and api.GetActiveSpecGroup or GetActiveTalentGroup
    return read and read() or 1
end

local creatures = {"beast","dragonkin","demon","elemental","giant","undead","humanoid","critter","mechanical"}
local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- Forever's 10-yard hostile item range checks (LibRangeCheck-3.0). Only
-- query the range, never use an item. nil is unknown, not out of range.
local tenYardItems,requested={9606,9618},{}
function S.DefenseRange()
    local attackable=UnitCanAttack("player","target")
    if issecretvalue and issecretvalue(attackable) then return nil,true end
    if not attackable then return false,false end
    local dead=UnitIsDeadOrGhost("target")
    if issecretvalue and issecretvalue(dead) then return nil,true end
    if dead then return false,false end
    local check=C_Item and C_Item.IsItemInRange or IsItemInRange
    if check then
        for _,id in ipairs(tenYardItems) do
            if C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id)
                and C_Item.RequestLoadItemDataByID then
                if not requested[id] then
                    requested[id]=true
                    C_Item.RequestLoadItemDataByID(id)
                end
            else
                local ok,value=pcall(check,id,"target")
                if ok and readable(value)~=nil then return value==true or value==1,true end
            end
        end
    end
    return nil,true
end

local localized = {["野兽"]="beast",["龙类"]="dragonkin",["恶魔"]="demon",["元素生物"]="elemental",
    ["巨人"]="giant",["亡灵"]="undead",["人型生物"]="humanoid",["机械"]="mechanical"}
function S.IsRiding()
    return IsMounted() and not UnitOnTaxi("player")
end

-- Zone names may belong to several categories. Index them once per catalog,
-- including localized subzones and instance names.
local indexedZones,zoneTags
local function addZone(tags,name)
    if not name then return end
    if indexedZones~=S.Zones then
        indexedZones,zoneTags=S.Zones,{}
        for tag,names in pairs(S.Zones) do
            for _,zone in ipairs(names) do
                zoneTags[zone]=zoneTags[zone] or {}
                zoneTags[zone][tag]=true
            end
        end
    end
    local matches=zoneTags[name]
    if matches then for tag in pairs(matches) do tags[tag]=true end end
end

local enemies={"boss1","target"}
-- The combat HUD only needs scene tags. Don't resolve talent profiles or
-- read equipment sets on every target change.
function S.SceneContext()
    local tags, zone, sub = {}, GetRealZoneText() or "", GetSubZoneText and GetSubZoneText() or ""
    local _, kind = IsInInstance()
    if S.IsRiding() then tags.mount = true end
    if IsSwimming and IsSwimming() then tags.swim = true end
    local area, instance = GetZoneText and GetZoneText(), GetInstanceInfo and GetInstanceInfo()
    addZone(tags,zone)
    addZone(tags,sub)
    addZone(tags,area)
    addZone(tags,instance)
    local boss
    for _, unit in ipairs(enemies) do
        if readable(UnitCanAttack("player", unit)) and not (UnitIsPlayer and readable(UnitIsPlayer(unit)))
            and not (UnitIsDeadOrGhost and readable(UnitIsDeadOrGhost(unit))) then
            local name, id = UnitCreatureType(unit)
            local tag = creatures[readable(id)] or localized[readable(name)]
            if tag then tags[tag] = true end
            boss = readable(UnitName(unit))
            local guid = UnitGUID and readable(UnitGUID(unit))
            local npc = guid and tonumber(guid:match("^[^-]+%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)"))
            local extra = S.BossIDs and S.BossIDs[npc] or S.Bosses[boss]
            for _, k in ipairs(extra or {}) do
                local generic = false
                for _, t in ipairs(creatures) do if t == k then generic = true end end
                if not tag or not generic then tags[k] = true end
            end
            break
        end
    end
    return {tags=tags, zone=zone, sub=sub, boss=boss, instance=kind}
end

function S.Context()
    local db, group = S.DB(), S.Group()
    local _, class = UnitClass("player")
    local key = G.DetectBestGearSpecKey()
    local spec = G.GEAR_SPEC_BY_KEY[key] or G.GetActiveGearSpec()
    local profileID = group .. "/" .. key
    local profile = db.profiles[profileID] or {pins={}}
    db.profiles[profileID] = profile
    local mode = spec.role == "spell" and "spell" or class == "HUNTER" and "ranged" or "melee"
    local ctx = S.SceneContext()
    ctx.class,ctx.spec,ctx.key,ctx.profile,ctx.group,ctx.profileID=class,spec,key,profile,group,profileID
    ctx.mode,ctx.floor=mode,profile.floor or (spec.role == "heal" and 0 or mode == "spell" and 17 or 8)
    return ctx
end

-- Mount effects take precedence. Desert-only riding bonuses still require both tags.
function S.Matches(data, tags)
    local found, riding = false, false
    for _, k in ipairs(data.tags or {}) do
        if k == "mount" then riding = true end
        if tags[k] then found = true elseif data.all then return false end
    end
    return found and (not tags.mount or riding) and (not riding or tags.mount)
end

function S.Conflict(ctx)
    local ns = _G.NaowhForever
    local settings = ns and rawget(ns,"QoLSettings")
    local get = settings and settings.Get
    if get and get("gearSets") then
        local key = ctx.tags.mount and "gearMounted" or ctx.instance == "raid" and "gearRaid"
            or ctx.instance == "party" and "gearDungeon"
        local set = key and get(key)
        if type(set) == "string" and set ~= "" then return "Naowh 已配置自动换装 · " .. set end
    end
    local df = _G.DF_NS
    if ctx.tags.mount and df and df.DB then
        local db = df.DB()
        local opt = db and db.ui and db.ui.zoneHint
        if opt and opt.on ~= false and opt.carrot ~= false and opt.carrotAuto then
            return "无限副本手册已开启胡萝卜自动换装"
        end
    end
end
