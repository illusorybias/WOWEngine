local addonName, NS = ...
-- ============================================================================
-- ForeverCrestUI.lua -- Pulsing Minimap Shield Pin, Alert Banner, 5-Spot HUD,
-- Settings Window & 4-Step Interactive Guide (WoW: Forever 1.60.1 / 16001)
-- Strictly HIGH strata | SetToplevel(true) | Dual Theme | 0.00 ms Dormant
-- ============================================================================

local FC = (type(NS) == "table" and NS.ForeverCrest) or _G.ForeverCrest
if type(FC) ~= "table" or FC._uiLoaded then
    return
end
FC._uiLoaded = true

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local str_lower, str_find, str_format, str_gsub = string.lower, string.find, string.format, string.gsub
local math_floor, math_max, math_min, math_rad, math_cos, math_sin, math_deg, math_atan2, math_sqrt =
    math.floor, math.max, math.min, math.rad, math.cos, math.sin, math.deg, math.atan2, math.sqrt
local tbl_insert = table.insert

local ICON_PATH = "Interface\\AddOns\\" .. (addonName or "ForeverCrest") .. "\\Media\\ForeverCrest-Icon"

-- ============================================================================
-- Dual Theme Helper (IllusoryBias Navy #0A192F & Gold #F5A623 vs Standard WoW)
-- ============================================================================

function FC:GetActiveTheme()
    if self.wowEngineNS and type(WOWEngineDB) == "table" and WOWEngineDB.theme then
        local wt = str_lower(tostring(WOWEngineDB.theme))
        if str_find(wt, "wow", 1, true) or str_find(wt, "standard", 1, true) then
            return "wow"
        end
    end
    local s = self:GetSettings()
    return (s.theme == "wow") and "wow" or "navy"
end

function FC:ApplyThemeBackdrop(frame, kind)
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
                frame:SetBackdropColor(0.06, 0.06, 0.08, 0.85)
                frame:SetBackdropBorderColor(0.55, 0.55, 0.60, 0.90)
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
                frame:SetBackdropColor(0.08, 0.08, 0.10, 0.95)
                frame:SetBackdropBorderColor(0.72, 0.62, 0.36, 1.0)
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

local function CreateCheckbox(parent, x, y, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetText(label)
    cb:SetScript("OnClick", function(selfCb)
        onClick(selfCb:GetChecked() == true)
    end)
    return cb
end

-- ============================================================================
-- 1. Pulsing Shield (4504543) Minimap Marker Overlay (0 Lua OnUpdate CPU!)
-- ============================================================================

function FC:EnsureMinimapMarker()
    if self.minimapMarker then return self.minimapMarker end
    if not Minimap then return nil end

    local m = CreateFrame("Button", "ForeverCrestMinimapPin", Minimap)
    m:SetSize(34, 34)
    m:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
    m:SetFrameStrata("HIGH")
    m:EnableMouse(true)

    local ring = m:CreateTexture(nil, "BACKGROUND")
    ring:SetSize(44, 44)
    ring:SetPoint("CENTER", 0, 0)
    ring:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    ring:SetVertexColor(0.96, 0.72, 0.14, 0.95)
    m.ring = ring

    -- Native AnimationGroup gold pulse (0.00 ms Lua OnUpdate!)
    if ring.CreateAnimationGroup then
        local ag = ring:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a1 = ag:CreateAnimation("Alpha")
        a1:SetFromAlpha(0.35)
        a1:SetToAlpha(1.0)
        a1:SetDuration(0.65)
        local s1 = ag:CreateAnimation("Scale")
        s1:SetScale(1.22, 1.22)
        s1:SetDuration(0.65)
        m.pulseAnim = ag
    end

    local icon = m:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(self.TARGET_ICON_ID)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    m.icon = icon

    m:SetScript("OnClick", function()
        FC.detectedInfo = nil
        FC.testModeActive = false
        FC:RefreshMinimapMarker()
        FC:HideAlertBanner()
        FC:RefreshHud()
    end)
    m:SetScript("OnEnter", function(selfM)
        if not GameTooltip then return end
        local info = FC.detectedInfo
        GameTooltip:SetOwner(selfM, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff4cff88Crest of Lordaeron Detected!|r")
        if info then
            GameTooltip:AddLine("Location: |cff00aeff" .. tostring(info.subzone or FC.INSTANCE_NAME) .. "|r", 1, 1, 1)
            GameTooltip:AddLine("Detected via: " .. tostring(info.method) .. " (" .. tostring(info.finder or "You") .. ")", 0.85, 0.92, 1.0)
        end
        GameTooltip:AddLine("Click shield pin to clear marker", 0.96, 0.78, 0.35)
        GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    m:Hide()
    self.minimapMarker = m
    return m
end

-- ============================================================================
-- 1. Pulsing Shield (4504543) Spatial Minimap Pin (0.20s Ticker ONLY When Shown)
-- ============================================================================

local INDOOR_MINIMAP_RADIUS_YARDS = 55

local function StopPinTicker()
    if FC._pinTicker and FC._pinTicker.Cancel then
        pcall(FC._pinTicker.Cancel, FC._pinTicker)
    end
    FC._pinTicker = nil
end

function FC:ComputeMinimapPinOffset(targetNorth, targetWest, playerNorth, playerWest, mmWidth, rotateMinimap, playerFacing)
    if type(targetNorth) ~= "number" or type(targetWest) ~= "number"
        or type(playerNorth) ~= "number" or type(playerWest) ~= "number"
    then
        return 0, 16, false
    end
    -- WoW UnitPosition returns (posNorth, posWest, posZ, instID): +North = Up, +West = Left -> dxEast = pWest - tWest
    local dxEast = playerWest - targetWest
    local dyNorth = targetNorth - playerNorth
    local rx, ry = dxEast, dyNorth
    if rotateMinimap and type(playerFacing) == "number" then
        local c = math_cos(playerFacing)
        local s = math_sin(playerFacing)
        rx = (dxEast * c) + (dyNorth * s)
        ry = -(dxEast * s) + (dyNorth * c)
    end
    local w = (type(mmWidth) == "number" and mmWidth > 20) and mmWidth or 140
    local halfW = w * 0.5
    local maxPx = w * 0.42
    local offX = (rx / INDOOR_MINIMAP_RADIUS_YARDS) * halfW
    local offY = (ry / INDOOR_MINIMAP_RADIUS_YARDS) * halfW
    local distPx = math_sqrt((offX * offX) + (offY * offY))
    if distPx > maxPx and distPx > 0.0001 then
        local scale = maxPx / distPx
        offX = offX * scale
        offY = offY * scale
    end
    return offX, offY, true
end

function FC:UpdateMinimapPinPosition()
    local m = self.minimapMarker
    local info = self.detectedInfo
    if not (m and Minimap and info) then return end
    local offX, offY = 0, 16
    if type(info.posNorth) == "number" and type(info.posWest) == "number" then
        local pNorth, pWest = self:CapturePlayerPos()
        if type(pNorth) == "number" and type(pWest) == "number" then
            local rot = false
            if type(GetCVarBool) == "function" then
                local okR, rv = pcall(GetCVarBool, "rotateMinimap")
                if okR and rv == true then rot = true end
            elseif type(GetCVar) == "function" then
                local okR, rv = pcall(GetCVar, "rotateMinimap")
                if okR and (rv == "1" or rv == 1 or rv == true) then rot = true end
            end
            local facing = 0
            if rot and type(GetPlayerFacing) == "function" then
                local okF, fv = pcall(GetPlayerFacing)
                if okF and type(fv) == "number" then facing = fv end
            end
            local mmW = (type(Minimap.GetWidth) == "function" and Minimap:GetWidth()) or 140
            offX, offY = self:ComputeMinimapPinOffset(info.posNorth, info.posWest, pNorth, pWest, mmW, rot, facing)
        end
    end
    m:ClearAllPoints()
    m:SetPoint("CENTER", Minimap, "CENTER", offX, offY)
end

function FC:RefreshMinimapMarker()
    if not self.detectedInfo then
        StopPinTicker()
        if self.minimapMarker then
            if self.minimapMarker.pulseAnim then pcall(self.minimapMarker.pulseAnim.Stop, self.minimapMarker.pulseAnim) end
            self.minimapMarker:Hide()
        end
        return
    end
    local m = self:EnsureMinimapMarker()
    if not m then return end
    self:UpdateMinimapPinPosition()
    m:Show()
    if m.pulseAnim then pcall(m.pulseAnim.Play, m.pulseAnim) end
    if (not self._pinTicker) and C_Timer and type(C_Timer.NewTicker) == "function" then
        self._pinTicker = C_Timer.NewTicker(0.20, function()
            if not (FC.minimapMarker and FC.minimapMarker:IsShown() and FC.detectedInfo) then
                StopPinTicker()
                return
            end
            FC:UpdateMinimapPinPosition()
        end)
    end
end

-- ============================================================================
-- 2. Detection Alert Banner (HIGH Strata, Draggable, Hardware Ping & /p)
-- ============================================================================

function FC:EnsureAlertBanner()
    if self.alertBanner then return self.alertBanner end
    local f = CreateThemedFrame("Frame", "ForeverCrestAlertBanner", UIParent)
    f:SetSize(368, 116)
    f:SetPoint("TOP", UIParent, "TOP", 0, -142)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)
    if UISpecialFrames then
        local exists = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == "ForeverCrestAlertBanner" then exists = true; break end
        end
        if not exists then tbl_insert(UISpecialFrames, "ForeverCrestAlertBanner") end
    end

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("TOPLEFT", 12, -10)
    icon:SetTexture(self.TARGET_ICON_ID)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 48, -11)
    title:SetWidth(284)
    title:SetJustifyH("LEFT")
    title:SetText("|cff4cff88CREST OF LORDAERON DETECTED!|r")
    f.title = title

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 14, -40)
    body:SetWidth(340)
    body:SetHeight(36)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    f.body = body

    local btnPing = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnPing:SetSize(110, 22)
    btnPing:SetPoint("BOTTOMLEFT", 10, 10)
    btnPing:SetText("|cff00aeffPing Minimap|r")
    btnPing:SetScript("OnClick", function() FC:PingMinimapNow() end)

    local btnParty = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnParty:SetSize(110, 22)
    btnParty:SetPoint("BOTTOMLEFT", 129, 10)
    btnParty:SetText("|cff4cff88Announce /p|r")
    btnParty:SetScript("OnClick", function() FC:AnnounceToParty() end)

    local btnDismiss = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btnDismiss:SetSize(110, 22)
    btnDismiss:SetPoint("BOTTOMLEFT", 248, 10)
    btnDismiss:SetText("Dismiss")
    btnDismiss:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    self.alertBanner = f
    return f
end

function FC:ShowAlertBanner(info)
    if not info then return end
    local f = self:EnsureAlertBanner()
    self:ApplyThemeBackdrop(f, "window")
    if info.isTest then
        f.title:SetText("|cfff5a623CREST DETECTED (TEST PREVIEW)|r")
    else
        f.title:SetText("|cff4cff88CREST OF LORDAERON DETECTED!|r")
    end
    if info.isLoot then
        f.body:SetText(str_format(
            "|cfff5a623%s|r just looted the Crest! Run to their blue party dot on the Minimap -- every player must click it individually.",
            tostring(info.finder or "Party Member")
        ))
    else
        f.body:SetText(str_format(
            "Location: |cff00aeff%s|r  |  Via: |cfff5a623%s|r (%s)\nShield marked on Minimap -- click Ping or Announce to alert your party!",
            tostring(info.subzone or self.INSTANCE_NAME),
            tostring(info.method or "Detector"),
            tostring(info.finder or "You")
        ))
    end
    f:Show()
    if f.Raise then f:Raise() end
end

function FC:HideAlertBanner()
    if self.alertBanner and self.alertBanner:IsShown() then
        self.alertBanner:Hide()
    end
end

-- ============================================================================
-- 3. Compact Collapsible 5-Spot Ruins of Lordaeron Checklist HUD (276 x 282)
-- ============================================================================

function FC:EnsureHudFrame()
    if self.hudFrame then return self.hudFrame end
    local f = CreateThemedFrame("Frame", "ForeverCrestHudFrame", UIParent)
    f:SetSize(276, 282)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)

    local pos = self:GetSettings().hudPos
    f:SetPoint(pos.point or "TOPRIGHT", UIParent, pos.point or "TOPRIGHT", tonumber(pos.x) or -28, tonumber(pos.y) or -230)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF)
        selfF:StopMovingOrSizing()
        local p, _, _, x, y = selfF:GetPoint(1)
        FC:GetSettings().hudPos = { point = p or "TOPRIGHT", x = math_floor((x or -28) + 0.5), y = math_floor((y or -230) + 0.5) }
    end)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 8, -7)
    icon:SetTexture(self.TARGET_ICON_ID)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    title:SetText("|cff00aeffForeverCrest|r |cfff5a6235-Spot HUD|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(20, 20)
    closeBtn:SetPoint("TOPRIGHT", -3, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local guideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    guideBtn:SetSize(22, 18)
    guideBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    guideBtn:SetText("?")
    guideBtn:SetScript("OnClick", function() FC:ShowGuide(1, true) end)

    local colBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    colBtn:SetSize(22, 18)
    colBtn:SetPoint("RIGHT", guideBtn, "LEFT", -2, 0)
    colBtn:SetText("-")
    f.colBtn = colBtn

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 0, -28)
    body:SetPoint("BOTTOMRIGHT", 0, 0)
    f.body = body

    colBtn:SetScript("OnClick", function()
        f._collapsed = not f._collapsed
        FC:RefreshHud()
    end)

    local statusLine = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusLine:SetPoint("TOPLEFT", 10, -4)
    statusLine:SetWidth(256)
    statusLine:SetJustifyH("LEFT")
    f.statusLine = statusLine

    f.spotChecks = {}
    for i, spot in ipairs(self.SPAWN_SPOTS) do
        local cb = CreateCheckbox(body, 8, -22 - (i - 1) * 26, str_format("%d. %s", spot.id, spot.name), function()
            FC:ToggleSpotChecked(spot.id, false)
        end)
        cb:SetScript("OnEnter", function(selfCb)
            if not GameTooltip then return end
            GameTooltip:SetOwner(selfCb, "ANCHOR_LEFT")
            GameTooltip:AddLine("|cfff5a623Spot #" .. spot.id .. ": " .. spot.name .. "|r")
            GameTooltip:AddLine(spot.desc, 0.85, 0.92, 1.0, true)
            GameTooltip:AddLine("Click to mark checked (synced across party!)", 0.4, 1.0, 0.6)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.spotChecks[i] = cb
    end

    local turnInLine = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    turnInLine:SetPoint("TOPLEFT", 10, -156)
    turnInLine:SetWidth(256)
    turnInLine:SetHeight(26)
    turnInLine:SetJustifyH("LEFT")
    turnInLine:SetJustifyV("TOP")
    f.turnInLine = turnInLine

    local btnFoundHere = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    btnFoundHere:SetSize(256, 22)
    btnFoundHere:SetPoint("BOTTOMLEFT", 10, 38)
    btnFoundHere:SetText("|cff4cff88Found Shield Here! (Mark & Ping)|r")
    btnFoundHere:SetScript("OnClick", function() FC:ReportVisualSpot() end)
    btnFoundHere:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfB, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff4cff88Manual Visual Spot Fallback|r")
        GameTooltip:AddLine("Click when you visually spot the Crest of Lordaeron (especially if you already completed the quest and WoW hides interaction/tooltips on it) to sound the alert, place a spatial Minimap shield pin, ping the Minimap, and broadcast to your party!", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    btnFoundHere:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.btnFoundHere = btnFoundHere

    local btnTest = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    btnTest:SetSize(80, 22)
    btnTest:SetPoint("BOTTOMLEFT", 10, 10)
    btnTest:SetText("Test Alert")
    btnTest:SetScript("OnClick", function() FC:TriggerTestPreview() end)

    local btnReset = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    btnReset:SetSize(74, 22)
    btnReset:SetPoint("BOTTOMLEFT", 98, 10)
    btnReset:SetText("Reset")
    btnReset:SetScript("OnClick", function() FC:ResetRunState(false) end)

    local btnSet = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    btnSet:SetSize(86, 22)
    btnSet:SetPoint("BOTTOMLEFT", 180, 10)
    btnSet:SetText("Settings")
    btnSet:SetScript("OnClick", function() FC:ToggleSettingsFrame() end)

    f._collapsed = false
    f:Hide()
    self.hudFrame = f
    return f
end

function FC:RefreshHud(forceShow)
    local s = self:GetSettings()
    local shouldAutoShow = (self.activeInDungeon and s.showHud ~= false) or self.testModeActive
    if (not shouldAutoShow) and (not forceShow) then
        if self.hudFrame and self.hudFrame:IsShown() and (not self.hudFrame._manualOpen) then
            self.hudFrame:Hide()
        end
        return
    end

    local f = self:EnsureHudFrame()
    self:ApplyThemeBackdrop(f, "window")
    if forceShow or shouldAutoShow then
        f:Show()
    end

    if f._collapsed then
        f.body:Hide()
        f:SetHeight(30)
        f.colBtn:SetText("+")
        return
    end
    f.body:Show()
    f:SetHeight(282)
    f.colBtn:SetText("-")

    if self.detectedInfo then
        f.statusLine:SetText("|cff4cff88DETECTED:|r |cff00aeff" .. tostring(self.detectedInfo.subzone) .. "|r")
    elseif self:HasCrestItemInBags() then
        f.statusLine:SetText("|cff4cff88Crest Looted!|r Turn in after dungeon.")
    elseif self.activeInDungeon and self:IsQuestCompleted() then
        f.statusLine:SetText("|cff00aeffActive (Quest Done)|r -- click Found Shield Here if spotted")
    elseif self.activeInDungeon then
        f.statusLine:SetText("|cff00aeffScanning Ruins of Lordaeron (5 Layers)|r")
    else
        f.statusLine:SetText("|cfff5a623Dormant outside Ruins of Lordaeron|r")
    end

    for i = 1, #self.SPAWN_SPOTS do
        if f.spotChecks[i] then
            f.spotChecks[i]:SetChecked(self.checkedSpots[i] == true)
        end
    end

    local _, _, turnIn = self:GetFactionQuestAndItem()
    f.turnInLine:SetText("Turn-In: " .. tostring(turnIn))
end

function FC:ToggleHudFrame()
    local f = self:EnsureHudFrame()
    if f:IsShown() then
        f._manualOpen = false
        f:Hide()
    else
        f._manualOpen = true
        self:RefreshHud(true)
        if f.Raise then f:Raise() end
    end
end

-- ============================================================================
-- 4. Settings Window (440 x 358, HIGH Strata, Dual Theme, 0 Overlaps)
-- ============================================================================

function FC:EnsureSettingsFrame()
    if self.settingsFrame then return self.settingsFrame end
    local f = CreateThemedFrame("Frame", "ForeverCrestSettingsFrame", UIParent)
    f:SetSize(440, 358)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)
    if UISpecialFrames then
        local exists = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == "ForeverCrestAlertBanner" then exists = true; break end
        end
        if not exists then tbl_insert(UISpecialFrames, "ForeverCrestAlertBanner") end
    end
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverCrestSettingsFrame") end

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", 14, -10)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("|cff00aeffForeverCrest|r |cfff5a623v" .. self.VERSION .. "|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local guideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    guideBtn:SetSize(72, 22)
    guideBtn:SetPoint("TOPRIGHT", -34, -8)
    guideBtn:SetText("|cfff5a623? Guide|r")
    guideBtn:SetScript("OnClick", function() FC:ShowGuide(1, true) end)

    local statusLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusLbl:SetPoint("TOPLEFT", 14, -42)
    statusLbl:SetWidth(412)
    statusLbl:SetHeight(28)
    statusLbl:SetJustifyH("LEFT")
    statusLbl:SetJustifyV("TOP")
    f.statusLbl = statusLbl

    local panel = CreateThemedFrame("Frame", nil, f)
    panel:SetPoint("TOPLEFT", 14, -74)
    panel:SetPoint("BOTTOMRIGHT", -14, 44)
    f.panel = panel

    local c = {}
    f.ctrl = c

    c.cbSound = CreateCheckbox(panel, 10, -10, "Play Loud Alert Sound When Crest Is Detected", function(v)
        FC:GetSettings().playSound = v
    end)

    c.btnSound = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    c.btnSound:SetSize(210, 22)
    c.btnSound:SetPoint("TOPLEFT", 12, -38)
    c.btnSound:SetScript("OnClick", function()
        local s = FC:GetSettings()
        local nextIdx = 1
        for i, p in ipairs(FC.SOUND_PRESETS) do
            if p.id == s.soundID then nextIdx = (i % #FC.SOUND_PRESETS) + 1; break end
        end
        s.soundID = FC.SOUND_PRESETS[nextIdx].id
        FC:PlayAlertSound()
        FC:RefreshSettingsFrame()
    end)

    local btnTestSnd = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnTestSnd:SetSize(110, 22)
    btnTestSnd:SetPoint("TOPLEFT", 230, -38)
    btnTestSnd:SetText("Test Sound")
    btnTestSnd:SetScript("OnClick", function() FC:PlayAlertSound() end)

    c.cbShowHud = CreateCheckbox(panel, 10, -68, "Auto-Show 5-Spot Checklist HUD Inside Dungeon", function(v)
        FC:GetSettings().showHud = v
        FC:RefreshHud()
    end)

    c.cbHelper = CreateCheckbox(panel, 10, -94, "Stay Active After Quest Completed (Default ON)", function(v)
        FC:GetSettings().partyHelperMode = v
        FC:UpdateDungeonState()
    end)

    c.cbAutoSoft = CreateCheckbox(panel, 10, -120, "Auto-enable Interact Key inside the dungeon", function(v)
        FC:GetSettings().autoSoftInteract = v
        if v and FC.activeInDungeon then
            FC:ApplyDungeonSoftInteractCVar(true)
        else
            FC:ApplyDungeonSoftInteractCVar(false)
        end
    end)

    c.cbSeparate = CreateCheckbox(panel, 10, -146, "Keep Separate Standalone Minimap Icon", function(v)
        local db = FC:GetDB()
        db.settings.separateMinimapIcon = v
        db.separateMinimapIcon = v
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
    end)

    local btnFullTest = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnFullTest:SetSize(126, 24)
    btnFullTest:SetPoint("TOPLEFT", 12, -180)
    btnFullTest:SetText("|cff4cff88Test Full Alert|r")
    btnFullTest:SetScript("OnClick", function() FC:TriggerTestPreview() end)

    c.btnTheme = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    c.btnTheme:SetSize(144, 24)
    c.btnTheme:SetPoint("TOPLEFT", 146, -180)
    c.btnTheme:SetScript("OnClick", function()
        local s = FC:GetSettings()
        s.theme = (s.theme == "wow") and "navy" or "wow"
        FC:RefreshAllUI()
    end)

    local btnReset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnReset:SetSize(104, 24)
    btnReset:SetPoint("TOPLEFT", 298, -180)
    btnReset:SetText("Reset Run")
    btnReset:SetScript("OnClick", function() FC:ResetRunState(false) end)

    c.turnInNote = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.turnInNote:SetPoint("TOPLEFT", 12, -212)
    c.turnInNote:SetWidth(388)
    c.turnInNote:SetJustifyH("LEFT")

    local footTip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footTip:SetPoint("BOTTOMLEFT", 14, 16)
    footTip:SetWidth(330)
    footTip:SetJustifyH("LEFT")
    footTip:SetText("Try /fc test anytime to preview sound, shield pin & 5-spot HUD!")

    local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFoot:SetSize(74, 22)
    closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
    closeFoot:SetText("Close")
    closeFoot:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    self.settingsFrame = f
    return f
end

function FC:RefreshSettingsFrame()
    local f = self.settingsFrame
    if not f or not f:IsShown() then return end
    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.panel, "panel")
    local s = self:GetSettings()
    local c = f.ctrl

    local qDone = self:IsQuestCompleted()
    local stateStr = self.activeInDungeon and "|cff4cff88ACTIVE inside Ruins of Lordaeron (2999)|r" or "|cfff5a623Dormant (0.00 ms outside instance 2999)|r"
    local qStr = qDone and "|cff4cff88Completed|r" or "|cff00aeffNot Completed Yet|r"
    f.statusLbl:SetText(str_format("Detector: %s\nCrest of Lordaeron Quest: %s", stateStr, qStr))

    c.cbSound:SetChecked(s.playSound ~= false)
    c.cbShowHud:SetChecked(s.showHud ~= false)
    c.cbHelper:SetChecked(s.partyHelperMode ~= false)
    if c.cbAutoSoft then c.cbAutoSoft:SetChecked(s.autoSoftInteract ~= false) end
    c.cbSeparate:SetChecked(s.separateMinimapIcon == true)

    local sndLbl = "Raid Warning (Loud)"
    for _, p in ipairs(self.SOUND_PRESETS) do
        if p.id == s.soundID then sndLbl = p.label; break end
    end
    c.btnSound:SetText("Sound: " .. sndLbl)
    c.btnTheme:SetText(self:GetActiveTheme() == "navy" and "Theme: Navy & Gold" or "Theme: Standard WoW")

    local _, _, turnIn = self:GetFactionQuestAndItem()
    c.turnInNote:SetText("Faction Turn-In: " .. tostring(turnIn))
end

function FC:ToggleSettingsFrame()
    self:UpdateDungeonState()
    local f = self:EnsureSettingsFrame()
    if f:IsShown() then f:Hide(); return end
    f:Show()
    if f.Raise then f:Raise() end
    self:RefreshSettingsFrame()
    self:MaybeShowFirstOpenGuide()
end

-- ============================================================================
-- 5. Simple 4-Step Interactive Walkthrough (ForeverCrestGuideFrame)
-- ============================================================================

local FC_GUIDE_STEPS = {
    {
        title = "Hidden Crest of Lordaeron (Ruins of Lordaeron)",
        heading = "|cff00aeff1. Never Miss the Hidden Crest of Lordaeron|r",
        body = "Inside Ruins of Lordaeron (instance 2999), the hidden Crest of Lordaeron spawns randomly in 1 of 5 spots per lockout and blends right into dark walls!\n\n"
            .. "|cfff5a623- Not Shareable:|r Every party member must click/loot it individually (Alliance Q95189 / Horde Q95204).\n"
            .. "|cff4cff88- 0.00 ms Dormant Outside:|r ForeverCrest sleeps with zero listeners anywhere outside Ruins of Lordaeron.",
    },
    {
        title = "5-Layer Blizzard TOS-Safe Detection Engine",
        heading = "|cff4cff882. 5-Layer Detection (Even Without Mouseover!)|r",
        body = "ForeverCrest combines 5 legal WoW: Forever 16001 detectors:\n\n"
            .. "|cff00aeff- Soft-Interact Auto-Detect:|r Enable Interact Key (ESC -> Options -> Controls) to auto-detect the shield as you walk past walls!\n"
            .. "|cfff5a623- Long-Range Mouseover + Party Loot + Party Relay:|r Sweeping your cursor, ANY party member looting it, or any teammate with ForeverCrest spotting it alerts your whole group immediately!",
    },
    {
        title = "Sound Alert, Pulsing Minimap Shield & 5-Spot HUD",
        heading = "|cfff5a6233. Loud Sound, Minimap Shield Pin & 5-Spot HUD|r",
        body = "The instant the Crest is detected, ForeverCrest fires:\n\n"
            .. "|cff4cff88- Loud Alert Sound + Pulsing Shield Pin|r right on your Minimap with the exact subzone name.\n"
            .. "|cff00aeff- 1-Click Ping Minimap & Announce /p|r buttons so nobody in your group misses out.\n"
            .. "|cfff5a623- Party-Synced 5-Spot HUD:|r Check off each tower/crypt as your party clears it (plus Party Helper Mode for veterans helping friends!).",
    },
    {
        title = "Slash Commands & Preview With /fc test",
        heading = "|cfff5a6234. Try /fc test Anytime & Slash Commands|r",
        body = "You can preview the alert sound, pulsing Minimap shield, and 5-Spot HUD anywhere in Azeroth right now!\n\n"
            .. "|cfff5a623Core Slash Commands:|r\n"
            .. "|cff00aeff/fc|r (Settings)  |  |cff00aeff/fc toggle|r (5-Spot HUD)  |  |cff00aeff/fc test|r (Full Preview)\n"
            .. "|cff00aeff/fc helper|r (Party Helper Mode)  |  |cff00aeff/fc reset|r  |  |cff00aeff/fc guide|r",
    },
}

local function CloseCrestGuide(f, saveCheck)
    if not f then return end
    if saveCheck and f.cbDontShow and f.cbDontShow:GetChecked() == true then
        FC:GetSettings().guideSeen = true
    end
    f:Hide()
end

function FC:EnsureGuideFrame()
    if self.guideFrame then return self.guideFrame end
    local f = CreateThemedFrame("Frame", "ForeverCrestGuideFrame", UIParent)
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
    if UISpecialFrames then
        local exists = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == "ForeverCrestAlertBanner" then exists = true; break end
        end
        if not exists then tbl_insert(UISpecialFrames, "ForeverCrestAlertBanner") end
    end
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverCrestGuideFrame") end

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", 14, -12)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 48, -12)
    title:SetWidth(420)
    title:SetJustifyH("LEFT")
    title:SetText("|cff00aeffForeverCrest|r |cfff5a623Quick-Start Guide|r")

    local stepSub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepSub:SetPoint("TOPLEFT", 48, -32)
    stepSub:SetWidth(420)
    stepSub:SetJustifyH("LEFT")
    f.stepSub = stepSub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() CloseCrestGuide(f, true) end)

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

    local btnTest = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnTest:SetSize(164, 24)
    btnTest:SetPoint("TOPLEFT", 14, -184)
    btnTest:SetText("|cff4cff88Test Full Alert Now|r")
    btnTest:SetScript("OnClick", function()
        CloseCrestGuide(f, true)
        FC:TriggerTestPreview()
    end)
    f.btnTest = btnTest

    local btnSet = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnSet:SetSize(156, 24)
    btnSet:SetPoint("TOPLEFT", 188, -184)
    btnSet:SetText("|cff00aeffOpen Settings|r")
    btnSet:SetScript("OnClick", function()
        CloseCrestGuide(f, true)
        FC:ToggleSettingsFrame()
    end)
    f.btnSet = btnSet

    local cb = CreateCheckbox(f, 12, -296, "Don't show automatically again", function(v)
        FC:GetSettings().guideSeen = (v == true)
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
    skipBtn:SetScript("OnClick", function() CloseCrestGuide(f, true) end)

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(92, 24)
    backBtn:SetPoint("TOPLEFT", 308, -330)
    backBtn:SetText("< Back")
    backBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur > 1 then f._step = cur - 1; FC:RefreshGuideStep() end
    end)
    f.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(96, 24)
    nextBtn:SetPoint("TOPLEFT", 410, -330)
    nextBtn:SetText("Next >")
    nextBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur < #FC_GUIDE_STEPS then f._step = cur + 1; FC:RefreshGuideStep() else CloseCrestGuide(f, true) end
    end)
    f.nextBtn = nextBtn

    f._step = 1
    f:Hide()
    self.guideFrame = f
    return f
