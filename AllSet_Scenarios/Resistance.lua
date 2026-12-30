-- Manual profiles only. A boss references an incoming damage school, never
-- a trigger, a resistance cap or a guarantee that a mechanic can be resisted.
local G,S=AllSetCore,AllSetCore.Scenarios
S.ResistOrder={"resFire","resFrost","resNature","resShadow","resArcane"}
S.Resistances={
    resFire={name="火焰抗性",short="火抗",stat="FIRE_RESISTANCE",code=51,school=2,scenes={
        {"奥妮克希亚的巢穴","奥妮克希亚","火息术和空中火球",18435},
        {"海加尔峰","迷时军团","邪能薪火的持续与溅射伤害",1290729},
        {"斯坦索姆","档案管理员加尔福特","炎爆术和火焰新星",17274},
        {"海加尔峰","追踪者静风","火焰武装阶段的额外火焰伤害",1294270},
        {"深穴","翁布里诺斯","正面劈砍的分摊火焰伤害",1295687},
        {"黑石塔上层","烈焰卫士艾博希尔","火焰新星",16079},
        {"黑石塔上层","盖斯","正面火焰吐息",16390},
        {"黑石深渊","伊森迪奥斯","火焰风暴的地面持续伤害",13899},
        {"厄运之槌东区","普希林","冲击波的范围火焰伤害",22424},
        {"通灵学院","维克图斯","烈焰风暴",18399},
        {"黑喉要塞","不羁之魂","火焰新星",1248008},
        {"奥卡兹监狱","烈焰咆哮者","正面火焰吐息",9573},
        {"塑造者平台","烈火","辐射热量的近身持续伤害",1310267},
        {"挖掘场：湿地","暗齿","烈焰的近身持续伤害",1309072},
        {"奥达曼","加加恩·火锤","火焰新星",11969},
        {"剃刀高地","火眼莫德雷斯","火球术和火焰新星",12470},
        {"诺莫瑞根","黑铁大师","群体火球术",22425},
        {"领主大厅","玛格马图斯","火焰新星",11970}}},
    resFrost={name="冰霜抗性",short="冰抗",stat="FROST_RESISTANCE",code=52,school=4,scenes={
        {"深穴","寒嚎","冰霜重击和暴风雪",1302623},
        {"通灵学院","莱斯·霜语","群体寒冰箭和冰霜新星",8398},
        {"斯坦索姆","苍白的玛勒基","寒冰箭和冰墓",17503},
        {"深穴","悲伤之井","洪水造成的全团冰霜伤害",1293569},
        {"海加尔峰","追踪者静风","冰霜武装阶段的持续冰霜伤害",1294274},
        {"黑石深渊","典狱官斯迪尔基斯","寒冰箭和冰霜新星",12675},
        {"奥卡兹监狱","海潮主母卡扎斯","群体寒冰箭",8398},
        {"洛丹伦废墟","被遗弃者","冰霜新星",14907},
        {"塑造者平台","雪爪","冰霜新星",1310354},
        {"祖尔法拉克","加兹瑞拉","冰柱的冰霜伤害与减速",11131},
        {"剃刀高地","寒冰之王亚门纳尔","寒冰箭和冰霜新星",15530},
        {"黑暗深渊","阿奎尼斯男爵","寒冰箭和冰霜新星",15043},
        {"哀嚎洞穴","吞噬者穆坦努斯","冰霜新星",122}}},
    resNature={name="自然抗性",short="自然抗",stat="NATURE_RESISTANCE",code=55,school=3,scenes={
        {"海加尔峰","班达拉尔","正面锥形自然伤害",1250494},
        {"海加尔峰","荆棘议会","飓风和虫群，注意自然抗性削减",1289130},
        {"玛拉顿","诺克赛恩","群体毒液伤害",21687},
        {"海加尔峰","缚梦者尼苏斯","碾压荆棘的持续自然伤害",1271000},
        {"海加尔峰","荒野之王","闪电链",1269904},
        {"深穴","长者纠爪","闪电链",1302131},
        {"黑石塔上层","盖斯","腐蚀酸液吐息",16359},
        {"黑石塔下层","莫尔·灰蹄","飓风和闪电链",27530},
        {"黑石深渊","傀儡统帅阿格曼奇","闪电链",15305},
        {"沉没的神庙","伊兰尼库斯的阴影","酸液吐息及后续持续伤害",12891},
        {"黑喉要塞","长者萨满血鬃","闪电链",1245324},
        {"塑造者平台","毒脊","毒箭及后续持续伤害",1310365},
        {"塑造者平台","雷蹄","闪电链",1310513},
        {"奥达曼","鲁维罗什","闪电链",16006},
        {"剃刀沼泽","卡尔加·刺肋","连锁闪电伤害",8292},
        {"黑暗深渊","阿库麦尔","毒云",3815},
        {"哀嚎洞穴","斯卡姆","连锁闪电伤害",6254},
        {"死亡矿井","曲奇","酸液喷溅",6306}}},
    resShadow={name="暗影抗性",short="暗抗",stat="SHADOW_RESISTANCE",code=54,school=5,scenes={
        {"海加尔峰","深渊者加拉里斯","投射物落点的暗影伤害",1263733},
        {"海加尔峰","卡斯里斯","尖叫造成的群体暗影伤害",1269546},
        {"斯坦索姆","瑞文戴尔男爵","暗影箭和邪恶光环",17393},
        {"海加尔峰","月蚀女祭司","黯影之火",1270651},
        {"深穴","索尼娅·暗影之谷","暗影弹幕",1305053},
        {"黑石塔上层","瓦塔拉克公爵","暗影箭雨",27382},
        {"通灵学院","传令官基尔图诺斯","暗影箭雨",17228},
        {"厄运之槌东区","蕾瑟塔蒂丝","暗影箭雨",17228},
        {"黑喉要塞","瓦罗克斯·暗蹄","暗影箭雨",9081},
        {"克罗多克要塞","纳古克","暗影箭雨",1280356},
        {"血色修道院墓地","血法师萨尔诺斯","暗影箭",9613},
        {"影牙城堡","大法师阿鲁高","虚空箭",7588},
        {"领主大厅","法德林·安威玛尔","心灵震爆",13860}}},
    resArcane={name="奥术抗性",short="奥抗",stat="ARCANE_RESISTANCE",code=56,school=6,scenes={
        {"海加尔峰","荆棘议会","月火术，注意奥术抗性削减",1280468},
        {"黑石深渊","破坏者奥科索尔","奥术箭和奥爆术",15254},
        {"通灵学院","黑暗院长加丁","奥术飞弹",15791},
        {"海加尔峰","月蚀女祭司","月光之火与月神瀑流",1270650},
        {"深穴","阿梅斯拉克斯","脉冲的初始与持续奥术伤害",1305867},
        {"黑石塔下层","尖石首席法师","奥术箭",15230},
        {"黑石塔下层","莫尔·灰蹄","月火术和奥爆术",27737},
        {"达拉然城","奥术畸体","奥术箭",1240682},
        {"达拉然城","大法师之影","奥爆术",1304398},
        {"血色修道院图书馆","奥法师杜安","奥爆术",9433}}},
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
    ["全抗"]="all",["全魔法抗性"]="all",["全部魔法抗性"]="all",
    allresistances="all",allresistance="all",allmagicresistances="all",resistall="all"}
