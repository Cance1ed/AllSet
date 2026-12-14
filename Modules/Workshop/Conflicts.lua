local _, G = ...
local W = G.Workshop
local zh = GetLocale() == "zhCN" or GetLocale() == "zhTW"
local L = zh and {
    check = "检查冲突", warning = "可能冲突（%d）", title = "随身工坊 · 冲突检查",
    clear = "当前角色未发现已知冲突。", refresh = "点击重新检查，并在聊天框显示结果。",
    scope = "检查已加载插件的已知选项和游戏按键绑定。部分插件的点击操作无法读取。",
    notify = "发现可能冲突的操作", open = "输入 /prep workshop 查看或调整。",
    route = "卷轴只触发理解，锁箱只触发开锁，分解只适用于装备。",
    bag = "%s 与工坊的%s都使用 %s + 左键。",
    fix = "可更改触发按键、单独设置分解按键，或关闭另一插件的同类功能。",
    lock = "开锁", scroll = "理解卷轴", de = "分解装备",
    quick = "EllesmereUIBags 快捷操作", fojji = "FojjiCore 快速分解",
    marker = "NaowhForever 背包标记", binding = "游戏绑定「%s」",
    enchant = "NaowhForever 和工坊都启用了交易附魔，建议只保留一个面板。",
    same = "交易开锁与制毒都使用 %s，建议分别绑定。",
    bound = "%s（%s）已有绑定「%s」，工坊生效时可能暂时覆盖它。",
    legacy = "检测到独立版 QuickLock，职业助手已暂停。请停用独立版后重载界面。",
} or {
    check = "Check conflicts", warning = "Conflicts (%d)", title = "Workshop conflicts",
    clear = "No known conflicts for this character.", refresh = "Click to check again and print the results.",
    scope = "Checks supported active add-ons and game bindings. Some click handlers are not visible.",
    notify = "Possible conflicts", open = "Use /prep workshop to review your settings.",
    route = "Scrolls are deciphered, locks are picked and only gear is disenchanted.",
    bag = "%s and Workshop's %s both use %s + left-click.",
    fix = "Change the modifier, choose a separate disenchant key or turn off the duplicate action.",
    lock = "lockpicking", scroll = "scrolls", de = "disenchanting",
    quick = "EllesmereUIBags Quick Actions", fojji = "FojjiCore Quick Disenchant",
    marker = "NaowhForever bag marker", binding = "Binding '%s'",
    enchant = "Both NaowhForever and Workshop show trade enchants. Consider keeping just one panel.",
    same = "Trade lockpicking and poison crafting both use %s. Choose separate keys.",
    bound = "%s (%s) may temporarily override '%s'.",
    legacy = "QuickLock is active. Disable it and reload to use Class Tools.",
}
W.ConflictText = L

-- Read only the settings of loaded providers. A folder or a stale saved
-- variable alone is not evidence that another handler is active.
local function Read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and not W.IsSecret(value) then return value end
end

local function Loaded(name)
    return Read(C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded, name)
end

local function Binding(key, overrides)
    local action = Read(GetBindingAction, key, overrides)
    if type(action) ~= "string" or action == "" or action:match("^CLICK AllSetWorkshop")
        or (key == "F" and action == "ASSISTTARGET")
        or action == "CAMERAORSELECTORMOVE" or action == "TURNORACTION" then return end
    return _G["BINDING_NAME_" .. action] or action
end

local function Field(t, key)
    if type(t) == "table" then return t[key] end
end

local function ActiveMarker(nf)
    if not (nf and type(nf.ScrapMarker) == "table" and Loaded("NaowhForever_QoL")) then return end
    if Read(nf.ScrapMarker.On) or Read(Field(nf.BankMarker, "On"))
        or Read(Field(nf.MailMarker, "On")) then
        local mod = Read(nf.ScrapMarker.Modifier)
        if mod == "alt" or mod == "ctrl" then return mod:upper() end
    end
end

