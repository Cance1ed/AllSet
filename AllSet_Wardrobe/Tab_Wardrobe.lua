local addonName = ...
local G = AllSetCore
local UI, W = G.UI, G.Wardrobe
local M, ui = {}, {}
G.Tabs = G.Tabs or {}
G.Tabs.wardrobe = M

-------------------------------------------------------------------------------
-- AllSet · Tab 5: 幻化间 (Streamlined 3-Column Transmog Studio)
--   * Left (188px)  : 当前穿搭 14 部位 + 1 键保存并订阅
--   * Center (274px): 实时 3D 试衣镜 + 收刀看背挂 / 正背面翻转 / 智能收藏目标
--   * Right (Flex)  : 4 页签（外观库 / NPC cos / 我的收藏 / 获取追踪）
--                     + 近战武器「仅背挂 / 非背挂」一键筛选 & 同模型追踪
-------------------------------------------------------------------------------

local state = {
    mode = "browse",
    slot = 1,
    filter = "all",
    subFilter = "all",
    sheatheFilter = "all", -- "all" | "back" | "notback"
    usableOnly = false,
    syncDualEnchant = true,
    trackSrc = "all",
    trackSetID = nil,
    page = 1,
    query = "",
    rows = {},
    dirty = true,
}
local ROWS, ROW_H = 7, 50
local Draw, Preview, OpenDetails, SetMode
local slotNames = {}
for _, s in ipairs(W.slots) do slotNames[s[1]] = s[2] end

-- Safe fallbacks so both live Atmospheric Glass themes and lightweight headless specs work cleanly
local FALLBACK_TEXT = { 0.94, 0.96, 0.99, 0.96 }
local FALLBACK_ZEBRA = { 0.08, 0.11, 0.16, 0.22 }
local FALLBACK_ZEBRA_ALT = { 0.02, 0.03, 0.05, 0.28 }
local function Palette()
    return UI.P or {
        zebra = FALLBACK_ZEBRA,
        zebraAlt = FALLBACK_ZEBRA_ALT,
        rowHover = { 0.40, 0.72, 1.00, 0.11 },
        titleColor = FALLBACK_TEXT,
        text = FALLBACK_TEXT,
    }
end
local function Hex()
    return UI.HEX or {
        up = "ff5ce68a",
        warn = "ffffc666",
        bad = "ffff6b6b",
        gold = "ffffd56b",
        dim = "ff8ea2bc",
        mid = "ff9ab8e0",
    }
end
local function Accent()
    if UI.Accent then return UI.Accent() end
    return 0.41, 0.72, 1.0
end
local function AccentHex(lift)
    if UI.AccentHex then return UI.AccentHex(lift) end
    return "ff69b9ff"
end
local function QualityColor(q)
    if UI.QualityColor then return UI.QualityColor(q) end
    if q == 4 then return 0.78, 0.42, 1.0
    elseif q == 3 then return 0.25, 0.62, 1.0
    elseif q == 2 then return 0.30, 0.88, 0.35
    elseif q == 5 then return 1.0, 0.58, 0.15
    end
    return 0.88, 0.92, 0.97
end
local function QualityHex(q)
    if UI.QualityHex then return UI.QualityHex(q) end
    if q == 4 then return "ffc86bff"
    elseif q == 3 then return "ff459eff"
    elseif q == 2 then return "ff4ce05a"
    elseif q == 5 then return "ffff9426"
    end
    return "ffe6edf7"
end
local function ColoredName(name, quality)
    if not name or name == "" then return "" end
    if quality and quality >= 2 then
        return ("|c%s%s|r"):format(QualityHex(quality), name)
    end
    return name
end
local function EmptySlotTex(slot)
    if G.EmptyInvSlotTexture then return G.EmptyInvSlotTexture(slot) end
    return 134400
end

local function Label(parent, text, size, x, y, width)
    local tc = FALLBACK_TEXT
    local f = UI.MakeLabel(parent, size or 12, tc[1], tc[2], tc[3], tc[4])
    f:SetPoint("TOPLEFT", x, y)
    if width then f:SetWidth(width) end
    f:SetJustifyH("LEFT")
    f:SetText(text)
    return f
end

local function Button(parent, text, w, x, y, fn, kind)
    local b = UI.MakeButton(parent, w, 24, text, kind or "default")
    b:SetPoint("TOPLEFT", x, y)
    b.label:SetFontObject(UI.Font(11))
    b:SetScript("OnClick", fn)
    return b
end

local function Message(text, kind)
    G.Toast(text, kind or "ok")
end

local function SheatheBadge(s)
    local k = W.SheatheKind(s)
    if not k then return "" end
    local h = Hex()
    if k == "back" then
        return ("|c%s[背挂]|r "):format(h.up)
    elseif k == "hip" then
        return ("|c%s[腰挂]|r "):format(h.dim)
    end
    return ("|c%s[收起隐藏]|r "):format(h.dim)
end

local function IsCreatureWeapon(s)
    if not W.IsMeleeWeapon(s) or not s.itemID then return false end
    local row = ForeverDB and ForeverDB.item and ForeverDB.item[s.itemID]
    local name = (row and row[1]) or W.Name("item", s.itemID)
    return type(name) == "string" and name:find("^Monster %- ") ~= nil
end

local function SourceState(s, collected)
    local h = Hex()
    if IsCreatureWeapon(s) then return ("|c%sNPC 武器 · 试穿参考|r"):format(h.warn) end
    if collected or s.appearanceOwned then
        if s.appearanceUsable == false then return ("|c%s已收藏 · 角色受限|r"):format(h.warn) end
        return ("|c%s已解锁|r"):format(h.up)
    end
    if s.unavailable then return ("|c%s未实装记录 · 仅预览|r"):format(h.dim) end
    if s.collected then
        return s.usable == false
            and ("|c%s已收藏 · 角色受限|r"):format(h.warn)
            or ("|c%s已解锁|r"):format(h.up)
    end
    if s.usable == false or s.canCollect == false then
        -- Use a deterministic label: Blizzard's info.useError fluctuates transiently on GetSourceInfo queries!
        return ("|c%s角色受限 · 可试穿|r"):format(h.warn)
    end
    return ("|c%s未解锁 · 可试穿|r"):format(h.mid)
end

local function Tooltip(owner, source, text)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if source and source.itemID then
        GameTooltip:SetItemByID(source.itemID)
    else
        GameTooltip:SetText("All Set · 幻化间")
    end
    if source and W.IsMeleeWeapon(source) then
        local k = W.SheatheKind(source)
        local desc = k == "back" and "收刀姿态：背在背上（背挂）"
            or (k == "hip" and "收刀姿态：挂在腰间（腰挂）" or "收刀姿态：收起后自动隐藏（如拳套）")
        GameTooltip:AddLine(desc, k == "back" and 0.36 or 0.72, k == "back" and 0.90 or 0.80, k == "back" and 0.62 or 0.88)
        if IsCreatureWeapon(source) then
            GameTooltip:AddLine("这是 NPC 武器记录。玩家可获得的同款可能有不同的收刀位置。", 1, 0.78, 0.38, true)
        end
    end
    if text then GameTooltip:AddLine(text, 0.68, 0.85, 1, true) end
    GameTooltip:Show()
end

local function Invalidate()
    state.dirty = true
    if Draw then Draw() end
end

SetMode = function(mode)
    state.mode, state.page, state.query = mode, 1, ""
    if ui.search then ui.search:SetText("") end
    Invalidate()
end

local function SaveDraftAndSubscribe()
    local name = ui.name:GetText()
    W.Draft().name = name
    local id, err = W.Save(name)
    if id then
        W.Subscribe(id, true)
        Message("已保存并订阅「" .. W.DB().sets[id].name .. "」，在「获取追踪」可直接标点与搜 AH")
        SetMode("sets")
    else
        Message(err, "warn")
    end
end

-------------------------------------------------------------------------------
-- Real-Time 3D Dressing Room Controls (Sheathe + Front/Back + Drag/Zoom)
-------------------------------------------------------------------------------
local function IsFacingBack(angle)
    local a = (angle or 0) % (math.pi * 2)
    return a > (math.pi * 0.5) and a < (math.pi * 1.5)
end

local function ShowRaceMenu(anchor)
    local current = W.GetPreview() or W.UnitPreview("player")
    local selected = current and W.previewRaces[current.raceID]
    local entries = {}
    for _, id in ipairs(W.previewRaceOrder) do
        local race = W.previewRaces[id]
        local raceID = (race == selected) and current.raceID or id
        entries[#entries + 1] = {
            text = race.name, checked = race == selected,
            onClick = function() W.SetPreview(raceID, current and current.sex or 2) end,
        }
    end
    UI.ShowDropdown(anchor, entries, 138)
end

local function UpdateModelButtons()
    local preview = W.GetPreview()
    local current = preview or W.UnitPreview("player")
    local canChange = ui.model and type(ui.model.SetDisplayInfo) == "function" or false
    ui.raceBtn.label:SetText(current and W.previewRaces[current.raceID].name or "选择种族")
    ui.raceBtn:SetEnabled(canChange)
    for sex, button in pairs(ui.sexButtons) do
        button:SetEnabled(canChange and current ~= nil)
        button:SetKind(current and current.sex == sex and not ui.npcOriginal and "primary" or "subtle")
    end
    ui.selfModelBtn:SetEnabled(ui.model ~= nil and (preview ~= nil or ui.npcOriginal == true))
end

local function UpdateStageButtons()
    if not ui.sheatheBtn or not ui.turnBtn or not ui.resetOrNpcBtn then return end
    UpdateModelButtons()
    if not ui.model then
        ui.poseBadge:SetText("3D 预览已关闭")
        ui.sheatheBtn:SetEnabled(false)
        ui.turnBtn:SetEnabled(false)
        ui.resetOrNpcBtn:SetEnabled(false)
        return
    end
    ui.turnBtn:SetEnabled(true)
    ui.resetOrNpcBtn:SetEnabled(true)
    local sheathed = ui.sheathed and true or false
    ui.sheatheBtn.label:SetText(sheathed and "收刀：看位置" or "拔刀：看手持")
    ui.sheatheBtn:SetKind(sheathed and "up" or "subtle")
    ui.sheatheBtn:SetEnabled(not ui.npcOriginal)

    local activeModel = ui.npcOriginal and ui.npcModel or ui.model
    local back = activeModel and IsFacingBack(activeModel.angle) or false
    ui.turnBtn.label:SetText(back and "转回正面" or "转到背面")
    ui.turnBtn:SetKind(back and "primary" or "subtle")

    if ui.npcRequest then
        ui.resetOrNpcBtn.label:SetText(ui.npcOriginal and "穿我身上" or "看NPC原貌")
        ui.resetOrNpcBtn:SetKind(ui.npcOriginal and "primary" or "default")
    else
        ui.resetOrNpcBtn.label:SetText("重置视角")
        ui.resetOrNpcBtn:SetKind("subtle")
    end

    if ui.poseBadge then
        if ui.npcOriginal then
            ui.poseBadge:SetText(("|c%sNPC 原貌|r"):format(Hex().gold))
        else
            ui.poseBadge:SetText(("|c%s%s · %s|r"):format(
                sheathed and Hex().up or Hex().dim,
                sheathed and "收刀" or "拔刀",
                back and "背面" or "正面"
            ))
        end
    end
end

local function ApplySheatheState()
    if ui.model and ui.model.SetSheathed and ui.page and ui.page:IsVisible() then
        W.Call(ui.model.SetSheathed, ui.model, ui.sheathed and true or false, false)
    end
    UpdateStageButtons()
end

local function SetModelFacing(angle)
    local m = ui.npcOriginal and ui.npcModel or ui.model
    if not m then return end
    m.angle = angle
    m:SetFacing(angle)
    UpdateStageButtons()
end

local function ModelControls(model)
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    model.angle, model.distance = 0, 1.08
    local function Rotate(self)
        local x = GetCursorPosition()
        self.angle = self.angle + (x - self.dragX) * 0.012
        self.dragX = x
        self:SetFacing(self.angle)
    end
    model:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            self.dragX = GetCursorPosition()
            self:SetScript("OnUpdate", Rotate)
        end
    end)
    model:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        UpdateStageButtons()
    end)
    model:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    model:SetScript("OnMouseWheel", function(self, delta)
        self.distance = math.max(0.48, math.min(2.2, self.distance - delta * 0.1))
        self:SetCamDistanceScale(self.distance)
    end)
end

local function ResetModelCamera()
    for _, m in ipairs({ ui.model, ui.npcModel }) do
        if m then
            m.angle, m.distance = 0, 1.08
            m:SetFacing(0)
            m:SetCamDistanceScale(1.08)
        end
    end
    if not ui.npcOriginal and ui.page and ui.page:IsVisible() and Preview then
        Preview(true)
    end
    UpdateStageButtons()
end

local sheatheToken = 0
local enchantRetryToken = 0
local armorWatchToken = 0
local reopenToken = 0
local enchantRetrySig = nil
local enchantRetryCount = 0
local failedTryOnCache = {}
local requestedTryOnItem = {}
local ARMOR_SLOTS_LIST = { 1, 3, 15, 5, 4, 19, 9, 10, 6, 7, 8 }

local function HasVisibleSlot(draftSlots, slot)
    local p = draftSlots and draftSlots[slot]
    return p ~= nil and not p.hidden and p.sourceID ~= nil and p.sourceID > 0
end

-- WoW's DressUpModel only displays EITHER melee weapons (16/17) OR a ranged weapon (18) at once.
-- Applying slot 18 last unconditionally hides MainHand/OffHand (e.g. Thunderfury replaced by a rifle!).
-- Show slot 18 only when browsing Ranged (slot 18) or when no melee/offhand item is worn.
local function ShouldShowRanged(draftSlots)
    if not HasVisibleSlot(draftSlots, 18) then return false end
    if state.slot == 18 and state.mode == "browse" then return true end
    if not HasVisibleSlot(draftSlots, 16) and not HasVisibleSlot(draftSlots, 17) then return true end
    return false
end

local function SlotSig(p, safeOnly)
    if not p or p.hidden or not p.sourceID or p.sourceID <= 0 then
        return "EMPTY"
    end
    return tostring(p.sourceID)
        .. ":" .. tostring(p.illusionID or 0)
        .. ":" .. tostring(safeOnly and 0 or (p.enchantEffectID or 0))
        .. ":" .. tostring(p.secondarySourceID or 0)
end

