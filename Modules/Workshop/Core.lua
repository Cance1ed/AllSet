local _, G = ...
local Workshop = {}
G.Workshop = Workshop
Workshop.VERSION = G.VERSION

-- Core spell IDs (verified on WoW Forever / Interface 16001)
Workshop.SPELL_PICK_LOCK  = 1804
Workshop.SPELL_DISENCHANT = 13262
Workshop.SPELL_COMPREHEND = 1296017 -- WoW Forever Mage Comprehension

-- The player-facing spell and its spellbook variants share a localized name.
-- Do not infer that a triggered spell is known from its name or item tier.
local comprehendSpells = { Workshop.SPELL_COMPREHEND, 1309965, 1309973, 1310029, 1310030 }
local COMPREHENSION = 3012
-- Scroll item ID -> minimum Comprehension skill.
Workshop.COMPREHEND_SCROLLS = {
    [211780] = 1,  [211785] = 1,  [211786] = 1,  [211787] = 1,
    [211784] = 15, [211853] = 15, [211854] = 15, [211855] = 15,
    [213543] = 50, [213544] = 50, [213545] = 50, [213546] = 50, [213547] = 50,
    [281015] = 175, [281016] = 175, [281017] = 175, [281018] = 175,
}

Workshop.FIRST_BAG = (Enum and Enum.BagIndex and Enum.BagIndex.Backpack) or 0
Workshop.LAST_BAG  = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5

-------------------------------------------------------------------------------
--  Localization (zhCN / zhTW / enUS)
-------------------------------------------------------------------------------
local locale = GetLocale()
local isZH = (locale == "zhCN" or locale == "zhTW")

