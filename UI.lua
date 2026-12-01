local addonName, NS = ...
local C = NS.Compat

local function SafeOpenOnboarding(mode, stepNum)
    if not (NS.Onboarding and NS.Onboarding.Show) then
        NS:Print("|cffff4444Setup Wizard module is not loaded.|r Ensure all files in WOWEngine/ were extracted cleanly.")
        return
    end
    local ok, err = pcall(function()
        if mode == "toggle" then
            NS.Onboarding:Toggle()
        else
            NS.Onboarding:Show(stepNum or 1)
        end
    end)
    if not ok then
        if NS.RecordError then NS:RecordError("SetupWizard", err) end
        NS:Print("|cffff4444Setup Wizard error:|r " .. tostring(err))
    end
end

local function PrintHelp()
    local verTag = (NS and type(NS.FormatVersionTag) == "function") and NS:FormatVersionTag() or tostring(NS.Version or "dev")
    NS:Print("=== WOWEngine " .. verTag .. " for WoW Forever (IllusoryBias) Command Reference ===")
    NS:Print("|cffffd100/he|r or |cffffd100/he setup|r (also |cffffd100/we|r, |cffffd100/wowengine|r) - Open 6-step Onboarding Wizard")
    NS:Print("|cffffd100/he plan|r / |cffffd100/he plan secondary|r - Open Playstyle & Dual-Spec Plan Builder")
    NS:Print("|cffffd100/he talent|r / |cffffd100/he talent audit|r - Show next recommended talent or run live tree audit")
    NS:Print("|cffffd100/he guide|r - Toggle In-Game Spec Guide & Reference sheet (stats, gear & native macros)")
    NS:Print("|cffffd100/he stats|r - Toggle Stat Caps & Targets panel")
    NS:Print("|cffffd100/he nag|r [test|on|off] - Manage 60-second (1-minute) Unspent Point Watchdog banner")
    NS:Print("|cffffd100/he options|r - Open WOWEngine Settings panel")
    NS:Print("|cffffd100/wowengine theme|r [default|wow] (also |cffffd100/we theme|r, |cffffd100/he theme|r) - Switch UI theme live (Default Navy & Gold vs. Standard WoW)")
    NS:Print("|cffffd100/he scan|r / |cffffd100/he roster|r - Scan current char, Altoholic/DataStore, guild & friends")
    NS:Print("|cffffd100/he rules|r - View active multi-alt mail routing rules")
    NS:Print("|cffffd100/he addrule <Category> <AltName>|r - Add verified alt to a category (supports multiple alts!)")
    NS:Print("|cffffd100/he delrule <Category> <AltName>|r - Remove an alt from a category")
    NS:Print("|cffffd100/he setbank|r - Add current character as a verified BankAlt")
    NS:Print("|cffffd100/he mode|r - Toggle Multi-Alt Mode (Round-Robin Split vs Priority)")
    NS:Print("|cffffd100/he name|r - Generate IllusoryBias derivative name for current class/profs")
    NS:Print("|cffffd100/hordeship|r [AltName | next | boe] - Stage up to 12 items (bundles all mats for same alt; blocks self-mail)")
    NS:Print("|cffffd100/he matrices|r - Open Matrices Hub (Master Prof, Vendor, Trainer/Quest, Reputation, Bags, Waves & Wealth)")
    NS:Print("|cffffd100/he recipes|r [matrix] - Inspect bag recipes by learnable status or open Zone-by-Character Recipe Matrix")
    NS:Print("|cffffd100/he recipematrix|r - Open Zone-by-Character Unlearned Vendor Recipe Matrix")
    NS:Print("|cffffd100/he tqmatrix|r - Open Trainer & Quest Recipe Matrix (trainers, Cooking/First Aid & spec quests)")
    NS:Print("|cffffd100/he repmatrix|r [prof] - Open Reputation Recipe Matrix (Merchant's Favor, Hyjal, Thorium, Nightclaw, etc.)")
    NS:Print("|cffffd100/he mastermatrix|r [prof] - Open Master Profession Completionism Matrix (Vendors + Trainers + Quests + Drops)")
    NS:Print("|cffffd100/he perf|r [hud|hudconfig|graph|deep|lock|xp|gold|quests|time] - Open Performance Matrix, Running Graph, or FPS-style HUD Counters")
    NS:Print("|cffffd100/he bagmatrix|r (or |cffffd100/he bagstatus|r) - Open Bag Upgrade Priority Matrix (Phase bar-graph view)")
    NS:Print("|cffffd100/he mcmail|r [show|on|off] - Toggle Mastercraft's 'Send materials to an alt' window or auto-hide setting")
    NS:Print("|cffffd100/hordeship bank|r / |cffffd100bags|r - Sort bank or bag containers")
    NS:Print("|cffffd100/hordebank|r (or |cffffd100/he ledger|r) - Open standalone Account Wealth Ledger pop-up window")
    NS:Print("|cffffd100/he minimap|r - Toggle minimap button visibility")
    NS:Print("|cffffd100/he pins|r [world|minimap|vendors|trainers|range|scan|status] - Open Map Pins window or toggle pin visibility")
    NS:Print("|cffffd100/he diag|r - Print live WoW Forever, Altoholic & Mastercraft diagnostic check")
    NS:Print("|cffffd100/he version|r [on|off] - Show loaded TOC version or toggle login/reload chat status line")
    NS:Print("|cffffd100/he wave|r (or |cffffd100/he questie|r) - Open Questie Checklist & Wave Gate Sync")
    NS:Print("|cffffd100/he trainer [prof|all]|r - Show WoW Forever faction profession trainer coordinates")
    NS:Print("|cffffd100/he dock|r - Toggle or re-snap WOWEngine heading onto Questie quest list")
    NS:Print("|cffffd100/he snooze [mins]|r - Snooze Wave Gate alert on this character")
    NS:Print("|cffffd100/he bugreport|r - Open copy-pasteable Error Report for GitHub Triage Agent")
end

-- Slash Commands: Shipment & Sorting
SLASH_WOWENGINESHIP1 = "/hordeship"
SLASH_WOWENGINESHIP2 = "/allianceship"
SLASH_WOWENGINESHIP3 = "/wowship"
SlashCmdList["WOWENGINESHIP"] = function(msg)
    local ok, err = pcall(function()
        local cmd = C.Trim(msg)
        local lower = string.lower(cmd)
        if lower == "bank" then
            NS.BankSorter:RunSort("bank")
        elseif lower == "bags" or lower == "sort" then
            NS.BankSorter:RunSort("bags")
        elseif lower == "next" then
            NS.MailRouter:CycleNextTarget()
        elseif lower == "boe" or lower == "boes" or lower == "de" then
            NS.MailRouter:StageBoEsOnly()
        elseif cmd ~= "" then
            NS.MailRouter:StageNextBatch(cmd)
        else
            NS.MailRouter:StageNextBatch(nil)
        end
    end)
    if not ok then
        if NS.RecordError then NS:RecordError("/hordeship", err) end
        NS:Print("|cffff4444Error in /hordeship:|r " .. tostring(err))
    end
end

-- Slash Commands: Wealth Ledger
SLASH_WOWENGINEBANK1 = "/hordebank"
SLASH_WOWENGINEBANK2 = "/alliancebank"
SLASH_WOWENGINEBANK3 = "/wowbank"
SlashCmdList["WOWENGINEBANK"] = function(msg)
    local ok, err = pcall(function()
        local sub = string.lower(C.Trim(msg or ""))
        if sub == "chat" or sub == "print" then
            if NS.BankSorter and NS.BankSorter.PrintGoldLedger then NS.BankSorter:PrintGoldLedger() end
        elseif NS.BankSorter and NS.BankSorter.ToggleGoldLedgerWindow then
            NS.BankSorter:ToggleGoldLedgerWindow()
        elseif NS.BankSorter and NS.BankSorter.PrintGoldLedger then
            NS.BankSorter:PrintGoldLedger()
        end
    end)
    if not ok then
        NS:Print("|cffff4444Error in /hordebank:|r " .. tostring(err))
    end
end

