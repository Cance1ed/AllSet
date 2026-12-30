local addonName,I=...
local G,UI=AllSetCore,AllSetCore.UI
local panel,c,raids,page
local rowCount=6
local function label(parent,x,y,size,text,muted)
    local f=muted and UI.MakeLabel(parent,size,.72,.79,.87) or UI.MakeLabel(parent,size)
    f:SetPoint("TOPLEFT",x,-y)
    f:SetText(text)
    return f
end

local function button(parent,x,y,w,text,fn)
    local b=UI.MakeButton(parent,w,26,text,"default")
    b:SetPoint("TOPLEFT",x,-y)
    b:SetScript("OnClick",fn)
    return b
end

local function card(right,top,height,heading)
    local f=UI.MakeGlassCard(panel)
    f:SetPoint("TOPLEFT",panel,right and "TOP" or "TOPLEFT",right and 5 or 0,-top)
    f:SetPoint("BOTTOMRIGHT",panel,right and "TOPRIGHT" or "TOP",right and 0 or -5,-top-height)
    if heading then UI.MakeSectionTitle(f,16,-14,heading) end
    local line=UI.MakeGlowRule(f,100,.55)
    line:SetPoint("TOPLEFT",16,-42)
    line:SetPoint("TOPRIGHT",-16,-42)
    return f
end

local function switch(parent,key,y,name,desc)
    label(parent,18,y,13,name)
    label(parent,18,y+19,11,desc,true)
    local s=UI.MakeSwitch(parent,function(on)
        local _,cfg=I.DB()
        cfg[key]=on
        page=1
        I.Refresh()
    end)
    s:SetPoint("TOPRIGHT",-20,-y-6)
    c[key]=s
end

local function conflict()
    local loaded=C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return loaded and (loaded("BoomShakalaka") or loaded("ForeverInstanceGuard"))
end

local function report()
    local s=I.Status()
    local channel
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then channel="INSTANCE_CHAT"
    elseif IsInRaid and IsInRaid() then channel="RAID"
    elseif IsInGroup and IsInGroup() then channel="PARTY" end
    if not channel then G.Toast("请先加入小队或团队。","warn"); return end
    local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    local suffix=s.blocked and "服务器已拒绝进本" or s.readyAt and ("预计 "..I.Duration(s.readyAt-I.Now()).." 后可再开")
        or s.remaining==0 and "等出本后开始计时" or ("还可新开 "..s.remaining.." 次")
    local text=("[All Set] 本小时全账号小队本预估已用 %d/%d 次，%s。"):format(s.occupied,s.limit,suffix)
    if not send or not pcall(send,text,channel) then G.Toast("暂时无法发送队伍消息。","warn") end
end

local function correct(delta)
    if not G.IsModuleEnabled("guard") then return end
    if not I.Correct(delta) then G.Toast("当前角色没有可撤销的记录。","warn") end
    raids,page=false,1
    I.Refresh()
end

local function pageTo(delta)
    page=math.max(1,page+delta)
    I.Refresh()
end

