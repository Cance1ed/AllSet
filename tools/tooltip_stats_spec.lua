local cb, installed
local function install(locale, enum, processor)
    GetLocale = function() return locale end
    Enum, TooltipDataProcessor = enum, processor
    dofile("TooltipStats.lua")
end
local enum = { TooltipDataType = { Item = 0 }, TooltipDataLineType = { ItemSpellTriggerOnEquip = 45 } }
local processor = { AddLinePostCall = function(lineType, fn)
    assert(lineType == 45)
    cb, installed = fn, (installed or 0) + 1
end }
install("enUS", enum, processor)
install("zhCN", nil, processor)
install("zhCN", enum, {})
assert(not installed)
install("zhCN", enum, processor)
assert(installed == 1)

local count = 0
local function check(text, expected, options)
    local opt = options or {}
    local name = opt.name or "GameTooltip"
    AllSetDB = not opt.noDB and (opt.off and {} or { compactItemStats = true }) or nil
    local info = { tooltipData = { type = opt.type or 0 }, append = opt.append }
    local tip = { GetName = function() return name end, GetProcessingTooltipInfo = function() return info end }
    local shown = opt.rendered or text
    local font = { GetText = function() return shown end, SetText = function(_, value) shown = value end,
        SetTextColor = function() error("original font color must not be rewritten") end }
    _G[name.."TextLeft1"] = font
    local line = { leftText = text, lineIndex = 1, rightText = opt.right }
    if not opt.otherLineType then cb(tip, line) end
    assert(shown == (expected or text), tostring(text).." -> "..tostring(shown))
    assert(line.leftText == text, "shared tooltip data mutated")
    count = count + 1
end

local heal = "装备：提高法术所造成的治疗效果，最多22点，法术伤害，最多7点。"
local crit = "装备：使你造成致命一击的几率提高1%。"
check(heal, "治疗 +22 法伤 +7")
check(crit, "暴击 +1%")
check("装备：提高暗影法术和效果所造成的伤害，最多20点。", "暗伤 +20")
check("装备：使你的躲闪几率提高1%。", "闪避 +1%")
check("装备: 使你的法术造成致命一击的几率提高2%.", "法术暴击 +2%")
check("装备：使你的法术命中几率提高12%。", "法术命中 +12%")
check("装备：每5秒恢复7点法力值。", "回蓝 +7 / 5秒")
check("装备：+204攻击强度。", "攻击强度 +204")
check("装备：提高所有法术和魔法效果所造成的伤害和治疗效果，最多13点。", "法伤 +13 治疗 +13")
check("装备：提高火焰法术和效果所造成的伤害，最多18点。", "火伤 +18")
check("装备：使你造成致命一击的几率提高1%，持续10秒。")
check("装备：击中时有几率施放火球，提高火焰法术伤害。")
check("使用：使你的攻击强度提高20点。")
check("装备：提高暗影法术和效果所造成的伤害，最多20点。另有治疗效果")
check("|cff00ff00"..crit.."|r")
check(crit, nil, { otherLineType = true })
check(crit, nil, { name = "AllSetHiddenScanTooltip" })
check(crit, nil, { type = 4 })
check(crit, nil, { append = true })
check(crit, nil, { right = "comparison" })
check(crit, "other addon's line", { rendered = "other addon's line" })
check(crit, nil, { off = true })
check(crit, nil, { noDB = true })
for _, name in ipairs({"ShoppingTooltip1", "ShoppingTooltip2", "AllSetAuctionTip", "AllSetEquippedTip", "ItemRefTooltip"}) do
    check(crit, "暴击 +1%", { name = name })
end
check(crit, nil, { off = true })
print("tooltip_stats_spec: "..count.." checks")