end

function FC:RefreshGuideStep()
    local f = self.guideFrame
    if not f then return end
    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.panel, "panel")
    local step = math_max(1, math_min(#FC_GUIDE_STEPS, tonumber(f._step) or 1))
    f._step = step
    local info = FC_GUIDE_STEPS[step]
    f.stepSub:SetText(str_format("Step %d of %d -- %s", step, #FC_GUIDE_STEPS, tostring(info.title)))
    f.counter:SetText(str_format("|cfff5a623Step %d of %d|r", step, #FC_GUIDE_STEPS))
    f.heading:SetText(info.heading)
    f.body:SetText(info.body)
    for i = 1, #FC_GUIDE_STEPS do
        if i <= step then
            f.pips[i]:SetColorTexture(0.96, 0.65, 0.14, 0.95)
        else
            f.pips[i]:SetColorTexture(0.18, 0.32, 0.48, 0.55)
        end
    end
    f.btnTest:SetShown(step == #FC_GUIDE_STEPS)
    f.btnSet:SetShown(step == #FC_GUIDE_STEPS)
    f.backBtn:SetEnabled(step > 1)
    f.nextBtn:SetText((step < #FC_GUIDE_STEPS) and "Next >" or "Finish")
end

function FC:ShowGuide(stepNum, isManual)
    if (isManual == false) and InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local f = self:EnsureGuideFrame()
    f._step = math_max(1, math_min(#FC_GUIDE_STEPS, tonumber(stepNum) or 1))
    f.cbDontShow:SetChecked(true)
    self:RefreshGuideStep()
    f:Show()
    if f.Raise then f:Raise() end
end

function FC:MaybeShowFirstOpenGuide()
    if self.IS_WOWENGINE_HOST or self.wowEngineNS then return end
    if self._guideAutoShownThisSession then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    if self:GetSettings().guideSeen == true then return end
    self._guideAutoShownThisSession = true
    self:ShowGuide(1, false)
end

function FC:RefreshAllUI()
    self:RefreshMinimapMarker()
    self:RefreshHud()
    self:RefreshSettingsFrame()
    if self.alertBanner and self.alertBanner:IsShown() then
        self:ApplyThemeBackdrop(self.alertBanner, "window")
    end
    if self.guideFrame and self.guideFrame:IsShown() then
        self:RefreshGuideStep()
    end
end

-- ============================================================================
-- Standalone Minimap Button & Blizzard Options Panel (3-Tier IllusoryBiasHub)
-- ============================================================================

local function PosMinimap(btn, deg)
    if not btn or not Minimap then return end
    local rad = math_rad(tonumber(deg) or 105)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math_cos(rad) * 80, math_sin(rad) * 80)
end

function FC:EnsureStandaloneMinimapButton()
    if self.minimapBtn then return self.minimapBtn end
    if not Minimap then return nil end
    local btn = CreateFrame("Button", "ForeverCrestMinimapButton", Minimap)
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
            local db = FC:GetDB()
            db.settings.minimapAngle = deg
            db.minimapAngle = deg
            PosMinimap(b, deg)
        end)
    end)
    btn:SetScript("OnDragStop", function(selfB) selfB:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then FC:ToggleHudFrame() else FC:ToggleSettingsFrame() end
    end)
    btn:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfB, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff00aeffForeverCrest|r |cfff5a623Crest of Lordaeron Detector|r")
        GameTooltip:AddLine("Left-Click: Settings  |  Right-Click: Toggle 5-Spot HUD", 0.85, 0.92, 1.0)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    self.minimapBtn = btn
    return btn
end

function FC:ShowStandaloneMinimapButton()
    if self.IS_WOWENGINE_HOST then self:HideStandaloneMinimapButton(); return end
    if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.ShouldAddonShowOwnMinimapButton) == "function" then
        if not _G.IllusoryBiasHub:ShouldAddonShowOwnMinimapButton("ForeverCrest") then
            self:HideStandaloneMinimapButton(); return
        end
    end
    local btn = self:EnsureStandaloneMinimapButton()
    if btn then PosMinimap(btn, self:GetSettings().minimapAngle or 105); btn:Show() end
end

function FC:HideStandaloneMinimapButton()
    if self.minimapBtn and self.minimapBtn.Hide then self.minimapBtn:Hide() end
end

if (not FC.IS_WOWENGINE_HOST) and Settings and Settings.RegisterCanvasLayoutCategory then
    local optPanel = CreateFrame("Frame", "ForeverCrestBlizzOptPanel", UIParent)
    local h = optPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    h:SetPoint("TOPLEFT", 16, -16)
    h:SetText("|cff00aeffForeverCrest|r |cfff5a623v" .. FC.VERSION .. " -- Crest of Lordaeron Detector|r")
    local d = optPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
    d:SetWidth(540)
    d:SetJustifyH("LEFT")
    d:SetText("5-layer detector, alert sound, pulsing Minimap shield marker & 5-spot HUD inside Ruins of Lordaeron (instance 2999). Dormant (0.00 ms) everywhere else.")
    local b1 = CreateFrame("Button", nil, optPanel, "UIPanelButtonTemplate")
    b1:SetSize(156, 24)
    b1:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -14)
    b1:SetText("Open Settings (/fc)")
    b1:SetScript("OnClick", function() FC:ToggleSettingsFrame() end)
    local b2 = CreateFrame("Button", nil, optPanel, "UIPanelButtonTemplate")
    b2:SetSize(140, 24)
    b2:SetPoint("LEFT", b1, "RIGHT", 10, 0)
    b2:SetText("|cff4cff88Test Alert (/fc test)|r")
    b2:SetScript("OnClick", function() FC:TriggerTestPreview() end)
    local b3 = CreateFrame("Button", nil, optPanel, "UIPanelButtonTemplate")
    b3:SetSize(130, 24)
    b3:SetPoint("LEFT", b2, "RIGHT", 10, 0)
    b3:SetText("|cfff5a6234-Step Guide|r")
    b3:SetScript("OnClick", function() FC:ShowGuide(1, true) end)
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, optPanel, "ForeverCrest")
    if ok and cat and Settings.RegisterAddOnCategory then
        pcall(Settings.RegisterAddOnCategory, cat)
    end
end

-- ============================================================================
-- UI Event Subscription, Compartment, Slash Commands (/fc, /forevercrest) & Hub
-- ============================================================================

FC:RegisterUIListener("ForeverCrestMainUI", function(kind, payload)
    if kind == "CREST_DETECTED" then
        FC:RefreshMinimapMarker()
        FC:ShowAlertBanner(payload)
        FC:RefreshHud()
        FC:RefreshSettingsFrame()
    elseif kind == "RESET_STATE" then
        FC:HideAlertBanner()
        FC:RefreshAllUI()
    elseif kind == "PLAYER_DEAD" then
        FC:HideAlertBanner()
        if FC.guideFrame and FC.guideFrame:IsShown() then FC.guideFrame:Hide() end
    else
        FC:RefreshAllUI()
    end
end)

function ForeverCrest_OnAddonCompartmentClick(_, mouseBtn)
    if mouseBtn == "RightButton" then FC:ToggleHudFrame() else FC:ToggleSettingsFrame() end
end
_G.ForeverCrest_OnAddonCompartmentClick = ForeverCrest_OnAddonCompartmentClick

SLASH_FOREVERCREST1 = "/fc"
SLASH_FOREVERCREST2 = "/forevercrest"
SlashCmdList["FOREVERCREST"] = function(msg)
    local cmd = str_lower(str_gsub(str_gsub(tostring(msg or ""), "^%s+", ""), "%s+$", ""))
    if cmd == "" then
        FC:ToggleSettingsFrame()
    elseif cmd == "toggle" or cmd == "hud" then
        FC:ToggleHudFrame()
    elseif cmd == "status" or cmd == "diag" then
        FC:PrintStatus()
    elseif cmd == "helper" then
        local s = FC:GetSettings()
        s.partyHelperMode = not (s.partyHelperMode ~= false)
        FC:UpdateDungeonState()
        FC:Print("Stay Active After Quest Completed: " .. (s.partyHelperMode and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "test" or cmd == "preview" then
        FC:TriggerTestPreview()
    elseif cmd == "guide" or cmd == "tutorial" or cmd == "walkthrough" or cmd == "help" then
        FC:ShowGuide(1, true)
    elseif cmd == "reset" then
        local s = FC:GetSettings()
        s.hudPos = { point = "TOPRIGHT", x = -28, y = -230 }
        if FC.hudFrame then
            FC.hudFrame:ClearAllPoints()
            FC.hudFrame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -28, -230)
        end
        FC:ResetRunState(false)
    elseif cmd == "theme" then
        local s = FC:GetSettings()
        s.theme = (s.theme == "wow") and "navy" or "wow"
        FC:RefreshAllUI()
        FC:Print("Theme: " .. (s.theme == "navy" and "|cff00aeffIllusoryBias Navy & Gold|r" or "|cfff5a623Standard WoW|r"))
    elseif cmd == "separate" or cmd == "minimap" then
        local db = FC:GetDB()
        local nv = not (db.settings.separateMinimapIcon == true)
        db.settings.separateMinimapIcon = nv
        db.separateMinimapIcon = nv
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
        FC:Print("Keep Separate Minimap Icon: " .. (nv and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    else
        FC:Print("Commands: |cfff5a623/fc|r (Settings), |cfff5a623/fc toggle|r (5-Spot HUD), |cfff5a623/fc test|r (Full Preview), |cfff5a623/fc status|r (Diagnostics), |cfff5a623/fc helper|r, |cfff5a623/fc reset|r, |cfff5a623/fc guide|r, |cfff5a623/fc theme|r.")
    end
end

if type(_G.IllusoryBiasHub) == "table" then
    if (not FC.IS_WOWENGINE_HOST) and type(_G.IllusoryBiasHub.RegisterAddon) == "function" then
        _G.IllusoryBiasHub:RegisterAddon("ForeverCrest", {
            title = "ForeverCrest Detector",
            icon = ICON_PATH,
            order = 45,
            isLoaded = function() return true end,
            onOpen = function() FC:ToggleSettingsFrame() end,
            menuActions = {
                { label = "ForeverCrest Settings", fn = function() FC:ToggleSettingsFrame() end },
                { label = "Toggle 5-Spot HUD", fn = function() FC:ToggleHudFrame() end },
                { label = "Test Crest Alert", fn = function() FC:TriggerTestPreview() end },
                { label = "ForeverCrest Guide", fn = function() FC:ShowGuide(1, true) end },
            },
            getMinimapDB = function() return FC:GetDB() end,
            showOwnButton = function() FC:ShowStandaloneMinimapButton() end,
            hideOwnButton = function() FC:HideStandaloneMinimapButton() end,
            isSeparateOptOut = function() local db = FC:GetDB(); return type(db) == "table" and db.separateMinimapIcon == true end,
            setSeparateOptOut = function(v)
                local db = FC:GetDB()
                if type(db) == "table" then
                    db.separateMinimapIcon = v and true or false
                    if type(db.settings) == "table" then db.settings.separateMinimapIcon = db.separateMinimapIcon end
                end
                if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
                    _G.IllusoryBiasHub:RefreshMinimapButtons()
                end
                FC:RefreshAllUI()
            end,
        })
    end
    if type(_G.IllusoryBiasHub.RegisterMatrixCard) == "function" then
        _G.IllusoryBiasHub:RegisterMatrixCard("forevercrest", {
            moduleId = "forevercrest",
            order = 91,
            title = "ForeverCrest (Ruins of Lordaeron Shield)",
            desc = "5-layer Crest of Lordaeron detector, sound alert, Minimap shield pin & party-synced 5-spot HUD.",
            btn = "Open ForeverCrest",
            isAvailable = function() return true end,
            fn = function() FC:ToggleSettingsFrame() end,
        })
    end
end
