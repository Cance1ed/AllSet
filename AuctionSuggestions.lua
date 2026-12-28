local _, G = ...
local UI = G.UI
local manualOnly = {[12217]=true, [3824]=true, [3829]=true}

local function addEnchants(suggest)
    local byID, order = {}, {}
    local function add(id, count, slot)
        local r = byID[id]
        if not r then
            r = {id=id, qty=0, slots={}}
            byID[id], order[#order+1] = r, r
        end
        r.qty = r.qty + count
        r.slots[#r.slots+1] = slot
    end
    for _, slot in ipairs(G.prepEnchantSlots or {}) do
        if slot.status == "missing" and slot.selected and not slot.cartCandidate then
            local ench = slot.selected.ench
            local qty = G.GetEnchantNeedQty(slot, ench)
            if ench.kind == "item" and ench.itemID and not ench.bop then
                add(ench.itemID, qty, slot.slotName)
            else
                for _, rg in ipairs(ench.reagents or {}) do
                    if not rg.bop then add(rg.id, qty * (rg.count or 1), slot.slotName) end
                end
            end
        end
    end
    for _, r in ipairs(order) do suggest(r.id, r.qty, "附魔", table.concat(r.slots, "、")) end
end

local function addSupplies(suggest, level, class, spec)
    local pack = G.prepActivePack
    if level >= 60 and pack and (pack.isCustom or spec.class == class) then
        for _, e in ipairs(pack.entries) do
            if not e.def.bop and G.RaidClassAllowed(e.def, class) and (not e.def.eng or G.IsPlayerEngineer()) then
                local conflicts, usable = G.GetConflictingCheckedRaidItems(e.id, spec)
                if usable and #conflicts == 0 then
                    suggest(e.id, G.RaidPlanQty(e, pack.key), "补给", pack.meta and pack.meta.name or "当前套餐")
                end
            end
        end
    elseif G.SuggestLevelingSupplies then
        for _, e in ipairs(G.SuggestLevelingSupplies(level)) do
            local slot = 20 + e.catIndex
            if not AllSetDB.cart["supply:"..slot] then
                suggest(e.item.id, G.GetPlanSlotQty(slot, e.item), level<60 and "练级" or "补给", e.fitLabel)
            end
        end
    end
end

-- Explicit shopping targets keep their quantities and exact gear variants.
-- Even a satisfied cart row takes precedence over a larger default target.
function G.BuildAuctionSuggestions(plan)
    local rows, reserved = {}, {}
    for _, entry in ipairs(plan.rows) do
        if entry.id then reserved[entry.id] = true end
        if not entry.bop and not entry.vendor and entry.needQty > 0 then
            local quote = G.shoppingQuotes[entry.id] or G.GetGearShoppingQuote(entry.id, entry.name)
            rows[#rows+1] = {
                id=entry.id, item=entry, needQty=entry.needQty, source="清单",
                reason=entry.sources[1] and entry.sources[1].label,
                soldOut=quote and quote.qty==0,
                price=entry.unitPrice, owned=entry.effOwned,
            }
        end
    end
    local level = UnitLevel("player") or 1
    local _, class = UnitClass("player")
    local spec = G.GetActivePrepSpec()
    local function suggest(id, target, source, reason)
        if reserved[id] or manualOnly[id] then return end
        reserved[id] = true
        local quote = G.shoppingQuotes[id]
        if quote and quote.qty == 0 then return end
        local bag, bank = G.GetPrepOwnedCount(id)
        local owned = bag + (AllSetDB.prepIncludeBank and bank or 0)
        if owned >= target then return end
        local item = G.GetPrepItemMeta(id)
        if (item.reqLevel or 0) > level then return end
        rows[#rows+1] = {
            id=id, item=item, needQty=target-owned, source=source, reason=reason,
            price=G.GetSupplyMarketPrice(id), owned=owned,
        }
    end
    local following=G.Town and G.Town.Enabled()
    if not following and G.IsModuleEnabled("supply") then addSupplies(suggest, level, class, spec) end
    if G.IsModuleEnabled("enchant") and spec.class == class then addEnchants(suggest) end
    return rows
end

local A = {}
G.AuctionSuggestions = A
local panel, host, launcher, main
local WIDTH, PAGE, PITCH = 276, 5, 44
local GAP, FOOTER = 4, 42
local COIN_ICON = "Interface\\Icons\\INV_Misc_Coin_02"
local function text(parent, size, muted)
    local f = muted and UI.MakeLabel(parent,size,.70,.78,.88) or UI.MakeLabel(parent,size)
    f:SetWordWrap(false)
    f:SetJustifyH("LEFT")
    return f
end

local function canSearch()
    return not G.GetAuctionFeatureBlock() and Auctionator.API and Auctionator.API.v1
        and Auctionator.API.v1.MultiSearchAdvanced
end

local function tooltip(row)
    local d = row.data
    if not d then return end
    local t = GameTooltip
    t:SetOwner(row,"ANCHOR_RIGHT")
    if d.item.link then t:SetHyperlink(d.item.link)
    elseif d.id then t:SetItemByID(d.id)
    else t:SetText(d.item.name) end
    t:AddLine(" ")
    t:AddLine("猜你想买 · "..d.source,1,.83,.37)
    if d.reason then t:AddLine(d.reason,.84,.92,1,true) end
    t:AddLine(("已计入库存 %d  ·  建议购买 %d"):format(d.owned or 0,d.needQty),.66,.88,.96)
    if d.price and d.price > 0 then
        t:AddLine("参考总价  "..UI.Money(d.price*d.needQty,true),.92,.93,.95)
    end
    t:AddLine(canSearch() and "点击按数量搜索，购买前请核对实时价格。" or "点击选中商品名，按 Ctrl+C 复制。",.54,1,.76,true)
    t:Show()
end

local function search(row)
    local d = row.data
    if not d or not host or not host:IsShown() then return end
    local item = d.item
    local gear = item.kind=="gear" or item.kind=="wardrobe"
    local qty = (not gear or d.needQty > 1) and d.needQty or nil
    if canSearch() and G.SearchSingleItem(item,qty) then return end
    local edit = panel.copy
    edit:SetText(item.name)
    edit:Show()
    edit:SetFocus()
    edit:HighlightText()
end

local function draw()
    local total = #panel.items
    local pages = math.max(1,math.ceil(total/PAGE))
    panel.page = math.min(pages,math.max(1,panel.page))
    local start = (panel.page-1)*PAGE
    panel.prev:SetEnabled(panel.page>1)
    panel.next:SetEnabled(panel.page<pages)
    panel.pageText:SetText(panel.page.." / "..pages)
    panel.empty:SetShown(total==0)
    panel.hint:SetText(total==0 and "已检查清单和库存" or (canSearch() and "点击搜索 · 参考单价" or "点击选中商品名"))
    panel:SetHeight(panel.toggle:GetHeight() + GAP + FOOTER + PITCH*math.max(1,math.min(total,PAGE)))
    for i,row in ipairs(panel.rows) do
        local d = panel.items[start+i]
        row.data = d
        row:SetShown(d~=nil)
        if d then
            local item = d.item
            row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.edge:SetColorTexture(UI.QualityColor(item.quality or 1))
            row.name:SetText(UI.ColoredItemName(item))
            row.count:SetText("×"..d.needQty)
            row.reason:SetText(d.source..(d.reason and (" · "..d.reason) or ""))
            row.price:SetText(d.soldOut and "暂无在售" or d.price and d.price>0 and UI.Money(d.price) or "待询价")
        end
    end
end

local function createRow(body,index)
    local row = CreateFrame("Button",nil,body)
    row:SetPoint("TOPLEFT",7,-6-(index-1)*PITCH)
    row:SetPoint("TOPRIGHT",-7,-6-(index-1)*PITCH)
    row:SetHeight(PITCH-2)
    local bg = row:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints()
    local hover = row:CreateTexture(nil,"HIGHLIGHT")
    hover:SetAllPoints()
    UI.RegisterSurface(row,"listRow",{bgTex=bg,hoverTex=hover,alternate=index%2==1})
    row.edge = row:CreateTexture(nil,"BORDER")
    row.edge:SetSize(34,34)
    row.edge:SetPoint("LEFT",4,0)
    row.icon = row:CreateTexture(nil,"ARTWORK")
    row.icon:SetSize(32,32)
    row.icon:SetPoint("CENTER",row.edge)
    row.icon:SetTexCoord(.08,.92,.08,.92)
    row.name = text(row,13)
    row.name:SetPoint("TOPLEFT",45,-5)
    row.name:SetPoint("TOPRIGHT",-43,-5)
    row.count = text(row,12)
    row.count:SetPoint("TOPRIGHT",-5,-5)
    row.reason = text(row,11,true)
    row.reason:SetPoint("BOTTOMLEFT",45,6)
    row.reason:SetPoint("BOTTOMRIGHT",-84,6)
    row.price = text(row,11,true)
    row.price:SetPoint("BOTTOMRIGHT",-5,6)
    row:SetScript("OnEnter",tooltip)
    row:SetScript("OnLeave",function() GameTooltip:Hide() end)
    row:SetScript("OnClick",search)
    return row
end

local function create()
    -- A replacement market can set the native AH's alpha to zero.
    -- Follow the AH's position and lifetime without inheriting its alpha.
    panel = CreateFrame("Frame","AllSetAuctionSuggestions",UIParent)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    -- Use the same icon cell, text, border and button states as 备战.
    -- Keep the list's card separate so it disappears entirely on collapse.
    local toggle = UI.MakeScanButton(panel,launcher:GetWidth(),launcher:GetHeight(),"猜你想买",COIN_ICON)
    panel.toggle,panel.title = toggle,toggle.label
    toggle:SetPoint("TOPLEFT")
    panel.foldLabel = text(toggle._content,12)
    panel.foldLabel:SetPoint("RIGHT",-10,0)
    panel.foldLabel:SetText("收起")
    toggle._tipAnchor="ANCHOR_RIGHT"
    toggle._tooltipFn=function(tt)
        tt:SetText("猜你想买",1,1,1)
        tt:AddLine(panel.body:IsShown() and "点击收起推荐列表" or "点击查看清单缺口、补给和附魔材料",.80,.86,.94,true)
        tt:AddLine("可在「设置 → 通用设置」中关闭",.56,.64,.74,true)
    end
    toggle:SetScript("OnClick",function()
        GameTooltip:Hide()
        AllSetDB.auctionSuggestionsCollapsed = panel.body:IsShown()
        panel.explicit = not AllSetDB.auctionSuggestionsCollapsed
        if not AllSetDB.auctionSuggestionsCollapsed then G.FlushPendingPrep() end
        A.Update(host,launcher,main,true)
    end)
    local body = UI.MakeGlassCard(panel,.98)
    panel.body = body
    body:SetPoint("TOPLEFT",toggle,"BOTTOMLEFT",0,-GAP)
    body:SetPoint("BOTTOMRIGHT")
    panel.rows = {}
    for i=1,PAGE do panel.rows[i]=createRow(body,i) end
    panel.empty = text(body,12,true)
    panel.empty:SetPoint("TOPLEFT",12,-14)
    panel.empty:SetText("暂时没有需要补买的物品")
    local function turn(by)
        panel.copy:ClearFocus()
        panel.page=panel.page+by
        draw()
    end
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel",function(_,delta) turn(delta<0 and 1 or -1) end)
    panel.prev = UI.MakeButton(body,24,22,"<","subtle")
    panel.prev:SetPoint("BOTTOMRIGHT",-79,8)
    panel.prev:SetScript("OnClick",function() turn(-1) end)
    panel.next = UI.MakeButton(body,24,22,">","subtle")
    panel.next:SetPoint("BOTTOMRIGHT",-8,8)
    panel.next:SetScript("OnClick",function() turn(1) end)
    panel.pageText = text(body,11)
    panel.pageText:SetPoint("CENTER",panel.prev,"RIGHT",23,0)
    panel.hint = text(body,11,true)
    panel.hint:SetPoint("BOTTOMLEFT",11,13)
    panel.copy = UI.MakeGlassInput(body)
    panel.copy:SetPoint("BOTTOMLEFT",7,6)
    panel.copy:SetPoint("BOTTOMRIGHT",-7,6)
    panel.copy:SetFrameLevel(body:GetFrameLevel()+10)
    panel.copy:HookScript("OnEditFocusLost",function(self) self:Hide() end)
    panel.copy:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    panel.copy:Hide()
    panel.page=1
end

local function bounds(f)
    if not f or (f.IsForbidden and f:IsForbidden()) or not f:IsVisible() then return end
    local x,y,w,h=f:GetRect()
    if issecretvalue and (issecretvalue(x) or issecretvalue(y) or issecretvalue(w) or issecretvalue(h)) then return end
    if not x or not y or not w or not h then return end
    local s=f:GetEffectiveScale()/UIParent:GetEffectiveScale()
    return {l=x*s,r=(x+w)*s,t=(y+h)*s,b=y*s}
end

-- Look only at side panels attached to the AH. A distant HUD or tooltip
-- must never push this list across the screen.
local function neighbour(f,child)
    if f==host or f==panel or f==launcher or f==main or f==GameTooltip or
        (f.IsForbidden and f:IsForbidden()) or not f:IsVisible() then return end
    if not child then
        local attached=false
        for i=1,f:GetNumPoints() do
            local _,relative=f:GetPoint(i)
            if relative==host then attached=true; break end
        end
        if not attached then return end
    end
    local box=bounds(f)
    if box and box.r-box.l>=100 and box.t-box.b>=70 then return box end
end

local roots
local function edges(ah,top,height)
    local right,left=ah.r,ah.l
    local function collect(child,frames)
        for _,f in ipairs(frames) do
            local ok,b=pcall(neighbour,f,child)
            if ok and b and b.t>top-height and b.b<top then
                if b.l<=ah.r+24 and b.r>right and (b.l>=ah.r-24 or math.abs(b.l-ah.l)<12) then
                    right=b.r
                elseif b.r>=ah.l-24 and b.r<=ah.l+24 and b.l<left then
                    left=b.l
                end
            end
        end
    end
    if not roots or #roots~=UIParent:GetNumChildren() then roots={UIParent:GetChildren()} end
    collect(true,{host:GetChildren()})
    collect(false,roots)
    return right,left
end

local function presentation(collapsed)
    panel.body:SetShown(not collapsed)
    panel.foldLabel:SetShown(not collapsed)
    panel.title:SetJustifyH(collapsed and "CENTER" or "LEFT")
    panel.toggle:SetWidth(collapsed and launcher:GetWidth() or WIDTH)
    panel.toggle:SetKind(collapsed and launcher._kind or "gold")
    if collapsed then
        panel.items=nil
        panel.copy:ClearFocus()
        panel.copy:Hide()
        panel:SetSize(launcher:GetWidth(),launcher:GetHeight())
    else
        panel:SetWidth(WIDTH)
        if not panel.items then panel.items=G.BuildAuctionSuggestions(G.GetUnifiedPlan(true)) end
        draw()
    end
end

function A.Place()
    if not host or not host:IsShown() then return end
    -- Bounds are in UIParent units. Match the launcher's effective scale
    -- independently so a transparent replacement AH cannot hide our button.
    local scale=launcher:GetEffectiveScale()/UIParent:GetEffectiveScale()
    if panel:GetScale()~=scale then panel:SetScale(scale) end
    panel:ClearAllPoints()
    local ah=bounds(host)
    if not ah then panel:SetPoint("TOPLEFT",launcher,"BOTTOMLEFT",0,-GAP); return end
    local launch=bounds(launcher)
    local top=(launch and launch.b or ah.t-(launcher:GetHeight()+GAP)*scale)-GAP*scale
    local fullWidth=WIDTH*scale
    local fullHeight=(launcher:GetHeight()+GAP+FOOTER+PITCH*PAGE)*scale
    local right,left=edges(ah,top,fullHeight)
    local screen=UIParent:GetWidth()
    local window=bounds(main)
    local function free(x,w,h)
        return x>=4 and x+w<=screen-4 and (not window or x+w<=window.l-3 or x>=window.r+3
            or window.b>=top or window.t<=top-h)
    end
    local x=launch and right==ah.r and launch.l or right+GAP
    if not AllSetDB.auctionSuggestionsCollapsed then
        if free(x,fullWidth,fullHeight) then
            if not panel.body:IsShown() then presentation(false) end
        elseif free(left-GAP-fullWidth,fullWidth,fullHeight) then
            x=left-GAP-fullWidth
            if not panel.body:IsShown() then presentation(false) end
        elseif not panel.explicit then
            -- Temporary lack of room never changes the character's preference.
            presentation(true)
        end
    end
    local width,height=panel:GetWidth()*scale,panel:GetHeight()*scale
    if not free(x,width,height) and free(left-GAP-width,width,height) then x=left-GAP-width end
    x=math.min(x,screen-width-4)
    if launch and x==launch.l then
        panel:SetPoint("TOPLEFT",launcher,"BOTTOMLEFT",0,-GAP)
    else
        panel:SetPoint("TOPLEFT",host,"TOPRIGHT",(x-ah.r)/scale,(top-ah.t)/scale)
    end
end

function A.IsOpen()
    return host and host:IsShown() and panel.body:IsShown()
end

function A.Refresh()
    if not A.IsOpen() then return end
    panel.items=G.BuildAuctionSuggestions(G.GetUnifiedPlan(true))
    draw()
end

function A.Hide()
    host,roots=nil,nil
    if panel then
        panel.copy:ClearFocus()
        panel:Hide()
        panel.copy:Hide()
        panel.explicit,panel.items=nil,nil
        panel.page=1
    end
end

function A.Update(ah,button,window,force)
    if not ah or not AllSetDB or AllSetDB.auctionSuggestionsEnabled==false then A.Hide();return end
    local mainShown=window and window:IsShown() or false
    if host==ah and panel and mainShown==panel.mainShown and not force then
        A.Refresh()
        return
    end
    host,launcher,main=ah,button,window
    if not panel then create() end
    if mainShown~=panel.mainShown then
        panel.mainShown,panel.explicit=mainShown,nil
    end
    panel:SetFrameStrata(host:GetFrameStrata())
    panel:SetFrameLevel(host:GetFrameLevel()+12)
    panel.items=nil
    presentation(AllSetDB.auctionSuggestionsCollapsed)
    A.Place()
    panel:Show()
end
