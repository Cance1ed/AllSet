local _, B = ...
local G = AllSetCore

function B.DB()
    local c = AllSetDB.buffManager or {}
    AllSetDB.buffManager = c
    c.profiles = c.profiles or {}
    return c
end

-- Forever caps at 60. A shopping preview and a raid group in the open
-- world must not change the actual character's reminder context.
function B.Level()
    return math.max(tonumber(UnitLevel("player")) or 1, B.newLevel or 1)
end

function B.Zone()
    if IsInInstance then return select(2,IsInInstance()) or "none" end
    return "none"
end

function B.Mode()
    local selected=B.DB().mode
    if selected=="level" or selected=="raid" then return selected end
    return (B.Level()>=60 or B.Zone()=="raid") and "raid" or "level"
end

function B.SetMode(mode)
    if InCombatLockdown() then return false end
    B.DB().mode=(mode=="level" or mode=="raid") and mode or nil
    B.Invalidate()
    return true
end

-- Layout, the bar switch and the stock timer are shared. Existing values
-- and per-pack choices stay exactly where the raid manager saved them.
function B.Options()
    local c=B.DB()
    if B.Mode()=="raid" then return c end
    c.levelOptions=c.levelOptions or {}
    return c.levelOptions
end

function B.Threshold(options)
    options=options or B.Options()
    return options.threshold or (options==B.DB().levelOptions and 120 or 300)
end

function B.BagThreshold()
    return B.Options().bagThreshold or 15*60
end

function B.Warning(row,normal,options)
    options=options or B.Options()
    if row.key=="sleepingBag" then return B.BagThreshold() end
    if row.group.short then return math.min(options.shortSeconds or 20,normal) end
    local overrides=options.warnByKind
    local seconds=type(overrides)=="table" and overrides[row.group.warnKind]
    if type(seconds)=="number" and seconds>=0 then return seconds end
    return normal
end

function B.Mutes()
    if B.Mode()=="raid" then return B.muted end
    B.levelMuted=B.levelMuted or {}
    return B.levelMuted
end

function B.Profile()
    local c,pack = B.DB(),B.raidPack or G.prepActivePack
    if B.Mode()=="level" then
        c.levelProfile=c.levelProfile or {}
        return c.levelProfile
    end
    local key = pack and pack.key or "player"
    c.profiles[key] = c.profiles[key] or {}
    return c.profiles[key]
end

function B.SetChoice(key, value)
    B.Profile()[key] = value
    if value and (key=="link" or key=="sacrifice") then
        B.Profile()[key=="link" and "sacrifice" or "link"]=false
    end
    if B.Invalidate then B.Invalidate() end
end

local function count(id)
    local fn = C_Item and C_Item.GetItemCount or C_Container and C_Container.GetItemCount or GetItemCount
    return fn and fn(id,false,false) or 0
end
B.Count = count

function B.ItemDef(id)
    return G.RAID_CONSUMABLES[id] or (G.supplyByID and G.supplyByID[id]) or B.levelScrollDefs[id] or B.extraDefs[id]
end

local function minLevel(def)
    local fallback=B.extraDefs[def.id]
    if C_Item and C_Item.GetItemInfo and (not C_Item.IsItemDataCachedByID or C_Item.IsItemDataCachedByID(def.id)) then
        local required=select(5,C_Item.GetItemInfo(def.id))
        if type(required)=="number" and (required>0 or not fallback) then return required end
    end
    local leveling=def.cat=="elixir" and G.supplyByID and G.supplyByID[def.id]
    return def.estLv or (leveling and leveling.estLv) or B.scrollLevels[def.id] or (fallback and fallback.estLv) or 1
end

local mealStock
local function inventory(recordMeals)
    -- A single pass over carried slots avoids looking up hundreds of IDs on
    -- every bag change. Exclude bank, mail, reagent storage and auction stock.
    if not (C_Container and C_Container.GetContainerItemID and C_Container.GetContainerNumSlots) then return count end
    local bag={}
    if recordMeals then mealStock={} end
    for i=0,NUM_BAG_SLOTS or 4 do
        for slot=1,C_Container.GetContainerNumSlots(i) or 0 do
            local id=C_Container.GetContainerItemID(i,slot)
            if id and not bag[id] then
                bag[id]=true
                if recordMeals and B.mealByItem[id] then mealStock[id]=count(id) end
            end
        end
    end
    return function(id) return bag[id] and 1 or 0 end
end

local function carriedSet(has)
    if G.CarriedLevelingSupplies then
        local aliases
        for original,variant in pairs(B.variants) do
            if has(variant)>0 and has(original)==0 then
                aliases=aliases or {}
                aliases[original]=variant
            end
        end
        if not aliases then return G.CarriedLevelingSupplies(B.Level(),has,minLevel) end
        local picked=G.CarriedLevelingSupplies(B.Level(),
            function(id) return has(aliases[id] or id) end,
            function(def) return minLevel(B.extraDefs[aliases[def.id]] or def) end)
        for id,variant in pairs(aliases) do
            if picked[id] then picked[id],picked[variant]=nil,true end
        end
        return picked
    end
    -- The buff manager can run even when the optional Supplies addon is absent.
    local best
    for _,def in ipairs(G.supplyCatalog or {}) do
        if def.cat=="food" and not def.noXP and has(def.id)>0 and minLevel(def)<=B.Level()
            and (not best or def.estLv>best.estLv) then best=def end
    end
    return best and {[best.id]=true} or {}
end

local function mainSubclass()
    local id=GetInventoryItemID and GetInventoryItemID("player",16)
    if id and C_Item and C_Item.GetItemInfoInstant then
        local sub=select(7,C_Item.GetItemInfoInstant(id))
        if sub then return sub end
    end
    return G.equipped and G.equipped[15] and G.equipped[15].subClassID
end

local function eligible(g,id,main,off,subclass,levelMode)
    local def=B.ItemDef(id)
    if not def then return false end
    -- The item cache can still be cold on login.
    if levelMode and g.key=="flask" and B.Level()<(def.regional and 55 or 50) then return false end
    if not G.RaidClassAllowed(def,select(2,UnitClass("player"))) then return false end
    if g.key=="infuse" and subclass and B.infusionHands[id]~=subclass then return false end
    if (def.cat=="weapon" or def.cat=="stone" or def.cat=="oil") and not g.class then
        local mh,oh=G.RaidWeaponSlots(def,main,off)
        if not (g.slot==16 and mh or g.slot==17 and oh) then return false end
    end
    return minLevel(def)<=B.Level()
end

