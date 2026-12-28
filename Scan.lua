local _, G = ...

local eventFrame = CreateFrame("Frame")
local generation = 0
local expectedRows = nil

-- Scan lifecycle phase:
--   nil         : idle
--   "waiting"   : C_AuctionHouse.ReplicateItems() sent, awaiting server REPLICATE_ITEM_LIST_UPDATE
--   "reading"   : reading replicate buffer / resolving deferred replicate links
--   "enriching" : resolving unique equipment tooltips & stats into catalog
local replicatePhase = nil
local lastReplicateTime = 0
local lastCapturedBufferAt = 0
local waitWatchdog = nil
local waitTicker = nil
local waitStartedAt = 0
local incScanActive = false
local incImport = 0

-- Scans can overlap. Order their results by when each one read the market,
-- not by which happens to finish or fail first.
local readOrder, publishedOrder = 0, 0
local fullOrder = nil
local lateQuick = nil -- quick result published while an older full scan is still resolving
local function NextRead()
    readOrder = readOrder + 1
    return readOrder
end

-- Refresh work postponed until the window opens, combat ends or a scan finishes.
local prepDirty, gearDirty, catalogDirty, specDirty, refreshScheduled
local SchedulePrepRefresh

G.scanInProgress = false
G.scanProgress = 0
G.message = nil

-- Fast O(1) lookup from Blizzard INVTYPE_* string to G.locations key (avoids 490k gsub allocations)
local INVTYPE_TO_LOC = {}
if G.locations then
    for loc in pairs(G.locations) do
        INVTYPE_TO_LOC["INVTYPE_" .. loc] = loc
    end
end

-- Visit 1..total without holding a frame. The first slice runs immediately,
-- the rest on following frames, and work stops once alive() returns false.
local READ_SLICE = { rows = 4000, ms = 8, check = 128 }
local LINK_SLICE = { rows = 1000, ms = 8, check = 32 }
local ENRICH_SLICE = { rows = 120, ms = 7, check = 16 }
local function RunSliced(total, limit, alive, visit, onSlice, onDone)
    local clockFn = debugprofilestop
    local index = 1
    local function slice()
        if not alive() then return end
        local startMs = clockFn and clockFn()
        local processed = 0
        while index <= total do
            visit(index)
            index = index + 1
            processed = processed + 1
            if processed >= limit.rows then break end
            if startMs and processed % limit.check == 0 and (clockFn() - startMs) >= limit.ms then break end
        end
        if onSlice and total > 0 then onSlice((index - 1) / total) end
        if index <= total then C_Timer.After(0, slice) else onDone() end
    end
    slice()
end

local lastUiRefreshAt = 0
local lastShownMsg = nil
local lastShownPct = -1

local function SetStatus(msg, progress, force)
    G.message = msg
    if progress ~= nil then
        if G.scanInProgress and progress > 0 then
            G.scanProgress = math.max(G.scanProgress or 0, math.min(0.99, progress))
        else
            G.scanProgress = progress
        end
    end

    local now = GetTime and GetTime() or 0
    local curPct = math.floor((G.scanProgress or 0) * 100)
    if force
        or not G.scanInProgress
        or ((curPct ~= lastShownPct or msg ~= lastShownMsg) and (now - lastUiRefreshAt) >= 0.10)
    then
        lastShownPct = curPct
        lastShownMsg = msg
        lastUiRefreshAt = now
        -- Progress has no new price snapshot. Completion and cancellation
        -- still publish all changes through the normal refresh path.
        if G.scanInProgress and G.RefreshScanStatus then G.RefreshScanStatus()
        elseif G.RefreshUI then G.RefreshUI() end
    end
    -- A cancelled or failed scan never publishes, so release postponed work here.
    if not G.scanInProgress and prepDirty then SchedulePrepRefresh() end
end

-- Rank and republish after the auction catalog itself changed.
local function PublishCatalog()
    prepDirty, gearDirty, catalogDirty = true, true, true
    G.FlushPendingPrep()
end

local function CancelWaitWatchdog()
    if waitWatchdog and waitWatchdog.Cancel then
        waitWatchdog:Cancel()
    end
    waitWatchdog = nil
    if waitTicker and waitTicker.Cancel then
        waitTicker:Cancel()
    end
    waitTicker = nil
    waitStartedAt = 0
end

local function RecordBrowsePrice(browsePrices, itemID, unitPrice, qty)
    if not itemID or itemID <= 0 or not unitPrice or unitPrice <= 0 then return end
    local cur = browsePrices[itemID]
    if not cur then
        local nm = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)) or nil
        browsePrices[itemID] = {
            id = itemID,
            name = nm,
            baseName = nm,
            price = unitPrice,
            qty = qty or 1,
        }
    else
        cur.qty = (cur.qty or 0) + (qty or 1)
        if unitPrice < cur.price then
            cur.price = unitPrice
        end
    end
end

-- Localized class names -> English class tokens for tooltip class restriction parsing
local CLASS_LOOKUP = {}
local function BuildClassLookup()
    if next(CLASS_LOOKUP) then return end
    if LOCALIZED_CLASS_NAMES_MALE then
        for token, loc in pairs(LOCALIZED_CLASS_NAMES_MALE) do
            CLASS_LOOKUP[loc] = token
        end
    end
    if LOCALIZED_CLASS_NAMES_FEMALE then
        for token, loc in pairs(LOCALIZED_CLASS_NAMES_FEMALE) do
            CLASS_LOOKUP[loc] = token
        end
    end
    local fallback = {
        ["战士"] = "WARRIOR", ["圣骑士"] = "PALADIN", ["猎人"] = "HUNTER",
        ["潜行者"] = "ROGUE", ["盗贼"] = "ROGUE", ["牧师"] = "PRIEST",
        ["萨满祭司"] = "SHAMAN", ["法师"] = "MAGE", ["术士"] = "WARLOCK",
        ["德鲁伊"] = "DRUID",
    }
    for loc, token in pairs(fallback) do
        if not CLASS_LOOKUP[loc] then CLASS_LOOKUP[loc] = token end
    end
end

local CLASS_LINE_PREFIXES = { "职业：", "职业:", "Classes:" }

-- Parse tooltip lines via C_TooltipInfo for exact scaled Required Level & Class Restrictions
function G.InspectTooltipMeta(link)
    if not link then return nil, nil end
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil, nil end

    BuildClassLookup()
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil, nil
    end

    local reqLv = nil
    local classes = nil
    for i = 2, #data.lines do
        local ln = data.lines[i]
        local txt = type(ln) == "table" and ln.leftText or nil
        if type(txt) == "string" and txt ~= "" then
            if not reqLv then
                local lv = txt:match("需要等级%s*(%d+)") or txt:match("要求等级%s*(%d+)") or txt:match("Requires Level%s*(%d+)")
                if lv then reqLv = tonumber(lv) end
            end
            if not classes and G.StartsWithAny(txt, CLASS_LINE_PREFIXES) then
                local allowed = {}
                local any = false
                for locName, token in pairs(CLASS_LOOKUP) do
                    if txt:find(locName, 1, true) then
                        allowed[token] = true
                        any = true
                    end
                end
                if any then classes = allowed end
            end
        end
    end

    return reqLv, classes
end

-- Merge two price observations (maintaining lowest unit price and second-lowest unit price)
local function MergeOfferPrices(target, unitPrice, secondPrice, qty)
    qty = tonumber(qty) or 1
    if qty < 1 then return end
    target.qty = (target.qty or 0) + qty

    local function pushPrice(p)
        if not p or p <= 0 then return end
        if not target.price or p < target.price then
            target.second = target.price
            target.price = p
        elseif not target.second or p < target.second then
            target.second = p
        end
    end

    pushPrice(unitPrice)
    if qty >= 2 then
        pushPrice(secondPrice or unitPrice)
    end
end

local function RecordConsumablePrice(consumables, itemID, unitPrice, count)
    local sup = consumables[itemID]
    if not sup then
        consumables[itemID] = { price = unitPrice, qty = count }
    else
        sup.qty = sup.qty + count
        if unitPrice < sup.price then sup.price = unitPrice end
    end
end

