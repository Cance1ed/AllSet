local _, G = ...

-- Each folder has its own private table. Export one bridge, and register a
-- component only after the last file in its TOC has finished loading.
AllSetCore = G
G.VERSION = "2.5.32"
G.Modules = {
    enchant = { addon = "AllSet_Enchants", title = "附魔体检", setting = "enchantTabEnabled", defaultOn = true },
    supply = { addon = "AllSet_Supplies", title = "打本补给", setting = "supplyTabEnabled", defaultOn = true },
    gear = { addon = "AllSet_Gear", title = "拍卖配装", setting = "gearTabEnabled", defaultOn = true },
    wardrobe = { addon = "AllSet_Wardrobe", title = "幻化间 Beta", setting = "wardrobeBeta", onDemand = true },
    professions = { addon = "AllSet_Professions", title = "专业助手", setting = "professionsEnabled", onDemand = true },
    classes = { addon = "AllSet_Classes", title = "职业助手", setting = "classesEnabled", onDemand = true },
    scenarios = { addon = "AllSet_Scenarios", title = "场景配装", setting = "scenariosEnabled", onDemand = true },
    threat = { addon = "AllSet_Threat", title = "仇恨预警", setting = "threatEnabled", onDemand = true },
    guard = { addon = "AllSet_InstanceGuard", title = "防爆本", setting = "instanceGuardEnabled", onDemand = true },
    buffs = { addon = "AllSet_Buffs", title = "增益管理", setting = "buffManagerEnabled", onDemand = true },
}
local modules = G.Modules

-- The core owns the account ledger even when the optional module is unloaded.
function G.InstanceLedger()
    AllSetInstanceDB = AllSetInstanceDB or {runs={}, raids={}, nextID=1}
    return AllSetInstanceDB
end

function G.InitModuleSettings(db)
    -- Existing timer users opt into the formatter alone, not a second HUD.
    if db.buffManagerEnabled == nil and db.buffMinutes == true then
        db.buffManagerEnabled = true
        db.buffManager = db.buffManager or {}
        if db.buffManager.bar == nil then db.buffManager.bar = false end
    end
    -- Transfer the old master switch only to unset keys. Keep the existing
    -- shortcut preferences, learned recipes, shopping list and caches intact.
    for _, key in ipairs({"professions", "classes"}) do
        local field = modules[key].setting
        if db[field] == nil then db[field] = db.workshopEnabled == true end
    end
    db.workshopEnabled = nil
    if db.wardrobeBeta == nil then db.wardrobeBeta = false end
    -- A character can contribute an old opt-in on first login. An explicit
    -- account decision, including false, always wins over later logins.
    if db.instanceGuardEnabled == true then
        local ledger = G.InstanceLedger()
        if ledger.enabled == nil then ledger.enabled = true end
    end
    db.instanceGuardEnabled = nil
end

function G.RegisterModule(key, addonName)
    local def = assert(modules[key], "Unknown All Set module")
    assert(def.addon == addonName, "Unexpected All Set module owner")
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
    if version and version ~= G.VERSION then
        def.error = "模块版本不一致，请完整更新 All Set 并重启游戏。"
        return
    end
    def.loaded, def.error = true, nil
end

function G.IsModuleLoaded(key)
    return modules[key] ~= nil and modules[key].loaded == true
end

local function Requested(def)
    if def == modules.guard then return AllSetInstanceDB ~= nil and AllSetInstanceDB.enabled == true end
    local value = AllSetDB and AllSetDB[def.setting]
    if value == nil then return def.defaultOn == true end
    return value == true
end

function G.IsModuleEnabled(key)
    return G.IsModuleLoaded(key) and Requested(modules[key])
end

-- Scans and inventory events share these entry points. A supply-only setup
-- still needs equipped items, but should not score the entire auction catalog.
-- sameCatalog: only worn gear may have changed since the last ranking.
function G.Rank(keepCandidates, sameCatalog)
    if not AllSetDB then return end
    if G.IsModuleEnabled("gear") then return G.RankGear(keepCandidates, sameCatalog) end
    if G.IsModuleEnabled("supply") then
        G.equipped = G.ReadEquippedGear(G.GetActiveGearSpec())
        G.RankSupplies()
    end
end

function G.RankSupplies()
    if G.IsModuleEnabled("supply") then return G.RankLevelingSupplies() end
