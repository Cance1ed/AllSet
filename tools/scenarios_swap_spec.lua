-- Standalone Lua 5.1 simulation of the Forever bag, cursor and equipment APIs.
local bag, gear, db, timers, notes, S
local combat, cursor, refused, swaps, callbacks, fails, twoHand
local function item(id, guid, enchant)
    return {id=id, guid=guid, link="|Hitem:"..id..":"..(enchant or "")..":0:0|h[item]|h", bound=true}
end
local function candidate(src, slot, before)
    return {slot=slot, id=src.id, guid=src.guid, link=src.link, before=before}
end
local function plan(index, slot)
    local it = candidate(bag[index], slot, gear[slot] or {empty=true})
    it.bag, it.index = 0, index
    return { changes={[slot]=it} }
end
local function restore()
    return {changes=S.Originals(), restore=true}
end

function InCombatLockdown() return combat end
function UnitAffectingCombat() return combat end
function UnitIsDeadOrGhost() return false end
function UnitOnTaxi() return false end
function UnitCastingInfo() end
function UnitChannelInfo() end
function SpellIsTargeting() return false end
function GetCursorInfo() if cursor then return "item", cursor.item.id, cursor.item.link end end
function ClearCursor() cursor=nil end
function GetInventoryItemID(_, slot) return gear[slot] and gear[slot].id end
function GetInventoryItemLink(_, slot) return gear[slot] and gear[slot].link end
function PickupInventoryItem(slot) cursor = {item=gear[slot], slot=slot} end
function EquipCursorItem(slot)
    swaps = swaps + 1
    assert(not combat and cursor and cursor.index)
    if not refused then gear[slot], bag[cursor.index] = cursor.item, gear[slot] end
    cursor = nil
