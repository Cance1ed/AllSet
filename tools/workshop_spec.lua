-- Exercise the real settings switch, integrated module and cart without a game client.
dofile("tools/prep_plan_spec.lua")

local function upvalue(fn, key)
    for i = 1, 100 do
        local name, value = debug.getupvalue(fn, i)
        if name == key then return value end
        if not name then break end
    end
    error("missing " .. key)
end

local G = upvalue(SlashCmdList.ALLSET, "G")
GetLocale = function() return "zhCN" end
InCombatLockdown = function() return false end
local newFrame = CreateFrame
CreateFrame = function(...)
    local frame = newFrame(...)
    frame.UnregisterEvent = function() end
    return frame
end
C_AddOns = { IsAddOnLoaded = function() return false end }
C_TradeSkillUI = {}
for line in io.lines("AllSet.toc") do
    if line:match("^Modules") and line:match("%.lua$") then
        local path = line:gsub("\\", "/")
        assert(loadfile(path))("AllSet", G)
    end
end
local W = G.Workshop
AllSetDB.workshopEnabled = nil
G.EnsureDefaults()
W:ApplyEnabled()
assert(not W.active and not W.db and not AllSetDB.workshopEnabled)
assert(not SlashCmdList.QUICKLOCK and not SLASH_QUICKLOCK1)

G.UI.AnimateOpen = function(frame)
    frame:Show()
    frame.scripts.OnShow(frame)
