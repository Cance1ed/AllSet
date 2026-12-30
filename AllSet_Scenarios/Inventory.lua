local G, S = AllSetCore, AllSetCore.Scenarios
local function trimColors(text)
    return text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
end

-- Generic item stats can already contain the conditional amount. Compare
-- separate static lines and never turn "chance on hit" into permanent AP.
local families={
    undead={"亡灵","不死生物","undead"},beast={"野兽","beast"},dragonkin={"龙类","dragonkin"},
    demon={"恶魔","demon"},mechanical={"机械","mechanical"},humanoid={"人型生物","人形生物","humanoid"},
    giant={"巨人","giant"},elemental={"元素生物","elemental"},
}
local exclude={"套装","使用","触发","可能","几率","持续","击中时","命中时","爆击时","每次","叠加",
    "chance","use:"," sec","stack","proc","set:","on hit","after "," for ","%"}
local function has(text,words)
    for _,word in ipairs(words) do if text:find(word,1,true) then return true end end
end
function S.ReadConditional(lines)
    local base,found={},nil
    for i=2,#lines do
        local text=trimColors(lines[i].leftText or ""):lower()
        local kind=has(text,{"攻击强度","攻强","attack power"}) and "attack"
            or has(text,{"法术伤害","法术强度","魔法伤害","spell damage","magical spells"}) and "spell"
        if kind and not has(text,exclude) and not text:find("%d+.-%d+%D+%d+") then
            local number=tonumber(text:match("(%d+)"))
            local tags={}
            for tag,words in pairs(families) do if has(text,words) then tags[#tags+1]=tag end end
            if number and #tags>0 then
                if found then found.manual=true
                else
                    found={value=number,tags=tags,kind=kind,effect=trimColors(lines[i].leftText),
                        manual=#tags>1 or text:find("%d+%D+%d+")~=nil}
                end
            elseif number then base[kind]=number end
        end
    end
    if found then found.base=base[found.kind] end
    return found
end

-- A location tooltip describes the actual copy, including random suffixes
-- and its permanent enchant. Fall back to the full link, never a bare ID.
local function getTip(fn,...)
    if not fn then return end
    local ok,tip=pcall(fn,...)
    if ok and tip and tip.lines then return tip end
end
local function copyTip(item)
    local api=C_TooltipInfo
    if not api then return end
    local tip
    if item.slot then tip=getTip(api.GetInventoryItem,"player",item.slot)
    else tip=getTip(api.GetBagItem,item.bag,item.index) end
    if tip and #tip.lines>1 then return tip end
    return getTip(api.GetHyperlink,item.link) or tip
end

-- Never infer a set just from an item's name. A missing threshold is unknown,
-- not evidence that it is safe to remove another piece.
local function tooltip(item, setID)
    local tip = copyTip(item)
    local conditional=S.ReadConditional(tip and tip.lines or {})
    if conditional then
        local stat=conditional.kind=="attack" and "ATTACK_POWER" or "SPELL_POWER"
        local total=item.stats[stat] or 0
        if total==(conditional.base or 0)+conditional.value then
            item.stats[stat]=conditional.base or 0
        elseif total~=0 and total~=conditional.base then
            item.uncertainBonus=true
        end
        item.conditional=conditional
    end
    local set = (S.Sets and S.Sets[item.id]) or S.ItemSet(item.id)
    local name, bonuses, lines = nil, {}, {}
    if setID == 0 then setID = nil end
    for _, line in ipairs(tip and tip.lines or {}) do
        local text = trimColors(line.leftText or "")
        if S.ReadResistLine then S.ReadResistLine(item,line) end
        lines[#lines+1] = text
        local title = text:match("^%s*(.-)%s*%(%s*%d+%s*/%s*%d+%s*%)%s*$")
        if title and title ~= "" then name = title end
        local n, effect = text:match("^%s*%((%d+)%)%s*(.+)")
        if n and (effect:find("套装") or effect:find("Set:")) then
            bonuses[tonumber(n)] = effect
        end
        if has(text:lower(),{"命中等级","命中率","命中提高","命中目标","命中的几率","hit chance","hit rating"}) then
            if not n and not text:find("套装") and item.hit == 0 then item.uncertainHit = true end
        end
        local color = line.leftColor
        if color and color.r and color.r > 0.85 and color.g < 0.25 and
            (text:find("需要") or text:find("职业") or text:find("Requires") or text:find("Classes:")) then
            item.unmet = text
        end
    end
    item.tooltip, item.noTip = table.concat(lines," "), #lines < 2
    if set or name or setID or next(bonuses) then
        item.set = {id=(set and set.id) or setID or name or ("?"..item.id),
            name=(set and set.name) or name or ("套装 #"..tostring(setID or item.id)),
            bonuses=bonuses}
        for n, desc in pairs(set and set.bonuses or {}) do bonuses[n] = bonuses[n] or desc end
    end
end

local function describe(link, ctx, bag, index, slot)
    local id, _, _, invType, icon, class, sub = C_Item.GetItemInfoInstant(link)
    local loc = invType and invType:gsub("^INVTYPE_", "")
    local indices = G.locations[loc]
    if not id or not invType then return nil,true end
    if not indices then return end
    local name, _, quality, level, req, _, _, _, _, _, _, _, _, bind, _, setID = C_Item.GetItemInfo(link)
    local location = slot and ItemLocation:CreateFromEquipmentSlot(slot) or ItemLocation:CreateFromBagAndSlot(bag,index)
    local guid = location and C_Item.GetItemGUID(location)
    local raw = C_Item.GetItemStats(link)
    -- The carrot's fixed mount effect needs no combat-stat table. Still
    -- require a loaded, identified trinket and all normal equip/bind checks.
    if not raw and id==11122 and loc=="TRINKET" and name and guid and req and bind and ctx.tags.mount then
        raw={}
    end
    local stats = G.NormalizeStats(raw) or {}
    local hit = (stats.HIT_RATING or 0)
    if ctx.mode == "spell" then hit = hit + (stats.HIT_SPELL_RATING or stats.SPELL_HIT_RATING or 0)
    elseif ctx.mode == "ranged" then hit = hit + (stats.HIT_RANGED_RATING or 0)
    else hit = hit + (stats.HIT_MELEE_RATING or 0) end
    local item = {id=id, name=S.ChineseName and S.ChineseName(id,name) or name or ("#"..id), link=link, guid=guid, slot=slot, indices=indices,
        icon=icon, loc=loc, classID=class, subClassID=sub, twoHand=loc=="2HWEAPON",
        offWeapon=loc=="WEAPON" or loc=="WEAPONOFFHAND", reqLevel=req or 0, ilvl=level or 0,
        stats=stats, hit=hit, quality=quality or 0, bag=bag, index=index, incomplete=not name or not guid or not raw}
    if not slot and bind ~= 0 then
        item.bindRisk = not (C_Item.IsBound and C_Item.IsBound(location))
    end
    local unique = C_Item.GetItemUniquenessByID or C_Item.GetItemUniqueness
    local groupName = S.Catalog[id] and S.Catalog[id].uniqueGroup
    if groupName then
        -- The client may only report per-item uniqueness before both tips are cached.
        item.unique = "group:"..groupName
    elseif unique then
        local only, category, limit, group = unique(id)
        if category and (limit or 1) == 1 then item.unique = "c"..tostring(group or category)
        elseif only then item.unique = "i"..id end
    end
    tooltip(item, setID)
    item.enchant = tonumber(link:match("item:%d+:(%d+)")) or 0
    item.data = S.Catalog[id] or item.conditional
    if not item.data and S.discovered then item.data=S.discovered[id] end
    if not item.data and S.JournalEffects then
        local journal=S.JournalEffects()
        item.data=journal and journal[id]
    end
    item.enhancement = S.enchants[item.enchant]
    if not item.data then item.data = item.enhancement end
    if not item.data and item.tooltip then
        local tags={}
        for key, label in pairs(S.Tags) do
            if item.tooltip:find(label,1,true) then tags[#tags+1]=key end
        end
        if next(tags) then
            item.data={tags=tags,manual=true,effect="物品提示含相关词条，需核对生效条件"}
        end
    end
    return item
end

function S.Scan(ctx, load, bagIDs)
    local bis = S.ReadBiS(ctx.key,ctx.class,load)
    local inv = {worn={}, bags={}, owned={}, byGuid={}, bis=bis, ctx=ctx}
    -- Let the visible resistance page coalesce outstanding item requests.
    -- Background swaps must never start a second bag scan or request.
    local function pending(id)
        if bagIDs or not S.ReadResistLine or (issecretvalue and issecretvalue(id)) or not id then return end
        inv.pendingResistanceIDs=inv.pendingResistanceIDs or {}
        inv.pendingResistanceIDs[id]=true
    end
    if not S.enchants then
        S.enchants = {}
        for _, data in pairs(S.Catalog) do
            if data.enchant then S.enchants[data.enchant] = data end
        end
    end
    local function add(item)
        if item.incomplete or item.noTip then pending(item.id) end
        if item.guid then inv.byGuid[item.guid] = item end
        inv.owned[item.id] = inv.owned[item.id] or {}
        table.insert(inv.owned[item.id],item)
        item.bis = bis and bis.items[item.id]
    end
    for _, slot in ipairs(G.inventorySlots) do
        local link = GetInventoryItemLink("player",slot)
        if link then
            local item = describe(link,ctx,nil,nil,slot)
            if item then inv.worn[slot] = item; add(item)
            else inv.incomplete = true;pending(tonumber(link:match("item:(%d+)"))) end
        elseif not bagIDs and S.ReadResistLine and GetInventoryItemID then
            pending(GetInventoryItemID("player",slot))
        end
    end
    local readID=bagIDs and C_Container.GetContainerItemID
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for n = 1, C_Container.GetContainerNumSlots(bag) do
            -- Avoid allocating a full info table for unrelated bag items.
            -- Keep the original check for unknown IDs and older clients.
            local id=readID and readID(bag,n)
            local wanted=not readID or (issecretvalue and issecretvalue(id)) or not id or bagIDs[id]
            local info = wanted and C_Container.GetContainerItemInfo(bag,n)
            -- Keep every copy of a candidate. Exact GUID matching and lock,
            -- enchant and binding checks still run immediately before moving.
            if info and (not bagIDs or (issecretvalue and issecretvalue(info.itemID))
                or not info.itemID or bagIDs[info.itemID]) then
                local link=info.hyperlink or (C_Container.GetContainerItemLink and C_Container.GetContainerItemLink(bag,n))
                local item,cold
                if link then item,cold=describe(link,ctx,bag,n) end
                if item then
                    item.locked = info.isLocked
                    inv.bags[#inv.bags+1] = item
                    add(item)
                elseif not link or cold then
                    pending(info.itemID or link and tonumber(link:match("item:(%d+)")))
                end
            end
        end
    end
    return inv
end

function S.Eligible(item,slot,ctx,otherGroup)
    if item.empty then return true end
    if item.incomplete or item.locked then return false,"物品锁定或资料未载入" end
    if item.unmet then return false,item.unmet end
    if item.data and item.data.classMask and item.data.classMask>0 then
        local _,_,class=UnitClass("player")
        if class and math.floor(item.data.classMask/2^(class-1))%2==0 then return false,"当前职业不能使用" end
    end
    if item.reqLevel > UnitLevel("player") then return false,"需要等级 "..item.reqLevel end
    local index = S.slotIndex[slot]
    for _, i in ipairs(item.indices) do
        if i == index and G.IsItemEligibleForSlot(item,i,UnitLevel("player"),ctx.class,false,ctx.spec) then return true end
        -- The other talent may use a shield or a different weapon setup.
        -- The actual equip path checks the newly active spec again.
        if otherGroup and i==index then
            for _,spec in pairs(G.GEAR_SPEC_BY_KEY or {}) do
                if spec.class==ctx.class and G.IsItemEligibleForSlot(item,i,UnitLevel("player"),ctx.class,false,spec) then return true end
            end
        end
    end
    return false,"部位、职业或武器类型不符"
end

function S.Score(item,slot,ctx)
    if not item or item.empty then return 0 end
    item.scores = item.scores or {}
    if not item.scores[slot] then
        local score = G.ScoreItemForSlot(item,ctx.spec,S.slotIndex[slot]) or 0
        local rank = item.bis and item.bis.rank
        item.scores[slot] = score + (rank and 12 / math.max(1,rank) or 0)
    end
    return item.scores[slot]
end
