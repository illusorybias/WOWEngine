local addonName, NS = ...
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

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
    NS:Print("|cffffd100/he stats|r / |cffffd100/he fullbis|r - Toggle Stat Caps (Top-3 Easiest BiS) or Full Bracket BiS pop-out")
    NS:Print("|cffffd100/he dungeon|r [toggle|on|off|reset|min] (also |cffffd100/he dungeonbis|r, |cffffd100/he bispopup|r) - Dungeon BiS Boss & Attempts Tracker popup")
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
    NS:Print("|cffffd100/he matrices|r (or |cffffd100/he spreadsheets|r) - Open Spreadsheets & Graphic Matrices (Professions, Economy & Progression)")
    NS:Print("|cffffd100/he recipes|r [matrix] - Inspect bag recipes by learnable status or open Zone-by-Character Recipe Matrix")
    NS:Print("|cffffd100/he recipematrix|r - Open Zone-by-Character Unlearned Vendor Recipe Matrix")
    NS:Print("|cffffd100/he tqmatrix|r - Open Trainer & Quest Recipe Matrix (trainers, Cooking/First Aid & spec quests)")
    NS:Print("|cffffd100/he repmatrix|r [prof] - Open Reputation Recipe Matrix (Merchant's Favor, Hyjal, Thorium, Nightclaw, etc.)")
    NS:Print("|cffffd100/he mastermatrix|r [prof] - Open Master Profession Completionism Matrix (Vendors + Trainers + Quests + Drops)")
    NS:Print("|cffffd100/he books|r [prof] - Open Profession Book & Manual Recipes Matrix")
    NS:Print("|cffffd100/he drops|r [prof] - Open World Drop Recipes & Books Matrix (all professions, search & learned filter)")
    NS:Print("|cffffd100/he camp|r [t1|t2|t3|missing|learned|prof] - Open Camp Features & Blueprints Matrix (41 Forever 1.60.1)")
    NS:Print("|cffffd100/he resale|r - Open Auctionator-Backed BoE Recipe Resale Matrix (est. profit, listed count & click-to-pin)")
    NS:Print("|cffffd100/he matsprofit|r - Open Per-Profession Reagents & Raw Mats Profit Matrix, Bank Valuation & Top Easy-Farm Roster")
    NS:Print("|cffffd100/he perf|r [hud|hudconfig|graph|deep|lock|xp|gold|quests|time] - Open Performance Matrix, Running Graph, or FPS-style HUD Counters")
    NS:Print("|cffffd100/he bagmatrix|r (or |cffffd100/he bagsources|r) - Open Bag Upgrade Priority Matrix or Verified Bag Sources Pop-Up")
    NS:Print("|cffffd100/he mcmail|r [show|on|off] - Toggle Mastercraft's 'Send materials to an alt' window or auto-hide setting")
    NS:Print("|cffffd100/hordeship bank|r / |cffffd100bags|r / |cffffd100gbank|r - Sort bank, bag, or multi-tab Guild Bank containers")
    NS:Print("|cffffd100/gbsort|r (or |cffffd100/gbs|r) [all|tab|stop|config|macro|preview] - Turbo Multi-Tab Guild Bank Sort & 1-Click Macro")
    NS:Print("|cffffd100/he gbank|r [sort|tab|preview|auto|stop|macro|sell] (also |cffffd100/he marksell|r <link|id|clear>) - Multi-Tab Guild Bank Sorter & 'To Sell' Rule")
    NS:Print("|cffffd100/he icons|r [query|on|off] - Search & Sort Icon Picker (attaches to Macro, Bank Tab, Guild Bank Tab & Gear Set pickers)")
    NS:Print("|cffffd100/he specialty|r [on|off|speed|relock] (also |cffffd100/he guard|r) - Specialty Profession & Speed Gear Tagger & Sell/DE Guard")
    NS:Print("|cffffd100/hordebank|r (or |cffffd100/he ledger|r) - Open standalone Account Wealth Ledger pop-up window")
    NS:Print("|cffffd100/he minimap|r - Toggle minimap button visibility")
    NS:Print("|cffffd100/he pins|r [world|minimap|vendors|trainers|range|scan|status] - Open Map Pins window or toggle pin visibility")
    NS:Print("|cffffd100/he diag|r - Print live WoW Forever, Altoholic & Mastercraft diagnostic check")
    NS:Print("|cffffd100/he version|r [on|off] - Show loaded TOC version or toggle login/reload chat status line")
    NS:Print("|cffffd100/he wave|r (or |cffffd100/he questie|r) - Open Wave Planner 2.0 (Groups x Waves x Phases Dashboard & Checklist)")
    NS:Print("|cffffd100/he gantt|r - Toggle Wave Project Plan & Gantt Chart (5 Waves x 19 Phases roll-up timeline)")
    NS:Print("|cffffd100/he waveplan|r - Open Simplified 3-Step Wave Plan Builder Wizard (presets & 4 toggles)")
    NS:Print("|cffffd100/he sleep|r [on|off|pin|status|debug] - Lv14+ Sleeping Bag Tracker & navigation (auto-hides when owned)")
    NS:Print("|cffffd100/he snuggies|r [toggle|on|off|ask|down|status|demo] - Open Snuggies Camp Invite & Horde/Alliance Leaderboard Hub")
    NS:Print("|cffffd100/he exclusions|r - Open Per-Character Custom Item Exclusions editor (also in Step 4)")
    NS:Print("|cffffd100/he fav|r <item> / |cffffd100/he unfav|r <item> / |cffffd100/he favs|r - Tag/list favorited recipe materials kept in Mail Sorter cascade")
    NS:Print("|cffffd100/he poles|r - Show account-wide Fishing Pole tracker (equipped/bagged, missing alerts & upgrade routing)")
    NS:Print("|cffffd100/he deps|r - Open 4-Addon Companion Status & copyable CurseForge links (Altoholic, Mastercraft, Questie, Auctionator)")
    NS:Print("|cffffd100/he scrolls|r - Configure Comprehension Scroll routing (chosen Mage or Bank Alt)")
    NS:Print("|cffffd100/he rep|r - Configure Per-Character BoE Reputation Generator item routing")
    NS:Print("|cffffd100/he trainer [prof|all|gates]|r - Show WoW Forever faction profession trainer coordinates")
    NS:Print("|cffffd100/he profgates|r [test|reset|on|off] - Check/preview ready Profession Gate Trainer Unlock alerts")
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
        elseif lower == "gbank" or lower == "guildbank" then
            if NS.GuildBankSorter and NS.GuildBankSorter.StartSort then
                NS.GuildBankSorter:StartSort("all")
            end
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
        elseif sub == "profit" or sub == "maxprofit" then
            if NS.BankSorter and NS.BankSorter.ShowGoldLedgerWindow then NS.BankSorter:ShowGoldLedgerWindow("profit") end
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
            NS:EnsureDB()
            NS.Roster:ScanAll(true)
            local rules = NS:GetActiveRules()
            NS:Print("=== Active Multi-Alt Mail Routes (Mode: " .. tostring(WOWEngineDB and WOWEngineDB.multiAltMode or "roundrobin") .. ") ===")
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
        elseif cmd == "exclusions" or cmd == "exclude" or cmd == "customexclusions" then
            if NS.Onboarding and NS.Onboarding.OpenCustomExclusionsPopup then
                NS.Onboarding:OpenCustomExclusionsPopup()
            end
        elseif cmd == "scrolls" or cmd == "comprehension" or cmd == "compscrolls" then
            if NS.Onboarding and NS.Onboarding.OpenComprehensionPopup then
                NS.Onboarding:OpenComprehensionPopup()
            end
        elseif cmd == "rep" or cmd == "reproute" or cmd == "repconfig" then
            if NS.Onboarding and NS.Onboarding.OpenRepConfigPopup then
                NS.Onboarding:OpenRepConfigPopup()
            end
        elseif cmd == "sleep" or cmd == "sleepingbag" or cmd == "sleepbag" then
            if NS.WaveTracker and NS.WaveTracker.HandleSleepingBagSlash then
                NS.WaveTracker:HandleSleepingBagSlash(rest)
            end
        elseif cmd == "snuggies" or cmd == "snug" then
            if NS.Snuggies and NS.Snuggies.HandleSlash then
                NS.Snuggies:HandleSlash(rest)
            elseif _G.Snuggies and _G.Snuggies.HandleSlash then
                _G.Snuggies:HandleSlash(rest)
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
        elseif cmd == "bis" or cmd == "fullbis" then
            if NS.StatCapsUI and NS.StatCapsUI.ToggleFullBracketBis then
                NS.StatCapsUI:ToggleFullBracketBis()
            elseif NS.StatCapsUI and NS.StatCapsUI.Toggle then
                NS.StatCapsUI:Toggle()
            end
        elseif cmd == "dungeon" or cmd == "dungeonbis" or cmd == "bispopup" then
            if NS.DungeonBisTracker and NS.DungeonBisTracker.HandleSlash then
                NS.DungeonBisTracker:HandleSlash(rest)
            end
        elseif cmd == "tutorial" or cmd == "walkthrough" then
            if NS.ShowGuide then NS:ShowGuide(1) end
        elseif cmd == "sense" or cmd == "track" or cmd == "foreversense" then
            local api = NS.ForeverSense or _G.ForeverSense
            if api and api.ToggleSettingsFrame then
                api:ToggleSettingsFrame()
            else
                NS:Print("|cffff9900ForeverSense module is currently disabled in the AddOn List.|r")
            end
        elseif cmd == "crest" or cmd == "shield" or cmd == "forevercrest" then
            local subArg = C.Trim(rest or "")
            local api = NS.ForeverCrest or _G.ForeverCrest
            if subArg ~= "" and SlashCmdList and type(SlashCmdList["FOREVERCREST"]) == "function" then
                SlashCmdList["FOREVERCREST"](subArg)
            elseif api and api.ToggleSettingsFrame then
                api:ToggleSettingsFrame()
            else
                NS:Print("|cffff9900ForeverCrest module is currently disabled in the AddOn List.|r")
            end
        elseif cmd == "nemesis" or cmd == "fn" or cmd == "forevernemesis"
            or cmd == "vengeance" or cmd == "vengance" or cmd == "fv"
            or cmd == "forevervengeance" or cmd == "forevervengance"
        then
            local subArg = C.Trim(rest or "")
            local api = NS.ForeverNemesis or _G.ForeverNemesis
            if subArg ~= "" and SlashCmdList and type(SlashCmdList["FOREVERNEMESIS"]) == "function" then
                SlashCmdList["FOREVERNEMESIS"](subArg)
            elseif api and api.HandleSlashCommand and subArg ~= "" then
                api:HandleSlashCommand(subArg)
            elseif api and api.ToggleMainUI then
                api:ToggleMainUI()
            else
                NS:Print("|cffff9900ForeverNemesis module is currently disabled in the AddOn List.|r")
            end
        elseif cmd == "guide" then
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "ref" or sub == "reference" or sub == "spec" or sub == "class" then
                if NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
                    pcall(function() NS.GuideReferenceUI:Toggle() end)
                end
            elseif NS.ShowGuide then
                NS:ShowGuide(1)
            elseif NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
                pcall(function() NS.GuideReferenceUI:Toggle() end)
            end
        elseif cmd == "ref" or cmd == "reference" then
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
        elseif cmd == "legacytest" or cmd == "legacytoast" then
            if NS.PointNagBanner and NS.PointNagBanner.RunLegacyTestCommand then
                NS.PointNagBanner:RunLegacyTestCommand()
            else
                NS:Print("|cffff9900PointNagBanner module is not loaded.|r")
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
        elseif cmd == "matrices" or cmd == "matrix" or cmd == "hub" or cmd == "spreadsheets" then
            local catArg = string.lower(C.Trim(rest or ""))
            if catArg == "all" or catArg == "overview" then
                if NS.OpenMatricesHub then NS:OpenMatricesHub("all") end
            elseif catArg == "prof" or catArg == "profs" or catArg == "professions" or catArg == "recipes" then
                if NS.OpenMatricesHub then NS:OpenMatricesHub("professions") end
            elseif catArg == "econ" or catArg == "economy" or catArg == "gold" or catArg == "bags" then
                if NS.OpenMatricesHub then NS:OpenMatricesHub("economy") end
            elseif catArg == "prog" or catArg == "progression" or catArg == "bis" or catArg == "waves" or catArg == "graphs" then
                if NS.OpenMatricesHub then NS:OpenMatricesHub("progression") end
            elseif NS.ToggleMatricesHub then
                NS:ToggleMatricesHub()
            elseif NS.OpenMatricesHub then
                NS:OpenMatricesHub()
            end
        elseif cmd == "bagmatrix" or cmd == "bagstatus" or cmd == "bagpriority" then
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "chat" or sub == "print" then
                if NS.BagRouter and NS.BagRouter.PrintBagStatus then NS.BagRouter:PrintBagStatus() end
            elseif sub == "sources" or sub == "source" then
                if NS.BagRouter and NS.BagRouter.OpenBagSourcesPopup then NS.BagRouter:OpenBagSourcesPopup() end
            elseif NS.BagRouter and NS.BagRouter.ToggleBagPriorityMatrix then
                NS.BagRouter:ToggleBagPriorityMatrix()
            elseif NS.BagRouter and NS.BagRouter.PrintBagStatus then
                NS.BagRouter:PrintBagStatus()
            end
        elseif cmd == "bagsources" or cmd == "bagsource" then
            if NS.BagRouter and NS.BagRouter.OpenBagSourcesPopup then
                NS.BagRouter:OpenBagSourcesPopup()
            end
        elseif cmd == "resale" or cmd == "boeresale" or cmd == "reciperesale" then
            if NS.ProfessionMatrices and NS.ProfessionMatrices.OpenBoEResaleMatrix then
                NS.ProfessionMatrices:OpenBoEResaleMatrix()
            else
                NS:Print("|cffff9900ProfessionMatrices module is not loaded.|r")
            end
        elseif cmd == "matsprofit" or cmd == "mats" or cmd == "farmprofit" or cmd == "bankvalue" or cmd == "bankprofit" then
            if NS.ProfessionMatrices and NS.ProfessionMatrices.OpenMatsProfitMatrix then
                NS.ProfessionMatrices:OpenMatsProfitMatrix(rest ~= "" and rest or nil)
            else
                NS:Print("|cffff9900ProfessionMatrices module is not loaded.|r")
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
        elseif cmd == "barker" or cmd == "foreverbarker" or cmd == "fb" or cmd == "crafters" then
            local fbApi = NS.ForeverBarker or _G.ForeverBarker
            if fbApi and type(fbApi.ToggleMainUI) == "function" then
                if type(SlashCmdList) == "table" and type(SlashCmdList["FOREVERBARKER"]) == "function" and rest ~= "" then
                    SlashCmdList["FOREVERBARKER"](rest)
                elseif rest == "stats" or rest == "top" or rest == "leaderboard" then
                    if type(fbApi.ToggleStatsUI) == "function" then fbApi:ToggleStatsUI() end
                elseif rest == "bark" or rest == "host" or rest == "toggle" then
                    if type(fbApi.ToggleBarking) == "function" then fbApi:ToggleBarking() end
                else
                    fbApi:ToggleMainUI()
                end
            else
                NS:Print("|cffff9900ForeverBarker Crafter Market module is currently disabled in the AddOn List.|r")
            end
        elseif cmd == "port" or cmd == "foreverport" or cmd == "fp" then
            local fpApi = NS.ForeverPort or _G.ForeverPort
            if fpApi and type(fpApi.ToggleMainUI) == "function" then
                if rest == "stats" or rest == "top" or rest == "leaderboard" then
                    if type(fpApi.ToggleStatsUI) == "function" then fpApi:ToggleStatsUI() end
                elseif rest == "host" then
                    if type(fpApi.ToggleHosting) == "function" then fpApi:ToggleHosting() end
                else
                    fpApi:ToggleMainUI()
                end
            else
                NS:Print("|cffff9900ForeverPort Inn Network module is currently disabled in the AddOn List.|r")
            end
        elseif cmd == "camp" or cmd == "camps" or cmd == "campfeatures" then
            if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleCampMatrix then
                NS.ProfessionMatrices:ToggleCampMatrix(rest ~= "" and rest or nil)
            elseif NS.ProfessionMatrices and NS.ProfessionMatrices.OpenCampMatrix then
                NS.ProfessionMatrices:OpenCampMatrix(rest ~= "" and rest or nil)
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
        elseif cmd == "books" or cmd == "book" or cmd == "bookmatrix" then
            if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleBookMatrix then
                NS.ProfessionMatrices:ToggleBookMatrix(C.Trim(rest))
            end
        elseif cmd == "drops" or cmd == "worlddrops" or cmd == "worlddrop" or cmd == "dropmatrix" then
            if NS.ProfessionMatrices and NS.ProfessionMatrices.ToggleWorldDropMatrix then
                NS.ProfessionMatrices:ToggleWorldDropMatrix(C.Trim(rest))
            end
        elseif cmd == "gold" or cmd == "ledger" or cmd == "wealth" then
            local sub = string.lower(C.Trim(rest or ""))
            if sub == "chat" or sub == "print" then
                if NS.BankSorter and NS.BankSorter.PrintGoldLedger then NS.BankSorter:PrintGoldLedger() end
            elseif sub == "profit" or sub == "maxprofit" then
                if NS.BankSorter and NS.BankSorter.ShowGoldLedgerWindow then NS.BankSorter:ShowGoldLedgerWindow("profit") end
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
        elseif cmd == "wave" or cmd == "waves" or cmd == "questie" or cmd == "checklist" then
            if NS.WaveTracker and NS.WaveTracker.ShowUI then
                NS.WaveTracker:ShowUI()
            end
        elseif cmd == "gantt" or cmd == "projectplan" or cmd == "wavegantt" then
            if NS.WaveGantt and NS.WaveGantt.Toggle then
                NS.WaveGantt:Toggle()
            else
                NS:Print("|cffff9900Wave Gantt Chart module is not loaded.|r")
            end
        elseif cmd == "waveplan" or cmd == "planwizard" or cmd == "wavewizard" or cmd == "wizard" then
            if NS.WavePlanner and NS.WavePlanner.OpenPlanWizard then
                NS.WavePlanner:OpenPlanWizard()
            elseif NS.WaveTracker and NS.WaveTracker.OpenWaveWizard then
                NS.WaveTracker:OpenWaveWizard()
            else
                NS:Print("|cffff9900Wave Plan Wizard module is not loaded.|r")
            end
        elseif cmd == "trainer" or cmd == "trainers" then
            if NS.WaveTracker and NS.WaveTracker.PrintTrainerLookup then
                NS.WaveTracker:PrintTrainerLookup(rest)
            end
        elseif cmd == "profgates" or cmd == "profgate" or cmd == "profalerts" or cmd == "profalert" or cmd == "trainergates" then
            if NS.WaveTracker and NS.WaveTracker.HandleProfGatesSlash then
                NS.WaveTracker:HandleProfGatesSlash(rest)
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
                    if type(NS.MapPins.SetWorldPinsEnabled) == "function" then
                        NS.MapPins:SetWorldPinsEnabled(not cfg.showWorldPins, true)
                    else
                        cfg.showWorldPins = not cfg.showWorldPins
                        cfg.userSetWorldPins = true
                        NS.MapPins:RefreshAllPins()
                    end
                    NS:Print("World Map Vendor & Trainer Pins: " .. (cfg.showWorldPins and "|cff00ff00Shown|r" or "|cffff9900Hidden|r"))
                elseif sub == "minimap" then
                    if type(NS.MapPins.SetMinimapPinsEnabled) == "function" then
                        NS.MapPins:SetMinimapPinsEnabled(not cfg.showMinimapPins, true)
                    else
                        cfg.showMinimapPins = not cfg.showMinimapPins
                        cfg.userSetMinimapPins = true
                        NS.MapPins:RefreshAllPins()
                    end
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
                    cfg.showVendors = true
                    cfg.showTrainers = true
                    if type(NS.MapPins.SetWorldPinsEnabled) == "function" then
                        NS.MapPins:SetWorldPinsEnabled(true, true)
                        NS.MapPins:SetMinimapPinsEnabled(true, true)
                    else
                        cfg.showWorldPins = true
                        cfg.showMinimapPins = true
                        cfg.userSetWorldPins = true
                        cfg.userSetMinimapPins = true
                        NS.MapPins:RefreshAllPins()
                    end
                    NS:Print("All World Map & Minimap Vendor/Trainer pins |cff00ff00Enabled|r.")
                elseif sub == "off" then
                    if type(NS.MapPins.SetWorldPinsEnabled) == "function" then
                        NS.MapPins:SetWorldPinsEnabled(false, true)
                        NS.MapPins:SetMinimapPinsEnabled(false, true)
                    else
                        cfg.showWorldPins = false
                        cfg.showMinimapPins = false
                        cfg.userSetWorldPins = true
                        cfg.userSetMinimapPins = true
                        NS.MapPins:RefreshAllPins()
                    end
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
        elseif cmd == "delcheck" or cmd == "questdel" then
            if NS.BagRouter and type(NS.BagRouter.RunCompletedQuestDelCheck) == "function" then
                NS.BagRouter:RunCompletedQuestDelCheck()
            else
                NS:Print("|cffff5555BagRouter completed-quest diagnostic unavailable.|r")
            end
        elseif cmd == "bankdebug" or cmd == "bankdiag" or cmd == "bagdebug" or cmd == "bagdiag" then
            if NS.BagRouter and type(NS.BagRouter.RunBankDebug) == "function" then
                NS.BagRouter:RunBankDebug()
            else
                NS:Print("|cffff5555BagRouter bank diagnostic unavailable.|r")
            end
        elseif cmd == "ahdebug" or cmd == "ahdiag" then
            if C and type(C.RunAHDebug) == "function" then
                C.RunAHDebug()
            else
                NS:Print("|cffff5555Compat AH diagnostic unavailable.|r")
            end
        elseif cmd == "deps" or cmd == "addons" or cmd == "companions" or cmd == "dependencies" then
            if NS.OpenCompanionDependenciesWindow then
                NS:OpenCompanionDependenciesWindow()
            end
        elseif cmd == "poles" or cmd == "fishingpoles" or cmd == "fishingpole" or cmd == "pole" then
            if NS.MailRouter and type(NS.MailRouter.PrintFishingPoleStatus) == "function" then
                NS.MailRouter:PrintFishingPoleStatus()
            else
                NS:Print("|cffff5555Fishing pole tracker unavailable.|r")
            end
        elseif cmd == "gbsort" or cmd == "gbs" then
            if NS.GuildBankSorter and type(NS.GuildBankSorter.HandleSortSlash) == "function" then
                NS.GuildBankSorter:HandleSortSlash(rest)
            elseif NS.GuildBankSorter and type(NS.GuildBankSorter.StartSort) == "function" then
                NS.GuildBankSorter:StartSort("all")
            else
                NS:Print("|cffff5555Guild Bank Sorter module unavailable.|r")
            end
        elseif cmd == "gbank" or cmd == "guildbank" then
            if NS.GuildBankSorter and type(NS.GuildBankSorter.HandleSlash) == "function" then
                NS.GuildBankSorter:HandleSlash(rest)
            else
                NS:Print("|cffff5555Guild Bank Sorter module unavailable.|r")
            end
        elseif cmd == "marksell" or cmd == "sellmark" or cmd == "tosell" then
            if NS.GuildBankSorter and type(NS.GuildBankSorter.HandleMarkSellSlash) == "function" then
                NS.GuildBankSorter:HandleMarkSellSlash(rest)
            else
                NS:Print("|cffff5555Guild Bank Sorter module unavailable.|r")
            end
        elseif cmd == "icons" or cmd == "iconpicker" or cmd == "iconsearch" then
            if NS.IconPickerSearch and type(NS.IconPickerSearch.HandleSlash) == "function" then
                NS.IconPickerSearch:HandleSlash(rest)
            else
                NS:Print("|cffff5555Icon Picker Search module unavailable.|r")
            end
        elseif cmd == "specialty" or cmd == "guard" or cmd == "profguard" or cmd == "gearguard" then
            if NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.HandleSlash) == "function" then
                NS.SpecialtyGearGuard:HandleSlash(rest)
            else
                NS:Print("|cffff5555Specialty Gear Guard module unavailable.|r")
            end
        elseif cmd == "fav" or cmd == "favorite" or cmd == "favmat" then
            if NS.MailRouter and type(NS.MailRouter.HandleFavoriteSlash) == "function" then
                NS.MailRouter:HandleFavoriteSlash("add", rest)
            end
        elseif cmd == "unfav" or cmd == "unfavorite" or cmd == "delfav" then
            if NS.MailRouter and type(NS.MailRouter.HandleFavoriteSlash) == "function" then
                NS.MailRouter:HandleFavoriteSlash("remove", rest)
            end
        elseif cmd == "favs" or cmd == "favorites" then
            if NS.MailRouter and type(NS.MailRouter.HandleFavoriteSlash) == "function" then
                NS.MailRouter:HandleFavoriteSlash("list", rest)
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
-- MASTERCRAFT "SEND MATERIALS TO AN ALT" SAFE SUPPRESSOR
-- ============================================================
-- Nil-safe, forbidden-safe, crash-safe & 100% Blizzard TOS compliant:
-- Keeps a non-recursive, crash-free architecture (ZERO EnumerateFrames,
-- ZERO deep UIParent tree walks inside MAIL_SHOW/OnShow/BAG_UPDATE).
-- Uses O(1) well-known global/addon lookups immediately, plus a single
-- debounced/cancellable C_Timer.After(0.15) pass on MAIL_SHOW,
-- MAIL_SEND_INFO_UPDATE, BAG_UPDATE_DELAYED (while MailFrame is shown),
-- and after StageNextBatch() that checks known Mastercraft globals and
-- shallow top-level/MailFrame side panels matching "Send materials to an alt",
-- caches the matched frame once, and guards OnShow with a per-frame mcHiding
-- flag + C_Timer.After(0) deferred hide.

