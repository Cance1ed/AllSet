-- Talent groups 1 and 2 are independent of the dominant talent tree. A
-- snapshot identifies exact instances. Reading a Blizzard set never edits it.
local G, S = AllSetCore, AllSetCore.Scenarios

local function Valid(ctx)
    return ctx and (ctx.group == 1 or ctx.group == 2)
end

local function Label(group)
    return group == 1 and "主要天赋" or "次要天赋"
end

local function Slot(slot)
    return G.shortSlots[S.slotIndex[slot]]
end

local function Secret(v)
    return issecretvalue and issecretvalue(v)
end

function S.ManagerSetInfo(id)
    local api = C_EquipmentSet
    if not (api and api.GetEquipmentSetInfo and api.GetItemIDs and api.GetIgnoredSlots) then
        return nil, "当前无法读取游戏装备方案。"
    end
    local ok, name, icon, setID, equipped, _, _, _, lost = pcall(api.GetEquipmentSetInfo,id)
    if not ok or Secret(name) or Secret(setID) or not name or setID ~= id then
        return nil, "找不到该游戏装备方案，请重新绑定。"
    end
    if Secret(icon) or Secret(equipped) or Secret(lost) then return nil, "装备方案信息暂不可读。" end
    return {id=id, name=name, icon=icon, equipped=equipped, lost=lost}
end

-- Read both tables together. Ignored and explicitly empty slots have no item
-- reference. Never substitute the player's current piece for such a slot.
function S.ManagerContents(id,copies)
    local api=C_EquipmentSet
    local ok,ids=pcall(api.GetItemIDs,id)
    local read,ignored=pcall(api.GetIgnoredSlots,id)
    if not ok or not read or Secret(ids) or Secret(ignored) or type(ids)~="table" or type(ignored)~="table" then
        return nil,"游戏装备方案尚未读完，请稍后再试。"
    end
    local items={}
    for slot=1,19 do
        local item=ids[slot]
        if Secret(item) or Secret(ignored[slot]) then return nil,"游戏装备方案暂不可读。" end
        if not ignored[slot] and type(item)=="number" and item>0 then
            local copy=copies and copies[slot]
            items[slot]={id=item,guid=copy and copy.id==item and copy.guid or nil}
        end
    end
    return items,ignored
end

function S.GroupLabel(ctx)
    local binding = Valid(ctx) and S.DB().groups[ctx.group]
    if not binding or S.MissingSet and S.MissingSet(binding) then return "未绑定" end
    return binding.label or binding.name or ("已保存 · %d 件"):format(binding.count)
end

-- The destination selected for editing may be inactive. The inventory and
-- its safety checks must still belong to the player's real active group.
local function editable(ctx,group)
    if group==ctx.group then return true end
    if (group~=1 and group~=2) or not S.TalentGroupInfo then return false end
    local info=S.TalentGroupInfo(group)
    return info and info.available
end

function S.CaptureGroup(inv,group)
    local ctx = inv.ctx
    if not Valid(ctx) or S.Group() ~= ctx.group then return false, "当前天赋栏已变化，请刷新。" end
    group=group or ctx.group
    if not editable(ctx,group) then return false,"所选天赋尚未解锁或暂不可用。" end
    if S.Busy() or next(S.Originals()) then return false, "请先完成换装并还原临时装备。" end
    if inv.incomplete then return false, "身上装备尚未读完，请稍后再试。" end
    local items, count = {}, 0
    for _, slot in ipairs(G.inventorySlots) do
        local item = inv.worn[slot]
        local id = GetInventoryItemID("player",slot)
        if Secret(id) or id ~= (item and item.id) then return false, "装备已变化，请刷新再保存。" end
        if item then
            local guid = C_Item.GetItemGUID(ItemLocation:CreateFromEquipmentSlot(slot))
            if Secret(guid) or not guid or guid ~= item.guid then return false, Slot(slot).."已变化，请刷新再保存。" end
            items[slot] = {id=item.id, guid=guid}
            count = count + 1
        end
    end
    if count == 0 then return false, "当前没有可保存的装备。" end
    return {items=items,count=count,enabled=true}
end

