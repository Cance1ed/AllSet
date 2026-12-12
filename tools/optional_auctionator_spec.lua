-- Run from the repository root with Lua 5.1. No game or auction connection.
dofile("tools/prep_plan_spec.lua")

local function upvalue(fn, key)
    for i = 1, 100 do
        local name, value = debug.getupvalue(fn, i)
        if name == key then return value end
        if not name then break end
    end
    error("missing upvalue " .. key)
end

local tocFile = assert(io.open("AllSet.toc"))
local toc = tocFile:read("*a")
tocFile:close()
assert(toc:match("## OptionalDeps:[^\n]+Auctionator"))
assert(not toc:match("## Dependencies:[^\n]+Auctionator"))

local G = upvalue(SlashCmdList.ALLSET, "G")
local db = AllSetDB
Auctionator = nil
db.auctionSearchEnabled = nil
G.EnsureDefaults()
assert(db.auctionSearchEnabled == true)
G.SelectTab("enchant", true)
assert(G.GetActiveTab() == "enchant")
G.SelectTab("supply", true)
assert(G.GetActiveTab() == "supply")
local item = { id = 123, name = "Optional auction test", key = "123", price = 1000 }
G.SetItemInCart(item, 1, true, "gear")
local cart, catalog = db.cart, G.GetCatalogDB()
assert(next(cart))

local message, nativeCalls = nil, 0
G.Toast = function(s) message = s end
C_AuctionHouse = { ReplicateItems = function() nativeCalls = nativeCalls + 1 end }
AuctionHouseFrame = nil
local canClick, label, mode = G.GetScanButtonState()
assert(canClick and label == "扫描拍卖行" and mode == "auction_unavailable")
local refresh = upvalue(G.SelectTab, "RefreshHeaderAndFooter")
refresh()
local panel = upvalue(refresh, "win")
assert(panel.scanBtn.enabled)
panel.scanBtn.scripts.OnClick(panel.scanBtn, "LeftButton")
assert(message:find("安装并启用 Auctionator", 1, true) and nativeCalls == 0)
assert(not G.StartScan("scan") and not G.StartScan("incremental"))
assert(not G.RunAuctionatorSearch({}) and message:find("安装并启用 Auctionator", 1, true))
local saved, why = G.SavePrepAuctionatorList({ buyable = {} })
assert(not saved and why:find("安装并启用 Auctionator", 1, true))

Auctionator = {}
G.SelectTab("settings", true)
local switches = upvalue(G.Tabs.settings.Refresh, "switches")
local sw = assert(switches.auctionSearchEnabled)
G.Tabs.settings.Refresh()
sw.scripts.OnClick(sw)
G.EnsureDefaults()
assert(db.auctionSearchEnabled == false)
assert(G.GetScanButtonState())
assert(not G.StartScan("scan") and message:find("功能已关闭", 1, true))
assert(not G.RunAuctionatorSearch({}) and message:find("功能已关闭", 1, true))
assert(not G.SavePrepAuctionatorList({ buyable = {} }))
assert(nativeCalls == 0 and db.cart == cart and next(cart) and G.GetCatalogDB() == catalog)

G.Tabs.settings.Refresh()
sw.scripts.OnClick(sw)
assert(db.auctionSearchEnabled == true)
AuctionHouseFrame = {IsShown = function() return true end}
assert(G.StartScan() and nativeCalls == 1, "existing native full scan route remains available")
local dispatched
Auctionator.API = {v1 = {MultiSearchAdvanced = function(owner, terms)
    assert(owner == "AllSet" and #terms == 1)
    dispatched = terms[1]
end}}
assert(G.RunAuctionatorSearch({ Potion = { quantity = 2, exact = true } }))
assert(dispatched.searchString == "Potion" and dispatched.isExact and dispatched.quantity == 2)
print("PASS: optional loader, standalone tabs and cart, clickable scan, disabled paths and re-enabled scan")
