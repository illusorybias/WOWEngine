local addonName, NS = ...
NS.SettingsPanel = {}
local SP = NS.SettingsPanel

local pairs, ipairs, type, tostring, pcall = pairs, ipairs, type, tostring, pcall
local table, string = table, string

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
        local ok, v = pcall(getVal)
        self:SetChecked((ok and v) and true or false)
    end
    return cb
end

local function CreateSubHeader(parent, titleText, subText)
    local t = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -14)
    t:SetText(titleText)

    local s = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
    s:SetWidth(580)
    s:SetJustifyH("LEFT")
    s:SetText(subText or "")
    return t, s
end

local function CreateActionButton(parent, width, height, label, onClick)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(width, height or 24)
    btn:SetText(label)
    btn:SetScript("OnClick", function()
        pcall(onClick)
    end)
    return btn
end

local function GetSnuggiesModuleMode()
    local mods = _G.WOWEngineModules
    local sm = type(mods) == "table" and mods["Snuggies"] or nil
    if type(sm) == "table" and sm.standalone then
        return "standalone", "|cff00ff88Standalone Addon (Snuggies)|r — Embedded WOWEngine_Snuggies auto-yielded cleanly."
    end
    if (NS.subAddonLoaded and NS.subAddonLoaded["WOWEngine_Snuggies"]) or NS.Snuggies or _G.Snuggies then
        return "embedded", "|cff00aeffEmbedded Sub-Addon (WOWEngine_Snuggies)|r — Active inside WOWEngine."
    end
    return "disabled", "|cffff9900Disabled|r — Enable |cffffd100WOWEngine_Snuggies|r or install standalone |cffffd100Snuggies|r in the AddOn List."
end

local function GetWavesModuleMode()
    local mods = _G.WOWEngineModules
    local fm = type(mods) == "table" and mods["ForeverWaves"] or nil
    if type(fm) == "table" and fm.loaded and fm.standalone ~= false then
        return "standalone", "|cff00ff88Standalone Addon (ForeverWaves)|r — Embedded WOWEngine_Waves auto-yielded cleanly."
    end
    if (NS.subAddonLoaded and NS.subAddonLoaded["WOWEngine_Waves"]) or NS.WavePlanner then
        return "embedded", "|cff00aeffEmbedded Sub-Addon (WOWEngine_Waves)|r — Active inside WOWEngine."
    end
    return "disabled", "|cffff9900Disabled|r — Enable |cffffd100WOWEngine_Waves|r or install standalone |cffffd100ForeverWaves|r in the AddOn List."
end

local function GetForeverPortModuleMode()
    local mods = _G.WOWEngineModules
    local fp = type(mods) == "table" and mods["ForeverPort"] or nil
    if type(fp) == "table" and fp.standalone then
        return "standalone", "|cff00ff88Standalone Addon (ForeverPort)|r — Embedded WOWEngine_ForeverPort auto-yielded cleanly."
    end
    if (NS.subAddonLoaded and NS.subAddonLoaded["WOWEngine_ForeverPort"]) or NS.ForeverPort or _G.ForeverPort then
        return "embedded", "|cff00aeffEmbedded Sub-Addon (WOWEngine_ForeverPort)|r — Active inside WOWEngine."
    end
    return "disabled", "|cffff9900Disabled|r — Enable |cffffd100WOWEngine_ForeverPort|r or install standalone |cffffd100ForeverPort|r in the AddOn List."
end

local function GetForeverBarkerModuleMode()
    local mods = _G.WOWEngineModules
    local fb = type(mods) == "table" and mods["ForeverBarker"] or nil
    if type(fb) == "table" and fb.standalone then
        return "standalone", "|cff00ff88Standalone Addon (ForeverBarker)|r — Embedded WOWEngine_ForeverBarker auto-yielded cleanly."
    end
    if (NS.subAddonLoaded and NS.subAddonLoaded["WOWEngine_ForeverBarker"]) or NS.ForeverBarker or _G.ForeverBarker then
        return "embedded", "|cff00aeffEmbedded Sub-Addon (WOWEngine_ForeverBarker)|r — Active inside WOWEngine."
    end
    return "disabled", "|cffff9900Disabled|r — Enable |cffffd100WOWEngine_ForeverBarker|r or install standalone |cffffd100ForeverBarker|r in the AddOn List."
end

local function GetForeverSenseModuleMode()
    local mods = _G.WOWEngineModules
    local fs = type(mods) == "table" and mods["ForeverSense"] or nil
    if type(fs) == "table" and fs.standalone then
        return "standalone", "|cff00ff88Standalone Addon (ForeverSense)|r -- Embedded WOWEngine_ForeverSense auto-yielded cleanly."
    end
    if (NS.subAddonLoaded and NS.subAddonLoaded["WOWEngine_ForeverSense"]) or NS.ForeverSense or _G.ForeverSense then
        return "embedded", "|cff00aeffEmbedded Sub-Addon (WOWEngine_ForeverSense)|r -- Active inside WOWEngine."
    end
    return "disabled", "|cffff9900Disabled|r -- Enable |cffffd100WOWEngine_ForeverSense|r or install standalone |cffffd100ForeverSense|r in the AddOn List."
end

local function GetForeverCrestModuleMode()
    local mods = _G.WOWEngineModules
    local fc = type(mods) == "table" and mods["ForeverCrest"] or nil
    if type(fc) == "table" and fc.standalone then
        return "standalone", "|cff00ff88Standalone Addon (ForeverCrest)|r -- Embedded WOWEngine_ForeverCrest auto-yielded cleanly."
    end
    if (NS.subAddonLoaded and NS.subAddonLoaded["WOWEngine_ForeverCrest"]) or NS.ForeverCrest or _G.ForeverCrest then
        return "embedded", "|cff00aeffEmbedded Sub-Addon (WOWEngine_ForeverCrest)|r -- Active inside WOWEngine."
    end
    return "disabled", "|cffff9900Disabled|r -- Enable |cffffd100WOWEngine_ForeverCrest|r or install standalone |cffffd100ForeverCrest|r in the AddOn List."
end

local function GetForeverNemesisModuleMode()
    local mods = _G.WOWEngineModules
    local fn = type(mods) == "table" and mods["ForeverNemesis"] or nil
    if type(fn) == "table" and fn.standalone then
        return "standalone", "|cff00ff88Standalone Addon (ForeverNemesis)|r -- Embedded WOWEngine_ForeverNemesis auto-yielded cleanly."
    end
    if (NS.subAddonLoaded and NS.subAddonLoaded["WOWEngine_ForeverNemesis"]) or NS.ForeverNemesis or _G.ForeverNemesis then
        return "embedded", "|cff00aeffEmbedded Sub-Addon (WOWEngine_ForeverNemesis)|r -- Active inside WOWEngine."
    end
    return "disabled", "|cffff9900Disabled|r -- Enable |cffffd100WOWEngine_ForeverNemesis|r or install standalone |cffffd100ForeverNemesis|r in the AddOn List."
end

local function RegisterSubcategoryPanel(subKey, subTitle, subPanel)
    SP.subPanels = SP.subPanels or {}
    SP.subCategories = SP.subCategories or {}
    SP.subPanels[subKey] = subPanel
    subPanel.name = subTitle
    subPanel.parent = SP.panel and SP.panel.name or "WOWEngine"

    if Settings and Settings.RegisterCanvasLayoutSubcategory and SP.category then
        local ok, subCat = pcall(Settings.RegisterCanvasLayoutSubcategory, SP.category, subPanel, subTitle, subTitle)
        if ok and subCat then
            SP.subCategories[subKey] = subCat
            return subCat
        end
    elseif InterfaceOptions_AddCategory then
        pcall(InterfaceOptions_AddCategory, subPanel)
    end
    return nil
end

function SP:Open(subKey)
    if not SP.panel then
        SP:Init()
    end
    if Settings and Settings.OpenToCategory then
        local targetCat = (subKey and SP.subCategories and SP.subCategories[subKey]) or SP.category
        local catID = nil
        if targetCat and targetCat.GetID then
            catID = targetCat:GetID()
        elseif targetCat and targetCat.ID then
            catID = targetCat.ID
        elseif not subKey then
            catID = SP.categoryID
        end
        if catID then
            local ok = pcall(Settings.OpenToCategory, catID)
            if ok then return end
        end
    end
    local targetPanel = (subKey and SP.subPanels and SP.subPanels[subKey]) or SP.panel
    if InterfaceOptionsFrame_OpenToCategory and targetPanel then
        pcall(InterfaceOptionsFrame_OpenToCategory, targetPanel)
        pcall(InterfaceOptionsFrame_OpenToCategory, targetPanel)
        return
    end
    if NS.Onboarding and NS.Onboarding.Show then
        NS.Onboarding:Show(1)
    end
end

