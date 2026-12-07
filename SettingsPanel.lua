local addonName, NS = ...
NS.SettingsPanel = {}
local SP = NS.SettingsPanel

local spCbCounter = 0

local function CreateOptCheckbox(parent, label, getVal, setVal, tooltipText)
    spCbCounter = spCbCounter + 1
    local cbName = "WOWEngineOptCB" .. spCbCounter
    local cb = CreateFrame("CheckButton", cbName, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local builtIn = _G[cbName .. "Text"] or cb.Text
    if builtIn and builtIn.SetText then builtIn:SetText("") end

    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    txt:SetText(label)

    if tooltipText then
        cb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(label, 1.0, 0.85, 0.1)
            GameTooltip:AddLine(tooltipText, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    end

    cb:SetScript("OnClick", function(self)
        pcall(function()
            setVal(self:GetChecked() and true or false)
        end)
    end)
    cb.Refresh = function(self)
        self:SetChecked(getVal() and true or false)
    end
    return cb
end

function SP:Open()
    if not SP.panel then
        SP:Init()
    end
    if Settings and Settings.OpenToCategory then
        local catID = SP.categoryID
        if not catID and SP.category and SP.category.GetID then
            catID = SP.category:GetID()
        end
        if catID then
            local ok = pcall(Settings.OpenToCategory, catID)
            if ok then return end
        end
    end
    if InterfaceOptionsFrame_OpenToCategory and SP.panel then
        pcall(InterfaceOptionsFrame_OpenToCategory, SP.panel)
        pcall(InterfaceOptionsFrame_OpenToCategory, SP.panel)
        return
    end
    if NS.Onboarding and NS.Onboarding.Show then
        NS.Onboarding:Show(1)
    end
end

function SP:Init()
    if SP.panel then return end

    local panel = CreateFrame("Frame", "WOWEngineOptionsPanel", UIParent)
    panel.name = "WOWEngine"

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    local initVerTag = (NS and type(NS.FormatVersionTag) == "function") and NS:FormatVersionTag() or tostring(NS.Version or "dev")
    title:SetText("|cff00aeffWOWEngine|r |cffffd100" .. initVerTag .. " — Quick Config (IllusoryBias)|r")

    local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Built exclusively for World of Warcraft: Forever — Blizzard TOS mail & bag routing, dynamic professions, wave sync, and bug reporter.")

    -- Row 1: Quick Launch Buttons (evenly sized to fit cleanly without overlap)
    local bSetup = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bSetup:SetSize(94, 24)
    bSetup:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -12)
    bSetup:SetText("Setup Wizard")
    bSetup:SetScript("OnClick", function()
        if NS.Onboarding and NS.Onboarding.Show then NS.Onboarding:Show(1) end
    end)

    local bWave = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bWave:SetSize(102, 24)
    bWave:SetPoint("LEFT", bSetup, "RIGHT", 5, 0)
    bWave:SetText("Questie & Wave")
    bWave:SetScript("OnClick", function()
        if NS.WaveTracker and NS.WaveTracker.ShowUI then NS.WaveTracker:ShowUI() end
    end)

    local bMatrices = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bMatrices:SetSize(96, 24)
    bMatrices:SetPoint("LEFT", bWave, "RIGHT", 5, 0)
    bMatrices:SetText("Matrices Hub")
    bMatrices:SetScript("OnClick", function()
        if NS.ToggleMatricesHub then
            NS:ToggleMatricesHub()
        elseif NS.OpenMatricesHub then
            NS:OpenMatricesHub()
        end
    end)

    local bPerf = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bPerf:SetSize(96, 24)
    bPerf:SetPoint("LEFT", bMatrices, "RIGHT", 5, 0)
    bPerf:SetText("Performance")
    bPerf:SetScript("OnClick", function()
        if NS.PerformanceTracker and NS.PerformanceTracker.TogglePerformanceMatrix then
            NS.PerformanceTracker:TogglePerformanceMatrix()
        end
    end)

    local bLedger = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bLedger:SetSize(96, 24)
    bLedger:SetPoint("LEFT", bPerf, "RIGHT", 5, 0)
    bLedger:SetText("Wealth Ledger")
    bLedger:SetScript("OnClick", function()
        if NS.BankSorter and NS.BankSorter.ToggleGoldLedgerWindow then
            NS.BankSorter:ToggleGoldLedgerWindow()
        elseif NS.BankSorter and NS.BankSorter.PrintGoldLedger then
            NS.BankSorter:PrintGoldLedger()
        end
    end)

    local bBug = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bBug:SetSize(82, 24)
    bBug:SetPoint("LEFT", bLedger, "RIGHT", 5, 0)
    bBug:SetText("Bug Report")
    bBug:SetScript("OnClick", function()
        if NS.BugReporter and NS.BugReporter.Show then NS.BugReporter:Show() end
    end)

    -- Section 1: UI, Minimap & Wave Toggles
    local uiHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    uiHeader:SetPoint("TOPLEFT", bSetup, "BOTTOMLEFT", 0, -14)
    uiHeader:SetText("|cffffd100Interface, Visual Theme, Minimap & Wave Sync:|r")

    local themeLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    themeLbl:SetPoint("TOPLEFT", uiHeader, "BOTTOMLEFT", 4, -10)
    themeLbl:SetText("Visual Theme (switches all frames live, no /reload):")

    local themeToggleBtn = nil
    if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
        themeToggleBtn = NS.Theme:CreateThemeToggleButton(panel, { height = 22, minWidth = 140 })
        if themeToggleBtn then
            themeToggleBtn:SetPoint("LEFT", themeLbl, "RIGHT", 10, 0)
        end
    end

    local cbMinimap = CreateOptCheckbox(panel, "Show Minimap Button (Left-Click: Setup | Right-Click: Quick Menu)",
        function() return not (WOWEngineDB and WOWEngineDB.minimapHide) end,
        function(show)
            NS:EnsureDB()
            WOWEngineDB.minimapHide = not show
            if NS.InitMinimapButton then NS:InitMinimapButton() end
        end)
    cbMinimap:SetPoint("TOPLEFT", themeLbl, "BOTTOMLEFT", -4, -10)

    local cbLock = CreateOptCheckbox(panel, "Lock Minimap Button position (prevent accidental dragging)",
        function() return WOWEngineDB and WOWEngineDB.minimapLock end,
        function(v) NS:EnsureDB(); WOWEngineDB.minimapLock = v end)
    cbLock:SetPoint("TOPLEFT", cbMinimap, "BOTTOMLEFT", 0, -2)

    local cbDock = CreateOptCheckbox(panel, "Dock WOWEngine Wave Heading onto Questie Quest List",
        function()
            local ws = NS:GetWaveState()
            return ws and ws.dockQuestieHeader
        end,
        function(v)
            local ws = NS:GetWaveState()
            ws.dockQuestieHeader = v
            if NS.WaveTracker then
                if v then NS.WaveTracker:InitQuestieDock()
                elseif NS.WaveTracker.questieDock then NS.WaveTracker.questieDock:Hide() end
            end
        end)
    cbDock:SetPoint("TOPLEFT", cbLock, "BOTTOMLEFT", 0, -2)

    local cbPrompt = CreateOptCheckbox(panel, "Auto-prompt Wave Gate alert on level-up / login when cap is reached",
        function()
            local ws = NS:GetWaveState()
            return ws and ws.autoPromptEnabled
        end,
        function(v)
            local ws = NS:GetWaveState()
            ws.autoPromptEnabled = v
        end)
    cbPrompt:SetPoint("TOPLEFT", cbDock, "BOTTOMLEFT", 0, -2)

    local cbLoginMsg = CreateOptCheckbox(panel, "Show WOWEngine loaded version line in chat on login / reload",
        function() return not (WOWEngineDB and WOWEngineDB.showLoginVersionMsg == false) end,
        function(v) NS:EnsureDB(); WOWEngineDB.showLoginVersionMsg = v end,
        "Prints a single-line chat status on login/reload showing the loaded TOC version and Interface (e.g., WOWEngine <TOC Version> loaded (Interface 16001)). Also toggleable via /he version on|off.")
    cbLoginMsg:SetPoint("TOPLEFT", cbPrompt, "BOTTOMLEFT", 0, -2)

    local cbSleepBagOff = CreateOptCheckbox(panel, "Disable Lv14+ Sleeping Bag Tracker on this character",
        function()
            if NS.WaveTracker and type(NS.WaveTracker.IsSleepingBagDisabled) == "function" then
                return NS.WaveTracker:IsSleepingBagDisabled()
            end
            return false
        end,
        function(v)
            if NS.WaveTracker and type(NS.WaveTracker.SetSleepingBagDisabled) == "function" then
                NS.WaveTracker:SetSleepingBagDisabled(v)
            end
        end,
        "Per-character toggle (persists across /reload). The tracker also automatically hides whenever this character already owns a Sleeping Bag.")
    cbSleepBagOff:SetPoint("TOPLEFT", cbLoginMsg, "BOTTOMLEFT", 0, -2)

    local cbProfGates = CreateOptCheckbox(panel, "Profession Gate Trainer Alerts",
        function()
            if NS.WaveTracker and type(NS.WaveTracker.IsProfGateAlertsEnabled) == "function" then
                return NS.WaveTracker:IsProfGateAlertsEnabled()
            end
            return not (type(WOWEngineDB) == "table" and WOWEngineDB.profGateEnabled == false)
        end,
        function(v)
            if NS.WaveTracker and type(NS.WaveTracker.SetProfGateAlertsEnabled) == "function" then
                NS.WaveTracker:SetProfGateAlertsEnabled(v)
            else
                NS:EnsureDB()
                WOWEngineDB.profGateEnabled = v and true or false
            end
        end,
        "Event-driven zero-CPU toast whenever a primary or secondary profession meets both skill and character-level requirements for its next WoW: Forever trainer tier (Journeyman / Expert / Artisan). Also controllable via /he profgates.")
    cbProfGates:SetPoint("LEFT", cbSleepBagOff, "LEFT", 348, 0)

    local cbWorldPins = CreateOptCheckbox(panel, "World Map Vendor & Trainer Pins",
        function() return NS.MapPins and NS.MapPins:GetConfig().showWorldPins end,
        function(v)
            if NS.MapPins then
                if type(NS.MapPins.SetWorldPinsEnabled) == "function" then
                    NS.MapPins:SetWorldPinsEnabled(v, true)
                else
                    NS.MapPins:GetConfig().showWorldPins = v
                    NS.MapPins:RefreshAllPins()
                end
            end
        end,
        "Displays Recipe Vendors and Profession Trainers on the World Map (defaults to OFF until enabled here or via /he pins).")
    cbWorldPins:SetPoint("TOPLEFT", cbSleepBagOff, "BOTTOMLEFT", 0, -2)

    local cbMiniPins = CreateOptCheckbox(panel, "Minimap Vendor & Trainer Pins",
        function() return NS.MapPins and NS.MapPins:GetConfig().showMinimapPins end,
        function(v)
            if NS.MapPins then
                if type(NS.MapPins.SetMinimapPinsEnabled) == "function" then
                    NS.MapPins:SetMinimapPinsEnabled(v, true)
                else
                    NS.MapPins:GetConfig().showMinimapPins = v
                    NS.MapPins:RefreshAllPins()
                end
            end
        end,
        "Displays Recipe Vendor and Profession Trainer pins on the Minimap (defaults to OFF until enabled; supports static & rotating minimaps).")
    cbMiniPins:SetPoint("LEFT", cbWorldPins, "LEFT", 268, 0)

    local cbRangeScan = CreateOptCheckbox(panel, "Auto-analyze recipes & skills on minimap range",
        function() return NS.MapPins and NS.MapPins:GetConfig().minimapRangeAnalysis end,
        function(v)
            if NS.MapPins then
                NS.MapPins:GetConfig().minimapRangeAnalysis = v
                if v then NS.MapPins:RunMinimapRangeScan(false) end
            end
        end,
        "Automatically analyzes vendors and trainers when you enter minimap range against known recipes, bag/bank ownership, required skill level, and local SavedVariables overrides.")
    cbRangeScan:SetPoint("TOPLEFT", cbWorldPins, "BOTTOMLEFT", 0, -2)

    local cbLimitedVendors = CreateOptCheckbox(panel, "Include Limited-Supply / Camped BoE Vendors in alerts & pins",
        function() return type(WOWEngineDB) == "table" and WOWEngineDB.showLimitedSupplyVendors == true end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.showLimitedSupplyVendors = v and true or false
            if NS.MapPins and type(NS.MapPins.RefreshAllPins) == "function" then
                NS.MapPins:RefreshAllPins()
            end
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.matrixFrame and NS.VendorRecipeAlert.matrixFrame:IsShown() then
                pcall(function() NS.VendorRecipeAlert:RefreshRecipeMatrix() end)
            end
        end,
        "Defaults to OFF so camped limited-supply BoE vendors (e.g., Tunkk in Hammerfall) do not clutter default locator alerts unless you explicitly opt in.")
    cbLimitedVendors:SetPoint("TOPLEFT", cbRangeScan, "BOTTOMLEFT", 0, -2)

    local bPinsHub = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bPinsHub:SetSize(134, 20)
    bPinsHub:SetPoint("LEFT", cbRangeScan, "LEFT", 358, 0)
    bPinsHub:SetText("Map Pins & Range")
    bPinsHub:SetScript("OnClick", function()
        if NS.MapPins and NS.MapPins.ToggleControlWindow then
            NS.MapPins:ToggleControlWindow()
        end
    end)

    -- Section 2: Mail Routing & Companion Safeguards
    local mailHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    mailHeader:SetPoint("TOPLEFT", cbLimitedVendors, "BOTTOMLEFT", 0, -10)
    mailHeader:SetText("|cffffd100Mail Routing & Safeguards:|r")

    local cbAlto = CreateOptCheckbox(panel, "Sync alts, professions, equipped bags & gold from Altoholic / DataStore",
        function() return WOWEngineDB and WOWEngineDB.syncAltoholic end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.syncAltoholic = v
            if v and NS.Roster and NS.Roster.ScanAll then NS.Roster:ScanAll(true) end
        end)
    cbAlto:SetPoint("TOPLEFT", mailHeader, "BOTTOMLEFT", 0, -6)

    local cbKeepOwn = CreateOptCheckbox(panel, "Keep mats on this character if it is assigned to that profession/category",
        function() return WOWEngineDB and WOWEngineDB.keepOwnCategoryMats end,
        function(v) NS:EnsureDB(); WOWEngineDB.keepOwnCategoryMats = v end)
    cbKeepOwn:SetPoint("TOPLEFT", cbAlto, "BOTTOMLEFT", 0, -2)

    local cbMC = CreateOptCheckbox(panel, "Protect reagents queued in Mastercraft from being mailed",
        function() return WOWEngineDB and WOWEngineDB.protectMastercraftQueue end,
        function(v) NS:EnsureDB(); WOWEngineDB.protectMastercraftQueue = v end)
    cbMC:SetPoint("TOPLEFT", cbKeepOwn, "BOTTOMLEFT", 0, -2)

    local cbAuc = CreateOptCheckbox(panel, "Protect items flagged by Auctionator holds",
        function() return WOWEngineDB and WOWEngineDB.protectAuctionatorPosted end,
        function(v) NS:EnsureDB(); WOWEngineDB.protectAuctionatorPosted = v end)
    cbAuc:SetPoint("TOPLEFT", cbMC, "BOTTOMLEFT", 0, -2)

    local cbMailEqBoE = CreateOptCheckbox(panel, "Include Equippable Disenchantable BoEs in Mailer",
        function() return not (WOWEngineDB and WOWEngineDB.mailEquippableDisenchantableBoEs == false) end,
        function(v) NS:EnsureDB(); WOWEngineDB.mailEquippableDisenchantableBoEs = v end,
        "When enabled, all disenchantable BoE gear (Uncommon, Rare, and Epic armor/weapons) is routed to your Enchanter/Bank Alt even if your current character can equip it. When disabled, BoEs equippable by the current character are skipped.")
    cbMailEqBoE:SetPoint("TOPLEFT", cbAuc, "BOTTOMLEFT", 0, -2)

    local cbSuppressMC = CreateOptCheckbox(panel, "Suppress Mastercraft 'Send materials to an alt' auto-popup at mailbox",
        function() return not (WOWEngineDB and WOWEngineDB.suppressMastercraftMailPopup == false) end,
        function(v)
            if NS and type(NS.ApplyMastercraftSuppression) == "function" then
                NS:ApplyMastercraftSuppression(v)
            else
                WOWEngineDB.suppressMastercraftMailPopup = v
            end
        end,
        "When enabled, Mastercraft's 'Send materials to an alt' window is auto-hidden on mailbox open so WOWEngine's mail controls stay unobstructed. You can still open Mastercraft's window anytime using the 'Mastercraft Mail' button or /he mcmail.")
    cbSuppressMC:SetPoint("TOPLEFT", cbMailEqBoE, "BOTTOMLEFT", 0, -2)

    -- Quick Mode Toggle Buttons
    local bMultiMode = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bMultiMode:SetSize(215, 22)
    bMultiMode:SetPoint("TOPLEFT", cbSuppressMC, "BOTTOMLEFT", 0, -8)

    local bMcMode = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bMcMode:SetSize(195, 22)
    bMcMode:SetPoint("LEFT", bMultiMode, "RIGHT", 8, 0)

    local bMutedMgr = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bMutedMgr:SetSize(148, 22)
    bMutedMgr:SetPoint("LEFT", bMcMode, "RIGHT", 8, 0)
    bMutedMgr:SetText("Muted Vendors & Zones")
    bMutedMgr:SetScript("OnClick", function()
        if NS.Mutes and type(NS.Mutes.OpenMutedManager) == "function" then
            NS.Mutes:OpenMutedManager()
        end
    end)

    local function RefreshModeButtons()
        if WOWEngineDB and WOWEngineDB.multiAltMode == "priority" then
            bMultiMode:SetText("Multi-Alt: Priority (Alt #1)")
        else
            bMultiMode:SetText("Multi-Alt: Round-Robin (Split)")
        end
        if WOWEngineDB and WOWEngineDB.mastercraftPriority == "profit" then
            bMcMode:SetText("Mastercraft: Profitability (AH)")
        else
            bMcMode:SetText("Mastercraft: Leveling Use")
        end
    end

    bMultiMode:SetScript("OnClick", function()
        WOWEngineDB.multiAltMode = (WOWEngineDB.multiAltMode == "roundrobin") and "priority" or "roundrobin"
        RefreshModeButtons()
    end)

    bMcMode:SetScript("OnClick", function()
        WOWEngineDB.mastercraftPriority = (WOWEngineDB.mastercraftPriority == "leveling") and "profit" or "leveling"
        RefreshModeButtons()
    end)

    -- Section 3: Companion Addon Requirements & Live Status
    local reqHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    reqHeader:SetPoint("TOPLEFT", bMultiMode, "BOTTOMLEFT", 0, -14)
    reqHeader:SetText("|cffffd100Required Companion Addons for Optimal Functionality:|r")

    local bCompLinks = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    bCompLinks:SetSize(166, 20)
    bCompLinks:SetPoint("LEFT", reqHeader, "RIGHT", 12, 0)
    bCompLinks:SetText("Copy CurseForge Links...")
    bCompLinks:SetScript("OnClick", function()
        if NS.OpenCompanionDependenciesWindow then
            NS:OpenCompanionDependenciesWindow()
        end
    end)

    local reqBody = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    reqBody:SetPoint("TOPLEFT", reqHeader, "BOTTOMLEFT", 0, -6)
    reqBody:SetWidth(545)
    reqBody:SetJustifyH("LEFT")

    local function RefreshReqStatus()
        local hasAlto, hasMC, hasQst, hasAuc, missingList = NS:GetCompanionAddonStatus()
        local alto = hasAlto and "|cff00ff00Connected|r" or "|cffff5555Missing|r"
        local mc = hasMC and "|cff00ff00Connected|r" or "|cffff5555Missing|r"
        local qst = hasQst and "|cff00ff00Connected|r" or "|cffff5555Missing|r"
        local auc = hasAuc and "|cff00ff00Connected|r" or "|cffff5555Missing|r"
        local warnLine = (#missingList > 0)
            and ("|cffff9900Warning:|r Missing " .. tostring(#missingList) .. "/4 recommended addons (" .. table.concat(missingList, ", ") .. ") — click 'Copy CurseForge Links...' or run /he deps.\n")
            or "|cff00ff88All 4/4 recommended companion addons are connected!|r\n"
        reqBody:SetText(string.format(
            "%s" ..
            "Live Status -> Altoholic: %s  |  Mastercraft: %s  |  Questie: %s  |  Auctionator: %s\n" ..
            "  * |cffffd100Without Altoholic:|r Offline alt bag/bank/fishing-pole routing, played-time priority & offline roster/gold sync are limited.\n" ..
            "  * |cffffd100Without Mastercraft:|r Queued reagent holds, favorite/profit ranking & cross-alt yellow/orange recipe checks fall back to skill brackets.\n" ..
            "  * |cffffd100Without Questie:|r Docked Wave Heading falls back to Blizzard's default tracker or standalone HUD.\n" ..
            "  * |cffffd100Without Auctionator:|r Auction hold protection (keeping AH-flagged items from being mailed) & live AH price/profit checks are disabled.",
            warnLine, alto, mc, qst, auc
        ))
    end

    panel:SetScript("OnShow", function()
        if title and title.SetText then
            local liveTag = (NS and type(NS.FormatVersionTag) == "function") and NS:FormatVersionTag() or tostring(NS.Version or "dev")
            title:SetText("|cff00aeffWOWEngine|r |cffffd100" .. liveTag .. " — Quick Config (IllusoryBias)|r")
        end
        cbMinimap:Refresh()
        cbLock:Refresh()
        cbDock:Refresh()
        cbPrompt:Refresh()
        cbLoginMsg:Refresh()
        cbSleepBagOff:Refresh()
        cbProfGates:Refresh()
        cbWorldPins:Refresh()
        cbMiniPins:Refresh()
        cbRangeScan:Refresh()
        cbLimitedVendors:Refresh()
        cbAlto:Refresh()
        cbKeepOwn:Refresh()
        cbMC:Refresh()
        cbAuc:Refresh()
        cbMailEqBoE:Refresh()
        cbSuppressMC:Refresh()
        RefreshModeButtons()
        RefreshReqStatus()
    end)

    -- Register with modern Settings API (NEVER overwrite category.ID; keep Blizzard's numeric ID for OpenToCategory!)
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, panel.name, panel.name)
        if ok and category then
            pcall(Settings.RegisterAddOnCategory, category)
            SP.category = category
            if category.GetID then
                SP.categoryID = category:GetID()
            elseif category.ID then
                SP.categoryID = category.ID
            end
        end
    elseif InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, panel)
    end

    SP.panel = panel
end

local spInit = CreateFrame("Frame")
spInit:RegisterEvent("ADDON_LOADED")
spInit:RegisterEvent("PLAYER_LOGIN")
spInit:SetScript("OnEvent", function(self, event, arg1)
    if (event == "ADDON_LOADED" and arg1 == addonName) or event == "PLAYER_LOGIN" then
        pcall(function() SP:Init() end)
    end
end)