local function RecordEquipmentOffer(rawOffers, link, itemID, loc, icon, classID, subClassID, level, levelType, unitPrice, count)
    local repReqLv = (levelType == "REQ_LEVEL_ABBR" and type(level) == "number" and level > 0) and level or nil
    local entry = rawOffers[link]
    if not entry then
        entry = {
            link = link,
            id = itemID,
            loc = loc,
            icon = icon,
            classID = classID,
            subClassID = subClassID,
            repReqLv = repReqLv,
            qty = 0,
        }
        rawOffers[link] = entry
    elseif repReqLv and (not entry.repReqLv or repReqLv > entry.repReqLv) then
        entry.repReqLv = repReqLv
    end

    MergeOfferPrices(entry, unitPrice, count >= 2 and unitPrice or nil, count)
end

-- Step 1 (for Auctionator EventBus rows): Collect raw auction rows grouped by link + tracked consumables
local function RecordRawRow(rawOffers, consumables, row, player, fullName)
    local info = row and (row.replicateInfo or row.auctionInfo)
    if not info or not info[3] or not info[10] then return false end
    local count, buyout, saleStatus = info[3], info[10], info[16]
    if count < 1 or buyout <= 0 or saleStatus == 1 then return true end
    if info[14] == player or info[15] == fullName then return true end

    local link = row.itemLink
    local rawID = info[17] or (link and tonumber(link:match("item:(%d+)")))
    if rawID and ((G.supplyByID and G.supplyByID[rawID]) or (G.prepTrackedItemIDs and G.prepTrackedItemIDs[rawID])) then
        RecordConsumablePrice(consumables, rawID, buyout / count, count)
        return true
    end

    local itemID, _, _, invType, icon, classID, subClassID = C_Item.GetItemInfoInstant(link or rawID or 0)
    if not invType then return false end
    if classID ~= 2 and classID ~= 4 then return true end

    local loc = INVTYPE_TO_LOC[invType] or invType:gsub("^INVTYPE_", "")
    if not G.locations[loc] then return true end
    if not link then return false end

    RecordEquipmentOffer(rawOffers, link, itemID, loc, icon, classID, subClassID, info[6], info[7], buyout / count, count)
    return true
end

-- Normalize item stats from C_Item.GetItemStats into clean canonical stat keys
function G.NormalizeStats(rawStats)
    if type(rawStats) ~= "table" then return nil end
    local out = {}
    local count = 0
    for key, val in pairs(rawStats) do
        if type(val) == "number" and val ~= 0 then
            local stat
            if key == "RESISTANCE0_NAME" then
                stat = "ARMOR"
            elseif key == "RESISTANCE2_NAME" then
                stat = "FIRE_RESISTANCE"
            elseif key == "RESISTANCE3_NAME" then
                stat = "NATURE_RESISTANCE"
            elseif key == "RESISTANCE4_NAME" then
                stat = "FROST_RESISTANCE"
            elseif key == "RESISTANCE5_NAME" then
                stat = "SHADOW_RESISTANCE"
            elseif key == "RESISTANCE6_NAME" then
                stat = "ARCANE_RESISTANCE"
            else
                stat = key:match("^ITEM_MOD_(.+)_SHORT$") or key:match("^ITEM_MOD_(.+)$") or key
            end
            if stat and (not out[stat] or val > out[stat]) then
                out[stat] = val
                count = count + 1
            end
        end
    end
    return count > 0 and out or nil
end

-- Fallback tooltip stat scanner for rare Equip-only items (e.g. trinkets like 神圣宝珠) where GetItemStats is empty
local tipStatsFallbackCache = {}
function G.ScanTooltipStatsFallback(link, equipped)
    if type(link) ~= "string" or link == "" then return nil end
    local cached = tipStatsFallbackCache[link]
    if cached ~= nil then return cached or nil end
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end

    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end

    local out = {}
    local function add(k, v)
        v = tonumber(v)
        if v and v > 0 then
            out[k] = (out[k] or 0) + v
        end
    end

    for i = 2, #data.lines do
        local ln = data.lines[i]
        local txt = type(ln) == "table" and ln.leftText or nil
        if type(txt) == "string" and txt ~= "" then
            local sp = txt:match("伤害和治疗效果，最多(%d+)") or txt:match("伤害和治疗效果,最多(%d+)")
                or txt:lower():match("damage and healing done.-up to (%d+)")
            if sp then
                add("SPELL_POWER", sp)
            else
                local hl = txt:match("治疗效果，最多(%d+)") or txt:match("治疗效果,最多(%d+)")
                    or txt:lower():match("healing done.-up to (%d+)")
                if hl then add("SPELL_HEALING_DONE", hl) end
            end

            local cr = txt:match("爆击的几率提高([%d%.]+)%%") or txt:match("暴击的几率提高([%d%.]+)%%")
                or txt:match("爆击几率提高([%d%.]+)%%") or txt:match("暴击几率提高([%d%.]+)%%")
                or txt:lower():match("critical strike.-by ([%d%.]+)%%")
            if cr then add("CRIT_RATING", tonumber(cr) * 14) end

            local ht = txt:match("击中.-几率提高([%d%.]+)%%") or txt:match("命中几率提高([%d%.]+)%%")
                or txt:lower():match("chance to hit.-by ([%d%.]+)%%") or txt:lower():match("hit with spells by ([%d%.]+)%%")
            if ht then add("HIT_RATING", tonumber(ht) * 10) end

            local hs = txt:match("施法速度提高([%d%.]+)%%") or txt:match("攻击速度提高([%d%.]+)%%")
                or txt:lower():match("haste by ([%d%.]+)%%")
            if hs then add("HASTE_RATING", tonumber(hs) * 10) end

            local mp5 = txt:match("每5秒恢复(%d+)点法力") or txt:lower():match("(%d+) mana per 5 sec")
            if mp5 then add("MANA_REGENERATION", mp5) end

            local hp5 = txt:match("每5秒恢复(%d+)点生命") or txt:lower():match("(%d+) health per 5 sec")
            if hp5 then add("HEALTH_REGEN", hp5) end

            local ap = txt:match("攻击强度提高(%d+)") or txt:match("%+(%d+)%s*攻击强度")
                or txt:lower():match("attack power by (%d+)")
            if ap then add("ATTACK_POWER", ap) end

            local def = txt:match("防御技能提高(%d+)") or txt:lower():match("defense skill by (%d+)")
            if def then add("DEFENSE_SKILL_RATING", def) end

            local dg = txt:match("躲闪.-几率提高([%d%.]+)%%") or txt:lower():match("dodge an attack by ([%d%.]+)%%")
            if dg then add("DODGE_RATING", tonumber(dg) * 12) end

            local pr = txt:match("招架.-几率提高([%d%.]+)%%") or txt:lower():match("parry an attack by ([%d%.]+)%%")
            if pr then add("PARRY_RATING", tonumber(pr) * 15) end

            local bk = txt:match("格挡几率提高([%d%.]+)%%") or txt:lower():match("block attacks.-by ([%d%.]+)%%")
            if bk then add("BLOCK_RATING", tonumber(bk) * 5) end

            local bv = txt:match("格挡值提高(%d+)") or txt:lower():match("block value.-by (%d+)")
            if bv then add("BLOCK_VALUE", bv) end
        end
    end

    local res = next(out) and out or false
    if equipped then tipStatsFallbackCache[link] = res end
    return res or nil
end