function SP:Init()
    if SP.panel then return end

    -- ============================================================
    -- TOP-LEVEL PANEL: WOWEngine (Overview, Quick Launch, Theme & General)
    -- ============================================================
    local panel = CreateFrame("Frame", "WOWEngineOptionsPanel", UIParent)
    panel.name = "WOWEngine"

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    local initVerTag = (NS and type(NS.FormatVersionTag) == "function") and NS:FormatVersionTag() or tostring(NS.Version or "dev")
    title:SetText("|cff00aeffWOWEngine|r |cffffd100" .. initVerTag .. " — Overview & Quick Config (IllusoryBias)|r")

    local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(585)
    sub:SetJustifyH("LEFT")
    sub:SetText("Built exclusively for World of Warcraft: Forever (Interface 16001). Expand |cffffd100+ WOWEngine|r on the left to configure individual modules.")

    -- Row 1: Quick Launch Buttons
    local bSetup = CreateActionButton(panel, 94, 24, "Setup Wizard", function()
        if NS.Onboarding and NS.Onboarding.Show then NS.Onboarding:Show(1) end
    end)
    bSetup:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -12)

    local bMatrices = CreateActionButton(panel, 98, 24, "Spreadsheets", function()
        if NS.ToggleMatricesHub then NS:ToggleMatricesHub()
        elseif NS.OpenMatricesHub then NS:OpenMatricesHub() end
    end)
    bMatrices:SetPoint("LEFT", bSetup, "RIGHT", 6, 0)

    local bWave = CreateActionButton(panel, 98, 24, "Wave Planner", function()
        if NS.WaveTracker and NS.WaveTracker.ShowUI then
            NS.WaveTracker:ShowUI()
        elseif NS.Print then
            NS:Print("|cffff9900Wave Planner module is currently disabled in the AddOn List.|r")
        end
    end)
    bWave:SetPoint("LEFT", bMatrices, "RIGHT", 6, 0)

    local bSnug = CreateActionButton(panel, 96, 24, "Snuggies Hub", function()
        local api = NS.Snuggies or _G.Snuggies
        if api and api.ToggleMainUI then
            api:ToggleMainUI()
        elseif NS.Print then
            NS:Print("|cffff9900Snuggies module is currently disabled in the AddOn List.|r")
        end
    end)
    bSnug:SetPoint("LEFT", bWave, "RIGHT", 6, 0)

    local bLedger = CreateActionButton(panel, 96, 24, "Wealth Ledger", function()
        if NS.BankSorter and NS.BankSorter.ToggleGoldLedgerWindow then
            NS.BankSorter:ToggleGoldLedgerWindow()
        elseif NS.BankSorter and NS.BankSorter.PrintGoldLedger then
            NS.BankSorter:PrintGoldLedger()
        end
    end)
    bLedger:SetPoint("LEFT", bSnug, "RIGHT", 6, 0)

    local bBug = CreateActionButton(panel, 82, 24, "Bug Report", function()
        if NS.BugReporter and NS.BugReporter.Show then NS.BugReporter:Show() end
    end)
    bBug:SetPoint("LEFT", bLedger, "RIGHT", 6, 0)

    -- General & Theme Section
    local uiHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    uiHeader:SetPoint("TOPLEFT", bSetup, "BOTTOMLEFT", 0, -16)
    uiHeader:SetText("|cffffd100General Interface, Visual Theme & Minimap:|r")

    local themeLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    themeLbl:SetPoint("TOPLEFT", uiHeader, "BOTTOMLEFT", 4, -10)
    themeLbl:SetText("Visual Theme (switches all frames live, no /reload):")

    if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
        local themeToggleBtn = NS.Theme:CreateThemeToggleButton(panel, { height = 22, minWidth = 148 })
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

    local cbSepMinimap = CreateOptCheckbox(panel, "Allow Separate Standalone Minimap Icons (Snuggies / Waves / Port / Barker)",
        function() return type(WOWEngineDB) == "table" and WOWEngineDB.allowSeparateStandaloneMinimapIcons == true end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.allowSeparateStandaloneMinimapIcons = v and true or false
            if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
                pcall(_G.IllusoryBiasHub.RefreshMinimapButtons, _G.IllusoryBiasHub)
            end
        end,
        "Defaults to OFF so WOWEngine's round emblem cleanly overrides & absorbs standalone Snuggies / ForeverWaves / ForeverPort / ForeverBarker minimap buttons into one unified Quick Menu. Enable if you prefer separate icons.")
    cbSepMinimap:SetPoint("TOPLEFT", cbLock, "BOTTOMLEFT", 0, -2)

    local cbLoginMsg = CreateOptCheckbox(panel, "Show WOWEngine loaded version line in chat on login / reload",
        function() return not (WOWEngineDB and WOWEngineDB.showLoginVersionMsg == false) end,
        function(v) NS:EnsureDB(); WOWEngineDB.showLoginVersionMsg = v end,
        "Prints a single-line chat status on login/reload showing the loaded TOC version and Interface (16001). Also toggleable via /he version on|off.")
    cbLoginMsg:SetPoint("TOPLEFT", cbSepMinimap, "BOTTOMLEFT", 0, -2)

    -- Modular Sub-Addon Status Section
    local modHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    modHeader:SetPoint("TOPLEFT", cbLoginMsg, "BOTTOMLEFT", 0, -14)
    modHeader:SetText("|cffffd100Modular Suite Status (Standalone vs. Embedded Sub-Addons):|r")

    local modBody = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    modBody:SetPoint("TOPLEFT", modHeader, "BOTTOMLEFT", 4, -6)
    modBody:SetWidth(575)
    modBody:SetJustifyH("LEFT")

    local function RefreshModStatus()
        local _, snugTxt = GetSnuggiesModuleMode()
        local _, waveTxt = GetWavesModuleMode()
        local _, portTxt = GetForeverPortModuleMode()
        local _, barkTxt = GetForeverBarkerModuleMode()
        local _, senseTxt = GetForeverSenseModuleMode()
        local _, crestTxt = GetForeverCrestModuleMode()
        local _, nemTxt = GetForeverNemesisModuleMode()
        modBody:SetText(string.format(
            "  • |cffffd100Snuggies & Sleeping Bag:|r %s\n  • |cffffd100ForeverWaves Planner:|r %s\n  • |cffffd100ForeverPort Inn Network:|r %s\n  • |cffffd100ForeverBarker Market:|r %s\n  • |cffffd100ForeverSense Swapper:|r %s\n  • |cffffd100ForeverCrest Detector:|r %s\n  • |cffffd100ForeverNemesis PvP Scanner:|r %s",
            snugTxt, waveTxt, portTxt, barkTxt, senseTxt, crestTxt, nemTxt
        ))
    end

    -- Companion Addon Requirements & Live Status
    local reqHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    reqHeader:SetPoint("TOPLEFT", modBody, "BOTTOMLEFT", -4, -16)
    reqHeader:SetText("|cffffd100Required Companion Addons for Optimal Functionality:|r")

    local bCompLinks = CreateActionButton(panel, 166, 20, "Copy CurseForge Links...", function()
        if NS.OpenCompanionDependenciesWindow then NS:OpenCompanionDependenciesWindow() end
    end)
    bCompLinks:SetPoint("LEFT", reqHeader, "RIGHT", 12, 0)

    local reqBody = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    reqBody:SetPoint("TOPLEFT", reqHeader, "BOTTOMLEFT", 0, -6)
    reqBody:SetWidth(575)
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
            title:SetText("|cff00aeffWOWEngine|r |cffffd100" .. liveTag .. " — Overview & Quick Config (IllusoryBias)|r")
        end
        cbMinimap:Refresh()
        cbLock:Refresh()
        cbSepMinimap:Refresh()
        cbLoginMsg:Refresh()
        RefreshModStatus()
        RefreshReqStatus()
    end)

    -- Register top-level category FIRST so SP.category is populated for all + subcategories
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

    -- ============================================================
    -- SUBCATEGORY 1: Snuggies & Sleeping Bag
    -- ============================================================
    local pSnug = CreateFrame("Frame", "WOWEngineOptSubSnuggies", UIParent)
    local _, sSnug = CreateSubHeader(pSnug,
        "|cff00aeffWOWEngine|r — |cfff5a623Snuggies & Sleeping Bag|r",
        "Cozy Sleeping Bag camp party invites, refresh toasts, H/A leaderboard, and Lv14+ Sleeping Bag Quest Tracker with cross-continent transit arrow.")

    local snugStatusLbl = pSnug:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    snugStatusLbl:SetPoint("TOPLEFT", sSnug, "BOTTOMLEFT", 0, -12)
    snugStatusLbl:SetWidth(575)
    snugStatusLbl:SetJustifyH("LEFT")

    local cbSleepBagOff = CreateOptCheckbox(pSnug, "Disable Lv14+ Sleeping Bag Tracker on this character",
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
    cbSleepBagOff:SetPoint("TOPLEFT", snugStatusLbl, "BOTTOMLEFT", 0, -12)

    local bOpenSnug = CreateActionButton(pSnug, 148, 24, "Open Snuggies Hub", function()
        local api = NS.Snuggies or _G.Snuggies
        if api and api.ToggleMainUI then
            api:ToggleMainUI()
        elseif NS.Print then
            NS:Print("|cffff9900Snuggies module is disabled. Enable WOWEngine_Snuggies or standalone Snuggies in the AddOn List.|r")
        end
    end)
    bOpenSnug:SetPoint("TOPLEFT", cbSleepBagOff, "BOTTOMLEFT", 0, -14)

    local bOpenBag = CreateActionButton(pSnug, 178, 24, "Sleeping Bag Quest Tracker", function()
        if NS.WaveTracker and NS.WaveTracker.ToggleSleepingBagTracker then
            NS.WaveTracker:ToggleSleepingBagTracker()
        elseif NS.SleepingBagTracker and NS.SleepingBagTracker.ToggleUI then
            NS.SleepingBagTracker:ToggleUI()
        elseif NS.Print then
            NS:Print("|cffff9900Sleeping Bag Tracker is disabled. Enable WOWEngine_Snuggies or standalone Snuggies in the AddOn List.|r")
        end
    end)
    bOpenBag:SetPoint("LEFT", bOpenSnug, "RIGHT", 8, 0)

    local bBagArrow = CreateActionButton(pSnug, 152, 24, "Toggle Nav Arrow", function()
        local sb = NS.SleepingBagTracker or (_G.WOWEngineModules and _G.WOWEngineModules["SleepingBagTracker"] and _G.WOWEngineModules["SleepingBagTracker"].api)
        if sb and sb.ToggleArrow then
            sb:ToggleArrow()
        elseif NS.WaveTracker and NS.WaveTracker.PinSleepingBagStep then
            NS.WaveTracker:PinSleepingBagStep()
        elseif NS.Print then
            NS:Print("|cffff9900Sleeping Bag Tracker is disabled. Enable WOWEngine_Snuggies or standalone Snuggies in the AddOn List.|r")
        end
    end)
    bBagArrow:SetPoint("LEFT", bOpenBag, "RIGHT", 8, 0)

    pSnug:SetScript("OnShow", function()
        local _, txt = GetSnuggiesModuleMode()
        snugStatusLbl:SetText("|cffffd100Module Mode:|r " .. txt)
        cbSleepBagOff:Refresh()
    end)
    RegisterSubcategoryPanel("snuggies", "Snuggies & Sleeping Bag", pSnug)

    -- ============================================================
    -- SUBCATEGORY 2: ForeverWaves Planner
    -- ============================================================
    local pWaves = CreateFrame("Frame", "WOWEngineOptSubWaves", UIParent)
    local _, sWaves = CreateSubHeader(pWaves,
        "|cff00aeffWOWEngine|r — |cfff5a623ForeverWaves Planner|r",
        "Multi-Alt Wave Planner 2.0 deterministic roster optimizer (5 Waves x 19 Phases), native in-game Gantt Chart, and Questie docked HUD.")

    local wavesStatusLbl = pWaves:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    wavesStatusLbl:SetPoint("TOPLEFT", sWaves, "BOTTOMLEFT", 0, -12)
    wavesStatusLbl:SetWidth(575)
    wavesStatusLbl:SetJustifyH("LEFT")

    local cbDock = CreateOptCheckbox(pWaves, "Dock WOWEngine Wave Heading onto Questie Quest List",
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
    cbDock:SetPoint("TOPLEFT", wavesStatusLbl, "BOTTOMLEFT", 0, -12)

    local cbPrompt = CreateOptCheckbox(pWaves, "Auto-prompt Wave Gate alert on level-up / login when cap is reached",
        function()
            local ws = NS:GetWaveState()
            return ws and ws.autoPromptEnabled
        end,
        function(v)
            local ws = NS:GetWaveState()
            ws.autoPromptEnabled = v
        end)
    cbPrompt:SetPoint("TOPLEFT", cbDock, "BOTTOMLEFT", 0, -4)

    local bOpenWaveDash = CreateActionButton(pWaves, 140, 24, "Wave Dashboard", function()
        if NS.WaveTracker and NS.WaveTracker.ShowUI then
            NS.WaveTracker:ShowUI()
        end
    end)
    bOpenWaveDash:SetPoint("TOPLEFT", cbPrompt, "BOTTOMLEFT", 0, -14)

    local bOpenWizard = CreateActionButton(pWaves, 152, 24, "Plan Builder Wizard", function()
        if NS.WavePlanner and NS.WavePlanner.OpenPlanWizard then
            NS.WavePlanner:OpenPlanWizard()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverWaves module is disabled. Enable WOWEngine_Waves or standalone ForeverWaves in the AddOn List.|r")
        end
    end)
    bOpenWizard:SetPoint("LEFT", bOpenWaveDash, "RIGHT", 8, 0)

    local bOpenGantt = CreateActionButton(pWaves, 146, 24, "In-Game Gantt Chart", function()
        if NS.WaveGantt and NS.WaveGantt.Toggle then
            NS.WaveGantt:Toggle()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverWaves module is disabled. Enable WOWEngine_Waves or standalone ForeverWaves in the AddOn List.|r")
        end
    end)
    bOpenGantt:SetPoint("LEFT", bOpenWizard, "RIGHT", 8, 0)

    pWaves:SetScript("OnShow", function()
        local _, txt = GetWavesModuleMode()
        wavesStatusLbl:SetText("|cffffd100Module Mode:|r " .. txt)
        cbDock:Refresh()
        cbPrompt:Refresh()
    end)
    RegisterSubcategoryPanel("waves", "ForeverWaves Planner", pWaves)

    -- ============================================================
    -- SUBCATEGORY 3: Recipes, Vendors & Map Pins
    -- ============================================================
    local pRec = CreateFrame("Frame", "WOWEngineOptSubRecipes", UIParent)
    local _, sRec = CreateSubHeader(pRec,
        "|cff00aeffWOWEngine|r — |cfff5a623Recipes, Vendors & Map Pins|r",
        "Verified WoW: Forever (1.60.1) recipe vendor & profession trainer proximity alerts, World/Minimap pins, and completionism matrices.")

    local cbProfGates = CreateOptCheckbox(pRec, "Profession Gate Trainer Alerts (Journeyman / Expert / Artisan)",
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
        "Event-driven zero-CPU toast whenever a primary or secondary profession meets both skill and character-level requirements for its next WoW: Forever trainer tier. Also controllable via /he profgates.")
    cbProfGates:SetPoint("TOPLEFT", sRec, "BOTTOMLEFT", 0, -12)

    local cbWorldPins = CreateOptCheckbox(pRec, "Show World Map Vendor & Trainer Pins",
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
    cbWorldPins:SetPoint("TOPLEFT", cbProfGates, "BOTTOMLEFT", 0, -4)

    local cbMiniPins = CreateOptCheckbox(pRec, "Show Minimap Vendor & Trainer Pins",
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
        "Displays Recipe Vendor and Profession Trainer pins on the Minimap (supports static & rotating minimaps).")
    cbMiniPins:SetPoint("TOPLEFT", cbWorldPins, "BOTTOMLEFT", 0, -4)

    local cbRangeScan = CreateOptCheckbox(pRec, "Auto-analyze recipes & skills on minimap range",
        function() return NS.MapPins and NS.MapPins:GetConfig().minimapRangeAnalysis end,
        function(v)
            if NS.MapPins then
                NS.MapPins:GetConfig().minimapRangeAnalysis = v
                if v then NS.MapPins:RunMinimapRangeScan(false) end
            end
        end,
        "Automatically analyzes vendors and trainers when you enter minimap range (including Zephras Isle 2521 & Riverglades 2548).")
    cbRangeScan:SetPoint("TOPLEFT", cbMiniPins, "BOTTOMLEFT", 0, -4)

    local cbLimitedVendors = CreateOptCheckbox(pRec, "Include Limited-Supply / Camped BoE Vendors in alerts & pins",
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
        "Defaults to OFF so camped limited-supply BoE vendors do not clutter default locator alerts unless opted in.")
    cbLimitedVendors:SetPoint("TOPLEFT", cbRangeScan, "BOTTOMLEFT", 0, -4)

    local cbEventRecipes = CreateOptCheckbox(pRec, "Include Out-of-Season Holiday / Event Recipes in Alerts",
        function() return type(WOWEngineDB) == "table" and WOWEngineDB.showEventRecipes == true end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.showEventRecipes = v and true or false
            if NS.MapPins and type(NS.MapPins.RefreshAllPins) == "function" then
                NS.MapPins:RefreshAllPins()
            end
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.matrixFrame and NS.VendorRecipeAlert.matrixFrame:IsShown() then
                pcall(function() NS.VendorRecipeAlert:RefreshRecipeMatrix() end)
            end
        end,
        "Active live holidays (e.g., Feast of Winter Veil Dec 15-Jan 2, Lunar Festival Jan 18-Feb 20) AUTOMATICALLY show alerts & map pins in-season! Check this to also show out-of-season holiday recipes year-round.")
    cbEventRecipes:SetPoint("TOPLEFT", cbLimitedVendors, "BOTTOMLEFT", 0, -4)

    local bRecMatrices = CreateActionButton(pRec, 164, 24, "Spreadsheets & Matrices", function()
        if NS.ToggleMatricesHub then NS:ToggleMatricesHub()
        elseif NS.OpenMatricesHub then NS:OpenMatricesHub() end
    end)
    bRecMatrices:SetPoint("TOPLEFT", cbEventRecipes, "BOTTOMLEFT", 0, -14)

    local bRecPins = CreateActionButton(pRec, 140, 24, "Map Pins & Range", function()
        if NS.MapPins and NS.MapPins.ToggleControlWindow then
            NS.MapPins:ToggleControlWindow()
        end
    end)
    bRecPins:SetPoint("LEFT", bRecMatrices, "RIGHT", 8, 0)

    local bRecMuted = CreateActionButton(pRec, 160, 24, "Muted Vendors & Zones", function()
        if NS.Mutes and type(NS.Mutes.OpenMutedManager) == "function" then
            NS.Mutes:OpenMutedManager()
        end
    end)
    bRecMuted:SetPoint("LEFT", bRecPins, "RIGHT", 8, 0)

    pRec:SetScript("OnShow", function()
        cbProfGates:Refresh()
        cbWorldPins:Refresh()
        cbMiniPins:Refresh()
        cbRangeScan:Refresh()
        cbLimitedVendors:Refresh()
        cbEventRecipes:Refresh()
    end)
    RegisterSubcategoryPanel("recipes", "Recipes, Vendors & Map Pins", pRec)

    -- ============================================================
    -- SUBCATEGORY 4: Mail, Bag & Bank Logistics
    -- ============================================================
    local pMail = CreateFrame("Frame", "WOWEngineOptSubMail", UIParent)
    local _, sMail = CreateSubHeader(pMail,
        "|cff00aeffWOWEngine|r — |cfff5a623Mail, Bag & Bank Logistics|r",
        "Blizzard TOS-compliant cross-alt material routing, 48-slot Bank Vault & B1-B8 Bag Upgrade Matrix, Lockbox Rogue routing & companion safeguards.")

    local cbAlto = CreateOptCheckbox(pMail, "Sync alts, professions, equipped bags & gold from Altoholic / DataStore",
        function() return WOWEngineDB and WOWEngineDB.syncAltoholic end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.syncAltoholic = v
            if v and NS.Roster and NS.Roster.ScanAll then NS.Roster:ScanAll(true) end
        end)
    cbAlto:SetPoint("TOPLEFT", sMail, "BOTTOMLEFT", 0, -12)

    local cbKeepOwn = CreateOptCheckbox(pMail, "Keep mats on this character if it is assigned to that profession/category",
        function() return WOWEngineDB and WOWEngineDB.keepOwnCategoryMats end,
        function(v) NS:EnsureDB(); WOWEngineDB.keepOwnCategoryMats = v end)
    cbKeepOwn:SetPoint("TOPLEFT", cbAlto, "BOTTOMLEFT", 0, -4)

    local cbMC = CreateOptCheckbox(pMail, "Protect reagents queued in Mastercraft from being mailed",
        function() return WOWEngineDB and WOWEngineDB.protectMastercraftQueue end,
        function(v) NS:EnsureDB(); WOWEngineDB.protectMastercraftQueue = v end)
    cbMC:SetPoint("TOPLEFT", cbKeepOwn, "BOTTOMLEFT", 0, -4)

    local cbAuc = CreateOptCheckbox(pMail, "Protect items flagged by Auctionator holds",
        function() return WOWEngineDB and WOWEngineDB.protectAuctionatorPosted end,
        function(v) NS:EnsureDB(); WOWEngineDB.protectAuctionatorPosted = v end)
    cbAuc:SetPoint("TOPLEFT", cbMC, "BOTTOMLEFT", 0, -4)

    local cbMailEqBoE = CreateOptCheckbox(pMail, "Include Equippable Disenchantable BoEs in Mailer",
        function() return not (WOWEngineDB and WOWEngineDB.mailEquippableDisenchantableBoEs == false) end,
        function(v) NS:EnsureDB(); WOWEngineDB.mailEquippableDisenchantableBoEs = v end,
        "When enabled, all disenchantable BoE gear (Uncommon, Rare, and Epic armor/weapons) is routed to your Enchanter/Bank Alt even if your current character can equip it.")
    cbMailEqBoE:SetPoint("TOPLEFT", cbAuc, "BOTTOMLEFT", 0, -4)

    local cbSuppressMC = CreateOptCheckbox(pMail, "Suppress Mastercraft 'Send materials to an alt' auto-popup at mailbox",
        function() return not (WOWEngineDB and WOWEngineDB.suppressMastercraftMailPopup == false) end,
        function(v)
            if NS and type(NS.ApplyMastercraftSuppression) == "function" then
                NS:ApplyMastercraftSuppression(v)
            else
                WOWEngineDB.suppressMastercraftMailPopup = v
            end
        end,
        "Auto-hides Mastercraft's 'Send materials to an alt' window on mailbox open so WOWEngine's mail controls stay unobstructed. Still openable via /he mcmail.")
    cbSuppressMC:SetPoint("TOPLEFT", cbMailEqBoE, "BOTTOMLEFT", 0, -4)

    local cbSpecialtyGuard = CreateOptCheckbox(pMail, "Protect Specialty Items, BoP Recipes, Darkmoon & Rep Turn-Ins (Sell / DE / Delete)",
        function()
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsEnabled) == "function" then
                return NS.SpecialtyGearGuard:IsEnabled()
            end
            return not (WOWEngineDB and WOWEngineDB.specialtyItemGuardEnabled == false)
        end,
        function(v)
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.SetEnabled) == "function" then
                NS.SpecialtyGearGuard:SetEnabled(v, false)
            else
                NS:EnsureDB()
                WOWEngineDB.specialtyItemGuardEnabled = v
            end
        end,
        "Automatically tags gear with profession bonuses (e.g. Herb+2, Fish+5, Mine+5, Skin+5, Fishing Poles, Enchanting Rods) plus enabled Speed, Aquatic, Special-Use, BoP Recipe, Darkmoon Faire, Reputation Turn-In & Ctrl+Alt+Click custom tags across Player Bags, Personal Bank & Guild Bank, and prompts before allowing Vendor Sell, Disenchant, Delete, or BoE auto-mail.")
    cbSpecialtyGuard:SetPoint("TOPLEFT", cbSuppressMC, "BOTTOMLEFT", 0, -4)

    local function ClampSubOptLabel(cb, maxW)
        if cb and cb.label then
            cb.label:SetWidth(maxW or 244)
            cb.label:SetJustifyH("LEFT")
            if cb.label.SetWordWrap then cb.label:SetWordWrap(false) end
            if cb.label.SetMaxLines then cb.label:SetMaxLines(1) end
        end
    end

    local cbSpecialtySpeed = CreateOptCheckbox(pMail, "Movement & Mount Speed Gear",
        function()
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsSpeedBonusesEnabled) == "function" then
                return NS.SpecialtyGearGuard:IsSpeedBonusesEnabled()
            end
            return not (WOWEngineDB and WOWEngineDB.specialtyProtectSpeedBonuses == false)
        end,
        function(v)
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.SetSpeedBonusesEnabled) == "function" then
                NS.SpecialtyGearGuard:SetSpeedBonusesEnabled(v, false)
            else
                NS:EnsureDB()
                WOWEngineDB.specialtyProtectSpeedBonuses = v
            end
        end,
        "Auto-protects Movement Speed (Minor Speed boot enchant, Nifty Stopwatch, Goblin/Gnomish Rocket Boots, Swift Boots, Runeblade of Baron Rivendare) & Mount Speed (Mithril Spurs, Riding Skill gloves, Carrot on a Stick) gear.")
    ClampSubOptLabel(cbSpecialtySpeed, 244)
    cbSpecialtySpeed:SetPoint("TOPLEFT", cbSpecialtyGuard, "BOTTOMLEFT", 18, -2)

    local cbSpecialtyAquatic = CreateOptCheckbox(pMail, "Water, Swim & Breath Gear",
        function()
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsAquaticEnabled) == "function" then
                return NS.SpecialtyGearGuard:IsAquaticEnabled()
            end
            return not (WOWEngineDB and WOWEngineDB.specialtyProtectAquatic == false)
        end,
        function(v)
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.SetAquaticEnabled) == "function" then
                NS.SpecialtyGearGuard:SetAquaticEnabled(v, false)
            else
                NS:EnsureDB()
                WOWEngineDB.specialtyProtectAquatic = v
            end
        end,
        "Auto-protects On-Use & Equip Water-Walking gear (WWalk), Underwater Breathing gear (Breath: Hydrocane, Deepdive Helmet, Band of Icy Depths) & Swim Speed gear (Swim+: Azure Silk Belt).")
    ClampSubOptLabel(cbSpecialtyAquatic, 244)
    cbSpecialtyAquatic:SetPoint("TOPLEFT", cbSpecialtyGuard, "BOTTOMLEFT", 296, -2)

    local cbSpecialtyUse = CreateOptCheckbox(pMail, "Special Use & Gadgets",
        function()
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsSpecialUseEnabled) == "function" then
                return NS.SpecialtyGearGuard:IsSpecialUseEnabled()
            end
            return not (WOWEngineDB and WOWEngineDB.specialtyProtectSpecialUse == false)
        end,
        function(v)
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.SetSpecialUseEnabled) == "function" then
                NS.SpecialtyGearGuard:SetSpecialUseEnabled(v, false)
            else
                NS:EnsureDB()
                WOWEngineDB.specialtyProtectSpecialUse = v
            end
        end,
        "Auto-protects situational Use:/Equip: utility gear — Teleport/Recall (Port), Slow Fall/Parachute (Fall), Stealth/Detection (Stealth), and Jumper Cables, Reflectors, Mind Control Cap, Net-o-Matic, PvP Insignias & Disguises (Gadget).")
    ClampSubOptLabel(cbSpecialtyUse, 244)
    cbSpecialtyUse:SetPoint("TOPLEFT", cbSpecialtySpeed, "BOTTOMLEFT", 0, -2)

    local cbSpecialtyBoP = CreateOptCheckbox(pMail, "Bind-on-Pickup Recipes",
        function()
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsBoPRecipesEnabled) == "function" then
                return NS.SpecialtyGearGuard:IsBoPRecipesEnabled()
            end
            return not (WOWEngineDB and WOWEngineDB.specialtyProtectBoPRecipes == false)
        end,
        function(v)
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.SetBoPRecipesEnabled) == "function" then
                NS.SpecialtyGearGuard:SetBoPRecipesEnabled(v, false)
            else
                NS:EnsureDB()
                WOWEngineDB.specialtyProtectBoPRecipes = v
            end
        end,
        "Auto-tags Soulbound / Bind-on-Pickup recipes & blueprints in your bags and bank (BoP-Tail, BoP-Ench, BoP-BS, BoP-LW, BoP-Alch, BoP-Eng, BoP-Cook, BoP-FA, BoP Rec) with Learnable / Already Known / Wrong Profession tooltip status.")
    ClampSubOptLabel(cbSpecialtyBoP, 244)
    cbSpecialtyBoP:SetPoint("TOPLEFT", cbSpecialtyAquatic, "BOTTOMLEFT", 0, -2)

    local cbSpecialtyDMF = CreateOptCheckbox(pMail, "Darkmoon Faire Items",
        function()
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsDarkmoonEnabled) == "function" then
                return NS.SpecialtyGearGuard:IsDarkmoonEnabled()
            end
            return not (WOWEngineDB and WOWEngineDB.specialtyProtectDarkmoon == false)
        end,
        function(v)
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.SetDarkmoonEnabled) == "function" then
                NS.SpecialtyGearGuard:SetDarkmoonEnabled(v, false)
            else
                NS:EnsureDB()
                WOWEngineDB.specialtyProtectDarkmoon = v
            end
        end,
        "Auto-tags all 21 Darkmoon Faire Rep turn-ins (including Grey beast drops — protected from grey auto-sell & Guild Bank trash!), Prize Tickets, Darkmoon Cards, Decks, Fortunes & Prizes.")
    ClampSubOptLabel(cbSpecialtyDMF, 244)
    cbSpecialtyDMF:SetPoint("TOPLEFT", cbSpecialtyUse, "BOTTOMLEFT", 0, -2)

    local cbSpecialtyRep = CreateOptCheckbox(pMail, "Reputation Turn-In Items",
        function()
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsRepTurnInsEnabled) == "function" then
                return NS.SpecialtyGearGuard:IsRepTurnInsEnabled()
            end
            return not (WOWEngineDB and WOWEngineDB.specialtyProtectRepTurnIns == false)
        end,
        function(v)
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.SetRepTurnInsEnabled) == "function" then
                NS.SpecialtyGearGuard:SetRepTurnInsEnabled(v, false)
            else
                NS:EnsureDB()
                WOWEngineDB.specialtyProtectRepTurnIns = v
            end
        end,
        "Auto-tags Classic + WoW: Forever 1.60.1 Reputation Turn-In items (Deadwood Tribal Beads, Severed Legashi Horn, Winterfall Spirit Beads, Deadwood Headdress Feather, Blackmaw Pouch, Al'Aketh Cultist's Ear, Mote of Unstable Magic, Shipping Labels/Receipts & Writs, Scourgestones, Twilight Texts, ZG Coins/Bijous, Dark Iron Residue, Marks of Honor & more) across Player Bags, Personal Bank & Guild Bank without false-tagging everyday crafting mats.")
    ClampSubOptLabel(cbSpecialtyRep, 244)
    cbSpecialtyRep:SetPoint("TOPLEFT", cbSpecialtyBoP, "BOTTOMLEFT", 0, -2)
    pMail.cbSpecialtyRep = cbSpecialtyRep

    local cbIconSearch = CreateOptCheckbox(pMail, "Attach Search & Sort Panel to Macro, Bank Tab & Gear Icon Pickers",
        function()
            if NS.IconPickerSearch and type(NS.IconPickerSearch.IsEnabled) == "function" then
                return NS.IconPickerSearch:IsEnabled()
            end
            return not (WOWEngineDB and WOWEngineDB.enableIconPickerSearch == false)
        end,
        function(v)
            if NS.IconPickerSearch and type(NS.IconPickerSearch.SetEnabled) == "function" then
                NS.IconPickerSearch:SetEnabled(v)
            else
                NS:EnsureDB()
                WOWEngineDB.enableIconPickerSearch = v
            end
        end,
        "Docks WOWEngine's searchable & sortable icon picker companion onto MacroPopupFrame, GuildBankPopupFrame, Personal/Warband Bank Tab settings, and Equipment Set icon pickers.")
    cbIconSearch:SetPoint("TOPLEFT", cbSpecialtyDMF, "BOTTOMLEFT", -18, -4)

    local bMultiMode = CreateFrame("Button", nil, pMail, "UIPanelButtonTemplate")
    bMultiMode:SetSize(215, 22)
    bMultiMode:SetPoint("TOPLEFT", cbIconSearch, "BOTTOMLEFT", 0, -12)

    local bMcMode = CreateFrame("Button", nil, pMail, "UIPanelButtonTemplate")
    bMcMode:SetSize(205, 22)
    bMcMode:SetPoint("LEFT", bMultiMode, "RIGHT", 8, 0)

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
        NS:EnsureDB()
        WOWEngineDB.multiAltMode = (WOWEngineDB.multiAltMode == "roundrobin") and "priority" or "roundrobin"
        RefreshModeButtons()
    end)

    bMcMode:SetScript("OnClick", function()
        NS:EnsureDB()
        WOWEngineDB.mastercraftPriority = (WOWEngineDB.mastercraftPriority == "leveling") and "profit" or "leveling"
        RefreshModeButtons()
    end)

    local bMailBagMatrix = CreateActionButton(pMail, 150, 24, "Bag Upgrade Matrix", function()
        if NS.BagRouter and NS.BagRouter.ToggleBagMatrix then
            NS.BagRouter:ToggleBagMatrix()
        end
    end)
    bMailBagMatrix:SetPoint("TOPLEFT", bMultiMode, "BOTTOMLEFT", 0, -12)

    local bMailLedger = CreateActionButton(pMail, 130, 24, "Wealth Ledger", function()
        if NS.BankSorter and NS.BankSorter.ToggleGoldLedgerWindow then
            NS.BankSorter:ToggleGoldLedgerWindow()
        end
    end)
    bMailLedger:SetPoint("LEFT", bMailBagMatrix, "RIGHT", 8, 0)

    local bMailSetup = CreateActionButton(pMail, 148, 24, "Routing Setup Wizard", function()
        if NS.Onboarding and NS.Onboarding.Show then NS.Onboarding:Show(1) end
    end)
    bMailSetup:SetPoint("LEFT", bMailLedger, "RIGHT", 8, 0)

    local bMailGBank = CreateActionButton(pMail, 150, 24, "Guild Bank Sorter", function()
        if NS.GuildBankSorter and NS.GuildBankSorter.ToggleConfigWindow then
            NS.GuildBankSorter:ToggleConfigWindow()
        end
    end)
    bMailGBank:SetPoint("TOPLEFT", bMailBagMatrix, "BOTTOMLEFT", 0, -8)

    local bMailSpecialty = CreateActionButton(pMail, 146, 24, "Specialty Gear Guard", function()
        if NS.SpecialtyGearGuard and NS.SpecialtyGearGuard.ToggleManagerWindow then
            NS.SpecialtyGearGuard:ToggleManagerWindow()
        end
    end)
    bMailSpecialty:SetPoint("LEFT", bMailGBank, "RIGHT", 8, 0)

    local bMailIconSearch = CreateActionButton(pMail, 132, 24, "Icon Search", function()
        if NS.IconPickerSearch and NS.IconPickerSearch.ToggleStandalone then
            NS.IconPickerSearch:ToggleStandalone()
        end
    end)
    bMailIconSearch:SetPoint("LEFT", bMailSpecialty, "RIGHT", 8, 0)

    pMail:SetScript("OnShow", function()
        cbAlto:Refresh()
        cbKeepOwn:Refresh()
        cbMC:Refresh()
        cbAuc:Refresh()
        cbMailEqBoE:Refresh()
        cbSuppressMC:Refresh()
        cbSpecialtyGuard:Refresh()
        cbSpecialtySpeed:Refresh()
        cbSpecialtyAquatic:Refresh()
        cbSpecialtyUse:Refresh()
        cbSpecialtyBoP:Refresh()
        cbSpecialtyDMF:Refresh()
        cbSpecialtyRep:Refresh()
        cbIconSearch:Refresh()
        RefreshModeButtons()
    end)
    RegisterSubcategoryPanel("mail", "Mail, Bag & Bank Logistics", pMail)

    -- ============================================================
    -- SUBCATEGORY 5: Talents, Stat Caps & Guides
    -- ============================================================
    local pTal = CreateFrame("Frame", "WOWEngineOptSubTalents", UIParent)
    local _, sTal = CreateSubHeader(pTal,
        "|cff00aeffWOWEngine|r — |cfff5a623Talents, Stat Caps & Guides|r",
        "WoW: Forever (1.60.1) 51-point Phase 1 Raid & Leveling Talent Advisor, PvE/PvP Stat Caps & BiS Reference, and Unspent Point Nag Banner.")

    local cbPointNag = CreateOptCheckbox(pTal, "Show Unspent Talent & Legacy Point Nag Banner",
        function()
            local pn = type(WOWEngineDB) == "table" and WOWEngineDB.pointNag or nil
            return not (type(pn) == "table" and pn.bannerPermOff == true)
        end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.pointNag = WOWEngineDB.pointNag or {}
            WOWEngineDB.pointNag.bannerPermOff = not v
            if v then WOWEngineDB.pointNag.bannerMutedUntil = 0 end
            if NS.PointNag and type(NS.PointNag.CheckNow) == "function" then
                pcall(NS.PointNag.CheckNow, NS.PointNag)
            end
        end,
        "Non-blocking HIGH-strata reminder when you have unspent Talent or Legacy points (auto-yields on death/res popups).")
    cbPointNag:SetPoint("TOPLEFT", sTal, "BOTTOMLEFT", 0, -12)

    local cbDunBisAuto = CreateOptCheckbox(pTal, "Auto-Show Dungeon BiS Boss & Attempts Popup on Dungeon Entry",
        function()
            return type(WOWEngineDB) ~= "table" or WOWEngineDB.dungeonBisPopupEnabled ~= false
        end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.dungeonBisPopupEnabled = v and true or false
            if NS.DungeonBisTracker and type(NS.DungeonBisTracker.Refresh) == "function" then
                pcall(NS.DungeonBisTracker.Refresh, NS.DungeonBisTracker)
            end
        end,
        "Automatically opens the compact Dungeon BiS Boss & Attempts popup when entering a party/raid instance with uncollected PvE BiS drops.")
    cbDunBisAuto:SetPoint("TOPLEFT", cbPointNag, "BOTTOMLEFT", 0, -6)

    local cbDunBisCmp = CreateOptCheckbox(pTal, "Compare Equipped Gear on Dungeon BiS Hover",
        function()
            return type(WOWEngineDB) ~= "table" or WOWEngineDB.dungeonBisCompareTooltip ~= false
        end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.dungeonBisCompareTooltip = v and true or false
        end,
        "Automatically shows side-by-side equipped gear comparison tooltips when hovering items in the Dungeon BiS popup.")
    cbDunBisCmp:SetPoint("TOPLEFT", cbDunBisAuto, "BOTTOMLEFT", 0, -6)

    local bOpenTalent = CreateActionButton(pTal, 130, 24, "Talent Advisor", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.ToggleUI then
            NS.TalentAdvisor:ToggleUI()
        elseif NS.TalentAdvisor and NS.TalentAdvisor.ShowUI then
            NS.TalentAdvisor:ShowUI()
        end
    end)
    bOpenTalent:SetPoint("TOPLEFT", cbDunBisCmp, "BOTTOMLEFT", 0, -14)

    local bOpenCaps = CreateActionButton(pTal, 130, 24, "Stat Caps & BiS", function()
        if NS.StatCapsUI and NS.StatCapsUI.Toggle then
            NS.StatCapsUI:Toggle()
        elseif NS.StatCapsUI and NS.StatCapsUI.Show then
            NS.StatCapsUI:Show()
        end
    end)
    bOpenCaps:SetPoint("LEFT", bOpenTalent, "RIGHT", 8, 0)

    local bOpenGuides = CreateActionButton(pTal, 130, 24, "Leveling Guides", function()
        if NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
            NS.GuideReferenceUI:Toggle()
        elseif NS.GuideReferenceUI and NS.GuideReferenceUI.Show then
            NS.GuideReferenceUI:Show()
        end
    end)
    bOpenGuides:SetPoint("LEFT", bOpenCaps, "RIGHT", 8, 0)

    local bOpenDunBis = CreateActionButton(pTal, 120, 24, "Dungeon BiS", function()
        if NS.DungeonBisTracker and NS.DungeonBisTracker.Toggle then
            NS.DungeonBisTracker:Toggle()
        end
    end)
    bOpenDunBis:SetPoint("LEFT", bOpenGuides, "RIGHT", 8, 0)

    pTal:SetScript("OnShow", function()
        cbPointNag:Refresh()
        cbDunBisAuto:Refresh()
        cbDunBisCmp:Refresh()
    end)
    RegisterSubcategoryPanel("talents", "Talents, Stat Caps & Guides", pTal)

    -- ============================================================
    -- SUBCATEGORY 6: Performance & Bug Reporter
    -- ============================================================
    local pPerf = CreateFrame("Frame", "WOWEngineOptSubPerf", UIParent)
    local _, sPerf = CreateSubHeader(pPerf,
        "|cff00aeffWOWEngine|r — |cfff5a623Performance & Bug Reporter|r",
        "Live XP/hr & Gold/hr session analytics, compact Performance HUD Bar, and one-click GitHub-ready Bug & Diagnostics Reporter.")

    local bOpenPerf = CreateActionButton(pPerf, 152, 24, "Performance Matrix", function()
        if NS.PerformanceTracker and NS.PerformanceTracker.TogglePerformanceMatrix then
            NS.PerformanceTracker:TogglePerformanceMatrix()
        end
    end)
    bOpenPerf:SetPoint("TOPLEFT", sPerf, "BOTTOMLEFT", 0, -14)

    local bOpenHUD = CreateActionButton(pPerf, 136, 24, "HUD Manager", function()
        if NS.PerformanceTracker and NS.PerformanceTracker.ToggleHUDManager then
            NS.PerformanceTracker:ToggleHUDManager()
        end
    end)
    bOpenHUD:SetPoint("LEFT", bOpenPerf, "RIGHT", 8, 0)

    local bOpenBug = CreateActionButton(pPerf, 136, 24, "Bug Reporter", function()
        if NS.BugReporter and NS.BugReporter.Show then
            NS.BugReporter:Show()
        end
    end)
    bOpenBug:SetPoint("LEFT", bOpenHUD, "RIGHT", 8, 0)

    local perfInfo = pPerf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    perfInfo:SetPoint("TOPLEFT", bOpenPerf, "BOTTOMLEFT", 0, -16)
    perfInfo:SetWidth(575)
    perfInfo:SetJustifyH("LEFT")
    perfInfo:SetText(
        "|cffffd100Useful Slash Commands:|r\n" ..
        "  • |cff00ff88/he|r — Open WOWEngine Quick Command Hub & Settings\n" ..
        "  • |cff00ff88/he perf|r — Toggle Performance Matrix   |   |cff00ff88/he bug|r — Open Bug Reporter\n" ..
        "  • |cff00ff88/he pins|r — Map Pins & Range Analyzer   |   |cff00ff88/he gantt|r — Wave Gantt Chart\n" ..
        "  • |cff00ff88/he snuggies|r — Snuggies Hub   |   |cff00ff88/he bag|r — Sleeping Bag Quest Tracker"
    )
    RegisterSubcategoryPanel("perf", "Performance & Bug Reporter", pPerf)

    -- ============================================================
    -- SUBCATEGORY 7: ForeverPort Inn Network
    -- ============================================================
    local pPort = CreateFrame("Frame", "WOWEngineOptSubForeverPort", UIParent)
    local _, sPort = CreateSubHeader(pPort,
        "|cff00aeffWOWEngine|r — |cfff5a623ForeverPort Inn Network|r",
        "Inn-to-Inn Scroll of Liminal Passage teleport network, Group Finder Mage Network side-tab, 5-star ratings & Peer-Synced Top-100 Leaderboards.")

    local portStatusLbl = pPort:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    portStatusLbl:SetPoint("TOPLEFT", sPort, "BOTTOMLEFT", 0, -12)
    portStatusLbl:SetWidth(575)
    portStatusLbl:SetJustifyH("LEFT")

    local bOpenPortNet = CreateActionButton(pPort, 152, 24, "Open Mage Network", function()
        local api = NS.ForeverPort or _G.ForeverPort
        if api and api.ToggleMainUI then
            api:ToggleMainUI()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverPort module is currently disabled in the AddOn List.|r")
        end
    end)
    bOpenPortNet:SetPoint("TOPLEFT", portStatusLbl, "BOTTOMLEFT", 0, -14)

    local bOpenPortStats = CreateActionButton(pPort, 140, 24, "Top-100 Stats", function()
        local api = NS.ForeverPort or _G.ForeverPort
        if api and api.ToggleStatsUI then
            api:ToggleStatsUI()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverPort module is currently disabled in the AddOn List.|r")
        end
    end)
    bOpenPortStats:SetPoint("LEFT", bOpenPortNet, "RIGHT", 8, 0)

    local bTogglePortHost = CreateActionButton(pPort, 146, 24, "Toggle Inn Host", function()
        local api = NS.ForeverPort or _G.ForeverPort
        if api and api.ToggleHosting then
            api:ToggleHosting()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverPort module is currently disabled in the AddOn List.|r")
        end
    end)
    bTogglePortHost:SetPoint("LEFT", bOpenPortStats, "RIGHT", 8, 0)

    local portInfo = pPort:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    portInfo:SetPoint("TOPLEFT", bOpenPortNet, "BOTTOMLEFT", 0, -16)
    portInfo:SetWidth(575)
    portInfo:SetJustifyH("LEFT")
    portInfo:SetText(
        "|cffffd100ForeverPort Quick Commands & TOS Guarantees:|r\n" ..
        "  • |cff00ff88/fp|r or |cff00ff88/he port|r — Toggle Mage Inn Network   |   |cff00ff88/fp stats|r — Top-100 Leaderboards\n" ..
        "  • |cff00ff88/fp host|r — Toggle Inn/City Host Beacon (auto-disables when leaving rested Inn/City or entering combat/raid/LFG)\n" ..
        "  • |cffffd100100% Blizzard TOS Compliant:|r Hidden faction addon channel, verified nonce handshake & 1-click hardware Scroll cast."
    )

    pPort:SetScript("OnShow", function()
        local mode, modeTxt = GetForeverPortModuleMode()
        local api = NS.ForeverPort or _G.ForeverPort
        local hostLine = ""
        if api and type(api.IsHostingActive) == "function" then
            hostLine = api:IsHostingActive() and "\n|cffffd100Host Beacon:|r |cff00ff88ACTIVE|r" or "\n|cffffd100Host Beacon:|r |cffaaaaaaOFF (Idle)|r"
        end
        portStatusLbl:SetText("|cffffd100Active Mode:|r " .. modeTxt .. hostLine)
        local enabled = (mode ~= "disabled")
        bOpenPortNet:SetEnabled(enabled)
        bOpenPortStats:SetEnabled(enabled)
        bTogglePortHost:SetEnabled(enabled)
    end)
    RegisterSubcategoryPanel("foreverport", "ForeverPort Inn Network", pPort)

    -- ============================================================
    -- SUBCATEGORY 8: ForeverBarker Crafter Market
    -- ============================================================
    local pBark = CreateFrame("Frame", "WOWEngineOptSubForeverBarker", UIParent)
    local _, sBark = CreateSubHeader(pBark,
        "|cff00aeffWOWEngine|r — |cfff5a623ForeverBarker Crafter Market|r",
        "Live Crafter & Profession Services Market, searchable recipe books, stacked Group Finder tab, Barker Beacon Pill & Top-100 Crafter Leaderboards.")

    local barkStatusLbl = pBark:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    barkStatusLbl:SetPoint("TOPLEFT", sBark, "BOTTOMLEFT", 0, -12)
    barkStatusLbl:SetWidth(575)
    barkStatusLbl:SetJustifyH("LEFT")

    local bOpenBarkMarket = CreateActionButton(pBark, 152, 24, "Open Crafter Market", function()
        local api = NS.ForeverBarker or _G.ForeverBarker
        if api and api.ToggleMainUI then
            api:ToggleMainUI()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverBarker module is currently disabled in the AddOn List.|r")
        end
    end)
    bOpenBarkMarket:SetPoint("TOPLEFT", barkStatusLbl, "BOTTOMLEFT", 0, -14)

    local bOpenBarkStats = CreateActionButton(pBark, 140, 24, "Top-100 Crafters", function()
        local api = NS.ForeverBarker or _G.ForeverBarker
        if api and api.ToggleStatsUI then
            api:ToggleStatsUI()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverBarker module is currently disabled in the AddOn List.|r")
        end
    end)
    bOpenBarkStats:SetPoint("LEFT", bOpenBarkMarket, "RIGHT", 8, 0)

    local bToggleBark = CreateActionButton(pBark, 146, 24, "Toggle Barker Mode", function()
        local api = NS.ForeverBarker or _G.ForeverBarker
        if api and api.ToggleBarking then
            api:ToggleBarking()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverBarker module is currently disabled in the AddOn List.|r")
        end
    end)
    bToggleBark:SetPoint("LEFT", bOpenBarkStats, "RIGHT", 8, 0)

    local barkInfo = pBark:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    barkInfo:SetPoint("TOPLEFT", bOpenBarkMarket, "BOTTOMLEFT", 0, -16)
    barkInfo:SetWidth(575)
    barkInfo:SetJustifyH("LEFT")
    barkInfo:SetText(
        "|cffffd100ForeverBarker Quick Commands & TOS Guarantees:|r\n" ..
        "  • |cff00ff88/fb|r or |cff00ff88/he barker|r — Toggle Crafter Market   |   |cff00ff88/fb stats|r — Top-100 Crafter Leaderboards\n" ..
        "  • |cff00ff88/fb bark|r — Toggle Live Barker Beacon   |   |cff00ff88/fb beacon|r — Toggle On-Screen Barker Beacon Pill\n" ..
        "  • |cffffd100100% Blizzard TOS Compliant:|r Hidden faction addon channel, zero Trade-chat spam, strictly in-game gold/silver & 1-click user actions."
    )

    pBark:SetScript("OnShow", function()
        local mode, modeTxt = GetForeverBarkerModuleMode()
        local api = NS.ForeverBarker or _G.ForeverBarker
        local barkLine = ""
        if type(api) == "table" then
            barkLine = (api.barkingActive == true) and "\n|cffffd100Barker Beacon:|r |cff00ff88ACTIVE (Live in Market)|r" or "\n|cffffd100Barker Beacon:|r |cffaaaaaaOFF (Idle)|r"
        end
        barkStatusLbl:SetText("|cffffd100Active Mode:|r " .. modeTxt .. barkLine)
        local enabled = (mode ~= "disabled")
        bOpenBarkMarket:SetEnabled(enabled)
        bOpenBarkStats:SetEnabled(enabled)
        bToggleBark:SetEnabled(enabled)
    end)
    RegisterSubcategoryPanel("foreverbarker", "ForeverBarker Crafter Market", pBark)

    -- ============================================================
    -- SUBCATEGORY 9: ForeverSense Tracking Swapper (Mining + Herbalism)
    -- ============================================================
    local pSense = CreateFrame("Frame", "WOWEngineOptSubForeverSense", UIParent)
    local _, sSense = CreateSubHeader(pSense,
        "|cff00aeffWOWEngine|r -- |cfff5a623ForeverSense Tracking Swapper|r",
        "Universal exclusive spell-tracker cycler (Mining, Herbalism, Hunter, Undead, Paladin, Warlock, Dwarf & Druid Cat) with compact quick-toggle icon strip below pill. Activates ONLY with 2+ trackers (0.00 ms dormant otherwise).")

    local senseStatusLbl = pSense:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    senseStatusLbl:SetPoint("TOPLEFT", sSense, "BOTTOMLEFT", 0, -12)
    senseStatusLbl:SetWidth(575)
    senseStatusLbl:SetJustifyH("LEFT")

    local bOpenSense = CreateActionButton(pSense, 160, 24, "Open ForeverSense (/fs)", function()
        local api = NS.ForeverSense or _G.ForeverSense
        if api and api.ToggleSettingsFrame then
            api:ToggleSettingsFrame()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverSense module is currently disabled in the AddOn List.|r")
        end
    end)
    bOpenSense:SetPoint("TOPLEFT", senseStatusLbl, "BOTTOMLEFT", 0, -14)

    local bToggleSense = CreateActionButton(pSense, 146, 24, "Toggle Auto-Cycle", function()
        local api = NS.ForeverSense or _G.ForeverSense
        if api and api.TogglePause then
            api:TogglePause(false)
        elseif NS.Print then
            NS:Print("|cffff9900ForeverSense module is currently disabled in the AddOn List.|r")
        end
    end)
    bToggleSense:SetPoint("LEFT", bOpenSense, "RIGHT", 8, 0)

    local bSenseGuide = CreateActionButton(pSense, 130, 24, "|cfff5a6234-Step Guide|r", function()
        local api = NS.ForeverSense or _G.ForeverSense
        if api and api.ShowGuide then
            api:ShowGuide(1, true)
        elseif NS.Print then
            NS:Print("|cffff9900ForeverSense module is currently disabled in the AddOn List.|r")
        end
    end)
    bSenseGuide:SetPoint("LEFT", bToggleSense, "RIGHT", 8, 0)

    local senseInfo = pSense:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    senseInfo:SetPoint("TOPLEFT", bOpenSense, "BOTTOMLEFT", 0, -16)
    senseInfo:SetWidth(575)
    senseInfo:SetJustifyH("LEFT")
    senseInfo:SetText(
        "|cffffd100ForeverSense Quick Commands & TOS Guarantees:|r\n" ..
        "  - |cff00ff88/fs|r or |cff00ff88/he sense|r -- Open Settings & Status   |   |cff00ff88/fs toggle|r -- Pause/Resume Auto-Cycle\n" ..
        "  - |cff00ff88/fs interval <2-10>|r -- Set Swap Timer   |   |cff00ff88/fs guide|r -- Open 4-Step Quick-Start Guide\n" ..
        "  - |cffffd100100% Blizzard TOS Compliant:|r Out-of-combat C_Minimap.SetTracking (9 safety gates) + zero-taint SecureActionButton pill & Keybind."
    )

    pSense:SetScript("OnShow", function()
        local mode, modeTxt = GetForeverSenseModuleMode()
        local api = NS.ForeverSense or _G.ForeverSense
        local detLine = ""
        if type(api) == "table" and type(api.IsEligible) == "function" then
            local availCt = type(api.availableTrackers) == "table" and #api.availableTrackers or 0
            local enCt = type(api.GetEnabledTrackers) == "function" and #(api:GetEnabledTrackers()) or 0
            if api:IsEligible() then
                detLine = string.format("\n|cffffd100Character Detection:|r |cff00ff88ACTIVE|r (%d discovered, %d in cycle -- %s)", availCt, enCt, tostring(api:FormatPauseLabel(api.pauseReason)))
            else
                detLine = string.format("\n|cffffd100Character Detection:|r |cffaaaaaaDormant (0.00 ms -- %d exclusive tracker(s) known; needs 2+)|r", availCt)
            end
        end
        senseStatusLbl:SetText("|cffffd100Active Mode:|r " .. modeTxt .. detLine)
        local enabled = (mode ~= "disabled")
        bOpenSense:SetEnabled(enabled)
        bToggleSense:SetEnabled(enabled)
        bSenseGuide:SetEnabled(enabled)
    end)
    RegisterSubcategoryPanel("foreversense", "ForeverSense Tracking Swapper", pSense)

    -- ============================================================
    -- SUBCATEGORY 10: ForeverCrest Detector (Ruins of Lordaeron)
    -- ============================================================
    local pCrest = CreateFrame("Frame", "WOWEngineOptSubForeverCrest", UIParent)
    local _, sCrest = CreateSubHeader(pCrest,
        "|cff00aeffWOWEngine|r -- |cfff5a623ForeverCrest Detector|r",
        "5-layer Crest of Lordaeron hidden shield detector, loud alert sound, pulsing Minimap marker & party-synced 5-spot HUD inside Ruins of Lordaeron (instance 2999).")

    local crestStatusLbl = pCrest:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    crestStatusLbl:SetPoint("TOPLEFT", sCrest, "BOTTOMLEFT", 0, -12)
    crestStatusLbl:SetWidth(575)
    crestStatusLbl:SetJustifyH("LEFT")

    local bOpenCrest = CreateActionButton(pCrest, 156, 24, "Open ForeverCrest (/fc)", function()
        local api = NS.ForeverCrest or _G.ForeverCrest
        if api and api.ToggleSettingsFrame then
            api:ToggleSettingsFrame()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverCrest module is currently disabled in the AddOn List.|r")
        end
    end)
    bOpenCrest:SetPoint("TOPLEFT", crestStatusLbl, "BOTTOMLEFT", 0, -14)

    local bTestCrest = CreateActionButton(pCrest, 146, 24, "|cff4cff88Test Alert (/fc test)|r", function()
        local api = NS.ForeverCrest or _G.ForeverCrest
        if api and api.TriggerTestPreview then
            api:TriggerTestPreview()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverCrest module is currently disabled in the AddOn List.|r")
        end
    end)
    bTestCrest:SetPoint("LEFT", bOpenCrest, "RIGHT", 8, 0)

    local bCrestGuide = CreateActionButton(pCrest, 130, 24, "|cfff5a6234-Step Guide|r", function()
        local api = NS.ForeverCrest or _G.ForeverCrest
        if api and api.ShowGuide then
            api:ShowGuide(1, true)
        elseif NS.Print then
            NS:Print("|cffff9900ForeverCrest module is currently disabled in the AddOn List.|r")
        end
    end)
    bCrestGuide:SetPoint("LEFT", bTestCrest, "RIGHT", 8, 0)

    local crestInfo = pCrest:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    crestInfo:SetPoint("TOPLEFT", bOpenCrest, "BOTTOMLEFT", 0, -16)
    crestInfo:SetWidth(575)
    crestInfo:SetJustifyH("LEFT")
    crestInfo:SetText(
        "|cffffd100ForeverCrest Quick Commands & TOS Guarantees:|r\n" ..
        "  - |cff00ff88/fc|r or |cff00ff88/he crest|r -- Open Settings   |   |cff00ff88/fc toggle|r -- 5-Spot HUD   |   |cff00ff88/fc test|r -- Preview Alert\n" ..
        "  - |cff00ff88/fc helper|r -- Stay active for party after completing Q95189/Q95204   |   |cff00ff88/fc guide|r -- 4-Step Guide\n" ..
        "  - |cffffd100100% Blizzard TOS Compliant:|r Soft-Interact, Mouseover, Party Loot Watch & Party Relay; strictly 0.00 ms dormant outside Ruins of Lordaeron."
    )

    pCrest:SetScript("OnShow", function()
        local mode, modeTxt = GetForeverCrestModuleMode()
        local api = NS.ForeverCrest or _G.ForeverCrest
        local detLine = ""
        if type(api) == "table" and type(api.IsQuestCompleted) == "function" then
            local qTxt = api:IsQuestCompleted() and "|cff00ff88Completed|r" or "|cff00aeffNot Completed|r"
            local runTxt = api.activeInDungeon and "|cff00ff88ACTIVE in Ruins of Lordaeron (2999)|r" or "|cffaaaaaaDormant (0.00 ms outside instance 2999)|r"
            detLine = "\n|cffffd100Dungeon State:|r " .. runTxt .. "  |  |cffffd100Quest:|r " .. qTxt
        end
        crestStatusLbl:SetText("|cffffd100Active Mode:|r " .. modeTxt .. detLine)
        local enabled = (mode ~= "disabled")
        bOpenCrest:SetEnabled(enabled)
        bTestCrest:SetEnabled(enabled)
        bCrestGuide:SetEnabled(enabled)
    end)
    RegisterSubcategoryPanel("forevercrest", "ForeverCrest Detector", pCrest)

    -- ============================================================
    -- SUBCATEGORY 11: ForeverNemesis PvP Kill Ledger & 3D Scanner
    -- ============================================================
    local pNemesis = CreateFrame("Frame", "WOWEngineOptSubForeverNemesis", UIParent)
    local _, sNemesis = CreateSubHeader(pNemesis,
        "|cff00aeffWOWEngine|r -- |cfff5a623ForeverNemesis PvP Scanner|r",
        "PvP Kill Ledger, Revenge Tracker & 6-Layer NPCScan-Style 3D Character Auto-Scanner with rotatable 3D PlayerModel, live pulled stats & 1-click /targetexact alert card.")

    local nemStatusLbl = pNemesis:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nemStatusLbl:SetPoint("TOPLEFT", sNemesis, "BOTTOMLEFT", 0, -12)
    nemStatusLbl:SetWidth(575)
    nemStatusLbl:SetJustifyH("LEFT")

    local bOpenNem = CreateActionButton(pNemesis, 166, 24, "Open ForeverNemesis (/fn)", function()
        local api = NS.ForeverNemesis or _G.ForeverNemesis
        if api and api.ToggleMainUI then
            api:ToggleMainUI()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverNemesis module is currently disabled in the AddOn List.|r")
        end
    end)
    bOpenNem:SetPoint("TOPLEFT", nemStatusLbl, "BOTTOMLEFT", 0, -14)

    local bTestNem = CreateActionButton(pNemesis, 152, 24, "|cff4cff88Test 3D Alert (/fn test)|r", function()
        local api = NS.ForeverNemesis or _G.ForeverNemesis
        if api and api.TriggerTestPreview then
            api:TriggerTestPreview()
        elseif NS.Print then
            NS:Print("|cffff9900ForeverNemesis module is currently disabled in the AddOn List.|r")
        end
    end)
    bTestNem:SetPoint("LEFT", bOpenNem, "RIGHT", 8, 0)

    local bNemGuide = CreateActionButton(pNemesis, 130, 24, "|cfff5a6234-Step Guide|r", function()
        local api = NS.ForeverNemesis or _G.ForeverNemesis
        if api and api.ShowGuide then
            api:ShowGuide(1)
        elseif NS.Print then
            NS:Print("|cffff9900ForeverNemesis module is currently disabled in the AddOn List.|r")
        end
    end)
    bNemGuide:SetPoint("LEFT", bTestNem, "RIGHT", 8, 0)

    local nemInfo = pNemesis:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nemInfo:SetPoint("TOPLEFT", bOpenNem, "BOTTOMLEFT", 0, -16)
    nemInfo:SetWidth(575)
    nemInfo:SetJustifyH("LEFT")
    nemInfo:SetText(
        "|cffffd100ForeverNemesis Quick Commands & TOS Guarantees:|r\n" ..
        "  - |cff00ff88/nemesis|r (|cff00ff88/fn|r) or |cff00ff88/vengeance|r (|cff00ff88/vengance|r, |cff00ff88/fv|r) or |cff00ff88/he nemesis|r -- Open Kill Ledger & Hit List\n" ..
        "  - |cff00ff88/fn add <Name>|r -- Add to Auto-Scanner   |   |cff00ff88/fn on|off|toggle|r -- Toggle 6-Layer Scanner   |   |cff00ff88/fn test|r -- 3D Preview\n" ..
        "  - |cffffd100100% Interface 16001 & Blizzard TOS Compliant:|r Uses Blizzard Death Recap, Nameplates, Mouseover, Target, Soft-Enemy & Emotes (zero restricted combat-log hooks; 0.00 ms when OFF)."
    )

    pNemesis:SetScript("OnShow", function()
        local mode, modeTxt = GetForeverNemesisModuleMode()
        local api = NS.ForeverNemesis or _G.ForeverNemesis
        local detLine = ""
        if type(api) == "table" and type(api.IsScannerEnabled) == "function" then
            local scTxt = api:IsScannerEnabled()
                and ("|cff00ff88ON (" .. tostring(api.activeWatchCount or 0) .. " active targets)|r")
                or "|cffaaaaaaOFF (0.00 ms dormant)|r"
            detLine = "\n|cffffd1006-Layer Auto-Scanner:|r " .. scTxt
        end
        nemStatusLbl:SetText("|cffffd100Active Mode:|r " .. modeTxt .. detLine)
        local enabled = (mode ~= "disabled")
        bOpenNem:SetEnabled(enabled)
        bTestNem:SetEnabled(enabled)
        bNemGuide:SetEnabled(enabled)
    end)
    RegisterSubcategoryPanel("forevernemesis", "ForeverNemesis PvP Scanner", pNemesis)
end

local spInit = CreateFrame("Frame")
spInit:RegisterEvent("ADDON_LOADED")
spInit:RegisterEvent("PLAYER_LOGIN")
spInit:SetScript("OnEvent", function(self, event, arg1)
    if (event == "ADDON_LOADED" and arg1 == addonName) or event == "PLAYER_LOGIN" then
        pcall(function() SP:Init() end)
    end
end)
