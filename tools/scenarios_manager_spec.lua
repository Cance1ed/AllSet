-- Mock only the Blizzard boundary. All binding, comparison, set reads and
-- writes go through the same public functions as the live talent page.
local db={groups={}}
local ctx={group=1,floor=0}
local busy,combat,clock=false,false,0
local S={slotIndex={[1]=1,[5]=2,[13]=3},DB=function()return db end,
    Group=function()return 1 end,Busy=function()return busy end,Originals=function()return {} end,
    Eligible=function()return true end,Score=function()return 0 end}
AllSetCore={Scenarios=S,inventorySlots={1,5,13},shortSlots={"头","胸","饰品"}}
local hat={id=91,guid="hat",slot=1,name="帽子"}
local chest={id=92,guid="shirt",slot=5,name="衣服"}
local other={id=93,guid="other",bag=0,index=1,name="背包帽子"}
local worn={[1]=hat,[5]=chest}
local inv={ctx=ctx,worn=worn,owned={[91]={hat},[92]={chest},[93]={other}},byGuid={hat=hat,shirt=chest,other=other}}
function GetInventoryItemID(_,slot) return worn[slot] and worn[slot].id end
ItemLocation={CreateFromEquipmentSlot=function(_,slot)return worn[slot] end}
C_Item={GetItemGUID=function(loc)return loc.guid end,IsLocked=function(loc)return loc.locked end}
function InCombatLockdown()return combat end
function GetTime()return clock end
local sets={[0]={name="战斗",icon=333,items={[1]=93,[5]=94},ignored={[5]=true}}}
local draft={[1]=true,[15]=true}
local writes,fail=0,false
local function commit(s)
    writes=writes+1
    if fail then error("client error") end
    s.items,s.ignored,s.equipped={},{},true
    for slot=1,19 do
        if draft[slot] then s.ignored[slot]=true
        elseif worn[slot] then s.items[slot]=worn[slot].id end
    end