local function Scan()
    local db, nf = W.db, type(_G.NaowhForever) == "table" and _G.NaowhForever
    local result = { lines = {}, tips = {} }
    local function add(text) result.lines[#result.lines + 1] = text end
    local pick = W.classesActive and W:CanPickLock()
    if db.bagEnabled then
        local spells = {}
        local function use(spell, name)
            if spell then spells[#spells + 1] = { id = spell, name = name, key = W:ModifierFor(spell) } end
        end
        use(pick and W.SPELL_PICK_LOCK, L.lock)
        if W.classesActive then use(W:GetComprehensionSpell(), L.scroll) end
        if W.professionsActive and db.bagDisenchant and W:CanDisenchant() then
            use(W.SPELL_DISENCHANT, L.de)
        end
        local function overlap(source, key, only)
            local names = {}
            for _, s in ipairs(spells) do
                if s.key == key and (not only or s.id == only) then
                    names[#names + 1] = s.name
                    local tips = result.tips[s.id] or {}
                    tips[#tips + 1] = source
                    result.tips[s.id] = tips
                end
            end
            if #names > 0 then add(L.bag:format(source, table.concat(names, " / "), W.L["MOD_" .. key])) end
        end
        local profile = Field(Field(EllesmereUI, "_bagsDB"), "profile")
        if not EUI_CLIENT_BLOCKED and Loaded("EllesmereUIBags") and Field(profile, "bagShowQuickIcon") == true then
            overlap(L.quick, "ALT")
        end
        if Loaded("FojjiCore") and Field(Field(FojjiCoreDB, "qol"), "quickDE") == true then
            overlap(L.fojji, "ALT", W.SPELL_DISENCHANT)
        end
        local marker = ActiveMarker(nf)
        if marker then overlap(L.marker, marker) end
        local checked = {}
        for _, s in ipairs(spells) do
            if not checked[s.key] then
                checked[s.key] = true
                local binding = Binding(s.key .. "-BUTTON1", true)
                if binding then overlap(L.binding:format(binding), s.key) end
            end
        end
    end
    local settings = nf and Field(nf.Professions, "Settings")
    if W.professionsActive and db.tradeEnchant and type(settings) == "table"
        and Loaded("NaowhForever_Professions") and W:HasEnchanting()
        and Read(settings.Get, "enabled") and Read(settings.Get, "tradeEnchants")
        and not Read(nf.GamepadStandDown) then add(L.enchant) end
    local function hotkey(key, label)
        if not key or key == "" or key == "NONE" then return end
        local binding = Binding(key, true) or Binding(key, false)
        if binding then add(L.bound:format(label, key, binding)) end
        return key
    end
    local unlock = pick and db.tradeEnabled and hotkey(db.tradeHotkey, W.L.CFG_TRADE_HOTKEY)
    local poison = W.classesActive and select(2, UnitClass("player")) == "ROGUE"
        and hotkey(db.poisonHotkey, W.L.CFG_POISON_HOTKEY)
    if unlock and unlock == poison then add(L.same:format(unlock)) end
    return result
end

local reported, nextCheck, scheduled, dirty = {}, 0, false, false
function W:CheckConflicts(manual)
    if not self.active or not self.db then return end
    if InCombatLockdown() then dirty = true; return self.conflicts end
    dirty = false
    nextCheck = GetTime() + 3
    local report = Scan()
    self.conflicts = report
    if self.conflictButton then
        local n = #report.lines
        self.conflictButton.label:SetText(n == 0 and L.check or L.warning:format(n))
        self.conflictButton:SetKind(n == 0 and "subtle" or "gold")
    end
    local messages = {}
    for _, line in ipairs(report.lines) do
        if manual or not reported[line] then messages[#messages + 1] = line end
        reported[line] = true
    end
    if #messages > 0 then
        self:Print(L.notify .. "  " .. table.concat(messages, "  ") .. "  " .. L.open)
    elseif manual then
        self:Print(L.clear)
    end
    return report
end

function W:AddConflictTip(tooltip, spell)
    if GetTime() >= nextCheck then self:CheckConflicts() end
    local sources = self.conflicts and self.conflicts.tips[spell]
    if sources then tooltip:AddLine(L.notify .. " · " .. table.concat(sources, " / "), 1, 0.7, 0.3, true) end
end

function W:ShowConflictReport(tooltip)
    local report = self:CheckConflicts() or { lines = {}, tips = {} }
    tooltip:SetText(L.title)
    if #report.lines == 0 then tooltip:AddLine(L.clear, 0.4, 1, 0.7, true) end
    for _, line in ipairs(report.lines) do tooltip:AddLine(line, 1, 0.75, 0.35, true) end
    if next(report.tips) then tooltip:AddLine(L.fix, 1, 1, 1, true) end
    tooltip:AddLine(" ")
    tooltip:AddLine(L.route, 0.8, 0.9, 1, true)
    tooltip:AddLine(L.scope, 0.7, 0.75, 0.8, true)
    tooltip:AddLine(L.refresh, 0.7, 0.75, 0.8, true)
end

local watcher
function W:InitConflictWatch()
    if not self.active then
        dirty = false
        if watcher then watcher:UnregisterAllEvents() end
        return
    end
    watcher = watcher or CreateFrame("Frame")
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "ADDON_LOADED",
        "UPDATE_BINDINGS", "SPELLS_CHANGED", "SKILL_LINES_CHANGED", "TRADE_SHOW"}) do
        watcher:RegisterEvent(event)
    end
    watcher:SetScript("OnEvent", function(_, event)
        if not W.active then return end
        -- Recheck after combat only if a real change was deferred.
        if event ~= "PLAYER_REGEN_ENABLED" then dirty = true end
        if not dirty or scheduled or InCombatLockdown() then return end
        scheduled = true
        C_Timer.After(0.35, function()
            scheduled = false
            if dirty then W:CheckConflicts() end
        end)
    end)
end
