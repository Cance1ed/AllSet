-- Run with Lua 5.1. Exercise class and individual plans on the real module.
local G,B={UI={}},{}
AllSetCore,AllSetDB=G,{buffManagerEnabled=true}
local now,locked,symbols=100,false,0
local units={
    player={guid="self",class="PALADIN",aura=25918},
    party1={guid="w1",class="WARRIOR"},party2={guid="w2",class="WARRIOR"},
    party3={guid="m1",class="MAGE",aura=25291},
}
local known={[19740]=true,[25291]=true,[25290]=true,[20217]=true,[25916]=true,[25918]=true,[25898]=true}
function IsPlayerSpell(id) return known[id] end
function UnitClass(unit) return "职业",units[unit].class end
function UnitName(unit) return "同名",units[unit].guid end
function UnitGUID(unit) return units[unit] and units[unit].guid end
function UnitIsUnit(a,b) return UnitGUID(a)==UnitGUID(b) end
function UnitExists(u) return units[u]~=nil end
function UnitIsConnected(u) return not units[u].offline end
function UnitIsDeadOrGhost(u) return units[u].dead==true end
function UnitIsVisible(u) return not units[u].hidden end
function UnitLevel() return 60 end
function GetNumGroupMembers() return 4 end
function GetTime() return now end
function InCombatLockdown() return locked end
C_Item={GetItemCount=function(id) assert(id==21177);return symbols end}
C_Spell={IsSpellInRange=function(id,unit) return not units[unit].far end}
C_UnitAuras={GetAuraDataByIndex=function(u,i)
    assert(not locked)
    local r=units[u]
    if i==1 and r.aura then return {spellId=r.aura,expirationTime=r.expires or now+3600,sourceUnit="other"} end
end}
for _,file in ipairs({"Catalog","Tracker","Blessings","Display"}) do
    assert(loadfile("AllSet_Buffs/"..file..".lua"))("AllSet_Buffs",B)
end
local P=B.Blessings
local function survey() return P.Survey(true) end
local p=survey()
assert(p.might.due==2 and p.might.unit=="party1" and p.might.spell==25291)
assert(p.wisdom.due==1 and p.wisdom.unit=="party3","other paladin's Might cannot satisfy Wisdom")
do
    -- A lone mage in a five-player party still benefits from a Greater Blessing.
    known[1225503]=true
    local action=survey().wisdom
    assert(action.spell==25918 and action.unit=="party3" and action.targets==1,
        "one member due must not force normal Wisdom")
    local button=P.Actions(survey())[2]
    assert(button.isGreater and button.iconSpell==25918 and button.count==1)
    local bound={}
    B.Bind({SetAttribute=function(_,key,value) bound[key]=value end},button)
    assert(bound.spell1==25918 and bound.unit=="party3" and P.Valid(button))
    local count=GetNumGroupMembers
    units.party4={guid="m2",class="MAGE",aura=25918,expires=now+7200}
    GetNumGroupMembers=function() return 5 end
    local partial=survey().wisdom
    assert(partial.spell==25918 and partial.unit=="party3" and partial.due==1 and partial.targets==2,
        "one mage already covered must not force single-target Wisdom on the other")
    units.party4.far=true
    assert(survey().wisdom.spell==25918,"a covered teammate out of range must not downgrade the cast")
    units.party4.far=nil
    P.Assign("m2","skip",true)
    assert(not P.Valid(button) and survey().wisdom.spell==25290,"honor a late individual exception")
    P.Assign("m2",nil,true)
    units.party3.aura,units.party3.expires=25290,now+3500
    local mixed=survey()
    assert(mixed.wisdom.due==1 and mixed.wisdom.covered==3 and mixed.wisdom.ready==2,
        "ordinary Wisdom needs an upgrade even when every member is covered")
    local nextWisdom=P.Actions(mixed)[2]
    assert(nextWisdom.unit=="party3" and nextWisdom.spell==25918 and nextWisdom.upgrade)
    assert(mixed.members[4].status=="upgrade" and mixed.members[5].status=="ready")
    assert(P.Valid(nextWisdom))
    P.Config().preferGreater=false
    assert(not survey().wisdom.unit and not P.Valid(nextWisdom),"never replace a healthy blessing with another normal cast")
    P.Config().preferGreater=true
    known[1225503]=false
    assert(not survey().wisdom.unit and not P.Valid(nextWisdom))
    known[1225503]=true
    P.Assign("m2","kings",true)
    assert(not survey().wisdom.unit,"personal exceptions block the upgrade for the whole class")
    P.Assign("m2",nil,true)
    units.party3.aura,units.party3.expires=25918,now+7200
    local complete=survey()
    assert(complete.wisdom.due==0 and not complete.wisdom.unit and not P.Valid(nextWisdom))
    assert(B.Time(P.Coverage(complete,"wisdom").byClass.MAGE.remaining)=="120m")
    units.party3.expires=now+3600
    assert(B.Time(P.Coverage(survey(),"wisdom").byClass.MAGE.remaining)=="60m","duration comes from the client")
    local readAura=C_UnitAuras.GetAuraDataByIndex
    C_UnitAuras.GetAuraDataByIndex=function(unit,index)
        if unit=="party3" and index==2 then return {spellId=25290,expirationTime=now+3700} end
        return readAura(unit,index)
    end
    assert(not survey().wisdom.unit,"a longer normal aura must not hide a concurrent Greater Wisdom")
    C_UnitAuras.GetAuraDataByIndex=readAura
    units.party3.aura=nil
    known[25918],known[25894]=false,true
    assert(survey().wisdom.spell==25894,"select the highest learned greater rank")
    known[25918],known[25894]=true,nil
    units.party3.aura,units.party3.expires=25291,nil
    units.party4=nil
    GetNumGroupMembers=count
    known[1225503]=false
    assert(not P.Valid(button) and survey().wisdom.spell==25290)
