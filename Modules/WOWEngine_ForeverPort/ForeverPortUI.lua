local addonName, NS = ...
-- ============================================================================
-- ForeverPortUI.lua — Lazy-Init Dual-Theme UI, Group Finder Tab & Hub Bridge
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Features:
--   * Zero-Taint Blizzard_GroupFinder_VanillaStyle Side Tab (InCombatLockdown safe)
--   * Live Mage Network Browser (~60 Inns, Search, Filter, Sort, 1-Click Request & Cast)
--   * Host Controls (Arcane Host / Friend of Mage, Free / Tip / Fixed Gold, Auto-Accept)
--   * Arrival & Two-Way Uber 1-5★ Rating Toast (Secure Target Host + Trade Verified ✓)
--   * Dual Theme: IllusoryBias Navy (#0A192F) & Gold (#F5A623) vs Standard WoW
--   * 3-Tier IllusoryBiasHub.lua Minimap & Matrices Hub Card (order = 88)
--   * Strictly HIGH strata | SetToplevel(true) | 0.00 ms Idle CPU | MIT License
-- ============================================================================

local FP = (type(NS) == "table" and NS.ForeverPort) or _G.ForeverPort
if type(FP) ~= "table" or FP._uiLoaded then
    return
end
FP._uiLoaded = true

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local str_lower, str_find, str_format, str_gsub, str_sub, str_match =
    string.lower, string.find, string.format, string.gsub, string.sub, string.match
local math_floor, math_ceil, math_max, math_min, math_rad, math_cos, math_sin, math_deg, math_atan2 =
    math.floor, math.ceil, math.max, math.min, math.rad, math.cos, math.sin, math.deg, math.atan2
local tbl_insert, tbl_sort, tbl_concat = table.insert, table.sort, table.concat

local ICON_PATH = "Interface\\AddOns\\" .. (addonName or "ForeverPort") .. "\\Media\\ForeverPort-Icon"
local STAR_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:11:11|t"
local ROW_COUNT = 10
local ONCALL_ROW_COUNT = 9

local CLASS_COLORS = {
    MAGE    = "3fc7eb",
    WARRIOR = "c69b6d",
    PALADIN = "f48cba",
    HUNTER  = "aad372",
    ROGUE   = "fff468",
    PRIEST  = "ffffff",
    SHAMAN  = "0070dd",
    WARLOCK = "8788ee",
    DRUID   = "ff7c0a",
}

-- Reusable scratch lists (zero table churn on browser refresh)
local rawHostsScratch = {}
local filteredHostsScratch = {}
local rawOnCallScratch = {}
local filteredOnCallScratch = {}

-- UI State
FP.uiState = {
    activeTab = "network", -- "network" | "oncall" | "host"
    filterMode = "ALL",    -- "ALL" | "FREE" | "FRIEND" | "STAR4"
    sortMode = "FEE",      -- "FEE" | "RATING" | "ROLE"
    searchText = "",
    scrollOffset = 0,
    -- FU-106: On-Call Inn Runners directory state
    onCallSearch = "",
    onCallOnlineOnly = false,
    onCallFreeOnly = false,
    onCallStar4Only = false,
    onCallScroll = 0,
    onCallTargetInn = nil, -- Selected Inn table from ForeverPortInns
}

-- ============================================================================
-- Dual Theme Helper (IllusoryBias Navy & Gold vs Standard WoW)
-- ============================================================================

function FP:GetActiveTheme()
    if self.wowEngineNS and type(self.wowEngineNS.Theme) == "table" and type(self.wowEngineNS.Theme.GetMode) == "function" then
        local okM, mode = pcall(self.wowEngineNS.Theme.GetMode, self.wowEngineNS.Theme)
        if okM and mode == "wow" then return "wow" end
        if okM and mode == "default" then return "navy" end
    end
    if self.wowEngineNS and type(WOWEngineDB) == "table" and WOWEngineDB.theme then
        local wt = str_lower(tostring(WOWEngineDB.theme))
        if str_find(wt, "wow", 1, true) or str_find(wt, "standard", 1, true) then
            return "wow"
        end
    end
    local s = self:GetSettings()
    return (s.theme == "wow") and "wow" or "navy"
end

function FP:ApplyThemeBackdrop(frame, kind)
    if not frame or not frame.SetBackdrop then return end
    local theme = self:GetActiveTheme()
    pcall(function()
        if kind == "panel" then
            if theme == "wow" then
                -- Questie Journey-Grade Recessed Espresso Well & 1px Antique Bronze Border
                frame:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    tile = false, tileSize = 0, edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                frame:SetBackdropColor(0.063, 0.051, 0.039, 0.97)
                frame:SetBackdropBorderColor(0.35, 0.28, 0.185, 0.95)
            else
                frame:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 },
                })
                frame:SetBackdropColor(0.06, 0.14, 0.26, 0.88)
                frame:SetBackdropBorderColor(0.18, 0.44, 0.68, 0.90)
            end
        else
            frame:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            if theme == "wow" then
                -- Questie Warm Charcoal-Umber & Antique Bronze-Gold Frame
                frame:SetBackdropColor(0.086, 0.071, 0.055, 0.98)
                frame:SetBackdropBorderColor(0.58, 0.46, 0.29, 1.0)
            else
                -- IllusoryBias Navy (#0A192F) & Gold (#F5A623)
                frame:SetBackdropColor(0.04, 0.10, 0.19, 0.97)
                frame:SetBackdropBorderColor(0.96, 0.65, 0.14, 1.0)
            end
        end
    end)
end

local function CreateThemedFrame(frameType, name, parent, extraTemplate)
    local tmpl = extraTemplate
    if BackdropTemplateMixin then
        if tmpl and tmpl ~= "" then
            tmpl = tmpl .. ",BackdropTemplate"
        else
            tmpl = "BackdropTemplate"
        end
    end
    return CreateFrame(frameType, name, parent, tmpl)
end

local function ColorByClass(name, classFile)
    local hex = CLASS_COLORS[classFile] or "ffffff"
    return "|cff" .. hex .. tostring(name or "Unknown") .. "|r"
end

-- ============================================================================
-- Arrival & Two-Way Uber 1-5 ★ Rating Toast (HIGH Strata, Death-Safe)
-- ============================================================================

local function UpdateSecureTargetButton(btn, hostName)
    FP._pendingToastTargetHost = hostName
    if not btn then return end
    if InCombatLockdown and InCombatLockdown() then
        btn._pendingHost = hostName
        return
    end
    btn._pendingHost = nil
    local clean = FP:NormalizeName(hostName or "")
    if clean ~= "" then
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("type1", "macro")
        btn:SetAttribute("macrotext", "/targetexact " .. clean)
        btn:SetAttribute("macrotext1", "/targetexact " .. clean)
        btn:Enable()
    else
        btn:SetAttribute("macrotext", "")
        btn:SetAttribute("macrotext1", "")
        btn:Disable()
    end
end

-- ============================================================================
-- ERR-100: UIParent-Parented Secure Action Overlays (Zero Implicit Parent
-- Protection — Every ForeverPort Window Closes & Drags Freely in Combat!)
-- ============================================================================

local function SetOverlayStateDriver(btn, active)
    if not btn then return end
    if active then
        if RegisterStateDriver then
            pcall(RegisterStateDriver, btn, "visibility", "[combat] hide; show")
        end
        btn._hasStateDriver = true
    else
        if btn._hasStateDriver and UnregisterStateDriver then
            pcall(UnregisterStateDriver, btn, "visibility")
        end
        btn._hasStateDriver = false
    end
end

local function CreateUIParentSecureButton(globalName, macroText)
    if InCombatLockdown and InCombatLockdown() then return nil end
    local btn = CreateFrame("Button", globalName, UIParent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    btn:SetFrameStrata("HIGH")
    btn:SetToplevel(true)
    btn:RegisterForClicks("AnyDown", "AnyUp")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("type1", "macro")
    if macroText then
        btn:SetAttribute("macrotext", macroText)
        btn:SetAttribute("macrotext1", macroText)
    end
    btn:Hide()
    return btn
end

function FP:EnsureSecureCastScrollBtn()
    if self.secureCastScrollBtn then return self.secureCastScrollBtn end
    local btn = CreateUIParentSecureButton("ForeverPortCastScrollBtn", "/use item:213548")
    if btn then
        btn:SetText(str_format("Cast Scroll (%d)", self:GetScrollCount()))
        self.secureCastScrollBtn = btn
    end
    return self.secureCastScrollBtn
end

function FP:EnsureSecureLFGCastScrollBtn()
    if self.secureLFGCastScrollBtn then return self.secureLFGCastScrollBtn end
    local btn = CreateUIParentSecureButton("ForeverPortLFGCastScrollBtn", "/use item:213548")
    if btn then
        btn:SetText(str_format("Cast Scroll (%d)", self:GetScrollCount()))
        self.secureLFGCastScrollBtn = btn
    end
    return self.secureLFGCastScrollBtn
end

function FP:EnsureSecureToastTargetBtn()
    if self.secureToastTargetBtn then return self.secureToastTargetBtn end
    local btn = CreateUIParentSecureButton("ForeverPortToastTargetBtn", "")
    if btn then
        btn:SetText("Target Host to Trade")
        self.secureToastTargetBtn = btn
    end
    return self.secureToastTargetBtn
end

local function AnchorOverlayToSlot(btn, win, slot)
    if not btn or not win or not slot then return end
    btn:SetFrameStrata(win.GetFrameStrata and win:GetFrameStrata() or "HIGH")
    btn:SetFrameLevel((slot.GetFrameLevel and slot:GetFrameLevel() or 10) + 10)
    btn:ClearAllPoints()
    local left = slot.GetLeft and slot:GetLeft()
    local bottom = slot.GetBottom and slot:GetBottom()
    local w = slot.GetWidth and slot:GetWidth()
    local h = slot.GetHeight and slot:GetHeight()
    if type(left) == "number" and type(bottom) == "number" and type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
        local sSlot = (slot.GetEffectiveScale and slot:GetEffectiveScale()) or 1
        local sParent = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
        local ratio = (sParent > 0) and (sSlot / sParent) or 1
        btn:SetSize(w * ratio, h * ratio)
        btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * ratio, bottom * ratio)
    else
        btn:SetAllPoints(slot)
        if C_Timer and C_Timer.After and not btn._resyncScheduled then
            btn._resyncScheduled = true
            C_Timer.After(0, function()
                btn._resyncScheduled = nil
                FP:SyncSecureActionOverlays()
            end)
        end
    end
end

function FP:SyncSecureActionOverlays()
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local sc = self:GetScrollCount()
    local scrollLabel = str_format("Cast Scroll (%d)", sc)
    local castMacro = (not inCombat and self.BuildCastScrollMacroText) and self:BuildCastScrollMacroText() or nil

    -- 1. MainFrame Cast Scroll slot + UIParent overlay
    local mf = self.mainFrame
    local mfSlot = mf and mf.castScrollSlotBtn
    local mfShown = (mf and mf:IsShown()) and true or false
    if mfSlot then
        if inCombat then
            mfSlot:SetText("Cast Scroll (Combat)")
            mfSlot:Disable()
        else
            mfSlot:SetText(scrollLabel)
            mfSlot:Enable()
        end
    end
    if not inCombat then
        if self.secureCastScrollBtn and castMacro then
            self.secureCastScrollBtn:SetAttribute("macrotext", castMacro)
            self.secureCastScrollBtn:SetAttribute("macrotext1", castMacro)
        end
        if mfShown and mfSlot and not mf._dragging then
            local btn = self:EnsureSecureCastScrollBtn()
            if btn then
                if castMacro then
                    btn:SetAttribute("macrotext", castMacro)
                    btn:SetAttribute("macrotext1", castMacro)
                end
                btn:SetText(scrollLabel)
                AnchorOverlayToSlot(btn, mf, mfSlot)
                SetOverlayStateDriver(btn, true)
                btn:Show()
            end
        elseif self.secureCastScrollBtn then
            SetOverlayStateDriver(self.secureCastScrollBtn, false)
            self.secureCastScrollBtn:ClearAllPoints()
            self.secureCastScrollBtn:Hide()
        end
    end

    -- 2. LFG Embed Cast Scroll slot + UIParent overlay
    local lp = self.lfgEmbedPanel
    local lpSlot = lp and lp.castSlotBtn
    local lfgParentOk = (not _G.LFGParentFrame) or (_G.LFGParentFrame.IsShown and _G.LFGParentFrame:IsShown())
    local lpShown = (lp and lp:IsShown() and lfgParentOk) and true or false
    if lpSlot then
        if inCombat then
            lpSlot:SetText("Cast Scroll (Combat)")
            lpSlot:Disable()
        else
            lpSlot:SetText(scrollLabel)
            lpSlot:Enable()
        end
    end
    if not inCombat then
        if self.secureLFGCastScrollBtn and castMacro then
            self.secureLFGCastScrollBtn:SetAttribute("macrotext", castMacro)
            self.secureLFGCastScrollBtn:SetAttribute("macrotext1", castMacro)
        end
        if lpShown and lpSlot then
            local btn = self:EnsureSecureLFGCastScrollBtn()
            if btn then
                if castMacro then
                    btn:SetAttribute("macrotext", castMacro)
                    btn:SetAttribute("macrotext1", castMacro)
                end
                btn:SetText(scrollLabel)
                AnchorOverlayToSlot(btn, lp, lpSlot)
                SetOverlayStateDriver(btn, true)
                btn:Show()
            end
        elseif self.secureLFGCastScrollBtn then
            SetOverlayStateDriver(self.secureLFGCastScrollBtn, false)
            self.secureLFGCastScrollBtn:ClearAllPoints()
            self.secureLFGCastScrollBtn:Hide()
        end
    end

    -- 3. ArrivalToast Target Host/Traveler slot + UIParent overlay
    local at = self.arrivalToast
    local atSlot = at and at.targetSlotBtn
    local atShown = (at and at:IsShown()) and true or false
    local targetLabel = (at and at._targetLabel) or "Target Host to Trade"
    if atSlot then
        if inCombat then
            atSlot:SetText("Target (Combat)")
            atSlot:Disable()
        else
            atSlot:SetText(targetLabel)
            if self._pendingToastTargetHost and self:NormalizeName(self._pendingToastTargetHost) ~= "" then
                atSlot:Enable()
            else
                atSlot:Disable()
            end
        end
    end
    if not inCombat then
        if atShown and atSlot and not at._dragging then
            local btn = self:EnsureSecureToastTargetBtn()
            if btn then
                btn:SetText(targetLabel)
                local pendingPeer = btn._pendingHost or self._pendingToastTargetHost
                if pendingPeer ~= nil then
                    UpdateSecureTargetButton(btn, pendingPeer)
                end
                AnchorOverlayToSlot(btn, at, atSlot)
                SetOverlayStateDriver(btn, true)
                btn:Show()
            end
        elseif self.secureToastTargetBtn then
            SetOverlayStateDriver(self.secureToastTargetBtn, false)
            self.secureToastTargetBtn:ClearAllPoints()
            self.secureToastTargetBtn:Hide()
        end
    end
end

function FP:EnsureArrivalToast()
    if self.arrivalToast then
        return self.arrivalToast
    end

    local f = CreateThemedFrame("Frame", "ForeverPortArrivalToast", UIParent)
    f:SetSize(376, 152)
    f:SetPoint("TOP", UIParent, "TOP", 0, -180)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame)
        selfFrame._dragging = true
        FP:SyncSecureActionOverlays()
        selfFrame:StartMoving()
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        selfFrame._dragging = false
        FP:SyncSecureActionOverlays()
    end)
    if UISpecialFrames then
        tbl_insert(UISpecialFrames, "ForeverPortArrivalToast")
    end
    self:ApplyThemeBackdrop(f, "window")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("|cff00aeffForeverPort|r |cfff5a623Arrived!|r")
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 14, -34)
    sub:SetPoint("RIGHT", -16, 0)
    sub:SetJustifyH("LEFT")
    f.sub = sub

    local badge = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge:SetPoint("TOPLEFT", 14, -52)
    badge:SetJustifyH("LEFT")
    f.badge = badge

    -- ERR-100: Plain insecure slot button (actual SecureActionButton overlay lives on UIParent!)
    local targetSlotBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    targetSlotBtn:SetSize(164, 24)
    targetSlotBtn:SetPoint("TOPLEFT", 14, -74)
    targetSlotBtn:SetText("Target Host to Trade")
    f.targetSlotBtn = targetSlotBtn
    f._targetLabel = "Target Host to Trade"

    local thankBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    thankBtn:SetSize(164, 24)
    thankBtn:SetPoint("LEFT", targetSlotBtn, "RIGHT", 16, 0)
    thankBtn:SetText("Thank & Leave Party")
    thankBtn:SetScript("OnClick", function()
        if f._hop then
            FP:ThankAndLeaveHop(f._hop)
        end
    end)
    f.thankBtn = thankBtn

    local rateLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rateLbl:SetPoint("BOTTOMLEFT", 14, 34)
    rateLbl:SetText("|cfff5a623Rate this ride (1-5 Stars):|r")
    f.rateLbl = rateLbl

    f.starBtns = {}
    for i = 1, 5 do
        local sb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        sb:SetSize(64, 22)
        sb:SetPoint("BOTTOMLEFT", 14 + (i - 1) * 70, 10)
        sb:SetText(tostring(i) .. " " .. STAR_ICON)
        sb._stars = i
        sb:SetScript("OnClick", function(self)
            if f._hop and f._hop.nonce then
                if FP:SubmitRating(f._hop.nonce, self._stars) then
                    f:Hide()
                end
            end
        end)
        f.starBtns[i] = sb
    end

    if f.HookScript then
        f:HookScript("OnShow", function() FP:SyncSecureActionOverlays() end)
        f:HookScript("OnHide", function() FP:SyncSecureActionOverlays() end)
    end

    f:Hide()
    self.arrivalToast = f
    return f
end

function FP:ShowArrivalToast(hop)
    if type(hop) ~= "table" then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end

    local f = self:EnsureArrivalToast()
    f._hop = hop
    self:ApplyThemeBackdrop(f, "window")

    local peer = hop.isHostSide and hop.travelerName or hop.hostName
    if hop.isHostSide then
        f.title:SetText("|cff00aeffForeverPort|r |cfff5a623Traveler Arrived!|r")
        f.sub:SetText(str_format("Traveler: |cfff5a623%s|r  |  Inn: |cff00aeff%s|r", tostring(peer), tostring(hop.innName or "")))
        f._targetLabel = "Target Traveler"
        f.thankBtn:Hide()
    else
        f.title:SetText("|cff00aeffForeverPort|r |cfff5a623Welcome to the Inn!|r")
        f.sub:SetText(str_format("Host: |cfff5a623%s|r  |  Inn: |cff00aeff%s|r", tostring(peer), tostring(hop.innName or "")))
        f._targetLabel = "Target Host to Trade"
        f.thankBtn:Show()
    end

    UpdateSecureTargetButton(self.secureToastTargetBtn, peer)

    if hop.tradeVerified then
        f.badge:SetText("|cff4cff885|r" .. STAR_ICON .. " |cff4cff88Trade Verified (OK)|r  (" .. self:FormatCopper(hop.tradeGoldCopper or 0) .. ")")
    elseif hop.wasAfkFree then
        f.badge:SetText("|cff4cff88FREE (AFK Host)|r -- Host is AFK; safe travels & rate below!")
    elseif (hop.feeCopper or 0) > 0 then
        f.badge:SetText("Listed: " .. self:FormatFeeLabel(hop.feeMode, hop.feeCopper) .. "  |cff9bb3cc(Auto-verifies on trade)|r")
    else
        f.badge:SetText("|cff4cff88Free ForeverPort Ride|r -- leave a star rating below!")
    end

    for i = 1, 5 do
        local sb = f.starBtns[i]
        if hop.ratedByMe then
            sb:Disable()
        else
            sb:Enable()
        end
        if i == 5 and hop.tradeVerified then
            sb:SetText("|cff4cff885|r" .. STAR_ICON .. " |cff4cff88OK|r")
        else
            sb:SetText(tostring(i) .. " " .. STAR_ICON)
        end
    end

    f:Show()
    if f.Raise then f:Raise() end
    self:SyncSecureActionOverlays()
end

-- ============================================================================
-- Dismissible Welcome Back AFK Hosting Summary Toast (HIGH Strata, Zero Taint)
-- ============================================================================

function FP:EnsureAfkSummaryToast()
    if self.afkSummaryToast then
        return self.afkSummaryToast
    end

    local f = CreateThemedFrame("Frame", "ForeverPortAfkSummaryToast", UIParent)
    f:SetSize(404, 122)
    f:SetPoint("TOP", UIParent, "TOP", 0, -180)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", 12, -10)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("|cff4cff88Welcome Back!|r |cff00aeffAFK Hosting Summary|r")
    f.title = title

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local line1 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line1:SetPoint("TOPLEFT", 14, -40)
    line1:SetPoint("TOPRIGHT", -14, -40)
    line1:SetJustifyH("LEFT")
    f.line1 = line1

    local line2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line2:SetPoint("TOPLEFT", 14, -60)
    line2:SetPoint("TOPRIGHT", -14, -60)
    line2:SetJustifyH("LEFT")
    f.line2 = line2

    local viewBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    viewBtn:SetSize(140, 24)
    viewBtn:SetPoint("BOTTOMLEFT", 14, 12)
    viewBtn:SetText("View AFK Stats")
    viewBtn:SetScript("OnClick", function()
        f:Hide()
        if FP.ToggleStatsUI then
            FP:ToggleStatsUI("afk")
        end
    end)

    local dismissBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    dismissBtn:SetSize(100, 24)
    dismissBtn:SetPoint("LEFT", viewBtn, "RIGHT", 8, 0)
    dismissBtn:SetText("Dismiss")
    dismissBtn:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    self.afkSummaryToast = f
    return f
end

function FP:ShowAfkSummaryToast(summary)
    if type(summary) ~= "table" then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end

    local f = self:EnsureAfkSummaryToast()
    self:ApplyThemeBackdrop(f, "window")
    f.line1:SetText(str_format(
        "Served |cff4cff88%d FREE port(s)|r while AFK (%dm) in |cff00aeff%s|r",
        math_floor(tonumber(summary.ports) or 0),
        math_floor(tonumber(summary.mins) or 0),
        tostring(summary.inn or "Official Inn")
    ))
    f.line2:SetText(str_format(
        "Goodwill Gifted: ~%s  |  AFK Rank: |cfff5a623%s|r",
        self:FormatCopper(summary.goodwill or 0),
        tostring(summary.rank or "Sleepy Gatekeeper")
    ))
    f:Show()
    if f.Raise then f:Raise() end
