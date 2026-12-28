-- Test actual recommendation, aura checks and secure bindings with a simulated client.
local G,B={UI={}},{ }
local spec,level,main,off,stock,learn,units,now,combat
function GetTime()return now end
function UnitClass(u) local c=units[u] and units[u].class or spec:match("^%u+"); return c,c end
function UnitLevel()return level end
function IsInInstance()return false,"none" end
function InCombatLockdown()return combat end
function UnitIsDeadOrGhost(u)return units[u] and units[u].dead or false end
function IsPlayerSpell(id)return learn[id] end
function GetInventoryItemID() end
function GetNumGroupMembers()return units.party1 and 3 or 0 end
function UnitExists(u)return units[u]~=nil end
function UnitIsUnit(a,b)return a==b end
function UnitIsConnected()return true end
function UnitGUID(u)return units[u] and units[u].guid end
function UnitName(u)return u end
C_Item={GetItemCount=function(id)return stock[id] or 0 end,GetItemInfoInstant=function(id)return id,nil,nil,nil,id end}
C_UnitAuras={GetAuraDataByIndex=function(u,i) return units[u] and units[u][i] end}
for _,file in ipairs({"Modules","Gear","Data_Prep","Prep","SupplyPlan","AllSet_Supplies/LevelingAlchemy","AllSet_Supplies/Ranking"}) do
    assert(loadfile(file..".lua"))("AllSet",G)
end
for _,file in ipairs({"Catalog","Tracker","Support","Display"}) do
    assert(loadfile("AllSet_Buffs/"..file..".lua"))("AllSet_Buffs",B)
end
G.DetectBestGearSpecKey=function()return spec end
G.DetectPrepSpecKey=function()return spec end
G.DetectBestProfileKey=function()return G.PREP_SPEC_BY_KEY[spec].profileKey end
G.RaidWeaponHands=function()return main,off end
local function setup(key,lv,bag,pack)
    AllSetDB,AllSetGlobalDB={buffManagerEnabled=true},{}
    now,combat,units=100,false,{player={guid="one"}}
    spec,level,stock,learn=key,lv,bag or {},{}
    main,off="sharp",nil
    G.equipped={[15]={classID=2,subClassID=7}}
    G.prepActivePack={key="test",itemSet=pack or {}}
    B.ClearRoster()
end
local function show(id,auras,hands)
    local plan=B.Plan()
    local all=B.Evaluate(plan,auras or B.ReadAuras("player"),hands or {},now)
    for _,r in ipairs(B.Visible(all,combat,false,{})) do
        if id==r.key or id==r.item then return r end
    end
end
local function attrs(r)
    local t={}
    B.Bind({SetAttribute=function(_,k,v)t[k]=v end},r)
    return t
