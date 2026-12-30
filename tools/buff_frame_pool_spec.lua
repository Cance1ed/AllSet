-- Lua 5.1, real Catalog/Tracker/Display with a client that enforces native layout rules.
local now,combat,stats,fail,strict,frames
local function noop() end
local methods={}
local mt={__index=function(_,key)
    if methods[key] then return methods[key] end
    if key:match("^Set") or key:match("^Register") or key:match("^Enable") or key=="ClearAllPoints" or key=="HookScript" then return noop end
end}
local function object()return setmetatable({},mt)end
local function attempt(phase)
    if fail==phase then
        stats.errors=stats.errors+1
        error("mock "..phase)
    end
end
UIParent=object()
AuraContainerInbound={}
function GetTime()return now end
function UnitLevel()return 60 end
function UnitClass()return "德鲁伊","DRUID" end
function InCombatLockdown()return combat end
function RegisterStateDriver(f)f:Show()end
C_Item={GetItemIconByID=function(id)return id end}
C_Spell={GetSpellTexture=function(id)return id end}
function CreateFrame(kind,name,parent,template)
    if template=="SecureActionButtonTemplate" or kind=="AuraContainer" then assert(not combat) end
    if parent==UIParent and not name then
        attempt("view")
        stats.roots=stats.roots+1
    elseif kind=="AuraContainer" then
        attempt("feed")
        stats.feeds=stats.feeds+1
        parent.native=true
    elseif parent and parent.native then
        attempt("art")
        stats.arts=stats.arts+1
    end
    stats.frames=stats.frames+1
    local f=object()
    f.kind,f.name,f.parent,f.template=kind,name,parent,template
    if name then frames[name]=f end
    return f
end
function methods:CreateTexture() return object() end
function methods:Show()self.shown=true end
function methods:Hide()self.shown=false end
function methods:SetShown(b)self.shown=b end
function methods:SetAttribute(k,v)assert(not combat);self[k]=v end
function methods:SetAlpha(n)self.alpha=n end
function methods:SetText(s)self.text=s end
function methods:SetUnit()attempt("unit")end
function methods:GetFrameLevel()return 1 end
function methods:AddAuraSlot(key,kind,options)
    assert(not combat and key=="thorns" and kind=="HELPFUL")
    attempt("duration")
    options.initializeFrame(object())
end
function methods:SetPoint(_,anchor)
    if type(anchor)=="table" and anchor.kind=="AuraContainer" then
        if strict then assert(self.template and self.template:find("DisableUntrustedLayoutScriptsTemplate",1,true),"unsafe anchor") end
        attempt("anchor")
    end
end
function methods:AddAuraGroup(_,_,opts)
    assert(not combat)
    attempt("group")
    assert(not self.added,"duplicate group")
    self.added=true
    stats.groups=stats.groups+1
    opts.initializeFrame(object())
end
function methods:SetEnabled(on)if on then attempt("enable") end end
function methods:SetAuraGroupCandidateFilters()
    assert(not combat and self.added)
    attempt("filter")
    stats.filters=stats.filters+1
end
function methods:SetColorTexture()stats.paints=stats.paints+1 end
local function make(phase,restricted)
    now,combat,fail,strict,frames=100,false,phase,restricted,{}
    stats={roots=0,feeds=0,arts=0,frames=0,groups=0,filters=0,errors=0,paints=0}
    local G,B={UI={MakeLabel=object,RegisterSurface=noop,Accent=function()return 1,1,1 end}},{}
    AllSetCore,AllSetDB=G,{}
    assert(loadfile("Data_Prep.lua"))("AllSet",G)
    for _,file in ipairs({"Catalog","Tracker","Display"}) do
        assert(loadfile("AllSet_Buffs/"..file..".lua"))("AllSet_Buffs",B)
    end
    local rows={}
    for i=1,6 do
        rows[i]={key="buff"..i,group={category="职业",auras={1000+i}},spell=1000+i,state="active",label="增益"..i}
    end
    local function render(n)
        for i=1,n or 1 do now=now+5; B.Render(rows,{},false,false) end
    end
    return B,rows,render
