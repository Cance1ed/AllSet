local _,B=...
local Q={}
B.QuickBar=Q
local order={"elixir","flask","food","scroll","main","off","misc"}
local labels={elixir="药剂",flask="合剂",food="食物",scroll="卷轴",main="主手",off="副手",misc="其他"}

local function category(r)
    if r.slot==16 then return "main" end
    if r.slot==17 then return "off" end
    if r.key=="food" or r.key=="flask" then return r.key end
    if r.group.scrollStat or r.key:match("^scroll%d+$") then return "scroll" end
    local def=B.ItemDef(r.item)
    if (def and def.cat=="elixir") or B.itemFamily[r.item]=="power" then return "elixir" end
    return "misc"
end

-- Group only the filtered out-of-combat view. The planner's rows retain
-- their original keys, order and targets for combat and the settings page.
function Q.Group(visible,cfg)
    local groups,rows,insertAt={},{},nil
    local always=B.Options().always
    for _,r in ipairs(visible) do
        if not B.IsConsumable(r) or (always and r.state=="active") then
            rows[#rows+1]=r
        elseif r.enabled~=false and not r.group.quick and r.item
            and (r.state=="missing" or r.state=="soon" or r.conflict) then
            insertAt=insertAt or #rows+1
            local key=category(r)
            local h=groups[key]
            if not h then
                h={categoryKey=key,label=labels[key],infoOnly=true,sources={}}
                groups[key]=h
            end
            h.sources[#h.sources+1]=r
            if not h.primary or (h.count==0 and r.count>0) then
                h.primary,h.item,h.count,h.group,h.key,h.slot=r,r.item,r.count,r.group,r.key,r.slot
                h.state,h.remaining,h.conflict=r.state,r.remaining,r.conflict
            end
        end
    end
    local function append(keys)
        for _,key in ipairs(keys) do
            if groups[key] then
                table.insert(rows,insertAt,groups[key])
                groups[key],insertAt=nil,insertAt+1
            end
        end
    end
    if type(cfg.categoryOrder)=="table" then append(cfg.categoryOrder) end
    append(order)
    return rows
end

-- The plan has already checked level, class and weapon compatibility.
-- Never add an untracked family by scanning the catalog or the bag.
local function choices(header)
    local rows,seen={},{}
    local function add(r,id,preferred)
        if seen[id] or r.conflict or r.infoOnly or (not preferred and B.manualOnly[id]) then return end
        seen[id]=true
        local n=B.Count(id)
        if n<=0 then return end
        rows[#rows+1]={quickSource=r,recommended=preferred,key=r.key,label=r.label,group=r.group,
            item=id,count=n,slot=r.slot,state=r.state,remaining=r.remaining,requested=r.requested}
    end
    for _,r in ipairs(header.sources) do add(r,r.item,true) end
    for _,r in ipairs(header.sources) do
        for _,id in ipairs(r.items or {}) do add(r,id,false) end
    end
    return rows
end

local bar,popup,owner,locked
local directions={
    UP={"BOTTOM","TOP",0,1},DOWN={"TOP","BOTTOM",0,-1},
    LEFT={"RIGHT","LEFT",-1,0},RIGHT={"LEFT","RIGHT",1,0},
}

-- Start at the near edge and wrap away from the category button.
function Q.Offset(h,i,step)
    local line=math.floor((i-1)/h.wrap)
    local along=((i-1)%h.wrap-(h.wrap-1)/2)*step
    local out=(line-(h.lines-1)/2)*step
    if h.dx==0 then return along,h.dy*out end
    return h.dx*out,-along
end

function Q.Close()
    if not owner or InCombatLockdown() then return end
    owner=nil
    popup:Hide()
    B.LayoutPopup(popup,{})
end

function Q.Leave()
    if not owner or locked or InCombatLockdown() or B.DB().popOnClick then return end
    if not C_Timer or not C_Timer.After then return Q.Close() end
    local previous=owner
    C_Timer.After(.22,function()
        if owner==previous and not locked and not InCombatLockdown()
            and not owner:IsMouseOver() and not popup:IsMouseOver() then Q.Close() end
    end)
end

local function open(cell,refresh)
    if locked or InCombatLockdown() then return end
    local h,cfg=cell.row,B.DB()
    if not h or not h.categoryKey or h.conflict then return Q.Close() end
    local items=choices(h)
    if #items==0 then return Q.Close() end
    if not popup then
        -- A real child of the main state-driven bar, so the secure driver
        -- hides all these buttons immediately on death or entering combat.
        popup=CreateFrame("Frame","AllSetBuffPopup",bar)
        popup.cells,popup.popup={},true
        popup:SetFrameStrata("HIGH")
        popup:SetClampedToScreen(true)
        popup:EnableMouse(true)
        popup:SetScript("OnLeave",Q.Leave)
        local bg=popup:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.02,.03,.05,.95)
        popup:Hide()
    end
    local d=directions[cfg.popDirection] or directions.UP
    if refresh then
        -- Do not swap a different action under the cursor after a bag
        -- change, a mode switch, or another reminder moving in the strip.
        if popup.key~=h.categoryKey or popup.direction~=d or popup.count~=#items then return Q.Close() end
        for i,r in ipairs(items) do
            local old=popup.cells[i].row
            if old.item~=r.item or old.slot~=r.slot or old.key~=r.key then return Q.Close() end
        end
    end
    owner=cell
    popup.key,popup.direction,popup.count=h.categoryKey,d,#items
    popup.dx,popup.dy=d[3],d[4]
    local step=(cfg.size or 36)+(cfg.gap or 2)
    popup.wrap=math.min(#items,cfg.columns or 8)
    popup.lines=math.ceil(#items/popup.wrap)
    local w,t=popup.wrap*step,popup.lines*step
    if popup.dx~=0 then w,t=t,w end
    popup:SetSize(w+4,t+4)
    popup:ClearAllPoints()
    popup:SetPoint(d[1],cell,d[2],popup.dx*2,popup.dy*2)
    B.LayoutPopup(popup,items)
    popup:Show()
end

function Q.Sync(normal,combat)
    if combat then locked=true;return end
    local reset=locked
    bar,locked=normal,nil
    if reset then Q.Close()
    elseif owner then open(owner,true) end
end

function Q.Enter(cell)
    if locked or InCombatLockdown() then return end
    local h,cfg,t=cell.row,B.DB(),GameTooltip
    if not cfg.popOnClick then open(cell) end
    t:SetOwner(cell,cfg.popDirection=="RIGHT" and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    t:SetText(h.label.." · "..#h.sources.." 项",1,.85,.46)
    for _,r in ipairs(h.sources) do
        t:AddLine(B.Name(r).." × "..r.count..(r.remaining and " · "..B.Time(r.remaining) or ""),.86,.92,1)
    end
    if h.conflict then
        t:AddLine("已有其他合剂生效，已停用左键以免覆盖。",1,.48,.28,true)
    elseif owner==cell then
        t:AddLine("左键使用展开的物品 · 荐为当前首选",.6,1,.8)
    elseif cfg.popOnClick and (h.count>0 or #choices(h)>0) then
        t:AddLine("左键展开或收起背包物品",.6,1,.8)
    else
        t:AddLine("背包中没有可用物品",1,.54,.3)
    end
    t:AddLine("右键换选 · 中键忽略 "..h.primary.label,.64,.72,.85)
    t:Show()
end

function Q.Click(cell,button)
    if locked or InCombatLockdown() then return end
    local r=cell.row
    if r.categoryKey and button=="LeftButton" then
        if B.DB().popOnClick then
            if owner==cell then Q.Close() else open(cell) end
        end
        return
    end
    local source,anchor=r.quickSource or r.primary,r.quickSource and owner or cell
    Q.Close()
    if button=="RightButton" then B.Menu(anchor,source)
    elseif button=="MiddleButton" then B.Mutes()[source.key]=true;B.Invalidate() end
end