end
assert(loadfile("Window.lua"))("AllSet", G)
assert(loadfile("Tab_Settings.lua"))("AllSet", G)
SlashCmdList.ALLSET("workshop")
assert(G.GetActiveTab() == "settings")
local control = upvalue(G.Tabs.settings.Refresh, "switches").workshopEnabled
local function toggle() control.scripts.OnClick(control) end
local cart = AllSetDB.cart
toggle()
assert(W.active and W.db == AllSetDB.workshop and G.Tabs.settings.workshopButton:IsShown())
assert(W.db.tradeHotkey == "F" and W.db.poisonHotkey == "NONE")
local saved = W.db
saved.poisonHotkey = "CTRL-J"
local book = AllSetDB.workshopBook
book.learned[20010] = { name = "Bracer" }
local inventory = { [16203] = 4, [16204] = 6, [11145] = 1 }
C_Item.GetItemCount = function(id) return inventory[id] or 0 end
local item = { loc = "WRIST", class = 4, sub = 1 }
local options = W:EnchantOptions(item, 20010)
assert(#options == 1 and options[1].materials[1].need == 2)
assert(#W:EnchantOptions({ loc = "NECK", class = 4, sub = 0 }, 20010) == 0)
toggle()
assert(not W.active and not G.Tabs.settings.workshopButton:IsShown())
toggle()
assert(W.active and W.db == saved and W.db.poisonHotkey == "CTRL-J")
assert(AllSetDB.cart == cart and AllSetDB.workshopBook == book)
assert(not SlashCmdList.QUICKLOCK and not SLASH_QUICKLOCK1)

-- Use the actual Workshop view, themed controls, and recording callbacks.
local settings = G.Tabs.settings
local normal = upvalue(settings.ShowOverview, "overview")
settings.workshopButton.scripts.OnClick(settings.workshopButton)
local page = upvalue(settings.ShowOverview, "workshop")
local rows = upvalue(W.RefreshConfigUI, "controls")
assert(page:IsShown() and not normal:IsShown() and not AllSetWorkshopConfigFrame)
local rowCount = 0
for key in pairs(W.DEFAULTS) do
    assert(rows[key], "unreachable option " .. key)
    rowCount = rowCount + 1
end
assert(rowCount == 13)
local function clickSwitch(key)
    local sw = upvalue(rows[key].update, "sw")
    sw.scripts.OnClick(sw)
end
clickSwitch("tradeEnabled")
assert(not W.db.tradeEnabled and not rows.tradeHotkey.binding:IsEnabled())
assert(rows.tradeEnchant:IsEnabled() and rows.customerHelper:IsEnabled())
assert(W.db.tradeHotkey == "F")
clickSwitch("tradeEnabled")
clickSwitch("bagEnabled")
assert(not rows.bagModifier:IsEnabled() and not rows.bagDisenchant:IsEnabled())
clickSwitch("bagEnabled")
local mods = upvalue(rows.bagModifier.update, "buttons")
mods.CTRL.scripts.OnClick()
assert(W.db.bagModifier == "CTRL" and mods.CTRL._kind == "primary")
assert(rows.bagModifier.note:GetText():find("Ctrl", 1, true))
for _, skin in ipairs({"blizz_modern", "blizz_classic", "glass"}) do
    G.UI.SetTheme(skin)
    assert(page:IsShown() and not normal:IsShown() and mods.CTRL._kind == "primary")
end
local key = rows.poisonHotkey.binding
IsAltKeyDown, IsControlKeyDown = function() return false end, function() return true end
W:RecordPoisonKey()
assert(W:IsRecordingHotkey() and key.label:GetText() == W.L.CFG_HOTKEY_WAIT)
key.scripts.OnKeyDown(key, "ESCAPE")
assert(not W:IsRecordingHotkey() and W.db.poisonHotkey == "CTRL-J")
W:RecordPoisonKey()
key.scripts.OnKeyDown(key, "K")
assert(W.db.poisonHotkey == "CTRL-K" and not W:IsRecordingHotkey())
key.scripts.OnClick(key, "RightButton")
assert(W.db.poisonHotkey == "NONE")
local reset = upvalue(page.updateHeader, "reset")
local cancel = upvalue(page.updateHeader, "cancel")
reset.scripts.OnClick()
assert(cancel:IsShown() and W.db.bagModifier == "CTRL")
cancel.scripts.OnClick()
assert(not cancel:IsShown() and W.db.bagModifier == "CTRL")
reset.scripts.OnClick()
reset.scripts.OnClick()
assert(W.db.bagModifier == "ALT" and AllSetDB.workshopBook == book and AllSetDB.cart == cart)
SlashCmdList.ALLSET("settings")
assert(not page:IsShown() and normal:IsShown())
SlashCmdList.ALLSET("workshop")
assert(page:IsShown() and not normal:IsShown())
W:RecordPoisonKey()
page.scripts.OnHide(page)
assert(not W:IsRecordingHotkey())
settings.ShowOverview()
assert(normal:IsShown() and not page:IsShown())
print("PASS: Workshop settings, item matching, per-character persistence and no standalone commands")

-- Drive the real row's mouse and secure-action hooks in their normal order.
local make = CreateFrame
CreateFrame = function(kind, name, parent, template)
    local f = make(kind, name, parent, template)
    f.template, f.attrs = template, {}
    function f:SetAttribute(k, v) self.attrs[k] = v end
    function f:GetAttribute(k) return self.attrs[k] end
    return f
end
GameTooltip.IsOwned = function() return false end
local messages = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) messages[#messages + 1] = text end }
TradeFrame, TradeRecipientItem7ItemButton = CreateFrame("Frame"), CreateFrame("Button")
local panel = CreateFrame("Frame")
local cloak, changed, enchant = "item:12967:0", "item:12967:1", nil
local link = cloak
GetTradeTargetItemInfo = function(i)
    assert(i == 7)
    if link then return "黑爵士的斗篷", nil, 1, 3, true, enchant, 12967 end
end
GetTradeTargetItemLink = function(i) assert(i == 7) return link end
GetProfessions = function() return 1 end
GetProfessionInfo = function() return nil, nil, nil, nil, nil, nil, 333 end
C_Item.GetItemInfoInstant = function() return 12967, nil, nil, "INVTYPE_CLOAK", nil, 4, 1 end
local spell = 1219587
book.learned[spell] = { name = "附魔披风 - 敏捷" }
inventory = { [16207] = 1, [7078] = 1, [16203] = 3, [16204] = 9 }
local ts, casts, clicks, opens = C_TradeSkillUI, 0, 0, 0
local owned, delayed, learned, busy, fail, combat = false, false, true, false, false, false
ts.GetBaseProfessionInfo = function() if owned then return {professionID = 333} end end
ts.GetRecipeInfo = function(id)
    if owned and id == spell then return {name = "附魔披风 - 敏捷", learned = learned} end
end
ts.OpenTradeSkill = function(id) assert(id == 333) opens = opens + 1 owned = not delayed end
ts.CraftRecipe = function(id, count)
    assert(owned and id == spell and count == 1 and not busy and not combat)
    if fail then return false end
    casts, busy = casts + 1, true
end
SpellIsTargeting = function() return busy end
InCombatLockdown = function() return combat end
W.RefreshTradeUI = function() W:LayoutTradeEnchant(panel, W:InspectTradeTargetSlot(7), 0) end
W:RefreshTradeUI()
local first = upvalue(W.LayoutTradeEnchant, "box").buttons[1]
assert(first.template == "SecureActionButtonTemplate" and first:GetAttribute("useOnKeyDown") == false)
assert(first.row.id == spell and first.castBg:IsShown() and first.action:GetText():find("附魔"))
local function press(change)
    local s = first.scripts
    s.OnMouseDown(first, "LeftButton")
    s.PreClick(first, "LeftButton", true)
    assert(not first:GetAttribute("type"))
    s.PostClick(first, "LeftButton", true)
    if change then change() end
    s.PreClick(first, "LeftButton", false)
    if first:GetAttribute("type") then
        assert(busy and first:GetAttribute("type") == "click")
        assert(first:GetAttribute("clickbutton") == TradeRecipientItem7ItemButton)
        clicks, busy = clicks + 1, false
    end
    s.PostClick(first, "LeftButton", false)
    assert(not first:GetAttribute("type") and not first:GetAttribute("clickbutton"))
end
press()
assert(casts == 1 and clicks == 1 and opens == 1)
busy = true; press(); busy = false
combat = true; press(); combat = false
enchant = "敏捷"; press(); enchant = nil
fail = true; press(); fail = false
press(function() link = changed end)
link = cloak; W:RefreshTradeUI()
press(function() link = nil end)
link = cloak; W:RefreshTradeUI()
owned, delayed = false, true
press()
assert(opens == 2 and casts == 1 and clicks == 1)
owned, delayed, learned = true, false, false
press()
learned = true; W:RefreshTradeUI()
press(function() inventory[16207] = 0 end)
assert(first.row.tool and not first.castBg:IsShown())
press()
inventory[16207] = 1; W:RefreshTradeUI()
press(function() inventory[7078] = 0 end)
assert(first.row.buyable == 1 and not first.castBg:IsShown())
local cartKey = "Workshop:enchant:" .. spell .. ":7078"
assert(not cart[cartKey])
G.RefreshUI = function() end
press()
assert(cart[cartKey] and cart[cartKey].qty == 1 and casts == 1 and clicks == 1)
press(function() inventory[7078] = 1 end)
assert(first.row.ready and casts == 1 and clicks == 1)
press()
assert(casts == 2 and clicks == 2 and opens == 2)
print("PASS: slot 7 enchant, stale trade, materials, native action isolation and shopping list")

-- Use the real bag tooltip hook and overlay attributes for a mage and a rogue.
do
    local player, alt, spell, level = "MAGE", false, 1296017, 175
    local scroll, locked = 281018, false
    local red = {r=1, g=0.1, b=0.1}
    local lines = {{leftText="职业：法师", leftColor=red}, {leftText="需要理解 (175)"}}
    UnitClass = function() return player, player end
    IsAltKeyDown = function() return alt end
    IsControlKeyDown = function() return false end
    C_SpellBook = {
        IsSpellKnown = function(id) return id == 1804 and player == "ROGUE" end,
        IsSpellKnownOrInSpellBook = function(id) return id == spell end,
    }
    C_TradeSkillUI.GetProfessionInfoBySkillLineID = function(id)
        assert(id == 3012)
        if level then return { skillLevel=level } end
    end
    C_Container = {
        GetContainerItemInfo = function(b, s)
            assert(b == 0 and s == 1)
            return {itemID=scroll, isLocked=locked}
        end,
        GetContainerNumSlots = function(b) return b == 0 and 1 or 0 end,
    }
    C_TooltipInfo = {GetBagItem=function() return {lines=lines} end}
    C_TooltipInfo.GetTradeTargetItem = C_TooltipInfo.GetBagItem
    local owner = CreateFrame("Button")
    owner.IsMouseOver = function() return true end
    owner.GetBagID = function() return 0 end
    owner.GetID = function() return 1 end
    GameTooltip.GetOwner = function() return owner end
    local lastHint, tipHook, events, overlay
    GameTooltip.AddLine = function(_, text) lastHint = text end
    Enum = {TooltipDataType = {Item=1}}
    TooltipDataProcessor = { AddTooltipPostCall=function(_, fn) tipHook=fn end }
    RegisterStateDriver = function() end
    local create = CreateFrame
    CreateFrame = function(kind, name, ...)
        local obj = create(kind, name, ...)
        if kind == "Frame" then events = obj end
        if name == "AllSetWorkshopBagOverlayBtn" then overlay = obj end
        return obj
    end
    local mage = {VERSION=G.VERSION}
    AllSetDB = {}
    assert(loadfile("Modules/Workshop/Core.lua"))("AllSet", mage)
    assert(loadfile("Modules/Workshop/BagUnlock.lua"))("AllSet", mage)
    local bag = mage.Workshop
    bag:InitDB()
    assert(bag.db.bagComprehend and bag.db.bagModifier == "ALT")
    bag.active=true
    bag:InitBagUnlock()
    local function hover() tipHook(GameTooltip, {id=scroll}) end
    hover()
    assert(not overlay)
    alt = true
    events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
    assert(overlay:IsShown() and overlay.scrollLabel:IsShown() and not overlay.badge:IsShown())
    assert(overlay:GetAttribute("useOnKeyDown") == false)
    overlay.scripts.PreClick(overlay,"LeftButton",false)
    assert(overlay:GetAttribute("type") == "spell" and overlay:GetAttribute("spell") == 1296017)
    assert(overlay:GetAttribute("target-bag") == 0 and overlay:GetAttribute("target-slot") == 1)
    scroll = 281017
    overlay.scripts.PreClick(overlay,"LeftButton",false)
    assert(not overlay:IsShown() and not overlay:GetAttribute("type") and not overlay:GetAttribute("target-slot"))
    scroll, level = 281018, 174
    hover()
    assert(not overlay:IsShown() and lastHint:find("174") and lastHint:find("175"))
    level = nil
    lines[2].leftColor = red
    hover()
    assert(not overlay:IsShown() and lastHint:find("175"))
    lines[2].leftColor = nil
    hover()
    assert(overlay:IsShown(), "red class line alone must not block a mage")
    locked = true
    overlay.scripts.PreClick(overlay,"LeftButton",false)
    assert(not overlay:IsShown())
    locked, spell = false, nil
    hover()
    assert(lastHint == bag.L.SCROLL_UNLEARNED)
    spell = 1310030
    hover()
    assert(overlay:IsShown() and overlay:GetAttribute("spell")==spell)
    bag.db.bagComprehend = false
    bag:InitDB()
    hover()
    assert(not overlay:IsShown() and lastHint == bag.L.SCROLL_DISABLED)
    bag.db.bagComprehend = true
    local count = 0
    for id, requirement in pairs(bag.COMPREHEND_SCROLLS) do
        scroll, level = id, requirement
        assert(bag:InspectBagItem(0,1,true) == spell)
        count = count + 1
    end
    assert(count == 17)
    player, scroll = "ROGUE", 281018
    lines = {{leftText="已锁定"}, {leftText="需要理解 (175)",leftColor=red}}
    hover()
    assert(not overlay:IsShown() and #bag:GetLockedBagItems() == 0)
    GetTradeTargetItemInfo = function() return "卷轴",nil,1,1,true,nil,scroll end
    assert(not bag:InspectTradeTargetSlot(7).isLocked)
    scroll, lines = 16885, {{leftText="已锁定"}}
    hover()
    assert(overlay:IsShown() and overlay.badge:IsShown() and not overlay.scrollLabel:IsShown())
    assert(overlay:GetAttribute("spell") == 1804 and #bag:GetLockedBagItems() == 1)
    assert(bag:InspectTradeTargetSlot(7).isLocked)
    assert(G.VERSION == W.VERSION and G.VERSION == bag.VERSION)
    for _, toc in ipairs({"AllSet.toc","AllSet_Wardrobe/AllSet_Wardrobe.toc"}) do
        local file = assert(io.open(toc))
        local version = file:read("*a"):match("## Version: (%S+)")
        file:close()
        assert(version == G.VERSION and version:match("^%d+%.%d+%.%d+$"))
    end
end
print("PASS: mage scrolls, class and skill gates, bag targets, rogue lockboxes and release labels")
