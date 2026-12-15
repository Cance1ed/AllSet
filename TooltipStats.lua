-- Only rewrite fully recognized passive stat lines, and only their rendered text.
-- Keeping TooltipData intact avoids changing cached scans or another tooltip's data.
if not GetLocale or GetLocale() ~= "zhCN" then return end
local types = Enum and Enum.TooltipDataType
local lines = Enum and Enum.TooltipDataLineType
local processor = TooltipDataProcessor
if not (types and types.Item and lines and lines.ItemSpellTriggerOnEquip
    and processor and processor.AddLinePostCall) then return end

local visibleTips = {
    GameTooltip = true, ItemRefTooltip = true,
    ShoppingTooltip1 = true, ShoppingTooltip2 = true,
    ItemRefShoppingTooltip1 = true, ItemRefShoppingTooltip2 = true,
    AllSetAuctionTip = true, AllSetEquippedTip = true,
}

local rules = {
    {"提高法术所造成的治疗效果，最多(%d+)点，法术伤害，最多(%d+)点", "治疗 +%s 法伤 +%s"},
    {"提高法术所造成的治疗效果，最多(%d+)点", "治疗 +%s"},
    {"提高所有法术和魔法效果所造成的伤害和治疗效果，最多(%d+)点", "法伤 +%s 治疗 +%s", true},
    {"使你造成致命一击的几率提高(%d+)%%", "暴击 +%s%%"},
    {"使你的法术造成致命一击的几率提高(%d+)%%", "法术暴击 +%s%%"},
    {"使你的法术命中几率提高(%d+)%%", "法术命中 +%s%%"},
    {"使你的法术击中敌人的几率提高(%d+)%%", "法术命中 +%s%%"},
    {"使你的躲闪几率提高(%d+)%%", "闪避 +%s%%"},
    {"使你击中目标的几率提高(%d+)%%", "命中 +%s%%"},
    {"使你的攻击强度提高(%d+)点", "攻击强度 +%s"},
    {"%+(%d+)攻击强度", "攻击强度 +%s"},
    {"每5秒恢复(%d+)点法力值", "回蓝 +%s / 5秒"},
}
local schools = {["奥术"] = "奥伤", ["火焰"] = "火伤", ["冰霜"] = "冰伤", ["自然"] = "自然伤",
    ["暗影"] = "暗伤", ["神圣"] = "神圣伤"}
for school, label in pairs(schools) do
    rules[#rules+1] = {"提高" .. school .. "法术和效果所造成的伤害，最多(%d+)点", label .. " +%s"}
end

local function Shorten(text)
    local body = text:match("^装备：%s*(.-)%s*$") or text:match("^装备:%s*(.-)%s*$")
    if not body then return end
    body = body:gsub("。$", ""):gsub("%.$", "")
    for _, rule in ipairs(rules) do
        local a, b = body:match("^" .. rule[1] .. "$")
        if a then return rule[2]:format(a, rule[3] and a or b or "") end
    end
end

processor.AddLinePostCall(lines.ItemSpellTriggerOnEquip, function(tip, line)
    if not (AllSetDB and AllSetDB.compactItemStats == true) then return end
    local name = tip:GetName()
    if not visibleTips[name] or not tip.GetProcessingTooltipInfo then return end
    local info = tip:GetProcessingTooltipInfo()
    if not (info and not info.append and info.tooltipData and info.tooltipData.type == types.Item) then return end
    if type(line.leftText) ~= "string" or (line.rightText and line.rightText ~= "") or not line.lineIndex then return end
    local font = _G[name .. "TextLeft" .. line.lineIndex]
    if not font or font:GetText() ~= line.leftText then return end
    local compact = Shorten(line.leftText)
    if compact then font:SetText(compact) end
end)
