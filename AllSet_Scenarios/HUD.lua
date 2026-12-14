-- A small, character-local scene switcher independent of the main window.
local G, S, UI = AllSetCore, AllSetCore.Scenarios, AllSetCore.UI
local hud, popup, state, choosingMode, dragging
local page, perPage, width = 1, 6, 246
local defaultIcon = "Interface\\Icons\\INV_Chest_Chain_04"

local function surface(f)
    f.bg=UI.Crisp(f:CreateTexture(nil,"BACKGROUND"))
    f.bg:SetAllPoints()
    UI.AddBorder(f)
    UI.RegisterSurface(f,"compact",{usePop=true,alpha=0.97})
    f:SetClampedToScreen(true)
end

local function label(parent,x,y,w,size,align)
    local t=UI.MakeLabel(parent,size)
    t:SetPoint("TOPLEFT",x,-y)
    t:SetWidth(w)
    t:SetJustifyH(align or "LEFT")
    t:SetWordWrap(false)
    return t
end

local function icon(parent,x,y,size)
    local t=UI.Crisp(parent:CreateTexture(nil,"ARTWORK"))
    t:SetPoint("TOPLEFT",x,-y)
    t:SetSize(size,size)
    t:SetTexCoord(0.08,0.92,0.08,0.92)
    return t
end

-- Save fractions in UIParent coordinates rather than raw monitor pixels.
local function place()
    if dragging then return end
    local pos=S.DB().hud or {}
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    hud:ClearAllPoints()
    hud:SetPoint("CENTER",UIParent,"BOTTOMLEFT",w*(pos.x or 0.77),h*(pos.y or 0.56))
end

local function stopDrag()
    if not dragging then return end
    dragging=nil
    hud:StopMovingOrSizing()
    hud:SetUserPlaced(false)
    local x,y=hud:GetCenter()
    if x and y then S.DB().hud={x=x/UIParent:GetWidth(),y=y/UIParent:GetHeight()} end
    place()
end

local function hideHint()
    if GameTooltip:IsOwned(hud.grip) then GameTooltip:Hide() end
end

local function positionNotice()
    local n=hud.notice
    local x,y=hud:GetCenter()
    n:ClearAllPoints()
    if y and y<hud:GetHeight()/2+52 then
        n:SetPoint("BOTTOM",hud,"TOP",0,6)
    elseif popup:IsShown() then
        local opensLeft=x and x+hud:GetWidth()/2+width+4>UIParent:GetWidth()
        n:SetPoint(opensLeft and "TOPLEFT" or "TOPRIGHT",hud,opensLeft and "BOTTOMLEFT" or "BOTTOMRIGHT",0,-6)
    else
        n:SetPoint("TOP",hud,"BOTTOM",0,-6)
    end
end

local function close()
    popup:Hide()
    choosingMode=nil
    if hud.notice:IsShown() then positionNotice() end
end

local function blocked()
    if InCombatLockdown() then return "战斗中，脱战后可切换" end
    if state.busy then return "正在换装，请稍候" end
end

local function choose(row)
    -- Both target selection and the live equipment may change while clicking.
    if not row.entry or row.entry.key~=row.pressed or not G.IsModuleEnabled("scenarios") then return end
    row.pressed=nil
    if choosingMode then
        local auto=row.entry.key=="auto"
        close()
        S.SetAutomatic(auto)
    elseif not blocked() and not row.entry.active then
        local key=row.entry.key
        close()
        S.SelectOutfit(key)
    end
end

local function makeRow(n)
    local b=CreateFrame("Button",nil,popup)
    b:SetSize(width-12,29)
    b:SetPoint("TOPLEFT",6,-51-(n-1)*30)
    local bg=b:CreateTexture(nil,"BACKGROUND")
    local hover=b:CreateTexture(nil,"HIGHLIGHT")
    bg:SetAllPoints()
    hover:SetAllPoints()
    UI.RegisterSurface(b,"listRow",{bgTex=bg,hoverTex=hover,alternate=n%2==0})
    b.active=b:CreateTexture(nil,"BORDER")
    b.active:SetAllPoints()
    UI.PaintAccent(b.active,0.20)
    b.icon=icon(b,5,4,21)
    b.label=label(b,33,8,140,12)
    b.detail=label(b,175,9,53,11,"RIGHT")
    UI.RegisterTitle(b.detail,true)
    b:SetScript("OnMouseDown",function(self) self.pressed=self.entry and self.entry.key end)
    b:SetScript("OnClick",choose)
    return b
end

local function duration(seconds)
    if not seconds then return "生效中" end
    local mins=math.ceil(seconds/60)
    if mins>=1440 then return ("%d天%d小时"):format(math.floor(mins/1440),math.floor(mins/60)%24) end
    if mins>=60 then return ("%d小时%d分"):format(math.floor(mins/60),mins%60) end
    return mins.."分钟"
