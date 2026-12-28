local _, G = ...

-------------------------------------------------------------------------------
-- AllSet · Main Atmospheric Glass Window Shell
--   * 924x620 spacious 4-tab layout (附魔体检 / 打本补给 / 拍卖配装 / 购物清单)
--   * 3 Hot-Swappable Themes (现代玻璃 / 暴雪现代 / 暴雪怀旧) + EllesmereUI bridge
--   * Gliding tab indicator, animated entrance, persistent bottom checkout bar
--   * Auction House auto-docking + Side launcher + Character Sheet + Minimap
--   * Unified Auctionator MultiSearchAdvanced (exact quantity) & Shopping List
-------------------------------------------------------------------------------

local UI = G.UI
local LOGO_ICON = "Interface\\Icons\\INV_Chest_Chain_04"
G.LOGO_ICON = LOGO_ICON
local SCAN_ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"
local BUY_ICON  = "Interface\\Icons\\INV_Misc_Coin_02"
local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local PANEL_W, PANEL_H, PANEL_MIN_W = 1040, 640, 1000
-- Keep room for the logo on the left and the scan / close controls on the right.
local NAV_LEFT, NAV_RIGHT, NAV_GAP, SETTINGS_W = 216, 184, 2, 54
local MIN_SCALE, SCREEN_PAD = 0.65, 8
local SIDE_NEIGHBOURS = { "FojjiCoreProfessionsTab", "FojjiCoreAuctionScanButton" }

G.Tabs = G.Tabs or {}
G.Win = G.Win or {}

local win = nil
local sideBtn = nil
local charBtn = nil
local minimapBtn = nil
local ldbObject = nil
local ldbIconLib = nil

local activeTab = nil
local tabButtons = {}
local tabPages = {}
local tabIndicator = nil

local toast = { text = nil, kind = nil, at = 0 }
local cachedPlan = nil
local dockState = { besideAH = false, ah = nil, dx = nil, w = nil }
local scaleDrag
local lastScanLabel, lastScanAge = nil, nil

local TAB_DEFS = {
    { key = "enchant", label = "附魔体检" },
    { key = "supply",  label = "打本补给" },
    { key = "buffs",   label = "增益管理", alwaysVisible = true },
    { key = "gear",    label = "拍卖配装", fallback = "supply" },
    { key = "scenarios", label = "场景配装" },
    { key = "cart",    label = "购物清单" },
    { key = "wardrobe", label = "幻化间 Beta" },
    { key = "settings", label = "设置" },
}
local TAB_BY_KEY = {}
for _, def in ipairs(TAB_DEFS) do TAB_BY_KEY[def.key] = def end

function G.IsTabVisible(key)
    local tab = TAB_BY_KEY[key]
    return tab ~= nil and (tab.alwaysVisible or not G.Modules[key] or G.IsModuleEnabled(key))
end

local function ResolveTab(key)
    local def = TAB_BY_KEY[key]
    if def and not G.IsTabVisible(key) then
        if def.fallback and G.IsTabVisible(def.fallback) then return def.fallback end
        return "settings"
    end
    return key
end

local CLASS_ORDER = {
    "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID",
}
local CLASS_LOC_FALLBACK = {
    WARRIOR = "战士", PALADIN = "圣骑士", HUNTER = "猎人", ROGUE = "潜行者",
    PRIEST = "牧师", SHAMAN = "萨满祭司", MAGE = "法师", WARLOCK = "术士", DRUID = "德鲁伊",
}

