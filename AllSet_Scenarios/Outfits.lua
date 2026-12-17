-- Per-character presets. Display names never replace a Blizzard binding's identity.
local G,S=AllSetCore,AllSetCore.Scenarios
local defaults={talent="Interface\\Icons\\Ability_Marksmanship",custom="Interface\\Icons\\INV_Chest_Chain_04",
    special="Interface\\Icons\\Ability_Hunter_SniperShot",mount="Interface\\Icons\\Ability_Mount_RidingHorse"}
defaults.resistance="Interface\\Icons\\Spell_Holy_MagicalSentry"
local labels={talent="天赋换装",mount="骑速换装",special="特攻配装",custom="自定义",resistance="手动抗性"}
-- A page switch is independent of the global mode and each outfit's own
-- enabled flag. Retain saved items, pins and preferences while hidden.
S.OptionalFeatures={mount=labels.mount,special=labels.special,resistance="元素抗性"}
function S.FeatureEnabled(kind)
    if not S.OptionalFeatures[kind] then return true end
    local features=S.DB().features
    return features~=nil and features[kind]==true
end
local function outfits()
    local db=S.DB()
    db.outfits=db.outfits or {}
    return db.outfits
end
-- AllSetDB is per character. Only riding shares pins and a preferred set
-- across talent groups. Keep gear plans, hit floors and other tags separate.
local ridingKey="mount"
function S.RidingProfile()
    local db=S.DB()
    if not db.riding then db.riding={pins={}} end
    return db.riding
end
function S.SceneProfile(ctx,focus)
    if focus=="mount" or not focus and ctx.tags.mount then return S.RidingProfile() end
    return ctx.profile
