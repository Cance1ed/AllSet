local G = AllSetCore

local supplyTipCache = {}

local function InspectSupplyItem(def)
    local cached = supplyTipCache[def.id]
    if cached and cached.ready then
        return cached
    end

    local name, link, quality, ilvl, minLevel, _, _, _, _, icon = C_Item.GetItemInfo(def.id)
    if not name then
        C_Item.RequestLoadItemDataByID(def.id)
        local _, _, _, _, instIcon = C_Item.GetItemInfoInstant(def.id)
        return {
            ready = false,
            name = def.name,
            link = "item:" .. tostring(def.id),
            quality = (def.cat == "kit" and def.tag ~= "kit_sta" and 2) or 1,
            ilvl = 0,
            reqLevel = def.estLv,
            minTargetIlvl = 0,
            icon = instIcon or "Interface\\Icons\\INV_Misc_Food_15",
            desc = def.fallbackDesc,
        }
    end

    local reqLv = (type(minLevel) == "number" and minLevel > 0) and minLevel or 0
    local minTargetIlvl = 0
    local useDesc = nil

    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, def.id)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            local rawUse = nil
            local foodBuff = nil
            for i = 2, #data.lines do
                local txt = data.lines[i] and data.lines[i].leftText
                if type(txt) == "string" and txt ~= "" then
                    local rLv = txt:match("需要等级%s*(%d+)") or txt:match("Requires Level%s*(%d+)")
                    if rLv then reqLv = tonumber(rLv) or reqLv end

                    local tIlvl = txt:match("等级%s*(%d+)%s*及以上的物品")
                        or txt:match("用于(%d+)级及以上")
                        or txt:match("等级不低于%s*(%d+)")
                    if tIlvl then minTargetIlvl = tonumber(tIlvl) or 0 end

                    if not rawUse then
                        rawUse = G.StripUsePrefix(txt)
                    end
                    if def.cat == "food" and not foodBuff then
                        foodBuff = G.ExtractFoodBuff(txt)
                    end
                end
            end
            if def.cat == "food" and def.noXP then
                useDesc=def.fallbackDesc
            elseif def.cat == "food" then
                if foodBuff then
                    if foodBuff:find("进食充分", 1, true) then
                        useDesc = foodBuff .. " · +5%经验"
                    else
                        useDesc = foodBuff .. " · 进食充分 +5%经验"
                    end
                elseif rawUse and rawUse ~= "" and not rawUse:find("保持坐姿", 1, true) and not rawUse:find("恢复总计", 1, true) then
                    useDesc = G.FirstSentence(rawUse)
                end
            elseif rawUse and rawUse ~= "" then
                useDesc = G.FirstSentence(rawUse)
            end
        end
    end

    if reqLv == 0 and def.cat ~= "food" then
        -- Kits/scopes without player minLevel still follow target gear bracket sensibly
        reqLv = minTargetIlvl > 0 and math.max(1, minTargetIlvl - 5) or def.estLv
    end

    local info = {
        ready = true,
        name = name or def.name,
        link = link or ("item:" .. tostring(def.id)),
        quality = quality or 1,
        ilvl = ilvl or 0,
        reqLevel = reqLv,
        minTargetIlvl = minTargetIlvl,
        icon = icon or select(5, C_Item.GetItemInfoInstant(def.id)),
        desc = useDesc or def.fallbackDesc,
    }
    supplyTipCache[def.id] = info
    return info
end

local RANGED_SUBCLASSES = { [2] = true, [3] = true, [18] = true }

local function DetectPlayerWeaponShapes()
    local eq = G.equipped or {}
    local ch = G.chosen or {}
    -- Do not mistake an auction recommendation for a second equipped weapon.
    local mh, oh = eq[15] or ch[15], eq[16] or (not eq[15] and ch[16])
    local main = mh and G.MeleeWeaponKind(mh.classID, mh.subClassID)
    local off = oh and G.MeleeWeaponKind(oh.classID, oh.subClassID)
    local twoHand = mh and (mh.twoHand or mh.loc == "2HWEAPON")
    local shield = oh and oh.classID == 4 and (oh.subClassID == 6 or oh.loc == "SHIELD")
    if not main then main, off = G.RaidWeaponHands() end
    if twoHand or shield then off = nil end
    local rw = ch[17] or eq[17]
    return main or "unknown", off, twoHand, rw and rw.classID == 2 and RANGED_SUBCLASSES[rw.subClassID], shield
