local _, G = ...

-- 17 equipment slots in natural outfit order + corresponding WoW inventory slot IDs
G.slots = {
    "头部", "颈部", "肩部", "披风", "胸部", "手腕", "手部", "腰部",
    "腿部", "脚部", "戒指一", "戒指二", "饰品一", "饰品二", "主手", "副手", "远程/圣物",
}

G.shortSlots = {
    "头部", "颈部", "肩部", "披风", "胸部", "手腕", "手部", "腰部",
    "腿部", "脚部", "戒指1", "戒指2", "饰品1", "饰品2", "主手", "副手", "远程",
}

G.inventorySlots = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

G.locations = {
    HEAD = { 1 },
    NECK = { 2 },
    SHOULDER = { 3 },
    CLOAK = { 4 },
    CHEST = { 5 },
    ROBE = { 5 },
    WRIST = { 6 },
    HAND = { 7 },
    WAIST = { 8 },
    LEGS = { 9 },
    FEET = { 10 },
    FINGER = { 11, 12 },
    TRINKET = { 13, 14 },
    WEAPON = { 15, 16 },
    WEAPONMAINHAND = { 15 },
    ["2HWEAPON"] = { 15 },
    WEAPONOFFHAND = { 16 },
    SHIELD = { 16 },
    HOLDABLE = { 16 },
    RANGED = { 17 },
    RANGEDRIGHT = { 17 },
    THROWN = { 17 },
    RELIC = { 17 },
}

-- Armor Slots where primary armor tier (Cloth/Leather/Mail/Plate) applies
G.armorTypeSlots = {
    [1] = true, -- Head
    [3] = true, -- Shoulder
    [5] = true, -- Chest/Robe
    [6] = true, -- Wrist
    [7] = true, -- Hand
    [8] = true, -- Waist
    [9] = true, -- Legs
    [10] = true, -- Feet
}

G.armorNames = {
    [1] = "布甲",
    [2] = "皮甲",
    [3] = "锁甲",
    [4] = "板甲",
    [6] = "盾牌",
    [7] = "圣契",
    [8] = "神像",
    [9] = "图腾",
}

G.weaponNames = {
    [0] = "单手斧",
    [1] = "双手斧",
    [2] = "弓",
    [3] = "枪械",
    [4] = "单手锤",
    [5] = "双手锤",
    [6] = "长柄",
    [7] = "单手剑",
    [8] = "双手剑",
    [10] = "法杖",
    [13] = "拳套",
    [15] = "匕首",
    [16] = "投掷",
    [18] = "弩",
    [19] = "魔杖",
}

