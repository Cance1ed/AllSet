-- Simulate the player's actual combat event order without any external aura addon.
local G,B={UI={}},{}
assert(loadfile("Modules.lua"))("AllSet",G)
assert(loadfile("Data_Prep.lua"))("AllSet",G)
local now,fight,dead,alt=100,false,false,false
local current={}
local timers={}
local listener
local function loadPart(name)
    assert(loadfile("AllSet_Buffs/"..name..".lua"))("AllSet_Buffs",B)
end
function UnitClass(u) if u=="party1" then return "牧师","PRIEST" end return "德鲁伊","DRUID" end
function UnitLevel() return 60 end
function GetTime() return now end
function UnitIsDeadOrGhost() return dead end
function IsPlayerSpell(id) return id==9910 end
function UnitIsConnected() return true end
function GetNumGroupMembers() return 2 end
function UnitExists(u) return u=="party1" or u=="player" end
function UnitIsUnit(a,b) return a==b end
function IsAltKeyDown() return alt end
function InCombatLockdown() return fight end
C_Item={GetItemCount=function() return 2 end}
C_UnitAuras={GetAuraDataByIndex=function(u,i) assert(u=="player");return current[i] end}
C_Timer={After=function(delay,f) timers[#timers+1]=f end}
function CreateFrame()
    return {RegisterEvent=function()end,RegisterUnitEvent=function()end,UnregisterAllEvents=function()end,
        SetScript=function(_,event,callback) if event=="OnEvent" then listener=callback end end}
end
G.RaidClassAllowed=function() return true end
G.RaidWeaponHands=function() return nil end
G.ApplyBuffMinutes=function() end
G.prepActivePack={key="raid/test",itemSet={[13452]=true,[250341]=true,[13928]=true,[13446]=true}}
AllSetDB={buffManagerEnabled=true}
loadPart("Catalog")
loadPart("Tracker")
local shown,all,hidden
function B.Render(rows,visible) all,shown,hidden=rows,visible,false end
function B.HideBars() hidden=true end
loadPart("Events")
local function trigger(event,unit)
    listener(nil,event,unit)
    local q=timers;timers={}
    for _,f in ipairs(q) do f() end
end
local function find(k,rows)
    for _,r in ipairs(rows or shown) do if r.key==k then return r end end
end
local function aura(id,time) return {spellId=id,expirationTime=time or 0} end

-- Missing before the pull was formerly dropped unless the buff had been active.
B.SetChoice("quick13446",13446)
B.ApplyEnabled()
assert(find("thorns") and find("fort") and find("agi"))
fight=true
trigger("PLAYER_REGEN_DISABLED")
assert(find("thorns") and find("thorns").state=="missing","missing Thorns must survive combat entry")
assert(find("fort") and not find("fort").spell,"missing teammate-provided Fortitude")
assert(find("agi") and find("food") and not find("quick13446"),"quick actions must not create a second reminder")
do
    local count,cd=2,0
    local previous=C_Item.GetItemCount
    C_Item.GetItemCount=function(id) return id==13446 and count or previous(id) end
    C_Container={GetItemCooldown=function(id) if id==13446 then return now,cd,1 end end}
    count,cd=1,120
    trigger("BAG_UPDATE_DELAYED")
    local hp=find("quick13446",all)
    assert(hp.count==1 and hp.cooldown==120,"consuming a potion updates count and cooldown without Alt")
    cd=0
    trigger("BAG_UPDATE_COOLDOWN")
    assert(not find("quick13446",all).cooldown,"a ready potion is no longer dimmed")
    cd=60
    trigger("BAG_UPDATE_COOLDOWN")
    assert(find("quick13446",all).cooldown==60,"a shared potion cooldown updates without a bag change")
    count=0
    trigger("BAG_UPDATE_DELAYED")
    assert(find("quick13446",all).count==0,"keep the depleted slot reserved until combat ends")
    C_Item.GetItemCount=previous
    C_Container=nil
end
current={aura(467,now+700),aura(21564,now+700),aura(17538,now+600),aura(1250948,now+25)}
trigger("UNIT_AURA","player")
assert(not find("thorns") and not find("fort") and not find("agi") and find("mp5").state=="soon")
current={aura(9910,now+5)}
trigger("UNIT_AURA","player")
assert(find("thorns").state=="soon" and find("agi") and find("mp5"))
now=now+6
trigger("UNIT_AURA","player")
assert(find("thorns").state=="missing" and find("food"))
dead=true;trigger("PLAYER_DEAD")
assert(find("food") and not find("quick13446"))
dead,fight=false,false;trigger("PLAYER_REGEN_ENABLED")
assert(find("thorns") and find("food"))


-- One unrelated restricted aura must not hide the rest of the list.
local secret={}
function issecretvalue(v) return rawequal(v,secret) end
local spellAuras={}
local restricted={}
local calls={}
C_Secrets={ShouldAurasBeSecret=function() return false end,
    ShouldSpellAuraBeSecret=function(id) return restricted[id]==true end}
C_UnitAuras.GetPlayerAuraBySpellID=function(id)
    assert(not restricted[id],"must not query hidden spells")
    calls[id]=(calls[id] or 0)+1
    return spellAuras[id]
end
current={{spellId=secret,expirationTime=secret}}
spellAuras[21564]=aura(21564,now+720)
fight=true;trigger("PLAYER_REGEN_DISABLED")
assert(find("thorns") and not find("fort"),"secret unrelated aura cannot block public reads")
spellAuras[9910]=aura(9910,now+10)
trigger("UNIT_AURA","player")
assert(find("thorns").state=="soon")
spellAuras[9910]=nil
restricted[9910]=true
trigger("UNIT_AURA","player")
assert(find("thorns") and find("thorns").state=="soon" and find("thorns").remaining==10,"keep a confirmed countdown")
C_Secrets.ShouldAurasBeSecret=function() return true end
restricted[9910]=nil
current={}
trigger("ADDON_RESTRICTION_STATE_CHANGED")
assert(find("thorns") and not find("fort"))
C_Secrets.ShouldSpellAuraBeSecret=nil
trigger("UNIT_AURA","player")
assert(not find("thorns") and find("thorns",all).state=="unknown")
C_Secrets=nil
current={{spellId=1234567,expirationTime=secret}}
trigger("UNIT_AURA","player")
assert(find("thorns") and find("thorns").state=="missing")
current={{spellId=9910,expirationTime=secret}}
trigger("UNIT_AURA","player")
assert(not find("thorns"))
fight=false;current={};trigger("PLAYER_REGEN_ENABLED")

-- Preserve only a proven personal deadline when combat hides a time or all
-- auras. A refresh, dispel, death or loading screen invalidates that history.
do
    local lookup=C_UnitAuras.GetPlayerAuraBySpellID
    C_UnitAuras.GetPlayerAuraBySpellID=nil
    current={aura(467,now+23)}
    trigger("UNIT_AURA","player")
    assert(find("thorns").remaining==23)
    now=now+1
    fight=true
    current={{spellId=467,expirationTime=secret}}
    trigger("PLAYER_REGEN_DISABLED")
    assert(find("thorns") and find("thorns").remaining==22,"ID visible, timer inaccessible")
    now=now+2
    current={{spellId=secret,expirationTime=secret}}
    trigger("UNIT_AURA","player")
    assert(find("thorns").remaining==20 and find("thorns").estimated)
    now=now+20
    trigger("UNIT_AURA","player")
    assert(not find("thorns") and not find("thorns",all).remaining,"an expired estimate is not a confirmed gap")
    current={aura(9910,now+30)}
    trigger("UNIT_AURA","player")
    assert(find("thorns").remaining==30)
    current={aura(9910,now+600)}
    trigger("UNIT_AURA","player")
    assert(not find("thorns"))
    current={}
    trigger("UNIT_AURA","player")
    assert(find("thorns").state=="missing" and not find("thorns").remaining)
    current={{spellId=secret,expirationTime=secret}}
    trigger("UNIT_AURA","player")
    assert(not find("thorns",all).remaining)
    for _,event in ipairs({"PLAYER_DEAD","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA"}) do
        current={aura(9910,now+25)}
        trigger("UNIT_AURA","player")
        current={{spellId=secret,expirationTime=secret}}
        dead=event=="PLAYER_DEAD"
        trigger(event)
        dead=false
        trigger("UNIT_AURA","player")
        assert(not find("thorns",all).remaining,event)
    end
    C_UnitAuras.GetPlayerAuraBySpellID=lookup
    fight=false;current={};trigger("PLAYER_REGEN_ENABLED")
end


B.DB().bar=false
B.ApplyEnabled()
assert(B.running and not hidden,"click bar off should not stop the combat reminder")
fight=true
trigger("PLAYER_REGEN_DISABLED")
assert(find("thorns") and find("fort"))
fight=false
B.DB().combatAlerts=false
B.ApplyEnabled()
assert(hidden and not B.running,"both off should preserve timer-only mode")
B.DB().combatAlerts=true
B.ApplyEnabled()
B.SetChoice("thorns",false)
fight=true;trigger("PLAYER_REGEN_DISABLED")
assert(not find("thorns") and find("fort"),"disabled spells must remain disabled")
fight=false;trigger("PLAYER_REGEN_ENABLED")

-- The first combat event can precede the lockdown flag. Keep the read-only
-- monitor through the next aura event and let the next real buff clear it.
B.DB().bar=true
B.ApplyEnabled()
local wasCombat
local render=B.Render
function B.Render(rows,visible,combat,...) wasCombat=combat;render(rows,visible,combat,...) end
trigger("PLAYER_REGEN_DISABLED")
assert(wasCombat and find("food") and find("agi"))
fight=true;alt=true
trigger("MODIFIER_STATE_CHANGED","LALT")
assert(find("food") and find("agi") and not find("quick13446"))
current={aura(1249523,now+900)}
trigger("UNIT_AURA","player")
assert(not find("food") and find("agi"))
current={};fight=false;alt=false;trigger("PLAYER_REGEN_ENABLED")
assert(not wasCombat and find("food"))
B.Render=render
B.SetChoice("thorns",nil)
B.Options().team=false
B.Invalidate()
fight=true;trigger("PLAYER_REGEN_DISABLED")
assert(find("thorns") and not find("fort"),"respect team opt-out")
fight=false;trigger("PLAYER_REGEN_ENABLED")
