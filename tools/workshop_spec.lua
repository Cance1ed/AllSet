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
-- The light widget mock only toggles a boolean. Simulate visibility hooks
-- for the two action bars which subscribe to events while shown.
local function trackVisibility(frame)
    function frame:Show()
        if self.shown then return end
        self.shown = true
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function frame:Hide()
        if not self.shown then return end
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
end
CreateFrame = function(...)
    local frame = newFrame(...)
    frame.watched = {}
    frame.RegisterEvent = function(self, event) self.watched[event] = true end
    frame.RegisterUnitEvent = function(self, event, unit) self.watched[event] = unit end
    frame.UnregisterEvent = function(self, event) self.watched[event] = nil end
    frame.UnregisterAllEvents = function(self) self.watched = {} end
    return frame
end
C_AddOns = { IsAddOnLoaded = function() return false end }
function C_AddOns.LoadAddOn(name)
    assert(name == "AllSet_Classes" or name == "AllSet_Professions")
    local private = {}
    for line in io.lines(name .. "/" .. name .. ".toc") do
        if line:match("%.lua$") then assert(loadfile(name .. "/" .. line))(name, private) end
    end
    return true
end
C_TradeSkillUI = {}
for line in io.lines("AllSet.toc") do
    if line:match("^Modules\\") and line:match("%.lua$") then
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
local switch = upvalue(G.Tabs.settings.Refresh, "switches")
local function toggle()
    switch.classesEnabled.scripts.OnClick(switch.classesEnabled)
    switch.professionsEnabled.scripts.OnClick(switch.professionsEnabled)
end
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
assert(rowCount == 14 and not rows.bagComprehend and W.conflictButton:IsShown())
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
assert(not rows.disenchantModifier:IsEnabled() and W.db.disenchantModifier == "FOLLOW")
clickSwitch("bagDisenchant")
assert(rows.disenchantModifier:IsEnabled() and rows.disenchantModifier.note:GetText():find("Alt", 1, true))
local deKeys = upvalue(rows.disenchantModifier.update, "buttons")
deKeys.SHIFT.scripts.OnClick()
assert(W.db.disenchantModifier == "SHIFT" and W.db.bagModifier == "ALT")
clickSwitch("bagEnabled")
assert(not rows.disenchantModifier:IsEnabled())
clickSwitch("bagEnabled")
clickSwitch("bagDisenchant")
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
assert(cancel:IsShown() and W.db.bagModifier == "CTRL" and not W.conflictButton:IsShown())
cancel.scripts.OnClick()
assert(not cancel:IsShown() and W.db.bagModifier == "CTRL" and W.conflictButton:IsShown())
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
    function f:EnableMouse(enabled) self.mouse = enabled end
    if name then function f:GetName() return name end end
    function f:SetAttribute(k, v) self.attrs[k] = v end
    function f:GetAttribute(k) return self.attrs[k] end
    return f
