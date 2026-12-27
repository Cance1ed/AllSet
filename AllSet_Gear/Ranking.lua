local G = AllSetCore

-- Search and the automatic outfit must agree on whether these two listings
-- can be worn together, including the price of a second identical weapon.
local function CompatiblePair(a, b)
    if not a or not b then return true end
    if a.twoHand or b.twoHand or (a.group and a.group == b.group) then return false end
    if a ~= b then return true end
    local cap = (tonumber(AllSetDB.maxItemGold) or 0) * 10000
    return a.second and (cap <= 0 or a.second <= cap)
end

-- Jointly solve paired slots (11&12 Rings, 13&14 Trinkets, 15&16 Weapons)
-- Considers keeping currently equipped items (cost = 0) vs buying 1 or 2 AH upgrades!
local function SolveBestPair(leftCandidates, rightCandidates, eqLeft, eqRight, lockA, lockB)
    local function Pool(list, equipped)
        local out = {}
        if equipped then out[1] = { item = equipped, score = equipped.score or 0, isEq = true } end
        -- Keep a one-handed alternative even when many higher-ranked two-handers fill the shortlist.
        local hasOneHand = false
        for _, cand in ipairs(list) do
            if not cand.unscored and not cand.alreadyUnique and not cand.needsMainHand
                and (#out < 26 or (not hasOneHand and not cand.item.twoHand)) then
                out[#out + 1] = cand
                if not cand.item.twoHand then hasOneHand = true end
            end
            if #out >= 26 and hasOneHand then break end
        end
        return out
    end
    local leftPool, rightPool = Pool(leftCandidates, eqLeft), Pool(rightCandidates, eqRight)
    if lockA then leftPool = { lockA } end
    if lockB then rightPool = { lockB } end

    local baseScore = (eqLeft and eqLeft.score or 0) + (eqRight and eqRight.score or 0)
    local bestA, bestB = eqLeft, eqRight
    local bestScore, bestCost = (lockA or lockB) and -math.huge or baseScore, 0

    local function PairCost(candA, candB)
        local costA = (candA and not candA.isEq) and (candA.item.price or 0) or 0
        local costB = (candB and not candB.isEq) and (candB.item.price or 0) or 0
        if candA and candB and not candA.isEq and not candB.isEq and candA.item == candB.item then
            costB = candA.item.second
        end
        return costA + costB
    end

    local function TryPair(candA, candB)
        if not candA and candB and eqLeft and eqLeft.twoHand then return end
        if (lockA and candA ~= lockA) or (lockB and candB ~= lockB) then return end
        local itemA = candA and candA.item or nil
        local itemB = candB and candB.item or nil
        if not CompatiblePair(itemA, itemB) then return end
        local cost = PairCost(candA, candB)
        local s = (candA and candA.score or 0) + (candB and candB.score or 0)
        if s > bestScore + 0.01 or (math.abs(s - bestScore) <= 0.01 and cost < bestCost) then
            bestA, bestB = itemA, itemB
            bestScore, bestCost = s, cost
        end
    end

    for _, a in ipairs(leftPool) do
        TryPair(a, nil)
        if not a.item.twoHand then
            for _, b in ipairs(rightPool) do
                TryPair(a, b)
            end
        end
    end
    for _, b in ipairs(rightPool) do
        if not b.item.twoHand then
            TryPair(nil, b)
        end
    end

    if bestScore == -math.huge then return nil, nil, nil end
    if eqLeft and bestB == eqLeft and bestA ~= eqLeft then
        bestA, bestB = bestB, bestA
    elseif eqRight and bestA == eqRight and bestB ~= eqRight then
        bestA, bestB = bestB, bestA
    end

    return bestA, bestB, bestScore - baseScore, bestCost
end

local function ByScoreDesc(a, b)
    if math.abs(a.score - b.score) > 0.001 then return a.score > b.score end
    if a.price ~= b.price then return a.price < b.price end
    return (a.item.name or "") < (b.item.name or "")
end

-- Everything besides worn gear that decides which listings qualify and how
-- they score. A different value means the open candidate lists are outdated.
local function CandidateKey(db, spec, targetLevel, playerClass)
    return table.concat({ spec.key, targetLevel, playerClass, UnitLevel("player") or 0,
        tostring(db.primaryArmorOnly and true or false), tostring(db.hideLowLevel and true or false),
        tostring(db.blueEpicOnly and true or false), tonumber(db.maxItemGold) or 0,
        G.GetSpecWeaponMode(spec), G.GetSpecWeaponMode(spec, targetLevel),
        tostring(G.CanPlayerDualWield(targetLevel)) }, "/")
end

local function CollectCandidates(db, items, spec, targetLevel, playerClass)
    local primaryOnly = db.primaryArmorOnly and true or false
    local hideLow = db.hideLowLevel and true or false
    local blueEpicOnly = db.blueEpicOnly and true or false
    local maxCopper = (tonumber(db.maxItemGold) or 0) * 10000
    local lowCutoff = math.max(1, targetLevel - 12)

    local lists = {}
    for s = 1, #G.slots do lists[s] = {} end
    for _, item in pairs(items) do
        local slots = G.locations[item.loc]
        local price = item.price
        if slots and price and price > 0 and (maxCopper <= 0 or price <= maxCopper)
           and (not blueEpicOnly or (item.quality or 0) >= 3)
        then
            for _, slotIndex in ipairs(slots) do
                local passLow = true
                if hideLow and slotIndex ~= 2 and slotIndex ~= 11 and slotIndex ~= 12 and slotIndex ~= 13 and slotIndex ~= 14 then
                    if (item.reqLevel or 0) > 0 and item.reqLevel < lowCutoff then
                        passLow = false
                    end
                end
                if passLow and G.IsItemEligibleForSlot(item, slotIndex, targetLevel, playerClass, primaryOnly, spec) then
                    local list = lists[slotIndex]
                    list[#list + 1] = { item = item, slotIndex = slotIndex, price = price, reqLevel = item.reqLevel or 0 }
                    local arm = item.stats and item.stats.ARMOR
                    if type(arm) == "number" and arm > (list.armor or 0) then list.armor = arm end
                end
            end
        end
    end
    return lists
end

-- Build per-slot candidate rows, compute slot-normalized scores & % upgrades, and solve optimal outfit.
-- While the window is open its candidate lists are kept, so an equipment change only has to
-- compare them with the new gear. Scores are redone for slots whose armor scale moved.
function G.RankGear(keepCandidates, sameCatalog)
    if not AllSetDB then return end
    local db = AllSetDB
    local items = G.GetCatalogDB().items or {}
    local spec = G.GetActiveGearSpec()
    local targetLevel = G.GetTargetLevel()
    local _, playerClass = UnitClass("player")

    local equipped = G.ReadEquippedGear(spec)
    local key = CandidateKey(db, spec, targetLevel, playerClass)
    local lists = sameCatalog and G.lists or nil
    if not lists or lists.key ~= key or lists.items ~= items then
        lists = CollectCandidates(db, items, spec, targetLevel, playerClass)
        lists.key, lists.items = key, items
    end

    -- Worn gear and candidates share one armor scale per slot.
    local armorFloor = 4 * math.max(1, math.min(60, targetLevel))
    local slotArmorRef = {}
    for s = 1, #G.slots do
        local eq = equipped[s]
        local eqArmor = (eq and eq.stats and eq.stats.ARMOR) or 0
        slotArmorRef[s] = math.max(eqArmor, armorFloor, lists[s].armor or 0)
        if eq then eq.score = G.ScoreItemForSlot(eq, spec, s, nil, slotArmorRef[s]) end
    end
    G.equipped = equipped
    G.slotArmorRef = slotArmorRef

    local eqPairScore15 = (equipped[15] and equipped[15].score or 0) + (equipped[16] and equipped[16].score or 0)
    local function SlotBaseline(slotIndex, candidateItem)
        if slotIndex == 15 and candidateItem and candidateItem.twoHand then
            return eqPairScore15
        elseif slotIndex == 16 and equipped[15] and equipped[15].twoHand then
            return eqPairScore15
        end
        return equipped[slotIndex] and equipped[slotIndex].score or 0
    end

    local scoreFl = G.ScoreFloor(targetLevel)
    local browsing = keepCandidates or (AllSetWindow and AllSetWindow:IsShown())
    local picks = db.gearPicks and db.gearPicks[spec.key]

    for slotIndex = 1, #G.slots do
        local list = lists[slotIndex]
        local aref = slotArmorRef[slotIndex]
        if list.armorRef ~= aref then
            local kept = { armor = list.armor, armorRef = aref }
            for _, cand in ipairs(list) do
                local sc = G.ScoreItemForSlot(cand.item, spec, slotIndex, nil, aref)
                -- A zero score means the weights cannot establish an upgrade.
                -- It does not disqualify a listing from manual selection.
                if sc > 0 or browsing or (picks and picks[slotIndex] == cand.item.key) then
                    cand.score, cand.unscored = sc, sc <= 0
                    kept[#kept + 1] = cand
                end
            end
            table.sort(kept, ByScoreDesc)
            list, lists[slotIndex] = kept, kept
        end

        for _, cand in ipairs(list) do
            local item, sc = cand.item, cand.score
            local base = SlotBaseline(slotIndex, item)
            local delta = sc - base
            local isEmpty = (base <= 0)
            local pct = nil
            if not isEmpty then pct = G.ScorePct(delta, base, targetLevel) end

            local alreadyUnique = false
            if item.group then
                for eqSlot, eqItem in pairs(equipped) do
                    if eqSlot ~= slotIndex and eqItem.group == item.group then
                        alreadyUnique = true
                        break
                    end
                end
            end

            cand.baseScore = base
            cand.delta = delta
            cand.pct = pct
            cand.sortPct = pct or G.ScorePct(sc, scoreFl, targetLevel) or 0
            cand.isEmptySlot = isEmpty
            cand.value = delta > 0 and (delta / math.max(0.01, cand.price / 10000)) or 0
            cand.alreadyUnique = alreadyUnique
            cand.needsMainHand = nil
        end
    end

    -- A missing main hand prevents a complete upgrade, not a separate purchase.
    if equipped[15] and equipped[15].twoHand then
        local oneHand = {}
        for _, main in ipairs(lists[15]) do
            if not main.item.twoHand and not main.alreadyUnique and not main.unscored then
                oneHand[#oneHand + 1] = main
            end
        end
        for _, cand in ipairs(lists[16]) do
            cand.needsMainHand = true
            for _, main in ipairs(oneHand) do
                if CompatiblePair(main.item, cand.item) then
                    cand.needsMainHand = false
                    cand.delta = main.score + cand.score - eqPairScore15
                    cand.isEmptySlot = (eqPairScore15 <= 0)
                    cand.pct = (eqPairScore15 > 0) and G.ScorePct(cand.delta, eqPairScore15, targetLevel) or nil
                    cand.sortPct = cand.pct or G.ScorePct(cand.delta, scoreFl, targetLevel) or 0
                    local gold = math.max(0.01, cand.price / 10000)
                    cand.value = cand.delta > 0 and (cand.delta / gold) or 0
                    break
                end
            end
        end
    end

    G.lists = lists
    G.RefreshGearPlan()
    if not browsing then
        G.lists = nil
    end
end

local function IsMeaningfulUpgrade(delta, pct)
    return delta > 0.05 and (pct == nil or pct >= 1)
end

-- A direct search pick may deliberately buy a non-upgrade. Only force it for
-- that interaction, never let a saved choice hide a later upgrade.
function G.RefreshGearPlan(manualSlot)
    if not G.lists then return G.Rank() end
    local db, rawSlotLists = AllSetDB, G.lists
    local spec, targetLevel = G.GetActiveGearSpec(), G.GetTargetLevel()
    local equipped, slotArmorRef = G.equipped, G.slotArmorRef
    local eqPairScore15 = (equipped[15] and equipped[15].score or 0) + (equipped[16] and equipped[16].score or 0)
    -- Resolve saved choices against this snapshot without rewriting the user's picks.
    db.gearPicks = db.gearPicks or {}
    local picks = db.gearPicks[spec.key] or {}
    local locked = {}
    for slot, key in pairs(picks) do
        for _, cand in ipairs(rawSlotLists[slot] or {}) do
            if cand.item.key == key and not cand.alreadyUnique and not cand.needsMainHand then
                local worn = equipped[slot]
                local same = worn and worn.id and worn.id == cand.item.id and worn.name == cand.item.name
                local paired = slot >= 11 and slot <= 16
                if not db.onlyUpgrades or manualSlot == slot or (not same and
                    (paired or IsMeaningfulUpgrade(cand.delta, cand.pct))) then
                    locked[slot] = cand
                end
                break
            end
        end
    end
    local chosen, slotGain, slotPct, slotCost = {}, {}, {}, {}
    local pairChanges = {}
    local manualPreview = false

    for s = 1, #G.slots do
        if s < 11 or s == 17 then
            local top = locked[s]
            if not top then
                for _, cand in ipairs(rawSlotLists[s]) do
                    if not cand.unscored and not cand.alreadyUnique then top = cand; break end
                end
            end
            local upgraded = top and IsMeaningfulUpgrade(top.delta, top.pct)
            if top and (upgraded or locked[s]) then
                if db.onlyUpgrades and not upgraded then manualPreview = true end
                chosen[s] = top.item
                slotGain[s] = top.delta
                slotPct[s] = top.pct
                slotCost[s] = top.price
            else
                chosen[s] = nil
                slotGain[s] = 0
                slotPct[s] = nil
                slotCost[s] = 0
            end
        end
    end

    -- Jointly solve Rings (11,12), Trinkets (13,14), and Weapons (15,16)
    for _, leftSlot in ipairs({ 11, 13, 15 }) do
        local rightSlot = leftSlot + 1
        local pairBase = (equipped[leftSlot] and equipped[leftSlot].score or 0) + (equipped[rightSlot] and equipped[rightSlot].score or 0)
        local function solve(a, b)
            local left, right, gain = SolveBestPair(rawSlotLists[leftSlot], rawSlotLists[rightSlot],
                equipped[leftSlot], equipped[rightSlot], a, b)
            local pct = gain and G.ScorePct(gain, pairBase, targetLevel)
            return left, right, gain, pct, gain and IsMeaningfulUpgrade(gain, pct)
        end
        local a, b = locked[leftSlot], locked[rightSlot]
        local pickA, pickB, pairGain, pairPct, upgraded = solve(a, b)
        local force = manualSlot == leftSlot or manualSlot == rightSlot
        if not pairGain and a and b then
            if manualSlot == rightSlot then a = nil else b = nil end
            pickA, pickB, pairGain, pairPct, upgraded = solve(a, b)
        end
        -- Judge the whole pair first. A weaker hand can be part of a better
        -- combination, but a stale lock must not block a two-handed upgrade.
        if not upgraded and (a or b) and db.onlyUpgrades and not force then
            if a and b then
                local keepA = IsMeaningfulUpgrade(a.delta, a.pct)
                local keepB = IsMeaningfulUpgrade(b.delta, b.pct)
                if keepA ~= keepB then
                    pickA, pickB, pairGain, pairPct, upgraded = solve(keepA and a, keepB and b)
                end
            end
            if not upgraded then
                pickA, pickB, pairGain, pairPct, upgraded = solve(nil, nil)
            end
        end
        if upgraded or ((force or not db.onlyUpgrades) and pairGain and (a or b)) then
            if db.onlyUpgrades and not upgraded then manualPreview = true end
            local pair = { gain = pairGain, pct = pairPct, upgraded = upgraded }
            pairChanges[leftSlot], pairChanges[rightSlot] = pair, pair
            if pickA and not pickA.isEquipped then
                chosen[leftSlot] = pickA
                local baseA = (leftSlot == 15 and pickA.twoHand) and eqPairScore15 or (equipped[leftSlot] and equipped[leftSlot].score or 0)
                local scA = G.ScoreItemForSlot(pickA, spec, leftSlot, nil, slotArmorRef[leftSlot])
                slotGain[leftSlot] = math.max(0, scA - baseA)
                slotPct[leftSlot] = baseA > 0 and G.ScorePct(slotGain[leftSlot], baseA, targetLevel) or nil
                slotCost[leftSlot] = pickA.price or 0
            end
            if pickB and not pickB.isEquipped then
                chosen[rightSlot] = pickB
                local isSecondCopy = (pickA == pickB)
                local baseB = equipped[rightSlot] and equipped[rightSlot].score or 0
                local scB = G.ScoreItemForSlot(pickB, spec, rightSlot, nil, slotArmorRef[rightSlot])
                slotGain[rightSlot] = math.max(0, scB - baseB)
                slotPct[rightSlot] = baseB > 0 and G.ScorePct(slotGain[rightSlot], baseB, targetLevel) or nil
                slotCost[rightSlot] = isSecondCopy and (pickB.second or pickB.price or 0) or (pickB.price or 0)
            end
            if chosen[leftSlot] and not chosen[rightSlot] and slotGain[leftSlot] == 0 then
                slotGain[leftSlot] = pairGain
                slotPct[leftSlot] = pairPct
            elseif chosen[rightSlot] and not chosen[leftSlot] and slotGain[rightSlot] == 0 then
                slotGain[rightSlot] = pairGain
                slotPct[rightSlot] = pairPct
            end
        end
    end

    G.gearPairChanges = pairChanges
    G.chosen = chosen
    G.slotGain = slotGain
    G.slotPct = slotPct
    G.slotCost = slotCost
    G.gearManualPreview = manualPreview

    if G.RankSupplies then G.RankSupplies() end
end

-- Apply user's active search text, `onlyUpgrades` filter, and column sorting to a candidate list
function G.GetFilteredCandidates(slotIndex, searchText, planOnly)
    local db = AllSetDB or {}
    local query = strtrim(searchText or ""):lower()
    local queryID = tonumber(query)
    local function matches(item, slot)
        if query == "" then return true end
        if queryID and item.id == queryID then return true end
        return (item.name or ""):lower():find(query, 1, true)
            or G.slots[slot]:lower():find(query, 1, true)
            or (G.GetItemSubtypeLabel(item) or ""):lower():find(query, 1, true)
    end

    local out = {}
    if slotIndex == 0 and (query == "" or planOnly) then
        for slot = 1, #G.slots do
            local rec = G.chosen and G.chosen[slot]
            local eq = G.equipped and G.equipped[slot]
            local pair = G.gearPairChanges and G.gearPairChanges[slot]
            local gain = (G.slotGain or {})[slot] or 0
            local pct = (G.slotPct or {})[slot]
            local upgraded = pair and pair.upgraded or (not pair and IsMeaningfulUpgrade(gain, pct))
            local item = rec or eq
            if item and (not db.onlyUpgrades or (rec and upgraded)) and matches(item, slot) then
                if slot ~= 16 or rec or not (G.chosen[15] and G.chosen[15].twoHand) then
                    local score = rec and G.ScoreItemForSlot(rec, G.GetActiveGearSpec(), slot, nil, G.slotArmorRef[slot]) or eq.score
                    out[#out + 1] = { slotIndex = slot, item = item, retained = not rec, pair = pair,
                        score = score, unscored = rec and score <= 0,
                        price = (G.slotCost or {})[slot] or 0, delta = gain, pct = pct,
                        isEmptySlot = not eq, reqLevel = item.reqLevel }
                end
            end
        end
        return out
    end
    if not G.lists then G.Rank(true) end
    -- A typed query searches eligible listings, including non-upgrades. An
    -- empty search keeps the normal outfit and per-slot upgrade filters.
    local first, last = slotIndex, slotIndex
    if slotIndex == 0 then first, last = 1, #G.slots end
    local seen = slotIndex == 0 and {}
    for slot = first, last do
        local pair = G.gearPairChanges and G.gearPairChanges[slot]
        for _, cand in ipairs((G.lists or {})[slot] or {}) do
            local jointPick = pair and pair.upgraded and cand.item == G.chosen[slot]
            local upgrade = not cand.unscored and not cand.needsMainHand and (jointPick or
                IsMeaningfulUpgrade(cand.delta, cand.pct))
            if not cand.alreadyUnique and (query ~= "" or not db.onlyUpgrades or upgrade) and matches(cand.item, slot) then
                -- For a ring, trinket or one-hander prefer its chosen slot,
                -- otherwise keep the better of the two valid comparisons.
                local index = seen and seen[cand.item]
                local prev = index and out[index]
                if not prev then
                    out[#out + 1] = cand
                    if seen then seen[cand.item] = #out end
                elseif not cand.needsMainHand and G.chosen[prev.slotIndex] ~= cand.item
                    and (G.chosen[slot] == cand.item or cand.delta > prev.delta) then
                    out[index] = cand
                end
            end
        end
    end

    local sortBy = db.sortBy or "delta"
    local asc = db.sortAsc and true or false

    table.sort(out, function(a, b)
        if sortBy == "delta" and a.unscored ~= b.unscored then return not a.unscored end
        local va, vb
        if sortBy == "score" then
            va, vb = a.score, b.score
        elseif sortBy == "price" then
            va, vb = a.price, b.price
        elseif sortBy == "value" then
            va, vb = a.value, b.value
        elseif sortBy == "level" then
            va, vb = a.reqLevel, b.reqLevel
        else -- "delta": percentage upgrade first, raw delta tiebreaker
            va, vb = a.sortPct or 0, b.sortPct or 0
        end

        if math.abs(va - vb) > 0.001 then
            if asc then return va < vb else return va > vb end
        end
        if math.abs((a.delta or 0) - (b.delta or 0)) > 0.001 then
            if asc then return a.delta < b.delta else return a.delta > b.delta end
        end
        if math.abs(a.score - b.score) > 0.001 then
            return a.score > b.score
        end
        if a.price ~= b.price then
            return a.price < b.price
        end
        return (a.item.name or "") < (b.item.name or "")
    end)

    return out
end