end

local function speedDetails()
    local r=S.RideStatus(state.rideTags)
    local lines=popup.speedLines
    lines[1]:SetText(("加成 +%d%%  ·  小马 %d%%  ·  千金马 %d%%"):format(r.bonus,r.normal,r.fast))
    lines[2]:SetText(r.missing>0 and ("还可 +%d%%  ·  %s"):format(r.missing,r.need) or "装备加成已达本区上限")
    local gift=r.unknown and "未知" or r.gift and duration(r.remaining) or "未生效"
    lines[3]:SetText("飞奔的礼物 "..gift..(r.justice>0 and " · 正义追击 "..r.justice.."%" or ""))
    local check=r.unknown and "增益待核实" or not r.actual and "移动后校验"
        or r.mismatch and "与理论值不同" or "与理论值相符"
    lines[4]:SetText((r.actual and ("实测 %.1f%%"):format(r.actual) or "暂无实测").."  ·  "..check)
end

local function speedTick(self,elapsed)
    self.sampleAge=(self.sampleAge or 0)+elapsed
    if self.sampleAge<0.2 then return end
    self.detailAge=(self.detailAge or 0)+self.sampleAge
    self.sampleAge=0
    local actual=S.RideSpeed()
    local text=actual and ("%.1f%%"):format(actual) or "移速未测"
    if self.lastSpeed~=text then self.speed:SetText(text); self.lastSpeed=text end
    if self.detailAge>=1 and popup:IsShown() and not choosingMode then
        self.detailAge=0
        speedDetails()
    end
end