end

-- Score how suitable a supply/enhancement item is for `profile` at `targetLevel`
local FOOD_AFFINITY = {
    str_2h     = { str = 1.00, ap = 0.92, agi = 0.80, sta = 0.68, meal = 0.52, int = 0.10, sp = 0.10 },
    str_dw     = { str = 1.00, ap = 0.94, agi = 0.84, sta = 0.68, meal = 0.52, int = 0.10, sp = 0.10 },
    agi_dw     = { agi = 1.00, ap = 0.94, str = 0.78, sta = 0.68, meal = 0.52, int = 0.10, sp = 0.10 },
    feral_dps  = { agi = 1.00, str = 0.94, ap = 0.90, sta = 0.72, meal = 0.55, int = 0.30, sp = 0.15 },
    ranged_agi = { agi = 1.00, ap = 0.94, sta = 0.68, int = 0.40, meal = 0.52, str = 0.25, sp = 0.10 },
    caster_dps = { sp  = 1.00, int = 0.90, sta = 0.66, meal = 0.52, agi = 0.10, str = 0.10, ap = 0.10 },
    healer     = { int = 1.00, sp  = 0.86, sta = 0.66, meal = 0.55, agi = 0.10, str = 0.10, ap = 0.10 },
    tank_plate = { sta = 1.00, str = 0.88, agi = 0.82, ap = 0.78, meal = 0.62, int = 0.10, sp = 0.10 },
    tank_bear  = { sta = 1.00, agi = 0.92, str = 0.82, ap = 0.78, meal = 0.62, int = 0.20, sp = 0.10 },
}

