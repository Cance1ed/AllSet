local G = AllSetCore

-- Capture the actual worn copy. Identical weapons can have the same item link.
function G.SelfEnchantTarget(slot)
    if not slot or not slot.equipped or not ItemLocation or not C_Item.GetItemGUID then return end
    local link = GetInventoryItemLink("player", slot.invSlot)
    if G.Workshop.IsSecret(link) or not link or link ~= slot.equipped.link then return end
    local loc = ItemLocation:CreateFromEquipmentSlot(slot.invSlot)
    if C_Item.DoesItemExist and not C_Item.DoesItemExist(loc) then return end
    local guid = C_Item.GetItemGUID(loc)
    if not G.Workshop.IsSecret(guid) and guid then return guid, loc end
end

function G.ApplySelfEnchant(slot, spell, guid)
    local workshop, ts = G.Workshop, C_TradeSkillUI
    if InCombatLockdown() or not workshop:HasEnchanting() or not G.IsModuleEnabled("enchant") then return end
    if (SpellIsTargeting and SpellIsTargeting()) or (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) then
        return G.Toast("请先结束当前施法或取消目标选择。", "warn")
    end
    if not ts or not ts.CraftEnchant then return G.Toast("当前客户端不支持直接附魔。", "warn") end
    local learned = workshop:PrepareEnchant(spell)
    if not learned then
        return G.Toast(learned == false and "角色尚未学会此配方。"
            or "请等自己的附魔配方加载完毕，再点「附魔」。", "warn")
    end
    -- Opening the profession can change both the active schematic and the target.
    local recipe = workshop:AuditEnchantReader()(spell)
    local current, loc = G.SelfEnchantTarget(slot)
    if not guid or current ~= guid or InCombatLockdown() or not recipe or not recipe.ready
        or (C_Item.IsLocked and C_Item.IsLocked(loc)) then
        G.RefreshEnchantAudit()
        return G.Toast("装备、配方或材料状态已变动，请重新检查。", "warn")
    end
    if ts.IsEnchantTargetValid then
        local checked, valid = pcall(ts.IsEnchantTargetValid, spell, guid)
        if not checked or not valid then return G.Toast("该配方不能用于当前装备。", "warn") end
    end
    -- Keep Blizzard's native overwrite confirmation. Never use the targeting cursor.
    local ok, result = pcall(ts.CraftEnchant, spell, 1, nil, loc)
    if not ok or result == false then return G.Toast("附魔未开始，请在专业界面核对配方。", "warn") end
end

function G.ShowSelfEnchantTip(tip, slot, ench, recipe, mode)
    tip:SetText(G.GetEnchantDisplayName(ench), 1, 0.86, 0.36)
    if ench.stats and ench.stats ~= "" then tip:AddLine(ench.stats, 0.34, 0.90, 0.58) end
    tip:AddLine(slot.slotName .. " · " .. slot.equipped.link, 0.85, 0.90, 0.96)
    local same = ench.effect == slot.equipped.enchantID
    if same then
        tip:AddLine(mode == "overview" and "已有该效果，点击选择其他附魔。" or "当前装备已有该效果。", 0.34, 0.90, 0.58)
    elseif InCombatLockdown() then
        tip:AddLine("战斗中无法附魔。", 1, 0.7, 0.35)
    elseif recipe and recipe.ready then
        tip:AddLine(slot.equipped.enchantID > 0 and "点击更换现有附魔，按游戏提示确认。" or "点击为这件装备附魔。", 1, 0.8, 0.36)
    end
    if not recipe then
        if not InCombatLockdown() then tip:AddLine("请在插件列表启用 All Set 专业助手以读取配方。", 1, 0.7, 0.35, true) end
        for _, mat in ipairs(ench.reagents or {}) do
            tip:AddDoubleLine(G.GetPrepItemMeta(mat.id).name, "需要 " .. mat.count)
        end
        return
    end
    local status = recipe.learned and "|cff57e094已学会|r"
        or (recipe.learned == false and "|cffffb857未学会|r" or "配方待核对")
    tip:AddDoubleLine("附魔 " .. recipe.skill, status)
    if recipe.learned == nil and not same and not InCombatLockdown() then
        tip:AddLine(recipe.supplied and "点击核对自己的配方，确认已学会后附魔。" or "打开自己的附魔专业可核对配方。", 1, 0.8, 0.36, true)
    end
    if recipe.tool then
        local tool = type(recipe.tool) == "string" and recipe.tool or recipe.rodName
        tip:AddLine("缺少" .. (tool or "附魔工具"), 1, 0.44, 0.4)
    elseif recipe.rodName then
        tip:AddLine("工具 · " .. recipe.rodName .. "或更高级的附魔棒", 0.85, 0.9, 0.96)
    end
    tip:AddDoubleLine("每次附魔", "背包 / 所需")
    for _, mat in ipairs(recipe.materials) do
        local text = ("%d / %d"):format(mat.have, mat.qty)
        if mat.need > 0 then
            text = ("|cffff7066%s  还缺 %d|r"):format(text, mat.need)
        else
            text = "|cff57e094" .. text .. "|r"
        end
        tip:AddDoubleLine(G.GetPrepItemMeta(mat.id).name, text, 0.9, 0.93, 0.98, 1, 1, 1)
    end
