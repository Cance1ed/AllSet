-- The minimap switch must work with LibDBIcon and with the built-in button.
local function noop() end
local function region()
    return setmetatable({shown=true,scripts={}},{__index=function(_,k)
        if k=="CreateTexture" then return function() return region() end end
        return noop
    end})
end
local function frame()
    local f=region()
    f.SetScript=function(self,k,fn) self.scripts[k]=fn end
    f.SetShown=function(self,on) self.shown=on and true or false end
    return f
end
local function upvalue(fn,wanted)
    for i=1,200 do
        local name,value=debug.getupvalue(fn,i)
        if name==wanted then return value end
        if not name then return end
    end
end
SlashCmdList={}
local function client(db,lib)
    local created={}
    CreateFrame=function(_,name) local f=frame();if name then created[name]=f end;return f end
    Minimap=frame()
    LibStub=lib and {GetLibrary=function(_,name)
        if name=="LibDataBroker-1.1" then return {NewDataObject=function(_,_,o) return o end} end
        return lib
    end} or nil
    AllSetDB=db
    local G={Tabs={},EnsurePrepDB=function() return db end}
    G.UI=setmetatable({P={},HEX={}},{__index=function() return noop end})
    G.Modules={}
    assert(loadfile("Window.lua"))("AllSet",G)
    assert(upvalue(G.InitUI,"EnsureMinimapButton"))()
    return G,created.AllSetMinimapButton
end

local db={showMinimapButton=true}
local G,button=client(db)
assert(button.shown)
db.showMinimapButton=false;G.ApplyMinimapButton()
assert(not button.shown)
db.showMinimapButton=true;G.ApplyMinimapButton()
assert(button.shown)
G,button=client({showMinimapButton=false})
assert(not button.shown,"stay hidden after a reload")

local function icons()
    return {
        IsRegistered=function(self) return self.data~=nil end,
        Register=function(self,_,_,data) self.data,self.shown=data,not data.hide end,
        Show=function(self) self.shown=true end, Hide=function(self) self.shown=false end,
    }
end
local lib=icons()
db={showMinimapButton=true,minimap={minimapPos=90}}
G,button=client(db,lib)
assert(lib.shown and not button and db.minimap.minimapPos==90)
db.showMinimapButton=false;G.ApplyMinimapButton()
assert(not lib.shown and db.minimap.hide==true)
lib=icons()
client(db,lib)
assert(not lib.shown and db.minimap.minimapPos==90,"stay hidden after a reload")
print("PASS: minimap button switch with and without LibDBIcon")