local L_ZH = {
    ADDON_TITLE          = "All Set · 随身工坊",
    PREFIX               = "|cff38d9a9[随身工坊]|r ",
    MOD_ALT              = "Alt",
    MOD_CTRL             = "Ctrl",
    MOD_SHIFT            = "Shift",
    TIP_HINT_ACTION      = "|cff38d9a9[随身工坊]|r 按住 |cffffd43b%s + 左键|r 直接施放：%s",
    TIP_HINT_CLICK_NOW   = ">>> 点击左键立即施放：%s <<<",
    TIP_SKILL_LOW        = "|cffff6b6b[随身工坊]|r 技能等级不足（%s）",
    SCROLL_BADGE         = "理解",
    DE_BADGE             = "分解",
    SCROLL_UNLEARNED     = "尚未学会「理解卷轴」，请先向法师训练师学习。",
    SCROLL_SKILL_LOW     = "当前理解 %d，解读这张卷轴需要 %d。",
    SCROLL_NEED          = "需要理解 %d。",
    TRADE_TITLE_ROGUE    = "交易开锁助手",
    TRADE_TITLE_CUSTOMER = "自助放箱助手",
    BTN_UNLOCK           = "一键开锁",
    BTN_UNLOCK_KEY       = "一键开锁 [%s]",
    STATUS_WAIT_BOX      = "请对方把锁箱放入第 7 格",
    STATUS_NOT_LOCKED    = "第 7 格未检测到锁箱",
    STATUS_NO_PICK       = "未检测到开锁技能",
    STATUS_READY         = "已检测到第7格上锁宝箱",
    STATUS_CASTING       = "正在开锁中...",
    STATUS_UNLOCKED      = "开锁完成！请点击【交易】确认",
    STATUS_SKILL_LOW     = "开锁熟练度不足",
    STATUS_MISPLACED     = "对方把宝箱放进了普通交易格！",
    BTN_WHISPER_SLOT7    = "密语提醒放第7格",
    BTN_WHISPER_SKILL    = "密语告知技能不足",
    WHISPER_SLOT7        = "请把宝箱放到最下面【不会被交易】的第7格里，我直接帮你开锁~",
    WHISPER_SKILL_LOW    = "不好意思，这个箱子需要的开锁技能我当前熟练度还不够（%s）。",
    WHISPER_DONE         = "已经开好啦，直接点【交易】确认就行！",
    BTN_PUT_LOCKBOX      = "放入锁箱 (剩 %d 个)",
    STATUS_WAIT_ROGUE    = "等待盗贼开锁中...（包里还剩 %d 个）",
    STATUS_CUST_UNLOCKED = "宝箱已开锁！请点击【交易】确认",
    ERR_NO_LOCKBOX       = "背包里没有可放入的上锁宝箱。",
    ERR_IN_COMBAT        = "战斗中无法执行此操作。",
    BATCH_CREATE         = "批量制造",
    BATCH_CONTINUE       = "继续制造",
    BATCH_QUANTITY       = "数量",
    BATCH_WHEEL          = "左键或上下滚动滚轮制造，右键设置快捷键。",
    BATCH_MANUAL         = "免材料时每次操作制造 %d 个，达到目标后停止。",
    BATCH_KEY            = "制毒快捷键  %s",
    BATCH_LIMIT          = "材料最多可制造 %d 个",
    BATCH_MULTIPLE       = "每次产出 %d 个，请输入 %d 的倍数",
    BATCH_PROGRESS       = "已制造 %d / %d 个",
    BATCH_DONE           = "已完成 %d 个",
    BATCH_INVALID        = "请输入 1–999 之间的数量",
    BATCH_FAILED         = "制造未开始，请检查当前配方和材料。",
    -- Workshop settings
    CFG_TITLE             = "随身工坊",
    CFG_BACK              = "返回设置",
    CFG_SAVE              = "更改自动保存到当前角色",
    CFG_RESET             = "恢复默认",
    CFG_RESET_ASK         = "恢复随身工坊的默认设置？",
    CFG_RESET_YES         = "确认恢复",
    CFG_CANCEL            = "取消",
    CFG_RESET_DONE        = "随身工坊已恢复默认设置。",
    CFG_SEC_BAG           = "背包操作",
    CFG_BAG_ENABLED       = "快捷操作",
    CFG_BAG_HINT          = "卷轴只用理解，锁箱只用开锁，装备分解需单独开启。",
    CFG_BAG_MODIFIER      = "触发按键",
    CFG_MOD_HINT          = "按住 %s，再左键点击物品。",
    CFG_BAG_DE            = "分解装备",
    CFG_BAG_DE_HINT       = "仅限绿、蓝、紫装，跳过已加入装备方案的物品。",
    CFG_DE_KEY            = "分解按键",
    CFG_FOLLOW            = "跟随",
    CFG_DE_FOLLOW         = "跟随 %s + 左键，按物品区分。",
    CFG_DE_HINT           = "分解装备时按 %s + 左键。",
    CFG_SEC_TRADE         = "交易开锁",
    CFG_ROLE_ROGUE        = "已学会开锁",
    CFG_ROLE_OTHER        = "当前角色未学开锁",
    CFG_TRADE_ENABLED     = "交易开锁面板",
    CFG_TRADE_HINT        = "对方将锁箱放入第 7 格时，显示开锁按钮。",
    CFG_TRADE_HOTKEY      = "开锁快捷键",
    CFG_HOTKEY_HINT       = "仅在脱战且第 7 格有锁箱时生效。",
    CFG_MACRO_MODE        = "开锁方式",
    CFG_MACRO_HINT        = "标准方式无效时再选兼容。",
    CFG_MACRO_M1          = "标准",
    CFG_MACRO_M2          = "兼容",
    CFG_CUSTOMER_HELPER   = "快捷放箱",
    CFG_CUSTOMER_HINT     = "与盗贼交易时，可一键将自己的锁箱放入第 7 格。",
    CFG_SEC_ALERTS        = "开锁提醒",
    CFG_TRADE_SOUND       = "提示音",
    CFG_SOUND_HINT        = "检测到锁箱或开锁完成时播放声音。",
    CFG_AUTO_WHISPER_MIS  = "放错位置时密语",
    CFG_MIS_HINT          = "对方将锁箱放在普通交易格时，提醒改放第 7 格。",
    CFG_AUTO_WHISPER_DON  = "开锁完成后密语",
    CFG_DONE_HINT         = "提醒对方点击交易按钮完成确认。",
    CFG_SEC_ENCHANT       = "交易附魔",
    CFG_TRADE_ENCHANT     = "一键附魔与缺料清单",
    CFG_ENCHANT_HINT      = "点击配方给第 7 格装备附魔，缺料可加入购物清单。",
    CFG_ENCHANTER         = "已同步 %d 个配方",
    CFG_NEED_SYNC         = "打开附魔专业即可同步",
    CFG_NO_ENCHANT        = "当前角色未学附魔",
    CFG_SEC_POISON        = "毒药制造",
    CFG_POISON_HOTKEY     = "制毒快捷键",
    CFG_POISON_HINT       = "在「批量制造」上滚动滚轮，做够即停。",
    CFG_HOTKEY_NONE       = "点击绑定",
    CFG_HOTKEY_WAIT       = "请按键…",
    CFG_HOTKEY_RECORD     = "按下新按键，按 Esc 取消。",
    CFG_HOTKEY_TIP        = "点击更换快捷键，右键可清除。",
    CFG_CLEAR             = "清除",
}

