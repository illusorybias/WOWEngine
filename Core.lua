local addonName, NS = ...
_G.WOWEngine = NS
_G.WOWEngineNS = NS

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

NS.FALLBACK_VERSION = "1.71.1.01"
NS.PACKAGER_VERSION = "1.71.1.01"
NS.VERSION = NS.FALLBACK_VERSION
NS.Version = NS.FALLBACK_VERSION
NS.Brand = "IllusoryBias"
NS.Modules = {}
NS.subAddonLoaded = NS.subAddonLoaded or {}

-- Universal zero-conflict standalone <-> WOWEngine module registry (backwards-compatible with _G.SnuggiesLoaded)
_G.WOWEngineModules = _G.WOWEngineModules or {}

function NS:RegisterSuiteModule(id, descriptor)
    if type(id) ~= "string" or id == "" then return nil end
    _G.WOWEngineModules = _G.WOWEngineModules or {}
    local existing = _G.WOWEngineModules[id]
    if type(existing) == "table" and existing.standalone and type(existing.attachWOWEngine) == "function" then
        pcall(existing.attachWOWEngine, NS)
        NS.Modules[id] = existing.api or existing
        return existing
    end
    local entry = type(descriptor) == "table" and descriptor or { api = descriptor }
    entry.id = id
    entry.version = entry.version or NS.Version
    entry.owner = entry.owner or (entry.standalone and "standalone" or "WOWEngine")
    _G.WOWEngineModules[id] = entry
    NS.Modules[id] = entry.api or entry
    return entry
end

function NS:GetSuiteModule(id)
    if type(_G.WOWEngineModules) == "table" and _G.WOWEngineModules[id] then
        return _G.WOWEngineModules[id]
    end
    return NS.Modules and NS.Modules[id] or nil
end

-- ERR-092: Live seasonal/holiday auto-detection so active WoW: Forever events
-- (e.g. Feast of Winter Veil Dec 15 - Jan 2, Lunar Festival Jan 18 - Feb 20)
-- automatically surface vendor alerts, map pins & matrix badges during the live holiday
-- while staying quiet out-of-season unless WOWEngineDB.showEventRecipes is opted in.
local function GetCurrentMonthDay()
    if type(C_DateAndTime) == "table" and type(C_DateAndTime.GetCurrentCalendarTime) == "function" then
        local ok, ct = pcall(C_DateAndTime.GetCurrentCalendarTime)
        if ok and type(ct) == "table" and tonumber(ct.month) and tonumber(ct.monthDay) then
            return tonumber(ct.month), tonumber(ct.monthDay)
        end
    end
    if type(date) == "function" then
        local ok, dt = pcall(date, "*t")
        if ok and type(dt) == "table" and tonumber(dt.month) and tonumber(dt.day) then
            return tonumber(dt.month), tonumber(dt.day)
        end
    end
    return nil, nil
end

function NS:IsSeasonalEventActive(eventName)
    if type(eventName) ~= "string" or eventName == "" then return false end
    local m, d = GetCurrentMonthDay()
    if not m or not d then return false end
    local low = string.lower(eventName)
    if string.find(low, "winter veil", 1, true) then
        return (m == 12 and d >= 15) or (m == 1 and d <= 2)
    elseif string.find(low, "lunar festival", 1, true) then
        return (m == 1 and d >= 18) or (m == 2 and d <= 20)
    elseif string.find(low, "love is in the air", 1, true) then
        return (m == 2 and d >= 7 and d <= 24)
    elseif string.find(low, "noblegarden", 1, true) then
        return (m == 4)
    elseif string.find(low, "midsummer", 1, true) then
        return (m == 6 and d >= 20) or (m == 7 and d <= 6)
    elseif string.find(low, "hallow", 1, true) then
        return (m == 10 and d >= 18) or (m == 11 and d <= 2)
    elseif string.find(low, "pilgrim", 1, true) then
        return (m == 11 and d >= 20 and d <= 30)
    end
    return false
end

function NS:IsSeasonalEventAllowed(eventName)
    if type(eventName) ~= "string" or eventName == "" then return true end
    if type(WOWEngineDB) == "table" and WOWEngineDB.showEventRecipes == true then
        return true
    end
    return self:IsSeasonalEventActive(eventName)
end

-- Clean 6-row core routing categories (matches the simple v1.3.5 layout)
NS.CATEGORIES = {
    { key = "Herb",          label = "Herbs / Alchemy" },
    { key = "Enchanting",    label = "Enchanting Mats" },
    { key = "Ore",           label = "Ore / Stone / Bars" },
    { key = "Leather",       label = "Leather / Hides" },
    { key = "Cloth",         label = "Cloth / Tailoring" },
    { key = "Cooking",       label = "Cooking / Food Mats" },
    { key = "DisenchantBoE", label = "AH / Disenchantable BoEs" },
    { key = "BankAlt",       label = "BoEs / Bank Vault" },
}

local LEGACY_PLACEHOLDERS = {
    ["illusorybias mageherbench"] = true,
    ["illusorybias warmineng"] = true,
    ["illusorybias rogueleathskin"] = true,
    ["illusorybias priesttailench"] = true,
    ["illusorybias bankvault"] = true,
}

local CLASS_SHORT = {
    ["WARRIOR"] = "war", ["PALADIN"] = "pal", ["HUNTER"] = "hunt",
    ["ROGUE"] = "rog", ["PRIEST"] = "pri", ["DEATHKNIGHT"] = "dk",
    ["SHAMAN"] = "sha", ["MAGE"] = "mage", ["WARLOCK"] = "lock",
    ["MONK"] = "monk", ["DRUID"] = "dru", ["DEMONHUNTER"] = "dh",
    ["EVOKER"] = "evo",
}

local PROF_SHORT = {
    ["Herbalism"] = "herb", ["Alchemy"] = "alch", ["Enchanting"] = "ench",
    ["Mining"] = "min", ["Blacksmithing"] = "bs", ["Engineering"] = "eng",
    ["Jewelcrafting"] = "jc", ["Leatherworking"] = "lw", ["Skinning"] = "skin",
    ["Tailoring"] = "tail", ["Inscription"] = "insc",
}

function NS:SuggestDerivativeName(classToken, prof1, prof2)
    local base = (WOWEngineDB and WOWEngineDB.brandHandle) or "Illusorybias"
    local c = CLASS_SHORT[string.upper(classToken or "")] or string.lower(string.sub(classToken or "alt", 1, 4))
    local p1 = PROF_SHORT[prof1 or ""] or ""
    local p2 = PROF_SHORT[prof2 or ""] or ""
    local suffix = c .. p1 .. p2
    if suffix == "" then suffix = "alt" end
    return base .. " " .. suffix
end

function NS:RegisterModule(modName, modData)
    NS.Modules[modName] = modData
end

-- Unified Faction Profile (replaces separate HordeEngine & AllianceEngine addons)
function NS:GetFactionProfile()
    local _, faction = NS:GetContextKeys()
    if faction == "Horde" then
        return {
            faction = "Horde",
            suiteName = "Horde 5-Wave Suite",
            plan = "18-Character / 27-Spec / 5-Wave Horde (WoW: Forever 1.60.1)",
            defaultWaves = {
                { wave = 1, name = "Wave 1 (Starter & Hubs)",   targetLevel = 15 },
                { wave = 2, name = "Wave 2 (Journeyman & Lv25)",targetLevel = 25 },
                { wave = 3, name = "Wave 3 (Artisan & Mount)",  targetLevel = 40 },
                { wave = 4, name = "Wave 4 (Experienced Lv50)", targetLevel = 50 },
                { wave = 5, name = "Wave 5 (Endgame Cap Lv60)", targetLevel = 60 },
            },
        }
    elseif faction == "Alliance" then
        return {
            faction = "Alliance",
            suiteName = "Alliance 5-Wave Suite",
            plan = "18-Character / 27-Spec / 5-Wave Alliance (WoW: Forever 1.60.1)",
            defaultWaves = {
                { wave = 1, name = "Wave 1 (Starter & Hubs)",   targetLevel = 15 },
                { wave = 2, name = "Wave 2 (Journeyman & Lv25)",targetLevel = 25 },
                { wave = 3, name = "Wave 3 (Artisan & Mount)",  targetLevel = 40 },
                { wave = 4, name = "Wave 4 (Experienced Lv50)", targetLevel = 50 },
                { wave = 5, name = "Wave 5 (Endgame Cap Lv60)", targetLevel = 60 },
            },
        }
    end
    return {
        faction = faction or "Neutral",
        suiteName = "Neutral Core Suite",
        plan = "WoW Forever Roster",
        defaultWaves = {
            { wave = 1, name = "Wave 1", targetLevel = 20 },
            { wave = 2, name = "Wave 2", targetLevel = 40 },
            { wave = 3, name = "Wave 3", targetLevel = 50 },
            { wave = 4, name = "Wave 4", targetLevel = 60 },
        },
    }
