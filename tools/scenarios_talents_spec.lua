-- Standalone Lua 5.1 coverage using the real whole-outfit validator.
local group, live, originals, busy = 1, {}, {}, false
local db = {groups={}}
local S = {
    slotIndex={[1]=1,[5]=2,[13]=3,[14]=4},
    DB=function() return db end,
    Group=function() return group end,
    Originals=function() return originals end,
    Busy=function() return busy end,
    Eligible=function() return true end,
    Score=function() return 0 end,
}
AllSetCore = {Scenarios=S, inventorySlots={1,5,13,14}, shortSlots={"头部","胸部","饰品1","饰品2"}}
C_Item = {GetItemGUID=function(loc) return loc.guid end}
ItemLocation = {CreateFromEquipmentSlot=function(_,slot) return live[slot] end}
function GetInventoryItemID(_,slot) return live[slot] and live[slot].id end
local set = {name="野外", id=0, ids={[1]=91,[5]=99,[13]=101}, ignored={[5]=true}}
C_EquipmentSet = {
    GetEquipmentSetInfo=function(id)
        if id==set.id then return set.name,0,id,set.equipped,2,0,2,set.lost or 0,1 end
    end,
    GetItemIDs=function(id) assert(id==set.id) return set.ids end,
    GetIgnoredSlots=function(id) assert(id==set.id) return set.ignored end,
    EquipmentSetContainsLockedItems=function() return set.locked end,
    GetItemLocations=function() error("do not read item locations on Forever") end,
    UseEquipmentSet=function() error("must go through outfit validation") end,
}
dofile("AllSet_Scenarios/Planner.lua")
dofile("AllSet_Scenarios/Talents.lua")

local function item(id,guid)
    return {id=id, guid=guid, name="test"..id}
end
local function inventory(gear,bags)
    local inv = {ctx={group=group,floor=0},worn=gear,byGuid={},owned={}}
    local function add(it)
        inv.byGuid[it.guid]=it
        inv.owned[it.id]=inv.owned[it.id] or {}
        table.insert(inv.owned[it.id],it)
    end
    live=gear
    for slot,it in pairs(gear) do it.slot=slot; add(it) end
    for n,it in ipairs(bags or {}) do it.bag,it.index=0,n; add(it) end
    return inv
end
local function blocked(inv,text)
    local p=S.GroupPlan(inv)
    assert(p and p.permanent and p.blocked[1] and p.blocked[1]:find(text,1,true),
        p and p.blocked[1] or "missing block")
end

-- Exact snapshots retain the chosen copy even when duplicates move.
local inv=inventory({[1]=item(91,"hat"),[13]=item(101,"ring-A")})
assert(S.GroupLabel(inv.ctx)=="未绑定" and not S.GroupPlan(inv))
db.groups[1]=assert(S.CaptureGroup(inv))
assert(db.groups[1].enabled)
assert(S.GroupLabel(inv.ctx):find("2 件",1,true))
assert(S.GroupPlan(inv).count==0)
inv=inventory({[1]=item(91,"hat"),[13]=item(100,"old")},{item(101,"ring-B"),item(101,"ring-A")})
local plan=S.GroupPlan(inv)
assert(plan.permanent and plan.count==1 and #plan.blocked==0)
assert(plan.changes[13].guid=="ring-A" and plan.changes[13].permanent)
assert(plan.changes[13].before.guid=="old")
inv=inventory({[1]=item(91,"hat")},{item(101,"ring-B")})
blocked(inv,"找不到指定装备")
inv=inventory({[1]=item(91,"hat"),[14]=item(101,"ring-A")})
blocked(inv,"其他部位")
originals[1]={}
assert(not S.CaptureGroup(inv))
blocked(inv,"还原")
originals={}
live={[1]=item(91,"different"),[14]=item(101,"ring-A")}
assert(not S.CaptureGroup(inv) and db.groups[1].items[1].guid=="hat")
busy=true
assert(not S.ClearGroup(inv.ctx) and not S.BindGroup(inv.ctx,0))
busy=false

-- A different talent group can bind a Blizzard set. Slot 5 is ignored.
group=2
assert(not S.CaptureGroup(inv))
inv=inventory({[1]=item(91,"hat"),[13]=item(100,"old")},{item(101,"ring-B")})
assert(not S.GroupPlan(inv) and not S.BindGroup(inv.ctx,5))
assert(S.BindGroup(inv.ctx,0) and S.GroupLabel(inv.ctx)=="野外")
assert(db.groups[2].enabled)
plan=S.GroupPlan(inv)
assert(plan.count==1 and plan.changes[13].guid=="ring-B" and not plan.blocked[1])
assert(db.groups[1].items[13].guid=="ring-A")
set.lost=1
blocked(inv,"缺少")
set.lost,set.locked=0,true
blocked(inv,"锁定")
set.locked=false
set.name="重命名"
blocked(inv,"重新绑定")
set.name="野外"
set.id=1
blocked(inv,"找不到")
set.id=0
inv=inventory({[1]=item(91,"hat")},{item(101,"ring-A"),item(101,"ring-B")})
blocked(inv,"多件")
inv=inventory({[1]=item(91,"hat")})
blocked(inv,"找不到指定装备")
set.equipped=true
assert(S.GroupPlan(inv).count==0)
set.equipped=false

-- The gameplay safety checks come from Planner.lua, not a custom fast path.
local old={id=7,name="套装",bonuses={[2]="效果"}}
inv=inventory({[1]=item(91,"hat"),[13]=item(100,"old")},{item(101,"ring-B")})
inv.worn[1].set, inv.worn[13].set=old,old
assert(S.GroupPlan(inv).warnings[1]:find("失去",1,true))
inv.byGuid["ring-B"].bindRisk=true
blocked(inv,"绑定")
assert(S.ClearGroup(inv.ctx) and not S.GroupPlan(inv) and db.groups[1])
group=1
assert(not S.CaptureGroup(inventory({})))
assert(S.ClearGroup({group=1}) and not next(db.groups))
print("scenarios_talents_spec: ok")
