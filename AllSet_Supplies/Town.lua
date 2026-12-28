local _,B=...
local G=AllSetCore
local T={waiting={}}
G.Town=T
if B then B.Town=T end
local groups={flask="合剂",food="食物",elixir="药剂",potion="药水",weapon="武器",oil="武器",
    stone="武器",healthPotion="药水",manaPotion="药水",engi="工程"}
local capitals={[1453]=true,[1454]=true,[1455]=true,[1456]=true,[1457]=true,[1458]=true}
local names={["铁炉堡"]=true,["暴风城"]=true,["奥格瑞玛"]=true,["雷霆崖"]=true,["幽暗城"]=true,["达纳苏斯"]=true,
    Ironforge=true,["Stormwind City"]=true,Orgrimmar=true,["Thunder Bluff"]=true,Undercity=true,Darnassus=true}
local ignored={}

-- Keep the existing per-character notification switches even without the
-- buff module. Legacy profiles are preserved, but never supply orders.
function T.Config()
    local db=AllSetDB or G.EnsurePrepDB()
    db.buffManager=db.buffManager or {}
    db.buffManager.town=db.buffManager.town or {enabled=false}
    return db.buffManager.town
end
function T.Enabled()
    local settings=AllSetDB and AllSetDB.buffManager
    return settings and settings.town and settings.town.enabled==true and G.IsModuleEnabled("supply") or false
end
function T.InCity()
    if IsInInstance and IsInInstance() then return false end
    local id=C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not (issecretvalue and issecretvalue(id)) and capitals[id] then return true end
    local getZone=GetRealZoneText or GetZoneText
    local zone=getZone and getZone()
    return not (issecretvalue and issecretvalue(zone)) and names[zone] or false
end
function T.Ignore(id)
    ignored[id]=not ignored[id] or nil
end
function T.ClearIgnored() ignored={} end

-- Project checked consumables out of the same aggregated rows as the cart.
-- The supply target excludes reagents and equipment, even for a shared ID.
-- A target of ten with three carried and two stored means take two, buy five.
function T.Snapshot(plan)
    local cfg=T.Config()
    local db=AllSetDB
    local spec=db.prepSpecKey or G.GetActivePrepSpecKey()
    local mode=db.supplySubMode or "raid"
    local result={name="已勾选的打本补给",byID={},mode=mode,spec=spec,low=0,orders=0,withdraw=0,merchants=0,
        key=db.activeRaidPackKey or (spec.."/"..(db.raidScene or "raid"))}
    T.waiting={}
    if not G.IsModuleEnabled("supply") then return result end
    plan=plan or G.BuildUnifiedShoppingList()
    local function add(line)
        local id=line.id
        local target=math.min(line.supplyQty,line.totalQty)
        local def=(G.RAID_CONSUMABLES and G.RAID_CONSUMABLES[id]) or (G.supplyByID and G.supplyByID[id]) or {}
        local item=G.GetPrepItemMeta(id)
        if item.ready==false then T.waiting[id]=true end
        local bag,storage=line.bagCount or 0,line.bankCount or 0
        local source=line.raidSupply and (line.levelSupply and "团本 / 练级" or "团本") or "练级"
        local take=cfg.storage~=false and math.min(math.max(0,target-bag),storage) or 0
        local rawGap=math.max(0,target-bag-take)
        local route=G.SupplyRoute(id,line)
        local muted=ignored[id]==true
        local low=not muted and bag<target
        local ready=item.ready~=false or (G.PREP_ITEM_NAMES and G.PREP_ITEM_NAMES[id]) or def.name
        local row={id=id,item=item,source=source,minimum=target,target=target,bag=bag,storage=storage,
            route=route,category=def.eng and "工程" or groups[def.cat] or "其他",
            low=low,ignored=muted,listed=line,take=low and take or 0,
            pending=not ready,shortage=low and rawGap or 0,
            buy=low and ready and route=="auction" and rawGap or 0,
            vendor=low and route=="vendor" and rawGap or 0}
        if low then
            result.low=result.low+1
            if row.buy>0 then result.orders=result.orders+1 end
            if row.take>0 then result.withdraw=result.withdraw+1 end
            if row.vendor>0 then result.merchants=result.merchants+1 end
        end
        result.byID[id]=row
        result[#result+1]=row
    end
    for _,line in ipairs(plan.rows) do
        if line.supplyQty and line.supplyQty>0 then add(line) end
    end
    table.sort(result,function(a,b)
        if a.low~=b.low then return a.low end
        if a.ignored~=b.ignored then return not a.ignored end
        if a.category~=b.category then return a.category<b.category end
        if a.item.name~=b.item.name then return a.item.name<b.item.name end
        return a.id<b.id
    end)
    return result
end

function T.Search(only)
    local rows=T.Snapshot(G.GetUnifiedPlan(true))
    local terms={}
    for _,r in ipairs(rows) do
        if (not only or only==r.id) and r.buy>0 then
            terms[r.item.name]={id=r.id,baseName=r.item.baseName,quantity=r.buy,exact=true,isGear=false}
        end
    end
    if not next(terms) then G.Toast("当前没有需要搜索的拍卖物品。","warn");return false end
    return G.RunAuctionatorSearch(terms)
end