end


local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_MONEY")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")

function NS:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[WOWEngine]|r " .. tostring(msg))
end

local cachedContextRealm = nil
local cachedContextFaction = nil

function NS:InvalidateContextKeysCache()
    cachedContextRealm = nil
    cachedContextFaction = nil
end

function NS:GetContextKeys()
    if cachedContextRealm and cachedContextFaction then
        return cachedContextRealm, cachedContextFaction
    end
    local realm = NS.Compat.SafeStr(GetRealmName and GetRealmName() or nil)
    if (not realm or realm == "") and type(GetNormalizedRealmName) == "function" then
        local okN, nr = pcall(GetNormalizedRealmName)
        if okN then realm = NS.Compat.SafeStr(nr) end
    end
    if (not realm or realm == "") and type(GetCVar) == "function" then
        local okC, cr = pcall(GetCVar, "realmName")
        if okC then realm = NS.Compat.SafeStr(cr) end
    end
    local faction = NS.Compat.SafeStr(UnitFactionGroup("player"))
    if realm and realm ~= "" and faction and faction ~= "" and faction ~= "Neutral" then
        cachedContextRealm = realm
        cachedContextFaction = faction
    end
    return (realm and realm ~= "") and realm or "UnknownRealm", (faction and faction ~= "") and faction or "Neutral"
end

-- ERR-079: Clean display realm name for UI headers (WoW: Forever 1.60.1 returns empty GetRealmName() on single megarealm)
function NS:GetDisplayRealmName(realmOpt)
    local r = realmOpt
    if r == nil then
        r = select(1, NS:GetContextKeys())
    end
    r = tostring(r or "")
    if r == "" or r == "UnknownRealm" then
        return "WoW: Forever"
    end
    return r
end

function NS:NormalizeRuleList(val)
    local out = {}
    local seen = {}
    local function addOne(raw)
        if type(raw) ~= "string" then return end
        local clean = NS.Compat.StripLocalRealm(raw)
        if not clean or clean == "" then return end
        local low = string.lower(clean)
        if LEGACY_PLACEHOLDERS[low] then return end
        if not seen[low] then
            seen[low] = true
            table.insert(out, clean)
        end
    end

    if type(val) == "string" then
        addOne(val)
    elseif type(val) == "table" then
        for _, v in ipairs(val) do
            addOne(v)
        end
    end
    return out
end

local migratedContexts = {}
local ensuredDBFastKey = nil