end

-- ============================================================================
-- Toggleable Inn / Capital Host Prompt Toast (HIGH Strata, Zero Spam)
-- ============================================================================

function FP:EnsureHostPromptToast()
    if self.hostPromptToast then
        return self.hostPromptToast
    end

    local f = CreateThemedFrame("Frame", "ForeverPortHostPromptToast", UIParent)
    f:SetSize(416, 116)
    f:SetPoint("TOP", UIParent, "TOP", 0, -165)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", 12, -10)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetWidth(338)
    title:SetJustifyH("LEFT")
    f.title = title

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function()
        FP:SnoozeInnHostPrompt(f._innID)
        f:Hide()
    end)

    local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 14, -40)
    body:SetWidth(388)
    body:SetHeight(30)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    f.body = body

    -- 3 Crisp Buttons (14 + 122 + 12 + 122 + 12 + 120 = 402 <= 416, 0 overlaps!)
    local hostBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    hostBtn:SetSize(122, 24)
    hostBtn:SetPoint("TOPLEFT", 14, -80)
    hostBtn:SetText("|cff4cff88Host Now|r")
    hostBtn:SetScript("OnClick", function()
        f:Hide()
        FP:StartHosting(false)
        FP:RefreshMainUI()
        FP:RefreshHostBeaconPill()
    end)

    local notNowBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    notNowBtn:SetSize(122, 24)
    notNowBtn:SetPoint("TOPLEFT", 148, -80)
    notNowBtn:SetText("Not Now")
    notNowBtn:SetScript("OnClick", function()
        FP:SnoozeInnHostPrompt(f._innID)
        f:Hide()
    end)

    local turnOffBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    turnOffBtn:SetSize(120, 24)
    turnOffBtn:SetPoint("TOPLEFT", 282, -80)
    turnOffBtn:SetText("|cffff9966Turn Off|r")
    turnOffBtn:SetScript("OnClick", function()
        FP:GetSettings().promptHostOnInnEnter = false
        f:Hide()
        FP:RefreshHostSettingsPanel()
        FP:Print("Inn entry host prompt turned |cffff6b6bOFF|r (re-enable via Host & Settings or /fp prompt).")
    end)

    f:Hide()
    self.hostPromptToast = f
    return f
end

function FP:HideHostPromptToast()
    if self.hostPromptToast and self.hostPromptToast:IsShown() then
        self.hostPromptToast:Hide()
    end
end

function FP:ShowHostPromptToast(inn)
    if type(inn) ~= "table" then return end
    if self.hostingActive or self:IsBlockedInTransit() then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local s = self:GetSettings()
    if s.promptHostOnInnEnter == false then return end

    local f = self:EnsureHostPromptToast()
    self:ApplyThemeBackdrop(f, "window")
    local innLabel = (self.Inns and self.Inns:FormatInnLabel(inn)) or inn.name or "Official Inn"
    local ratePlain = self:FormatFeePlain(s.feeMode, s.feeCopper)
    local afkNote = (s.afkFreePorts ~= false) and " | AFK = Free" or ""
    f._innID = inn.id
    f.title:SetText("|cff00aeffForeverPort|r -- |cfff5a623Host at " .. tostring(inn.name or innLabel) .. "?|r")
    f.body:SetText(str_format(
        "You entered |cff00aeff%s|r. Want to open Inn hosting? (Rate: %s%s)",
        tostring(innLabel),
        tostring(ratePlain),
        afkNote
    ))
    f:Show()
    if f.Raise then f:Raise() end
end
-- ============================================================================

local function RoleSortRank(role)
    if role == "ARCANE" then return 1 end
    if role == "FRIEND" then return 2 end
    if role == "PORTAL" then return 3 end
    return 4
end

local function SortHostsList(list, sortKey, sortAsc)
    local key = sortKey or "FEE"
    local asc = (sortAsc ~= false)
    tbl_sort(list, function(a, b)
        local cmp = 0
        if key == "INN" then
            local ia = str_lower(tostring(a.innName or a.innID or ""))
            local ib = str_lower(tostring(b.innName or b.innID or ""))
            if ia ~= ib then cmp = (ia < ib) and -1 or 1 end
        elseif key == "HOST" then
            local ha = str_lower(FP:GetDisplayName(a))
            local hb = str_lower(FP:GetDisplayName(b))
            if ha ~= hb then cmp = (ha < hb) and -1 or 1 end
        elseif key == "ROLE" then
            local ra, rb = RoleSortRank(a.role), RoleSortRank(b.role)
            if ra ~= rb then cmp = (ra < rb) and -1 or 1 end
        elseif key == "RATING" then
            local ra = (a.starCount and a.starCount > 0) and (a.starSum / a.starCount) or 0
            local rb = (b.starCount and b.starCount > 0) and (b.starSum / b.starCount) or 0
            if ra ~= rb then
                cmp = (ra < rb) and -1 or 1
            elseif (a.starCount or 0) ~= (b.starCount or 0) then
                cmp = ((a.starCount or 0) < (b.starCount or 0)) and -1 or 1
            end
        else
            local fa = (a.isAfkFree or a.feeMode == "FREE") and 0 or (a.feeCopper or 0)
            local fb = (b.isAfkFree or b.feeMode == "FREE") and 0 or (b.feeCopper or 0)
            if fa ~= fb then cmp = (fa < fb) and -1 or 1 end
        end

        if cmp ~= 0 then
            if asc then
                return cmp < 0
            else
                return cmp > 0
            end
        end
        local da = str_lower(tostring(a.innName or ""))
        local db = str_lower(tostring(b.innName or ""))
        if da ~= db then return da < db end
        local na = str_lower(FP:GetDisplayName(a))
        local nb = str_lower(FP:GetDisplayName(b))
        if na ~= nb then return na < nb end
        return str_lower(tostring(a.listingKey or a.wireName or a.name or "")) < str_lower(tostring(b.listingKey or b.wireName or b.name or ""))
    end)
end

function FP:ToggleSortColumn(colKey)
    local s = self:GetSettings()
    if s.sortKey == colKey then
        s.sortAsc = not (s.sortAsc ~= false)
    else
        s.sortKey = colKey
        -- Intuitive defaults: Rating DESC, text/price columns ASC
        s.sortAsc = (colKey ~= "RATING")
    end
    self.uiState.scrollOffset = 0
    self:RefreshSortHeaderLabels()
    self:RefreshNetworkRows()
    self:RefreshLFGEmbedPanel()
end

function FP:RefreshSortHeaderLabels()
    local s = self:GetSettings()
    local curKey = s.sortKey or "FEE"
    local arrow = (s.sortAsc ~= false) and " [^]" or " [v]"

    if self.mainFrame and self.mainFrame.sortHeaders then
        for _, h in ipairs(self.mainFrame.sortHeaders) do
            if h.key == curKey then
                h.fs:SetText("|cff00aeff" .. h.label .. arrow .. "|r")
            else
                h.fs:SetText("|cfff5a623" .. h.label .. "|r")
            end
        end
    end

    if self.lfgEmbedPanel and self.lfgEmbedPanel.sortBtns then
        for _, sb in ipairs(self.lfgEmbedPanel.sortBtns) do
            if sb.key == curKey then
                sb.btn:SetText("|cff00aeff" .. sb.label .. ((s.sortAsc ~= false) and "^" or "v") .. "|r")
            else
                sb.btn:SetText(sb.label)
            end
        end
    end
end

function FP:FormatSourceBadge(h)
    if type(h) ~= "table" then return "" end
    local src = h.source or "FP"
    if src == "LSSN" then
        return " |cff4cff88[Shared Net]|r"
    elseif src == "PTX" then
        return " |cfff5a623[Portaxi]|r"
    elseif src == "PTAXI" then
        return " |cffc084fc[PortalTaxi]|r"
    elseif src == "LIMPASS" then
        return " |cff8aa2bc[Liminal]|r"
    end
    return " |cff00aeff[FP]|r"
end

function FP:RefreshNetworkRows()
    local f = self.mainFrame
    if not f or not f:IsShown() or self.uiState.activeTab ~= "network" then return end

    self:GetLiveHostsSnapshot(rawHostsScratch)
    for i = #filteredHostsScratch, 1, -1 do
        filteredHostsScratch[i] = nil
    end

    local q = str_lower(str_gsub(tostring(self.uiState.searchText or ""), "^%s+", ""))
    local fm = self.uiState.filterMode

    for i = 1, #rawHostsScratch do
        local h = rawHostsScratch[i]
        local pass = true
        local isPortal = (h.listingType == "PORTAL" or h.role == "PORTAL")
        if fm == "INN" then
            pass = not isPortal
        elseif fm == "PORTAL" then
            pass = isPortal
        elseif fm == "FREE" then
            pass = (h.isAfkFree == true or h.feeMode == "FREE" or (h.feeCopper or 0) <= 0)
        elseif fm == "FRIEND" then
            pass = (h.role == "FRIEND")
        elseif fm == "STAR4" then
            local avg = (h.starCount and h.starCount > 0) and (h.starSum / h.starCount) or 0
            pass = (avg >= 4.0)
        end

        if pass and q ~= "" then
            local blob = str_lower(tostring(h.innName or "") .. " " .. tostring(h.zoneLabel or "") .. " " .. tostring(h.name or "") .. " " .. tostring(h.innID or ""))
            if not str_find(blob, q, 1, true) then
                pass = false
            end
        end

        if pass then
            tbl_insert(filteredHostsScratch, h)
        end
    end

    local sCfg = self:GetSettings()
    SortHostsList(filteredHostsScratch, sCfg.sortKey, sCfg.sortAsc)
    self:RefreshSortHeaderLabels()

    local total = #filteredHostsScratch
    local maxOff = math_max(0, total - ROW_COUNT)
    if self.uiState.scrollOffset > maxOff then
        self.uiState.scrollOffset = maxOff
    end
    if self.uiState.scrollOffset < 0 then
        self.uiState.scrollOffset = 0
    end

    local off = self.uiState.scrollOffset
    for i = 1, ROW_COUNT do
        local row = f.netRows[i]
        local h = filteredHostsScratch[off + i]
        if h then
            row._host = h
            local isPortal = (h.listingType == "PORTAL" or h.role == "PORTAL")
            if isPortal then
                row.innText:SetText("|cffc084fc" .. tostring(h.portalCities or h.innName or "Portals") .. "|r")
            else
                row.innText:SetText("|cff00aeff" .. tostring(h.innName or h.innID or "Inn") .. "|r")
            end
            local afkTag = h.isAfkFree and " |cff4cff88[AFK-FREE]|r" or ""
            local autoTag = h.autoAccept and " |cff4cff88[Auto]|r" or ""
            local srcTag = self:FormatSourceBadge(h)
            row.hostText:SetText(ColorByClass(self:GetDisplayName(h), h.classFile) .. srcTag .. afkTag .. autoTag)
            if isPortal then
                row.roleText:SetText("|cffc084fcPortal Seller|r")
            elseif h.role == "ARCANE" then
                row.roleText:SetText("|cff3fc7ebArcane Host|r")
            else
                row.roleText:SetText("|cfff5a623Friend of Mage|r")
            end
            row.feeText:SetText(self:FormatFeeLabel(h.feeMode, h.feeCopper, h.isAfkFree))
            local rTxt = self:FormatRating(h.starSum, h.starCount)
            row.rateText:SetText(rTxt)
            if isPortal and (h.mapID or 0) > 0 and row.pinBtn then
                row.pinBtn:Show()
            elseif row.pinBtn then
                row.pinBtn:Hide()
            end
            if h.isSelf then
                row.reqBtn:SetText(isPortal and "Selling" or "Hosting")
                row.reqBtn:Disable()
            else
                row.reqBtn:SetText(isPortal and "Portal" or "Request")
                row.reqBtn:Enable()
            end
            row:Show()
        else
            row._host = nil
            row:Hide()
        end
    end

    if f.bridgeNetLine and self.FormatBridgeStatusSummary then
        f.bridgeNetLine:SetText(self:FormatBridgeStatusSummary())
    end

    if total == 0 then
        local innCnt = (self.Inns and self.Inns.GetStaticCount) and self.Inns:GetStaticCount() or 60
        f.emptyText:SetText(str_format(
            "No matching hosts online right now across %d+ verified WoW: Forever Inns.\n" ..
            "Active Cross-Addon Bridges: %s\n" ..
            "Tip: Step into any official Inn & open |cfff5a623Host & Settings|r to host across all enabled networks!",
            innCnt,
            (self.FormatBridgeStatusSummary and self:FormatBridgeStatusSummary()) or tostring(self:GetFactionChannelName())
        ))
        f.emptyText:Show()
    else
        f.emptyText:Hide()
    end

    f.scrollLabel:SetText(str_format("Showing %d-%d of %d live host(s)", total > 0 and (off + 1) or 0, math_min(total, off + ROW_COUNT), total))
    f.prevBtn:SetEnabled(off > 0)
    f.nextBtn:SetEnabled(off < maxOff)
end

-- ============================================================================
-- FU-106: On-Call Inn Runners Sorting, Filtering, Target Picker & Toast
-- ============================================================================

local function OnCallStatusRank(r)
    if r.isOnline then
        if r.status == "AVAILABLE" then return 1 end
        return 2
    end
    return 3
end

local function SortOnCallList(list, sortKey, sortAsc)
    local key = sortKey or "STATUS"
    local asc = (sortAsc ~= false)
    tbl_sort(list, function(a, b)
        local va, vb
        if key == "RUNNER" then
            va = str_lower(tostring(FP:GetDisplayName(a) or ""))
            vb = str_lower(tostring(FP:GetDisplayName(b) or ""))
        elseif key == "INNS" then
            va = str_lower(tostring(a.hearth or "") .. " " .. tostring(FP:FormatOnCallCoverage(a.coverage, a.customInns)))
            vb = str_lower(tostring(b.hearth or "") .. " " .. tostring(FP:FormatOnCallCoverage(b.coverage, b.customInns)))
        elseif key == "FEE" then
            va = tonumber(a.feeCopper) or 0
            vb = tonumber(b.feeCopper) or 0
        elseif key == "RATING" then
            va = (a.starCount and a.starCount > 0) and (a.starSum / a.starCount) or 0
            vb = (b.starCount and b.starCount > 0) and (b.starSum / b.starCount) or 0
        else
            va = OnCallStatusRank(a)
            vb = OnCallStatusRank(b)
            if va == vb then
                local sa = tonumber(a.seenAgoSecs) or 0
                local sb = tonumber(b.seenAgoSecs) or 0
                if sa ~= sb then
                    if asc then return sa < sb else return sa > sb end
                end
            end
        end
        if va ~= vb then
            if asc then return va < vb else return va > vb end
        end
        return str_lower(tostring(a.name or "")) < str_lower(tostring(b.name or ""))
    end)
end

function FP:RefreshOnCallSortHeaders()
    local f = self.mainFrame
    if not f or not f.onCallSortHeaders then return end
    local s = self:GetSettings()
    local activeKey = s.onCallSortKey or "STATUS"
    local arrow = (s.onCallSortAsc ~= false) and " |cff4cff88[^]|r" or " |cff4cff88[v]|r"
    for i = 1, #f.onCallSortHeaders do
        local h = f.onCallSortHeaders[i]
        if h.key == activeKey then
            h.fs:SetText("|cff00aeff" .. h.label .. "|r" .. arrow)
        else
            h.fs:SetText("|cfff5a623" .. h.label .. "|r")
        end
    end
end

function FP:ToggleOnCallSortColumn(colKey)
    local s = self:GetSettings()
    if s.onCallSortKey == colKey then
        s.onCallSortAsc = not (s.onCallSortAsc ~= false)
    else
        s.onCallSortKey = colKey
        s.onCallSortAsc = (colKey ~= "RATING")
    end
    self.uiState.onCallScroll = 0
    self:RefreshOnCallPanel()
end

function FP:EnsureInnPickerMenu()
    if self.innPickerMenu then return self.innPickerMenu end
    local m = CreateThemedFrame("Frame", "ForeverPortInnPickerMenu", UIParent)
    m:SetSize(256, 260)
    m:SetFrameStrata("HIGH")
    m:SetToplevel(true)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    if UISpecialFrames then
        tbl_insert(UISpecialFrames, "ForeverPortInnPickerMenu")
    end

    local hdr = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdr:SetPoint("TOPLEFT", 10, -8)
    hdr:SetText("|cff00aeffPick Target Inn|r |cff8aa2bc(Scroll)|r")

    local closeBtn = CreateFrame("Button", nil, m, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() m:Hide() end)

    local sBox = CreateFrame("EditBox", nil, m, "InputBoxTemplate")
    sBox:SetSize(230, 18)
    sBox:SetPoint("TOPLEFT", 14, -26)
    sBox:SetAutoFocus(false)
    sBox:SetScript("OnTextChanged", function(selfBox)
        m._filter = str_lower(selfBox:GetText() or "")
        m._offset = 0
        FP:RefreshInnPickerMenu()
    end)
    sBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus(); m:Hide() end)
    m.searchBox = sBox

    m.rows = {}
    for i = 1, 9 do
        local b = CreateFrame("Button", nil, m)
        b:SetSize(236, 20)
        b:SetPoint("TOPLEFT", 10, -50 - (i - 1) * 21)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(b)
        hl:SetColorTexture(0.0, 0.68, 1.0, 0.22)
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", 4, 0)
        fs:SetPoint("RIGHT", -4, 0)
        fs:SetJustifyH("LEFT")
        b.fs = fs
        b:SetScript("OnClick", function()
            FP.uiState.onCallTargetInn = b._inn
            m:Hide()
            FP:RefreshOnCallPanel()
        end)
        m.rows[i] = b
    end

    m:EnableMouseWheel(true)
    m:SetScript("OnMouseWheel", function(_, delta)
        m._offset = math_max(0, (m._offset or 0) - delta * 2)
        FP:RefreshInnPickerMenu()
    end)

    m._filter = ""
    m._offset = 0
    m:Hide()
    self.innPickerMenu = m
    return m
end

