local G, S = AllSetCore, AllSetCore.Scenarios
local frame = CreateFrame("Frame")
local generation, group, pendingGroup, failed, notice, paused = 0
local afterTalent,question,accepted
local function dismiss(keepTalent)
    if question and S.HideFollowup then S.HideFollowup() end
    question,accepted=nil,nil
    if not keepTalent then afterTalent=nil end
end
local events = {"PLAYER_ENTERING_WORLD","PLAYER_MOUNT_DISPLAY_CHANGED","ZONE_CHANGED","ZONE_CHANGED_INDOORS",
    "ZONE_CHANGED_NEW_AREA","PLAYER_TARGET_CHANGED","INSTANCE_ENCOUNTER_ENGAGE_UNIT","PLAYER_REGEN_ENABLED",
    "PLAYER_UPDATE_RESTING","PLAYER_EQUIPMENT_CHANGED","BAG_UPDATE_DELAYED","ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE","TRAIT_CONFIG_UPDATED","PLAYER_ALIVE","PLAYER_UNGHOST","PLAYER_CONTROL_GAINED",
    "UPDATE_SHAPESHIFT_FORM","EQUIPMENT_SWAP_FINISHED","EQUIPMENT_SETS_CHANGED","PLAYER_FLAGS_CHANGED","PLAYER_REGEN_DISABLED"}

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
    return ctx.profileID.."/"..ctx.zone.."/"..table.concat(keys,",")
end

function S.Pins(ctx,focus)
    if focus then return ctx.profile.pins[focus] end
    if ctx.tags.mount then return ctx.profile.pins.mount end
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
    return plan.scene==S.SceneKey(ctx)
end

function S.Run(plan,confirmed,automatic)
    if not plan or S.Busy() then return end
    local kind=plan.savedKind or plan.feature
    if kind and not S.FeatureEnabled(kind) then return end
    if automatic and plan.resistance then return end
    local ctx,db = plan.ctx,S.DB()
    if automatic and not plan.restore and (not db.auto and not plan.talentChange or not S.CanAutoUse(ctx,plan.outfitKey)) then return end
    if plan.mount and not ctx.tags.mount then return S.Notify("请在公共野外骑乘时使用骑速套。") end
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

local function automatic(ctx,inv)
    local db,scene = S.DB(),S.SceneKey(ctx)
    if afterTalent and afterTalent~=ctx.profileID then dismiss() end
    if S.lastScene~=scene then
        S.lastScene,failed,paused,notice=scene,nil,nil,nil
    end
    local originals=S.Originals()
    local managed=db.managed
    if not next(originals) then db.managed=nil; managed=nil end
    if managed and managed.manualOnly and not pendingGroup then dismiss(); return end
    if failed or paused==scene and not pendingGroup then dismiss(); return end
    if pendingGroup and next(originals) or managed and (managed.mount and not ctx.tags.mount or managed.automatic and db.auto and
        (managed.key~=scene or managed.outfitKey and not S.CanAutoUse(ctx,managed.outfitKey))) then
        return S.Run(S.RestorePlan(inv),false,true)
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
    if not db.auto or managed and not managed.automatic then return end
    if not next(ctx.tags) then dismiss(); return end
    local other=S.Conflict(ctx)
    if other then dismiss(true); return alert(other.."，All Set 已暂停，避免重复切换。") end
    local plan,issue=S.AutomaticPlan(inv)
    if not plan then
        dismiss(issue~=nil)
        if issue then alert("已保留当前穿戴 · "..issue) end
        return
    end
    if plan.count>0 and not plan.blocked[1] and not plan.warnings[1] then
        if allowFollowup(ctx,scene,plan) then return S.Run(plan,false,true) end
    elseif plan.risk then
        dismiss(true)
        alert("保留当前装备 · "..plan.risk.warnings[1].."。可在 /prep scene 查看风险方案。")
    else
        dismiss()
    end
end

local function hasAutomaticOutfit(db,ctx)
    if not next(ctx.tags) then return false end
    for key in pairs(db.outfits or {}) do
        if S.CanAutoUse(ctx,key) then return true end
    end
    return false
end

local function update()
    if not G.IsModuleEnabled("scenarios") then return end
    if S.RefreshHUD then S.RefreshHUD() end
    if S.Busy() or InCombatLockdown() or UnitAffectingCombat and UnitAffectingCombat("player") then
        dismiss(true)
        if showing() then S.RefreshPanel() end
        return
    end
    local db=S.DB()
    local current=S.Group()
    if group and group~=current then
        dismiss()
        local binding=db.groups[current]
        pendingGroup=binding and binding.enabled==true and not (S.MissingSet and S.MissingSet(binding))
        failed,paused,notice=nil,nil,nil
        G.InvalidateSpecCache()
    end
    group=current
    if not db.auto then dismiss() end
    if not pendingGroup and not db.auto and not db.managed and not showing() then return end
    local ctx=S.Context()
    local currentInv=showing() and S.RefreshPanel()
    if (not pendingGroup and not db.auto and not db.managed) or UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
        or UnitOnTaxi("player") then dismiss(true); return end
    if not pendingGroup and not db.managed and not hasAutomaticOutfit(db,ctx) then
        S.lastScene,paused=nil,nil
        dismiss()
        return
    end
    if UnitCastingInfo and (UnitCastingInfo("player") or UnitChannelInfo("player")) then return S.Queue(0.6) end
    if (GetCursorInfo and GetCursorInfo()) or (SpellIsTargeting and SpellIsTargeting()) then
        dismiss(true)
        if db.managed or pendingGroup or afterTalent then S.Queue(0.6) end
        return
    end
    automatic(ctx,currentInv or S.Scan(ctx))
end

function S.Queue(delay)
    generation=generation+1
    local ticket=generation
    C_Timer.After(delay or 0.35,function() if ticket==generation then update() end end)
end

function S.OnTalentBindingChanged(target)
    if target==S.Group() then pendingGroup,failed,notice=nil,nil,nil; dismiss() end
    if S.RefreshHUD then S.RefreshHUD() end
    S.Queue()
end

local repaintPending=false

frame:SetScript("OnEvent",function(_,event,unit)
    -- Gear changes should be visible even while a burst of inventory events
    -- keeps rescheduling the more expensive automatic decision.
    if event=="PLAYER_EQUIPMENT_CHANGED" and showing() and not repaintPending then
        repaintPending=true
        C_Timer.After(0.05,function()
            repaintPending=false
            if showing() and not S.Busy() then S.RefreshPanel() end
        end)
    end
    if event=="PLAYER_REGEN_DISABLED" then dismiss(true) end
    if event=="PLAYER_FLAGS_CHANGED" and unit~="player" then return end
    if (event=="EQUIPMENT_SETS_CHANGED" or event=="PLAYER_ENTERING_WORLD") and S.CheckTalentBindings then
        S.CheckTalentBindings()
        if pendingGroup and S.MissingSet(S.DB().groups[S.Group()]) then pendingGroup=nil end
    end
    if event=="PLAYER_ENTERING_WORLD" then
        group=S.Group()
        G.InvalidateSpecCache()
    elseif event=="PLAYER_TALENT_UPDATE" or event=="ACTIVE_TALENT_GROUP_CHANGED" or event=="TRAIT_CONFIG_UPDATED" then
        G.InvalidateSpecCache()
        return S.Queue(0.7)
    end
    S.Queue()
end)

function S.ApplyEnabled()
    dismiss()
    pendingGroup=nil
    generation=generation+1
    frame:UnregisterAllEvents()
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