function NS:EnsureDB(forceFull)
    if not forceFull and ensuredDBFastKey and type(WOWEngineDB) == "table" then
        local r, f = NS:GetContextKeys()
        if (r .. "|" .. f) == ensuredDBFastKey then
            return
        end
    end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.roster = WOWEngineDB.roster or {}
    WOWEngineDB.rulesByRealm = WOWEngineDB.rulesByRealm or {}
    WOWEngineDB.customRulesByRealm = WOWEngineDB.customRulesByRealm or {}
    WOWEngineDB.manualCatsByRealm = WOWEngineDB.manualCatsByRealm or {}
    WOWEngineDB.rrCursorByRealm = WOWEngineDB.rrCursorByRealm or {}
    WOWEngineDB.goldLedger = WOWEngineDB.goldLedger or {}
    WOWEngineDB.waveByRealm = WOWEngineDB.waveByRealm or {}
    WOWEngineDB.charPlansByRealm = WOWEngineDB.charPlansByRealm or {}
    WOWEngineDB.selectedSpecs = WOWEngineDB.selectedSpecs or {}
    WOWEngineDB.trackedGuides = WOWEngineDB.trackedGuides or {}
    WOWEngineDB.learnedRecipesByChar = WOWEngineDB.learnedRecipesByChar or {}
    WOWEngineDB.unknownRecipesByChar = WOWEngineDB.unknownRecipesByChar or {}
    WOWEngineDB.vendorRecipeSightings = WOWEngineDB.vendorRecipeSightings or {}
    WOWEngineDB.recipeScanMeta = WOWEngineDB.recipeScanMeta or {}
    WOWEngineDB.ownedRecipesByChar = WOWEngineDB.ownedRecipesByChar or {}
    WOWEngineDB.VendorAuditLog = WOWEngineDB.VendorAuditLog or {}
    WOWEngineDB.alertMutes = WOWEngineDB.alertMutes or {}
    WOWEngineDB.performance = WOWEngineDB.performance or {}
    if type(WOWEngineDB.dungeonBisTracker) ~= "table" then WOWEngineDB.dungeonBisTracker = {} end
    if WOWEngineDB.dungeonBisPopupEnabled == nil then WOWEngineDB.dungeonBisPopupEnabled = true end
    if WOWEngineDB.dungeonBisCompareTooltip == nil then WOWEngineDB.dungeonBisCompareTooltip = true end
    if type(WOWEngineDB.guildBankSorter) ~= "table" then WOWEngineDB.guildBankSorter = {} end
    if WOWEngineDB.enableIconPickerSearch == nil then WOWEngineDB.enableIconPickerSearch = true end
    if WOWEngineDB.specialtyItemGuardEnabled == nil then WOWEngineDB.specialtyItemGuardEnabled = true end
    if WOWEngineDB.specialtyProtectSpeedBonuses == nil then WOWEngineDB.specialtyProtectSpeedBonuses = true end
    if type(WOWEngineDB.specialtyItemTags) ~= "table" then WOWEngineDB.specialtyItemTags = {} end
    if type(WOWEngineDB.specialtyItemIgnored) ~= "table" then WOWEngineDB.specialtyItemIgnored = {} end
    if WOWEngineDB.vendorRecipeAlertEnabled == nil then WOWEngineDB.vendorRecipeAlertEnabled = true end
    if WOWEngineDB.showLimitedSupplyVendors == nil then WOWEngineDB.showLimitedSupplyVendors = false end
    if type(WOWEngineDB.userPlan) ~= "table" then
        WOWEngineDB.userPlan = {
            completed = false,
            specFocus = "PvE",
            metaSource = "Wowhead",
            customSpecName = "",
            customSourceName = "",
            customSourceUrl = "",
            levelBracket = "auto",
            secondaryMode = "ask",
            secondaryMetaSource = "Wowhead",
            secondaryCustomSpecName = "",
            secondaryCustomSourceName = "",
            secondaryCustomSourceUrl = "",
            promptOnDualSpecUnlock = true,
            secondaryConfigured = false,
            useBankAlt = true,
            lastKnownSpecGroupsByChar = {},
            dualSpecPromptedByChar = {},
        }
    end
    if type(WOWEngineDB.pointNag) ~= "table" then
        WOWEngineDB.pointNag = {
            bannerMutedUntil = 0,
            bannerPermOff = false,
            chatMuted = false,
            byChar = {},
        }
    end
    WOWEngineDB.brandHandle = WOWEngineDB.brandHandle or "Illusorybias"
    WOWEngineDB.bugReportUrl = WOWEngineDB.bugReportUrl or "https://github.com/IllusoryBias/WOWEngine/issues/new?template=bug_report.yml"

    if WOWEngineDB.minimapAngle == nil then WOWEngineDB.minimapAngle = 215 end
    if WOWEngineDB.minimapHide == nil then WOWEngineDB.minimapHide = false end
    if WOWEngineDB.minimapLock == nil then WOWEngineDB.minimapLock = false end
    if WOWEngineDB.protectMastercraftQueue == nil then WOWEngineDB.protectMastercraftQueue = true end
    if WOWEngineDB.protectAuctionatorPosted == nil then WOWEngineDB.protectAuctionatorPosted = true end
    if WOWEngineDB.syncAltoholic == nil then WOWEngineDB.syncAltoholic = true end
    if WOWEngineDB.onboardingCompleted == nil then WOWEngineDB.onboardingCompleted = false end
    if WOWEngineDB.multiAltMode == nil then WOWEngineDB.multiAltMode = "roundrobin" end
    if WOWEngineDB.mastercraftPriority == nil then WOWEngineDB.mastercraftPriority = "leveling" end
    if WOWEngineDB.keepOwnCategoryMats == nil then WOWEngineDB.keepOwnCategoryMats = true end
    if WOWEngineDB.mailEquippableDisenchantableBoEs == nil then WOWEngineDB.mailEquippableDisenchantableBoEs = true end
    if WOWEngineDB.suppressMastercraftMailPopup == nil then WOWEngineDB.suppressMastercraftMailPopup = true end
    if WOWEngineDB.showLoginVersionMsg == nil then WOWEngineDB.showLoginVersionMsg = true end
    if WOWEngineDB.uiTheme ~= "default" and WOWEngineDB.uiTheme ~= "wow" then
        WOWEngineDB.uiTheme = "default"
    end
    if WOWEngineDB.matricesHubCategory ~= "all"
        and WOWEngineDB.matricesHubCategory ~= "professions"
        and WOWEngineDB.matricesHubCategory ~= "economy"
        and WOWEngineDB.matricesHubCategory ~= "progression" then
        WOWEngineDB.matricesHubCategory = "all"
    end
    if WOWEngineDB.sharedMatrixAnchor ~= nil then
        local anc = WOWEngineDB.sharedMatrixAnchor
        if type(anc) ~= "table" or type(anc.x) ~= "number" or type(anc.y) ~= "number" then
            WOWEngineDB.sharedMatrixAnchor = nil
        elseif type(anc.point) ~= "string" or anc.point == "" then
            anc.point = "CENTER"
        end
    end
    if type(WOWEngineDB.mapPins) ~= "table" then
        WOWEngineDB.mapPins = {}
    end
    local mpCfg = WOWEngineDB.mapPins
    -- FU-043 / ERR-028: Default both World Map & Minimap WOWEngine pin toggles to OFF initially;
    -- one-time migration resets prior auto-populated defaults while strictly preserving explicit user choices across /reload.
    if tonumber(mpCfg.defaultsRev) ~= 2 then
        if mpCfg.userSetWorldPins ~= true then mpCfg.showWorldPins = false end
        if mpCfg.userSetMinimapPins ~= true then mpCfg.showMinimapPins = false end
        mpCfg.defaultsRev = 2
    end
    if mpCfg.showWorldPins == nil then mpCfg.showWorldPins = false end
    if mpCfg.showMinimapPins == nil then mpCfg.showMinimapPins = false end
    if mpCfg.showVendors == nil then mpCfg.showVendors = true end
    if mpCfg.showTrainers == nil then mpCfg.showTrainers = true end
    if mpCfg.showOppositeFaction == nil then mpCfg.showOppositeFaction = false end
    if mpCfg.minimapRangeAnalysis == nil then mpCfg.minimapRangeAnalysis = true end
    if mpCfg.minimapAlerts == nil then mpCfg.minimapAlerts = true end
    if type(mpCfg.minimapRangeYards) ~= "number" or mpCfg.minimapRangeYards < 30 then
        mpCfg.minimapRangeYards = 120
    end
    if type(mpCfg.overrides) ~= "table" then mpCfg.overrides = {} end
    if type(WOWEngineDB.trainerCatalogByRealm) ~= "table" then WOWEngineDB.trainerCatalogByRealm = {} end
    if type(WOWEngineDB.trainerScansByRealm) ~= "table" then WOWEngineDB.trainerScansByRealm = {} end

    WOWEngineDB.routingRules = nil

    local realm, faction = NS:GetContextKeys()
    WOWEngineDB.roster[realm] = WOWEngineDB.roster[realm] or {}
    WOWEngineDB.roster[realm][faction] = WOWEngineDB.roster[realm][faction] or {}

    WOWEngineDB.rulesByRealm[realm] = WOWEngineDB.rulesByRealm[realm] or {}
    WOWEngineDB.rulesByRealm[realm][faction] = WOWEngineDB.rulesByRealm[realm][faction] or {}

    WOWEngineDB.customRulesByRealm[realm] = WOWEngineDB.customRulesByRealm[realm] or {}
    WOWEngineDB.customRulesByRealm[realm][faction] = WOWEngineDB.customRulesByRealm[realm][faction] or {}

    WOWEngineDB.customExclusionsByRealm = WOWEngineDB.customExclusionsByRealm or {}
    WOWEngineDB.customExclusionsByRealm[realm] = WOWEngineDB.customExclusionsByRealm[realm] or {}
    WOWEngineDB.customExclusionsByRealm[realm][faction] = WOWEngineDB.customExclusionsByRealm[realm][faction] or {}

    WOWEngineDB.sleepingBagByRealm = WOWEngineDB.sleepingBagByRealm or {}
    WOWEngineDB.sleepingBagByRealm[realm] = WOWEngineDB.sleepingBagByRealm[realm] or {}
    WOWEngineDB.sleepingBagByRealm[realm][faction] = WOWEngineDB.sleepingBagByRealm[realm][faction] or {}

    WOWEngineDB.bankBagsByRealm = WOWEngineDB.bankBagsByRealm or {}
    WOWEngineDB.bankBagsByRealm[realm] = WOWEngineDB.bankBagsByRealm[realm] or {}
    WOWEngineDB.bankBagsByRealm[realm][faction] = WOWEngineDB.bankBagsByRealm[realm][faction] or {}

    WOWEngineDB.comprehensionRoutingByRealm = WOWEngineDB.comprehensionRoutingByRealm or {}
    WOWEngineDB.comprehensionRoutingByRealm[realm] = WOWEngineDB.comprehensionRoutingByRealm[realm] or {}
    if type(WOWEngineDB.comprehensionRoutingByRealm[realm][faction]) ~= "table" then
        WOWEngineDB.comprehensionRoutingByRealm[realm][faction] = {
            defaultMode = "bankalt",
            defaultMage = nil,
            perScroll = {},
        }
    end
    local compCfg = WOWEngineDB.comprehensionRoutingByRealm[realm][faction]
    if type(compCfg.perScroll) ~= "table" then compCfg.perScroll = {} end
    if compCfg.defaultMode ~= "mage" and compCfg.defaultMode ~= "bankalt" and compCfg.defaultMode ~= "none" then
        compCfg.defaultMode = "bankalt"
    end
    -- Comprehension level routing fields (persisted across /reload)
    if compCfg.levelRuleMode ~= "off" and compCfg.levelRuleMode ~= "auto" and compCfg.levelRuleMode ~= "threshold" then
        compCfg.levelRuleMode = "off"
    end
    if type(compCfg.maxCompSkill) ~= "number" or compCfg.maxCompSkill < 1 then
        compCfg.maxCompSkill = 150
    end
    if compCfg.overflowMode ~= "bankalt" and compCfg.overflowMode ~= "keep" then
        compCfg.overflowMode = "bankalt"
    end

    WOWEngineDB.repRoutingByRealm = WOWEngineDB.repRoutingByRealm or {}
    WOWEngineDB.repRoutingByRealm[realm] = WOWEngineDB.repRoutingByRealm[realm] or {}
    WOWEngineDB.repRoutingByRealm[realm][faction] = WOWEngineDB.repRoutingByRealm[realm][faction] or {}

    -- FU-059 / FU-060: Per-character cached TradeSkill reagent yellow/orange state & favorited recipes/materials
    WOWEngineDB.tradeSkillReagentStateByRealm = WOWEngineDB.tradeSkillReagentStateByRealm or {}
    WOWEngineDB.tradeSkillReagentStateByRealm[realm] = WOWEngineDB.tradeSkillReagentStateByRealm[realm] or {}
    WOWEngineDB.tradeSkillReagentStateByRealm[realm][faction] = WOWEngineDB.tradeSkillReagentStateByRealm[realm][faction] or {}

    WOWEngineDB.favoriteRecipesByRealm = WOWEngineDB.favoriteRecipesByRealm or {}
    WOWEngineDB.favoriteRecipesByRealm[realm] = WOWEngineDB.favoriteRecipesByRealm[realm] or {}
    WOWEngineDB.favoriteRecipesByRealm[realm][faction] = WOWEngineDB.favoriteRecipesByRealm[realm][faction] or {}

    -- FU-061: Account-wide equipped & bagged fishing pole tracker
    WOWEngineDB.fishingPolesByRealm = WOWEngineDB.fishingPolesByRealm or {}
    WOWEngineDB.fishingPolesByRealm[realm] = WOWEngineDB.fishingPolesByRealm[realm] or {}
    WOWEngineDB.fishingPolesByRealm[realm][faction] = WOWEngineDB.fishingPolesByRealm[realm][faction] or {}

    WOWEngineDB.manualCatsByRealm[realm] = WOWEngineDB.manualCatsByRealm[realm] or {}
    WOWEngineDB.manualCatsByRealm[realm][faction] = WOWEngineDB.manualCatsByRealm[realm][faction] or {}

    WOWEngineDB.rrCursorByRealm[realm] = WOWEngineDB.rrCursorByRealm[realm] or {}
    WOWEngineDB.rrCursorByRealm[realm][faction] = WOWEngineDB.rrCursorByRealm[realm][faction] or {}

    WOWEngineDB.charPlansByRealm[realm] = WOWEngineDB.charPlansByRealm[realm] or {}
    WOWEngineDB.charPlansByRealm[realm][faction] = WOWEngineDB.charPlansByRealm[realm][faction] or {}

    -- FU-090: Wave Planner 2.0 (schemaRev = 2) Groups x Waves x Phases store (keeps legacy waveByRealm intact)
    WOWEngineDB.wavePlannerByRealm = WOWEngineDB.wavePlannerByRealm or {}
    WOWEngineDB.wavePlannerByRealm[realm] = WOWEngineDB.wavePlannerByRealm[realm] or {}
    WOWEngineDB.wavePlannerByRealm[realm][faction] = WOWEngineDB.wavePlannerByRealm[realm][faction] or {}

    WOWEngineDB.waveByRealm[realm] = WOWEngineDB.waveByRealm[realm] or {}
    if not WOWEngineDB.waveByRealm[realm][faction] then
        WOWEngineDB.waveByRealm[realm][faction] = {
            currentWave = 1,
            gates = { 25, 45, 60 },
            snoozedUntilByChar = {},
            completedChecklist = {},
            autoPromptEnabled = true,
            includeAltoholicInWave = false,
            dockQuestieHeader = true,
            questieHeaderCollapsed = false,
        }
    end
    local ws = WOWEngineDB.waveByRealm[realm][faction]
    if ws.includeAltoholicInWave == nil then ws.includeAltoholicInWave = false end
    if ws.dockQuestieHeader == nil then ws.dockQuestieHeader = true end
    if ws.questieHeaderCollapsed == nil then ws.questieHeaderCollapsed = false end
    if ws.intent == nil then ws.intent = "economy" end
    if ws.waveAssignments == nil then ws.waveAssignments = {} end
    if ws.wizardCompleted == nil then ws.wizardCompleted = false end
    if not ws.gates or #ws.gates == 4 then ws.gates = { 25, 45, 60 } end

    -- Run one-time migration per realm/faction context (never mutates active tables mid-write!)
    local ctxKey = realm .. "|" .. faction
    ensuredDBFastKey = ctxKey
    if not migratedContexts[ctxKey] then
        migratedContexts[ctxKey] = true
        local scopedRules = WOWEngineDB.rulesByRealm[realm][faction]
        if scopedRules["Metal & Stone"] then
            local msList = NS:NormalizeRuleList(scopedRules["Metal & Stone"])
            local oreList = NS:NormalizeRuleList(scopedRules["Ore"])
            for _, n in ipairs(msList) do table.insert(oreList, n) end
            scopedRules["Ore"] = NS:NormalizeRuleList(oreList)
            scopedRules["Metal & Stone"] = nil
        end
        for cat, val in pairs(scopedRules) do
            local list = NS:NormalizeRuleList(val)
            if #list > 0 then
                scopedRules[cat] = list
            else
                scopedRules[cat] = nil
            end
        end
    end
