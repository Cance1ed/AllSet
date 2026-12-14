-- Public dialog behavior with WoW frame, visibility, and click events.
local UI,S,buttons,labels,check={}, {}, {}, {}
AllSetCore={UI=UI,Scenarios=S}
UIParent,UISpecialFrames={},{}
local methods={}
function CreateFrame(_,name,parent)
    local f=setmetatable({scripts={},visible=true,parent=parent},{__index=methods})
    if name then _G[name]=f end
    return f
end
local function noop() end
for key in ("SetPoint SetHeight SetWidth SetSize SetFrameStrata SetToplevel SetClampedToScreen EnableMouse SetTextColor SetJustifyH SetWordWrap SetAllPoints"):gmatch("%S+") do methods[key]=noop end
function methods:CreateTexture() return CreateFrame() end
function methods:SetText(s) self.text=s end
function methods:SetScript(k,fn) self.scripts[k]=fn end
function methods:click() self.scripts.OnClick(self) end
function methods:Show() self.visible=true end
function methods:IsShown() return self.visible end
function methods:Hide()
    if not self.visible then return end
    self.visible=false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetChecked(v) self.checked=v end
function methods:Toggle() self.checked=not self.checked; self.change(self,self.checked) end
function UI.MakeCheck(_,_,fn)
    check=CreateFrame()
    check.change=fn
    return check
end
function UI.MakeButton(_,_,_,text)
    buttons[text]=CreateFrame()
    return buttons[text]
end
function UI.MakeLabel()
    local label=CreateFrame()
    labels[#labels+1]=label
    return label
end
UI.MakeSectionTitle,UI.MakeGlowRule=UI.MakeLabel,UI.MakeLabel
UI.AddBorder,UI.RegisterSurface,UI.AddTopWash=noop,noop,noop
dofile("AllSet_Scenarios/FollowupDialog.lua")
local accepted,cancelled={},0
local opts={scene="亡灵",group="次要天赋",count=5,lines={"主手 · 银色复仇者","头部 · 一","肩部 · 二"},
    onAccept=function(remember) accepted[#accepted+1]=remember end,
    onCancel=function() cancelled=cancelled+1 end}
S.HideFollowup()
S.ShowFollowup(opts)
local frame=_G[UISpecialFrames[1]]
assert(frame.parent==UIParent and frame.visible and check.checked==false)
buttons["换上特攻装"]:click()
assert(not frame.visible and cancelled==0 and #accepted==1 and accepted[1]==false)
S.ShowFollowup(opts)
check:Toggle()
buttons["换上特攻装"]:click()
assert(accepted[2]==true and cancelled==0)
S.ShowFollowup(opts)
assert(not check.checked)
check:Toggle()
buttons["保留天赋装"]:click()
assert(cancelled==1 and #accepted==2)
S.ShowFollowup(opts)
buttons["×"]:click()
assert(cancelled==2 and not frame.visible)
S.ShowFollowup(opts)
frame:Hide() -- Escape
assert(cancelled==3)
S.ShowFollowup(opts)
S.HideFollowup()
assert(cancelled==3 and #accepted==2 and not frame.visible)
opts.lines={"饰品 · 更新"}
S.ShowFollowup(opts)
S.ShowFollowup(opts)
assert(#UISpecialFrames==1 and frame.visible and cancelled==3)
local texts={}
for _,obj in ipairs(labels) do texts[#texts+1]=obj.text end
local page=table.concat(texts)
assert(page:find("亡灵") and page:find("次要天赋") and page:find("5 件") and page:find("饰品 · 更新") and not page:find("肩部"))
print("scenarios_dialog_spec passed")