local cachedMcMailFrame = nil
local cachedMcHolder = nil
local cachedMcConfirmedShown = false
local hookedMcFrames = {}
local mcHiding = {}
local manualOverrideShown = false
local suppressingGuard = false
local pendingMcTimerHandle = nil
local pendingMcTimerToken = 0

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

local function CancelPendingMcTimer()
    pendingMcTimerToken = pendingMcTimerToken + 1
    if pendingMcTimerHandle and type(pendingMcTimerHandle.Cancel) == "function" then
        pcall(pendingMcTimerHandle.Cancel, pendingMcTimerHandle)
    end
    pendingMcTimerHandle = nil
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

local EXCLUDED_MC_PREFIXES = {
    "WOWEngine", "MailFrame", "Inbox", "OpenMail", "Stationery",
    "StaticPopup", "DropDownList", "GameTooltip", "ItemRefTooltip",
    "ChatFrame", "ContainerFrame", "BagFrame", "BankFrame",
    "MerchantFrame", "AuctionFrame", "TradeSkillFrame", "CraftFrame",
    "SpellBookFrame", "ProfessionsFrame", "PlayerFrame", "TargetFrame", "Minimap",
}

local function SafeGetFrameName(obj)
    if type(obj) ~= "table" or SafeIsForbidden(obj) then return nil end
    local okFn, fn = pcall(function() return obj.GetName end)
    if not okFn or type(fn) ~= "function" then return nil end
    local ok, nm = pcall(fn, obj)
    if ok and type(nm) == "string" and nm ~= "" and not (C and C.IsSecret and C.IsSecret(nm)) then
        return nm
    end
    return nil
end