-- Slash Commands: Main Hub (/he, /we, /wowengine, /hordeengine, /allianceengine)
SLASH_WOWENGINEHELP1 = "/he"
SLASH_WOWENGINEHELP2 = "/we"
SLASH_WOWENGINEHELP3 = "/wowengine"
SLASH_WOWENGINEHELP4 = "/hordeengine"
SLASH_WOWENGINEHELP5 = "/allianceengine"
SlashCmdList["WOWENGINEHELP"] = function(msg)
    local ok, err = pcall(function()
        local raw = C.Trim(msg)
        local cmd, rest = string.match(raw, "^(%S+)%s*(.*)$")
        cmd = string.lower(cmd or "")

        if cmd == "setup" or cmd == "wizard" or cmd == "onboard" or cmd == "ui" or cmd == "" then
            SafeOpenOnboarding("show", 1)
        elseif cmd == "help" or cmd == "?" then
            PrintHelp()
        elseif cmd == "scan" or cmd == "roster" then
            NS.Roster:ScanAll(false)
        elseif cmd == "rules" then
            NS.Roster:ScanAll(true)
            local rules = NS:GetActiveRules()
            NS:Print("=== Active Multi-Alt Mail Routes (Mode: " .. tostring(WOWEngineDB.multiAltMode) .. ") ===")
            local count = 0
            for _, cat in ipairs(NS.CATEGORIES) do
                local t = rules[cat.key]
                if type(t) == "table" and #t > 0 then
                    count = count + 1
                    NS:Print("  [" .. cat.key .. "] -> |cff00ff00" .. table.concat(t, ", ") .. "|r")
                end
            end
            if count == 0 then
                NS:Print("  No verified routes mapped yet. Open |cffffd100/he setup|r -> Step 4.")
            end
        elseif cmd == "setbank" then
            NS.Roster:ScanCurrentPlayer()
            local exact = C.GetPlayerName()
            if exact then
                NS.Roster:AddTargetToCategory("BankAlt", exact, true)
                NS:Print("Added verified BankAlt: |cff00ff00" .. exact .. "|r")
            end
        elseif cmd == "name" then
            local _, classToken = UnitClass("player")
            local profs = C.GetPlayerProfessions()
            local plist = {}
            for p in pairs(profs) do table.insert(plist, p) end
            NS:Print("IllusoryBias Derivative Name: |cffffd100" .. NS:SuggestDerivativeName(classToken, plist[1], plist[2]) .. "|r")
        elseif cmd == "addrule" or cmd == "setrule" then
            local cat, alt = string.match(rest or "", "^(%S+)%s+(.+)$")
            if cat and alt then
                NS.Roster:ScanAll(true)
                local added, res = NS.Roster:AddTargetToCategory(cat, alt, true)
                if added then
                    NS:Print("Added verified route: [" .. cat .. "] += |cff00ff00" .. res .. "|r")
                else
                    NS:Print("|cffff4444Rejected:|r '" .. alt .. "' is not in your verified character roster. Open |cffffd100/he setup|r.")
                end
            else
                NS:Print("Usage: |cffffd100/he addrule Cloth ExactAltName|r")
            end
        elseif cmd == "delrule" then
            local cat, alt = string.match(rest or "", "^(%S+)%s+(.+)$")
            if cat and alt then
                if NS.Roster:RemoveTargetFromCategory(cat, alt, true) then
                    NS:Print("Removed [" .. alt .. "] from [" .. cat .. "].")
                else
                    NS:Print("'" .. alt .. "' was not assigned to [" .. cat .. "].")
                end
            else
                NS:Print("Usage: |cffffd100/he delrule Cloth ExactAltName|r")
            end
        elseif cmd == "testcustom" then
            NS.MailRouter:DiagnoseCustomMatches()
        elseif cmd == "custom" then
            if NS.Onboarding and NS.Onboarding.OpenCustomAdditionsPopup then
                NS.Onboarding:OpenCustomAdditionsPopup()
            end
        elseif cmd == "mode" then
            if WOWEngineDB.multiAltMode == "roundrobin" then
                WOWEngineDB.multiAltMode = "priority"
            else
                WOWEngineDB.multiAltMode = "roundrobin"
            end
            NS:Print("Multi-Alt Distribution Mode set to: |cffffd100" .. WOWEngineDB.multiAltMode .. "|r")
        elseif cmd == "talent" or cmd == "talents" or cmd == "spec" then
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "audit" then
                if NS.TalentAdvisor and NS.TalentAdvisor.AuditClassBuilds then
                    NS.TalentAdvisor:AuditClassBuilds()
                end
            elseif NS.TalentAdvisor and NS.TalentAdvisor.PrintNextPick then
                NS.TalentAdvisor:PrintNextPick()
            end
        elseif cmd == "stats" or cmd == "caps" or cmd == "statcaps" then
            if NS.StatCapsUI and NS.StatCapsUI.Toggle then NS.StatCapsUI:Toggle() end
        elseif cmd == "guide" or cmd == "ref" or cmd == "reference" then
            if NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
                pcall(function() NS.GuideReferenceUI:Toggle() end)
            else
                NS:Print("|cffff9900Guide Reference module is not loaded.|r Reload UI and try again.")
            end
        elseif cmd == "plan" or cmd == "planbuilder" then
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "secondary" or sub == "dual" or sub == "2" then
                if NS.PlanBuilder and NS.PlanBuilder.ShowSecondaryWizard then
                    NS.PlanBuilder:ShowSecondaryWizard()
                end
            elseif NS.PlanBuilder and NS.PlanBuilder.Show then
                NS.PlanBuilder:Show()
            end
        elseif cmd == "nag" or cmd == "pointnag" then
            if NS.PointNagBanner and NS.PointNagBanner.HandleSlashCommand then
                NS.PointNagBanner:HandleSlashCommand(rest)
            end
        elseif cmd == "wavewizard" or cmd == "wizard" then
            if NS.WaveTracker and NS.WaveTracker.OpenWaveWizard then NS.WaveTracker:OpenWaveWizard() end
        elseif cmd == "options" or cmd == "config" or cmd == "settings" then
            if NS.SettingsPanel and NS.SettingsPanel.Open then NS.SettingsPanel:Open() end
        elseif cmd == "mutes" or cmd == "mute" or cmd == "unmute" then
            if NS.Mutes and NS.Mutes.OpenMutedManager then
                NS.Mutes:OpenMutedManager()
            end
        elseif cmd == "theme" or cmd == "uitheme" then
            if NS.Theme and NS.Theme.HandleSlashCommand then
                NS.Theme:HandleSlashCommand(rest)
            else
                NS:Print("|cffff9900ThemeManager module is not loaded.|r")
            end
        elseif cmd == "version" or cmd == "ver" or cmd == "loginmsg" then
            NS:EnsureDB()
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "on" or sub == "enable" or sub == "show" then
                WOWEngineDB.showLoginVersionMsg = true
                NS:Print("Login/reload version chat status line: |cff00ff00ON|r")
                if NS.PrintLoginVersionStatus then NS:PrintLoginVersionStatus(true) end
            elseif sub == "off" or sub == "disable" or sub == "hide" then
                WOWEngineDB.showLoginVersionMsg = false
                NS:Print("Login/reload version chat status line: |cffff9900OFF|r")
            elseif sub == "toggle" then
                WOWEngineDB.showLoginVersionMsg = (WOWEngineDB.showLoginVersionMsg == false)
                NS:Print("Login/reload version chat status line: " .. (WOWEngineDB.showLoginVersionMsg and "|cff00ff00ON|r" or "|cffff9900OFF|r"))
            else
                if NS.PrintLoginVersionStatus then NS:PrintLoginVersionStatus(true) end
                local isOn = not (WOWEngineDB and WOWEngineDB.showLoginVersionMsg == false)
                NS:Print("Login/reload status line is " .. (isOn and "|cff00ff00ON|r" or "|cffff9900OFF|r") .. ". Use |cffffd100/he version on|r or |cffffd100/he version off|r to toggle.")
            end
        elseif cmd == "matrices" or cmd == "matrix" or cmd == "hub" then
            if NS.ToggleMatricesHub then
                NS:ToggleMatricesHub()
            elseif NS.OpenMatricesHub then
                NS:OpenMatricesHub()
            end
        elseif cmd == "bagmatrix" or cmd == "bagstatus" or cmd == "bagpriority" then
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "chat" or sub == "print" then
                if NS.BagRouter and NS.BagRouter.PrintBagStatus then NS.BagRouter:PrintBagStatus() end
            elseif NS.BagRouter and NS.BagRouter.ToggleBagPriorityMatrix then
                NS.BagRouter:ToggleBagPriorityMatrix()
            elseif NS.BagRouter and NS.BagRouter.PrintBagStatus then
                NS.BagRouter:PrintBagStatus()
            end
        elseif cmd == "boe" or cmd == "boes" then
            NS.MailRouter:StageBoEsOnly()
        elseif cmd == "recipes" or cmd == "recipe" then
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "matrix" or sub == "zone" or sub == "zones" or sub == "vendors" then
                if NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                    NS.VendorRecipeAlert:OpenRecipeMatrix()
                end
            elseif NS.MailRouter and NS.MailRouter.PrintRecipeSortSummary then
                NS.MailRouter:PrintRecipeSortSummary()
            end
        elseif cmd == "recipematrix" or cmd == "vrecipes" or cmd == "vendorrecipes" then
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.ToggleRecipeMatrix then
                NS.VendorRecipeAlert:ToggleRecipeMatrix()
            elseif NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                NS.VendorRecipeAlert:OpenRecipeMatrix()
            else
                NS:Print("|cffff9900VendorRecipeAlert module is not loaded.|r")
            end
        elseif cmd == "tqmatrix" or cmd == "trainerquest" or cmd == "questmatrix" or cmd == "tq" then
            if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleTrainerQuestMatrix then
                NS.ProfessionMatrices:ToggleTrainerQuestMatrix(rest ~= "" and rest or nil)
            else
                NS:Print("|cffff9900ProfessionMatrices module is not loaded.|r")
            end
        elseif cmd == "mastermatrix" or cmd == "profmatrix" or cmd == "completionmatrix" or cmd == "masterprof" then
            if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleMasterMatrix then
                NS.ProfessionMatrices:ToggleMasterMatrix(rest ~= "" and rest or nil)
            else
                NS:Print("|cffff9900ProfessionMatrices module is not loaded.|r")
            end
        elseif cmd == "repmatrix" or cmd == "reputation" or cmd == "reprecipes" or cmd == "rep" then
            if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleReputationMatrix then
                NS.ProfessionMatrices:ToggleReputationMatrix(rest ~= "" and rest or nil)
            else
                NS:Print("|cffff9900ProfessionMatrices module is not loaded.|r")
            end
        elseif cmd == "perf" or cmd == "performance" or cmd == "perfmatrix" then
            if NS.PerformanceTracker and NS.PerformanceTracker.HandleSlashCommand then
                NS.PerformanceTracker:HandleSlashCommand(rest)
            else
                NS:Print("|cffff9900PerformanceTracker module is not loaded.|r")
            end
        elseif cmd == "perfgraph" or cmd == "graph" then
            if NS.PerformanceTracker and NS.PerformanceTracker.ToggleGraphPopup then
                NS.PerformanceTracker:ToggleGraphPopup(rest ~= "" and string.lower(rest) or "gold")
            end
        elseif cmd == "perfhud" or cmd == "hud" then
            if NS.PerformanceTracker and NS.PerformanceTracker.HandleSlashCommand then
                NS.PerformanceTracker:HandleSlashCommand((rest ~= "" and rest) or "hud")
            end
        elseif cmd == "mcmail" or cmd == "mastercraftmail" then
            if NS.HandleMastercraftMailCommand then
                pcall(function() NS:HandleMastercraftMailCommand(rest) end)
            end
        elseif cmd == "ship" then
            NS.MailRouter:StageNextBatch(C.Trim(rest))
        elseif cmd == "bank" then
            NS.BankSorter:RunSort("bank")
        elseif cmd == "bags" or cmd == "sort" then
            NS.BankSorter:RunSort("bags")
        elseif cmd == "gold" or cmd == "ledger" or cmd == "wealth" then
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "chat" or sub == "print" then
                if NS.BankSorter and NS.BankSorter.PrintGoldLedger then NS.BankSorter:PrintGoldLedger() end
            elseif NS.BankSorter and NS.BankSorter.ToggleGoldLedgerWindow then
                NS.BankSorter:ToggleGoldLedgerWindow()
            elseif NS.BankSorter and NS.BankSorter.PrintGoldLedger then
                NS.BankSorter:PrintGoldLedger()
            end
        elseif cmd == "minimap" then
            WOWEngineDB.minimapHide = not WOWEngineDB.minimapHide
            if not _G.WOWEngineMinimapButton then
                NS:InitMinimapButton()
            end
            if _G.WOWEngineMinimapButton then
                if WOWEngineDB.minimapHide then
                    _G.WOWEngineMinimapButton:Hide()
                    NS:Print("Minimap button hidden. Type |cffffd100/he minimap|r to restore.")
                else
                    _G.WOWEngineMinimapButton:Show()
                    NS:Print("Minimap button shown.")
                end
            end
        elseif cmd == "wave" or cmd == "questie" or cmd == "checklist" then
            if NS.WaveTracker and NS.WaveTracker.ShowUI then
                NS.WaveTracker:ShowUI()
            end
        elseif cmd == "trainer" or cmd == "trainers" then
            if NS.WaveTracker and NS.WaveTracker.PrintTrainerLookup then
                NS.WaveTracker:PrintTrainerLookup(rest)
            end
        elseif cmd == "pins" or cmd == "mappins" then
            if not NS.MapPins then
                NS:Print("Map Pins module is not loaded.")
            else
                local sub = string.lower(C.Trim(rest or ""))
                local cfg = NS.MapPins:GetConfig()
                if sub == "" then
                    NS.MapPins:ToggleControlWindow()
                elseif sub == "world" then
                    cfg.showWorldPins = not cfg.showWorldPins
                    NS.MapPins:RefreshAllPins()
                    NS:Print("World Map Vendor & Trainer Pins: " .. (cfg.showWorldPins and "|cff00ff00Shown|r" or "|cffff9900Hidden|r"))
                elseif sub == "minimap" then
                    cfg.showMinimapPins = not cfg.showMinimapPins
                    NS.MapPins:RefreshAllPins()
                    NS:Print("Minimap Vendor & Trainer Pins: " .. (cfg.showMinimapPins and "|cff00ff00Shown|r" or "|cffff9900Hidden|r"))
                elseif sub == "vendors" or sub == "vendor" then
                    cfg.showVendors = not cfg.showVendors
                    NS.MapPins:RefreshAllPins()
                    NS:Print("Recipe Vendor Pins: " .. (cfg.showVendors and "|cff00ff00Shown|r" or "|cffff9900Hidden|r"))
                elseif sub == "trainers" or sub == "trainer" then
                    cfg.showTrainers = not cfg.showTrainers
                    NS.MapPins:RefreshAllPins()
                    NS:Print("Profession Trainer Pins: " .. (cfg.showTrainers and "|cff00ff00Shown|r" or "|cffff9900Hidden|r"))
                elseif sub == "range" then
                    cfg.minimapRangeAnalysis = not cfg.minimapRangeAnalysis
                    NS:Print("Minimap-Range Auto-Analysis: " .. (cfg.minimapRangeAnalysis and "|cff00ff00ON|r" or "|cffff9900OFF|r"))
                elseif sub == "scan" then
                    local cnt = NS.MapPins:RunMinimapRangeScan(true)
                    NS:Print(string.format("Analyzed |cff00ff00%d|r vendor/trainer NPC(s) within minimap range.", cnt or 0))
                elseif sub == "on" then
                    cfg.showWorldPins = true
                    cfg.showMinimapPins = true
                    cfg.showVendors = true
                    cfg.showTrainers = true
                    NS.MapPins:RefreshAllPins()
                    NS:Print("All World Map & Minimap Vendor/Trainer pins |cff00ff00Enabled|r.")
                elseif sub == "off" then
                    cfg.showWorldPins = false
                    cfg.showMinimapPins = false
                    NS.MapPins:RefreshAllPins()
                    NS:Print("World Map & Minimap Vendor/Trainer pins |cffff9900Hidden|r.")
                elseif sub == "status" then
                    NS:Print(string.format("Map Pins -> World: %s | Minimap: %s | Vendors: %s | Trainers: %s | Range Analysis: %s (%d yd) | Entries: %d",
                        cfg.showWorldPins and "ON" or "OFF",
                        cfg.showMinimapPins and "ON" or "OFF",
                        cfg.showVendors and "ON" or "OFF",
                        cfg.showTrainers and "ON" or "OFF",
                        cfg.minimapRangeAnalysis and "ON" or "OFF",
                        tonumber(cfg.minimapRangeYards) or 120,
                        #(NS.MapPins.entries or {})))
                else
                    NS.MapPins:ToggleControlWindow()
                end
            end
        elseif cmd == "dock" then
            local ws = NS:GetWaveState()
            ws.dockQuestieHeader = not ws.dockQuestieHeader
            if ws.dockQuestieHeader then
                NS.WaveTracker:InitQuestieDock()
                NS:Print("WOWEngine heading docked onto Questie quest list.")
            else
                if NS.WaveTracker.questieDock then NS.WaveTracker.questieDock:Hide() end
                NS:Print("WOWEngine Questie heading hidden. Type |cffffd100/he dock|r to restore.")
            end
        elseif cmd == "exclude" then
            local target = C.Trim(rest or "")
            if target ~= "" then
                local okEx, exact = NS.Roster:SetWaveExcluded(target, true)
                if okEx then
                    NS:Print("Excluded |cffff9900" .. exact .. "|r from Wave Leveling Sync (kept for Mail).")
                    if NS.WaveTracker then NS.WaveTracker:RefreshUI(); NS.WaveTracker:RefreshQuestieDock() end
                else
                    NS:Print("Character '" .. target .. "' not found in verified roster.")
                end
            else
                if NS.WaveTracker and NS.WaveTracker.OpenManageAltsPopup then NS.WaveTracker:OpenManageAltsPopup() end
            end
        elseif cmd == "include" then
            local target = C.Trim(rest or "")
            if target ~= "" then
                local okIn, exact = NS.Roster:SetWaveExcluded(target, false)
                if okIn then
                    NS:Print("Included |cff00ff00" .. exact .. "|r in Wave Leveling Sync.")
                    if NS.WaveTracker then NS.WaveTracker:RefreshUI(); NS.WaveTracker:RefreshQuestieDock() end
                else
                    NS:Print("Character '" .. target .. "' not found in verified roster.")
                end
            else
                if NS.WaveTracker and NS.WaveTracker.OpenManageAltsPopup then NS.WaveTracker:OpenManageAltsPopup() end
            end
        elseif cmd == "excludemail" then
            local target = C.Trim(rest or "")
            if target ~= "" then
                local okEx, exact = NS.Roster:SetMailExcluded(target, true)
                if okEx then
                    NS:Print("Excluded |cffff9900" .. exact .. "|r from Mail Routing.")
                else
                    NS:Print("Character '" .. target .. "' not found in verified roster.")
                end
            else
                NS:Print("Usage: |cffffd100/he excludemail CharacterName|r")
            end
        elseif cmd == "includemail" then
            local target = C.Trim(rest or "")
            if target ~= "" then
                local okIn, exact = NS.Roster:SetMailExcluded(target, false)
                if okIn then
                    NS:Print("Re-enabled |cff00ff00" .. exact .. "|r for Mail Routing.")
                else
                    NS:Print("Character '" .. target .. "' not found in verified roster.")
                end
            else
                NS:Print("Usage: |cffffd100/he includemail CharacterName|r")
            end
        elseif cmd == "snooze" then
            if NS.WaveTracker and NS.WaveTracker.Snooze then
                NS.WaveTracker:Snooze(tonumber(rest) or 30)
            end
        elseif cmd == "setbugurl" then
            local newUrl = C.Trim(rest or "")
            if newUrl ~= "" then
                WOWEngineDB.bugReportUrl = newUrl
                NS:Print("Bug submission URL updated to: |cff00ff00" .. newUrl .. "|r")
            else
                NS:Print("Current Bug URL: |cffffd100" .. (NS.BugReporter and NS.BugReporter:GetSubmissionURL() or "?") .. "|r")
                NS:Print("Usage: |cffffd100/he setbugurl https://github.com/YOUR_USER/WOWEngine/issues/new?template=bug_report.yml|r")
            end
        elseif cmd == "bugreport" or cmd == "bug" or cmd == "report" then
            if NS.BugReporter and NS.BugReporter.Show then
                NS.BugReporter:Show()
            end
        elseif cmd == "diag" then
            local ver, build, _, iface = GetBuildInfo()
            local realm, faction = NS:GetContextKeys()
            local verTag = (NS and type(NS.FormatVersionTag) == "function") and NS:FormatVersionTag() or tostring(NS.Version or "dev")
            NS:Print("=== WOWEngine " .. verTag .. " Diagnostic ===")
            NS:Print("Client: " .. tostring(ver) .. " (" .. tostring(build) .. ") | Interface: " .. tostring(iface))
            NS:Print("Context: " .. realm .. " (" .. faction .. ") | Verified Alts: " .. tostring(NS.Roster:GetVerifiedCount()) .. " | Mode: " .. tostring(WOWEngineDB.multiAltMode))
            NS:Print("KeepOwnMats: " .. tostring(WOWEngineDB.keepOwnCategoryMats) .. " | Onboarding: " .. tostring(NS.Onboarding ~= nil))
            NS:Print("Bridges -> Altoholic: " .. tostring(C.IsAltoholicAvailable()) .. " | Mastercraft: " .. tostring(C.IsMastercraftAvailable()) .. " | Auctionator: " .. tostring(C.IsAuctionatorAvailable()))
            NS:Print("MinimapButton: " .. tostring(_G.WOWEngineMinimapButton ~= nil) .. " (Shown: " .. tostring(_G.WOWEngineMinimapButton and _G.WOWEngineMinimapButton:IsShown()) .. ")")
        else
            NS:Print("|cffff9900Unknown /he command:|r '" .. cmd .. "'. Available commands:")
            PrintHelp()
        end
    end)
    if not ok then
        if NS.RecordError then NS:RecordError("/he", err) end
        NS:Print("|cffff4444Error in /he command:|r " .. tostring(err))
    end
end

-- ============================================================
-- MASTERCRAFT "SEND MATERIALS TO AN ALT" SIDE PANEL SUPPRESSOR
-- ============================================================
-- Nil-safe, forbidden-safe & 100% Blizzard TOS compliant (WoW Forever 16001):
-- Thoroughly discovers Mastercraft's "Send materials to an alt" side panel(s)
-- across global frame names, addon/AceAddon tables, UIParent/MailFrame/SendMailFrame
-- child trees, anchor relationships, and bounded EnumerateFrames fallback.
-- Caches ALL matched frames, hooks Show/SetShown/OnShow safely via hooksecurefunc
-- & HookScript, suppresses across MAIL_SHOW / Tab 2 / MAIL_SEND_INFO_UPDATE /
-- BAG_UPDATE / StageNextBatch when MC Auto-Hide is ON, and allows manual opening
-- via the "Mastercraft Mail" button or /he mcmail.

local mcCachedFrames = {}
local mcCachedFrameSet = {}
local mcPrimaryMailFrame = nil
local mcPrimaryHolder = nil
local mcHookedFrames = {}
local mcShowHookedFrames = {}
local mcSetScriptHooked = {}
local mcRehookingOnShow = {}
local manualOverrideShown = false
local mcSuppressInFlight = false
local mcMailFrameHooked = false
local mcLastBagRescanTime = 0

local function IsMastercraftSuppressEnabled()
    if NS and NS.MailRouter and type(NS.MailRouter.IsMastercraftAutoHideEnabled) == "function" then
        return NS.MailRouter:IsMastercraftAutoHideEnabled()
    end
    return not (type(WOWEngineDB) == "table" and WOWEngineDB.suppressMastercraftMailPopup == false)
end

local function IsManualOverrideShown()
    if NS and NS.MailRouter and type(NS.MailRouter.IsMastercraftManualOverrideActive) == "function" then
        return manualOverrideShown or NS.MailRouter:IsMastercraftManualOverrideActive()
    end
    return manualOverrideShown
end

local function SetManualOverrideShown(active)
    manualOverrideShown = (active == true)
    if NS and NS.MailRouter and type(NS.MailRouter.SetMastercraftManualOverride) == "function" then
        NS.MailRouter:SetMastercraftManualOverride(manualOverrideShown)
    end
end

local function SafeIsForbidden(obj)
    if type(obj) ~= "table" then return true end
    local okFn, fn = pcall(function() return obj.IsForbidden end)
    if not okFn then return true end
    if type(fn) == "function" then
        local okCall, forb = pcall(fn, obj)
        if not okCall or forb == true then
            return true
        end
    end
    return false
end

local function SafeGetName(obj)
    if SafeIsForbidden(obj) then return nil end
    local okFn, fn = pcall(function() return obj.GetName end)
    if not okFn or type(fn) ~= "function" then return nil end
    local ok, nm = pcall(fn, obj)
    if ok and type(nm) == "string" and nm ~= "" and not (C and C.IsSecret and C.IsSecret(nm)) then
        return nm
    end
    return nil
end

local function SafeGetParent(obj)
    if SafeIsForbidden(obj) then return nil end
    local okFn, fn = pcall(function() return obj.GetParent end)
    if not okFn or type(fn) ~= "function" then return nil end
    local ok, p = pcall(fn, obj)
    if ok and type(p) == "table" and not SafeIsForbidden(p) then
        return p
    end
    return nil
end

local function SafeIsShown(obj)
    if SafeIsForbidden(obj) then return false end
    local okFn, fn = pcall(function() return obj.IsShown end)
    if not okFn or type(fn) ~= "function" then return false end
    local ok, shown = pcall(fn, obj)
    return ok and shown == true or false
end

local function SafeHasShowHide(obj)
    if SafeIsForbidden(obj) then return false end
    local ok, hasBoth = pcall(function()
        return type(obj.Show) == "function" and type(obj.Hide) == "function"
    end)
    return ok and hasBoth == true or false
end

local EXCLUDED_FRAME_PREFIXES = {
    "WOWEngine",
    "MailFrame",
    "Inbox",
    "OpenMail",
    "Stationery",
    "StaticPopup",
    "DropDownList",
    "GameTooltip",
    "ItemRefTooltip",
    "ChatFrame",
    "ContainerFrame",
    "BagFrame",
    "BankFrame",
    "MerchantFrame",
    "AuctionFrame",
    "TradeSkillFrame",
    "CraftFrame",
    "SpellBookFrame",
    "ProfessionsFrame",
    "PlayerFrame",
    "TargetFrame",
    "Minimap",
}

local function IsOwnOrBlizzardMailFrame(frame)
    if not frame or type(frame) ~= "table" then return true end
    if SafeIsForbidden(frame) then return true end
    if frame == _G.MailFrame or frame == _G.SendMailFrame or frame == _G.InboxFrame
        or frame == _G.OpenMailFrame or frame == _G.WOWEngineMailActionBar
        or frame == _G.UIParent or frame == _G.WorldFrame
        or frame == _G.GameTooltip or frame == _G.ItemRefTooltip then
        return true
    end
    local nm = SafeGetName(frame)
    if nm then
        local low = string.lower(nm)
        local isMcNamed = (string.find(low, "mastercraft", 1, true) ~= nil) or (string.find(low, "craftonomics", 1, true) ~= nil)
        if not isMcNamed then
            if string.sub(nm, 1, 8) == "SendMail" then
                return true
            end
            for _, pref in ipairs(EXCLUDED_FRAME_PREFIXES) do
                if string.sub(nm, 1, #pref) == pref then
                    return true
                end
            end
        end
    end
    return false
end

local function CleanFontText(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    if C and C.IsSecret and C.IsSecret(raw) then return nil end
    local s = string.gsub(raw, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    s = string.gsub(s, "|T.-|t", "")
    s = string.gsub(s, "|A.-|a", "")
    if C and C.Trim then
        s = C.Trim(s)
    else
        s = string.gsub(s, "^%s*(.-)%s*$", "%1")
    end
    if s == "" then return nil end
    return string.lower(s)
end

local function TextMatchesMastercraftMail(raw, allowAnchoredHint)
    local low = CleanFontText(raw)
    if not low then return false end
    if string.find(low, "send materials to an alt", 1, true)
        or string.find(low, "send materials to alt", 1, true)
        or string.find(low, "materials to an alt", 1, true)
        or string.find(low, "send alt materials", 1, true)
        or string.find(low, "materials for alts", 1, true)
        or string.find(low, "send to alt", 1, true) then
        return true
    end
    local hasBrand = (string.find(low, "mastercraft", 1, true) ~= nil) or (string.find(low, "craftonomics", 1, true) ~= nil)
    if hasBrand and (string.find(low, "mail", 1, true) or string.find(low, "alt", 1, true)
        or string.find(low, "materials", 1, true) or string.find(low, "send", 1, true)) then
        return true
    end
    if allowAnchoredHint then
        if string.find(low, "send materials", 1, true)
            or (string.find(low, "materials", 1, true) and string.find(low, "alt", 1, true))
            or hasBrand then
            return true
        end
    end
    return false
end

local function FontStringHasMastercraftMailTitle(obj, allowAnchoredHint)
    if type(obj) ~= "table" or SafeIsForbidden(obj) then return false end
    local okFn, fn = pcall(function() return obj.GetText end)
    if not okFn or type(fn) ~= "function" then return false end
    local ok, t = pcall(fn, obj)
    if ok and type(t) == "string" and t ~= "" then
        return TextMatchesMastercraftMail(t, allowAnchoredHint)
    end
    return false
end

local function IsDescendantOfMailFrame(obj)
    local cur = obj
    local guard = 0
    while cur and guard < 8 do
        if cur == _G.MailFrame or cur == _G.SendMailFrame or cur == _G.InboxFrame or cur == _G.OpenMailFrame then
            return true
        end
        cur = SafeGetParent(cur)
        guard = guard + 1
    end
    return false
end

local function IsAnchoredToMailFrame(frame)
    if type(frame) ~= "table" or SafeIsForbidden(frame) then return false end
    local okN, numPts = pcall(function()
        return frame.GetNumPoints and frame:GetNumPoints() or 0
    end)
    if not okN or type(numPts) ~= "number" or numPts <= 0 then return false end
    for i = 1, math.min(numPts, 8) do
        local okP, _, relTo = pcall(frame.GetPoint, frame, i)
        if okP and type(relTo) == "table" and not SafeIsForbidden(relTo) then
            if IsDescendantOfMailFrame(relTo) then
                return true
            end
        end
    end
    return false
end

local function ResolveTopPopupFrame(frame)
    local cur = frame
    local depth = 0
    while cur and depth < 8 do
        local p = SafeGetParent(cur)
        if not p or p == _G.UIParent or p == _G.WorldFrame
            or p == _G.MailFrame or p == _G.SendMailFrame or p == _G.InboxFrame or p == _G.OpenMailFrame then
            return cur
        end
        if IsOwnOrBlizzardMailFrame(p) then
            return cur
        end
        cur = p
        depth = depth + 1
    end
    return frame
end

local function FrameTreeHasMastercraftMailText(frame, depth, visited, allowAnchoredHint)
    if type(frame) ~= "table" or SafeIsForbidden(frame) then return false end
    depth = depth or 0
    visited = visited or {}
    if depth > 8 or visited[frame] then return false end
    visited[frame] = true

    local directTitleFields = { "TitleText", "title", "HeaderText", "headerText", "titletext", "Text", "text", "label", "Label" }
    for _, key in ipairs(directTitleFields) do
        local okV, val = pcall(function() return frame[key] end)
        if okV and val then
            if type(val) == "string" and TextMatchesMastercraftMail(val, allowAnchoredHint) then
                return true
            elseif type(val) == "table" and FontStringHasMastercraftMailTitle(val, allowAnchoredHint) then
                return true
            end
        end
    end

    local okTC, tc = pcall(function() return frame.TitleContainer end)
    if okTC and type(tc) == "table" and not SafeIsForbidden(tc) then
        local okTT, tt = pcall(function() return tc.TitleText end)
        if okTT and FontStringHasMastercraftMailTitle(tt, allowAnchoredHint) then
            return true
        end
    end

    -- AceGUI widget container pattern (frame.obj.titletext / frame.obj.title)
    local okObj, aceObj = pcall(function() return frame.obj end)
    if okObj and type(aceObj) == "table" and not SafeIsForbidden(aceObj) then
        for _, key in ipairs({ "titletext", "title", "label" }) do
            local okAV, av = pcall(function() return aceObj[key] end)
            if okAV and av then
                if type(av) == "string" and TextMatchesMastercraftMail(av, allowAnchoredHint) then
                    return true
                elseif type(av) == "table" and FontStringHasMastercraftMailTitle(av, allowAnchoredHint) then
                    return true
                end
            end
        end
    end

    local okR, regions = pcall(function()
        return frame.GetRegions and { frame:GetRegions() } or nil
    end)
    if okR and type(regions) == "table" then
        for _, r in ipairs(regions) do
            if FontStringHasMastercraftMailTitle(r, allowAnchoredHint) then
                return true
            end
        end
    end

    local okH, holder = pcall(function() return frame.mcFrameHolder end)
    if okH and type(holder) == "table" and holder ~= frame and not SafeIsForbidden(holder) then
        if FrameTreeHasMastercraftMailText(holder, depth + 1, visited, allowAnchoredHint) then
            return true
        end
    end

    if depth < 8 then
        local okC, children = pcall(function()
            return frame.GetChildren and { frame:GetChildren() } or nil
        end)
        if okC and type(children) == "table" then
            for _, ch in ipairs(children) do
                if not IsOwnOrBlizzardMailFrame(ch) and FrameTreeHasMastercraftMailText(ch, depth + 1, visited, allowAnchoredHint) then
                    return true
                end
            end
        end
    end
    return false
end

local function ResolveMastercraftTargetPair(candidate)
    if type(candidate) ~= "table" or SafeIsForbidden(candidate) then return nil, nil end
    local okH, holderRaw = pcall(function() return candidate.mcFrameHolder end)
    local holder = (okH and type(holderRaw) == "table" and SafeHasShowHide(holderRaw) and not IsOwnOrBlizzardMailFrame(holderRaw))
        and holderRaw or nil
    local base = holder or candidate
    if not SafeHasShowHide(base) then
        local okF, innerF = pcall(function() return candidate.frame end)
        if okF and type(innerF) == "table" and SafeHasShowHide(innerF) and not IsOwnOrBlizzardMailFrame(innerF) then
            base = innerF
        else
            return nil, nil
        end
    end
    local top = ResolveTopPopupFrame(base)
    if not top or IsOwnOrBlizzardMailFrame(top) then
        if holder and not IsOwnOrBlizzardMailFrame(holder) then
            return holder, holder
        end
        if not IsOwnOrBlizzardMailFrame(base) then
            return base, holder or base
        end
        return nil, nil
    end
    return top, holder or top
end

local function CacheMastercraftFrame(frame, isPrimaryHint)
    if type(frame) ~= "table" or not SafeHasShowHide(frame) or IsOwnOrBlizzardMailFrame(frame) then
        return false
    end
    if not mcCachedFrameSet[frame] then
        mcCachedFrameSet[frame] = true
        table.insert(mcCachedFrames, frame)
    end
    if isPrimaryHint or not mcPrimaryMailFrame then
        mcPrimaryMailFrame = frame
    end
    return true
end

local function RecordMastercraftCandidate(candidate, isPrimaryHint)
    local top, holder = ResolveMastercraftTargetPair(candidate)
    if not top then return false end
    CacheMastercraftFrame(top, isPrimaryHint)
    if holder and holder ~= top then
        CacheMastercraftFrame(holder, false)
        if isPrimaryHint or not mcPrimaryHolder then
            mcPrimaryHolder = holder
        end
    elseif isPrimaryHint or not mcPrimaryHolder then
        mcPrimaryHolder = top
    end
    if type(candidate) == "table" and candidate ~= top and candidate ~= holder and SafeHasShowHide(candidate) and not IsOwnOrBlizzardMailFrame(candidate) then
        CacheMastercraftFrame(candidate, false)
    end
    return true
end

local function NameLooksLikeMcMail(nameStr)
    if type(nameStr) ~= "string" or nameStr == "" then return false end
    local low = string.lower(nameStr)
    local hasBrand = (string.find(low, "mastercraft", 1, true) ~= nil)
        or (string.find(low, "craftonomics", 1, true) ~= nil)
        or (string.sub(low, 1, 2) == "mc" and (string.find(low, "mail", 1, true) or string.find(low, "holder", 1, true)))
    if not hasBrand then return false end
    return (string.find(low, "mail", 1, true) ~= nil)
        or (string.find(low, "alt", 1, true) ~= nil)
        or (string.find(low, "send", 1, true) ~= nil)
        or (string.find(low, "material", 1, true) ~= nil)
end

local function InspectContainerForMcMailFrames(container)
    if not container or type(container) ~= "table" or SafeIsForbidden(container) then return end

    -- Direct .mcFrameHolder or keyed frame references on container
    local okDH, directHolder = pcall(function() return rawget(container, "mcFrameHolder") end)
    if okDH and type(directHolder) == "table" and not IsOwnOrBlizzardMailFrame(directHolder) then
        if FrameTreeHasMastercraftMailText(directHolder, 0, nil, true) then
            RecordMastercraftCandidate(directHolder, true)
        end
    end

    pcall(function()
        local scanned = 0
        for k, v in pairs(container) do
            scanned = scanned + 1
            if scanned > 600 then break end
            if type(v) == "table" and not IsOwnOrBlizzardMailFrame(v) then
                local hasHolderKey = (k == "mcFrameHolder")
                local okVH, vh = pcall(function() return rawget(v, "mcFrameHolder") end)
                if hasHolderKey or (okVH and type(vh) == "table") then
                    if FrameTreeHasMastercraftMailText(v, 0, nil, true) then
                        RecordMastercraftCandidate(v, true)
                    end
                end
            end
        end
    end)

    local okCh, children = pcall(function()
        return container.GetChildren and { container:GetChildren() } or nil
    end)
    if not okCh or type(children) ~= "table" then return end

    for _, ch in ipairs(children) do
        if type(ch) == "table" and not IsOwnOrBlizzardMailFrame(ch) and SafeHasShowHide(ch) then
            local okH, chHolder = pcall(function() return ch.mcFrameHolder end)
            local hasHolder = (okH and type(chHolder) == "table")
            local anchoredToMail = (container == _G.MailFrame or container == _G.SendMailFrame or container == _G.InboxFrame)
                or IsAnchoredToMailFrame(ch)
            local nm = SafeGetName(ch)
            if hasHolder and FrameTreeHasMastercraftMailText(ch, 0, nil, true) then
                RecordMastercraftCandidate(ch, true)
            elseif FrameTreeHasMastercraftMailText(ch, 0, nil, anchoredToMail) then
                RecordMastercraftCandidate(ch, hasHolder or anchoredToMail)
            elseif anchoredToMail and (hasHolder or NameLooksLikeMcMail(nm)) then
                RecordMastercraftCandidate(ch, true)
            end
        end
    end
end

local function WalkAddonTableForMcMailFrames(tbl, depth, visited, budget)
    if type(tbl) ~= "table" or SafeIsForbidden(tbl) then return end
    depth = depth or 0
    if depth > 4 or visited[tbl] or budget.count >= 800 then return end
    visited[tbl] = true

    pcall(function()
        for k, v in pairs(tbl) do
            budget.count = budget.count + 1
            if budget.count > 800 then break end
            if type(v) == "table" and not SafeIsForbidden(v) then
                local kLow = (type(k) == "string") and string.lower(k) or ""
                local keyIsMailish = (string.find(kLow, "mail", 1, true) ~= nil)
                    or (string.find(kLow, "alt", 1, true) ~= nil)
                    or (string.find(kLow, "send", 1, true) ~= nil)
                    or (kLow == "mcframeholder")
                local isFrameObj = SafeHasShowHide(v)
                if isFrameObj and not IsOwnOrBlizzardMailFrame(v) then
                    local anchored = IsAnchoredToMailFrame(v)
                    if FrameTreeHasMastercraftMailText(v, 0, nil, keyIsMailish or anchored)
                        or (keyIsMailish and (kLow ~= "mcframeholder" or anchored)) then
                        RecordMastercraftCandidate(v, true)
                    end
                elseif not isFrameObj and depth < 4 then
                    if keyIsMailish or kLow == "ui" or kLow == "frames" or kLow == "windows" or kLow == "modules" or kLow == "widgets" or depth == 0 then
                        WalkAddonTableForMcMailFrames(v, depth + 1, visited, budget)
                    end
                end
            end
        end
    end)
end

local function ScanAndCacheMastercraftMailFrames(forceRescan)
    -- Prune any invalid entries from cache
    if #mcCachedFrames > 0 then
        local valid = {}
        mcCachedFrameSet = {}
        for _, f in ipairs(mcCachedFrames) do
            if type(f) == "table" and SafeHasShowHide(f) and not IsOwnOrBlizzardMailFrame(f) then
                mcCachedFrameSet[f] = true
                table.insert(valid, f)
            end
        end
        mcCachedFrames = valid
        if mcPrimaryMailFrame and not mcCachedFrameSet[mcPrimaryMailFrame] then
            mcPrimaryMailFrame = mcCachedFrames[1]
            mcPrimaryHolder = mcCachedFrames[1]
        end
    end

    if not forceRescan and #mcCachedFrames > 0 then
        return mcCachedFrames
    end

    -- Pass 1: Known global frame names (Mastercraft / MasterCrafter / Craftonomics)
    local knownGlobals = {
        "MastercraftMailFrame", "MasterCraftMailFrame", "MasterCrafterMailFrame", "CraftonomicsMailFrame",
        "MastercraftSendMaterialsFrame", "MasterCraftSendMaterialsFrame", "MasterCrafterSendMaterialsFrame", "CraftonomicsSendMaterialsFrame",
        "MastercraftSendMailFrame", "MasterCraftSendMailFrame", "MasterCrafterSendMailFrame", "CraftonomicsSendMailFrame",
        "MastercraftAltMailFrame", "MasterCraftAltMailFrame", "MasterCrafterAltMailFrame", "CraftonomicsAltMailFrame",
        "MastercraftMailingFrame", "MasterCraftMailingFrame", "MasterCrafterMailingFrame", "CraftonomicsMailingFrame",
        "Mastercraft_MailFrame", "MasterCrafter_MailFrame", "Craftonomics_MailFrame", "MCMailFrame", "MC_MailFrame",
    }
    for _, gName in ipairs(knownGlobals) do
        local fr = rawget(_G, gName)
        if type(fr) == "table" and not IsOwnOrBlizzardMailFrame(fr) then
            RecordMastercraftCandidate(fr, true)
        end
    end

    -- Pass 2: Addon global tables & AceAddon-3.0 modules (recursive bounded walk)
    local addonRoots = {}
    for _, gKey in ipairs({ "Mastercraft", "MasterCraft", "MasterCrafter", "Craftonomics" }) do
        local tbl = rawget(_G, gKey)
        if type(tbl) == "table" then
            table.insert(addonRoots, tbl)
        end
    end
    if type(_G.LibStub) == "function" or (type(_G.LibStub) == "table" and type(_G.LibStub.GetLibrary) == "function") then
        local okAce, aceAddon = pcall(function() return _G.LibStub("AceAddon-3.0", true) end)
        if okAce and type(aceAddon) == "table" and type(aceAddon.GetAddon) == "function" then
            for _, aName in ipairs({ "Mastercraft", "MasterCraft", "MasterCrafter", "Craftonomics" }) do
                local okA, inst = pcall(aceAddon.GetAddon, aceAddon, aName, true)
                if okA and type(inst) == "table" then
                    table.insert(addonRoots, inst)
                end
            end
        end
    end
    local walkedTables = {}
    local walkBudget = { count = 0 }
    for _, rootTbl in ipairs(addonRoots) do
        WalkAddonTableForMcMailFrames(rootTbl, 0, walkedTables, walkBudget)
    end

    -- Pass 3: Walk UIParent, MailFrame, SendMailFrame, and InboxFrame children & regions
    for _, parentFrame in ipairs({ _G.MailFrame, _G.SendMailFrame, _G.InboxFrame, _G.UIParent }) do
        if parentFrame then
            InspectContainerForMcMailFrames(parentFrame)
        end
    end

    -- Pass 4: Bounded EnumerateFrames fallback (100% forbidden-safe, collects ALL matches)
    if type(EnumerateFrames) == "function" then
        local okFirst, f = pcall(EnumerateFrames)
        local guard = 0
        while okFirst and f and guard < 10000 do
            guard = guard + 1
            if not IsOwnOrBlizzardMailFrame(f) and SafeHasShowHide(f) then
                local okH, fHolder = pcall(function() return f.mcFrameHolder end)
                local hasHolder = (okH and type(fHolder) == "table")
                local fName = SafeGetName(f)
                local anchoredToMail = IsAnchoredToMailFrame(f)
                if hasHolder and FrameTreeHasMastercraftMailText(f, 0, nil, true) then
                    RecordMastercraftCandidate(f, true)
                elseif NameLooksLikeMcMail(fName) then
                    RecordMastercraftCandidate(f, true)
                elseif anchoredToMail and (hasHolder or FrameTreeHasMastercraftMailText(f, 0, nil, true)) then
                    RecordMastercraftCandidate(f, true)
                elseif SafeIsShown(f) and FrameTreeHasMastercraftMailText(f, 0, nil, false) then
                    RecordMastercraftCandidate(f, false)
                end
            end
            local okNext, nextF = pcall(EnumerateFrames, f)
            if not okNext then break end
            f = nextF
        end
    end

    return mcCachedFrames
end

local function EnforceHideMcFrame(frame)
    if mcSuppressInFlight then return end
    if not IsMastercraftSuppressEnabled() or IsManualOverrideShown() then return end
    mcSuppressInFlight = true
    pcall(function()
        if type(frame) == "table" and not IsOwnOrBlizzardMailFrame(frame) and SafeHasShowHide(frame) then
            if SafeIsShown(frame) then
                pcall(frame.Hide, frame)
            end
        end
        for _, cached in ipairs(mcCachedFrames) do
            if type(cached) == "table" and not IsOwnOrBlizzardMailFrame(cached) and SafeHasShowHide(cached) then
                if SafeIsShown(cached) then
                    pcall(cached.Hide, cached)
                end
            end
        end
    end)
    mcSuppressInFlight = false
end

local function HookSingleMcFrame(targetFrame)
    if type(targetFrame) ~= "table" or IsOwnOrBlizzardMailFrame(targetFrame) or not SafeHasShowHide(targetFrame) then
        return
    end
    if not mcHookedFrames[targetFrame] and type(targetFrame.HookScript) == "function" then
        mcHookedFrames[targetFrame] = true
        pcall(targetFrame.HookScript, targetFrame, "OnShow", function(self)
            EnforceHideMcFrame(self)
        end)
        pcall(targetFrame.HookScript, targetFrame, "OnHide", function()
            if mcSuppressInFlight then return end
            -- Only clear manual override once all matched Mastercraft mail frames are closed
            local anyStillShown = false
            for _, cf in ipairs(mcCachedFrames) do
                if SafeIsShown(cf) then
                    anyStillShown = true
                    break
                end
            end
            if not anyStillShown then
                SetManualOverrideShown(false)
            end
        end)
    end
    if not mcShowHookedFrames[targetFrame] and type(hooksecurefunc) == "function" then
        mcShowHookedFrames[targetFrame] = true
        if type(targetFrame.Show) == "function" then
            pcall(hooksecurefunc, targetFrame, "Show", function(self)
                EnforceHideMcFrame(self)
            end)
        end
        if type(targetFrame.SetShown) == "function" then
            pcall(hooksecurefunc, targetFrame, "SetShown", function(self, shown)
                if shown then
                    EnforceHideMcFrame(self)
                end
            end)
        end
    end
    -- If Mastercraft calls SetScript("OnShow", ...) after we hooked it, re-attach our OnShow post-hook safely
    if not mcSetScriptHooked[targetFrame] and type(hooksecurefunc) == "function" and type(targetFrame.SetScript) == "function" then
        mcSetScriptHooked[targetFrame] = true
        pcall(hooksecurefunc, targetFrame, "SetScript", function(self, scriptType)
            if scriptType == "OnShow" and not mcRehookingOnShow[self] and type(self.HookScript) == "function" then
                mcRehookingOnShow[self] = true
                pcall(self.HookScript, self, "OnShow", function(s)
                    EnforceHideMcFrame(s)
                end)
                mcRehookingOnShow[self] = false
            end
        end)
    end
end

local function HookAndSuppressMastercraftMailFrame(forceRescan)
    local frames = ScanAndCacheMastercraftMailFrames(forceRescan)
    if #frames == 0 and not forceRescan then
        frames = ScanAndCacheMastercraftMailFrames(true)
    end
    if #frames == 0 then return nil, nil end

    for _, fr in ipairs(frames) do
        HookSingleMcFrame(fr)
    end

    if IsMastercraftSuppressEnabled() and not IsManualOverrideShown() then
        EnforceHideMcFrame(mcPrimaryMailFrame or frames[1])
    end

    return mcPrimaryMailFrame or frames[1], mcPrimaryHolder or mcPrimaryMailFrame or frames[1]
end

local function RefreshMcSuppressButtonLabel()
    local sb = _G.WOWEngineMailMcSuppressButton
    if not sb then return end
    local lbl = IsMastercraftSuppressEnabled() and "MC Auto-Hide: |cff00ff00ON|r" or "MC Auto-Hide: |cffff9900OFF|r"
    sb:SetText(lbl)
    local fs = sb.GetFontString and sb:GetFontString() or nil
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", sb, "LEFT", 6, 0)
        fs:SetPoint("RIGHT", sb, "RIGHT", -6, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
        local sw = fs.GetStringWidth and fs:GetStringWidth() or 0
        if type(sw) == "number" and sw > 0 then
            local needed = math.max(134, math.ceil(sw + 22))
            if sb.GetWidth and sb:GetWidth() < needed then
                sb:SetWidth(needed)
            end
            local bar = _G.WOWEngineMailActionBar
            if bar and bar.GetWidth and bar.SetWidth then
                local minBarW = 134 + needed + 16
                if bar:GetWidth() < minBarW then
                    bar:SetWidth(minBarW)
                end
            end
        end
    end
end

function NS:SuppressMastercraftMailPopup(forceRescan, scheduleFollowups)
    if not IsMastercraftSuppressEnabled() or IsManualOverrideShown() then return false end
    pcall(HookAndSuppressMastercraftMailFrame, forceRescan ~= false)
    if scheduleFollowups and C_Timer and C_Timer.After then
        for _, delay in ipairs({ 0.05, 0.20, 0.50 }) do
            C_Timer.After(delay, function()
                if IsMastercraftSuppressEnabled() and not IsManualOverrideShown()
                    and (_G.MailFrame and _G.MailFrame:IsShown()) then
                    pcall(HookAndSuppressMastercraftMailFrame, true)
                end
            end)
        end
    end
    return true
end

function NS:ApplyMastercraftSuppression(enabledOpt)
    WOWEngineDB = WOWEngineDB or {}
    if enabledOpt ~= nil then
        WOWEngineDB.suppressMastercraftMailPopup = (enabledOpt == true)
    end
    if IsMastercraftSuppressEnabled() then
        SetManualOverrideShown(false)
        NS:SuppressMastercraftMailPopup(true, true)
    end
    RefreshMcSuppressButtonLabel()
end

function NS:ToggleMastercraftMailPopup()
    local top, holder = HookAndSuppressMastercraftMailFrame(#mcCachedFrames == 0)
    if not top then
        top, holder = HookAndSuppressMastercraftMailFrame(true)
    end
    if not top then
        if C and C.IsMastercraftAvailable and not C.IsMastercraftAvailable() then
            NS:Print("|cffff9900Mastercraft is not loaded.|r Enable Mastercraft to use its 'Send materials to an alt' window.")
        else
            NS:Print("|cffff9900Mastercraft's 'Send materials to an alt' window was not found.|r Open the mailbox with reagents needed by an alt first.")
        end
        return
    end

    local isVisible = false
    for _, fr in ipairs(mcCachedFrames) do
        if SafeIsShown(fr) then
            isVisible = true
            break
        end
    end
    if isVisible then
        SetManualOverrideShown(false)
        mcSuppressInFlight = true
        for _, fr in ipairs(mcCachedFrames) do
            if SafeHasShowHide(fr) and SafeIsShown(fr) then
                pcall(fr.Hide, fr)
            end
        end
        mcSuppressInFlight = false
        NS:Print("|cffffd100Mastercraft Mail window hidden.|r")
    else
        SetManualOverrideShown(true)
        pcall(top.Show, top)
        if holder and holder ~= top then pcall(holder.Show, holder) end
        for _, fr in ipairs(mcCachedFrames) do
            if fr ~= top and fr ~= holder and SafeHasShowHide(fr) then
                pcall(fr.Show, fr)
            end
        end
        if top.Raise then pcall(top.Raise, top) end
        NS:Print("|cff00ff00Mastercraft Mail window opened|r (auto-hide bypassed until you close it or leave the mailbox).")
    end
end

function NS:HandleMastercraftMailCommand(arg)
    local sub = string.lower(C.Trim(arg or ""))
    if sub == "on" or sub == "suppress" or sub == "hide" or sub == "enable" then
        NS:ApplyMastercraftSuppression(true)
        NS:Print("|cff00ff00Mastercraft mail auto-popup suppression enabled.|r Click |cffffd100Mastercraft Mail|r on the mail bar anytime to open it manually.")
    elseif sub == "off" or sub == "allow" or sub == "disable" then
        NS:ApplyMastercraftSuppression(false)
        NS:Print("|cffffd100Mastercraft mail auto-popup suppression disabled.|r Mastercraft may auto-open at the mailbox.")
    else
        NS:ToggleMastercraftMailPopup()
    end
end

-- Mailbox UI Action Bar: Docked cleanly ABOVE SendMailFrame (NEVER shown on Inbox Tab 1)
local mailBarHooked = false

local function AnchorMailActionBar(bar)
    if not bar then return end
    local smf = _G.SendMailFrame
    local mf = _G.MailFrame
    if not smf then return end

    bar:ClearAllPoints()
    if mf and mf.TitleContainer then
        -- Align flush with right edge above the title bar, leaving the top-left portrait completely clear
        bar:SetPoint("BOTTOMRIGHT", mf.TitleContainer, "TOPRIGHT", 0, 4)
    elseif mf then
        bar:SetPoint("BOTTOMRIGHT", mf, "TOPRIGHT", -2, 4)
    else
        bar:SetPoint("BOTTOM", smf, "TOP", 0, 6)
    end
    bar:SetFrameStrata("HIGH")
    local baseLevel = (mf and mf.GetFrameLevel and mf:GetFrameLevel())
        or (smf.GetFrameLevel and smf:GetFrameLevel()) or 10
    bar:SetFrameLevel(math.max(baseLevel + 10, 40))
end

local function EnsureBlizzardMailHooks()
    if not mcMailFrameHooked and _G.MailFrame and type(_G.MailFrame.HookScript) == "function" then
        mcMailFrameHooked = true
        pcall(_G.MailFrame.HookScript, _G.MailFrame, "OnShow", function()
            NS:SuppressMastercraftMailPopup(true, true)
        end)
        if _G.InboxFrame and type(_G.InboxFrame.HookScript) == "function" then
            pcall(_G.InboxFrame.HookScript, _G.InboxFrame, "OnShow", function()
                NS:SuppressMastercraftMailPopup(#mcCachedFrames == 0, false)
            end)
        end
        if _G.MailFrameTab2 and type(_G.MailFrameTab2.HookScript) == "function" then
            pcall(_G.MailFrameTab2.HookScript, _G.MailFrameTab2, "OnClick", function()
                NS:SuppressMastercraftMailPopup(true, true)
            end)
        end
        if type(hooksecurefunc) == "function" and type(_G.MailFrameTab_OnClick) == "function" then
            pcall(hooksecurefunc, "MailFrameTab_OnClick", function(_, tabID)
                if tonumber(tabID) == 2 or (_G.SendMailFrame and _G.SendMailFrame:IsShown()) then
                    NS:SuppressMastercraftMailPopup(true, true)
                end
            end)
        end
    end
    local smf = _G.SendMailFrame
    if not mailBarHooked and smf and type(smf.HookScript) == "function" then
        mailBarHooked = true
        pcall(smf.HookScript, smf, "OnShow", function()
            if _G.WOWEngineMailActionBar then
                AnchorMailActionBar(_G.WOWEngineMailActionBar)
                RefreshMcSuppressButtonLabel()
                _G.WOWEngineMailActionBar:Show()
            end
            NS:SuppressMastercraftMailPopup(true, true)
        end)
        pcall(smf.HookScript, smf, "OnHide", function()
            if _G.WOWEngineMailActionBar then
                _G.WOWEngineMailActionBar:Hide()
            end
        end)
    end
end

local function EnsureMailButtons()
    local smf = _G.SendMailFrame
    if not smf then return end

    local bar = _G.WOWEngineMailActionBar
    if not bar then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        bar = CreateFrame("Frame", "WOWEngineMailActionBar", smf, template)
        bar:SetSize(284, 56)
        bar:SetClampedToScreen(true)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(bar, { kind = "hud" })
        elseif bar.SetBackdrop then
            pcall(function()
                bar:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 12,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 },
                })
                bar:SetBackdropColor(0.04, 0.09, 0.19, 0.96)
                bar:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        else
            local bg = bar:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(bar)
            if bg.SetColorTexture then
                bg:SetColorTexture(0.04, 0.09, 0.19, 0.96)
            else
                bg:SetTexture("Interface\\Buttons\\WHITE8x8")
                bg:SetVertexColor(0.04, 0.09, 0.19, 0.96)
            end
        end
    else
        bar:SetSize(284, 56)
        if bar:GetParent() ~= smf then
            bar:SetParent(smf)
        end
    end

    AnchorMailActionBar(bar)

    -- Row 1: Core WOWEngine Mail Controls ("Stage Shipment", "< Next Alt >", "Setup")
    local btn = _G.WOWEngineMailButton
    if not btn then
        btn = CreateFrame("Button", "WOWEngineMailButton", bar, "UIPanelButtonTemplate")
        btn:SetText("Stage Shipment")
        btn:SetScript("OnClick", function()
            local ok, err = pcall(function()
                NS.MailRouter:StageNextBatch(nil)
            end)
            if not ok then
                NS:Print("|cffff4444Stage Shipment error:|r " .. tostring(err))
            end
        end)
    elseif btn:GetParent() ~= bar then
        btn:SetParent(bar)
    end
    btn:SetSize(104, 22)
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", bar, "TOPLEFT", 6, -5)

    local prevAltBtn = _G.WOWEngineMailPrevAltButton
    if not prevAltBtn then
        prevAltBtn = CreateFrame("Button", "WOWEngineMailPrevAltButton", bar, "UIPanelButtonTemplate")
        prevAltBtn:SetText("<")
        prevAltBtn:SetScript("OnClick", function()
            local ok, err = pcall(function()
                if NS.MailRouter.CyclePrevTarget then
                    NS.MailRouter:CyclePrevTarget()
                else
                    NS.MailRouter:CycleNextTarget()
                end
            end)
            if not ok then
                NS:Print("|cffff4444Prev Alt error:|r " .. tostring(err))
            end
        end)
    elseif prevAltBtn:GetParent() ~= bar then
        prevAltBtn:SetParent(bar)
    end
    prevAltBtn:SetSize(20, 22)
    prevAltBtn:ClearAllPoints()
    prevAltBtn:SetPoint("LEFT", btn, "RIGHT", 4, 0)

    local nextBtn = _G.WOWEngineMailNextAltButton
    if not nextBtn then
        nextBtn = CreateFrame("Button", "WOWEngineMailNextAltButton", bar, "UIPanelButtonTemplate")
        nextBtn:SetText("Next Alt")
        nextBtn:SetScript("OnClick", function()
            local ok, err = pcall(function()
                NS.MailRouter:CycleNextTarget()
            end)
            if not ok then
                NS:Print("|cffff4444Next Alt error:|r " .. tostring(err))
            end
        end)
    elseif nextBtn:GetParent() ~= bar then
        nextBtn:SetParent(bar)
    end
    nextBtn:SetSize(62, 22)
    nextBtn:ClearAllPoints()
    nextBtn:SetPoint("LEFT", prevAltBtn, "RIGHT", 2, 0)

    local nextAltArrowBtn = _G.WOWEngineMailNextAltArrowButton
    if not nextAltArrowBtn then
        nextAltArrowBtn = CreateFrame("Button", "WOWEngineMailNextAltArrowButton", bar, "UIPanelButtonTemplate")
        nextAltArrowBtn:SetText(">")
        nextAltArrowBtn:SetScript("OnClick", function()
            local ok, err = pcall(function()
                NS.MailRouter:CycleNextTarget()
            end)
            if not ok then
                NS:Print("|cffff4444Next Alt error:|r " .. tostring(err))
            end
        end)
    elseif nextAltArrowBtn:GetParent() ~= bar then
        nextAltArrowBtn:SetParent(bar)
    end
    nextAltArrowBtn:SetSize(20, 22)
    nextAltArrowBtn:ClearAllPoints()
    nextAltArrowBtn:SetPoint("LEFT", nextBtn, "RIGHT", 2, 0)

    local setupBtn = _G.WOWEngineMailSetupButton
    if not setupBtn then
        setupBtn = CreateFrame("Button", "WOWEngineMailSetupButton", bar, "UIPanelButtonTemplate")
        setupBtn:SetText("Setup")
        setupBtn:SetScript("OnClick", function()
            SafeOpenOnboarding("show", 4)
        end)
    elseif setupBtn:GetParent() ~= bar then
        setupBtn:SetParent(bar)
    end
    setupBtn:SetSize(54, 22)
    setupBtn:ClearAllPoints()
    setupBtn:SetPoint("LEFT", nextAltArrowBtn, "RIGHT", 4, 0)

    -- Row 2: On-demand Mastercraft Mail toggle + Auto-Hide toggle
    local mcMailBtn = _G.WOWEngineMailMastercraftButton
    if not mcMailBtn then
        mcMailBtn = CreateFrame("Button", "WOWEngineMailMastercraftButton", bar, "UIPanelButtonTemplate")
        mcMailBtn:SetText("Mastercraft Mail")
        mcMailBtn:SetScript("OnClick", function()
            pcall(function() NS:ToggleMastercraftMailPopup() end)
        end)
        mcMailBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Mastercraft Mail", 1.0, 0.85, 0.1)
            GameTooltip:AddLine("Show or hide Mastercraft's 'Send materials to an alt' window on demand (bypasses auto-hide for this open session).", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        mcMailBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    elseif mcMailBtn:GetParent() ~= bar then
        mcMailBtn:SetParent(bar)
    end
    mcMailBtn:SetSize(134, 20)
    mcMailBtn:ClearAllPoints()
    mcMailBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 6, 5)

    local mcSuppressBtn = _G.WOWEngineMailMcSuppressButton
    if not mcSuppressBtn then
        mcSuppressBtn = CreateFrame("Button", "WOWEngineMailMcSuppressButton", bar, "UIPanelButtonTemplate")
        mcSuppressBtn:SetScript("OnClick", function()
            NS:ApplyMastercraftSuppression(not IsMastercraftSuppressEnabled())
            NS:Print("Mastercraft mail auto-popup suppression: " .. (IsMastercraftSuppressEnabled() and "|cff00ff00ON|r" or "|cffff9900OFF|r"))
        end)
        mcSuppressBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Mastercraft Auto-Hide", 1.0, 0.85, 0.1)
            GameTooltip:AddLine("Toggle whether Mastercraft's 'Send materials to an alt' popup is suppressed automatically when opening the mailbox.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        mcSuppressBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    elseif mcSuppressBtn:GetParent() ~= bar then
        mcSuppressBtn:SetParent(bar)
    end
    mcSuppressBtn:SetSize(134, 20)
    mcSuppressBtn:ClearAllPoints()
    mcSuppressBtn:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -6, 5)
    RefreshMcSuppressButtonLabel()

    EnsureBlizzardMailHooks()

    if smf:IsShown() then
        bar:Show()
    else
        bar:Hide()
    end
end

local btnHook = CreateFrame("Frame")
pcall(btnHook.RegisterEvent, btnHook, "ADDON_LOADED")
pcall(btnHook.RegisterEvent, btnHook, "MAIL_SHOW")
pcall(btnHook.RegisterEvent, btnHook, "MAIL_INBOX_UPDATE")
pcall(btnHook.RegisterEvent, btnHook, "MAIL_SEND_INFO_UPDATE")
pcall(btnHook.RegisterEvent, btnHook, "MAIL_SEND_SUCCESS")
pcall(btnHook.RegisterEvent, btnHook, "MAIL_CLOSED")
pcall(btnHook.RegisterEvent, btnHook, "BAG_UPDATE")
pcall(btnHook.RegisterEvent, btnHook, "BAG_UPDATE_DELAYED")
pcall(btnHook.RegisterEvent, btnHook, "PLAYER_ENTERING_WORLD")
btnHook:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            RefreshMcSuppressButtonLabel()
            pcall(EnsureBlizzardMailHooks)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        SetManualOverrideShown(false)
        pcall(EnsureBlizzardMailHooks)
        RefreshMcSuppressButtonLabel()
        if IsMastercraftSuppressEnabled() then
            pcall(HookAndSuppressMastercraftMailFrame, true)
        end
    elseif event == "MAIL_CLOSED" then
        SetManualOverrideShown(false)
        if _G.WOWEngineMailActionBar then
            _G.WOWEngineMailActionBar:Hide()
        end
    elseif event == "BAG_UPDATE" or event == "BAG_UPDATE_DELAYED" then
        if IsMastercraftSuppressEnabled() and not IsManualOverrideShown() and _G.MailFrame and _G.MailFrame:IsShown() then
            local now = (GetTime and GetTime()) or 0
            local needRescan = (#mcCachedFrames == 0) or ((now - mcLastBagRescanTime) >= 0.20)
            if needRescan then mcLastBagRescanTime = now end
            NS:SuppressMastercraftMailPopup(needRescan, false)
        end
    elseif event == "MAIL_SEND_INFO_UPDATE" then
        if _G.MailFrame and _G.MailFrame:IsShown() then
            NS:SuppressMastercraftMailPopup(true, true)
        end
    elseif event == "MAIL_INBOX_UPDATE" or event == "MAIL_SEND_SUCCESS" then
        if _G.MailFrame and _G.MailFrame:IsShown() then
            NS:SuppressMastercraftMailPopup(true, false)
        end
    elseif event == "MAIL_SHOW" then
        SetManualOverrideShown(false)
        pcall(EnsureBlizzardMailHooks)
        pcall(EnsureMailButtons)
        NS:SuppressMastercraftMailPopup(true, false)
        -- Catch Mastercraft side panels created/shown lazily right after MAIL_SHOW
        if C_Timer and C_Timer.After then
            for _, delay in ipairs({ 0.05, 0.20, 0.50, 1.00 }) do
                C_Timer.After(delay, function()
                    if IsMastercraftSuppressEnabled() and _G.MailFrame and _G.MailFrame:IsShown() and not IsManualOverrideShown() then
                        pcall(HookAndSuppressMastercraftMailFrame, true)
                    end
                end)
            end
        end
    end
end)

-- Native WoW Forever / Mainline 12.x Minimap Addon Compartment callback
function _G.WOWEngine_OnAddonCompartmentClick(addon, buttonName)
    if buttonName == "RightButton" then
        if NS.MailRouter.isMailboxOpen or (MailFrame and MailFrame:IsShown()) then
            NS.MailRouter:StageNextBatch(nil)
        elseif NS.BankSorter.isBankOpen or (BankFrame and BankFrame:IsShown()) then
            NS.BankSorter:RunSort("bank")
        else
            NS.BankSorter:RunSort("bags")
        end
    else
        SafeOpenOnboarding("toggle")
    end
end

-- ============================================================
-- MATRICES MENU HUB (Blizzard Blue & Gold — Zero Overlap)
-- ============================================================

local function FitHubBtnText(btn, label)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    fs:SetJustifyH("CENTER")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

function NS:OpenMatricesHub()
    local f = _G.WOWEngineMatricesHubFrame
    if not f then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", "WOWEngineMatricesHubFrame", UIParent, template)
        f:SetSize(486, 568)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("DIALOG")
        f:SetFrameLevel(132)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

        if f.SetBackdrop then
            pcall(function()
                f:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                f:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
                f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineMatricesHubFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(44)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Matrices & Trackers Hub|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        sub:SetText("Open any Phase-style bar-graph matrix or account wealth popup (|cffffd100/he matrices|r).")

        local entries = {
            {
                title = "Master Profession Completionism Matrix (All 4 Sources)",
                desc  = "Vendors + Trainers + Quests + Drops completionism by profession & roster.",
                btn   = "Open Master",
                fn    = function()
                    if NS.ProfessionMatrices and NS.ProfessionMatrices.OpenMasterMatrix then
                        NS.ProfessionMatrices:OpenMasterMatrix()
                    end
                end,
            },
            {
                title = "Vendor Unlearned Recipe Matrix (Zone by Character)",
                desc  = "Bar-graph progress by zone & character with proximity vendor sightings.",
                btn   = "Open Vendors",
                fn    = function()
                    if NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                        NS.VendorRecipeAlert:OpenRecipeMatrix()
                    end
                end,
            },
            {
                title = "Trainer & Quest Recipe Matrix",
                desc  = "Faction-separated trainers, Cooking/First Aid quests & WoW Forever quests.",
                btn   = "Open Tr/Qst",
                fn    = function()
                    if NS.ProfessionMatrices and NS.ProfessionMatrices.OpenTrainerQuestMatrix then
                        NS.ProfessionMatrices:OpenTrainerQuestMatrix()
                    end
                end,
            },
            {
                title = "Reputation Recipe Matrix (Factions & Merchant's Favor)",
                desc  = "Durotar Supply/ACA, Guardians of Hyjal, Thorium, Nightclaw & Timbermaw.",
                btn   = "Open Rep",
                fn    = function()
                    if NS.ProfessionMatrices and NS.ProfessionMatrices.OpenReputationMatrix then
                        NS.ProfessionMatrices:OpenReputationMatrix()
                    end
                end,
            },
            {
                title = "Bag Upgrade Priority Matrix",
                desc  = "Equipped bag slots & capacity bar graphs ranked by upgrade priority.",
                btn   = "Open Bags",
                fn    = function()
                    if NS.BagRouter and NS.BagRouter.OpenBagPriorityMatrix then
                        NS.BagRouter:OpenBagPriorityMatrix()
                    end
                end,
            },
            {
                title = "Waves & Phases Progress Matrix",
                desc  = "P1-P4 leveling, profession, and wave-gate progression across alts.",
                btn   = "Open Phases",
                fn    = function()
                    if NS.WaveTracker and NS.WaveTracker.ShowUI then
                        NS.WaveTracker:ShowUI("matrix")
                    end
                end,
            },
            {
                title = "Performance Matrix & Running Graph (XP / Gold / Quests / AFK)",
                desc  = "Account & per-char XP/hr, 4-source Gold/hr, Quests/hr, Idle % & HUD counters.",
                btn   = "Open Perf",
                fn    = function()
                    if NS.PerformanceTracker and NS.PerformanceTracker.OpenPerformanceMatrix then
                        NS.PerformanceTracker:OpenPerformanceMatrix()
                    end
                end,
            },
            {
                title = "Account Wealth Ledger (Pop-Up Window)",
                desc  = "Standalone cross-character gold ledger with share bars & filters.",
                btn   = "Open Ledger",
                fn    = function()
                    if NS.BankSorter and NS.BankSorter.ShowGoldLedgerWindow then
                        NS.BankSorter:ShowGoldLedgerWindow()
                    end
                end,
            },
        }

        local hubSubPanels = {}
        for idx, item in ipairs(entries) do
            local card = CreateFrame("Frame", nil, f, template)
            card:SetPoint("TOPLEFT", 14, -56 - (idx - 1) * 58)
            card:SetPoint("TOPRIGHT", -14, -56 - (idx - 1) * 58)
            card:SetHeight(52)
            table.insert(hubSubPanels, card)
            if card.SetBackdrop then
                pcall(function()
                    card:SetBackdrop({
                        bgFile = "Interface\\Buttons\\WHITE8x8",
                        edgeFile = "Interface\\Buttons\\WHITE8x8",
                        edgeSize = 1,
                        insets = { left = 1, right = 1, top = 1, bottom = 1 },
                    })
                    card:SetBackdropColor(0.03, 0.08, 0.16, 0.92)
                    card:SetBackdropBorderColor(0.35, 0.65, 0.95, 0.55)
                end)
            end

            local openBtn = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
            openBtn:SetSize(108, 24)
            openBtn:SetPoint("RIGHT", card, "RIGHT", -10, 0)
            FitHubBtnText(openBtn, item.btn)
            openBtn:SetScript("OnClick", function()
                f:Hide()
                local ok, err = pcall(item.fn)
                if not ok then
                    if NS.RecordError then NS:RecordError("MatricesHub", err) end
                    NS:Print("|cffff4444Matrix open error:|r " .. tostring(err))
                end
            end)

            local cTitle = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            cTitle:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -9)
            cTitle:SetPoint("RIGHT", openBtn, "LEFT", -10, 0)
            cTitle:SetJustifyH("LEFT")
            if cTitle.SetWordWrap then cTitle:SetWordWrap(false) end
            cTitle:SetText("|cffffd100" .. item.title .. "|r")

            local cDesc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cDesc:SetPoint("TOPLEFT", cTitle, "BOTTOMLEFT", 0, -4)
            cDesc:SetPoint("RIGHT", openBtn, "LEFT", -10, 0)
            cDesc:SetJustifyH("LEFT")
            if cDesc.SetWordWrap then cDesc:SetWordWrap(false) end
            cDesc:SetText("|cffbbbbbb" .. item.desc .. "|r")
        end

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(80, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitHubBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local hubThemeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            hubThemeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 122 })
            if hubThemeBtn then
                hubThemeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        local footNote = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        footNote:SetPoint("BOTTOMLEFT", 16, 17)
        footNote:SetPoint("RIGHT", hubThemeBtn or closeFoot, "LEFT", -8, 0)
        footNote:SetJustifyH("LEFT")
        if footNote.SetWordWrap then footNote:SetWordWrap(false) end
        footNote:SetText("Visual guidance • 100% TOS Compliant")

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 44,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                subPanels = hubSubPanels,
            })
        end
    end

    f:Show()
    f:Raise()
end

function NS:ToggleMatricesHub()
    local f = _G.WOWEngineMatricesHubFrame
    if f and f.IsShown and f:IsShown() then
        f:Hide()
    else
        NS:OpenMatricesHub()
    end
end

-- Blizzard Blue & Gold Right-Click Quick Actions Menu for Minimap Button
local function ToggleMinimapQuickMenu(anchorBtn)
    local menu = _G.WOWEngineMinimapMenu
    if menu and menu:IsShown() then
        menu:Hide()
        return
    end

    if not menu then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        menu = CreateFrame("Frame", "WOWEngineMinimapMenu", UIParent, template)
        menu:SetSize(208, 420)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetFrameLevel(160)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(menu, { kind = "hud" })
        elseif menu.SetBackdrop then
            pcall(function()
                menu:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 12,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                menu:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
                menu:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineMinimapMenu")
        end

        local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", 10, -8)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Quick Menu|r")

        local closeBtn = CreateFrame("Button", nil, menu, "UIPanelCloseButton")
        closeBtn:SetSize(20, 20)
        closeBtn:SetPoint("TOPRIGHT", -2, -2)
        closeBtn:SetScript("OnClick", function() menu:Hide() end)

        local actions = {
            { label = "Plan Builder",           fn = function() if NS.PlanBuilder and NS.PlanBuilder.Show then NS.PlanBuilder:Show() end end },
            { label = "Open Setup Wizard",      fn = function() SafeOpenOnboarding("show", 1) end },
            { label = "AddOn Options",          fn = function() if NS.SettingsPanel and NS.SettingsPanel.Open then NS.SettingsPanel:Open() end end },
            { label = "Alerts / Mutes",         fn = function() if NS.Mutes and NS.Mutes.OpenMutedManager then NS.Mutes:OpenMutedManager() end end },
            { label = "Switch UI Theme",        fn = function() if NS.Theme and NS.Theme.Toggle then NS.Theme:Toggle(true) end end },
            { label = "Questie & Wave Sync",    fn = function() if NS.WaveTracker and NS.WaveTracker.ShowUI then NS.WaveTracker:ShowUI() end end },
            { label = "Matrices Hub",           fn = function() if NS.ToggleMatricesHub then NS:ToggleMatricesHub() end end },
            { label = "Master Prof Matrix",     fn = function()
                if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleMasterMatrix then
                    NS.ProfessionMatrices:ToggleMasterMatrix()
                end
            end },
            { label = "Vendor Recipe Matrix",   fn = function()
                if NS.VendorRecipeAlert and NS.VendorRecipeAlert.ToggleRecipeMatrix then
                    NS.VendorRecipeAlert:ToggleRecipeMatrix()
                elseif NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                    NS.VendorRecipeAlert:OpenRecipeMatrix()
                end
            end },
            { label = "Trainer & Quest Matrix", fn = function()
                if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleTrainerQuestMatrix then
                    NS.ProfessionMatrices:ToggleTrainerQuestMatrix()
                end
            end },
            { label = "Reputation Matrix",      fn = function()
                if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleReputationMatrix then
                    NS.ProfessionMatrices:ToggleReputationMatrix()
                end
            end },
            { label = "Performance Matrix",     fn = function()
                if NS.PerformanceTracker and NS.PerformanceTracker.TogglePerformanceMatrix then
                    NS.PerformanceTracker:TogglePerformanceMatrix()
                end
            end },
            { label = "Performance Graph",      fn = function()
                if NS.PerformanceTracker and NS.PerformanceTracker.ToggleGraphPopup then
                    NS.PerformanceTracker:ToggleGraphPopup("gold")
                end
            end },
            { label = "HUD Overlay Counters",   fn = function()
                if NS.PerformanceTracker and NS.PerformanceTracker.OpenHUDManager then
                    NS.PerformanceTracker:OpenHUDManager()
                end
            end },
            { label = "Map Pins & Range",       fn = function()
                if NS.MapPins and NS.MapPins.ToggleControlWindow then
                    NS.MapPins:ToggleControlWindow()
                end
            end },
            { label = "Bag Upgrade Priority",   fn = function()
                if NS.BagRouter and NS.BagRouter.ToggleBagPriorityMatrix then
                    NS.BagRouter:ToggleBagPriorityMatrix()
                elseif NS.BagRouter and NS.BagRouter.OpenBagPriorityMatrix then
                    NS.BagRouter:OpenBagPriorityMatrix()
                end
            end },
            { label = "Wealth Ledger",          fn = function()
                if NS.BankSorter and NS.BankSorter.ToggleGoldLedgerWindow then
                    NS.BankSorter:ToggleGoldLedgerWindow()
                elseif NS.BankSorter and NS.BankSorter.ShowGoldLedgerWindow then
                    NS.BankSorter:ShowGoldLedgerWindow()
                end
            end },
            { label = "Wave Setup Wizard",      fn = function() if NS.WaveTracker and NS.WaveTracker.OpenWaveWizard then NS.WaveTracker:OpenWaveWizard() end end },
            { label = "Stat Caps & Targets",    fn = function() if NS.StatCapsUI and NS.StatCapsUI.Toggle then NS.StatCapsUI:Toggle() end end },
            { label = "Manage Wave Alts",       fn = function() if NS.WaveTracker and NS.WaveTracker.OpenManageAltsPopup then NS.WaveTracker:OpenManageAltsPopup() end end },
            { label = "Stage Mail / Sort Bags", fn = function()
                if (NS.MailRouter and NS.MailRouter.isMailboxOpen) or (MailFrame and MailFrame:IsShown()) then
                    if NS.MailRouter and NS.MailRouter.StageNextBatch then NS.MailRouter:StageNextBatch(nil) end
                elseif (NS.BankSorter and NS.BankSorter.isBankOpen) or (BankFrame and BankFrame:IsShown()) then
                    if NS.BankSorter and NS.BankSorter.RunSort then NS.BankSorter:RunSort("bank") end
                elseif NS.BankSorter and NS.BankSorter.RunSort then
                    NS.BankSorter:RunSort("bags")
                end
            end },
            { label = "Stage AH / DE BoEs",     fn = function()
                if NS.MailRouter and NS.MailRouter.StageBoEsOnly then NS.MailRouter:StageBoEsOnly() end
            end },
            { label = "Toggle Questie Heading", fn = function()
                if SlashCmdList and type(SlashCmdList["WOWENGINEHELP"]) == "function" then
                    SlashCmdList["WOWENGINEHELP"]("dock")
                end
            end },
            { label = "Copy Bug Report",        fn = function() if NS.BugReporter and NS.BugReporter.Show then NS.BugReporter:Show() end end },
            { label = "Lock / Unlock Minimap",  fn = function()
                NS:EnsureDB()
                WOWEngineDB.minimapLock = not WOWEngineDB.minimapLock
                NS:Print("Minimap button " .. (WOWEngineDB.minimapLock and "|cffffd100Locked|r." or "|cff00ff00Unlocked|r (drag to move)."))
            end },
            { label = "Hide Minimap Button",    fn = function()
                if SlashCmdList and type(SlashCmdList["WOWENGINEHELP"]) == "function" then
                    SlashCmdList["WOWENGINEHELP"]("minimap")
                end
            end },
        }

        menu:SetSize(208, 28 + (#actions * 24) + 10)
        for idx, act in ipairs(actions) do
            local b = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
            b:SetSize(188, 22)
            b:SetPoint("TOPLEFT", 10, -28 - (idx - 1) * 24)
            FitHubBtnText(b, act.label)
            b:SetScript("OnClick", function()
                menu:Hide()
                local ok, err = pcall(act.fn)
                if not ok then
                    if NS.RecordError then NS:RecordError("MinimapMenu", err) end
                    NS:Print("|cffff4444Quick Menu error:|r " .. tostring(err))
                end
            end)
        end
    end

    menu:ClearAllPoints()
    if anchorBtn then
        menu:SetPoint("TOPRIGHT", anchorBtn, "BOTTOMLEFT", 0, -2)
    else
        menu:SetPoint("CENTER", UIParent, "CENTER")
    end
    menu:Show()
    menu:Raise()
end

-- Draggable Minimap Button (Left-Click: Setup, Shift+Left-Click: Wave Sync, Right-Click: Quick Menu)
function NS:InitMinimapButton()
    if not Minimap then return end
    local mm = _G.WOWEngineMinimapButton
    if not mm then
        mm = CreateFrame("Button", "WOWEngineMinimapButton", Minimap)
        mm:SetSize(32, 32)
        mm:SetFrameStrata("HIGH")
        mm:SetFrameLevel(20)
        mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

        local bg = mm:CreateTexture(nil, "BACKGROUND")
        bg:SetSize(22, 22)
        bg:SetTexture(133633)
        bg:SetPoint("CENTER", 0, 0)
        if bg.SetMask then
            bg:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        end

        local border = mm:CreateTexture(nil, "OVERLAY")
        border:SetSize(54, 54)
        border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        border:SetPoint("TOPLEFT", 0, 0)

        local function UpdatePosition()
            local angle = math.rad((WOWEngineDB and WOWEngineDB.minimapAngle) or 215)
            local w = Minimap:GetWidth() or 140
            local radius = (w / 2) + 8
            local x = math.cos(angle) * radius
            local y = math.sin(angle) * radius
            mm:ClearAllPoints()
            mm:SetPoint("CENTER", Minimap, "CENTER", x, y)
        end

        mm.UpdatePosition = UpdatePosition
        mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        mm:RegisterForDrag("LeftButton")

        mm:SetScript("OnDragStart", function(self)
            if WOWEngineDB and WOWEngineDB.minimapLock then return end
            self:SetScript("OnUpdate", function()
                local mx, my = Minimap:GetCenter()
                local cx, cy = GetCursorPosition()
                local scale = Minimap:GetEffectiveScale()
                cx, cy = cx / scale, cy / scale
                WOWEngineDB.minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
                UpdatePosition()
            end)
        end)
        mm:SetScript("OnDragStop", function(self)
            self:SetScript("OnUpdate", nil)
        end)

        mm:SetScript("OnClick", function(self, button)
            if button == "LeftButton" then
                if IsShiftKeyDown and IsShiftKeyDown() then
                    if NS.WaveTracker and NS.WaveTracker.ShowUI then
                        NS.WaveTracker:ShowUI()
                    end
                else
                    SafeOpenOnboarding("toggle")
                end
            elseif button == "RightButton" then
                ToggleMinimapQuickMenu(self)
            end
        end)

        mm:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            local verTag = (NS and type(NS.FormatVersionTag) == "function") and NS:FormatVersionTag() or tostring(NS.Version or "dev")
            GameTooltip:AddLine("|cff00aeffWOWEngine " .. verTag .. "|r (IllusoryBias)")
            GameTooltip:AddLine("|cffffffffLeft-Click:|r Open Setup & Onboarding Wizard", 0.85, 0.85, 0.85)
            GameTooltip:AddLine("|cffffffffShift + Left-Click:|r Open Questie & Wave Sync", 0.85, 0.85, 0.85)
            GameTooltip:AddLine("|cffffffffRight-Click:|r Open Quick Actions & Toggles Menu", 0.85, 0.85, 0.85)
            GameTooltip:AddLine("|cffffffffDrag:|r Reposition around Minimap" .. ((WOWEngineDB and WOWEngineDB.minimapLock) and " (Locked)" or ""), 0.65, 0.65, 0.65)
            GameTooltip:Show()
        end)
        mm:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end

    mm.UpdatePosition()
    if WOWEngineDB and WOWEngineDB.minimapHide then
        mm:Hide()
    else
        mm:Show()
    end
end
