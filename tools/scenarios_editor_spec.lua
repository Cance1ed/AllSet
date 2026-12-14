-- Lua 5.1. Exercise dialog callbacks using the same edit-box and button events as the client.
local UI, S, buttons, boxes, icons = {}, {}, {}, {}, {}
AllSetCore = { UI=UI, Scenarios=S }
local mt,slider = {}
mt.__index = mt
function CreateFrame(kind,_,parent)
    local w = setmetatable({scripts={},children={},shown=true}, mt)
    if kind=="Slider" then slider=w end
    if parent then table.insert(parent.children,w) end
    return w
end
function mt:CreateTexture() return CreateFrame() end
function mt:SetScript(k,fn) self.scripts[k]=fn end
function mt:fire(k,...) if self.scripts[k] then self.scripts[k](self,...) end end
function mt:SetText(s) self.text=s; self:fire("OnTextChanged",false) end
function mt:GetText() return self.text end
function mt:SetTexture(icon) self.icon=icon; return icon~=77777 end
function mt:SetChecked(value) self.checked=value end
function mt:SetValue(value)
    if self.value==value then return end
    self.value=value; self:fire("OnValueChanged",value)
end
function mt:SetMinMaxValues(a,b) self.min=a; self.max=b end
function mt:SetShown(value) self.shown=value end
function mt:Show() self:SetShown(true) end
function mt:Hide()
    if not self.shown then return end
    self.shown=false
    self:fire("OnHide")
    for _,child in ipairs(self.children) do child:fire("OnHide") end
end
function mt:click() assert(self.shown); self:fire("OnClick") end
local function noop() end
mt.SetOrientation,mt.SetThumbTexture,mt.SetValueStep,mt.SetObeyStepOnDrag=noop,noop,noop,noop
for method in ("SetPoint SetAllPoints SetSize SetWidth SetHeight SetFrameStrata SetFrameLevel EnableMouse EnableMouseWheel SetColorTexture SetJustifyH SetJustifyV SetWordWrap SetTextColor ClearAllPoints SetMaxLetters SetNumeric SetFocus ClearFocus HighlightText SetEnabled SetKind SetParent"):gmatch("%S+") do mt[method]=noop end
local function make() return CreateFrame() end
UI.MakeGlassCard, UI.MakeSectionTitle, UI.MakeGlowRule, UI.MakeLabel = make, make, make, make
UI.PaintAccent, UI.AddTopWash, UI.RegisterSurface, UI.HideDropdown = noop, noop, noop, noop
function UI.MakeButton(_,_,_,text)
    local b=CreateFrame()
    b.label=CreateFrame()
    buttons[text]=b
    return b
