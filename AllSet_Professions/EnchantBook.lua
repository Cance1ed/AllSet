local addonName, M = ...
local G = AllSetCore
local Workshop = G.Workshop
local TS = C_TradeSkillUI
local ENCHANTING = 333
local recipes = Workshop.EnchantRecipes
local soulbound = { [12735] = true, [12753] = true, [12938] = true, [13180] = true }
local requested = {}
local book, scheduled, watcher
local function Read(fn, ...)
    if not fn then return end
    local ok, value = pcall(fn, ...)
    if ok and not Workshop.IsSecret(value) then return value end
end

local function ForeignBook()
    return TS and (Read(TS.IsTradeSkillLinked) or Read(TS.IsTradeSkillGuild)
        or Read(TS.IsTradeSkillGuildMember) or Read(TS.IsNPCCrafting))
end

local function OwnBook()
    if not TS or ForeignBook() or Read(TS.IsTradeSkillReady) == false then return false end
    local prof = Read(TS.GetBaseProfessionInfo)
    return prof and prof.professionID == ENCHANTING
end

function Workshop:OpenEnchantBook()
    if InCombatLockdown() or not (TS and TS.OpenTradeSkill) then return false end
    local ok, result = pcall(TS.OpenTradeSkill, ENCHANTING)
    return ok and result ~= false
end

-- Saved recipes inform the list. Only a live, personal recipe can start a cast.
function Workshop:PrepareEnchant(id)
    if not OwnBook() or (ProfessionsFrame and not ProfessionsFrame:IsShown()) then
        if not self:OpenEnchantBook() or not OwnBook() then return end
    end
    local info = Read(TS.GetRecipeInfo, id)
    return info and info.learned
end

-- Don't cache partial schematics as a free enchant. Rods are tools, not reagents.
local function Materials(id)
    local schematic = Read(TS.GetRecipeSchematic, id, false)
    local slots = schematic and schematic.reagentSlotSchematics
    if not slots then return end
    local items = {}
    for _, slot in ipairs(slots) do
        if slot.required ~= false then
            local reagent = slot.reagents and slot.reagents[1]
            local item = reagent and reagent.itemID
            local qty = slot.quantityRequired
            if not item or item <= 0 or not qty or qty <= 0 or slot.reagents[2] then return end
            items[item] = (items[item] or 0) + qty
        end
    end
    if next(items) then return items end
end

local function SaveBook()
    if not OwnBook() then return end
    local ids = Read(TS.GetAllRecipeIDs)
    if not ids or #ids == 0 then return end
    local learned, partial = {}, false
    for _, id in ipairs(ids) do
        if recipes[id] then
            local info = Read(TS.GetRecipeInfo, id)
            if not info then
                partial = true
            elseif info.learned then
                learned[id] = { name = info.name, items = Materials(id) }
            end
        end
    end
    if not next(learned) then return end
    if partial then
        for id, info in pairs(learned) do book.learned[id] = info end
    else
        book.learned, book.synced = learned, true
    end
    Workshop:RefreshConfigUI()
end

function Workshop:ApplyEnchantBook()
    if not self.professionsActive then
        if watcher then watcher:UnregisterAllEvents() end
        scheduled = nil
        return
    end
    AllSetDB.workshopBook = AllSetDB.workshopBook or {}
    book = AllSetDB.workshopBook
    book.learned = book.learned or {}
    SaveBook()
    watcher = watcher or CreateFrame("Frame")
    for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE",
        "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED", "SKILL_LINES_CHANGED" }) do
        watcher:RegisterEvent(event)
    end
    watcher:SetScript("OnEvent", function(_, event, id)
        if not Workshop.professionsActive then return end
        if event == "NEW_RECIPE_LEARNED" and not Workshop.IsSecret(id) and recipes[id] then
            book.learned[id] = book.learned[id] or {}
        end
        if scheduled then return end
        local ticket = {}
        scheduled = ticket
        C_Timer.After(0.12, function()
            if scheduled ~= ticket or not Workshop.professionsActive then return end
            scheduled = nil
            if Workshop:HasEnchanting() then
                SaveBook()
            elseif GetProfessions and GetProfessionInfo and GetProfessions() then
                book.synced, book.learned = nil, {}
            end
            if TradeFrame and TradeFrame:IsShown() then Workshop:RefreshTradeUI() end
        end)
    end)
end

-- The two-handed recipes are additional choices for melee two-handers.
-- Subclass masks also exclude ranged weapons, wands and unsupported tools.
local function Fits(rule, item)
    local target, mask = rule[1], rule[2]
    if target == "WEAPON" then
        if item.class ~= 2 or not item.weapon then return false end
    elseif target == "2HWEAPON" then
        if item.class ~= 2 or item.loc ~= target then return false end
    elseif item.class ~= 4 or target ~= item.loc then
        return false
    end
    return mask == 0 or (item.sub and math.floor(mask / 2 ^ item.sub) % 2 == 1)
end

function Workshop:EnchantTarget(slot)
    local key = slot and (slot.link or slot.itemID)
    if not key or self.IsSecret(key) then return end
    local getInfo = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not getInfo then return end
    local id, _, _, loc, icon, class, sub = getInfo(key)
    if not id or not loc or not class or not sub then
        if slot.itemID and C_Item and C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(slot.itemID)
        end
        return
    end
    loc = loc:gsub("^INVTYPE_", "")
    if loc == "ROBE" then loc = "CHEST" end
    local weapon = loc == "WEAPON" or loc == "WEAPONMAINHAND"
        or loc == "WEAPONOFFHAND" or loc == "2HWEAPON"
    return { id = id, key = key, name = slot.name, icon = slot.texture or icon,
        class = class, sub = sub, loc = loc, weapon = weapon }
end

