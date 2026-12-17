-- Percentage points of normal running speed. Regional equipment, applied
-- enchants, unique auras and threshold bonuses are intentionally separate.
local G,S=AllSetCore,AllSetCore.Scenarios
local enhancements={[464]=7969,[930]=273543}
local function region(data)
    if data and data.kind=="mount" and data.all then
        for _,tag in ipairs(data.tags) do if tag~="mount" then return tag end end
    end
end
local function effects(item)
    local base=item.data or (S.Catalog and S.Catalog[item.id])
    local extra=item.enhancement or (S.Catalog and S.Catalog[enhancements[item.enchant]])
    if base==extra then base=nil end
    return base,extra
end
local function include(r,d,tags,id)
    if not d or d.kind~="mount" or not S.Matches(d,tags) then return end
    if d.setId==2130 then
        if id and not r.set[id] then
            r.set[id]=true
            r.pieces=r.pieces+1
        end
    elseif d.spell==1314065 or d.manual and d.value==5 then
        r.exclusive=5
    elseif d.value and not d.manual then
        local effect=d.spell or d.enchant or d
        if not r.seen[effect] then
            r.seen[effect]=true
            r.stack=r.stack+d.value
        end
    end
end
function S.RidingStats(worn,tags,justice,gift)
    local r={stack=0,exclusive=0,seen={},pieces=0,set={}}
    for _,item in pairs(worn) do
        if not item.empty then
            local base,extra=effects(item)
            include(r,base,tags,item.id)
            include(r,extra,tags)
        end
    end
    if r.pieces>=2 then r.stack=r.stack+5 end
    r.bonus=math.max(r.stack,r.exclusive,justice or 0)+(gift and 10 or 0)
    return r
end
function S.RideCandidate(item,tags)
    local a,b=effects(item)
    local function usable(d)
        return d and d.kind=="mount" and (not d.manual or d.spell==1314065 or d.setId==2130) and S.Matches(d,tags)
    end
    return usable(a) or usable(b)
end

function S.RideRollback(slot,before,tags)
    local tag=before and region(before.data)
    if not tag or tags[tag] and S.DB().regionalRide~=false then return false end
    local receipt=S.Originals()[slot]
    return receipt and receipt.before and before.guid and receipt.before.guid==before.guid
end

local function readable(x)
    if not (issecretvalue and issecretvalue(x)) then return x end
end

-- Cache the location, not the rank. A respec can keep the same config ID.
local justiceNodes={}
local function justiceRank()
    local api=C_Traits
    local config=C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
    if not config and C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        config=C_SpecializationInfo.GetCombatConfigIDForSpecGroup(S.Group())
    end
    if not config then return end
    if not justiceNodes[config] then
        local info=api.GetConfigInfo(config)
        for _,tree in ipairs(info and info.treeIDs or {}) do
            for _,id in ipairs(api.GetTreeNodes(tree) or {}) do
                local node=api.GetNodeInfo(config,id)
                for _,entryID in ipairs(node and node.entryIDs or {}) do
                    local entry=api.GetEntryInfo(config,entryID)
                    local def=entry and entry.definitionID and api.GetDefinitionInfo(entry.definitionID)
                    if def and def.spellID==26022 then justiceNodes[config]=id; break end
                end
                if justiceNodes[config] then break end
            end
            if justiceNodes[config] then break end
        end
    end
    local node=justiceNodes[config] and api.GetNodeInfo(config,justiceNodes[config])
    if node then return readable(node.activeRank) or readable(node.ranksPurchased) end
end

function S.RidingJustice(class)
    if class~="PALADIN" then return 0 end
    if C_Traits then
        local ok,rank=pcall(justiceRank)
        if ok and rank then return rank>=2 and 15 or rank==1 and 8 or 0 end
    end
    local known=IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown) or IsSpellKnown
    return known and readable(known(26022)) and 15 or 0
end

local function giftStatus()
    local read=C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not read then return nil,nil,true end
    local aura=read(1289654)
    if issecretvalue and issecretvalue(aura) then return nil,nil,true end
    if not aura then return false end
    local expires=readable(aura.expirationTime)
    if not expires or expires<=0 then return true end
    local remaining=expires-GetTime()
    if remaining>0 then return true,remaining end
    return false
end

function S.RideSpeed()
    local speed=GetUnitSpeed and readable(GetUnitSpeed("player"))
    if speed and speed>0 then return speed*100/7 end
end

