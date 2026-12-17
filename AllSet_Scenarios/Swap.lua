-- Apply only the bag instances the preview identified. Never save or overwrite a
-- Blizzard set. One slot at a time, with a durable receipt until the server agrees.
local S = AllSetCore.Scenarios
local active

local function Secret(v)
    return issecretvalue and issecretvalue(v)
end

local function Copy(item)
    if item.empty then return { slot=item.slot, empty=true } end
    return { slot=item.slot, id=item.id, guid=item.guid, link=item.link }
end

-- Link display level, colour and localised name can change across logins.
local function Enchant(item)
    local id, ench = (item.link or ""):match("item:(%d+):(%d*)")
    if tonumber(id) == item.id then return tonumber(ench) or 0 end
end

local function Same(a, b)
    if not a or not b then return false end
    if a.empty or b.empty then return a.empty and b.empty end
    return a.id == b.id and a.guid and a.guid == b.guid and Enchant(a) ~= nil and Enchant(a) == Enchant(b)
end

local function Worn(slot)
    local id = GetInventoryItemID("player", slot)
    if Secret(id) then return end
    local loc = ItemLocation:CreateFromEquipmentSlot(slot)
    if not id then
        if C_Item.DoesItemExist and C_Item.DoesItemExist(loc) then return end
        return { slot=slot, empty=true }
    end
    local guid, link = C_Item.GetItemGUID(loc), GetInventoryItemLink("player", slot)
    local locked = C_Item.IsLocked(loc)
    if Secret(guid) or Secret(link) or Secret(locked) or not guid or not link then return end
    return { slot=slot, id=id, guid=guid, link=link, locked=locked }
end

local function Report(text)
    if S.OnSwapFailure then S.OnSwapFailure(text) end
    S.Notify(text)
    return false, text
end

local function Commit(db, step)
    local slot = step.slot
    if step.clear then
        db.originals[slot], db.applied[slot] = nil, nil
    else
        db.originals[slot] = db.originals[slot] or step.from
        db.applied[slot] = step.to
    end
    db.swapPending = nil
end

local function Records()
    local db = S.DB()
    db.originals = db.originals or {}
    db.applied = db.applied or {}
    return db
end

-- Reconcile after /reload or a timeout. Never infer success from an API return
-- value. Relinquish a slot the player or another addon has changed manually.
local function Reconcile(db)
    local pending, changed = db.swapPending
    -- The client can briefly return an empty slot on the new map.
    local settling = S.rideCheck and S.rideCheck.managed == db.managed
    if pending then
        local now = Worn(pending.slot)
        if not now or now.locked or (settling and now.empty and not pending.to.empty) then
            return nil, "上次换装尚未确认，请等装备解锁后再试。"
        end
        if Same(now, pending.to) then
            Commit(db, pending)
        else
            db.swapPending = nil
            if not Same(now, pending.from) then changed = true end
        end
    end
    for slot, original in pairs(db.originals) do
        local now = Worn(slot)
        if now and not now.locked and not (settling and now.empty)
            and (Same(now,original) or not Same(now, db.applied[slot])) then
            db.originals[slot], db.applied[slot] = nil, nil
            if not Same(now, original) then changed = true end
        end
    end
    if changed then return false, "检测到手动换装，已保留新装备并停止自动替换该部位。" end
    return true
end

function S.Busy()
    return active ~= nil
end

function S.Originals()
    local db, out = Records(), {}
    if not active and not S.loadingWorld and not InCombatLockdown() then
        local ok, reason = Reconcile(db)
        if ok == false then Report(reason) end
    end
    for slot, original in pairs(db.originals) do
        if db.applied[slot] then
            out[slot] = Copy(original)
            out[slot].before = Copy(db.applied[slot])
            out[slot].restore = true
        end
    end
    return out
end

local function Ready(plan)
    if S.loadingWorld then return "正在切换区域，进入后再检查装备。", true end
    if InCombatLockdown() or UnitAffectingCombat("player") then return "战斗中不能换装，请脱战后重试。", true end
    if UnitIsDeadOrGhost("player") then return "死亡或灵魂状态下不能换装。", true end
    if plan.automatic and UnitOnTaxi("player") then return "飞行途中暂停自动换装。", true end
    if UnitCastingInfo("player") or UnitChannelInfo("player") then return "施法中，请稍后换装。", true end
    if GetCursorInfo() or SpellIsTargeting() then return "请先放下鼠标上的物品或取消选取目标。" end
end

local function FreeSlot(skip)
    for bag=0, NUM_BAG_SLOTS do
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if family == 0 then
            for _, index in ipairs(C_Container.GetContainerFreeSlots(bag) or {}) do
                if skip == 0 then return bag, index end
                skip = skip - 1
            end
        end
    end
end

