local G,S=AllSetCore,AllSetCore.Scenarios
local UI=G.UI

local function paintIcon(b,item,swapping,active)
    local slot=b._invSlot
    local texture=item and item.icon
    local quality=item and not item.empty and S.DisplayQuality({item=item})
    if not swapping then
        texture=texture or GetInventoryItemTexture("player",slot)
        if not quality and GetInventoryItemQuality then quality=GetInventoryItemQuality("player",slot) end
    end
    if active==nil then active=texture~=nil end
    b.icon:SetTexture(texture or G.EmptyInvSlotTexture(slot))
    b.icon:SetDesaturated(not active)
    b.icon:SetAlpha(active and 1 or 0.60)
    if quality and texture then
        local r,g,blue=UI.QualityColor(quality)
        UI.SetBorderColor(b,r,g,blue,active and 1 or 0.55)
    else
        UI.SetBorderColor(b,0.36,0.48,0.64,0.72)
    end
end

local function eligible(row,ctx,level,classID)
    local data,world=row.data,row.world
    local mask=data.classMask or world and world.classMask
    if classID and mask and mask>0 and math.floor(mask/2^(classID-1))%2==0 then return false end
    if (data.minLevel or world and world.minLevel or 0)>level then return false end
    if data.metadata then
        if data.metadata.engineering and G.IsPlayerEngineer and not G.IsPlayerEngineer() then return false end
        return true
    end
    if data.enchant then return true end
    local loc,kind,sub
    if C_Item and C_Item.GetItemInfoInstant then
        local _,_,_,raw,_,k,s=C_Item.GetItemInfoInstant(row.id)
        loc,kind,sub=raw and raw:gsub("^INVTYPE_",""),k,s
    end
    local item={loc=loc,classID=kind or world and world.class,subClassID=sub or world and world.subclass,
        twoHand=loc=="2HWEAPON" or world and world.invType==17}
    return G.IsItemEligibleForSlot(item,S.slotIndex[row.slot],level,ctx.class,false,ctx.spec)
end

-- Pair a single ring or trinket with one real slot, and leave the actual
-- replacement slot chosen by the planner alone. Missing items are leads for
-- the guide only, never inputs to the equipment manager or swap plan.
local function assignLead(leads,changes,inv,tags,row,level,classID,rewards)
    local slot=row.slot
    if row.unavailable or not S.slotIndex[slot] then return end
    local group=row.data.metadata and row.data.metadata.rewardGroup
    if group and rewards[group] then return end
    if slot==12 or slot==14 then slot=slot-1 end
    local last=(slot==11 or slot==13) and slot+1 or slot
    local score=S.EffectScore(row.data,inv.ctx,tags)
    local pick,best=nil,0
    for s=slot,last do
        if row.data.uniqueGroup and leads[s] and leads[s].data.uniqueGroup==row.data.uniqueGroup then return end
        local gain=score-S.WornEffect(inv.worn[s],inv.ctx,tags)
        if gain>best and not changes[s] and not leads[s] then pick,best=s,gain end
    end
    if pick and eligible(row,inv.ctx,level,classID) then
        leads[pick]=row
        if group then rewards[group]=true end
    end
end

local function suggestions(inv,plan,rows,focus)
    local tags=S.MatchTags(inv.ctx,focus)
    if not focus and tags.mount then
        tags={}
        for tag,v in pairs(inv.ctx.tags) do if tag~="mount" then tags[tag]=v end end
    end
    local level=UnitLevel("player")
    local _,_,classID=UnitClass("player")
    local listed,leads,rewards={},{},{}
    if S.Resistances and S.Resistances[focus] and S.ResistanceItems then
        for id in pairs(inv.owned or {}) do
            local meta=S.ResistanceItems[id]
            if meta and meta.rewardGroup then rewards[meta.rewardGroup]=true end
        end
    end
    for _,r in ipairs(rows or {}) do
        if r.item then
            if r.item.guid then listed[r.item.guid]=true end
        elseif r.data and S.Matches(r.data,tags) then
            assignLead(leads,plan.changes,inv,tags,r,level,classID,rewards)
        end
    end
    local changes={}
    for s,item in pairs(plan.changes) do
        if not rows or listed[item.guid] then changes[s]=item end
    end
    return changes,leads
