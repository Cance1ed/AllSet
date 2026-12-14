-- Read the installed journals in memory. Never save an imported loot table.
local S = AllSetCore.Scenarios
local empty = {}
local function field(t, key)
    if type(t) == "table" then return rawget(t, key) end
    return nil
end

-- ItemSparse.InventoryType is not the character's inventory slot ID.
S.InventoryTypeSlot = {
    [1]=1,[2]=2,[3]=3,[5]=5,[6]=6,[7]=7,[8]=8,[9]=9,[10]=10,[11]=11,[12]=13,
    [13]=16,[14]=17,[15]=18,[16]=15,[17]=16,[20]=5,[21]=16,[22]=17,[23]=17,
    [25]=18,[26]=18,[28]=18,
}

local function visitJournal(j, raidOnly, visit)
    local read = field(j, "Dungeons")
    if type(read) ~= "function" then return end
    local ok, data = pcall(read)
    if not ok or type(data) ~= "table" then return end
    for _, d in ipairs(data) do
        if raidOnly and d.raid and d.closed and d.instance then raidOnly[d.instance] = true end
        if not d.closed and (not raidOnly or d.raid) then
            for _, wing in ipairs(d.wings or empty) do
                for _, boss in ipairs(wing.bosses or empty) do
                    for _, id in ipairs(boss.loot or empty) do visit(id, d, boss) end
                end
            end
        end
    end
end

