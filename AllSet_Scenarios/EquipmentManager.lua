-- Forever 1.60.1, Blizzard_APIDocumentationGenerated/EquipmentManagerDocumentation.lua.
-- CreateEquipmentSet and SaveEquipmentSet take no item list. Only a user click
-- on an already worn, verified talent outfit may export the character's gear.
local G,S=AllSetCore,AllSetCore.Scenarios
local pending
local function secret(v) return issecretvalue and issecretvalue(v) end

function S.ManagerSets()
    local api=C_EquipmentSet
    if not api or not api.GetEquipmentSetIDs then
        return {},"当前无法使用角色装备管理。"
    end
    if api.CanUseEquipmentSets then
        local ok,allowed=pcall(api.CanUseEquipmentSets)
        if not ok or secret(allowed) or not allowed then return {},"当前无法使用角色装备管理。" end
    end
    local ok,ids=pcall(api.GetEquipmentSetIDs)
    if not ok or secret(ids) or type(ids)~="table" then return {},"请稍后再读取角色装备管理。" end
    if api.GetNumEquipmentSets then
        local read,count=pcall(api.GetNumEquipmentSets)
        if not read or secret(count) or count~=#ids then return {},"角色方案列表尚未同步，请稍后重试。" end
    end
    local rows={}
    for _,id in ipairs(ids) do
        if secret(id) or type(id)~="number" then return {},"游戏方案暂不可读。" end
        local set,reason=S.ManagerSetInfo(id)
        if not set then return {},reason end
        rows[#rows+1]=set
    end
    table.sort(rows,function(a,b)return a.name<b.name end)
    return rows
end

-- Keep temporary read failures out of saved variables. Only remember a
-- removal reported after a verified binding so a reload cannot revive it.
local availability=setmetatable({},{__mode="k"})
function S.MissingSet(binding)
    return availability[binding]=="missing"
end
function S.TalentBackup(binding)
    if availability[binding]=="backup" then return binding.copies end
end

local function exactCopies(binding)
    local copies=binding.copies
    if type(copies)~="table" or not next(copies) then return false end
    for slot,item in pairs(copies) do
        if not S.slotIndex[slot] or type(item)~="table" or type(item.id)~="number"
            or type(item.guid)~="string" or item.guid=="" then return false end
    end
    return true
end

-- Native IDs (including zero) can move. Follow a unique exact name, or
-- recognise a rename at the same ID only with a complete gear snapshot.
-- Never take a set owned by the other talent, even when it's disabled.
local function reconcile(group,binding,sets,atOldID)
    local match
    for _,set in ipairs(sets) do
        if set.name==binding.name then
            if match then return end
            match=set
        end
    end
    if not match and atOldID and exactCopies(binding) then
        local other=S.DB().groups[3-group]
        if other and other.name==atOldID.name then return end
        match=atOldID
    end
    if not match or S.BindingConflict(group,match) then return end
    if binding.copies and next(binding.copies) then
        local items=S.ManagerContents(match.id)
        if not items then return end
        for _,slot in ipairs(G.inventorySlots) do
            local a,b=binding.copies[slot],items[slot]
            if (a and a.id)~=(b and b.id) then return end
        end
    end
    return match
end

-- Older versions allowed both groups to write the same native set. Keep
-- group 1 linked and give group 2 its own editable snapshot, without writing
-- to the game. Retry on the next set refresh if the contents aren't ready.
local function splitSharedSet(groups,sets)
    local second=groups[2]
    if not second or S.MissingSet(second) or not S.BindingConflict(2,second) then return end
    local items=S.ManagerContents(second.id,second.copies)
    if not items then return end
    local snapshot,count={},0
    for _,slot in ipairs(G.inventorySlots) do
        if items[slot] then snapshot[slot]=items[slot]; count=count+1 end
    end
    if count==0 then return end
    local used={}
    for _,set in pairs(sets) do used[set.name:lower()]=true end
    local label,n=second.label or "天赋 2",1
    while used[label:lower()] do
        label="天赋 2 副本 "..n
        n=n+1
    end
    groups[2]={items=snapshot,count=count,enabled=second.enabled==true,pendingSync=true,
        label=label,icon=sets[second.id].icon or second.icon}
    if S.Notify then S.Notify("两栏天赋曾共用同一方案。天赋 1 保留 C 键绑定，天赋 2 已独立保存到 All Set。") end
end

function S.CheckTalentBindings(event)
    local groups=S.DB().groups
    local sets,err,byID
    for group=1,2 do
        local v=groups[group]
        if v and v.id~=nil then
            if not byID then
                sets,err=S.ManagerSets()
                byID={}
                for _,set in ipairs(sets) do byID[set.id]=set end
            end
            local set=byID[v.id]
            if #sets==0 then
                -- A previously visible set disappearing during this session
                -- is different from an empty list on login or a failed read.
                local seen=availability[v]=="linked" and event~="PLAYER_ENTERING_WORLD" and event~="talent"
                if not err and seen and event=="EQUIPMENT_SETS_CHANGED" then v.removed=true end
                if v.removed or not err and seen then
                    availability[v]="missing"
                elseif availability[v]~="missing" and exactCopies(v) then
                    availability[v]="backup"
                elseif not err then
                    availability[v]="missing"
                end
            elseif set and set.name==v.name then
                availability[v],v.removed="linked",nil
            else
                local moved=reconcile(group,v,sets,set)
                if moved then
                    v.id,v.name,v.icon=moved.id,moved.name,moved.icon or v.icon
                    availability[v],v.removed="linked",nil
                else
                    if event=="EQUIPMENT_SETS_CHANGED" and availability[v]=="linked" then v.removed=true end
                    availability[v]="missing"
                end
            end
        end
    end
    if byID and next(byID) then splitSharedSet(groups,byID) end
end

local function sourceItems(binding)
    if not binding then return nil,"请先保存或绑定当前天赋的装备方案。" end
    if not binding.id then return binding.items end
    local old,err=S.ManagerSetInfo(binding.id)
    if not old then return nil,err end
    if old.name~=binding.name then return nil,"原游戏方案已更名或替换，请重新绑定。" end
    if not old.equipped or (old.lost or 0)>0 then return nil,"请先应用当前天赋方案，穿齐后再导出。" end
    return S.ManagerContents(old.id,binding.copies)
end

-- Include both the destination's recorded contents and the character's exact
-- worn item GUIDs in the confirmation. A stale menu click cannot replace a set.
local function prepare(binding,target)
    local items,err=sourceItems(binding)
    if not items then return nil,err end
    local old,ignored={},{}
    if target then
        old,ignored=S.ManagerContents(target.id)
        if not old then return nil,ignored end
    end
    local mask,parts,count,omitted={},{},0,0
    for slot=1,19 do
        local item=S.slotIndex[slot] and items[slot]
        if binding.pendingSync and item and ignored[slot] then
            return nil,"同名角色方案忽略了所选部位，请换个名称保存或先在 C 键调整忽略设置。"
        end
        mask[slot]=not item or ignored[slot]==true
        if not item and old[slot] and not ignored[slot] then omitted=omitted+1 end
        local guid="-"
        if item then
            local id=GetInventoryItemID("player",slot)
            local loc=ItemLocation:CreateFromEquipmentSlot(slot)
            if secret(id) or id~=item.id or not loc then return nil,"请先应用当前天赋方案，穿齐后再导出。" end
            guid=C_Item.GetItemGUID(loc)
            if secret(guid) or not guid or item.guid and item.guid~=guid then
                return nil,"穿戴的物品与已保存的副本不一致，请先应用天赋方案。"
            end
            local locked=C_Item.IsLocked and C_Item.IsLocked(loc)
            if secret(locked) or locked then return nil,"身上装备被锁定，请稍后重试。" end
            if not mask[slot] then count=count+1 end
        end
        parts[slot]=guid..":"..(ignored[slot] and "x" or old[slot] and old[slot].id or "-")
    end
    if count==0 then return nil,"没有可保存的部位，请检查装备和忽略设置。" end
    return {items=items,mask=mask,signature=table.concat(parts,"/"),count=count,omitted=omitted}
end

local function setIgnored(api,slot,skip)
    if skip then api.IgnoreSlotForSave(slot) else api.UnignoreSlotForSave(slot) end
    return api.IsSlotIgnoredForSave(slot)==skip
end

-- Save ignores are shared with the character window. Restore its exact draft
-- even if a slot change or the actual save fails.
local function write(api,plan,target,name,icon)
    local before={}
    local ok,success=pcall(function()
        for slot=1,19 do
            local skip=api.IsSlotIgnoredForSave(slot)
            if secret(skip) or type(skip)~="boolean" then return false end
            before[slot]=skip
        end
        for slot=1,19 do
            if plan.mask[slot]~=before[slot] and not setIgnored(api,slot,plan.mask[slot]) then return false end
        end
        if target then return api.SaveEquipmentSet(target.id)~=false end
        return api.CreateEquipmentSet(name,icon and tostring(icon) or nil)~=false
    end)
    local restored=true
    for slot,skip in pairs(before) do
        local done,match=pcall(function()
            return api.IsSlotIgnoredForSave(slot)==skip or setIgnored(api,slot,skip)
        end)
        if not done or not match then restored=false end
    end
    if not restored then return false,"请检查角色装备管理中的保存结果和忽略部位。" end
    if not ok or not success then return false,"游戏未能保存方案，请检查角色装备管理。" end
    -- C_EquipmentSet returns void. Read the client state before we publish
    -- a binding. If it is not visible yet, retries must only read, never write.
    local message="尚未确认保存结果，请在角色装备管理中检查「"..name.."」。"
    local function verify()
        local id=target and target.id
        if not target then
            local found,value=pcall(api.GetEquipmentSetID,name)
            if not found or secret(value) then return end
            id=value
        end
        local set=id and S.ManagerSetInfo(id)
        if not set or set.name~=name or not set.equipped then return end
        local items,ignored=S.ManagerContents(id)
        if not items then return end
        local copies={}
        for slot=1,19 do
            if (ignored[slot]==true)~=plan.mask[slot] then return end
            if not plan.mask[slot] then
                local src=plan.items[slot]
                if not items[slot] or items[slot].id~=src.id then return end
                if src.guid then copies[slot]={id=src.id,guid=src.guid} end
            end
        end
        return {id=id,name=set.name,icon=set.icon or icon,enabled=true,copies=copies}
    end
    local binding=verify()
    if not binding then return false,message,nil,verify end
    return true,("已%s角色装备方案「%s」 · %d 件。"):format(target and "更新" or "新建",name,plan.count),binding
end

-- Resolve a typed name before enforcing the new-set limit. Both a name match
-- and an explicit binding require confirmation of the exact native set.
function S.ExportGroup(ctx,targetID,confirmed,customName,source,group)
    local token=pending
    pending=nil
    if not ctx or (ctx.group~=1 and ctx.group~=2) or ctx.group~=S.Group() then
        return false,"当前天赋栏已变化，请刷新。"
    end
    if InCombatLockdown() or UnitAffectingCombat and UnitAffectingCombat("player") or S.Busy() then
        return false,"请等脱战或换装完成。"
    end
    if next(S.Originals()) then return false,"请先还原临时装备，再导出天赋方案。" end
    local api=C_EquipmentSet
    local sets,err=S.ManagerSets()
    if err then return false,err end
    group=group or ctx.group
    local binding=S.DB().groups[group]
    local snapshot=source or binding
    if not snapshot then return false,"请先保存或绑定当前天赋的装备方案。" end
    local target,name
    if targetID~=nil then
        for _,set in ipairs(sets) do if set.id==targetID then target=set end end
        if not target then return false,"原角色方案已移除，请重新点「保存」用当前穿戴新建。" end
        if source and (not binding or binding.id~=target.id or binding.name~=target.name) then
            return false,"原角色方案已改名或替换，请重新导入或另存为。"
        end
    else
        name=customName or snapshot.label or snapshot.name or (group==1 and "主要天赋" or "次要天赋")
        name=name:match("^%s*(.-)%s*$")
        if name=="" or name:find("[|%c]") then return false,"请设置有效的装备方案名称。" end
        local key=name:lower()
        for _,set in ipairs(sets) do
            if set.name:lower()==key then
                if target then return false,"找到多个同名方案，请从角色装备管理中选择导入。" end
                target,targetID=set,set.id
            end
        end
        if not target and confirmed~=nil then return false,"目标方案已变化，请重新保存。" end
    end
    -- Check again on confirmation. The other talent may have imported this
    -- set after the dialog opened, including when saving by a typed name.
    if target then
        local conflict=S.BindingConflict(group,target)
        if conflict then return false,conflict end
    end
    if not (api.IsSlotIgnoredForSave and api.IgnoreSlotForSave and api.UnignoreSlotForSave)
        or target and not api.SaveEquipmentSet
        or not target and not (api.CreateEquipmentSet and api.GetEquipmentSetID) then
        return false,"当前游戏版本无法安全保存装备方案。"
    end
    local plan,reason=prepare(snapshot,target)
    if not plan then return false,reason end
    if not target then
        if MAX_EQUIPMENT_SETS_PER_PLAYER and #sets>=MAX_EQUIPMENT_SETS_PER_PLAYER then
            return false,"角色方案已满。输入已有方案名称可确认覆盖。"
        end
        local ok,other=pcall(api.GetEquipmentSetID,name)
        if not ok or secret(other) then return false,"无法核对方案名称，请稍后重试。" end
        if other~=nil then return false,"角色方案列表尚未同步，请稍后再保存。" end
        return write(api,plan,nil,name,S.OutfitIcon(snapshot))
    end
    if confirmed==nil then
        pending={id=targetID,name=target.name,typed=name,icon=target.icon,binding=binding,group=group,active=ctx.group,
            signature=plan.signature,expires=GetTime()+15}
        local message=("用当前穿戴的 %d 件装备覆盖「%s」并绑定到天赋 %d？保留原图标和忽略部位。"):format(plan.count,target.name,group)
        if plan.omitted>0 then message=message..("另有 %d 个部位将改为忽略。"):format(plan.omitted) end
        return false,message,pending
    end
    if not token or token~=confirmed or token.id~=targetID or token.name~=target.name or token.typed~=name or token.binding~=binding
        or token.group~=group or token.active~=ctx.group or token.signature~=plan.signature or GetTime()>token.expires then
        return false,"确认已过期或装备有变化，请重新选择。" end
    return write(api,plan,target,target.name)
end

local verifying
function S.SavingTalent() return verifying==true end

-- There is one save operation for the UI. Capture what is actually worn,
-- write the chosen native set, and bind only the confirmed result.
function S.SaveGroup(inv,group,name,icon,confirmed,asNew,sync)
    if verifying then return false,"正在核对角色装备方案，请稍候。" end
    group=group or inv.ctx.group
    local snapshot,reason=S.CaptureGroup(inv,group)
    if not snapshot then return false,reason end
    local db=S.DB()
    local prior=db.groups[group]
    if sync then
        if group~=inv.ctx.group or not prior or not prior.pendingSync then return false,"天赋方案已改变，请刷新。" end
        local selected={}
        for slot,ref in pairs(prior.items) do
            local worn=snapshot.items[slot]
            if not worn or worn.id~=ref.id or ref.guid and worn.guid~=ref.guid then
                return false,"请先穿齐已保存的天赋方案，再同步到 C 键。"
            end
            if not ref.guid then
                local copies=inv.owned and inv.owned[ref.id]
                if not copies or #copies~=1 or copies[1].guid~=worn.guid then
                    return false,"无法确认同名装备，请手动换选后再保存。"
                end
            end
            selected[slot]=worn
        end
        snapshot.items,snapshot.pendingSync=selected,true
    end
    if not asNew and (S.MissingSet(prior) or S.TalentBackup(prior)) then
        asNew,name,icon=true,name or prior.name,icon or prior.icon
    end
    local id=not asNew and prior and prior.id or nil
    snapshot.icon=icon or prior and S.OutfitIcon(prior)
    local ok,message,result,verify=S.ExportGroup(inv.ctx,id,confirmed,name,snapshot,group)
    local function accept(binding)
        if db.groups[group]~=prior then return false,"角色方案已保存，但天赋绑定已变化，请重新导入。" end
        local conflict=S.BindingConflict(group,binding)
        if conflict then return false,conflict end
        db.groups[group]=binding
        if S.OnTalentBindingChanged then S.OnTalentBindingChanged(group) end
        return true,("天赋 %d 已启用「%s」，已同步到角色装备管理。"):format(group,binding.name)
    end
    if ok then return accept(result) end
    if not verify or not C_Timer or not C_Timer.After then return false,message,result end
    verifying=true
    local function check(left)
        local binding=verify()
        if not binding and left>0 then return C_Timer.After(0.2,function() check(left-1) end) end
        verifying=nil
        if binding then
            local _,text=accept(binding)
            S.Notify(text)
        else S.Notify(message) end
        S.Queue()
    end
    C_Timer.After(0.2,function() check(10) end)
    return nil,"正在核对角色装备管理中的保存结果。"
end
