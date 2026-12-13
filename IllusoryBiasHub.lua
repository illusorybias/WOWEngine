local addonName, NS = ...
-- ============================================================================
-- IllusoryBiasHub.lua — Shared Version-Elected 3-Tier Suite Minimap & Matrix Hub
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Bundled byte-identically in WOWEngine, ForeverWaves, and Snuggies.
-- Zero external dependencies | Strictly HIGH strata | SetToplevel(true) | MIT
--
-- 3-Tier Minimap Governance (resolved cleanly on PLAYER_LOGIN):
--   Case A (1 standalone addon, no WOWEngine):
--     -> Displays that standalone addon's own branded round .tga minimap button.
--   Case B (2+ standalone addons, NO WOWEngine):
--     -> Auto-combines into ONE shared IllusoryBias Suite minimap button whose
--        compact Quick Menu lists ONLY installed standalones (+ 1-click "Split
--        into Separate Minimap Icons" toggle).
--   Case C (WOWEngine installed + any standalones):
--     -> WOWEngine's round logo (IB-CFR-ROUND.tga) overrides & absorbs all
--        standalone minimap buttons (+ opt-out toggle in Options -> AddOns).
-- ============================================================================

local HUB_REV = 1

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local table, string, math = table, string, math

local existing = _G.IllusoryBiasHub
if type(existing) == "table" and (tonumber(existing.rev) or 0) >= HUB_REV then
    if type(NS) == "table" then
        NS.SuiteHub = existing
    end
    return
end

local Hub = type(existing) == "table" and existing or {}
Hub.rev = HUB_REV
Hub.addons = type(Hub.addons) == "table" and Hub.addons or {}
Hub.addonOrder = type(Hub.addonOrder) == "table" and Hub.addonOrder or {}
Hub.matrixCards = type(Hub.matrixCards) == "table" and Hub.matrixCards or {}
Hub.matrixOrder = type(Hub.matrixOrder) == "table" and Hub.matrixOrder or {}
Hub.host = Hub.host or nil
Hub.combinedButton = Hub.combinedButton or nil
Hub.combinedMenu = Hub.combinedMenu or nil
Hub.splitIcons = (Hub.splitIcons == true)
Hub.loginResolved = (Hub.loginResolved == true)

_G.IllusoryBiasHub = Hub
if type(NS) == "table" then
    NS.SuiteHub = Hub
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

-- Register WOWEngine as the Tier-3 Suite Host (overrides & absorbs standalone icons unless user opts out)
function Hub:RegisterHost(descriptor)
    if type(descriptor) ~= "table" then return end
    Hub.host = descriptor
    if Hub.loginResolved then
        Hub:RefreshMinimapButtons()
    end
end

-- Register a standalone IllusoryBias addon (e.g. "Snuggies", "ForeverWaves", "ForeverRecipes")
-- descriptor fields:
--   id, title, icon, order, isLoaded, onOpen, menuActions (list of {label, fn}),
--   getMinimapDB, showOwnButton, hideOwnButton, isSeparateOptOut, setSeparateOptOut
function Hub:RegisterAddon(id, descriptor)
    if type(id) ~= "string" or id == "" or type(descriptor) ~= "table" then return end
    descriptor.id = id
    if not Hub.addons[id] then
        table.insert(Hub.addonOrder, id)
    end
    Hub.addons[id] = descriptor
    table.sort(Hub.addonOrder, function(a, b)
        local da = Hub.addons[a]
        local db = Hub.addons[b]
        local oa = (type(da) == "table" and tonumber(da.order)) or 50
        local ob = (type(db) == "table" and tonumber(db.order)) or 50
        if oa ~= ob then return oa < ob end
        return tostring(a) < tostring(b)
    end)
    if Hub.loginResolved then
        Hub:RefreshMinimapButtons()
    end
end

-- Register a dynamic Matrix Hub card (shared across WOWEngine & standalone modules)
function Hub:RegisterMatrixCard(id, card)
    if type(id) ~= "string" or id == "" or type(card) ~= "table" then return end
    card.id = id
    if not Hub.matrixCards[id] then
        table.insert(Hub.matrixOrder, id)
    end
    Hub.matrixCards[id] = card
    table.sort(Hub.matrixOrder, function(a, b)
        local ca = Hub.matrixCards[a]
        local cb = Hub.matrixCards[b]
        local oa = (type(ca) == "table" and tonumber(ca.order)) or 50
        local ob = (type(cb) == "table" and tonumber(cb.order)) or 50
        if oa ~= ob then return oa < ob end
        return tostring(a) < tostring(b)
    end)
end

function Hub:GetRegisteredMatrixCards()
    local out = {}
    for _, id in ipairs(Hub.matrixOrder) do
        local c = Hub.matrixCards[id]
        if type(c) == "table" then
            local okAvail = true
            if type(c.isAvailable) == "function" then
                local ok, res = pcall(c.isAvailable)
                okAvail = (ok and res == true)
            end
            if okAvail then
                table.insert(out, c)
            end
        end
    end
    return out
end

function Hub:GetActiveStandaloneAddons()
    local list = {}
    for _, id in ipairs(Hub.addonOrder) do
        local d = Hub.addons[id]
        if type(d) == "table" then
            local active = true
            if type(d.isLoaded) == "function" then
                local ok, res = pcall(d.isLoaded)
                active = (ok and res == true)
            end
            if active then
                table.insert(list, d)
            end
        end
    end
    return list
end

function Hub:IsHostActive()
    if type(Hub.host) == "table" then
        if type(Hub.host.isLoaded) == "function" then
            local ok, res = pcall(Hub.host.isLoaded)
            if ok then return res == true end
        end
        return true
    end
    return (type(_G.WOWEngine) == "table" and _G.WOWEngine.Brand == "IllusoryBias")
end

function Hub:IsHostAllowSeparateIcons()
    if type(Hub.host) == "table" and type(Hub.host.allowSeparateIcons) == "function" then
        local ok, res = pcall(Hub.host.allowSeparateIcons)
        if ok then return res == true end
    end
    return (type(WOWEngineDB) == "table" and WOWEngineDB.allowSeparateStandaloneMinimapIcons == true)
end

function Hub:GetSplitStandaloneMode()
    local active = Hub:GetActiveStandaloneAddons()
    for _, d in ipairs(active) do
        if type(d.getMinimapDB) == "function" then
            local ok, db = pcall(d.getMinimapDB)
            if ok and type(db) == "table" and db.hubSplitMinimapIcons ~= nil then
                return db.hubSplitMinimapIcons == true
            end
        end
    end
    return Hub.splitIcons == true
end

function Hub:SetSplitStandaloneMode(splitFlag)
    Hub.splitIcons = splitFlag and true or false
    local active = Hub:GetActiveStandaloneAddons()
    for _, d in ipairs(active) do
        if type(d.getMinimapDB) == "function" then
            local ok, db = pcall(d.getMinimapDB)
            if ok and type(db) == "table" then
                db.hubSplitMinimapIcons = Hub.splitIcons
            end
        end
    end
    Hub:RefreshMinimapButtons()
end

-- Returns current governance tier: "host", "combined", "single", or "split"
function Hub:GetGovernanceMode()
    local active = Hub:GetActiveStandaloneAddons()
    if Hub:IsHostActive() then
        return "host", active
    end
    if #active >= 2 then
        if Hub:GetSplitStandaloneMode() then
            return "split", active
        end
        return "combined", active
    end
    return "single", active
end

-- Helper for standalone addons to ask if they should show their own minimap button
function Hub:ShouldAddonShowOwnMinimapButton(id)
    local d = Hub.addons[id]
    local mode = Hub:GetGovernanceMode()
    if mode == "host" then
        if Hub:IsHostAllowSeparateIcons() then
            return true
        end
        if type(d) == "table" and type(d.isSeparateOptOut) == "function" then
            local ok, res = pcall(d.isSeparateOptOut)
            if ok and res == true then return true end
        end
        return false
    elseif mode == "combined" then
        if type(d) == "table" and type(d.isSeparateOptOut) == "function" then
            local ok, res = pcall(d.isSeparateOptOut)
            if ok and res == true then return true end
        end
        return false
    end
    return true
end

-- ============================================================================
-- CASE B COMBINED SUITE MINIMAP BUTTON & COMPACT QUICK MENU (2+ Standalones, No WOWEngine)
-- ============================================================================
local function GetCombinedAngle()
    local active = Hub:GetActiveStandaloneAddons()
    for _, d in ipairs(active) do
        if type(d.getMinimapDB) == "function" then
            local ok, db = pcall(d.getMinimapDB)
            if ok and type(db) == "table" and tonumber(db.hubMinimapAngle) then
                return tonumber(db.hubMinimapAngle)
            end
        end
    end
    return 205
end

local function SaveCombinedAngle(deg)
    local active = Hub:GetActiveStandaloneAddons()
    for _, d in ipairs(active) do
        if type(d.getMinimapDB) == "function" then
            local ok, db = pcall(d.getMinimapDB)
            if ok and type(db) == "table" then
                db.hubMinimapAngle = deg
            end
        end
    end
end

local function ToggleCombinedMenu(anchorBtn)
    local menu = Hub.combinedMenu
    if menu and menu:IsShown() then
        menu:Hide()
        return
    end

    if not menu then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        menu = CreateFrame("Frame", "IllusoryBiasSuiteHubMenu", UIParent, template)
        menu:SetFrameStrata("HIGH")
        menu:SetToplevel(true)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        if menu.SetBackdrop then
            pcall(function()
                menu:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 12,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                menu:SetBackdropColor(0.04, 0.10, 0.19, 0.97)
                menu:SetBackdropBorderColor(0.96, 0.65, 0.14, 1.0)
            end)
        end
        if UISpecialFrames then table.insert(UISpecialFrames, "IllusoryBiasSuiteHubMenu") end

        local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetText("|cff00aeffIllusoryBias|r |cffffd100Forever Suite|r")
        menu.title = title

        local closeBtn = CreateFrame("Button", nil, menu, "UIPanelCloseButton")
        closeBtn:SetSize(22, 22)
        closeBtn:SetPoint("TOPRIGHT", -2, -2)
        closeBtn:SetScript("OnClick", function() menu:Hide() end)

        menu.poolBtns = {}
        menu.poolHdrs = {}
        Hub.combinedMenu = menu
    end

    for _, b in ipairs(menu.poolBtns) do b:Hide() end
    for _, h in ipairs(menu.poolHdrs) do h:Hide() end

    local active = Hub:GetActiveStandaloneAddons()
    local y = -32
    local hdrIdx = 0
    local btnIdx = 0

    local function pushHeader(txt)
        hdrIdx = hdrIdx + 1
        local fs = menu.poolHdrs[hdrIdx]
        if not fs then
            fs = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            fs:SetJustifyH("LEFT")
            menu.poolHdrs[hdrIdx] = fs
        end
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", menu, "TOPLEFT", 12, y)
        fs:SetText("|cffffd100" .. tostring(txt) .. "|r")
        fs:Show()
        y = y - 16
    end

    local function pushButton(label, fn)
        btnIdx = btnIdx + 1
        local b = menu.poolBtns[btnIdx]
        if not b then
            b = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
            b:SetSize(206, 22)
            menu.poolBtns[btnIdx] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", menu, "TOPLEFT", 12, y)
        b:SetText(tostring(label or "Open"))
        b:SetScript("OnClick", function()
            menu:Hide()
            SafeCall(fn)
        end)
        b:Show()
        y = y - 24
    end

    for _, d in ipairs(active) do
        pushHeader(d.title or d.id)
        if type(d.menuActions) == "table" and #d.menuActions > 0 then
            for _, act in ipairs(d.menuActions) do
                if type(act) == "table" and act.label and type(act.fn) == "function" then
                    pushButton(act.label, act.fn)
                end
            end
        elseif type(d.onOpen) == "function" then
            pushButton("Open " .. tostring(d.title or d.id), d.onOpen)
        end
        y = y - 4
    end

    pushHeader("Minimap Suite Options")
    pushButton("Split into Separate Minimap Icons", function()
        Hub:SetSplitStandaloneMode(true)
    end)

    menu:SetSize(230, math.abs(y) + 12)
    menu:ClearAllPoints()
    if anchorBtn then
        menu:SetPoint("TOPRIGHT", anchorBtn, "BOTTOMLEFT", 0, -2)
    else
        menu:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    menu:Show()
    menu:Raise()
end

local function EnsureCombinedMinimapButton()
    if not Minimap then return nil end
    local btn = Hub.combinedButton
    if not btn then
        btn = CreateFrame("Button", "IllusoryBiasSuiteMinimapButton", Minimap)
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
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        btn.icon = icon

        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        btn:RegisterForDrag("LeftButton")
        btn:SetScript("OnDragStart", function(self) self._dragging = true end)
        btn:SetScript("OnDragStop", function(self) self._dragging = false end)
        btn:SetScript("OnUpdate", function(self)
            if not self._dragging or not Minimap then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if not mx or not my or not cx or not cy or not scale or scale == 0 then return end
            local deg = math.deg(math.atan2((cy / scale) - my, (cx / scale) - mx))
            SaveCombinedAngle(deg)
            local rad = math.rad(deg)
            self:ClearAllPoints()
            self:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * 80, math.sin(rad) * 80)
        end)
        btn:SetScript("OnClick", function(self)
            ToggleCombinedMenu(self)
        end)
        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            local active = Hub:GetActiveStandaloneAddons()
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("|cff00aeffIllusoryBias|r |cffffd100Forever Suite|r")
            local names = {}
            for _, d in ipairs(active) do table.insert(names, tostring(d.title or d.id)) end
            GameTooltip:AddLine("Active Addons (" .. tostring(#names) .. "): " .. table.concat(names, ", "), 0.85, 0.92, 1.0, true)
            GameTooltip:AddLine("Click: Open Suite Quick Menu  |  Drag: Move", 0.7, 0.95, 0.75)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        Hub.combinedButton = btn
    end

    local active = Hub:GetActiveStandaloneAddons()
    local iconPath = "Interface\\Icons\\INV_Misc_Map_01"
    if active[1] and type(active[1].icon) == "string" and active[1].icon ~= "" then
        iconPath = active[1].icon
    end
    btn.icon:SetTexture(iconPath)
    local rad = math.rad(GetCombinedAngle())
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * 80, math.sin(rad) * 80)
    btn:Show()
    return btn
end

function Hub:RefreshMinimapButtons()
    local mode, active = Hub:GetGovernanceMode()
    if mode == "combined" then
        for _, d in ipairs(active) do
            if Hub:ShouldAddonShowOwnMinimapButton(d.id) then
                SafeCall(d.showOwnButton)
            else
                SafeCall(d.hideOwnButton)
            end
        end
        EnsureCombinedMinimapButton()
    else
        if Hub.combinedButton and Hub.combinedButton.Hide then
            Hub.combinedButton:Hide()
        end
        if Hub.combinedMenu and Hub.combinedMenu.Hide then
            Hub.combinedMenu:Hide()
        end
        for _, d in ipairs(active) do
            if Hub:ShouldAddonShowOwnMinimapButton(d.id) then
                SafeCall(d.showOwnButton)
            else
                SafeCall(d.hideOwnButton)
            end
        end
    end
    if mode == "host" and type(Hub.host) == "table" and type(Hub.host.refreshHostButton) == "function" then
        SafeCall(Hub.host.refreshHostButton)
    end
end

-- Defer final 3-tier minimap absorption strictly to PLAYER_LOGIN so alphabetical addon load order never races!
if not Hub._eventFrame then
    local ef = CreateFrame("Frame")
    ef:RegisterEvent("PLAYER_LOGIN")
    ef:SetScript("OnEvent", function()
        Hub.loginResolved = true
        Hub:RefreshMinimapButtons()
    end)
    Hub._eventFrame = ef
end
