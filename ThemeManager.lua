local addonName, NS = ...
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068 / OPT-5)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

-- ============================================================
-- WOWEngine Dual Visual Theme Manager (FU-001 / FU-124)
-- Exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- 100% Blizzard TOS/API Compliant: pure visual styling, zero protected hooks.
-- ============================================================
-- Supports two live-switchable themes (no /reload required):
--   "default" — IllusoryBias Navy & Gold (#0A192F / #F5A623)
--   "wow"     — Questie Journey-Grade Modern-Classic Dark Umber & 1px Antique Bronze
-- ============================================================

NS.Theme = NS.Theme or {}
local Theme = NS.Theme

Theme.registered = Theme.registered or {}
Theme.registeredMap = Theme.registeredMap or {}
Theme.toggleButtons = Theme.toggleButtons or {}
Theme.listeners = Theme.listeners or {}

Theme.THEMES = {
    default = {
        id = "default",
        label = "Default",
        displayName = "IllusoryBias Navy & Gold",
        buttonText = "Theme: Default",
        window = {
            backdrop = {
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 14,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            },
            bgColor = { 0.039, 0.098, 0.184, 0.99 },       -- Solid #0A192F (zero bleed-through)
            underlayColor = { 0.039, 0.098, 0.184, 0.99 },
            borderColor = { 0.961, 0.651, 0.137, 0.98 },   -- #F5A623
            headerBarColor = { 0.06, 0.16, 0.34, 0.98 },
            headerBorderColor = { 0.22, 0.44, 0.72, 0.85 },
            headerInset = 4,
            closeOffset = 4,
            contentPad = 14,
        },
        panel = {
            backdrop = {
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 12,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            },
            bgColor = { 0.059, 0.137, 0.259, 0.98 },       -- Crisp #0F2342
            underlayColor = { 0.059, 0.137, 0.259, 0.98 },
            borderColor = { 0.16, 0.32, 0.54, 0.95 },      -- #1E3A5F+ crisp border
        },
        hud = {
            backdrop = {
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            },
            bgColor = { 0.039, 0.098, 0.184, 0.97 },       -- High-contrast #0A192F HUD pill
            underlayColor = { 0.028, 0.075, 0.145, 0.98 }, -- Solid opaque backing over bright terrain
            borderColor = { 0.961, 0.651, 0.137, 1.0 },    -- Crisp full-opacity #F5A623 gold border
        },
        cardBgColor           = { 0.055, 0.130, 0.245, 0.96 },
        cardBorderColor       = { 0.18, 0.36, 0.60, 0.90 },
        cardHoverBgColor      = { 0.085, 0.195, 0.360, 0.98 },
        cardHoverBorderColor  = { 0.42, 0.68, 0.96, 1.0 },
        cardActiveBgColor     = { 0.095, 0.230, 0.430, 0.98 },
        cardActiveBorderColor = { 0.961, 0.651, 0.137, 1.0 },
        progressFillColor     = { 0.12, 0.68, 0.24, 0.94 },
        progressBorderColor   = { 0.28, 0.45, 0.72, 0.55 },
        barTrackColor         = { 0.05, 0.09, 0.16, 0.94 },
        ctaBgColor            = { 0.10, 0.28, 0.54, 0.98 },
        ctaHoverBgColor       = { 0.14, 0.36, 0.68, 0.99 },
        ctaBorderColor        = { 0.961, 0.651, 0.137, 1.0 },
        secBtnBgColor         = { 0.06, 0.14, 0.27, 0.97 },
        secBtnHoverBgColor    = { 0.09, 0.20, 0.38, 0.99 },
        secBtnBorderColor     = { 0.22, 0.42, 0.68, 0.95 },
        tabActiveBgColor      = { 0.08, 0.20, 0.38, 0.99 },
        tabActiveBorderColor  = { 0.961, 0.651, 0.137, 1.0 },
        tabInactiveBgColor    = { 0.04, 0.09, 0.18, 0.95 },
        tabInactiveBorderColor= { 0.16, 0.32, 0.54, 0.90 },
        sideTabBgColor        = { 0.039, 0.098, 0.184, 0.98 },
        sideTabActiveBgColor  = { 0.075, 0.185, 0.350, 0.99 },
        sideTabBorderColor    = { 0.24, 0.44, 0.70, 0.96 },
        sideTabActiveGlowColor= { 0.961, 0.651, 0.137, 1.0 },
        stripBgColor          = { 0.05, 0.13, 0.27, 0.98 },
        gridLineColor         = { 0.24, 0.38, 0.62, 0.48 },
        rowEvenColor          = { 0.04, 0.09, 0.19, 0.92 },
        rowOddColor           = { 0.05, 0.12, 0.23, 0.92 },
        rowHighlightBg        = { 0.08, 0.21, 0.42, 0.98 },
        titleColor            = { 0.961, 0.651, 0.137, 1.0 },    -- Blizzard Gold #F5A623
        subHeaderColor        = { 0.961, 0.651, 0.137, 1.0 },
        bodyColor             = { 0.94, 0.96, 0.99, 1.0 },       -- Crisp off-white
        mutedColor            = { 0.62, 0.72, 0.86, 1.0 },
        buttonTextColor       = { 1.0, 0.96, 0.86, 1.0 },
        accentHex             = "|cfff5a623",
        brandHex              = "|cff00aeff",
    },

    wow = {
        id = "wow",
        label = "Standard WoW",
        displayName = "Standard WoW (Mastercraft Sculpted Bronze)",
        buttonText = "Theme: Standard WoW",
        window = {
            backdrop = {
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 14,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            },
            bgColor = { 0.071, 0.055, 0.039, 0.98 },       -- #120E0A Mastercraft warm obsidian-espresso
            underlayColor = { 0.047, 0.039, 0.027, 0.99 }, -- #0C0A07 zero world bleed-through
            borderColor = { 0.0, 0.0, 0.0, 0.0 },          -- Suppress rounded UI-Tooltip-Border under sculpted DiamondMetal frame!
            headerBarColor = { 0.118, 0.090, 0.063, 0.99 },-- #1E1710 dark bronze header bar
            headerBorderColor = { 0.46, 0.35, 0.20, 0.95 },-- 1px bronze bottom divider hairline
            headerInset = 4,
            closeOffset = 4,
            contentPad = 14,
        },
        panel = {
            backdrop = {
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                tile = false,
                tileSize = 0,
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            },
            bgColor = { 0.063, 0.051, 0.039, 0.97 },       -- #100D0A razor-sharp recessed espresso well
            underlayColor = { 0.063, 0.051, 0.039, 0.98 },
            borderColor = { 0.42, 0.32, 0.19, 0.95 },      -- Crisp 1px antique bronze border
        },
        hud = {
            backdrop = {
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            },
            bgColor = { 0.071, 0.055, 0.039, 0.97 },       -- Deep obsidian-umber HUD pill
            underlayColor = { 0.063, 0.051, 0.039, 0.98 },
            borderColor = { 0.62, 0.49, 0.30, 1.0 },       -- Antique bronze-gold border
        },
        cardBgColor           = { 0.115, 0.090, 0.065, 0.88 }, -- #1D1710 Mastercraft elevated warm-umber card
        cardBorderColor       = { 0.46, 0.35, 0.20, 0.42 },    -- Soft bronze hairline
        cardHoverBgColor      = { 0.165, 0.125, 0.085, 0.98 },
        cardHoverBorderColor  = { 0.784, 0.608, 0.294, 1.0 },  -- #C89B4B hover bronze-gold
        cardActiveBgColor     = { 0.190, 0.148, 0.082, 0.98 },
        cardActiveBorderColor = { 0.949, 0.761, 0.278, 1.0 },  -- #F2C247 Mastercraft burnished gold
        progressFillColor     = { 0.145, 0.420, 0.165, 0.96 },
        progressBorderColor   = { 0.31, 0.24, 0.16, 0.94 },
        barTrackColor         = { 0.043, 0.035, 0.027, 0.98 },
        ctaBgColor            = { 0.290, 0.055, 0.055, 0.98 }, -- #4A0E0E Mastercraft Primary Burgundy-Crimson
        ctaHoverBgColor       = { 0.380, 0.080, 0.080, 0.99 },
        ctaBorderColor        = { 0.549, 0.412, 0.204, 1.0 },  -- #8C6934 burnished bronze-gold border
        secBtnBgColor         = { 0.118, 0.086, 0.059, 0.97 }, -- #1E160F Mastercraft Secondary Espresso
        secBtnHoverBgColor    = { 0.175, 0.125, 0.085, 0.99 },
        secBtnBorderColor     = { 0.490, 0.376, 0.196, 0.98 }, -- #7D6032 burnished bronze
        neutralBtnBgColor     = { 0.090, 0.100, 0.118, 0.96 }, -- #171A1E Mastercraft Neutral/Disabled Slate-Iron
        neutralBtnBorderColor = { 0.240, 0.260, 0.290, 0.94 },
        tabActiveBgColor      = { 0.220, 0.055, 0.055, 0.99 },
        tabActiveBorderColor  = { 0.880, 0.690, 0.280, 1.0 },
        tabInactiveBgColor    = { 0.086, 0.065, 0.047, 0.95 },
        tabInactiveBorderColor= { 0.340, 0.265, 0.160, 0.92 },
        sideTabBgColor        = { 0.094, 0.075, 0.055, 0.98 },
        sideTabActiveBgColor  = { 0.145, 0.114, 0.078, 0.99 },
        sideTabBorderColor    = { 0.369, 0.294, 0.196, 0.96 },
        sideTabActiveGlowColor= { 0.949, 0.780, 0.220, 1.0 },
        stripBgColor          = { 0.106, 0.084, 0.063, 0.98 },
        gridLineColor         = { 0.43, 0.32, 0.17, 0.34 },
        rowEvenColor          = { 0.115, 0.088, 0.062, 0.72 },
        rowOddColor           = { 0.140, 0.105, 0.070, 0.65 },
        rowHighlightBg        = { 0.29, 0.22, 0.09, 0.90 },
        titleColor            = { 0.95, 0.76, 0.28, 1.0 },     -- #F2C247 Burnished Mastercraft Gold
        subHeaderColor        = { 0.84, 0.67, 0.34, 1.0 },
        bodyColor             = { 1.00, 0.96, 0.90, 1.0 },     -- #FFF5E6 Crisp Warm Ivory
        mutedColor            = { 0.68, 0.63, 0.56, 1.0 },     -- #AEA18F Muted Warm Stone
        buttonTextColor       = { 0.95, 0.76, 0.28, 1.0 },     -- #F2C247 Burnished Gold
        accentHex             = "|cfff2c247",
        brandHex              = "|cfff2c738",
    },
}

-- Nil-safe & forbidden-frame-safe guard shared across ThemeManager
local function SafeIsForbidden(obj)
    if type(obj) ~= "table" then return true end
    if type(obj.IsForbidden) == "function" then
        local ok, forb = pcall(obj.IsForbidden, obj)
        if ok and forb then return true end
    end
    return false
end

local function SafeIsProtected(obj)
    if type(obj) ~= "table" then return false end
    if obj._isSecure == true then return true end
    if type(obj.IsProtected) == "function" then
        local ok, prot = pcall(obj.IsProtected, obj)
        if ok and prot then return true end
    end
    return false
end

local function SetTexSolidColor(tex, c, alphaOverride)
    if not tex or SafeIsForbidden(tex) then return end
    local r = (type(c) == "table" and tonumber(c[1])) or 0.1
    local g = (type(c) == "table" and tonumber(c[2])) or 0.1
    local b = (type(c) == "table" and tonumber(c[3])) or 0.1
    local a = tonumber(alphaOverride) or (type(c) == "table" and tonumber(c[4])) or 1.0
    if type(tex.SetColorTexture) == "function" then
        tex:SetColorTexture(r, g, b, a)
    elseif type(tex.SetTexture) == "function" then
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        if type(tex.SetVertexColor) == "function" then
            tex:SetVertexColor(r, g, b, a)
        end
    end
end

-- Nil-safe backdrop applicator shared via Compat:ApplyBackdrop for Interface 16001
-- Includes an inset opaque BACKGROUND underlay so semi-transparent Blizzard Dialog/Tooltip
-- .blp textures NEVER allow in-world nameplates or text to bleed through.
local function SafeApplyBackdrop(frame, backdropTbl, bgColor, borderColor, alphaOverride, underlayColor)
    if SafeIsForbidden(frame) then return false end
    if type(frame.SetBackdrop) ~= "function" and type(Mixin) == "function" and type(BackdropTemplateMixin) == "table" then
        pcall(Mixin, frame, BackdropTemplateMixin)
    end
    local r = bgColor and bgColor[1] or 0.039
    local g = bgColor and bgColor[2] or 0.098
    local b = bgColor and bgColor[3] or 0.184
    local a = tonumber(alphaOverride) or (bgColor and bgColor[4]) or 0.98
    local br = borderColor and borderColor[1] or 0.961
    local bg = borderColor and borderColor[2] or 0.651
    local bb = borderColor and borderColor[3] or 0.137
    local ba = borderColor and borderColor[4] or 0.98

    -- Maintain an inset opaque underlay at BACKGROUND sublevel -8 inside the frame's border insets
    if type(frame.CreateTexture) == "function" and type(backdropTbl) == "table" then
        local ins = backdropTbl.insets or { left = 4, right = 4, top = 4, bottom = 4 }
        local ul = frame._wowEngineSolidUnderlay
        if not ul then
            ul = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
            frame._wowEngineSolidUnderlay = ul
        end
        ul:ClearAllPoints()
        ul:SetPoint("TOPLEFT", frame, "TOPLEFT", tonumber(ins.left) or 4, -(tonumber(ins.top) or 4))
        ul:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(tonumber(ins.right) or 4), tonumber(ins.bottom) or 4)
        local uc = underlayColor or bgColor or { r, g, b, a }
        local ua = math.max(tonumber(uc[4]) or a, 0.94)
        SetTexSolidColor(ul, uc, ua)
        ul:Show()
    end

    if type(frame.SetBackdrop) == "function" and type(backdropTbl) == "table" then
        local ok = pcall(function()
            frame:SetBackdrop(backdropTbl)
            if type(frame.SetBackdropColor) == "function" then
                frame:SetBackdropColor(r, g, b, a)
            end
            if type(frame.SetBackdropBorderColor) == "function" then
                frame:SetBackdropBorderColor(br, bg, bb, ba)
            end
        end)
        if ok then
            if frame._wowEngineFallbackBg and frame._wowEngineFallbackBg.Hide then
                frame._wowEngineFallbackBg:Hide()
            end
            return true
        end
    end

    -- Fallback flat background texture when SetBackdrop is unavailable
    if type(frame.CreateTexture) == "function" then
        local bgTex = frame._wowEngineFallbackBg
        if not bgTex then
            bgTex = frame:CreateTexture(nil, "BACKGROUND")
            bgTex:SetAllPoints(frame)
            frame._wowEngineFallbackBg = bgTex
        end
        SetTexSolidColor(bgTex, { r, g, b, a }, a)
        bgTex:Show()
        return true
    end
    return false