local L_EN = {
    ADDON_TITLE          = "All Set · Workshop",
    PREFIX               = "|cff38d9a9[Workshop]|r ",
    MOD_ALT              = "Alt",
    MOD_CTRL             = "Ctrl",
    MOD_SHIFT            = "Shift",
    TIP_HINT_ACTION      = "|cff38d9a9[Workshop]|r Hold |cffffd43b%s + Left-Click|r to cast: %s",
    TIP_HINT_CLICK_NOW   = ">>> Left-Click now to cast: %s <<<",
    TIP_SKILL_LOW        = "|cffff6b6b[Workshop]|r Skill too low (%s)",
    SCROLL_BADGE         = "Read",
    DE_BADGE             = "DE",
    SCROLL_UNLEARNED     = "Learn Comprehend Scroll from a mage trainer first.",
    SCROLL_SKILL_LOW     = "Comprehension %d. This scroll requires %d.",
    SCROLL_NEED          = "Requires Comprehension %d.",
    TRADE_TITLE_ROGUE    = "Trade Lockpick",
    TRADE_TITLE_CUSTOMER = "Lockbox Helper",
    BTN_UNLOCK           = "Pick Lock",
    BTN_UNLOCK_KEY       = "Pick Lock [%s]",
    STATUS_WAIT_BOX      = "Waiting for a box in slot 7",
    STATUS_NOT_LOCKED    = "No locked box in slot 7",
    STATUS_NO_PICK       = "Pick Lock not detected",
    STATUS_READY         = "Locked box detected in slot 7",
    STATUS_CASTING       = "Picking lock...",
    STATUS_UNLOCKED      = "Unlocked! Click Trade to finish",
    STATUS_SKILL_LOW     = "Lockpicking skill too low",
    STATUS_MISPLACED     = "Move the lockbox to slot 7.",
    BTN_WHISPER_SLOT7    = "Whisper: Use Slot 7",
    BTN_WHISPER_SKILL    = "Whisper: Skill Low",
    WHISPER_SLOT7        = "Please place the lockbox in the bottom 'Will not be traded' slot so I can unlock it!",
    WHISPER_SKILL_LOW    = "Sorry, my Lockpicking skill isn't high enough for this box (%s).",
    WHISPER_DONE         = "Unlocked! You can click Trade now.",
    BTN_PUT_LOCKBOX      = "Place Lockbox (%d left)",
    STATUS_WAIT_ROGUE    = "Waiting for Rogue... (%d left in bags)",
    STATUS_CUST_UNLOCKED = "Unlocked! Click Trade to finish",
    ERR_NO_LOCKBOX       = "No locked lockboxes found in your bags.",
    ERR_IN_COMBAT        = "Cannot do that while in combat.",
    BATCH_CREATE         = "Batch",
    BATCH_CONTINUE       = "Continue",
    BATCH_QUANTITY       = "Qty",
    BATCH_WHEEL          = "Click or scroll either way to craft. Right-click to bind a key.",
    BATCH_MANUAL         = "Free recipes make %d per input and stop at the target.",
    BATCH_KEY            = "Poison hotkey  %s",
    BATCH_LIMIT          = "Materials for up to %d",
    BATCH_MULTIPLE       = "Makes %d each. Enter a multiple of %d",
    BATCH_PROGRESS       = "Made %d / %d",
    BATCH_DONE           = "Finished %d",
    BATCH_INVALID        = "Enter a quantity from 1 to 999",
    BATCH_FAILED         = "Could not start crafting. Check your recipe and reagents.",
    -- Workshop settings
    CFG_TITLE             = "Workshop",
    CFG_BACK              = "Back to settings",
    CFG_SAVE              = "Changes are saved for this character",
    CFG_RESET             = "Reset defaults",
    CFG_RESET_ASK         = "Reset Workshop settings?",
    CFG_RESET_YES         = "Reset",
    CFG_CANCEL            = "Cancel",
    CFG_RESET_DONE        = "Workshop defaults restored.",
    CFG_SEC_BAG           = "Bag actions",
    CFG_BAG_ENABLED       = "Quick actions",
    CFG_BAG_HINT          = "Scrolls and locks are separate from gear disenchanting.",
    CFG_BAG_MODIFIER      = "Modifier",
    CFG_MOD_HINT          = "Hold %s and left-click an item.",
    CFG_BAG_DE            = "Disenchant gear",
    CFG_BAG_DE_HINT       = "Uncommon to epic gear only. Skips saved equipment sets.",
    CFG_DE_KEY            = "Disenchant key",
    CFG_FOLLOW            = "Auto",
    CFG_DE_FOLLOW         = "Uses %s + click on gear only.",
    CFG_DE_HINT           = "%s + click to disenchant gear.",
    CFG_SEC_TRADE         = "Trade lockpicking",
    CFG_ROLE_ROGUE        = "Pick Lock learned",
    CFG_ROLE_OTHER        = "Pick Lock not learned",
    CFG_TRADE_ENABLED     = "Lockpicking panel",
    CFG_TRADE_HINT        = "Show an unlock button for lockboxes in trade slot 7.",
    CFG_TRADE_HOTKEY      = "Unlock key",
    CFG_HOTKEY_HINT       = "Only for slot 7, outside combat.",
    CFG_MACRO_MODE        = "Unlock method",
    CFG_MACRO_HINT        = "Try fallback if standard fails.",
    CFG_MACRO_M1          = "Standard",
    CFG_MACRO_M2          = "Fallback",
    CFG_CUSTOMER_HELPER   = "Place lockbox",
    CFG_CUSTOMER_HINT     = "Place your own box in slot 7 when trading with a rogue.",
    CFG_SEC_ALERTS        = "Lockbox alerts",
    CFG_TRADE_SOUND       = "Sound alerts",
    CFG_SOUND_HINT        = "Play a sound on detecting a box and after unlocking it.",
    CFG_AUTO_WHISPER_MIS  = "Whisper for misplaced boxes",
    CFG_MIS_HINT          = "Ask the other player to move the box to slot 7.",
    CFG_AUTO_WHISPER_DON  = "Whisper after unlocking",
    CFG_DONE_HINT         = "Remind the other player to confirm the trade.",
    CFG_SEC_ENCHANT       = "Trade enchanting",
    CFG_TRADE_ENCHANT     = "One-click enchants and shopping list",
    CFG_ENCHANT_HINT      = "Click to enchant slot 7 or list missing reagents.",
    CFG_ENCHANTER         = "%d recipes synced",
    CFG_NEED_SYNC         = "Open Enchanting to sync",
    CFG_NO_ENCHANT        = "Enchanting not learned",
    CFG_SEC_POISON        = "Poison crafting",
    CFG_POISON_HOTKEY     = "Crafting key",
    CFG_POISON_HINT       = "Scroll on Batch up to the target.",
    CFG_HOTKEY_NONE       = "Bind key",
    CFG_HOTKEY_WAIT       = "Press a key…",
    CFG_HOTKEY_RECORD     = "Press a key or Esc to cancel.",
    CFG_HOTKEY_TIP        = "Click to change the key, right-click to clear.",
    CFG_CLEAR             = "Clear",
}

