-- Reuse the existing WoW frame harness, then exercise the real commands and settings.
dofile("tools/prep_plan_spec.lua")

local function upvalue(fn, key)
    for i = 1, 100 do
        local name, value = debug.getupvalue(fn, i)
        if name == key then return value end
        if not name then break end
    end
    error("missing upvalue " .. key)
end

local G = upvalue(SlashCmdList.ALLSET, "G")
local db = AllSetDB
db.gearTabEnabled, db.wardrobeBeta = nil, false
local item = { id = 123, name = "Test gear", key = "123", price = 1000 }
G.SetItemInCart(item, 1, true, "gear")
local cart, catalog = db.cart, G.GetCatalogDB()
assert(next(cart) and G.IsTabVisible("gear"), "existing characters default to visible")

UnitLevel = function() return 20 end
G.UI.AnimateOpen = function(frame)
    frame:Show()
    frame.scripts.OnShow(frame)
end

local function freshWindow()
    assert(loadfile("Window.lua"))("AllSet", G)
    assert(loadfile("Tab_Settings.lua"))("AllSet", G)
    SlashCmdList.ALLSET("")
    return upvalue(upvalue(G.SelectTab, "RefreshTabStyles"), "tabButtons"), upvalue(G.SelectTab, "tabPages")
end

local function expectTab(key, pages)
    assert(G.GetActiveTab() == key, "unexpected active tab: " .. tostring(G.GetActiveTab()))
    for name, page in pairs(pages) do assert(page:IsShown() == (name == key), name) end
end

local function expectLayout(tabs, expected)
    local x, count = 0, 0
    for _, key in ipairs(expected) do
        local tab = tabs[key]
        assert(tab:IsShown() and tab._tabX == x, key .. " is misplaced")
        x = x + tab:GetWidth() + 2
    end
    for _, tab in pairs(tabs) do if tab:IsShown() then count = count + 1 end end
    assert(count == #expected, "unexpected visible tab")
end

local tabs, pages = freshWindow()
expectTab("gear", pages)
assert(G.IsTabVisible("buffs") and pages.buffs and tabs.buffs.label:GetText()=="增益管理",
    "Buff Manager should be a first-class tab even when reminders are off")
expectLayout(tabs, {"enchant", "supply", "buffs", "gear", "cart", "settings"})
SlashCmdList.ALLSET("settings")
expectTab("settings", pages)
local switches = upvalue(G.Tabs.settings.Refresh, "switches")
local gear, wardrobe = switches.gearTabEnabled, switches.wardrobeBeta
assert(gear._checked)
gear.scripts.OnClick(gear)
assert(db.gearTabEnabled == false and not gear._checked)
expectLayout(tabs, {"enchant", "supply", "buffs", "cart", "settings"})
wardrobe.scripts.OnClick(wardrobe)
expectLayout(tabs, {"enchant", "supply", "buffs", "cart", "wardrobe", "settings"})
SlashCmdList.ALLSET("gear")
SlashCmdList.ALLSET("gear") -- the shortcut does not close its visible fallback
expectTab("supply", pages)
G.SelectTab("gear", true)
expectTab("supply", pages)
assert(db.cart == cart and G.GetCatalogDB() == catalog and G.IsItemInCart(item, 1, "gear"))

-- Reconstruct the window using the persisted flag, then re-enable from Settings.
tabs, pages = freshWindow()
expectTab("supply", pages)
expectLayout(tabs, {"enchant", "supply", "buffs", "cart", "wardrobe", "settings"})
SlashCmdList.ALLSET("settings")
gear = upvalue(G.Tabs.settings.Refresh, "switches").gearTabEnabled
assert(not gear._checked)
gear.scripts.OnClick(gear)
expectLayout(tabs, {"enchant", "supply", "buffs", "gear", "cart", "wardrobe", "settings"})
SlashCmdList.ALLSET("gear")
expectTab("gear", pages)
db.gearTabEnabled = false
G.RefreshUI()
expectTab("supply", pages)
db.gearTabEnabled = true
SlashCmdList.ALLSET("gear")
expectTab("gear", pages)
SlashCmdList.ALLSET("")
db.gearTabEnabled = false
SlashCmdList.ALLSET("")
expectTab("supply", pages)
assert(G.IsItemInCart(item, 1, "gear"))
print("PASS: gear setting, compact navigation, /prep gear, hidden startup/reopen, and cart/cache isolation")
