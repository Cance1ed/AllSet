-- Run from the addon directory with Lua 5.1. Prices and equipment are fixtures.
local G = {}
for _, file in ipairs({"Modules", "Data_Prep", "Prep"}) do assert(loadfile(file .. ".lua"))("AllSet", G) end
assert(loadfile("AllSet_Enchants/Actions.lua"))("AllSet_Enchants", {})
local db = {prepEnchantPicks={}, prepEnchantChecked={}}
AllSetDB = db
local spec, prices, gear, effect = "PALADIN:holy", {}, {}, {}
G.EnsurePrepDB = function() return db end
G.GetActivePrepSpecKey = function() return spec end
G.GetSupplyMarketPrice = function(id) return prices[id] end
G.GetPrepItemMeta = function(id) return {name=G.PREP_ITEM_NAMES[id] or tostring(id)} end
local targetQty = 1
G.GetPlanSlotQty = function() return targetQty end
G.GetPrepOwnedCount = function() return 0, 0, 0 end
G.shoppingQuotes = {}
for _, slot in ipairs(G.ENCHANT_SLOTS) do gear[slot.invSlot] = {"INVTYPE_HEAD", 4, 1} end
gear[16], gear[17], gear[18] = {"INVTYPE_2HWEAPON",2,5}, nil, {"INVTYPE_RANGED",2,2}
local function row(key) return G.prepEnchantByKey[key] end
local function selected(key) return row(key).selected and row(key).selected.spell end
function GetInventoryItemID(_, inv) return gear[inv] and inv end
function GetInventoryItemLink(_, inv)
    if gear[inv] then return ("|Hitem:%d:%d|h[Test]|h"):format(inv, effect[inv] or 0) end
end
function GetInventoryItemTexture() return 1 end
function GetInventoryItemQuality() return 4 end
function strsplit(_, s) return s:match("([^:]+):([^:]+)") end
C_Item = {GetItemInfoInstant=function(id)
    local item = gear[id]
    if item then return id,nil,nil,item[1],1,item[2],item[3] end
end}