Workshop.L = isZH and L_ZH or L_EN

-------------------------------------------------------------------------------
--  SavedVariables & Defaults
-------------------------------------------------------------------------------
Workshop.DEFAULTS = {
    bagEnabled          = true,
    bagModifier         = "ALT",       -- "ALT" | "CTRL" | "SHIFT"
    bagDisenchant       = false,
    disenchantModifier  = "FOLLOW",
    tradeEnabled        = true,
    tradeEnchant        = true,
    tradeHotkey         = "F",         -- Any key name or "NONE"
    poisonHotkey        = "NONE",
    tradeMacroMode      = "CLICKFUNC", -- "CLICKFUNC" | "CLICKBTN"
    soundEnabled        = true,
    autoWhisperMisplaced = false,
    autoWhisperDone     = false,
    customerHelper      = true,
}

function Workshop:InitDB()
    AllSetDB.workshop = AllSetDB.workshop or {}
    -- Scrolls now follow the bag shortcut, including on existing mages.
    AllSetDB.workshop.bagComprehend = nil
    for k, v in pairs(self.DEFAULTS) do
        if AllSetDB.workshop[k] == nil then
            AllSetDB.workshop[k] = v
        end
    end
    self.db = AllSetDB.workshop
end

function Workshop:ResetDB()
    AllSetDB.workshop = {}
    self:InitDB()
    if self.OnConfigChanged then
        self:OnConfigChanged()
    end
