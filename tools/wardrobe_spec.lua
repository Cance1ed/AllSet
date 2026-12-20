-- Deliberately deterministic fixtures for data loss, inspection races and model identity.
TEST_G = {Tabs={}, UI={}}
FIXTURE_DATA = {build="test",sources={
    [101]={1001,201,301,1,1,1,0}, [102]={1002,202,301,1,1,1,0},
    [103]={1003,203,303,1,1,1,0}, [104]={1004,204,301,3,3,1,0},
    [105]={1005,205,305,16,13,0,0}, [106]={1006,206,306,1,1,1,0},
    [107]={12974,207,307,16,13,7,0}, [108]={9424,208,307,16,13,7,0},
    [110]={20204,210,307,16,13,7,0},
    [112]={20206,212,312,16,17,6,0},
    [163612]={18583,68447,30934,16,13,7,0,1}, [163613]={18584,68448,30935,16,13,7,0,1},
}, models={[900]={[1]=301,[3]=999},[901]={[1]=303},[902]={[1]=998}},
similar={[301]={[1]={{303,2,75}}},[998]={[1]={{303,1,100},{301,3,50}}}}}
local frames, timers, menuHooks, hooks = {}, {}, {}, {}
TEST_FRAMES = frames
local clock, targetGUID = 20,"Player-A"
local labels = {[1001]="帽子甲",[1002]="帽子乙",[1003]="其他帽子",[1004]="同图肩部",[1005]="单手斧",[1006]="受限帽子"}
local sources = {
    [101]={itemID=1001,visualID=201,inventorySlot=1,isCollected=false,isValidSourceForPlayer=true},
    [102]={itemID=1002,visualID=202,inventorySlot=1,isCollected=true,isValidSourceForPlayer=true},
    [103]={itemID=1003,visualID=203,inventorySlot=1,isCollected=false,isValidSourceForPlayer=true},
    [104]={itemID=1004,visualID=204,inventorySlot=3,isCollected=true,isValidSourceForPlayer=true},
    [105]={itemID=1005,visualID=205,inventorySlot=16,isCollected=false,isValidSourceForPlayer=true},
    [106]={itemID=1006,visualID=206,inventorySlot=1,isCollected=true,isValidSourceForPlayer=false},
    [107]={itemID=12974,visualID=207,inventorySlot=13,isCollected=true,isValidSourceForPlayer=true},
    [108]={itemID=9424,visualID=208,inventorySlot=13,isCollected=false,isValidSourceForPlayer=false},
}
labels[12974], labels[9424], labels[20202] = "测试剑", "疾速之剑", "收藏库新剑"
local inspectList
local function NewFrame(kind,name,parent)
    local f={kind=kind,name=name,parent=parent,scripts={},events={},shown=true,text="",width=500,height=524}
    local methods={}
    function methods:SetScript(event,fn) self.scripts[event]=fn end
    function methods:HookScript(event,fn) self.scripts[event]=fn end
    function methods:IsShown() return self.shown end
    function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function methods:UnregisterAllEvents() self.events={} end
    function methods:Show() self.shown=true end
    function methods:Hide() self.shown=false end
    function methods:SetShown(v) self.shown=v end
    function methods:SetText(t) self.text=t end
    function methods:GetText() return self.text end
    function methods:HasFocus() return false end
    function methods:GetWidth() return self.width end
    function methods:GetHeight() return self.height end
    function methods:SetWidth(w) self.width=w end
    function methods:SetHeight(h) self.height=h end
    function methods:SetSize(w,h) self.width=w;self.height=h end
    function methods:SetEnabled(v) self.enabled=v end
    function methods:GetFrameLevel() return 1 end
    function methods:GetEffectiveScale() return 1 end
    function methods:CreateTexture() return NewFrame("Texture") end
    function methods:CreateFontString() return NewFrame("FontString") end
    function methods:SetItemTransmogInfo(info,slot) self.applied=self.applied or {};self.applied[slot]=info;return 0 end
    function methods:GetDisplayInfo() return self.display end
    function methods:SetCreature(id) self.display=900 end
    function methods:ClearModel() self.display=nil end
    local noops={"SetPoint","ClearAllPoints","SetAllPoints","SetFontObject","SetJustifyH","SetJustifyV","SetTextColor","SetWordWrap","SetTexture","SetColorTexture","SetTexCoord","SetFrameLevel","EnableMouse","EnableMouseWheel","RegisterForClicks","RegisterEvent","SetMaxLetters","SetFacing","SetCamDistanceScale","SetUnit","Undress","ClearFocus","SetOwner","SetItemByID","AddLine","SetKind"}
    for _, k in ipairs(noops) do methods[k]=function()end end
    function methods:SetUnit(unit) self.unit=unit;self.display=nil;self.applied={};return true end
    function methods:SetDisplayInfo(displayID) self.display=displayID;self.unit=nil;self.applied={} end
    function methods:RegisterEvent(event) self.events[event]=true end
    setmetatable(f,{__index=methods})
    frames[#frames+1]=f
    return f
end
CreateFrame=NewFrame
UIParent=NewFrame("Frame")
GameTooltip=NewFrame("Tooltip")
C_Timer={After=function(delay,fn)timers[#timers+1]={delay=delay,fn=fn}end}
function GetTime() return clock end
function time() return 123456 end
function GetLocale() return "zhCN" end
function UnitName() return "测试玩家" end
function UnitFullName() return "测试玩家","测试服" end
function UnitRace(unit)
    if unit=="player" then return "人类","Human",1 end
    return "天裔","Skyborne",96
end
function UnitSex(unit) return unit=="player" and 2 or 3 end
function UnitGUID(unit) return unit=="other" and "Player-B" or targetGUID end
function UnitExists() return true end
function UnitIsPlayer() return true end
function CanInspect() return true end
function InCombatLockdown() return false end
function GetInventoryItemLink(_,slot) if slot==1 then return "item:1003" end end
function NotifyInspect(unit) if hooks.NotifyInspect then hooks.NotifyInspect(unit) end end
function hooksecurefunc(name,fn) hooks[name]=fn end
function GetCursorPosition() return 0,0 end
Menu={ModifyMenu=function(tag,fn)menuHooks[tag]=fn end}
C_TransmogCollection={GetSourceInfo=function(sid)return sources[sid]end,GetAllAppearanceSources=function()return {} end,
    GetInspectItemTransmogInfoList=function()return inspectList end,GetSourceIcon=function()return 134400 end}
C_Item={GetItemNameByID=function(id)return labels[id]end,GetItemInfoInstant=function(id)return id,nil,nil,nil,134400 end,
    GetItemInfo=function(id)return labels[id],nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,1 end,
    GetCurrentItemTransmogInfo=function(loc)return {appearanceID=loc.slot==1 and 103 or 0,illusionID=0,secondaryAppearanceID=0}end}
ItemLocation={CreateFromEquipmentSlot=function(_,slot)return {slot=slot}end}
Enum={ItemTryOnReason={Success=0}}
C_Map={GetMapInfo=function(id)return {name="地图"..id}end,CanSetUserWaypointOnMap=function()return true end,
    SetUserWaypoint=function(point)TEST_POINT=point end,
    GetMapPosFromWorldPos=function()return 42,{GetXY=function()return .2,.3 end}end}
UiMapPoint={CreateFromCoordinates=function(map,x,y)return {mapID=map,x=x,y=y}end}
function CreateVector2D(x,y)return {x=x,y=y}end
function OpenWorldMap()end
TEST_G.Toast=function(msg)TEST_MESSAGE=msg end
TEST_G.GetActiveTab=function()return "wardrobe"end
TEST_G.GetCatalogDB=function()return {items={}}end
TEST_G.ToggleWindow=function()end
TEST_G.SelectTab=function()end
TEST_G.SearchSingleItem=function(item)TEST_AH=item end
TEST_G.RunAuctionatorSearch=function(terms)TEST_TERMS=terms end
TEST_G.ScanAge=function()return "缓存"end
local ui=TEST_G.UI
function ui.MakeLabel()return NewFrame("FontString")end
function ui.MakeGlassCard(p)return NewFrame("Frame",nil,p)end
function ui.RegisterSurface(frame, role, opts)
    assert(role == "model" and frame.kind == "DressUpModel" and opts.bgTex)
    opts.bgTex:SetColorTexture(unpack(opts.baseColor))
end
function ui.MakeGlassInput(p)local f=NewFrame("EditBox",nil,p);f._placeholder=NewFrame("FontString");return f end
function ui.MakeButton(p,w,h,text)local f=NewFrame("Button",nil,p);f.label=NewFrame("FontString");f.label:SetText(text);return f end
function ui.Font()return {}end
function ui.Money(n)return tostring(n)end
function ui.ShowDropdown(_,entries)TEST_MENU=entries; for _,e in ipairs(entries)do assert(type(e.onClick)=="function","menu entry must use UIKit onClick")end end
local function eq(a,b,msg)assert(a==b,(msg or "mismatch")..": "..tostring(a).." vs "..tostring(b))end
local listener, loads
function RunWardrobeSpecs(chunks)
    AllSetDB = {}
    TEST_G.InitModuleSettings(AllSetDB)
    local installed, available = false, false
    loads = 0
    C_AddOns = {
        DoesAddOnExist=function(name) return installed and name=="AllSet_Wardrobe" end,
        GetAddOnEnableState=function() return available and 2 or 0 end,
        LoadAddOn=function(name)
            if name ~= "AllSet_Wardrobe" then return false, "MISSING" end
            loads = loads + 1
            local private = {}
            for _, chunk in ipairs(chunks) do chunk(name, private) end
            return true
        end,
    }
    TEST_G.StartModules()
    assert(AllSetCore == TEST_G and not AllSetPackedWardrobeData and not TEST_G.Wardrobe)
    assert(not TEST_G.SetModuleEnabled("wardrobe", true), "module absent")
    installed = true
    assert(not TEST_G.SetModuleEnabled("wardrobe", true), "module disabled")
    assert(not AllSetDB.wardrobeBeta and loads == 0)
    available = true
    assert(TEST_G.LoadModule("wardrobe"))
    assert(TEST_G.IsModuleLoaded("wardrobe") and not TEST_G.IsModuleEnabled("wardrobe"))
    assert(TEST_G.Tabs.wardrobe.Build and AllSetPackedWardrobeData and loads == 1)
    print("PASS: missing, disabled and available wardrobe module states with distinct addon namespaces")
    local W=TEST_G.Wardrobe
    listener = frames[#frames]
    assert(not next(listener.events))
    W.ApplyEnabled()
    assert(not TEST_G.WardrobeData, "loading the module must not expand a disabled character's index")
    assert(not menuHooks.MENU_UNIT_PLAYER and not W.RequestInspect("target"))
    TEST_G.WardrobeData = FIXTURE_DATA
    assert(TEST_G.SetModuleEnabled("wardrobe", true) and TEST_G.IsModuleEnabled("wardrobe"))
    assert(listener.events.INSPECT_READY and not listener.events.PLAYER_LOGIN)
    W.DB()
    eq(#W.Alternatives({sourceID=101},1),2,"same display across distinct visual IDs, slot isolated")
    assert(W.IsCollected({sourceID=101},1),"same-model collected alt must satisfy")
    assert(not W.IsCollected({sourceID=106},1),"class-restricted ownership does not satisfy")
    local missing=W.Browse(1,"帽子甲","missing")
    eq(#missing,0,"searching unowned source of an owned model must not say missing")
    local category = {{visualID=207,isCollected=true,isUsable=true},{visualID=208,isCollected=true,isUsable=true},
        {visualID=209,isCollected=true,isUsable=true},{visualID=210,isCollected=false},{visualID=211,isCollected=true,isUsable=false}}
    local queried=0
    C_TransmogCollection.GetCategoryAppearances=function(id)
        if id == 14 then queried=queried+1;return category end
    end
    C_TransmogCollection.GetAppearanceSources=function(visual,id)
        assert(id == 14)
        if visual==207 then return {{sourceID=107}} end
        if visual==208 then return {{sourceID=108}} end
        if visual==209 then return {{sourceID=109,itemID=20202,inventorySlot=13},{sourceID=119,itemID=20203,inventorySlot=13}} end
        if visual==211 then return {{sourceID=111,itemID=20205,inventorySlot=13,isValidSourceForPlayer=false}} end
    end
    local swords=W.Browse(16,"","collected","w:7",true)
    eq(#swords,3,"different native visuals survive shared display and sources of one visual collapse")
    local swift=W.Browse(16,"疾速之剑","collected","w:7",true)
    eq(#swift,1);assert(swift[1].collected and not swift[1].source.collected)
    eq(#W.Browse(16,"20204","collected","w:7",true),0,"locked native visual sharing another sword's model")
    eq(queried,1);eq(#W.Browse(17,"新剑","collected","w:7",true),1,"live-only one-hander also fits off hand")
    eq(#W.Browse(16,"","collected","w:7",false),4,"ownership remains visible when class filtering is disabled")
    assert(W.IsCollected({sourceID=108},16))
    table.remove(category,3)
    local watcher=frames[#frames]
    watcher.scripts.OnEvent(watcher,"TRANSMOG_COLLECTION_UPDATED")
    timers[#timers].fn()
    eq(#W.Browse(16,"","collected","w:7",true),2,"collection change invalidates the native category cache")
    C_TransmogCollection.GetAppearanceInfoBySource=function(id)
        if id==112 then return {appearanceIsCollected=true,sourceIsCollected=false,appearanceIsUsable=true} end
    end
    watcher.scripts.OnEvent(watcher,"TRANSMOG_COLLECTION_UPDATED")
    timers[#timers].fn()
    eq(#W.Browse(16,"","collected","w:6",true),1,"appearance ownership survives an unavailable category response")
    print("PASS: native sword appearances, alternate and live-only sources, class filter, deduplication and collection changes")
    local slots,count,unmatched=W.MatchNPC(900)
    eq(count,1);eq(slots[1].sourceID,102);eq(unmatched[1],3)
    local approximate, exact, pending, near=W.MatchNPC(902)
    eq(exact,0);eq(near,1);eq(#pending,0)
    eq(approximate[1].displayID,303,"approximate outfit stores the chosen wearable display")
    eq(approximate[1].npcReference,998);eq(approximate[1].npcMatchKind,1)
    assert(not W.IsCollected(approximate[1],1),"a collected similar hat must not satisfy this item's progress")
    eq(#W.Alternatives(approximate[1],1),1,"similar choices must not enter exact-model alternatives")
    assert(not W.ApplyNPCOption(3,W.NPCOptions(902,1)[1]),"candidate cannot move to another slot")
    assert(not W.MatchNPC(9999),"custom NPC cannot masquerade as wearable set")
    assert(W.SetPiece(17,105),"generic one hand can be placed in offhand")
    assert(not W.SetPiece(3,103),"head cannot be put on shoulder")
    W.SetPiece(1,103)
    local a=W.Save("套装甲")
    local b=W.Save("套装乙")
    W.ClearSlot(1)
    eq(W.DB().sets[a].slots[1].sourceID,103,"saved copy must not mutate with draft")
    W.Subscribe(a,true);W.Subscribe(b,true)
    eq(#W.Tracked(),2,"two slots across two sets should merge")
    eq(#W.Tracked()[1].sets,2,"both set names preserved")
    W.LoadSet(a);W.Draft().slots[1].sourceID=101
    eq(W.DB().sets[a].slots[1].sourceID,103,"loading must deep copy")
    AllSetGlobalDB={items={}}
    eq(W.DB().sets[a].name,"套装甲","AH snapshot cannot overwrite wardrobe")
    W.Archive(b);assert(W.DB().sets[b] and not W.DB().subscribed[b]);eq(#W.Sets(),1)
    local normalized=W.SanitizeList({[1]={appearanceID=103,illusionID=7,secondaryAppearanceID=101},[3]={appearanceID=0}})
    eq(normalized[1].illusionID,7);eq(normalized[1].secondarySourceID,101);assert(normalized[3].hidden)
    local h,t=W.Progress({slots={[1]={sourceID=101,secondarySourceID=103}}})
    eq(h,1);eq(t,2,"secondary appearance must be tracked separately")
    -- Fresh GUID correlation: an unrelated inspector must never save the wrong outfit.
    W.ApplyEnabled()
    assert(menuHooks.MENU_UNIT_PLAYER)
    local before=#W.Sets()
    W.RequestInspect("target")
    local inventory=GetInventoryItemLink
    GetInventoryItemLink=function(unit,slot)
        if slot==16 then return "item:9424:1900" end
        return inventory(unit,slot)
    end
    inspectList={[1]={appearanceID=103,illusionID=9,secondaryAppearanceID=0},[16]={appearanceID=105,illusionID=7}}
    W.OnInspectReady("Player-B");eq(#W.Sets(),before)
    NotifyInspect("other");W.OnInspectReady("Player-A");eq(#W.Sets(),before)
    NotifyInspect("target");W.OnInspectReady("Player-A");eq(#W.Sets(),before+1)
    eq(W.Sets()[1].slots[1].sourceID,103,"capture actual transmog source, not item link")
    local outfit=W.Sets()[1]
    GetInventoryItemLink=inventory
    eq(outfit.slots[16].equippedItemID,9424,"equipped weapon is independent of the transmog item")
    eq(outfit.slots[16].itemID,1005)
    eq(outfit.preview.raceID,96,"retain the inspected Skyborne faction")
    eq(outfit.preview.sex,3)
    eq(W.Draft().preview.sex,3)
    assert(W.Draft().preview~=outfit.preview)
    W.SetPreview(4,2)
    eq(W.Draft().preview.raceID,4)
    eq(outfit.preview.raceID,96,"trying another race must not change the favorite")
    W.SetPreview(nil)
    eq(W.Draft().preview,nil)
    eq(W.Draft().slots[1].illusionID,9)
    W.LoadSet(outfit.id)
    eq(W.Draft().preview.raceID,96,"loading the outfit restores its original model")
    eq(W.Draft().preview.sex,3)
    assert(not outfit.preview.unit and not outfit.preview.guid)
    W.LoadSet(a)
    eq(W.Draft().preview,nil,"older sets must not inherit the previous preview")
    W.LoadSet(outfit.id)
    clock=clock+3; W.RequestInspect("target");targetGUID="Player-C";W.OnInspectReady("Player-A");eq(#W.Sets(),before+1)
    targetGUID="Player-A";clock=clock+3;W.RequestInspect("target");inspectList={};W.OnInspectReady("Player-A");eq(#W.Sets(),before+1)
    ForeverDB={spm={c5={[100]={234,567}}},spw={c6={{0,1,2}}},ind={c7={10}},dng={[10]={"副本",1,{200,250,750}}},
        vend={[1003]={5}},drop={[1003]={6,1200}},rew={[1003]={77}},qg={[77]={"c7"}},quest={[77]={"任务甲"}}}
    eq(W.Spots("c5")[1].x,.234);eq(W.Spots("c6")[1].mapID,42);eq(W.Spots("c7")[1].y,.75)
    local oldConvert=C_Map.GetMapPosFromWorldPos
    C_Map.GetMapInfoAtPosition=function(mapID)if mapID==42 then return {mapID=43} end end
    C_Map.GetMapPosFromWorldPos=function(_,_,override)return override or 42,{GetXY=function()return .2,.3 end}end
    eq(W.Spots("c6")[1].mapID,43,"world coordinate should descend to containing zone")
    C_Map.GetMapPosFromWorldPos=oldConvert;C_Map.GetMapInfoAtPosition=nil
    eq(#W.Acquisition(1003),3,"vendor/drop/quest inverse relations")
    W.Waypoint(W.Spots("c5")[1]);eq(TEST_POINT.mapID,100)
    TEST_G.GetCatalogDB=function()return {scanned=10,items={a={id=1001,price=30},b={id=1002,price=20},c={id=1006,price=1}}}end
    local market=W.Market(W.Alternatives({sourceID=101},1));eq(market[1].item.id,1002)
    eq(#W.Market({W.Source(106)}),0,"restricted item must not become AH recommendation")
    W.SearchAH({sourceID=101},1);eq(TEST_AH.id,1002)
    print("PASS: save isolation, multi-subscriptions, shared models, inspection races, hidden/secondary/illusion slots, routes and AH")
end
function RunWardrobeUISpecs()
    local M=TEST_G.Tabs.wardrobe
    local page=NewFrame("Frame")
    M.Build(page)
    AllSetDB.showPlayerModels = false
    page.scripts.OnShow(page)
    for _, f in ipairs(frames) do assert(f.kind ~= "PlayerModel" and f.kind ~= "DressUpModel") end
    page.scripts.OnHide(page)
    AllSetDB.showPlayerModels = true
    targetGUID="Player-C"
    page.scripts.OnShow(page)
    M.Refresh()
    do
        local W,model=TEST_G.Wardrobe
        for _, frame in ipairs(frames) do if frame.kind=="DressUpModel" then model=frame;break end end
        local baseSet=model.SetItemTransmogInfo
        function model:SetItemTransmogInfo(info,slot,ignoreChildren)
            if slot==16 and info.appearanceID==163612 and W.Draft().slots[17].sourceID==163613 then assert(ignoreChildren) end
            if slot==17 and info.appearanceID==163613 then self.applied[16]=nil end
            return baseSet(self,info,slot)
        end
        function model:GetItemTransmogInfo(slot) return self.applied and self.applied[slot] or {appearanceID=0} end
        function model:UndressSlot(slot) if self.applied then self.applied[slot]=nil end end
        function model:TryOn(sid,hand)
            if type(sid)=="number" then self.applied[hand=="MAINHANDSLOT" and 16 or 17]={appearanceID=sid} end
            return 0
        end
        model.scripts.OnModelLoaded(model)
        W.ClearAllSlots(); W.SetPiece(1,103)
        assert(W.SetPiece(16,163612));M.Refresh()
        assert(W.SetPiece(17,163613));M.Refresh()
        eq(model.applied[16].appearanceID,163612);eq(model.applied[17].appearanceID,163613)
        model.applied[17]=nil;model.scripts.OnModelLoaded(model)
        eq(model.applied[17].appearanceID,163613);eq(model.applied[1].appearanceID,103)
        W.ClearAllSlots();W.SetPiece(16,163613);W.SetPiece(16,163612);M.Refresh()
        eq(model.applied[16].appearanceID,163612);eq(model.applied[17].appearanceID,163613)
        print("PASS: both Warglaives stay attached, including reversed clicks and a delayed model reset")
    end
    local function FindButton(text)
        for _,f in ipairs(frames)do if f.label and f.label.text==text then return f end end
        error("Missing button "..text)
    end
    do
        local W,model=TEST_G.Wardrobe
        for _,f in ipairs(frames)do if f.kind=="DressUpModel" then model=f;break end end
        local function click(label) local b=FindButton(label);b.scripts.OnClick(b) end
        eq(model.display,139408,"inspected female Skyborne from the saved draft")
        local slots=W.Draft().slots
        model.angle=2.5;model.distance=0.8
        local revision=W.revision
        click("男")
        eq(W.revision,revision,"a model switch does not invalidate the entire appearance library")
        eq(model.display,139407)
        model.scripts.OnModelLoaded(model)
        eq(model.applied[16].appearanceID,163612);eq(model.applied[17].appearanceID,163613)
        eq(model.angle,2.5);eq(model.distance,0.8)
        click("天裔")
        eq(#TEST_MENU,9,"one Skyborne menu entry for both factions")
        for _,entry in ipairs(TEST_MENU)do if entry.text=="暗夜精灵" then entry.onClick() end end
        eq(model.display,54918)
        click("女")
        eq(model.display,54439,"can change sex while the previous race loads")
        local pendingTimer=timers[#timers]
        click("切回自己")
        pendingTimer.fn()
        eq(model.unit,"player")
        model.scripts.OnModelLoaded(model)
        eq(W.Draft().slots,slots,"restore character without reading equipped items")
        eq(model.applied[16].appearanceID,163612);eq(model.applied[17].appearanceID,163613)
        W.LoadSet(W.Sets()[1].id)
        model.scripts.OnModelLoaded(model)
        eq(model.display,139408)
        eq(model.applied[1].appearanceID,103)
        eq(W.Draft().slots[16].illusionID,7)
        click("我的收藏")
        local playerRow
        for _,f in ipairs(frames)do if f.data and f.data.title:find("测试玩家") then playerRow=f.data;break end end
        assert(playerRow and playerRow.tip:find("天裔") and playerRow.tip:find("女"))
        assert(playerRow.tip:find("疾速之剑"),"favorite distinguishes the actual equipped weapon")
        local saved=W.Sets()[1]
        targetGUID="Player-A"
        W.LoadSet(saved.id)
        eq(model.unit,"target","the original inspected player is still present")
        model.scripts.OnModelLoaded(model)
        targetGUID="Player-C"
        W.LoadSet(saved.id)
        eq(model.display,139408,"do not show a different player who replaced the inspected target")
        model.scripts.OnModelLoaded(model)
        local sexBefore=UnitSex
        UnitSex=function()return 0 end
        eq(W.UnitPreview("target"),nil)
        UnitSex=sexBefore
        local setter=model.SetDisplayInfo
        model.SetDisplayInfo=function()error("model unavailable")end
        click("男")
        eq(model.unit,"player","failed model switches fall back to the character")
        eq(saved.preview.sex,3,"fallback must leave the saved model intact")
        model.SetDisplayInfo=setter
        model.scripts.OnModelLoaded(model)
        click("人类")
        for _,entry in ipairs(TEST_MENU)do if entry.text=="天裔" then entry.onClick() end end
        local draftID=W.Save("自选试穿")
        eq(W.DB().sets[draftID].preview.raceID,95)
        page.scripts.OnHide(page)
        model:ClearModel()
        page.scripts.OnShow(page)
        eq(model.display,139407,"reopen while loading restores the desired model")
        timers[#timers].fn()
        eq(model.applied[1].appearanceID,103,"no OnModelLoaded event for cached models")
        click("穿当前装备")
        eq(model.unit,"player")
        eq(W.GetPreview(),nil)
        eq(W.DB().sets[draftID].preview.raceID,95)
        model.scripts.OnModelLoaded(model)
        local old=W.DB().sets[1]
        old.origin="inspect"
        W.LoadSet(old.id)
        eq(model.unit,"player")
        W.SetPreview(95,3)
        W.ClearSlot(1)
        local oldRow
        for _,f in ipairs(frames)do if f.data and f.data.title:find(old.name) then oldRow=f;break end end
        oldRow.data.menu(oldRow)
        for _,entry in ipairs(TEST_MENU)do if entry.text:find("仅保存试穿模型") then entry.onClick() end end
        W.SetPreview(nil)
        W.LoadSet(old.id)
        eq(model.display,139408,"an older favorite can remember its manually chosen model")
        eq(W.Draft().slots[1].sourceID,103,"saving only the model must not overwrite gear")
        model.scripts.OnModelLoaded(model)
        print("PASS: inspected model, race and sex changes, self reset and intact outfit")
    end
    for _,name in ipairs({"外观库","NPC cos","我的收藏","获取追踪"})do local b=FindButton(name);b.scripts.OnClick(b);M.Refresh() end
    local npc=FindButton("NPC cos");npc.scripts.OnClick(npc)
    local row
    for _,f in ipairs(frames)do if f.data and f.data.title:find("卫兵")then row=f;break end end
    assert(row,"NPC starter search rendered")
    row.scripts.OnClick(row,"LeftButton")
    for _,f in ipairs(frames)do if f.kind=="PlayerModel" and f.scripts.OnModelLoaded then f.scripts.OnModelLoaded(f)end end
    local candidate
    for _,f in ipairs(frames)do if f.data and f.data.title:find("头部 ·") then candidate=f;break end end
    assert(candidate and candidate.data.action=="换款","NPC loading opens per-slot candidates")
    candidate.action.scripts.OnClick(candidate.action)
    eq(#TEST_MENU,4,"exact, approximate, acquisition and manual choices")
    assert(TEST_MENU[2].text:find("部分纹理相同"))
    TEST_MENU[2].onClick()
    eq(TEST_G.Wardrobe.Draft().slots[1].sourceID,103,"alternate menu callback uses its own candidate")
    eq(TEST_G.Wardrobe.Draft().slots[1].npcMatchKind,2)
    M.Refresh()
    assert(candidate.data.title:find("其他帽子"),"chosen candidate remains visible")
    candidate.action.scripts.OnClick(candidate.action)
    TEST_MENU[3].onClick()
    local back=FindButton("返回搭配");back.scripts.OnClick(back)
    eq(candidate.data.action,"换款","source details return to NPC candidate list")
    local npcBack=FindButton("返回 NPC");npcBack.scripts.OnClick(npcBack)
    assert(row.data.title:find("吉安娜") or row.data.title:find("血色") or row.data.title:find("卫兵") or row.data.title:find("大检察官"))
    local original=FindButton("看NPC原貌");original.scripts.OnClick(original)
    local wear=FindButton("穿我身上");wear.scripts.OnClick(wear)
    local browse=FindButton("外观库");browse.scripts.OnClick(browse)
    for _,f in ipairs(frames)do if f.data and f.data.source and f.data.menu then f.scripts.OnClick(f,"RightButton");break end end
    assert(TEST_MENU and TEST_MENU[1].onClick,"real UIKit callback convention")
    TEST_MENU[1].onClick()
    print("PASS: all four panels, NPC matching, preview and dropdown callbacks wired")
    local saved, draft = AllSetWardrobeDB.sets, AllSetDB.wardrobeDraft
    page:Hide()
    M.ReleasePreview()
    local W = TEST_G.Wardrobe
    assert(TEST_G.SetModuleEnabled("wardrobe", false))
    assert(TEST_G.WardrobeData == nil and not W.RequestInspect("target"))
    assert(not next(listener.events))
    menuHooks.MENU_UNIT_PLAYER(nil, {CreateButton=function() error("disabled wardrobe menu") end}, {unit="target"})
    assert(AllSetWardrobeDB.sets == saved and AllSetDB.wardrobeDraft == draft)
    assert(TEST_G.SetModuleEnabled("wardrobe", true))
    assert(TEST_G.WardrobeData and AllSetWardrobeDB.sets == saved and AllSetDB.wardrobeDraft == draft)
    assert(next(TEST_G.WardrobeData.sources) and listener.events.INSPECT_READY and loads == 1)
    print("PASS: disabling Beta stops inspection and releases data; enabling restores access to existing saves")
    -- Missing data must never recursively request this module from inside its own code.
    local packed = AllSetPackedWardrobeData
    AllSetPackedWardrobeData = nil
    assert(TEST_G.SetModuleEnabled("wardrobe", false))
    local log, warning = print
    print = function(text) warning = text end
    assert(TEST_G.SetModuleEnabled("wardrobe", true))
    print = log
    assert(warning and warning:find("AllSet_Wardrobe", 1, true))
    assert(loads == 1 and next(TEST_G.WardrobeData.sources) == nil)
    AllSetPackedWardrobeData = packed
    assert(TEST_G.SetModuleEnabled("wardrobe", false))
    assert(TEST_G.SetModuleEnabled("wardrobe", true))
    assert(loads == 1 and next(TEST_G.WardrobeData.sources) ~= nil)
    print("PASS: wardrobe recovers from missing index data without loading itself")
end
function RunWardrobeDataSpecs()
    local W=TEST_G.Wardrobe
    W.DB();W.Index()
    local count=0
    for sid,r in pairs(TEST_G.WardrobeData.sources)do
        assert(type(sid)=="number" and r[1]>0 and r[2]>0 and r[3]>0)
        count=count+1
    end
    assert(count>16000)
    local results=W.SearchNPC("吉安娜")
    assert(#results>0 and results[1].id)
    local found=false
    for _, n in ipairs(W.SearchNPC("血色"))do if n.id==3976 then found=true end end
    assert(found)
    assert(W.Name("item",7720)~="物品 #7720","real Chinese locale")
    for _, item in ipairs({7720,10330,10003})do
        local routes=W.Acquisition(item)
        for _,route in ipairs(routes)do for _,spot in ipairs(route.spots)do assert(spot.x>=0 and spot.x<=1 and spot.y>=0 and spot.y<=1 and spot.mapID>0)end end
        print("DATA: item",item,W.Name("item",item),#routes,"acquisition paths")
    end
    local slots,matched,missing,near=W.MatchNPC(2042)
    assert(slots and matched>=1,"Mograine clothing joins via ExtendedDisplayInfoID")
    print("DATA: Mograine clothing",matched,"exact",near,"similar",#missing,"unmapped")
    local white,exact,pending,similar=W.MatchNPC(2043)
    eq(exact,0);eq(similar,5);eq(#pending,3)
    eq(white[1].itemID,7720);eq(white[1].displayID,16224);eq(white[1].npcReference,175160)
    eq(white[1].npcMatchKind,1);eq(white[8].itemID,13369)
    for _,slot in ipairs({4,10,19})do assert(white[slot].hidden,"cross-slot textures cannot fake a wearable piece")end
    for _,def in ipairs(W.slots)do
        local p=white[def[1]]
        if p and not p.hidden then
            print("DATA: Whitemane",def[2],p.itemID,W.Name("item",p.itemID),W.matchLabels[p.npcMatchKind])
            eq(W.Source(p.sourceID).slot,def[1]);assert(p.displayID~=p.npcReference)
            eq(#W.Alternatives({displayID=p.npcReference},def[1]),0,"similar NPC resources remain separate from exact items")
        end
    end
    print("PASS: Whitemane has five wearable similar pieces, three genuinely unmapped slots, no false exact matches")
end