end
setup("ROGUE:combat",46,{[8927]=1,[8926]=5,[8984]=4,[3775]=1})
off="sharp"
assert(show("poison16") and show("poison16").item==8926,"highest usable instant poison")
assert(show("poison17").item==8984 and attrs(show("poison17"))["target-slot1"]==17)
assert(not show("poison16",{}, {[16]={[623]=900}}))
level=60; G.prepActivePack.itemSet={[8928]=true,[20844]=true}
assert(show("poison16").item==8927 and show("poison17").item==8984)
B.SetChoice("poison17",3775)
assert(show("poison17").item==3775)
off=nil
assert(not show("poison17"))
print("poisons")
setup("MAGE:fire",46,{[277483]=1,[277497]=3,[277489]=2})
assert(show("infuse") and show("infuse").item==277489,"use sword infusion")
assert(show("familiar").item==277483 and not show("familiar",{[1302285]=500}))
G.equipped[15].subClassID=10
assert(show("infuse").item==277497)
level=60; G.prepActivePack.itemSet={[277500]=true,[277493]=true}
assert(show("infuse").item==277497 and show("familiar").item==277483)
G.equipped[15].subClassID=15;stock[275067]=2
assert(show("infuse").item==275067)
stock[277483]=nil;stock[275069]=1
assert(not show("familiar",{[1296202]=now+900}))
setup("WARLOCK:affliction",49,{[13602]=1,[13700]=1})
assert(show("imbue").item==13602 and not show("imbue",{}, {[16]={[8060]=900}}))
level=60;G.prepActivePack.itemSet={[13603]=true}
assert(show("imbue").item==13602)
setup("WARLOCK:destruction",46,{[13700]=1,[13602]=1})
assert(show("imbue").item==13700)
print("class items")
setup("WARRIOR:arms",60)
learn[25289]=true
assert(not show("shout",{[25289]=now+179}),"fresh Battle Shout")
assert(show("shout",{[25289]=now+20}).state=="soon")
B.Options().shortSeconds=10
assert(not show("shout",{[25289]=now+11}))
setup("PALADIN:holy",60)
learn[19746]=true
units.player[1]={spellId=10293,sourceUnit="party1",expirationTime=0}
assert(show("aura"),"another paladin's aura")
units.player[2]={spellId=19746,sourceUnit="player",expirationTime=0}
assert(not show("aura"))
setup("HUNTER:marksmanship",60)
learn[13165]=true;learn[13159]=true;learn[415423]=true
units.player[1]={spellId=13159,sourceUnit="party1",expirationTime=0}
assert(show("aspect"),"another hunter's pack")
assert(not show("aspect",{[469145]=0}))
B.SetChoice("aspect",13165)
assert(show("aspect",{[13159]=0}) and not show("aspect",{[14318]=0}))
setup("MAGE:frost",60)
learn[22783]=true;learn[10220]=true
B.SetChoice("mageArmor",22783)
assert(show("mageArmor",{[10220]=0}) and not show("mageArmor",{[6117]=0}))
setup("SHAMAN:restoration",60)
learn[408510]=true;learn[10432]=true
B.SetChoice("shield",408510)
assert(show("shield",{[10432]=0}) and not show("shield",{[408510]=now+500}))
print("families")
setup("DRUID:balance",46,{[3383]=1,[4419]=2})
assert(show(4419) and not show(3383),"prefer 12 intellect to 3")
stock[4419]=nil
assert(not show(3383,{[8098]=now+900}))
assert(show(3383,{[8098]=now+70}).state=="soon")
stock[4419]=1
assert(show(4419,{[3166]=now+500}),"weaker active elixir")
B.SetChoice("int",3383)
assert(show(3383) and not show(4419))
B.SetChoice("int",nil)
stock={[13447]=3,[4424]=2,[4419]=3}
assert(show(13447) and not show(4424) and not show(4419))
assert(not show(13447,{[10157]=now+900,[27841]=now+900}),"both stats covered")
assert(show(13447,{[10157]=now+900}),"spirit still useful")
level=55;stock={[250328]=1}
assert(show(250328),"caster with no alternative")
assert(not show(250328,{[1250918]=now+900}))
assert(not show(250328,{[10157]=now+900}),"only count useful caster attributes")
setup("WARRIOR:arms",60,{[227286]=2},{[21151]=true})
assert(show(227286) and not show(227286,{[460332]=now+1000}))
print("stats")
setup("DRUID:balance",60)
learn[9885],learn[21850]=true,true
units.player[1]={spellId=9885,expirationTime=now+1200}
units.party1={class="ROGUE",guid="first"}
units.party2={class="WARRIOR",guid="second"}
C_Spell={IsSpellInRange=function(_,u)return not units[u].far end}
local r=show("wild")
assert(r and r.unit=="party1" and r.missingCount==2,"self is buffed but two in-range allies are missing")
assert(attrs(r).unit=="party1" and attrs(r).spell1==9885)
assert(B.ValidTarget(r))
units.party1.guid="someone else"
assert(not B.ValidTarget(r))
B.ClearRoster()
B.Options().groupCast=true
assert(show("wild").spell==21850)
units.party1.far=true
B.ClearRoster()
assert(show("wild").unit=="party2" and show("wild").spell==9885)
units.party2.dead=true
B.ClearRoster()
assert(not show("wild"))
units.party2.dead=false
B.ClearRoster()
combat=true
assert(not show("wild"),"combat must not create a teammate cast")
combat=false
B.Options().teamGaps=false
assert(not show("wild"))
print("team")
setup("PALADIN:holy",60)
learn[1328548],learn[20375],learn[20154]=true,true,true
assert(not show("seal") and not show("oath"))
B.SetChoice("seal",20375)
assert(show("seal",{[20154]=0}) and not show("seal",{[20375]=now+28}))
units.party1={class="WARRIOR",guid="tank"}
B.SetChoice("oath",true)
assert(show("oath") and not attrs(show("oath")).type1)
units.party1[1]={spellId=1328548,sourceUnit="player",expirationTime=now+900}
B.ClearRoster()
assert(not show("oath"))
setup("WARLOCK:demonology",60)
learn[18788],learn[19028],learn[20757]=true,true,true
units.pet={guid="pet"}
B.SetChoice("link",true)
assert(show("link") and not show("link",{[25228]=0}))
B.SetChoice("sacrifice",true)
assert(not show("link") and show("sacrifice") and not attrs(show("sacrifice")).type1)
assert(not show("sacrifice",{[18789]=now+400}))
B.SetChoice("soulstone",true)
assert(show("soulstone") and attrs(show("soulstone")).spell1==20757)
stock[16896]=1
assert(show("soulstone") and not attrs(show("soulstone")).type1)
setup("MAGE:fire",46)
learn[3552],learn[759]=true,true
B.SetChoice("manaGem",true)
assert(show("manaGem") and attrs(show("manaGem")).spell1==3552)
stock[5513]=1
assert(not show("manaGem"))
print("support")
setup("HUNTER:beastmastery",46)
learn[6991]=true
units.pet={guid="pet"}
C_PetInfo={GetPetHappiness=function()return 2 end}
assert(not show("feedPet"))
B.SetChoice("feedPet",true)
assert(show("feedPet") and not attrs(show("feedPet")).type1)
C_PetInfo.GetPetHappiness=function()return 3 end
assert(not show("feedPet"))
setup("ROGUE:subtlety",52)
learn[1856]=true
function IsResting() return true end
B.SetChoice("powder",true)
assert(show("powder") and not attrs(show("powder")).type1)
stock[5140]=1;assert(not show("powder"))
setup("DRUID:balance",48,{[281371]=1})
learn[1225469]=true
C_Spell.GetSpellCooldown=function()return {startTime=0,duration=0}end
B.SetChoice("study",true)
assert(show("study") and attrs(show("study")).spell1==1225469)
C_Spell.GetSpellCooldown=function()return {startTime=50,duration=1000}end
assert(not show("study"))
B.SetChoice("awareness",true)
assert(show("awareness") and attrs(show("awareness")).item1=="item:281371")
assert(not show("awareness",{[1297774]=now+7200}))
setup("SHAMAN:enhancement",52)
learn[10614]=true
B.SetChoice("windTotem",true)
assert(show("windTotem") and not show("windTotem",{[10612]=now+200}))
print("extras")
setup("DRUID:restoration",60)
learn[9910]=true
units.party1={class="MAGE",guid="caster"}
units.party2={class="WARRIOR",guid="tank"}
function UnitGroupRolesAssigned(u)return u=="party2" and "TANK" or "DAMAGER" end
B.Options().thornsTank=true
assert(show("thorns").unit=="party2","thorns prioritizes real tank")
units.party2[1]={spellId=9910,expirationTime=now+590}
B.ClearRoster()
assert(not show("thorns"))
setup("PRIEST:holy",60)
learn[10958]=true
assert(not show("shadowWard"))
B.SetChoice("shadowWard",10958)
assert(show("shadowWard") and not show("shadowWard",{[27683]=now+700}))
setup("SHAMAN:elemental",60)
learn[16362],learn[16342]=true,true
B.RememberCast(16342)
assert(show("shaman").spell==16342)
B.SetChoice("shaman",16362)
assert(show("shaman").spell==16362)
print("rules")
setup("ROGUE:combat",46,{[287980]=3})
assert(show(287980) and show(287980).slot==16)
assert(not show(287980,{}, {[16]={[2506]=now+900}}))
setup("MAGE:arcane",46,{[287979]=2})
main="blunt"
assert(show(287979) and not show(287979,{}, {[16]={[2626]=now+900}}))
setup("WARRIOR:arms",20,{[287978]=2})
assert(show(287978))
main="blunt"
assert(not show(287978))
setup("MAGE:fire",46,{[217398]=1})
assert(show(217398) and not show(217398,{[439959]=now+900}))
print("variants")
setup("HUNTER:survival",52)
learn[1130]=true
units.target={guid="t",class="NONE"}
function UnitClassification()return "elite" end
function UnitCanAttack()return true end
B.SetChoice("huntMark",true)
assert(show("huntMark") and not attrs(show("huntMark")).type1)
units.target[1]={spellId=1213268}
assert(not show("huntMark"))
assert(B.SupportEvents and B.SupportEvents.PLAYER_TARGET_CHANGED)
setup("MAGE:fire",60,{[277497]=1},{[277500]=true})
G.equipped[15].subClassID=10
Enum={WeaponSlot={MainHand=0,OffHand=1},ItemEnchantType={Temporary=1,Imbue=2}}
C_Item.GetWeaponEnchantInfo=function()return {{hasEnchant=true,enchantType=2,enchantID=9131,timeLeft=900000}} end
local _,hands=B.Snapshot(now)
assert(not show("infuse",{},hands),"an active main-hand infusion outside the old ID range")
C_Item.GetWeaponEnchantInfo=function()return {{hasEnchant=true,enchantType=1,enchantID=2626,timeLeft=900000}} end
_,hands=B.Snapshot(now)
assert(show("infuse",{},hands),"wizard oil is not an infusion")
print("events and enchants")
setup("WARLOCK:affliction",60,{}, {[13603]=true})
learn[17728]=true
B.SetChoice("makeStone",true)
assert(show("makeStone") and not show("imbue"),"do not show both create and missing weapon stone")
stock[13602]=1
assert(not show("makeStone") and show("imbue").item==13602)
combat=true
assert(not show("makeStone"))
setup("HUNTER:survival",50)
learn[13165]=true
units.player[1]={spellId=13159,sourceUnit="party1",expirationTime=0}
units.player[2]={spellId=13165,sourceUnit="player",expirationTime=0}
assert(not show("aspect"))
setup("MAGE:arcane",60)
learn[10157]=true
units.player[1]={spellId=10157,expirationTime=now+900}
units.party1={guid="a",class="ROGUE"}
units.party2={guid="b",class="PRIEST"}
local ally=assert(show("intellect"))
assert(ally.unit=="party2" and ally.missingCount==1)
units.party2[1]={spellId=23028,expirationTime=now+800}
assert(not B.ValidTarget(ally),"do not cast after someone else filled a gap")
print("safety")

