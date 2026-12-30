-- Simulate WoW's distinct per-addon namespaces, TOC ordering and native checkboxes.
dofile("tools/prep_plan_spec.lua")
local function noop() end
local create = CreateFrame
function CreateFrame(...)
    local frame = create(...)
    frame.UnregisterAllEvents, frame.UnregisterEvent = noop, noop
    return frame
end
function InCombatLockdown() return false end
function GetLocale() return "zhCN" end
function UnitClass() return "法师", "MAGE" end
function UnitName() return "Player" end
function GetRealmName() return "服务器" end
function UnitLevel() return 60 end
function GetRealZoneText() return "测试区域" end
function IsInInstance() return false,"none" end
function IsOutdoors() return true end
function IsResting() return false end
function UnitOnTaxi() return false end
function IsMounted() return false end
function UnitCanAttack() return false end
DEFAULT_CHAT_FRAME = { AddMessage=noop }
C_TradeSkillUI = {}
C_SpellBook = { IsSpellKnown = function() return false end }
function wipe(t) for k in pairs(t) do t[k]=nil end end
local keys = {"enchant", "supply", "gear", "wardrobe", "professions", "classes", "scenarios", "threat", "guard"}
local chunks = {}
local function loadToc(addon, private)
    if not chunks[addon] then
        local dir = addon == "AllSet" and "" or addon .. "/"
        local files = {}
        for line in io.lines(dir .. addon .. ".toc") do
            if line:match("%.lua$") then
                files[#files + 1] = assert(loadfile(dir .. line:gsub("\\", "/")))
            end
        end
        assert(#files > 0)
        chunks[addon] = files
    end
    for _, file in ipairs(chunks[addon]) do file(addon, private) end
end
local function upvalue(fn, key)
    for i=1,100 do
        local name, val = debug.getupvalue(fn, i)
        if not name then break end
        if name == key then return val end
    end
    error("missing " .. key)
end

local function run(mask, coldStart)
    local G, available, calls = {}, {}, {}
    local cart, prefs, book = {}, { bagModifier="CTRL" }, { learned={} }
    AllSetWindow, AllSetPackedWardrobeData, AllSetGlobalDB = nil, nil, {}
    AllSetDB = {workshopEnabled=true, workshop=prefs, workshopBook=book,
        wardrobeBeta=not coldStart, scenariosEnabled=not coldStart, cart=cart, cartSchemaVersion=2}
    -- One existing character explicitly enabled alerts, another left them off.
    if mask == 129 then AllSetDB.threatEnabled=true end
    if mask == 130 then AllSetDB.threatEnabled=false end
    AllSetInstanceDB=nil
    if mask == 257 then AllSetDB.instanceGuardEnabled=true end
    if mask == 258 then
        AllSetInstanceDB={enabled=true,runs={},raids={},nextID=1}
        AllSetDB.instanceGuardEnabled=false
    end
    if mask == 259 then
        AllSetInstanceDB={enabled=false,runs={},raids={},nextID=1}
        AllSetDB.instanceGuardEnabled=true
    end
    C_AddOns = {
        DoesAddOnExist = function(name) return available[name] ~= nil end,
        GetAddOnEnableState = function(name) return available[name] and 2 or 0 end,
        IsAddOnLoaded = function(name) return calls[name] ~= nil end,
        LoadAddOn = function(name)
            assert(available[name] and not calls[name], name)
            calls[name] = true
            loadToc(name, {})
            if name == "AllSet_Wardrobe" then
                -- Data expansion and collection events have their own real-data tests.
                G.Wardrobe.ApplyEnabled = noop
            end
            return true
        end,
    }
    loadToc("AllSet", G)
    assert(G == AllSetCore and not G.Wardrobe and not G.HasEnchanting)
    for i, key in ipairs(keys) do
        local def = G.Modules[key]
        local on = math.floor(mask / 2^(i-1)) % 2 == 1
        if on or i % 2 == 1 then available[def.addon] = on end
        if on and not def.onDemand then loadToc(def.addon, {}) end
    end
    G.EnsureDefaults()
    G.StartModules()
    G.EnsureDefaults()
    assert(AllSetDB.classesEnabled and AllSetDB.professionsEnabled)
    assert(AllSetDB.cart == cart and AllSetDB.workshop == prefs and prefs.bagModifier == "CTRL")
    assert(AllSetDB.workshopBook == book and not AllSetDB.workshopEnabled)
    local resolve = upvalue(G.ToggleWindow, "ResolveTab")
    for _, key in ipairs(keys) do
        local def = G.Modules[key]
        local on = available[def.addon] == true and not (coldStart and key=="scenarios")
        if key=="threat" then on=on and mask==129 end
        if key=="guard" then on=on and (mask==257 or mask==258) end
        assert(G.IsModuleLoaded(key) == on and G.IsModuleEnabled(key) == on, key)
        if def.onDemand then assert((calls[def.addon] == true) == on, def.addon) end
        if key ~= "classes" and key ~= "professions" and key ~= "threat" and key ~= "guard" then
            assert(G.IsTabVisible(key) == on and (G.Tabs[key] ~= nil) == on)
            assert(G.IsTabVisible(resolve(key)) and G.Tabs[resolve(key)])
        end
        if not available[def.addon] then
            assert(G.ModuleUnavailable(key))
            assert(not G.SetModuleEnabled(key, true))
        end
    end
    assert(G.IsTabVisible("settings") and G.IsTabVisible("cart"))
    assert(G.Workshop.classesActive == G.IsModuleEnabled("classes"))
    assert(G.Workshop.professionsActive == G.IsModuleEnabled("professions"))
    assert((G.RankGear ~= nil) == G.IsModuleEnabled("gear"))
    assert((G.RankLevelingSupplies ~= nil) == G.IsModuleEnabled("supply"))
    assert((G.CheckAllMissingEnchants ~= nil) == G.IsModuleEnabled("enchant"))
    G.Rank()
    G.RefreshPrepData()
    assert(G.BuildUnifiedShoppingList().rows)
    if mask == 0 then
        G.UI.AnimateOpen = function(frame)
            if frame.cartJumpBtn then AllSetWindow=frame end -- menus also animate
            frame:Show()
            if frame.scripts.OnShow then frame.scripts.OnShow(frame) end
        end
        SlashCmdList.ALLSET("")
        assert(G.GetActiveTab() == "settings")
        local switches = upvalue(G.Tabs.settings.Refresh, "switches")
        assert(not switches.buffMinutes and not switches.buffManagerEnabled and not calls.AllSet_Buffs)
        local buttons=upvalue(upvalue(G.SelectTab,"RefreshTabStyles"),"tabButtons")
        local pages=upvalue(G.SelectTab,"tabPages")
        assert(buttons.buffs:IsShown() and G.IsTabVisible("buffs"))
        assert(not G.SetModuleEnabled("buffs",true))
        buttons.buffs.scripts.OnClick(buttons.buffs)
        assert(G.GetActiveTab()=="buffs" and pages.buffs:IsShown() and not pages.settings:IsShown())
        assert(not calls.AllSet_Buffs and not AllSetWindow.buyBtn:IsShown() and not AllSetWindow.quickBtn:IsShown())
        assert(pages.buffs.problem:GetText():find("AllSet_Buffs",1,true))
        available.AllSet_Buffs=true
        local previousLock=InCombatLockdown
        InCombatLockdown=function() return true end
        SlashCmdList.ALLSET("debuff")
        assert(not calls.AllSet_Buffs and pages.buffs.problem:GetText():find("脱战"))
        InCombatLockdown=previousLock
        pages.buffs.scripts.OnEvent(pages.buffs,"PLAYER_REGEN_ENABLED")
        assert(calls.AllSet_Buffs and G.GetActiveTab()=="buffs")
        local B=G.Buffs
        assert(B.Debuffs.panel:IsShown() and not pages.buffs.problem:IsShown())
        SlashCmdList.ALLSET("buffs")
        do
            local personal=assert(B.panel.controls.personal)
            assert(personal.label.text=="个人增益" and personal._kind=="primary")
            assert(not B.panel.controls.blessings:IsShown())
            do
                local original=PlaySoundFile
                local audio={}
                PlaySoundFile=function(path,channel)
                    audio[#audio+1]={path,channel}
                    return true,#audio
                end
                local function click(b) b.scripts.OnClick(b,"LeftButton") end
                local tab=assert(B.panel.controls.voice,"leveling voice tab")
                click(tab)
                local V=B.WorldVoice
                local vc=V.panel.controls
                assert(V.panel:IsShown() and tab._kind=="primary" and not B.panel.controls.left:IsShown())
                assert(vc.sweet._kind=="primary" and vc.minutes.label.text=="提前 5 分钟")
                assert(not vc.enabled._checked,"the voice switch starts off")
                for _,voice in ipairs(V.voices) do
                    click(vc[voice.key])
                    assert(V.Voice()==voice.key)
                    for _,id in ipairs({"dragon","chief","storm"}) do
                        for _,event in ipairs({"gain","warn"}) do
                            local name=id.."_"..event
                            click(vc[name].sample)
                            local sound=audio[#audio]
                            assert(sound[1]:find(voice.key.."_"..name..".ogg",1,true) and sound[2]=="Master")
                        end
                    end
                end
                assert(#audio==24 and not AllSetDB.buffManagerEnabled,"audition without enabling")
                assert(not vc.enabled._checked and V.Config().enabled==nil,"previews do not opt in")
                click(vc.enabled)
                assert(vc.enabled._checked and V.Config().enabled==true)
                click(vc.enabled)
                assert(not vc.enabled._checked and V.Config().enabled==false)
                click(vc.dragon_gain.switch)
                assert(not vc.dragon_gain.switch._checked and vc.dragon_warn.switch._checked)
                click(vc.dragon_gain.switch)
                click(vc.sweet)
                click(personal)
                assert(not V.panel:IsShown() and B.panel.controls.left:IsShown())
                SlashCmdList.ALLSET("voice")
                assert(V.panel:IsShown())
                click(personal)
                PlaySoundFile=original
            end
            local open=assert(B.panel.controls.debuffs,"missing target debuff settings")
            open.scripts.OnClick(open)
            local page=assert(B.Debuffs.panel)
            assert(open.label.text=="目标减益" and open._kind=="primary" and personal._kind~="primary")
            open.scripts.OnClick(open)
            assert(page:IsShown() and not B.panel.controls.left:IsShown() and not B.panel.controls.right:IsShown())
            assert(#B.Debuffs.Selected()==10 and page.controls.armor._checked)
            do
                local target,buffs=page.controls,B.panel.controls
                local function click(b,which) b.scripts.OnClick(b,which or "LeftButton") end
                local function choose(b,n)
                    click(b)
                    local menu=upvalue(G.UI.ShowDropdown,"activeDropdown")
                    click(menu.rows[n])
                end
                assert(target.gap.label.text=="2 px" and buffs.gap.label.text=="2 px")
                assert(target.highlight.label.text=="静态亮边" and buffs.highlight.label.text=="静态亮边")
                choose(target.gap,5)
                assert(target.gap.label.text=="4 px" and buffs.gap.label.text=="2 px")
                choose(target.highlight,2)
                assert(target.highlight.label.text=="柔和呼吸" and buffs.highlight.label.text=="静态亮边")
                local picker
                ColorPickerFrame={SetupColorPickerAndShow=function(_,opts) picker=opts end,
                    GetColorRGB=function() return .2,.6,1 end}
                click(target.color)
                assert(picker.r==1 and picker.g<.5)
                picker.swatchFunc()
                assert(B.Debuffs.Config().highlightColor=="3399FF" and not B.DB().highlightColor)
                picker.cancelFunc()
                assert(not B.Debuffs.Config().highlightColor)
                choose(target.highlight,3)
                assert(target.highlight.label.text=="关闭高亮" and not target.color:IsEnabled())
                choose(target.highlight,1)
                personal.scripts.OnClick(personal)
                click(buffs.color)
                assert(picker.r==1 and picker.g>.75)
                picker.swatchFunc()
                assert(B.DB().highlightColor=="3399FF" and not B.Debuffs.Config().highlightColor)
                click(buffs.color,"RightButton")
                assert(not B.DB().highlightColor)
                ColorPickerFrame=nil
                choose(buffs.gap,1)
                assert(buffs.gap.label.text=="0 px" and target.gap.label.text=="4 px")
                choose(buffs.gap,3)
                open.scripts.OnClick(open)
            end
            page.controls.armor.scripts.OnClick(page.controls.armor)
            assert(not page.controls.armor._checked and #B.Debuffs.Selected()==9)
            page.controls.more.scripts.OnClick(page.controls.more)
            page.controls.mark.scripts.OnClick(page.controls.mark)
            assert(page.controls.mark._checked and #B.Debuffs.Selected()==10)
            page.controls.defaults.scripts.OnClick(page.controls.defaults)
            assert(not page.controls.mark._checked and #B.Debuffs.Selected()==10)
            personal.scripts.OnClick(personal)
            assert(not page:IsShown() and B.panel.controls.left:IsShown())
            SlashCmdList.ALLSET("debuff")
            assert(G.GetActiveTab()=="buffs" and page:IsShown() and AllSetWindow:IsShown())
            SlashCmdList.ALLSET("buffs")
            assert(G.GetActiveTab()=="buffs" and not page:IsShown() and AllSetWindow:IsShown())
            assert(not AllSetDB.buffManagerEnabled and not AllSetWindow.cartJumpBtn:IsShown())
            do
                local function click(b) b.scripts.OnClick(b,"LeftButton") end
                local c=B.panel.controls
                click(c.options)
                local choices=B.reminderOptions.controls
                click(choices.categoryBar)
                assert(B.DB().categoryBar)
                click(choices.categoryBar)
                click(choices.close)
                assert(not B.Town and not c.town and not G.Town)
                SlashCmdList.ALLSET("town")
                assert(G.GetActiveTab()=="buffs" and c.left:IsShown() and not c.enabled._checked)
            end
        end
        local minutes = assert(B.panel.controls.buffMinutes, "buff timer switch on dedicated page")
        assert(not B.running and not AllSetDB.buffManagerEnabled)
        B.DB().bar=false
        B.DB().combatAlerts=false
        B.panel.controls.enabled.scripts.OnClick(B.panel.controls.enabled)
        assert(AllSetDB.buffManagerEnabled and not B.running)
        do
            local D=B.Debuffs
            assert(D.unlocked and not AllSetWindow:IsShown(),"first enable should preview target debuffs even without a target outside an instance")
            local handle=upvalue(D.Unlock,"mover")
            assert(handle:IsShown() and #handle.cells==#D.Selected() and not B.unlocked)
            handle.scripts.OnClick(handle,"RightButton")
            assert(not D.unlocked and AllSetWindow:IsShown() and B.panel.controls.left:IsShown())
            local switch=B.panel.controls.enabled
            switch.scripts.OnClick(switch)
            switch.scripts.OnClick(switch)
            assert(not D.unlocked and AllSetWindow:IsShown(),"accepting the default position should also count")
        end
        assert(not minutes._checked and not AllSetDB.buffMinutes)
        local icon = {auraType="Buff",timeLeft=7200,Duration=CreateFrame("FontString")}
        function icon:UpdateDuration() self.Duration:SetText("2h") end
        icon:UpdateDuration()
        local oldFrame,oldHook=BuffFrame,hooksecurefunc
        BuffFrame={auraFrames={icon}}
        hooksecurefunc=noop
        minutes.scripts.OnClick(minutes)
        G.EnsureDefaults()
        assert(minutes._checked and AllSetDB.buffMinutes and icon.Duration:GetText()=="120m")
        minutes.scripts.OnClick(minutes)
        assert(not minutes._checked and not AllSetDB.buffMinutes and icon.Duration:GetText()=="2h")
        BuffFrame,hooksecurefunc=oldFrame,oldHook
        do
            local cf,driver,dead,locked,alt=CreateFrame,RegisterStateDriver,UnitIsDeadOrGhost,InCombatLockdown,IsAltKeyDown
            local named,combat,pressed,writes={},false,false,0
            local oldInbound,feeds=AuraContainerInbound,{}
            local thornsClock,clocks=nil,0
            AuraContainerInbound={}
            local auraAPI=C_UnitAuras
            C_UnitAuras={GetAuraDataByIndex=function() return nil end}
            InCombatLockdown=function() return combat end
            IsAltKeyDown=function() return pressed end
            UnitIsDeadOrGhost=function() return false end
            RegisterStateDriver=function(h,_,cond) h.driver=cond end
            CreateFrame=function(kind,name,parent,template)
                local f=cf(kind,name,parent,template)
                local createTexture=f.CreateTexture
                f.CreateTexture=function(...)
                    local t=createTexture(...)
                    t.SetColorTexture=function(self,...) self.color={...} end
                    return t
                end
                if name then named[name]=f end
                if kind=="AuraContainer" then
                    assert(not combat and template:find("CustomAuraContainerTemplate"))
                    f.viewport=parent
                    parent.SetAlpha=function(view,a) view.alpha=a end
                    f.SetUnit=function(self,unit)
                        assert(unit=="player" or unit=="target")
                        self.unit=unit
                        if unit=="player" then feeds[#feeds+1]=self end
                    end
                    f.AddAuraSlot=function(self,key,kind,settings)
                        if self.unit=="player" then
                            assert(kind=="HELPFUL" and not combat)
                            local ids=settings.candidateFilters.includeSpellIDs
                            assert(ids[9910] and ids[467] and not ids[17628])
                            local button=cf("Button")
                            button.SetDurationText=function(_,text) self.durationText=text end
                            settings.initializeFrame(button)
                            assert(self.durationText)
                            thornsClock,clocks=self,clocks+1
                            return
                        end
                        assert(self.unit=="target" and kind=="HARMFUL" and not combat)
                        settings.initializeFrame(cf("Button"))
                    end
                    f.AddAuraGroup=function(_,key,kind,settings)
                        assert(not combat and kind=="HELPFUL" and settings.maxFrameCount==1)
                        f.ids=settings.candidateFilters.includeSpellIDs
                        settings.initializeFrame(cf("Button"))
                    end
                    f.SetAuraGroupCandidateFilters=function(_,key,filter)
                        assert(not combat);f.ids=filter.includeSpellIDs
                    end
                end
                if template=="SecureActionButtonTemplate" then
                    assert(not combat)
                    f.attrs={}
                    f.SetAlpha=function(self,value) self.alpha=value end
                    f.EnableMouse=function(self,on) assert(not combat);self.mouse=on end
                    f.RegisterForClicks=function(self,...) assert(not combat);self.clicks=table.concat({...}," ") end
                    f.SetAttribute=function(self,k,v) assert(not combat);self.attrs[k]=v;writes=writes+1 end
                    for _,method in ipairs({"Show","Hide","SetPoint","ClearAllPoints","SetSize"}) do
                        local orig=f[method]
                        f[method]=function(...) assert(not combat,"protected "..method.." during lockdown");return orig(...) end
                    end
                end
                return f
            end
            local beforeCombatStock=C_Item.GetItemCount
            C_Item.GetItemCount=function(id) return (id==13928 or id==13452) and 2 or 0 end
            G.prepActivePack={key="buff-fixture",itemSet={[13452]=true,[13928]=true}}
            B.DB().combatAlerts=nil
            local sw=B.panel.controls.bar
            sw.scripts.OnClick(sw)
            local main,deck,alerts=named.AllSetBuffBar,named.AllSetBuffCombat,named.AllSetBuffAlerts
            do
                local mover=assert(named.AllSetBuffMover)
                assert(mover:IsShown() and not AllSetWindow:IsShown() and not B.Debuffs.unlocked,"enable personal bar independently")
                assert(mover.preview.cells[1]:IsShown() and not main.cells[1]:IsShown(),"preview must not expose the actual clickable buttons")
                local preview=mover.preview
                assert(preview.cells[1].row.item==13928 and preview.cells[2].row.item==13452,"drag the visible reminders instead of sample food")
                assert(preview.anchors.CENTER[1]==mover and preview.cells[1].anchors.CENTER[1]==preview)
                local center=UIParent.GetCenter
                UIParent.GetCenter=function() return 500,300 end
                mover.GetCenter=function() return 320,460 end
                mover.StartMoving=noop
                mover.scripts.OnDragStart(mover)
                local anchor=preview.anchors.CENTER
                B.Render(B.rows,{},false,false)
                assert(preview.anchors.CENTER==anchor and preview.cells[1].row.item==13928 and mover:IsShown(),
                    "an aura update cannot detach or replace icons mid-drag")
                assert(B.DB().x==nil and B.DB().y==nil,"only save the position when the drag ends")
                mover.scripts.OnDragStop(mover)
                assert(B.DB().x==-180 and B.DB().y==126)
                B.Render(B.rows,{},false,false)
                assert(preview.cells[1].row and preview.cells[1]:IsShown(),"an empty monitor still has a drag sample")
                UIParent.GetCenter=center
                mover.scripts.OnClick(mover,"RightButton")
                assert(not mover:IsShown() and AllSetWindow:IsShown() and main.cells[1]:IsShown())
                sw.scripts.OnClick(sw)
                sw.scripts.OnClick(sw)
                assert(not mover:IsShown() and B.DB().x==-180 and B.DB().y==126,"do not move a configured bar")
                local controls=B.panel.controls
                local function click(btn) btn.scripts.OnClick(btn,"LeftButton") end
                local D=B.Debuffs
                local target=upvalue(D.Unlock,"mover")
                click(controls.enabled)
                B.DB().x,B.DB().y,B.DB().positioned=nil,nil,nil
                D.Config().positioned=nil
                click(controls.enabled)
                assert(target:IsShown() and mover:IsShown() and not AllSetWindow:IsShown())
                local guide=assert(B.positionGuide,"both previously unplaced bars need a shared instruction and finish button")
                mover.scripts.OnClick(mover,"RightButton")
                assert(target:IsShown() and not mover:IsShown() and not AllSetWindow:IsShown() and guide:IsShown())
                click(guide.done)
                assert(not target:IsShown() and not guide:IsShown() and AllSetWindow:IsShown())
                click(controls.enabled)
                click(controls.enabled)
                assert(not target:IsShown() and not mover:IsShown() and AllSetWindow:IsShown())
                click(controls.debuffs)
                click(D.panel.controls.enabled)
                D.Config().positioned=nil
                click(D.panel.controls.enabled)
                assert(target:IsShown() and not mover:IsShown() and not AllSetWindow:IsShown())
                click(guide.done)
                assert(D.panel:IsShown() and AllSetWindow:IsShown() and not target:IsShown())
                assert(D.panel.controls.unlock.label.text:find("调整位置") and D.panel.controls.unlock._kind~="primary")
                click(controls.personal)
                click(controls.reset)
                assert(controls.unlock._kind=="primary" and controls.unlock.label.text:find("调整位置"),"make positioning discoverable for existing users")
                click(controls.unlock)
                assert(mover:IsShown() and guide:IsShown() and not AllSetWindow:IsShown())
                mover.scripts.OnDragStart(mover)
                local before=writes
                combat=true
                guide.scripts.OnEvent(guide,"PLAYER_REGEN_DISABLED")
                mover.scripts.OnDragStop(mover)
                assert(not B.unlocked and not mover:IsShown() and not mover.moving and not guide:IsShown())
                assert(not AllSetWindow:IsShown() and writes==before and B.DB().x==nil and not B.DB().positioned)
                combat=false
                B.ApplyEnabled()
                assert(not guide:IsShown() and not AllSetWindow:IsShown() and main.cells[1]:IsShown(),"no surprise guide after combat or login")
                G.OpenBuffPage("personal")
                B.DB().x,B.DB().y=0,0
                click(sw)
                click(sw)
                assert(not guide:IsShown() and AllSetWindow:IsShown(),"preserve coordinates saved before the guide existed")
                assert(controls.unlock._kind~="primary")
            end
            assert(main and main.cells[1].attrs.item1=="item:13928")
            assert(deck.driver=="[@player,combat,nodead] show; hide","combat buttons must appear without a modifier and hide on death")
            do
                -- Leveling balance druid: only the missing elixir should
                -- be visible, even when combat makes other auras unreadable.
                local oil={key="coat16",item=20745,slot=16,count=5,state="active",remaining=1740,group=B.byKey.coat16}
                local food={key="food",item=13928,count=19,state="active",remaining=840,group=B.byKey.food}
                local mark={key="thorns",spell=9910,state="active",remaining=450,group=B.byKey.thorns}
                local sages={key="int",item=13447,count=19,state="missing",group=B.byKey.int}
                local buffed={food,oil,mark,sages}
                B.Render(buffed,{sages},false,false)
                assert(deck.cells[1].attrs.item1=="item:13447" and not deck.cells[2]:IsShown(),
                    "the combat deck must start from missing effects, not all tracked items and spells")
                local saved=writes
                combat=true
                food.state,mark.state="unknown","unknown"
                B.Render(buffed,{sages},true,false,{food=true,coat16=true,thorns=true,int=true})
                assert(not alerts:IsShown() and deck.cells[1].attrs.item1=="item:13447" and writes==saved)
                oil.state,oil.remaining="soon",90
                B.Render(buffed,{sages,oil},true,false,{coat16=true})
                assert(alerts:IsShown() and alerts.cells[1].row==oil and not alerts.cells[1].attrs and writes==saved)
                local first=deck.cells[1]
                local covered={key="int",item=13447,count=18,state="active",remaining=3599,group=B.byKey.int}
                B.Render({covered},{},true,false,{int=true})
                assert(first.alpha==0 and first.cover:IsShown() and writes==saved,"hide a replenished effect and block a second dose")
                covered.state="unknown"
                B.Render({covered},{},true,false,{int=true})
                assert(first.alpha==0,"restricted reads must not bring back the spent action")
                covered.state="missing"
                B.Render({covered},{covered},true,false,{int=true})
                assert(first.alpha==1 and not first.cover:IsShown() and not alerts:IsShown() and writes==saved)
                combat=false
                B.Render(buffed,{sages,oil},false,false)
                assert(deck.cells[2].attrs.item1=="item:20745" and deck.cells[2].attrs["target-slot1"]==16)
                local consumed={key="int",item=13447,count=18,state="unknown",group=B.byKey.int}
                combat=true
                B.Render({consumed},{},true,false,{int=true})
                assert(first.alpha==0 and first.cover:IsShown(),"hide on stock decrease even when the aura is restricted")
                combat=false
                B.Invalidate()
                assert(first.alpha==1 and not first.cover:IsShown(),"restore recycled buttons after combat")
            end
            do
                local potion={key="quick13446",item=13446,count=2,state="quick",label="战斗",group=B.byKey.quick13446}
                B.Render({potion},{},false,false)
                local btn=deck.cells[1]
                assert(btn.mouse and btn.clicks:find("AnyUp") and btn.clicks:find("AnyDown"))
                assert(btn.attrs.type1=="item" and btn.attrs.item1=="item:13446" and btn.attrs.unit1=="player")
                local bound=writes
                combat=true
                local used={key=potion.key,item=potion.item,count=1,state="quick",label=potion.label,group=potion.group}
                B.Render({used},{},true,false)
                assert(btn.stock.text=="1" and not alerts:IsShown() and writes==bound and not pressed)
                combat=false
                local mana={key="quick13444",item=13444,count=2,state="quick",label="战斗",group=B.byKey.quick13444}
                local empty={key="agi",item=13452,count=0,state="missing",label="敏捷",group=B.byKey.agi}
                local info={key="fort",state="missing",label="耐力",group=B.byKey.fort}
                B.Render({empty,potion,info,mana},{empty,info},false,false)
                local blue=assert(deck.cells[2])
                assert(btn.attrs.item1=="item:13446" and blue.attrs.item1=="item:13444","only usable bindings occupy the combat strip")
                bound=writes
                combat=true
                used.count=0
                local cooling={key=mana.key,item=mana.item,count=1,state="quick",label=mana.label,group=mana.group,cooldown=42}
                B.Render({cooling,used,info},{info},true,false)
                assert(blue.stock.text=="1" and blue.timer.text=="42s" and btn.stock.text=="0")
                assert(btn.attrs.item1=="item:13446" and blue.attrs.item1=="item:13444" and writes==bound)
                local other={key=mana.key,item=3827,count=5,state="quick",label=mana.label,group=mana.group}
                B.Render({other},{},true,false)
                assert(blue.row.item==13444 and blue.attrs.item1=="item:13444" and writes==bound,"never paint a different potion over a bound one")
                combat=false
                B.DB().combatAlerts=false
                B.Render({potion},{},false,false)
                assert(not btn:IsShown() and not btn.attrs.type1 and not btn.attrs.unit1)
                B.DB().combatAlerts=nil
                local controls=B.panel.controls
                local getCount=C_Item.GetItemCount
                C_Item.GetItemCount=function(id) return id==13446 and 3 or getCount(id) end
                B.Invalidate()
                controls.tabs[6].scripts.OnClick(controls.tabs[6])
                assert(controls.hint.text:find("左键") and not controls.hint.text:find("Alt"),"explain direct clicks in the combat tab")
                local health
                for _,row in ipairs(controls.rows) do
                    if row.data and row.data.key=="quick13446" then health=row end
                end
                assert(health and not health.toggle._checked)
                health.toggle.scripts.OnClick(health.toggle)
                local button
                for _,cell in ipairs(deck.cells) do
                    if cell.attrs.item1=="item:13446" then button=cell end
                end
                assert(button and button:IsShown() and button.mouse and button.stock.text=="3","checking a carried potion must arm a combat button")
                bound=writes
                combat=true
                B.Invalidate()
                assert(button.attrs.type1=="item" and button.attrs.item1=="item:13446" and button.attrs.unit1=="player" and writes==bound)
                combat=false
                health.toggle.scripts.OnClick(health.toggle)
                assert(not button.attrs.item1 and not button:IsShown(),"unchecking the potion removes its action")
                C_Item.GetItemCount=getCount
                controls.tabs[1].scripts.OnClick(controls.tabs[1])
                B.Invalidate()
            end
            local function gold(cell)
                local color=cell.edge.color
                return color[1]==1 and color[2]>.75 and color[3]<.4 and color[4]==1
            end
            assert(gold(main.cells[1]) and gold(deck.cells[1]),"missing buffs use gold borders")
            B.DB().gap=5
            B.Render(B.rows,B.rows,false,false)
            assert(main.cells[2].dx-main.cells[1].dx==41 and deck.cells[2].dx-deck.cells[1].dx==41)
            B.DB().gap=nil
            assert(deck.cells[1].attrs.item1=="item:13928" and deck.cells[2].attrs.item1=="item:13452")
            local before=writes
            B.Render(B.rows,B.rows,false,false)
            assert(writes==before,"countdown refresh must not rewrite secure bindings")
            combat=true
            B.Render(B.rows,{B.rows[2]},true,false)
            assert(not alerts:IsShown() and gold(deck.cells[2]),"a clickable elixir must not have a second read-only icon")
            assert(deck.anchorY==B.DB().y and deck.anchorX==B.DB().x,"combat clicks use the position chosen by the player")
            pressed=true
            local teamOnly={key="fort",label="耐力",group=B.byKey.fort,state="missing"}
            B.Render(B.rows,{B.rows[2],teamOnly},true,false)
            assert(alerts:IsShown() and not alerts.cells[1].attrs and alerts.cells[1].row==teamOnly and deck.anchorY>alerts.anchorY)
            assert(alerts.note.text=="" and writes==before)
            B.Render(B.rows,{B.rows[1]},true,true)
            assert(alerts:IsShown() and alerts.cells[1].row==B.rows[1] and alerts.note.text:find("复活"))
            combat=false
            C_Item.GetItemCount=beforeCombatStock
            do
                pressed=false
                local spell={key="thorns",label="荆棘术",spell=9910,group=B.byKey.thorns,state="missing"}
                local flask={key="flask",label="合剂",item=13510,count=1,group=B.byKey.flask,state="missing"}
                spell.state,flask.state="active","active"
                B.Render({spell,flask},{},false,false)
                local thorn,drink
                for _,f in ipairs(feeds) do
                    if f.ids and f.ids[9910] then thorn=f.viewport;assert(f.ids[467]) end
                    if f.ids and f.ids[17626] then drink=f.viewport end
                end
                assert(thorn and drink and thorn.alpha==0 and drink.alpha==0,"prebind native buff artwork out of combat")
                assert(gold(thorn.cells[1]),"same missing edge for native alerts")
                local before=writes
                combat=true
                spell.state="unknown";flask.state="unknown"
                B.Render({spell,flask},{},true,false,{})
                assert(thorn.alpha==1 and drink.alpha==0 and not alerts:IsShown())
                B.Render({spell,flask},{},true,false,{flask=true})
                assert(thorn.alpha==1 and drink.alpha==1)
                pressed=true
                B.Render({spell,flask},{},true,false,{flask=true})
                assert(thorn.alpha==1 and drink.alpha==1)
                combat=false
                spell.state,flask.state="missing","missing"
                B.Render({spell,flask},{spell,flask},false,false)
                assert(thornsClock and clocks==1 and thornsClock.viewport.alpha==0)
                for i=1,24 do B.Render({spell,flask},{spell,flask},false,false) end
                assert(clocks==1,"reuse a single duration slot")
                before=writes
                combat=true
                spell.state,flask.state="unknown","unknown"
                B.Render({spell,flask},{},true,false,{flask=true})
                assert(thornsClock.viewport.alpha==1 and writes==before,"client renders restricted Thorns without rebinding")
                assert(thorn.alpha==0 and drink.alpha==0 and not alerts:IsShown(),"one icon per pre-pull action even while auras are restricted")
                assert(deck.cells[1].timer.text~="?" and deck.cells[2].timer.text~="?","keep only confirmed pre-pull reminders")
                pressed=false;spell.state="missing"
                B.Render({spell,flask},{spell},true,false,{})
                assert(thornsClock.viewport.alpha==0 and deck.cells[1].timer.text=="")
                assert(not alerts:IsShown() and thorn.alpha==0 and writes==before and gold(deck.cells[1]))
                spell.state="soon"
                spell.remaining=23
                B.Render({spell,flask},{spell},true,false,{})
                assert(deck.cells[1].timer.text=="23s" and writes==before and thornsClock.viewport.alpha==0)
                assert(not gold(deck.cells[1]),"a reused cell must clear its missing highlight")
                combat=false
                flask.state="missing"
                B.Render({flask,spell},{flask,spell},false,false)
                assert(clocks==1 and deck.keys.thorns==2,"moving the action must reuse the native clock")
                B.Render({flask},{flask},false,false)
                assert(not thornsClock.viewport:IsShown())
            end
            do
                local oc,og,oe,ok,ogr,oco,ovi,oi=UnitClass,UnitGUID,UnitExists,IsPlayerSpell,GetNumGroupMembers,UnitIsConnected,UnitIsVisible,UnitIsUnit
                UnitClass=function(u) return "职业",u=="player" and "PALADIN" or "ROGUE" end
                UnitExists=function(u) return u=="player" or u=="party1" end
                UnitGUID=function(u) return u.."-guid" end
                IsPlayerSpell=function(id) return id==25291 or id==25290 or id==20217 end
                GetNumGroupMembers=function() return 2 end
                UnitIsConnected=function() return true end
                UnitIsVisible=UnitIsConnected
                UnitIsUnit=function(a,b) return a==b end
                B.Invalidate()
                local bar=assert(named.AllSetBlessingBar,"missing paladin buttons")
                local might,wisdom=bar.cells[1],bar.cells[2]
                do
                    local ctl=B.panel.controls
                    assert(ctl.audit and ctl.raidcd,"two group tabs are available alongside paladin assignments")
                    local function hit(b) b.scripts.OnClick(b,"LeftButton") end
                    local R=B.Raid
                    hit(ctl.audit)
                    assert(R.audit.panel:IsShown() and not ctl.left:IsShown() and not ctl.modes.auto:IsShown())
                    assert(R.audit.panel.auto._checked and #R.team==2)
                    R.OnEvent(nil,"READY_CHECK","player",35)
                    assert(R.popup and R.popup:IsShown() and R.popup.lines[1]:IsShown())
                    hit(R.popup.close)
                    hit(R.audit.panel.auto)
                    R.OnEvent(nil,"READY_CHECK","player",35)
                    assert(not R.popup:IsShown(),"honor ready check opt-out")
                    hit(R.audit.panel.auto)
                    hit(ctl.raidcd)
                    assert(R.cd.panel:IsShown() and not R.audit.panel:IsShown() and not R.cd.panel.hud._checked)
                    hit(R.cd.panel.hud)
                    assert(R.hud and R.hud:IsShown() and R.hud.title.text:find("团队技能"))
                    combat=true
                    R.OnEvent(nil,"PLAYER_REGEN_DISABLED")
                    R.OnEvent(nil,"READY_CHECK","player",30)
                    assert(not R.popup:IsShown())
                    combat=false
                    hit(R.cd.panel.hud)
                    assert(not R.hud:IsShown())
                    SlashCmdList.ALLSET("check")
                    assert(R.audit.panel:IsShown())
                    SlashCmdList.ALLSET("raidcd")
                    assert(R.cd.panel:IsShown())
                    hit(ctl.personal)
                    assert(not R.cd.panel:IsShown() and ctl.left:IsShown())
                end
                assert(might.attrs.unit=="party1" and might.attrs.spell1==25291)
                assert(wisdom.attrs.unit=="player" and wisdom.attrs.spell1==25290)
                do
                    local previous=IsPlayerSpell
                    IsPlayerSpell=function(id) return previous(id) or id==25918 or id==1225503 end
                    B.Invalidate()
                    wisdom.scripts.PreClick(wisdom,"LeftButton")
                    assert(wisdom.attrs.spell1==25918 and wisdom.attrs.unit=="player")
                    assert(wisdom.row.count==1 and wisdom.hand.text:find("强"),"one-person class needs the Greater marker")
                    wisdom.scripts.OnEnter(wisdom)
                    local hover=assert(named.AllSetBlessingCoverage)
                    assert(hover.nextTarget.text:find("强效") and hover.nextTarget.text:find("圣骑士"))
                    IsPlayerSpell=previous
                    B.Invalidate()
                    assert(wisdom.attrs.spell1==25290 and wisdom.hand.text=="" and hover.nextTarget.text:find("单体"))
                    assert(hover.nextTarget.text:find("未学"),"show why Greater is unavailable")
                    wisdom.scripts.OnLeave(wisdom)
                end
                do
                    local btn=B.panel.controls.unlock
                    btn.scripts.OnClick(btn)
                    assert(not might:IsShown() and not might.attrs.type1,"hide real blessing actions during positioning")
                    local strip=named.AllSetBuffMover.blessingPreview
                    assert(strip:IsShown() and #strip.cells==3 and not strip.cells[1].attrs,"preview blessings without binding spells")
                    B.positionGuide.done.scripts.OnClick(B.positionGuide.done)
                    assert(might:IsShown() and might.attrs.unit=="party1" and might.attrs.spell1==25291)
                end
                do
                    local kings=bar.cells[3]
                    local oldAura=C_UnitAuras.GetAuraDataByIndex
                    local warriorPresent=true
                    C_UnitAuras.GetAuraDataByIndex=function(unit,i,filter)
                        if i==1 and filter=="HELPFUL" and (unit=="player" or warriorPresent) then
                            return {spellId=25898,expirationTime=GetTime()+(unit=="player" and 1500 or 7200)}
                        end
                    end
                    B.Invalidate()
                    assert(#bar.cells==3 and not kings.attrs.type1 and kings.row.total==0)
                    local before=writes
                    kings.scripts.OnEnter(kings)
                    local hover=assert(named.AllSetBlessingCoverage,"missing class overview")
                    assert(hover:IsShown() and hover.total.text:find("2 / 2") and hover.assignment.text:find("未分配"))
                    assert(hover.tiles[1].name.text=="潜行者" and hover.tiles[1].timer.text=="120m")
                    assert(hover.tiles[2].name.text=="圣骑士" and hover.tiles[2].timer.text=="25m")
                    assert(writes==before and not kings.attrs.type1)
                    warriorPresent=false
                    B.Invalidate()
                    assert(hover.total.text:find("1 / 2") and hover.tiles[1].timer.text=="缺失")
                    kings.scripts.OnLeave(kings)
                    assert(not hover:IsShown())
                    might.scripts.OnEnter(might)
                    assert(hover:IsShown() and hover.assignment.text:find("待补 1"))
                    combat=true
                    B.Render(B.rows,B.rows,true,false)
                    assert(not hover:IsShown())
                    combat=false
                    C_UnitAuras.GetAuraDataByIndex=oldAura
                    B.Invalidate()
                end
                local open=B.panel.controls.blessings
                assert(open and open:IsShown() and open.label.text=="祝福分配")
                SlashCmdList.ALLSET("bless")
                assert(G.GetActiveTab()=="buffs" and open._kind=="primary")
                local page=B.Blessings.panel
                assert(page:IsShown() and page.members[2].data.guid=="party1-guid")
                do
                    local previous,read=IsPlayerSpell,C_UnitAuras.GetAuraDataByIndex
                    local aura=25290
                    IsPlayerSpell=function(id) return previous(id) or id==25918 or id==1225503 end
                    C_UnitAuras.GetAuraDataByIndex=function(u,i,filter)
                        if u=="player" and i==1 and filter=="HELPFUL" then
                            return {spellId=aura,expirationTime=GetTime()+(aura==25290 and 2100 or 7200)}
                        end
                    end
                    B.Invalidate()
                    assert(wisdom.attrs.spell1==25918 and wisdom.row.upgrade and page.members[1].state.text:find("可升强效"))
                    wisdom.scripts.OnEnter(wisdom)
                    local hover=named.AllSetBlessingCoverage
                    assert(hover.nextTarget.text:find("升级") and hover.nextTarget.text:find("强效智慧"))
                    assert(hover.tiles[2].timer.text=="35m","do not replace observed duration before a successful cast")
                    aura=25918
                    wisdom.scripts.PreClick(wisdom,"LeftButton")
                    assert(not wisdom.attrs.type1,"a fresh Greater Wisdom cancels a stale upgrade click")
                    B.Invalidate()
                    assert(not wisdom.attrs.spell1 and wisdom.row.count==0 and hover.tiles[2].timer.text=="120m")
                    wisdom.scripts.OnLeave(wisdom)
                    IsPlayerSpell,C_UnitAuras.GetAuraDataByIndex=previous,read
                    B.Invalidate()
                end
                local choose=page.classes.ROGUE.kings
                choose.scripts.OnClick(choose)
                assert(bar.cells[3].attrs.unit=="party1" and not might.attrs.type1)
                local personal=page.members[2].choice
                personal.scripts.OnClick(personal)
                local menu=upvalue(G.UI.ShowDropdown,"activeDropdown")
                local option=menu.rows[2]
                option.scripts.OnClick(option)
                assert(might.attrs.unit=="party1" and not bar.cells[3].attrs.type1)
                open.scripts.OnClick(open)
                assert(page:IsShown() and not B.Debuffs.panel:IsShown())
                SlashCmdList.ALLSET("减益")
                assert(not page:IsShown() and B.Debuffs.panel:IsShown())
                SlashCmdList.ALLSET("增益")
                assert(not B.Debuffs.panel:IsShown() and B.panel.controls.left:IsShown())
                local previous=UnitGUID
                UnitGUID=function(u) return u.."-changed" end
                might.scripts.PreClick(might,"LeftButton")
                assert(not might.attrs.type1,"do not bless a replacement group member")
                UnitGUID=previous
                B.Invalidate()
                assert(might.attrs.type1=="spell")
                combat=true
                B.Render(B.rows,B.rows,true,false)
                assert(bar.driver:find("combat") and bar.driver:find("hide"))
                combat=false
                UnitClass,UnitGUID,UnitExists,IsPlayerSpell,GetNumGroupMembers,UnitIsConnected,UnitIsVisible,UnitIsUnit=oc,og,oe,ok,ogr,oco,ovi,oi
                B.Invalidate()
                assert(not might:IsShown() and not might.attrs.type1)
            end
            local previousLevel,container,stock=UnitLevel,C_Container,C_Item.GetItemCount
            UnitLevel=function() return 27 end
            C_Container={GetItemCooldown=function() return 0,0,1 end}
            C_Item.GetItemCount=function(id) return id==211527 and 1 or 0 end
            local controls=B.panel.controls
            local function mode(key)
                local b=assert(controls.modes[key])
                b.scripts.OnClick(b)
            end
            mode("level")
            assert(controls.threshold.label.text=="2 分钟")
            assert(controls.preview.cells[2].timer.text=="2m","preview matches the leveling threshold")
            assert(controls.title.text:find("练级") and main.cells[1].attrs.item1=="item:211527")
            assert(main.cells[1].stock.text=="0/3" and not deck.cells[1].attrs.item1)
            do
                local oldAura,menu,entries=C_UnitAuras.GetAuraDataByIndex,G.UI.ShowDropdown
                local left=240
                C_UnitAuras.GetAuraDataByIndex=function(unit,i,filter)
                    if unit=="player" and i==1 and filter=="HELPFUL" then
                        return {spellId=429959,applications=3,expirationTime=GetTime()+left}
                    end
                end
                B.Invalidate()
                local cell=main.cells[1]
                assert(cell:IsShown() and cell.stock.text=="3/3" and cell.timer.text=="4m")
                assert(cell.attrs.type1=="item" and cell.attrs.item1=="item:211527")
                assert(controls.hint.text:find("15 分钟"))
                G.UI.ShowDropdown=function(_,list) entries=list end
                controls.rows[1].change.scripts.OnClick(controls.rows[1].change)
                G.UI.ShowDropdown=menu
                assert(entries[5].checked and entries[5].text:find("15 分钟"))
                entries[2].onClick()
                assert(not cell:IsShown() and B.Options().bagThreshold==120)
                entries[5].onClick()
                assert(cell:IsShown() and controls.threshold.label.text=="2 分钟")
                left=780;B.Invalidate()
                assert(cell:IsShown() and cell.timer.text=="13m")
                do
                    local secrets,clock=C_Secrets,GetTime
                    local start=clock()
                    C_Secrets={ShouldAurasBeSecret=function()return true end}
                    combat=true
                    GetTime=function() return start+65 end
                    B.Invalidate()
                    assert(alerts:IsShown() and alerts.cells[1].stock.text=="3/3" and alerts.cells[1].timer.text=="12m",
                        "keep counting a confirmed expiring sleeping bag instead of showing a question mark")
                    GetTime=function() return start+128 end
                    B.Invalidate()
                    assert(alerts.cells[1].timer.text=="11m")
                    C_Secrets,GetTime,combat=secrets,clock,false
                end
                left=901;B.Invalidate()
                assert(not cell:IsShown(),"hide above the sleeping bag threshold")
                B.Options().bagThreshold=nil
                C_UnitAuras.GetAuraDataByIndex=oldAura
                B.Invalidate()
            end
            do
                local menu,entries=G.UI.ShowDropdown
                G.UI.ShowDropdown=function(_,list) entries=list end
                controls.rules.scripts.OnClick(controls.rules)
                G.UI.ShowDropdown=menu
                local cdOption
                for _,e in ipairs(entries) do
                    if e.text:find("睡袋冷却") then cdOption=e end
                end
                assert(cdOption and not cdOption.checked,"cooldown visibility is opt-in and separate from Always")
                local began=GetTime()
                C_Container.GetItemCooldown=function()return began,600,1 end
                B.Invalidate()
                assert(not main.cells[1]:IsShown(),"real cooldown is hidden by default")
                cdOption.onClick()
                assert(main.cells[1]:IsShown() and main.cells[1].stock.text=="0/3")
                assert(main.cells[1].timer.text=="10m" and not main.cells[1].attrs.type1)
                assert(not B.Options().always and not B.DB().bagCooldown)
                C_Container.GetItemCooldown=function()return 0,0,1 end
                B.Invalidate()
                assert(main.cells[1].attrs.item1=="item:211527")
                B.Options().bagCooldown=nil
            end
            do
                local oldRegion,oldXP,oldRest,oldHas=GetCurrentRegion,UnitXPMax,GetXPExhaustion,PlayerHasToy
                local rested,owner=1200,false
                function GetCurrentRegion() return 5 end
                function UnitXPMax() return 10000 end
                function GetXPExhaustion() return rested end
                function PlayerHasToy(id) return owner and id==288185 end
                B.Invalidate()
                local tent=assert(main.cells[2])
                assert(tent.row.key=="tent" and not tent.attrs.type1 and tent.stock.text=="12%")
                local option=controls.rows[2]
                assert(option.name.text=="资深冒险者的探险帐篷" and option.state.text:find("小队"))
                assert(controls.rules and controls.tabs[8],"more reminders and per-mode rules")
                controls.tabs[8].scripts.OnClick(controls.tabs[8])
                local extra=controls.rows[1]
                assert(extra.data and extra.data.group.category=="更多" and not extra.data.enabled)
                assert(controls.rules:IsShown())
                local groupKey=extra.data.key
                extra.toggle.scripts.OnClick(extra.toggle)
                assert(extra.data.enabled and B.Profile()[groupKey],"optional reminder enables from list")
                extra.toggle.scripts.OnClick(extra.toggle)
                assert(not extra.data.enabled,"optional reminder disables from list")
                local oldMenu,ruleEntries=G.UI.ShowDropdown
                G.UI.ShowDropdown=function(_,entries) ruleEntries=entries end
                controls.rules.scripts.OnClick(controls.rules)
                G.UI.ShowDropdown=oldMenu
                assert(ruleEntries[1].checked and not ruleEntries[2].checked,"default team policy")
                ruleEntries[#ruleEntries].onClick()
                assert(B.Options().shortSeconds==30 and not B.DB().shortSeconds)
                B.Options().shortSeconds=nil
                controls.tabs[1].scripts.OnClick(controls.tabs[1])
                assert(option.desc.text:find("12%%") and option.desc.text:find("20%%"))
                local oldTip=GameTooltip
                local lines={}
                GameTooltip={SetOwner=noop,SetText=noop,Show=noop,
                    AddLine=function(_,line) lines[#lines+1]=line end}
                B.Tip(tent,tent.row)
                assert(table.concat(lines):find("小队") and not table.concat(lines):find("左键使用"))
                owner=true;B.Invalidate()
                assert(tent.attrs.toy1==288185 and tent.attrs.type1=="toy" and not deck.cells[1].attrs.toy1)
                B.Tip(tent,tent.row)
                assert(table.concat(lines):find("左键使用帐篷玩具"))
                do
                    local oldTimer,oldClock,oldAura=C_Timer.NewTimer,GetTime,C_UnitAuras.GetAuraDataByIndex
                    local clock,labels=100,B.DB().labels
                    B.DB().labels=true
                    GetTime=function()return clock end
                    C_Timer.NewTimer=function(delay,fn)
                        return {run=fn,Cancel=function(self) self.stopped=true end}
                    end
                    C_UnitAuras.GetAuraDataByIndex=function(unit,i,filter)
                        if unit=="player" and filter=="HELPFUL" and i==1 then
                            return {spellId=1229739,expirationTime=150,duration=60}
                        end
                    end
                    rested=0;B.Invalidate()
                    assert(tent.timer.text=="50s" and tent.stock.text=="0%" and tent.lift)
                    assert(not tent.missing and not tent.attrs.type1 and tent.caption.text=="休息中")
                    assert(option.state.text:find("休息中"))
                    lines={};B.Tip(tent,tent.row)
                    assert(table.concat(lines):find("50s") and not table.concat(lines):find("左键使用"))
                    local before=writes
                    clock=101;tent.tick.run()
                    assert(tent.timer.text=="49s" and writes==before)
                    local tick=tent.tick
                    C_UnitAuras.GetAuraDataByIndex=oldAura
                    B.Invalidate()
                    assert(tick.stopped and tent.timer.text=="" and tent.attrs.toy1==288185 and not tent.lift)
                    C_Timer.NewTimer,GetTime=oldTimer,oldClock
                    B.DB().labels,rested=labels,1200
                    B.Invalidate()
                end
                GameTooltip=oldTip
                local before=writes
                combat=true;B.Invalidate()
                assert(alerts.cells[2].stock.text=="12%" and not alerts.cells[2].attrs and writes==before)
                combat=false;B.Invalidate()
                rested=2000;B.Invalidate()
                assert(not tent:IsShown() and not tent.attrs.toy1 and option.state.text:find("已达标"))
                rested=0
                option.toggle.scripts.OnClick(option.toggle)
                assert(not tent:IsShown() and B.Profile().tent==false)
                B.SetChoice("tent",nil)
                GetCurrentRegion,UnitXPMax,GetXPExhaustion,PlayerHasToy=oldRegion,oldXP,oldRest,oldHas
                B.Invalidate()
            end
            local bound=writes
            local oldSecrets=C_Secrets
            C_Secrets={ShouldAurasBeSecret=function()return true end}
            local nativeSupport=AuraContainerInbound
            AuraContainerInbound=nil
            combat=true
            B.Invalidate()
            assert(alerts:IsShown() and alerts.cells[1].timer.text=="?" and not alerts.cells[1].missing,
                "retain a neutral reminder when the client temporarily hides auras")
            C_Secrets,AuraContainerInbound=oldSecrets,nativeSupport
            B.Invalidate()
            assert(alerts:IsShown() and alerts.cells[1].stock.text=="0/3" and not alerts.cells[1].attrs)
            pressed=true
            B.Invalidate()
            assert(alerts:IsShown() and alerts.cells[1].stock.text=="0/3" and writes==bound)
            assert(not alerts.note.text:find("Alt") and not deck.cells[1].attrs.item1)
            pressed,combat=false,false
            B.Invalidate()
            assert(not alerts:IsShown() and main.cells[1].attrs.item1=="item:211527")
            B.DB().combatAlerts=false
            combat=true;B.Invalidate()
            assert(not alerts:IsShown(),"respect the combat reminder switch")
            B.DB().combatAlerts=true
            combat=false;B.Invalidate()
            do
                local clock,oldTime,oldTimer=100,GetTime,C_Timer.NewTimer
                local tick
                GetTime=function() return clock end
                C_Timer.NewTimer=function(delay,fn)
                    tick={delay=delay,run=fn,Cancel=function(self)self.stopped=true end}
                    return tick
                end
                local bag={key="sleepingBag",label="睡袋",item=211527,count=1,stacks=1,
                    group=B.sleepingBag,state="sleeping",progressEnd=153,remaining=7200}
                B.Render({bag},{bag},false,false)
                local cell=main.cells[1]
                assert(cell.timer.text=="53s" and cell.stock.text=="1/3" and not cell.attrs.type1,
                    "show seconds to next stack even during the one-hour cooldown")
                local last=writes
                assert(tick and tick.delay<=1.1)
                clock=101;tick.run()
                assert(cell.timer.text=="52s" and writes==last,"only update the countdown text")
                local food={key="food",label="饱食",item=13928,count=1,group=B.byKey.food,
                    state="eating",progressEnd=107}
                B.Render({food},{food},false,false)
                assert(cell.timer.text=="6s" and not cell.attrs.type1)
                local pending=tick
                food={key="food",label="饱食",item=13928,count=1,group=B.byKey.food,state="missing"}
                B.Render({food},{food},false,false)
                assert(pending.stopped and cell.timer.text=="" and cell.attrs.item1=="item:13928")
                local readAura,labels=C_UnitAuras.GetAuraDataByIndex,B.DB().labels
                B.DB().labels=true
                C_UnitAuras.GetAuraDataByIndex=function(unit,index,kind)
                    if unit=="player" and index==1 and kind=="HELPFUL" then
                        return {spellId=435,icon=133950,duration=24,expirationTime=119}
                    end
                end
                local fish={key="food",label="饱食",item=21217,count=16,group=B.byKey.food,enabled=true}
                local aura,hands=B.Snapshot(clock)
                local rows=B.Evaluate({fish},aura,hands,clock)
                B.Render(rows,B.Visible(rows,false,false),false,false)
                assert(cell.timer.text=="4s" and cell.caption.text=="进食" and cell.stock.text=="")
                assert(not cell.attrs.type1 and cell.edge.color[2]==.94)
                assert(cell.mealFill:IsShown() and math.abs(cell.mealFill:GetWidth()-(cell.iconSize-4)*.6)<.01)
                local before=writes
                clock=102;cell.tick.run()
                assert(cell.timer.text=="3s" and writes==before)
                assert(math.abs(cell.mealFill:GetWidth()-(cell.iconSize-4)*.7)<.01)
                C_UnitAuras.GetAuraDataByIndex=readAura
                local interrupted=B.Evaluate({fish},{},hands,clock)
                B.Render(interrupted,interrupted,false,false)
                assert(not cell.mealFill:IsShown() and cell.stock.text=="16" and cell.attrs.item1=="item:21217")
                B.DB().labels=labels
                GetTime,C_Timer.NewTimer=oldTime,oldTimer
                B.Invalidate()
            end
            controls.always.scripts.OnClick(controls.always)
            assert(B.Options().always)
            C_Container.GetItemCooldown=function() return GetTime(),600,1 end
            B.Invalidate()
            assert(main.cells[1].timer.text=="10m" and not main.cells[1].attrs.type1)
            mode("raid")
            assert(controls.threshold.label.text=="5 分钟")
            assert(not controls.always._checked and controls.title.text:find("团本"))
            assert(main.cells[1].attrs.item1=="item:13928")
            mode("auto")
            assert(B.Mode()=="level" and controls.always._checked)
            UnitLevel,C_Container,C_Item.GetItemCount=previousLevel,container,stock
            sw.scripts.OnClick(sw)
            assert(not main.cells[1]:IsShown() and not deck.cells[1].attrs.item1)
            assert(B.running and controls.combatAlerts._checked)
            combat,pressed=true,true
            B.Render(B.rows,{B.rows[1]},true,false)
            assert(alerts:IsShown() and not alerts.note.text:find("Alt"),"no Alt prompt with the click bar off")
            combat,pressed=false,false
            controls.combatAlerts.scripts.OnClick(controls.combatAlerts)
            assert(not B.running and not alerts:IsShown())
            C_UnitAuras=auraAPI
            AuraContainerInbound=oldInbound
            CreateFrame,RegisterStateDriver,UnitIsDeadOrGhost,InCombatLockdown,IsAltKeyDown=cf,driver,dead,locked,alt
        end
        assert(G.SetModuleEnabled("buffs",false))
        G.RefreshUI()
        assert(G.GetActiveTab()=="buffs" and G.IsTabVisible("buffs") and not B.running)
        local prefs=AllSetDB.buffManager
        SlashCmdList.ALLSET("settings")
        assert(G.GetActiveTab()=="settings" and not pages.buffs:IsShown())
        buttons.buffs.scripts.OnClick(buttons.buffs)
        assert(G.Buffs.panel==pages.buffs and AllSetDB.buffManager==prefs and not AllSetDB.buffManagerEnabled)
        SlashCmdList.ALLSET("settings")
        local compact = assert(switches.compactItemStats)
        assert(not compact._checked and AllSetDB.compactItemStats ~= true)
        compact.scripts.OnClick(compact)
        G.EnsureDefaults()
        assert(compact._checked and AllSetDB.compactItemStats == true)
        compact.scripts.OnClick(compact)
        assert(not compact._checked and AllSetDB.compactItemStats == false)
        local sw = assert(switches.versionNotices)
        assert(sw._checked and AllSetDB.versionNotices)
        sw.scripts.OnClick(sw)
        G.EnsureDefaults()
        assert(not AllSetDB.versionNotices)
        local msg
        DEFAULT_CHAT_FRAME.AddMessage=function(_,s)msg=s end
        SlashCmdList.ALLSET("version")
        assert(msg:find(G.VERSION,1,true) and msg:find("已关闭") and G.GetActiveTab()=="settings")
        DEFAULT_CHAT_FRAME.AddMessage=noop
        sw.scripts.OnClick(sw)
        assert(AllSetDB.versionNotices)
        for _, key in ipairs({"auctionSuggestionsEnabled","showMinimapButton"}) do
            local toggle = assert(switches[key])
            assert(toggle._checked and AllSetDB[key]==true,key)
            toggle.scripts.OnClick(toggle)
            G.EnsureDefaults()
            assert(not toggle._checked and AllSetDB[key]==false,key)
            toggle.scripts.OnClick(toggle)
            assert(AllSetDB[key]==true,key)
        end
        for _, key in ipairs(keys) do assert(not switches[G.Modules[key].setting]:IsEnabled()) end
        assert(not G.Tabs.settings.sceneButton:IsEnabled())
        assert(not G.Tabs.settings.threatButton:IsEnabled())
        assert(not G.Tabs.settings.guardButton:IsEnabled())
        SlashCmdList.ALLSET("cart")
        assert(G.GetActiveTab()=="cart")
        for _, cmd in ipairs({"fm","gear","raid","mog","workshop","scene"}) do
            SlashCmdList.ALLSET(cmd)
            assert(G.GetActiveTab()=="settings")
        end
    end
    if mask == 2 then
        local function click(b,which) b.scripts.OnClick(b,which or "LeftButton") end
        G.UI.AnimateOpen=function(f) f:Show();if f.scripts.OnShow then f.scripts.OnShow(f) end end
        local T=assert(G.Town)
        assert(not T.Enabled() and not calls.AllSet_Buffs)
        SlashCmdList.ALLSET("town")
        local ui=upvalue(G.Tabs.supply.Refresh,"ui")
        local p=assert(T.strip)
        assert(G.GetActiveTab()=="supply" and p:IsShown() and #p.stock==0)
        click(p.enabled)
        assert(T.Enabled() and not calls.AllSet_Buffs)
        click(ui.btnModeRaid)
        AllSetDB.prepRaidChecked[13444],AllSetDB.prepRaidQty[13444]=true,10
        G.RefreshUI()
        assert(p.stock.byID[13444].target==10)
        click(p.cells[1],"RightButton")
        assert(p.stock.byID[13444].ignored and AllSetDB.prepRaidChecked[13444])
        click(p.cells[1],"RightButton")
        click(ui.packBtn)
        assert(ui.packBar:IsShown() and p:IsShown() and ui.rows[1]:IsShown())
        click(ui.btnModeLevel)
        assert(not ui.packBar:IsShown() and p:IsShown())
        local e=ui.rows[1]._entry
        assert(e and e.item and e.item.id~=13444)
        click(ui.rows[1])
        assert(p.stock.byID[e.item.id] and p.stock.byID[13444],"leveling and raid rows in one view")
        local qty=ui.rows[1].quantity
        qty:SetFocus();qty:SetText("9");qty:ClearFocus()
        assert(p.stock.byID[e.item.id].target==9,"edits from the normal list update the restock target")
        AllSetDB.cart.trade={id=777,name="交易材料",kind="supply",slot=49,qty=1,tradeEnchant="测试"}
        click(ui.clearBtn)
        assert(AllSetDB.cart.trade and #p.stock==1 and p.stock.byID[13444],"clear only leveling selections")
        AllSetDB.prepRaidQty[13444]=4
        G.RefreshUI()
        assert(p.stock.byID[13444].target==4)
        G.ClearAllUnifiedSelections()
        G.RefreshUI()
        assert(#p.stock==0 and not p.cells[1]:IsShown())
        click(p.toggle)
        assert(not p:IsShown())
        SlashCmdList.ALLSET("回城补给")
        assert(p:IsShown() and not calls.AllSet_Buffs)
        assert(G.SetModuleEnabled("supply",false) and not T.Enabled() and not G.OpenTownSupplies())
        assert(G.SetModuleEnabled("supply",true) and T.Enabled())
    end
    if mask == 257 or mask == 258 or mask == 259 then
        assert(AllSetDB.instanceGuardEnabled==nil,"retire the per-character guard switch")
        assert(AllSetInstanceDB.enabled==(mask~=259),"migrate an old opt-in only if the account has not decided")
    end
    if mask == 256 then
        local timer,now,detail=nil,1000000
        local oldClock,oldTicker,oldTip=GetServerTime,C_Timer.NewTicker,GameTooltip
        function GetServerTime() return now end
        function C_Timer.NewTicker(dt,fn)
            assert(dt==1 and not timer)
            timer=fn
            return {Cancel=function() timer=nil end}
        end
        GameTooltip=CreateFrame("GameTooltip")
        GameTooltip.AddLine=noop
        GameTooltip.AddDoubleLine=function(_,label,value) detail=label..value end
        G.UI.AnimateOpen=function(frame) AllSetWindow=frame; frame:Show(); frame.scripts.OnShow(frame) end
        SlashCmdList.ALLSET("settings")
        local M=G.Tabs.settings
        assert(M.sceneButton and M.wardrobeButton and M.guardButton)
        assert(M.guardButton:IsEnabled() and not calls.AllSet_InstanceGuard)
        local function click(b) b.scripts.OnClick(b) end
        click(M.guardButton)
        local I=G.InstanceGuard
        assert(I and not G.IsModuleEnabled("guard") and not I.hud)
        local panel=upvalue(M.Refresh,"guard")
        local c=panel.controls
        assert(panel:IsShown() and not c.enabled._checked)
        assert(AllSetInstanceDB.enabled==nil,"opening settings is not an account preference")
        click(c.enabled)
        assert(I.hud:IsShown() and G.IsModuleEnabled("guard"))
        assert(AllSetInstanceDB.enabled and AllSetDB.instanceGuardEnabled==nil)
        local oldRequest,requests=RequestRaidInfo,0
        function RequestRaidInfo() requests=requests+1 end
        click(c.raids)
        assert(requests==1 and c.empty:GetText():find("登录") and not c.empty:GetText():find("开启防爆本"))
        assert(c.refreshRaids:IsShown() and not c.plus:IsShown() and not c.share:IsShown())
        local guardDB=I.DB()
        guardDB.raids["晨星 白昼"]={{owner="晨星 白昼",name="海加尔峰",done=13,total=13,expires=now+3600}}
        click(c.refreshRaids)
        assert(requests==2 and c.rows[1].name:GetText():find("13 / 13") and c.rows[1].sub:GetText()=="晨星 白昼")
        click(c.runs)
        assert(c.raids.label:GetText():find("1") and c.plus:IsShown() and I.Status().used==0)
        assert(not c.refreshRaids:IsShown() and not c.shared and c.info:GetText():find("全账号"))
        assert(not AllSetDB.instanceGuard and AllSetInstanceDB.settings.limit==2)
        click(c.raids)
        assert(c.info:GetText():find("不占用小队本次数",1,true) and I.Status().used==0)
        click(c.runs)
        RequestRaidInfo=oldRequest
        click(c.plus)
        assert(I.Status().used==1 and I.hud.count:GetText()=="1 / 2")
        now=now+1
        timer()
        assert(I.hud.time:GetText()=="59:59")
        click(c.plus);click(c.plus)
        assert(I.Status().used==3 and I.Status().occupied==2 and I.hud.count:GetText()=="2 / 2")
        assert(c.info:GetText():find("3 条",1,true),"retain manual entries for review")
        click(c.minus);click(c.minus)
        assert(I.Status().used==1 and I.hud.count:GetText()=="1 / 2")
        I.hud.scripts.OnEnter()
        assert(detail:find("手动补记",1,true) and detail:find("59:59",1,true))
        assert(detail:find(I.OwnerLabel(I.Status().history[1]),1,true),"tooltip includes the owner")
        I.hud.scripts.OnLeave()
        assert(M.ShowOverview())
        panel.scripts.OnHide()
        now=now+3599
        timer()
        assert(I.hud.count:GetText()=="0 / 2" and not timer,"stop ticker at recovery")
        do
            local oldDate=date
            date=function(fmt,stamp) return os.date("!"..fmt,stamp) end
            local midnight=math.ceil(now/86400)*86400
            now=midnight+48*60+35
            I.Visit({map=2994,name="奥卡兹监狱",kind="party",difficulty=1})
            now=midnight+3600+20*60+36
            I.Visit({kind="none"})
            I.Refresh()
            local command="guard split 奥卡兹监狱 01:07:56 01:08:39"
            SlashCmdList.ALLSET("guard split 黑石塔 01:07:56 01:08:39")
            SlashCmdList.ALLSET("guard split 奥卡兹监狱 01:08:39 01:07:56")
            assert(I.Status().used==1)
            SlashCmdList.ALLSET(command)
            local state=I.Status()
            assert(state.used==2 and state.remaining==0 and I.hud.count:GetText()=="2 / 2","repair the merged run via the slash command")
            assert(state.readyAt==midnight+2*3600+7*60+56)
            assert(state.history[1].entered==midnight+3600+8*60+39 and state.history[1].left==now)
            SlashCmdList.ALLSET(command)
            assert(I.Status().used==2,"a repeated split cannot add a third entry")
            assert(I.Correct(-1) and I.Status().used==1 and I.Status().history[1].left==now,"undo restores both original timestamps")
            date=oldDate
            now=now+3601;timer()
        end
        click(I.hud)
        click(c.plus)
        click(c.minus)
        assert(I.Status().used==0)
        click(c.fromEnter)
        assert(AllSetInstanceDB.settings.fromEnter and not AllSetDB.instanceGuard)
        click(c.plus)
        assert(M.ShowOverview())
        click(I.hud)
        assert(panel:IsShown())
        click(c.enabled)
        assert(not I.hud:IsShown() and not timer and I.Status().used==1)
        assert(AllSetInstanceDB.enabled==false and AllSetDB.instanceGuardEnabled==nil)
        assert(M.ShowOverview())
        SlashCmdList.ALLSET("防爆本")
        assert(panel:IsShown() and not c.enabled._checked)
        assert(M.ShowOverview())
        local overviewSwitch=upvalue(M.Refresh,"switches").instanceGuardEnabled
        click(overviewSwitch)
        assert(AllSetInstanceDB.enabled and G.IsModuleEnabled("guard"))
        click(overviewSwitch)
        assert(AllSetInstanceDB.enabled==false and not G.IsModuleEnabled("guard"))
        GetServerTime,C_Timer.NewTicker,GameTooltip=oldClock,oldTicker,oldTip
    end
    if mask == 128 then
        G.UI.AnimateOpen=function(frame) AllSetWindow=frame; frame:Show(); frame.scripts.OnShow(frame) end
        SlashCmdList.ALLSET("threat")
        local M,T=G.Tabs.settings,G.Threat
        local panel=upvalue(M.Refresh,"threat")
        assert(G.GetActiveTab()=="settings" and panel:IsShown())
        local controls=panel.controls
        local function click(b) b.scripts.OnClick(b) end
        local sample=upvalue(T.RefreshConfig,"sample")
        local stages=upvalue(T.RefreshConfig,"selectors")
        assert(not G.IsModuleEnabled("threat") and not AllSetDB.threatEnabled,"opening settings must not opt in")
        assert(not controls.enabled.toggle._checked)
        click(controls.enabled.toggle)
        assert(G.IsModuleEnabled("threat") and AllSetDB.threatEnabled and controls.enabled.toggle._checked)
        assert(sample.title.text:find("82%%") and sample.value.text=="12,680")
        assert(controls.threshold.label.text=="75%" and not controls.sound.toggle._checked)
        assert(controls.minThreat.label.text=="2000" and sample.detail.text:find("2,783") and sample.detail.text:find("秒"))
        click(controls.minThreat.minus)
        assert(AllSetDB.threat.minThreat==1500)
        click(controls.forecast.choices[2])
        assert(sample.detail.text:find("2,783") and not sample.detail.text:find("秒"))
        click(controls.forecast.choices[1])
        assert(sample.detail.text=="")
        click(controls.forecast.choices[3])
        click(controls.threshold.plus)
        click(controls.scope.choices[3])
        click(controls.size.plus)
        click(controls.amount.toggle)
        click(controls.effect.choices[1])
        assert(sample.size==25 and not sample.scripts.OnUpdate)
        click(stages[4])
        assert(sample.title.text:find("已获得仇恨") and sample.enemy.text=="熔岩巨人" and sample.value.text=="")
        assert(sample.detail.text=="")
        assert(sample.size==24 and sample.scripts.OnUpdate and AllSetDB.threat.threshold==76)
        click(stages[1])
        assert(sample.size==25 and not sample.scripts.OnUpdate)
        click(controls.effect.choices[2])
        click(controls.amount.toggle)
        T.Display(80,12400,nil,false,"a")
        local hud=upvalue(T.Display,"hud")
        local function tick(n)
            for _=1,n do if hud.scripts.OnUpdate then hud.scripts.OnUpdate(hud,.05) end end
        end
        tick(6)
        assert(hud.opacity==1 and not hud.scripts.OnUpdate and hud.level==1 and hud.size==25)
        T.Display(88,15200,nil,false,"a")
        tick(1)
        assert(hud.current>80 and hud.current<88,"percentage should ease")
        tick(6)
        assert(hud.title.text:find("88%%") and hud.value.text=="15,200")
        T.Display(89.1,15200,nil,false,"a",1859,6)
        assert(hud.title.text:find("89%%") and hud.level==1 and hud.detail.text:find("1,859") and hud.detail.text:find("6 秒"))
        T.Display(89.5,15300,nil,false,"a",1795)
        assert(hud.title.text:find("90%%") and hud.level==1 and not hud.detail.text:find("秒"))
        T.Display(95,17000,nil,false,"a")
        tick(13)
        assert(hud.size==24 and hud.level==2 and hud.scripts.OnUpdate and math.abs(hud.fill.width-hud.barWidth*.95)<.001)
        T.Display(99.7,18700,nil,false,"a",56,1)
        assert(hud.title.text:find("100%%") and hud.level==2 and not hud.title.text:find("已获得仇恨"))
        T.Display(100,18800,nil,false,"a")
        assert(hud.level==3 and hud.title.text:find("即将 OT") and hud.detail.text=="")
        T.Display(100,19000,nil,true,"a")
        tick(22)
        assert(hud.level==4 and not hud.scripts.OnUpdate and hud.title.text:find("已获得仇恨"))
        T.Display(nil,nil,nil,false,"a",nil,nil,"targeted")
        assert(hud.title.text=="目标是你" and not hud.track:IsShown() and hud.detail.text=="")
        T.Display(nil,nil,nil,false,"a",nil,nil,"near")
        assert(hud.title.text=="仇恨危险" and not hud.fill:IsShown())
        T.Display(100,73,nil,true,"a")
        assert(hud.title.text:find("已获得仇恨") and hud.track:IsShown() and hud.fill:IsShown())
        click(stages[4])
        click(controls.layout.choices[2])
        T.Display(100,73,nil,true,"a")
        for _,view in ipairs({sample,hud}) do
            assert(not view.track:IsShown() and not view.fill:IsShown() and not view.halo:IsShown())
            assert(view.title.text:find("已获得仇恨") and view.value.text~="")
        end
        click(controls.layout.choices[3])
        T.Display(100,73,nil,true,"a")
        assert(hud.track:IsShown() and hud.track.height>hud.size and sample.track.height>sample.size)
        T.Display(nil,nil,nil,false,"a",nil,nil,"targeted")
        assert(hud.title.text=="目标是你" and not hud.track:IsShown())
        click(controls.layout.choices[1])
        T.Display(100,73,nil,true,"a")
        assert(hud.track.height==5 and sample.track.height==5)
        local picker
        ColorPickerFrame={SetupColorPickerAndShow=function(_,opts) picker=opts end,
            GetColorRGB=function() return .25,.5,1 end}
        local color=controls.color
        local function enterColor(text)
            color.edit:SetFocus()
            color.edit:SetText(text)
            color.edit.scripts.OnEnterPressed(color.edit)
        end
        local actual
        hud.title.SetTextColor=function(_,r,g,b) actual={r,g,b} end
        enterColor("#33ff66")
        click(controls.motion.choices[1])
        T.Display(100,73,nil,true,"a")
        assert(sample.opacity<1 and hud.opacity<1,"replay the chosen fade when changing motion")
        tick(8)
        assert(hud.opacity==1 and not hud.scripts.OnUpdate)
        click(controls.motion.choices[2])
        click(controls.opacity.minus)
        T.Display(100,73,nil,true,"a")
        tick(24)
        assert(actual[1]==.2 and actual[2]==1 and actual[3]==.4 and hud.alpha==.9)
        assert(hud.scripts.OnUpdate and sample.scripts.OnUpdate and sample.color=="33FF66")
        AllSetDB.reduceMotion=true
        T.RefreshConfig()
        T.Display(100,73,nil,true,"a")
        assert(not hud.scripts.OnUpdate and not sample.scripts.OnUpdate and hud.color=="33FF66")
        AllSetDB.reduceMotion=false
        enterColor("bad")
        assert(sample.color=="33FF66")
        click(color.pick)
        picker.swatchFunc()
        assert(sample.color=="4080FF")
        click(stages[1])
        picker.cancelFunc()
        assert(sample.color=="FFD45E" and sample.size==25,"picker must stay tied to its original stage")
        click(stages[4])
        assert(sample.color=="33FF66")
        click(color.chips[1])
        assert(sample.color~="33FF66")
        click(panel.resetStage)
        assert(sample.color=="FF402E" and sample.alpha==.95 and sample.motion==4)
        assert(AllSetDB.threat.stages[1].size==25 and AllSetDB.threat.threshold==76)
        ColorPickerFrame=nil
        click(color.pick)
        assert(color.edit:HasFocus())
        color.edit:SetText("#ABCDEF")
        color.edit.scripts.OnEscapePressed(color.edit)
        assert(sample.color=="FF402E")
        T.Display(100,73,nil,true,"a")
        tick(22)
        T.Clear(false)
        tick(1)
        assert(hud.opacity>0 and hud.opacity<1)
        tick(6)
        assert(not hud:IsShown() and not hud.scripts.OnUpdate)
        T.MovePreview()
        assert(hud.finish:IsShown() and not AllSetWindow:IsShown())
        hud.GetCenter=function() return UIParent:GetWidth()*.4,UIParent:GetHeight()*.6 end
        hud.scripts.OnDragStop(hud)
        assert(AllSetDB.threat.x==.4 and AllSetDB.threat.y==.6)
        -- The fixture does not propagate a window's visibility to child pages.
        local host=upvalue(M.OpenThreat,"pageHost")
        host:Hide()
        click(hud.finish)
        assert(not hud:IsShown() and AllSetWindow:IsShown() and panel:IsShown())
        T.ResetPosition()
        assert(not AllSetDB.threat.x and not AllSetDB.threat.y)
        assert(M.ShowOverview() and M.threatButton:IsEnabled())
        local toggle=upvalue(M.Refresh,"switches").threatEnabled
        click(toggle)
        assert(not G.IsModuleEnabled("threat") and M.threatButton.label.text=="预警设置")
        click(M.threatButton)
        assert(not G.IsModuleEnabled("threat") and panel:IsShown() and controls.threshold.label.text=="76%")
        T.MovePreview()
        assert(hud:IsShown())
        hud.scripts.OnEvent(hud,"PLAYER_REGEN_DISABLED")
        assert(not hud:IsShown() and not G.IsModuleEnabled("threat"),"combat interrupts positioning even while disabled")
        assert(controls.minThreat.label.text=="1500" and AllSetDB.threat.forecast==2)
        AllSetWindow:Hide()
    end
    if mask == 64 or mask == 127 then
        local saved=C_Container
        C_Container={GetContainerNumSlots=function() return 0 end}
        G.UI.AnimateOpen = function(frame) AllSetWindow=frame; frame:Show(); frame.scripts.OnShow(frame) end
        local config=G.Scenarios and G.Scenarios.DB()
        local wardrobe=AllSetDB.wardrobeBeta
        if not coldStart then assert(G.SetModuleEnabled("scenarios",false)) end
        assert(AllSetDB.wardrobeBeta==wardrobe)
        assert(G.IsTabVisible("wardrobe")== (mask==127))
        SlashCmdList.ALLSET("scene")
        assert(G.GetActiveTab()=="settings" and not G.IsModuleEnabled("scenarios"))
        assert(AllSetWindow.summaryText:IsShown() and AllSetWindow.summaryText:GetText():find("启用并打开"))
        if coldStart then assert(not calls.AllSet_Scenarios and not G.Scenarios) end
        local button=G.Tabs.settings.sceneButton
        assert(button:IsEnabled() and button.label:GetText()=="启用并打开")
        button.scripts.OnClick(button)
        assert(G.GetActiveTab()=="scenarios")
        local s=G.Scenarios
        if coldStart then config=s.DB() end
        assert(s.DB()==config and AllSetDB.wardrobeBeta==wardrobe)
        if mask==64 then
            assert(not calls.AllSet_Wardrobe and not G.Wardrobe and not G.Tabs.wardrobe)
        else
            -- All eight tabs fit at both supported header widths, even when
            -- wardrobe and scenarios are visible at the same time.
            local paint=upvalue(G.SelectTab,"RefreshTabStyles")
            local tabs=upvalue(paint,"tabButtons")
            local original=AllSetWindow:GetWidth()
            for _,width in ipairs({1000,1040}) do
                AllSetWindow:SetWidth(width)
                paint(true)
                local x=0
                for _,key in ipairs({"enchant","supply","buffs","gear","scenarios","cart","wardrobe","settings"}) do
                    local b=tabs[key]
                    assert(b:IsShown() and b._tabX==x, key)
                    assert(b:GetWidth()>=(key=="settings" and 50 or 68))
                    x=x+b:GetWidth()+2
                end
                assert(216+x-2<=width-184,"navigation must leave room for auction controls")
                assert(tabs.wardrobe.label:GetText()=="幻化间 Beta" and tabs.wardrobe:GetWidth()>=82)
                assert(tabs.buffs.label:GetText()=="增益管理")
            end
            AllSetWindow:SetWidth(original)
            assert(G.SetModuleEnabled("wardrobe",false))
            assert(G.IsTabVisible("scenarios") and G.IsModuleEnabled("scenarios") and s.DB()==config)
        end
        assert(not s.DB().auto and not AllSetWindow.quickBtn:IsShown())
        local controls=upvalue(s.RefreshPanel,"f")
        assert(#controls.slots==19 and controls.model)
        assert(controls.cards[1]:IsShown() and not controls.feature:IsShown())
        assert(not controls.remind:IsShown() and not controls.remindText:IsShown())
        local scan=s.Scan
        s.Scan=function()error("off pages should only read live equipment icons")end
        for _,key in ipairs({"mount","special","resistance"}) do
            controls[key].scripts.OnClick(controls[key])
            assert(controls.feature:IsShown() and not controls.feature._checked)
            assert(controls.host:IsShown() and not controls.right:IsShown())
            assert(not controls.badge:IsShown() and not controls.legend:IsShown())
            assert(not controls.save:IsShown() and not controls.restore:IsShown())
            assert(not controls.sync:IsShown() and not controls.auto:IsShown() and not controls.floor:IsShown())
            assert(not controls.select:IsShown() and not controls.encounter:IsShown())
            for _,b in ipairs(controls.slots) do
                assert(not b.scenePreview and not b.sceneGuideRow and not b.stBadge:IsShown())
            end
        end
        s.Scan=scan
        controls.special.scripts.OnClick(controls.special)
        controls.feature.scripts.OnClick(controls.feature)
        assert(s.FeatureEnabled("special") and not s.FeatureEnabled("resistance") and not s.FeatureEnabled("mount"))
        assert(controls.right:IsShown() and controls.search:IsShown() and controls.auto:IsShown())
        controls.talent.scripts.OnClick(controls.talent)
        local beforeLock=InCombatLockdown
        InCombatLockdown=function()return true end
        s.RefreshPanel()
        assert(controls.waiting:IsShown() and not controls.body:IsShown())
        InCombatLockdown=beforeLock
        s.RefreshPanel()
        assert(controls.body:IsShown() and not controls.waiting:IsShown())
        controls.talent.scripts.OnClick(controls.talent)
        assert(not controls.context:IsShown() and not controls.search:IsShown())
        assert(controls.cards[1]:IsShown() and controls.cards[2]:IsShown())
        assert(controls.bind:IsShown() and controls.export:IsShown() and controls.export:IsEnabled())
        assert(not controls.useSet and not controls.enableRow:IsShown() and not controls.auto:IsShown())
        assert(not controls.floor:IsShown() and not controls.sync:IsShown())
        assert(controls.cards[s.Group()].detail:GetText()=="当前穿戴 · 待保存")
        assert(controls.bind.label:GetText()=="导入方案" and controls.export.label:GetText()=="保存")
        if mask==127 and not coldStart then
            local originalGroup,originalAPI,num=GetNumSpecGroups,C_SpecializationInfo,s.Group()
            local other=3-num
            local active,requested=num,nil
            GetNumSpecGroups=function()return 2 end
            C_SpecializationInfo={GetActiveSpecGroup=function()return active end,
                SetActiveSpecGroup=function(id)requested=id end}
            s.RefreshPanel()
            local api,dropdown=C_EquipmentSet,G.UI.ShowDropdown
            local entries,opened
            local rows=upvalue(upvalue(s.RefreshPanel,"showList"),"rows")
            controls.host.OpenSlotPicker=function(_,id)opened=id;return true end
            for i,row in ipairs(rows) do
                assert(row:IsShown() and row.change:IsShown() and row.change:IsEnabled())
                row.change.scripts.OnClick(row.change)
                assert(opened==G.inventorySlots[i])
            end
            local scan=s.Scan
            local gloves={id=15063,slot=10,guid="devilsaur",icon=643,quality=3,name="魔暴龙皮手套",
                reqLevel=53,indices={s.slotIndex[10]},scores={[10]=1},equipLoc="INVTYPE_HAND"}
            local bagHand
            s.Scan=function(...)
                local inv=scan(...)
                local hand=gloves
                inv.worn[10]=hand;inv.byGuid[hand.guid]=hand;inv.owned[hand.id]={hand}
                if bagHand then inv.byGuid[bagHand.guid]=bagHand;inv.owned[bagHand.id]={bagHand};inv.bags[#inv.bags+1]=bagHand end
                return inv
            end
            s.RefreshPanel()
            controls.next.scripts.OnClick(controls.next)
            local handRow
            for _,r in ipairs(rows)do if r.entry and r.entry.slot==10 then handRow=r end end
            assert(handRow and handRow.entry.name=="魔暴龙皮手套" and handRow.change:IsEnabled())
            local readID,loc,readGUID=GetInventoryItemID,ItemLocation,C_Item.GetItemGUID
            GetInventoryItemID=function(_,s)if s==10 then return gloves.id end end
            ItemLocation={CreateFromEquipmentSlot=function(_,s)return s end}
            C_Item.GetItemGUID=function()return gloves.guid end
            local ignore,setName,stored,changes={},"",nil,0
            local locked=C_Item.IsLocked
            C_Item.IsLocked=function()return false end
            C_EquipmentSet={
                GetEquipmentSetIDs=function()return stored and {0} or {} end,
                GetEquipmentSetID=function(name)if name==setName then return 0 end end,
                GetEquipmentSetInfo=function()return setName,1234,0,stored==gloves.id,1,1,0,0 end,
                GetItemIDs=function()return {[10]=stored} end,
                GetIgnoredSlots=function()local t={};for i=1,19 do t[i]=i~=10 end;return t end,
                IsSlotIgnoredForSave=function(i)return ignore[i]==true end,
                IgnoreSlotForSave=function(i)ignore[i]=true end,
                UnignoreSlotForSave=function(i)ignore[i]=false end,
                CreateEquipmentSet=function(name)setName=name;stored=gloves.id;changes=changes+1 end,
                SaveEquipmentSet=function(id)assert(id==0);stored=gloves.id;changes=changes+1 end,
            }
            controls.export.scripts.OnClick(controls.export)
            local editor=upvalue(s.EditOutfit,"editor")
            assert(editor:IsShown() and not editor.switch:IsShown() and editor.custom:IsShown())
            editor.name:SetText("测试手套")
            editor.save.scripts.OnClick(editor.save)
            assert(changes==1 and stored==15063 and setName=="测试手套" and config.groups[num].id==0 and config.groups[num].enabled)
            bagHand=gloves
            bagHand.slot,bagHand.bag,bagHand.index=nil,0,1
            gloves={id=226828,slot=10,guid="darkmantle",icon=654,quality=4,name="暗幕手甲",scores={[10]=2}}
            s.RefreshPanel()
            controls.next.scripts.OnClick(controls.next)
            assert(handRow.entry.name=="暗幕手甲" and handRow.entry.changed and handRow.entry.effect:find("魔暴龙皮手套"))
            assert(stored==15063)
            controls.export.scripts.OnClick(controls.export)
            local update=upvalue(s.CloseTalentDialog,"dialog")
            assert(update:IsShown() and changes==1)
            update.submit.scripts.OnClick(update.submit)
            assert(changes==2 and stored==226828 and config.groups[num].enabled)
            -- The inactive group starts populated, but changes only its own
            -- selection. Even the left-hand picker cannot equip a live item.
            local original=config.groups[num]
            local menuBefore=G.UI.ShowDropdown
            G.UI.ShowDropdown=function(_,list)entries=list end
            controls.cards[other].scripts.OnClick(controls.cards[other])
            assert(controls.page:GetText():find("17 件") and rows[1].change:IsEnabled())
            controls.next.scripts.OnClick(controls.next)
            local function findHand()
                for _,r in ipairs(rows)do if r.entry and r.entry.slot==10 then return r end end
            end
            local altHand=findHand()
            assert(altHand.entry.name=="暗幕手甲" and altHand.change:IsEnabled())
            opened=nil
            altHand.change.scripts.OnClick(altHand.change)
            local option
            for _,e in ipairs(entries) do if e.text:find("魔暴龙皮手套") then option=e end end
            assert(option and not opened and not requested)
            option.onClick()
            assert(findHand().entry.name=="魔暴龙皮手套" and gloves.id==226828 and not config.groups[other])
            assert(controls.apply:IsEnabled() and controls.apply.label:GetText():find("撤销"))
            controls.apply.scripts.OnClick(controls.apply)
            assert(findHand().entry.name=="暗幕手甲")
            assert(controls.host.onPickSlot)
            controls.host.onPickSlot(10,altHand.change)
            for _,e in ipairs(entries)do if e.text:find("魔暴龙皮手套") then e.onClick() end end
            controls.export.scripts.OnClick(controls.export)
            assert(editor:IsShown())
            editor.name:SetText("副天赋测试")
            editor.save.scripts.OnClick(editor.save)
            local saved=config.groups[other]
            assert(saved and saved.enabled and saved.items[10].guid=="devilsaur" and saved.pendingSync)
            assert(config.groups[num]==original and not requested and stored==226828 and changes==2)
            controls.cards[num].scripts.OnClick(controls.cards[num])
            assert(not controls.host.onPickSlot)
            assert(s.RemoveSaved("group:"..other))
            G.UI.ShowDropdown=menuBefore
            controls.save.scripts.OnClick(controls.save)
            update.submit.scripts.OnClick(update.submit)
            assert(not config.groups[num] and stored==226828 and changes==2)
            -- Existing native set and a disabled local snapshot from an old build.
            -- Offer overwrite and allow a return to the typed draft.
            stored,setName=15063,"test1"
            local legacy={enabled=false,label="test1",icon=44,items={[10]={id=15063,guid="devilsaur"}}}
            config.groups[num]=legacy
            s.RefreshPanel()
            assert(controls.resumeTalent:IsShown() and controls.resumeTalent:IsEnabled())
            controls.resumeTalent.scripts.OnClick(controls.resumeTalent)
            assert(legacy.enabled and config.groups[num]==legacy and legacy.items[10].id==15063)
            assert(not controls.resumeTalent:IsShown() and changes==2 and stored==15063 and gloves.id==226828)
            assert(s.EnableSaved("group:"..num,false))
            s.RefreshPanel()
            controls.export.scripts.OnClick(controls.export)
            assert(editor.name:GetText()=="test1")
            editor.custom:SetText("123456")
            editor.custom.scripts.OnTextChanged(editor.custom,true)
            editor.save.scripts.OnClick(editor.save)
            assert(update:IsShown() and not editor:IsShown() and changes==2 and stored==15063)
            assert(update.submit.label:GetText()=="确认覆盖" and update.desc:GetText():find("test1") and update.iconID==1234)
            update.cancel.scripts.OnClick(update.cancel)
            assert(not update:IsShown() and editor:IsShown() and editor.name:GetText()=="test1" and editor.icon==123456)
            assert(config.groups[num]==legacy and not legacy.enabled and changes==2)
            editor.name.scripts.OnEnterPressed(editor.name)
            assert(update:IsShown() and changes==2)
            update.submit.scripts.OnClick(update.submit)
            assert(changes==3 and stored==226828 and config.groups[num].id==0 and config.groups[num].enabled)
            assert(config.groups[num].icon==1234 and config.groups[num].name=="test1")
            -- Delete the last C-window set. Save should offer to recreate it
            -- with the old name and icon, capturing what is actually worn.
            stored,setName=nil,""
            s.RefreshPanel()
            assert(not controls.saveAs:IsShown() and not s.Saved("group:"..num))
            assert(not controls.cards[num].detail:GetText():find("已启用"))
            controls.export.scripts.OnClick(controls.export)
            assert(editor:IsShown() and editor.name:GetText()=="test1" and editor.icon==1234)
            editor.save.scripts.OnClick(editor.save)
            assert(changes==4 and stored==226828 and config.groups[num].enabled and s.Saved("group:"..num))
            controls.save.scripts.OnClick(controls.save)
            update.submit.scripts.OnClick(update.submit)
            assert(not config.groups[num] and not editor:IsShown() and changes==4)
            C_Item.IsLocked=locked
            GetInventoryItemID,ItemLocation,C_Item.GetItemGUID=readID,loc,readGUID
            s.Scan=scan
            s.RefreshPanel()
            G.UI.ShowDropdown=function(_,list) entries=list end
            C_EquipmentSet={GetEquipmentSetIDs=function()return {0} end,
                GetEquipmentSetInfo=function()return "角色方案",1234,0,false,1,0,1,0 end,
                GetItemIDs=function()return {[13]=270275} end,GetIgnoredSlots=function()return {} end}
            controls.bind.scripts.OnClick(controls.bind)
            assert(entries[2].text=="角色方案")
            entries[2].onClick()
            local d=upvalue(s.CloseTalentDialog,"dialog")
            assert(not config.groups[num] and d:IsShown() and d.iconID==1234)
            d.submit.scripts.OnClick(d.submit)
            local binding=config.groups[s.Group()]
            assert(binding.id==0 and binding.icon==1234 and binding.enabled and #s.OutfitList()==1)
            C_EquipmentSet.GetEquipmentSetInfo=function()return "角色方案",5678,0,false,1,0,1,0 end
            assert(s.OutfitList()[1].icon==5678)
            assert(not controls.enableRow:IsShown())
            controls.cards[other].scripts.OnClick(controls.cards[other])
            assert(not requested and controls.target:GetText():find(tostring(other)))
            controls.bind.scripts.OnClick(controls.bind)
            assert(entries[2].disabled and not entries[2].onClick and entries[2].sub:find("天赋 "..num))
            assert(not config.groups[other] and not d:IsShown())
            C_EquipmentSet.GetEquipmentSetIDs=function() return {0,3} end
            C_EquipmentSet.GetEquipmentSetInfo=function(id)
                return id==0 and "角色方案" or "独立方案",5678,id,false,1,0,1,0
            end
            controls.bind.scripts.OnClick(controls.bind)
            local available=entries[2].text=="独立方案" and entries[2] or entries[3]
            assert(available.onClick and not available.disabled)
            available.onClick()
            assert(d:IsShown() and d.iconID==5678)
            d.submit.scripts.OnClick(d.submit)
            assert(not requested and config.groups[num]==binding and config.groups[other].id==3)
            assert(config.groups[other].icon==5678 and binding.id==0)
            assert(not controls.apply:IsEnabled() and not controls.floor:IsShown())
            assert(rows[1].change:IsEnabled() and controls.page:GetText():find("17 件"))
            local activate=controls.activate
            assert(activate:IsShown() and activate:IsEnabled() and activate.label:GetText()=="启用天赋 "..other)
            activate.scripts.OnClick(activate)
            assert(requested==other and s.Group()==num and controls.cards[num].current:IsShown())
            requested=nil
            controls.cards[num].scripts.OnClick(controls.cards[num])
            controls.cards[other].iconButton.scripts.OnClick(controls.cards[other].iconButton)
            assert(requested==other and s.Group()==num and controls.target:GetText():find(tostring(num)))
            active=other; s.RefreshPanel()
            assert(controls.target:GetText():find(tostring(other)))
            assert(activate.label:GetText()=="启用天赋 "..num and controls.cards[other].current:IsShown())
            assert(s.RemoveSaved("group:"..other))
            GetNumSpecGroups,C_SpecializationInfo=originalGroup,originalAPI
            s.RefreshPanel()
            assert(s.RemoveSaved("group:"..s.Group()))
            C_EquipmentSet,G.UI.ShowDropdown=api,dropdown
        end
        assert(controls.remind:IsShown() and not config.skipTalentPrompt)
        controls.remind.scripts.OnClick(controls.remind)
        assert(config.skipTalentPrompt)
        controls.remind.scripts.OnClick(controls.remind)
        assert(not config.skipTalentPrompt)
        controls.saved.scripts.OnClick(controls.saved)
        assert(not controls.activate:IsShown() and not controls.resumeTalent:IsShown())
        assert(not controls.cards[1]:IsShown() and not controls.bind:IsShown())
        assert(controls.savedMenu:IsShown() and not controls.remind:IsShown())
        controls.mount.scripts.OnClick(controls.mount)
        assert(not controls.right:IsShown() and not controls.feature._checked)
        assert(not controls.defense:IsShown() and not controls.defenseText:IsShown())
        controls.feature.scripts.OnClick(controls.feature)
        assert(controls.title:GetText():find("骑速") and not controls.floor:IsShown())
        assert(controls.defense:IsShown() and controls.defenseText:GetText():find("主动防御") and not controls.defense._checked)
        controls.defense.scripts.OnClick(controls.defense)
        assert(s.DB().activeDefense and not s.DB().auto,"the opt-in must not switch manual mode to auto")
        controls.feature.scripts.OnClick(controls.feature)
        assert(not controls.defense:IsShown() and not controls.defenseText:IsShown())
        controls.feature.scripts.OnClick(controls.feature)
        assert(controls.defense:IsShown() and controls.defense._checked)
        if mask==127 and not coldStart then
            local scan,dropdown,shift,loc,readGUID=s.Scan,G.UI.ShowDropdown,IsShiftKeyDown,ItemLocation,C_Item.GetItemGUID
            local menu
            G.UI.ShowDropdown=function(_,list)menu=list end
            IsShiftKeyDown=function()return false end
            ItemLocation={CreateFromEquipmentSlot=function(_,slot)return slot end}
            C_Item.GetItemGUID=function()return nil end
            local carrot={id=11122,name="棍子上的胡萝卜",guid="carrot",data=s.Catalog[11122],bag=0,index=1,
                reqLevel=40,icon=123,indices={s.slotIndex[13],s.slotIndex[14]},scores={[13]=1,[14]=1},loc="TRINKET"}
            s.Scan=function(...)
                local inv=scan(...)
                inv.byGuid.carrot=carrot;inv.bags[1]=carrot;inv.owned[11122]={carrot}
                return inv
            end
            s.RefreshPanel()
            local list=upvalue(upvalue(s.RefreshPanel,"showList"),"rows")
            local row=list[1]
            assert(row.entry.item==carrot)
            row.scripts.OnClick(row)
            assert(menu[2].text:find("饰品1") and menu[3].text:find("饰品2"))
            menu[2].onClick()
            local outfit=s.OutfitList()[1]
            assert(outfit and s.Saved(outfit.key).items[13].guid=="carrot" and not s.DB().auto)
            assert(controls.summary:GetText():find("已保存") and controls.save.label:GetText()=="另存为")
            local api,other=C_SpecializationInfo,3-s.Group()
            C_SpecializationInfo={GetActiveSpecGroup=function()return other end}
            s.RefreshPanel()
            assert(controls.summary:GetText():find("全天赋") and controls.clear:IsEnabled())
            assert(row.name:GetText():find("指定") and row.piece:GetText():find("饰品1"))
            row.scripts.OnClick(row)
            assert(menu[2].checked and menu[2].text:find("取消指定"))
            menu[3].onClick()
            C_SpecializationInfo=api
            s.RefreshPanel()
            assert(#s.OutfitList()==1 and s.Saved(outfit.key).items[14].guid=="carrot" and row.piece:GetText():find("饰品2"))
            controls.clear.scripts.OnClick(controls.clear)
            assert(#s.OutfitList(true)==0 and not s.Pins(s.Context(),"mount") and not controls.clear:IsEnabled())
            s.Scan,G.UI.ShowDropdown,IsShiftKeyDown,ItemLocation,C_Item.GetItemGUID=scan,dropdown,shift,loc,readGUID
        end
        controls.special.scripts.OnClick(controls.special)
        assert(controls.title:GetText():find("特攻") and controls.search:IsShown())
        assert(not controls.defense:IsShown() and not controls.defenseText:IsShown())
        local entries,dropdown=nil,G.UI.ShowDropdown
        G.UI.ShowDropdown=function(_,rows) entries=rows end
        controls.resistance.scripts.OnClick(controls.resistance)
        assert(not controls.feature._checked and not controls.right:IsShown())
        controls.feature.scripts.OnClick(controls.feature)
        assert(not controls.auto:IsShown() and controls.manual:IsShown() and controls.encounter:IsShown())
        assert(controls.summary:GetText():find("装备火抗") and controls.title:GetText():find("火焰抗性"))
        do
            local slots={}
            for _,b in ipairs(controls.slots)do slots[b._invSlot]=b end
            assert(#controls.pageRows>30 and controls.next:IsEnabled())
            local allCount=#controls.pageRows
            local function clickSlot(id)
                slots[id].scripts.OnClick(slots[id])
                assert(#controls.pageRows>0)
            end
            clickSlot(13)
            assert(#controls.pageRows>1,"more than one fire resistance trinket")
            for _,r in ipairs(controls.pageRows) do assert(r.slot==13 or r.slot==14) end
            clickSlot(12)
            assert(#controls.pageRows>1 and controls.pageRows[1].slot==11)
            clickSlot(3)
            assert(controls.pageRows[1].id==16980,"Flarecore Mantle for cloth users")
            controls.overview.scripts.OnClick(controls.overview)
            assert(#controls.pageRows==allCount)
            local scan,after,request,cached=s.Scan,C_Timer.After,C_Item.RequestLoadItemDataByID,C_Item.IsItemDataCachedByID
            local calls,reads,timers=0,0,{}
            C_Timer.After=function(_,callback) timers[#timers+1]=callback end
            C_Item.IsItemDataCachedByID=function()return false end
            C_Item.RequestLoadItemDataByID=function(id) if id==16309 then calls=calls+1 end end
            s.Scan=function(...)
                local value=scan(...)
                reads=reads+1
                value.pendingResistanceIDs={[16309]=true}
                return value
            end
            s.RefreshPanel()
            for i=1,5 do
                if not timers[1] then break end
                table.remove(timers,1)()
            end
            assert(reads==3 and calls==1,"bounded retry for cold copies")
            s.Scan,C_Timer.After,C_Item.RequestLoadItemDataByID,C_Item.IsItemDataCachedByID=scan,after,request,cached
            s.RefreshPanel()
        end
        controls.select.scripts.OnClick(controls.select)
        assert(#entries==5 and entries[1].sub:match("%d+ / %d+"))
        controls.encounter.scripts.OnClick(controls.encounter)
        assert(#entries>=31 and entries[1].text=="通用火抗")
        for _,e in ipairs(entries) do if e.text=="深穴" then e.onClick() end end
        assert(entries[1].text:find("返回副本"))
        for _,e in ipairs(entries) do if e.text:find("寒嚎") then e.onClick() end end
        assert(controls.title:GetText():find("寒嚎") and controls.summary:GetText():find("冰抗"))
        assert(controls.warning.text:GetText():find("暴风雪") and not controls.empty:IsShown())
        controls.filter.scripts.OnClick(controls.filter)
        entries[2].onClick()
        assert(controls.empty:IsShown())
        controls.feature.scripts.OnClick(controls.feature)
        assert(not controls.right:IsShown() and not controls.manual:IsShown())
        assert(not s.FeatureEnabled("resistance") and s.FeatureEnabled("mount"))
        controls.special.scripts.OnClick(controls.special)
        assert(controls.feature._checked and controls.right:IsShown())
        assert(controls.auto:IsShown() and not controls.manual:IsShown() and not controls.encounter:IsShown())
        controls.select.scripts.OnClick(controls.select)
        local forest,night
        for _,e in ipairs(entries) do
            assert(e.sub:match("%d+ / %d+"),e.text)
            if e.text=="森林与草原" then forest=e end
            if e.text=="翁布里诺斯" then night=e end
        end
        assert(forest and night and not forest.sub:match("0 / 0$"))
        forest.onClick()
        controls.search:SetText("270275")
        controls.search.scripts.OnTextChanged(controls.search)
        local row=upvalue(upvalue(s.RefreshPanel,"showList"),"rows")[1]
        assert(row.entry.id==270275 and row.status:GetText()=="待获取")
        assert(row.progress:GetText()==forest.sub and row.info:GetText():find("拯救沙普比克"))
        assert(row.entry.progressText:find("森林与草原 · 已获部位 "..forest.sub,1,true))
        assert(not row.info:GetText():find("Sharpbeak"))
        local show=s.ShowItemTip
        local called=false
        s.ShowItemTip=function(owner,r)called=owner==row and r.id==270275 end
        row.scripts.OnEnter(row)
        assert(called)
        s.ShowItemTip=show
        G.UI.ShowDropdown=dropdown
        controls.special.scripts.OnClick(controls.special)
        controls.search:SetText("月织护腿")
        controls.search.scripts.OnTextChanged(controls.search)
        assert(controls.page:GetText():find("1 件") and not controls.empty:IsShown())
        controls.search:SetText("银色复仇者")
        controls.search.scripts.OnTextChanged(controls.search)
        assert(controls.page:GetText():find("1 件") and not controls.empty:IsShown())
        controls.search:SetText("银色复仇者不存在")
        controls.search.scripts.OnTextChanged(controls.search)
        assert(controls.empty:IsShown())
        SlashCmdList.ALLSET("settings")
        assert(button.label:GetText()=="打开配装")
        SlashCmdList.ALLSET("scene")
        assert(G.GetActiveTab()=="scenarios" and s.DB()==config)
        assert(s.FeatureEnabled("mount") and s.FeatureEnabled("special") and not s.FeatureEnabled("resistance"))
        C_Container=saved
        AllSetWindow:Hide()
    end
    if mask==511 then
        for _, key in ipairs(keys) do
            assert(G.SetModuleEnabled(key, false))
            assert(not G.IsModuleEnabled(key))
        end
        G.InitModuleSettings(AllSetDB)
        assert(not AllSetDB.professionsEnabled and not AllSetDB.classesEnabled)
        assert(not G.Workshop.active and AllSetDB.cart == cart and AllSetDB.workshopBook == book)
        for _, key in ipairs(keys) do assert(G.SetModuleEnabled(key, true)) end
        assert(G.Workshop.active and G.IsTabVisible("wardrobe"))
    end
end

for mask = 0, 511 do run(mask) end
run(64,true) -- first use with only the core and Scenarios installed
local db = {workshopEnabled=true, professionsEnabled=false}
AllSetCore.InitModuleSettings(db)
assert(db.classesEnabled and db.professionsEnabled == false)
print("PASS: 512 addon combinations, native disable/missing, core-only navigation, legacy settings and live switches")

-- Simulate separate client sessions. Only account SavedVariables survive across characters.
AllSetInstanceDB=nil
local function login(character,options,progress)
    local G={}
    AllSetDB=options
    function UnitName() return character,"测试" end
    function GetRealmName() return "" end
    function GetServerTime() return 1000000 end
    function GetNumSavedInstances() return 1 end
    function GetSavedInstanceInfo()
        return "海加尔峰",1,7200,242,true,false,0,true,40,"",13,progress
    end
    C_AddOns={
        LoadAddOn=function(addon)
            assert(addon=="AllSet_InstanceGuard")
            loadToc(addon,{})
            return true
        end,
    }
    assert(loadfile("Modules.lua"))("AllSet",G)
    G.UI={}
    G.InitModuleSettings(options)
    G.StartModules()
    return G
end
local druid={instanceGuard={showHUD=false,limit=3,x=78,y=-22,sound=true,shared=false}}
local paladin={instanceGuard={showHUD=true,limit=2,x=340,y=90,shared=true,fromEnter=true}}
local first=login("小德",druid,4)
assert(not first.IsModuleLoaded("guard") and not AllSetInstanceDB)
assert(first.SetModuleEnabled("guard",true))
first.InstanceGuard.Correct(1)
local second=login("骑士",paladin,13)
assert(second.IsModuleEnabled("guard") and second.InstanceGuard.Status().used==1)
assert(second.InstanceGuard.Status().limit==3 and #second.InstanceGuard.Raids()==2)
local _,cfg=second.InstanceGuard.DB()
assert(cfg.sound and not cfg.showHUD and not cfg.fromEnter and cfg.x==78 and cfg.y==-22)
assert(not druid.instanceGuard and not paladin.instanceGuard and cfg.shared==nil)
assert(not second.InstanceGuard.Correct(-1),"an alt cannot undo the druid's entry")
cfg.limit,cfg.fromEnter,cfg.x,cfg.y=5,true,nil,nil
second.InstanceGuard.Correct(1)
local back=login("小德",druid,5)
local rows=back.InstanceGuard.Raids()
assert(back.InstanceGuard.Status().used==2 and back.InstanceGuard.Status().limit==5)
assert(AllSetInstanceDB.settings.fromEnter and not AllSetInstanceDB.settings.x)
assert(#rows==2 and rows[1].owner=="小德 测试" and rows[1].done==5 and rows[2].done==13)
assert(back.SetModuleEnabled("guard",false))
paladin.instanceGuardEnabled=true
assert(not login("骑士",paladin,13).IsModuleLoaded("guard"))
assert(#AllSetInstanceDB.runs==2 and AllSetInstanceDB.raids["骑士 测试"][1].done==13)
print("PASS: account settings and counts, independent raid lockouts and retained history")
