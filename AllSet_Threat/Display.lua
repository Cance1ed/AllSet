local _, T = ...
local G,UI=AllSetCore,AllSetCore.UI
local hud, moving
function T.RGB(hex)
    return tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255
end
local function style(label,size)
    local path=UI.Font(size):GetFont()
    if path then label:SetFont(path,size,"OUTLINE") else label:SetFontObject(UI.Font(size)) end
    label:SetShadowColor(0,0,0,.85)
    label:SetShadowOffset(1,-1)
end

local function amountText(n)
    if not n then return "" end
    local digits=tostring(math.floor(n+.5))
    return (digits:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end

-- Match the meter immediately. Only the bar interpolates between samples.
local function paint(f)
    local number=math.floor(f.goal+.5)
    if f.number~=number then
        f.number=number
        local caption=f.level==4 and "已获得仇恨" or f.level==3 and "即将 OT"
            or f.signal=="targeted" and "目标是你" or f.signal=="near" and "仇恨危险" or "仇恨"
        f.title:SetText(f.hasPct and (caption.."  "..number.."%") or caption)
        local extra=f.value:GetStringWidth()
        f.title:ClearAllPoints()
        f.title:SetPoint("CENTER",f.art,"CENTER",extra>0 and -(extra+10)/2 or 0,0)
    end
    f.fill:SetWidth(math.max(1,f.barWidth*f.current/100))
end

local function tick(f,elapsed)
    f.dt=f.dt+elapsed
    if f.dt<1/30 then return end
    local dt=f.dt
    f.dt=0
    f.age=f.age+dt
    if f.fading then
        f.opacity=math.max(0,f.opacity-dt/.24)
        if f.opacity==0 then f:SetScript("OnUpdate",nil); f:Hide(); return end
    else f.opacity=math.min(1,f.opacity+dt/(f.strength==2 and .10 or .16)) end
    local motion=f.layout~=2 and f.current~=f.goal
    if motion then
        f.current=f.current+(f.goal-f.current)*math.min(1,dt*14)
        if math.abs(f.goal-f.current)<.12 then f.current=f.goal end
        f.fill:SetWidth(math.max(1,f.barWidth*f.current/100))
    end
    local bump,glow,animate=0,0,false
    if f.motion==2 then
        glow=.5-.5*math.cos(f.age*math.pi)
        animate=true
    elseif f.motion>=3 then
        local duration=f.motion==4 and .88 or .42
        if f.age<duration then
            glow=math.sin(f.age/duration*math.pi*(f.motion==4 and 2 or 1))^2
            bump=glow*.045
            animate=true
        end
    end
    f.art:SetScale(1+bump*f.strength)
    f.halo:SetAlpha(.10+.20*glow*f.strength)
    local shadow=.42*glow
    f.title:SetShadowColor(f.red*shadow,f.green*shadow,f.blue*shadow,.94)
    local breath=f.motion==2 and (1-glow)*.065*f.strength or 0
    f.art:SetAlpha(f.opacity*f.alpha*(1-breath))
    if not animate and not motion and not f.fading and f.opacity==1 then f:SetScript("OnUpdate",nil) end
end

-- Settings and combat share this renderer. Only the positioning preview
-- accepts mouse input, never the combat text or its progress bar.
function T.MakeDisplay(parent,name)
    local f=CreateFrame("Frame",name,parent)
    f:SetSize(424,114)
    f:EnableMouse(false)
    local art=CreateFrame("Frame",nil,f)
    f.art=art
    art:SetPoint("CENTER")
    art:SetSize(424,110)
    f.title=UI.MakeLabel(art,24)
    f.value=UI.MakeLabel(art,16,.99,.94,.85)
    f.value:SetPoint("LEFT",f.title,"RIGHT",10,0)
    f.enemy=UI.MakeLabel(art,14,.97,.95,.87)
    f.enemy:SetWidth(350)
    f.enemy:SetWordWrap(false)
    f.enemy:SetJustifyH("CENTER")
    f.track=art:CreateTexture(nil,"BACKGROUND")
    f.track:SetColorTexture(.025,.02,.02,.78)
    f.detail=UI.MakeLabel(art,14,.89,.91,.94)
    f.detail:SetPoint("TOP",f.track,"BOTTOM",0,-5)
    f.detail:SetJustifyH("CENTER")
    f.detail:SetWordWrap(false)
    f.fill=art:CreateTexture(nil,"ARTWORK")
    f.fill:SetHeight(3)
    f.fill:SetPoint("LEFT",f.track,"LEFT",1,0)
    f.halo=art:CreateTexture(nil,"BORDER")
    f.halo:SetHeight(7)
    f.halo:SetPoint("LEFT",f.fill,"LEFT")
    f.halo:SetPoint("RIGHT",f.fill,"RIGHT")
    f:Hide()
    return f
end

function T.Render(f,pct,value,name,aggro,guid,gap,seconds,signal)
    local cfg=AllSetDB.threat
    local hasPct=pct~=nil
    pct=pct or 0
    local level=aggro and 4 or pct>=100 and 3 or (signal=="near" or pct>=90) and 2 or 1
    local look=cfg.stages[level]
    local strength=UI.IsReducedMotion() and 0 or look.effect
    local fresh=not f:IsShown() or f.guid~=guid
    local fade=look.motion==1 and (f.motion~=1 or f.level~=level or f.strength~=strength)
    local wide=cfg.layout==3
    local resized=f.size~=look.size or f.layout~=cfg.layout
    local stateChange=fresh or resized or f.level~=level or f.signal~=signal or f.hasPct~=hasPct
        or f.color~=look.color or f.motion~=look.motion or f.strength~=strength
    if resized then
        f.size,f.layout=look.size,cfg.layout
        style(f.title,f.size)
        style(f.value,math.floor(f.size*.68))
        style(f.enemy,math.max(13,math.floor(f.size*.54)))
        style(f.detail,math.max(13,math.floor(f.size*.52)))
        f.barWidth=wide and math.max(288,math.floor(f.size*11.5)) or math.max(160,f.size*8)
        f.track:ClearAllPoints()
        f.track:SetPoint("CENTER",f.art,"CENTER",0,wide and 0 or -math.floor(f.size*.64)-(f.layout==1 and 6 or 0))
        f.track:SetSize(f.barWidth+2,wide and f.size+12 or 5)
        f.fill:SetHeight(wide and f.size+10 or 3)
        f.enemy:ClearAllPoints()
        f.enemy:SetPoint("CENTER",f.art,"CENTER",0,math.floor(f.size*.72)+(wide and 12 or 7))
        f.number=nil
    end
    if stateChange then
        f.signal,f.hasPct=signal,hasPct
        f.track:SetShown(hasPct and f.layout~=2)
        f.fill:SetShown(hasPct and f.layout~=2)
        f.halo:SetShown(hasPct and f.layout==1)
        f.color,f.motion=look.color,look.motion
        local r,g,b=T.RGB(f.color)
        f.red,f.green,f.blue=r,g,b
        f.title:SetTextColor(r,g,b,1)
        f.halo:SetColorTexture(r,g,b)
        UI.ApplyGradient(f.fill,"HORIZONTAL",r,g,b,wide and .14 or .65,r,g,b,wide and .32 or 1)
        f.age,f.number=0,nil
    end
    if f.points~=value or fresh then
        f.points,f.number=value,nil
        f.value:SetText(amountText(value))
    end
    if f.enemyName~=name then f.enemy:SetText(name or ""); f.enemyName=name end
    if not hasPct or level>=3 or cfg.forecast==0 then gap=nil end
    if not gap or cfg.forecast~=2 then seconds=nil end
    if fresh or f.gap~=gap or f.seconds~=seconds then
        f.gap,f.seconds=gap,seconds
        local text=gap and ("距 OT 还差 "..amountText(gap)) or ""
        if seconds then text=text.."  ·  约 "..seconds.." 秒" end
        f.detail:SetText(text)
    end
    f.level,f.guid,f.goal=level,guid,pct
    f.alpha,f.strength,f.fading=look.opacity/100,strength,false
    if stateChange or strength==0 or f.layout==2 then f.current=pct end
    if fresh or fade or strength==0 then
        f.opacity=strength==0 and 1 or 0
        f.dt=0
    end
    if fresh or fade or strength==0 or f.motion~=2 then f.art:SetAlpha(f.alpha*f.opacity) end
    paint(f)
    f:Show()
    if strength==0 then
        f.art:SetScale(1)
        f.halo:SetAlpha(0)
        f.title:SetShadowColor(0,0,0,.88)
        f:SetScript("OnUpdate",nil)
    else f:SetScript("OnUpdate",tick) end
end

local function place()
    local cfg=T.Options()
    hud:ClearAllPoints()
    if type(cfg.x)=="number" and type(cfg.y)=="number" then
        hud:SetPoint("CENTER",UIParent,"BOTTOMLEFT",cfg.x*UIParent:GetWidth(),cfg.y*UIParent:GetHeight())
    else hud:SetPoint("CENTER",UIParent,"CENTER",0,-110) end
end
local function ensure()
    if hud then return end
    hud=T.MakeDisplay(UIParent,"AllSetThreatAlert")
    hud:SetFrameStrata("HIGH")
    hud:SetClampedToScreen(true)
    hud:SetMovable(true)
    hud:RegisterForDrag("LeftButton")
    hud:SetScript("OnDragStart",function(self) if moving then self:StartMoving() end end)
    hud:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        if not moving then return end
        local x,y=self:GetCenter()
        if x and y then
            local cfg=T.Options()
            cfg.x,cfg.y=x/UIParent:GetWidth(),y/UIParent:GetHeight()
            place()
        end
    end)
    hud:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_REGEN_DISABLED" then T.EndPreview()
        elseif not moving then place() end
    end)
    hud:RegisterEvent("DISPLAY_SIZE_CHANGED")
    hud:RegisterEvent("UI_SCALE_CHANGED")
    place()
