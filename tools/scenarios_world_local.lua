-- Optional integration test with real local data files, isolated from the game and saved variables.
local root=... or (arg and arg[1])
if not root then return end
local function zh() return "zhCN" end
local env={GetLocale=zh,ipairs=ipairs,pairs=pairs}
env._G=env
for package,count in pairs({ForeverDB=6,ForeverDB_Locales=12}) do
    for i=1,count do
        local file=root.."/"..package.."/"..package..(i>1 and "_"..i or "")..".lua"
        local chunk=assert(loadfile(file,"t",env))
        if setfenv then setfenv(chunk,env) end
        chunk()
    end
end
local G={}
AllSetCore,AllSetDB,ForeverDB,ForeverDBLocale=G,{},env.ForeverDB,env.ForeverDBLocale
GetLocale=zh
function UnitLevel() return 60 end
C_Item={}
assert(loadfile("Gear.lua"))("AllSet",G)
for _,file in ipairs({"Context","Catalog","ItemNames","SourceNames","RaidSources","BiS","World","Inventory","Planner","Guide"}) do
    dofile("AllSet_Scenarios/"..file..".lua")
end
local S=G.Scenarios
local data=assert(S.WorldIndex())
local total,combat,known,route=0,0,0,0
for id,item in pairs(data) do
    total=total+1
    if S.slotIndex[item.slot] then combat=combat+1 end
    if S.WorldSource(id) then route=route+1 end
    if S.Catalog[id] then known=known+1 end
end
local ctx={class="ROGUE",spec=G.GEAR_SPEC_BY_KEY["ROGUE:assassination"],tags={undead=true},mode="melee"}
function UnitClass() return ctx.class,ctx.class end
local inv={ctx=ctx,world=data,bis=S.ReadBiS(ctx.spec.key,ctx.class),bags={},owned={},byGuid={},worn={}}
local list=S.Guide(inv,nil,"","world")
assert(data[278203].name=="月织护腿" and data[289302].name=="奎尔塞拉")
assert(S.Guide(inv,nil,"月织护腿","all")[1].id==278203)
assert(S.Guide(inv,nil,"Moonwoven Leggings","world")[1].name=="月织护腿")
local cn=0
for _,row in ipairs(S.Guide(inv,nil,"","all")) do
    if row.name:match("^[%a]") then error("Unresolved English name: "..row.id.." "..row.name) end
    if not row.name:find("#") then cn=cn+1 end
end
print("Localized catalog entries",cn)
assert(#list==total, #list.." ~= "..total)
local seen={}
for _,r in ipairs(list) do
    assert(not seen[r.id] and data[r.id])
    seen[r.id]=true
end
local results=S.Guide(inv,nil,"银色复仇者","world")
assert(#results>=1 and results[1].id==13246)
local source=S.Source(results[1])
assert(source:find("5265") and source:find("5264") and source:find("银色黎明宝箱"))
local n=0
for _,spec in pairs(G.GEAR_SPEC_BY_KEY) do
    ctx.spec,ctx.class=spec,spec.class
    ctx.mode=spec.role=="spell" and "spell" or spec.class=="HUNTER" and "ranged" or "melee"
    for _,tag in ipairs({"mount","forest","undead","demon","desert"}) do
        S.Guide(inv,tag,"","goal")
    end
    n=n+1
end
print("World records",total,"combat",combat,"all sources or conditions",route,"catalog overlap",known,"profiles",n)
print("Argent Avenger",results[1].effect,source)
