-- Manual profiles only. A boss references an incoming damage school, never
-- a trigger, a resistance cap or a guarantee that a mechanic can be resisted.
local G,S=AllSetCore,AllSetCore.Scenarios
S.ResistOrder={"resFire","resFrost","resNature","resShadow","resArcane"}
S.Resistances={
    resFire={name="火焰抗性",short="火抗",stat="FIRE_RESISTANCE",code=51,school=2,scenes={
        {"奥妮克希亚的巢穴","奥妮克希亚","正面吐息和空中火球"},
        {"海加尔峰","迷时军团","目标身上的持续火焰伤害"},
        {"斯坦索姆","档案管理员加尔福特","炎爆术和火焰新星"}}},
    resFrost={name="冰霜抗性",short="冰抗",stat="FROST_RESISTANCE",code=52,school=4,scenes={
        {"深穴","寒嚎","冰霜重击和暴风雪"},
        {"通灵学院","莱斯·霜语","群体寒冰箭和冰霜新星"},
        {"斯坦索姆","苍白的玛勒基","寒冰箭和冰墓"}}},
    resNature={name="自然抗性",short="自然抗",stat="NATURE_RESISTANCE",code=55,school=3,scenes={
        {"海加尔峰","班达拉尔","自然伤害和落雷"},
        {"海加尔峰","荆棘议会","飓风和毒伤，注意自然抗性削减"},
        {"玛拉顿","诺克赛恩","群体毒液伤害"}}},
    resShadow={name="暗影抗性",short="暗抗",stat="SHADOW_RESISTANCE",code=54,school=5,scenes={
        {"海加尔峰","深渊者加拉里斯","投射物落点的暗影伤害"},
        {"海加尔峰","卡斯里斯","诅咒和群体暗影伤害"},
        {"斯坦索姆","瑞文戴尔男爵","暗影箭和邪恶光环"}}},
    resArcane={name="奥术抗性",short="奥抗",stat="ARCANE_RESISTANCE",code=56,school=6,scenes={
        {"海加尔峰","荆棘议会","月火术，注意奥术抗性削减"},
        {"黑石深渊","破坏者奥科索尔","奥术箭和奥爆术"},
        {"通灵学院","黑暗院长加丁","奥术飞弹"}}},
}

-- A few independent leads also work with no optional journal installed.
-- No guessed values. The actual equipped/bag copy always takes precedence.
local leads={
    [16309]={"龙火护符",2,"奥妮克希亚入门任务","resFire"},
    [22268]={"龙人能量徽章",13,"黑石塔上层 · 达基萨斯将军","resFire"},
    [12929]={"灰烬之怒",2,"黑石塔上层 · 烈焰卫士艾博希尔","resFire"},
    [17078]={"萨菲隆斗篷",15,"奥妮克希亚的巢穴 · 奥妮克希亚","resFrost","resArcane"},
    [12968]={"霜纹斗蓬",15,"黑石塔上层 · 比斯巨兽","resFrost"},
    [22340]={"迅捷坠饰",2,"黑石塔上层 · 瓦塔拉克公爵","resFrost"},
    [13213]={"烟网蜘蛛的眼球",13,"黑石塔下层 · 烟网蛛后","resNature"},
    [18328]={"影木披风",15,"厄运之槌东区 · 奥兹恩","resNature"},
    [17739]={"丛林守护者披风",15,"玛拉顿 · 被诅咒的塞雷布拉斯","resNature"},
    [18760]={"妖术指环",11,"通灵学院 · 死亡骑士达克雷尔","resShadow"},
    [18734]={"暗月披风",15,"斯坦索姆 · 苍白的玛勒基","resShadow"},
    [22339]={"巫师符文指环",11,"黑石塔上层 · 瓦塔拉克公爵","resArcane"},
    [12967]={"血月披风",15,"黑石塔上层 · 比斯巨兽","resArcane"},
}
local aliases={["所有抗性"]="all",["全抗性"]="all",["全部抗性"]="all",["所有魔法抗性"]="all",
    ["all resistances"]="all",["all resistance"]="all",["resist all"]="all"}