local statKeys={}
for tag,school in pairs(S.Resistances) do
    aliases[school.name],aliases[school.short]=tag,tag
    aliases[school.stat:lower():gsub("_","")]=tag
    statKeys[tag]="RESISTANCE"..school.school.."_NAME"
end

-- Keep the grammar anchored. Use, set, proc, duration and conditional text
-- must not be counted as a permanent bonus just because it mentions a school.
local function statText(line)
    if type(line)~="string" or not (line:find("抗",1,true) or line:find("[Rr][Ee][Ss][Ii][Ss][Tt]")) then return end
    local s=line:lower():gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|cn%w+:",""):gsub("|r","")
        :gsub("%s+",""):gsub("　",""):gsub("\194\160",""):gsub("＋","+"):gsub("：",":"):gsub("。$",""):gsub("%.$","")
    local enchant=s:match("^附魔:") or s:match("^enchanted:") or s:match("^enchant:")
        or s:match("^获得") or s:match("^使装备它的人物获得")
    if enchant then s=s:sub(#enchant+1) end
    s=s:gsub("^装备:",""):gsub("^equip:",""):gsub("^使装备它的人物获得",""):gsub("^获得","")
        :gsub("^使你的",""):gsub("^使",""):gsub(":%+","+")
    local n,key=s:match("^%+(%d+)(.+)$")
    if not n then key,n=s:match("^(.+)%+(%d+)$") end
    if not n then key,n=s:match("^(.+)提高(%d+)点$") end
    if not n then key,n=s:match("^increases(.+)by(%d+)$") end
    return aliases[key],tonumber(n),enchant
end

local function record(item,tag,n,enchant)
    local t=item.resistLines
    if not t then t={};item.resistLines=t end
    if enchant then
        t.enchant=t.enchant or {}
        t=t.enchant
    end
    t[tag]=math.max(t[tag] or 0,n)
end
function S.ReadResistLine(item,line)
    local left,right,permanent=line
    if type(line)=="table" then
        left,right=line.leftText,line.rightText
        local types=Enum and Enum.TooltipDataLineType
        if types and line.type then
            if line.type==types.ItemEnchantmentTemporary or line.type==types.ItemSetBonus then return end
            permanent=line.type==types.ItemEnchantmentPermanent
        end
    end
    local tag,n,ench=statText(left)
    if tag and n>0 then record(item,tag,n,permanent or ench) end
    if not right or right=="" then return end
    -- Some clients split the label and value across the same row.
    if not tag and left and left~="" then
        local joined,value,marked=statText(left..right)
        if joined and value>0 then return record(item,joined,value,permanent or marked) end
        local label=left:lower()
        if label:find("套装") or label:find("使用") or label:find("触发") or label:find("临时")
            or label:find("几率") or label:find("持续") or label:find("击中") or label:find("每次")
            or label:find("set:") or label:find("use:") or label:find("chance") or label:find("on hit") then return end
    end
    local other,value,marked=statText(right)
    if other and other~=tag and value>0 then record(item,other,value,permanent or marked) end
end

-- The link's second field is the permanent enchant effect, not the spell ID.
-- Reuse our own enchant catalog when a copy's tooltip has not arrived.
local enchants={}
for _,def in pairs(G.ENCHANT_DB or {}) do
    local tag,n=statText(def.stats)
    if tag and def.effect then enchants[def.effect]={[tag]=n} end
end
local function total(group,tag)
    return group and (group[tag] or 0)+(group.all or 0) or 0
end
function S.ResistValue(item,tag)
    local school=S.Resistances[tag]
    if not item or not school or item.empty then return 0 end
    local stats=item.stats
    local v=stats and (stats[school.stat] or stats[statKeys[tag]]) or 0
    local all=stats and (stats.ALL_RESISTANCES or stats.ALL_RESISTANCE or stats.RESIST_ALL) or 0
    local lines=item.resistLines
    -- Equal numeric values on a base line and a distinct permanent
    -- enchant are not duplicates. Repeated lines in one layer are.
    local shown=total(lines,tag)+total(lines and lines.enchant,tag)
    -- API totals may already include enchants. Never sum two sources.
    return math.max(v,all,shown,total(enchants[item.enchant],tag))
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
        S.ReadResistLine(rec,line)
    end
    if rec.resistLines then cached[id]=rec;return true end
end

-- Missing items are acquisition leads only. The planner never reads these
-- numbers: only stats from the individual worn or bag link can drive a swap.
local function fits(meta,ctx,class)
    if meta.classMask and class and math.floor(meta.classMask/2^(class-1))%2==0 then return false end
    if not G.IsItemEligibleForSlot then return true end
    return G.IsItemEligibleForSlot(meta,S.slotIndex[meta.slot],60,ctx.class,false,ctx.spec)
end

local function indexItems()
    local grouped={}
    for _,tag in ipairs(S.ResistOrder) do grouped[tag]={} end
    for id,meta in pairs(S.ResistanceItems or {}) do
        local invType=meta.invType
        meta.twoHand=invType==17
        meta.loc=invType==23 and "HOLDABLE" or invType==16 and "CLOAK" or invType==14 and "SHIELD" or nil
        for _,tag in ipairs(S.ResistOrder) do
            if meta[tag] then grouped[tag][id]=meta end
        end
    end
    return grouped
end

local bySchool
function S.VisitResistances(inv,focus,visit)
    bySchool=bySchool or indexItems()
    local catalog=S.ResistanceItems or {}
    local _,_,class=UnitClass("player")
    local function add(id,slot,tag,value,item,source,name,meta,pending)
        if focus and focus~=tag or not S.slotIndex[slot] then return end
        local school=S.Resistances[tag]
        local effect=school.name..(value and (" +"..value) or pending and " · 实物属性待核实" or " · 数值见物品提示")
        local data={kind="resistance",tags={tag},slot=slot,name=name,source=source,value=value,
            effect=effect,pending=pending,metadata=meta}
        if meta then
            data.minLevel,data.classMask,data.quality,data.icon=meta.minLevel,meta.classMask,meta.quality,meta.icon
            data.classID,data.subClassID=meta.classID,meta.subClassID
        end
        visit(id,data,item)
    end
    for id,copies in pairs(inv.owned) do
        for _,it in ipairs(copies) do
            local slot=it.slot or it.indices and G.inventorySlots[it.indices[1]]
            for _,tag in ipairs(S.ResistOrder) do
                if not focus or tag==focus then
                    local value=S.ResistValue(it,tag)
                    if value>0 then add(id,slot,tag,value,it,nil,it.name) end
                end
            end
        end
    end

    local seen={}
    local function lead(id,slot,tag,source,name,meta)
        if focus and focus~=tag or not S.slotIndex[slot] then return end
        local key=id..tag
        if seen[key] then return end
        seen[key]=true
        local copies=inv.owned[id]
        if copies then
            for _,it in ipairs(copies) do
                if S.ResistValue(it,tag)==0 and (meta or it.incomplete or it.noTip or not it.stats or not next(it.stats)) then
                    add(id,it.slot or slot,tag,nil,it,source,name,meta,true)
                end
            end
            return
        end
        if meta and not fits(meta,inv.ctx,class) then return end
        local actual=S.ResistValue(cached[id],tag)
        local value=actual>0 and actual or meta and meta[tag]
        add(id,slot,tag,value,nil,source,name,meta)
    end
    local journal=S.JournalResistances()
    for _,tag in ipairs(S.ResistOrder) do
        if not focus or focus==tag then
            for id,meta in pairs(bySchool[tag]) do
                local own=S.Catalog and S.Catalog[id]
                local source=meta.source or journal[id] and journal[id].source or own and own.source
                lead(id,meta.slot,tag,source,meta.name,meta)
            end
        end
    end
    for id,r in pairs(leads) do
        if not catalog[id] then
            for i=4,#r do lead(id,r[2],r[i],r[3],r[1]) end
        end
    end
    for id,row in pairs(journal) do
        for _,tag in ipairs(row.tags) do lead(id,row.slot,tag,row.source) end
    end
    for id,it in pairs(cached) do
        for _,tag in ipairs(S.ResistOrder) do
            if S.ResistValue(it,tag)>0 then lead(id,it.slot,tag) end
        end
    end
end