end
function S.MigrateRiding()
    local db,riding=S.DB(),S.RidingProfile()
    local sets=outfits()
    -- Keep a whole set, never combine two different trinket layouts. Prefer
    -- an enabled set already in use, then the first group in stable order.
    local chosen,priority
    for key,v in pairs(sets) do
        if v.kind=="mount" and v.ridingProfile and v.items and next(v.items) then
            local rank=v.enabled and 1 or 0
            if v.enabled and db.managed and db.managed.outfitKey==key then rank=3
            elseif v.enabled and db.selected==key then rank=2 end
            if not chosen or rank>priority or rank==priority and key<chosen then chosen,priority=key,rank end
        end
    end
    if chosen and not sets[ridingKey] then
        local v=sets[chosen]
        sets[ridingKey],sets[chosen]=v,nil
        if v.label and v.label:match("^骑速 · 天赋 [12] · ") then v.label="骑速 · 全天赋" end
        if db.selected==chosen then db.selected=ridingKey end
        if db.managed and db.managed.outfitKey==chosen then db.managed.outfitKey=ridingKey end
        riding.pins.mount={}
        for slot,item in pairs(v.items) do riding.pins.mount[slot]=item.guid end
    end
    for key,v in pairs(sets) do
        if v.kind=="mount" and v.ridingProfile then
            if key~=ridingKey then v.enabled=false end
            v.ridingProfile=nil
        end
    end
    local profiles={}
    for id in pairs(db.profiles or {}) do profiles[#profiles+1]=id end
    table.sort(profiles)
    for _,id in ipairs(profiles) do
        local p=db.profiles[id]
        if p.preferred and p.preferred.mount then
            local key=p.preferred.mount
            if key==chosen then key=ridingKey end
            local v=sets[key]
            if v and v.kind=="mount" and v.enabled then
                riding.preferred=riding.preferred or {}
                riding.preferred.mount=riding.preferred.mount or key
            end
            p.preferred.mount=nil
        end
        if p.pins and p.pins.mount then
            if next(p.pins.mount) and not riding.pins.mount then riding.pins.mount=p.pins.mount end
            p.pins.mount=nil
        end
    end
end
local function groupOf(key)
    return tonumber(type(key)=="string" and key:match("^group:([12])$") or "")
end
function S.Saved(key)
    if not key then return end
    local group=groupOf(key)
    if group then
        local v=S.DB().groups[group]
        if not (S.MissingSet and S.MissingSet(v)) then return v end
        return
    end
    local v=outfits()[key]
    if v and S.FeatureEnabled(v.kind) then return v end
end
-- A binding follows the character's icon. Cache the last verified texture
-- for temporary API failures, never one from a renamed or recycled set.
local function refreshBinding(v)
    if not v or v.id==nil then return end
    if S.TalentBackup and S.TalentBackup(v) then return end
    local set=S.ManagerSetInfo(v.id)
    if set and set.name==v.name then
        v.icon=set.icon or v.icon
        return set
    end
end
function S.OutfitIcon(v)
    refreshBinding(v)
    return v and v.icon
end
local function entry(key,v,group)
    local set=refreshBinding(v)
    local kind=group and "talent" or v.kind or "custom"
    local name=v.label or v.name or (group==2 and "次要天赋" or "主要天赋")
    return {key=key,name=name,icon=v.icon or defaults[kind],enabled=v.enabled==true,
        detail=labels[kind],kind=kind,tag=v.tag,group=group,boundEquipped=set and set.equipped==true}
end
function S.OutfitList(all)
    local rows={}
    for group=1,2 do
        local v=S.Saved("group:"..group)
        if v and (all or v.enabled==true) then rows[#rows+1]=entry("group:"..group,v,group) end
    end
    local saved={}
    for k,v in pairs(outfits()) do
        if (all or v.enabled==true) and S.FeatureEnabled(v.kind) then saved[#saved+1]=entry(k,v) end
    end
    table.sort(saved,function(a,b)return a.key>b.key end)
    for _,r in ipairs(saved) do rows[#rows+1]=r end
    return rows
end

local function changed()
    if S.RefreshHUD then S.RefreshHUD() end
    S.Queue()
end
function S.EnableSaved(key,enabled)
    local v=S.Saved(key)
    if not v or S.Busy() or InCombatLockdown() then return false end
    v.enabled=enabled==true
    changed()
    return true
end
function S.EditSaved(key,name,icon,enabled)
    local v=S.Saved(key)
    if not v or not name or name=="" then return false,"方案已失效或名称为空。" end
    if v.id~=nil then icon=S.OutfitIcon(v) end
    v.label,v.icon,v.enabled=name,icon,enabled==true
    changed()
    return true
end
function S.RemoveSaved(key)
    local db=S.DB()
    if S.Busy() then return false,"请等待换装完成。" end
    local v=S.Saved(key)
    if not v then return false,"方案已移除。" end
    local riding=S.RidingProfile()
    if key==ridingKey then riding.pins.mount=nil end
    if riding.preferred and riding.preferred.mount==key then riding.preferred.mount=nil end
    local group=groupOf(key)
    if group then db.groups[group]=nil else outfits()[key]=nil end
    for _,profile in pairs(db.profiles or {}) do
        for tag,id in pairs(profile.preferred or {}) do
            if id==key then profile.preferred[tag]=nil end
        end
    end
    if db.selected==key then db.selected=nil end
    changed()
    return true
end

function S.NeedsRidingImport()
    return S.FeatureEnabled("mount") and not outfits()[ridingKey] and next(S.RidingProfile().pins.mount or {})~=nil
end

local function storeRiding(inv,pins)
    local prior=outfits()[ridingKey]
    local items,count,icon={},0,nil
    for _,slot in ipairs(G.inventorySlots) do
        local guid=pins[slot]
        if guid then
            local it=inv.byGuid[guid]
            if not it then return nil,G.shortSlots[S.slotIndex[slot]].." · 指定的骑速装备不在背包或身上。" end
            items[slot]={guid=guid,id=it.id}
            icon=icon or it.icon
            count=count+1
        end
    end
    if count==0 then return nil,"没有可用的骑速部位。" end
    outfits()[ridingKey]={kind="mount",tag="mount",enabled=true,
        label=prior and prior.label or "骑速 · 全天赋",
        icon=prior and prior.icon or icon or defaults.mount,items=items,count=count}
    return ridingKey
end

function S.SetRidingPins(inv,pins)
    local ctx=inv.ctx
    if not S.FeatureEnabled("mount") or S.Busy() or InCombatLockdown() or S.Context().profileID~=ctx.profileID then
        return false,"天赋或换装状态已变化，请稍后重新指定。"
    end
    local riding=S.RidingProfile()
    if next(pins) then
        local saved,reason=storeRiding(inv,pins)
        if not saved then return false,reason end
        riding.pins.mount=pins
        if riding.preferred then riding.preferred.mount=nil end
    else
        riding.pins.mount=nil
        if outfits()[ridingKey] then return S.RemoveSaved(ridingKey) end
    end
    local managed=S.DB().managed
    if managed and managed.automatic and managed.mount then managed.key=nil end
    changed()
    return true
end

-- A 2.5.0 pin contains only an instance GUID. Wait for the matching
-- inventory scan to recover its item ID. Never revive a disabled outfit.
function S.RidingSelection(inv,preview)
    if S.NeedsRidingImport() then
        local created,why=storeRiding(inv,S.RidingProfile().pins.mount)
        if created and S.RefreshHUD then S.RefreshHUD() end
        return created,why
    end
    local v=S.Saved(ridingKey)
    if v and (v.enabled or preview) then return ridingKey end
end

-- Custom outfits are full snapshots. Context outfits store just their chosen
-- slots, including matching pieces which were already worn at save time.
function S.SaveOutfit(inv,plan,name,icon,enabled,tag)
    if S.Busy() or InCombatLockdown() or inv.incomplete or inv.ctx.profileID~=S.Context().profileID then
        return nil,"请等装备和天赋读取完成后再保存。"
    end
    if not name or name=="" or plan and plan.blocked[1] then return nil,"请先检查方案名称与装备。" end
    local kind=not plan and "custom" or plan.resistance and "resistance" or plan.mount and "mount" or "special"
    if not S.FeatureEnabled(kind) then return nil,"请先开启「"..labels[kind].."」。" end
    if kind=="resistance" then tag=plan.resistance end
    local items,count={},0
    local tags=plan and S.MatchTags(inv.ctx,tag)
    for _,slot in ipairs(G.inventorySlots) do
        local worn=inv.worn[slot]
        local item=not plan and worn or plan and (plan.changes[slot] or plan.selection and plan.selection[slot])
        if plan and plan.mount and plan.boundItems then
            local bound=plan.boundItems[slot]
            item=bound and inv.byGuid[bound.guid]
        end
        if not item and kind=="resistance" and S.ResistValue(worn,tag)>0 then item=worn end
        if plan and not plan.boundItems and not item and worn and ((worn.data and S.Matches(worn.data,tags))
            or (worn.enhancement and S.Matches(worn.enhancement,tags))) then item=worn end
        if item and not item.empty then
            if not item.guid or not inv.byGuid[item.guid] or inv.byGuid[item.guid].id~=item.id then
                return nil,"物品尚未载入，请重新预览。"
            end
            items[slot]={guid=item.guid,id=item.id}
            count=count+1
        end
    end
    if count==0 then return nil,"没有可保存的装备，可在「我的方案」保存当前穿戴。" end
    local db=S.DB()
    db.serial=(db.serial or 0)+1
    local key=("set:%08d"):format(db.serial)
    local v={items=items,count=count,kind=kind,tag=tag,label=name,icon=icon,enabled=enabled==true}
    if kind=="special" then
        v.profileID=inv.ctx.profileID
        if not tag then
            v.conditions={}
            for t in pairs(inv.ctx.tags) do if t~="mount" then v.conditions[t]=true end end
        end
    end
    outfits()[key]=v
    if not plan and enabled==true then db.selected=key end
    changed()
    return key
end

function S.SavedPlan(inv,key,manualPreview,automatic)
    local v=S.Saved(key)
    if not v or (not manualPreview and v.enabled~=true) then return end
    local group=groupOf(key)
    local mount=v.kind=="mount"
    local binding=mount and S.RidingBinding(inv,v,automatic and key==ridingKey) or v
    local p=S.BindingPlan(inv,binding,{permanent=group~=nil,manual=true,mount=mount})
    p.outfitKey,p.savedKind=key,group and "talent" or v.kind
    if v.kind=="resistance" then
        if not (S.Resistances and S.Resistances[v.tag]) then
            p.blocked[#p.blocked+1]="抗性类型未知，请重新保存方案。"
        else
            S.MeasureResistance(inv,p,v.tag)
        end
    elseif mount then
        local tags=S.MatchTags(inv.ctx,"mount")
        p.boundItems,p.regional=v.items,binding.extra or 0
        p.repin=binding.repin
        p.rideSuppressed=binding.suppressed
        p.gain=S.CheckRidingBenefit(p,tags)
        for _,piece in pairs(binding.items) do
            local item=inv.byGuid[piece.guid]
            if item and not (item.data and S.Matches(item.data,tags) or item.enhancement and S.Matches(item.enhancement,tags)) then
                p.blocked[#p.blocked+1]=item.name.." 不符合当前骑乘条件"
            end
        end
    elseif v.kind=="special" and p.count>0 then
        if v.tag and not inv.ctx.tags[v.tag] then
            p.warnings[#p.warnings+1]="当前场景未触发「"..S.Tags[v.tag].."」"
        end
        if v.conditions then
            for t in pairs(v.conditions) do
                if not inv.ctx.tags[t] then
                    p.warnings[#p.warnings+1]="当前场景未触发「"..(S.Tags[t] or "原场景").."」"
                    break
                end
            end
        end
        S.CheckSavedBenefit(p)
    end
    return p
end

function S.SetPreferred(ctx,key)
    local v=S.Saved(key)
    if not v or not v.tag or v.kind=="resistance" or v.enabled~=true then return end
    local profile=S.SceneProfile(ctx,v.tag)
    profile.preferred=profile.preferred or {}
    local prefs=profile.preferred
    if prefs[v.tag]==key then prefs[v.tag]=nil else prefs[v.tag]=key end
    changed()
end
function S.Preferred(ctx,focus)
    local prefs=S.SceneProfile(ctx,focus).preferred
    if not prefs then return end
    -- Stable choice when a target and terrain both have saved preferences.
    local choice, chosen
    for tag,key in pairs(prefs) do
        local v=S.Saved(key)
        if v and v.kind~="resistance" and v.enabled==true and v.tag==tag and (focus==tag or not focus and ctx.tags[tag]
            and (not ctx.tags.mount or tag=="mount")) and (not chosen or tag<chosen) then
            choice,chosen=key,tag
        end
    end
    if choice then
        local pins={}
        for slot,item in pairs(S.Saved(choice).items) do pins[slot]=item.guid end
        return pins,choice
    end
end

function S.CanAutoUse(ctx,key)
    local v=S.Saved(key)
    if not v or v.kind=="resistance" or v.enabled~=true then return false end
    local group=groupOf(key)
    if group then return group==ctx.group end
    if not v.items or not next(v.items) then return false end
    if ctx.tags.mount then
        return v.kind=="mount"
    end
    if v.kind~="special" then return false end
    -- An explicit per-profile preference can reuse a preset made on another spec.
    local prefs=ctx.profile.preferred
    if v.profileID and v.profileID~=ctx.profileID and not (prefs and v.tag and prefs[v.tag]==key) then return false end
    if v.tag then return ctx.tags[v.tag]==true end
    if not v.conditions or not next(v.conditions) then return false end
    for t in pairs(v.conditions) do if not ctx.tags[t] then return false end end
    return true
end

-- Only enabled snapshots can trigger a swap. Regional riding upgrades are
-- evaluated inside their base outfit and never become standalone triggers.
function S.AutomaticPlan(inv)
    local ctx=inv.ctx
    local _,preferred=S.Preferred(ctx)
    if ctx.tags.mount and not preferred then
        local key,reason=S.RidingSelection(inv)
        if reason then return nil,reason end
        if key and S.CanAutoUse(ctx,key) then
            local exact=S.SavedPlan(inv,key,false,true)
            local why=exact.blocked[1] or exact.warnings[1]
            if why then return nil,"指定骑速装备 · "..why end
            return exact
        end
    end
    local best,issue
    for _,entry in ipairs(S.OutfitList()) do
        local key=entry.key
        if not entry.group and S.CanAutoUse(ctx,key) then
            local p=S.SavedPlan(inv,key,false,true)
            local why=p.blocked[1] or p.warnings[1]
            if why then
                issue=issue or (entry.name.." · "..why)
            elseif key==preferred then
                return p
            elseif not best or (p.gain or 0)>(best.gain or 0)+0.0001
                or p.count==0 and math.abs((p.gain or 0)-(best.gain or 0))<=0.0001 then
                best=p
            end
        end
    end
    return best,issue
end

local function equipped(v,slots,boundEquipped)
    local backup=S.TalentBackup and S.TalentBackup(v)
    if v.id~=nil and not backup then return boundEquipped end
    local items=backup or v.items
    if not items or not next(items) then return false end
    for slot,item in pairs(items) do
        if slots[slot]==nil then
            local loc=ItemLocation:CreateFromEquipmentSlot(slot)
            local guid
            if loc and (not C_Item.DoesItemExist or C_Item.DoesItemExist(loc)) then guid=C_Item.GetItemGUID(loc) end
            if issecretvalue and issecretvalue(guid) then return false end
            slots[slot]=guid or false
        end
        if slots[slot]~=item.guid then return false end
    end
    return true
end

function S.SceneLabel(ctx)
    if S.defending and ctx.tags.mount then return "主动防御" end
    if ctx.tags.mount and S.FeatureEnabled("mount") then return "骑乘中" end
    if not S.FeatureEnabled("special") then return ctx.zone and ctx.zone~="" and ctx.zone or "日常" end
    if ctx.boss then return ctx.boss end
    local tags={}
    for tag in pairs(ctx.tags) do
        if tag~="mount" and S.Tags[tag] then tags[#tags+1]=S.Tags[tag] end
    end
    table.sort(tags)
    return tags[1] or (ctx.zone~="" and ctx.zone) or "日常"
end

function S.HUDState(ctx)
    local db=S.DB()
    ctx=ctx or S.Context()
    local state={auto=db.auto==true,busy=S.Busy(),entries=S.OutfitList(),group=ctx.group}
    local slots={}
    for _,row in ipairs(state.entries) do
        local v=S.Saved(row.key)
        row.equipped=v and equipped(v,slots,row.boundEquipped)
    end
    S.UpdateHUDScene(state,ctx)
    return state
end

-- Use the last verified worn slots for display only. More than one outfit
-- can match those slots, so re-evaluate the winning icon as targets change.
function S.UpdateHUDScene(state,ctx)
    local db,active,best=S.DB(),nil,0
    state.scene=S.SceneLabel(ctx)
    state.rideTags=ctx.tags.mount and S.FeatureEnabled("mount") and ctx.tags or nil
    for _,row in ipairs(state.entries) do
        row.active=nil
        if row.equipped then
            local weight=db.selected==row.key and 5 or row.tag and ctx.tags[row.tag] and 4
                or row.group==state.group and 3 or row.group and 1 or 2
            if weight>best then active,best=row,weight end
        end
    end
    state.activeKey=active and active.key
    if active then
        active.active=true
        state.name,state.icon=active.name,active.icon
    else
        local managed=db.managed and db.originals and next(db.originals)
        local kind=managed and (db.managed.kind or db.managed.manualOnly and "resistance" or db.managed.mount and "mount" or "special") or ctx.tags.mount and "mount" or "custom"
        if not S.FeatureEnabled(kind) then managed,kind=nil,"custom" end
        state.name=managed and labels[kind] or "当前穿戴"
        state.icon=defaults[kind]
    end
end

function S.OpenPanel()
    if not (AllSetWindow and AllSetWindow:IsShown() and G.GetActiveTab()=="scenarios") then
        G.ToggleWindow("scenarios")
    end
end
function S.SelectOutfit(key)
    if not G.IsModuleEnabled("scenarios") or S.Busy() or InCombatLockdown() then
        return S.Notify("请等脱战或换装完成。")
    end
    local plan=S.SavedPlan(S.Scan(S.Context()),key)
    if not plan then return S.Notify("方案已停用或删除。") end
    if plan.blocked[1] or plan.warnings[1] then
        S.OpenPanel()
        S.PreviewSaved(key)
        return S.Notify(plan.blocked[1] or "请先核对风险，再手动确认换装。")
    end
    if plan.count==0 then
        S.DB().selected=key
        changed()
        return S.Notify("已穿戴此方案。")
    end
    return S.Run(plan,false,false)
end