end

function NS:GetActiveRoster()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.roster[realm][faction]
end

function NS:GetActiveRules()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.rulesByRealm[realm][faction]
end

-- Custom per-character item/keyword additions: { { keyword = "Silk", target = "AltName" }, ... }
function NS:GetCustomRules()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.customRulesByRealm[realm][faction]
end

-- FU-047: Per-character custom item exclusions: { [charName] = { { keyword = "...", itemID = 1234 }, ... } }
function NS:GetCustomExclusions()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.customExclusionsByRealm[realm][faction]
end

-- FU-048: Per-character Sleeping Bag tracker & ownership cache:
-- { [charName] = { owned = bool, ownedSource = str, disabled = bool, stepIndex = int, completedSteps = tbl, questCompleted = tbl, manualCompleted = tbl, updatedAt = ts } }
function NS:GetSleepingBagDB()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.sleepingBagByRealm[realm][faction]
end

-- Per-character cached Bank Slot & Bank Bag tracker (updated live at Bank, read from SavedVariables away from Bank):
-- { [charName] = { purchasedSlots = int, maxBankSlots = int, baseBankSlots = int, baseBankFree = int, slots = { [1..8] = {...} }, totalBankCapacity = int, totalBankFree = int, scannedAt = ts } }
function NS:GetBankBagsDB()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.bankBagsByRealm[realm][faction]
end

-- FU-049: Comprehension scroll routing config (chosen Mage or BankAlt, default + per-scroll overrides)
function NS:GetComprehensionConfig()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.comprehensionRoutingByRealm[realm][faction]
end

-- FU-050: Per-character BoE Reputation Generator routing config
function NS:GetRepRoutingDB()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.repRoutingByRealm[realm][faction]
end

-- FU-059 / FU-060: Per-character TradeSkill reagent yellow/orange & favorite state
function NS:GetTradeSkillReagentStateDB()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.tradeSkillReagentStateByRealm[realm][faction]
end

function NS:GetFavoriteRecipesDB()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.favoriteRecipesByRealm[realm][faction]
end

-- FU-061: Account-wide Fishing Pole ownership tracker
function NS:GetFishingPolesDB()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.fishingPolesByRealm[realm][faction]
end

function NS:GetManualFlags()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.manualCatsByRealm[realm][faction]
end

function NS:GetRRCursors()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.rrCursorByRealm[realm][faction]
end

function NS:GetWaveState()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.waveByRealm[realm][faction]
end

function NS:GetCharPlans()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.charPlansByRealm[realm][faction]
end

function NS:GetWavePlannerDB()
    NS:EnsureDB()
    local realm, faction = NS:GetContextKeys()
    return WOWEngineDB.wavePlannerByRealm[realm][faction]
end

function NS:UpdateGoldLedger()
    NS:EnsureDB()
    local name = NS.Compat.GetPlayerName()
    if not name then return end
    local realm, faction = NS:GetContextKeys()
    local key = name .. " - " .. realm
    WOWEngineDB.goldLedger[key] = {
        copper = GetMoney() or 0,
        faction = faction,
        class = select(2, UnitClass("player")) or "UNKNOWN",
        updated = time(),
    }
end

local function SafeShowOnboarding(stepNum)
    if NS.Onboarding and NS.Onboarding.Show then
        local ok, err = pcall(function()
            NS.Onboarding:Show(stepNum or 1)
        end)
        if not ok then
            NS:Print("|cffff4444Failed to open Setup Wizard:|r " .. tostring(err))
        end
    else
        NS:Print("|cffff4444Setup Wizard module failed to load.|r Run /console scriptErrors 1 and /reload.")
    end
end


-- FU-058: Canonical 4-Addon Companion Synergy Catalog (verified CurseForge slugs, zero runtime HTTP)
NS.RECOMMENDED_ADDONS = {
    {
        key       = "Altoholic",
        name      = "Altoholic (+ DataStore)",
        shortName = "Altoholic",
        curseSlug = "altoholic",
        curseUrl  = "https://www.curseforge.com/wow/addons/altoholic",
        impact    = "Offline alt bag/bank/fishing-pole tracking, played-time priority, recipe-known checks, and automatic roster/profession sync are limited to logged-in characters only.",
    },
    {
        key       = "Mastercraft",
        name      = "Mastercraft (Forever 1-300)",
        shortName = "Mastercraft",
        curseSlug = "mastercraft-forever",
        curseUrl  = "https://www.curseforge.com/wow/addons/mastercraft-forever",
        impact    = "Queued reagent mail protection, favorite/profit recipe ranking, and cross-alt yellow/orange recipe difficulty checks fall back to local skill brackets.",
    },
    {
        key       = "Questie",
        name      = "Questie",
        shortName = "Questie",
        curseSlug = "questie",
        curseUrl  = "https://www.curseforge.com/wow/addons/questie",
        impact    = "Docked Wave Heading falls back to Blizzard's tracker or standalone HUD, and completed-quest DEL? bag badges have reduced quest-item lookup coverage.",
    },
    {
        key       = "Auctionator",
        name      = "Auctionator",
        shortName = "Auctionator",
        curseSlug = "auctionator",
        curseUrl  = "https://www.curseforge.com/wow/addons/auctionator",
        impact    = "Auction hold mail protection, BoE Recipe Resale Matrix, and Reagents/Mats Profit Matrix live AH pricing/profitability checks are disabled.",
    },
}

-- Check optimal companion addons (Altoholic, Mastercraft, Questie, Auctionator)
function NS:GetCompanionAddonStatus()
    local C = NS.Compat
    local hasAlto = C and C.IsAltoholicAvailable and C.IsAltoholicAvailable() or false
    local hasMC = C and C.IsMastercraftAvailable and C.IsMastercraftAvailable() or false
    local hasQuestie = (NS.WaveTracker and NS.WaveTracker.IsQuestieLoaded and NS.WaveTracker:IsQuestieLoaded())
        or (_G.Questie ~= nil) or (_G.QuestieLoader ~= nil) or (C and C.IsAddOnLoaded and C.IsAddOnLoaded("Questie")) or false
    local hasAuc = C and C.IsAuctionatorAvailable and C.IsAuctionatorAvailable() or false
    local missing = {}
    if not hasAlto then table.insert(missing, "Altoholic (+ DataStore)") end
    if not hasMC then table.insert(missing, "Mastercraft") end
    if not hasQuestie then table.insert(missing, "Questie") end
    if not hasAuc then table.insert(missing, "Auctionator") end
    return hasAlto, hasMC, hasQuestie, hasAuc, missing