end

if type(C) == "table" and type(C.ApplyBackdrop) ~= "function" then
    function C:ApplyBackdrop(frame, backdropTbl, bgColor, borderColor, alphaOverride)
        return SafeApplyBackdrop(frame, backdropTbl, bgColor, borderColor, alphaOverride)
    end
end

function Theme:GetMode()
    local id = (type(WOWEngineDB) == "table") and WOWEngineDB.uiTheme or nil
    if id == "wow" or id == "default" then
        return id
    end
    return "default"
end

function Theme:GetThemeId()
    return Theme:GetMode()
end

function Theme:GetCurrent()
    local id = Theme:GetMode()
    return Theme.THEMES[id] or Theme.THEMES.default
end

function Theme:GetSpec()
    return Theme:GetCurrent()
end

function Theme:GetLabel()
    local spec = Theme:GetCurrent()
    return spec.label or "Default"
end

function Theme:GetButtonLabel()
    local spec = Theme:GetCurrent()
    return spec.buttonText or "Theme: Default"
end

function Theme:ApplySubPanel(subPanel, specOpt)
    if SafeIsForbidden(subPanel) then return false end
    local spec = (type(specOpt) == "table" and specOpt.panel and specOpt) or Theme:GetCurrent()
    local pStyle = spec.panel
    if type(pStyle) ~= "table" then return false end
    return SafeApplyBackdrop(subPanel, pStyle.backdrop, pStyle.bgColor, pStyle.borderColor, nil, pStyle.underlayColor)
