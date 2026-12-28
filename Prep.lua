local _, G = ...

-------------------------------------------------------------------------------
-- AllSet · Forever (16001) Enchant Audit, Raid Prep & Reagent Engine
--  * Auto-detects all 9 Classes x 28 Specs (manual override supported)
--  * Audits all 12 enchantable Forever gear slots (including Neck / Off-Hand / Scope)
--  * Matches weapon shapes dynamically (2H Staff/Melee vs 1H+Shield/OffHand/DualWield)
--  * Reads Bag + Bank/Mail inventory (native + Syndicator live cache)
--  * Expands checked enchants into merged raw materials (with BoP flagging)
--  * Generates Auctionator Shopping List with exact net quantities + Enchanter LFW text
-------------------------------------------------------------------------------

local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Subclass sets for weapon/scope matching
local SCOPEABLE_RANGED = { [2] = true, [3] = true, [18] = true } -- Bow, Gun, Crossbow

local DEFAULT_SPEC_BY_CLASS = {
    WARRIOR = "WARRIOR:fury",
    PALADIN = "PALADIN:retribution",
    HUNTER  = "HUNTER:marksmanship",
    ROGUE   = "ROGUE:combat",
    PRIEST  = "PRIEST:holy",
    SHAMAN  = "SHAMAN:elemental",
    MAGE    = "MAGE:frost",
    WARLOCK = "WARLOCK:destruction",
    DRUID   = "DRUID:restoration",
}

local CLASS_TAB_TO_SPEC = {
    WARRIOR = { "WARRIOR:arms", "WARRIOR:fury", "WARRIOR:protection" },
    PALADIN = { "PALADIN:holy", "PALADIN:protection", "PALADIN:retribution" },
    HUNTER  = { "HUNTER:beastmastery", "HUNTER:marksmanship", "HUNTER:survival" },
    ROGUE   = { "ROGUE:assassination", "ROGUE:combat", "ROGUE:subtlety" },
    PRIEST  = { "PRIEST:discipline", "PRIEST:holy", "PRIEST:shadow" },
    SHAMAN  = { "SHAMAN:elemental", "SHAMAN:enhancement", "SHAMAN:restoration" },
    MAGE    = { "MAGE:arcane", "MAGE:fire", "MAGE:frost" },
    WARLOCK = { "WARLOCK:affliction", "WARLOCK:demonology", "WARLOCK:destruction" },
    DRUID   = { "DRUID:balance", "DRUID:feralcat", "DRUID:restoration", "DRUID:restoration" },
}

-------------------------------------------------------------------------------
-- SavedVariables Initialization for Prep State
-------------------------------------------------------------------------------
function G.EnsurePrepDB()
    AllSetDB = AllSetDB or {}
    local db = AllSetDB
    if db.prepSpecAuto == nil then db.prepSpecAuto = true end
    if db.prepIncludeP2 == nil then db.prepIncludeP2 = false end
    if db.prepShowOptional == nil then db.prepShowOptional = false end
    if db.prepDeductOwned == nil then db.prepDeductOwned = true end
    if db.prepIncludeBank == nil then db.prepIncludeBank = false end
    if db.prepHideOkEnchants == nil then db.prepHideOkEnchants = false end
    if type(db.prepEnchantPicks) ~= "table" then db.prepEnchantPicks = {} end
    if type(db.prepEnchantChecked) ~= "table" then db.prepEnchantChecked = {} end
    if type(db.prepRaidChecked) ~= "table" then db.prepRaidChecked = {} end
    if type(db.prepRaidQty) ~= "table" then db.prepRaidQty = {} end
    if type(db.raidPlanQty) ~= "table" then
        local raidQty = {}
        for id, qty in pairs(db.prepRaidQty) do raidQty[id] = qty end
        db.raidPlanQty = { raid = raidQty }
    end
    if not db.raidStackRulesVersion then G.MigrateRaidSelections(db) end
    if db.supplySubMode == nil then
        local lv = UnitLevel("player") or 1
        db.supplySubMode = (lv >= 55) and "raid" or "level"
    end
    AllSetGlobalDB = AllSetGlobalDB or {}
    if type(AllSetGlobalDB.raidPackMods) ~= "table" then AllSetGlobalDB.raidPackMods = {} end
    if type(AllSetGlobalDB.customRaidPacks) ~= "table" then AllSetGlobalDB.customRaidPacks = {} end
    if type(AllSetGlobalDB.raidPackChoices) ~= "table" then AllSetGlobalDB.raidPackChoices = {} end
    return db
end

-------------------------------------------------------------------------------
-- 28-Spec Detection (Multi-API safe for WoW Forever 16001)
-------------------------------------------------------------------------------
local function DetectDominantTab()
    if G.GetDominantTalentTab then
        local tab = G.GetDominantTalentTab()
        if tab then return tab end
    end
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecialization then
        local ok, idx = pcall(C_SpecializationInfo.GetSpecialization)
        if ok and type(idx) == "number" and idx >= 1 and idx <= 4 then
            return idx
        end
    end
    if GetSpecialization then
        local ok, idx = pcall(GetSpecialization)
        if ok and type(idx) == "number" and idx >= 1 and idx <= 4 then
            return idx
        end
    end
    if GetNumTalentTabs and GetTalentTabInfo then
        local bestTab, bestPts = nil, 0
        local n = GetNumTalentTabs() or 0
        for t = 1, n do
            local _, _, pts = GetTalentTabInfo(t)
            pts = tonumber(pts) or 0
            if pts > bestPts then
                bestPts = pts
                bestTab = t
            end
        end
        if bestTab and bestPts > 0 then return bestTab end
    end
    return nil
end

function G.DetectPrepSpecKey()
    local _, class = UnitClass("player")
    if not class then return "WARRIOR:fury" end

    local tab = DetectDominantTab()
    local list = CLASS_TAB_TO_SPEC[class]
    local detected = (list and tab and list[tab]) or DEFAULT_SPEC_BY_CLASS[class] or "WARRIOR:fury"

    -- Disambiguate Druid Feral Cat vs Feral Bear via active form or profile preference
    if class == "DRUID" and (detected == "DRUID:feralcat" or tab == 2) then
        local db = AllSetDB
        if db and db.profileKey == "tank_bear" then
            return "DRUID:feralbear"
        end
        if GetShapeshiftFormID then
            local ok, formID = pcall(GetShapeshiftFormID)
            if ok and (formID == 5 or formID == 8) then -- Bear / Dire Bear
                return "DRUID:feralbear"
            end
        end
    end

    -- If no talent points spent yet, fall back to active profile hint
    if not tab and AllSetDB and AllSetDB.profileKey then
        local pk = AllSetDB.profileKey
        if class == "WARRIOR" then
            if pk == "tank_plate" then return "WARRIOR:protection" end
            if pk == "str_2h" then return "WARRIOR:arms" end
            return "WARRIOR:fury"
        elseif class == "PALADIN" then
            if pk == "healer" then return "PALADIN:holy" end
            if pk == "tank_plate" then return "PALADIN:protection" end
            return "PALADIN:retribution"
        elseif class == "PRIEST" then
            return (pk == "caster_dps") and "PRIEST:shadow" or "PRIEST:holy"
        elseif class == "SHAMAN" then
            if pk == "healer" then return "SHAMAN:restoration" end
            if pk == "str_2h" or pk == "agi_dw" then return "SHAMAN:enhancement" end
            return "SHAMAN:elemental"
        elseif class == "DRUID" then
            if pk == "tank_bear" then return "DRUID:feralbear" end
            if pk == "feral_dps" then return "DRUID:feralcat" end
            if pk == "caster_dps" then return "DRUID:balance" end
            return "DRUID:restoration"
        end
    end

    return detected
end

function G.GetActivePrepSpecKey()
    local db = G.EnsurePrepDB()
    if db.prepSpecAuto or not db.prepSpecKey or not G.PREP_SPEC_BY_KEY[db.prepSpecKey] then
        local auto = G.DetectPrepSpecKey()
        db.prepSpecKey = auto
        return auto
    end
    return db.prepSpecKey
end

function G.GetActivePrepSpec()
    local key = G.GetActivePrepSpecKey()
    return G.PREP_SPEC_BY_KEY[key] or G.PREP_SPECS[1]
end

function G.SetPrepSpecKey(key)
    local db = G.EnsurePrepDB()
    if key == "auto" then
        db.prepSpecAuto = true
        db.prepSpecKey = G.DetectPrepSpecKey()
    elseif G.PREP_SPEC_BY_KEY[key] then
        db.prepSpecAuto = false
        db.prepSpecKey = key
    end
    -- Clear per-slot manual overrides that no longer fit the new spec
    db.prepEnchantPicks = {}
    G.RefreshPrepData()
end

-------------------------------------------------------------------------------
-- Item Metadata & Live Inventory / Bank Counts (Native + Syndicator)
-------------------------------------------------------------------------------
-- English titles can contain non-ASCII punctuation, including an en dash.
local function HasHanName(name)
    return type(name) == "string" and name:find("[\228-\233][\128-\191][\128-\191]") ~= nil
end

local itemMetaCache = {}

function G.GetPrepItemMeta(itemID)
    if not itemID then return nil end
    local cached = itemMetaCache[itemID]
    if cached and cached.ready then return cached end

    local fallbackName = (G.PREP_ITEM_NAMES and G.PREP_ITEM_NAMES[itemID])
        or (G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID] and G.RAID_CONSUMABLES[itemID].name)
        or (G.supplyByID and G.supplyByID[itemID] and G.supplyByID[itemID].name)

    local name, link, quality, ilvl, minLevel, _, _, _, _, icon, _, _, _, bindType = C_Item.GetItemInfo(itemID)
    if not name then
        if C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
        local _, _, _, _, instIcon = C_Item.GetItemInfoInstant(itemID)
        return {
            ready = false,
            id = itemID,
            name = fallbackName or ("物品 #" .. tostring(itemID)),
            link = "item:" .. tostring(itemID),
            quality = 1,
            reqLevel = 0,
            icon = instIcon or QUESTION_ICON,
            desc = (G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID] and G.RAID_CONSUMABLES[itemID].desc) or "",
        }
    end

    local raidDef = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID]
    local isFood = raidDef and raidDef.cat == "food"
    local useDesc = nil
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            local rawUse = nil
            local foodBuff = nil
            for i = 2, #data.lines do
                local txt = data.lines[i] and data.lines[i].leftText
                if type(txt) == "string" and txt ~= "" then
                    if not rawUse then
                        rawUse = G.StripUsePrefix(txt)
                    end
                    if isFood and not foodBuff then
                        foodBuff = G.ExtractFoodBuff(txt)
                    end
                end
            end
            if isFood then
                if foodBuff then
                    useDesc = foodBuff
                elseif rawUse and rawUse ~= "" and not rawUse:find("保持坐姿", 1, true) and not rawUse:find("恢复总计", 1, true) then
                    useDesc = G.FirstSentence(rawUse)
                end
            elseif rawUse and rawUse ~= "" then
                useDesc = rawUse
            end
        end
    end

    local displayName = name
    if (not GetLocale or GetLocale() == "zhCN") and not HasHanName(name) and HasHanName(fallbackName) then
        displayName = fallbackName
    end
    local info = {
        ready = true,
        id = itemID,
        name = displayName,
        baseName = displayName ~= name and name or nil,
        bindType = bindType,
        link = link or ("item:" .. tostring(itemID)),
        quality = quality or 1,
        reqLevel = (type(minLevel) == "number" and minLevel > 0) and minLevel or 0,
        icon = icon or select(5, C_Item.GetItemInfoInstant(itemID)) or QUESTION_ICON,
        desc = useDesc or (G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID] and G.RAID_CONSUMABLES[itemID].desc) or "",
    }
    itemMetaCache[itemID] = info
    return info
