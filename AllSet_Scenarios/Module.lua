local G, S = AllSetCore, AllSetCore.Scenarios
local frame = CreateFrame("Frame")
local generation, group, pendingGroup, failed, notice, paused = 0
local queuedAt, lastMounted, lastRiding
local waitSlot, waitIndex
local afterTalent,question,accepted
local function dismiss(keepTalent)
    if question and S.HideFollowup then S.HideFollowup() end
    question,accepted=nil,nil
    if not keepTalent then afterTalent=nil end
end
local events = {"PLAYER_LEAVING_WORLD","PLAYER_ENTERING_WORLD","PLAYER_MOUNT_DISPLAY_CHANGED","ZONE_CHANGED","ZONE_CHANGED_INDOORS",
    "ZONE_CHANGED_NEW_AREA","PLAYER_TARGET_CHANGED","INSTANCE_ENCOUNTER_ENGAGE_UNIT","PLAYER_REGEN_ENABLED",
    "PLAYER_UPDATE_RESTING","PLAYER_EQUIPMENT_CHANGED","BAG_UPDATE_DELAYED","ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE","TRAIT_CONFIG_UPDATED","PLAYER_ALIVE","PLAYER_UNGHOST","PLAYER_CONTROL_GAINED",
    "UPDATE_SHAPESHIFT_FORM","EQUIPMENT_SWAP_FINISHED","EQUIPMENT_SETS_CHANGED","PLAYER_FLAGS_CHANGED","PLAYER_REGEN_DISABLED",
    "ITEM_UNLOCKED"}

local function showing()
    return G.GetActiveTab and G.GetActiveTab()=="scenarios" and AllSetWindow and AllSetWindow:IsShown()
end

function S.Notify(text)
    if not text then return end
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff53d7f5All Set · 场景配装|r  "..text) end
    if showing() and G.Toast then G.Toast(text) end
end

local function alert(text)
    if text~=notice then S.Notify(text); notice=text end
end