-- Different guides for the same class often disagree on gloves. Test the actual slot selection.
local glove = {
    WARRIOR={arms=1248640, fury=20013, protection=19057},
    PALADIN={holy=1254770, retribution=1213622, protection=19057},
    HUNTER={beastmastery=20012, marksmanship=20012, survival=13948},
    ROGUE={combat=20012, assassination=20012, subtlety=20012},
    PRIEST={holy=13948, discipline=13948, shadow=1254770},
    SHAMAN={restoration=1254770, enhancement=1248640, elemental=1248645},
    MAGE={arcane=1254770, fire=1254770, frost=25074},
    WARLOCK={affliction=1254770, demonology=13948, destruction=13948},
    DRUID={feralcat=20012, feralbear=19057, balance=1213626, restoration=1254770},
}
assert(#G.PREP_SPECS == 28)
for _, sp in ipairs(G.PREP_SPECS) do
    spec = sp.key
    local class, talent = spec:match("^([^:]+):(.+)$")
    local guide = assert(G.SPEC_ENCHANTS[spec])
    for slot, spells in pairs(guide.slots) do
        local key = slot == "mainhand2h" and "mainhand" or slot
        for _, id in ipairs(spells) do assert(G.ENCHANT_DB[id].slots[key], spec.."/"..slot.."/"..id) end
    end
    for _, phase in ipairs({false, true}) do
        db.prepIncludeP2 = phase
        for _, strategy in ipairs({"recommended", "price"}) do
            db.enchantPlanStrategy = strategy
            G.RefreshEnchantAudit()
            local expected = glove[class][talent]
            if phase or G.ENCHANT_DB[expected].phase == 1 then assert(selected("hands") == expected, spec) end
            for _, r in ipairs(G.prepEnchantSlots) do
                local first = r.candidates[1]
                assert(r.selected == first, spec.."/"..r.key)
                if first then
                    assert(first.isGuide or first.tier == "fallback", spec.."/"..r.key)
                    assert(phase or first.ench.phase == 1, spec.."/"..r.key)
                end
            end
            assert(not next(db.prepEnchantChecked) and G.BuildUnifiedShoppingList().enchantCount == 0)
        end
    end
end

spec = "PALADIN:holy"
db.prepIncludeP2, db.enchantPlanStrategy = false, nil
G.RefreshEnchantAudit()
assert(selected("mainhand")==1248636 and row("mainhand").selected.stats=="+34法伤 +100治疗")
assert(selected("head")==22844 and selected("legs")==22844 and selected("feet")==1254770)
assert(not selected("offhand") and row("offhand").naReason=="双手武器占用")
assert(selected("shoulder")==22599 and row("shoulder").selected.tier=="fallback")
assert(not row("shoulder").selected.isGuide and row("shoulder").status=="missing")
assert(not row("shoulder").checked and G.BuildUnifiedShoppingList().enchantCount==0)
effect[3]=G.ENCHANT_DB[22599].effect
G.RefreshEnchantAudit()
assert(row("shoulder").status=="ok")
effect[3]=nil
db.prepIncludeP2=true
G.SetEnchantPick("shoulder",24420,false)
assert(selected("shoulder")==24420 and row("shoulder").manualPick and not row("shoulder").checked)
db.prepIncludeP2=false
G.RefreshEnchantAudit()
assert(selected("shoulder")==22599 and not row("shoulder").manualPick)
gear[16], gear[17] = {"INVTYPE_WEAPON",2,4}, {"INVTYPE_SHIELD",4,6}
G.RefreshEnchantAudit()
assert(selected("mainhand")==1248805 and selected("offhand")==1219579)
for _, c in ipairs(row("mainhand").candidates) do assert(c.ench.wkind ~= "twohand") end

-- Already enchanted: check a real Holy Paladin main hand. A spare still needs one complete kit.
local revelation=G.ENCHANT_DB[1248805]
effect[16]=revelation.effect
for _, rg in ipairs(revelation.reagents) do prices[rg.id]=1 end
G.RefreshEnchantAudit()
G.SetEnchantChecked("mainhand",true)
assert(row("mainhand").status=="ok")
local fulfilled=G.BuildUnifiedShoppingList()
assert(fulfilled.enchantCount==1 and #fulfilled.buyable==0 and fulfilled.totalCost==0)
assert(not G.BuildEnchanterMacroText())
assert(G.GetEnchantNeedQty(row("offhand"),G.ENCHANT_DB[1219579])==1)
targetQty=2
local spare=G.BuildUnifiedShoppingList()
assert(#spare.buyable==#revelation.reagents and spare.totalCost==G.GetEnchantCost(revelation))
assert(G.BuildEnchanterMacroText() and not G.BuildEnchanterMacroText():find("×2",1,true))
targetQty=1
effect[16]=0
G.RefreshEnchantAudit()
assert(#G.BuildUnifiedShoppingList().buyable==#revelation.reagents)
G.ClearAllEnchantChecks()
effect[16]=nil
gear[16], gear[17] = {"INVTYPE_2HWEAPON",2,5}, nil

-- Price the two eligible recipes from their real reagents. Pin a previous purchase across the switch.
local function setPrices(id, value)
    local ench = G.ENCHANT_DB[id]
    for _, rg in ipairs(ench.reagents) do prices[rg.id] = value end
end
setPrices(1248636,100); setPrices(1248805,1)
G.RefreshEnchantAudit()
G.SetEnchantChecked("mainhand", true)
db.enchantPlanStrategy = "price"
G.RefreshEnchantAudit()
assert(selected("mainhand")==1248805 and not row("mainhand").checked)
local cart = G.BuildUnifiedShoppingList()
assert(cart.enchantCount==1 and cart.enchants[1].enchantName==G.ENCHANT_DB[1248636].name)
assert(cart.totalCost==G.GetEnchantCost(G.ENCHANT_DB[1248636]))
assert(G.BuildEnchanterMacroText():find(G.ENCHANT_DB[1248636].name,1,true))
G.SetEnchantChecked("mainhand", false)
assert(G.BuildUnifiedShoppingList().enchantCount==0)
effect[16] = G.ENCHANT_DB[1248636].effect
G.RefreshEnchantAudit()
assert(selected("mainhand")==1248805 and row("mainhand").status=="ok")
assert(G.GetEnchantNeedQty(row("mainhand"),revelation)==0)
assert(G.GetEnchantNeedQty(row("mainhand"),G.ENCHANT_DB[1248757])==1)
effect[16]=nil
local reagent = G.ENCHANT_DB[1248805].reagents[1].id
prices[reagent] = nil
G.RefreshEnchantAudit()
assert(selected("mainhand")==1248636 and not row("mainhand").candidates[2].quote)
prices[reagent]=1
G.SetEnchantPick("mainhand",1248757,true)
assert(selected("mainhand")==1248757 and row("mainhand").manualPick and row("mainhand").checked)
db.prepEnchantChecked.mainhand=true  -- previous save format
G.RefreshEnchantAudit()
assert(db.prepEnchantChecked.mainhand==1248757)
G.ClearAllEnchantChecks()
db.prepEnchantPicks={}

-- For a one-rank guide only the immediately weaker item is eligible. Equal / unknown prices keep the best.
local best, nextRank = G.ENCHANT_DB[1254770].itemID, G.ENCHANT_DB[1254767].itemID
prices[best], prices[nextRank]=100,10
G.RefreshEnchantAudit()
assert(selected("feet")==1254767 and row("feet").selected.tier=="budget")
prices[nextRank]=100
G.RefreshEnchantAudit()
assert(selected("feet")==1254770)
prices[best]=nil
G.RefreshEnchantAudit()
assert(selected("feet")==1254770)

-- A cheap third choice cannot outrank the guide's first two alternatives.
spec="WARRIOR:arms"
setPrices(20034,100); setPrices(20030,10)
prices[G.ENCHANT_DB[7218].itemID]=1
G.RefreshEnchantAudit()
assert(row("mainhand").candidates[3].spell==7218 and selected("mainhand")==20030)

spec="WARRIOR:fury"
G.RefreshEnchantAudit()
assert(selected("neck")==1249019 and row("neck").selected==row("neck").candidates[1])
assert(row("neck").selected.tier=="fallback" and not row("neck").naReason)
spec="DRUID:balance"
gear[16]={"INVTYPE_WEAPON",2,4}
local function findSpell(key, spell)
    for _, candidate in ipairs(row(key).candidates) do
        if candidate.spell == spell then return candidate end
    end
end
G.RefreshEnchantAudit()
assert(not findSpell("mainhand",22749))
db.prepIncludeP2=true
G.RefreshEnchantAudit()
assert(findSpell("mainhand",22749).isGuide)

-- Bound materials cannot be priced at zero and quest fees count once per application.
local quest=G.ENCHANT_DB[15400]
setPrices(15400,2)
local cost, _, bound, quote=G.GetEnchantCost(quest,true)
assert(bound and cost>300000 and quote==nil)
G.GetPrepOwnedCount = function() return 0,100,100 end
db.prepIncludeBank=true
assert(select(4,G.GetEnchantCost(quest,true))==cost)
print("PASS: 28 enchant guides × 2 strategies × 2 phases, Holy weapon/shield, complete quotes, tier limits, pinned cart and legacy checks")