end

function Workshop:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(self.L.PREFIX .. tostring(msg))
end

-------------------------------------------------------------------------------
--  Safe Client API Helpers (WoW 12.x / Interface 16001)
-------------------------------------------------------------------------------
function Workshop.IsSecret(val)
    return issecretvalue ~= nil and issecretvalue(val) == true
end

function Workshop:IsSpellKnown(spellID)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        return C_SpellBook.IsSpellKnown(spellID) and true or false
    end
    if IsSpellKnown then
        return IsSpellKnown(spellID) and true or false
    end
    return false
end

function Workshop:GetSpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(spellID)
        if name and name ~= "" then return name end
    end
    if GetSpellInfo then
        local name = GetSpellInfo(spellID)
        if name and name ~= "" then return name end
    end
    return nil
end

function Workshop:GetSpellTexture(spellID)
    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(spellID)
    end
    if GetSpellTexture then
        return GetSpellTexture(spellID)
    end
    return 136058 -- Pick Lock fallback icon
end

function Workshop:CanPickLock()
    if self:IsSpellKnown(self.SPELL_PICK_LOCK) then return true end
    return C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook
        and C_SpellBook.IsSpellKnownOrInSpellBook(self.SPELL_PICK_LOCK) or false
end

function Workshop:CanDisenchant()
    local id = self.SPELL_DISENCHANT
    if self:IsSpellKnown(id) or (IsPlayerSpell and IsPlayerSpell(id)) then return true end
    return C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook
        and C_SpellBook.IsSpellKnownOrInSpellBook(id) or false
end

function Workshop:IsComprehensionSpell(spellID)
    for _, id in ipairs(comprehendSpells) do
        if id == spellID then return true end
    end
    return false
end