local function SafeIsUsableMcFrame(obj)
    if type(obj) ~= "table" or SafeIsForbidden(obj) then return false end
    if obj == _G.MailFrame or obj == _G.SendMailFrame or obj == _G.InboxFrame
        or obj == _G.OpenMailFrame or obj == _G.WOWEngineMailActionBar
        or obj == _G.UIParent or obj == _G.WorldFrame
        or obj == _G.GameTooltip or obj == _G.ItemRefTooltip then
        return false
    end
    local nm = SafeGetFrameName(obj)
    if nm then
        local low = string.lower(nm)
        local isMcNamed = (string.find(low, "mastercraft", 1, true) ~= nil) or (string.find(low, "craftonomics", 1, true) ~= nil)
        if not isMcNamed then
            if string.sub(nm, 1, 8) == "SendMail" then
                return false
            end
            for _, pref in ipairs(EXCLUDED_MC_PREFIXES) do
                if string.sub(nm, 1, #pref) == pref then
                    return false
                end
            end
        end
    end
    local ok, valid = pcall(function()
        return type(obj.Show) == "function" and type(obj.Hide) == "function"
    end)
    return ok and valid == true or false
end

local function SafeIsShown(obj)
    if not SafeIsUsableMcFrame(obj) then return false end
    local ok, shown = pcall(obj.IsShown, obj)
    return ok and shown == true or false
end

local function CleanMcText(raw)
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

local function TextMatchesMastercraftMail(raw, anchoredBesideMail)
    local low = CleanMcText(raw)
    if not low then return false end
    if string.find(low, "send materials to an alt", 1, true)
        or string.find(low, "send materials to alt", 1, true)
        or string.find(low, "materials to an alt", 1, true)
        or string.find(low, "send to alt", 1, true) then
        return true
    end
    local hasBrand = (string.find(low, "mastercraft", 1, true) ~= nil) or (string.find(low, "craftonomics", 1, true) ~= nil)
    if hasBrand and (string.find(low, "mail", 1, true) or string.find(low, "alt", 1, true)
        or string.find(low, "materials", 1, true) or string.find(low, "send", 1, true)) then
        return true
    end
    if anchoredBesideMail then
        if string.find(low, "send materials", 1, true) or hasBrand then
            return true
        end
    end
    return false
end

local function SafeRegionMatchesMastercraft(region, anchoredBesideMail)
    if type(region) ~= "table" or SafeIsForbidden(region) then return false end
    local okFn, fn = pcall(function() return region.GetText end)
    if not okFn or type(fn) ~= "function" then return false end
    local ok, txt = pcall(fn, region)
    if ok and type(txt) == "string" and txt ~= "" then
        return TextMatchesMastercraftMail(txt, anchoredBesideMail)
    end
    return false
end

local function IsAnchoredBesideMailFrame(frame)
    if type(frame) ~= "table" or SafeIsForbidden(frame) then return false end
    local okN, numPts = pcall(function()
        return frame.GetNumPoints and frame:GetNumPoints() or 0
    end)
    if not okN or type(numPts) ~= "number" or numPts <= 0 then return false end
    for i = 1, math.min(numPts, 4) do
        local okP, _, relTo = pcall(frame.GetPoint, frame, i)
        if okP and type(relTo) == "table" and not SafeIsForbidden(relTo) then
            if relTo == _G.MailFrame or relTo == _G.SendMailFrame or relTo == _G.InboxFrame then
                return true
            end
            local okPar, relPar = pcall(function() return relTo.GetParent and relTo:GetParent() or nil end)
            if okPar and type(relPar) == "table" and not SafeIsForbidden(relPar) then
                if relPar == _G.MailFrame or relPar == _G.SendMailFrame then
                    return true
                end
            end
        end
    end
    return false
end

-- Non-recursive shallow check of a single candidate frame's direct title fields and direct FontString regions
local function DirectFrameHasMcMailText(frame, anchoredBesideMail, maxRegions)
    if type(frame) ~= "table" or SafeIsForbidden(frame) then return false end
    for _, key in ipairs({ "TitleText", "title", "HeaderText", "headerText", "titletext", "Text", "text" }) do
        local okV, val = pcall(function() return frame[key] end)
        if okV and val then
            if type(val) == "string" and TextMatchesMastercraftMail(val, anchoredBesideMail) then
                return true
            elseif type(val) == "table" and SafeRegionMatchesMastercraft(val, anchoredBesideMail) then
                return true
            end
        end
    end
    local okTC, tc = pcall(function() return frame.TitleContainer end)
    if okTC and type(tc) == "table" and not SafeIsForbidden(tc) then
        local okTT, tt = pcall(function() return tc.TitleText end)
        if okTT and SafeRegionMatchesMastercraft(tt, anchoredBesideMail) then
            return true
        end
    end
    local okObj, aceObj = pcall(function() return frame.obj end)
    if okObj and type(aceObj) == "table" and not SafeIsForbidden(aceObj) then
        local okAT, at = pcall(function() return aceObj.titletext or aceObj.title end)
        if okAT and at then
            if type(at) == "string" and TextMatchesMastercraftMail(at, anchoredBesideMail) then
                return true
            elseif type(at) == "table" and SafeRegionMatchesMastercraft(at, anchoredBesideMail) then
                return true
            end
        end
    end
    local okR, regions = pcall(function()
        return frame.GetRegions and { frame:GetRegions() } or nil
    end)
    if okR and type(regions) == "table" then
        local cap = math.min(#regions, maxRegions or 20)
        for i = 1, cap do
            if SafeRegionMatchesMastercraft(regions[i], anchoredBesideMail) then
                return true
            end
        end
    end
    return false
end

local function ShallowFrameMatchesMastercraft(candidate, anchoredBesideMail)
    if not SafeIsUsableMcFrame(candidate) then return false end
    local nm = SafeGetFrameName(candidate)
    if nm then
        local low = string.lower(nm)
        if (string.find(low, "mastercraft", 1, true) or string.find(low, "craftonomics", 1, true))
            and (string.find(low, "mail", 1, true) or string.find(low, "alt", 1, true) or string.find(low, "send", 1, true)) then
            return true
        end
    end
    if DirectFrameHasMcMailText(candidate, anchoredBesideMail, 24) then
        return true
    end
    local okH, holder = pcall(function() return rawget(candidate, "mcFrameHolder") end)
    if okH and type(holder) == "table" and not SafeIsForbidden(holder) then
        if anchoredBesideMail or DirectFrameHasMcMailText(holder, true, 16) then
            return true
        end
    end
    -- Check at most 12 direct child header/title sub-frames (strictly 1 level; ZERO recursion)
    local okC, children = pcall(function()
        return candidate.GetChildren and { candidate:GetChildren() } or nil
    end)
    if okC and type(children) == "table" then
        local cap = math.min(#children, 12)
        for i = 1, cap do
            local sub = children[i]
            if type(sub) == "table" and not SafeIsForbidden(sub) then
                if DirectFrameHasMcMailText(sub, anchoredBesideMail, 12) then
                    return true
                end
            end
        end
    end
    return false
end

local function CacheResolvedMcFrame(candidate)
    if type(candidate) ~= "table" or SafeIsForbidden(candidate) then return nil, nil end
    local okH, holderRaw = pcall(function() return rawget(candidate, "mcFrameHolder") end)
    local holder = (okH and SafeIsUsableMcFrame(holderRaw)) and holderRaw or nil
    local frame = SafeIsUsableMcFrame(candidate) and candidate or holder
    if not frame then
        local okF, innerF = pcall(function() return rawget(candidate, "frame") end)
        if okF and SafeIsUsableMcFrame(innerF) then
            frame = innerF
        end
    end
    if not frame then return nil, nil end
    cachedMcMailFrame = frame
    cachedMcHolder = (holder and holder ~= frame) and holder or nil
    return cachedMcMailFrame, cachedMcHolder
end

local KNOWN_MC_GLOBAL_FRAMES = {
    "MastercraftMailFrame", "MasterCraftMailFrame", "MasterCrafterMailFrame", "CraftonomicsMailFrame",
    "MastercraftSendMaterialsFrame", "MasterCraftSendMaterialsFrame", "MasterCrafterSendMaterialsFrame", "CraftonomicsSendMaterialsFrame",
    "MastercraftSendMailFrame", "MasterCraftSendMailFrame", "MasterCrafterSendMailFrame", "CraftonomicsSendMailFrame",
    "MastercraftAltMailFrame", "MasterCraftAltMailFrame", "MasterCrafterAltMailFrame", "CraftonomicsAltMailFrame",
    "MastercraftMailingFrame", "MasterCraftMailingFrame", "MasterCrafterMailingFrame", "CraftonomicsMailingFrame",
    "Mastercraft_MailFrame", "MasterCrafter_MailFrame", "Craftonomics_MailFrame", "MCMailFrame", "MC_MailFrame",
}

local KNOWN_MC_ADDON_FIELDS = {
    "mailFrame", "MailFrame", "sendFrame", "SendFrame", "mailingFrame", "MailingFrame",
    "altMailFrame", "AltMailFrame", "sendMaterialsFrame", "SendMaterialsFrame", "mcFrameHolder",
}

-- Flat, O(1) well-known global/addon frame lookup (safe to run immediately)
local function LookupMastercraftMailFrame()
    if cachedMcMailFrame and SafeIsUsableMcFrame(cachedMcMailFrame) then
        return cachedMcMailFrame, cachedMcHolder
    end
    cachedMcMailFrame = nil
    cachedMcHolder = nil

    -- 1. Direct well-known global frame names
    for _, gName in ipairs(KNOWN_MC_GLOBAL_FRAMES) do
        local fr = rawget(_G, gName)
        if type(fr) == "table" then
            local f, h = CacheResolvedMcFrame(fr)
            if f then return f, h end
        end
    end

    -- 2. Direct well-known fields on Mastercraft / MasterCrafter / Craftonomics addon tables
    for _, rootName in ipairs({ "Mastercraft", "MasterCraft", "MasterCrafter", "Craftonomics" }) do
        local mc = rawget(_G, rootName)
        if type(mc) == "table" and not SafeIsForbidden(mc) then
            for _, field in ipairs(KNOWN_MC_ADDON_FIELDS) do
                local okV, obj = pcall(function() return mc[field] end)
                if okV and type(obj) == "table" then
                    local f, h = CacheResolvedMcFrame(obj)
                    if f then return f, h end
                end
            end
            for _, subKey in ipairs({ "Mail", "Mailing", "UI" }) do
                local okS, subTbl = pcall(function() return mc[subKey] end)
                if okS and type(subTbl) == "table" and not SafeIsForbidden(subTbl) then
                    for _, field in ipairs({ "frame", "mailFrame", "MailFrame", "sendMaterialsFrame", "mcFrameHolder" }) do
                        local okV, obj = pcall(function() return subTbl[field] end)
                        if okV and type(obj) == "table" then
                            local f, h = CacheResolvedMcFrame(obj)
                            if f then return f, h end
                        end
                    end
                end
            end
        end
    end

    -- 3. Direct flat .mcFrameHolder reference on MailFrame / SendMailFrame
    for _, mf in ipairs({ _G.MailFrame, _G.SendMailFrame }) do
        if type(mf) == "table" and not SafeIsForbidden(mf) then
            local okH, holder = pcall(function() return rawget(mf, "mcFrameHolder") end)
            if okH and type(holder) == "table" then
                local f, h = CacheResolvedMcFrame(holder)
                if f then return f, h end
            end
        end
    end

    return nil, nil
end

-- Deferred, bounded, non-recursive scan of MailFrame/SendMailFrame direct children and currently-shown top-level frames.
-- Called ONLY inside the single debounced C_Timer.After(0.15) pass or manual "Mastercraft Mail" click when needed.
local function ShallowFindMastercraftSidePanel()
    local frame, holder = LookupMastercraftMailFrame()
    if frame and (cachedMcConfirmedShown or SafeIsShown(frame) or (holder and SafeIsShown(holder))) then
        return frame, holder
    end

    -- 1. Direct non-Blizzard children of MailFrame / SendMailFrame (reverse order so newest addon panels match first)
    for _, container in ipairs({ _G.MailFrame, _G.SendMailFrame }) do
        if type(container) == "table" and not SafeIsForbidden(container) then
            local okC, children = pcall(function()
                return container.GetChildren and { container:GetChildren() } or nil
            end)
            if okC and type(children) == "table" then
                local inspected = 0
                for i = #children, 1, -1 do
                    local ch = children[i]
                    if SafeIsUsableMcFrame(ch) then
                        inspected = inspected + 1
                        if ShallowFrameMatchesMastercraft(ch, true) then
                            local f, h = CacheResolvedMcFrame(ch)
                            if f then return f, h end
                        end
                        if inspected >= 40 then break end
                    end
                end
            end
        end
    end

    -- 2. Currently-shown top-level non-Blizzard children of UIParent (reverse order: lazily-created frames sit at the tail;
    --    hidden/forbidden/Blizzard frames are skipped immediately; at most 40 visible addon frames are inspected)
    if type(_G.UIParent) == "table" and not SafeIsForbidden(_G.UIParent) then
        local okC, children = pcall(function()
            return _G.UIParent.GetChildren and { _G.UIParent:GetChildren() } or nil
        end)
        if okC and type(children) == "table" then
            local inspectedVisible = 0
            for i = #children, 1, -1 do
                local ch = children[i]
                if SafeIsShown(ch) then
                    inspectedVisible = inspectedVisible + 1
                    local anchored = IsAnchoredBesideMailFrame(ch)
                    if ShallowFrameMatchesMastercraft(ch, anchored) then
                        local f, h = CacheResolvedMcFrame(ch)
                        if f then return f, h end
                    end
                    if inspectedVisible >= 40 then break end
                end
            end
        end
    end

    return frame, holder
end

local function HideMcFrameGuarded(frame, holder)
    if suppressingGuard then return end
    if not IsMastercraftSuppressEnabled() or IsManualOverrideShown() then return end
    suppressingGuard = true
    pcall(function()
        if frame and SafeIsShown(frame) then
            cachedMcConfirmedShown = true
            frame:Hide()
        end
        if holder and holder ~= frame and SafeIsShown(holder) then
            cachedMcConfirmedShown = true
            holder:Hide()
        end
    end)
    suppressingGuard = false
end

local function HookMcFrameOnce(targetFrame)
    if not SafeIsUsableMcFrame(targetFrame) or hookedMcFrames[targetFrame] then
        return
    end
    hookedMcFrames[targetFrame] = true
    if type(targetFrame.HookScript) == "function" then
        pcall(targetFrame.HookScript, targetFrame, "OnShow", function(self)
            if suppressingGuard or mcHiding[self] then return end
            if not IsMastercraftSuppressEnabled() or IsManualOverrideShown() then return end
            mcHiding[self] = true
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function()
                    if IsMastercraftSuppressEnabled() and not IsManualOverrideShown() then
                        HideMcFrameGuarded(cachedMcMailFrame or self, cachedMcHolder)
                    end
                    mcHiding[self] = false
                end)
            else
                HideMcFrameGuarded(cachedMcMailFrame or self, cachedMcHolder)
                mcHiding[self] = false
            end
        end)
        pcall(targetFrame.HookScript, targetFrame, "OnHide", function(self)
            if not suppressingGuard and not mcHiding[self] then
                SetManualOverrideShown(false)
            end
        end)
    end
end

local function SuppressCachedMastercraftFrameNow(allowShallowScan)
    if suppressingGuard then return nil, nil end
    local frame, holder = allowShallowScan and ShallowFindMastercraftSidePanel() or LookupMastercraftMailFrame()
    if not frame then return nil, nil end
    HookMcFrameOnce(frame)
    if holder and holder ~= frame then
        HookMcFrameOnce(holder)
    end
    if IsMastercraftSuppressEnabled() and not IsManualOverrideShown() then
        HideMcFrameGuarded(frame, holder)
    end
    return frame, holder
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

local function ScheduleSingleMcSuppressPass()
    CancelPendingMcTimer()
    if not (C_Timer and (C_Timer.NewTimer or C_Timer.After)) then return end
    local myToken = pendingMcTimerToken
    local function runPass()
        if myToken ~= pendingMcTimerToken then return end
        pendingMcTimerHandle = nil
        if not suppressingGuard and IsMastercraftSuppressEnabled() and not IsManualOverrideShown()
            and _G.MailFrame and _G.MailFrame:IsShown() then
            pcall(SuppressCachedMastercraftFrameNow, true)
        end
    end
    if type(C_Timer.NewTimer) == "function" then
        local okT, handle = pcall(C_Timer.NewTimer, 0.15, runPass)
        if okT and handle then
            pendingMcTimerHandle = handle
            return
        end
    end
    C_Timer.After(0.15, runPass)
end

function NS:SuppressMastercraftMailPopup(arg1, arg2)
    if suppressingGuard then return false end
    if not IsMastercraftSuppressEnabled() or IsManualOverrideShown() then return false end
    -- Immediate pass: flat O(1) cached/global lookup only (never scans UIParent/children synchronously inside events)
    pcall(SuppressCachedMastercraftFrameNow, false)
    local wantTimer = (arg2 == true) or (arg2 == nil and arg1 == true)
    if wantTimer then
        ScheduleSingleMcSuppressPass()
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
        NS:SuppressMastercraftMailPopup(false, true)
    else
        CancelPendingMcTimer()
    end
    RefreshMcSuppressButtonLabel()
end

function NS:ToggleMastercraftMailPopup()
    local frame, holder = ShallowFindMastercraftSidePanel()
    if not frame then
        if C and C.IsMastercraftAvailable and not C.IsMastercraftAvailable() then
            NS:Print("|cffff9900Mastercraft is not loaded.|r Enable Mastercraft to use its 'Send materials to an alt' window.")
        else
            NS:Print("|cffff9900Mastercraft's 'Send materials to an alt' window was not found.|r Open the mailbox with reagents needed by an alt first.")
        end
        return
    end
    HookMcFrameOnce(frame)
    if holder and holder ~= frame then
        HookMcFrameOnce(holder)
    end

    local isVisible = SafeIsShown(frame) or (holder and SafeIsShown(holder))
    if isVisible then
        CancelPendingMcTimer()
        SetManualOverrideShown(false)
        suppressingGuard = true
        pcall(function()
            if holder and holder ~= frame and SafeIsShown(holder) then holder:Hide() end
            if SafeIsShown(frame) then frame:Hide() end
        end)
        suppressingGuard = false
        NS:Print("|cffffd100Mastercraft Mail window hidden.|r")
    else
        CancelPendingMcTimer()
        SetManualOverrideShown(true)
        suppressingGuard = true
        pcall(function()
            frame:Show()
            if holder and holder ~= frame then holder:Show() end
            if frame.Raise then frame:Raise() end
        end)
        suppressingGuard = false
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

local function RefreshMailCompanionBanner()
    local bar = _G.WOWEngineMailActionBar
    local warnBtn = _G.WOWEngineMailCompanionWarnBtn
    local stageBtn = _G.WOWEngineMailButton
    if not bar or not warnBtn or not stageBtn then return end
    local _, missingEntries, installedCnt, totalCnt = NS:GetCompanionAddonDetails()
    if type(missingEntries) == "table" and #missingEntries > 0 then
        local names = {}
        for _, m in ipairs(missingEntries) do
            table.insert(names, m.shortName or m.key)
        end
        warnBtn:SetText(string.format("|cffffb300! Missing (%d/%d): %s — Links|r", #missingEntries, totalCnt or 4, table.concat(names, ", ")))
        local fs = warnBtn.GetFontString and warnBtn:GetFontString() or nil
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", warnBtn, "LEFT", 6, 0)
            fs:SetPoint("RIGHT", warnBtn, "RIGHT", -6, 0)
            fs:SetJustifyH("CENTER")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
            if fs.SetMaxLines then fs:SetMaxLines(1) end
        end
        warnBtn:Show()
        bar:SetHeight(78)
        stageBtn:ClearAllPoints()
        stageBtn:SetPoint("TOPLEFT", bar, "TOPLEFT", 6, -27)
    else
        warnBtn:Hide()
        bar:SetHeight(56)
        stageBtn:ClearAllPoints()
        stageBtn:SetPoint("TOPLEFT", bar, "TOPLEFT", 6, -5)
    end
end

local function EnsureBlizzardMailHooks()
    local smf = _G.SendMailFrame
    if not mailBarHooked and smf and type(smf.HookScript) == "function" then
        mailBarHooked = true
        pcall(smf.HookScript, smf, "OnShow", function()
            if _G.WOWEngineMailActionBar then
                AnchorMailActionBar(_G.WOWEngineMailActionBar)
                RefreshMcSuppressButtonLabel()
                RefreshMailCompanionBanner()
                _G.WOWEngineMailActionBar:Show()
            end
        end)
        pcall(smf.HookScript, smf, "OnHide", function()
            if _G.WOWEngineMailActionBar then
                _G.WOWEngineMailActionBar:Hide()
            end
            if NS and NS.MailRouter and type(NS.MailRouter.ReleaseAllMailLocks) == "function" then
                NS.MailRouter:ReleaseAllMailLocks("SendMailFrame:OnHide", { closeMailbox = true, markClosed = false })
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

    -- FU-058: Non-intrusive Companion Addon Warning Strip (auto-hidden when all 4 companions are installed)
    local warnBtn = _G.WOWEngineMailCompanionWarnBtn
    if not warnBtn then
        warnBtn = CreateFrame("Button", "WOWEngineMailCompanionWarnBtn", bar, "UIPanelButtonTemplate")
        warnBtn:SetScript("OnClick", function()
            if NS.OpenCompanionDependenciesWindow then
                NS:OpenCompanionDependenciesWindow()
            end
        end)
        warnBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Recommended Companion Addons (FU-058)", 1.0, 0.82, 0.1)
            local _, missingEntries = NS:GetCompanionAddonDetails()
            for _, m in ipairs(missingEntries or {}) do
                GameTooltip:AddLine("|cffff6655Missing:|r " .. tostring(m.name), 1, 1, 1)
                GameTooltip:AddLine("  " .. tostring(m.impact), 0.85, 0.85, 0.85, true)
            end
            GameTooltip:AddLine(" ", 1, 1, 1)
            GameTooltip:AddLine("|cff00ff88Click to open copyable CurseForge links.|r", 0.6, 1, 0.6)
            GameTooltip:Show()
        end)
        warnBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    elseif warnBtn:GetParent() ~= bar then
        warnBtn:SetParent(bar)
    end
    warnBtn:SetHeight(18)
    warnBtn:ClearAllPoints()
    warnBtn:SetPoint("TOPLEFT", bar, "TOPLEFT", 6, -4)
    warnBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -6, -4)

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
    RefreshMailCompanionBanner()

    EnsureBlizzardMailHooks()

    if smf:IsShown() then
        bar:Show()
    else
        bar:Hide()
    end
end

local btnHook = CreateFrame("Frame")
pcall(btnHook.RegisterEvent, btnHook, "ADDON_LOADED")
pcall(btnHook.RegisterEvent, btnHook, "PLAYER_ENTERING_WORLD")
pcall(btnHook.RegisterEvent, btnHook, "MAIL_SHOW")
pcall(btnHook.RegisterEvent, btnHook, "MAIL_SEND_INFO_UPDATE")
pcall(btnHook.RegisterEvent, btnHook, "BAG_UPDATE_DELAYED")
pcall(btnHook.RegisterEvent, btnHook, "MAIL_CLOSED")
btnHook:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            RefreshMcSuppressButtonLabel()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        CancelPendingMcTimer()
        SetManualOverrideShown(false)
        RefreshMcSuppressButtonLabel()
    elseif event == "MAIL_CLOSED" then
        CancelPendingMcTimer()
        SetManualOverrideShown(false)
        if _G.WOWEngineMailActionBar then
            _G.WOWEngineMailActionBar:Hide()
        end
    elseif event == "MAIL_SEND_INFO_UPDATE" or event == "BAG_UPDATE_DELAYED" then
        if _G.MailFrame and _G.MailFrame:IsShown()
            and IsMastercraftSuppressEnabled() and not IsManualOverrideShown() then
            NS:SuppressMastercraftMailPopup(false, true)
        end
    elseif event == "MAIL_SHOW" then
        SetManualOverrideShown(false)
        pcall(EnsureMailButtons)
        NS:SuppressMastercraftMailPopup(false, true)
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
-- SPREADSHEETS & GRAPHIC MATRICES HUB + SHARED IN-WINDOW SWITCHER (FU-117 / v1.70.1)
-- ============================================================

local function FitHubBtnText(btn, label, justifyOpt)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    fs:SetJustifyH(justifyOpt or "CENTER")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

local MATRIX_CATEGORIES = {
    {
        id = "professions",
        order = 1,
        label = "Professions & Recipes",
        tabFmt = "Professions & Recipes (%d)",
        diveFmt = "Professions & Recipes >",
        menuFmt = "Professions & Recipes (%d)",
    },
    {
        id = "economy",
        order = 2,
        label = "Economy, Gold & Bags",
        tabFmt = "Economy, Gold & Bags (%d)",
        diveFmt = "Economy, Gold & Bags >",
        menuFmt = "Economy, Gold & Bags (%d)",
    },
    {
        id = "progression",
        order = 3,
        label = "Progression, BiS & Graphs",
        tabFmt = "Progression & BiS (%d)",
        diveFmt = "Progression, BiS & Graphs >",
        menuFmt = "Progression, BiS (%d)",
    },
}

local NON_MATRIX_STANDALONE_PREFIXES = {
    "snuggies",
    "foreverport",
    "foreverbarker",
    "foreversense",
    "forevercrest",
    "forevernemesis",
}

local MATRIX_FRAME_GLOBAL_BY_ID = {
    master_prof    = "WOWEngineMasterProfMatrixFrame",
    vendor_recipes = "WOWEngineRecipeMatrixFrame",
    trainer_quest  = "WOWEngineTrainerQuestMatrixFrame",
    rep_recipes    = "WOWEngineRepRecipeMatrixFrame",
    book_recipes   = "WOWEngineBookRecipeMatrixFrame",
    world_drops    = "WOWEngineWorldDropMatrixFrame",
    camp_features  = "WOWEngineCampMatrixFrame",
    boe_resale     = "WOWEngineBoEResaleMatrixFrame",
    mats_profit    = "WOWEngineMatsProfitMatrixFrame",
    wealth_ledger  = "WOWEngineWealthLedgerFrame",
    bag_priority   = "WOWEngineBagPriorityMatrixFrame",
    dungeon_bis    = "WOWEngineDungeonBisFrame",
    wave_planner   = "WOWEngineWaveTrackerFrame",
    wave_gantt     = "WOWEngineWaveGanttFrame",
    perf_matrix    = "WOWEnginePerfMatrixFrame",
}

local function IsNonMatrixStandaloneCard(c)
    if type(c) ~= "table" then return true end
    if c.isSpreadsheetMatrix == true then return false end
    local cid = string.lower(tostring(c.id or ""))
    local mid = string.lower(tostring(c.moduleId or ""))
    for _, pref in ipairs(NON_MATRIX_STANDALONE_PREFIXES) do
        if cid:sub(1, #pref) == pref or mid:sub(1, #pref) == pref then
            return true
        end
    end
    return false
end

local function NormalizeMatrixCategory(catId, moduleId)
    local c = string.lower(tostring(catId or ""))
    if c == "professions" or c == "economy" or c == "progression" then
        return c
    end
    local m = string.lower(tostring(moduleId or ""))
    if m == "recipes" or m == "professions" then
        return "professions"
    elseif m == "economy" or m == "logistics" then
        return "economy"
    end
    return "progression"
end

function NS:EnsureWaveGanttMatrixHook()
    local WG = NS.WaveGantt
    if type(WG) ~= "table" or WG._matrixSwitcherHooked then return end
    WG._matrixSwitcherHooked = true

    local function WireGanttFrame(gf)
        if type(gf) ~= "table" or gf._matrixSwitcherBtn then return end
        local closeBtn = nil
        if NS.Theme and NS.Theme.registeredMap and NS.Theme.registeredMap[gf] and type(NS.Theme.registeredMap[gf].opts) == "table" then
            closeBtn = NS.Theme.registeredMap[gf].opts.closeBtn
        end
        if not closeBtn and type(gf.GetChildren) == "function" then
            local kids = { gf:GetChildren() }
            for _, ch in ipairs(kids) do
                if type(ch) == "table" and type(ch.GetPoint) == "function" then
                    local okP, pt = pcall(ch.GetPoint, ch, 1)
                    if okP and pt == "TOPRIGHT" then
                        closeBtn = ch
                        break
                    end
                end
            end
        end
        NS:AttachMatrixSwitcherButton(gf, "wave_gantt", {
            closeBtn = closeBtn,
            titleFS = gf.title,
            subFS = gf.sub,
        })
    end

    if type(WG.EnsureFrame) == "function" then
        local origEnsure = WG.EnsureFrame
        WG.EnsureFrame = function(selfWG, ...)
            local gf = origEnsure(selfWG, ...)
            WireGanttFrame(gf or selfWG.frame or _G.WOWEngineWaveGanttFrame)
            return gf
        end
    end

    if type(WG.Open) == "function" then
        local origOpen = WG.Open
        WG.Open = function(selfWG, ...)
            if NS and type(NS.CloseOtherMatrices) == "function" then
                NS:CloseOtherMatrices("gantt")
            end
            local gf = (type(selfWG.EnsureFrame) == "function" and selfWG:EnsureFrame()) or selfWG.frame or _G.WOWEngineWaveGanttFrame
            WireGanttFrame(gf)
            if gf and type(NS.ApplySharedMatrixPosition) == "function" then
                NS:ApplySharedMatrixPosition(gf)
            end
            local res = origOpen(selfWG, ...)
            gf = selfWG.frame or _G.WOWEngineWaveGanttFrame or gf
            WireGanttFrame(gf)
            if gf and type(NS.ApplySharedMatrixPosition) == "function" then
                NS:ApplySharedMatrixPosition(gf)
            end
            return res
        end
    end

    if WG.frame or _G.WOWEngineWaveGanttFrame then
        WireGanttFrame(WG.frame or _G.WOWEngineWaveGanttFrame)
    end
end

function NS:BuildVisibleMatrixCards()
    NS:EnsureWaveGanttMatrixHook()
    local hasWaves = (NS.WavePlanner ~= nil) or (NS.WaveGantt ~= nil)
        or (type(_G.WOWEngineModules) == "table" and type(_G.WOWEngineModules["ForeverWaves"]) == "table" and _G.WOWEngineModules["ForeverWaves"].loaded == true)
    local campCount = (NS.ProfessionMatrices and type(NS.ProfessionMatrices.CAMP_RECIPES) == "table" and #NS.ProfessionMatrices.CAMP_RECIPES) or 0
    local campTitle = (campCount > 0)
        and string.format("WoW: Forever Camp Features & Blueprints (%d)", campCount)
        or "WoW: Forever Camp Features & Blueprints"
    local campShort = (campCount > 0)
        and string.format("Camp Blueprints (%d)", campCount)
        or "Camp Blueprints"

    local baseCards = {
        -- 1. Professions & Recipes (7 Spreadsheets & Matrices)
        {
            id = "master_prof", category = "professions", moduleId = "recipes", order = 10,
            title = "Master Profession Completionism Matrix (All 6 Sources)",
            shortTitle = "Master Matrix (All 6)",
            slash = "/he mastermatrix",
            desc  = "Vendors + Trainers + Quests + Drops + Books + Camp with Learned/Missing/All & Character filters.",
            btn   = "Open Master",
            isAvailable = function() return NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenMasterMatrix) == "function" end,
            fn    = function() NS.ProfessionMatrices:OpenMasterMatrix() end,
        },
        {
            id = "vendor_recipes", category = "professions", moduleId = "recipes", order = 15,
            title = "Vendor Unlearned Recipe Matrix",
            shortTitle = "Vendor Unlearned",
            slash = "/he recipematrix",
            desc  = "Bar-graph progress by zone & character with proximity vendor sightings.",
            btn   = "Open Vendors",
            isAvailable = function() return NS.VendorRecipeAlert and type(NS.VendorRecipeAlert.OpenRecipeMatrix) == "function" end,
            fn    = function() NS.VendorRecipeAlert:OpenRecipeMatrix() end,
        },
        {
            id = "trainer_quest", category = "professions", moduleId = "recipes", order = 20,
            title = "Trainer & Quest Recipe Matrix",
            shortTitle = "Trainer & Quest",
            slash = "/he tqmatrix",
            desc  = "Faction-separated trainers, Cooking/First Aid quests & WoW Forever quests.",
            btn   = "Open Tr/Qst",
            isAvailable = function() return NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenTrainerQuestMatrix) == "function" end,
            fn    = function() NS.ProfessionMatrices:OpenTrainerQuestMatrix() end,
        },
        {
            id = "rep_recipes", category = "professions", moduleId = "recipes", order = 25,
            title = "Reputation Recipe Matrix",
            shortTitle = "Reputation Recipes",
            slash = "/he repmatrix",
            desc  = "Durotar Supply/ACA, Guardians of Hyjal, Thorium, Nightclaw & Timbermaw.",
            btn   = "Open Rep",
            isAvailable = function() return NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenReputationMatrix) == "function" end,
            fn    = function() NS.ProfessionMatrices:OpenReputationMatrix() end,
        },
        {
            id = "book_recipes", category = "professions", moduleId = "recipes", order = 30,
            title = "Books & Manuals Matrix",
            shortTitle = "Books & Manuals",
            slash = "/he books",
            desc  = "Verified WoW: Forever profession books, manuals & tomes by origin & coords.",
            btn   = "Open Books",
            isAvailable = function() return NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenBookMatrix) == "function" end,
            fn    = function() NS.ProfessionMatrices:OpenBookMatrix() end,
        },
        {
            id = "world_drops", category = "professions", moduleId = "recipes", order = 35,
            title = "World Drop Recipes Matrix",
            shortTitle = "World Drop Recipes",
            slash = "/he drops",
            desc  = "World/Dungeon/Raid/Fishing recipe drops across all professions.",
            btn   = "Open Drops",
            isAvailable = function() return NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenWorldDropMatrix) == "function" end,
            fn    = function() NS.ProfessionMatrices:OpenWorldDropMatrix() end,
        },
        {
            id = "camp_features", category = "professions", moduleId = "recipes", order = 37,
            title = campTitle,
            shortTitle = campShort,
            slash = "/he camp",
            desc  = "Dedicated T1-T3 camp stations & dungeon blueprints matrix with Tier/Status/Char filters & 1-click Pin.",
            btn   = "Open Camp",
            isAvailable = function() return NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenCampMatrix) == "function" end,
            fn    = function() NS.ProfessionMatrices:OpenCampMatrix() end,
        },

        -- 2. Economy, Gold & Bags (4 Spreadsheets & Matrices)
        {
            id = "boe_resale", category = "economy", moduleId = "economy", order = 40,
            title = "BoE Recipe Resale Profit Matrix",
            shortTitle = "BoE Recipe Resale",
            slash = "/he resale",
            desc  = "BoE vendor recipes with 4-hub AH profit, 3D vendor preview & click-to-pin.",
            btn   = "Open Resale",
            isAvailable = function() return NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenBoEResaleMatrix) == "function" end,
            fn    = function() NS.ProfessionMatrices:OpenBoEResaleMatrix() end,
        },
        {
            id = "mats_profit", category = "economy", moduleId = "economy", order = 45,
            title = "Reagents, Raw Mats & Bank Profit",
            shortTitle = "Mats & Bank Profit",
            slash = "/he matsprofit",
            desc  = "Per-prof mats/owned/mixed profit, bank AH valuation & top easy-farm alt.",
            btn   = "Open Mats",
            isAvailable = function() return NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenMatsProfitMatrix) == "function" end,
            fn    = function() NS.ProfessionMatrices:OpenMatsProfitMatrix() end,
        },
        {
            id = "wealth_ledger", category = "economy", moduleId = "economy", order = 48,
            title = "Account Wealth & Gold Ledger",
            shortTitle = "Account Wealth Ledger",
            slash = "/he ledger",
            desc  = "Standalone cross-character gold ledger with share bars & filters.",
            btn   = "Open Ledger",
            isAvailable = function() return NS.BankSorter and type(NS.BankSorter.ShowGoldLedgerWindow) == "function" end,
            fn    = function() NS.BankSorter:ShowGoldLedgerWindow() end,
        },
        {
            id = "bag_priority", category = "economy", moduleId = "economy", order = 50,
            title = "Bag Upgrade Priority Matrix",
            shortTitle = "Bag Upgrade Priority",
            slash = "/he bagmatrix",
            desc  = "Equipped & bank bag slots ranked by strict level-first cascade priority.",
            btn   = "Open Bags",
            isAvailable = function() return NS.BagRouter and type(NS.BagRouter.OpenBagPriorityMatrix) == "function" end,
            fn    = function() NS.BagRouter:OpenBagPriorityMatrix() end,
        },

        -- 3. Progression, BiS & Graphs (4 Spreadsheets, Matrices & Charts)
        {
            id = "dungeon_bis", category = "progression", moduleId = "progression", order = 52,
            title = "Dungeon BiS Boss & Attempts",
            shortTitle = "Dungeon BiS & Attempts",
            slash = "/he dungeon",
            desc  = "Per-boss BiS drop checklist, live Got It / Missed status, and lifetime boss attempts.",
            btn   = "Open BiS",
            isAvailable = function()
                return NS.DungeonBisTracker and (type(NS.DungeonBisTracker.Open) == "function" or type(NS.DungeonBisTracker.Toggle) == "function")
            end,
            fn    = function()
                if NS.DungeonBisTracker.Open then
                    NS.DungeonBisTracker:Open()
                else
                    NS.DungeonBisTracker:Toggle()
                end
            end,
        },
        {
            id = "wave_planner", category = "progression", moduleId = "waves", order = 60,
            title = "Wave Planner 2.0 Matrix",
            shortTitle = "Wave Planner 2.0",
            slash = "/he waves",
            desc  = "Groups of 4, targeted spec & professions, auto-detected 5-Wave x 19-Phase progress.",
            btn   = "Open Waves",
            isAvailable = function() return hasWaves and NS.WaveTracker and type(NS.WaveTracker.ShowUI) == "function" end,
            fn    = function() NS.WaveTracker:ShowUI("groups") end,
        },
        {
            id = "wave_gantt", category = "progression", moduleId = "waves", order = 65,
            title = "Wave Project Plan & Gantt Chart",
            shortTitle = "Wave Gantt Chart",
            slash = "/he gantt",
            desc  = "Visual 5-Wave x 19-Phase timeline with Group roll-ups, active line & supply-chain flow.",
            btn   = "Open Gantt",
            isAvailable = function() return hasWaves and NS.WaveGantt and type(NS.WaveGantt.Open) == "function" end,
            fn    = function()
                NS:EnsureWaveGanttMatrixHook()
                NS.WaveGantt:Open()
            end,
        },
        {
            id = "perf_matrix", category = "progression", moduleId = "perf", order = 70,
            title = "Performance Matrix & Running Graph",
            shortTitle = "Performance & Graph",
            slash = "/he perf",
            desc  = "Account & per-char XP/hr, 4-source Gold/hr, Quests/hr, Idle % & HUD counters.",
            btn   = "Open Perf",
            isAvailable = function() return NS.PerformanceTracker and type(NS.PerformanceTracker.OpenPerformanceMatrix) == "function" end,
            fn    = function() NS.PerformanceTracker:OpenPerformanceMatrix() end,
        },
    }

    local merged = {}
    local seen = {}
    local function pushCard(c, isExternal)
        if type(c) ~= "table" or not c.title or type(c.fn) ~= "function" then return end
        if isExternal and IsNonMatrixStandaloneCard(c) then return end
        local cid = tostring(c.id or c.title)
        if seen[cid] then return end
        local avail = true
        if type(c.isAvailable) == "function" then
            local okA, resA = pcall(c.isAvailable)
            avail = (okA and resA == true)
        end
        if not avail then return end
        seen[cid] = true
        c.category = NormalizeMatrixCategory(c.category, c.moduleId)
        c.shortTitle = c.shortTitle or c.title
        table.insert(merged, c)
    end

    for _, bc in ipairs(baseCards) do pushCard(bc, false) end
    -- External cards registered via _G.IllusoryBiasHub are accepted ONLY if true spreadsheet/graphic matrices
    if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.GetRegisteredMatrixCards) == "function" then
        local okH, extCards = pcall(_G.IllusoryBiasHub.GetRegisteredMatrixCards, _G.IllusoryBiasHub)
        if okH and type(extCards) == "table" then
            for _, ec in ipairs(extCards) do pushCard(ec, true) end
        end
    end

    table.sort(merged, function(a, b)
        local oa = tonumber(a.order) or 50
        local ob = tonumber(b.order) or 50
        if oa ~= ob then return oa < ob end
        return tostring(a.title) < tostring(b.title)
    end)
    return merged
