local addon,B=...
local G=AllSetCore
local P=B.Blessings
local V=B.WorldVoice
local listener=CreateFrame("Frame")
local timer,queued,dirty,plan,watched=nil,nil,true,nil,{}
B.muted={}

local function cancel()
    if timer then timer:Cancel();timer=nil end
end

local enteredCombat,voiceOnly
local thornsExpires
local stockChanged,hasQuick,hasWeapon=false,false,false
local talentEvents={ACTIVE_TALENT_GROUP_CHANGED=true,PLAYER_SPECIALIZATION_CHANGED=true,
    PLAYER_TALENT_UPDATE=true,TRAIT_CONFIG_UPDATED=true,TRAIT_CONFIG_CREATED=true,CHARACTER_POINTS_CHANGED=true}
local function refresh()
    cancel()
    if not B.running then
        if voiceOnly then
            local delay=V.Update(V.Eligible() and B.ReadAuras("player") or {},GetTime())
            if delay and C_Timer and C_Timer.NewTimer then
                timer=C_Timer.NewTimer(math.max(.2,delay+.05),refresh)
            end
            if V.panel and V.panel:IsVisible() then V.RefreshSettings() end
        end
        return
    end
    local combat=enteredCombat or InCombatLockdown()
    local dead=UnitIsDeadOrGhost("player")
    local mode=B.Mode()
    if mode~=B.activeMode then dirty=true end
    if not dirty and not combat and mode=="level" and B.Level()<60 then
        -- Login/zone transitions may produce a cooldown event before a
        -- normal bag event. Only rebuild the plan when ownership changed.
        local bag=B.catalog and B.catalog[1]
        if bag and bag.key=="sleepingBag" and (bag.count>0)~=(B.Count(bag.item)>0) then dirty=true end
    end
    if dirty and not combat then
        if B.activeMode~=mode then watched={} end
        B.activeMode=mode
        if mode=="raid" and not G.prepActivePack and G.RefreshRaidSupplies then G.RefreshRaidSupplies() end
        plan,B.catalog=B.Plan()
        thornsExpires=nil
        dirty=false
        local active={}
        hasQuick,hasWeapon=false,false
        local stockOnly=B.Options().stockOnly
        local muted=B.Mutes()
        for _,r in ipairs(plan) do
            if not muted[r.key] and not (stockOnly and r.item and r.count==0) then
                active[#active+1]=r
                if r.group.quick then hasQuick=true end
                if r.slot or r.key=="makeStone" then hasWeapon=true end
            end
        end
        plan=active
        if B.SupportSubscriptions then B.SupportSubscriptions(listener,plan) end
    end
    if not plan then return end
    -- The combat plan is frozen. Refresh quantities only when bags change,
    -- not on every aura event or countdown tick.
    if combat and stockChanged then
        for _,entry in ipairs(plan) do
            if entry.item then entry.count=B.Count(entry.item) end
        end
    end
    stockChanged=false
    local now=GetTime()
    local a,hands=B.Snapshot(now)
    local all=B.Evaluate(plan,a,hands,now)
    if not combat then watched={} end
    local delay=V and V.Update(a,now)
    local cfg=B.Options()
    local threshold=B.Threshold(cfg)
    if P and not combat then
        P.last=B.DB().bar~=false and not dead and P.Enabled() and P.Survey() or nil
        if P.last and #P.last.members>1 then delay=math.min(delay or 2,2) end
        if P.last then
            for _,member in ipairs(P.last.members) do
                if member.remaining then
                    local left=member.remaining-P.last.threshold
                    if left>0 then delay=math.min(delay or left,left) end
                end
            end
        end
    end
    for index,r in ipairs(all) do
        -- Keep only the player's last observed expiration. Never start a
        -- guessed duration from a cast, a teammate or a missing reminder.
        if r.key=="thorns" then
            if dead or r.recipient or r.missingCount or (r.unit and r.unit~="player") then
                thornsExpires=nil
            elseif r.state=="unknown" or r.hiddenTime then
                if combat and thornsExpires and thornsExpires>now then
                    r.expires,r.remaining,r.estimated=thornsExpires,thornsExpires-now,true
                    r.state=r.remaining<=r.warn and "soon" or "active"
                elseif not combat or (thornsExpires and thornsExpires<=now) then
                    thornsExpires=nil
                end
            else
                thornsExpires=r.expires and r.expires>now and r.expires or nil
            end
        end
        -- The combat plan keeps its order. An unavailable read must not
        -- erase a previously observed, still-running Well Rested timer.
        if combat and not dead and r.key=="sleepingBag" and r.state=="unknown" and r.count>0 then
            local last=B.rows and B.rows[index]
            if last and last.key==r.key and last.expires and last.expires>now
                and (not r.expires or r.expires==last.expires)
                and (last.state=="soon" or last.state=="partial") then
                r.expires,r.remaining=last.expires,last.expires-now
                r.stacks,r.state=last.stacks,last.state
            end
        end
        if r.expires then watched[r.key]=true end
        if combat and not dead and r.group.quick and r.item and r.count>0
            and B.DB().bar~=false and B.DB().combatAlerts~=false then
            local cd=B.ItemCooldown(now,r.item)
            if cd and cd>0 then r.cooldown=cd end
        end
        local left=r.cooldown or r.remaining
        if r.recheck then
            delay=math.min(delay or r.recheck,r.recheck)
        end
        if r.progressEnd then
            local wait=r.progressEnd-now
            if wait>0 then delay=math.min(delay or wait,wait) end
        elseif left then
            local wait=left-(r.cooldown and 0 or r.warn or threshold)
            if wait<=0 or cfg.always or r.showBagCooldown then
                wait=left<=60 and 1 or math.min(wait>0 and wait or 60,(left-0.01)%60+0.02)
            end
            delay=math.min(delay or wait,wait)
        end
    end
    local visible=B.Visible(all,combat,dead,watched)
    if not combat and not dead and B.DB().bar~=false then
        for _,r in ipairs(visible) do watched[r.key]=true end
    end
    B.rows=all
    -- Share the existing wake-up for bounded native retries. A successful
    -- layout, combat or a permanently failed slot never adds a timer.
    local nextRetry=B.Render(all,visible,combat,dead,watched)
    if nextRetry then delay=math.min(delay or math.huge,nextRetry-now) end
    if B.panel and B.panel:IsVisible() and not combat then
        B.RefreshSettings()
    end
    if C_Timer and C_Timer.NewTimer and delay and not dead then
        timer=C_Timer.NewTimer(math.max(.2,delay+.05),refresh)
    end
end

local function queue()
    if queued or not (B.running or voiceOnly) then return end
    if not C_Timer or not C_Timer.After then refresh();return end
    queued=true
    C_Timer.After(.18,function() queued=nil; refresh() end)
end

function B.PackChanged()
    if B.Mode()=="level" and B.activeMode=="level" then return end
    dirty=true
    if not InCombatLockdown() then queue() end
end

function B.Invalidate()
    dirty=true
    if P then P.Clear() end
    if B.running or voiceOnly then refresh() end
    if not B.running and B.panel and B.panel:IsVisible() then B.RefreshSettings() end
end

function B.RefreshBlessingsSoon()
    if P then P.Clear();queue() end
end

listener:SetScript("OnEvent",function(_,event,unit,_,spell)
    if talentEvents[event] or event=="PLAYER_ENTERING_WORLD" then
        if event=="PLAYER_SPECIALIZATION_CHANGED" and unit and unit~="player" then return end
        if G.InvalidateSpecCache then G.InvalidateSpecCache() end
    end
    if event=="UNIT_SPELLCAST_SUCCEEDED" then
        if unit~="player" or (issecretvalue and issecretvalue(spell)) or InCombatLockdown() then return end
        if B.teamCasts[spell] or (B.ownershipIDs and B.ownershipIDs[spell]) then
            B.ClearRoster();queue()
        elseif B.RememberCast(spell) then
            dirty=true;queue()
        elseif spell==B.sleepingBag.unroll then
            B.ResetSleep(GetTime())
            queue()
        elseif B.NoteMeal(spell) or spell==1225469 or spell==19566 or spell==18560 or spell==17187 then
            queue()
        end
        return
    end
    if event=="BAG_UPDATE_DELAYED" then
        stockChanged=true
        if not InCombatLockdown() then B.CheckMealStock() else B.ClearMealStock() end
    end
    if event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA" or event=="PLAYER_DEAD" then
        thornsExpires=nil
        if V and event~="ZONE_CHANGED_NEW_AREA" then V.Reset() end
        B.ResetSleep()
        B.ResetMeal()
        B.ClearMealStock()
    elseif event=="PLAYER_REGEN_DISABLED" then B.ResetMeal() end
    -- The secure visibility driver can switch before the lockdown flag.
    if event=="PLAYER_REGEN_DISABLED" then enteredCombat,stockChanged=true,true
    elseif event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_ENTERING_WORLD" then enteredCombat=nil end
    if P and event=="UNIT_AURA" then
        if not InCombatLockdown() and (unit=="player" or (P.last and type(unit)=="string"
            and (unit:match("^party%d+$") or unit:match("^raid%d+$")))) then
            P.Clear(unit)
            if unit~="player" then queue() end
        end
    elseif P and (event=="GROUP_ROSTER_UPDATE" or event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_REGEN_ENABLED") then
        P.Clear()
    end
    if event=="GROUP_ROSTER_UPDATE" or event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_REGEN_ENABLED"
        or event=="PLAYER_ROLES_ASSIGNED" then B.ClearRoster() end
    if B.SupportEvents and B.SupportEvents[event] then
        if not InCombatLockdown() then queue() end
        return
    end
    if event=="PLAYER_LEVEL_UP" then B.newLevel=tonumber(unit) end
    if event=="PLAYER_ENTERING_WORLD" then B.newLevel=nil end
    if event=="PLAYER_MOUNT_DISPLAY_CHANGED" then
        if B.Options().hideMounted then queue() end
        return
    end
    -- Enchant charges can change frequently. Resample both hands without
    -- rebuilding a pack or reassigning any locked combat action.
    if event=="WEAPON_ENCHANT_CHANGED" or event=="PLAYER_UPDATE_RESTING" then
        if hasWeapon or event=="PLAYER_UPDATE_RESTING" then queue() end
        return
    end
    if event=="UPDATE_EXHAUSTION" or event=="PLAYER_XP_UPDATE" or event=="NEW_TOY_ADDED" then
        if B.activeMode=="level" and B.Level()<60 then queue() end
        return
    end
    if event=="BAG_UPDATE_COOLDOWN" then
        if enteredCombat or InCombatLockdown() then
            if hasQuick and B.DB().bar~=false and B.DB().combatAlerts~=false then queue() end
        elseif B.activeMode=="level" then queue() end
        return
    end
    if event=="PLAYER_REGEN_DISABLED" or event=="PLAYER_DEAD" then
        refresh()
    elseif event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" then
        dirty=true
        refresh()
        queue()
    elseif event=="UNIT_AURA" then
        if unit=="player" then queue() end
    else
        dirty=true
        queue()
    end
end)

function B.ApplyEnabled()
    enteredCombat=nil
    thornsExpires=nil
    if V then V.Reset() end
    G.ApplyBuffMinutes()
    local cfg=B.DB()
    B.running=G.IsModuleEnabled("buffs") and (cfg.bar~=false or cfg.combatAlerts~=false)
    voiceOnly=not B.running and V and V.Enabled() and B.Level()<60
    listener:UnregisterAllEvents()
    dirty=true
    if B.Debuffs then B.Debuffs.Apply() end
    if B.Raid and B.Raid.Apply then B.Raid.Apply() end
    if not B.running then
        B.ResetSleep()
        B.ResetMeal()
        B.ClearMealStock()
        if P then P.last=nil;P.Clear() end
        cancel()
        B.ClearRoster()
        plan,B.rows,B.catalog,watched=nil,nil,nil,{}
        B.raidPack=nil
        B.activeMode=nil
        B.HideBars()
        if voiceOnly then
            listener:RegisterUnitEvent("UNIT_AURA","player")
            for _,event in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","PLAYER_LEVEL_UP",
                "PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST","PLAYER_REGEN_ENABLED"}) do
                listener:RegisterEvent(event)
            end
            pcall(listener.RegisterEvent,listener,"ADDON_RESTRICTION_STATE_CHANGED")
            refresh()
        end
        return
    end
    if cfg.combatAlerts~=false and not AuraContainerInbound and C_AddOns and C_AddOns.LoadAddOn
        and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("Blizzard_AuraContainer") then
        pcall(C_AddOns.LoadAddOn,"Blizzard_AuraContainer")
    end
    if P and P.IsPaladin() then listener:RegisterEvent("UNIT_AURA")
    else listener:RegisterUnitEvent("UNIT_AURA","player") end
    listener:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player")
    if B.Level()<60 and B.TentRegion() then
        listener:RegisterEvent("UPDATE_EXHAUSTION")
        listener:RegisterEvent("PLAYER_XP_UPDATE")
        pcall(listener.RegisterEvent,listener,"NEW_TOY_ADDED")
    end
    pcall(listener.RegisterEvent,listener,"ADDON_RESTRICTION_STATE_CHANGED")
    for event in pairs(talentEvents) do pcall(listener.RegisterEvent,listener,event) end
    pcall(listener.RegisterEvent,listener,"PLAYER_ROLES_ASSIGNED")
    pcall(listener.RegisterEvent,listener,"PLAYER_MOUNT_DISPLAY_CHANGED")
    pcall(listener.RegisterEvent,listener,"WEAPON_ENCHANT_CHANGED")
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","PLAYER_DEAD",
        "PLAYER_ALIVE","PLAYER_UNGHOST","PLAYER_EQUIPMENT_CHANGED","BAG_UPDATE_DELAYED","GROUP_ROSTER_UPDATE",
        "SPELLS_CHANGED","PLAYER_LEVEL_UP",
        "PLAYER_UPDATE_RESTING","ZONE_CHANGED_NEW_AREA","BAG_UPDATE_COOLDOWN"}) do
        listener:RegisterEvent(event)
    end
    refresh()
end
G.RegisterModule("buffs",addon)