local function BagCount(id)
    local fn = C_Item and C_Item.GetItemCount or C_Container and C_Container.GetItemCount or GetItemCount
    return Read(fn, id, false, false, false) or 0
end

-- Forever enchanting tools are cumulative. These are the runed items,
-- not the similarly named unenchanted rods used to make them.
local rods = {6218, 6339, 11130, 11145, 16207}
local rank = {}
for i, item in ipairs(rods) do rank[item] = i end
local rodNames = {
    [6218]  = {"符文铜棒", "符文銅棒", "Runed Copper Rod"},
    [6339]  = {"符文银棒", "符文銀棒", "Runed Silver Rod"},
    [11130] = {"符文金棒", "Runed Golden Rod"},
    [11145] = {"符文真银棒", "符文真銀棒", "Runed Truesilver Rod"},
    [16207] = {"符文奥金棒", "符文奧金棒", "Runed Arcanite Rod"},
}

local function HighestRod()
    for i = #rods, 1, -1 do
        if BagCount(rods[i]) > 0 then return i end
    end
    return 0
end

-- Some schematics and older cached entries include the tool among the
-- reagents. Do not edit the saved recipe or treat a tool-only list as free.
local function Reagents(items, fallback)
    if not items or not next(items) then return fallback end
    for item in pairs(items) do
        if rank[item] then
            local consumables = {}
            for mat, count in pairs(items) do
                if not rank[mat] then consumables[mat] = count end
            end
            return next(consumables) and consumables or fallback
        end
    end
    return items
end

local function IsRodRequirement(r, rod)
    local toolType = Enum and Enum.RecipeRequirementType and Enum.RecipeRequirementType.Totem or 1
    if r.type ~= nil and r.type ~= toolType then return false end
    if r.itemID then return r.itemID == rod end
    if type(r.name) ~= "string" then return false end
    local name = r.name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
    if name == "" then return false end
    for _, alias in ipairs(rodNames[rod] or {}) do
        if name == alias then return true end
    end
    return name == Read(C_Item and C_Item.GetItemNameByID, rod)
end

local function Requirements(id, rod, current, highest)
    local requirements = current and Read(TS.GetRecipeRequirements, id)
    local liveRodMet = false
    if requirements then
        for _, r in ipairs(requirements) do
            if IsRodRequirement(r, rod) then
                liveRodMet = r.met == true
            elseif r.met == false then
                -- A higher rod cannot satisfy a different tool, focus or location.
                return r.name or rod
            end
        end
    end
    if liveRodMet then return end
    local minimum = rank[rod]
    if minimum then
        if highest < minimum then return rod end
    elseif BagCount(rod) < 1 then
        return rod
    end
end

local function CheckRecipe(id, rule, current, foreign, highest, audit)
    local cache = book or AllSetDB.workshopBook
    local saved = cache and cache.learned and cache.learned[id]
    local info = not foreign and TS and Read(TS.GetRecipeInfo, id)
    local learned
    if current and info then
        learned = info.learned == true
    elseif saved or (info and info.learned) or Workshop:IsSpellKnown(id) then
        learned = true
    elseif (info and info.learned == false) or (cache and cache.synced) then
        learned = false
    end
    if not audit and not learned then return end
    local name = info and info.name or Workshop:GetSpellName(id) or saved and saved.name
    if not name and not requested[id] and C_Spell and C_Spell.RequestLoadSpellData then
        requested[id] = true
        C_Spell.RequestLoadSpellData(id)
    end
    local items = Reagents(current and Materials(id) or saved and saved.items, rule[5])
    local row = { id = id, name = name or ("#" .. id), skill = rule[3], target = rule[1],
        tool = Requirements(id, rule[4], current, highest), materials = {}, missing = 0, buyable = 0 }
    for item, qty in pairs(items) do
        local have = BagCount(item)
        local need = math.max(0, qty - have)
        local bound = soulbound[item]
        if need > 0 then
            row.missing = row.missing + 1
            if not bound then row.buyable = row.buyable + 1 end
        end
        row.materials[#row.materials + 1] = { id = item, have = have, qty = qty, need = need, bound = bound }
    end
    table.sort(row.materials, function(a, b)
        if a.need ~= b.need then return a.need > b.need end
        return a.id < b.id
    end)
    row.learned = learned
    row.rodName = rodNames[rule[4]] and rodNames[rule[4]][1]
    row.supplied = row.missing == 0 and not row.tool
    row.ready = learned == true and row.supplied
    return row
end

-- Share the trade checks without enabling the trade panel or its event watchers.
-- One snapshot per visible page, and a fresh one when the user clicks.
function Workshop:AuditEnchantReader()
    local current, foreign, highest = OwnBook(), ForeignBook(), HighestRod()
    return function(id)
        local rule = recipes[id]
        if rule then return CheckRecipe(id, rule, current, foreign, highest, true) end
    end
end

function Workshop:EnchantOptions(item, onlyID)
    local rows, ready, missing = {}, 0, 0
    local applicable = false
    local current, foreign = OwnBook(), ForeignBook()
    -- Every list refresh and pre-cast recheck gets a fresh bag snapshot.
    local highest = HighestRod()
    for id, rule in pairs(recipes) do
        if (not onlyID or onlyID == id) and Fits(rule, item) then
            applicable = true
            local row = CheckRecipe(id, rule, current, foreign, highest)
            if row then
                if row.ready then ready = ready + 1 end
                if row.missing > 0 then missing = missing + 1 end
                rows[#rows + 1] = row
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.ready ~= b.ready then return a.ready end
        if a.missing ~= b.missing then return a.missing < b.missing end
        if a.skill ~= b.skill then return a.skill > b.skill end
        return a.id < b.id
    end)
    return rows, ready, missing, book.synced, applicable
end