end
units.party1.aura=25782
assert(survey().might.unit=="party2","skip another paladin's equivalent greater blessing")
units.party2.aura=19740
assert(not survey().might.unit and survey().might.due==0)
P.Assign("WARRIOR","kings")
P.Assign("w2","wisdom",true)
p=survey()
assert(p.kings.unit=="party1" and p.wisdom.due==2 and p.might.due==0)
units.party1,units.party2=units.party2,units.party1
assert(survey().kings.unit=="party2","per-player choice must follow GUID, not unit token or name")
P.Assign("w2",nil,true)
assert(survey().kings.due==2)

symbols=1
p=survey()
assert(p.kings.spell==25898 and p.kings.targets==2 and p.kings.class=="WARRIOR")
P.Assign("w1","skip",true)
assert(survey().kings.spell==20217, "never cast class-wide when a member opted out")
P.Assign("w1","might",true)
assert(survey().kings.spell==20217 and survey().might.due==0)
P.Assign("w1",nil,true)
symbols=0
assert(survey().kings.spell==20217)
known[1225503]=true
assert(survey().kings.spell==25898,"reagent economy")
units.party1.far=true
p=survey()
assert(p.kings.unit=="party2" and p.kings.spell==25898 and p.members[2].status=="far")
units.party2.dead=true
assert(not survey().kings.unit)
units.party1.far,units.party2.dead=nil,nil
units.party1.aura,units.party1.expires=20217,now+37
assert(survey().kings.unit=="party2","missing comes before expiring")
units.party2.aura=25898
assert(survey().kings.unit=="party1" and survey().kings.spell==25898)
units.party1.aura=25898
units.party1.expires=now+2000
assert(not survey().kings.unit)
units.party2.offline=true
assert(not survey().kings.unit)
units.party2.offline=nil
locked=true
assert(not survey())
locked=false
known[1225503]=false
P.Assign("WARRIOR","might")
units.party1.aura,units.party2.aura=nil,nil
symbols=1
assert(survey().might.spell==25916)
known[25916]=false
assert(survey().might.spell==25291,"fall back to best single-target rank")
known[25916]=true


local attrs={}
local button={SetAttribute=function(_,k,v) assert(not locked);attrs[k]=v end}
local rows=P.Actions(survey())
local first=rows[1]
assert(first.bless=="might" and first.unit=="party1" and first.spell==25916 and first.count==2)
assert(B.Bind(button,first) and attrs.type1=="spell" and attrs.unit=="party1" and attrs.spell1==25916)
assert(P.Valid(first))
units.party1,units.party2=units.party2,units.party1
assert(not P.Valid(first),"do not cast on changed raid token")
first=P.Actions(survey())[1]
assert(P.Valid(first))
symbols=0
assert(not P.Valid(first),"do not cast stale greater after losing the last Symbol")
symbols=1
units.party1.aura=25916
assert(not P.Valid(first))
local nextRow=P.Actions(survey())[1]
assert(nextRow.unit=="party2" and nextRow.spell==25916 and nextRow.count==1)
B.Bind(button,nextRow)
assert(attrs.unit=="party2" and attrs.spell1==25916)
locked=true
assert(not P.Valid(nextRow) and not B.Bind(button,first))
locked=false
units.party2.aura=25916
local done=P.Actions(survey())[1]
assert(not done.spell and not done.unit and done.count==0)
B.Bind(button,done)
assert(not attrs.type1 and not attrs.unit and not attrs.spell1)
B.Bind(button,{spell=20217})
assert(attrs.unit=="player","normal self-cast unaffected")


G.RaidWeaponHands=function() return "blunt" end
G.RaidWeaponSlots=function() return false,false end
G.prepActivePack={key="current",itemSet={}}
G.RAID_CONSUMABLES={}
function G.RaidClassAllowed() return true end
function GetItemCount() return 0 end
-- Planning now checks lower-rank consumables even with an empty raid catalog.
-- Keep the symbol-only assertion for the isolated blessing survey above.
C_Item.GetItemCount=function(id) return id==21177 and symbols or 0 end
-- The paladin's dedicated assignments replace the undifferentiated self button.
local function lookup(list,key) for _,r in ipairs(list) do if r.key==key then return r end end end
assert(not lookup(B.Plan(),"blessing"))
local old=P.Config()
function B.Invalidate() end
old.pinned=true
B.SetMode("level")
assert(P.Config()~=old)
B.SetMode("raid")
assert(P.Config()==old and P.Config().pinned)
local read=B.ReadAuras
local scans=0
B.ReadAuras=function(...) scans=scans+1;return read(...) end
P.Clear()
P.Survey()
local firstCount=scans
P.Survey()
assert(scans==firstCount and firstCount==4,"one roster scan, reuse between refreshes")
P.Clear("party2")
P.Survey()
assert(scans==firstCount+1,"single affected unit only")
B.ReadAuras=read