end
for _,phase in ipairs({"feed","art","anchor","unit","group","enable","view","normal"}) do
    local B,rows,render=make(phase,true)
    render()
    local roots=stats.roots
    render(24)
    print(phase,"additional roots in 24 refreshes",stats.roots-roots,"errors",stats.errors)
    assert(stats.roots==roots,phase.." leaked "..(stats.roots-roots).." roots")
    local before,errors,paints=stats.frames,stats.errors,stats.paints
    render(720)
    assert(stats.frames==before and stats.errors==errors and stats.paints==paints,phase.." did extra work")
    if phase=="normal" then
        assert(stats.groups==6 and stats.arts==6 and stats.filters==0)
    else
        assert(errors>0 and errors<=18 and B.NativeReport():find("mock "..phase,1,true),phase.." diagnosis")
    end
    rows[1].state="missing"
    B.Render(rows,{rows[1]},false,false)
    local button=frames.AllSetBuffCombat.cells[1]
    assert(button.type1=="spell" and button.spell1==1001)
    combat=true
    for _,r in ipairs(rows)do r.state="unknown" end
    B.Render(rows,{},true,false,{})
    assert(button.spell1==1001 and stats.roots==roots)
    combat=false
    B.HideBars()
end
for _,phase in ipairs({"feed","art","unit","anchor","enable"}) do
    local B,rows,render=make(phase,true)
    render()
    local roots,errors=stats.roots,stats.errors
    fail=nil
    for i=1,50 do B.Render(rows,{},false,false) end
    assert(stats.errors==errors and stats.groups==(phase=="enable" and 6 or 0),"no immediate retry")
    render(8)
    assert(stats.roots==roots and stats.groups==6 and stats.feeds==6 and stats.arts==6,"reuse after "..phase)
    local total=stats.frames
    B.Render({rows[1]}, {},false,false)
    render(3)
    B.DB().combatAlerts=false
    render()
    B.DB().combatAlerts=true
    render()
    assert(stats.frames==total and stats.groups==6,"reuse across shrinking, expanding and disabling")
    rows[7]={key="extra",group={category="团队",auras={2000}},spell=2000,state="active",label="额外"}
    render(20)
    assert(stats.roots==roots+1 and stats.groups==7)
end
local B,rows,render=make("normal",true)
B.DB().combatAlerts=false
render(24)
assert(stats.roots==0 and stats.feeds==0)
-- A single failed filter must not affect other slots, replay stale art
-- for that key, or disable the normal combat supply action.
B.DB().combatAlerts=true
render()
rows[2].group.auras={903}
rows[2].spell=nil
rows[2].iconSpell=903
rows[2].state="missing"
rows[3].item,rows[3].spell,rows[3].count,rows[3].state=13446,nil,3,"missing"
fail="filter"
local due=B.Render(rows,{rows[2],rows[3]},false,false)
assert(due==now+5 and stats.errors==1 and B.NativeReport():find("槽位 2",1,true))
assert(B.NativeReport():find("就绪 5",1,true))
local button=frames.AllSetBuffCombat.cells[1]
assert(button.item1=="item:13446")
combat=true
rows[2].state="unknown"
now=now+6
assert(not B.Render(rows,{rows[3]},true,false,{}))
assert(stats.errors==1 and button.type1=="item" and button.item1=="item:13446")
assert(frames.AllSetBuffAlerts.cells[1].row.key==rows[2].key,"fallback reminder")
combat=false
assert(B.Render(rows,{},false,false)==now+30)
assert(stats.errors==2)
fail=nil
now=now+31
assert(not B.Render(rows,{},false,false))
assert(stats.filters==1 and stats.roots==6 and B.NativeReport():find("就绪 6",1,true))
B.HideBars()
render()
assert(stats.groups==6 and stats.roots==6 and B.NativeReport():find("就绪 6",1,true))
print("PASS: native indicator pool growth bounded, diagnostics, staged recovery and combat actions")

-- Duration support is optional. Repeated errors must never rebuild the combat
-- button or allocate a new clock for every aura event.
do
    local B=make("duration",true)
    local spell={key="thorns",label="荆棘术",group=B.byKey.thorns,spell=9910,state="soon",remaining=23}
    local list={spell}
    B.Render(list,list,false,false)
    local initial=stats.frames
    for i=1,744 do now=now+5;B.Render(list,list,false,false) end
    assert(stats.frames==initial and stats.errors==3 and B.NativeReport():find("Thorns:AddAuraSlot",1,true))
    local button=frames.AllSetBuffCombat.cells[1]
    combat=true
    spell.estimated,spell.remaining=true,22
    B.Render(list,list,true,false)
    assert(button.type1=="spell" and button.spell1==9910 and button.timer.text=="22s")
end