end

-- ============================================================
-- FU-124: QUESTIE JOURNEY BUTTON SKINNING, SECTION DIVIDERS & RIGHT-EDGE SIDE-TABS
-- ============================================================

local function IsSkinnablePanelButton(btn, closeBtnOpt)
    if SafeIsForbidden(btn) or SafeIsProtected(btn) then return false end
    if btn._skipThemeButtonSkin == true then return false end
    if closeBtnOpt and btn == closeBtnOpt then return false end
    if type(btn.GetObjectType) == "function" then
        local okT, objType = pcall(btn.GetObjectType, btn)
        if not okT or objType ~= "Button" then
            return false
        end
    end
    local nm = (type(btn.GetName) == "function" and btn:GetName()) or btn._name or ""
    if type(nm) == "string" and nm ~= "" then
        if string.find(nm, "CloseButton", 1, true) or string.find(nm, "CloseBtn", 1, true) then
            return false
        end
    end
    -- Only skin standard buttons that either have an explicit _themeRole, 3-slice UIPanelButtonTemplate regions, or a FontString
    if btn._themeRole ~= nil then
        return true
    end
    if btn.Left or btn.Middle or btn.Right then
        return true
    end
    if type(btn.GetNormalTexture) == "function" then
        local okN, nTex = pcall(btn.GetNormalTexture, btn)
        if okN and nTex ~= nil then
            -- Skip small square icon-only / close buttons with empty text
            local w = (type(btn.GetWidth) == "function" and btn:GetWidth()) or 100
            local h = (type(btn.GetHeight) == "function" and btn:GetHeight()) or 24
            local txt = (type(btn.GetText) == "function" and btn:GetText()) or ""
            if w <= 32 and h <= 32 and txt == "" then
                return false
            end
            return true
        end
    end
    if type(btn.GetFontString) == "function" then
        local okF, fs = pcall(btn.GetFontString, btn)
        if okF and fs ~= nil then
            local txt = (type(btn.GetText) == "function" and btn:GetText()) or ""
            if txt ~= "" then return true end
        end
    end
    return false
end

local function SetNativeButtonSlicesAlpha(btn, alphaVal)
    for _, sliceKey in ipairs({ "Left", "Middle", "Right" }) do
        local region = btn[sliceKey]
        if type(region) == "table" and not SafeIsForbidden(region) and type(region.SetAlpha) == "function" then
            pcall(region.SetAlpha, region, alphaVal)
        end
    end
    for _, getterName in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        local getter = btn[getterName]
        if type(getter) == "function" then
            local okG, tex = pcall(getter, btn)
            if okG and type(tex) == "table" and not SafeIsForbidden(tex) and type(tex.SetAlpha) == "function" then
                pcall(tex.SetAlpha, tex, alphaVal)
            end
        end
    end
end

local function EnsureButtonQuestieSkin(btn)
    if btn._questieSkin then return btn._questieSkin end
    if type(btn.CreateTexture) ~= "function" then return nil end

    local skin = {}
    local bg = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    skin.bg = bg

    local bTop = btn:CreateTexture(nil, "BORDER", nil, 2)
    bTop:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    bTop:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
    bTop:SetHeight(1)
    skin.bTop = bTop

    local bBot = btn:CreateTexture(nil, "BORDER", nil, 2)
    bBot:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
    bBot:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
    bBot:SetHeight(1)
    skin.bBot = bBot

    local bLeft = btn:CreateTexture(nil, "BORDER", nil, 2)
    bLeft:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    bLeft:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
    bLeft:SetWidth(1)
    skin.bLeft = bLeft

    local bRight = btn:CreateTexture(nil, "BORDER", nil, 2)
    bRight:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
    bRight:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
    bRight:SetWidth(1)
    skin.bRight = bRight

    local topAccent = btn:CreateTexture(nil, "ARTWORK", nil, 2)
    topAccent:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    topAccent:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    topAccent:SetHeight(2)
    topAccent:Hide()
    skin.topAccent = topAccent

    btn._questieSkin = skin

    if not btn._questieHoverHooked and type(btn.HookScript) == "function" then
        btn._questieHoverHooked = true
        pcall(btn.HookScript, btn, "OnEnter", function(selfBtn)
            selfBtn._questieHovered = true
            if Theme:GetMode() == "wow" then
                Theme:StyleButton(selfBtn, selfBtn._themeRole, selfBtn._themeActive)
            end
        end)
        pcall(btn.HookScript, btn, "OnLeave", function(selfBtn)
            selfBtn._questieHovered = false
            if Theme:GetMode() == "wow" then
                Theme:StyleButton(selfBtn, selfBtn._themeRole, selfBtn._themeActive)
            end
        end)
    end

    return skin
end

local function ResolveRoleColors(spec, role, isActive, isHovered, isDisabled)
    if isDisabled or role == "neutral" then
        return spec.neutralBtnBgColor or { 0.09, 0.10, 0.12, 0.96 },
            spec.neutralBtnBorderColor or { 0.24, 0.26, 0.29, 0.94 }, false, false
    elseif role == "primary" then
        local bg = isHovered and spec.ctaHoverBgColor or spec.ctaBgColor
        local bd = isHovered and spec.cardHoverBorderColor or spec.ctaBorderColor
        return bg, bd, false, true
    elseif role == "tab" then
        if isActive then
            return spec.tabActiveBgColor, spec.tabActiveBorderColor, true, true
        end
        local bg = isHovered and spec.cardHoverBgColor or spec.tabInactiveBgColor
        local bd = isHovered and spec.cardHoverBorderColor or spec.tabInactiveBorderColor
        return bg, bd, false, false
    elseif role == "card" or role == "chip" then
        if isActive then
            return spec.cardActiveBgColor, spec.cardActiveBorderColor, false, (role == "card")
        end
        local bg = isHovered and spec.cardHoverBgColor or spec.cardBgColor
        local bd = isHovered and spec.cardHoverBorderColor or spec.cardBorderColor
        return bg, bd, false, false
    end
    local bg = isHovered and spec.secBtnHoverBgColor or spec.secBtnBgColor
    local bd = isHovered and spec.cardHoverBorderColor or spec.secBtnBorderColor
    return bg, bd, false, false
end

