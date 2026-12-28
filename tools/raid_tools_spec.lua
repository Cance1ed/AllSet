-- Exercise the actual audit and cooldown APIs with synthetic Forever units.
local G,B={UI={}},{ }
AllSetCore,AllSetDB=G,{buffManagerEnabled=true}
local now,combat,restricted=100,false,false
local members={
  player={class="DRUID",name="树",auras={{1126,0},{17538,3000},{17626,4000},{1249520,600}}},
  party1={class="PRIEST",name="光",auras={{1243,0},{17543,130}}},
  party2={class="MAGE",name="火",auras={{1459,0},{17539,110}}},
  party3={class="ROGUE",name="刀",auras={{10938,0}}},
  party4={class="PALADIN",name="圣",auras={},offline=true}}
local function fetch(u) return members[u] end
function UnitClass(u) return "职业",fetch(u).class end
function UnitLevel()return 60 end
function UnitExists(u)return members[u]~=nil end
function UnitName(u)return fetch(u).name,"" end
function UnitGUID(u)return "gid"..fetch(u).name end
function UnitIsUnit(a,b)return fetch(a)==fetch(b) end
function UnitIsConnected(u)return not fetch(u).offline end
function UnitIsVisible(u)return not fetch(u).far end
function UnitIsDeadOrGhost(u)return fetch(u).dead end
function GetNumGroupMembers()return 5 end
function IsInGroup()return true end
function IsInRaid()return false end
function GetTime()return now end
function InCombatLockdown()return combat end
function G.IsModuleEnabled(k)return k=="buffs" and AllSetDB.buffManagerEnabled end
local private={}
function issecretvalue(v)return rawequal(v,private) end
local scans=0
C_Secrets={ShouldAurasBeSecret=function()return restricted end}
C_UnitAuras={GetAuraDataByIndex=function(u,i)
    assert(not combat and not restricted)
    if i==1 then scans=scans+1 end
    local a=fetch(u).auras[i]
    if a then return {spellId=a[1],expirationTime=a[2]} end
end}
local function part(file) assert(loadfile("AllSet_Buffs/"..file..".lua"))("AllSet_Buffs",B) end
part("Catalog");part("Tracker");part("RaidChecks")
local R=B.Raid
local team=R.Roster()
local a=R.Audit(team,true)
assert(#team==5 and a.byKey.food.ok==1 and a.byKey.flask.ok==1 and a.byKey.elixir.ok==2)
assert(a.byKey.elixir.soon==1 and a.byKey.elixir.missing==2 and a.byKey.elixir.unknown==1)
assert(a.byKey.fort.ok==2 and a.byKey.intellect.total==4 and a.byKey.intellect.ok==1)
assert(a.byKey.protection.ok==1 and a.byKey.protection.soon==1)
assert(a.byKey.food.detail[5].state=="offline" and scans==4)
assert(#a.members==5 and a.members[1].missingText:find("耐力") and not a.members[1].missingText:find("药剂"))
assert(not a.members[4].missingText:find("奥术智慧") and a.members[5].state=="offline")
R.Config().checks.flask=false
assert(not R.Audit(team).members[2].missingText:find("合剂"))
R.Config().checks.flask=nil
R.Audit(team)
assert(scans==4,"no repeated roster scan for each category")
members.party2.auras={{1459,0},{private,0}}
R.Invalidate("party2")
a=R.Audit(team)
assert(scans==5 and a.byKey.intellect.ok==1 and a.byKey.food.unknown==2)
assert(a.byKey.food.detail[3].state=="unknown")
combat=true
assert(not R.Audit(team,true) and scans==5)
combat=false;restricted=true
assert(not R.Audit(team,true) and scans==5)
restricted=false
assert(R.AddCheck(999111))
members.player.auras={{999111,240}}
a=R.Audit(team,true)
assert(a.byKey.custom999111.ok==1)
R.RemoveCheck(999111)
assert(not R.Audit(team).byKey.custom999111)
print("PASS: group consumables, role filtering, protected data, cache and custom checks")
do
    local saved=members
    members={
        player={class="DRUID",name="树",auras={{1293742,3000},{1250985,200},{16326,2200},{1248421,600},{12174,1400},{8118,1550}}},
        party1={class="PRIEST",name="光",auras={{17624,108},{24382,900},{18194,1200},{1230124,3600},{1229513,3000}}},
        party2={class="MAGE",name="火",auras={{1302303,2200},{1302310,3000},{1248399,110}}},
        party3={class="ROGUE",name="刀",auras={{1302303,2700},{25804,900},{17543,300},{1250925,1100}}},
        party4={class="PALADIN",name="圣",auras={{private,500},{17629,private},{1250940,4000}}}}
    local roster=R.Roster()
    local data=R.Audit(roster,true)
    local rows=data.byKey
    assert(rows.scroll and not rows.scroll.enabled,"scroll usage is a separate opt-in requirement")
    assert(rows.scroll.ok==1 and rows.scroll.missing==3 and rows.scroll.unknown==1)
    assert(rows.scroll.detail[1].count==2 and rows.scroll.detail[1].effects[1].id==12174)
    assert(not data.members[2].missingText:find("卷轴"))
    assert(rows.scroll.detail[2].equivalent:find("耐力") and rows.scroll.detail[2].equivalent:find("智力"),
        "report equivalent stats without inventing a scroll")
    assert(rows.familiar.total==1 and rows.familiar.ok==1 and rows.familiar.detail[1].member.class=="MAGE")
    assert(not rows.familiar.enabled and rows.elixir.detail[3].state=="missing","a familiar is not a potion")
    assert(rows.flask.ok==2 and rows.flask.detail[2].state=="missing","exclude petrification")
    assert(rows.flask.detail[5].state=="ok" and rows.flask.detail[5].left==nil)
    assert(rows.elixir.ok==4 and rows.elixir.soon==1)
    assert(rows.elixir.detail[1].count==2 and rows.elixir.detail[1].left==100,"earliest distinct elixir first")
    assert(rows.food.ok==2 and rows.food.detail[4].state=="missing","alcohol is not Well Fed")
    assert(rows.food.detail[3].state=="eating" and rows.food.missing==1 and rows.food.unknown==2)
    R.Config().checks.scroll=true
    assert(R.Audit(roster).members[2].missingText:find("卷轴"))
    R.Config().checks.scroll=nil
    local function check(key,id)
        members.player.auras={{id,2000}}
        R.Invalidate("player")
        local entry=R.Audit(roster).byKey[key].detail[1]
        assert(entry.state=="ok" and entry.count==1 and entry.effects[1].id==id,key.." "..id)
    end
    for _,id in ipairs({17626,17627,17628,17629,1293740,1293741,1293742,1293743}) do check("flask",id) end
    for _,id in ipairs({8091,8094,8095,8096,8097,8098,8099,8100,8101,8112,8113,8114,
        8115,8116,8117,8118,8119,8120,12174,12175,12176,12177,12178,12179,1327754}) do check("scroll",id) end
    for _,id in ipairs({1250918,1250920,1250926,1250931,1250932,1250940,1250941,1250948,1250972,
        1250979,1250981,1250985,1250986,1310077,16323,16325,16326,16327,16329,24382,24383,24417,
        1327736,1327737,1327738,1327751,1327753,1328032}) do check("elixir",id) end
    for _,id in ipairs(B.byKey.food.auras) do check("food",id) end
    members.player.auras={{1248422,now+45},{1249520,now+900}}
    local meal=R.Audit(roster,true).byKey.food.detail[1]
    assert(meal.left==900 and meal.primary.id==1249520,"coverage timer must match the displayed effect")
    local many={{17628,700}}
    for i=2,128 do many[i]={800000+i,4000} end
    members.player.auras=many
    rows=R.Audit(roster,true).byKey
    assert(rows.food.detail[1].state=="unknown" and rows.flask.detail[1].state=="ok","bounded scans preserve positive hits")
    members=saved
    R.Invalidate()
    print("PASS: Forever flasks, elixirs, scrolls, class restrictions, food, expiry and incomplete scans")
end
local wire,chatLock={},false
C_ChatInfo={InChatMessagingLockdown=function()return chatLock end,
    RegisterAddonMessagePrefix=function() return true end,
    SendAddonMessage=function(p,m,channel) wire[#wire+1]={p,m,channel} end}
local selfCD=0
function IsPlayerSpell(id) return id==29166 end
C_Spell={GetSpellCooldown=function(id)
    if id==29166 then return {startTime=selfCD,duration=selfCD>0 and 360 or 0,isEnabled=true} end
end}
part("TeamCooldowns")
R.SetTeam(team)
local function status(unit,skill)
    return R.Cooldown(team.byUnit[unit],R.skillsByID[skill],now)
end
assert(status("player",29166)=="ready")
assert(status("player",20484)=="unlearned")
assert(status("party1",10060)=="unknown")
assert(R.RecordCast("party3",1768) and status("party3",1766)=="estimate")
assert(not R.RecordCast("party3",10060) and not R.RecordCast("party3",private))
assert(not R.RecordCast("target",10060))
local _,left=status("party3",1766)
assert(left==10)
now=now+12
assert(status("party3",1766)=="unknown","no false ready after estimated cooldown")
R.Send(true)
assert(#wire==1 and wire[1][3]=="PARTY" and #wire[1][2]<240)
assert(not wire[1][2]:find("gid") and wire[1][2]:find("29166=0"))
R.Send(false)
assert(#wire==1,"no identical broadcast burst")
selfCD=now
assert(status("player",29166)=="cooling")
local prefix=wire[1][1]
local function receive(text,sender,ch) return R.Receive(prefix,text,ch or "PARTY",sender or "光") end
assert(not receive("1;10060=75","路人") and not receive("1;10060=75","光","GUILD"))
assert(not receive("1;29166=0") and not receive("1;10060=999999") and not receive(private))
assert(receive("1;10060=75"))
local state,remaining,source=status("party1",10060)
assert(state=="cooling" and remaining==75 and source=="sync")
assert(not receive("1;10060=0;2139=0") and status("party1",10060)=="cooling","reject entire bad message")
chatLock=true
assert(status("party1",10060)=="paused")
assert(not receive("1;10060=0") and not R.RecordCast("party1",10060))
R.Send(true)
assert(#wire==1)
R.PauseCooldowns()
chatLock=false
assert(status("party1",10060)=="unknown","wait for fresh data on unlock")
assert(receive("1;10060=0"))
assert(status("party1",10060)=="ready")
now=now+55
assert(status("party1",10060)=="unknown","expire a stale ready report")
R.Config().sync=false
assert(not receive("1;10060=0"))
R.Send(true)
assert(#wire==1)
print("PASS: normalized rank IDs, owner cooldowns, bounded peer messages, expiry and restrictions")

do
    local previous=members
    members={player=previous.player,raid1=previous.player}
    for i=2,40 do members["raid"..i]={name="队员"..i,class="MAGE",auras={{1459,0}}} end
    IsInRaid=function()return true end
    GetNumGroupMembers=function()return 40 end
    local roster=R.Roster()
    assert(#roster==40 and roster.byUnit.raid1.me)
    scans=0
    local raid=R.Audit(roster,true)
    assert(raid.byKey.intellect.ok==39 and scans==40)
    R.Audit(roster)
    assert(scans==40)
    R.Invalidate("raid4");R.Audit(roster)
    assert(scans==41,"one aura change does not rescan the other 39 players")
    R.SetTeam(roster);R.Config().sync=true
    assert(not R.Receive(prefix,"1;10060=8","RAID","光"))
    assert(R.Receive(prefix,"1;11958=17","RAID","队员4"))
    assert(R.Cooldown(roster.byUnit.raid4,R.skillsByID[11958],now)=="cooling")
end

-- Drive the actual audit buttons and row tooltips independently of MRT.
do
    local function noop() end
    local function widget()
        local w={scripts={},shown=true}
        function w:SetScript(k,v) self.scripts[k]=v end
        function w:SetShown(v) self.shown=v end
        function w:IsVisible() return self.shown end
        function w:SetText(t) self.text=t end
        w.CreateTexture=widget
        return setmetatable(w,{__index=function(_,k) if k:find("^%u") then return noop end end})
    end
    CreateFrame=widget
    local ui=G.UI
    ui.MakeGlassCard,ui.MakeLabel,ui.MakeGlassInput=widget,widget,widget
    ui.MakeSectionTitle,ui.RegisterTitle=noop,noop
    ui.MakeButton=function() local w=widget();w.label=widget();return w end
    ui.MakeSwitch=widget
    B.Blessings={names={MAGE="法师"}}
    B.Time=function(s) return s.."s" end
    C_Spell.GetSpellName=function(id) return "光环"..id end
    members.player.auras={{1250918,now+1800},{17538,now+6},{12174,now+500}}
    members.raid2.offline=true
    members.raid3.far=true
    members.raid4.dead=true
    part("RaidPanels")
    R.audit.BuildSettings(widget())
    local p=R.audit.panel
    local function click(b) b.scripts.OnClick(b,"LeftButton") end
    R.Refresh(true)
    click(p.rows[2])
    assert(p.selected=="elixir")
    click(p.filters.soon)
    local first=p.items[1]
    assert(first.data.member.me and first.extra.text:find("光环17538") and not p.items[2].shown)
    local tips={}
    GameTooltip=widget()
    function GameTooltip:AddDoubleLine(s) tips[#tips+1]=s end
    first.scripts.OnEnter(first)
    assert(#tips==2 and tips[2]:find("光环1250918"))
    click(p.filters.unknown)
    assert(first.data.state=="far" and p.items[3].data.state=="offline" and not p.items[4].shown)
    click(p.filters.unknown)
    click(p.rows[3])
    assert(p.selected=="scroll" and p.rows[3].value.text:find("1 / 40"))
    click(p.filters.missing)
    assert(first.data.state=="missing")
    click(p.overview)
    assert(not p.selected)
    print("PASS: clickable raid filters, aura details and optional scroll coverage")
end
