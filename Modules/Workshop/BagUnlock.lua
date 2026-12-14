local _, G = ...
local Workshop = G.Workshop

-------------------------------------------------------------------------------
--  BagUnlock.lua
--  Modifier + Left-Click overlay for bags (Baganator, Blizzard default bags,
--  EllesmereUIBags, etc.) and direct Modifier + Left-Click on Trade Slot 7.
--
--  Zero taint: a single SecureActionButtonTemplate owned by Workshop is
--  positioned above the hovered slot out of combat only, and hidden on leave
--  or PLAYER_REGEN_DISABLED. Native bag/trade frames are never modified.
-------------------------------------------------------------------------------
local overlayBtn
local hovered -- { kind="bag"|"trade7", owner=frame, bag=n, slot=n, spellID=n, info=table }
local eventFrame
local hookedHide = setmetatable({}, { __mode = "k" })

local function HookOwnerHide(owner)
    if not owner or hookedHide[owner] or not owner.HookScript then return end
    hookedHide[owner] = true
    owner:HookScript("OnHide", function(self)
        if hovered and hovered.owner == self then
            hovered = nil
        end
        if overlayBtn and overlayBtn._target and overlayBtn._target.owner == self then
            Workshop:HideBagOverlay()
        end
    end)
end

-- A slot can be recycled between the tooltip, a bag update and mouse release.
local function SameBagTarget(target, spell, info)
    local original = target.info
    return spell == target.spellID and info and not info.containerLocked and not info.skillTooLow
        and original.itemID == info.itemID and (not original.guid or original.guid == info.guid)
        and (not original.hyperlink or original.hyperlink == info.hyperlink)
end

local function Disarm(btn)
    btn:SetAttribute("type", nil)
    btn:SetAttribute("spell", nil)
    btn:SetAttribute("target-bag", nil)
    btn:SetAttribute("target-slot", nil)
    btn:SetAttribute("macrotext", nil)
end

local function CreateOverlayButton()
    local btn = CreateFrame("Button", "AllSetWorkshopBagOverlayBtn", UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    btn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    btn:SetFrameStrata("TOOLTIP")
    btn:Hide()
    -- No cast or loot can change the overlay while it is hidden.
    btn:SetScript("OnShow", function()
        eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
        eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    end)
    btn:SetScript("OnHide", function()
        eventFrame:UnregisterEvent("BAG_UPDATE_DELAYED")
        eventFrame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    end)
    btn:SetAttribute("_onstate-combat", [[if newstate == "on" then self:Hide() end]])
    RegisterStateDriver(btn, "combat", "[combat] on; off")

    -- Crisp emerald glow border + soft tint so it is unmistakable when armed
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.22, 0.85, 0.66, 0.16)

    local borderSize = 2
    local function MakeEdge()
        local t = btn:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(0.22, 0.85, 0.66, 0.95)
        return t
    end
    local top = MakeEdge()
    top:SetPoint("TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", 0, 0)
    top:SetHeight(borderSize)
    local bottom = MakeEdge()
    bottom:SetPoint("BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(borderSize)
    local left = MakeEdge()
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetWidth(borderSize)
    local right = MakeEdge()
    right:SetPoint("TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)
    right:SetWidth(borderSize)

    local badge = btn:CreateTexture(nil, "OVERLAY", nil, 2)
    badge:SetSize(16, 16)
    badge:SetPoint("TOPRIGHT", -1, -1)
    badge:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.badge = badge
    local scrollLabel = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scrollLabel:SetPoint("BOTTOM", 0, 3)
    scrollLabel:SetText(Workshop.L.SCROLL_BADGE)
    scrollLabel:SetTextColor(0.4, 1, 0.8)
    local strip = btn:CreateTexture(nil, "ARTWORK")
    strip:SetPoint("BOTTOMLEFT", 2, 2)
    strip:SetPoint("BOTTOMRIGHT", -2, 2)
    strip:SetHeight(14)
    strip:SetColorTexture(0.02, 0.07, 0.08, 0.9)
    btn.scrollStrip = strip
    btn.scrollLabel = scrollLabel

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.18)

    btn:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then self._pressed = self._target end
    end)
    btn:SetScript("PreClick", function(self, _, down)
        if down or InCombatLockdown() then return end
        local target, pressed = self._target, self._pressed
        self._pressed = nil
        if not target then Disarm(self) return end
        if target.kind ~= "bag" then
            if pressed and pressed.kind ~= target.kind then Workshop:HideBagOverlay() end
            return
        end
        local spell, info = Workshop:InspectBagItem(target.bag, target.slot, true)
        if Workshop.active and Workshop.db.bagEnabled and Workshop:IsModifierDown(target.spellID)
            and SameBagTarget(target, spell, info)
            and (not pressed or (pressed.kind == "bag" and pressed.bag == target.bag
                and pressed.slot == target.slot and SameBagTarget(pressed, spell, info))) then return end
        Workshop:HideBagOverlay()
    end)

    btn:SetScript("OnEnter", function(self)
        local target = self._target
        if not target then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if target.kind == "bag" then
            GameTooltip:SetBagItem(target.bag, target.slot)
        elseif target.kind == "trade7" then
            GameTooltip:SetTradeTargetItem(7)
        end
        local spellName = Workshop:GetSpellName(target.spellID) or ""
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(Workshop.L.TIP_HINT_CLICK_NOW, spellName), 0.22, 0.85, 0.66)
        if target.kind == "bag" then Workshop:AddConflictTip(GameTooltip, target.spellID) end
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
        Workshop:HideBagOverlay()
        if hovered and hovered.owner and not hovered.owner:IsMouseOver() then
            hovered = nil
        end
    end)

    return btn