function Theme:StyleButton(btn, roleOpt, isActiveOpt, ownerFrameOpt)
    if SafeIsForbidden(btn) or SafeIsProtected(btn) then return btn end
    if btn._skipThemeButtonSkin == true then return btn end

    if roleOpt ~= nil then
        btn._themeRole = tostring(roleOpt)
    elseif btn._themeRole == nil then
        btn._themeRole = "secondary"
    end
    if isActiveOpt ~= nil then
        btn._themeActive = (isActiveOpt == true)
    end

    if type(ownerFrameOpt) == "table" and not SafeIsForbidden(ownerFrameOpt) then
        ownerFrameOpt._wowEngineThemedButtons = ownerFrameOpt._wowEngineThemedButtons or {}
        ownerFrameOpt._wowEngineThemedBtnSet = ownerFrameOpt._wowEngineThemedBtnSet or {}
        if not ownerFrameOpt._wowEngineThemedBtnSet[btn] then
            ownerFrameOpt._wowEngineThemedBtnSet[btn] = true
            table.insert(ownerFrameOpt._wowEngineThemedButtons, btn)
        end
    end

    local mode = Theme:GetMode()
    local spec = Theme:GetCurrent()

    if mode ~= "wow" then
        -- Cleanly restore native Blizzard UIPanelButtonTemplate 3-slice textures in Default theme
        if btn._questieSkin then
            local sk = btn._questieSkin
            sk.bg:Hide()
            sk.bTop:Hide()
            sk.bBot:Hide()
            sk.bLeft:Hide()
            sk.bRight:Hide()
            sk.topAccent:Hide()
            if sk.mcLeft then sk.mcLeft:Hide(); sk.mcMid:Hide(); sk.mcRight:Hide() end
        end
        if btn._questieSlicesSuppressed then
            SetNativeButtonSlicesAlpha(btn, 1)
            btn._questieSlicesSuppressed = false
        end
        return btn
    end

    local skin = EnsureButtonQuestieSkin(btn)
    if not skin then return btn end

    SetNativeButtonSlicesAlpha(btn, 0)
    btn._questieSlicesSuppressed = true

    local role = btn._themeRole or "secondary"
    local isActive = (btn._themeActive == true)
    local isDisabled = (type(btn.IsEnabled) == "function") and (not btn:IsEnabled()) or false
    local isHovered = (btn._questieHovered == true) and (not isDisabled)
    local bgCol, bdCol, openBottom, showTopBar = ResolveRoleColors(spec, role, isActive, isHovered, isDisabled)

    SetTexSolidColor(skin.bg, bgCol)
    skin.bg:Show()

    -- Use chamfered 3-slice Mastercraft UI-Panel-Button-Up for primary/secondary/neutral buttons; flat 1px for tab/card/chip!
    local useChamfer = (role ~= "tab" and role ~= "card" and role ~= "chip")
    if useChamfer and type(btn.CreateTexture) == "function" then
        if not skin.mcLeft then
            skin.mcLeft = btn:CreateTexture(nil, "BORDER", nil, 3)
            skin.mcLeft:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
            skin.mcLeft:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
            skin.mcLeft:SetWidth(12)
            skin.mcLeft:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
            skin.mcLeft:SetTexCoord(0, 0.09375, 0, 0.6875)

            skin.mcRight = btn:CreateTexture(nil, "BORDER", nil, 3)
            skin.mcRight:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
            skin.mcRight:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
            skin.mcRight:SetWidth(12)
            skin.mcRight:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
            skin.mcRight:SetTexCoord(0.53125, 0.625, 0, 0.6875)

            skin.mcMid = btn:CreateTexture(nil, "BORDER", nil, 3)
            skin.mcMid:SetPoint("TOPLEFT", skin.mcLeft, "TOPRIGHT", 0, 0)
            skin.mcMid:SetPoint("BOTTOMRIGHT", skin.mcRight, "BOTTOMLEFT", 0, 0)
            skin.mcMid:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
            skin.mcMid:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
        end
        local desat = true
        local vr, vg, vb, va
        if isDisabled then
            desat = true; vr, vg, vb, va = 0.55, 0.55, 0.58, 0.90
        elseif role == "neutral" then
            desat = true; vr, vg, vb, va = isHovered and 0.94 or 0.76, isHovered and 0.95 or 0.78, isHovered and 0.98 or 0.82, 1.0
        elseif role == "primary" or isActive then
            desat = false; vr, vg, vb, va = isHovered and 1.00 or 0.96, isHovered and 1.00 or 0.90, isHovered and 1.00 or 0.84, 1.0
        else
            desat = true; vr, vg, vb, va = isHovered and 1.00 or 0.98, isHovered and 0.88 or 0.78, isHovered and 0.56 or 0.44, 1.0
        end
        for _, sl in ipairs({ skin.mcLeft, skin.mcMid, skin.mcRight }) do
            if type(sl.SetDesaturated) == "function" then pcall(sl.SetDesaturated, sl, desat) end
            if type(sl.SetVertexColor) == "function" then sl:SetVertexColor(vr, vg, vb, va) end
            sl:Show()
        end
        skin.bTop:Hide(); skin.bBot:Hide(); skin.bLeft:Hide(); skin.bRight:Hide(); skin.topAccent:Hide()
    else
        if skin.mcLeft then skin.mcLeft:Hide(); skin.mcMid:Hide(); skin.mcRight:Hide() end
        SetTexSolidColor(skin.bTop, bdCol)
        SetTexSolidColor(skin.bBot, bdCol)
        SetTexSolidColor(skin.bLeft, bdCol)
        SetTexSolidColor(skin.bRight, bdCol)
        skin.bTop:Show()
        if openBottom then skin.bBot:Hide() else skin.bBot:Show() end
        skin.bLeft:Show()
        skin.bRight:Show()
        if showTopBar then
            SetTexSolidColor(skin.topAccent, bdCol)
            skin.topAccent:Show()
        else
            skin.topAccent:Hide()
        end
    end

    local fs = (type(btn.GetFontString) == "function" and btn:GetFontString()) or nil
    if fs and not SafeIsForbidden(fs) and type(fs.SetTextColor) == "function" then
        local tc = (isDisabled and spec.mutedColor)
            or (role == "neutral" and spec.mutedColor)
            or (role == "primary" and { 0.96, 0.82, 0.42, 1.0 })
            or (isActive and spec.titleColor)
            or spec.buttonTextColor
        if type(tc) == "table" then
            pcall(fs.SetTextColor, fs, tc[1], tc[2], tc[3], tc[4] or 1.0)
        end
    end

    return btn
end

