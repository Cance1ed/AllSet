-- Exercise the live shopping list, including bag/bank deductions and manual picks.
dofile("tools/prep_plan_spec.lua")
local G,db={},{}
AllSetDB,AllSetGlobalDB=db,{}
local function load(addon,path,ns)
    for line in io.lines(path..addon..".toc") do
        if line:match("%.lua$") then assert(loadfile(path..line:gsub("\\","/")))(addon,ns) end
    end
end
local level,class=60,"ROGUE"
function GetLocale() return "zhCN" end
function UnitName() return "Tester" end
function GetRealmName() return "Realm" end
function UnitLevel() return level end
function UnitClass() return class,class end
local stock={[13452]=2,[14344]=6}
function C_Item.GetItemCount(id) return stock[id] or 0 end
function C_Item.GetItemInfo(id) return "物品"..id,"item:"..id,2,1,1,nil,nil,nil,nil,id end
function C_Item.GetItemInfoInstant(id) return id,nil,nil,nil,id end
local original, scanEvent=CreateFrame,nil
CreateFrame=function(...)
    local f=original(...)
    local register=f.RegisterEvent
    function f:RegisterEvent(event)
        if event=="REPLICATE_ITEM_LIST_UPDATE" then scanEvent=self end
        return register(self,event)
    end
    return f
end
load("AllSet","",G)
CreateFrame=original
load("AllSet_Supplies","AllSet_Supplies/",{})
load("AllSet_Enchants","AllSet_Enchants/",{})
G.EnsureDefaults()
db.cart,db.prepEnchantChecked,db.prepRaidChecked,db.prepRaidQty={},{},{[13452]=true},{[13452]=5}
db.prepDeductOwned,db.prepIncludeBank=true,false
db.enchantTabEnabled,db.supplyTabEnabled=false,false
G.prepEnchantSlots={}
local function find(rows,id)
    for _,r in ipairs(rows) do if r.id==id then return r end end
