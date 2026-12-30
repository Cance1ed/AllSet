local G, S = AllSetCore, AllSetCore.Scenarios
local classID={WARRIOR=1,PALADIN=2,HUNTER=3,ROGUE=4,PRIEST=5,SHAMAN=7,MAGE=8,WARLOCK=9,DRUID=11}
local function classOK(data,ctx)
    local id=classID[ctx.class]
    if data and data.classMask and data.classMask>0 and id then
        return math.floor(data.classMask / 2^(id-1)) % 2 == 1
    end
    return true
end

function S.TagLabel(tags)
    local labels={}
    for k,v in pairs(tags) do
        local tag=type(k)=="number" and v or k
        local text=S.Tags[tag] or S.Resistances and S.Resistances[tag] and S.Resistances[tag].name
        if text then labels[#labels+1]=text end
    end
    table.sort(labels)
    return table.concat(labels," · ")
end

-- Count actual slots, independent of the search field, page or number of
-- alternatives in the list. Two rings/trinkets need two separate instances.
function S.SlotCoverage(inv,resistance)
    local sets,seen={},{}
    local function add(tag,slot,id,copies,group)
        if slot==12 or slot==14 then slot=slot-1 end
        local cap=(slot==11 or slot==13) and 2 or 1
        local set=sets[tag]
        if not set then set={have=0,total=0,slots={}}; sets[tag]=set end
        local s=set.slots[slot]
        if not s then s={items={},ids={},have=0,total=0}; set.slots[slot]=s end
        local was=s.total
        local key=group or id
        if not s.ids[key] then
            s.ids[key]=true
            s.total=math.min(cap,s.total+1)
        end
        for _,piece in ipairs(copies or {}) do
            local guid=group or piece.unique or piece.guid or piece
            if not s.items[guid] and s.have<cap then
                s.items[guid]=true; s.have=s.have+1; set.have=set.have+1
            end
        end
        s.total=math.max(s.total,s.have)
        set.total=set.total+s.total-was
    end
    if resistance then
        S.VisitResistances(inv,nil,function(id,data,item)
            if not data.pending and classOK(data.metadata or inv.world and inv.world[id],inv.ctx) then
                add(data.tags[1],data.slot,id,item and {item},data.metadata and data.metadata.rewardGroup)
            end
        end)
        return sets
    end
    local function record(id,data)
        if seen[id] or not data or data.enchant or not data.tags then return end
        local world=inv.world and inv.world[id]
        if not classOK(data,inv.ctx) or not classOK(world,inv.ctx) then return end
        local copies=inv.owned[id]
        local item=copies and copies[1]
        local bis=inv.bis and inv.bis.items[id]
        local slot=data.slot or world and world.slot or bis and bis.slot
            or item and (item.slot or item.indices and G.inventorySlots[item.indices[1]])
        if not S.slotIndex[slot] then return end
        seen[id]=true
        for _,tag in ipairs(data.tags) do
            if tag=="mount" then add("mount",slot,id,copies); return end
        end
        for _,tag in ipairs(data.tags) do
            add(tag,slot,id,copies,data.uniqueGroup)
            if inv.ctx.tags[tag] then add("current",slot,id,copies,data.uniqueGroup) end
        end
    end
    for id,data in pairs(S.Catalog) do record(id,data) end
    for id,data in pairs(S.discovered or {}) do record(id,data) end
    for id,data in pairs(S.JournalEffects and S.JournalEffects() or {}) do record(id,data) end
    for id,items in pairs(inv.owned) do
        for _,item in ipairs(items) do record(id,item.data) end
    end
    return sets
end

local function contains(haystack,words)
    for _,word in ipairs(words) do
        if not haystack:find(word,1,true) then return false end
    end
    return true
end

local names={}
function S.ItemName(id)
    local cn=S.ChineseName and S.ChineseName(id)
    if cn then return cn end
    if not names[id] and C_Item.GetItemNameByID then names[id]=C_Item.GetItemNameByID(id) end
    return names[id] or ("#"..id)
end

-- Scan only local, already-cached client tips. Do not request the entire
-- item database from the game server, and never overwrite curated amounts.
local inspecting
function S.InspectWorld(world,done)
    if not world or inspecting or not C_Timer or not C_Item.IsItemDataCachedByID
        or not C_TooltipInfo or not C_TooltipInfo.GetItemByID then return end
    local cursor,count=nil,0
    S.discovered=S.discovered or {}
    inspecting=true
    local function batch()
        if not G.IsModuleEnabled("scenarios") then inspecting=nil; return end
        if InCombatLockdown() then return C_Timer.After(2,batch) end
        local inspected=0
        for i=1,150 do
            cursor=next(world,cursor)
            if not cursor then inspecting=nil; if done then done(count) end; return end
            local data=world[cursor]
            if S.slotIndex[data.slot] and (S.CacheResistance or not S.Catalog[cursor] and not S.discovered[cursor])
                and C_Item.IsItemDataCachedByID(cursor) then
                inspected=inspected+1
                local ok,tip=pcall(C_TooltipInfo.GetItemByID,cursor)
                if ok and tip and tip.lines then
                    if S.CacheResistance and S.CacheResistance(cursor,data,tip.lines) then count=count+1 end
                    local extra=not S.Catalog[cursor] and not S.discovered[cursor] and S.ReadConditional(tip.lines)
                    if extra then
                        extra.name,extra.slot,extra.classMask=data.name,data.slot,data.classMask
                        S.discovered[cursor]=extra
                        count=count+1
                    end
                end
                if inspected>=10 then break end
            end
        end
        C_Timer.After(0.03,batch)
    end
    C_Timer.After(0.1,batch)
end

function S.Source(row)
    local text=row.source
    if S.WorldSource and row.world then
        local extra=S.WorldSource(row.id)
        if extra and row.world.questID and text and text:find("#"..row.world.questID,1,true)
            and extra:find("#"..row.world.questID,1,true) then return extra end
        if extra and extra~="" and not (text and text:find(extra,1,true)) then
            text=text and (text.." · "..extra) or extra
        end
    end
    return text or (row.item and "已持有" or "获取途径待核实")
end

-- Avoid materializing a searchable string per world item until the first
-- search. Reuse it across keystrokes while this view is open.
local previous, flat
function S.ReleaseWorldRows()
    previous,flat=nil,nil
end
local function searchText(row)
    if not row.text then
        local data=row.world
        row.text=table.concat({row.name,data.english or "",row.id,row.piece,row.effect,data.effectEnglish or "",
            data.sourceEnglish or "",data.questName or "",
            data.questID and ("任务 "..data.questID) or ""}," "):lower()
    end
    return row.text
end
local function worldRows(world)
    if previous==world and flat then return flat end
    previous,flat=world,{}
    for id,data in pairs(world) do
        local name=data.name or data.english or ("#"..id)
        local piece=G.shortSlots[S.slotIndex[data.slot]] or "装备"
        flat[#flat+1]={id=id,name=name,piece=piece,slot=data.slot,status="待获取",world=data,
            effect=data.effect or "",tags="",priority=0}
    end
    table.sort(flat,function(a,b) return a.id<b.id end)
    return flat
end

-- Rows describe copies, not merely IDs. Two equal boots with different
-- enchants are two choices. Unowned records are guidance only.
local function sortRows(a,b)
    if a.priority~=b.priority then return a.priority>b.priority end
    if a.id~=b.id then return a.id<b.id end
    return tostring(a.item and a.item.guid)<tostring(b.item and b.item.guid)
end

local function rewardChoice(inv,data,item)
    local other=data and data.choiceWith and S.Catalog[data.choiceWith]
    if not other then return end
    local limit=data.uniqueGroup.."只能装备一件。"
    local note="与"..other.name.."为二选一奖励。"..limit
    if item then return nil,note end
    if inv.owned[data.choiceWith] and next(inv.owned[data.choiceWith]) then
        return "互斥","已持有"..other.name.."，任务奖励二选一。"..limit,true
    end
    local completed=C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if completed and completed(data.choiceQuest) then
        return "任务已交","任务已交，身上和背包均未找到奖励，请检查银行。"..note,true
    end
    return "二选一",note
end

function S.Guide(inv,focus,query,filter)
    local ctx, result, indexed=inv.ctx,{},{}
    local words={}
    for word in (query or ""):lower():gmatch("%S+") do words[#words+1]=word end
    local bis=inv.bis and inv.bis.items or {}
    local goal=filter=="goal"
    local active=S.MatchTags(inv.ctx,focus)
    local function add(id,data,item)
        local info=bis[id]
        local world=inv.world and inv.world[id]
        if filter=="world" and not world then return end
        if filter=="all" and not data then return end
        if filter=="missing" and item then return end
        if filter=="owned" and not item or filter=="raid" and not (info and info.raid)
            or filter=="bis" and not (info and info.rank) then return end
        local relevant=not focus and data and S.Matches(data,ctx.tags)
        if focus and data then
            for _,tag in ipairs(data.tags or {}) do if tag==focus then relevant=true end end
        end
        if filter=="match" and not relevant then return end
        if (filter=="match" or goal or filter=="missing") and (not classOK(data,ctx)
            or not (data and data.metadata) and not classOK(world,ctx)) then return end
        local choice,choiceNote,unavailable=rewardChoice(inv,data,item)
        if unavailable and (goal or filter=="missing") then return end
        local effectScore=S.EffectScore(data,ctx,active)
        if goal and (not relevant or effectScore<=0) then return end
        local cn=data and data.metadata and not item and data.name
            or not (data and data.enchant) and S.ChineseName and S.ChineseName(id,item and item.name)
        local name=cn or item and not (data and data.enchant) and item.name
            or world and world.name and not world.name:find("^物品 #") and world.name
            or data and not data.unknownName and data.name or S.ItemName(id)
        if data and data.name and name=="#"..id then name=data.name end
        if data and data.enchant then name=data.name end
        if world and not cn and world.name and world.name:find("中文名待核",1,true) and not (data and (data.enchant or data.metadata)) then
            name=world.name
        end
        local slot=item and (item.slot or G.inventorySlots[item.indices[1]]) or data and data.slot or info and info.slot
        local piece=G.shortSlots[S.slotIndex[slot]] or "装备"
        if goal and not data.enchant then
            local loc,kind,subclass
            if C_Item.GetItemInfoInstant and not item then
                local _,_,_,raw,_,c,s=C_Item.GetItemInfoInstant(id)
                loc,kind,subclass=raw and raw:gsub("^INVTYPE_",""),c,s
            end
            local stats=item or {classID=kind or world and world.class,subClassID=subclass or world and world.subclass,
                loc=loc,twoHand=loc=="2HWEAPON" or world and world.invType==17}
            if not G.IsItemEligibleForSlot(stats,S.slotIndex[slot],60,ctx.class,false,ctx.spec) then return end
        end
        local effect=data and data.effect or world and world.effect or ""
        if item and item.enhancement and item.enhancement~=data and item.enhancement.kind=="mount" and data and data.kind=="mount" then
            effect=effect.." · "..item.enhancement.name.." +"..item.enhancement.value.."%"
        end
        local source=S.DisplaySource and S.DisplaySource(id,info,data) or info and info.source or data and data.source
        local tags=data and S.TagLabel(data.tags or {}) or ""
        if words[1] then
            local text=table.concat({name,tostring(id),piece,tags,effect,source or "",
                item and item.tooltip or "",item and item.name or "",world and world.english or "",
                info and info.sourceEnglish or "",data and (data.sourceEnglish or data.source) or "",data and data.effectEnglish or "",
                world and world.effectEnglish or "",
                world and world.sourceEnglish or "",world and world.questName or "",
                data and data.name or "",world and world.questID and ("任务 "..world.questID) or ""}," "):lower()
            if not contains(text,words) then return end
        end
        local status=item and (item.slot and "已穿戴" or "在背包") or (data and data.enchant and "缺附魔" or "待获取")
        local note
        local minimum=data and data.minLevel or world and world.minLevel
        if minimum and minimum>UnitLevel("player") then
            note="需要达到 "..minimum.." 级"
        end
        if data and data.enchant then
            note="需要 "..piece.." 附魔 #"..data.enchant.."，请找附魔师或使用对应强化物品"
        elseif item and not item.slot then
            local ok,why=S.Eligible(item,slot,ctx)
            if not ok then note=why
            elseif item.bindRisk then note="可能绑定，请先手动穿戴确认" end
        end
        if data and data.manual then
            local hint=data.spell==1314065 and "与可叠加骑速总和取高"
                or data.setId==2130 and "东西瘟疫之地任意两件生效，第三件不再提速"
                or "需手动核实生效条件"
            note=(note and note.." · " or "")..hint
        end
        if choiceNote then note=choiceNote..(note and (" "..note) or "") end
        local priority=(relevant and 1000 or 0)+(item and 500 or 0)+(info and info.rank and 100/info.rank or 0)
        if item then priority=priority+math.min(99,S.Score(item,slot,ctx)/10) end
        if data and data.kind=="resistance" then
            priority=(item and 10000 or 0)+(data.value or 0)
            if data.pending then
                status,note="待核实","实物资料不完整，暂不参与换装。"
            elseif not item and not source and not (world and S.WorldSource and S.WorldSource(id)) then
                status,unavailable,priority="来源待核",true,priority-1000
            end
        end
        if goal then
            priority=effectScore+(not active.mount and info and info.rank and 12/math.max(1,info.rank) or 0)
            if not active.mount then effect=("%.1f 特攻分 · "):format(effectScore)..effect end
        end
        result[#result+1]={id=id,item=item,name=name,slot=slot,piece=piece,status=choice or status,note=note,unavailable=unavailable,
            source=source, world=world, effect=effect,tags=tags,data=data,
            priority=priority,rank=info and info.rank,raid=info and info.raid}
    end
    local function emit(id,data)
        indexed[id]=true
        local copies=inv.owned[id]
        if data and data.enchant then
            copies={}
            for _,item in pairs(inv.byGuid) do
                if item.enchant==data.enchant then copies[#copies+1]=item end
            end
        end
        if copies and next(copies) then
            for _,item in ipairs(copies) do add(id,data or item.data,item) end
        else add(id,data) end
    end
    if S.Resistances and S.Resistances[focus] then
        S.VisitResistances(inv,focus,add)
        table.sort(result,sortRows)
        return result
    end
    for id,data in pairs(S.Catalog) do emit(id,data) end
    for id,data in pairs(S.discovered or {}) do if not indexed[id] then emit(id,data) end end
    if S.JournalEffects then
        for id,data in pairs(S.JournalEffects() or {}) do if not indexed[id] then emit(id,data) end end
    end
    for id in pairs(bis) do if not indexed[id] then emit(id) end end
    for id,copies in pairs(inv.owned) do
        if not indexed[id] then
            indexed[id]=true
            for _,item in ipairs(copies) do
                if filter=="world" or not item.enhancement then add(id,item.data,item) end
            end
        end
    end
    table.sort(result,sortRows)
    if goal then
        local kept,used,groups={},{},{}
        for _,row in ipairs(result) do
            local slot=row.slot
            if slot==12 or slot==14 then slot=slot-1 end
            local capacity=(slot==11 or slot==13) and 2 or 1
            local group=row.data.uniqueGroup
            if (used[slot] or 0)<capacity and not groups[group] then
                if group then groups[group]=true end
                used[slot]=(used[slot] or 0)+1
                kept[#kept+1]=row
            end
        end
        return kept
    end
    if filter=="world" and inv.world then
        for _,row in ipairs(worldRows(inv.world)) do
            if not indexed[row.id] and (not words[1] or contains(searchText(row),words)) then result[#result+1]=row end
        end
    end
    return result
end