-- Mastercraft 2.5.5 Sculpted 4-Corner DiamondMetal Bronze/Iron Frame + Subtle Stone Layer + Top-Right [X] Corner Housing
function Theme:ApplyMastercraftBorder(frame, closeBtnOpt, kindOpt)
    if SafeIsForbidden(frame) or SafeIsProtected(frame) then return end
    if kindOpt == "panel" then return end
    local isWow = (Theme:GetMode() == "wow")

    if not frame._wowEngineMcBorder and type(frame.CreateTexture) == "function" then
        local tmpl = (type(BackdropTemplateMixin) == "table") and "BackdropTemplate" or nil
        local ov = CreateFrame("Frame", nil, frame, tmpl)
        ov:SetPoint("TOPLEFT", frame, "TOPLEFT", -5, 5)
        ov:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 5, -5)
        if type(ov.EnableMouse) == "function" then ov:EnableMouse(false) end
        if type(frame.GetFrameLevel) == "function" and type(ov.SetFrameLevel) == "function" then
            pcall(ov.SetFrameLevel, ov, (frame:GetFrameLevel() or 1) + 3)
        end

        local hasDiamond = false
        if type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function" then
            local okA, infoA = pcall(C_Texture.GetAtlasInfo, "UI-Frame-DiamondMetal-CornerTopLeft")
            hasDiamond = okA and type(infoA) == "table"
        end

        if hasDiamond and type(ov.CreateTexture) == "function" then
            local tl = ov:CreateTexture(nil, "OVERLAY", nil, 2)
            tl:SetAtlas("UI-Frame-DiamondMetal-CornerTopLeft"); tl:SetSize(32, 32); tl:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, 0)
            local tr = ov:CreateTexture(nil, "OVERLAY", nil, 2)
            tr:SetAtlas("UI-Frame-DiamondMetal-CornerTopRight"); tr:SetSize(32, 32); tr:SetPoint("TOPRIGHT", ov, "TOPRIGHT", 0, 0)
            local bl = ov:CreateTexture(nil, "OVERLAY", nil, 2)
            bl:SetAtlas("UI-Frame-DiamondMetal-CornerBottomLeft"); bl:SetSize(32, 32); bl:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 0, 0)
            local br = ov:CreateTexture(nil, "OVERLAY", nil, 2)
            br:SetAtlas("UI-Frame-DiamondMetal-CornerBottomRight"); br:SetSize(32, 32); br:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 0, 0)

            local te = ov:CreateTexture(nil, "BORDER", nil, 2)
            te:SetAtlas("_UI-Frame-DiamondMetal-EdgeTop", false); if te.SetHorizTile then te:SetHorizTile(true) end
            te:SetHeight(32); te:SetPoint("TOPLEFT", tl, "TOPRIGHT", 0, 0); te:SetPoint("TOPRIGHT", tr, "TOPLEFT", 0, 0)

            local be = ov:CreateTexture(nil, "BORDER", nil, 2)
            be:SetAtlas("_UI-Frame-DiamondMetal-EdgeBottom", false); if be.SetHorizTile then be:SetHorizTile(true) end
            be:SetHeight(32); be:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT", 0, 0); be:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT", 0, 0)

            local le = ov:CreateTexture(nil, "BORDER", nil, 2)
            le:SetAtlas("!UI-Frame-DiamondMetal-EdgeLeft", false); if le.SetVertTile then le:SetVertTile(true) end
            le:SetWidth(32); le:SetPoint("TOPLEFT", tl, "BOTTOMLEFT", 0, 0); le:SetPoint("BOTTOMLEFT", bl, "TOPLEFT", 0, 0)

            local re = ov:CreateTexture(nil, "BORDER", nil, 2)
            re:SetAtlas("!UI-Frame-DiamondMetal-EdgeRight", false); if re.SetVertTile then re:SetVertTile(true) end
            re:SetWidth(32); re:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT", 0, 0); re:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT", 0, 0)

            for _, piece in ipairs({ tl, tr, bl, br, te, be, le, re }) do
                if type(piece.SetVertexColor) == "function" then
                    piece:SetVertexColor(0.92, 0.72, 0.38, 1.0)
                end
            end
        elseif type(ov.SetBackdrop) == "function" then
            pcall(ov.SetBackdrop, ov, {
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
                tile = true, tileSize = 24, edgeSize = 24,
                insets = { left = 5, right = 5, top = 5, bottom = 5 },
            })
            pcall(ov.SetBackdropBorderColor, ov, 0.88, 0.70, 0.38, 1.0)
        end

        local rock = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
        rock:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
        rock:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
        rock:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
        if type(rock.SetVertexColor) == "function" then
            rock:SetVertexColor(0.550, 0.420, 0.280, 0.10)
        end
        ov.rockTex = rock

        local bevel = CreateFrame("Frame", nil, frame, tmpl)
        bevel:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
        bevel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
        if type(bevel.EnableMouse) == "function" then bevel:EnableMouse(false) end
        if type(bevel.SetBackdrop) == "function" then
            pcall(bevel.SetBackdrop, bevel, {
                edgeFile = "Interface\\Buttons\\WHITE8X8",
                edgeSize = 1,
            })
            pcall(bevel.SetBackdropBorderColor, bevel, 0.310, 0.239, 0.141, 0.78)
        end
        ov.innerBevel = bevel

        local ch = CreateFrame("Frame", nil, ov)
        ch:SetSize(26, 26)
        ch:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
        if type(ch.EnableMouse) == "function" then ch:EnableMouse(false) end
        if type(ch.CreateTexture) == "function" then
            local chFill = ch:CreateTexture(nil, "BACKGROUND", nil, 2)
            chFill:SetSize(22, 22)
            chFill:SetPoint("CENTER", ch, "CENTER", 0, 0)
            SetTexSolidColor(chFill, { 0.165, 0.031, 0.031, 0.96 })

            local chRim = ch:CreateTexture(nil, "BORDER", nil, 3)
            chRim:SetAllPoints(ch)
            local hasPerksSq = false
            if type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function" then
                local okP, infoP = pcall(C_Texture.GetAtlasInfo, "perks-border-square-gold")
                hasPerksSq = okP and type(infoP) == "table"
            end
            if hasPerksSq and type(chRim.SetAtlas) == "function" then
                chRim:SetAtlas("perks-border-square-gold")
            else
                chRim:SetTexture("Interface\\FrameGeneral\\UI-Frame")
                if type(chRim.SetTexCoord) == "function" then
                    chRim:SetTexCoord(0.6328125, 0.890625, 0.28125, 0.5390625)
                end
            end
            if type(chRim.SetVertexColor) == "function" then
                chRim:SetVertexColor(0.92, 0.74, 0.38, 1.0)
            end
        end
        ov.closeHousing = ch

        frame._wowEngineMcBorder = ov
    end

    if closeBtnOpt then
        frame._wowEngineMcCloseBtn = closeBtnOpt
    end

    local ov = frame._wowEngineMcBorder
    if not ov then return end
    if isWow then
        ov:Show()
        if ov.rockTex then ov.rockTex:Show() end
        if ov.innerBevel then ov.innerBevel:Show() end
        if ov.closeHousing then
            if frame._wowEngineMcCloseBtn then
                ov.closeHousing:Show()
                if type(frame._wowEngineMcCloseBtn.SetFrameLevel) == "function" and type(ov.GetFrameLevel) == "function" then
                    pcall(frame._wowEngineMcCloseBtn.SetFrameLevel, frame._wowEngineMcCloseBtn, (ov:GetFrameLevel() or 5) + 2)
                end
            else
                ov.closeHousing:Hide()
            end
        end
    else
        ov:Hide()
        if ov.rockTex then ov.rockTex:Hide() end
        if ov.innerBevel then ov.innerBevel:Hide() end
        if ov.closeHousing then ov.closeHousing:Hide() end
    end
end

function Theme:CreateSectionDivider(parent, labelText, ownerWindowOpt)
    if SafeIsForbidden(parent) then return nil end
    local div = CreateFrame("Frame", nil, parent)
    div:SetHeight(16)
    if type(div.EnableMouse) == "function" then
        div:EnableMouse(false)
    end

    local lbl = div:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl:SetPoint("CENTER", div, "CENTER", 0, 0)
    lbl:SetJustifyH("CENTER")
    if lbl.SetWordWrap then lbl:SetWordWrap(false) end
    lbl:SetText(tostring(labelText or ""))
    div.label = lbl

    local lineL = div:CreateTexture(nil, "ARTWORK")
    lineL:SetHeight(1)
    lineL:SetPoint("LEFT", div, "LEFT", 4, 0)
    lineL:SetPoint("RIGHT", lbl, "LEFT", -8, 0)
    div.lineL = lineL

    local lineR = div:CreateTexture(nil, "ARTWORK")
    lineR:SetHeight(1)
    lineR:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    lineR:SetPoint("RIGHT", div, "RIGHT", -4, 0)
    div.lineR = lineR

    function div:ApplyTheme(specOpt)
        local spec = (type(specOpt) == "table" and specOpt) or Theme:GetCurrent()
        local sc = spec.subHeaderColor or spec.titleColor or { 0.80, 0.64, 0.34, 1.0 }
        local gc = spec.gridLineColor or { 0.36, 0.28, 0.19, 0.55 }
        if type(self.label.SetTextColor) == "function" then
            pcall(self.label.SetTextColor, self.label, sc[1], sc[2], sc[3], sc[4] or 1.0)
        end
        SetTexSolidColor(self.lineL, gc)
        SetTexSolidColor(self.lineR, gc)
    end

    div:ApplyTheme(Theme:GetCurrent())

    local host = ownerWindowOpt or parent
    if type(host) == "table" and not SafeIsForbidden(host) then
        host._wowEngineSectionDividers = host._wowEngineSectionDividers or {}
        table.insert(host._wowEngineSectionDividers, div)
    end

    return div
end

local function ApplySideTabVisual(tabBtn, isActive, isHovered, spec)
    if SafeIsForbidden(tabBtn) then return end
    spec = (type(spec) == "table" and spec) or Theme:GetCurrent()
    local outerCol = isActive and (spec.sideTabActiveGlowColor or spec.titleColor) or (spec.sideTabBorderColor or { 0.37, 0.29, 0.20, 0.96 })
    local bgCol = (isActive or isHovered) and (spec.sideTabActiveBgColor or spec.cardHoverBgColor) or (spec.sideTabBgColor or { 0.094, 0.075, 0.055, 0.98 })
    SetTexSolidColor(tabBtn.outerBorder, outerCol)
    SetTexSolidColor(tabBtn.housingBg, bgCol)

    local glowCol = spec.sideTabActiveGlowColor or { 0.95, 0.78, 0.22, 1.0 }
    local showGlow = isActive or isHovered
    local glowAlpha = isActive and 1.0 or 0.45
    for _, gTex in ipairs(tabBtn.glowEdges or {}) do
        if showGlow then
            SetTexSolidColor(gTex, glowCol, glowAlpha)
            gTex:Show()
        else
            gTex:Hide()
        end
    end

    if tabBtn.icon and not SafeIsForbidden(tabBtn.icon) then
        if type(tabBtn.icon.SetAlpha) == "function" then
            tabBtn.icon:SetAlpha((isActive or isHovered) and 1.0 or 0.68)
        end
    end