end
C_Timer = {After=function(_, fn) timers[#timers+1]=fn end}
ItemLocation = {
    CreateFromEquipmentSlot=function(_, slot) return gear[slot] end,
    CreateFromBagAndSlot=function(_, _, index) return bag[index] end,
}
C_Item = {
    GetItemGUID=function(loc) return loc.guid end,
    IsLocked=function(loc) return loc.locked or false end,
    IsBound=function(loc) return loc.bound end,
    IsBoundToAccountUntilEquip=function(loc) return loc.account end,
    GetItemInfo=function() return nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,2 end,
    GetItemInfoInstant=function() return nil,nil,nil,twoHand and "INVTYPE_2HWEAPON" or "INVTYPE_WEAPON" end,
}
NUM_BAG_SLOTS = 0
C_Container = {
    GetContainerNumSlots=function() return 4 end,
    GetContainerItemInfo=function(_, i)
        local b = bag[i]
        if b then return {itemID=b.id,hyperlink=b.link,isLocked=b.locked} end
    end,
    GetContainerNumFreeSlots=function() return #C_Container.GetContainerFreeSlots(), 0 end,
    GetContainerFreeSlots=function()
        local out = {}
        for i=1,4 do if not bag[i] then out[#out+1] = i end end
        return out
    end,
    PickupContainerItem=function(_, i)
        if cursor then
            assert(cursor.slot and not bag[i])
            bag[i], gear[cursor.slot], cursor = cursor.item, nil, nil
        else
            cursor = {item=bag[i],index=i}
        end
    end,
}

local function reload()
    timers = {}
    S = {
        DB=function() return db end,
        Notify=function(text) notes[#notes+1] = text end,
        Queue=function() callbacks=callbacks+1 end,
        OnSwapFailure=function() fails=fails+1 end,
    }
    AllSetCore = { Scenarios=S }
    dofile("AllSet_Scenarios/Swap.lua")
end
local function reset()
    bag = {item(11122,"a"),item(11122,"b"),item(21,"c",50)}
    gear = {[13]=item(10,"base",10), [14]=item(20,"second")}
    db, notes = {}, {}
    swaps, callbacks, fails = 0, 0, 0
    combat, cursor, refused, twoHand = false,nil,false,false
    reload()
end
local function settle()
    local n=0
    while timers[1] do
        n=n+1
        assert(n<80, "unbounded timer loop")
        table.remove(timers,1)()
    end
    assert(not S.Busy())
end

-- A bag sort swaps identical items. Equip exactly the selected copy.
reset()
local p = plan(2,13)
bag[1],bag[2]=bag[2],bag[1]
assert(S.Execute(p) and S.Busy() and not S.Execute(p))
assert(db.swapPending and gear[13].guid=="b")
settle()
assert(callbacks==1 and db.originals[13].guid=="base")
assert(S.Execute(plan(3,13)))
settle()
assert(gear[13].guid=="c" and db.originals[13].guid=="base")
reload()
assert(S.Execute(restore()))
assert(db.originals[13], "originals must survive until verified")
settle()
assert(gear[13].guid=="base" and not next(S.Originals()))

-- HUD shortcut to another saved outfit can select the original directly.
reset()
assert(S.Execute(plan(1,13)))
settle()
assert(S.Execute(plan(1,13)))
settle()
assert(gear[13].guid=="base" and not next(S.Originals()),"orphaned temporary receipt")

-- Reload between request and verification, in both directions.
reset()
assert(S.Execute(plan(1,13)))
reload()
assert(S.Originals()[13].guid=="base")
assert(S.Execute(restore()))
reload()
assert(not next(S.Originals()) and gear[13].guid=="base")

-- Warnings require confirmation. Hard blocks, combat and cursor always win.
reset()
p=plan(1,13)
p.warnings={"损失命中"}
assert(not S.Execute(p))
p.blocked={"缺少条件"}
assert(not S.Execute(p,true))
p.blocked=nil
combat=true
assert(not S.Execute(p,true))
combat=false
cursor={item=bag[2]}
assert(not S.Execute(p,true) and cursor.item.guid=="b")
cursor=nil
assert(swaps==0 and fails==4)
assert(S.Execute(p,true))
settle()

-- No partial swap when another slot has a stale enchant, lock or BoE.
reset()
p=plan(1,13)
p.changes[14]=plan(3,14).changes[14]
bag[3].link=item(21,"c",77).link
assert(not S.Execute(p))
bag[3]=item(21,"c",50)
bag[3].locked=true
assert(not S.Execute(p))
bag[3].locked=false
bag[3].bound=false
assert(not S.Execute(p,true))
bag[3].bound=true
gear[14].locked=true
assert(not S.Execute(p))
gear[14]=item(20,"changed")
assert(not S.Execute(p) and swaps==0)
gear[14]=item(20,"second")
local beforeCombat=fails
assert(S.Execute(p) and swaps==1)
combat=true
settle()
assert(fails==beforeCombat and callbacks==1, "combat should re-plan, not latch a failure")
assert(swaps==1 and db.originals[13].guid=="base" and not db.originals[14])
combat=false
assert(S.Execute(restore()))
settle()
assert(gear[13].guid=="base")

-- If the game rejects the operation, never retry it or erase the baseline.
reset()
assert(S.Execute(plan(1,13)))
settle()
refused=true
assert(S.Execute(restore()))
settle()
assert(swaps==2 and fails==1 and callbacks==1 and S.Originals()[13].guid=="base")
refused=false
local stale=restore()
gear[13]=item(99,"user")
assert(not S.Execute(stale,true) and gear[13].guid=="user")
assert(not next(S.Originals()) and swaps==2)

-- Restore an originally empty slot only when a general bag has space.
reset()
gear[13]=nil
assert(S.Execute(plan(1,13)))
settle()
bag[1],bag[4]=item(9,"fill"),item(8,"full")
assert(not S.Execute(restore()) and db.originals[13].empty)
bag[4]=nil
assert(S.Execute(restore()))
settle()
assert(not gear[13] and bag[4].guid=="a" and not next(db.originals))

-- A new talent loadout is the new baseline. Mixed restore and permanent
-- changes must both clear their own receipts only once confirmed.
reset()
p=plan(1,13)
p.changes[14]=plan(3,14).changes[14]
assert(S.Execute(p))
settle()
p=plan(2,13)
p.changes[13].permanent=true
p.changes[14]=S.Originals()[14]
assert(S.Execute(p))
settle()
assert(gear[13].guid=="b" and gear[14].guid=="second" and not next(S.Originals()))
twoHand=true
gear[17]=item(20,"shield")
assert(not S.Execute(plan(1,16),true))
assert(not gear[16] and gear[17].guid=="shield")

-- Context changed after slot one was sent. Re-plan instead of treating this
-- as a failed item and suppressing the dismount/leave-zone restore.
reset()
p=plan(1,13)
p.changes[14]=plan(3,14).changes[14]
local mounted=true
S.CanContinueSwap=function(preview) assert(preview==p) return mounted end
assert(S.Execute(p))
mounted=false
settle()
assert(swaps==1 and fails==0 and callbacks==1)
assert(gear[13].guid=="a" and gear[14].guid=="second")
S.CanContinueSwap=nil
assert(S.Execute(restore()))
settle()
assert(not next(S.Originals()) and gear[13].guid=="base")

-- A bag item becomes unsafe between preflight and slot two. This also
-- covers items that report as bound until they bind to the wearer.
for _,field in ipairs({"bound","account","locked","guid","link"}) do
    reset()
    p=plan(1,13)
    p.changes[14]=plan(3,14).changes[14]
    assert(S.Execute(p))
    bag[3][field]=({bound=false, account=true, locked=true, guid="other", link="item:21:99:"})[field]
    settle()
    assert(swaps==1 and fails==1 and gear[14].guid=="second",field)
    assert(S.Execute(restore()))
    settle()
    assert(gear[13].guid=="base")
end

-- One originally empty slot plus one occupied slot, verified in order.
reset()
gear[14]=nil
p=plan(1,13)
p.changes[14]=plan(3,14).changes[14]
assert(S.Execute(p))
settle()
assert(db.originals[13].guid=="base" and db.originals[14].empty)
assert(S.Execute(restore()))
table.remove(timers,1)()
assert(not db.originals[13] and db.originals[14].empty)
settle()
assert(not next(db.originals) and not gear[14] and gear[13].guid=="base")

-- A previously empty offhand gains an item before the planned two-hander.
reset()
twoHand=true
p=plan(1,13)
p.changes[16]=plan(3,16).changes[16]
assert(S.Execute(p))
gear[17]=item(20,"shield")
settle()
assert(swaps==1 and fails==1 and not gear[16] and gear[17].guid=="shield")
-- Exercise the event handler, real item scanner, optimizer and executor together.
reset()
local G={}
AllSetCore,AllSetDB=G,{}
assert(loadfile("Gear.lua"))("AllSet",G)
local mounted,group,handler=true,1,nil
function CreateFrame() return {RegisterEvent=function() end,UnregisterAllEvents=function() end,
    SetScript=function(_,_,fn) handler=fn end} end
function UnitLevel() return 60 end
function UnitClass() return "潜行者","ROGUE" end
function UnitCanAttack() return false end
function IsMounted() return mounted end
function IsInInstance() return false,"none" end
function IsOutdoors() return true end
function IsResting() return false end
function GetRealZoneText() return "塔纳利斯" end
C_SpecializationInfo={GetActiveSpecGroup=function() return group end}
function G.IsModuleEnabled() return true end
function G.RegisterModule() end
function G.NormalizeStats() return {} end
function G.DetectBestGearSpecKey() return "ROGUE:assassination" end
function GetHitModifier() return 0 end
CR_HIT_MELEE=6
function GetCombatRatingBonus() return 8 end
function C_Item.GetItemStats() return {} end
function C_Item.GetItemInfo(link) return "饰品",link,3,60,0,nil,nil,nil,"INVTYPE_TRINKET",1,nil,4,0,2 end
function C_Item.GetItemInfoInstant(link) return tonumber(link:match("item:(%d+)")),nil,nil,"INVTYPE_TRINKET",1,4,0 end
C_TooltipInfo={GetHyperlink=function() return {lines={{leftText="饰品"},{leftText="装备"}}} end}
for _,file in ipairs({"Context","Catalog","RaidSources","BiS","Inventory","Planner","Swap","Talents","Module"}) do
    dofile("AllSet_Scenarios/"..file..".lua")
end
S=G.Scenarios
dofile("AllSet_Scenarios/Outfits.lua")
local hudRefreshes=0
function S.RefreshHUD() hudRefreshes=hudRefreshes+1 end
bag={item(11122,"carrot"),item(274648,"rose"),item(999,"group2")}
S.DB().auto=true
S.DB().features={mount=true,special=true}
local realScan,scans=S.Scan,0
S.Scan=function(...) scans=scans+1;return realScan(...) end
S.ApplyEnabled()
settle()
assert(swaps==0,"do not equip an unsaved riding recommendation")
assert(scans==0,"no matching enabled preset should require no inventory scan")
S.Scan=realScan
local rideInv=S.Scan(S.Context())
local riding=S.SaveOutfit(rideInv,S.Plan(rideInv),"骑速",123,false,"mount")
settle()
assert(swaps==0 and #S.OutfitList()==0,"disabled presets do not participate")
local notices={}
function S.ShowSwapNotice(p,count)
    assert(not S.Busy())
    notices[#notices+1]={plan=p,count=count}
end
assert(S.SetFeatureEnabled("mount",false))
assert(not S.Saved(riding) and #S.OutfitList(true)==0 and S.DB().outfits[riding])
assert(not S.Run(S.Plan(rideInv),true,false))
S.DB().outfits[riding].enabled=true
settle()
assert(swaps==0 and not S.CanAutoUse(rideInv.ctx,riding) and not S.AutomaticPlan(rideInv))
assert(S.SetFeatureEnabled("mount",true))
assert(S.EditSaved(riding,"骑速",123,true))
settle()
assert(swaps==2 and (gear[13].id==11122 or gear[14].id==11122))
assert(#notices==1 and notices[1].plan.outfitKey==riding and notices[1].count==2)
assert(gear[13].id==274648 or gear[14].id==274648)
mounted,combat=false,true
handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
settle()
assert(swaps==2)
combat=false
handler(nil,"PLAYER_REGEN_ENABLED")
settle()
assert(swaps==4 and gear[13].guid=="base" and gear[14].guid=="second")
assert(#notices==2 and notices[2].plan.restore and notices[2].count==2)
S.DB().groups[2]={items={[14]={id=999,guid="group2"}},count=1,enabled=true}
group=2
handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
handler(nil,"PLAYER_TALENT_UPDATE")
settle()
assert(swaps==5 and gear[14].guid=="group2" and not next(S.Originals()))
assert(hudRefreshes>0 and S.HUDState().entries[1].active)
local saved=S.SaveOutfit(S.Scan(S.Context()),nil,"副天赋备份",123,true)
assert(saved)
S.DB().groups[1]={items={[14]={id=20,guid="second"}},count=1,enabled=true}
S.SelectOutfit("group:1")
settle()
assert(gear[14].guid=="second" and S.HUDState().name=="主要天赋")
S.SelectOutfit(saved)
settle()
assert(gear[14].guid=="group2" and S.HUDState().icon==123)
handler(nil,"BAG_UPDATE_DELAYED")
settle()
assert(gear[14].guid=="group2","manual switch must stick")
S.SetAutomatic(false)
settle()
assert(not S.HUDState().auto)
S.SetAutomatic(true)
settle()
assert(S.HUDState().auto)
-- Toggling the mode between two verified moves stops the second move. A combat
-- flag that clears later than lockdown must not permanently latch restore.
local start=swaps
mounted=true
handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
table.remove(timers,1)()
assert(S.Busy() and swaps==start+1)
assert(not S.SetFeatureEnabled("mount",false) and S.FeatureEnabled("mount"))
S.SetAutomatic(false)
settle()
assert(swaps==start+1 and not S.Busy())
mounted=false
function UnitAffectingCombat() return true end
handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
settle()
assert(swaps==start+1)
function UnitAffectingCombat() return false end
handler(nil,"PLAYER_REGEN_ENABLED")
settle()
assert(swaps==start+2 and not next(S.Originals()))
-- Disabling automatic riding puts the original pieces back once.
S.SetAutomatic(true)
mounted=true
handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
settle()
assert(swaps==start+4 and next(S.Originals()))
assert(S.SetFeatureEnabled("mount",false))
settle()
assert(swaps==start+6 and not next(S.Originals()) and S.DB().auto)
handler(nil,"PLAYER_TARGET_CHANGED")
settle()
assert(swaps==start+6 and not S.Saved(riding))
mounted=false
assert(S.SetFeatureEnabled("mount",true))
settle()
start=start+4
-- Full integration: the last confirmed talent move precedes the special
-- decision. Only a second, approved scan may pick the stat trinket.
local ask
S.ShowFollowup=function(opts)ask=opts end
S.HideFollowup=function()ask=nil end
local tag=next(S.Context().tags)
assert(tag and tag~="mount")
S.Catalog[11122]={name="测试特攻",tags={tag},slot=13,kind="attack",value=90}
S.DB().groups[1]={items={[14]={id=999,guid="group2"}},count=1,enabled=true}
S.DB().outfits.test={kind="special",tag=tag,enabled=true,items={[13]={id=11122,guid="carrot"}}}
assert(gear[14].guid~="group2")
S.DB().auto=true
group=1
handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
settle()
assert(ask and ask.count==1 and swaps==start+3 and gear[14].guid=="group2")
ask.onAccept(true)
settle()
assert(not ask and swaps==start+4 and S.DB().skipTalentPrompt)
assert(gear[13].guid=="carrot" or gear[14].guid=="carrot")
-- The scene-mode switch governs situational gear, never an explicit talent
-- binding. A change must finish restoring old temporary items first.
S.SetAutomatic(false)
S.DB().groups[2]={items={[14]={id=20,guid="second"}},count=1,enabled=true}
local scan=S.Scan
function S.Scan(...)
    local inv=scan(...)
    if inv.worn[14].guid=="group2" then
        local set={id=125,name="魔暴龙护甲",bonuses={[2]="命中 +2%"}}
        inv.worn[13].set,inv.worn[14].set=set,set
    end
    return inv
end
group=2;combat=true
handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
settle()
assert(gear[14].guid=="group2")
combat=false
handler(nil,"PLAYER_REGEN_ENABLED")
settle()
assert(gear[14].guid=="second" and gear[13].guid=="base","saved talent gear should replace a different set after combat")
assert(not S.Busy() and not S.DB().auto)
group=1;handler(nil,"ACTIVE_TALENT_GROUP_CHANGED");settle()
assert(gear[14].guid=="group2" and gear[13].guid=="base")
S.DB().outfits.test.enabled=false
S.SetAutomatic(true);settle()
group=2;handler(nil,"ACTIVE_TALENT_GROUP_CHANGED");settle()
assert(gear[14].guid=="second" and not next(S.Originals()),"a set bonus change must not block a saved talent outfit")
-- Switch between a native set imported from the character panel and a
-- freshly written one. Exercise item lookup, the event handler and real mover.
dofile("AllSet_Scenarios/EquipmentManager.lua")
dofile("AllSet_Scenarios/TalentGroups.lua")
function GetNumSpecGroups() return 2 end
local sets={[0]={name="战斗",icon=1001,ids={[14]=999},ignored={}}}
local skip={}
C_EquipmentSet={
    GetEquipmentSetIDs=function()return sets[1] and {0,1} or {0} end,
    GetEquipmentSetID=function(name)
        for id,set in pairs(sets) do if name==set.name then return id end end
    end,
    GetEquipmentSetInfo=function(id)
        local set=sets[id]
        return set.name,set.icon,id,gear[14].id==set.ids[14],2,1,1,0
    end,
    GetItemIDs=function(id)return sets[id].ids end,
    GetIgnoredSlots=function(id)return sets[id].ignored end,
    IsSlotIgnoredForSave=function(i)return skip[i]==true end,
    IgnoreSlotForSave=function(i)skip[i]=true end,
    UnignoreSlotForSave=function(i)skip[i]=false end,
    CreateEquipmentSet=function(name,icon)
        local set={name=name,icon=tonumber(icon),ids={},ignored={}}
        sets[1]=set
        for i=1,19 do
            set.ignored[i]=skip[i]
            if not skip[i] then set.ids[i]=gear[i].id end
        end
    end,
}
S.SetAutomatic(false)
assert(S.BindGroup(S.Context(),0,"战斗",1))
assert(S.SaveGroup(S.Scan(S.Context()),2,"敏锐",1002,nil,true))
settle()
assert(S.DB().groups[2].id==1 and S.DB().groups[2].enabled and gear[14].guid=="second")
local priorSwaps=swaps
notices={}
group=1;handler(nil,"ACTIVE_TALENT_GROUP_CHANGED");settle()
assert(gear[14].guid=="group2" and swaps==priorSwaps+1)
assert(#notices==1 and notices[1].plan.outfitKey=="group:1" and notices[1].count==1)
group=2;handler(nil,"PLAYER_TALENT_UPDATE");settle()
assert(gear[14].guid=="second" and swaps==priorSwaps+2)
handler(nil,"PLAYER_EQUIPMENT_CHANGED");settle()
assert(swaps==priorSwaps+2 and not S.Busy())
assert(#notices==2 and notices[2].plan.talentChange)
-- A manual "穿回已保存方案" is allowed on a flight path. A zone boundary
-- between two slots must not turn that explicit action into a partial outfit.
function UnitOnTaxi()return true end
gear[13],bag[1]=item(10001,"flightA"),gear[13]
gear[14],bag[2]=item(10002,"flightB"),gear[14]
local flightPlan=S.SavedPlan(S.Scan(S.Context()),"group:2",true)
assert(flightPlan.count==2 and not flightPlan.blocked[1] and not flightPlan.mount)
local initial=swaps
handler(nil,"ZONE_CHANGED");settle()
assert(swaps==initial and not S.Context().tags.mount)
assert(S.Run(flightPlan,true,false))
assert(#notices==2,"never announce a request before the client confirms its result")
function GetRealZoneText() return "千针石林" end
settle()
assert(gear[13].guid=="base" and gear[14].guid=="second" and swaps==initial+2)
assert(#notices==3 and notices[3].count==2 and notices[3].plan==flightPlan)
gear[14],bag[2]=bag[2],gear[14]
flightPlan=S.SavedPlan(S.Scan(S.Context()),"group:2",true)
function UnitIsDeadOrGhost()return true end
assert(not S.Run(flightPlan,true,false) and swaps==initial+2)
function UnitIsDeadOrGhost()return false end
combat=true
assert(not S.Run(flightPlan,true,false) and swaps==initial+2)
combat=false
flightPlan.automatic=true
assert(not S.Execute(flightPlan,true) and swaps==initial+2)
assert(#notices==3,"blocked changes must not display success")
refused=true
assert(S.Run(flightPlan,true,false))
settle()
assert(#notices==3,"a rejected move must not display success")
print("scenarios_swap_spec: ok")
