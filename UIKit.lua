local _, G = ...

-------------------------------------------------------------------------------
-- AllSet · Atmospheric Glass UI Kit (DungeonLootCoach Design System)
--
-- Features:
--   * 3 Hot-Swappable Themes (Zero /reload):
--       1. "glass"         : Deep Slate-Obsidian Translucent Glass + Sky-Blue Glow
--       2. "blizz_modern"  : Blizzard Modern Rock + Metallic Gold + Crimson CTAs
--       3. "blizz_classic" : Blizzard Classic Marble + Ornate Gold Border
--   * Crisp 1px pixel-perfect borders, top vertical wash & fading glow rules
--   * GPU-accelerated left-to-right light sweep ("Sheen") on CTAs
--   * Apple Fluid motion: ease-out open animation, smooth gliding tab indicator,
--     macOS smooth sliding switches, instant tactile 1px press offset (0 idle CPU)
--   * Native EllesmereUI font/accent bridge + origin-aware glass dropdowns
-------------------------------------------------------------------------------

local UI = {}
G.UI = UI

local skin = nil
local WHITE = "Interface\\Buttons\\WHITE8x8"
local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local PALETTES = {
    glass = {
        frame        = { 0.055, 0.071, 0.098, 0.96 },
        chrome       = { 0.071, 0.094, 0.129, 0.94 },
        panel        = { 0.039, 0.055, 0.078, 0.84 },
        field        = { 0.031, 0.043, 0.062, 0.92 },
        accent       = { 0.40, 0.70, 1.00 },
        titleColor   = { 1.00, 1.00, 1.00, 0.98 },
        eyebrowColor = { 0.50, 0.76, 1.00, 0.95 },
        wash         = { 0.40, 0.70, 1.00, 0.13 },
        line         = { 0.32, 0.44, 0.60, 0.24 },
        lineDim      = { 0.24, 0.32, 0.44, 0.18 },
        zebra        = { 0.08, 0.11, 0.16, 0.22 },
        zebraAlt     = { 0.02, 0.03, 0.05, 0.28 },
        rowHover     = { 0.40, 0.70, 1.00, 0.10 },
        cardLine     = { 0.34, 0.48, 0.66, 0.22 },
        pop          = { 0.058, 0.075, 0.104, 0.97 },
        popLine      = { 0.40, 0.70, 1.00, 0.66 },
        input        = { 0.024, 0.033, 0.048, 0.92 },
        inputLine    = 0.26,
        btn          = { 0.092, 0.120, 0.162 },
        btnHover     = { 0.130, 0.172, 0.232 },
        btnA         = 0.90,
        btnHA        = 0.98,
        btnLine      = 0.26,
        btnLineH     = 0.68,
        btnText      = 0.92,
    },
    blizz_modern = {
        frame        = { 0.078, 0.084, 0.098, 0.96 },
        chrome       = { 0.110, 0.116, 0.132, 0.92 },
        panel        = { 0.052, 0.058, 0.070, 0.88 },
        field        = { 0.038, 0.042, 0.052, 0.95 },
        accent       = { 0.95, 0.78, 0.34 },
        titleColor   = { 1.00, 0.84, 0.24, 1.00 },
        eyebrowColor = { 0.86, 0.75, 0.46, 0.94 },
        wash         = { 0.95, 0.78, 0.34, 0.10 },
        line         = { 0.64, 0.58, 0.44, 0.36 },
        lineDim      = { 0.48, 0.44, 0.34, 0.24 },
        zebra        = { 0.14, 0.15, 0.17, 0.26 },
        zebraAlt     = { 0.035, 0.038, 0.046, 0.34 },
        rowHover     = { 0.95, 0.78, 0.34, 0.12 },
        cardLine     = { 0.60, 0.54, 0.42, 0.34 },
        pop          = { 0.082, 0.088, 0.104, 0.97 },
        popLine      = { 0.90, 0.75, 0.38, 0.76 },
        input        = { 0.034, 0.038, 0.048, 0.95 },
        inputLine    = 0.36,
        btn          = { 0.145, 0.158, 0.184 },
        btnBot       = { 0.088, 0.096, 0.114 },
        btnHover     = { 0.215, 0.230, 0.262 },
        btnHoverBot  = { 0.132, 0.142, 0.165 },
        primaryTop   = { 0.60, 0.11, 0.11 },
        primaryBot   = { 0.34, 0.04, 0.04 },
        primaryHTop  = { 0.76, 0.16, 0.16 },
        primaryHBot  = { 0.46, 0.07, 0.07 },
        primaryRim   = { 0.86, 0.70, 0.34 },
        primaryText  = { 1.00, 0.88, 0.40 },
        btnA         = 0.95,
        btnHA        = 1.00,
        btnLine      = 0.42,
        btnLineH     = 0.86,
        btnText      = 0.94,
    },
    blizz_classic = {
        frame        = { 0.090, 0.068, 0.046, 0.97 },
        chrome       = { 0.130, 0.098, 0.064, 0.95 },
        panel        = { 0.066, 0.050, 0.034, 0.90 },
        field        = { 0.046, 0.034, 0.022, 0.96 },
        accent       = { 1.00, 0.82, 0.16 },
        titleColor   = { 1.00, 0.82, 0.00, 1.00 },
        eyebrowColor = { 0.90, 0.74, 0.34, 0.95 },
        wash         = { 1.00, 0.82, 0.24, 0.11 },
        line         = { 0.76, 0.60, 0.30, 0.42 },
        lineDim      = { 0.56, 0.44, 0.22, 0.28 },
        zebra        = { 0.18, 0.14, 0.09, 0.28 },
        zebraAlt     = { 0.048, 0.036, 0.022, 0.38 },
        rowHover     = { 1.00, 0.82, 0.16, 0.14 },
        cardLine     = { 0.74, 0.58, 0.28, 0.44 },
        pop          = { 0.096, 0.074, 0.050, 0.98 },
        popLine      = { 0.96, 0.76, 0.26, 0.86 },
        input        = { 0.042, 0.032, 0.020, 0.96 },
        inputLine    = 0.44,
        btn          = { 0.185, 0.138, 0.088 },
        btnBot       = { 0.105, 0.078, 0.048 },
        btnHover     = { 0.265, 0.198, 0.128 },
        btnHoverBot  = { 0.155, 0.114, 0.072 },
        primaryTop   = { 0.54, 0.07, 0.07 },
        primaryBot   = { 0.28, 0.025, 0.025 },
        primaryHTop  = { 0.72, 0.12, 0.12 },
        primaryHBot  = { 0.40, 0.045, 0.045 },
        primaryRim   = { 0.90, 0.70, 0.26 },
        primaryText  = { 1.00, 0.84, 0.12 },
        btnA         = 0.96,
        btnHA        = 1.00,
        btnLine      = 0.48,
        btnLineH     = 0.92,
        btnText      = 0.95,
    },
}

local currentTheme = "glass"
UI.P = PALETTES.glass
UI.COLORS = {
    accent = { 0.40, 0.70, 1.00 },
    up     = { 0.34, 0.88, 0.58 },
    gold   = { 1.00, 0.80, 0.26 },
    warn   = { 1.00, 0.72, 0.34 },
    bad    = { 1.00, 0.44, 0.40 },
    cyan   = { 0.38, 0.84, 1.00 },
}
UI.HEX = {
    accent = "ff66b2ff",
    up     = "ff57e094",
    gold   = "ffffcc42",
    warn   = "ffffb857",
    bad    = "ffff7066",
    dim    = "ff8190a4",
    mid    = "ffb8c4d4",
    white  = "fff4f8ff",
}

UI.THEME_LIST = {
    { key = "glass",         name = "现代玻璃" },
    { key = "blizz_modern",  name = "暴雪现代" },
    { key = "blizz_classic", name = "暴雪怀旧" },
}

function UI.IsReducedMotion()
    return AllSetDB and AllSetDB.reduceMotion == true or false
end

function UI.GetTheme()
    local saved = (AllSetDB and AllSetDB.uiTheme)
        or (AllSetGlobalDB and AllSetGlobalDB.uiTheme)
    if saved == "glass" or saved == "blizz_modern" or saved == "blizz_classic" then
        return saved
    end
    return currentTheme or "glass"
end

function UI.IsBlizzardTheme()
    local t = UI.GetTheme()
    return t == "blizz_modern" or t == "blizz_classic"
end

local function ApplyPaletteForTheme(t)
    currentTheme = (t == "blizz_modern" or t == "blizz_classic") and t or "glass"
    UI.P = PALETTES[currentTheme] or PALETTES.glass
end

function UI.SyncThemeFromDB()
    ApplyPaletteForTheme(UI.GetTheme())
    if UI.RefreshTheme then UI.RefreshTheme() end
