local _, I = ...
local G,UI=AllSetCore,AllSetCore.UI
local ticker, snapshot, hovered
local function enabled() return G.IsModuleEnabled("guard") end

function I.Duration(seconds)
    seconds=math.max(0,math.floor(seconds))
    if seconds>=86400 then return ("%d天 %d小时"):format(math.floor(seconds/86400),math.floor(seconds/3600)%24) end
    if seconds>=3600 then return ("%d:%02d:%02d"):format(math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60) end
    return ("%02d:%02d"):format(math.floor(seconds/60),seconds%60)
end

function I.Alert(kind,text)
    if not enabled() then return end
    local _,cfg=I.DB()
    local danger=kind=="blocked" or kind=="ghost" or kind=="full"
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage("防爆本  ·  "..text, danger and 1 or .45, danger and .45 or .94, danger and .28 or 1)
    elseif DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("All Set · 防爆本  "..text)
    end
    if cfg.sound and danger and PlaySound then
        pcall(PlaySound,SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959,"Master")
    end
end

function I.Color(s)
    if s.blocked or s.remaining==0 then return 1,.38,.3 end
    if s.remaining==1 and s.used>0 then return 1,.78,.28 end
    return .36,.94,.72
end

function I.Summary(s,now)
    local nextAt=s.readyAt or s.nextAt
    if s.blocked then return nextAt and "受限 "..I.Duration(nextAt-now) or "已被拒绝" end
    if nextAt then return I.Duration(nextAt-now) end
    if s.remaining==0 or (s.inside and s.used>0) then return "出本计时" end
    return "余 "..s.remaining.." 次"
end

function I.RunTime(run,cfg,now)
    if not run.left and not run.suspended and not cfg.fromEnter then return "等待出本" end
    local expires=I.Expires(run,cfg)
    if expires and expires>now then return I.Duration(expires-now) end
    return "已恢复"
end

local function tooltip(s,cfg,now)
    local tip=GameTooltip
    tip:SetOwner(I.hud,"ANCHOR_BOTTOM")
    tip:SetText("防爆本  ·  本地估算")
    tip:AddDoubleLine("全账号合计",
        ("%d / %d 次  ·  近 24 小时 %d 次"):format(s.occupied,s.limit,s.daily),.8,.85,.9,I.Color(s))
    if s.inside and s.inside.returnedAt then tip:AddLine("重进原进度，未额外计次。",.45,.92,1) end
    if s.used>s.limit then tip:AddLine(("计时中 %d 条，超出设定上限，请核对记录。"):format(s.used),1,.78,.36) end
    tip:AddLine(cfg.fromEnter and "从进本起计算 60 分钟" or "每次出本后 60 分钟恢复",.73,.8,.87)
    tip:AddLine("只统计小队本，团本进度单独记录。",.73,.8,.87)
    if s.blocked then tip:AddLine("服务器已拒绝进本，实际恢复时间以游戏为准。",1,.5,.3,true) end
    if s.nextAt then tip:AddLine("下次预计恢复  "..I.Duration(s.nextAt-now),.45,.92,1) end
    local shown=0
    for _,run in ipairs(s.history) do
        local expires=I.Expires(run,cfg)
        if not expires or expires>now then
            local owner=" · "..I.OwnerLabel(run)
            tip:AddDoubleLine(run.name..owner,I.RunTime(run,cfg,now),.95,.95,.95,.95,.8,.42)
            shown=shown+1
            if shown==5 then break end
        end
    end
    if s.reset then tip:AddLine("当前角色已重置，下次进入将计为新本。",1,.75,.34) end
    tip:AddLine("左键查看记录"..(cfg.locked and "  ·  位置已锁定" or "  ·  拖动调整位置"),.6,.78,.91)
    tip:Show()
end

function I.Place()
    local bar=I.hud
    if not bar then return end
    local _,cfg=I.DB()
    bar:ClearAllPoints()
    if cfg.x and cfg.y then bar:SetPoint("CENTER",UIParent,"CENTER",cfg.x,cfg.y)
    else bar:SetPoint("TOP",UIParent,"TOP",0,-126) end
