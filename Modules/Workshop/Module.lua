local _, G = ...
local Workshop = G.Workshop
local initialized = false
Workshop.active = false

-- PLAYER_LOGIN runs after all enabled addons have loaded. The standalone
-- addon optionally depends on AllSet, so ADDON_LOADED would be too early.
function Workshop:StandaloneLoaded()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return (loaded and loaded("QuickLock")) or type(_G.QuickLock) == "table"
end

function Workshop:ApplyEnabled()
    local blocked = AllSetDB.workshopEnabled == true and self:StandaloneLoaded()
    if blocked and not self.warnedStandalone then
        self.warnedStandalone = true
        self:Print(self.ConflictText.legacy)
    end
    local enable = AllSetDB.workshopEnabled == true and not blocked
    if self.active == enable then return end
    self.active = enable
    if enable then
        if not initialized then
            self:InitDB()
            self:InitBagUnlock()
            self:InitEnchantBook()
            self:InitTradeUnlock()
            self:InitPoisonBatch()
            self:InitConflictWatch()
            initialized = true
        else
            self:ApplyPoisonBatch()
        end
        self:CheckConflicts()
        if TradeFrame and TradeFrame:IsShown() then self:ScheduleTradeRefresh() end
    else
        self.conflicts = nil
        G.Tabs.settings.ShowOverview()
        self:HideBagOverlay()
        self:CleanupTradeSession()
        self:ApplyPoisonBatch()
    end
end

function Workshop:OpenSettings()
    if InCombatLockdown() then self:Print(self.L.ERR_IN_COMBAT) return end
    if self.active then return G.Tabs.settings.OpenWorkshop() end
end