setup("PRIEST:discipline",55)
B.SetChoice("mooncloth",true)
C_TradeSkillUI={IsTradeSkillReady=function() return true end,GetRecipeInfo=function()return {learned=true} end,
    GetRecipeCooldown=function()return 0 end}
assert(show("mooncloth") and not attrs(show("mooncloth")).type1)
C_TradeSkillUI.GetRecipeCooldown=function()return 500 end
assert(not show("mooncloth"))
C_TradeSkillUI.GetRecipeCooldown=function()return 0 end
C_TradeSkillUI.IsTradeSkillLinked=function()return true end
assert(not show("mooncloth"))
setup("MAGE:fire",60)
learn[2383]=true
B.SetChoice("tracking",true)
C_Minimap={GetNumTrackingTypes=function()return 1 end,GetTrackingInfo=function()return {spellID=2383,active=true} end}
assert(not show("tracking"))
C_Minimap.GetTrackingInfo=function()return {spellID=2383,active=false} end
assert(show("tracking") and attrs(show("tracking")).spell1==2383)
print("profession and tracking")

-- Teammates are only reread when their auras change.
local watcher
function CreateFrame()
    watcher={events={}}
    function watcher:SetScript(_,fn) self.fire=fn end
    function watcher:RegisterEvent(e) self.events[e]=true end
    function watcher:UnregisterAllEvents() self.events={} end
    return watcher
