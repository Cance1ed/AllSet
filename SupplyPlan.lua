local _, G = ...

-- Navigation is by use. A purpose can contain several independent effects.
G.supplyPurposes = {
    "合剂", "药剂魂能", "酒类", "药水", "龙息红椒", "符文宝石", "饱食", "武器油石", "爆炸物", "其他", "诅咒之地", "武器灌注",
}
local purposeForCat = { flask = 1, elixir = 2, potion = 4, food = 7, weapon = 8, utility = 10, other = 10 }
local families = {}
local function Family(key, purpose, ids)
    for _, id in ipairs(ids) do families[id] = { key, purpose } end
end
Family("firewater", 2, {12820, 246948, 12460})
Family("jujuStrength", 2, {12451,9206})
Family("spellPower", 2, {13454,9155,250342,247754})
Family("intellect", 2, {9179,250354,250353})
Family("health", 2, {250335,250334,3825,2458})
Family("manaRegen", 2, {250341,20007,250340,250339})
Family("healthRegen", 2, {3826,20004})
Family("blasted", 11, {8410, 8411, 8412, 8423, 8424})
-- Different combat potions share a timer, but can be packed together.
-- Keep same-effect ranks as alternatives and give each distinct use its own slot.
Family("rage", 4, {13442,5633})
Family("energy", 6, {7676})
Family("heal", 4, {13446, 241650})
Family("mana", 4, {13444})
Family("rune", 6, {20520, 12662})
Family("drink", 3, {21151, 18284, 18269, 227286, 21114})
Family("oil", 8, {20750, 20747, 20746, 20749, 20748, 23123, 3824, 3829})
Family("stone", 8, {12404, 12643, 18262, 23122})
Family("poisonMain", 12, {8928})
Family("poisonOff", 12, {8985, 20844, 10922, 3776, 9186})
Family("ammo", 10, {18042, 15997, 274387, 274388})
Family("chili", 5, {12217})
Family("healthstone", 6, {9421})
Family("manaGem", 6, {8008,8007,5513,5514})
Family("warlockImbue", 12, {13603, 13701})
Family("mageImbue", 12, {277500,277501,277502,277503,277494,277495,277498,277489})
Family("manaFood", 10, {13724,19301})
Family("water", 10, {8079})
Family("physicalDamage", 2, {247755,5206})
for _, id in ipairs({11951,11952,15723}) do Family(tostring(id), 6, {id}) end
local explosives = {10646,18641,15993,16005,16040,260814,260816,260817,260818,18588,277499,13180}
for _, id in ipairs(explosives) do Family(tostring(id), 9, {id}) end
Family("antivenom", 10, {19440})
for _, id in ipairs({12450,12455,12457}) do Family(tostring(id), 2, {id}) end

local function SlotOf(entry)
    local f = families[entry.id]
    if f then return f[1], f[2] end
    if entry.def.tags and entry.def.tags.food then return "food", 7 end
    if entry.def.effects and entry.def.effects.crit then return "caster_crit", 2 end
    local cat = entry.catKey
    local key = (cat == "flask" or cat == "food") and cat or tostring(entry.id)
    return key, purposeForCat[cat] or 10
end

local function Allowed(entry, db, spec, engineer)
    if not entry then return false end
    local def = entry.def
    return G.RaidClassAllowed(def, spec.class) and (not def.eng or engineer)
        and ((def.phase or 1) <= 1 or db.prepIncludeP2)
end

local function Picks(db, spec, packKey, readOnly)
    local key = spec.key .. "/" .. (db.raidScene or "raid")
    if packKey ~= key then key = key .. "/" .. packKey end
    key = G.RaidStrategyKey(key)
    if readOnly then return (db.raidPlanPicks or {})[key] or {} end
    db.raidPlanPicks = db.raidPlanPicks or {}
    db.raidPlanPicks[key] = db.raidPlanPicks[key] or {}
    return db.raidPlanPicks[key]
end

-- Separate fixed guide items may still have interchangeable alternatives.
-- All crit elixirs share 2% crit. Their secondary attributes stay visible.
local substitutes = {}
for _, ids in ipairs({
    {13452,250337,250348,250338,250351}, {12820,246948}, {20520,12662},
    {250068,250081}, {250071,250070,20452}, {250069,250072}, {13933,13935},
    {13932,13934}, {250067,250075,250066},
}) do
    for _, id in ipairs(ids) do substitutes[id] = ids end
end

