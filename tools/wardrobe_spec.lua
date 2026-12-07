-- Deliberately deterministic fixtures for data loss, inspection races and model identity.
TEST_G = {Tabs={}, UI={}}
FIXTURE_DATA = {build="test",sources={
    [101]={1001,201,301,1,1,1,0}, [102]={1002,202,301,1,1,1,0},
    [103]={1003,203,303,1,1,1,0}, [104]={1004,204,301,3,3,1,0},
    [105]={1005,205,305,16,13,0,0}, [106]={1006,206,306,1,1,1,0},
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
}
local inspectList
local function NewFrame(kind,name,parent)
    local f={kind=kind,name=name,parent=parent,scripts={},shown=true,text="",width=500,height=524}
    local methods={}
    function methods:SetScript(event,fn) self.scripts[event]=fn end
    function methods:HookScript(event,fn) self.scripts[event]=fn end
    function methods:IsShown() return self.shown end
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
function ui.MakeGlassInput(p)local f=NewFrame("EditBox",nil,p);f._placeholder=NewFrame("FontString");return f end
function ui.MakeButton(p,w,h,text)local f=NewFrame("Button",nil,p);f.label=NewFrame("FontString");f.label:SetText(text);return f end
function ui.Font()return {}end
function ui.Money(n)return tostring(n)end
function ui.ShowDropdown(_,entries)TEST_MENU=entries; for _,e in ipairs(entries)do assert(type(e.onClick)=="function","menu entry must use UIKit onClick")end end
local function eq(a,b,msg)assert(a==b,(msg or "mismatch")..": "..tostring(a).." vs "..tostring(b))end
function RunWardrobeSpecs()
    local W=TEST_G.Wardrobe
    W.DB()
    eq(#W.Alternatives({sourceID=101},1),2,"same display across distinct visual IDs, slot isolated")
    assert(W.IsCollected({sourceID=101},1),"same-model collected alt must satisfy")
    assert(not W.IsCollected({sourceID=106},1),"class-restricted ownership does not satisfy")
    local missing=W.Browse(1,"帽子甲","missing")
    eq(#missing,0,"searching unowned source of an owned model must not say missing")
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
    local watcher=frames[#frames]
    watcher.scripts.OnEvent(watcher,"PLAYER_LOGIN")
    assert(menuHooks.MENU_UNIT_PLAYER)
    local before=#W.Sets()
    W.RequestInspect("target")
    inspectList={[1]={appearanceID=103,illusionID=9,secondaryAppearanceID=0}}
    W.OnInspectReady("Player-B");eq(#W.Sets(),before)
    NotifyInspect("other");W.OnInspectReady("Player-A");eq(#W.Sets(),before)
    NotifyInspect("target");W.OnInspectReady("Player-A");eq(#W.Sets(),before+1)
    eq(W.Sets()[1].slots[1].sourceID,103,"capture actual transmog source, not item link")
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
    page.scripts.OnShow(page)
    M.Refresh()
    local function FindButton(text)
        for _,f in ipairs(frames)do if f.label and f.label.text==text then return f end end
        error("Missing button "..text)
    end
    for _,name in ipairs({"外观库","NPC cos","套装收藏","获取追踪"})do local b=FindButton(name);b.scripts.OnClick(b);M.Refresh() end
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
    local wear=FindButton("穿到我身上");wear.scripts.OnClick(wear)
    local browse=FindButton("外观库");browse.scripts.OnClick(browse)
    for _,f in ipairs(frames)do if f.data and f.data.source and f.data.menu then f.scripts.OnClick(f,"RightButton");break end end
    assert(TEST_MENU and TEST_MENU[1].onClick,"real UIKit callback convention")
    TEST_MENU[1].onClick()
    print("PASS: all four panels, NPC matching, preview and dropdown callbacks wired")
end
function RunWardrobeDataSpecs()
    local W=TEST_G.Wardrobe
    W.DB();W.Index()
    local count=0
    for sid,r in pairs(REAL_DATA.sources)do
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