end

function G.GetEnchantDisplayName(ench)
    if not ench then return "" end
    local zhCN = not GetLocale or GetLocale() == "zhCN"
    if ench.itemID then
        local m = G.GetPrepItemMeta(ench.itemID)
        if m and m.ready and m.name and (not zhCN or HasHanName(m.name)) then return m.name end
        -- Several different arcanums share the same generic use-spell name.
        if ench.name then return ench.name end
    end
    if ench.spell and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, ench.spell)
        if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
            -- Prefer concise Chinese name when client is zhCN; keep curated zhCN if spell returns English
            if HasHanName(info.name) or (not zhCN and info.name:find("[\128-\255]")) then
                return info.name
            end
        end
    end
    return ench.name or ("附魔 #" .. tostring(ench.spell or 0))
end

function G.GetEnchantIcon(ench)
    if not ench then return QUESTION_ICON end
    if ench.itemID then
        local _, _, _, _, instIcon = C_Item.GetItemInfoInstant(ench.itemID)
        if instIcon then return instIcon end
    end
    if ench.spell and C_Spell and C_Spell.GetSpellTexture then
        local ok, tex = pcall(C_Spell.GetSpellTexture, ench.spell)
        if ok and tex then return tex end
    end
    if ench.spell and GetSpellTexture then
        local ok, tex = pcall(GetSpellTexture, ench.spell)
        if ok and tex then return tex end
    end
    return "Interface\\Icons\\Trade_Engraving"
end

-- Returns bagCount, bankCount (including reagent bank/mail via Syndicator if installed), totalCount
function G.GetPrepOwnedCount(itemID)
    if not itemID then return 0, 0, 0 end
    local countFn = (C_Item and C_Item.GetItemCount) or (C_Container and C_Container.GetItemCount) or GetItemCount
    local bag = (countFn and countFn(itemID, false)) or 0
    local bank = 0

    if Syndicator and Syndicator.API and Syndicator.API.IsReady and Syndicator.API.IsReady()
        and Syndicator.API.GetInventoryInfoByItemID and Syndicator.API.GetCurrentCharacter
    then
        local okCur, curChar = pcall(Syndicator.API.GetCurrentCharacter)
        local okInfo, info = pcall(Syndicator.API.GetInventoryInfoByItemID, itemID, true, true)
        if okCur and okInfo and type(info) == "table" and type(info.characters) == "table" then
            for _, c in ipairs(info.characters) do
                local full = c.character and c.realmNormalized and (c.character .. "-" .. c.realmNormalized)
                if (curChar and full == curChar) or (c.character == UnitName("player")) then
                    bag = math.max(bag, tonumber(c.bags) or 0)
                    bank = (tonumber(c.bank) or 0) + (tonumber(c.mail) or 0)
                    break
                end
            end
        end
    elseif countFn then
        local withBank = countFn(itemID, true) or bag
        bank = math.max(0, withBank - bag)
    end

    return bag, bank, bag + bank
end

function G.GetPrepEffectiveOwned(itemID)
    local db = G.EnsurePrepDB()
    local bag, bank = G.GetPrepOwnedCount(itemID)
    if not db.prepDeductOwned then return 0, bag, bank end
    return bag + (db.prepIncludeBank and bank or 0), bag, bank
end

-------------------------------------------------------------------------------
-- Enchant Cost & Weapon-Shape Compatibility
-------------------------------------------------------------------------------
function G.GetEnchantCost(ench, compare)
    if not ench then return 0, false, false end
    if ench.kind == "item" and ench.itemID then
        local p = G.GetSupplyMarketPrice and G.GetSupplyMarketPrice(ench.itemID)
        return p or 0, (p ~= nil and p > 0), false, (p and p > 0) and p or nil
    end
    if type(ench.reagents) == "table" and #ench.reagents > 0 then
        local total, pricedAny, hasBop = 0, false, false
        local comparable = compare
        for _, rg in ipairs(ench.reagents) do
            if rg.bop then
                hasBop = true
                if comparable then
                    local bags, bank = G.GetPrepOwnedCount(rg.id)
                    if bags + (AllSetDB.prepIncludeBank and bank or 0) < rg.count then comparable = false end
                end
            else
                local p = G.GetSupplyMarketPrice and G.GetSupplyMarketPrice(rg.id)
                if p and p > 0 then
                    total = total + p * (rg.count or 1)
                    pricedAny = true
                else
                    comparable = false
                end
            end
        end
        total = total + (ench.questFee or 0)
        return total, pricedAny, hasBop, comparable and pricedAny and total or nil
    end
    return 0, false, true
end

local NON_ENCHANT_PREFIXES = {
    "装备：", "装备:", "Equip:",
    "使用：", "使用:", "Use:",
    "套装：", "套装:", "Set:",
    "(", "（",
}

local function InspectEquippedSlotMeta(invSlot)
    local link = GetInventoryItemLink("player", invSlot)
    if not link then return nil end
    local itemID = GetInventoryItemID("player", invSlot)
    local icon = GetInventoryItemTexture("player", invSlot)
    local quality = GetInventoryItemQuality("player", invSlot) or 1
    local name = link:match("|h%[(.-)%]|h") or (itemID and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)) or "已装备"

    local enchantID = 0
    local itemString = link:match("item:([%-%d:]+)")
    if itemString then
        local _, eStr = strsplit(":", itemString)
        enchantID = tonumber(eStr) or 0
    end

    local equipLoc, classID, subClassID
    if itemID then
        local _, _, _, loc, _, cID, sID = C_Item.GetItemInfoInstant(itemID)
        equipLoc, classID, subClassID = loc, cID, sID
    end

    -- Read existing green enchant text line from tooltip as fallback display when enchantID isn't in DB
    local currentEnchantText = nil
    if enchantID > 0 and C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local ok, td = pcall(C_TooltipInfo.GetInventoryItem, "player", invSlot)
        if ok and type(td) == "table" and type(td.lines) == "table" then
            for _, ln in ipairs(td.lines) do
                local lc = ln.leftColor
                local txt = ln.leftText
                if type(txt) == "string" and txt ~= "" and lc then
                    -- Enchant lines are bright green (r < 0.15, g > 0.85, b < 0.15) and don't start with 装备:/使用:/套装:/(
                    if (lc.r or 1) < 0.15 and (lc.g or 0) > 0.85 and (lc.b or 1) < 0.15
                        and not G.StartsWithAny(txt, NON_ENCHANT_PREFIXES)
                    then
                        currentEnchantText = txt
                        break
                    end
                end
            end
        end
    end

    return {
        id = itemID,
        link = link,
        name = name,
        icon = icon,
        quality = quality,
        enchantID = enchantID,
        currentEnchantText = currentEnchantText,
        equipLoc = equipLoc,
        classID = classID,
        subClassID = subClassID,
    }
end

local function DoesEnchantFitSlotAndItem(ench, slotKey, eq, mhEq)
    if not ench or not ench.slots or not ench.slots[slotKey] then return false end

    if slotKey == "mainhand" then
        if not eq then return true end
        local is2H = (eq.equipLoc == "INVTYPE_2HWEAPON")
        if ench.spell == 7218 and eq.subClassID then
            -- Iron Counterweight accepts two-handed axes, maces, swords and polearms.
            local sub = eq.subClassID
            return is2H and (sub == 1 or sub == 5 or sub == 6 or sub == 8)
        end
        if ench.wkind == "twohand" then return is2H end
        if ench.wkind == "weapon" then return true end
        return false
    elseif slotKey == "offhand" then
        if not eq then
            -- If wearing 2H in mainhand, offhand cannot take any enchant
            if mhEq and mhEq.equipLoc == "INVTYPE_2HWEAPON" then return false end
            return true
        end
        if eq.equipLoc == "INVTYPE_SHIELD" or (eq.classID == 4 and eq.subClassID == 6) then
            -- The Holy Paladin guide lists Wisdom for off-hand frills and shields.
            return ench.wkind == "shield" or ench.spell == 1219579
        elseif eq.equipLoc == "INVTYPE_HOLDABLE" then
            return ench.wkind == "held"
        elseif eq.classID == 2 then
            return ench.wkind == "weapon"
        end
        return false
    elseif slotKey == "ranged" then
        if not eq then return false end
        return (eq.classID == 2 and SCOPEABLE_RANGED[eq.subClassID] == true and ench.wkind == "scope")
    end

    return true
end

-------------------------------------------------------------------------------
-- Enchant Audit State
-------------------------------------------------------------------------------
G.prepEnchantSlots = {}   -- ordered array 1..12 with audit info & candidate enchants
G.prepEnchantByKey = {}   -- slotKey -> audit row
G.prepEnchantStats = { missing = 0, alt = 0, ok = 0, checked = 0 }