end
function T.Display(pct,value,name,aggro,guid,gap,seconds,signal)
    ensure()
    T.Render(hud,pct,value,name,aggro,guid,gap,seconds,signal)
end
function T.Clear(immediate)
    if not hud or not hud:IsShown() or moving then return end
    if immediate or hud.strength==0 then
        hud:SetScript("OnUpdate",nil)
        hud:Hide()
    else
        hud.fading=true
        hud:SetScript("OnUpdate",tick)
    end
end
function T.EndPreview()
    if not moving then return end
    moving=nil
    hud:UnregisterEvent("PLAYER_REGEN_DISABLED")
    hud:StopMovingOrSizing()
    hud:SetUserPlaced(false)
    hud:EnableMouse(false)
    hud.finish:Hide()
    T.Clear(true)
    place()
end
function T.ResetPosition()
    local cfg=T.Options()
    cfg.x,cfg.y=nil,nil
    if hud then place() end
end
function T.MovePreview()
    if InCombatLockdown() then return G.Toast("请脱战后调整提示位置。","warn") end
    ensure()
    if not hud.finish then
        local done=UI.MakeButton(hud,182,27,"拖动文字定位  ·  点击锁定","primary")
        hud.finish=done
        done:SetPoint("BOTTOM",hud,"BOTTOM",0,-22)
        done:SetScript("OnClick",function()
            T.EndPreview()
            G.Tabs.settings.OpenThreat()
        end)
        hud:SetClampRectInsets(0,0,0,-26)
    end
    AllSetWindow:Hide()
    moving=true
    hud:RegisterEvent("PLAYER_REGEN_DISABLED")
    hud:EnableMouse(true)
    hud.finish:Show()
    T.ShowSample(hud)
end