-- Only a native binding owns a C-key set. A disabled binding still owns it,
-- but a local draft or an old ID reused for a different set does not.
function S.BindingConflict(group,set)
    local owner=3-group
    local other=S.DB().groups[owner]
    if other and other.id~=nil and other.id==set.id and other.name==set.name then
        return ("该方案已绑定天赋 %d。请选择其他方案或换个名称保存。"):format(owner),owner
    end
end

function S.BindGroup(ctx,id,expectedName,group)
    if not Valid(ctx) or type(id) ~= "number" then return false, "请选择天赋栏和游戏装备方案。" end
    if S.SavingTalent and S.SavingTalent() then return false,"正在核对角色装备方案，请稍候。" end
    if S.Busy() or InCombatLockdown and InCombatLockdown() then return false, "请等脱战或换装完成。" end
    if S.Group()~=ctx.group then return false, "当前天赋栏已变化，请刷新。" end
    group=group or ctx.group
    if not editable(ctx,group) then return false,"所选天赋尚未解锁或暂不可用。" end
    local set, reason = S.ManagerSetInfo(id)
    if not set then return false, reason end
    if expectedName and expectedName~=set.name then return false,"装备方案已变化，请重新选择。" end
    local conflict=S.BindingConflict(group,set)
    if conflict then return false,conflict end
    local items,err=S.ManagerContents(id)
    if not items then return false,err end
    if not next(items) then return false,"这个角色方案没有可用部位。" end
    S.DB().groups[group] = {id=id, name=set.name, icon=set.icon, enabled=true}
    if S.OnTalentBindingChanged then S.OnTalentBindingChanged(group) end
    return true, Label(group).."已绑定「"..set.name.."」。"
end

function S.ClearGroup(ctx)
    if not Valid(ctx) then return false, "未能读取当前天赋栏。" end
    if S.Busy() then return false, "请等待换装完成。" end
    S.DB().groups[ctx.group] = nil
    return true, Label(ctx.group).."已解除绑定。"
end

-- GetItemLocations is unreliable on Forever. Restrict matching to the
-- character's actual equipment and bags, and refuse ambiguous duplicate IDs.
local function ReadSet(binding)
    local backup=S.TalentBackup and S.TalentBackup(binding)
    if backup then return backup end
    local set, reason = S.ManagerSetInfo(binding.id)
    if not set then return nil, reason end
    if set.name ~= binding.name then return nil, "游戏装备方案已更名或替换，请重新绑定。" end
    if set.lost and set.lost > 0 then return nil, ("「%s」缺少 %d 件装备，请取回后再试。"):format(set.name,set.lost) end
    local api = C_EquipmentSet
    if not set.equipped and api.EquipmentSetContainsLockedItems then
        local ok,locked=pcall(api.EquipmentSetContainsLockedItems,set.id)
        if not ok or Secret(locked) or locked then return nil, "方案中有装备被锁定，请稍后再试。" end
    end
    local items,ignored=S.ManagerContents(set.id,binding.copies)
    if not items then return nil,ignored end
    for _,slot in ipairs(G.inventorySlots) do
        if items[slot] then return items,nil,set.equipped end
    end
    return nil,"该方案没有可切换的装备。"
end

local function Resolve(inv,slot,saved)
    local item
    if saved.guid then
        item = inv.byGuid[saved.guid]
    else
        local copies = inv.owned[saved.id] or {}
        if #copies > 1 then
            return nil, "有多件同 ID 装备，请手动穿好后保存当前穿戴"
        end
        item = copies[1] and inv.byGuid[copies[1].guid]
    end
    if not item or item.id ~= saved.id then return nil, "找不到指定装备 #"..saved.id.."，请取回背包" end
    if item.slot and item.slot ~= slot then return nil, "该装备正穿在其他部位，请先移到背包" end
    if not item.slot and (item.bag == nil or not item.index) then return nil, "装备不在随身背包" end
    return item
end