function FP:RefreshInnPickerMenu()
    local m = self.innPickerMenu
    if not m or not m:IsShown() then return end
    self:ApplyThemeBackdrop(m, "window")
    local inns = (self.Inns and self.Inns.GetFactionInns) and self.Inns:GetFactionInns() or {}
    local filtered = {}
    local q = m._filter or ""
    for i = 1, #inns do
        local inn = inns[i]
        local lbl = (self.Inns and self.Inns:FormatInnLabel(inn)) or (inn.name or "")
        if q == "" or str_find(str_lower(lbl .. " " .. tostring(inn.continent or "")), q, 1, true) then
            tbl_insert(filtered, inn)
        end
    end
    local maxOff = math_max(0, #filtered - 9)
    m._offset = math_max(0, math_min(maxOff, m._offset or 0))
    for i = 1, 9 do
        local b = m.rows[i]
        local inn = filtered[m._offset + i]
        if inn then
            b._inn = inn
            local lbl = (self.Inns and self.Inns:FormatInnLabel(inn)) or inn.name
            b.fs:SetText((inn.isCapital and "|cfff5a623" or "|cffd8e6f5") .. tostring(lbl) .. "|r")
            b:Show()
        else
            b._inn = nil
            b:Hide()
        end
    end
end

function FP:ToggleInnPickerMenu(anchorBtn)
    local m = self:EnsureInnPickerMenu()
    if m:IsShown() then
        m:Hide()
        return
    end
    m:ClearAllPoints()
    if anchorBtn then
        m:SetPoint("TOPRIGHT", anchorBtn, "BOTTOMRIGHT", 0, -2)
    else
        m:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    m._filter = ""
    m._offset = 0
    m.searchBox:SetText("")
    m:Show()
    if m.Raise then m:Raise() end
    self:RefreshInnPickerMenu()
end

function FP:RefreshOnCallPanel()
    local f = self.mainFrame
    if not f or not f.onCallPanel or not f.onCallControls then return end
    local oc = f.onCallControls
    local s = self:GetSettings()

    oc.cbOptIn:SetChecked(s.onCallOptIn == true)
    oc.covBtn:SetText("Area: " .. self:FormatOnCallCoverage(s.onCallCoverage, ""))
    if not oc.customEdit:HasFocus() then oc.customEdit:SetText(tostring(s.onCallCustomInns or "")) end
    if not oc.noteEdit:HasFocus() then oc.noteEdit:SetText(tostring(s.onCallNote or "")) end
    local g = math_floor((s.onCallFeeCopper or 0) / 10000)
    local sv = math_floor(((s.onCallFeeCopper or 0) % 10000) / 100)
    if not oc.feeGoldEdit:HasFocus() then oc.feeGoldEdit:SetText(tostring(g)) end
    if not oc.feeSilvEdit:HasFocus() then oc.feeSilvEdit:SetText(tostring(sv)) end
    oc.hearthLbl:SetText("Hearth: |cff00aeff" .. self:GetHearthBindLocation() .. "|r")

    oc.fltOnline:SetText(self.uiState.onCallOnlineOnly and "|cff4cff88Online *|r" or "Online")
    oc.fltFree:SetText(self.uiState.onCallFreeOnly and "|cff4cff88Free/Tip *|r" or "Free/Tip")
    oc.fltStar4:SetText(self.uiState.onCallStar4Only and "|cff4cff884+ *|r" or "4+ Stars")

    local tInn = self.uiState.onCallTargetInn
    if not tInn and self.Inns and self.Inns.GetFactionInns then
        local fInns = self.Inns:GetFactionInns()
        if fInns and fInns[1] then
            tInn = fInns[1]
            self.uiState.onCallTargetInn = tInn
        end
    end
    local tLbl = tInn and ((self.Inns and self.Inns:FormatInnLabel(tInn)) or tInn.name) or "Pick Target Inn..."
    if #tLbl > 26 then tLbl = string.sub(tLbl, 1, 24) .. ".." end
    oc.targetInnBtn:SetText("Target: |cff00aeff" .. tLbl .. "|r")

    self:GetOnCallSnapshot(rawOnCallScratch)
    for i = #filteredOnCallScratch, 1, -1 do filteredOnCallScratch[i] = nil end
    local q = str_lower(str_gsub(tostring(self.uiState.onCallSearch or ""), "^%s+", ""))
    q = str_gsub(q, "%s+$", "")

    for i = 1, #rawOnCallScratch do
        local r = rawOnCallScratch[i]
        local pass = true
        if self.uiState.onCallOnlineOnly and not r.isOnline then
            pass = false
        end
        if pass and self.uiState.onCallFreeOnly and (tonumber(r.feeCopper) or 0) > 0 then
            pass = false
        end
        if pass and self.uiState.onCallStar4Only then
            local avg = (r.starCount and r.starCount > 0) and (r.starSum / r.starCount) or 0
            if avg < 4.0 then pass = false end
        end
        if pass and q ~= "" then
            local covStr = self:FormatOnCallCoverage(r.coverage, r.customInns)
            local blob = str_lower(
                tostring(r.name or "") .. " " .. tostring(r.zone or "") .. " "
                .. tostring(r.hearth or "") .. " " .. tostring(covStr or "") .. " "
                .. tostring(r.customInns or "") .. " " .. tostring(r.note or "")
            )
            if not str_find(blob, q, 1, true) then
                pass = false
            end
        end
        if pass then
            tbl_insert(filteredOnCallScratch, r)
        end
    end

    SortOnCallList(filteredOnCallScratch, s.onCallSortKey, s.onCallSortAsc)
    self:RefreshOnCallSortHeaders()

    local total = #filteredOnCallScratch
    local maxOff = math_max(0, total - ONCALL_ROW_COUNT)
    if self.uiState.onCallScroll > maxOff then self.uiState.onCallScroll = maxOff end
    if self.uiState.onCallScroll < 0 then self.uiState.onCallScroll = 0 end
    local off = self.uiState.onCallScroll

    for i = 1, ONCALL_ROW_COUNT do
        local row = f.onCallRows[i]
        local r = filteredOnCallScratch[off + i]
        if r then
            row._runner = r
            local dispName = self:GetDisplayName(r)
            row.nameText:SetText(ColorByClass(dispName, r.classFile))
            if r.isOnline then
                if r.status == "BUSY" then
                    row.statusText:SetText("|cfff5a623BUSY|r " .. tostring(r.zone or ""))
                else
                    row.statusText:SetText("|cff4cff88ONLINE|r " .. tostring(r.zone or ""))
                end
            else
                row.statusText:SetText("|cff8aa2bc" .. self:FormatOnCallSeenAgo(r.seenAgoSecs) .. "|r " .. tostring(r.zone or ""))
            end
            local covLbl = self:FormatOnCallCoverage(r.coverage, r.customInns)
            local hearthPart = (r.hearth and r.hearth ~= "" and r.hearth ~= "Unknown") and ("HS:" .. r.hearth .. " | ") or ""
            row.innsText:SetText("|cffd8e6f5" .. hearthPart .. covLbl .. "|r")
            local feeCopper = tonumber(r.feeCopper) or 0
            row.feeText:SetText((feeCopper > 0) and self:FormatFeeLabel("FIXED", feeCopper) or "|cff4cff88Free/Tip|r")
            row.rateText:SetText(self:FormatRating(r.starSum, r.starCount))

            if r.isSelf then
                row.msgBtn:SetText("You")
                row.msgBtn:Disable()
            else
                local cd = self:GetOnCallWhisperCooldownRemaining(r)
                if cd > 0 then
                    row.msgBtn:SetText(str_format("%ds", cd))
                    row.msgBtn:Disable()
                else
                    row.msgBtn:SetText("Message")
                    row.msgBtn:Enable()
                end
            end
            row:Show()
        else
            row._runner = nil
            row:Hide()
        end
    end

    if total == 0 then
        oc.emptyLbl:SetText("No opted-in On-Call Inn Runners match yet.\nCheck |cff4cff88Opt-In On-Call|r above to list yourself or click |cff00aeffRefresh Roster|r!")
        oc.emptyLbl:Show()
    else
        oc.emptyLbl:Hide()
    end

    oc.scrollLabel:SetText(str_format("Showing %d-%d of %d opted-in runner(s) (Cap 250)", total > 0 and (off + 1) or 0, math_min(total, off + ONCALL_ROW_COUNT), total))
    oc.prevBtn:SetEnabled(off > 0)
    oc.nextBtn:SetEnabled(off < maxOff)
end

function FP:EnsureOnCallRequestToast()
    if self.onCallToast then return self.onCallToast end
    local t = CreateThemedFrame("Frame", "ForeverPortOnCallToast", UIParent)
    t:SetSize(356, 118)
    t:SetPoint("TOP", UIParent, "TOP", 0, -148)
    t:SetFrameStrata("HIGH")
    t:SetToplevel(true)
    t:SetClampedToScreen(true)
    t:EnableMouse(true)
    t:SetMovable(true)
    t:RegisterForDrag("LeftButton")
    t:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    t:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)

    local icon = t:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("TOPLEFT", 10, -10)
    icon:SetTexture(ICON_PATH)

    local hdr = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    hdr:SetWidth(280)
    hdr:SetJustifyH("LEFT")
    hdr:SetText("|cff00aeffForeverPort|r |cfff5a623On-Call Inn Request!|r")

    local closeBtn = CreateFrame("Button", nil, t, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() t:Hide() end)

    local body = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 12, -36)
    body:SetWidth(332)
    body:SetHeight(44)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    t.body = body

    local btnOmw = CreateFrame("Button", nil, t, "UIPanelButtonTemplate")
    btnOmw:SetSize(108, 22)
    btnOmw:SetPoint("BOTTOMLEFT", 10, 10)
    btnOmw:SetText("|cff4cff88On My Way!|r")
    btnOmw:SetScript("OnClick", function()
        if t._req then
            FP:ReplyOnCallRequest(t._req, "OMW")
        end
        t:Hide()
    end)

    local btnPin = CreateFrame("Button", nil, t, "UIPanelButtonTemplate")
    btnPin:SetSize(108, 22)
    btnPin:SetPoint("BOTTOMLEFT", 124, 10)
    btnPin:SetText("|cff00aeffPin Inn|r")
    btnPin:SetScript("OnClick", function()
        if t._req then
            FP:PinLocation(t._req.innObj or t._req.targetInnText)
        end
    end)

    local btnDec = CreateFrame("Button", nil, t, "UIPanelButtonTemplate")
    btnDec:SetSize(108, 22)
    btnDec:SetPoint("BOTTOMLEFT", 238, 10)
    btnDec:SetText("Decline")
    btnDec:SetScript("OnClick", function()
        if t._req then
            FP:ReplyOnCallRequest(t._req, "DECLINE")
        end
        t:Hide()
    end)

    t:Hide()
    self.onCallToast = t
    return t
end

function FP:ShowOnCallRequestToast(req)
    if type(req) ~= "table" then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local t = self:EnsureOnCallRequestToast()
    self:ApplyThemeBackdrop(t, "window")
    t._req = req
    t.body:SetText(str_format(
        "|cfff5a623%s|r asks if you can head to |cff00aeff%s|r for a Conscription Scroll port.\nOffered: |cff4cff88%s|r",
        tostring(req.senderDisplay or req.senderWire or "Traveler"),
        tostring(req.targetInnText or "Official Inn"),
        tostring(req.offeredText or "Free / Tips")
    ))
    t:Show()
    if t.Raise then t:Raise() end
end

function FP:HideOnCallRequestToast()
    if self.onCallToast and self.onCallToast:IsShown() then
        self.onCallToast:Hide()
    end
end

function FP:RefreshMainUI()
    local f = self.mainFrame
    if not f or not f:IsShown() then return end

    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.netPanel, "panel")
    if f.onCallPanel then self:ApplyThemeBackdrop(f.onCallPanel, "panel") end
    self:ApplyThemeBackdrop(f.hostPanel, "panel")

    -- Header Inn & Scroll count badges
    local inn = self.currentInn
    if inn then
        local innLabel = (self.Inns and self.Inns:FormatInnLabel(inn)) or inn.name
        local hostBadge = ""
        if self:IsAfkHostingFree() then
            hostBadge = " |cff4cff88[HOSTING AFK - FREE]|r"
        elseif self.hostingActive then
            hostBadge = " |cfff5a623[HOSTING]|r"
        end
        f.innStatus:SetText("|cff4cff88Official Inn:|r |cff00aeff" .. innLabel .. "|r" .. hostBadge)
    elseif self.currentInnReason == "FLIGHT_PATH" then
        f.innStatus:SetText("|cfff5a623On Flight Path|r (Hosting Paused Until Grounded in Official Inn)")
    elseif self.currentInnReason == "CAMP_REST" then
        f.innStatus:SetText("|cffff6b6bOpen-World Camp Rest|r (Step into an Official Inn to Host)")
    else
        f.innStatus:SetText("|cff9bb3ccNot in an Official Inn|r (Traveler Mode)")
    end

    if f.afkNoticeText then
        local s = self:GetSettings()
        if self:IsAfkHostingFree() then
            local liveHops = self.afkSession and math_floor(tonumber(self.afkSession.ports) or 0) or 0
            f.afkNoticeText:SetText(str_format("|cff4cff88AFK-FREE HOSTING ACTIVE:|r All ports are currently FREE & tracked! (Session AFK Hops: |cff00aeff%d|r)", liveHops))
        elseif s.afkFreePorts ~= false then
            f.afkNoticeText:SetText("|cff00aeff" .. tostring(self.AFK_NOTICE_TEXT) .. "|r")
        else
            f.afkNoticeText:SetText("|cff8aa2bcAFK-Free Hosting is currently disabled in Host & Settings (default ON).|r")
        end
    end

    local sc = self:GetScrollCount()
    local scColor = sc > 0 and "|cff4cff88" or "|cffff6b6b"
    if self:IsPlayerMage() then
        local rc = self:GetRuneOfPortalsCount()
        f.scrollBadge:SetText(str_format("%sScrolls: %d|r  |  |cffc084fcRunes: %d|r", scColor, sc, rc))
    else
        f.scrollBadge:SetText(str_format("%sScrolls: %d|r", scColor, sc))
    end
    self:SyncSecureActionOverlays()

    -- Active hop summary in footer
    if self.activeHop and not self.activeHop.completed then
        f.hopFooter:SetText(str_format(
            "Active Hop: |cfff5a623%s|r -> |cff00aeff%s|r (%s)",
            tostring(self.activeHop.hostName or ""),
            tostring(self.activeHop.innName or ""),
            self.activeHop.hostAccepted and "|cff4cff88Accepted -- Cast Scroll!|r" or "|cffffd100Waiting for invite...|r"
        ))
    else
        f.hopFooter:SetText("Select any Inn host above, click |cfff5a623Request|r, then click |cff4cff88Cast Scroll|r (Item 213548).")
    end

    -- Tab visibility
    if self.uiState.activeTab == "host" then
        f.netPanel:Hide()
        if f.onCallPanel then f.onCallPanel:Hide() end
        f.hostPanel:Show()
        self:RefreshHostSettingsPanel()
    elseif self.uiState.activeTab == "oncall" and f.onCallPanel then
        f.netPanel:Hide()
        f.hostPanel:Hide()
        f.onCallPanel:Show()
        self:RefreshOnCallPanel()
    else
        f.hostPanel:Hide()
        if f.onCallPanel then f.onCallPanel:Hide() end
        f.netPanel:Show()
        self:RefreshNetworkRows()
    end
end

function FP:RefreshHostSettingsPanel()
    local f = self.mainFrame
    if not f or not f.hostControls then return end
    local c = f.hostControls
    local s = self:GetSettings()

    if self.hostingActive then
        c.hostToggleBtn:SetText("|cffff6b6bStop Inn Hosting|r")
    else
        c.hostToggleBtn:SetText("|cff4cff88Start Inn Hosting|r")
    end

    if c.portalToggleBtn then
        if self.portalSellerActive then
            c.portalToggleBtn:SetText("|cffff6b6bStop Portal Sales|r")
        else
            c.portalToggleBtn:SetText("|cffc084fcSell City Portals|r")
        end
    end
    if c.cbPortalAutoAccept then
        c.cbPortalAutoAccept:SetChecked(s.portalAutoAccept == true)
    end

    c.roleStatus:SetText("Active Role: " .. (s.role == "ARCANE" and "|cff3fc7ebArcane Host (Mage)|r" or "|cfff5a623Friend of Mage (Any Class)|r"))
    local afkRateNote = self:IsAfkHostingFree() and "  |cff4cff88(Overridden to FREE while AFK)|r" or "  |cff8aa2bc(In-game gold/silver only)|r"
    c.rateStatus:SetText("Current Listed Rate: " .. self:FormatFeeLabel(s.feeMode, s.feeCopper) .. afkRateNote)

    local g = math_floor((s.feeCopper or 0) / 10000)
    local sv = math_floor(((s.feeCopper or 0) % 10000) / 100)
    if not c.goldEdit:HasFocus() then c.goldEdit:SetText(tostring(g)) end
    if not c.silverEdit:HasFocus() then c.silverEdit:SetText(tostring(sv)) end

    c.cbAutoAccept:SetChecked(s.autoAcceptInInn == true)
    c.cbAutoHost:SetChecked(s.autoHostInInn == true)
    c.cbAllowNew:SetChecked(s.allowNewRiders == true)
    c.cbLSSN:SetChecked(s.libSharedInterop ~= false)
    if c.cbExtraBridges then
        c.cbExtraBridges:SetChecked(s.extraBridgesInterop ~= false)
    end
    if c.cbAutoSummon then
        c.cbAutoSummon:SetChecked(s.autoConfirmScrollSummon ~= false)
    end
    c.cbAutoThank:SetChecked(s.autoThankLeave == true)
    c.cbLFGTab:SetChecked(s.showGroupFinderTab == true)
    c.cbShowBeacon:SetChecked(s.showHostBeacon ~= false)
    c.cbSeparateIcon:SetChecked(s.separateMinimapIcon == true)
    if c.cbShowSecondName then
        c.cbShowSecondName:SetChecked(s.showSecondName == true)
    end
    if c.cbAfkFreePorts then
        c.cbAfkFreePorts:SetChecked(s.afkFreePorts ~= false)
    end
    if c.cbPromptOnInn then
        c.cbPromptOnInn:SetChecked(s.promptHostOnInnEnter ~= false)
    end
    if c.cbOnCallOptIn then
        c.cbOnCallOptIn:SetChecked(s.onCallOptIn == true)
    end

    local minStar = tonumber(s.minTravelerRating) or 0
    c.minStarBtn:SetText(minStar > 0 and str_format("Min Rating: %.1f+ Stars", minStar) or "Min Rating: Any")
    c.themeBtn:SetText(self:GetActiveTheme() == "navy" and "Theme: IllusoryBias Navy" or "Theme: Standard WoW")

    local ignCount = 0
    for _ in pairs(self:GetDB().privateIgnore) do
        ignCount = ignCount + 1
    end
    c.ignoreStatus:SetText(str_format("Local Private Ignore List: |cfff5a623%d|r player(s)  |cff8aa2bc(Strictly local -- NEVER broadcast)|r", ignCount))
    if c.bridgeStatus and self.FormatBridgeStatusSummary then
        c.bridgeStatus:SetText("Bridges: " .. self:FormatBridgeStatusSummary())
    end
end