end

function Workshop:ResetBagTarget()
    hovered = nil
    if overlayBtn then overlayBtn._pressed = nil end
    self:HideBagOverlay()
end

function Workshop:HideBagOverlay()
    if not overlayBtn then return end
    if InCombatLockdown() then return end
    if GameTooltip:IsOwned(overlayBtn) then
        GameTooltip:Hide()
    end
    Disarm(overlayBtn)
    overlayBtn:Hide()
    overlayBtn:ClearAllPoints()
    overlayBtn._target = nil
end

local function ShowOverlay(target)
    if not Workshop.active then return end
    if InCombatLockdown() or not target or not target.owner then return end
    if not target.owner:IsVisible() or not target.owner:IsMouseOver() then
        hovered = nil
        Workshop:HideBagOverlay()
        return
    end

    if not overlayBtn then
        overlayBtn = CreateOverlayButton()
    end

    HookOwnerHide(target.owner)

    overlayBtn:ClearAllPoints()
    overlayBtn:SetAllPoints(target.owner)
    overlayBtn:SetFrameStrata("TOOLTIP")
    overlayBtn:SetFrameLevel(math.max((target.owner:GetFrameLevel() or 1) + 10, 100))

    -- Reset attributes cleanly before arming
    Disarm(overlayBtn)

    if target.kind == "bag" then
        overlayBtn:SetAttribute("type", "spell")
        overlayBtn:SetAttribute("spell", target.spellID)
        overlayBtn:SetAttribute("target-bag", target.bag)
        overlayBtn:SetAttribute("target-slot", target.slot)
    elseif target.kind == "trade7" and Workshop.classesActive then
        overlayBtn:SetAttribute("type", "macro")
        overlayBtn:SetAttribute("macrotext", Workshop:BuildTradeUnlockMacro())
    else
        return
    end

    target.scroll = target.kind == "bag" and Workshop.COMPREHEND_SCROLLS[target.info.itemID] ~= nil
    if target.kind == "bag" then
        overlayBtn:SetAttribute("useOnKeyDown", false)
    else
        overlayBtn:SetAttribute("useOnKeyDown", nil)
    end
    local disenchant = target.spellID == Workshop.SPELL_DISENCHANT
    local showText = target.scroll or disenchant
    overlayBtn.scrollLabel:SetShown(showText)
    overlayBtn.scrollStrip:SetShown(showText)
    overlayBtn.badge:SetShown(not showText)
    if showText then
        overlayBtn.scrollLabel:SetText(disenchant and Workshop.L.DE_BADGE or Workshop.L.SCROLL_BADGE)
        if disenchant then overlayBtn.scrollLabel:SetTextColor(1, 0.66, 0.26)
        else overlayBtn.scrollLabel:SetTextColor(0.4, 1, 0.8) end
    else
        overlayBtn.badge:SetTexture(Workshop:GetSpellTexture(target.spellID))
    end
    overlayBtn._target = target
    overlayBtn:Show()
