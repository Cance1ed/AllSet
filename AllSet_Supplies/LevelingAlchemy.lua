local G = AllSetCore

-- Categories are navigation tiles. Slots identify independently selectable effects
-- and persist in the shopping list (20 + slot). Keep slots 1..5 for gear and food.
local function Category(index, key, short, name, hint)
    G.supplyCategories[index] = {index = index, key = key, short = short, name = name, slotHint = hint}
end
Category(6, "healthPotion", "红药", "治疗药水", "优先稳定回血 · 战斗药水共用冷却")
Category(7, "manaPotion", "蓝药", "法力药水", "优先即时回蓝 · 战斗药水共用冷却")
Category(8, "stats", "属性药剂", "属性药剂", "同属性取高 · 药剂暴击只计一次")
Category(9, "power", "输出治疗", "输出与治疗药剂", "通用法伤可与单系法伤叠加")
Category(10, "sustain", "生存续航", "生存与续航药剂", "双属性药剂会替代对应的两项推荐")
Category(11, "combatPotion", "战斗药水", "爆发与战斗药水", "按专精推荐 · 多数与红蓝药共用冷却")
Category(12, "utilityPotion", "功能药水", "防护与功能药水", "按需选用 · 同类效果可换选")

-- Wowhead Forever (1.60.1) zhCN item tooltips. Use level, not item or crafting level.
-- Effect groups: https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide
-- Each row is ID, name, level, priority within effect (0 = optional),
-- summary, optional second effect, optional carried-only priority.
-- "crit" is shared across stat groups.
local groups = {}
local function Group(slot, purpose, label, audience, rows)
    local group = {slot = slot, purpose = purpose, label = label, audience = audience, items = {}}
    groups[#groups + 1] = group
    for _, r in ipairs(rows) do
        local def = {id = r[1], name = r[2], estLv = r[3], strength = r[4], fallbackDesc = r[5],
            secondary = r[6], carriedStrength = r[7], slot = slot, cat = G.supplyCategories[purpose].key}
        G.supplyByID[def.id] = def
        group.items[#group.items + 1] = def
    end
end

Group(6, 6, "红药", "all", {
    {118, "初级治疗药水", 1, 1, "生命 +88–113"},
    {858, "次级治疗药水", 3, 2, "生命 +175–225"},
    {929, "治疗药水", 12, 3, "生命 +350–450"},
    {1710, "强效治疗药水", 21, 4, "生命 +569–731"},
    {3928, "超强治疗药水", 35, 5, "生命 +875–1125"},
    {13446, "特效治疗药水", 45, 6, "生命 +1313–2188"},
})
Group(7, 7, "蓝药", "mana", {
    {2455, "初级法力药水", 5, 1, "法力 +140–180"},
    {3385, "次级法力药水", 14, 2, "法力 +280–360"},
    {3827, "法力药水", 22, 3, "法力 +455–585"},
    {6149, "强效法力药水", 31, 4, "法力 +700–900"},
    {13443, "超强法力药水", 41, 5, "法力 +900–1500"},
    {13444, "特效法力药水", 49, 6, "法力 +1350–2250"},
})

Group(8, 8, "力量", "melee", {
    {2454, "初级力量药剂", 1, 4, "力量 +4"},
    {6662, "增长药剂", 8, 0, "力量 +8 · 体型增大 2 分钟"},
    {3391, "食人魔力量药剂", 20, 8, "力量 +8"},
    {250349, "力量药剂", 45, 10, "力量 +10"},
    {13453, "蛮力药剂", 45, 18, "力量、耐力各 +18"},
    {9206, "强效力量药剂", 48, 25, "力量 +25"},
    {250350, "凶猛药剂", 55, 0, "力量、敏捷各 +18", 9, 18},
    {250351, "灰熊药剂", 55, 26, "力量 +25 · 暴击 +2%", "crit"},
})

Group(9, 8, "敏捷", "physical", {
    {2457, "初级敏捷药剂", 2, 4, "敏捷 +4"},
    {3390, "次级敏捷药剂", 18, 8, "敏捷 +8"},
    {8949, "敏捷药剂", 27, 15, "敏捷 +15"},
    {9187, "强效敏捷药剂", 38, 25, "敏捷 +25"},
    {13452, "猫鼬药剂", 46, 26, "敏捷 +25 · 暴击 +2%", "crit"},
})

Group(9, 8, "敏智", "hybrid", {
    {250328, "狡诈药剂", 55, 0, "敏捷、智力各 +25", 10, 25},
})

Group(10, 8, "智力", "mana", {
    {3383, "智慧药剂", 10, 3, "智力 +3"},
    {250353, "次级智力药剂", 25, 6, "智力 +6"},
    {250354, "智力药剂", 45, 10, "智力 +10"},
    {9179, "强效聪颖药剂", 37, 25, "智力 +25"},
    {13447, "先知药剂", 38, 0, "智力、精神各 +18", 11, 18},
    {250337, "夜枭药剂", 55, 26, "智力 +25 · 暴击 +2%", "crit"},
})

Group(11, 8, "精神", "spell", {
    {250344, "初级精神药剂", 5, 3, "精神 +3"},
    {250345, "次级精神药剂", 25, 6, "精神 +6"},
    {250346, "精神药剂", 45, 10, "精神 +10"},
    {250347, "强效精神药剂", 55, 18, "精神 +18"},
    {250338, "先知药剂", 55, 26, "精神 +25 · 暴击 +2%", "crit"},
    {250348, "巨鲸药剂", 55, 26, "精神 +25 · 暴击 +2%", "crit"},
})

Group(12, 9, "法伤", "damage", {
    {247754, "初级奥法药剂", 1, 5, "法伤 +5"},
    {250342, "次级奥法药剂", 25, 15, "法伤 +15"},
    {9155, "奥法药剂", 37, 20, "法伤 +20"},
    {13454, "强效奥法药剂", 47, 35, "法伤 +35"},
})

Group(13, 9, "治疗效果", "healer", {
    {250330, "初级牧师药剂", 5, 10, "治疗效果 +10"},
    {250331, "次级牧师药剂", 25, 20, "治疗效果 +20"},
    {250332, "牧师药剂", 45, 30, "治疗效果 +30"},
    {250333, "强效牧师药剂", 55, 40, "治疗效果 +40"},
})

Group(14, 9, "火焰", "fire", {
    {6373, "火力药剂", 18, 10, "火焰伤害 +10"},
})

Group(14, 9, "冰霜", "frost", {
    {17708, "冰霜之力药剂", 28, 15, "冰霜伤害 +15"},
})

Group(14, 9, "暗影", "shadow", {
    {9264, "暗影之力药剂", 40, 40, "暗影伤害 +40"},
})

Group(14, 9, "自然", "nature", {
    {250343, "自然能量药剂", 55, 40, "自然伤害 +40"},
})

Group(14, 9, "神圣", "holy", {
    {21546, "神圣能量药剂", 40, 40, "神圣伤害 +40"},
})

Group(15, 9, "近战攻强", "melee", {
    {12820, "冬泉火酒", 45, 35, "近战攻强 +35 · 体型增大"},
    {246948, "提纯火酒", 45, 35, "近战攻强 +35 · 体型增大"},
})

Group(16, 9, "物理伤害", "physical", {
    {247755, "初级威力药剂", 1, 1, "物理伤害 +1"},
})

Group(17, 10, "回蓝", "mana", {
    {250339, "初级魔血药剂", 5, 3, "每 5 秒恢复 3 法力"},
    {250340, "次级魔血药剂", 25, 6, "每 5 秒恢复 6 法力"},
    {20007, "魔血药剂", 40, 12, "每 5 秒恢复 12 法力"},
    {250341, "强效魔血药剂", 55, 20, "每 5 秒恢复 20 法力"},
    {250336, "邪恶恢复药剂", 55, 0, "每 5 秒恢复 10 法力、9 生命", 18, 10},
})

Group(18, 10, "回血", "all", {
    {3382, "初级巨魔之血药剂", 1, 2, "每 5 秒恢复 2 生命"},
    {3388, "次级巨魔之血药剂", 15, 6, "每 5 秒恢复 6 生命"},
    {3826, "巨魔之血药剂", 26, 12, "每 5 秒恢复 12 生命"},
    {20004, "特效巨魔之血药剂", 53, 20, "每 5 秒恢复 20 生命"},
})

Group(19, 10, "生命上限", "all", {
    {2458, "初级坚韧药剂", 2, 27, "生命上限 +27"},
    {3825, "次级坚韧药剂", 25, 120, "生命上限 +120"},
    {250334, "坚韧药剂", 45, 200, "生命上限 +200"},
    {250335, "强效坚韧药剂", 55, 400, "生命上限 +400"},
    {250329, "密集阵药剂", 55, 401, "生命上限 +400 · 护甲 +500", 20},
})

Group(20, 10, "护甲", "armor", {
    {5997, "初级防御药剂", 1, 50, "护甲 +50"},
    {3389, "次级防御药剂", 16, 150, "护甲 +150"},
    {8951, "防御药剂", 29, 250, "护甲 +250"},
    {13445, "强效防御药剂", 43, 450, "护甲 +450"},
})

Group(21, 10, "受击增伤", "tank", {
    {9088, "阿尔萨斯的礼物", 38, 8, "暗抗 +10 · 受近战攻击时可使目标物理易伤"},
})

Group(6, 6, "红药·透支", "all", {
    {4596, "初级透明治疗药水", 5, 0, "生命 +188–213 · 随后流失治疗量的75%"},
    {247239, "次级透明治疗药水", 3, 0, "生命 +375–425 · 随后流失治疗量的75%"},
    {247240, "透明治疗药水", 12, 0, "生命 +750–850 · 随后流失治疗量的75%"},
    {247241, "强效透明治疗药水", 21, 0, "生命 +1219–1381 · 随后流失治疗量的75%"},
    {247242, "超强透明治疗药水", 35, 0, "生命 +1875–2125 · 随后流失治疗量的75%"},
    {241650, "特效褪色的治疗药水", 60, 0, "生命 +3281–3719 · 随后流失治疗量的75%"},
})

Group(7, 7, "蓝药·双回", "mana", {
    {2456, "初级活力药水", 5, 0, "法力 +90–150 · 生命 +113–188"},
    {9144, "野葡萄药水", 35, 0, "生命、法力各恢复 1–1875"},
    {18253, "特效活力药水", 50, 0, "生命、法力各恢复 1440–1760"},
    {12190, "昏睡药水", 35, 0, "昏睡 12 秒，生命和法力各恢复 1200"},
    {20002, "强效昏睡药水", 55, 0, "昏睡 12 秒，生命和法力各恢复 2100"},
})

Group(22, 11, "法伤爆发", "caster", {
    {250932, "初级法术爆破药水", 5, 7, "法伤 +7 · 30 秒"},
    {250933, "次级法术爆破药水", 15, 11, "法伤 +11 · 30 秒"},
    {250934, "法术爆破药水", 25, 16, "法伤 +16 · 30 秒"},
    {250935, "强效法术爆破药水", 35, 23, "法伤 +23 · 30 秒"},
    {250936, "超强法术爆破药水", 45, 33, "法伤 +33 · 30 秒"},
    {250937, "特效法术爆破药水", 55, 47, "法伤 +47 · 30 秒"},
})

Group(22, 11, "攻强爆发", "physical", {
    {250938, "初级狂乱药水", 5, 12, "攻强 +12 · 30 秒"},
    {250939, "次级狂乱药水", 15, 18, "攻强 +18 · 30 秒"},
    {250940, "狂乱药水", 25, 28, "攻强 +28 · 30 秒"},
    {250941, "强效狂乱药水", 35, 40, "攻强 +40 · 30 秒"},
    {250942, "超强狂乱药水", 45, 56, "攻强 +56 · 30 秒"},
    {250943, "特效狂乱药水", 55, 80, "攻强 +80 · 30 秒"},
})

Group(22, 11, "治疗爆发", "healer", {
    {250944, "初级修补药水", 5, 13, "治疗效果 +13 · 30 秒"},
    {250945, "次级修补药水", 15, 20, "治疗效果 +20 · 30 秒"},
    {250946, "修补药水", 25, 31, "治疗效果 +31 · 30 秒"},
    {250947, "强效修补药水", 35, 44, "治疗效果 +44 · 30 秒"},
    {250948, "超强修补药水", 45, 62, "治疗效果 +62 · 30 秒"},
    {250949, "特效修补药水", 55, 88, "治疗效果 +88 · 30 秒"},
})

Group(23, 11, "怒气", "rage", {
    {5631, "怒气药水", 4, 1, "怒气 +20–40"},
    {5633, "暴怒药水", 25, 2, "怒气 +30–60"},
    {13442, "强效怒气药水", 46, 3, "怒气 +45–75 · 力量 +60（20 秒）"},
})

Group(24, 11, "石盾", "tank", {
    {4623, "次级石盾药水", 33, 1, "护甲 +1000 · 90 秒"},
    {13455, "强效石盾药水", 46, 2, "护甲 +2000 · 2 分钟"},
})

Group(25, 11, "对恶魔", "physical", {
    {9224, "屠魔药水", 40, 0, "对恶魔攻强 +180"},
})

Group(26, 11, "对野兽", "physical", {
    {250955, "屠兽药水", 40, 0, "对野兽攻强 +180"},
})

Group(27, 11, "对元素", "damage", {
    {250954, "元素清除药水", 40, 0, "对元素生物法伤 +105"},
})

Group(28, 11, "反伤", "all", {
    {250950, "毒血药水", 30, 0, "受到流血伤害时可传播毒血"},
})

Group(29, 11, "范围伤害", "all", {
    {8956, "献祭之油", 31, 0, "每 3 秒对周围目标造成 50 火焰伤害"},
    {250951, "腐蚀烟雾药水", 45, 0, "腐蚀烟雾持续 12 秒"},
    {250953, "龙火药水", 35, 0, "前方锥形火焰伤害 + 持续灼烧"},
})

Group(30, 12, "暗影防护", "all", {
    {6048, "暗影防护药水", 17, 0, "吸收 675–1125 暗影伤害"},
    {13459, "强效暗影防护药水", 48, 0, "吸收 1950–3250 暗影伤害"},
})

Group(31, 12, "火焰防护", "all", {
    {6049, "火焰防护药水", 23, 0, "吸收 975–1625 火焰伤害"},
    {13457, "强效火焰防护药水", 48, 0, "吸收 1950–3250 火焰伤害"},
})

Group(32, 12, "冰霜防护", "all", {
    {6050, "冰霜防护药水", 28, 0, "吸收 1350–2250 冰霜伤害"},
    {13456, "强效冰霜防护药水", 48, 0, "吸收 1950–3250 冰霜伤害"},
})

Group(33, 12, "自然防护", "all", {
    {6052, "自然防护药水", 28, 0, "吸收 1350–2250 自然伤害"},
    {13458, "强效自然防护药水", 48, 0, "吸收 1950–3250 自然伤害"},
})

Group(34, 12, "神圣防护", "all", {
    {6051, "神圣防护药水", 10, 0, "吸收 300–500 神圣伤害"},
    {13460, "强效神圣防护药水", 48, 0, "吸收 1950–3250 神圣伤害"},
})

Group(35, 12, "奥术防护", "all", {
    {13461, "强效奥术防护药水", 48, 0, "吸收 1950–3250 奥术伤害"},
})

Group(36, 12, "抗性", "all", {
    {3384, "初级抗魔药水", 12, 0, "全魔法抗性 +25 · 3 分钟"},
    {9036, "抗魔药水", 32, 0, "全魔法抗性 +50 · 3 分钟"},
})

Group(37, 12, "物理免疫", "all", {
    {3387, "有限无敌药水", 45, 0, "免疫物理攻击 6 秒"},
})

Group(38, 12, "解毒驱散", "all", {
    {3386, "清毒药水", 14, 0, "清除最多 4 个毒药（最高 60 级）"},
    {2633, "密林药剂", 22, 0, "解除疾病及最高 35 级的中毒效果"},
    {9030, "滋补药剂", 32, 0, "30 秒内每 5 秒驱散一项负面效果"},
    {13462, "净化药水", 47, 0, "尝试移除诅咒、疾病和中毒"},
})

Group(39, 12, "行动", "all", {
    {5634, "自由行动药剂", 20, 0, "预防昏迷和移动限制 30 秒"},
    {20008, "活力行动药水", 47, 0, "解除并免疫昏迷和移动限制 5 秒"},
})

Group(40, 12, "移速", "all", {
    {2459, "迅捷药水", 5, 0, "跑速 +50% · 15 秒"},
})

Group(41, 12, "游泳", "all", {
    {6372, "速游药水", 10, 0, "游泳速度 +100% · 20 秒"},
})

Group(42, 12, "隐形", "all", {
    {3823, "次级隐形药水", 23, 0, "隐形 15 秒"},
    {9172, "隐形药水", 37, 0, "隐形 18 秒"},
})

Group(43, 12, "侦测潜行", "all", {
    {10592, "猫眼饮剂", 30, 0, "提高潜行侦测能力 10 分钟"},
    {250327, "掠食感知药水", 45, 0, "提高潜行侦测能力 90 秒"},
})

Group(44, 12, "水下呼吸", "all", {
    {5996, "水下呼吸饮剂", 8, 0, "水下呼吸 30 分钟"},
    {18294, "强效水下呼吸饮剂", 35, 0, "水下呼吸 1 小时"},
})

Group(45, 12, "水上行走", "all", {
    {8827, "水上行走饮剂", 24, 0, "水上行走 30 分钟"},
})

Group(46, 12, "侦测隐形", "all", {
    {3828, "侦测次级隐形饮剂", 29, 0, "侦测次级隐形 10 分钟"},
})

Group(47, 12, "追踪", "all", {
    {9154, "侦测亡灵饮剂", 36, 0, "追踪亡灵 1 小时"},
    {9233, "侦测恶魔饮剂", 40, 0, "追踪恶魔 1 小时"},
})

Group(48, 12, "视野", "all", {
    {9197, "梦境饮剂", 38, 0, "获得梦境视界"},
})

local schools = {
    ["MAGE:fire"] = "fire", ["MAGE:frost"] = "frost", ["PRIEST:shadow"] = "shadow",
    ["WARLOCK:affliction"] = "shadow", ["WARLOCK:demonology"] = "shadow", ["WARLOCK:destruction"] = "fire",
    ["SHAMAN:elemental"] = "nature", ["DRUID:balance"] = "nature",
    ["PALADIN:protection"] = "holy", ["PALADIN:retribution"] = "holy",
}
local alternativeSchools = {
    MAGE = {fire = true, frost = true}, WARLOCK = {fire = true, shadow = true},
    PRIEST = {holy = true, shadow = true}, PALADIN = {holy = true},
    SHAMAN = {nature = true, fire = true, frost = true}, DRUID = {nature = true},
}

local function Audience(profile, class, spec)
    -- Resource pools in a temporary form (e.g. cat energy) do not replace class mana.
    local mana = class ~= "WARRIOR" and class ~= "ROGUE"
    local healer, caster = profile == "healer", profile == "caster_dps"
    local spell = healer or caster
    local tank = profile == "tank_plate" or profile == "tank_bear"
    local melee = not spell and profile ~= "ranged_agi"
    local allowed = {
        all = true, mana = mana, spell = spell, caster = caster, healer = healer,
        physical = not spell, melee = melee, hybrid = mana and not spell,
        tank = tank, armor = melee, damage = caster or (tank and class == "PALADIN"),
        rage = class == "WARRIOR" or (class == "DRUID" and profile == "tank_bear"),
    }
    local school = spec and spec.class == class and spec.profileKey == profile and schools[spec.key]
    if school then allowed[school] = true end
    return allowed, alternativeSchools[class] or {}
end

local function Candidate(group, def, getCount, bag)
    local id = def.id
    local price, qty
    if not bag then price,qty=G.GetSupplyMarketPrice(id) end
    -- Do not request full item data or parse dozens of tooltips on every bag update.
    def.icon = def.icon or select(5, C_Item.GetItemInfoInstant(id))
    local item = {id = id, key = "sup:" .. id, name = def.name, baseName = def.name, link = "item:" .. id,
        icon = def.icon, quality = 1, reqLevel = def.estLv, price = price or 0, qty = qty or 0}
    return {isSupply = true, catIndex = group.slot, purpose = group.purpose, def = def, item = item,
        reqLevel = def.estLv, score = def.strength, fitLabel = group.label, desc = def.fallbackDesc,
        price = price or 0, hasPrice = (price or 0) > 0, bagCount = getCount and getCount(id, false) or 0}
end

local function Prefer(a, b)
    if a.priority ~= b.priority then return a.priority > b.priority end
    if a.score ~= b.score then return a.score > b.score end
    if a.hasPrice ~= b.hasPrice then return a.hasPrice end
    if a.price ~= b.price then return a.price < b.price end
    return a.item.id < b.item.id
end

function G.LevelingEffectsOverlap(a, b)
    if not (a and b and a.slot and b.slot) then return false end
    return a.slot == b.slot or a.secondary == b.slot or b.secondary == a.slot
        or (a.secondary ~= nil and a.secondary == b.secondary)
end

function G.GetLevelingSwapHint(entry)
    if entry.recommended then return end
    local names = {}
    for _, current in ipairs(G.supplyAllRecs) do
        if G.LevelingEffectsOverlap(entry.def, current.def) then
            names[#names + 1] = current.item.name
        end
    end
    if #names > 0 then return "选用后替换 " .. table.concat(names, "、") end
end

-- The same profile can cover several specs. Keep their explicit choices separate.
-- Removing a pick in the alternatives view restores the automatic recommendation.
function G.CheckLevelingSupply(e, checked, detail)
    local db, slot = AllSetDB, 20 + e.catIndex
    local otherCategory = (e.catIndex == 3 and 4) or (e.catIndex == 4 and 3)
    local function conflicts(id)
        local other = G.supplyByID[id]
        return other and not G.WeaponPairFits(e.def, other, G.levelMainHand, G.levelOffHand)
    end
    if otherCategory and checked then
        local otherSlot = 20 + otherCategory
        for k, m in pairs(db.cart or {}) do
            if m.kind == "supply" and m.slot == otherSlot and conflicts(m.id) then db.cart[k] = nil end
        end
    end
    if e.pickKey then
        if detail then
            db.levelAlchemyPicks = db.levelAlchemyPicks or {}
            local picks = db.levelAlchemyPicks[e.pickKey] or {}
            db.levelAlchemyPicks[e.pickKey] = picks
            if checked then
                for key, id in pairs(picks) do
                    if G.LevelingEffectsOverlap(e.def, G.supplyByID[id]) then picks[key] = nil end
                end
                picks[e.catIndex] = e.item.id
            elseif picks[e.catIndex] == e.item.id then
                picks[e.catIndex] = nil
            end
        end
        if checked then
            for key, meta in pairs(db.cart or {}) do
                local old = G.supplyByID[meta.id]
                if meta.kind == "supply" and meta.slot ~= slot and G.LevelingEffectsOverlap(e.def, old)
                    and meta.slot == 20 + old.slot then db.cart[key] = nil end
            end
        end
    elseif detail and (checked or otherCategory) then
        local key = G.GetActiveProfile().key
        db.levelSupplyPicks = db.levelSupplyPicks or {}
        db.levelSupplyPicks[key] = db.levelSupplyPicks[key] or {}
        local picks = db.levelSupplyPicks[key]
        if checked then
            if otherCategory and conflicts(picks[otherCategory]) then picks[otherCategory] = nil end
            picks[e.catIndex] = e.item.id
        elseif picks[e.catIndex] == e.item.id then
            picks[e.catIndex] = nil
        end
    end
    G.SetItemInCart(e.item, slot, checked, "supply")
    if detail then G.RankSupplies() end
end

function G.AddLevelingAlchemy(lists, chosen, overview, profile, level, class, bag)
    local getCount = bag and bag.count or (C_Item and C_Item.GetItemCount) or (C_Container and C_Container.GetItemCount) or GetItemCount
    if bag and bag.shopping then getCount = nil end
    local spec = bag and bag.spec or G.GetActiveGearSpec()
    local allowed, alternatives = Audience(profile, class, spec)
    local pickKey = (spec and spec.class == class and spec.key or class or "?") .. "/" .. profile
    local picks = (AllSetDB.levelAlchemyPicks or {})[pickKey] or {}
    local cap = (tonumber(AllSetDB.maxItemGold) or 0) * 10000
    local strengthFirst = profile == "str_2h" or profile == "str_dw" or profile == "tank_plate"
    local primary = allowed.spell and 10 or (strengthFirst and 8 or 9)
    local candidates, used = {}, {}
    for i = 6, #G.supplyCategories do lists[i] = {} end
    for _, group in ipairs(groups) do
        local auto = allowed[group.audience] or (bag and not bag.shopping and group.audience=="hybrid" and allowed.spell)
        if auto or alternatives[group.audience] or group.audience == "armor" then
            local list = lists[group.purpose]
            for _, def in ipairs(group.items) do
                if def.estLv <= level and (not bag or bag.shopping or bag.count(def.id)>0) then
                    local entry = Candidate(group, def, getCount,bag)
                    if cap <= 0 or entry.price <= cap then
                        list[#list + 1] = entry
                        entry.pickKey = pickKey
                        entry.manual = picks[def.slot] == def.id
                        -- Resolve the shared crit bonus on the spec's main stat first.
                        -- The phalanx elixir covers both health and armor in one item.
                        local carried = bag and not bag.shopping and def.carriedStrength
                        local preferred = group.slot == primary or def.id == 250329
                            or (carried and def.secondary == primary)
                        entry.priority = entry.manual and 3 or (preferred and 2 or 1)
                        -- A bundle that is optional to buy can still be the best
                        -- buff on hand. Keep shopping defaults and manual picks intact.
                        if carried then entry.score = carried end
                        if entry.manual or (auto and entry.score > 0) then candidates[#candidates + 1] = entry end
                    end
                end
            end
        end
    end
    table.sort(candidates, Prefer)
    for _, entry in ipairs(candidates) do
        local def = entry.def
        if not used[def.slot] and not used[def.secondary] then
            used[def.slot] = true
            if def.secondary then used[def.secondary] = true end
            entry.recommended = true
            chosen[def.slot] = entry
            overview[#overview + 1] = entry
        end
    end
end