local function CreateCheckbox(parent, x, y, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetText(label)
    cb:SetScript("OnClick", function(self)
        onClick(self:GetChecked() == true)
    end)
    return cb
end

function FP:EnsureMainFrame()
    if self.mainFrame then
        return self.mainFrame
    end

    local f = CreateThemedFrame("Frame", "ForeverPortMainFrame", UIParent)
    f:SetSize(672, 604)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame)
        selfFrame._dragging = true
        FP:SyncSecureActionOverlays()
        selfFrame:StartMoving()
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        selfFrame._dragging = false
        FP:SyncSecureActionOverlays()
    end)
    if UISpecialFrames then
        tbl_insert(UISpecialFrames, "ForeverPortMainFrame")
    end

    -- Header Icon + Title
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", 12, -10)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("|cff00aeffForeverPort|r |cfff5a623Arcane Inn Network|r |cff8aa2bc(v" .. self.VERSION .. ")|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local innStatus = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    innStatus:SetPoint("TOPLEFT", 14, -40)
    f.innStatus = innStatus

    local scrollBadge = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scrollBadge:SetPoint("TOPRIGHT", -36, -40)
    f.scrollBadge = scrollBadge

    -- Primary Tab Bar (5 crisp non-overlapping tabs across 14..656 <= 658px, strict button-fit!)
    local tabNet = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabNet:SetSize(128, 24)
    tabNet:SetPoint("TOPLEFT", 14, -60)
    tabNet:SetText("Live Network")
    tabNet:SetScript("OnClick", function()
        FP.uiState.activeTab = "network"
        FP:RefreshMainUI()
    end)

    local tabOnCall = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabOnCall:SetSize(128, 24)
    tabOnCall:SetPoint("LEFT", tabNet, "RIGHT", 6, 0)
    tabOnCall:SetText("|cff4cff88On-Call Runners|r")
    tabOnCall:SetScript("OnClick", function()
        FP.uiState.activeTab = "oncall"
        FP:RequestOnCallSync(false)
        FP:RefreshMainUI()
    end)

    local tabHost = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabHost:SetSize(128, 24)
    tabHost:SetPoint("LEFT", tabOnCall, "RIGHT", 6, 0)
    tabHost:SetText("Host & Settings")
    tabHost:SetScript("OnClick", function()
        FP.uiState.activeTab = "host"
        FP:RefreshMainUI()
    end)

    local tabStats = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabStats:SetSize(134, 24)
    tabStats:SetPoint("LEFT", tabHost, "RIGHT", 6, 0)
    tabStats:SetText("Top-100 & Graphs")
    tabStats:SetScript("OnClick", function()
        if FP.ToggleStatsUI then
            FP:ToggleStatsUI()
        end
    end)

    local tabGuide = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabGuide:SetSize(100, 24)
    tabGuide:SetPoint("LEFT", tabStats, "RIGHT", 6, 0)
    tabGuide:SetText("|cfff5a623? Guide|r")
    tabGuide:SetScript("OnClick", function()
        FP:ShowWalkthrough(1, true)
    end)
    tabGuide:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00aeffForeverPort|r |cfff5a6235-Step Host, Portal & On-Call Guide|r")
        GameTooltip:AddLine("Open the interactive walkthrough on hosting Official Inns, selling Portals & On-Call Inn Runners (/fp guide).", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    tabGuide:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    -- Default Visible AFK-Free Hosting Notice Banner (visible on both Network & Host tabs!)
    local afkBanner = CreateFrame("Frame", nil, f)
    afkBanner:SetPoint("TOPLEFT", 14, -88)
    afkBanner:SetPoint("TOPRIGHT", -14, -88)
    afkBanner:SetHeight(16)
    local afkBg = afkBanner:CreateTexture(nil, "BACKGROUND")
    afkBg:SetAllPoints(afkBanner)
    afkBg:SetColorTexture(0.00, 0.45, 0.72, 0.18)
    local afkNoticeText = afkBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    afkNoticeText:SetPoint("LEFT", 6, 0)
    afkNoticeText:SetPoint("RIGHT", -6, 0)
    afkNoticeText:SetJustifyH("LEFT")
    afkNoticeText:SetText("|cff00aeff" .. tostring(self.AFK_NOTICE_TEXT) .. "|r")
    f.afkNoticeText = afkNoticeText

    -- ========================================================================
    -- PANEL 1: Live Mage Network Browser
    -- ========================================================================
    local netPanel = CreateThemedFrame("Frame", nil, f)
    netPanel:SetPoint("TOPLEFT", 12, -108)
    netPanel:SetPoint("BOTTOMRIGHT", -12, 48)
    f.netPanel = netPanel

    local searchLbl = netPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    searchLbl:SetPoint("TOPLEFT", 10, -12)
    searchLbl:SetText("Search:")

    local searchBox = CreateFrame("EditBox", nil, netPanel, "InputBoxTemplate")
    searchBox:SetSize(136, 20)
    searchBox:SetPoint("TOPLEFT", 64, -8)
    searchBox:SetAutoFocus(false)
    searchBox:SetScript("OnTextChanged", function(self)
        if not FP.mainFrame or not FP.mainFrame:IsShown() then return end
        local txt = self:GetText() or ""
        if txt == FP.uiState.searchText then return end
        FP.uiState.searchText = txt
        FP.uiState.scrollOffset = 0
        FP:RefreshNetworkRows()
    end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local filters = {
        { id = "ALL",    label = "All",      w = 40 },
        { id = "INN",    label = "Inns",     w = 46 },
        { id = "PORTAL", label = "Portals",  w = 68 },
        { id = "FREE",   label = "Free",     w = 46 },
        { id = "FRIEND", label = "Friend",   w = 62 },
        { id = "STAR4",  label = "4+ Stars", w = 74 },
    }
    local fx = 212
    for _, flt in ipairs(filters) do
        local b = CreateFrame("Button", nil, netPanel, "UIPanelButtonTemplate")
        b:SetSize(flt.w, 20)
        b:SetPoint("TOPLEFT", fx, -8)
        b:SetText(flt.label)
        b:SetScript("OnClick", function()
            FP.uiState.filterMode = flt.id
            FP.uiState.scrollOffset = 0
            FP:RefreshNetworkRows()
        end)
        fx = fx + flt.w + 4
    end

    -- Clickable Sortable Column Headers (ASC <-> DESC with crisp ASCII [^]/[v])
    local hdrY = -32
    f.sortHeaders = {}
    local hdrDefs = {
        { key = "INN",    x = 10,  w = 160, label = "Destination Inn" },
        { key = "HOST",   x = 174, w = 132, label = "Host / Network" },
        { key = "ROLE",   x = 310, w = 92,  label = "Role" },
        { key = "FEE",    x = 406, w = 74,  label = "Listed Rate" },
        { key = "RATING", x = 484, w = 70,  label = "Rating" },
    }
    for _, hd in ipairs(hdrDefs) do
        local hb = CreateFrame("Button", nil, netPanel)
        hb:SetSize(hd.w, 18)
        hb:SetPoint("TOPLEFT", hd.x, hdrY)
        local hl = hb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(hb)
        hl:SetColorTexture(1, 1, 1, 0.12)
        local fs = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 0, 0)
        fs:SetJustifyH("LEFT")
        fs:SetText("|cfff5a623" .. hd.label .. "|r")
        hb:SetScript("OnClick", function()
            FP:ToggleSortColumn(hd.key)
        end)
        tbl_insert(f.sortHeaders, { key = hd.key, label = hd.label, btn = hb, fs = fs })
    end
    local actHdr = netPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    actHdr:SetPoint("TOPLEFT", 568, hdrY - 2)
    actHdr:SetText("|cfff5a623Action|r")

    -- Pooled 10 Browser Rows (Zero per-refresh allocations!)
    f.netRows = {}
    for i = 1, ROW_COUNT do
        local row = CreateFrame("Frame", nil, netPanel)
        row:SetSize(628, 26)
        row:SetPoint("TOPLEFT", 10, -54 - (i - 1) * 29)
        row:EnableMouse(true)

        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(row)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.02)

        local innText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        innText:SetPoint("LEFT", 2, 0)
        innText:SetWidth(160)
        innText:SetJustifyH("LEFT")
        if innText.SetWordWrap then pcall(innText.SetWordWrap, innText, false) end
        row.innText = innText

        local hostText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hostText:SetPoint("LEFT", 164, 0)
        hostText:SetWidth(132)
        hostText:SetJustifyH("LEFT")
        if hostText.SetWordWrap then pcall(hostText.SetWordWrap, hostText, false) end
        row.hostText = hostText

        local roleText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        roleText:SetPoint("LEFT", 300, 0)
        roleText:SetWidth(92)
        roleText:SetJustifyH("LEFT")
        if roleText.SetWordWrap then pcall(roleText.SetWordWrap, roleText, false) end
        row.roleText = roleText

        local feeText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        feeText:SetPoint("LEFT", 396, 0)
        feeText:SetWidth(74)
        feeText:SetJustifyH("LEFT")
        if feeText.SetWordWrap then pcall(feeText.SetWordWrap, feeText, false) end
        row.feeText = feeText

        local rateText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rateText:SetPoint("LEFT", 474, 0)
        rateText:SetWidth(70)
        rateText:SetJustifyH("LEFT")
        if rateText.SetWordWrap then pcall(rateText.SetWordWrap, rateText, false) end
        row.rateText = rateText

        local reqBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        reqBtn:SetSize(68, 20)
        reqBtn:SetPoint("RIGHT", -2, 0)
        reqBtn:SetText("Request")
        reqBtn:SetScript("OnClick", function()
            if row._host then
                if row._host.listingType == "PORTAL" or row._host.role == "PORTAL" then
                    FP:RequestPortal(row._host)
                else
                    FP:RequestPort(row._host)
                end
            end
        end)
        row.reqBtn = reqBtn

        local pinBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        pinBtn:SetSize(40, 20)
        pinBtn:SetPoint("RIGHT", reqBtn, "LEFT", -3, 0)
        pinBtn:SetText("Pin")
        pinBtn:SetScript("OnClick", function()
            if row._host then
                FP:PinLocation(row._host.mapID, row._host.x100, row._host.y100, row._host.name .. " (" .. tostring(row._host.zoneLabel or "Portal Seller") .. ")")
            end
        end)
        pinBtn:Hide()
        row.pinBtn = pinBtn

        row:SetScript("OnEnter", function(selfRow)
            if not GameTooltip or not selfRow._host then return end
            local h = selfRow._host
            local srcName = (FP.SOURCE_LABELS and FP.SOURCE_LABELS[h.source or "FP"]) or tostring(h.source or "ForeverPort")
            if h.alsoOnLSSN then
                srcName = srcName .. " + Shared Scroll Network"
            end
            GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
            GameTooltip:AddLine(ColorByClass(FP:GetDisplayName(h), h.classFile) .. FP:FormatSourceBadge(h))
            GameTooltip:AddLine("Destination: |cff00aeff" .. tostring(h.innName or h.innID or "Official Inn") .. "|r", 0.9, 0.95, 1.0)
            if h.zoneLabel and h.zoneLabel ~= "" then
                GameTooltip:AddLine("Location: " .. tostring(h.zoneLabel), 0.82, 0.90, 1.0)
            end
            GameTooltip:AddLine("Network: |cfff5a623" .. srcName .. "|r", 0.9, 0.95, 1.0)
            GameTooltip:AddLine("Listed Rate: " .. FP:FormatFeeLabel(h.feeMode, h.feeCopper, h.isAfkFree), 0.9, 0.95, 1.0)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        row:Hide()
        f.netRows[i] = row
    end

    local emptyText = netPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER", netPanel, "CENTER", 0, -4)
    emptyText:SetWidth(560)
    emptyText:SetJustifyH("CENTER")
    f.emptyText = emptyText

    -- Mousewheel + Prev/Next Pager + Live Multi-Network Status Strip
    netPanel:EnableMouseWheel(true)
    netPanel:SetScript("OnMouseWheel", function(_, delta)
        FP.uiState.scrollOffset = FP.uiState.scrollOffset - delta
        FP:RefreshNetworkRows()
    end)

    local bridgeNetLine = netPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bridgeNetLine:SetPoint("BOTTOMLEFT", 10, 28)
    bridgeNetLine:SetPoint("BOTTOMRIGHT", -10, 28)
    bridgeNetLine:SetJustifyH("LEFT")
    if bridgeNetLine.SetWordWrap then pcall(bridgeNetLine.SetWordWrap, bridgeNetLine, false) end
    f.bridgeNetLine = bridgeNetLine

    local scrollLabel = netPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    scrollLabel:SetPoint("BOTTOMLEFT", 10, 8)
    f.scrollLabel = scrollLabel

    local nextBtn = CreateFrame("Button", nil, netPanel, "UIPanelButtonTemplate")
    nextBtn:SetSize(62, 20)
    nextBtn:SetPoint("BOTTOMRIGHT", -10, 5)
    nextBtn:SetText("Next >")
    nextBtn:SetScript("OnClick", function()
        FP.uiState.scrollOffset = FP.uiState.scrollOffset + ROW_COUNT
        FP:RefreshNetworkRows()
    end)
    f.nextBtn = nextBtn

    local prevBtn = CreateFrame("Button", nil, netPanel, "UIPanelButtonTemplate")
    prevBtn:SetSize(62, 20)
    prevBtn:SetPoint("RIGHT", nextBtn, "LEFT", -6, 0)
    prevBtn:SetText("< Prev")
    prevBtn:SetScript("OnClick", function()
        FP.uiState.scrollOffset = FP.uiState.scrollOffset - ROW_COUNT
        FP:RefreshNetworkRows()
    end)
    f.prevBtn = prevBtn

    -- ========================================================================
    -- PANEL 2: Host Controls & Settings
    -- ========================================================================
    local hostPanel = CreateThemedFrame("Frame", nil, f)
    hostPanel:SetPoint("TOPLEFT", 12, -108)
    hostPanel:SetPoint("BOTTOMRIGHT", -12, 48)
    hostPanel:Hide()
    f.hostPanel = hostPanel

    local c = {}
    f.hostControls = c

    local hostToggleBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    hostToggleBtn:SetSize(152, 26)
    hostToggleBtn:SetPoint("TOPLEFT", 10, -12)
    hostToggleBtn:SetScript("OnClick", function()
        FP:ToggleHosting()
        FP:RefreshMainUI()
    end)
    c.hostToggleBtn = hostToggleBtn

    local portalToggleBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    portalToggleBtn:SetSize(148, 26)
    portalToggleBtn:SetPoint("LEFT", hostToggleBtn, "RIGHT", 8, 0)
    portalToggleBtn:SetText("|cffc084fcSell City Portals|r")
    portalToggleBtn:SetScript("OnClick", function()
        FP:TogglePortalSelling()
        FP:RefreshMainUI()
    end)
    c.portalToggleBtn = portalToggleBtn

    local roleArcane = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    roleArcane:SetSize(148, 24)
    roleArcane:SetPoint("LEFT", portalToggleBtn, "RIGHT", 8, 0)
    roleArcane:SetText("Arcane Host (Mage)")
    roleArcane:SetScript("OnClick", function()
        FP:GetSettings().role = "ARCANE"
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshMainUI()
    end)

    local roleFriend = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    roleFriend:SetSize(158, 24)
    roleFriend:SetPoint("LEFT", roleArcane, "RIGHT", 8, 0)
    roleFriend:SetText("Friend (Any Class)")
    roleFriend:SetScript("OnClick", function()
        FP:GetSettings().role = "FRIEND"
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshMainUI()
    end)

    local roleStatus = hostPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    roleStatus:SetPoint("TOPLEFT", 14, -46)
    c.roleStatus = roleStatus

    -- Rate Mode Picker (Strictly In-Game Gold / Silver Only)
    local rateFree = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    rateFree:SetSize(64, 22)
    rateFree:SetPoint("TOPLEFT", 12, -68)
    rateFree:SetText("Free")
    rateFree:SetScript("OnClick", function()
        local s = FP:GetSettings()
        s.feeMode = "FREE"
        s.feeCopper = 0
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshMainUI()
    end)

    local rateTip = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    rateTip:SetSize(112, 22)
    rateTip:SetPoint("LEFT", rateFree, "RIGHT", 8, 0)
    rateTip:SetText("Suggested Tip")
    rateTip:SetScript("OnClick", function()
        local s = FP:GetSettings()
        s.feeMode = "TIP"
        if (s.feeCopper or 0) <= 0 then s.feeCopper = 5000 end
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshMainUI()
    end)

    local rateFixed = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    rateFixed:SetSize(92, 22)
    rateFixed:SetPoint("LEFT", rateTip, "RIGHT", 8, 0)
    rateFixed:SetText("Listed Fee")
    rateFixed:SetScript("OnClick", function()
        local s = FP:GetSettings()
        s.feeMode = "FIXED"
        if (s.feeCopper or 0) <= 0 then s.feeCopper = 10000 end
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshMainUI()
    end)

    local goldEdit = CreateFrame("EditBox", nil, hostPanel, "InputBoxTemplate")
    goldEdit:SetSize(42, 20)
    goldEdit:SetPoint("LEFT", rateFixed, "RIGHT", 14, 0)
    goldEdit:SetNumeric(true)
    goldEdit:SetMaxLetters(4)
    goldEdit:SetAutoFocus(false)
    c.goldEdit = goldEdit

    local gLbl = hostPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    gLbl:SetPoint("LEFT", goldEdit, "RIGHT", 4, 0)
    gLbl:SetText("|cffffd100g|r")

    local silverEdit = CreateFrame("EditBox", nil, hostPanel, "InputBoxTemplate")
    silverEdit:SetSize(34, 20)
    silverEdit:SetPoint("LEFT", gLbl, "RIGHT", 10, 0)
    silverEdit:SetNumeric(true)
    silverEdit:SetMaxLetters(2)
    silverEdit:SetAutoFocus(false)
    c.silverEdit = silverEdit

    local sLbl = hostPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sLbl:SetPoint("LEFT", silverEdit, "RIGHT", 4, 0)
    sLbl:SetText("|cffc7c7cfs|r")

    local applyRateBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    applyRateBtn:SetSize(92, 22)
    applyRateBtn:SetPoint("LEFT", sLbl, "RIGHT", 10, 0)
    applyRateBtn:SetText("Apply Rate")
    applyRateBtn:SetScript("OnClick", function()
        local s = FP:GetSettings()
        local g = math_max(0, math_floor(tonumber(goldEdit:GetText()) or 0))
        local sv = math_min(99, math_max(0, math_floor(tonumber(silverEdit:GetText()) or 0)))
        s.feeCopper = g * 10000 + sv * 100
        if s.feeCopper == 0 then
            s.feeMode = "FREE"
        elseif s.feeMode == "FREE" then
            s.feeMode = "TIP"
        end
        goldEdit:ClearFocus()
        silverEdit:ClearFocus()
        if FP.hostingActive then FP:SendHostBeacon() end
        if FP.portalSellerActive then
            s.portalFeeMode = s.feeMode
            s.portalFeeCopper = s.feeCopper
            FP:SendPortalSellerBeacon()
        end
        FP:RefreshMainUI()
    end)

    local rateStatus = hostPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rateStatus:SetPoint("TOPLEFT", 14, -98)
    c.rateStatus = rateStatus

    -- Checkboxes (2 clean non-overlapping columns, >= 60px clearance, strict 26px pitch!)
    c.cbAutoAccept = CreateCheckbox(hostPanel, 10, -118, "Auto-Accept Verified Inn Requests (Official Inn)", function(v)
        FP:GetSettings().autoAcceptInInn = v
        if FP.hostingActive then
            FP:SendHostBeacon()
            FP:SyncOutboundBridgeHosting(false)
        end
    end)
    c.cbExtraBridges = CreateCheckbox(hostPanel, 356, -118, "Extra Bridges (MageLink / Portaxi / Taxi)", function(v)
        FP:GetSettings().extraBridgesInterop = v
        FP:SyncNetworkBridges(true)
        FP:RefreshMainUI()
    end)
    c.cbExtraBridges:SetScript("OnEnter", function(selfCb)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfCb, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Cross-Addon Extra Bridges (Default ON)")
        GameTooltip:AddLine("Connects MageLink (0 slots), Portaxi (PortaxiNet), PortalTaxi & Liminal Passage automatically whenever >= 2 free chat slots remain.", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    c.cbExtraBridges:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    c.cbAutoHost = CreateCheckbox(hostPanel, 10, -144, "Auto-Enable Hosting on Official Inn Entry", function(v)
        FP:GetSettings().autoHostInInn = v
        if v then FP:UpdateCurrentInn(false) end
    end)
    c.cbPortalAutoAccept = CreateCheckbox(hostPanel, 356, -144, "Auto-Accept Portal Buyer Invites", function(v)
        FP:GetSettings().portalAutoAccept = v
        if FP.portalSellerActive then FP:SendPortalSellerBeacon() end
    end)

    c.cbAllowNew = CreateCheckbox(hostPanel, 10, -170, "Allow New Riders (0 Stars) With Min-Star Filter", function(v)
        FP:GetSettings().allowNewRiders = v
    end)
    c.cbAutoSummon = CreateCheckbox(hostPanel, 356, -170, "Auto-Confirm Own Scroll Summon", function(v)
        FP:GetSettings().autoConfirmScrollSummon = v
    end)
    c.cbAutoSummon:SetScript("OnEnter", function(selfCb)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfCb, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Auto-Confirm Verified Scroll of Liminal Passage Summon")
        GameTooltip:AddLine("Automatically accepts CONFIRM_SUMMON from your active ForeverPort host and hides Blizzard's blank leftover ghost dialog on arrival.", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    c.cbAutoSummon:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    c.cbLSSN = CreateCheckbox(hostPanel, 10, -196, "Shared Scroll Network (LSSN / Innlight / Magetunnel)", function(v)
        FP:GetSettings().libSharedInterop = v
        FP:SyncNetworkBridges(true)
        FP:RefreshMainUI()
    end)
    c.cbLSSN:SetScript("OnEnter", function(selfCb)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfCb, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Two-Way Shared Scroll Network (LibSharedScrollsNetwork-3.0)")
        GameTooltip:AddLine("Shares resting hosts & passage requests two-way across ForeverPort, LiminalNetwork, Magetunnel UI, Innlight, Liminal Link & PortalRoulette in 1 shared slot.", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    c.cbLSSN:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    c.cbShowBeacon = CreateCheckbox(hostPanel, 356, -196, "Show On-Screen Host Beacon Pill", function(v)
        FP:GetSettings().showHostBeacon = v
        FP:RefreshHostBeaconPill()
    end)
    c.cbAutoThank = CreateCheckbox(hostPanel, 10, -222, "Auto-Thank & Leave on Free Rides", function(v)
        FP:GetSettings().autoThankLeave = v
    end)
    c.cbSeparateIcon = CreateCheckbox(hostPanel, 356, -222, "Keep Separate Minimap Icon", function(v)
        local db = FP:GetDB()
        db.settings.separateMinimapIcon = v
        db.separateMinimapIcon = v
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
    end)
    c.cbLFGTab = CreateCheckbox(hostPanel, 10, -248, "Group Finder Side Tab & Embed", function(v)
        FP:GetSettings().showGroupFinderTab = v
        FP:RefreshGroupFinderTab()
    end)
    c.cbAfkFreePorts = CreateCheckbox(hostPanel, 356, -248, "AFK While Hosting = Free Ports", function(v)
        FP:GetSettings().afkFreePorts = v
        FP:SyncAfkHostingState(false)
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshMainUI()
        FP:RefreshHostBeaconPill()
    end)
    c.cbAfkFreePorts:SetScript("OnEnter", function(selfCb)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfCb, "ANCHOR_RIGHT")
        GameTooltip:AddLine("AFK-Free Hosting & Telemetry (Default ON)")
        GameTooltip:AddLine(tostring(FP.AFK_NOTICE_TEXT), 0.85, 0.92, 1.0, true)
        GameTooltip:AddLine("Your normal fee/tip is restored automatically when you return from AFK.", 0.7, 0.95, 0.75, true)
        GameTooltip:Show()
    end)
    c.cbAfkFreePorts:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    c.cbShowSecondName = CreateCheckbox(hostPanel, 10, -274, "Show Full / 2nd Name (when allowed)", function(v)
        FP:GetSettings().showSecondName = v
        if FP.hostingActive then FP:SendHostBeacon() end
        if FP.portalSellerActive then FP:SendPortalSellerBeacon() end
        FP:RefreshMainUI()
        FP:RefreshLFGEmbedPanel()
    end)
    c.cbShowSecondName:SetScript("OnEnter", function(selfCb)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfCb, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Show Full / 2nd Name Preference")
        GameTooltip:AddLine("Default OFF: displays single character names only. When ON, shows full/second names for yourself and hosts who opt in.", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    c.cbShowSecondName:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    c.cbOnCallOptIn = CreateCheckbox(hostPanel, 356, -274, "Opt-In: On-Call Inn Runner", function(v)
        FP:SetOnCallOptIn(v, false)
        FP:RefreshMainUI()
    end)
    c.cbOnCallOptIn:SetScript("OnEnter", function(selfCb)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfCb, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Opt-In: On-Call Inn Runner (Default OFF)")
        GameTooltip:AddLine("List yourself in ForeverPort's searchable On-Call Runners tab so travelers can politely whisper you to travel to an Inn for a Scroll of Liminal Passage port.", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    c.cbOnCallOptIn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    c.cbPromptOnInn = CreateCheckbox(hostPanel, 10, -300, "Prompt to Host on Inn / Capital Entry", function(v)
        FP:GetSettings().promptHostOnInnEnter = v
        if not v then
            FP:HideHostPromptToast()
        end
    end)
    c.cbPromptOnInn:SetScript("OnEnter", function(selfCb)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfCb, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Inn / Capital Entry Host Prompt (Default ON)")
        GameTooltip:AddLine("Prompts you to start Inn hosting whenever you enter an Official Inn or Capital City while not hosting (never triggers on flight paths; 15m per-inn debounce).", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    c.cbPromptOnInn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- ========================================================================
    -- PANEL 3: FU-106 Searchable Opt-In "On-Call Inn Runners" Database
    -- ========================================================================
    local onCallPanel = CreateThemedFrame("Frame", nil, f)
    onCallPanel:SetPoint("TOPLEFT", 12, -108)
    onCallPanel:SetPoint("BOTTOMRIGHT", -12, 48)
    onCallPanel:Hide()
    f.onCallPanel = onCallPanel

    local oc = {}
    f.onCallControls = oc

    -- Row 1 (y=-8): Opt-In Toggle | Coverage Cycler | Fee g/s | Save | Refresh
    oc.cbOptIn = CreateCheckbox(onCallPanel, 8, -7, "Opt-In On-Call", function(v)
        FP:SetOnCallOptIn(v, false)
        FP:RefreshOnCallPanel()
    end)

    local covBtn = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    covBtn:SetSize(142, 22)
    covBtn:SetPoint("TOPLEFT", 150, -8)
    covBtn:SetText("Area: All Inns")
    covBtn:SetScript("OnClick", function()
        local s = FP:GetSettings()
        local order = FP.ONCALL_COVERAGE_ORDER
        local nextIdx = 1
        for i = 1, #order do
            if order[i] == s.onCallCoverage then
                nextIdx = (i % #order) + 1
                break
            end
        end
        s.onCallCoverage = order[nextIdx]
        if s.onCallOptIn then FP:BroadcastOnCallState(true) end
        FP:RefreshOnCallPanel()
    end)
    oc.covBtn = covBtn

    local feeLbl = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    feeLbl:SetPoint("TOPLEFT", 298, -12)
    feeLbl:SetText("Fee:")

    local feeGoldEdit = CreateFrame("EditBox", nil, onCallPanel, "InputBoxTemplate")
    feeGoldEdit:SetSize(30, 18)
    feeGoldEdit:SetPoint("TOPLEFT", 328, -9)
    feeGoldEdit:SetNumeric(true)
    feeGoldEdit:SetMaxLetters(3)
    feeGoldEdit:SetAutoFocus(false)
    feeGoldEdit:SetScript("OnEscapePressed", function(selfB) selfB:ClearFocus() end)
    oc.feeGoldEdit = feeGoldEdit

    local ocGLbl = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ocGLbl:SetPoint("LEFT", feeGoldEdit, "RIGHT", 3, 0)
    ocGLbl:SetText("|cffffd100g|r")

    local feeSilvEdit = CreateFrame("EditBox", nil, onCallPanel, "InputBoxTemplate")
    feeSilvEdit:SetSize(26, 18)
    feeSilvEdit:SetPoint("LEFT", ocGLbl, "RIGHT", 8, 0)
    feeSilvEdit:SetNumeric(true)
    feeSilvEdit:SetMaxLetters(2)
    feeSilvEdit:SetAutoFocus(false)
    feeSilvEdit:SetScript("OnEscapePressed", function(selfB) selfB:ClearFocus() end)
    oc.feeSilvEdit = feeSilvEdit

    local ocSLbl = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ocSLbl:SetPoint("LEFT", feeSilvEdit, "RIGHT", 3, 0)
    ocSLbl:SetText("|cffc7c7cfs|r")

    local saveProfBtn = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    saveProfBtn:SetSize(96, 22)
    saveProfBtn:SetPoint("TOPLEFT", 428, -8)
    saveProfBtn:SetText("Save Profile")
    saveProfBtn:SetScript("OnClick", function()
        local s = FP:GetSettings()
        local g = math_max(0, math_floor(tonumber(feeGoldEdit:GetText()) or 0))
        local sv = math_min(99, math_max(0, math_floor(tonumber(feeSilvEdit:GetText()) or 0)))
        s.onCallFeeCopper = g * 10000 + sv * 100
        s.onCallCustomInns = oc.customEdit:GetText() or ""
        s.onCallNote = oc.noteEdit:GetText() or ""
        feeGoldEdit:ClearFocus()
        feeSilvEdit:ClearFocus()
        oc.customEdit:ClearFocus()
        oc.noteEdit:ClearFocus()
        if s.onCallOptIn then
            FP:BroadcastOnCallState(true)
            FP:Print("On-Call Runner profile saved & synced to faction channel.")
        else
            FP:Print("On-Call Runner profile saved locally (check |cff4cff88Opt-In On-Call|r to publish).")
        end
        FP:RefreshOnCallPanel()
    end)

    local syncBtn = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    syncBtn:SetSize(108, 22)
    syncBtn:SetPoint("TOPLEFT", 530, -8)
    syncBtn:SetText("Refresh Roster")
    syncBtn:SetScript("OnClick", function()
        FP:RequestOnCallSync(true)
        FP:RefreshOnCallPanel()
    end)

    -- Row 2 (y=-35): Custom Inns | Short Note | Auto Hearthstone Readout
    local customLbl = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    customLbl:SetPoint("TOPLEFT", 10, -39)
    customLbl:SetText("Inns:")

    local customEdit = CreateFrame("EditBox", nil, onCallPanel, "InputBoxTemplate")
    customEdit:SetSize(164, 18)
    customEdit:SetPoint("TOPLEFT", 46, -36)
    customEdit:SetMaxLetters(48)
    customEdit:SetAutoFocus(false)
    customEdit:SetScript("OnEscapePressed", function(selfB) selfB:ClearFocus() end)
    oc.customEdit = customEdit

    local noteLbl = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    noteLbl:SetPoint("TOPLEFT", 218, -39)
    noteLbl:SetText("Note:")

    local noteEdit = CreateFrame("EditBox", nil, onCallPanel, "InputBoxTemplate")
    noteEdit:SetSize(172, 18)
    noteEdit:SetPoint("TOPLEFT", 254, -36)
    noteEdit:SetMaxLetters(40)
    noteEdit:SetAutoFocus(false)
    noteEdit:SetScript("OnEscapePressed", function(selfB) selfB:ClearFocus() end)
    oc.noteEdit = noteEdit

    local hearthLbl = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hearthLbl:SetPoint("TOPLEFT", 434, -39)
    hearthLbl:SetWidth(204)
    hearthLbl:SetJustifyH("LEFT")
    if hearthLbl.SetWordWrap then pcall(hearthLbl.SetWordWrap, hearthLbl, false) end
    oc.hearthLbl = hearthLbl

    -- Row 3 (y=-62): Instant Search | 3 Quick Filters | Target Inn Picker Dropdown
    local ocSearchLbl = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ocSearchLbl:SetPoint("TOPLEFT", 10, -66)
    ocSearchLbl:SetText("Search:")

    local ocSearchBox = CreateFrame("EditBox", nil, onCallPanel, "InputBoxTemplate")
    ocSearchBox:SetSize(124, 18)
    ocSearchBox:SetPoint("TOPLEFT", 58, -63)
    ocSearchBox:SetAutoFocus(false)
    ocSearchBox:SetScript("OnTextChanged", function(selfB)
        if not FP.mainFrame or not FP.mainFrame:IsShown() then return end
        local txt = selfB:GetText() or ""
        if txt == FP.uiState.onCallSearch then return end
        FP.uiState.onCallSearch = txt
        FP.uiState.onCallScroll = 0
        FP:RefreshOnCallPanel()
    end)
    ocSearchBox:SetScript("OnEscapePressed", function(selfB) selfB:ClearFocus() end)

    local fltOnline = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    fltOnline:SetSize(68, 20)
    fltOnline:SetPoint("TOPLEFT", 188, -62)
    fltOnline:SetText("Online")
    fltOnline:SetScript("OnClick", function()
        FP.uiState.onCallOnlineOnly = not FP.uiState.onCallOnlineOnly
        FP.uiState.onCallScroll = 0
        FP:RefreshOnCallPanel()
    end)
    oc.fltOnline = fltOnline

    local fltFree = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    fltFree:SetSize(68, 20)
    fltFree:SetPoint("TOPLEFT", 260, -62)
    fltFree:SetText("Free/Tip")
    fltFree:SetScript("OnClick", function()
        FP.uiState.onCallFreeOnly = not FP.uiState.onCallFreeOnly
        FP.uiState.onCallScroll = 0
        FP:RefreshOnCallPanel()
    end)
    oc.fltFree = fltFree

    local fltStar4 = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    fltStar4:SetSize(62, 20)
    fltStar4:SetPoint("TOPLEFT", 332, -62)
    fltStar4:SetText("4+ Stars")
    fltStar4:SetScript("OnClick", function()
        FP.uiState.onCallStar4Only = not FP.uiState.onCallStar4Only
        FP.uiState.onCallScroll = 0
        FP:RefreshOnCallPanel()
    end)
    oc.fltStar4 = fltStar4

    local targetInnBtn = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    targetInnBtn:SetSize(238, 20)
    targetInnBtn:SetPoint("TOPLEFT", 400, -62)
    targetInnBtn:SetText("Target: Pick Inn...")
    targetInnBtn:SetScript("OnClick", function(selfBtn)
        FP:ToggleInnPickerMenu(selfBtn)
    end)
    oc.targetInnBtn = targetInnBtn

    -- Row 4 (y=-88): Clickable Sortable Column Headers
    f.onCallSortHeaders = {}
    local ocHdrDefs = {
        { key = "RUNNER", x = 10,  w = 114, label = "Runner" },
        { key = "STATUS", x = 128, w = 128, label = "Status / Zone" },
        { key = "INNS",   x = 260, w = 160, label = "Hearth & Inns" },
        { key = "FEE",    x = 424, w = 72,  label = "Fee" },
        { key = "RATING", x = 500, w = 68,  label = "Rating" },
    }
    for _, hd in ipairs(ocHdrDefs) do
        local hb = CreateFrame("Button", nil, onCallPanel)
        hb:SetSize(hd.w, 18)
        hb:SetPoint("TOPLEFT", hd.x, -88)
        local hl = hb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(hb)
        hl:SetColorTexture(1, 1, 1, 0.12)
        local fs = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 0, 0)
        fs:SetJustifyH("LEFT")
        fs:SetText("|cfff5a623" .. hd.label .. "|r")
        hb:SetScript("OnClick", function()
            FP:ToggleOnCallSortColumn(hd.key)
        end)
        tbl_insert(f.onCallSortHeaders, { key = hd.key, label = hd.label, btn = hb, fs = fs })
    end
    local ocActHdr = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ocActHdr:SetPoint("TOPLEFT", 574, -90)
    ocActHdr:SetText("|cfff5a623Action|r")

    -- Pooled 9 On-Call Runner Rows (y = -110..-368, zero overlap with pager at BOTTOM 8..30)
    f.onCallRows = {}
    for i = 1, ONCALL_ROW_COUNT do
        local row = CreateFrame("Frame", nil, onCallPanel)
        row:SetSize(628, 26)
        row:SetPoint("TOPLEFT", 10, -110 - (i - 1) * 29)
        row:EnableMouse(true)

        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(row)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.02)

        local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameText:SetPoint("LEFT", 2, 0)
        nameText:SetWidth(114)
        nameText:SetJustifyH("LEFT")
        if nameText.SetWordWrap then pcall(nameText.SetWordWrap, nameText, false) end
        row.nameText = nameText

        local statusText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusText:SetPoint("LEFT", 118, 0)
        statusText:SetWidth(128)
        statusText:SetJustifyH("LEFT")
        if statusText.SetWordWrap then pcall(statusText.SetWordWrap, statusText, false) end
        row.statusText = statusText

        local innsText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        innsText:SetPoint("LEFT", 250, 0)
        innsText:SetWidth(160)
        innsText:SetJustifyH("LEFT")
        if innsText.SetWordWrap then pcall(innsText.SetWordWrap, innsText, false) end
        row.innsText = innsText

        local feeText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        feeText:SetPoint("LEFT", 414, 0)
        feeText:SetWidth(72)
        feeText:SetJustifyH("LEFT")
        row.feeText = feeText

        local rateText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rateText:SetPoint("LEFT", 490, 0)
        rateText:SetWidth(68)
        rateText:SetJustifyH("LEFT")
        row.rateText = rateText

        local msgBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        msgBtn:SetSize(64, 20)
        msgBtn:SetPoint("RIGHT", -2, 0)
        msgBtn:SetText("Message")
        msgBtn:SetScript("OnClick", function()
            if row._runner then
                FP:SendOnCallWhisper(row._runner, FP.uiState.onCallTargetInn, row._runner.feeCopper)
            end
        end)
        row.msgBtn = msgBtn

        row:SetScript("OnEnter", function(selfRow)
            if not GameTooltip or not selfRow._runner then return end
            local r = selfRow._runner
            GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
            GameTooltip:AddLine(ColorByClass(FP:GetDisplayName(r), r.classFile))
            GameTooltip:AddLine("Status: " .. (r.isOnline and (r.status == "BUSY" and "Busy" or "Online & Available") or ("Seen " .. FP:FormatOnCallSeenAgo(r.seenAgoSecs))), 0.85, 0.92, 1.0)
            GameTooltip:AddLine("Current Zone: " .. tostring(r.zone or "Azeroth"), 0.85, 0.92, 1.0)
            GameTooltip:AddLine("Hearthstone: " .. tostring(r.hearth or "Unknown"), 0.55, 0.85, 1.0)
            GameTooltip:AddLine("Coverage: " .. FP:FormatOnCallCoverage(r.coverage, r.customInns), 0.96, 0.78, 0.35, true)
            if r.note and r.note ~= "" then
                GameTooltip:AddLine("Note: " .. tostring(r.note), 0.70, 0.95, 0.75, true)
            end
            GameTooltip:AddLine(str_format("Completed Ports: %d  |  Rating: %s", tonumber(r.runs) or 0, FP:FormatRating(r.starSum, r.starCount)), 0.85, 0.92, 1.0)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        row:Hide()
        f.onCallRows[i] = row
    end

    local ocEmptyLbl = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ocEmptyLbl:SetPoint("CENTER", onCallPanel, "CENTER", 0, -40)
    ocEmptyLbl:SetWidth(520)
    ocEmptyLbl:SetJustifyH("CENTER")
    oc.emptyLbl = ocEmptyLbl

    local ocScrollLabel = onCallPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ocScrollLabel:SetPoint("BOTTOMLEFT", 12, 12)
    oc.scrollLabel = ocScrollLabel

    local ocNextBtn = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    ocNextBtn:SetSize(64, 20)
    ocNextBtn:SetPoint("BOTTOMRIGHT", -10, 8)
    ocNextBtn:SetText("Next >")
    ocNextBtn:SetScript("OnClick", function()
        FP.uiState.onCallScroll = FP.uiState.onCallScroll + ONCALL_ROW_COUNT
        FP:RefreshOnCallPanel()
    end)
    oc.nextBtn = ocNextBtn

    local ocPrevBtn = CreateFrame("Button", nil, onCallPanel, "UIPanelButtonTemplate")
    ocPrevBtn:SetSize(64, 20)
    ocPrevBtn:SetPoint("RIGHT", ocNextBtn, "LEFT", -6, 0)
    ocPrevBtn:SetText("< Prev")
    ocPrevBtn:SetScript("OnClick", function()
        FP.uiState.onCallScroll = FP.uiState.onCallScroll - ONCALL_ROW_COUNT
        FP:RefreshOnCallPanel()
    end)
    oc.prevBtn = ocPrevBtn

    onCallPanel:EnableMouseWheel(true)
    onCallPanel:SetScript("OnMouseWheel", function(_, delta)
        FP.uiState.onCallScroll = FP.uiState.onCallScroll - delta
        FP:RefreshOnCallPanel()
    end)

    -- Min-Star Cycler, Dual Theme Toggle & Bridge Sync (strict >= 8px gap below checkboxes)
    local minStarBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    minStarBtn:SetSize(200, 24)
    minStarBtn:SetPoint("TOPLEFT", 12, -332)
    minStarBtn:SetScript("OnClick", function()
        local s = FP:GetSettings()
        local cur = tonumber(s.minTravelerRating) or 0
        if cur < 3.5 then
            s.minTravelerRating = 3.5
        elseif cur < 4.0 then
            s.minTravelerRating = 4.0
        elseif cur < 4.5 then
            s.minTravelerRating = 4.5
        else
            s.minTravelerRating = 0
        end
        FP:RefreshHostSettingsPanel()
    end)
    c.minStarBtn = minStarBtn

    local themeBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    themeBtn:SetSize(244, 24)
    themeBtn:SetPoint("LEFT", minStarBtn, "RIGHT", 10, 0)
    themeBtn:SetScript("OnClick", function()
        local s = FP:GetSettings()
        s.theme = (s.theme == "wow") and "navy" or "wow"
        FP:RefreshMainUI()
        if FP.RefreshStatsUI then FP:RefreshStatsUI() end
        if FP.walkthroughFrame and FP.walkthroughFrame:IsShown() then
            FP:RefreshWalkthroughStep()
        end
    end)
    c.themeBtn = themeBtn

    local syncBridgesBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    syncBridgesBtn:SetSize(160, 24)
    syncBridgesBtn:SetPoint("LEFT", themeBtn, "RIGHT", 10, 0)
    syncBridgesBtn:SetText("Sync All Bridges")
    syncBridgesBtn:SetScript("OnClick", function()
        FP:SyncNetworkBridges(true)
        FP:RefreshMainUI()
        FP:Print("Synced cross-addon bridges: " .. FP:FormatBridgeStatusSummary())
    end)
    c.syncBridgesBtn = syncBridgesBtn

    -- Local Private Ignore Manager (strict TOPLEFT anchoring >= 10px below Min-Star/Theme!)
    local ignBox = CreateFrame("EditBox", nil, hostPanel, "InputBoxTemplate")
    ignBox:SetSize(160, 20)
    ignBox:SetPoint("TOPLEFT", 16, -366)
    ignBox:SetAutoFocus(false)
    ignBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local addIgnBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    addIgnBtn:SetSize(96, 22)
    addIgnBtn:SetPoint("LEFT", ignBox, "RIGHT", 10, 0)
    addIgnBtn:SetText("Add Ignore")
    addIgnBtn:SetScript("OnClick", function()
        FP:AddPrivateIgnore(ignBox:GetText())
        ignBox:SetText("")
        ignBox:ClearFocus()
        FP:RefreshHostSettingsPanel()
    end)

    local remIgnBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    remIgnBtn:SetSize(92, 22)
    remIgnBtn:SetPoint("LEFT", addIgnBtn, "RIGHT", 10, 0)
    remIgnBtn:SetText("Remove")
    remIgnBtn:SetScript("OnClick", function()
        FP:RemovePrivateIgnore(ignBox:GetText())
        ignBox:SetText("")
        ignBox:ClearFocus()
        FP:RefreshHostSettingsPanel()
    end)

    local guideBtn = CreateFrame("Button", nil, hostPanel, "UIPanelButtonTemplate")
    guideBtn:SetSize(200, 22)
    guideBtn:SetPoint("TOPLEFT", 436, -366)
    guideBtn:SetText("|cfff5a623How to Host / Sell Guide|r")
    guideBtn:SetScript("OnClick", function()
        FP:ShowWalkthrough(1, true)
    end)

    local ignoreStatus = hostPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ignoreStatus:SetPoint("TOPLEFT", 14, -396)
    c.ignoreStatus = ignoreStatus

    local bridgeStatus = hostPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bridgeStatus:SetPoint("TOPLEFT", 14, -418)
    bridgeStatus:SetPoint("RIGHT", -14, 0)
    bridgeStatus:SetJustifyH("LEFT")
    if bridgeStatus.SetWordWrap then pcall(bridgeStatus.SetWordWrap, bridgeStatus, false) end
    c.bridgeStatus = bridgeStatus

    -- ========================================================================
    -- Footer Action Bar (ERR-100: Plain Slot Button; Secure Overlay on UIParent!)
    -- ========================================================================
    local castScrollSlotBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    castScrollSlotBtn:SetSize(168, 26)
    castScrollSlotBtn:SetPoint("BOTTOMLEFT", 14, 12)
    castScrollSlotBtn:SetText("Cast Scroll (0)")
    f.castScrollSlotBtn = castScrollSlotBtn

    local hopFooter = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hopFooter:SetPoint("LEFT", castScrollSlotBtn, "RIGHT", 12, 0)
    hopFooter:SetPoint("RIGHT", -16, 0)
    hopFooter:SetJustifyH("LEFT")
    f.hopFooter = hopFooter

    if f.HookScript then
        f:HookScript("OnShow", function() FP:SyncSecureActionOverlays() end)
        f:HookScript("OnHide", function() FP:SyncSecureActionOverlays() end)
    end

    f:Hide()
    self.mainFrame = f
    return f
end

function FP:ToggleMainUI(tab)
    local f = self:EnsureMainFrame()
    if tab then
        self.uiState.activeTab = tab
    end
    if f:IsShown() and not tab then
        f:Hide()
        return
    end
    self:UpdateCurrentInn(true)
    self:RefreshScrollInfo()
    f:Show()
    if f.Raise then f:Raise() end
    self:RefreshMainUI()
    self:MaybeShowFirstTimeWalkthrough()
end

-- ============================================================================
-- 5-Step Interactive Host, Portal & On-Call Guide Wizard (HIGH Strata)
-- ============================================================================

local WALKTHROUGH_TOTAL_STEPS = 5
local WALKTHROUGH_TITLES = {
    "Welcome & Pick Your Role",
    "How to Host an Official Inn",
    "How to Sell Mage City Portals",
    "On-Call Inn Runners (Opt-In DB)",
    "Safety, AFK Stats & Ready to Roll",
}

local function CloseWalkthroughFrame(f, markSeenIfChecked)
    if not f then return end
    if markSeenIfChecked and f.cbDontShow and f.cbDontShow:GetChecked() == true then
        FP:GetSettings().walkthroughSeen = true
    end
    f:Hide()
end

function FP:EnsureWalkthroughFrame()
    if self.walkthroughFrame then
        return self.walkthroughFrame
    end

    local f = CreateThemedFrame("Frame", "ForeverPortWalkthroughFrame", UIParent)
    f:SetSize(540, 386)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    if UISpecialFrames then
        tbl_insert(UISpecialFrames, "ForeverPortWalkthroughFrame")
    end

    -- Header Icon, Title, Step Badge & Close Button
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", 14, -12)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 48, -12)
    title:SetWidth(430)
    title:SetJustifyH("LEFT")
    title:SetText("|cff00aeffForeverPort|r |cfff5a623First-Time Host & Portal Guide|r")
    f.title = title

    local stepBadge = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepBadge:SetPoint("TOPLEFT", 48, -32)
    stepBadge:SetWidth(430)
    stepBadge:SetJustifyH("LEFT")
    f.stepBadge = stepBadge

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function()
        CloseWalkthroughFrame(f, true)
    end)

    -- 5-Segment Progress Indicator Bar (5 x 96px, 8px gaps across 14..526)
    f.stepPips = {}
    for i = 1, WALKTHROUGH_TOTAL_STEPS do
        local pip = f:CreateTexture(nil, "ARTWORK")
        pip:SetSize(96, 6)
        pip:SetPoint("TOPLEFT", 14 + (i - 1) * 104, -52)
        pip:SetColorTexture(0.18, 0.32, 0.48, 0.70)
        f.stepPips[i] = pip
    end

    -- Inner Content Panel (512 x 242 at y = -66..-308)
    local contentPanel = CreateThemedFrame("Frame", nil, f)
    contentPanel:SetPoint("TOPLEFT", 14, -66)
    contentPanel:SetPoint("BOTTOMRIGHT", -14, 78)
    f.contentPanel = contentPanel

    local stepHeading = contentPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    stepHeading:SetPoint("TOPLEFT", 14, -12)
    stepHeading:SetWidth(484)
    stepHeading:SetJustifyH("LEFT")
    f.stepHeading = stepHeading

    local stepBody = contentPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepBody:SetPoint("TOPLEFT", 14, -40)
    stepBody:SetWidth(484)
    stepBody:SetHeight(138)
    stepBody:SetJustifyH("LEFT")
    stepBody:SetJustifyV("TOP")
    f.stepBody = stepBody

    -- Step 1 Interactive Controls: Quick Role Pick + Live Active Role Feedback
    local roleFriendBtn = CreateFrame("Button", nil, contentPanel, "UIPanelButtonTemplate")
    roleFriendBtn:SetSize(184, 24)
    roleFriendBtn:SetPoint("TOPLEFT", 14, -188)
    roleFriendBtn:SetText("Set: Friend of Mage (Any)")
    roleFriendBtn:SetScript("OnClick", function()
        FP:GetSettings().role = "FRIEND"
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshWalkthroughStep()
        FP:RefreshMainUI()
    end)
    f.roleFriendBtn = roleFriendBtn

    local roleArcaneBtn = CreateFrame("Button", nil, contentPanel, "UIPanelButtonTemplate")
    roleArcaneBtn:SetSize(172, 24)
    roleArcaneBtn:SetPoint("TOPLEFT", 210, -188)
    roleArcaneBtn:SetText("Set: Arcane Host (Mage)")
    roleArcaneBtn:SetScript("OnClick", function()
        FP:GetSettings().role = "ARCANE"
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshWalkthroughStep()
        FP:RefreshMainUI()
    end)
    f.roleArcaneBtn = roleArcaneBtn

    local step1Status = contentPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    step1Status:SetPoint("TOPLEFT", 14, -220)
    step1Status:SetWidth(484)
    step1Status:SetJustifyH("LEFT")
    f.step1Status = step1Status

    -- Step 2 & Step 3 Live Context Status Line
    local stepInfoStatus = contentPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepInfoStatus:SetPoint("TOPLEFT", 14, -192)
    stepInfoStatus:SetWidth(484)
    stepInfoStatus:SetHeight(38)
    stepInfoStatus:SetJustifyH("LEFT")
    stepInfoStatus:SetJustifyV("TOP")
    f.stepInfoStatus = stepInfoStatus

    -- Step 4 Interactive Controls: Open On-Call Tab + Quick Opt-In Toggle
    local openOnCallBtn = CreateFrame("Button", nil, contentPanel, "UIPanelButtonTemplate")
    openOnCallBtn:SetSize(184, 24)
    openOnCallBtn:SetPoint("TOPLEFT", 14, -196)
    openOnCallBtn:SetText("|cff4cff88Open On-Call Runners|r")
    openOnCallBtn:SetScript("OnClick", function()
        CloseWalkthroughFrame(f, true)
        FP:ToggleMainUI("oncall")
    end)
    f.openOnCallBtn = openOnCallBtn

    local toggleOnCallBtn = CreateFrame("Button", nil, contentPanel, "UIPanelButtonTemplate")
    toggleOnCallBtn:SetSize(210, 24)
    toggleOnCallBtn:SetPoint("TOPLEFT", 210, -196)
    toggleOnCallBtn:SetText("Opt-In: On-Call Runner")
    toggleOnCallBtn:SetScript("OnClick", function()
        FP:SetOnCallOptIn(not (FP:GetSettings().onCallOptIn == true), false)
        FP:RefreshWalkthroughStep()
        FP:RefreshMainUI()
    end)
    f.toggleOnCallBtn = toggleOnCallBtn

    -- Step 5 Action Buttons (Open Host & Settings | Start Hosting Now | Finish)
    local openHostTabBtn = CreateFrame("Button", nil, contentPanel, "UIPanelButtonTemplate")
    openHostTabBtn:SetSize(164, 24)
    openHostTabBtn:SetPoint("TOPLEFT", 14, -196)
    openHostTabBtn:SetText("Open Host & Settings")
    openHostTabBtn:SetScript("OnClick", function()
        CloseWalkthroughFrame(f, true)
        FP:ToggleMainUI("host")
    end)
    f.openHostTabBtn = openHostTabBtn

    local startHostNowBtn = CreateFrame("Button", nil, contentPanel, "UIPanelButtonTemplate")
    startHostNowBtn:SetSize(164, 24)
    startHostNowBtn:SetPoint("TOPLEFT", 190, -196)
    startHostNowBtn:SetText("|cff4cff88Start Hosting Now|r")
    pcall(function() startHostNowBtn:SetMotionScriptsWhileDisabled(true) end)
    startHostNowBtn:SetScript("OnClick", function()
        if FP.currentInn and not FP:IsBlockedInTransit() and not FP.hostingActive then
            FP:StartHosting(false)
            CloseWalkthroughFrame(f, true)
            FP:RefreshMainUI()
            FP:RefreshHostBeaconPill()
        end
    end)
    startHostNowBtn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        if FP.hostingActive then
            GameTooltip:AddLine("Already Hosting!")
            GameTooltip:AddLine("Your ForeverPort Inn host beacon is already active.", 0.7, 0.95, 0.75, true)
        elseif FP:IsBlockedInTransit() then
            GameTooltip:AddLine("Unavailable While in Transit")
            GameTooltip:AddLine("Land inside an Official Inn or Capital City to start hosting.", 0.98, 0.78, 0.35, true)
        elseif not FP.currentInn then
            GameTooltip:AddLine("Step inside an Official Inn to host")
            GameTooltip:AddLine("Walk into any Official Inn or Capital City while grounded & resting, then click Start Hosting Now.", 0.85, 0.92, 1.0, true)
        else
            GameTooltip:AddLine("Start Hosting Now")
            GameTooltip:AddLine("Immediately begin hosting at " .. tostring(FP.currentInn.name or "this Official Inn") .. ".", 0.7, 0.95, 0.75, true)
        end
        GameTooltip:Show()
    end)
    startHostNowBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.startHostNowBtn = startHostNowBtn

    local step4FinishBtn = CreateFrame("Button", nil, contentPanel, "UIPanelButtonTemplate")
    step4FinishBtn:SetSize(128, 24)
    step4FinishBtn:SetPoint("TOPLEFT", 366, -196)
    step4FinishBtn:SetText("Finish")
    step4FinishBtn:SetScript("OnClick", function()
        CloseWalkthroughFrame(f, true)
    end)
    f.step4FinishBtn = step4FinishBtn

    -- Footer Row A: Don't show automatically again + Step Counter
    local cbDontShow = CreateCheckbox(f, 12, -316, "Don't show automatically again", function(v)
        FP:GetSettings().walkthroughSeen = (v == true)
    end)
    cbDontShow:SetChecked(true)
    f.cbDontShow = cbDontShow

    local stepCounterRight = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepCounterRight:SetPoint("TOPRIGHT", -16, -321)
    stepCounterRight:SetWidth(104)
    stepCounterRight:SetJustifyH("RIGHT")
    f.stepCounterRight = stepCounterRight

    -- Footer Row B: Skip | Back | Next / Finish
    local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    skipBtn:SetSize(84, 24)
    skipBtn:SetPoint("TOPLEFT", 14, -348)
    skipBtn:SetText("Skip")
    skipBtn:SetScript("OnClick", function()
        CloseWalkthroughFrame(f, true)
    end)
    f.skipBtn = skipBtn

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(96, 24)
    backBtn:SetPoint("TOPLEFT", 322, -348)
    backBtn:SetText("< Back")
    backBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur > 1 then
            f._step = cur - 1
            FP:RefreshWalkthroughStep()
        end
    end)
    f.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(100, 24)
    nextBtn:SetPoint("TOPLEFT", 428, -348)
    nextBtn:SetText("Next >")
    nextBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur < WALKTHROUGH_TOTAL_STEPS then
            f._step = cur + 1
            FP:RefreshWalkthroughStep()
        else
            CloseWalkthroughFrame(f, true)
        end
    end)
    f.nextBtn = nextBtn

    f._step = 1
    f:Hide()
    self.walkthroughFrame = f
    return f
end

function FP:RefreshWalkthroughStep()
    local f = self.walkthroughFrame
    if not f then return end

    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.contentPanel, "panel")

    local step = math_max(1, math_min(WALKTHROUGH_TOTAL_STEPS, tonumber(f._step) or 1))
    f._step = step
    local s = self:GetSettings()

    f.stepBadge:SetText(str_format("Step %d of %d -- %s", step, WALKTHROUGH_TOTAL_STEPS, tostring(WALKTHROUGH_TITLES[step] or "")))
    f.stepCounterRight:SetText(str_format("|cfff5a623Step %d of %d|r", step, WALKTHROUGH_TOTAL_STEPS))

    for i = 1, WALKTHROUGH_TOTAL_STEPS do
        if i <= step then
            f.stepPips[i]:SetColorTexture(0.96, 0.65, 0.14, 0.95)
        else
            f.stepPips[i]:SetColorTexture(0.18, 0.32, 0.48, 0.55)
        end
    end

    -- Hide all step-specific controls first
    f.roleFriendBtn:Hide()
    f.roleArcaneBtn:Hide()
    f.step1Status:Hide()
    f.stepInfoStatus:Hide()
    if f.openOnCallBtn then f.openOnCallBtn:Hide() end
    if f.toggleOnCallBtn then f.toggleOnCallBtn:Hide() end
    f.openHostTabBtn:Hide()
    f.startHostNowBtn:Hide()
    f.step4FinishBtn:Hide()

    if step == 1 then
        f.stepHeading:SetText("|cfff5a6231. Welcome & Pick Your Role|r")
        f.stepBody:SetText(
            "ForeverPort connects WoW: Forever travelers, Inn hosts, and Mage portal sellers:\n\n"
            .. "|cff00aeff- Traveler:|r Browse ~60 Official Inns or City Portals, click Request, then Cast Scroll.\n"
            .. "|cff4cff88- Inn Host (Any Class):|r Anyone can host as Friend of Mage, or Mages as Arcane Host.\n"
            .. "|cffc084fc- Mage Portal Seller:|r Sell all 6 Classic Capital Portals with live Rune tracking.\n\n"
            .. "Pick your default Inn Hosting role below (changeable anytime in Host & Settings):"
        )
        local roleTxt = (s.role == "ARCANE") and "|cff3fc7ebArcane Host (Mage)|r" or "|cfff5a623Friend of Mage (Any Class)|r"
        f.step1Status:SetText("Active Role: " .. roleTxt .. "  |cff8aa2bc(Saved automatically)|r")
        f.roleFriendBtn:Show()
        f.roleArcaneBtn:Show()
        f.step1Status:Show()
    elseif step == 2 then
        f.stepHeading:SetText("|cff4cff882. How to Host an Official Inn (3 Easy Steps)|r")
        f.stepBody:SetText(
            "|cfff5a6231. Enter an Official Inn or Capital:|r Stand grounded & resting inside any official Inn (hosting auto-pauses cleanly on flight paths!).\n\n"
            .. "|cfff5a6232. Choose Your Rate:|r Pick Free, Suggested Tip, or Listed Fee in Host & Settings. Note: while |cff4cff88AFK & Hosting|r, all ports are automatically FREE and tracked in AFK Goodwill Stats!\n\n"
            .. "|cfff5a6233. Click Start Inn Hosting:|r Or click Host Now on the Inn entry prompt. Your draggable Host Beacon Pill appears and 6-gate Auto-Accept handles verified requests automatically."
        )
        local locTxt
        if self:IsBlockedInTransit() then
            locTxt = "|cfff5a623On Flight Path / Transit -- land inside an Official Inn to host.|r"
        elseif self.currentInn then
            local innLbl = (self.Inns and self.Inns:FormatInnLabel(self.currentInn)) or self.currentInn.name or "Official Inn"
            locTxt = "|cff4cff88Ready to host at " .. tostring(innLbl) .. "|r"
        else
            locTxt = "|cfff5a623Outside an Official Inn -- step into any Inn or Capital City.|r"
        end
        f.stepInfoStatus:SetText("Current Location: " .. locTxt .. "\nAFK-Free Hosting: " .. ((s.afkFreePorts ~= false) and "|cff4cff88ON (Default)|r" or "|cff9bb3ccOFF|r"))
        f.stepInfoStatus:Show()
    elseif step == 3 then
        f.stepHeading:SetText("|cffc084fc3. How to Sell Mage City Portals (3 Easy Steps)|r")
        f.stepBody:SetText(
            "|cfff5a6231. Carry Rune of Portals:|r Keep Rune of Portals (Item 17032) in your bags -- ForeverPort auto-detects your known Capital Portals and live Rune stock.\n\n"
            .. "|cfff5a6232. Set Rate & Auto-Accept:|r Pick your rate in Host & Settings and optionally enable Auto-Accept Portal Buyer Invites.\n\n"
            .. "|cfff5a6233. Click Sell City Portals:|r Buyers find you under the Portals filter in ForeverPort & Blizzard's Looking For Group side tab, whisper/invite you, trade gold (passively verified), and leave a 1-5 Star rating!"
        )
        if self:IsPlayerMage() then
            local mask, cities = self:GetKnownPortalMask()
            local runeCt = self:GetRuneOfPortalsCount()
            local cityStr = (mask > 0 and #cities > 0) and tbl_concat(cities, ", ") or "None learned yet (Lv40+)"
            f.stepInfoStatus:SetText(str_format("Detected Mage Portals: |cffc084fc%s|r\nRune of Portals (Item 17032): |cfff5a623%d|r in bags", cityStr, runeCt))
        else
            f.stepInfoStatus:SetText("Class Note: |cff00aeffPortal Selling is Mage-only|r -- your class can still host all ~60 Official Inns as |cfff5a623Friend of Mage|r!")
        end
        f.stepInfoStatus:Show()
    elseif step == 4 then
        f.stepHeading:SetText("|cff4cff884. On-Call Inn Runners (Opt-In Searchable DB)|r")
        f.stepBody:SetText(
            "|cfff5a623Need a specific Inn with no live host yet?|r Open the |cff4cff88On-Call Runners|r tab (|cff00aeff/fp oncall|r), search by Inn, zone, or Hearthstone, pick your Target Inn, and click |cfff5a623Message|r to send a polite 1-click whisper (60s anti-spam cooldown).\n\n"
            .. "|cfff5a623Want to earn tips or help travelers?|r Check |cff4cff88Opt-In On-Call|r (strictly OFF by default!). Your Hearthstone auto-detects, and incoming requests pop a crisp toast with |cff4cff88On My Way!|r, |cff00aeffPin Inn|r, and |cff9bb3ccDecline|r buttons."
        )
        if f.toggleOnCallBtn then
            f.toggleOnCallBtn:SetText((s.onCallOptIn == true) and "|cff4cff88On-Call: OPTED IN (Click to Off)|r" or "Opt-In as On-Call Runner")
            f.toggleOnCallBtn:Show()
        end
        if f.openOnCallBtn then f.openOnCallBtn:Show() end
    else
        f.stepHeading:SetText("|cff00aeff5. Safety, AFK Stats & Ready to Roll!|r")
        f.stepBody:SetText(
            "|cfff5a623Safety Controls:|r 6-Gate Auto-Accept (official Inn, 15s nonce, combat/dead/flight checks), Min Traveler Rating filter, and strictly Local Private Ignore.\n\n"
            .. "|cfff5a623AFK Goodwill Ranks & Top-100 Graphs:|r Unlock 7 AFK Goodwill Ranks and inspect live 24h charts via |cfff5a623/fp stats|r or |cfff5a623/fp afkstats|r.\n\n"
            .. "|cfff5a623Core Slash Commands:|r |cff00aeff/fp|r  |  |cff00aeff/fp oncall|r  |  |cff00aeff/fp host|r  |  |cff00aeff/fp prompt|r  |  |cff00aeff/fp guide|r"
        )
        local canHostNow = (self.currentInn ~= nil) and (not self:IsBlockedInTransit()) and (not self.hostingActive)
        if self.hostingActive then
            f.startHostNowBtn:SetText("|cff4cff88Already Hosting|r")
            f.startHostNowBtn:Disable()
        elseif canHostNow then
            f.startHostNowBtn:SetText("|cff4cff88Start Hosting Now|r")
            f.startHostNowBtn:Enable()
        else
            f.startHostNowBtn:SetText("Start Hosting Now")
            f.startHostNowBtn:Disable()
        end
        f.openHostTabBtn:Show()
        f.startHostNowBtn:Show()
        f.step4FinishBtn:Show()
    end

    if step <= 1 then
        f.backBtn:Disable()
    else
        f.backBtn:Enable()
    end
    f.nextBtn:SetText((step < WALKTHROUGH_TOTAL_STEPS) and "Next >" or "Finish")
end

function FP:ShowWalkthrough(stepNum, isManual)
    if (not isManual) and InCombatLockdown and InCombatLockdown() then
        return
    end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
        return
    end
    self:UpdateCurrentInn(true)
    self:RefreshScrollInfo()
    local f = self:EnsureWalkthroughFrame()
    f._step = math_max(1, math_min(WALKTHROUGH_TOTAL_STEPS, tonumber(stepNum) or 1))
    -- Default checked so dismissing once prevents automatic re-popping!
    f.cbDontShow:SetChecked(true)
    self:RefreshWalkthroughStep()
    f:Show()
    if f.Raise then f:Raise() end
end

-- Unified suite tutorial entry point (callable from WOWEngine Core Tutorial Hub!)
function FP:ShowGuide(stepNum)
    self:ShowWalkthrough(stepNum or 1, true)
end

function FP:MaybeShowFirstTimeWalkthrough()
    if self.IS_WOWENGINE_HOST or self.wowEngineNS then return end
    if self._walkthroughAutoShownThisSession then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    if self:GetSettings().walkthroughSeen == true then return end
    self._walkthroughAutoShownThisSession = true
    self:ShowWalkthrough(1, false)
end

-- ============================================================================
-- Draggable On-Screen Live Host Status Beacon Pill (HIGH Strata, 0.00 ms Idle)
-- ============================================================================

local function LockSingleLine(fs)
    if not fs then return end
    if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
    if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 1) end
    if fs.SetNonSpaceWrap then pcall(fs.SetNonSpaceWrap, fs, false) end
end

local function GetBeaconLineWidth(fs)
    if not fs then return 0 end
    if fs.GetUnboundedStringWidth then
        local ok, w = pcall(fs.GetUnboundedStringWidth, fs)
        if ok and type(w) == "number" and w > 0 then
            return w
        end
    end
    if fs.GetStringWidth then
        local ok, w = pcall(fs.GetStringWidth, fs)
        if ok and type(w) == "number" and w > 0 then
            return w
        end
    end
    return 0
end

function FP:EnsureHostBeaconPill()
    if self.hostBeacon then return self.hostBeacon end

    local f = CreateThemedFrame("Button", "ForeverPortHostBeaconPill", UIParent)
    f:SetSize(264, 42)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    self:ApplyThemeBackdrop(f, "window")

    local bp = self:GetSettings().beaconPos
    f:ClearAllPoints()
    f:SetPoint(bp.point or "TOP", UIParent, bp.point or "TOP", bp.x or 0, bp.y or -96)

    f:SetScript("OnDragStart", function(selfFrame)
        selfFrame._dragging = true
        selfFrame:StartMoving()
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        selfFrame._dragging = false
        local pt, _, _, x, y = selfFrame:GetPoint(1)
        local s = FP:GetSettings()
        s.beaconPos.point = pt or "TOP"
        s.beaconPos.x = math_floor((x or 0) + 0.5)
        s.beaconPos.y = math_floor((y or -96) + 0.5)
    end)

    f:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if FP.hostingActive then
                FP:StopHosting(false)
            end
            if FP.portalSellerActive then
                FP:StopPortalSelling(false)
            end
            if not FP.hostingActive and not FP.portalSellerActive then
                FP:GetSettings().autoHostInInn = false
                FP:RefreshMainUI()
                FP:RefreshHostBeaconPill()
            end
        else
            FP:ToggleMainUI((FP.hostingActive or FP.portalSellerActive) and "network" or "host")
        end
    end)

    f:SetScript("OnEnter", function(selfFrame)
        if not GameTooltip then return end
        local _, modeTag, innName, roleLabel, feePlain = FP:GetHostBeaconState()
        GameTooltip:SetOwner(selfFrame, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00aeffForeverPort|r |cfff5a623Host & Portal Beacon|r")
        if modeTag == "AFK_BOTH" then
            GameTooltip:AddLine("Status: |cff4cff88HOSTING (AFK - FREE)|r + |cffc084fcPORTALS|r at |cff00aeff" .. tostring(innName) .. "|r", 0.9, 0.95, 1.0)
            GameTooltip:AddLine(tostring(FP.AFK_NOTICE_TEXT), 0.7, 0.95, 0.75, true)
        elseif modeTag == "AFK" then
            GameTooltip:AddLine("Status: |cff4cff88HOSTING (AFK - FREE)|r at |cff00aeff" .. tostring(innName) .. "|r", 0.9, 0.95, 1.0)
            GameTooltip:AddLine(tostring(FP.AFK_NOTICE_TEXT), 0.7, 0.95, 0.75, true)
        elseif modeTag == "BOTH" then
            GameTooltip:AddLine("Status: |cff4cff88INN + PORTAL SELLER|r at |cff00aeff" .. tostring(innName) .. "|r (" .. tostring(feePlain) .. ")", 0.9, 0.95, 1.0)
        elseif modeTag == "PORTAL" then
            GameTooltip:AddLine("Status: |cffc084fcPORTAL SELLER|r in |cff00aeff" .. tostring(innName) .. "|r (" .. tostring(feePlain) .. ")", 0.9, 0.95, 1.0)
            GameTooltip:AddLine(tostring(roleLabel) .. "  |  Auto-Accept: " .. (FP:GetSettings().portalAutoAccept and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"), 0.85, 0.92, 1.0)
        elseif modeTag == "INN" then
            GameTooltip:AddLine("Status: |cff4cff88LIVE HOSTING|r at |cff00aeff" .. tostring(innName) .. "|r (" .. tostring(feePlain) .. ")", 0.9, 0.95, 1.0)
            GameTooltip:AddLine("Role: " .. tostring(roleLabel) .. "  |  Auto-Accept: " .. (FP:GetSettings().autoAcceptInInn and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"), 0.85, 0.92, 1.0)
        elseif modeTag == "PAUSED_FLIGHT" then
            GameTooltip:AddLine("Status: |cfff5a623PAUSED (On Flight Path)|r", 0.98, 0.78, 0.35)
            GameTooltip:AddLine("Auto-resumes when landed in an Inn.", 0.85, 0.92, 1.0, true)
        elseif modeTag == "PAUSED_FLYING" then
            GameTooltip:AddLine("Status: |cfff5a623PAUSED (In Flight)|r", 0.98, 0.78, 0.35)
            GameTooltip:AddLine("Auto-resumes when landed in an Inn.", 0.85, 0.92, 1.0, true)
        elseif modeTag == "PAUSED_DEAD" then
            GameTooltip:AddLine("Status: |cfff5a623PAUSED (Dead / Ghost)|r", 0.98, 0.78, 0.35)
            GameTooltip:AddLine("Auto-resumes when alive in an Inn.", 0.85, 0.92, 1.0, true)
        else
            GameTooltip:AddLine("Status: |cfff5a623PAUSED (Outside Official Inn)|r", 0.95, 0.85, 0.5)
            GameTooltip:AddLine("Step into an Official Inn to resume hosting.", 0.85, 0.92, 1.0, true)
        end
        GameTooltip:AddLine("Left-Click: Open ForeverPort  |  Right-Click: Stop Hosting/Portals  |  Drag: Move", 0.7, 0.95, 0.75)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    -- Status dot indicator
    local dotBg = f:CreateTexture(nil, "ARTWORK")
    dotBg:SetSize(12, 12)
    dotBg:SetPoint("LEFT", f, "LEFT", 10, 0)
    dotBg:SetColorTexture(0.12, 0.95, 0.55, 1.0)
    f.dot = dotBg

    local line1 = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    line1:SetPoint("TOPLEFT", dotBg, "TOPRIGHT", 8, 6)
    line1:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    line1:SetJustifyH("LEFT")
    LockSingleLine(line1)
    f.line1 = line1

    local line2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line2:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -2)
    line2:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    line2:SetJustifyH("LEFT")
    LockSingleLine(line2)
    f.line2 = line2

    f:Hide()
    self.hostBeacon = f
    return f
end

function FP:RefreshHostBeaconPill()
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
        if self.hostBeacon and self.hostBeacon:IsShown() then
            self.hostBeacon:Hide()
        end
        return
    end
    local shouldShow, modeTag, innName, roleLabel, feePlain, hopsHosted, rTxt = self:GetHostBeaconState()
    if not shouldShow then
        if self.hostBeacon and self.hostBeacon:IsShown() then
            self.hostBeacon:Hide()
        end
        return
    end

    local f = self:EnsureHostBeaconPill()
    self:ApplyThemeBackdrop(f, "window")
    if modeTag == "AFK_BOTH" then
        f.dot:SetColorTexture(0.18, 0.96, 0.86, 1.0)
        f.line1:SetText(str_format("|cff4cff88HOSTING (AFK - FREE)|r | |cff00aeff%s|r", tostring(innName)))
        f.line2:SetText(str_format("AFK Hops: %d | Runes: %d | %s", hopsHosted, self:GetRuneOfPortalsCount(), tostring(rTxt)))
    elseif modeTag == "AFK" then
        f.dot:SetColorTexture(0.18, 0.96, 0.86, 1.0)
        f.line1:SetText(str_format("|cff4cff88HOSTING (AFK - FREE)|r | |cff00aeff%s|r", tostring(innName)))
        f.line2:SetText(str_format("AFK Hops: %d | %s | %s", hopsHosted, tostring(roleLabel), tostring(rTxt)))
    elseif modeTag == "BOTH" then
        f.dot:SetColorTexture(0.00, 0.82, 1.00, 1.0)
        f.line1:SetText(str_format("|cff4cff88INN + PORTALS|r | |cff00aeff%s|r | |cfff5a623%s|r", tostring(innName), tostring(feePlain)))
        f.line2:SetText(str_format("Hops: %d | Runes: %d | %s", hopsHosted, self:GetRuneOfPortalsCount(), tostring(rTxt)))
    elseif modeTag == "PORTAL" then
        f.dot:SetColorTexture(0.75, 0.52, 0.99, 1.0)
        f.line1:SetText(str_format("|cffc084fcPORTAL SELLER|r | |cff00aeff%s|r | |cfff5a623%s|r", tostring(innName), tostring(feePlain)))
        f.line2:SetText(str_format("%s | Sold: %d | %s", tostring(roleLabel), hopsHosted, tostring(rTxt)))
    elseif modeTag == "INN" then
        f.dot:SetColorTexture(0.12, 0.95, 0.55, 1.0)
        f.line1:SetText(str_format("|cff4cff88HOSTING|r | |cff00aeff%s|r | |cfff5a623%s|r", tostring(innName), tostring(feePlain)))
        f.line2:SetText(str_format("%s | Hops: %d | %s", tostring(roleLabel), hopsHosted, tostring(rTxt)))
    elseif modeTag == "PAUSED_FLIGHT" then
        f.dot:SetColorTexture(0.96, 0.58, 0.12, 1.0)
        f.line1:SetText("|cfff5a623PAUSED (On Flight Path)|r")
        f.line2:SetText("|cff9bb3ccAuto-resumes when landed in an Inn|r")
    elseif modeTag == "PAUSED_FLYING" then
        f.dot:SetColorTexture(0.96, 0.58, 0.12, 1.0)
        f.line1:SetText("|cfff5a623PAUSED (In Flight)|r")
        f.line2:SetText("|cff9bb3ccAuto-resumes when landed in an Inn|r")
    elseif modeTag == "PAUSED_DEAD" then
        f.dot:SetColorTexture(0.92, 0.35, 0.35, 1.0)
        f.line1:SetText("|cfff5a623PAUSED (Dead / Ghost)|r")
        f.line2:SetText("|cff9bb3ccAuto-resumes when alive in an Inn|r")
    else
        f.dot:SetColorTexture(0.96, 0.65, 0.14, 1.0)
        f.line1:SetText(str_format("|cfff5a623PAUSED (Outside Inn)|r | %s", tostring(roleLabel)))
        f.line2:SetText("|cff9bb3ccStep into an Official Inn to resume|r")
    end
    local w1 = GetBeaconLineWidth(f.line1)
    local w2 = GetBeaconLineWidth(f.line2)
    local targetW = math_max(264, math_min(360, math_ceil(math_max(w1, w2)) + 48))
    f:SetWidth(targetW)
    f:Show()
end

-- ============================================================================
-- Zero-Taint Group Finder Side Tab + Direct In-Frame Native Embed Panel
-- Anchors strictly BELOW Blizzard's bottom-most LFG right-edge side tab and
-- docks a compact native ForeverPort view inside LFG's Inset body cleanly!
-- ============================================================================

local LFG_EMBED_ROWS = 6

local function SetNativeLFGTabVisualState(tab, active)
    if not tab then return end
    if tab.SetBackdropBorderColor then
        if active then
            tab:SetBackdropBorderColor(1.00, 0.84, 0.08, 1.00)
        else
            tab:SetBackdropBorderColor(0.64, 0.58, 0.46, 1.00)
        end
    end
    if tab.activeBorder then
        if active then tab.activeBorder:Show() else tab.activeBorder:Hide() end
    end
    if tab.activeGlow then
        if active then tab.activeGlow:Show() else tab.activeGlow:Hide() end
    end
end

local function ApplyNativeLFGTabArt(tab, iconPath)
    tab:SetSize(46, 48)
    tab:SetFrameStrata("HIGH")
    tab:SetToplevel(true)
    if tab.SetBackdrop then
        pcall(tab.SetBackdrop, tab, {
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        pcall(tab.SetBackdropColor, tab, 0.07, 0.08, 0.10, 0.96)
        pcall(tab.SetBackdropBorderColor, tab, 0.64, 0.58, 0.46, 1.00)
    end

    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetSize(34, 34)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(iconPath)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tab.iconTex = icon

    local hl = tab:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 4, -4)
    hl:SetPoint("BOTTOMRIGHT", -4, 4)
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")

    -- Crisp golden-yellow selected tab border matching Blizzard's selected LFG side tab!
    local activeBorder = CreateFrame("Frame", nil, tab, BackdropTemplateMixin and "BackdropTemplate" or nil)
    activeBorder:SetPoint("TOPLEFT", 1, -1)
    activeBorder:SetPoint("BOTTOMRIGHT", -1, 1)
    if activeBorder.SetBackdrop then
        pcall(activeBorder.SetBackdrop, activeBorder, {
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14,
        })
        pcall(activeBorder.SetBackdropBorderColor, activeBorder, 1.00, 0.86, 0.12, 1.00)
    end
    activeBorder:Hide()
    tab.activeBorder = activeBorder

    local glow = tab:CreateTexture(nil, "OVERLAY")
    glow:SetPoint("TOPLEFT", 3, -3)
    glow:SetPoint("BOTTOMRIGHT", -3, 3)
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetTexCoord(0.18, 0.82, 0.18, 0.82)
    glow:SetVertexColor(1.00, 0.84, 0.12, 0.92)
    glow:SetBlendMode("ADD")
    glow:Hide()
    tab.activeGlow = glow
end

local function RegisterAndLayoutLFGSideTab(id, order, parent, tab, hideFn)
    _G.IllusoryBiasLFGSideTabs = _G.IllusoryBiasLFGSideTabs or {}
    _G.IllusoryBiasLFGSideTabs[id] = { id = id, order = order, parent = parent, tab = tab, hideFn = hideFn }

    -- Rev 2: Dynamically clones Blizzard's exact native right-edge LFG side tab size, gap & seamless click switching!
    if (_G.IllusoryBiasLFGSideTabsRev or 0) <= 2 then
        _G.IllusoryBiasLFGSideTabsRev = 2
        _G.IllusoryBiasLayoutLFGSideTabs = function(lfgParent)
            local p = lfgParent or _G.LFGParentFrame
            if not p or (InCombatLockdown and InCombatLockdown()) then return end
            local reg = _G.IllusoryBiasLFGSideTabs
            if type(reg) ~= "table" then return end

            local ownSet = {}
            local ordered = {}
            for _, rec in pairs(reg) do
                if type(rec) == "table" and rec.tab then
                    ownSet[rec.tab] = true
                    if rec.tab.IsShown and rec.tab:IsShown() then
                        tbl_insert(ordered, rec)
                    end
                end
            end
            tbl_sort(ordered, function(a, b)
                if (a.order or 50) ~= (b.order or 50) then
                    return (a.order or 50) < (b.order or 50)
                end
                return tostring(a.id or "") < tostring(b.id or "")
            end)

            -- Discover ALL real Blizzard right-edge LFG side tabs (ignoring our own registered tabs!)
            local seenNative = {}
            local nativeList = {}
            local pRight = p.GetRight and p:GetRight() or nil
            local function consider(c)
                if type(c) ~= "table" or ownSet[c] or seenNative[c] then return end
                if not (c.IsShown and c:IsShown()) then return end
                local b = c.GetBottom and c:GetBottom() or nil
                local top = c.GetTop and c:GetTop() or nil
                local l = c.GetLeft and c:GetLeft() or nil
                local w = c.GetWidth and c:GetWidth() or 0
                local h = c.GetHeight and c:GetHeight() or 0
                if not b or not top then return end
                if w < 26 or w > 72 or h < 26 or h > 72 then return end
                if pRight and l and l < (pRight - 44) then return end
                seenNative[c] = true
                tbl_insert(nativeList, { frame = c, top = top, bottom = b, w = w, h = h })
            end

            local nativeCandidates = {
                _G.LFGParentFrameTab1, _G.LFGParentFrameTab2, _G.LFGParentFrameTab3, _G.LFGParentFrameTab4,
                p.Tab1, p.Tab2, p.Tab3, p.Tab4, p.BrowseTab, p.CreateTab,
                _G.LFGBrowseFrameTab, _G.LFGListingFrameTab,
            }
            for i = 1, #nativeCandidates do consider(nativeCandidates[i]) end
            if p.GetChildren then
                local kids = { p:GetChildren() }
                for i = 1, #kids do consider(kids[i]) end
            end

            -- Sort native tabs top-to-bottom so we get exact native size, vertical gap & bottom-most tab!
            tbl_sort(nativeList, function(a, b) return a.top > b.top end)

            -- Seamless zero-taint click hook on every discovered native Blizzard LFG tab!
            for i = 1, #nativeList do
                local nf = nativeList[i].frame
                if nf and (not nf._ibLfgClickHooked) and nf.HookScript then
                    nf._ibLfgClickHooked = true
                    pcall(nf.HookScript, nf, "OnClick", function()
                        local all = _G.IllusoryBiasLFGSideTabs
                        if type(all) ~= "table" then return end
                        for _, rec in pairs(all) do
                            if type(rec) == "table" and type(rec.hideFn) == "function" then
                                pcall(rec.hideFn)
                            end
                        end
                    end)
                end
            end

            local lowest = nil
            local tabW, tabH, gap = 46, 48, 5
            if #nativeList > 0 then
                local last = nativeList[#nativeList]
                lowest = last.frame
                tabW = math_max(38, math_min(58, math_floor((last.w or 46) + 0.5)))
                tabH = math_max(38, math_min(58, math_floor((last.h or 48) + 0.5)))
                if #nativeList >= 2 then
                    local prev = nativeList[#nativeList - 1]
                    local measuredGap = math_floor((prev.bottom - last.top) + 0.5)
                    if measuredGap >= 1 and measuredGap <= 12 then
                        gap = measuredGap
                    end
                end
            end

            local iconSz = math_max(26, math_floor(math_min(tabW, tabH) * 0.72))
            local prevAnchor = lowest
            for i = 1, #ordered do
                local t = ordered[i].tab
                t:SetSize(tabW, tabH)
                if t.iconTex then
                    t.iconTex:SetSize(iconSz, iconSz)
                end
                t:ClearAllPoints()
                if prevAnchor then
                    t:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, -gap)
                else
                    t:SetPoint("TOPLEFT", p, "TOPRIGHT", -2, -210 - ((i - 1) * (tabH + gap)))
                end
                prevAnchor = t
            end
        end
    end

    _G.IllusoryBiasLayoutLFGSideTabs(parent)
end

local function PositionLFGSideTab(parent, tab)
    if not parent or not tab then return end
    RegisterAndLayoutLFGSideTab("ForeverPort", 1, parent, tab, function()
        FP:HideLFGEmbedPanel()
    end)
end

local function FindLFGInsetAnchor(parent)
    if _G.LFGListingFrame and _G.LFGListingFrame.Inset then
        return _G.LFGListingFrame.Inset, true
    end
    if _G.LFGBrowseFrame and _G.LFGBrowseFrame.Inset then
        return _G.LFGBrowseFrame.Inset, true
    end
    if parent and parent.Inset then
        return parent.Inset, true
    end
    return parent, false
end

function FP:HideLFGEmbedPanel()
    if self.lfgEmbedPanel and self.lfgEmbedPanel:IsShown() then
        self.lfgEmbedPanel:Hide()
    end
    SetNativeLFGTabVisualState(self.lfgSideTab, false)
end

function FP:EnsureLFGEmbedPanel()
    if self.lfgEmbedPanel then return self.lfgEmbedPanel end
    local parent = _G.LFGParentFrame
    if not parent then return nil end

    local anchor, isInset = FindLFGInsetAnchor(parent)
    local p = CreateThemedFrame("Frame", "ForeverPortLFGEmbedPanel", parent)
    p:SetFrameStrata("HIGH")
    p:SetFrameLevel((anchor and anchor.GetFrameLevel and anchor:GetFrameLevel() or 10) + 40)
    p:EnableMouse(true)
    p:ClearAllPoints()
    if isInset and anchor then
        p:SetPoint("TOPLEFT", anchor, "TOPLEFT", 2, -6)
        p:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -1, 3)
    else
        p:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, -64)
        p:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -10, 32)
    end
    self:ApplyThemeBackdrop(p, "window")

    -- Compact Header Row
    local icon = p:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 8, -8)
    icon:SetTexture(ICON_PATH)

    local hdr = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    hdr:SetText("|cff00aeffForeverPort|r |cfff5a623Inn Network|r")

    local closeBtn = CreateFrame("Button", nil, p, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() FP:HideLFGEmbedPanel() end)

    local statusLine = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusLine:SetPoint("TOPLEFT", 8, -30)
    statusLine:SetPoint("TOPRIGHT", -8, -30)
    statusLine:SetJustifyH("LEFT")
    p.statusLine = statusLine

    -- Quick Action Strip
    local btnHost = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    btnHost:SetSize(82, 20)
    btnHost:SetPoint("TOPLEFT", 8, -46)
    btnHost:SetScript("OnClick", function()
        FP:ToggleHosting()
        FP:RefreshLFGEmbedPanel()
    end)
    p.btnHost = btnHost

    local btnOnCall = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    btnOnCall:SetSize(68, 20)
    btnOnCall:SetPoint("LEFT", btnHost, "RIGHT", 4, 0)
    btnOnCall:SetText("|cff4cff88On-Call|r")
    btnOnCall:SetScript("OnClick", function()
        FP:HideLFGEmbedPanel()
        FP:RequestOnCallSync(false)
        FP:ToggleMainUI("oncall")
    end)

    local btnStats = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    btnStats:SetSize(68, 20)
    btnStats:SetPoint("LEFT", btnOnCall, "RIGHT", 4, 0)
    btnStats:SetText("Top-100")
    btnStats:SetScript("OnClick", function()
        if FP.ToggleStatsUI then FP:ToggleStatsUI() end
    end)

    local btnFull = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    btnFull:SetSize(82, 20)
    btnFull:SetPoint("LEFT", btnStats, "RIGHT", 4, 0)
    btnFull:SetText("Full View")
    btnFull:SetScript("OnClick", function()
        FP:HideLFGEmbedPanel()
        FP:ToggleMainUI("network")
    end)

    -- Compact Search + Filter Row
    local sBox = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    sBox:SetSize(96, 18)
    sBox:SetPoint("TOPLEFT", 12, -72)
    sBox:SetAutoFocus(false)
    sBox:SetScript("OnTextChanged", function(selfBox)
        if not p:IsShown() then return end
        local txt = selfBox:GetText() or ""
        if txt == FP.uiState.searchText then return end
        FP.uiState.searchText = txt
        FP.uiState.scrollOffset = 0
        FP:RefreshLFGEmbedPanel()
    end)
    sBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)
    p.searchBox = sBox

    local quickFilters = {
        { id = "ALL",    lbl = "All",     w = 34 },
        { id = "INN",    lbl = "Inn",     w = 36 },
        { id = "PORTAL", lbl = "Portals", w = 60 },
        { id = "FREE",   lbl = "Free",    w = 40 },
        { id = "FRIEND", lbl = "Frnd",    w = 42 },
    }
    local qx = 110
    for _, qf in ipairs(quickFilters) do
        local qb = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        qb:SetSize(qf.w, 18)
        qb:SetPoint("TOPLEFT", qx, -71)
        if qb.SetNormalFontObject then pcall(qb.SetNormalFontObject, qb, "GameFontNormalSmall") end
        if qb.SetHighlightFontObject then pcall(qb.SetHighlightFontObject, qb, "GameFontHighlightSmall") end
        qb:SetText(qf.lbl)
        qb:SetScript("OnClick", function()
            FP.uiState.filterMode = qf.id
            FP.uiState.scrollOffset = 0
            FP:RefreshLFGEmbedPanel()
        end)
        qx = qx + qf.w + 2
    end

    -- Compact Clickable Sort Bar inside LFG Embed (synced with Full Window sortKey/sortAsc!)
    p.sortBtns = {}
    local lfgSorts = {
        { key = "INN",    label = "Inn",  w = 52 },
        { key = "HOST",   label = "Host", w = 54 },
        { key = "ROLE",   label = "Role", w = 54 },
        { key = "FEE",    label = "Fee",  w = 50 },
        { key = "RATING", label = "Rate", w = 58 },
    }
    local sx = 8
    for _, sd in ipairs(lfgSorts) do
        local sb = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        sb:SetSize(sd.w, 16)
        sb:SetPoint("TOPLEFT", sx, -93)
        sb:SetText(sd.label)
        sb:SetScript("OnClick", function()
            FP:ToggleSortColumn(sd.key)
        end)
        tbl_insert(p.sortBtns, { key = sd.key, label = sd.label, btn = sb })
        sx = sx + sd.w + 3
    end

    -- 6 Compact 2-Line Host Cards (Zero Clipping Inside 336px LFG Inset!)
    p.rows = {}
    for i = 1, LFG_EMBED_ROWS do
        local r = CreateFrame("Frame", nil, p)
        r:SetPoint("TOPLEFT", 8, -114 - (i - 1) * 34)
        r:SetPoint("TOPRIGHT", -8, -114 - (i - 1) * 34)
        r:SetHeight(31)

        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(r)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.06 or 0.025)

        r.line1 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.line1:SetPoint("TOPLEFT", 4, -2)
        r.line1:SetPoint("RIGHT", -60, 0)
        r.line1:SetJustifyH("LEFT")

        r.line2 = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.line2:SetPoint("BOTTOMLEFT", 4, 2)
        r.line2:SetPoint("RIGHT", -60, 0)
        r.line2:SetJustifyH("LEFT")

        local reqBtn = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        reqBtn:SetSize(48, 22)
        reqBtn:SetPoint("RIGHT", -3, 0)
        reqBtn:SetText("Port")
        reqBtn:SetScript("OnClick", function()
            if r._host then
                if r._host.listingType == "PORTAL" or r._host.role == "PORTAL" then
                    FP:RequestPortal(r._host)
                else
                    FP:RequestPort(r._host)
                end
            end
        end)
        r.reqBtn = reqBtn

        r:Hide()
        p.rows[i] = r
    end

    local emptyLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyLbl:SetPoint("CENTER", p, "CENTER", 0, -10)
    emptyLbl:SetWidth(280)
    emptyLbl:SetJustifyH("CENTER")
    p.emptyLbl = emptyLbl

    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta)
        FP.uiState.scrollOffset = FP.uiState.scrollOffset - delta
        FP:RefreshLFGEmbedPanel()
    end)

    -- Bottom Action Bar: ERR-100 Plain Slot Button (Secure Overlay on UIParent!) + Pager
    local castSlotBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    castSlotBtn:SetSize(134, 22)
    castSlotBtn:SetPoint("BOTTOMLEFT", 8, 8)
    castSlotBtn:SetText("Cast Scroll (0)")
    p.castSlotBtn = castSlotBtn

    local nextBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    nextBtn:SetSize(44, 20)
    nextBtn:SetPoint("BOTTOMRIGHT", -8, 9)
    nextBtn:SetText(">")
    nextBtn:SetScript("OnClick", function()
        FP.uiState.scrollOffset = FP.uiState.scrollOffset + LFG_EMBED_ROWS
        FP:RefreshLFGEmbedPanel()
    end)
    p.nextBtn = nextBtn

    local prevBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    prevBtn:SetSize(44, 20)
    prevBtn:SetPoint("RIGHT", nextBtn, "LEFT", -4, 0)
    prevBtn:SetText("<")
    prevBtn:SetScript("OnClick", function()
        FP.uiState.scrollOffset = FP.uiState.scrollOffset - LFG_EMBED_ROWS
        FP:RefreshLFGEmbedPanel()
    end)
    p.prevBtn = prevBtn

    if p.HookScript then
        p:HookScript("OnShow", function() FP:SyncSecureActionOverlays() end)
        p:HookScript("OnHide", function() FP:SyncSecureActionOverlays() end)
    end

    p:Hide()
    self.lfgEmbedPanel = p
    _G.ForeverPortLFGEmbedPanel = p
    return p
end

function FP:RefreshLFGEmbedPanel()
    local p = self.lfgEmbedPanel
    if not p or not p:IsShown() then return end

    self:ApplyThemeBackdrop(p, "window")
    local sc = self:GetScrollCount()
    self:SyncSecureActionOverlays()
    if self.hostingActive then
        p.btnHost:SetText("|cffff6b6bStop Hosting|r")
    else
        p.btnHost:SetText("|cff4cff88Host Inn|r")
    end

    local innTxt = self.currentInn
        and ("|cff4cff88Inn:|r |cff00aeff" .. tostring(self.currentInn.name) .. "|r")
        or "|cff9bb3ccOutside Official Inn|r"
    p.statusLine:SetText(str_format("%s  |  Scrolls: %s%d|r", innTxt, sc > 0 and "|cff4cff88" or "|cffff6b6b", sc))

    self:GetLiveHostsSnapshot(rawHostsScratch)
    for i = #filteredHostsScratch, 1, -1 do
        filteredHostsScratch[i] = nil
    end
    local q = str_lower(str_gsub(tostring(self.uiState.searchText or ""), "^%s+", ""))
    local fm = self.uiState.filterMode
    for i = 1, #rawHostsScratch do
        local h = rawHostsScratch[i]
        local pass = true
        local isPortal = (h.listingType == "PORTAL" or h.role == "PORTAL")
        if fm == "INN" then
            pass = not isPortal
        elseif fm == "PORTAL" then
            pass = isPortal
        elseif fm == "FREE" then
            pass = (h.isAfkFree == true or h.feeMode == "FREE" or (h.feeCopper or 0) <= 0)
        elseif fm == "FRIEND" then
            pass = (h.role == "FRIEND")
        elseif fm == "STAR4" then
            local avg = (h.starCount and h.starCount > 0) and (h.starSum / h.starCount) or 0
            pass = (avg >= 4.0)
        end
        if pass and q ~= "" then
            local blob = str_lower(tostring(h.innName or "") .. " " .. tostring(h.zoneLabel or "") .. " " .. tostring(h.name or "") .. " " .. tostring(h.innID or ""))
            if not str_find(blob, q, 1, true) then pass = false end
        end
        if pass then tbl_insert(filteredHostsScratch, h) end
    end
    local sCfg = self:GetSettings()
    SortHostsList(filteredHostsScratch, sCfg.sortKey, sCfg.sortAsc)
    self:RefreshSortHeaderLabels()

    local total = #filteredHostsScratch
    local maxOff = math_max(0, total - LFG_EMBED_ROWS)
    if self.uiState.scrollOffset > maxOff then self.uiState.scrollOffset = maxOff end
    if self.uiState.scrollOffset < 0 then self.uiState.scrollOffset = 0 end
    local off = self.uiState.scrollOffset

    for i = 1, LFG_EMBED_ROWS do
        local row = p.rows[i]
        local h = filteredHostsScratch[off + i]
        if h then
            row._host = h
            local isPortal = (h.listingType == "PORTAL" or h.role == "PORTAL")
            local rTxt = self:FormatRating(h.starSum, h.starCount)
            local destClr = isPortal and "|cffc084fc" or "|cff00aeff"
            row.line1:SetText(str_format("%s%s|r | %s | %s", destClr, tostring(h.innName or h.innID or "Inn"), self:FormatFeeLabel(h.feeMode, h.feeCopper, h.isAfkFree), rTxt))
            local roleTag = isPortal and "|cffc084fc[Portal]|r" or ((h.role == "ARCANE") and "|cff3fc7eb[Arcane]|r" or "|cfff5a623[Friend]|r")
            local srcTag = self:FormatSourceBadge(h)
            local afkTag = h.isAfkFree and " |cff4cff88[AFK-FREE]|r" or ""
            local autoTag = h.autoAccept and " |cff4cff88[Auto]|r" or ""
            row.line2:SetText(ColorByClass(self:GetDisplayName(h), h.classFile) .. " " .. roleTag .. srcTag .. afkTag .. autoTag)
            if h.isSelf then
                row.reqBtn:SetText("You")
                row.reqBtn:Disable()
            else
                row.reqBtn:SetText(isPortal and "Buy" or "Port")
                row.reqBtn:Enable()
            end
            row:Show()
        else
            row._host = nil
            row:Hide()
        end
    end

    if total == 0 then
        p.emptyLbl:SetText("No live ForeverPort hosts online yet.\nStep into an official Inn & click |cff4cff88Host Inn|r to broadcast on " .. tostring(self:GetFactionChannelName()) .. "!")
        p.emptyLbl:Show()
    else
        p.emptyLbl:Hide()
    end
    p.prevBtn:SetEnabled(off > 0)
    p.nextBtn:SetEnabled(off < maxOff)
end

function FP:ToggleLFGEmbeddedView()
    if InCombatLockdown and InCombatLockdown() then
        if self.lfgEmbedPanel and self.lfgEmbedPanel:IsShown() then
            self:HideLFGEmbedPanel()
        else
            self:ToggleMainUI("network")
        end
        return
    end
    local parent = _G.LFGParentFrame
    if not parent or not parent:IsShown() then
        self:ToggleMainUI("network")
        return
    end
    local p = self:EnsureLFGEmbedPanel()
    if not p then
        self:ToggleMainUI("network")
        return
    end
    if p:IsShown() then
        self:HideLFGEmbedPanel()
        return
    end
    -- Cleanly yield any open ForeverBarker LFG embedded panel so zero overlap happens!
    if type(_G.ForeverBarker) == "table" and type(_G.ForeverBarker.HideLFGEmbedPanel) == "function" then
        pcall(_G.ForeverBarker.HideLFGEmbedPanel, _G.ForeverBarker)
    end
    self:UpdateCurrentInn(true)
    self:RefreshScrollInfo()
    p:Show()
    if p.Raise then p:Raise() end
    SetNativeLFGTabVisualState(self.lfgSideTab, true)
    self:RefreshLFGEmbedPanel()
    self:MaybeShowFirstTimeWalkthrough()
end

local function HookNativeLFGTabsToHideEmbed(parent, ownTab)
    if not parent or parent._fpTabsHooked then return end
    parent._fpTabsHooked = true
    if parent.HookScript then
        parent:HookScript("OnHide", function()
            FP:HideLFGEmbedPanel()
        end)
    end
    local nativeFrames = {
        _G.LFGParentFrameTab1,
        _G.LFGParentFrameTab2,
        parent.Tab1,
        parent.Tab2,
        parent.BrowseTab,
        parent.CreateTab,
        _G.LFGBrowseFrameTab,
        _G.LFGListingFrameTab,
    }
    for i = 1, #nativeFrames do
        local nf = nativeFrames[i]
        if type(nf) == "table" and nf ~= ownTab and nf.HookScript then
            pcall(nf.HookScript, nf, "OnClick", function()
                FP:HideLFGEmbedPanel()
            end)
        end
    end
    local panels = { _G.LFGBrowseFrame, _G.LFGListingFrame }
    for i = 1, #panels do
        local pnl = panels[i]
        if type(pnl) == "table" and pnl.HookScript then
            pcall(pnl.HookScript, pnl, "OnShow", function()
                FP:HideLFGEmbedPanel()
            end)
        end
    end
end

function FP:RefreshGroupFinderTab()
    if InCombatLockdown and InCombatLockdown() then return end
    local parent = _G.LFGParentFrame
    if not parent then return end

    local showTab = self:GetSettings().showGroupFinderTab == true
    if not self.lfgSideTab then
        local tab = CreateThemedFrame("Button", "ForeverPortGroupFinderTab", parent)
        ApplyNativeLFGTabArt(tab, ICON_PATH)

        tab:SetScript("OnClick", function()
            FP:ToggleLFGEmbeddedView()
        end)
        tab:SetScript("OnEnter", function(selfTab)
            if not GameTooltip then return end
            GameTooltip:SetOwner(selfTab, "ANCHOR_RIGHT")
            GameTooltip:AddLine("|cff00aeffForeverPort|r |cfff5a623Arcane Inn Network|r")
            GameTooltip:AddLine("Click to open ForeverPort directly inside Looking For Group!", 0.85, 0.92, 1.0, true)
            GameTooltip:AddLine(tostring(FP.AFK_NOTICE_TEXT), 0.7, 0.95, 0.75, true)
            GameTooltip:Show()
        end)
        tab:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        if parent.HookScript then
            parent:HookScript("OnShow", function()
                if not (InCombatLockdown and InCombatLockdown()) then
                    if FP:GetSettings().showGroupFinderTab then
                        PositionLFGSideTab(parent, tab)
                        tab:Show()
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0, function()
                                if parent:IsShown() and FP:GetSettings().showGroupFinderTab then
                                    PositionLFGSideTab(parent, tab)
                                end
                            end)
                        end
                    else
                        tab:Hide()
                    end
                end
            end)
        end
        HookNativeLFGTabsToHideEmbed(parent, tab)
        self.lfgSideTab = tab
        _G.ForeverPortLFGSideTab = tab
    end

    if showTab then
        self.lfgSideTab:Show()
    else
        self.lfgSideTab:Hide()
        self:HideLFGEmbedPanel()
    end
    PositionLFGSideTab(parent, self.lfgSideTab)
end

-- ============================================================================
-- Standalone Minimap Button (3-Tier _G.IllusoryBiasHub Governed, Zero-CPU Drag)
-- ============================================================================

local function PositionMinimapBtn(btn, deg)
    if not btn or not Minimap then return end
    local rad = math_rad(tonumber(deg) or 185)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math_cos(rad) * 80, math_sin(rad) * 80)
end

function FP:EnsureStandaloneMinimapButton()
    if self.minimapBtn then return self.minimapBtn end
    if not Minimap then return nil end

    local btn = CreateFrame("Button", "ForeverPortMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local overlay = btn:CreateTexture(nil, "OVERLAY")
    overlay:SetSize(53, 53)
    overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    overlay:SetPoint("TOPLEFT")

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture(ICON_PATH)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function(b)
            if not Minimap then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if not mx or not my or not cx or not cy or not scale or scale == 0 then return end
            local deg = math_deg(math_atan2((cy / scale) - my, (cx / scale) - mx))
            local db = FP:GetDB()
            db.settings.minimapAngle = deg
            db.minimapAngle = deg
            PositionMinimapBtn(b, deg)
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    btn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if FP.ToggleStatsUI then FP:ToggleStatsUI() else FP:ToggleMainUI() end
        else
            FP:ToggleMainUI()
        end
    end)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff00aeffForeverPort|r |cfff5a623Arcane Inn Network|r")
        GameTooltip:AddLine("Left-Click: Open Inn Network  |  Right-Click: Top-100 & Graphs", 0.85, 0.92, 1.0)
        GameTooltip:AddLine("Drag: Move around minimap", 0.7, 0.95, 0.75)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    self.minimapBtn = btn
    return btn
end

function FP:ShowStandaloneMinimapButton()
    if self.IS_WOWENGINE_HOST then
        self:HideStandaloneMinimapButton()
        return
    end
    if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.ShouldAddonShowOwnMinimapButton) == "function" then
        if not _G.IllusoryBiasHub:ShouldAddonShowOwnMinimapButton("ForeverPort") then
            self:HideStandaloneMinimapButton()
            return
        end
    end
    local btn = self:EnsureStandaloneMinimapButton()
    if btn then
        PositionMinimapBtn(btn, self:GetSettings().minimapAngle or 185)
        btn:Show()
    end
end

function FP:HideStandaloneMinimapButton()
    if self.minimapBtn and self.minimapBtn.Hide then
        self.minimapBtn:Hide()
    end
end

-- ============================================================================
-- UI Event Subscriptions & Slash Commands (/fp, /foreverport)
-- ============================================================================

FP:RegisterUIListener("ForeverPortMainUI", function(kind, payload)
    if kind == "HOP_ARRIVED" or kind == "TRADE_VERIFIED" then
        FP:ShowArrivalToast(payload)
        FP:RefreshMainUI()
        FP:RefreshLFGEmbedPanel()
        FP:RefreshHostBeaconPill()
    elseif kind == "AFK_SESSION_SUMMARY" then
        FP:ShowAfkSummaryToast(payload)
        FP:RefreshMainUI()
        FP:RefreshLFGEmbedPanel()
        FP:RefreshHostBeaconPill()
    elseif kind == "PROMPT_HOST_INN" then
        FP:ShowHostPromptToast(payload)
    elseif kind == "HIDE_HOST_PROMPT" then
        FP:HideHostPromptToast()
    elseif kind == "ONCALL_REQUEST_RECEIVED" then
        FP:ShowOnCallRequestToast(payload)
    elseif kind == "ONCALL_UPDATED" then
        if FP.mainFrame and FP.mainFrame:IsShown() and FP.uiState.activeTab == "oncall" then
            FP:RefreshOnCallPanel()
        end
    elseif kind == "PLAYER_DEAD" then
        if FP.arrivalToast and FP.arrivalToast:IsShown() then
            FP.arrivalToast:Hide()
        end
        if FP.afkSummaryToast and FP.afkSummaryToast:IsShown() then
            FP.afkSummaryToast:Hide()
        end
        FP:HideHostPromptToast()
        FP:HideOnCallRequestToast()
        if FP.walkthroughFrame and FP.walkthroughFrame:IsShown() then
            FP.walkthroughFrame:Hide()
        end
        if FP.hostBeacon and FP.hostBeacon:IsShown() then
            FP.hostBeacon:Hide()
        end
    elseif kind == "COMBAT_STARTED" then
        FP:SyncSecureActionOverlays()
    elseif kind == "COMBAT_ENDED" then
        FP:SyncSecureActionOverlays()
        if FP.secureToastTargetBtn and (FP.secureToastTargetBtn._pendingHost or FP._pendingToastTargetHost) then
            UpdateSecureTargetButton(FP.secureToastTargetBtn, FP.secureToastTargetBtn._pendingHost or FP._pendingToastTargetHost)
        end
        FP:RefreshGroupFinderTab()
        FP:RefreshHostBeaconPill()
    elseif kind == "SCROLL_UPDATED" then
        FP:RefreshMainUI()
        FP:RefreshLFGEmbedPanel()
        FP:SyncSecureActionOverlays()
    else
        FP:RefreshMainUI()
        FP:RefreshLFGEmbedPanel()
        FP:RefreshHostBeaconPill()
        if FP.walkthroughFrame and FP.walkthroughFrame:IsShown() then
            FP:RefreshWalkthroughStep()
        end
    end
end)

local lfgWatch = CreateFrame("Frame")
lfgWatch:RegisterEvent("ADDON_LOADED")
lfgWatch:RegisterEvent("PLAYER_LOGIN")
lfgWatch:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" or arg1 == "Blizzard_GroupFinder_VanillaStyle" then
        FP:RefreshGroupFinderTab()
        FP:RefreshHostBeaconPill()
    end
end)

function ForeverPort_OnAddonCompartmentClick(_, buttonName)
    if buttonName == "RightButton" and FP.ToggleStatsUI then
        FP:ToggleStatsUI()
    else
        FP:ToggleMainUI()
    end
end
_G.ForeverPort_OnAddonCompartmentClick = ForeverPort_OnAddonCompartmentClick

SLASH_FOREVERPORT1 = "/fp"
SLASH_FOREVERPORT2 = "/foreverport"
SlashCmdList["FOREVERPORT"] = function(msg)
    local cmd = str_lower(str_gsub(tostring(msg or ""), "^%s+", ""))
    cmd = str_gsub(cmd, "%s+$", "")
    if cmd == "" then
        FP:ToggleMainUI("network")
    elseif cmd == "oncall" or cmd == "runners" then
        FP:RequestOnCallSync(false)
        FP:ToggleMainUI("oncall")
    elseif cmd == "stats" or cmd == "top" or cmd == "graphs" then
        if FP.ToggleStatsUI then FP:ToggleStatsUI() else FP:ToggleMainUI() end
    elseif cmd == "afkstats" or cmd == "afk" then
        if FP.ToggleStatsUI then FP:ToggleStatsUI("afk") else FP:ToggleMainUI() end
    elseif cmd == "afkfree" then
        local s = FP:GetSettings()
        s.afkFreePorts = not (s.afkFreePorts ~= false)
        FP:SyncAfkHostingState(false)
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:RefreshMainUI()
        FP:RefreshHostBeaconPill()
        FP:Print("AFK While Hosting = Free Ports: " .. (s.afkFreePorts and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "guide" or cmd == "walkthrough" or cmd == "help" then
        FP:ShowWalkthrough(1, true)
    elseif cmd == "prompt" then
        local s = FP:GetSettings()
        s.promptHostOnInnEnter = not (s.promptHostOnInnEnter ~= false)
        if not s.promptHostOnInnEnter then
            FP:HideHostPromptToast()
        end
        FP:RefreshMainUI()
        FP:Print("Prompt to Host on Inn / Capital Entry: " .. (s.promptHostOnInnEnter and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "host" then
        FP:ToggleHosting()
    elseif cmd == "portal" or cmd == "portals" then
        FP:TogglePortalSelling()
    elseif cmd == "free" then
        local s = FP:GetSettings()
        s.feeMode = "FREE"
        s.feeCopper = 0
        if FP.hostingActive then FP:SendHostBeacon() end
        FP:Print("Listed rate set to |cff4cff88Free|r.")
        FP:RefreshMainUI()
    elseif cmd == "separate" or cmd == "minimap" then
        local db = FP:GetDB()
        local nextVal = not (db.settings.separateMinimapIcon == true)
        db.settings.separateMinimapIcon = nextVal
        db.separateMinimapIcon = nextVal
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
        FP:Print("Keep Separate Minimap Icon: " .. (nextVal and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
        FP:RefreshMainUI()
    elseif cmd == "beacon" then
        local s = FP:GetSettings()
        s.showHostBeacon = (s.showHostBeacon == false)
        FP:RefreshHostBeaconPill()
        FP:RefreshMainUI()
        FP:Print("On-Screen Host Beacon Pill: " .. (s.showHostBeacon and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "fullname" or cmd == "2ndname" then
        local s = FP:GetSettings()
        s.showSecondName = not (s.showSecondName == true)
        if FP.hostingActive then FP:SendHostBeacon() end
        if FP.portalSellerActive then FP:SendPortalSellerBeacon() end
        FP:RefreshMainUI()
        FP:RefreshLFGEmbedPanel()
        FP:Print("Show Full / 2nd Name: " .. (s.showSecondName and "|cff4cff88ON|r" or "|cff9bb3ccOFF (Single Name Only)|r"))
    elseif cmd == "status" or str_sub(cmd, 1, 7) == "bridges" or str_sub(cmd, 1, 6) == "bridge" then
        local s = FP:GetSettings()
        local sub = str_gsub(cmd, "^bridges?%s*", "")
        if sub == "sync" or sub == "refresh" then
            FP:SyncNetworkBridges(true)
        elseif sub == "lssn" or sub == "shared" then
            s.libSharedInterop = not (s.libSharedInterop ~= false)
            FP:SyncNetworkBridges(true)
        elseif sub == "magelink" then
            s.mageLinkInterop = not (s.mageLinkInterop ~= false)
            FP:SyncNetworkBridges(false)
        elseif sub == "portaxi" or sub == "ptx" then
            s.portaxiInterop = not (s.portaxiInterop ~= false)
            FP:SyncNetworkBridges(true)
        elseif sub == "portaltaxi" or sub == "ptaxi" then
            s.portalTaxiInterop = not (s.portalTaxiInterop ~= false)
            FP:SyncNetworkBridges(false)
        elseif sub == "liminal" or sub == "limpass" then
            s.limpassInterop = not (s.limpassInterop ~= false)
            FP:SyncNetworkBridges(true)
        elseif sub == "extra" then
            s.extraBridgesInterop = not (s.extraBridgesInterop ~= false)
            FP:SyncNetworkBridges(true)
        end
        local hostList = FP:GetLiveHostsSnapshot({})
        local innTxt = FP.currentInn and ((FP.Inns and FP.Inns:FormatInnLabel(FP.currentInn)) or FP.currentInn.name) or "None (Outside Official Inn)"
        FP:Print(str_format("v%s | Official Inn: |cff00aeff%s|r | Hosting: %s | Live Listings: |cfff5a623%d|r",
            tostring(FP.VERSION), tostring(innTxt), FP.hostingActive and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r", #hostList))
        FP:Print("Bridges: " .. FP:FormatBridgeStatusSummary())
        FP:RefreshMainUI()
    elseif cmd == "theme" then
        local s = FP:GetSettings()
        s.theme = (s.theme == "wow") and "navy" or "wow"
        FP:Print("Theme switched to: " .. (s.theme == "navy" and "|cff00aeffIllusoryBias Navy & Gold|r" or "|cfff5a623Standard WoW|r"))
        FP:RefreshMainUI()
        FP:RefreshLFGEmbedPanel()
        FP:RefreshHostBeaconPill()
        if FP.RefreshStatsUI then FP:RefreshStatsUI() end
        if FP.walkthroughFrame and FP.walkthroughFrame:IsShown() then
            FP:RefreshWalkthroughStep()
        end
    else
        FP:Print("Commands: |cfff5a623/fp|r (Network), |cfff5a623/fp status|r, |cfff5a623/fp bridges [sync|lssn|magelink|portaxi|portaltaxi|limpass]|r, |cfff5a623/fp oncall|r, |cfff5a623/fp guide|r, |cfff5a623/fp stats|r, |cfff5a623/fp afkstats|r, |cfff5a623/fp host|r, |cfff5a623/fp prompt|r, |cfff5a623/fp afkfree|r, |cfff5a623/fp free|r, |cfff5a623/fp beacon|r, |cfff5a623/fp fullname|r, |cfff5a623/fp theme|r.")
    end
end

-- ============================================================================
-- Unified 3-Tier _G.IllusoryBiasHub Minimap & Matrices Hub Registration
-- ============================================================================

if type(_G.IllusoryBiasHub) == "table" then
    if (not FP.IS_WOWENGINE_HOST) and type(_G.IllusoryBiasHub.RegisterAddon) == "function" then
        _G.IllusoryBiasHub:RegisterAddon("ForeverPort", {
            title = "ForeverPort Inn Network",
            icon = ICON_PATH,
            order = 30,
            isLoaded = function() return true end,
            onOpen = function() FP:ToggleMainUI("network") end,
            menuActions = {
                { label = "ForeverPort Network", fn = function() FP:ToggleMainUI("network") end },
                { label = "ForeverPort On-Call Runners", fn = function() FP:RequestOnCallSync(false); FP:ToggleMainUI("oncall") end },
                { label = "ForeverPort Guide (5 Steps)", fn = function() FP:ShowWalkthrough(1, true) end },
                { label = "ForeverPort Top-100 Stats", fn = function()
                    if FP.ToggleStatsUI then FP:ToggleStatsUI() else FP:ToggleMainUI() end
                end },
            },
            getMinimapDB = function() return FP:GetDB() end,
            showOwnButton = function() FP:ShowStandaloneMinimapButton() end,
            hideOwnButton = function() FP:HideStandaloneMinimapButton() end,
            isSeparateOptOut = function()
                local db = FP:GetDB()
                return type(db) == "table" and db.separateMinimapIcon == true
            end,
            setSeparateOptOut = function(v)
                local db = FP:GetDB()
                if type(db) == "table" then
                    db.separateMinimapIcon = v and true or false
                    if type(db.settings) == "table" then
                        db.settings.separateMinimapIcon = db.separateMinimapIcon
                    end
                end
                if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
                    _G.IllusoryBiasHub:RefreshMinimapButtons()
                end
                FP:RefreshMainUI()
            end,
        })
    end

    if type(_G.IllusoryBiasHub.RegisterMatrixCard) == "function" then
        _G.IllusoryBiasHub:RegisterMatrixCard("foreverport_network", {
            moduleId = "foreverport",
            order = 88,
            title = "ForeverPort Inn Network & Top-100 Stats",
            desc = "Arcane Host & Friend of Mage ~60-Inn Scroll network, two-way 1-5 Star ratings & visual graphs.",
            btn = "Open ForeverPort",
            isAvailable = function() return true end,
            fn = function() FP:ToggleMainUI("network") end,
        })
    end
end
