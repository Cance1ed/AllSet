local addonName, G = ...
local Workshop = {}
G.Workshop = Workshop
Workshop.VERSION = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "2.4.0"

-- Core spell IDs (verified on WoW Forever / Interface 16001)
Workshop.SPELL_PICK_LOCK  = 1804
Workshop.SPELL_DISENCHANT = 13262
Workshop.SPELL_COMPREHEND = 1296017 -- WoW Forever Mage Comprehension

-- WoW Forever Comprehension scrolls (optional toggle, off by default)
Workshop.COMPREHEND_SCROLLS = {
    [211780] = true, [211784] = true, [211785] = true, [211786] = true, [211787] = true,
    [211853] = true, [211854] = true, [211855] = true, [213543] = true, [213544] = true,
    [213545] = true, [213546] = true, [213547] = true, [281015] = true, [281016] = true,
    [281017] = true, [281018] = true,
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
    -- Config UI
    CFG_SUBTITLE         = "背包开锁、交易附魔与毒药批量制造",
    CFG_ENCHANTER        = "附魔已学会，已同步 %d 个装备附魔配方",
    CFG_NEED_SYNC        = "附魔已学会，打开一次附魔专业即可同步配方",
    CFG_ROLE_ROGUE       = "当前角色状态：|cff38d9a9已学会 %s|r",
    CFG_ROLE_OTHER       = "当前角色状态：|cffadb5bd未学会开锁（交易盗贼时仍可使用快捷放箱）|r",
    CFG_SEC_BAG          = "背包快捷开锁",
    CFG_BAG_ENABLED      = "启用背包修饰键 + 左键直接开锁",
    CFG_BAG_MODIFIER     = "背包触发修饰键：",
    CFG_BAG_DE           = "顺带支持附魔分解（绿/蓝/紫装，跳过装备方案）",
    CFG_BAG_COMPREHEND   = "顺带支持无限服法师卷轴解读",
    CFG_SEC_TRADE        = "交易开锁与附魔",
    CFG_TRADE_ENABLED    = "启用交易栏开锁面板（对所有玩家生效）",
    CFG_TRADE_HOTKEY     = "临时一键开锁热键：",
    CFG_SEC_POISON       = "毒药批量制造",
    CFG_TRADE_ENCHANT    = "交易时显示附魔配方和 AllSet 缺料清单",
    CFG_POISON_HOTKEY    = "临时制毒快捷键：",
    CFG_POISON_HINT      = "左键录制，右键清空。仅在毒药界面生效，达到数量后停止。",
    CFG_HOTKEY_NONE      = "未设置（点击录制）",
    CFG_HOTKEY_WAIT      = "请按任意键... (ESC取消)",
    CFG_HOTKEY_HINT      = "左键录制，右键清空；仅在交易栏有待开锁箱且脱战时临时生效",
    CFG_TRADE_SOUND      = "检测到锁箱 / 开锁完成时播放提示音",
    CFG_AUTO_WHISPER_MIS = "对方误放普通交易格时自动密语提醒放第7格",
    CFG_AUTO_WHISPER_DON = "开锁读条完成后自动密语提醒对方点确认",
    CFG_CUSTOMER_HELPER  = "交易盗贼时显示「放入锁箱」快捷按钮",
    CFG_MACRO_MODE       = "交易第7格施法方式：",
    CFG_MACRO_M1         = "标准模式（推荐，ClickTargetTradeButton）",
    CFG_MACRO_M2         = "兼容模式（/click TradeRecipientItem7）",
    CFG_CLOSE            = "关闭",
    CFG_RESET            = "恢复默认",
    CFG_RESET_DONE       = "已恢复默认设置。",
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
    STATUS_MISPLACED     = "Locked box placed in normal trade slot!",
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
    -- Config UI
    CFG_SUBTITLE         = "Bag lockpicking, trade enchants and poison batches",
    CFG_ENCHANTER        = "Enchanting learned, %d equipment enchants synced",
    CFG_NEED_SYNC        = "Open Enchanting once to sync your learned recipes.",
    CFG_ROLE_ROGUE       = "Character: |cff38d9a9Knows %s|r",
    CFG_ROLE_OTHER       = "Character: |cffadb5bdNo Pick Lock (Customer helper still works when trading Rogues)|r",
    CFG_SEC_BAG          = "Bag Quick Unlock",
    CFG_BAG_ENABLED      = "Enable Modifier + Left-Click unlock in bags",
    CFG_BAG_MODIFIER     = "Bag Modifier Key:",
    CFG_BAG_DE           = "Also support Disenchant (Uncommon-Epic, skips gear sets)",
    CFG_BAG_COMPREHEND   = "Also support WoW Forever Mage Comprehension scrolls",
    CFG_SEC_TRADE        = "Trade Lockpicking & Enchanting",
    CFG_TRADE_ENABLED    = "Enable Trade Unlock Panel (works for all players)",
    CFG_TRADE_HOTKEY     = "Temporary Unlock Hotkey:",
    CFG_SEC_POISON       = "Poison Crafting",
    CFG_TRADE_ENCHANT    = "Show trade enchants and AllSet shopping list",
    CFG_POISON_HOTKEY    = "Temporary Poison Hotkey:",
    CFG_POISON_HINT      = "Click to bind, right-click to clear. Active in Poisons until the target is met.",
    CFG_HOTKEY_NONE      = "None (Click to bind)",
    CFG_HOTKEY_WAIT      = "Press any key... (ESC cancels)",
    CFG_HOTKEY_HINT      = "Left-click to bind, right-click to clear; active only when a locked box is in slot 7 out of combat",
    CFG_TRADE_SOUND      = "Play alert sound when box placed / unlocked",
    CFG_AUTO_WHISPER_MIS = "Auto-whisper if partner puts lockbox in slots 1-6",
    CFG_AUTO_WHISPER_DON = "Auto-whisper when lockpicking finishes",
    CFG_CUSTOMER_HELPER  = "Show 'Place Lockbox' button when trading a Rogue",
    CFG_MACRO_MODE       = "Slot 7 Cast Method:",
    CFG_MACRO_M1         = "Standard (Recommended, ClickTargetTradeButton)",
    CFG_MACRO_M2         = "Fallback (/click TradeRecipientItem7ItemButton)",
    CFG_CLOSE            = "Close",
    CFG_RESET            = "Reset Defaults",
    CFG_RESET_DONE       = "Settings reset to defaults.",
}

