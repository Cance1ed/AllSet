local addonName = ...
local G = AllSetCore
local W = { revision = 0, pinCount = 0 }
G.Wardrobe = W
local TC = C_TransmogCollection
local DATA = G.WardrobeData or { sources = {}, models = {} }
local sourceCache, byVisual, byDisplay, byItem, bySlot = {}, {}, {}, {}, {}
local indexed, dbLoaded = false, false

-- The core loads this entire addon on demand. Only expand the index while
-- the character's wardrobe is enabled, keeping the packed strings for reuse.
function G.BuildWardrobeData()
    local packed = AllSetPackedWardrobeData
    if type(packed) ~= "table" or type(packed.sources) ~= "string"
        or type(packed.models) ~= "string" or type(packed.similar) ~= "string" then return nil end
    local data = {build = packed.build, sources = {}, models = {}, similar = {}}
    for line in packed.sources:gmatch("[^\n]+") do
        local fields = line:gmatch("%S+")
        local id, row = tonumber(fields()), {}
        for value in fields do row[#row + 1] = tonumber(value) end
        data.sources[id] = row
    end
    for line in packed.models:gmatch("[^\n]+") do
        local fields = line:gmatch("%S+")
        local id, slots = tonumber(fields()), {}
        for slot in fields do slots[tonumber(slot)] = tonumber(fields()) end
        data.models[id] = slots
    end
    for line in packed.similar:gmatch("[^\n]+") do
        local fields = line:gmatch("%S+")
        local id, slot = tonumber(fields()), tonumber(fields())
        local slots = data.similar[id] or {}
        local matches = {}
        for display in fields do
            matches[#matches + 1] = {tonumber(display), tonumber(fields()), tonumber(fields())}
        end
        slots[slot], data.similar[id] = matches, slots
    end
    return data
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end
W.Call = Call

local function Number(value)
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value) == "number" and value >= 0 and value < 2147483647 and value == math.floor(value) then return value end
end

local function Copy(t)
    local result = {}
    for k, v in pairs(t or {}) do result[k] = type(v) == "table" and Copy(v) or v end
    return result
end
W.Copy = Copy

local function Notify(text, kind)
    if G.Toast then G.Toast(text, kind) end
    if not (AllSetWindow and AllSetWindow:IsShown()) and DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff69b9ffAll Set|r · " .. text)
    end
end

W.slots = {
    { 1, "头部" }, { 3, "肩部" }, { 15, "披风" }, { 5, "胸部" }, { 4, "衬衣" }, { 19, "战袍" }, { 9, "手腕" },
    { 10, "手套" }, { 6, "腰带" }, { 7, "腿部" }, { 8, "鞋子" }, { 16, "主手" }, { 17, "副手" }, { 18, "远程" },
}
local validSlot = {}
for _, s in ipairs(W.slots) do validSlot[s[1]] = true end

-- Core armor/weapon slots that always carry transmog info when equipped (excludes relics/shirts/tabards/offhand holds)
local CORE_INSPECT_SLOTS = { [1] = true, [3] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true, [15] = true, [16] = true }

-- Curated iconic Classic / Forever humanoid NPCs verified in ForeverDB
W.starters = {
    { id = 68,   name = "暴风城卫兵",                 english = "Stormwind City Guard",       tag = "联盟卫兵" },
    { id = 4968, name = "吉安娜·普罗德摩尔",         english = "Lady Jaina Proudmoore",      tag = "著名英雄" },
    { id = 3976, name = "血色十字军指挥官莫格莱尼",   english = "Scarlet Commander Mograine", tag = "血色经典" },
    { id = 3977, name = "大检察官怀特迈恩（血色十字军）", english = "High Inquisitor Whitemane", tag = "血色经典" },
    { id = 1756, name = "暴风城皇家卫兵",             english = "Stormwind Royal Guard",      tag = "联盟皇家" },
    { id = 3296, name = "奥格瑞玛步兵",               english = "Orgrimmar Grunt",            tag = "部落卫兵" },
    { id = 3975, name = "赫洛德",                     english = "Herod",                      tag = "血色勇士" },
    { id = 4298, name = "血色防御者",                 english = "Scarlet Defender",           tag = "血色套装" },
    { id = 639,  name = "艾德温·范克里夫",           english = "Edwin VanCleef",             tag = "迪菲亚" },
    { id = 1748, name = "伯瓦尔·弗塔根公爵",         english = "Highlord Bolvar Fordragon",  tag = "暴风城" },
    { id = 1855, name = "提里奥·弗丁",               english = "Tirion Fordring",            tag = "银色黎明" },
    { id = 466,  name = "马库斯·乔纳森将军",         english = "General Marcus Jonathan",    tag = "暴风城" },
}
local starterByID = {}
for idx, st in ipairs(W.starters) do starterByID[st.id] = idx end

-- Subclass filter definitions by slot
local ARMOR_SLOTS = { [1] = true, [3] = true, [5] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true }
local ARMOR_SUBCLASS_OPTS = {
    { key = "all",   label = "全部护甲" },
    { key = "a:1",   label = "布甲" },
    { key = "a:2",   label = "皮甲" },
    { key = "a:3",   label = "锁甲" },
    { key = "a:4",   label = "板甲" },
    { key = "a:0",   label = "装饰/其他" },
}
local MH_SUBCLASS_OPTS = {
    { key = "all",   label = "全部主手" },
    { key = "w:7",   label = "单手剑" },
    { key = "w:8",   label = "双手剑" },
    { key = "w:0",   label = "单手斧" },
    { key = "w:1",   label = "双手斧" },
    { key = "w:4",   label = "单手锤" },
    { key = "w:5",   label = "双手锤" },
    { key = "w:15",  label = "匕首" },
    { key = "w:10",  label = "法杖" },
    { key = "w:6",   label = "长柄" },
    { key = "w:13",  label = "拳套" },
}
local OH_SUBCLASS_OPTS = {
    { key = "all",    label = "全部副手" },
    { key = "inv:14", label = "盾牌" },
    { key = "inv:23", label = "副手物品" },
    { key = "w:7",    label = "单手剑" },
    { key = "w:0",    label = "单手斧" },
    { key = "w:4",    label = "单手锤" },
    { key = "w:15",   label = "匕首" },
    { key = "w:13",   label = "拳套" },
}
local RANGED_SUBCLASS_OPTS = {
    { key = "all",   label = "全部远程" },
    { key = "w:2",   label = "弓" },
    { key = "w:3",   label = "枪械" },
    { key = "w:18",  label = "弩" },
    { key = "w:19",  label = "魔杖" },
    { key = "w:16",  label = "投掷" },
}

function W.GetSlotSubclasses(slot)
    if ARMOR_SLOTS[slot] then return ARMOR_SUBCLASS_OPTS end
    if slot == 16 then return MH_SUBCLASS_OPTS end
    if slot == 17 then return OH_SUBCLASS_OPTS end
    if slot == 18 then return RANGED_SUBCLASS_OPTS end
    return nil
end

local function MatchesSubclass(s, subFilter)
    if not subFilter or subFilter == "all" then return true end
    local kind, numStr = subFilter:match("^(%a+):(%d+)$")
    local num = tonumber(numStr)
    if not kind or not num then return true end
    if kind == "inv" then
        return s.invType == num
    elseif kind == "a" then
        -- Armor subclass: exclude weapon invTypes
        return s.invType ~= 13 and s.invType ~= 17 and s.invType ~= 21 and s.invType ~= 22 and s.subclass == num
    elseif kind == "w" then
        -- Weapon subclass: exclude Shield (14) and Holdable (23)
        return s.invType ~= 14 and s.invType ~= 23 and s.subclass == num
    end
    return true
end

function W.SubclassLabel(s)
    if not s then return "" end
    if s.invType == 14 then return "盾牌" end
    if s.invType == 23 then return "副手物品" end
    if ARMOR_SLOTS[s.slot] then
        local aNames = { [0] = "装饰", [1] = "布甲", [2] = "皮甲", [3] = "锁甲", [4] = "板甲" }
        return aNames[s.subclass] or ""
    end
    if s.slot == 16 or s.slot == 17 or s.slot == 18 then
        local wNames = {
            [0] = "单手斧", [1] = "双手斧", [2] = "弓", [3] = "枪械", [4] = "单手锤", [5] = "双手锤",
            [6] = "长柄", [7] = "单手剑", [8] = "双手剑", [10] = "法杖", [13] = "拳套", [15] = "匕首",
            [16] = "投掷", [18] = "弩", [19] = "魔杖",
        }
        return wNames[s.subclass] or ""
    end
    return ""
end

function W.IsMeleeWeapon(s)
    if not s then return false end
    local inv = s.invType
    return inv == 13 or inv == 17 or inv == 21 or inv == 22
end

function W.SheatheKind(s)
    if not W.IsMeleeWeapon(s) then return nil end
    local sh = s.sheathe or 0
    if sh == 1 or sh == 2 or sh == 4 then return "back" end
    if sh == 3 then return "hip" end
    return "hidden"
end

function W.SheatheLabel(s)
    local k = W.SheatheKind(s)
    if k == "back" then return "背挂"
    elseif k == "hip" then return "腰挂"
    elseif k == "hidden" then return "收起隐藏"
    end
    return ""
end

-------------------------------------------------------------------------------
-- Weapon Enchant Visuals & Transmog Illusions (Classic + WoW Forever 16001)
-------------------------------------------------------------------------------
W.WEAPON_ENCHANTS = {
    { effect = 1900, name = "十字军",         glow = "圣白金光环" },
    { effect = 803,  name = "烈焰武器",       glow = "炽烈橙红火焰" },
    { effect = 1894, name = "冰寒",           glow = "冰蓝寒雾雪花" },
    { effect = 1898, name = "生命偷取",       glow = "暗紫吸血光晕" },
    { effect = 1899, name = "邪恶武器",       glow = "幽绿漂浮骷髅" },
    { effect = 912,  name = "屠魔",           glow = "赤橙耀眼烈芒" },
    { effect = 2443, name = "寒冬之力",       glow = "霜蓝冰晶微光" },
    { effect = 2564, name = "敏捷 (+15)",     glow = "翠绿疾风流光" },
    { effect = 2646, name = "双手敏捷 (+25)", glow = "翠绿疾风流光" },
    { effect = 2563, name = "力量 (+15)",     glow = "冷蓝锐光" },
    { effect = 2504, name = "法术能量 (+30)", glow = "亮紫奥术流光" },
    { effect = 2505, name = "治疗能量 (+55)", glow = "圣金柔和光芒" },
    { effect = 1896, name = "超强冲击 (+9伤)", glow = "湛蓝锐光" },
    { effect = 1897, name = "超强打击 (+5伤)", glow = "湛蓝微光" },
    { effect = 2568, name = "强效智力 (+22)", glow = "暖金微光" },
    { effect = 2567, name = "强效精神 (+22)", glow = "素白柔光" },
    { effect = 853,  name = "屠兽",           glow = "炽红微光" },
    { effect = 854,  name = "元素杀手",       glow = "冰蓝电光" },
    -- WoW Forever (16001) custom weapon enchants from Data_Prep
    { effect = 7662, name = "法术冲击 (无限服)",     glow = "高阶法伤光效" },
    { effect = 8211, name = "强效法术能量 (无限服)", glow = "高阶奥术光效" },
    { effect = 8212, name = "强效治疗能量 (无限服)", glow = "高阶圣光光效" },
    { effect = 8215, name = "双手力量 (无限服)",     glow = "高阶力量光效" },
    { effect = 8217, name = "启示 (无限服)",         glow = "启示触发光效" },
    { effect = 8216, name = "洞察 (无限服)",         glow = "洞察触发光效" },
    { effect = 8721, name = "恢复 (无限服)",         glow = "恢复触发光效" },
}

local weaponEnchantByEffect = {}
for _, e in ipairs(W.WEAPON_ENCHANTS) do
    weaponEnchantByEffect[e.effect] = e
end

function W.GetWeaponEnchantName(effectID)
    effectID = Number(effectID)
    if not effectID or effectID == 0 then return nil end
    local preset = weaponEnchantByEffect[effectID]
    if preset then return preset.name end
    if G.ENCHANT_BY_EFFECT and G.ENCHANT_BY_EFFECT[effectID] and G.ENCHANT_BY_EFFECT[effectID][1] then
        local nm = G.ENCHANT_BY_EFFECT[effectID][1].name or ""
        return nm:gsub("^附魔双手武器 %- ", ""):gsub("^附魔武器 %- ", "")
    end
    return "附魔 #" .. tostring(effectID)
end

function W.GetSlotEnchantLabel(piece)
    if not piece then return nil end
    if piece.illusionID and piece.illusionID > 0 then
        if TC and TC.GetIllusionStrings then
            local nm = Call(TC.GetIllusionStrings, piece.illusionID)
            if nm and nm ~= "" then return nm end
        end
        return piece.enchantName or ("幻象 #" .. tostring(piece.illusionID))
    end
    if piece.enchantEffectID and piece.enchantEffectID > 0 then
        return piece.enchantName or W.GetWeaponEnchantName(piece.enchantEffectID)
    end
    return nil
end

local cachedHideIllusionID = nil

function W.GetHideIllusionID()
    if cachedHideIllusionID ~= nil then
        return cachedHideIllusionID > 0 and cachedHideIllusionID or nil
    end
    cachedHideIllusionID = 0
    if TC and TC.GetIllusions then
        local raw = Call(TC.GetIllusions)
        if type(raw) == "table" then
            for _, ill in ipairs(raw) do
                if ill and ill.isHideVisual and ill.sourceID and ill.sourceID > 0 then
                    cachedHideIllusionID = ill.sourceID
                    break
                end
            end
        end
    end
    return cachedHideIllusionID > 0 and cachedHideIllusionID or nil
end

function W.GetWeaponEnchants()
    local classicList, illusionList = {}, {}
    for _, e in ipairs(W.WEAPON_ENCHANTS) do
        classicList[#classicList + 1] = {
            kind = "enchant",
            enchantEffectID = e.effect,
            illusionID = 0,
            name = e.name,
            sub = e.glow,
        }
    end
    if TC and TC.GetIllusions then
        local raw = Call(TC.GetIllusions)
        if type(raw) == "table" then
            for _, ill in ipairs(raw) do
                if ill and ill.isHideVisual and ill.sourceID and ill.sourceID > 0 then
                    cachedHideIllusionID = ill.sourceID
                elseif ill and ill.sourceID and ill.sourceID > 0 then
                    local nm = TC.GetIllusionStrings and Call(TC.GetIllusionStrings, ill.sourceID)
                    if nm and nm ~= "" then
                        illusionList[#illusionList + 1] = {
                            kind = "illusion",
                            illusionID = ill.sourceID,
                            enchantEffectID = 0,
                            name = nm,
                            sub = ill.isCollected and "已解锁幻象" or "未解锁 · 可预览",
                            collected = ill.isCollected == true,
                        }
                    end
                end
            end
            table.sort(illusionList, function(a, b)
                if a.collected ~= b.collected then return a.collected end
                return a.name < b.name
            end)
        end
    end
    return classicList, illusionList
end

function W.SetWeaponEnchant(slot, preset)
    if slot ~= 16 and slot ~= 17 then return false end
    local draftSlots = W.Draft().slots
    local piece = draftSlots[slot]
    if not piece or piece.hidden or not piece.sourceID or piece.sourceID <= 0 then
        return false, "请先给该部位挑选一把武器"
    end
    if not preset then
        piece.illusionID = 0
        piece.enchantEffectID = 0
        piece.enchantName = nil
    else
        piece.illusionID = Number(preset.illusionID) or 0
        piece.enchantEffectID = Number(preset.enchantEffectID) or 0
        piece.enchantName = preset.name
    end
    W.Changed()
    return true
end

function W.SetWeaponEnchantBoth(preset)
    local draftSlots = W.Draft().slots
    local applied = 0
    for _, slot in ipairs({ 16, 17 }) do
        local p = draftSlots[slot]
        local s = p and p.sourceID and p.sourceID > 0 and W.Source(p.sourceID) or nil
        if p and not p.hidden and s and W.IsMeleeWeapon(s) then
            if not preset then
                p.illusionID = 0
                p.enchantEffectID = 0
                p.enchantName = nil
            else
                p.illusionID = Number(preset.illusionID) or 0
                p.enchantEffectID = Number(preset.enchantEffectID) or 0
                p.enchantName = preset.name
            end
            applied = applied + 1
        end
    end
    if applied > 0 then W.Changed() end
    return applied
end

function W.DB()
    -- A separate account database: AH scans replace AllSetGlobalDB wholesale.
    AllSetWardrobeDB = AllSetWardrobeDB or {}
    local db = AllSetWardrobeDB
    db.version = 1
    db.sets, db.subscribed, db.npcs = db.sets or {}, db.subscribed or {}, db.npcs or {}
    db.favorites = db.favorites or {}
    if db.trackFavorites == nil then db.trackFavorites = true end
    db.nextID = tonumber(db.nextID) or 1
    AllSetDB = AllSetDB or {}
    AllSetDB.wardrobeDraft = AllSetDB.wardrobeDraft or { slots = {}, name = "我的穿搭" }
    return db
end

local function FavoriteKey(sourceOrPiece, slot)
    if not sourceOrPiece then return nil end
    local s = sourceOrPiece.invType and sourceOrPiece or (sourceOrPiece.sourceID and W.Source(sourceOrPiece.sourceID))
    local sl = slot or (s and s.slot) or 0
    local did = sourceOrPiece.displayID or (s and s.displayID) or sourceOrPiece.visualID or sourceOrPiece.sourceID
    if not did or did == 0 then return nil end
    local sk = (sl == 16 or sl == 17) and s and W.SheatheKind(s) or nil
    return sk and (tostring(sl) .. ":" .. tostring(did) .. ":" .. sk) or (tostring(sl) .. ":" .. tostring(did))
end

function W.IsFavorite(sourceOrPiece, slot)
    local k = FavoriteKey(sourceOrPiece, slot)
    if not k then return false end
    local favs = W.DB().favorites
    return favs[k] ~= nil
end

function W.ToggleFavorite(source, slot)
    if not source or not source.sourceID or source.sourceID <= 0 then return false end
    local sl = slot or source.slot or 1
    local k = FavoriteKey(source, sl)
    if not k then return false end
    local db = W.DB()
    if db.favorites[k] then
        db.favorites[k] = nil
        W.RefreshPins()
        return false
    end
    local piece = W.Piece(source)
    piece.slot = sl
    piece.addedAt = time()
    db.favorites[k] = piece
    W.RefreshPins()
    return true
end

function W.FavoriteCount()
    local n = 0
    for _ in pairs(W.DB().favorites) do n = n + 1 end
    return n
end

function W.FavoriteProgress()
    local have, total = 0, 0
    for _, fav in pairs(W.DB().favorites) do
        if fav and fav.sourceID and fav.sourceID > 0 then
            total = total + 1
            if W.IsCollected(fav, fav.slot) then have = have + 1 end
        end
    end
    return have, total
end

function W.SetTrackFavorites(enabled)
    local db = W.DB()
    db.trackFavorites = enabled and true or false
    W.RefreshPins()
    W.Changed()
end

function W.Draft()
    W.DB()
    return AllSetDB.wardrobeDraft
end

function W.Changed()
    W.revision = W.revision + 1
    if G.Tabs and G.Tabs.wardrobe and G.Tabs.wardrobe.Refresh then G.Tabs.wardrobe.Refresh() end
    if G.RefreshUI then G.RefreshUI() end
end

-- Forever 1.60.1.71542, ChrRaceXChrModel -> ChrModel.DisplayID.
-- Key by UnitSex (2/3). Both Skyborne factions share the same two models.
W.previewRaceOrder = { 1, 3, 4, 7, 2, 5, 6, 8, 95 }
W.previewRaces = {
    [1]  = { name = "人类",     [2] = 57899, [3] = 56658 },
    [2]  = { name = "兽人",     [2] = 51894, [3] = 53762 },
    [3]  = { name = "矮人",     [2] = 49242, [3] = 53768 },
    [4]  = { name = "暗夜精灵", [2] = 54918, [3] = 54439 },
    [5]  = { name = "亡灵",     [2] = 54041, [3] = 56327 },
    [6]  = { name = "牛头人",   [2] = 55077, [3] = 56316 },
    [7]  = { name = "侏儒",     [2] = 51877, [3] = 53291 },
    [8]  = { name = "巨魔",     [2] = 59071, [3] = 59223 },
    [95] = { name = "天裔",     [2] = 139407, [3] = 139408 },
}
W.previewRaces[96] = W.previewRaces[95]

local function PreviewCopy(info)
    if type(info) ~= "table" then return end
    local raceID, sex = Number(info.raceID), Number(info.sex)
    if W.previewRaces[raceID] and (sex == 2 or sex == 3) then
        return { raceID = raceID, sex = sex }
    end
end

function W.UnitPreview(unit)
    local _, _, raceID = Call(UnitRace, unit)
    return PreviewCopy({ raceID = raceID, sex = Call(UnitSex, unit) })
end

function W.GetPreview(outfit)
    return PreviewCopy((outfit or W.Draft()).preview)
end

-- A unit token may point at somebody else by the time the wardrobe opens.
-- Keep the last inspection in memory only, never in the account's favorites.
local lastInspected
function W.LivePreviewUnit(preview)
    local request = lastInspected
    if not preview or not request or request.setID ~= W.Draft().editingSetID then return end
    local guid = Call(UnitGUID, request.unit)
    if (issecretvalue and issecretvalue(guid)) or guid ~= request.guid then return end
    local live = W.UnitPreview(request.unit)
    if live and live.raceID == preview.raceID and live.sex == preview.sex then
        return request.unit, request.setID
    end
end

function W.SetPreview(raceID, sex)
    local preview = PreviewCopy({ raceID = raceID, sex = sex })
    if raceID ~= nil and not preview then return false end
    W.Draft().preview = preview -- nil means the player's actual character, including customization.
    -- Changing the model alone must not rebuild the catalog or reset the name input.
    if W.ShowPlayer then W.ShowPlayer() end
    return true
end

function W.LoadDatabase()
    if not dbLoaded then
        dbLoaded = true
        if not ForeverDB then Call(C_AddOns and C_AddOns.LoadAddOn, "ForeverDB") end
        if not ForeverDBLocale then Call(C_AddOns and C_AddOns.LoadAddOn, "ForeverDB_Locales") end
    end
    return ForeverDB
end

function W.Name(kind, id)
    local locale = ForeverDBLocale and ForeverDBLocale.loc and ForeverDBLocale.loc[GetLocale()]
    local translated = locale and locale[kind] and locale[kind][id]
    if translated and translated ~= "" then return translated end
    if kind == "item" and C_Item then
        local n = Call(C_Item.GetItemNameByID, id)
        if n and n ~= "" then return n end
    end
    if kind == "area" and C_Map and C_Map.GetAreaInfo then
        local a = Call(C_Map.GetAreaInfo, id)
        if a and a ~= "" then return a end
    end
    local row = ForeverDB and ForeverDB[kind] and ForeverDB[kind][id]
    if type(row) == "table" and type(row[1]) == "string" and row[1] ~= "" then return row[1] end
    if kind == "npc" then return "NPC #" .. tostring(id)
    elseif kind == "quest" then return "任务 #" .. tostring(id)
    elseif kind == "obj" then return "容器 #" .. tostring(id)
    elseif kind == "area" then return "区域 #" .. tostring(id)
    end
    return "物品 #" .. tostring(id)
end

function W.NPCSubname(id)
    local locale = ForeverDBLocale and ForeverDBLocale.loc and ForeverDBLocale.loc[GetLocale()]
    local sub = locale and locale.npcsub and locale.npcsub[id]
    if sub and sub ~= "" then return sub end
    local row = ForeverDB and ForeverDB.npc and ForeverDB.npc[id]
    if type(row) == "table" and type(row[2]) == "string" and row[2] ~= "" then return row[2] end
    return nil
end

local function AddIndex(index, key, id)
    if not key or key == 0 then return end
    local list = index[key]
    if not list then
        index[key] = { id }
    else
        list[#list + 1] = id
    end
end

function W.Index()
    if indexed then return end
    indexed = true
    for sid, r in pairs(DATA.sources) do
        AddIndex(byVisual, r[2], sid)
        AddIndex(byDisplay, r[3], sid)
        AddIndex(byItem, r[1], sid)
        AddIndex(bySlot, r[4], sid)
        if r[5] == 13 and r[4] ~= 17 then
            AddIndex(bySlot, 17, sid)
        end
    end
end

local nativeCategories, nativeBySource, nativeVisuals = {}, {}, {}
-- Collection categories are independent of both inventory slots and weapon subclasses.
local categorySlots = {
    {1,1}, {2,3}, {3,15}, {4,5}, {5,4}, {6,19}, {7,9}, {8,10}, {9,6}, {10,7}, {11,8},
    {12,18,19}, {13,16,0,13}, {14,16,7,13}, {15,16,4,13}, {16,16,15,13}, {17,16,13,13},
    {18,17,nil,14}, {19,17,nil,23}, {20,16,1,17}, {21,16,8,17}, {22,16,5,17}, {23,16,10,17},
    {24,16,6,17}, {25,18,2}, {26,18,3}, {27,18,18},
}
local inventorySlots = {[1]=1,[2]=2,[3]=3,[4]=4,[5]=5,[6]=6,[7]=7,[8]=8,[9]=9,[10]=10,
    [13]=16,[14]=17,[15]=18,[16]=15,[17]=16,[19]=19,[20]=5,[21]=16,[22]=17,[23]=17,[25]=18,[26]=18,[28]=18}

function W.Source(sid)
    sid = Number(sid)
    if not sid or sid == 0 then return nil end
    if sourceCache[sid] then return sourceCache[sid] end
    local r = DATA.sources[sid]
    local entry = nativeBySource[sid]
    local info = Call(TC and TC.GetSourceInfo, sid) or (entry and entry.source)
    if not r and not info then return nil end
    local itemID = info and info.itemID or (entry and entry.source and entry.source.itemID) or (r and r[1])
    if not itemID or itemID == 0 then return nil end
    if r and r[1] ~= itemID then r = nil end
    local fdbItem = ForeverDB and ForeverDB.item and ForeverDB.item[itemID]
    local appearance = Call(TC and TC.GetAppearanceInfoBySource, sid)
    local icon, subclass
    if not r and C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, _, texture, _, sub = C_Item.GetItemInfoInstant(itemID)
        icon, subclass = texture, sub
    end
    local category = entry and entry.category
    local inv = (r and r[5]) or (info and Number(info.inventorySlot)) or (category and category[4])
    local visual = (entry and entry.appearance.visualID) or (appearance and appearance.appearanceID)
        or (info and info.visualID) or (r and r[2])
    local listed = nativeVisuals[visual]
    local owned = appearance and appearance.appearanceIsCollected
    local usable = appearance and appearance.appearanceIsUsable
    if listed then
        if listed.isCollected ~= nil then owned = listed.isCollected end
        if listed.isUsable ~= nil then usable = listed.isUsable end
        if listed.canDisplayOnPlayer == false then usable = false end
    end
    if appearance and (appearance.isAnySourceValidForPlayer == false or appearance.canDisplayOnPlayer == false) then usable = false end
    local quality = (C_Item and C_Item.GetItemQualityByID and Call(C_Item.GetItemQualityByID, itemID))
        or (fdbItem and tonumber(fdbItem[2])) or 1
    local s = {
        sourceID = sid,
        itemID = itemID,
        visualID = visual,
        displayID = r and r[3],
        slot = (r and r[4]) or inventorySlots[inv] or (category and category[2]),
        invType = inv,
        subclass = (category and category[3]) or (r and r[6]) or subclass,
        modifier = r and r[7],
        sheathe = r and r[8] or 0,
        quality = quality,
        collected = (appearance and appearance.sourceIsCollected) or (info and info.isCollected == true) or false,
        appearanceOwned = owned,
        appearanceUsable = usable,
        usable = info and info.isValidSourceForPlayer,
        canCollect = info and info.playerCanCollect,
        canDisplay = info and info.canDisplayOnPlayer,
        hidden = info and info.isHideVisual == true or false,
        error = info and info.useError,
    }
    s.unavailable = ForeverDB and ForeverDB.nyi and ForeverDB.nyi["i" .. s.itemID] == 1 or false
    s.icon = Call(TC and TC.GetSourceIcon, sid)
    s.icon = s.icon or icon
    if not s.icon and fdbItem and fdbItem[8] then s.icon = fdbItem[8] end
    s.icon = s.icon or 134400
    sourceCache[sid] = s
    return s
end

local function Fits(s, slot)
    if not s then return false end
    if s.slot == slot then return true end
    return (slot == 16 or slot == 17) and s.invType == 13
end

local function CollectedOnCharacter(s)
    if s.appearanceOwned ~= nil then
        if s.appearanceUsable ~= nil then return s.appearanceOwned and s.appearanceUsable end
        return s.appearanceOwned and s.usable ~= false and s.canDisplay ~= false
    end
    return s.collected and s.usable ~= false and s.canDisplay ~= false
end

function W.Alternatives(piece, slot)
    W.Index()
    local primary = piece.sourceID and W.Source(piece.sourceID)
    local visual = piece.visualID or (primary and primary.visualID)
    local display = piece.displayID or (primary and primary.displayID)
    local ids, seen, result = {}, {}, {}
    local function Add(id)
        if not id or seen[id] then return end
        seen[id] = true
        ids[#ids + 1] = id
    end
    if primary then Add(primary.sourceID) end
    -- Union BOTH shared displayID (identical 3D model+texture) AND official visualID!
    if display and byDisplay[display] then
        for _, id in ipairs(byDisplay[display]) do Add(id) end
    end
    if visual and byVisual[visual] then
        for _, id in ipairs(byVisual[visual]) do Add(id) end
    end
    for _, id in ipairs((visual and Call(TC and TC.GetAllAppearanceSources, visual)) or {}) do Add(id) end
    for _, id in ipairs(ids) do
        local s = W.Source(id)
        if s and Fits(s, slot) then result[#result + 1] = s end
    end
    table.sort(result, function(a, b)
        if a.collected ~= b.collected then return a.collected end
        if (a.usable == true) ~= (b.usable == true) then return a.usable == true end
        if a.unavailable ~= b.unavailable then return not a.unavailable end
        return a.sourceID < b.sourceID
    end)
    return result
end

function W.IsCollected(piece, slot)
    if piece.hidden or piece.sourceID == 0 then return true end
    for _, s in ipairs(W.Alternatives(piece, slot)) do
        -- Owned by the account is insufficient if this character cannot use it.
        if CollectedOnCharacter(s) then return true end
    end
    return false
end

function W.Piece(s)
    return {
        sourceID = s.sourceID, itemID = s.itemID, visualID = s.visualID, displayID = s.displayID,
        illusionID = 0, secondarySourceID = 0, hidden = s.hidden or nil,
    }
end

-- Iconic twin melee pairs (mainhand <-> offhand) so clicking both in either weapon tab equips them as a pair!
local TWIN_WEAPON_PARTNER = {
    [18583] = { partner = 18584, preferredSlot = 16 }, -- 埃辛诺斯战刃（右）-> 主手
    [18584] = { partner = 18583, preferredSlot = 17 }, -- 埃辛诺斯战刃（左）-> 副手
    [19865] = { partner = 19866, preferredSlot = 16 }, -- 哈卡莱战刃（主）
    [19866] = { partner = 19865, preferredSlot = 17 }, -- 哈卡莱战刃（副）
    [240922] = { partner = 240923, preferredSlot = 16 }, -- 欺诈
    [240923] = { partner = 240922, preferredSlot = 17 }, -- 表里之悖
}

local function CopyEnchantFields(dst, src)
    if not dst or not src then return end
    if (src.illusionID or 0) > 0 then
        dst.illusionID = src.illusionID
        dst.enchantName = src.enchantName
    elseif (src.enchantEffectID or 0) > 0 then
        dst.enchantEffectID = src.enchantEffectID
        dst.enchantName = src.enchantName
    end
end

function W.SetPiece(slot, sid, exactSlot)
    local s = W.Source(sid)
    if not Fits(s, slot) then return false end
    local draft = W.Draft()
    local draftSlots = draft.slots
    local pairedNote = nil

    -- Smart twin-weapon pairing (e.g. clicking Warglaive Right + Left in the same tab equips both hands!)
    if not exactSlot and (slot == 16 or slot == 17) and s.invType == 13 then
        local twin = TWIN_WEAPON_PARTNER[s.itemID]
        local cur = draftSlots[slot]
        if twin and cur and not cur.hidden and cur.itemID == twin.partner then
            local otherSlot = (slot == 16) and 17 or 16
            if twin.preferredSlot == otherSlot and Fits(s, otherSlot) then
                -- Put newly clicked weapon directly into its natural opposite hand while keeping current hand!
                local nextPiece = W.Piece(s)
                CopyEnchantFields(nextPiece, draftSlots[otherSlot] or cur)
                draftSlots[otherSlot] = nextPiece
                draft.stashedOffhand = nil
                pairedNote = "已自动将「" .. W.Name("item", s.itemID) .. "」穿到" .. (otherSlot == 17 and "副手" or "主手") .. "，双持预览中！"
                W.Changed()
                return true, pairedNote
            elseif twin.preferredSlot == slot and Fits(W.Source(cur.sourceID), otherSlot) then
                -- Move current weapon to opposite hand and put newly clicked weapon in its preferred hand!
                draftSlots[otherSlot] = Copy(cur)
                local nextPiece = W.Piece(s)
                CopyEnchantFields(nextPiece, cur)
                draftSlots[slot] = nextPiece
                draft.stashedOffhand = nil
                pairedNote = "已自动双持配对：主手「" .. W.Name("item", draftSlots[16].itemID) .. "」+ 副手「" .. W.Name("item", draftSlots[17].itemID) .. "」"
                W.Changed()
                return true, pairedNote
            end
        end
    end

    local prev = draftSlots[slot]
    local nextPiece = W.Piece(s)
    -- Preserve active weapon enchant / illusion preview when swapping between melee weapons
    if (slot == 16 or slot == 17) and prev and W.IsMeleeWeapon(s) then
        CopyEnchantFields(nextPiece, prev)
    end
    draftSlots[slot] = nextPiece
    if slot == 16 and s.invType == 17 then
        -- Two-handed mainhand temporarily stashes offhand so switching back to 1H restores it automatically
        local curOH = draftSlots[17]
        if curOH and not curOH.hidden and curOH.sourceID and curOH.sourceID > 0 then
            draft.stashedOffhand = Copy(curOH)
        end
        draftSlots[17] = { sourceID = 0, hidden = true, autoHiddenBy2H = true }
    elseif slot == 16 and s.invType ~= 17 then
        local curOH = draftSlots[17]
        if curOH and curOH.autoHiddenBy2H and draft.stashedOffhand then
            draftSlots[17] = Copy(draft.stashedOffhand)
            draft.stashedOffhand = nil
        end
    elseif slot == 17 then
        draft.stashedOffhand = nil
        local mh = draftSlots[16]
        local mhSrc = mh and mh.sourceID and mh.sourceID > 0 and W.Source(mh.sourceID) or nil
        if mhSrc and mhSrc.invType == 17 then
            draftSlots[16] = { sourceID = 0, hidden = true }
        end
    end
    W.Changed()
    return true, pairedNote
end

function W.ClearSlot(slot)
    local draft = W.Draft()
    draft.slots[slot] = { sourceID = 0, hidden = true }
    if slot == 17 then draft.stashedOffhand = nil end
    W.Changed()
end

function W.ClearAllSlots()
    local draft = W.Draft()
    draft.slots = {}
    draft.stashedOffhand = nil
    for _, def in ipairs(W.slots) do
        draft.slots[def[1]] = { sourceID = 0, hidden = true }
    end
    W.Changed()
end

function W.Save(name, slots, origin, preview)
    local db = W.DB()
    slots = slots or W.Draft().slots
    local count = 0
    for _, p in pairs(slots) do if p.sourceID and p.sourceID > 0 then count = count + 1 end end
    if count == 0 then return nil, "先选择至少一个可试穿的外观" end
    name = tostring(name or W.Draft().name or "我的穿搭"):gsub("[\r\n|]", " ")
    if #name > 180 then return nil, "套装名称过长" end
    if not name:find("%S") then name = "我的穿搭" end
    local id = db.nextID
    while db.sets[id] do id = id + 1 end
    db.nextID = id + 1
    if not origin and slots == W.Draft().slots then preview = W.Draft().preview end
    db.sets[id] = { id = id, name = name, slots = Copy(slots), created = time(), origin = origin,
        preview = PreviewCopy(preview) }
    W.Changed()
    return id
end

function W.UpdateSet(id, slots, name)
    local db = W.DB()
    local set = db.sets[id]
    if not set then return false, "套装不存在" end
    slots = slots or W.Draft().slots
    local count = 0
    for _, p in pairs(slots) do if p.sourceID and p.sourceID > 0 then count = count + 1 end end
    if count == 0 then return false, "先选择至少一个可试穿的外观" end
    if type(name) == "string" then
        name = name:gsub("[\r\n|]", " ")
        if name:find("%S") and #name <= 180 then set.name = name end
    end
    set.slots = Copy(slots)
    if not set.origin and slots == W.Draft().slots then set.preview = W.GetPreview() end
    set.updated = time()
    W.RefreshPins()
    W.Changed()
    return true
end

function W.LoadSet(id)
    local s = W.DB().sets[id]
    if not s then return false end
    AllSetDB.wardrobeDraft = { name = s.name, slots = Copy(s.slots), editingSetID = id, preview = PreviewCopy(s.preview) }
    if W.ShowPlayer then W.ShowPlayer(true) end
    W.Changed()
    return true
end

function W.Subscribe(id, enabled)
    local db = W.DB()
    if not db.sets[id] then return end
    db.subscribed[id] = enabled and true or nil
    W.RefreshPins()
    W.Changed()
end

function W.Archive(id)
    local db = W.DB()
    if db.sets[id] then db.sets[id].archived = true end
    db.subscribed[id] = nil
    W.RefreshPins()
    W.Changed()
end

function W.Sets()
    local rows = {}
    for _, s in pairs(W.DB().sets) do if not s.archived then rows[#rows + 1] = s end end
    table.sort(rows, function(a, b) return a.id > b.id end)
    return rows
end

function W.SubscribedCount()
    local db = W.DB()
    local n = 0
    for id in pairs(db.subscribed) do
        if db.sets[id] and not db.sets[id].archived then n = n + 1 end
    end
    return n
end

function W.Progress(set)
    local have, total = 0, 0
    for slot, p in pairs(set.slots or {}) do
        if p.sourceID ~= 0 and not p.hidden then
            total = total + 1
            if W.IsCollected(p, slot) then have = have + 1 end
        end
        if p.secondarySourceID and p.secondarySourceID > 0 and p.secondarySourceID ~= p.sourceID then
            total = total + 1
            if W.IsCollected({ sourceID = p.secondarySourceID }, slot) then have = have + 1 end
        end
    end
    return have, total
end

function W.Tracked(onlySetID)
    local db, rows, merged = W.DB(), {}, {}
    local function Add(piece, slot, set, secondary)
        if piece.sourceID == 0 or piece.hidden or W.IsCollected(piece, slot) then return end
        local s = W.Source(piece.sourceID)
        local key = tostring(slot) .. ":" .. tostring(piece.displayID or (s and s.displayID) or piece.visualID or piece.sourceID)
        local row = merged[key]
        if not row then
            row = { piece = piece, slot = slot, sets = {}, setIDs = {}, secondary = secondary }
            merged[key], rows[#rows + 1] = row, row
        end
        if not row.setIDs[set.id] then
            row.setIDs[set.id] = true
            row.sets[#row.sets + 1] = set.name
        end
    end
    for id in pairs(db.subscribed) do
        if not onlySetID or onlySetID == id then
            local set = db.sets[id]
            if set and not set.archived then
                for slot, p in pairs(set.slots or {}) do
                    Add(p, slot, set)
                    if p.secondarySourceID and p.secondarySourceID > 0 and p.secondarySourceID ~= p.sourceID then
                        Add({ sourceID = p.secondarySourceID }, slot, set, true)
                    end
                end
            end
        end
    end
    if (not onlySetID or onlySetID == "favorites") and db.trackFavorites ~= false then
        local favSet = { id = "favorites", name = "单件收藏" }
        for _, fav in pairs(db.favorites or {}) do
            if fav and fav.slot and fav.sourceID and fav.sourceID > 0 then
                Add(fav, fav.slot, favSet)
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.slot ~= b.slot then return a.slot < b.slot end
        return (a.piece.sourceID or 0) < (b.piece.sourceID or 0)
    end)
    return rows
end

-- Cached O(1) AH market index (merges full equipment catalog + fast browsePrices including stat-less cosmetic BoEs!)
local marketCacheRef, marketCacheScanned, marketCacheBrowse, marketCacheByID = nil, nil, nil, {}
local function GetMarketByID()
    local catalog = G.GetCatalogDB and G.GetCatalogDB()
    local items = catalog and catalog.items
    local browse = catalog and catalog.browsePrices
    local scanned = catalog and catalog.scanned
    local browseAt = catalog and catalog.browseScannedAt
    if catalog == marketCacheRef and scanned == marketCacheScanned and browseAt == marketCacheBrowse and (items ~= nil or browse ~= nil) then
        return marketCacheByID, math.max(tonumber(scanned) or 0, tonumber(browseAt) or 0)
    end
    marketCacheRef = catalog
    marketCacheScanned = scanned
    marketCacheBrowse = browseAt
    local byID = {}
    for _, item in pairs(items or {}) do
        if item.id and item.price and item.price > 0 and (not byID[item.id] or item.price < byID[item.id].price) then
            byID[item.id] = item
        end
    end
    for itemID, bp in pairs(browse or {}) do
        if bp and bp.price and bp.price > 0 and (not byID[itemID] or bp.price < byID[itemID].price) then
            local nm = bp.name or W.Name("item", itemID)
            byID[itemID] = {
                id = itemID,
                name = nm,
                baseName = bp.baseName or nm,
                price = bp.price,
                qty = bp.qty or 1,
            }
        end
    end
    marketCacheByID = byID
    return byID, math.max(tonumber(scanned) or 0, tonumber(browseAt) or 0)
end

function W.Market(sources)
    W.Index()
    local byID, scanned = GetMarketByID()
    local offers, seen = {}, {}
    for _, s in ipairs(sources) do
        local offer = byID[s.itemID]
        -- API restrictions still apply even when a cheaper shared model exists.
        local matches = true
        if offer and offer.link then
            local visual, sourceID = Call(TC and TC.GetItemInfo, offer.link)
            local offerSource = sourceID and W.Source(sourceID)
            matches = (visual == s.visualID) or (offerSource and s.displayID and offerSource.displayID == s.displayID)
            if visual == nil then
                matches = true
                for _, sid in ipairs(byItem[s.itemID] or {}) do
                    local variant = DATA.sources[sid]
                    if variant and variant[3] ~= s.displayID then matches = false; break end
                end
            end
        end
        if offer and matches and not seen[s.itemID] and s.usable ~= false and s.canCollect ~= false and not s.unavailable then
            seen[s.itemID] = true
            offers[#offers + 1] = { source = s, item = offer, scanned = scanned }
        end
    end
    table.sort(offers, function(a, b) return a.item.price < b.item.price end)
    return offers
end

local function IsDevOrTestItem(s, name)
    if s and s.unavailable then return true end
    if type(name) ~= "string" or name == "" then return true end
    if name:find("(DNT)", 1, true)
        or name:find("[PH]", 1, true)
        or name:find("UNUSED", 1, true)
        or name:find("Fast Test", 1, true)
        or name:find("Test Beatdown", 1, true)
        or name:find("Monster -", 1, true)
        or name:find("TEST", 1, true)
        or name:find("物品 #", 1, true) then
        return true
    end
    return false
end

local function StartsNonASCII(name)
    if type(name) ~= "string" or #name == 0 then return false end
    return (name:byte(1) or 0) >= 128
end

-- The wardrobe may know sources that were added after our offline catalog was built.
local function NativeSources(category)
    local id = category[1]
    if nativeCategories[id] then return nativeCategories[id] end
    local appearances = Call(TC.GetCategoryAppearances, id)
    local ids, complete = {}, true
    for _, app in ipairs(appearances or {}) do
        if app.visualID then
            nativeVisuals[app.visualID] = app
            for _, sid in ipairs(byVisual[app.visualID] or {}) do sourceCache[sid] = nil end
        end
        if app.isCollected and not app.isHideVisual and app.visualID then
            local sources = Call(TC.GetAppearanceSources, app.visualID, id)
            if not sources or #sources == 0 then sources = Call(TC.GetAllAppearanceSources, app.visualID) end
            if not sources or #sources == 0 then sources = byVisual[app.visualID] end
            if not sources or #sources == 0 then complete = false end
            for _, value in ipairs(sources or {}) do
                local source = type(value) == "table" and value or nil
                local sid = Number(source and source.sourceID or value)
                if sid and sid > 0 then
                    nativeBySource[sid] = {source=source, category=category, appearance=app}
                    sourceCache[sid] = nil
                    ids[#ids + 1] = sid
                end
            end
        end
    end
    if appearances and #appearances > 0 and complete then nativeCategories[id] = ids end
    return ids
end

local function BrowseSources(slot, subclass)
    local packaged = bySlot[slot] or {}
    if not TC or not TC.GetCategoryAppearances then return packaged end
    local ids, seen = {}, {}
    for _, sid in ipairs(packaged) do ids[#ids + 1], seen[sid] = sid, true end
    for _, category in ipairs(categorySlots) do
        local fitsSlot = category[2] == slot or (slot == 17 and category[4] == 13)
        local fitsType = not subclass or subclass == "all" or subclass:sub(1,2) == "a:"
            or subclass == "w:" .. tostring(category[3]) or subclass == "inv:" .. tostring(category[4])
        if fitsSlot and fitsType then
            for _, sid in ipairs(NativeSources(category)) do
                if not seen[sid] then ids[#ids + 1], seen[sid] = sid, true end
            end
        end
    end
    return ids
end

function W.Browse(slot, query, filter, subclassFilter, usableOnly, sheatheFilter)
    W.Index()
    query = (query or ""):lower()
    local byID = GetMarketByID()
    local slotList = BrowseSources(slot, subclassFilter)
    local isWeaponSlot = (slot == 16 or slot == 17)
    local groups, rows = {}, {}
    for i = 1, #slotList do
        local sid = slotList[i]
        local r = DATA.sources[sid]
        local live = (nativeBySource[sid] or not r) and W.Source(sid)
        local itemID = (live and live.itemID) or (r and r[1])
        if itemID then
            local name = W.Name("item", itemID)
            if query == "" or name:lower():find(query, 1, true) or tostring(itemID) == query or tostring(sid) == query then
                local s = W.Source(sid)
                if Fits(s, slot) and not s.hidden and MatchesSubclass(s, subclassFilter) then
                    local sk = isWeaponSlot and W.SheatheKind(s) or nil
                    local sheatheOK = true
                    if isWeaponSlot and sheatheFilter and sheatheFilter ~= "all" then
                        if sheatheFilter == "notback" then
                            sheatheOK = (sk ~= nil and sk ~= "back")
                        else
                            sheatheOK = (sk == sheatheFilter)
                        end
                    end
                    local owned = s.appearanceOwned
                    if owned == nil then owned = s.collected end
                    local canUse = s.usable ~= false and s.canDisplay ~= false
                    if owned and s.appearanceUsable ~= nil then canUse = s.appearanceUsable end
                    if sheatheOK and (not usableOnly or canUse) then
                        local key
                        if (filter == "collected" or not s.displayID) and s.visualID then
                            key = "visual:" .. s.visualID
                        else
                            key = tostring(s.displayID or sid) .. ":" .. (sk or "")
                        end
                        local g = groups[key]
                        local offer = byID[s.itemID]
                        local isDev = IsDevOrTestItem(s, name)
                        local isZh = StartsNonASCII(name)
                        if not g then
                            g = {
                                source = s, name = name, count = 0, collected = false, ahOffer = nil,
                                sheatheKind = sk, devJunk = isDev, hasZh = isZh,
                            }
                            groups[key], rows[#rows + 1] = g, g
                        else
                            -- Deterministic representative selection across same-model variants:
                            -- 1) real item > devJunk, 2) Chinese > English, 3) collected & usable,
                            -- 4) usable & real > restricted/event dummy (e.g. Thunderfury 19019 > iLvl45 289294!),
                            -- 5) higher quality, 6) classic lower itemID.
                            local function RepScore(src, dev, zh)
                                local sc = 0
                                if not dev then sc = sc + 100000 end
                                if zh then sc = sc + 50000 end
                                if CollectedOnCharacter(src) then sc = sc + 20000 end
                                if src.usable ~= false and src.canDisplay ~= false and not src.unavailable then sc = sc + 10000 end
                                if src.canDisplay ~= false and not src.unavailable then sc = sc + 2000 end
                                sc = sc + (src.quality or 1) * 100
                                return sc
                            end
                            local curScore = RepScore(g.source, g.devJunk, g.hasZh)
                            local newScore = RepScore(s, isDev, isZh)
                            if newScore > curScore or (newScore == curScore and (s.itemID or 9999999) < (g.source.itemID or 9999999)) then
                                g.source, g.name, g.devJunk, g.hasZh = s, name, isDev, isZh
                            end
                        end
                        g.count = g.count + 1
                        if owned then g.collected = true end
                        if offer and s.usable ~= false and s.canCollect ~= false and not s.unavailable then
                            if not g.ahOffer or offer.price < g.ahOffer.price then
                                g.ahOffer = offer
                                g.ahSource = s
                            end
                        end
                    end
                end
            end
        end
    end
    if filter == "collected" or filter == "missing" or filter == "ah" or filter == "fav" then
        local filtered = {}
        for _, row in ipairs(rows) do
            if filter == "ah" then
                if row.ahOffer then filtered[#filtered + 1] = row end
            elseif filter == "fav" then
                if W.IsFavorite(row.source, slot) then filtered[#filtered + 1] = row end
            else
                local collected = row.collected or (row.source.appearanceOwned == nil and W.IsCollected(W.Piece(row.source), slot))
                row.collected = collected
                if (filter == "collected" and collected) or (filter == "missing" and not collected) then
                    filtered[#filtered + 1] = row
                end
            end
        end
        rows = filtered
    end
    -- Stable, high-signal ordering: real localized items (by quality desc, itemID asc) first;
    -- dev/test/NYI placeholders pushed to the end so Page 1 shows real weapons immediately!
    table.sort(rows, function(a, b)
        if filter == "ah" and a.ahOffer and b.ahOffer and a.ahOffer.price ~= b.ahOffer.price then
            return a.ahOffer.price < b.ahOffer.price
        end
        if a.devJunk ~= b.devJunk then return not a.devJunk end
        if a.hasZh ~= b.hasZh then return a.hasZh end
        local qa, qb = a.source.quality or 1, b.source.quality or 1
        if qa ~= qb then return qa > qb end
        if a.source.itemID ~= b.source.itemID then return a.source.itemID < b.source.itemID end
        return a.source.sourceID < b.source.sourceID
    end)
    return rows
end

function W.SearchNPC(query)
    query = (query or ""):lower()
    local rows, seen = {}, {}
    local cachedNpcs = W.DB().npcs
    local ctypeDB = ForeverDB and ForeverDB.ctype
    local npcDB = ForeverDB and ForeverDB.npc

    local function Priority(id, name)
        local p = 0
        if cachedNpcs[id] and cachedNpcs[id].displayID and DATA.models[cachedNpcs[id].displayID] then p = p + 50 end
        if starterByID[id] then p = p + 40 end
        if ctypeDB and ctypeDB[id] and ctypeDB[id][1] == "Humanoid" then p = p + 20 end
        if query ~= "" and name:lower():sub(1, #query) == query then p = p + 15 end
        return p
    end

    local function Add(id, fallback, english, tag)
        if seen[id] then return end
        local n = fallback or W.Name("npc", id)
        local sub = W.NPCSubname(id)
        local row = npcDB and npcDB[id]
        local en = english or (row and row[1]) or ""
        local enSub = (row and row[2]) or ""
        if query == ""
            or n:lower():find(query, 1, true)
            or (sub and sub:lower():find(query, 1, true))
            or en:lower():find(query, 1, true)
            or enSub:lower():find(query, 1, true)
            or tostring(id) == query
        then
            seen[id] = true
            local cached = cachedNpcs[id]
            local hasModel = cached and cached.displayID and DATA.models[cached.displayID] ~= nil or false
            rows[#rows + 1] = {
                id = id,
                name = n,
                subname = sub or tag,
                minLv = row and row[3],
                maxLv = row and row[4],
                cachedDisplay = cached and cached.displayID,
                hasModel = hasModel,
                prio = Priority(id, n),
            }
        end
    end

    for _, n in ipairs(W.starters) do Add(n.id, n.name, n.english, n.tag) end
    for id, n in pairs(cachedNpcs) do Add(id, n.name) end
    if query ~= "" then
        local cap = 400
        for id in pairs(npcDB or {}) do
            Add(id)
            if #rows >= cap then break end
        end
        local id = tonumber(query)
        if id and id > 0 and id == math.floor(id) then Add(id) end
    end
    table.sort(rows, function(a, b)
        if a.prio ~= b.prio then return a.prio > b.prio end
        local sa, sb = starterByID[a.id], starterByID[b.id]
        if sa and sb then return sa < sb end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    if #rows > 150 then
        local trimmed = {}
        for i = 1, 150 do trimmed[i] = rows[i] end
        return trimmed
    end
    return rows
end

W.matchLabels = { [0] = "精确同模型", [1] = "共用模型 / 纹理", [2] = "部分纹理相同", [3] = "同版型 · 配色可能不同" }

function W.NPCOptions(displayID, slot)
    local model = DATA.models[displayID]
    local reference = model and model[slot]
    if not reference then return {} end
    local options, seen = {}, {}
    local function Add(candidate, kind, rank)
        if seen[candidate] then return end
        seen[candidate] = true
        local choices = W.Alternatives({ displayID = candidate }, slot)
        local source
        for _, s in ipairs(choices) do
            if not s.hidden and not s.unavailable then source = s; break end
        end
        if not source then return end
        options[#options + 1] = { source = source, kind = kind, rank = rank, reference = reference, label = W.matchLabels[kind] }
    end
    Add(reference, 0, 101)
    for _, row in ipairs((DATA.similar and DATA.similar[reference] and DATA.similar[reference][slot]) or {}) do
        Add(row[1], row[2], row[3])
    end
    table.sort(options, function(a, b)
        if a.kind ~= b.kind then return a.kind < b.kind end
        if a.rank ~= b.rank then return a.rank > b.rank end
        if a.source.collected ~= b.source.collected then return a.source.collected end
        return a.source.sourceID < b.source.sourceID
    end)
    return options
end

function W.NPCPiece(option)
    local piece = W.Piece(option.source)
    -- Keep the selected ITEM's display/visual IDs. Similar recommendations must
    -- never satisfy collection progress for the NPC's original or unrelated looks.
    piece.npcMatchKind, piece.npcReference = option.kind, option.reference
    return piece
end

function W.ApplyNPCOption(slot, option)
    if not option or not Fits(option.source, slot) then return false end
    W.Draft().slots[slot] = W.NPCPiece(option)
    W.Changed()
    return true
end

function W.MatchNPC(displayID)
    W.Index()
    local model = DATA.models[displayID]
    if not model then return nil, "该 NPC 使用独立模型，客户端未提供可拆分的服装数据" end
    local slots, matched, missing, approximate = {}, 0, {}, 0
    for _, def in ipairs(W.slots) do slots[def[1]] = { sourceID = 0, hidden = true } end
    for slot in pairs(model) do
        local choices = W.NPCOptions(displayID, slot)
        if #choices > 0 then
            slots[slot] = W.NPCPiece(choices[1])
            if choices[1].kind == 0 then matched = matched + 1 else approximate = approximate + 1 end
        else
            missing[#missing + 1] = slot
        end
    end
    table.sort(missing)
    return slots, matched, missing, approximate
end

-- Acquisition paths are provided by a separately installed, attributed database.
-- Never infer that the NPC whose look is copied drops the clothing it wears.
function W.Spots(entity)
    local db, result, seen = ForeverDB, {}, {}
    if not db or not entity then return result end
    local function Add(mapID, x, y, label, isDungeon)
        if not mapID or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return end
        local key = ("%d:%.4f:%.4f"):format(mapID, x, y)
        if seen[key] then return end
        seen[key] = true
        result[#result + 1] = { mapID = mapID, x = x, y = y, label = label, isDungeon = isDungeon or nil }
    end
    for mapID, coords in pairs((db.spm and db.spm[entity]) or {}) do
        for i = 1, #coords, 2 do
            if coords[i + 1] then Add(tonumber(mapID), coords[i] / 1000, coords[i + 1] / 1000) end
        end
    end
    for _, area in ipairs((db.ind and db.ind[entity]) or {}) do
        local dungeon = db.dng and db.dng[area]
        local p = dungeon and dungeon[3]
        local dngName = W.Name("area", area)
        if dngName == ("区域 #" .. tostring(area)) and dungeon and dungeon[1] then dngName = dungeon[1] end
        if p then
            for i = 2, #p, 3 do
                if p[i + 1] then Add(p[i - 1], p[i] / 1000, p[i + 1] / 1000, "副本入口 · " .. dngName, true) end
            end
        end
    end
    if #result == 0 and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D then
        for _, p in ipairs((db.spw and db.spw[entity]) or {}) do
            if p[1] and p[2] and p[3] then
                local mapID, position = Call(C_Map.GetMapPosFromWorldPos, p[1], CreateVector2D(p[2], p[3]))
                if mapID and position and position.GetXY then
                    -- Descend from continent coordinates to the containing zone for native waypoints.
                    for _ = 1, 3 do
                        local x, y = position:GetXY()
                        local child = Call(C_Map.GetMapInfoAtPosition, mapID, x, y)
                        if not child or not child.mapID or child.mapID == mapID then break end
                        local nextMap, nextPos = Call(C_Map.GetMapPosFromWorldPos, p[1], CreateVector2D(p[2], p[3]), child.mapID)
                        if not nextMap or not nextPos then break end
                        mapID, position = nextMap, nextPos
                    end
                    local x, y = position:GetXY()
                    Add(mapID, x, y)
                end
            end
            if #result >= 12 then break end
        end
    end
    return result
end

local KIND_ORDER = { ["商人"] = 1, ["任务"] = 2, ["掉落"] = 3, ["容器"] = 4, ["开箱"] = 5, ["世界掉落"] = 6 }

function W.FormatDropChance(chance)
    if type(chance) ~= "number" or chance <= 0 then return nil end
    if chance >= 10000 then return "必掉 100%" end
    local pct = chance / 100
    if pct >= 10 then return ("掉率 %.0f%%"):format(pct) end
    if pct >= 1 then return ("掉率 %.1f%%"):format(pct) end
    return ("掉率 %.2f%%"):format(pct)
end

function W.Acquisition(itemID)
    local db, rows = ForeverDB, {}
    if not db then return rows end
    local function Add(kind, id, entity, chance, price)
        local name
        if kind == "世界掉落" then
            name = ("约 Lv %d 世界掉落（推荐 AH 购买同模型）"):format(tonumber(id) or 60)
        elseif kind == "开箱" then
            name = W.Name("item", id)
        else
            name = W.Name(kind == "任务" and "quest" or (entity and entity:sub(1, 1) == "o" and "obj" or "npc"), id)
        end
        rows[#rows + 1] = {
            kind = kind,
            id = id,
            name = name,
            entity = entity,
            spots = entity and W.Spots(entity) or {},
            chance = chance,
            price = price,
            itemID = itemID,
        }
    end
    for _, id in ipairs((db.vend and db.vend[itemID]) or {}) do
        local vp = db.vp and db.vp[id] and db.vp[id][itemID]
        local copper = type(vp) == "table" and tonumber(vp[1]) or nil
        Add("商人", id, "c" .. id, nil, copper)
    end
    for _, id in ipairs((db.rew and db.rew[itemID]) or {}) do
        for _, entity in ipairs((db.qg and db.qg[id]) or {}) do
            Add("任务", id, entity)
        end
    end
    local drops = db.drop and db.drop[itemID] or {}
    for i = 1, #drops, 2 do
        Add("掉落", drops[i], "c" .. drops[i], drops[i + 1])
    end
    local objects = db.odrop and db.odrop[itemID] or {}
    for i = 1, #objects, 2 do
        Add("容器", objects[i], "o" .. objects[i], objects[i + 1])
    end
    local idrops = db.idrop and db.idrop[itemID] or {}
    for i = 1, #idrops, 2 do
        Add("开箱", idrops[i], nil, idrops[i + 1])
    end
    if db.world and db.world[itemID] and #rows == 0 then
        Add("世界掉落", db.world[itemID], nil, nil)
    end
    table.sort(rows, function(a, b)
        local ka, kb = KIND_ORDER[a.kind] or 9, KIND_ORDER[b.kind] or 9
        if ka ~= kb then return ka < kb end
        local ca, cb = tonumber(a.chance) or -1, tonumber(b.chance) or -1
        if ca ~= cb then return ca > cb end
        local sa, sb = #(a.spots or {}), #(b.spots or {})
        if (sa > 0) ~= (sb > 0) then return sa > 0 end
        return (a.id or 0) < (b.id or 0)
    end)
    return rows
end

-- Build a compact summary for a piece across ALL its shared-model alternatives
function W.SummarizePiece(piece, slot)
    local alts = W.Alternatives(piece, slot)
    local offers = W.Market(alts)
    local vendN, questN, dropN, worldDrop = 0, 0, 0, false
    local bestSpot, bestRoute = nil, nil
    local seenItem = {}
    for _, s in ipairs(alts) do
        if not seenItem[s.itemID] and not s.unavailable and s.usable ~= false then
            seenItem[s.itemID] = true
            local acq = W.Acquisition(s.itemID)
            for _, a in ipairs(acq) do
                if a.kind == "商人" then vendN = vendN + 1
                elseif a.kind == "任务" then questN = questN + 1
                elseif a.kind == "掉落" or a.kind == "容器" then dropN = dropN + 1
                elseif a.kind == "世界掉落" then worldDrop = true
                end
                if not bestSpot and a.spots and a.spots[1] then
                    bestSpot = a.spots[1]
                    bestRoute = a
                end
            end
        end
    end
    return {
        alts = alts,
        altCount = #alts,
        offers = offers,
        cheapest = offers[1],
        vendN = vendN,
        questN = questN,
        dropN = dropN,
        worldDrop = worldDrop,
        bestSpot = bestSpot,
        bestRoute = bestRoute,
    }
end

function W.Waypoint(spot, title)
    if not spot then return false end
    -- Optional TomTom integration if installed
    if TomTom and TomTom.AddWaypoint then
        pcall(TomTom.AddWaypoint, TomTom, spot.mapID, spot.x, spot.y, {
            title = title or spot.label or "All Set · 幻化来源",
            persistent = false,
            minimap = true,
            world = true,
        })
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(spot.mapID) then
            if OpenWorldMap then OpenWorldMap(spot.mapID) end
            G.Toast("已打开来源地图；此地图不支持原生导航点", "warn")
            return false
        end
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(spot.mapID, spot.x, spot.y))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        if OpenWorldMap then OpenWorldMap(spot.mapID) end
        return true
    end
    G.Toast("当前客户端不支持地图导航点", "warn")
    return false
end

function W.SearchAH(piece, slot)
    local alternatives = W.Alternatives(piece, slot)
    local offers = W.Market(alternatives)
    if #offers > 0 then G.SearchSingleItem(offers[1].item, 1); return end
    W.SearchAllAH(piece, slot)
end

-- Search ALL cheapest/tradable shared-model BoE candidates for one appearance in a single Auctionator batch
function W.SearchAllAH(piece, slot)
    local alternatives = W.Alternatives(piece, slot)
    local offers = W.Market(alternatives)
    local terms, seen, pending, count = {}, {}, 0, 0
    for i = 1, math.min(#offers, 10) do
        local o = offers[i]
        local nm = o.item.baseName or o.item.name or W.Name("item", o.source.itemID)
        if nm and nm ~= "" and not seen[o.source.itemID] then
            seen[o.source.itemID] = true
            terms[nm] = { id = o.source.itemID, baseName = nm, exact = true }
            count = count + 1
        end
    end
    for _, s in ipairs(alternatives) do
        if count >= 15 then break end
        if not seen[s.itemID] and s.usable ~= false and s.canCollect ~= false and not s.unavailable then
            seen[s.itemID] = true
            local name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(s.itemID)
            if name and bindType ~= 1 and bindType ~= 4 then
                terms[name] = { id = s.itemID, baseName = name, exact = true }
                count = count + 1
            elseif not name then
                Call(C_Item.RequestLoadItemDataByID, s.itemID)
                pending = pending + 1
            end
        end
    end
    if next(terms) then
        if G.RunAuctionatorSearch(terms) then
            Notify(("已搜索 %d 件同模型候选（任买一件即可解锁外观）"):format(count), "ok")
        end
        return true
    end
    Notify(pending > 0 and "正在加载同款物品资料，请稍后再点 AH 搜索" or "没有确认可交易的同模型装备，请查看掉落或商人来源", "warn")
    return false
end

-- Batch-search ALL missing appearances across subscribed sets (cheapest/tradable shared models)
function W.SearchAllTrackedAH(onlySetID)
    local rows = W.Tracked(onlySetID)
    if #rows == 0 then
        Notify("当前没有待获取的订阅幻化外观", "warn")
        return false
    end
    local terms, seen, modelsMatched, pending = {}, {}, 0, 0
    for _, r in ipairs(rows) do
        local alts = W.Alternatives(r.piece, r.slot)
        local offers = W.Market(alts)
        if #offers > 0 then
            local o = offers[1]
            local nm = o.item.baseName or o.item.name or W.Name("item", o.source.itemID)
            if nm and nm ~= "" and not seen[o.source.itemID] then
                seen[o.source.itemID] = true
                terms[nm] = { id = o.source.itemID, baseName = nm, quantity = 1, exact = true }
                modelsMatched = modelsMatched + 1
            end
        else
            local addedForRow = 0
            for _, s in ipairs(alts) do
                if addedForRow >= 3 then break end
                if not seen[s.itemID] and s.usable ~= false and s.canCollect ~= false and not s.unavailable then
                    local name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(s.itemID)
                    if name and bindType ~= 1 and bindType ~= 4 then
                        seen[s.itemID] = true
                        terms[name] = { id = s.itemID, baseName = name, exact = true }
                        addedForRow = addedForRow + 1
                    elseif not name then
                        Call(C_Item.RequestLoadItemDataByID, s.itemID)
                        pending = pending + 1
                    end
                end
            end
            if addedForRow > 0 then modelsMatched = modelsMatched + 1 end
        end
    end
    if next(terms) then
        if G.RunAuctionatorSearch(terms) then
            Notify(("已发起 %d 个订阅缺失模型的同款 AH 扫货"):format(modelsMatched), "ok")
        end
        return true
    end
    Notify(pending > 0 and "正在加载同款物品资料，请稍后再试" or "订阅缺失外观暂无可交易 AH 同款，请开启地图标记查看副本/商人", "warn")
    return false
end

function W.AddOfferToCart(offer, slot)
    if not offer or not offer.item or not G.SetItemInCart then return false end
    G.SetItemInCart(offer.item, slot or 1, true, "wardrobe")
    Notify("已将同模型「" .. (offer.item.name or W.Name("item", offer.source.itemID)) .. "」加入购物清单", "ok")
    if G.RefreshUI then G.RefreshUI() end
    return true
end

local PIN_ICONS = {
    ["商人"] = 133784, -- Coin pouch
    ["任务"] = 132049, -- Quest icon
    ["副本"] = 134414, -- Dungeon entrance
    ["掉落"] = 132662, -- Armor / drop
}

local pinOwner, pinFrames, pinGeneration = {}, {}, 0
function W.RefreshPins()
    pinGeneration = pinGeneration + 1
    local generation = pinGeneration
    local pins = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
    if pins then pins:RemoveAllWorldMapIcons(pinOwner) end
    for _, f in ipairs(pinFrames) do f:Hide() end
    W.pinCount = 0
    if not (AllSetDB and AllSetDB.wardrobeBeta) or not W.DB().showPins then return end
    if not pins then return end

    local rows, at, used, bySpot = W.Tracked(), 1, 0, {}
    local function PinIconFor(kind, isDungeon)
        if kind == "商人" then return PIN_ICONS["商人"], 1 end
        if kind == "任务" then return PIN_ICONS["任务"], 2 end
        if isDungeon then return PIN_ICONS["副本"], 3 end
        return PIN_ICONS["掉落"], 4
    end

    local function Step()
        if generation ~= pinGeneration then return end
        local row = rows[at]
        if not row then
            W.pinCount = used
            if G.Tabs and G.Tabs.wardrobe and G.Tabs.wardrobe.RefreshPinBadge then
                G.Tabs.wardrobe.RefreshPinBadge()
            end
            return
        end
        local seenAltItem = {}
        for _, s in ipairs(W.Alternatives(row.piece, row.slot)) do
            if not seenAltItem[s.itemID] and not s.unavailable and s.usable ~= false then
                seenAltItem[s.itemID] = true
                local dropSpotsAdded = 0
                for _, source in ipairs(W.Acquisition(s.itemID)) do
                    -- Always include vendors & quests; keep top 3 highest-drop-rate mob/chest sources per item to avoid spam
                    local allow = (source.kind == "商人" or source.kind == "任务")
                    if not allow and (source.kind == "掉落" or source.kind == "容器") and dropSpotsAdded < 3 then
                        allow = true
                        dropSpotsAdded = dropSpotsAdded + 1
                    end
                    if allow then
                        local itemName = W.Name("item", s.itemID)
                        local rateStr = W.FormatDropChance(source.chance)
                        local detail = source.kind .. " · " .. source.name .. (rateStr and (" (" .. rateStr .. ")") or "")
                        local setStr = table.concat(row.sets, " / ")
                        local entryKey = tostring(s.itemID) .. ":" .. detail
                        for _, spot in ipairs(source.spots or {}) do
                            local key = ("%d:%.3f:%.3f"):format(spot.mapID, spot.x, spot.y)
                            local pin = bySpot[key]
                            if not pin and used < 400 then
                                used = used + 1
                                pin = pinFrames[used]
                                if not pin then
                                    pin = CreateFrame("Button", nil, UIParent)
                                    pin:SetSize(20, 20)
                                    pin.icon = pin:CreateTexture(nil, "ARTWORK")
                                    pin.icon:SetAllPoints()
                                    pin:SetScript("OnEnter", function(self)
                                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                                        GameTooltip:SetText("All Set · 订阅幻化来源 (" .. tostring(#(self.entries or {})) .. " 项)")
                                        if self.spot and self.spot.label then
                                            GameTooltip:AddLine(self.spot.label, 0.98, 0.84, 0.42, true)
                                        end
                                        local shown = 0
                                        for _, ent in ipairs(self.entries or {}) do
                                            shown = shown + 1
                                            if shown > 8 then
                                                GameTooltip:AddLine(("… 另有 %d 项同地点来源"):format(#self.entries - 8), 0.65, 0.72, 0.82)
                                                break
                                            end
                                            GameTooltip:AddLine("· " .. ent.itemName .. "  [" .. ent.setStr .. "]", 1, 1, 1, true)
                                            GameTooltip:AddLine("   " .. ent.detail, 0.70, 0.86, 1, true)
                                        end
                                        GameTooltip:AddLine("数据库参考位置 · 点击设置导航", 0.55, 0.88, 0.65, true)
                                        GameTooltip:Show()
                                    end)
                                    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
                                    pin:SetScript("OnClick", function(self)
                                        local first = self.entries and self.entries[1]
                                        W.Waypoint(self.spot, first and ("All Set: " .. first.itemName) or nil)
                                    end)
                                    pinFrames[used] = pin
                                end
                                pin.spot = spot
                                pin.entries = {}
                                pin.seenEntries = {}
                                pin.bestPrio = 99
                                bySpot[key] = pin
                                pins:AddWorldMapIconMap(pinOwner, pin, spot.mapID, spot.x, spot.y, 3)
                            end
                            if pin and not pin.seenEntries[entryKey] then
                                pin.seenEntries[entryKey] = true
                                pin.entries[#pin.entries + 1] = { itemName = itemName, detail = detail, setStr = setStr }
                                local tex, prio = PinIconFor(source.kind, spot.isDungeon)
                                if prio < pin.bestPrio then
                                    pin.bestPrio = prio
                                    pin.icon:SetTexture(tex)
                                end
                            end
                        end
                    end
                end
            end
        end
        at = at + 1
        W.pinCount = used
        if C_Timer then C_Timer.After(0, Step) end
    end
    Step()
end

local function SanitizeList(list, unit)
    if type(list) ~= "table" then return nil end
    local slots, count = {}, 0
    for _, def in ipairs(W.slots) do
        local slot = def[1]
        local t = list[slot]
        if t then
            local sid = Number(t.appearanceID)
            if sid then
                local s = W.Source(sid)
                slots[slot] = s and W.Piece(s) or { sourceID = sid, hidden = sid == 0 or nil }
                slots[slot].illusionID = Number(t.illusionID) or 0
                slots[slot].secondarySourceID = Number(t.secondaryAppearanceID) or 0
                if sid > 0 then count = count + 1 end
            end
        elseif unit and GetInventoryItemLink and TC and TC.GetItemInfo then
            -- Fallback for untransmogged optional slots (e.g. tabard/shirt/offhand) when transmog API omits them
            local link = GetInventoryItemLink(unit, slot)
            if link then
                local _, sid = Call(TC.GetItemInfo, link)
                sid = Number(sid)
                if sid and sid > 0 then
                    local s = W.Source(sid)
                    if s and Fits(s, slot) then
                        slots[slot] = W.Piece(s)
                        count = count + 1
                    end
                end
            end
        end
        local piece = slots[slot]
        if unit and piece and piece.sourceID > 0 and (slot == 16 or slot == 17) then
            local link = Call(GetInventoryItemLink, unit, slot)
            if not (issecretvalue and issecretvalue(link)) and type(link) == "string" then
                -- Keep the equipped weapon separate from the source being tried on.
                piece.equippedItemID = tonumber(link:match("item:(%d+)"))
                local enchID = tonumber(link:match("item:%d+:(%d+)"))
                if (piece.illusionID or 0) == 0 and enchID and enchID > 0 then
                    piece.enchantEffectID = enchID
                    piece.enchantName = W.GetWeaponEnchantName(enchID)
                end
            end
        end
    end
    if count == 0 then return nil end
    return slots
end
W.SanitizeList = SanitizeList

function W.CaptureSelf()
    W.DB()
    local list = {}
    if not (C_Item and C_Item.GetCurrentItemTransmogInfo and ItemLocation) then return nil, "客户端未提供当前外观接口" end
    for _, def in ipairs(W.slots) do
        list[def[1]] = Call(C_Item.GetCurrentItemTransmogInfo, ItemLocation:CreateFromEquipmentSlot(def[1]))
    end
    local slots = SanitizeList(list, "player")
    if not slots then return nil, "当前外观资料尚未加载" end
    AllSetDB.wardrobeDraft = { name = (UnitName("player") or "我的") .. "的穿搭", slots = slots }
    if W.ShowPlayer then W.ShowPlayer(true) end
    W.Changed()
    return true
end

local pending, lastInspectGUID, lastRequestAt = nil, nil, -100
function W.RequestInspect(unit)
    if not (AllSetDB and AllSetDB.wardrobeBeta) then return false end
    if InCombatLockdown and InCombatLockdown() then Notify("请脱离战斗后收藏玩家穿搭", "warn"); return false end
    if unit and UnitIsUnit and UnitIsUnit(unit, "player") then
        local ok, err = W.CaptureSelf()
        if ok then
            local id, serr = W.Save((UnitName("player") or "我的") .. "的穿搭", W.Draft().slots, "self")
            if id then
                W.LoadSet(id)
                if AllSetWindow and AllSetWindow:IsShown() then G.SelectTab("wardrobe")
                elseif G.ToggleWindow then G.ToggleWindow("wardrobe") end
                Notify("已收藏自己的当前幻化", "ok")
                return true
            end
            Notify(serr or "保存失败", "warn")
            return false
        end
        Notify(err or "读取失败", "warn")
        return false
    end
    if not unit or not UnitIsPlayer(unit) or not CanInspect(unit) then Notify("请靠近一位可以查看装备的玩家", "warn"); return false end
    if GetTime() - lastRequestAt < 2 then Notify("请稍等两秒再查看下一位玩家", "warn"); return false end
    local guid = UnitGUID(unit)
    if not guid or (issecretvalue and issecretvalue(guid)) then return false end
    local name, realm = UnitFullName(unit)
    pending = { unit = unit, guid = guid, name = (name or "玩家") .. (realm and realm ~= "" and "-" .. realm or "") }
    local request = pending
    lastRequestAt = GetTime()
    NotifyInspect(unit)
    C_Timer.After(10, function()
        if pending == request then pending = nil; Notify("查看超时，未保存不完整穿搭；请靠近玩家重试", "warn") end
    end)
    Notify("正在读取玩家实际展示的幻化…", "ok")
    return true
end

function W.OnInspectReady(guid)
    local request = pending
    if not request then return end
    local currentGUID = Call(UnitGUID, request.unit)
    if issecretvalue and (issecretvalue(guid) or issecretvalue(lastInspectGUID) or issecretvalue(currentGUID)) then return end
    if guid ~= request.guid or lastInspectGUID ~= guid or currentGUID ~= guid then return end
    local list = Call(TC and TC.GetInspectItemTransmogInfoList)
    if type(list) ~= "table" or not next(list) then return end
    -- Only require core transmoggable armor/weapon slots (Relics/Librams/Totems/Idols/Thrown in slot 18 have no transmog entry!)
    for slot in pairs(CORE_INSPECT_SLOTS) do
        if GetInventoryItemLink(request.unit, slot) and not list[slot] then return end
    end
    local slots = SanitizeList(list, request.unit)
    if not slots then return end
    pending = nil
    local id, err = W.Save(request.name .. "的穿搭", slots, "inspect", W.UnitPreview(request.unit))
    if id then
        request.setID = id
        lastInspected = request
        W.LoadSet(id)
        if AllSetWindow and AllSetWindow:IsShown() then G.SelectTab("wardrobe")
        elseif G.ToggleWindow then G.ToggleWindow("wardrobe") end
        Notify("已收藏「" .. request.name .. "的穿搭」", "ok")
    else
        Notify(err, "warn")
    end
end

local inspectButton
local function AttachInspect()
    if inspectButton or not InspectFrame then return end
    inspectButton = CreateFrame("Button", nil, InspectFrame, "UIPanelButtonTemplate")
    inspectButton:SetSize(126, 22)
    inspectButton:SetPoint("TOPRIGHT", InspectFrame, "TOPRIGHT", -30, -36)
    inspectButton:SetText("收藏幻化 · Beta")
    inspectButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("All Set · 幻化间 Beta")
        GameTooltip:AddLine("保存对方展示的整套幻化，按对方的种族和性别试穿。随时可以切回自己的角色。", 0.85, 0.90, 0.96, true)
        GameTooltip:Show()
    end)
    inspectButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    inspectButton:SetScript("OnClick", function()
        local unit = InspectFrame.GetInspectUnit and InspectFrame:GetInspectUnit() or InspectFrame.unit
        W.RequestInspect(unit)
    end)
end

local frame = CreateFrame("Frame")
local wardrobeEvents = {
    "ADDON_LOADED", "INSPECT_READY", "GET_ITEM_INFO_RECEIVED",
    "TRANSMOG_COLLECTION_UPDATED",
    "TRANSMOG_COLLECTION_SOURCE_ADDED",
    "TRANSMOG_COLLECTION_SOURCE_REMOVED",
}

local itemRefreshPending
local collectionRefreshPending
local enabled, hooksInstalled, generation = false, false, 0
function W.ApplyEnabled()
    local requested = AllSetDB ~= nil and AllSetDB.wardrobeBeta == true
    if enabled == requested then return end
    enabled = requested
    generation = generation + 1
    itemRefreshPending, collectionRefreshPending = nil, nil
    if not enabled then
        frame:UnregisterAllEvents()
        pending, lastInspectGUID, lastInspected = nil, nil, nil
        if inspectButton then inspectButton:Hide() end
        W.RefreshPins()
        sourceCache, byVisual, byDisplay, byItem, bySlot = {}, {}, {}, {}, {}
        nativeCategories, nativeBySource, nativeVisuals = {}, {}, {}
        marketCacheRef, marketCacheScanned, marketCacheBrowse, marketCacheByID = nil, nil, nil, {}
        indexed, G.WardrobeData, DATA = false, nil, {sources={}, models={}}
        return
    end
    DATA = G.WardrobeData or G.BuildWardrobeData()
    if not DATA then
        print("|cffff7066All Set：|r幻化间的外观索引缺失或不完整，请重新安装 " .. addonName .. "。")
        DATA = {build = "", sources = {}, models = {}, similar = {}}
    end
    G.WardrobeData = DATA
    W.revision = W.revision + 1
    W.DB()
    for _, event in ipairs(wardrobeEvents) do pcall(frame.RegisterEvent, frame, event) end
    if not hooksInstalled then
        hooksInstalled = true
        if hooksecurefunc and NotifyInspect then
            hooksecurefunc("NotifyInspect", function(unit) if enabled then lastInspectGUID = UnitGUID(unit) end end)
        end
        if Menu and Menu.ModifyMenu then
            for _, tag in ipairs({ "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_FRIEND", "MENU_UNIT_FOCUS", "MENU_UNIT_SELF" }) do
                Menu.ModifyMenu(tag, function(_, root, context)
                    if not enabled then return end
                    local unit = context and context.unit
                    if unit and UnitIsPlayer(unit) and ((UnitIsUnit and UnitIsUnit(unit, "player")) or CanInspect(unit)) then
                        local guid = UnitGUID(unit)
                        root:CreateButton("收藏幻化 · Beta", function()
                            if UnitGUID(unit) == guid then
                                W.RequestInspect(unit)
                            else
                                G.Toast("目标已变化，请重新打开菜单", "warn")
                            end
                        end)
                    end
                end)
            end
        end
    end
    AttachInspect()
    if inspectButton then inspectButton:Show() end
    if W.DB().showPins then W.LoadDatabase(); W.RefreshPins() end
end

frame:SetScript("OnEvent", function(_, event, arg)
    if not enabled then return end
    if event == "INSPECT_READY" then
        W.OnInspectReady(arg)
    elseif event == "ADDON_LOADED" then
        if arg == "Blizzard_InspectUI" then AttachInspect() end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- Only invalidate the single item that just finished loading, and refresh visible row labels
        -- in-place WITHOUT re-sorting or rebuilding the 1,800-row list (prevents jumping/flickering!).
        if arg and byItem[arg] then
            for _, sid in ipairs(byItem[arg]) do
                sourceCache[sid] = nil
            end
        end
        if itemRefreshPending or not G.GetActiveTab or G.GetActiveTab() ~= "wardrobe" then return end
        itemRefreshPending = true
        local scheduled = generation
        C_Timer.After(0.35, function()
            if scheduled ~= generation then return end
            itemRefreshPending = nil
            if G.Tabs and G.Tabs.wardrobe and G.Tabs.wardrobe.RefreshVisibleRows then
                G.Tabs.wardrobe.RefreshVisibleRows()
            end
        end)
    else
        -- Debounce collection updates (do NOT react to noisy per-item query events or thrash sourceCache)
        if collectionRefreshPending then return end
        collectionRefreshPending = true
        local scheduled = generation
        C_Timer.After(0.45, function()
            if scheduled ~= generation then return end
            collectionRefreshPending = nil
            sourceCache, nativeCategories, nativeBySource, nativeVisuals = {}, {}, {}, {}
            W.RefreshPins()
            W.Changed()
        end)
    end
end)