function Workshop:GetComprehensionSpell()
    if select(2, UnitClass("player")) ~= "MAGE" then return end
    local inBook = C_SpellBook and (C_SpellBook.IsSpellKnownOrInSpellBook or C_SpellBook.IsSpellInSpellBook)
    for _, id in ipairs(comprehendSpells) do
        if self:IsSpellKnown(id) or (inBook and inBook(id)) then
            local override = C_Spell and C_Spell.GetOverrideSpell and C_Spell.GetOverrideSpell(id)
            if override and self:IsComprehensionSpell(override) then return override end
            return id
        end
    end
end

local function ComprehensionSkill()
    local get = C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID
    if get then
        local ok, info = pcall(get, COMPREHENSION)
        local level = ok and info and tonumber(info.skillLevel)
        if level and level > 0 then return level end
    end
    if not (GetNumSkillLines and GetSkillLineInfo) then return end
    for i = 1, GetNumSkillLines() or 0 do
        local name, header, _, level = GetSkillLineInfo(i)
        if not header and (name == "理解" or name == "Comprehension") and level and level > 0 then
            return level
        end
    end
end

function Workshop:ModifierFor(spellID)
    local db = self.db
    if spellID == self.SPELL_DISENCHANT and db then
        local key = db.disenchantModifier
        if key == "ALT" or key == "CTRL" or key == "SHIFT" then return key end
    end
    return db and db.bagModifier or "ALT"
end

function Workshop:IsModifierDown(spellID)
    local mod = self:ModifierFor(spellID)
    if mod == "CTRL" then
        return IsControlKeyDown() and not IsAltKeyDown() and not IsShiftKeyDown()
    elseif mod == "SHIFT" then
        return IsShiftKeyDown() and not IsAltKeyDown() and not IsControlKeyDown()
    else
        return IsAltKeyDown() and not IsControlKeyDown() and not IsShiftKeyDown()
    end
end

function Workshop:GetModifierLabel(spellID)
    local mod = self:ModifierFor(spellID)
    if mod == "CTRL" then return self.L.MOD_CTRL end
    if mod == "SHIFT" then return self.L.MOD_SHIFT end
    return self.L.MOD_ALT
end

function Workshop:PlayAlertSound(kind)
    if not (self.db and self.db.soundEnabled) then return end
    if type(PlaySound) ~= "function" then return end
    local sk = SOUNDKIT or {}
    local soundID
    if kind == "done" then
        soundID = sk.IG_QUEST_LIST_COMPLETE or sk.UI_PROFESSIONS_WINDOW_OPEN or 878
    else
        soundID = sk.TELL_MESSAGE or sk.IG_PLAYER_INVITE or sk.READY_CHECK or 3081
    end
    pcall(PlaySound, soundID, "Master")
end

function Workshop:SendWhisper(target, msg)
    if not target or target == "" or not msg or msg == "" then return false end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return false
    end
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        local ok = pcall(C_ChatInfo.SendChatMessage, msg, "WHISPER", nil, target)
        return ok
    elseif SendChatMessage then
        local ok = pcall(SendChatMessage, msg, "WHISPER", nil, target)
        return ok
    end
    return false
end

function Workshop:BuildTradeUnlockMacro()
    local spellName = self:GetSpellName(self.SPELL_PICK_LOCK) or "Pick Lock"
    if self.db and self.db.tradeMacroMode == "CLICKBTN" then
        return "/cast " .. spellName .. "\n/click TradeRecipientItem7ItemButton"
    end
    return "/cast " .. spellName .. "\n/run ClickTargetTradeButton(7)"
end

-------------------------------------------------------------------------------
--  Tooltip & Lockbox Inspection
-------------------------------------------------------------------------------
local function IsRedColor(color)
    if not color then return false end
    local r = color.r or color[1] or 0
    local g = color.g or color[2] or 0
    local b = color.b or color[3] or 0
    return r > 0.85 and g < 0.25 and b < 0.25