local function DraftSignature(draftSlots)
    local showRanged = ShouldShowRanged(draftSlots)
    local parts = { showRanged and "R:1" or "R:0" }
    for _, def in ipairs(W.slots) do
        local slot = def[1]
        local p = draftSlots[slot]
        if p and not p.hidden and p.sourceID and p.sourceID > 0 then
            parts[#parts + 1] = slot .. ":" .. SlotSig(p, false)
        end
    end
    return table.concat(parts, ";")
end

local function ClearSlotOnModel(slot)
    if ui.model and ui.model.UndressSlot then
        W.Call(ui.model.UndressSlot, ui.model, slot)
        return true
    end
    return false
end

-- Runtime integrity check: verifies the DressUpModel still holds dressed armor slots
-- (only active once self-calibration confirms GetItemTransmogInfo reads back SetItemTransmogInfo on this client).
local function IsModelArmorIntact(draftSlots)
    if not ui.model or not ui.model.GetItemTransmogInfo or not ui.canInspectModelSlots then return true end
    local expected, present = 0, 0
    for _, slot in ipairs(ARMOR_SLOTS_LIST) do
        local p = draftSlots and draftSlots[slot]
        if p and not p.hidden and p.sourceID and p.sourceID > 0 then
            expected = expected + 1
            local cur = W.Call(ui.model.GetItemTransmogInfo, ui.model, slot)
            if cur and (cur.appearanceID or 0) > 0 then
                present = present + 1
            end
        end
    end
    if expected == 0 then return true end
    return present > 0 and (expected < 3 or present * 2 >= expected)
end

local function CalibrateModelInspect(draftSlots)
    if ui.canInspectModelSlots ~= nil or not ui.model or not ui.model.GetItemTransmogInfo then return end
    local tested = 0
    for _, slot in ipairs(ARMOR_SLOTS_LIST) do
        local p = draftSlots and draftSlots[slot]
        if p and not p.hidden and p.sourceID and p.sourceID > 0 then
            tested = tested + 1
            local cur = W.Call(ui.model.GetItemTransmogInfo, ui.model, slot)
            if cur and (cur.appearanceID or 0) > 0 then
                ui.canInspectModelSlots = true
                return
            end
        end
    end
    if tested > 0 then
        ui.canInspectModelSlots = false
    end
end

local function ApplyArmorSlots(draftSlots, forceAll, failedNames)
    local okReason = Enum and Enum.ItemTryOnReason and Enum.ItemTryOnReason.Success
    ui.renderedSlots = ui.renderedSlots or {}
    for _, slot in ipairs(ARMOR_SLOTS_LIST) do
        local p = draftSlots[slot]
        local want = SlotSig(p, true)
        if forceAll or ui.renderedSlots[slot] ~= want then
            if want == "EMPTY" then
                ClearSlotOnModel(slot)
                ui.renderedSlots[slot] = "EMPTY"
            else
                local info = {
                    appearanceID = p.sourceID,
                    illusionID = 0,
                    secondaryAppearanceID = p.secondarySourceID or 0,
                }
                local result = W.Call(ui.model.SetItemTransmogInfo, ui.model, info, slot, true)
                local ok = (result ~= nil) and (not okReason or result == okReason)
                ui.renderedSlots[slot] = want
                if not ok and failedNames then
                    failedNames[#failedNames + 1] = slotNames[slot] or ("槽位" .. tostring(slot))
                end
            end
        end
    end
end

local function UpdatePreviewHint(draftSlots, showRanged, failedNames)
    local mhEnch = (not showRanged) and W.GetSlotEnchantLabel(draftSlots[16]) or nil
    local ohEnch = (not showRanged) and W.GetSlotEnchantLabel(draftSlots[17]) or nil
    if failedNames and #failedNames > 0 then
        ui.previewHint:SetText(table.concat(failedNames, " / ") .. " 无法在当前角色模型展示")
    elseif showRanged then
        ui.previewHint:SetText("当前展示远程武器 · 点左侧「主手/副手」可切回近战预览")
    elseif ui.tryOnDowngraded then
        ui.previewHint:SetText("该特殊武器暂不支持附魔光效，已自动显示原外观\n左键拖动旋转 · 滚轮缩放")
    elseif mhEnch or ohEnch then
        local ep = {}
        if mhEnch then ep[#ep + 1] = "主手[" .. mhEnch .. "]" end
        if ohEnch then ep[#ep + 1] = "副手[" .. ohEnch .. "]" end
        ui.previewHint:SetText("当前附魔光效：" .. table.concat(ep, " · ") .. "\n左键拖动旋转 · 滚轮缩放")
    else
        ui.previewHint:SetText("点击右侧任意装备实时试穿 · 左键拖动旋转 · 滚轮缩放")
    end
end

local function ModelSlotIllusionID(slot)
    if not ui.model or not ui.model.GetItemTransmogInfo or not ui.canInspectModelSlots then return nil end
    local cur = W.Call(ui.model.GetItemTransmogInfo, ui.model, slot)
    if cur then return cur.illusionID or 0 end
    return nil
end

local function HasDualPreview(slots, ranged)
    return not ranged and HasVisibleSlot(slots, 16) and HasVisibleSlot(slots, 17)
        and ui.model.GetItemTransmogInfo ~= nil
end

-- An empty readback is common while the mesh is loading and on some clients
-- even after it is visible. Only compare identifiable appearances.
local function HandMatches(slot, piece)
    local got = W.Call(ui.model.GetItemTransmogInfo, ui.model, slot)
    if not got or not got.appearanceID or got.appearanceID == 0 then return nil end
    if got.appearanceID == piece.sourceID then return true end
    local alt = W.Source(got.appearanceID)
    local want = W.Source(piece.sourceID) or piece
    if not alt then return nil end
    if alt.displayID and want.displayID and alt.displayID > 0 and want.displayID > 0 then
        return alt.displayID == want.displayID
    end
    if alt.visualID and want.visualID and alt.visualID > 0 and want.visualID > 0 then
        return alt.visualID == want.visualID
    end
end

local function RepairHand(slot, piece)
    local hand = slot == 16 and "MAINHANDSLOT" or "SECONDARYHANDSLOT"
    local glow = (piece.illusionID or 0) > 0 and piece.illusionID or piece.enchantEffectID
    local reasons = Enum and Enum.ItemTryOnReason
    local function rejected(result)
        return reasons and result ~= nil and result ~= reasons.Success and result ~= reasons.DataPending
    end
    local result = W.Call(ui.model.TryOn, ui.model, piece.sourceID, hand, glow)
    if piece.itemID and not HandMatches(slot, piece) then
        local fallback = W.Call(ui.model.TryOn, ui.model, "item:" .. piece.itemID, hand, glow)
        return rejected(result) and rejected(fallback)
    end
    return rejected(result)
end

local dualCheckToken = 0
local function CheckDualPreview(draftSlots, failedNames)
    dualCheckToken = dualCheckToken + 1
    local token, sig = dualCheckToken, DraftSignature(draftSlots)
    local rejected = {}
    local function current()
        return token == dualCheckToken and ui.page:IsVisible() and not ui.npcOriginal
            and not ui.applying and ui.appliedDraftSig == sig and DraftSignature(W.Draft().slots) == sig
    end
    local function repair()
        for slot = 16, 17 do
            if not HandMatches(slot, draftSlots[slot]) then
                rejected[slot] = RepairHand(slot, draftSlots[slot])
            end
        end
        if not IsModelArmorIntact(draftSlots) then ApplyArmorSlots(draftSlots, true) end
    end
    repair()
    C_Timer.After(0.16, function()
        if not current() then return end
        ui.applying = true
        repair()
        ui.applying = false
        C_Timer.After(0.45, function()
            if not current() then return end
            local names = { unpack(failedNames) }
            for slot = 16, 17 do
                local match = HandMatches(slot, draftSlots[slot])
                if match == false or (match == nil and rejected[slot]) then
                    names[#names + 1] = slotNames[slot]
                end
            end
            UpdatePreviewHint(draftSlots, false, names)
        end)
    end)
end

-- Restore a changed model while guarding against nested model-load events.
local function HealModelSafe(draftSlots, showRanged, alsoSafeWeapons)
    if not ui.model or not ui.page or not ui.page:IsVisible() or ui.npcOriginal or ui.applying then return end
    ui.applying = true
    local failedNames = {}
    ApplyArmorSlots(draftSlots, true, failedNames)
    if alsoSafeWeapons then
        local okReason = Enum and Enum.ItemTryOnReason and Enum.ItemTryOnReason.Success
        local hideIll = W.GetHideIllusionID and W.GetHideIllusionID() or 0
        local skipped = showRanged and { 16, 17 } or { 18 }
        for _, sl in ipairs(skipped) do
            ClearSlotOnModel(sl)
            ui.renderedSlots[sl] = "EMPTY"
        end
        local active = showRanged and { 18 } or { 16, 17 }
        for _, sl in ipairs(active) do
            local p = draftSlots[sl]
            if not p or p.hidden or not p.sourceID or p.sourceID <= 0 then
                ClearSlotOnModel(sl)
                ui.renderedSlots[sl] = "EMPTY"
            else
                ClearSlotOnModel(sl)
                local desiredIll = (not showRanged) and ((p.illusionID and p.illusionID > 0 and p.illusionID) or (p.enchantEffectID and p.enchantEffectID > 0 and p.enchantEffectID) or hideIll) or 0
                local info = {
                    appearanceID = p.sourceID,
                    illusionID = desiredIll,
                    secondaryAppearanceID = p.secondarySourceID or 0,
                }
                local ignoreChildren = sl ~= 16 or HasVisibleSlot(draftSlots, 17)
                local res = W.Call(ui.model.SetItemTransmogInfo, ui.model, info, sl, ignoreChildren)
                local ok = (res ~= nil) and (not okReason or res == okReason)
                if not ok and desiredIll > 0 then
                    info.illusionID = hideIll
                    res = W.Call(ui.model.SetItemTransmogInfo, ui.model, info, sl, ignoreChildren)
                    ok = (res ~= nil) and (not okReason or res == okReason)
                end
                ui.renderedSlots[sl] = SlotSig(p, true)
                if not ok and not HasDualPreview(draftSlots, showRanged) then
                    failedNames[#failedNames + 1] = slotNames[sl] or ("槽位" .. tostring(sl))
                end
            end
        end
    end
    if HasDualPreview(draftSlots, showRanged) then CheckDualPreview(draftSlots, failedNames) end
    ui.applying = false
    ui.model:SetFacing(ui.model.angle or 0)
    ui.model:SetCamDistanceScale(ui.model.distance or 1.08)
    ApplySheatheState()
    if alsoSafeWeapons or #failedNames > 0 then
        UpdatePreviewHint(draftSlots, showRanged, failedNames)
    end
end

local function CancelModelWork()
    sheatheToken = sheatheToken + 1
    enchantRetryToken = enchantRetryToken + 1
    armorWatchToken = armorWatchToken + 1
    reopenToken = reopenToken + 1
    dualCheckToken = dualCheckToken + 1
    ui.appliedDraftSig, ui.healedSig, ui.renderedSlots = nil, nil, {}
end

local function EnsureBaseModel()
    local model, preview = ui.model, W.GetPreview()
    local display = preview and W.previewRaces[preview.raceID][preview.sex]
    local unit, setID = W.LivePreviewUnit(preview)
    local key = unit and ("inspect:" .. setID) or display or "player"
    if ui.baseKey == key then return not ui.awaitingBaseModel end

    -- A race swap invalidates the render cache even if the clothing is identical.
    CancelModelWork()
    local token = reopenToken
    enchantRetrySig, failedTryOnCache = nil, {}
    ui.baseKey, ui.awaitingBaseModel = key, true
    if not display then
        model:SetUnit("player")
    elseif not unit or not W.Call(model.SetUnit, model, unit, false, true) then
        local ok, result = pcall(model.SetDisplayInfo, model, display)
        if not ok or result == false then
            W.Draft().preview, ui.baseKey = nil, "player"
            Message("无法载入该种族模型，已切回自己。收藏的穿搭已保留。", "warn")
            model:SetUnit("player")
        end
    end
    model:SetCamDistanceScale(model.distance)
    -- Cached models may not fire OnModelLoaded. A newer choice cancels this retry.
    C_Timer.After(0.22, function()
        if token ~= reopenToken or not ui.awaitingBaseModel then return end
        ui.awaitingBaseModel = false
        Preview(true)
    end)
    return false
end

Preview = function(force)
    if not ui.model or not ui.page or not ui.page:IsVisible() or ui.applying or ui.npcOriginal then return end
    if not EnsureBaseModel() then return end
    local draftSlots = W.Draft().slots
    local showRanged = ShouldShowRanged(draftSlots)
    local sig = DraftSignature(draftSlots)
    if not force and ui.appliedDraftSig == sig then
        return
    end
    if enchantRetrySig ~= sig then
        enchantRetrySig = sig
        enchantRetryCount = 0
    end

    ui.renderedSlots = ui.renderedSlots or {}
    local visibleCount = 0
    for _, def in ipairs(W.slots) do
        if HasVisibleSlot(draftSlots, def[1]) then
            visibleCount = visibleCount + 1
        end
    end

    ui.applying = true
    ui.appliedDraftSig = sig
    ui.healedSig = nil
    ui.lastTryOnKeys = nil
    ui.tryOnDowngraded = false
    armorWatchToken = armorWatchToken + 1

    -- Only strip the entire character naked when ALL 14 slots are actually empty (e.g. clicking "清空").
    if visibleCount == 0 then
        ui.model:Undress()
        ui.renderedSlots = {}
        ui.applying = false
        ui.model:SetFacing(ui.model.angle or 0)
        ui.model:SetCamDistanceScale(ui.model.distance or 1.08)
        ApplySheatheState()
        UpdatePreviewHint(draftSlots, false, nil)
        return
    end

    local hasUndressSlot = (type(ui.model.UndressSlot) == "function")
    local forceAll = force or (not hasUndressSlot)
    if not hasUndressSlot then
        ui.model:Undress()
        ui.renderedSlots = {}
    end

    local failedNames = {}
    local needEnchantRetry = false
    local pendingRetrySlots = {}
    local usedTryOnKeys = {}
    local okReason = Enum and Enum.ItemTryOnReason and Enum.ItemTryOnReason.Success
    local pendingReason = Enum and Enum.ItemTryOnReason and Enum.ItemTryOnReason.DataPending

    -- Phase 1: Armor slots (1..15, 19) via differential SetItemTransmogInfo + UndressSlot.
    -- Clicking weapons or enchants never undresses or disturbs already-dressed armor slots!
    ApplyArmorSlots(draftSlots, forceAll, failedNames)
    CalibrateModelInspect(draftSlots)

    -- Phase 2: Clear skipped weapon slot(s) ONLY (never touch armor)
    local skippedWeapons = showRanged and { 16, 17 } or { 18 }
    for _, sl in ipairs(skippedWeapons) do
        if forceAll or ui.renderedSlots[sl] ~= "EMPTY" then
            ClearSlotOnModel(sl)
            ui.renderedSlots[sl] = "EMPTY"
        end
    end

    -- Phase 3: Active weapon slot(s) (18 when browsing Ranged, else 16 & 17)
    -- 3-Tier Weapon Enchant Pipeline:
    --   Tier 1: Native SetItemTransmogInfo({ appearanceID, illusionID = desiredEnch }) (instant, zero TryOn!)
    --   Tier 2: Official 3-arg TryOn(sourceID, handName, desiredEnch) (explicit spellEnchantID!)
    --   Tier 3: Full 14-field item link + 3rd arg TryOn("item:ID:ENCH:0:0:0:0:0:0:60:0:0:0:0", handName, desiredEnch)
    local hideIll = W.GetHideIllusionID and W.GetHideIllusionID() or 0
    local activeWeapons = showRanged and { 18 } or { 16, 17 }
    local redrawPair = not showRanged and HasVisibleSlot(draftSlots, 16) and HasVisibleSlot(draftSlots, 17)
        and (forceAll or ui.renderedSlots[16] ~= SlotSig(draftSlots[16]) or ui.renderedSlots[17] ~= SlotSig(draftSlots[17]))
    if redrawPair then
        ClearSlotOnModel(17)
        ClearSlotOnModel(16)
    end
    for _, slot in ipairs(activeWeapons) do
        local p = draftSlots[slot]
        if not p or p.hidden or not p.sourceID or p.sourceID <= 0 then
            if forceAll or ui.renderedSlots[slot] ~= "EMPTY" then
                ClearSlotOnModel(slot)
                ui.renderedSlots[slot] = "EMPTY"
            end
        else
            local want = SlotSig(p, false)
            if redrawPair or forceAll or ui.renderedSlots[slot] ~= want then
                -- Always clear this weapon slot first so the player's own equipped enchant (e.g. Fiery)
                -- or previous preview glow never lingers underneath!
                if not redrawPair then ClearSlotOnModel(slot) end
                local handName = (slot == 16) and "MAINHANDSLOT" or ((slot == 17) and "SECONDARYHANDSLOT" or "RANGEDSLOT")
                local desiredEnch = 0
                if not showRanged then
                    if p.illusionID and p.illusionID > 0 then
                        desiredEnch = p.illusionID
                    elseif p.enchantEffectID and p.enchantEffectID > 0 then
                        desiredEnch = p.enchantEffectID
                    end
                end

                local weaponOk = false
                local enchantConfirmed = (desiredEnch == 0)

                -- Tier 1: Native SetItemTransmogInfo (passes desiredEnch directly as illusionID, or hideIll when 0)
                local info = {
                    appearanceID = p.sourceID,
                    illusionID = desiredEnch > 0 and desiredEnch or hideIll,
                    secondaryAppearanceID = p.secondarySourceID or 0,
                }
                local ignoreChildren = slot ~= 16 or HasVisibleSlot(draftSlots, 17)
                local res1 = W.Call(ui.model.SetItemTransmogInfo, ui.model, info, slot, ignoreChildren)
                if res1 ~= nil and (not okReason or res1 == okReason) then
                    weaponOk = true
                    if desiredEnch > 0 then
                        local gotIll = ModelSlotIllusionID(slot)
                        if gotIll == desiredEnch then
                            enchantConfirmed = true
                        end
                    else
                        -- If the player's real equipped enchant still bled through on illusionID=0, clear it safely
                        local gotIll = ModelSlotIllusionID(slot)
                        if gotIll and gotIll > 0 and hideIll > 0 and gotIll ~= hideIll then
                            info.illusionID = hideIll
                            W.Call(ui.model.SetItemTransmogInfo, ui.model, info, slot, ignoreChildren)
                        end
                    end
                elseif desiredEnch > 0 then
                    -- If SetItemTransmogInfo rejected desiredEnch as illusionID, dress the base weapon appearance first
                    info.illusionID = hideIll
                    local resBase = W.Call(ui.model.SetItemTransmogInfo, ui.model, info, slot, ignoreChildren)
                    if resBase ~= nil and (not okReason or resBase == okReason) then
                        weaponOk = true
                    end
                end

                -- If the chosen sourceID (e.g. an iLvl45 event dummy sharing Thunderfury's model) was rejected by
                -- SetItemTransmogInfo, automatically try same-model alternative sourceIDs (e.g. classic 19019)!
                if not weaponOk and not HasDualPreview(draftSlots, showRanged) then
                    for _, alt in ipairs(W.Alternatives(p, slot)) do
                        if alt and alt.sourceID and alt.sourceID > 0 and alt.sourceID ~= p.sourceID then
                            local altInfo = {
                                appearanceID = alt.sourceID,
                                illusionID = desiredEnch > 0 and desiredEnch or hideIll,
                                secondaryAppearanceID = p.secondarySourceID or 0,
                            }
                            local altRes = W.Call(ui.model.SetItemTransmogInfo, ui.model, altInfo, slot, ignoreChildren)
                            if (altRes == nil or (okReason and altRes ~= okReason)) and desiredEnch > 0 then
                                altInfo.illusionID = hideIll
                                altRes = W.Call(ui.model.SetItemTransmogInfo, ui.model, altInfo, slot, ignoreChildren)
                            end
                            if altRes ~= nil and (not okReason or altRes == okReason) then
                                weaponOk = true
                                if desiredEnch > 0 and ModelSlotIllusionID(slot) == desiredEnch then
                                    enchantConfirmed = true
                                end
                                break
                            end
                        end
                    end
                end

                -- Tier 2 & Tier 3: Only needed when desiredEnch > 0 and Tier 1 did not confirm illusionID == desiredEnch
                if desiredEnch > 0 and not enchantConfirmed then
                    local srcKey = "src:" .. tostring(p.sourceID) .. ":" .. tostring(desiredEnch) .. ":" .. tostring(slot)
                    if not failedTryOnCache[srcKey] then
                        local res2 = W.Call(ui.model.TryOn, ui.model, p.sourceID, handName, desiredEnch)
                        if res2 ~= nil and (not okReason or res2 == okReason) then
                            if IsModelArmorIntact(draftSlots) then
                                weaponOk = true
                                usedTryOnKeys[#usedTryOnKeys + 1] = srcKey
                                local gotIll2 = ModelSlotIllusionID(slot)
                                if gotIll2 == desiredEnch then
                                    enchantConfirmed = true
                                end
                            else
                                failedTryOnCache[srcKey] = true
                                ui.tryOnDowngraded = true
                                ApplyArmorSlots(draftSlots, true, nil)
                                W.Call(ui.model.SetItemTransmogInfo, ui.model, { appearanceID = p.sourceID, illusionID = hideIll, secondaryAppearanceID = p.secondarySourceID or 0 }, slot, ignoreChildren)
                            end
                        else
                            failedTryOnCache[srcKey] = true
                        end
                    end

                    -- Tier 3: Full 14-field item link + explicit 3rd arg spellEnchantID (for builds that parse item links)
                    if not enchantConfirmed and p.itemID and p.itemID > 0 then
                        local failKey = tostring(p.itemID) .. ":" .. tostring(desiredEnch) .. ":" .. tostring(slot)
                        local srcObj = W.Source(p.sourceID)
                        local canTryDress = (not srcObj or srcObj.canDisplay ~= false)
                            and (not (C_Item and C_Item.IsDressableItemByID) or W.Call(C_Item.IsDressableItemByID, p.itemID) ~= false)
                        if not canTryDress then
                            failedTryOnCache[failKey] = true
                        elseif not failedTryOnCache[failKey] then
                            local isCached = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(p.itemID) ~= nil)
                            if isCached then
                                local fullLink = ("item:%d:%d:0:0:0:0:0:0:60:0:0:0:0"):format(p.itemID, desiredEnch)
                                local res3 = W.Call(ui.model.TryOn, ui.model, fullLink, handName, desiredEnch)
                                if res3 ~= nil and (not okReason or res3 == okReason) then
                                    if IsModelArmorIntact(draftSlots) then
                                        weaponOk = true
                                        usedTryOnKeys[#usedTryOnKeys + 1] = failKey
                                    else
                                        failedTryOnCache[failKey] = true
                                        ui.tryOnDowngraded = true
                                        ApplyArmorSlots(draftSlots, true, nil)
                                        W.Call(ui.model.SetItemTransmogInfo, ui.model, { appearanceID = p.sourceID, illusionID = hideIll, secondaryAppearanceID = p.secondarySourceID or 0 }, slot, ignoreChildren)
                                    end
                                elseif pendingReason and res3 == pendingReason then
                                    needEnchantRetry = true
                                    pendingRetrySlots[#pendingRetrySlots + 1] = slot
                                else
                                    failedTryOnCache[failKey] = true
                                end
                            else
                                if C_Item and C_Item.RequestLoadItemDataByID and not requestedTryOnItem[p.itemID] then
                                    requestedTryOnItem[p.itemID] = true
                                    W.Call(C_Item.RequestLoadItemDataByID, p.itemID)
                                end
                                needEnchantRetry = true
                                pendingRetrySlots[#pendingRetrySlots + 1] = slot
                            end
                        end
                    end
                end

                -- Plain TryOn fallback if SetItemTransmogInfo rejected a special/legendary weapon (e.g. Warglaives)
                if not weaponOk and p.itemID and p.itemID > 0 then
                    local fbKey = tostring(p.itemID) .. ":0:" .. tostring(slot)
                    if not failedTryOnCache[fbKey] then
                        local isDressable = (not (C_Item and C_Item.IsDressableItemByID) or W.Call(C_Item.IsDressableItemByID, p.itemID) ~= false)
                        if isDressable then
                            local isCached = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(p.itemID) ~= nil)
                            if isCached then
                                local res = W.Call(ui.model.TryOn, ui.model, "item:" .. tostring(p.itemID), handName)
                                if res ~= nil and (not okReason or res == okReason) and IsModelArmorIntact(draftSlots) then
                                    weaponOk = true
                                    usedTryOnKeys[#usedTryOnKeys + 1] = fbKey
                                elseif pendingReason and res == pendingReason then
                                    needEnchantRetry = true
                                    pendingRetrySlots[#pendingRetrySlots + 1] = slot
                                else
                                    failedTryOnCache[fbKey] = true
                                    if not IsModelArmorIntact(draftSlots) then
                                        ApplyArmorSlots(draftSlots, true, nil)
                                    end
                                end
                            else
                                if C_Item and C_Item.RequestLoadItemDataByID and not requestedTryOnItem[p.itemID] then
                                    requestedTryOnItem[p.itemID] = true
                                    W.Call(C_Item.RequestLoadItemDataByID, p.itemID)
                                end
                                needEnchantRetry = true
                                pendingRetrySlots[#pendingRetrySlots + 1] = slot
                            end
                        else
                            failedTryOnCache[fbKey] = true
                        end
                    end
                end

                ui.renderedSlots[slot] = want
                if not weaponOk then
                    failedNames[#failedNames + 1] = slotNames[slot] or ("槽位" .. tostring(slot))
                end
            end
        end
    end

    if HasDualPreview(draftSlots, showRanged) then CheckDualPreview(draftSlots, failedNames) end

    if #usedTryOnKeys > 0 then
        ui.lastTryOnKeys = usedTryOnKeys
    end
    ui.applying = false

    -- Preserve current facing/zoom and enforce sheathed state
    ui.model:SetFacing(ui.model.angle or 0)
    ui.model:SetCamDistanceScale(ui.model.distance or 1.08)
    ApplySheatheState()
    sheatheToken = sheatheToken + 1
    local tok = sheatheToken
    C_Timer.After(0.08, function()
        if tok == sheatheToken and ui.page and ui.page:IsVisible() and not ui.npcOriginal then
            ApplySheatheState()
        end
    end)

    -- One-shot post-TryOn armor watchdog: catches asynchronous C++ model resets after TryOn
    -- without ever calling Undress() or looping!
    if #usedTryOnKeys > 0 then
        local wTok = armorWatchToken
        local wSig = sig
        local wKeys = usedTryOnKeys
        C_Timer.After(0.18, function()
            if wTok ~= armorWatchToken or not ui.page or not ui.page:IsVisible() or ui.npcOriginal then return end
            local curDraft = W.Draft().slots
            if DraftSignature(curDraft) ~= wSig then return end
            local curShowRanged = ShouldShowRanged(curDraft)
            if not IsModelArmorIntact(curDraft) then
                for _, fk in ipairs(wKeys) do failedTryOnCache[fk] = true end
                ui.tryOnDowngraded = true
                ui.healedSig = wSig
                HealModelSafe(curDraft, curShowRanged, true)
            elseif ui.healedSig ~= wSig then
                -- Silently re-assert armor SetItemTransmogInfo once (keeps weapon glow intact,
                -- guarantees GPU composite armor never drops even if OnModelLoaded did not fire).
                ui.healedSig = wSig
                HealModelSafe(curDraft, curShowRanged, false)
            end
        end)
    end

    -- Strict bounded retry (max 2 attempts per draft) ONLY for uncached weapon slots (never undresses armor!)
    if needEnchantRetry and #pendingRetrySlots > 0 and enchantRetryCount < 2 then
        enchantRetryCount = enchantRetryCount + 1
        enchantRetryToken = enchantRetryToken + 1
        local rTok = enchantRetryToken
        local rSig = sig
        local rSlots = pendingRetrySlots
        C_Timer.After(0.45, function()
            if rTok == enchantRetryToken and ui.page and ui.page:IsVisible() and not ui.npcOriginal then
                if DraftSignature(W.Draft().slots) == rSig then
                    for _, sl in ipairs(rSlots) do
                        if ui.renderedSlots then ui.renderedSlots[sl] = nil end
                    end
                    ui.appliedDraftSig = nil
                    Preview(false)
                end
            end
        end)
    end

    UpdatePreviewHint(draftSlots, showRanged, failedNames)
end

local function ShowPlayer(leaveNPC)
    if not ui.model then return end
    local wasNpc = ui.npcOriginal
    if leaveNPC or (ui.npcRequest and not ui.npcRequest.display) then ui.npcRequest = nil end
    ui.npcModel:Hide()
    ui.model:Show()
    ui.npcOriginal = false
    Preview(wasNpc and true or false)
    UpdateStageButtons()
end
W.ShowPlayer = ShowPlayer

local function ApplyNPCDisplay(request, display)
    request.display = display
    W.DB().npcs[request.id] = { name = request.name, displayID = display }
    local slots, matched, missing, approximate = W.MatchNPC(display)
    if not slots then
        ui.npcStatus = matched
        Message(matched, "warn")
    else
        AllSetDB.wardrobeDraft = { name = request.name .. " cos", slots = slots }
        state.npcDisplay, state.npcName = display, request.name
        ui.npcStatus = ("匹配：精确 %d · 相近 %d · 待补 %d（点「穿我身上」预览）"):format(matched, approximate or 0, #missing)
        SetMode("npcfit")
        W.Changed()
    end
    ui.previewHint:SetText(ui.npcStatus)
    UpdateStageButtons()
end

local function ReadNPCModel()
    if not ui.npcModel or not ui.npcRequest or not ui.page:IsVisible() then return end
    local request = ui.npcRequest
    local display = W.Call(ui.npcModel.GetDisplayInfo, ui.npcModel)
    if not display or display == 0 then return end
    if request.display == display then return end
    ApplyNPCDisplay(request, display)
end

local function PreviewNPC(npc)
    if not ui.npcModel then
        if npc.cachedDisplay then
            ApplyNPCDisplay({id = npc.id, name = npc.name}, npc.cachedDisplay)
        else
            Message("读取此 NPC 的模型需要在设置中开启 3D 人物预览", "warn")
        end
        return
    end
    ui.npcRequest = nil
    ui.npcModel:ClearModel()
    ui.model:Hide()
    ui.npcModel:Show()
    ui.npcOriginal = true
    ui.npcRequest = { id = npc.id, name = npc.name }
    ui.npcStatus = "正在读取「" .. npc.name .. "」的模型…"
    ui.previewHint:SetText(ui.npcStatus)
    ui.npcModel:SetCreature(npc.id)
    ui.npcModel.angle, ui.npcModel.distance = 0, 1.08
    ui.npcModel:SetFacing(0)
    ui.npcModel:SetCamDistanceScale(1.08)
    UpdateStageButtons()
    local request = ui.npcRequest
    if npc.cachedDisplay and G.WardrobeData and G.WardrobeData.models and G.WardrobeData.models[npc.cachedDisplay] then
        ApplyNPCDisplay(request, npc.cachedDisplay)
        return
    end
    C_Timer.After(0.15, function() if ui.npcRequest == request then ReadNPCModel() end end)
    C_Timer.After(6, function()
        if ui.npcRequest == request and not request.display then
            ui.npcStatus = "该 NPC 尚未缓存；可在游戏内选中他再点「收藏目标」"
            ui.previewHint:SetText(ui.npcStatus)
        end
    end)
end

local function TargetNPC()
    if not ui.npcModel then
        Message("读取目标 NPC 的模型需要在设置中开启 3D 人物预览", "warn")
        return
    end
    if not UnitExists("target") or UnitIsPlayer("target") then
        Message("请先选中一个 NPC", "warn")
        return
    end
    local guid = UnitGUID("target")
    if not guid or (issecretvalue and issecretvalue(guid)) then return end
    local id = tonumber(select(6, strsplit("-", guid)))
    if not id then
        Message("当前目标没有可读取的 NPC 编号", "warn")
        return
    end
    ui.npcRequest = nil
    ui.npcModel:ClearModel()
    ui.npcRequest = { id = id, name = UnitName("target") or ("NPC #" .. id) }
    ui.model:Hide()
    ui.npcModel:Show()
    ui.npcOriginal = true
    ui.npcModel:SetUnit("target")
    ui.npcModel.angle, ui.npcModel.distance = 0, 1.08
    ui.npcModel:SetFacing(0)
    ui.npcModel:SetCamDistanceScale(1.08)
    UpdateStageButtons()
    ReadNPCModel()
end

-- Unified smart target action: Player -> copy transmog; NPC -> cosplay breakdown
local function CaptureSmartTarget()
    if not UnitExists("target") then
        Message("请先选中一个玩家（收藏幻化）或 NPC（读取 cos 穿搭）", "warn")
        return
    end
    if UnitIsPlayer("target") then
        W.RequestInspect("target")
    else
        TargetNPC()
    end
end

OpenDetails = function(piece, slot)
    if state.mode ~= "sources" then
        state.returnMode = state.mode == "npcfit" and "npcfit" or (state.mode == "browse" and "browse" or "track")
    end
    state.detail, state.detailSlot = piece, slot
    SetMode("sources")
end

local function NPCOptionMenu(anchor, slot, options)
    local entries = {}
    for _, option in ipairs(options) do
        entries[#entries + 1] = {
            text = W.Name("item", option.source.itemID) .. " · " .. option.label,
            onClick = function()
                state.slot = slot
                W.ApplyNPCOption(slot, option)
                ShowPlayer()
            end,
        }
    end
    local selected = W.Draft().slots[slot]
    if selected and selected.sourceID and selected.sourceID > 0 then
        entries[#entries + 1] = {
            text = "查看已选物品的同模型 / 获取方式",
            onClick = function() OpenDetails(selected, slot) end,
        }
    end
    entries[#entries + 1] = {
        text = "去外观库手动挑选此部位",
        onClick = function()
            state.slot = slot
            state.subFilter = "all"
            state.sheatheFilter = "all"
            SetMode("browse")
        end,
    }
    UI.ShowDropdown(anchor, entries, 420)
end

local function ShowWeaponEnchantDropdown(anchor, targetSlot, forceSingleHand)
    local slot = (targetSlot == 17) and 17 or 16
    local draftSlots = W.Draft().slots
    local curPiece = draftSlots[slot]
    local curIll = curPiece and (curPiece.illusionID or 0) or 0
    local curEff = curPiece and (curPiece.enchantEffectID or 0) or 0

    local mhSrc = draftSlots[16] and draftSlots[16].sourceID and draftSlots[16].sourceID > 0 and W.Source(draftSlots[16].sourceID) or nil
    local ohSrc = draftSlots[17] and draftSlots[17].sourceID and draftSlots[17].sourceID > 0 and W.Source(draftSlots[17].sourceID) or nil
    local isDualWield = (mhSrc ~= nil and ohSrc ~= nil and W.IsMeleeWeapon(mhSrc) and W.IsMeleeWeapon(ohSrc))
    local applyBoth = (not forceSingleHand) and isDualWield and (state.syncDualEnchant ~= false)

    local function ApplyEnchantPick(preset, labelKind)
        if applyBoth then
            local n = W.SetWeaponEnchantBoth(preset)
            if n and n > 0 then
                ShowPlayer()
                if preset then
                    Message("已将「" .. preset.name .. "」" .. labelKind .. "同步应用到主副手双持")
                else
                    Message("已清除主副手全部附魔光效")
                end
            else
                Message("请先给主手或副手挑选武器", "warn")
            end
        else
            local ok, err = W.SetWeaponEnchant(slot, preset)
            if ok then
                ShowPlayer()
                if preset then
                    Message("已预览" .. (slotNames[slot] or "武器") .. labelKind .. "：" .. preset.name)
                else
                    Message("已清除" .. (slotNames[slot] or "武器") .. "附魔光效")
                end
            else
                Message(err, "warn")
            end
        end
    end

    local entries = {}
    if isDualWield and not forceSingleHand then
        entries[#entries + 1] = {
            text = "双持同步光效（主副手同时切换）",
            sub = state.syncDualEnchant and "已开启" or "仅当前手",
            checked = (state.syncDualEnchant ~= false),
            onClick = function()
                state.syncDualEnchant = not (state.syncDualEnchant ~= false)
                Message(state.syncDualEnchant and "已开启双持同步：切换附魔光效将同时作用于主手与副手" or ("已切为单手独立：现在仅修改" .. (slotNames[slot] or "当前手") .. "光效"))
            end,
        }
    end

    entries[#entries + 1] = {
        text = applyBoth and "无附魔光效（清除主副手全部光效）" or "无附魔光效（还原原貌）",
        sub = "清除光效",
        checked = (curIll == 0 and curEff == 0),
        onClick = function() ApplyEnchantPick(nil, "光效") end,
    }

    local classicList, illusionList = W.GetWeaponEnchants()
    if #illusionList > 0 then
        entries[#entries + 1] = { isHeader = true, text = "衣柜武器幻象（Transmog Illusions）" }
        for _, ill in ipairs(illusionList) do
            local preset = ill
            entries[#entries + 1] = {
                text = preset.name,
                sub = preset.sub,
                checked = (curIll == preset.illusionID),
                onClick = function() ApplyEnchantPick(preset, "幻象") end,
            }
        end
    end

    entries[#entries + 1] = {
        isHeader = true,
        text = applyBoth and "经典 / 无限服武器附魔光效（同步主副手）" or ("经典 / 无限服武器附魔光效（仅" .. (slotNames[slot] or "当前手") .. "）"),
    }
    for _, e in ipairs(classicList) do
        local preset = e
        entries[#entries + 1] = {
            text = preset.name,
            sub = preset.sub,
            checked = (curIll == 0 and curEff == preset.enchantEffectID),
            onClick = function() ApplyEnchantPick(preset, "光效") end,
        }
    end

    UI.ShowDropdown(anchor, entries, 290)
end

local function SourceMenu(anchor, s, slot)
    local piece = W.Piece(s)
    local offers = W.Market(W.Alternatives(piece, slot))
    local entries = {}
    if (slot == 16 or slot == 17) and s.invType == 13 then
        entries[#entries + 1] = { text = "试穿到主手", onClick = function() W.SetPiece(16, s.sourceID, true); ShowPlayer() end }
        entries[#entries + 1] = { text = "试穿到副手", onClick = function() W.SetPiece(17, s.sourceID, true); ShowPlayer() end }
        entries[#entries + 1] = { text = "主副手双持此款", onClick = function()
            W.SetPiece(16, s.sourceID, true)
            W.SetPiece(17, s.sourceID, true)
            ShowPlayer()
            Message("已将「" .. W.Name("item", s.itemID) .. "」双持穿戴到主副手")
        end }
    else
        entries[#entries + 1] = { text = "试穿这件", onClick = function() W.SetPiece(slot, s.sourceID); ShowPlayer() end }
    end
    entries[#entries + 1] = { text = "查看全部同模型与地图来源", onClick = function() OpenDetails(piece, slot) end }
    entries[#entries + 1] = { text = "AH 搜索最低价同模型", onClick = function() W.SearchAH(piece, slot) end }
    entries[#entries + 1] = { text = "AH 批量搜全部同模型候选", onClick = function() W.SearchAllAH(piece, slot) end }
    if offers[1] then
        entries[#entries + 1] = {
            text = "将最便宜同款加入购物清单（" .. UI.Money(offers[1].item.price) .. "）",
            onClick = function() W.AddOfferToCart(offers[1], slot) end,
        }
    end
    UI.ShowDropdown(anchor, entries, 272)
end

local function PreviewLabel(preview)
    return W.previewRaces[preview.raceID].name .. (preview.sex == 2 and " · 男" or " · 女")
end

local function SetMenu(anchor, set)
    local subscribed = W.DB().subscribed[set.id]
    local entries = {
        { text = "穿到 3D 试衣镜预览", onClick = function() W.LoadSet(set.id) end },
        { text = subscribed and "关闭获取追踪" or "开启获取追踪（支持多套）", onClick = function() W.Subscribe(set.id, not subscribed); Invalidate() end },
        { text = "用当前试衣镜覆盖更新此套", onClick = function()
            local ok, err = W.UpdateSet(set.id, W.Draft().slots)
            if ok then Message("已更新套装「" .. set.name .. "」"); Invalidate() else Message(err, "warn") end
        end },
        { text = "改名为左侧名称框里的名字", onClick = function()
            local name = ui.name:GetText():gsub("[\r\n|]", " ")
            if name:find("%S") and #name <= 180 then
                set.name = name
                W.Changed()
                Invalidate()
                Message("已改名为「" .. name .. "」")
            else
                Message("请先在左侧名称框输入新名字", "warn")
            end
        end },
        { text = "删除（归档可恢复）", onClick = function() W.Archive(set.id); Invalidate() end },
    }
    local preview = W.GetPreview()
    if preview and ui.model and not ui.npcOriginal and W.Draft().editingSetID == set.id then
        table.insert(entries, 2, {
            text = "仅保存试穿模型  " .. PreviewLabel(preview),
            onClick = function()
                set.preview = preview
                W.Changed()
                Message("已为「" .. set.name .. "」保存试穿模型，装备未改动。")
            end,
        })
    end
    UI.ShowDropdown(anchor, entries, 254)
end

local function OriginBadge(origin)
    local h = Hex()
    if origin == "inspect" then return ("|c%s[玩家收藏]|r"):format(AccentHex(0.24))
    elseif origin == "npc" then return ("|c%s[NPC cos]|r"):format(h.gold)
    elseif origin == "self" then return ("|c%s[自身快照]|r"):format(h.up)
    end
    return ("|c%s[自由搭配]|r"):format(h.dim)
end

local function OutfitTip(set)
    local lines = {}
    local preview = W.GetPreview(set)
    if preview then
        lines[#lines + 1] = "试穿模型  " .. PreviewLabel(preview)
    elseif set.origin == "inspect" then
        lines[#lines + 1] = "未记录种族和性别。试穿后手选模型，再点「更多」即可保存。"
    end
    for slot = 16, 17 do
        local piece = set.slots[slot]
        if piece and piece.equippedItemID then
            local line = slotNames[slot] .. "实装  " .. W.Name("item", piece.equippedItemID)
            if piece.itemID and piece.equippedItemID ~= piece.itemID then
                line = line .. "  ·  幻化为 " .. W.Name("item", piece.itemID)
            end
            lines[#lines + 1] = line
        end
    end
    lines[#lines + 1] = "左键试穿整套，点「更多」管理收藏。"
    return table.concat(lines, "\n")
end

-------------------------------------------------------------------------------
-- Row Builder for All 4 Main Modes + 2 Detail Drilldowns
-------------------------------------------------------------------------------
local function BuildRows()
    local rows = {}
    local q = state.query:lower()
    local h = Hex()
    local ar, ag, ab = Accent()
    local draftSlotsAll = W.Draft().slots
    local draftSlot = draftSlotsAll[state.slot]
    local otherWeaponSlot = (state.slot == 16) and draftSlotsAll[17] or ((state.slot == 17) and draftSlotsAll[16] or nil)

    if state.mode == "browse" then
        local list = W.Browse(state.slot, q, state.filter, state.subFilter, state.usableOnly, state.sheatheFilter)
        for _, r in ipairs(list) do
            local s = r.source
            local subLbl = W.SubclassLabel(s)
            local subTag = subLbl ~= "" and ("[" .. subLbl .. "] ") or ""
            local shTag = SheatheBadge(s)
            local isWorn = draftSlot and not draftSlot.hidden and draftSlot.sourceID == s.sourceID
            local isOtherWorn = otherWeaponSlot and not otherWeaponSlot.hidden and otherWeaponSlot.sourceID == s.sourceID
            local isFav = W.IsFavorite(s, state.slot)
            local wornState = (isWorn and isOtherWorn) and "both" or (isWorn and "cur" or (isOtherWorn and "other" or "none"))
            local wornTag = wornState == "both" and (" |c%s★双持试穿|r"):format(AccentHex(0.26))
                or (wornState == "cur" and (" |c%s★试穿中|r"):format(AccentHex(0.26))
                or (wornState == "other" and (" |c%s★%s试穿|r"):format(h.up, state.slot == 16 and "副手" or "主手") or ""))
            local sameTag = r.count > 1 and (" · |c%s同模型×%d|r"):format(AccentHex(0.24), r.count) or ""
            local ahTag = r.ahOffer and (" · |c%sAH %s|r"):format(h.gold, UI.Money(r.ahOffer.price)) or ""
            local displayTitle = ColoredName(r.name, s.quality) .. wornTag
                .. (r.count > 1 and ("  |c%s[×%d]|r"):format(h.dim, r.count) or "")
            local barColor = (isWorn or isOtherWorn) and { ar, ag, ab }
                or (isFav and { 1.0, 0.82, 0.32 } or (r.collected and { 0.35, 0.88, 0.54 } or (r.ahOffer and { 1.0, 0.82, 0.36 } or nil)))
            local rowObj
            rowObj = {
                title = r.name,
                displayTitle = displayTitle,
                sub = shTag .. subTag .. SourceState(s, r.collected) .. sameTag .. ahTag,
                source = s,
                slot = state.slot,
                count = r.count,
                ahOffer = r.ahOffer,
                barColor = barColor,
                isWorn = isWorn or isOtherWorn,
                wornState = wornState,
                click = function()
                    ui.keepBrowseRows = true
                    local _, pairedNote = W.SetPiece(state.slot, s.sourceID)
                    ui.keepBrowseRows = nil
                    ShowPlayer()
                    Draw()
                    if pairedNote then Message(pairedNote) end
                end,
                menu = function(anchor) SourceMenu(anchor, s, state.slot) end,
                action = "来源",
                actionClick = function() OpenDetails(W.Piece(s), state.slot) end,
                action2 = isFav and "★已藏" or "收藏",
                action2Kind = isFav and "gold" or "subtle",
                action2Click = function()
                    local nowFav = W.ToggleFavorite(s, state.slot)
                    rowObj.action2 = nowFav and "★已藏" or "收藏"
                    rowObj.action2Kind = nowFav and "gold" or "subtle"
                    if not rowObj.isWorn then
                        rowObj.barColor = nowFav and { 1.0, 0.82, 0.32 } or (r.collected and { 0.35, 0.88, 0.54 } or (r.ahOffer and { 1.0, 0.82, 0.36 } or nil))
                    end
                    Message(nowFav and ("已收藏单件「" .. r.name .. "」，已自动纳入获取追踪与地图标点") or ("已取消收藏单件「" .. r.name .. "」"))
                    if state.filter == "fav" and not nowFav then
                        Invalidate()
                    else
                        Draw()
                    end
                end,
                action3 = r.ahOffer and "AH" or nil,
                action3Kind = "primary",
                action3Click = function() W.SearchAH(W.Piece(s), state.slot) end,
                tip = (state.slot == 16 or state.slot == 17) and s.invType == 13
                    and "左键：立即试穿（蛋刀/哈卡莱战刃等成对武器支持自动双持配对） · 右键：指定穿到主手 / 副手 / 主副手双持"
                    or "左键：立即穿到左侧 3D 人物实时试穿 · 点「收藏」加入单件心愿并自动追踪 · 点「来源」看同模型/地图坐标",
            }
            rows[#rows + 1] = rowObj
        end
    elseif state.mode == "npc" then
        for _, n in ipairs(W.SearchNPC(q)) do
            local subParts = { "NPC #" .. n.id }
            if n.subname and n.subname ~= "" then subParts[#subParts + 1] = "<" .. n.subname .. ">" end
            if n.maxLv and n.maxLv > 0 then subParts[#subParts + 1] = "Lv " .. tostring(n.maxLv) end
            if n.hasModel then subParts[#subParts + 1] = ("|c%s已缓存可拆解|r"):format(h.up) end
            rows[#rows + 1] = {
                title = n.name,
                displayTitle = n.hasModel and ("|c" .. h.up .. "★ |r" .. n.name) or n.name,
                sub = table.concat(subParts, " · "),
                action = "查看",
                barColor = n.hasModel and { 0.35, 0.88, 0.54 } or nil,
                click = function() PreviewNPC(n) end,
                tip = "左键读取 NPC 外观并自动拆解同模型/相近款穿搭。",
            }
        end
    elseif state.mode == "npcfit" and state.npcDisplay then
        local model = G.WardrobeData.models[state.npcDisplay] or {}
        for _, def in ipairs(W.slots) do
            local slot = def[1]
            if model[slot] then
                local options = W.NPCOptions(state.npcDisplay, slot)
                local current = W.Draft().slots[slot]
                local selected = options[1]
                for _, option in ipairs(options) do
                    if current and current.npcReference == model[slot] and current.sourceID == option.source.sourceID then
                        selected = option
                        break
                    end
                end
                local name = selected and W.Name("item", selected.source.itemID) or "暂无相近候选"
                if q == "" or name:lower():find(q, 1, true) or def[2]:find(q, 1, true) or (selected and tostring(selected.source.itemID) == q) then
                    if selected then
                        local optCountStr = #options > 1 and (" · 共 " .. #options .. " 候选") or ""
                        local kindColor = selected.kind == 0 and { 0.35, 0.88, 0.54 } or { 1.0, 0.78, 0.35 }
                        local badge = selected.kind == 0 and ("|c%s[精确]|r"):format(h.up) or ("|c%s[≈相近]|r"):format(h.warn)
                        rows[#rows + 1] = {
                            title = def[2] .. " · " .. name,
                            displayTitle = def[2] .. " · " .. ColoredName(name, selected.source.quality) .. "  " .. badge,
                            source = selected.source,
                            barColor = kindColor,
                            action = "换款",
                            action2 = "来源",
                            action2Click = function() OpenDetails(W.NPCPiece(selected), slot) end,
                            sub = selected.label .. " · " .. SourceState(selected.source) .. optCountStr,
                            click = function()
                                state.slot = slot
                                W.ApplyNPCOption(slot, selected)
                                ShowPlayer()
                            end,
                            menu = function(anchor) NPCOptionMenu(anchor, slot, options) end,
                            tip = "左键穿到自己身上试穿 · 「换款」切候选 · 「来源」看地图与 AH 同款。",
                        }
                    else
                        rows[#rows + 1] = {
                            title = def[2] .. " · 暂无相近候选",
                            sub = "没有同部位的模型或纹理匹配，可去外观库自选",
                            action = "自选",
                            click = function()
                                state.slot = slot
                                state.subFilter = "all"
                                state.sheatheFilter = "all"
                                SetMode("browse")
                            end,
                        }
                    end
                end
            end
        end
    elseif state.mode == "sets" then
        local favHave, favTot = W.FavoriteProgress()
        if favTot > 0 and (q == "" or ("单件外观收藏"):find(q, 1, true)) then
            local trackFavOn = W.DB().trackFavorites ~= false
            local pctHex = favHave >= favTot and h.up or (trackFavOn and h.gold or h.mid)
            rows[#rows + 1] = {
                title = "★ 单件外观收藏（" .. tostring(favTot) .. " 件）",
                displayTitle = ("|c%s★ 单件外观收藏（%d 件）|r  |c%s[单件心愿]|r"):format(h.gold, favTot, AccentHex(0.24)),
                sub = ("已解锁 |c%s%d/%d|r · %s"):format(pctHex, favHave, favTot,
                    trackFavOn and ("|c" .. h.up .. "追踪中（自动地图标点与 AH 联动）|r") or "未追踪 · 点右侧开启追踪"),
                barColor = trackFavOn and { 1.0, 0.82, 0.32 } or nil,
                action = "查看",
                actionClick = function()
                    state.trackSetID = "favorites"
                    SetMode("track")
                end,
                action2 = trackFavOn and "追踪中" or "开启追踪",
                action2Kind = trackFavOn and "up" or "primary",
                action2Click = function()
                    W.SetTrackFavorites(not trackFavOn)
                    Message(trackFavOn and "已关闭单件收藏的获取追踪" or "已开启单件收藏的获取追踪与地图标点")
                    Invalidate()
                end,
                click = function()
                    state.trackSetID = "favorites"
                    SetMode("track")
                end,
                tip = "在外观库点击「收藏」的单件外观会自动汇总在这里，支持一键去获取追踪查地图坐标和 AH 同款。",
            }
        end
        for _, set in ipairs(W.Sets()) do
            if q == "" or set.name:lower():find(q, 1, true) then
                local have, total = W.Progress(set)
                local subOn = W.DB().subscribed[set.id] and true or false
                local pctColor = (total > 0 and have >= total) and h.up or (subOn and h.gold or h.mid)
                rows[#rows + 1] = {
                    title = (subOn and "★ " or "") .. set.name,
                    displayTitle = (subOn and ("|c" .. h.gold .. "★ |r") or "") .. set.name .. "  " .. OriginBadge(set.origin),
                    sub = ("已解锁 |c%s%d/%d|r · %s"):format(pctColor, have, total, subOn and ("|c" .. h.up .. "追踪中（地图/AH 联动）|r") or "未追踪 · 点右侧按钮开启"),
                    barColor = subOn and { ar, ag, ab } or ((total > 0 and have >= total) and { 0.35, 0.88, 0.54 } or nil),
                    action = "更多",
                    action2 = subOn and "追踪中" or "开启追踪",
                    action2Kind = subOn and "up" or "primary",
                    action2Click = function()
                        W.Subscribe(set.id, not subOn)
                        Message(subOn and ("已关闭「" .. set.name .. "」追踪") or ("已开启「" .. set.name .. "」获取追踪与地图标记"))
                        Invalidate()
                    end,
                    click = function() W.LoadSet(set.id) end,
                    menu = function(anchor) SetMenu(anchor, set) end,
                    tip = OutfitTip(set),
                }
            end
        end
    elseif state.mode == "track" then
        for _, r in ipairs(W.Tracked(state.trackSetID)) do
            local s = W.Source(r.piece.sourceID)
            local name = s and W.Name("item", s.itemID) or (slotNames[r.slot] .. "外观")
            local setJoined = table.concat(r.sets, " / ")
            if q == "" or name:lower():find(q, 1, true) or setJoined:lower():find(q, 1, true) or slotNames[r.slot]:find(q, 1, true) then
                local sum = W.SummarizePiece(r.piece, r.slot)
                local matchSrc = (state.trackSrc == "all")
                    or (state.trackSrc == "ah" and sum.cheapest ~= nil)
                    or (state.trackSrc == "vendquest" and (sum.vendN > 0 or sum.questN > 0))
                    or (state.trackSrc == "drop" and (sum.dropN > 0 or sum.worldDrop))
                if matchSrc then
                    local parts = { setJoined }
                    if sum.cheapest then
                        parts[#parts + 1] = ("|c%sAH %s|r"):format(h.gold, UI.Money(sum.cheapest.item.price))
                    end
                    if sum.vendN > 0 then parts[#parts + 1] = ("|c%s商人 %d|r"):format(h.up, sum.vendN) end
                    if sum.questN > 0 then parts[#parts + 1] = ("|c%s任务 %d|r"):format(AccentHex(0.24), sum.questN) end
                    if sum.dropN > 0 then parts[#parts + 1] = ("掉落 %d"):format(sum.dropN)
                    elseif sum.worldDrop then parts[#parts + 1] = "世界掉落" end

                    local sameBadge = sum.altCount > 1 and ("  |c%s[同模型×%d]|r"):format(AccentHex(0.24), sum.altCount) or ""
                    local secTag = r.secondary and "（第二外观）" or ""
                    local shTag = s and SheatheBadge(s) or ""
                    rows[#rows + 1] = {
                        title = slotNames[r.slot] .. secTag .. " · " .. name,
                        displayTitle = slotNames[r.slot] .. secTag .. " · " .. ColoredName(name, s and s.quality) .. sameBadge,
                        source = s,
                        barColor = sum.cheapest and { 1.0, 0.82, 0.36 } or (sum.bestSpot and { ar, ag, ab } or nil),
                        sub = shTag .. table.concat(parts, " · "),
                        action = "来源",
                        actionClick = function() OpenDetails(r.piece, r.slot) end,
                        action2 = sum.cheapest and "AH" or (sum.bestSpot and "地图" or "AH"),
                        action2Kind = sum.cheapest and "primary" or "default",
                        action2Click = function()
                            if sum.cheapest then
                                W.SearchAH(r.piece, r.slot)
                            elseif sum.bestSpot then
                                W.Waypoint(sum.bestSpot, "All Set: " .. name)
                            else
                                W.SearchAllAH(r.piece, r.slot)
                            end
                        end,
                        click = function() OpenDetails(r.piece, r.slot) end,
                        menu = function(anchor)
                            local entries = {
                                { text = "查看全部同模型装备与地图来源", onClick = function() OpenDetails(r.piece, r.slot) end },
                                { text = "AH 搜索最低价同模型", onClick = function() W.SearchAH(r.piece, r.slot) end },
                                { text = "AH 批量搜全部同模型候选", onClick = function() W.SearchAllAH(r.piece, r.slot) end },
                            }
                            if sum.cheapest then
                                entries[#entries + 1] = {
                                    text = "将最便宜同款加入购物清单（" .. UI.Money(sum.cheapest.item.price) .. "）",
                                    onClick = function() W.AddOfferToCart(sum.cheapest, r.slot) end,
                                }
                            end
                            if sum.bestSpot then
                                entries[#entries + 1] = {
                                    text = "导航至最近来源：" .. (sum.bestRoute and sum.bestRoute.name or "地图点"),
                                    onClick = function() W.Waypoint(sum.bestSpot, "All Set: " .. name) end,
                                }
                            end
                            UI.ShowDropdown(anchor, entries, 286)
                        end,
                        tip = "左键查看全部同模型与地图坐标 · 点右侧直接导航或 AH 搜最低价。",
                    }
                end
            end
        end
    elseif state.mode == "sources" and state.detail then
        local alternatives = W.Alternatives(state.detail, state.detailSlot)
        local offers = W.Market(alternatives)
        for i = 1, math.min(#offers, 4) do
            local offer = offers[i]
            local oName = W.Name("item", offer.source.itemID)
            local tag = i == 1 and ("|c%s★ AH 同模型最低价|r"):format(h.gold) or ("|c%sAH 在售 #%d|r"):format(h.mid, i)
            rows[#rows + 1] = {
                title = (i == 1 and "AH 最低价 · " or "AH 在售 · ") .. oName,
                displayTitle = tag .. " · " .. ColoredName(oName, offer.source.quality),
                source = offer.source,
                barColor = { 1.0, 0.82, 0.36 },
                sub = SheatheBadge(offer.source) .. UI.Money(offer.item.price) .. " · " .. (G.ScanAge(offer.scanned) or "扫描时间未知") .. " · 同模型直购解锁",
                action = "单买",
                action2 = "加清单",
                action2Kind = "subtle",
                action2Click = function() W.AddOfferToCart(offer, state.detailSlot) end,
                click = function() G.SearchSingleItem(offer.item, 1) end,
                tip = "左键直接在拍卖行搜索该挂单 · 点「加清单」并入总购物清单。",
            }
        end
        local seen = {}
        for _, s in ipairs(alternatives) do
            if not seen[s.itemID] then
                seen[s.itemID] = true
                local name = W.Name("item", s.itemID)
                if q == "" or name:lower():find(q, 1, true) or tostring(s.itemID) == q then
                    local subLbl = W.SubclassLabel(s)
                    local subStr = subLbl ~= "" and (subLbl .. " · ") or ""
                    local isFav = W.IsFavorite(s, state.detailSlot)
                    local itemRow
                    itemRow = {
                        title = name,
                        displayTitle = ColoredName(name, s.quality) .. "  |c" .. h.dim .. "[同模型]|r",
                        sub = SheatheBadge(s) .. subStr .. SourceState(s) .. " · #" .. s.itemID,
                        source = s,
                        barColor = isFav and { 1.0, 0.82, 0.32 } or (s.collected and { 0.35, 0.88, 0.54 } or { ar, ag, ab }),
                        action = "试穿",
                        actionClick = function() W.SetPiece(state.detailSlot, s.sourceID); ShowPlayer() end,
                        action2 = isFav and "★已藏" or "收藏",
                        action2Kind = isFav and "gold" or "subtle",
                        action2Click = function()
                            local nowFav = W.ToggleFavorite(s, state.detailSlot)
                            itemRow.action2 = nowFav and "★已藏" or "收藏"
                            itemRow.action2Kind = nowFav and "gold" or "subtle"
                            Message(nowFav and ("已收藏单件「" .. name .. "」") or ("已取消收藏单件「" .. name .. "」"))
                            Draw()
                        end,
                        click = function() W.SetPiece(state.detailSlot, s.sourceID); ShowPlayer() end,
                        menu = function(anchor) SourceMenu(anchor, s, state.detailSlot) end,
                        tip = "共用同一 3D 模型（注意核对武器背挂/腰挂标签）。左键实时试穿，点「收藏」加入单件心愿。",
                    }
                    rows[#rows + 1] = itemRow
                    local acquisition = s.unavailable and {} or W.Acquisition(s.itemID)
                    local shownDrops, omittedDrops = 0, 0
                    for _, a in ipairs(acquisition) do
                        local isDrop = (a.kind == "掉落" or a.kind == "容器")
                        if isDrop and shownDrops >= 8 then
                            omittedDrops = omittedDrops + 1
                        else
                            if isDrop then shownDrops = shownDrops + 1 end
                            local spot = a.spots and a.spots[1]
                            local map = spot and C_Map.GetMapInfo(spot.mapID)
                            local posStr = spot
                                and ((map and map.name or tostring(spot.mapID)) .. (" %.1f, %.1f"):format(spot.x * 100, spot.y * 100))
                                or (a.kind == "世界掉落" and "野外随机掉落" or "坐标待补充")
                            local metaParts = {}
                            if a.price and a.price > 0 then metaParts[#metaParts + 1] = "售价 " .. UI.Money(a.price) end
                            local rate = W.FormatDropChance(a.chance)
                            if rate then metaParts[#metaParts + 1] = rate end
                            if spot and spot.label then metaParts[#metaParts + 1] = spot.label end
                            metaParts[#metaParts + 1] = posStr
                            local kindHex = a.kind == "商人" and h.up or (a.kind == "任务" and AccentHex(0.24) or (a.kind == "世界掉落" and h.warn or h.mid))
                            rows[#rows + 1] = {
                                title = "  " .. a.kind .. " · " .. a.name,
                                displayTitle = ("  |c%s[%s]|r %s"):format(kindHex, a.kind, a.name),
                                sub = "  " .. table.concat(metaParts, " · "),
                                action = spot and "导航" or "搜AH",
                                click = function()
                                    if spot then
                                        W.Waypoint(spot, "All Set: " .. name)
                                    elseif a.kind == "世界掉落" then
                                        W.SearchAH(W.Piece(s), state.detailSlot)
                                    else
                                        Message("已知获取来源，但数据库暂无精确坐标", "warn")
                                    end
                                end,
                                menu = (a.spots and #a.spots > 1) and function(anchor)
                                    local entries = {}
                                    for _, pt in ipairs(a.spots) do
                                        local m = C_Map.GetMapInfo(pt.mapID)
                                        entries[#entries + 1] = {
                                            text = (pt.label and (pt.label .. " · ") or "") .. (m and m.name or tostring(pt.mapID)) .. (" %.1f, %.1f"):format(pt.x * 100, pt.y * 100),
                                            onClick = function() W.Waypoint(pt, "All Set: " .. name) end,
                                        }
                                    end
                                    if #entries > 0 then UI.ShowDropdown(anchor, entries, 290) end
                                end or nil,
                                tip = "来源：ForeverDB（按掉率排序）。左键地图导航（兼容原生与 TomTom），多坐标可右键切换。",
                            }
                        end
                    end
                    if omittedDrops > 0 then
                        itemRow.sub = itemRow.sub .. (" · 另折叠 %d 条低掉率"):format(omittedDrops)
                    end
                    if #acquisition == 0 then
                        itemRow.sub = itemRow.sub .. " · " .. (s.unavailable and "无获取途径" or "暂无掉落记录（可搜 AH）")
                    end
                end
            end
        end
    end
    state.rows, state.dirty = rows, false
end

local function UpdatePinLabel()
    if not ui.pins then return end
    if W.DB().showPins then
        local cnt = W.pinCount or 0
        ui.pins.label:SetText(cnt > 0 and ("地图标点：开(" .. cnt .. ")") or "地图标点：开")
        ui.pins:SetKind("up")
    else
        ui.pins.label:SetText("地图标点：关")
        ui.pins:SetKind("default")
    end
end
M.RefreshPinBadge = UpdatePinLabel

local function LayoutToolbarsAndRows()
    if not ui.search then return end
    local rightPad = -10
    if state.mode == "browse" then
        rightPad = -86
    elseif state.mode == "npc" then
        rightPad = -102
    elseif state.mode == "npcfit" then
        rightPad = -182
    elseif state.mode == "sets" then
        rightPad = -94
    elseif state.mode == "track" then
        rightPad = -192
    elseif state.mode == "sources" then
        rightPad = -194
    end
    ui.search:ClearAllPoints()
    ui.search:SetPoint("TOPLEFT", 10, -38)
    ui.search:SetPoint("TOPRIGHT", rightPad, -38)

    -- Browse mode uses a dedicated airy Row 3 filter chip bar; other modes sit higher
    local rowTopY = (state.mode == "browse") and -96 or -68
    for i, b in ipairs(ui.rows) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 8, rowTopY - (i - 1) * ROW_H)
        b:SetPoint("TOPRIGHT", -8, rowTopY - (i - 1) * ROW_H)
    end

    -- Lay out browse filter chips left-to-right cleanly with zero overlap
    if state.mode == "browse" then
        local x = 10
        local hasSub = W.GetSlotSubclasses(state.slot) ~= nil
        local isWeaponSlot = (state.slot == 16 or state.slot == 17)
        if hasSub then
            ui.subFilter:ClearAllPoints()
            ui.subFilter:SetPoint("TOPLEFT", x, -68)
            x = x + 92
        end
        if isWeaponSlot then
            ui.sheatheBackBtn:ClearAllPoints()
            ui.sheatheBackBtn:SetPoint("TOPLEFT", x, -68)
            x = x + 72
            ui.sheatheOtherBtn:ClearAllPoints()
            ui.sheatheOtherBtn:SetPoint("TOPLEFT", x, -68)
            x = x + 82
            ui.enchantBtn:ClearAllPoints()
            ui.enchantBtn:SetPoint("TOPLEFT", x, -68)
            x = x + 104
        end
        ui.filter:ClearAllPoints()
        ui.filter:SetPoint("TOPLEFT", x, -68)
    end
end

Draw = function()
    if not ui.page or not ui.page:IsVisible() then return end
    if state.dirty then BuildRows() end

    local p = Palette()
    local h = Hex()
    local total = #state.rows
    local pages = math.max(1, math.ceil(total / ROWS))
    state.page = math.max(1, math.min(state.page, pages))

    LayoutToolbarsAndRows()

    local draftAllSlots = W.Draft().slots
    local curDraftSlot = (state.mode == "browse") and draftAllSlots[state.slot] or nil
    local curOtherSlot = (state.mode == "browse") and ((state.slot == 16) and draftAllSlots[17] or ((state.slot == 17) and draftAllSlots[16] or nil)) or nil
    for i, b in ipairs(ui.rows) do
        local row = state.rows[(state.page - 1) * ROWS + i]
        b.data = row
        b:SetShown(row ~= nil)
        if row then
            if state.mode == "browse" and row.source then
                local wornCur = curDraftSlot and not curDraftSlot.hidden and curDraftSlot.sourceID == row.source.sourceID
                local wornOther = curOtherSlot and not curOtherSlot.hidden and curOtherSlot.sourceID == row.source.sourceID
                local wornNow = (wornCur and wornOther) and "both" or (wornCur and "cur" or (wornOther and "other" or "none"))
                if wornNow ~= row.wornState then
                    row.wornState = wornNow
                    row.isWorn = (wornNow ~= "none")
                    local wornTag = wornNow == "both" and (" |c%s★双持试穿|r"):format(AccentHex(0.26))
                        or (wornNow == "cur" and (" |c%s★试穿中|r"):format(AccentHex(0.26))
                        or (wornNow == "other" and (" |c%s★%s试穿|r"):format(h.up, state.slot == 16 and "副手" or "主手") or ""))
                    row.displayTitle = ColoredName(row.title, row.source.quality) .. wornTag
                        .. (row.count and row.count > 1 and ("  |c%s[×%d]|r"):format(h.dim, row.count) or "")
                    local ar, ag, ab = Accent()
                    local isFav = W.IsFavorite(row.source, state.slot)
                    row.barColor = row.isWorn and { ar, ag, ab }
                        or (isFav and { 1.0, 0.82, 0.32 } or (row.source.collected and { 0.35, 0.88, 0.54 } or (row.ahOffer and { 1.0, 0.82, 0.36 } or nil)))
                end
            end
            local z = (i % 2 == 0) and (p.zebra or FALLBACK_ZEBRA) or (p.zebraAlt or FALLBACK_ZEBRA_ALT)
            if row.isWorn then
                local ar, ag, ab = Accent()
                b.bg:SetColorTexture(ar, ag, ab, 0.14)
            else
                b.bg:SetColorTexture(z[1], z[2], z[3], z[4])
            end
            if row.barColor then
                b.bar:SetColorTexture(row.barColor[1], row.barColor[2], row.barColor[3], 0.92)
                b.bar:Show()
            else
                b.bar:Hide()
            end
            b.icon:SetTexture(row.source and row.source.icon or (state.mode == "npc" and 132311 or 132662))
            if row.source and row.source.quality and row.source.quality >= 2 then
                local qr, qg, qb = QualityColor(row.source.quality)
                b.iconBg:SetColorTexture(qr, qg, qb, 0.90)
            else
                b.iconBg:SetColorTexture(0.32, 0.42, 0.56, 0.55)
            end
            b.title:SetText(row.displayTitle or row.title)
            b.sub:SetText(row.sub or "")
            b.action.label:SetText(row.action or "查看")
            if row.action2 then
                b.action2.label:SetText(row.action2)
                b.action2:SetKind(row.action2Kind or "subtle")
                b.action2:Show()
            else
                b.action2:Hide()
            end
            if row.action3 then
                b.action3.label:SetText(row.action3)
                b.action3:SetKind(row.action3Kind or "primary")
                b.action3:Show()
            else
                b.action3:Hide()
            end
            local rightInset = row.action3 and -158 or (row.action2 and -116 or -60)
            b.title:SetPoint("TOPRIGHT", rightInset, -7)
            b.sub:SetPoint("TOPRIGHT", rightInset, -27)
        end
    end

    ui.paging:SetText(("%d / %d · %d 项"):format(state.page, pages, total))
    ui.prev:SetEnabled(state.page > 1)
    ui.next:SetEnabled(state.page < pages)

    for mode, b in pairs(ui.modes) do
        b:SetKind((state.mode == mode or (mode == "npc" and state.mode == "npcfit")) and "primary" or "subtle")
    end

    -- Top-right live mode summary badge
    local subN = W.SubscribedCount()
    if state.mode == "browse" then
        local shLabel = state.sheatheFilter == "back" and " · 仅背挂"
            or (state.sheatheFilter == "notback" and " · 非背挂" or "")
        ui.modeSummary:SetText(("%s%s · %d 款"):format(slotNames[state.slot] or "", shLabel, total))
    elseif state.mode == "npc" then
        ui.modeSummary:SetText(("NPC 搜索 · %d 条"):format(total))
    elseif state.mode == "npcfit" then
        ui.modeSummary:SetText("Cos · " .. (state.npcName or ""))
    elseif state.mode == "sets" then
        ui.modeSummary:SetText(("追踪中 |c%s%d|r 套"):format(AccentHex(0.24), subN))
    elseif state.mode == "track" then
        ui.modeSummary:SetText(("订 %d 套 · 缺 |c%s%d|r 款"):format(subN, total > 0 and h.gold or h.up, total))
    elseif state.mode == "sources" then
        ui.modeSummary:SetText((slotNames[state.detailSlot] or "") .. " · 同模型来源")
    end

    ui.empty:SetShown(total == 0)
    local empty = {
        browse = "没有匹配的外观模型\n可切换左侧部位、清空搜索或放宽类型/挂法筛选",
        npc = "没有匹配的 NPC\n可搜索中英文名称、称号或选中 NPC 后点中间「收藏目标」",
        npcfit = "没有匹配的服装候选\n可返回 NPC 列表或去外观库手动搭配",
        sets = "还没有收藏套装\n可在左侧点击「保存并订阅追踪」，或选中玩家点「收藏目标」",
        track = "当前没有待获取外观\n在「我的收藏」开启追踪后，这里会自动去重汇总全部同模型来源",
        sources = "暂无同模型来源记录",
    }
    ui.empty:SetText(empty[state.mode] or "暂无记录")

    -- Mode-specific toolbar controls
    local isBrowse = (state.mode == "browse")
    local hasSub = isBrowse and W.GetSlotSubclasses(state.slot) ~= nil
    local isWeaponSlot = isBrowse and (state.slot == 16 or state.slot == 17)

    ui.usableBtn:SetShown(isBrowse)
    ui.usableBtn:SetKind(state.usableOnly and "primary" or "subtle")
    ui.subFilter:SetShown(hasSub)
    if hasSub then
        local subLabel = "全部类型"
        for _, opt in ipairs(W.GetSlotSubclasses(state.slot) or {}) do
            if opt.key == state.subFilter then subLabel = opt.label; break end
        end
        ui.subFilter.label:SetText(subLabel)
        ui.subFilter:SetKind(state.subFilter ~= "all" and "primary" or "default")
    end

    ui.sheatheBackBtn:SetShown(isWeaponSlot)
    ui.sheatheBackBtn:SetKind(state.sheatheFilter == "back" and "up" or "subtle")
    ui.sheatheOtherBtn:SetShown(isWeaponSlot)
    ui.sheatheOtherBtn:SetKind(state.sheatheFilter == "notback" and "primary" or "subtle")
    ui.enchantBtn:SetShown(isWeaponSlot)
    if isWeaponSlot then
        local enchLbl = W.GetSlotEnchantLabel(W.Draft().slots[state.slot])
        ui.enchantBtn.label:SetText(enchLbl or "附魔光效")
        ui.enchantBtn:SetKind(enchLbl and "gold" or "default")
    end

    ui.filter:SetShown(isBrowse)
    local statusLbl = state.filter == "all" and "全部状态"
        or (state.filter == "fav" and "★单件收藏"
        or (state.filter == "collected" and "已解锁"
        or (state.filter == "ah" and "AH 有售" or "未解锁")))
    ui.filter.label:SetText(statusLbl)
    ui.filter:SetKind(state.filter == "fav" and "gold" or (state.filter ~= "all" and "primary" or "default"))

    ui.npcTargetTop:SetShown(state.mode == "npc")
    ui.saveNpcSub:SetShown(state.mode == "npcfit")
    ui.restore:SetShown(state.mode == "sets")
    ui.trackSetBtn:SetShown(state.mode == "track")
    ui.trackSrcBtn:SetShown(state.mode == "track")
    if state.mode == "track" then
        local setName = "全部追踪"
        if state.trackSetID == "favorites" then
            if W.FavoriteCount() > 0 then
                setName = "★ 单件收藏"
            else
                state.trackSetID = nil
            end
        elseif state.trackSetID then
            local st = W.DB().sets[state.trackSetID]
            if st and W.DB().subscribed[state.trackSetID] and not st.archived then
                setName = st.name
            else
                state.trackSetID = nil
            end
        end
        ui.trackSetBtn.label:SetText(setName)
        ui.trackSetBtn:SetKind(state.trackSetID and "primary" or "default")
        ui.trackSrcBtn.label:SetText(
            state.trackSrc == "ah" and "仅 AH 可买"
            or (state.trackSrc == "vendquest" and "商人·任务"
            or (state.trackSrc == "drop" and "副本·掉落" or "全部来源"))
        )
        ui.trackSrcBtn:SetKind(state.trackSrc ~= "all" and "primary" or "default")
    end
    ui.srcSearchAll:SetShown(state.mode == "sources")
    ui.back:SetShown(state.mode == "sources" or state.mode == "npcfit")
    ui.back.label:SetText(
        state.mode == "npcfit" and "返回 NPC"
        or (state.returnMode == "npcfit" and "返回搭配"
        or (state.returnMode == "browse" and "返回外观库" or "返回追踪"))
    )

    ui.search._placeholder:SetShown(ui.search:GetText() == "")
    ui.search._placeholder:SetText(
        state.mode == "npc" and "搜索 NPC 名称 / 称号 / ID…"
        or (state.mode == "track" and "搜索缺失外观或订阅套装…"
        or ("搜索" .. (slotNames[state.slot] or "物品") .. "名称 / ID…"))
    )

    UpdatePinLabel()
    local showBatch = (state.mode == "track" or state.mode == "sets")
    ui.batchAH:SetShown(showBatch)
    ui.pins:ClearAllPoints()
    ui.pins:SetPoint("BOTTOMRIGHT", showBatch and -142 or -10, 26)

    -- Left Draft Panel & Unlock Counter
    local draft = W.Draft()
    if not ui.name:HasFocus() then ui.name:SetText(draft.name or "我的穿搭") end
    ui.name._placeholder:SetShown(ui.name:GetText() == "")
    local have, tot = W.Progress({ slots = draft.slots })
    ui.draftProg:SetText(tot > 0 and ("|c%s%d/%d|r"):format(have >= tot and h.up or h.gold, have, tot) or "")

    for slot, b in pairs(ui.slotButtons) do
        local piece = draft.slots[slot]
        local s = piece and piece.sourceID and piece.sourceID > 0 and W.Source(piece.sourceID) or nil
        if s then
            b.icon:SetTexture(s.icon)
            if b.icon.SetDesaturated then b.icon:SetDesaturated(false) end
            if b.icon.SetAlpha then b.icon:SetAlpha(1) end
            local owned = W.IsCollected(piece, slot)
            b.bar:SetColorTexture(owned and 0.35 or 1.0, owned and 0.88 or 0.78, owned and 0.54 or 0.34, 0.92)
            b.bar:Show()
            local prefix = (piece.npcMatchKind and piece.npcMatchKind > 0) and "≈ " or ""
            b.label:SetText(slotNames[slot] .. "  " .. prefix .. ColoredName(W.Name("item", s.itemID), s.quality))
        else
            b.icon:SetTexture(EmptySlotTex(slot))
            if b.icon.SetDesaturated then b.icon:SetDesaturated(true) end
            if b.icon.SetAlpha then b.icon:SetAlpha(0.55) end
            b.bar:Hide()
            local emptyTxt = (piece and piece.hidden) and ("|c" .. h.dim .. "隐藏|r") or ("|c" .. h.dim .. "未选|r")
            b.label:SetText(slotNames[slot] .. "  " .. emptyTxt)
        end
        b:SetKind((state.mode == "browse" and state.slot == slot) and "primary" or "subtle")
    end

    UpdateStageButtons()

    ui.dataHint:SetText(ForeverDB
        and ("外观库 " .. (G.WardrobeData.build or "") .. " · 16,700 外观 / 9,064 NPC 模型 · 支持近战背挂识别与 3D 实时收刀预览")
        or "未安装 ForeverDB：仍可自由试穿、背挂筛选与 AH 搜同模型；安装 ForeverDB 解锁中文 NPC 与地图标点")
end

function M.Refresh()
    if not ui.page or not ui.page:IsVisible() then return end
    if ui.revision ~= W.revision then
        ui.revision = W.revision
        if not (ui.keepBrowseRows and state.mode == "browse") then
            state.dirty = true
        end
        Preview(false)
    end
    Draw()
end

-- Lightweight in-place refresh when GET_ITEM_INFO_RECEIVED resolves uncached item names/icons:
-- updates ONLY the 7 visible rows & left slot labels WITHOUT re-sorting or jumping the list!
function M.RefreshVisibleRows()
    if not ui.page or not ui.page:IsVisible() or not ui.rows then return end
    local h = Hex()
    for _, b in ipairs(ui.rows) do
        local row = b.data
        if row and b:IsShown() and row.source and row.source.sourceID then
            local fresh = W.Source(row.source.sourceID)
            if fresh then
                row.source = fresh
                b.icon:SetTexture(fresh.icon or 132662)
                if fresh.quality and fresh.quality >= 2 then
                    local qr, qg, qb = QualityColor(fresh.quality)
                    b.iconBg:SetColorTexture(qr, qg, qb, 0.90)
                else
                    b.iconBg:SetColorTexture(0.32, 0.42, 0.56, 0.55)
                end
                if state.mode == "browse" then
                    local freshName = W.Name("item", fresh.itemID)
                    if freshName and freshName ~= "" then
                        row.title = freshName
                        local wornTag = row.wornState == "both" and (" |c%s★双持试穿|r"):format(AccentHex(0.26))
                            or (row.wornState == "cur" and (" |c%s★试穿中|r"):format(AccentHex(0.26))
                            or (row.wornState == "other" and (" |c%s★%s试穿|r"):format(h.up, state.slot == 16 and "副手" or "主手") or ""))
                        row.displayTitle = ColoredName(freshName, fresh.quality) .. wornTag
                            .. (row.count and row.count > 1 and ("  |c%s[×%d]|r"):format(h.dim, row.count) or "")
                        b.title:SetText(row.displayTitle)
                    end
                end
            end
        end
    end
    local draft = W.Draft()
    for slot, b in pairs(ui.slotButtons or {}) do
        local piece = draft.slots[slot]
        local s = piece and piece.sourceID and piece.sourceID > 0 and W.Source(piece.sourceID) or nil
        if s then
            b.icon:SetTexture(s.icon)
            local prefix = (piece.npcMatchKind and piece.npcMatchKind > 0) and "≈ " or ""
            b.label:SetText(slotNames[slot] .. "  " .. prefix .. ColoredName(W.Name("item", s.itemID), s.quality))
        end
    end
end

local function EnsureStageModels(stage, stageBg)
    if ui.playerPreview then
        ui.model, ui.npcModel = ui.playerPreview, ui.npcPreview
        ui.model:Show()
        return
    end
    ui.model = CreateFrame("DressUpModel", nil, stage)
    UI.RegisterSurface(ui.model, "model", { bgTex = stageBg, baseColor = { 0.02, 0.04, 0.08, 0.45 } })
    ui.model:SetPoint("TOPLEFT", 8, -88)
    ui.model:SetPoint("BOTTOMRIGHT", -8, 68)
    ModelControls(ui.model)
    -- Controlled OnModelLoaded:
    -- 1. Changing the base character -> full Preview(true) once.
    -- 2. Unexpected async model reset (e.g. triggered by a quirky weapon TryOn) ->
    --    restore the visible equipment once per draft signature.
    ui.model:SetScript("OnModelLoaded", function()
        if not ui.model or not ui.page or not ui.page:IsVisible() or ui.npcOriginal or ui.applying then return end
        if ui.awaitingBaseModel then
            if type(ui.baseKey) == "number" then
                local display = W.Call(ui.model.GetDisplayInfo, ui.model)
                if display and display ~= ui.baseKey then return end
            end
            ui.awaitingBaseModel = false
            ui.renderedSlots = {}
            Preview(true)
            return
        end
        local curSig = ui.appliedDraftSig
        if curSig and ui.healedSig ~= curSig then
            ui.healedSig = curSig
            local curDraft = W.Draft().slots
            local curShowRanged = ShouldShowRanged(curDraft)
            local intact = IsModelArmorIntact(curDraft)
            if not intact and ui.lastTryOnKeys and #ui.lastTryOnKeys > 0 then
                for _, fk in ipairs(ui.lastTryOnKeys) do failedTryOnCache[fk] = true end
                ui.tryOnDowngraded = true
                HealModelSafe(curDraft, curShowRanged, true)
            else
                HealModelSafe(curDraft, curShowRanged, false)
            end
        end
    end)

    ui.npcModel = CreateFrame("PlayerModel", nil, stage)
    ui.npcModel:SetAllPoints(ui.model)
    ModelControls(ui.npcModel)
    ui.npcModel:Hide()
    ui.npcModel:SetScript("OnModelLoaded", ReadNPCModel)
    ui.playerPreview, ui.npcPreview = ui.model, ui.npcModel
end

function M.Build(page)
    ui.page = page
    ui.sheathed = false

    ---------------------------------------------------------------------------
    -- Left Glass Card (188px): Current Outfit Slots + Single Save & Subscribe
    ---------------------------------------------------------------------------
    local left = UI.MakeGlassCard(page)
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetWidth(188)

    Label(left, "当前穿搭", 13, 10, -8)

    local clearBtn = UI.MakeButton(left, 42, 20, "清空", "subtle")
    clearBtn:SetPoint("TOPRIGHT", -8, -6)
    clearBtn.label:SetFontObject(UI.Font(10))
    clearBtn:SetScript("OnClick", function()
        W.ClearAllSlots()
        ShowPlayer()
        Message("已清空当前试衣镜全部部位")
    end)

    ui.draftProg = UI.MakeLabel(left, 11, 0.72, 0.82, 0.94, 0.95)
    ui.draftProg:SetPoint("RIGHT", clearBtn, "LEFT", -6, 0)
    ui.draftProg:SetJustifyH("RIGHT")

    ui.slotButtons = {}
    for i, def in ipairs(W.slots) do
        local slot = def[1]
        local b = UI.MakeButton(left, 172, 24, def[2], "subtle")
        b:SetPoint("TOPLEFT", 8, -32 - (i - 1) * 26)
        b.label:SetFontObject(UI.Font(11))
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                local entries = {
                    { text = "隐藏此部位", onClick = function() W.ClearSlot(slot); ShowPlayer() end },
                }
                local piece = W.Draft().slots[slot]
                if (slot == 16 or slot == 17) and piece and piece.sourceID and piece.sourceID > 0 then
                    entries[#entries + 1] = {
                        text = "切换此手附魔光效…",
                        onClick = function() ShowWeaponEnchantDropdown(self, slot, true) end,
                    }
                end
                if piece and piece.sourceID and piece.sourceID > 0 then
                    entries[#entries + 1] = { text = "查看全部同模型与来源", onClick = function() OpenDetails(piece, slot) end }
                    entries[#entries + 1] = { text = "AH 搜索最低价同模型", onClick = function() W.SearchAH(piece, slot) end }
                    entries[#entries + 1] = { text = "AH 批量搜全部同模型", onClick = function() W.SearchAllAH(piece, slot) end }
                end
                UI.ShowDropdown(self, entries, 236)
            else
                state.slot = slot
                state.subFilter = "all"
                if slot ~= 16 and slot ~= 17 then
                    state.sheatheFilter = "all"
                end
                SetMode("browse")
                if not ui.npcOriginal then Preview(false) end
            end
        end)
        local contentParent = b._content or b
        b.bar = contentParent:CreateTexture(nil, "ARTWORK")
        b.bar:SetPoint("TOPLEFT", 1, -2)
        b.bar:SetPoint("BOTTOMLEFT", 1, 2)
        b.bar:SetWidth(2)
        b.bar:Hide()
        b.icon = contentParent:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(18, 18)
        b.icon:SetPoint("LEFT", 6, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", 28, 0)
        b.label:SetPoint("RIGHT", -4, 0)
        b.label:SetJustifyH("LEFT")
        b.label:SetWordWrap(false)
        ui.slotButtons[slot] = b
    end

    ui.name = UI.MakeGlassInput(left, "给这套穿搭起个名字…")
    ui.name:SetPoint("BOTTOMLEFT", 8, 38)
    ui.name:SetPoint("BOTTOMRIGHT", -8, 38)
    ui.name:SetMaxLetters(50)
    ui.name:SetScript("OnTextChanged", function(self) self._placeholder:SetShown(self:GetText() == "") end)

    local saveSub = UI.MakeButton(left, 172, 24, "保存并订阅追踪", "primary")
    saveSub:SetPoint("BOTTOMLEFT", 8, 8)
    saveSub.label:SetFontObject(UI.Font(11))
    saveSub:SetScript("OnClick", SaveDraftAndSubscribe)

    ---------------------------------------------------------------------------
    -- Center Glass Card (274px): Real-Time 3D Dressing Room + Sheathe Preview
    ---------------------------------------------------------------------------
    local stage = UI.MakeGlassCard(page)
    stage:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
    stage:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 8, 0)
    stage:SetWidth(274)

    Label(stage, "3D 试衣镜", 13, 10, -8)
    ui.poseBadge = UI.MakeLabel(stage, 10, 0.65, 0.78, 0.90, 0.92)
    ui.poseBadge:SetPoint("TOPRIGHT", -10, -10)
    ui.poseBadge:SetJustifyH("RIGHT")

    local btnSelf = Button(stage, "穿当前装备", 125, 8, -32, function()
        local ok, err = W.CaptureSelf()
        if not ok then Message(err, "warn") end
    end)
    btnSelf.label:SetFontObject(UI.Font(11))

    local btnTarget = Button(stage, "收藏目标", 125, 141, -32, CaptureSmartTarget, "default")
    btnTarget.label:SetFontObject(UI.Font(11))
    btnTarget._tipTitle = "智能收藏目标（玩家 / NPC）"
    btnTarget._tipBody = "收藏玩家的穿搭后，用对方的种族和性别预览。选中 NPC 可查看原貌并匹配同款。"

    ui.raceBtn = Button(stage, "选择种族", 104, 8, -60, ShowRaceMenu)
    if UI.AddChevron then UI.AddChevron(ui.raceBtn) end
    ui.raceBtn._tipTitle = "试穿种族"
    ui.raceBtn._tipBody = "切换种族或性别会保留当前穿搭。旧收藏没有角色资料时，默认用自己的角色预览。"
    ui.sexButtons = {}
    for sex = 2, 3 do
        ui.sexButtons[sex] = Button(stage, sex == 2 and "男" or "女", 32, 116 + (sex - 2) * 36, -60, function()
            local current = W.GetPreview() or W.UnitPreview("player")
            if current and (current.sex ~= sex or ui.npcOriginal) then W.SetPreview(current.raceID, sex) end
        end)
    end
    ui.selfModelBtn = Button(stage, "切回自己", 78, 188, -60, function() W.SetPreview(nil) end)
    ui.selfModelBtn._tipTitle = "用自己的角色试穿"
    ui.selfModelBtn._tipBody = "保留试衣镜里的穿搭。要查看自己身上的装备，请点「穿当前装备」。"

    local stageBg = stage:CreateTexture(nil, "BACKGROUND")
    stageBg:SetPoint("TOPLEFT", 8, -88)
    stageBg:SetPoint("BOTTOMRIGHT", -8, 68)

    ui.previewHint = UI.MakeLabel(stage, 10, 0.65, 0.76, 0.88, 0.94)
    ui.previewHint:SetPoint("BOTTOMLEFT", 8, 36)
    ui.previewHint:SetPoint("BOTTOMRIGHT", -8, 36)
    ui.previewHint:SetHeight(28)
    ui.previewHint:SetJustifyH("CENTER")

    -- Bottom 3 direct-manipulation 3D controls: Sheathe (back/hip live!) | Back/Front | Reset/NPC
    ui.sheatheBtn = UI.MakeButton(stage, 96, 24, "拔刀：看手持", "subtle")
    ui.sheatheBtn:SetPoint("BOTTOMLEFT", 8, 8)
    ui.sheatheBtn.label:SetFontObject(UI.Font(10))
    ui.sheatheBtn._tipTitle = "实时切换武器收刀 / 拔出"
    ui.sheatheBtn._tipBody = "收刀后查看武器在当前模型上的位置。相同外观的不同武器也可能分别挂在背上或腰间。"
    ui.sheatheBtn:SetScript("OnClick", function()
        ui.sheathed = not ui.sheathed
        ApplySheatheState()
        if ui.sheathed and ui.model and not IsFacingBack(ui.model.angle) then
            -- Gently pivot to 3/4 back view on first sheathe so back-mounted weapons are immediately visible
            SetModelFacing(math.pi * 0.85)
        end
    end)

    ui.turnBtn = UI.MakeButton(stage, 78, 24, "转到背面", "subtle")
    ui.turnBtn:SetPoint("LEFT", ui.sheatheBtn, "RIGHT", 4, 0)
    ui.turnBtn.label:SetFontObject(UI.Font(10))
    ui.turnBtn:SetScript("OnClick", function()
        local m = ui.npcOriginal and ui.npcModel or ui.model
        local back = m and IsFacingBack(m.angle) or false
        SetModelFacing(back and 0 or math.pi)
    end)

    ui.resetOrNpcBtn = UI.MakeButton(stage, 76, 24, "重置视角", "subtle")
    ui.resetOrNpcBtn:SetPoint("BOTTOMRIGHT", -8, 8)
    ui.resetOrNpcBtn.label:SetFontObject(UI.Font(10))
    ui.resetOrNpcBtn:SetScript("OnClick", function()
        if ui.npcRequest then
            if ui.npcOriginal then
                ShowPlayer()
            else
                ui.model:Hide()
                ui.npcModel:Show()
                ui.npcOriginal = true
                ui.previewHint:SetText(ui.npcStatus or "NPC 原貌")
                UpdateStageButtons()
            end
        else
            ResetModelCamera()
        end
    end)

    ---------------------------------------------------------------------------
    -- Right Glass Card: Clean 4-Tab Browser + Melee Back/Hip Filter + Tracker
    ---------------------------------------------------------------------------
    local right = UI.MakeGlassCard(page)
    right:SetPoint("TOPLEFT", stage, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)

    ui.modes = {}
    local modeDefs = {
        { "browse", "外观库",   74 },
        { "npc",    "NPC cos",  78 },
        { "sets",   "我的收藏", 80 },
        { "track",  "获取追踪", 80 },
    }
    local mx = 8
    for _, def in ipairs(modeDefs) do
        local mode = def[1]
        ui.modes[mode] = Button(right, def[2], def[3], mx, -8, function() SetMode(mode) end, "subtle")
        mx = mx + def[3] + 4
    end

    ui.modeSummary = UI.MakeLabel(right, 11, 0.70, 0.80, 0.92, 0.92)
    ui.modeSummary:SetPoint("TOPRIGHT", -10, -13)
    ui.modeSummary:SetJustifyH("RIGHT")

    ui.search = UI.MakeGlassInput(right, "搜索外观名称 / ID…")
    ui.search:SetPoint("TOPLEFT", 10, -38)
    ui.search:SetPoint("TOPRIGHT", -86, -38)
    local queryGeneration = 0
    ui.search:SetScript("OnTextChanged", function(self)
        self._placeholder:SetShown(self:GetText() == "")
        state.query = self:GetText()
        state.page = 1
        queryGeneration = queryGeneration + 1
        local token = queryGeneration
        C_Timer.After(0.22, function() if token == queryGeneration then Invalidate() end end)
    end)

    -- Row 2 right-edge toggle in Browse mode
    ui.usableBtn = UI.MakeButton(right, 70, 24, "仅本职业", "subtle")
    ui.usableBtn:SetPoint("TOPRIGHT", -10, -39)
    ui.usableBtn.label:SetFontObject(UI.Font(10))
    ui.usableBtn:SetScript("OnClick", function()
        state.usableOnly = not state.usableOnly
        state.page = 1
        Invalidate()
    end)

    -- Row 3 airy filter chips (Browse mode only)
    ui.subFilter = UI.MakeButton(right, 86, 22, "全部类型", "default")
    if UI.AddChevron then UI.AddChevron(ui.subFilter) end
    ui.subFilter:SetPoint("TOPLEFT", 10, -68)
    ui.subFilter.label:SetFontObject(UI.Font(10))
    ui.subFilter:SetScript("OnClick", function(self)
        local opts = W.GetSlotSubclasses(state.slot) or {}
        local entries = {}
        for _, o in ipairs(opts) do
            local key = o.key
            entries[#entries + 1] = {
                text = o.label,
                checked = (state.subFilter == key),
                onClick = function() state.subFilter = key; state.page = 1; Invalidate() end,
            }
        end
        if #entries > 0 then UI.ShowDropdown(self, entries, 150) end
    end)

    -- Dedicated melee weapon Back-Sheathed vs Non-Back-Sheathed 1-click toggles!
    ui.sheatheBackBtn = UI.MakeButton(right, 66, 22, "仅背挂", "subtle")
    ui.sheatheBackBtn:SetPoint("TOPLEFT", 102, -68)
    ui.sheatheBackBtn.label:SetFontObject(UI.Font(10))
    ui.sheatheBackBtn._tipTitle = "只看背在背上的近战武器"
    ui.sheatheBackBtn._tipBody = "筛选所有收刀后斜背在背上的近战武器（含风剑、幻影之刃、斩铁剑、哈卡莱战刃等单手背剑与双手武器），并自动把 3D 人物切到收刀背面视角方便实时预览。"
    ui.sheatheBackBtn:SetScript("OnClick", function()
        if state.sheatheFilter == "back" then
            state.sheatheFilter = "all"
        else
            state.sheatheFilter = "back"
            ui.sheathed = true
            if ui.npcOriginal then ShowPlayer() end
            ApplySheatheState()
            SetModelFacing(math.pi * 0.85)
        end
        state.page = 1
        Invalidate()
    end)

    ui.sheatheOtherBtn = UI.MakeButton(right, 76, 22, "腰挂/非背", "subtle")
    ui.sheatheOtherBtn:SetPoint("TOPLEFT", 174, -68)
    ui.sheatheOtherBtn.label:SetFontObject(UI.Font(10))
    ui.sheatheOtherBtn._tipTitle = "只看非背挂近战武器（腰挂 / 收起隐藏）"
    ui.sheatheOtherBtn._tipBody = "筛选收刀后挂在腰间或自动隐藏（拳套等）的近战武器，并切到收刀侧身视角方便对比。"
    ui.sheatheOtherBtn:SetScript("OnClick", function()
        if state.sheatheFilter == "notback" then
            state.sheatheFilter = "all"
        else
            state.sheatheFilter = "notback"
            ui.sheathed = true
            if ui.npcOriginal then ShowPlayer() end
            ApplySheatheState()
            SetModelFacing(math.pi * 0.25)
        end
        state.page = 1
        Invalidate()
    end)

    ui.enchantBtn = UI.MakeButton(right, 98, 22, "附魔光效", "default")
    if UI.AddChevron then UI.AddChevron(ui.enchantBtn) end
    ui.enchantBtn:SetPoint("TOPLEFT", 256, -68)
    ui.enchantBtn.label:SetFontObject(UI.Font(10))
    ui.enchantBtn._tipTitle = "实时预览武器附魔光效与幻象"
    ui.enchantBtn._tipBody = "为当前选中的主手/副手武器叠加十字军、烈焰、冰寒、生命偷取、邪恶、法术能量等附魔粒子特效，并支持一键同步双持；换武器时会自动保留已选光效。"
    ui.enchantBtn:SetScript("OnClick", function(self)
        ShowWeaponEnchantDropdown(self, state.slot)
    end)

    ui.filter = UI.MakeButton(right, 80, 22, "全部状态", "default")
    if UI.AddChevron then UI.AddChevron(ui.filter) end
    ui.filter:SetPoint("TOPLEFT", 360, -68)
    ui.filter.label:SetFontObject(UI.Font(10))
    ui.filter:SetScript("OnClick", function(self)
        local favN = W.FavoriteCount()
        UI.ShowDropdown(self, {
            { text = "全部外观", checked = (state.filter == "all"), onClick = function() state.filter = "all"; state.page = 1; Invalidate() end },
            { text = favN > 0 and ("★ 单件收藏（共 " .. favN .. " 件）") or "★ 单件收藏", checked = (state.filter == "fav"), onClick = function() state.filter = "fav"; state.page = 1; Invalidate() end },
            { text = "未解锁（优先推荐）", checked = (state.filter == "missing"), onClick = function() state.filter = "missing"; state.page = 1; Invalidate() end },
            { text = "已解锁", checked = (state.filter == "collected"), onClick = function() state.filter = "collected"; state.page = 1; Invalidate() end },
            { text = "AH 缓存有售同模型", checked = (state.filter == "ah"), onClick = function() state.filter = "ah"; state.page = 1; Invalidate() end },
        }, 196)
    end)

    -- Other mode toolbar buttons (Row 2 right edge)
    ui.npcTargetTop = UI.MakeButton(right, 86, 24, "读取目标NPC", "primary")
    ui.npcTargetTop:SetPoint("TOPRIGHT", -10, -39)
    ui.npcTargetTop.label:SetFontObject(UI.Font(10))
    ui.npcTargetTop:SetScript("OnClick", TargetNPC)

    ui.back = UI.MakeButton(right, 78, 24, "返回追踪", "subtle")
    ui.back:SetPoint("TOPRIGHT", -10, -39)
    ui.back.label:SetFontObject(UI.Font(10))
    ui.back:SetScript("OnClick", function()
        SetMode(state.mode == "npcfit" and "npc" or (state.returnMode or "track"))
    end)

    ui.saveNpcSub = UI.MakeButton(right, 88, 24, "收藏并订阅", "primary")
    ui.saveNpcSub:SetPoint("TOPRIGHT", -92, -39)
    ui.saveNpcSub.label:SetFontObject(UI.Font(10))
    ui.saveNpcSub:SetScript("OnClick", function()
        local id, err = W.Save(W.Draft().name or ((state.npcName or "NPC") .. " cos"), W.Draft().slots, "npc")
        if id then
            W.Subscribe(id, true)
            Message("已收藏并订阅「" .. W.DB().sets[id].name .. "」")
            SetMode("track")
        else
            Message(err, "warn")
        end
    end)

    ui.restore = UI.MakeButton(right, 78, 24, "恢复归档", "subtle")
    ui.restore:SetPoint("TOPRIGHT", -10, -39)
    ui.restore.label:SetFontObject(UI.Font(10))
    ui.restore:SetScript("OnClick", function(self)
        local entries = {}
        for _, set in pairs(W.DB().sets) do
            if set.archived then
                local st = set
                entries[#entries + 1] = {
                    text = st.name,
                    onClick = function() st.archived = nil; W.Changed(); Invalidate() end,
                }
            end
        end
        if #entries > 0 then UI.ShowDropdown(self, entries, 240) else Message("没有已归档的收藏", "warn") end
    end)

    ui.trackSrcBtn = UI.MakeButton(right, 82, 24, "全部来源", "default")
    ui.trackSrcBtn:SetPoint("TOPRIGHT", -10, -39)
    ui.trackSrcBtn.label:SetFontObject(UI.Font(10))
    ui.trackSrcBtn:SetScript("OnClick", function(self)
        UI.ShowDropdown(self, {
            { text = "全部来源", checked = (state.trackSrc == "all"), onClick = function() state.trackSrc = "all"; state.page = 1; Invalidate() end },
            { text = "仅 AH 缓存可买同模型", checked = (state.trackSrc == "ah"), onClick = function() state.trackSrc = "ah"; state.page = 1; Invalidate() end },
            { text = "商人直购 / 任务奖励", checked = (state.trackSrc == "vendquest"), onClick = function() state.trackSrc = "vendquest"; state.page = 1; Invalidate() end },
            { text = "副本 / 野外掉落", checked = (state.trackSrc == "drop"), onClick = function() state.trackSrc = "drop"; state.page = 1; Invalidate() end },
        }, 196)
    end)

    ui.trackSetBtn = UI.MakeButton(right, 92, 24, "全部追踪", "default")
    ui.trackSetBtn:SetPoint("TOPRIGHT", -96, -39)
    ui.trackSetBtn.label:SetFontObject(UI.Font(10))
    ui.trackSetBtn:SetScript("OnClick", function(self)
        local entries = {
            { text = "全部追踪套装（合并去重）", checked = (state.trackSetID == nil), onClick = function() state.trackSetID = nil; state.page = 1; Invalidate() end },
        }
        if W.FavoriteCount() > 0 then
            entries[#entries + 1] = {
                text = "★ 单件外观收藏（" .. tostring(W.FavoriteCount()) .. " 件）",
                checked = (state.trackSetID == "favorites"),
                onClick = function() state.trackSetID = "favorites"; state.page = 1; Invalidate() end,
            }
        end
        for _, set in ipairs(W.Sets()) do
            if W.DB().subscribed[set.id] then
                local sid = set.id
                entries[#entries + 1] = {
                    text = "★ " .. set.name,
                    checked = (state.trackSetID == sid),
                    onClick = function() state.trackSetID = sid; state.page = 1; Invalidate() end,
                }
            end
        end
        UI.ShowDropdown(self, entries, 240)
    end)

    ui.srcSearchAll = UI.MakeButton(right, 98, 24, "AH搜全部同款", "primary")
    ui.srcSearchAll:SetPoint("TOPRIGHT", -92, -39)
    ui.srcSearchAll.label:SetFontObject(UI.Font(10))
    ui.srcSearchAll:SetScript("OnClick", function()
        if state.detail and state.detailSlot then
            W.SearchAllAH(state.detail, state.detailSlot)
        end
    end)

    ---------------------------------------------------------------------------
    -- 7 Crisp Atmospheric Glass Rows (Consistent Left-Click Try-On!)
    ---------------------------------------------------------------------------
    ui.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, right)
        row:SetPoint("TOPLEFT", 8, -96 - (i - 1) * ROW_H)
        row:SetPoint("TOPRIGHT", -8, -96 - (i - 1) * ROW_H)
        row:SetHeight(ROW_H - 2)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints()

        row.bar = row:CreateTexture(nil, "ARTWORK")
        row.bar:SetPoint("TOPLEFT", 0, -3)
        row.bar:SetPoint("BOTTOMLEFT", 0, 3)
        row.bar:SetWidth(2)
        row.bar:Hide()

        row.iconBg = row:CreateTexture(nil, "BORDER")
        row.iconBg:SetSize(34, 34)
        row.iconBg:SetPoint("LEFT", 6, 0)
        row.iconBg:SetColorTexture(0.32, 0.42, 0.56, 0.55)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(32, 32)
        row.icon:SetPoint("CENTER", row.iconBg, "CENTER", 0, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        row.title = Label(row, "", 12, 48, -7)
        row.title:SetPoint("TOPRIGHT", -66, -7)
        row.title:SetWordWrap(false)

        row.sub = Label(row, "", 10, 48, -27)
        row.sub:SetPoint("TOPRIGHT", -66, -27)
        row.sub:SetWordWrap(false)
        row.sub:SetTextColor(0.62, 0.74, 0.87, 0.94)

        row.action = UI.MakeButton(row, 48, 24, "来源", "subtle")
        row.action:SetPoint("RIGHT", -4, 0)
        row.action.label:SetFontObject(UI.Font(10))
        row.action:SetScript("OnClick", function()
            if row.data then
                if row.data.actionClick then row.data.actionClick()
                elseif row.data.menu then row.data.menu(row.action)
                elseif row.data.click then row.data.click() end
            end
        end)

        row.action2 = UI.MakeButton(row, 52, 24, "收藏", "subtle")
        row.action2:SetPoint("RIGHT", row.action, "LEFT", -4, 0)
        row.action2.label:SetFontObject(UI.Font(10))
        row.action2:SetScript("OnClick", function()
            if row.data and row.data.action2Click then row.data.action2Click() end
        end)
        row.action2:Hide()

        row.action3 = UI.MakeButton(row, 38, 24, "AH", "primary")
        row.action3:SetPoint("RIGHT", row.action2, "LEFT", -4, 0)
        row.action3.label:SetFontObject(UI.Font(10))
        row.action3:SetScript("OnClick", function()
            if row.data and row.data.action3Click then row.data.action3Click() end
        end)
        row.action3:Hide()

        row:SetScript("OnClick", function(self, button)
            if not self.data then return end
            if button == "RightButton" and self.data.menu then
                self.data.menu(self)
            elseif self.data.click then
                self.data.click()
            end
        end)
        row:SetScript("OnEnter", function(self)
            if self.data then Tooltip(self, self.data.source, self.data.tip) end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)

        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(0.40, 0.72, 1.0, 0.09)
        ui.rows[i] = row
    end

    ui.empty = Label(right, "", 12, 20, -170)
    ui.empty:SetPoint("TOPRIGHT", -20, -170)
    ui.empty:SetJustifyH("CENTER")

    ---------------------------------------------------------------------------
    -- Bottom Paging + Map Pins + One-Click AH Batch Search
    ---------------------------------------------------------------------------
    ui.prev = UI.MakeButton(right, 28, 24, "<", "default")
    ui.prev:SetPoint("BOTTOMLEFT", 10, 26)
    ui.prev.label:SetFontObject(UI.Font(11))
    ui.prev:SetScript("OnClick", function() state.page = state.page - 1; Draw() end)

    ui.paging = UI.MakeLabel(right, 11, 0.78, 0.86, 0.96, 0.92)
    ui.paging:SetPoint("LEFT", ui.prev, "RIGHT", 6, 0)
    ui.paging:SetWidth(104)
    ui.paging:SetJustifyH("CENTER")

    ui.next = UI.MakeButton(right, 28, 24, ">", "default")
    ui.next:SetPoint("LEFT", ui.paging, "RIGHT", 6, 0)
    ui.next.label:SetFontObject(UI.Font(11))
    ui.next:SetScript("OnClick", function() state.page = state.page + 1; Draw() end)

    right:EnableMouseWheel(true)
    right:SetScript("OnMouseWheel", function(_, delta)
        state.page = state.page - (delta > 0 and 1 or -1)
        Draw()
    end)

    ui.batchAH = UI.MakeButton(right, 126, 24, "一键 AH 搜同模型", "primary")
    ui.batchAH:SetPoint("BOTTOMRIGHT", -10, 26)
    ui.batchAH.label:SetFontObject(UI.Font(10))
    ui.batchAH:SetScript("OnClick", function()
        W.SearchAllTrackedAH(state.mode == "track" and state.trackSetID or nil)
    end)
    ui.batchAH:Hide()

    ui.pins = UI.MakeButton(right, 124, 24, "地图标点：关", "default")
    ui.pins:SetPoint("BOTTOMRIGHT", -10, 26)
    ui.pins.label:SetFontObject(UI.Font(10))
    ui.pins:SetScript("OnClick", function()
        if not (LibStub and LibStub("HereBeDragons-Pins-2.0", true)) then
            Message("批量地图标记需要 HandyNotes；单个来源仍可直接点击导航", "warn")
            return
        end
        W.DB().showPins = not W.DB().showPins
        W.RefreshPins()
        Draw()
        if W.DB().showPins then
            Message("已开启世界地图标点：自动聚合所有追踪套装的缺失同模型来源")
        else
            Message("已关闭世界地图幻化标点")
        end
    end)

    ui.dataHint = UI.MakeLabel(right, 9, 0.56, 0.65, 0.76, 0.90)
    ui.dataHint:SetPoint("BOTTOMLEFT", 10, 6)
    ui.dataHint:SetPoint("BOTTOMRIGHT", -10, 6)
    ui.dataHint:SetWordWrap(false)

    local function OnStageShown()
        if not AllSetDB.wardrobeBeta then return end
        local now = GetTime and GetTime() or 0
        if ui.lastShownAt == now and now > 0 then return end
        ui.lastShownAt = now
        W.LoadDatabase()
        W.Index()
        if not ui.initialized then
            ui.initialized = true
            W.DB()
            if not next(W.Draft().slots) then W.CaptureSelf() end
        end
        if not AllSetDB.showPlayerModels then
            ui.previewHint:SetText("在设置中开启 3D 人物预览即可试穿")
            M.Refresh()
            return
        end
        if not ui.model then EnsureStageModels(stage, stageBg) end
        -- WoW's DressUpModel resets preview overrides back to the player's real equipped gear
        -- whenever the parent window is hidden and shown again; always force a clean re-apply!
        CancelModelWork()
        if ui.model.GetModelFileID and not W.Call(ui.model.GetModelFileID, ui.model) then
            ui.baseKey = nil
        elseif type(ui.baseKey) == "number" and W.Call(ui.model.GetDisplayInfo, ui.model) ~= ui.baseKey then
            ui.baseKey = nil
        end
        state.dirty = true
        M.Refresh()
        Preview(false)
        if not ui.npcOriginal and not ui.awaitingBaseModel then
            -- OnShow can reset weapons one frame after the parent reopens.
            local openTok = reopenToken
            C_Timer.After(0.10, function()
                if openTok == reopenToken then Preview(true) end
            end)
        end
    end

    local function OnStageHidden()
        if ui.awaitingBaseModel then ui.baseKey = nil end
        ui.awaitingBaseModel = false
        ui.lastShownAt = nil
        CancelModelWork()
    end

    function M.ReleasePreview()
        OnStageHidden()
        local player, npc = ui.model, ui.npcModel
        ui.model, ui.npcModel, ui.npcRequest, ui.npcOriginal = nil, nil, nil, false
        ui.baseKey = nil
        if player then player:Hide(); player:ClearModel() end
        if npc then npc:Hide(); npc:ClearModel() end
    end

    M.OnWindowShow = OnStageShown
    M.OnWindowHide = OnStageHidden
    page:SetScript("OnShow", OnStageShown)
    page:SetScript("OnHide", OnStageHidden)
end

function M.CheckPlan()
    W.RequestInspect("target")
end

G.RegisterModule("wardrobe", addonName)