-- Preserve the guide order after phase/equipment filtering. Manual choices never enter price comparison.
local function BuildEnchantCandidates(guide, key, eq, mhEq, db)
    local includeP2, byPrice = db.prepIncludeP2, db.enchantPlanStrategy == "price"
    local slots = guide and guide.slots or {}
    local order = slots[key]
    if key == "mainhand" and eq.equipLoc == "INVTYPE_2HWEAPON" and slots.mainhand2h then
        order = slots.mainhand2h
    end
    local result, seen = {}, {}
    local function add(id, tier)
        local ench = G.ENCHANT_DB[id]
        if seen[id] or not ench or (not includeP2 and (ench.phase or 1) > 1)
            or not DoesEnchantFitSlotAndItem(ench, key, eq, mhEq) then return end
        seen[id] = true
        local cost, hasPrice, hasBop, quote = G.GetEnchantCost(ench, byPrice and tier and #result < 2)
        result[#result + 1] = {
            ench = ench, spell = id, name = G.GetEnchantDisplayName(ench), icon = G.GetEnchantIcon(ench),
            stats = ench.stats or "", cost = cost, hasPrice = hasPrice, hasBop = hasBop, quote = quote,
            isGuide = tier == "guide", rank = #result + 1, tier = tier,
        }
    end
    for _, id in ipairs(order or {}) do add(id, "guide") end
    local first = result[1]
    if first and #result == 1 then
        local nextRank = G.ENCHANT_NEXT_RANK[first.spell]
        if nextRank then add(nextRank, "budget") end
    end
    local runnerUp = result[2]
    local automatic = first
    if byPrice and first and first.quote and runnerUp and runnerUp.quote and runnerUp.quote < first.quote then
        automatic = runnerUp
    end
    for _, id in ipairs(guide and guide.manual and guide.manual[key] or {}) do add(id) end
    if #result == 0 then
        -- Keep the picker order deterministic when only the general catalog has matches.
        for id in pairs(G.ENCHANT_DB) do add(id) end
        table.sort(result, function(a, b)
            if a.name == b.name then return a.spell < b.spell end
            return a.name < b.name
        end)
    else
        -- Keep compatible choices from older versions' unrestricted slot pickers.
        if db.prepEnchantPicks[key] then add(db.prepEnchantPicks[key]) end
        if type(db.prepEnchantChecked[key]) == "number" then add(db.prepEnchantChecked[key]) end
    end
    if not automatic and result[1] then
        automatic = result[1]
        automatic.tier = "fallback"
    end
    return result, automatic, order and #order > 0
end

function G.RefreshEnchantAudit()
    local db = G.EnsurePrepDB()
    local specKey = G.GetActivePrepSpecKey()
    local guide = G.SPEC_ENCHANTS and G.SPEC_ENCHANTS[specKey]

    local mhEq = InspectEquippedSlotMeta(16)
    local out = {}
    local byKey = {}
    local missing, alt, okCnt, checked = 0, 0, 0, 0

    for _, sDef in ipairs(G.ENCHANT_SLOTS) do
        local eq = (sDef.invSlot == 16) and mhEq or InspectEquippedSlotMeta(sDef.invSlot)

        -- Determine whether the equipped item in this slot can be enchanted
        local enchantable = true
        local naReason = nil
        if not eq then
            if sDef.key == "offhand" and mhEq and mhEq.equipLoc == "INVTYPE_2HWEAPON" then
                enchantable = false
                naReason = "双手武器占用"
            else
                enchantable = false
                naReason = "未装备"
            end
        elseif sDef.key == "ranged" then
            if not (eq.classID == 2 and SCOPEABLE_RANGED[eq.subClassID]) then
                enchantable = false
                naReason = "魔杖/圣物/投掷不可附魔"
            end
        end

        local candidates, automatic, hasGuide = {}, nil, false
        if enchantable then
            candidates, automatic, hasGuide = BuildEnchantCandidates(guide, sDef.key, eq, mhEq, db)
        end
        local pickedSpell = db.prepEnchantPicks[sDef.key]
        local selectedCand = automatic
        local checkedSpell = db.prepEnchantChecked[sDef.key]
        local cartCandidate
        for _, cand in ipairs(candidates) do
            if cand.spell == pickedSpell then selectedCand = cand end
            if cand.spell == checkedSpell then cartCandidate = cand end
        end
        -- Older saves used a slot checkbox without a spell ID. Resolve it once.
        if checkedSpell == true then cartCandidate = selectedCand end
        if checkedSpell then db.prepEnchantChecked[sDef.key] = cartCandidate and cartCandidate.spell end
        if enchantable and not selectedCand then
            naReason = hasGuide and "指南推荐受阶段或装备限制" or "该部位暂无可用附魔"
        end
        if #candidates == 0 then enchantable = false end

        -- Determine enchant audit status
        local status = "na"
        local curEnchName = nil
        if enchantable and selectedCand then
            if eq.enchantID == 0 then
                status = "missing"
                missing = missing + 1
            else
                -- Identify currently applied enchant name
                local effRows = G.ENCHANT_BY_EFFECT and G.ENCHANT_BY_EFFECT[eq.enchantID]
                if effRows then
                    for _, er in ipairs(effRows) do
                        if er.slots and er.slots[sDef.key] then
                            curEnchName = G.GetEnchantDisplayName(er)
                            break
                        end
                    end
                    curEnchName = curEnchName or G.GetEnchantDisplayName(effRows[1])
                end
                curEnchName = curEnchName or eq.currentEnchantText or ("附魔 #" .. tostring(eq.enchantID))

                -- An installed first choice stays valid when the budget plan would buy a cheaper one.
                if selectedCand.ench.effect == eq.enchantID or
                    (db.enchantPlanStrategy == "price" and selectedCand.spell ~= pickedSpell and
                     candidates[1].isGuide and candidates[1].ench.effect == eq.enchantID) then
                    status = "ok"
                    okCnt = okCnt + 1
                else
                    status = "alt"
                    alt = alt + 1
                end
            end
        end

        if cartCandidate then checked = checked + 1 end

        local row = {
            index = sDef.index,
            key = sDef.key,
            invSlot = sDef.invSlot,
            slotName = sDef.name,
            slotShort = sDef.short,
            equipped = eq,
            enchantable = enchantable,
            naReason = naReason,
            status = status,          -- "missing" | "alt" | "ok" | "na"
            curEnchName = curEnchName,
            candidates = candidates,
            selected = selectedCand,
            manualPick = selectedCand and selectedCand.spell == pickedSpell or false,
            checked = cartCandidate ~= nil and cartCandidate == selectedCand,
            cartCandidate = cartCandidate,
        }
        out[#out + 1] = row
        byKey[sDef.key] = row
    end

    G.prepEnchantSlots = out
    G.prepEnchantByKey = byKey
    G.prepEnchantStats = { missing = missing, alt = alt, ok = okCnt, checked = checked }
end

-- Count the enchant already on this slot once, independently of bag and bank deductions.
function G.GetEnchantNeedQty(row, ench, target)
    target = target or G.GetPlanSlotQty(row.key, ench.spell)
    local current = row.equipped and row.equipped.enchantID
    local meetsPlan = row.status == "ok" and row.selected and row.selected.ench == ench
    if current and current > 0 and (ench.effect == current or meetsPlan) then
        return math.max(0, target - 1)
    end
    return target
end

function G.SetEnchantChecked(slotKey, checked)
    local db = G.EnsurePrepDB()
    local row = G.prepEnchantByKey and G.prepEnchantByKey[slotKey]
    if checked and (not row or not row.selected) then return end
    db.prepEnchantChecked[slotKey] = checked and row.selected.spell or nil
    G.RefreshEnchantAudit()
end

-------------------------------------------------------------------------------
-- Endgame Raid Consumables State, Profession / Weapon Detection & Smart Choice
-- Optimizer (Mutually-Exclusive Live AH Price Comparison + P1/P2 Phase Gating)
-------------------------------------------------------------------------------
G.prepRaidLists = {}         -- catIndex (1..7) -> list of entries
G.prepRaidAll = {}           -- spec overview list (core + choice alts + optional if enabled)
G.prepRaidByID = {}          -- itemID -> entry
G.prepRaidChoiceResults = {} -- groupKey -> resolved choice-group object
G.prepActivePack = nil       -- active role/custom combo pack state
G.prepRaidStats = { checked = 0, needItems = 0, estCost = 0, hiddenOptional = 0, hiddenP2 = 0 }

local BLADED_WEAPONS = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true }
local BLUNT_WEAPONS  = { [4] = true, [5] = true, [10] = true, [13] = true }

function G.IsPlayerEngineer()
    if GetProfessions and GetProfessionInfo then
        local ok, p1, p2 = pcall(GetProfessions)
        if ok then
            for _, idx in ipairs({ p1, p2 }) do
                if idx then
                    local ok2, name, _, _, _, _, _, skillLine = pcall(GetProfessionInfo, idx)
                    if ok2 and (skillLine == 202
                        or (type(name) == "string" and (name:find("工程", 1, true) or name:lower():find("engineering", 1, true))))
                    then
                        return true
                    end
                end
            end
        end
    end
    if GetNumSkillLines and GetSkillLineInfo then
        local ok, n = pcall(GetNumSkillLines)
        if ok and type(n) == "number" then
            for i = 1, n do
                local ok2, name, isHeader = pcall(GetSkillLineInfo, i)
                if ok2 and not isHeader and type(name) == "string"
                    and (name:find("工程", 1, true) or name:lower():find("engineering", 1, true))
                then
                    return true
                end
            end
        end
    end
    if IsPlayerSpell then
        for _, sid in ipairs({ 4036, 4037, 4038, 12656 }) do
            local ok, known = pcall(IsPlayerSpell, sid)
            if ok and known then return true end
        end
    end
    return false
end

function G.MeleeWeaponKind(class, subclass)
    if class ~= 2 then return end
    if BLADED_WEAPONS[subclass] then return "sharp" end
    if BLUNT_WEAPONS[subclass] then return "blunt" end
end

local function WeaponKind(slot)
    local id = GetInventoryItemID and GetInventoryItemID("player", slot)
    local info = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not (id and info) then return end
    local _, _, _, loc, _, class, subclass = info(id)
    if class ~= 2 or loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT" then return end
    return G.MeleeWeaponKind(class, subclass)
end

function G.RaidWeaponHands()
    return WeaponKind(16), WeaponKind(17)
end

-- A rogue template on another class has two possible hands, but their weapon
-- types cannot be inferred from the logged-in character's equipment.
function G.RaidPlanWeaponHands(spec)
    if spec and spec.class == "ROGUE" then
        local _, playerClass = UnitClass("player")
        if playerClass and playerClass ~= "ROGUE" then return "unknown", "unknown", true end
    end
    return G.RaidWeaponHands()
end

function G.DetectPlayerMeleeWeaponKinds(spec)
    local main, off = G.RaidPlanWeaponHands(spec)
    return main == "sharp" or off == "sharp", main == "blunt" or off == "blunt"
end

-- Budget mode uses the appropriate dense stone. Tanks and feral druids
-- retain that recommendation even when optimizing other supplies.
local elementalSpecs = {
    ["WARRIOR:arms"] = true, ["WARRIOR:fury"] = true,
    ["ROGUE:combat"] = true, ["ROGUE:assassination"] = true, ["ROGUE:subtlety"] = true,
    ["HUNTER:survival"] = true, ["SHAMAN:enhancement"] = true, ["PALADIN:retribution"] = true,
}
local function PhysicalRetribution()
    -- Never use another class's equipment to score a shopping preview. Reuse
    -- the equipped-gear snapshot and Ret weights, ignoring temporary buffs.
    if select(2, UnitClass("player")) ~= "PALADIN" then return false end
    local weights = G.GEAR_SPEC_BY_KEY["PALADIN:retribution"].weights
    local physical, spell = 0, 0
    for _, item in pairs(G.equipped or {}) do
        local stats = item.stats or {}
        physical = physical + (stats.STRENGTH or 0) * weights.STRENGTH
            + (stats.AGILITY or 0) * weights.AGILITY + (stats.ATTACK_POWER or 0) * weights.ATTACK_POWER
        spell = spell + math.max(stats.SPELL_POWER or 0, stats.SPELL_DAMAGE_DONE or 0) * weights.SPELL_POWER
            + (stats.HOLY_DAMAGE_DONE or 0) * weights.HOLY_DAMAGE_DONE
    end
    return physical > spell
end

function G.WeaponEnhancementStyle(spec)
    local key = spec and spec.key
    if key == "PALADIN:protection" or (key == "PALADIN:retribution" and not PhysicalRetribution()) then
        return "wizard"
    end
    if elementalSpecs[key] and AllSetDB.raidPlanStrategy ~= "price" then return "elemental" end
    return "dense"
end

-- Physical Ret shares the normal Ret pack's food, buffs and overrides.
-- Derive a separate template so switching gear never mutates a saved pack.
local physicalRetPreset
function G.RaidSupplyPreset(spec)
    local preset = spec and G.SPEC_CONSUMABLES and G.SPEC_CONSUMABLES[spec.key]
    if not preset or spec.key ~= "PALADIN:retribution" or G.WeaponEnhancementStyle(spec) == "wizard" then
        return preset
    end
    if not physicalRetPreset then
        physicalRetPreset = {extra = preset.extra}
        for _, field in ipairs({"core", "dungeon", "raidGroups", "dungeonGroups"}) do
            local list = {}
            for _, value in ipairs(preset[field]) do
                if value ~= 20750 then list[#list+1] = value end
            end
            if field == "raidGroups" or field == "dungeonGroups" then list[#list+1] = "weapon_melee" end
            physicalRetPreset[field] = list
        end
    end
    return physicalRetPreset
end

local stones = { [12404]="sharp", [12643]="blunt", [18262]="any", [23122]="any" }
local function WeaponKindFor(def)
    return stones[def.id] or (def.cat == "stone" and def.tag)
        or ((def.cat == "oil" or (def.tags and def.tags.weapon_oil)) and "oil")
end

function G.RaidWeaponSlots(def, main, off)
    local kind = WeaponKindFor(def)
    if not kind then return end
    return main ~= nil and (kind == "oil" or kind == "any" or main == kind or main == "unknown"),
        off ~= nil and kind ~= "oil" and (kind == "any" or off == kind or off == "unknown")
end

-- Two coatings can coexist only if they can be assigned to different hands.
function G.WeaponPairFits(a, b, main, off)
    local am, ao = G.RaidWeaponSlots(a, main, off)
    local bm, bo = G.RaidWeaponSlots(b, main, off)
    return (am and bo) or (bm and ao)
end

function G.RaidClassAllowed(def, class)
    return (not def.class or def.class == class) and (not def.classes or def.classes[class])
end

function G.RaidTargetQty(def, qty)
    return math.max(1, math.min(def and def.maxQty or 200, math.floor(tonumber(qty) or (def and def.defaultQty) or 5)))
end

-- Earlier items have priority for mutually exclusive slots. Elixirs instead
-- contribute the maximum of each stat. Drop a bottle only if every effect is covered.
function G.ResolveRaidItems(order, main, off)
    local keep, effects, claimed = {}, {}, {}
    local firstWeapon, numWeapons = nil, 0
    for _, id in ipairs(order) do
        local def = G.RAID_CONSUMABLES[id]
        if def and not keep[id] then
            local mh, oh = G.RaidWeaponSlots(def, main, off)
            local ok = true
            if mh ~= nil then
                ok = (numWeapons == 0 and (mh or oh)) or
                    (numWeapons == 1 and G.WeaponPairFits(def, firstWeapon, main, off))
            end
            for tag in pairs(def.tags or {}) do if claimed[tag] then ok = false end end
            if ok then
                keep[id] = true
                for tag in pairs(def.tags or {}) do claimed[tag] = true end
                if mh ~= nil then
                    if numWeapons == 0 then firstWeapon = def end
                    numWeapons = numWeapons + 1
                end
                if def.effects then effects[#effects+1] = def end
            end
        end
    end
    for i = #effects, 1, -1 do
        local def = effects[i]
        local useful = false
        for stat, value in pairs(def.effects) do
            local best = 0
            for _, other in ipairs(effects) do
                if other ~= def and keep[other.id] then best = math.max(best, other.effects[stat] or 0) end
            end
            if value > best then useful = true; break end
        end
        if not useful then keep[def.id] = nil end
    end
    return keep
end

-- Old shopping lists allowed multiple firewaters, zone buffs and main-hand coatings.
-- Keep existing choices only. Delay weapon reconciliation until equipment is available.
function G.MigrateRaidSelections(db)
    local order, weapons = {}, {}
    local main, off = G.RaidWeaponHands()
    local picks = (db.raidPlanPicks or {})[(db.prepSpecKey or "") .. "/" .. (db.raidScene or "raid")] or {}
    local function priority(id)
        local key = picks.firewater
        if (key == "winterfall" and id == 12820) or (key == "purified" and id == 246948)
            or picks[tostring(id)] == tostring(id) then return 0 end
        if id == 12460 then return 2 end
        return 1
    end
    for id, on in pairs(db.prepRaidChecked) do
        local def = G.RAID_CONSUMABLES[id]
        if on and def then
            if WeaponKindFor(def) then weapons[#weapons+1] = id end
            if def.effects or (def.tags and (def.tags.blasted or def.tags.firewater)) then
                order[#order+1] = id
            end
        end
    end
    if main and #weapons > 1 then
        for _, id in ipairs(weapons) do order[#order+1] = id end
    end
    table.sort(order, function(a,b)
        local x, y = priority(a), priority(b)
        if x ~= y then return x < y end
        return a < b
    end)
    local keep = G.ResolveRaidItems(order, main, off)
    for _, id in ipairs(order) do if not keep[id] then db.prepRaidChecked[id] = nil end end
    for _, id in ipairs({8410,8411,8412,8423,8424}) do
        if db.prepRaidQty[id] then db.prepRaidQty[id] = 1 end
        for _, quantities in pairs(db.raidPlanQty or {}) do
            if type(quantities) == "table" and quantities[id] then quantities[id] = 1 end
        end
    end
    if #weapons < 2 or main then db.raidStackRulesVersion = 1 end
end

local function RaidItemConflicts(selection, itemID, spec)
    local def = G.RAID_CONSUMABLES[itemID]
    if not def then return {}, false end
    local order = {}
    -- Only reconcile the family being edited. Looking at a potion must not
    -- discard a weapon choice saved for another loadout.
    for other, on in pairs(selection) do
        local old = G.RAID_CONSUMABLES[other]
        if on and other ~= itemID and old then
            local related = (def.effects and old.effects) or (WeaponKindFor(def) and WeaponKindFor(old))
            for tag in pairs(def.tags or {}) do
                if old.tags and old.tags[tag] then related = true end
            end
            if related then order[#order+1] = other end
        end
    end
    table.sort(order)
    table.insert(order, 1, itemID)
    local keep = G.ResolveRaidItems(order, G.RaidPlanWeaponHands(spec))
    local conflicts = {}
    if keep[itemID] then
        for i = 2, #order do if not keep[order[i]] then conflicts[#conflicts+1] = order[i] end end
    end
    return conflicts, keep[itemID] == true
end

function G.GetConflictingCheckedRaidItems(itemID, spec)
    return RaidItemConflicts(G.EnsurePrepDB().prepRaidChecked, itemID, spec)
end

function G.RaidStrategyKey(packKey)
    return AllSetDB.raidPlanStrategy == "price" and (packKey .. "/price") or packKey
end

function G.GetRaidPackGroupChoice(packKey, groupKey)
    if not (packKey and groupKey and AllSetGlobalDB and AllSetGlobalDB.raidPackChoices) then return nil end
    local m = AllSetGlobalDB.raidPackChoices[G.RaidStrategyKey(packKey)]
    return m and m[groupKey] or nil
end

-- A fully stocked option costs zero. A missing quote or an unowned
-- self-provided ingredient cannot be treated as a free purchase.
function G.RaidSupplyCost(entry, owned, price, packKey)
    local need = math.max(0, G.RaidPlanQty(entry,packKey) - owned)
    if need == 0 then return 0 end
    if entry.def.bop or not price or price <= 0 then return nil end
    return need * price
end

function G.ResolveRaidChoiceGroup(groupKey, overrideKey, spec, packKey)
    local group = G.RAID_CHOICE_GROUPS and G.RAID_CHOICE_GROUPS[groupKey]
    if not group or not group.options or #group.options == 0 then return nil end

    local byPrice = AllSetDB.raidPlanStrategy == "price" and not group.matchWeapon
    local evaluated = {}
    local manualOpt = nil
    for idx, opt in ipairs(group.options) do
        local total, allPriced, anyPriced = 0, true, false
        for _, iid in ipairs(opt.items or {}) do
            local cost
            if byPrice then
                cost = G.RaidSupplyCost({id = iid, def = G.RAID_CONSUMABLES[iid]},
                    G.GetPrepEffectiveOwned(iid), G.GetSupplyMarketPrice(iid), packKey)
            end
            if cost then
                total = total + cost
                anyPriced = true
            else
                allPriced = false
            end
        end
        local ev = {
            index = idx,
            key = opt.key,
            label = opt.label,
            items = opt.items or {},
            budgetOnly = opt.budgetOnly and true or false,
            totalPrice = total,
            allPriced = allPriced and (#(opt.items or {}) > 0),
            anyPriced = anyPriced,
        }
        evaluated[idx] = ev
        if overrideKey and opt.key == overrideKey then
            manualOpt = ev
        end
    end

    if group.matchWeapon then
        local hasBladed, hasBlunt = G.DetectPlayerMeleeWeaponKinds(spec)
        local elemental = G.WeaponEnhancementStyle(spec) == "elemental"
        local winnerItems, winnerSet, winnerLabels = {}, {}, {}
        local optByItem = {}
        local isManual = (manualOpt ~= nil)
        for _, ev in ipairs(evaluated) do
            ev.fitsWeapon = (ev.key == "sharp" and hasBladed) or (ev.key == "blunt" and hasBlunt)
                or (ev.key == "elemental" and (hasBladed or hasBlunt))
            local match = ev.fitsWeapon and ((ev.key == "elemental") == elemental)
            if isManual then match = (ev == manualOpt) end
            ev.isWinner = match
            for _, iid in ipairs(ev.items) do
                optByItem[iid] = ev
                if match and not winnerSet[iid] then
                    winnerSet[iid] = true
                    winnerItems[#winnerItems + 1] = iid
                end
            end
            if match then winnerLabels[#winnerLabels + 1] = ev.label end
        end
        return {
            key = groupKey,
            name = group.name,
            summary = group.summary,
            matchWeapon = true,
            isManual = isManual,
            manualKey = isManual and overrideKey or nil,
            options = evaluated,
            winnerLabel = table.concat(winnerLabels, " + "),
            winnerItems = winnerItems,
            winnerSet = winnerSet,
            optByItem = optByItem,
            hasPrice = false,
            saveCopper = 0,
            extraCopper = 0,
        }
    end

    -- Price-optimized resolution: compare priced primary options first, then allow budgetOnly if strictly cheaper
    local bestPrimary, secondPrimary = nil, nil
    for _, ev in ipairs(evaluated) do
        if not ev.budgetOnly and ev.allPriced then
            if not bestPrimary or ev.totalPrice < bestPrimary.totalPrice then
                secondPrimary = bestPrimary
                bestPrimary = ev
            elseif not secondPrimary or ev.totalPrice < secondPrimary.totalPrice then
                secondPrimary = ev
            end
        end
    end

    local cheapest = bestPrimary
    local runnerUp = secondPrimary
    for _, ev in ipairs(evaluated) do
        if ev.budgetOnly and ev.allPriced then
            if not cheapest or ev.totalPrice < cheapest.totalPrice then
                runnerUp = bestPrimary or runnerUp
                cheapest = ev
            end
        end
    end

    local hasPrice = (cheapest ~= nil and cheapest.allPriced)
    if not cheapest then
        cheapest = evaluated[1]
    end
    cheapest.isCheapest = hasPrice

    local isManual = (manualOpt ~= nil)
    local winner = isManual and manualOpt or cheapest
    winner.isWinner = true

    local saveCopper = 0
    local extraCopper = 0
    if not isManual and hasPrice and runnerUp and runnerUp.allPriced and runnerUp.totalPrice > winner.totalPrice then
        saveCopper = runnerUp.totalPrice - winner.totalPrice
    elseif isManual and hasPrice and winner.allPriced and winner.totalPrice > cheapest.totalPrice then
        extraCopper = winner.totalPrice - cheapest.totalPrice
    end

    local winnerSet = {}
    local winnerItems = {}
    for _, iid in ipairs(winner.items or {}) do
        winnerSet[iid] = true
        winnerItems[#winnerItems + 1] = iid
    end

    -- Map each item in non-budgetOnly options (plus active winner) to its comparison option
    local optByItem = {}
    for _, ev in ipairs(evaluated) do
        ev.deltaCopper = (hasPrice and ev.allPriced) and (ev.totalPrice - cheapest.totalPrice) or 0
        if (not ev.budgetOnly) or ev.isWinner then
            for _, iid in ipairs(ev.items or {}) do
                if not optByItem[iid] or ev.isWinner then
                    optByItem[iid] = ev
                end
            end
        end
    end

    return {
        key = groupKey,
        name = group.name,
        summary = group.summary,
        matchWeapon = false,
        isManual = isManual,
        manualKey = isManual and overrideKey or nil,
        options = evaluated,
        winner = winner,
        cheapest = cheapest,
        winnerLabel = winner.label,
        winnerItems = winnerItems,
        winnerSet = winnerSet,
        optByItem = optByItem,
        hasPrice = hasPrice,
        saveCopper = saveCopper,
        extraCopper = extraCopper,
    }
end

local function buildRaidCatalog(spec,activePackKey,customPack)
    local db = G.EnsurePrepDB()
    local specClass = spec and spec.class or nil
    local preset = G.RaidSupplyPreset(spec)
    local includeP2 = db.prepIncludeP2 and true or false
    local showOptional = db.prepShowOptional and true or false
    local isEng = G.IsPlayerEngineer()

    local coreSet, altSet, dungSet, extraSet = {}, {}, {}, {}
    local itemGroupMap = {} -- itemID -> { res = resolvedGroup, opt = opt, isWinner = bool }
    local choiceResults = {}

    if preset then
        for _, id in ipairs(preset.core or {}) do coreSet[id] = true end
        for _, id in ipairs(preset.dungeon or {}) do dungSet[id] = true end
        for _, id in ipairs(preset.extra or {}) do extraSet[id] = true end

        for _, gKey in ipairs(preset.raidGroups or {}) do
            local res = G.ResolveRaidChoiceGroup(gKey, G.GetRaidPackGroupChoice(activePackKey, gKey), spec, activePackKey)
            if res then
                choiceResults[gKey] = res
                for iid, opt in pairs(res.optByItem) do
                    local isWin = res.winnerSet[iid] == true
                    if isWin then
                        coreSet[iid] = true
                    else
                        altSet[iid] = true
                    end
                    if not itemGroupMap[iid] or isWin then
                        itemGroupMap[iid] = { res = res, opt = opt, isWinner = isWin }
                    end
                end
            end
        end

        for _, gKey in ipairs(preset.dungeonGroups or {}) do
            local res = choiceResults[gKey] or G.ResolveRaidChoiceGroup(gKey, G.GetRaidPackGroupChoice(activePackKey, gKey), spec, activePackKey)
            if res then
                choiceResults[gKey] = res
                for _, iid in ipairs(res.winnerItems or {}) do
                    dungSet[iid] = true
                end
            end
        end
    end

    local catIdxByKey = {}
    for _, c in ipairs(G.RAID_SUPPLY_CATS) do catIdxByKey[c.key] = c.index end

    local lists = {}
    for i = 1, #G.RAID_SUPPLY_CATS do lists[i] = {} end
    local all = {}
    local byID = {}
    local checkedCnt, needCnt, estCost = 0, 0, 0
    local hiddenOptional, hiddenP2 = 0, 0

    for id, def in pairs(G.RAID_CONSUMABLES or {}) do
        local isChecked = (db.prepRaidChecked[id] == true)
        local isP2 = (def.phase or 1) > 1
        local wrongClass = specClass and not G.RaidClassAllowed(def, specClass)

        if isP2 and not includeP2 and not isChecked then
            if coreSet[id] or altSet[id] or dungSet[id] or extraSet[id] then
                hiddenP2 = hiddenP2 + 1
            end
        elseif wrongClass and not isChecked then
            -- Hide other classes' exclusive scrolls/poisons/ammo/potions
        else
            local tier = coreSet[id] and 1 or (altSet[id] and 2 or (dungSet[id] and 2 or (extraSet[id] and 3 or 4)))
            local cIdx = catIdxByKey[def.cat] or 6
            local meta = G.GetPrepItemMeta(id)
            local price, ahQty
            if not def.bop then price, ahQty = G.GetSupplyMarketPrice(id) end
            local effOwned, bagCnt, bankCnt = G.GetPrepEffectiveOwned(id)
            local savedQty = db.prepRaidQty[id]
            if customPack and customPack.isCustom and (not isChecked or savedQty == nil) then
                savedQty = G.RaidPlanQty({id = id, def = def})
            end
            local targetQty = G.RaidTargetQty(def, savedQty)
            local needQty = math.max(0, targetQty - effOwned)

            local grpInfo = itemGroupMap[id]
            local fitLabel
            local choiceTag = nil
            local choiceKind = nil -- "win" | "alt" | "weapon"

            if grpInfo then
                local res = grpInfo.res
                if res.matchWeapon then
                    fitLabel = grpInfo.isWinner and (res.isManual and "★ 自选武器石" or "★ 匹配武器") or "备选武器石"
                    choiceKind = grpInfo.isWinner and "win" or "alt"
                elseif grpInfo.isWinner then
                    fitLabel = "★ 团本核心"
                    choiceKind = "win"
                    if res.isManual then
                        choiceTag = "自选方案"
                    elseif res.hasPrice and (res.saveCopper or 0) > 0 then
                        choiceTag = "比价优选 · 省" .. (G.UI and G.UI.Money and G.UI.Money(res.saveCopper) or "")
                    elseif res.hasPrice then
                        choiceTag = "比价优选"
                    else
                        choiceTag = "互斥优选"
                    end
                else
                    fitLabel = "同效备选"
                    choiceKind = "alt"
                    local d = grpInfo.opt and grpInfo.opt.deltaCopper or 0
                    if res.hasPrice and d > 0 then
                        choiceTag = "互斥贵" .. (G.UI and G.UI.Money and G.UI.Money(d) or "")
                    elseif res.isManual and grpInfo.opt and grpInfo.opt.isCheapest then
                        choiceTag = "当前更省"
                    else
                        choiceTag = "与优选互斥"
                    end
                end
            elseif tier == 1 then
                fitLabel = "★ 团本核心"
            elseif tier == 2 then
                fitLabel = "五人本推荐"
            elseif tier == 3 then
                if def.eng then
                    fitLabel = isEng and "工程专享" or "需工程学"
                elseif def.noEng then
                    fitLabel = "免工程可用"
                else
                    fitLabel = "按需选配"
                end
            else
                if def.eng then
                    fitLabel = isEng and "工程专享" or "需工程学"
                elseif def.noEng then
                    fitLabel = "免工程可用"
                else
                    fitLabel = "其他可选"
                end
            end

            -- Profession priority boost for utility explosives
            local engRank = 0
            if def.eng then
                engRank = isEng and -1 or 2
            elseif def.noEng then
                engRank = isEng and 1 or -1
            end

            local entry = {
                isRaidSupply = true,
                id = id,
                catIndex = cIdx,
                catKey = def.cat,
                def = def,
                tier = tier,
                engRank = engRank,
                isP2 = isP2,
                fitLabel = fitLabel,
                choiceGroup = grpInfo and grpInfo.res or nil,
                choiceOpt = grpInfo and grpInfo.opt or nil,
                choiceWinner = grpInfo and grpInfo.isWinner or false,
                choiceTag = choiceTag,
                choiceKind = choiceKind,
                item = {
                    id = id,
                    key = "raid:" .. tostring(id),
                    name = meta.name,
                    baseName = meta.baseName or meta.name,
                    link = meta.link,
                    icon = meta.icon,
                    quality = meta.quality,
                    reqLevel = meta.reqLevel,
                    price = price or 0,
                    qty = ahQty or 0,
                },
                desc = (meta.desc ~= "" and meta.desc) or def.desc or "",
                price = price or 0,
                hasPrice = (price ~= nil and price > 0),
                livePrice = G.shoppingQuotes[id] ~= nil,
                bagCount = bagCnt,
                bankCount = bankCnt,
                effOwned = effOwned,
                targetQty = targetQty,
                needQty = needQty,
                subtotal = (price or 0) * needQty,
                checked = isChecked,
            }

            lists[cIdx][#lists[cIdx] + 1] = entry
            byID[id] = entry
            if tier <= 2 or isChecked then
                all[#all + 1] = entry
            elseif tier == 3 then
                if showOptional then
                    all[#all + 1] = entry
                else
                    hiddenOptional = hiddenOptional + 1
                end
            end

            if isChecked then
                checkedCnt = checkedCnt + 1
                if needQty > 0 and not def.bop then
                    needCnt = needCnt + 1
                    estCost = estCost + entry.subtotal
                end
            end
        end
    end

    -- Stable deterministic sort: NEVER reorder rows when toggling checkboxes!
    local function SortEntries(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.catIndex ~= b.catIndex then return a.catIndex < b.catIndex end
        if a.choiceWinner ~= b.choiceWinner then return a.choiceWinner end
        if (a.engRank or 0) ~= (b.engRank or 0) then return (a.engRank or 0) < (b.engRank or 0) end
        return (a.id or 0) < (b.id or 0)
    end

    for i = 1, #lists do table.sort(lists[i], SortEntries) end
    table.sort(all, SortEntries)

    local stats = {
        checked = checkedCnt,
        needItems = needCnt,
        estCost = estCost,
        hiddenOptional = hiddenOptional,
        hiddenP2 = hiddenP2,
        isEngineer = isEng,
    }
    return {spec=spec,meta=customPack,lists=lists,all=all,byID=byID,choices=choiceResults,stats=stats}
end

function G.RefreshRaidSupplies()
    local key = G.GetActiveRaidPackKey()
    local catalog = buildRaidCatalog(G.GetActivePrepSpec(),key,G.GetRaidPackMeta(key))
    G.prepRaidLists,G.prepRaidAll,G.prepRaidByID=catalog.lists,catalog.all,catalog.byID
    G.prepRaidChoiceResults,G.prepRaidStats=catalog.choices,catalog.stats
    G.RefreshActiveRaidPackState()
end

-------------------------------------------------------------------------------
-- Role Combo Packs & Customizable Raid Packs (2-Way Synced with Category Checks)
-------------------------------------------------------------------------------
function G.GetDefaultRaidPackKey()
    return G.GetActivePrepSpecKey() .. "/" .. (G.EnsurePrepDB().raidScene or "raid")
end

function G.GetCustomRaidPacks()
    G.EnsurePrepDB()
    return AllSetGlobalDB.customRaidPacks or {}
end

local function FindCustomRaidPack(packKey)
    if not packKey then return nil, nil end
    local list = AllSetGlobalDB and AllSetGlobalDB.customRaidPacks or {}
    for i, cp in ipairs(list) do
        if cp and cp.key == packKey then return cp, i end
    end
    return nil, nil
end

-- Keep custom-pack edits in the current character's working list until they
-- are saved. Switching back to a built-in plan restores its original cart.
local function LeaveCustomRaidPack(db)
    local work = db.raidPackWorking
    if not work then return end
    db.prepRaidChecked, db.prepRaidQty = work.baseChecked, work.baseQty
    db.raidPackWorking = nil
end

local function BeginCustomRaidPack(db, packKey)
    local work = db.raidPackWorking
    if work and work.key == packKey then return work, false end
    if not work then
        work = {baseChecked = db.prepRaidChecked, baseQty = db.prepRaidQty}
        db.raidPackWorking = work
    end
    work.key, work.qty = packKey, {}
    db.prepRaidChecked, db.prepRaidQty = {}, {}
    return work, true
end

function G.GetCustomRaidQuantity(itemID, packKey)
    local db = AllSetDB
    packKey = packKey or db.activeRaidPackKey
    if not packKey then return end
    local work = db.raidPackWorking
    if work and work.key == packKey and work.qty[itemID] ~= nil then return work.qty[itemID] end
    local pack = FindCustomRaidPack(packKey)
    if pack and pack.items and pack.items[itemID] and type(pack.qty) == "table" then return pack.qty[itemID] end
end

function G.SetCustomRaidWorkingQty(itemID, qty)
    local db = G.EnsurePrepDB()
    local key = G.GetActiveRaidPackKey()
    if not FindCustomRaidPack(key) then return false end
    local work = db.raidPackWorking
    if not work then
        -- An old character may log in with a custom pack already selected.
        -- Keep its existing selections but isolate later custom edits.
        local checked, quantities = db.prepRaidChecked, db.prepRaidQty
        work = BeginCustomRaidPack(db, key)
        for id, value in pairs(checked) do db.prepRaidChecked[id] = value end
        for id, value in pairs(quantities) do db.prepRaidQty[id] = value end
    end
    work.qty[itemID] = qty
    return true
end

function G.GetActiveRaidPackKey()
    local db = G.EnsurePrepDB()
    local specKey = G.GetActivePrepSpecKey()
    local k = db.activeRaidPackKey
    if not db.activeRaidPackSpec and k and not FindCustomRaidPack(k) then
        -- Carry explicit edits from the last active legacy role to this spec only.
        local target = G.GetDefaultRaidPackKey()
        for _, saved in ipairs({AllSetGlobalDB.raidPackMods, AllSetGlobalDB.raidPackChoices}) do
            if k ~= target and saved[k] and not saved[target] then
                saved[target] = CopyTable(saved[k])
            end
        end
    end
    if db.activeRaidPackSpec ~= specKey then
        -- Older character saves did not record which spec selected a role pack.
        -- Keep an explicitly saved custom pack on upgrade; roles follow the spec.
        if db.activeRaidPackSpec or not FindCustomRaidPack(k) then k = nil end
        db.activeRaidPackSpec = specKey
    end
    if k and FindCustomRaidPack(k) then
        return k
    end
    LeaveCustomRaidPack(db)
    local defKey = G.GetDefaultRaidPackKey()
    db.activeRaidPackKey = defKey
    return defKey
end

function G.GetRaidPackMeta(packKey)
    packKey = packKey or G.GetActiveRaidPackKey()
    if packKey == G.GetDefaultRaidPackKey() then
        local spec = G.GetActivePrepSpec()
        local mods = AllSetGlobalDB and AllSetGlobalDB.raidPackMods and AllSetGlobalDB.raidPackMods[packKey]
        local key = G.RaidStrategyKey(packKey)
        local ch = AllSetGlobalDB and AllSetGlobalDB.raidPackChoices and AllSetGlobalDB.raidPackChoices[key]
        local picks = AllSetDB.raidPlanPicks and AllSetDB.raidPlanPicks[key]
        local isMod = ((mods and ((mods.added and next(mods.added) ~= nil) or (mods.removed and next(mods.removed) ~= nil)))
            or (ch and next(ch) ~= nil) or (picks and next(picks) ~= nil)) and true or false
        return {
            key = packKey,
            name = spec.name,
            short = spec.name,
            group = "spec",
            isCustom = false,
            isModified = isMod,
        }
    end
    local cp = FindCustomRaidPack(packKey)
    if cp then
        return {
            key = cp.key,
            name = cp.name or "自定义套餐",
            short = cp.name or "自定义",
            group = "custom",
            desc = "玩家自定义组合套餐（与补给分类勾选实时双向联动）",
            isCustom = true,
            isModified = false,
            customObj = cp,
        }
    end
    return nil
end

-- The summary and management controls describe the same rows as the supply tab.
function G.ResolveRaidPack(packKey, ignoreMods, live)
    packKey = packKey or G.GetActiveRaidPackKey()
    local meta = live and live.meta or G.GetRaidPackMeta(packKey)
    if not meta then return end
    local plan = G.BuildRaidPlan(packKey, ignoreMods, live)
    local entries, itemSet = {}, {}
    local checked, need, cost, groupCnt, savedCopper = 0, 0, 0, 0, 0
    local groups = {}
    for _, row in ipairs(plan.overview) do
        if row.group and not groups[row.group.key] then
            groups[row.group.key] = true
            groupCnt = groupCnt + 1
            if row.recommended then savedCopper = savedCopper + (row.group.saveCopper or 0) end
        end
        for _, e in ipairs(row.members) do
            entries[#entries+1] = e
            itemSet[e.id] = true
            if e.checked then
                checked = checked + 1
                if e.needQty > 0 and not e.def.bop then
                    need = need + 1
                    cost = cost + e.subtotal
                end
            end
        end
    end
    return {key=packKey, meta=meta, entries=entries, itemSet=itemSet,
        totalCount=#entries, checkedCount=checked, needItems=need, estCost=cost,
        isCustom=meta.isCustom, isModified=meta.isModified, groupCnt=groupCnt, savedCopper=savedCopper}
end

-- Never change the selected shopping spec, cart or working custom pack in
-- order to resolve a different spec for the player's live reminders.
local reminderPack, reminderSource
function G.PlayerBuffPack(specKey)
    local preview=G.prepActivePack
    if not preview or not preview.meta then return preview end
    local key=specKey.."/"..(AllSetDB.raidScene or "raid")
    if preview.key==key or (preview.isCustom and AllSetDB.activeRaidPackSpec==specKey) then return preview end
    if reminderSource==preview and reminderPack and reminderPack.key==key then return reminderPack end
    local spec=G.PREP_SPEC_BY_KEY[specKey]
    if not spec then return end
    local meta={key=key,name=spec.name,short=spec.name,group="spec",isCustom=false}
    local catalog=buildRaidCatalog(spec,key,meta)
    reminderPack=G.ResolveRaidPack(key,false,catalog)
    reminderSource=preview
    return reminderPack
end

function G.RefreshActiveRaidPackState()
    local pack = G.ResolveRaidPack()
    for id, e in pairs(G.prepRaidByID or {}) do
        e.inActivePack = pack and pack.itemSet[id] or false
    end
    G.prepActivePack = pack
    if G.Buffs and G.Buffs.PackChanged then G.Buffs.PackChanged() end
    return pack
end

function G.ApplyActiveRaidPack()
    local db = G.EnsurePrepDB()
    local pack = G.ResolveRaidPack(G.GetActiveRaidPackKey())
    if not pack then return 0, 0, 0, nil end

    db.prepRaidChecked = {}
    local count = 0
    for _, e in ipairs(pack.entries) do
        db.prepRaidChecked[e.id] = true
        db.prepRaidQty[e.id] = G.RaidPlanQty(e)
        count = count + 1
    end
    G.RefreshRaidSupplies()
    return count, pack.savedCopper or 0, pack.groupCnt or 0, pack.meta
end

function G.SelectRaidPack(packKey, applyChecks)
    local db = G.EnsurePrepDB()
    local meta = G.GetRaidPackMeta(packKey)
    if not meta then return 0, 0, 0, nil end
    local changed
    if meta.isCustom then
        local _
        _, changed = BeginCustomRaidPack(db, packKey)
    else
        LeaveCustomRaidPack(db)
    end
    db.activeRaidPackKey = packKey
    db.activeRaidPackSpec = G.GetActivePrepSpecKey()
    if meta.isCustom and changed then
        -- Resolve against current eligibility, not the previous pack's rows.
        G.RefreshRaidSupplies()
        return G.ApplyActiveRaidPack()
    elseif applyChecks == true then
        return G.ApplyActiveRaidPack()
    end
    G.RefreshRaidSupplies()
    local pack = G.prepActivePack
    return (pack and pack.checkedCount or 0), (pack and pack.savedCopper or 0), (pack and pack.groupCnt or 0), (pack and pack.meta or nil)
end

function G.AddItemToActiveRaidPack(itemID, alsoCheck)
    local db = G.EnsurePrepDB()
    local packKey = G.GetActiveRaidPackKey()
    local meta = G.GetRaidPackMeta(packKey)
    if not meta or not (G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID]) then return nil, nil end

    local added
    if meta.isCustom and meta.customObj then
        meta.customObj.items = meta.customObj.items or {}
        added = meta.customObj.items
    else
        AllSetGlobalDB.raidPackMods[packKey] = AllSetGlobalDB.raidPackMods[packKey] or { added = {}, removed = {} }
        local mod = AllSetGlobalDB.raidPackMods[packKey]
        mod.added = mod.added or {}
        mod.removed = mod.removed or {}
        mod.removed[itemID] = nil
        added = mod.added
    end
    local conflicts, accepted = RaidItemConflicts(added, itemID, G.GetActivePrepSpec())
    if not accepted then return nil, {} end
    local packQty = meta.isCustom and type(meta.customObj.qty) == "table" and meta.customObj.qty
    for _, id in ipairs(conflicts) do
        added[id] = nil
        if packQty then packQty[id] = nil end
    end
    added[itemID] = true
    if packQty and packQty[itemID] == nil then
        local def = G.RAID_CONSUMABLES[itemID]
        packQty[itemID] = G.RaidPlanQty({id = itemID, def = def})
    end

    local removedConflicts = nil
    if alsoCheck == true then
        removedConflicts = G.SetRaidItemChecked(itemID, true)
    else
        G.RefreshRaidSupplies()
    end
    return meta.name, removedConflicts
end

function G.RemoveItemFromActiveRaidPack(itemID, alsoUncheck)
    local db = G.EnsurePrepDB()
    local packKey = G.GetActiveRaidPackKey()
    local meta = G.GetRaidPackMeta(packKey)
    if not meta then return nil end

    if meta.isCustom and meta.customObj then
        if meta.customObj.items then
            meta.customObj.items[itemID] = nil
        end
        if type(meta.customObj.qty) == "table" then meta.customObj.qty[itemID] = nil end
    else
        AllSetGlobalDB.raidPackMods[packKey] = AllSetGlobalDB.raidPackMods[packKey] or { added = {}, removed = {} }
        local mod = AllSetGlobalDB.raidPackMods[packKey]
        mod.added = mod.added or {}
        mod.removed = mod.removed or {}
        mod.added[itemID] = nil
        mod.removed[itemID] = true
    end

    if alsoUncheck then
        db.prepRaidChecked[itemID] = nil
    end
    G.RefreshRaidSupplies()
    return meta.name
end

local function SnapshotRaidPackQty(db, items)
    local quantities = {}
    for id in pairs(items) do
        local def = G.RAID_CONSUMABLES[id]
        if def then
            local qty = db.prepRaidChecked[id] and db.prepRaidQty[id]
            quantities[id] = G.RaidTargetQty(def, qty or G.RaidPlanQty({id = id, def = def}))
        end
    end
    return quantities
end

function G.SyncCheckedToActiveRaidPack()
    local db = G.EnsurePrepDB()
    local packKey = G.GetActiveRaidPackKey()
    local meta = G.GetRaidPackMeta(packKey)
    if not meta then return 0, nil end

    local checkedMap = {}
    local cnt = 0
    for id, on in pairs(db.prepRaidChecked or {}) do
        if on and G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id] then
            checkedMap[id] = true
            cnt = cnt + 1
        end
    end
    if cnt == 0 then return 0, meta.name end

    if meta.isCustom and meta.customObj then
        meta.customObj.items = checkedMap
        meta.customObj.qty = SnapshotRaidPackQty(db, checkedMap)
    else
        -- Compute exact delta against built-in default resolution
        local basePack = G.ResolveRaidPack(packKey, true)
        local baseSet = (basePack and basePack.itemSet) or {}
        local newAdded, newRemoved = {}, {}
        for id in pairs(checkedMap) do
            if not baseSet[id] then newAdded[id] = true end
        end
        for id in pairs(baseSet) do
            if not checkedMap[id] then newRemoved[id] = true end
        end
        if next(newAdded) ~= nil or next(newRemoved) ~= nil then
            AllSetGlobalDB.raidPackMods[packKey] = { added = newAdded, removed = newRemoved }
        else
            AllSetGlobalDB.raidPackMods[packKey] = nil
        end
    end
    G.RefreshRaidSupplies()
    return cnt, meta.name
end

function G.CreateCustomRaidPack(name, fromCurrentChecked)
    local db = G.EnsurePrepDB()
    name = strtrim(name or "")
    if name == "" then return nil, "请输入套餐名称" end

    local items = {}
    local cnt = 0
    if fromCurrentChecked ~= false then
        for id, on in pairs(db.prepRaidChecked or {}) do
            if on and G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id] then
                items[id] = true
                cnt = cnt + 1
            end
        end
    end
    if cnt == 0 and G.prepActivePack then
        for id in pairs(G.prepActivePack.itemSet or {}) do
            items[id] = true
            cnt = cnt + 1
        end
    end

    local list = AllSetGlobalDB.customRaidPacks
    local stamp, suffix = time(), #list + 1
    local key = ("custom_%d_%d"):format(stamp, suffix)
    while FindCustomRaidPack(key) do
        suffix = suffix + 1
        key = ("custom_%d_%d"):format(stamp, suffix)
    end
    list[#list + 1] = { key = key, name = name, items = items, qty = SnapshotRaidPackQty(db, items) }
    G.SelectRaidPack(key, true)
    return key, cnt
end

function G.SetRaidPackGroupChoice(packKey, groupKey, optKey)
    packKey = packKey or G.GetActiveRaidPackKey()
    local group = G.RAID_CHOICE_GROUPS and G.RAID_CHOICE_GROUPS[groupKey]
    if not group then return nil end

    -- Clear any conflicting manual add/remove flags on items inside this choice group so switching is clean
    local mod = AllSetGlobalDB.raidPackMods and AllSetGlobalDB.raidPackMods[packKey]
    for _, opt in ipairs(group.options or {}) do
        for _, iid in ipairs(opt.items or {}) do
            if mod then
                if mod.added then mod.added[iid] = nil end
                if mod.removed then mod.removed[iid] = nil end
            end
        end
    end

    local choiceKey = G.RaidStrategyKey(packKey)
    AllSetGlobalDB.raidPackChoices[choiceKey] = AllSetGlobalDB.raidPackChoices[choiceKey] or {}
    if optKey == nil or optKey == "auto" then
        AllSetGlobalDB.raidPackChoices[choiceKey][groupKey] = nil
        if next(AllSetGlobalDB.raidPackChoices[choiceKey]) == nil then
            AllSetGlobalDB.raidPackChoices[choiceKey] = nil
        end
    else
        AllSetGlobalDB.raidPackChoices[choiceKey][groupKey] = optKey
    end

    -- Group management and candidate rows edit the same recommendation.
    local db = G.EnsurePrepDB()
    local picks = db.raidPlanPicks and db.raidPlanPicks[choiceKey]
    if picks and G.prepRaidByID then
        for _, row in ipairs(G.BuildRaidPlan(packKey).candidates) do
            if row.group and row.group.key == groupKey then picks[row.slot] = nil end
        end
    end
    local newRes = G.ResolveRaidChoiceGroup(groupKey, G.GetRaidPackGroupChoice(packKey, groupKey), G.GetActivePrepSpec())
    G.RefreshRaidSupplies()
    return newRes
end

function G.ResetOrDeleteActiveRaidPack()
    local db = G.EnsurePrepDB()
    local packKey = G.GetActiveRaidPackKey()
    local meta = G.GetRaidPackMeta(packKey)
    if not meta then return false, nil end

    if meta.isCustom then
        local _, idx = FindCustomRaidPack(packKey)
        if idx then
            table.remove(AllSetGlobalDB.customRaidPacks, idx)
        end
        AllSetGlobalDB.raidPackChoices[packKey], AllSetGlobalDB.raidPackChoices[packKey .. "/price"] = nil, nil
        G.SelectRaidPack(G.GetDefaultRaidPackKey(), false)
        return true, "已删除自定义套餐「" .. meta.name .. "」，切回默认角色套餐"
    else
        if db.raidPlanPicks then
            db.raidPlanPicks[packKey], db.raidPlanPicks[packKey .. "/price"] = nil, nil
        end
        AllSetGlobalDB.raidPackMods[packKey] = nil
        AllSetGlobalDB.raidPackChoices[packKey], AllSetGlobalDB.raidPackChoices[packKey .. "/price"] = nil, nil
        G.RefreshRaidSupplies()
        return true, "已恢复【" .. meta.name .. "】默认套餐配置（恢复当前筛选的默认选择）"
    end
end

function G.SetRaidItemChecked(itemID, checked)
    local db = G.EnsurePrepDB()
    local removedNames = {}
    if checked then
        local conflicts, accepted = G.GetConflictingCheckedRaidItems(itemID)
        if not accepted then return removedNames end
        for _, cid in ipairs(conflicts) do
            db.prepRaidChecked[cid] = nil
            local m = G.GetPrepItemMeta(cid)
            removedNames[#removedNames + 1] = (m and m.name) or ("#" .. tostring(cid))
        end
        db.prepRaidChecked[itemID] = true
        if FindCustomRaidPack(G.GetActiveRaidPackKey()) then
            local def = G.RAID_CONSUMABLES[itemID]
            db.prepRaidQty[itemID] = G.RaidPlanQty({id = itemID, def = def})
        end
    else
        db.prepRaidChecked[itemID] = nil
    end
    G.RefreshRaidSupplies()
    return removedNames
end

function G.SetRaidItemQty(itemID, qty)
    local db = G.EnsurePrepDB()
    local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID]
    qty = G.RaidTargetQty(def, qty)
    G.SetCustomRaidWorkingQty(itemID, qty)
    db.prepRaidQty[itemID] = qty
    G.RefreshRaidSupplies()
end

function G.StepRaidItemQty(itemID, delta)
    local db = G.EnsurePrepDB()
    local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID]
    local cur = tonumber(db.prepRaidQty[itemID]) or (def and def.defaultQty) or 5
    local step = (cur >= 20 and math.abs(delta) == 1) and (delta * 5) or delta
    G.SetRaidItemQty(itemID, cur + step)
end

function G.ApplyRaidPreset(presetMode)
    local db = G.EnsurePrepDB()
    local spec = G.GetActivePrepSpec()
    local preset = G.RaidSupplyPreset(spec)
    if not preset then return 0, 0, 0 end

    local includeP2 = db.prepIncludeP2 and true or false
    db.prepRaidChecked = {}

    local picked = {}
    local pickedOrder = {}
    local function AddItem(id)
        local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id]
        if not def then return end
        if (def.phase or 1) > 1 and not includeP2 then return end
        if not picked[id] then
            picked[id] = true
            pickedOrder[#pickedOrder + 1] = id
        end
    end

    local fixedList = (presetMode == "dungeon") and preset.dungeon or preset.core
    for _, id in ipairs(fixedList or {}) do
        AddItem(id)
    end

    local activePackKey = G.GetActiveRaidPackKey()
    local groupList = (presetMode == "dungeon") and preset.dungeonGroups or preset.raidGroups
    local savedCopper, groupCnt = 0, 0
    for _, gKey in ipairs(groupList or {}) do
        local res = G.ResolveRaidChoiceGroup(gKey, G.GetRaidPackGroupChoice(activePackKey, gKey), spec)
        if res then
            groupCnt = groupCnt + 1
            if (res.saveCopper or 0) > 0 then
                savedCopper = savedCopper + res.saveCopper
            end
            for _, iid in ipairs(res.winnerItems or {}) do
                AddItem(iid)
            end
        end
    end

    local count = 0
    db.prepRaidChecked = G.ResolveRaidItems(pickedOrder, G.RaidPlanWeaponHands(spec))
    for id in pairs(db.prepRaidChecked) do
        local def = G.RAID_CONSUMABLES[id]
        local qty = def.defaultQty or 5
        if presetMode == "dungeon" then qty = math.floor(qty * 0.5 + 0.5) end
        db.prepRaidQty[id] = G.RaidTargetQty(def, qty)
        count = count + 1
    end

    G.RefreshRaidSupplies()
    return count, savedCopper, groupCnt
end

function G.ClearRaidChecks()
    local db = G.EnsurePrepDB()
    db.prepRaidChecked = {}
    G.RefreshRaidSupplies()
end

function G.RefreshPrepData()
    local db = G.EnsurePrepDB()
    -- Existing selections still belong to the shared shopping list, even
    -- when the corresponding page has been switched off or uninstalled.
    if G.IsModuleEnabled("enchant") or next(db.prepEnchantChecked) then
        G.RefreshEnchantAudit()
    else
        G.prepEnchantSlots, G.prepEnchantByKey = {}, {}
        G.prepEnchantStats = { missing = 0, alt = 0, ok = 0, checked = 0 }
    end
    if G.IsModuleEnabled("supply") or (G.Buffs and G.Buffs.running) or next(db.prepRaidChecked) then
        G.RefreshRaidSupplies()
    else
        G.prepRaidAll, G.prepRaidLists, G.prepRaidByID, G.prepRaidChoiceResults = {}, {}, {}, {}
        G.prepRaidStats = { checked = 0, needItems = 0, estCost = 0, hiddenOptional = 0, hiddenP2 = 0 }
    end
end

-------------------------------------------------------------------------------
-- Unified Reagent Aggregator & Consolidated Shopping List
-- Merges:
--   1. Checked Enchants -> expanded into raw reagents (summed!) or direct items
--   2. Checked Raid Consumables -> exact target quantities
--   3. Existing Gear / Leveling Cart items (AllSetDB.cart)
-------------------------------------------------------------------------------
local vendorSupplies={[21177]=true,[5140]=true,[17020]=true,[17031]=true,[17032]=true,[17029]=true,
    [17026]=true,[17038]=true,[17021]=true,[17030]=true,[17033]=true,[17028]=true,
    [17034]=true,[17035]=true,[17036]=true,[17037]=true,[5565]=true,[16583]=true}
function G.SupplyRoute(id,item)
    local def=G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id] or G.supplyByID and G.supplyByID[id]
    if (def and def.bop) or (item and (item.bop or item.bindType==1 or item.bindType==4)) then return "self" end
    if vendorSupplies[id] or (item and item.vendor) then return "vendor" end
    return "auction"
end

function G.IsSupplyCartEntry(meta)
    if meta.tradeEnchant then return true end
    if meta.kind then return meta.kind=="supply" end
    return (meta.slot and meta.slot>20) or (meta.id and G.supplyByID and G.supplyByID[meta.id]~=nil)
end

function G.BuildUnifiedShoppingList()
    local db = G.EnsurePrepDB()
    local byID = {}         -- itemID -> aggregated row (materials & consumables)
    local gearRows = {}     -- non-commodity BoE equipment upgrades from cart
    local gearByItem, gearCount = {}, 0
    local enchantSummary = {}

    local function AddItemNeed(itemID, qty, kind, sourceLabel, bop)
        if not itemID or (qty or 0) <= 0 then return end
        local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID]
        bop = bop or (def and def.bop)
        local row = byID[itemID]
        if not row then
            local meta = G.GetPrepItemMeta(itemID)
            local price = (not bop and G.GetSupplyMarketPrice and G.GetSupplyMarketPrice(itemID)) or 0
            local effOwned, bagCnt, bankCnt = G.GetPrepEffectiveOwned(itemID)
            row = {
                id = itemID,
                name = meta.name,
                baseName = meta.baseName or meta.name,
                link = meta.link,
                icon = meta.icon,
                quality = meta.quality,
                bindType = meta.bindType,
                unitPrice = price or 0,
                livePrice = G.shoppingQuotes[itemID] ~= nil,
                hasPrice = (price ~= nil and price > 0),
                totalQty = 0,
                effOwned = effOwned,
                bagCount = bagCnt,
                bankCount = bankCnt,
                needQty = 0,
                subtotal = 0,
                kind = kind,         -- "reagent" | "ench_item" | "raid" | "supply"
                bop = bop and true or false,
                sources = {},
                sourceMap = {},
            }
            byID[itemID] = row
        end
        row.totalQty = row.totalQty + qty
        if def and def.maxQty then row.totalQty = math.min(row.totalQty, def.maxQty) end
        -- Town reminders use the checked portion of this exact cart row.
        -- Do not count a matching enchant reagent as a second supply target.
        if kind == "raid" or kind == "supply" then
            local route=G.SupplyRoute(itemID,row)
            if route=="self" then row.bop=true end
            row.vendor=route=="vendor" or nil
            row.supplyQty = (row.supplyQty or 0) + qty
            if kind == "raid" then row.raidSupply = true else row.levelSupply = true end
        end
        if bop then row.bop = true end
        if sourceLabel and not row.sourceMap[sourceLabel] then
            row.sourceMap[sourceLabel] = qty
            row.sources[#row.sources + 1] = { label = sourceLabel, qty = qty }
        elseif sourceLabel then
            row.sourceMap[sourceLabel] = row.sourceMap[sourceLabel] + qty
            for _, s in ipairs(row.sources) do
                if s.label == sourceLabel then s.qty = s.qty + qty break end
            end
        end
    end

    -- 1. Checked Enchants -> Expand into raw reagents / direct items
    for _, slotRow in ipairs(G.prepEnchantSlots or {}) do
        local choice = slotRow.cartCandidate
        if choice then
            local e = choice.ench
            local qty = G.GetEnchantNeedQty(slotRow, e)
            local dispName = choice.name
            enchantSummary[#enchantSummary + 1] = {
                slotKey = slotRow.key,
                slotName = slotRow.slotName,
                enchantName = dispName,
                kind = e.kind,
                hint = e.hint,
            }
            if e.kind == "item" and e.itemID then
                AddItemNeed(e.itemID, qty, "ench_item", slotRow.slotName .. "：" .. dispName, false)
            elseif type(e.reagents) == "table" and #e.reagents > 0 then
                for _, rg in ipairs(e.reagents) do
                    AddItemNeed(rg.id, qty * (rg.count or 1), "reagent", slotRow.slotName .. "：" .. dispName, rg.bop)
                end
            end
        end
    end

    -- 2. Checked Raid Consumables
    for id, isChecked in pairs(db.prepRaidChecked or {}) do
        if isChecked then
            local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id]
            local qty = G.RaidTargetQty(def, db.prepRaidQty[id])
            AddItemNeed(id, qty, "raid", "团本补给", def and def.bop or false)
        end
    end

    -- 3. Existing Gear / Wardrobe / Leveling Cart (strictly user-selected)
    for name, meta in pairs(db.cart or {}) do
        local isSupply = G.IsSupplyCartEntry(meta)
        local isWardrobe = (meta.kind == "wardrobe")
        if isSupply and meta.id then
            local enchant = meta.tradeEnchant
            AddItemNeed(meta.id, tonumber(meta.qty) or 1, enchant and "reagent" or "supply",
                enchant and ("交易附魔 · " .. enchant) or "升级强化", false)
        else
            local srcLabel = isWardrobe and "幻化同模型" or ((G.shortSlots and G.shortSlots[meta.slot]) or "装备")
            gearCount = gearCount + 1
            local identity = (isWardrobe and "wardrobe:" or "gear:") .. (meta.itemKey or meta.name or name)
            local existing = gearByItem[identity]
            local qty = isWardrobe and 1 or math.max(1, math.floor(tonumber(meta.qty) or 1))
            local subtotal, hasPrice = G.GearShoppingCost(meta, qty, tonumber(meta.price), tonumber(meta.second))
            if existing then
                existing.totalQty = existing.totalQty + qty
                existing.needQty = existing.totalQty
                existing.subtotal = existing.subtotal + subtotal
                existing.unitPrice = math.floor(existing.subtotal / existing.totalQty)
                existing.sources[#existing.sources + 1] = { label = srcLabel, qty = qty }
            else
                local row = {
                    cartKey = name,
                    id = meta.id,
                    name = meta.name or name,
                    baseName = meta.baseName or meta.name or name,
                    link = meta.link,
                    icon = meta.icon,
                    quality = meta.quality or 1,
                    slot = meta.slot or 1,
                    unitPrice = math.floor(subtotal / qty),
                    hasPrice = hasPrice,
                    livePrice = G.GetGearShoppingQuote(meta.id, meta.name) ~= nil,
                    totalQty = qty,
                    effOwned = 0,
                    needQty = qty,
                    subtotal = subtotal,
                    kind = isWardrobe and "wardrobe" or "gear",
                    bop = false,
                    sources = { { label = srcLabel, qty = qty } },
                }
                gearByItem[identity] = row
                gearRows[#gearRows + 1] = row
            end
        end
    end

    -- Old townOrders stay in SavedVariables for compatibility only. A reminder
    -- is a view of the checked rows above and cannot create a second order.
    local vendorRows, supplyCount = {}, 0

    -- Finalize net quantities & totals
    local rows = {}
    local buyableRows = {}
    local bopRows = {}
    local satisfiedRows = {}
    local totalCost = 0

    for _, r in ipairs(gearRows) do
        rows[#rows + 1] = r
        buyableRows[#buyableRows + 1] = r
        totalCost = totalCost + (r.subtotal or 0)
    end

    local kindOrder = { gear = 1, ench_item = 2, reagent = 3, raid = 4, supply = 5 }
    local aggList = {}
    for _, r in pairs(byID) do
        if r.supplyQty then supplyCount=supplyCount+1 end
        r.needQty = math.max(0, r.totalQty - r.effOwned)
        r.subtotal = (r.bop or r.vendor) and 0 or (r.unitPrice * r.needQty)
        aggList[#aggList + 1] = r
    end

    table.sort(aggList, function(a, b)
        if a.bop ~= b.bop then return not a.bop end
        local aSat, bSat = (a.needQty <= 0), (b.needQty <= 0)
        if aSat ~= bSat then return not aSat end
        local ka, kb = kindOrder[a.kind] or 9, kindOrder[b.kind] or 9
        if ka ~= kb then return ka < kb end
        return (a.name or "") < (b.name or "")
    end)

    for _, r in ipairs(aggList) do
        rows[#rows + 1] = r
        if r.bop then
            bopRows[#bopRows + 1] = r
        elseif r.vendor and r.needQty>0 then
            vendorRows[#vendorRows+1]=r
        elseif r.needQty > 0 then
            buyableRows[#buyableRows + 1] = r
            totalCost = totalCost + (r.subtotal or 0)
        else
            satisfiedRows[#satisfiedRows + 1] = r
        end
    end

    return {
        rows = rows,
        buyable = buyableRows,
        bop = bopRows,
        vendors = vendorRows,
        supplyCount = supplyCount,
        satisfied = satisfiedRows,
        enchants = enchantSummary,
        totalCost = totalCost,
        enchantCount = #enchantSummary,
        raidCount = (G.prepRaidStats and G.prepRaidStats.checked) or 0,
        gearCount = gearCount,
    }
end

-------------------------------------------------------------------------------
-- Enchanter Trade / Guild Chat Helper Text
-------------------------------------------------------------------------------
function G.BuildEnchanterMacroText()
    local names = {}
    for _, row in ipairs(G.prepEnchantSlots or {}) do
        local choice = row.cartCandidate
        if choice and choice.ench.kind == "enchant" then
            local qty = G.GetEnchantNeedQty(row, choice.ench)
            if qty > 0 then
                names[#names + 1] = "【" .. choice.name .. "】" .. (qty > 1 and ("×" .. qty) or "")
            end
        end
    end
    if #names == 0 then
        return nil
    end
    return ("求附魔大师代工：%s，材料已自备齐全，带价M！"):format(table.concat(names, ""))
end

-------------------------------------------------------------------------------
-- Auctionator Persistent Shopping List + Instant MultiSearch (Exact Quantity!)
-------------------------------------------------------------------------------
G.AUCTIONATOR_LIST_NAME = "[All Set] 补货清单"

-- Auction features are opt-out for existing characters, not a load dependency.
function G.GetAuctionFeatureBlock()
    if type(Auctionator) ~= "table" then
        return "请先安装并启用 Auctionator；附魔检查和补给清单可单独使用。"
    end
    if AllSetDB and AllSetDB.auctionSearchEnabled == false then
        return "拍卖行功能已关闭，可在「设置」重新开启。"
    end
end

function G.SavePrepAuctionatorList(plan)
    local blocked = G.GetAuctionFeatureBlock()
    if blocked then return false, blocked end
    plan = plan or G.BuildUnifiedShoppingList()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api or not api.CreateShoppingList or not api.ConvertToSearchString then
        return false, "当前 Auctionator 版本不支持创建购物清单"
    end

    local searchStrings = {}
    local seen = {}
    for _, r in ipairs(plan.buyable or {}) do
        local locName = (r.kind ~= "gear" and r.id and C_Item.GetItemNameByID and C_Item.GetItemNameByID(r.id)) or nil
        local str = (locName and locName ~= "" and locName) or (r.baseName and r.baseName ~= "" and r.baseName) or r.name
        if str and str ~= "" then
            str = str:gsub('[;"^]', "")
            local exact = (r.kind ~= "gear") or (str == r.name)
            local key = (exact and "=" or "~") .. str .. "#" .. tostring(r.needQty or 1)
            if not seen[key] then
                seen[key] = true
                local term = { searchString = str, isExact = exact }
                if (r.needQty or 0) > 0 and (r.kind ~= "gear" or r.needQty > 1) then
                    term.quantity = r.needQty
                end
                local ok, ss = pcall(api.ConvertToSearchString, "AllSet", term)
                if ok and type(ss) == "string" and ss ~= "" then
                    searchStrings[#searchStrings + 1] = ss
                end
            end
        end
    end

    if #searchStrings == 0 then
        if plan.vendors and #plan.vendors > 0 and #(plan.buyable or {}) == 0 then
            return false, ("还有 %d 项需向商人购买，暂无拍卖行采购需求。"):format(#plan.vendors)
        end
        return false, "没有需要从拍卖行购买的物品（已有库存已满足或均为拾绑材料）"
    end

    local ok, err = pcall(api.CreateShoppingList, "AllSet", G.AUCTIONATOR_LIST_NAME, searchStrings)
    if not ok then
        return false, "创建清单失败：" .. tostring(err)
    end
    return true, #searchStrings
end