end
local function suggestions() return G.BuildAuctionSuggestions(G.BuildUnifiedShoppingList()) end
local rows=suggestions()
assert(#rows==1 and rows[1].id==13452 and rows[1].needQty==3 and rows[1].source=="清单")
stock[13452]=5
assert(#suggestions()==0)
stock[13452]=2
assert(not next(db.cart) and db.prepRaidQty[13452]==5)
print("PASS: shopping list first, real quantities, no edits")

db.supplyTabEnabled,db.enchantTabEnabled=true,true
db.prepSpecAuto=true
local function raid(id)
    return {id=id,item=G.GetPrepItemMeta(id),def=G.RAID_CONSUMABLES[id]}
end
G.prepActivePack={key=G.GetActiveRaidPackKey(),entries={raid(13452),raid(13446),raid(3824),raid(12217)}}
local function enchant(key,status,count)
    return {key=key,slotName=key,status=status,selected={ench={spell=1,kind="spell",
        reagents={{id=14344,count=count},{id=1234,count=1,bop=true}}}}}
end
G.prepEnchantSlots={enchant("head","missing",4),enchant("legs","missing",5),enchant("hands","ok",4)}
rows=suggestions()
assert(#rows==3 and rows[1].id==13452 and rows[1].needQty==3)
assert(rows[2].id==13446 and rows[2].source=="补给" and rows[2].needQty>0)
assert(rows[3].id==14344 and rows[3].needQty==3,"aggregate reagent needs before subtracting stock")
assert(not find(rows,1234) and not find(rows,12217) and not find(rows,3824))
stock[13452]=5
assert(not find(suggestions(),13452),"never top up a satisfied shopping target to pack quantities")
assert(not next(db.prepEnchantChecked) and not db.prepRaidChecked[13446])
print("PASS: automatic raid and missing enchant suggestions")

level,class=27,"MAGE"
db.prepRaidChecked={}
db.followLevel,db.previewLevel,db.supplySubMode=false,60,"raid"
db.enchantTabEnabled=false
local before=G.supplyAllRecs
rows=suggestions()
assert(find(rows,1710) and find(rows,3827) and not find(rows,13446),"real level and mana user")
assert(G.supplyAllRecs==before and db.previewLevel==60 and db.supplySubMode=="raid")
class="ROGUE"
rows=suggestions()
assert(find(rows,1710) and not find(rows,3827),"no mana potion for rogue")
stock[1710]=4
assert(not find(suggestions(),1710),"covered leveling supplies stay out of recommendations")
print("PASS: leveling based on actual class and level")

-- Hook the actual AH launcher. Hiding the AH must close the panel without
-- forgetting a deliberate collapse or polling while closed.
local function upvalue(fn,key)
    for i=1,80 do
        local n,v=debug.getupvalue(fn,i)
        if n==key then return v end
    end
end
local attach=assert(upvalue(G.InitUI,"AttachToAuctionHouse"))
local function click(f) f.scripts.OnClick(f,"LeftButton") end
local ah=CreateFrame("Frame")
AuctionHouseFrame=ah
local zoneWidth=1800
UIParent.GetEffectiveScale=function()return 1 end
UIParent.GetWidth=function()return zoneWidth end
UIParent.GetHeight=function()return 970 end
local function rect(f,x,y,w,h)
    f.GetLeft=function()return x end
    f.GetRight=function()return x+w end
    f.GetTop=function()return y+h end
    f.GetBottom=function()return y end
    f.GetRect=function()return x,y,w,h end
    f.GetFrameStrata=function()return "MEDIUM" end
end
rect(ah,120,200,840,590)
local hooks={}
hooksecurefunc=function(f,name,fn) if f==ah then hooks[name]=fn end end
local oldCreate=CreateFrame
local p
CreateFrame=function(kind,name,parent,template)
    local f=oldCreate(kind,name,parent,template)
    if name=="AllSetAuctionSuggestions" then p=f end
    f.GetParent=function() return parent end
    f.SetParent=function(_,host) parent=host end
    f.SetPoint=function(self,a,b,c,x,y) self.point={a,b,c,x,y} end
    local tex,fs=f.CreateTexture,f.CreateFontString
    function f:CreateTexture(...)
        local t=tex(self,...)
        function t:SetColorTexture(...) self.color=table.concat({...},",") end
        function t:SetTexture(path) self.path=path end
        return t
    end
    function f:CreateFontString(...)
        local label=fs(self,...)
        function label:SetTextColor(...) self.color=table.concat({...},",") end
        return label
    end
    return f
end
db.prepRaidChecked[13452]=true
stock[13452]=2
AllSetWindow=nil
local terms
Auctionator={API={v1={MultiSearchAdvanced=function(owner,t) terms=t end}}}
attach()
assert(p and p.title:GetText()=="猜你想买" and p:IsShown() and p.body:IsShown())
assert(not terms and not p.scripts.OnUpdate)
assert(p.rows[1].data.id==13452 and p.rows[1].count:GetText()=="×3")
click(p.rows[1])
assert(terms and #terms==1 and terms[1].quantity==3 and terms[1].isExact)
assert(db.prepRaidQty[13452]==5 and not next(db.cart))
click(p.toggle)
assert(not p.body:IsShown())
local prep=assert(upvalue(G.UpdateSideButton,"sideBtn"))
local savedTooltip=GameTooltip
GameTooltip={SetOwner=function()end,SetText=function()end,AddLine=function()end,
    Show=function()end,Hide=function()end}
local function sameStyle()
    local b=p.toggle
    assert(b:GetWidth()==prep:GetWidth() and b:GetHeight()==prep:GetHeight(),"same launcher dimensions")
    assert(b.icon.path and b.icon.path~=prep.icon.path and b.icon:GetWidth()==prep.icon:GetWidth())
    assert(b.label:GetText()=="猜你想买" and b.label.color==prep.label.color)
    assert(b.bg.color==prep.bg.color and b.cell.color==prep.cell.color and b.rule.color==prep.rule.color)
    assert(not p._blizzChrome,"no tooltip skin behind the launcher")
end
for _,skin in ipairs({"blizz_classic","blizz_modern","glass"}) do
    G.UI.SetTheme(skin)
    sameStyle()
    prep.scripts.OnEnter(prep);p.toggle.scripts.OnEnter(p.toggle)
    sameStyle()
    prep.scripts.OnMouseDown(prep);p.toggle.scripts.OnMouseDown(p.toggle)
    sameStyle()
    prep.scripts.OnMouseUp(prep);p.toggle.scripts.OnMouseUp(p.toggle)
    sameStyle()
    prep.scripts.OnLeave(prep);p.toggle.scripts.OnLeave(p.toggle)
    sameStyle()
end
GameTooltip=savedTooltip
-- The native AH/launcher may have a different scale than UIParent. A
-- replacement AH can also leave the native launcher fully transparent.
prep.GetEffectiveScale=function() return 1.1 end
rect(prep,960/1.1+3,790/1.1-38,108,34)
hooks.SetPoint()
assert(p:GetScale()==1.1 and p.point[2]==prep and p.point[3]=="BOTTOMLEFT" and p.point[4]==0,
    "line up both launcher edges even at different effective scales")
sameStyle()
assert(not p.foldLabel:IsShown())
ah:Hide();ah.scripts.OnHide(ah)
assert(not p:IsShown())
ah:Show();ah.scripts.OnShow(ah)
assert(p:IsShown() and not p.body:IsShown())
stock[13452]=5
click(p.toggle)
assert(p.body:IsShown() and p.rows[1].data.id~=13452)
assert(p.toggle:GetWidth()==p:GetWidth() and p.foldLabel:IsShown())
-- Reopen after the manual expansion override has ended.
ah:Hide();ah.scripts.OnHide(ah)
zoneWidth=1250
ah:Show();ah.scripts.OnShow(ah)
assert(not p.body:IsShown() and not db.auctionSuggestionsCollapsed,
    "use scaled list width for automatic collapse")
zoneWidth=1800
prep.GetEffectiveScale=function() return 1 end
hooks.SetPoint()
assert(p.body:IsShown() and p:GetScale()==1)
rect(prep,963,752,108,34)
print("PASS: AH lifecycle, search-only click and remembered state")

local dock=CreateFrame("Frame")
rect(dock,964,200,320,590)
dock.GetNumPoints=function()return 1 end
dock.GetPoint=function()return "TOPLEFT",ah,"TOPRIGHT",4,0 end
local placements=0
UIParent.GetChildren=function() placements=placements+1; return ah,p,dock end
hooks.SetPoint()
assert(p.point[2]==ah and p.point[3]=="TOPRIGHT" and p.point[4]>=328 and p.point[4]<340,
    "dock beyond an existing attached market panel")
rect(ah,480,200,840,590)
rect(dock,1324,200,320,590)
hooks.SetPoint()
assert(1320+p.point[4]+p:GetWidth()<=480,"move to left when the right is occupied")
rect(ah,120,200,840,590)
rect(dock,120,200,1020,590)
dock.GetPoint=function()return "TOPLEFT",ah,"TOPLEFT",0,0 end
ah.GetEffectiveAlpha=function()return 0 end
hooks.SetPoint()
assert(p:GetParent()==UIParent and p.point[4]>=184 and p.point[4]<200,
    "a replacement AH with a hidden original must not hide the suggestions")
local last=placements
G.RefreshUI()
G.RefreshUI()
assert(last==placements,"refreshing prices must not rescan frame positions")
Auctionator=nil
click(p.rows[1])
assert(p.copy:IsShown() and p.copy:GetText()==p.rows[1].data.item.name)
print("PASS: side panels, replacement AH and no Auctionator")
local function bagUpdate()
    scanEvent.scripts.OnEvent(scanEvent,"BAG_UPDATE_DELAYED")
end
stock[13452]=3
bagUpdate()
assert(p.rows[1].data.id==13452 and p.rows[1].data.needQty==2,"visible suggestions refresh without opening All Set")
stock[13452]=5;bagUpdate()
assert(p.rows[1].data.id~=13452)
local built,build=0,G.BuildAuctionSuggestions
G.BuildAuctionSuggestions=function(...) built=built+1;return build(...) end
click(p.toggle)
bagUpdate()
assert(built==0,"collapsed panel does not resolve shopping data")
click(p.toggle)
assert(built>0)
ah:Hide();ah.scripts.OnHide(ah)
built=0;bagUpdate()
assert(built==0,"auction suggestions stay idle outside the AH")
print("PASS: shopping refresh only during active visits")

-- The switch removes the launcher itself, unlike collapsing the list.
ah:Show();ah.scripts.OnShow(ah)
assert(p:IsShown())
db.auctionSuggestionsEnabled=false
G.RefreshUI()
assert(not p:IsShown(),"turning suggestions off hides the launcher at once")
built=0;bagUpdate();hooks.SetPoint()
ah:Hide();ah.scripts.OnHide(ah)
ah:Show();ah.scripts.OnShow(ah)
assert(not p:IsShown() and built==0,"stay off across auction house visits")
db.auctionSuggestionsEnabled=true
G.RefreshUI()
assert(p:IsShown() and p.body:IsShown())
ah:Hide();ah.scripts.OnHide(ah)
print("PASS: suggestions can be turned off")

db.prepRaidChecked={}
ah.GetEffectiveAlpha=function()return 1 end
dock:Hide()
rect(ah,40,200,840,590)
rect(prep,883,752,108,34)
zoneWidth=1000
ah:Show();ah.scripts.OnShow(ah)
assert(not p.body:IsShown() and not db.auctionSuggestionsCollapsed)
zoneWidth=1600;hooks.SetPoint()
assert(p.body:IsShown() and p:GetWidth()==276)
local surfaces=upvalue(G.UI.RefreshTheme,"themedSurfaces")
assert(surfaces[p.body].role=="card" and surfaces[p.rows[1]].role=="listRow")
for _,skin in ipairs({"blizz_classic","blizz_modern","glass"}) do
    G.UI.SetTheme(skin)
    assert(surfaces[p.rows[1]].hoverTex.color==table.concat(G.UI.P.rowHover,","))
    assert(p.body:IsShown() and p.foldLabel:IsShown())
end
assert(#p.items>5)
click(p.next)
assert(p.rows[1].data==p.items[6])
click(p.prev)
assert(p.rows[1].data==p.items[1])
db.auctionSearchEnabled=false
terms=nil
Auctionator={API={v1={MultiSearchAdvanced=function(_,x) terms=x end}}}
click(p.rows[1])
assert(not terms and p.copy:GetText()==p.rows[1].data.item.name)
p.copy:ClearFocus()
ah:Hide();ah.scripts.OnHide(ah)
level=60
for _,cls in ipairs({"WARRIOR","PALADIN","HUNTER","ROGUE","PRIEST","SHAMAN","MAGE","WARLOCK","DRUID"}) do
    class=cls
    G.InvalidateSpecCache()
    db.prepSpecAuto=true
    G.RefreshPrepData()
    local result=suggestions()
    assert(#result>0,cls)
    local seen={}
    for _,d in ipairs(result) do
        assert(d.item.name and d.needQty>0 and not seen[d.id] and d.source=="补给",cls)
        seen[d.id]=true
        assert(d.id~=12217 and d.id~=3824 and d.id~=3829)
    end
end
print("PASS: narrow screen recovery, paging, all class raid packs")
