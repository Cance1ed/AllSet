local _,B=...
local R,G=B.Raid,AllSetCore
local listener=CreateFrame("Frame")
local active,grouped,paused,generation=false,false,false,0
local ticker,heartbeat,pending,queued,join
local function stop(timer)
    if timer then timer:Cancel() end
end
local function tick()
    if not active then return end
    if R.popup and R.popup:IsShown() and R.closeAt and GetTime()>=R.closeAt then R.popup:Hide() end
    if not R.ShowingCheck() and not R.ShowingSkills() then stop(ticker);ticker=nil;return end
    R.Refresh()
end
function R.Wake()
    if active and not ticker and C_Timer and C_Timer.NewTicker and (R.ShowingCheck() or R.ShowingSkills()) then
        ticker=C_Timer.NewTicker(1,tick)
    end
end
local function later(delay,fn)
    local sequence=generation
    if not C_Timer or not C_Timer.After then return fn() end
    C_Timer.After(delay,function() if active and sequence==generation then fn() end end)
end
local function scheduleSend(delay)
    if pending or not grouped or R.Config().sync==false then return end
    pending=true
    later(delay,function()
        pending=nil
        if grouped and not R.Paused() then R.Send(false) end
    end)
end
local function groupEvents(on)
    for _,key in ipairs({"UNIT_SPELLCAST_SUCCEEDED","CHAT_MSG_ADDON","UNIT_AURA"}) do
        if on and (key~="CHAT_MSG_ADDON" or R.Config().sync~=false and R.Register()) then
            pcall(listener.RegisterEvent,listener,key)
        else pcall(listener.UnregisterEvent,listener,key) end
    end
end
function R.UpdateTeam()
    local previous=R.team
    local team=R.Roster()
    R.SetTeam(team)
    if not active then return end
    local was=grouped
    grouped=#team>1
    if not grouped then
        R.PauseCooldowns()
        if R.popup then R.popup:Hide() end
    end
    if grouped~=was then groupEvents(grouped) end
    if grouped and R.Config().sync~=false then
        if not heartbeat and C_Timer and C_Timer.NewTicker then
            heartbeat=C_Timer.NewTicker(30,function()if active and grouped then R.Send(true) end end)
        end
        if not previous or not was or #previous~=#team then scheduleSend(.8) end
    elseif heartbeat then stop(heartbeat);heartbeat=nil end
    if grouped and R.Config().hud then R.OpenHUD()
    elseif R.hud then R.hud:Hide() end
    R.Wake()
end
local function repaint()
    if queued or not (R.ShowingSkills() or R.ShowingCheck()) then return end
    queued=true
    later(.22,function() queued=nil;R.Refresh() end)
end
function R.OnEvent(_,event,a,b,c,d)
    if not active then return end
    if event=="UNIT_AURA" then
        if not InCombatLockdown() and R.Public(a) and a and R.team and R.team.byUnit[a] and R.ShowingCheck() then
            R.Invalidate(a)
            if a~="player" and R.team.byUnit[a].me then R.Invalidate("player") end
        end
        return
    elseif event=="CHAT_MSG_ADDON" then
        if R.Receive(a,b,c,d) then repaint() end
        return
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
        if R.RecordCast(a,c) then
            if R.team.byUnit[a].me then scheduleSend(2.1) end
            repaint()
        end
        return
    elseif event=="GROUP_ROSTER_UPDATE" then
        if join then return end
        join=true
        later(.35,function() join=nil;R.UpdateTeam();R.Invalidate();R.Refresh() end)
        return
    elseif event=="READY_CHECK" then
        if R.Config().auto~=false then
            R.ShowReady(false)
            if R.Public(b) and type(b)=="number" and b>0 then R.closeAt=GetTime()+math.min(90,b+6) end
        end
        return
    elseif event=="READY_CHECK_FINISHED" then
        R.closeAt=GetTime()+6
        return
    end
    if event=="PLAYER_REGEN_DISABLED" and R.popup then R.popup:Hide() end
    if event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_REGEN_ENABLED" then
        R.Invalidate();R.UpdateTeam()
    end
    local locked=R.Paused()
    if locked and not paused then R.PauseCooldowns() end
    if not locked and (paused or event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_ENTERING_WORLD" or event=="SPELLS_CHANGED") then
        scheduleSend(1)
    end
    paused=locked
    repaint()
end
listener:SetScript("OnEvent",R.OnEvent)
function R.Apply()
    generation=generation+1
    active=G.IsModuleEnabled("buffs")
    listener:UnregisterAllEvents()
    stop(ticker);stop(heartbeat)
    ticker,heartbeat,pending,queued,join=nil,nil,nil,nil,nil
    grouped=false
    R.Invalidate()
    if not active then
        R.PauseCooldowns()
        if R.popup then R.popup:Hide() end
        if R.hud then R.hud:Hide() end
        R.team=nil
        return
    end
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","GROUP_ROSTER_UPDATE","READY_CHECK","READY_CHECK_FINISHED",
        "PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","ADDON_RESTRICTION_STATE_CHANGED","SPELLS_CHANGED"}) do
        pcall(listener.RegisterEvent,listener,event)
    end
    paused=R.Paused()
    R.UpdateTeam()
    R.Refresh(true)
end