end

-- A red class restriction or a red item name is not a skill check.
local function ScrollRequirementUnmet(lines)
    for _, line in ipairs(lines or {}) do
        local text = line.leftText
        if not Workshop.IsSecret(text) and text and IsRedColor(line.leftColor)
            and (text:find("理解") or text:find("Comprehension", 1, true))
            and text:find("%d+") then return true end
    end
    return false
end

local function InspectScroll(result, required, lines)
    local L = Workshop.L
    if select(2, UnitClass("player")) ~= "MAGE" then return nil, result end
    local spell = Workshop:GetComprehensionSpell()
    if not spell then
        result.scrollHint = L.SCROLL_UNLEARNED
        return nil, result
    end
    local level = ComprehensionSkill()
    if level and level < required then
        result.scrollHint = L.SCROLL_SKILL_LOW:format(level, required)
    elseif not level and ScrollRequirementUnmet(lines) then
        result.scrollHint = L.SCROLL_NEED:format(required)
    end
    if result.scrollHint then return nil, result end
    return spell, result
end

-- Parse C_TooltipInfo lines to check if an item is locked and whether the
-- player's lockpicking skill is sufficient.
function Workshop:AnalyzeTooltipLines(lines)
    if not lines then return false, false, nil, false end
    local isLocked = false
    local skillTooLow = false
    local reqText = nil
    local notDisenchantable = false
    local lockedText = LOCKED or "Locked"
    local noDeText = ITEM_DISENCHANT_NOT_DISENCHANTABLE
    local pickName = self:GetSpellName(self.SPELL_PICK_LOCK)

    for _, line in ipairs(lines) do
        local text = line and line.leftText
        if not self.IsSecret(text) and text then
            -- Trade tooltips can wrap the lock marker in inline colors.
            if text:find("|c", 1, true) then
                text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
            end
            if text:find("^%s") or text:find("%s$") then text = text:match("^%s*(.-)%s*$") end
            if text == lockedText or text == "已锁定" or text == "已鎖定"
                or text == "已上锁" or text == "已上鎖" or text == "Locked" then
                isLocked = true
            elseif noDeText and text == noDeText then
                notDisenchantable = true
            elseif isLocked and IsRedColor(line.leftColor) then
                -- After the "Locked" line, a red requirement line (e.g. "Requires Lockpicking (175)")
                -- indicates insufficient skill or missing key.
                if (pickName and text:find(pickName, 1, true))
                    or text:find("%(%d+%)")
                    or text:find("开锁")
                    or text:find("開鎖")
                    or text:find("Lockpick")
                then
                    skillTooLow = true
                    reqText = text
                end
            end
        end
    end

    return isLocked, skillTooLow, reqText, notDisenchantable
end