-- Never infer the mount tier from the measured speed being checked.
-- Show the two standard ground mount predictions side by side.
function S.RideStatus(tags)
    local worn={}
    for _,slot in ipairs({8,10,11,12,13,14,15,16}) do
        local id=readable(GetInventoryItemID("player",slot))
        if id then
            local link=readable(GetInventoryItemLink("player",slot))
            worn[slot]={id=id,enchant=tonumber((link or ""):match("item:%d+:(%d+)"))}
        end
    end
    local justice=S.RidingJustice(select(2,UnitClass("player")))
    local gift,remaining,unknown=giftStatus()
    local r=S.RidingStats(worn,tags,justice,gift)
    r.gift,r.remaining,r.unknown,r.justice=gift,remaining,unknown,justice
    r.actual,r.fast,r.normal=S.RideSpeed(),200+r.bonus,160+r.bonus
    r.mismatch=not unknown and r.actual and math.min(math.abs(r.fast-r.actual),math.abs(r.normal-r.actual))>0.5
    local need={}
    if not r.seen[13587] then need[#need+1]="胡萝卜" end
    if not r.seen[9783] then need[#need+1]="马刺" end
    if not r.seen[13947] then need[#need+1]="骑术" end
    if tags.desert and not r.seen[1294646] then need[#need+1]="玫瑰"
    elseif tags.winter and not r.seen[1315778] then need[#need+1]="冬泉手套"
    elseif tags.plague and r.pieces<2 then need[#need+1]="骑手"..r.pieces.."/2" end
    local goal=9+(tags.desert and 7 or tags.winter and 6 or tags.plague and 5 or 0)
    r.missing=math.max(0,goal-math.max(r.stack,r.exclusive,justice))
    r.need=table.concat(need,"、")
    return r
end

-- Keep the riding fast path limited to the region, the saved gear and the
-- original instances. Never scan tooltips for every item on a zone change.
local regions={desert={274648},winter={284266},plague={284100,284101,284102}}
function S.RidingBagIDs(ids,tags)
    if S.DB().regionalRide==false then return end
    for tag,list in pairs(regions) do
        if tags[tag] then for _,id in ipairs(list) do ids[id]=true end end
    end
end

-- Only the pinned quest trinket can recover from a stale instance ID.
-- The count also catches a second copy whose link isn't available to Scan yet.
local function replacementCarrot(inv)
    local copies=inv.owned[11122]
    if not copies or #copies~=1 then return end
    local it=copies[1]
    if it.slot or not it.bag or not it.index or not it.guid or it.incomplete or it.locked
        or it.bindRisk or not C_Item.IsBound then return end
    local count=C_Item.GetItemCount or GetItemCount
    if count and readable(count(11122))~=1 then return end
    local loc=ItemLocation:CreateFromBagAndSlot(it.bag,it.index)
    if not loc or readable(C_Item.IsBound(loc))~=true then return end
    local account=C_Item.IsBoundToAccountUntilEquip and C_Item.IsBoundToAccountUntilEquip(loc)
    if (issecretvalue and issecretvalue(account)) or account then return end
    return it
end

-- Compare against the pre-ride slots, even when an overlay is already worn.
-- Return a transient equipment selection. The saved outfit stays untouched.
function S.RidingBinding(inv,outfit,allowRematch)
    local tags=S.MatchTags(inv.ctx,"mount")
    local original,current,choices,slots={},{},{},{}
    for slot,item in pairs(inv.worn) do original[slot]=item end
    for slot,receipt in pairs(S.Originals()) do
        original[slot]=receipt.empty and receipt or inv.byGuid[receipt.guid]
    end
    local function add(slot,item,pin)
        if not choices[slot] then choices[slot]={};slots[#slots+1]=slot end
        local key=item.id.."/"..(enhancements[item.enchant] or 0)
        local old=choices[slot][key]
        if not old or pin or not old.pin and item.slot then choices[slot][key]={item=item,pin=pin} end
    end
    local repin
    for slot,ref in pairs(outfit.items) do
        local item=inv.byGuid[ref.guid]
        if not item and allowRematch and ref.id==11122 and (slot==13 or slot==14) then
            local pins=S.RidingProfile().pins.mount
            if pins and ref.guid and pins[slot]==ref.guid then
                item=replacementCarrot(inv)
                if item then repin=slot end
            end
        end
        local tag=region(S.Catalog and S.Catalog[ref.id])
        if not tag or tags[tag] or item and S.RideCandidate(item,tags) then
            -- Keep a broken explicit choice visible to the normal safety checks.
            if not item or item.id~=ref.id or item.slot and item.slot~=slot or not S.RideCandidate(item,tags) then
                return outfit
            end
            add(slot,item,true)
        end
    end
    if S.DB().regionalRide~=false then
        local equipped={}
        for _,item in pairs(original) do if item.id then equipped[item.id]=true end end
        for tag,ids in pairs(regions) do
            if tags[tag] then
                for _,id in ipairs(ids) do
                    for _,item in ipairs(inv.owned[id] or {}) do
                        if not equipped[id] and item.guid and not item.bindRisk and not item.locked and not item.incomplete then
                            for _,index in ipairs(item.indices) do
                                local slot=G.inventorySlots[index]
                                if (not item.slot or item.slot==slot) and not (item.twoHand and original[17] and not original[17].empty)
                                    and S.Eligible(item,slot,inv.ctx) then
                                    add(slot,item,false)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(slots)
    local justice=S.RidingJustice(inv.ctx.class)
    local best={items={},bonus=S.RidingStats(original,tags,justice).bonus,count=0,extra=0}
    local used={}
    local function search(n,count,extra)
        local slot=slots[n]
        if not slot then
            local bonus=S.RidingStats(original,tags,justice).bonus
            if bonus<best.bonus or bonus==best.bonus and (count>best.count or count==best.count and extra>=best.extra) then return end
            local items={}
            for s,it in pairs(current) do items[s]={id=it.id,guid=it.guid} end
            best={items=items,bonus=bonus,count=count,extra=extra}
            return
        end
        local before=original[slot]
        search(n+1,count,extra)
        for _,choice in pairs(choices[slot]) do
            local it=choice.item
            if not used[it.id] and (not before or before.guid~=it.guid) then
                current[slot],original[slot],used[it.id]=it,it,true
                search(n+1,count+1,extra+(choice.pin and 0 or 1))
                current[slot],original[slot],used[it.id]=nil,before,nil
            end
        end
    end
    search(1,0,0)
    if repin and best.items[repin] then best.repin=repin end
    best.suppressed=best.count==0 and next(choices)~=nil
    return best
end