end

function UI.SetTheme(themeKey)
    if themeKey ~= "glass" and themeKey ~= "blizz_modern" and themeKey ~= "blizz_classic" then
        themeKey = "glass"
    end
    AllSetDB = AllSetDB or {}
    AllSetDB.uiTheme = themeKey
    AllSetGlobalDB = AllSetGlobalDB or {}
    AllSetGlobalDB.uiTheme = themeKey
    ApplyPaletteForTheme(themeKey)
    if UI.RefreshTheme then UI.RefreshTheme() end
    if G.RefreshUI then G.RefreshUI() end
end

function UI.CycleTheme()
    local cur = UI.GetTheme()
    local order = { "glass", "blizz_modern", "blizz_classic" }
    local nextKey = "glass"
    for i, k in ipairs(order) do
        if k == cur then
            nextKey = order[(i % #order) + 1]
            break
        end
    end
    UI.SetTheme(nextKey)
    return nextKey
end

function UI.SetSkin(s)
    skin = s
    ApplyPaletteForTheme(UI.GetTheme())
    UI.RefreshFonts()
    if UI.RefreshTheme then UI.RefreshTheme() end
end

function UI.Accent()
    local t = UI.GetTheme()
    if t == "blizz_modern" or t == "blizz_classic" then
        local a = PALETTES[t].accent
        return a[1], a[2], a[3]
    end
    if skin and skin.GetAccentColor then
        local r, g, b = skin.GetAccentColor()
        if r and g and b then
            local sat = math.max(r, g, b) - math.min(r, g, b)
            if sat >= 0.22 then return r, g, b end
        end
    end
    return UI.COLORS.accent[1], UI.COLORS.accent[2], UI.COLORS.accent[3]
end

function UI.Mix(r, g, b, t)
    return r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
end

function UI.ToHex(r, g, b)
    return ("ff%02x%02x%02x"):format(
        math.floor((r or 1) * 255 + 0.5),
        math.floor((g or 1) * 255 + 0.5),
        math.floor((b or 1) * 255 + 0.5)
    )
end

function UI.AccentHex(lift)
    local r, g, b = UI.Accent()
    return UI.ToHex(UI.Mix(r, g, b, lift or 0.18))
end

function UI.QualityColor(quality)
    local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if qc then return qc.r, qc.g, qc.b end
    return 0.92, 0.94, 0.98
end

function UI.QualityHex(quality)
    local r, g, b = UI.QualityColor(quality)
    return UI.ToHex(r, g, b)
end

function UI.Money(value)
    value = math.floor(tonumber(value) or 0)
    if value <= 0 then return "|cff8190a4—|r" end
    local g = math.floor(value / 10000)
    local s = math.floor((value % 10000) / 100)
    local c = value % 100
    if g >= 100 then
        return ("|cffffcc42%dg|r"):format(g)
    elseif g > 0 then
        return s > 0 and ("|cffffcc42%dg|r |cffc8d2de%ds|r"):format(g, s) or ("|cffffcc42%dg|r"):format(g)
    elseif s > 0 then
        return c > 0 and ("|cffc8d2de%ds|r |cffd48a5c%dc|r"):format(s, c) or ("|cffc8d2de%ds|r"):format(s)
    end
    return ("|cffd48a5c%dc|r"):format(c)
end

function UI.MoneyIcons(value)
    value = math.floor(tonumber(value) or 0)
    if value <= 0 then return "|cff8190a4—|r" end
    if GetCoinTextureString then
        return GetCoinTextureString(value)
    end
    return UI.Money(value)
end

function UI.ColoredItemName(item)
    if not item then return "" end
    local nm = item.name or "物品"
    if item.quality and item.quality > 0 then
        return ("|c%s%s|r"):format(UI.QualityHex(item.quality), nm)
    end
    return nm
end

-------------------------------------------------------------------------------
-- Typography
-------------------------------------------------------------------------------
local fontObjects = {}
local function ResolveFont()
    if skin and skin.GetFont then
        local path, flag = skin.GetFont()
        if type(path) == "string" and path ~= "" then
            return path, type(flag) == "string" and flag or ""
        end
    end
    local path = GameFontHighlight and GameFontHighlight:GetFont()
    return path or STANDARD_TEXT_FONT, ""
end

local function StyleFont(fo, size)
    local path, flag = ResolveFont()
    fo:SetFont(path, size, flag)
    if flag:find("OUTLINE", 1, true) then
        fo:SetShadowOffset(0, 0)
        fo:SetShadowColor(0, 0, 0, 0)
    else
        fo:SetShadowOffset(1, -1)
        fo:SetShadowColor(0, 0, 0, 0.88)
    end
end

function UI.Font(size)
    local fo = fontObjects[size]
    if not fo then
        fo = CreateFont("AllSetGlassFont" .. size)
        StyleFont(fo, size)
        fontObjects[size] = fo
    end
    return fo
end

function UI.RefreshFonts()
    for size, fo in pairs(fontObjects) do StyleFont(fo, size) end
end

-------------------------------------------------------------------------------
-- Pixel-Perfect Primitives & Theme Registry
-------------------------------------------------------------------------------
function UI.PixelUnit(frame)
    local scale = frame and frame.GetEffectiveScale and frame:GetEffectiveScale()
    if not (scale and scale > 0) then return 1 end
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        return PixelUtil.GetNearestPixelSize(1, scale, 1)
    end
    local _, physH = GetPhysicalScreenSize()
    if not (physH and physH > 0) then return 1 end
    return 768 / physH / scale
end

function UI.Crisp(tex)
    if tex then
        if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
        if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    end
    return tex
end

local function ApplyGradient(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    tex:SetTexture(WHITE)
    if tex.SetGradient and CreateColor then
        local ok = pcall(tex.SetGradient, tex, orientation, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
        if ok then return end
    end
    if tex.SetGradientAlpha then
        local ok = pcall(tex.SetGradientAlpha, tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
        if ok then return end
    end
    tex:SetVertexColor(r1, g1, b1, (a1 + a2) * 0.5)
end

local accentTextures = setmetatable({}, { __mode = "k" })
local themedSurfaces = setmetatable({}, { __mode = "k" })
local themedWashes = setmetatable({}, { __mode = "k" })
local themedRules = setmetatable({}, { __mode = "k" })
local themedPills = setmetatable({}, { __mode = "k" })
local themedDiamonds = setmetatable({}, { __mode = "k" })
local themedButtons = setmetatable({}, { __mode = "k" })
local themedScanButtons = setmetatable({}, { __mode = "k" })
local themedSwitches = setmetatable({}, { __mode = "k" })
local themedTabIndicators = setmetatable({}, { __mode = "k" })
local themedTitles = setmetatable({}, { __mode = "k" })

local function AtlasExists(atlasName)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlasName) ~= nil
end

local function SetBorderShown(frame, shown)
    local bdr = frame and frame._agpBorder
    if not bdr then return end
    for i = 1, 4 do bdr[i]:SetShown(shown) end
end

function UI.SetBorderColor(frame, r, g, b, a)
    local bdr = frame and frame._agpBorder
    if not bdr then return end
    for i = 1, 4 do bdr[i]:SetColorTexture(r, g, b, a or 1) end
end

function UI.AddBorder(frame, r, g, b, a, thickness)
    local bdr = frame._agpBorder
    if not bdr then
        bdr = {}
        for i = 1, 4 do bdr[i] = UI.Crisp(frame:CreateTexture(nil, "BORDER")) end
        bdr[1]:SetPoint("TOPLEFT") bdr[1]:SetPoint("TOPRIGHT")
        bdr[2]:SetPoint("BOTTOMLEFT") bdr[2]:SetPoint("BOTTOMRIGHT")
        bdr[3]:SetPoint("TOPLEFT") bdr[3]:SetPoint("BOTTOMLEFT")
        bdr[4]:SetPoint("TOPRIGHT") bdr[4]:SetPoint("BOTTOMRIGHT")
        frame._agpBorder = bdr
    end
    local px = thickness or UI.PixelUnit(frame)
    bdr[1]:SetHeight(px)
    bdr[2]:SetHeight(px)
    bdr[3]:SetWidth(px)
    bdr[4]:SetWidth(px)
    local c = UI.P.line
    local cr, cg, cb, ca = r or c[1], g or c[2], b or c[3], a or c[4]
    for i = 1, 4 do bdr[i]:SetColorTexture(cr, cg, cb, ca) end
    return bdr
end

local function EnsureBlizzChrome(frame, role)
    if frame._blizzChrome then return frame._blizzChrome end
    local c = {}
    if role == "window" or role == "compact" then
        local tile = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        tile:SetPoint("TOPLEFT", 2, -2)
        tile:SetPoint("BOTTOMRIGHT", -2, 2)
        tile:Hide()
        c.tile = tile

        local veil = UI.Crisp(frame:CreateTexture(nil, "BACKGROUND", nil, -5))
        veil:SetPoint("TOPLEFT", 2, -2)
        veil:SetPoint("BOTTOMRIGHT", -2, 2)
        veil:Hide()
        c.veil = veil

        if role == "window" and AtlasExists("_UI-Frame-TopTileStreaks") then
            local st = frame:CreateTexture(nil, "BACKGROUND", nil, -3)
            st:SetHorizTile(true)
            pcall(st.SetAtlas, st, "_UI-Frame-TopTileStreaks", true)
            st:SetPoint("TOPLEFT", 3, -3)
            st:SetPoint("TOPRIGHT", -3, -3)
            st:SetHeight(56)
            st:SetAlpha(0.50)
            st:Hide()
            c.streaks = st
        end
    elseif role == "card" then
        local tile = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        tile:SetPoint("TOPLEFT", 2, -2)
        tile:SetPoint("BOTTOMRIGHT", -2, 2)
        tile:Hide()
        c.tile = tile
    end

    if BackdropTemplateMixin then
        local edge = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        edge:EnableMouse(false)
        edge:SetFrameLevel((frame:GetFrameLevel() or 1) + ((role == "card") and 0 or 3))
        edge:Hide()
        c.edge = edge
    end

    if role == "card" and NineSliceUtil and NineSliceUtil.GetLayout and NineSliceUtil.GetLayout("InsetFrameTemplate") then
        local inset = CreateFrame("Frame", nil, frame)
        inset:SetAllPoints()
        inset:EnableMouse(false)
        inset:SetFrameLevel(frame:GetFrameLevel() or 1)
        if pcall(NineSliceUtil.ApplyLayoutByName, inset, "InsetFrameTemplate") then
            inset:Hide()
            c.inset = inset
        end
    end

    frame._blizzChrome = c
    return c
end

local function ApplySurfaceTheme(frame, info)
    if not frame or not info then return end
    local theme = UI.GetTheme()
    local role = info.role
    local ar, ag, ab = UI.Accent()

    if role == "window" or role == "compact" then
        local bgCol = (info.usePop and UI.P.pop) or UI.P.frame
        if frame.bg then
            frame.bg:SetColorTexture(bgCol[1], bgCol[2], bgCol[3], info.alpha or bgCol[4])
        end
        if theme == "glass" then
            if frame._blizzChrome then
                if frame._blizzChrome.tile then frame._blizzChrome.tile:Hide() end
                if frame._blizzChrome.veil then frame._blizzChrome.veil:Hide() end
                if frame._blizzChrome.streaks then frame._blizzChrome.streaks:Hide() end
                if frame._blizzChrome.edge then frame._blizzChrome.edge:Hide() end
            end
            SetBorderShown(frame, true)
            UI.SetBorderColor(frame, ar, ag, ab, info.borderAlpha or 0.66)
        elseif theme == "blizz_modern" then
            local c = EnsureBlizzChrome(frame, role)
            if c.tile then
                c.tile:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
                c.tile:SetHorizTile(true)
                c.tile:SetVertTile(true)
                c.tile:SetVertexColor(0.86, 0.88, 0.92, 0.94)
                c.tile:Show()
            end
            if c.veil then
                c.veil:SetColorTexture(0.04, 0.045, 0.058, role == "window" and 0.44 or 0.50)
                c.veil:Show()
            end
            if c.streaks then c.streaks:Show() end
            if c.edge then
                local pad = (role == "window") and 4 or 3
                c.edge:ClearAllPoints()
                c.edge:SetPoint("TOPLEFT", -pad, pad)
                c.edge:SetPoint("BOTTOMRIGHT", pad, -pad)
                if c.edge._lastKind ~= "modern_" .. role then
                    c.edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = (role == "window") and 18 or 14 })
                    c.edge._lastKind = "modern_" .. role
                end
                c.edge:SetBackdropBorderColor(0.88, 0.80, 0.62, 0.98)
                c.edge:Show()
            end
            SetBorderShown(frame, true)
            UI.SetBorderColor(frame, ar, ag, ab, 0.34)
        else
            local c = EnsureBlizzChrome(frame, role)
            if c.tile then
                c.tile:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble", "REPEAT", "REPEAT")
                c.tile:SetHorizTile(true)
                c.tile:SetVertTile(true)
                c.tile:SetVertexColor(0.46, 0.36, 0.24, 0.96)
                c.tile:Show()
            end
            if c.veil then
                c.veil:SetColorTexture(0.06, 0.042, 0.024, role == "window" and 0.62 or 0.66)
                c.veil:Show()
            end
            if c.streaks then c.streaks:Hide() end
            if c.edge then
                c.edge:ClearAllPoints()
                if role == "window" then
                    c.edge:SetPoint("TOPLEFT", -9, 9)
                    c.edge:SetPoint("BOTTOMRIGHT", 9, -9)
                    if c.edge._lastKind ~= "classic_window" then
                        c.edge:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 26 })
                        c.edge._lastKind = "classic_window"
                    end
                    c.edge:SetBackdropBorderColor(1, 0.96, 0.88, 1)
                else
                    c.edge:SetPoint("TOPLEFT", -3, 3)
                    c.edge:SetPoint("BOTTOMRIGHT", 3, -3)
                    if c.edge._lastKind ~= "classic_compact" then
                        c.edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
                        c.edge._lastKind = "classic_compact"
                    end
                    c.edge:SetBackdropBorderColor(0.92, 0.74, 0.30, 1)
                end
                c.edge:Show()
            end
            SetBorderShown(frame, false)
        end
    elseif role == "card" then
        if frame.bg then
            frame.bg:SetColorTexture(UI.P.panel[1], UI.P.panel[2], UI.P.panel[3], info.alpha or UI.P.panel[4])
        end
        if theme == "glass" then
            if frame._blizzChrome then
                if frame._blizzChrome.tile then frame._blizzChrome.tile:Hide() end
                if frame._blizzChrome.edge then frame._blizzChrome.edge:Hide() end
                if frame._blizzChrome.inset then frame._blizzChrome.inset:Hide() end
            end
            SetBorderShown(frame, true)
            UI.SetBorderColor(frame, UI.P.cardLine[1], UI.P.cardLine[2], UI.P.cardLine[3], UI.P.cardLine[4])
        elseif theme == "blizz_modern" then
            local c = EnsureBlizzChrome(frame, role)
            if c.tile then
                c.tile:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble", "REPEAT", "REPEAT")
                c.tile:SetHorizTile(true)
                c.tile:SetVertTile(true)
                c.tile:SetVertexColor(0.32, 0.34, 0.38, 0.35)
                c.tile:Show()
            end
            if c.inset then
                c.inset:Show()
                if c.edge then c.edge:Hide() end
                SetBorderShown(frame, false)
            elseif c.edge then
                c.edge:ClearAllPoints()
                c.edge:SetPoint("TOPLEFT", -2, 2)
                c.edge:SetPoint("BOTTOMRIGHT", 2, -2)
                if c.edge._lastKind ~= "modern_card" then
                    c.edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 11 })
                    c.edge._lastKind = "modern_card"
                end
                c.edge:SetBackdropBorderColor(0.68, 0.62, 0.50, 0.78)
                c.edge:Show()
                SetBorderShown(frame, false)
            end
        else
            local c = EnsureBlizzChrome(frame, role)
            if c.tile then c.tile:Hide() end
            if c.inset then c.inset:Hide() end
            if c.edge then
                c.edge:ClearAllPoints()
                c.edge:SetPoint("TOPLEFT", -2, 2)
                c.edge:SetPoint("BOTTOMRIGHT", 2, -2)
                if c.edge._lastKind ~= "classic_card" then
                    c.edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
                    c.edge._lastKind = "classic_card"
                end
                c.edge:SetBackdropBorderColor(0.78, 0.62, 0.32, 0.88)
                c.edge:Show()
                SetBorderShown(frame, false)
            else
                SetBorderShown(frame, true)
                UI.SetBorderColor(frame, UI.P.cardLine[1], UI.P.cardLine[2], UI.P.cardLine[3], UI.P.cardLine[4])
            end
        end
    elseif role == "bar" then
        if info.bgTex then
            info.bgTex:SetColorTexture(UI.P.chrome[1], UI.P.chrome[2], UI.P.chrome[3], info.alpha or 0.65)
        end
        if info.lineTex then
            info.lineTex:SetColorTexture(UI.P.line[1], UI.P.line[2], UI.P.line[3], UI.P.line[4])
        end
    elseif role == "emblem" then
        if info.bgTex then info.bgTex:SetColorTexture(ar, ag, ab, 0.16) end
        UI.SetBorderColor(frame, ar, ag, ab, 0.72)
    elseif role == "input" then
        if info.bgTex then
            info.bgTex:SetColorTexture(UI.P.input[1], UI.P.input[2], UI.P.input[3], UI.P.input[4])
        end
        if frame.HasFocus and frame:HasFocus() then
            UI.SetBorderColor(frame, ar, ag, ab, 0.88)
        else
            UI.SetBorderColor(frame, UI.P.line[1], UI.P.line[2], UI.P.line[3], UI.P.inputLine)
        end
    end
