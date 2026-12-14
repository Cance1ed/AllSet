local UI, S = AllSetCore.UI, AllSetCore.Scenarios
local editor
local columns,rows = 10,6
local pageSize = columns*rows
local questionIcon=134400

-- Same source as the Forever character window. Keep the provider's order,
-- duplicates, texture paths and file IDs, and never edit GearManagerPopupFrame.
local function equipmentProvider()
    if not (CreateAndInitFromMixin and IconDataProviderMixin and IconDataProviderExtraType
        and IconDataProviderExtraType.Equipment) then return end
    local ok,provider=pcall(CreateAndInitFromMixin,IconDataProviderMixin,IconDataProviderExtraType.Equipment)
    if ok and provider then return provider end
end
local function release(e)
    local provider=e.provider
    e.provider=nil
    if provider then provider:Release() end
end
-- Clients without the native picker can still edit previously saved outfits.
local function fallbackIcons(opts)
    local icons, seen = {}, {}
    local function add(icon)
        if type(icon) == "string" then
            icon = tonumber(icon) or icon
            if type(icon) == "string" and not icon:match("^[%w_./\\%-]+$") then return end
        end
        if type(icon) ~= "string" and not (type(icon) == "number" and icon > 0 and icon <= 2147483647 and icon%1 == 0) then return end
        if not seen[icon] then icons[#icons+1], seen[icon] = icon, true end
    end
    add(opts.icon)
    for _,icon in ipairs(opts.icons or {}) do add(icon) end
    return icons
end

local function build(parent)
    local e = CreateFrame("Frame",nil,parent)
    e:Hide()
    e:EnableMouse(true)
    local shade = e:CreateTexture(nil,"BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0,0,0,0.52)
    local card = UI.MakeGlassCard(e,1)
    card:SetSize(430,480)
    card:SetPoint("CENTER")
    UI.RegisterSurface(card,"compact",{usePop=true,alpha=1})
    UI.AddTopWash(card,65,0.13)

    local function label(x,y,w,size,text)
        local t=UI.MakeLabel(card,size)
        t:SetPoint("TOPLEFT",x,-y)
        t:SetWidth(w)
        t:SetJustifyH("LEFT")
        t:SetText(text or "")
        return t
    end
    local function button(x,y,w,text,kind,fn)
        local b=UI.MakeButton(card,w,26,text,kind)
        if y then b:SetPoint("TOPLEFT",x,-y) else b:SetPoint("BOTTOMLEFT",x,13) end
        b:SetScript("OnClick",fn)
        return b
    end
    e.title=UI.MakeSectionTitle(card,18,-19,"保存方案")
    e.title:SetWidth(275)
    e.title:SetWordWrap(false)
    e.title:SetJustifyH("LEFT")
    local toggle=CreateFrame("Button",nil,card)
    toggle:SetPoint("TOPRIGHT",-18,-14); toggle:SetSize(80,22)
    local enableLabel=label(355,19,58,12,"启用方案")
    e.switch=UI.MakeCheck(toggle,17,function(_,enabled) e.enabled=enabled; e:resetStatus() end)
    e.switch:SetPoint("LEFT")
    toggle:SetScript("OnClick",function() e.switch:Toggle() end)
    e.hint=label(18,45,394,11)
    e.hint:SetHeight(32)
    e.hint:SetJustifyV("TOP")
    e.hint:SetTextColor(0.73,0.81,0.90)
    local preview=UI.MakeIconBox(card,40)
    preview:SetPoint("TOPLEFT",18,-81)
    e.name=UI.MakeGlassInput(card,"方案名称，最多 24 个字")
    e.name:SetPoint("TOPLEFT",70,-88)
    e.name:SetWidth(342)
    e.name:SetMaxLetters(24)

    local follow=label(18,135,394,11,"图标跟随角色装备管理，可在 C 键角色界面中修改。")
    local caption=label(18,143,150,12,"装备管理图标")
    e.custom=UI.MakeGlassInput(card,"图标文件 ID")
    e.custom:SetPoint("TOPLEFT",169,-136)
    e.custom:SetWidth(112)
    e.custom:SetNumeric(true)
    e.custom:SetMaxLetters(10)
    local page=label(315,143,70,11)
    page:SetJustifyH("CENTER")
    local grid,prev,nextPage = {}
    local highlight=card:CreateTexture(nil,"BACKGROUND",nil,3)
    UI.PaintAccent(highlight)
    local slider=CreateFrame("Slider",nil,card)
    slider:SetPoint("TOPLEFT",399,-174)
    slider:SetSize(14,222)
    slider:SetOrientation("VERTICAL")
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    local track=slider:CreateTexture(nil,"BACKGROUND")
    track:SetPoint("TOP",0,0); track:SetPoint("BOTTOM",0,0); track:SetWidth(4)
    track:SetColorTexture(0.44,0.54,0.65,0.28)
    local thumb=slider:CreateTexture(nil,"ARTWORK")
    thumb:SetSize(9,22)
    UI.PaintAccent(thumb)
    slider:SetThumbTexture(thumb)
    local status=UI.MakeLabel(card,11)
    status:SetSize(394,28)
    status:SetPoint("BOTTOMLEFT",18,51)
    status:SetJustifyH("LEFT")
    status:SetTextColor(1,0.76,0.43)
    status:SetJustifyV("TOP")
    function e:resetStatus()
        self.deleting=false
        self.confirm:Hide()
        self.remove.label:SetText("删除方案")
        self.save:SetEnabled(true)
        status:SetText("")
    end

    local function markSelected()
        highlight:Hide()
        highlight:ClearAllPoints()
        local selected=e.custom:GetText()=="" and e.pickIndex
        for _,b in ipairs(grid) do
            if b.icon and (selected and selected==b.index or not selected and b.icon==e.icon) then
                highlight:SetPoint("TOPLEFT",b,"TOPLEFT",-2,2)
                highlight:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",2,-2)
                highlight:Show()
                return
            end
        end
    end
    local function draw(n)
        if e.bound then return end
        local count=math.max(1,math.ceil(e.total/pageSize))
        e.page=math.max(1,math.min(math.floor(n),count))
        slider:SetValue(e.page)
        prev:SetEnabled(e.page>1)
        nextPage:SetEnabled(e.page<count)
        page:SetText(("%d / %d"):format(e.page,count))
        for i,b in ipairs(grid) do
            local index=(e.page-1)*pageSize+i
            b.index=index
            b.icon=nil
            if index<=e.total then
                if e.provider then b.icon=e.provider:GetIconByIndex(index)
                else b.icon=e.icons[index] end
            end
            b:SetShown(b.icon~=nil)
            if b.icon then b.tex:SetTexture(b.icon) end
        end
        markSelected()
    end
    local filters={}
    local function loadIcons(kind)
        local p=e.provider
        if p then
            if p.SetIconTypes and IconDataProviderIconType then
                p:SetIconTypes(kind and {IconDataProviderIconType[kind]} or nil)
            end
            e.total=p:GetNumIcons()
            e.pickIndex=p.GetIndexOfIcon and p:GetIndexOfIcon(e.picked)
        else
            e.total=#e.icons
        end
        for _,b in ipairs(filters) do b:SetKind(b.kindKey==kind and "primary" or "subtle") end
        e.page=math.ceil((e.pickIndex or 1)/pageSize)
        e.settingRange=true
        slider:SetMinMaxValues(1,math.max(2,math.ceil(e.total/pageSize)))
        e.settingRange=nil
        slider:SetShown(e.total>pageSize)
        draw(e.page)
    end
    for i,def in ipairs({{"全部"},{"物品","Item"},{"法术","Spell"}}) do
        local key=def[2]
        local b=button(18+(i-1)*50,136,46,def[1],"subtle",function() loadIcons(key) end)
        b.kindKey=key
        filters[i]=b
    end
    local function updateIcon()
        if e.bound then
            e.icon=e.opts.icon
            preview.tex:SetTexture(e.icon)
            e:resetStatus()
            return
        end
        local text=e.custom:GetText()
        local icon=e.picked
        if text~="" then
            icon=tonumber(text)
            if not text:match("^%d+$") or not icon or icon<1 or icon>2147483647 then icon=nil end
        end
        if preview.tex:SetTexture(icon)==false then icon=nil end
        e.icon=icon
        e:resetStatus()
        if not icon then status:SetText("请输入有效的图标文件 ID，或从上方选择图标。") end
        markSelected()
    end
    prev=button(288,136,26,"<","subtle",function() draw(e.page-1) end)
    nextPage=button(386,136,26,">","subtle",function() draw(e.page+1) end)
    slider:SetScript("OnValueChanged",function(_,value)
        local n=math.floor(value+0.5)
        if e.opts and not e.opening and not e.settingRange and e.page~=n then draw(n) end
    end)
    e:EnableMouseWheel(true)
    e:SetScript("OnMouseWheel",function(_,d) draw(e.page+(d>0 and -1 or 1)) end)
    for i=1,pageSize do
        local b=UI.MakeIconBox(card,32)
        grid[i]=b
        b:SetPoint("TOPLEFT",18+38*((i-1)%columns),-174-38*math.floor((i-1)/columns))
        local hover=b:CreateTexture(nil,"HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1,1,1,0.22)
        b:SetScript("OnClick",function(self)
            e.picked,e.pickIndex=self.icon,self.index
            e.custom:ClearFocus()
            if e.custom:GetText()~="" then e.custom:SetText("") else updateIcon() end
        end)
    end

    local function close() e:Hide() end
    local function save()
        if not e.opts or e.deleting then return end
        local name=e.name:GetText():gsub("　"," "):match("^%s*(.-)%s*$")
        if name=="" then return status:SetText("请填写方案名称。") end
        if name:find("[|%c]") then return status:SetText("方案名称不能包含竖线或控制字符。") end
        if not e.bound and not e.icon then return updateIcon() end
        local ok,err=e.opts.onSave(name,e.icon,e.enabled)
        if ok then close() else status:SetText(err or "保存失败，请重试。") end
    end
    for _,input in ipairs({e.name,e.custom}) do
        input:SetScript("OnEscapePressed",close)
        input:SetScript("OnEnterPressed",save)
        input:SetScript("OnTextChanged",function(self)
            self._placeholder:SetShown(self:GetText()=="")
            if e.opening then return end
            if self==e.custom and e.opts then updateIcon() else e:resetStatus() end
        end)
    end
    local rule=UI.MakeGlowRule(card,150)
    rule:SetPoint("BOTTOMLEFT",18,50)
    rule:SetPoint("BOTTOMRIGHT",-18,50)
    e.remove=button(18,nil,84,"删除方案","danger",function(self)
        if e.deleting then return e:resetStatus() end
        e.deleting=true
        self.label:SetText("保留方案")
        e.confirm:Show()
        e.save:SetEnabled(false)
        status:SetText("删除此方案无法撤销。当前穿戴不会改变。")
    end)
    e.confirm=button(110,nil,86,"确认删除","danger",function()
        if not e.deleting or not e.opts or not e.opts.onDelete then return end
        e:resetStatus()
        local ok,err=e.opts.onDelete()
        if ok then close() else status:SetText(err or "删除失败，请重试。") end
    end)
    button(230,nil,84,"取消","subtle",close)
    e.save=button(324,nil,88,"保存","primary",save)
    e:SetScript("OnHide",function()
        e.opts=nil
        release(e)
        e.name:ClearFocus()
        e.custom:ClearFocus()
        e:Hide() -- A parent page hiding must also dismiss the modal on the next visit.
    end)
    function e:open(opts)
        self.opening=true
        release(self)
        self.opts,self.enabled=opts,opts.talent or opts.enabled==true
        toggle:SetShown(not opts.talent)
        enableLabel:SetShown(not opts.talent)
        self.switch:SetShown(not opts.talent)
        self.title:SetText(opts.title or "保存方案")
        self.save.label:SetText(opts.saveText or "保存")
        self.hint:SetText(opts.hint or "启用后，可在悬浮图标上选择这套配装。")
        self.bound=opts.bound==true
        card:SetHeight(self.bound and 240 or 480)
        follow:SetShown(self.bound)
        for _,w in ipairs({self.custom,page,prev,nextPage}) do w:SetShown(not self.bound) end
        self.icons,self.page,self.pickIndex,self.total=nil,1,nil,0
        self.picked=tonumber(opts.icon) or opts.icon or questionIcon
        if self.bound then
            highlight:Hide()
            slider:Hide()
            for _,b in ipairs(grid) do b:Hide() end
        else
            self.provider=equipmentProvider()
            if not self.provider then self.icons=fallbackIcons(opts) end
            caption:SetText(self.provider and "装备管理图标" or "原生图库暂不可用")
        end
        local canFilter=self.provider and self.provider.SetIconTypes and IconDataProviderIconType~=nil
        caption:SetShown(not self.bound and not canFilter)
        for _,b in ipairs(filters) do b:SetShown(not not canFilter) end
        self.remove:SetShown(type(opts.onDelete)=="function")
        self.switch:SetChecked(self.enabled)
        self.name:SetText(opts.name or "")
        self.custom:SetText("")
        if not self.bound then loadIcons() end
        self.opening=nil
        updateIcon()
        self:Show()
        self.name:SetFocus()
        self.name:HighlightText()
    end
    return e
end

function S.CloseOutfitEditor()
    if editor then editor:Hide() end
end

function S.EditOutfit(parent,opts)
    UI.HideDropdown()
    if not editor then editor=build(parent) end
    editor:SetParent(parent)
    editor:SetFrameStrata("DIALOG")
    editor:ClearAllPoints()
    editor:SetAllPoints(parent)
    editor:open(opts)
end
