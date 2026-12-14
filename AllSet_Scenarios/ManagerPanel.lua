-- One confirmation for an import, an overwrite, or detaching the binding.
-- The action rechecks the selected group and native set after the click.
local S,UI=AllSetCore.Scenarios,AllSetCore.UI
local dialog
function S.CloseTalentDialog()
    if dialog then dialog:Hide() end
end
local function build(parent)
    local d=CreateFrame("Frame",nil,parent)
    d:Hide()
    d:SetAllPoints(parent)
    d:SetFrameStrata("DIALOG")
    d:EnableMouse(true)
    local shade=d:CreateTexture(nil,"BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0,0,0,0.55)
    local card=UI.MakeGlassCard(d,1)
    card:SetSize(438,197)
    card:SetPoint("CENTER")
    UI.RegisterSurface(card,"compact",{usePop=true,alpha=1})
    UI.AddTopWash(card,64,0.14)
    d.title=UI.MakeSectionTitle(card,18,-18,"")
    d.icon=UI.MakeIconBox(card,40)
    d.icon:SetPoint("TOPLEFT",18,-52)
    d.desc=UI.MakeLabel(card,12,0.85,0.91,0.97)
    d.desc:SetPoint("TOPLEFT",70,-50)
    d.desc:SetSize(350,91)
    d.desc:SetJustifyH("LEFT"); d.desc:SetJustifyV("TOP"); d.desc:SetWordWrap(true)
    d.cancel=UI.MakeButton(card,93,28,"取消","subtle")
    d.cancel:SetPoint("BOTTOMRIGHT",-143,16)
    d.cancel:SetScript("OnClick",function()
        local back=d.back
        S.CloseTalentDialog()
        if back then back() end
    end)
    d.submit=UI.MakeButton(card,115,28,"确认","primary")
    d.submit:SetPoint("BOTTOMRIGHT",-18,16)
    d.submit:SetScript("OnClick",function()
        local action=d.action
        if not action or not d:IsShown() then return end
        S.CloseTalentDialog()
        if S.Busy() or InCombatLockdown() or S.SavingTalent() then return S.Notify("请等战斗、换装或保存完成。") end
        action()
    end)
    d:SetScript("OnHide",function(self)
        self.action,self.back=nil,nil
        if self:IsShown() then self:Hide() end
    end)
    return d
end
function S.ConfirmTalent(parent,title,icon,desc,verb,danger,action,back)
    UI.HideDropdown()
    dialog=dialog or build(parent)
    dialog.title:SetText(title)
    dialog.iconID=icon
    dialog.icon:SetItem(nil,nil,icon)
    dialog.desc:SetText(desc)
    dialog.submit.label:SetText(verb)
    dialog.submit:SetKind(danger and "danger" or "primary")
    dialog.action,dialog.back=action,back
    dialog.cancel.label:SetText(back and "返回修改" or "取消")
    dialog:Show()
end
