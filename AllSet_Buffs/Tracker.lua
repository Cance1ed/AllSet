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

function B.Mutes()
    if B.Mode()=="raid" then return B.muted end
    B.levelMuted=B.levelMuted or {}
    return B.levelMuted
end

function B.Profile()
    local c,pack = B.DB(),G.prepActivePack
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
    if B.Invalidate then B.Invalidate() end
end

local function count(id)
    local fn = C_Item and C_Item.GetItemCount or GetItemCount
    return fn and fn(id,false,false) or 0
end
B.Count = count

function B.ItemDef(id)
    return G.RAID_CONSUMABLES[id] or (G.supplyByID and G.supplyByID[id])
end

local function minLevel(def)
    if C_Item and C_Item.GetItemInfo and (not C_Item.IsItemDataCachedByID or C_Item.IsItemDataCachedByID(def.id)) then
        local required=select(5,C_Item.GetItemInfo(def.id))
        if type(required)=="number" then return required end
    end
    return def.estLv or 1
end

local function inventory()
    -- A single pass over carried slots avoids looking up hundreds of IDs on
    -- every bag change. Exclude bank, mail, reagent storage and auction stock.
    if not (C_Container and C_Container.GetContainerItemID and C_Container.GetContainerNumSlots) then return count end
    local bag={}
    for i=0,NUM_BAG_SLOTS or 4 do
        for slot=1,C_Container.GetContainerNumSlots(i) or 0 do
            local id=C_Container.GetContainerItemID(i,slot)
            if id then bag[id]=true end
        end
    end
    return function(id) return bag[id] and 1 or 0 end
end

local function carriedSet(has)
    if G.CarriedLevelingSupplies then return G.CarriedLevelingSupplies(B.Level(),has,minLevel) end
    -- The buff manager can run even when the optional Supplies addon is absent.
    local best
    for _,def in ipairs(G.supplyCatalog or {}) do
        if def.cat=="food" and has(def.id)>0 and minLevel(def)<=B.Level()
            and (not best or def.estLv>best.estLv) then best=def end
    end
    return best and {[best.id]=true} or {}
end

local function eligible(g,id,main,off)
    local def=B.ItemDef(id)
    if not def then return false end
    if not G.RaidClassAllowed(def,select(2,UnitClass("player"))) then return false end
    if g.key=="infuse" then
        local w=G.equipped and G.equipped[15]
        if w and w.subClassID~=(id==277498 and 15 or id==277489 and 7 or 10) then return false end
    end
    if (def.cat=="weapon" or def.cat=="stone" or def.cat=="oil") and not g.class then
        local mh,oh=G.RaidWeaponSlots(def,main,off)
        if not (g.slot==16 and mh or g.slot==17 and oh) then return false end
    end
    return minLevel(def)<=B.Level()
end

local comparable = {
    [13933]="spell",[13935]="spell",[13931]="spell",[250068]="stamina",[250081]="stamina",
    [250070]="strength",[250071]="strength",[20452]="strength",[13928]="agility",[250072]="agility",
    [21151]="rum",[18269]="rum",[21114]="rum",[227286]="rum",
    [20750]="wizard",[20746]="wizard",[20749]="wizard",[20748]="mana",[20747]="mana",
    [18262]="stone",[12404]="stone",[12643]="stone",[20844]="deadly",[8985]="deadly",
}

local function substitute(g,want,items)
    for _,id in ipairs(items) do
        local compatible = (comparable[want] and comparable[want]==comparable[id])
            or (g.category=="消耗品" and g.key~="zone" and g.key~="flask" and g.key~="food" and g.key~="drink")
        if compatible and not B.manualOnly[id] and count(id)>0 then return id end
    end
    return want
end

local function known(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    return C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id)
end
B.KnownSpell=known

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
    return B.Level()<60 and B.Zone()=="none" and not (IsResting and IsResting())
end

