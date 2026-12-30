local _,B=...
local G,UI=AllSetCore,AllSetCore.UI
local P=B.Blessings
local question="Interface\\Icons\\INV_Misc_QuestionMark"

-- Secure actions never run from an event or timer. Clear every old target
-- before reusing the cell for another item, spell or information-only icon.
local function blocked(r)
    if r.infoOnly or r.conflict then return true end
    if r.progressEnd then return true end
    return r.key=="sleepingBag" and (r.state=="cooldown" or r.state=="active" or r.state=="unavailable" or r.state=="unknown")
end
function B.Bind(button,r)
    if InCombatLockdown() then return false end
    if blocked(r) then r={} end
    button:SetAttribute("type1",nil)
    local unit=r.unit or ((r.spell or (r.item and not r.slot)) and "player" or nil)
    button:SetAttribute("unit",unit)
    button:SetAttribute("unit1",r.item and unit or nil)
    button:SetAttribute("spell1",r.spell)
    button:SetAttribute("toy1",r.toy)
    button:SetAttribute("item1",r.item and ("item:"..r.item) or nil)
    button:SetAttribute("target-slot1",r.item and r.slot or nil)
    button:SetAttribute("type1",r.toy and "toy" or r.spell and "spell" or r.item and "item" or nil)
    return true
end

function B.Icon(r)
    if r.supportIcon and C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(r.supportIcon) or question end
    if r.key=="tent" then return B.tent.icon end
    local item=r.progressItem or r.item
    if r.progressIcon and not item then return r.progressIcon end
    if item then
        if C_Item.GetItemIconByID then return C_Item.GetItemIconByID(item) or r.progressIcon or question end
        return select(5,C_Item.GetItemInfoInstant(item)) or r.progressIcon or question
    end
    local spell=r.iconSpell or r.spell
    if spell and C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(spell) or question end
    return spell and GetSpellTexture and GetSpellTexture(spell) or question
end

function B.Name(r)
    if r.support then return r.label end
    if r.key=="tent" then return B.tent.name end
    if r.key=="sleepingBag" then return r.label end
    local item=r.progressItem or r.item
    local def=item and B.ItemDef(item)
    if def then return def.name end
    local id=r.spell or r.iconSpell
    if item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(item) or "物品 "..item end
    return id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        or (r.custom and "增益 "..r.custom) or r.label
end

function B.Time(seconds)
    if not seconds then return "" end
    if seconds>=60 then return math.ceil(seconds/60).."m" end
    return math.max(1,math.ceil(seconds)).."s"
end
local function progressText(finish)
    local left=math.ceil(finish-GetTime())
    return left>0 and left.."s" or "…"
end

-- The thin fill shares the countdown's tick. There is no per-frame work or
-- extra aura scan, and no click binding changes until an actual state change.
local function drawMealProgress(cell,finish)
    if not cell.mealFill then
        local fill=cell:CreateTexture(nil,"OVERLAY",nil,2)
        fill:SetPoint("BOTTOMLEFT",cell,"BOTTOMLEFT",2,2)
        fill:SetHeight(3)
        fill:SetColorTexture(.28,.94,.81,1)
        cell.mealFill=fill
    end
    local fraction=math.max(0,math.min(1,1-(finish-GetTime())/B.mealSeconds))
    cell.mealFill:SetWidth(math.max(1,(cell.iconSize-4)*fraction))
    cell.mealFill:Show()
end

local function stopProgress(cell)
    if cell.tick then cell.tick:Cancel();cell.tick=nil end
end
local function tickProgress(cell)
    stopProgress(cell)
    local finish=cell.row and cell.row.progressEnd
    if not finish or not C_Timer or not C_Timer.NewTimer then return end
    local left=finish-GetTime()
    if left<=0 then return end
    local delay=math.max(.05,left-math.ceil(left)+1+.01)
    cell.tick=C_Timer.NewTimer(delay,function()
        cell.tick=nil
        if not cell.row or cell.row.progressEnd~=finish or InCombatLockdown() then return end
        cell.timer:SetText(progressText(finish))
        if cell.row.state=="eating" then drawMealProgress(cell,finish) end
        tickProgress(cell)
    end)
end
local function itemName(id)
    local def=B.ItemDef(id)
    return def and def.name or "物品 "..id
end