local function render()
    local entries=state.entries
    if choosingMode then
        entries={
            {key="auto",name="自动切换",active=state.auto,icon="Interface\\Icons\\Spell_Nature_TimeStop"},
            {key="manual",name="手动切换",active=not state.auto,icon="Interface\\Icons\\INV_Gauntlets_04"},
        }
    end
    local pages=math.max(1,math.ceil(#entries/perPage))
    page=math.max(1,math.min(page,pages))
    local first=(page-1)*perPage
    local message=not choosingMode and blocked()
    popup.title:SetText(choosingMode and "切换方式" or "配装方案")
    popup.current:SetText(state.scene.." · "..state.name)
    popup.count:SetText(pages>1 and page.." / "..pages or "")
    popup.prev:SetShown(pages>1)
    popup.next:SetShown(pages>1)
    popup.prev:SetEnabled(page>1)
    popup.next:SetEnabled(page<pages)
    for n,row in ipairs(popup.rows) do
        local entry=entries[first+n]
        row.entry=entry
        row:SetShown(entry~=nil)
        if entry then
            row.active:SetShown(entry.active==true)
            row.label:SetText(entry.name)
            row.icon:SetTexture(entry.icon or defaultIcon)
            row.detail:SetText(entry.active and "当前" or entry.detail or "")
            row:SetAlpha(message and 0.65 or 1)
        end
    end
    popup.hint:SetText(choosingMode and "点击选择切换方式" or message or
        (#entries==0 and "点击图标，保存并启用方案" or "点击切换方案，点击图标打开配装"))
    popup.help:SetShown(not choosingMode)
    popup.hint:ClearAllPoints()
    popup.hint:SetPoint("BOTTOMLEFT",10,choosingMode and 8 or 25)
    local listHeight=30*math.min(perPage,#entries-first)
    local showRide=not choosingMode and state.rideTags~=nil
    for i,line in ipairs(popup.speedLines) do
        line:SetShown(showRide)
        if showRide then
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT",10,-55-listHeight-(i-1)*17)
        end
    end
    if showRide then speedDetails() end
    popup:SetSize(width,(choosingMode and 79 or 96)+listHeight+(showRide and 72 or 0))
    -- The two hit rectangles touch. Flip at the right edge and clamp vertically.
    local x=hud:GetCenter()
    popup:ClearAllPoints()
    if x and x+hud:GetWidth()/2+width+4>UIParent:GetWidth() then
        popup:SetPoint("TOPRIGHT",hud,"TOPLEFT",0,0)
    else
        popup:SetPoint("TOPLEFT",hud,"TOPRIGHT",0,0)
    end
end

local function turn(delta)
    if choosingMode then return end
    page=page+delta
    render()
end

local function displayScene()
    local riding=state.rideTags~=nil
    if hud.lastScene~=state.scene or hud.riding~=riding then
        hud.lastScene=state.scene
        hud.scene:SetText(state.scene)
        local long=hud.scene.GetUnboundedStringWidth and (hud.scene:GetUnboundedStringWidth() or 0)>80
        hud:SetSize(86,(long and 77 or 61)+(riding and 17 or 0))
    end
    if hud.riding~=riding then
        hud.riding=riding
        hud.speed:SetShown(riding)
        hud:SetScript("OnUpdate",riding and speedTick or nil)
        if riding then speedTick(hud,0.2) end
    end
    local texture=state.icon or defaultIcon
    if hud.lastIcon~=texture then hud.icon:SetTexture(texture); hud.lastIcon=texture end
end

local function clearTargetRefresh()
    if not hud.targetPending then return end
    hud.targetPending=nil
    hud:SetScript("OnUpdate",hud.riding and speedTick or nil)
end

local function refreshTarget()
    clearTargetRefresh()
    local scene,key,riding=state.scene,state.activeKey,hud.riding
    S.UpdateHUDScene(state,S.SceneContext())
    displayScene()
    if popup:IsShown() and (scene~=state.scene or key~=state.activeKey or riding~=hud.riding) then render() end
end

-- Target and boss frames can change together. Resolve only the final target
-- for this frame, then remove the callback or resume the riding speed display.
function S.RefreshCombatTarget()
    if not hud or not hud:IsShown() or not state or hud.targetPending then return end
    hud.targetPending=true
    hud:SetScript("OnUpdate",refreshTarget)
end

local function displayState(ctx)
    clearTargetRefresh()
    state=S.HUDState(ctx)
    displayScene()
    hud.icon:SetDesaturated(state.busy==true)
    hud.mode:SetText(state.auto and "自动" or "手动")
    hud.auto:SetShown(state.auto==true)
    hud.manual:SetShown(not state.auto)
end

-- Only verified, completed swaps reach this notice. It has no mouse region
-- and its fade runs only while shown, independently of ordinary HUD refreshes.
local function makeNotice()
    local n=CreateFrame("Frame",nil,hud)
    n:Hide()
    n:SetFrameStrata("DIALOG")
    surface(n)
    n:EnableMouse(false)
    n.icon=icon(n,7,7,30)
    n.title=UI.RegisterTitle(label(n,44,6,124,11),true)
    n.name=label(n,44,23,124,12)
    n:SetScript("OnUpdate",function(self,elapsed)
        self.age=self.age+elapsed
        if self.age>=2.5 then self:Hide()
        elseif self.age>1.8 then self:SetAlpha((2.5-self.age)/0.7) end
    end)
    return n
end

function S.ShowSwapNotice(plan,count)
    if not hud or not hud:IsShown() or not G.IsModuleEnabled("scenarios") then return end
    local n=hud.notice
    local outfit=plan.outfitKey and S.Saved(plan.outfitKey)
    local name=outfit and (outfit.label or outfit.name)
    if not name then
        name=plan.activeDefense and "主动防御" or plan.restore and "原先穿戴" or plan.mount and "骑速换装"
            or plan.resistance and S.Resistances[plan.resistance].name
            or plan.outfitKey and plan.outfitKey:match("^group:") and ("天赋 "..plan.outfitKey:sub(-1))
            or S.SceneLabel(plan.ctx)
    end
    local _,piece=next(plan.changes or {})
    n.icon:SetTexture(outfit and S.OutfitIcon(outfit) or piece and piece.icon or defaultIcon)
    n.title:SetText(("%s  ·  %d 件"):format(plan.restore and "已还原" or "已换装",count))
    n.name:SetText(name)
    local w=math.max(110,math.min(295,(n.name.GetUnboundedStringWidth and n.name:GetUnboundedStringWidth() or 130)+4))
    n.name:SetWidth(w)
    n:SetSize(w+53,44)
    positionNotice()
    n.age=0
    n:SetAlpha(1)
    n:Show()
end

local function open(mode)
    if dragging then return end
    if mode and choosingMode then return close() end
    if not mode and popup:IsShown() then return end
    hideHint()
    choosingMode,page=mode,1
    popup.away=0
    displayState()
    render()
    popup:Show()
    if hud.notice:IsShown() then positionNotice() end
end

local function pager(x,text,delta)
    local b=UI.MakeButton(popup,23,21,text)
    b:SetPoint("TOPRIGHT",-x,-6)
    b:SetScript("OnClick",function() turn(delta) end)
    return b
end

local function makePopup()
    popup=CreateFrame("Frame",nil,hud)
    hud.popup=popup
    popup:Hide()
    popup:SetFrameStrata("DIALOG")
    surface(popup)
    popup:EnableMouse(true)
    popup:EnableMouseWheel(true)
    popup:SetScript("OnMouseWheel",function(_,delta) turn(delta>0 and -1 or 1) end)
    -- Run only while open. IsMouseOver includes the area of child buttons.
    popup:SetScript("OnUpdate",function(self,elapsed)
        if self:IsMouseOver() or hud:IsMouseOver() then self.away=0; return end
        self.away=self.away+elapsed
        if self.away>0.25 then close() end
    end)
    popup.title=UI.RegisterTitle(label(popup,10,9,104,13))
    popup.current=label(popup,10,31,width-20,11)
    popup.count=label(popup,115,11,65,11,"RIGHT")
    popup.prev,popup.next=pager(34,"<",-1),pager(7,">",1)
    popup.hint=UI.MakeLabel(popup,11,0.78,0.84,0.91)
    popup.help=UI.MakeLabel(popup,11,0.78,0.84,0.91)
    popup.help:SetPoint("BOTTOMLEFT",10,8)
    popup.help:SetText("左键拖动小方框，右键选择切换方式")
    popup.rows={}
    popup.speedLines={}
    for i=1,4 do popup.speedLines[i]=label(popup,10,0,width-20,11) end
    for n=1,perPage do popup.rows[n]=makeRow(n) end
end

-- Small native shapes stay sharp at UI scale and use the active skin accent.
local function glyph(parent,rects)
    for _,r in ipairs(rects) do
        local t=UI.Crisp(parent:CreateTexture(nil,"OVERLAY"))
        t:SetPoint("TOPLEFT",r[1],-r[2])
        t:SetSize(r[3] or 2,r[4] or 2)
        UI.PaintAccent(t,1)
    end
end

local function makeControls()
    local b=UI.MakeButton(hud,18,18,"")
    hud.grip=b
    b:SetPoint("TOPLEFT",4,-4)
    glyph(b,{{5,4},{11,4},{5,8},{11,8},{5,12},{11,12}})
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("RightButtonUp")
    b:SetScript("OnClick",function() open(true) end)
    b:SetScript("OnDragStart",function()
        hideHint()
        close()
        dragging=true
        hud:StartMoving()
    end)
    b:SetScript("OnDragStop",stopDrag)
    b:HookScript("OnEnter",function(self)
        if dragging or popup:IsShown() then return end
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("场景配装")
        GameTooltip:AddLine("左键拖动位置，右键选择自动或手动切换。",0.86,0.9,1,true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave",hideHint)
    -- Parallel arrows (automatic) and a mouse (manual), with an explicit caption.
    local function badge(rects)
        local f=CreateFrame("Frame",nil,hud)
        f:SetSize(18,18)
        f:SetPoint("TOPLEFT",24,-4)
        glyph(f,rects)
        return f
    end
    hud.auto=badge({{2,5,13},{11,3},{11,7},{3,11,13},{5,9},{5,13}})
    hud.manual=badge({{6,2,6},{4,4,2,10},{12,4,2,10},{6,14,6},{6,8,6,1},{8,3,2,5}})
    hud.mode=UI.RegisterTitle(label(hud,4,26,38,11,"CENTER"),true)
end

local function build()
    hud=CreateFrame("Button","AllSetSceneHUD",UIParent)
    hud:Hide()
    hud:SetFrameStrata("MEDIUM")
    hud:SetSize(86,61)
    hud:SetMovable(true)
    surface(hud)
    hud.icon=icon(hud,45,4,36)
    hud.scene=label(hud,3,43,80,12,"CENTER")
    hud.speed=UI.MakeLabel(hud,12)
    hud.speed:SetPoint("BOTTOM",hud,"BOTTOM",0,5)
    UI.RegisterTitle(hud.speed,true)
    hud.scene:SetWordWrap(true)
    if hud.scene.SetMaxLines then hud.scene:SetMaxLines(2) end
    makePopup()
    makeControls()
    hud.notice=makeNotice()
    hud:SetScript("OnEnter",function() open(false) end)
    hud:SetScript("OnClick",function()
        close()
        S.OpenPanel()
    end)
    hud:SetScript("OnHide",function()
        clearTargetRefresh()
        hud.notice:Hide()
        hideHint()
        stopDrag()
        close()
    end)
    hud:SetScript("OnEvent",function(_,event)
        if event=="UI_SCALE_CHANGED" or event=="DISPLAY_SIZE_CHANGED" then place() end
        if popup:IsShown() then S.RefreshHUD() end
    end)
end

function S.RefreshHUD(ctx)
    if not G.IsModuleEnabled("scenarios") then
        if hud then hud:UnregisterAllEvents(); hud:Hide() end
        return
    end
    if not hud then build() end
    displayState(ctx)
    if not hud:IsShown() then
        place()
        hud:RegisterEvent("PLAYER_REGEN_DISABLED")
        hud:RegisterEvent("PLAYER_REGEN_ENABLED")
        hud:RegisterEvent("UI_SCALE_CHANGED")
        hud:RegisterEvent("DISPLAY_SIZE_CHANGED")
        hud:Show()
    end
    if popup:IsShown() then render() end
end