end

function Theme:AttachSideTabs(frame, tabDefs, opts)
    if SafeIsForbidden(frame) or type(tabDefs) ~= "table" or #tabDefs == 0 then
        return nil
    end
    opts = type(opts) == "table" and opts or {}
    local tabSize = tonumber(opts.size) or 36
    local stepY = tonumber(opts.stepY) or (tabSize + 6)
    local topOffset = tonumber(opts.topOffset) or 38
    local xOffset = (opts.xOffset ~= nil) and tonumber(opts.xOffset) or -1

    -- Clean up any previously attached side tabs if re-attached
    if type(frame._wowEngineSideTabs) == "table" then
        for _, oldBtn in ipairs(frame._wowEngineSideTabs) do
            if type(oldBtn) == "table" and type(oldBtn.Hide) == "function" then
                oldBtn:Hide()
            end
        end
    end

    local tabs = {}
    frame._wowEngineSideTabs = tabs
    frame._wowEngineSideTabActiveId = opts.defaultId or (tabDefs[1] and tabDefs[1].id) or 1

    for idx, def in ipairs(tabDefs) do
        local btnName = opts.namePrefix and (tostring(opts.namePrefix) .. tostring(idx)) or nil
        local tb = CreateFrame("Button", btnName, frame)
        tb._skipThemeButtonSkin = true
        tb._sideTabId = def.id
        tb._sideTabDef = def
        tb:SetSize(tabSize, tabSize)
        tb:SetPoint("TOPLEFT", frame, "TOPRIGHT", xOffset, -topOffset - (idx - 1) * stepY)

        local outerBorder = tb:CreateTexture(nil, "BACKGROUND", nil, 0)
        outerBorder:SetAllPoints(tb)
        tb.outerBorder = outerBorder

        local housingBg = tb:CreateTexture(nil, "BACKGROUND", nil, 1)
        housingBg:SetPoint("TOPLEFT", tb, "TOPLEFT", 1, -1)
        housingBg:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -1, 1)
        tb.housingBg = housingBg

        -- Questie 2px glowing gold inner border frame when active
        local gTop = tb:CreateTexture(nil, "ARTWORK", nil, 1)
        gTop:SetPoint("TOPLEFT", tb, "TOPLEFT", 2, -2)
        gTop:SetPoint("TOPRIGHT", tb, "TOPRIGHT", -2, -2)
        gTop:SetHeight(2)

        local gBot = tb:CreateTexture(nil, "ARTWORK", nil, 1)
        gBot:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 2, 2)
        gBot:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -2, 2)
        gBot:SetHeight(2)

        local gLeft = tb:CreateTexture(nil, "ARTWORK", nil, 1)
        gLeft:SetPoint("TOPLEFT", tb, "TOPLEFT", 2, -2)
        gLeft:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 2, 2)
        gLeft:SetWidth(2)

        local gRight = tb:CreateTexture(nil, "ARTWORK", nil, 1)
        gRight:SetPoint("TOPRIGHT", tb, "TOPRIGHT", -2, -2)
        gRight:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -2, 2)
        gRight:SetWidth(2)

        tb.glowEdges = { gTop, gBot, gLeft, gRight }

        local icon = tb:CreateTexture(nil, "ARTWORK", nil, 2)
        local icSz = math.max(16, tabSize - 14)
        icon:SetSize(icSz, icSz)
        icon:SetPoint("CENTER", tb, "CENTER", 0, 0)
        icon:SetTexture(def.icon or "Interface\\Icons\\INV_Misc_Book_09")
        if type(icon.SetTexCoord) == "function" then
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        tb.icon = icon

        tb:SetScript("OnClick", function(selfBtn)
            if not def.transient then
                frame._wowEngineSideTabActiveId = def.id
            end
            if type(frame.RefreshSideTabs) == "function" then
                frame:RefreshSideTabs(frame._wowEngineSideTabActiveId)
            end
            if type(def.onClick) == "function" then
                def.onClick(def.id, selfBtn)
            end
        end)

        tb:SetScript("OnEnter", function(selfBtn)
            selfBtn._hovered = true
            ApplySideTabVisual(selfBtn, frame._wowEngineSideTabActiveId == def.id, true, Theme:GetCurrent())
            if GameTooltip then
                GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
                GameTooltip:ClearLines()
                local spec = Theme:GetCurrent()
                GameTooltip:AddLine((spec.accentHex or "|cffffd100") .. tostring(def.label or def.title or def.id) .. "|r")
                if type(def.desc) == "string" and def.desc ~= "" then
                    GameTooltip:AddLine(def.desc, 0.90, 0.93, 0.98, true)
                end
                GameTooltip:Show()
            end
        end)

        tb:SetScript("OnLeave", function(selfBtn)
            selfBtn._hovered = false
            ApplySideTabVisual(selfBtn, frame._wowEngineSideTabActiveId == def.id, false, Theme:GetCurrent())
            if GameTooltip then GameTooltip:Hide() end
        end)

        tabs[idx] = tb
    end

    function frame:RefreshSideTabs(activeIdOpt)
        if activeIdOpt ~= nil then
            self._wowEngineSideTabActiveId = activeIdOpt
        end
        local spec = Theme:GetCurrent()
        for _, tb in ipairs(self._wowEngineSideTabs or {}) do
            ApplySideTabVisual(tb, tb._sideTabId == self._wowEngineSideTabActiveId, tb._hovered == true, spec)
        end
    end

    frame:RefreshSideTabs(frame._wowEngineSideTabActiveId)
    return tabs
end

local function RefreshFrameDescendantButtons(frame, closeBtnOpt)
    local visited = {}
    local function maybeSkin(child)
        if type(child) ~= "table" or visited[child] then return end
        visited[child] = true
        if IsSkinnablePanelButton(child, closeBtnOpt) then
            Theme:StyleButton(child, child._themeRole, child._themeActive)
        end
    end

    if type(frame._wowEngineThemedButtons) == "table" then
        for _, btn in ipairs(frame._wowEngineThemedButtons) do
            maybeSkin(btn)
        end
    end

    local function walkChildren(node, depth)
        if depth > 2 or SafeIsForbidden(node) or SafeIsProtected(node) then return end
        if type(node.GetChildren) == "function" then
            local okC, children = pcall(function() return { node:GetChildren() } end)
            if okC and type(children) == "table" then
                for _, ch in ipairs(children) do
                    if not SafeIsForbidden(ch) and not SafeIsProtected(ch) then
                        maybeSkin(ch)
                        walkChildren(ch, depth + 1)
                    end
                end
            end
        elseif type(node._children) == "table" then
            for _, ch in ipairs(node._children) do
                if not SafeIsForbidden(ch) and not SafeIsProtected(ch) then
                    maybeSkin(ch)
                    walkChildren(ch, depth + 1)
                end
            end
        end
    end

    walkChildren(frame, 1)
end

function Theme:RefreshFrameControls(frame)
    if SafeIsForbidden(frame) then return end
    local entry = Theme.registeredMap[frame]
    local closeBtn = (entry and entry.opts and entry.opts.closeBtn) or nil
    RefreshFrameDescendantButtons(frame, closeBtn)
    if type(frame.RefreshSideTabs) == "function" then
        pcall(frame.RefreshSideTabs, frame)
    end
    if type(frame._wowEngineSectionDividers) == "table" then
        local spec = Theme:GetCurrent()
        for _, div in ipairs(frame._wowEngineSectionDividers) do
            if type(div) == "table" and type(div.ApplyTheme) == "function" then
                pcall(div.ApplyTheme, div, spec)
            end
        end
    end