-- Inspect a bag item and return: spellID (or nil), info table { isLocked, skillTooLow, reqText, itemInfo }
function Workshop:InspectBagItem(bag, slot, checkOptionalSpells)
    if bag == nil or slot == nil then return nil, nil end
    if bag < self.FIRST_BAG or bag > self.LAST_BAG then return nil, nil end

    local info = C_Container and C_Container.GetContainerItemInfo(bag, slot)
    if not info or self.IsSecret(info.itemID) or not info.itemID or self.IsSecret(info.hyperlink)
        or self.IsSecret(info.isLocked) or self.IsSecret(info.quality) then return nil, nil end

    local tip = C_TooltipInfo and C_TooltipInfo.GetBagItem and C_TooltipInfo.GetBagItem(bag, slot)
    local isLocked, skillTooLow, reqText, notDisenchantable = self:AnalyzeTooltipLines(tip and tip.lines)

    local result = {
        bag = bag,
        slot = slot,
        itemID = info.itemID,
        hyperlink = info.hyperlink,
        guid = tip and not self.IsSecret(tip.guid) and tip.guid or nil,
        iconFileID = info.iconFileID,
        isLocked = isLocked,
        skillTooLow = skillTooLow,
        reqText = reqText,
        containerLocked = info.isLocked,
    }

    -- Scrolls have their own lock type. Never fall back to Pick Lock or
    -- Disenchant, including on a rogue looking at a mage-only scroll.
    local required = self.COMPREHEND_SCROLLS[info.itemID]
    if required then
        result.isLocked, result.skillTooLow, result.reqText = false, false, nil
        if checkOptionalSpells and self.db then
            return InspectScroll(result, required, tip and tip.lines)
        end
        return nil, result
    end

    -- Rogue Pick Lock
    if isLocked then
        if self:CanPickLock() then return self.SPELL_PICK_LOCK, result end
        return nil, result
    end

    if not checkOptionalSpells then
        return nil, result
    end

    -- Optional: Enchanting Disenchant
    if self.db and self.db.bagDisenchant and self:CanDisenchant()
        and C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, loc, _, classID, subID = C_Item.GetItemInfoInstant(info.itemID)
        local isWeapon = Enum and Enum.ItemClass and classID == Enum.ItemClass.Weapon
        local isArmor  = Enum and Enum.ItemClass and classID == Enum.ItemClass.Armor
        local isCosmetic = Enum and Enum.ItemArmorSubclass and subID == Enum.ItemArmorSubclass.Cosmetic
        local q = info.quality or 0
        if (isWeapon or isArmor) and loc and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
            and q >= 2 and q <= 4 and not (isArmor and isCosmetic) and not info.isLocked
            and not notDisenchantable
            and not (C_Container.GetContainerItemEquipmentSetInfo and C_Container.GetContainerItemEquipmentSetInfo(bag, slot))
        then
            if type(EUI_Bags) == "table" and type(EUI_Bags.IsItemProtected) == "function" then
                local ok, protected = pcall(EUI_Bags.IsItemProtected, info.itemID)
                if not ok or self.IsSecret(protected) or protected then return nil, result end
            end
            return self.SPELL_DISENCHANT, result
        end
    end

    return nil, result
end

-- Inspect recipient's trade slot (1..7)
function Workshop:InspectTradeTargetSlot(slot)
    local name, texture, quantity, quality, isUsable, enchantment, itemID = GetTradeTargetItemInfo(slot)
    if not name then return nil end

    local link = GetTradeTargetItemLink(slot)
    local tip = C_TooltipInfo and C_TooltipInfo.GetTradeTargetItem and C_TooltipInfo.GetTradeTargetItem(slot)
    local isLocked, skillTooLow, reqText = self:AnalyzeTooltipLines(tip and tip.lines)
    if self.COMPREHEND_SCROLLS[itemID] then isLocked, skillTooLow, reqText = false, false, nil end

    return {
        slot = slot,
        name = name,
        texture = texture,
        quantity = quantity,
        quality = quality,
        isUsable = isUsable,
        enchantment = enchantment,
        link = link,
        itemID = itemID and itemID > 0 and itemID or nil,
        isLocked = isLocked,
        skillTooLow = skillTooLow,
        reqText = reqText,
    }
end

-- Return list of all locked lockboxes in player's bags (for customer helper)
function Workshop:GetLockedBagItems()
    local list = {}
    for bag = self.FIRST_BAG, self.LAST_BAG do
        local numSlots = C_Container and C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, numSlots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not self.COMPREHEND_SCROLLS[info.itemID] then
                local tip = C_TooltipInfo and C_TooltipInfo.GetBagItem and C_TooltipInfo.GetBagItem(bag, slot)
                local isLocked = self:AnalyzeTooltipLines(tip and tip.lines)
                if isLocked then
                    list[#list + 1] = {
                        bag = bag,
                        slot = slot,
                        itemID = info.itemID,
                        link = info.hyperlink,
                        texture = info.iconFileID,
                        containerLocked = info.isLocked,
                    }
                end
            end
        end
    end
    return list
end
