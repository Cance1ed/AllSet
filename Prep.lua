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

    local name, link, quality, ilvl, minLevel, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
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
    if ench.kind == "item" and ench.itemID then
        local m = G.GetPrepItemMeta(ench.itemID)
        if m and m.ready and m.name and (not zhCN or HasHanName(m.name)) then return m.name end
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
function G.GetEnchantCost(ench)
    if not ench then return 0, false, false end
    if ench.kind == "item" and ench.itemID then
        local p = G.GetSupplyMarketPrice and G.GetSupplyMarketPrice(ench.itemID)
        return p or 0, (p ~= nil and p > 0), false
    end
    if type(ench.reagents) == "table" and #ench.reagents > 0 then
        local total, pricedAny, hasBop = 0, false, false
        for _, rg in ipairs(ench.reagents) do
            if rg.bop then
                hasBop = true
            else
                local p = G.GetSupplyMarketPrice and G.GetSupplyMarketPrice(rg.id)
                if p and p > 0 then
                    total = total + p * (rg.count or 1)
                    pricedAny = true
                end
            end
        end
        return total, pricedAny, hasBop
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
            return ench.wkind == "shield"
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

function G.RefreshEnchantAudit()
    local db = G.EnsurePrepDB()
    local specKey = G.GetActivePrepSpecKey()
    local guide = G.SPEC_ENCHANTS and G.SPEC_ENCHANTS[specKey]
    local includeP2 = db.prepIncludeP2 and true or false

    local mhEq = InspectEquippedSlotMeta(16)
    local out = {}
    local byKey = {}
    local missing, alt, okCnt, checked = 0, 0, 0, 0

    for _, sDef in ipairs(G.ENCHANT_SLOTS) do
        local eq = (sDef.invSlot == 16) and mhEq or InspectEquippedSlotMeta(sDef.invSlot)
        local slotGuide = guide and guide.slots and guide.slots[sDef.key] or {}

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

        -- Gather fitting recommended enchants from spec guide
        local candidates = {}
        local seenSpell = {}
        local recEffects = {}

        for rank, sid in ipairs(slotGuide) do
            local ench = G.ENCHANT_DB and G.ENCHANT_DB[sid]
            if ench then
                recEffects[ench.effect] = true
                if (includeP2 or (ench.phase or 1) <= 1) and DoesEnchantFitSlotAndItem(ench, sDef.key, eq, mhEq) then
                    seenSpell[sid] = true
                    local cost, hasPrice, hasBop = G.GetEnchantCost(ench)
                    candidates[#candidates + 1] = {
                        ench = ench,
                        spell = sid,
                        name = G.GetEnchantDisplayName(ench),
                        icon = G.GetEnchantIcon(ench),
                        stats = ench.stats or "",
                        cost = cost,
                        hasPrice = hasPrice,
                        hasBop = hasBop,
                        isGuide = true,
                        rank = rank,
                    }
                end
            end
        end

        -- For 2H caster/melee weapons: sort matching 2H-specific enchants ahead if guide listed 1H first
        if sDef.key == "mainhand" and eq and eq.equipLoc == "INVTYPE_2HWEAPON" and #candidates > 1 then
            -- Keep guide priority order as authored (e.g. Retribution puts Crusader before Spellblasting!)
        end

        -- If slot is enchantable but spec guide had no fitting entries (e.g. caster wearing a Shield on Shaman/Pala),
        -- offer general fitting P1 enchants from ENCHANT_DB as fallback alternatives
        if enchantable and #candidates == 0 then
            for sid, ench in pairs(G.ENCHANT_DB or {}) do
                if not seenSpell[sid] and (includeP2 or (ench.phase or 1) <= 1)
                    and DoesEnchantFitSlotAndItem(ench, sDef.key, eq, mhEq)
                then
                    seenSpell[sid] = true
                    local cost, hasPrice, hasBop = G.GetEnchantCost(ench)
                    candidates[#candidates + 1] = {
                        ench = ench,
                        spell = sid,
                        name = G.GetEnchantDisplayName(ench),
                        icon = G.GetEnchantIcon(ench),
                        stats = ench.stats or "",
                        cost = cost,
                        hasPrice = hasPrice,
                        hasBop = hasBop,
                        isGuide = false,
                        rank = 99,
                    }
                end
            end
            table.sort(candidates, function(a, b) return a.name < b.name end)
        end

        if #candidates == 0 and enchantable then
            enchantable = false
            naReason = "该部位当前无推荐附魔"
        end

        -- Resolve selected enchant for this slot
        local pickedSpell = db.prepEnchantPicks[sDef.key]
        local selectedCand = nil
        if pickedSpell then
            for _, c in ipairs(candidates) do
                if c.spell == pickedSpell then selectedCand = c break end
            end
        end
        if not selectedCand then
            selectedCand = candidates[1]
        end

        -- Determine enchant audit status
        local status = "na"
        local curEnchName = nil
        if enchantable and eq then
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

                if recEffects[eq.enchantID] then
                    status = "ok"
                    okCnt = okCnt + 1
                else
                    status = "alt"
                    alt = alt + 1
                end
            end
        end

        local isChecked = (enchantable and selectedCand ~= nil and db.prepEnchantChecked[sDef.key] == true) or false
        if not enchantable and db.prepEnchantChecked[sDef.key] then
            db.prepEnchantChecked[sDef.key] = nil
            isChecked = false
        end
        if isChecked then checked = checked + 1 end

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
            checked = isChecked,
        }
        out[#out + 1] = row
        byKey[sDef.key] = row
    end

    G.prepEnchantSlots = out
    G.prepEnchantByKey = byKey
    G.prepEnchantStats = { missing = missing, alt = alt, ok = okCnt, checked = checked }
end

function G.SetEnchantChecked(slotKey, checked)
    local db = G.EnsurePrepDB()
    local row = G.prepEnchantByKey and G.prepEnchantByKey[slotKey]
    if not row or not row.enchantable or not row.selected then return end
    db.prepEnchantChecked[slotKey] = checked and true or nil
    G.RefreshEnchantAudit()
end

function G.SetEnchantPick(slotKey, spellID, autoCheck)
    local db = G.EnsurePrepDB()
    db.prepEnchantPicks[slotKey] = spellID
    if autoCheck then
        db.prepEnchantChecked[slotKey] = true
    end
    G.RefreshEnchantAudit()
end

function G.CheckAllMissingEnchants(includeAlt)
    local db = G.EnsurePrepDB()
    local added = 0
    for _, row in ipairs(G.prepEnchantSlots or {}) do
        if row.enchantable and row.selected then
            if row.status == "missing" or (includeAlt and row.status == "alt") then
                -- Skip slots whose enchant has zero buyable items/mats (e.g. reputation-only Argent Dawn shoulders)
                local e = row.selected.ench
                local buyable = (e.kind == "item" and e.itemID ~= nil)
                    or (type(e.reagents) == "table" and #e.reagents > 0)
                if buyable then
                    db.prepEnchantChecked[row.key] = true
                    added = added + 1
                end
            end
        end
    end
    G.RefreshEnchantAudit()
    return added
end

function G.ClearAllEnchantChecks()
    local db = G.EnsurePrepDB()
    db.prepEnchantChecked = {}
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

function G.DetectPlayerMeleeWeaponKinds()
    local hasBladed, hasBlunt = false, false
    for _, slot in ipairs({ 16, 17 }) do
        local iid = GetInventoryItemID and GetInventoryItemID("player", slot)
        if iid and C_Item and C_Item.GetItemInfoInstant then
            local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(iid)
            if classID == 2 and subClassID then
                if BLADED_WEAPONS[subClassID] then hasBladed = true end
                if BLUNT_WEAPONS[subClassID] then hasBlunt = true end
            end
        end
    end
    if not hasBladed and not hasBlunt then
        hasBladed = true
    end
    return hasBladed, hasBlunt
end

local function SharesMutexTag(defA, defB)
    if not (defA and defB and defA.tags and defB.tags) then return false end
    for tag in pairs(defA.tags) do
        if defB.tags[tag] then return true end
    end
    return false
end

function G.GetConflictingCheckedRaidItems(itemID)
    local db = G.EnsurePrepDB()
    local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID]
    local conflicts = {}
    if not (def and def.tags) then return conflicts end
    for otherID, isOn in pairs(db.prepRaidChecked or {}) do
        if isOn and otherID ~= itemID then
            local oDef = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[otherID]
            if SharesMutexTag(def, oDef) then
                conflicts[#conflicts + 1] = otherID
            end
        end
    end
    table.sort(conflicts)
    return conflicts
end

function G.GetRaidPackGroupChoice(packKey, groupKey)
    if not (packKey and groupKey and AllSetGlobalDB and AllSetGlobalDB.raidPackChoices) then return nil end
    local m = AllSetGlobalDB.raidPackChoices[packKey]
    return m and m[groupKey] or nil
end

function G.ResolveRaidChoiceGroup(groupKey, overrideKey)
    local group = G.RAID_CHOICE_GROUPS and G.RAID_CHOICE_GROUPS[groupKey]
    if not group or not group.options or #group.options == 0 then return nil end

    local evaluated = {}
    local manualOpt = nil
    for idx, opt in ipairs(group.options) do
        local total, allPriced, anyPriced = 0, true, false
        for _, iid in ipairs(opt.items or {}) do
            local p = G.GetSupplyMarketPrice and G.GetSupplyMarketPrice(iid)
            if p and p > 0 then
                total = total + p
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
        local hasBladed, hasBlunt = G.DetectPlayerMeleeWeaponKinds()
        local winnerItems, winnerSet, winnerLabels = {}, {}, {}
        local optByItem = {}
        local isManual = (manualOpt ~= nil)
        for _, ev in ipairs(evaluated) do
            local match
            if isManual then
                match = (ev == manualOpt)
            else
                match = (ev.key == "sharp" and hasBladed) or (ev.key == "blunt" and hasBlunt)
            end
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

function G.RefreshRaidSupplies()
    local db = G.EnsurePrepDB()
    local specKey = G.GetActivePrepSpecKey()
    local spec = G.GetActivePrepSpec()
    local specClass = spec and spec.class or nil
    local preset = G.SPEC_CONSUMABLES and G.SPEC_CONSUMABLES[specKey]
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

        local activePackKey = G.GetActiveRaidPackKey()
        for _, gKey in ipairs(preset.raidGroups or {}) do
            local res = G.ResolveRaidChoiceGroup(gKey, G.GetRaidPackGroupChoice(activePackKey, gKey))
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
            local res = choiceResults[gKey] or G.ResolveRaidChoiceGroup(gKey, G.GetRaidPackGroupChoice(activePackKey, gKey))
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
        local wrongClass = (def.class ~= nil and specClass ~= nil and def.class ~= specClass)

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
            local price, ahQty = G.GetSupplyMarketPrice(id)
            local effOwned, bagCnt, bankCnt = G.GetPrepEffectiveOwned(id)
            local targetQty = tonumber(db.prepRaidQty[id]) or def.defaultQty or 5
            local needQty = math.max(0, targetQty - effOwned)

            local grpInfo = itemGroupMap[id]
            local fitLabel
            local choiceTag = nil
            local choiceKind = nil -- "win" | "alt" | "weapon"

            if grpInfo then
                local res = grpInfo.res
                if res.matchWeapon then
                    fitLabel = grpInfo.isWinner and (res.isManual and "★ 自选武器石" or "★ 匹配武器") or "另一武器类型"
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
                if needQty > 0 then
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

    G.prepRaidLists = lists
    G.prepRaidAll = all
    G.prepRaidByID = byID
    G.prepRaidChoiceResults = choiceResults
    G.prepRaidStats = {
        checked = checkedCnt,
        needItems = needCnt,
        estCost = estCost,
        hiddenOptional = hiddenOptional,
        hiddenP2 = hiddenP2,
        isEngineer = isEng,
    }
    G.RefreshActiveRaidPackState()
end

-------------------------------------------------------------------------------
-- Role Combo Packs & Customizable Raid Packs (2-Way Synced with Category Checks)
-------------------------------------------------------------------------------
function G.GetDefaultRaidPackKey()
    local specKey = G.GetActivePrepSpecKey()
    return (G.SPEC_DEFAULT_PACK and G.SPEC_DEFAULT_PACK[specKey]) or "str_melee"
end

function G.GetCustomRaidPacks()
    G.EnsurePrepDB()
    return AllSetGlobalDB.customRaidPacks or {}
end

local function FindCustomRaidPack(packKey)
    if not packKey then return nil, nil end
    local list = G.GetCustomRaidPacks()
    for i, cp in ipairs(list) do
        if cp and cp.key == packKey then return cp, i end
    end
    return nil, nil
end

function G.GetActiveRaidPackKey()
    local db = G.EnsurePrepDB()
    local k = db.activeRaidPackKey
    if k and ((G.RAID_ROLE_PACK_BY_KEY and G.RAID_ROLE_PACK_BY_KEY[k]) or FindCustomRaidPack(k)) then
        return k
    end
    local defKey = G.GetDefaultRaidPackKey()
    db.activeRaidPackKey = defKey
    return defKey
end

function G.GetRaidPackMeta(packKey)
    packKey = packKey or G.GetActiveRaidPackKey()
    local builtin = G.RAID_ROLE_PACK_BY_KEY and G.RAID_ROLE_PACK_BY_KEY[packKey]
    if builtin then
        local mods = AllSetGlobalDB and AllSetGlobalDB.raidPackMods and AllSetGlobalDB.raidPackMods[packKey]
        local ch = AllSetGlobalDB and AllSetGlobalDB.raidPackChoices and AllSetGlobalDB.raidPackChoices[packKey]
        local isMod = ((mods and ((mods.added and next(mods.added) ~= nil) or (mods.removed and next(mods.removed) ~= nil)))
            or (ch and next(ch) ~= nil)) and true or false
        return {
            key = builtin.key,
            name = builtin.name,
            short = builtin.short or builtin.name,
            group = builtin.group or "melee",
            desc = builtin.desc or "",
            isCustom = false,
            isModified = isMod,
            def = builtin,
        }
    end
    local cp = FindCustomRaidPack(packKey)
    if cp then
        return {
            key = cp.key,
            name = cp.name or "自定义套餐",
            short = cp.name or "自定义",
            group = "custom",
            desc = "玩家自定义组合套餐（与下方 7 大分类勾选实时双向联动）",
            isCustom = true,
            isModified = false,
            customObj = cp,
        }
    end
    return nil
end

local function BuildFallbackPackEntry(id, def, catIdxByKey, isEng, grpRes, grpOpt)
    local db = G.EnsurePrepDB()
    local meta = G.GetPrepItemMeta(id)
    local price, ahQty = G.GetSupplyMarketPrice(id)
    local effOwned, bagCnt, bankCnt = G.GetPrepEffectiveOwned(id)
    local targetQty = tonumber(db.prepRaidQty[id]) or def.defaultQty or 5
    local needQty = math.max(0, targetQty - effOwned)
    local isChecked = (db.prepRaidChecked[id] == true)
    local cIdx = catIdxByKey[def.cat] or 7

    local choiceTag, choiceKind = nil, nil
    local fitLabel = "★ 套餐核心"
    if grpRes then
        if grpRes.matchWeapon then
            fitLabel = grpRes.isManual and "★ 自选武器石" or "★ 匹配武器"
            choiceKind = "win"
        else
            choiceKind = "win"
            if grpRes.isManual then
                choiceTag = "自选方案"
            elseif grpRes.hasPrice and (grpRes.saveCopper or 0) > 0 then
                choiceTag = "比价优选 · 省" .. (G.UI and G.UI.Money and G.UI.Money(grpRes.saveCopper) or "")
            elseif grpRes.hasPrice then
                choiceTag = "比价优选"
            else
                choiceTag = "互斥优选"
            end
        end
    elseif def.eng then
        fitLabel = isEng and "工程专享" or "需工程学"
    elseif def.noEng then
        fitLabel = "免工程可用"
    end

    return {
        isRaidSupply = true,
        id = id,
        catIndex = cIdx,
        catKey = def.cat,
        def = def,
        tier = 1,
        engRank = 0,
        isP2 = (def.phase or 1) > 1,
        fitLabel = fitLabel,
        choiceGroup = grpRes,
        choiceOpt = grpOpt,
        choiceWinner = grpRes ~= nil,
        choiceTag = choiceTag,
        choiceKind = choiceKind,
        inActivePack = true,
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
end

function G.ResolveRaidPack(packKey)
    local db = G.EnsurePrepDB()
    packKey = packKey or G.GetActiveRaidPackKey()
    local meta = G.GetRaidPackMeta(packKey)
    if not meta then return nil end

    local includeP2 = db.prepIncludeP2 and true or false
    local isEng = G.IsPlayerEngineer()
    local _, playerClass = UnitClass("player")
    local catIdxByKey = {}
    for _, c in ipairs(G.RAID_SUPPLY_CATS or {}) do catIdxByKey[c.key] = c.index end

    local itemOrder = {}
    local itemSet = {}
    local itemGrpRes = {}
    local itemGrpOpt = {}
    local savedCopper, groupCnt = 0, 0

    local function PushItem(id, grpRes, grpOpt, allowP2)
        local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id]
        if not def then return end
        if not allowP2 and (def.phase or 1) > 1 and not includeP2 and not db.prepRaidChecked[id] then
            return
        end
        if not itemSet[id] then
            itemSet[id] = true
            itemOrder[#itemOrder + 1] = id
        end
        if grpRes and not itemGrpRes[id] then
            itemGrpRes[id] = grpRes
            itemGrpOpt[id] = grpOpt
        end
    end

    if meta.isCustom and meta.customObj then
        local ids = {}
        for id, on in pairs(meta.customObj.items or {}) do
            if on and G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id] then
                ids[#ids + 1] = id
            end
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            PushItem(id, nil, nil, true)
        end
    elseif meta.def then
        local pk = meta.def
        local mod = AllSetGlobalDB and AllSetGlobalDB.raidPackMods and AllSetGlobalDB.raidPackMods[packKey]
        local added = (mod and mod.added) or {}
        local removed = (mod and mod.removed) or {}

        local function ConflictsWithAdded(id)
            local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id]
            if not (def and def.tags) then return false end
            for aid, on in pairs(added) do
                if on and aid ~= id then
                    local aDef = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[aid]
                    if SharesMutexTag(def, aDef) then return true end
                end
            end
            return false
        end

        for _, id in ipairs(pk.items or {}) do
            if not removed[id] and not ConflictsWithAdded(id) then
                PushItem(id, nil, nil, false)
            end
        end
        if pk.classItems and playerClass and pk.classItems[playerClass] then
            for _, id in ipairs(pk.classItems[playerClass]) do
                if not removed[id] and not ConflictsWithAdded(id) then
                    PushItem(id, nil, nil, false)
                end
            end
        end
        for _, gKey in ipairs(pk.groups or {}) do
            local res = G.ResolveRaidChoiceGroup(gKey, G.GetRaidPackGroupChoice(packKey, gKey))
            if res then
                groupCnt = groupCnt + 1
                if (res.saveCopper or 0) > 0 then savedCopper = savedCopper + res.saveCopper end
                for _, iid in ipairs(res.winnerItems or {}) do
                    if not removed[iid] and not ConflictsWithAdded(iid) then
                        PushItem(iid, res, res.optByItem and res.optByItem[iid], false)
                    end
                end
            end
        end
        local addedIDs = {}
        for id, on in pairs(added) do
            if on then addedIDs[#addedIDs + 1] = id end
        end
        table.sort(addedIDs)
        for _, id in ipairs(addedIDs) do
            PushItem(id, nil, nil, true)
        end
    end

    local entries = {}
    local checkedCnt, needCnt, estCost = 0, 0, 0
    for _, id in ipairs(itemOrder) do
        local def = G.RAID_CONSUMABLES[id]
        local existing = G.prepRaidByID and G.prepRaidByID[id]
        local entry
        if existing then
            existing.inActivePack = true
            -- Sync active pack's choice-group comparison metadata onto the entry
            if itemGrpRes[id] then
                local res = itemGrpRes[id]
                existing.choiceGroup = res
                existing.choiceOpt = itemGrpOpt[id]
                existing.choiceWinner = true
                existing.choiceKind = "win"
                if res.matchWeapon then
                    existing.fitLabel = res.isManual and "★ 自选武器石" or "★ 匹配武器"
                    existing.choiceTag = nil
                else
                    existing.fitLabel = "★ 团本核心"
                    if res.isManual then
                        existing.choiceTag = "自选方案"
                    elseif res.hasPrice and (res.saveCopper or 0) > 0 then
                        existing.choiceTag = "比价优选 · 省" .. (G.UI and G.UI.Money and G.UI.Money(res.saveCopper) or "")
                    elseif res.hasPrice then
                        existing.choiceTag = "比价优选"
                    else
                        existing.choiceTag = "互斥优选"
                    end
                end
            end
            entry = existing
        else
            entry = BuildFallbackPackEntry(id, def, catIdxByKey, isEng, itemGrpRes[id], itemGrpOpt[id])
        end
        entries[#entries + 1] = entry
        if entry.checked then
            checkedCnt = checkedCnt + 1
            if (entry.needQty or 0) > 0 and not (def and def.bop) then
                needCnt = needCnt + 1
                estCost = estCost + (entry.subtotal or 0)
            end
        end
    end

    -- Stable fixed sort in Combo Pack: toggling checkboxes NEVER moves rows!
    table.sort(entries, function(a, b)
        if a.catIndex ~= b.catIndex then return a.catIndex < b.catIndex end
        local ag = (a.choiceGroup and a.choiceGroup.key) or ""
        local bg = (b.choiceGroup and b.choiceGroup.key) or ""
        if ag ~= bg then return ag < bg end
        return (a.id or 0) < (b.id or 0)
    end)

    return {
        key = packKey,
        meta = meta,
        entries = entries,
        itemSet = itemSet,
        totalCount = #entries,
        checkedCount = checkedCnt,
        needItems = needCnt,
        estCost = estCost,
        savedCopper = savedCopper,
        groupCnt = groupCnt,
        isCustom = meta.isCustom,
        isModified = meta.isModified,
    }
end

function G.RefreshActiveRaidPackState()
    if G.prepRaidByID then
        for _, e in pairs(G.prepRaidByID) do
            e.inActivePack = false
        end
    end
    local pack = G.ResolveRaidPack(G.GetActiveRaidPackKey())
    G.prepActivePack = pack
    return pack
end

function G.ApplyActiveRaidPack()
    local db = G.EnsurePrepDB()
    local pack = G.ResolveRaidPack(G.GetActiveRaidPackKey())
    if not pack then return 0, 0, 0, nil end

    db.prepRaidChecked = {}
    local count = 0
    for _, e in ipairs(pack.entries or {}) do
        local def = e.def
        if def and not def.bop then
            local conflicts = G.GetConflictingCheckedRaidItems(e.id)
            if #conflicts == 0 then
                db.prepRaidChecked[e.id] = true
                if not db.prepRaidQty[e.id] then
                    db.prepRaidQty[e.id] = def.defaultQty or 5
                end
                count = count + 1
            end
        end
    end
    G.RefreshRaidSupplies()
    return count, pack.savedCopper or 0, pack.groupCnt or 0, pack.meta
end

function G.SelectRaidPack(packKey, applyChecks)
    local db = G.EnsurePrepDB()
    if not G.GetRaidPackMeta(packKey) then return 0, 0, 0, nil end
    db.activeRaidPackKey = packKey
    if applyChecks == true then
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

    if meta.isCustom and meta.customObj then
        meta.customObj.items = meta.customObj.items or {}
        meta.customObj.items[itemID] = true
    else
        AllSetGlobalDB.raidPackMods[packKey] = AllSetGlobalDB.raidPackMods[packKey] or { added = {}, removed = {} }
        local mod = AllSetGlobalDB.raidPackMods[packKey]
        mod.added = mod.added or {}
        mod.removed = mod.removed or {}
        mod.removed[itemID] = nil
        mod.added[itemID] = true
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
    else
        AllSetGlobalDB.raidPackMods[packKey] = AllSetGlobalDB.raidPackMods[packKey] or { added = {}, removed = {} }
        local mod = AllSetGlobalDB.raidPackMods[packKey]
        mod.added = mod.added or {}
        mod.removed = mod.removed or {}
        if mod.added[itemID] then
            mod.added[itemID] = nil
        else
            mod.removed[itemID] = true
        end
    end

    if alsoUncheck then
        db.prepRaidChecked[itemID] = nil
    end
    G.RefreshRaidSupplies()
    return meta.name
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
    else
        -- Compute exact delta against built-in default resolution
        local savedMod = AllSetGlobalDB.raidPackMods[packKey]
        AllSetGlobalDB.raidPackMods[packKey] = nil
        local basePack = G.ResolveRaidPack(packKey)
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
        local _ = savedMod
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
    local key = ("custom_%d_%d"):format(time(), #list + 1)
    list[#list + 1] = { key = key, name = name, items = items }
    db.activeRaidPackKey = key
    G.RefreshRaidSupplies()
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

    AllSetGlobalDB.raidPackChoices[packKey] = AllSetGlobalDB.raidPackChoices[packKey] or {}
    if optKey == nil or optKey == "auto" then
        AllSetGlobalDB.raidPackChoices[packKey][groupKey] = nil
        if next(AllSetGlobalDB.raidPackChoices[packKey]) == nil then
            AllSetGlobalDB.raidPackChoices[packKey] = nil
        end
    else
        AllSetGlobalDB.raidPackChoices[packKey][groupKey] = optKey
    end

    local newRes = G.ResolveRaidChoiceGroup(groupKey, G.GetRaidPackGroupChoice(packKey, groupKey))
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
        AllSetGlobalDB.raidPackChoices[packKey] = nil
        db.activeRaidPackKey = G.GetDefaultRaidPackKey()
        G.RefreshRaidSupplies()
        return true, "已删除自定义套餐「" .. meta.name .. "」，切回默认角色套餐"
    else
        AllSetGlobalDB.raidPackMods[packKey] = nil
        AllSetGlobalDB.raidPackChoices[packKey] = nil
        G.RefreshRaidSupplies()
        return true, "已恢复【" .. meta.name .. "】默认套餐配置（全部互斥组恢复自动最省）"
    end
end

function G.SetRaidItemChecked(itemID, checked)
    local db = G.EnsurePrepDB()
    local removedNames = {}
    if checked then
        local conflicts = G.GetConflictingCheckedRaidItems(itemID)
        for _, cid in ipairs(conflicts) do
            db.prepRaidChecked[cid] = nil
            local m = G.GetPrepItemMeta(cid)
            removedNames[#removedNames + 1] = (m and m.name) or ("#" .. tostring(cid))
        end
        db.prepRaidChecked[itemID] = true
    else
        db.prepRaidChecked[itemID] = nil
    end
    G.RefreshRaidSupplies()
    return removedNames
end

function G.StepRaidItemQty(itemID, delta)
    local db = G.EnsurePrepDB()
    local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[itemID]
    local cur = tonumber(db.prepRaidQty[itemID]) or (def and def.defaultQty) or 5
    local step = (cur >= 20 and math.abs(delta) == 1) and (delta * 5) or delta
    local nextVal = math.max(1, math.min(200, cur + step))
    db.prepRaidQty[itemID] = nextVal
    G.RefreshRaidSupplies()
end

function G.ApplyRaidPreset(presetMode)
    local db = G.EnsurePrepDB()
    local specKey = G.GetActivePrepSpecKey()
    local preset = G.SPEC_CONSUMABLES and G.SPEC_CONSUMABLES[specKey]
    if not preset then return 0, 0, 0 end

    local includeP2 = db.prepIncludeP2 and true or false
    db.prepRaidChecked = {}

    local picked = {}
    local pickedOrder = {}
    local function AddItem(id)
        local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id]
        if not def or def.bop then return end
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
        local res = G.ResolveRaidChoiceGroup(gKey, G.GetRaidPackGroupChoice(activePackKey, gKey))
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
    for _, id in ipairs(pickedOrder) do
        local def = G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id]
        if def then
            -- Guard against accidental tag conflict inside preset
            local conflicts = G.GetConflictingCheckedRaidItems(id)
            if #conflicts == 0 then
                db.prepRaidChecked[id] = true
                if presetMode == "dungeon" then
                    db.prepRaidQty[id] = math.max(1, math.floor((def.defaultQty or 5) * 0.5 + 0.5))
                else
                    db.prepRaidQty[id] = def.defaultQty or 5
                end
                count = count + 1
            end
        end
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
    G.RefreshEnchantAudit()
    G.RefreshRaidSupplies()
end

-------------------------------------------------------------------------------
-- Unified Reagent Aggregator & Consolidated Shopping List
-- Merges:
--   1. Checked Enchants -> expanded into raw reagents (summed!) or direct items
--   2. Checked Raid Consumables -> exact target quantities
--   3. Existing Gear / Leveling Cart items (AllSetDB.cart)
-------------------------------------------------------------------------------
function G.BuildUnifiedShoppingList()
    local db = G.EnsurePrepDB()
    local byID = {}         -- itemID -> aggregated row (materials & consumables)
    local gearRows = {}     -- non-commodity BoE equipment upgrades from cart
    local gearByItem, gearCount = {}, 0
    local enchantSummary = {}

    local function AddItemNeed(itemID, qty, kind, sourceLabel, bop)
        if not itemID or (qty or 0) <= 0 then return end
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
        if slotRow.checked and slotRow.selected then
            local qty = G.GetPlanSlotQty(slotRow.key, slotRow.selected.spell)
            local e = slotRow.selected.ench
            local dispName = slotRow.selected.name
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
            local qty = tonumber(db.prepRaidQty[id]) or (def and def.defaultQty) or 5
            AddItemNeed(id, qty, "raid", "团本补给", def and def.bop or false)
        end
    end

    -- 3. Existing Gear / Wardrobe / Leveling Cart (strictly user-selected)
    for name, meta in pairs(db.cart or {}) do
        local isSupply = (meta.kind == "supply") or (meta.slot and meta.slot > 20) or (meta.id and G.supplyByID and G.supplyByID[meta.id])
        local isWardrobe = (meta.kind == "wardrobe")
        if isSupply and meta.id then
            AddItemNeed(meta.id, tonumber(meta.qty) or 1, "supply", "升级强化", false)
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
        r.needQty = math.max(0, r.totalQty - r.effOwned)
        r.subtotal = r.bop and 0 or (r.unitPrice * r.needQty)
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
        if row.checked and row.selected and row.selected.ench and row.selected.ench.kind == "enchant" then
            local qty = G.GetPlanSlotQty(row.key, row.selected.spell)
            names[#names + 1] = "【" .. row.selected.name .. "】" .. (qty > 1 and ("×" .. qty) or "")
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

function G.SavePrepAuctionatorList(plan)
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
        return false, "没有需要从拍卖行购买的物品（已有库存已满足或均为拾绑材料）"
    end

    local ok, err = pcall(api.CreateShoppingList, "AllSet", G.AUCTIONATOR_LIST_NAME, searchStrings)
    if not ok then
        return false, "创建清单失败：" .. tostring(err)
    end
    return true, #searchStrings
end