end

local function RefreshOverlay()
    if InCombatLockdown() then return end
    if not (Workshop.active and Workshop.db.bagEnabled) then
        Workshop:HideBagOverlay()
        return
    end

    if not hovered or not hovered.owner then
        Workshop:HideBagOverlay()
        return
    end

    if not (hovered.owner:IsVisible() and (hovered.owner:IsMouseOver() or (overlayBtn and overlayBtn:IsShown() and overlayBtn:IsMouseOver()))) then
        hovered = nil
        Workshop:HideBagOverlay()
        return
    end

    if not Workshop:IsModifierDown(hovered.spellID) then
        local prevOwner = hovered.owner
        local wasShown = overlayBtn and overlayBtn:IsShown()
        Workshop:HideBagOverlay()
        -- Restore original slot tooltip if mouse is still over the slot after releasing modifier
        if wasShown and prevOwner and prevOwner:IsMouseOver() then
            local onEnter = prevOwner:GetScript("OnEnter")
            if onEnter then pcall(onEnter, prevOwner) end
        end
        return
    end

    -- Re-validate live item before arming
    if hovered.kind == "bag" then
        local spellID, info = Workshop:InspectBagItem(hovered.bag, hovered.slot, true)
        if not SameBagTarget(hovered, spellID, info) then
            hovered = nil
            Workshop:HideBagOverlay()
            return
        end
        hovered.spellID = spellID
        hovered.info = info
        ShowOverlay(hovered)
    elseif hovered.kind == "trade7" then
        if not (Workshop.classesActive and TradeFrame and TradeFrame:IsShown()) then
            hovered = nil
            Workshop:HideBagOverlay()
            return
        end
        local slot7 = Workshop:InspectTradeTargetSlot(7)
        if not (slot7 and slot7.isLocked and not slot7.enchantment and not slot7.skillTooLow and Workshop:CanPickLock()) then
            hovered = nil
            Workshop:HideBagOverlay()
            return
        end
        hovered.spellID = Workshop.SPELL_PICK_LOCK
        ShowOverlay(hovered)
    end
end

-- Resolve (bag, slot) from TooltipData + owner frame across Baganator, Blizzard bags, EllesmereUIBags, etc.
local function ResolveBagSlot(owner, data)
    -- Skip offline/cached views (e.g. Baganator cached character view)
    if owner.isCached then return nil, nil end

    -- Method 1: itemGUID -> ItemLocation (exact for live player inventory items on 12.x)
    if data and data.guid and not Workshop.IsSecret(data.guid) and C_Item and C_Item.GetItemLocation then
        local ok, loc = pcall(C_Item.GetItemLocation, data.guid)
        if ok and loc and loc.IsBagAndSlot and loc:IsBagAndSlot() then
            local bag, slot = loc:GetBagAndSlot()
            if bag and slot and bag >= Workshop.FIRST_BAG and bag <= Workshop.LAST_BAG then
                return bag, slot
            end
        end
    end

    -- Method 2: Frame bag/slot getters verified against live container itemID
    local bag
    if owner.GetBagID then
        local ok, b = pcall(owner.GetBagID, owner)
        if ok and type(b) == "number" then bag = b end
    end
    if bag == nil then
        local parent = owner.GetParent and owner:GetParent()
        if parent and parent.GetID then
            local ok, b = pcall(parent.GetID, parent)
            if ok and type(b) == "number" then bag = b end
        end
    end

    local slot
    if owner.GetID then
        local ok, s = pcall(owner.GetID, owner)
        if ok and type(s) == "number" and s > 0 then slot = s end
    end

    if bag ~= nil and slot ~= nil and bag >= Workshop.FIRST_BAG and bag <= Workshop.LAST_BAG then
        local info = C_Container and C_Container.GetContainerItemInfo(bag, slot)
        local dataID = data and not Workshop.IsSecret(data.id) and data.id
        if info and not Workshop.IsSecret(info.itemID) and info.itemID and (not dataID or info.itemID == dataID) then
            return bag, slot
        end
    end

    return nil, nil
end