-- WoW Forever (16001) exact class equippability rules & Level 40 armor upgrades
local function SetOf(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end

G.classRules = {
    WARRIOR = {
        maxArmorBefore40 = 3,
        maxArmorAt40 = 4,
        shield = true,
        dualMinLevel = 20,
        weapons = SetOf({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }),
    },
    PALADIN = {
        maxArmorBefore40 = 3,
        maxArmorAt40 = 4,
        shield = true,
        relic = 7,
        weapons = SetOf({ 0, 1, 4, 5, 6, 7, 8 }),
    },
    HUNTER = {
        maxArmorBefore40 = 2,
        maxArmorAt40 = 3,
        dualMinLevel = 20,
        weapons = SetOf({ 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }),
    },
    ROGUE = {
        maxArmorBefore40 = 2,
        maxArmorAt40 = 2,
        dualMinLevel = 10,
        weapons = SetOf({ 0, 2, 3, 4, 7, 13, 15, 16, 18 }),
    },
    PRIEST = {
        maxArmorBefore40 = 1,
        maxArmorAt40 = 1,
        weapons = SetOf({ 4, 10, 15, 19 }),
    },
    MAGE = {
        maxArmorBefore40 = 1,
        maxArmorAt40 = 1,
        weapons = SetOf({ 7, 10, 15, 19 }),
    },
    WARLOCK = {
        maxArmorBefore40 = 1,
        maxArmorAt40 = 1,
        weapons = SetOf({ 7, 10, 15, 19 }),
    },
    DRUID = {
        maxArmorBefore40 = 2,
        maxArmorAt40 = 2,
        relic = 8,
        weapons = SetOf({ 4, 5, 6, 10, 13, 15 }),
    },
    SHAMAN = {
        maxArmorBefore40 = 2,
        maxArmorAt40 = 3,
        shield = true,
        relic = 9,
        weapons = SetOf({ 0, 1, 4, 5, 10, 13, 15 }),
    },
}

-- Human-readable stat labels for breakdown display
G.statLabels = {
    STRENGTH = "力量",
    AGILITY = "敏捷",
    STAMINA = "耐力",
    INTELLECT = "智力",
    SPIRIT = "精神",
    ATTACK_POWER = "攻强",
    RANGED_ATTACK_POWER = "远程攻强",
    FERAL_ATTACK_POWER = "野性攻强",
    DAMAGE_PER_SECOND = "秒伤",
    PHYSICAL_DAMAGE_DONE = "武器伤害",
    CRIT_RATING = "暴击",
    HIT_RATING = "命中",
    HASTE_RATING = "急速",
    EXPERTISE_RATING = "精准",
    SPELL_POWER = "法伤",
    SPELL_DAMAGE_DONE = "法伤",
    SPELL_HEALING_DONE = "治疗",
    SPELL_PENETRATION = "法穿",
    SPELL_CRIT_RATING = "法暴",
    SPELL_HIT_RATING = "法命",
    SPELL_HASTE_RATING = "法急",
    MANA_REGENERATION = "回蓝",
    HEALTH_REGEN = "回血",
    ARMOR = "护甲",
    DEFENSE_SKILL_RATING = "防御",
    DODGE_RATING = "躲闪",
    PARRY_RATING = "招架",
    BLOCK_RATING = "格挡",
    BLOCK_VALUE = "格挡值",
    RESILIENCE_RATING = "韧性",
    ARCANE_DAMAGE_DONE = "奥伤",
    FIRE_DAMAGE_DONE = "火伤",
    FROST_DAMAGE_DONE = "冰伤",
    NATURE_DAMAGE_DONE = "自然伤",
    SHADOW_DAMAGE_DONE = "暗伤",
    HOLY_DAMAGE_DONE = "神圣伤",
    FIRE_RESISTANCE = "火抗",
    NATURE_RESISTANCE = "自然抗",
    FROST_RESISTANCE = "冰抗",
    SHADOW_RESISTANCE = "暗抗",
    ARCANE_RESISTANCE = "奥抗",
}

-- WoW Forever (1.60.1) rating-to-percent conversion denominators (for human-readable stat display)
G.RATING_PCT_DIV = {
    HIT_RATING = 10,
    SPELL_HIT_RATING = 10,
    CRIT_RATING = 14,
    SPELL_CRIT_RATING = 14,
    HASTE_RATING = 10,
    SPELL_HASTE_RATING = 10,
    DODGE_RATING = 12,
    PARRY_RATING = 15,
    BLOCK_RATING = 5,
    EXPERTISE_RATING = 10,
}

-- Format a real raw item stat nicely for list/tooltip display (never showing distorted weighted points!)
function G.FormatStatShort(stat, val)
    if not stat or type(val) ~= "number" or val == 0 then return nil end
    local lbl = G.statLabels[stat] or _G["ITEM_MOD_" .. stat .. "_SHORT"] or stat
    if stat == "DAMAGE_PER_SECOND" then
        return ("%s %.1f"):format(lbl, val)
    end
    local div = G.RATING_PCT_DIV[stat]
    if div then
        local pct = val / div
        local rounded = math.floor(pct * 10 + 0.5) / 10
        if math.abs(rounded - math.floor(rounded + 0.5)) < 0.05 then
            return ("%s %+d%%"):format(lbl, math.floor(rounded + 0.5))
        end
        return ("%s %+.1f%%"):format(lbl, rounded)
    end
    local iv = (val >= 0) and math.floor(val + 0.5) or math.ceil(val - 0.5)
    return ("%s %+d"):format(lbl, iv)
end

-- Calibrated 28-Spec Forever (1.60.1) Stat Weights
-- Aligned with DungeonsForeverGear (BisUI) armor-norm / speed / % upgrade model
-- and WoWSims Forever 1.0.23 rating ratios (Hit=10, Crit=14, Haste=10, Dodge=12, Parry=15, Block=5).
G.GEAR_SPECS = {
    -- WARRIOR
    {
        key = "WARRIOR:arms", class = "WARRIOR", spec = "arms", dfKey = "arms",
        name = "武器战士", short = "武器", role = "phys", tab = 1,
        profileKey = "str_2h", weaponMode = "melee_2h", speed = { 7.56, 3.3 },
        weights = {
            STRENGTH = 1.00, AGILITY = 0.77, STAMINA = 0.30, SPIRIT = 0.05,
            ATTACK_POWER = 0.45, HIT_RATING = 1.35, CRIT_RATING = 1.05, HASTE_RATING = 0.60,
            EXPERTISE_RATING = 1.10, WEAPON_DPS = 7.5, PHYSICAL_DAMAGE_DONE = 2.89, ARMOR = 0.004,
        },
    },
    {
        key = "WARRIOR:fury", class = "WARRIOR", spec = "fury", dfKey = "fury",
        name = "狂暴战士", short = "狂暴", role = "phys", tab = 2,
        profileKey = "str_dw", weaponMode = "melee_dw", speed = { 1.29, 2.4 },
        weights = {
            STRENGTH = 1.00, AGILITY = 0.75, STAMINA = 0.30, SPIRIT = 0.05,
            ATTACK_POWER = 0.45, HIT_RATING = 1.15, CRIT_RATING = 1.02, HASTE_RATING = 0.80,
            EXPERTISE_RATING = 1.10, WEAPON_DPS = 6.0, OFFHAND_DPS = 1.6, PHYSICAL_DAMAGE_DONE = 2.31, ARMOR = 0.004,
        },
    },
    {
        key = "WARRIOR:protection", class = "WARRIOR", spec = "protection", dfKey = "prot",
        name = "防护战士", short = "防战", role = "tank", tab = 3,
        profileKey = "tank_plate", weaponMode = "melee_1h", speed = { -0.29, 2.4 },
        weights = {
            STAMINA = 1.00, STRENGTH = 0.60, AGILITY = 0.50, SPIRIT = 0.05,
            ATTACK_POWER = 0.22, DEFENSE_SKILL_RATING = 1.15, DODGE_RATING = 0.55, PARRY_RATING = 0.40,
            BLOCK_RATING = 0.80, BLOCK_VALUE = 0.65, HIT_RATING = 0.65, CRIT_RATING = 0.35,
            HASTE_RATING = 0.25, EXPERTISE_RATING = 0.70, HEALTH_REGEN = 0.15,
            WEAPON_DPS = 3.5, PHYSICAL_DAMAGE_DONE = 1.35, ARMOR = 0.008,
        },
    },
    -- PALADIN
    {
        key = "PALADIN:holy", class = "PALADIN", spec = "holy", dfKey = "holy",
        name = "神圣骑士", short = "奶骑", role = "heal", tab = 1,
        profileKey = "healer", weaponMode = "healer",
        weights = {
            INTELLECT = 1.00, STAMINA = 0.30, SPIRIT = 0.45, AGILITY = 0.05,
            MANA_REGENERATION = 1.10, SPELL_HEALING_DONE = 0.45, SPELL_POWER = 0.50,
            CRIT_RATING = 0.35, SPELL_CRIT_RATING = 0.35, HASTE_RATING = 0.40, SPELL_HASTE_RATING = 0.40,
            HEALTH_REGEN = 0.04, ARMOR = 0.004,
        },
    },
    {
        key = "PALADIN:protection", class = "PALADIN", spec = "protection", dfKey = "prot",
        name = "防护骑士", short = "防骑", role = "tank", tab = 2,
        profileKey = "tank_plate", weaponMode = "melee_1h", speed = { -2.36, 2.4 },
        weights = {
            STAMINA = 1.00, STRENGTH = 0.40, AGILITY = 0.55, INTELLECT = 0.50, SPIRIT = 0.05,
            ATTACK_POWER = 0.15, SPELL_POWER = 0.45, SPELL_DAMAGE_DONE = 0.45, HOLY_DAMAGE_DONE = 0.45,
            MANA_REGENERATION = 0.85, DEFENSE_SKILL_RATING = 1.05, DODGE_RATING = 0.55, PARRY_RATING = 0.38,
            BLOCK_RATING = 1.05, BLOCK_VALUE = 0.40, HIT_RATING = 0.77, SPELL_HIT_RATING = 0.77,
            CRIT_RATING = 0.40, HASTE_RATING = 0.45, EXPERTISE_RATING = 0.55, HEALTH_REGEN = 0.15,
            WEAPON_DPS = 4.0, PHYSICAL_DAMAGE_DONE = 1.54, ARMOR = 0.008,
        },
    },
    {
        key = "PALADIN:retribution", class = "PALADIN", spec = "retribution", dfKey = "ret",
        name = "惩戒骑士", short = "惩戒", role = "phys", tab = 3,
        profileKey = "str_2h", weaponMode = "melee_2h", speed = { 9.39, 3.3 },
        weights = {
            STRENGTH = 1.00, AGILITY = 0.75, INTELLECT = 0.60, STAMINA = 0.30, SPIRIT = 0.05,
            ATTACK_POWER = 0.42, SPELL_POWER = 0.75, SPELL_DAMAGE_DONE = 0.75, HOLY_DAMAGE_DONE = 0.65,
            HIT_RATING = 1.35, SPELL_HIT_RATING = 1.35, CRIT_RATING = 1.10, SPELL_CRIT_RATING = 1.10,
            HASTE_RATING = 1.00, SPELL_HASTE_RATING = 1.00, EXPERTISE_RATING = 1.00, MANA_REGENERATION = 0.05,
            SPELL_PENETRATION = 0.25, WEAPON_DPS = 6.0, PHYSICAL_DAMAGE_DONE = 2.31, ARMOR = 0.004,
        },
    },
    -- HUNTER
    {
        key = "HUNTER:beastmastery", class = "HUNTER", spec = "beastmastery", dfKey = "bm",
        name = "兽王猎人", short = "兽王", role = "phys", tab = 1,
        profileKey = "ranged_agi", weaponMode = "ranged", speed = { 3.15, 2.8 },
        weights = {
            AGILITY = 1.00, INTELLECT = 0.64, STAMINA = 0.25, SPIRIT = 0.10, STRENGTH = 0.05,
            ATTACK_POWER = 0.42, RANGED_ATTACK_POWER = 0.42, HIT_RATING = 1.20, CRIT_RATING = 0.88,
            HASTE_RATING = 0.72, MANA_REGENERATION = 0.45, RANGED_DPS = 6.0, WEAPON_DPS = 1.5,
            PHYSICAL_DAMAGE_DONE = 1.80, ARMOR = 0.004,
        },
    },
    {
        key = "HUNTER:marksmanship", class = "HUNTER", spec = "marksmanship", dfKey = "mm",
        name = "射击猎人", short = "射击", role = "phys", tab = 2,
        profileKey = "ranged_agi", weaponMode = "ranged", speed = { 13.97, 2.8 },
        weights = {
            AGILITY = 1.00, INTELLECT = 0.64, STAMINA = 0.25, SPIRIT = 0.10, STRENGTH = 0.05,
            ATTACK_POWER = 0.45, RANGED_ATTACK_POWER = 0.45, HIT_RATING = 1.25, CRIT_RATING = 0.88,
            HASTE_RATING = 0.75, MANA_REGENERATION = 0.45, RANGED_DPS = 6.5, WEAPON_DPS = 1.5,
            PHYSICAL_DAMAGE_DONE = 2.00, ARMOR = 0.004,
        },
    },
    {
        key = "HUNTER:survival", class = "HUNTER", spec = "survival", dfKey = "surv",
        name = "生存猎人", short = "生存", role = "phys", tab = 3,
        profileKey = "ranged_agi", weaponMode = "ranged", speed = { 4.98, 2.8 },
        weights = {
            AGILITY = 1.00, STRENGTH = 0.28, INTELLECT = 0.48, STAMINA = 0.30, SPIRIT = 0.10,
            ATTACK_POWER = 0.48, RANGED_ATTACK_POWER = 0.42, HIT_RATING = 1.30, CRIT_RATING = 0.85,
            HASTE_RATING = 0.78, MANA_REGENERATION = 0.25, RANGED_DPS = 4.5, WEAPON_DPS = 4.5,
            PHYSICAL_DAMAGE_DONE = 2.00, ARMOR = 0.004,
        },
    },
    -- ROGUE
    {
        key = "ROGUE:assassination", class = "ROGUE", spec = "assassination", dfKey = "assa",
        name = "刺杀潜行者", short = "刺杀", role = "phys", tab = 1,
        profileKey = "agi_dw", weaponMode = "melee_dw", speed = { -1.87, 2.4 },
        weights = {
            AGILITY = 1.00, STRENGTH = 0.55, STAMINA = 0.30, SPIRIT = 0.05,
            ATTACK_POWER = 0.49, HIT_RATING = 1.35, CRIT_RATING = 0.98, HASTE_RATING = 0.93,
            EXPERTISE_RATING = 1.10, SPELL_PENETRATION = 0.30, WEAPON_DPS = 5.5, OFFHAND_DPS = 2.4,
            PHYSICAL_DAMAGE_DONE = 2.12, ARMOR = 0.004,
        },
    },
    {
        key = "ROGUE:combat", class = "ROGUE", spec = "combat", dfKey = "combat",
        name = "战斗潜行者", short = "战斗", role = "phys", tab = 2,
        profileKey = "agi_dw", weaponMode = "melee_dw", speed = { 7.58, 2.4 },
        weights = {
            AGILITY = 1.00, STRENGTH = 0.56, STAMINA = 0.30, SPIRIT = 0.05,
            ATTACK_POWER = 0.51, HIT_RATING = 1.23, CRIT_RATING = 0.87, HASTE_RATING = 0.88,
            EXPERTISE_RATING = 1.10, SPELL_PENETRATION = 0.10, WEAPON_DPS = 6.0, OFFHAND_DPS = 1.8,
            PHYSICAL_DAMAGE_DONE = 2.31, ARMOR = 0.004,
        },
    },
    {
        key = "ROGUE:subtlety", class = "ROGUE", spec = "subtlety", dfKey = "sub",
        name = "敏锐潜行者", short = "敏锐", role = "phys", tab = 3,
        profileKey = "agi_dw", weaponMode = "melee_dw", speed = { 10.82, 2.4 },
        weights = {
            AGILITY = 1.00, STRENGTH = 0.57, STAMINA = 0.30, SPIRIT = 0.05,
            ATTACK_POWER = 0.52, HIT_RATING = 1.10, CRIT_RATING = 0.84, HASTE_RATING = 0.74,
            EXPERTISE_RATING = 1.05, SPELL_PENETRATION = 0.08, WEAPON_DPS = 6.0, OFFHAND_DPS = 1.5,
            PHYSICAL_DAMAGE_DONE = 2.31, ARMOR = 0.004,
        },
    },
    -- PRIEST
    {
        key = "PRIEST:discipline", class = "PRIEST", spec = "discipline", dfKey = "disc",
        name = "戒律牧师", short = "戒律", role = "heal", tab = 1,
        profileKey = "healer", weaponMode = "healer",
        weights = {
            INTELLECT = 1.00, SPIRIT = 0.90, STAMINA = 0.30, AGILITY = 0.05,
            MANA_REGENERATION = 1.35, SPELL_HEALING_DONE = 0.50, SPELL_POWER = 0.54,
            CRIT_RATING = 0.48, SPELL_CRIT_RATING = 0.48, HASTE_RATING = 0.38, SPELL_HASTE_RATING = 0.38,
            HEALTH_REGEN = 0.04, ARMOR = 0.004,
        },
    },
    {
        key = "PRIEST:holy", class = "PRIEST", spec = "holy", dfKey = "holy",
        name = "神圣牧师", short = "神牧", role = "heal", tab = 2,
        profileKey = "healer", weaponMode = "healer",
        weights = {
            INTELLECT = 0.95, SPIRIT = 1.00, STAMINA = 0.30, AGILITY = 0.05,
            MANA_REGENERATION = 1.40, SPELL_HEALING_DONE = 0.52, SPELL_POWER = 0.55,
            CRIT_RATING = 0.40, SPELL_CRIT_RATING = 0.40, HASTE_RATING = 0.48, SPELL_HASTE_RATING = 0.48,
            HEALTH_REGEN = 0.04, ARMOR = 0.004,
        },
    },
    {
        key = "PRIEST:shadow", class = "PRIEST", spec = "shadow", dfKey = "shadow",
        name = "暗影牧师", short = "暗牧", role = "spell", tab = 3,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, SHADOW_DAMAGE_DONE = 0.95,
            INTELLECT = 0.45, STAMINA = 0.25, SPIRIT = 0.10, MANA_REGENERATION = 0.10,
            HIT_RATING = 1.15, SPELL_HIT_RATING = 1.15, CRIT_RATING = 0.85, SPELL_CRIT_RATING = 0.85,
            HASTE_RATING = 0.35, SPELL_HASTE_RATING = 0.35, SPELL_PENETRATION = 0.60,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    -- SHAMAN
    {
        key = "SHAMAN:elemental", class = "SHAMAN", spec = "elemental", dfKey = "ele",
        name = "元素萨满", short = "元素", role = "spell", tab = 1,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, NATURE_DAMAGE_DONE = 0.75, FIRE_DAMAGE_DONE = 0.32,
            INTELLECT = 0.55, STAMINA = 0.25, SPIRIT = 0.10, MANA_REGENERATION = 0.15,
            HIT_RATING = 1.10, SPELL_HIT_RATING = 1.10, CRIT_RATING = 0.65, SPELL_CRIT_RATING = 0.65,
            HASTE_RATING = 1.05, SPELL_HASTE_RATING = 1.05, SPELL_PENETRATION = 0.50,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    {
        key = "SHAMAN:enhancement", class = "SHAMAN", spec = "enhancement", dfKey = "enh",
        name = "增强萨满", short = "增强", role = "phys", tab = 2,
        profileKey = "str_2h", weaponMode = "melee_2h", speed = { 13.60, 2.4 },
        weights = {
            STRENGTH = 1.00, AGILITY = 0.60, INTELLECT = 0.80, STAMINA = 0.30, SPIRIT = 0.10,
            ATTACK_POWER = 0.45, SPELL_POWER = 0.55, SPELL_DAMAGE_DONE = 0.55,
            NATURE_DAMAGE_DONE = 0.35, FIRE_DAMAGE_DONE = 0.30,
            HIT_RATING = 1.30, SPELL_HIT_RATING = 1.30, CRIT_RATING = 1.05, SPELL_CRIT_RATING = 1.05,
            HASTE_RATING = 1.05, SPELL_HASTE_RATING = 1.05, EXPERTISE_RATING = 1.00,
            SPELL_PENETRATION = 0.40, MANA_REGENERATION = 0.05,
            WEAPON_DPS = 6.2, OFFHAND_DPS = 2.0, PHYSICAL_DAMAGE_DONE = 2.39, ARMOR = 0.004,
        },
    },
    {
        key = "SHAMAN:restoration", class = "SHAMAN", spec = "restoration", dfKey = "resto",
        name = "恢复萨满", short = "奶萨", role = "heal", tab = 3,
        profileKey = "healer", weaponMode = "healer",
        weights = {
            INTELLECT = 1.00, SPIRIT = 0.80, STAMINA = 0.30, AGILITY = 0.05,
            MANA_REGENERATION = 1.40, SPELL_HEALING_DONE = 0.52, SPELL_POWER = 0.56,
            CRIT_RATING = 0.38, SPELL_CRIT_RATING = 0.38, HASTE_RATING = 0.58, SPELL_HASTE_RATING = 0.58,
            HEALTH_REGEN = 0.04, ARMOR = 0.004,
        },
    },
    -- MAGE
    {
        key = "MAGE:arcane", class = "MAGE", spec = "arcane", dfKey = "arcane",
        name = "奥术法师", short = "奥法", role = "spell", tab = 1,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, ARCANE_DAMAGE_DONE = 0.95,
            FIRE_DAMAGE_DONE = 0.10, FROST_DAMAGE_DONE = 0.10,
            INTELLECT = 0.60, STAMINA = 0.25, SPIRIT = 0.10, MANA_REGENERATION = 0.15,
            HIT_RATING = 1.10, SPELL_HIT_RATING = 1.10, CRIT_RATING = 0.70, SPELL_CRIT_RATING = 0.70,
            HASTE_RATING = 0.75, SPELL_HASTE_RATING = 0.75, SPELL_PENETRATION = 0.35,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    {
        key = "MAGE:fire", class = "MAGE", spec = "fire", dfKey = "fire",
        name = "火焰法师", short = "火法", role = "spell", tab = 2,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, FIRE_DAMAGE_DONE = 0.95,
            ARCANE_DAMAGE_DONE = 0.15, FROST_DAMAGE_DONE = 0.25,
            INTELLECT = 0.48, STAMINA = 0.25, SPIRIT = 0.10, MANA_REGENERATION = 0.10,
            HIT_RATING = 1.15, SPELL_HIT_RATING = 1.15, CRIT_RATING = 0.82, SPELL_CRIT_RATING = 0.82,
            HASTE_RATING = 0.80, SPELL_HASTE_RATING = 0.80, SPELL_PENETRATION = 0.35,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    {
        key = "MAGE:frost", class = "MAGE", spec = "frost", dfKey = "frost",
        name = "冰霜法师", short = "冰法", role = "spell", tab = 3,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, FROST_DAMAGE_DONE = 0.95,
            ARCANE_DAMAGE_DONE = 0.12, FIRE_DAMAGE_DONE = 0.05,
            INTELLECT = 0.48, STAMINA = 0.25, SPIRIT = 0.10, MANA_REGENERATION = 0.10,
            HIT_RATING = 1.20, SPELL_HIT_RATING = 1.20, CRIT_RATING = 0.75, SPELL_CRIT_RATING = 0.75,
            HASTE_RATING = 0.75, SPELL_HASTE_RATING = 0.75, SPELL_PENETRATION = 0.35,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    -- WARLOCK
    {
        key = "WARLOCK:affliction", class = "WARLOCK", spec = "affliction", dfKey = "affli",
        name = "痛苦术士", short = "痛苦", role = "spell", tab = 1,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, SHADOW_DAMAGE_DONE = 0.92, FIRE_DAMAGE_DONE = 0.30,
            INTELLECT = 0.50, STAMINA = 0.30, SPIRIT = 0.10, MANA_REGENERATION = 0.10,
            HIT_RATING = 1.10, SPELL_HIT_RATING = 1.10, CRIT_RATING = 0.65, SPELL_CRIT_RATING = 0.65,
            HASTE_RATING = 0.78, SPELL_HASTE_RATING = 0.78, SPELL_PENETRATION = 0.35,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    {
        key = "WARLOCK:demonology", class = "WARLOCK", spec = "demonology", dfKey = "demo",
        name = "恶魔术士", short = "恶魔", role = "spell", tab = 2,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, SHADOW_DAMAGE_DONE = 0.82, FIRE_DAMAGE_DONE = 0.75,
            INTELLECT = 0.50, STAMINA = 0.35, SPIRIT = 0.10, MANA_REGENERATION = 0.10,
            HIT_RATING = 1.10, SPELL_HIT_RATING = 1.10, CRIT_RATING = 0.72, SPELL_CRIT_RATING = 0.72,
            HASTE_RATING = 0.72, SPELL_HASTE_RATING = 0.72, SPELL_PENETRATION = 0.35,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    {
        key = "WARLOCK:destruction", class = "WARLOCK", spec = "destruction", dfKey = "destro",
        name = "毁灭术士", short = "毁灭", role = "spell", tab = 3,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, SHADOW_DAMAGE_DONE = 0.85, FIRE_DAMAGE_DONE = 0.60,
            INTELLECT = 0.48, STAMINA = 0.30, SPIRIT = 0.10, MANA_REGENERATION = 0.10,
            HIT_RATING = 1.15, SPELL_HIT_RATING = 1.15, CRIT_RATING = 0.82, SPELL_CRIT_RATING = 0.82,
            HASTE_RATING = 0.82, SPELL_HASTE_RATING = 0.82, SPELL_PENETRATION = 0.35,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    -- DRUID
    {
        key = "DRUID:balance", class = "DRUID", spec = "balance", dfKey = "balance",
        name = "平衡德鲁伊", short = "鸟德", role = "spell", tab = 1,
        profileKey = "caster_dps", weaponMode = "caster",
        weights = {
            SPELL_POWER = 1.00, SPELL_DAMAGE_DONE = 1.00, ARCANE_DAMAGE_DONE = 0.62, NATURE_DAMAGE_DONE = 0.42,
            INTELLECT = 0.55, STAMINA = 0.25, SPIRIT = 0.10, MANA_REGENERATION = 0.15,
            HIT_RATING = 1.15, SPELL_HIT_RATING = 1.15, CRIT_RATING = 0.75, SPELL_CRIT_RATING = 0.75,
            HASTE_RATING = 0.90, SPELL_HASTE_RATING = 0.90, SPELL_PENETRATION = 0.35,
            HEALTH_REGEN = 0.03, ARMOR = 0.004,
        },
    },
    {
        key = "DRUID:feralcat", class = "DRUID", spec = "feralcat", dfKey = "cat",
        name = "野性猫德", short = "猫德", role = "phys", tab = 2,
        profileKey = "feral_dps", weaponMode = "feral",
        weights = {
            AGILITY = 1.00, STRENGTH = 0.90, STAMINA = 0.30, INTELLECT = 0.10, SPIRIT = 0.05,
            ATTACK_POWER = 0.38, FERAL_ATTACK_POWER = 0.38, HIT_RATING = 0.85, CRIT_RATING = 0.78,
            HASTE_RATING = 0.35, EXPERTISE_RATING = 0.90, MANA_REGENERATION = 0.05,
            WEAPON_DPS = 3.2, PHYSICAL_DAMAGE_DONE = 1.23, ARMOR = 0.004,
        },
    },
    {
        key = "DRUID:feralbear", class = "DRUID", spec = "feralbear", dfKey = "bear",
        name = "野性熊坦", short = "熊坦", role = "tank", tab = 2,
        profileKey = "tank_bear", weaponMode = "feral",
        weights = {
            STAMINA = 1.00, AGILITY = 0.55, STRENGTH = 0.42, INTELLECT = 0.10, SPIRIT = 0.05,
            ATTACK_POWER = 0.19, FERAL_ATTACK_POWER = 0.19, DEFENSE_SKILL_RATING = 0.85,
            DODGE_RATING = 0.45, HIT_RATING = 0.75, CRIT_RATING = 0.35, HASTE_RATING = 0.28,
            EXPERTISE_RATING = 0.65, HEALTH_REGEN = 0.15, MANA_REGENERATION = 0.05,
            WEAPON_DPS = 2.6, PHYSICAL_DAMAGE_DONE = 1.00, ARMOR = 0.012,
        },
    },
    {
        key = "DRUID:restoration", class = "DRUID", spec = "restoration", dfKey = "resto",
        name = "恢复德鲁伊", short = "奶德", role = "heal", tab = 3,
        profileKey = "healer", weaponMode = "healer",
        weights = {
            INTELLECT = 0.90, SPIRIT = 1.00, STAMINA = 0.30, AGILITY = 0.05,
            MANA_REGENERATION = 1.35, SPELL_HEALING_DONE = 0.54, SPELL_POWER = 0.58,
            CRIT_RATING = 0.38, SPELL_CRIT_RATING = 0.38, HASTE_RATING = 0.46, SPELL_HASTE_RATING = 0.46,
            HEALTH_REGEN = 0.04, ARMOR = 0.004,
        },
    },
}

G.GEAR_SPEC_BY_KEY = {}
G.GEAR_SPECS_BY_CLASS = {}
for _, sp in ipairs(G.GEAR_SPECS) do
    G.GEAR_SPEC_BY_KEY[sp.key] = sp
    G.GEAR_SPECS_BY_CLASS[sp.class] = G.GEAR_SPECS_BY_CLASS[sp.class] or {}
    G.GEAR_SPECS_BY_CLASS[sp.class][#G.GEAR_SPECS_BY_CLASS[sp.class] + 1] = sp
end

-- Legacy generic role profiles (retained for Leveling Supplies affinity & legacy DB migration)
G.profiles = {
    {
        key = "str_2h",
        name = "力量双手",
        desc = "武器战 / 惩戒骑 / 双手增强",
        weaponMode = "melee_2h",
        weights = G.GEAR_SPEC_BY_KEY["WARRIOR:arms"].weights,
    },
    {
        key = "str_dw",
        name = "力量双持",
        desc = "狂暴战 / 双持近战",
        weaponMode = "melee_dw",
        weights = G.GEAR_SPEC_BY_KEY["WARRIOR:fury"].weights,
    },
    {
        key = "agi_dw",
        name = "敏捷近战",
        desc = "潜行者 / 双持增强萨",
        weaponMode = "melee_dw",
        weights = G.GEAR_SPEC_BY_KEY["ROGUE:combat"].weights,
    },
    {
        key = "feral_dps",
        name = "野性输出",
        desc = "猎豹德鲁伊",
        weaponMode = "feral",
        weights = G.GEAR_SPEC_BY_KEY["DRUID:feralcat"].weights,
    },
    {
        key = "ranged_agi",
        name = "远程猎人",
        desc = "兽王 / 射击 / 生存猎人",
        weaponMode = "ranged",
        weights = G.GEAR_SPEC_BY_KEY["HUNTER:marksmanship"].weights,
    },
    {
        key = "caster_dps",
        name = "法术输出",
        desc = "法师 / 术士 / 暗牧 / 元素 / 平衡",
        weaponMode = "caster",
        weights = G.GEAR_SPEC_BY_KEY["MAGE:frost"].weights,
    },
    {
        key = "healer",
        name = "治疗续航",
        desc = "神圣 / 戒律 / 恢复萨 / 恢复德 / 奶骑",
        weaponMode = "healer",
        weights = G.GEAR_SPEC_BY_KEY["PALADIN:holy"].weights,
    },
    {
        key = "tank_plate",
        name = "盾牌坦克",
        desc = "防战 / 防骑",
        weaponMode = "melee_1h",
        weights = G.GEAR_SPEC_BY_KEY["WARRIOR:protection"].weights,
    },
    {
        key = "tank_bear",
        name = "巨熊坦克",
        desc = "野性熊坦（高护甲高耐敏）",
        weaponMode = "feral",
        weights = G.GEAR_SPEC_BY_KEY["DRUID:feralbear"].weights,
    },
}

G.profileByKey = {}
for idx, p in ipairs(G.profiles) do
    p.index = idx
    G.profileByKey[p.key] = idx
end

-- Legacy index migration (old 1..6 indices -> new keys)
G.legacyProfileMap = {
    [1] = "str_2h",
    [2] = "agi_dw",
    [3] = "ranged_agi",
    [4] = "caster_dps",
    [5] = "healer",
    [6] = "tank_plate",
}

-- Detect highest-invested talent tab (1, 2, or 3) across WoW Forever 1.60.1 (C_ClassTalents/C_Traits) & Classic APIs
local talentCache = { cfg = nil, tab = nil }

function G.InvalidateSpecCache()
    talentCache.cfg = nil
    talentCache.tab = nil
end

local function DetectTraitTreeColumn()
    local CT = _G.C_ClassTalents
    local T = _G.C_Traits
    if type(CT) ~= "table" or type(T) ~= "table" then return nil end
    local okCfg, configID = pcall(CT.GetActiveConfigID)
    if not okCfg or configID == nil then return nil end
    if talentCache.cfg == configID and talentCache.tab then
        return talentCache.tab
    end
    local okCI, ci = pcall(T.GetConfigInfo, configID)
    if not okCI or type(ci) ~= "table" or type(ci.treeIDs) ~= "table" then return nil end
    local treeID = ci.treeIDs[1]
    if not treeID then return nil end
    local okN, nodes = pcall(T.GetTreeNodes, treeID)
    if not okN or type(nodes) ~= "table" or #nodes < 3 then return nil end

    local pts, xs = {}, {}
    for i = 1, #nodes do
        local okI, n = pcall(T.GetNodeInfo, configID, nodes[i])
        if okI and type(n) == "table" then
            local x = tonumber(n.posX)
            if x then
                pts[#pts + 1] = { x = x, rp = tonumber(n.ranksPurchased) or 0 }
                xs[#xs + 1] = x
            end
        end
    end
    if #pts < 3 then return nil end
    table.sort(xs)
    local dedup = {}
    for i = 1, #xs do
        if dedup[#dedup] ~= xs[i] then dedup[#dedup + 1] = xs[i] end
    end
    if #dedup < 3 then return nil end

    local g1, g2, b1, b2 = -1, -1, nil, nil
    for i = 1, #dedup - 1 do
        local d = dedup[i + 1] - dedup[i]
        if d > g1 then
            g2, b2 = g1, b1
            g1, b1 = d, (dedup[i] + dedup[i + 1]) / 2
        elseif d > g2 then
            g2, b2 = d, (dedup[i] + dedup[i + 1]) / 2
        end
    end
    if not (b1 and b2) then return nil end
    if b2 < b1 then b1, b2 = b2, b1 end

    local sums = { 0, 0, 0 }
    for i = 1, #pts do
        local p = pts[i]
        local k = (p.x < b1 and 1) or (p.x < b2 and 2) or 3
        sums[k] = sums[k] + p.rp
    end
    local best, bi = 0, nil
    for k = 1, 3 do
        if sums[k] > best then best, bi = sums[k], k end
    end
    if bi then
        talentCache.cfg = configID
        talentCache.tab = bi
        return bi
    end
    return nil
end

function G.GetDominantTalentTab()
    local traitTab = DetectTraitTreeColumn()
    if traitTab then return traitTab end
    if C_SpecializationInfo and C_SpecializationInfo.GetSpecialization then
        local ok, specIdx = pcall(C_SpecializationInfo.GetSpecialization)
        if ok and type(specIdx) == "number" and specIdx >= 1 and specIdx <= 4 then
            return specIdx
        end
    end
    if GetSpecialization then
        local ok, specIdx = pcall(GetSpecialization)
        if ok and type(specIdx) == "number" and specIdx >= 1 and specIdx <= 4 then
            return specIdx
        end
    end
    if GetNumTalentTabs and GetTalentTabInfo then
        local bestTab, bestPts = nil, 0
        local numTabs = GetNumTalentTabs() or 0
        for t = 1, numTabs do
            local _, _, pts = GetTalentTabInfo(t)
            pts = tonumber(pts) or 0
            if pts > bestPts then
                bestPts = pts
                bestTab = t
            end
        end
        if bestTab and bestPts > 0 then return bestTab end
    end
    return nil
end

function G.CanPlayerDualWield(targetLevel)
    local _, class = UnitClass("player")
    local lv = targetLevel or UnitLevel("player") or 1
    local rule = G.classRules[class]
    if rule and rule.dualMinLevel and lv >= rule.dualMinLevel then
        return true
    end
    if CanDualWield and CanDualWield() then return true end
    if IsPlayerSpell and IsPlayerSpell(674) then return true end
    return false
end

local DEFAULT_GEAR_SPEC_BY_CLASS = {
    WARRIOR = "WARRIOR:fury",
    PALADIN = "PALADIN:retribution",
    HUNTER  = "HUNTER:marksmanship",
    ROGUE   = "ROGUE:combat",
    PRIEST  = "PRIEST:holy",
    SHAMAN  = "SHAMAN:elemental",
    MAGE    = "MAGE:frost",
    WARLOCK = "WARLOCK:destruction",
    DRUID   = "DRUID:feralcat",
}

local CLASS_TAB_GEAR_SPEC = {
    WARRIOR = { "WARRIOR:arms", "WARRIOR:fury", "WARRIOR:protection" },
    PALADIN = { "PALADIN:holy", "PALADIN:protection", "PALADIN:retribution" },
    HUNTER  = { "HUNTER:beastmastery", "HUNTER:marksmanship", "HUNTER:survival" },
    ROGUE   = { "ROGUE:assassination", "ROGUE:combat", "ROGUE:subtlety" },
    PRIEST  = { "PRIEST:discipline", "PRIEST:holy", "PRIEST:shadow" },
    SHAMAN  = { "SHAMAN:elemental", "SHAMAN:enhancement", "SHAMAN:restoration" },
    MAGE    = { "MAGE:arcane", "MAGE:fire", "MAGE:frost" },
    WARLOCK = { "WARLOCK:affliction", "WARLOCK:demonology", "WARLOCK:destruction" },
    DRUID   = { "DRUID:balance", "DRUID:feralcat", "DRUID:restoration", "DRUID:restoration" },
}

-- Map a legacy (class, profileKey) pair to its closest 28-spec key
function G.MapClassProfileToGearSpecKey(class, profileKey)
    if not class then return "WARRIOR:arms" end
    if class == "WARRIOR" then
        if profileKey == "tank_plate" then return "WARRIOR:protection" end
        if profileKey == "str_dw" then return "WARRIOR:fury" end
        return "WARRIOR:arms"
    elseif class == "PALADIN" then
        if profileKey == "healer" then return "PALADIN:holy" end
        if profileKey == "tank_plate" then return "PALADIN:protection" end
        return "PALADIN:retribution"
    elseif class == "HUNTER" then
        return "HUNTER:marksmanship"
    elseif class == "ROGUE" then
        return "ROGUE:combat"
    elseif class == "PRIEST" then
        if profileKey == "caster_dps" then return "PRIEST:shadow" end
        return "PRIEST:holy"
    elseif class == "SHAMAN" then
        if profileKey == "healer" then return "SHAMAN:restoration" end
        if profileKey == "str_2h" or profileKey == "agi_dw" or profileKey == "str_dw" then return "SHAMAN:enhancement" end
        return "SHAMAN:elemental"
    elseif class == "MAGE" then
        return "MAGE:frost"
    elseif class == "WARLOCK" then
        return "WARLOCK:destruction"
    elseif class == "DRUID" then
        if profileKey == "tank_bear" then return "DRUID:feralbear" end
        if profileKey == "feral_dps" then return "DRUID:feralcat" end
        if profileKey == "caster_dps" then return "DRUID:balance" end
        return "DRUID:restoration"
    end
    return DEFAULT_GEAR_SPEC_BY_CLASS[class] or "WARRIOR:arms"
end

-- Auto-detect the exact 28-spec key for the player's current class + talent tree
function G.DetectBestGearSpecKey()
    local _, class = UnitClass("player")
    if not class then return "WARRIOR:arms" end
    local tab = G.GetDominantTalentTab()
    local list = CLASS_TAB_GEAR_SPEC[class]
    local detected = (list and tab and list[tab]) or DEFAULT_GEAR_SPEC_BY_CLASS[class] or "WARRIOR:arms"
    if class == "DRUID" and (detected == "DRUID:feralcat" or tab == 2) then
        if AllSetDB and (AllSetDB.gearSpecKey == "DRUID:feralbear" or AllSetDB.profileKey == "tank_bear") then
            return "DRUID:feralbear"
        end
        if GetShapeshiftFormID then
            local ok, formID = pcall(GetShapeshiftFormID)
            if ok and (formID == 5 or formID == 8) then
                return "DRUID:feralbear"
            end
        end
    end
    if not tab and AllSetDB and AllSetDB.profileKey then
        return G.MapClassProfileToGearSpecKey(class, AllSetDB.profileKey)
    end
    return detected
end

-- Auto-detect the most suitable legacy profile key for the player's current class + talent spec + level
function G.DetectBestProfileKey()
    local spKey = G.DetectBestGearSpecKey()
    local sp = G.GEAR_SPEC_BY_KEY[spKey]
    if sp and sp.profileKey then
        if sp.key == "WARRIOR:fury" and not G.CanPlayerDualWield() then
            return "str_2h"
        end
        if sp.key == "SHAMAN:enhancement" and G.CanPlayerDualWield() then
            return "agi_dw"
        end
        return sp.profileKey
    end
    return "str_2h"
end

-- Determine primary armor subclass (1=Cloth, 2=Leather, 3=Mail, 4=Plate) for current class AT targetLevel
function G.GetPrimaryArmorType(class, targetLevel)
    local rule = G.classRules[class]
    if not rule then return nil end
    local lv = targetLevel or UnitLevel("player") or 1
    if lv >= 40 then
        return rule.maxArmorAt40
    end
    return rule.maxArmorBefore40
end

-------------------------------------------------------------------------------
-- Equipment Scoring, Armor Normalization, Speed, % Upgrade & Paired-Slot Solver
-------------------------------------------------------------------------------
G.equipped = {}
G.chosen = {}
G.slotGain = {}
G.slotPct = {}
G.slotCost = {}
G.slotArmorRef = {}

function G.GetActiveGearSpec()
    local db = AllSetDB
    local key = db and db.gearSpecKey
    if db and db.autoProfile then
        key = G.DetectBestGearSpecKey()
    elseif not key or not G.GEAR_SPEC_BY_KEY[key] then
        local _, cls = UnitClass("player")
        key = (db and db.profileKey and G.MapClassProfileToGearSpecKey(cls, db.profileKey)) or G.DetectBestGearSpecKey()
    end
    return G.GEAR_SPEC_BY_KEY[key] or G.GEAR_SPECS[1]
end

function G.GetActiveProfile()
    local db = AllSetDB
    local key = db and db.profileKey
    local idx = key and G.profileByKey[key]
    return G.profiles[idx or 1]
end

function G.GetTargetLevel()
    local playerLv = UnitLevel("player") or 1
    local db = AllSetDB
    if not db or db.followLevel then
        return playerLv, true
    end
    local preview = tonumber(db.previewLevel) or playerLv
    preview = math.max(1, math.min(60, math.floor(preview)))
    return preview, false
end

function G.GetSpecWeaponMode(specOrProfile, targetLevel)
    if not specOrProfile then return "melee_2h" end
    local mode = specOrProfile.weaponMode or "melee_2h"
    if specOrProfile.key == "SHAMAN:enhancement" and G.CanPlayerDualWield(targetLevel) then
        return "melee_dw"
    end
    if specOrProfile.key == "WARRIOR:fury" and not G.CanPlayerDualWield(targetLevel) then
        return "melee_2h"
    end
    return mode
end

-- Exact DungeonsForeverGear percentage upgrade floor & rounding
function G.ScoreFloor(targetLevel)
    local lv = math.max(1, math.min(60, tonumber(targetLevel) or UnitLevel("player") or 60))
    return 0.5 + 0.0625 * lv
end

function G.ScorePct(delta, baseScore, targetLevel)
    if type(delta) ~= "number" or type(baseScore) ~= "number" or baseScore <= 0 then
        return nil
    end
    local denom = math.max(baseScore, G.ScoreFloor(targetLevel))
    local p = (delta / denom) * 100
    return (p < 0) and math.ceil(p - 0.5) or math.floor(p + 0.5)
end

-- Optional zero-dependency P1 Pre-BIS rank tag when DungeonsForeverGear is installed
function G.GetPreBisRank(itemID, spec)
    if not itemID or not spec or not spec.class or not spec.dfKey then return nil end
    local dfns = _G.DF_NS
    local br = type(dfns) == "table" and dfns.BisRank or nil
    local clsTbl = br and br[spec.class:lower()]
    local spTbl = clsTbl and clsTbl[spec.dfKey]
    if type(spTbl) ~= "table" then return nil end
    local best = nil
    for _, list in pairs(spTbl) do
        if type(list) == "table" then
            for i = 1, #list do
                local row = list[i]
                if type(row) == "table" and row[1] == itemID then
                    local rk = tonumber(row[2]) or 99
                    if not best or rk < best then best = rk end
                end
            end
        end
    end
    return best
end

-- Lazy cached weapon speed reader via C_TooltipInfo (zero scan lag, safe fallback)
local weaponSpeedCache = {}
function G.GetWeaponSpeed(item)
    if not item or item.classID ~= 2 then return nil end
    local id = item.id
    if id and weaponSpeedCache[id] ~= nil then
        return weaponSpeedCache[id] or nil
    end
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
    local ref = item.link or (id and ("item:" .. tostring(id)))
    if not ref then return nil end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, ref)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local spd = nil
    for i = 2, math.min(8, #data.lines) do
        local ln = data.lines[i]
        if type(ln) == "table" then
            local rt = ln.rightText
            local lt = ln.leftText
            if type(rt) == "string" then
                spd = tonumber(rt:match("速度%s*([%d%.]+)")) or tonumber(rt:match("Speed%s*([%d%.]+)"))
            end
            if not spd and type(lt) == "string" then
                spd = tonumber(lt:match("速度%s*([%d%.]+)")) or tonumber(lt:match("Speed%s*([%d%.]+)"))
            end
            if spd and spd > 0 and spd < 10 then break end
        end
    end
    if id then weaponSpeedCache[id] = spd or false end
    return spd
end

-- Reject pure-armor items with no real stats (mirrors DungeonsForeverGear BG.StatlessArmor)
function G.IsStatlessArmor(stats)
    if type(stats) ~= "table" then return true end
    local hasArmor = false
    for k, v in pairs(stats) do
        if type(v) == "number" and v > 0 then
            if k == "ARMOR" then
                hasArmor = true
            else
                return false
            end
        end
    end
    return hasArmor or (not next(stats))
end

local MAIN_OFFSTAT_KEYS = {
    STRENGTH = true, AGILITY = true, INTELLECT = true, SPIRIT = true,
    ATTACK_POWER = true, RANGED_ATTACK_POWER = true, FERAL_ATTACK_POWER = true,
    SPELL_POWER = true, SPELL_DAMAGE_DONE = true, SPELL_HEALING_DONE = true,
    ARCANE_DAMAGE_DONE = true, FIRE_DAMAGE_DONE = true, FROST_DAMAGE_DONE = true,
    NATURE_DAMAGE_DONE = true, SHADOW_DAMAGE_DONE = true, HOLY_DAMAGE_DONE = true,
}

local SECONDARY_USEFUL_KEYS = {
    HIT_RATING = true, SPELL_HIT_RATING = true, CRIT_RATING = true, SPELL_CRIT_RATING = true,
    HASTE_RATING = true, SPELL_HASTE_RATING = true, EXPERTISE_RATING = true,
    DEFENSE_SKILL_RATING = true, DODGE_RATING = true, PARRY_RATING = true,
    BLOCK_RATING = true, BLOCK_VALUE = true, MANA_REGENERATION = true,
    HEALTH_REGEN = true, SPELL_PENETRATION = true, PHYSICAL_DAMAGE_DONE = true,
    RESILIENCE_RATING = true,
}

-- Compute contextual score of an item in a specific slot (1..17)
-- Uses DungeonsForeverGear armor normalization, weapon speed, off-stat guard, and 28-spec weights.
function G.ScoreItemForSlot(item, specOrProfile, slotIndex, breakdown, armorRef)
    local stats = item and item.stats
    if type(stats) ~= "table" or G.IsStatlessArmor(stats) then return 0 end

    local spec = specOrProfile or G.GetActiveGearSpec()
    local weights = spec.weights
    if not weights then return 0 end
    local mode = G.GetSpecWeaponMode(spec)

    -- Off-stat guard (blocks e.g. +Int/+Spi plate for Warriors, +Fire cloth for Frost Mages, +Str for Healers)
    local usefulCnt, wrongCnt = 0, 0
    for stat, val in pairs(stats) do
        if type(val) == "number" and val > 0 then
            local w = weights[stat] or 0
            if stat == "DAMAGE_PER_SECOND" then
                local dpsW = 0
                if slotIndex == 17 then
                    dpsW = (mode == "ranged") and (weights.RANGED_DPS or weights.WEAPON_DPS or 0) or ((item.subClassID == 19) and 0.12 or 0)
                elseif slotIndex == 16 then
                    dpsW = (mode == "melee_dw" and item.offWeapon) and (weights.OFFHAND_DPS or (weights.WEAPON_DPS or 0) * 0.35) or 0
                elseif slotIndex == 15 then
                    dpsW = (mode ~= "caster" and mode ~= "healer") and (weights.WEAPON_DPS or 0) or 0
                end
                if dpsW > 0 then usefulCnt = usefulCnt + 1 end
            elseif MAIN_OFFSTAT_KEYS[stat] then
                if w >= 0.25 then
                    usefulCnt = usefulCnt + 1
                elseif w < 0.15 then
                    wrongCnt = wrongCnt + 1
                end
            elseif SECONDARY_USEFUL_KEYS[stat] then
                if w > 0 then usefulCnt = usefulCnt + 1 end
            elseif stat == "STAMINA" and w >= 0.80 then
                usefulCnt = usefulCnt + 1
            end
        end
    end
    if wrongCnt > 0 and usefulCnt == 0 then
        return 0
    end

    local total = 0
    local appliedDps = 0
    local effArmorRef = armorRef
    if not effArmorRef and (stats.ARMOR or 0) > 0 then
        local lv = G.GetTargetLevel and G.GetTargetLevel() or (UnitLevel("player") or 60)
        effArmorRef = math.max(stats.ARMOR, 4 * math.max(1, math.min(60, lv)))
    end

    for stat, val in pairs(stats) do
        if type(val) == "number" and val ~= 0 then
            local w = weights[stat] or 0
            local pts = 0
            if stat == "DAMAGE_PER_SECOND" then
                if slotIndex == 17 then
                    if mode == "ranged" then
                        w = weights.RANGED_DPS or weights.WEAPON_DPS or 0
                    elseif item.subClassID == 19 and (mode == "caster" or mode == "healer") then
                        w = 0.12
                    else
                        w = 0
                    end
                elseif slotIndex == 16 then
                    if mode == "melee_dw" and item.offWeapon then
                        w = weights.OFFHAND_DPS or ((weights.WEAPON_DPS or 0) * 0.35)
                    else
                        w = 0
                    end
                elseif slotIndex == 15 then
                    if mode == "melee_2h" then
                        w = weights.WEAPON_DPS or 0
                        if item.twoHand then w = w * 1.15 end
                    elseif mode == "melee_dw" or mode == "melee_1h" or mode == "feral" or mode == "ranged" then
                        w = weights.WEAPON_DPS or 0
                    else
                        w = 0
                    end
                else
                    w = 0
                end
                if val > 0 and w > 0 then
                    pts = val * w
                    appliedDps = val
                end
            elseif stat == "ARMOR" then
                if val > 0 and w > 0 then
                    if effArmorRef and effArmorRef > 0 then
                        pts = (val / effArmorRef) * 12.0 * (w / 0.008)
                    else
                        pts = val * w
                    end
                end
            else
                if w > 0 then
                    pts = val * w
                end
            end

            if pts ~= 0 then
                total = total + pts
                if breakdown and val > 0 then
                    breakdown[#breakdown + 1] = {
                        stat = stat,
                        name = G.statLabels[stat] or _G["ITEM_MOD_" .. stat .. "_SHORT"] or stat,
                        value = val,
                        points = pts,
                        formatted = G.FormatStatShort(stat, val),
                    }
                end
            end
        end
    end

    -- Weapon speed adjustment for main-hand / hunter ranged weapons (mirrors DungeonsForeverGear SPEED_TABLE)
    if appliedDps > 0 and spec.speed and (slotIndex == 15 or (slotIndex == 17 and mode == "ranged")) then
        local sw = spec.speed[1] or 0
        if sw ~= 0 and not (spec.class == "HUNTER" and slotIndex ~= 17) then
            local spd = G.GetWeaponSpeed(item)
            if type(spd) == "number" and spd > 0 then
                local ref = spec.speed[2] or (item.twoHand and 3.3 or (slotIndex == 17 and 2.8 or 2.4))
                if spec.key == "SHAMAN:enhancement" and item.twoHand then ref = 3.3 end
                local bonus = math.max(-25, math.min(25, (spd - ref) * 10 * sw))
                total = total + bonus
            end
        end
    end

    if total < 0 then total = 0 end

    if breakdown then
        table.sort(breakdown, function(a, b)
            if math.abs(a.points - b.points) > 0.001 then return a.points > b.points end
            return a.name < b.name
        end)
    end
    return total
end

-- Evaluate an item across ALL specs of the player's class (for multi-spec hover tooltip, mirroring DungeonsForeverGear!)
function G.ScoreItemAllClassSpecs(item, slotIndex)
    if not item then return nil end
    local _, playerClass = UnitClass("player")
    local classSpecs = G.GEAR_SPECS_BY_CLASS[playerClass]
    if not classSpecs or #classSpecs == 0 then return nil end

    local targetLv = G.GetTargetLevel()
    local isPair = (slotIndex == 11 or slotIndex == 12 or slotIndex == 13 or slotIndex == 14)
    local leftSlot = isPair and ((slotIndex == 11 or slotIndex == 12) and 11 or 13) or slotIndex
    local rightSlot = isPair and (leftSlot + 1) or nil

    local eq1 = G.equipped and G.equipped[leftSlot]
    local eq2 = rightSlot and G.equipped and G.equipped[rightSlot] or nil
    local itemArmor = (item.stats and item.stats.ARMOR) or 0
    local eqArmor = math.max((eq1 and eq1.stats and eq1.stats.ARMOR) or 0, (eq2 and eq2.stats and eq2.stats.ARMOR) or 0)
    local armorRef = (itemArmor > 0 or eqArmor > 0) and math.max(itemArmor, eqArmor, 4 * math.max(1, math.min(60, targetLv))) or nil

    local rows = {}
    for i = 1, #classSpecs do
        local sp = classSpecs[i]
        local mode = G.GetSpecWeaponMode(sp, targetLv)
        local skip = (item.twoHand and mode == "melee_1h")
            or (item.loc == "HOLDABLE" and mode ~= "caster" and mode ~= "healer")
        if not skip then
            local my = G.ScoreItemForSlot(item, sp, leftSlot, nil, armorRef)
            if my > 0 then
                if isPair then
                    local bs1 = eq1 and G.ScoreItemForSlot(eq1, sp, leftSlot, nil, armorRef) or 0
                    local bs2 = eq2 and G.ScoreItemForSlot(eq2, sp, rightSlot, nil, armorRef) or 0
                    local d1, d2 = my - bs1, my - bs2
                    local p1 = bs1 > 0 and G.ScorePct(d1, bs1, targetLv) or nil
                    local p2 = bs2 > 0 and G.ScorePct(d2, bs2, targetLv) or nil
                    local bestPct = p1
                    if p2 and (not bestPct or p2 > bestPct) then bestPct = p2 end
                    rows[#rows + 1] = {
                        spec = sp, isPair = true, score = my,
                        p1 = p1, d1 = d1, empty1 = (bs1 <= 0),
                        p2 = p2, d2 = d2, empty2 = (bs2 <= 0),
                        pct = bestPct, delta = math.max(d1, d2),
                    }
                else
                    local bs = 0
                    if slotIndex == 15 and item.twoHand then
                        local b15 = G.equipped and G.equipped[15] and G.ScoreItemForSlot(G.equipped[15], sp, 15, nil, armorRef) or 0
                        local b16 = G.equipped and G.equipped[16] and G.ScoreItemForSlot(G.equipped[16], sp, 16, nil, armorRef) or 0
                        bs = b15 + b16
                    else
                        bs = eq1 and G.ScoreItemForSlot(eq1, sp, slotIndex, nil, armorRef) or 0
                    end
                    local delta = my - bs
                    local pct = bs > 0 and G.ScorePct(delta, bs, targetLv) or nil
                    rows[#rows + 1] = {
                        spec = sp, isPair = false, score = my,
                        pct = pct, delta = delta, empty = (bs <= 0),
                    }
                end
            end
        end
    end
    return #rows > 0 and rows or nil
end

-- Check whether current character can & should equip item in `slotIndex` at `targetLevel`
function G.IsItemEligibleForSlot(item, slotIndex, targetLevel, playerClass, primaryArmorOnly, specOrProfile)
    local req = item.reqLevel or 0
    if req > targetLevel then return false end

    -- Class restriction check (e.g., Tier 1 BoE belts/bracers, class trinkets/books)
    if item.classes and not item.classes[playerClass] then
        return false
    end

    local rule = G.classRules[playerClass]
    if not rule then return true end

    local mode = G.GetSpecWeaponMode(specOrProfile, targetLevel)
    local classID, subClassID = item.classID, item.subClassID

    if classID == 2 then
        -- Weapon proficiency check
        if subClassID and not rule.weapons[subClassID] then
            return false
        end
        -- Tank 1H+Shield spec skips 2H weapons
        if mode == "melee_1h" and item.twoHand then
            return false
        end
        -- Slot 16 weapon requires Dual Wield capability & dual-wield spec
        if slotIndex == 16 and item.offWeapon then
            if not G.CanPlayerDualWield(targetLevel) or mode ~= "melee_dw" then
                return false
            end
        end
        return true
    elseif classID == 4 then
        local loc = item.loc
        -- Cloaks share subClassID=1 (Cloth) in WoW API, usable by all classes
        if loc == "CLOAK" or slotIndex == 4 then
            return true
        end
        -- Held in Off-hand caster items: only relevant for caster / healer specs
        if loc == "HOLDABLE" then
            return mode == "caster" or mode == "healer"
        end
        -- Shields
        if subClassID == 6 or loc == "SHIELD" then
            if not rule.shield then return false end
            if mode == "melee_2h" or mode == "melee_dw" or mode == "ranged" or mode == "feral" then
                return false
            end
            return true
        end
        -- Relics (Libram=7, Idol=8, Totem=9)
        if subClassID == 7 or subClassID == 8 or subClassID == 9 or loc == "RELIC" then
            return rule.relic == subClassID
        end
        -- Standard Armor Slots (Cloth=1, Leather=2, Mail=3, Plate=4)
        if subClassID and subClassID >= 1 and subClassID <= 4 and G.armorTypeSlots[slotIndex] then
            local maxArmor = G.GetPrimaryArmorType(playerClass, targetLevel)
            if maxArmor and subClassID > maxArmor then
                return false
            end
            if primaryArmorOnly and maxArmor and subClassID ~= maxArmor then
                return false
            end
        end
        return true
    end

    return true
end

-- Read player's currently equipped 17 slots and score them under `specOrProfile`
function G.ReadEquippedGear(specOrProfile, slotArmorRefs)
    local equipped = {}
    local uniqueFn = C_Item.GetItemUniquenessByID or C_Item.GetItemUniqueness or GetItemUniqueness
    local spec = specOrProfile or G.GetActiveGearSpec()

    for slotIndex = 1, #G.slots do
        local invSlot = G.inventorySlots[slotIndex]
        local link = GetInventoryItemLink("player", invSlot)
        if link then
            local id, _, _, invType, icon, classID, subClassID = C_Item.GetItemInfoInstant(link)
            local baseName, _, quality, ilvl, minLevel = C_Item.GetItemInfo(link)
            local rawStats = C_Item.GetItemStats(link)
            local stats = G.NormalizeStats(rawStats)
            if (not stats or G.IsStatlessArmor(stats)) and G.ScanTooltipStatsFallback then
                local tipStats = G.ScanTooltipStatsFallback(link, true)
                if tipStats then
                    stats = stats or {}
                    for k, v in pairs(tipStats) do
                        if not stats[k] or v > stats[k] then stats[k] = v end
                    end
                end
            end
            local loc = invType and invType:gsub("^INVTYPE_", "") or ""
            local dispName = link:match("|h%[(.-)%]|h") or baseName or ""
            local detailedIlvl = (C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link)) or ilvl or 0

            local group = nil
            if uniqueFn and id then
                local only, category, limit, grp = uniqueFn(id)
                if category and (limit or 1) == 1 then
                    group = "cat:" .. tostring(grp or category)
                elseif only then
                    group = "item:" .. tostring(id)
                end
            end

            local eqItem = {
                isEquipped = true,
                id = id,
                link = link,
                name = dispName,
                baseName = baseName or dispName,
                icon = icon or GetInventoryItemTexture("player", invSlot),
                quality = quality or 1,
                ilvl = detailedIlvl,
                reqLevel = minLevel or 0,
                loc = loc,
                classID = classID,
                subClassID = subClassID,
                twoHand = (loc == "2HWEAPON"),
                offWeapon = (loc == "WEAPON" or loc == "WEAPONOFFHAND"),
                group = group,
                stats = stats or {},
                price = 0,
                qty = 1,
            }
            local aref = slotArmorRefs and slotArmorRefs[slotIndex] or nil
            eqItem.score = G.ScoreItemForSlot(eqItem, spec, slotIndex, nil, aref)
            equipped[slotIndex] = eqItem
        end
    end
    return equipped
end

-- Jointly solve paired slots (11&12 Rings, 13&14 Trinkets, 15&16 Weapons)
-- Considers keeping currently equipped items (cost = 0) vs buying 1 or 2 AH upgrades!
local function SolveBestPair(leftCandidates, rightCandidates, eqLeft, eqRight, lockA, lockB)
    local function Pool(list, equipped)
        local out = {}
        if equipped then out[1] = { item = equipped, score = equipped.score or 0, isEq = true } end
        -- Keep a one-handed alternative even when many higher-ranked two-handers fill the shortlist.
        local hasOneHand = false
        for _, cand in ipairs(list) do
            if not cand.alreadyUnique and (#out < 26 or (not hasOneHand and not cand.item.twoHand)) then
                out[#out + 1] = cand
                if not cand.item.twoHand then hasOneHand = true end
            end
            if #out >= 26 and hasOneHand then break end
        end
        return out
    end
    local leftPool, rightPool = Pool(leftCandidates, eqLeft), Pool(rightCandidates, eqRight)
    if lockA then leftPool = { lockA } end
    if lockB then rightPool = { lockB } end

    local baseScore = (eqLeft and eqLeft.score or 0) + (eqRight and eqRight.score or 0)
    local bestA, bestB = eqLeft, eqRight
    local bestScore, bestCost = (lockA or lockB) and -math.huge or baseScore, 0

    local function Conflicts(itemA, itemB)
        if not itemA or not itemB then return false end
        if itemA.twoHand or itemB.twoHand then return true end
        if itemA.group and itemA.group == itemB.group then return true end
        return false
    end

    local function PairCost(candA, candB)
        local costA = (candA and not candA.isEq) and (candA.item.price or 0) or 0
        local costB = (candB and not candB.isEq) and (candB.item.price or 0) or 0
        if candA and candB and not candA.isEq and not candB.isEq and candA.item == candB.item then
            if not candA.item.second or ((AllSetDB.maxItemGold or 0) > 0 and candA.item.second > AllSetDB.maxItemGold * 10000) then return nil end
            costB = candA.item.second
        end
        return costA + costB
    end

    local function TryPair(candA, candB)
        if not candA and candB and eqLeft and eqLeft.twoHand then return end
        if (lockA and candA ~= lockA) or (lockB and candB ~= lockB) then return end
        local itemA = candA and candA.item or nil
        local itemB = candB and candB.item or nil
        if Conflicts(itemA, itemB) then return end
        local cost = PairCost(candA, candB)
        if not cost then return end
        local s = (candA and candA.score or 0) + (candB and candB.score or 0)
        if s > bestScore + 0.01 or (math.abs(s - bestScore) <= 0.01 and cost < bestCost) then
            bestA, bestB = itemA, itemB
            bestScore, bestCost = s, cost
        end
    end

    for _, a in ipairs(leftPool) do
        TryPair(a, nil)
        if not a.item.twoHand then
            for _, b in ipairs(rightPool) do
                TryPair(a, b)
            end
        end
    end
    for _, b in ipairs(rightPool) do
        if not b.item.twoHand then
            TryPair(nil, b)
        end
    end

    if bestScore == -math.huge then return nil, nil, nil end
    if eqLeft and bestB == eqLeft and bestA ~= eqLeft then
        bestA, bestB = bestB, bestA
    elseif eqRight and bestA == eqRight and bestB ~= eqRight then
        bestA, bestB = bestB, bestA
    end

    return bestA, bestB, bestScore - baseScore, bestCost
end

-- SavedVariables stores these columns as array entries instead of allocating
-- a large string-keyed hash for every auction variant. Column positions are
-- part of the save format; append new columns rather than reordering them.
G.catalogVersion = 3
local gearColumns = {}
for i, field in ipairs({
    "id", "link", "name", "key", "price", "qty", "loc", "reqLevel", "stats", "baseName",
    "icon", "quality", "classID", "subClassID", "ilvl", "twoHand", "offWeapon", "second", "group", "classes",
}) do gearColumns[field] = i end
local gearRow = {
    __index = function(row, field)
        local i = gearColumns[field]
        if i then return rawget(row, i) end
    end,
    __newindex = function(row, field, value)
        rawset(row, gearColumns[field] or field, value)
    end,
}

function G.NewAuctionGearItem(item, key, price, qty, second)
    return setmetatable({item.id, item.link, item.name, key, price, qty, item.loc, item.reqLevel,
        item.stats, item.baseName, item.icon, item.quality, item.classID, item.subClassID, item.ilvl,
        item.twoHand, item.offWeapon, second, item.group, item.classes}, gearRow)
end

local function CompactGearItem(item)
    if type(item) ~= "table" or getmetatable(item) == gearRow then return item end
    if type(rawget(item, 1)) == "number" and rawget(item, "id") == nil then
        -- Lua does not persist metatables between sessions.
        return setmetatable(item, gearRow)
    end
    if type(item.id) ~= "number" then return item end
    local row = G.NewAuctionGearItem(item, item.key, item.price, item.qty, item.second)
    for field, value in pairs(item) do
        if not gearColumns[field] then
            if type(field) == "number" then return item end
            row[field] = value
        end
    end
    return row
end

function G.RestoreAuctionCatalog()
    local account, fallback = AllSetGlobalDB, AllSetDB._catalogFallback
    if type(fallback) == "table" then
        if type(fallback.items) == "table" and next(fallback.items)
            and (not next(account.items) or (fallback.scanned or 0) > (account.scanned or 0)) then
            for _, field in ipairs({"items", "scanned", "gearVerifiedAt", "fullGearScannedAt", "rawCount", "missing"}) do
                account[field] = fallback[field]
            end
        end
        for field, stamp in pairs({consumables = "consumablesScannedAt", browsePrices = "browseScannedAt"}) do
            if fallback[field] and (not account[field] or (fallback[stamp] or 0) > (account[stamp] or 0)) then
                account[field], account[stamp] = fallback[field], fallback[stamp]
            end
        end
        account.lastReplicateAt = math.max(account.lastReplicateAt or 0, fallback.lastReplicateAt or 0)
    end
    for key, item in pairs(account.items) do account.items[key] = CompactGearItem(item) end
    account.version = G.catalogVersion
    AllSetDB._catalogFallback = nil
end

function G.GetCatalogDB()
    if AllSetGlobalDB and AllSetGlobalDB.items and next(AllSetGlobalDB.items) then
        return AllSetGlobalDB
    end
    if AllSetDB and AllSetDB._catalogFallback and AllSetDB._catalogFallback.items then
        return AllSetDB._catalogFallback
    end
    AllSetGlobalDB = AllSetGlobalDB or { version = G.catalogVersion, items = {} }
    return AllSetGlobalDB
end

-- Build per-slot candidate wrapper rows, compute slot-normalized scores & % upgrades, and solve optimal outfit
function G.Rank(keepCandidates)
    if not AllSetDB then return end
    local db = AllSetDB
    local gdb = G.GetCatalogDB()
    local spec = G.GetActiveGearSpec()
    local targetLevel = G.GetTargetLevel()
    local _, playerClass = UnitClass("player")
    local primaryOnly = db.primaryArmorOnly and true or false
    local hideLow = db.hideLowLevel and true or false
    local blueEpicOnly = db.blueEpicOnly and true or false
    local maxCopper = (tonumber(db.maxItemGold) or 0) * 10000

    local equipped = G.ReadEquippedGear(spec)
    local lowCutoff = math.max(1, targetLevel - 12)
    local armorFloor = 4 * math.max(1, math.min(60, targetLevel))

    -- Pass 1: Collect eligible items per slot and determine shared per-slot armorRef (identical scale for all items in slot!)
    local eligibleBySlot = {}
    local slotArmorRef = {}
    for s = 1, #G.slots do
        eligibleBySlot[s] = {}
        local eqArmor = (equipped[s] and equipped[s].stats and equipped[s].stats.ARMOR) or 0
        slotArmorRef[s] = math.max(eqArmor, armorFloor)
    end

    for _, item in pairs(gdb.items or {}) do
        local slots = G.locations[item.loc]
        local price = item.price
        if slots and price and price > 0 and (maxCopper <= 0 or price <= maxCopper)
           and (not blueEpicOnly or (item.quality or 0) >= 3)
        then
            for _, slotIndex in ipairs(slots) do
                local passLow = true
                if hideLow and slotIndex ~= 2 and slotIndex ~= 11 and slotIndex ~= 12 and slotIndex ~= 13 and slotIndex ~= 14 then
                    if (item.reqLevel or 0) > 0 and item.reqLevel < lowCutoff then
                        passLow = false
                    end
                end
                if passLow and G.IsItemEligibleForSlot(item, slotIndex, targetLevel, playerClass, primaryOnly, spec) then
                    local list = eligibleBySlot[slotIndex]
                    list[#list + 1] = item
                    local arm = item.stats and item.stats.ARMOR
                    if type(arm) == "number" and arm > slotArmorRef[slotIndex] then
                        slotArmorRef[slotIndex] = arm
                    end
                end
            end
        end
    end

    -- Re-score equipped items under the finalized per-slot armorRef so base & candidates share one exact scale
    for s = 1, #G.slots do
        if equipped[s] then
            equipped[s].score = G.ScoreItemForSlot(equipped[s], spec, s, nil, slotArmorRef[s])
        end
    end
    G.equipped = equipped
    G.slotArmorRef = slotArmorRef

    local eqPairScore15 = (equipped[15] and equipped[15].score or 0) + (equipped[16] and equipped[16].score or 0)
    local function SlotBaseline(slotIndex, candidateItem)
        if slotIndex == 15 and candidateItem and candidateItem.twoHand then
            return eqPairScore15
        elseif slotIndex == 16 and equipped[15] and equipped[15].twoHand then
            return eqPairScore15
        end
        return equipped[slotIndex] and equipped[slotIndex].score or 0
    end

    local rawSlotLists = {}
    local scoreFl = G.ScoreFloor(targetLevel)

    for slotIndex = 1, #G.slots do
        local outList = {}
        local aref = slotArmorRef[slotIndex]
        for _, item in ipairs(eligibleBySlot[slotIndex]) do
            local sc = G.ScoreItemForSlot(item, spec, slotIndex, nil, aref)
            if sc > 0 then
                local base = SlotBaseline(slotIndex, item)
                local delta = sc - base
                local isEmpty = (base <= 0)
                local pct = isEmpty and nil or G.ScorePct(delta, base, targetLevel)
                local sortPct = pct or G.ScorePct(sc, scoreFl, targetLevel) or 0
                local gold = math.max(0.01, item.price / 10000)
                local value = delta > 0 and (delta / gold) or 0

                local alreadyUnique = false
                if item.group then
                    for eqSlot, eqItem in pairs(equipped) do
                        if eqSlot ~= slotIndex and eqItem.group == item.group then
                            alreadyUnique = true
                            break
                        end
                    end
                end

                outList[#outList + 1] = {
                    item = item,
                    slotIndex = slotIndex,
                    score = sc,
                    baseScore = base,
                    delta = delta,
                    pct = pct,
                    sortPct = sortPct,
                    isEmptySlot = isEmpty,
                    value = value,
                    price = item.price,
                    reqLevel = item.reqLevel or 0,
                    alreadyUnique = alreadyUnique,
                }
            end
        end
        rawSlotLists[slotIndex] = outList
    end

    local function ByScoreDesc(a, b)
        if math.abs(a.score - b.score) > 0.001 then return a.score > b.score end
        if a.price ~= b.price then return a.price < b.price end
        return (a.item.name or "") < (b.item.name or "")
    end

    for s = 1, #G.slots do
        table.sort(rawSlotLists[s], ByScoreDesc)
    end

    -- Fix Slot 16 delta/pct when player wears a 2H weapon and there IS a good 1H mainhand available
    local best1H = nil
    for _, cand in ipairs(rawSlotLists[15]) do
        if not cand.item.twoHand and not cand.alreadyUnique then best1H = cand break end
    end
    if equipped[15] and not equipped[15].twoHand then
        if not best1H or equipped[15].score > best1H.score then
            best1H = { item = equipped[15], score = equipped[15].score }
        end
    end
    if equipped[15] and equipped[15].twoHand then
        local mhScore = best1H and best1H.score or 0
        if not best1H then rawSlotLists[16] = {} end
        for _, cand in ipairs(rawSlotLists[16]) do
            cand.delta = (mhScore + cand.score) - eqPairScore15
            cand.isEmptySlot = (eqPairScore15 <= 0)
            cand.pct = (eqPairScore15 > 0) and G.ScorePct(cand.delta, eqPairScore15, targetLevel) or nil
            cand.sortPct = cand.pct or G.ScorePct(cand.delta, scoreFl, targetLevel) or 0
            local gold = math.max(0.01, cand.price / 10000)
            cand.value = cand.delta > 0 and (cand.delta / gold) or 0
        end
    end

    G.lists = rawSlotLists
    G.RefreshGearPlan()
    if not keepCandidates and not (AllSetWindow and AllSetWindow:IsShown()) then
        G.lists = nil
    end
end

-- Rebuild just the outfit after a manual pick. The scan, eligibility checks and candidate
-- scores stay valid until equipment, filters, spec or auction data change.
function G.RefreshGearPlan()
    if not G.lists then return G.Rank() end
    local db, rawSlotLists = AllSetDB, G.lists
    local spec, targetLevel = G.GetActiveGearSpec(), G.GetTargetLevel()
    local equipped, slotArmorRef = G.equipped, G.slotArmorRef
    local eqPairScore15 = (equipped[15] and equipped[15].score or 0) + (equipped[16] and equipped[16].score or 0)
    -- Determine recommended upgrade per single slot (require strictly positive upgrade >= 1% or empty slot!)
    db.gearPicks = db.gearPicks or {}
    local picks = db.gearPicks[spec.key] or {}
    local locked = {}
    for slot, key in pairs(picks) do
        for _, cand in ipairs(rawSlotLists[slot] or {}) do
            if cand.item.key == key and not cand.alreadyUnique then locked[slot] = cand; break end
        end
    end
    local chosen, slotGain, slotPct, slotCost = {}, {}, {}, {}
    local pairChanges = {}
    local function IsMeaningfulUpgrade(delta, pct, isEmpty)
        if isEmpty then return delta > 0.05 end
        return delta > 0.05 and (pct == nil or pct >= 1)
    end

    for s = 1, #G.slots do
        if s < 11 or s == 17 then
            local top = locked[s]
            if not top then
                for _, cand in ipairs(rawSlotLists[s]) do
                    if not cand.alreadyUnique then top = cand; break end
                end
            end
            if top and (locked[s] or IsMeaningfulUpgrade(top.delta, top.pct, top.isEmptySlot)) then
                chosen[s] = top.item
                slotGain[s] = top.delta
                slotPct[s] = top.pct
                slotCost[s] = top.price
            else
                chosen[s] = nil
                slotGain[s] = 0
                slotPct[s] = nil
                slotCost[s] = 0
            end
        end
    end

    -- Jointly solve Rings (11,12), Trinkets (13,14), and Weapons (15,16)
    for _, leftSlot in ipairs({ 11, 13, 15 }) do
        local rightSlot = leftSlot + 1
        local pickA, pickB, pairGain, _ = SolveBestPair(
            rawSlotLists[leftSlot],
            rawSlotLists[rightSlot],
            equipped[leftSlot],
            equipped[rightSlot], locked[leftSlot], locked[rightSlot]
        )
        if not pairGain then
            pickA, pickB, pairGain = SolveBestPair(rawSlotLists[leftSlot], rawSlotLists[rightSlot],
                equipped[leftSlot], equipped[rightSlot], locked[leftSlot], nil)
        end

        local pairBase = (equipped[leftSlot] and equipped[leftSlot].score or 0) + (equipped[rightSlot] and equipped[rightSlot].score or 0)
        local pairPct = pairBase > 0 and G.ScorePct(pairGain, pairBase, targetLevel) or nil
        local upgraded = IsMeaningfulUpgrade(pairGain, pairPct, pairBase <= 0)
        if upgraded or locked[leftSlot] or locked[rightSlot] then
            local pair = { gain = pairGain, pct = pairPct, upgraded = upgraded }
            pairChanges[leftSlot], pairChanges[rightSlot] = pair, pair
            if pickA and not pickA.isEquipped then
                chosen[leftSlot] = pickA
                local baseA = (leftSlot == 15 and pickA.twoHand) and eqPairScore15 or (equipped[leftSlot] and equipped[leftSlot].score or 0)
                local scA = G.ScoreItemForSlot(pickA, spec, leftSlot, nil, slotArmorRef[leftSlot])
                slotGain[leftSlot] = math.max(0, scA - baseA)
                slotPct[leftSlot] = baseA > 0 and G.ScorePct(slotGain[leftSlot], baseA, targetLevel) or nil
                slotCost[leftSlot] = pickA.price or 0
            end
            if pickB and not pickB.isEquipped then
                chosen[rightSlot] = pickB
                local isSecondCopy = (pickA == pickB)
                local baseB = equipped[rightSlot] and equipped[rightSlot].score or 0
                local scB = G.ScoreItemForSlot(pickB, spec, rightSlot, nil, slotArmorRef[rightSlot])
                slotGain[rightSlot] = math.max(0, scB - baseB)
                slotPct[rightSlot] = baseB > 0 and G.ScorePct(slotGain[rightSlot], baseB, targetLevel) or nil
                slotCost[rightSlot] = isSecondCopy and (pickB.second or pickB.price or 0) or (pickB.price or 0)
            end
            if chosen[leftSlot] and not chosen[rightSlot] and slotGain[leftSlot] == 0 then
                slotGain[leftSlot] = pairGain
                slotPct[leftSlot] = pairPct
            elseif chosen[rightSlot] and not chosen[leftSlot] and slotGain[rightSlot] == 0 then
                slotGain[rightSlot] = pairGain
                slotPct[rightSlot] = pairPct
            end
        end
    end

    G.gearPairChanges = pairChanges
    G.chosen = chosen
    G.slotGain = slotGain
    G.slotPct = slotPct
    G.slotCost = slotCost

    if G.RankSupplies then G.RankSupplies() end
end

-- Apply user's active search text, `onlyUpgrades` filter, and column sorting to a candidate list
function G.GetFilteredCandidates(slotIndex, searchText)
    local db = AllSetDB or {}
    local query = strtrim(searchText or ""):lower()
    local function matches(item, slot)
        if query == "" then return true end
        for _, text in ipairs({item.name or "", G.slots[slot], G.GetItemSubtypeLabel(item) or ""}) do
            if text:lower():find(query, 1, true) then return true end
        end
        return false
    end

    local out = {}
    if slotIndex == 0 then
        for slot = 1, #G.slots do
            local rec = G.chosen and G.chosen[slot]
            local eq = G.equipped and G.equipped[slot]
            local pair = G.gearPairChanges and G.gearPairChanges[slot]
            local gain = (G.slotGain or {})[slot] or 0
            local pct = (G.slotPct or {})[slot]
            local upgraded = pair and pair.upgraded or (not pair and gain > 0.05 and (not pct or pct >= 1))
            local item = rec or eq
            if item and (not db.onlyUpgrades or (rec and upgraded)) and matches(item, slot) then
                if slot ~= 16 or rec or not (G.chosen[15] and G.chosen[15].twoHand) then
                    out[#out + 1] = { slotIndex = slot, item = item, retained = not rec, pair = pair,
                        score = rec and G.ScoreItemForSlot(rec, G.GetActiveGearSpec(), slot, nil, G.slotArmorRef[slot]) or eq.score,
                        price = (G.slotCost or {})[slot] or 0, delta = gain, pct = pct,
                        isEmptySlot = not eq, reqLevel = item.reqLevel }
                end
            end
        end
        return out
    end
    if not G.lists then G.Rank(true) end
    for _, cand in ipairs((G.lists or {})[slotIndex] or {}) do
        local pair = G.gearPairChanges and G.gearPairChanges[slotIndex]
        local jointPick = pair and pair.upgraded and cand.item == G.chosen[slotIndex]
        if not cand.alreadyUnique and (not db.onlyUpgrades or jointPick or
            (cand.delta > 0.05 and (cand.isEmptySlot or not cand.pct or cand.pct >= 1))) and matches(cand.item, slotIndex) then
            out[#out + 1] = cand
        end
    end

    local sortBy = db.sortBy or "delta"
    local asc = db.sortAsc and true or false

    table.sort(out, function(a, b)
        local va, vb
        if sortBy == "score" then
            va, vb = a.score, b.score
        elseif sortBy == "price" then
            va, vb = a.price, b.price
        elseif sortBy == "value" then
            va, vb = a.value, b.value
        elseif sortBy == "level" then
            va, vb = a.reqLevel, b.reqLevel
        else -- "delta": percentage upgrade first, raw delta tiebreaker
            va, vb = a.sortPct or 0, b.sortPct or 0
        end

        if math.abs(va - vb) > 0.001 then
            if asc then return va < vb else return va > vb end
        end
        if math.abs((a.delta or 0) - (b.delta or 0)) > 0.001 then
            if asc then return a.delta < b.delta else return a.delta > b.delta end
        end
        if math.abs(a.score - b.score) > 0.001 then
            return a.score > b.score
        end
        if a.price ~= b.price then
            return a.price < b.price
        end
        return (a.item.name or "") < (b.item.name or "")
    end)

    return out
end

function G.GetItemSubtypeLabel(item)
    if not item then return "" end
    if item.loc == "CLOAK" then return "披风" end
    if item.loc == "HOLDABLE" then return "副手物品" end
    if item.classID == 2 then
        return G.weaponNames[item.subClassID] or "武器"
    elseif item.classID == 4 then
        if G.armorNames[item.subClassID] then
            return G.armorNames[item.subClassID]
        end
        if item.loc == "NECK" then return "项链" end
        if item.loc == "FINGER" then return "戒指" end
        if item.loc == "TRINKET" then return "饰品" end
    end
    return ""
end

-------------------------------------------------------------------------------
-- +5% XP Cooking Foods & Gear Enhancement Supplies (Forever 16001)
-------------------------------------------------------------------------------
G.supplyCategories = {
    { index = 1, key = "food",   name = "烹饪食物 (+5%经验)", short = "经验烹饪", slotHint = "进食充分：打怪经验 +5% 及属性增益" },
    { index = 2, key = "kit",    name = "护甲片 (胸/手/腿/脚)", short = "护甲片",   slotHint = "永久贴片：胸甲 / 手套 / 护腿 / 靴子（共 4 个部位）" },
    { index = 3, key = "stone",  name = "磨刀石 / 平衡石",     short = "磨刀/平衡", slotHint = "临时强化：利刃用磨刀石，钝器用平衡石（持续 30-60 分钟）" },
    { index = 4, key = "oil",    name = "巫师 / 法力 / 武器油", short = "武器涂油", slotHint = "临时涂油：法系/治疗主手武器强化（持续 30-60 分钟）" },
    { index = 5, key = "gadget", name = "瞄准镜 / 盾刺 / 马刺", short = "配件强化", slotHint = "永久强化：弓枪弩瞄准镜 / 盾牌盾刺 / 靴子马刺 / 双手平衡锤" },
}

-- Verified Forever (16001) Cooking & Enhancement Items
-- Format: { id, name, cat, tag, skill, estLv, fallbackDesc }
local SUPPLY_RAW = {
    -- 1. Agility Cooking Foods (+5% XP + Agility)
    { 2680,   "香辣狼肉",       "food", "agi",  10,  1,  "进食充分：+5%经验 · 敏捷料理" },
    { 2684,   "山狗肉排",       "food", "agi",  50,  5,  "进食充分：+5%经验 · 敏捷料理" },
    { 3662,   "鳄鱼肉排",       "food", "agi",  80,  10, "进食充分：+5%经验 · 敏捷料理" },
    { 1017,   "干烤狼肉串",     "food", "agi",  100, 15, "进食充分：+5%经验 · 敏捷料理" },
    { 3664,   "鳄鱼浓汤",       "food", "agi",  120, 18, "进食充分：+5%经验 · 敏捷料理" },
    { 3727,   "烤狮排",         "food", "agi",  125, 20, "进食充分：+5%经验 · 敏捷料理" },
    { 12209,  "瘦狼排",         "food", "agi",  125, 20, "进食充分：+5%经验 · 敏捷料理" },
    { 3728,   "香烤狮肉",       "food", "agi",  150, 25, "进食充分：+5%经验 · 敏捷料理" },
    { 20074,  "鳄鱼炖肉",       "food", "agi",  150, 25, "进食充分：+5%经验 · 敏捷料理" },
    { 12212,  "丛林大杂烩",     "food", "agi",  175, 30, "进食充分：+5%经验 · 敏捷料理" },
    { 13851,  "热狼排",         "food", "agi",  175, 30, "进食充分：+5%经验 · 敏捷料理" },
    { 18045,  "嫩狼肉排",       "food", "agi",  225, 40, "进食充分：+5%经验 · 高阶敏捷料理" },
    { 13928,  "烤鱿鱼",         "food", "agi",  240, 35, "进食充分：+5%经验 · 敏捷 +10" },
    { 250069, "黑椒侧腹肉",     "food", "agi",  275, 45, "进食充分：+5%经验 · 顶级敏捷料理" },
    { 250072, "迅击肉排",       "food", "agi",  275, 45, "进食充分：+5%经验 · 顶级敏攻料理" },

    -- 2. Strength Cooking Foods (+5% XP + Strength)
    { 2681,   "烤野猪肉",       "food", "str",  1,   1,  "进食充分：+5%经验 · 力量料理" },
    { 2888,   "啤酒烤猪排",     "food", "str",  25,  1,  "进食充分：+5%经验 · 力量料理" },
    { 6890,   "熏熊肉",         "food", "str",  40,  5,  "进食充分：+5%经验 · 力量料理" },
    { 724,    "猪肝馅饼",       "food", "str",  50,  5,  "进食充分：+5%经验 · 力量料理" },
    { 3220,   "血肠",           "food", "str",  60,  8,  "进食充分：+5%经验 · 力量料理" },
    { 2687,   "猪肉干",         "food", "str",  80,  10, "进食充分：+5%经验 · 力量料理" },
    { 2685,   "多汁猪排",       "food", "str",  110, 15, "进食充分：+5%经验 · 力量料理" },
    { 3726,   "大块的熊排",     "food", "str",  110, 15, "进食充分：+5%经验 · 力量料理" },
    { 5480,   "瘦鹿肉",         "food", "str",  110, 15, "进食充分：+5%经验 · 力量料理" },
    { 250074, "熊胸肉",         "food", "str",  175, 30, "进食充分：+5%经验 · 力量料理" },
    { 274976, "普通的苍牙野猪", "food", "str",  185, 32, "进食充分：+5%经验 · 力量料理" },
    { 250065, "美味雄鹿小汉堡", "food", "str",  225, 40, "进食充分：+5%经验 · 高阶力量料理" },
    { 250070, "熊肉普切塔",     "food", "str",  275, 45, "进食充分：+5%经验 · 顶级力量料理" },
    { 250071, "冒热气的雄鹿排", "food", "str",  275, 45, "进食充分：+5%经验 · 顶级力量料理" },
    { 20452,  "沙漠肉丸子",     "food", "str",  300, 54, "进食充分：+5%经验 · 力量 +20" },

    -- 3. Attack Power Cooking Foods (+5% XP + AP)
    { 787,    "滑皮鲭鱼",       "food", "ap",   1,   1,  "进食充分：+5%经验 · 攻强料理" },
    { 6290,   "闪亮小鱼",       "food", "ap",   1,   1,  "进食充分：+5%经验 · 攻强料理" },
    { 4592,   "长颌泥鲷",       "food", "ap",   50,  5,  "进食充分：+5%经验 · 攻强料理" },
    { 8364,   "秘银冠鳟",       "food", "ap",   175, 25, "进食充分：+5%经验 · 攻强料理" },
    { 13927,  "煮熟的光滑大鱼", "food", "ap",   225, 35, "进食充分：+5%经验 · 攻强/耐力料理" },
    { 13932,  "水煮阳鳞鲑鱼",   "food", "ap",   250, 35, "进食充分：+5%经验 · 攻强/回血料理" },
    { 13934,  "大鱼片",         "food", "ap",   275, 45, "进食充分：+5%经验 · 高阶攻强耐力料理" },

    -- 4. Spell Power & Intellect/MP5 Cooking Foods (+5% XP + Caster/Healer)
    { 5095,   "彩鳍鱼",         "food", "sp",   50,  5,  "进食充分：+5%经验 · 法伤料理" },
    { 21072,  "烤鼠尾鱼",       "food", "sp",   80,  10, "进食充分：+5%经验 · 法伤/回蓝料理" },
    { 21217,  "美味鼠尾鱼",     "food", "sp",   175, 25, "进食充分：+5%经验 · 法伤/回蓝料理" },
    { 274971, "咸水海鲜炖肉",   "food", "sp",   200, 35, "进食充分：+5%经验 · 法伤料理" },
    { 6887,   "斑点黄尾鱼",     "food", "sp",   225, 35, "进食充分：+5%经验 · 法伤料理" },
    { 13931,  "夜鳞鱼汤",       "food", "sp",   250, 35, "进食充分：+5%经验 · 回蓝/法系料理" },
    { 13933,  "炖龙虾",         "food", "sp",   275, 45, "进食充分：+5%经验 · 高阶法系料理" },
    { 13935,  "烤鲑鱼",         "food", "sp",   275, 45, "进食充分：+5%经验 · 顶级法伤料理" },
    { 12224,  "香脆翅根",       "food", "int",  1,   1,  "进食充分：+5%经验 · 智力/精神料理" },
    { 250079, "美味迅猛龙肉块", "food", "int",  25,  3,  "进食充分：+5%经验 · 智力料理" },
    { 5477,   "炖陆行鸟",       "food", "int",  50,  5,  "进食充分：+5%经验 · 智力料理" },
    { 2683,   "蟹肉蛋糕",       "food", "int",  75,  10, "进食充分：+5%经验 · 智力料理" },
    { 250077, "双重香辣迅猛龙肉片", "food", "int", 75, 10, "进食充分：+5%经验 · 智力料理" },
    { 2682,   "煮蟹爪",         "food", "int",  85,  12, "进食充分：+5%经验 · 智力料理" },
    { 1082,   "赤脊山炖肉",     "food", "int",  100, 15, "进食充分：+5%经验 · 智力料理" },
    { 4457,   "烧烤秃鹰翅膀",   "food", "int",  175, 25, "进食充分：+5%经验 · 智力料理" },
    { 12210,  "烤迅猛龙肉",     "food", "int",  175, 25, "进食充分：+5%经验 · 智力料理" },
    { 250073, "狂暴迅猛龙肋排", "food", "int",  180, 28, "进食充分：+5%经验 · 智力料理" },
    { 12216,  "辣椒蟹肉",       "food", "int",  225, 35, "进食充分：+5%经验 · 高阶智力料理" },
    { 250076, "迅猛龙肉卷",     "food", "int",  225, 35, "进食充分：+5%经验 · 高阶智力料理" },
    { 18254,  "洛恩塔姆薯块",   "food", "int",  275, 45, "进食充分：+5%经验 · 智力 +10" },
    { 250066, "翱翔的潘普洛纳", "food", "int",  275, 45, "进食充分：+5%经验 · 顶级智力料理" },
    { 250067, "蝙蝠肉碎",       "food", "int",  275, 45, "进食充分：+5%经验 · 顶级智力料理" },
    { 250075, "史前手撕迅猛龙肉", "food", "int", 275, 45, "进食充分：+5%经验 · 顶级智力料理" },

    -- 5. Stamina, Armor & General Well Fed Meals (+5% XP + Stamina/Spirit)
    { 6888,   "草药烘蛋",       "food", "sta",  1,   1,  "进食充分：+5%经验 · 耐力精神料理" },
    { 2679,   "烧烤狼肉",       "food", "meal", 1,   1,  "进食充分：+5%经验 · 基础耐精口粮" },
    { 5472,   "卡多雷蜘蛛烤肉", "food", "meal", 10,  1,  "进食充分：+5%经验 · 基础耐精口粮" },
    { 263509, "天空之墙舒芙蕾", "food", "sta",  25,  3,  "进食充分：+5%经验 · 耐力料理" },
    { 5474,   "烤科多肉",       "food", "sta",  35,  5,  "进食充分：+5%经验 · 耐力料理" },
    { 5525,   "水煮蚌肉",       "food", "sta",  50,  5,  "进食充分：+5%经验 · 耐力料理" },
    { 250080, "早餐煎蛋卷",     "food", "sta",  75,  10, "进食充分：+5%经验 · 耐力料理" },
    { 3663,   "鱼人鳍汤",       "food", "sta",  90,  12, "进食充分：+5%经验 · 耐力料理" },
    { 5526,   "杂烩蚌肉",       "food", "sta",  90,  12, "进食充分：+5%经验 · 耐力料理" },
    { 5478,   "掘地鼠炖肉",     "food", "meal", 90,  12, "进食充分：+5%经验 · 实惠耐精口粮" },
    { 5479,   "脆炸蜥蜴尾",     "food", "sta",  100, 15, "进食充分：+5%经验 · 耐力料理" },
    { 3666,   "蜘蛛蛋糕",       "food", "sta",  110, 15, "进食充分：+5%经验 · 耐力料理" },
    { 5527,   "地精芥末蘸蚌肉", "food", "sta",  125, 20, "进食充分：+5%经验 · 耐力料理" },
    { 3665,   "美味煎蛋卷",     "food", "sta",  130, 20, "进食充分：+5%经验 · 耐力精神 +6" },
    { 6038,   "烧烤巨蚌",       "food", "sta",  175, 25, "进食充分：+5%经验 · 耐力料理" },
    { 250078, "巨型炒蛋",       "food", "sta",  175, 25, "进食充分：+5%经验 · 耐力料理" },
    { 3729,   "海龟汤",         "food", "meal", 175, 25, "进食充分：+5%经验 · 耐精 +8 口粮" },
    { 12213,  "腐肉大餐",       "food", "meal", 175, 25, "进食充分：+5%经验 · 耐精 +8 口粮" },
    { 12214,  "神秘杂烩",       "food", "meal", 175, 25, "进食充分：+5%经验 · 耐精 +8 口粮" },
    { 12215,  "科多肉杂烩",     "food", "sta",  200, 35, "进食充分：+5%经验 · 耐力料理" },
    { 17222,  "蜘蛛肉肠",       "food", "meal", 200, 35, "进食充分：+5%经验 · 耐精 +12 口粮" },
    { 12218,  "超级煎蛋卷",     "food", "sta",  225, 40, "进食充分：+5%经验 · 耐精 +12" },
    { 16766,  "安德麦蚌肉杂烩", "food", "sta",  225, 40, "进食充分：+5%经验 · 高阶耐力料理" },
    { 286152, "板鳞鱼",         "food", "sta",  225, 40, "进食充分：+5%经验 · 护甲/生存料理" },
    { 250068, "美味海龟肉汤",   "food", "sta",  275, 45, "进食充分：+5%经验 · 顶级耐力料理" },
    { 250081, "蛤蜊扁面条",     "food", "sta",  275, 45, "进食充分：+5%经验 · 顶级耐力料理" },
    { 21023,  "迪尔格的超美味奇美拉肉片", "food", "sta", 300, 55, "进食充分：+5%经验 · 耐力 +25" },

    -- 6. Armor Kits (Leatherworking: Physical AP / Caster SP / Stamina & Defense)
    { 2304,   "轻型护甲片",     "kit", "kit_sta", 1,   1,  "胸/手/腿/脚：+1耐力，+8护甲" },
    { 2313,   "中型护甲片",     "kit", "kit_sta", 75,  10, "胸/手/腿/脚：+2耐力，+16护甲" },
    { 252436, "秘法中型护甲片", "kit", "kit_sp",  80,  10, "胸/手/腿/脚：+2法术强度，+16护甲" },
    { 252437, "力效中型护甲片", "kit", "kit_ap",  80,  10, "胸/手/腿/脚：+4攻击强度，+16护甲" },
    { 4265,   "重型护甲片",     "kit", "kit_sta", 125, 20, "胸/手/腿/脚：+3耐力，+24护甲" },
    { 252452, "秘法重型护甲片", "kit", "kit_sp",  135, 20, "胸/手/腿/脚：+4法术强度，+24护甲" },
    { 252453, "力效重型护甲片", "kit", "kit_ap",  135, 20, "胸/手/腿/脚：+6攻击强度，+24护甲" },
    { 8173,   "厚重护甲片",     "kit", "kit_sta", 175, 30, "胸/手/腿/脚：+4耐力，+32护甲" },
    { 252462, "秘法厚重护甲片", "kit", "kit_sp",  185, 30, "胸/手/腿/脚：+5法术强度，+32护甲" },
    { 252463, "力效厚重护甲片", "kit", "kit_ap",  185, 30, "胸/手/腿/脚：+8攻击强度，+32护甲" },
    { 15564,  "毛皮护甲片",     "kit", "kit_sta", 225, 40, "胸/手/腿/脚：+5耐力，+40护甲" },
    { 252487, "秘法毛皮护甲片", "kit", "kit_sp",  235, 40, "胸/手/腿/脚：+6法术强度，+40护甲" },
    { 252488, "力效毛皮护甲片", "kit", "kit_ap",  235, 40, "胸/手/腿/脚：+10攻击强度，+40护甲" },
    { 18251,  "熔火护甲片",     "kit", "kit_def", 300, 55, "胸/手/腿/脚：+3防御技能" },
    { 279258, "蛮皮护甲片",     "kit", "kit_def", 300, 55, "胸/手/腿/脚：+4防御技能，+10耐力" },

    -- 7. Sharpening Stones (Bladed) & Weightstones (Blunt)
    { 2862,   "劣质磨刀石",     "stone", "sharp", 1,   1,  "利刃武器：+2 武器伤害（30分钟）" },
    { 2863,   "粗制磨刀石",     "stone", "sharp", 40,  5,  "利刃武器：+3 武器伤害（30分钟）" },
    { 2871,   "重磨刀石",       "stone", "sharp", 100, 15, "利刃武器：+4 武器伤害（30分钟）" },
    { 7964,   "坚固的磨刀石",   "stone", "sharp", 175, 35, "利刃武器：+6 武器伤害（30分钟）" },
    { 12404,  "致密磨刀石",     "stone", "sharp", 225, 35, "利刃武器：+8 武器伤害（30分钟）" },
    { 18262,  "元素磨刀石",     "stone", "sharp", 300, 50, "近战武器：+2% 暴击几率（30分钟）" },
    { 3239,   "劣质平衡石",     "stone", "blunt", 1,   1,  "钝器武器：+2 武器伤害（30分钟）" },
    { 3240,   "粗制平衡石",     "stone", "blunt", 40,  5,  "钝器武器：+3 武器伤害（30分钟）" },
    { 3241,   "重平衡石",       "stone", "blunt", 100, 15, "钝器武器：+4 武器伤害（30分钟）" },
    { 7965,   "坚固的平衡石",   "stone", "blunt", 175, 35, "钝器武器：+6 武器伤害（30分钟）" },
    { 12643,  "致密平衡石",     "stone", "blunt", 225, 35, "钝器武器：+8 武器伤害（30分钟）" },

    -- 8. Wizard Oils, Mana Oils & Alchemy Weapon Oils
    { 20744,  "初级巫师之油",   "oil", "wiz_oil",  5,   5,  "武器涂油：+8 法术伤害（30分钟）" },
    { 20746,  "次级巫师之油",   "oil", "wiz_oil",  200, 20, "武器涂油：+16 法术伤害（30分钟）" },
    { 20750,  "巫师之油",       "oil", "wiz_oil",  275, 40, "武器涂油：+24 法术伤害（30分钟）" },
    { 20749,  "卓越巫师之油",   "oil", "wiz_oil",  300, 45, "武器涂油：+36 法伤，+1% 法暴" },
    { 20745,  "初级法力之油",   "oil", "mana_oil", 150, 20, "武器涂油：每5秒回 4 点法力" },
    { 20747,  "次级法力之油",   "oil", "mana_oil", 250, 30, "武器涂油：每5秒回 8 点法力" },
    { 20748,  "卓越法力之油",   "oil", "mana_oil", 300, 45, "武器涂油：每5秒回12蓝，+25治疗" },
    { 3824,   "暗影之油",       "oil", "proc_oil", 165, 24, "近战涂油：击中几率发射暗影箭" },
    { 3829,   "冰霜之油",       "oil", "proc_oil", 200, 30, "近战涂油：击中几率发射寒冰箭" },

    -- 9. Scopes, Shield Spikes, Counterweight, Spurs & Chains
    { 4405,   "粗制瞄准镜",             "gadget", "scope", 60,  5,  "弓/枪/弩永久强化：+1 伤害" },
    { 4406,   "普通瞄准镜",             "gadget", "scope", 110, 10, "弓/枪/弩永久强化：+2 伤害" },
    { 4407,   "精确瞄准镜",             "gadget", "scope", 180, 20, "弓/枪/弩永久强化：+3 伤害" },
    { 10546,  "致命瞄准镜",             "gadget", "scope", 210, 30, "弓/枪/弩永久强化：+5 伤害" },
    { 10548,  "狙击瞄准镜",             "gadget", "scope", 240, 40, "弓/枪/弩永久强化：+7 伤害" },
    { 18283,  "比兹尼克247x128精确瞄准镜", "gadget", "scope", 300, 55, "弓/枪/弩永久强化：+3% 远程命中" },
    { 279272, "安全型超级精确瞄准镜",   "gadget", "scope", 300, 55, "弓/枪/弩高阶永久强化" },
    { 6042,   "铁质盾刺",               "gadget", "spike", 125, 15, "盾牌永久强化：格挡造成反伤" },
    { 7967,   "秘银盾刺",               "gadget", "spike", 190, 35, "盾牌永久强化：格挡造成秘银反伤" },
    { 12645,  "瑟银盾刺",               "gadget", "spike", 250, 45, "盾牌永久强化：格挡造成高额反伤" },
    { 6043,   "铁质平衡锤",             "gadget", "2h_haste", 140, 25, "双手近战永久强化：攻击速度 +3%" },
    { 6041,   "钢质武器链",             "gadget", "chain", 165, 30, "武器永久强化：免疫缴械" },
    { 7969,   "秘银马刺",               "gadget", "spurs", 210, 40, "靴子永久强化：坐骑移动速度 +4%" },
}

G.supplyCatalog = {}
G.supplyByID = {}
for _, r in ipairs(SUPPLY_RAW) do
    local def = {
        id = r[1],
        name = r[2],
        cat = r[3],
        tag = r[4],
        skill = r[5],
        estLv = r[6],
        fallbackDesc = r[7],
    }
    G.supplyCatalog[#G.supplyCatalog + 1] = def
    G.supplyByID[def.id] = def
end

G.supplyLists = {}
G.supplyAllRecs = {}
G.supplyChosen = {}

-------------------------------------------------------------------------------
-- UTF-8-Safe Tooltip Text Helpers (Lua 5.1 [...] is byte-level, never use multi-byte chars inside [...])
-------------------------------------------------------------------------------
local USE_PREFIXES = { "使用：", "使用:", "Use:" }
local FOOD_AFTER_MARKERS = { "来进食，", "来进食,", "进食，", "进食," }

function G.StartsWithAny(txt, prefixes)
    if type(txt) ~= "string" or txt == "" then return false end
    local s = txt:gsub("^%s+", "")
    for i = 1, #prefixes do
        local p = prefixes[i]
        if s:sub(1, #p) == p then
            return true
        end
    end
    return false
end

function G.StripPrefixAny(txt, prefixes)
    if type(txt) ~= "string" or txt == "" then return nil end
    local s = txt:gsub("^%s+", "")
    for i = 1, #prefixes do
        local p = prefixes[i]
        if s:sub(1, #p) == p then
            local rest = s:sub(#p + 1):gsub("^%s+", "")
            -- Strip optional full-width CJK space (U+3000 = \227\128\128)
            while rest:sub(1, 3) == "\227\128\128" do
                rest = rest:sub(4):gsub("^%s+", "")
            end
            return (rest:gsub("%s+$", ""))
        end
    end
    return nil
end

function G.StripUsePrefix(txt)
    return G.StripPrefixAny(txt, USE_PREFIXES)
end

function G.FirstSentence(txt)
    if type(txt) ~= "string" then return "" end
    local cut = nil
    local pZh = txt:find("。", 1, true)
    if pZh then cut = pZh end
    local pNl = txt:find("\n", 1, true)
    if pNl and (not cut or pNl < cut) then cut = pNl end
    local out = cut and txt:sub(1, cut - 1) or txt
    return (out:gsub("^%s+", ""):gsub("%s+$", ""))
end

function G.ExtractFoodBuff(txt)
    if type(txt) ~= "string" or txt == "" then return nil end
    local pos = txt:find("进食充分", 1, true)
    if pos then
        local body = txt:sub(pos)
        local pEnd = body:find("。", 1, true)
        if pEnd then
            local first = body:sub(1, pEnd - 1):gsub("%s+$", "")
            -- If the first clause is just "进食充分效果" without concrete numbers, include the following sentence
            if not first:find("%d") and (pEnd + 3) <= #body then
                local second = G.FirstSentence(body:sub(pEnd + 3))
                if second ~= "" then
                    return first .. "：" .. second
                end
            end
            return first
        end
        return G.FirstSentence(body)
    end
    for i = 1, #FOOD_AFTER_MARKERS do
        local m = FOOD_AFTER_MARKERS[i]
        local mp = txt:find(m, 1, true)
        if mp then
            local after = G.FirstSentence(txt:sub(mp + #m))
            if after ~= "" then
                return after
            end
        end
    end
    local enPos = txt:find("Well Fed", 1, true)
    if enPos then
        local body = txt:sub(enPos)
        local dot = body:find(".", 1, true)
        return (dot and body:sub(1, dot - 1) or body):gsub("%s+$", "")
    end
    return nil
end

local supplyTipCache = {}

local function InspectSupplyItem(def)
    local cached = supplyTipCache[def.id]
    if cached and cached.ready then
        return cached
    end

    local name, link, quality, ilvl, minLevel, _, _, _, _, icon = C_Item.GetItemInfo(def.id)
    if not name then
        C_Item.RequestLoadItemDataByID(def.id)
        local _, _, _, _, instIcon = C_Item.GetItemInfoInstant(def.id)
        return {
            ready = false,
            name = def.name,
            link = "item:" .. tostring(def.id),
            quality = (def.cat == "kit" and def.tag ~= "kit_sta" and 2) or 1,
            ilvl = 0,
            reqLevel = def.estLv,
            minTargetIlvl = 0,
            icon = instIcon or "Interface\\Icons\\INV_Misc_Food_15",
            desc = def.fallbackDesc,
        }
    end

    local reqLv = (type(minLevel) == "number" and minLevel > 0) and minLevel or 0
    local minTargetIlvl = 0
    local useDesc = nil

    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, def.id)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            local rawUse = nil
            local foodBuff = nil
            for i = 2, #data.lines do
                local txt = data.lines[i] and data.lines[i].leftText
                if type(txt) == "string" and txt ~= "" then
                    local rLv = txt:match("需要等级%s*(%d+)") or txt:match("Requires Level%s*(%d+)")
                    if rLv then reqLv = tonumber(rLv) or reqLv end

                    local tIlvl = txt:match("等级%s*(%d+)%s*及以上的物品")
                        or txt:match("用于(%d+)级及以上")
                        or txt:match("等级不低于%s*(%d+)")
                    if tIlvl then minTargetIlvl = tonumber(tIlvl) or 0 end

                    if not rawUse then
                        rawUse = G.StripUsePrefix(txt)
                    end
                    if def.cat == "food" and not foodBuff then
                        foodBuff = G.ExtractFoodBuff(txt)
                    end
                end
            end
            if def.cat == "food" then
                if foodBuff then
                    if foodBuff:find("进食充分", 1, true) then
                        useDesc = foodBuff .. " · +5%经验"
                    else
                        useDesc = foodBuff .. " · 进食充分 +5%经验"
                    end
                elseif rawUse and rawUse ~= "" and not rawUse:find("保持坐姿", 1, true) and not rawUse:find("恢复总计", 1, true) then
                    useDesc = G.FirstSentence(rawUse)
                end
            elseif rawUse and rawUse ~= "" then
                useDesc = G.FirstSentence(rawUse)
            end
        end
    end

    if reqLv == 0 and def.cat ~= "food" then
        -- Kits/scopes without player minLevel still follow target gear bracket sensibly
        reqLv = minTargetIlvl > 0 and math.max(1, minTargetIlvl - 5) or def.estLv
    end

    local info = {
        ready = true,
        name = name or def.name,
        link = link or ("item:" .. tostring(def.id)),
        quality = quality or 1,
        ilvl = ilvl or 0,
        reqLevel = reqLv,
        minTargetIlvl = minTargetIlvl,
        icon = icon or select(5, C_Item.GetItemInfoInstant(def.id)),
        desc = useDesc or def.fallbackDesc,
    }
    supplyTipCache[def.id] = info
    return info
end

-- Query live Auction House unit buyout price from scan snapshot, Auctionator DB, OR DungeonsForeverProf (preferring freshest!)
-- Browse quotes only belong to the current auction-house visit. Equipment
-- uses its full name as the key so random suffixes never share a price.
G.shoppingQuotes = {}

function G.GetGearShoppingQuote(id, name)
    local quote = G.shoppingQuotes[name]
    if quote and (not id or not quote.id or quote.id == id) then return quote end
end

function G.GetSupplyMarketPrice(itemID)
    local quote = G.shoppingQuotes[itemID]
    if quote then return quote.price, quote.qty end
    local gdb = G.GetCatalogDB()
    local scanEntry = gdb and gdb.consumables and gdb.consumables[itemID]
    local scanTs = (gdb and (tonumber(gdb.consumablesScannedAt) or tonumber(gdb.scanned))) or 0

    local auApi = Auctionator and Auctionator.API and Auctionator.API.v1
    local auState = Auctionator and Auctionator.SavedState
    local auTs = auState and math.max(tonumber(auState.TimeOfLastBrowseScan) or 0, tonumber(auState.TimeOfLastReplicateScan) or 0) or 0

    -- If Auctionator ran a fresher scan (e.g. fast Browse scan), prefer Auctionator's live price first!
    if auTs > scanTs and auApi and auApi.GetAuctionPriceByItemID then
        local ok, auPrice = pcall(auApi.GetAuctionPriceByItemID, "AllSet", itemID)
        if ok and type(auPrice) == "number" and auPrice > 0 then
            return auPrice, (scanEntry and scanEntry.qty) or nil
        end
    end

    if scanEntry and scanEntry.price and scanEntry.price > 0 then
        return scanEntry.price, scanEntry.qty or 0
    end
    local browseEntry = gdb and gdb.browsePrices and gdb.browsePrices[itemID]
    if browseEntry and browseEntry.price and browseEntry.price > 0 then
        return browseEntry.price, browseEntry.qty or 0
    end
    local gns = _G.DF_NS
    local dfScanner = type(gns) == "table" and gns.ProfAuctionScanner or nil
    if type(dfScanner) == "table" and type(dfScanner.GetAuctionQuote) == "function" then
        local ok, dfPrice, dfQty = pcall(dfScanner.GetAuctionQuote, itemID)
        if ok and type(dfPrice) == "number" and dfPrice > 0 then
            return dfPrice, tonumber(dfQty) or nil
        end
    end
    if auApi and auApi.GetAuctionPriceByItemID then
        local ok, auPrice = pcall(auApi.GetAuctionPriceByItemID, "AllSet", itemID)
        if ok and type(auPrice) == "number" and auPrice > 0 then
            return auPrice, nil
        end
    end
    return nil, nil
end

local BLADED_SUBCLASSES = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true }
local BLUNT_SUBCLASSES  = { [4] = true, [5] = true, [10] = true, [13] = true }
local RANGED_SUBCLASSES = { [2] = true, [3] = true, [18] = true }

local function DetectPlayerWeaponShapes()
    local hasBladed, hasBlunt, hasTwoHand, hasRanged, hasShield = false, false, false, false, false
    local eq = G.equipped or {}
    local ch = G.chosen or {}

    for _, s in ipairs({ 15, 16 }) do
        local w = ch[s] or eq[s]
        if w then
            if w.classID == 2 and w.subClassID then
                if BLADED_SUBCLASSES[w.subClassID] then hasBladed = true end
                if BLUNT_SUBCLASSES[w.subClassID] then hasBlunt = true end
                if w.twoHand then hasTwoHand = true end
            elseif w.classID == 4 and (w.subClassID == 6 or w.loc == "SHIELD") then
                hasShield = true
            end
        end
    end

    local rw = ch[17] or eq[17]
    if rw and rw.classID == 2 and rw.subClassID and RANGED_SUBCLASSES[rw.subClassID] then
        hasRanged = true
    end

    -- Sensible fallback if character has no weapon equipped yet
    if not hasBladed and not hasBlunt then
        hasBladed = true
    end
    return hasBladed, hasBlunt, hasTwoHand, hasRanged, hasShield
end

-- Score how suitable a supply/enhancement item is for `profile` at `targetLevel`
local FOOD_AFFINITY = {
    str_2h     = { str = 1.00, ap = 0.92, agi = 0.80, sta = 0.68, meal = 0.52, int = 0.10, sp = 0.10 },
    str_dw     = { str = 1.00, ap = 0.94, agi = 0.84, sta = 0.68, meal = 0.52, int = 0.10, sp = 0.10 },
    agi_dw     = { agi = 1.00, ap = 0.94, str = 0.78, sta = 0.68, meal = 0.52, int = 0.10, sp = 0.10 },
    feral_dps  = { agi = 1.00, str = 0.94, ap = 0.90, sta = 0.72, meal = 0.55, int = 0.30, sp = 0.15 },
    ranged_agi = { agi = 1.00, ap = 0.94, sta = 0.68, int = 0.40, meal = 0.52, str = 0.25, sp = 0.10 },
    caster_dps = { sp  = 1.00, int = 0.90, sta = 0.66, meal = 0.52, agi = 0.10, str = 0.10, ap = 0.10 },
    healer     = { int = 1.00, sp  = 0.86, sta = 0.66, meal = 0.55, agi = 0.10, str = 0.10, ap = 0.10 },
    tank_plate = { sta = 1.00, str = 0.88, agi = 0.82, ap = 0.78, meal = 0.62, int = 0.10, sp = 0.10 },
    tank_bear  = { sta = 1.00, agi = 0.92, str = 0.82, ap = 0.78, meal = 0.62, int = 0.20, sp = 0.10 },
}

function G.RankSupplies()
    local profile = G.GetActiveProfile()
    local pKey = profile and profile.key or "str_2h"
    local mode = profile and profile.weaponMode or "melee_2h"
    local targetLv = G.GetTargetLevel()
    local _, playerClass = UnitClass("player")
    local hasBladed, hasBlunt, hasTwoHand, hasRanged, hasShield = DetectPlayerWeaponShapes()

    -- Highest ilvl among Chest(5), Hands(7), Legs(9), Feet(10) to validate Armor Kit target ilvl
    local maxArmorIlvl = targetLv + 5
    for _, s in ipairs({ 5, 7, 9, 10 }) do
        local eq = (G.chosen and G.chosen[s]) or (G.equipped and G.equipped[s])
        if eq and (eq.ilvl or 0) > maxArmorIlvl then
            maxArmorIlvl = eq.ilvl
        end
    end

    local catIndexByKey = { food = 1, kit = 2, stone = 3, oil = 4, gadget = 5 }
    local lists = { {}, {}, {}, {}, {} }
    local getCount = (C_Container and C_Container.GetItemCount) or GetItemCount

    for _, def in ipairs(G.supplyCatalog) do
        local meta = InspectSupplyItem(def)
        local reqLv = meta.reqLevel or def.estLv or 1
        local usableNow = (reqLv <= targetLv) and (meta.minTargetIlvl <= maxArmorIlvl)

        if usableNow then
            local affinity = 0
            local fitLabel = "通用"

            if def.cat == "food" then
                local map = FOOD_AFFINITY[pKey] or FOOD_AFFINITY.str_2h
                affinity = map[def.tag] or 0.50
                if affinity >= 0.90 then fitLabel = "★ 专精最佳"
                elseif affinity >= 0.75 then fitLabel = "契合属性"
                elseif def.tag == "sta" or def.tag == "meal" then fitLabel = "生存/口粮"
                else fitLabel = "仅蹭5%经验" end
            elseif def.cat == "kit" then
                if mode == "caster" or mode == "healer" then
                    affinity = (def.tag == "kit_sp" and 1.0) or (def.tag == "kit_sta" and 0.72) or 0.20
                elseif pKey == "tank_plate" or pKey == "tank_bear" then
                    affinity = (def.tag == "kit_def" and 1.0) or (def.tag == "kit_sta" and 0.92) or (def.tag == "kit_ap" and 0.75) or 0.15
                else
                    affinity = (def.tag == "kit_ap" and 1.0) or (def.tag == "kit_sta" and 0.72) or 0.15
                end
                if affinity < 0.30 then affinity = 0 end -- Hide SP kits for pure melee & AP kits for pure casters
                fitLabel = affinity >= 0.95 and "★ 本命贴片" or "耐力通用"
            elseif def.cat == "stone" then
                if mode == "caster" or mode == "healer" then
                    affinity = 0
                elseif def.tag == "sharp" then
                    affinity = hasBladed and 1.0 or 0.35
                    fitLabel = hasBladed and "★ 匹配利刃" or "需利刃武器"
                elseif def.tag == "blunt" then
                    affinity = hasBlunt and 1.0 or 0.35
                    fitLabel = hasBlunt and "★ 匹配钝器" or "需钝器武器"
                end
                if affinity >= 0.9 and (playerClass == "ROGUE" or playerClass == "SHAMAN") then
                    fitLabel = fitLabel .. "(与毒/灌注同位)"
                end
            elseif def.cat == "oil" then
                if def.tag == "wiz_oil" then
                    affinity = (mode == "caster" and 1.0) or (mode == "healer" and 0.82) or 0
                    fitLabel = "★ 法伤涂油"
                elseif def.tag == "mana_oil" then
                    affinity = (mode == "healer" and 1.0) or (mode == "caster" and 0.72) or (playerClass == "PALADIN" and 0.65) or 0
                    fitLabel = "★ 回蓝涂油"
                elseif def.tag == "proc_oil" then
                    affinity = (mode == "melee_2h" or mode == "melee_dw" or mode == "melee_1h") and 0.78 or 0
                    fitLabel = "特效涂油"
                end
            elseif def.cat == "gadget" then
                if def.tag == "scope" then
                    affinity = (mode == "ranged" and 1.0) or (hasRanged and 0.75) or 0
                    fitLabel = mode == "ranged" and "★ 远程必装" or "远程武器可用"
                elseif def.tag == "spike" then
                    local rule = G.classRules[playerClass]
                    affinity = (pKey == "tank_plate" and 1.0) or (hasShield and 0.85) or ((rule and rule.shield) and 0.45) or 0
                    fitLabel = "★ 盾坦反伤"
                elseif def.tag == "2h_haste" then
                    affinity = (mode == "melee_2h" or hasTwoHand) and 0.92 or 0
                    fitLabel = "★ 双手攻速"
                elseif def.tag == "spurs" then
                    affinity = (targetLv >= 40) and 0.85 or 0
                    fitLabel = "跑图骑乘+4%"
                elseif def.tag == "chain" then
                    affinity = (mode == "melee_1h" or mode == "melee_2h" or mode == "melee_dw") and 0.65 or 0
                    fitLabel = "防缴械"
                end
            end

            if affinity > 0 then
                -- Tier progression score: combines spec affinity + recipe tier so Lv.42 picks Lv.35-42 tier, not Lv.1!
                local tierFactor = 20 + (def.skill or 1) * 0.42 + reqLv * 1.1
                local score = affinity * tierFactor
                local price, qty = G.GetSupplyMarketPrice(def.id)
                local bagCount = getCount and (getCount(def.id, false) or 0) or 0

                local cIdx = catIndexByKey[def.cat]
                lists[cIdx][#lists[cIdx] + 1] = {
                    isSupply = true,
                    catIndex = cIdx,
                    def = def,
                    item = {
                        id = def.id,
                        key = "sup:" .. tostring(def.id),
                        name = meta.name,
                        baseName = meta.name,
                        link = meta.link,
                        icon = meta.icon,
                        quality = meta.quality,
                        reqLevel = reqLv,
                        price = price or 0,
                        qty = qty or 0,
                    },
                    reqLevel = reqLv,
                    score = score,
                    affinity = affinity,
                    fitLabel = fitLabel,
                    desc = meta.desc,
                    price = price or 0,
                    hasPrice = (price ~= nil and price > 0),
                    bagCount = bagCount,
                }
            end
        end
    end

    local chosen = {}
    local allRecs = {}
    local levelPicks = (AllSetDB.levelSupplyPicks or {})[pKey] or {}

    for cIdx = 1, 5 do
        local list = lists[cIdx]
        table.sort(list, function(a, b)
            -- Prefer items actually available on AH when scores are close, otherwise highest suitability score
            if a.hasPrice ~= b.hasPrice and math.abs(a.score - b.score) < 12 then
                return a.hasPrice
            end
            if math.abs(a.score - b.score) > 0.05 then
                return a.score > b.score
            end
            if a.hasPrice and b.hasPrice and a.price ~= b.price then
                return a.price < b.price
            end
            return a.reqLevel > b.reqLevel
        end)

        local cap = (tonumber(AllSetDB.maxItemGold) or 0) * 10000
        local best, fallback
        for _, entry in ipairs(list) do
            if not entry.hasPrice or cap <= 0 or entry.price <= cap then
                if entry.item.id == levelPicks[cIdx] then best = entry; break end
                if entry.affinity >= 0.65 then
                    fallback = fallback or entry
                    if entry.hasPrice and not best then best = entry end
                end
            end
        end
        best = best or fallback
        chosen[cIdx] = best
        if best then allRecs[#allRecs + 1] = best end
    end

    G.supplyLists = lists
    G.supplyChosen = chosen
    G.supplyAllRecs = allRecs
end

function G.GetFilteredSupplies(catIndex, searchText)
    local source = (catIndex == 0) and (G.supplyAllRecs or {}) or (G.supplyLists and G.supplyLists[catIndex] or {})
    local db = AllSetDB or {}
    local query = searchText and strtrim(searchText):lower() or ""
    local maxCopper = (tonumber(db.maxItemGold) or 0) * 10000

    local out = {}
    for _, entry in ipairs(source) do
        local passCap = (maxCopper <= 0) or (not entry.hasPrice) or (entry.price <= maxCopper)
        if passCap then
            local keep = true
            if query ~= "" then
                local nm = (entry.item.name or ""):lower()
                local ds = (entry.desc or ""):lower()
                local ft = (entry.fitLabel or ""):lower()
                if not (nm:find(query, 1, true) or ds:find(query, 1, true) or ft:find(query, 1, true)) then
                    keep = false
                end
            end
            if keep then out[#out + 1] = entry end
        end
    end

    local sortBy = db.sortBy or "delta"
    local asc = db.sortAsc and true or false

    table.sort(out, function(a, b)
        local va, vb
        if sortBy == "price" then
            va = a.hasPrice and a.price or 999999999
            vb = b.hasPrice and b.price or 999999999
        elseif sortBy == "level" then
            va, vb = a.reqLevel, b.reqLevel
        elseif sortBy == "value" then
            va = (a.hasPrice and a.price > 0) and (a.score / math.max(0.05, a.price / 10000)) or 0
            vb = (b.hasPrice and b.price > 0) and (b.score / math.max(0.05, b.price / 10000)) or 0
        else
            va, vb = a.score, b.score
        end
        if math.abs(va - vb) > 0.001 then
            if asc then return va < vb else return va > vb end
        end
        return (a.item.name or "") < (b.item.name or "")
    end)

    return out
end