end

-- Structured per-addon status list for FU-058 warning banners & copyable CurseForge link dialog
function NS:GetCompanionAddonDetails()
    local hasAlto, hasMC, hasQuestie, hasAuc = NS:GetCompanionAddonStatus()
    local stateByKey = {
        Altoholic   = hasAlto and true or false,
        Mastercraft = hasMC and true or false,
        Questie     = hasQuestie and true or false,
        Auctionator = hasAuc and true or false,
    }
    local entries = {}
    local missingEntries = {}
    local installedCount = 0
    for _, meta in ipairs(NS.RECOMMENDED_ADDONS) do
        local isInstalled = stateByKey[meta.key] == true
        if isInstalled then installedCount = installedCount + 1 end
        local row = {
            key       = meta.key,
            name      = meta.name,
            shortName = meta.shortName,
            installed = isInstalled,
            curseSlug = meta.curseSlug,
            curseUrl  = meta.curseUrl,
            impact    = meta.impact,
        }
        table.insert(entries, row)
        if not isInstalled then
            table.insert(missingEntries, row)
        end
    end
    return entries, missingEntries, installedCount, #NS.RECOMMENDED_ADDONS
end

-- Nil-safe reader for live addon version from WOWEngine.toc metadata
-- Supports BigWigs Packager @project-version@ substitution, ## Version: metadata, beta/prerelease tags, and dev checkout fallback.
local function CleanVersionString(raw)
    if type(raw) ~= "string" then return nil end
    if NS.Compat and type(NS.Compat.IsSecret) == "function" and NS.Compat.IsSecret(raw) then
        return nil
    end
    local s = (string.gsub(raw, "^%s*(.-)%s*$", "%1"))
    s = (string.gsub(s, "^[vV]", ""))
    if s == "" or string.find(s, "@", 1, true) then
        return nil
    end
    return s
end

function NS:GetLoadedVersion()
    local targetName = (type(addonName) == "string" and addonName ~= "") and addonName or "WOWEngine"
    local raw = nil

    if C_AddOns and type(C_AddOns.GetAddOnMetadata) == "function" then
        local ok, val = pcall(C_AddOns.GetAddOnMetadata, targetName, "Version")
        if ok then raw = CleanVersionString(val) end
        if not raw and targetName ~= "WOWEngine" then
            local ok2, val2 = pcall(C_AddOns.GetAddOnMetadata, "WOWEngine", "Version")
            if ok2 then raw = CleanVersionString(val2) end
        end
    end

    if not raw and type(GetAddOnMetadata) == "function" then
        local ok, val = pcall(GetAddOnMetadata, targetName, "Version")
        if ok then raw = CleanVersionString(val) end
        if not raw and targetName ~= "WOWEngine" then
            local ok2, val2 = pcall(GetAddOnMetadata, "WOWEngine", "Version")
            if ok2 then raw = CleanVersionString(val2) end
        end
    end

    -- Fallback 1: BigWigs Packager substituted @project-version@ token inside Core.lua
    if not raw then
        raw = CleanVersionString(NS.PACKAGER_VERSION)
    end

    -- Fallback 2: Local dev checkout fallback (never displays a stale hardcoded release number)
    if not raw then
        raw = tostring(NS.FALLBACK_VERSION or "dev")
    end

    return raw
end

function NS:FormatVersionTag(verOverride)
    local ver = tostring(verOverride or NS:GetLoadedVersion() or "dev")
    if string.match(ver, "^%d") then
        return "v" .. ver
    end
    return ver
end

-- Resolve live TOC version immediately on file load so every UI panel starts in sync
NS.Version = NS:GetLoadedVersion()

function NS:GetClientInterfaceSafe()
    if type(GetBuildInfo) == "function" then
        local ok, _, _, _, iface = pcall(GetBuildInfo)
        if ok and (type(iface) == "number" or (type(iface) == "string" and iface ~= "")) then
            return tostring(iface)
        end
    end
    return "16001"
end

-- Clean, optional chat status line on login/reload showing live TOC version & interface (100% TOS-compliant)
function NS:PrintLoginVersionStatus(forcePrint)
    NS:EnsureDB()
    if not forcePrint and WOWEngineDB and WOWEngineDB.showLoginVersionMsg == false then
        return
    end
    local ver = NS:GetLoadedVersion()
    NS.Version = ver
    local iface = NS:GetClientInterfaceSafe()
    local line = string.format("|cff00aeffWOWEngine|r |cffffd100%s|r loaded (Interface %s)", NS:FormatVersionTag(ver), tostring(iface))
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        pcall(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME, line)
    end
end

local loginStatusPrinted = false

frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        NS:InvalidateContextKeysCache()
        NS:EnsureDB()
        NS.Version = NS:GetLoadedVersion()
    elseif event == "PLAYER_LOGIN" then
        NS:InvalidateContextKeysCache()
        NS:EnsureDB()
        NS.Version = NS:GetLoadedVersion()
        if not loginStatusPrinted then
            loginStatusPrinted = true
            NS:PrintLoginVersionStatus(false)
        end
        if NS.Roster and NS.Roster.ScanAll then
            pcall(function() NS.Roster:ScanAll(true) end)
        end
        if NS.InitMinimapButton then
            local okMM, errMM = pcall(function() NS:InitMinimapButton() end)
            if not okMM then
                NS:Print("|cffff4444Minimap button error:|r " .. tostring(errMM))
            end
        end
        NS:UpdateGoldLedger()
        if NS.WaveTracker and NS.WaveTracker.OnLogin then
            pcall(function() NS.WaveTracker:OnLogin() end)
        end
        if NS.MapPins and NS.MapPins.Init then
            pcall(function() NS.MapPins:Init() end)
        end
        if NS.ProfessionMatrices and NS.ProfessionMatrices.Init then
            pcall(function() NS.ProfessionMatrices:Init() end)
        end
        if NS.PerformanceTracker and NS.PerformanceTracker.Init then
            pcall(function() NS.PerformanceTracker:Init() end)
        end
        if NS.Theme and NS.Theme.ApplyAll then
            pcall(function() NS.Theme:ApplyAll() end)
        end
        local _, _, _, _, missingAddons = NS:GetCompanionAddonStatus()
        if #missingAddons > 0 then
            NS:Print("|cffff9900Optimal Setup Notice:|r Missing " .. table.concat(missingAddons, ", ") .. ". Some features are limited — open |cffffd100/he setup|r (Step 5) or |cffffd100Options -> AddOns -> WOWEngine|r for details.")
        end
        if not (WOWEngineDB.userPlan and WOWEngineDB.userPlan.completed) and NS.PlanBuilder and NS.PlanBuilder.Show then
            if C_Timer and C_Timer.After then
                C_Timer.After(1.0, function()
                    if not (WOWEngineDB.userPlan and WOWEngineDB.userPlan.completed) and NS.PlanBuilder and NS.PlanBuilder.Show then
                        pcall(function() NS.PlanBuilder:Show() end)
                    end
                end)
            else
                pcall(function() NS.PlanBuilder:Show() end)
            end
        elseif not WOWEngineDB.onboardingCompleted then
            if C_Timer and C_Timer.After then
                C_Timer.After(1.0, function()
                    if not WOWEngineDB.onboardingCompleted then
                        SafeShowOnboarding(1)
                    end
                end)
            else
                SafeShowOnboarding(1)
            end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        NS:UpdateGoldLedger()
        if NS.Mutes and type(NS.Mutes.PruneExpired) == "function" then
            pcall(NS.Mutes.PruneExpired, NS.Mutes)
        end
        if NS.WaveTracker and NS.WaveTracker.OnLogin then
            pcall(function() NS.WaveTracker:OnLogin() end)
        end
    elseif event == "PLAYER_MONEY" then
        -- P0 loot-perf: never run Mutes:PruneExpired() or WaveTracker:OnLogin() on every looted copper;
        -- coalesce gold-ledger updates on a 0.50s trailing timer.
        if not NS._goldLedgerPending then
            NS._goldLedgerPending = true
            local function doGoldSync()
                NS._goldLedgerPending = false
                pcall(NS.UpdateGoldLedger, NS)
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(0.50, doGoldSync)
            else
                doGoldSync()
            end
        end
    end
end)

