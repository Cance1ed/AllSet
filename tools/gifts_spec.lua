-- Load the real modules with WoW frame and inventory fixtures, without sending trades.
dofile("tools/prep_plan_spec.lua")
local G = AllSetCore
local function noop() end
local function up(fn, key)
    for i=1,100 do
        local name, value = debug.getupvalue(fn, i)
        if not name then break end
        if name == key then return value end
    end
    error("Missing upvalue: "..key)
end
local frame, frames = CreateFrame, {}
function CreateFrame(kind, name, parent, template)
    local f = frame(kind, name, parent, template)
    f.template, f.attrs = template, {}
    f.UnregisterEvent, f.UnregisterAllEvents = noop, noop
    if name then frames[name] = f end
    function f:SetAttribute(k,v) self.attrs[k]=v end
    function f:GetAttribute(k) return self.attrs[k] end
    return f
end
local role, battle = "MAGE", false
local levels = {npc=60,player=60,target=35}
local guids = {npc="trader",player="player",target="other"}
local known, bag, slots, cursor, moves = {}, {}, {}, nil, 0
local function stock(id, n) return {itemID=id, stackCount=n or 1} end
GetLocale = function() return "zhCN" end
UnitClass = function(unit) return "Name", unit=="player" and role or "PALADIN" end
UnitGUID = function(unit) return guids[unit] end
UnitName = UnitGUID
UnitExists = function(unit) return guids[unit] ~= nil end
UnitLevel = function(unit) return levels[unit] end
UnitIsPlayer, UnitIsFriend = UnitExists, function(_,unit) return UnitExists(unit) end
InCombatLockdown = function() return battle end
DEFAULT_CHAT_FRAME = {AddMessage=noop}
RegisterStateDriver, ClearOverrideBindings = noop, noop
GameTooltip.IsOwned = function() return false end
C_AddOns = {IsAddOnLoaded=function() return false end}
C_SpellBook = {IsSpellKnown=function(id) return known[id] end}
C_Container = {
    GetContainerNumSlots=function(b) return b==0 and #bag or 0 end,
    GetContainerItemInfo=function(b,s) return bag[s] end,
    PickupContainerItem=function(b,s) assert(not cursor); cursor=bag[s].itemID end,
    SplitContainerItem=function(b,s,n) assert(n==1); cursor=bag[s].itemID end,
}
GetCursorInfo = function() if cursor then return "item", cursor end end
ClearCursor = function() cursor=nil end
GetTradePlayerItemInfo = function(slot)
    assert(slot >= 1 and slot <= 6)
    if slots[slot] then return "Item",1 end
end
GetTradePlayerItemLink = function(slot) if slots[slot] then return "item:"..slots[slot] end end
ClickTradeButton = function(slot)
    assert(not slots[slot] and cursor and slot <= 6)
    slots[slot], cursor, moves = cursor, nil, moves+1
end
AcceptTrade = function() error("must not confirm a trade") end
TradeFrame = CreateFrame("Frame")
TradeFrame:Hide()
for path in io.lines("AllSet.toc") do
    if path:match("^Modules\\") then assert(loadfile(path:gsub("\\","/")))("AllSet",G) end
end
local private={}
for path in io.lines("AllSet_Classes/AllSet_Classes.toc") do
    if path:match("%.lua$") then assert(loadfile("AllSet_Classes/"..path))("AllSet_Classes",private) end