end

function UI.RegisterSurface(frame, role, opts)
    opts = opts or {}
    opts.role = role
    themedSurfaces[frame] = opts
    ApplySurfaceTheme(frame, opts)
    return frame
end

function UI.RegisterTitle(fs, isEyebrow)
    themedTitles[fs] = isEyebrow and "eyebrow" or "title"
    local c = isEyebrow and UI.P.eyebrowColor or UI.P.titleColor
    if c then fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
    return fs
end

function UI.PaintAccent(tex, alpha)
    accentTextures[tex] = alpha or 1
    local r, g, b = UI.Accent()
    tex:SetColorTexture(r, g, b, alpha or 1)
end

function UI.RefreshTheme()
    local r, g, b = UI.Accent()
    for tex, a in pairs(accentTextures) do tex:SetColorTexture(r, g, b, a) end
    for frame, info in pairs(themedSurfaces) do ApplySurfaceTheme(frame, info) end
    for wash, meta in pairs(themedWashes) do
        if not meta.fixedColor then ApplyGradient(wash, "VERTICAL", r, g, b, 0, r, g, b, meta.alpha or 0.14) end
    end
    for holder, meta in pairs(themedRules) do
        holder.base:SetColorTexture(UI.P.line[1], UI.P.line[2], UI.P.line[3], UI.P.line[4])
        ApplyGradient(holder.glow, "HORIZONTAL", r, g, b, meta.alpha or 0.85, r, g, b, 0)
    end
    for pill in pairs(themedPills) do if pill._refreshColor then pill:_refreshColor() end end
    for d, meta in pairs(themedDiamonds) do
        if not meta.fixedColor then d:SetColorTexture(r, g, b, meta.alpha or 0.95) end
    end
    for btn in pairs(themedButtons) do if btn.Paint then btn:Paint(btn._over) end end
    for sb in pairs(themedScanButtons) do if sb.Paint then sb:Paint(sb._over) end end
    for sw in pairs(themedSwitches) do if sw.Paint then sw:Paint() end end
    for bar in pairs(themedTabIndicators) do bar:SetColorTexture(r, g, b, 0.98) end
    for fs, kind in pairs(themedTitles) do
        local c = (kind == "eyebrow") and UI.P.eyebrowColor or UI.P.titleColor
        if c then fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
    end