end
C_Spell={IsSpellInRange=function() return true end}
setup("DRUID:balance",60)
learn[9885]=true
units.player[1]={spellId=9885,expirationTime=now+3000}
units.party1={class="ROGUE",guid="first",{spellId=9885,expirationTime=now+3000}}
units.party2={class="WARRIOR",guid="second",{spellId=9885,expirationTime=now+3000}}
local scans,readAura={},C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex=function(u,i,f)
    if i==1 then scans[u]=(scans[u] or 0)+1 end
    return readAura(u,i,f)
end
local function changed(u) watcher.fire(watcher,"UNIT_AURA",u) end
local function check() now=now+4.05;scans={};return show("wild") end
assert(not check() and scans.party1==1 and scans.party2==1 and watcher.events.UNIT_AURA)
assert(not check() and not scans.party1 and not scans.party2,"unchanged teammates must not be reread")
units.party2[1]=nil;changed("party2");changed("nameplate3")
local gap=assert(check())
assert(gap.unit=="party2" and scans.party2==1 and not scans.party1,"reread only the teammate that changed")
units.party2[1]={spellId=9885,expirationTime=now+3000};changed("party2")
assert(not check())
units.party1.guid="replacement";units.party1[1]=nil
assert(check().unit=="party1","a different player in the same slot")
units.party1.dead=true
assert(not check())
units.party1.dead=false;units.party1[1]={spellId=9885,expirationTime=now+3000}
assert(not check() and scans.party1==1,"reread after a resurrection")
units.party1[1]=nil
now=now+30
assert(check().unit=="party1","a missed event is caught by the slow full pass")
combat=true;changed("party1")
assert(not next(watcher.events),"stop listening to the whole group in combat")
combat=false
assert(check() and scans.party2==1 and watcher.events.UNIT_AURA)
B.ClearRoster()
assert(not next(watcher.events))
print("teammate rereads")