local function OnTooltipSetItem(tooltip, data)
    if tooltip ~= GameTooltip then return end
    if InCombatLockdown() then return end
    if not (Workshop.active and Workshop.db.bagEnabled) then return end

    local owner = tooltip:GetOwner()
    if not owner or owner == UIParent or owner == overlayBtn then return end
    if owner.IsForbidden and owner:IsForbidden() then return end

    -- Case A: Trade Recipient Slot 7 ("Will not be traded")
    if TradeRecipientItem7ItemButton and owner == TradeRecipientItem7ItemButton then
        if not (Workshop.classesActive and TradeFrame and TradeFrame:IsShown() and Workshop:CanPickLock()) then return end
        local slot7 = Workshop:InspectTradeTargetSlot(7)
        if not (slot7 and slot7.isLocked and not slot7.enchantment) then return end
        if slot7.skillTooLow then
            tooltip:AddLine(string.format(Workshop.L.TIP_SKILL_LOW, slot7.reqText or ""), 1, 0.42, 0.42)
            return
        end
        local spellName = Workshop:GetSpellName(Workshop.SPELL_PICK_LOCK) or ""
        tooltip:AddLine(string.format(Workshop.L.TIP_HINT_ACTION, Workshop:GetModifierLabel(), spellName))
        hovered = {
            kind = "trade7",
            owner = owner,
            spellID = Workshop.SPELL_PICK_LOCK,
        }
        if Workshop:IsModifierDown() then
            ShowOverlay(hovered)
        end
        return
    end

    -- Case B: Player Bag Item Slot
    local bag, slot = ResolveBagSlot(owner, data)
    if not bag or not slot then return end

    local spellID, info = Workshop:InspectBagItem(bag, slot, true)
    if not spellID or info.containerLocked then
        hovered = nil
        Workshop:HideBagOverlay()
        if info and info.scrollHint then tooltip:AddLine(info.scrollHint, 1, 0.76, 0.35, true) end
        return
    end

    if info and info.skillTooLow then
        tooltip:AddLine(string.format(Workshop.L.TIP_SKILL_LOW, info.reqText or ""), 1, 0.42, 0.42)
        hovered = nil
        Workshop:HideBagOverlay()
        return
    end

    local spellName = Workshop:GetSpellName(spellID) or ""
    tooltip:AddLine(string.format(Workshop.L.TIP_HINT_ACTION, Workshop:GetModifierLabel(spellID), spellName))
    Workshop:AddConflictTip(tooltip, spellID)

    hovered = {
        kind = "bag",
        owner = owner,
        bag = bag,
        slot = slot,
        spellID = spellID,
        info = info,
    }

    if Workshop:IsModifierDown(spellID) then
        ShowOverlay(hovered)
    else
        Workshop:HideBagOverlay()
    end
end

local function HookBagTooltips()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipSetItem)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(tt)
            OnTooltipSetItem(tt, nil)
        end)
    end

    if GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnHide", function()
            if not (overlayBtn and overlayBtn:IsShown()) then
                hovered = nil
            end
        end)
    end
end

local function OnBagEvent(_, event, arg1, _, arg3)
    if not Workshop.active then return end
    if event == "PLAYER_REGEN_DISABLED" then
        hovered = nil
        Workshop:HideBagOverlay()
    elseif event == "MODIFIER_STATE_CHANGED" then
        if hovered or (overlayBtn and overlayBtn:IsShown()) then RefreshOverlay() end
    elseif event == "BAG_UPDATE_DELAYED" then
        if overlayBtn and overlayBtn:IsShown() then
            RefreshOverlay()
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not Workshop.IsSecret(arg1) and arg1 == "player" and not Workshop.IsSecret(arg3)
            and ((Workshop.classesActive and (arg3 == Workshop.SPELL_PICK_LOCK or Workshop:IsComprehensionSpell(arg3)))
                or (Workshop.professionsActive and arg3 == Workshop.SPELL_DISENCHANT))
        then
            -- Item state changed (e.g. box is now unlocked); clear overlay so user doesn't re-cast
            C_Timer.After(0.1, RefreshOverlay)
        end
    end
end

function Workshop:InitBagUnlock()
    if not self.active then
        if eventFrame then eventFrame:UnregisterAllEvents() end
        return
    end
    if not eventFrame then
        HookBagTooltips()
        eventFrame = CreateFrame("Frame")
    end
    eventFrame:RegisterEvent("MODIFIER_STATE_CHANGED")
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    eventFrame:SetScript("OnEvent", OnBagEvent)
end