end

-- Availability is separate from the saved preference: temporarily removing
-- a folder or disabling it in the game must never reset a character's choices.
function G.ModuleUnavailable(key)
    local def = modules[key]
    if def.loaded then return end
    if def.error then return def.error end
    if C_AddOns and C_AddOns.DoesAddOnExist and not C_AddOns.DoesAddOnExist(def.addon) then
        return "缺少 " .. def.addon .. "，请完整安装并重启游戏。"
    end
    if C_AddOns and C_AddOns.GetAddOnEnableState
        and C_AddOns.GetAddOnEnableState(def.addon, UnitName("player")) == 0 then
        return "请先在游戏插件列表启用该模块并重载界面。"
    end
    if not def.onDemand then return "未加载 " .. def.addon .. "，请检查游戏插件列表。" end
end

function G.LoadModule(key)
    local def = modules[key]
    if not def then return false end
    if def.loaded then return true end
    local problem = G.ModuleUnavailable(key)
    if problem then return false, problem end
    if InCombatLockdown() then return false, "请在脱离战斗后再启用模块。" end
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    if load then
        local ok, loaded, reason = pcall(load, def.addon)
        if ok and loaded and def.loaded then return true end
        if reason == "DISABLED" then
            def.error = "请先在游戏插件列表启用该模块并重载界面。"
        end
    end
    def.error = def.error or ("无法加载 " .. def.addon .. "，请检查安装并重启游戏。")
    return false, def.error
end

function G.StartModules()
    for _, key in ipairs({"wardrobe", "professions", "classes", "scenarios", "threat", "guard", "buffs"}) do
        if Requested(modules[key]) then G.LoadModule(key) end
    end
    if G.IsModuleLoaded("wardrobe") then G.Wardrobe.ApplyEnabled() end
    if G.IsModuleLoaded("scenarios") then G.Scenarios.ApplyEnabled() end
    if G.IsModuleLoaded("threat") then G.Threat.ApplyEnabled() end
    if G.IsModuleLoaded("guard") then G.InstanceGuard.ApplyEnabled() end
    if G.IsModuleLoaded("buffs") then G.Buffs.ApplyEnabled() end
    if G.Town and G.Town.Apply then G.Town.Apply() end
    if G.Workshop then G.Workshop:ApplyEnabled() end
end

function G.SetModuleEnabled(key, enabled)
    local def = modules[key]
    if InCombatLockdown() then return false, "请在脱离战斗后再调整模块。" end
    if key == "scenarios" and not enabled and G.IsModuleLoaded(key) and G.Scenarios.Busy() then
        return false, "请等本次换装结束后再关闭。"
    end
    if enabled then
        local ok, problem = G.LoadModule(key)
        if not ok then return false, problem end
    end
    if key == "guard" then
        G.InstanceLedger().enabled = enabled
    else
        AllSetDB[def.setting] = enabled
    end
    if key == "professions" or key == "classes" then
        G.Workshop:ApplyEnabled()
    elseif key == "wardrobe" then
        if G.IsModuleLoaded(key) then G.Wardrobe.ApplyEnabled() end
    elseif key == "scenarios" then
        if G.IsModuleLoaded(key) then G.Scenarios.ApplyEnabled() end
    elseif key == "threat" then
        if G.IsModuleLoaded(key) then G.Threat.ApplyEnabled() end
    elseif key == "guard" then
        if G.IsModuleLoaded(key) then G.InstanceGuard.ApplyEnabled() end
    elseif key == "buffs" then
        if G.IsModuleLoaded(key) then G.Buffs.ApplyEnabled() end
    elseif key == "gear" then
        if not enabled then
            G.lists, G.chosen, G.gearPairChanges = nil, {}, {}
            G.slotGain, G.slotPct, G.slotCost = {}, {}, {}
        end
        G.Rank()
    elseif key == "enchant" then
        G.RefreshPrepData()
    elseif key == "supply" then
        if enabled then
            if G.IsModuleEnabled("gear") then G.RankSupplies() else G.Rank() end
        else
            G.supplyLists, G.supplyAllRecs, G.supplyChosen = {}, {}, {}
        end
        G.RefreshPrepData()
        if G.Town and G.Town.Apply then G.Town.Apply() end
    end
    return true
end
