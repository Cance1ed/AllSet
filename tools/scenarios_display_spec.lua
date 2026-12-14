-- Test the real UI-facing entry points with native tooltip hooks and delayed data.
local t={lines={}}
GameTooltip=t
function t:SetOwner(owner,side) self.owner,self.side=owner,side end
function t:IsOwned(owner) return self.owner==owner end
function t:ClearLines() self.lines={};self.native=nil end
function t:AddLine(text) table.insert(self.lines,text) end
function t:SetText(text) self:ClearLines(); self:AddLine(text) end
function t:Show() self.shown=true end
function t:Hide() self.shown=false;self.owner=nil end
function t:NumLines() return #self.lines end
local data,asked={},{}
function t:SetItemByID(id)
    if data[id] then
        self.native=id
        self:AddLine("装备属性")
        self:AddLine("第三方插件")
    end
end
function t:SetHyperlink(link)
    self.native=link
    self:AddLine("装备与附魔")
end
function t:SetSpellByID(id)
    self.native="spell:"..id
    self:AddLine("附魔法术")
end
local event
function CreateFrame()
    return {RegisterEvent=function(_,name)assert(name=="ITEM_DATA_LOAD_RESULT")end,
        SetScript=function(_,name,handler)assert(name=="OnEvent");event=handler end}
end
local function loaded(id,quality)
    data[id]=quality
    event(nil,"ITEM_DATA_LOAD_RESULT",id,quality~=nil)
end
local function row(id)
    return {id=id,name="装备"..id,source="任务奖励",effect="攻强 +14",tags="森林与草原"}
end
local function button(id)
    return {entry=row(id),name={SetTextColor=function(self,c) self.quality=c end},
        icon={SetItem=function(self,id,_,icon,quality)self.id,self.texture,self.quality=id,icon,quality end},
        IsVisible=function(self)return not self.hidden end}
end
C_Item={
    GetItemQualityByID=function(id)return data[id] end,
    IsItemDataCachedByID=function(id)return data[id]~=nil end,
    RequestLoadItemDataByID=function(id)asked[id]=(asked[id] or 0)+1 end,
    GetItemIconByID=function(id)return id+10 end,
}
local S={Source=function(r)return r.source end}
AllSetCore={Scenarios=S,UI={QualityColor=function(quality)return quality,1,1 end}}
dofile("AllSet_Scenarios/ItemDisplay.lua")
local a=button(270275)
ForeverDB={item={[270275]={"Cleansed Vilebranch Medallion",2}}}
assert(S.DisplayQuality(a.entry,a)==2)
assert(not asked[270275])
data[270275]=2
a.entry.progressText="森林与草原 · 已获部位 1 / 5（穿戴和背包）"
S.ShowItemTip(a,a.entry)
assert(t.shown and t.native==270275)
local text=table.concat(t.lines)
assert(text:find("第三方插件") and text:find("任务奖励") and text:find("攻强"))
assert(text:find(a.entry.progressText,1,true))
S.HideItemTip(a)
assert(not t.shown)
local link="|cff0070dd|Hitem:270275:123|h[饰品]|h|r"
a.entry.item={id=270275,link=link,quality=3}
assert(S.DisplayQuality(a.entry,a)==3)
S.ShowItemTip(a,a.entry)
assert(t.native==link)
local b=button(42)
S.DisplayQuality(b.entry,b)
S.DisplayQuality(b.entry,b)
S.ShowItemTip(b,b.entry)
assert(asked[42]==1 and t.owner==b and not t.native)
S.HideItemTip(a)
assert(t.shown)
loaded(42,4)
assert(t.native==42 and b.name.quality==4 and b.icon.quality==4 and b.icon.texture==52)
-- A recycled button must not get the preceding row's tooltip or colour.
b.entry=row(50)
S.DisplayQuality(b.entry,b)
S.RefreshItemTip(b,b.entry)
b.entry=row(51)
S.DisplayQuality(b.entry,b)
S.RefreshItemTip(b,b.entry)
loaded(50,2)
assert(t.native~=50 and b.icon.id~=50)
t:SetOwner(a,"ANCHOR_RIGHT")
loaded(51,3)
assert(t.owner==a and t.native~=51 and b.name.quality==3)
S.HideItemTip(b)
assert(t.shown)
b.hidden=true
S.DisplayQuality(row(52),b)
assert(not asked[52])
local special=button(53)
special.entry.data={enchant=930,spell=13947}
S.ShowItemTip(special,special.entry)
assert(t.native=="spell:13947")
local missing=button(54)
S.ShowItemTip(missing,missing.entry)
loaded(54,nil)
assert(t.shown and not t.native and table.concat(t.lines):find("54"))
S.HideItemTip(missing)
local instant=button(55)
C_Item.RequestLoadItemDataByID=function(id)loaded(id,2)end
assert(S.DisplayQuality(instant.entry,instant)==2 and instant.icon.id==55)
C_Item.GetItemQualityByID=nil
C_Item.GetItemInfo=function(id)return "物品",nil,data[id] end
data[56]=3
assert(S.DisplayQuality(row(56))==3)
local poor=row(57)
poor.item={quality=0}
assert(S.DisplayQuality(poor)==0)
local tip=button(58)
tip.entry.world={minLevel=60}
function UnitLevel()return 52 end
S.ShowItemTip(tip,tip.entry)
assert(t.native==58 and table.concat(t.lines):find("60 级"))
S.RefreshItemTip(tip,nil)
assert(not t.shown)
print("PASS: scenario native item tooltip, quality, delayed data and stale UI guards")