end

local function makeHUD()
    local bar=CreateFrame("Button",nil,UIParent)
    I.hud=bar
    bar:SetSize(222,34)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:RegisterForDrag("LeftButton")
    local card=UI.MakeGlassCard(bar,.92)
    card:SetAllPoints()
    local title=UI.MakeLabel(card,12)
    title:SetPoint("LEFT",12,1)
    title:SetText("防爆本")
    bar.count=UI.MakeLabel(card,15)
    bar.count:SetPoint("LEFT",68,1)
    bar.time=UI.MakeLabel(card,13)
    bar.time:SetPoint("RIGHT",-12,1)
    bar.fill=card:CreateTexture(nil,"ARTWORK")
    bar.fill:SetPoint("BOTTOMLEFT",1,1)
    bar.fill:SetHeight(2)
    bar:SetScript("OnDragStart",function(self)
        local _,cfg=I.DB()
        if not cfg.locked then self.dragging=true; self:StartMoving() end
    end)
    bar:SetScript("OnDragStop",function(self)
        if not self.dragging then return end
        self:StopMovingOrSizing()
        self.dragging=nil
        local _,cfg=I.DB()
        local x,y=self:GetCenter()
        local cx,cy=UIParent:GetCenter()
        if x and cx then cfg.x,cfg.y=x-cx,y-cy end
        I.Place()
    end)
    bar:SetScript("OnEnter",function()
        hovered=true
        I.Refresh()
    end)
    bar:SetScript("OnLeave",function() hovered=false; GameTooltip:Hide() end)
    bar:SetScript("OnHide",function() if hovered then hovered=false; GameTooltip:Hide() end end)
    bar:SetScript("OnClick",function() G.Tabs.settings.OpenGuard() end)
    I.Place()
end

local function paint(now,cfg)
    local s,bar=snapshot,I.hud
    if bar and bar:IsShown() then
        local r,g,b=I.Color(s)
        bar.count:SetText(s.occupied.." / "..s.limit)
        bar.count:SetTextColor(r,g,b)
        bar.time:SetText(I.Summary(s,now))
        bar.fill:SetColorTexture(r,g,b,.92)
        local untilTime=s.readyAt or s.nextAt
        local progress=untilTime and (1-(untilTime-now)/3600) or math.min(1,s.used/s.limit)
        bar.fill:SetWidth(math.max(1,220*progress))
        if hovered and not InCombatLockdown() then tooltip(s,cfg,now) end
    end
    if I.DrawPanel then I.DrawPanel(s,cfg,now) end
end

local function tick()
    local _,cfg=I.DB()
    local now=I.Now()
    if snapshot.nextAt and now>=snapshot.nextAt or snapshot.blocked and now>=snapshot.blockedUntil
        or snapshot.refreshAt and now>=snapshot.refreshAt then
        local old=snapshot.used
        I.Refresh()
        if snapshot.used<old and snapshot.remaining>0 and not snapshot.blocked then
            I.Alert("free","预计已恢复进本次数，剩余 "..snapshot.remaining.." 次。")
        end
    else
        paint(now,cfg)
    end
end

function I.Refresh()
    local _,cfg=I.DB()
    local on=enabled()
    if on and cfg.showHUD and not I.hud then makeHUD() end
    if I.hud then I.hud:SetShown(on and cfg.showHUD) end
    snapshot=I.Status()
    local now=I.Now()
    local panelOpen=I.panel and I.panel:IsVisible()
    if panelOpen then snapshot.refreshAt=now+30 end
    paint(now,cfg)
    -- No permanent OnUpdate loop. Only tick while a countdown or open panel needs it.
    local running=on and (snapshot.nextAt or snapshot.blocked or panelOpen)
    if running and not ticker and C_Timer and C_Timer.NewTicker then
        ticker=C_Timer.NewTicker(1,tick)
    elseif not running and ticker then ticker:Cancel(); ticker=nil end
end