end

function G.SetEnchantPick(slotKey, spellID, autoCheck)
    local db = G.EnsurePrepDB()
    db.prepEnchantPicks[slotKey] = spellID
    if autoCheck then
        db.prepEnchantChecked[slotKey] = spellID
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
                    db.prepEnchantChecked[row.key] = row.selected.spell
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

function G.SearchSingleEnchant(ench, qty, slotRow)
    if not ench then return end
    qty = slotRow and G.GetEnchantNeedQty(slotRow, ench, qty) or qty or 1
    if qty <= 0 then
        G.Toast("当前装备的附魔已满足目标，无需采购", "ok")
        return
    end
    local map = {}
    if ench.kind == "item" and ench.itemID then
        local m = G.GetPrepItemMeta(ench.itemID)
        local need = qty - G.GetPrepEffectiveOwned(ench.itemID)
        if need > 0 then
            map[m.name] = { id = ench.itemID, baseName = m.baseName or m.name, quantity = need, exact = true }
        end
    elseif type(ench.reagents) == "table" then
        for _, rg in ipairs(ench.reagents) do
            if not rg.bop then
                local m = G.GetPrepItemMeta(rg.id)
                local eff = G.GetPrepEffectiveOwned(rg.id)
                local need = math.max(0, qty * (rg.count or 1) - eff)
                if need > 0 then
                    map[m.name] = { id = rg.id, baseName = m.baseName or m.name, quantity = need, exact = true }
                end
            end
        end
    end
    if not next(map) then
        G.Toast("该附魔所需材料在背包/银行中已齐（或均为拾绑）", "ok")
        return
    end
    G.RunAuctionatorSearch(map)
end

function G.ShowEnchantTooltip(owner, ench, slotRow)
    G.HideAllTooltips()
    if not ench then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if ench.kind == "item" and ench.itemID then
        GameTooltip:SetItemByID(ench.itemID)
    else
        GameTooltip:SetText(G.GetEnchantDisplayName(ench), 1, 0.86, 0.36)
        if ench.stats and ench.stats ~= "" then
            GameTooltip:AddLine(ench.stats, 0.34, 0.90, 0.58, true)
        end
    end

    if slotRow and slotRow.equipped then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("当前装备：" .. (slotRow.equipped.link or slotRow.equipped.name or ""), 0.86, 0.90, 0.96)
        if slotRow.status == "missing" then
            GameTooltip:AddLine("附魔体检：|cffff7066未附魔|r", 1, 1, 1)
        elseif slotRow.status == "ok" then
            GameTooltip:AddLine("附魔体检：|cff57e094已达标|r (" .. (slotRow.curEnchName or "") .. ")", 1, 1, 1)
        elseif slotRow.status == "alt" then
            GameTooltip:AddLine("附魔体检：|cffffb857可升级|r (当前：" .. (slotRow.curEnchName or "") .. ")", 1, 1, 1)
        end
    end

    local qty = slotRow and G.GetEnchantNeedQty(slotRow, ench) or 1
    if qty == 0 then
        GameTooltip:AddLine("已满足 · 无需采购", 0.34, 0.90, 0.58)
    elseif type(ench.reagents) == "table" and #ench.reagents > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("所需原材料明细：", 0.50, 0.78, 1.0)
        for _, rg in ipairs(ench.reagents) do
            local m = G.GetPrepItemMeta(rg.id)
            local eff = G.GetPrepEffectiveOwned(rg.id)
            local p = (not rg.bop and G.GetSupplyMarketPrice and G.GetSupplyMarketPrice(rg.id)) or 0
            local count = qty * (rg.count or 1)
            local leftStr = ("  %s ×%d%s"):format(m.name, count, rg.bop and " |cffffb857[拾绑]|r" or "")
            local rightStr = rg.bop
                and ("有 %d"):format(eff)
                or (p > 0 and ("%s (有%d)"):format(G.UI.Money(p * count), eff) or ("有 %d"):format(eff))
            GameTooltip:AddDoubleLine(leftStr, rightStr, 0.90, 0.93, 0.98, 0.82, 0.86, 0.92)
        end
    elseif ench.hint and ench.hint ~= "" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(ench.hint, 1.0, 0.76, 0.42, true)
    end
    GameTooltip:Show()
end
