local addonName, NS = ...
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068 / OPT-5)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

-- ============================================================
-- WOWEngine Dual Visual Theme Manager (FU-001)
-- Exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- 100% Blizzard TOS/API Compliant: pure visual styling, zero protected hooks.
-- ============================================================
-- Supports two live-switchable themes (no /reload required):
--   "default" — IllusoryBias Navy & Gold (#0A192F / #F5A623)
--   "wow"     — Standard WoW In-Game Dialog/Tooltip Stone & Gold Theme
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
        stripBgColor    = { 0.05, 0.13, 0.27, 0.98 },
        barTrackColor   = { 0.07, 0.12, 0.22, 0.98 },
        gridLineColor   = { 0.24, 0.38, 0.62, 0.42 },
        rowEvenColor    = { 0.04, 0.09, 0.19, 0.92 },
        rowOddColor     = { 0.05, 0.12, 0.23, 0.92 },
        rowHighlightBg  = { 0.08, 0.21, 0.42, 0.98 },
        titleColor      = { 0.961, 0.651, 0.137, 1.0 },    -- Blizzard Gold #F5A623
        bodyColor       = { 0.94, 0.96, 0.99, 1.0 },       -- Crisp off-white
        buttonTextColor = { 1.0, 0.96, 0.86, 1.0 },
        accentHex       = "|cfff5a623",
        brandHex        = "|cff00aeff",
    },

    wow = {
        id = "wow",
        label = "Standard WoW",
        displayName = "Standard WoW In-Game",
        buttonText = "Theme: Standard WoW",
        window = {
            backdrop = {
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true,
                tileSize = 32,
                edgeSize = 32,
                insets = { left = 11, right = 12, top = 12, bottom = 11 },
            },
            bgColor = { 1.0, 1.0, 1.0, 1.0 },
            underlayColor = { 0.12, 0.10, 0.08, 0.98 },    -- Solid warm Blizzard stone-slate underlay (zero bleed-through, zero navy)
            borderColor = { 1.0, 1.0, 1.0, 1.0 },
            headerBarColor = { 0.20, 0.16, 0.11, 0.96 },   -- Warm classic Blizzard bronze/stone header
            headerInset = 11,
            closeOffset = 9,
            contentPad = 16,
        },
        panel = {
            backdrop = {
                bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 12,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            },
            bgColor = { 0.16, 0.13, 0.10, 0.98 },          -- Warm stone/parchment-tinted dark panel
            underlayColor = { 0.14, 0.12, 0.09, 0.98 },    -- Solid opaque backing prevents world text bleed-through
            borderColor = { 0.82, 0.70, 0.44, 0.98 },      -- Classic Blizzard warm gold/stone border
        },
        hud = {
            backdrop = {
                bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true,
                tileSize = 16,
                edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            },
            bgColor = { 0.08, 0.07, 0.055, 0.97 },         -- Deep obsidian-bronze backing for high legibility
            underlayColor = { 0.06, 0.05, 0.04, 0.98 },    -- Solid opaque backing over bright gameplay scenes
            borderColor = { 0.95, 0.80, 0.35, 1.0 },       -- Crisp full-opacity classic Blizzard gold border
        },
        stripBgColor    = { 0.18, 0.15, 0.11, 0.98 },
        barTrackColor   = { 0.11, 0.09, 0.07, 0.98 },
        gridLineColor   = { 0.56, 0.48, 0.34, 0.42 },
        rowEvenColor    = { 0.13, 0.11, 0.09, 0.95 },
        rowOddColor     = { 0.16, 0.13, 0.10, 0.95 },
        rowHighlightBg  = { 0.25, 0.20, 0.12, 0.98 },
        titleColor      = { 1.0, 0.82, 0.0, 1.0 },         -- Classic Blizzard UI Gold #FFD100
        bodyColor       = { 0.96, 0.93, 0.86, 1.0 },       -- Warm standard WoW ivory/stone text
        buttonTextColor = { 1.0, 0.88, 0.45, 1.0 },
        accentHex       = "|cffffd100",
        brandHex        = "|cffffd100",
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
        if ul.SetColorTexture then
            ul:SetColorTexture(uc[1] or r, uc[2] or g, uc[3] or b, ua)
        else
            ul:SetTexture("Interface\\Buttons\\WHITE8x8")
            ul:SetVertexColor(uc[1] or r, uc[2] or g, uc[3] or b, ua)
        end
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
        if bgTex.SetColorTexture then
            bgTex:SetColorTexture(r, g, b, a)
        else
            bgTex:SetTexture("Interface\\Buttons\\WHITE8x8")
            bgTex:SetVertexColor(r, g, b, a)
        end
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

    -- 2. Optional header bar inset adjustment so 32px Blizzard DialogBox borders never overlap headers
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

    -- 5. Optional sub-panels / inset cards (with solid opaque underlay)
    if type(opts.subPanels) == "table" then
        local pStyle = spec.panel
        for _, sp in ipairs(opts.subPanels) do
            if type(sp) == "table" and not SafeIsForbidden(sp) then
                SafeApplyBackdrop(sp, pStyle.backdrop, pStyle.bgColor, pStyle.borderColor, nil, pStyle.underlayColor)
            end
        end
    end

    -- 6. Custom per-frame callback
    if type(opts.onThemeChanged) == "function" then
        pcall(opts.onThemeChanged, f, spec.id, spec)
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
        GameTooltip:AddLine("Click to switch live between |cfff5a623Default (Navy & Gold)|r and |cffffd100Standard WoW|r (no /reload).", 0.85, 0.85, 0.85, true)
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
    if clean == "standard" or clean == "blizzard" or clean == "classic" or clean == "ingame" then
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
    elseif arg == "wow" or arg == "standard" or arg == "blizzard" or arg == "classic" then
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
