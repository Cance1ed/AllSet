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
function G.DetectBestGearSpecKey() return "ROGUE:combat" end
function GetHitModifier() return 0 end
CR_HIT_MELEE=6
function GetCombatRatingBonus() return 8 end
function C_Item.GetItemStats() return {} end
function C_Item.GetItemInfo(link) return "饰品",link,3,60,0,nil,nil,nil,"INVTYPE_TRINKET",1,nil,4,0,2 end
function C_Item.GetItemInfoInstant(link) return tonumber(link:match("item:(%d+)")),nil,nil,"INVTYPE_TRINKET",1,4,0 end
C_TooltipInfo={GetHyperlink=function() return {lines={{leftText="饰品"},{leftText="装备"}}} end}
for _,file in ipairs({"Context","Catalog","RaidSources","BiS","Inventory","Riding","Planner","Swap","Talents","Module"}) do
    dofile("AllSet_Scenarios/"..file..".lua")
end
S=G.Scenarios
dofile("AllSet_Scenarios/Outfits.lua")
local hudRefreshes=0
function S.RefreshHUD() hudRefreshes=hudRefreshes+1 end
bag={item(11122,"carrot"),item(274648,"rose"),item(999,"group2")}
S.DB().auto=true
S.DB().regionalRide=false
S.DB().features={mount=true,special=true}
local realScan,scans=S.Scan,0
S.Scan=function(...) scans=scans+1;return realScan(...) end
S.ApplyEnabled()
settle()
assert(swaps==0,"do not equip an unsaved riding recommendation")
assert(scans==0,"no matching enabled preset should require no inventory scan")
S.Scan=realScan
do
    local paints=0
    G.GetActiveTab=function()return "scenarios" end
    AllSetWindow={IsShown=function()return true end}
    S.RefreshPanel=function(_,ctx)
        paints=paints+1
        return realScan(ctx or S.Context())
    end
    handler(nil,"PLAYER_EQUIPMENT_CHANGED",13)
    handler(nil,"BAG_UPDATE_DELAYED")
    settle()
    assert(paints==1,"one equipment change should produce one preview")
    G.GetActiveTab,AllSetWindow,S.RefreshPanel=nil,nil,nil
