local _, G = ...
local Workshop = G.Workshop
Workshop.active, Workshop.classesActive, Workshop.professionsActive = false, false, false

-- PLAYER_LOGIN runs after all enabled addons have loaded. The standalone
-- addon optionally depends on AllSet, so ADDON_LOADED would be too early.
function Workshop:StandaloneLoaded()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return (loaded and loaded("QuickLock")) or type(_G.QuickLock) == "table"
end

function Workshop:ApplyEnabled()
    local classes = AllSetDB.classesEnabled == true and G.IsModuleLoaded("classes")
    local professions = AllSetDB.professionsEnabled == true and G.IsModuleLoaded("professions")
    local blocked = classes and self:StandaloneLoaded()
    if blocked and not self.warnedStandalone then
        self.warnedStandalone = true
        self:Print(self.ConflictText.legacy)
    end
    classes = classes and not blocked or false
    professions = professions or false
    local classChanged = classes ~= self.classesActive
    local professionChanged = professions ~= self.professionsActive
    if not classChanged and not professionChanged then return end

    -- A single overlay and a single trade session serve both providers.
    -- Invalidate pending clicks and callbacks even if one provider stays on.
    if self.active then
        self:ResetBagTarget()
        self:CleanupTradeSession()
    end
    self.classesActive, self.professionsActive = classes, professions
    if not classes and self.Gifts then self.Gifts.HidePrep() end
    self.active = classes or professions
    if self.active and not self.db then self:InitDB() end
    self:InitBagUnlock()
    self:InitTradeUnlock()
    self:InitConflictWatch()
    if classChanged and select(2, UnitClass("player")) == "ROGUE" then self:ApplyPoisonBatch() end
    if professionChanged then self:ApplyEnchantBook() end
    if not self.active then
        self.conflicts = nil
        G.Tabs.settings.ShowOverview()
        return
    end
    self:CheckConflicts()
    self:RefreshConfigUI()
    if TradeFrame and TradeFrame:IsShown() then self:ScheduleTradeRefresh() end
end

function Workshop:OpenSettings()
    if InCombatLockdown() then self:Print(self.L.ERR_IN_COMBAT) return end
    if self.active then return G.Tabs.settings.OpenWorkshop() end
end
