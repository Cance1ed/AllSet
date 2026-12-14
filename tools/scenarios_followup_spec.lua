-- Exercise the actual scene event loop, serial completion and consent gating.
local scheduled,event,group,combat,shown,dialog,enabled= nil,nil,1,false,0,nil,true
local db={groups={[1]={enabled=true},[2]={enabled=true}},outfits={preset={enabled=true}},auto=true}
local worn=1
local tags,zone,gear,changed,unsafe,mount={}, "墓地","new",0,false,false
local S={Group=function()return group end,DB=function()return db end,
    Context=function()return {profileID=group.."/dps",group=group,zone=zone,tags=tags,profile={pins={}}}end,
    Scan=function(ctx)return {ctx=ctx} end, SceneLabel=function()return zone end,Conflict=function()end,
    Busy=function()return false end,Originals=function()return {} end}
AllSetCore={Scenarios=S,IsModuleEnabled=function()return enabled end,InvalidateSpecCache=function()end,
    inventorySlots={13},shortSlots={"饰品"},GetActiveTab=function()return "settings" end}
S.slotIndex={[13]=1}
function CreateFrame() return {SetScript=function(_,_,f)event=f end, RegisterEvent=function()end,UnregisterAllEvents=function()end} end
function UnitOnTaxi()return false end
function InCombatLockdown()return combat end
C_Timer={After=function(_,fn)scheduled=fn end}
local function drain()
    for _=1,8 do local fn=scheduled; scheduled=nil; if not fn then return end; fn() end
    error("event loop")
end
local function fire(name) event(nil,name or "BAG_UPDATE_DELAYED");drain() end
local function change() group=3-group;fire("ACTIVE_TALENT_GROUP_CHANGED") end
function S.ShowFollowup(opts)shown=shown+1;dialog=opts end
function S.HideFollowup()dialog=nil end
local function make(ctx)
    return {ctx=ctx,count=1,blocked={},warnings={},changes={[13]={name="测试饰品",guid=gear,before={guid="base"}}}}
end
function S.GroupPlan(inv)
    local p=make(inv.ctx);p.permanent=true;p.count=worn==group and 0 or 1;return p
end
function S.CanAutoUse()return true end
function S.AutomaticPlan(inv)
    local p=make(inv.ctx);p.mount=mount
    if unsafe then p.warnings={"命中不足"} end
    if not gear then p.count=0 end
    return p
end
function S.Execute(p)
    if p.permanent then worn=group else changed=changed+1 end
    S.OnSwapComplete(p)
    if p.permanent then S.Queue() end
    return true
end
dofile("AllSet_Scenarios/Riding.lua")
dofile("AllSet_Scenarios/Module.lua")
S.ApplyEnabled();drain()
tags.undead=true;change()
assert(shown==1 and changed==0 and dialog and dialog.count==1)
fire();assert(shown==1 and changed==0)
dialog.onCancel();fire()
assert(not dialog and not db.skipTalentPrompt and changed==0)
change();local old=dialog;assert(old)
gear="different";old.onAccept(true);drain()
assert(dialog and dialog~=old and changed==0 and not db.skipTalentPrompt)
combat=true;old=dialog;fire("PLAYER_REGEN_DISABLED")
assert(not dialog);old.onAccept(true);assert(changed==0)
combat=false;fire("PLAYER_REGEN_ENABLED")
assert(dialog);dialog.onAccept(true);drain()
assert(changed==1 and db.skipTalentPrompt and not dialog)
change();assert(changed==2 and not dialog)
db.skipTalentPrompt=false
mount,tags.mount=true,true;change()
assert(changed==3 and not dialog)
mount,tags.mount=false,nil
unsafe=true;change()
assert(changed==3 and not dialog)
unsafe=false;gear=nil;change()
assert(changed==3 and not dialog)
gear="ok";change()
assert(dialog)
local stale=dialog
S.SetAutomatic(false);drain()
stale.onAccept(true);drain()
assert(changed==3 and not dialog and not db.skipTalentPrompt)
-- A bound set can already be fully worn when delayed swap confirmation arrives.
db.auto=true
worn=3-group
change()
assert(dialog and changed==3)
local prev=dialog
zone="新区域";fire("ZONE_CHANGED")
assert(dialog and dialog~=prev and changed==3)
prev.onAccept(true);drain()
assert(not db.skipTalentPrompt and changed==3 and dialog)
dialog.onAccept(false);drain()
assert(not db.skipTalentPrompt and changed==4)
print("scenarios_followup_spec: ok")