end

function UI.AddTopWash(frame, height, alpha, colorTriple)
    local wash = UI.Crisp(frame:CreateTexture(nil, "BACKGROUND", nil, 2))
    local px = UI.PixelUnit(frame)
    wash:SetPoint("TOPLEFT", px, -px)
    wash:SetPoint("TOPRIGHT", -px, -px)
    wash:SetHeight(height or 68)
    local r, g, b = UI.Accent()
    if colorTriple then r, g, b = colorTriple[1], colorTriple[2], colorTriple[3] end
    ApplyGradient(wash, "VERTICAL", r, g, b, 0, r, g, b, alpha or 0.14)
    themedWashes[wash] = { alpha = alpha or 0.14, fixedColor = colorTriple ~= nil }
    return wash
end

function UI.MakeGlowRule(parent, glowWidth, glowAlpha)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(UI.PixelUnit(parent))
    local base = UI.Crisp(holder:CreateTexture(nil, "ARTWORK", nil, 0))
    base:SetAllPoints()
    base:SetColorTexture(UI.P.line[1], UI.P.line[2], UI.P.line[3], UI.P.line[4])
    local glow = UI.Crisp(holder:CreateTexture(nil, "ARTWORK", nil, 1))
    glow:SetPoint("TOPLEFT", 0, 0)
    glow:SetPoint("BOTTOMLEFT", 0, 0)
    glow:SetWidth(glowWidth or 180)
    local r, g, b = UI.Accent()
    ApplyGradient(glow, "HORIZONTAL", r, g, b, glowAlpha or 0.85, r, g, b, 0)
    holder.base, holder.glow = base, glow
    themedRules[holder] = { alpha = glowAlpha or 0.85 }
    return holder
end

function UI.MakeLabel(parent, size, r, g, b, a)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(UI.Font(size or 12))
    fs:SetTextColor(r or 0.94, g or 0.96, b or 0.99, a or 0.94)
    return fs
end

function UI.MakeDiamond(parent, size, r, g, b, a)
    local d = UI.Crisp(parent:CreateTexture(nil, "ARTWORK"))
    d:SetSize(size or 5, size or 5)
    local ar, ag, ab = UI.Accent()
    d:SetColorTexture(r or ar, g or ag, b or ab, a or 0.95)
    if d.SetRotation then d:SetRotation(math.pi / 4) end
    themedDiamonds[d] = { fixedColor = (r ~= nil), alpha = a or 0.95 }
    return d
end

function UI.MakePill(parent, text, height, colorTriple)
    local pill = CreateFrame("Frame", nil, parent)
    pill:SetHeight(height or 19)
    pill._customColor = colorTriple
    pill.bg = UI.Crisp(pill:CreateTexture(nil, "BACKGROUND"))
    pill.bg:SetAllPoints()
    pill.bdr = UI.AddBorder(pill, 0.4, 0.7, 1.0, 0.56)
    pill.label = UI.MakeLabel(pill, 11, 1, 1, 1, 0.96)
    pill.label:SetPoint("CENTER", 0, 0)

    function pill:_refreshColor()
        local cr, cg, cb = UI.Accent()
        if self._customColor then cr, cg, cb = self._customColor[1], self._customColor[2], self._customColor[3] end
        self.bg:SetColorTexture(cr, cg, cb, 0.15)
        UI.SetBorderColor(self, cr, cg, cb, 0.62)
        self.label:SetTextColor(UI.Mix(cr, cg, cb, 0.22))
    end

    function pill:SetText(txt, customColor)
        if customColor ~= nil then self._customColor = customColor end
        self:_refreshColor()
        self.label:SetText(txt or "")
        self:SetWidth(math.max(30, math.ceil(self.label:GetStringWidth() or 20) + 14))
    end

    themedPills[pill] = true
    pill:SetText(text or "")
    return pill
end

function UI.MakeGlassCard(parent, bgAlpha)
    local card = CreateFrame("Frame", nil, parent)
    card.bg = UI.Crisp(card:CreateTexture(nil, "BACKGROUND"))
    card.bg:SetAllPoints()
    card.bg:SetColorTexture(UI.P.panel[1], UI.P.panel[2], UI.P.panel[3], bgAlpha or UI.P.panel[4])
    UI.AddBorder(card, UI.P.cardLine[1], UI.P.cardLine[2], UI.P.cardLine[3], UI.P.cardLine[4])
    UI.RegisterSurface(card, "card", { alpha = bgAlpha })
    return card
end

