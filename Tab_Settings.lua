local _, G = ...
local UI = G.UI
local M, switches, rows = {}, {}, {}
local pageHost, overview, workshop, threat
G.Tabs.settings = M

local sceneOption = {
    module = "scenarios", name = "双天赋、骑速换装与首领特攻",
    description = "拖动悬浮图标左上角的方框定位，右键切换自动或手动。",
}
local threatOption = {
    module = "threat", name = "屏幕中央仇恨提示",
    description = "仇恨超过设定比例时显示，可预览效果和移动位置。",
}
local sections = {
    { title = G.Modules.scenarios.title, y = 48, height = 104, launcher = "scenarios", options = {sceneOption} },
    { title = G.Modules.threat.title, y = 162, height = 104, launcher = "threat", options = {threatOption} },
    { title = "备战与收藏", y = 276, height = 234, options = {
        { module = "enchant", description = "检查装备附魔，汇总所需材料。" },
        { module = "supply", description = "管理团本套餐和升级补给。" },
        { module = "gear", description = "从拍卖行扫描结果中推荐装备。" },
        { module = "wardrobe", description = "查看外观、NPC 穿搭与玩家收藏。" },
    } },
    { title = "随身工坊", right = true, y = 48, height = 226, launcher = "workshop", options = {
        { module = "professions", description = "交易附魔、缺料清单和装备分解。" },
        { module = "classes", description = "盗贼开锁制毒、法师读卷发水、术士发糖、交易放箱。" },
    } },
    { title = "通用设置", right = true, y = 284, height = 226, options = {
        { key = "showPlayerModels", name = "3D 人物预览", description = "在附魔、配装和幻化试衣镜中显示角色模型。" },
        { key = "auctionSearchEnabled", name = "拍卖行扫描与搜索", description = "需要 Auctionator，关闭后仍可使用本地清单。" },
        { key = "compactItemStats", name = "装备绿字简写", description = "仅简写已识别的简体中文常驻属性。" },
        { key = "versionNotices", name = "新版本提醒", description = "与公会和队友交换版本号，发现新版时仅提醒自己。" },
    } },
}
local options = {}
for _, section in ipairs(sections) do
    for _, option in ipairs(section.options) do
        if option.module then
            local def = G.Modules[option.module]
            option.key, option.name = def.setting, option.name or def.title
        end
        options[#options+1] = option
    end
end

local function SetOption(option, value)
    local key = option.key
    if option.module then
        local ok, problem = G.SetModuleEnabled(option.module, value)
        if not ok then
            M.Refresh()
            if problem then G.Toast(problem, "warn") end
            return false
        end
    else
        AllSetDB[key] = value
    end
    if key == "showPlayerModels" then UI.ApplyPlayerModelSetting() end
    if key == "versionNotices" then G.ApplyVersionNotices() end
    if not value and (key == "wardrobeBeta" or key == "showPlayerModels") then
        local studio = G.Tabs.wardrobe
        if studio and studio.ReleasePreview then studio.ReleasePreview() end
    end
    G.RefreshUI()
    return true
end

local function OpenScenarios()
    if not G.IsModuleEnabled("scenarios") and not SetOption(sceneOption, true) then return end
    G.SelectTab("scenarios", false)
end

local function Section(right, y, height, title)
    local card = UI.MakeGlassCard(overview)
    card:SetPoint("TOPLEFT", overview, right and "TOP" or "TOPLEFT", right and 5 or 0, -y)
    card:SetPoint("BOTTOMRIGHT", overview, right and "TOPRIGHT" or "TOP", right and 0 or -5, -y-height)
    UI.MakeSectionTitle(card, 18, -15, title)
    local rule = UI.MakeGlowRule(card, 100, 0.55)
    rule:SetPoint("TOPLEFT", 18, -42)
    rule:SetPoint("TOPRIGHT", -18, -42)
    return card
end

local function OptionRow(parent, option, y, step)
    local row = CreateFrame("Button", nil, parent)
    row:SetPoint("TOPLEFT", 18, -y)
    row:SetPoint("TOPRIGHT", -18, -y)
    row:SetHeight(math.min(70, step))
    local name = UI.MakeLabel(row, 14, 1, 1, 1)
    local compact = step < 57
    name:SetPoint("TOPLEFT", 0, compact and -3 or -8)
    name:SetText(option.name)
    local desc = UI.MakeLabel(row, 12, 0.72, 0.78, 0.84)
    desc:SetPoint("TOPLEFT", 0, compact and -23 or -31)
    desc:SetPoint("TOPRIGHT", -58, compact and -23 or -31)
    desc:SetJustifyH("LEFT")
    desc:SetWordWrap(true)
    local switch = UI.MakeSwitch(row, function(value) SetOption(option, value) end)
    switch:SetPoint("RIGHT", -3, 0)
    row:SetScript("OnClick", function() switch:Click() end)
    row.desc = desc
    rows[option.key], switches[option.key] = row, switch
end

function M.Build(page)
    pageHost = page
    overview = CreateFrame("Frame", nil, page)
    overview:SetAllPoints()
    page:HookScript("OnHide", function() M.ShowOverview() end)
    local title = UI.MakeLabel(overview, 16, 1, 1, 1)
    title:SetPoint("TOPLEFT", 4, -12)
    title:SetText("当前角色设置")
    UI.RegisterTitle(title, false)
    local note = UI.MakeLabel(overview, 12, 0.72, 0.78, 0.84)
    note:SetPoint("LEFT", title, "RIGHT", 16, 0)
    note:SetText("更改自动保存。关闭模块会保留已有设置和购物清单。")
    for _, section in ipairs(sections) do
        local card = Section(section.right, section.y, section.height, section.title)
        local step = math.floor((section.height - 48) / #section.options)
        for i, option in ipairs(section.options) do
            OptionRow(card, option, 48 + (i-1)*step, step)
        end
        if section.launcher == "scenarios" then
            M.sceneButton = UI.MakeButton(card, 108, 26, "启用并打开", "primary")
            M.sceneButton:SetPoint("TOPRIGHT", -14, -8)
            M.sceneButton:SetScript("OnClick", OpenScenarios)
        elseif section.launcher == "threat" then
            M.threatButton = UI.MakeButton(card, 108, 26, "预警设置", "primary")
            M.threatButton:SetPoint("TOPRIGHT", -14, -8)
            M.threatButton:SetScript("OnClick", M.OpenThreat)
        elseif section.launcher == "workshop" then
            M.workshopButton = UI.MakeButton(card, 108, 26, "工坊设置", "default")
            M.workshopButton:SetPoint("TOPRIGHT", -14, -8)
            M.workshopButton:SetScript("OnClick", function() G.Workshop:OpenSettings() end)
        end
    end
end

function M.ShowOverview()
    local active = workshop and workshop:IsShown() and workshop or threat and threat:IsShown() and threat
    if not active then return false end
    active:Hide()
    overview:Show()
    M.Refresh()
    return true
end

function M.OpenThreat()
    if not pageHost or not pageHost:IsVisible() then G.ToggleWindow("settings") end
    if not pageHost then return false end
    if not G.IsModuleEnabled("threat") and not SetOption(threatOption, true) then return false end
    if workshop then workshop:Hide() end
    if not threat then threat = G.Threat.BuildSettings(pageHost, M.ShowOverview) end
    overview:Hide()
    threat:Show()
    G.Threat.RefreshConfig()
    return true
end

function M.OpenWorkshop()
    if not G.Workshop or not G.Workshop.active then return false end
    if not pageHost or not pageHost:IsVisible() then G.ToggleWindow("settings") end
    if not pageHost then return false end
    if not workshop then workshop = G.Workshop:BuildSettings(pageHost, M.ShowOverview) end
    if threat then threat:Hide() end
    overview:Hide()
    workshop:Show()
    G.Workshop:RefreshConfigUI()
    return true
end

function M.Refresh()
    if threat and threat:IsShown() then
        if G.IsModuleEnabled("threat") then G.Threat.RefreshConfig() else M.ShowOverview() end
        return
    end
    if workshop and workshop:IsShown() then
        if not G.Workshop.active then M.ShowOverview() else G.Workshop:RefreshConfigUI() end
        return
    end
    if M.workshopButton then M.workshopButton:SetShown(G.Workshop ~= nil and G.Workshop.active == true) end
    for _, option in ipairs(options) do
        local key, module = option.key, option.module
        local row, switch = rows[key], switches[key]
        if switch then
            local blocked = module and G.ModuleUnavailable(module)
            if module == "classes" and G.Workshop and G.Workshop:StandaloneLoaded() then
                blocked = "请停用独立版 QuickLock，然后重载界面。"
            end
            local enabled = module and G.IsModuleEnabled(module) or (not module and AllSetDB[key] == true)
            if option == sceneOption then
                M.sceneButton:SetEnabled(not blocked)
                M.sceneButton.label:SetText(blocked and "暂不可用" or enabled and "打开配装" or "启用并打开")
            elseif option == threatOption then
                M.threatButton:SetEnabled(not blocked)
                M.threatButton.label:SetText(blocked and "暂不可用" or enabled and "预警设置" or "启用并设置")
            end
            row.desc:SetText(blocked or option.description)
            row:SetEnabled(not blocked)
            row:SetAlpha(blocked and 0.72 or 1)
            switch:SetEnabled(not blocked)
            switch:SetChecked(not blocked and enabled or false, false)
        end
    end
end
