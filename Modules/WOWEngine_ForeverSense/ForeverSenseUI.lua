local addonName, NS = ...
-- ============================================================================
-- ForeverSenseUI.lua -- Universal Multi-Tracker Pill, Quick-Toggle Icon Strip,
-- Dynamic Per-Character Settings & 4-Step Guide (WoW: Forever 1.60.1 / 16001)
-- Features:
--   * Draggable HIGH-Strata Tracking Pill (SecureActionButton N-Way + Keybind)
--   * Docked Quick-Toggle Icon Strip Below Pill (shows ONLY character's trackers!)
--   * 0.00 ms Hidden/Dormant on characters with < 2 exclusive spell trackers
--   * Live Dual Theme (IllusoryBias Navy & Gold vs Standard WoW)
--   * Simple 4-Step Interactive Walkthrough (ForeverSenseGuideFrame + /fs guide)
-- ============================================================================

local FS = (type(NS) == "table" and NS.ForeverSense) or _G.ForeverSense
if type(FS) ~= "table" or FS._uiLoaded then
    return
end
FS._uiLoaded = true

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local GetTime = GetTime
local str_lower, str_find, str_format, str_gsub, str_match = string.lower, string.find, string.format, string.gsub, string.match
local math_floor, math_ceil, math_max, math_min, math_rad, math_cos, math_sin, math_deg, math_atan2 =
    math.floor, math.ceil, math.max, math.min, math.rad, math.cos, math.sin, math.deg, math.atan2
local tbl_insert = table.insert

local ICON_PATH = "Interface\\AddOns\\" .. (addonName or "ForeverSense") .. "\\Media\\ForeverSense-Icon"
local STRIP_MAX_POOL = 16
local STRIP_PER_ROW = 6
local STRIP_ICON_SZ = 22
local STRIP_GAP = 3
local STRIP_PAD = 5

-- ============================================================================
-- Dual Theme Helper (IllusoryBias Navy #0A192F & Gold #F5A623 vs Standard WoW)
-- ============================================================================

function FS:EnsureWOWEngineThemeListener()
    if self._weThemeListenerHooked then return end
    local we = self.wowEngineNS
    if type(we) == "table" and type(we.Theme) == "table" and type(we.Theme.RegisterListener) == "function" then
        self._weThemeListenerHooked = true
        pcall(we.Theme.RegisterListener, we.Theme, "ForeverSenseThemeSync", function()
            FS:RefreshAllUI()
        end)
    end
end

function FS:GetActiveTheme()
    self:EnsureWOWEngineThemeListener()
    if self.wowEngineNS then
        if type(self.wowEngineNS.Theme) == "table" and type(self.wowEngineNS.Theme.GetMode) == "function" then
            local okM, mode = pcall(self.wowEngineNS.Theme.GetMode, self.wowEngineNS.Theme)
            if okM and mode == "wow" then
                return "wow"
            elseif okM and mode == "default" then
                return "navy"
            end
        end
        if type(WOWEngineDB) == "table" then
            local rawTheme = WOWEngineDB.uiTheme
            if rawTheme == nil then rawTheme = WOWEngineDB.theme end
            if rawTheme ~= nil then
                local wt = str_lower(tostring(rawTheme))
                if str_find(wt, "wow", 1, true) or str_find(wt, "standard", 1, true) or str_find(wt, "questie", 1, true) then
                    return "wow"
                end
                return "navy"
            end
        end
    end
    local s = self:GetSettings()
    return (s.theme == "wow") and "wow" or "navy"
end

function FS:ToggleActiveTheme(quiet)
    local nextTheme = (self:GetActiveTheme() == "wow") and "navy" or "wow"
    local s = self:GetSettings()
    s.theme = nextTheme
    if self.wowEngineNS then
        if type(self.wowEngineNS.Theme) == "table" and type(self.wowEngineNS.Theme.SetMode) == "function" then
            pcall(self.wowEngineNS.Theme.SetMode, self.wowEngineNS.Theme, (nextTheme == "wow") and "wow" or "default")
        elseif type(WOWEngineDB) == "table" then
            if WOWEngineDB.uiTheme ~= nil or WOWEngineDB.theme == nil then
                WOWEngineDB.uiTheme = (nextTheme == "wow") and "wow" or "default"
            end
            if WOWEngineDB.theme ~= nil then
                WOWEngineDB.theme = (nextTheme == "wow") and "wow" or "default"
            end
        end
    end
    self:RefreshAllUI()
    if not quiet then
        self:Print("Theme: " .. (nextTheme == "navy" and "|cff00aeffIllusoryBias Navy & Gold|r" or "|cfff5a623Standard WoW|r"))
    end
    return nextTheme
end

function FS:ApplyThemeBackdrop(frame, kind)
    if not frame or not frame.SetBackdrop then return end
    local theme = self:GetActiveTheme()
    pcall(function()
        if kind == "panel" then
            frame:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 10,
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            if theme == "wow" then
                -- Questie Journey-grade Standard WoW recessed espresso pane (#100D0A / #59472F)
                frame:SetBackdropColor(0.063, 0.051, 0.039, 0.90)
                frame:SetBackdropBorderColor(0.349, 0.278, 0.184, 0.95)
            else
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
                -- Questie Journey-grade Standard WoW charcoal window (#16120E / #B89E5C)
                frame:SetBackdropColor(0.086, 0.071, 0.055, 0.96)
                frame:SetBackdropBorderColor(0.722, 0.620, 0.361, 1.00)
            else
                frame:SetBackdropColor(0.04, 0.10, 0.19, 0.97)
                frame:SetBackdropBorderColor(0.96, 0.65, 0.14, 1.0)
            end
        end
    end)
end

local function CreateThemedFrame(frameType, name, parent, extra)
    local tmpl = extra
    if BackdropTemplateMixin then
        tmpl = (tmpl and tmpl ~= "") and (tmpl .. ",BackdropTemplate") or "BackdropTemplate"
    end
    return CreateFrame(frameType, name, parent, tmpl)
end

local function LockSingleLine(fs)
    if not fs then return end
    if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
    if fs.SetNonSpaceWrap then pcall(fs.SetNonSpaceWrap, fs, false) end
    if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 1) end
end

local function CreateCheckbox(parent, x, y, label, onClick, labelWidth)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetWidth(tonumber(labelWidth) or 376)
    txt:SetJustifyH("LEFT")
    LockSingleLine(txt)
    txt:SetText(label)
    cb.labelFS = txt
    cb:SetScript("OnClick", function(selfCb)
        onClick(selfCb:GetChecked() == true)
    end)
    return cb
end

-- ============================================================================
-- Path B: Zero-Taint Draggable Tracking Pill + Docked Quick-Toggle Icon Strip
-- Strictly hidden (0.00 ms) whenever character has < 2 exclusive trackers!
-- ============================================================================

function FS:UpdateSecureSwapButton()
    local btn = self.swapBtn
    if not btn then return end
    if InCombatLockdown and InCombatLockdown() then
        self._pendingSecureRearm = true
        return
    end
    self._pendingSecureRearm = false
    local macroText = (type(self.GetSecureMacroText) == "function")
        and self:GetSecureMacroText()
        or ("/cast " .. tostring(self:GetNextSwapSpellName()))
    pcall(btn.SetAttribute, btn, "type1", "macro")
    pcall(btn.SetAttribute, btn, "macrotext1", macroText)
end

function FS:EnsureIconStrip(pill)
    if self.iconStrip then return self.iconStrip end
    local strip = CreateThemedFrame("Frame", "ForeverSenseIconStrip", pill)
    strip:SetPoint("TOP", pill, "BOTTOM", 0, -3)
    strip:SetSize(157, 32)
    strip:SetFrameStrata("HIGH")
    strip:EnableMouse(true)

    strip.btns = {}
    for i = 1, STRIP_MAX_POOL do
        local b = CreateFrame("Button", nil, strip)
        b:SetSize(STRIP_ICON_SZ, STRIP_ICON_SZ)

        local border = b:CreateTexture(nil, "BACKGROUND")
        border:SetPoint("TOPLEFT", -1, 1)
        border:SetPoint("BOTTOMRIGHT", 1, -1)
        border:SetColorTexture(0.96, 0.65, 0.14, 1.0)
        b.border = border

        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", -1, 1)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon = icon

        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(b)
        hl:SetColorTexture(1, 1, 1, 0.20)

        b:SetScript("OnClick", function(selfB)
            if selfB._trackerKey then
                FS:ToggleTrackerEnabled(selfB._trackerKey, false)
            end
        end)
        b:SetScript("OnEnter", function(selfB)
            if not GameTooltip or not selfB._trackerRec then return end
            local rec = selfB._trackerRec
            local isSel = FS:IsTrackerSelected(rec.key)
            local isAct = (FS.activeKey == rec.key)
            local enabledCount = #(FS:GetEnabledTrackers())
            GameTooltip:SetOwner(selfB, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("|cff00aeff" .. tostring(rec.name) .. "|r")
            if isAct and isSel then
                GameTooltip:AddLine("|cff4cff88IN CYCLE -- Currently Active|r", 0.3, 1.0, 0.5)
                GameTooltip:AddLine("Click to remove from rotation", 0.96, 0.78, 0.35)
            elseif isSel then
                GameTooltip:AddLine("|cfff5a623IN CYCLE|r -- Click to remove", 0.96, 0.78, 0.35)
            else
                GameTooltip:AddLine("|cff9bb3ccOFF (Excluded)|r -- Click to add to cycle", 0.85, 0.92, 1.0)
            end
            GameTooltip:AddLine(str_format("Active Rotation: %d tracker(s) enabled", enabledCount), 0.75, 0.85, 0.95)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        b:Hide()
        strip.btns[i] = b
    end

    strip:Hide()
    self.iconStrip = strip
    return strip
end

function FS:RefreshIconStrip()
    local pill = self.pillFrame
    if not pill then return end
    local strip = self:EnsureIconStrip(pill)
    local s = self:GetSettings()
    local avail = self.availableTrackers or {}
    local showStrip = self:IsEligible() and pill:IsShown() and (s.showIconStrip ~= false) and (s.stripCollapsed ~= true) and (#avail >= 2)

    if not showStrip then
        strip:Hide()
        return
    end

    self:ApplyThemeBackdrop(strip, "panel")
    local count = math_min(#avail, STRIP_MAX_POOL)
    local cols = math_min(count, STRIP_PER_ROW)
    local rows = math_ceil(count / STRIP_PER_ROW)
    local stripW = (cols * STRIP_ICON_SZ) + ((cols - 1) * STRIP_GAP) + (STRIP_PAD * 2)
    local stripH = (rows * STRIP_ICON_SZ) + ((rows - 1) * STRIP_GAP) + (STRIP_PAD * 2)
    strip:SetSize(stripW, stripH)

    for i = 1, STRIP_MAX_POOL do
        local b = strip.btns[i]
        local rec = (i <= count) and avail[i] or nil
        if rec then
            b._trackerKey = rec.key
            b._trackerRec = rec
            local rIdx = math_floor((i - 1) / STRIP_PER_ROW)
            local cIdx = (i - 1) % STRIP_PER_ROW
            local x = STRIP_PAD + cIdx * (STRIP_ICON_SZ + STRIP_GAP)
            local y = -STRIP_PAD - rIdx * (STRIP_ICON_SZ + STRIP_GAP)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", strip, "TOPLEFT", x, y)
            b.icon:SetTexture(rec.icon)

            local isSel = self:IsTrackerSelected(rec.key)
            local isAct = (self.activeKey == rec.key)
            if isAct and isSel then
                -- Currently active in cycle: full brightness + bright Cyan highlight border
                b.icon:SetAlpha(1.0)
                if b.icon.SetDesaturated then pcall(b.icon.SetDesaturated, b.icon, false) end
                b.border:SetColorTexture(0.00, 0.85, 1.00, 1.00)
            elseif isSel then
                -- Enabled in cycle: full brightness + crisp Gold border
                b.icon:SetAlpha(1.0)
                if b.icon.SetDesaturated then pcall(b.icon.SetDesaturated, b.icon, false) end
                b.border:SetColorTexture(0.96, 0.65, 0.14, 1.00)
            else
                -- Excluded (OFF): dimmed & desaturated + subtle muted border
                b.icon:SetAlpha(0.38)
                if b.icon.SetDesaturated then pcall(b.icon.SetDesaturated, b.icon, true) end
                b.border:SetColorTexture(0.22, 0.28, 0.36, 0.70)
            end
            b:Show()
        else
            b._trackerKey = nil
            b._trackerRec = nil
            b:Hide()
        end
    end
    strip:Show()
end

function FS:EnsureTrackingPill()
    if self.pillFrame then return self.pillFrame end
    local f = CreateThemedFrame("Frame", "ForeverSensePillFrame", UIParent)
    f:SetSize(232, 44)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)

    local pos = self:GetSettings().pillPos
    f:SetPoint(pos.point or "CENTER", UIParent, pos.point or "CENTER", tonumber(pos.x) or 0, tonumber(pos.y) or -170)

    local function SavePillPos()
        local p, _, _, x, y = f:GetPoint(1)
        local s = FS:GetSettings()
        s.pillPos = { point = p or "CENTER", x = math_floor((x or 0) + 0.5), y = math_floor((y or -170) + 0.5) }
    end

    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF)
        if not FS:GetSettings().pillLocked then selfF:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(selfF)
        selfF:StopMovingOrSizing()
        SavePillPos()
    end)

    -- Hardware-Safe SecureActionButtonTemplate (Left-Click & Bindings.xml Keybind -> pure /cast!)
    local swapBtn = CreateFrame("Button", "ForeverSenseSwapBtn", f, "SecureActionButtonTemplate")
    swapBtn:SetSize(180, 36)
    swapBtn:SetPoint("TOPLEFT", 4, -4)
    swapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    swapBtn:RegisterForDrag("LeftButton")
    swapBtn:SetScript("OnDragStart", function()
        if not FS:GetSettings().pillLocked then f:StartMoving() end
    end)
    swapBtn:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        SavePillPos()
    end)
    swapBtn:SetScript("PostClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            FS:TogglePause(false)
        elseif mouseBtn == "MiddleButton" then
            FS:ToggleSettingsFrame()
        else
            if FS.ClearManualOverride then
                FS:ClearManualOverride()
            end
            local iv = tonumber(FS:GetSettings().intervalSecs) or FS.DEFAULT_INTERVAL
            FS.nextSwapAt = GetTime() + iv
            if C_Timer and C_Timer.After then
                C_Timer.After(0.15, function()
                    FS:DiscoverTrackers(false)
                    FS:UpdateSecureSwapButton()
                    FS:RefreshPill()
                end)
            end
        end
    end)

    local hl = swapBtn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(swapBtn)
    hl:SetColorTexture(1, 1, 1, 0.10)

    local icon = swapBtn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", 4, 2)
    icon:SetTexture(FS.MINING_ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon

    local line1 = swapBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    line1:SetPoint("TOPLEFT", 34, -2)
    line1:SetWidth(142)
    line1:SetJustifyH("LEFT")
    LockSingleLine(line1)
    f.line1 = line1

    local line2 = swapBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line2:SetPoint("TOPLEFT", 34, -17)
    line2:SetWidth(142)
    line2:SetJustifyH("LEFT")
    LockSingleLine(line2)
    f.line2 = line2

    local barBg = swapBtn:CreateTexture(nil, "BACKGROUND")
    barBg:SetPoint("BOTTOMLEFT", 34, 2)
    barBg:SetSize(140, 4)
    barBg:SetColorTexture(0.08, 0.16, 0.28, 0.90)
    f.barBg = barBg

    local barFill = swapBtn:CreateTexture(nil, "ARTWORK")
    barFill:SetPoint("TOPLEFT", barBg, "TOPLEFT", 0, 0)
    barFill:SetSize(2, 4)
    barFill:SetColorTexture(0.96, 0.65, 0.14, 0.95)
    f.barFill = barFill

    swapBtn:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        local enabled = FS:GetEnabledTrackers()
        local lockedRec = (#enabled == 1) and enabled[1] or nil
        local preArmPvP, pvpHumRec = false, nil
        if type(FS.ShouldPreArmHunterPvPHumanoids) == "function" then
            preArmPvP, pvpHumRec = FS:ShouldPreArmHunterPvPHumanoids()
        end
        GameTooltip:SetOwner(selfB, "ANCHOR_TOP")
        GameTooltip:AddLine("|cff00aeffForeverSense|r |cfff5a623v" .. FS.VERSION .. "|r")
        GameTooltip:AddLine("Active: " .. (FS.activeTracker and ("|cff4cff88" .. tostring(FS.activeTracker.name) .. "|r") or "|cff9bb3ccNone|r"), 1, 1, 1)
        GameTooltip:AddLine(str_format("Rotation: %d/%d trackers enabled (%s)", #enabled, #(FS.availableTrackers or {}), FS:FormatPauseLabel(FS.pauseReason)), 0.85, 0.92, 1.0)
        if type(FS.IsPlayerHunter) == "function" and FS:IsPlayerHunter() then
            if FS._pvpBlockedAlert then
                GameTooltip:AddLine("Hunter PvP: |cfff5a623PvP! Click Pill / Keybind for Track Humanoids|r", 0.96, 0.78, 0.35)
            elseif FS._pvpHumanoidsLockActive then
                GameTooltip:AddLine("Hunter PvP: |cff4cff88ACTIVE (Track Humanoids Held in Combat)|r", 0.3, 1.0, 0.5)
            elseif FS._pendingPvPHumanoids then
                GameTooltip:AddLine("Hunter PvP: |cfff5a623QUEUED (Track Humanoids After Cast)|r", 0.96, 0.78, 0.35)
            elseif FS:GetSettings().hunterPvPHumanoids ~= false then
                local hasHum = (type(FS.GetHunterHumanoidsTracker) == "function" and FS:GetHunterHumanoidsTracker() ~= nil)
                GameTooltip:AddLine("Hunter PvP Auto-Humanoids: " .. (hasHum and "|cff4cff88ON|r (BGs, Arenas, Duels & World PvP)" or "|cff9bb3ccON (Learn Track Humanoids at Lvl 10)|r"), 0.85, 0.92, 1.0)
            else
                GameTooltip:AddLine("Hunter PvP Auto-Humanoids: |cff9bb3ccOFF (/fs pvp to enable)|r", 0.75, 0.82, 0.92)
            end
        end
        if preArmPvP and pvpHumRec then
            GameTooltip:AddLine("Left-Click: Activate PvP Humanoids (/cast !" .. tostring(pvpHumRec.name) .. ")", 0.96, 0.78, 0.35)
        elseif lockedRec then
            local actionVerb = (FS.activeKey == lockedRec.key) and "Re-Apply Locked Tracker" or "Activate Locked Tracker"
            GameTooltip:AddLine("Left-Click: " .. actionVerb .. " (/cast " .. tostring(lockedRec.name) .. ")", 0.4, 1.0, 0.6)
        else
            GameTooltip:AddLine("Left-Click: Cycle Next (/cast " .. FS:GetNextSwapSpellName() .. ")", 0.4, 1.0, 0.6)
        end
        GameTooltip:AddLine("Right-Click: Pause / Resume Auto-Cycle", 0.96, 0.78, 0.35)
        GameTooltip:AddLine("Drag: Move Pill  |  v/^: Toggle Icons  |  ?: Settings", 0.75, 0.82, 0.92)
        GameTooltip:Show()
    end)
    swapBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- Tiny Chevron Button to Collapse / Expand Quick Icon Strip Below Pill (20x22 at x=186)
    local stripBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    stripBtn:SetSize(20, 22)
    stripBtn:SetPoint("TOPLEFT", 186, -11)
    stripBtn:SetText("v")
    stripBtn:SetScript("OnClick", function()
        local s = FS:GetSettings()
        if s.showIconStrip == false then
            s.showIconStrip = true
            s.stripCollapsed = false
        else
            s.stripCollapsed = not (s.stripCollapsed == true)
        end
        FS:RefreshPill()
    end)
    stripBtn:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfB, "ANCHOR_TOP")
        GameTooltip:AddLine("Show / Hide Quick Tracker Icon Strip", 0.85, 0.92, 1.0)
        GameTooltip:Show()
    end)
    stripBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.stripBtn = stripBtn

    -- Compact Settings / Guide Button (20x22 at x=208)
    local gearBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    gearBtn:SetSize(20, 22)
    gearBtn:SetPoint("TOPLEFT", 208, -11)
    gearBtn:SetText("?")
    gearBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    gearBtn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            FS:ShowGuide(1, true)
        else
            FS:ToggleSettingsFrame()
        end
    end)
    gearBtn:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfB, "ANCHOR_TOP")
        GameTooltip:AddLine("Left-Click: ForeverSense Settings (/fs)", 0.85, 0.92, 1.0)
        GameTooltip:AddLine("Right-Click: 4-Step Quick-Start Guide (/fs guide)", 0.96, 0.78, 0.35)
        GameTooltip:Show()
    end)
    gearBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    self.swapBtn = swapBtn
    self.pillFrame = f
    self:EnsureIconStrip(f)
    self:UpdateSecureSwapButton()
    f:Hide()
    return f
end

function FS:RefreshPill()
    local s = self:GetSettings()
    local shouldShow = (self:IsEligible() or self._pvpBlockedAlert == true) and (s.showPill ~= false)
    if not shouldShow then
        if self.pillFrame and self.pillFrame:IsShown() then
            if not (InCombatLockdown and InCombatLockdown()) then
                self.pillFrame:Hide()
            end
        end
        if self.iconStrip then self.iconStrip:Hide() end
        return
    end

    local f = self:EnsureTrackingPill()
    self:ApplyThemeBackdrop(f, "window")
    self:UpdateSecureSwapButton()

    if not f:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
        f:Show()
    end

    local act = self.activeTracker
    if act then
        f.icon:SetTexture(act.icon)
        local colorHex = (act.spellID == self.FIND_HERBS_ID) and "|cff4cff88" or ((act.spellID == self.FIND_MINERALS_ID) and "|cfff5a623" or "|cff00aeff")
        f.line1:SetText(colorHex .. tostring(act.name) .. "|r")
    else
        f.icon:SetTexture(ICON_PATH)
        f.line1:SetText("|cff9bb3ccTracking Off|r")
    end

    if f.stripBtn then
        local expanded = (s.showIconStrip ~= false) and (s.stripCollapsed ~= true)
        f.stripBtn:SetText(expanded and "^" or "v")
    end

    local reason = self.pauseReason
    if reason == nil then
        local iv = math_max(1, tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL)
        local rem = math_max(0, (self.nextSwapAt or 0) - GetTime())
        local frac = math_max(0.02, math_min(1.0, 1.0 - (rem / iv)))
        local nxt = self:GetNextEnabledTracker()
        local nextShort = (nxt and nxt.short) or "Next"
        f.line2:SetText(str_format("|cff4cff88Auto %.0fs|r -> %s", math_max(1, math_floor(rem + 0.9)), nextShort))
        f.barFill:SetWidth(math_max(2, math_floor(140 * frac)))
        if act and act.spellID == self.FIND_HERBS_ID then
            f.barFill:SetColorTexture(0.20, 0.85, 0.45, 0.95)
        else
            f.barFill:SetColorTexture(0.96, 0.65, 0.14, 0.95)
        end
        f.barBg:Show()
        f.barFill:Show()
    elseif reason == "PVP_ALERT" then
        f.line2:SetText("|cfff5a623PvP! Track Humanoids|r")
        f.barBg:Hide()
        f.barFill:Hide()
    elseif reason == "PVP_HUMANOIDS" then
        f.line2:SetText("|cff4cff88PvP: Track Humanoids|r")
        f.barBg:Hide()
        f.barFill:Hide()
    elseif reason == "PVP_QUEUED" then
        f.line2:SetText("|cfff5a623PvP: Queued (Casting)|r")
        f.barBg:Hide()
        f.barFill:Hide()
    elseif reason == "SINGLE_LOCK" then
        local enabled = self:GetEnabledTrackers()
        local lockedRec = enabled[1]
        if lockedRec and self.activeKey == lockedRec.key then
            f.line2:SetText("|cff4cff88Single Tracker Locked|r")
        elseif lockedRec then
            f.line2:SetText("|cfff5a623Click or Wait: " .. tostring(lockedRec.short) .. "|r")
        else
            f.line2:SetText("|cfff5a623" .. self:FormatPauseLabel(reason) .. "|r")
        end
        f.barBg:Hide()
        f.barFill:Hide()
    else
        f.line2:SetText("|cfff5a623" .. self:FormatPauseLabel(reason) .. "|r")
        f.barBg:Hide()
        f.barFill:Hide()
    end

    self:RefreshIconStrip()
end

function FS:ResetPillPosition()
    local s = self:GetSettings()
    s.pillPos = { point = "CENTER", x = 0, y = -170 }
    if self.pillFrame and not (InCombatLockdown and InCombatLockdown()) then
        self.pillFrame:ClearAllPoints()
        self.pillFrame:SetPoint("CENTER", UIParent, "CENTER", 0, -170)
    end
    self:Print("Tracking pill position reset to center.")
end

-- ============================================================================
-- ForeverSense Settings Window (460 x 496, HIGH Strata, Dual Theme, 0 Overlaps)
-- Dynamically mirrors THIS character's discovered exclusive spell trackers!
-- ============================================================================

local MAX_SETTINGS_TRACKER_CBS = 10

function FS:EnsureSettingsFrame()
    if self.settingsFrame then return self.settingsFrame end
    local f = CreateThemedFrame("Frame", "ForeverSenseSettingsFrame", UIParent)
    f:SetSize(460, 496)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 16)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverSenseSettingsFrame") end

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", 14, -10)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetWidth(296)
    title:SetJustifyH("LEFT")
    LockSingleLine(title)
    title:SetText("|cff00aeffForeverSense|r |cfff5a623v" .. self.VERSION .. "|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local guideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    guideBtn:SetSize(72, 22)
    guideBtn:SetPoint("TOPRIGHT", -34, -8)
    guideBtn:SetText("|cfff5a623? Guide|r")
    guideBtn:SetScript("OnClick", function() FS:ShowGuide(1, true) end)

    local statusLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusLbl:SetPoint("TOPLEFT", 14, -42)
    statusLbl:SetWidth(432)
    statusLbl:SetHeight(28)
    statusLbl:SetJustifyH("LEFT")
    statusLbl:SetJustifyV("TOP")
    f.statusLbl = statusLbl

    -- Inner Panel (432 x 378 at y = -74..-452)
    local panel = CreateThemedFrame("Frame", nil, f)
    panel:SetPoint("TOPLEFT", 14, -74)
    panel:SetPoint("BOTTOMRIGHT", -14, 44)
    f.panel = panel

    local c = {}
    f.ctrl = c

    -- Section A: Dynamic Per-Character Tracker Selection (2 columns x 5 rows, y = -8..-132)
    local trkHdr = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    trkHdr:SetPoint("TOPLEFT", 12, -8)
    trkHdr:SetWidth(408)
    trkHdr:SetJustifyH("LEFT")
    LockSingleLine(trkHdr)
    trkHdr:SetText("|cfff5a623This Character's Trackers (Checked = Included in Cycle):|r")

    c.trackerCBs = {}
    for i = 1, MAX_SETTINGS_TRACKER_CBS do
        local col = (i - 1) % 2
        local row = math_floor((i - 1) / 2)
        local x = (col == 0) and 10 or 220
        local y = -24 - row * 22
        local cb = CreateCheckbox(panel, x, y, "", function()
            if cb._trackerKey then
                FS:ToggleTrackerEnabled(cb._trackerKey, false)
            end
        end, 178)
        cb:SetSize(20, 20)
        cb:Hide()
        c.trackerCBs[i] = cb
    end

    c.noTrackersLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.noTrackersLbl:SetPoint("TOPLEFT", 14, -34)
    c.noTrackersLbl:SetWidth(404)
    c.noTrackersLbl:SetJustifyH("LEFT")
    c.noTrackersLbl:Hide()

    -- Section B: Auto-Cycle, Hunter PvP & Safety Settings (y = -140..-345)
    c.cbAutoCycle = CreateCheckbox(panel, 10, -140, "Enable Smart Auto-Cycle (9 Safety Pause Gates)", function(v)
        FS:SetAutoCycle(v, false)
    end, 376)

    local ivLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ivLbl:SetPoint("TOPLEFT", 14, -172)
    ivLbl:SetWidth(94)
    ivLbl:SetJustifyH("LEFT")
    LockSingleLine(ivLbl)
    ivLbl:SetText("Swap Interval:")

    local ivPresets = { 2, 3, 5, 7, 10 }
    c.ivBtns = {}
    for i, sec in ipairs(ivPresets) do
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetSize(44, 22)
        b:SetPoint("TOPLEFT", 112 + (i - 1) * 50, -168)
        b:SetText(tostring(sec) .. "s")
        b._sec = sec
        b:SetScript("OnClick", function() FS:SetInterval(sec, false) end)
        c.ivBtns[i] = b
    end

    c.cbShowStrip = CreateCheckbox(panel, 10, -196, "Show Quick Icon Toggle Strip Below Pill", function(v)
        FS:GetSettings().showIconStrip = v
        if v then FS:GetSettings().stripCollapsed = false end
        FS:RefreshPill()
    end, 376)

    c.cbPauseCity = CreateCheckbox(panel, 10, -221, "Pause Auto-Cycle in Major Cities / Inns (Rested)", function(v)
        FS:GetSettings().pauseInCity = v
        FS:SyncCycleTicker()
        FS:RefreshAllUI()
    end, 376)

    c.cbPauseInst = CreateCheckbox(panel, 10, -246, "Pause Auto-Cycle Inside Dungeons / Raids / BGs", function(v)
        FS:GetSettings().pauseInInstance = v
        FS:SyncCycleTicker()
        FS:RefreshAllUI()
    end, 376)

    c.cbHunterPvP = CreateCheckbox(panel, 10, -271, "Hunter PvP Combat: Auto-Cast Track Humanoids", function(v)
        FS:SetHunterPvPHumanoids(v, false)
    end, 376)
    c.cbHunterPvP:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfB, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|cff00aeffHunter PvP Auto-Track Humanoids|r", 1, 1, 1)
        GameTooltip:AddLine("Automatically activates Track Humanoids (19883) whenever a Hunter enters PvP combat (Battlegrounds, Arenas, Duels, or World PvP vs enemy players) if not already active.", 0.85, 0.92, 1.0, true)
        GameTooltip:AddLine("Never interrupts Aimed Shot / Volley / Mend Pet casts, never breaks Feign Death, skips plain PvE mobs, and restores your PvE tracking state when combat ends!", 0.4, 1.0, 0.6, true)
        GameTooltip:Show()
    end)
    c.cbHunterPvP:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    c.cbShowPill = CreateCheckbox(panel, 10, -296, "Show Draggable Pill", function(v)
        FS:GetSettings().showPill = v
        FS:RefreshPill()
    end, 174)

    c.cbLockPill = CreateCheckbox(panel, 220, -296, "Lock Pill Position", function(v)
        FS:GetSettings().pillLocked = v
    end, 174)

    c.cbSeparate = CreateCheckbox(panel, 10, -321, "Keep Separate Standalone Minimap Icon", function(v)
        local db = FS:GetDB()
        db.settings.separateMinimapIcon = v
        db.separateMinimapIcon = v
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
    end, 376)

    c.btnPause = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    c.btnPause:SetSize(130, 24)
    c.btnPause:SetPoint("TOPLEFT", 12, -348)
    c.btnPause:SetScript("OnClick", function() FS:TogglePause(false) end)

    c.btnTheme = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    c.btnTheme:SetSize(152, 24)
    c.btnTheme:SetPoint("TOPLEFT", 150, -348)
    c.btnTheme:SetScript("OnClick", function()
        FS:ToggleActiveTheme(true)
    end)

    local btnReset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnReset:SetSize(110, 24)
    btnReset:SetPoint("TOPLEFT", 310, -348)
    btnReset:SetText("Reset Pill")
    btnReset:SetScript("OnClick", function() FS:ResetPillPosition() end)

    local keyHint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    keyHint:SetPoint("BOTTOMLEFT", 14, 16)
    keyHint:SetWidth(346)
    keyHint:SetJustifyH("LEFT")
    LockSingleLine(keyHint)
    keyHint:SetText("Keybind: ESC -> Options -> Keybindings -> ForeverSense")

    local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFoot:SetSize(74, 22)
    closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
    closeFoot:SetText("Close")
    closeFoot:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    self.settingsFrame = f
    return f