function UI.MakeGlassInput(parent, placeholderText)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetHeight(26)
    box:SetFontObject(UI.Font(12))
    box:SetTextColor(0.95, 0.97, 1.0, 0.96)
    box:SetAutoFocus(false)
    box:SetTextInsets(8, 8, 0, 0)
    local bg = UI.Crisp(box:CreateTexture(nil, "BACKGROUND"))
    bg:SetAllPoints()
    bg:SetColorTexture(UI.P.input[1], UI.P.input[2], UI.P.input[3], UI.P.input[4])
    UI.AddBorder(box, UI.P.line[1], UI.P.line[2], UI.P.line[3], UI.P.inputLine)
    UI.RegisterSurface(box, "input", { bgTex = bg })

    local ph = UI.MakeLabel(box, 11, 0.54, 0.62, 0.72, 0.72)
    ph:SetPoint("LEFT", 9, 0)
    ph:SetText(placeholderText or "")
    box._placeholder = ph

    box:SetScript("OnEditFocusGained", function(self)
        local r, g, b = UI.Accent()
        UI.SetBorderColor(self, r, g, b, 0.85)
    end)
    box:SetScript("OnEditFocusLost", function(self)
        UI.SetBorderColor(self, UI.P.line[1], UI.P.line[2], UI.P.line[3], UI.P.inputLine)
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

function UI.MakeSectionTitle(parent, x, y, text, colorTriple)
    local d = UI.MakeDiamond(parent, 5, colorTriple and colorTriple[1], colorTriple and colorTriple[2], colorTriple and colorTriple[3], 0.95)
    d:SetPoint("TOPLEFT", x, y - 4)
    local fs = UI.MakeLabel(parent, 13, 0.96, 0.98, 1.0, 0.96)
    if not colorTriple then UI.RegisterTitle(fs, false) end
    fs:SetPoint("LEFT", d, "RIGHT", 7, 0)
    fs:SetText(text or "")
    return fs, d
end

-------------------------------------------------------------------------------
-- GPU Sheen & Fluid Entrance Animation
-------------------------------------------------------------------------------
function UI.AttachSheen(frame, opts)
    opts = opts or {}
    local sheenW = opts.width or 64
    local peakA = opts.alpha or 0.15
    local dur = opts.duration or 0.50

    local clip = CreateFrame("Frame", nil, frame)
    clip:SetAllPoints()
    clip:SetFrameLevel((frame:GetFrameLevel() or 1) + 1)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end

    local sweep = CreateFrame("Frame", nil, clip)
    sweep:SetAllPoints()
    sweep:SetAlpha(0)

    local function MakeHalf(a1, a2)
        local t = UI.Crisp(sweep:CreateTexture(nil, "ARTWORK"))
        t:SetBlendMode("ADD")
        t:SetWidth(sheenW * 0.5)
        ApplyGradient(t, "HORIZONTAL", 1, 1, 1, a1, 1, 1, 1, a2)
        return t
    end

    local leftHalf = MakeHalf(0, peakA)
    local rightHalf = MakeHalf(peakA, 0)
    leftHalf:SetPoint("TOPLEFT", frame, "TOPLEFT", -sheenW, 0)
    leftHalf:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -sheenW, 0)
    rightHalf:SetPoint("TOPLEFT", leftHalf, "TOPRIGHT", 0, 0)
    rightHalf:SetPoint("BOTTOMLEFT", leftHalf, "BOTTOMRIGHT", 0, 0)

    local ag = sweep:CreateAnimationGroup()
    local hold = ag:CreateAnimation("Alpha")
    hold:SetFromAlpha(1)
    hold:SetToAlpha(1)
    hold:SetDuration(dur)

    local move = ag:CreateAnimation("Translation")
    move:SetDuration(dur)
    if move.SetSmoothing then move:SetSmoothing("IN_OUT") end
    ag:SetScript("OnFinished", function() sweep:SetAlpha(0) end)
    ag:SetScript("OnStop", function() sweep:SetAlpha(0) end)

    frame._agpSheenAG, frame._agpSheenMove, frame._agpSheenSweep = ag, move, sweep

    function frame:PlaySheen(force)
        if UI.IsReducedMotion() then return end
        if self._agpSheenAG:IsPlaying() then
            if not force then return end
            self._agpSheenAG:Stop()
        end
        local w = self:GetWidth() or 100
        self._agpSheenMove:SetOffset(w + sheenW * 2, 0)
        self._agpSheenSweep:SetAlpha(1)
        self._agpSheenAG:Play()
    end

    frame:HookScript("OnHide", function(self)
        if self._agpSheenAG and self._agpSheenAG:IsPlaying() then self._agpSheenAG:Stop() end
        if self._agpSheenSweep then self._agpSheenSweep:SetAlpha(0) end
    end)
    return clip
end

function UI.AnimateOpen(frame, opts)
    if not frame then return end
    opts = opts or {}
    if frame._agpOpenAG and frame._agpOpenAG:IsPlaying() then frame._agpOpenAG:Stop() end

    local reduced = UI.IsReducedMotion()
    local dur = reduced and 0.10 or (opts.duration or 0.16)
    local fromScale = reduced and 1.0 or (opts.fromScale or 0.97)

    local ag = frame._agpOpenAG
    if not ag then
        ag = frame:CreateAnimationGroup()
        local fade = ag:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        if fade.SetSmoothing then fade:SetSmoothing("OUT") end
        ag._fade = fade

        local sc = ag:CreateAnimation("Scale")
        if sc.SetSmoothing then sc:SetSmoothing("OUT") end
        ag._scale = sc

        ag:SetScript("OnFinished", function() frame:SetAlpha(1) end)
        ag:SetScript("OnStop", function() frame:SetAlpha(1) end)
        frame._agpOpenAG = ag
    end

    ag._fade:SetDuration(dur)
    ag._scale:SetDuration(dur)
    if ag._scale.SetOrigin then pcall(ag._scale.SetOrigin, ag._scale, opts.origin or "CENTER", 0, 0) end
    if ag._scale.SetScaleFrom then
        ag._scale:SetScaleFrom(fromScale, fromScale)
        ag._scale:SetScaleTo(1, 1)
    elseif ag._scale.SetFromScale then
        ag._scale:SetFromScale(fromScale, fromScale)
        ag._scale:SetToScale(1, 1)
    end
    frame:SetAlpha(1)
    frame:Show()
    ag:Play()
end