function I.BuildSettings(parent,back,onEnable)
    panel=CreateFrame("Frame",nil,parent)
    panel:SetAllPoints()
    I.panel,c,raids,page=panel,{},false,1
    panel.controls=c
    button(panel,0,7,104,"返回设置",back)
    UI.RegisterTitle(label(panel,122,12,16,"防爆本"),false)
    c.notice=label(panel,201,15,12,"",true)
    c.enabled=UI.MakeSwitch(panel,onEnable)
    c.enabled:SetPoint("TOPRIGHT",-8,-13)
    local title=UI.MakeLabel(panel,13)
    title:SetPoint("RIGHT",c.enabled,"LEFT",-10,0)
    title:SetText("全账号启用防爆本")
    local rules=card(false,48,222,"全账号计数规则")
    label(rules,18,58,13,"每小时上限")
    c.limits={}
    for i,n in ipairs({1,2,3,5}) do
        local b=UI.MakeButton(rules,50,26,n.." 次","default")
        b:SetPoint("TOPRIGHT",-18-(4-i)*55,-51)
        b:SetScript("OnClick",function()
            local _,cfg=I.DB()
            cfg.limit=n
            I.Refresh()
        end)
        c.limits[n]=b
    end
    switch(rules,"fromEnter",92,"进本时开始计时","关闭时从出本开始，每次单独计算 60 分钟。")
    switch(rules,"extraWarn",136,"额外限制提醒","同系列 1 小时内重复进本，或近 24 小时达到 30 次时提醒。")
    label(rules,18,190,11,"全账号共用小队本次数和恢复时间，团本只记录进度。",true)
    local view=card(false,280,230,"显示与提醒")
    local reset=UI.MakeButton(view,88,25,"重置位置","default")
    reset:SetPoint("TOPRIGHT",-15,-8)
    reset:SetScript("OnClick",function()
        local _,cfg=I.DB()
        cfg.x,cfg.y=nil,nil
        I.Place()
    end)
    switch(view,"showHUD",51,"显示悬浮条","悬停查看剩余时间，点击查看记录。")
    switch(view,"locked",95,"锁定悬浮条","关闭后可按住左键拖动。")
    switch(view,"sound",139,"高风险提示音","额度用完、服务器拒绝进本或退队跑尸时播放。")
    c.hint=label(view,18,191,11,"",true)
    local history=card(true,48,462)
    c.runs=button(history,14,8,98,"进本记录",function() raids,page=false,1; I.Refresh() end)
    c.raids=button(history,118,8,118,"团本进度",function()
        raids,page=true,1
        I.RequestRaids()
        I.Refresh()
    end)
    c.prev=UI.MakeButton(history,30,24,"<","default")
    c.prev:SetPoint("TOPRIGHT",-104,-9)
    c.prev:SetScript("OnClick",function() pageTo(-1) end)
    c.next=UI.MakeButton(history,30,24,">","default")
    c.next:SetPoint("TOPRIGHT",-14,-9)
    c.next:SetScript("OnClick",function() pageTo(1) end)
    c.page=UI.MakeLabel(history,12)
    c.page:SetPoint("CENTER",c.prev,"RIGHT",30,0)
    c.summary=label(history,16,55,15,"")
    c.info=label(history,16,80,11,"",true)
    c.rows={}
    for i=1,rowCount do
        local y=105+(i-1)*49
        local row=CreateFrame("Frame",nil,history)
        row:SetPoint("TOPLEFT",12,-y)
        row:SetPoint("TOPRIGHT",-12,-y)
        row:SetHeight(47)
        local bg=row:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1,1,1,i%2==1 and .045 or .015)
        row.name=label(row,8,6,13,"")
        row.sub=label(row,8,25,11,"",true)
        for _,f in ipairs({row.name,row.sub}) do f:SetWidth(300); f:SetJustifyH("LEFT"); f:SetWordWrap(false) end
        row.value=UI.MakeLabel(row,13)
        row.value:SetPoint("RIGHT",-9,0)
        c.rows[i]=row
    end
    c.empty=UI.MakeLabel(history,13,.73,.8,.9)
    c.empty:SetPoint("CENTER",0,-5)
    c.plus=button(history,14,421,96,"补记一次",function() correct(1) end)
    c.minus=button(history,116,421,96,"撤销一次",function() correct(-1) end)
    c.plus._tipTitle="补记一次"
    c.plus._tipBody="按当前时间补记并开始倒计时。只调整本地估算。"
    c.minus._tipTitle="撤销一次"
    c.minus._tipBody="撤销当前角色最近的一次记录，不影响服务器或其他角色。"
    c.share=UI.MakeButton(history,104,26,"发到队伍","default")
    c.share:SetPoint("BOTTOMRIGHT",-14,15)
    c.share:SetScript("OnClick",report)
    c.raidNote=label(history,16,428,11,"",true)
    c.refreshRaids=UI.MakeButton(history,116,26,"刷新当前角色","default")
    c.refreshRaids:SetPoint("BOTTOMRIGHT",-14,15)
    c.refreshRaids:SetScript("OnClick",function()
        I.RequestRaids()
        I.Refresh()
    end)
    panel:HookScript("OnHide",function() I.Refresh() end)
    return panel
end

local function clock(t)
    return date and date("%H:%M",t) or tostring(t)
end