local function PriceAlternative(row, options, removed)
    if row.group or #row.members ~= 1 then return row end
    local family = substitutes[row.members[1].id]
    if not family then return row end
    local best = row
    for _, opt in ipairs(options) do
        local id = opt.members[1].id
        if not opt.group and substitutes[id] == family and not removed[id] and opt.cost
            and (not best.cost or opt.cost < best.cost or (opt.cost == best.cost and best ~= row and id < best.members[1].id)) then
            best = opt
        end
    end
    return best
end

local cachedPlan, lastEntries, lastSpec, lastScene
function G.BuildRaidPlan(packKey, ignoreMods, live)
    local db, spec = G.EnsurePrepDB(), live and live.spec or G.GetActivePrepSpec()
    packKey = packKey or G.GetActiveRaidPackKey()
    if not live and not ignoreMods and cachedPlan and cachedPlan.packKey == packKey and lastEntries == G.prepRaidByID and lastSpec == spec and lastScene == db.raidScene and cachedPlan.strategy == db.raidPlanStrategy then
        return cachedPlan
    end
    local plan = { packKey = packKey, strategy = db.raidPlanStrategy, overview = {}, candidates = {}, bySlot = {} }
    if not spec then return plan end
    local meta = live and live.meta or G.GetRaidPackMeta(packKey)
    if not meta then return plan end
    local dungeon = db.raidScene == "dungeon"
    local preset = G.RaidSupplyPreset(spec) or {}
    local fixed, groups, extra = {}, {}, {}
    if packKey == spec.key .. "/" .. (db.raidScene or "raid") then
        fixed = dungeon and preset.dungeon or preset.core or {}
        groups = dungeon and preset.dungeonGroups or preset.raidGroups or {}
        extra = preset.extra or {}
    end
    local mods = not ignoreMods and AllSetGlobalDB.raidPackMods[packKey] or {}
    local added = meta.isCustom and meta.customObj.items or mods.added or {}
    local removed = mods.removed or {}
    local picks = not ignoreMods and Picks(db, spec, packKey, live) or {}
    local byID = live and live.byID or G.prepRaidByID or {}
    local engineer = (live and live.stats or G.prepRaidStats or {}).isEngineer
    local grouped, slots, singles = {}, {}, {}
    local main, off, previewWeapons = G.RaidPlanWeaponHands(spec)
    plan.spec, plan.previewWeapons = spec, previewWeapons
    plan.mainHand, plan.offHand = main, off
    local function Add(slot, purpose, key, ids, recommended, group, label)
        if #ids == 0 then return end
        local members = {}
        for _, id in ipairs(ids) do
            if not Allowed(byID[id], db, spec, engineer) then return end
            local mh, oh = G.RaidWeaponSlots(byID[id].def, main, off)
            if mh == false and not oh then return end
            members[#members + 1] = byID[id]
        end
        if not off and (slot == "stone" or slot == "oil") then slot = "weapon" end
        local options = plan.bySlot[slot]
        if not options then
            slots[#slots + 1] = slot
            options = {}
            plan.bySlot[slot] = options
        end
        local row = { slot = slot, purpose = purpose, key = key, members = members,
            group = group, label = label, recommended = recommended, optional = false }
        row.cost = 0
        for _, e in ipairs(members) do
            local cost = G.RaidSupplyCost(e, e.effOwned, e.price, packKey)
            if cost == nil then row.cost = nil; break end
            row.cost = row.cost + cost
        end
        row.index = #plan.candidates + 1
        if #ids == 1 then singles[ids[1]] = row end
        options[#options + 1] = row
        plan.candidates[#plan.candidates + 1] = row
        return row
    end

    for _, gKey in ipairs(groups) do
        local res = G.ResolveRaidChoiceGroup(gKey, G.GetRaidPackGroupChoice(packKey, gKey), spec, packKey)
        if res then
            local first = byID[res.options[1].items[1]]
            if first then
                local slot, purpose = SlotOf(first)
                if gKey == "caster_crit" or gKey == "agi_crit" or gKey == "phys_crit_str_agi" or gKey == "tank_defense" then slot = gKey end
                -- One result can be both the automatic recommendation and a
                -- named choice. Keep the named key for existing manual picks.
                local winnerKey = "auto"
                for _, opt in ipairs(res.options) do
                    if opt.isWinner and #opt.items == #res.winnerItems then
                        winnerKey = opt.key
                        break
                    end
                end
                local winner = Add(slot, purpose, winnerKey, res.winnerItems, true, res, res.winnerLabel)
                if winner then winner.automatic = winnerKey == "auto" or picks[slot] ~= winnerKey end
                if res.matchWeapon and (previewWeapons or (main and off and main ~= off and #res.winnerItems ~= 2)) then
                    Add(slot, purpose, "mixed", {12404, 12643}, false, res, "一把利刃、一把钝器")
                end
                for _, opt in ipairs(res.options) do
                    for _, id in ipairs(opt.items) do grouped[id] = true end
                    -- Mixed weapons can recommend two stones together. Both
                    -- single-stone choices remain distinct from that pair.
                    if opt.key ~= winnerKey and (not res.matchWeapon or opt.fitsWeapon or previewWeapons) then
                        Add(slot, purpose, opt.key, opt.items, false, res, opt.label)
                    end
                end
            end
        end
    end
    local defaults, extras = {}, {}
    for _, id in ipairs(fixed) do defaults[id] = true end
    -- The guide lists arrows and bullets side by side. A gun uses only bullets.
    if defaults[274387] and select(2, UnitClass("player")) == "HUNTER" then
        local weapon = GetInventoryItemID("player", 18)
        local info = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if weapon and info and select(7, info(weapon)) == 3 then
            defaults[274387], defaults[274388] = nil, true
        end
    end
    for _, id in ipairs(extra) do extras[id] = true end
    for _, list in ipairs(live and live.lists or G.prepRaidLists or {}) do
        for _, e in ipairs(list) do
            if not grouped[e.id] then
                local slot, purpose = SlotOf(e)
                local optional = db.prepShowOptional and extras[e.id]
                if (e.id == 12451 or e.id == 12460) and e.effOwned == 0 then optional = false end
                if previewWeapons and (slot == "stone" or slot == "oil") then optional = false end
                local row = Add(slot, purpose, tostring(e.id), {e.id}, defaults[e.id] or optional)
                if row then row.optional = not defaults[e.id] end
            end
        end
    end
    local ordered, items, filled = {}, {}, {}
    local function Choose(row, supplement)
        if not row or (filled[row.slot] and not supplement) then return end
        filled[row.slot] = row
        ordered[#ordered+1] = row
        for _, member in ipairs(row.members) do
            if not removed[member.id] then items[#items+1] = member.id end
        end
    end
    local function ChoosePinned(slot)
        local key = picks[slot]
        -- Single-weapon builds formerly saved oils and stones independently.
        if slot == "weapon" then key = key or picks.oil or picks.stone end
        if not key then
            -- Old saves keyed standalone elixirs by item ID.
            for _, option in ipairs(plan.bySlot[slot] or {}) do
                if picks[option.key] == option.key then key = option.key; break end
            end
        end
        if not key then return end
        for _, row in ipairs(plan.bySlot[slot] or {}) do
            if key == row.key or (key == "auto" and row.automatic) then Choose(row); return end
        end
    end
    if not meta.isCustom then
        for _, slot in ipairs(picks._order or {}) do ChoosePinned(slot) end
        for _, slot in ipairs(slots) do ChoosePinned(slot) end
    end
    -- Saved pack additions have priority over automatic recommendations. Keep
    -- distinct saved items even when they are alternatives for the same purpose.
    local addedIDs, pinnedSlots = {}, {}
    for slot in pairs(filled) do pinnedSlots[slot] = true end
    for id, on in pairs(added) do if on then addedIDs[#addedIDs+1] = id end end
    table.sort(addedIDs)
    for _, id in ipairs(addedIDs) do
        local e = byID[id]
        if e then
            local row = singles[id]
            if not row then
                local slot, purpose = SlotOf(e)
                row = Add(slot, purpose, tostring(id), {id}, false)
            end
            if row and not pinnedSlots[row.slot] then Choose(row, true) end
        end
    end
    for _, optional in ipairs({false, true}) do
        for _, slot in ipairs(slots) do
            if not filled[slot] then
                for _, row in ipairs(plan.bySlot[slot]) do
                    if row.recommended and row.optional == optional then
                        if db.raidPlanStrategy == "price" then row = PriceAlternative(row, plan.bySlot[slot], removed) end
                        Choose(row)
                        break
                    end
                end
            end
        end
    end
    -- These are priced for their shared crit, but a second bottle can still add
    -- Strength, Agility, Intellect or Spirit. Keep deliberately checked companions.
    local critChoice = filled.caster_crit
    local companions = picks.critCompanions or {}
    for _, row in ipairs(plan.bySlot.caster_crit or {}) do
        if critChoice and row ~= critChoice and companions[row.key] and row.members[1].checked then Choose(row, true) end
    end
    local keep = G.ResolveRaidItems(items, main, off)
    for _, row in ipairs(ordered) do
        local members = {}
        for _, e in ipairs(row.members) do
            if keep[e.id] then members[#members+1] = e; keep[e.id] = nil end
        end
        if #members > 0 then
            row.current = true
            if #members < #row.members then
                local trimmed = {}
                for k, v in pairs(row) do trimmed[k] = v end
                trimmed.members = members
                row = trimmed
            end
            plan.overview[#plan.overview+1] = row
        end
    end
    table.sort(plan.overview, function(a,b)
        if a.purpose ~= b.purpose then return a.purpose < b.purpose end
        if a.slot ~= b.slot then return a.slot < b.slot end
        return a.key < b.key
    end)
    if not live and not ignoreMods then
        cachedPlan, lastEntries, lastSpec, lastScene = plan, G.prepRaidByID, spec, db.raidScene
    end
    return plan
end

function G.RaidPlanQty(entry, packKey)
    local db = AllSetDB
    local customQty = G.GetCustomRaidQuantity(entry.id, packKey)
    if customQty ~= nil then return G.RaidTargetQty(entry.def, customQty) end
    local qty = entry.def.defaultQty or 5
    if db.raidScene == "dungeon" then qty = math.max(1, math.floor(qty / 2 + 0.5)) end
    local saved = db.raidPlanQty and db.raidPlanQty[db.raidScene or "raid"]
    return G.RaidTargetQty(entry.def, saved and saved[entry.id] or qty)
end

local function UpdateRaidPlanQty(row, value, relative)
    local db, scene = AllSetDB, AllSetDB.raidScene or "raid"
    db.raidPlanQty = db.raidPlanQty or {}
    db.raidPlanQty[scene] = db.raidPlanQty[scene] or {}
    for _, e in ipairs(row.members) do
        local qty = G.RaidTargetQty(e.def, (relative and G.RaidPlanQty(e) or 0) + value)
        if not G.SetCustomRaidWorkingQty(e.id, qty) then db.raidPlanQty[scene][e.id] = qty end
        if db.prepRaidChecked[e.id] then db.prepRaidQty[e.id] = qty end
    end
    G.RefreshRaidSupplies()
end

function G.SetRaidPlanQty(row, qty) UpdateRaidPlanQty(row, qty, false) end
function G.StepRaidPlanQty(row, delta) UpdateRaidPlanQty(row, delta, true) end

local function PinRaidRow(picks, row, key)
    picks._order = picks._order or {}
    for i, slot in ipairs(picks._order) do
        if slot == row.slot then table.remove(picks._order, i); break end
    end
    table.insert(picks._order, 1, row.slot)
    picks[row.slot] = key
    cachedPlan = nil
end

-- Switching the primary crit elixir is separate from checking extra elixirs for
-- their secondary stats. Only transfer a shopping selection the player made.
function G.ReplaceRaidCritElixir(packKey, fromID, toID)
    local plan = G.BuildRaidPlan()
    if plan.packKey ~= packKey or packKey ~= G.GetDefaultRaidPackKey() then return false end
    local current, replacement
    for _, row in ipairs(plan.bySlot.caster_crit or {}) do
        local id = row.members[1].id
        if id == fromID and row.current then current = row end
        if id == toID then replacement = row end
    end
    if not current or not replacement or current.group or replacement.group then return false end
    if fromID == toID then return true end
    local db = G.EnsurePrepDB()
    local wasChecked = db.prepRaidChecked[fromID]
    if wasChecked then
        db.prepRaidChecked[fromID] = nil
        local conflicts, accepted = G.GetConflictingCheckedRaidItems(toID, plan.spec)
        if not accepted then
            db.prepRaidChecked[fromID] = true
            return false
        end
        for _, id in ipairs(conflicts) do db.prepRaidChecked[id] = nil end
        local target = db.prepRaidQty[fromID] or G.RaidPlanQty(current.members[1])
        if db.prepRaidChecked[toID] then target = math.max(target, db.prepRaidQty[toID] or 0) end
        db.prepRaidQty[toID] = target
        db.prepRaidChecked[toID] = true
    end
    local picks = Picks(db, plan.spec, packKey)
    if picks.critCompanions then picks.critCompanions[current.key] = nil end
    local mods = AllSetGlobalDB.raidPackMods[packKey]
    if mods and mods.removed then mods.removed[toID] = nil end
    local target = G.RaidPlanQty(current.members[1])
    if replacement.members[1].checked then target = math.max(target, G.RaidPlanQty(replacement.members[1])) end
    local scene = db.raidScene or "raid"
    db.raidPlanQty = db.raidPlanQty or {}
    db.raidPlanQty[scene] = db.raidPlanQty[scene] or {}
    db.raidPlanQty[scene][toID] = target
    PinRaidRow(picks, replacement, replacement.key)
    G.RefreshRaidSupplies()
    return true
end

function G.CheckRaidPlanRow(plan, row, checked, pick)
    local db = AllSetDB
    if pick and plan.packKey == G.GetDefaultRaidPackKey() then
        local picks = Picks(db, G.GetActivePrepSpec(), plan.packKey)
        if row.slot == "caster_crit" then
            picks.critCompanions = picks.critCompanions or {}
            picks.critCompanions[row.key] = true
        end
        PinRaidRow(picks, row, row.automatic and "auto" or row.key)
    end
    if checked and row.slot ~= "caster_crit" then
        local keep = {}
        for _, e in ipairs(row.members) do keep[e.id] = true end
        if not pick then
            for _, other in ipairs(plan.overview) do
                if other.slot == row.slot then
                    for _, e in ipairs(other.members) do keep[e.id] = true end
                end
            end
        end
        for _, opt in ipairs(plan.bySlot[row.slot]) do
            for _, e in ipairs(opt.members) do
                if not keep[e.id] then db.prepRaidChecked[e.id] = nil end
            end
        end
    end
    for _, e in ipairs(row.members) do
        if checked then
            local conflicts, accepted = G.GetConflictingCheckedRaidItems(e.id, plan.spec)
            if accepted then
                for _, id in ipairs(conflicts) do db.prepRaidChecked[id] = nil end
                db.prepRaidQty[e.id] = G.RaidPlanQty(e)
                db.prepRaidChecked[e.id] = true
            end
        else
            db.prepRaidChecked[e.id] = nil
        end
    end
end

-- Selecting an alternative edits the plan. Only replace shopping items if
-- the entire previous choice was checked by the player.
function G.ReplaceRaidPlanRow(plan, previous, replacement)
    if plan ~= G.BuildRaidPlan() or not previous.current or previous.slot ~= replacement.slot
        or plan.packKey ~= G.GetDefaultRaidPackKey() then return false end
    if previous == replacement then return true end
    if previous.slot == "caster_crit" and not previous.group and not replacement.group then
        return G.ReplaceRaidCritElixir(plan.packKey, previous.members[1].id, replacement.members[1].id)
    end
    local selected = true
    for _, e in ipairs(previous.members) do selected = selected and e.checked end
    if selected then
        local db = AllSetDB
        local checked, qty = {}, {}
        for id, value in pairs(db.prepRaidChecked) do checked[id] = value end
        for id, value in pairs(db.prepRaidQty) do qty[id] = value end
        G.CheckRaidPlanRow(plan, previous, false)
        G.CheckRaidPlanRow(plan, replacement, true)
        for _, e in ipairs(replacement.members) do
            if not db.prepRaidChecked[e.id] then
                db.prepRaidChecked, db.prepRaidQty = checked, qty
                return false
            end
        end
    end
    local mods = AllSetGlobalDB.raidPackMods[plan.packKey]
    if mods and mods.removed then
        for _, e in ipairs(replacement.members) do mods.removed[e.id] = nil end
    end
    PinRaidRow(Picks(AllSetDB, plan.spec, plan.packKey), replacement, replacement.key)
    G.RefreshRaidSupplies()
    return true
end

function G.RaidUsageHint(def)
    if def.regional then return "额外属性仅在海加尔山、海加尔峰和深穴生效" end
    if families[def.id] and families[def.id][2] == 9 then return "爆炸物组共享1分钟冷却" end
    if def.id == 12217 then return "可与饱食和酒类叠加，喷火不受法强加成" end
    if def.tags and def.tags.food then return "饱食限一种，可与酒类和龙息红椒叠加" end
    if def.tags and def.tags.flask then return "合剂限一种，可与药剂叠加，死亡后保留" end
    if def.tags and def.tags.rum then return "酒类限一种，可与饱食同时生效" end
    if def.tags and def.tags.imbue then return "每把武器一种灌注，可与主手油或武器石叠加" end
    if def.id == 7676 then return "符文组共享2分钟冷却；蓟叶茶自身冷却5分钟" end
    if families[def.id] and families[def.id][2] == 6 then return "符文组共享2分钟冷却，可与药水分别使用" end
    if def.cat == "potion" and def.id ~= 19440 then return "药水组共享2分钟冷却" end
    if def.tags and def.tags.blasted then return "诅咒之地五选一 · 限带1件" end
    if def.tags and def.tags.firewater then
        return def.bop and "攻强 +40 · 10分钟 · 自备" or "近战攻强 +35 · 30分钟"
    end
end

local statOrder = {"crit","str","agi","sta","int","spirit","hp","armor","mp5","hp5","spellpower","healing","shadow","nature","holy","fire","frost","physical"}
local statNames = {crit="暴击",str="力量",agi="敏捷",sta="耐力",int="智力",
    spirit="精神",hp="生命上限",armor="护甲",mp5="每5秒回蓝",hp5="每5秒回血",spellpower="全系法伤",healing="治疗效果",shadow="暗影法伤",nature="自然法伤",holy="神圣法伤",fire="火焰法伤",frost="冰霜法伤",physical="物理伤害"}

function G.RaidRowHint(row, plan)
    local def = row.members[1].def
    local usage = G.RaidUsageHint(def)
    if usage then return usage end
    local mh, oh = G.RaidWeaponSlots(def, plan.mainHand, plan.offHand)
    local rogue = plan.spec and plan.spec.class == "ROGUE"
    if rogue and (row.slot == "poisonMain" or row.slot == "poisonOff") then
        return (row.slot == "poisonMain" and "主手" or "副手") .. "毒药 · 自备，可与油石叠加"
    end
    if mh ~= nil then
        if plan.previewWeapons then
            if #row.members > 1 then return "利刃用磨刀石，钝器用平衡石，两把都可涂毒" end
            if def.tags and def.tags.weapon_oil then return "主手用油，可同时涂毒" end
            if def.id == 12404 then return "利刃用磨刀石，可同时涂毒" end
            if def.id == 12643 then return "钝器用平衡石，可同时涂毒" end
            return "按武器选择用石，可同时涂毒"
        end
        local poisonHint = rogue and "，可同时涂毒" or ""
        if #row.members > 1 then
            local main, off = row.members[1], row.members[2]
            if not mh then main, off = off, main end
            return "主手：" .. main.item.name .. " · 副手：" .. off.item.name .. poisonHint
        end
        if mh and oh then
            for _, other in ipairs(plan.overview) do
                if other.slot == "oil" then return "副手用石，主手已选武器油" .. poisonHint end
            end
            if rogue then return "主副手各可用一份，两把武器都可同时涂毒" end
            return "主手或副手可用，每把武器限一种油或石"
        end
        local hand = mh and "主手" or "副手"
        if rogue then return hand .. "可用" .. poisonHint end
        return hand .. "可用，每把武器限一种油或石"
    end
    if not def.effects then return end
    local own, existing, overlap = {}, {}, {}
    for _, member in ipairs(row.members) do
        for stat, n in pairs(member.def.effects or {}) do
            if own[stat] then overlap[stat] = true end
            own[stat] = math.max(own[stat] or 0, n)
        end
    end
    for _, other in ipairs(plan.overview) do
        if other.slot ~= row.slot or (row.slot == "caster_crit" and other.key ~= row.key and other.members[1].checked) then
            for _, member in ipairs(other.members) do
                for stat, n in pairs(member.def.effects or {}) do existing[stat] = math.max(existing[stat] or 0,n) end
            end
        end
    end
    local labels = {}
    for _, stat in ipairs(statOrder) do
        if own[stat] then
            local gain = own[stat] - (existing[stat] or 0)
            local label = statNames[stat]
            labels[#labels+1] = gain <= 0 and (label .. "已覆盖") or
                (label .. " +" .. gain .. (stat == "crit" and "%" or "") .. (overlap[stat] and "（只计一次）" or ""))
        end
    end
    if own.int then labels[#labels+1] = "智力与奥术智慧取高" end
    if own.spirit then labels[#labels+1] = "精神与神圣之灵取高" end
    return table.concat(labels, " · ")
end