end
C_EquipmentSet={
    GetEquipmentSetIDs=function()local ids={};for id in pairs(sets)do ids[#ids+1]=id end;return ids end,
    GetEquipmentSetID=function(name)for id,s in pairs(sets)do if s.name==name then return id end end end,
    GetEquipmentSetInfo=function(id)
        local s=sets[id]
        if s then return s.name,s.icon,id,s.equipped==true,2,1,1,0,0 end
    end,
    GetIgnoredSlots=function(id)return sets[id].ignored end,
    GetItemIDs=function(id)return sets[id].items end,
    IsSlotIgnoredForSave=function(slot)return not not draft[slot] end,
    IgnoreSlotForSave=function(slot)draft[slot]=true end,
    UnignoreSlotForSave=function(slot)draft[slot]=nil end,
    CreateEquipmentSet=function(name,icon)
        local s={name=name,icon=tonumber(icon)}
        commit(s)
        sets[1]=s
    end,
    SaveEquipmentSet=function(id)commit(sets[id]) end,
    UseEquipmentSet=function()error("must use normal safety checks") end,
}
dofile("AllSet_Scenarios/Planner.lua")
dofile("AllSet_Scenarios/Talents.lua")
dofile("AllSet_Scenarios/EquipmentManager.lua")
dofile("AllSet_Scenarios/Outfits.lua")
local rows=S.ManagerSets()
assert(#rows==1 and rows[1].name=="战斗" and rows[1].id==0 and rows[1].icon==333)
assert(not S.BindGroup(ctx,0,"旧方案") and not db.groups[1])
assert(S.BindGroup(ctx,0,"战斗"))
local first=db.groups[1]
assert(first.enabled and S.GroupPlan(inv).count==1)
S.TalentGroupInfo=function(group)return {available=group==2} end
-- ID 0 is a valid native set. Pausing an outfit does not give up its binding.
local bound,conflict=S.BindGroup(ctx,0,"战斗",2)
assert(not bound and conflict:find("天赋 1") and not db.groups[2] and db.groups[1]==first)
first.enabled=false
assert(not S.BindGroup(ctx,0,"战斗",2) and not db.groups[2])
first.enabled=true
sets[7]={name="副本",icon=334,items={[1]=91},ignored={}}
assert(S.BindGroup(ctx,7,"副本",2))
assert(not S.BindGroup(ctx,7,"副本",1) and db.groups[1]==first)
assert(not S.BindGroup(ctx,0,"战斗",2) and db.groups[2].id==7 and writes==0)
do
    -- A shared binding made by an older release must keep both outfits.
    local separate,read=db.groups[2],C_EquipmentSet.GetItemIDs
    local legacy={id=0,name="战斗",icon=888,enabled=true,copies={[1]={id=93,guid="other"}}}
    db.groups[2]=legacy
    C_EquipmentSet.GetItemIDs=function() return nil end
    S.CheckTalentBindings()
    assert(db.groups[2]==legacy and db.groups[1]==first and writes==0)
    local ok,why,token=S.SaveGroup(inv,1)
    assert(not ok and not token and why:find("天赋 2") and writes==0)
    C_EquipmentSet.GetItemIDs=read
    S.CheckTalentBindings()
    local split=db.groups[2]
    assert(split~=legacy and not split.id and split.pendingSync and split.enabled,"split old shared set")
    assert(split.items[1].guid=="other" and split.count==1 and not split.items[5])
    assert(split.icon==333 and split.label~="战斗" and db.groups[1]==first and writes==0)
    S.CheckTalentBindings()
    assert(db.groups[2]==split,"split only once")
    db.groups[2]=separate
end
assert(S.CaptureGroup(inv,2).items[1].guid=="hat" and db.groups[1]==first)
local second=db.groups[2]
S.TalentGroupInfo=function()return {available=false} end
assert(not S.BindGroup(ctx,0,"战斗",2) and not S.SaveGroup(inv,2))
assert(not S.SaveGroup(inv,3) and not S.BindGroup(ctx,0,"战斗",3))
assert(db.groups[2]==second and db.groups[1]==first)
db.groups[2],sets[7]=nil,nil
assert(S.GroupPlan(inv) and db.groups[1].enabled==true)
local plan=S.BindingPlan(inv,db.groups[1],{manual=true,permanent=true})
assert(plan.count==1 and plan.changes[1].guid=="other" and not plan.boundItems[5])
db.groups[1].enabled=true
assert(S.GroupPlan(inv).count==1)
assert(not S.ExportGroup(ctx,nil,nil,"复制") and writes==0)
assert(S.SaveGroup(inv,1,"近战",444,nil,true))
assert(db.groups[1].enabled and db.groups[1].id==1 and db.groups[1].name=="近战")
assert(S.GroupPlan(inv).count==0)
assert(sets[1].name=="近战" and sets[1].icon==444 and sets[1].items[1]==91 and sets[1].items[5]==92)
assert(sets[1].ignored[13] and sets[1].ignored[4] and sets[1].ignored[19])
assert(not S.ExportGroup(ctx) and writes==1)
local function checkDraft()
    for slot=1,19 do assert((draft[slot]==true)==(slot==1 or slot==15)) end
end
checkDraft()
-- A new binding or Save As can target an existing C-key set by name.
-- The set limit only applies to creation. A stale confirmation must never
-- fall through to creating a set or overwriting a different one.
local oldLimit=MAX_EQUIPMENT_SETS_PER_PLAYER
MAX_EQUIPMENT_SETS_PER_PLAYER=2
local previous=db.groups[1]
local originalName=sets[0].name
sets[0].name="Test1"
local before=writes
do
    local _,_,pending=S.SaveGroup(inv,1,"test1",777,nil,true)
    assert(pending and pending.id==0)
    db.groups[2]={id=0,name="Test1",enabled=false,copies={[1]={id=93,guid="other"}}}
    local ok,why,token=S.SaveGroup(inv,1," test1 ",777,pending,true)
    assert(not ok and why:find("天赋 2") and not token and writes==before,"recheck owner on confirmation")
    ok,why,token=S.SaveGroup(inv,1," TEST1 ",777,nil,true)
    assert(not ok and why:find("天赋 2") and not token,"no overwrite prompt for another group's set")
    ok,why,token=S.ExportGroup(ctx,0)
    assert(not ok and why:find("天赋 2") and not token)
    assert(db.groups[1]==previous and db.groups[2].copies[1].guid=="other" and writes==before)
    db.groups[2]=nil
end
local accepted,description,overwrite=S.SaveGroup(inv,1," test1 ",777,nil,true)
assert(not accepted and overwrite and description:find("Test1") and overwrite.id==0 and writes==before)
assert(db.groups[1]==previous and not S.SaveGroup(inv,1,"新名称",777,nil,true))
overwrite=select(3,S.SaveGroup(inv,1,"test1",777,nil,true))
sets[0].name="已更名"
MAX_EQUIPMENT_SETS_PER_PLAYER=oldLimit
assert(not S.SaveGroup(inv,1,"test1",777,overwrite,true) and writes==before)
sets[0].name="Test1"
overwrite=select(3,S.SaveGroup(inv,1,"test1",777,nil,true))
assert(not S.SaveGroup(inv,1,"近战",777,overwrite,true) and writes==before)
overwrite=select(3,S.SaveGroup(inv,1,"test1",777,nil,true))
assert(S.SaveGroup(inv,1,"test1",777,overwrite,true))
assert(writes==before+1 and db.groups[1].id==0 and db.groups[1].name=="Test1" and db.groups[1].enabled)
assert(db.groups[1].icon==333 and sets[0].ignored[5] and sets[0].items[1]==hat.id)
assert(not S.SaveGroup(inv,1,"test1",777,overwrite,true) and writes==before+1)
checkDraft()
sets[0].name,db.groups[1]=originalName,previous
sets[0].items,sets[0].ignored,sets[0].equipped={[1]=93,[5]=94},{[5]=true},nil
-- The player swapped a real item and presses Save once. Confirm the existing
-- C-key set is changed, not a private detached snapshot.
local newHat={id=101,guid="new",slot=1,name="新帽子"}
local originalBinding=db.groups[1]
worn[1]=newHat
local saved,msg,update=S.SaveGroup(inv,1)
assert(not saved and update and msg:find("近战") and db.groups[1]==originalBinding)
assert(S.SaveGroup(inv,1,nil,nil,update))
assert(sets[1].items[1]==101 and db.groups[1].id==1 and db.groups[1].enabled)
assert(not S.SaveGroup(inv,1,nil,nil,update),"never reuse a confirmation")
worn[1]=hat
update=select(3,S.SaveGroup(inv,1))
assert(S.SaveGroup(inv,1,nil,nil,update))
checkDraft()
writes=1
sets[0].items[13]=95
local ok,message,token=S.ExportGroup(ctx,0)
assert(not ok and message:find("战斗") and token and writes==1)
assert(message:find("另有 1 个部位") and message:find("忽略"))
assert(not S.ExportGroup(ctx,0,true) and writes==1)
token=select(3,S.ExportGroup(ctx,0))
sets[0].items[1]=99
assert(not S.ExportGroup(ctx,0,token) and writes==1)
token=select(3,S.ExportGroup(ctx,0))
clock=clock+60
assert(not S.ExportGroup(ctx,0,token) and writes==1)
token=select(3,S.ExportGroup(ctx,0))
assert(S.ExportGroup(ctx,0,token) and writes==2)
assert(sets[0].items[1]==91 and sets[0].ignored[5] and sets[0].ignored[13] and sets[0].icon==333)
assert(not S.ExportGroup(ctx,0,token) and writes==2)
checkDraft()
combat=true;assert(not S.ExportGroup(ctx,nil,nil,"新方案"));combat=false
busy=true;assert(not S.ExportGroup(ctx,nil,nil,"新方案"));busy=false
hat.guid="duplicate";assert(not S.ExportGroup(ctx,nil,nil,"新方案"));hat.guid="hat"
hat.locked=true;assert(not S.ExportGroup(ctx,nil,nil,"新方案"));hat.locked=false
assert(writes==2)
-- The talent snapshot remains independent of the destination set name. A
-- game-side edit or ignored-slot API error must never cause a partial export.
assert(not S.ExportGroup({group=2},nil,nil,"副天赋") and writes==2)
local originalRead=C_EquipmentSet.GetItemIDs
C_EquipmentSet.GetItemIDs=function()error("not loaded")end
assert(not S.ExportGroup(ctx,0) and writes==2)
C_EquipmentSet.GetItemIDs=originalRead
local originalIgnore=C_EquipmentSet.IgnoreSlotForSave
C_EquipmentSet.IgnoreSlotForSave=function(slot)
    if slot==13 then error("invalid slot") end
    originalIgnore(slot)
end
assert(not S.ExportGroup(ctx,nil,nil,"副天赋") and writes==2)
C_EquipmentSet.IgnoreSlotForSave=originalIgnore
checkDraft()
local originalLookup=C_EquipmentSet.GetEquipmentSetID
C_EquipmentSet.GetEquipmentSetID=function()error("invalid name")end
assert(not S.ExportGroup(ctx,nil,nil,"不可用名称") and writes==2)
C_EquipmentSet.GetEquipmentSetID=originalLookup
fail=true
assert(not S.ExportGroup(ctx,nil,nil,"新方案") and writes==3)
checkDraft()
fail=false
assert(S.BindGroup(ctx,0,sets[0].name))
sets[0].icon=54321
assert(S.ExportGroup(ctx,nil,nil,"角色方案副本"))
assert(sets[1].icon==54321,"new copy must use the native icon even when the HUD is inactive")
checkDraft()
-- Delayed native readback must never issue a second write or replace the
-- binding before the client reports the new set.
local timers,visible={},false
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
S.Notify=function()end
S.Queue=function()end
C_EquipmentSet.GetEquipmentSetID=function(name)
    if not visible and name=="延迟" then return nil end
    return originalLookup(name)
end
local prior,count=db.groups[1],writes
assert(S.SaveGroup(inv,1,"延迟",444,nil,true)==nil)
assert(S.SavingTalent() and db.groups[1]==prior and writes==count+1)
assert(not S.SaveGroup(inv,1,"延迟",444,nil,true) and writes==count+1)
S.TalentGroupInfo=function()return {available=true} end
assert(not S.BindGroup(ctx,1,"延迟",2) and not db.groups[2],"do not claim a pending write")
visible=true
table.remove(timers,1)()
assert(not S.SavingTalent() and db.groups[1].name=="延迟" and db.groups[1].enabled and writes==count+1)
prior=db.groups[1]
local create=C_EquipmentSet.CreateEquipmentSet
C_EquipmentSet.CreateEquipmentSet=function()end
assert(S.SaveGroup(inv,1,"静默失败",444,nil,true)==nil)
for i=1,11 do table.remove(timers,1)() end
assert(not S.SavingTalent() and db.groups[1]==prior and #timers==0)
checkDraft()
db.groups[2]={id=0,name=sets[0].name,enabled=true,icon=333}
local readIDs=C_EquipmentSet.GetEquipmentSetIDs
C_EquipmentSet.GetEquipmentSetIDs=function()error("temporarily unavailable")end
S.CheckTalentBindings()
assert(S.Saved("group:1")==prior and #S.OutfitList()==2)
C_EquipmentSet.GetEquipmentSetIDs=readIDs
local original=sets
sets={[0]={name="另一个方案",icon=111}}
S.CheckTalentBindings()
assert(not S.Saved("group:1") and not S.Saved("group:2") and #S.OutfitList()==0)
assert(not S.GroupPlan(inv) and db.groups[1]==prior and db.groups[2].icon==original[0].icon)
sets=original
S.CheckTalentBindings()
assert(S.Saved("group:1")==prior and S.Saved("group:2"))
C_EquipmentSet.CreateEquipmentSet=create
sets={}
S.CheckTalentBindings()
local oldWrites=writes
assert(S.SaveGroup(inv,1))
assert(writes==oldWrites+1 and S.Saved("group:1").name==prior.name and sets[1].icon==prior.icon)
assert(not S.Saved("group:2"))
-- Another set reuses the missing second group's ID with a different name.
sets[0]={name="新的套装",icon=555,items={},ignored={}}
S.CheckTalentBindings()
assert(not S.Saved("group:2") and S.Saved("group:1").enabled)
-- A saved edit of the opposite group is immediately usable. Syncing after
-- activation must not add unrelated clothing or write a different copy.
local beforeSync=writes
S.TalentGroupInfo=function() return {available=true} end
local altPrior=db.groups[2]
local edit={[1]={id=93,guid="other"}}
assert(S.SaveInactive(inv,2,altPrior,edit,"副天赋",666))
assert(db.groups[2].enabled and db.groups[2].pendingSync and writes==beforeSync)
assert(not S.SaveInactive(inv,2,altPrior,edit,"过期",666))
local base=db.groups[1]
ctx.group=2
S.Group=function() return ctx.group end
assert(S.GroupPlan(inv).changes[1].guid=="other")
assert(not S.SaveGroup(inv,2,"副天赋",666,nil,false,true) and writes==beforeSync)
worn[1],other.slot,other.bag,other.index=other,1,nil,nil
local pendingSync=db.groups[2]
local synced,why,confirm=S.SaveGroup(inv,2,base.name,666,nil,false,true)
assert(not synced and why:find("天赋 1") and not confirm and writes==beforeSync)
assert(db.groups[2]==pendingSync and db.groups[1]==base and pendingSync.pendingSync)
sets={}
assert(S.SaveGroup(inv,2,"副天赋",666,nil,false,true))
assert(writes==beforeSync+1 and sets[1].items[1]==93 and sets[1].ignored[5] and db.groups[1]==base)
assert(db.groups[2].id==1 and not db.groups[2].pendingSync)
-- Native imports can lack instance GUIDs. Split without an extra write,
-- then resolve a single verified worn copy when syncing to a new set.
sets={[0]={name="天赋 2",icon=555,items={[1]=93,[5]=94},ignored={[5]=true}}}
db.groups={{id=0,name="天赋 2",enabled=true},{id=0,name="天赋 2",enabled=false}}
S.CheckTalentBindings()
local copy=db.groups[2]
assert(copy.pendingSync and not copy.enabled and copy.label~="天赋 2" and not copy.items[1].guid)
inv.owned[93][2]={id=93,guid="ambiguous"}
assert(not S.SaveGroup(inv,2,copy.label,copy.icon,nil,false,true))
assert(writes==beforeSync+1 and db.groups[2]==copy)
inv.owned[93][2]=nil
assert(S.SaveGroup(inv,2,copy.label,copy.icon,nil,false,true))
assert(writes==beforeSync+2 and db.groups[1].id==0 and db.groups[2].id==1)
assert(db.groups[2].copies[1].guid=="other" and sets[1].ignored[5])
assert(not S.BindGroup(ctx,0,"天赋 2",2))
assert(S.RemoveSaved("group:1"))
assert(S.BindGroup(ctx,0,"天赋 2",2),"detaching the owner releases the set")
assert(db.groups[2].id==0 and not db.groups[1] and writes==beforeSync+2)
do
    local n=writes
    local v={id=0,name="战斗",enabled=true,icon=333,copies={[1]={id=93,guid="other"}}}
    db.groups={v}
    sets={[0]={name="新战斗",icon=444,items={[1]=93,[5]=94},ignored={[5]=true}}}
    S.CheckTalentBindings()
    assert(S.Saved("group:1")==v and v.name=="新战斗" and v.icon==444,"a rename must match all saved slots")
    sets[0].name="无关方案"
    sets[0].ignored={}
    S.CheckTalentBindings()
    assert(not S.Saved("group:1") and v.name=="新战斗","reused ID with different slots must not rebind")
    sets[2]={name="新战斗",icon=555,items={[1]=91},ignored={}}
    S.CheckTalentBindings()
    assert(not S.Saved("group:1") and v.id==0,"never follow an unrelated replacement by name alone")
    sets[2].items[1]=93
    sets[3]=sets[2]
    S.CheckTalentBindings()
    assert(not S.Saved("group:1"),"duplicate names must not select an arbitrary ID")
    sets[3]=nil
    db.groups[2]={id=2,name="新战斗",enabled=false}
    S.CheckTalentBindings()
    assert(not S.Saved("group:1") and v.id==0,"the other group's binding still owns its set")
    db.groups[2]=nil
    sets={}
    v.copies[1].guid=nil
    S.CheckTalentBindings()
    assert(not S.Saved("group:1"),"a partial snapshot must never guess the item instance")
    v={id=0,name="新战斗",enabled=false,copies={[1]={id=93,guid="other"}}}
    db.groups={v}
    S.CheckTalentBindings()
    assert(S.Saved("group:1")==v and not S.CanAutoUse({group=1},"group:1") and writes==n)
    sets[0]={name=v.name,icon=444,items={[1]=93},ignored={}}
    S.CheckTalentBindings("EQUIPMENT_SETS_CHANGED")
    assert(not S.TalentBackup(v) and S.Saved("group:1")==v)
    sets={}
    S.CheckTalentBindings("EQUIPMENT_SETS_CHANGED")
    S.CheckTalentBindings("PLAYER_ENTERING_WORLD")
    assert(not S.Saved("group:1") and not S.TalentBackup(v) and v.removed and writes==n)
    sets[0]={name=v.name,icon=444,items={[1]=93},ignored={}}
    S.CheckTalentBindings("EQUIPMENT_SETS_CHANGED")
    assert(S.Saved("group:1")==v and not v.removed and not v.enabled)
end
C_EquipmentSet=nil
assert(#S.ManagerSets()==0 and not S.ExportGroup(ctx))
print("scenarios_manager_spec: ok")