-- Leveling alchemy ranks elixirs, not flasks. Use only the live spec's
-- general-purpose flask from the catalog and the actual bag snapshot.
-- Regional and resistance flasks remain available as explicit selections.
local function levelingFlask(specKey,profile)
    local preset=G.SPEC_CONSUMABLES and G.SPEC_CONSUMABLES[specKey]
    if preset then
        for _,id in ipairs(preset.core or {}) do
            if B.flaskAuras[id] then return id end
        end
    end
    if profile=="caster_dps" then return 13512 end
    if profile=="healer" or profile=="ranged_agi" then return 13511 end
    return 13510
end

local comparable = {
    [13933]="spell",[13935]="spell",[13931]="spell",[250068]="stamina",[250081]="stamina",
    [250070]="strength",[250071]="strength",[20452]="strength",[13928]="agility",[250072]="agility",
    [21151]="rum",[18269]="rum",[21114]="rum",[227286]="rum",
    [287972]="rum",[17048]="rum",[20709]="rum",
    [20750]="wizard",[20746]="wizard",[20749]="wizard",[20748]="mana",[20747]="mana",
    [18262]="stone",[12404]="stone",[12643]="stone",[20844]="deadly",[8985]="deadly",
}

local function substitute(g,want,items)
    if B.variants[want] then
        for _,id in ipairs(items) do if id==B.variants[want] and count(id)>0 then return id end end
    end
    for _,id in ipairs(items) do
        local compatible = (comparable[want] and comparable[want]==comparable[id])
            or (g.category=="消耗品" and g.key~="zone" and g.key~="flask" and g.key~="food" and g.key~="drink")
        if compatible and not B.manualOnly[id] and count(id)>0 then return id end
    end
    return want
end

local function classItem(g,items,want,levelMode,specKey,set)
    local family=B.itemFamily
    if want and count(want)>0 then return want end
    if not want and not levelMode then
        -- A staff preset may not fit the equipped sword or dagger. Only
        -- replace it when this pack actually requests an infusion.
        if g.key~="infuse" then return end
        local requested
        for _,id in ipairs(g.items) do if set[id] then requested=true;break end end
        if not requested then return end
    end
    if g.key=="poison16" or g.key=="poison17" then
        local target=family[want] or (g.slot==16 and "instant" or "deadly")
        local second
        for _,id in ipairs(items) do
            if count(id)>0 then
                if family[id]==target then return id end
                if family[id]=="instant" or family[id]=="deadly" then second=second or id end
            end
        end
        return want or second
    end
    local target=family[want]
    if g.key=="imbue" then
        target=target or (specKey=="WARLOCK:destruction" and "firestone" or "spellstone")
    elseif g.key=="infuse" then
        target=target or (specKey=="MAGE:fire" and "fire" or specKey=="MAGE:frost" and "frost" or "arcane")
    end
    local fallback
    for _,id in ipairs(items) do
        if count(id)>0 then
            if not target or family[id]==target then return id end
            fallback=fallback or id
        end
    end
    return fallback or want
end

local function known(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    if C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id) then return true end
    return C_SpellBook and C_SpellBook.IsSpellInSpellBook and Enum and Enum.SpellBookSpellBank
        and C_SpellBook.IsSpellInSpellBook(id,Enum.SpellBookSpellBank.Player,false)
end
B.KnownSpell=known

-- Automatic mode remembers the last family used by this spec. An explicit
-- choice always wins. Resolve its current highest known rank on the next plan.
local recent={}
function B.RememberCast(spell)
    if not B.selectedEffects[spell] then return end
    local spec=G.DetectPrepSpecKey and G.DetectPrepSpecKey() or "player"
    for _,key in ipairs({"aura","aspect","mageArmor","shield","shaman","seal"}) do
        for _,id in ipairs(B.byKey[key] and B.byKey[key].ranks or {}) do
            if spell==id then
                recent[spec..key]=B.selectedEffects[id]
                return true
            end
        end
    end
end

local function validID(v)
    return v and v>0 and v==math.floor(v) and v<2147483648
end
function B.AddCustom(spell,item)
    spell=tonumber(spell)
    item=(item==nil or item=="") and 0 or tonumber(item)
    if not validID(spell) or (item~=0 and not validID(item)) then return false end
    if C_Spell and C_Spell.DoesSpellExist and not C_Spell.DoesSpellExist(spell) then return false end
    if item>0 and C_Item.DoesItemExistByID and not C_Item.DoesItemExistByID(item) then return false end
    local p=B.Profile()
    p.custom=p.custom or {}
    p.custom[spell]=item
    B.Invalidate()
    return true
end

function B.RemoveCustom(spell)
    local p=B.Profile()
    if p.custom then p.custom[spell]=nil end
    B.Invalidate()
end