local SLOT_KEYS = {
    "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "WristSlot", "HandsSlot",
    "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot",
    "MainHandSlot", "SecondaryHandSlot", "RangedSlot",
}
local INV_SLOT_KEYS = {
    [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [4] = "ShirtSlot", [5] = "ChestSlot",
    [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot", [9] = "WristSlot",
    [10] = "HandsSlot", [11] = "Finger0Slot", [12] = "Finger1Slot", [13] = "Trinket0Slot",
    [14] = "Trinket1Slot", [15] = "BackSlot", [16] = "MainHandSlot", [17] = "SecondaryHandSlot",
    [18] = "RangedSlot", [19] = "TabardSlot",
}
local slotTextures = {}
local invSlotTextures = {}

-------------------------------------------------------------------------------
-- Formatting, Inventory & Cart Helpers
-------------------------------------------------------------------------------
function G.ScanAge(ts)
    if not ts then return nil end
    local diff = math.max(0, time() - ts)
    if diff < 60 then return "刚刚扫描"
    elseif diff < 3600 then return ("%d 分钟前扫描"):format(math.floor(diff / 60))
    elseif diff < 86400 then return ("%d 小时前扫描"):format(math.floor(diff / 3600))
    end
    return date("%m-%d %H:%M 扫描", ts)
end

function G.ItemTexture(item)
    if not item then return QUESTION_ICON end
    if item.icon then return item.icon end
    local ref = item.link or item.id
    if ref then
        local _, _, _, _, icon = C_Item.GetItemInfoInstant(ref)
        if icon then return icon end
    end
    return QUESTION_ICON
end

function G.EmptySlotTexture(i)
    local tex = slotTextures[i]
    if tex == nil then
        local ok, _, texture = pcall(GetInventorySlotInfo, SLOT_KEYS[i] or "")
        tex = (ok and texture) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
        slotTextures[i] = tex
    end
    return tex
end

function G.EmptyInvSlotTexture(invSlot)
    local tex = invSlotTextures[invSlot]
    if tex == nil then
        local ok, _, texture = pcall(GetInventorySlotInfo, INV_SLOT_KEYS[invSlot] or "")
        tex = (ok and texture) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
        invSlotTextures[invSlot] = tex
    end
    return tex
end

function G.Toast(text, kind)
    toast.text, toast.kind, toast.at = text, kind or "ok", GetTime()
    if G.RefreshUI then G.RefreshUI() end
end

function G.GetUnifiedPlan(forceRebuild)
    if forceRebuild or not cachedPlan then
        cachedPlan = G.BuildUnifiedShoppingList and G.BuildUnifiedShoppingList() or {
            rows = {}, buyable = {}, vendors = {}, bop = {}, satisfied = {}, enchants = {},
            totalCost = 0, enchantCount = 0, raidCount = 0, gearCount = 0,
        }
    end
    return cachedPlan
end

function G.CartCount()
    local n = 0
    local cart = AllSetDB and AllSetDB.cart
    if cart then for _ in pairs(cart) do n = n + 1 end end
    return n
end

local function CartKind(meta)
    return meta.kind or ((meta.slot or 0) > 20 and "supply" or "gear")
end

function G.FindCartItem(item, slotIndex)
    if not item then return end
    for _, meta in pairs((AllSetDB and AllSetDB.cart) or {}) do
        if (not slotIndex or (meta.slot == slotIndex and CartKind(meta) ~= "wardrobe"))
            and (meta.itemKey and item.key and meta.itemKey == item.key
                or (not meta.itemKey or not item.key) and meta.name == item.name) then return meta end
    end
end

function G.IsItemInCart(item, slotIndex) return G.FindCartItem(item, slotIndex) ~= nil end

function G.EstimateGearCost(qty, first, second)
    return (first or 0) + (qty - 1) * (second or first or 0)
end

function G.GearShoppingCost(item, qty, first, second)
    local quote = G.GetGearShoppingQuote(item.id, item.name)
    if quote then return (quote.price or 0) * qty, quote.price ~= nil end
    return G.EstimateGearCost(qty, first, second), (first or 0) > 0
end

local function ClearCartSlot(slot, kind)
    for key, meta in pairs(AllSetDB.cart or {}) do
        if meta.slot == slot and CartKind(meta) == kind then AllSetDB.cart[key] = nil end
    end
end

local function QuantityKey(item)
    return type(item) == "table" and (item.key or item.name) or item
end

function G.GetPlanSlotQty(slot, item)
    local db = AllSetDB
    local group = db.planSlotQty and db.planSlotQty[slot]
    local saved = group and group[QuantityKey(item)]
    if not saved and type(item) == "table" then
        local entry = G.FindCartItem(item, slot)
        saved = entry and entry.qty
    end
    return math.max(1, math.min(200, math.floor(tonumber(saved) or 1)))
end

function G.SetPlanSlotQty(slot, item, qty)
    local db = AllSetDB
    db.planSlotQty = db.planSlotQty or {}
    db.planSlotQty[slot] = db.planSlotQty[slot] or {}
    db.planSlotQty[slot][QuantityKey(item)] = qty
    local entry = type(item) == "table" and G.FindCartItem(item, slot)
    if entry then entry.qty = qty end
end

function G.SetItemInCart(item, slotIndex, add, kind, price)
    if not item or not item.name or not AllSetDB then return end
    local cart = AllSetDB.cart or {}
    AllSetDB.cart = cart
    kind = kind or ((slotIndex or 0) > 20 and "supply" or "gear")
    local key = kind == "wardrobe" and item.name or (kind .. ":" .. slotIndex)
    local qty = add and kind ~= "wardrobe" and G.GetPlanSlotQty(slotIndex, item) or nil
    if kind ~= "wardrobe" then ClearCartSlot(slotIndex, kind) end
    if add then
        cart[key] = { name = item.name, baseName = item.baseName, itemKey = item.key,
            id = item.id, link = item.link, icon = item.icon, quality = item.quality,
            price = price or item.price, second = kind == "gear" and item.second or nil,
            qty = qty, slot = slotIndex, kind = kind, manual = true, addedAt = time() }
    else
        cart[key] = nil
    end
end

local function GearPartner(slot)
    if slot >= 11 and slot <= 16 then return slot % 2 == 1 and slot + 1 or slot - 1 end
end

function G.CheckGearPlanSlot(slot, checked)
    local item = (G.chosen or {})[slot]
    if not item then return end
    local partner = GearPartner(slot)
    local partnerChecked = false
    if partner then
        for _, meta in pairs(AllSetDB.cart or {}) do
            if CartKind(meta) == "gear" and meta.slot == partner then partnerChecked = true; break end
        end
    end
    local bothCopies = checked and partnerChecked and G.chosen[partner] == item
    G.SetItemInCart(item, slot, checked, "gear", bothCopies and G.slotCost[slot] or item.price)
    if partnerChecked then
        -- Reconcile an already checked partner after changing the outfit, including duplicate prices.
        local other = G.chosen[partner]
        if checked and not other then ClearCartSlot(partner, "gear")
        elseif other and (checked or G.IsItemInCart(other, partner)) then
            G.SetItemInCart(other, partner, true, "gear", bothCopies and G.slotCost[partner] or other.price)
        end
    end
end

function G.PickGearCandidate(cand)
    local slot = cand.slotIndex
    local spec = G.GetActiveGearSpec().key
    local picks = AllSetDB.gearPicks[spec] or {}
    AllSetDB.gearPicks[spec] = picks
    local partner = GearPartner(slot)
    if partner then
        local other = G.chosen[partner]
        if other and (cand.item.twoHand or other.twoHand or (cand.item.group and cand.item.group == other.group)
            or (cand.item == other and (not other.second or ((AllSetDB.maxItemGold or 0) > 0 and other.second > AllSetDB.maxItemGold * 10000)))) then
            picks[partner] = nil
        end
    end
    picks[slot] = cand.item.key
    G.RefreshGearPlan(slot)
    G.CheckGearPlanSlot(slot, true)
end

function G.ClearGearCart()
    local cart = AllSetDB and AllSetDB.cart
    if not cart then return 0 end
    local removed = 0
    for name, meta in pairs(cart) do
        local isSupply = G.IsSupplyCartEntry(meta)
        local isWardrobe = (meta.kind == "wardrobe")
        if not isSupply and not isWardrobe then
            cart[name] = nil
            removed = removed + 1
        end
    end
    return removed
end

function G.PruneEquippedCartGear()
    local cart = AllSetDB and AllSetDB.cart
    if not cart or not next(cart) then return 0 end
    local equippedIDs, equippedNames = {}, {}
    for invSlot = 1, 18 do
        local iid = GetInventoryItemID and GetInventoryItemID("player", invSlot)
        if iid then equippedIDs[iid] = true end
        local link = GetInventoryItemLink and GetInventoryItemLink("player", invSlot)
        if link then
            local nm = link:match("|h%[(.-)%]|h")
            if nm and nm ~= "" then equippedNames[nm] = true end
        end
    end
    local pruned = 0
    for name, meta in pairs(cart) do
        local isSupply = G.IsSupplyCartEntry(meta)
        local isWardrobe = (meta.kind == "wardrobe")
        if not isSupply and not isWardrobe then
            local equippedHere
            if meta.slot and G.inventorySlots[meta.slot] then
                local slot = G.inventorySlots[meta.slot]
                local link = GetInventoryItemLink("player", slot)
                local worn = link and link:match("|h%[(.-)%]|h")
                equippedHere = worn and worn == (meta.name or name)
            else
                equippedHere = (meta.id and equippedIDs[meta.id]) or equippedNames[meta.name or name]
            end
            if equippedHere and (tonumber(meta.qty) or 1) == 1 then
                cart[name] = nil
                pruned = pruned + 1
            end
        end
    end
    return pruned
end

function G.ClearAllUnifiedSelections()
    local db = G.EnsurePrepDB and G.EnsurePrepDB() or AllSetDB
    if db then
        db.cart = {}
        db.prepEnchantChecked = {}
        db.prepRaidChecked = {}
    end
    if G.RefreshPrepData then G.RefreshPrepData() end
    G.Toast("已清空所有勾选的附魔、补给与装备", "ok")
end

-------------------------------------------------------------------------------
-- Auctionator Exact-Quantity MultiSearch & Shopping Filter Bridge
-------------------------------------------------------------------------------
local activeWantedFilter = nil
local pendingDispatchFilter = nil
local hookedProvider = nil

local function CleanShoppingItemName(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local s = raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("%s*%(%d+%)%s*$", "")
    s = s:match("^%s*(.-)%s*$")
    return (s and s ~= "") and s or nil
end

local function OpenAuctionHouse()
    if AuctionHouseFrame and AuctionHouseFrame:IsShown() then return AuctionHouseFrame end
    if AuctionFrame and AuctionFrame:IsShown() then return AuctionFrame end
end

local function ReconcileLiveSearchResults(query)
    if not query or query.finalized then return end
    query.finalized = true

    -- Never prune cache if the AH closed mid-search (results may be incomplete)
    if query.aborted or query.session ~= G.shoppingQuotes or not OpenAuctionHouse() then return end

    for key, expectedID in pairs(query.wanted._quoteKeys) do
        G.shoppingQuotes[key] = query.quotes[key] or { id = expectedID, qty = 0 }
    end

    local gdb = AllSetGlobalDB
    local catalog = gdb and gdb.items or nil
    local browsePrices = gdb and gdb.browsePrices or nil
    local catalogDirty = false

    -- 1. Live price & stock refresh for any cached equipment seen during this search
    if catalog and query.liveSeen then
        for _, live in ipairs(query.liveSeen) do
            if live.id and live.name and live.price and live.price > 0 then
                for _, item in pairs(catalog) do
                    if type(item) == "table" and item.id == live.id and item.name == live.name then
                        if item.price ~= live.price or item.qty ~= live.qty then
                            item.price = live.price
                            item.qty = live.qty
                            if (live.qty or 0) <= 1 then item.second = nil end
                            catalogDirty = true
                        end
                    end
                end
            end
        end
    end

    -- 2. Detect sold-out / expired equipment items & auto-prune from local snapshot
    local soldOutNames = {}
    local wanted = query.wanted
    if wanted and wanted._gearTargets then
        for wName, wID in pairs(wanted._gearTargets) do
            local matchedByName = query.matchedNames and query.matchedNames[wName]
            local matchedByID = (wID and wanted._byID and wanted._byID[wID] and query.matchedIDs and query.matchedIDs[wID])
            if not matchedByName and not matchedByID then
                local removedAny = false
                if catalog then
                    local dropKeys = {}
                    for k, item in pairs(catalog) do
                        if type(item) == "table" and item.name == wName and (not wID or item.id == wID) then
                            dropKeys[#dropKeys + 1] = k
                        end
                    end
                    for i = 1, #dropKeys do
                        catalog[dropKeys[i]] = nil
                        removedAny = true
                        catalogDirty = true
                    end
                end
                if wID and wanted._byID and wanted._byID[wID] and browsePrices and browsePrices[wID] then
                    browsePrices[wID] = nil
                    removedAny = true
                    catalogDirty = true
                end
                if removedAny or wanted._singleTarget then
                    soldOutNames[#soldOutNames + 1] = wName
                end
            end
        end
    end

    if catalogDirty then G.Rank() else G.RankSupplies() end
    G.RefreshPrepData()
    G.RefreshUI()

    if #soldOutNames == 1 then
        G.Toast(("「%s」当前拍卖行已售出或下架，已自动从本地缓存移除"):format(soldOutNames[1]), "warn")
    elseif #soldOutNames > 1 then
        G.Toast(("有 %d 件装备当前拍卖行已售出/下架（如 %s），已自动清理缓存"):format(#soldOutNames, soldOutNames[1]), "warn")
    elseif query.totalMatched == 0 and wanted and wanted._singleName then
        G.Toast(("「%s」当前拍卖行暂无在售商品"):format(wanted._singleName), "warn")
    end
end

local function EnsureShoppingFilterInstalled()
    local shopping = _G.AuctionatorShoppingFrame
    local provider = shopping and shopping.DataProvider
    if not provider or not provider.AppendEntries or not provider.Reset
        or not (Auctionator and Auctionator.AH and Auctionator.AH.GetItemKeyInfo) then
        return false
    end
    if hookedProvider == provider then return true end

    local origReset = provider.Reset
    local origAppend = provider.AppendEntries
    local currentQuery = nil

    -- Auctionator also sends SearchEnd with partial rows when a search is stopped.
    local search = shopping.SearchProvider
    if search and search.AbortSearch then
        local abortSearch = search.AbortSearch
        search.AbortSearch = function(self, ...)
            if currentQuery and not self.complete then currentQuery.aborted = true end
            return abortSearch(self, ...)
        end
    end

    local function NewQuery(wanted)
        return {
            wanted = wanted,
            session = G.shoppingQuotes,
            quotes = {},
            pending = 0,
            finished = false,
            finalized = false,
            totalMatched = 0,
            matchedNames = {},
            matchedIDs = {},
            liveSeen = {},
        }
    end

    provider.Reset = function(self, ...)
        if pendingDispatchFilter then
            activeWantedFilter = pendingDispatchFilter
            currentQuery = NewQuery(activeWantedFilter)
        else
            local expList = shopping.ListsContainer and shopping.ListsContainer.GetExpandedList and shopping.ListsContainer:GetExpandedList()
            local listName = expList and expList.GetName and expList:GetName() or ""
            if activeWantedFilter and not shopping.singleSearch and listName:find("^AllSet") then
                currentQuery = NewQuery(activeWantedFilter)
            else
                activeWantedFilter = nil
                currentQuery = nil
            end
        end
        return origReset(self, ...)
    end

    provider.AppendEntries = function(self, entries, isLast)
        local query = currentQuery
        if not query then
            return origAppend(self, entries, isLast)
        end
        query.pending = query.pending + #entries
        if isLast then query.finished = true end

        local function FinishIfReady()
            if currentQuery ~= query then return end
            if query.finished and query.pending == 0 then
                origAppend(self, {}, true)
                ReconcileLiveSearchResults(query)
            end
        end

        local function OnEntryResolved(entry, info)
            if currentQuery ~= query then return end
            query.pending = query.pending - 1
            if info and entry and entry.itemKey then
                local itemID = entry.itemKey.itemID
                local infoName = CleanShoppingItemName(info.itemName)
                local displayName = nil
                if AuctionHouseUtil and AuctionHouseUtil.GetItemDisplayTextFromItemKey then
                    local rawText = AuctionHouseUtil.GetItemDisplayTextFromItemKey(entry.itemKey, info, false)
                    local stripped = Auctionator.Utilities and Auctionator.Utilities.RemoveTextColor
                        and Auctionator.Utilities.RemoveTextColor(rawText) or rawText
                    displayName = CleanShoppingItemName(stripped)
                end
                local primaryName = displayName or infoName

                if itemID and itemID > 0 and primaryName and (entry.totalQuantity or 0) > 0 then
                    query.liveSeen[#query.liveSeen + 1] = {
                        id = itemID,
                        name = primaryName,
                        price = entry.minPrice,
                        qty = entry.totalQuantity,
                    }
                    if infoName and infoName ~= primaryName then
                        query.liveSeen[#query.liveSeen + 1] = {
                            id = itemID,
                            name = infoName,
                            price = entry.minPrice,
                            qty = entry.totalQuantity,
                        }
                    end
                end

                local matched = false
                if query.wanted._byID and query.wanted._byID[itemID] then
                    matched = true
                end
                if not matched and displayName then
                    local target = query.wanted[displayName]
                    if target and (target == true or target == itemID) then
                        matched = true
                    end
                end
                if not matched and infoName and infoName ~= displayName then
                    local target = query.wanted[infoName]
                    if target and (target == true or target == itemID) then
                        matched = true
                    end
                end
                if not matched and G.supplyByID and G.supplyByID[itemID] then
                    local supDef = G.supplyByID[itemID]
                    if query.wanted[supDef.name] or (infoName and query.wanted[infoName]) then
                        matched = true
                    end
                end
                if matched then
                    -- SearchEnd contains the complete set. Incremental results may
                    -- repeat those rows or contain an earlier price.
                    if isLast and (entry.minPrice or 0) > 0 then
                        local key = query.wanted._quoteKeys[itemID] and itemID or primaryName
                        local expectedID = query.wanted._quoteKeys[key]
                        if expectedID and (expectedID == true or expectedID == itemID) then
                            local previous = query.quotes[key]
                            if not previous or entry.minPrice < previous.price then
                                query.quotes[key] = { id = itemID, price = entry.minPrice, qty = entry.totalQuantity }
                            end
                        end
                    end
                    query.totalMatched = query.totalMatched + 1
                    if itemID and itemID > 0 then query.matchedIDs[itemID] = true end
                    if displayName then query.matchedNames[displayName] = true end
                    if infoName then query.matchedNames[infoName] = true end
                    origAppend(self, { entry }, false)
                end
            end
            FinishIfReady()
        end

        for _, entry in ipairs(entries) do
            if entry.itemKey and entry.itemKey.itemID > 0 and (entry.totalQuantity or 0) > 0 then
                Auctionator.AH.GetItemKeyInfo(entry.itemKey, function(info) OnEntryResolved(entry, info) end)
            else
                OnEntryResolved(entry, nil)
            end
        end
        if #entries == 0 then
            FinishIfReady()
        end
    end

    hookedProvider = provider
    return true
end

function G.RunAuctionatorSearch(entriesMap)
    local blocked = G.GetAuctionFeatureBlock()
    if blocked then
        G.Toast(blocked, "warn")
        return false
    end
    if not OpenAuctionHouse() then
        G.Toast("请先与拍卖师对话打开拍卖行，再一键采购", "warn")
        return false
    end

    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api or not api.MultiSearchAdvanced then
        G.Toast("当前 Auctionator 版本不支持批量搜索（MultiSearchAdvanced）", "err")
        return false
    end

    local terms, seen, wanted = {}, {}, { _byID = {}, _gearTargets = {}, _quoteKeys = {} }
    local itemCount = 0
    local singleName = nil

    local function AddTerm(str, exact, qty)
        if not str or str == "" then return end
        str = str:gsub('[;"^]', "")
        local k = (exact and "=" or "~") .. str .. "#" .. tostring(qty or 0)
        if seen[k] then return end
        seen[k] = true
        local term = { searchString = str, isExact = exact }
        if type(qty) == "number" and qty > 0 then
            term.quantity = math.floor(qty)
        end
        terms[#terms + 1] = term
    end

    for name, meta in pairs(entriesMap) do
        itemCount = itemCount + 1
        singleName = name
        local id = type(meta) == "table" and meta.id or (type(meta) == "number" and meta or nil)
        local baseName = type(meta) == "table" and meta.baseName or nil
        local qty = type(meta) == "table" and tonumber(meta.quantity) or nil
        local forceExact = type(meta) == "table" and meta.exact or false
        local isPrepOrSupply = id and ((G.prepTrackedItemIDs and G.prepTrackedItemIDs[id]) or (G.supplyByID and G.supplyByID[id]))
        local isGear = type(meta) == "table" and meta.isGear
        if isGear == nil and id and not isPrepOrSupply then
            local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(id)
            if classID == 2 or classID == 4 then isGear = true end
        end
        if not baseName and id then
            baseName = (C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or C_Item.GetItemInfo(id)
        end
        wanted[name] = id or true
        wanted._quoteKeys[(not isGear and id) or name] = id or true
        if isGear then
            wanted._gearTargets[name] = id or false
        end
        if id and id > 0 and (forceExact or isPrepOrSupply) then
            wanted._byID[id] = true
        end
        if baseName and baseName ~= "" then
            AddTerm(baseName, forceExact or (baseName == name), qty)
        else
            AddTerm(name, forceExact, qty)
        end
    end

    if #terms == 0 then return false end
    if itemCount == 1 then
        wanted._singleTarget = true
        wanted._singleName = singleName
    end

    -- Ensure Auctionator's Shopping tab frame exists before installing our exact-suffix filter hook
    if not _G.AuctionatorShoppingFrame and _G.AuctionatorTabs_Shopping and _G.AuctionatorTabs_Shopping.Click then
        pcall(_G.AuctionatorTabs_Shopping.Click, _G.AuctionatorTabs_Shopping)
    end
    EnsureShoppingFilterInstalled()
    pendingDispatchFilter = wanted
    local ok, res = pcall(api.MultiSearchAdvanced, "AllSet", terms)
    pendingDispatchFilter = nil

    if ok and res ~= false then
        G.Toast(("正在拍卖行查询 %d 项商品的最新价格"):format(itemCount), "ok")
        return true
    end
    G.Toast("Auctionator 搜索启动失败，请稍后重试", "err")
    return false
end

function G.SearchSingleItem(item, qty)
    if not item or not item.name then return end
    local id = item.id
    if id and G.SupplyRoute and G.SupplyRoute(id,item)~="auction" then
        G.Toast("此物品需要自备或向商人购买。","info")
        return false
    end
    local locName = (id and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or item.baseName or item.name
    local isPrepOrSupply = id and ((G.prepTrackedItemIDs and G.prepTrackedItemIDs[id]) or (G.supplyByID and G.supplyByID[id]))
    local isGear = not isPrepOrSupply and (qty == nil or item.kind == "gear" or item.kind == "wardrobe"
        or item.loc ~= nil or item.classID == 2 or item.classID == 4)
    return G.RunAuctionatorSearch({
        [item.name] = {
            id = id,
            baseName = locName,
            quantity = qty,
            exact = (not isGear and qty ~= nil) or isPrepOrSupply or false,
            isGear = isGear,
        },
    })
end

function G.ExecuteUnifiedBuy()
    local plan = G.GetUnifiedPlan(true)
    if #plan.buyable == 0 then
        if plan.vendors and #plan.vendors > 0 then
            G.Toast(("还有 %d 项需向商人购买，暂无拍卖行采购需求。"):format(#plan.vendors), "ok")
        elseif #plan.rows > 0 then
            G.Toast("所需物品库存均已充足，或仅含拾绑自备材料！", "ok")
        else
            G.Toast("请先勾选附魔、打本补给或装备", "warn")
        end
        return false
    end

    local blocked = G.GetAuctionFeatureBlock()
    if blocked then
        G.Toast(blocked, "warn")
        return false
    end
    local saved, result = G.SavePrepAuctionatorList(plan)
    if not OpenAuctionHouse() then
        if not saved then
            G.Toast(result or "保存采购清单失败", "err")
            return false
        end
        G.Toast(("已保存到 Auctionator「%s」（%d 项）"):format(G.AUCTIONATOR_LIST_NAME, result), "ok")
        return true
    end

    local map = {}
    for _, r in ipairs(plan.buyable) do
        local locName = (r.id and C_Item.GetItemNameByID and C_Item.GetItemNameByID(r.id)) or r.baseName or r.name
        map[r.name] = {
            id = r.id,
            baseName = locName,
            quantity = ((r.kind ~= "gear" and r.kind ~= "wardrobe") or r.needQty > 1) and r.needQty or nil,
            exact = (r.kind ~= "gear"),
            isGear = (r.kind == "gear" or r.kind == "wardrobe"),
        }
    end
    return G.RunAuctionatorSearch(map)
end

-------------------------------------------------------------------------------
-- Rich Shared Tooltips (Dual Gear Compare / Supply / Enchant Reagents)
-------------------------------------------------------------------------------
local auctionTip, equippedTip, comparison, itemEvents
local warmRequests={}

-- Never enumerate the auction catalog for tooltips. Only visible gear rows
-- and the currently compared slot may warm the item cache.
function G.WarmGearItem(id)
    if not id or not C_Item or not C_Item.RequestLoadItemDataByID or G.scanInProgress then return end
    if C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(id) then return end
    local now=GetTime()
    if warmRequests[id] and now-warmRequests[id]<8 then return end
    warmRequests[id]=now
    pcall(C_Item.RequestLoadItemDataByID,id)
end

local function stopComparison()
    comparison=nil
    if itemEvents then itemEvents:UnregisterAllEvents() end
end

local function waiting(tip)
    if tip.NumLines and tip:NumLines()==0 then return true end
    local line=tip.GetName and _G[tip:GetName().."TextLeft1"]
    if not line then return false end
    local title=line:GetText()
    if issecretvalue and issecretvalue(title) then return false end
    if type(title)~="string" or title=="" then return true end
    return title:find("正在获取物品信息",1,true) or title:find("正在獲取物品資訊",1,true)
        or title:find("Retrieving item information",1,true)
        or (RETRIEVING_ITEM_INFO and title:find(RETRIEVING_ITEM_INFO,1,true))
end

local function showGearItem(state,tip,item,id,link,slot)
    tip:SetOwner(state.owner,"ANCHOR_NONE")
    tip:ClearLines()
    local function draw(method,...)
        if not method then return false end
        local ok,result=pcall(method,tip,...)
        return ok and result~=false and not waiting(tip)
    end
    if slot and draw(tip.SetInventoryItem,"player",slot) then return end
    if link and draw(tip.SetHyperlink,link) then return end
    -- Never substitute a plain ID for a random suffix or enchanted link.
    if not link and id and draw(tip.SetItemByID,id) then return end
    tip:ClearLines()
    local title=item and item.name and UI.ColoredItemName(item) or link and link:match("|h%[(.-)%]|h")
    tip:SetText(title or ("物品 #"..tostring(id or "?")),1,1,1)
    if item and item.stats and G.FormatStatShort then
        local parts={}
        for stat,value in pairs(item.stats) do
            if type(value)=="number" and value>0 then
                local s=G.FormatStatShort(stat,value)
                if s then parts[#parts+1]=s end
            end
        end
        table.sort(parts)
        if #parts>0 then tip:AddLine(table.concat(parts," · "),.66,.89,.78,true) end
    end
    tip:AddLine("暂用已记录的装备信息",.68,.77,.87)
    if id then state.pending[id]=true end
end

local function EnsureTooltips()
    if not auctionTip then
        auctionTip = CreateFrame("GameTooltip", "AllSetAuctionTip", UIParent, "GameTooltipTemplate")
        equippedTip = CreateFrame("GameTooltip", "AllSetEquippedTip", UIParent, "GameTooltipTemplate")
    end
end

function G.HideAllTooltips()
    stopComparison()
    if auctionTip then auctionTip:Hide() end
    if equippedTip then equippedTip:Hide() end
    GameTooltip:Hide()
end

local function renderComparison(state)
    local owner,item,slotIndex,candData=state.owner,state.item,state.slot,state.cand
    state.pending={}

    local sIdx = slotIndex or 1
    if sIdx == 0 then
        local slots = G.locations and G.locations[item.loc]
        sIdx = (slots and slots[1]) or 1
    end
    local invSlot = G.inventorySlots and G.inventorySlots[sIdx]

    local id=item.id or tonumber(item.link and item.link:match("item:(%d+)"))
    showGearItem(state,auctionTip,item,id,item.link)
    if candData and candData.needsMainHand then
        auctionTip:AddLine("当前使用双手武器，未找到可搭配的单手主手。", 1, 0.82, 0.36)
    elseif candData and candData.unscored then
        auctionTip:AddLine("当前专精未评分，请查看物品效果。", 0.82, 0.88, 0.95)
    elseif candData then
        local activeSpec = G.GetActiveGearSpec and G.GetActiveGearSpec()
        auctionTip:AddLine(" ")
        local dStr
        if candData.isEmptySlot and (candData.delta or 0) > 0.05 then
            dStr = ("|c%s空位提升|r"):format(UI.HEX.up)
        elseif type(candData.pct) == "number" then
            if candData.pct >= 1 then
                dStr = ("|c%s+%d%%|r (|c%s%+.1f|r)"):format(UI.HEX.up, candData.pct, UI.HEX.up, candData.delta or 0)
            elseif candData.pct <= -1 then
                dStr = ("|c%s%d%%|r (%.1f)"):format(UI.HEX.dim, candData.pct, candData.delta or 0)
            else
                dStr = ("|c%s±0%%|r"):format(UI.HEX.dim)
            end
        elseif (candData.delta or 0) >= 0 then
            dStr = ("|c%s%+.1f|r"):format(UI.HEX.up, candData.delta or 0)
        else
            dStr = ("|c%s%.1f|r"):format(UI.HEX.dim, candData.delta or 0)
        end
        local spPrefix = activeSpec and (activeSpec.short .. "评分") or "配装评分"
        auctionTip:AddDoubleLine(
            ("%s |cffffffff%.1f|r  %s"):format(spPrefix, candData.score or 0, dStr),
            item.price and UI.Money(item.price) or "",
            0.75, 0.80, 0.88, 1, 1, 1
        )

        local bisRk = activeSpec and G.GetPreBisRank and G.GetPreBisRank(item.id, activeSpec) or nil
        if bisRk and bisRk <= 4 then
            auctionTip:AddLine(("P1 团本前 BIS：第 %d 顺位推荐（%s）"):format(bisRk, activeSpec.name), 0.42, 0.84, 1.0)
        end

        -- Multi-spec upgrade breakdown across player's class (mirrors DungeonsForeverGear tooltip)
        local specRows = G.ScoreItemAllClassSpecs and G.ScoreItemAllClassSpecs(item, sIdx) or nil
        if specRows and #specRows > 1 then
            local function FmtSpecPct(p, isEmpty)
                if isEmpty then return ("|c%s空位|r"):format(UI.HEX.up) end
                if type(p) ~= "number" then return ("|c%s—|r"):format(UI.HEX.dim) end
                if p >= 1 then return ("|c%s+%d%%|r"):format(UI.HEX.up, p) end
                if p <= -1 then return ("|cffff7070%d%%|r"):format(p) end
                return ("|c%s±0%%|r"):format(UI.HEX.dim)
            end
            auctionTip:AddLine("全专精提升对比", 0.94, 0.82, 0.42)
            for i = 1, #specRows do
                local sr = specRows[i]
                local isCur = activeSpec and sr.spec.key == activeSpec.key
                local mark = isCur and "|cffffd24d★ |r" or "   "
                local rightStr
                if sr.isPair then
                    rightStr = ("#1 %s · #2 %s"):format(FmtSpecPct(sr.p1, sr.empty1), FmtSpecPct(sr.p2, sr.empty2))
                else
                    rightStr = FmtSpecPct(sr.pct, sr.empty)
                end
                auctionTip:AddDoubleLine(mark .. sr.spec.short, rightStr, 0.88, 0.92, 0.98, 1, 1, 1)
            end
        end

        auctionTip:AddLine("左键勾选/取消 · 右键单买 · Shift+左键发送链接", 0.56, 0.64, 0.74)
    end
    auctionTip:Show()

    local hasEq = invSlot and GetInventoryItemLink("player", invSlot)
    local eqID=invSlot and GetInventoryItemID and GetInventoryItemID("player",invSlot)
        or tonumber(hasEq and hasEq:match("item:(%d+)"))
    if hasEq or eqID then
        local eqObj = G.equipped and G.equipped[sIdx]
        if eqObj and (eqID and eqObj.id~=eqID or hasEq and eqObj.link and eqObj.link~=hasEq) then eqObj=nil end
        showGearItem(state,equippedTip,eqObj,eqID,hasEq,invSlot)
        equippedTip:AddLine(" ")
        equippedTip:AddDoubleLine(
            "当前装备 · " .. (G.slots[sIdx] or ""),
            eqObj and ("评分 %.1f"):format(eqObj.score or 0) or "",
            0.75, 0.80, 0.88, 1, 1, 1
        )
    else
        equippedTip:SetOwner(owner,"ANCHOR_NONE")
        equippedTip:ClearLines()
        equippedTip:SetText("当前装备 · " .. (G.slots[sIdx] or ""), 1, 1, 1)
        equippedTip:AddLine("该部位未装备（评分 0.0）", 0.72, 0.76, 0.82)
    end
    equippedTip:Show()

    local cx, cy = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    local totalW = auctionTip:GetWidth() + equippedTip:GetWidth() + 8
    local maxH = math.max(auctionTip:GetHeight(), equippedTip:GetHeight())
    local left = cx + 18
    if left + totalW > UIParent:GetWidth() - 8 then
        left = cx - totalW - 18
    end
    left = math.max(8, math.min(left, UIParent:GetWidth() - totalW - 8))
    local top = math.min(UIParent:GetHeight() - 8, math.max(maxH + 8, cy - 12))

    auctionTip:ClearAllPoints()
    auctionTip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    equippedTip:ClearAllPoints()
    equippedTip:SetPoint("TOPLEFT", auctionTip, "TOPRIGHT", 6, 0)
end

local function refreshComparison(state)
    if comparison~=state or state.rendering then return end
    local owner=state.owner
    if owner.IsVisible and not owner:IsVisible() or owner.IsMouseOver and not owner:IsMouseOver()
        or state.row and (not owner._cand or owner._cand.item~=state.item or owner._cand.slotIndex~=state.slot)
        or owner._gearIndex and (not G.chosen or G.chosen[owner._gearIndex]~=state.item) then
        stopComparison()
        auctionTip:Hide();equippedTip:Hide()
        return
    end
    if state.row then state.cand=owner._cand end
    state.rendering=true
    renderComparison(state)
    if next(state.pending) and state.tries<5 then
        if not itemEvents then
            itemEvents=CreateFrame("Frame")
            itemEvents:SetScript("OnEvent",function(_,_,id,success)
                local current=comparison
                if not current or current.rendering or not current.pending[id] or not success then return end
                warmRequests[id]=nil
                if current.queued then return end
                current.queued=true
                C_Timer.After(0,function()
                    current.queued=false
                    if comparison==current and current.tries<5 then
                        current.tries=current.tries+1
                        refreshComparison(current)
                    end
                end)
            end)
        end
        itemEvents:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        pcall(itemEvents.RegisterEvent,itemEvents,"ITEM_DATA_LOAD_RESULT")
        for id in pairs(state.pending) do
            if not state.requested[id] then
                state.requested[id]=true
                G.WarmGearItem(id)
            end
        end
    else stopComparison() end
    state.rendering=false
end

function G.ShowDualTooltips(owner,item,slotIndex,candData)
    G.HideAllTooltips()
    if not owner or not item or not (item.link or item.id) then return end
    EnsureTooltips()
    local state={owner=owner,item=item,slot=slotIndex,cand=candData,row=owner._cand~=nil,tries=0,requested={}}
    comparison=state
    refreshComparison(state)
    -- A cached ID can still have a pending hyperlink. Keep only one retry
    -- queued at a time and cancel the chain on a new hover or successful load.
    local delays={.12,.3,.8,1.6,3}
    local function retry()
        if comparison~=state then return end
        state.tries=state.tries+1
        refreshComparison(state)
        if comparison==state then C_Timer.After(delays[state.tries+1],retry) end
    end
    if comparison==state then C_Timer.After(delays[1],retry) end
end

function G.ShowSupplyTooltip(owner, entry)
    G.HideAllTooltips()
    if not entry or not entry.item then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if entry.item.id then
        GameTooltip:SetItemByID(entry.item.id)
    elseif entry.item.link then
        GameTooltip:SetHyperlink(entry.item.link)
    end
    GameTooltip:AddLine(" ")
    local bag = entry.bagCount or 0
    local bank = entry.bankCount or 0
    GameTooltip:AddDoubleLine(
        ("背包 %d%s"):format(bag, bank > 0 and (" · 银行/邮 " .. bank) or ""),
        entry.hasPrice and UI.Money(entry.price) or "|cff8190a4暂无行情|r",
        0.74, 0.82, 0.90, 1, 1, 1
    )
    if entry.isRaidSupply then
        GameTooltip:AddLine(("目标数量：%d · 仍需补买：%d"):format(entry.targetQty or 1, entry.needQty or 0), 0.50, 0.86, 0.98)
        local cg = entry.choiceGroup
        if cg and cg.options then
            GameTooltip:AddLine(" ")
            local modeLbl = cg.isManual and " |cff69d9ff[手动自选]|r" or " |cff57e094[自动最省]|r"
            GameTooltip:AddLine("互斥比价 · " .. (cg.name or "") .. modeLbl, 1.0, 0.84, 0.36)
            if cg.summary and cg.summary ~= "" then
                GameTooltip:AddLine(cg.summary, 0.72, 0.80, 0.90, true)
            end
            for _, opt in ipairs(cg.options) do
                if (not opt.budgetOnly) or opt.isWinner then
                    local mark = opt.isWinner and "|cff57e094★ |r" or "   "
                    local rightStr
                    if cg.matchWeapon then
                        rightStr = opt.isWinner and (cg.isManual and "|cff69d9ff手动指定|r" or "|cff57e094匹配当前武器|r") or "|cff8190a4未装备该类型|r"
                    elseif opt.allPriced then
                        if opt.isWinner and cg.isManual then
                            local diff = opt.deltaCopper or 0
                            rightStr = UI.Money(opt.totalPrice) .. (diff > 0 and (" |cff69d9ff(自选 · 贵" .. UI.Money(diff) .. ")|r") or " |cff69d9ff(自选 · 最省)|r")
                        elseif opt.isWinner then
                            rightStr = UI.Money(opt.totalPrice) .. " |cff57e094(最省)|r"
                        elseif opt.isCheapest then
                            rightStr = UI.Money(opt.totalPrice) .. " |cff57e094(当前最省)|r"
                        else
                            local diff = opt.deltaCopper or 0
                            rightStr = UI.Money(opt.totalPrice) .. (diff > 0 and (" |cff8190a4(贵" .. UI.Money(diff) .. ")|r") or "")
                        end
                    else
                        rightStr = opt.isWinner and "|cff8190a4默认推荐(待扫AH)|r" or "|cff8190a4待扫AH|r"
                    end
                    GameTooltip:AddDoubleLine(mark .. (opt.label or ""), rightStr, 0.92, 0.96, 1.0, 1, 1, 1)
                end
            end
            GameTooltip:AddLine("点击本行「换方案」按钮可随时自由切换组合或恢复自动最省", 0.50, 0.86, 0.98)
        end
        if entry.def and entry.def.eng then
            local isEng = G.prepRaidStats and G.prepRaidStats.isEngineer
            GameTooltip:AddLine(isEng and "专业识别：你已学习工程学，可直接使用" or "专业要求：需要工程学（非工程请选安全型号灵巧炸药 / 简易投掷瑟银手榴弹）",
                isEng and 0.34 or 1.0, isEng and 0.90 or 0.74, isEng and 0.58 or 0.36, true)
        elseif entry.def and entry.def.noEng then
            GameTooltip:AddLine("免工程专用：全职业均可直接使用，无需学习工程学", 0.34, 0.90, 0.58, true)
        end
        if entry.isP2 then
            GameTooltip:AddLine("开放阶段：P2+ 内容（当前 P1 阶段尚未开放）", 1.0, 0.72, 0.34, true)
        end
    end
    GameTooltip:AddLine("左键勾选/取消 · 右键单买 · Shift+左键发链接", 0.56, 0.64, 0.74)
    GameTooltip:Show()
end

-------------------------------------------------------------------------------
-- Shared Spec & Role Profile Dropdowns
-------------------------------------------------------------------------------
function G.ShowSpecDropdown(anchor, onChanged)
    local db = G.EnsurePrepDB()
    local curAuto = db.prepSpecAuto
    local curKey = G.GetActivePrepSpecKey()
    local detSpec = G.PREP_SPEC_BY_KEY[G.DetectPrepSpecKey()]

    local entries = {
        {
            text = "★ 自动识别天赋",
            sub = detSpec and detSpec.name or "",
            checked = curAuto,
            onClick = function()
                G.SetPrepSpecKey("auto")
                if onChanged then onChanged() end
                G.RefreshUI()
            end,
        },
    }

    local byClass = {}
    for _, sp in ipairs(G.PREP_SPECS or {}) do
        byClass[sp.class] = byClass[sp.class] or {}
        byClass[sp.class][#byClass[sp.class] + 1] = sp
    end

    for _, cls in ipairs(CLASS_ORDER) do
        local list = byClass[cls]
        if list and #list > 0 then
            local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
            local cName = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or CLASS_LOC_FALLBACK[cls] or cls
            entries[#entries + 1] = { isHeader = true, text = "— " .. cName .. " —" }
            for _, sp in ipairs(list) do
                local colPrefix = cc and ("|c%s"):format(UI.ToHex(cc.r, cc.g, cc.b)) or "|cffffffff"
                local specKey = sp.key
                local roleText = (sp.profileKey == "tank_plate" or sp.profileKey == "tank_bear") and "坦克"
                    or (sp.profileKey == "healer" and "治疗" or "输出")
                entries[#entries + 1] = {
                    text = colPrefix .. sp.name .. "|r",
                    sub = roleText,
                    checked = (not curAuto and curKey == specKey),
                    onClick = function()
                        G.SetPrepSpecKey(specKey)
                        if onChanged then onChanged() end
                        G.RefreshUI()
                    end,
                }
            end
        end
    end

    UI.ShowDropdown(anchor, entries, 248, "TOPLEFT")
end

function G.ShowGearSpecDropdown(anchor, onChanged)
    local db = AllSetDB
    local _, playerClass = UnitClass("player")
    local detKey = G.DetectBestGearSpecKey and G.DetectBestGearSpecKey() or "WARRIOR:arms"
    local detSpec = G.GEAR_SPEC_BY_KEY and G.GEAR_SPEC_BY_KEY[detKey]
    local activeSpec = G.GetActiveGearSpec and G.GetActiveGearSpec()
    local curKey = activeSpec and activeSpec.key or detKey

    local entries = {
        {
            text = "★ 自动识别天赋",
            sub = detSpec and detSpec.name or "",
            checked = db and db.autoProfile,
            onClick = function()
                db.autoProfile = true
                if G.InvalidateSpecCache then G.InvalidateSpecCache() end
                db.gearSpecKey = G.DetectBestGearSpecKey()
                db.profileKey = G.DetectBestProfileKey()
                if G.Rank then G.Rank() end
                if onChanged then onChanged() end
                G.RefreshUI()
            end,
        },
    }

    local classSpecs = (G.GEAR_SPECS_BY_CLASS and G.GEAR_SPECS_BY_CLASS[playerClass]) or G.GEAR_SPECS or {}
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[playerClass]
    local colPrefix = cc and ("|c%s"):format(UI.ToHex(cc.r, cc.g, cc.b)) or "|cffffffff"
    local cName = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[playerClass]) or CLASS_LOC_FALLBACK[playerClass] or "本职业"
    entries[#entries + 1] = { isHeader = true, text = "— " .. cName .. "专精权重 —" }

    for _, sp in ipairs(classSpecs) do
        local spKey = sp.key
        local spProf = sp.profileKey
        local roleText = (sp.role == "tank" and "坦克") or (sp.role == "heal" and "治疗") or "输出"
        entries[#entries + 1] = {
            text = colPrefix .. sp.name .. "|r",
            sub = sp.short .. " · " .. roleText,
            checked = (db and not db.autoProfile and curKey == spKey),
            onClick = function()
                db.autoProfile = false
                db.gearSpecKey = spKey
                if spProf then db.profileKey = spProf end
                if G.Rank then G.Rank() end
                if onChanged then onChanged() end
                G.RefreshUI()
            end,
        }
    end
    UI.ShowDropdown(anchor, entries, 246, "TOPLEFT")
end

function G.ShowRoleProfileDropdown(anchor, onChanged)
    local db = AllSetDB
    local detKey = G.DetectBestProfileKey and G.DetectBestProfileKey() or "str_2h"
    local detProf = G.profiles and G.profiles[G.profileByKey and G.profileByKey[detKey] or 1]

    local entries = {
        {
            text = "★ 自动匹配天赋",
            sub = detProf and detProf.name or "",
            checked = db and db.autoProfile,
            onClick = function()
                db.autoProfile = true
                db.profileKey = G.DetectBestProfileKey()
                if G.Rank then G.Rank() end
                if onChanged then onChanged() end
                G.RefreshUI()
            end,
        },
    }
    for _, p in ipairs(G.profiles or {}) do
        local pKey = p.key
        entries[#entries + 1] = {
            text = p.name,
            sub = p.desc or "",
            checked = (db and not db.autoProfile and db.profileKey == pKey),
            onClick = function()
                db.autoProfile = false
                db.profileKey = pKey
                if G.Rank then G.Rank() end
                if onChanged then onChanged() end
                G.RefreshUI()
            end,
        }
    end
    UI.ShowDropdown(anchor, entries, 274, "TOPLEFT")
end

-------------------------------------------------------------------------------
-- Auction House Auto-Docking (Preserves FojjiCore Side Column Safety)
-------------------------------------------------------------------------------
local function ScreenRect(f)
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if not (l and r and t and b) then return nil end
    if issecretvalue and (issecretvalue(l) or issecretvalue(r) or issecretvalue(t) or issecretvalue(b)) then
        return nil
    end
    local s = f:GetEffectiveScale()
    return l * s, r * s, t * s, b * s
end

local function SideNeighbours(ah)
    local _, ahR, ahT = ScreenRect(ah)
    local found = {}
    if not ahR then return found end
    local u = ah:GetEffectiveScale()
    local function consider(f)
        if not f or f == sideBtn or f == win or (f.IsForbidden and f:IsForbidden())
           or not (f.IsShown and f:IsShown()) then
            return
        end
        for i = 1, f:GetNumPoints() do
            local _, rel = f:GetPoint(i)
            if rel == sideBtn then return end
        end
        local l, r, t, b = ScreenRect(f)
        if l and l >= ahR - 4 * u and l <= ahR + 60 * u and t <= ahT + 4 * u and t > ahT - 400 * u
           and r - l <= 200 * u and t - b <= 80 * u then
            found[#found + 1] = f
        end
    end
    for _, name in ipairs(SIDE_NEIGHBOURS) do consider(_G[name]) end
    for _, child in ipairs({ ah:GetChildren() }) do consider(child) end
    return found
end

local function PlaceSideButton(ah)
    if not sideBtn then return end
    -- Ride on the AH's own strata/level so other UI panels raised over the AH also cover this button.
    if sideBtn:GetParent() ~= ah then sideBtn:SetParent(ah) end
    sideBtn:SetFrameStrata(ah:GetFrameStrata())
    sideBtn:SetFrameLevel(ah:GetFrameLevel() + 10)
    local below, lowest
    for _, f in ipairs(SideNeighbours(ah)) do
        local _, _, _, b = ScreenRect(f)
        if not lowest or b < lowest then below, lowest = f, b end
    end
    if sideBtn._host == ah and sideBtn._below == below then return end
    sideBtn._host, sideBtn._below = ah, below
    sideBtn:ClearAllPoints()
    if not (below and pcall(sideBtn.SetPoint, sideBtn, "TOPLEFT", below, "BOTTOMLEFT", 0, -4)) then
        sideBtn:ClearAllPoints()
        sideBtn:SetPoint("TOPLEFT", ah, "TOPRIGHT", 3, -4)
    end
end

local function SideColumnRight(ah)
    local _, right = ScreenRect(ah)
    if not right then return nil end
    local frames = SideNeighbours(ah)
    if sideBtn and sideBtn:IsShown() then frames[#frames + 1] = sideBtn end
    for _, f in ipairs(frames) do
        local _, r = ScreenRect(f)
        if r and r > right then right = r end
    end
    return right
end

local function ScreenScaleLimit()
    return math.max(0.01, math.min((UIParent:GetWidth() - 2 * SCREEN_PAD) / PANEL_W,
        (UIParent:GetHeight() - 2 * SCREEN_PAD) / PANEL_H))
end

local function PreferredWindowScale()
    local preferred = tonumber(AllSetDB and AllSetDB.windowScale)
    if not preferred or preferred <= 0 then
        preferred = math.min(UIParent:GetWidth() * 0.82 / PANEL_W, UIParent:GetHeight() * 0.84 / PANEL_H)
    end
    return math.min(ScreenScaleLimit(), math.max(MIN_SCALE, preferred))
end

local function DockBesideAuctionHouse(ah)
    local _, ahR, ahT = ScreenRect(ah)
    local colR = SideColumnRight(ah)
    if not (ahR and colR and win) then return false end
    local parentScale = UIParent:GetEffectiveScale()
    local gap = (colR - ahR) / parentScale + 6
    local roomW = UIParent:GetRight() - ahR / parentScale - gap - SCREEN_PAD
    local roomH = ahT / parentScale - UIParent:GetBottom() - SCREEN_PAD
    local preferred = PreferredWindowScale()
    local scale = math.min(preferred, roomW / PANEL_MIN_W, roomH / PANEL_H)
    if scale < math.min(0.8, preferred) then return false end
    local dx = gap / scale
    local w = math.min(PANEL_W, roomW / scale)
    local h = math.min(roomH / scale, math.max(PANEL_H, ah:GetHeight() * ah:GetEffectiveScale() / (parentScale * scale)))
    if dockState.besideAH and dockState.ah == ah and dockState.dx == dx and dockState.w == w
        and dockState.scale == scale and dockState.h == h then return true end
    dockState.ah, dockState.dx, dockState.w = ah, dx, w
    dockState.scale, dockState.h = scale, h
    win:ClearAllPoints()
    win:SetScale(scale)
    win:SetPoint("TOPLEFT", ah, "TOPRIGHT", dx, 0)
    win:SetSize(w, h)
    return true
end

local function PlaceFree()
    if not win then return end
    dockState.ah, dockState.dx, dockState.w = nil, nil, nil
    win:ClearAllPoints()
    win:SetScale(PreferredWindowScale())
    win:SetSize(PANEL_W, PANEL_H)
    local pos = AllSetDB and AllSetDB.windowPos
    if type(pos) == "table" and pos[1] then
        win:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else
        win:SetPoint("CENTER", 0, 20)
    end
end

local function PlaceWindow(fresh)
    if not win or scaleDrag then return end
    if fresh then dockState.besideAH = false end
    local ah = OpenAuctionHouse()
    dockState.besideAH = (ah ~= nil and DockBesideAuctionHouse(ah)) and true or false
    if not dockState.besideAH then PlaceFree() end
end

local function RelayoutBesideAH()
    local ah = OpenAuctionHouse()
    if not (ah and sideBtn) then return end
    PlaceSideButton(ah)
    if win and win:IsShown() and not scaleDrag and dockState.besideAH and not DockBesideAuctionHouse(ah) then
        dockState.besideAH = false
        PlaceFree()
    end
    if G.AuctionSuggestions then G.AuctionSuggestions.Place() end
end

local function FinishWindowScale(grip)
    local drag = scaleDrag
    if not drag then return end
    scaleDrag = nil
    grip:SetScript("OnUpdate", nil)
    if not drag.changed then return end
    AllSetDB.windowScale = win:GetScale()
    if dockState.besideAH then
        if win:IsShown() then PlaceWindow(true) end
    else
        local p, _, rp, x, y = win:GetPoint(1)
        AllSetDB.windowPos = { p, rp, x, y }
    end
end

local function UpdateWindowScale(grip)
    local drag = scaleDrag
    if not IsMouseButtonDown("LeftButton") then FinishWindowScale(grip); return end
    local x, y = GetCursorPosition()
    -- Project cursor movement onto the diagonal so horizontal and vertical drags both work.
    local change = ((x - drag.x) * drag.w + (drag.y - y) * drag.h)
        / (drag.parentScale * (drag.w * drag.w + drag.h * drag.h))
    local scale = math.min(drag.maxScale, math.max(math.min(MIN_SCALE, drag.maxScale), drag.scale + change))
    if math.abs(scale - win:GetScale()) < 0.0005 then return end
    drag.changed = true
    win:SetScale(scale)
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", drag.left / scale, drag.top / scale)
end

local function AddScaleGrip(footer)
    local grip = CreateFrame("Button", nil, footer)
    grip:SetSize(34, 34)
    grip:SetPoint("BOTTOMRIGHT", 0, 0)
    grip:SetHitRectInsets(-2, -1, -4, -1)
    grip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local texture = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
    grip:SetNormalTexture(texture .. "Up")
    grip:SetHighlightTexture(texture .. "Highlight")
    grip:SetPushedTexture(texture .. "Down")
    grip:SetScript("OnEnter", function(self)
        if scaleDrag then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:SetText(("窗口缩放 · %d%%"):format(math.floor(win:GetScale() * 100 + 0.5)))
        GameTooltip:AddLine("左键拖动调整大小 · 右键恢复自适应大小", 0.82, 0.88, 0.95)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    grip:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" then
            AllSetDB.windowScale = nil
            GameTooltip:Hide()
            PlaceWindow(true)
            return
        end
        if button ~= "LeftButton" or scaleDrag then return end
        local left, _, top = ScreenRect(win)
        if not left then return end
        UI.HideDropdown()
        GameTooltip:Hide()
        local parentScale = UIParent:GetEffectiveScale()
        local x, y = GetCursorPosition()
        left, top = left / parentScale, top / parentScale
        local w, h = win:GetWidth(), win:GetHeight()
        local room = math.min(ScreenScaleLimit(), (UIParent:GetRight() - left) / w, (top - UIParent:GetBottom()) / h)
        scaleDrag = { x = x, y = y, w = w, h = h, scale = win:GetScale(), parentScale = parentScale,
            maxScale = math.max(win:GetScale(), room), left = left - UIParent:GetLeft(), top = top - UIParent:GetTop() }
        self:SetScript("OnUpdate", UpdateWindowScale)
    end)
    grip:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then FinishWindowScale(self) end
    end)
    grip:SetScript("OnHide", FinishWindowScale)
    return grip
end

-------------------------------------------------------------------------------
-- Main Window Construction (DungeonLootCoach Atmospheric Glass Design)
-------------------------------------------------------------------------------
local function RefreshTabStyles(instant)
    local plan = G.GetUnifiedPlan()
    local miss = G.prepEnchantStats and G.prepEnchantStats.missing or 0
    local raidChecked = G.prepRaidStats and G.prepRaidStats.checked or 0
    local gearUp = 0
    if G.chosen then
        for s = 1, #(G.slots or {}) do
            if G.chosen[s] then gearUp = gearUp + 1 end
        end
    end
    local buyN = #plan.buyable + #(plan.vendors or {})
    local ar, ag, ab = UI.Accent()

    local activeBtn, tabX = nil, 0
    local count = 0
    for _, def in ipairs(TAB_DEFS) do
        if G.IsTabVisible(def.key) then count = count + 1 end
    end
    local compact = count > 6
    local wardrobeExtra = compact and G.IsTabVisible("wardrobe") and 8 or 0
    local available = win:GetWidth() - NAV_LEFT - NAV_RIGHT - SETTINGS_W - wardrobeExtra
    local tabWidth = math.min(compact and 82 or 98, math.floor(available / math.max(1, count-1)) - NAV_GAP)
    for _, def in ipairs(TAB_DEFS) do
        local b = tabButtons[def.key]
        local visible = G.IsTabVisible(def.key)
        if b then b:SetShown(visible) end
        if b and not visible then b._over = nil end
        if b and visible then
            local width = def.key == "settings" and SETTINGS_W or tabWidth
            if def.key=="wardrobe" then width=width+wardrobeExtra end
            if b:GetWidth() ~= width then b:SetWidth(width) end
            if b._tabX ~= tabX then
                b._tabX = tabX
                b:ClearAllPoints()
                b:SetPoint("BOTTOMLEFT", tabX, 0)
            end
            tabX = tabX + b:GetWidth() + NAV_GAP
            local badge = ""
            if def.key == "enchant" then
                if miss > 0 then
                    badge = (" |c%s(%d)|r"):format(UI.HEX.bad, miss)
                elseif G.prepEnchantStats and (G.prepEnchantStats.ok or 0) > 0 then
                    badge = (" |c%s(完备)|r"):format(UI.HEX.up)
                end
            elseif def.key == "supply" and raidChecked > 0 then
                badge = (" |c%s(%d)|r"):format(UI.AccentHex(0.22), raidChecked)
            elseif def.key == "gear" and gearUp > 0 then
                badge = (" |c%s(%d)|r"):format(UI.HEX.up, gearUp)
            elseif def.key == "cart" and buyN > 0 then
                badge = (" |c%s(%d)|r"):format(UI.HEX.gold, buyN)
            end
            b.label:SetText(def.label .. (compact and "" or badge))

            local isCur = (def.key == activeTab)
            if isCur then activeBtn = b end
            if not UI.PaintModernTab(b, isCur) then
                if isCur and UI.IsBlizzardTheme() then
                    b.label:SetTextColor(UI.Mix(ar, ag, ab, 0.35))
                elseif isCur then
                    b.label:SetTextColor(1, 1, 1, 1)
                elseif b._over then
                    b.label:SetTextColor(0.92, 0.96, 1.0, 0.94)
                else
                    b.label:SetTextColor(0.62, 0.70, 0.80, 0.82)
                end
            end
        end
    end
    if tabIndicator and activeBtn then
        tabIndicator:MoveTo(activeBtn, instant)
    end
end

local function RefreshScanControls()
    local canScan, scanLabel, scanMode = G.GetScanButtonState()
    lastScanLabel = scanLabel
    win.scanBtn.label:SetText(scanLabel or "扫描拍卖行")
    win.scanBtn:SetEnabled(canScan and true or false)
    local scanReady = canScan and scanMode ~= "auction_unavailable"
    win.scanBtn:SetKind(scanMode == "cancel_wait" and "danger" or (G.scanInProgress and "up" or (scanReady and "primary" or "default")))

    if G.scanInProgress then
        win.scanBar:Show()
        local ar, ag, ab = UI.Accent()
        win.scanBar:SetStatusBarColor(ar, ag, ab, 0.95)
        win.scanBar:SetValue(math.max(0.05, math.min(1, G.scanProgress or 0.05)))
    else
        win.scanBar:Hide()
    end
end

function G.RefreshScanStatus()
    if not win or not win:IsShown() then return end
    RefreshScanControls()
    if G.message and activeTab ~= "wardrobe" then
        win.summaryText:SetText(("|c%s%s|r"):format(UI.AccentHex(0.25), G.message))
    end
end

local function RefreshHeaderAndFooter()
    if not win then return end
    local plan = G.GetUnifiedPlan()
    if toast.text and GetTime() - toast.at >= 6 then toast.text = nil end
    RefreshScanControls()

    -- Theme switcher label
    local curTheme = UI.GetTheme()
    local themeLabel = "现代玻璃"
    for _, t in ipairs(UI.THEME_LIST) do
        if t.key == curTheme then themeLabel = t.name break end
    end
    win.themeBtn.label:SetText("皮肤:" .. themeLabel)

    -- Status / Toast line in persistent footer
    local gdb = G.GetCatalogDB and G.GetCatalogDB()
    local age = G.ScanAge(gdb and (gdb.gearVerifiedAt or gdb.fullGearScannedAt or gdb.scanned))
    lastScanAge = age

    if activeTab == "wardrobe" and not (toast.text and (GetTime() - toast.at) < 6) then
        local W = G.Wardrobe
        local subN = W and W.SubscribedCount and W.SubscribedCount() or 0
        if subN > 0 then
            local trackedN = W and W.Tracked and #W.Tracked() or 0
            local pinStr = (W and W.DB and W.DB().showPins and (W.pinCount or 0) > 0) and (" · 地图标点 " .. tostring(W.pinCount) .. " 处") or ""
            win.summaryText:SetText(("幻化追踪：已订阅 |c%s%d|r 套 · 待获取 |c%s%d|r 件唯一模型%s"):format(
                UI.AccentHex(0.25), subN, trackedN > 0 and UI.HEX.gold or UI.HEX.up, trackedN, pinStr))
        else
            win.summaryText:SetText("自由试穿未解锁模型 · NPC cos · 右键收藏玩家幻化 · 多套订阅地图/AH 同模型追踪")
        end
    elseif G.scanInProgress and G.message then
        win.summaryText:SetText(("|c%s%s|r"):format(UI.AccentHex(0.25), G.message))
    elseif toast.text and (GetTime() - toast.at) < 6 then
        local hex = toast.kind == "err" and UI.HEX.bad or (toast.kind == "warn" and UI.HEX.warn or UI.HEX.up)
        win.summaryText:SetText(("|c%s%s|r"):format(hex, toast.text))
    elseif activeTab == "scenarios" then
        toast.text = nil
        win.summaryText:SetText("悬停配装图标切换已启用的方案  ·  拖动左上角方框调整位置  ·  右键方框选择自动或手动")
    elseif activeTab == "buffs" then
        toast.text = nil
        win.summaryText:SetText("增益管理偏好按角色保存  ·  调整提醒不会修改补给套餐或购物清单")
    else
        toast.text = nil
        local parts = {}
        if plan.enchantCount > 0 then parts[#parts + 1] = ("|c%s%d|r 附魔"):format(UI.AccentHex(0.25), plan.enchantCount) end
        local supplies = plan.supplyCount or plan.raidCount
        if supplies > 0 then parts[#parts + 1] = ("|c%s%d|r 补给"):format(UI.AccentHex(0.25), supplies) end
        if plan.gearCount > 0 then parts[#parts + 1] = ("|c%s%d|r 装备"):format(UI.HEX.up, plan.gearCount) end

        if plan.vendors and #plan.vendors > 0 then
            local summary = ("商人待购 |c%s%d|r 项"):format(UI.HEX.gold, #plan.vendors)
            if #plan.buyable > 0 then
                summary = summary .. ("  ·  拍卖行 |c%s%d|r 项  ·  %s"):format(
                    UI.HEX.gold, #plan.buyable, UI.ShoppingAmount(plan.buyable, plan.totalCost))
            end
            win.summaryText:SetText(summary)
        elseif #plan.buyable > 0 then
            local srcStr = #parts > 0 and ("已勾 " .. table.concat(parts, " + ") .. " → ") or ""
            win.summaryText:SetText(("%s需购 |c%s%d|r 项  ·  %s"):format(
                srcStr, UI.HEX.gold, #plan.buyable, UI.ShoppingAmount(plan.buyable, plan.totalCost)))
        elseif #plan.rows > 0 then
            win.summaryText:SetText(("|c%s已勾选项目库存均充足（或均为拾绑自备）|r"):format(UI.HEX.up))
        else
            local spec = G.GetActivePrepSpec and G.GetActivePrepSpec()
            local specStr = spec and spec.name or ""
            win.summaryText:SetText(("|c%s%s%s · 勾选附魔或补给后，一键生成原材料采购清单|r"):format(
                UI.HEX.dim, specStr, age and (" · " .. age) or ""))
        end
    end

    -- Context quick button
    local qBtn = win.quickBtn
    local shopping = activeTab ~= "settings" and activeTab ~= "scenarios" and activeTab ~= "buffs"
    local settingsNotice = activeTab == "settings" and toast.text ~= nil and (GetTime() - toast.at) < 6
    win.summaryText:SetShown(shopping or settingsNotice or activeTab=="scenarios" or activeTab=="buffs")
    qBtn:SetShown(activeTab ~= "cart" and shopping)
    win.cartJumpBtn:SetShown(activeTab ~= "cart" and shopping)
    win.buyBtn:SetShown(shopping)
    if activeTab=="buffs" then
        win.summaryText:SetPoint("RIGHT",win.footer,"RIGHT",-36,0)
        return
    end
    win.summaryText:SetPoint("RIGHT", activeTab == "cart" and win.buyBtn or qBtn, "LEFT", -10, 0)
    if activeTab == "enchant" then
        qBtn.label:SetText("全选缺失附魔")
        qBtn:SetEnabled(true)
    elseif activeTab == "supply" then
        qBtn.label:SetText("全选推荐补给")
        qBtn:SetEnabled(true)
    elseif activeTab == "gear" then
        qBtn.label:SetText("全选推荐装备")
        qBtn:SetEnabled(true)
    elseif activeTab == "wardrobe" then
        qBtn.label:SetText("收藏目标幻化")
        qBtn:SetEnabled(true)
    end

    -- Jump-to-Cart button
    win.cartJumpBtn.label:SetText(("清单 (%d)"):format(#plan.buyable + #(plan.vendors or {})))
    win.cartJumpBtn:SetKind(activeTab == "cart" and "primary" or "subtle")

    -- Primary Gold Sheen Checkout CTA
    local buyN = #plan.buyable
    local label = OpenAuctionHouse() and "一键采购" or "保存采购清单"
    if buyN > 0 then
        local amount = UI.ShoppingAmount(plan.buyable, plan.totalCost, true)
        label = ("%s %d 项 · %s"):format(label, buyN, amount)
    end
    win.buyBtn.label:SetText(label)
    local width = win.buyBtn.label.GetUnboundedStringWidth and win.buyBtn.label:GetUnboundedStringWidth()
    win.buyBtn:SetWidth(math.max(134, (width or (buyN > 0 and 196 or 90)) + 44))
    win.buyBtn:SetEnabled(buyN > 0)
end

local function OnQuickButtonClick()
    local page = G.Tabs[activeTab]
    if page and page.CheckPlan then page.CheckPlan() end
end

-- Keep the entry point in the core even when reminders are disabled.
-- Loading the page for preview must never opt the character into the HUD.
local buffPage = {}
G.Tabs.buffs = buffPage

function buffPage.Build(page)
    buffPage.host = page
    page:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if self:IsVisible() then buffPage.Refresh() end
    end)
end

function buffPage.Refresh()
    local page = buffPage.host
    if not buffPage.ready then
        local ok, problem = G.LoadModule("buffs")
        if not ok then
            if not page.problem then
                page.problem = UI.MakeLabel(page, 14, 1, .79, .42)
                page.problem:SetPoint("CENTER")
            end
            if InCombatLockdown() then
                page:RegisterEvent("PLAYER_REGEN_ENABLED")
                problem = "脱战后将自动打开增益管理。"
            end
            page.problem:SetText(problem or "增益管理暂不可用。")
            return
        end
        if page.problem then page.problem:Hide() end
        G.Buffs.BuildPage(page)
        buffPage.ready = true
    end
    local section = buffPage.request
    buffPage.request = nil
    if section then G.Buffs.SelectSection(section) else G.Buffs.RefreshSettings() end
end

function G.OpenTownSupplies()
    if not G.IsModuleEnabled("supply") or not (G.Town and G.Town.Open) then
        G.Toast("请先在设置中启用打本补给。","warn")
        return false
    end
    if InCombatLockdown() then G.Toast("脱战后再查看回城补给。","info");return false end
    if win and win:IsShown() then G.SelectTab("supply",false) else G.ToggleWindow("supply") end
    return G.Town.Open()
end

function G.OpenBuffPage(section)
    if section=="town" then return G.OpenTownSupplies() end
    if section=="blessings" and select(2,UnitClass("player"))~="PALADIN" then
        G.Toast("祝福分配仅限圣骑士。","info")
        return false
    end
    buffPage.request = section or "personal"
    if win and win:IsShown() then G.SelectTab("buffs",false) else G.ToggleWindow("buffs") end
    return buffPage.ready == true
end

function G.SelectTab(key, instant)
    key = ResolveTab(key)
    if not key or not tabPages[key] then return end
    UI.HideDropdown()
    G.HideAllTooltips()
    activeTab = key
    local mod, page = G.Tabs[key], tabPages[key]
    if mod and mod.Build and not page._allSetBuilt then
        mod.Build(page)
        page._allSetBuilt = true
    end
    -- OnShow may reset page filters. The refresh below renders their result.
    page._allSetSelecting = true
    for k, page in pairs(tabPages) do
        page:SetShown(k == key)
    end
    page._allSetSelecting = nil
    RefreshTabStyles(instant)
    RefreshHeaderAndFooter()
    if mod and mod.Refresh then mod.Refresh() end
end

function G.GetActiveTab()
    return activeTab
end

local function EnsureWindow()
    if win then return win end

    UI.SyncThemeFromDB()
    win = CreateFrame("Frame", "AllSetWindow", UIParent)
    win:SetSize(PANEL_W, PANEL_H)
    win:SetScale(PreferredWindowScale())
    win:SetClampedToScreen(true)
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    table.insert(UISpecialFrames, "AllSetWindow")

    win.bg = UI.Crisp(win:CreateTexture(nil, "BACKGROUND", nil, -4))
    win.bg:SetAllPoints()
    UI.AddBorder(win, UI.COLORS.accent[1], UI.COLORS.accent[2], UI.COLORS.accent[3], 0.66)
    UI.AddTopWash(win, 74, 0.14)
    UI.RegisterSurface(win, "window", { borderAlpha = 0.66 })

    local header = CreateFrame("Frame", nil, win)
    header:EnableMouse(true)
    local moving = false
    header:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or dockState.besideAH or scaleDrag then return end
        UI.HideDropdown()
        moving = true
        win:StartMoving()
    end)
    local function FinishMove()
        if not moving then return end
        moving = false
        win:StopMovingOrSizing()
        if dockState.besideAH then return end
        win:SetUserPlaced(false)
        local p, _, rp, x, y = win:GetPoint(1)
        if p and AllSetDB then
            AllSetDB.windowPos = { p, rp, x, y }
        end
    end
    header:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then FinishMove() end
    end)
    header:SetScript("OnHide", FinishMove)

    ---------------------------------------------------------------------------
    -- 56px Atmospheric Glass Header
    ---------------------------------------------------------------------------
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", 0, 0)
    header:SetHeight(56)
    win.header = header
    local headerMetal = UI.Crisp(header:CreateTexture(nil, "BACKGROUND"))
    headerMetal:SetPoint("TOPLEFT", 2, -2)
    headerMetal:SetPoint("BOTTOMRIGHT", -2, 0)
    UI.RegisterSurface(header, "titleBar", { bgTex = headerMetal })

    local emblem = CreateFrame("Frame", nil, header)
    emblem:SetSize(34, 34)
    emblem:SetPoint("LEFT", 14, 0)
    local embBg = UI.Crisp(emblem:CreateTexture(nil, "BACKGROUND"))
    embBg:SetAllPoints()
    UI.AddBorder(emblem, UI.COLORS.accent[1], UI.COLORS.accent[2], UI.COLORS.accent[3], 0.72)
    UI.RegisterSurface(emblem, "emblem", { bgTex = embBg })
    local embTex = UI.Crisp(emblem:CreateTexture(nil, "ARTWORK"))
    embTex:SetPoint("TOPLEFT", 2, -2)
    embTex:SetPoint("BOTTOMRIGHT", -2, 2)
    embTex:SetTexture(LOGO_ICON)
    embTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local eyebrow = UI.MakeLabel(header, 9, 0.50, 0.76, 1.0, 0.92)
    eyebrow:SetPoint("TOPLEFT", emblem, "TOPRIGHT", 10, -2)
    eyebrow:SetText("FOREVER PREP & GEAR")
    UI.RegisterTitle(eyebrow, true)

    local title = UI.MakeLabel(header, 15, 1, 1, 1, 0.98)
    title:SetPoint("TOPLEFT", eyebrow, "BOTTOMLEFT", 0, -2)
    title:SetText("All Set")
    UI.RegisterTitle(title, false)

    local verPill = UI.MakePill(header, G.VERSION, 16)
    verPill:SetPoint("LEFT", title, "RIGHT", 7, 0)

    -- Borderless Navigation Strip + Gliding Indicator
    local navHost = CreateFrame("Frame", nil, header)
    navHost:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", NAV_LEFT, 0)
    navHost:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -NAV_RIGHT, 0)
    navHost:SetHeight(42)
    tabIndicator = UI.CreateTabIndicator(navHost, 2)

    local tx = 0
    for _, def in ipairs(TAB_DEFS) do
        local tb = CreateFrame("Button", nil, navHost)
        local bw = def.key == "settings" and SETTINGS_W or 98
        tb:SetSize(bw, 40)
        tb:SetPoint("BOTTOMLEFT", tx, 0)
        tb._tabX = tx
        tb._key = def.key
        tb.label = UI.MakeLabel(tb, 13, 0.65, 0.72, 0.82, 0.90)
        tb.label:SetPoint("CENTER", 0, 1)
        tb.label:SetWordWrap(false)
        tb.label:SetText(def.label)
        tb:SetScript("OnEnter", function(self)
            self._over = true
            RefreshTabStyles(true)
        end)
        tb:SetScript("OnLeave", function(self)
            self._over = false
            RefreshTabStyles(true)
        end)
        tb:SetScript("OnClick", function(self)
            if self._key == "settings" and G.Tabs.settings and G.Tabs.settings.ShowOverview and G.Tabs.settings.ShowOverview() then return end
            G.SelectTab(self._key, false)
        end)
        tabButtons[def.key] = tb
        tx = tx + bw + NAV_GAP
    end

    -- Close button (top-right)
    local closeBtn = UI.MakeButton(header, 26, 26, "×", "subtle")
    closeBtn._isClose = true
    closeBtn:SetPoint("RIGHT", -12, 0)
    closeBtn.label:SetFontObject(UI.Font(15))
    closeBtn:SetScript("OnClick", function()
        if OpenAuctionHouse() and AllSetDB then
            AllSetDB.ahPanelOpen = false
        end
        win:Hide()
    end)

    -- Scan AH Split-Cell Button (Left-click smart scan / cancel slow wait; Right-click alternate mode)
    local scanBtn = UI.MakeScanButton(header, 126, 28, "扫描拍卖行", SCAN_ICON, "primary")
    scanBtn:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    scanBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    scanBtn._tipAnchor = "ANCHOR_BOTTOM"
    scanBtn._tooltipFn = function(tt)
        local _, _, curMode = G.GetScanButtonState()
        local fast = Auctionator and Auctionator.State and Auctionator.State.IncrementalScanFrameRef
        tt:SetText("拍卖行行情扫描", 1, 1, 1)
        if curMode == "cancel_wait" then
            tt:AddLine("正在等待服务器打包全量明细（大服高峰约 30-120 秒）。", 1, 0.82, 0.36, true)
            tt:AddLine("点击此按钮可立即取消等待。", 0.55, 0.92, 0.65, true)
            return
        end
        local blocked = G.GetAuctionScanBlock()
        if blocked then
            tt:AddLine(blocked, 1, 0.82, 0.36, true)
            return
        end
        local gdb = G.GetCatalogDB and G.GetCatalogDB()
        local fastAge = G.ScanAge(gdb and (gdb.consumablesScannedAt or gdb.scanned))
        local verifyAge = G.ScanAge(gdb and (gdb.gearVerifiedAt or gdb.fullGearScannedAt or gdb.scanned))
        local fullAge = G.ScanAge(gdb and (gdb.fullGearScannedAt or gdb.scanned))
        if fastAge then
            tt:AddLine("材料/补给/幻化行情：" .. fastAge, 0.45, 0.88, 0.62)
        end
        if verifyAge then
            tt:AddLine("装备在售校验：" .. verifyAge .. (fullAge and fullAge ~= verifyAge and ("（全量词缀：" .. fullAge .. "）") or ""), 0.65, 0.82, 0.96)
        end
        if not fastAge and not verifyAge then
            tt:AddLine("尚未扫描，扫描一次即可解锁全部附魔材料、药水、装备与幻化金价。", 0.80, 0.86, 0.94, true)
        end
        tt:AddLine("全量扫描读取拍卖明细，包含随机词缀装备，冷却 15 分钟。", 0.62, 0.72, 0.84, true)
        if fast then
            tt:AddLine("快速扫描更新价格，补录可确认的固定属性装备。右键可切换扫描方式。", 0.72, 0.82, 0.94, true)
        end
    end
    scanBtn:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then
            local _, _, curMode = G.GetScanButtonState()
            if curMode == "cancel_wait" then
                G.StartScan()
            elseif curMode == "incremental" then
                G.StartScan("scan")
            else
                G.StartScan("incremental")
            end
        else
            G.StartScan()
        end
    end)
    win.scanBtn = scanBtn

    -- Glowing header rule + scan progress overlay bar
    local headRule = UI.MakeGlowRule(win, 280, 0.85)
    headRule:SetPoint("TOPLEFT", 1, -56)
    headRule:SetPoint("TOPRIGHT", -1, -56)

    local scanBar = CreateFrame("StatusBar", nil, win)
    scanBar:SetPoint("TOPLEFT", 1, -55)
    scanBar:SetPoint("TOPRIGHT", -1, -55)
    scanBar:SetHeight(2)
    scanBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    scanBar:SetMinMaxValues(0, 1)
    scanBar:SetValue(0)
    scanBar:Hide()
    win.scanBar = scanBar

    ---------------------------------------------------------------------------
    -- 46px Persistent Bottom Glass Checkout Bar
    ---------------------------------------------------------------------------
    local footer = CreateFrame("Frame", nil, win)
    footer:SetPoint("BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", -1, 1)
    footer:SetHeight(46)
    local footBg = UI.Crisp(footer:CreateTexture(nil, "BACKGROUND"))
    footBg:SetAllPoints()
    local footLine = UI.Crisp(footer:CreateTexture(nil, "BORDER"))
    footLine:SetPoint("TOPLEFT", 0, 0)
    footLine:SetPoint("TOPRIGHT", 0, 0)
    footLine:SetHeight(UI.PixelUnit(footer))
    UI.RegisterSurface(footer, "bar", { bgTex = footBg, lineTex = footLine, alpha = 0.78 })
    win.footer = footer
    win.scaleGrip = AddScaleGrip(footer)

    local themeBtn = UI.MakeButton(footer, 98, 26, "皮肤:现代玻璃", "subtle")
    themeBtn:SetPoint("LEFT", 12, 0)
    themeBtn.label:SetFontObject(UI.Font(11))
    themeBtn._tipTitle = "一键热切换界面皮肤"
    themeBtn._tipBody = "点击立即在【现代玻璃 / 暴雪现代 / 暴雪怀旧】间无缝切换，无需 /reload。"
    themeBtn:SetScript("OnClick", function()
        local nxt = UI.CycleTheme()
        local nm = nxt == "glass" and "现代玻璃" or (nxt == "blizz_modern" and "暴雪现代" or "暴雪怀旧")
        G.Toast("界面皮肤已切换为：【" .. nm .. "】", "ok")
    end)
    win.themeBtn = themeBtn

    local buyBtn = UI.MakeScanButton(footer, 134, 28, "一键采购", BUY_ICON, "gold")
    buyBtn:SetPoint("RIGHT", -40, 0)
    buyBtn._tooltipFn = function(tt)
        local blocked = G.GetAuctionFeatureBlock()
        if blocked then
            tt:SetText("拍卖行采购", 1, 0.86, 0.36)
            tt:AddLine(blocked, 1, 0.82, 0.36, true)
            return
        end
        if OpenAuctionHouse() then
            tt:SetText("一键采购", 1, 0.86, 0.36)
            tt:AddLine("在 Auctionator 购物页按清单数量搜索，由你确认购买。", 0.82, 0.88, 0.95, true)
        else
            tt:SetText("保存采购清单", 1, 0.86, 0.36)
            tt:AddLine("将待购数量写入 Auctionator「" .. G.AUCTIONATOR_LIST_NAME .. "」，可在拍卖行打开。", 0.82, 0.88, 0.95, true)
        end
    end
    buyBtn:SetScript("OnClick", function() G.ExecuteUnifiedBuy() end)
    win.buyBtn = buyBtn

    local cartJumpBtn = UI.MakeButton(footer, 82, 28, "清单 (0)", "subtle")
    cartJumpBtn:SetPoint("RIGHT", buyBtn, "LEFT", -8, 0)
    cartJumpBtn:SetScript("OnClick", function() G.SelectTab("cart", false) end)
    win.cartJumpBtn = cartJumpBtn

    local quickBtn = UI.MakeButton(footer, 108, 28, "全选缺失附魔", "default")
    quickBtn:SetPoint("RIGHT", cartJumpBtn, "LEFT", -8, 0)
    quickBtn:SetScript("OnClick", OnQuickButtonClick)
    win.quickBtn = quickBtn

    local summaryText = UI.MakeLabel(footer, 12, 0.88, 0.92, 0.98, 0.94)
    summaryText:SetPoint("LEFT", themeBtn, "RIGHT", 12, 0)
    summaryText:SetPoint("RIGHT", quickBtn, "LEFT", -10, 0)
    summaryText:SetJustifyH("LEFT")
    summaryText:SetWordWrap(false)
    win.summaryText = summaryText

    ---------------------------------------------------------------------------
    -- Body Host & 4 Tab Pages
    ---------------------------------------------------------------------------
    local body = CreateFrame("Frame", nil, win)
    body:SetPoint("TOPLEFT", 14, -64)
    body:SetPoint("BOTTOMRIGHT", -14, 52)
    win.body = body

    for _, def in ipairs(TAB_DEFS) do
        local page = CreateFrame("Frame", nil, body)
        page:SetAllPoints()
        page:Hide()
        tabPages[def.key] = page
    end

    -- Default tab: Endgame players (Lv >= 55) land on 附魔体检; leveling players land on 拍卖配装
    local defaultTab = "settings"
    local order = (UnitLevel("player") or 1) >= 55 and {"enchant", "supply", "gear"} or {"gear", "supply", "enchant"}
    for _, key in ipairs(order) do
        if G.IsTabVisible(key) then defaultTab = key break end
    end
    activeTab = defaultTab

    win:SetScript("OnShow", function()
        UI.SyncThemeFromDB()
        PlaceWindow(true)
        G.FlushPendingPrep()
        if G.RefreshPrepData and not G.prepEnchantSlots then G.RefreshPrepData() end
        cachedPlan = nil
        G.SelectTab(activeTab or defaultTab, true)
        local activeMod = activeTab and G.Tabs[activeTab]
        if activeMod and activeMod.OnWindowShow then activeMod.OnWindowShow() end
        if G.UpdateSideButton then G.UpdateSideButton() end
    end)
    win:SetScript("OnHide", function()
        G.lists, cachedPlan = nil, nil
        FinishWindowScale(win.scaleGrip)
        UI.HideDropdown()
        G.HideAllTooltips()
        local activeMod = activeTab and G.Tabs[activeTab]
        if activeMod and activeMod.OnWindowHide then activeMod.OnWindowHide() end
        if G.UpdateSideButton then G.UpdateSideButton() end
    end)
    win:RegisterEvent("DISPLAY_SIZE_CHANGED")
    win:RegisterEvent("UI_SCALE_CHANGED")
    win:RegisterEvent("AUCTION_HOUSE_SHOW")
    win:RegisterEvent("AUCTION_HOUSE_CLOSED")
    win:SetScript("OnEvent", function()
        if win._layoutPending then return end
        win._layoutPending = true
        C_Timer.After(0, function()
            win._layoutPending = nil
            if win:IsShown() then
                FinishWindowScale(win.scaleGrip)
                UI.HideDropdown()
                PlaceWindow(true)
                RefreshHeaderAndFooter()
            end
        end)
    end)
    win:SetScript("OnSizeChanged", function()
        if not scaleDrag and win:IsShown() then
            C_Timer.After(0, function()
                if win and win:IsShown() then G.RefreshUI() end
            end)
        end
    end)
    win:SetScript("OnUpdate", function(self, elapsed)
        self._tick = (self._tick or 0) + elapsed
        if self._tick < 1 then return end
        self._tick = 0
        local changed = false
        if toast.text and (GetTime() - toast.at) >= 6 then changed = true end
        local _, lbl = G.GetScanButtonState()
        if lbl ~= lastScanLabel then changed = true end
        local gdb = G.GetCatalogDB and G.GetCatalogDB()
        local ageTs = gdb and (gdb.gearVerifiedAt or gdb.fullGearScannedAt or gdb.scanned)
        local ageChanged = G.ScanAge(ageTs) ~= lastScanAge
        if ageChanged then changed = true end
        if changed then RefreshHeaderAndFooter() end
        if ageChanged and (activeTab == "gear" or activeTab == "wardrobe") then
            local mod = G.Tabs[activeTab]
            if mod and mod.Refresh then mod.Refresh() end
        end
    end)

    win:Hide()
    return win
end

-------------------------------------------------------------------------------
-- Public Refresh & Toggle API
-------------------------------------------------------------------------------
function G.RefreshUI(source)
    cachedPlan = nil
    if G.Town and G.Town.RefreshNotice then G.Town.RefreshNotice() end
    if G.UpdateSideButton then G.UpdateSideButton() end
    if not win or not win:IsShown() then return end
    if G.RefreshPrepData and not G.prepEnchantSlots then G.RefreshPrepData() end

    local visibleTab = ResolveTab(activeTab)
    if visibleTab ~= activeTab then
        G.SelectTab(visibleTab, true)
        return
    end
    RefreshTabStyles(true)
    RefreshHeaderAndFooter()

    -- The scenario event loop already handles bag and equipment updates
    -- and shares the same inventory read with its automatic swap planner.
    if source == "inventory" and activeTab == "scenarios" then return end
    local mod = activeTab and G.Tabs[activeTab]
    if mod and mod.Refresh then
        mod.Refresh()
    end
end
G.draw = G.RefreshUI

function G.ToggleWindow(targetTab)
    local requestedTab = targetTab
    targetTab = ResolveTab(targetTab)
    local f = EnsureWindow()
    if targetTab and tabPages[targetTab] then
        if f:IsShown() and activeTab == targetTab and requestedTab == targetTab then
            if OpenAuctionHouse() and AllSetDB then AllSetDB.ahPanelOpen = false end
            f:Hide()
            return
        end
        activeTab = targetTab
        if OpenAuctionHouse() and AllSetDB then AllSetDB.ahPanelOpen = true end
        if not f:IsShown() then
            PlaceWindow(true)
            if dockState.besideAH then f:Show() else UI.AnimateOpen(f, { duration = 0.16, fromScale = 0.97 }) end
        else
            G.SelectTab(targetTab, false)
        end
        return
    end

    if f:IsShown() then
        if OpenAuctionHouse() and AllSetDB then AllSetDB.ahPanelOpen = false end
        f:Hide()
        return
    end
    if OpenAuctionHouse() and AllSetDB then AllSetDB.ahPanelOpen = true end
    PlaceWindow(true)
    if dockState.besideAH then
        f:Show()
    else
        UI.AnimateOpen(f, { duration = 0.16, fromScale = 0.97 })
    end
end

-------------------------------------------------------------------------------
-- Launchers: AH Right-Edge Glass Launcher, Character Sheet, Minimap & Compartment
-------------------------------------------------------------------------------
function G.UpdateSideButton()
    if not sideBtn then return end
    local up = 0
    if G.chosen then
        for s = 1, #(G.slots or {}) do
            if G.chosen[s] then up = up + 1 end
        end
    end
    local miss = G.prepEnchantStats and G.prepEnchantStats.missing or 0
    local cnt = ((UnitLevel("player") or 1) >= 55 and miss > 0) and miss or (up > 0 and up or miss)
    local isOpen = (win ~= nil and win:IsShown()) and true or false
    local badge = cnt > 0 and (" |c%s%d|r"):format(miss > 0 and UI.HEX.bad or UI.HEX.up, cnt) or ""
    sideBtn.label:SetText("备战" .. badge)
    sideBtn:SetKind(isOpen and "gold" or "primary")
    if G.AuctionSuggestions and sideBtn:IsShown() then
        G.AuctionSuggestions.Update(OpenAuctionHouse(), sideBtn, win)
    end
end

local function EnsureSideButton()
    if sideBtn then return sideBtn end
    sideBtn = UI.MakeScanButton(UIParent, 108, 34, "备战", LOGO_ICON, "primary")
    sideBtn._tipAnchor = "ANCHOR_RIGHT"
    sideBtn._tooltipFn = function(tt)
        tt:SetText("All Set", 1, 1, 1)
        tt:AddLine("点击在拍卖行右侧打开/收起备战与配装面板", 0.80, 0.86, 0.94, true)
        local miss = G.prepEnchantStats and G.prepEnchantStats.missing or 0
        if miss > 0 then
            tt:AddLine(("附魔体检：当前有 %d 个部位未附魔"):format(miss), 1.0, 0.46, 0.42)
        end
        local up = 0
        if G.chosen then
            for s = 1, #(G.slots or {}) do if G.chosen[s] then up = up + 1 end end
        end
        if up > 0 then
            tt:AddLine(("拍卖配装：发现 %d 个可升级部位"):format(up), 0.34, 0.88, 0.58)
        end
        tt:AddLine("斜杠命令：/prep · /bh · /fm", 0.56, 0.64, 0.74)
    end
    sideBtn:SetScript("OnClick", function() G.ToggleWindow() end)
    sideBtn:Hide()
    return sideBtn
end

local function OnAuctionHouseShow()
    local ah = OpenAuctionHouse()
    if not ah then return end
    if G.FlushPendingPrep() then cachedPlan = nil end
    EnsureSideButton()
    sideBtn._host = nil
    sideBtn:Show()
    PlaceSideButton(ah)
    local db = AllSetDB
    if win and win:IsShown() then
        PlaceWindow(true)
        if db then db.ahPanelOpen = true end
    elseif db and db.ahPanelOpen then
        EnsureWindow():Show()
    end
    G.UpdateSideButton()
    C_Timer.After(0.3, RelayoutBesideAH)
    C_Timer.After(0.8, RelayoutBesideAH)
end

local function OnAuctionHouseHide()
    if sideBtn then sideBtn:Hide() end
    if G.AuctionSuggestions then G.AuctionSuggestions.Hide() end
    if win and win:IsShown() and dockState.besideAH then win:Hide() end
end

local ahHooked = {}
local function AttachToAuctionHouse()
    local ah = OpenAuctionHouse() or _G.AuctionHouseFrame or _G.AuctionFrame
    if not ah then return end
    if not ahHooked[ah] then
        ahHooked[ah] = true
        ah:HookScript("OnShow", OnAuctionHouseShow)
        ah:HookScript("OnHide", OnAuctionHouseHide)
        -- Re-place only when the AH or a known side neighbour moves, resizes or toggles.
        ah:HookScript("OnSizeChanged", RelayoutBesideAH)
        hooksecurefunc(ah, "SetPoint", RelayoutBesideAH)
        hooksecurefunc(ah, "SetAlpha", function(_,alpha)
            if issecretvalue and issecretvalue(alpha) then return end
            if G.AuctionSuggestions and (alpha==0 or alpha==1) then
                C_Timer.After(0,G.AuctionSuggestions.Place)
            end
        end)
        for _, name in ipairs(SIDE_NEIGHBOURS) do
            local f = _G[name]
            if f then
                f:HookScript("OnShow", RelayoutBesideAH)
                f:HookScript("OnHide", RelayoutBesideAH)
            end
        end
    end
    if ah:IsShown() then OnAuctionHouseShow() end
end

local function AttachToCharacterSheet()
    local cf = _G.PaperDollFrame
    if not cf or charBtn then return end
    charBtn = UI.MakeButton(cf, 68, 20, "备战配装", "subtle")
    charBtn.label:SetFontObject(UI.Font(11))
    charBtn:SetFrameLevel((cf:GetFrameLevel() or 10) + 20)
    charBtn._tipTitle = "All Set"
    charBtn._tipBody = "检查全身附魔、打本合剂药水与拍卖行提升（/prep · /bh · /fm）"
    charBtn:SetScript("OnClick", function() G.ToggleWindow() end)
    local closeBtn = (_G.CharacterFrame and _G.CharacterFrame.CloseButton) or _G.CharacterFrameCloseButton
    if closeBtn then
        charBtn:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    else
        charBtn:SetPoint("TOPRIGHT", _G.CharacterFrame or cf, "TOPRIGHT", -36, -4)
    end
end

local function PopulateMinimapTooltip(tt)
    if not InCombatLockdown() and G.FlushPendingPrep(true) then cachedPlan = nil end
    tt:AddLine("All Set", 1, 1, 1)
    local spec = G.GetActivePrepSpec and G.GetActivePrepSpec()
    if spec then
        tt:AddLine("当前专精：" .. (spec.name or ""), 0.50, 0.78, 1.0)
    end
    local miss = G.prepEnchantStats and G.prepEnchantStats.missing or 0
    if miss > 0 then
        tt:AddLine(("附魔体检：|cffff7066%d 个部位未附魔|r"):format(miss), 1, 1, 1)
    elseif G.prepEnchantStats then
        tt:AddLine("附魔体检：|cff57e094全身已附魔|r", 1, 1, 1)
    end
    local plan = G.GetUnifiedPlan()
    if plan.vendors and #plan.vendors > 0 then
        tt:AddLine(("商人待购 %d 项"):format(#plan.vendors), 1.0, 0.84, 0.36)
    end
    if #plan.buyable > 0 then
        tt:AddLine(("待购清单：%d 项 · %s"):format(#plan.buyable, UI.ShoppingAmount(plan.buyable, plan.totalCost)), 1.0, 0.84, 0.36)
    end
    tt:AddLine(" ")
    tt:AddLine("左键：打开 / 关闭主面板（/prep · /bh）", 0.72, 0.78, 0.86)
    tt:AddLine("右键：直达「附魔体检」（/fm）", 0.72, 0.78, 0.86)
    tt:AddLine("Shift+左键：快速切换界面皮肤", 0.72, 0.78, 0.86)
end

local function OnMinimapClick(btnName)
    if btnName == "RightButton" then
        G.ToggleWindow("enchant")
    elseif IsShiftKeyDown() then
        local nxt = UI.CycleTheme()
        local nm = nxt == "glass" and "现代玻璃" or (nxt == "blizz_modern" and "暴雪现代" or "暴雪怀旧")
        G.Toast("界面皮肤已切换为：【" .. nm .. "】", "ok")
    else
        G.ToggleWindow()
    end
end

local function UpdateCustomMinimapPos(btn, angleDeg)
    if not Minimap then return end
    local rad = math.rad(angleDeg or 218)
    local rx = (Minimap:GetWidth() or 140) * 0.5 + 6
    local ry = (Minimap:GetHeight() or 140) * 0.5 + 6
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * rx, math.sin(rad) * ry)
end

local function EnsureMinimapButton()
    local db = G.EnsurePrepDB()
    if LibStub then
        local LDB = LibStub:GetLibrary("LibDataBroker-1.1", true)
        local LDBIcon = LibStub:GetLibrary("LibDBIcon-1.0", true)
        if LDB and not ldbObject then
            ldbObject = LDB:NewDataObject("AllSet", {
                type = "launcher",
                text = "All Set",
                icon = LOGO_ICON,
                OnClick = function(_, button) OnMinimapClick(button) end,
                OnTooltipShow = function(tt) PopulateMinimapTooltip(tt) end,
            })
        end
        if LDB and LDBIcon and ldbObject then
            ldbIconLib = LDBIcon
            db.minimap = db.minimap or { minimapPos = db.minimapPos or 218 }
            db.minimap.hide = db.showMinimapButton == false
            if not LDBIcon:IsRegistered("AllSet") then
                LDBIcon:Register("AllSet", ldbObject, db.minimap)
            end
            return
        end
    end

    if minimapBtn or not Minimap then return end
    local b = CreateFrame("Button", "AllSetMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(LOGO_ICON)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        PopulateMinimapTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(_, button) OnMinimapClick(button) end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function(btn)
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            local deg = math.deg(math.atan2(cy - my, cx - mx)) % 360
            if AllSetDB then AllSetDB.minimapPos = deg end
            UpdateCustomMinimapPos(btn, deg)
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

    minimapBtn = b
    UpdateCustomMinimapPos(b, db.minimapPos or 218)
    b:SetShown(db.showMinimapButton ~= false)
end

function G.ApplyMinimapButton()
    local show = AllSetDB.showMinimapButton ~= false
    if ldbIconLib then
        AllSetDB.minimap.hide = not show
        if show then ldbIconLib:Show("AllSet") else ldbIconLib:Hide("AllSet") end
    elseif minimapBtn then
        minimapBtn:SetShown(show)
    end
end

local function RegisterCompartmentEntry()
    if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
        pcall(function()
            AddonCompartmentFrame:RegisterAddon({
                text = "All Set",
                icon = LOGO_ICON,
                notCheckable = true,
                func = function(_, menuInputData)
                    OnMinimapClick(menuInputData and menuInputData.buttonName or "LeftButton")
                end,
                funcOnEnter = function(btn)
                    GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
                    PopulateMinimapTooltip(GameTooltip)
                    GameTooltip:Show()
                end,
                funcOnLeave = function() GameTooltip:Hide() end,
            })
        end)
    end
end

function G.InitUI()
    UI.SyncThemeFromDB()
    AttachToCharacterSheet()
    AttachToAuctionHouse()
    EnsureMinimapButton()
    RegisterCompartmentEntry()

    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("ADDON_LOADED")
    watcher:RegisterEvent("AUCTION_HOUSE_SHOW")
    watcher:RegisterEvent("DISPLAY_SIZE_CHANGED")
    watcher:RegisterEvent("UI_SCALE_CHANGED")
    watcher:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    watcher:SetScript("OnEvent", function(_, ev, arg1)
        if ev == "DISPLAY_SIZE_CHANGED" or ev == "UI_SCALE_CHANGED" then
            if OpenAuctionHouse() then C_Timer.After(0, RelayoutBesideAH) end
        elseif ev == "ADDON_LOADED" and arg1 == "Blizzard_AuctionHouseUI" then
            AttachToAuctionHouse()
        elseif ev == "AUCTION_HOUSE_SHOW" then
            AttachToAuctionHouse()
        elseif ev == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
            if Enum and Enum.PlayerInteractionType and arg1 == Enum.PlayerInteractionType.Auctioneer then
                AttachToAuctionHouse()
            end
        end
    end)
end

-------------------------------------------------------------------------------
-- EllesmereUI Live Skin Bridge
-------------------------------------------------------------------------------
if EllesmereUI and EllesmereUI.RegisterSkin then
    EllesmereUI.RegisterSkin("AllSet", function(S)
        UI.SetSkin(S)
        if G.RefreshUI then G.RefreshUI() end
        if S.OnLooksChanged then
            S.OnLooksChanged(function()
                UI.SetSkin(S)
                if G.RefreshUI then G.RefreshUI() end
            end)
        end
    end)
end

-------------------------------------------------------------------------------
-- Slash Commands (/prep, /bh, /fm)
-------------------------------------------------------------------------------
SLASH_ALLSET1 = "/prep"
SLASH_ALLSET2 = "/bh"
SlashCmdList.ALLSET = function(msg)
    local cmd = strtrim(msg or ""):lower()
    if cmd == "version" or cmd == "版本" then
        G.PrintVersion()
    elseif cmd == "threat" or cmd == "仇恨" then
        G.Tabs.settings.OpenThreat()
    elseif cmd == "voice" or cmd == "练级语音" then
        G.OpenBuffPage("voice")
    elseif cmd == "debuff" or cmd == "debuffs" or cmd == "减益" then
        G.OpenBuffPage("debuffs")
    elseif cmd == "check" or cmd == "团队检查" then
        G.OpenBuffPage("audit")
    elseif cmd == "town" or cmd == "回城补给" then
        G.OpenTownSupplies()
    elseif cmd == "raidcd" or cmd == "重要技能" then
        G.OpenBuffPage("raidcd")
    elseif cmd == "bless" or cmd == "祝福" then
        G.OpenBuffPage("blessings")
    elseif cmd == "buffdiag" or cmd == "增益诊断" then
        local report=G.Buffs and G.Buffs.NativeReport
        print("|cff62dbffAll Set|r  "..(report and report() or "增益管理尚未加载。"))
    elseif cmd == "buffs" or cmd == "buff" or cmd == "增益" then
        G.OpenBuffPage("personal")
    elseif cmd:match("^guard%s+split%f[%W]") then
        local name,leave,enter=cmd:match("^guard%s+split%s+(.+)%s+(%S+)%s+(%S+)$")
        if not G.IsModuleEnabled("guard") then
            G.Toast("请先开启防爆本。","warn")
        elseif G.InstanceGuard.SplitLast(name,leave,enter) then
            G.InstanceGuard.Refresh()
            G.InstanceGuard.Alert("split","已按出本和重进时间拆分记录。可在进本记录中撤销。")
        else
            G.InstanceGuard.Alert("split","未修改。请核对当前角色最近一次已结束的小队本名称和时间，已拆分的记录无需重复操作。")
        end
    elseif cmd == "guard" or cmd == "防爆本" or cmd == "别爆本" then
        G.Tabs.settings.OpenGuard()
    elseif cmd == "water" or cmd == "stone" or cmd == "做糖" or cmd == "做水" then
        local w = G.Workshop
        if w and w.classesActive and w.Gifts.Role() then
            w.Gifts.OpenPrep()
        else
            if G.GetActiveTab() ~= "settings" or not (AllSetWindow and AllSetWindow:IsShown()) then
                G.ToggleWindow("settings")
            end
            if w then w:Print("请在法师或术士角色上开启职业助手。") end
        end
    elseif cmd == "workshop" or cmd == "工坊" then
        if G.Workshop and G.Workshop.active then
            G.Workshop:OpenSettings()
        elseif G.GetActiveTab() ~= "settings" or not (AllSetWindow and AllSetWindow:IsShown()) then
            G.ToggleWindow("settings")
        end
    elseif cmd == "scene" or cmd == "场景" then
        local enabled = G.IsModuleEnabled("scenarios")
        if not enabled then G.Tabs.settings.ShowOverview() end
        G.ToggleWindow("scenarios")
        if not enabled then
            G.Toast(G.ModuleUnavailable("scenarios") or "请在「实验性功能」的自动换装一栏点「启用并打开」。", "warn")
        end
    elseif cmd == "enchant" or cmd == "ench" or cmd == "fm" then
        G.ToggleWindow("enchant")
    elseif cmd == "supply" or cmd == "raid" or cmd == "prep" then
        if AllSetDB then AllSetDB.supplySubMode = "raid" end
        G.ToggleWindow("supply")
    elseif cmd == "level" or cmd == "lv" then
        if AllSetDB then AllSetDB.supplySubMode = "level" end
        G.ToggleWindow("supply")
    elseif cmd == "gear" then
        G.ToggleWindow("gear")
    elseif cmd == "mog" or cmd == "wardrobe" or cmd == "cos" or cmd == "幻化" then
        G.ToggleWindow("wardrobe")
    elseif cmd == "settings" or cmd == "设置" then
        if not (G.Tabs.settings and G.Tabs.settings.ShowOverview and G.Tabs.settings.ShowOverview()) then G.ToggleWindow("settings") end
    elseif cmd == "cart" or cmd == "list" or cmd == "buy" then
        G.ToggleWindow("cart")
    elseif cmd == "skin glass" or cmd == "glass" then
        UI.SetTheme("glass")
        G.Toast("界面皮肤已切换为：【现代玻璃】", "ok")
    elseif cmd == "skin modern" or cmd == "modern" then
        UI.SetTheme("blizz_modern")
        G.Toast("界面皮肤已切换为：【暴雪现代】", "ok")
    elseif cmd == "skin classic" or cmd == "classic" then
        UI.SetTheme("blizz_classic")
        G.Toast("界面皮肤已切换为：【暴雪怀旧】", "ok")
    else
        G.ToggleWindow()
    end
end

SLASH_ALLSETFM1 = "/fm"
SlashCmdList.ALLSETFM = function()
    G.ToggleWindow("enchant")
end