-- ============================================================
-- FU-026: UNIFIED ALERT MUTE DURATION MANAGER
-- Supports: "forever" (persisted), "session" (in-memory only), "30m" (time() + 1800, persisted)
-- Dual-theme aware (Default #0A192F/#F5A623 & Standard WoW), 100% Blizzard TOS compliant.
-- ============================================================
NS.Mutes = NS.Mutes or {}
local Mutes = NS.Mutes
Mutes.session = Mutes.session or {}
Mutes.UNMUTE_PATH_TEXT = "WOWEngine Menu -> Alerts / Mutes -> Muted Vendors & Zones"

local function MuteNow()
    if type(time) == "function" then
        local ok, t = pcall(time)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

local function NormalizeZoneMuteKey(zoneName)
    if type(zoneName) ~= "string" then return nil end
    local z = C and C.Trim and C.Trim(zoneName) or zoneName
    if z == "" then return nil end
    return "zone:" .. string.lower(z)
end

local function GetPersistentMutesDB()
    NS:EnsureDB()
    WOWEngineDB.alertMutes = type(WOWEngineDB.alertMutes) == "table" and WOWEngineDB.alertMutes or {}
    return WOWEngineDB.alertMutes
end

function Mutes:PruneExpired()
    local now = MuteNow()
    local pdb = GetPersistentMutesDB()
    local removed = 0
    for k, rec in pairs(pdb) do
        if type(rec) ~= "table" then
            pdb[k] = nil
            removed = removed + 1
        elseif rec.mode == "30m" and tonumber(rec.expiresAt) and now >= tonumber(rec.expiresAt) then
            pdb[k] = nil
            removed = removed + 1
        elseif rec.mode == "session" then
            -- Defensive guard: session mutes must never linger in SavedVariables
            pdb[k] = nil
            removed = removed + 1
        end
    end
    for k, rec in pairs(Mutes.session) do
        if type(rec) ~= "table" then
            Mutes.session[k] = nil
            removed = removed + 1
        elseif rec.mode == "30m" and tonumber(rec.expiresAt) and now >= tonumber(rec.expiresAt) then
            Mutes.session[k] = nil
            removed = removed + 1
        end
    end
    return removed
end

function Mutes:FormatModeLabel(rec)
    if type(rec) ~= "table" then return "Muted" end
    if rec.mode == "forever" then
        return "Mute Forever"
    elseif rec.mode == "session" then
        return "This Session"
    elseif rec.mode == "30m" then
        local rem = math.max(1, math.ceil(((tonumber(rec.expiresAt) or 0) - MuteNow()) / 60))
        return string.format("30 Mins (%dm left)", rem)
    end
    return tostring(rec.mode or "Muted")
end

local function CheckSingleMuteKey(k, now, pdb)
    if not k then return nil end
    local sRec = Mutes.session[k]
    if type(sRec) == "table" then
        if sRec.mode == "30m" and tonumber(sRec.expiresAt) and now >= tonumber(sRec.expiresAt) then
            Mutes.session[k] = nil
        else
            return sRec
        end
    end
    local pRec = pdb and pdb[k]
    if type(pRec) == "table" then
        if pRec.mode == "30m" and tonumber(pRec.expiresAt) and now >= tonumber(pRec.expiresAt) then
            pdb[k] = nil
        elseif pRec.mode == "session" then
            pdb[k] = nil
        else
            return pRec
        end
    end
    return nil
end

-- Dynamic mute evaluation: checks entry key, npcID key, and zone key; auto-clears expired 30m mutes.
-- Returns: isMuted (boolean), muteRecord (table|nil), matchedKey (string|nil)
function Mutes:IsMuted(entryKey, npcIDOpt, zoneOpt)
    local now = MuteNow()
    local pdb = GetPersistentMutesDB()
    local candidates = {}
    if type(entryKey) == "string" and entryKey ~= "" then
        table.insert(candidates, entryKey)
        table.insert(candidates, string.lower(entryKey))
    end
    local nid = tonumber(npcIDOpt)
    if nid and nid > 0 then
        table.insert(candidates, "npc:" .. tostring(nid))
        table.insert(candidates, tostring(nid))
    end
    local zKey = NormalizeZoneMuteKey(zoneOpt)
    if zKey then
        table.insert(candidates, zKey)
    end

    for _, k in ipairs(candidates) do
        local rec = CheckSingleMuteKey(k, now, pdb)
        if rec then
            return true, rec, k
        end
    end
    return false, nil, nil
end

function Mutes:SetMute(key, mode, meta)
    if type(key) ~= "string" or key == "" then return nil end
    mode = string.lower(tostring(mode or "session"))
    if mode ~= "forever" and mode ~= "session" and mode ~= "30m" then
        mode = "session"
    end
    meta = type(meta) == "table" and meta or {}
    local now = MuteNow()
    local pdb = GetPersistentMutesDB()

    -- Clear any prior entry under this key from both session & persistent tables
    Mutes.session[key] = nil
    pdb[key] = nil

    local rec = {
        key = key,
        mode = mode,
        label = tostring(meta.label or meta.name or key),
        kind = tostring(meta.kind or "vendor"),
        npcID = tonumber(meta.npcID),
        zone = (type(meta.zone) == "string" and meta.zone ~= "") and meta.zone or nil,
        mutedAt = now,
        expiresAt = (mode == "30m") and (now + 1800) or nil,
    }

    if mode == "session" then
        Mutes.session[key] = rec
    else
        pdb[key] = rec
    end

    if Mutes.managerFrame and Mutes.managerFrame.IsShown and Mutes.managerFrame:IsShown() then
        pcall(Mutes.RefreshMutedManager, Mutes)
    end
    return rec
end

function Mutes:ClearMute(key, npcIDOpt, zoneOpt)
    local pdb = GetPersistentMutesDB()
    local cleared = false
    local function drop(k)
        if not k then return end
        if Mutes.session[k] ~= nil then Mutes.session[k] = nil; cleared = true end
        if pdb[k] ~= nil then pdb[k] = nil; cleared = true end
        if NS.VendorRecipeAlert and type(NS.VendorRecipeAlert.mutedNPCs) == "table" and NS.VendorRecipeAlert.mutedNPCs[k] ~= nil then
            NS.VendorRecipeAlert.mutedNPCs[k] = nil
            cleared = true
        end
        if NS.MapPins and type(NS.MapPins.mutedKeys) == "table" and NS.MapPins.mutedKeys[k] ~= nil then
            NS.MapPins.mutedKeys[k] = nil
            cleared = true
        end
    end

    if type(key) == "string" and key ~= "" then
        drop(key)
        drop(string.lower(key))
    end
    local nid = tonumber(npcIDOpt)
    if nid and nid > 0 then
        drop("npc:" .. tostring(nid))
        drop(tostring(nid))
        if NS.VendorRecipeAlert and type(NS.VendorRecipeAlert.mutedNPCs) == "table" and NS.VendorRecipeAlert.mutedNPCs[nid] ~= nil then
            NS.VendorRecipeAlert.mutedNPCs[nid] = nil
            cleared = true
        end
    end
    local zKey = NormalizeZoneMuteKey(zoneOpt)
    if zKey then
        drop(zKey)
    end

    if Mutes.managerFrame and Mutes.managerFrame.IsShown and Mutes.managerFrame:IsShown() then
        pcall(Mutes.RefreshMutedManager, Mutes)
    end
    return cleared
end

function Mutes:ClearAllMutes()
    local pdb = GetPersistentMutesDB()
    for k in pairs(pdb) do pdb[k] = nil end
    for k in pairs(Mutes.session) do Mutes.session[k] = nil end
    if NS.VendorRecipeAlert and type(NS.VendorRecipeAlert.mutedNPCs) == "table" then
        for k in pairs(NS.VendorRecipeAlert.mutedNPCs) do NS.VendorRecipeAlert.mutedNPCs[k] = nil end
    end
    if NS.MapPins and type(NS.MapPins.mutedKeys) == "table" then
        for k in pairs(NS.MapPins.mutedKeys) do NS.MapPins.mutedKeys[k] = nil end
    end
    if Mutes.managerFrame and Mutes.managerFrame.IsShown and Mutes.managerFrame:IsShown() then
        pcall(Mutes.RefreshMutedManager, Mutes)
    end
end

function Mutes:ListActiveMutes()
    Mutes:PruneExpired()
    local pdb = GetPersistentMutesDB()
    local out = {}
    local seen = {}
    local now = MuteNow()
    local function collect(tbl)
        for k, rec in pairs(tbl) do
            if type(rec) == "table" and not seen[k] then
                seen[k] = true
                local remSec = (rec.mode == "30m" and tonumber(rec.expiresAt)) and math.max(0, tonumber(rec.expiresAt) - now) or nil
                table.insert(out, {
                    key = k,
                    label = tostring(rec.label or k),
                    kind = tostring(rec.kind or "vendor"),
                    zone = rec.zone,
                    npcID = tonumber(rec.npcID),
                    mode = tostring(rec.mode or "session"),
                    modeLabel = Mutes:FormatModeLabel(rec),
                    remainingSec = remSec,
                })
            end
        end
    end
    collect(Mutes.session)
    collect(pdb)
    table.sort(out, function(a, b)
        if a.kind ~= b.kind then return a.kind < b.kind end
        return string.lower(a.label) < string.lower(b.label)
    end)
    return out
end

-- Compact dual-themed Mute Duration Picker ("Mute Forever", "This Session", "30 Mins", plus optional Zone mutes)
function Mutes:OpenDurationPicker(anchorBtn, meta, onApplied)
    if type(anchorBtn) ~= "table" or type(meta) ~= "table" then return end
    local picker = Mutes.durationPicker
    if picker and picker:IsShown() and picker._anchorBtn == anchorBtn then
        picker:Hide()
        return
    end
    if not picker then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        picker = CreateFrame("Frame", "WOWEngineMuteDurationMenu", UIParent, template)
        picker:SetFrameStrata("FULLSCREEN_DIALOG")
        picker:SetToplevel(true)
        picker:SetClampedToScreen(true)
        picker:EnableMouse(true)
        if NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(picker, { kind = "panel" })
        elseif picker.SetBackdrop then
            pcall(function()
                picker:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8X8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 12,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                picker:SetBackdropColor(0.04, 0.10, 0.18, 0.98)
                picker:SetBackdropBorderColor(0.96, 0.65, 0.14, 0.95)
            end)
        end
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEngineMuteDurationMenu") end

        local hdr = picker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hdr:SetPoint("TOPLEFT", 10, -8)
        hdr:SetPoint("TOPRIGHT", -24, -8)
        hdr:SetJustifyH("LEFT")
        picker.hdr = hdr

        local xBtn = CreateFrame("Button", nil, picker, "UIPanelCloseButton")
        xBtn:SetSize(18, 18)
        xBtn:SetPoint("TOPRIGHT", -2, -2)
        xBtn:SetScript("OnClick", function() picker:Hide() end)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(picker, { kind = "window", closeBtn = xBtn, titleFS = hdr, adjustCloseInset = false })
        end

        picker.btns = {}
        Mutes.durationPicker = picker
    end

    picker._anchorBtn = anchorBtn
    local targetLabel = tostring(meta.label or meta.name or "Entry")
    local targetZone = (type(meta.zone) == "string" and meta.zone ~= "") and meta.zone or nil
    picker.hdr:SetText("|cffffd100Mute:|r |cffffffff" .. targetLabel .. "|r")

    local choices = {
        { text = "Mute Forever (Persists)",  scope = "entry", mode = "forever" },
        { text = "This Session Only",        scope = "entry", mode = "session" },
        { text = "30 Mins (Auto-Expires)",   scope = "entry", mode = "30m" },
    }
    if targetZone then
        table.insert(choices, { text = "Zone (" .. targetZone .. "): 30 Mins",      scope = "zone", mode = "30m" })
        table.insert(choices, { text = "Zone (" .. targetZone .. "): This Session", scope = "zone", mode = "session" })
        table.insert(choices, { text = "Zone (" .. targetZone .. "): Forever",      scope = "zone", mode = "forever" })
    end

    local h = 28 + (#choices * 24) + 10
    picker:SetSize(232, h)
    picker:ClearAllPoints()
    picker:SetPoint("BOTTOMLEFT", anchorBtn, "TOPLEFT", 0, 4)

    for idx, ch in ipairs(choices) do
        local b = picker.btns[idx]
        if not b then
            b = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate")
            b:SetSize(212, 22)
            picker.btns[idx] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", picker, "TOPLEFT", 10, -26 - ((idx - 1) * 24))
        b:SetText(ch.text)
        local fs = b.GetFontString and b:GetFontString() or nil
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", b, "LEFT", 8, 0)
            fs:SetPoint("RIGHT", b, "RIGHT", -8, 0)
            fs:SetJustifyH("CENTER")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
            if fs.SetMaxLines then fs:SetMaxLines(1) end
        end
        b:SetScript("OnClick", function()
            picker:Hide()
            local useKey = (ch.scope == "zone") and NormalizeZoneMuteKey(targetZone) or meta.key
            local useMeta = (ch.scope == "zone")
                and { label = targetZone, kind = "zone", zone = targetZone }
                or meta
            local rec = Mutes:SetMute(useKey, ch.mode, useMeta)
            if rec then
                NS:Print(string.format("Muted |cffffd100%s|r (%s). Unmute anytime via |cff00aeff%s|r.",
                    tostring(rec.label), Mutes:FormatModeLabel(rec), Mutes.UNMUTE_PATH_TEXT))
            end
            if type(onApplied) == "function" then
                pcall(onApplied, rec, ch.scope, ch.mode)
            end
        end)
        b:Show()
    end
    for i = #choices + 1, #picker.btns do
        picker.btns[i]:Hide()
    end

    picker:Show()
    picker:Raise()
end

-- Dual-Themed "Muted Vendors & Zones" Management Window (WOWEngine Menu -> Alerts / Mutes -> Muted Vendors & Zones)
function Mutes:RefreshMutedManager()
    local f = Mutes.managerFrame
    if not f or not f.scrollChild then return end
    local list = Mutes:ListActiveMutes()
    local child = f.scrollChild
    local spec = (NS.Theme and type(NS.Theme.GetCurrent) == "function" and NS.Theme:GetCurrent()) or {}
    local curY = 2

    if #list == 0 then
        if f.emptyTxt then f.emptyTxt:Show() end
    else
        if f.emptyTxt then f.emptyTxt:Hide() end
    end

    for idx, item in ipairs(list) do
        local row = f.rows[idx]
        if not row then
            row = CreateFrame("Frame", nil, child)
            row:SetHeight(28)
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg

            local unmuteBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            unmuteBtn:SetSize(74, 20)
            unmuteBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            unmuteBtn:SetText("Unmute")
            row.unmuteBtn = unmuteBtn

            local modeTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            modeTxt:SetPoint("RIGHT", unmuteBtn, "LEFT", -8, 0)
            modeTxt:SetWidth(124)
            modeTxt:SetJustifyH("RIGHT")
            row.modeTxt = modeTxt

            local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            nameTxt:SetPoint("LEFT", row, "LEFT", 8, 0)
            nameTxt:SetPoint("RIGHT", modeTxt, "LEFT", -8, 0)
            nameTxt:SetJustifyH("LEFT")
            if nameTxt.SetWordWrap then nameTxt:SetWordWrap(false) end
            if nameTxt.SetMaxLines then nameTxt:SetMaxLines(1) end
            row.nameTxt = nameTxt

            f.rows[idx] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if row.bg and row.bg.SetColorTexture then
            local rc = (idx % 2 == 0)
                and (spec.rowEvenColor or { 0.04, 0.10, 0.21, 0.58 })
                or (spec.rowOddColor or { 0.04, 0.10, 0.21, 0.32 })
            row.bg:SetColorTexture(rc[1], rc[2], rc[3], rc[4])
        end
        local kindTag = (item.kind == "zone" and "|cff00aeff[Zone]|r ")
            or (item.kind == "trainer" and "|cff00ff00[Trainer]|r ")
            or "|cffffd100[Vendor]|r "
        local zSuffix = (item.kind ~= "zone" and item.zone) and (" |cffaaaaaa(" .. tostring(item.zone) .. ")|r") or ""
        row.nameTxt:SetText(kindTag .. "|cffffffff" .. tostring(item.label) .. "|r" .. zSuffix)
        row.modeTxt:SetText("|cfff5a623" .. tostring(item.modeLabel) .. "|r")
        row.unmuteBtn:SetScript("OnClick", function()
            Mutes:ClearMute(item.key, item.npcID, (item.kind == "zone") and item.zone or nil)
            NS:Print("|cff00ff00Re-enabled alerts for|r |cffffd100" .. tostring(item.label) .. "|r.")
            Mutes:RefreshMutedManager()
        end)
        row:Show()
        curY = curY + 30
    end

    for i = #list + 1, #f.rows do
        f.rows[i]:Hide()
    end
    child:SetHeight(math.max(220, curY + 8))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end
    if f.footTxt then
        f.footTxt:SetText(string.format("|cff00aeff%d active mute(s)|r • Expired 30-Min mutes clear automatically.", #list))
    end
end

function Mutes:OpenMutedManager()
    if not Mutes.managerFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineMutedManagerFrame", UIParent, template)
        f:SetSize(520, 360)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEngineMutedManagerFrame") end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(42)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        title:SetText("|cff00aeffWOWEngine|r |cfff5a623Muted Vendors & Zones|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        sub:SetText("Path: " .. Mutes.UNMUTE_PATH_TEXT)

        if NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 42,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                onThemeChanged = function(frame)
                    if frame:IsShown() then Mutes:RefreshMutedManager() end
                end,
            })
        end

        local scroll = CreateFrame("ScrollFrame", "WOWEngineMutedManagerScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -56)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -36, 44)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(464, 240)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        local emptyTxt = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        emptyTxt:SetPoint("CENTER", child, "CENTER", 0, 20)
        emptyTxt:SetText("|cffaaaaaaNo vendors, trainers, or zones are currently muted.|r")
        f.emptyTxt = emptyTxt

        local clearAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        clearAllBtn:SetSize(116, 22)
        clearAllBtn:SetPoint("BOTTOMLEFT", 14, 12)
        clearAllBtn:SetText("Unmute All")
        clearAllBtn:SetScript("OnClick", function()
            Mutes:ClearAllMutes()
            NS:Print("|cff00ff00All muted vendors, trainers, and zones have been re-enabled.|r")
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 22)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        closeFoot:SetText("Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", clearAllBtn, "RIGHT", 8, 0)
        footTxt:SetPoint("RIGHT", closeFoot, "LEFT", -8, 0)
        footTxt:SetJustifyH("CENTER")
        f.footTxt = footTxt

        Mutes.managerFrame = f
    end

    Mutes:RefreshMutedManager()
    Mutes.managerFrame:Show()
    Mutes.managerFrame:Raise()
end

-- ============================================================
-- CRITICAL BLIZZARD POPUP PROTECTION (Death / Release Spirit / Resurrection)
-- Guarantees WOWEngine never hides, covers, or steals clicks from StaticPopup1..4.
-- ============================================================
local CRITICAL_BLIZZARD_POPUPS = {
    DEATH = true,
    RECOVER_CORPSE = true,
    RESURRECT = true,
    RESURRECT_NO_SICKNESS = true,
    RESURRECT_NO_TIMER = true,
    AREA_SPIRIT_HEAL = true,
    CONFIRM_SUMMON = true,
}

local NON_ESSENTIAL_YIELD_FRAMES = {
    "WOWEnginePointNagBanner",
    "WOWEngineLegacyPointToast",
    "WOWEngineWaveGatePrompt",
    "WOWEngineTrainerRangeAlert",
    "WOWEngineMutedReEnablePrompt",
    "WOWEngineVendorRecipeAlertFrame",
    "WOWEngineProfGateToastFrame",
    "WOWEnginePvPBisToastFrame",
    "WOWEngineSleepingBagArrowFrame",
    "WOWEngineMinimapMenu",
    "WOWEngineMuteDurationMenu",
    "WOWEnginePerfHUDMenu",
    "WOWEngineLocationDropdownMenu",
    "WOWEngineTrainerCityDropdown",
}

function NS:IsBlizzardCriticalPopupVisible()
    for i = 1, 4 do
        local sp = _G["StaticPopup" .. i]
        if sp and type(sp.IsShown) == "function" then
            local okS, shown = pcall(sp.IsShown, sp)
            if okS and shown then
                local which = sp.which
                if type(which) == "string" and CRITICAL_BLIZZARD_POPUPS[which] then
                    return true, which
                end
            end
        end
    end
    return false, nil
end

function NS:ShouldYieldToDeathOrResPopup()
    if type(UnitIsDeadOrGhost) == "function" then
        local okD, deadOrGhost = pcall(UnitIsDeadOrGhost, "player")
        if okD and deadOrGhost == true then
            return true
        end
    end
    if NS:IsBlizzardCriticalPopupVisible() then
        return true
    end
    return false
end

function NS:YieldNonEssentialAlertsForCriticalPopup()
    for _, frameName in ipairs(NON_ESSENTIAL_YIELD_FRAMES) do
        local f = _G[frameName]
        if f and type(f.IsShown) == "function" and type(f.Hide) == "function" then
            local okS, shown = pcall(f.IsShown, f)
            if okS and shown then
                pcall(f.Hide, f)
            end
        end
    end
end

local function InitDeathPopupYieldGuard()
    local deathYieldFrame = CreateFrame("Frame")
    pcall(deathYieldFrame.RegisterEvent, deathYieldFrame, "PLAYER_DEAD")
    pcall(deathYieldFrame.RegisterEvent, deathYieldFrame, "RESURRECT_REQUEST")
    pcall(deathYieldFrame.RegisterEvent, deathYieldFrame, "CORPSE_IN_RANGE")
    deathYieldFrame:SetScript("OnEvent", function()
        NS:YieldNonEssentialAlertsForCriticalPopup()
    end)

    if type(hooksecurefunc) == "function" and type(StaticPopup_Show) == "function" then
        pcall(hooksecurefunc, "StaticPopup_Show", function(which)
            if type(which) == "string" and CRITICAL_BLIZZARD_POPUPS[which] then
                NS:YieldNonEssentialAlertsForCriticalPopup()
            end
        end)
    end
end
InitDeathPopupYieldGuard()

-- ============================================================================
-- FU-117: Shared Screen Anchor Across Spreadsheets & Graphic Matrices (v1.70.1)
-- ============================================================================
function NS:SyncSharedMatrixPosition(frame)
    if type(frame) ~= "table" then return nil end
    if type(frame.IsForbidden) == "function" then
        local okF, forb = pcall(frame.IsForbidden, frame)
        if okF and forb then return nil end
    end
    NS:EnsureDB()
    local uiW = (UIParent and type(UIParent.GetWidth) == "function" and tonumber(UIParent:GetWidth())) or 0
    local uiH = (UIParent and type(UIParent.GetHeight) == "function" and tonumber(UIParent:GetHeight())) or 0
    local cx, cy = nil, nil
    if type(frame.GetCenter) == "function" then
        local okC, x, y = pcall(frame.GetCenter, frame)
        if okC and type(x) == "number" and type(y) == "number" then
            cx, cy = x, y
        end
    end
    if cx and cy and uiW > 0 and uiH > 0 then
        local ux, uy = uiW * 0.5, uiH * 0.5
        if UIParent and type(UIParent.GetCenter) == "function" then
            local okU, pux, puy = pcall(UIParent.GetCenter, UIParent)
            if okU and type(pux) == "number" and type(puy) == "number" then
                ux, uy = pux, puy
            end
        end
        WOWEngineDB.sharedMatrixAnchor = {
            point = "CENTER",
            x = math.floor((cx - ux) + 0.5),
            y = math.floor((cy - uy) + 0.5),
        }
        return WOWEngineDB.sharedMatrixAnchor
    end
    if type(frame.GetPoint) == "function" then
        local okP, pt, _, _, ox, oy = pcall(frame.GetPoint, frame, 1)
        if okP and type(pt) == "string" and pt ~= "" and type(ox) == "number" and type(oy) == "number" then
            WOWEngineDB.sharedMatrixAnchor = {
                point = pt,
                x = math.floor(ox + 0.5),
                y = math.floor(oy + 0.5),
            }
            return WOWEngineDB.sharedMatrixAnchor
        end
    end
    return WOWEngineDB and WOWEngineDB.sharedMatrixAnchor or nil
end

function NS:ApplySharedMatrixPosition(frame)
    if type(frame) ~= "table" or type(frame.SetPoint) ~= "function" then return false end
    if type(frame.IsForbidden) == "function" then
        local okF, forb = pcall(frame.IsForbidden, frame)
        if okF and forb then return false end
    end
    NS:EnsureDB()
    local anc = type(WOWEngineDB) == "table" and WOWEngineDB.sharedMatrixAnchor or nil
    if type(anc) ~= "table" or type(anc.x) ~= "number" or type(anc.y) ~= "number" then
        return false
    end
    local pt = (type(anc.point) == "string" and anc.point ~= "") and anc.point or "CENTER"
    local ox, oy = anc.x, anc.y
    if pt == "CENTER" and UIParent and type(UIParent.GetWidth) == "function" and type(frame.GetWidth) == "function" then
        local uiW = tonumber(UIParent:GetWidth()) or 0
        local uiH = tonumber(UIParent:GetHeight()) or 0
        local fw = tonumber(frame:GetWidth()) or 0
        local fh = tonumber(frame:GetHeight()) or 0
        if uiW > fw and fw > 0 then
            local maxX = math.max(0, (uiW - fw) * 0.5 - 6)
            ox = math.max(-maxX, math.min(maxX, ox))
        end
        if uiH > fh and fh > 0 then
            local maxY = math.max(0, (uiH - fh) * 0.5 - 6)
            oy = math.max(-maxY, math.min(maxY, oy))
        end
    end
    if type(frame.ClearAllPoints) == "function" then
        pcall(frame.ClearAllPoints, frame)
    end
    pcall(frame.SetPoint, frame, pt, UIParent, pt, ox, oy)
    return true
end