end

function Theme:ApplyToEntry(entry)
    if type(entry) ~= "table" or SafeIsForbidden(entry.frame) then return end
    local f = entry.frame
    local opts = entry.opts or {}
    local spec = Theme:GetCurrent()
    local kind = opts.kind or "window"
    local style = spec[kind] or spec.window

    -- 1. Main frame backdrop & colors (solid opaque underlay prevents world text bleed-through in both themes)
    local effAlpha = (spec.id == "default" and tonumber(opts.alpha)) or (style.bgColor and style.bgColor[4]) or 0.98
    SafeApplyBackdrop(f, style.backdrop, style.bgColor, style.borderColor, effAlpha, style.underlayColor)
    if kind == "window" then
        Theme:ApplyMastercraftBorder(f, opts.closeBtn, kind)
    end

    -- 2. Optional header bar inset adjustment + automatic 1px Questie bronze bottom hairline divider
    if type(opts.headerBg) == "table" and not SafeIsForbidden(opts.headerBg) then
        local hbg = opts.headerBg
        if hbg.SetColorTexture and type(style.headerBarColor) == "table" then
            local hc = style.headerBarColor
            hbg:SetColorTexture(hc[1], hc[2], hc[3], hc[4])
        end
        if opts.adjustHeaderInset ~= false and type(hbg.ClearAllPoints) == "function" then
            local ins = tonumber(style.headerInset) or 4
            local hgt = tonumber(opts.headerHeight) or (hbg.GetHeight and hbg:GetHeight()) or 44
            hbg:ClearAllPoints()
            hbg:SetPoint("TOPLEFT", f, "TOPLEFT", ins, -ins)
            hbg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -ins, -ins)
            if hgt and hgt > 0 then hbg:SetHeight(hgt) end
        end
        if type(f.CreateTexture) == "function" and type(style.headerBorderColor) == "table" then
            local hDiv = f._wowEngineHeaderDivider
            if not hDiv then
                hDiv = f:CreateTexture(nil, "ARTWORK", nil, 2)
                hDiv:SetHeight(1)
                f._wowEngineHeaderDivider = hDiv
            end
            hDiv:ClearAllPoints()
            hDiv:SetPoint("BOTTOMLEFT", hbg, "BOTTOMLEFT", 0, 0)
            hDiv:SetPoint("BOTTOMRIGHT", hbg, "BOTTOMRIGHT", 0, 0)
            SetTexSolidColor(hDiv, style.headerBorderColor)
            hDiv:Show()
        end
    end

    -- 3. Optional close button inset & layering adjustment so X never clips under headers or bleeds across windows (ERR-050)
    if type(opts.closeBtn) == "table" and not SafeIsForbidden(opts.closeBtn) then
        if opts.adjustCloseInset ~= false and type(opts.closeBtn.ClearAllPoints) == "function" then
            local coff = tonumber(style.closeOffset) or 4
            opts.closeBtn:ClearAllPoints()
            opts.closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -coff, -coff)
        end
        if type(opts.closeBtn.SetFrameStrata) == "function" and type(f.GetFrameStrata) == "function" then
            local okS, fStrata = pcall(f.GetFrameStrata, f)
            if okS and type(fStrata) == "string" and fStrata ~= "" then
                pcall(opts.closeBtn.SetFrameStrata, opts.closeBtn, fStrata)
            end
        end
        if type(opts.closeBtn.SetFrameLevel) == "function" and type(f.GetFrameLevel) == "function" then
            local okL, fLvl = pcall(f.GetFrameLevel, f)
            if okL and type(fLvl) == "number" then
                pcall(opts.closeBtn.SetFrameLevel, opts.closeBtn, fLvl + 2)
            end
        end
    end

    -- 4. Optional title & body FontString colors + dynamic THICKOUTLINE on IllusoryBias Default Theme
    if type(opts.titleFS) == "table" and not SafeIsForbidden(opts.titleFS) then
        local tfs = opts.titleFS
        if type(tfs.SetTextColor) == "function" then
            local tc = spec.titleColor
            pcall(tfs.SetTextColor, tfs, tc[1], tc[2], tc[3], tc[4] or 1.0)
        end
        if type(tfs.GetFont) == "function" and type(tfs.SetFont) == "function" then
            if type(tfs._wowEngineOrigFont) ~= "table" then
                local okF, fp, fs, ff = pcall(tfs.GetFont, tfs)
                if okF and type(fp) == "string" and type(fs) == "number" and fs > 0 then
                    tfs._wowEngineOrigFont = { fp, fs, type(ff) == "string" and ff or "" }
                end
            end
            local orig = tfs._wowEngineOrigFont
            if type(orig) == "table" and orig[1] and orig[2] then
                if spec.id == "default" then
                    pcall(tfs.SetFont, tfs, orig[1], orig[2], "THICKOUTLINE")
                else
                    pcall(tfs.SetFont, tfs, orig[1], orig[2], orig[3] or "")
                end
            end
        end
    end
    if type(opts.bodyFS) == "table" and not SafeIsForbidden(opts.bodyFS) then
        local bc = spec.bodyColor
        if type(opts.bodyFS.SetTextColor) == "function" then
            pcall(opts.bodyFS.SetTextColor, opts.bodyFS, bc[1], bc[2], bc[3], bc[4] or 1.0)
        else
            for _, fs in ipairs(opts.bodyFS) do
                if type(fs) == "table" and not SafeIsForbidden(fs) and type(fs.SetTextColor) == "function" then
                    pcall(fs.SetTextColor, fs, bc[1], bc[2], bc[3], bc[4] or 1.0)
                end
            end
        end
    end

    -- 5. Optional sub-panels / inset cards (1px recessed espresso wells in Standard WoW theme!)
    if type(opts.subPanels) == "table" then
        local pStyle = spec.panel
        for _, sp in ipairs(opts.subPanels) do
            if type(sp) == "table" and not SafeIsForbidden(sp) then
                SafeApplyBackdrop(sp, pStyle.backdrop, pStyle.bgColor, pStyle.borderColor, nil, pStyle.underlayColor)
            end
        end
    end

    -- 6. Custom per-frame callback (may update button _themeActive flags before control refresh)
    if type(opts.onThemeChanged) == "function" then
        pcall(opts.onThemeChanged, f, spec.id, spec)
    end

    -- 7. Questie child button skinning, section dividers & right-edge vertical icon side-tabs
    if opts.skinButtons ~= false then
        RefreshFrameDescendantButtons(f, opts.closeBtn)
    end
    if type(f.RefreshSideTabs) == "function" then
        pcall(f.RefreshSideTabs, f)
    end
    if type(f._wowEngineSectionDividers) == "table" then
        for _, div in ipairs(f._wowEngineSectionDividers) do
            if type(div) == "table" and type(div.ApplyTheme) == "function" then
                pcall(div.ApplyTheme, div, spec)
            end
        end
    end
end

Theme._applyingFrame = Theme._applyingFrame or {}

function Theme:ApplyToFrame(frame)
    if SafeIsForbidden(frame) then return end
    local entry = Theme.registeredMap[frame]
    if not entry then return end
    if Theme._applyingFrame[frame] then return end
    Theme._applyingFrame[frame] = true
    pcall(Theme.ApplyToEntry, Theme, entry)
    Theme._applyingFrame[frame] = nil
end

local function ApplyToplevelWindowBehavior(frame, opts)
    if SafeIsForbidden(frame) then return end
    opts = type(opts) == "table" and opts or {}
    if opts.toplevel == false then return end
    local kind = opts.kind or "window"
    if kind == "hud" then return end
    -- Strictly enable SetToplevel(true) on top-level UIParent windows/popups/toasts/menus (never child sub-panels)
    local parent = (type(frame.GetParent) == "function") and frame:GetParent() or nil
    if parent == UIParent and type(frame.SetToplevel) == "function" then
        pcall(frame.SetToplevel, frame, true)
    end
end

