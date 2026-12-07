local _, G = ...

-- Navigation is by use. A purpose can contain several independent effects.
G.supplyPurposes = {
    "合剂", "药剂", "火酒", "爆发", "应急", "回蓝", "料理", "武器增强", "工程", "其他",
}
local purposeForCat = { flask = 1, elixir = 2, potion = 5, food = 7, weapon = 8, utility = 9, other = 10 }
local families = {}
local function Family(key, purpose, ids)
    for _, id in ipairs(ids) do families[id] = { key, purpose } end
end
Family("firewater", 3, {12820, 246948})
Family("burst", 4, {250943, 250937, 250949, 9224, 250955, 250954, 250953, 250951, 250950})
Family("rage", 4, {13442})
Family("energy", 4, {7676})
Family("heal", 5, {13446, 241650, 18253})
Family("mana", 6, {13444, 20002})
Family("rune", 6, {20520, 12662})
Family("drink", 7, {21151, 18284})
Family("oil", 8, {20750, 20747, 20746, 20749, 20748, 23123})
Family("stone", 8, {12404, 12643, 18262, 23122})
Family("poison", 8, {8928, 20844, 10922, 3776, 9186})
Family("ammo", 10, {18042, 15997})

local function SlotOf(entry)
    local f = families[entry.id]
    if f then return f[1], f[2] end
    local cat = entry.catKey
    local key = (cat == "flask" or cat == "food") and cat or tostring(entry.id)
    return key, purposeForCat[cat] or 10
end

local function Allowed(entry, db, spec, engineer)
    if not entry then return false end
    local def = entry.def
    return (not def.class or def.class == spec.class) and (not def.eng or engineer)
        and ((def.phase or 1) <= 1 or db.prepIncludeP2)
end

local function Picks(db, spec)
    db.raidPlanPicks = db.raidPlanPicks or {}
    local key = spec.key .. "/" .. (db.raidScene or "raid")
    db.raidPlanPicks[key] = db.raidPlanPicks[key] or {}
    return db.raidPlanPicks[key]
end

