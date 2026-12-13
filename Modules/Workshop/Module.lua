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
    local enable = AllSetDB.workshopEnabled == true and not self:StandaloneLoaded()
    if self.active == enable then return end
    self.active = enable
    if enable then
        if not initialized then
            self:InitDB()
            self:InitBagUnlock()
            self:InitEnchantBook()
            self:InitTradeUnlock()
            self:InitPoisonBatch()
            initialized = true
        else
            self:ApplyPoisonBatch()
        end
        if TradeFrame and TradeFrame:IsShown() then self:ScheduleTradeRefresh() end
    else
        if AllSetWorkshopConfigFrame then AllSetWorkshopConfigFrame:Hide() end
        self:HideBagOverlay()
        self:CleanupTradeSession()
        self:ApplyPoisonBatch()
    end
end

function Workshop:OpenSettings()
    if InCombatLockdown() then self:Print(self.L.ERR_IN_COMBAT) return end
    if self.active then self:ToggleConfig() end
end