-------------------------------------------------------------------------------
-- Tactile Glass Button, Split-Cell Scan Button, Sliding Switch, Check, IconBox
-------------------------------------------------------------------------------
function UI.MakeButton(parent, w, h, text, kind)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, h)
    btn._kind = kind or "default"
    btn._down = false

    btn.bg = UI.Crisp(btn:CreateTexture(nil, "BACKGROUND"))
    btn.bg:SetAllPoints()
    btn.bdr = UI.AddBorder(btn, UI.P.line[1], UI.P.line[2], UI.P.line[3], 0.22)

    local sheenClip = UI.AttachSheen(btn, {
        width = math.max(38, math.min(80, (w or 90) * 0.65)),
        alpha = (kind == "primary" or kind == "gold") and 0.16 or 0.10,
        duration = 0.48,
    })

    local contentLayer = CreateFrame("Frame", nil, btn)
    contentLayer:SetAllPoints()
    contentLayer:SetFrameLevel(sheenClip:GetFrameLevel() + 2)
    btn._content = contentLayer

    local lbl = UI.MakeLabel(contentLayer, 12, 0.94, 0.96, 0.99, 0.94)
    lbl:SetPoint("CENTER", 0, 0)
    lbl:SetText(text or "")
    btn.label = lbl

    function btn:SetKind(k)
        self._kind = k or "default"
        self:Paint(self._over)
    end

    function btn:UpdatePressOffset()
        local px = UI.PixelUnit(self)
        local dy = (self._down and self:IsEnabled()) and -px or 0
        self._content:ClearAllPoints()
        self._content:SetPoint("TOPLEFT", self, "TOPLEFT", 0, dy)
        self._content:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, dy)
    end

    function btn:Paint(over)
        self._over = over and true or false
        local P = UI.P
        self.bg:SetVertexColor(1, 1, 1, 1)
        if not self:IsEnabled() then
            self.bg:SetColorTexture(0.06, 0.08, 0.10, 0.55)
            UI.SetBorderColor(self, 0.30, 0.38, 0.48, 0.16)
            self.label:SetTextColor(0.55, 0.62, 0.70, 0.45)
            self:UpdatePressOffset()
            return
        end

        if UI.IsBlizzardTheme() then
            local r, g, b = UI.Accent()
            if self._isClose or self._kind == "primary" then
                local top = over and P.primaryHTop or P.primaryTop
                local bot = over and P.primaryHBot or P.primaryBot
                ApplyGradient(self.bg, "VERTICAL", bot[1], bot[2], bot[3], 0.98, top[1], top[2], top[3], 0.98)
                UI.SetBorderColor(self, P.primaryRim[1], P.primaryRim[2], P.primaryRim[3], over and 1.0 or 0.80)
                if over then self.label:SetTextColor(1, 1, 1, 1) else self.label:SetTextColor(P.primaryText[1], P.primaryText[2], P.primaryText[3], 1) end
            elseif self._kind == "gold" then
                if over then ApplyGradient(self.bg, "VERTICAL", 0.38, 0.25, 0.04, 0.98, 0.66, 0.46, 0.09, 0.98)
                else ApplyGradient(self.bg, "VERTICAL", 0.26, 0.17, 0.03, 0.95, 0.48, 0.33, 0.06, 0.95) end
                UI.SetBorderColor(self, 1.0, 0.84, 0.28, over and 1.0 or 0.84)
                self.label:SetTextColor(1.0, 0.94, 0.64, 1)
            elseif self._kind == "up" then
                self.bg:SetColorTexture(0.14, 0.44, 0.26, over and 0.50 or 0.28)
                UI.SetBorderColor(self, 0.34, 0.88, 0.58, over and 0.95 or 0.62)
                self.label:SetTextColor(0.76, 1.0, 0.84, 1)
            elseif self._kind == "danger" then
                self.bg:SetColorTexture(0.60, 0.10, 0.10, over and 0.40 or 0.18)
                UI.SetBorderColor(self, 0.86, 0.32, 0.28, over and 0.95 or 0.50)
                self.label:SetTextColor(1.0, 0.78, 0.74, over and 1 or 0.90)
            elseif self._kind == "subtle" then
                local top = over and P.btnHover or P.btn
                local bot = over and P.btnHoverBot or P.btnBot
                ApplyGradient(self.bg, "VERTICAL", bot[1], bot[2], bot[3], over and 0.94 or 0.78, top[1], top[2], top[3], over and 0.94 or 0.78)
                if over then UI.SetBorderColor(self, r, g, b, 0.78) self.label:SetTextColor(1.0, 0.94, 0.72, 1)
                else UI.SetBorderColor(self, P.line[1], P.line[2], P.line[3], P.btnLine) self.label:SetTextColor(0.90, 0.86, 0.78, 0.90) end
            else
                local top = over and P.btnHover or P.btn
                local bot = over and P.btnHoverBot or P.btnBot
                ApplyGradient(self.bg, "VERTICAL", bot[1], bot[2], bot[3], over and P.btnHA or P.btnA, top[1], top[2], top[3], over and P.btnHA or P.btnA)
                if over then UI.SetBorderColor(self, r, g, b, P.btnLineH) self.label:SetTextColor(1.0, 0.95, 0.76, 1)
                else UI.SetBorderColor(self, P.line[1], P.line[2], P.line[3], P.btnLine + 0.12) self.label:SetTextColor(0.95, 0.91, 0.82, 0.95) end
            end
            self:UpdatePressOffset()
            return
        end

        if self._kind == "primary" then
            local r, g, b = UI.Accent()
            self.bg:SetColorTexture(r, g, b, over and 0.40 or 0.24)
            UI.SetBorderColor(self, r, g, b, over and 1.0 or 0.72)
            self.label:SetTextColor(1, 1, 1, 1)
        elseif self._kind == "gold" then
            local r, g, b = UI.COLORS.gold[1], UI.COLORS.gold[2], UI.COLORS.gold[3]
            self.bg:SetColorTexture(r, g, b, over and 0.34 or 0.20)
            UI.SetBorderColor(self, r, g, b, over and 1.0 or 0.76)
            self.label:SetTextColor(1.0, 0.95, 0.72, 1)
        elseif self._kind == "up" then
            local r, g, b = UI.COLORS.up[1], UI.COLORS.up[2], UI.COLORS.up[3]
            self.bg:SetColorTexture(r, g, b, over and 0.30 or 0.16)
            UI.SetBorderColor(self, r, g, b, over and 0.95 or 0.60)
            self.label:SetTextColor(0.80, 1.0, 0.88, 1)
        elseif self._kind == "danger" then
            local r, g, b = UI.COLORS.bad[1], UI.COLORS.bad[2], UI.COLORS.bad[3]
            self.bg:SetColorTexture(r, g, b, over and 0.26 or 0.11)
            UI.SetBorderColor(self, r, g, b, over and 0.90 or 0.42)
            self.label:SetTextColor(1.0, 0.78, 0.76, over and 1 or 0.90)
        elseif self._kind == "subtle" then
            local r, g, b = UI.Accent()
            if over then
                self.bg:SetColorTexture(r, g, b, 0.14)
                UI.SetBorderColor(self, r, g, b, 0.52)
                self.label:SetTextColor(1, 1, 1, 0.98)
            else
                self.bg:SetColorTexture(0.10, 0.14, 0.20, 0.42)
                UI.SetBorderColor(self, 0.36, 0.48, 0.64, 0.22)
                self.label:SetTextColor(0.84, 0.89, 0.95, 0.86)
            end
        else
            local c = over and P.btnHover or P.btn
            local r, g, b = UI.Accent()
            self.bg:SetColorTexture(c[1], c[2], c[3], over and P.btnHA or P.btnA)
            if over then UI.SetBorderColor(self, r, g, b, P.btnLineH)
            else UI.SetBorderColor(self, 0.36, 0.48, 0.64, P.btnLine) end
            self.label:SetTextColor(1, 1, 1, over and 1 or P.btnText)
        end
        self:UpdatePressOffset()
    end

    themedButtons[btn] = true
    btn:SetScript("OnEnter", function(self)
        self:Paint(true)
        if self:IsEnabled() and (self:GetWidth() or 0) >= 38 then
            if self._kind == "primary" or self._kind == "gold" or self._kind == "default" or self._sheenAlways then
                self:PlaySheen()
            end
        end
        if self._tooltipFn then
            GameTooltip:SetOwner(self, self._tipAnchor or "ANCHOR_TOP")
            self._tooltipFn(GameTooltip)
            GameTooltip:Show()
        elseif self._tipTitle then
            GameTooltip:SetOwner(self, self._tipAnchor or "ANCHOR_TOP")
            GameTooltip:SetText(self._tipTitle, 1, 1, 1)
            if self._tipBody then GameTooltip:AddLine(self._tipBody, 0.78, 0.84, 0.92, true) end
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self._down = false
        self:Paint(false)
        if self._tooltipFn or self._tipTitle then GameTooltip:Hide() end
    end)
    btn:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self._down = true; self:UpdatePressOffset() end end)
    btn:SetScript("OnMouseUp", function(self) self._down = false; self:UpdatePressOffset() end)
    btn:SetScript("OnEnable", function(self) self:Paint(self._over) end)
    btn:SetScript("OnDisable", function(self) self._down = false; self:Paint(false) end)
    btn:Paint(false)
    return btn
end

function UI.AddChevron(btn)
    if not btn or btn._chevron then return btn end
    local tex = btn._content:CreateTexture(nil, "OVERLAY")
    tex:SetSize(10, 10)
    tex:SetPoint("RIGHT", -6, 0)
    tex:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    tex:SetDesaturated(true)
    tex:SetVertexColor(0.84, 0.90, 0.98, 0.86)
    if tex.SetRotation then tex:SetRotation(-math.pi / 2) end
    btn.label:ClearAllPoints()
    btn.label:SetPoint("LEFT", 7, 0)
    btn.label:SetPoint("RIGHT", tex, "LEFT", -3, 0)
    btn.label:SetJustifyH("CENTER")
    btn.label:SetWordWrap(false)
    btn._chevron = tex
    return btn
end