-- Full raid, including the player's own raid token and duplicate short names.
function IsInRaid() return true end
function GetNumGroupMembers() return 40 end
units.raid1=units.player
for i=2,40 do units["raid"..i]={guid="r"..i,class=i<=20 and "ROGUE" or "MAGE"} end
p=survey()
assert(#p.members==40 and p.might.due==19 and p.wisdom.due==20)
assert(p.might.spell==25916 and p.wisdom.spell==25918)
P.Config().preferGreater=false
assert(survey().might.spell==25291)
P.Config().preferGreater=true
units.raid2.aura=25916
p=survey()
assert(p.might.due==18 and p.might.spell==25916 and p.might.unit=="raid3")
C_Secrets={ShouldAurasBeSecret=function() return true end}
p=survey()
assert(p.might.due==0 and not p.might.unit and p.members[1].status=="unknown")
C_Secrets=nil
P.Assign("r5","kings",true)
assert(survey().kings.unit=="raid5")
P.Assign("r5",nil,true)
units.raid2.aura=nil
units.raid3.guid=nil
assert(survey().might.spell==25291)
units.raid3.guid="r3"
function IsInRaid() return false end
function GetNumGroupMembers() return 0 end
units.player.aura=nil
known[25290],known[25918],known[20217],known[25898]=nil,nil,nil,nil
p=survey()
assert(p.might.unit=="player","auto fallback to learned blessing for a low-level paladin")
P.Assign("PALADIN","wisdom")
assert(not survey().wisdom.spell and survey().members[1].status=="unlearned","respect explicit plan")


-- A specific aura/imbue pick is stricter than the generic "any" default.
known[465],known[19891]=true,true
B.SetChoice("aura",19891)
local function stateFor(key,a,h)
    local entries=B.Evaluate(B.Plan(),a or {},h or {},now)
    return assert(lookup(entries,key),key).state
end
assert(stateFor("aura",{[465]=0})=="missing","fire resistance pick masked by Devotion")
assert(stateFor("aura",{[19900]=0})=="active")
B.SetChoice("aura",nil)
assert(stateFor("aura",{[465]=0})=="active")
units.player.class="SHAMAN"
known[16362],known[16342]=true,true
B.SetChoice("shaman",16362)
assert(stateFor("shaman",{}, {[16]={[1666]=now+1200}})=="missing")
assert(stateFor("shaman",{}, {[16]={[525]=now+1200}})=="active")


known[25290],known[25918]=true,true
units.player.class="PALADIN"
function GetNumGroupMembers() return 4 end
units.party1,units.party2={class="WARRIOR",guid="one"},{class="WARRIOR",guid="two"}
units.party3=nil
p=survey()
assert(p.might.spell==25291,"never group-cast on a partially loaded roster")
units.party3={class="MAGE",guid="three",aura=25916}
p=survey()
assert(p.might.spell==25916 and p.members[4].active=="力量" and p.members[4].status=="missing",
    "distinguish an existing blessing from the one assigned")

-- Everyone has Kings from a different paladin, but this player is assigned
-- only Might and Wisdom. No assignment must not be displayed as 0/0 coverage.
known[20217],known[25898]=true,true
P.Assign("PALADIN","wisdom")
P.Assign("WARRIOR","might")
P.Assign("MAGE","skip")
for _,u in pairs(units) do u.aura,u.expires=25898,now+7200 end
units.party2.aura,units.party2.expires=20217,now+1500
p=survey()
local summary=P.Coverage(p,"kings")
assert(summary.covered==4 and summary.total==4 and summary.unknown==0)
assert(summary.byClass.PALADIN.covered==1 and summary.byClass.MAGE.covered==1)
assert(B.Time(summary.byClass.PALADIN.remaining)=="120m")
local warriors=summary.byClass.WARRIOR
assert(warriors.total==2 and warriors.covered==2 and B.Time(warriors.remaining)=="25m")
assert(p.kings.total==0 and p.kings.due==0 and not p.kings.unit)
assert(p.might.due==2 and p.wisdom.due==1)
units.party2.aura=nil
units.party3.hidden=true
units.player.expires=now+45
p=survey()
summary=P.Coverage(p,"kings")
assert(summary.covered==2 and summary.unknown==1 and summary.missing==1)
assert(summary.byClass.WARRIOR.covered==1 and summary.byClass.WARRIOR.missing==1)
assert(summary.byClass.MAGE.unknown==1 and summary.byClass.MAGE.missing==0)
assert(summary.byClass.PALADIN.remaining==45 and summary.byClass.PALADIN.soon)
assert(P.Coverage(p,"wisdom").covered==0)
