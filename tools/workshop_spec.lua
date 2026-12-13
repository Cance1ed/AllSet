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
print("PASS: Workshop settings, item matching, per-character persistence and no standalone commands")