end

local function FindActiveShownMatrixFrame()
    if _G.WOWEngineMatricesHubFrame and _G.WOWEngineMatricesHubFrame.IsShown and _G.WOWEngineMatricesHubFrame:IsShown() then
        return _G.WOWEngineMatricesHubFrame
    end
    for _, gName in pairs(MATRIX_FRAME_GLOBAL_BY_ID) do
        local fr = _G[gName]
        if type(fr) == "table" and type(fr.IsShown) == "function" and fr:IsShown() then
            return fr
        end
    end
    return nil
end

local function LaunchMatrixCardInSharedSpot(item, sourceFrameOpt)
    if type(item) ~= "table" or type(item.fn) ~= "function" then return end
    local src = sourceFrameOpt or FindActiveShownMatrixFrame()
    if src and type(NS.SyncSharedMatrixPosition) == "function" then
        NS:SyncSharedMatrixPosition(src)
    end
    if _G.WOWEngineMatrixSwitcherMenu and _G.WOWEngineMatrixSwitcherMenu.Hide then
        _G.WOWEngineMatrixSwitcherMenu:Hide()
    end
    if _G.WOWEngineMatricesHubFrame and _G.WOWEngineMatricesHubFrame.Hide then
        _G.WOWEngineMatricesHubFrame:Hide()
    end
    local ok, err = pcall(item.fn)
    if not ok then
        if NS.RecordError then NS:RecordError("MatricesHub", err) end
        NS:Print("|cffff4444Matrix open error:|r " .. tostring(err))
        return
    end
    local targetGlobal = item.id and MATRIX_FRAME_GLOBAL_BY_ID[item.id] or nil
    local targetFrame = targetGlobal and _G[targetGlobal] or nil
    if targetFrame and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(targetFrame)
    end