for tag,school in pairs(S.Resistances) do
    aliases[school.name]=tag
    aliases[school.stat:lower():gsub("_"," ")]=tag
end

-- Only standalone stat lines. Set thresholds, procs and use effects are not
-- permanent stats. Do not add a tooltip value a second time to the stat API.
function S.ReadResistLine(item,line)
    if not (line:find("抗性",1,true) or line:find("[Rr]esist")) then return end
    local s=line:lower():gsub("^%s+",""):gsub("%s+$","")
    local n,key=s:match("^%+(%d+)%s*(.-)$")
    if not n then key,n=s:match("^(.-)%s*%+(%d+)$") end
    local tag=aliases[key]
    if tag then
        local t=item.resistLines or {}
        t[tag]=(t[tag] or 0)+tonumber(n)
        item.resistLines=t
    end
end
function S.ResistValue(item,tag)
    local school=S.Resistances[tag]
    if not item or not school or item.empty then return 0 end
    local stats=item.stats or {}
    local v=stats[school.stat] or stats["RESISTANCE"..school.school.."_NAME"]
    local lines=item.resistLines
    return v or (lines and (lines[tag] or 0)+(lines.all or 0)) or 0
end

-- Equipment-only amounts. Buffs and set bonuses remain outside these totals.
function S.MeasureResistance(inv,plan,tag)
    local before,after=0,0
    for _,slot in ipairs(G.inventorySlots) do
        local old=inv.worn[slot]
        before=before+S.ResistValue(old,tag)
        after=after+S.ResistValue(plan.changes[slot] or old,tag)
    end
    plan.resistance,plan.beforeResist,plan.afterResist=tag,before,after
    plan.gain=after-before
    if plan.gain<0 then
        table.insert(plan.warnings,("%s将下降 %d 点，请确认。"):format(S.Resistances[tag].name,-plan.gain))
    end
end

local cached={}
function S.CacheResistance(id,data,lines)
    if cached[id] then return end
    local rec={slot=data.slot}
    for _,line in ipairs(lines) do
        S.ReadResistLine(rec,(line.leftText or ""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""))
    end
    if rec.resistLines then cached[id]=rec;return true end
end

-- Return one record per owned instance and per missing item ID per school.
function S.VisitResistances(inv,focus,visit)
    local function add(id,slot,tag,value,item,source,name)
        if focus and focus~=tag or not S.slotIndex[slot] then return end
        local school=S.Resistances[tag]
        local data={kind="resistance",tags={tag},slot=slot,name=name,source=source,value=value,
            effect=school.name..(value and (" +"..value) or " · 数值见物品提示")}
        visit(id,data,item)
    end
    for id,copies in pairs(inv.owned) do
        for _,it in ipairs(copies) do
            local slot=it.slot or it.indices and G.inventorySlots[it.indices[1]]
            for _,tag in ipairs(S.ResistOrder) do
                local value=S.ResistValue(it,tag)
                if value>0 then add(id,slot,tag,value,it) end
            end
        end
    end
    local seen={}
    local function lead(id,slot,tag,source,name)
        if inv.owned[id] or focus and focus~=tag then return end
        local key=id..tag
        if seen[key] then return end
        seen[key]=true
        local value=S.ResistValue(cached[id],tag)
        add(id,slot,tag,value>0 and value or nil,nil,source,name)
    end
    for id,r in pairs(leads) do
        for i=4,#r do lead(id,r[2],r[i],r[3],r[1]) end
    end
    for id,row in pairs(S.JournalResistances()) do
        for _,tag in ipairs(row.tags) do lead(id,row.slot,tag,row.source) end
    end
    for id,it in pairs(cached) do
        for _,tag in ipairs(S.ResistOrder) do
            if S.ResistValue(it,tag)>0 then lead(id,it.slot,tag) end
        end
    end
end