local function BagItem(step, bag, index)
    local want = step.to
    local info = C_Container.GetContainerItemInfo(bag, index)
    if not info or Secret(info.itemID) or info.itemID ~= want.id then return end
    local loc = ItemLocation:CreateFromBagAndSlot(bag, index)
    local guid = C_Item.GetItemGUID(loc)
    if Secret(guid) or not guid or guid ~= want.guid then return end
    local locked = C_Item.IsLocked(loc)
    if Secret(info.isLocked) or info.isLocked or Secret(locked) or locked then
        step.waitSlot, step.waitIndex = bag, index
        return nil, "背包中的装备被锁定，请稍后再试。"
    end
    if Secret(info.hyperlink) or not Same(want, {id=info.itemID, guid=guid, link=info.hyperlink}) then
        return nil, "装备附魔或链接已变化，请重新预览。"
    end
    local bound = C_Item.IsBound(loc)
    local account = C_Item.IsBoundToAccountUntilEquip and C_Item.IsBoundToAccountUntilEquip(loc)
    if Secret(account) or account or Secret(bound)
        or not bound and select(14, C_Item.GetItemInfo(info.hyperlink)) ~= 0 then
        return nil, "该物品可能在装备后绑定，请先手动穿戴并确认。"
    end
    return bag, index
end

-- The preview normally has the right address. A bag sort may move the item,
-- so fall back to a GUID scan, never to another copy with the same item ID.
local function Locate(step)
    if step.bag and step.bag >= 0 and step.bag <= NUM_BAG_SLOTS and step.index
        and step.index >= 1 and step.index <= C_Container.GetContainerNumSlots(step.bag) then
        local found, result = BagItem(step, step.bag, step.index)
        if found or result then return found, result end
    end
    for bag=0, NUM_BAG_SLOTS do
        for index=1, C_Container.GetContainerNumSlots(bag) do
            local found, result = BagItem(step, bag, index)
            if found or result then return found, result end
        end
    end
    return nil, "背包中找不到原先选定的装备，请检查背包后重新预览。"
end

local function Check(step, skip)
    local now = Worn(step.slot)
    if not now or not Same(now, step.from) then return "当前装备已变化或不可读，请重新预览。" end
    if now.locked then
        step.waitSlot = step.slot
        return "身上的装备被锁定，请稍后再试。"
    end
    if step.to.empty then
        local bag, index = FreeSlot(skip)
        if not bag then return "背包空间不足，无法还原空装备栏。" end
        return nil, bag, index
    end
    local bag, index = Locate(step)
    if not bag then return index end
    step.bag, step.index = bag, index
    return nil, bag, index
end

-- The client can automatically unequip the other hand. Account for our
-- planned moves during preflight, then inspect both hands again at send time.
local function HandConflict(step, changes)
    if step.to.empty or (step.slot ~= 16 and step.slot ~= 17) then return end
    local main = changes[16] or Worn(16)
    local off = changes[17] or Worn(17)
    if not main or not off then return "武器信息不可读，请重新预览。" end
    if not main.empty and not off.empty and select(4, C_Item.GetItemInfoInstant(main.link)) == "INVTYPE_2HWEAPON" then
        return "双手武器与副手冲突，请先手动调整武器。"
    end
end