end
-- An entire pull should only change scene labels. Combat gear is immutable
-- until an explicit equipment event. Re-evaluate the final target on exit.
do
    local attack,kind,name,instance=UnitCanAttack,UnitCreatureType,UnitName,IsInInstance
    local refresh,list=S.RefreshHUD,S.OutfitList
    local target,state,reads="守卫",nil,0
    function IsInInstance() return true,"party" end
    function UnitCanAttack(_,unit) return unit=="target" end
    function UnitCreatureType() return target=="守卫" and "亡灵" or "恶魔" end
    function UnitName() return target end
    S.OutfitList=function(...) reads=reads+1;return list(...) end
    function S.RefreshHUD(ctx) state=S.HUDState(ctx) end
    function S.RefreshCombatTarget() S.UpdateHUDScene(state,S.SceneContext()) end
    local old=S.DB().outfits
    S.DB().outfits={
        a={enabled=true,kind="special",tag="undead",icon=1,items={[13]=gear[13]}},
        b={enabled=true,kind="special",tag="demon",icon=2,items={[13]=gear[13]}}
    }
    mounted=false
    S.RefreshHUD()
    assert(state.scene=="守卫" and state.icon==1)
    reads=0
    combat=true
    handler(nil,"PLAYER_REGEN_DISABLED")
    for i=1,20 do
        target=i%2==0 and "守卫" or "恶魔"
        handler(nil,"PLAYER_TARGET_CHANGED")
        handler(nil,"BAG_UPDATE_DELAYED")
        handler(nil,"PLAYER_FLAGS_CHANGED","player")
        handler(nil,"PLAYER_CONTROL_GAINED")
        handler(nil,"UPDATE_SHAPESHIFT_FORM")
        handler(nil,"INSTANCE_ENCOUNTER_ENGAGE_UNIT")
        assert(#timers==0 and reads==0,"combat noise should not schedule a planner or rebuild outfits")
        assert(state.scene==target and state.icon==(i%2==0 and 1 or 2))
    end
    target="恶魔"
    combat=false
    handler(nil,"PLAYER_REGEN_ENABLED")
    settle()
    assert(reads>=1 and state.scene=="恶魔" and state.icon==2,"read current target and outfit on combat exit")
    S.DB().outfits=old
    UnitCanAttack,UnitCreatureType,UnitName,IsInInstance=attack,kind,name,instance
    S.RefreshHUD,S.OutfitList,S.RefreshCombatTarget=refresh,list,nil
    mounted=true
end
-- Upgrade an existing 2.5.0 pin even with an empty saved-outfit list.
-- The other trinket slot has a higher-value desert candidate in the bag.
local function ride(value)
    mounted=value
    handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
    settle()
end
ride(false)
S.Context().profile.pins.mount={[13]="carrot"}
S.ApplyEnabled()
settle()
local profile=S.RidingProfile()
assert(profile.pins.mount and profile.pins.mount[13]=="carrot","carry forward 2.5.0 GUID-only pins")
-- A frame-based clock lets us check actual timer deadlines, including bursts
-- of ordinary bag events arriving around a higher-priority scene transition.
local function timed(run)
    local after,gameTime=C_Timer.After,GetTime
    local clock,pending=0,{}
    GetTime=function() return clock end
    C_Timer.After=function(delay,fn)
        pending[#pending+1]={at=clock+math.max(.016,delay),fn=fn}
    end
    local function advance(seconds)
        local target=clock+seconds
        for i=1,80 do
            table.sort(pending,function(a,b) return a.at<b.at end)
            if not pending[1] or pending[1].at>target then clock=target;return end
            local t=table.remove(pending,1)
            clock=t.at
            t.fn()
        end
        error("timer loop")
    end
    run(advance)
    advance(3)
    assert(#pending==0 and not S.Busy())
    C_Timer.After,GetTime=after,gameTime
end
timed(function(advance)
    handler(nil,"PLAYER_TARGET_CHANGED")
    mounted=true
    handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
    handler(nil,"BAG_UPDATE_DELAYED")
    handler(nil,"PLAYER_FLAGS_CHANGED","player")
    advance(.020)
    assert(swaps==1 and S.Busy(),"mount should start the swap next frame despite event bursts")
    gear[13].locked=true
    handler(nil,"PLAYER_EQUIPMENT_CHANGED",13)
    advance(.020)
    assert(S.Busy() and S.DB().swapPending,"a locked slot is not confirmed")
    gear[13].locked=false
    handler(nil,"PLAYER_EQUIPMENT_CHANGED",13)
    handler(nil,"PLAYER_EQUIPMENT_CHANGED",13)
    advance(.020)
    assert(not S.Busy() and not S.DB().swapPending,"confirm on the next frame when the slot changes")
end)
assert(swaps==1 and gear[13].guid=="carrot" and gear[14].guid=="second","mount should equip the pinned carrot only")
local pinKey=S.DB().selected
assert(S.Saved(pinKey).enabled and S.Saved(pinKey).count==1 and S.Saved(pinKey).items[13].guid=="carrot")
assert(S.DB().managed.outfitKey==pinKey and #S.OutfitList()==1)
local stats,unrelated=C_Item.GetItemStats,0
function C_Item.GetItemStats(link)
    if link==bag[3].link then unrelated=unrelated+1 end
    return stats(link)
end
local otherKey=S.SaveOutfit(S.Scan(S.Context()),S.Plan(S.Scan(S.Context()),"mount"),"另一套",123,true,"mount")
settle()
assert(otherKey and swaps==1 and gear[14].guid=="second","the higher-scoring set must not override explicit pins")
assert(S.RemoveSaved(otherKey))
unrelated=0
timed(function(advance)
    mounted=false
    handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
    handler(nil,"BAG_UPDATE_DELAYED")
    advance(.020)
    assert(swaps==2 and gear[13].guid=="base","dismount should start restoring next frame")
    advance(.055)
    assert(not S.Busy(),"a missing equipment event should not impose the old per-item delay")
end)
assert(swaps==2 and gear[13].guid=="base" and gear[14].guid=="second" and not next(S.Originals()))
assert(unrelated==0,"dismount should skip stats and tooltips for unrelated bag items")
local held=bag[1]
-- A stale carrot pin may only use one unambiguous, soulbound bag instance.
bag[1]=item(11122,"another-carrot")
bag[4]=item(11122,"duplicate")
ride(true)
assert(swaps==2 and gear[13].guid=="base","ambiguous carrot must not replace the pin")
ride(false)
bag[4]=nil
bag[1].bound=false
ride(true)
assert(swaps==2 and gear[13].guid=="base","do not substitute an unbound carrot")
ride(false)
bag[1].bound,bag[1].account=true,true
ride(true)
assert(swaps==2 and gear[13].guid=="base","account-bound items are not soulbound")
ride(false)
bag[1].account,bag[1].locked=nil,true
ride(true)
assert(swaps==2 and gear[13].guid=="base","do not adopt locked items")
assert(S.Saved(pinKey).items[13].guid=="carrot" and S.RidingProfile().pins.mount[13]=="carrot")
assert(unrelated==0,"a saved mount outfit should skip unrelated bag items")
C_Item.GetItemStats=stats
ride(false)
bag[1]=held
-- Rut'theran Village: the taxi flag can outlive the transition. A personal
-- mount may already be visible and stationary with no later display event.
do
    local zone,sub,taxi,speed,start=GetRealZoneText,GetSubZoneText,UnitOnTaxi,GetUnitSpeed,swaps
    function GetRealZoneText() return "泰达希尔" end
    function GetSubZoneText() return "鲁瑟兰村" end
    function GetUnitSpeed() return 0 end
    local flying=true
    function UnitOnTaxi() return flying end
    S.DB().activeDefense=true
    timed(function(advance)
        handler(nil,"PLAYER_LEAVING_WORLD")
        mounted=true
        handler(nil,"PLAYER_ENTERING_WORLD")
        handler(nil,"PLAYER_CONTROL_GAINED")
        advance(.55)
        assert(swaps==start,"flight paths must not use riding gear")
        flying=false
        advance(1.1)
        assert(gear[13].guid=="carrot" and swaps==start+1,"late taxi flag in Rut'theran must not lose the mount")
    end)
    ride(false)
    assert(gear[13].guid=="base" and swaps==start+2)
    timed(function(advance)
        mounted=true
        gear[13].locked=true
        handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
        advance(.25)
        assert(swaps==start+2)
        gear[13].locked=false
        advance(1.1)
        assert(gear[13].guid=="carrot" and swaps==start+3,"a temporary worn slot lock must not disable the ride")
    end)
    ride(false)
    timed(function(advance)
        mounted=true
        local held=bag[1]
        bag[1]=nil
        handler(nil,"ZONE_CHANGED_NEW_AREA")
        advance(.42)
        assert(swaps==start+4)
        bag[1]=held
        advance(1.2)
        assert(gear[13].guid=="carrot" and swaps==start+5,"re-read the exact pin when bags arrive after a zone change")
    end)
    ride(false)
    timed(function(advance)
        mounted=true
        refused=true
        handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
        advance(3)
        assert(swaps==start+7 and gear[13].guid=="base","do not resend an already rejected mount request")
    end)
    refused=false
    ride(false)
    -- A transfer can leave the saved pending move, but also restore the old
    -- item server-side. Do not lose the new ride when the slot unlocks late.
    timed(function(advance)
        handler(nil,"PLAYER_LEAVING_WORLD")
        mounted=true
        local d=S.DB()
        d.managed={mount=true,automatic=true,key="mount/mount",outfitKey=pinKey}
        d.swapPending={slot=13,from=candidate(gear[13],13),to=candidate(bag[1],13)}
        gear[13].locked=true
        handler(nil,"PLAYER_ENTERING_WORLD")
        advance(.5)
        assert(swaps==start+7 and d.swapPending)
        gear[13].locked=false
        advance(1.2)
        assert(swaps==start+8 and gear[13].guid=="carrot" and not d.swapPending,
            "reconcile pending gear before planning the new ride")
    end)
    ride(false)
    assert(gear[13].guid=="base" and swaps==start+9)
    S.DB().activeDefense=nil
    GetRealZoneText,GetSubZoneText,UnitOnTaxi,GetUnitSpeed,swaps=zone,sub,taxi,speed,start
end
do
    local zone,rest,outside=GetRealZoneText,IsResting,IsOutdoors
    local start=swaps
    function GetRealZoneText() return "铁炉堡" end
    function IsResting() return true end
    function IsOutdoors() return false end
    ride(true)
    assert(swaps==start+1 and gear[13].guid=="carrot" and gear[14].guid=="second","mount in Ironforge")
    function GetRealZoneText() return "丹莫罗" end
    IsResting,IsOutdoors=rest,outside
    handler(nil,"ZONE_CHANGED_NEW_AREA")
    settle()
    assert(swaps==start+1 and gear[13].guid=="carrot","do not re-equip when leaving town")
    function GetRealZoneText() return "铁炉堡" end
    function IsResting() return true end
    function IsOutdoors() return false end
    handler(nil,"PLAYER_UPDATE_RESTING")
    handler(nil,"ZONE_CHANGED_NEW_AREA")
    settle()
    assert(swaps==start+1 and gear[13].guid=="carrot","do not re-equip when entering town")
    ride(false)
    assert(swaps==start+2 and gear[13].guid=="base" and gear[14].guid=="second" and not next(S.Originals()))
    GetRealZoneText,IsResting,IsOutdoors=zone,rest,outside
    swaps=start
end
-- Replay the saved global riding pin on a rogue in a rested city.
do
    local zone,rest,outside,start=GetRealZoneText,IsResting,IsOutdoors,swaps
    local saved,second,defense=bag[1],gear[14],S.DB().activeDefense
    function GetRealZoneText() return "铁炉堡" end
    function IsResting() return true end
    function IsOutdoors() return false end
    S.DB().activeDefense=true
    local function pinned()
        local guid=S.Saved(pinKey).items[13].guid
        assert(guid==S.RidingProfile().pins.mount[13],"pin and outfit must agree")
        return guid
    end
    bag[1]=item(11122,"replacement")
    local before=pinned()
    local oldCount=C_Item.GetItemCount
    function C_Item.GetItemCount(id) assert(id==11122);return 2 end
    ride(true)
    assert(swaps==start and pinned()==before,"an uncached second copy must prevent rematching")
    ride(false)
    function C_Item.GetItemCount(id) assert(id==11122);return 1 end
    S.SavedPlan(S.Scan(S.Context()),pinKey,true)
    assert(pinned()==before,"preview cannot change saved gear")
    timed(function(advance)
        mounted=true
        handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
        advance(.025)
        assert(gear[13].guid=="replacement" and gear[14]==second,"use the sole bound carrot in trinket 1")
        assert(pinned()==before,"wait for equipment confirmation before saving a new GUID")
        advance(.2)
        assert(pinned()=="replacement" and swaps==start+1,"persist the confirmed carrot in both records")
    end)
    C_Item.GetItemCount=oldCount
    ride(false)
    assert(gear[13].guid=="base" and gear[14]==second and not next(S.Originals()))
    bag[1]=saved
    refused=true
    ride(true)
    assert(pinned()=="replacement" and swaps==start+3,"never commit a failed substitution")
    refused=false
    ride(false)
    ride(true)
    assert(pinned()=="carrot" and gear[13]==saved)
    ride(false)
    assert(gear[13].guid=="base" and gear[14]==second)
    for _,source in ipairs({"gear","bag"}) do
        local locked=source=="gear" and gear[13] or bag[1]
        local prior=swaps
        locked.locked=true
        timed(function(advance)
            mounted=true
            handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
            advance(3.5)
            assert(swaps==prior and not S.Busy(),"no request while locked")
            locked.locked=false
            handler(nil,"ITEM_UNLOCKED",14)
            advance(.15)
            assert(swaps==prior,"unrelated unlock must not start a move")
            if source=="gear" then handler(nil,"ITEM_UNLOCKED",13)
            else handler(nil,"ITEM_UNLOCKED",0,1) end
            advance(.15)
            assert(gear[13]==saved and swaps==prior+1,"resume an unsent ride when "..source.." unlocks")
        end)
        ride(false)
        assert(gear[13].guid=="base" and gear[14]==second)
    end
    local getStats=C_Item.GetItemStats
    function C_Item.GetItemStats(link)
        if link~=saved.link then return getStats(link) end
    end
    ride(true)
    assert(gear[13]==saved,"an identified carrot does not need combat stats to apply its fixed effect")
    ride(false)
    C_Item.GetItemStats=getStats
    GetRealZoneText,IsResting,IsOutdoors,swaps=zone,rest,outside,start
    S.DB().activeDefense=defense
end
-- One explicitly saved base and a free second trinket. The regional layer
-- may change without ever unequipping or overwriting the pinned carrot.
do
    local zone,start=GetRealZoneText,swaps
    S.DB().regionalRide=nil
    function GetRealZoneText()return "铁炉堡" end
    ride(true)
    assert(swaps==start+1 and gear[13].guid=="carrot")
    local calls=0
    S.Scan=function(...) calls=calls+1;return realScan(...) end
    for i=1,100 do handler(nil,"PLAYER_TARGET_CHANGED");settle() end
    assert(calls==0,"mounted target changes must not scan inventory")
    local defense=S.DB().activeDefense
    S.DB().activeDefense=true
    handler(nil,"PLAYER_TARGET_CHANGED")
    settle()
    assert(calls==0,"friendly targets must not initiate a defense inventory scan")
    S.DB().activeDefense=defense
    S.Scan=realScan
    function GetRealZoneText()return "塔纳利斯" end
    handler(nil,"ZONE_CHANGED_NEW_AREA")
    settle()
    assert(swaps==start+2 and gear[13].guid=="carrot" and gear[14].guid=="rose",
        "entering the desert should equip only Desert Rose")
    assert(S.Saved(pinKey).count==1 and not S.Saved(pinKey).items[14])
    function GetRealZoneText()return "铁炉堡" end
    handler(nil,"ZONE_CHANGED_NEW_AREA")
    settle()
    assert(swaps==start+3 and gear[13].guid=="carrot" and gear[14].guid=="second",
        "leaving the desert must only restore trinket 2")
    ride(false)
    assert(swaps==start+4 and gear[13].guid=="base" and not next(S.Originals()))
    GetRealZoneText,swaps=zone,start
    S.DB().regionalRide=false
end
-- Switch talents for the last boss and ride in Ironforge on the way home.
-- Only the riding pins are shared. The new talent's trinket is the baseline.
do
    local start,lookup,instance,zone,rest=swaps,G.DetectBestGearSpecKey,IsInInstance,GetRealZoneText,IsResting
    function G.DetectBestGearSpecKey() return group==2 and "ROGUE:subtlety" or lookup() end
    function IsInInstance() return true,"party" end
    S.DB().groups[2]={items={[13]={id=999,guid="group2"}},count=1,enabled=true}
    group=2
    handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
    settle()
    assert(gear[13].guid=="group2")
    handler(nil,"PLAYER_LEAVING_WORLD")
    IsInInstance=instance
    function GetRealZoneText() return "铁炉堡" end
    function IsResting() return true end
    handler(nil,"PLAYER_ENTERING_WORLD")
    settle()
    ride(true)
    assert(gear[13].guid=="carrot" and gear[14].guid=="second" and S.DB().selected==pinKey,
        "Subtlety should use the other group's pinned carrot in a city")
    assert(not S.Context().profile.pins.mount and not S.DB().outfits["mount:2/ROGUE:subtlety"])
    ride(false)
    assert(gear[13].guid=="group2" and swaps==start+3,"dismount must restore Subtlety's own trinket")
    assert(S.SetRidingPins(S.Scan(S.Context()),{[14]="carrot"}))
    settle()
    assert(S.Saved(pinKey).items[14] and not S.Saved(pinKey).items[13],
        "editing on Subtlety must change the same character-wide riding set")
    S.DB().groups[2]=nil
    gear[13],bag[3]=bag[3],gear[13]
    G.DetectBestGearSpecKey,GetRealZoneText,IsResting=lookup,zone,rest
    group=1
    handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
    settle()
    ride(true)
    assert(gear[14].guid=="carrot" and gear[13].guid=="base" and #S.OutfitList()==1)
    local sent=swaps
    group=2
    handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
    settle()
    assert(swaps==sent and gear[14].guid=="carrot","unbound talent changes must not cycle the riding set")
    group=1
    handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
    settle()
    ride(false)
    assert(S.SetRidingPins(S.Scan(S.Context()),{[13]="carrot"}))
    settle()
    -- A talent with a real binding first changes the baseline under the ride.
    S.DB().groups[2]={items={[13]={id=999,guid="group2"}},count=1,enabled=true}
    ride(true)
    group=2
    handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
    settle()
    assert(gear[13].guid=="carrot" and S.Originals()[13].guid=="group2")
    ride(false)
    assert(gear[13].guid=="group2" and gear[14].guid=="second")
    S.DB().groups[2]=nil
    gear[13],bag[3]=bag[3],gear[13]
    group=1
    handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
    settle()
    swaps=start
end
-- A portal can swallow the dismount event. Both combat flags can lag behind
-- the world and regen events, with no later event to drive the restore.
do
    local instance,inCombat,start=IsInInstance,UnitAffectingCombat,swaps
    ride(true)
    timed(function(advance)
        combat=true
        handler(nil,"PLAYER_REGEN_DISABLED")
        handler(nil,"PLAYER_LEAVING_WORLD")
        function IsInInstance() return true,"party" end
        handler(nil,"PLAYER_ENTERING_WORLD")
        mounted=false
        advance(.4)
        assert(gear[13].guid=="carrot" and swaps==start+1)
        combat=false
        function UnitAffectingCombat() return true end
        handler(nil,"PLAYER_REGEN_ENABLED")
        advance(.35)
        assert(gear[13].guid=="carrot" and swaps==start+1,"wait for combat to actually end")
        UnitAffectingCombat=inCombat
        advance(.6)
        assert(gear[13].guid=="base" and gear[14].guid=="second" and swaps==start+2,
            "restore the original trinket after a combat portal even without a dismount event")
        assert(not next(S.Originals()))
    end)
    IsInInstance,swaps=instance,start
end
-- An outgoing world can report empty equipment before the instance loads.
-- Do not treat that transient state as the player taking the carrot off.
do
    local instance,start=IsInInstance,swaps
    ride(true)
    timed(function(advance)
        combat=true
        handler(nil,"PLAYER_REGEN_DISABLED")
        handler(nil,"PLAYER_LEAVING_WORLD")
        local equipped=gear
        gear,mounted,combat={},false,false
        handler(nil,"PLAYER_REGEN_ENABLED")
        advance(.45)
        function IsInInstance() return true,"raid" end
        handler(nil,"PLAYER_ENTERING_WORLD")
        advance(.4)
        gear=equipped
        advance(.55)
        assert(gear[13].guid=="base" and swaps==start+2,"keep the original through the loading screen")
    end)
    IsInInstance,swaps=instance,start
end
-- The player can remain mounted inside a dungeon. Only the actual dismount
-- should trigger a restore, even if the equipment is still loading then.
do
    local instance,start=IsInInstance,swaps
    ride(true)
    timed(function(advance)
        combat=true
        handler(nil,"PLAYER_REGEN_DISABLED")
        handler(nil,"PLAYER_LEAVING_WORLD")
        function IsInInstance() return true,"party" end
        combat=false
        handler(nil,"PLAYER_ENTERING_WORLD")
        advance(.5)
        assert(gear[13].guid=="carrot" and swaps==start+1,"keep riding gear while still mounted inside")
        mounted=false
        gear[13].locked=true
        advance(.4)
        assert(gear[13].guid=="carrot" and swaps==start+1,"wait for the equipped slot to unlock")
        gear[13].locked=false
        handler(nil,"BAG_UPDATE_DELAYED")
        advance(.7)
        assert(gear[13].guid=="base" and swaps==start+2,"restore when the original becomes usable")
    end)
    IsInInstance,swaps=instance,start
end
-- The original trinket in the bag can unlock later than the equipped one.
do
    local start=swaps
    ride(true)
    timed(function(advance)
        handler(nil,"PLAYER_LEAVING_WORLD")
        mounted=false
        bag[1].locked=true
        handler(nil,"PLAYER_ENTERING_WORLD")
        advance(.45)
        assert(gear[13].guid=="carrot" and swaps==start+1)
        bag[1].locked=false
        advance(.55)
        assert(gear[13].guid=="base" and swaps==start+2,"unlocking the bag item must not require a second dismount")
    end)
    swaps=start
end
-- Enter the portal between sending a swap and its confirmation. The receipt
-- must survive, but a manual replacement during the next ride must win.
do
    local start=swaps
    timed(function(advance)
        mounted=true
        handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
        advance(.02)
        assert(S.Busy() and gear[13].guid=="carrot")
        handler(nil,"PLAYER_LEAVING_WORLD")
        advance(.25)
        mounted=false
        handler(nil,"PLAYER_ENTERING_WORLD")
        advance(.5)
        assert(gear[13].guid=="base" and swaps==start+2 and not next(S.Originals()))
    end)
    ride(true)
    timed(function(advance)
        handler(nil,"PLAYER_LEAVING_WORLD")
        mounted=false
        handler(nil,"PLAYER_ENTERING_WORLD")
        gear[13],bag[3]=bag[3],gear[13]
        handler(nil,"PLAYER_EQUIPMENT_CHANGED",13)
        advance(3)
        assert(gear[13].guid=="group2" and swaps==start+3 and not next(S.Originals()),
            "a delayed restore must never overwrite the player's manual choice")
    end)
    gear[13],bag[1],bag[3]=bag[1],bag[3],gear[13]
    swaps=start
end
-- Rechecking an unsent move is safe. A sent but rejected one must stop.
do
    local start=swaps
    ride(true)
    timed(function(advance)
        handler(nil,"PLAYER_LEAVING_WORLD")
        mounted,refused=false,true
        handler(nil,"PLAYER_ENTERING_WORLD")
        advance(3)
        assert(gear[13].guid=="carrot" and swaps==start+2 and S.Originals()[13].guid=="base",
            "do not send the rejected restore twice")
    end)
    refused=false
    S.Resume()
    settle()
    assert(gear[13].guid=="base" and swaps==start+3)
    swaps=start
end
assert(S.EnableSaved(pinKey,false))
ride(true)
assert(swaps==2 and #S.OutfitList()==0,"disabled pins must not be silently re-enabled")
ride(false)
assert(S.SetRidingPins(S.Scan(S.Context()),{[14]="carrot"}))
assert(S.Saved(pinKey).enabled and S.Saved(pinKey).items[14] and not S.Saved(pinKey).items[13] and #S.OutfitList()==1)
S.SetAutomatic(false)
ride(true)
assert(swaps==2,"manual mode never auto-equips the pin")
S.SetAutomatic(true)
settle()
assert(swaps==3 and gear[13].guid=="base" and gear[14].guid=="carrot")
ride(false)
assert(swaps==4 and gear[14].guid=="second")
-- A selected enemy can move into range without any target-change event.
do
    local attack,dead,player,read=UnitCanAttack,UnitIsDeadOrGhost,UnitIsPlayer,C_Item.IsItemInRange
    local near,valid,corpse,watch,probes=false,true,false,nil,0
    local hud,shown,notice=S.RefreshHUD
    function S.RefreshHUD() shown=S.HUDState().scene end
    function S.ShowSwapNotice(p) notice=p end
    function UnitCanAttack(_,unit) return unit=="target" and valid end
    function UnitIsPlayer(unit) return unit=="target" end
    function UnitIsDeadOrGhost(unit) return unit=="target" and corpse end
    function C_Item.IsItemInRange(id,unit)
        assert((id==9606 or id==9618) and unit=="target" and not combat)
        probes=probes+1
        return near
    end
    function C_Timer.NewTicker(interval,fn)
        assert(not watch and interval>=.05 and interval<=.15)
        watch={tick=fn,Cancel=function(self) assert(self==watch);watch=nil end}
        return watch
    end
    local start=swaps
    ride(true)
    assert(not watch and probes==0 and gear[14].guid=="carrot","active defense is opt-in")
    local secret=issecretvalue
    function issecretvalue(v) return v=="protected" end
    near="protected"
    assert(S.DefenseRange()==nil,"a hidden range cannot be treated as a distance")
    near,valid=false,"protected"
    assert(S.DefenseRange()==nil,"hidden attackability cannot end the hold")
    valid,corpse=true,"protected"
    assert(S.DefenseRange()==nil,"hidden target state must not trigger a swap")
    issecretvalue,corpse=secret,false
    timed(function(advance)
        S.SetActiveDefense(true)
        advance(.1)
        assert(watch and probes>0 and swaps==start+1,"watch a distant target without restoring")
        local n=0
        S.Scan=function(...) n=n+1;return realScan(...) end
        for i=1,5 do watch.tick();advance(.1) end
        assert(n==0,"range polling should not rescan gear")
        handler(nil,"PLAYER_TARGET_CHANGED")
        advance(.1)
        assert(n==0,"switching between distant targets must only recheck range")
        S.Scan=realScan
        near=true
        watch.tick()
        advance(.020)
        assert(swaps==start+2 and gear[14].guid=="second" and mounted,"restore before dismount")
        advance(.1)
        assert(not next(S.Originals()) and S.HUDState().scene=="主动防御")
        assert(notice.restore and notice.activeDefense and shown=="主动防御")
        handler(nil,"BAG_UPDATE_DELAYED")
        advance(.4)
        near=false
        watch.tick()
        advance(1.8)
        near=true
        watch.tick()
        advance(.4)
        assert(swaps==start+2,"do not flap at the range boundary")
        near=nil
        watch.tick()
        advance(2.1)
        watch.tick()
        assert(swaps==start+2,"unknown distance must not cancel protection")
        near=false
        watch.tick()
        advance(2.1)
        watch.tick()
        advance(.15)
        assert(gear[14].guid=="carrot" and swaps==start+3,"resume only after two clear seconds")
        valid=false
        near=true
        handler(nil,"PLAYER_TARGET_CHANGED")
        advance(.1)
        assert(not watch and gear[14].guid=="carrot","ignore friendly targets")
        valid,corpse=true,true
        handler(nil,"PLAYER_TARGET_CHANGED")
        advance(.1)
        assert(not watch and gear[14].guid=="carrot","ignore dead targets")
        corpse=false
        handler(nil,"PLAYER_TARGET_CHANGED")
        advance(.1)
        assert(watch and gear[14].guid=="second","immediately handle a new close target")
        mounted=false
        handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
        advance(.15)
        assert(not watch and gear[14].guid=="second")
        mounted=true
        handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
        advance(.15)
        assert(watch and swaps==start+4,"mounting beside a target must not briefly equip riding gear")
        assert(shown=="主动防御","show the protective state even when no gear move was needed")
        S.SetActiveDefense(false)
        advance(.15)
        assert(not watch and gear[14].guid=="carrot")
        near=false
        S.SetActiveDefense(true)
        advance(.1)
        combat,near=true,true
        handler(nil,"PLAYER_REGEN_DISABLED")
        advance(.5)
        assert(not watch and gear[14].guid=="carrot","stop watching during combat")
        combat=false
        handler(nil,"PLAYER_REGEN_ENABLED")
        advance(.15)
        assert(watch and gear[14].guid=="second","recheck a nearby target on leaving combat")
        valid=false
        handler(nil,"PLAYER_TARGET_CHANGED")
        advance(2.1)
        watch.tick()
        advance(.15)
        assert(not watch and gear[14].guid=="carrot","release and stop polling after clearing the target")
        valid=true
        S.SetAutomatic(false)
        S.SetActiveDefense(true)
        advance(.5)
        assert(not watch and gear[14].guid=="carrot","manual mode must ignore nearby targets")
        S.SetActiveDefense(false)
    end)
    ride(false)
    assert(gear[14].guid=="second" and not watch)
    S.SetAutomatic(true)
    settle()
    -- An attackable creature closes the gap between two slot confirmations.
    local creature,name=UnitCreatureType,UnitName
    function UnitIsPlayer() return false end
    function UnitCreatureType() return "野兽",1 end
    function UnitName() return "测试目标" end
    assert(S.SetRidingPins(S.Scan(S.Context()),{[13]="carrot",[14]="rose"}))
    settle()
    timed(function(advance)
        local before=swaps
        near,mounted=false,true
        S.SetActiveDefense(true)
        handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
        advance(.02)
        assert(watch and S.Busy() and gear[13].guid=="carrot")
        near=true
        advance(.18)
        assert(swaps==before+2 and gear[13].guid=="base" and gear[14].guid=="second")
        assert(notice.restore and notice.activeDefense and not next(S.Originals()))
        mounted=false
        handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
        advance(.2)
        S.SetActiveDefense(false)
    end)
    assert(not watch)
    UnitCreatureType,UnitName=creature,name
    UnitCanAttack,UnitIsDeadOrGhost,UnitIsPlayer,C_Item.IsItemInRange=attack,dead,player,read
    S.RefreshHUD,S.ShowSwapNotice=hud,nil
    C_Timer.NewTicker=nil
    swaps=start
end
assert(S.RemoveSaved(pinKey) and not profile.pins.mount)
ride(true)
assert(swaps==4 and not S.Saved(pinKey))
swaps=0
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
timed(function(advance)
    handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
    handler(nil,"PLAYER_TALENT_UPDATE")
    handler(nil,"BAG_UPDATE_DELAYED")
    advance(.020)
    assert(swaps==5 and gear[14].guid=="group2","equip next frame once the new group is active")
end)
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
S.SetAutomatic(true)
settle()
-- The first of two pieces is still awaiting confirmation at dismount.
-- It should be restored without ever sending the second request.
timed(function(advance)
    local old13,old14=gear[13].guid,gear[14].guid
    mounted=true
    handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
    advance(.020)
    assert(S.Busy() and swaps==start+3)
    mounted=false
    handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
    advance(.090)
    assert(swaps==start+4 and gear[13].guid==old13 and gear[14].guid==old14,"restore promptly on a quick dismount")
end)
assert(not next(S.Originals()))
start=start+2
-- Some clients report the display change before the mount flag flips, or
-- leave the combat flag set for the first frame after leaving lockdown.
timed(function(advance)
    handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
    advance(.04)
    assert(swaps==start+2)
    mounted=true
    advance(.25)
    assert(swaps==start+4 and not S.Busy(),"a late mount flag should not lose the swap")
    combat=true
    mounted=false
    handler(nil,"PLAYER_MOUNT_DISPLAY_CHANGED")
    advance(.05)
    assert(swaps==start+4)
    combat=false
    local inCombat=UnitAffectingCombat
    UnitAffectingCombat=function() return true end
    handler(nil,"PLAYER_REGEN_ENABLED")
    advance(.04)
    assert(swaps==start+4)
    UnitAffectingCombat=inCombat
    advance(.25)
    assert(swaps==start+6 and not next(S.Originals()),"resume when the combat flag clears")
end)
start=start+4
-- Disabling automatic riding puts the original pieces back once.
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
do
    local info=C_Container.GetContainerItemInfo
    local size=C_Container.GetContainerNumSlots
    local reads=0
    bag[5]=item(705,"other")
    C_Container.GetContainerNumSlots=function()return 5 end
    C_Container.GetContainerItemID=function(_,i)return bag[i] and bag[i].id end
    C_Container.GetContainerItemInfo=function(b,i)
        if i==5 then reads=reads+1 end
        return info(b,i)
    end
    ask.onAccept(true)
    settle()
    assert(reads==0,"auto special outfit must skip unrelated bag item details")
    C_Container.GetContainerItemID=nil
    C_Container.GetContainerItemInfo,C_Container.GetContainerNumSlots=info,size
    bag[5]=nil
end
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
do
    local count=swaps
    local other=S.DB().groups[2]
    local changes={[14]={id=999,guid="group2"}}
    assert(S.SaveInactive(S.Scan(S.Context()),1,S.DB().groups[1],changes,"主天赋",123))
    settle()
    assert(gear[14].guid=="second" and swaps==count and S.DB().groups[2]==other)
    group=1;handler(nil,"ACTIVE_TALENT_GROUP_CHANGED");settle()
    assert(gear[14].guid=="group2" and swaps==count+1)
    group=2;handler(nil,"ACTIVE_TALENT_GROUP_CHANGED");settle()
    assert(gear[14].guid=="second" and swaps==count+2)
end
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
-- After login, C-key sets may be enumerated under different numeric IDs.
-- An empty first list must not make both saved outfits disappear.
do
    local first,second=S.DB().groups[1],S.DB().groups[2]
    local earlier=notices
    notices={}
    local before=swaps
    local list=C_EquipmentSet.GetEquipmentSetIDs
    first.copies={[14]={id=999,guid="group2"}}
    local function activate(n)
        group=n
        handler(nil,"ACTIVE_TALENT_GROUP_CHANGED")
        settle()
        assert(gear[14].guid==(n==1 and "group2" or "second"),"wrong outfit for talent "..n)
    end
    sets[0],sets[1]=sets[1],sets[0]
    handler(nil,"PLAYER_ENTERING_WORLD");settle()
    assert(S.Saved("group:1")==first and S.Saved("group:2")==second,"reconcile both native IDs by name")
    assert(first.id==1 and second.id==0)
    activate(1)
    activate(2)
    local native=sets
    sets={}
    C_EquipmentSet.GetEquipmentSetIDs=function() return {} end
    handler(nil,"PLAYER_ENTERING_WORLD");settle()
    assert(S.Saved("group:2")==second and S.Saved("group:1")==first,"keep the last verified outfits available")
    local preview=S.InactivePlan(S.Scan(S.Context()),first)
    assert(not preview.blocked[1] and preview.changes[14].guid=="group2")
    activate(1)
    assert(not next(sets) and S.HUDState().activeKey=="group:1","local recovery must not edit C-key sets")
    -- The list comes back without an EQUIPMENT_SETS_CHANGED event.
    sets=native
    C_EquipmentSet.GetEquipmentSetIDs=list
    sets[0],sets[1]=sets[1],sets[0]
    activate(2)
    assert(first.id==0 and second.id==1 and not S.TalentBackup(second))
    assert(swaps==before+4 and S.DB().groups[1]==first and S.DB().groups[2]==second)
    assert(#notices==4)
    notices=earlier
end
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
timed(function(advance)
    assert(S.Run(flightPlan,true,false))
    handler(nil,"PLAYER_EQUIPMENT_CHANGED",14)
    advance(1.9)
    assert(S.Busy() and swaps==initial+3,"keep waiting for a slow server without resending the move")
    advance(.10)
    assert(not S.Busy(),"an unconfirmed move must still time out")
end)
assert(#notices==3,"a rejected move must not display success")
print("scenarios_swap_spec: ok")