function B.Plan()
    local levelMode=B.Mode()=="level"
    local has=levelMode and inventory()
    local pack=G.prepActivePack
    local set=levelMode and carriedSet(has) or (pack and pack.itemSet or {})
    local out, choices, catalog = {}, B.Profile(), {}
    local _,class=UnitClass("player")
    local main,off=G.RaidWeaponHands()
    local _,providers=B.Roster()
    if levelMode and B.Level()<60 then
        local bag=B.sleepingBag
        local n=count(bag.id)
        local r={key=bag.key,label=bag.label,group=bag,item=bag.id,count=n,default=bag.id,
            manual=choices[bag.key]~=nil,enabled=choices[bag.key]~=false}
        catalog[#catalog+1]=r
        if r.enabled and n>0 and bagAvailable() then out[#out+1]=r end
    end
    local function spellRow(g)
        if g.key=="blessing" and class=="PALADIN" and B.Blessings then return end
        if g.slot and not main then return end
        local learned,action={}
        if class==g.class then
            for _,id in ipairs(g.ranks) do
                if known(id) then
                    learned[#learned+1]=id
                    if not action or choices[g.key]==id then action=id end
                end
            end
        end
        if not action and (not g.team or not providers[g.class]) then return end
        local mana=class~="WARRIOR" and class~="ROGUE"
        local wanted=(mana or (g.key~="intellect" and g.key~="divineSpirit"))
            and (g.key~="divineSpirit" or action~=nil)
        if g.key=="fury" or g.key=="shadowform" then
            local spec=G.GetActiveGearSpec()
            wanted=spec and spec.key==(g.key=="fury" and "PALADIN:protection" or "PRIEST:shadow")
        end
        local enabled=choices[g.key]~=false and (choices[g.key]~=nil or wanted)
        local r={key=g.key,label=g.label,group=g,spell=action,spells=learned,
            iconSpell=action or g.ranks[1],slot=g.slot,enabled=enabled,manual=choices[g.key]~=nil}
        catalog[#catalog+1]=r
        if enabled and (not g.team or B.Options().team~=false) then out[#out+1]=r end
    end
    local function itemRow(g)
        if (g.class and g.class~=class) or (g.slot==16 and not main) or (g.slot==17 and not off) then return end
        local want,alt,items,first=nil,nil,{},nil
        for _,id in ipairs(g.items) do
            if (not levelMode or has(id)>0 or choices[g.key]==id) and eligible(g,id,main,off) then
                items[#items+1]=id
                if set[id] then
                    local def=B.ItemDef(id)
                    if g.key=="poison17" then
                        if id~=8928 and not want then want=id end
                    elseif g.key=="poison16" then
                        if id==8928 then want=id end
                    elseif not want or (g.key=="coat16" and def.tags and def.tags.weapon_oil) then want=id end
                end
                if not alt and not B.manualOnly[id] and count(id)>0 then alt=id end
                if choices[g.key]==id then first=id end
            end
        end
        if #items==0 then return end
        local preferred=first or want
        local id = preferred
        if not id then id=alt or items[1]
        elseif not first and not B.manualOnly[id] and count(id)==0 then id=substitute(g,id,items) end
        local enabled=choices[g.key]~=false and preferred~=nil
        local r={key=g.key,label=g.label,item=id,requested=preferred,count=count(id),group=g,slot=g.slot,
            enabled=enabled,items=items,manual=choices[g.key]~=nil,default=want}
        catalog[#catalog+1]=r
        if enabled and (not g.quick or r.count>0) then out[#out+1]=r end
    end
    for _,g in ipairs(levelMode and B.LevelGroups() or B.groups) do
        if g.ranks then spellRow(g) else itemRow(g) end
    end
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

local function evaluateBag(row,auras,now)
    row.stacks=math.min(3,auras.bagStacks or (row.expires and 1 or 0))
    if row.count==0 or not bagAvailable() then row.state="unavailable";return end
    if row.state=="unknown" or auras.bagUnknown then row.state="unknown";return end
    local read=(C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not read then row.state="unknown";return end
    local ok,start,duration,enabled=pcall(read,row.item)
    if not ok or not accessible(start) or not accessible(duration) or not accessible(enabled)
        or type(start)~="number" or type(duration)~="number" then row.state="unknown";return end
    local left=start+duration-now
    if duration>0 and left>0 then
        row.cooldown=left
        row.state="cooldown"
    elseif enabled==0 or enabled==false then row.state="unavailable"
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
    return (r.manual and B.selectedEffects[r.spell]) or r.group.auras
end

-- An unrelated hidden aura can make an indexed scan incomplete. Ask the
-- client only for the public spell IDs in the affected reminder family.
local function byID(scan, id)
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
        local t=a.expirationTime
        scan[id]=accessible(t) and type(t)=="number" and t or 0
    end
    scan.checked[id]=true
    return true
end

local function playerExpiration(r,scan,now)
    local ids=B.AuraIDs(r)
    local t=expires(ids,scan,now)
    if t or not scan.unknown then return t,false end
    if not scan.checked or not ids or r.group.quick or r.group.noCombat then return nil,true end
    local uncertain=false
    for _,id in ipairs(ids) do
        if not byID(scan,id) then uncertain=true end
    end
    return expires(ids,scan,now),uncertain
end

function B.Evaluate(plan, auras, enchants, now)
    local rows, threshold = {}, B.Threshold()
    for _,entry in ipairs(plan) do
        local row = {}
        for k,v in pairs(entry) do row[k] = v end
        local untilTime,uncertain
        local selected=row.manual and B.selectedEffects[row.spell]
        if row.slot then
            local hand=enchants[row.slot] or {}
            untilTime=expires(selected or B.coatingIDs[row.item] or row.group.enchant,hand,now)
            if not untilTime and row.requested and row.requested~=row.item then
                untilTime=expires(B.coatingIDs[row.requested],hand,now)
            end
        else
            untilTime,uncertain=playerExpiration(row,auras,now)
        end
        row.expires=untilTime
        row.remaining=untilTime and untilTime>0 and (untilTime-now) or nil
        row.state=not untilTime and "missing" or (row.remaining and row.remaining<=threshold and "soon" or "active")
        if not untilTime and ((row.slot and enchants[row.slot] and enchants[row.slot].unknown)
            or uncertain) then row.state="unknown" end
        if row.group.quick then row.state="quick" end
        if row.key=="sleepingBag" then evaluateBag(row,auras,now) end
        if row.key=="food" then
            for id,t in pairs(auras) do
                if B.eating[id] and t>now then row.state="eating";row.remaining=t-now;break end
            end
        end
        rows[#rows+1] = row
    end
    return rows
end

function B.CombatBuff(r)
    return r.group and (r.group.category=="职业" or r.group.category=="团队")
end

function B.Visible(rows, combat, dead, watched)
    local c, visible=B.Options(),{}
    for _,r in ipairs(rows) do
        -- Class and raid buffs must also warn if already missing at pull.
        -- A consumable that was never used is not a combat warning.
        local show = r.state=="soon" or (r.state=="missing" and
            (not combat or dead or B.CombatBuff(r) or (watched and watched[r.key])))
        if r.key=="sleepingBag" then
            show=not combat and not dead and (show or r.state=="partial" or (c.always and r.state=="cooldown"))
        end
        if (show or (c.always and r.state=="active" and not combat and not dead))
            and not (c.stockOnly and r.item and r.count==0) then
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
        local id,expiration,name,stacks
        if get then
            local ok,a=pcall(get,unit,i,"HELPFUL")
            if not ok or not accessible(a) then found.unknown=true; break end
            if not a then break end
            id,expiration,stacks=a.spellId,a.expirationTime,a.applications
        elseif UnitBuff then
            local _
            name,_,stacks,_,_,expiration,_,_,_,id=UnitBuff(unit,i)
            if not accessible(name) then found.unknown=true; break end
            if not name then break end
        else found.unknown=true; break end
        if accessible(id) and type(id)=="number" then
            -- The ID itself confirms presence even if its timer is private.
            found[id]=accessible(expiration) and type(expiration)=="number" and expiration or 0
            if id==B.sleepingBag.auras[1] then
                if accessible(stacks) then found.bagStacks=math.max(1,tonumber(stacks) or 1)
                else found.bagUnknown=true end
            end
        else found.unknown=true end
    end
    return found
end

local function storeEnchant(hand,active,id,ms,now)
    if not accessible(active) or not accessible(id) or not accessible(ms) then hand.unknown=true; return end
    if active and id then hand[id]=ms and ms>0 and now+ms/1000 or 0 end
end

function B.Snapshot(now)
    local hands={[16]={},[17]={}}
    local slots=Enum and Enum.WeaponSlot
    if C_Item and C_Item.GetWeaponEnchantInfo and slots then
        for hand=16,17 do
            local ok,records=pcall(C_Item.GetWeaponEnchantInfo,hand==16 and slots.MainHand or slots.OffHand)
            if not ok or not accessible(records) then hands[hand].unknown=true
            elseif type(records)=="table" then
                for _,e in pairs(records) do
                    if accessible(e) and type(e)=="table" then
                        storeEnchant(hands[hand],e.hasEnchant,e.enchantID,e.timeLeft,now)
                    else hands[hand].unknown=true end
                end
            end
        end
    elseif GetWeaponEnchantInfo then
        local m,mt,_,mi,o,ot,_,oi=GetWeaponEnchantInfo()
        storeEnchant(hands[16],m,mi,mt,now)
        storeEnchant(hands[17],o,oi,ot,now)
    else hands[16].unknown=true; hands[17].unknown=true end
    return B.ReadAuras("player"),hands
end

-- Read teammates only on the team page or a tooltip. Reuse one roster
-- snapshot for all coverage counters; no group UNIT_AURA subscriptions.
local lastTeam,roster
function B.ClearRoster()
    roster=nil
end
function B.Coverage(g)
    local now=GetTime()
    if not roster or now-lastTeam>=4 then
        roster,lastTeam={},now
        local units=B.Roster()
        for _,unit in ipairs(units) do
            if not UnitIsDeadOrGhost(unit) and (not UnitIsVisible or UnitIsVisible(unit)) then
                local a=B.ReadAuras(unit)
                if not a.unknown then
                    local _,class=UnitClass(unit)
                    roster[#roster+1]={auras=a,name=UnitName(unit) or "?",mana=class~="WARRIOR" and class~="ROGUE"}
                end
            end
        end
    end
    local total,missing=0,{}
    for _,member in ipairs(roster) do
        if member.mana or (g.key~="intellect" and g.key~="divineSpirit") then
            total=total+1
            if not expires(g.auras,member.auras,now) then missing[#missing+1]=member.name end
        end
    end
    return total,missing
end
