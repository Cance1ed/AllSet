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
local localized = {["野兽"]="beast",["龙类"]="dragonkin",["恶魔"]="demon",["元素生物"]="elemental",
    ["巨人"]="giant",["亡灵"]="undead",["人型生物"]="humanoid",["机械"]="mechanical"}
function S.Context()
    local db, group = S.DB(), S.Group()
    local _, class = UnitClass("player")
    local key = G.DetectBestGearSpecKey()
    local spec = G.GEAR_SPEC_BY_KEY[key] or G.GetActiveGearSpec()
    local profileID = group .. "/" .. key
    local profile = db.profiles[profileID] or {pins={}}
    db.profiles[profileID] = profile
    local tags, zone, sub = {}, GetRealZoneText() or "", GetSubZoneText and GetSubZoneText() or ""
    local inside, kind = IsInInstance()
    local public = not inside and kind == "none" and IsOutdoors() and not IsResting() and not UnitOnTaxi("player")
    if public and IsMounted() then tags.mount = true end
    if IsSwimming and IsSwimming() then tags.swim = true end
    local area, instance = GetZoneText and GetZoneText(), GetInstanceInfo and GetInstanceInfo()
    for tag, names in pairs(S.Zones) do
        for _, name in ipairs(names) do
            if name == zone or name == sub or name == area or name == instance then tags[tag] = true break end
        end
    end
    local boss
    for _, unit in ipairs({"boss1","target"}) do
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
    local mode = spec.role == "spell" and "spell" or class == "HUNTER" and "ranged" or "melee"
    return {class=class, spec=spec, key=key, profile=profile, group=group, profileID=profileID,
        tags=tags, zone=zone, sub=sub, boss=boss, public=public, instance=kind, mode=mode,
        floor=profile.floor or (spec.role == "heal" and 0 or mode == "spell" and 17 or 8)}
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