local cachedPlan, lastEntries, lastSpec, lastScene
function G.BuildRaidPlan()
    local db, spec = G.EnsurePrepDB(), G.GetActivePrepSpec()
    if cachedPlan and lastEntries == G.prepRaidByID and lastSpec == spec and lastScene == db.raidScene then
        return cachedPlan
    end
    local plan = { overview = {}, candidates = {}, bySlot = {} }
    if not spec then return plan end
    local preset = (G.SPEC_CONSUMABLES or {})[spec.key] or {}
    local picks = Picks(db, spec)
    local dungeon = db.raidScene == "dungeon"
    local byID = G.prepRaidByID or {}
    local engineer = (G.prepRaidStats or {}).isEngineer
    local grouped, slots = {}, {}
    local function Add(slot, purpose, key, ids, recommended, group, label)
        if #ids == 0 then return end
        local members = {}
        for _, id in ipairs(ids) do
            if not Allowed(byID[id], db, spec, engineer) then return end
            members[#members + 1] = byID[id]
        end
        local options = plan.bySlot[slot]
        if not options then
            slots[#slots + 1] = slot
            options = {}
            plan.bySlot[slot] = options
        end
        local row = { slot = slot, purpose = purpose, key = key, members = members,
            group = group, label = label, recommended = recommended }
        options[#options + 1] = row
        plan.candidates[#plan.candidates + 1] = row
        return row
    end

    for _, gKey in ipairs(dungeon and preset.dungeonGroups or preset.raidGroups or {}) do
        local res = G.ResolveRaidChoiceGroup(gKey)
        if res then
            local first = byID[res.options[1].items[1]]
            if first then
                local slot, purpose = SlotOf(first)
                if purpose == 2 then slot = gKey end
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
                for _, opt in ipairs(res.options) do
                    for _, id in ipairs(opt.items) do grouped[id] = true end
                    -- Mixed weapons can recommend two stones together. Both
                    -- single-stone choices remain distinct from that pair.
                    if opt.key ~= winnerKey and (not res.matchWeapon or opt.isWinner) then
                        Add(slot, purpose, opt.key, opt.items, false, res, opt.label)
                    end
                end
            end
        end
    end
    local defaults, extras = {}, {}
    for _, id in ipairs((dungeon and preset.dungeon or preset.core) or {}) do defaults[id] = true end
    for _, id in ipairs(preset.extra or {}) do extras[id] = true end
    for _, list in ipairs(G.prepRaidLists or {}) do
        for _, e in ipairs(list) do
            if not grouped[e.id] then
                local slot, purpose = SlotOf(e)
                Add(slot, purpose, tostring(e.id), {e.id}, defaults[e.id] or (db.prepShowOptional and extras[e.id]))
            end
        end
    end
    local claimed = {}
    local function Choose(row)
        if not row then return end
        for _, e in ipairs(row.members) do
            for tag in pairs(e.def.tags or {}) do if claimed[tag] then return end end
        end
        for _, e in ipairs(row.members) do
            for tag in pairs(e.def.tags or {}) do claimed[tag] = true end
        end
        plan.overview[#plan.overview + 1] = row
        row.current = true
    end
    -- Honor explicit picks before filling other compatible effects.
    for _, slot in ipairs(slots) do
        for _, row in ipairs(plan.bySlot[slot]) do
            if picks[slot] == row.key or (picks[slot] == "auto" and row.automatic) then Choose(row); break end
        end
    end
    for _, slot in ipairs(slots) do
        local hasPick = false
        for _, row in ipairs(plan.bySlot[slot]) do if row.current then hasPick = true; break end end
        if not hasPick then
            for _, row in ipairs(plan.bySlot[slot]) do
                if row.recommended then Choose(row); break end
            end
        end
    end
    table.sort(plan.overview, function(a,b)
        if a.purpose ~= b.purpose then return a.purpose < b.purpose end
        return a.slot < b.slot
    end)
    cachedPlan, lastEntries, lastSpec, lastScene = plan, G.prepRaidByID, spec, db.raidScene
    return plan
end

function G.RaidPlanQty(entry)
    local db = AllSetDB
    local qty = entry.def.defaultQty or 5
    if db.raidScene == "dungeon" then qty = math.max(1, math.floor(qty / 2 + 0.5)) end
    local saved = db.raidPlanQty and db.raidPlanQty[db.raidScene or "raid"]
    return tonumber(saved and saved[entry.id]) or qty
end

local function UpdateRaidPlanQty(row, value, relative)
    local db, scene = AllSetDB, AllSetDB.raidScene or "raid"
    db.raidPlanQty = db.raidPlanQty or {}
    db.raidPlanQty[scene] = db.raidPlanQty[scene] or {}
    for _, e in ipairs(row.members) do
        local qty = math.max(1, math.min(200, (relative and G.RaidPlanQty(e) or 0) + value))
        db.raidPlanQty[scene][e.id] = qty
        if db.prepRaidChecked[e.id] then db.prepRaidQty[e.id] = qty end
    end
    G.RefreshRaidSupplies()
end

function G.SetRaidPlanQty(row, qty) UpdateRaidPlanQty(row, qty, false) end
function G.StepRaidPlanQty(row, delta) UpdateRaidPlanQty(row, delta, true) end

function G.CheckRaidPlanRow(plan, row, checked, pick)
    local db = AllSetDB
    if pick then
        local picks = Picks(db, G.GetActivePrepSpec())
        -- A new explicit choice wins over previously pinned, incompatible effects.
        for _, other in ipairs(plan.overview) do
            if other.slot ~= row.slot then
                for _, a in ipairs(row.members) do
                    for _, b in ipairs(other.members) do
                        for tag in pairs(a.def.tags or {}) do
                            if (b.def.tags or {})[tag] then
                                picks[other.slot] = nil
                                for _, old in ipairs(other.members) do db.prepRaidChecked[old.id] = nil end
                            end
                        end
                    end
                end
            end
        end
        picks[row.slot] = row.automatic and "auto" or row.key
        cachedPlan = nil
    end
    if checked then
        local keep = {}
        for _, e in ipairs(row.members) do keep[e.id] = true end
        for _, opt in ipairs(plan.bySlot[row.slot]) do
            for _, e in ipairs(opt.members) do
                if not keep[e.id] then db.prepRaidChecked[e.id] = nil end
            end
        end
    end
    for _, e in ipairs(row.members) do
        if checked then
            for _, id in ipairs(G.GetConflictingCheckedRaidItems(e.id)) do db.prepRaidChecked[id] = nil end
            db.prepRaidQty[e.id] = G.RaidPlanQty(e)
        end
        db.prepRaidChecked[e.id] = checked or nil
    end
end