end

function FS:RefreshSettingsFrame()
    local f = self.settingsFrame
    if not f or not f:IsShown() then return end
    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.panel, "panel")
    local s = self:GetSettings()
    local c = f.ctrl
    local avail = self.availableTrackers or {}
    local enabled = self:GetEnabledTrackers()

    if self:IsEligible() then
        local actTxt = self.activeTracker and ("|cff4cff88" .. tostring(self.activeTracker.name) .. "|r") or "|cff9bb3ccNone|r"
        local pvpTag = ""
        if type(self.IsPlayerHunter) == "function" and self:IsPlayerHunter() then
            pvpTag = "  |  Hunter PvP: " .. ((s.hunterPvPHumanoids ~= false) and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r")
        end
        f.statusLbl:SetText(str_format(
            "|cff4cff88Active:|r %d exclusive trackers discovered (%d in cycle)  |  Now: %s\nStatus: |cff00aeff%s|r%s",
            #avail, #enabled, actTxt, self:FormatPauseLabel(self.pauseReason), pvpTag
        ))
    else
        f.statusLbl:SetText(str_format(
            "|cfff5a623Dormant (0.00 ms CPU):|r Discovered %d exclusive spell tracker(s) (needs 2+).\nForeverSense wakes automatically as soon as this character learns a 2nd tracker!",
            #avail
        ))
    end

    if #avail == 0 then
        c.noTrackersLbl:SetText("No exclusive tracking spells known on this character yet.")
        c.noTrackersLbl:Show()
    else
        c.noTrackersLbl:Hide()
    end

    for i = 1, MAX_SETTINGS_TRACKER_CBS do
        local cb = c.trackerCBs[i]
        local rec = avail[i]
        if rec then
            cb._trackerKey = rec.key
            cb:SetChecked(self:IsTrackerSelected(rec.key))
            local tag = (self.activeKey == rec.key) and " |cff4cff88*|r" or ""
            cb.labelFS:SetText(tostring(rec.name) .. tag)
            cb:Show()
        else
            cb._trackerKey = nil
            cb:Hide()
        end
    end

    c.cbAutoCycle:SetChecked(s.autoCycle == true)
    c.cbShowStrip:SetChecked(s.showIconStrip ~= false)
    c.cbPauseCity:SetChecked(s.pauseInCity ~= false)
    c.cbPauseInst:SetChecked(s.pauseInInstance ~= false)
    if c.cbHunterPvP then
        c.cbHunterPvP:SetChecked(s.hunterPvPHumanoids ~= false)
    end
    c.cbShowPill:SetChecked(s.showPill ~= false)
    c.cbLockPill:SetChecked(s.pillLocked == true)
    c.cbSeparate:SetChecked(s.separateMinimapIcon == true)

    local curIv = tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL
    for _, b in ipairs(c.ivBtns) do
        b:SetText((b._sec == curIv) and ("|cff00aeff" .. tostring(b._sec) .. "s|r") or (tostring(b._sec) .. "s"))
    end

    if s.autoCycle ~= true then
        c.btnPause:SetText("|cff4cff88Enable Auto-Cycle|r")
    elseif self.userPaused then
        c.btnPause:SetText("|cff4cff88Resume Cycle|r")
    else
        c.btnPause:SetText("|cfff5a623Pause Cycle|r")
    end
    c.btnTheme:SetText(self:GetActiveTheme() == "navy" and "Theme: Navy & Gold" or "Theme: Standard WoW")
end

function FS:ToggleSettingsFrame()
    self:DiscoverTrackers(false)
    local f = self:EnsureSettingsFrame()
    if f:IsShown() then
        f:Hide()
        return
    end
    f:Show()
    if f.Raise then f:Raise() end
    self:RefreshSettingsFrame()
    self:MaybeShowFirstOpenGuide()
end

-- ============================================================================
-- FU-110: Simple 4-Step Interactive Walkthrough (ForeverSenseGuideFrame)
-- ============================================================================

local FS_GUIDE_STEPS = {
    {
        title = "Universal Multi-Tracker Auto-Discovery",
        heading = "|cff4cff881. Auto-Discovers ALL Exclusive Spell Trackers|r",
        body = "ForeverSense automatically detects EVERY mutually-exclusive tracking spell on each character:\n\n"
            .. "|cff00aeff- Gathering + Class + Racial:|r Find Minerals, Find Herbs, Hunter Track Beasts/Humanoids/Undead/Hidden/Elementals/Demons/Giants/Dragonkin, Undead Track Undead, Paladin Sense Undead, Warlock Sense Demons, Dwarf Find Treasure & Druid Cat Track Humanoids!\n"
            .. "|cfff5a623- 0.00 ms Dormant Otherwise:|r Stays completely hidden on alts with 0-1 trackers and wakes automatically when you learn a 2nd!",
    },
    {
        title = "Quick-Toggle Icon Strip Below the Pill",
        heading = "|cfff5a6232. Customize Your Combo With 1 Click Below the Pill|r",
        body = "The sleek icon strip docked below the pill shows ONLY the trackers known by this character (saved per alt!):\n\n"
            .. "|cff4cff88- Cyan Border:|r Currently Active in cycle  |  |cfff5a623Gold Border:|r Enabled in cycle  |  |cff9bb3ccDimmed:|r Excluded.\n"
            .. "|cff00aeff- Any Combo Works:|r Click icons to build Beasts + Humanoids + Herbs, Minerals + Herbs + Beasts, or Track Undead + Herbs -- click v/^ anytime to tuck the strip!",
    },
    {
        title = "9 Safety Gates, Hunter PvP & Keybind",
        heading = "|cff00aeff3. Smart Auto-Cycle, Hunter PvP & Keybind|r",
        body = "Auto-Cycle rotates round-robin every 2-10s (default 3s) and pauses automatically in Combat, Gathering/Casting, Looting, Flight Paths, Dead, Feign Death, AFK, Instances & Rested Cities.\n\n"
            .. "|cff4cff88- Hunter PvP Auto-Humanoids:|r Automatically casts Track Humanoids when a Hunter enters PvP combat (BGs, Arenas, Duels & World PvP) without interrupting Aimed Shot or Feign Death!\n"
            .. "|cfff5a623- 1-Click & Keybind:|r Left-Click pill (or bind ForeverSense in Keybindings) to cycle via zero-taint /cast; Right-Click pauses/resumes!",
    },
    {
        title = "Slash Commands, Dual Themes & Ready to Farm!",
        heading = "|cfff5a6234. Slash Commands & Dual Visual Themes|r",
        body = "Switch live between IllusoryBias Navy & Gold and Standard WoW themes anytime (auto-synced with WOWEngine).\n\n"
            .. "|cfff5a623Core Slash Commands:|r\n"
            .. "|cff00aeff/fs|r (Settings)  |  |cff00aeff/fs toggle|r (Pause/Resume)  |  |cff00aeff/fs pvp|r (Hunter PvP Toggle)\n"
            .. "|cff00aeff/fs strip|r (Icon Strip)  |  |cff00aeff/fs interval 4|r (2-10s)  |  |cff00aeff/fs guide|r",
    },
}

local function CloseSenseGuide(f, saveCheck)
    if not f then return end
    if saveCheck and f.cbDontShow and f.cbDontShow:GetChecked() == true then
        FS:GetSettings().guideSeen = true
    end
    f:Hide()
end

function FS:EnsureGuideFrame()
    if self.guideFrame then return self.guideFrame end
    local f = CreateThemedFrame("Frame", "ForeverSenseGuideFrame", UIParent)
    f:SetSize(520, 368)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 22)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverSenseGuideFrame") end

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", 14, -12)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 48, -12)
    title:SetWidth(420)
    title:SetJustifyH("LEFT")
    title:SetText("|cff00aeffForeverSense|r |cfff5a623Quick-Start Guide|r")

    local stepSub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepSub:SetPoint("TOPLEFT", 48, -32)
    stepSub:SetWidth(420)
    stepSub:SetJustifyH("LEFT")
    f.stepSub = stepSub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() CloseSenseGuide(f, true) end)

    f.pips = {}
    for i = 1, 4 do
        local pip = f:CreateTexture(nil, "ARTWORK")
        pip:SetSize(116, 6)
        pip:SetPoint("TOPLEFT", 14 + (i - 1) * 126, -54)
        pip:SetColorTexture(0.18, 0.32, 0.48, 0.65)
        f.pips[i] = pip
    end

    local panel = CreateThemedFrame("Frame", nil, f)
    panel:SetPoint("TOPLEFT", 14, -68)
    panel:SetPoint("BOTTOMRIGHT", -14, 80)
    f.panel = panel

    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 14, -12)
    heading:SetWidth(464)
    heading:SetJustifyH("LEFT")
    f.heading = heading

    local body = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 14, -40)
    body:SetWidth(464)
    body:SetHeight(136)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    f.body = body

    local btnSettings = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnSettings:SetSize(156, 24)
    btnSettings:SetPoint("TOPLEFT", 14, -184)
    btnSettings:SetText("|cff00aeffOpen Settings|r")
    btnSettings:SetScript("OnClick", function()
        CloseSenseGuide(f, true)
        FS:ToggleSettingsFrame()
    end)
    f.btnSettings = btnSettings

    local btnToggle = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnToggle:SetSize(164, 24)
    btnToggle:SetPoint("TOPLEFT", 180, -184)
    btnToggle:SetText("|cff4cff88Toggle Auto-Cycle|r")
    btnToggle:SetScript("OnClick", function()
        FS:TogglePause(false)
    end)
    f.btnToggle = btnToggle

    local cb = CreateCheckbox(f, 12, -296, "Don't show automatically again", function(v)
        FS:GetSettings().guideSeen = (v == true)
    end)
    f.cbDontShow = cb

    local counter = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    counter:SetPoint("TOPRIGHT", -16, -301)
    counter:SetWidth(96)
    counter:SetJustifyH("RIGHT")
    f.counter = counter

    local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    skipBtn:SetSize(80, 24)
    skipBtn:SetPoint("TOPLEFT", 14, -330)
    skipBtn:SetText("Skip")
    skipBtn:SetScript("OnClick", function() CloseSenseGuide(f, true) end)

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(92, 24)
    backBtn:SetPoint("TOPLEFT", 308, -330)
    backBtn:SetText("< Back")
    backBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur > 1 then f._step = cur - 1; FS:RefreshGuideStep() end
    end)
    f.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(96, 24)
    nextBtn:SetPoint("TOPLEFT", 410, -330)
    nextBtn:SetText("Next >")
    nextBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur < #FS_GUIDE_STEPS then f._step = cur + 1; FS:RefreshGuideStep() else CloseSenseGuide(f, true) end
    end)
    f.nextBtn = nextBtn

    f._step = 1
    f:Hide()
    self.guideFrame = f
    return f
