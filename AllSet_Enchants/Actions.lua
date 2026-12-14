local G = AllSetCore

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
