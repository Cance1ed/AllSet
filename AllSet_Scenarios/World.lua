-- Optional run-time provider. No database rows go into SavedVariables or the
-- addon package. Schema: https://github.com/foreverfraddons/forever-db#readme
local S = AllSetCore.Scenarios
local db, loc, index, reputation, questRewards
local empty = {}
-- InventoryType is not the character sheet slot number. For interchangeable
-- slots use the first one for display only. Actual gear goes through Eligible.
local slots = {1,2,3,4,5,6,7,8,9,10,11,13,16,17,18,15,16,20,19,5,16,17,17,0,18,18,20,18}
local ranks = {[0]="仇恨","敌对","冷淡","中立","友善","尊敬","崇敬","崇拜"}

local function request(name)
    local api = C_AddOns or empty
    if api.DoesAddOnExist and not api.DoesAddOnExist(name) then return end
    if api.GetAddOnEnableState and api.GetAddOnEnableState(name,UnitName and UnitName("player")) == 0 then return end
    local load = api.LoadAddOn or LoadAddOn
    if load then load(name) end
end

local function value(t,key)
    return t and t[key]
end

local function label(name)
    if S.SourceLabel then return S.SourceLabel(name) end
    return name
end

local function title(kind,id)
    local name = label(value(loc[kind],id))
    if name and name ~= "" then return name end
    local row = value(db[kind],id)
    if type(row)=="table" then return label(row[1]) end
end

local function effects(id)
    local names, first, aliases
    for _,effect in ipairs(value(db.ieff,id) or empty) do
        local spell = effect[1]
        local full = _G.ForeverDBFull
        local raw = (value(db.tspell,spell) or empty).n or (value(full and full.spell,spell) or empty).n
        local name = label(value(loc.spell,spell)) or label(raw)
        if raw and raw ~= name and not (aliases and aliases:find(raw,1,true)) then
            aliases = aliases and (aliases.." "..raw) or raw
        end
        if not name and spell and S.SourceLabel then name = "效果 #"..spell end
        first = first or spell
        if name and name ~= "" and not (names and names:find(name,1,true)) then
            names = names and (names.." · "..name) or name
        end
    end
    return names, first, aliases
end

-- Use the client's zhCN item label if available. Never infer a translation
-- from an item's display slot, model, English name or neighbouring ID.
local function chinese(name)
    return type(name)=="string" and name:find("[\228-\233][\128-\191][\128-\191]") and name
end
function S.ChineseName(id,actual)
    if GetLocale and GetLocale()~="zhCN" then return end
    if chinese(actual) then return actual end
    if C_Item and C_Item.IsItemDataCachedByID and C_Item.GetItemNameByID and C_Item.IsItemDataCachedByID(id) then
        local live=C_Item.GetItemNameByID(id)
        if chinese(live) then return live end
    end
    local languages=_G.ForeverDBLocale and _G.ForeverDBLocale.loc
    local localized=languages and languages.zhCN and languages.zhCN.item
    local catalog=S.Catalog and S.Catalog[id]
    return S.itemNames and S.itemNames[id] or chinese(localized and localized[id])
        or catalog and not catalog.unknownName and chinese(catalog.name) or nil
end

local function itemName(id)
    local cn=S.ChineseName(id)
    if cn then return cn end
    if GetLocale and GetLocale()=="zhCN" then return "物品 #"..id.."（中文名待核）" end
    local name = title("item",id)
    if name then return name end
    local known = S.Catalog and S.Catalog[id]
    if known and known.name and not known.unknownName then return known.name end
    if C_Item and C_Item.IsItemDataCachedByID and C_Item.GetItemNameByID
        and C_Item.IsItemDataCachedByID(id) then
        return C_Item.GetItemNameByID(id)
    end
end

-- Only the explicit world search may load these on-demand providers.
-- Passive calls (false) and source lookups never import data.
function S.WorldIndex(load)
    if load == false then return index end
    if InCombatLockdown and InCombatLockdown() then
        return index, "请脱战后再载入全服装备资料。"
    end
    if not _G.ForeverDB then pcall(request,"ForeverDB") end
    local data = _G.ForeverDB
    if not data or type(data.item) ~= "table" then return nil, "请安装并启用 ForeverDB，再同步资料。" end
    if data.meta and data.meta.schema and data.meta.schema ~= 1 then
        return nil, "ForeverDB 资料格式已变化，请更新 All Set。"
    end
    local lang = GetLocale and GetLocale() or "zhCN"
    if lang ~= "enUS" and lang ~= "enGB" and not _G.ForeverDBLocale then pcall(request,"ForeverDB_Locales") end
    local languages = _G.ForeverDBLocale and _G.ForeverDBLocale.loc
    local names = languages and languages[lang] or empty
    if index and db==data and loc==names then return index end
    db, loc, index, reputation, questRewards = data, names, {}, nil, nil
    -- No tooltip queries or per-item server requests. Some new Forever items
    -- have no English name or min level, but do have a localized name.
    for id,row in pairs(db.item) do
        local invType = row[7]
        if slots[invType] then
            local effect, spell, alias = effects(id)
            local questID = (value(db.rew,id) or empty)[1]
            local quest = value(db.quest,questID)
            index[id] = {
                id=id, name=itemName(id) or ("物品 #"..id), english=row[1],
                quality=row[2], minLevel=row[3], level=row[4], class=row[5], subclass=row[6],
                slot=slots[invType], invType=invType, icon=row[8], classMask=row[9],
                effect=effect, effectEnglish=alias, spell=spell, questID=questID,
                sourceEnglish=quest and quest[1], questName=questID and title("quest",questID),
            }
        end
    end
    return index
end