end
function UI.MakeGlassInput()
    local b=CreateFrame()
    b._placeholder=CreateFrame()
    boxes[#boxes+1]=b
    return b
end
local switch
function UI.MakeCheck(_,_,fn)
    switch=CreateFrame()
    switch:SetScript("OnClick",function(self) self.checked=not self.checked; fn(self,self.checked) end)
    return switch
end
function UI.MakeIconBox()
    local icon=CreateFrame()
    icon.tex=CreateFrame()
    icons[#icons+1]=icon
    return icon
end
dofile("AllSet_Scenarios/OutfitEditor.lua")
local page, saves, result = CreateFrame(),0
local opts={name="野外",icon=123,icons={123,456},onSave=function(...)
    saves=saves+1
    result={...}
    return true
end}
S.EditOutfit(page,opts)
boxes[1]:SetText("  沙漠骑乘  ")
switch:click()
local found
for _,b in ipairs(icons) do
    if b.tex.icon==456 then found=b end
end
assert(found,"equipment icon must be selectable")
found:click()
buttons["保存"]:click()
assert(saves==1 and result[1]=="沙漠骑乘" and result[2]==456 and result[3]==true)

-- Unsafe markup or missing textures must never reach the callback.
S.EditOutfit(page,opts)
for _,name in ipairs({" ", "　", "|T123|t", "野外\n骑乘"}) do
    boxes[1]:SetText(name)
    buttons["保存"]:click()
    assert(saves==1)
end
boxes[1]:SetText("野外")
for _,text in ipairs({"0","-3","4294967296","1e3","77777"}) do
    boxes[2]:SetText(text)
    boxes[2]:fire("OnEnterPressed")
    assert(saves==1)
end
boxes[2]:SetText("134010")
boxes[2]:fire("OnEnterPressed")
assert(saves==2 and result[2]==134010 and result[3]==false)

-- Delete needs a separate action. Closing the page resets both pending actions.
local deleted=0
opts.onDelete=function() deleted=deleted+1; return true end
S.EditOutfit(page,opts)
assert(not buttons["确认删除"].shown)
buttons["删除方案"]:click()
boxes[1]:fire("OnEnterPressed")
assert(deleted==0 and buttons["确认删除"].shown and saves==2)
page:Hide()
page:Show()
assert(not page.children[1].shown)
S.EditOutfit(page,opts)
assert(not buttons["确认删除"].shown)
buttons["删除方案"]:click()
buttons["确认删除"]:click()
assert(deleted==1 and not page.children[1].shown)
opts.onDelete=nil
opts.onSave=function() return false,"名称重复" end
S.EditOutfit(page,opts)
assert(not buttons["删除方案"].shown)
buttons["保存"]:click()
assert(page.children[1].shown)
boxes[1]:fire("OnEscapePressed")
assert(not page.children[1].shown)

-- The last gear icon remains available even with more than one page of choices.
opts.enabled=false
opts.icon="Interface\\Icons\\INV_Misc_Book_09"
opts.icons={}
for i=1,78 do opts.icons[i]=1000+i end
opts.onSave=function(_,icon,enabled) result={icon,enabled}; return true end
S.EditOutfit(page,opts)
assert(icons[1].tex.icon==opts.icon)
buttons[">"]:click()
for _,b in ipairs(icons) do
    if b.shown and b.tex.icon==1078 then b:click(); break end
end
buttons["保存"]:click()
assert(result[1]==1078 and result[2]==false)

-- Use a genuine provider-shaped API, including duplicate IDs and paths. The
-- shown order, not a separate preset list, must match the equipment picker's.
local opens,releases,reads=0,0,0
IconDataProviderMixin={}
IconDataProviderExtraType={Equipment=3}
IconDataProviderIconType={Spell=1,Item=2}
local question="INTERFACE\\ICONS\\INV_MISC_QUESTIONMARK"
local function iconAt(i)
    if i==1 then return question end
    if i==2 or i==3 then return 424242 end
    if i==144 then return "INTERFACE\\ICONS\\SPELL_FROST_FROSTBOLT02" end
    return i+20000
end
function CreateAndInitFromMixin(mixin,kind)
    assert(mixin==IconDataProviderMixin and kind==3)
    opens=opens+1
    return {
        SetIconTypes=function(self,types)self.filter=types and types[1] end,
        GetNumIcons=function(self)return self.filter and 2 or 144 end,
        GetIconByIndex=function(self,i)
            assert(not self.released and i>=1 and i<=144)
            if self.filter and i==2 then return self.filter==1 and 8181 or 8282 end
            reads=reads+1;return iconAt(i)
        end,
        GetIndexOfIcon=function(_,icon)if icon==iconAt(144) then return 144 elseif icon==134400 then return 1 end end,
        Release=function(self)assert(not self.released);self.released=true;releases=releases+1 end,
    }
end
opts.icon=134400
S.EditOutfit(page,opts)
assert(opens==1 and icons[2].tex.icon==question and icons[3].tex.icon==424242 and icons[4].tex.icon==424242)
assert(reads==#icons-1,"only render visible icons once")
assert(buttons["物品"] and buttons["法术"] and buttons["全部"])
buttons["物品"]:click()
assert(icons[3].tex.icon==8282 and not icons[4].shown and icons[1].tex.icon==134400)
buttons["法术"]:click()
assert(icons[3].tex.icon==8181)
buttons["全部"]:click()
assert(icons[3].tex.icon==424242 and icons[4].shown)
assert(slider.shown and slider.min==1 and slider.max==3)
slider:SetValue(2)
assert(icons[2].tex.icon==iconAt(61))
page.children[1]:fire("OnMouseWheel",1)
assert(icons[2].tex.icon==question and slider.value==1)
local function chooseLast()
    for i=2,#icons do
        if icons[i].shown and icons[i].tex.icon==iconAt(144) then icons[i]:click();return true end
    end
end
for i=1,math.ceil(144/(#icons-1))-1 do buttons[">"]:click() end
assert(chooseLast())
buttons["保存"]:click()
assert(result[1]==iconAt(144) and releases==1)
opts.icon=result[1]
S.EditOutfit(page,opts)
assert(chooseLast(),"reopen at the saved icon")
page:Hide();page:Show()
assert(releases==2)
opts.bound=true
opts.icon=8142
S.EditOutfit(page,opts)
assert(opens==2 and not boxes[2].shown and icons[1].tex.icon==8142 and not buttons["全部"].shown)
assert(not icons[2].shown)
buttons["保存"]:click()
assert(result[1]==8142 and releases==2)
opts.bound=false
S.EditOutfit(page,opts)
assert(boxes[2].shown and icons[2].shown and opens==3)
S.CloseOutfitEditor()
assert(releases==3)
print("scenarios_editor_spec passed")