end
GameTooltip.IsOwned = function() return false end
local messages = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) messages[#messages + 1] = text end }
TradeFrame, TradeRecipientItem7ItemButton = CreateFrame("Frame"), CreateFrame("Button")
local binding
RegisterStateDriver = function() end
ClearOverrideBindings = function() binding = nil end
SetOverrideBindingClick = function(_, _, key, name) binding = key .. ":" .. name end
UnitExists = function() return false end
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
W:RefreshTradeUI()
local panel = upvalue(W.RefreshTradeUI, "panel")
local enchants = upvalue(W.LayoutTradeEnchant, "box")
local first = enchants.buttons[1]
assert(first.template == "SecureActionButtonTemplate" and first:GetAttribute("useOnKeyDown") == false)
assert(first.row.id == spell and first.action:IsShown() and first.action.label:GetText() == "附魔")
assert(first.action.mouse == false and first.action._kind == "primary")
-- Both anonymous TradeFrame children and separately parented popups can occupy the same edge.
do
    local root, mouse = UIParent, IsMouseButtonDown
    local held, moves, left, top, height = false, 0, nil, nil, 240
    IsMouseButtonDown = function() return held end
    local function window(x, y, w, h, scale)
        local f = CreateFrame("Frame")
        f.x = x
        function f:GetRect() return self.x, y, w, h end
        function f:GetEffectiveScale() return scale or 1 end
        function f:GetNumPoints() return 1 end
        function f:GetPoint() return "TOPLEFT", TradeFrame, "TOPRIGHT" end
        return f
    end
    UIParent = window(0, 0, 1600, 900)
    local tradeX, screenWidth, offset = 500, 1600
    function UIParent:GetRect() return 0, 0, screenWidth, 900 end
    function TradeFrame:GetRect() return tradeX, 250, 340, 500 end
    local addon = window(841, 250, 290, 500)
    local popup = window(1682, 1200, 500, 300, 0.5)
    local unsafe = window(0, 0, 900, 900)
    function unsafe:IsForbidden() return true end
    function unsafe:GetRect() error("forbidden geometry") end
    local tooltip = window(841, 250, 420, 500)
    function tooltip:GetFrameStrata() return "TOOLTIP" end
    function TradeFrame:GetChildren() return panel, addon end
    local scans, extra = 0, nil
    function UIParent:GetNumChildren() return extra and 5 or 4 end
    function UIParent:GetChildren()
        scans = scans + 1
        -- The outermost window may have been created before the one beside TradeFrame.
        if extra then return TradeFrame, unsafe, tooltip, extra, popup end
        return TradeFrame, unsafe, tooltip, popup
    end
    function panel:GetHeight() return height end
    function panel:SetPoint(point, relative, anchor, x, y)
        assert(point == "TOPLEFT" and relative == TradeFrame and anchor == "TOPRIGHT")
        offset, left, top, moves = x, tradeX + 340 + x, 750 + y, moves + 1
    end
    local function tick()
        panel.scripts.OnUpdate(panel, 0.6)
        left = tradeX + 340 + offset
    end
    popup:Hide()
    panel:Hide()
    W:RefreshTradeUI()
    assert(left == 1139 and top == 732, "prefer the neighbour's right edge over a free left side")
    local stable = moves
    tick()
    assert(moves == stable, "a stationary panel must not be reanchored")
    assert(scans == 1, "reuse the top-level list while its membership is stable")
    addon:Hide()
    held = true
    tick()
    held, combat = false, true
    tick()
    assert(moves == stable, "do not move a secure button during a click or combat")
    combat = false
    tick()
    assert(left == 848 and top == 732, "return to the original dock when clear")
    tradeX = 30
    popup.x = 742
    popup:Show()
    tick()
    assert(left == 629 and top == 732, "dock right of the late scaled popup before trying below")
    extra = window(630, 250, 210, 500)
    function extra:GetPoint() return "TOPLEFT", popup, "TOPRIGHT" end
    addon:Show()
    tick()
    assert(left == 1139 and top == 732, "walk all three adjacent windows regardless of creation order")
    extra:Hide()
    addon:Hide()
    tick()
    assert(left == 629, "close the gap when outer windows hide")
    extra:Show()
    function extra:GetPoint() return "TOPLEFT", UIParent, "BOTTOMLEFT" end
    tick()
    assert(left == 848, "detect a fixed anonymous window beside another popup by its position")
    extra.x = 550
    tick()
    assert(left == 768, "partially overlapping panels must use the farthest occupied edge")
    extra.x = 1100
    tick()
    assert(left == 629, "stop at the first free space, ignoring distant windows")
    extra:Hide()
    screenWidth = 900
    tick()
    assert(left == 378 and top <= 600 and top >= height, "stack below when neither side has room")
    screenWidth = 1600
    height = 680
    tick()
    assert(left == 629 and top >= height and top <= 900, "tall panel stays in the next column")
    extra.x = 630
    extra:Show()
    addon:Show()
    tradeX = 500
    popup.x = 2264
    tick()
    assert(left + panel:GetWidth() <= tradeX, "use the free left side when the right column cannot fit")
    addon:Hide()
    popup:Hide()
    tradeX = 1200
    tick()
    assert(left >= 0 and left + panel:GetWidth() <= tradeX, "avoid clamping over trade near screen edge")
    tradeX, height = 30, 240
    extra.x = 371
    tick()
    assert(scans == 2 and left == 589, "a moved popup needs a new column")
    extra = window(371, 0, 1229, 900)
    panel:Hide()
    W:RefreshTradeUI()
    assert(scans == 3 and left >= 370, "even a crowded screen must keep trade slots accessible")

    -- Compact lockbox card at the left edge on a wide screen. A visible
    -- frame can be a layout container with no painted content of its own.
    tradeX, screenWidth, height = 0, 2229, 154
    panel:SetWidth(292)
    local function floating(x, y, w, h)
        local f = window(x, y, w, h)
        function f:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT" end
        function f:IsMouseEnabled() return true end
        function f:IsMovable() return true end
        return f
    end
    local container = window(344, 380, 1415, 380)
    function container:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT" end
    local bar = floating(624, 710, 462, 84)
    local middle, outer = floating(1150, 410, 300, 390), floating(1450, 410, 309, 390)
    local neighbour = floating(348, 300, 220, 450)
    function UIParent:GetNumChildren() return 6 end
    function UIParent:GetChildren() return TradeFrame, container, outer, middle, bar, neighbour end
    bar:Hide()
    neighbour:Hide()
    tick()
    assert(left == 348 and top == 732, "a wide layout layer must not push the card across the screen: " .. left)
    container:Hide()
    bar:Show()
    tick()
    assert(left == 348 and top == 702, "clear a detached HUD strip vertically without following it across the screen")
    neighbour:Show()
    tick()
    assert(left == 576 and top == 702, "stay beside a real trade neighbour even with an unrelated strip above")
    bar:Hide()
    tick()
    assert(left == 576 and top == 732, "return to the usual height when the strip disappears")
    neighbour:Hide()
    tick()
    assert(left == 348 and top == 732, "restore the eight-unit gap after the neighbour closes")

    local a, b = window(344, 380, 360, 380), window(712, 380, 360, 380)
    local c, d = window(1080, 380, 360, 380), window(1448, 380, 310, 380)
    function UIParent:GetNumChildren() return 5 end
    function UIParent:GetChildren() return TradeFrame, d, c, b, a end
    tick()
    assert(left == 348 and top == 372, "use nearby space below a long row instead of crossing the screen")
    UIParent, IsMouseButtonDown = root, mouse
    TradeFrame.GetRect, TradeFrame.GetChildren = nil, nil
    panel.GetHeight, panel.SetPoint = nil, nil
    panel:Hide()
    W:RefreshTradeUI()
end
local surfaces = upvalue(G.UI.RefreshTheme, "themedSurfaces")
local buttons = upvalue(G.UI.RefreshTheme, "themedButtons")
assert(surfaces[panel].role == "compact" and surfaces[enchants].role == "card")
assert(buttons[first.action] and buttons[enchants.cart] and buttons[enchants.sync] and buttons[enchants.prev])
local colors = surfaces[first]
assert(colors.role == "listRow")
local function rememberColor(tex, ...) tex.paint = {...} end
colors.bgTex.SetColorTexture = rememberColor
colors.hoverTex.SetColorTexture = rememberColor
for _, skin in ipairs({"blizz_modern", "blizz_classic", "glass"}) do
    G.UI.SetTheme(skin)
    assert(colors.bgTex.paint[1] == G.UI.P.zebra[1] and colors.hoverTex.paint[2] == G.UI.P.rowHover[2])
    assert(panel:IsShown() and enchants:IsShown() and first.row.id == spell)
    assert(panel._blizzChrome.tile:IsShown() == (skin ~= "glass"))
end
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
assert(first.row.tool and not first.action:IsShown())
press()
inventory[16207] = 1; W:RefreshTradeUI()
press(function() inventory[7078] = 0 end)
assert(first.row.buyable == 1 and first.action:IsShown() and first.action.label:GetText() == "+ 清单")
local cartKey = "Workshop:enchant:" .. spell .. ":7078"
assert(not cart[cartKey])
G.RefreshUI = function() end
press()
assert(cart[cartKey] and cart[cartKey].qty == 1 and casts == 1 and clicks == 1)
press(function() inventory[7078] = 1 end)
assert(first.row.ready and casts == 1 and clicks == 1)
press()
assert(casts == 2 and clicks == 2 and opens == 2)
-- A live theme switch must not rebuild the page or replace its current target.
local extra = {25081, 25082, 25083, 25084, 25086, 20015}
for _, id in ipairs(extra) do book.learned[id] = {name = "附魔披风 - " .. id} end
W:RefreshTradeUI()
assert(enchants.next:IsShown() and enchants.index:GetText() == "1 / 2")
enchants.next.scripts.OnClick()
local selected = first.row.id
G.UI.SetTheme("blizz_classic")
assert(first.row.id == selected and enchants.index:GetText() == "2 / 2")
enchants.scripts.OnMouseWheel(enchants, 1)
assert(first.row.id == spell and enchants.index:GetText() == "1 / 2")
for _, id in ipairs(extra) do book.learned[id] = nil end
W:RefreshTradeUI()
assert(not enchants.next:IsShown() and casts == 2 and clicks == 2)
print("PASS: slot 7 enchant, stale trade, materials, native action isolation and shopping list")

-- Reproduce a cached necklace recipe before opening Enchanting. Recheck
-- against a live, personal book and the actual slot-7 click handlers.
do
    local restoreSpell, restoreBag, restoreInfo, restoreLink = spell, inventory, C_Item.GetItemInfoInstant, link
    local restoreReq, restoreSchema, restoreTrade = ts.GetRecipeRequirements, ts.GetRecipeSchematic, GetTradeTargetItemInfo
    local previous, previousClicks = casts, clicks
    spell, link, owned = 1249057, "item:13091:0", false
    book.learned[spell] = {name="附魔项链 - 法术强度"}
    local rule = W.EnchantRecipes[spell]
    assert(rule[4] == 11145)
    inventory = {[16207]=1}
    for id,qty in pairs(rule[5]) do inventory[id]=qty end
    C_Item.GetItemInfoInstant = function() return 13091,nil,nil,"INVTYPE_NECK",nil,4,0 end
    GetTradeTargetItemInfo = function(i) assert(i==7); return "项链",nil,1,3,true,nil,13091 end
    W:RefreshTradeUI()
    assert(first.row.id==spell and first.row.ready and not first.row.tool,
        "Runed Arcanite Rod must cover Runed Truesilver Rod in a cached recipe")
    local req = {{name="符文真银棒", type=1, met=false}}
    ts.GetRecipeRequirements = function() return req end
    press()
    assert(casts==previous+1 and clicks==previousClicks+1, "live rod check blocked the slot-7 click")
    local function row()
        return W:EnchantOptions({loc="NECK",class=4,sub=0},spell)[1]
    end
    req[1].name="Runed Truesilver Rod"
    assert(row().ready)
    req[2]={name="附魔台",type=0,met=false}
    assert(row().tool=="附魔台" and not row().ready)
    req[2]={name="其他工具",type=1,met=false}
    assert(row().tool=="其他工具" and not row().ready)
    req[2]={name="指定区域",type=2,met=false}
    assert(row().tool=="指定区域" and not row().ready)
    req[2]=nil
    -- A reusable tool belonging to the recipe never becomes a shopping-list reagent.
    ts.GetRecipeSchematic=function()
        local slots={{reagents={{itemID=11145}},quantityRequired=1}}
        for mat,n in pairs(rule[5]) do slots[#slots+1]={reagents={{itemID=mat}},quantityRequired=n} end
        return {reagentSlotSchematics=slots}
    end
    assert(row().ready and #row().materials==5)
    inventory[11175]=4
    assert(row().missing==1 and row().buyable==1 and not row().ready)
    inventory[11175]=5
    W:RefreshTradeUI()
    press(function() inventory[16207]=nil end)
    assert(casts==previous+1 and clicks==previousClicks+1 and first.row.tool)
    req={}
    ts.GetRecipeSchematic=restoreSchema
    owned=false
    book.learned[spell].items={[11145]=1,[11175]=5}
    inventory[16207]=1
    assert(row().ready and #row().materials==1)
    inventory[16207]=nil
    book.learned[spell].items=nil
    inventory[16206]=1 -- a plain Arcanite Rod is not a runed tool
    assert(not row().ready)
    local rods={6218,6339,11130,11145,16207}
    for required,id in ipairs({1248459,13622,1248497,20011,23802}) do
        local entry = W.EnchantRecipes[id]
        assert(entry[4]==rods[required] and entry[1]=="WRIST")
        local before=book.learned[id]
        book.learned[id]={name="腕部附魔"}
        for held,tool in ipairs(rods) do
            inventory={[tool]=1}
            for mat,n in pairs(entry[5]) do inventory[mat]=n end
            local option=W:EnchantOptions({loc="WRIST",class=4,sub=1},id)[1]
            assert(option.ready==(held>=required) and option.missing==0, required.."/"..held)
        end
        book.learned[id]=before
    end
    book.learned[spell]=nil
    ts.GetRecipeRequirements, ts.GetRecipeSchematic, GetTradeTargetItemInfo=restoreReq,restoreSchema,restoreTrade
    spell, inventory, C_Item.GetItemInfoInstant, link=restoreSpell,restoreBag,restoreInfo,restoreLink
    owned=true
    W:RefreshTradeUI()
end
print("PASS: Forever rod tiers, cached and live necklace enchant, other requirements and click recheck")

-- Switch between trading roles and skins without recreating secure controls.
do
    local rogue = upvalue(W.RefreshTradeUI, "rogueBox")
    local customer = upvalue(W.RefreshTradeUI, "customerBox")
    local unlock = upvalue(W.RefreshTradeUI, "unlockBtn")
    local place = upvalue(W.RefreshTradeUI, "placeBtn")
    local whisper = upvalue(W.RefreshTradeUI, "whisperBtn")
    assert(buttons[unlock] and buttons[place] and buttons[whisper])
    assert(surfaces[rogue].role == "card" and surfaces[customer].role == "card")
    assert(unlock.template == "SecureActionButtonTemplate" and not unlock.scripts.OnClick)
    local pick = W.CanPickLock
    W.CanPickLock = function() return true end
    GetTradeTargetItemInfo = function(i) if i == 7 then return "锁箱",1,1,1,true,nil,16885 end end
    GetTradeTargetItemLink = function() return "item:16885" end
    C_TooltipInfo = {GetTradeTargetItem=function() return {lines={{leftText="已锁定"}}} end}
    W:RefreshTradeUI()
    assert(rogue:IsShown() and not enchants:IsShown() and unlock:IsShown() and not whisper:IsShown())
    for _, skin in ipairs({"blizz_modern", "blizz_classic", "glass"}) do
        G.UI.SetTheme(skin)
        assert(unlock:GetAttribute("macrotext") == W:BuildTradeUnlockMacro())
        assert(binding == "F:AllSetWorkshopTradeUnlockBtn" and panel:IsShown() and unlock:IsShown())
    end
    W.CanPickLock = pick
    UnitExists = function() return true end
    GetTradeTargetItemInfo = function() end
    GetTradePlayerItemInfo = function() end
    local boxes = W.GetLockedBagItems
    W.GetLockedBagItems = function() return {{bag=0,slot=1}} end
    W:RefreshTradeUI()
    assert(customer:IsShown() and place:IsShown() and not unlock:IsShown() and enchants:IsShown())
    assert(not binding and panel:GetWidth() == W.TRADE_ENCHANT_WIDTH)
    G.UI.SetTheme("blizz_modern")
    assert(place:IsShown() and customer._blizzChrome.tile:IsShown())
    G.UI.SetTheme("glass")
    assert(not customer._blizzChrome.tile:IsShown() and place._kind == "primary")
    W.GetLockedBagItems = boxes
    local tradeEvents = upvalue(W.RefreshTradeUI, "eventFrame")
    assert(tradeEvents.watched.UNIT_SPELLCAST_START=="player" and tradeEvents.watched.BAG_UPDATE_DELAYED)
    W:CleanupTradeSession()
    assert(not tradeEvents.watched.UNIT_SPELLCAST_START and not tradeEvents.watched.BAG_UPDATE_DELAYED)
    assert(not panel:IsShown() and not binding)
end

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
        if name == "AllSetWorkshopBagOverlayBtn" then overlay = obj; trackVisibility(obj) end
        return obj
    end
    local mage = {VERSION=G.VERSION}
    AllSetDB = {}
    assert(loadfile("Modules/Workshop/Core.lua"))("AllSet", mage)
    assert(loadfile("Modules/Workshop/BagUnlock.lua"))("AllSet", mage)
    assert(loadfile("Modules/Workshop/Conflicts.lua"))("AllSet", mage)
    local bag = mage.Workshop
    bag:InitDB()
    assert(bag.db.bagComprehend == nil and bag.db.bagModifier == "ALT")
    AllSetCore = mage
    assert(loadfile("AllSet_Classes/ClassActions.lua"))("AllSet_Classes", {})
    assert(loadfile("AllSet_Professions/Disenchant.lua"))("AllSet_Professions", {})
    AllSetCore = G
    bag.active, bag.classesActive, bag.professionsActive = true, true, true
    bag:InitBagUnlock()
    local function hover() tipHook(GameTooltip, {id=scroll}) end
    hover()
    assert(not overlay)
    assert(not events.watched.UNIT_SPELLCAST_SUCCEEDED)
    alt = true
    events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
    assert(events.watched.UNIT_SPELLCAST_SUCCEEDED=="player" and events.watched.BAG_UPDATE_DELAYED)
    assert(overlay:IsShown() and overlay.scrollLabel:IsShown() and not overlay.badge:IsShown())
    assert(overlay:GetAttribute("useOnKeyDown") == false)
    overlay.scripts.PreClick(overlay,"LeftButton",false)
    assert(overlay:GetAttribute("type") == "spell" and overlay:GetAttribute("spell") == 1296017)
    assert(overlay:GetAttribute("target-bag") == 0 and overlay:GetAttribute("target-slot") == 1)
    scroll = 281017
    overlay.scripts.PreClick(overlay,"LeftButton",false)
    assert(not overlay:IsShown() and not overlay:GetAttribute("type") and not overlay:GetAttribute("target-slot"))
    assert(not events.watched.UNIT_SPELLCAST_SUCCEEDED and not events.watched.BAG_UPDATE_DELAYED)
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
    bag.db.bagModifier = "CTRL"
    bag.db.bagDisenchant = true
    bag:InitDB()
    assert(bag.db.bagModifier == "CTRL" and bag.db.bagDisenchant)
    bag.db.bagModifier, bag.db.bagDisenchant = "ALT", false
    hover()
    assert(overlay:IsShown() and overlay:GetAttribute("spell") == spell and bag.db.bagComprehend == nil)
    bag.db.bagEnabled = false
    events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
    hover()
    assert(not overlay:IsShown())
    bag.db.bagEnabled = true
    local count = 0
    for id, requirement in pairs(bag.COMPREHEND_SCROLLS) do
        scroll, level = id, requirement
        assert(bag:InspectBagItem(0,1,true) == spell)
        count = count + 1
    end
    assert(count == 17)
    do
        -- A mage with enchanting can share a modifier, or move just disenchant.
        local getItem, getTip = C_Container.GetContainerItemInfo, C_TooltipInfo.GetBagItem
        local known, loaded = C_SpellBook.IsSpellKnown, C_AddOns.IsAddOnLoaded
        local ctrl, canDE, guid = false, true, "Item-A"
        local providers = { Baganator=true }
        local bindings = { ["ALT-BUTTON1"]="CAMERAORSELECTORMOVE", F="ASSISTTARGET" }
        GetBindingAction = function(key) return bindings[key] or "" end
        C_AddOns.IsAddOnLoaded = function(name) return providers[name] end
        IsControlKeyDown = function() return ctrl end
        C_SpellBook.IsSpellKnown = function(id) return (id == 13262 and canDE) or known(id) end
        bag.HasEnchanting = function() return canDE end
        bag.conflictButton = W.conflictButton
        Enum.ItemClass, Enum.ItemArmorSubclass = {Armor=4, Weapon=2}, {Cosmetic=5}
        C_Container.GetContainerItemInfo = function(b, s)
            local info = getItem(b, s)
            info.quality, info.hyperlink = 3, "item:" .. scroll
            return info
        end
        C_TooltipInfo.GetBagItem = function() return {lines=lines, guid=guid} end
        scroll, level, spell, lines = 281018, 175, 1296017, {}
        bag.db.bagDisenchant = true
        assert(bag.db.disenchantModifier == "FOLLOW" and bag:InspectBagItem(0,1,true) == spell)
        spell = nil
        assert(not bag:InspectBagItem(0,1,true), "never disenchant an unreadable scroll")
        spell = 1296017
        hover()
        assert(overlay:GetAttribute("spell") == spell)
        overlay.scripts.OnMouseDown(overlay, "LeftButton")
        scroll = 12967
        hover()
        overlay.scripts.PreClick(overlay, "LeftButton", false)
        assert(not overlay:GetAttribute("type"), "never switch actions on mouse-up")
        hover()
        assert(overlay.scrollLabel:GetText() == bag.L.DE_BADGE and overlay:GetAttribute("spell") == 13262)
        overlay.scripts.OnMouseDown(overlay, "LeftButton")
        hover()
        overlay.scripts.PreClick(overlay, "LeftButton", false)
        assert(overlay:GetAttribute("type") == "spell", "tooltip redraw should not cancel a valid click")
        overlay.scripts.OnMouseDown(overlay, "LeftButton")
        guid = "Item-B"
        hover()
        overlay.scripts.PreClick(overlay, "LeftButton", false)
        assert(not overlay:GetAttribute("type"), "same item ID, different instance")
        C_Container.GetContainerItemEquipmentSetInfo = function() return true end
        assert(not bag:InspectBagItem(0,1,true))
        C_Container.GetContainerItemEquipmentSetInfo = nil
        EUI_Bags = {IsItemProtected=function(id) return id == 12967 end}
        assert(not bag:InspectBagItem(0,1,true))
        EUI_Bags = nil
        lines = {{leftText="已锁定"}}
        assert(not bag:InspectBagItem(0,1,true), "do not fall through to disenchant")
        lines = {}
        EllesmereUI = {_bagsDB={profile={bagShowQuickIcon=true}}}
        FojjiCoreDB = {qol={quickDE=true}}
        local mark, markKey, trade = false, "alt", false
        NaowhForever = {
            ScrapMarker={On=function() return mark end, Modifier=function() return markKey end},
            Professions={Settings={Get=function(key) return key=="enabled" or (key=="tradeEnchants" and trade) end}},
        }
        assert(#bag:CheckConflicts().lines == 0, "ignore stale saved settings")
        providers.EllesmereUIBags, providers.FojjiCore = true, true
        providers.NaowhForever_QoL, providers.NaowhForever_Professions = true, true
        EllesmereUI._bagsDB.profile.bagShowQuickIcon, FojjiCoreDB.qol.quickDE = false, false
        assert(#bag:CheckConflicts().lines == 0, "ignore disabled options")
        EllesmereUI._bagsDB.profile.bagShowQuickIcon, FojjiCoreDB.qol.quickDE = true, true
        local before = #messages
        local report = bag:CheckConflicts()
        assert(#report.lines == 2 and #report.tips[spell] == 1 and #report.tips[13262] == 2)
        assert(bag.conflictButton.label:GetText() == bag.ConflictText.warning:format(2))
        assert(#messages == before+1 and messages[#messages]:find("FojjiCore"))
        bag:CheckConflicts()
        assert(#messages == before+1, "automatic warning should only print once")
        bag:CheckConflicts(true)
        assert(#messages == before+2)
        local tooltip = {}
        bag:ShowConflictReport({SetText=function(_,v) tooltip[1]=v end,
            AddLine=function(_,v) tooltip[#tooltip+1]=v end})
        assert(tooltip[1] == bag.ConflictText.title and table.concat(tooltip):find("EllesmereUIBags"))
        hover()
        assert(lastHint:find("FojjiCore"))
        bag.db.disenchantModifier = "CTRL"
        report = bag:CheckConflicts()
        assert(#report.lines == 1 and not report.tips[13262] and report.tips[spell])
        hover()
        assert(not overlay:IsShown() and not overlay:GetAttribute("type"))
        ctrl = true
        events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
        assert(not overlay:IsShown(), "Alt+Ctrl is not Ctrl")
        alt = false
        events.scripts.OnEvent(events, "MODIFIER_STATE_CHANGED")
        assert(overlay:GetAttribute("spell") == 13262)
        ctrl, alt, scroll = false, true, 281018
        hover()
        assert(overlay:GetAttribute("spell") == spell and not lastHint:find("FojjiCore"))
        providers.EllesmereUIBags, mark, markKey, trade = false, true, "ctrl", true
        report = bag:CheckConflicts()
        assert(#report.lines == 2 and not report.tips[spell] and report.tips[13262][1] == bag.ConflictText.marker)
        bag.db.tradeEnchant, bag.db.bagDisenchant = false, false
        assert(#bag:CheckConflicts().lines == 0)
        bag.db.bagDisenchant, canDE, bag.db.disenchantModifier = true, false, "FOLLOW"
        assert(#bag:CheckConflicts().lines == 0, "no disenchant skill")
        canDE, providers.FojjiCore = true, false
        bindings["ALT-BUTTON1"] = "CLICK OtherAddOn:LeftButton"
        assert(bag:CheckConflicts().tips[spell][1]:find("OtherAddOn"))
        bindings["ALT-BUTTON1"] = "CLICK AllSetWorkshopBagOverlayBtn:LeftButton"
        assert(#bag:CheckConflicts().lines == 0)
        markKey, bag.db.bagEnabled = "alt", false
        assert(#bag:CheckConflicts().lines == 0)
        player, bag.db.bagEnabled, bag.db.poisonHotkey = "ROGUE", true, "F"
        report = bag:CheckConflicts()
        assert(#report.lines == 2 and report.tips[1804] and not report.tips[spell])
        mark, bag.db.poisonHotkey = false, "NONE"
        assert(#bag:CheckConflicts().lines == 0 and bag.conflictButton.label:GetText() == bag.ConflictText.check)
        local bagEvents, oldTimer = events, C_Timer
        local callbacks = {}
        C_Timer = {After=function(_, fn) callbacks[#callbacks+1]=fn end}
        bag:InitConflictWatch()
        combat, mark = true, true
        events.scripts.OnEvent(events, "ADDON_LOADED")
        assert(#callbacks == 0 and #bag:CheckConflicts().lines == 0)
        combat = false
        events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
        events.scripts.OnEvent(events, "SPELLS_CHANGED")
        assert(#callbacks == 1)
        callbacks[1]()
        assert(#bag.conflicts.lines == 1 and bag.conflicts.tips[1804])
        events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
        assert(#callbacks == 1,"a clean pull should not rescan key bindings")
        events.scripts.OnEvent(events, "UPDATE_BINDINGS")
        combat = true
        callbacks[2]()
        combat = false
        events.scripts.OnEvent(events, "PLAYER_REGEN_ENABLED")
        assert(#callbacks == 3,"a deferred scan interrupted by combat must resume")
        callbacks[3]()
        mark, events, C_Timer = false, bagEvents, oldTimer
        GetBindingAction, EllesmereUI, NaowhForever, FojjiCoreDB = nil, nil, nil, nil
        C_Container.GetContainerItemInfo, C_TooltipInfo.GetBagItem = getItem, getTip
        C_SpellBook.IsSpellKnown, C_AddOns.IsAddOnLoaded = known, loaded
        bag.db.bagDisenchant, bag.db.tradeEnchant = false, true
        assert(#bag:CheckConflicts().lines == 0)
    end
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
        local metadata = file:read("*a")
        local version = metadata:match("## Version: (%S+)")
        assert(metadata:match("## IconTexture: (%S+)") == G.LOGO_ICON)
        file:close()
        assert(version == G.VERSION and version:match("^%d+%.%d+%.%d+$"))
    end
end
print("PASS: mage scrolls, class and skill gates, bag targets, rogue lockboxes and release labels")

do
    local bar, validate
    local create=CreateFrame
    CreateFrame=function(kind,name,...)
        local f=create(kind,name,...)
        if name=="AllSetWorkshopPoisonBatch" then bar=f;trackVisibility(f) end
        return f
    end
    local page=CreateFrame("Frame")
    page.CreateButton, page.CreateAllButton = CreateFrame("Button"), CreateFrame("Button")
    page.ValidateControls=function() end
    page.SchematicForm={
        GetRecipeInfo=function() return {learned=true,recipeID=99} end,
        GetTransaction=function() return {GetRecipeSchematic=function() return {quantityMin=1} end} end
    }
    ProfessionsFrame={CraftingPage=page}
    hooksecurefunc=function(_,_,fn) validate=fn end
    local prof=333
    ts.GetBaseProfessionInfo=function() return {professionID=prof} end
    ts.IsTradeSkillLinked,ts.IsTradeSkillGuild,ts.IsNPCCrafting=function()end,function()end,function()end
    ts.HasNoReagentCost=function() return true end
    ts.GetRemainingRecasts=function() return 0 end
    ts.CraftRecipe=function() error("unexpected craft") end
    W.db.poisonHotkey="NONE"
    W:ApplyPoisonBatch()
    assert(bar and not next(bar.watched),"unrelated recipe must leave cast listeners off")
    for i=1,2 do
        prof=40
        validate()
        assert(bar:IsShown() and bar.watched.UNIT_SPELLCAST_SUCCEEDED=="player")
        prof=333
        validate()
        assert(not bar:IsShown() and not next(bar.watched),"closing poisons must release cast listeners")
    end
end
