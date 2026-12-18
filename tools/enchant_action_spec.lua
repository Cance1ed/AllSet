-- Use the actual page, plan and button callbacks with the existing frame fixtures.
dofile("tools/prep_plan_spec.lua")
local G = AllSetCore
local function load(name)
    local prefix, private = name == "AllSet" and "" or name .. "/", {}
    for file in io.lines(prefix .. name .. ".toc") do
        if file:match("%.lua$") and (name ~= "AllSet" or file:match("^Modules\\")) then
            assert(loadfile(prefix .. file:gsub("\\", "/")))(name, name == "AllSet" and G or private)
        end
    end
    return true
end
local enchanter, learned, bags = false, {}, {}
function GetProfessions() return 1, 2 end
function GetProfessionInfo(i) return "专业", nil, 300, 300, nil, nil, i == 2 and enchanter and 333 or 171 end
function GetLocale() return "zhCN" end
C_AddOns = { LoadAddOn = load }
C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return {professionID=333} end,
    GetRecipeInfo = function(id) return {learned=learned[id] == true} end,
}
C_Item.GetItemCount = function(id, bank) return not bank and (bags[id] or 0) or 99 end
load("AllSet")
assert(loadfile("Prep.lua"))("AllSet", G)
load("AllSet_Enchants")
AllSetDB.professionsEnabled = false
local tab = G.Tabs.enchant
G.RefreshUI = tab.Refresh
G.GetActivePrepSpecKey = function() return "ROGUE:combat" end
local link = "|Hitem:12345:0|h[测试手套]|h"
function GetInventoryItemLink(_, slot) if slot == 10 then return link end end
function GetInventoryItemID(_, slot) if slot == 10 then return 12345 end end
function GetInventoryItemQuality() return 4 end
function strsplit(_, s) return s:match("([^:]+):([^:]+)") end
C_Item.GetItemInfoInstant = function(id) return id,nil,nil,"INVTYPE_HAND",1,4,2 end
G.RefreshEnchantAudit()
local page = CreateFrame("Frame")
local events = {}
function page:RegisterEvent(event) events[event] = true end
function page:UnregisterEvent(event) events[event] = nil end
tab.Build(page)
if page.scripts.OnShow then page.scripts.OnShow(page) end
local ui
for i = 1, 50 do
    local key, value = debug.getupvalue(tab.Refresh, i)
    if key == "ui" then ui = value end
end
local function hands()
    tab.Refresh()
    for _, row in ipairs(ui.rows) do
        if row:IsShown() and row._slotRow.invSlot == 10 then return row end
    end
    error("missing hands row")
end
local r = hands()
assert(r._cand.spell == 20012)
assert(not r.enchantBtn or not r.enchantBtn:IsShown())
enchanter = true
r = hands()
assert(r.enchantBtn and r.enchantBtn:IsShown(), "show the recipe even before learning it")
assert(not r.enchantBtn:IsEnabled() and r.enchantBtn.label.text == "附魔")
assert(r.actBtn.anchors.RIGHT[1] == r.enchantBtn and not AllSetDB.professionsEnabled)
assert(ui.columns.action.width == r.columns.action.width and ui.columns.action.width > 100)

-- Disabled recipes must still use the same background and label as the picker.
local function paint(button, over)
    local bg, label
    button.bg.SetColorTexture = function(_, ...) bg = table.concat({...}, ",") end
    button.bg.SetGradientAlpha = button.bg.SetColorTexture
    button.label.SetTextColor = function(_, ...) label = table.concat({...}, ",") end
    button:Paint(over)
    return bg .. "/" .. label
end
for _, theme in ipairs({"glass", "blizz_modern", "blizz_classic"}) do
    G.UI.SetTheme(theme)
    for _, over in ipairs({false,true}) do
        assert(paint(r.enchantBtn, over) == paint(r.actBtn, over), "match the picker even when unlearned: " .. theme)
    end
end