function UI.MakeScanButton(parent, width, height, text, iconTex, kind)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 126, height or 28)
    b._kind = kind or "primary"
    b._down = false

    b.bg = UI.Crisp(b:CreateTexture(nil, "BACKGROUND"))
    b.bg:SetAllPoints()
    b.bdr = UI.AddBorder(b, UI.COLORS.accent[1], UI.COLORS.accent[2], UI.COLORS.accent[3], 0.62)

    local px = UI.PixelUnit(b)
    local cellW = height or 28
    b.cell = UI.Crisp(b:CreateTexture(nil, "BACKGROUND", nil, 2))
    b.cell:SetPoint("TOPLEFT", px, -px)
    b.cell:SetPoint("BOTTOMLEFT", px, px)
    b.cell:SetWidth(cellW - 2 * px)

    b.rule = UI.Crisp(b:CreateTexture(nil, "BORDER", nil, 1))
    b.rule:SetPoint("TOPLEFT", cellW - px, -px)
    b.rule:SetPoint("BOTTOMLEFT", cellW - px, px)
    b.rule:SetWidth(px)

    local sheenClip = UI.AttachSheen(b, { width = 58, alpha = 0.18, duration = 0.52 })
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints()
    over:SetFrameLevel(sheenClip:GetFrameLevel() + 2)
    b._content = over

    local isz = math.max(14, cellW - 10)
    b.icon = UI.Crisp(over:CreateTexture(nil, "ARTWORK"))
    b.icon:SetSize(isz, isz)
    b.icon:SetPoint("CENTER", b.cell, "CENTER", 0, 0)
    b.icon:SetTexture(iconTex or QUESTION_ICON)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    b.label = UI.MakeLabel(over, 12, 1, 1, 1, 0.96)
    b.label:SetPoint("LEFT", cellW + 6, 0)
    b.label:SetPoint("RIGHT", -6, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetWordWrap(false)
    b.label:SetText(text or "")

    function b:SetKind(k)
        self._kind = k or "primary"
        self:Paint(self._over)
    end

    function b:Paint(overState)
        self._over = overState and true or false
        local dis = not self:IsEnabled()
        local r, g, bl
        if dis then
            r, g, bl = 0.45, 0.52, 0.62
        elseif self._kind == "danger" then
            r, g, bl = UI.COLORS.bad[1], UI.COLORS.bad[2], UI.COLORS.bad[3]
        elseif self._kind == "gold" then
            r, g, bl = UI.COLORS.gold[1], UI.COLORS.gold[2], UI.COLORS.gold[3]
        elseif self._kind == "up" then
            r, g, bl = UI.COLORS.up[1], UI.COLORS.up[2], UI.COLORS.up[3]
        else
            r, g, bl = UI.Accent()
        end
        self.cell:SetColorTexture(r, g, bl, dis and 0.08 or (self._over and 0.30 or 0.16))
        self.rule:SetColorTexture(r, g, bl, dis and 0.22 or (self._over and 0.65 or 0.36))
        UI.SetBorderColor(self, r, g, bl, dis and 0.26 or (self._over and 1.0 or 0.64))
        self.bg:SetColorTexture(UI.P.chrome[1], UI.P.chrome[2], UI.P.chrome[3], dis and 0.72 or (self._over and 1.0 or 0.94))
        self.label:SetTextColor(1, 1, 1, dis and 0.45 or (self._over and 1 or 0.94))
        self.icon:SetDesaturated(dis)

        local p = UI.PixelUnit(self)
        local dy = (self._down and not dis) and -p or 0
        self._content:ClearAllPoints()
        self._content:SetPoint("TOPLEFT", self, "TOPLEFT", 0, dy)
        self._content:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, dy)
    end

    b:SetScript("OnEnter", function(self)
        self:Paint(true)
        if self:IsEnabled() then self:PlaySheen() end
        if self._tooltipFn then
            GameTooltip:SetOwner(self, self._tipAnchor or "ANCHOR_TOP")
            self._tooltipFn(GameTooltip)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self._down = false
        self:Paint(false)
        if self._tooltipFn then GameTooltip:Hide() end
    end)
    b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self._down = true; self:Paint(true) end end)
    b:SetScript("OnMouseUp", function(self) self._down = false; self:Paint(self._over) end)
    b:SetScript("OnEnable", function(self) self:Paint(self._over) end)
    b:SetScript("OnDisable", function(self) self._down = false; self:Paint(false) end)
    themedScanButtons[b] = true
    b:Paint(false)
    return b
end

-------------------------------------------------------------------------------
-- Smooth Sliding Switch (0 Idle CPU)
-------------------------------------------------------------------------------
local slidingSwitches = {}
local switchDriver = CreateFrame("Frame")
switchDriver:Hide()
switchDriver:SetScript("OnUpdate", function(self, dt)
    local any = false
    for sw in pairs(slidingSwitches) do
        local target = sw._checked and 1 or 0
        local speed = dt / 0.13
        if sw._pos < target then sw._pos = math.min(target, sw._pos + speed)
        else sw._pos = math.max(target, sw._pos - speed) end
        sw:Paint()
        if sw._pos == target then slidingSwitches[sw] = nil else any = true end
    end
    if not any then self:Hide() end
end)

function UI.MakeSwitch(parent, onChange)
    local sw = CreateFrame("Button", nil, parent)
    sw:SetSize(32, 16)
    sw._checked, sw._pos, sw._hover = false, 0, false
    sw.track = UI.Crisp(sw:CreateTexture(nil, "BACKGROUND"))
    sw.track:SetAllPoints()
    sw.bdr = UI.AddBorder(sw, 0.34, 0.44, 0.58, 0.42)
    sw.fill = UI.Crisp(sw:CreateTexture(nil, "BACKGROUND", nil, 2))
    sw.fill:SetPoint("TOPLEFT", 1, -1)
    sw.fill:SetPoint("BOTTOMLEFT", 1, 1)
    sw.knob = UI.Crisp(sw:CreateTexture(nil, "OVERLAY"))
    sw.knob:SetSize(12, 12)

    function sw:Paint()
        local p = self._pos
        local ep = 1 - (1 - p) * (1 - p) * (1 - p)
        local ar, ag, ab = UI.Accent()
        local lift = self._hover and 0.08 or 0
        local tr, ln = UI.P.input, UI.P.line
        self.track:SetColorTexture(tr[1] + lift * 0.6, tr[2] + lift * 0.6, tr[3] + lift * 0.6, 0.96)
        if ep > 0.02 then
            self.fill:Show()
            self.fill:SetWidth(math.max(2, (self:GetWidth() - 2) * ep))
            self.fill:SetColorTexture(ar, ag, ab, 0.38 + 0.36 * ep)
        else
            self.fill:Hide()
        end
        UI.SetBorderColor(self, ln[1] + (ar - ln[1]) * ep, ln[2] + (ag - ln[2]) * ep, ln[3] + (ab - ln[3]) * ep, 0.44 + 0.46 * ep + (self._hover and 0.12 or 0))
        self.knob:SetColorTexture(0.72 + 0.28 * ep, 0.75 + 0.25 * ep, 0.82 + 0.18 * ep, 1)
        self.knob:ClearAllPoints()
        self.knob:SetPoint("LEFT", self, "LEFT", 2 + ep * 16, 0)
    end

    function sw:SetChecked(val, animate)
        self._checked = val and true or false
        local target = self._checked and 1 or 0
        if animate and not UI.IsReducedMotion() and self._pos ~= target then
            slidingSwitches[self] = true
            switchDriver:Show()
        else
            self._pos = target
            slidingSwitches[self] = nil
        end
        self:Paint()
    end

    sw:SetScript("OnClick", function(self)
        self:SetChecked(not self._checked, true)
        if onChange then onChange(self._checked) end
    end)
    sw:SetScript("OnEnter", function(self)
        self._hover = true
        self:Paint()
        if self._tipTitle or self._tipBody then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            if self._tipTitle then GameTooltip:SetText(self._tipTitle, 1, 1, 1) end
            if self._tipBody then GameTooltip:AddLine(self._tipBody, 0.78, 0.84, 0.92, true) end
            GameTooltip:Show()
        end
    end)
    sw:SetScript("OnLeave", function(self)
        self._hover = false
        self:Paint()
        if self._tipTitle or self._tipBody then GameTooltip:Hide() end
    end)
    themedSwitches[sw] = true
    sw:Paint()
    return sw
end

-------------------------------------------------------------------------------
-- Smooth Gliding Tab Indicator Bar
-------------------------------------------------------------------------------
function UI.CreateTabIndicator(parent, height)
    local bar = UI.Crisp(parent:CreateTexture(nil, "OVERLAY"))
    bar:SetHeight(height or 2)
    local r, g, b = UI.Accent()
    bar:SetColorTexture(r, g, b, 0.98)

    local driver = CreateFrame("Frame", nil, parent)
    driver:Hide()
    local curX, curW = nil, nil
    local fromX, fromW, toX, toW = 0, 80, 0, 80
    local elapsed, dur = 0, 0.18

    local function place(x, w)
        curX, curW = x, w
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, 0)
        bar:SetWidth(math.max(12, w))
    end

    driver:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        local t = math.min(1, elapsed / dur)
        local e = 1 - (1 - t) * (1 - t) * (1 - t)
        place(fromX + (toX - fromX) * e, fromW + (toW - fromW) * e)
        if t >= 1 then self:Hide() end
    end)

    function bar:MoveTo(targetBtn, instant)
        if not targetBtn then return end
        local pLeft, bLeft = parent:GetLeft(), targetBtn:GetLeft()
        local bw = targetBtn:GetWidth() or 80
        local targetX = (pLeft and bLeft) and (bLeft - pLeft) or (targetBtn._tabX or 0)
        if instant or curX == nil or UI.IsReducedMotion() then
            driver:Hide()
            place(targetX, bw)
        else
            fromX, fromW, toX, toW, elapsed = curX, curW or bw, targetX, bw, 0
            driver:Show()
        end
    end

    themedTabIndicators[bar] = true
    return bar
end