end
local W = G.Workshop
local gifts = W.Gifts
AllSetDB = {classesEnabled=true}
W:ApplyEnabled()
local settings = W:BuildSettings(CreateFrame("Frame"), noop)
settings:Show()
W:RefreshConfigUI()
local rows = up(W.RefreshConfigUI, "controls")
assert(rows.tradeGifts:IsShown() and not rows.poisonHotkey:IsShown())
assert(settings.prep:IsShown() and settings.prep._tipTitle=="/prep water")
TradeFrame:Show()
local water = {{1,5504,5350},{5,5505,2288},{15,5506,2136},{25,6127,3772},{35,10138,8077},{45,10139,8078},{55,10140,8079}}
local stones = {{1,6201,5512},{12,6202,5511},{24,5699,5509},{36,11729,5510},{48,11730,9421}}
for cls, data in pairs({MAGE=water,WARLOCK=stones}) do
    role, bag, known = cls, {}, {}
    for i,row in ipairs(data) do
        known[row[2]]=true
        bag[i]=stock(row[3])
    end
    for lv=1,60 do
        levels.npc=lv
        local expected
        for _,row in ipairs(data) do if row[1]<=lv then expected=row end end
        local p=gifts.Plan(true)
        assert(p.recipe.spell==expected[2] and p.stock.id==expected[3], cls..lv)
    end
    known[data[#data][2]]=false
    local p=gifts.Plan(true)
    assert(p.recipe.rank==#data-1 and p.stock.rank==#data)
end

role, levels.npc, bag, known = "MAGE", 54, {stock(8079,20),stock(8078,3),stock(8078,17)}, {[10139]=true,[10140]=true}
slots = {[1]=999,[7]=777}
W:RefreshTradeUI()
local card=up(gifts.TradeCard,"card")
assert(card:IsShown() and card.make.template=="SecureActionButtonTemplate")
for _, theme in ipairs({"glass","blizz_modern","blizz_classic"}) do
    G.UI.SetTheme(theme)
    assert(card:IsShown() and card.make.attrs.spell==10139)
end
assert(not card.make.scripts.OnClick and card.make.attrs.useOnKeyDown==false)
assert(card.make.attrs.spell==10139 and card.plan.stock.count==17 and card.plan.space==2)
card.make.scripts.OnMouseDown(card.make,"LeftButton")
levels.npc=55
W:RefreshTradeUI()
card.make.scripts.PreClick(card.make,"LeftButton",false)
assert(not card.make.attrs.type and not card.make.attrs.spell)
card.make.scripts.PostClick(card.make,"LeftButton",false)
assert(card.make.attrs.spell==10140)
card.make.scripts.PreClick(card.make,"LeftButton",false)
assert(card.make.attrs.type=="spell" and card.make.attrs.spell==10140)
card.give.scripts.OnMouseDown(card.give,"LeftButton")
guids.npc="new"
W:RefreshTradeUI()
card.give.scripts.OnClick(card.give)
assert(moves==0)
cursor=111
assert(not gifts.Place(card.plan) and cursor==111)
cursor=nil
bag[1].isLocked=true
assert(not gifts.Place(card.plan))
bag[1].isLocked=nil
bag[1].isBound=true
assert(gifts.Plan(true).stock.id==8078)
bag[1].isBound=nil
levels.npc=54
W:RefreshTradeUI()
card.give.scripts.OnClick(card.give)
assert(moves==1 and slots[2]==8078 and slots[1]==999 and slots[7]==777)
slots={1,2,3,4,5,6}
assert(gifts.Plan(true).reason=="full" and not gifts.Place(gifts.Plan(true)))
slots={}
levels.npc=-1
assert(gifts.Plan(true).reason=="unknown")
guids.target=guids.npc
assert(gifts.Plan(true).recipe==nil and gifts.Plan(true).level==35)
guids.npc=nil
TradeFrameRecipientNameText={GetText=function() return guids.target end}
assert(gifts.Plan(true).level==35)
TradeFrameRecipientNameText=nil
guids.npc="trader"
guids.target="other"

role, levels.npc, bag, known="WARLOCK",48,{stock(9421),stock(19013),stock(19012)}, {[11729]=true,[11730]=true}
W:RefreshTradeUI()
assert(card.plan.stock.id==19013 and card.make.attrs.spell==11730)
card.give.scripts.OnClick(card.give)
assert(moves==2 and slots[1]==19013 and gifts.Plan(true).reason=="offered")
assert(not gifts.Place(gifts.Plan(true)) and moves==2)
slots, bag={},{}
W:RefreshTradeUI()
assert(not card.give:IsEnabled() and card.make:IsEnabled())
battle=true
assert(not gifts.Plan(true) and not gifts.Place(card.plan))
battle=false
local sw=up(rows.tradeGifts.update,"sw")
sw.scripts.OnClick(sw)
assert(not card:IsShown() and not card.make.attrs.spell)
sw.scripts.OnClick(sw)
assert(card:IsShown() and card.make.attrs.spell==11730)
TradeFrame:Hide()
W:CleanupTradeSession()
assert(not gifts.Plan(true) and not card.give.pressed)
SlashCmdList.ALLSET("stone")
local prep=frames.AllSetConjureFrame
assert(prep and prep:IsShown())
prep.scripts.OnShow(prep)
local solo=up(prep.scripts.OnShow,"box")
assert(solo.plan.level==35 and not solo.make.attrs.type)
guids.target=nil
prep.scripts.OnEvent(prep,"PLAYER_TARGET_CHANGED")
assert(solo.plan.level==60 and solo.make.attrs.spell==11730)
AllSetDB.classesEnabled=false
W:ApplyEnabled()
assert(not prep:IsShown() and not gifts.Plan(false))
print("PASS: all 120 recipient levels, spell ranks, improved stones, stacks, stale clicks, manual trades, preparation window")