end

-- The closed view reads only the player's visible equipment. No candidate,
-- saved outfit or bag scan is needed to draw the current character.
function S.PaintCurrentEquipment(f)
    UI.LayoutPaperDollSlots(f.host,f.slots)
    UI.RefreshPlayerModel(f.model)
    for _,b in ipairs(f.slots) do
        b.scenePreview,b.sceneGuideRow=nil,nil
        paintIcon(b,nil,false)
        b.selGlow:Hide()
        b.chkBadge:Hide()
        b.stBadge:Hide()
    end
end

function S.PaintScenarioSlots(f,inv,plan,section,selected,focus)
    UI.LayoutPaperDollSlots(f.host,f.slots)
    UI.RefreshPlayerModel(f.model)
    f.overview.label:SetText(selected and "← 全部部位" or inv.ctx.spec.name)
    local guide=section=="mount" or section=="special" or section=="resistance"
    local talent=section=="talent"
    local changes,leads=plan.changes,{}
    if guide then changes,leads=suggestions(inv,plan,f.guideRows,focus) end
    local upgrades,review,missing=0,0,0
    for _,b in ipairs(f.slots) do
        local slot=b._invSlot
        local swap,lead=changes[slot],leads[slot]
        b.scenePreview,b.sceneGuideRow=swap,lead
        if talent and not plan.editing then
            b.scenePreview=nil
            paintIcon(b,inv.worn[slot],false)
        elseif guide then
            paintIcon(b,inv.worn[slot],false,swap~=nil or lead~=nil)
        else
            paintIcon(b,swap or inv.worn[slot],swap)
        end
        b.selGlow:SetShown(slot==selected)
        b.chkBadge:Hide()
        local badge=b.stBadge
        if lead then
            missing=missing+1
            upgrades=upgrades+1
            badge.txt:SetText("升")
            badge.txt:SetTextColor(1,0.92,0.68,1)
            badge.bg:SetColorTexture(0.60,0.38,0.06,0.96)
        elseif guide and swap and not plan.blocked[1] and not plan.warnings[1] then
            upgrades=upgrades+1
            badge.txt:SetText("★")
            badge.txt:SetTextColor(1,0.82,0.35,1)
            badge.bg:SetColorTexture(0.09,0.07,0.04,0.78)
        elseif swap then
            review=review+1
            badge.txt:SetText(talent and "改" or "换")
            badge.txt:SetTextColor(1,1,1,1)
            badge.bg:SetColorTexture(0.06,0.34,0.38,0.95)
        end
        badge:SetShown(swap~=nil or lead~=nil)
    end
    if section=="resistance" then
        f.badge:SetText(("可换%d · 缺%d"):format(upgrades-missing,missing))
        f.legend:SetText("★ 可换   升 待获取   换 需核对")
    elseif guide then
        f.badge:SetText(review>0 and ("需核对 %d 件"):format(review)
            or upgrades>0 and ("推荐 %d 部位"):format(upgrades) or "无升级")
        f.legend:SetText((review>0 and "换 需核对" or "★ 可替换").."   升 待获取   灰色 无提升")
    elseif talent then
        f.badge:SetText(plan.count>0 and ("差异 %d 件"):format(plan.count) or "当前穿戴")
        f.legend:SetText(plan.editing and "方案预览   改 与身上不同   箭头换选" or "当前穿戴   改 与方案不同   箭头换装")
    else
        f.badge:SetText(("替换 %d 件"):format(plan.count))
        f.legend:SetText("换 · 预计替换   点击部位筛选   箭头换装")
    end
end