local function HookFrameThemeOnShow(frame)
    if SafeIsForbidden(frame) or frame._wowEngineThemeOnShowHooked then return end
    if type(frame.HookScript) == "function" then
        frame._wowEngineThemeOnShowHooked = true
        pcall(frame.HookScript, frame, "OnShow", function(self)
            local entry = Theme.registeredMap[self]
            local opts = (type(entry) == "table" and type(entry.opts) == "table") and entry.opts or {}
            if opts.toplevel ~= false and (opts.kind or "window") ~= "hud" then
                local parent = (type(self.GetParent) == "function") and self:GetParent() or nil
                if parent == UIParent and type(self.Raise) == "function" then
                    pcall(self.Raise, self)
                end
            end
            Theme:ApplyToFrame(self)
        end)
    end
end

function Theme:RegisterFrame(frame, opts)
    if SafeIsForbidden(frame) then return frame end
    opts = type(opts) == "table" and opts or {}

    local existing = Theme.registeredMap[frame]
    if existing then
        -- Merge any new options cleanly without losing prior refs
        for k, v in pairs(opts) do
            if k == "subPanels" and type(v) == "table" and type(existing.opts.subPanels) == "table" then
                for _, sp in ipairs(v) do
                    table.insert(existing.opts.subPanels, sp)
                end
            else
                existing.opts[k] = v
            end
        end
        ApplyToplevelWindowBehavior(frame, existing.opts)
        HookFrameThemeOnShow(frame)
        Theme:ApplyToFrame(frame)
        return frame
    end

    local entry = { frame = frame, opts = opts }
    Theme.registeredMap[frame] = entry
    table.insert(Theme.registered, entry)
    ApplyToplevelWindowBehavior(frame, opts)
    HookFrameThemeOnShow(frame)
    Theme:ApplyToFrame(frame)
    return frame
end

function Theme:AddSubPanel(parentFrame, subPanel)
    if SafeIsForbidden(parentFrame) or SafeIsForbidden(subPanel) then return end
    local entry = Theme.registeredMap[parentFrame]
    if entry then
        entry.opts.subPanels = type(entry.opts.subPanels) == "table" and entry.opts.subPanels or {}
        table.insert(entry.opts.subPanels, subPanel)
        local pStyle = Theme:GetCurrent().panel
        SafeApplyBackdrop(subPanel, pStyle.backdrop, pStyle.bgColor, pStyle.borderColor, nil, pStyle.underlayColor)
    else
        Theme:RegisterFrame(subPanel, { kind = "panel" })
    end
end

local function FitToggleBtnLabel(btn, minW)
    if SafeIsForbidden(btn) or not btn.SetText then return end
    local spec = Theme:GetCurrent()
    local lbl = Theme:GetButtonLabel()
    btn:SetText(lbl)
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if fs and not SafeIsForbidden(fs) then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", 12, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -12, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
        if type(fs.SetTextColor) == "function" and type(spec.buttonTextColor) == "table" then
            local bc = spec.buttonTextColor
            pcall(fs.SetTextColor, fs, bc[1], bc[2], bc[3], bc[4] or 1.0)
        end
        local sw = (fs.GetStringWidth and fs:GetStringWidth()) or 124
        local desiredW = math.max(tonumber(minW) or 128, math.min(180, math.ceil(sw) + 28))
        if btn.SetWidth and not btn._fixedThemeWidth then
            btn:SetWidth(desiredW)
        end
    end
    Theme:StyleButton(btn, btn._themeRole or "secondary", false)
end

function Theme:RefreshToggleButtons()
    for _, rec in ipairs(Theme.toggleButtons) do
        if type(rec) == "table" and not SafeIsForbidden(rec.btn) then
            pcall(FitToggleBtnLabel, rec.btn, rec.minW)
        end
    end
end

function Theme:CreateThemeToggleButton(parent, opts)
    if SafeIsForbidden(parent) then return nil end
    opts = type(opts) == "table" and opts or {}
    local btn = CreateFrame("Button", opts.name, parent, "UIPanelButtonTemplate")
    btn._themeRole = "secondary"
    local h = tonumber(opts.height) or 22
    local w = tonumber(opts.width) or 136
    btn:SetSize(w, h)
    if opts.fixedWidth then
        btn._fixedThemeWidth = true
    end
    btn:SetScript("OnClick", function()
        Theme:Toggle(true)
    end)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        local cur = Theme:GetCurrent()
        GameTooltip:AddLine("|cff00aeffWOWEngine|r |cfff5a623Visual Theme|r")
        GameTooltip:AddLine("Active: |cffffffff" .. tostring(cur.displayName) .. "|r", 0.9, 0.95, 1.0)
        GameTooltip:AddLine("Click to switch live between |cfff5a623Default (Navy & Gold)|r and |cfff2c738Standard WoW (Questie Umber & Bronze)|r (no /reload).", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    table.insert(Theme.toggleButtons, { btn = btn, minW = tonumber(opts.minWidth) or 118 })
    FitToggleBtnLabel(btn, tonumber(opts.minWidth) or 118)
    return btn
end

function Theme:RegisterListener(key, fn)
    if not key or type(fn) ~= "function" then return end
    Theme.listeners = Theme.listeners or {}
    Theme.listeners[key] = fn
end

function Theme:ApplyAll()
    for _, entry in ipairs(Theme.registered) do
        pcall(Theme.ApplyToEntry, Theme, entry)
    end
    Theme:RefreshToggleButtons()
    if type(Theme.listeners) == "table" then
        local mode = Theme:GetMode()
        local spec = Theme:GetCurrent()
        for _, fn in pairs(Theme.listeners) do
            if type(fn) == "function" then
                pcall(fn, mode, spec)
            end
        end
    end
end

function Theme:SetMode(themeId, announceChat)
    if NS and type(NS.EnsureDB) == "function" then
        NS:EnsureDB()
    end
    WOWEngineDB = WOWEngineDB or {}
    local clean = string.lower(tostring(themeId or ""))
    if clean == "standard" or clean == "blizzard" or clean == "classic" or clean == "ingame" or clean == "questie" then
        clean = "wow"
    elseif clean == "navy" or clean == "gold" or clean == "illusorybias" then
        clean = "default"
    end
    if clean ~= "default" and clean ~= "wow" then
        clean = "default"
    end
    WOWEngineDB.uiTheme = clean
    Theme:ApplyAll()
    if announceChat and NS and type(NS.Print) == "function" then
        local spec = Theme:GetCurrent()
        NS:Print(string.format("UI Theme switched to |cfff5a623%s|r (%s) — applied live.", spec.label, spec.displayName))
    end
    return clean
end

function Theme:SetTheme(themeId, announceChat)
    return Theme:SetMode(themeId, announceChat)
end

function Theme:Toggle(announceChat)
    local nextId = (Theme:GetMode() == "default") and "wow" or "default"
    return Theme:SetMode(nextId, announceChat)
end

function Theme:HandleSlashCommand(rawArgs)
    local arg = string.lower(C and C.Trim and C.Trim(rawArgs or "") or tostring(rawArgs or ""))
    if arg == "" or arg == "toggle" then
        Theme:Toggle(true)
    elseif arg == "default" or arg == "navy" or arg == "gold" then
        Theme:SetTheme("default", true)
    elseif arg == "wow" or arg == "standard" or arg == "blizzard" or arg == "classic" or arg == "questie" then
        Theme:SetTheme("wow", true)
    else
        local cur = Theme:GetCurrent()
        if NS and NS.Print then
            NS:Print(string.format("Current UI Theme: |cfff5a623%s|r. Use |cffffd100/wowengine theme|r to toggle, or specify |cffffd100default|r / |cffffd100wow|r.", cur.displayName))
        end
    end
end

-- Persist & re-apply active theme automatically after SavedVariables load (/reload)
local themeInitFrame = CreateFrame("Frame")
pcall(themeInitFrame.RegisterEvent, themeInitFrame, "ADDON_LOADED")
pcall(themeInitFrame.RegisterEvent, themeInitFrame, "PLAYER_LOGIN")
themeInitFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 ~= addonName then return end
    pcall(Theme.ApplyAll, Theme)
end)