function S.BindingPlan(inv,binding,flags)
    if not binding then return end
    local items, reason, equipped = binding.items
    local originals=S.Originals()
    if S.Busy() or not flags.manual and next(originals) then
        items, reason = nil, "请先还原临时装备，再切换天赋配装。"
    elseif binding.id then
        items, reason, equipped = ReadSet(binding)
    end
    local selection, errors = {}, {}
    if reason then errors[1] = reason end
    for _,slot in ipairs(G.inventorySlots) do
        if items and items[slot] then
            if equipped then
                selection[slot]=inv.worn[slot]
                if not selection[slot] or selection[slot].id~=items[slot].id then
                    errors[#errors+1]=Slot(slot).." · 游戏方案与现有穿戴不同步，请稍后重试。"
                end
            else
                local item, issue = Resolve(inv,slot,items[slot])
                if item then selection[slot] = item
                else errors[#errors+1] = Slot(slot).." · "..issue end
            end
        end
    end
    -- A direct preset switch must also put back pieces unique to the previous
    -- temporary outfit. Validate the combined result before moving any item.
    for slot,saved in pairs(originals) do
        if not selection[slot] then
            local original = saved.empty and saved or inv.byGuid[saved.guid]
            if not original or not saved.empty and original.slot then
                errors[#errors+1] = Slot(slot).." · 请先取回原装备"
            else
                local restore={restore=true}
                for k,v in pairs(original) do restore[k]=v end
                selection[slot]=restore
            end
        end
    end
    local plan = S.CheckOutfit(inv,selection,flags)
    plan.boundItems=items
    for _,msg in ipairs(errors) do plan.blocked[#plan.blocked+1] = msg end
    return plan
end

-- Editing another group never uses the live equipment flyout or writes the
-- current group's clothes to a native set. Keep only item references in drafts.
function S.InactivePlan(inv,binding,draft)
    local items,why
    local backup=S.TalentBackup and S.TalentBackup(binding)
    if draft then
        items=draft.items
    elseif backup then
        items=backup
    elseif binding and binding.id~=nil then
        local set,err=S.ManagerSetInfo(binding.id)
        if set and set.name==binding.name then
            items,why=S.ManagerContents(binding.id,binding.copies)
            if items and set.equipped then
                for slot,item in pairs(items) do
                    local worn=inv.worn[slot]
                    if worn and worn.id==item.id then item.guid=worn.guid end
                end
            end
        else why=err or "角色方案已改变，请重新导入。" end
    elseif binding then
        items=binding.items
    else
        items={}
        for slot,item in pairs(inv.worn) do items[slot]={id=item.id,guid=item.guid} end
    end
    local p=S.BindingPlan(inv,{items=items or {}},{permanent=true,manual=true,otherGroup=true})
    if not items then
        p.blocked[1]=why or "暂时无法读取角色方案。"
        p.unreadable=true
    end
    p.editing=true
    return p
end

function S.SaveInactive(inv,group,prior,items,name,icon)
    if not Valid(inv.ctx) or inv.ctx.group~=S.Group() or group==inv.ctx.group or not editable(inv.ctx,group)
        or S.DB().groups[group]~=prior then return false,"天赋或绑定已改变，请重新选择。" end
    if InCombatLockdown() or UnitAffectingCombat and UnitAffectingCombat("player") or S.Busy() or S.SavingTalent() or next(S.Originals()) then
        return false,"请等脱战、换装完成并还原临时装备。" end
    local check=S.InactivePlan(inv,nil,{items=items})
    if check.blocked[1] then return false,check.blocked[1] end
    local snapshot,count={},0
    for _,slot in ipairs(G.inventorySlots) do
        if items[slot] then
            local item=check.changes[slot] or inv.worn[slot]
            if not item or not item.guid or item.locked or item.id~=items[slot].id then
                return false,Slot(slot).."已变化，请重新选择。"
            end
            snapshot[slot]={id=item.id,guid=item.guid}
            count=count+1
        end
    end
    if count==0 then return false,"请至少选择一件装备。" end
    S.DB().groups[group]={items=snapshot,count=count,label=name,icon=icon,enabled=true,pendingSync=true}
    if S.OnTalentBindingChanged then S.OnTalentBindingChanged(group) end
    return true,("已保存并启用天赋 %d 的方案。切换并穿齐后可同步到 C 键。"):format(group)
end

function S.GroupPlan(inv)
    local binding = Valid(inv.ctx) and S.DB().groups[inv.ctx.group]
    if not binding or binding.enabled~=true or S.MissingSet and S.MissingSet(binding) then return end
    return S.BindingPlan(inv,binding,{permanent=true})
end
