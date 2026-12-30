local G,S=AllSetCore,AllSetCore.Scenarios
local addonName=...
local UI,M=G.UI,{}
G.Tabs.scenarios=M
local f,inv,plan,focus,risk,consent,savedKey,slot
local section,page,filter,query,warning,comparison="talent",1,"match","",1,false
local targetGroup,activeGroup,encounter
local draft
local tabs={{"talent","天赋换装"},{"mount","骑速换装"},{"special","特攻配装"},{"resistance","元素抗性"},{"saved","我的方案"}}
local resistFilters={{"match","全部抗装"},{"owned","已持有"},{"missing","待获取"}}
local filters={{"match","当前类型"},{"goal","专精目标装"},{"all","全部特攻"},{"owned","穿戴与背包"},{"bis","专精 BiS"},{"raid","团本掉落"},{"world","全服装备"}}
local rows={}
local refresh,render,showList

local function label(parent,x,y,w,size,dim)
    local t=UI.MakeLabel(parent,size or 12,dim and 0.69 or 0.95,dim and 0.77 or 0.97,dim and 0.84 or 1)
    t:SetPoint("TOPLEFT",x,-y)
    t:SetWidth(w)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    return t
end

local function button(parent,x,y,w,text,fn,kind)
    local b=UI.MakeButton(parent,w,24,text,kind or "default")
    b:SetPoint("TOPLEFT",x,-y)
    b:SetScript("OnClick",fn)
    return b
end

local function tooltip(parent,title,body)
    GameTooltip:SetOwner(parent,"ANCHOR_RIGHT")
    GameTooltip:SetText(title,1,0.85,0.4)
    for _,line in ipairs(body) do
        if line~="" then GameTooltip:AddLine(line,0.9,0.94,1,true) end
    end
    GameTooltip:Show()
end
local function hide() GameTooltip:Hide() end

local function isGuide()
    return section=="special" or section=="mount" or section=="resistance"
end
local function choose(key,which,scene)
    section=which or section
    inv,plan=nil,nil
    encounter=scene
    if section=="mount" then key="mount" end
    if section=="resistance" then key=key or S.ResistOrder[1] end
    targetGroup=S.Group()
    focus,risk,page,warning,consent,slot,comparison=key,nil,1,1,nil,nil,false
    filter,query="match",""
    f.search:SetText("")
    refresh()
end
function S.PreviewSaved(key)
    savedKey=key
    choose(nil,"saved")
end

local function progress(tag)
    local set=f.coverage and f.coverage[tag]
    return set and ("%d / %d"):format(set.have,set.total) or "0 / 0"
