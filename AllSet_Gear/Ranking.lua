local G = AllSetCore

-- Jointly solve paired slots (11&12 Rings, 13&14 Trinkets, 15&16 Weapons)
-- Considers keeping currently equipped items (cost = 0) vs buying 1 or 2 AH upgrades!
local function SolveBestPair(leftCandidates, rightCandidates, eqLeft, eqRight, lockA, lockB)
    local function Pool(list, equipped)
        local out = {}
        if equipped then out[1] = { item = equipped, score = equipped.score or 0, isEq = true } end
        -- Keep a one-handed alternative even when many higher-ranked two-handers fill the shortlist.
        local hasOneHand = false
        for _, cand in ipairs(list) do
            if not cand.alreadyUnique and (#out < 26 or (not hasOneHand and not cand.item.twoHand)) then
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

    local function Conflicts(itemA, itemB)
        if not itemA or not itemB then return false end
        if itemA.twoHand or itemB.twoHand then return true end
        if itemA.group and itemA.group == itemB.group then return true end
        return false
    end

    local function PairCost(candA, candB)
        local costA = (candA and not candA.isEq) and (candA.item.price or 0) or 0
        local costB = (candB and not candB.isEq) and (candB.item.price or 0) or 0
        if candA and candB and not candA.isEq and not candB.isEq and candA.item == candB.item then
            if not candA.item.second or ((AllSetDB.maxItemGold or 0) > 0 and candA.item.second > AllSetDB.maxItemGold * 10000) then return nil end
            costB = candA.item.second
        end
        return costA + costB
    end

    local function TryPair(candA, candB)
        if not candA and candB and eqLeft and eqLeft.twoHand then return end
        if (lockA and candA ~= lockA) or (lockB and candB ~= lockB) then return end
        local itemA = candA and candA.item or nil
        local itemB = candB and candB.item or nil
        if Conflicts(itemA, itemB) then return end
        local cost = PairCost(candA, candB)
        if not cost then return end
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

-- Build per-slot candidate wrapper rows, compute slot-normalized scores & % upgrades, and solve optimal outfit
function G.RankGear(keepCandidates)
    if not AllSetDB then return end
    local db = AllSetDB
    local gdb = G.GetCatalogDB()
    local spec = G.GetActiveGearSpec()
    local targetLevel = G.GetTargetLevel()
    local _, playerClass = UnitClass("player")
    local primaryOnly = db.primaryArmorOnly and true or false
    local hideLow = db.hideLowLevel and true or false
    local blueEpicOnly = db.blueEpicOnly and true or false
    local maxCopper = (tonumber(db.maxItemGold) or 0) * 10000

    local equipped = G.ReadEquippedGear(spec)
    local lowCutoff = math.max(1, targetLevel - 12)
    local armorFloor = 4 * math.max(1, math.min(60, targetLevel))

    -- Pass 1: Collect eligible items per slot and determine shared per-slot armorRef (identical scale for all items in slot!)
    local eligibleBySlot = {}
    local slotArmorRef = {}
    for s = 1, #G.slots do
        eligibleBySlot[s] = {}
        local eqArmor = (equipped[s] and equipped[s].stats and equipped[s].stats.ARMOR) or 0
        slotArmorRef[s] = math.max(eqArmor, armorFloor)
    end

    for _, item in pairs(gdb.items or {}) do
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
                    local list = eligibleBySlot[slotIndex]
                    list[#list + 1] = item
                    local arm = item.stats and item.stats.ARMOR
                    if type(arm) == "number" and arm > slotArmorRef[slotIndex] then
                        slotArmorRef[slotIndex] = arm
                    end
                end
            end
        end
    end

    -- Re-score equipped items under the finalized per-slot armorRef so base & candidates share one exact scale
    for s = 1, #G.slots do
        if equipped[s] then
            equipped[s].score = G.ScoreItemForSlot(equipped[s], spec, s, nil, slotArmorRef[s])
        end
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

    local rawSlotLists = {}
    local scoreFl = G.ScoreFloor(targetLevel)

    for slotIndex = 1, #G.slots do
        local outList = {}
        local aref = slotArmorRef[slotIndex]
        for _, item in ipairs(eligibleBySlot[slotIndex]) do
            local sc = G.ScoreItemForSlot(item, spec, slotIndex, nil, aref)
            if sc > 0 then
                local base = SlotBaseline(slotIndex, item)
                local delta = sc - base
                local isEmpty = (base <= 0)
                local pct = isEmpty and nil or G.ScorePct(delta, base, targetLevel)
                local sortPct = pct or G.ScorePct(sc, scoreFl, targetLevel) or 0
                local gold = math.max(0.01, item.price / 10000)
                local value = delta > 0 and (delta / gold) or 0

                local alreadyUnique = false
                if item.group then
                    for eqSlot, eqItem in pairs(equipped) do
                        if eqSlot ~= slotIndex and eqItem.group == item.group then
                            alreadyUnique = true
                            break
                        end
                    end
                end

                outList[#outList + 1] = {
                    item = item,
                    slotIndex = slotIndex,
                    score = sc,
                    baseScore = base,
                    delta = delta,
                    pct = pct,
                    sortPct = sortPct,
                    isEmptySlot = isEmpty,
                    value = value,
                    price = item.price,
                    reqLevel = item.reqLevel or 0,
                    alreadyUnique = alreadyUnique,
                }
            end
        end
        rawSlotLists[slotIndex] = outList
    end

    local function ByScoreDesc(a, b)
        if math.abs(a.score - b.score) > 0.001 then return a.score > b.score end
        if a.price ~= b.price then return a.price < b.price end
        return (a.item.name or "") < (b.item.name or "")
    end

    for s = 1, #G.slots do
        table.sort(rawSlotLists[s], ByScoreDesc)
    end

    -- Fix Slot 16 delta/pct when player wears a 2H weapon and there IS a good 1H mainhand available
    local best1H = nil
    for _, cand in ipairs(rawSlotLists[15]) do
        if not cand.item.twoHand and not cand.alreadyUnique then best1H = cand break end
    end
    if equipped[15] and not equipped[15].twoHand then
        if not best1H or equipped[15].score > best1H.score then
            best1H = { item = equipped[15], score = equipped[15].score }
        end
    end
    if equipped[15] and equipped[15].twoHand then
        local mhScore = best1H and best1H.score or 0
        if not best1H then rawSlotLists[16] = {} end
        for _, cand in ipairs(rawSlotLists[16]) do
            cand.delta = (mhScore + cand.score) - eqPairScore15
            cand.isEmptySlot = (eqPairScore15 <= 0)
            cand.pct = (eqPairScore15 > 0) and G.ScorePct(cand.delta, eqPairScore15, targetLevel) or nil
            cand.sortPct = cand.pct or G.ScorePct(cand.delta, scoreFl, targetLevel) or 0
            local gold = math.max(0.01, cand.price / 10000)
            cand.value = cand.delta > 0 and (cand.delta / gold) or 0
        end
    end

    G.lists = rawSlotLists
    G.RefreshGearPlan()
    if not keepCandidates and not (AllSetWindow and AllSetWindow:IsShown()) then
        G.lists = nil
    end
end

-- Rebuild just the outfit after a manual pick. The scan, eligibility checks and candidate
-- scores stay valid until equipment, filters, spec or auction data change.
function G.RefreshGearPlan()
    if not G.lists then return G.Rank() end
    local db, rawSlotLists = AllSetDB, G.lists
    local spec, targetLevel = G.GetActiveGearSpec(), G.GetTargetLevel()
    local equipped, slotArmorRef = G.equipped, G.slotArmorRef
    local eqPairScore15 = (equipped[15] and equipped[15].score or 0) + (equipped[16] and equipped[16].score or 0)
    -- Determine recommended upgrade per single slot (require strictly positive upgrade >= 1% or empty slot!)
    db.gearPicks = db.gearPicks or {}
    local picks = db.gearPicks[spec.key] or {}
    local locked = {}
    for slot, key in pairs(picks) do
        for _, cand in ipairs(rawSlotLists[slot] or {}) do
            if cand.item.key == key and not cand.alreadyUnique then locked[slot] = cand; break end
        end
    end
    local chosen, slotGain, slotPct, slotCost = {}, {}, {}, {}
    local pairChanges = {}
    local function IsMeaningfulUpgrade(delta, pct, isEmpty)
        if isEmpty then return delta > 0.05 end
        return delta > 0.05 and (pct == nil or pct >= 1)
    end

    for s = 1, #G.slots do
        if s < 11 or s == 17 then
            local top = locked[s]
            if not top then
                for _, cand in ipairs(rawSlotLists[s]) do
                    if not cand.alreadyUnique then top = cand; break end
                end
            end
            if top and (locked[s] or IsMeaningfulUpgrade(top.delta, top.pct, top.isEmptySlot)) then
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
        local pickA, pickB, pairGain, _ = SolveBestPair(
            rawSlotLists[leftSlot],
            rawSlotLists[rightSlot],
            equipped[leftSlot],
            equipped[rightSlot], locked[leftSlot], locked[rightSlot]
        )
        if not pairGain then
            pickA, pickB, pairGain = SolveBestPair(rawSlotLists[leftSlot], rawSlotLists[rightSlot],
                equipped[leftSlot], equipped[rightSlot], locked[leftSlot], nil)
        end

        local pairBase = (equipped[leftSlot] and equipped[leftSlot].score or 0) + (equipped[rightSlot] and equipped[rightSlot].score or 0)
        local pairPct = pairBase > 0 and G.ScorePct(pairGain, pairBase, targetLevel) or nil
        local upgraded = IsMeaningfulUpgrade(pairGain, pairPct, pairBase <= 0)
        if upgraded or locked[leftSlot] or locked[rightSlot] then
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

    if G.RankSupplies then G.RankSupplies() end
end

-- Apply user's active search text, `onlyUpgrades` filter, and column sorting to a candidate list
function G.GetFilteredCandidates(slotIndex, searchText)
    local db = AllSetDB or {}
    local query = strtrim(searchText or ""):lower()
    local function matches(item, slot)
        if query == "" then return true end
        for _, text in ipairs({item.name or "", G.slots[slot], G.GetItemSubtypeLabel(item) or ""}) do
            if text:lower():find(query, 1, true) then return true end
        end
        return false
    end

    local out = {}
    if slotIndex == 0 then
        for slot = 1, #G.slots do
            local rec = G.chosen and G.chosen[slot]
            local eq = G.equipped and G.equipped[slot]
            local pair = G.gearPairChanges and G.gearPairChanges[slot]
            local gain = (G.slotGain or {})[slot] or 0
            local pct = (G.slotPct or {})[slot]
            local upgraded = pair and pair.upgraded or (not pair and gain > 0.05 and (not pct or pct >= 1))
            local item = rec or eq
            if item and (not db.onlyUpgrades or (rec and upgraded)) and matches(item, slot) then
                if slot ~= 16 or rec or not (G.chosen[15] and G.chosen[15].twoHand) then
                    out[#out + 1] = { slotIndex = slot, item = item, retained = not rec, pair = pair,
                        score = rec and G.ScoreItemForSlot(rec, G.GetActiveGearSpec(), slot, nil, G.slotArmorRef[slot]) or eq.score,
                        price = (G.slotCost or {})[slot] or 0, delta = gain, pct = pct,
                        isEmptySlot = not eq, reqLevel = item.reqLevel }
                end
            end
        end
        return out
    end
    if not G.lists then G.Rank(true) end
    for _, cand in ipairs((G.lists or {})[slotIndex] or {}) do
        local pair = G.gearPairChanges and G.gearPairChanges[slotIndex]
        local jointPick = pair and pair.upgraded and cand.item == G.chosen[slotIndex]
        if not cand.alreadyUnique and (not db.onlyUpgrades or jointPick or
            (cand.delta > 0.05 and (cand.isEmptySlot or not cand.pct or cand.pct >= 1))) and matches(cand.item, slotIndex) then
            out[#out + 1] = cand
        end
    end

    local sortBy = db.sortBy or "delta"
    local asc = db.sortAsc and true or false

    table.sort(out, function(a, b)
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