function B.Roster()
    local units,classes={},{}
    local raid=IsInRaid and IsInRaid()
    for i=1,(GetNumGroupMembers and GetNumGroupMembers() or 0) do
        local unit=(raid and "raid" or "party")..i
        if UnitExists(unit) and not UnitIsUnit(unit,"player") and UnitIsConnected(unit) then
            local _,class=UnitClass(unit)
            if class then classes[class]=true end
            units[#units+1]=unit
        end
    end
    return units,classes
end

local function bagAvailable()
    return B.Level()<60 and B.Zone()=="none"
end

local function wantsScroll(stat,profile,class)
    local caster=profile=="caster_dps" or profile=="healer"
    if stat=="sta" then return true end
    if stat=="int" then return class~="ROGUE" and class~="WARRIOR" end
    if stat=="spirit" then return caster end
    if stat=="agi" then return profile and not caster end
    if stat=="str" then return profile and not caster and profile~="ranged_agi" end
    return profile=="tank_plate" or profile=="tank_bear"
end

function B.TentRegion()
    local region=GetCurrentRegion and GetCurrentRegion()
    if region and region~=0 then return region==5 end
    return GetLocale and GetLocale()=="zhCN"
end

function B.Plan()
    local levelMode=B.Mode()=="level"
    -- Retain counts only for meals actually carried. Reuse the leveling
    -- bag pass, and avoid rescanning the raid inventory on aura changes.
    local recordMeals=B.running and not mealStock and not InCombatLockdown()
    local has=(levelMode or recordMeals) and inventory(recordMeals)
    local specKey=G.DetectPrepSpecKey and G.DetectPrepSpecKey()
    local pack
    if not levelMode then
        pack=specKey and G.PlayerBuffPack and G.PlayerBuffPack(specKey) or G.prepActivePack
    end
    B.raidPack=pack
    local set=levelMode and carriedSet(has) or (pack and pack.itemSet or {})
    local out, choices, catalog = {}, B.Profile(), {}
    local _,class=UnitClass("player")
    local covered=levelMode and {}
    local profile=levelMode and G.DetectBestProfileKey and G.DetectBestProfileKey()
    local picks=(AllSetDB.levelAlchemyPicks or {})[(specKey or class).."/"..(profile or "")]
    local main,off=G.RaidWeaponHands()
    local subclass=class=="MAGE" and mainSubclass()
    local units,providers=B.Roster()
    if levelMode and B.Level()<60 then
        local bag=B.sleepingBag
        local n=count(bag.id)
        local r={key=bag.key,label=bag.label,group=bag,item=bag.id,count=n,default=bag.id,
            manual=choices[bag.key]~=nil,enabled=choices[bag.key]~=false}
        catalog[#catalog+1]=r
        if r.enabled and n>0 and bagAvailable() then out[#out+1]=r end
        if B.TentRegion() then
            local tent=B.tent
            local reminder={key=tent.key,label=tent.label,group=tent,default=true,enabled=choices[tent.key]~=false}
            catalog[#catalog+1]=reminder
            if reminder.enabled then out[#out+1]=reminder end
        end
    end
    local function spellRow(g)
        if g.key=="blessing" and class=="PALADIN" and B.Blessings then return end
        if g.slot and not main then return end
        local learned,action={}
        local last=recent[(specKey or "player")..g.key]
        local preferred
        if class==g.class then
            for _,id in ipairs(g.ranks) do
                if known(id) then
                    learned[#learned+1]=id
                    if not preferred and last and last==B.selectedEffects[id] then preferred=id end
                    if not action or choices[g.key]==id then action=id end
                end
            end
        end
        if preferred and not choices[g.key] then action=preferred end
        if not action and (not g.team or not providers[g.class]) then return end
        local mana=class~="WARRIOR" and class~="ROGUE"
        local wanted=(mana or (g.key~="intellect" and g.key~="divineSpirit"))
            and (g.key~="divineSpirit" or action~=nil)
        if g.key=="fury" or g.key=="shadowform" then
            local gearSpec=not specKey and G.GetActiveGearSpec and G.GetActiveGearSpec()
            local key=specKey or (gearSpec and gearSpec.key)
            wanted=key==(g.key=="fury" and "PALADIN:protection" or "PRIEST:shadow")
            if g.key=="fury" and UnitGroupRolesAssigned and UnitGroupRolesAssigned("player")=="TANK" then wanted=true end
        end
        local enabled=choices[g.key]~=false and (choices[g.key]~=nil or (wanted and not g.optional))
        local r={key=g.key,label=g.label,group=g,spell=action,spells=learned,
            iconSpell=action or g.ranks[1],slot=g.slot,enabled=enabled,manual=choices[g.key]~=nil,
            teamSpell=action and (g.canBuffTeam or g.key=="thorns" and B.Options().thornsTank)
                and #units>0 and action or nil}
        catalog[#catalog+1]=r
        if enabled and (not g.team or B.Options().team~=false) then out[#out+1]=r end
    end
    local function itemRow(g)
        if (g.class and g.class~=class) or (g.slot==16 and not main) or (g.slot==17 and not off) then return end
        local want,alt,items,first=nil,nil,{},nil
        local flask=levelMode and g.key=="flask" and levelingFlask(specKey,profile)
        for _,id in ipairs(g.items) do
            if (not levelMode or has(id)>0 or choices[g.key]==id)
                and eligible(g,id,main,off,subclass,levelMode) then
                items[#items+1]=id
                if flask==id and has(id)>0 then want=id end
                -- Instant actions have no aura to maintain. Only the player's
                -- explicit combat shortcut selection should pin one.
                if not g.quick and set[id] then
                    local def=B.ItemDef(id)
                    if g.key=="poison17" then
                        if B.itemFamily[id]~="instant" and not want then want=id end
                    elseif g.key=="poison16" then
                        if B.itemFamily[id]=="instant" then want=id end
                    elseif not want or (g.key=="coat16" and def.tags and def.tags.weapon_oil) then want=id end
                end
                if not alt and not B.manualOnly[id] and count(id)>0 then alt=id end
                if choices[g.key]==id then first=id end
            end
        end
        if #items==0 then return end
        local requested=want
        if g.class and not first then want=classItem(g,items,want,levelMode,specKey,set) end
        if levelMode and g.key=="power" and has(217398)>0 and B.Level()>=28
            and profile=="caster_dps" and (not want or want==247754) and not (want and picks and picks[12]==want) then
            want=217398
            requested=nil
        end
        if g.scrollStat and alt and choices[g.key]~=false and wantsScroll(g.scrollStat,profile,class) then
            local stat=g.scrollStat
            local prev=covered[stat]
            if not prev then want=alt
            elseif not prev.manual and prev.single and (first or B.bonuses[alt][stat]>prev.single) then
                prev.enabled,prev.default=false,nil
                for j,x in ipairs(out) do if x==prev then table.remove(out,j);break end end
                want=alt
            end
        end
        local preferred=first or want
        local id = preferred
        if not id then id=alt or items[1]
        elseif not first and not B.manualOnly[id] and count(id)==0 then id=substitute(g,id,items) end
        local enabled=choices[g.key]~=false and preferred~=nil
        local r={key=g.key,label=g.label,item=id,requested=first or requested or preferred,count=count(id),group=g,slot=g.slot,
            enabled=enabled,items=items,manual=choices[g.key]~=nil,default=want}
        if levelMode and B.bonuses[id] then
            local def=G.supplyByID and G.supplyByID[id]
            local locked=picks and def and def.slot and picks[def.slot]==id
            r.checks={}
            for stat,value in pairs(B.bonuses[id]) do
                if stat==g.scrollStat or stat=="crit" or stat=="power" or stat==g.key and id~=250328
                    or wantsScroll(stat,profile,class) then
                    r.checks[#r.checks+1]=B.AtLeast(stat,value)
                    if not locked and #r.checks==1 then r.single=value else r.single=nil end
                end
            end
        end
        catalog[#catalog+1]=r
        if enabled and (not g.quick or r.count>0) then
            out[#out+1]=r
            -- Elixirs precede scrolls. Do not also prompt for either stat
            -- supplied by the same dose, even before the aura appears.
            if covered and r.count>0 and not g.scrollStat then
                covered[g.key]=r
                for stat in pairs(B.bonuses[id] or {}) do covered[stat]=r end
            end
        end
    end
    for _,g in ipairs(levelMode and B.LevelGroups() or B.groups) do
        if g.ranks then spellRow(g) else itemRow(g) end
    end
    if B.SupportPlan then B.SupportPlan(out,catalog,choices,class,specKey,units) end
    local ids={}
    for id in pairs(choices.custom or {}) do
        -- Keep older manual sleep entries saved, but never show a duplicate
        -- or reintroduce the sleeping bag in the raid profile.
        if id~=B.sleepingBag.auras[1] or choices.custom[id]~=B.sleepingBag.id then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local item=choices.custom[id]
        local r={key="custom"..id,custom=id,iconSpell=id,enabled=true,manual=true,
            label="自定义",group={auras={id},category="自定义"}}
        if item>0 then r.item=item;r.count=count(item)
        elseif known(id) then r.spell=id end
        catalog[#catalog+1]=r
        out[#out+1]=r
    end
    return out,catalog
end

local function accessible(v)
    if issecretvalue and issecretvalue(v) then return false end
    return type(v)~="table" or not canaccesstable or canaccesstable(v)
end

-- Filter only ordinary supplies. Class items (including poisons), custom
-- reminders and leveling progress remain independent of these switches.
function B.IsConsumable(r)
    local g=r.group
    return g and not g.class and not r.progressEnd and r.key~="sleepingBag" and r.key~="tent"
        and (g.quick or g.category=="消耗品" or g.category=="武器") or false
end

function B.SuppressConsumables()
    local cfg=B.Options()
    if cfg.scope=="raid" or cfg.scope=="instances" then
        local zone=B.Zone()
        if zone~="raid" and (cfg.scope=="raid" or zone~="party") then return true end
    end
    local mounted=cfg.hideMounted and IsMounted and IsMounted()
    if accessible(mounted) and mounted then return true end
    local resting=cfg.hideResting and IsResting and IsResting()
    return accessible(resting) and (resting==true or resting==1)
end

-- Boosted Rest is normally a debuff on CN. Do not mix other debuffs into
-- the helpful aura map, or infer eligibility from a restricted scan.
local function tentLockout(scan)
    local id=B.tent.lockout
    if scan[id]~=nil then return scan[id] end
    if scan.restricted then return nil,true end
    if not scan.checked then return nil,scan.unknown end
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get and not UnitDebuff then return nil,true end
    local unknown=scan.unknown
    for i=1,40 do
        local spell,expires
        if get then
            local ok,a=pcall(get,"player",i,"HARMFUL")
            if not ok or not accessible(a) then return nil,true end
            if not a then break end
            spell,expires=a.spellId,a.expirationTime
        else
            local ok,name,_,_,_,_,t,_,_,_,sid=pcall(UnitDebuff,"player",i)
            if not ok or not accessible(name) then return nil,true end
            if not name then break end
            spell,expires=sid,t
        end
        if not accessible(spell) then unknown=true
        elseif spell==id then return accessible(expires) and type(expires)=="number" and expires or 0 end
    end
    return nil,unknown
end

local function tentCooldown(now)
    local read=(C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    local function remaining(ok,start,duration)
        if not ok or not accessible(start) then return end
        if type(start)=="table" then start,duration=start.startTime,start.duration end
        if accessible(start) and accessible(duration) and type(start)=="number" and type(duration)=="number" then
            return math.max(0,start+duration-now)
        end
    end
    local itemCD,spellCD
    if read then itemCD=remaining(pcall(read,B.tent.id)) end
    if C_Spell and C_Spell.GetSpellCooldown then
        spellCD=remaining(pcall(C_Spell.GetSpellCooldown,B.tent.spell))
    end
    return math.max(itemCD or 0,spellCD or 0)
end

local byID
local function evaluateTent(row,auras,now)
    local zone=B.Zone()
    if B.Level()>=60 or B.Mode()~="level" or zone=="raid" or zone=="arena" or zone=="pvp"
        or (IsInRaid and IsInRaid()) then
        row.state="unavailable"
        return
    end
    row.state="unknown"
    if not UnitXPMax or not GetXPExhaustion then return end
    local maxXP,rested=UnitXPMax("player"),GetXPExhaustion()
    if not accessible(maxXP) or type(maxXP)~="number" or maxXP<=0 or not accessible(rested) then return end
    if rested==nil then rested=0 end -- the client returns nil for an empty pool
    if type(rested)~="number" or rested<0 then return end
    row.restedPercent=math.floor(100*rested/maxXP)
    if rested*5>=maxXP then row.state="rested";return end
    local expires,unknown=tentLockout(auras)
    if unknown then return end
    if expires and (expires==0 or expires>now) then
        row.state="locked"
        row.recheck=expires>now and expires-now or nil
        row.readyAt=expires>now and expires or nil
        return
    end
    row.state="missing"
    row.nearFire=auras[B.tent.nearby]~=nil
    if InCombatLockdown() then return end
    -- The normal and crafting variants of Welcoming Campfire are timed.
    -- Nearby smoke, the toy cooldown and Camp Benefits are not rest timers.
    for _,id in ipairs(B.tent.resting) do
        if not auras[id] and auras.checked then byID(auras,id) end
        local finish=auras[id]
        if finish and finish>now then
            row.nearFire,row.state,row.progressEnd=true,"camping",finish
            return
        end
    end
    local has=PlayerHasToy or (C_ToyBox and C_ToyBox.PlayerHasToy)
    if has and has(B.tent.id) then
        local left=tentCooldown(now)
        if left>0 then
            -- A party member can still provide the tent during our toy cooldown.
            row.toyRemaining,row.recheck,row.readyAt=left,left,now+left
        else
            row.toy=B.tent.id
        end
    end
end

-- A cooldown that started before the current uptime can come back as
-- an unsigned millisecond value, even though GetTime() is in seconds.
local clockPeriod=4294967296/1000
local function bagTimeLeft(now,read,id,idle)
    if not read then return nil,idle end
    local ok,start,duration,enabled=pcall(read,id)
    if not ok then return nil,idle end
    if not accessible(start) then return nil,"private" end
    if type(start)=="table" then
        start,duration,enabled=start.startTime,start.duration,start.isEnabled
    end
    if not accessible(start) or not accessible(duration) or not accessible(enabled) then return nil,"private" end
    if type(start)~="number" or type(duration)~="number" then return nil,idle end
    if enabled==0 or enabled==false then
        -- A disabled action is not itself a cooldown. Let a second public
        -- source confirm an actual timer before using a zero-duration result.
        return nil,duration==0 or idle
    end
    if duration<=1.5 then return 0 end
    if start-now>clockPeriod/2 then start=start-clockPeriod end
    if start>now+1 then return nil,idle end
    return math.max(0,math.min(duration,start+duration-now))
end

function B.ItemCooldown(now,id,spell)
    local primary=C_Container and C_Container.GetItemCooldown
    local secondary=C_Item and C_Item.GetItemCooldown
    local left,idle=bagTimeLeft(now,primary,id)
    if left or idle=="private" then return left end
    if secondary and secondary~=primary then
        left,idle=bagTimeLeft(now,secondary,id,idle)
        if left or idle=="private" then return left end
    end
    if GetItemCooldown and GetItemCooldown~=primary and GetItemCooldown~=secondary then
        left,idle=bagTimeLeft(now,GetItemCooldown,id,idle)
        if left or idle=="private" then return left end
    end
    if spell then
        left,idle=bagTimeLeft(now,C_Spell and C_Spell.GetSpellCooldown or GetSpellCooldown,spell,idle)
    end
    return left or (idle==true and 0 or nil)
end

local function evaluateBag(row,auras,now)
    row.stacks=math.min(3,auras.bagStacks or (row.expires and 1 or 0))
    if not bagAvailable() then row.state="unavailable";return end
    if auras.sleepEnd then
        row.state,row.progressEnd="sleeping",auras.sleepEnd
        return
    end
    if row.count==0 then row.state="unavailable";return end
    if IsResting and IsResting() then row.state="unavailable";row.atRest=true;return end
    local left
    if row.state~="unknown" and not auras.bagUnknown then left=B.ItemCooldown(now,B.sleepingBag.id,B.sleepingBag.unroll) end
    if not left then
        row.state="unknown"
        if not InCombatLockdown() and not auras.restricted then row.recheck=3 end
        return
    end
    if left>0 then
        row.cooldown=left
        if B.Options().bagCooldown then
            row.showBagCooldown=row.stacks<3 or row.state=="soon"
            if not row.showBagCooldown and row.remaining and row.remaining>row.warn then
                row.recheck=row.remaining-row.warn
            end
        end
        row.state="cooldown"
    elseif not row.expires then row.state="missing"
    elseif row.stacks<3 then row.state="partial" end
    -- At three stacks keep the same expiry state as other leveling buffs.
end

local function expires(ids, source, now)
    local best
    for _,id in ipairs(ids or {}) do
        local t = source[id]
        if t==0 then return 0 end
        if t and t>now and (not best or t>best) then best=t end
    end
    return best
end

function B.AuraIDs(r)
    return (r.manual and B.selectedEffects[r.spell]) or (r.checks and #r.checks==1 and r.checks[1]) or r.group.auras
end

local function rememberAura(scan,id,t,stacks,instance,duration,icon,source,mine)
    if B.ownershipIDs and B.ownershipIDs[id] then
        if accessible(source) and accessible(mine) and (source=="player" or mine) then
            scan.mine=scan.mine or {}
            scan.mine[id]=accessible(t) and type(t)=="number" and t or 0
        elseif not accessible(source) or not accessible(mine) or (not source and not mine) then scan.ownerUnknown=true end
    end
    -- Shared raid buffs accept any caster. Only personal selections like
    -- hunter aspects and paladin auras need a known source on the player.
    if scan.checked and B.ownOnly[id] then
        if not accessible(source) or not accessible(mine) then
            scan.unknown=true;scan.checked[id]=false;return
        end
        if source and source~="player" and not mine then
            local selfCast=UnitIsUnit and UnitIsUnit(source,"player")
            if not accessible(selfCast) then scan.unknown=true;scan.checked[id]=false;return end
            if not selfCast then return end
        end
        if not source and mine==false then return end
    end
    local timed=accessible(t) and type(t)=="number"
    scan[id]=timed and t or 0
    if scan.checked and not timed then
        for _,rank in ipairs(B.byKey.thorns.auras) do
            if id==rank then scan.thornsTimeHidden=true;break end
        end
    end
    if scan.checked and B.WorldVoice and B.WorldVoice.tracked[id] and scan[id]>0
        and accessible(duration) and type(duration)=="number" and duration>0 then
        scan.worldStarts=scan.worldStarts or {}
        scan.worldStarts[id]=scan[id]-duration
    end
    if id==B.sleepingBag.auras[1] then
        if accessible(stacks) then scan.bagStacks=math.max(1,tonumber(stacks) or 1)
        else scan.bagUnknown=true end
    elseif id==B.sleepingBag.tracking[1] or id==B.sleepingBag.tracking[2] then
        if accessible(instance) then scan.sleepInstance=instance end
    elseif (B.eating[id] or B.channelLength[id]) and scan[id]>0 then
        local length=accessible(duration) and type(duration)=="number" and duration>0 and duration
            or B.eating[id] or B.channelLength[id]
        local finish=scan[id]-math.max(0,length-B.mealSeconds)
        if B.channelLength[id] then
            scan.channelEnds=scan.channelEnds or {}
            scan.channelEnds[id]=finish
        elseif not scan.mealEnd or finish>scan.mealEnd then
            scan.mealID,scan.mealEnd=id,finish
            scan.mealIcon=accessible(icon) and icon or nil
        end
    end
end

-- An unrelated hidden aura can make an indexed scan incomplete. Ask the
-- client only for the public spell IDs in the affected reminder family.
byID=function(scan, id)
    if scan[id]~=nil then return true end
    if scan.checked[id]~=nil then return scan.checked[id] end
    scan.checked[id]=false
    local check=C_Secrets and C_Secrets.ShouldSpellAuraBeSecret
    if check then
        local ok,secret=pcall(check,id)
        if not ok or not accessible(secret) or secret~=false then return false end
    elseif scan.restricted then return false end
    local api=C_UnitAuras
    local ok,a
    if api and api.GetPlayerAuraBySpellID then
        ok,a=pcall(api.GetPlayerAuraBySpellID,id)
    elseif api and api.GetUnitAuraBySpellID then
        ok,a=pcall(api.GetUnitAuraBySpellID,"player",id)
    end
    if not ok or not accessible(a) then return false end
    if a then
        if type(a)~="table" then return false end
        rememberAura(scan,id,a.expirationTime,a.applications,a.auraInstanceID,a.duration,a.icon,a.sourceUnit,a.isFromPlayerOrPlayerPet)
        if B.ownOnly[id] and (not accessible(a.sourceUnit) or not accessible(a.isFromPlayerOrPlayerPet)) then return false end
    end
    scan.checked[id]=true
    return true
end

local function checkExpiration(r,ids,scan,now)
    local t=expires(ids,scan,now)
    if t or not (scan.unknown or scan.truncated) then return t,false end
    if not scan.checked or not ids or r.group.quick then return nil,true end
    local uncertain=false
    for _,id in ipairs(ids) do
        if not byID(scan,id) then uncertain=true end
    end
    return expires(ids,scan,now),uncertain
end

local function playerExpiration(r,scan,now)
    local desired=r.key=="flask" and r.manual and r.enabled~=false and B.flaskAuras[r.item]
    if desired then
        local t,unknown=checkExpiration(r,r.group.auras,scan,now)
        if not t then return nil,unknown end
        local selected=scan[desired]
        if selected and (selected==0 or selected>now) then return selected end
        for _,id in ipairs(r.group.auras) do
            if scan[id]==t then
                r.conflict,r.infoOnly=id,true
                return t
            end
        end
    end
    if not r.checks or #r.checks<2 then return checkExpiration(r,B.AuraIDs(r),scan,now) end
    local earliest=0
    for _,ids in ipairs(r.checks) do
        local t,unknown=checkExpiration(r,ids,scan,now)
        if not t then return nil,unknown end
        if t>0 and (earliest==0 or t<earliest) then earliest=t end
    end
    return earliest,false
end

local function foodSpell(item)
    if not item then return end
    local get=C_Item and C_Item.GetItemSpell or GetItemSpell
    if get then
        local ok,_,spell=pcall(get,item)
        if ok and accessible(spell) and B.eating[spell] then return spell end
    end
    return B.mealByItem[item]
end

-- A use or stack change identifies the food, but cannot by itself start
-- the timer. We still need an active aura so standing up cancels immediately.
local usedMeal,usedUntil,usedItem,observed
function B.ResetMeal()
    usedMeal,usedUntil,usedItem,observed=nil,nil,nil,nil
end
function B.NoteMeal(spell,item)
    if not B.eating[spell] then return false end
    if usedMeal~=spell or usedUntil<=GetTime() then B.ResetMeal() end
    usedItem=item or usedItem
    usedMeal,usedUntil=spell,GetTime()+B.mealSeconds
    return true
end
function B.ClearMealStock()
    mealStock=nil
end
function B.CheckMealStock()
    if mealStock then
        local spent
        for item,previous in pairs(mealStock) do
            if previous>count(item) then
                if spent then spent=nil;break end
                spent=item
            end
        end
        mealStock=nil
        if spent then
            B.NoteMeal(foodSpell(spent),spent)
            return
        end
    end
    for _,r in ipairs(B.rows or {}) do
        if r.key=="food" and r.item and r.count>count(r.item) then
            B.NoteMeal(foodSpell(r.item),r.item)
            return
        end
    end
end

local function mealProgress(rows,food,scan,now)
    local id,finish=scan.mealID,scan.mealEnd
    if not id and not scan.checked then
        -- Compact, ID-only aura snapshots.
        for spell,t in pairs(scan) do
            if B.eating[spell] and t>now then
                id,finish=spell,t-B.eating[spell]+B.mealSeconds
                break
            end
        end
    end
    if usedUntil and usedUntil<=now then B.ResetMeal() end
    if not id and not usedMeal and not scan.channelEnds then return end
    if scan.restricted or InCombatLockdown() or UnitIsDeadOrGhost("player") then return end
    if not id then
        id=usedMeal or (food and foodSpell(food.item))
        local channel=B.channelForSpell[id]
        -- A spell-specific query can still return a nutritious aura missing
        -- from the indexed list. Use its own clock before the recovery clock.
        if id and scan.checked then byID(scan,id) end
        if scan.mealEnd then
            id,finish=scan.mealID,scan.mealEnd
        -- Recovery ranks are shared with ordinary rations. With a bag
        -- snapshot, require use evidence; never infer tea from water alone.
        elseif channel and (usedMeal or (not mealStock and not B.drinkChannels[channel])) then
            if scan.checked and usedMeal then byID(scan,channel) end
            finish=scan.channelEnds and scan.channelEnds[channel]
        end
    end
    if not finish or finish<=now then
        if observed and not scan.unknown then B.ResetMeal() end
        return
    end
    if not food then
        -- Consuming the last serving can remove it from the new bag plan.
        if B.Profile().food==false or (B.Mutes() or {}).food then return end
        food={key="food",label="进食",iconSpell=id,enabled=true,
            group={category="消耗品",noCombatAction=true}}
        rows[#rows+1]=food
    end
    food.state,food.progressEnd,food.progressIcon="eating",finish,scan.mealIcon
    if usedMeal==id then
        food.progressItem=usedItem
        observed=true
    end
end

function B.Evaluate(plan, auras, enchants, now)
    local options=B.Options()
    local rows, threshold, food = {}, B.Threshold(options)
    for _,entry in ipairs(plan) do
        local row = {}
        for k,v in pairs(entry) do row[k] = v end
        local untilTime,uncertain
        local selected=row.manual and B.selectedEffects[row.spell]
        if row.slot then
            local hand=enchants[row.slot] or {}
            uncertain=hand.unknown or (hand.unknownKinds and hand.unknownKinds[row.group.enchantKind])
            untilTime=expires(selected or B.coatingIDs[row.item] or row.group.enchant,hand,now)
            if row.key=="infuse" and not untilTime then untilTime=hand.imbue end
            if not untilTime and row.requested and row.requested~=row.item then
                untilTime=expires(B.coatingIDs[row.requested],hand,now)
            end
        else
            untilTime,uncertain=playerExpiration(row,auras,now)
        end
        row.expires=untilTime
        if row.key=="thorns" and untilTime==0 then row.hiddenTime=auras.thornsTimeHidden end
        row.remaining=untilTime and untilTime>0 and (untilTime-now) or nil
        row.warn=B.Warning(row,threshold,options)
        row.state=not untilTime and "missing" or (row.remaining and row.remaining<=row.warn and "soon" or "active")
        if row.conflict then row.state="conflict" end
        if not untilTime and uncertain then row.state="unknown" end
        if row.group.quick then row.state="quick" end
        if row.support then B.CheckSupport(row,auras,enchants,now) end
        if row.teamSpell and row.enabled and row.state~="unknown" then B.TeamReminder(row) end
        if row.key=="sleepingBag" then evaluateBag(row,auras,now)
        elseif row.key=="tent" then evaluateTent(row,auras,now) end
        if row.key=="food" then food=row end
        rows[#rows+1] = row
    end
    mealProgress(rows,food,auras,now)
    return rows
end

function B.CombatBuff(r)
    return r.group and (r.group.category=="职业" or r.group.category=="团队")
end

function B.Visible(rows, combat, dead, watched)
    local c, visible=B.Options(),{}
    local suppress=B.SuppressConsumables()
    local making
    if not combat and not dead and select(2,UnitClass("player"))=="WARLOCK" then
        for _,r in ipairs(rows) do
            if r.key=="makeStone" and r.state=="missing" then making=true;break end
        end
    end
    for _,r in ipairs(rows) do
        -- Track the pre-pull list plus any effects seen during combat.
        local tracked=watched and watched[r.key]
        local show = r.state=="conflict" or r.state=="soon" or (r.state=="missing" and
            (not combat or dead or B.CombatBuff(r) or tracked))
        if c.always and r.state=="active" and not combat and not dead then show=true end
        if r.key=="sleepingBag" then
            show=not dead and (show or r.state=="partial" or ((c.always and not combat or r.showBagCooldown) and r.state=="cooldown"))
        elseif r.key=="tent" then
            show=not dead and show
        end
        local outOfStock=c.stockOnly and r.item and r.count==0
        if r.support and (combat or dead) then show=false end
        if making and r.key=="imbue" and r.count==0 then show=false end
        if suppress and B.IsConsumable(r) then show=false end
        if (r.progressEnd and not dead) or (show and not outOfStock) then
            visible[#visible+1]=r
        end
    end
    return visible
end

function B.ReadAuras(unit)
    local found={}
    if unit=="player" then
        found.checked={}
        if C_Secrets and C_Secrets.ShouldAurasBeSecret then
            local ok,hidden=pcall(C_Secrets.ShouldAurasBeSecret)
            if not ok or not accessible(hidden) or hidden then
                found.unknown,found.restricted=true,true
                return found
            end
        end
    end
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    for i=1,128 do
        local id,expiration,name,stacks,instance,duration,icon,source,mine
        if get then
            local ok,a=pcall(get,unit,i,"HELPFUL")
            if not ok or not accessible(a) then found.unknown=true; break end
            if not a then break end
            id,expiration,stacks=a.spellId,a.expirationTime,a.applications
            instance,duration,icon=a.auraInstanceID,a.duration,a.icon
            source,mine=a.sourceUnit,a.isFromPlayerOrPlayerPet
        elseif UnitBuff then
            local _
            name,icon,stacks,_,duration,expiration,source,_,_,id=UnitBuff(unit,i)
            if not accessible(name) then found.unknown=true; break end
            if not name then break end
        else found.unknown=true; break end
        if i==128 then found.truncated=true end
        if accessible(id) and type(id)=="number" then
            -- The ID itself confirms presence even if its timer is private.
            rememberAura(found,id,expiration,stacks,instance,duration,icon,source,mine)
        else found.unknown=true end
    end
    return found
end

-- Resting in a city is not sleeping. The tracking aura is indefinite, so
-- time each minute from entry or an observed change in Well-Rested stacks.
local sleep,unrolled
function B.ResetSleep(castTime)
    sleep,unrolled=nil,castTime
end
local function trackSleep(scan,now)
    if B.Mode()~="level" or not bagAvailable() or InCombatLockdown() or UnitIsDeadOrGhost("player") then
        B.ResetSleep()
        return
    end
    local tracking=B.sleepingBag.tracking
    -- The XP aura can be queryable by spell ID even when the indexed
    -- list omits it. Resolve it before returning from the non-sleep path.
    if not scan.restricted then byID(scan,B.sleepingBag.auras[1]) end
    if not scan[tracking[1]] and not scan[tracking[2]] and not scan.restricted then
        -- Some clients omit passive tracking auras from the indexed list.
        if not byID(scan,tracking[1]) or not scan[tracking[1]] then byID(scan,tracking[2]) end
    end
    local tracked=scan[tracking[1]] or scan[tracking[2]]
    if not tracked then
        -- If the passive aura is not exposed, only accept rest immediately
        -- after our own successful unroll. Never time an ordinary inn visit.
        local fallback=sleep and sleep.fallback
        if not (IsResting and IsResting()) or not (fallback or (unrolled and now-unrolled<=5)) then
            sleep=nil
            return
        end
    end
    local stacks=scan.bagStacks or 0
    if scan.bagUnknown then B.ResetSleep();return end
    if stacks>=3 then
        -- Resting again near expiry refreshes the timer at three stacks.
        -- As soon as the refreshed aura is reported, stop counting.
        local expiry=scan[B.sleepingBag.auras[1]]
        if not expiry or expiry<=now or expiry-now>B.BagThreshold() then B.ResetSleep();return end
    end
    if not sleep or sleep.stacks~=stacks or (sleep.instance and scan.sleepInstance and sleep.instance~=scan.sleepInstance) then
        sleep={stacks=stacks,ends=now+60}
    end
    unrolled=nil
    sleep.instance=scan.sleepInstance or sleep.instance
    sleep.fallback=not tracked
    if sleep.ends>now then scan.sleepEnd=sleep.ends end
end

local function unknownEnchant(hand,kind)
    if not kind then hand.unknown=true;return end
    hand.unknownKinds=hand.unknownKinds or {}
    hand.unknownKinds[kind]=true
end

local function storeEnchant(hand,active,id,ms,now,kind)
    if not accessible(active) then return unknownEnchant(hand,kind) end
    if not active then return end
    if not accessible(id) or type(id)~="number" or id<=0 then return unknownEnchant(hand,kind) end
    local expected=B.enchantKinds[id]
    local t=accessible(ms) and type(ms)=="number" and ms>0 and now+ms/1000 or 0
    -- A new mage infusion ID can be recognized by its slot alone. Poison,
    -- weapon stone and oil selections still require the correct family.
    if kind=="imbue" and (not expected or expected==kind) then hand.imbue=t end
    if not expected or (kind and kind~=expected) then return unknownEnchant(hand,kind) end
    hand[id]=t
    return expected
end

local function legacyEnchant(hand,active,id,ms,now)
    -- This API can expose only one record per hand. If present, it says
    -- nothing about the other effect that can coexist with it on Forever.
    local kind=storeEnchant(hand,active,id,ms,now)
    if kind then unknownEnchant(hand,kind=="imbue" and "temporary" or "imbue") end
end

local function readEnchant(hand,e,now)
    if not accessible(e) or type(e)~="table" then hand.unknown=true;return end
    local types=Enum.ItemEnchantType
    local kind
    if types and accessible(e.enchantType) and e.enchantType~=nil then
        if e.enchantType==types.Imbue then kind="imbue"
        elseif e.enchantType==types.Temporary then kind="temporary"
        elseif types.Imbue~=nil and types.Temporary~=nil then return end
    end
    storeEnchant(hand,e.hasEnchant,e.enchantID,e.timeLeft,now,kind)
end

function B.Snapshot(now)
    local hands={[16]={},[17]={}}
    local slots=Enum and Enum.WeaponSlot
    if C_Item and C_Item.GetWeaponEnchantInfo and slots then
        for hand=16,17 do
            local ok,records=pcall(C_Item.GetWeaponEnchantInfo,hand==16 and slots.MainHand or slots.OffHand)
            if not ok or not accessible(records) or type(records)~="table" then hands[hand].unknown=true
            else
                for _,e in pairs(records) do readEnchant(hands[hand],e,now) end
            end
        end
    elseif GetWeaponEnchantInfo then
        local ok,m,mt,_,mi,o,ot,_,oi=pcall(GetWeaponEnchantInfo)
        if ok then
            legacyEnchant(hands[16],m,mi,mt,now)
            legacyEnchant(hands[17],o,oi,ot,now)
        else hands[16].unknown=true;hands[17].unknown=true end
    else hands[16].unknown=true; hands[17].unknown=true end
    local scan=B.ReadAuras("player")
    trackSleep(scan,now)
    return scan,hands
end

-- Reuse a bounded, out-of-combat snapshot across all team reminders.
-- A roster event or a successful cast invalidates it immediately. Between
-- those, only reread teammates whose auras changed, with a slow full pass
-- in case an event was missed.
local TEAM_MAX_AGE=30
local lastTeam,roster,watcher
local members={}
function B.ClearRoster()
    roster,members=nil,{}
    if watcher and watcher.on then watcher:UnregisterAllEvents();watcher.on=nil end
end
local function watchTeam()
    if not CreateFrame then return false end
    if not watcher then
        watcher=CreateFrame("Frame")
        watcher:SetScript("OnEvent",function(_,_,unit)
            -- Nothing reads teammates in combat, so stop listening there.
            if InCombatLockdown() then B.ClearRoster();return end
            local member=accessible(unit) and members[unit]
            if member then member.stale=true end
        end)
    end
    if not watcher.on then watcher:RegisterEvent("UNIT_AURA");watcher.on=true end
    return true
end
local function validUnit(u)
    return UnitExists(u) and UnitIsConnected(u) and not UnitIsDeadOrGhost(u)
        and (not UnitIsVisible or UnitIsVisible(u))
end
local function inRange(spell,u)
    if not C_Spell or not C_Spell.IsSpellInRange then
        if not UnitInRange then return false end
        local near=UnitInRange(u)
        return accessible(near) and near==true
    end
    local ok,near=pcall(C_Spell.IsSpellInRange,spell,u)
    return ok and accessible(near) and (near==true or near==1)
end
local function teammates()
    local now=GetTime()
    if not roster or now-lastTeam>=4 then
        roster,lastTeam={},now
        local units=B.Roster()
        local watching=#units>0 and watchTeam()
        for _,unit in ipairs(units) do
            local member
            if validUnit(unit) then
                local guid=UnitGUID and UnitGUID(unit)
                member=accessible(guid) and members[unit]
                if not member or not watching or member.stale or member.guid~=guid or now-member.at>=TEAM_MAX_AGE then
                    member=nil
                    local a=B.ReadAuras(unit)
                    if not a.unknown and accessible(guid) then
                        local _,class=UnitClass(unit)
                        member={unit=unit,guid=guid,auras=a,at=now,name=UnitName(unit) or "?",mana=class~="WARRIOR" and class~="ROGUE"}
                    end
                end
                roster[#roster+1]=member
            end
            members[unit]=member
        end
    end
    return roster
end
function B.TeamAura(ids,scan,now)
    local found=expires(ids,scan.mine or {},now)
    local unknown=scan.unknown or scan.ownerUnknown
    if found then return found end
    for _,member in ipairs(teammates()) do
        found=expires(ids,member.auras.mine or {},now)
        if found then return found end
        unknown=unknown or member.auras.ownerUnknown
    end
    return nil,unknown
end

local function eligibleRole(g,u)
    return g.key~="thorns" or (UnitGroupRolesAssigned and UnitGroupRolesAssigned(u)=="TANK")
end
function B.Coverage(g,spell)
    if InCombatLockdown and InCombatLockdown() then return 0,{} end
    local total,missing,first=0,{}
    local now=GetTime()
    for _,member in ipairs(teammates()) do
        if eligibleRole(g,member.unit) and (member.mana or (g.key~="intellect" and g.key~="divineSpirit"))
            and (not spell or (member.guid and inRange(spell,member.unit))) then
            total=total+1
            if not expires(g.auras,member.auras,now) then
                missing[#missing+1]=member.name
                first=first or member
            end
        end
    end
    return total,missing,first
end

function B.TeamReminder(r)
    if not UnitGUID or InCombatLockdown() or UnitIsDeadOrGhost("player") then return end
    local cfg=B.Options()
    if cfg.teamGaps==false or cfg.team==false or B.DB().bar==false then return end
    r.recheck=4
    local total,missing,first=B.Coverage(r.group,r.teamSpell)
    local tankOnly=r.key=="thorns" and total>0 and not eligibleRole(r.group,"player")
    if tankOnly and not first then r.state,r.remaining="satisfied",nil;return end
    if not first then return end
    local selfMissing=not tankOnly and r.state=="missing"
    local group=cfg.groupCast and B.groupSpells[r.teamSpell]
    r.missingCount=#missing+(selfMissing and 1 or 0)
    if group and r.missingCount>=2 and known(group) then
        r.spell,r.iconSpell,r.unit,r.mass=group,group,"player",true
    elseif not selfMissing then
        r.unit,r.guid,r.recipient=first.unit,first.guid,first.name
    end
    r.state,r.remaining="missing",nil
end

function B.ValidTarget(r)
    if not r or not r.teamSpell or not r.missingCount then return true end
    if InCombatLockdown() then return false end
    if r.mass then
        B.ClearRoster()
        local _,missing=B.Coverage(r.group,r.teamSpell)
        local a=B.ReadAuras("player")
        return not a.unknown and #missing+(expires(r.group.auras,a,GetTime()) and 0 or 1)>=2
    end
    if not r.guid then
        local a=B.ReadAuras("player")
        return not a.unknown and not expires(r.group.auras,a,GetTime())
    end
    local guid=UnitGUID(r.unit)
    if not accessible(guid) or guid~=r.guid or not validUnit(r.unit) or not eligibleRole(r.group,r.unit)
        or not inRange(r.teamSpell,r.unit) then return false end
    local current=B.ReadAuras(r.unit)
    return not current.unknown and not expires(r.group.auras,current,GetTime())
end