-------------------------------------------------------------------------------
-- Vivid Green Checklist Checkbox & Quality-Framed Icon Box
-------------------------------------------------------------------------------
function UI.MakeCheck(parent, size, onToggle)
    local s = size or 17
    local cb = CreateFrame("Button", nil, parent)
    cb:SetSize(s, s)
    cb.bg = UI.Crisp(cb:CreateTexture(nil, "BACKGROUND"))
    cb.bg:SetAllPoints()
    cb.bdr = UI.AddBorder(cb, 0.36, 0.48, 0.64, 0.34)

    local mark = cb:CreateTexture(nil, "OVERLAY")
    mark:SetSize(s + 2, s + 2)
    mark:SetPoint("CENTER", 0, 0)
    local okAtlas = pcall(mark.SetAtlas, mark, "common-icon-checkmark")
    if not okAtlas or not mark:GetAtlas() then
        mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end
    mark:SetDesaturated(false)
    mark:SetVertexColor(1, 1, 1, 1)
    cb.mark = mark
    cb._checked = false

    function cb:SetChecked(val)
        self._checked = val and true or false
        if self._checked then
            local r, g, b = UI.COLORS.up[1], UI.COLORS.up[2], UI.COLORS.up[3]
            self.bg:SetColorTexture(r * 0.22, g * 0.22, b * 0.22, 0.94)
            UI.SetBorderColor(self, r, g, b, 0.92)
            self.mark:Show()
        else
            self.bg:SetColorTexture(0.03, 0.04, 0.06, 0.90)
            UI.SetBorderColor(self, 0.36, 0.48, 0.64, 0.36)
            self.mark:Hide()
        end
    end

    cb:SetScript("OnClick", function(self)
        local nextVal = not self._checked
        self:SetChecked(nextVal)
        if onToggle then onToggle(self, nextVal) end
    end)
    cb:SetChecked(false)
    return cb
end

function UI.MakeIconBox(parent, size)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(size or 32, size or 32)
    f.bg = UI.Crisp(f:CreateTexture(nil, "BACKGROUND"))
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.03, 0.04, 0.06, 1)
    f.bdr = UI.AddBorder(f, 0.45, 0.55, 0.68, 0.85)
    f.tex = UI.Crisp(f:CreateTexture(nil, "ARTWORK"))
    f.tex:SetPoint("TOPLEFT", 1, -1)
    f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    function f:SetItem(itemID, link, icon, quality, dimmed)
        self._itemID = itemID
        self._link = link
        self.tex:SetTexture(icon or QUESTION_ICON)
        self.tex:SetDesaturated(dimmed and true or false)
        self.tex:SetAlpha(dimmed and 0.45 or 1)
        if dimmed then
            UI.SetBorderColor(self, 0.32, 0.38, 0.46, 0.45)
        elseif quality and quality > 0 then
            local r, g, b = UI.QualityColor(quality)
            UI.SetBorderColor(self, r, g, b, 0.92)
        else
            UI.SetBorderColor(self, 0.42, 0.52, 0.66, 0.72)
        end
    end

    f:SetScript("OnClick", function(self)
        if IsShiftKeyDown() and self._link and ChatEdit_InsertLink then
            ChatEdit_InsertLink(self._link)
        end
    end)
    return f
end

-------------------------------------------------------------------------------
-- Origin-Aware Animated Glass Dropdown (Scrollable for 28 Specs / Menus)
-------------------------------------------------------------------------------
local activeDropdown = nil

function UI.HideDropdown()
    if activeDropdown and activeDropdown.blocker then
        activeDropdown.blocker:Hide()
    end
end

function UI.ShowDropdown(anchor, entries, width, anchorMode)
    if not anchor or not entries or #entries == 0 then return end
    if not activeDropdown then
        local blocker = CreateFrame("Button", nil, UIParent)
        blocker:SetAllPoints(UIParent)
        blocker:SetFrameStrata("FULLSCREEN_DIALOG")
        blocker:SetFrameLevel(48)
        blocker:RegisterForClicks("AnyUp")
        blocker:SetScript("OnClick", function() blocker:Hide() end)
        blocker:Hide()

        local box = CreateFrame("Frame", nil, blocker)
        box:SetFrameStrata("FULLSCREEN_DIALOG")
        box:SetFrameLevel(50)
        box:SetClampedToScreen(true)
        box:EnableMouse(true)
        box:EnableMouseWheel(true)
        box.bg = UI.Crisp(box:CreateTexture(nil, "BACKGROUND"))
        box.bg:SetAllPoints()
        local ar, ag, ab = UI.Accent()
        UI.AddBorder(box, ar, ag, ab, 0.56)
        UI.AddTopWash(box, 36, 0.12)
        UI.RegisterSurface(box, "compact", { usePop = true, alpha = 0.98, borderAlpha = 0.56 })

        activeDropdown = { blocker = blocker, box = box, rows = {}, scroll = 0, entries = {} }
    end

    local dd = activeDropdown
    if dd.blocker:IsShown() and dd.anchor == anchor then
        dd.blocker:Hide()
        return
    end
    dd.anchor = anchor
    dd.entries = entries
    dd.scroll = 0
    local w = width or 236
    local maxVis = math.min(#entries, 14)
    local rowH = 24
    dd.box:SetSize(w, maxVis * rowH + 12)

    local function RenderRows()
        local ar, ag, ab = UI.Accent()
        local maxScroll = math.max(0, #dd.entries - maxVis)
        dd.scroll = math.max(0, math.min(maxScroll, dd.scroll))
        for i = 1, #dd.rows do dd.rows[i]:Hide() end
        for i = 1, maxVis do
            local item = dd.entries[dd.scroll + i]
            local row = dd.rows[i]
            if not row then
                row = CreateFrame("Button", nil, dd.box)
                row:SetHeight(rowH)
                row.bg = UI.Crisp(row:CreateTexture(nil, "BACKGROUND"))
                row.bg:SetAllPoints()
                row.bar = UI.Crisp(row:CreateTexture(nil, "ARTWORK"))
                row.bar:SetPoint("TOPLEFT", 0, -2)
                row.bar:SetPoint("BOTTOMLEFT", 0, 2)
                row.bar:SetWidth(2)
                row.bar:Hide()
                row.check = row:CreateTexture(nil, "OVERLAY")
                row.check:SetSize(13, 13)
                row.check:SetPoint("LEFT", 8, 0)
                local okAt = pcall(row.check.SetAtlas, row.check, "common-icon-checkmark")
                if not okAt or not row.check:GetAtlas() then row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check") end
                row.sub = UI.MakeLabel(row, 10, 0.62, 0.70, 0.80, 0.85)
                row.sub:SetPoint("RIGHT", -8, 0)
                row.label = UI.MakeLabel(row, 12, 0.92, 0.95, 0.99, 0.94)
                row.label:SetPoint("LEFT", 26, 0)
                row.label:SetPoint("RIGHT", row.sub, "LEFT", -6, 0)
                row.label:SetJustifyH("LEFT")
                row.label:SetWordWrap(false)
                dd.rows[i] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 4, -6 - (i - 1) * rowH)
            row:SetPoint("TOPRIGHT", -4, -6 - (i - 1) * rowH)
            if item.isHeader then
                row:EnableMouse(false)
                row.bg:SetColorTexture(0, 0, 0, 0)
                row.bar:Hide()
                row.check:Hide()
                row.label:ClearAllPoints()
                row.label:SetPoint("LEFT", 8, 0)
                row.label:SetPoint("RIGHT", -8, 0)
                row.label:SetText(("|c%s%s|r"):format(UI.AccentHex(0.20), item.text or ""))
                row.sub:SetText("")
            else
                row:EnableMouse(true)
                row.label:ClearAllPoints()
                row.label:SetPoint("LEFT", 26, 0)
                row.label:SetPoint("RIGHT", row.sub, "LEFT", -6, 0)
                row.label:SetText(item.text or "")
                row.sub:SetText(item.sub or "")
                row.check:SetShown(item.checked and true or false)
                row.bar:SetColorTexture(ar, ag, ab, 0.95)
                row.bar:SetShown(item.checked and true or false)
                if item.checked then
                    row.bg:SetColorTexture(ar, ag, ab, 0.16)
                else
                    row.bg:SetColorTexture(0, 0, 0, 0)
                end
                row:SetScript("OnEnter", function(self)
                    self.bg:SetColorTexture(ar, ag, ab, 0.22)
                    self.bar:Show()
                end)
                row:SetScript("OnLeave", function(self)
                    if item.checked then
                        self.bg:SetColorTexture(ar, ag, ab, 0.16)
                        self.bar:Show()
                    else
                        self.bg:SetColorTexture(0, 0, 0, 0)
                        self.bar:Hide()
                    end
                end)
                row:SetScript("OnClick", function()
                    dd.blocker:Hide()
                    if item.onClick then item.onClick() end
                end)
            end
            row:Show()
        end
    end

    dd.box:SetScript("OnMouseWheel", function(_, delta)
        dd.scroll = dd.scroll - delta * 2
        RenderRows()
    end)

    dd.box:ClearAllPoints()
    if anchorMode == "TOPLEFT" then
        dd.box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    else
        dd.box:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
    end
    RenderRows()
    dd.blocker:Show()
    UI.AnimateOpen(dd.box, { duration = 0.12, fromScale = 0.96, origin = "TOP" })
end
