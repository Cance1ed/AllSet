local _, G = ...
local UI = G.UI
local M, switches = {}, {}
G.Tabs.settings = M

local options = {
    { key = "showPlayerModels", name = "3D 人物预览", description = "在附魔体检、拍卖配装和幻化试衣镜中显示角色模型。" },
    { key = "wardrobeBeta", tab = "wardrobe", name = "幻化间 Beta", description = "启用外观库、NPC 穿搭、玩家收藏和地图追踪。" },
    { key = "gearTabEnabled", tab = "gear", name = "拍卖配装", description = "显示拍卖配装入口，不影响购物清单或扫描缓存。" },
    { key = "auctionSearchEnabled", name = "拍卖行扫描与搜索", description = "需要 Auctionator；关闭后仍可检查附魔、选择补给和使用本地清单。" },
}

local function SetOption(key, value)
    AllSetDB[key] = value
    local studio = G.Tabs.wardrobe
    if key == "wardrobeBeta" then G.Wardrobe.ApplyEnabled() end
    if key == "showPlayerModels" then UI.ApplyPlayerModelSetting() end
    if not value and (key == "wardrobeBeta" or key == "showPlayerModels") and studio and studio.ReleasePreview then
        studio.ReleasePreview()
    end
    G.RefreshUI()
end

function M.Build(page)
    local card = UI.MakeGlassCard(page)
    card:SetAllPoints()
    local title = UI.MakeLabel(card, 16, 1, 1, 1)
    title:SetPoint("TOPLEFT", 20, -18)
    title:SetText("当前角色设置")
    for i, option in ipairs(options) do
        local key = option.key
        local row = CreateFrame("Button", nil, card)
        local top = -58 - (i - 1) * 74
        row:SetPoint("TOPLEFT", 20, top)
        row:SetPoint("TOPRIGHT", -20, top)
        row:SetHeight(62)
        local name = UI.MakeLabel(row, 14, 1, 1, 1)
        name:SetPoint("TOPLEFT", 0, -6)
        name:SetText(option.name)
        local desc = UI.MakeLabel(row, 12, 0.72, 0.78, 0.84)
        desc:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
        desc:SetText(option.description)
        local switch = UI.MakeSwitch(row, function(value) SetOption(key, value) end)
        switch:SetPoint("RIGHT", -8, 0)
        switches[key] = switch
        row:SetScript("OnClick", function() switch:Click() end)
    end
end

function M.Refresh()
    for _, option in ipairs(options) do
        local switch = switches[option.key]
        if switch then
            local enabled = (option.tab and G.IsTabVisible(option.tab))
                or (not option.tab and AllSetDB[option.key] == true)
            switch:SetChecked(enabled, false)
        end
    end
end