function B.Menu(owner,r)
    if InCombatLockdown() then return end
    if r.custom then
        UI.ShowDropdown(owner,{{text="删除此提醒",onClick=function() B.RemoveCustom(r.custom) end}},180)
        return
    end
    if r.support then
        UI.ShowDropdown(owner,{{text="不再提醒",sub=r.label,onClick=function() B.SetChoice(r.key,false) end}},210)
        return
    end
    local options={}
    local function option(label,sub,value,selected)
        options[#options+1]={text=label,sub=sub,checked=selected,onClick=function() B.SetChoice(r.key,value) end}
    end
    if r.key=="sleepingBag" then
        local settings=B.Options()
        if not r.enabled then option("开启睡袋提醒","未满 3 层时优先提醒",nil,false) end
        for _,minutes in ipairs({1,2,5,10,15,20,30}) do
            options[#options+1]={text=("满层提前 %d 分钟"):format(minutes)..(minutes==15 and "（默认）" or ""),
                checked=B.BagThreshold()==minutes*60,onClick=function()
                    if InCombatLockdown() or B.Mode()~="level" then return end
                    settings.bagThreshold=minutes*60
                    B.Invalidate()
                    if not B.running and B.RefreshSettings then B.RefreshSettings() end
                end}
        end
    elseif r.group.quick then
        option("取消常驻","战斗中不再固定显示此物品",nil,not r.enabled)
    else
        option("跟随推荐","清除本项手动设置",nil,not r.manual)
    end
    for _,carried in ipairs({true,false}) do
        for _,id in ipairs(r.items or {}) do
            local n=B.Count(id)
            if (n>0)==carried then option(itemName(id),"背包 "..n.." 件",id,r.manual and r.item==id) end
        end
    end
    local seen={}
    for _,id in ipairs(r.spells or {}) do
        local name=B.Name({spell=id,label=r.label})
        if not seen[name] then option(name,"使用已学最高等级",id,r.manual and r.spell==id);seen[name]=true end
    end
    if not r.group.quick then
        option("不再提醒",B.Mode()=="level" and "仅影响练级提醒" or "仅影响当前套餐的增益管理",false,not r.enabled)
    end
    UI.ShowDropdown(owner,options,290,"TOPLEFT")
end

function B.Tip(cell,r,settings)
    if not r then return end
    if r.bless then return P.ShowCoverage(cell) end
    if r.categoryKey then return B.QuickBar.Enter(cell) end
    local t=GameTooltip
    t:SetOwner(cell,"ANCHOR_RIGHT")
    if r.key=="tent" then
        t:SetText(B.tent.name,1,.85,.46)
        if r.restedPercent then
            t:AddLine(("休息经验占本级所需经验的 %d%% · 目标 20%%"):format(r.restedPercent),.64,.9,1)
        end
        if r.state=="camping" then
            t:AddLine("营火旁休息中 · 剩余 "..progressText(r.progressEnd),.54,1,.84)
            t:AddLine("请确认附近有你或小队成员搭建的探险帐篷。休息结束后会检查实际领取情况。",.85,.9,1,true)
            if not settings then t:AddLine("休息期间暂停使用玩具。",.7,.83,.94) end
        elseif r.state=="rested" then
            t:AddLine("休息经验已足够，暂时无需补充。",.5,1,.77)
        elseif r.state=="locked" then
            t:AddLine(r.readyAt and ("强化休息 · "..B.Time(r.readyAt-GetTime()).." 后可再次领取") or "强化休息期间无法重复领取。",1,.8,.4)
        elseif r.state=="unavailable" then
            t:AddLine("仅限未满级的单人或小队角色，团队中无法领取。",1,.8,.4,true)
        elseif r.state=="unknown" then
            t:AddLine("暂时无法确认休息经验或领取限制。",.8,.85,.9)
        else
            if r.toyRemaining then t:AddLine("帐篷玩具冷却 "..B.Time(r.readyAt-GetTime()),1,.8,.4) end
            if r.toy then
                t:AddLine(r.nearFire and "附近有营火，可搭建帐篷。" or "请先靠近营火。",.52,1,.8)
                if not settings then t:AddLine("左键使用帐篷玩具",.52,1,.8) end
            else
                t:AddLine("可加入帐篷主人的小队，借用队友的探险帐篷。",.85,.9,1,true)
            end
            t:AddLine("在附近坐下休息 1 分钟，最多补至 20%。与普通帐篷不叠加。",.85,.9,1,true)
        end
        if not settings then t:AddLine("右键设置 · 中键暂时忽略至重载",.64,.72,.85) end
        t:Show()
        return
    end
    t:SetText(B.Name(r),1,.85,.46)
    if r.support then
        t:AddLine(r.group.help,.85,.92,1,true)
        if r.note then t:AddLine(r.note,1,.85,.4,true) end
        if r.remaining then t:AddLine("剩余 "..B.Time(r.remaining),.55,.88,1) end
        if not settings then
            t:AddLine(r.infoOnly and "仅提示，不执行操作" or "左键使用",.65,.94,.86)
            t:AddLine("右键关闭此项 · 中键暂时忽略",.64,.72,.85)
        end
        t:Show()
        return
    end
    if r.missingCount then
        t:AddLine(("待补 %d 人 · %s"):format(r.missingCount,r.mass and "群体施放，可能消耗材料" or ("下一位 "..(r.recipient or "自己"))),1,.84,.4,true)
    end
    if r.state=="eating" then
        t:AddLine("进食中 · 距离餐食加成 "..progressText(r.progressEnd),.54,1,.84)
        t:AddLine("进食期间暂停重复使用，站起后取消计时。",.7,.83,.94,true)
        t:Show()
        return
    end
    local pack=B.raidPack
    local source=B.Mode()=="level" and "练级" or "团本 · "..(pack and pack.meta and pack.meta.name or "当前专精")
    t:AddLine(source..(B.DB().mode and " · 模式固定" or " · 自动切换"),.59,.8,.97)
    if r.item then
        local def=B.ItemDef(r.item)
        if def then t:AddLine(def.desc or def.fallbackDesc or "",.9,.92,.97,true) end
        if r.key=="sleepingBag" then
            t:AddLine(("经验增益 %d/3 层 · 每休息 1 分钟增加 1 层"):format(r.stacks),1,.87,.56,true)
            t:AddLine(("满层后提前 %d 分钟提醒 · 仅影响睡袋"):format(B.BagThreshold()/60),.7,.83,.94,true)
            if r.cooldown then
                t:AddLine("睡袋冷却 "..B.Time(r.cooldown).." · 冷却结束后重新检查",.68,.8,1,true)
                if settings and not B.Options().bagCooldown and not B.Options().always then
                    t:AddLine("可在「提醒规则」中开启「睡袋冷却时保留提醒」。",.7,.83,.94,true)
                end
            elseif r.atRest then
                t:AddLine("休息区暂不提醒，离开后重新检查。",.7,.83,.94,true)
            end
            t:AddLine("仅在未满级、非休息区的野外提醒。",.75,.81,.9,true)
        end
        if r.requested and r.requested~=r.item then
            t:AddLine("替代 "..itemName(r.requested).." · 原方案不变",.55,.84,1,true)
        end
        t:AddLine("背包 "..r.count.." 件"..(r.slot==16 and " · 主手" or r.slot==17 and " · 副手" or ""),.8,.9,1)
        if r.items and not InCombatLockdown() then
            local alternatives={}
            for _,id in ipairs(r.items) do
                if id~=r.item and B.Count(id)>0 then alternatives[#alternatives+1]=itemName(id) end
            end
            if #alternatives>0 then t:AddLine("背包可选 "..table.concat(alternatives,"、"),.66,.86,1,true) end
        end
    end
    if r.conflict then
        t:AddLine("已有其他合剂生效，已停用左键以免覆盖。",1,.48,.28,true)
    elseif r.progressEnd then
        local prefix=r.state=="sleeping" and (r.stacks==3 and "预计刷新 " or "距离下一层 ") or "距离饱食 "
        t:AddLine(prefix..progressText(r.progressEnd),.54,1,.84)
    elseif r.state=="missing" then t:AddLine("尚未获得此增益",1,.65,.32)
    elseif r.remaining then t:AddLine("剩余 "..B.Time(r.remaining),1,.83,.4) end
    if r.group.team and not InCombatLockdown() then
        local total,missing=B.Coverage(r.group)
        if total>0 then
            t:AddLine(("队友覆盖 %d / %d"):format(total-#missing,total),.45,.96,.77)
            if #missing>0 then t:AddLine("缺少 "..table.concat(missing,"、"),1,.79,.52,true) end
        end
    end
    if not settings then
        if r.quickSource then
            t:AddLine(r.recommended and "当前首选" or "背包替代品 · 使用一次，不更改设置",1,.85,.46,true)
        end
        if r.item and r.count==0 then t:AddLine("背包中已用完",1,.54,.3)
        elseif r.group.quick and r.cooldown then t:AddLine("冷却剩余 "..B.Time(r.cooldown),1,.78,.3)
        elseif r.progressEnd then t:AddLine("计时中，已暂停使用。",.7,.83,.94)
        elseif r.missingCount then t:AddLine("左键补充 · 点击前会再次核对目标",.6,1,.8)
        elseif r.spell then t:AddLine("左键为自己施放",.6,1,.8)
        elseif r.item and r.count>0 and not blocked(r) then t:AddLine("左键使用"..(r.slot==17 and "到副手" or r.slot==16 and "到主手" or ""),.6,1,.8)
        elseif not r.item then t:AddLine(r.custom and "仅追踪" or "需队友施放",.88,.8,.6) end
        if not InCombatLockdown() then t:AddLine("右键换选 · 中键暂时忽略至重载",.64,.72,.85) end
    end
    t:Show()
end

local function text(cell,size,where,x,y)
    local f=UI.MakeLabel(cell,size)
    f:SetPoint(where,x,y)
    f:SetShadowOffset(1,-1)
    f:SetShadowColor(0,0,0,1)
    return f
end
local function texture(cell,layer,inset)
    local t=cell:CreateTexture(nil,layer)
    t:SetPoint("TOPLEFT",inset,-inset)
    t:SetPoint("BOTTOMRIGHT",-inset,inset)
    return t
end

-- Keep the dark base opaque. Only the 2px rim fades, never the artwork,
-- cooldown text, or the secure action button itself.
function B.MakeEdge(cell)
    texture(cell,"BACKGROUND",0):SetColorTexture(.015,.015,.02,1)
    cell.edge=texture(cell,"BORDER",0)
end

function B.ListIcon(parent)
    local icon=parent:CreateTexture(nil,"ARTWORK")
    icon:SetSize(32,32)
    icon:SetPoint("LEFT",7,0)
    icon:SetTexCoord(.08,.92,.08,.92)
    local border=parent:CreateTexture(nil,"BORDER")
    border:SetPoint("TOPLEFT",icon,"TOPLEFT",-1,1)
    border:SetPoint("BOTTOMRIGHT",icon,"BOTTOMRIGHT",1,-1)
    border:SetColorTexture(.31,.38,.46,1)
    return icon
end

function B.HighlightColor(cfg,target)
    local hex=cfg.highlightColor
    if type(hex)~="string" or not hex:match("^%x%x%x%x%x%x$") then
        hex=target and "FF493E" or "FFD046"
    end
    return tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255
end

function B.PaintEdge(cell,cfg,missing,target,r,g,b)
    local highlight=missing and cfg.highlight~="off"
    if highlight then r,g,b=B.HighlightColor(cfg,target) end
    if not r then r,g,b=.23,.29,.36 end
    cell.edge:SetColorTexture(r,g,b,1)
    local pulse=highlight and cfg.highlight=="pulse" and not (UI.IsReducedMotion and UI.IsReducedMotion())
    if pulse and not cell.pulse then
        local group=cell.edge:CreateAnimationGroup()
        group:SetLooping("REPEAT")
        for i=1,2 do
            local a=group:CreateAnimation("Alpha")
            a:SetOrder(i)
            a:SetFromAlpha(i==1 and 1 or .4)
            a:SetToAlpha(i==1 and .4 or 1)
            a:SetDuration(.9)
            a:SetSmoothing("IN_OUT")
        end
        cell.pulse=group
    end
    if pulse then
        if not cell.pulse:IsPlaying() then cell.pulse:Play() end
    elseif cell.pulse and cell.pulse:IsPlaying() then
        cell.pulse:Stop()
        cell.edge:SetAlpha(1)
    end
end

local normal,deck,alerts,mover,blessings
local function cellFor(holder,index,secure)
    local cell=holder.cells[index]
    if cell then return cell end
    if secure then
        cell=CreateFrame("Button",nil,holder,"SecureActionButtonTemplate")
        cell:EnableMouse(true)
        cell:RegisterForClicks("AnyUp","AnyDown")
        if holder==deck then
            -- A transparent secure button still takes clicks. Cover just
            -- that slot until its effect is due again or lockdown ends.
            cell.cover=CreateFrame("Frame",nil,cell)
            cell.cover:SetAllPoints()
            cell.cover:EnableMouse(true)
            cell.cover:Hide()
        end
        if holder==normal then
            cell:HookScript("PreClick",function(self,button)
                if button~="LeftButton" or InCombatLockdown() or not self.row then return end
                if not B.ValidTarget(self.row) then
                    B.Bind(self,{})
                    self.invalid=true
                    B.ClearRoster()
                    if C_Timer and C_Timer.After then C_Timer.After(.1,B.Invalidate) end
                end
            end)
        end
        if holder.blessings then
            cell.blessingBar=holder
            cell:HookScript("OnHide",function(self) P.HideCoverage(self) end)
            cell:HookScript("PreClick",function(self,button)
                if button~="LeftButton" or InCombatLockdown() or not self.row then return end
                if not P.Valid(self.row) then
                    B.Bind(self,{})
                    self.invalid=true
                end
            end)
        end
        cell:SetScript("OnEnter",function(self) B.Tip(self,self.row) end)
        cell:SetScript("OnLeave",function(self)
            if self.blessingBar then P.HideCoverage(self) else GameTooltip:Hide() end
            if self.row and (self.row.categoryKey or self.row.quickSource) then B.QuickBar.Leave() end
        end)
        cell:HookScript("OnClick",function(self,button,down)
            if down or InCombatLockdown() or not self.row then return end
            if self.row.categoryKey or self.row.quickSource then return B.QuickBar.Click(self,button) end
            if self.row.bless then
                if button=="RightButton" then B.OpenBlessings()
                elseif button=="LeftButton" then B.RefreshBlessingsSoon() end
                return
            end
            if button=="RightButton" then B.Menu(self,self.row)
            elseif button=="MiddleButton" then B.Mutes()[self.row.key]=true; B.Invalidate() end
        end)
        cell:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
    else
        cell=CreateFrame("Frame",nil,holder)
        cell:EnableMouse(false)
    end
    B.MakeEdge(cell)
    cell.icon=texture(cell,"ARTWORK",2)
    cell.icon:SetTexCoord(.085,.915,.085,.915)
    cell.shade=texture(cell,"OVERLAY",2)
    cell.timer=text(cell,13,"CENTER",0,2)
    cell.stock=text(cell,11,"BOTTOMRIGHT",-3,3)
    cell.hand=text(cell,10,"TOPLEFT",3,-3)
    cell.caption=text(cell,10,"BOTTOM",0,-12)
    cell.caption:SetWordWrap(false)
    holder.cells[index]=cell
    return cell
end

local function paint(cell,r,cfg)
    local empty=not r.progressEnd and (r.cooldown~=nil or (r.item and r.count==0))
    local soon=r.state=="soon" or r.state=="partial"
    local a,b,c
    if r.progressEnd then a,b,c=.28,.94,.81
    elseif soon then a,b,c=1,.57,.14
    elseif empty then a,b,c=.47,.47,.52
    elseif r.state=="active" then a,b,c=.24,.76,.52
    elseif r.state~="missing" then a,b,c=UI.Accent() end
    cell.missing=(r.state=="missing" and not r.quickSource) or r.recommended or false
    if r.conflict then cell.missing=false;a,b,c=1,.28,.18 end
    B.PaintEdge(cell,cfg,cell.missing,false,a,b,c)
    cell.icon:SetTexture(B.Icon(r))
    cell.icon:SetDesaturated(empty or (r.state=="missing" and not r.item and not r.spell and not r.toy) or false)
    cell.shade:SetColorTexture(0,0,0,empty and .48 or (r.progressEnd or r.remaining) and .28 or .04)
    local stock=""
    if r.restedPercent then stock=r.restedPercent.."%"
    elseif r.stacks and r.state~="unknown" then stock=r.stacks.."/3"
    elseif not r.stacks and not r.progressEnd and r.item then stock=tostring(r.count) end
    cell.stock:SetText(stock)
    cell.stock:SetTextColor(1,empty and .42 or 1,empty and .33 or 1)
    local lift=r.progressEnd and (r.stacks or r.restedPercent) and true or false
    if lift~=cell.lift and (lift or cell.lift) then
        cell.timer:SetPoint("CENTER",0,lift and 6 or 2)
        cell.stock:SetPoint("BOTTOMRIGHT",-3,lift and 1 or 3)
        cell.lift=lift
    end
    -- Pre-pull actions keep their icon when a timer becomes unreadable.
    local unknownTimer=cell.cover and "" or "?"
    cell.timer:SetText(r.state=="unknown" and unknownTimer or r.progressEnd and progressText(r.progressEnd) or B.Time(r.cooldown or r.remaining))
    cell.timer:SetTextColor(1,soon and .78 or 1,soon and .23 or 1)
    cell.hand:SetText(r.slot==16 and "主" or r.slot==17 and "副" or "")
    local caption=r.state=="camping" and "休息中" or r.key=="sleepingBag" and (r.state=="sleeping" and r.stacks==3 and "刷新中" or "睡袋") or r.state=="eating" and "进食" or r.label
    cell.caption:SetText(cfg.labels and caption or "")
    if r.conflict then
        cell.timer:SetText("!")
        cell.timer:SetTextColor(1,.37,.22)
    elseif r.categoryKey then
        cell.hand:SetText(not cfg.labels and r.label or "")
    elseif r.quickSource then
        cell.hand:SetText(r.recommended and "|cffffd046荐|r" or "")
        cell.caption:SetText("")
    end
    if r.missingCount then
        cell.stock:SetText(r.missingCount)
        if cfg.labels then cell.caption:SetText(r.mass and "群体" or r.recipient or "自己") end
        if r.mass then cell.hand:SetText("群") end
    end
    if r.bless then
        cell.icon:SetDesaturated(not r.unit and (r.covered or 0)==0)
        cell.stock:SetText(r.count>0 and r.count or "")
        cell.stock:SetTextColor(1,r.unit and .95 or .65,r.unit and .8 or .58)
        cell.hand:SetText(r.isGreater and "|cffffd968强|r" or "")
        cell.caption:SetText(r.label)
    end
end

-- Alerts are siblings of the protected bars. They never become a parent
-- or anchor for a secure button, and never intercept a mouse click.
local function holder(name,driver)
    local h=CreateFrame("Frame",name,UIParent,driver and "SecureHandlerStateTemplate" or nil)
    h:SetFrameStrata("MEDIUM")
    h:SetSize(1,1)
    h:EnableMouse(false)
    h.cells={}
    if driver then
        h:Hide()
        RegisterStateDriver(h,"visibility",driver)
    end
    return h
end

local function place(h,cfg)
    if h.placed and h.anchorX==cfg.x and h.anchorY==cfg.y then return end
    h.placed,h.anchorX,h.anchorY=true,cfg.x,cfg.y
    h:ClearAllPoints()
    h:SetPoint("CENTER",UIParent,"CENTER",cfg.x or 0,cfg.y or 145)
end

local function setCovered(cell,covered)
    if cell.covered==covered then return end
    cell.covered=covered
    cell.cover:SetShown(covered)
    cell:SetAlpha(covered and 0 or 1)
end

local function layout(h,rows,secure)
    local cfg=B.DB()
    local size,cols=cfg.size or 36,cfg.columns or 8
    local step=size+(cfg.gap or 2)
    local dy=step+((cfg.labels or h.blessings) and 14 or 0)
    for index,r in ipairs(rows) do
        local cell=cellFor(h,index,secure)
        local previous=cell.row
        cell.row=r
        if h==deck then setCovered(cell,false) end
        local x=(index-1)%cols
        local y=math.floor((index-1)/cols)
        local width=math.min(cols,#rows-y*cols)
        local dx,offset=(x-(width-1)/2)*step,-y*dy
        if h.popup then dx,offset=B.QuickBar.Offset(h,index,step) end
        if cell.dx~=dx or cell.dy~=offset or cell.iconSize~=size or cell.step~=step then
            cell.step=step
            cell.dx,cell.dy,cell.iconSize=dx,offset,size
            cell:ClearAllPoints()
            cell:SetSize(size,size)
            cell.caption:SetWidth(step)
            cell:SetPoint("CENTER",h,"CENTER",dx,offset)
        end
        local readOnly=secure and blocked(r)
        if secure and (cell.invalid or not previous or previous.item~=r.item or previous.toy~=r.toy or previous.spell~=r.spell or previous.slot~=r.slot
            or previous.unit~=r.unit or previous.guid~=r.guid
            or cell.readOnly~=readOnly) then
            B.Bind(cell,r)
            cell.readOnly=readOnly
            cell.invalid=nil
        end
        paint(cell,r,cfg)
        if h==normal then
            if r.state=="eating" and r.progressEnd then drawMealProgress(cell,r.progressEnd)
            elseif cell.mealFill then cell.mealFill:Hide() end
            if cell.tick or r.progressEnd then tickProgress(cell) end
        end
        if not previous then cell:Show() end
    end
    for index=#rows+1,#h.cells do
        local cell=h.cells[index]
        if cell.row then
            stopProgress(cell)
            cell:Hide()
            if secure then B.Bind(cell,{}) end
            cell.row=nil
        end
    end
end

-- The flyout shares the exact same button pool, action reset and artwork
-- as the normal bar. Only its placement and choice of rows differ.
function B.LayoutPopup(h,rows)
    if not InCombatLockdown() then layout(h,rows,true) end
end

local function init()
    if normal then return end
    normal=holder("AllSetBuffBar","[combat][@player,dead] hide; show")
    deck=holder("AllSetBuffCombat","[@player,combat,nodead] show; hide")
    alerts=holder("AllSetBuffAlerts")
    alerts.note=text(alerts,12,"CENTER",0,30)
    mover=CreateFrame("Button","AllSetBuffMover",UIParent)
    mover:SetFrameStrata("DIALOG")
    mover:SetSize(190,24)
    mover:SetMovable(true)
    mover:SetClampedToScreen(true)
    mover:RegisterForDrag("LeftButton")
    mover:RegisterForClicks("RightButtonUp")
    UI.RegisterSurface(mover,"compact",{alpha=.97})
    text(mover,11,"CENTER",0,0):SetText("拖动增益条 · 右键锁定")
    mover.preview=CreateFrame("Frame",nil,mover)
    mover.preview:SetSize(1,1)
    mover.preview.cells={}
    mover:SetScript("OnDragStart",function(self) if not InCombatLockdown() then self.moving=true;self:StartMoving() end end)
    mover:SetScript("OnDragStop",function(self)
        if not self.moving then return end
        self:StopMovingOrSizing()
        self.moving=nil
        if InCombatLockdown() then return end
        local x,y=self:GetCenter()
        local cx,cy=UIParent:GetCenter()
        if not x or not y or not cx or not cy then return end
        local cfg=B.DB()
        cfg.x,cfg.y=math.floor(x-cx+.5),math.floor(y-cy-(self.offset or 34)+.5)
        B.Invalidate()
    end)
    mover:SetScript("OnClick",function() B.LockPosition("personal") end)
    mover:Hide()
end

-- Some Forever encounters hide the player's aura records from Lua. For
-- these rows only, the native container controls the missing icon entirely
-- by layout. Never read the dimensions or infer a hidden aura's state.
local native={}
local thornsClock={}
local safeLayout="DisableUntrustedLayoutScriptsTemplate"
local diagnostics={views=0,feeds=0,errors=0}
local retryDelay={5,30}

-- Store at most one diagnostic per minute, in memory only. Never print a
-- message during combat or reformat protected client values as text.
local function failure(v,index,err,now)
    diagnostics.errors=diagnostics.errors+1
    if not diagnostics.at or now-diagnostics.at>=60 then
        local readable=not (issecretvalue and issecretvalue(err)) and type(err)=="string"
        local reason=readable and err:gsub("[\r\n|]"," "):sub(1,240) or "错误详情不可读"
        diagnostics.at=now
        diagnostics.last=("槽位 %d · %s · %s"):format(index,v.stage,reason)
    end
    v.failures=(v.failures or 0)+1
    local delay=retryDelay[v.failures]
    v.retryAt=delay and now+delay or math.huge
end

function B.NativeReport()
    local ready,paused,retry=0,0,0
    for _,v in ipairs(native) do
        if v.key then ready=ready+1
        elseif v.retryAt==math.huge then paused=paused+1
        elseif v.retryAt then retry=retry+1 end
    end
    if thornsClock.retryAt==math.huge then paused=paused+1
    elseif thornsClock.retryAt then retry=retry+1 end
    local message=("原生增益提示 · 已建框架 %d · 容器 %d · 就绪 %d · 待重试 %d · 暂停 %d · 失败 %d")
        :format(diagnostics.views,diagnostics.feeds,ready,retry,paused,diagnostics.errors)
    if diagnostics.last then message=message.."\n最近记录 · "..diagnostics.last end
    return message
end

local function initializeNativeButton(button)
    button:SetSize(64,1)
    button:EnableMouse(false)
    button:SetAlpha(0)
end

-- Publish each allocation immediately. A thrown layout/API error must
-- never lose a frame that the client will retain for the rest of the session.
local function createIndicator(v)
    v.stage="view"
    if not v.view then
        v.view=CreateFrame("Frame",nil,UIParent)
        diagnostics.views=diagnostics.views+1
    end
    local view=v.view
    if not v.prepared then
        view:Hide()
        view:SetAlpha(0)
        view:SetFrameStrata("MEDIUM")
        view:SetClipsChildren(true)
        view:EnableMouse(false)
        view.cells={}
        v.prepared=true
    end
    if not v.feed then
        v.stage="AuraContainer"
        v.feed=CreateFrame("AuraContainer",nil,view,"CustomAuraContainerTemplate, "..safeLayout)
        diagnostics.feeds=diagnostics.feeds+1
    end
    if not v.bound then
        v.stage="SetUnit"
        v.feed:EnableMouse(false)
        v.feed:SetUnit("player")
        v.stage="feed:SetPoint"
        v.feed:SetPoint("BOTTOMLEFT",view,"BOTTOMLEFT",-1,0)
        v.bound=true
    end
    -- A frame following a Blizzard aura group's edge must opt out of
    -- untrusted layout scripts at creation. It never hosts a secure action.
    if not v.art then
        v.stage="art"
        v.art=CreateFrame("Frame",nil,view,safeLayout)
        view.cells[1]=v.art
    end
    local art=v.art
    v.stage="art:SetPoint"
    art:EnableMouse(false)
    art:SetPoint("BOTTOMLEFT",v.feed,"BOTTOMRIGHT",0,14)
    v.stage="art:draw"
    if not art.edge then B.MakeEdge(art) end
    art.icon=art.icon or texture(art,"ARTWORK",2)
    art.icon:SetTexCoord(.085,.915,.085,.915)
    art.icon:SetDesaturated(true)
    art.shade=art.shade or texture(art,"OVERLAY",2)
    art.shade:SetColorTexture(0,0,0,.12)
    art.caption=art.caption or text(art,10,"BOTTOM",0,-12)
    art.caption:SetWordWrap(false)
    v.initialized=true
end

local function configure(v,r,ids,cfg,size,x,y)
    if not v.initialized then createIndicator(v) end
    local feed,view,art=v.feed,v.view,v.art
    if v.ids~=ids then
        local include={}
        for _,id in ipairs(ids) do include[id]=true end
        if v.ids then
            v.stage="SetAuraGroupCandidateFilters"
            feed:SetAuraGroupCandidateFilters("buff",{includeSpellIDs=include})
        else
            v.stage="AddAuraGroup"
            feed:AddAuraGroup("buff","HELPFUL",{
                maxFrameCount=1,candidateFilters={includeSpellIDs=include},
                templateNames={safeLayout},
                layout={elementWidth=64,elementHeight=1},
                initializeFrame=initializeNativeButton,
            })
        end
        -- SetEnabled can fail after registration. Never add the group twice.
        v.ids=ids
    end
    v.stage="view:layout"
    if v.x~=x or v.y~=y then
        view:ClearAllPoints()
        view:SetPoint("BOTTOM",UIParent,"CENTER",x,y)
        v.x,v.y=x,y
    end
    if v.size~=size then
        view:SetSize(size,size+14)
        art:SetSize(size,size)
        art.caption:SetWidth(size)
        v.size=size
    end
    v.stage="art:paint"
    local icon=r.progressItem or r.item or r.iconSpell or r.spell
    if v.key~=r.key or v.icon~=icon then
        art.icon:SetTexture(B.Icon(r))
        v.icon=icon
    end
    local caption=cfg.labels and r.label or ""
    if v.caption~=caption then art.caption:SetText(caption);v.caption=caption end
    if not v.key or v.highlight~=cfg.highlight or v.color~=cfg.highlightColor then
        B.PaintEdge(art,cfg,true,false)
        v.highlight,v.color=cfg.highlight,cfg.highlightColor
    end
    if not v.key then
        v.stage="SetEnabled"
        if feed.SetEnabled then feed:SetEnabled(true) end
        view:Show()
    end
    v.key,v.failures,v.retryAt=r.key,nil,nil
end

local function deactivate(v)
    v.key,v.on=nil,false
    if v.view then
        pcall(v.view.SetAlpha,v.view,0)
        pcall(v.view.Hide,v.view)
    end
    if v.feed and v.feed.SetEnabled then pcall(v.feed.SetEnabled,v.feed,false) end
end

local function prepareNative(rows,cfg)
    local count=0
    local nextRetry
    if AuraContainerInbound and cfg.combatAlerts~=false then
        for pass=1,2 do
            for _,r in ipairs(rows) do
                if not r.support and not r.slot and not r.group.quick and B.CombatBuff(r)==(pass==1) then
                    local ids=B.AuraIDs(r)
                    if ids then
                        count=count+1
                        local v=native[count]
                        if not v then v={};native[count]=v end
                        v.row,v.filters=r,ids
                    end
                end
            end
        end
    end
    local cols,size=cfg.columns or 8,cfg.size or 36
    local step=size+(cfg.gap or 2)
    for i,v in ipairs(native) do
        if i>count then
            if v.key then deactivate(v) end
        else
            local r,ids=v.row,v.filters
            v.row,v.filters=nil,nil
            if not v.retryAt or (v.retryAt~=math.huge and GetTime()>=v.retryAt) then
                local line=math.floor((i-1)/cols)
                local width=math.min(count-line*cols,cols)
                local x=(cfg.x or 0)+((i-1)%cols-(width-1)/2)*step
                local y=(cfg.y or 145)+size+9+line*(step+(cfg.labels and 14 or 0))
                local ok,err=pcall(configure,v,r,ids,cfg,size,x,y)
                if not ok then
                    failure(v,i,err,GetTime())
                    deactivate(v)
                end
            end
            if v.retryAt and v.retryAt<math.huge and (not nextRetry or v.retryAt<nextRetry) then
                nextRetry=v.retryAt
            end
        end
    end
    return nextRetry
end

local function boundCell(r)
    local i=deck.keys and deck.keys[r.key]
    local cell=i and deck.cells[i]
    local old=cell and cell.row
    if old and r.conflict then return cell end
    if old and old.item==r.item and old.slot==r.slot and old.spell==r.spell and old.toy==r.toy
        and old.unit==r.unit and not blocked(r) then return cell end
end

local function nativeVisibility(rows,watched,dead,suppress)
    local pending
    if rows then
        for _,r in ipairs(rows) do
            if r.state=="unknown" and (dead or not boundCell(r))
                and not (suppress and B.IsConsumable(r))
                and (B.CombatBuff(r) or (watched and watched[r.key])) then
                pending=pending or {}
                pending[r.key]=r
            end
        end
    end
    for _,v in ipairs(native) do
        if v.key then
            local on=AuraContainerInbound and pending and pending[v.key]~=nil or false
            if on then pending[v.key]=nil end
            if v.on~=on then v.view:SetAlpha(on and 1 or 0);v.on=on end
        end
    end
    return pending
end

-- The title and non-interactive rows form a single movable frame. Never
-- reanchor a secure button, or change row geometry while the mouse is down.
local function showMover(visible,choices,cfg)
    if mover.moving then return end
    mover.offset=34+(#choices>0 and (cfg.size or 36)+18 or 0)
    mover:ClearAllPoints()
    mover:SetPoint("CENTER",UIParent,"CENTER",cfg.x or 0,(cfg.y or 145)+mover.offset)
    local preview=mover.preview
    preview:ClearAllPoints()
    preview:SetPoint("CENTER",mover,"CENTER",0,-mover.offset)
    if #visible>0 then layout(preview,visible,false) else B.Preview(preview,true) end
    if #choices>0 then
        if not mover.blessingPreview then
            local strip=CreateFrame("Frame",nil,mover)
            strip:SetSize(1,1)
            strip:SetPoint("CENTER",mover,"CENTER",0,-34)
            strip.cells,strip.blessings={},true
            mover.blessingPreview=strip
        end
        layout(mover.blessingPreview,choices,false)
        mover.blessingPreview:Show()
    elseif mover.blessingPreview then mover.blessingPreview:Hide() end
    mover:Show()
end

-- One mouse-transparent clock follows the pre-bound Thorns action. When the
-- client conceals the time, it can still draw it directly on the aura slot.
-- The existing missing-aura indicator has no duration when a buff is present.
local function bindThornsClock(cell)
    local v=thornsClock
    v.stage="Thorns:layout"
    if not v.view then v.view=CreateFrame("Frame",nil,deck) end
    local view=v.view
    view:Hide()
    view:EnableMouse(false)
    view:ClearAllPoints()
    view:SetAllPoints(cell)
    view:SetFrameLevel(cell:GetFrameLevel()+2)
    if not v.feed then
        v.stage="Thorns:AuraContainer"
        v.feed=CreateFrame("AuraContainer",nil,view,"CustomAuraContainerTemplate, "..safeLayout)
        diagnostics.feeds=diagnostics.feeds+1
    end
    if not v.registered then
        v.stage="Thorns:AddAuraSlot"
        local feed=v.feed
        feed:EnableMouse(false)
        feed:SetAllPoints(view)
        feed:SetUnit("player")
        local include={}
        for _,id in ipairs(B.byKey.thorns.auras) do include[id]=true end
        feed:AddAuraSlot("thorns","HELPFUL",{
            candidateFilters={includeSpellIDs=include},templateNames={safeLayout},
            initializeFrame=function(button)
                button:EnableMouse(false)
                button:ClearAllPoints()
                button:SetAllPoints(view)
                if button.SetDurationText then
                    button:SetDurationText(text(button,13,"CENTER",0,2),{})
                end
            end,
        })
        v.registered=true
    end
    v.stage="Thorns:SetEnabled"
    if v.feed.SetEnabled then v.feed:SetEnabled(true) end
    view:SetAlpha(0)
    view:Show()
    v.key,v.on,v.failures,v.retryAt=cell,false,nil,nil
end

local function prepareThornsClock()
    local index=deck.keys.thorns
    local cell=AuraContainerInbound and index and deck.cells[index]
    local v=thornsClock
    if not cell then
        if v.key then deactivate(v) end
    elseif cell~=v.key then
        if not v.retryAt or (v.retryAt~=math.huge and GetTime()>=v.retryAt) then
            local ok,err=pcall(bindThornsClock,cell)
            if not ok then
                failure(v,index,err,GetTime())
                deactivate(v)
            end
        end
        if v.retryAt~=math.huge then return v.retryAt end
    end
end

-- Build the combat strip before lockdown. Keep the key of each binding:
-- a missing reminder, a new aura or the last dose must never shift a click.
local function prepareCombat(rows,visible,cfg,suppress)
    local actions,keys={},{}
    local function add(r)
        if keys[r.key] or r.group.noCombatAction or blocked(r) then return end
        if suppress and B.IsConsumable(r) then return end
        if r.teamSpell and r.missingCount then
            -- Do not carry a party slot or group reagent cast into combat.
            r={key=r.key,group=r.group,spell=r.teamSpell,iconSpell=r.teamSpell,label=r.label,state=r.state}
        end
        if r.spell or r.toy or (r.item and (r.count or 0)>0) then
            actions[#actions+1]=r
            keys[r.key]=#actions
        end
    end
    if cfg.bar~=false and cfg.combatAlerts~=false then
        -- The normal bar may include healthy buffs for out-of-combat
        -- inspection. Never arm those or unknown auras as missing.
        for _,r in ipairs(visible) do
            if r.state=="missing" or r.state=="soon" then add(r) end
        end
        for _,r in ipairs(rows) do
            if r.group.quick then add(r) end
        end
    end
    deck.keys=keys
    local pitch=(cfg.size or 36)+(cfg.gap or 2)+(cfg.labels and 14 or 0)
    deck.height=math.ceil(#actions/(cfg.columns or 8))*pitch
    place(deck,cfg)
    layout(deck,actions,true)
end

function B.Render(rows,visible,combat,dead,watched)
    if not normal then
        if combat or not RegisterStateDriver then return end
        init()
    end
    local cfg=B.DB()
    local nextRetry
    local useThornsClock=false
    local suppress=B.SuppressConsumables and B.SuppressConsumables()
    if not combat then
        nextRetry=prepareNative(rows,cfg)
        place(normal,cfg)
        local personal=visible
        if cfg.categoryBar==true and B.QuickBar and not dead and cfg.bar~=false then
            personal=B.QuickBar.Group(visible,cfg)
        end
        local hide=dead or cfg.bar==false or B.unlocked
        normal.lastVisible=not hide and visible or nil
        layout(normal,hide and {} or personal,true)
        if B.QuickBar then B.QuickBar.Sync(normal) end
        prepareCombat(rows,visible,cfg,suppress)
        local clockRetry=prepareThornsClock()
        if clockRetry then nextRetry=math.min(nextRetry or math.huge,clockRetry) end
        local choices=P and P.Actions(P.last) or {}
        if #choices>0 then
            if not blessings then
                blessings=holder("AllSetBlessingBar","[combat][@player,dead] hide; show")
                blessings.blessings=true
            end
            place(blessings,{x=cfg.x,y=(cfg.y or 145)+(cfg.size or 36)+18})
            layout(blessings,B.unlocked and {} or choices,true)
        elseif blessings then layout(blessings,{},true) end
        if B.unlocked and not dead then showMover(personal,choices,cfg) end
        if P and P.RefreshCoverage then P.RefreshCoverage() end
    elseif not dead and cfg.bar~=false and cfg.combatAlerts~=false then
        -- Timers and counts may change, never the item's identity or binding.
        for _,r in ipairs(rows) do
            local cell=boundCell(r)
            if cell then
                local nativeTime=r.key=="thorns" and thornsClock.key==cell
                    and (r.state=="unknown" or (r.hiddenTime and not r.estimated))
                local covered=(suppress and B.IsConsumable(r)) or (r.conflict and true) or false
                if not r.group.quick then
                    local spent=r.item and cell.row.count and r.count and r.count<cell.row.count
                    covered=covered or (r.state=="active" and not nativeTime) or r.state=="satisfied" or
                        (r.state=="unknown" and (cell.covered or spent)) or false
                end
                setCovered(cell,covered)
                cell.row=r
                if not covered then
                    paint(cell,r,cfg)
                    if nativeTime then useThornsClock=true end
                end
            end
        end
    end
    if thornsClock.key and thornsClock.on~=useThornsClock then
        thornsClock.view:SetAlpha(useThornsClock and 1 or 0)
        thornsClock.on=useThornsClock
    end
    if combat and B.QuickBar then B.QuickBar.Sync(normal,true) end
    if combat and P and P.HideCoverage then P.HideCoverage() end
    local urgent=dead or (combat and cfg.combatAlerts~=false)
    local pending=nativeVisibility(urgent and cfg.combatAlerts~=false and rows,watched,dead,suppress)
    if pending and next(pending) and not dead then
        -- When neither API can report a status, keep the previously shown
        -- icon neutral. Never treat an unreadable effect as missing.
        -- Keep the full pre-pull list even if several rows shared a header.
        local before=normal.lastVisible or {}
        for i=1,#before do
            local previous=before[i]
            local r=pending[previous.key]
            if r and previous.state~="active" then visible[#visible+1]=r end
        end
    end
    if urgent and not dead and deck.height and deck.height>0 then
        local remaining={}
        for _,r in ipairs(visible) do
            if r.conflict or not boundCell(r) then remaining[#remaining+1]=r end
        end
        visible=remaining
    end
    if urgent and #visible>0 then
        place(alerts,{x=cfg.x,y=(cfg.y or 145)-(dead and 0 or deck.height or 0)})
        layout(alerts,visible,false)
        alerts.note:SetText(dead and "复活后补增益" or "")
        alerts:Show()
    else alerts:Hide() end
    if not B.unlocked or combat or dead then mover:Hide() end
    return nextRetry
end

function B.HideMover()
    if not mover then return end
    if mover.moving then mover:StopMovingOrSizing(); mover.moving=nil end
    mover:Hide()
end

function B.HideBars()
    if not normal or InCombatLockdown() then return end
    if P and P.HideCoverage then P.HideCoverage() end
    if B.QuickBar then B.QuickBar.Close() end
    for _,v in ipairs(native) do if v.key then deactivate(v) end end
    if thornsClock.key then deactivate(thornsClock) end
    normal.lastVisible=nil
    layout(normal,{},true)
    layout(deck,{},true)
    deck.keys,deck.height=nil,0
    if blessings then layout(blessings,{},true) end
    alerts:Hide()
    B.HideMover()
end

function B.RefreshColors()
    local cfg=B.DB()
    local function repaint(holder)
        if not holder.cells then return end
        for _,cell in ipairs(holder.cells) do
            if cell.missing then B.PaintEdge(cell,cfg,true,false) end
        end
    end
    if B.running and normal then
        for _,h in ipairs({normal,deck,alerts,blessings}) do repaint(h) end
        for _,v in pairs(native) do if v.key then B.PaintEdge(v.art,cfg,true,false) end end
    end
    if B.panel then repaint(B.panel.controls.preview) end
    if B.Debuffs then B.Debuffs.RefreshColors() end
end


-- A non-interactive sample shares the live renderer and follows all three skins.
function B.Preview(parent,moving)
    if not parent.cells then parent.cells={} end
    local examples={
        {item=250068,label="饱食",count=5,state="missing"},
        {item=13512,label="合剂",count=1,state="soon",remaining=math.min(169,B.Threshold()-1)},
        {item=13452,label="敏捷",count=0,state="missing"},
        {item=18262,label="主手",count=4,slot=16,state="missing"},
        {item=250341,label="回蓝",count=2,state="soon",remaining=42},
    }
    if moving then return layout(parent,examples,false) end
    local cfg=B.DB()
    local size=cfg.size or 36
    local step=size+(cfg.gap or 2)
    for i,r in ipairs(examples) do
        local cell=cellFor(parent,i,false)
        cell:SetSize(size,size)
        cell.caption:SetWidth(step)
        cell:SetPoint("CENTER",parent,"CENTER",(i-3)*step,0)
        paint(cell,r,cfg)
    end
end
