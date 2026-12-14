local G, S = AllSetCore, AllSetCore.Scenarios
local function insert(list, text) list[#list+1] = text end
local function copy(t)
    local r = {}
    for k,v in pairs(t) do r[k]=v end
    return r
end

local function playerHit(ctx)
    local cr, mod = CR_HIT_MELEE, GetHitModifier
    if ctx.mode == "spell" then cr,mod = CR_HIT_SPELL,GetSpellHitModifier
    elseif ctx.mode == "ranged" then cr,mod = CR_HIT_RANGED,GetRangedHitModifier end
    if not (cr and GetCombatRatingBonus and mod) then return end
    local bonus, flat = GetCombatRatingBonus(cr), mod()
    if not bonus or not flat then return end
    local raw = GetCombatRating and GetCombatRating(cr)
    local per = bonus > 0 and raw and raw > 0 and raw / bonus or nil
    return bonus + flat, per
end

local function setCounts(items)
    local counts, sets = {}, {}
    for _, item in pairs(items) do
        local set = item.set
        if set then
            counts[set.id] = (counts[set.id] or 0)+1
            sets[set.id] = set
        end
    end
    return counts, sets
end

local function checkSets(plan, old, final)
    local counts, sets = setCounts(old)
    local after = setCounts(final)
    for id, count in pairs(counts) do
        local n, set = after[id] or 0, sets[id]
        if n < count then
            if not next(set.bonuses) then
                insert(plan.warnings, ("%s %d→%d 件，套装门槛待核实"):format(set.name,count,n))
            end
            for k, desc in pairs(set.bonuses) do
                if tonumber(k) and count >= tonumber(k) and n < tonumber(k) then
                    insert(plan.warnings, ("%s %d→%d 件，失去 %d 件效果 · %s"):format(set.name,count,n,k,desc))
                end
            end
        end
    end
end

-- Validate the complete resulting outfit. A second change can compensate for
-- lost hit, or preserve a set bonus despite replacing one of the original pieces.
local function evaluate(inv, selection, flags)
    local ctx, worn = inv.ctx, inv.worn
    local plan = {changes={}, blocked={}, warnings={}, hitBefore=inv.baseHit, delta=0, count=0,
        mount=flags.mount, restore=flags.restore, permanent=flags.permanent, ctx=ctx}
    local final, hit, uncertain = copy(worn), 0, false
    if inv.incomplete then insert(plan.blocked,"身上装备信息未载入，请稍后刷新") end
    for slot, item in pairs(selection) do
        local old = worn[slot]
        if not (old and old.guid == item.guid or not old and item.empty) then
            local before = old or {empty=true,slot=slot}
            local ok, reason = S.Eligible(item,slot,ctx,flags.otherGroup)
            if not ok and not flags.restore then insert(plan.blocked,item.name.." · "..reason) end
            if item.bindRisk then insert(plan.blocked,item.name.." 可能绑定，请先手动穿戴确认") end
            if item.empty then final[slot]=nil else final[slot]=item end
            local change = copy(item)
            if not flags.mount and not flags.restore and not item.restore and (item.uncertainBonus or before.uncertainBonus) then
                insert(plan.warnings,"特攻与基础属性无法分离，请核对 "..item.name)
            end
            change.before, change.slot, change.permanent = before, slot, flags.permanent
            plan.changes[slot], plan.count = change, plan.count+1
            hit = hit + (item.hit or 0) - (before.hit or 0)
            uncertain = uncertain or before.uncertainHit or item.uncertainHit or before.noTip or item.noTip
                or before.incomplete or item.incomplete
            plan.delta = plan.delta + S.Score(item,slot,ctx) - S.Score(old,slot,ctx)
        end
    end
    local seen, groups, riding = {}, {}, {}
    for _, item in pairs(final) do
        if item.guid and seen[item.guid] or item.unique and groups[item.unique] then
            local groupName=item.data and item.data.uniqueGroup
            insert(plan.blocked,groupName and groupName.."只能装备一件，请替换原饰品。"
                or "重复使用同一件或唯一装备 · "..item.name)
        end
        if item.guid then seen[item.guid]=true end
        if item.unique then groups[item.unique]=true end
        if flags.mount and item.data and item.data.kind=="mount" and not item.data.pieces and item.data.spell~=1314065 then
            local effect=item.data.spell or item.id
            if riding[effect] then insert(plan.blocked,"重复骑速效果 · "..item.name) end
            riding[effect]=true
        end
    end
    if final[16] and final[16].twoHand and final[17] then insert(plan.blocked,"双手武器与副手冲突") end
    if inv.baseHit and (hit == 0 or inv.perHit) then
        plan.hitAfter = inv.baseHit + hit / (inv.perHit or 1)
    end
    if flags.mount then
        local tags=flags.rideTags or S.MatchTags(ctx,"mount")
        local justice=flags.justice or S.RidingJustice(ctx.class)
        plan.rideBefore=S.RidingStats(worn,tags,justice).bonus
        plan.rideAfter=S.RidingStats(final,tags,justice).bonus
        plan.gain=plan.rideAfter-plan.rideBefore
        return plan
    end
    if plan.count == 0 or flags.restore then return plan end
    checkSets(plan, worn, final)
    if ctx.floor > 0 then
        if uncertain or not plan.hitAfter then
            insert(plan.warnings,"命中变化无法核实，请核对附魔、物品提示和角色面板")
        elseif hit < 0 and plan.hitAfter < ctx.floor - 0.001 then
            insert(plan.warnings,("命中 %.2f%% → %.2f%%，低于设定 %.1f%%"):format(inv.baseHit,plan.hitAfter,ctx.floor))
        end
    end
    return plan
end

function S.CheckOutfit(inv,selection,flags)
    inv.baseHit, inv.perHit = playerHit(inv.ctx)
    return evaluate(inv,selection,flags)
end

local function matches(item,tags)
    if item.data and S.Matches(item.data,tags) then return item.data end
    if item.enhancement and S.Matches(item.enhancement,tags) then return item.enhancement end
end

-- Only effects with compatible units are added to ordinary stat weights.
-- Complex procs, unknown uptime and multi-piece triggers remain manual.
function S.EffectScore(data,ctx,tags)
    if not data or data.manual or not data.value or data.pieces or not S.Matches(data,tags) then return 0 end
    if data.kind=="resistance" then return data.value end
    if tags.mount then return data.value end
    local keys = {attack="ATTACK_POWER",spell="SPELL_POWER",heal="SPELL_HEALING_DONE",defense="DEFENSE_SKILL_RATING"}
    local stat = keys[data.kind]
    if not stat then return 0 end
    local weight = ctx.spec.weights[stat] or 0
    if ctx.mode=="ranged" and data.kind=="attack" then weight = ctx.spec.weights.RANGED_ATTACK_POWER or weight end
    if ctx.spec.role=="heal" and data.kind=="spell" and data.effect and data.effect:find("治疗") then
        weight=ctx.spec.weights.SPELL_HEALING_DONE or weight
    end
    return weight * data.value
end

local function benefit(item,ctx,tags)
    if not item or item.bindRisk then return 0 end
    return S.EffectScore(matches(item,tags),ctx,tags)
end

-- A known, non-stacking bonus already on the character still sets the
-- baseline, even when the item itself requires manual verification to equip.
function S.WornEffect(item,ctx,tags)
    if not item then return 0 end
    if S.Resistances then
        for tag in pairs(tags) do if S.Resistances[tag] then return S.ResistValue(item,tag) end end
    end
    local score=math.max(S.EffectScore(item.data,ctx,tags),S.EffectScore(item.enhancement,ctx,tags))
    local data=item.data
    if tags.mount and data and data.kind=="mount" and not data.pieces and S.Matches(data,tags) then
        score=math.max(score,data.value or 0)
    end
    return score
end

function S.CheckRidingBenefit(plan,tags)
    local gain=plan.rideAfter-plan.rideBefore
    local added=false
    for slot,item in pairs(plan.changes) do
        if not item.restore then
            if gain>0 or not S.RideRollback(slot,item.before,tags) then added=true end
            if not S.RideCandidate(item,tags) then
                insert(plan.warnings,item.name.." 的骑速未确认提升，请核对后再换装")
            end
        end
    end
    if gain<=0 and added and not plan.warnings[1] then
        insert(plan.warnings,("骑速 +%d%% → +%d%%，互斥或条件限制，未提升。"):format(plan.rideBefore,plan.rideAfter))
    end
    return gain
end

function S.MatchTags(ctx,focus)
    if not focus then return ctx.tags end
    if focus~="mount" then return {[focus]=true} end
    local tags=copy(ctx.tags)
    tags.mount=true
    return tags
end

-- Evaluate the saved combination itself. Support pieces (e.g. hit rings) can
-- be part of it, but do not optimize new slots into an approved snapshot.
function S.CheckSavedBenefit(plan)
    local ctx=plan.ctx
    local gain=plan.delta
    local matched=false
    for _,item in pairs(plan.changes) do
        if not item.restore then
            local effect=matches(item,ctx.tags)
            if effect then
                matched=true
                if effect.manual or benefit(item,ctx,ctx.tags)==0 then
                    insert(plan.warnings,item.name.." 的特攻收益需手动核对")
                end
            end
        end
        -- Restoring an old slot can also remove an active conditional bonus.
        gain=gain+benefit(item,ctx,ctx.tags)-benefit(item.before,ctx,ctx.tags)
    end
    plan.gain=gain
    if not matched then
        insert(plan.warnings,"请核对当前场景是否满足特攻条件")
    elseif gain< -0.01 then
        insert(plan.warnings,("计入特攻后专精评分仍下降 %.1f"):format(-gain))
    end
end

local function better(a,b)
    if not b then return true end
    if math.abs(a.gain-b.gain)>0.0001 then return a.gain>b.gain end
    if a.resistance and a.delta~=b.delta then return a.delta>b.delta end
    if a.count~=b.count then return a.count<b.count end
    if a.mount and a.cost~=b.cost then return (a.cost or 0)<(b.cost or 0) end
    return a.key<b.key
end

-- Keep safe AND unsafe paths during the search. A higher-scoring unsafe path
-- must never eliminate the only usable alternative in a paired slot.
local function optimize(inv, tags, pins, resistance)
    local ctx, choices, fixed, errors = inv.ctx, {}, {}, {}
    local flags = {mount=tags.mount,rideTags=tags,justice=tags.mount and S.RidingJustice(ctx.class)}
    for slot,guid in pairs(pins or {}) do
        local item = inv.byGuid[guid]
        if not item then insert(errors,G.shortSlots[S.slotIndex[slot]].." · 指定装备不在背包，请取回或取消指定")
        elseif resistance and S.ResistValue(item,resistance)<=0 then insert(errors,item.name.." 没有所选抗性，请重新指定")
        elseif tags.mount and not matches(item,tags) then insert(errors,item.name.." 不符合当前骑乘条件")
        elseif item.slot and item.slot ~= slot then insert(errors,item.name.." 已穿在另一部位，请先调整")
        else fixed[slot] = item end
    end
    for _, item in ipairs(inv.bags) do
        local value = resistance and S.ResistValue(item,resistance) or benefit(item,ctx,tags)
        if (value>0 or tags.mount and S.RideCandidate(item,tags)) and not item.bindRisk then
            for _, i in ipairs(item.indices) do
                local slot = G.inventorySlots[i]
                if not fixed[slot] and (not resistance or value>S.ResistValue(inv.worn[slot],resistance)) and S.Eligible(item,slot,ctx) then
                    choices[slot] = choices[slot] or {}
                    insert(choices[slot],item)
                end
            end
        end
    end
    local function make(selection)
        local p=evaluate(inv,selection,flags)
        p.gain, p.key, p.selection = tags.mount and p.gain or p.delta, "", selection
        if resistance then S.MeasureResistance(inv,p,resistance) end
        for _,slot in ipairs(G.inventorySlots) do
            local new = p.changes[slot]
            if new then
                if not resistance then
                    local old = inv.worn[slot]
                    if tags.mount then
                        p.cost=(p.cost or 0)+S.Score(old,slot,ctx)
                    else p.gain=p.gain+benefit(new,ctx,tags)-benefit(old,ctx,tags) end
                end
                p.key = p.key.."/"..slot.."-"..tostring(new.guid)
            end
        end
        return p
    end
    local beam = {make(fixed)}
    for _, slot in ipairs(G.inventorySlots) do
        if choices[slot] then
            local safe, risk = {}, {}
            local function keep(p)
                if #p.blocked == 0 then insert(#p.warnings == 0 and safe or risk,p) end
            end
            for _, path in ipairs(beam) do
                keep(path)
                for _, item in ipairs(choices[slot]) do
                    local pick = copy(path.selection)
                    pick[slot] = item
                    keep(make(pick))
                end
            end
            beam = {}
            for _, paths in ipairs({safe,risk}) do
                table.sort(paths,better)
                for i=1,math.min(18,#paths) do insert(beam,paths[i]) end
            end
        end
    end
    local best, risk
    local tried=0
    for _, p in ipairs(beam) do
        if #p.warnings > 0 then
            if better(p,risk) then risk = p end
            -- Try one compensating piece from ANY source, including ordinary
            -- quest rewards and raid drops without a conditional modifier.
            if tried<6 and not tags.mount then
                tried=tried+1
                local lost={}
                for _,change in pairs(p.changes) do
                    if change.before.set then lost[change.before.set.id]=true end
                end
                for _,item in ipairs(inv.bags) do
                    if not item.bindRisk and (item.hit>0 or item.set and lost[item.set.id]) then
                        for _,i in ipairs(item.indices) do
                            local slot=G.inventorySlots[i]
                            local old=inv.worn[slot]
                            if not p.selection[slot] and S.Eligible(item,slot,ctx)
                                and (item.set and lost[item.set.id] or item.hit>(old and old.hit or 0)) then
                                local pair=copy(p.selection)
                                pair[slot]=item
                                local option=make(pair)
                                if not option.blocked[1] and not option.warnings[1] and better(option,best) then
                                    best=option
                                end
                            end
                        end
                    end
                end
            end
        elseif better(p,best) then best = p end
    end
    best = best or risk or make(fixed)
    if risk and better(risk,best) then best.risk=risk end
    for _, msg in ipairs(errors) do insert(best.blocked,msg) end
    return best
end

function S.Plan(inv, focus, pins)
    inv.baseHit, inv.perHit = playerHit(inv.ctx)
    local tags=S.MatchTags(inv.ctx,focus)
    local resistance=S.Resistances and S.Resistances[focus] and focus
    local plan = optimize(inv,tags,pins,resistance)
    plan.feature=resistance and "resistance" or tags.mount and "mount" or "special"
    if plan.risk then plan.risk.feature=plan.feature end
    if resistance then return plan end
    if plan.mount then S.CheckRidingBenefit(plan,tags) end
    for slot,item in pairs(plan.changes) do
        if not plan.mount and pins and pins[slot] then
            local data=matches(item,tags)
            if not data or data.manual or benefit(item,inv.ctx,tags)==0 then
                insert(plan.warnings,item.name.." 的条件或收益需手动核对")
            end
        end
    end
    if not plan.mount and plan.gain < -0.01 then
        insert(plan.warnings,("预计专精评分下降 %.1f，特攻可能无法抵消损失"):format(-plan.gain))
    end
    return plan
end

function S.RestorePlan(inv)
    local items, errors = {}, {}
    for slot,saved in pairs(S.Originals()) do
        local original = saved.empty and saved or inv.byGuid[saved.guid]
        if not original or original.slot and not original.empty then
            insert(errors,G.shortSlots[S.slotIndex[slot]].." · 原装备不在背包，请取回后还原")
        else
            items[slot] = copy(original)
            items[slot].restore = true
        end
    end
    local plan = evaluate(inv,items,{restore=true})
    for _, msg in ipairs(errors) do insert(plan.blocked,msg) end
    return plan
end
