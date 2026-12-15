local addonName,T=...
local G,UI=AllSetCore,AllSetCore.UI
local panel,sample
local controls,selectors={},{}
local stages={{82,"预警"},{94,"高仇恨"},{100,"即将 OT"},{100,"已拉到"}}
local stage=1

local function label(parent,x,y,size,text,muted)
    local fs=muted and UI.MakeLabel(parent,size,.73,.79,.85) or UI.MakeLabel(parent,size)
    fs:SetPoint("TOPLEFT",x,-y)
    fs:SetText(text)
    return fs
end
local function card(right,y,height,title)
    local f=UI.MakeGlassCard(panel)
    f:SetPoint("TOPLEFT",panel,right and "TOP" or "TOPLEFT",right and 5 or 0,-y)
    f:SetPoint("BOTTOMRIGHT",panel,right and "TOPRIGHT" or "TOP",right and 0 or -5,-y-height)
    UI.MakeSectionTitle(f,18,-15,title)
    local line=UI.MakeGlowRule(f,118,.55)
    line:SetPoint("TOPLEFT",18,-42)
    line:SetPoint("TOPRIGHT",-18,-42)
    return f
end
local function button(parent,w,text,action,primary)
    local b=UI.MakeButton(parent,w,27,text,primary and "primary" or "default")
    b:SetScript("OnClick",action)
    return b
end

function T.ShowSample(f)
    local cfg=T.Options()
    local pct=stages[stage][1]
    local value=math.max(12680,cfg.minThreat+1000)
    local showEnemy=cfg.scope==2 or (cfg.scope==1 and stage==4)
    T.Render(f,pct,cfg.amount and value or nil,showEnemy and "熔岩巨人" or nil,stage==4,"example",
        T.PullGap(value,pct),stage==1 and 8 or 3)
end
function T.RefreshConfig()
    if not panel or not panel:IsShown() then return end
    local db=T.Options()
    for key,c in pairs(controls) do
        local v=db[key]
        if c.toggle then c.toggle:SetChecked(v,false)
        elseif c.choices then
            for index,b in ipairs(c.choices) do
                b:SetKind(v==c.values[index] and "primary" or "default")
            end
        else
            c.label:SetText(v..c.suffix)
            c.minus:SetEnabled(v>T.limits[key][1])
            c.plus:SetEnabled(v<T.limits[key][2])
        end
    end
    for i,b in ipairs(selectors) do b:SetKind(i==stage and "primary" or "default") end
    T.ShowSample(sample)
end
local function set(key,value)
    local db=T.Options()
    if db[key]==value then return end
    db[key]=value
    if key=="scope" or key=="hideTank" then T.Reconfigure() else T.RequestRefresh() end
    T.RefreshConfig()
end
local function row(parent,y,name,hint)
    label(parent,18,y,14,name)
    label(parent,18,y+22,12,hint,true)
end
local function toggle(parent,key,y,name,hint)
    row(parent,y,name,hint)
    local sw=UI.MakeSwitch(parent,function(on) set(key,on) end)
    sw:SetPoint("TOPRIGHT",-19,-y-8)
    controls[key]={toggle=sw}
end
local function choice(parent,key,y,name,hint,values,names,width)
    row(parent,y,name,hint)
    local c={choices={},values=values}
    controls[key]=c
    for i,text in ipairs(names) do
        local value=values[i]
        local b=button(parent,width,text,function() set(key,value) end)
        b:SetPoint("TOPRIGHT",-18-(#names-i)*(width+4),-y+5)
        c.choices[i]=b
    end
end
local function number(parent,key,y,name,hint,step,suffix)
    row(parent,y,name,hint)
    local function inc(sign)
        local v=T.Options()[key]
        local bounds=T.limits[key]
        set(key,math.max(bounds[1],math.min(bounds[2],v+sign*step)))
    end
    local c={suffix=suffix}
    c.minus=button(parent,29,"-",function() inc(-1) end)
    c.plus=button(parent,29,"+",function() inc(1) end)
    c.plus:SetPoint("TOPRIGHT",-18,-y-3)
    c.minus:SetPoint("TOPRIGHT",-116,-y-3)
    c.label=UI.MakeLabel(parent,14)
    c.label:SetPoint("CENTER",c.minus,"RIGHT",34,0)
    controls[key]=c
end

function T.BuildSettings(page,back)
    panel=CreateFrame("Frame",nil,page)
    panel:SetAllPoints()
    panel.controls=controls
    local exit=button(panel,106,"返回设置",back)
    exit:SetPoint("TOPLEFT",0,-7)
    UI.RegisterTitle(label(panel,122,12,16,"仇恨预警"),false)
    label(panel,214,15,12,"当前角色的更改会自动保存。",true)
    local position=button(panel,120,"预览并移动位置",T.MovePreview,true)
    position:SetPoint("TOPRIGHT",0,-7)
    local center=button(panel,92,"重置位置",T.ResetPosition)
    center:SetPoint("RIGHT",position,"LEFT",-8,0)

    local rules=card(false,46,464,"提醒条件")
    number(rules,"threshold",59,"仇恨比例","超过此比例开始预警，已拉到仇恨时直接提醒。",1,"%")
    number(rules,"minThreat",116,"最低仇恨值","只过滤普通预警，设为 0 关闭过滤。",500,"")
    choice(rules,"scope",173,"监测范围","「目标 + OT」也提醒已拉到的其他可见敌人。",{0,1,2},{"只看目标","目标 + OT","群怪最高"},82)
    toggle(rules,"amount",230,"显示仇恨值","在百分比旁显示实际数值，数据不可用时隐藏。")
    choice(rules,"forecast",287,"OT 预估","仇恨差距持续缩小时才估算剩余时间。",{0,1,2},{"关闭","仅差值","差值和时间"},82)
    toggle(rules,"hideTank",344,"坦克时隐藏","按队伍职责、主坦标记和当前天赋判断。")
    toggle(rules,"sound",401,"OT 提示音","获得仇恨时响一次，6 秒内不重复。")
    local preview=card(true,46,225,"效果预览")
    sample=T.MakeDisplay(preview)
    sample:SetPoint("CENTER",preview,"TOP",0,-106)
    for i,option in ipairs(stages) do
        local index=i
        local b=button(preview,92,option[2],function()
            stage=index
            sample:Hide()
            T.RefreshConfig()
        end)
        b:SetPoint("CENTER",preview,"TOP",(i-2.5)*101,-185)
        selectors[i]=b
    end
    local look=card(true,281,229,"文字与动效")
    number(look,"size",57,"字号","调整屏幕提示的文字大小。",1,"")
    number(look,"opacity",115,"不透明度","数值越高，文字和进度条越清晰。",5,"%")
    choice(look,"effect",174,"动效强度","高仇恨时轻微呼吸，拉到仇恨时脉冲两次。",{0,1,2},{"关闭","轻柔","明显"},57)
    panel:SetScript("OnHide",function() sample:SetScript("OnUpdate",nil); sample:Hide() end)
    return panel
end
G.RegisterModule("threat",addonName)
