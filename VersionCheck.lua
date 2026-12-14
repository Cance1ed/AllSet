-- Discovery is local to a guild or group. A join sends "?x.y.z"; only
-- newer clients answer, with their own "x.y.z". Never forward hearsay.
local _, G = ...
local PREFIX, DAY = "AllSetVer", 86400
local frame, registered, session, notified
local function rank(text)
    if type(text)~="string" or #text>11 then return end
    local a,b,c=text:match("^(%d+)%.(%d+)%.(%d+)$")
    a,b,c=tonumber(a),tonumber(b),tonumber(c)
    if not a or a<1 or a>99 or b>999 or c>999 or text~=a.."."..b.."."..c then return end
    return a*1000000+b*1000+c
end
local own=rank(G.VERSION)
local function plausible(n)
    return n and own and n>own and math.floor(n/1000000)<=math.floor(own/1000000)+1
end

local function known()
    local entry=AllSetDB.versionNotice
    if type(entry)=="table" and plausible(rank(entry.version)) and type(entry.seen)=="number"
        and entry.seen<=time() and time()-entry.seen<30*DAY then return entry end
    AllSetDB.versionNotice=nil
end

local function printLocal(text)
    local icon=G.LOGO_ICON and ("|T"..G.LOGO_ICON..":14:14|t ") or ""
    DEFAULT_CHAT_FRAME:AddMessage(icon.."|cff53d7f5All Set|r  "..text)
end
local function notice(v)
    printLocal("发现新版本 |cffffd100"..v.."|r（当前 "..G.VERSION.."），可通过插件管理器更新。")
end
function G.PrintVersion()
    local current="当前版本 "..G.VERSION.."。"
    if not AllSetDB.versionNotices then return printLocal(current.."新版本提醒已关闭。") end
    if not session then return printLocal(current.."版本通信暂不可用。") end
    local entry=known()
    if entry then return notice(entry.version) end
    printLocal(current.."暂未从公会或队友处收到更高版本号。")
end

local function fighting()
    return InCombatLockdown() or UnitAffectingCombat("player")
end
local function scheduleNotice(delay)
    local s=session
    if notified or s.pending or InCombatLockdown() then return end
    local latest=known()
    if not latest or type(latest.told)=="number" and time()-latest.told<DAY then return end
    s.pending=true
    C_Timer.After(delay,function()
        s.pending=nil
        if session~=s or fighting() then return end
        local entry=known()
        if not entry then return end
        notice(entry.version)
        entry.told,notified=time(),true
    end)
end

local function groupChannel()
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

-- Stagger replies so the first equal or newer response can silence the rest.
-- A single timer per channel also coalesces bursts of joins in a large raid.
local function scheduleSend(channel,slot)
    if slot.timer or not slot.message or InCombatLockdown() then return end
    local delay=1+math.random()*3
    if slot.message==G.VERSION then delay=math.max(0.5+math.random()*2,(slot.nextReply or 0)-GetTime()) end
    slot.timer=true
    C_Timer.After(delay,function()
        slot.timer=nil
        if not session or session.channels[channel]~=slot or not slot.message or fighting() then return end
        if channel=="GUILD" then
            if not IsInGuild() then return end
        elseif groupChannel()~=channel then return end
        local message=slot.message
        slot.message=nil
        if message==G.VERSION then slot.nextReply=GetTime()+30 end
        pcall(C_ChatInfo.SendAddonMessage,PREFIX,message,channel)
    end)
end
local function membership()
    local channels,group=session.channels,groupChannel()
    for ch in pairs(channels) do
        if ch~="GUILD" and ch~=group then channels[ch]=nil end
    end
    if group and not channels[group] then
        channels[group]={message="?"..G.VERSION}
        scheduleSend(group,channels[group])
    end
    if not IsInGuild() then
        channels.GUILD=nil
    elseif not channels.GUILD then
        channels.GUILD={message="?"..G.VERSION}
        scheduleSend("GUILD",channels.GUILD)
    end
end

local function receive(prefix,payload,channel)
    if issecretvalue and issecretvalue(prefix) or prefix~=PREFIX then return end
    if issecretvalue and (issecretvalue(channel) or issecretvalue(payload)) then return end
    local slot=session.channels[channel]
    if not slot or type(payload)~="string" or #payload>12 then return end
    local query=payload:sub(1,1)=="?"
    local v=query and payload:sub(2) or payload
    local n=rank(v)
    if not n then return end
    if n<own then
        if query and not slot.message then
            slot.message=G.VERSION
            scheduleSend(channel,slot)
        end
        return
    end
    if n~=own and not plausible(n) then return end
    if slot.message==G.VERSION then slot.message=nil end
    if n==own then return end
    local prior=known()
    if not prior or n>rank(prior.version) then
        AllSetDB.versionNotice={version=v,seen=time()}
    elseif prior.version==v then
        prior.seen=time()
    end
    scheduleNotice(2)
end

local function onEvent(_,event,...)
    if event=="CHAT_MSG_ADDON" then return receive(...) end
    if event=="PLAYER_REGEN_ENABLED" then
        for channel,slot in pairs(session.channels) do scheduleSend(channel,slot) end
        if AllSetDB.versionNotice then scheduleNotice(2) end
    else
        membership()
    end
end

function G.ApplyVersionNotices()
    if not AllSetDB.versionNotices then
        session=nil
        if frame then frame:UnregisterAllEvents() end
        return
    end
    if session or not own or not C_ChatInfo or not C_ChatInfo.SendAddonMessage
        or not C_ChatInfo.RegisterAddonMessagePrefix or not C_Timer or not C_Timer.After then return end
    if not registered then
        local ok,result=pcall(C_ChatInfo.RegisterAddonMessagePrefix,PREFIX)
        if not ok or result==false or type(result)=="number" and result>1 then return end
        registered=true
    end
    session={channels={}}
    frame=frame or CreateFrame("Frame")
    frame:SetScript("OnEvent",onEvent)
    for _,event in ipairs({"CHAT_MSG_ADDON","GROUP_ROSTER_UPDATE","PLAYER_GUILD_UPDATE","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED"}) do
        frame:RegisterEvent(event)
    end
    membership()
    scheduleNotice(8)
end