function S.SceneKey(ctx)
    local keys={}
    for key in pairs(ctx.tags) do
        if not ctx.tags.mount or key=="mount" or key=="desert" or key=="winter" or key=="plague" then
            keys[#keys+1]=key
        end
    end
    table.sort(keys)
    -- Riding is character-wide. A bound talent change still replaces the
    -- baseline through pendingGroup, independently of this scene key.
    local scope=ctx.tags.mount and "mount" or ctx.profileID.."/"..ctx.zone
    return scope.."/"..table.concat(keys,",")
end

function S.Pins(ctx,focus)
    if focus or ctx.tags.mount then return S.SceneProfile(ctx,focus).pins[focus or "mount"] end
    local result,keys={},{}
    for tag in pairs(ctx.tags) do keys[#keys+1]=tag end
    table.sort(keys)
    for _,tag in ipairs(keys) do
        for slot,guid in pairs(ctx.profile.pins[tag] or {}) do result[slot]=guid end
    end
    return result
end

function S.OnSwapFailure(text)
    failed=text
end

-- Poll only the selected target. Run the inventory planner on a transition,
-- never on every range sample. The hold is transient and per ride.
local defenseTicker,clearSince
local function stopDefense()
    if defenseTicker then defenseTicker:Cancel(); defenseTicker=nil end
    S.defending,clearSince=nil,nil
end

local function sampleDefense()
    local near,track=S.DefenseRange()
    if near then
        S.defending,clearSince=true,nil
    elseif near==nil then
        clearSince=nil
    elseif S.defending then
        local now=GetTime()
        clearSince=clearSince or now
        if now-clearSince>=2 then S.defending,clearSince=nil,nil end
    end
    if not track and not S.defending then stopDefense(); return false end
    return true
end

local function pollDefense()
    local db=S.DB()
    if not db.activeDefense or not db.auto or not S.FeatureEnabled("mount") or not S.IsRiding()
        or InCombatLockdown() or UnitAffectingCombat("player") or UnitIsDeadOrGhost("player") then
        stopDefense()
        return
    end
    local previous=S.defending
    sampleDefense()
    if previous~=S.defending then S.Queue(0) end
end

function S.SetActiveDefense(on)
    S.DB().activeDefense=on==true
    if not on then stopDefense() end
    S.Queue(0)
end

function S.CanContinueSwap(plan)
    if not G.IsModuleEnabled("scenarios") then return false end
    if plan.restore then return true end
    local ctx=S.Context()
    if plan.talentChange then
        return ctx.group==plan.ctx.group and S.DB().groups[ctx.group]==plan.binding and S.CanAutoUse(ctx,plan.outfitKey)
    end
    -- A manually selected talent set stays valid across flight-path zones.
    if (plan.savedKind=="talent" or plan.resistance) and not plan.automatic then return ctx.group==plan.ctx.group end
    if plan.automatic and (not S.DB().auto or not S.CanAutoUse(ctx,plan.outfitKey)) then return false end
    if plan.automatic and plan.mount and S.DB().activeDefense and (S.defending or S.DefenseRange()) then return false end
    return plan.scene==S.SceneKey(ctx)
end

function S.Run(plan,confirmed,automatic)
    if not plan or S.Busy() then return end
    local kind=plan.savedKind or plan.feature
    if kind and not S.FeatureEnabled(kind) then return end
    if automatic and plan.resistance then return end
    local ctx,db = plan.ctx,S.DB()
    if automatic and not plan.restore and (not db.auto and not plan.talentChange or not S.CanAutoUse(ctx,plan.outfitKey)) then return end
    if plan.mount and not ctx.tags.mount then return S.Notify("请骑上自己的坐骑后再使用骑速套。") end
    if plan.blocked[1] then return alert(plan.blocked[1]) end
    if plan.warnings[1] and not confirmed then return alert(plan.warnings[1].."，请到场景配装查看。") end
    if plan.count==0 then return end
    if not plan.restore and not plan.savedKind and db.managed and (not not plan.mount)~=(not not db.managed.mount)
        and next(S.Originals()) then
        return S.Notify("请先还原当前临时装备，再切换骑速套和特攻套。")
    end
    plan.scene,plan.automatic = S.SceneKey(ctx),automatic
    local ok,reason=S.Execute(plan,confirmed)
    if ok then
        if not automatic then
            dismiss()
            failed,paused,pendingGroup,S.lastScene=nil,plan.scene,nil,plan.scene
        end
        if not plan.permanent and not plan.restore then
            db.managed = {key=plan.scene, kind=kind, mount=plan.mount, manualOnly=plan.resistance~=nil,
                automatic=not plan.resistance and (automatic or db.auto==true),
                outfitKey=automatic and plan.outfitKey or nil}
        end
        if S.RefreshHUD then S.RefreshHUD() end
    end
    return ok,reason
end

function S.OnSwapComplete(plan,count)
    local db=S.DB()
    -- Swap has now verified the actual item and slot. A preview or a failed
    -- request must never change a pin or replace a newly edited outfit.
    if plan.repin and plan.automatic and plan.mount then
        local slot=plan.repin
        local saved=S.Saved(plan.outfitKey)
        local pins=S.RidingProfile().pins.mount
        local change=plan.changes[slot]
        if saved and saved.items==plan.boundItems and pins and change and change.id==11122
            and saved.items[slot] and pins[slot]==saved.items[slot].guid then
            saved.items[slot].guid,pins[slot]=change.guid,change.guid
            S.Notify(("已重新匹配「棍子上的胡萝卜」，已装备到饰品 %d。"):format(slot-12))
        end
    end
    db.selected=plan.outfitKey
    if plan.permanent or plan.restore then
        db.managed=nil
        if plan.permanent then db.originals,db.applied={},{} end
    end
    if plan.talentChange then
        pendingGroup=nil
        afterTalent=db.auto and plan.ctx.profileID or nil
    end
    if count and count>0 and S.ShowSwapNotice then S.ShowSwapNotice(plan,count) end
end

function S.Resume()
    failed,paused,notice=nil,nil,nil
    S.Queue()
end

function S.SetFeatureEnabled(kind,on)
    if not S.OptionalFeatures[kind] or S.Busy() or InCombatLockdown() then return false end
    local db=S.DB()
    db.features=db.features or {}
    db.features[kind]=on==true
    if kind=="mount" and not on then stopDefense() end
    if kind=="special" and not on then dismiss() end
    if S.RefreshHUD then S.RefreshHUD() end
    S.Queue()
    return true
end

function S.SetAutomatic(on)
    local db=S.DB()
    if (db.auto==true)==(on==true) then return end
    dismiss()
    db.auto=on==true
    if not db.auto then stopDefense() end
    if db.auto then
        if db.managed and not db.managed.manualOnly then db.managed.automatic=true; db.managed.key=nil end
        S.Notify("已开启自动换装。请关闭其他插件中重复的换装功能。")
    end
    if S.RefreshHUD then S.RefreshHUD() end
    if showing() then S.RefreshPanel() end
    S.Resume()
end

-- Ask only after the last talent item was verified. Never keep an inventory
-- snapshot in a button: the next event pass rebuilds and validates every slot.
local function allowFollowup(ctx,scene,plan)
    local db=S.DB()
    if plan.mount then dismiss(true); return true end
    if afterTalent~=ctx.profileID or db.skipTalentPrompt then dismiss(); return true end
    local parts,lines={scene,S.SceneLabel(ctx),tostring(ctx.floor),tostring(plan.hitAfter),tostring(plan.outfitKey)},{}
    for _,slot in ipairs(G.inventorySlots) do
        local item=plan.changes[slot]
        if item then
            parts[#parts+1]=table.concat({slot,item.before.guid or "-",item.before.link or "-",item.guid or "-",item.link or "-"},"/")
            if #lines<3 then lines[#lines+1]=G.shortSlots[S.slotIndex[slot]].."  ·  "..item.name end
        end
    end
    local key=table.concat(parts,"|")
    if accepted and accepted.key==key then
        local remember=accepted.remember
        dismiss()
        if remember then
            db.skipTalentPrompt=true
            if showing() then S.RefreshPanel() end
        end
        return true
    end
    if question and question.key==key then return false end
    dismiss(true)
    local token={key=key}
    question=token
    S.ShowFollowup({scene=S.SceneLabel(ctx),group=ctx.group==1 and "主要天赋" or "次要天赋",
        count=plan.count,lines=lines,
        onCancel=function()
            if question~=token then return end
            dismiss()
            paused=scene
        end,
        onAccept=function(remember)
            if question~=token then return end
            dismiss(true)
            if db.auto and G.IsModuleEnabled("scenarios") and not InCombatLockdown() then
                accepted={key=key,remember=remember}
            end
            S.Queue(0)
        end})
    return false
end

-- Automatic swaps only need eligible saved candidates, regional upgrades
-- and displaced items. Worn slots are always read for hit and set checks.
-- Talent bindings can change in the character pane, and old pins have no ID.
-- In either case use the full scan, as for all user-facing previews.
local function automaticBagIDs(db,ctx,originals)
    if pendingGroup or db.swapPending then return end
    if ctx.tags.mount and S.NeedsRidingImport and S.NeedsRidingImport(ctx) then return end
    local ids={}
    for _,item in pairs(originals) do
        if item.id then ids[item.id]=true elseif not item.empty then return end
    end
    if ctx.tags.mount then S.RidingBagIDs(ids,ctx.tags) end
    for key,outfit in pairs(db.outfits or {}) do
        if S.CanAutoUse(ctx,key) then
            if not outfit.items then return end
            for _,item in pairs(outfit.items) do
                if not item.id then return end
                ids[item.id]=true
            end
        end
    end
    return ids
end

-- After the bounded mount checks, wait for this slot instead of polling.
local function waitForUnlock(slot,index,check)
    waitSlot,waitIndex=slot,index
    if check then check.retry=true; return end
    alert("骑速换装 · 等待装备解锁，解锁后会自动复查。")
end

local function automatic(ctx,inv)
    local db,scene = S.DB(),S.SceneKey(ctx)
    if afterTalent and afterTalent~=ctx.profileID then dismiss() end
    if S.lastScene~=scene then
        S.lastScene,failed,paused,notice=scene,nil,nil,nil
    end
    local originals=S.Originals()
    local managed=db.managed
    if db.swapPending and (managed and managed.mount or ctx.tags.mount and S.rideCheck) then
        if S.rideCheck then S.rideCheck.retry=true end
        return
    end
    if not next(originals) then db.managed=nil; managed=nil end
    if managed and managed.manualOnly and not pendingGroup then dismiss(); return end
    if failed or paused==scene and not pendingGroup then dismiss(); return end
    local defend=S.defending and ctx.tags.mount and db.auto
    local restoreRide=defend and managed and managed.mount and managed.automatic
    if defend and not restoreRide and not pendingGroup then return end
    inv=inv or S.Scan(ctx,nil,automaticBagIDs(db,ctx,originals))
    local sameRide=managed and managed.mount and ctx.tags.mount and managed.key and managed.outfitKey
        and S.CanAutoUse(ctx,managed.outfitKey)
    if restoreRide or pendingGroup and next(originals) or managed and (managed.mount and not ctx.tags.mount or managed.automatic and db.auto and
        (managed.key~=scene and not sameRide or managed.outfitKey and not S.CanAutoUse(ctx,managed.outfitKey))) then
        local restore=S.RestorePlan(inv)
        if not ctx.tags.mount and S.rideCheck and S.rideCheck.managed==managed then
            if restore.blocked[1] then return end
            restore.settling=true
        end
        restore.activeDefense=restoreRide or nil
        return S.Run(restore,false,true)
    end
    if pendingGroup then
        dismiss()
        local preset = S.GroupPlan(inv)
        if preset and preset.blocked[1] then
            return alert("天赋方案暂停 · "..preset.blocked[1].."。请打开 /prep scene 查看。")
        end
        if preset and preset.count>0 then
            -- A player chose this exact outfit, including its set and hit
            -- tradeoffs. Only recommendations require a second confirmation.
            preset.talentChange=true
            preset.binding=db.groups[ctx.group]
            preset.outfitKey="group:"..ctx.group
            return S.Run(preset,true,true)
        end
        -- An interrupted last move may only be visible after combat.
        if preset then afterTalent=db.auto and ctx.profileID or nil; db.selected="group:"..ctx.group end
        pendingGroup=nil
    end
    if defend or not db.auto or managed and not managed.automatic then return end
    if not next(ctx.tags) then dismiss(); return end
    local other=S.Conflict(ctx)
    if other then dismiss(true); return alert(other.."，All Set 已暂停，避免重复切换。") end
    local plan,issue=S.AutomaticPlan(inv)
    local check=ctx.tags.mount and S.rideCheck
    if not plan then
        dismiss(issue~=nil)
        if issue and ctx.tags.mount then
            for _,it in ipairs(inv.bags or {}) do
                if it.locked and S.RideCandidate(it,ctx.tags) then return waitForUnlock(it.bag,it.index,check) end
            end
        end
        -- Bags and item data can arrive later than the mount flag. Only
        -- defer the warning inside the short transition window.
        if issue and check then check.retry=true; return end
        if issue then alert("已保留当前穿戴 · "..issue) end
        return
    end
    if plan.count>0 and not plan.blocked[1] and not plan.warnings[1] then
        if allowFollowup(ctx,scene,plan) then
            if check and plan.mount then plan.settling=true end
            local ok,why=S.Run(plan,false,true)
            if plan.waitSlot then return waitForUnlock(plan.waitSlot,plan.waitIndex,check) end
            if check and not ok and why and not failed then check.retry=true end
            return ok,why
        end
    elseif plan.risk then
        dismiss(true)
        alert("保留当前装备 · "..plan.risk.warnings[1].."。可在 /prep scene 查看风险方案。")
    else
        dismiss()
    end
end

local function hasAutomaticOutfit(db,ctx)
    if not next(ctx.tags) then return false end
    if ctx.tags.mount and S.NeedsRidingImport and S.NeedsRidingImport(ctx) then return true end
    for key in pairs(db.outfits or {}) do
        if S.CanAutoUse(ctx,key) then return true end
    end
    return false
end

local function update(urgent)
    waitSlot,waitIndex=nil,nil
    if not G.IsModuleEnabled("scenarios") then return end
    lastMounted=IsMounted and IsMounted()
    lastRiding=lastMounted and not UnitOnTaxi("player") or false
    if S.Busy() or InCombatLockdown() or UnitAffectingCombat and UnitAffectingCombat("player") then
        dismiss(true)
        if S.RefreshHUD then S.RefreshHUD() end
        -- The combat flag may clear later than lockdown. Use the bounded
        -- riding check if present, otherwise retry once.
        if not S.Busy() and not InCombatLockdown() then
            if S.rideCheck then S.rideCheck.retry=true
            elseif urgent then S.Queue(0.1) end
        end
        if not urgent and showing() then S.RefreshPanel() end
        return
    end
    local db=S.DB()
    local current=S.Group()
    if group and group~=current then
        dismiss()
        -- The native list may have arrived without EQUIPMENT_SETS_CHANGED.
        -- Reconcile before deciding whether this talent has an outfit.
        if S.CheckTalentBindings then S.CheckTalentBindings("talent") end
        local binding=db.groups[current]
        pendingGroup=binding and binding.enabled==true and not (S.MissingSet and S.MissingSet(binding))
        if binding and binding.enabled and not pendingGroup then
            S.Notify(("天赋 %d 的装备方案无法确认，已暂停换装。请在「天赋换装」中重新导入或保存。"):format(current))
        end
        failed,paused,notice=nil,nil,nil
        G.InvalidateSpecCache()
    end
    group=current
    if not db.auto then dismiss() end
    if not pendingGroup and not db.auto and not db.managed and not showing() then
        if S.RefreshHUD then S.RefreshHUD() end
        return
    end
    local ctx=S.Context()
    local watchRide=db.activeDefense and db.auto and ctx.tags.mount and S.FeatureEnabled("mount")
    local eligible=(watchRide or not pendingGroup and not db.managed) and hasAutomaticOutfit(db,ctx)
    if watchRide and (eligible or db.managed and db.managed.mount) and not UnitIsDeadOrGhost("player") then
        if sampleDefense() and not defenseTicker then
            defenseTicker=C_Timer.NewTicker(0.1,pollDefense)
        end
    else
        stopDefense()
    end
    if S.RefreshHUD then S.RefreshHUD(ctx) end
    -- Do not build the whole recommendations panel before a time-sensitive move.
    local currentInv=not urgent and showing() and S.RefreshPanel(false,ctx)
    if (not pendingGroup and not db.auto and not db.managed) or UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
        or UnitOnTaxi("player") then dismiss(true); return end
    if not pendingGroup and not db.managed and not eligible then
        S.lastScene,paused=nil,nil
        dismiss()
        return
    end
    if UnitCastingInfo and (UnitCastingInfo("player") or UnitChannelInfo("player")) then
        return S.Queue(urgent and 0.05 or 0.35)
    end
    if (GetCursorInfo and GetCursorInfo()) or (SpellIsTargeting and SpellIsTargeting()) then
        dismiss(true)
        if ctx.tags.mount and S.rideCheck then S.rideCheck.retry=true end
        if db.managed or pendingGroup or afterTalent then S.Queue(0.6) end
        return
    end
    automatic(ctx,currentInv)
end

function S.Queue(delay)
    if S.loadingWorld then return end
    -- A bag/target update must not postpone a mount, dismount or talent switch.
    delay=delay or 0.35
    local due=(GetTime and GetTime() or 0)+delay
    if queuedAt and queuedAt<=due then return end
    queuedAt=due
    generation=generation+1
    local ticket=generation
    C_Timer.After(delay,function()
        if ticket~=generation then return end
        queuedAt=nil
        local urgent=delay==0
        update(urgent)
        if urgent and not S.Busy() and showing() then S.RefreshPanel() end
    end)
end

function S.OnTalentBindingChanged(target)
    if target==S.Group() then pendingGroup,failed,notice=nil,nil,nil; dismiss() end
    if S.RefreshHUD then S.RefreshHUD() end
    S.Queue()
end

-- Mount and taxi flags settle independently on either side of a portal.
-- Only rerun the planner for a transition, outstanding restore or failed
-- preflight. Never retry a move that was sent and rejected.
local rideDelays={0.1,0.2,0.4,0.8,1.2}
local function recheckRide()
    local db=S.DB()
    local managed=db.managed
    if not (managed and managed.mount) and not (db.auto and S.IsRiding and S.FeatureEnabled("mount")
        and hasAutomaticOutfit(db,{tags={mount=true}})) then return end
    local token={managed=managed}
    local index=1
    local function check()
        if S.rideCheck~=token then return end
        if S.DB().managed~=managed then
            -- A stale receipt may be cleared before the bag slot has loaded.
            if not S.DB().managed and token.retry then
                managed,token.managed=nil,nil
            else
                S.rideCheck=nil
                return
            end
        end
        index=index+1
        if rideDelays[index] then C_Timer.After(rideDelays[index],check) else S.rideCheck=nil end
        if InCombatLockdown() or UnitAffectingCombat("player") or S.Busy() then return end
        local riding=not not S.IsRiding()
        if riding~=lastRiding or managed and managed.mount and not riding or token.retry then
            token.retry=nil
            S.Queue(0)
        end
    end
    S.rideCheck=token
    C_Timer.After(rideDelays[index],check)
end

frame:SetScript("OnEvent",function(_,event,unit,index)
    if event=="ITEM_UNLOCKED" then
        if waitSlot and unit==waitSlot and index==waitIndex then
            waitSlot,waitIndex=nil,nil
            if not S.Busy() and not InCombatLockdown() and S.IsRiding() then S.Queue(0) end
        end
        return
    end
    if event=="PLAYER_LEAVING_WORLD" then
        S.loadingWorld=true
        queuedAt,S.rideCheck=nil,nil
        generation=generation+1
        stopDefense()
        return
    elseif event=="PLAYER_ENTERING_WORLD" then
        S.loadingWorld=nil
    elseif S.loadingWorld then return end
    if event=="PLAYER_EQUIPMENT_CHANGED" and S.Busy() then
        return S.OnEquipmentChanged(unit)
    end
    -- Merge the early preview with the planner update so they can share
    -- one inventory snapshot. Mount and talent events can still preempt it.
    if event=="PLAYER_EQUIPMENT_CHANGED" and showing() then
        return S.Queue(0.05)
    end
    if event=="PLAYER_FLAGS_CHANGED" and unit~="player" then return end
    if event=="PLAYER_REGEN_DISABLED" then
        local defending=S.defending
        dismiss(true)
        stopDefense()
        if defending and S.RefreshCombatTarget then S.RefreshCombatTarget() end
        if showing() then S.Queue(0) end
        return
    end
    -- Every pull ends with an urgent check against live gear and target.
    -- While locked, only the scene label / matching icon follow the target.
    -- Keep actual equipment, mount, talent and world transitions intact.
    if InCombatLockdown() then
        if event=="PLAYER_TARGET_CHANGED" or event=="INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
            if S.RefreshCombatTarget and S.FeatureEnabled("special") then S.RefreshCombatTarget() end
            return
        end
        if event=="BAG_UPDATE_DELAYED" or event=="PLAYER_UPDATE_RESTING" then return end
        if event=="PLAYER_FLAGS_CHANGED" or event=="UPDATE_SHAPESHIFT_FORM" or event=="PLAYER_CONTROL_GAINED" then
            -- Regaining control during a pull cannot restore gear yet. Keep
            -- the speed display accurate if the mount flag changed first.
            if S.RefreshCombatTarget and lastMounted~=IsMounted() then S.RefreshCombatTarget() end
            return
        end
    end
    if event=="PLAYER_TARGET_CHANGED" then
        -- A riding outfit only depends on the region. Keep target-dependent
        -- previews live, and react to distance changes without reading bags.
        local riding=S.IsRiding()
        if riding and S.DB().activeDefense and S.DB().auto and S.FeatureEnabled("mount") then
            if not showing() then
                if defenseTicker then return pollDefense() end
                -- No range watch is active for friendly or empty targets.
                -- Let the next hostile target start one immediately.
                local hostile=UnitCanAttack("player","target")
                if not (issecretvalue and issecretvalue(hostile)) and not hostile then return end
            end
            return S.Queue(0)
        end
        if not showing() and not pendingGroup and (riding or not S.FeatureEnabled("special")) then return end
    end
    if (event=="EQUIPMENT_SETS_CHANGED" or event=="PLAYER_ENTERING_WORLD") and S.CheckTalentBindings then
        S.CheckTalentBindings(event)
        if pendingGroup and S.MissingSet(S.DB().groups[S.Group()]) then pendingGroup=nil end
    end
    if event=="PLAYER_ENTERING_WORLD" then
        group=S.Group()
        G.InvalidateSpecCache()
        recheckRide()
    elseif event=="PLAYER_TALENT_UPDATE" or event=="ACTIVE_TALENT_GROUP_CHANGED" or event=="TRAIT_CONFIG_UPDATED" then
        G.InvalidateSpecCache()
        return S.Queue(group~=S.Group() and 0 or 0.1)
    elseif event=="PLAYER_MOUNT_DISPLAY_CHANGED" then
        S.Queue(0)
        recheckRide()
        if not S.rideCheck then
            C_Timer.After(0.1,function()
                if G.IsModuleEnabled("scenarios") and lastMounted~=IsMounted() then S.Queue(0) end
            end)
        end
        return
    elseif event=="ZONE_CHANGED_NEW_AREA" or event=="ZONE_CHANGED" then
        if IsMounted and IsMounted() then recheckRide() end
    elseif event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_CONTROL_GAINED" then
        if event=="PLAYER_CONTROL_GAINED" or S.DB().managed or IsMounted and IsMounted() then recheckRide() end
        return S.Queue(0)
    end
    S.Queue()
end)

function S.ApplyEnabled()
    waitSlot,waitIndex=nil,nil
    dismiss()
    stopDefense()
    S.rideCheck,S.loadingWorld=nil,nil
    pendingGroup=nil
    queuedAt=nil
    generation=generation+1
    frame:UnregisterAllEvents()
    if G.IsModuleEnabled("scenarios") and S.MigrateRiding then S.MigrateRiding() end
    if G.IsModuleEnabled("scenarios") and S.CheckTalentBindings then S.CheckTalentBindings() end
    if S.RefreshHUD then S.RefreshHUD() end
    if G.IsModuleEnabled("scenarios") then
        group=S.Group()
        for _,event in ipairs(events) do pcall(frame.RegisterEvent,frame,event) end
        S.Queue()
    elseif S.DB().managed and next(S.Originals()) then
        S.Notify("仍穿着临时装备。重新启用场景配装后可点「还原原装」。")
    end
end

