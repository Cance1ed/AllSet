-- Exercise both pages against the Forever equipment flyout's callback contract.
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
assert(loadfile("AllSet_Enchants/Tab_Enchants.lua"))("AllSet_Enchants", {})
assert(loadfile("AllSet_Gear/Tab_Gear.lua"))("AllSet_Gear", {})
local flyout = CreateFrame("Frame")
EquipmentFlyoutFrame = flyout
flyout.buttonFrame, flyout.NavigationFrame = CreateFrame("Frame"), CreateFrame("Frame")
flyout.buttonFrame.IsMouseOver = function(self) return self.over end
flyout.NavigationFrame:Hide()
function flyout:Hide()
    self.shown, self.button = false, nil
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
flyout:Hide()

local arrow, stage, requested, message
local updateItems, panel, skinHooks
local equipped, options = {}, {}
local makeFrame = CreateFrame
function CreateFrame(kind, name, parent, ...)
    local frame = makeFrame(kind, name, parent, ...)
    function frame:GetParent() return parent end
    function frame:SetID(id)
        self.idForTest = id
        if self._allSetQuickEquip then arrow = self end
    end
    function frame:GetID() return self.idForTest end
    function frame:RegisterEvent(e) self.listening = e end
    function frame:UnregisterEvent(e) if self.listening == e then self.listening = nil end end
    function frame:IsMouseOver() return false end
    return frame
end
function hooksecurefunc(name, cb)
    assert(name == "EquipmentFlyout_UpdateItems")
    updateItems, skinHooks = cb, (skinHooks or 0) + 1
end
local registerSurface = G.UI.RegisterSurface
G.UI.RegisterSurface = function(frame, role, opts)
    if role == "compact" and frame:GetParent() == flyout.buttonFrame then panel = frame end
    return registerSurface(frame, role, opts)
end
local function stockArt(alpha)
    return { alpha = alpha, GetAlpha = function(self) return self.alpha end,
        SetAlpha = function(self, value) self.alpha = value end }
end
local function stockButton()
    local button = CreateFrame("Button")
    button.normal = stockArt(0.65)
    function button:GetNormalTexture() return self.normal end
    return button
end
local grid, nav = flyout.buttonFrame, flyout.NavigationFrame
grid.numBGs, grid.bg1 = 1, stockArt(0.8)
nav.PrevButton, nav.NextButton, nav.BottomBackground = stockButton(), stockButton(), stockArt(1)
flyout.buttons = {stockButton()}
EQUIPMENTFLYOUT_PLACEINBAGS_LOCATION = 4294967295
function GetInventoryItemTexture(_, id) return equipped[id] end
function GetInventoryItemsForSlot(id, items)
    requested = id
    if options[id] then items[options[id]] = 123 end