local function Prepare(plan, db)
    local steps, seen, empty = {}, {}, 0
    for slot, item in pairs(plan.changes) do
        if type(slot) ~= "number" or slot < 1 or slot > 19 or slot % 1 ~= 0 or (item.slot and slot ~= item.slot) then
            return nil, "装备部位不匹配，请重新预览。"
        end
        local restore = plan.restore or item.restore
        local original = db.originals[slot]
        if restore and not Same(original, item) then return nil, "原装备记录已变化，请重新预览。" end
        local from = item.before or (restore and db.applied[slot])
        if not from or (original and not Same(from, db.applied[slot])) then
            return nil, "缺少有效的原装备信息，请重新预览。"
        end
        if not Same(from, item) then
            local step = { slot=slot, from=Copy(from), to=Copy(item), clear=restore or item.permanent or Same(original,item) or false }
            step.bag, step.index = item.bag, item.index
            step.from.slot, step.to.slot = slot, slot
            if item.empty and not restore then return nil, "只允许还原原本空置的部位。" end
            if not item.empty then
                if not item.guid or seen[item.guid] then return nil, "候选装备重复或缺少物品标识。" end
                seen[item.guid] = true
            end
            local reason = HandConflict(step, plan.changes) or Check(step, empty)
            if reason then return nil, reason, step.waitSlot, step.waitIndex end
            if item.empty then empty = empty + 1 end
            steps[#steps+1] = step
        end
    end
    -- Empty the off hand first only when explicitly requested by the plan.
    local function Order(step)
        return step.slot == 17 and step.to.empty and 0 or step.slot
    end
    table.sort(steps, function(a,b) return Order(a) < Order(b) end)
    return steps
end

local function Move(step, bag, index)
    if step.to.empty then
        PickupInventoryItem(step.slot)
    else
        C_Container.PickupContainerItem(bag, index)
    end
    local kind, id = GetCursorInfo()
    if kind ~= "item" or id ~= (step.to.empty and step.from.id or step.to.id) then
        if kind == "item" then ClearCursor() end
        return false
    end
    local ok
    if step.to.empty then
        ok = pcall(C_Container.PickupContainerItem, bag, index)
    else
        ok = pcall(EquipCursorItem, step.slot)
    end
    -- The cursor was checked empty just before this synchronous operation.
    if GetCursorInfo() == "item" then ClearCursor() end
    return ok
end

local function Stop(reason)
    active = nil
    return Report(reason)
end

-- A transient interruption must not latch the failure flag and prevent a
-- fresh decision on PLAYER_REGEN_ENABLED or the next scene change.
local function Pause(reason)
    active = nil
    S.Notify(reason)
    -- A dismount or talent event may already have fired while busy.
    S.Queue(0)
    return false, reason
end

local NextStep
local function Confirmed(job, step)
    -- Events and fallback timers can arrive in either order, even after the
    -- next slot has started. Only the outstanding receipt can advance the job.
    if active ~= job or job.db.swapPending ~= step then return true end
    if S.loadingWorld then
        -- Keep the outstanding receipt. Reconcile it against the new world.
        active=nil
        return true
    end
    local now = Worn(step.slot)
    if not now or now.locked or not Same(now, step.to) then return false end
    Commit(job.db, step)
    job.index = job.index + 1
    NextStep(job)
    return true
end

function S.OnEquipmentChanged(slot)
    local job = active
    local step = job and job.db.swapPending
    if not step or slot ~= step.slot or job.checking == step then return end
    job.checking = step
    -- Leave the equipment event (and any synchronous cursor move) first.
    C_Timer.After(0, function()
        if job.checking ~= step then return end
        job.checking = nil
        Confirmed(job, step)
    end)
end

local function Verify(job, step, attempts)
    if Confirmed(job, step) then return end
    if attempts == 0 then
        if InCombatLockdown() then return Pause("战斗中暂停换装，脱战后再核对。") end
        return Stop("未确认换装成功，已停止后续操作。请检查装备限制、背包或绑定提示。")
    end
    C_Timer.After(attempts > 12 and 0.05 or 0.15, function() Verify(job, step, attempts-1) end)
end

NextStep = function(job)
    local step = job.steps[job.index]
    if not step then
        active = nil
        if S.OnSwapComplete then S.OnSwapComplete(job.plan,#job.steps) end
        S.Queue(0)
        return true
    end
    local reason, transient = Ready(job.plan)
    if transient then return Pause(reason) end
    reason = reason or HandConflict(step, {[step.slot]=step.to})
    if reason then return Stop(reason) end
    if S.CanContinueSwap and not S.CanContinueSwap(job.plan) then
        return Pause("场景或设置已变化，已停止本轮换装并重新检查。")
    end
    for i=1,job.index-1 do
        local done = job.steps[i]
        if not Same(Worn(done.slot), done.to) then return Stop("已换装备被改动，已中止后续换装。") end
    end
    local problem, bag, index = Check(step, 0)
    if problem then return Stop(problem) end
    job.db.swapPending = step
    local ok, sent = pcall(Move, step, bag, index)
    if not ok or not sent then return Stop("换装请求未能发出，请检查装备限制后重试。") end
    -- Three quick checks, then twelve slower ones. Keep the full 1.95 s
    -- confirmation window for delayed updates or a missing equipment event.
    C_Timer.After(0.05, function() Verify(job, step, 14) end)
    return true
end

function S.Execute(plan, confirmed)
    if active then return false, "上一轮换装尚未完成。" end
    if not plan or not plan.changes then return Report("换装方案无效，请重新预览。") end
    if plan.blocked and plan.blocked[1] then return Report(plan.blocked[1]) end
    if plan.warnings and plan.warnings[1] and confirmed ~= true then return Report(plan.warnings[1]) end
    local reason = Ready(plan)
    if reason then return Report(reason) end
    local db = Records()
    local clean, why = Reconcile(db)
    if not clean then return Report(why) end
    local steps, problem, slot, index = Prepare(plan, db)
    -- No move has been issued yet. A matching unlock can start a fresh plan.
    if slot and plan.mount and plan.automatic then
        plan.waitSlot, plan.waitIndex = slot, index
        return false, problem
    end
    -- Only defer preflight errors while the zone loads. Never resend a
    -- request that was issued and rejected by the client.
    if not steps and plan.settling then return false, problem end
    if not steps then return Report(problem) end
    if #steps == 0 then return false, "无需换装。" end
    active = { db=db, plan=plan, steps=steps, index=1 }
    return NextStep(active)
end