Workshop.L = isZH and L_ZH or L_EN

-------------------------------------------------------------------------------
--  SavedVariables & Defaults
-------------------------------------------------------------------------------
Workshop.DEFAULTS = {
    bagEnabled          = true,
    bagModifier         = "ALT",       -- "ALT" | "CTRL" | "SHIFT"
    bagDisenchant       = false,
    bagComprehend       = false,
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

function Workshop:IsModifierDown()
    local mod = self.db and self.db.bagModifier or "ALT"
    if mod == "CTRL" then
        return IsControlKeyDown() and not IsAltKeyDown() and not IsShiftKeyDown()
    elseif mod == "SHIFT" then
        return IsShiftKeyDown() and not IsAltKeyDown() and not IsControlKeyDown()
    else
        return IsAltKeyDown() and not IsControlKeyDown() and not IsShiftKeyDown()
    end
end

function Workshop:GetModifierLabel()
    local mod = self.db and self.db.bagModifier or "ALT"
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
    if not info or not info.itemID then return nil, nil end

    local tip = C_TooltipInfo and C_TooltipInfo.GetBagItem and C_TooltipInfo.GetBagItem(bag, slot)
    local isLocked, skillTooLow, reqText, notDisenchantable = self:AnalyzeTooltipLines(tip and tip.lines)

    local result = {
        bag = bag,
        slot = slot,
        itemID = info.itemID,
        hyperlink = info.hyperlink,
        iconFileID = info.iconFileID,
        isLocked = isLocked,
        skillTooLow = skillTooLow,
        reqText = reqText,
        containerLocked = info.isLocked,
    }

    -- 1) Rogue Pick Lock
    if isLocked and self:CanPickLock() then
        return self.SPELL_PICK_LOCK, result
    end

    if not checkOptionalSpells then
        return nil, result
    end

    -- 2) Optional: WoW Forever Mage Comprehension Scrolls
    if self.db and self.db.bagComprehend and self.COMPREHEND_SCROLLS[info.itemID] and self:IsSpellKnown(self.SPELL_COMPREHEND) then
        return self.SPELL_COMPREHEND, result
    end

    -- 3) Optional: Enchanting Disenchant
    if self.db and self.db.bagDisenchant and self:IsSpellKnown(self.SPELL_DISENCHANT) then
        local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(info.itemID)
        local isWeapon = Enum and Enum.ItemClass and classID == Enum.ItemClass.Weapon
        local isArmor  = Enum and Enum.ItemClass and classID == Enum.ItemClass.Armor
        local isCosmetic = Enum and Enum.ItemArmorSubclass and subID == Enum.ItemArmorSubclass.Cosmetic
        local q = info.quality or 0
        if (isWeapon or isArmor) and q >= 2 and q <= 4 and not (isArmor and isCosmetic)
            and not notDisenchantable
            and not (C_Container.GetContainerItemEquipmentSetInfo and C_Container.GetContainerItemEquipmentSetInfo(bag, slot))
        then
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
            if info and info.itemID then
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