local function place(key)
    local area = value(db.ind,key)
    local name = area and label(value(loc.area,area[1]))
    if name then return "（"..name.."）" end
    local points = value(db.spm,key)
    local map,xy = next(points or empty)
    local zone = label(value(loc.uimap,map))
    if zone and xy and xy[1] and xy[2] then
        return ("（%s %.1f, %.1f）"):format(zone,xy[1]/10,xy[2]/10)
    end
    return ""
end

local function actor(kind,id)
    local key = (kind=="npc" and "c" or "o")..id
    return (title(kind,id) or ("#"..id))..place(key)
end

local function questName(id)
    local name = title("quest",id)
    return (name and (name.." ") or "").."#"..id
end

local function contains(list,id)
    for _,n in ipairs(list or empty) do if n==id then return true end end
end

local function questText(id,q)
    local rewards = value(db.qrw,q)
    local picks = rewards and rewards[3]
    local kind = picks and #picks>1 and contains(picks,id) and ("任务奖励（%d 选 1）"):format(#picks) or "任务奖励"
    local text = kind.." · "..questName(q)
    local flags = value(db.qflag,q) or ""
    if value(db.qgone,q) or flags:find("u") then return text.."（当前版本可能已移除）" end
    local quest, extra = value(db.quest,q), value(db.qx,q)
    if quest and quest[3] and quest[3]>0 then text = text.." · "..quest[3].." 级可接" end
    if flags:find("A") then text = text.." · 联盟" end
    if flags:find("H") then text = text.." · 部落" end
    if flags:find("e") then text = text.." · 活动限定" end
    local giver = (value(db.qg,q) or empty)[1]
    local area = extra and label(value(loc.area,extra[11]))
    if area then text = text.." · "..area end
    if giver then
        local kind,n = giver:match("^([co])(%d+)$")
        if n then text = text.." · 找"..actor(kind=="c" and "npc" or "obj",tonumber(n)) end
    end
    local pre = extra and (extra[3] or extra[4])
    if pre and pre[1] and pre[1]>0 then text = text.." · 前置 "..questName(pre[1])..(#pre>1 and " 等" or "") end
    return text
end

local function requirements(id,row,out)
    if not reputation then
        reputation = {}
        for faction, levels in pairs(db.repitem or empty) do
            for rank,ids in pairs(levels) do
                for _,item in ipairs(ids) do reputation[item]={faction,rank} end
            end
        end
    end
    local rep = reputation[id]
    local faction,rank = row[13],row[14]
    if (not faction or faction==0) and rep then faction,rank=rep[1],rep[2] end
    if faction and faction>0 then
        local name = label(value(loc.faction,faction)) or label(value(db.rfac,faction)) or ("#"..faction)
        out[#out+1] = "声望 · "..name.." "..(ranks[rank] or "")
    end
    if row[10] and row[10]>0 then
        local name = label(value(loc.skill,row[10])) or ("技能 #"..row[10])
        out[#out+1] = "需要 "..name.." "..(row[11] or "")
    end
end

local function drops(out,tableName,id,kind,label,exclude)
    local sources = value(db[tableName],id)
    if not sources or not sources[1] then return end
    local names = {}
    for i=1,#sources-1,2 do
        local n = sources[i]
        -- Some vendors are repeated as a zero-chance drop from the same NPC.
        if sources[i+1]>0 or not contains(exclude,n) then
            names[#names+1] = kind=="item" and (itemName(n) or ("#"..n)) or actor(kind,n)
            if #names == 2 then break end
        end
    end
    if #names>0 then out[#out+1] = label.." · "..table.concat(names,"、")..(#sources>4 and " 等" or "") end
end

local function recipes(out,id)
    for _,spell in ipairs(value(db.rmade,id) or empty) do
        local recipe = value(db.recipe,spell) or empty
        local skill = label(value(loc.skill,recipe.s))
        local pattern = recipe.i and recipe.i[1]
        local text = "制造 · "..(skill or label(value(loc.spell,spell)) or "配方").." #"..spell
        if recipe.l and recipe.l>0 then text=text.." · "..recipe.l.." 点可学" end
        if pattern then text=text.." · 图纸 "..(title("item",pattern) or ("#"..pattern)) end
        out[#out+1]=text
    end
end

local function quests(out,id)
    local refs = value(db.rew,id)
    if not refs then
        -- A few older reward entries only have a forward quest index.
        if not questRewards then
            questRewards = {}
            for q,rewards in pairs(db.qrw or empty) do
                for i=3,4 do
                    for _,item in ipairs(rewards[i] or empty) do
                        if index[item] and not value(db.rew,item) and not value(db.qgone,q) then
                            questRewards[item] = questRewards[item] or {}
                            table.insert(questRewards[item],q)
                        end
                    end
                end
            end
        end
        refs = questRewards[id]
    end
    if not refs then return end
    for i=1,math.min(2,#refs) do out[#out+1] = questText(id,refs[i]) end
end

function S.WorldSource(id)
    local item = index and index[id]
    if not item then return end
    if item.source ~= nil then return item.source or nil end
    local out = {}
    quests(out,id)
    recipes(out,id)
    requirements(id,db.item[id],out)
    local vendors = value(db.vend,id)
    if vendors and vendors[1] then
        local names = {}
        for i=1,math.min(2,#vendors) do names[i]=actor("npc",vendors[i]) end
        out[#out+1] = "商人 · "..table.concat(names,"、")..(#vendors>2 and " 等" or "")
    end
    drops(out,"drop",id,"npc","掉落",vendors)
    drops(out,"odrop",id,"obj","采集或开启")
    drops(out,"idrop",id,"item","开出自")
    item.source = out[1] and table.concat(out," / ") or false
    return item.source or nil
end