function I.DrawPanel(s,cfg,now)
    if not panel or not panel:IsVisible() then return end
    local on=G.IsModuleEnabled("guard")
    c.enabled:SetChecked(on,false)
    c.notice:SetText(on and "所有角色共用设置。次数为本机估算，以服务器提示为准。" or "全账号监控已关闭，已保存的记录会保留。")
    for n,b in pairs(c.limits) do b:SetKind(cfg.limit==n and "primary" or "default") end
    for _,key in ipairs({"fromEnter","showHUD","locked","sound","extraWarn"}) do
        c[key]:SetChecked(cfg[key]==true,false)
    end
    c.hint:SetText(conflict() and "|cffffc261检测到其他防爆本插件，建议仅保留一个悬浮提示。|r"
        or "退队跑尸、重置和次数不足时会提醒你。不会自动发消息。")
    c.runs:SetKind(not raids and "primary" or "default")
    c.raids:SetKind(raids and "primary" or "default")
    local lockouts=I.Raids()
    c.raids.label:SetText(#lockouts>0 and ("团本进度 ("..#lockouts..")") or "团本进度")
    local rows=raids and lockouts or s.history
    local pages=math.max(1,math.ceil(#rows/rowCount))
    page=math.min(page,pages)
    c.page:SetText(page.." / "..pages)
    c.prev:SetEnabled(page>1)
    c.next:SetEnabled(page<pages)
    c.plus:SetEnabled(on and not raids)
    c.minus:SetEnabled(on and not raids and s.canUndo)
    c.share:SetEnabled(on and not raids)
    c.plus:SetShown(not raids)
    c.minus:SetShown(not raids)
    c.share:SetShown(not raids)
    c.refreshRaids:SetShown(raids)
    c.refreshRaids:SetEnabled(on)
    c.raidNote:SetShown(raids)
    if raids then
        c.summary:SetText("全账号团本进度  ·  "..#rows.." 条")
        c.summary:SetTextColor(.53,.87,1)
        c.info:SetText("团本进度按角色独立同步，不占用小队本次数。")
        c.raidNote:SetText(not on and "全账号监控已关闭，仅显示已保存的进度。"
            or InCombatLockdown() and "脱战后刷新当前角色。"
            or ("当前角色  ·  "..(I.PlayerName() or "读取中")..(I.lastRaidSync and "  ·  上次同步 "..clock(I.lastRaidSync) or "")))
    else
        c.summary:SetText(("已用 %d / %d 次    ·    近 24 小时 %d 次"):format(s.occupied,s.limit,s.daily))
        c.summary:SetTextColor(I.Color(s))
        local summary=s.blocked and "服务器已拒绝进本，请以游戏实际提示为准。"
            or s.used>s.limit and ("计时中 %d 条，超出设定上限，请核对记录。"):format(s.used)
            or s.reset and "当前角色已重置，下次进入计为新本。"
            or s.readyAt and "预计 "..I.Duration(s.readyAt-now).." 后可再开新本"
            or s.remaining==0 and "额度已用完，出本后开始倒计时"
            or "预计还可新开 "..s.remaining.." 次"
        c.info:SetText("全账号  ·  "..summary)
    end
    c.empty:SetShown(#rows==0)
    c.empty:SetText(raids and (on and "暂无有效团本进度\n登录打过团本的角色后会自动同步"
        or "暂无有效团本进度\n开启防爆本后，登录角色即可同步") or "近 24 小时暂无进本记录")
    for i,row in ipairs(c.rows) do
        local run=rows[(page-1)*rowCount+i]
        row:SetShown(run~=nil)
        if run then
            if raids then
                row.name:SetText(run.name.."  "..run.done.." / "..run.total)
                row.sub:SetText(I.OwnerLabel(run))
                row.value:SetText(I.Duration(run.expires-now))
            else
                local repeated=run.series and (s.series[run.series] or 0)>1
                row.name:SetText(run.name..(repeated and "  ·  同系列 "..s.series[run.series].." 次" or ""))
                local timing=clock(run.entered)..(run.left and " – "..clock(run.left) or run.suspended and "  暂停" or "  本内")
                local reason=run==s.inside and run.returnedAt and "重进原进度，未额外计次" or run.reason
                row.sub:SetText(I.OwnerLabel(run).."  ·  "..timing.."  ·  "..(reason or ""))
                row.value:SetText(I.RunTime(run,cfg,now))
            end
        end
    end
end

G.RegisterModule("guard",addonName)
