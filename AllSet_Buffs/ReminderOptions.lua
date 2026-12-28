local _,B=...
local G,UI=AllSetCore,AllSetCore.UI
local kinds={{"food","食物与酒类"},{"elixir","药剂及其他消耗品"},{"flask","合剂"},
    {"weapon","武器强化与灌注"},{"scroll","属性卷轴"}}
local scopes={{"all","所有区域"},{"instances","地下城和团队副本"},{"raid","仅团队副本"}}
local directions={{"UP","向上"},{"DOWN","向下"},{"LEFT","向左"},{"RIGHT","向右"}}
local defaults={"elixir","flask","food","scroll","main","off","misc"}
local names={elixir="药剂",flask="合剂",food="食物",scroll="卷轴",main="主手",off="副手",misc="其他"}
local times={{nil,"跟随当前模式"},{30,"30 秒"}}
for _,minutes in ipairs({1,2,3,5,10,15,30}) do
    times[#times+1]={minutes*60,minutes.." 分钟"}
end

-- Display every category once, even if a previously saved list is partial.
-- Only a deliberate reorder writes the resulting list back to the character.
local function orderFor(cfg)
    local list,seen={},{}
    local function append(values)
        for _,key in ipairs(values) do
            if names[key] and not seen[key] then
                seen[key]=true
                list[#list+1]=key
            end
        end
    end
    if type(cfg.categoryOrder)=="table" then append(cfg.categoryOrder) end
    append(defaults)
    return list
end

local function selected(entries,value)
    for _,entry in ipairs(entries) do
        if entry[1]==value then return entry[2] end
    end
    return entries[1][2]
end

function B.CloseReminderOptions()
    local f=B.reminderOptions
    if f and f:IsShown() then
        UI.HideDropdown()
        f:Hide()
    end
end

function B.RefreshReminderOptions()
    local f=B.reminderOptions
    if not f or not f:IsShown() then return end
    if InCombatLockdown() or not B.panel.controls.left:IsVisible() then return B.CloseReminderOptions() end
    local c,cfg,opts=f.controls,B.DB(),B.Options()
    if f.mode~=B.Mode() then UI.HideDropdown();f.mode=B.Mode() end
    c.heading:SetText(f.mode=="level" and "练级 · 提前提醒" or "团本 · 提前提醒")
    local follow=("跟随 · %g 分钟"):format(B.Threshold(opts)/60)
    local overrides=type(opts.warnByKind)=="table" and opts.warnByKind or {}
    for _,kind in ipairs(kinds) do
        local key=kind[1]
        local t=overrides[key]
        c.warnByKind[key].label:SetText(type(t)=="number" and t>=0
            and (t%60==0 and (t/60).." 分钟" or t.." 秒") or follow)
    end
    c.scope.label:SetText(selected(scopes,opts.scope))
    c.hideMounted:SetChecked(opts.hideMounted==true,false)
    c.hideResting:SetChecked(opts.hideResting==true,false)
    c.categoryBar:SetChecked(cfg.categoryBar==true,false)
    c.popOnClick:SetChecked(cfg.popOnClick==true,false)
    c.popDirection.label:SetText(selected(directions,cfg.popDirection))
    for i,key in ipairs(orderFor(cfg)) do
        c.order[i].name:SetText(names[key])
    end
end

local function ready()
    local f=B.reminderOptions
    if not f or not f:IsVisible() or not B.panel.controls.left:IsVisible() or InCombatLockdown() then
        B.CloseReminderOptions()
        return false
    end
    if f.mode~=B.Mode() then B.RefreshReminderOptions();return false end
    return true
end

local function changed()
    if B.running then B.Invalidate() else B.RefreshSettings() end
    B.RefreshReminderOptions()
end

local function build(parent)
    local f=UI.MakeGlassCard(parent,.99)
    f:Hide()
    f:SetSize(704,438)
    f:SetPoint("CENTER",parent,"CENTER",0,-23)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    local c={warnByKind={},order={}}
    f.controls=c
    local function label(x,y,text,muted,size)
        local s=muted and UI.MakeLabel(f,11,.69,.78,.88) or UI.MakeLabel(f,size or 12)
        s:SetPoint("TOPLEFT",x,-y)
        s:SetText(text)
        return s
    end
    local function button(x,y,w,text,fn,style)
        local b=UI.MakeButton(f,w,24,text,style or "default")
        b:SetPoint("TOPLEFT",x,-y)
        b:SetScript("OnClick",fn)
        return b
    end
    local function choose(x,y,values,get,set)
        return UI.AddChevron(button(x,y,164,"",function(self)
            if not ready() then return end
            local menu,mode,current={},f.mode,get()
            for _,pair in ipairs(values) do
                local value=pair[1]
                menu[#menu+1]={text=pair[2],checked=value==current,onClick=function()
                    if not ready() or mode~=f.mode then return end
                    set(value)
                    changed()
                end}
            end
            UI.ShowDropdown(self,menu,176,"TOPLEFT")
        end))
    end
    local function toggle(x,y,key,title,config)
        label(x,y+2,title)
        local sw=UI.MakeSwitch(f,function(on)
            if not ready() then return end
            config()[key]=on
            changed()
        end)
        sw:SetPoint("TOPLEFT",x+276,-y)
        c[key]=sw
    end

    UI.RegisterTitle(label(22,15,"分类与提醒",false,16))
    label(134,18,"设置即时保存，练级与团本可分别调整提醒",true)
    c.close=button(616,11,66,"关闭",B.CloseReminderOptions)
    local rule=UI.MakeGlowRule(f,210)
    rule:SetPoint("TOPLEFT",18,-45)
    rule:SetPoint("TOPRIGHT",-18,-45)
    local line=f:CreateTexture(nil,"ARTWORK")
    line:SetPoint("TOPLEFT",352,-59)
    line:SetPoint("BOTTOMLEFT",352,17)
    line:SetWidth(UI.PixelUnit(f))
    line:SetColorTexture(.6,.76,.94,.17)

    c.heading=UI.MakeSectionTitle(f,22,-62,"提前提醒")
    label(191,63,"跟随个人页的提前时间",true)
    for i,kind in ipairs(kinds) do
        local key,y=kind[1],87+(i-1)*32
        label(22,y+6,kind[2])
        c.warnByKind[key]=choose(166,y,times,function()
            local t=B.Options().warnByKind
            if type(t)=="table" then return t[key] end
        end,function(value)
            local opts=B.Options()
            if type(opts.warnByKind)~="table" then opts.warnByKind={} end
            opts.warnByKind[key]=value
        end)
    end
    UI.MakeSectionTitle(f,22,-261,"当前模式 · 普通消耗品")
    label(22,293,"显示区域")
    c.scope=choose(166,287,scopes,function() return B.Options().scope or "all" end,
        function(v) B.Options().scope=v end)
    toggle(22,325,"hideMounted","骑乘时隐藏",B.Options)
    toggle(22,355,"hideResting","在休息区隐藏",B.Options)
    label(22,388,"保留职业与团队提醒、睡袋、帐篷和进食进度。",true)
    label(22,407,"短效技能和睡袋仍使用各自的提前时间。",true)

    UI.MakeSectionTitle(f,374,-62,"分类快捷栏 · 两种模式共用")
    toggle(374,90,"categoryBar","脱战时将消耗品按类别合并",B.DB)
    toggle(374,119,"popOnClick","点击展开（关闭时悬停展开）",B.DB)
    label(374,154,"展开方向")
    c.popDirection=choose(518,148,directions,function() return B.DB().popDirection or "UP" end,
        function(v) B.DB().popDirection=v end)
    UI.MakeSectionTitle(f,374,-195,"分类顺序 · 从左到右")
    c.resetOrder=button(592,189,90,"恢复默认",function()
        if not ready() then return end
        B.DB().categoryOrder=nil
        changed()
    end)
    local function move(index,delta)
        if not ready() then return end
        local cfg=B.DB()
        local order=orderFor(cfg)
        local target=index+delta
        if not order[target] then return end
        order[index],order[target]=order[target],order[index]
        cfg.categoryOrder=order
        changed()
    end
    for i=1,#defaults do
        local y=223+(i-1)*28
        label(375,y+6,tostring(i),true)
        local row={name=label(398,y+6,"")}
        row.up=button(562,y,56,"上移",function() move(i,-1) end,"subtle")
        row.down=button(626,y,56,"下移",function() move(i,1) end,"subtle")
        row.up:SetEnabled(i>1)
        row.down:SetEnabled(i<#defaults)
        c.order[i]=row
    end
    f:SetScript("OnEvent",B.CloseReminderOptions)
    f:SetScript("OnHide",function(self)
        self:UnregisterEvent("PLAYER_REGEN_DISABLED")
        UI.HideDropdown()
    end)
    parent.controls.left:HookScript("OnHide",B.CloseReminderOptions)
    return f
end

function B.OpenReminderOptions()
    local p=B.panel
    if InCombatLockdown() or not p or not p.controls or not p.controls.left:IsVisible() then return false end
    UI.HideDropdown()
    if not B.reminderOptions then B.reminderOptions=build(p) end
    local f=B.reminderOptions
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:Show()
    B.RefreshReminderOptions()
    return true
end