end
local function typesMenu(self)
    if section=="resistance" then
        local entries={}
        for _,key in ipairs(S.ResistOrder) do
            local tag=key
            entries[#entries+1]={text=S.Resistances[tag].name,sub=progress(tag),checked=focus==tag,
                onClick=function() choose(tag,"resistance") end}
        end
        return UI.ShowDropdown(self,entries,214,"TOPLEFT")
    end
    local entries={{text="跟随当前场景",sub=progress("current"),checked=not focus,onClick=function() choose(nil) end}}
    local keys={}
    for tag in pairs(S.Tags) do if tag~="mount" then keys[#keys+1]=tag end end
    table.sort(keys,function(a,b)
        if (not not inv.ctx.tags[a])~=(not not inv.ctx.tags[b]) then return inv.ctx.tags[a] end
        return S.Tags[a]<S.Tags[b]
    end)
    for _,key in ipairs(keys) do
        local tag=key
        entries[#entries+1]={text=S.Tags[tag],checked=focus==tag,sub=(inv.ctx.tags[tag] and "当前    " or "")..progress(tag),
            onClick=function() choose(tag,"special") end}
    end
    UI.ShowDropdown(self,entries,294,"TOPLEFT")
end

local function encountersMenu(self)
    local entries={{text="通用"..S.Resistances[focus].short,sub="不指定首领",checked=not encounter,
        onClick=function() choose(focus,"resistance") end}}
    local groups={}
    for _,key in ipairs(S.ResistOrder) do
        local tag,school=key,S.Resistances[key]
        for _,row in ipairs(school.scenes) do
            local scene,zone=row,row[1]
            local group=groups[zone]
            if not group then
                group={text=zone,checked=encounter and encounter[1]==zone,schools={},menu={
                    {text="← 返回副本列表",sub=zone,onClick=function() encountersMenu(self) end}}}
                group.onClick=function() UI.ShowDropdown(self,group.menu,349,"TOPLEFT") end
                groups[zone]=group
                entries[#entries+1]=group
            end
            if not group.schools[tag] then
                group.schools[tag]=true
                group.schools[#group.schools+1]=school.short
                group.sub=table.concat(group.schools," / ").."  >"
            end
            group.menu[#group.menu+1]={text=scene[2].." · "..school.short,sub=scene[3],checked=scene==encounter,
                onClick=function() choose(tag,"resistance",scene) end}
        end
    end
    entries[1].sub=("%d 个副本 / 分区 · 滚轮浏览"):format(#entries-1)
    UI.ShowDropdown(self,entries,349,"TOPLEFT")
end

local function filterMenu(self)
    local entries={}
    for _,pair in ipairs(section=="resistance" and resistFilters or filters) do
        local key=pair[1]
        entries[#entries+1]={text=pair[2],checked=filter==key,onClick=function()
            filter,page=key,1
            refresh(key=="world" and not inv.world)
        end}
    end
    UI.ShowDropdown(self,entries,168)
end


local function savedMenu(self)
    local entries={}
    for _,r in ipairs(S.OutfitList(true)) do
        local k=r.key
        entries[#entries+1]={text=r.name,sub=r.enabled and r.detail or "已停用",checked=k==savedKey,
            onClick=function() S.PreviewSaved(k) end}
    end
    if #entries==0 then return S.Notify("点击「保存穿戴」即可创建第一套方案。") end
    UI.ShowDropdown(self,entries,270)
end

-- Selecting a card changes which binding is edited. The icon and activation
-- button both wait for the client to confirm a real talent change.
local function selectTalent(group)
    if section~="talent" or not inv or S.Busy() or InCombatLockdown() then return end
    if not S.TalentGroupInfo(group).available then return S.Notify("尚未解锁这栏天赋。") end
    targetGroup,slot,consent,page,warning=group,nil,nil,1,1
    refresh()
end
local function activateTalent(group)
    if section~="talent" or S.SavingTalent() then return end
    if group==S.Group() then return selectTalent(group) end
    if draft and draft.group==group then
        selectTalent(group)
        return S.Notify("有未保存的换选，请先保存或撤销修改。")
    end
    local _,message=S.ActivateTalentGroup(group)
    S.Notify(message)
end
local function resumeTalent(self)
    if section~="talent" or not self:IsEnabled() or S.SavingTalent() then return end
    local key="group:"..targetGroup
    local binding=S.Saved(key)
    if not binding or binding~=self.binding or binding.enabled or inv.ctx.group~=S.Group() then return refresh() end
    if not S.EnableSaved(key,true) then return S.Notify("请等脱战或换装完成后再启用。") end
    S.Notify(("已启用天赋 %d 的装备方案，切换到该天赋时自动换装。"):format(targetGroup))
    refresh()
end
local function validTarget(ctx,group,prior)
    return section=="talent" and targetGroup==group and S.Group()==ctx.group
        and S.DB().groups[group]==prior
end

local function bindMenu(self)
    local ctx,group=inv.ctx,targetGroup
    local prior=S.DB().groups[group]
    local sets,why=S.ManagerSets()
    if #sets==0 then return S.Notify(why or "角色装备管理还没有方案。点「保存」可从当前穿戴新建。") end
    local entries={{text="从角色装备管理导入 · 天赋 "..group,isHeader=true}}
    for _,set in ipairs(sets) do
        local id,name=set.id,set.name
        local conflict,owner=S.BindingConflict(group,set)
        entries[#entries+1]={text=name,disabled=conflict~=nil,
            sub=owner and ("天赋 %d 已绑定"):format(owner) or set.equipped and "已穿戴" or (set.lost or 0)>0 and "缺件" or nil,
            checked=prior and prior.id==id and prior.name==name,onClick=not conflict and function()
                if not validTarget(ctx,group,prior) then return S.Notify("天赋或方案已改变，请重新选择。") end
                local current,reason=S.ManagerSetInfo(id)
                if not current or current.name~=name then return S.Notify(reason or "角色方案已变化，请重新选择。") end
                local taken=S.BindingConflict(group,current)
                if taken then return S.Notify(taken) end
                local equip=group==ctx.group and not current.equipped
                local hint=("将「%s」绑定到天赋 %d 并启用。"):format(name,group)
                    ..(equip and "同时穿上此方案，套装效果和命中可能改变。" or "当前穿戴不变。")
                    ..(prior and "替换原绑定，保留角色装备管理中的方案。" or "")
                S.ConfirmTalent(f.parent,"导入到天赋 "..group,current.icon,hint,equip and "导入并穿上" or "确认导入",false,function()
                    if not validTarget(ctx,group,prior) then return S.Notify("天赋或方案已改变，请重新导入。") end
                    local ok,text=S.BindGroup(ctx,id,name,group)
                    if not ok then return S.Notify(text) end
                    slot,consent,page=nil,nil,1
                    if not refresh() or not equip or group~=inv.ctx.group then return S.Notify(text) end
                    if plan.blocked[1] then return S.Notify("已导入，暂不能换装 · "..plan.blocked[1]) end
                    if plan.count>0 then return S.Run(plan,true,false) end
                    S.Notify(text)
                end)
            end}
    end
    UI.ShowDropdown(self,entries,280)
end

local function detach()
    local ctx,group=inv.ctx,targetGroup
    local prior=S.DB().groups[group]
    if not prior or section~="talent" then return end
    S.ConfirmTalent(f.parent,"解除天赋 "..group.." 的绑定",S.OutfitIcon(prior),
        "停止切换到这栏天赋时的自动换装。当前穿戴和角色装备管理中的方案都会保留。","解除绑定",true,function()
        if not validTarget(ctx,group,prior) then return S.Notify("天赋或方案已改变，请重新选择。") end
        local ok,text=S.RemoveSaved("group:"..group)
        if not ok then return S.Notify(text) end
        S.OnTalentBindingChanged(group)
        refresh()
    end)
end

local function hitMenu(self)
    local entries={}
    for n=0,30,0.5 do
        local value=n
        entries[#entries+1]={text=value==0 and "不设命中下限" or ("命中下限 %g%%"):format(value),
            checked=value==inv.ctx.floor,onClick=function() inv.ctx.profile.floor=value; refresh() end}
    end
    UI.ShowDropdown(self,entries,180)
end

local function pinMenu(self)
    local row=self.entry
    local item=row.item
    if row.data and row.data.pending then return S.Notify("物品抗性尚未确认，请稍后再试。") end
    if not item or not item.guid then
        if SetItemRef then return SetItemRef("item:"..row.id,"["..row.name.."]","LeftButton") end
        return S.Notify(row.name.." · "..S.Source(row))
    end
    local tag=focus
    if not tag then
        for _,k in ipairs(row.data and row.data.tags or {}) do
            if inv.ctx.tags[k] then tag=k; break end
        end
        tag=tag or (row.data and row.data.tags and row.data.tags[1])
    end
    if not tag then return S.Notify("请先在上方选择要配置的特攻类型。") end
    if tag=="mount" and section~="mount" then return S.Notify("请在「骑速换装」中指定骑速装备。") end
    local profile=inv.ctx.profile
    local pins=S.Pins(inv.ctx,tag) or {}
    local entries={{text=tag=="mount" and "全天赋共用 · 指定即启用" or S.TagLabel({tag}).." · 指定位置",isHeader=true}}
    for _,index in ipairs(item.indices) do
        local slot=G.inventorySlots[index]
        if not item.slot or item.slot==slot then
            local checked=pins[slot]==item.guid
            entries[#entries+1]={text=(checked and "取消指定 · " or "指定 · ")..G.shortSlots[index],checked=checked,onClick=function()
                if not inv or profile~=inv.ctx.profile or S.Busy() or InCombatLockdown() then return end
                local updated={}
                for s,guid in pairs(pins) do if guid~=item.guid then updated[s]=guid end end
                if not checked then updated[slot]=item.guid end
                if tag=="mount" then
                    if section~="mount" then return end
                    local ok,why=S.SetRidingPins(inv,updated)
                    if not ok then return S.Notify(why) end
                else
                    profile.pins[tag]=updated
                    if profile.preferred then profile.preferred[tag]=nil end
                end
                focus,risk,page=tag,nil,1
                refresh()
            end}
        end
    end
    UI.ShowDropdown(self,entries,196)
end

local function currentKey()
    if section=="saved" then return savedKey end
    if section=="talent" then return "group:"..targetGroup end
end

-- A riding preview must never turn the separate combat tab into a riding plan.
local function previewInventory(data)
    if section~="special" or not data.ctx.tags.mount then return data end
    local ctx=setmetatable({tags={}},{__index=data.ctx})
    for k,v in pairs(data.ctx.tags) do if k~="mount" then ctx.tags[k]=v end end
    return setmetatable({ctx=ctx},{__index=data})
end
local function buildPlan(data)
    if section=="talent" and targetGroup~=data.ctx.group then
        if draft and (draft.group~=targetGroup or draft.prior~=S.DB().groups[targetGroup]) then draft=nil end
        return S.InactivePlan(data,S.Saved(currentKey()),draft)
    end
    if not isGuide() then
        local p=S.SavedPlan(data,currentKey(),true)
        if p then return p end
        return S.CheckOutfit(data,{},{permanent=section=="talent"})
    end
    local preview=previewInventory(data)
    local pins,key=S.Preferred(preview.ctx,focus)
    if section=="mount" and not key then
        local riding,why=S.RidingSelection(preview,true)
        if why then
            local blocked=S.CheckOutfit(preview,{},{mount=true})
            blocked.blocked[1]=why
            return blocked
        end
        key=riding
    end
    if section=="mount" and key then return S.SavedPlan(preview,key,true) end
    local p=S.Plan(preview,focus,pins or S.Pins(preview.ctx,focus))
    p.ctx,p.outfitKey=data.ctx,key
    if risk and p.risk then
        p.risk.ctx=data.ctx
        return p.risk
    end
    risk=nil
    return p
end

local function fingerprint(p)
    local parts={S.SceneKey(p.ctx),tostring(p.ctx.floor),tostring(p.hitAfter),table.concat(p.warnings,"/"),
        table.concat(p.blocked,"/"),tostring(p.permanent),tostring(p.mount),tostring(p.outfitKey)}
    for _,slot in ipairs(G.inventorySlots) do
        local item=p.changes[slot]
        if item then
            parts[#parts+1]=slot.."="..tostring(item.guid).."/"..tostring(item.before.guid).."/"..tostring(item.link)
        end
    end
    return table.concat(parts,"|")
end

local function apply()
    if not plan or InCombatLockdown() or S.Busy() then return S.Notify("请等脱战或换装完成。") end
    if section=="talent" and targetGroup~=S.Group() then
        draft=nil
        return refresh()
    end
    local now=S.Scan(S.Context())
    local fresh=buildPlan(now)
    local signature=fingerprint(fresh)
    if signature~=fingerprint(plan) then refresh(); return S.Notify("装备或场景有变化，请核对新方案。") end
    if fresh.blocked[1] then return S.Notify(fresh.blocked[1]) end
    if fresh.warnings[1] and (not consent or consent.key~=signature or GetTime()>consent.expires) then
        consent={key=signature,expires=GetTime()+12}
        for _,text in ipairs(fresh.warnings) do S.Notify(text) end
        f.apply.label:SetText("确认风险并换装")
        f.apply:SetKind("gold")
        C_Timer.After(12,function()
            if consent and consent.key==signature and GetTime()>=consent.expires then consent=nil; render() end
        end)
        return
    end
    consent=nil
    S.Run(fresh,#fresh.warnings>0,false)
end




local function save(editing)
    if S.Busy() or InCombatLockdown() or not plan then return end
    local key=currentKey()
    local prior=key and S.Saved(key)
    local kind=section
    local ctx=inv.ctx
    if kind=="talent" then return end
    if editing and key and key:match("^group:") then
        choose(nil,"talent")
        return selectTalent(tonumber(key:match("%d+")))
    end
    local icons={}
    local name,icon
    local title=kind=="mount" and "骑速换装" or kind=="special" and (focus and S.Tags[focus] or S.SceneLabel(previewInventory(inv).ctx)).."特攻"
        or kind=="resistance" and (encounter and encounter[2].." · " or "")..S.Resistances[focus].name
        or "自定义配装"
    if editing and not prior then return end
    if editing then
        name=prior.label or prior.name
        icon=S.OutfitIcon(prior)
    end
    for _,s in ipairs(G.inventorySlots) do
        local item=plan.changes[s] or inv.worn[s]
        if item and item.icon then icons[#icons+1]=item.icon end
    end
    local signature=fingerprint(plan)
    local worn={}
    for s,item in pairs(inv.worn) do worn[s]=item.guid end
    local tag=focus
    if not tag and kind=="special" then
        for k in pairs(previewInventory(inv).ctx.tags) do
            if tag then tag=nil; break end
            tag=k
        end
    end
    local opts={title=editing and "编辑方案" or "保存方案",
        name=name or title,icon=icon or (kind=="mount" and "Interface\\Icons\\Ability_Mount_RidingHorse")
            or icons[1] or "Interface\\Icons\\INV_Chest_Chain_04",
        icons=icons,enabled=editing and prior.enabled==true or false,
        hint=(kind=="resistance" or editing and prior.kind=="resistance") and "启用后可从悬浮菜单手动切换。抗性方案不参与自动换装。"
            or editing and "停用后将从悬浮菜单隐藏，自动挡也将跳过这套方案。"
            or kind=="saved" and "保存身上装备的实际副本，空部位保持不变。"
            or tag and "勾选「启用方案」才会加入悬浮菜单并参与自动切换。"
            or "保存预览中的替换部位，指定单一类型后还可设为首选。"}
    if editing then
        opts.onDelete=function()
            local ok,msg=S.RemoveSaved(key)
            if ok then savedKey=nil; refresh() end
            return ok,msg
        end
    end
    opts.onSave=function(label,texture,enabled)
        if InCombatLockdown() or S.Busy() then return false,"战斗或换装中，请稍后重试。" end
        if editing then
            local ok,msg=S.EditSaved(key,label,texture,enabled)
            if ok then refresh() end
            return ok,msg
        end
        local fresh=S.Scan(S.Context())
        if fresh.ctx.profileID~=ctx.profileID or section~=kind then return false,"天赋已变化，请重新预览。" end
        for _,s in ipairs(G.inventorySlots) do
            local item=fresh.worn[s]
            if worn[s]~=(item and item.guid) then return false,"身上装备已变化，请重新预览。" end
        end
        local p=isGuide() and buildPlan(fresh) or nil
        if p and signature~=fingerprint(p) then return false,"推荐已变化，请重新预览。" end
        local id,why=S.SaveOutfit(previewInventory(fresh),p,label,texture,enabled,tag)
        if not id then return false,why end
        S.PreviewSaved(id)
        return true
    end
    S.EditOutfit(f.parent,opts)
end

local function saveOther(ctx,group,prior)
    local info=S.TalentGroupInfo(group)
    local title="天赋 "..group.." · "..info.name
    local selection=plan.boundItems
    local originalDraft=draft
    if plan.blocked[1] then return S.Notify(plan.blocked[1]) end
    S.EditOutfit(f.parent,{talent=true,title="保存到"..title,saveText="保存并启用",
        name=prior and (prior.label or prior.name) or title,icon=prior and S.OutfitIcon(prior) or info.icon,
        hint="保存在 All Set，当前穿戴不变。切换天赋并穿齐后，可同步到 C 键。",
        onSave=function(name,icon)
            if draft~=originalDraft or not validTarget(ctx,group,prior) then return false,"天赋或方案已改变，请重新保存。" end
            local ok,msg=S.SaveInactive(S.Scan(S.Context()),group,prior,selection,name,icon)
            if not ok then return false,msg end
            draft=nil
            S.Notify(msg)
            refresh()
            return true
        end})
end

local function saveTalent(asNew)
    if section~="talent" or S.Busy() or S.SavingTalent() or InCombatLockdown() then return end
    local ctx,group=inv.ctx,targetGroup
    S.CheckTalentBindings()
    local prior=S.DB().groups[group]
    local rebuild=not asNew and (S.MissingSet(prior) or S.TalentBackup(prior))
    if ctx.group~=S.Group() then return refresh() end
    if group~=ctx.group and (draft or S.Saved(currentKey())) then return saveOther(ctx,group,prior) end
    local sync=prior and prior.pendingSync and plan.count==0 and not plan.blocked[1]
    -- The preview can still belong to the preceding equipment event.
    local latest=S.Scan(S.Context())
    if latest.ctx.group~=ctx.group then return refresh() end
    local snapshot,err=S.CaptureGroup(latest,group)
    if not snapshot then return S.Notify(err) end
    local editorOptions
    local function commit(name,icon,token)
        if not validTarget(ctx,group,prior) then return false,"天赋或绑定已变化，请重新保存。" end
        local fresh=not name and not token and latest or S.Scan(S.Context())
        for _,s in ipairs(G.inventorySlots) do
            local a,b=snapshot.items[s],fresh.worn[s]
            if (a and a.guid)~=(b and b.guid) then return false,"穿戴已改变，请重新保存。" end
        end
        local ok,message,update=S.SaveGroup(fresh,group,name,icon,token,asNew or rebuild,sync)
        if update then
            local function confirm()
                local saved,why=commit(name,icon,update)
                if not saved then S.Notify(why) end
            end
            local function back()
                if not validTarget(ctx,group,prior) then return end
                editorOptions.name,editorOptions.icon=name,icon
                S.EditOutfit(f.parent,editorOptions)
            end
            S.ConfirmTalent(f.parent,"覆盖角色装备方案 · 天赋 "..group,update.icon,message,
                "确认覆盖",true,confirm,editorOptions and back)
            return true
        end
        if ok==false then return false,message end
        S.Notify(message)
        slot,consent,page=nil,nil,1
        refresh()
        return true
    end
    if not asNew and not rebuild and prior and prior.id~=nil then
        local ok,why=commit()
        if not ok then S.Notify(why) end
        return
    end
    local info=S.TalentGroupInfo(group)
    local title="天赋 "..group.." · "..info.name
    editorOptions={talent=true,title=asNew and "另存为角色方案" or "保存到角色装备管理",
        name=rebuild and prior.name or not asNew and prior and (prior.label or prior.name) or title,
        icon=rebuild and prior.icon or prior and S.OutfitIcon(prior) or info.icon,
        hint=("将 %d 件装备保存到 C 键，绑定到%s并启用。另一栏天赋已绑定的方案不能覆盖。"):format(sync and prior.count or snapshot.count,title),
        onSave=function(name,icon)return commit(name,icon)end}
    S.EditOutfit(f.parent,editorOptions)
end

local function isMount(data)
    for _,tag in ipairs(data and data.tags or {}) do if tag=="mount" then return true end end
    return false
end
local function matchesSlot(r)
    if not slot or r.slot==slot then return true end
    if (slot==11 or slot==12) and (r.slot==11 or r.slot==12)
        or (slot==13 or slot==14) and (r.slot==13 or r.slot==14) then return true end
    for _,index in ipairs(r.item and r.item.indices or {}) do if G.inventorySlots[index]==slot then return true end end
    return false
end
local function listEntries()
    local list={}
    f.guideRows=nil
    if isGuide() and not comparison then
        f.guideRows=slot and {} or list
        local preview=previewInventory(inv)
        local key=filter
        if key=="match" and not focus and (query~="" or not next(preview.ctx.tags)) then key="all" end
        for _,r in ipairs(S.Guide(preview,focus,query,key)) do
            local riding=isMount(r.data)
            if section=="resistance" or section=="mount" and riding or section=="special" and not riding then
                f.guideRows[#f.guideRows+1]=r
                if slot and matchesSlot(r) then list[#list+1]=r end
            end
        end
    elseif section=="talent" and plan.editing then
        for i,s in ipairs(G.inventorySlots) do
            if not slot or slot==s then
                local ref=plan.boundItems[s]
                local item=ref and (ref.guid and inv.byGuid[ref.guid] or not ref.guid and (inv.owned[ref.id] or {})[1])
                local changed=draft and draft.edited[s]
                local worn=inv.worn[s]
                local status=not ref and "忽略" or not item and "未找到" or changed and "待保存"
                    or item.slot==s and "身上" or "背包"
                list[#list+1]={slot=s,piece=G.shortSlots[i],item=item,id=ref and ref.id,preview=true,changed=changed,
                    name=item and item.name or ref and S.ItemName(ref.id) or "不更换此部位",status=status,
                    effect=not ref and "切换后保留原穿戴" or "当前穿戴  ·  "..(worn and worn.name or "空位")}
            end
        end
    elseif section=="talent" then
        -- Active talent edits always start from what the player is wearing.
        -- Saved pieces are comparison text, never a substitute for live items.
        local binding=S.Saved(currentKey())
        local items=plan.boundItems or binding and binding.items
        for i,s in ipairs(G.inventorySlots) do
            if not slot or slot==s then
                local worn=inv.worn[s]
                local saved=items and items[s]
                local changed=saved and (not worn or saved.id~=worn.id or saved.guid and saved.guid~=worn.guid)
                local original=changed and (inv.byGuid[saved.guid] or inv.owned[saved.id] and inv.owned[saved.id][1])
                local note=not binding and "当前穿戴 · 保存后随天赋切换"
                    or changed and ("已保存  ·  "..(original and original.name or S.ItemName(saved.id)))
                    or not items and "暂时无法读取已保存方案"
                    or not saved and "原方案未记录此部位"
                    or "与已保存方案一致"
                list[#list+1]={slot=s,piece=G.shortSlots[i],item=worn,id=worn and worn.id,
                    name=worn and worn.name or "空位",preview=true,effect=note,changed=changed,
                    status=changed and "已改动" or worn and "已穿戴" or "空位"}
            end
        end
    else
        local v=S.Saved(currentKey())
        for _,s in ipairs(G.inventorySlots) do
            local item=plan.changes[s]
            local items=plan.boundItems or v and v.items
            local saved=items and items[s]
            local old=inv.worn[s]
            if (not slot or slot==s) and (item or saved) then
                local id=item and item.id or saved and saved.id
                local target=item or saved and inv.byGuid[saved.guid]
                if not target and saved and not saved.guid then
                    target=old and old.id==id and old or inv.owned[id] and inv.owned[id][1]
                end
                local before=old and old.name or "空位"
                local name=target and target.name or id and S.ItemName(id) or "还原空位"
                local status=not target and "未找到" or item and "待替换" or target.slot==s and "已穿戴" or "待核对"
                local detail=target and target.data and target.data.effect or ""
                if plan.resistance and target then
                    detail=("%s %d → %d"):format(S.Resistances[plan.resistance].short,
                        S.ResistValue(old,plan.resistance),S.ResistValue(target,plan.resistance))
                end
                list[#list+1]={id=id,item=target,name=name,slot=s,piece=G.shortSlots[S.slotIndex[s]],
                    effect=item and ("当前穿戴  ·  "..before) or target and "保留当前穿戴" or "请取回原物品",
                    source=detail,status=status,tags="",preview=true}
            end
        end
    end
    return list
end
local function pickOther(s,anchor)
    if section~="talent" or not inv or not plan or not plan.editing or not S.slotIndex[s] or S.Busy()
        or InCombatLockdown() or S.SavingTalent() or inv.ctx.group~=S.Group() then return end
    if plan.unreadable then return S.Notify(plan.blocked[1]) end
    local ctx,group,prior=inv.ctx,targetGroup,S.DB().groups[targetGroup]
    local selected=plan.boundItems[s]
    local entries={{text="天赋 "..group.." · "..G.shortSlots[S.slotIndex[s]].."   仅修改方案",isHeader=true}}
    local function assign(item)
        if not validTarget(ctx,group,prior) or S.Busy() or InCombatLockdown() or S.SavingTalent() then
            return S.Notify("天赋或状态已改变，请重新选择。")
        end
        if not draft then
            draft={group=group,prior=prior,items={},edited={}}
            for k,v in pairs(plan.boundItems) do draft.items[k]={id=v.id,guid=v.guid} end
        end
        draft.items[s]=item and {id=item.id,guid=item.guid} or nil
        draft.edited[s]=true
        refresh()
    end
    local function add(item,where)
        if not item or not item.guid then return end
        local icon=item.icon and ("|T"..item.icon..":16:16|t ") or ""
        entries[#entries+1]={text=icon..(item.link or item.name),sub=where,
            checked=selected and (selected.guid and selected.guid==item.guid or not selected.guid and selected.id==item.id),
            onClick=function() assign(item) end}
    end
    add(inv.worn[s],"当前穿戴")
    for _,item in ipairs(inv.bags) do
        if not item.bindRisk and S.Eligible(item,s,ctx,true) then
            add(item,("背包 %d · %d"):format(item.bag,item.index))
        end
    end
    entries[#entries+1]={text="忽略此部位",sub="换装时保留",checked=not selected,onClick=function()assign(nil)end}
    UI.ShowDropdown(anchor,entries,330)
end

local function makeRow(parent,i)
    local b=CreateFrame("Button",nil,parent)
    b:SetPoint("TOPLEFT",1,-(73+(i-1)*54))
    b:SetPoint("TOPRIGHT",-1,-(73+(i-1)*54))
    b:SetHeight(53)
    local bg,hl=b:CreateTexture(nil,"BACKGROUND"),b:CreateTexture(nil,"HIGHLIGHT")
    bg:SetAllPoints(); hl:SetAllPoints()
    UI.RegisterSurface(b,"listRow",{bgTex=bg,hoverTex=hl,alternate=i%2==0})
    b.icon=UI.MakeIconBox(b,34)
    b.icon:SetPoint("LEFT",12,0); b.icon:EnableMouse(false)
    b.name=label(b,56,8,285,12)
    b.info=label(b,56,29,1,11,true)
    b.info:SetPoint("TOPRIGHT",-13,-29)
    local function column(x,w)
        local t=UI.MakeLabel(b,12,0.78,0.84,0.93)
        t:SetPoint("TOPRIGHT",-x,-8)
        t:SetWidth(w); t:SetWordWrap(false); t:SetJustifyH("RIGHT")
        return t
    end
    b.progress=column(222,80)
    b.piece=column(85,130)
    b.status=column(13,66)
    b.change=UI.MakeButton(b,61,25,"换选","subtle")
    b.change:SetPoint("RIGHT",-11,0)
    b.change:SetScript("OnClick",function()
        if not b.entry or section~="talent" or inv.ctx.group~=S.Group() or S.Busy() or InCombatLockdown() then return end
        if targetGroup~=S.Group() then S.HideItemTip(b);return pickOther(b.entry.slot,b.change) end
        if not f.host.OpenSlotPicker then return S.Notify("当前无法打开角色装备列表。") end
        S.HideItemTip(b)
        f.host:OpenSlotPicker(b.entry.slot)
    end)
    b:Hide()
    b:SetScript("OnEnter",function(self) S.ShowItemTip(self,self.entry) end)
    b:SetScript("OnLeave",S.HideItemTip)
    b:SetScript("OnHide",S.HideItemTip)
    b:SetScript("OnClick",function(self)
        if IsShiftKeyDown() and self.entry.item then HandleModifiedItemClick(self.entry.item.link)
        elseif not self.entry.preview then pinMenu(self)
        else slot=slot~=self.entry.slot and self.entry.slot or nil; page=1; render() end
    end)
    return b
end

-- Only a pure page turn may reuse the last filtered snapshot. All other
-- callers (including bag, talent, search and catalog changes) rebuild it.
showList=function(delta)
    if not inv or not plan then return end
    if isGuide() and not f.coverage then f.coverage=S.SlotCoverage(inv,section=="resistance") end
    f.ownedHeader:SetShown(isGuide() and not comparison)
    local list=delta and f.pageRows
    if list then
        local nextPage=math.max(1,math.min(page+delta,math.ceil(#list/#rows)))
        if nextPage==page then return end
        page=nextPage
    else
        if delta then page=page+delta end
        list=listEntries()
        f.pageRows=list
        S.PaintScenarioSlots(f,inv,plan,section,slot,focus)
    end
    local talent=section=="talent"
    if not slot and talent then f.overview.label:SetText(plan.editing and "天赋 "..targetGroup.." 配装预览" or "角色当前穿戴") end
    f.gearHeading:SetText(talent and (plan.editing and "方案装备" or "当前穿戴") or "装备与效果")
    f.slotHeading:SetText(talent and "部位" or "排名  ·  部位")
    f.slotHeading:ClearAllPoints()
    f.slotHeading:SetPoint("TOPRIGHT",talent and -168 or -86,-56)
    f.statusHeading:ClearAllPoints()
    f.statusHeading:SetPoint("TOPRIGHT",talent and -87 or -14,-56)
    local count=math.max(1,math.ceil(#list/#rows))
    page=math.max(1,math.min(page,count))
    local preview=previewInventory(inv)
    local pins=S.Preferred(preview.ctx,focus) or S.Pins(preview.ctx,focus)
    for _,pair in ipairs(section=="resistance" and resistFilters or filters) do
        if pair[1]==filter then f.filter.label:SetText(pair[2]) end
    end
    for i,b in ipairs(rows) do
        local r=list[(page-1)*#rows+i]
        b.entry=r
        b.change:SetShown(talent and r~=nil)
        b.change:SetEnabled(talent and not plan.unreadable and not S.Busy() and not InCombatLockdown() and not S.SavingTalent())
        b:SetShown(r~=nil)
        if r then
            b.piece:ClearAllPoints(); b.status:ClearAllPoints()
            b.piece:SetPoint("TOPRIGHT",talent and -167 or -85,-8)
            b.status:SetPoint("TOPRIGHT",talent and -86 or -13,-8)
            b.info:SetPoint("TOPRIGHT",talent and -84 or -13,-29)
            local item=r.item
            local icon=item and item.icon or r.data and r.data.icon or r.id and C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.id)
            if talent and not r.id then icon=G.EmptyInvSlotTexture(r.slot) end
            local quality=S.DisplayQuality(r,b)
            b.icon:SetItem(r.id,item and item.link,icon or "Interface\\Icons\\INV_Chest_Chain_04",quality)
            local pin=false
            for pos,guid in pairs(pins or {}) do
                if item and item.guid==guid then pin=pos; break end
            end
            b.name:SetText((pin and not r.preview and "|cff64e3ce[指定]|r " or "")..r.name)
            b.name:SetTextColor(UI.QualityColor(quality or 1))
            local source=r.preview and r.source or S.Source(r)
            b.info:SetText((r.effect or "")..(source and source~="" and (r.effect~="" and "  ·  " or "")..source or ""))
            local tag
            for _,k in ipairs(r.data and r.data.tags or {}) do
                if k==focus or k=="mount" then tag=k; break end
                if not tag or inv.ctx.tags[k] then tag=k end
            end
            b.progress:SetText(tag and progress(tag) or "")
            r.progressText=tag and (S.TagLabel({tag}).." · 已获部位 "..progress(tag).."（穿戴和背包）") or nil
            local piece=pin and not r.preview and G.shortSlots[S.slotIndex[pin]] or r.piece
            b.piece:SetText((r.rank and ("BiS #"..r.rank.."    ") or "")..piece)
            b.status:SetText(r.status)
            if r.unavailable then b.status:SetTextColor(0.70,0.75,0.81)
            elseif item and not r.changed then b.status:SetTextColor(0.44,0.91,0.78)
            else b.status:SetTextColor(1,0.81,0.47) end
            S.RefreshItemTip(b,r)
        end
    end
    local empty=section=="resistance" and filter=="owned" and not comparison and "没有匹配的随身抗装，切换「全部抗装」查看获取途径。"
        or slot and "该部位暂无匹配装备，点击「全部部位」返回。"
        or section=="talent" and "可导入已有方案，或逐件换选并保存。"
        or section=="saved" and "点击「保存穿戴」创建方案，也可从骑速或特攻页保存。"
        or comparison and "当前没有需要替换的装备。"
        or section=="resistance" and "暂无匹配抗装，试试「全部抗装」或切换抗性。"
        or filter=="world" and not inv.world and "请先启用 ForeverDB 并同步资料。"
        or "暂无匹配装备，试试全部特攻或更换关键词。"
    f.empty:SetText(empty)
    f.empty:SetShown(#list==0)
    f.prev:SetEnabled(page>1); f.next:SetEnabled(page<count)
    f.page:SetText(("%d / %d  ·  %d 件"):format(page,count,#list))
end


render=function()
    if not inv or not plan then return end
    local ctx,db=inv.ctx,S.DB()
    local guide=isGuide()
    local list=guide and not comparison
    local talent=section=="talent"
    local inactive=talent and targetGroup~=ctx.group
    if (f.host.onPickSlot~=nil)~=inactive and f.host.CloseSlotPicker then f.host:CloseSlotPicker() end
    f.host.onPickSlot=inactive and pickOther or nil
    local saved=section=="saved"
    local resistance=section=="resistance"
    local school=S.Resistances[plan.resistance]
    local current=S.Saved(currentKey())
    local prefs=current and current.tag and S.SceneProfile(ctx,current.tag).preferred
    local pref=prefs and prefs[current.tag]==savedKey
    local enabled=current and current.enabled==true or false
    local busy=S.Busy() or InCombatLockdown()
    f.select:SetShown(section=="special" or resistance)
    f.select.label:SetText(resistance and school.name or focus and S.Tags[focus] or "跟随场景")
    f.encounter:SetShown(resistance)
    f.encounter.label:SetText(encounter and encounter[2] or "选择副本 / 首领")
    f.manual:SetShown(school~=nil)
    f.savedMenu:SetShown(saved)
    f.savedMenu.label:SetText(current and (current.label or current.name or "天赋穿戴") or "选择已存方案")
    f.floor:SetShown(not talent and not plan.mount and section~="mount")
    f.sync:SetShown(not talent)
    f.floor.label:SetText(resistance and ctx.floor==0 and "不设命中下限" or ("命中下限 %g%%"):format(ctx.floor))
    f.auto:SetChecked(db.auto==true,false)
    f.defense:SetShown(section=="mount")
    f.defenseText:SetShown(section=="mount")
    f.defense:SetChecked(db.activeDefense==true,false)
    f.regional:SetShown(section=="mount")
    f.regionalText:SetShown(section=="mount")
    f.regional:SetChecked(db.regionalRide~=false,false)
    local showMode=not talent and not school and (S.FeatureEnabled("mount") or S.FeatureEnabled("special"))
    f.auto:SetShown(showMode)
    f.mode:SetShown(showMode)
    f.mode:SetText(db.auto and "自动挡" or "手动挡")
    f.context:SetShown(not talent and not school and section~="mount")
    f.context:SetText(talent and "" or S.SceneLabel(ctx))
    f.target:SetShown(talent)
    f.how:SetShown(talent)
    f.activate:SetShown(talent)
    f.resumeTalent.binding=talent and current or nil
    f.resumeTalent:SetShown(talent and current~=nil and not enabled)
    f.resumeTalent:SetEnabled(not busy and not S.SavingTalent())
    f.title:SetShown(not talent)
    f.summary:SetShown(not talent)
    for _,card in ipairs(f.cards) do card:SetShown(talent) end
    if talent then
        S.RenderTalentCards(f.cards,f.talentInfos,targetGroup,ctx.group)
        f.target:SetText("绑定到天赋 "..targetGroup)
        local other=f.talentInfos[3-ctx.group]
        f.activate.info=other
        f.activate.label:SetText("启用天赋 "..other.group)
        f.activate:SetEnabled(other.available==true and not busy and not S.SavingTalent())
        f.bind:ClearAllPoints()
        f.bind:SetPoint("TOPRIGHT",current and current.id~=nil and -152 or -82,-14)
        f.bind:SetEnabled(not busy and not S.SavingTalent())
    end
    f.filter:SetShown(list and (section=="special" or resistance))
    f.search:SetShown(list)
    f.toggle:SetShown(guide)
    f.toggle.label:SetText(comparison and "装备图鉴" or "替换清单")
    f.bind:SetShown(talent)
    f.saveAs:SetShown(talent and not inactive and current and current.id~=nil or false)
    f.saveAs:SetEnabled(not busy and not S.SavingTalent())
    f.export:SetShown(talent)
    local sync=talent and not inactive and current and current.pendingSync and plan.count==0 and not plan.blocked[1]
    f.export.label:SetText(sync and "同步到C键" or "保存")
    f.how:SetText(inactive and "换选只修改所选天赋的方案，不改变当前穿戴。"
        or "点名称编辑，点图标切换天赋。保存后自动启用。")
    f.export:SetEnabled(talent and not busy and not S.SavingTalent())
    f.edit:SetShown(saved)
    f.edit:SetEnabled(current~=nil)
    local groupEntry=saved and savedKey and savedKey:match("^group:")
    f.edit.label:SetText(groupEntry and "天赋设置" or "编辑方案")
    f.enableRow:SetShown(saved and current~=nil and not groupEntry)
    f.enabled:SetChecked(enabled)
    f.prefer:SetShown(saved and current and current.kind~="resistance" and current.tag~=nil or false)
    f.prefer:SetEnabled(enabled)
    f.prefer.label:SetText(pref and "取消首选" or "设为首选")
    local riding=section=="mount" and S.Saved(plan.outfitKey)
    local pinnedRide=riding and plan.outfitKey=="mount"
    f.save.label:SetText(talent and "解除绑定" or saved and "保存穿戴" or riding and "另存为" or "保存方案")
    f.save:SetEnabled(not busy and (not talent or current~=nil))
    f.clear:SetEnabled(focus and next(S.Pins(ctx,focus) or {})~=nil or false)
    f.alt:SetShown(guide and (plan.risk~=nil or risk or false))
    f.alt.label:SetText(risk and "返回推荐" or "风险方案")
    f.clear:SetShown(guide and not risk and not plan.risk)
    f.remind:SetShown(talent and S.FeatureEnabled("special"))
    f.remind:SetChecked(not db.skipTalentPrompt,false)
    f.remindText:SetShown(talent and S.FeatureEnabled("special"))
    local title=talent and ("天赋 "..targetGroup)
        or saved and (current and (current.label or current.name or "天赋换装") or "我的方案")
        or resistance and (encounter and encounter[2].." · " or "")..school.name
        or section=="mount" and "骑速换装" or "特攻配装 · "..(focus and S.Tags[focus] or S.SceneLabel(previewInventory(inv).ctx))
    f.title:SetText(title)
    local summary=plan.mount and "全天赋共用  ·  上马换装  ·  下马还原"
        or ("命中 %s → %s   基础分 %+.1f"):format(plan.hitBefore and ("%.1f%%"):format(plan.hitBefore) or "未知",
            plan.hitAfter and ("%.1f%%"):format(plan.hitAfter) or "未知",plan.delta)
    if pinnedRide then
        summary=riding.enabled and ("全天赋 · 已保存 %d 件 · 已启用"):format(riding.count)
            or "全天赋已停用 · 可在「我的方案」重新启用"
    elseif school then
        summary=("装备%s %d → %d (%+d)   命中 %s"):format(school.short,plan.beforeResist,plan.afterResist,plan.gain,
            plan.hitAfter and ("%.1f%%"):format(plan.hitAfter) or "未知")
    elseif current and not enabled then summary="未启用  ·  仅可在本页手动应用" end
    if section=="mount" and plan.rideAfter and not plan.blocked[1] then
        local extra=(plan.regional or 0)>0 and (" · 增配 %d 件"):format(plan.regional) or ""
        f.title:SetText(("骑速换装  ·  预计 +%d%%"):format(plan.rideAfter)..extra)
    end
    f.summary:SetText(summary)
    local alerts=plan.blocked[1] and plan.blocked or plan.warnings
    warning=math.min(warning,math.max(1,#alerts))
    local message=inactive and (plan.blocked[1] or draft and "修改待保存 · 保存后随天赋自动换装，当前穿戴不变。"
            or current and "逐件换选后点「保存」，不影响当前天赋的穿戴。"
            or "已用当前穿戴填入各部位，可直接换选并保存。")
        or sync and "已穿齐 All Set 方案，点「同步到C键」保存到角色装备管理。"
        or talent and S.TalentBackup(current) and not plan.blocked[1] and "使用 All Set 保存的装备。C 键方案可用后会重新核对。"
        or talent and S.MissingSet(db.groups[targetGroup]) and "原角色方案已移除或更名。点「保存」用当前穿戴重建，或重新导入。"
        or plan.blocked[warning]
        or talent and (not current and "默认显示身上装备。保存后同步到角色装备管理，随天赋自动换装。"
            or not enabled and "点「启用天赋方案」恢复原方案，或点「保存」更新穿戴。"
            or plan.count>0 and "穿戴与方案不同 · 保存更新方案，或穿回已保存的装备。"
            or "已启用 · 切换到这栏天赋时自动换装。")
        or alerts[warning] or plan.risk and "有风险更高的方案，可查看损失。"
        or school and (encounter and table.concat(encounter," · ",1,3) or "「全部抗装」含待获取装备。只用随身装备换装，命中下限不筛选列表。")
        or showMode and S.Conflict(ctx)
        or saved and (pref and (current.kind=="mount" and "已设为本角色全天赋的骑速首选。" or "已设为本专精的场景首选。") or "悬停屏幕上的图标可手动切换。")
        or section=="mount" and db.activeDefense and (not db.auto and "切至自动挡后，主动防御才会生效。"
            or S.defending and "主动防御中 · 暂停骑速换装，目标离开范围 2 秒后恢复。"
            or "主动防御已开启 · 可攻击目标进入 10 码时提前还原装备。")
        or plan.rideSuppressed and plan.count==0 and "现有骑速已达到或超过方案加成，保留当前穿戴。"
        or pinnedRide and riding.enabled and (db.auto and "上马换装，下马还原。主城和休息区也生效。" or "当前为手动挡。开启自动挡后，上马时换装。")
        or plan.mount and "指定部位即保存并启用。自动挡上马换装，下马还原。"
        or filter=="goal" and "按特攻增益与专精排名选择，未计触发。"
        or "点击背包装备指定部位，悬停查看来源。"
    f.warning.text:SetText((#alerts>1 and ("[%d/%d] "):format(warning,#alerts) or "")..message)
    f.warning.text:SetTextColor(alerts[1] and 1 or 0.71,alerts[1] and 0.72 or 0.80,alerts[1] and 0.36 or 0.91)
    f.apply.label:SetText(inactive and "撤销修改" or talent and "穿回已保存方案" or plan.warnings[1] and "查看风险并换装" or school and "手动换装" or "应用方案")
    f.apply:SetKind("primary")
    f.apply:SetEnabled(not inactive and plan.count>0 and not plan.blocked[1] and not busy and
        (not plan.mount or ctx.tags.mount==true))
    if inactive then f.apply:SetEnabled(draft~=nil and not busy) end
    f.restore:SetEnabled(next(S.Originals())~=nil and not busy)
    showList()
end

local function showSection()
    for _,tab in ipairs(tabs) do f[tab[1]]:SetKind(section==tab[1] and "primary" or "subtle") end
    local name=S.OptionalFeatures[section]
    local enabled=S.FeatureEnabled(section)
    f.feature:SetShown(name~=nil)
    f.featureText:SetShown(name~=nil)
    if name then
        f.feature:SetChecked(enabled,false)
        f.feature._tipTitle=name
        f.feature:SetHitRectInsets(-3,enabled and -50 or -93,-6,-6)
        f.featureText:SetWidth(enabled and 45 or 100)
        f.featureText:SetText(enabled and "已开启" or "开启"..name)
    end
    if f.pageEnabled~=enabled then
        f.pageEnabled=enabled
        f.right:SetShown(enabled)
        for _,control in ipairs({f.overview,f.badge,f.leftRule,f.legend,f.save,f.restore}) do
            control:SetShown(enabled)
        end
        -- Close any quick-equip flyout before making the doll passive.
        if not enabled then f.host:Hide() end
        for _,b in ipairs(f.slots) do b:EnableMouse(enabled) end
        local inset=enabled and 38 or 4
        f.host:ClearAllPoints()
        f.host:SetPoint("TOPLEFT",1,-inset)
        f.host:SetPoint("BOTTOMRIGHT",-1,inset)
        f.host:Show()
    end
    if enabled then return true end
    inv,plan,consent,f.guideRows,f.coverage,f.pageRows=nil,nil,nil,nil,nil,nil
    S.ReleaseWorldRows()
    for _,control in ipairs({f.select,f.savedMenu,f.floor,f.context,f.encounter,f.manual,f.target,f.how,f.mode,f.auto,f.sync,f.defense,f.defenseText,f.regional,f.regionalText}) do
        control:Hide()
    end
    S.PaintCurrentEquipment(f)
end

-- Only retry unresolved copies on the open resistance page. A cold item may
-- initially have neither an equip slot nor a line to attach a tooltip to.
local attempts,retry={},nil
local function retryInventory()
    local ids=inv.pendingResistanceIDs
    if section~="resistance" or not ids then
        if retry or next(attempts) then retry,attempts=nil,{} end
        return
    end
    if retry or not C_Timer or not C_Timer.After then return end
    local delay
    for id in pairs(ids) do
        local n=attempts[id] or 0
        if n<2 then
            attempts[id]=n+1
            delay=math.min(delay or 1.2,n==0 and .35 or 1.2)
            if n==0 and C_Item.RequestLoadItemDataByID and C_Item.IsItemDataCachedByID
                and not C_Item.IsItemDataCachedByID(id) then pcall(C_Item.RequestLoadItemDataByID,id) end
        end
    end
    if not delay then return end
    local token={}
    retry=token
    C_Timer.After(delay,function()
        if retry~=token then return end
        retry=nil
        if section=="resistance" and S.FeatureEnabled(section) and f.right:IsVisible()
            and G.GetActiveTab()=="scenarios" and not InCombatLockdown() and not S.Busy() then refresh(false) end
    end)
end

refresh=function(load,ctx)
    if not f then return end
    if filter~="world" then S.ReleaseWorldRows() end
    if InCombatLockdown() or S.Busy() or UnitAffectingCombat and UnitAffectingCombat("player") then
        f.body:Hide()
        f.waiting:Show()
        f.apply:SetEnabled(false); f.restore:SetEnabled(false)
        f.warning.text:SetText("战斗或换装中，结束后重新核对。")
        return
    end
    f.waiting:Hide()
    f.body:Show()
    if not showSection() then return end
    if section=="talent" or section=="saved" then S.CheckTalentBindings() end
    inv=S.Scan(ctx or S.Context(),load)
    if activeGroup~=inv.ctx.group or not targetGroup then
        draft=nil
        activeGroup,targetGroup=inv.ctx.group,inv.ctx.group
        slot,consent,page,warning=nil,nil,1,1
        S.CloseOutfitEditor()
        S.CloseTalentDialog()
    end
    if section=="talent" then
        f.talentInfos={S.TalentGroupInfo(1),S.TalentGroupInfo(2)}
        if not f.talentInfos[targetGroup].available then targetGroup=activeGroup end
    end
    f.coverage=nil
    if section=="saved" and not S.Saved(savedKey) then
        local first=S.OutfitList(true)[1]
        savedKey=first and first.key
    end
    if section~="talent" and S.WorldIndex then
        local world,reason=S.WorldIndex(load==true)
        inv.world=world
        if load and world then
            S.InspectWorld(world,function(count)
                if count>0 and G.GetActiveTab()=="scenarios" and f.right:IsVisible() then f.coverage=nil; showList() end
            end)
        end
        if load and not world and reason and section~="resistance" then S.Notify(reason) end
    end
    local fresh=buildPlan(inv)
    if consent and (consent.key~=fingerprint(fresh) or GetTime()>consent.expires) then consent=nil end
    plan=fresh
    render()
    retryInventory()
    if consent then f.apply.label:SetText("确认风险并换装"); f.apply:SetKind("gold") end
    return inv
end
S.RefreshPanel=refresh
M.Refresh=function() refresh() end

local function rule(parent,y)
    local t=UI.MakeGlowRule(parent,160,0.72)
    t:SetPoint("TOPLEFT",1,-y); t:SetPoint("TOPRIGHT",-1,-y)
    return t
end
local function buildDoll(parent)
    local left=UI.MakeGlassCard(parent)
    left:SetPoint("TOPLEFT",0,-44); left:SetPoint("BOTTOMLEFT"); left:SetWidth(292)
    f.overview=button(left,8,6,176,"全部部位",function() slot=nil; page=1; render() end,"subtle")
    f.badge=label(left,195,11,85,12); f.badge:SetJustifyH("RIGHT"); UI.RegisterTitle(f.badge,true)
    f.leftRule=rule(left,35)
    f.host=CreateFrame("Frame",nil,left)
    f.host:SetPoint("TOPLEFT",1,-38); f.host:SetPoint("BOTTOMRIGHT",-1,38)
    f.model=UI.MakePlayerModel(f.host)
    f.slots=UI.BuildPaperDollSlots(f.host,function(parent,spec,size)
        local b=UI.MakePlanSlot(parent,spec,size)
        local s=spec.invSlot
        b:SetScript("OnClick",function()
            if not inv or not spec.gearIndex then return end
            slot=slot~=s and s or nil
            page=1
            render()
        end)
        b:SetScript("OnEnter",function(self)
            local swap=self.scenePreview
            if self.sceneGuideRow then S.ShowItemTip(self,self.sceneGuideRow)
            elseif swap and not swap.empty then
                S.ShowItemTip(self,{id=swap.id,item=swap,name=swap.name,preview=true,
                    effect="当前穿戴  ·  "..(swap.before.link or "空位"),source=swap.data and swap.data.effect or ""})
            else
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                if GetInventoryItemLink("player",s) then GameTooltip:SetInventoryItem("player",s)
                else GameTooltip:SetText(spec.short.." · 空位") end
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave",function(self) S.HideItemTip(self); hide() end)
        b:SetScript("OnHide",S.HideItemTip)
        return b
    end)
    f.legend=UI.MakeLabel(f.host,10,0.68,0.76,0.86)
    f.legend:SetPoint("BOTTOM",0,4)
    f.save=button(left,9,0,134,"保存方案",function()if section=="talent" then detach() else save(false) end end)
    f.restore=button(left,149,0,134,"还原原装",function()
        if not InCombatLockdown() then S.Run(S.RestorePlan(S.Scan(S.Context())),false,false) end
    end,"subtle")
    for _,b in ipairs({f.save,f.restore}) do
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT",b==f.save and 9 or 149,6)
    end
    return left
end

function M.Build(parent)
    f={parent=parent}
    f.waiting=UI.MakeLabel(parent,14,0.83,0.89,0.95)
    f.waiting:SetPoint("CENTER"); f.waiting:SetText("战斗或换装中，结束后自动载入配装。")
    f.body=CreateFrame("Frame",nil,parent)
    f.body:SetAllPoints(); parent=f.body
    local bar=UI.MakeGlassCard(parent)
    bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(36)
    for i,t in ipairs(tabs) do
        local k=t[1]
        f[k]=button(bar,8+(i-1)*67,6,63,t[2],function()choose(nil,k)end)
    end
    f.feature=UI.MakeSwitch(bar,function(on)
        if S.SetFeatureEnabled(section,on) then
            S.CloseOutfitEditor()
            choose(nil,section)
        else refresh() end
    end)
    f.feature:SetPoint("LEFT",349,0)
    f.feature._tipBody="只影响当前角色。关闭后保留已存方案，暂停该功能的换装并隐藏菜单中的相关方案。"
    f.featureText=label(bar,389,11,146,12)
    f.defense=UI.MakeSwitch(bar,S.SetActiveDefense)
    f.defense:SetPoint("LEFT",466,0)
    f.defense:SetHitRectInsets(-4,-125,-6,-6)
    f.defense._tipTitle="主动防御 · 10 码"
    f.defense._tipBody="自动挡骑乘时生效。选中的可攻击目标进入约 10 码，提前穿回上马前的装备。目标离开范围、死亡或取消选中满 2 秒后，仍在骑乘就恢复骑速装。战斗中暂停换装。"
    f.defenseText=label(bar,506,11,140,12)
    f.defenseText:SetText("主动防御 · 10 码")
    f.regional=UI.MakeSwitch(bar,function(on)
        S.DB().regionalRide=on
        S.Resume()
        refresh()
    end)
    f.regional:SetPoint("LEFT",632,0)
    f.regional:SetHitRectInsets(-4,-62,-6,-6)
    f.regional._tipTitle="区域增配"
    f.regional._tipBody="自动挡下，基于已启用的骑速方案，在沙漠、冬泉谷和东西瘟疫之地挑选背包里能提高总骑速的装备。优先用未指定部位，离开后恢复基础套。关闭后只用方案内的装备。"
    f.regionalText=label(bar,672,11,70,12)
    f.regionalText:SetText("区域增配")
    f.select=UI.AddChevron(button(bar,437,6,112,"跟随场景",typesMenu))
    f.savedMenu=UI.AddChevron(button(bar,346,6,203,"选择已存方案",savedMenu))
    f.floor=UI.AddChevron(button(bar,555,6,120,"命中下限",hitMenu,"subtle"))
    f.floor._tooltipFn=function(tip)
        tip:SetText("命中下限")
        tip:AddLine("影响方案选择和风险提示，不会隐藏列表中的装备。",.83,.9,1,true)
    end
    f.context=label(bar,685,11,85,12,true)
    f.encounter=UI.AddChevron(button(bar,682,6,129,"选择首领",encountersMenu))
    f.encounter._tooltipFn=function(tip)
        tip:SetText(encounter and encounter[1].." · "..encounter[2] or "按首领选择抗性")
        if encounter then tip:AddLine(encounter[3].." · 法术 #"..encounter[4],1,0.83,0.48,true) end
        tip:AddLine("按副本选择首领，只切换抗性类型，不限定掉落副本。技能供备装参考，仅手动换装。",0.83,0.9,1,true)
    end
    f.manual=label(bar,819,11,50,12)
    f.manual:SetText("仅手动")
    f.target=label(bar,353,11,134,12)
    f.how=label(bar,492,11,467,11,true)
    f.how:SetText("点名称配置，点图标或「启用天赋」切换。保存后自动启用并同步到 C 键。")
    f.mode=UI.MakeLabel(bar,11,0.86,0.92,1); f.mode:SetPoint("RIGHT",-148,0)
    f.auto=UI.MakeSwitch(bar,S.SetAutomatic); f.auto:SetPoint("RIGHT",-109,0)
    f.sync=button(bar,0,0,88,"同步资料",function()
        if InCombatLockdown() or S.Busy() then return S.Notify("请等脱战或换装完成。") end
        refresh(true)
        if not inv then return end
        if section=="resistance" and S.ResistanceItems then
            local total=0
            for _ in pairs(S.ResistanceItems) do total=total+1 end
            return S.Notify(("已复查随身装备 · 内置五系抗装 %d 件 · 当前筛选 %d 件"):format(total,#(f.pageRows or {})))
        end
        local n=0
        for _ in pairs(inv.world or {}) do n=n+1 end
        S.Notify(("已同步 %d 条全服装备，%d 件团本掉落。"):format(n,inv.bis and inv.bis.raidCount or 0))
    end)
    f.sync:ClearAllPoints(); f.sync:SetPoint("RIGHT",-8,0)
    local left=buildDoll(parent)
    local right=UI.MakeGlassCard(parent)
    f.right=right
    right:SetPoint("TOPLEFT",left,"TOPRIGHT",10,0); right:SetPoint("BOTTOMRIGHT")
    f.title=label(right,12,9,262,14); UI.RegisterTitle(f.title)
    f.summary=label(right,12,30,265,11,true)
    local function rightButton(x,w,text,fn,style)
        local b=button(right,0,0,w,text,fn,style)
        b:ClearAllPoints(); b:SetPoint("TOPRIGHT",-x,-14)
        return b
    end
    f.toggle=rightButton(10,86,"替换清单",function()
        comparison=not comparison; page=1; render()
    end,"subtle")
    f.filter=UI.AddChevron(rightButton(278,103,"当前类型",filterMenu))
    f.search=UI.MakeGlassInput(right,"搜装备、词条或 ID")
    f.search:SetPoint("TOPRIGHT",-102,-14); f.search:SetWidth(170)
    local ticket=0
    f.search:SetScript("OnTextChanged",function(self)
        local text=self:GetText() or ""
        self._placeholder:SetShown(text=="")
        if text==query then return end
        query=text
        f.pageRows=nil
        page=1
        ticket=ticket+1
        local current=ticket
        C_Timer.After(0.18,function() if current==ticket and not f.pageRows and self:IsVisible() then showList() end end)
    end)
    f.search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    f.cards=S.BuildTalentCards(right,selectTalent,activateTalent)
    f.activate=button(right,324,14,88,"启用天赋",function(self)
        if not self:IsEnabled() or not self.info then return end
        if self.info.group==S.Group() then return refresh() end
        activateTalent(self.info.group)
    end)
    f.activate._tooltipFn=function(tip)
        local info=f.activate.info
        if not info then return end
        tip:SetText(("天赋 %d · %s"):format(info.group,info.name))
        local binding=S.Saved("group:"..info.group)
        tip:AddLine(not info.available and "尚未解锁这栏天赋。"
            or binding and binding.enabled and ("切换成功后穿上「"..(binding.label or binding.name or "已保存方案").."」。")
            or "切换角色天赋。这栏天赋尚未启用装备方案。",0.83,0.9,1,true)
    end
    f.bind=UI.AddChevron(rightButton(152,94,"导入方案",bindMenu))
    f.saveAs=rightButton(82,64,"另存为",function()saveTalent(true)end,"subtle")
    f.export=rightButton(10,66,"保存",function()saveTalent(false)end,"primary")
    f.edit=rightButton(10,98,"编辑方案",function()save(true)end)
    f.prefer=rightButton(114,100,"设为首选",function()
        S.SetPreferred(inv.ctx,savedKey); refresh()
    end)
    rule(right,51)
    local heading=label(right,14,56,305,11,true)
    heading:SetText("装备与效果")
    local function headingAt(x,text)
        local t=UI.MakeLabel(right,11,0.72,0.79,0.88)
        t:SetPoint("TOPRIGHT",-x,-56); t:SetText(text)
        return t
    end
    f.gearHeading=heading
    f.ownedHeader=headingAt(223,"部位进度")
    f.slotHeading=headingAt(86,"排名  ·  部位")
    f.statusHeading=headingAt(14,"状态")
    for i=1,6 do rows[i]=makeRow(right,i) end
    f.empty=label(right,20,198,612,12,true); f.empty:SetJustifyH("CENTER")
    f.warning=CreateFrame("Button",nil,right)
    f.warning:SetPoint("BOTTOMLEFT",12,46); f.warning:SetPoint("BOTTOMRIGHT",-222,46); f.warning:SetHeight(26)
    f.warning.text=UI.MakeLabel(f.warning,11)
    f.warning.text:SetAllPoints(); f.warning.text:SetWordWrap(false); f.warning.text:SetJustifyH("LEFT")
    f.warning:SetScript("OnClick",function()
        if plan then warning=warning%math.max(#plan.blocked,#plan.warnings,1)+1; render() end
    end)
    f.warning:SetScript("OnEnter",function(self)
        if not plan then return end
        if section=="talent" and targetGroup~=inv.ctx.group then
            return tooltip(self,"天赋方案预览",{self.text:GetText()})
        end
        local messages=plan.blocked[1] and plan.blocked or plan.warnings
        tooltip(self,"换装检查",messages[1] and messages or {self.text:GetText()})
    end)
    f.warning:SetScript("OnLeave",hide)
    f.page=UI.MakeLabel(right,11,0.76,0.84,0.92)
    f.page:SetPoint("BOTTOMRIGHT",-92,53)
    local function bottom(x,w,text,fn,style,y)
        local b=button(right,0,0,w,text,fn,style)
        b:ClearAllPoints(); b:SetPoint("BOTTOMRIGHT",-x,y or 10)
        return b
    end
    f.prev=bottom(51,34,"<",function() showList(-1) end,"subtle",47)
    f.next=bottom(10,34,">",function() showList(1) end,"subtle",47)
    f.alt=bottom(158,101,"风险方案",function()risk=not risk; warning=1; refresh()end)
    f.clear=bottom(158,101,"清空指定",function()
        if not focus or not inv then return end
        if section=="mount" then
            local ok,why=S.SetRidingPins(inv,{})
            if not ok then return S.Notify(why) end
        else inv.ctx.profile.pins[focus]=nil end
        refresh()
    end,"subtle")
    f.apply=bottom(10,140,"应用方案",apply,"primary")
    f.resumeTalent=bottom(158,115,"启用天赋方案",resumeTalent)
    f.resumeTalent._tooltipFn=function(tip)
        tip:SetText("启用已保存的天赋方案")
        tip:AddLine("加入悬浮菜单，并在切换到此天赋时自动换装。保留当前穿戴和原方案内容。",0.83,0.9,1,true)
    end
    f.enableRow=CreateFrame("Button",nil,right)
    f.enableRow:SetPoint("BOTTOMRIGHT",-165,10); f.enableRow:SetSize(94,24)
    f.enabled=UI.MakeCheck(f.enableRow,17,function(_,on)
        if not S.EnableSaved(currentKey(),on) then S.Notify("当前无法更改，请稍后再试。") end
        refresh()
    end)
    f.enabled:SetPoint("LEFT")
    label(f.enableRow,23,5,69,12):SetText("启用方案")
    f.enableRow:SetScript("OnClick",function()f.enabled:Toggle()end)
    f.remind=UI.MakeSwitch(right,function(on) S.DB().skipTalentPrompt=not on end)
    f.remind:SetPoint("BOTTOMLEFT",12,14)
    f.remindText=UI.MakeLabel(right,11,0.81,0.87,0.94)
    f.remindText:SetPoint("LEFT",f.remind,"RIGHT",8,0)
    f.remindText:SetText("天赋换装后，切换特攻装备前询问")
    right:EnableMouseWheel(true)
    right:SetScript("OnMouseWheel",function(_,d) showList(-d) end)
    parent:HookScript("OnHide",function()
        retry,attempts=nil,{}
        ticket=ticket+1
        consent,f.pageRows,f.guideRows=nil,nil,nil
        S.ReleaseWorldRows()
        S.CloseOutfitEditor()
        S.CloseTalentDialog()
    end)
end
G.RegisterModule("scenarios",addonName)