end
function PaperDollFrameItemFlyoutButton_OnClick(item) equipped[item.id] = item.location end
function EquipmentFlyout_Show(button)
    local config = button:GetParent().flyoutSettings
    stage = config.parent
    local locations, sorted = {}, {}
    config.getItemsFunc(button:GetID(), locations)
    for location in pairs(locations) do table.insert(sorted, location) end
    flyout.button = button
    if config.postGetItemsFunc(button, sorted, #sorted) > 0 then
        updateItems()
        flyout:Show()
    else flyout:Hide() end
    flyout.locations = sorted
end
G.Toast = function(text) message = text end
G.chosen = {}
GameTooltip.AddLine = function() end

for _, key in ipairs({"enchant", "gear"}) do
    local page = CreateFrame("Frame")
    local tab = G.Tabs[key]
    tab.Build(page)
    local buttons = upvalue(tab.Refresh, "ui").pdSlots
    for _, slot in ipairs(buttons) do
        local id = slot._invSlot
        requested, options[id], equipped[id] = nil, id + 1000, nil
        slot.scripts.OnEnter(slot)
        assert(arrow:IsShown() and arrow:GetID() == id and not requested, "hover must not scan bags")
        assert(arrow.flyoutDirection == (slot._col == 1 and "RIGHT" or slot._col == 2 and "LEFT" or "UP"))
        arrow.scripts.OnClick(arrow)
        assert(flyout.button == arrow and requested == id and flyout.locations[1] == options[id])
        assert(panel:IsShown() and grid.bg1.alpha == 0 and arrow._kind == "primary")
        assert(flyout.buttons[1].normal.alpha == 0 and skinHooks == 1)
        assert(arrow.listening == "GLOBAL_MOUSE_DOWN" and not equipped[id])
        stage.flyoutSettings.onClickFunc({id = id, location = flyout.locations[1]})
        assert(equipped[id] == options[id] and stage.flyoutSettings.alwaysHideOnClick)
        flyout:Hide()
        assert(not arrow.listening)
        assert(not panel:IsShown() and grid.bg1.alpha == 0.8 and arrow._kind == "subtle")
        assert(flyout.buttons[1].normal.alpha == 0.65)
        arrow.scripts.OnClick(arrow)
        assert(flyout.locations[1] == EQUIPMENTFLYOUT_PLACEINBAGS_LOCATION)
        flyout.buttonFrame.over = true
        arrow.scripts.OnEvent(arrow)
        assert(flyout:IsShown())
        flyout.buttonFrame.over = false
        arrow.scripts.OnEvent(arrow)
        assert(not flyout:IsShown() and not arrow.listening)
    end
    assert(stage:OpenSlotPicker(10))
    assert(flyout.button==arrow and requested==10 and arrow:GetID()==10)
    assert(flyout.locations[1]==EQUIPMENTFLYOUT_PLACEINBAGS_LOCATION)
    -- Moving from a list row to the left column crosses other doll slots.
    buttons[1].scripts.OnEnter(buttons[1])
    assert(flyout:IsShown() and arrow:GetID()==10, "crossing a slot closed the row picker")
    flyout:Hide()
    buttons[1].scripts.OnEnter(buttons[1])
    assert(arrow:GetID()==buttons[1]._invSlot)
    assert(not stage:OpenSlotPicker(77))
    local picked
    stage.onPickSlot=function(slot) picked=slot end
    assert(stage:OpenSlotPicker(10) and picked==10 and not EquipmentFlyoutFrame:IsShown())
    stage.onPickSlot=nil
    assert(stage:OpenSlotPicker(18))
    flyout:Hide()
    options[18], equipped[18], message = nil, nil, nil
    arrow.scripts.OnClick(arrow)
    assert(not flyout:IsShown() and message:find("没有可换装备", 1, true))
    options[18] = 1018
    arrow.scripts.OnClick(arrow)
    -- Extra rows and navigation are created by the client on demand.
    grid.numBGs, grid.bg2 = 2, stockArt(0.7)
    flyout.buttons[2] = stockButton()
    nav:Show()
    updateItems()
    assert(grid.bg2.alpha == 0 and nav.BottomBackground.alpha == 0)
    assert(nav.PrevButton.normal.alpha == 0 and flyout.buttons[2].normal.alpha == 0)
    assert(panel.anchors.BOTTOMRIGHT[1] == nav)
    for _, theme in ipairs({"blizz_modern", "blizz_classic", "glass"}) do
        G.UI.SetTheme(theme)
        assert(panel:IsShown() and panel._blizzChrome.tile:IsShown() == (theme ~= "glass"))
        assert(flyout:IsShown() and arrow:GetID() == 18)
    end
    stage.scripts.OnHide(stage)
    assert(not flyout:IsShown() and not arrow:IsShown() and not arrow.listening)
    assert(nav.PrevButton.normal.alpha == 0.65 and grid.bg2.alpha == 0.7 and nav.BottomBackground.alpha == 1)
    flyout.button = CreateFrame("Button")
    updateItems() -- stock character sheet subsequently opens the same frame
    assert(not panel:IsShown() and grid.bg1.alpha == 0.8 and flyout.buttons[1].normal.alpha == 0.65)
    flyout:Hide()
    nav:Hide()
end
print("PASS: native quick equip on all 19 slots in both pages, exact target, empty/equipped cases and dismissal")
print("PASS: all three quick-equip skins, newly pooled buttons, pagination and stock artwork restoration")