-- Resolve full item data (across ALL levels 1-60, never discarding higher-level items!)
local function ResolveOffer(entry, finalAttempt)
    local baseName, _, quality, ilvl, minLevel, _, _, _, _, icon, _, classID, subClassID, bindType = C_Item.GetItemInfo(entry.link)
    local id = entry.id or C_Item.GetItemInfoInstant(entry.link)
    if not baseName then
        if id then C_Item.RequestLoadItemDataByID(id) end
        return false
    end
    if bindType == 1 then return true end -- Bind on Pickup cannot be bought

    local rawStats = C_Item.GetItemStats(entry.link)
    if not rawStats and not finalAttempt then return false end

    local stats = G.NormalizeStats(rawStats)
    if (not stats or (G.IsStatlessArmor and G.IsStatlessArmor(stats))) and G.ScanTooltipStatsFallback then
        local tipStats = G.ScanTooltipStatsFallback(entry.link)
        if tipStats then
            stats = stats or {}
            for k, v in pairs(tipStats) do
                if not stats[k] or v > stats[k] then stats[k] = v end
            end
        end
    end
    -- Effect-only items (e.g. librams) can have a valid item link but no
    -- numeric attributes. Keep the listing for manual selection.

    local displayName = entry.link:match("|h%[(.-)%]|h")
    if not displayName or displayName == "" then
        displayName = (C_Item.GetItemNameByID and C_Item.GetItemNameByID(entry.link)) or baseName
    end

    local tipReqLv, allowedClasses = G.InspectTooltipMeta(entry.link)
    local reqLevel = tipReqLv or entry.repReqLv or minLevel or 0
    local detailedIlvl = (C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(entry.link)) or ilvl or 0

    local trueBaseName = (id and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or baseName
    entry.id = id
    entry.name = displayName
    entry.baseName = trueBaseName
    entry.quality = quality or 1
    entry.ilvl = detailedIlvl
    entry.reqLevel = reqLevel
    entry.icon = icon or entry.icon
    entry.classID = classID or entry.classID
    entry.subClassID = subClassID or entry.subClassID
    entry.stats = stats or {}
    entry.classes = allowedClasses
    entry.twoHand = (entry.loc == "2HWEAPON")
    entry.offWeapon = (entry.loc == "WEAPON" or entry.loc == "WEAPONOFFHAND")

    local uniqueFn = C_Item.GetItemUniquenessByID or C_Item.GetItemUniqueness or GetItemUniqueness
    if uniqueFn and id then
        local only, category, limit, group = uniqueFn(id)
        if category and (limit or 1) == 1 then
            entry.group = "cat:" .. tostring(group or category)
        elseif only then
            entry.group = "item:" .. tostring(id)
        end
    end

    entry.resolved = true
    return true
end

-- Merge resolved entries into canonical deduplicated items (collapsing drop-modifier duplicates!)
local function MergeIntoCatalog(catalog, entry)
    local canonKey = ("%d:%s:%d"):format(entry.id or 0, entry.name or "", entry.reqLevel or 0)
    local item = catalog[canonKey]
    if not item then
        item = G.NewAuctionGearItem(entry, canonKey, nil, 0)
        catalog[canonKey] = item
    elseif entry.price and (not item.price or entry.price < item.price) then
        item.link = entry.link
    end
    MergeOfferPrices(item, entry.price, entry.second, entry.qty)
end

-- Shared time-budgeted enrichment & snapshot persistence (safe even if AH closes mid-enrichment)
local function EnrichRawOffers(token, order, rawOffers, consumables, scannedAt, totalRows, baseMissing, browsePrices)
    if token ~= generation then return end
    replicatePhase = "enriching"

    local catalog = {}
    local function alive() return token == generation end

    local function Publish(unresolved)
        -- Only scan results belong to a scan. The same account table also
        -- holds the theme, custom raid packs and other player choices.
        AllSetGlobalDB = AllSetGlobalDB or {}
        local gdb = AllSetGlobalDB
        gdb.version = G.catalogVersion
        gdb.items = catalog
        gdb.consumables = consumables
        if browsePrices and next(browsePrices) then gdb.browsePrices = browsePrices end
        gdb.scanned = scannedAt
        gdb.fullGearScannedAt = scannedAt
        gdb.gearVerifiedAt = scannedAt
        gdb.consumablesScannedAt = scannedAt
        gdb.browseScannedAt = scannedAt
        gdb.lastReplicateAt = math.max(lastReplicateTime or 0, tonumber(gdb.lastReplicateAt) or 0, scannedAt)
        gdb.missing = (baseMissing or 0) + unresolved
        gdb.rawCount = totalRows
        publishedOrder = math.max(publishedOrder, order)
        -- Keep the complete gear catalog, but put newer quick prices back on top.
        if lateQuick and lateQuick.order > order then lateQuick.apply() end
        lateQuick = nil

        replicatePhase = nil
        incScanActive = false
        G.scanInProgress = false
        G.scanProgress = 0
        PublishCatalog()
        SetStatus(nil, 0, true)
    end

    local function EnrichPass(attempt)
        if not alive() then return end
        local queue = {}
        for _, offer in pairs(rawOffers) do
            queue[#queue + 1] = offer
        end
        RunSliced(#queue, ENRICH_SLICE, alive, function(i)
            local offer = queue[i]
            if ResolveOffer(offer, attempt >= 4) then
                if offer.resolved then
                    MergeIntoCatalog(catalog, offer)
                end
                rawOffers[offer.link] = nil
            end
        end, function(done)
            local pct = 0.60 + 0.39 * done
            SetStatus(("解析装备 %d%%"):format(math.floor(pct * 100)), pct, false)
        end, function()
            local unresolved = 0
            for _ in pairs(rawOffers) do unresolved = unresolved + 1 end
            if unresolved > 0 and attempt < 4 then
                C_Timer.After(0.45, function() EnrichPass(attempt + 1) end)
            else
                Publish(unresolved)
            end
        end)
    end

    SetStatus("解析装备 60%", 0.60, true)
    EnrichPass(0)
end

local function ImportScanRows(rows)
    if type(rows) ~= "table" then
        replicatePhase = nil
        G.scanInProgress = false
        SetStatus("未收到拍卖明细", 0, true)
        return
    end

    CancelWaitWatchdog()
    generation = generation + 1
    local token = generation
    local order = fullOrder or NextRead()
    fullOrder = nil
    replicatePhase = "reading"
    lastCapturedBufferAt = time()

    local player = UnitName("player")
    local fullName = player and GetNormalizedRealmName() and (player .. "-" .. GetNormalizedRealmName()) or player
    local rawOffers, consumables, browsePrices = {}, {}, {}
    local totalRows = #rows
    local missing = math.max(0, (expectedRows or totalRows) - totalRows)
    local scannedAt = time()

    local function ReadRow(index)
        local r = rows[index]
        if not RecordRawRow(rawOffers, consumables, r, player, fullName) then
            missing = missing + 1
        elseif type(r) == "table" and type(r.replicateInfo) == "table" then
            local info = r.replicateInfo
            local rid = tonumber(info[17])
            local cnt = tonumber(info[3]) or 0
            local bo = tonumber(info[10]) or 0
            if rid and rid > 0 and cnt >= 1 and bo > 0 then
                local _, _, _, invType, _, cID = C_Item.GetItemInfoInstant(rid)
                if (cID == 2 or cID == 4) and invType and INVTYPE_TO_LOC[invType] then
                    RecordBrowsePrice(browsePrices, rid, bo / cnt, cnt)
                end
            end
        end
    end

    G.scanInProgress = true
    SetStatus("归并拍卖 45%", 0.45, true)
    RunSliced(totalRows, READ_SLICE, function() return token == generation end, ReadRow, function(done)
        local pct = 0.45 + 0.15 * done
        SetStatus(("归并拍卖 %d%%"):format(math.floor(pct * 100)), pct, false)
    end, function()
        EnrichRawOffers(token, order, rawOffers, consumables, scannedAt, totalRows, missing, browsePrices)
    end)
end

-- Seamlessly migrate legacy per-character AllSetDB.items into AllSetGlobalDB
local function MigrateLegacyItemsIfNeeded()
    local gdb = AllSetGlobalDB
    local cdb = AllSetDB
    if not cdb or type(cdb.items) ~= "table" or not next(cdb.items) then return end

    if gdb.items and next(gdb.items) and (gdb.scanned or 0) >= (cdb.scanned or 0) then
        cdb.items = nil
        return
    end

    local legacyList = {}
    for link, old in pairs(cdb.items) do
        if type(old) == "table" and (old.link or type(link) == "string") then
            local itemLink = old.link or link
            local itemID, _, _, invType, icon, classID, subClassID = C_Item.GetItemInfoInstant(itemLink)
            if itemID and (classID == 2 or classID == 4) then
                local loc = old.loc or (invType and (INVTYPE_TO_LOC[invType] or invType:gsub("^INVTYPE_", "")))
                if loc and G.locations[loc] then
                    legacyList[#legacyList + 1] = {
                        link = itemLink,
                        id = itemID,
                        loc = loc,
                        icon = icon,
                        classID = classID,
                        subClassID = subClassID,
                        repReqLv = old.requiredLevel,
                        price = old.price,
                        second = old.second,
                        qty = old.qty or 1,
                        oldStats = old.stats,
                    }
                end
            end
        end
    end

    if #legacyList == 0 then
        cdb.items = nil
        return
    end

    local migratedScanned = cdb.scanned or time()
    local migratedMissing = cdb.missing or 0
    local catalog = {}
    local idx = 1
    local retries = 0

    local function StepMigrate()
        local stop = math.min(idx + 79, #legacyList)
        for i = idx, stop do
            local entry = legacyList[i]
            if not entry.done then
                if ResolveOffer(entry) then
                    entry.done = true
                    if entry.resolved then
                        MergeIntoCatalog(catalog, entry)
                    end
                elseif entry.oldStats and retries >= 2 then
                    local stats = G.NormalizeStats(entry.oldStats)
                    if stats then
                        local disp = entry.link:match("|h%[(.-)%]|h") or ("物品#" .. tostring(entry.id))
                        entry.name = disp
                        entry.baseName = disp:gsub("^.-之", "")
                        entry.quality = entry.link:match("|cnIQ(%d):") and tonumber(entry.link:match("|cnIQ(%d):")) or 2
                        entry.ilvl = 0
                        entry.reqLevel = entry.repReqLv or 0
                        entry.stats = stats
                        entry.twoHand = (entry.loc == "2HWEAPON")
                        entry.offWeapon = (entry.loc == "WEAPON" or entry.loc == "WEAPONOFFHAND")
                        MergeIntoCatalog(catalog, entry)
                    end
                    entry.done = true
                end
            end
        end
        idx = stop + 1
        if idx <= #legacyList then
            C_Timer.After(0, StepMigrate)
            return
        end

        local pending = 0
        for i = 1, #legacyList do
            if not legacyList[i].done then pending = pending + 1 end
        end
        if pending > 0 and retries < 6 then
            retries = retries + 1
            idx = 1
            C_Timer.After(0.5, StepMigrate)
            return
        end

        gdb.version = G.catalogVersion
        gdb.items = catalog
        gdb.scanned = migratedScanned
        gdb.missing = migratedMissing
        gdb.rawCount = #legacyList
        -- These described the older account catalog that was just replaced.
        gdb.fullGearScannedAt, gdb.gearVerifiedAt = nil, nil
        cdb.items = nil

        if G.Rank then G.Rank() end
        if G.RefreshPrepData then G.RefreshPrepData() end
        SetStatus(nil, 0, true)
    end

    SetStatus("升级扫描缓存…", 0.5, true)
    StepMigrate()
end

-------------------------------------------------------------------------------
-- Replicate Scan Coordination, Cooldown Tracking & Zero-Allocation Reader
-------------------------------------------------------------------------------
local CaptureNativeReplicateScan

local function GetLatestReplicateTimestamp()
    local gdb = AllSetGlobalDB
    local persisted = gdb and tonumber(gdb.lastReplicateAt) or 0
    local scanRef = Auctionator and Auctionator.State and Auctionator.State.FullScanFrameRef
    local auLast = scanRef and scanRef.state and tonumber(scanRef.state.TimeOfLastReplicateScan) or 0
    local dfLast = 0
    local gns = _G.DF_NS
    local dfScanner = type(gns) == "table" and gns.ProfAuctionScanner or nil
    if type(dfScanner) == "table" and type(dfScanner.CooldownInfo) == "function" then
        local ok, info = pcall(dfScanner.CooldownInfo)
        if ok and type(info) == "table" then
            if type(info.lastAt) == "number" and info.lastAt > dfLast then
                dfLast = info.lastAt
            elseif type(info.left) == "number" and info.left > 0 then
                dfLast = math.max(dfLast, time() - (900 - info.left))
            end
        end
    end
    return math.max(lastReplicateTime or 0, persisted, auLast, dfLast)
end

local function HasUnreadReplicateBuffer(latestTs)
    if G.scanInProgress or replicatePhase ~= nil then return false end
    local ahOpen = (AuctionHouseFrame and AuctionHouseFrame:IsShown())
    if not ahOpen or not (C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems) then
        return false
    end
    local ok, count = pcall(C_AuctionHouse.GetNumReplicateItems)
    if not ok or type(count) ~= "number" or count <= 0 then
        return false
    end
    if lastCapturedBufferAt > 0 and (time() - lastCapturedBufferAt) < 840 then
        return false
    end
    local gdb = G.GetCatalogDB()
    local scannedAt = gdb and tonumber(gdb.scanned) or 0
    if scannedAt <= 0 then
        return true
    end
    if latestTs and latestTs > 0 and scannedAt + 2 < latestTs then
        return true
    end
    return false
end

local function CleanBrowseItemName(rawName)
    if type(rawName) ~= "string" or rawName == "" then return nil end
    local s = rawName:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("%s*%(%d+%)%s*$", "")
    s = s:match("^%s*(.-)%s*$")
    return (s and s ~= "") and s or nil
end

local function GetCachedBrowseItemName(itemKey)
    if type(itemKey) ~= "table" then return nil end
    local loader = Auctionator and Auctionator.AH and Auctionator.AH.Internals and Auctionator.AH.Internals.itemKeyLoader
    if loader and loader.cache and Auctionator.Utilities and Auctionator.Utilities.ItemKeyString then
        local okKey, ks = pcall(Auctionator.Utilities.ItemKeyString, itemKey)
        local cached = okKey and ks and loader.cache[ks]
        if cached and cached.itemName and cached.itemName ~= "" then
            return CleanBrowseItemName(cached.itemName)
        end
    end
    if C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo then
        local okInfo, info = pcall(C_AuctionHouse.GetItemKeyInfo, itemKey)
        if okInfo and type(info) == "table" and info.itemName and info.itemName ~= "" then
            return CleanBrowseItemName(info.itemName)
        end
    end
    return nil
end

-- A browse scan has prices but no auction links. Only reconstruct an offer
-- when a single unsuffixed key agrees with the client's base item data.
local function AddBrowseGear(db, prices, live)
    if not G.IsModuleEnabled("gear") then return end
    local queue = {}
    for id, rec in pairs(live) do
        if rec.totalCount == 1 and rec.fixedKey and not rec.inCatalog then
            queue[#queue + 1] = id
        end
    end
    if #queue == 0 then return end
    local index, pass, added = 1, 0, 0
    local items = db.items
    local retry = {}
    local function step()
        if AllSetGlobalDB ~= db or db.items ~= items or db.browsePrices ~= prices
            or not G.IsModuleEnabled("gear") then return end
        local start = debugprofilestop and debugprofilestop()
        for _ = 1, 32 do
            local id = queue[index]
            if not id then break end
            index = index + 1
            local rec = live[id]
            local name, link = C_Item.GetItemInfo(id)
            local liveName = rec.fixedName or GetCachedBrowseItemName(rec.fixedKey)
            if not name or not link or not liveName then
                if pass == 0 and not name then C_Item.RequestLoadItemDataByID(id) end
                retry[#retry + 1] = id
            elseif name == liveName and prices[id] then
                local level = tonumber(rec.fixedKey.itemLevel) or 0
                local _, _, _, inv, icon, class, sub = C_Item.GetItemInfoInstant(link)
                local entry = {id=id, link=link, loc=INVTYPE_TO_LOC[inv], icon=icon, classID=class,
                    subClassID=sub, price=rec.minPrice, qty=rec.qty}
                if entry.loc and not ResolveOffer(entry, pass >= 3) then
                    retry[#retry + 1] = id
                elseif entry.resolved and entry.name == name and (level == 0 or entry.ilvl == level) then
                    -- Browse gives us the minimum, not the price of a second copy.
                    local key = ("%d:%s:%d"):format(id, name, entry.reqLevel)
                    db.items[key] = G.NewAuctionGearItem(entry, key, entry.price, entry.qty)
                    added = added + 1
                end
            end
            if start and debugprofilestop() - start >= 3 then break end
        end
        if index <= #queue then
            C_Timer.After(0, step)
        elseif #retry > 0 and pass < 3 then
            queue, retry, index, pass = retry, {}, 1, pass + 1
            C_Timer.After(0.4, step)
        elseif added > 0 then
            G.Rank()
            if G.RefreshUI then G.RefreshUI() end
        end
    end
    C_Timer.After(0, step)
end

local function ImportIncrementalScan(rawScan)
    if type(rawScan) ~= "table" then
        incScanActive = false
        if replicatePhase == nil then
            G.scanInProgress = false
            G.scanProgress = 0
            SetStatus(nil, 0, true)
        end
        return
    end

    incImport = incImport + 1
    local import, order = incImport, NextRead()

    -- Cancel any stuck waiting watchdog when Auctionator's fast scan completes cleanly!
    if replicatePhase == "waiting" then
        CancelWaitWatchdog()
        replicatePhase = nil
    end
    incScanActive = false

    local now = time()
    local supplyByID = G.supplyByID
    local prepTracked = G.prepTrackedItemIDs
    local getItemInstant = C_Item.GetItemInfoInstant

    local consumables = {}
    local browsePrices = {}
    local liveEquipByID = {}
    local liveEquipByExact = {}
    local consCount, equipCount = 0, 0
    local equipRowsTotal, equipRowsNamed = 0, 0

    local function ReadRow(i)
        local res = rawScan[i]
        local key = type(res) == "table" and res.itemKey or nil
        local itemID = key and tonumber(key.itemID) or 0
        local price = type(res) == "table" and tonumber(res.minPrice) or 0
        local qty = type(res) == "table" and tonumber(res.totalQuantity) or 0
        if itemID > 0 and price > 0 and qty > 0 then
            if (supplyByID and supplyByID[itemID]) or (prepTracked and prepTracked[itemID]) then
                RecordConsumablePrice(consumables, itemID, price, qty)
                consCount = consCount + 1
            else
                local _, _, _, invType, _, classID = getItemInstant(itemID)
                if (classID == 2 or classID == 4) and invType and INVTYPE_TO_LOC[invType] then
                    RecordBrowsePrice(browsePrices, itemID, price, qty)
                    equipCount = equipCount + 1
                    equipRowsTotal = equipRowsTotal + 1

                    local idRec = liveEquipByID[itemID]
                    if not idRec then
                        idRec = { minPrice = price, qty = qty, allNamed = true, namedCount = 0, totalCount = 1 }
                        liveEquipByID[itemID] = idRec
                    else
                        idRec.qty = idRec.qty + qty
                        idRec.totalCount = idRec.totalCount + 1
                        if price < idRec.minPrice then idRec.minPrice = price end
                    end

                    local liveName = GetCachedBrowseItemName(key)
                    if (key.itemSuffix or 0) == 0 then
                        idRec.fixedKey, idRec.fixedName = key, liveName
                    end
                    if liveName then
                        equipRowsNamed = equipRowsNamed + 1
                        idRec.namedCount = idRec.namedCount + 1
                        local exactKey = tostring(itemID) .. ":" .. liveName
                        local curExact = liveEquipByExact[exactKey]
                        if not curExact then
                            liveEquipByExact[exactKey] = { price = price, qty = qty }
                        else
                            curExact.qty = curExact.qty + qty
                            if price < curExact.price then curExact.price = price end
                        end
                    else
                        idRec.allNamed = false
                    end
                end
            end
        end
    end

    local canPrune
    local updatedGear, prunedGear = 0, 0
    local function Apply()
        local gdb = AllSetGlobalDB
        if type(gdb) ~= "table" then
            gdb = { version = G.catalogVersion }
            AllSetGlobalDB = gdb
        end
        gdb.items = gdb.items or {}

        -- Reconcile existing equipment catalog against live AH browse results:
        -- 1) Update live prices & stock for BOTH fixed-stat and random-suffix items still on the AH.
        -- 2) Prune sold-out / expired items whenever this was a complete browse scan with reliable item-key names.
        canPrune = (#rawScan >= 100 and equipRowsTotal > 0 and (equipRowsNamed / equipRowsTotal) >= 0.85)
        updatedGear, prunedGear = 0, 0
        local toPrune = {}

        for _, idRec in pairs(liveEquipByID) do idRec.inCatalog = nil end
        for k, item in pairs(gdb.items) do
            if type(item) == "table" and item.id then
                local idRec = liveEquipByID[item.id]
                local exactKey = item.name and (tostring(item.id) .. ":" .. item.name) or nil
                local exact = exactKey and liveEquipByExact[exactKey] or nil
                if idRec and (exact or not canPrune or not idRec.allNamed) then idRec.inCatalog = true end
                if exact then
                    item.price = exact.price
                    item.qty = exact.qty
                    if exact.qty <= 1 then
                        item.second = nil
                    end
                    updatedGear = updatedGear + 1
                elseif canPrune then
                    if not idRec then
                        -- Entire itemID has zero active auctions right now
                        toPrune[#toPrune + 1] = k
                    elseif idRec.allNamed and idRec.namedCount > 0 then
                        -- Every live listing for this itemID resolved its exact suffixed name, and none matched item.name
                        toPrune[#toPrune + 1] = k
                    end
                end
            end
        end

        for i = 1, #toPrune do
            gdb.items[toPrune[i]] = nil
            prunedGear = prunedGear + 1
        end

        gdb.consumables = consumables
        gdb.consumablesScannedAt = now
        gdb.browsePrices = browsePrices
        gdb.browseScannedAt = now
        AddBrowseGear(gdb, browsePrices, liveEquipByID)
        if canPrune then
            gdb.gearVerifiedAt = now
        end
        gdb.scanned = math.max(gdb.scanned or 0, now)
        publishedOrder = math.max(publishedOrder, order)
    end

    local function Finish()
        Apply()
        if replicatePhase == "reading" or replicatePhase == "enriching" then
            lateQuick = { order = order, apply = Apply }
        end
        -- Another scan may have started while these rows were being read.
        local idle = replicatePhase == nil and not incScanActive
        if idle then
            G.scanInProgress = false
            G.scanProgress = 0
        end
        PublishCatalog()
        if idle then SetStatus(nil, 0, true) end
        if G.Toast then
            if prunedGear > 0 then
                G.Toast(("已同步快速全扫：更新 %d 项补给，刷新 %d 件装备价，清理 %d 件已售出/下架装备"):format(consCount, updatedGear, prunedGear), "ok")
            else
                G.Toast(("已同步快速全扫：更新 %d 项材料补给，刷新 %d 件装备/幻化价"):format(consCount, equipCount), "ok")
            end
        end
    end

    RunSliced(#rawScan, READ_SLICE, function() return import == incImport and order > publishedOrder end, ReadRow, nil, Finish)
end

-- Native replication can refresh the gear catalog independently. Shopping
-- and bulk searches still use the separate Auctionator capability check.
function G.GetAuctionScanBlock()
    if AllSetDB and AllSetDB.auctionSearchEnabled == false then
        return "拍卖行功能已关闭，可在「设置」重新开启。"
    end
    if C_AuctionHouse and C_AuctionHouse.ReplicateItems and C_AuctionHouse.GetNumReplicateItems
        and C_AuctionHouse.GetReplicateItemInfo and C_AuctionHouse.GetReplicateItemLink then return end
    return G.GetAuctionFeatureBlock()
end

local hookedAH = nil
local function OnReplicateItemsRequested()
    if G.GetAuctionScanBlock() then return end
    local now = time()
    lastReplicateTime = now
    if AllSetGlobalDB then
        AllSetGlobalDB.lastReplicateAt = now
    end

    local scanRef = Auctionator and Auctionator.State and Auctionator.State.FullScanFrameRef
    if scanRef and scanRef.inProgress then
        -- Auctionator's FullScanFrameMixin is driving this scan and will emit ScanProgress/ScanComplete
        return
    end

    CancelWaitWatchdog()
    generation = generation + 1
    local token = generation
    replicatePhase = "waiting"
    waitStartedAt = now
    G.scanInProgress = true
    G.scanProgress = 0.05
    SetStatus("等待服务器响应 0s（高峰约30-120s，可点右上取消）", 0.05, true)

    if C_Timer and C_Timer.NewTicker then
        waitTicker = C_Timer.NewTicker(1, function()
            if token ~= generation or replicatePhase ~= "waiting" then
                CancelWaitWatchdog()
                return
            end
            local elapsed = math.max(1, time() - (waitStartedAt or now))
            local pct = math.min(0.18, 0.05 + elapsed * 0.0015)
            SetStatus(("等待服务器响应 %ds"):format(elapsed), pct, true)
        end)
    end

    if C_Timer and C_Timer.NewTimer then
        waitWatchdog = C_Timer.NewTimer(180, function()
            if token ~= generation or replicatePhase ~= "waiting" then return end
            CancelWaitWatchdog()
            local ok, count = pcall(C_AuctionHouse.GetNumReplicateItems)
            if ok and type(count) == "number" and count > 0 then
                CaptureNativeReplicateScan()
                return
            end
            replicatePhase = nil
            G.scanInProgress = false
            G.scanProgress = 0
            SetStatus("全量明细请求超时，请稍后重试", 0, true)
        end)
    end
end

local function EnsureReplicateHook()
    if not (C_AuctionHouse and type(C_AuctionHouse.ReplicateItems) == "function") then return end
    if hookedAH == C_AuctionHouse then return end
    local ok = pcall(hooksecurefunc, C_AuctionHouse, "ReplicateItems", OnReplicateItemsRequested)
    if ok then
        hookedAH = C_AuctionHouse
    end
end

EnsureReplicateHook()

-- High-throughput, zero-table-allocation reader for 490,000+ replicate rows
CaptureNativeReplicateScan = function()
    if not (C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems) then return false end
    local scanRef = Auctionator and Auctionator.State and Auctionator.State.FullScanFrameRef
    if scanRef and scanRef.inProgress then
        return false
    end

    local okNum, total = pcall(C_AuctionHouse.GetNumReplicateItems)
    if not okNum or type(total) ~= "number" or total <= 0 then
        if replicatePhase == "waiting" then
            replicatePhase = nil
            G.scanInProgress = false
            G.scanProgress = 0
            SetStatus("未收到拍卖数据", 0, true)
        end
        return false
    end

    CancelWaitWatchdog()
    local now = time()
    lastCapturedBufferAt = now
    if lastReplicateTime < now - 900 then
        lastReplicateTime = now
    end
    if AllSetGlobalDB then
        AllSetGlobalDB.lastReplicateAt = math.max(AllSetGlobalDB.lastReplicateAt or 0, lastReplicateTime)
    end

    generation = generation + 1
    local token = generation
    local order = NextRead()
    lateQuick = nil
    expectedRows = total
    replicatePhase = "reading"
    G.scanInProgress = true
    G.scanProgress = 0.08
    SetStatus("读取拍卖行 8%", 0.08, true)

    local getReplicateInfo = C_AuctionHouse.GetReplicateItemInfo
    local getReplicateLink = C_AuctionHouse.GetReplicateItemLink
    local getItemInstant = C_Item.GetItemInfoInstant
    local requestLoadByID = C_Item.RequestLoadItemDataByID
    local supplyByID = G.supplyByID
    local prepTracked = G.prepTrackedItemIDs
    local function alive() return token == generation end

    local player = UnitName("player")
    local fullName = player and GetNormalizedRealmName() and (player .. "-" .. GetNormalizedRealmName()) or player

    local rawOffers = {}
    local consumables = {}
    local browsePrices = {}
    local deferred = {}
    local requestedIDs = {}

    local function ResolveDeferredPass(passNum)
        local stillDeferred, requested = {}, {}
        RunSliced(#deferred, LINK_SLICE, alive, function(d)
            local rIdx = deferred[d]
            local link = getReplicateLink(rIdx)
            local _, _, count, _, _, level, levelType, _, _, buyout, _, _, _, _, _, saleStatus, itemID = getReplicateInfo(rIdx)
            if link and itemID and itemID > 0 and count and count >= 1 and buyout and buyout > 0 and saleStatus ~= 1 then
                local _, _, _, invType, icon, classID, subClassID = getItemInstant(itemID)
                local loc = invType and INVTYPE_TO_LOC[invType] or nil
                if loc then
                    RecordEquipmentOffer(rawOffers, link, itemID, loc, icon, classID, subClassID, level, levelType, buyout / count, count)
                    -- The initial read already counted this listing before waiting for its link.
                end
            elseif itemID and itemID > 0 then
                stillDeferred[#stillDeferred + 1] = rIdx
                if not requested[itemID] then
                    requested[itemID] = true
                    requestLoadByID(itemID)
                end
            end
        end, nil, function()
            deferred = stillDeferred
            if #deferred > 0 and passNum < 3 then
                local pct = 0.56 + passNum * 0.01
                SetStatus(("补全缓存 %d%%"):format(math.floor(pct * 100)), pct, false)
                C_Timer.After(0.45, function() ResolveDeferredPass(passNum + 1) end)
                return
            end
            EnrichRawOffers(token, order, rawOffers, consumables, now, total, #deferred, browsePrices)
        end)
    end

    local function ReadRow(index)
        local idx = index - 1 -- replicate rows are zero-based
        local _, _, count, _, _, level, levelType, _, _, buyout, _, _, _, owner, ownerFull, saleStatus, itemID = getReplicateInfo(idx)
        if itemID and itemID > 0 and count and count >= 1 and buyout and buyout > 0 and saleStatus ~= 1 then
            if owner ~= player and ownerFull ~= fullName then
                local unitPrice = buyout / count
                if (supplyByID and supplyByID[itemID]) or (prepTracked and prepTracked[itemID]) then
                    RecordConsumablePrice(consumables, itemID, unitPrice, count)
                else
                    local _, _, _, invType, icon, classID, subClassID = getItemInstant(itemID)
                    if (classID == 2 or classID == 4) and invType then
                        local loc = INVTYPE_TO_LOC[invType]
                        if loc then
                            RecordBrowsePrice(browsePrices, itemID, unitPrice, count)
                            local link = getReplicateLink(idx)
                            if link then
                                RecordEquipmentOffer(rawOffers, link, itemID, loc, icon, classID, subClassID, level, levelType, unitPrice, count)
                            else
                                deferred[#deferred + 1] = idx
                                if not requestedIDs[itemID] then
                                    requestedIDs[itemID] = true
                                    requestLoadByID(itemID)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local function StartRead()
        RunSliced(total, READ_SLICE, alive, ReadRow, function(done)
            local pct = 0.08 + 0.48 * done
            SetStatus(("读取拍卖行 %d%%"):format(math.floor(pct * 100)), pct, false)
        end, function()
            if #deferred > 0 then
                C_Timer.After(0.45, function() ResolveDeferredPass(1) end)
            else
                EnrichRawOffers(token, order, rawOffers, consumables, now, total, 0, browsePrices)
            end
        end)
    end

    C_Timer.After(0, StartRead)
    return true
end

-- Check whether a fast IncrementalScan, full Replicate scan, or unread memory buffer import can be triggered
function G.GetScanButtonState()
    if not G.scanInProgress and G.GetAuctionScanBlock() then
        return true, "扫描拍卖行", "auction_unavailable"
    end
    if replicatePhase == "waiting" then
        local elapsed = waitStartedAt > 0 and math.max(0, time() - waitStartedAt) or 0
        return true, ("等待 %ds"):format(elapsed), "cancel_wait"
    end
    if G.scanInProgress then
        local pct = math.floor((G.scanProgress or 0) * 100)
        if incScanActive then
            return false, pct > 0 and ("快扫 %d%%"):format(pct) or "快扫中…"
        end
        return false, pct > 0 and ("扫描中 %d%%"):format(pct) or "扫描中…"
    end
    local ahOpen = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
    if not ahOpen then
        return false, "需打开拍卖行"
    end

    local scanRef = Auctionator and Auctionator.State and Auctionator.State.FullScanFrameRef
    if scanRef and scanRef.inProgress then
        return false, "全量扫描中…"
    end
    local incRef = Auctionator and Auctionator.State and Auctionator.State.IncrementalScanFrameRef
    if incRef and incRef.doingFullScan then
        return false, "快速扫描中…"
    end

    local latest = GetLatestReplicateTimestamp()
    if HasUnreadReplicateBuffer(latest) then
        return true, "读取缓存", "buffer"
    end

    local now = time()
    local replicateOnCD = (latest > 0 and (now - latest) < 900)
    local activeTab = G.GetActiveTab and G.GetActiveTab() or nil

    -- Fast 5-15s Auctionator IncrementalScan (zero 15-min cooldown!) is ideal for Enchants/Supplies/Cart/Wardrobe,
    -- and also serves as an immediate fallback whenever ReplicateItems is on 15-minute cooldown!
    if incRef and (activeTab ~= "gear" or replicateOnCD) then
        return true, "快速扫行情", "incremental"
    end

    if replicateOnCD then
        local rem = math.max(1, 900 - (now - latest))
        return false, ("冷却 %d:%02d"):format(math.floor(rem / 60), rem % 60)
    end

    if (_G.DFProfAHScanButton and _G.DFProfAHScanButton.Click)
        or scanRef
        or (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then
        return true, activeTab == "gear" and "全量扫装备" or "扫描拍卖行", "scan"
    end
    if incRef then
        return true, "快速扫行情", "incremental"
    end
    return false, "扫描不可用"
end

function G.StartScan(preferMode)
    local canScan, reason, mode = G.GetScanButtonState()
    local blocked = G.GetAuctionScanBlock()
    if blocked and mode ~= "cancel_wait" then
        if G.Toast then G.Toast(blocked, "warn") end
        return false
    end
    EnsureReplicateHook()

    -- Clicking while waiting for slow server Replicate response cancels the wait cleanly
    if mode == "cancel_wait" then
        CancelWaitWatchdog()
        generation = generation + 1
        replicatePhase = nil
        G.scanInProgress = false
        G.scanProgress = 0
        SetStatus(nil, 0, true)
        if G.Toast then
            G.Toast("已取消等待全量拍卖明细", "ok")
        end
        return true
    end

    -- Explicit mode override (e.g. Right-click scan button to force fast scan or full replicate scan)
    if preferMode == "incremental" then
        local incRef = Auctionator and Auctionator.State and Auctionator.State.IncrementalScanFrameRef
        local ahOpen = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
        if ahOpen and incRef and not incRef.doingFullScan and not G.scanInProgress then
            incRef:InitiateScan()
            return true
        end
    elseif preferMode == "scan" then
        local latest = GetLatestReplicateTimestamp()
        local ahOpen = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
        if not ahOpen then
            SetStatus("请先与拍卖师对话打开拍卖行", nil, true)
            return false
        end
        if HasUnreadReplicateBuffer(latest) then
            return CaptureNativeReplicateScan()
        end
        if latest > 0 and (time() - latest) < 900 then
            local rem = math.max(1, 900 - (time() - latest))
            if G.Toast then
                G.Toast(("暴雪全量明细冷却中（剩余 %d:%02d），请左键使用「快速扫行情」"):format(math.floor(rem / 60), rem % 60), "warn")
            end
            return false
        end
        mode = "scan"
        canScan = true
    end

    if not canScan then
        SetStatus("无法扫描：" .. (reason or "请先打开拍卖行"), nil, true)
        return false
    end

    -- If full replicate data is already in WoW client memory during cooldown, import it directly!
    if mode == "buffer" then
        return CaptureNativeReplicateScan()
    end

    -- Fast 5-15s Auctionator IncrementalScan (updates all enchant mats, raid/leveling consumables & transmog/BoE prices)
    if mode == "incremental" then
        local incRef = Auctionator and Auctionator.State and Auctionator.State.IncrementalScanFrameRef
        if incRef and not incRef.doingFullScan then
            incRef:InitiateScan()
            return true
        end
    end

    -- Cooperate with DungeonsForeverProf's「扫描行情」button when present to share the 15-min scan cleanly
    if _G.DFProfAHScanButton and _G.DFProfAHScanButton:IsEnabled() then
        _G.DFProfAHScanButton:Click()
        if not G.scanInProgress and replicatePhase == nil then
            CaptureNativeReplicateScan()
        end
        return true
    end
    if Auctionator and Auctionator.State and Auctionator.State.FullScanFrameRef then
        Auctionator.State.FullScanFrameRef:InitiateScan()
        return true
    end
    if C_AuctionHouse and C_AuctionHouse.ReplicateItems then
        C_AuctionHouse.ReplicateItems()
        return true
    end
    return false
end

function G.EnsureDefaults()
    AllSetGlobalDB = AllSetGlobalDB or { version = G.catalogVersion, items = {} }
    AllSetGlobalDB.items = AllSetGlobalDB.items or {}

    AllSetDB = AllSetDB or {}
    local db = AllSetDB

    if type(db.profile) == "number" and not db.profileKey then
        db.profileKey = G.legacyProfileMap[db.profile]
        db.profile = nil
    end
    if db.autoProfile == nil then
        db.autoProfile = true
    end
    local _, playerClass = UnitClass("player")
    if db.autoProfile then
        db.gearSpecKey = G.DetectBestGearSpecKey and G.DetectBestGearSpecKey() or db.gearSpecKey
        db.profileKey = G.DetectBestProfileKey()
    else
        if not db.gearSpecKey or not (G.GEAR_SPEC_BY_KEY and G.GEAR_SPEC_BY_KEY[db.gearSpecKey]) then
            db.gearSpecKey = (G.MapClassProfileToGearSpecKey and G.MapClassProfileToGearSpecKey(playerClass, db.profileKey))
                or (G.DetectBestGearSpecKey and G.DetectBestGearSpecKey())
        end
        if not G.profileByKey[db.profileKey] then
            local sp = G.GEAR_SPEC_BY_KEY and G.GEAR_SPEC_BY_KEY[db.gearSpecKey]
            db.profileKey = (sp and sp.profileKey) or G.DetectBestProfileKey()
        end
    end

    if db.followLevel == nil then db.followLevel = true end
    if db.primaryArmorOnly == nil then db.primaryArmorOnly = true end
    if db.hideLowLevel == nil then db.hideLowLevel = false end
    if db.blueEpicOnly == nil then db.blueEpicOnly = false end
    if not db.gearUpgradeDefaultApplied then
        db.onlyUpgrades = true
        db.gearUpgradeDefaultApplied = true
    end
    if db.maxItemGold == nil then db.maxItemGold = 0 end
    if db.sortBy == nil then db.sortBy = "delta" end
    if db.sortAsc == nil then db.sortAsc = false end
    if db.dockToAH == nil then db.dockToAH = true end
    if db.auctionSearchEnabled == nil then db.auctionSearchEnabled = true end
    if db.versionNotices == nil then db.versionNotices = true end
    if db.auctionSuggestionsEnabled == nil then db.auctionSuggestionsEnabled = true end
    if db.showMinimapButton == nil then db.showMinimapButton = not (db.minimap and db.minimap.hide) end
    if db.showPlayerModels == nil then db.showPlayerModels = false end
    G.InitModuleSettings(db)

    db.cart = db.cart or {}
    -- Never auto-populate cart from legacy v1 searchNames; shopping list must start empty and be strictly user-selected.
    db.searchNames = nil
    if db.cartSchemaVersion ~= 2 then
        local cleanCart = {}
        for name, meta in pairs(db.cart) do
            if type(meta) == "table" and meta.manual then
                cleanCart[name] = meta
            end
        end
        db.cart = cleanCart
        db.cartSchemaVersion = 2
    end
end

function G.FlushPendingPrep(skipGear)
    local rank = gearDirty and not skipGear
    if not AllSetDB or (not prepDirty and not rank) then return end
    local syncSpec = specDirty
    prepDirty, specDirty = false, false
    local sameCatalog = not catalogDirty
    if rank then gearDirty, catalogDirty = false, false end
    if syncSpec then
        if G.InvalidateSpecCache then G.InvalidateSpecCache() end
        if AllSetDB.autoProfile then
            if G.DetectBestGearSpecKey then
                AllSetDB.gearSpecKey = G.DetectBestGearSpecKey()
            end
            AllSetDB.profileKey = G.DetectBestProfileKey()
        end
    end
    if rank then
        if G.PruneEquippedCartGear then G.PruneEquippedCartGear() end
        if G.Rank then G.Rank(nil, sameCatalog) end
    elseif G.RankSupplies then
        G.RankSupplies()
    end
    if G.RefreshPrepData then G.RefreshPrepData() end
    return true
end

local function PrepVisible()
    return (AllSetWindow and AllSetWindow:IsShown())
        or (G.AuctionSuggestions and G.AuctionSuggestions.IsOpen())
end

function SchedulePrepRefresh(rank, syncSpec, source)
    prepDirty = true
    gearDirty, specDirty = gearDirty or rank, specDirty or syncSpec
    if refreshScheduled or not PrepVisible() or InCombatLockdown() then return end
    refreshScheduled = true
    C_Timer.After(0.15, function()
        refreshScheduled = false
        if not PrepVisible() or InCombatLockdown() then return end
        local onlySuggestions = not (AllSetWindow and AllSetWindow:IsShown())
        if onlySuggestions and source=="inventory" and not gearDirty and not specDirty then
            -- The small panel reads live counts. Keep the full plan dirty until requested.
            G.AuctionSuggestions.Refresh()
        elseif G.FlushPendingPrep(onlySuggestions) then
            G.RefreshUI(source)
        end
    end)
end

eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
eventFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
eventFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
eventFrame:RegisterEvent("CHARACTER_POINTS_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "TRAIT_CONFIG_UPDATED")
pcall(eventFrame.RegisterEvent, eventFrame, "TRAIT_CONFIG_CREATED")
pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_TALENT_UPDATE")
eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
eventFrame:RegisterEvent("AUCTION_HOUSE_CLOSED")
eventFrame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        EnsureReplicateHook()
        G.EnsureDefaults()
        G.RestoreAuctionCatalog()
        if AllSetGlobalDB and tonumber(AllSetGlobalDB.lastReplicateAt) then
            lastReplicateTime = math.max(lastReplicateTime, tonumber(AllSetGlobalDB.lastReplicateAt))
        end
        if G.EnsurePrepDB then G.EnsurePrepDB() end
        if G.PruneEquippedCartGear then G.PruneEquippedCartGear() end
        MigrateLegacyItemsIfNeeded()
        prepDirty, gearDirty = true, true
        if G.InitUI then G.InitUI() end
        G.StartModules()
        if G.ApplyVersionNotices then G.ApplyVersionNotices() end

        local fullEvents = Auctionator and Auctionator.FullScan and Auctionator.FullScan.Events
        local incEvents = Auctionator and Auctionator.IncrementalScan and Auctionator.IncrementalScan.Events
        if not Auctionator or not Auctionator.EventBus or (not fullEvents and not incEvents) then
            return
        end

        function eventFrame:ReceiveEvent(ev, data)
            if G.GetAuctionScanBlock() and not G.scanInProgress then return end
            if fullEvents and ev == fullEvents.ScanStart then
                CancelWaitWatchdog()
                generation = generation + 1
                fullOrder, lateQuick = NextRead(), nil
                expectedRows = nil
                replicatePhase = "reading"
                incScanActive = false
                lastCapturedBufferAt = time()
                lastReplicateTime = lastCapturedBufferAt
                G.scanInProgress = true
                G.scanProgress = 0.06
                SetStatus("全量扫描拍卖行…", 0.06, true)
            elseif fullEvents and ev == fullEvents.ScanProgress then
                local pct = type(data) == "number" and data or 0.2
                if not expectedRows and pct >= 0.2 and C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems then
                    expectedRows = C_AuctionHouse.GetNumReplicateItems()
                end
                local mapped = 0.06 + pct * 0.38
                G.scanInProgress = true
                SetStatus(("读取全量拍卖 %d%%"):format(math.floor(mapped * 100)), mapped, false)
            elseif fullEvents and ev == fullEvents.ScanComplete then
                ImportScanRows(data)
            elseif fullEvents and ev == fullEvents.ScanFailed then
                CancelWaitWatchdog()
                generation = generation + 1
                fullOrder, lateQuick = nil, nil
                replicatePhase = nil
                G.scanInProgress = false
                G.scanProgress = 0
                SetStatus("全量扫描已中断", 0, true)
            elseif incEvents and ev == incEvents.ScanStart then
                if replicatePhase ~= "reading" and replicatePhase ~= "enriching" then
                    if replicatePhase == "waiting" then
                        CancelWaitWatchdog()
                        replicatePhase = nil
                    end
                    incScanActive = true
                    G.scanInProgress = true
                    G.scanProgress = 0.10
                    SetStatus("Auctionator 快速扫行情 10%", 0.10, true)
                end
            elseif incEvents and ev == incEvents.ScanProgress then
                if incScanActive and replicatePhase ~= "reading" and replicatePhase ~= "enriching" then
                    local pct = type(data) == "number" and data or 0.5
                    local mapped = math.max(0.10, math.min(0.98, pct))
                    G.scanInProgress = true
                    SetStatus(("快速扫行情 %d%%"):format(math.floor(mapped * 100)), mapped, false)
                end
            elseif incEvents and ev == incEvents.ScanComplete then
                ImportIncrementalScan(data)
            elseif incEvents and ev == incEvents.ScanFailed then
                if incScanActive then
                    incScanActive = false
                    if replicatePhase == nil then
                        G.scanInProgress = false
                        G.scanProgress = 0
                        SetStatus("快速扫描已中断", 0, true)
                    end
                end
            elseif incEvents and ev == incEvents.PricesProcessed then
                if not G.scanInProgress then
                    if G.RankSupplies then G.RankSupplies() end
                    if G.RefreshPrepData then G.RefreshPrepData() end
                    if G.RefreshUI then G.RefreshUI() end
                end
            end
        end

        local regList = {}
        if fullEvents then
            if fullEvents.ScanStart then regList[#regList + 1] = fullEvents.ScanStart end
            if fullEvents.ScanProgress then regList[#regList + 1] = fullEvents.ScanProgress end
            if fullEvents.ScanComplete then regList[#regList + 1] = fullEvents.ScanComplete end
            if fullEvents.ScanFailed then regList[#regList + 1] = fullEvents.ScanFailed end
        end
        if incEvents then
            if incEvents.ScanStart then regList[#regList + 1] = incEvents.ScanStart end
            if incEvents.ScanProgress then regList[#regList + 1] = incEvents.ScanProgress end
            if incEvents.ScanComplete then regList[#regList + 1] = incEvents.ScanComplete end
            if incEvents.ScanFailed then regList[#regList + 1] = incEvents.ScanFailed end
            if incEvents.PricesProcessed then regList[#regList + 1] = incEvents.PricesProcessed end
        end
        if #regList > 0 then
            Auctionator.EventBus:Register(eventFrame, regList)
        end
    elseif event == "AUCTION_HOUSE_SHOW" then
        EnsureReplicateHook()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if next(G.shoppingQuotes) then
            G.shoppingQuotes = {}
            G.RankSupplies()
            G.RefreshPrepData()
            G.RefreshUI()
        else
            G.shoppingQuotes = {} -- invalidate any unfinished query from this visit
        end
        -- Only abort if still waiting for server or reading live C_AuctionHouse replicate slots;
        -- once in "enriching", item links are already captured and can finish safely.
        if replicatePhase == "waiting" or replicatePhase == "reading" then
            CancelWaitWatchdog()
            generation = generation + 1
            fullOrder, lateQuick = nil, nil
            replicatePhase = nil
            G.scanInProgress = false
            G.scanProgress = 0
            SetStatus("拍卖行已关闭", 0, true)
        end
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        if G.GetAuctionScanBlock() and not G.scanInProgress then return end
        -- CRITICAL: Calling GetReplicateItemInfo / GetReplicateItemLink / RequestLoadItemDataByID on uncached
        -- items causes WoW to fire REPLICATE_ITEM_LIST_UPDATE repeatedly! Ignore all secondary notifications
        -- once we are already reading/enriching OR have already captured the current 15-min replicate batch.
        local scanRef = Auctionator and Auctionator.State and Auctionator.State.FullScanFrameRef
        if scanRef and scanRef.inProgress then
            return
        end
        if replicatePhase == "reading" or replicatePhase == "enriching" or (G.scanInProgress and replicatePhase ~= "waiting") then
            return
        end
        if replicatePhase ~= "waiting" and lastCapturedBufferAt > 0 and (time() - lastCapturedBufferAt) < 840 then
            return
        end
        CaptureNativeReplicateScan()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if prepDirty then SchedulePrepRefresh() end
    elseif event == "PLAYER_LEVEL_UP" then
        if AllSetDB and AllSetDB.followLevel then
            AllSetDB.previewLevel = tonumber(arg1) or UnitLevel("player")
        end
        SchedulePrepRefresh(true, true)
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        tipStatsFallbackCache = {}
        SchedulePrepRefresh(true, nil, "inventory")
    elseif event == "BAG_UPDATE_DELAYED" then
        if G.scanInProgress then
            prepDirty = true
        else
            SchedulePrepRefresh(nil, nil, "inventory")
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if not G.scanInProgress and arg1 and ((G.supplyByID and G.supplyByID[arg1]) or (G.prepTrackedItemIDs and G.prepTrackedItemIDs[arg1])
            or (G.Town and G.Town.waiting[arg1])) then
            SchedulePrepRefresh()
        end
    else
        if event ~= "PLAYER_SPECIALIZATION_CHANGED" or not arg1 or arg1 == "player" then
            SchedulePrepRefresh(true, true)
        end
    end
end)