end

local function ReanchorTextLeftOf(fs, rightWidget, padX)
    if type(fs) ~= "table" or type(rightWidget) ~= "table" then return end
    if type(fs.GetNumPoints) == "function" and type(fs.GetPoint) == "function" and type(fs.ClearAllPoints) == "function" then
        local pts = {}
        local n = tonumber(fs:GetNumPoints()) or 0
        for i = 1, n do
            local p, rel, rp, ox, oy = fs:GetPoint(i)
            if p and p ~= "RIGHT" and p ~= "TOPRIGHT" and p ~= "BOTTOMRIGHT" then
                table.insert(pts, { p, rel, rp, ox, oy })
            end
        end
        if #pts > 0 then
            fs:ClearAllPoints()
            for _, pt in ipairs(pts) do
                fs:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5])
            end
            fs:SetPoint("RIGHT", rightWidget, "LEFT", -(tonumber(padX) or 8), 0)
        end
    end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

-- Compact 2-Level Category -> Matrix Dive-Down Switcher attached to all 15 matrices
function NS:ToggleMatrixSwitcherMenu(anchorBtn, currentMatrixId)
    local menu = _G.WOWEngineMatrixSwitcherMenu
    if menu and menu:IsShown() and menu._lastAnchor == anchorBtn then
        menu:Hide()
        return
    end

    if not menu then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        menu = CreateFrame("Frame", "WOWEngineMatrixSwitcherMenu", UIParent, template)
        menu:SetSize(420, 260)
        menu:SetFrameStrata("HIGH")
        menu:SetToplevel(true)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(menu, { kind = "hud" })
        elseif menu.SetBackdrop then
            pcall(function()
                menu:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                menu:SetBackdropColor(0.04, 0.09, 0.19, 0.98)
                menu:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        if UISpecialFrames then
            local found = false
            for _, n in ipairs(UISpecialFrames) do
                if n == "WOWEngineMatrixSwitcherMenu" then found = true; break end
            end
            if not found then table.insert(UISpecialFrames, "WOWEngineMatrixSwitcherMenu") end
        end

        local hdr = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hdr:SetPoint("TOPLEFT", 12, -9)
        hdr:SetPoint("RIGHT", menu, "TOPRIGHT", -30, -9)
        hdr:SetJustifyH("LEFT")
        if hdr.SetWordWrap then hdr:SetWordWrap(false) end
        hdr:SetText("|cff00aeffSpreadsheets & Matrices|r |cffbbbbbb-- Swap View In Place|r")

        local closeBtn = CreateFrame("Button", nil, menu, "UIPanelCloseButton")
        closeBtn:SetSize(22, 22)
        closeBtn:SetPoint("TOPRIGHT", -3, -3)
        closeBtn:SetScript("OnClick", function() menu:Hide() end)

        local sep = menu:CreateTexture(nil, "ARTWORK")
        sep:SetWidth(1)
        sep:SetPoint("TOPLEFT", menu, "TOPLEFT", 204, -30)
        sep:SetPoint("BOTTOMLEFT", menu, "BOTTOMLEFT", 204, 10)
        if sep.SetColorTexture then sep:SetColorTexture(0.95, 0.78, 0.18, 0.35) end

        local overviewBtn = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
        overviewBtn:SetSize(186, 22)
        overviewBtn:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -32)
        FitHubBtnText(overviewBtn, "Overview Window")
        overviewBtn:SetScript("OnClick", function()
            local src = FindActiveShownMatrixFrame()
            if src and type(NS.SyncSharedMatrixPosition) == "function" then
                NS:SyncSharedMatrixPosition(src)
            end
            menu:Hide()
            NS:OpenMatricesHub("all")
        end)
        menu.overviewBtn = overviewBtn

        menu.catBtns = {}
        for i = 1, #MATRIX_CATEGORIES do
            local cb = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
            cb:SetSize(186, 24)
            cb:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -60 - (i - 1) * 28)
            menu.catBtns[i] = cb
        end

        local rightHdr = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        rightHdr:SetPoint("TOPLEFT", menu, "TOPLEFT", 214, -32)
        rightHdr:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -10, -32)
        rightHdr:SetJustifyH("LEFT")
        if rightHdr.SetWordWrap then rightHdr:SetWordWrap(false) end
        menu.rightHdr = rightHdr

        menu.itemBtns = {}

        function menu:RebuildSwitcher()
            local allCards = NS:BuildVisibleMatrixCards()
            local byCat = { professions = {}, economy = {}, progression = {} }
            local curCat = nil
            for _, c in ipairs(allCards) do
                local cat = c.category or "professions"
                byCat[cat] = byCat[cat] or {}
                table.insert(byCat[cat], c)
                if self._currentMatrixId and c.id == self._currentMatrixId then
                    curCat = cat
                end
            end

            local activeCat = self._selectedCategory or curCat or "professions"
            if not byCat[activeCat] or #byCat[activeCat] == 0 then
                activeCat = "professions"
            end
            self._selectedCategory = activeCat

            for idx, catDef in ipairs(MATRIX_CATEGORIES) do
                local cb = self.catBtns[idx]
                local cnt = #(byCat[catDef.id] or {})
                local txt = string.format(catDef.menuFmt, cnt)
                if catDef.id == activeCat then
                    FitHubBtnText(cb, "|cffffd100" .. txt .. "|r")
                else
                    FitHubBtnText(cb, txt)
                end
                cb:SetScript("OnClick", function()
                    self._selectedCategory = catDef.id
                    self:RebuildSwitcher()
                end)
                cb:SetScript("OnEnter", function()
                    if self._selectedCategory ~= catDef.id then
                        self._selectedCategory = catDef.id
                        self:RebuildSwitcher()
                    end
                end)
                cb:Show()
            end

            local activeDef = MATRIX_CATEGORIES[1]
            for _, d in ipairs(MATRIX_CATEGORIES) do
                if d.id == activeCat then activeDef = d; break end
            end
            self.rightHdr:SetText("|cffffd100" .. tostring(activeDef.label) .. "|r")

            for _, b in ipairs(self.itemBtns) do b:Hide() end
            local list = byCat[activeCat] or {}
            for idx, item in ipairs(list) do
                local ib = self.itemBtns[idx]
                if not ib then
                    ib = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
                    ib:SetSize(196, 22)
                    self.itemBtns[idx] = ib
                end
                ib:ClearAllPoints()
                ib:SetPoint("TOPLEFT", self, "TOPLEFT", 214, -52 - (idx - 1) * 25)
                local isCur = (self._currentMatrixId ~= nil and item.id == self._currentMatrixId)
                local lbl = tostring(item.shortTitle or item.title)
                if isCur then
                    FitHubBtnText(ib, "|cff00ff88* " .. lbl .. "|r")
                else
                    FitHubBtnText(ib, lbl)
                end
                ib:SetScript("OnClick", function()
                    menu:Hide()
                    LaunchMatrixCardInSharedSpot(item, menu._ownerFrame)
                end)
                ib:SetScript("OnEnter", function(selfBtn)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
                    GameTooltip:ClearLines()
                    GameTooltip:AddLine("|cffffd100" .. tostring(item.title) .. "|r")
                    if item.desc then GameTooltip:AddLine(tostring(item.desc), 0.9, 0.94, 1.0, true) end
                    if item.slash then GameTooltip:AddLine("Command: |cff00aeff" .. tostring(item.slash) .. "|r", 0.8, 0.9, 1.0) end
                    GameTooltip:Show()
                end)
                ib:SetScript("OnLeave", function()
                    if GameTooltip then GameTooltip:Hide() end
                end)
                ib:Show()
            end

            local rightBottom = 56 + (#list * 25) + 10
            local leftBottom = 60 + (#MATRIX_CATEGORIES * 28) + 12
            self:SetSize(420, math.max(168, math.max(leftBottom, rightBottom)))
        end
    end

    menu._currentMatrixId = currentMatrixId
    menu._selectedCategory = nil
    menu._lastAnchor = anchorBtn
    menu._ownerFrame = (anchorBtn and anchorBtn.GetParent and anchorBtn:GetParent()) or FindActiveShownMatrixFrame()
    menu:RebuildSwitcher()

    local baseLevel = 40
    if menu._ownerFrame and type(menu._ownerFrame.GetFrameLevel) == "function" then
        local okL, lv = pcall(menu._ownerFrame.GetFrameLevel, menu._ownerFrame)
        if okL and type(lv) == "number" then baseLevel = lv + 25 end
    end
    if type(menu.SetFrameLevel) == "function" then
        pcall(menu.SetFrameLevel, menu, math.max(40, baseLevel))
    end

    menu:ClearAllPoints()
    if anchorBtn then
        menu:SetPoint("TOPRIGHT", anchorBtn, "BOTTOMRIGHT", 0, -2)
    else
        menu:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    menu:Show()
    if menu.Raise then menu:Raise() end
end

function NS:AttachMatrixSwitcherButton(frame, currentMatrixId, opts)
    if type(frame) ~= "table" then return nil end
    opts = type(opts) == "table" and opts or {}

    if not frame._sharedMatrixDragHooked and type(frame.HookScript) == "function" then
        frame._sharedMatrixDragHooked = true
        pcall(frame.HookScript, frame, "OnDragStop", function(selfF)
            if NS and type(NS.SyncSharedMatrixPosition) == "function" then
                NS:SyncSharedMatrixPosition(selfF)
            end
        end)
        if not opts.skipAutoPosOnShow then
            pcall(frame.HookScript, frame, "OnShow", function(selfF)
                if NS and type(NS.ApplySharedMatrixPosition) == "function" then
                    NS:ApplySharedMatrixPosition(selfF)
                end
            end)
        end
        pcall(frame.HookScript, frame, "OnHide", function()
            if _G.WOWEngineMatrixSwitcherMenu and _G.WOWEngineMatrixSwitcherMenu:IsShown() and _G.WOWEngineMatrixSwitcherMenu._ownerFrame == frame then
                _G.WOWEngineMatrixSwitcherMenu:Hide()
            end
        end)
    end

    local function BindTrigger(btn)
        if type(btn) ~= "table" then return end
        if btn.RegisterForClicks then
            pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "RightButtonUp")
        end
        FitHubBtnText(btn, "Spreadsheets v")
        btn:SetScript("OnClick", function(selfBtn, mouseBtn)
            if mouseBtn == "RightButton" then
                if NS and type(NS.SyncSharedMatrixPosition) == "function" then
                    NS:SyncSharedMatrixPosition(frame)
                end
                if _G.WOWEngineMatrixSwitcherMenu and _G.WOWEngineMatrixSwitcherMenu.Hide then
                    _G.WOWEngineMatrixSwitcherMenu:Hide()
                end
                NS:OpenMatricesHub("all")
            else
                NS:ToggleMatrixSwitcherMenu(selfBtn, currentMatrixId)
            end
        end)
        btn:SetScript("OnEnter", function(selfBtn)
            if not GameTooltip then return end
            GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffSpreadsheets & Graphic Matrices|r")
            GameTooltip:AddLine("|cff00ff88Left-Click:|r Dive down & swap to any of the 15 matrices in this exact window spot.", 0.9, 0.95, 1.0, true)
            GameTooltip:AddLine("|cffffd100Right-Click:|r Open the Spreadsheets & Matrices Overview window.", 0.85, 0.9, 0.95, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    end

    if type(opts.existingHubBtns) == "table" then
        for _, hb in ipairs(opts.existingHubBtns) do
            BindTrigger(hb)
        end
    end

    if frame._matrixSwitcherBtn then
        return frame._matrixSwitcherBtn
    end

    local rightAnchor = opts.rightAnchor or opts.closeBtn
    local swBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    local btnW = tonumber(opts.width) or 112
    local btnH = tonumber(opts.height) or 22
    local gap = tonumber(opts.gap) or 6
    swBtn:SetSize(btnW, btnH)
    if rightAnchor then
        swBtn:SetPoint("RIGHT", rightAnchor, "LEFT", -gap, 0)
    else
        swBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -40, -13)
    end
    BindTrigger(swBtn)

    if opts.titleFS then
        ReanchorTextLeftOf(opts.titleFS, swBtn, 8)
    end
    if opts.subFS then
        ReanchorTextLeftOf(opts.subFS, swBtn, 8)
    end

    frame._matrixSwitcherBtn = swBtn
    frame._matrixId = currentMatrixId
    return swBtn
end

local HUB_W = 652
local HUB_H = 440

function NS:OpenMatricesHub(categoryOpt)
    NS:EnsureDB()
    if type(categoryOpt) == "string" and (categoryOpt == "all" or categoryOpt == "professions" or categoryOpt == "economy" or categoryOpt == "progression") then
        WOWEngineDB.matricesHubCategory = categoryOpt
    end
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("hub")
    end

    local f = _G.WOWEngineMatricesHubFrame
    if not f or not f._fullyBuilt then
        if f and f.Hide then pcall(f.Hide, f) end
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", (not _G.WOWEngineMatricesHubFrame) and "WOWEngineMatricesHubFrame" or nil, UIParent, template)
        _G.WOWEngineMatricesHubFrame = f
        f:Hide()
        f:SetSize(HUB_W, HUB_H)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            if NS and type(NS.SyncSharedMatrixPosition) == "function" then
                NS:SyncSharedMatrixPosition(self)
            end
        end)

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
            local exists = false
            for _, n in ipairs(UISpecialFrames) do
                if n == "WOWEngineMatricesHubFrame" then exists = true; break end
            end
            if not exists then table.insert(UISpecialFrames, "WOWEngineMatricesHubFrame") end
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
        title:SetPoint("TOPLEFT", 16, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Spreadsheets & Graphic Matrices|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        sub:SetText("Dive down by category or open any spreadsheet / matrix in place (|cffffd100/he matrices|r).")

        -- Top Category Dive-Down Navigation Bar (y = -54..-76, 624px inner width across 4 tabs)
        local tabSpecs = {
            { id = "all",         width = 106 },
            { id = "professions", width = 176 },
            { id = "economy",     width = 166 },
            { id = "progression", width = 158 },
        }
        f.catTabs = {}
        local tabX = 14
        for idx, ts in ipairs(tabSpecs) do
            local tb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            tb:SetSize(ts.width, 22)
            tb:SetPoint("TOPLEFT", f, "TOPLEFT", tabX, -54)
            tb._catId = ts.id
            tb._themeRole = "tab"
            tb:SetScript("OnClick", function()
                NS:EnsureDB()
                WOWEngineDB.matricesHubCategory = ts.id
                f:RefreshCards()
            end)
            f.catTabs[idx] = tb
            tabX = tabX + ts.width + 6
        end

        -- Footer Controls (y = 12..36 from bottom -> -404..-428 from top of fixed 440px window)
        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(80, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        closeFoot._themeRole = "secondary"
        FitHubBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local hubThemeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            hubThemeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 122 })
            if hubThemeBtn then
                hubThemeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        local hubGuideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubGuideBtn:SetSize(76, 24)
        hubGuideBtn:SetPoint("RIGHT", hubThemeBtn or closeFoot, "LEFT", -6, 0)
        hubGuideBtn._themeRole = "secondary"
        FitHubBtnText(hubGuideBtn, "|cfff5a623? Guide|r")
        hubGuideBtn:SetScript("OnClick", function()
            if NS.ShowGuide then NS:ShowGuide(1) end
        end)

        local footNote = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        footNote:SetPoint("BOTTOMLEFT", 16, 17)
        footNote:SetPoint("RIGHT", hubGuideBtn, "LEFT", -8, 0)
        footNote:SetJustifyH("LEFT")
        if footNote.SetWordWrap then footNote:SetWordWrap(false) end
        if footNote.SetMaxLines then footNote:SetMaxLines(1) end
        footNote:SetText("Shared window spot & 'Spreadsheets v' switcher -- 100% TOS Safe")

        f.hubSubPanels = {}

        -- Mode A: All Overview (3 crisp 202px grouped columns at y = -84..-394)
        f.overviewCols = {}
        local colW = 202
        local colGap = 9
        for cIdx = 1, 3 do
            local col = CreateFrame("Frame", nil, f, template)
            col:SetSize(colW, 310)
            col:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + (cIdx - 1) * (colW + colGap), -84)
            if col.SetBackdrop then
                pcall(function()
                    col:SetBackdrop({
                        bgFile = "Interface\\Buttons\\WHITE8x8",
                        edgeFile = "Interface\\Buttons\\WHITE8x8",
                        edgeSize = 1,
                        insets = { left = 1, right = 1, top = 1, bottom = 1 },
                    })
                    col:SetBackdropColor(0.03, 0.08, 0.16, 0.92)
                    col:SetBackdropBorderColor(0.35, 0.65, 0.95, 0.55)
                end)
            end
            local diveBtn = CreateFrame("Button", nil, col, "UIPanelButtonTemplate")
            diveBtn:SetSize(colW - 12, 24)
            diveBtn:SetPoint("TOPLEFT", col, "TOPLEFT", 6, -6)
            diveBtn._themeRole = "primary"
            col.diveBtn = diveBtn
            col.itemBtns = {}
            f.overviewCols[cIdx] = col
            table.insert(f.hubSubPanels, col)
        end

        -- Mode B: Category Drill-Down Breadcrumb + Detailed Cards (y = -82..-392 inside same 652x440 window)
        local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        backBtn:SetSize(118, 20)
        backBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -82)
        backBtn._themeRole = "secondary"
        FitHubBtnText(backBtn, "< All Categories")
        backBtn:SetScript("OnClick", function()
            NS:EnsureDB()
            WOWEngineDB.matricesHubCategory = "all"
            f:RefreshCards()
        end)
        backBtn:Hide()
        f.backBtn = backBtn

        local drillHdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        drillHdr:SetPoint("LEFT", backBtn, "RIGHT", 10, 0)
        drillHdr:SetPoint("RIGHT", f, "TOPRIGHT", -14, -92)
        drillHdr:SetJustifyH("LEFT")
        if drillHdr.SetWordWrap then drillHdr:SetWordWrap(false) end
        drillHdr:Hide()
        f.drillHdr = drillHdr

        f.cardPool = {}

        function f:SetCategory(catId)
            NS:EnsureDB()
            if catId == "all" or catId == "professions" or catId == "economy" or catId == "progression" then
                WOWEngineDB.matricesHubCategory = catId
            else
                WOWEngineDB.matricesHubCategory = "all"
            end
            self:RefreshCards()
        end

        function f:RefreshCards()
            self:SetSize(HUB_W, HUB_H)
            local cards = NS:BuildVisibleMatrixCards()
            local byCat = { professions = {}, economy = {}, progression = {} }
            for _, c in ipairs(cards) do
                local cat = c.category or "professions"
                byCat[cat] = byCat[cat] or {}
                table.insert(byCat[cat], c)
            end

            local activeCat = (type(WOWEngineDB) == "table" and WOWEngineDB.matricesHubCategory) or "all"
            if activeCat ~= "all" and activeCat ~= "professions" and activeCat ~= "economy" and activeCat ~= "progression" then
                activeCat = "all"
            end

            -- Update Top Nav Tabs
            for _, tb in ipairs(self.catTabs) do
                local cid = tb._catId
                local label = "All Overview"
                if cid ~= "all" then
                    for _, cDef in ipairs(MATRIX_CATEGORIES) do
                        if cDef.id == cid then
                            label = string.format(cDef.tabFmt, #(byCat[cid] or {}))
                            break
                        end
                    end
                end
                if cid == activeCat then
                    FitHubBtnText(tb, "|cffffd100" .. label .. "|r")
                else
                    FitHubBtnText(tb, label)
                end
                tb._themeActive = (cid == activeCat)
                if NS and NS.Theme and type(NS.Theme.StyleButton) == "function" then
                    NS.Theme:StyleButton(tb, "tab", cid == activeCat, self)
                end
            end
            if type(self.RefreshSideTabs) == "function" then
                self:RefreshSideTabs(activeCat)
            end

            for i = 1, #self.cardPool do
                self.cardPool[i]:Hide()
            end
            for cIdx = 1, #self.overviewCols do
                local col = self.overviewCols[cIdx]
                for _, ib in ipairs(col.itemBtns) do ib:Hide() end
                col:Hide()
            end

            if activeCat == "all" then
                self.backBtn:Hide()
                self.drillHdr:Hide()
                for cIdx, catDef in ipairs(MATRIX_CATEGORIES) do
                    local col = self.overviewCols[cIdx]
                    local list = byCat[catDef.id] or {}
                    FitHubBtnText(col.diveBtn, "|cffffd100" .. catDef.diveFmt .. "|r")
                    col.diveBtn:SetScript("OnClick", function()
                        self:SetCategory(catDef.id)
                    end)
                    col.diveBtn:SetScript("OnEnter", function(selfBtn)
                        if not GameTooltip then return end
                        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
                        GameTooltip:ClearLines()
                        GameTooltip:AddLine("|cffffd100" .. catDef.label .. "|r")
                        GameTooltip:AddLine(string.format("Click to dive down into %d detailed matrix cards inside this window.", #list), 0.9, 0.95, 1.0, true)
                        GameTooltip:Show()
                    end)
                    col.diveBtn:SetScript("OnLeave", function()
                        if GameTooltip then GameTooltip:Hide() end
                    end)

                    for idx, item in ipairs(list) do
                        local ib = col.itemBtns[idx]
                        if not ib then
                            ib = CreateFrame("Button", nil, col, "UIPanelButtonTemplate")
                            ib:SetSize(colW - 12, 24)
                            ib._themeRole = "card"
                            col.itemBtns[idx] = ib
                        end
                        ib:ClearAllPoints()
                        ib:SetPoint("TOPLEFT", col, "TOPLEFT", 6, -36 - (idx - 1) * 28)
                        FitHubBtnText(ib, tostring(item.shortTitle or item.title))
                        if NS and NS.Theme and type(NS.Theme.StyleButton) == "function" then
                            NS.Theme:StyleButton(ib, "card", false, self)
                        end
                        ib:SetScript("OnClick", function()
                            LaunchMatrixCardInSharedSpot(item, f)
                        end)
                        ib:SetScript("OnEnter", function(selfBtn)
                            if not GameTooltip then return end
                            GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
                            GameTooltip:ClearLines()
                            GameTooltip:AddLine("|cffffd100" .. tostring(item.title) .. "|r")
                            if item.desc and item.desc ~= "" then
                                GameTooltip:AddLine(tostring(item.desc), 0.9, 0.94, 1.0, true)
                            end
                            if item.slash and item.slash ~= "" then
                                GameTooltip:AddLine("Slash command: |cff00aeff" .. tostring(item.slash) .. "|r", 0.8, 0.9, 1.0)
                            end
                            GameTooltip:Show()
                        end)
                        ib:SetScript("OnLeave", function()
                            if GameTooltip then GameTooltip:Hide() end
                        end)
                        ib:Show()
                    end
                    col:Show()
                end
            else
                self.backBtn:Show()
                local catLabel = activeCat
                for _, cDef in ipairs(MATRIX_CATEGORIES) do
                    if cDef.id == activeCat then catLabel = cDef.label; break end
                end
                local list = byCat[activeCat] or {}
                self.drillHdr:SetText(string.format("|cffffd100%s|r |cffbbbbbb-- %d Spreadsheets & Matrices|r", catLabel, #list))
                self.drillHdr:Show()

                local count = math.max(1, #list)
                local cardH = (count <= 4) and 50 or 38
                local cardStep = (count <= 4) and 56 or 41

                for idx, item in ipairs(list) do
                    local card = self.cardPool[idx]
                    if not card then
                        card = CreateFrame("Frame", nil, f, template)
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
                        openBtn:SetSize(114, 24)
                        openBtn:SetPoint("RIGHT", card, "RIGHT", -10, 0)
                        openBtn._themeRole = "primary"
                        card.openBtn = openBtn

                        local cTitle = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                        cTitle:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -6)
                        cTitle:SetPoint("RIGHT", openBtn, "LEFT", -10, 0)
                        cTitle:SetJustifyH("LEFT")
                        if cTitle.SetWordWrap then cTitle:SetWordWrap(false) end
                        if cTitle.SetMaxLines then cTitle:SetMaxLines(1) end
                        card.cTitle = cTitle

                        local cDesc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        cDesc:SetPoint("TOPLEFT", cTitle, "BOTTOMLEFT", 0, -3)
                        cDesc:SetPoint("RIGHT", openBtn, "LEFT", -10, 0)
                        cDesc:SetJustifyH("LEFT")
                        if cDesc.SetWordWrap then cDesc:SetWordWrap(false) end
                        if cDesc.SetMaxLines then cDesc:SetMaxLines(1) end
                        card.cDesc = cDesc

                        self.cardPool[idx] = card
                        table.insert(self.hubSubPanels, card)
                    end
                    card:SetHeight(cardH)
                    card:ClearAllPoints()
                    card:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -106 - (idx - 1) * cardStep)
                    card:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -106 - (idx - 1) * cardStep)
                    local slashHint = (item.slash and item.slash ~= "") and ("  |cff88ccff" .. tostring(item.slash) .. "|r") or ""
                    card.cTitle:SetText("|cffffd100" .. tostring(item.title) .. "|r" .. slashHint)
                    card.cDesc:SetText("|cffbbbbbb" .. tostring(item.desc or "") .. "|r")
                    FitHubBtnText(card.openBtn, tostring(item.btn or "Open"))
                    if NS and NS.Theme and type(NS.Theme.StyleButton) == "function" then
                        NS.Theme:StyleButton(card.openBtn, "primary", false, self)
                    end
                    card.openBtn:SetScript("OnClick", function()
                        LaunchMatrixCardInSharedSpot(item, f)
                    end)
                    card:Show()
                end
            end

            if NS and NS.Theme and type(NS.Theme.ApplySubPanel) == "function" and type(NS.Theme.GetCurrent) == "function" then
                local spec = NS.Theme:GetCurrent()
                for _, sp in ipairs(self.hubSubPanels) do
                    if sp:IsShown() then pcall(NS.Theme.ApplySubPanel, NS.Theme, sp, spec) end
                end
            end
        end

        f:SetScript("OnShow", function(self)
            if NS and type(NS.ApplySharedMatrixPosition) == "function" then
                NS:ApplySharedMatrixPosition(self)
            end
            local okR, errR = pcall(self.RefreshCards, self)
            if not okR and NS and NS.RecordError then
                NS:RecordError("MatricesHub:OnShow", errR)
            end
        end)

        if NS and NS.Theme then
            if type(NS.Theme.StyleButton) == "function" then
                NS.Theme:StyleButton(closeFoot, "secondary", false, f)
                NS.Theme:StyleButton(hubGuideBtn, "secondary", false, f)
                NS.Theme:StyleButton(backBtn, "secondary", false, f)
                for _, col in ipairs(f.overviewCols) do
                    NS.Theme:StyleButton(col.diveBtn, "primary", false, f)
                end
            end
            if type(NS.Theme.AttachSideTabs) == "function" then
                NS.Theme:AttachSideTabs(f, {
                    {
                        id = "all",
                        label = "All Categories Overview",
                        desc = "3-column dashboard across Professions, Economy & Progression matrices.",
                        icon = "Interface\\Icons\\INV_Misc_Book_09",
                        onClick = function() f:SetCategory("all") end,
                    },
                    {
                        id = "professions",
                        label = "Professions & Recipes",
                        desc = "Master Completionism, Vendors, Trainers, Quests, Drops, Books & Camp Blueprints.",
                        icon = "Interface\\Icons\\Trade_BlackSmithing",
                        onClick = function() f:SetCategory("professions") end,
                    },
                    {
                        id = "economy",
                        label = "Economy, Gold & Bags",
                        desc = "BoE Recipe Resale, Reagents Profit, Bag Upgrade Priority & Account Wealth.",
                        icon = "Interface\\Icons\\INV_Misc_Coin_02",
                        onClick = function() f:SetCategory("economy") end,
                    },
                    {
                        id = "progression",
                        label = "Progression, BiS & Graphs",
                        desc = "Wave Planner, Gantt Timeline, Stat Caps & Performance Graphs.",
                        icon = "Interface\\Icons\\INV_Helmet_03",
                        onClick = function() f:SetCategory("progression") end,
                    },
                }, { defaultId = "all", topOffset = 46, namePrefix = "WOWEngineMatricesHubSideTab" })
            end
            if type(NS.Theme.RegisterFrame) == "function" then
                NS.Theme:RegisterFrame(f, {
                    kind = "window",
                    headerBg = headerBg,
                    headerHeight = 44,
                    closeBtn = closeBtn,
                    titleFS = title,
                    bodyFS = sub,
                    subPanels = f.hubSubPanels,
                    onThemeChanged = function(frame)
                        if frame:IsShown() and type(frame.RefreshCards) == "function" then
                            pcall(frame.RefreshCards, frame)
                        end
                    end,
                })
            end
        end

        f._fullyBuilt = true
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(f)
    end
    if type(f.RefreshCards) == "function" then
        local okR, errR = pcall(f.RefreshCards, f)
        if not okR then
            if NS and NS.RecordError then NS:RecordError("MatricesHub:Refresh", errR) end
            if NS and NS.Print then NS:Print("|cffff4444Matrices Hub refresh error:|r " .. tostring(errR)) end
        end
    end
    f:Show()
    f:Raise()
    if NS.MaybeShowFirstOpenGuide then
        NS:MaybeShowFirstOpenGuide()
    end
end

function NS:ToggleMatricesHub(categoryOpt)
    local f = _G.WOWEngineMatricesHubFrame
    if f and f.IsShown and f:IsShown() and not categoryOpt then
        f:Hide()
    else
        NS:OpenMatricesHub(categoryOpt)
    end
end

-- Compact 2-Column Module-Aware Right-Click Quick Menu (rebuilt dynamically on OnShow; strictly HIGH strata)
local function ToggleMinimapQuickMenu(anchorBtn)
    local menu = _G.WOWEngineMinimapMenu
    if menu and menu:IsShown() then
        menu:Hide()
        return
    end

    if not menu then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        menu = CreateFrame("Frame", "WOWEngineMinimapMenu", UIParent, template)
        menu:SetSize(404, 300)
        menu:SetFrameStrata("HIGH")
        menu:SetToplevel(true)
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

        local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -9)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Quick Menu|r")

        local closeBtn = CreateFrame("Button", nil, menu, "UIPanelCloseButton")
        closeBtn:SetSize(22, 22)
        closeBtn:SetPoint("TOPRIGHT", -2, -2)
        closeBtn:SetScript("OnClick", function() menu:Hide() end)

        menu.hdrPool = {}
        menu.btnPool = {}

        function menu:RebuildSections()
            for _, h in ipairs(self.hdrPool) do h:Hide() end
            for _, b in ipairs(self.btnPool) do b:Hide() end

            local hasWaves = (NS.WavePlanner ~= nil) or (NS.WaveGantt ~= nil)
                or (type(_G.WOWEngineModules) == "table" and type(_G.WOWEngineModules["ForeverWaves"]) == "table" and _G.WOWEngineModules["ForeverWaves"].loaded == true)
            local hasSnuggies = (NS.Snuggies ~= nil) or (type(_G.Snuggies) == "table")
                or (NS.SleepingBagTracker ~= nil)
                or (type(_G.WOWEngineModules) == "table" and (type(_G.WOWEngineModules["Snuggies"]) == "table" or type(_G.WOWEngineModules["SleepingBagTracker"]) == "table"))
            local hasForeverPort = (NS.ForeverPort ~= nil) or (type(_G.ForeverPort) == "table")
                or (type(_G.WOWEngineModules) == "table" and type(_G.WOWEngineModules["ForeverPort"]) == "table")
            local hasForeverBarker = (NS.ForeverBarker ~= nil) or (type(_G.ForeverBarker) == "table")
                or (type(_G.WOWEngineModules) == "table" and type(_G.WOWEngineModules["ForeverBarker"]) == "table")
            local fsApi = NS.ForeverSense or _G.ForeverSense
                or (type(_G.WOWEngineModules) == "table" and type(_G.WOWEngineModules["ForeverSense"]) == "table" and _G.WOWEngineModules["ForeverSense"].api)
            local showForeverSense = (type(fsApi) == "table" and ((type(fsApi.IsEligible) == "function" and fsApi:IsEligible() == true) or (type(fsApi.IsDualGatherer) == "function" and fsApi:IsDualGatherer() == true)))
            local fcApi = NS.ForeverCrest or _G.ForeverCrest
                or (type(_G.WOWEngineModules) == "table" and type(_G.WOWEngineModules["ForeverCrest"]) == "table" and _G.WOWEngineModules["ForeverCrest"].api)
            local hasForeverCrest = (type(fcApi) == "table")
            local fnApi = NS.ForeverNemesis or _G.ForeverNemesis
                or (type(_G.WOWEngineModules) == "table" and type(_G.WOWEngineModules["ForeverNemesis"]) == "table" and _G.WOWEngineModules["ForeverNemesis"].api)
            local hasForeverNemesis = (type(fnApi) == "table")

            local leftSections = {
                {
                    header = "Core Suite",
                    items = {
                        { label = "Spreadsheets & Matrices", fn = function() if NS.ToggleMatricesHub then NS:ToggleMatricesHub() end end },
                        { label = "Tutorial Hub (? Guide)", fn = function() if NS.ShowGuide then NS:ShowGuide(1) end end },
                        { label = "Setup Wizard",     fn = function() SafeOpenOnboarding("show", 1) end },
                        { label = "AddOn Options",    fn = function() if NS.SettingsPanel and NS.SettingsPanel.Open then NS.SettingsPanel:Open() end end },
                        { label = "Switch UI Theme",  fn = function() if NS.Theme and NS.Theme.Toggle then NS.Theme:Toggle(true) end end },
                        { label = "Copy Bug Report",  fn = function() if NS.BugReporter and NS.BugReporter.Show then NS.BugReporter:Show() end end },
                    },
                },
            }
            if hasSnuggies then
                table.insert(leftSections, {
                    header = "Snuggies & Sleeping Bag",
                    items = {
                        { label = "Snuggies Hub", fn = function()
                            local api = NS.Snuggies or _G.Snuggies
                            if api and api.ToggleMainUI then api:ToggleMainUI() end
                        end },
                        { label = "Sleeping Bag (Lv14+)", fn = function()
                            if NS.WaveTracker and NS.WaveTracker.HandleSleepingBagSlash then
                                NS.WaveTracker:HandleSleepingBagSlash("")
                            elseif NS.SleepingBagTracker and NS.SleepingBagTracker.ToggleUI then
                                NS.SleepingBagTracker:ToggleUI()
                            end
                        end },
                    },
                })
            end
            if hasForeverPort then
                table.insert(leftSections, {
                    header = "ForeverPort Inn Network",
                    items = {
                        { label = "Mage Inn & Portal Network", fn = function()
                            local api = NS.ForeverPort or _G.ForeverPort
                            if api and api.ToggleMainUI then api:ToggleMainUI("network") end
                        end },
                        { label = "On-Call Inn Runners", fn = function()
                            local api = NS.ForeverPort or _G.ForeverPort
                            if api then
                                if api.RequestOnCallSync then api:RequestOnCallSync(false) end
                                if api.ToggleMainUI then api:ToggleMainUI("oncall") end
                            end
                        end },
                        { label = "ForeverPort Top-100 Stats", fn = function()
                            local api = NS.ForeverPort or _G.ForeverPort
                            if api and api.ToggleStatsUI then api:ToggleStatsUI() end
                        end },
                        { label = "Toggle Inn Host Mode", fn = function()
                            local api = NS.ForeverPort or _G.ForeverPort
                            if api and api.ToggleHosting then api:ToggleHosting() end
                        end },
                    },
                })
            end
            if hasForeverBarker then
                table.insert(leftSections, {
                    header = "ForeverBarker Market",
                    items = {
                        { label = "Crafter & Services Market", fn = function()
                            local api = NS.ForeverBarker or _G.ForeverBarker
                            if api and api.ToggleMainUI then api:ToggleMainUI() end
                        end },
                        { label = "ForeverBarker Top-100", fn = function()
                            local api = NS.ForeverBarker or _G.ForeverBarker
                            if api and api.ToggleStatsUI then api:ToggleStatsUI() end
                        end },
                        { label = "Toggle Barker Mode", fn = function()
                            local api = NS.ForeverBarker or _G.ForeverBarker
                            if api and api.ToggleBarking then api:ToggleBarking() end
                        end },
                    },
                })
            end
            table.insert(leftSections, {
                header = "Minimap Controls",
                items = {
                    { label = "Lock / Unlock Minimap", fn = function()
                        NS:EnsureDB()
                        WOWEngineDB.minimapLock = not WOWEngineDB.minimapLock
                        NS:Print("Minimap button " .. (WOWEngineDB.minimapLock and "|cffffd100Locked|r." or "|cff00ff00Unlocked|r (drag to move)."))
                    end },
                    { label = "Hide Minimap Button", fn = function()
                        if SlashCmdList and type(SlashCmdList["WOWENGINEHELP"]) == "function" then
                            SlashCmdList["WOWENGINEHELP"]("minimap")
                        end
                    end },
                },
            })

            local rightSections = {}
            if hasWaves then
                table.insert(rightSections, {
                    header = "ForeverWaves Planner",
                    items = {
                        { label = "Wave Planner 2.0",       fn = function() if NS.WaveTracker and NS.WaveTracker.ShowUI then NS.WaveTracker:ShowUI("groups") end end },
                        { label = "Wave Gantt Chart",       fn = function() if NS.WaveGantt and NS.WaveGantt.Toggle then NS.WaveGantt:Toggle() end end },
                        { label = "Wave Plan Wizard",       fn = function() if NS.WavePlanner and NS.WavePlanner.OpenPlanWizard then NS.WavePlanner:OpenPlanWizard() end end },
                        { label = "Manage Wave Alts",       fn = function() if NS.WaveTracker and NS.WaveTracker.OpenManageAltsPopup then NS.WaveTracker:OpenManageAltsPopup() end end },
                        { label = "Toggle Questie Heading", fn = function()
                            if SlashCmdList and type(SlashCmdList["WOWENGINEHELP"]) == "function" then
                                SlashCmdList["WOWENGINEHELP"]("dock")
                            end
                        end },
                    },
                })
            end
            table.insert(rightSections, {
                header = "Recipes & Map Pins",
                items = {
                    { label = "Map Pins & Range", fn = function() if NS.MapPins and NS.MapPins.ToggleControlWindow then NS.MapPins:ToggleControlWindow() end end },
                    { label = "Alerts / Mutes",   fn = function() if NS.Mutes and NS.Mutes.OpenMutedManager then NS.Mutes:OpenMutedManager() end end },
                },
            })
            table.insert(rightSections, {
                header = "Mail, Bags & Builds",
                items = {
                    { label = "Stage Mail / Sort Bags", fn = function()
                        if (NS.MailRouter and NS.MailRouter.isMailboxOpen) or (MailFrame and MailFrame:IsShown()) then
                            if NS.MailRouter and NS.MailRouter.StageNextBatch then NS.MailRouter:StageNextBatch(nil) end
                        elseif (NS.BankSorter and NS.BankSorter.isBankOpen) or (BankFrame and BankFrame:IsShown()) then
                            if NS.BankSorter and NS.BankSorter.RunSort then NS.BankSorter:RunSort("bank") end
                        elseif NS.BankSorter and NS.BankSorter.RunSort then
                            NS.BankSorter:RunSort("bags")
                        end
                    end },
                    { label = "Stage AH / DE BoEs",  fn = function() if NS.MailRouter and NS.MailRouter.StageBoEsOnly then NS.MailRouter:StageBoEsOnly() end end },
                    { label = "Guild Bank Sorter",   fn = function() if NS.GuildBankSorter and NS.GuildBankSorter.ToggleConfigWindow then NS.GuildBankSorter:ToggleConfigWindow() end end },
                    { label = "Specialty Gear Guard", fn = function() if NS.SpecialtyGearGuard and NS.SpecialtyGearGuard.ToggleManagerWindow then NS.SpecialtyGearGuard:ToggleManagerWindow() end end },
                    { label = "Icon Search & Sort",  fn = function() if NS.IconPickerSearch and NS.IconPickerSearch.ToggleStandalone then NS.IconPickerSearch:ToggleStandalone() end end },
                    { label = "Stat Caps & Targets", fn = function() if NS.StatCapsUI and NS.StatCapsUI.Toggle then NS.StatCapsUI:Toggle() end end },
                    { label = "Dungeon BiS Tracker", fn = function() if NS.DungeonBisTracker and NS.DungeonBisTracker.Toggle then NS.DungeonBisTracker:Toggle() end end },
                    { label = "Plan Builder",        fn = function() if NS.PlanBuilder and NS.PlanBuilder.Show then NS.PlanBuilder:Show() end end },
                    { label = "HUD Counters",        fn = function() if NS.PerformanceTracker and NS.PerformanceTracker.OpenHUDManager then NS.PerformanceTracker:OpenHUDManager() end end },
                },
            })
            if showForeverSense then
                table.insert(rightSections, {
                    header = "ForeverSense (Trackers)",
                    items = {
                        { label = "ForeverSense Settings", fn = function()
                            if fsApi and fsApi.ToggleSettingsFrame then fsApi:ToggleSettingsFrame() end
                        end },
                        { label = "Pause / Resume Auto-Cycle", fn = function()
                            if fsApi and fsApi.TogglePause then fsApi:TogglePause(false) end
                        end },
                    },
                })
            end
            if hasForeverCrest then
                table.insert(rightSections, {
                    header = "ForeverCrest (Lordaeron)",
                    items = {
                        { label = "Crest Settings / 5-Spot HUD", fn = function()
                            if fcApi and fcApi.ToggleSettingsFrame then fcApi:ToggleSettingsFrame() end
                        end },
                        { label = "Test Crest Alert (/fc test)", fn = function()
                            if fcApi and fcApi.TriggerTestPreview then fcApi:TriggerTestPreview() end
                        end },
                    },
                })
            end
            if hasForeverNemesis then
                table.insert(rightSections, {
                    header = "ForeverNemesis (PvP)",
                    items = {
                        { label = "Nemesis Ledger & Scanner", fn = function()
                            if fnApi and fnApi.ToggleMainUI then fnApi:ToggleMainUI() end
                        end },
                        { label = "Toggle Auto-Scanner", fn = function()
                            if fnApi and fnApi.ToggleScanner then fnApi:ToggleScanner(false) end
                        end },
                        { label = "Test Scanner Alert (/fn test)", fn = function()
                            if fnApi and fnApi.TriggerTestPreview then fnApi:TriggerTestPreview() end
                        end },
                    },
                })
            end

            local hUsed, bUsed = 0, 0
            local function renderColumn(sections, colX)
                local y = -32
                for _, sec in ipairs(sections) do
                    hUsed = hUsed + 1
                    local hdr = self.hdrPool[hUsed]
                    if not hdr then
                        hdr = self:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                        hdr:SetWidth(186)
                        hdr:SetJustifyH("LEFT")
                        self.hdrPool[hUsed] = hdr
                    end
                    hdr:ClearAllPoints()
                    hdr:SetPoint("TOPLEFT", self, "TOPLEFT", colX, y)
                    hdr:SetText("|cffffd100" .. tostring(sec.header) .. "|r")
                    hdr:Show()
                    y = y - 16
                    for _, act in ipairs(sec.items) do
                        bUsed = bUsed + 1
                        local b = self.btnPool[bUsed]
                        if not b then
                            b = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
                            b:SetSize(186, 21)
                            self.btnPool[bUsed] = b
                        end
                        b:ClearAllPoints()
                        b:SetPoint("TOPLEFT", self, "TOPLEFT", colX, y)
                        FitHubBtnText(b, act.label)
                        b:SetScript("OnClick", function()
                            menu:Hide()
                            local ok, err = pcall(act.fn)
                            if not ok then
                                if NS.RecordError then NS:RecordError("MinimapMenu", err) end
                                NS:Print("|cffff4444Quick Menu error:|r " .. tostring(err))
                            end
                        end)
                        b:Show()
                        y = y - 23
                    end
                    y = y - 6
                end
                return math.abs(y)
            end

            local leftH = renderColumn(leftSections, 10)
            local rightH = renderColumn(rightSections, 208)
            self:SetSize(404, math.max(leftH, rightH) + 8)
        end

        menu:SetScript("OnShow", function(self)
            pcall(self.RebuildSections, self)
        end)
    end

    if type(menu.RebuildSections) == "function" then
        pcall(menu.RebuildSections, menu)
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
        bg:SetTexture("Interface\\AddOns\\WOWEngine\\Media\\IB-CFR-ROUND")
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
            GameTooltip:AddLine("|cffffffffRight-Click:|r Open Module-Aware Quick Menu", 0.85, 0.85, 0.85)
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

    -- Register WOWEngine as Tier-3 Suite Host in _G.IllusoryBiasHub (absorbs standalone minimap icons cleanly)
    if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RegisterHost) == "function" then
        _G.IllusoryBiasHub:RegisterHost({
            id = "WOWEngine",
            isLoaded = function() return true end,
            allowSeparateIcons = function()
                return type(WOWEngineDB) == "table" and WOWEngineDB.allowSeparateStandaloneMinimapIcons == true
            end,
            refreshHostButton = function()
                if mm and mm.UpdatePosition then mm.UpdatePosition() end
            end,
        })
    end
end

-- ============================================================
-- FU-058: RECOMMENDED 4-ADDON SYNERGY & CURSEFORGE LINKS POPUP
-- Dual-theme aware, zero runtime HTTP, 100% Blizzard TOS compliant.
-- ============================================================
function NS:OpenCompanionDependenciesWindow()
    local f = _G.WOWEngineCompanionDepsFrame
    if not f then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", "WOWEngineCompanionDepsFrame", UIParent, template)
        f:SetSize(564, 466)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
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
                f:SetBackdropColor(0.04, 0.09, 0.19, 0.98)
                f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineCompanionDepsFrame")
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
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Recommended Companion Addons|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        f.subText = sub

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, { kind = "window", headerBg = headerBg, headerHeight = 44, closeBtn = closeBtn, titleFS = title })
        end

        f.cards = {}
        for i = 1, 4 do
            local card = CreateFrame("Frame", nil, f, template)
            card:SetSize(536, 86)
            card:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -56 - (i - 1) * 92)
            if card.SetBackdrop then
                pcall(function()
                    card:SetBackdrop({
                        bgFile = "Interface\\Buttons\\WHITE8x8",
                        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                        tile = true, tileSize = 16, edgeSize = 10,
                        insets = { left = 2, right = 2, top = 2, bottom = 2 },
                    })
                    card:SetBackdropColor(0.06, 0.12, 0.24, 0.88)
                    card:SetBackdropBorderColor(0.35, 0.55, 0.85, 0.75)
                end)
            end

            local nameFS = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            nameFS:SetPoint("TOPLEFT", 10, -8)
            nameFS:SetJustifyH("LEFT")
            card.nameFS = nameFS

            local statusFS = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            statusFS:SetPoint("TOPRIGHT", -10, -9)
            statusFS:SetJustifyH("RIGHT")
            card.statusFS = statusFS

            local impactFS = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            impactFS:SetPoint("TOPLEFT", nameFS, "BOTTOMLEFT", 0, -4)
            impactFS:SetWidth(514)
            impactFS:SetJustifyH("LEFT")
            card.impactFS = impactFS

            local urlLbl = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            urlLbl:SetPoint("BOTTOMLEFT", 10, 9)
            urlLbl:SetText("|cff88ccffCurseForge (Ctrl+C):|r")

            local eb = CreateFrame("EditBox", nil, card, "InputBoxTemplate")
            eb:SetSize(386, 20)
            eb:SetPoint("LEFT", urlLbl, "RIGHT", 8, 0)
            eb:SetAutoFocus(false)
            eb:SetFontObject("ChatFontSmall")
            eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
            eb:SetScript("OnMouseUp", function(self) self:HighlightText() end)
            eb:SetScript("OnTextChanged", function(self, userInput)
                if userInput and self.lockedUrl then
                    self:SetText(self.lockedUrl)
                    self:HighlightText()
                end
            end)
            card.urlBox = eb

            f.cards[i] = card
        end

        local foot = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        foot:SetPoint("BOTTOMLEFT", 16, 16)
        foot:SetWidth(420)
        foot:SetJustifyH("LEFT")
        foot:SetText("|cffaaaaaaClick any URL box and press Ctrl+C to copy. Open CurseForge app or browser to install, then /reload.|r")

        local okBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        okBtn:SetSize(88, 22)
        okBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        okBtn:SetText("Close")
        okBtn:SetScript("OnClick", function() f:Hide() end)
    end

    local entries, missingEntries, installedCnt, totalCnt = NS:GetCompanionAddonDetails()
    if #missingEntries == 0 then
        f.subText:SetText(string.format("|cff00ff88All %d/%d recommended companion addons are installed & active!|r", installedCnt, totalCnt))
    else
        f.subText:SetText(string.format("|cffffb300%d/%d connected — %d missing.|r Install missing addons below for full Mail Sorter, AH & Wave accuracy.", installedCnt, totalCnt, #missingEntries))
    end

    for idx, row in ipairs(entries) do
        local card = f.cards[idx]
        if card then
            card.nameFS:SetText("|cffffd100" .. tostring(row.name) .. "|r")
            if row.installed then
                card.statusFS:SetText("|cff00ff00Connected|r")
                if card.SetBackdropBorderColor then
                    pcall(card.SetBackdropBorderColor, card, 0.2, 0.75, 0.35, 0.85)
                end
            else
                card.statusFS:SetText("|cffff5555Missing / Disabled|r")
                if card.SetBackdropBorderColor then
                    pcall(card.SetBackdropBorderColor, card, 0.95, 0.55, 0.15, 0.95)
                end
            end
            card.impactFS:SetText(tostring(row.impact or ""))
            card.urlBox.lockedUrl = row.curseUrl
            card.urlBox:SetText(row.curseUrl or "")
            card.urlBox:SetCursorPosition(0)
        end
    end

    f:Show()
    f:Raise()
end

-- ============================================================================
-- FU-107: Unified 5-Step WOWEngine Core Tutorial Hub (HIGH Strata, Dual Theme)
-- Step 5 includes 1-click launchers into Snuggies, ForeverWaves, ForeverPort &
-- ForeverBarker standalone/embedded guides!
-- ============================================================================

local CORE_GUIDE_STEPS = {
    {
        title = "Welcome, Quick Menu & Dual Themes",
        heading = "|cff00aeff1. Welcome to WOWEngine (WoW: Forever 1.60.1)|r",
        body = "WOWEngine is your all-in-one modular WoW: Forever companion suite:\n\n"
            .. "|cfff5a623- Minimap Quick Menu:|r Right-click the round WOWEngine minimap emblem anytime to jump cleanly to Spreadsheets & Matrices, Mail, Wave Planner, Snuggies, ForeverPort & ForeverBarker.\n"
            .. "|cff4cff88- Dual Live Themes:|r Switch instantly between IllusoryBias Navy & Gold and Standard WoW (/he theme) with zero /reload required.\n\n"
            .. "Re-open this Tutorial Hub anytime with |cfff5a623/he guide|r, |cfff5a623/we guide|r, or |cfff5a623/he tutorial|r!",
    },
    {
        title = "Smart Auto-Mail & 48-Slot Bank / Bag Matrix",
        heading = "|cff4cff882. Smart Auto-Mail & Bag Upgrade Priority Matrix|r",
        body = "Keep all 18 alts supplied with zero spreadsheets:\n\n"
            .. "|cff00aeff- 1-Click Mailbox Staging:|r Open any mailbox to stage mats, Cooking/Fishing/First Aid items, Lockboxes (highest Lockpick Rogue or Bank Alt), and BoE Bag upgrades automatically.\n"
            .. "|cfff5a623- 48-Slot Bank Vault & Bags Matrix:|r Tracks inventory + purchased Bank slots (B1-B8) and routes standard, reagent, profession, and quiver upgrades to the highest-level alt who needs them!",
    },
    {
        title = "Live Recipe Alerts, Completionist Matrix & Camps",
        heading = "|cfff5a6233. Live Vendor/Trainer Alerts, Master Matrix & Camps|r",
        body = "Never walk past an unlearned WoW: Forever recipe again:\n\n"
            .. "|cff4cff88- Proximity Vendor & Trainer Alerts:|r Pops live notifications when near an unlearned recipe vendor (with red/green rep & skill checks!) or trainable skill, plus event/holiday tags.\n"
            .. "|cff00aeff- Master Completionist & Camp Blueprints:|r Open Spreadsheets & Matrices (/he matrices) to audit all 12 professions across your roster or browse all verified Forever Camp Features (/he camp)!",
    },
    {
        title = "Live 1.60.1 Stat Caps, PvE/PvP BiS & Talent Trees",
        heading = "|cff00aeff4. Live 1.60.1 Stat Caps, PvE/PvP BiS & Talents|r",
        body = "Built exclusively for WoW: Forever 1.60.1 (all 9 classes, 50 builds verified):\n\n"
            .. "|cfff5a623- Stat Caps & Full Bracket BiS (/he stats):|r Live hit/crit/spell-pen cap readouts, PvE & PvP BiS tables, and bracket progression.\n"
            .. "|cff4cff88- 7x4 Talent Advisor & Spec Reference (/he ref):|r Highlights your exact next talent point with full 1.60.1 tree rules and class reference sheets.",
    },
    {
        title = "Bundled Module Tutorials (1-Click Launchers!)",
        heading = "|cfff5a6235. Launch Any Module Tutorial in 1 Click|r",
        body = "WOWEngine bundles 6 modular companion addons (each also available standalone on CurseForge with zero conflicts). Click any button below to open its interactive walkthrough:",
    },
}

local function CloseCoreGuide(f, saveCheck)
    if not f then return end
    if saveCheck and f.cbDontShow and f.cbDontShow:GetChecked() == true then
        NS:EnsureDB()
        WOWEngineDB.coreGuideSeen = true
    end
    f:Hide()
end

local function OpenModuleGuide(modKey, globalKey, nsKey, fallbackSlash)
    local api = (type(_G[globalKey]) == "table" and _G[globalKey])
        or (NS and type(NS[nsKey]) == "table" and NS[nsKey])
        or (type(_G.WOWEngineModules) == "table" and type(_G.WOWEngineModules[modKey]) == "table" and _G.WOWEngineModules[modKey].api)
    if type(api) == "table" and type(api.ShowGuide) == "function" then
        pcall(api.ShowGuide, api, 1, true)
        return true
    end
    if modKey == "ForeverWaves" and NS.WaveGantt and type(NS.WaveGantt.ShowGuide) == "function" then
        pcall(NS.WaveGantt.ShowGuide, NS.WaveGantt, 1, true)
        return true
    end
    NS:Print("|cffff9900" .. tostring(modKey) .. " module is currently disabled.|r Enable it in AddOns or run |cffffd100" .. tostring(fallbackSlash) .. "|r.")
    return false
end

function NS:EnsureCoreGuideFrame()
    if NS.coreGuideFrame then return NS.coreGuideFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineGuideFrame", UIParent, template)
    f:SetSize(560, 398)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)

    if f.SetBackdrop then
        pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.04, 0.09, 0.19, 0.98)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
    end
    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEngineGuideFrame")
    end

    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(46)
    if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -10)
    title:SetWidth(490)
    title:SetJustifyH("LEFT")
    title:SetText("|cff00aeffWOWEngine|r |cfff5a623Core Tutorial Hub|r |cff8aa2bc(v" .. tostring(NS.Version or "1.62.0") .. ")|r")

    local stepSub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepSub:SetPoint("TOPLEFT", 16, -31)
    stepSub:SetWidth(490)
    stepSub:SetJustifyH("LEFT")
    f.stepSub = stepSub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() CloseCoreGuide(f, true) end)

    -- 5 Progress Pips across 14..546 (5 x 100px, 8px gaps)
    f.pips = {}
    for i = 1, 5 do
        local pip = f:CreateTexture(nil, "ARTWORK")
        pip:SetSize(100, 6)
        pip:SetPoint("TOPLEFT", 14 + (i - 1) * 108, -56)
        if pip.SetColorTexture then pip:SetColorTexture(0.18, 0.32, 0.48, 0.65) end
        f.pips[i] = pip
    end

    -- Content Panel (532 x 244 at y = -70..-314)
    local panel = CreateFrame("Frame", nil, f, template)
    panel:SetPoint("TOPLEFT", 14, -70)
    panel:SetPoint("BOTTOMRIGHT", -14, 84)
    if panel.SetBackdrop then
        pcall(function()
            panel:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 10,
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            panel:SetBackdropColor(0.06, 0.14, 0.26, 0.88)
            panel:SetBackdropBorderColor(0.18, 0.44, 0.68, 0.90)
        end)
    end
    f.panel = panel

    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 14, -12)
    heading:SetWidth(504)
    heading:SetJustifyH("LEFT")
    f.heading = heading

    local body = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 14, -40)
    body:SetWidth(504)
    body:SetHeight(152)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    f.body = body

    -- Step 4 Spec Guide Launcher (y = -202, h = 26)
    local btnSpecRef = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnSpecRef:SetSize(200, 26)
    btnSpecRef:SetPoint("TOPLEFT", 14, -202)
    btnSpecRef:SetText("|cff00aeffOpen Class Spec Reference|r")
    btnSpecRef:SetScript("OnClick", function()
        CloseCoreGuide(f, true)
        if NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
            pcall(function() NS.GuideReferenceUI:Toggle() end)
        end
    end)
    f.btnSpecRef = btnSpecRef

    local btnStatCaps = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnStatCaps:SetSize(180, 26)
    btnStatCaps:SetPoint("TOPLEFT", 224, -202)
    btnStatCaps:SetText("|cfff5a623Open Stat Caps & BiS|r")
    btnStatCaps:SetScript("OnClick", function()
        CloseCoreGuide(f, true)
        if NS.StatCapsUI and NS.StatCapsUI.Toggle then
            pcall(function() NS.StatCapsUI:Toggle() end)
        end
    end)
    f.btnStatCaps = btnStatCaps

    -- Step 5: 7 Bundled Module 1-Click Tutorial Launchers (clean 2x4 grid, y = -96, -124, -152, -180)
    local modLaunchDefs = {
        { x = 14,  y = -96,  label = "|cfff5a623Snuggies Guide|r (Camp & Bag)",    fn = function() OpenModuleGuide("Snuggies", "Snuggies", "Snuggies", "/snuggies guide") end },
        { x = 270, y = -96,  label = "|cff00aeffForeverWaves Guide|r (Gantt)",     fn = function() OpenModuleGuide("ForeverWaves", "ForeverWaves", "WaveGantt", "/fw guide") end },
        { x = 14,  y = -124, label = "|cff4cff88ForeverPort Guide|r (Inns/OnCall)",fn = function() OpenModuleGuide("ForeverPort", "ForeverPort", "ForeverPort", "/fp guide") end },
        { x = 270, y = -124, label = "|cffc084fcForeverBarker Guide|r (Crafters)", fn = function() OpenModuleGuide("ForeverBarker", "ForeverBarker", "ForeverBarker", "/fb guide") end },
        { x = 14,  y = -152, label = "|cff4cff88ForeverSense Guide|r (Trackers)",  fn = function() OpenModuleGuide("ForeverSense", "ForeverSense", "ForeverSense", "/fs guide") end },
        { x = 270, y = -152, label = "|cfff5a623ForeverCrest Guide|r (Lordaeron)", fn = function() OpenModuleGuide("ForeverCrest", "ForeverCrest", "ForeverCrest", "/fc guide") end },
        { x = 14,  y = -180, label = "|cffff4d4dForeverNemesis Guide|r (PvP Scan)",fn = function() OpenModuleGuide("ForeverNemesis", "ForeverNemesis", "ForeverNemesis", "/fn guide") end },
    }
    f.modBtns = {}
    for i, md in ipairs(modLaunchDefs) do
        local mb = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        mb:SetSize(246, 24)
        mb:SetPoint("TOPLEFT", md.x, md.y)
        mb:SetText(md.label)
        mb:SetScript("OnClick", md.fn)
        f.modBtns[i] = mb
    end

    local modHint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    modHint:SetPoint("TOPLEFT", 14, -212)
    modHint:SetWidth(504)
    modHint:SetJustifyH("LEFT")
    modHint:SetText("Tip: Also open guides anytime via /snuggies, /fw, /fp, /fb, /fs, /fc, or /fn guide!")
    f.modHint = modHint

    -- Footer Row A: Don't show automatically + Step Counter
    local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 12, -322)
    local cbTxt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbTxt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    cbTxt:SetText("Don't show automatically again")
    cb:SetScript("OnClick", function(selfCb)
        NS:EnsureDB()
        WOWEngineDB.coreGuideSeen = (selfCb:GetChecked() == true)
    end)
    f.cbDontShow = cb

    local counter = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    counter:SetPoint("TOPRIGHT", -16, -327)
    counter:SetWidth(96)
    counter:SetJustifyH("RIGHT")
    f.counter = counter

    -- Footer Row B: Skip | < Back | Next > / Finish
    local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    skipBtn:SetSize(84, 24)
    skipBtn:SetPoint("TOPLEFT", 14, -356)
    skipBtn:SetText("Skip")
    skipBtn:SetScript("OnClick", function() CloseCoreGuide(f, true) end)

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(96, 24)
    backBtn:SetPoint("TOPLEFT", 342, -356)
    backBtn:SetText("< Back")
    backBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur > 1 then f._step = cur - 1; NS:RefreshCoreGuideStep() end
    end)
    f.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(100, 24)
    nextBtn:SetPoint("TOPLEFT", 446, -356)
    nextBtn:SetText("Next >")
    nextBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur < #CORE_GUIDE_STEPS then f._step = cur + 1; NS:RefreshCoreGuideStep() else CloseCoreGuide(f, true) end
    end)
    f.nextBtn = nextBtn

    if NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, { kind = "window", closeBtn = closeBtn, titleFS = title, headerBg = headerBg })
    end

    f._step = 1
    f:Hide()
    NS.coreGuideFrame = f
    return f