end

function FS:RefreshGuideStep()
    local f = self.guideFrame
    if not f then return end
    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.panel, "panel")
    local step = math_max(1, math_min(#FS_GUIDE_STEPS, tonumber(f._step) or 1))
    f._step = step
    local info = FS_GUIDE_STEPS[step]
    f.stepSub:SetText(str_format("Step %d of %d -- %s", step, #FS_GUIDE_STEPS, tostring(info.title)))
    f.counter:SetText(str_format("|cfff5a623Step %d of %d|r", step, #FS_GUIDE_STEPS))
    f.heading:SetText(info.heading)
    f.body:SetText(info.body)
    for i = 1, #FS_GUIDE_STEPS do
        if i <= step then
            f.pips[i]:SetColorTexture(0.96, 0.65, 0.14, 0.95)
        else
            f.pips[i]:SetColorTexture(0.18, 0.32, 0.48, 0.55)
        end
    end
    f.btnSettings:SetShown(step == #FS_GUIDE_STEPS)
    f.btnToggle:SetShown(step == #FS_GUIDE_STEPS)
    f.backBtn:SetEnabled(step > 1)
    f.nextBtn:SetText((step < #FS_GUIDE_STEPS) and "Next >" or "Finish")
end

function FS:ShowGuide(stepNum, isManual)
    if (isManual == false) and InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local f = self:EnsureGuideFrame()
    f._step = math_max(1, math_min(#FS_GUIDE_STEPS, tonumber(stepNum) or 1))
    f.cbDontShow:SetChecked(true)
    self:RefreshGuideStep()
    f:Show()
    if f.Raise then f:Raise() end
end

function FS:MaybeShowFirstOpenGuide()
    if self.IS_WOWENGINE_HOST or self.wowEngineNS then return end
    if self._guideAutoShownThisSession then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    if self:GetSettings().guideSeen == true then return end
    self._guideAutoShownThisSession = true
    self:ShowGuide(1, false)
end

function FS:RefreshAllUI()
    self:RefreshPill()
    self:RefreshSettingsFrame()
    if self.guideFrame and self.guideFrame:IsShown() then
        self:RefreshGuideStep()
    end
end

-- ============================================================================
-- Standalone Minimap Button (3-Tier _G.IllusoryBiasHub Governed)
-- ============================================================================

local function PosMinimap(btn, deg)
    if not btn or not Minimap then return end
    local rad = math_rad(tonumber(deg) or 130)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math_cos(rad) * 80, math_sin(rad) * 80)
end

function FS:EnsureStandaloneMinimapButton()
    if self.minimapBtn then return self.minimapBtn end
    if not Minimap then return nil end

    local btn = CreateFrame("Button", "ForeverSenseMinimapButton", Minimap)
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
    btn:SetScript("OnDragStart", function(selfB)
        selfB:SetScript("OnUpdate", function(b)
            if not Minimap then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if not mx or not my or not cx or not cy or not scale or scale == 0 then return end
            local deg = math_deg(math_atan2((cy / scale) - my, (cx / scale) - mx))
            local db = FS:GetDB()
            db.settings.minimapAngle = deg
            db.minimapAngle = deg
            PosMinimap(b, deg)
        end)
    end)
    btn:SetScript("OnDragStop", function(selfB) selfB:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then FS:TogglePause(false) else FS:ToggleSettingsFrame() end
    end)
    btn:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfB, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff00aeffForeverSense|r |cfff5a623Multi-Tracker Swapper|r")
        GameTooltip:AddLine("Left-Click: Settings  |  Right-Click: Pause / Resume Auto-Cycle", 0.85, 0.92, 1.0)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    self.minimapBtn = btn
    return btn
end

function FS:ShowStandaloneMinimapButton()
    if self.IS_WOWENGINE_HOST then self:HideStandaloneMinimapButton(); return end
    if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.ShouldAddonShowOwnMinimapButton) == "function" then
        if not _G.IllusoryBiasHub:ShouldAddonShowOwnMinimapButton("ForeverSense") then
            self:HideStandaloneMinimapButton(); return
        end
    end
    local btn = self:EnsureStandaloneMinimapButton()
    if btn then PosMinimap(btn, self:GetSettings().minimapAngle or 130); btn:Show() end
end

function FS:HideStandaloneMinimapButton()
    if self.minimapBtn and self.minimapBtn.Hide then self.minimapBtn:Hide() end
end

-- ============================================================================
-- Standalone Blizzard Options -> AddOns Canvas Panel
-- ============================================================================

if (not FS.IS_WOWENGINE_HOST) and Settings and Settings.RegisterCanvasLayoutCategory then
    local optPanel = CreateFrame("Frame", "ForeverSenseBlizzOptPanel", UIParent)
    local h = optPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    h:SetPoint("TOPLEFT", 16, -16)
    h:SetText("|cff00aeffForeverSense|r |cfff5a623v" .. FS.VERSION .. " -- Universal Multi-Tracker Swapper|r")
    local d = optPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
    d:SetWidth(540)
    d:SetJustifyH("LEFT")
    d:SetText("Auto-discovers ALL exclusive spell trackers (Mining, Herbalism, Hunter, Undead, Paladin, Warlock, Dwarf, Druid). Activates with 2+ trackers (0.00 ms dormant otherwise).")
    local b1 = CreateFrame("Button", nil, optPanel, "UIPanelButtonTemplate")
    b1:SetSize(160, 24)
    b1:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -14)
    b1:SetText("Open ForeverSense (/fs)")
    b1:SetScript("OnClick", function() FS:ToggleSettingsFrame() end)
    local b2 = CreateFrame("Button", nil, optPanel, "UIPanelButtonTemplate")
    b2:SetSize(150, 24)
    b2:SetPoint("LEFT", b1, "RIGHT", 10, 0)
    b2:SetText("|cfff5a6234-Step Guide|r")
    b2:SetScript("OnClick", function() FS:ShowGuide(1, true) end)
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, optPanel, "ForeverSense")
    if ok and cat and Settings.RegisterAddOnCategory then
        pcall(Settings.RegisterAddOnCategory, cat)
    end
end

-- ============================================================================
-- UI Event Subscription, Compartment, Slash Commands (/fs, /foreversense) & Hub
-- ============================================================================

FS:RegisterUIListener("ForeverSenseMainUI", function(kind)
    if kind == "TICK_PROGRESS" then
        FS:RefreshPill()
    elseif kind == "ZONE_UPDATED" or kind == "TARGET_UPDATED" or kind == "PRE_COMBAT_ENGAGE" then
        FS:UpdateSecureSwapButton()
        FS:RefreshPill()
    elseif kind == "COMBAT_ENDED" then
        if FS._pendingSecureRearm then
            FS:UpdateSecureSwapButton()
        end
        FS:RefreshAllUI()
    elseif kind == "PLAYER_DEAD" then
        if FS.guideFrame and FS.guideFrame:IsShown() then FS.guideFrame:Hide() end
        FS:RefreshAllUI()
    else
        FS:RefreshAllUI()
    end
end)

function ForeverSense_OnAddonCompartmentClick(_, mouseBtn)
    if mouseBtn == "RightButton" then FS:TogglePause(false) else FS:ToggleSettingsFrame() end
end
_G.ForeverSense_OnAddonCompartmentClick = ForeverSense_OnAddonCompartmentClick

SLASH_FOREVERSENSE1 = "/fs"
SLASH_FOREVERSENSE2 = "/foreversense"
SlashCmdList["FOREVERSENSE"] = function(msg)
    local raw = str_gsub(str_gsub(tostring(msg or ""), "^%s+", ""), "%s+$", "")
    local cmd, rest = str_match(raw, "^(%S+)%s*(.*)$")
    cmd = str_lower(cmd or "")
    rest = rest or ""

    if cmd == "" then
        FS:ToggleSettingsFrame()
    elseif cmd == "guide" or cmd == "tutorial" or cmd == "walkthrough" or cmd == "help" then
        FS:ShowGuide(1, true)
    elseif cmd == "toggle" or cmd == "pause" or cmd == "resume" then
        FS:TogglePause(false)
    elseif cmd == "pvp" or cmd == "hunterpvp" then
        local rLow = str_lower(str_gsub(str_gsub(tostring(rest or ""), "^%s+", ""), "%s+$", ""))
        local nextVal
        if rLow == "on" or rLow == "true" or rLow == "1" or rLow == "enable" then
            nextVal = true
        elseif rLow == "off" or rLow == "false" or rLow == "0" or rLow == "disable" then
            nextVal = false
        else
            nextVal = not (FS:GetSettings().hunterPvPHumanoids ~= false)
        end
        FS:SetHunterPvPHumanoids(nextVal, false)
    elseif cmd == "strip" or cmd == "icons" then
        local s = FS:GetSettings()
        s.showIconStrip = not (s.showIconStrip ~= false)
        if s.showIconStrip then s.stripCollapsed = false end
        FS:RefreshAllUI()
        FS:Print("Quick Icon Toggle Strip: " .. (s.showIconStrip and "|cff4cff88SHOWN|r" or "|cff9bb3ccHIDDEN|r"))
    elseif cmd == "swap" then
        if not FS:IsEligible() then
            FS:Print("Dormant: requires 2+ exclusive tracking spells on this character.")
            return
        end
        local ok, info = FS:ExecuteTrackSwap(true)
        if ok then
            FS:Print("Cycled tracking to |cff4cff88" .. tostring(info) .. "|r.")
        else
            FS:Print("Cannot cycle via slash right now (" .. tostring(info) .. ") -- click the ForeverSense Pill or use your Keybind!")
        end
    elseif cmd == "interval" or cmd == "timer" or cmd == "sec" then
        local n = tonumber(rest)
        if n then
            FS:SetInterval(n, false)
        else
            FS:Print("Usage: |cfff5a623/fs interval <2-10>|r (current: " .. tostring(FS:GetSettings().intervalSecs) .. "s).")
        end
    elseif cmd == "pill" then
        local s = FS:GetSettings()
        s.showPill = not (s.showPill ~= false)
        FS:RefreshAllUI()
        FS:Print("Tracking Pill: " .. (s.showPill and "|cff4cff88SHOWN|r" or "|cff9bb3ccHIDDEN|r"))
    elseif cmd == "reset" then
        FS:ResetPillPosition()
    elseif cmd == "theme" then
        FS:ToggleActiveTheme(false)
    elseif cmd == "separate" or cmd == "minimap" then
        local db = FS:GetDB()
        local nv = not (db.settings.separateMinimapIcon == true)
        db.settings.separateMinimapIcon = nv
        db.separateMinimapIcon = nv
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
        FS:Print("Keep Separate Minimap Icon: " .. (nv and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    else
        FS:Print("Commands: |cfff5a623/fs|r (Settings), |cfff5a623/fs toggle|r (Pause/Resume), |cfff5a623/fs pvp|r (Hunter PvP Humanoids), |cfff5a623/fs strip|r (Icon Strip), |cfff5a623/fs swap|r, |cfff5a623/fs interval <2-10>|r, |cfff5a623/fs pill|r, |cfff5a623/fs reset|r, |cfff5a623/fs guide|r, |cfff5a623/fs theme|r.")
    end
end

if type(_G.IllusoryBiasHub) == "table" then
    if (not FS.IS_WOWENGINE_HOST) and type(_G.IllusoryBiasHub.RegisterAddon) == "function" then
        _G.IllusoryBiasHub:RegisterAddon("ForeverSense", {
            title = "ForeverSense Swapper",
            icon = ICON_PATH,
            order = 40,
            isLoaded = function() return true end,
            onOpen = function() FS:ToggleSettingsFrame() end,
            menuActions = {
                { label = "ForeverSense Settings", fn = function() FS:ToggleSettingsFrame() end },
                { label = "Toggle Auto-Cycle", fn = function() FS:TogglePause(false) end },
                { label = "ForeverSense Guide", fn = function() FS:ShowGuide(1, true) end },
            },
            getMinimapDB = function() return FS:GetDB() end,
            showOwnButton = function() FS:ShowStandaloneMinimapButton() end,
            hideOwnButton = function() FS:HideStandaloneMinimapButton() end,
            isSeparateOptOut = function() local db = FS:GetDB(); return type(db) == "table" and db.separateMinimapIcon == true end,
            setSeparateOptOut = function(v)
                local db = FS:GetDB()
                if type(db) == "table" then
                    db.separateMinimapIcon = v and true or false
                    if type(db.settings) == "table" then db.settings.separateMinimapIcon = db.separateMinimapIcon end
                end
                if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
                    _G.IllusoryBiasHub:RefreshMinimapButtons()
                end
                FS:RefreshAllUI()
            end,
        })
    end
    if type(_G.IllusoryBiasHub.RegisterMatrixCard) == "function" then
        _G.IllusoryBiasHub:RegisterMatrixCard("foreversense", {
            moduleId = "foreversense",
            order = 90,
            title = "ForeverSense (Multi-Tracker Swapper)",
            desc = "Universal exclusive spell-tracker cycler with per-character quick icon strip below pill & 9 safety pause gates.",
            btn = "Open ForeverSense",
            isAvailable = function() return FS:IsEligible() end,
            fn = function() FS:ToggleSettingsFrame() end,
        })
    end
end
