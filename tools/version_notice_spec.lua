-- Isolate each copy of the addon, including its own clock and chat log.
local function client(version, channel, db, guild, registration, clock)
    local c={channel=channel,guild=guild,clock=clock or 10000000,chat={},sent={},events={},timers={},core={VERSION=version}}
    local frame={}
    function frame:SetScript(name,fn) assert(name=="OnEvent"); self.handle=fn end
    function frame:RegisterEvent(name) c.events[name]=true end
    function frame:UnregisterAllEvents() c.events={} end
    function c:event(name,...)
        if self.events[name] then frame:handle(name,...) end
    end
    function c:advance(seconds)
        local limit=self.clock+seconds
        for i=1,50 do
            table.sort(self.timers,function(a,b) return a.at<b.at end)
            local t=self.timers[1]
            if not t or t.at>limit then self.clock=limit;return end
            self.clock=table.remove(self.timers,1).at
            t.fn()
        end
        error("unexpected timer loop")
    end
    function c:receive(msg,where,prefix)
        self:event("CHAT_MSG_ADDON",prefix or self.prefix,msg,where or self.channel,"Other")
    end
    c.db=db or {versionNotices=true}
    local env=setmetatable({
        AllSetDB=c.db, CreateFrame=function()return frame end,
        LE_PARTY_CATEGORY_INSTANCE=2,
        IsInGroup=function(kind) if kind==2 then return c.channel=="INSTANCE_CHAT" end return c.channel~=nil end,
        IsInRaid=function()return c.channel=="RAID" end,
        IsInGuild=function()return c.guild end,
        UnitAffectingCombat=function()return c.combat or c.lag end,
        InCombatLockdown=function()return c.combat end,
        issecretvalue=function(v)return v=="secret" end,
        GetTime=function()return c.clock end,time=function()return math.floor(c.clock) end,
        C_Timer={After=function(delay,fn) table.insert(c.timers,{at=c.clock+delay,fn=fn}) end},
        DEFAULT_CHAT_FRAME={AddMessage=function(_,message) table.insert(c.chat,message) end},
        C_ChatInfo={
            RegisterAddonMessagePrefix=function(prefix) c.prefix=prefix;return registration or 0 end,
            SendAddonMessage=function(prefix,msg,where,...)
                assert(prefix==c.prefix and select("#",...)==0 and not c.combat)
                assert(msg==version or msg=="?"..version,"only send our own version")
                table.insert(c.sent,{msg,where})
            end,
        },
    },{__index=_G})
    setfenv(assert(loadfile("VersionCheck.lua")),env)("AllSet",c.core)
    c.core.ApplyVersionNotices()
    return c
end

local newer=client("2.5.10","PARTY")
newer:advance(30)
local older=client("2.5.9")
older:advance(10)
assert(#older.sent==0)
older.channel="PARTY"
for i=1,20 do older:event("GROUP_ROSTER_UPDATE") end
older:advance(10)
assert(#older.sent==1 and older.sent[1][1]=="?2.5.9" and older.sent[1][2]=="PARTY")
assert(newer.prefix==older.prefix)
for i=1,50 do newer:receive(older.sent[1][1]) end
newer:advance(10)
assert(#newer.sent==2 and newer.sent[2][1]=="2.5.10" and #newer.chat==0)
newer:receive("?2.5.8")
newer:advance(1)
assert(#newer.sent==2)
for i=1,50 do older:receive(newer.sent[2][1]) end
older:advance(10)
assert(#older.chat==1 and older.chat[1]:find("2.5.10",1,true) and older.chat[1]:find("2.5.9",1,true))
assert(#older.sent==1,"do not echo replies")
local reload=client("2.5.9","RAID",older.db,nil,nil,older.clock)
reload:advance(120)
reload:receive("2.5.10")
reload:advance(2)
assert(#reload.chat==0,"reload must not repeat the notice")
reload.core.PrintVersion()
assert(reload.chat[1]:find("2.5.10",1,true) and #reload.sent==1)
local updated=client("2.5.10","PARTY",older.db,nil,nil,reload.clock)
updated:advance(50)
assert(#updated.chat==0)
updated.core.PrintVersion()
assert(not updated.chat[1]:find("发现新版本",1,true))

local r=client("2.5.10","RAID",nil,true)
r:advance(30)
assert(#r.sent==2 and r.sent[1][2]~=r.sent[2][2])
for _,s in ipairs({"2.5.9","2.5.10","2.5.11-dev","02.5.11","99.99.99","secret","2.5.11|Hfoo","2.6.0\n",string.rep("8",200)}) do
    r:receive(s)
end
r:receive("3.0.0","WHISPER")
r:receive("2.6.0","RAID","other")
r:receive("2.6.0","RAID","secret")
r:advance(10)
assert(#r.chat==0 and #r.sent==2)
r.combat=true
r:receive("?2.6.0","GUILD")
r:receive("2.6.1")
r:receive("2.6.0")
r:advance(50)
assert(#r.chat==0)
r.combat=false
r.lag=true
r:event("PLAYER_REGEN_ENABLED")
r:advance(.1)
r.lag=false
r:advance(10)
assert(#r.chat==1 and r.chat[1]:find("2.6.1",1,true))
r:receive("3.0.0")
r:advance(30)
assert(#r.chat==1,"one automatic notice per session")
r.core.PrintVersion()
assert(r.chat[2]:find("3.0.0",1,true))
r:advance(31*86400)
r.core.PrintVersion()
assert(not r.chat[3]:find("3.0.0",1,true),"do not keep stale data")

local off=client("2.5.5","PARTY",nil,true)
off:receive("?2.4.3")
off:receive("?2.5.6")
off.db.versionNotices=false
off.core.ApplyVersionNotices()
off:advance(100)
assert(#off.sent==0 and #off.chat==0 and not next(off.events))
off.core.PrintVersion()
assert(off.chat[1]:find("关闭"))
off.db.versionNotices=true
off.channel="INSTANCE_CHAT"
off.guild=false
off.core.ApplyVersionNotices()
off:advance(20)
assert(#off.sent==1 and off.sent[1][2]=="INSTANCE_CHAT")
off:receive("?2.4.3")
off.channel=nil
off:event("GROUP_ROSTER_UPDATE")
off:advance(15)
assert(#off.sent==1,"do not answer after leaving the group")
local raid=client("2.5.9","RAID")
raid:advance(10)
raid:receive("?2.5.8")
raid:receive("2.5.9")
raid:advance(3)
assert(#raid.sent==1,"an equal or better answer suppresses duplicate raid replies")
raid:receive("?2.5.8")
raid.combat=true
raid:advance(3)
assert(#raid.sent==1)
raid.combat=false
raid:event("PLAYER_REGEN_ENABLED")
raid:advance(8)
assert(#raid.sent==2 and raid.sent[2][1]=="2.5.9")
for _,c in ipairs({client("2.6.0-dev","PARTY"),client("2.6.0","PARTY",nil,nil,3),
                  client("2.6.0","PARTY",{versionNotices=false})}) do
    c:advance(20)
    assert(#c.sent==0 and not next(c.events))
end
print("PASS: version discovery, private notices, validation, combat, reload, expiry and opt-out")
