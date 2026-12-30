-- Keep the native item tooltip (and its addon hooks). Only visible rows may
-- request missing item data. Buttons are reused when paging or filtering.
local G,S=AllSetCore,AllSetCore.Scenarios
local UI=G.UI
local watching,requests={},{}
local hover,displayed,listener

local function itemID(row)
    local id=row.item and row.item.id or row.id
    if type(id)=="number" and id>0 then return id end
end

local function visible(owner)
    return owner and (not owner.IsVisible or owner:IsVisible())
end

local function ownsTip(owner)
    return GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(owner))
end

local function quality(row,id)
    local item=row.item
    if item and item.quality and (item.quality>0 or not item.incomplete) then return item.quality end
    if not id then return end
    local api=C_Item
    if api and (not api.IsItemDataCachedByID or api.IsItemDataCachedByID(id)) then
        local info=item and item.link or id
        local q=api.GetItemQualityByID and api.GetItemQualityByID(info)
        if q then return q end
        if api.GetItemInfo then
            local _,_,value=api.GetItemInfo(info)
            if value then return value end
        end
    end
    local raw=ForeverDB and ForeverDB.item and ForeverDB.item[id]
    return row.world and row.world.quality or row.data and row.data.quality or raw and raw[2]
end

local function arrived(_,_,id,success)
    if not requests[id] then return end
    if not success then return end
    -- Item APIs can dispatch synchronously. Ignore a nested event until the
    -- current read and native tooltip rebuild have both finished.
    requests[id]=false
    for owner,wanted in pairs(watching) do
        if wanted==id then
            watching[owner]=nil
            local row=owner.entry
            if visible(owner) and row and itemID(row)==id then
                local q=quality(row,id)
                if q then
                    if owner.name then owner.name:SetTextColor(UI.QualityColor(q)) end
                    if owner.icon and owner.icon.SetItem then
                        local item=row.item
                        local icon=item and item.icon or C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
                        if icon then owner.icon:SetItem(id,item and item.link,icon,q)
                        else UI.SetBorderColor(owner.icon,UI.QualityColor(q)) end
                    end
                end
            end
        end
    end
    if visible(hover) and ownsTip(hover) and displayed and itemID(displayed)==id then
        S.ShowItemTip(hover,displayed)
    end
    requests[id]=nil
end

local function request(owner,id)
    if not id or not visible(owner) or not C_Item or not C_Item.RequestLoadItemDataByID then return end
    if not listener then
        listener=CreateFrame("Frame")
        listener:SetScript("OnEvent",arrived)
        listener:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    end
    local now=GetTime and GetTime() or 0
    if requests[id]==false or requests[id] and now-requests[id]<20 then return end
    requests[id]=now
    pcall(C_Item.RequestLoadItemDataByID,id)
end

function S.DisplayQuality(row,owner)
    local id=itemID(row)
    local q=quality(row,id)
    if owner then
        watching[owner]=not q and id or nil
        if not q then
            request(owner,id)
            -- Some clients deliver the item event synchronously.
            q=quality(row,id)
        end
    end
    return q
end

local function native(tip,method,value)
    if not method or not value then return false end
    local ok,result=pcall(method,tip,value)
    return ok and result~=false and (not tip.NumLines or tip:NumLines()>0)
end

function S.ShowItemTip(owner,row)
    if not row or not GameTooltip or not visible(owner) then return end
    local tip=GameTooltip
    local id=itemID(row)
    local edge=owner.GetRight and owner:GetRight()
    local left=edge and UIParent and edge>UIParent:GetWidth()-350
    if G.HideAllTooltips then G.HideAllTooltips() end
    hover,displayed=owner,row
    tip:SetOwner(owner,left and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    tip:ClearLines()
    -- A real item link retains the exact enchant, suffix and other modifiers.
    local rendered=native(tip,tip.SetHyperlink,row.item and row.item.link)
    if not rendered and id then
        rendered=native(tip,tip.SetItemByID,id)
            or not tip.SetItemByID and native(tip,tip.SetHyperlink,"item:"..id)
    end
    if not rendered and row.data and row.data.enchant then
        rendered=native(tip,tip.SetSpellByID,row.data.spell)
    end
    if not rendered then
        tip:SetText((row.name or "物品")..(id and "  #"..id or ""),UI.QualityColor(quality(row,id) or 1))
    end
    local function line(text,r,g,b)
        if text and text~="" then tip:AddLine(text,r,g,b,true) end
    end
    tip:AddLine(" ")
    if row.data and row.data.enchant and row.item then line(row.name,0.38,0.88,1) end
    line(row.tags,0.38,0.88,1)
    line(row.progressText,0.38,0.88,1)
    line(row.effect,0.75,0.94,0.86)
    local source=row.source
    if not row.preview and S.Source then source=S.Source(row) end
    line(source,0.85,0.90,0.98)
    line(row.note,1,0.78,0.42)
    local world=row.world
    if world and world.minLevel and not row.note and world.minLevel>UnitLevel("player") then
        line("需要达到 "..world.minLevel.." 级",1,0.78,0.42)
    end
    if world and world.english and row.name and row.name:find("#",1,true) and (not GetLocale or GetLocale()~="zhCN") then
        line("资料原名  ·  "..world.english,0.7,0.77,0.86)
    end
    if not rendered and world and world.spell and C_Spell and C_Spell.GetSpellDescription then
        line(C_Spell.GetSpellDescription(world.spell),0.85,0.90,0.98)
    end
    if row.item and not row.preview and not (row.data and row.data.pending) then line("点击指定替换部位",0.7,0.77,0.86) end
    tip:Show()
    if not rendered or id and C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
        request(owner,id)
    end
end

function S.HideItemTip(owner)
    if hover~=owner then return end
    hover,displayed=nil,nil
    if ownsTip(owner) then GameTooltip:Hide() end
end

function S.RefreshItemTip(owner,row)
    if hover~=owner then return end
    if not row or not visible(owner) or not ownsTip(owner) then return S.HideItemTip(owner) end
    if row~=displayed then S.ShowItemTip(owner,row) end
end