-- Both personal reminders and AH suggestions use the actual player, without
-- changing the supply preview. Only the former requires an item in the bag.
local function rank(bag)
    local profile = bag and G.profiles[G.profileByKey[bag.profile]] or G.GetActiveProfile()
    local pKey = profile and profile.key or "str_2h"
    local mode = profile and profile.weaponMode or "melee_2h"
    local targetLv = bag and bag.level or G.GetTargetLevel()
    local _, playerClass = UnitClass("player")
    local main, off, hasTwoHand, hasRanged, hasShield = DetectPlayerWeaponShapes()
    if bag then main,off = G.RaidWeaponHands()
    else G.levelMainHand, G.levelOffHand = main, off end
    local spec = bag and bag.spec or G.GetActiveGearSpec()
    local style = G.WeaponEnhancementStyle(spec)
    local wantsMana = mode == "healer" or (mode == "ranged" and spec.key ~= "HUNTER:survival")
    local wantsWizard = mode == "caster" or (style == "wizard" and not wantsMana)

    -- Highest ilvl among Chest(5), Hands(7), Legs(9), Feet(10) to validate Armor Kit target ilvl
    local maxArmorIlvl = targetLv + 5
    for _, s in ipairs({ 5, 7, 9, 10 }) do
        local eq = (G.chosen and G.chosen[s]) or (G.equipped and G.equipped[s])
        if eq and (eq.ilvl or 0) > maxArmorIlvl then
            maxArmorIlvl = eq.ilvl
        end
    end

    local catIndexByKey = { food = 1, kit = 2, stone = 3, oil = 4, gadget = 5 }
    local lists = { {}, {}, {}, {}, {} }
    local getCount = bag and bag.count or (C_Container and C_Container.GetItemCount) or GetItemCount
    if bag and bag.shopping then getCount = nil end -- only count the final suggestions

    for _, def in ipairs(G.supplyCatalog) do
        local meta
        if not bag then
            meta = InspectSupplyItem(def)
        elseif (def.cat=="food" or def.cat=="stone" or def.cat=="oil") and (bag.shopping or bag.count(def.id)>0) then
            meta={name=def.name,reqLevel=bag.minLevel(def),minTargetIlvl=0}
        end
        local reqLv = (meta and meta.reqLevel) or def.estLv or 1
        local usableNow = meta and (reqLv <= targetLv) and (meta.minTargetIlvl <= maxArmorIlvl)

        if usableNow then
            local affinity = 0
            local fitLabel = "通用"

            if def.cat == "food" then
                local map = FOOD_AFFINITY[pKey] or FOOD_AFFINITY.str_2h
                affinity = map[def.tag] or 0.50
                if def.noXP then affinity,fitLabel=0.35,"手选 · 仅属性"
                elseif affinity >= 0.90 then fitLabel = "★ 专精最佳"
                elseif affinity >= 0.75 then fitLabel = "契合属性"
                elseif def.tag == "sta" or def.tag == "meal" then fitLabel = "生存/口粮"
                else fitLabel = "仅蹭5%经验" end
            elseif def.cat == "kit" then
                if mode == "caster" or mode == "healer" then
                    affinity = (def.tag == "kit_sp" and 1.0) or (def.tag == "kit_sta" and 0.72) or 0.20
                elseif pKey == "tank_plate" or pKey == "tank_bear" then
                    affinity = (def.tag == "kit_def" and 1.0) or (def.tag == "kit_sta" and 0.92) or (def.tag == "kit_ap" and 0.75) or 0.15
                else
                    affinity = (def.tag == "kit_ap" and 1.0) or (def.tag == "kit_sta" and 0.72) or 0.15
                end
                if affinity < 0.30 then affinity = 0 end -- Hide SP kits for pure melee & AP kits for pure casters
                fitLabel = affinity >= 0.95 and "★ 本命贴片" or "耐力通用"
            elseif def.cat == "stone" then
                local mh, oh = G.RaidWeaponSlots(def, main, off)
                if (mh or oh) and mode ~= "caster" and mode ~= "healer" then
                    local elemental = def.id == 18262
                    local manual = wantsWizard or wantsMana or (elemental and style ~= "elemental")
                    affinity = manual and 0.35 or 1
                    local match = elemental and "近战暴击" or (def.tag == "sharp" and "利刃" or "钝器")
                    fitLabel = (manual and "手选 · " or "★ ") .. match
                    if playerClass == "ROGUE" then fitLabel = fitLabel .. " · 可同时涂毒" end
                end
            elseif def.cat == "oil" then
                if def.tag == "wiz_oil" then
                    affinity = wantsWizard and 1 or (mode == "healer" and 0.82) or (playerClass == "PALADIN" and 0.35) or 0
                    fitLabel = affinity >= 0.65 and "★ 法伤涂油" or "手选 · 法伤"
                elseif def.tag == "mana_oil" then
                    affinity = wantsMana and 1 or (mode == "caster" and 0.72) or (playerClass == "PALADIN" and 0.35) or 0
                    fitLabel = affinity >= 0.65 and "★ 回蓝涂油" or "手选 · 回蓝"
                elseif def.tag == "proc_oil" then
                    affinity = 0.35
                    fitLabel = "手选 · 不受法强加成"
                end
                local raidDef = G.RAID_CONSUMABLES[def.id]
                if raidDef and (raidDef.phase or 1) > 1 and not AllSetDB.prepIncludeP2 then
                    affinity = math.min(affinity, 0.35)
                    fitLabel = "手选 · P2+"
                end
            elseif def.cat == "gadget" then
                if def.tag == "scope" then
                    affinity = (mode == "ranged" and 1.0) or (hasRanged and 0.75) or 0
                    fitLabel = mode == "ranged" and "★ 远程必装" or "远程武器可用"
                elseif def.tag == "spike" then
                    local rule = G.classRules[playerClass]
                    affinity = (pKey == "tank_plate" and 1.0) or (hasShield and 0.85) or ((rule and rule.shield) and 0.45) or 0
                    fitLabel = "★ 盾坦反伤"
                elseif def.tag == "2h_haste" then
                    affinity = (mode == "melee_2h" or hasTwoHand) and 0.92 or 0
                    fitLabel = "★ 双手攻速"
                elseif def.tag == "spurs" then
                    affinity = (targetLv >= 40) and 0.85 or 0
                    fitLabel = "跑图骑乘+4%"
                elseif def.tag == "chain" then
                    affinity = (mode == "melee_1h" or mode == "melee_2h" or mode == "melee_dw") and 0.65 or 0
                    fitLabel = "防缴械"
                end
            end

            if affinity > 0 then
                -- Tier progression score: combines spec affinity + recipe tier so Lv.42 picks Lv.35-42 tier, not Lv.1!
                local tierFactor = 20 + (def.skill or 1) * 0.42 + reqLv * 1.1
                local score = affinity * tierFactor
                local price, qty
                if not bag then price,qty=G.GetSupplyMarketPrice(def.id) end
                local bagCount = getCount and (getCount(def.id, false) or 0) or 0

                local cIdx = catIndexByKey[def.cat]
                lists[cIdx][#lists[cIdx] + 1] = {
                    isSupply = true,
                    catIndex = cIdx,
                    def = def,
                    item = {
                        id = def.id,
                        key = "sup:" .. tostring(def.id),
                        name = meta.name,
                        baseName = meta.name,
                        link = meta.link,
                        icon = meta.icon,
                        quality = meta.quality,
                        reqLevel = reqLv,
                        price = price or 0,
                        qty = qty or 0,
                    },
                    reqLevel = reqLv,
                    score = score,
                    affinity = affinity,
                    fitLabel = fitLabel,
                    desc = meta.desc,
                    price = price or 0,
                    hasPrice = (price ~= nil and price > 0),
                    bagCount = bagCount,
                }
            end
        end
    end

    local chosen = {}
    local allRecs = {}
    local levelPicks = (AllSetDB.levelSupplyPicks or {})[pKey] or {}

    -- Pick the explicitly requested coating first, then fit the remaining hand.
    local oilFirst = levelPicks[4] and not levelPicks[3]
    for _, cIdx in ipairs(oilFirst and {1,2,4,3,5} or {1,2,3,4,5}) do
        local list = lists[cIdx]
        local other = (cIdx == 3 and chosen[4]) or (cIdx == 4 and chosen[3])
        table.sort(list, function(a, b)
            -- Prefer items actually available on AH when scores are close, otherwise highest suitability score
            if cIdx ~= 3 and cIdx ~= 4 and a.hasPrice ~= b.hasPrice and math.abs(a.score - b.score) < 12 then
                return a.hasPrice
            end
            if math.abs(a.score - b.score) > 0.05 then
                return a.score > b.score
            end
            if a.hasPrice and b.hasPrice and a.price ~= b.price then
                return a.price < b.price
            end
            return a.reqLevel > b.reqLevel
        end)

        local cap = (tonumber(AllSetDB.maxItemGold) or 0) * 10000
        local best, fallback
        for _, entry in ipairs(list) do
            if (not entry.hasPrice or cap <= 0 or entry.price <= cap)
                and (not other or G.WeaponPairFits(entry.def, other.def, main, off)) then
                if entry.item.id == levelPicks[cIdx] then best = entry; break end
                if entry.affinity >= 0.65 then
                    fallback = fallback or entry
                    if (entry.hasPrice or cIdx == 3) and not best then best = entry end
                end
            end
        end
        best = best or fallback
        chosen[cIdx] = best
        if best then allRecs[#allRecs + 1] = best end
    end

    if bag then
        G.AddLevelingAlchemy(lists,chosen,allRecs,pKey,targetLv,playerClass,bag)
        if bag.shopping then return allRecs end
        local selected={}
        for _,e in pairs(chosen) do selected[e.item.id]=true end
        return selected
    end
    if AllSetDB.supplySubMode ~= "raid" then
        G.levelWeaponStrategy = AllSetDB.raidPlanStrategy
        G.AddLevelingAlchemy(lists, chosen, allRecs, pKey, targetLv, playerClass)
    end
    G.supplyLists = lists
    G.supplyChosen = chosen
    G.supplyAllRecs = allRecs
end

function G.RankLevelingSupplies()
    rank()
end

function G.CarriedLevelingSupplies(level,count,minLevel)
    local spec=G.GEAR_SPEC_BY_KEY[G.DetectBestGearSpecKey()]
    return rank({level=level,count=count,minLevel=minLevel,spec=spec,profile=G.DetectBestProfileKey()})
end

function G.SuggestLevelingSupplies(level)
    return rank({
        shopping=true, level=level, spec=G.GEAR_SPEC_BY_KEY[G.DetectBestGearSpecKey()],
        profile=G.DetectBestProfileKey(), minLevel=function(def) return def.estLv or 1 end,
    })
end

function G.HasLevelingAlternatives(entry)
    local cap = (tonumber(AllSetDB.maxItemGold) or 0) * 10000
    for _, other in ipairs(G.supplyLists[entry.purpose or entry.catIndex] or {}) do
        if other ~= entry and (cap <= 0 or other.price <= cap)
            and (not entry.pickKey or G.LevelingEffectsOverlap(entry.def, other.def)) then
            return true
        end
    end
    return false
end

local function LevelingOrder(e)
    if e.catIndex == 6 or e.catIndex == 7 then return e.catIndex - 8 end
    return e.pickKey and e.catIndex or 0
end

function G.GetFilteredSupplies(catIndex, searchText, focusID, recommendationsOnly)
    local source = (catIndex == 0) and (G.supplyAllRecs or {}) or (G.supplyLists and G.supplyLists[catIndex] or {})
    local db = AllSetDB or {}
    local query = searchText and strtrim(searchText):lower() or ""
    local maxCopper = (tonumber(db.maxItemGold) or 0) * 10000
    local focus = focusID and G.supplyByID[focusID]
    -- Search can also find alternatives, but bulk selection only adds the plan.
    if catIndex == 0 and query ~= "" and not recommendationsOnly then
        source = {}
        for _, e in ipairs(G.supplyAllRecs or {}) do
            if not e.pickKey then source[#source + 1] = e end
        end
        for _, entry in ipairs(G.supplyLists[4] or {}) do
            if entry.def.tag == "proc_oil" and entry ~= G.supplyChosen[4] then source[#source + 1] = entry end
        end
        for i = 6, #G.supplyCategories do
            for _, entry in ipairs(G.supplyLists[i] or {}) do source[#source + 1] = entry end
        end
    end

    local out = {}
    for _, entry in ipairs(source) do
        local passCap = (maxCopper <= 0) or (not entry.hasPrice) or (entry.price <= maxCopper)
        if passCap and (not focus or G.LevelingEffectsOverlap(focus, entry.def)) then
            local keep = true
            if query ~= "" then
                local nm = (entry.item.name or ""):lower()
                local ds = (entry.desc or ""):lower()
                local ft = (entry.fitLabel or ""):lower()
                if not (nm:find(query, 1, true) or ds:find(query, 1, true) or ft:find(query, 1, true)) then
                    keep = false
                end
            end
            if keep then out[#out + 1] = entry end
        end
    end

    local sortBy = db.sortBy or "delta"
    local asc = db.sortAsc and true or false

    table.sort(out, function(a, b)
        local va, vb
        if sortBy == "price" then
            va = a.hasPrice and a.price or 999999999
            vb = b.hasPrice and b.price or 999999999
        elseif sortBy == "level" then
            va, vb = a.reqLevel, b.reqLevel
        elseif sortBy == "value" then
            va = (a.hasPrice and a.price > 0) and (a.score / math.max(0.05, a.price / 10000)) or 0
            vb = (b.hasPrice and b.price > 0) and (b.score / math.max(0.05, b.price / 10000)) or 0
        else
            -- Keep red/blue visible above the fold. Group the other alchemy
            -- alternatives by effect instead of comparing e.g. armor to MP5.
            local sa, sb = LevelingOrder(a), LevelingOrder(b)
            if sa ~= sb then return sa < sb end
            if a.recommended ~= b.recommended then return a.recommended == true end
            va, vb = a.score, b.score
        end
        if math.abs(va - vb) > 0.001 then
            if asc then return va < vb else return va > vb end
        end
        return (a.item.name or "") < (b.item.name or "")
    end)

    return out
end