local function tooltip(button)
    local lines = {}
    GameTooltip.SetText = function(_, text) lines = {text} end
    GameTooltip.AddLine = function(_, text) lines[#lines+1] = text end
    GameTooltip.AddDoubleLine = function(_, left, right) lines[#lines+1] = left .. " " .. right end
    button.scripts.OnEnter(button)
    button.scripts.OnLeave(button)
    return table.concat(lines, " ")
end
local info = tooltip(r.enchantBtn)
for _, part in ipairs({"未学", "强效敏捷", "+10敏捷", "270", "符文真银棒", "幻影之尘", "次级不灭精华"}) do
    assert(info:find(part, 1, true), "missing " .. part .. " in " .. info)
end
assert(not G.Workshop.professionsActive and not AllSetDB.professionsEnabled)

learned[20012], bags[16204], bags[16202] = true, 1, 2
bags[11130] = 1
info = tooltip(hands().enchantBtn)
assert(not r.enchantBtn:IsEnabled() and info:find("缺少符文真银棒") and info:find("还缺 1"), info)
assert(r.enchantBtn._kind == "subtle")
bags[16204] = 2
assert(hands().enchantBtn._kind == "subtle", "missing rod alone must prevent highlight")
bags[16207], bags[16204] = 1, 2
assert(hands().enchantBtn:IsEnabled(), "a higher rod and enough for one cast must suffice")
assert(not tooltip(r.enchantBtn):find("还缺"))
assert(not AllSetDB.professionsEnabled)

local calls, guid, valid, locked, combat = {}, "Item-A", true, false, false
ItemLocation = {CreateFromEquipmentSlot = function(_, slot) return {slot=slot} end}
C_Item.GetItemGUID = function(loc) if loc.slot == 10 then return guid end end
C_Item.IsLocked = function() return locked end
function InCombatLockdown() return combat end
local ts = C_TradeSkillUI
ts.IsEnchantTargetValid = function(id, target) return learned[id] and target == guid and valid end
ts.CraftEnchant = function(id, n, reagents, loc)
    calls[#calls+1] = {id=id, count=n, loc=loc}
end
local function press(button, during)
    button.scripts.OnMouseDown(button, "LeftButton")
    if during then during() end
    button.scripts.OnMouseUp(button, "LeftButton")
    button.scripts.OnClick(button, "LeftButton")
end
press(hands().enchantBtn)
assert(#calls == 1 and calls[1].id == 20012 and calls[1].count == 1 and calls[1].loc.slot == 10)

-- A matching enchant opens the picker. The player can cast a different recipe
-- there without also buying it or applying the recommended recipe again.
link = "|Hitem:12345:8206|h[测试手套]|h"
G.RefreshEnchantAudit()
learned[25080], bags[7082], bags[14344], bags[20725] = true, 4, 8, 3
assert(hands()._slotRow.status == "ok" and r.enchantBtn:IsShown() and r.enchantBtn:IsEnabled())
-- A matching enchant still opens the picker, even with empty bags.
bags[16202] = 0
assert(hands().enchantBtn:IsEnabled() and r.enchantBtn._kind == r.actBtn._kind,
    "the picker must not highlight if an ingredient is missing")
assert(tooltip(r.enchantBtn):find("还缺 2"))
bags[16202] = 2
assert(hands().enchantBtn._kind == "primary")
press(r.enchantBtn)
assert(#calls == 1 and ui.headBackBtn:IsShown(), "do not spend on an identical effect")
local other
for _, row in ipairs(ui.rows) do
    if row:IsShown() and row._cand.spell == 25080 then other = row end
end
assert(other and other.enchantBtn:IsEnabled())
assert(not ui.rows[1].enchantBtn:IsEnabled())
press(other.enchantBtn)
assert(#calls == 2 and calls[2].id == 25080 and calls[2].loc.slot == 10)

local function blocked(during)
    local before = #calls
    press(other.enchantBtn, during)
    assert(#calls == before, "blocked click was submitted")
end
blocked(function() guid = "Item-B" end)
guid = "Item-A"
blocked(function() valid = false end)
valid = true
blocked(function() locked = true end)
locked = false
blocked(function() combat = true end)
combat = false
blocked(function() bags[20725] = 2 end)
bags[20725] = 3
tab.Refresh()
blocked(function() learned[25080] = false end)
learned[25080] = true
tab.Refresh()
-- The book can still be cold even though the player knows the recipe.
local personal, foreign = false, false
ts.IsTradeSkillLinked = function() return foreign end
ts.GetBaseProfessionInfo = function() if personal or foreign then return {professionID=333} end end
ts.GetRecipeInfo = function(id)
    if personal or foreign then return {learned=foreign or learned[id]} end
end
ts.OpenTradeSkill = function(id) assert(id == 333) personal = true end
tab.Refresh()
assert(other.enchantBtn:IsEnabled(), "allow a click to query an uncached personal recipe")
assert(other.enchantBtn._kind == "subtle", "uncached recipes are not confirmed")
press(other.enchantBtn)
assert(personal and #calls == 3)
foreign = true
tab.Refresh()
blocked()
foreign = false

local function event(name)
    assert(events[name], "subscribe while shown: " .. name)
    page.scripts.OnEvent(page, name)
end
learned[25080] = false
event("TRADE_SKILL_LIST_UPDATE")
assert(not other.enchantBtn:IsEnabled() and other.enchantBtn._kind == "subtle")
learned[25080] = true
event("NEW_RECIPE_LEARNED")
assert(other.enchantBtn:IsEnabled() and other.enchantBtn._kind == "primary")
combat = true
event("PLAYER_REGEN_DISABLED")
assert(not other.enchantBtn:IsEnabled())
combat = false
event("PLAYER_REGEN_ENABLED")
assert(other.enchantBtn:IsEnabled())
enchanter = false
event("SKILL_LINES_CHANGED")
assert(not other.enchantBtn:IsShown() and ui.columns.action.width == 60)
page.scripts.OnHide(page)
assert(not next(events), "no background polling while hidden")

enchanter = true
page.scripts.OnShow(page)
ui.headBackBtn.scripts.OnClick(ui.headBackBtn)
r = hands()
-- Receiving a different enchant on the same item while holding the button
-- must not turn "choose another" into a new outgoing cast on release.
local before = #calls
press(r.enchantBtn, function()
    link = "|Hitem:12345:2564|h[测试手套]|h"
    G.RefreshEnchantAudit()
    tab.Refresh()
end)
assert(#calls == before, "label/intent changed during the press")
local read = G.Workshop:AuditEnchantReader()
for id, enchant in pairs(G.ENCHANT_DB) do
    if enchant.kind == "enchant" then
        local recipe = assert(read(id), "no tool and material data for recipe " .. id)
        assert(recipe.skill and recipe.rodName and #recipe.materials > 0, "incomplete recipe " .. id)
    end
end