end

function NS:RefreshCoreGuideStep()
    local f = NS.coreGuideFrame
    if not f then return end
    local step = math.max(1, math.min(#CORE_GUIDE_STEPS, tonumber(f._step) or 1))
    f._step = step
    local info = CORE_GUIDE_STEPS[step]
    f.stepSub:SetText(string.format("Step %d of %d -- %s", step, #CORE_GUIDE_STEPS, tostring(info.title)))
    f.counter:SetText(string.format("|cfff5a623Step %d of %d|r", step, #CORE_GUIDE_STEPS))
    f.heading:SetText(info.heading)
    f.body:SetText(info.body)
    for i = 1, #CORE_GUIDE_STEPS do
        if f.pips[i] and f.pips[i].SetColorTexture then
            if i <= step then
                f.pips[i]:SetColorTexture(0.96, 0.65, 0.14, 0.95)
            else
                f.pips[i]:SetColorTexture(0.18, 0.32, 0.48, 0.55)
            end
        end
    end
    f.btnSpecRef:SetShown(step == 4)
    f.btnStatCaps:SetShown(step == 4)
    for i = 1, #f.modBtns do
        f.modBtns[i]:SetShown(step == 5)
    end
    f.modHint:SetShown(step == 5)
    f.backBtn:SetEnabled(step > 1)
    f.nextBtn:SetText((step < #CORE_GUIDE_STEPS) and "Next >" or "Finish")
end

function NS:ShowGuide(stepNum, isManual)
    if (isManual == false) and InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local f = NS:EnsureCoreGuideFrame()
    f._step = math.max(1, math.min(#CORE_GUIDE_STEPS, tonumber(stepNum) or 1))
    f.cbDontShow:SetChecked(true)
    NS:RefreshCoreGuideStep()
    f:Show()
    if f.Raise then pcall(function() f:Raise() end) end
end
NS.ShowTutorial = NS.ShowGuide

function NS:MaybeShowFirstOpenGuide()
    if NS._coreGuideAutoShownThisSession then return end
    NS:EnsureDB()
    if WOWEngineDB.coreGuideSeen == true then return end
    NS._coreGuideAutoShownThisSession = true
    NS:ShowGuide(1, false)
end

-- Auto-wire WaveGantt matrix mutual exclusion, shared screen anchor & switcher when ForeverWaves/WOWEngine_Waves loads
local function InitWaveGanttMatrixWatcher()
    NS:EnsureWaveGanttMatrixHook()
    local wgWatch = CreateFrame("Frame")
    pcall(wgWatch.RegisterEvent, wgWatch, "ADDON_LOADED")
    pcall(wgWatch.RegisterEvent, wgWatch, "PLAYER_LOGIN")
    wgWatch:SetScript("OnEvent", function()
        NS:EnsureWaveGanttMatrixHook()
    end)
end
InitWaveGanttMatrixWatcher()
