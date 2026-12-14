local addonName, M = ...
local G = AllSetCore
local Workshop = G.Workshop

-- The player-facing spell and its spellbook variants share a localized name.
-- Do not infer that a triggered spell is known from its name or item tier.
local comprehendSpells = { Workshop.SPELL_COMPREHEND, 1309965, 1309973, 1310029, 1310030 }
local COMPREHENSION = 3012

function Workshop:CanPickLock()
    if self:IsSpellKnown(self.SPELL_PICK_LOCK) then return true end
    return C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook
        and C_SpellBook.IsSpellKnownOrInSpellBook(self.SPELL_PICK_LOCK) or false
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

-- A red class restriction or a red item name is not a skill check.
local function ScrollRequirementUnmet(lines)
    for _, line in ipairs(lines or {}) do
        local text = line.leftText
        if not Workshop.IsSecret(text) and text and Workshop.IsRedColor(line.leftColor)
            and (text:find("理解") or text:find("Comprehension", 1, true))
            and text:find("%d+") then return true end
    end
    return false
end

function Workshop:InspectScroll(result, required, lines)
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