-- These are numeric bonus types in the Forever journal, NOT keys returned by
-- C_Item.GetItemStats. Cross-checks against item tooltips (AP / spell damage):
-- humanoid 7683/10787, elemental 18323/278419, demon 18394/278209,
-- undead 7731/6695, dragonkin 228165/10796, giant 278614, beast 6314/278668.
-- https://conquestcapped.com/guides/wow-forever/raid-items-special-effects/
-- The type list contains no amounts. Leave it for manual inspection unless
-- the actual equipped item's tooltip or our catalog supplies a verified value.
local bonusType = {
    [125]="humanoid",[126]="elemental",[127]="demon",[128]="undead",
    [129]="dragonkin",[130]="giant",[131]="beast",
    [133]="humanoid",[134]="elemental",[135]="demon",[136]="undead",
    [137]="dragonkin",[139]="beast",
}
-- Journal stat codes describe a school but never a stat amount. Keep these
-- separate from conditional damage tags, even on a dual-purpose item.
local lastResistStats,resistItems
function S.JournalResistances()
    local j=field(_G.NaowhForever,"Journal")
    local stats=field(j,"ItemStats")
    if type(stats)~="table" or not S.Resistances then return empty end
    if stats==lastResistStats then return resistItems end
    lastResistStats,resistItems=stats,{}
    local unavailable=field(j,"NotYet") or empty
    local codes={}
    for tag,school in pairs(S.Resistances) do codes[school.code]=tag end
    for id,types in pairs(stats) do
        local slot=type(types)=="table" and S.InventoryTypeSlot[types[1]]
        if slot and not unavailable[id] then
            for i=2,#types do
                local tag=codes[types[i]]
                if tag then
                    local r=resistItems[id] or {slot=slot,tags={}}
                    r.tags[#r.tags+1]=tag
                    resistItems[id]=r
                end
            end
        end
    end
    visitJournal(j,nil,function(id,d,boss)
        local r=resistItems[id]
        if r and not r.source then
            r.source=(d.name or d.english or "副本").." · "..(boss.name or "首领待确认")
        end
    end)
    return resistItems
end

local previousStats, effects
function S.JournalEffects()
    local j = field(_G.NaowhForever, "Journal")
    local stats = field(j, "ItemStats")
    if type(stats) ~= "table" then return empty end
    if stats == previousStats then return effects end
    previousStats, effects = stats, {}
    local unavailable = field(j, "NotYet") or empty
    for id, types in pairs(stats) do
        local slot = type(types) == "table" and S.InventoryTypeSlot[types[1]]
        if slot and not unavailable[id] then
            local row, seen, lines
            for i=2,#types do
                local code = types[i]
                local tag = bonusType[code]
                if tag and not (seen and seen[code]) then
                    local kind = code < 133 and "attack" or "spell"
                    if not row then
                        row = {slot=slot, tags={}, kind=kind, manual=true}
                        seen, lines = {}, {}
                    elseif row.kind ~= kind then
                        row.kind = "damage"
                    end
                    if not seen[tag] then row.tags[#row.tags+1] = tag end
                    seen[code], seen[tag] = true, true
                    local name = S.Tags and S.Tags[tag] or tag
                    lines[#lines+1] = "对"..name..(kind=="attack" and "攻击强度" or "法术伤害")
                end
            end
            if row then
                row.effect = table.concat(lines, "、").."提高，数值请核对物品提示"
                effects[id] = row
            end
        end
    end
    visitJournal(j, nil, function(id, d, boss)
        local row = effects[id]
        if row and not row.source then
            row.source = (d.name or d.english or "副本").." · "..(boss.name or "首领待确认")
        end
    end)
    return effects
end

-- Journal exposes instance IDs. DungeonsForever uses string keys, ForeverDB
-- indexes drops by NPC. Keep the identifiers separate from equip slot IDs.
local raids = {
    barrow_deeps = {3052, "深穴"},
    hyjal_summit = {2981, "海加尔峰"},
    onyxias_lair = {249, "奥妮克希亚的巢穴"},
}
local bosses = {
    [249790]="班达拉尔", [250076]="腐朽古树", [250081]="迷时军团", [250080]="迷时军团",
    [263564]="迷时军团", [257638]="希尔维斯翠丝·暮歌", [250070]="老暮暗潜伏者",
    [250075]="深渊者加拉里斯", [250077]="卡斯里斯", [249787]="阿娜拉·寒风",
    [253861]="长者敏德雷尔", [250074]="追踪者静风", [250082]="荆棘议会",
    [250078]="缚梦者尼苏斯", [250079]="荒野之王",
}
local deeps = {
    [259867]="寒嚎", [259904]="长者纠爪", [259902]="恐网者卡利斯",
    [259866]="悲伤之井", [259907]="阿梅斯拉克斯",
}

-- Every reported source is a separate observation. The consumer decides
-- whether to keep alternatives or just the first source for each item.
function S.ForEachRaidDrop(visit)
    local j = field(_G.NaowhForever, "Journal")
    local blocked, notYet = {}, field(j, "NotYet") or empty
    local function emit(id, instance, raid, boss, npc, provider, token)
        if type(id) == "number" and id > 0 and not notYet[id] and not blocked[instance] then
            visit(id, instance, raid, boss, npc, provider, token)
        end
    end
    visitJournal(j, blocked, function(id, d, boss)
        local label = deeps[boss.npc] or bosses[boss.npc] or boss.name
        emit(id, d.instance, d.name or d.english, label, boss.npc, "Naowh")
    end)

    local df = _G.DF_NS
    local loot = field(df, "DungeonLoot")
    local tokens = field(field(df, "LootToken"), "tokens") or empty
    if type(loot) == "table" then
        for key, raid in pairs(raids) do
            for _, row in ipairs(loot[key] or empty) do
                local boss = row[2] ~= "" and row[2] or row[1]
                for _, item in ipairs(row[5] or empty) do
                    local id = item[1]
                    emit(id, raid[1], raid[2], boss, tonumber(row[4]), "无限副本手册")
                    for _, reward in ipairs(tokens[id] or empty) do
                        emit(reward, raid[1], raid[2], boss, tonumber(row[4]), "无限副本手册", id)
                    end
                end
            end
        end
    end

    -- Limit lookup to the new raids. Onyxia's NPC ID also appears on old
    -- Classic world drops, so we only use the two journals for her loot.
    local drops = field(_G.ForeverDB, "drop")
    if type(drops) == "table" then
        for id, list in pairs(drops) do
            for i = 1, #list, 2 do
                local npc = list[i]
                local raid = deeps[npc] and raids.barrow_deeps or bosses[npc] and raids.hyjal_summit
                if raid then emit(id, raid[1], raid[2], deeps[npc] or bosses[npc], npc, "ForeverDB") end
            end
        end
    end
end

-- Normalize the three different bonus formats lazily. Keep numeric thresholds
-- even when spell text is still loading, so a lost set bonus is never silent.
local lookup, journalSets, dfSets, dbSets
local function indexSets(j, df, db)
    journalSets, dfSets, dbSets, lookup = j, df, db, {}
    local function add(id, name, items, bonuses, class)
        if not id or not items then return end
        local set = {id=id, name=name, items=items, bonuses=bonuses, class=class}
        for _, item in ipairs(items) do lookup[item] = set end
    end
    for id, row in pairs(db or empty) do
        local bonuses = {}
        for _, b in ipairs(row.bonus or empty) do bonuses[b[1]] = b[2] end
        add(id, row.n, row.items, bonuses)
    end
    for _, row in ipairs(j or empty) do
        local bonuses, flat = {}, row.bonuses or empty
        for i = 1, #flat, 2 do bonuses[flat[i]] = flat[i+1] end
        add(row.id, row.name, row.items, bonuses)
    end
    for _, row in ipairs(df or empty) do
        if row.revealed ~= false then
            local bonuses = {}
            for n, text in pairs(row.bonuses or empty) do bonuses[n] = text end
            add(row.id, row.name, row.ids, bonuses, row.class)
        end
    end
end

function S.ItemSet(id)
    local j = field(field(_G.NaowhForever, "Journal"), "ItemSets")
    local df = field(field(_G.DF_NS, "RaidSetData"), "sets")
    local db = field(_G.ForeverDB, "iset")
    if not lookup or j ~= journalSets or df ~= dfSets or db ~= dbSets then indexSets(j, df, db) end
    local set = lookup[id]
    if not set or set.resolved then return set end
    local read = C_Item and C_Item.GetItemSetInfo
    local localized = read and read(set.id)
    if localized and localized ~= "" then set.name = localized end
    local describe = C_Spell and C_Spell.GetSpellDescription or GetSpellDescription
    for n, spell in pairs(set.bonuses) do
        if type(spell) == "number" then
            local text = describe and describe(spell)
            set.bonuses[n] = text and text ~= "" and text or ("套装效果 #" .. spell)
        end
    end
    set.resolved = true
    return set
end
