-- The main window may be closed when a talent set finishes equipping.
local UI,S=AllSetCore.UI,AllSetCore.Scenarios
local dialog,request,remember

function S.HideFollowup()
    request=nil
    if dialog then dialog:Hide() end
end

local function build()
    local f=CreateFrame("Frame","AllSetSceneFollowup",UIParent)
    f:Hide()
    f:SetSize(410,267)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER",UIParent,"CENTER",0,65)
    f:SetClampedToScreen(true)
    f:SetToplevel(true)
    f:EnableMouse(true)
    table.insert(UISpecialFrames,"AllSetSceneFollowup")
    f.bg=f:CreateTexture(nil,"BACKGROUND")
    f.bg:SetAllPoints()
    UI.AddBorder(f)
    UI.RegisterSurface(f,"compact",{usePop=true,alpha=1})
    UI.AddTopWash(f,62,0.14)
    UI.MakeSectionTitle(f,18,-18,"继续换上特攻装？")

    local function label(parent,x,y,w,size)
        local t=UI.MakeLabel(parent,size)
        t:SetPoint("TOPLEFT",x,-y)
        t:SetWidth(w)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        return t
    end
    local function cancel() f:Hide() end
    f:SetScript("OnHide",function(self)
        local prev=request
        request=nil
        if self:IsShown() then self:Hide() end
        if prev and prev.onCancel then prev.onCancel() end
    end)
    local close=UI.MakeButton(f,24,24,"×","subtle")
    close._isClose=true
    close:SetPoint("TOPRIGHT",-12,-12)
    close:SetScript("OnClick",cancel)
    f.summary=label(f,18,47,374,12)
    f.lines={}
    for i=1,3 do
        f.lines[i]=label(f,24,74+(i-1)*22,362,12)
        f.lines[i]:SetTextColor(0.76,0.84,0.94)
    end

    local rule=UI.MakeGlowRule(f,150)
    rule:SetPoint("BOTTOMLEFT",18,121)
    rule:SetPoint("BOTTOMRIGHT",-18,121)
    local row=CreateFrame("Button",nil,f)
    row:SetSize(374,22)
    row:SetPoint("BOTTOMLEFT",18,89)
    f.check=UI.MakeCheck(row,17,function(_,value) remember=value end)
    f.check:SetPoint("LEFT")
    label(row,24,4,330,12):SetText("以后不再提示")
    row:SetScript("OnClick",function() f.check:Toggle() end)
    local help=label(row,0,26,374,11)
    help:SetTextColor(0.73,0.81,0.90)
    help:SetText("勾选并点击「换上特攻装」后，当前角色才会自动继续换装。")

    local keep=UI.MakeButton(f,181,30,"保留天赋装","default")
    keep:SetPoint("BOTTOMLEFT",18,17)
    keep:SetScript("OnClick",cancel)
    local apply=UI.MakeButton(f,181,30,"换上特攻装","primary")
    apply:SetPoint("BOTTOMRIGHT",-18,17)
    apply:SetScript("OnClick",function()
        local prev,checked=request,remember
        S.HideFollowup()
        if prev and prev.onAccept then prev.onAccept(checked) end
    end)
    return f
end

function S.ShowFollowup(opts)
    S.HideFollowup()
    dialog=dialog or build()
    request,remember=opts,false
    dialog.check:SetChecked(false)
    local lines=opts.lines or {}
    dialog.summary:SetText(("已应用%s配装  ·  可替换 %d 件  ·  %s"):format(opts.group,opts.count,opts.scene))
    for i,t in ipairs(dialog.lines) do t:SetText(lines[i] or "") end
    dialog:SetSize(410,201+22*math.min(#lines,3))
    dialog:Show()
end
