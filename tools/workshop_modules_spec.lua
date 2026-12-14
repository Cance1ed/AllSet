-- Run from the source root. Each simulated character gets independent add-on tables.
local function loadAddon(name, dir, private)
    for line in io.lines(dir .. name .. ".toc") do
        if line:match("%.lua$") and (name ~= "AllSet" or line:match("^Modules")) then
            assert(loadfile(dir .. line:gsub("\\", "/")))(name, private)
        end
    end
end

local function exercise(classes, professions, role)
    local G = {UI = {HEX = {up = "00ff00", warn = "ff0000"}}, Tabs = {settings = {ShowOverview = function() end}}}
    local frames, timers = {}, {}
    function CreateFrame()
        local f = {events = {}, scripts = {}}
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:UnregisterAllEvents() self.events = {} end
        function f:RegisterEvent(k) self.events[k] = true end
        f.RegisterUnitEvent = f.RegisterEvent
        function f:UnregisterEvent(k) self.events[k] = nil end
        frames[#frames+1] = f
        return f
    end
    local function listenerCount(event, fire)
        local count = 0
        for _, f in ipairs(frames) do
            if f.events[event] then
                count = count + 1
                if fire then f.scripts.OnEvent(f, event) end
            end
        end
        return count
    end

    local item, locked = 12967, false
    GetLocale = function() return "zhCN" end
    UnitClass = function() return role, role end
    GetTime = function() return 1 end
    InCombatLockdown = function() return false end
    C_Timer = {After = function(_, callback) timers[#timers+1] = callback end}
    C_SpellBook = {IsSpellKnown = function(id)
        return id == 13262 or (id == 1804 and role == "ROGUE") or (id == 1296017 and role == "MAGE")
    end}
    C_TradeSkillUI = {CraftRecipe = function() error("unexpected craft") end}
    C_AddOns = {IsAddOnLoaded = function(id) return id == "EllesmereUIBags" end}
    EllesmereUI = {_bagsDB = {profile = {bagShowQuickIcon = true}}}
    -- Deliberately report every item as gear to catch fallback from a rejected lock or scroll.
    C_Item = {GetItemInfoInstant = function(id) return id, nil, nil, "INVTYPE_CLOAK", nil, 4, 1 end}
    Enum = {ItemClass = {Armor = 4, Weapon = 2}, ItemArmorSubclass = {Cosmetic = 5}}
    C_Container = {GetContainerItemInfo = function() return {itemID = item, quality = 3} end}
    C_TooltipInfo = {GetBagItem = function() return {lines = {{leftText = locked and "Locked" or "Cloak"}}} end}
    DEFAULT_CHAT_FRAME = {AddMessage = function() end}
    AllSetDB = {classesEnabled = true, professionsEnabled = true, workshop = {bagDisenchant = true}}
    loadAddon("AllSet", "", G)
    if classes then loadAddon("AllSet_Classes", "AllSet_Classes/", {}) end
    if professions then loadAddon("AllSet_Professions", "AllSet_Professions/", {}) end
    assert(#frames == 0, "loading a module must not start event handling")
    local W = G.Workshop
    W:ApplyEnabled()
    assert(W.classesActive == classes and W.professionsActive == professions)
    assert(W.active == (classes or professions))
    if not W.active then
        assert(#frames == 0 and not W.db)
        return
    end
    local function checkActions(c, p)
        local pick, read = c and role == "ROGUE", c and role == "MAGE"
        item, locked = 16885, true
        assert(W:InspectBagItem(0, 1, true) == (pick and 1804 or nil))
        item, locked = 12967, false
        assert(W:InspectBagItem(0, 1, true) == (p and 13262 or nil))
        item = 281018
        assert(W:InspectBagItem(0, 1, true) == (read and 1296017 or nil))
        local tips = W.conflicts and W.conflicts.tips or {}
        assert((tips[1804] ~= nil) == pick and (tips[1296017] ~= nil) == read)
        assert((tips[13262] ~= nil) == p)
        assert(listenerCount("NEW_RECIPE_LEARNED") == (p and 1 or 0))
        assert(listenerCount("TRADE_SKILL_SHOW") == (p and 1 or 0) + (pick and 1 or 0))
        assert(listenerCount("MODIFIER_STATE_CHANGED") == ((c or p) and 1 or 0))
        assert(listenerCount("UNIT_SPELLCAST_START")==0 and listenerCount("UNIT_SPELLCAST_SUCCEEDED")==0,
            "idle workshop must not receive combat casts")
        assert(listenerCount("BAG_UPDATE_DELAYED")==0,"don't watch loot without a trade or bag action")
    end
    local initialFrames, book = #frames, AllSetDB.workshopBook
    for _ = 1, 2 do
        checkActions(classes, professions)
        listenerCount("TRADE_SHOW", true)
        listenerCount("TRADE_SKILL_LIST_UPDATE", true)
        AllSetDB.classesEnabled = false
        W:ApplyEnabled()
        checkActions(false, professions)
        AllSetDB.professionsEnabled = false
        W:ApplyEnabled()
        checkActions(false, false)
        for _, callback in ipairs(timers) do callback() end
        timers = {}
        assert(not W.active and not W.conflicts)
        for _, frame in ipairs(frames) do assert(not next(frame.events)) end
        AllSetDB.classesEnabled = true
        W:ApplyEnabled()
        checkActions(classes, false)
        AllSetDB.professionsEnabled = true
        W:ApplyEnabled()
    end
    QuickLock = {}
    W:ApplyEnabled()
    checkActions(false, professions)
    QuickLock = nil
    W:ApplyEnabled()
    checkActions(classes, professions)
    assert(#frames == initialFrames and AllSetDB.workshopBook == book)
end

for _, role in ipairs({"ROGUE", "MAGE"}) do
    for _, classes in ipairs({false, true}) do
        for _, professions in ipairs({false, true}) do exercise(classes, professions, role) end
    end
end
print("PASS: separate Workshop providers, role routing, event cleanup and conflict isolation")
