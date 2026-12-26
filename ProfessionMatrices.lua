local addonName, NS = ...
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

NS.ProfessionMatrices = NS.ProfessionMatrices or {}
local PM = NS.ProfessionMatrices

PM.tqFrame = nil
PM.masterFrame = nil
PM.repFrame = nil
PM.bookFrame = nil
PM.tqProfFilter = "ALL"
PM.tqSourceFilter = "ALL" -- "ALL", "trainer", "quest"
PM.tqOnlyUnlearned = true
PM.repFactionFilter = "ALL"
PM.repProfFilter = "ALL"
PM.repOnlyUnlearned = true
PM.bookProfFilter = "ALL"
PM.bookOriginFilter = "ALL" -- "ALL", "vendor", "drop", "quest"
PM.bookOnlyUnlearned = true
PM.masterViewMode = "prof" -- "prof" (By Profession + Overview/Drilldown) or "roster" (Across Roster)
PM.masterSelectedProf = nil
PM.masterSourceFilter = "ALL" -- "ALL", "vendor", "trainer", "quest", "drop", "book", "camp"
PM.masterLocFilter = "ALL"    -- "ALL", "MAJOR_CITIES", "TOWNS_OUTPOSTS", "SUBZONE:<name>", "ZONE:<name>"
PM.masterStatusFilter = "missing" -- "missing", "learned", "all"
PM.masterCharFilter = nil     -- nil (default: active player in prof view / All Roster in roster view), "ALL_ROSTER", or exact charName
PM.masterShowDrill = false
PM.masterCharPage = 1
PM.profWindowButtons = {}
PM.profWindowRepButtons = {}
PM.initialized = false

local TRACKED_PROFS = {
    "Alchemy",
    "Blacksmithing",
    "Cooking",
    "Enchanting",
    "Engineering",
    "First Aid",
    "Fishing",
    "Herbalism",
    "Leatherworking",
    "Mining",
    "Skinning",
    "Tailoring",
}

local PROF_LOOKUP_LOW = {}
for _, p in ipairs(TRACKED_PROFS) do
    PROF_LOOKUP_LOW[string.lower(p)] = p
end

local function NormalizeProf(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local low = string.lower(raw)
    if PROF_LOOKUP_LOW[low] then return PROF_LOOKUP_LOW[low] end
    for k, canon in pairs(PROF_LOOKUP_LOW) do
        if string.find(low, k, 1, true) then
            return canon
        end
    end
    return nil
end

local function NormalizeRecipeKey(name)
    if type(name) ~= "string" then return nil end
    local s = string.lower(name)
    s = string.gsub(s, "^%s*recipe:%s*", "")
    s = string.gsub(s, "^%s*pattern:%s*", "")
    s = string.gsub(s, "^%s*plans:%s*", "")
    s = string.gsub(s, "^%s*schematic:%s*", "")
    s = string.gsub(s, "^%s*formula:%s*", "")
    s = string.gsub(s, "^%s*manual:%s*", "")
    s = string.gsub(s, "^%s*book:%s*", "")
    s = string.gsub(s, "^%s*technique:%s*", "")
    s = string.gsub(s, "^%s*(.-)%s*$", "%1")
    if s == "" then return nil end
    return s
end

-- ============================================================
-- MUTUAL EXCLUSION MANAGER (ALL MATRIX WINDOWS)
-- ============================================================
-- Opening any Matrix window automatically closes all other open Matrix windows
-- so frames never stack or overlap on screen.
function NS:CloseOtherMatrices(keepId)
    local keep = string.lower(tostring(keepId or ""))
    local function safeHide(f)
        if type(f) ~= "table" then return end
        if type(f.IsForbidden) == "function" then
            local okF, forb = pcall(f.IsForbidden, f)
            if okF and forb then return end
        end
        if type(f.IsShown) == "function" and type(f.Hide) == "function" then
            local ok, shown = pcall(f.IsShown, f)
            if ok and shown then
                pcall(f.Hide, f)
            end
        end
    end

    if keep ~= "vendor" then
        safeHide(NS.VendorRecipeAlert and NS.VendorRecipeAlert.matrixFrame)
        safeHide(_G.WOWEngineRecipeMatrixFrame)
    end
    if keep ~= "trainerquest" and keep ~= "tq" then
        safeHide(PM.tqFrame)
        safeHide(_G.WOWEngineTrainerQuestMatrixFrame)
    end
    if keep ~= "master" and keep ~= "profmaster" then
        safeHide(PM.masterFrame)
        safeHide(_G.WOWEngineMasterProfMatrixFrame)
    end
    if keep ~= "reputation" and keep ~= "rep" then
        safeHide(PM.repFrame)
        safeHide(_G.WOWEngineRepRecipeMatrixFrame)
    end
    if keep ~= "book" and keep ~= "books" then
        safeHide(PM.bookFrame)
        safeHide(_G.WOWEngineBookRecipeMatrixFrame)
    end
    if keep ~= "worlddrop" and keep ~= "drops" and keep ~= "worlddrops" then
        safeHide(PM.worldDropFrame)
        safeHide(_G.WOWEngineWorldDropMatrixFrame)
    end
    if keep ~= "camp" and keep ~= "camps" and keep ~= "campfeatures" then
        safeHide(PM.campFrame)
        safeHide(_G.WOWEngineCampMatrixFrame)
    end
    if keep ~= "boeresale" and keep ~= "resale" then
        safeHide(PM.boeResaleFrame)
        safeHide(_G.WOWEngineBoEResaleMatrixFrame)
        safeHide(PM.boeVendorPreviewFrame)
        safeHide(_G.WOWEngineBoEVendorPreviewFrame)
    end
    if keep ~= "matsprofit" and keep ~= "mats" then
        safeHide(PM.matsProfitFrame)
        safeHide(_G.WOWEngineMatsProfitMatrixFrame)
    end
    if keep ~= "perf" and keep ~= "performance" then
        safeHide(NS.PerformanceTracker and NS.PerformanceTracker.matrixFrame)
        safeHide(_G.WOWEnginePerfMatrixFrame)
        safeHide(_G.WOWEnginePerfHUDManagerFrame)
    end
    if keep ~= "bag" then
        safeHide(NS.BagRouter and NS.BagRouter.matrixFrame)
        safeHide(_G.WOWEngineBagPriorityMatrixFrame)
    end
    if keep ~= "ledger" then
        safeHide(NS.BankSorter and NS.BankSorter.ledgerFrame)
        safeHide(_G.WOWEngineWealthLedgerFrame)
    end
    if keep ~= "mappins" and keep ~= "pins" then
        safeHide(NS.MapPins and NS.MapPins.controlFrame)
        safeHide(_G.WOWEngineMapPinsFrame)
    end
    if keep ~= "hub" and keep ~= "matrices" then
        safeHide(_G.WOWEngineMatricesHubFrame)
    end
    if keep ~= "statcaps" and keep ~= "bis" then
        safeHide(NS.StatCapsUI and NS.StatCapsUI.frame)
        safeHide(_G.WOWEngineStatCapsFrame)
        safeHide(NS.StatCapsUI and NS.StatCapsUI.fullBisFrame)
        safeHide(_G.WOWEngineFullBracketBisFrame)
    end
    if keep ~= "guide" then
        safeHide(NS.GuideReferenceUI and NS.GuideReferenceUI.frame)
        safeHide(_G.WOWEngineGuideReferenceFrame)
    end
    if keep ~= "onboarding" and keep ~= "setup" then
        safeHide(NS.Onboarding and NS.Onboarding.frame)
        safeHide(_G.WOWEngineOnboardingFrame)
        safeHide(_G.WOWEngineCustomAdditionsFrame)
        safeHide(_G.WOWEngineCustomExclusionsFrame)
        safeHide(_G.WOWEngineComprehensionFrame)
        safeHide(_G.WOWEngineRepConfigFrame)
        safeHide(_G.WOWEngineSharedPriorityFrame)
    end
    safeHide(_G.WOWEngineBagSourcesFrame)
    safeHide(_G.WOWEnginePerfGraphFrame)
    safeHide(_G.WOWEngineMutedManagerFrame)
    safeHide(_G.WOWEngineTrainerPinFrame)
    safeHide(_G.WOWEngineManageAltsFrame)
    safeHide(_G.WOWEngineWaveWizardFrame)
    safeHide(_G.WOWEngineWaveProcessFrame)
    if keep ~= "guildbank" and keep ~= "gbank" then
        safeHide(_G.WOWEngineGuildBankConfigFrame)
    end
    if keep ~= "specialty" and keep ~= "guard" then
        safeHide(_G.WOWEngineSpecialtyManagerFrame)
        safeHide(_G.WOWEngineSpecialtyTagDialog)
    end
    if keep ~= "wave" then
        local wf = (NS.WaveTracker and NS.WaveTracker.frame) or _G.WOWEngineWaveTrackerFrame
        safeHide(wf)
    end
    if keep ~= "dungeonbis" and keep ~= "dungeon_bis" then
        safeHide(NS.DungeonBisTracker and NS.DungeonBisTracker.frame)
        safeHide(_G.WOWEngineDungeonBisFrame)
    end
    if keep ~= "gantt" and keep ~= "wavegantt" and keep ~= "wave_gantt" then
        safeHide(NS.WaveGantt and NS.WaveGantt.frame)
        safeHide(_G.WOWEngineWaveGanttFrame)
    end
    safeHide(_G.WOWEngineMatrixSwitcherMenu)
    if NS and NS.VendorRecipeAlert and NS.VendorRecipeAlert.locDropdownMenu then
        safeHide(NS.VendorRecipeAlert.locDropdownMenu)
    end
    safeHide(_G.WOWEngineLocationDropdownMenu)
    if GameTooltip and type(GameTooltip.Hide) == "function" then
        pcall(GameTooltip.Hide, GameTooltip)
    end
end
NS.CloseOtherWOWEnginePanels = NS.CloseOtherMatrices

-- ============================================================
-- COMPLETE FACTION-SEPARATED QUEST, TRAINER & DROP RECIPE DATA
-- Exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- ============================================================

-- 1. Quest-Reward Recipes & Profession Unlocks (Horde / Alliance / Neutral / WoW Forever)
PM.QUEST_RECIPES = {
    -- Alliance Cooking Quests
    { name = "Recipe: Kaldorei Spider Kabob", prof = "Cooking", reqSkill = 10, faction = "Alliance", itemID = 5482, spellID = 6412, questID = 4161, npc = "Zarrin", questName = "Recipe of the Kaldorei", zone = "Teldrassil", x = 57.1, y = 61.3 },
    { name = "Recipe: Beer Basted Boar Ribs", prof = "Cooking", reqSkill = 25, faction = "Alliance", itemID = 2889, spellID = 2795, questID = 384, npc = "Ragnar Thunderbrew", questName = "Beer Basted Boar Ribs", zone = "Dun Morogh", x = 46.8, y = 52.4 },
    { name = "Recipe: Goretusk Liver Pie", prof = "Cooking", reqSkill = 50, faction = "Alliance", itemID = 2697, spellID = 2542, questID = 22, npc = "Salma Saldean", questName = "Goretusk Liver Pie", zone = "Westfall", x = 56.4, y = 30.6 },
    { name = "Recipe: Westfall Stew", prof = "Cooking", reqSkill = 75, faction = "Alliance", itemID = 728, spellID = 2543, questID = 38, npc = "Salma Saldean", questName = "Westfall Stew", zone = "Westfall", x = 56.4, y = 30.6 },
    { name = "Recipe: Crocolisk Steak", prof = "Cooking", reqSkill = 80, faction = "Alliance", itemID = 3678, spellID = 3370, questID = 385, npc = "Marek Ironheart", questName = "Crocolisk Hunting", zone = "Loch Modan", x = 81.8, y = 61.7 },
    { name = "Recipe: Redridge Goulash", prof = "Cooking", reqSkill = 100, faction = "Alliance", itemID = 2699, spellID = 2547, questID = 92, npc = "Chef Breanna", questName = "Redridge Goulash", zone = "Redridge Mountains", x = 22.6, y = 44.0 },
    { name = "Recipe: Seasoned Wolf Kabob", prof = "Cooking", reqSkill = 100, faction = "Alliance", itemID = 2701, spellID = 2549, questID = 90, npc = "Chef Grual", questName = "Seasoned Wolf Kabob", zone = "Duskwood", x = 73.9, y = 43.5 },
    { name = "Recipe: Gooey Spider Cake", prof = "Cooking", reqSkill = 110, faction = "Alliance", itemID = 3683, spellID = 3377, questID = 93, npc = "Chef Grual", questName = "Dusky Crab Cakes", zone = "Duskwood", x = 73.9, y = 43.5 },
    { name = "Recipe: Murloc Fin Soup", prof = "Cooking", reqSkill = 90, faction = "Alliance", itemID = 3680, spellID = 3372, questID = 127, npc = "Dockmaster Baren", questName = "Selling Fish", zone = "Redridge Mountains", x = 27.7, y = 47.3 },
    { name = "Recipe: Soothing Turtle Bisque", prof = "Cooking", reqSkill = 175, faction = "Alliance", itemID = 3737, spellID = 3400, questID = 555, npc = "Chef Jessen", questName = "Soothing Turtle Bisque", zone = "Hillsbrad Foothills", x = 51.8, y = 58.7 },

    -- Horde Cooking Quests
    { name = "Recipe: Dig Rat Stew", prof = "Cooking", reqSkill = 90, faction = "Horde", itemID = 5487, spellID = 6417, questID = 862, npc = "Grub", questName = "Dig Rat Stew", zone = "The Barrens", x = 55.3, y = 31.8 },
    { name = "Recipe: Soothing Turtle Bisque", prof = "Cooking", reqSkill = 175, faction = "Horde", itemID = 3737, spellID = 3400, questID = 7321, npc = "Christoph Jeffcoat", questName = "Soothing Turtle Bisque", zone = "Hillsbrad Foothills", x = 62.4, y = 19.1 },

    -- Neutral & Artisan Cooking Quests + WoW Forever Custom Quests
    { name = "Recipe: Barbecued Buzzard Wing", prof = "Cooking", reqSkill = 175, faction = "Neutral", itemID = 4609, spellID = 4094, bop = true, questID = 703, npc = "Rigglefuzz", questName = "Barbecued Buzzard Wings", zone = "Badlands", x = 42.4, y = 52.9 },
    { name = "Smoked Desert Dumplings", prof = "Cooking", reqSkill = 285, faction = "Neutral", itemID = nil, spellID = 24801, questID = 8313, npc = "Calandrath", questName = "Sharing the Knowledge", zone = "Silithus", x = 51.8, y = 39.1, note = "Direct spell reward (Req Cooking 285)" },
    { name = "Artisan Cooking (Clamlette Surprise)", prof = "Cooking", reqSkill = 225, unlockCap = 300, faction = "Neutral", itemID = nil, spellID = 18260, questID = 6610, npc = "Dirge Quikcleave", questName = "Clamlette Surprise", zone = "Tanaris", x = 52.6, y = 28.0, note = "Unlocks Artisan Cooking (225-300)" },
    { name = "Goldthorn Tea", prof = "Cooking", reqSkill = 175, faction = "Neutral", itemID = nil, spellID = 13028, npc = "Henry Stern", questName = "Taught by Henry Stern (RFD)", zone = "The Barrens", x = 49.0, y = 94.0, note = "Razorfen Downs (inside dungeon dialogue)" },
    { name = "Recipe: Dirge's Kickin' Chimaerok Chops", prof = "Cooking", reqSkill = 300, faction = "Neutral", itemID = 21025, spellID = 25659, questID = 8586, npc = "Dirge Quikcleave", questName = "Dirge's Kickin' Chimaerok Chops", zone = "Tanaris", x = 52.6, y = 28.0, event = "AQ Scepter Chain (Brood of Nozdormu)", eventNote = "Only available during Ahn'Qiraj Scepter World Event / Phase-Gated Chain" },
    { name = "Recipe: Skywall Souffle", prof = "Cooking", reqSkill = 25, itemID = 263511, spellID = 1270633, questID = 92553, bop = false, faction = "Neutral", npc = "Raan Wildwind", questName = "Restocking the Larders", zone = "Zephras Isle", x = 50.4, y = 51.2, reagents = { { name = "Mild Spices" }, { name = "Small Egg", qty = 1 } }, note = "WoW Forever Custom Cooking Quest (Reagents: Mild Spices, 1x Small Egg)" },
    { name = "Recipe: Pincer Bites", prof = "Cooking", reqSkill = 35, itemID = 263513, spellID = 1270635, questID = 93317, bop = false, faction = "Neutral", npc = "Quest Giver (Crab Season)", questName = "Crab Season", zone = "Zephras Isle", x = nil, y = nil, reagents = { { name = "Mild Spices" } }, note = "WoW Forever Custom Cooking Quest on Zephras Isle (Reagents: Mild Spices)" },

    -- First Aid Quests (Faction Separated + Verified WoW: Forever 1.60.1 Quests)
    { name = "Artisan First Aid (Triage)", prof = "First Aid", reqSkill = 225, unlockCap = 300, faction = "Alliance", itemID = nil, spellID = 10846, questID = 6624, altQuestIDs = { 6622, 6624 }, npc = "Doctor Gustaf VanHowzen", questName = "Triage (Theramore)", zone = "Dustwallow Marsh", x = 67.8, y = 49.0, note = "Req Lv 35 & 225 First Aid — Unlocks Artisan First Aid (225-300)" },
    { name = "Artisan First Aid (Triage)", prof = "First Aid", reqSkill = 225, unlockCap = 300, faction = "Horde", itemID = nil, spellID = 10846, questID = 6622, altQuestIDs = { 6622, 6624 }, npc = "Doctor Gregory Victor", questName = "Triage (Hammerfall)", zone = "Arathi Highlands", x = 73.4, y = 36.8, note = "Req Lv 35 & 225 First Aid — Unlocks Artisan First Aid (225-300)" },
    { name = "Manual: Powerful Poultice", prof = "First Aid", reqSkill = 280, faction = "Neutral", itemID = 255731, spellID = 1259345, questID = 86812, npc = "Elder Bramblesnap", questName = "Transmuted Tincture", zone = "Azshara", x = 41.7, y = 19.5, note = "WoW Forever First Aid Quest" },
    { name = "Manual: Major Healing Potion", prof = "First Aid", reqSkill = 275, faction = "Horde", itemID = 255729, spellID = 1244436, questID = 96622, npc = "Ortak Lomgok", questName = "A Rest Without Pain", zone = "Mount Hyjal", x = 12.9, y = 52.9, note = "WoW Forever Horde Quest (also sold by Neutral rare vendor Pexmit)" },

    -- Alchemy Quests & Discoveries
    { name = "Recipe: Elixir of Frost Power", prof = "Alchemy", reqSkill = 190, faction = "Alliance", itemID = 17709, spellID = 21923, questID = 7045, randomReward = true, npc = "Wulmort Jinglepocket / Greatfather Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Ironforge", x = 33.4, y = 67.3, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Recipe: Elixir of Frost Power", prof = "Alchemy", reqSkill = 190, faction = "Horde", itemID = 17709, spellID = 21923, questID = 6984, randomReward = true, npc = "Kaymard Copperpinch / Great-father Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Orgrimmar", x = 53.2, y = 66.5, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Restorative Potion", prof = "Alchemy", reqSkill = 195, faction = "Horde", itemID = nil, spellID = 11452, questID = 2203, altQuestIDs = { 2203, 2501 }, npc = "Jarkal Mossmeld", questName = "Badlands Reagent Run II", zone = "Badlands", x = 2.6, y = 46.1, note = "Direct spell reward (Req Alchemy 195)" },
    { name = "Restorative Potion", prof = "Alchemy", reqSkill = 195, faction = "Alliance", itemID = nil, spellID = 11452, questID = 2501, altQuestIDs = { 2203, 2501 }, npc = "Ghak Healtouch", questName = "Badlands Reagent Run II", zone = "Loch Modan", x = 37.0, y = 49.2, note = "Direct spell reward (Req Alchemy 195)" },
    { name = "Troll's Blood Elixir", prof = "Alchemy", reqSkill = 180, faction = "Neutral", itemID = nil, spellID = 3451, npc = "Henry Stern", questName = "Taught by Henry Stern (RFD)", zone = "The Barrens", x = 49.0, y = 94.0, note = "Razorfen Downs (inside dungeon dialogue)" },

    -- Blacksmithing Specialization & Quest Plans (Faction Separated)
    { name = "Plans: Weaponsmithing Specialization", prof = "Blacksmithing", reqSkill = 200, faction = "Horde", itemID = nil, spellID = 9787, questID = 5302, altQuestIDs = { 5284, 5302 }, npc = "Borgosh Corebender", questName = "The Way of the Weaponsmith", zone = "Orgrimmar", x = 79.8, y = 23.6 },
    { name = "Plans: Armorsmithing Specialization", prof = "Blacksmithing", reqSkill = 200, faction = "Horde", itemID = nil, spellID = 9788, questID = 5301, altQuestIDs = { 5283, 5301 }, npc = "Okothos Ironrager", questName = "The Art of the Armorsmith", zone = "Orgrimmar", x = 79.8, y = 23.8 },
    { name = "Plans: Weaponsmithing Specialization", prof = "Blacksmithing", reqSkill = 200, faction = "Alliance", itemID = nil, spellID = 9787, questID = 5284, altQuestIDs = { 5284, 5302 }, npc = "Ironus Coldsteel", questName = "The Way of the Weaponsmith", zone = "Ironforge", x = 50.5, y = 43.3 },
    { name = "Plans: Armorsmithing Specialization", prof = "Blacksmithing", reqSkill = 200, faction = "Alliance", itemID = nil, spellID = 9788, questID = 5283, altQuestIDs = { 5283, 5301 }, npc = "Grumnus Steelshaper", questName = "The Art of the Armorsmith", zone = "Ironforge", x = 50.2, y = 42.8 },
    { name = "Plans: Imperial Plate Belt", prof = "Blacksmithing", reqSkill = 240, faction = "Neutral", itemID = 12688, spellID = 16647, bop = true, questID = 7653, npc = "Derotain Mudsipper", questName = "Imperial Plate Belt", zone = "Tanaris", x = 51.4, y = 28.7 },
    { name = "Plans: Imperial Plate Shoulders", prof = "Blacksmithing", reqSkill = 240, faction = "Neutral", itemID = 12687, spellID = 16646, bop = true, questID = 7659, npc = "Derotain Mudsipper", questName = "Imperial Plate Shoulders", zone = "Tanaris", x = 51.4, y = 28.7 },
    { name = "Plans: Imperial Plate Bracers", prof = "Blacksmithing", reqSkill = 245, faction = "Neutral", itemID = 12690, spellID = 16649, bop = true, questID = 7655, npc = "Derotain Mudsipper", questName = "Imperial Plate Bracers", zone = "Tanaris", x = 51.4, y = 28.7 },
    { name = "Plans: Imperial Plate Boots", prof = "Blacksmithing", reqSkill = 270, faction = "Neutral", itemID = 12700, spellID = 16657, bop = true, questID = 7654, npc = "Derotain Mudsipper", questName = "Imperial Plate Boots", zone = "Tanaris", x = 51.4, y = 28.7 },
    { name = "Plans: Imperial Plate Helm", prof = "Blacksmithing", reqSkill = 270, faction = "Neutral", itemID = 12701, spellID = 16658, bop = true, questID = 7657, npc = "Derotain Mudsipper", questName = "Imperial Plate Helm", zone = "Tanaris", x = 51.4, y = 28.7 },
    { name = "Plans: Imperial Plate Chest", prof = "Blacksmithing", reqSkill = 275, faction = "Neutral", itemID = 12705, spellID = 16663, bop = true, questID = 7656, npc = "Derotain Mudsipper", questName = "Imperial Plate Chest", zone = "Tanaris", x = 51.4, y = 28.7 },
    { name = "Plans: Imperial Plate Leggings", prof = "Blacksmithing", reqSkill = 280, faction = "Neutral", itemID = 12715, spellID = 16730, bop = true, questID = 7658, npc = "Derotain Mudsipper", questName = "Imperial Plate Leggings", zone = "Tanaris", x = 51.4, y = 28.7 },
    { name = "Plans: Ornate Mithril Pants", prof = "Blacksmithing", reqSkill = 195, faction = "Neutral", itemID = 7983, spellID = 9945, bop = true, questID = 2761, npc = "Galvan the Ancient", questName = "Smelt On, Smelt Off", zone = "Stranglethorn Vale", x = 50.6, y = 20.5 },
    { name = "Plans: Ornate Mithril Gloves", prof = "Blacksmithing", reqSkill = 195, faction = "Neutral", itemID = 7984, spellID = 9950, bop = true, questID = 2762, npc = "Galvan the Ancient", questName = "The Great Silver Deceiver", zone = "Stranglethorn Vale", x = 50.6, y = 20.5 },
    { name = "Plans: Ornate Mithril Shoulders", prof = "Blacksmithing", reqSkill = 200, faction = "Neutral", itemID = 7985, spellID = 9952, bop = true, questID = 2763, npc = "Galvan the Ancient", questName = "The Art of the Imbue", zone = "Stranglethorn Vale", x = 50.6, y = 20.5 },

    -- Engineering Specialization Quests (Faction Separated)
    { name = "Schematic: Gnomish Engineering Specialization", prof = "Engineering", reqSkill = 200, faction = "Alliance", itemID = nil, spellID = 20219, questID = 3641, altQuestIDs = { 3641, 3643 }, npc = "Tinkmaster Overspark", questName = "Show Your Work (Gnomish)", zone = "Ironforge", x = 69.5, y = 50.2 },
    { name = "Schematic: Gnomish Engineering Specialization", prof = "Engineering", reqSkill = 200, faction = "Horde", itemID = nil, spellID = 20219, questID = 3643, altQuestIDs = { 3641, 3643 }, npc = "Oglethorpe Obnoticus", questName = "Show Your Work (Gnomish)", zone = "Stranglethorn Vale", x = 28.3, y = 76.3 },
    { name = "Schematic: Goblin Engineering Specialization", prof = "Engineering", reqSkill = 200, faction = "Neutral", itemID = nil, spellID = 20222, questID = 3639, npc = "Nixx Sprocketspring", questName = "Show Your Work (Goblin)", zone = "Tanaris", x = 52.4, y = 27.3 },
    { name = "Tranquil Mechanical Yeti", prof = "Engineering", reqSkill = 250, faction = "Neutral", itemID = nil, spellID = 26011, questID = 8798, npc = "Umi Rumplesnicker", questName = "A Yeti of Your Own", zone = "Winterspring", x = 60.9, y = 37.6, note = "Direct spell reward (Req Engineering 250)" },

    -- Leatherworking Specialization Quests & Wild Leather Armor (Faction Separated)
    { name = "Pattern: Elemental Leatherworking", prof = "Leatherworking", reqSkill = 225, faction = "Horde", itemID = nil, spellID = 10658, questID = 5146, altQuestIDs = { 5144, 5146 }, npc = "Brumn Winterhoof", questName = "Elemental Leatherworking", zone = "Arathi Highlands", x = 28.2, y = 45.0 },
    { name = "Pattern: Elemental Leatherworking", prof = "Leatherworking", reqSkill = 225, faction = "Alliance", itemID = nil, spellID = 10658, questID = 5144, altQuestIDs = { 5144, 5146 }, npc = "Sarah Tanner", questName = "Elemental Leatherworking", zone = "Searing Gorge", x = 63.7, y = 75.7 },
    { name = "Pattern: Dragonscale Leatherworking", prof = "Leatherworking", reqSkill = 225, faction = "Horde", itemID = nil, spellID = 10656, questID = 5145, altQuestIDs = { 5141, 5145 }, npc = "Thorkaf Dragoneye", questName = "Dragonscale Leatherworking", zone = "Badlands", x = 62.2, y = 57.6 },
    { name = "Pattern: Dragonscale Leatherworking", prof = "Leatherworking", reqSkill = 225, faction = "Alliance", itemID = nil, spellID = 10656, questID = 5141, altQuestIDs = { 5141, 5145 }, npc = "Peter Galen", questName = "Dragonscale Leatherworking", zone = "Azshara", x = 37.5, y = 65.5 },
    { name = "Pattern: Tribal Leatherworking", prof = "Leatherworking", reqSkill = 225, faction = "Horde", itemID = nil, spellID = 10660, questID = 5148, altQuestIDs = { 5143, 5148 }, npc = "Se'Jib", questName = "Tribal Leatherworking", zone = "Stranglethorn Vale", x = 36.7, y = 34.2 },
    { name = "Pattern: Tribal Leatherworking", prof = "Leatherworking", reqSkill = 225, faction = "Alliance", itemID = nil, spellID = 10660, questID = 5143, altQuestIDs = { 5143, 5148 }, npc = "Caryssia Moonhunter", questName = "Tribal Leatherworking", zone = "Feralas", x = 89.4, y = 46.5 },
    { name = "Pattern: Wild Leather Shoulders", prof = "Leatherworking", reqSkill = 195, faction = "Horde", itemID = 8403, spellID = 10529, bop = true, questID = 2855, npc = "Jangdor Swiftstrider", questName = "Wild Leather Shoulders", zone = "Feralas", x = 74.4, y = 42.9 },
    { name = "Pattern: Wild Leather Shoulders", prof = "Leatherworking", reqSkill = 195, faction = "Alliance", itemID = 8403, spellID = 10529, bop = true, questID = 2848, npc = "Pratt McGrubben", questName = "Wild Leather Shoulders", zone = "Feralas", x = 30.6, y = 42.7 },
    { name = "Pattern: Wild Leather Vest", prof = "Leatherworking", reqSkill = 200, faction = "Horde", itemID = 8404, spellID = 10544, bop = true, questID = 2856, npc = "Jangdor Swiftstrider", questName = "Wild Leather Vest", zone = "Feralas", x = 74.4, y = 42.9 },
    { name = "Pattern: Wild Leather Vest", prof = "Leatherworking", reqSkill = 200, faction = "Alliance", itemID = 8404, spellID = 10544, bop = true, questID = 2849, npc = "Pratt McGrubben", questName = "Wild Leather Vest", zone = "Feralas", x = 30.6, y = 42.7 },
    { name = "Pattern: Wild Leather Helmet", prof = "Leatherworking", reqSkill = 200, faction = "Horde", itemID = 8405, spellID = 10546, bop = true, questID = 2857, npc = "Jangdor Swiftstrider", questName = "Wild Leather Helmet", zone = "Feralas", x = 74.4, y = 42.9 },
    { name = "Pattern: Wild Leather Helmet", prof = "Leatherworking", reqSkill = 200, faction = "Alliance", itemID = 8405, spellID = 10546, bop = true, questID = 2850, npc = "Pratt McGrubben", questName = "Wild Leather Helmet", zone = "Feralas", x = 30.6, y = 42.7 },
    { name = "Pattern: Wild Leather Boots", prof = "Leatherworking", reqSkill = 220, faction = "Horde", itemID = 8406, spellID = 10566, bop = true, questID = 2858, npc = "Jangdor Swiftstrider", questName = "Wild Leather Boots", zone = "Feralas", x = 74.4, y = 42.9 },
    { name = "Pattern: Wild Leather Boots", prof = "Leatherworking", reqSkill = 220, faction = "Alliance", itemID = 8406, spellID = 10566, bop = true, questID = 2851, npc = "Pratt McGrubben", questName = "Wild Leather Boots", zone = "Feralas", x = 30.6, y = 42.7 },
    { name = "Pattern: Wild Leather Leggings", prof = "Leatherworking", reqSkill = 225, faction = "Horde", itemID = 8407, spellID = 10572, bop = true, questID = 2859, npc = "Jangdor Swiftstrider", questName = "Wild Leather Leggings", zone = "Feralas", x = 74.4, y = 42.9 },
    { name = "Pattern: Wild Leather Leggings", prof = "Leatherworking", reqSkill = 225, faction = "Alliance", itemID = 8407, spellID = 10572, bop = true, questID = 2852, npc = "Pratt McGrubben", questName = "Wild Leather Leggings", zone = "Feralas", x = 30.6, y = 42.7 },
    { name = "Pattern: Wild Leather Cloak", prof = "Leatherworking", reqSkill = 225, faction = "Horde", itemID = 8408, spellID = 10574, bop = true, questID = 2860, npc = "Jangdor Swiftstrider", questName = "Master of the Wild Leather", zone = "Feralas", x = 74.4, y = 42.9 },
    { name = "Pattern: Wild Leather Cloak", prof = "Leatherworking", reqSkill = 225, faction = "Alliance", itemID = 8408, spellID = 10574, bop = true, questID = 2853, npc = "Pratt McGrubben", questName = "Master of the Wild Leather", zone = "Feralas", x = 30.6, y = 42.7 },

    -- Tailoring & Enchanting Quests
    { name = "Gordok Ogre Suit", prof = "Tailoring", reqSkill = 275, faction = "Neutral", itemID = nil, spellID = 22813, questID = 5518, npc = "Knot Thimblejack", questName = "The Gordok Ogre Suit", zone = "Feralas", x = 60.2, y = 34.8, note = "Dire Maul North (teaches Tailoring spell only to Tailors 275+)" },
    { name = "Pattern: Shadoweave Mask", prof = "Tailoring", reqSkill = 200, faction = "Neutral", itemID = 10463, spellID = 12086, bop = false, questID = 3402, npc = "Vizzklick / Dark Strand", questName = "The Undermarket", zone = "Tanaris", x = 51.0, y = 27.4 },
    { name = "Artisan Enchanting (Uldaman)", prof = "Enchanting", reqSkill = 225, unlockCap = 300, faction = "Neutral", itemID = nil, spellID = 13920, npc = "Annora", questName = "Master Enchanter in Uldaman", zone = "Badlands", x = 43.2, y = 13.5, note = "Unlocks Artisan Enchanting (225-300)" },

    -- Seasonal / Holiday Quests — Feast of Winter Veil Special Gift 17726 (Dec 15 - Jan 2; 1.60.1.71139 verified; random 1-of-6 BoE scroll!)
    { name = "Plans: Edge of Winter", prof = "Blacksmithing", reqSkill = 165, faction = "Alliance", itemID = 17706, spellID = 21913, questID = 7045, randomReward = true, npc = "Wulmort Jinglepocket / Greatfather Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Ironforge", x = 33.4, y = 67.3, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Plans: Edge of Winter", prof = "Blacksmithing", reqSkill = 165, faction = "Horde", itemID = 17706, spellID = 21913, questID = 6984, randomReward = true, npc = "Kaymard Copperpinch / Great-father Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Orgrimmar", x = 53.2, y = 66.5, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Schematic: Snowmaster 9000", prof = "Engineering", reqSkill = 190, faction = "Alliance", itemID = 17720, spellID = 21940, questID = 7045, randomReward = true, npc = "Wulmort Jinglepocket / Greatfather Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Ironforge", x = 33.4, y = 67.3, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Schematic: Snowmaster 9000", prof = "Engineering", reqSkill = 190, faction = "Horde", itemID = 17720, spellID = 21940, questID = 6984, randomReward = true, npc = "Kaymard Copperpinch / Great-father Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Orgrimmar", x = 53.2, y = 66.5, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Pattern: Gloves of the Greatfather", prof = "Leatherworking", reqSkill = 165, faction = "Alliance", itemID = 17722, spellID = 21943, questID = 7045, randomReward = true, npc = "Wulmort Jinglepocket / Greatfather Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Ironforge", x = 33.4, y = 67.3, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Pattern: Gloves of the Greatfather", prof = "Leatherworking", reqSkill = 165, faction = "Horde", itemID = 17722, spellID = 21943, questID = 6984, randomReward = true, npc = "Kaymard Copperpinch / Great-father Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Orgrimmar", x = 53.2, y = 66.5, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Pattern: Green Holiday Shirt", prof = "Tailoring", reqSkill = 155, faction = "Alliance", itemID = 17724, spellID = 21945, questID = 7045, randomReward = true, npc = "Wulmort Jinglepocket / Greatfather Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Ironforge", x = 33.4, y = 67.3, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Pattern: Green Holiday Shirt", prof = "Tailoring", reqSkill = 155, faction = "Horde", itemID = 17724, spellID = 21945, questID = 6984, randomReward = true, npc = "Kaymard Copperpinch / Great-father Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Orgrimmar", x = 53.2, y = 66.5, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Formula: Enchant Weapon - Winter's Might", prof = "Enchanting", reqSkill = 190, faction = "Alliance", itemID = 17725, spellID = 21931, questID = 7045, randomReward = true, npc = "Wulmort Jinglepocket / Greatfather Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Ironforge", x = 33.4, y = 67.3, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },
    { name = "Formula: Enchant Weapon - Winter's Might", prof = "Enchanting", reqSkill = 190, faction = "Horde", itemID = 17725, spellID = 21931, questID = 6984, randomReward = true, npc = "Kaymard Copperpinch / Great-father Winter", questName = "A Smokywood Pastures' Thank You! (Feast of Winter Veil)", zone = "Orgrimmar", x = 53.2, y = 66.5, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2) — Smokywood Pastures Special Gift (17726, random 1-of-6 BoE scroll)" },

    -- Seasonal / Holiday Quests — Lunar Festival (Jan 18 - Feb 20; Fariel Starsong 15909, Moonglade 53.8, 35.3; 1.60.1.71139 verified)
    { name = "Pattern: Festival Dress", prof = "Tailoring", reqSkill = 205, faction = "Neutral", itemID = 21722, spellID = 26403, questID = 8878, randomReward = true, npc = "Fariel Starsong", questName = "Festive Recipes (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Pattern: Festival Suit", prof = "Tailoring", reqSkill = 205, faction = "Neutral", itemID = 21723, spellID = 26407, questID = 8878, randomReward = true, npc = "Fariel Starsong", questName = "Festive Recipes (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Small Blue Rocket", prof = "Engineering", reqSkill = 125, faction = "Neutral", itemID = 21724, spellID = 26416, questID = 8876, randomReward = true, npc = "Fariel Starsong", questName = "Small Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Small Green Rocket", prof = "Engineering", reqSkill = 125, faction = "Neutral", itemID = 21725, spellID = 26417, questID = 8876, randomReward = true, npc = "Fariel Starsong", questName = "Small Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Small Red Rocket", prof = "Engineering", reqSkill = 125, faction = "Neutral", itemID = 21726, spellID = 26418, questID = 8876, randomReward = true, npc = "Fariel Starsong", questName = "Small Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Blue Rocket", prof = "Engineering", reqSkill = 175, faction = "Neutral", itemID = 21727, spellID = 26420, questID = 8879, randomReward = true, npc = "Fariel Starsong", questName = "Large Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Green Rocket", prof = "Engineering", reqSkill = 175, faction = "Neutral", itemID = 21728, spellID = 26421, questID = 8879, randomReward = true, npc = "Fariel Starsong", questName = "Large Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Red Rocket", prof = "Engineering", reqSkill = 175, faction = "Neutral", itemID = 21729, spellID = 26422, questID = 8879, randomReward = true, npc = "Fariel Starsong", questName = "Large Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Blue Rocket Cluster", prof = "Engineering", reqSkill = 225, faction = "Neutral", itemID = 21730, spellID = 26423, questID = 8880, randomReward = true, npc = "Fariel Starsong", questName = "Cluster Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Green Rocket Cluster", prof = "Engineering", reqSkill = 225, faction = "Neutral", itemID = 21731, spellID = 26424, questID = 8880, randomReward = true, npc = "Fariel Starsong", questName = "Cluster Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Red Rocket Cluster", prof = "Engineering", reqSkill = 225, faction = "Neutral", itemID = 21732, spellID = 26425, questID = 8880, randomReward = true, npc = "Fariel Starsong", questName = "Cluster Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Blue Rocket Cluster", prof = "Engineering", reqSkill = 275, faction = "Neutral", itemID = 21733, spellID = 26426, questID = 8881, randomReward = true, npc = "Fariel Starsong", questName = "Large Cluster Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Green Rocket Cluster", prof = "Engineering", reqSkill = 275, faction = "Neutral", itemID = 21734, spellID = 26427, questID = 8881, randomReward = true, npc = "Fariel Starsong", questName = "Large Cluster Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Red Rocket Cluster", prof = "Engineering", reqSkill = 275, faction = "Neutral", itemID = 21735, spellID = 26428, questID = 8881, randomReward = true, npc = "Fariel Starsong", questName = "Large Cluster Rockets (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Firework Launcher", prof = "Engineering", reqSkill = 225, faction = "Neutral", itemID = 21738, spellID = 26442, questID = 8877, npc = "Fariel Starsong", questName = "Firework Launcher (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Cluster Launcher", prof = "Engineering", reqSkill = 275, faction = "Neutral", itemID = 21737, spellID = 26443, questID = 8882, npc = "Fariel Starsong", questName = "Cluster Launcher (Coin of Ancestry)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    -- Lunar Festival: 12 Custom WoW: Forever 1.60.1.71139 Engineering Schematics (questID nil pending live Jan/Feb capture)
    { name = "Schematic: Small Purple Rocket", prof = "Engineering", reqSkill = 125, faction = "Neutral", itemID = 286076, spellID = 1319154, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Small White Rocket", prof = "Engineering", reqSkill = 125, faction = "Neutral", itemID = 286077, spellID = 1319155, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Small Yellow Rocket", prof = "Engineering", reqSkill = 125, faction = "Neutral", itemID = 286078, spellID = 1319156, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Purple Rocket", prof = "Engineering", reqSkill = 175, faction = "Neutral", itemID = 286079, spellID = 1319157, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large White Rocket", prof = "Engineering", reqSkill = 175, faction = "Neutral", itemID = 286080, spellID = 1319158, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Yellow Rocket", prof = "Engineering", reqSkill = 175, faction = "Neutral", itemID = 286081, spellID = 1319159, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Purple Rocket Cluster", prof = "Engineering", reqSkill = 225, faction = "Neutral", itemID = 286082, spellID = 1319160, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: White Rocket Cluster", prof = "Engineering", reqSkill = 225, faction = "Neutral", itemID = 286083, spellID = 1319161, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Yellow Rocket Cluster", prof = "Engineering", reqSkill = 225, faction = "Neutral", itemID = 286084, spellID = 1319162, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Purple Rocket Cluster", prof = "Engineering", reqSkill = 275, faction = "Neutral", itemID = 286085, spellID = 1319163, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large White Rocket Cluster", prof = "Engineering", reqSkill = 275, faction = "Neutral", itemID = 286086, spellID = 1319164, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
    { name = "Schematic: Large Yellow Rocket Cluster", prof = "Engineering", reqSkill = 275, faction = "Neutral", itemID = 286087, spellID = 1319165, questID = nil, npc = "Fariel Starsong", questName = "Lunar Festival (WoW: Forever)", zone = "Moonglade", x = 53.8, y = 35.3, bop = true, event = "Lunar Festival", eventNote = "Only available during Lunar Festival (Late Jan - Mid Feb)" },
}

-- 2. Trainer-Taught Milestone Recipes (automatically bound to active faction's trainer coords)
PM.TRAINER_RECIPES = {
    -- Alchemy (Healing Potions moved to First Aid in WoW: Forever 1.60.1)
    { name = "Elixir of Minor Fortitude", prof = "Alchemy", reqSkill = 50, spellID = 2337, tier = "Apprentice" },
    { name = "Elixir of Agility", prof = "Alchemy", reqSkill = 185, spellID = 11450, tier = "Expert" },
    { name = "Elixir of Greater Intellect", prof = "Alchemy", reqSkill = 235, spellID = 11473, tier = "Artisan" },
    { name = "Greater Stoneshield Potion", prof = "Alchemy", reqSkill = 280, spellID = 17570, tier = "Artisan" },

    -- Blacksmithing
    { name = "Rough Sharpening Stone", prof = "Blacksmithing", reqSkill = 1, spellID = 2660, tier = "Apprentice" },
    { name = "Copper Chain Belt", prof = "Blacksmithing", reqSkill = 35, spellID = 2661, tier = "Apprentice" },
    { name = "Coarse Sharpening Stone", prof = "Blacksmithing", reqSkill = 65, spellID = 2674, tier = "Journeyman" },
    { name = "Heavy Grinding Stone", prof = "Blacksmithing", reqSkill = 125, spellID = 3320, tier = "Journeyman" },
    { name = "Steel Weapon Chain / Solid Grinding Stone", prof = "Blacksmithing", reqSkill = 200, spellID = 9920, tier = "Expert" },
    { name = "Dense Sharpening Stone", prof = "Blacksmithing", reqSkill = 250, spellID = 16641, tier = "Artisan" },
    { name = "Thorium Bracers", prof = "Blacksmithing", reqSkill = 255, spellID = 16643, tier = "Artisan" },

    -- Cooking (Verified WoW: Forever 1.60.1 Trainer Recipes — ERR-064 removed TBC Spice Bread 37836)
    { name = "Charred Wolf Meat", prof = "Cooking", reqSkill = 1, spellID = 2538, tier = "Apprentice" },
    { name = "Herb Baked Egg", prof = "Cooking", reqSkill = 1, spellID = 8604, tier = "Apprentice" },
    { name = "Roasted Boar Meat", prof = "Cooking", reqSkill = 1, spellID = 2540, tier = "Apprentice" },
    { name = "Coyote Steak", prof = "Cooking", reqSkill = 50, spellID = 2541, tier = "Journeyman" },
    { name = "Goblin Deviled Clams", prof = "Cooking", reqSkill = 125, spellID = 6501, tier = "Journeyman" },
    { name = "Barbecued Buzzard Wing", prof = "Cooking", reqSkill = 175, spellID = 4094, itemID = 4609, tier = "Expert", exclusiveTrainer = true, faction = "Horde", npc = "Slagg", npcID = 2818, zone = "Arathi Highlands", subzone = "Hammerfall", mapID = 1417, x = 74.0, y = 33.8, note = "Horde trainer-specific Cooking recipe (also quest reward from Rigglefuzz in Badlands 42.4, 52.9)" },
    { name = "Spider Sausage", prof = "Cooking", reqSkill = 200, spellID = 21175, tier = "Expert" },

    -- Enchanting
    { name = "Runed Copper Rod", prof = "Enchanting", reqSkill = 1, spellID = 7421, tier = "Apprentice" },
    { name = "Enchant Bracer - Minor Health", prof = "Enchanting", reqSkill = 1, spellID = 7418, tier = "Apprentice" },
    { name = "Runed Silver Rod", prof = "Enchanting", reqSkill = 100, spellID = 7795, tier = "Journeyman" },
    { name = "Runed Golden Rod", prof = "Enchanting", reqSkill = 150, spellID = 13628, tier = "Expert" },
    { name = "Runed Truesilver Rod", prof = "Enchanting", reqSkill = 200, spellID = 13702, tier = "Expert" },
    { name = "Enchant Chest - Superior Stamina", prof = "Enchanting", reqSkill = 220, spellID = 13858, tier = "Expert" },
    { name = "Enchant Bracer - Superior Stamina", prof = "Enchanting", reqSkill = 265, spellID = 20011, tier = "Artisan" },

    -- Engineering
    { name = "Rough Blasting Powder", prof = "Engineering", reqSkill = 1, spellID = 3918, tier = "Apprentice" },
    { name = "Arclight Spanner", prof = "Engineering", reqSkill = 50, spellID = 7430, tier = "Apprentice" },
    { name = "Target Dummy", prof = "Engineering", reqSkill = 85, spellID = 3946, tier = "Journeyman" },
    { name = "Iron Grenade", prof = "Engineering", reqSkill = 175, spellID = 3967, tier = "Expert" },
    { name = "Mithril Frag Bomb", prof = "Engineering", reqSkill = 215, spellID = 12615, tier = "Expert" },
    { name = "Thorium Grenade", prof = "Engineering", reqSkill = 260, spellID = 19799, tier = "Artisan" },

    -- First Aid (Verified WoW: Forever 1.60.1 Trainer & Triage Doctor recipes)
    { name = "Linen Bandage", prof = "First Aid", reqSkill = 1, spellID = 3275, tier = "Apprentice" },
    { name = "Minor Healing Potion", prof = "First Aid", reqSkill = 1, spellID = 1244431, tier = "Apprentice" },
    { name = "Heavy Linen Bandage", prof = "First Aid", reqSkill = 40, spellID = 3276, tier = "Apprentice" },
    { name = "Lesser Healing Potion", prof = "First Aid", reqSkill = 55, spellID = 1244432, tier = "Journeyman" },
    { name = "Anti-Venom", prof = "First Aid", reqSkill = 80, spellID = 7934, tier = "Journeyman" },
    { name = "Wool Bandage", prof = "First Aid", reqSkill = 80, spellID = 3277, tier = "Journeyman" },
    { name = "Simple Poultice", prof = "First Aid", reqSkill = 90, spellID = 1259342, tier = "Journeyman" },
    { name = "Healing Potion", prof = "First Aid", reqSkill = 110, spellID = 1244433, tier = "Journeyman" },
    { name = "Heavy Wool Bandage", prof = "First Aid", reqSkill = 115, spellID = 3278, tier = "Journeyman" },
    { name = "Woolen Tourniquet", prof = "First Aid", reqSkill = 120, spellID = 1259347, tier = "Journeyman" },
    { name = "Silk Bandage", prof = "First Aid", reqSkill = 150, spellID = 7928, tier = "Expert" },
    { name = "Heavy Mageweave Bandage", prof = "First Aid", reqSkill = 240, spellID = 10841, tier = "Artisan" },
    { name = "Runecloth Bandage", prof = "First Aid", reqSkill = 260, spellID = 18629, tier = "Artisan" },
    { name = "Heavy Runecloth Bandage", prof = "First Aid", reqSkill = 290, spellID = 18630, tier = "Artisan" },

    -- Leatherworking
    { name = "Light Armor Kit", prof = "Leatherworking", reqSkill = 1, spellID = 2152, tier = "Apprentice" },
    { name = "Medium Armor Kit", prof = "Leatherworking", reqSkill = 100, spellID = 2167, tier = "Journeyman" },
    { name = "Heavy Armor Kit", prof = "Leatherworking", reqSkill = 150, spellID = 3770, tier = "Expert" },
    { name = "Thick Armor Kit", prof = "Leatherworking", reqSkill = 200, spellID = 10482, tier = "Expert" },
    { name = "Rugged Armor Kit", prof = "Leatherworking", reqSkill = 250, spellID = 19058, tier = "Artisan" },
    { name = "Wicked Leather Gauntlets", prof = "Leatherworking", reqSkill = 260, spellID = 19064, tier = "Artisan" },

    -- Tailoring
    { name = "Bolt of Linen Cloth", prof = "Tailoring", reqSkill = 1, spellID = 2963, tier = "Apprentice" },
    { name = "Linen Bag", prof = "Tailoring", reqSkill = 45, spellID = 3755, tier = "Apprentice" },
    { name = "Woolen Bag", prof = "Tailoring", reqSkill = 80, spellID = 3757, tier = "Journeyman" },
    { name = "Small Silk Pack", prof = "Tailoring", reqSkill = 150, spellID = 3813, tier = "Expert" },
    { name = "Mageweave Bag", prof = "Tailoring", reqSkill = 225, spellID = 12065, tier = "Expert" },
    { name = "Runecloth Bag", prof = "Tailoring", reqSkill = 260, spellID = 18405, tier = "Artisan" },
    { name = "Mooncloth", prof = "Tailoring", reqSkill = 250, spellID = 18560, tier = "Artisan" },
}

-- 3. Notable World, Dungeon & Raid Drop Recipes (4th Source for Master Completionism Matrix — Verified WoW: Forever 1.60.1)
PM.DROP_RECIPES = {
    -- Alchemy Drops
    { name = "Recipe: Swiftness Potion", prof = "Alchemy", reqSkill = 60, itemID = 2555, spellID = 2335, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 12-25", farmingZones = "Barrens, Westfall, Hillsbrad", npc = "Lvl 12-25 Mobs — Barrens, Westfall, Hillsbrad", zone = "The Barrens", x = 50.0, y = 50.0 },
    { name = "Recipe: Transmute Undeath to Water", prof = "Alchemy", reqSkill = 275, itemID = 13486, spellID = 17563, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Eastern Plaguelands", x = 52.0, y = 45.0 },
    { name = "Recipe: Greater Fire Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13494, spellID = 17574, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 55-60 Dungeon", farmingZones = "Lower Blackrock Spire", npc = "Firebrand Invoker (LBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "All-resist raid flask (Dec 11: 20x Icecap, 6x Mountain Silversage, 1x Black Lotus)" },
    { name = "Recipe: Greater Shadow Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13499, spellID = 17578, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Eastern Plaguelands (Dark Adepts)", npc = "Dark Adepts (Eastern Plaguelands)", zone = "Eastern Plaguelands", x = 56.0, y = 32.0 },
    { name = "Recipe: Greater Arcane Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13497, spellID = 17577, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "Winterspring (Cobalt Mageweaver)", npc = "Cobalt Mageweaver (Winterspring)", zone = "Winterspring", x = 58.2, y = 52.0 },
    { name = "Recipe: Flask of Chromatic Resistance", prof = "Alchemy", reqSkill = 300, itemID = 13522, spellID = 17638, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 60 Dungeon", farmingZones = "Upper Blackrock Spire", npc = "General Drakkisath (UBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2 },
    -- Phase 1 Raid Natural Flasks (Barrow Deeps 10m & Hyjal Summit 20m — BoP)
    { name = "Recipe: Flask of Natural Accuracy",   prof = "Alchemy", reqSkill = 300, itemID = 274277, spellID = 1293559, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Bosses — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (12x Demonsage, 9x Golden Sansam, 1x Death Lotus, 1x Imbued Vial)" },
    { name = "Recipe: Flask of Natural Aggression", prof = "Alchemy", reqSkill = 300, itemID = 274278, spellID = 1293560, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Bosses — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (18x Demonsage, 6x Mountain Silversage, 1x Death Lotus, 1x Imbued Vial)" },
    { name = "Recipe: Flask of Natural Precision",  prof = "Alchemy", reqSkill = 300, itemID = 274279, spellID = 1293561, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Bosses — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (12x Marefoil, 9x Dreamfoil, 1x Death Lotus, 1x Imbued Vial)" },
    { name = "Recipe: Flask of Natural Swiftness",  prof = "Alchemy", reqSkill = 300, itemID = 274280, spellID = 1293562, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Bosses — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (+60 Stam / +5% Haste in Hyjal & Barrow Deeps; 18x Marefoil, 6x Icecap, 1x Death Lotus)" },

    -- Blacksmithing Drops
    { name = "Plans: Arcanite Reaper", prof = "Blacksmithing", reqSkill = 300, itemID = 12838, spellID = 16994, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 56-60 Dungeon", farmingZones = "Lower Blackrock Spire", npc = "Bannok Grimaxe (LBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2 },
    { name = "Plans: Lionheart Helm", prof = "Blacksmithing", reqSkill = 300, itemID = 12717, spellID = 16729, bop = false, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60+ Raid / World", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal", npc = "Lvl 60+ Raid Elites — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4, note = "Armorsmithing (BS 300) — Rare BoE world/raid drop" },
    { name = "Plans: Stronghold Gauntlets", prof = "Blacksmithing", reqSkill = 300, itemID = 12720, spellID = 16741, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "Winterspring, EPL, Silithus", npc = "Lvl 56-60 Mobs — Winterspring, EPL", zone = "Winterspring", x = 55.0, y = 45.0 },
    { name = "Plans: Titanic Leggings", prof = "Blacksmithing", reqSkill = 300, itemID = 22388, spellID = 27829, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 58-60", farmingZones = "Silithus, EPL, Winterspring", npc = "Lvl 58-60 Mobs — Silithus, EPL", zone = "Silithus", x = 50.0, y = 50.0 },
    { name = "Plans: Ironwood Blade",   prof = "Blacksmithing", reqSkill = 300, itemID = 279308, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Blacksmithing Plan" },
    { name = "Plans: Evergreen Shield", prof = "Blacksmithing", reqSkill = 300, itemID = 279311, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Blacksmithing Shield Plan" },

    -- Cooking Drops (WoW: Forever 1.60.1)
    { name = "Recipe: Tasty Raptor Bites", prof = "Cooking", reqSkill = 25, itemID = 250187, spellID = 1250156, bop = true, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 10-20", farmingZones = "The Barrens, Durotar", npc = "Raptors — The Barrens, Durotar", zone = "The Barrens", x = 54.0, y = 44.0 },
    { name = "Recipe: Breakfast Omelette", prof = "Cooking", reqSkill = 75, itemID = 250188, spellID = 1250157, bop = true, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 15-25", farmingZones = "Redridge Mountains", npc = "Dire Condor (Redridge Mountains)", zone = "Redridge Mountains", x = 58.6, y = 46.8 },
    { name = "Recipe: Savory Deviate Delight", prof = "Cooking", reqSkill = 85, itemID = 6661, spellID = 8238, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 12-25", farmingZones = "The Barrens, Wailing Caverns", npc = "Barrens / Wailing Caverns Mobs", zone = "The Barrens", x = 46.5, y = 36.2 },
    { name = "Recipe: Clam Linguine", prof = "Cooking", reqSkill = 275, itemID = 250189, spellID = 1250158, bop = true, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 50-60", farmingZones = "Azshara, Feralas, Tanaris", npc = "Coastal Mobs — Azshara, Feralas, Tanaris", zone = "Azshara", x = 62.0, y = 52.0 },

    -- Enchanting Drops
    { name = "Formula: Enchant Weapon - Crusader", prof = "Enchanting", reqSkill = 300, itemID = 16252, spellID = 20034, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Western Plaguelands (Scarlet Spellbinder)", npc = "Scarlet Spellbinder (WPL)", zone = "Western Plaguelands", x = 54.0, y = 24.0 },
    { name = "Formula: Enchant Chest - Greater Stats", prof = "Enchanting", reqSkill = 300, itemID = 16253, spellID = 20025, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "EPL, Winterspring, Silithus", npc = "Lvl 56-60 Mobs — EPL, Winterspring", zone = "Eastern Plaguelands", x = 50.0, y = 50.0 },
    { name = "Formula: Enchant Weapon - Spell Power", prof = "Enchanting", reqSkill = 300, itemID = 18259, spellID = 22749, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4 },
    { name = "Formula: Enchant Weapon - Healing Power", prof = "Enchanting", reqSkill = 300, itemID = 18260, spellID = 22750, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4 },
    { name = "Formula: Totem of Urgency", prof = "Enchanting", reqSkill = 300, itemID = 279298, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "The Barrow Deeps (10m)", npc = "Phase 1 Raid Drops — The Barrow Deeps", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Enchanting Formula (crafts Totem of Urgency [279249])" },

    -- Engineering Drops
    { name = "Schematic: Sniper Scope", prof = "Engineering", reqSkill = 240, itemID = 10608, spellID = 12620, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 44-55", farmingZones = "Tanaris, Un'Goro, Felwood", npc = "Lvl 44-55 Mobs — Tanaris, Un'Goro", zone = "Tanaris", x = 50.0, y = 50.0 },
    { name = "Schematic: Biznicks 247x128 Accurascope", prof = "Engineering", reqSkill = 300, itemID = 18290, spellID = 22793, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal Summit", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4 },
    { name = "Schematic: Core Marksman Rifle", prof = "Engineering", reqSkill = 300, itemID = 18292, spellID = 22795, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal Summit", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4 },
    { name = "Schematic: Force Reactive Disk", prof = "Engineering", reqSkill = 300, itemID = 18291, spellID = 22797, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal Summit", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4 },
    { name = "Schematic: Hyper Deluxe Sniper Rifle Mk XVII", prof = "Engineering", reqSkill = 300, itemID = 279322, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Engineering Rifle Schematic" },

    -- Leatherworking Drops
    { name = "Pattern: Stormshroud Armor", prof = "Leatherworking", reqSkill = 260, itemID = 15753, spellID = 19079, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "Azshara (Arkkoran Oracles)", npc = "Arkkoran Oracle (Azshara)", zone = "Azshara", x = 74.0, y = 44.0 },
    { name = "Pattern: Hide of the Wild", prof = "Leatherworking", reqSkill = 300, itemID = 18518, spellID = 22927, bop = false, sourceType = "World Drop", dropSourceType = "chest_lockbox", levelRange = "Lvl 58-60 Cache", farmingZones = "Dire Maul North (Knot Thimblejack's Cache)", npc = "Knot Thimblejack's Cache (DMN)", zone = "Feralas", x = 60.2, y = 34.8 },
    { name = "Pattern: Shifting Cloak", prof = "Leatherworking", reqSkill = 300, itemID = 18519, spellID = 22928, bop = false, sourceType = "World Drop", dropSourceType = "chest_lockbox", levelRange = "Lvl 58-60 Cache", farmingZones = "Dire Maul North (Knot Thimblejack's Cache)", npc = "Knot Thimblejack's Cache (DMN)", zone = "Feralas", x = 60.2, y = 34.8 },
    { name = "Pattern: Elderwild Waistcord", prof = "Leatherworking", reqSkill = 300, itemID = 279301, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Leatherworking Pattern" },

    -- Tailoring Drops
    { name = "Pattern: Green Silk Pack", prof = "Tailoring", reqSkill = 140, itemID = 5774, spellID = 6693, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 27-39", farmingZones = "STV, Desolace, Arathi Highlands / Iron & Strong Iron Lockboxes & Chests", npc = "Lvl 27-39 Mobs — STV, Desolace, Arathi Highlands / Iron & Strong Iron Lockboxes & Chests", zone = "Stranglethorn Vale", x = 38.0, y = 42.0, note = "Forever 1.60.1: 12-slot bag (Tailoring 140; Iron & Strong Iron Lockboxes & Chests)" },
    { name = "Pattern: Mooncloth Bag", prof = "Tailoring", reqSkill = 255, itemID = 14499, spellID = 18445, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Eastern Plaguelands", x = 52.0, y = 50.0, note = "Forever 1.60.1: 18-slot bag (Tailoring 255)" },
    { name = "Pattern: Truefaith Vestments", prof = "Tailoring", reqSkill = 295, itemID = 14512, spellID = 18456, bop = true, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Stratholme Live (Balnazzar)", npc = "Balnazzar (Stratholme Live)", zone = "Eastern Plaguelands", x = 31.2, y = 13.0 },
    { name = "Pattern: Robe of the Archmage", prof = "Tailoring", reqSkill = 295, itemID = 14513, spellID = 18457, bop = true, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 56-60 Dungeon", farmingZones = "Lower Blackrock Spire", npc = "Firebrand Pyromancer (LBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2 },
    { name = "Pattern: Robe of the Void", prof = "Tailoring", reqSkill = 295, itemID = 14514, spellID = 18458, bop = true, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Scholomance (Darkmaster Gandling)", npc = "Darkmaster Gandling (Scholomance)", zone = "Western Plaguelands", x = 69.2, y = 73.0 },
    { name = "Pattern: Cloak of Earth and Sky", prof = "Tailoring", reqSkill = 300, itemID = 279319, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (ilvl 65 Cloak: +16 Stam, +14 Spi, +15 Nat/Arc/Fire SP; 1x Malleable Essence of Nature [274030])" },
}

-- 4. Reputation & Currency-Gated Recipes (WoW: Forever 1.60.1 — Faction Separated)
-- Covers Durotar Supply and Logistics [H], Azeroth Commerce Authority [A],
-- Thorium Brotherhood, Timbermaw Hold, Tarnished Undermine Real, Argent Dawn, Cenarion Circle,
-- and Nightclaw Druids hub (Shadowgale Forest, Zephras Isle — Vayn Moongaze 63.8, 36.0).
PM.REPUTATION_RECIPES = {
    -- Thorium Brotherhood (Blackrock Depths — Grim Guzzler)
    { name = "Plans: Fiery Chain Girdle", prof = "Blacksmithing", reqSkill = 270, faction = "Neutral", itemID = 17049, spellID = 20872, repFaction = "Thorium Brotherhood", repStanding = "Friendly", cost = "5g", npc = "Lokhtos Darkbargainer", zone = "Blackrock Depths", x = 35.0, y = 84.0, note = "Inside BRD Grim Guzzler" },
    { name = "Pattern: Core Armor Kit", prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 18252, spellID = 22727, repFaction = "Thorium Brotherhood", repStanding = "Friendly", cost = "4g", npc = "Lokhtos Darkbargainer", zone = "Blackrock Depths", x = 35.0, y = 84.0, note = "Inside BRD Grim Guzzler" },
    { name = "Plans: Dark Iron Leggings", prof = "Blacksmithing", reqSkill = 300, faction = "Neutral", itemID = 17052, spellID = 20876, repFaction = "Thorium Brotherhood", repStanding = "Honored", cost = "7g", npc = "Lokhtos Darkbargainer", zone = "Blackrock Depths", x = 35.0, y = 84.0, note = "Inside BRD Grim Guzzler" },
    { name = "Formula: Enchant Weapon - Mighty Spirit", prof = "Enchanting", reqSkill = 300, faction = "Neutral", itemID = 19448, spellID = 23803, repFaction = "Thorium Brotherhood", repStanding = "Honored", cost = "8g", npc = "Lokhtos Darkbargainer", zone = "Blackrock Depths", x = 35.0, y = 84.0, note = "Inside BRD Grim Guzzler" },
    { name = "Formula: Enchant Weapon - Mighty Intellect", prof = "Enchanting", reqSkill = 300, faction = "Neutral", itemID = 19449, spellID = 23804, repFaction = "Thorium Brotherhood", repStanding = "Revered", cost = "10g", npc = "Lokhtos Darkbargainer", zone = "Blackrock Depths", x = 35.0, y = 84.0, note = "Inside BRD Grim Guzzler" },
    { name = "Plans: Dark Iron Reaver", prof = "Blacksmithing", reqSkill = 300, faction = "Neutral", itemID = 17059, spellID = 20890, repFaction = "Thorium Brotherhood", repStanding = "Exalted", cost = "15g", npc = "Lokhtos Darkbargainer", zone = "Blackrock Depths", x = 35.0, y = 84.0, note = "Inside BRD Grim Guzzler" },

    -- Timbermaw Hold (Felwood)
    { name = "Formula: Enchant 2H Weapon - Agility", prof = "Enchanting", reqSkill = 290, faction = "Neutral", itemID = 22392, spellID = 27837, repFaction = "Timbermaw Hold", repStanding = "Friendly", cost = "2g", npc = "Meilosh", zone = "Felwood", x = 65.7, y = 2.9 },
    { name = "Pattern: Warbear Harness", prof = "Leatherworking", reqSkill = 275, faction = "Neutral", itemID = 15742, spellID = 17128, repFaction = "Timbermaw Hold", repStanding = "Friendly", cost = "2g", npc = "Meilosh", zone = "Felwood", x = 65.7, y = 2.9 },
    { name = "Recipe: Transmute Earth to Water", prof = "Alchemy", reqSkill = 275, faction = "Neutral", itemID = 13484, spellID = 17561, repFaction = "Timbermaw Hold", repStanding = "Friendly", cost = "2g", npc = "Meilosh", zone = "Felwood", x = 65.7, y = 2.9 },
    { name = "Formula: Enchant Weapon - Agility", prof = "Enchanting", reqSkill = 290, faction = "Neutral", itemID = 19445, spellID = 23800, repFaction = "Timbermaw Hold", repStanding = "Honored", cost = "3g", npc = "Meilosh", zone = "Felwood", x = 65.7, y = 2.9 },

    -- Argent Dawn (Eastern Plaguelands — Light's Hope Chapel)
    { name = "Recipe: Transmute Air to Fire", prof = "Alchemy", reqSkill = 275, faction = "Neutral", itemID = 13482, spellID = 17559, repFaction = "Argent Dawn", repStanding = "Honored", cost = "2g", npc = "Quartermaster Miranda Breechlock", zone = "Eastern Plaguelands", x = 81.5, y = 59.2 },
    { name = "Formula: Enchant Bracer - Mana Regeneration", prof = "Enchanting", reqSkill = 290, faction = "Neutral", itemID = 19446, spellID = 23801, repFaction = "Argent Dawn", repStanding = "Revered", cost = "4g", npc = "Quartermaster Miranda Breechlock", zone = "Eastern Plaguelands", x = 81.5, y = 59.2 },
    { name = "Pattern: Argent Boots", prof = "Tailoring", reqSkill = 255, faction = "Neutral", itemID = 19216, spellID = 23664, repFaction = "Argent Dawn", repStanding = "Honored", cost = "3g", npc = "Quartermaster Miranda Breechlock", zone = "Eastern Plaguelands", x = 81.5, y = 59.2 },
    { name = "Formula: Powerful Anti-Venom", prof = "First Aid", reqSkill = 300, faction = "Neutral", itemID = 19442, spellID = 23787, bop = true, repFaction = "Argent Dawn", repStanding = "Honored", cost = "10g", npc = "Quartermaster Miranda Breechlock", zone = "Eastern Plaguelands", x = 81.5, y = 59.2 },

    -- Cenarion Circle (Silithus — Cenarion Hold)
    { name = "Pattern: Sylvan Crown", prof = "Tailoring", reqSkill = 300, faction = "Neutral", itemID = 22773, spellID = 28481, repFaction = "Cenarion Circle", repStanding = "Friendly", cost = "4g", npc = "Mishta", zone = "Silithus", x = 49.8, y = 37.0 },
    { name = "Pattern: Bramblewood Belt", prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 22769, spellID = 28222, repFaction = "Cenarion Circle", repStanding = "Friendly", cost = "4g", npc = "Mishta", zone = "Silithus", x = 49.8, y = 37.0 },
    { name = "Plans: Ironvine Belt", prof = "Blacksmithing", reqSkill = 300, faction = "Neutral", itemID = 22768, spellID = 28244, repFaction = "Cenarion Circle", repStanding = "Friendly", cost = "4g", npc = "Vargus", zone = "Silithus", x = 51.2, y = 38.8 },

    -- Guardians of Hyjal — Crafted Tier 1 (Mount Hyjal — Summit Camp, Aisarra Nightmeadow 264797; 39 individually verified)
    { name = "Plans: Justice Leggings",           prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 273976, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Justice Gauntlets",          prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 273977, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Justice Spaulders",          prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 273978, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Justice Greaves",            prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 273979, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Justice Legplates",          prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 273980, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Justice Gloves",             prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 273981, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Legplates of Glory",         prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 274012, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Gauntlets of Glory",         prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 274013, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Shoulders of Glory",         prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 274014, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Greaves of Glory",           prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 274015, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Plans: Legguards of Glory",         prof = "Blacksmithing",  reqSkill = 300, faction = "Neutral", itemID = 274016, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grovekeeper Shoulderpads", prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273954, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grovekeeper Mitts",        prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273957, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grovekeeper Legguards",    prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273960, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grovekeeper Pauldrons",    prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273962, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grovekeeper Boots",        prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273963, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grovekeeper Treads",       prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273967, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Wildstalker's Legguards",  prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273968, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Wildstalker's Gauntlets",  prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273969, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Wildstalker's Spaulders",  prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273970, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Wildstalker's Greaves",    prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273971, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grimstitch Pants",         prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273996, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grimstitch Gloves",        prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273997, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Grimstitch Spaulders",     prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 273998, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Spiritcaller Spaulders",   prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 274002, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Spiritcaller Gauntlets",   prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 274005, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Spiritcaller Epaulets",    prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 274006, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Spiritcaller Greaves",     prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 274007, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Spiritcaller Boots",       prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 276545, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Manaflare Pants",          prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 273972, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Manaflare Gloves",         prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 273973, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Manaflare Mantle",         prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 273974, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Manaflare Boots",          prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 273975, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Pants of Conviction",      prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 273988, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Treads of Conviction",     prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 273991, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Demonheart Leggings",      prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 274008, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Demonheart Gloves",        prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 274009, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Demonheart Spaulders",     prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 274010, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
    { name = "Pattern: Demonheart Boots",         prof = "Tailoring",      reqSkill = 300, faction = "Neutral", itemID = 274011, spellID = nil, bop = true, repFaction = "Guardians of Hyjal", repStanding = "Crafted T1", cost = "Seal / Essence", npc = "Aisarra Nightmeadow", zone = "Mount Hyjal", x = 71.0, y = 51.2 },
}

-- 5. Shared Profession Book & Manual Recipes (ERR-013 / FU-014 — Verified WoW: Forever 1.60.1 Single Source of Truth)
-- Consumed by both "WOWEngine Profession Book & Manual Recipes" and "Master Profession Completionism Matrix".
NS.PROFESSION_BOOK_RECIPES = {
    -- First Aid Books & Manuals (Verified WoW: Forever 1.60.1 — vendor books & world drop manual only; trainer-taught Healing Potions live in PM.TRAINER_RECIPES)
    { name = "Expert First Aid - Under Wraps", prof = "First Aid", reqSkill = 125, unlockCap = 225, faction = "Horde", itemID = 16084, spellID = 19903, originType = "vendor", bop = false, npcID = 13476, npc = "Balai Lok'Wein", zone = "Dustwallow Marsh", subzone = "Brackenwall Village", x = 36.4, y = 30.4, note = "Unlocks Expert First Aid (125-225)" },
    { name = "Expert First Aid - Under Wraps", prof = "First Aid", reqSkill = 125, unlockCap = 225, faction = "Alliance", itemID = 16084, spellID = 19903, originType = "vendor", bop = false, npcID = 2805, npc = "Deneb Walker", zone = "Arathi Highlands", subzone = "Stromgarde Keep", x = 27.0, y = 58.8, note = "Unlocks Expert First Aid (125-225)" },
    { name = "Manual: Heavy Silk Bandage", prof = "First Aid", reqSkill = 180, faction = "Horde", itemID = 16112, spellID = 7929, originType = "vendor", bop = false, npcID = 13476, npc = "Balai Lok'Wein", zone = "Dustwallow Marsh", subzone = "Brackenwall Village", x = 36.4, y = 30.4, note = "Vendor Manual (1g)" },
    { name = "Manual: Heavy Silk Bandage", prof = "First Aid", reqSkill = 180, faction = "Alliance", itemID = 16112, spellID = 7929, originType = "vendor", bop = false, npcID = 2805, npc = "Deneb Walker", zone = "Arathi Highlands", subzone = "Stromgarde Keep", x = 27.0, y = 58.8, note = "Vendor Manual (1g)" },
    { name = "Manual: Mageweave Bandage", prof = "First Aid", reqSkill = 210, faction = "Horde", itemID = 16113, spellID = 10840, originType = "vendor", bop = false, npcID = 13476, npc = "Balai Lok'Wein", zone = "Dustwallow Marsh", subzone = "Brackenwall Village", x = 36.4, y = 30.4, note = "Vendor Manual (1g 50s)" },
    { name = "Manual: Mageweave Bandage", prof = "First Aid", reqSkill = 210, faction = "Alliance", itemID = 16113, spellID = 10840, originType = "vendor", bop = false, npcID = 2805, npc = "Deneb Walker", zone = "Arathi Highlands", subzone = "Stromgarde Keep", x = 27.0, y = 58.8, note = "Vendor Manual (1g 50s)" },
    { name = "Formula: Powerful Anti-Venom", prof = "First Aid", reqSkill = 300, faction = "Neutral", itemID = 19442, spellID = 23787, originType = "vendor", bop = true, npcID = 11536, npc = "Quartermaster Miranda Breechlock", zone = "Eastern Plaguelands", subzone = "Light's Hope Chapel", x = 81.5, y = 59.2, note = "Argent Dawn (Honored • 10g)" },
    { name = "Manual: Major Healing Potion", prof = "First Aid", reqSkill = 275, faction = "Neutral", itemID = 255729, spellID = 1244436, originType = "vendor", bop = false, npcID = 266901, npc = "Pexmit", zone = "Mount Hyjal", subzone = "Dae'gun", x = 46.9, y = 80.7, note = "Rare spawn (~40m) • 8g (also Horde quest 96622)" },
    { name = "Manual: Strong Anti-Venom", prof = "First Aid", reqSkill = 130, faction = "Neutral", itemID = 6454, spellID = 7935, originType = "drop", bop = false, npc = "Lvl 25-40 Mobs — Hillsbrad, STV, Arathi / Chests", zone = "Hillsbrad Foothills", x = 50.0, y = 50.0, note = "World Drop First Aid Manual" },

    -- Cooking Books
    { name = "Expert Cookbook", prof = "Cooking", reqSkill = 125, unlockCap = 225, faction = "Horde", itemID = 16072, spellID = 3413, originType = "vendor", bop = false, npcID = 12036, npc = "Wulan", zone = "Desolace", subzone = "Shadowprey Village", x = 26.2, y = 69.8, note = "Unlocks Expert Cooking (125-225)" },
    { name = "Expert Cookbook", prof = "Cooking", reqSkill = 125, unlockCap = 225, faction = "Alliance", itemID = 16072, spellID = 3413, originType = "vendor", bop = false, npcID = 12043, npc = "Shandrina", zone = "Ashenvale", subzone = "Silverwind Refuge", x = 49.5, y = 67.1, note = "Unlocks Expert Cooking (125-225)" },
    { name = "Clamlette Surprise (Artisan Cooking Guide)", prof = "Cooking", reqSkill = 225, unlockCap = 300, faction = "Neutral", itemID = nil, spellID = 18260, originType = "quest", bop = true, npc = "Dirge Quikcleave", zone = "Tanaris", subzone = "Gadgetzan", x = 52.6, y = 28.0, questID = 6610, note = "Unlocks Artisan Cooking (225-300)" },

    -- Fishing Books
    { name = "Expert Fishing - The Bass and You", prof = "Fishing", reqSkill = 125, unlockCap = 225, faction = "Neutral", itemID = 16083, spellID = 7732, originType = "vendor", bop = false, npcID = 2626, npc = "Old Man Heming", zone = "Stranglethorn Vale", subzone = "Booty Bay", x = 27.4, y = 77.0, note = "Unlocks Expert Fishing (125-225)" },
    { name = "Nat Pagle's Guide to Extreme Anglin'", prof = "Fishing", reqSkill = 225, unlockCap = 300, faction = "Neutral", itemID = nil, spellID = 18248, originType = "quest", bop = true, npc = "Nat Pagle", zone = "Dustwallow Marsh", subzone = "Theramore Isle", x = 58.7, y = 60.1, questID = 6607, note = "Quest: Nat Pagle, Angler Extreme (Artisan Fishing 225-300)" },

    -- Crafting Tomes & Compendiums (Alchemy / Blacksmithing / Enchanting / Engineering / Leatherworking / Tailoring)
    { name = "Recipe: Philosopher's Stone (Alchemist Compendium)", prof = "Alchemy", reqSkill = 225, faction = "Neutral", itemID = 9303, spellID = 11459, originType = "vendor", bop = true, npcID = 5594, npc = "Alchemist Pestlezugg", zone = "Tanaris", subzone = "Gadgetzan", x = 50.9, y = 27.0, note = "Required for all Transmutes" },
    { name = "Enchanted Thorium Platemail: Volume I (Breastplate)", prof = "Blacksmithing", reqSkill = 300, faction = "Neutral", itemID = 12727, spellID = 16745, originType = "quest", bop = true, npc = "Lorekeeper Lydros", zone = "Feralas", subzone = "Dire Maul Library", x = 60.2, y = 34.8, questID = 7649, note = "Dire Maul Library Tome Quest (Vol. I — Breastplate)" },
    { name = "Enchanted Thorium Platemail: Volume II (Leggings)", prof = "Blacksmithing", reqSkill = 300, faction = "Neutral", itemID = 12726, spellID = 16744, originType = "quest", bop = true, npc = "Lorekeeper Lydros", zone = "Feralas", subzone = "Dire Maul Library", x = 60.2, y = 34.8, questID = 7650, note = "Dire Maul Library Tome Quest (Vol. II — Leggings)" },
    { name = "Enchanted Thorium Platemail: Volume III (Helm)", prof = "Blacksmithing", reqSkill = 300, faction = "Neutral", itemID = 12725, spellID = 16742, originType = "quest", bop = true, npc = "Lorekeeper Lydros", zone = "Feralas", subzone = "Dire Maul Library", x = 60.2, y = 34.8, questID = 7651, note = "Dire Maul Library Tome Quest (Vol. III — Helm)" },
    { name = "Formula: Smoking Heart of the Mountain (Tome)", prof = "Enchanting", reqSkill = 265, faction = "Neutral", itemID = 11813, spellID = 15596, originType = "drop", bop = true, npc = "Lord Roccor (Blackrock Depths)", zone = "Blackrock Depths", x = 35.0, y = 84.0, note = "BRD Boss Drop" },
    { name = "Gnomish Engineering Compendium", prof = "Engineering", reqSkill = 200, faction = "Alliance", itemID = nil, spellID = 20219, originType = "quest", bop = true, npc = "Tinkmaster Overspark", zone = "Ironforge", subzone = "Tinker Town", x = 69.5, y = 50.2, questID = 3641, altQuestIDs = { 3641, 3643 }, note = "Gnomish Engineering Specialization Unlock" },
    { name = "Gnomish Engineering Compendium", prof = "Engineering", reqSkill = 200, faction = "Horde", itemID = nil, spellID = 20219, originType = "quest", bop = true, npc = "Oglethorpe Obnoticus", zone = "Stranglethorn Vale", subzone = "Booty Bay", x = 28.3, y = 76.3, questID = 3643, altQuestIDs = { 3641, 3643 }, note = "Gnomish Engineering Specialization Unlock" },
    { name = "Goblin Engineering Compendium", prof = "Engineering", reqSkill = 200, faction = "Neutral", itemID = nil, spellID = 20222, originType = "quest", bop = true, npc = "Nixx Sprocketspring", zone = "Tanaris", subzone = "Gadgetzan", x = 52.4, y = 27.3, questID = 3639, note = "Goblin Engineering Specialization Unlock" },
    { name = "Pattern: Chromatic Cloak (Manual)", prof = "Leatherworking", reqSkill = 300, faction = "Neutral", itemID = 18517, spellID = 22926, originType = "drop", bop = false, npc = "Knot Thimblejack's Cache (DMN)", zone = "Feralas", subzone = "Dire Maul North", x = 60.2, y = 34.8, note = "Dire Maul North Cache Drop" },
    { name = "Pattern: Mooncloth (Tome)", prof = "Tailoring", reqSkill = 230, faction = "Neutral", itemID = 14526, spellID = 18560, originType = "vendor", bop = true, npcID = 11189, npc = "Qia", zone = "Winterspring", subzone = "Everlook", x = 61.2, y = 37.2, note = "Everlook Vendor (Limited Supply)" },
}
PM.BOOK_RECIPES = NS.PROFESSION_BOOK_RECIPES
if NS and NS.VendorRecipeAlert and type(NS.VendorRecipeAlert.InvalidateZoneDataCache) == "function" then
    NS.VendorRecipeAlert:InvalidateZoneDataCache()
end

-- 6. Dedicated World Drop Recipes & Books Catalog (FU-028(c) — Verified WoW: Forever 1.60.1)
-- Covers world-drop recipes, patterns, formulas, schematics, plans, and manuals/tomes across all professions.
NS.WORLD_DROP_RECIPES = {
    -- Tailoring (44 verified WoW: Forever 1.60.1 non-vendor drops)
    { name = "Pattern: Green Woolen Bag", prof = "Tailoring", reqSkill = 75, itemID = 4292, spellID = 3758, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 14-24", farmingZones = "Silverpine, Westfall, Barrens, Redridge / Chests", npc = "Lvl 14-24 Mobs — Silverpine, Westfall, Barrens / Chests", zone = "The Barrens", x = 50.0, y = 48.0, note = "10-slot craftable woolen bag world drop" },
    { name = "Pattern: Red Woolen Boots", prof = "Tailoring", reqSkill = 75, itemID = 4345, spellID = 3847, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 14-24", farmingZones = "Westfall, Barrens, Silverpine, Stonetalon", npc = "Lvl 14-24 Mobs — Westfall, Barrens, Silverpine", zone = "The Barrens", x = 48.0, y = 44.0, note = "Early woolen world drop pattern" },
    { name = "Pattern: Heavy Woolen Cloak", prof = "Tailoring", reqSkill = 80, itemID = 4346, spellID = 3844, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 15-26", farmingZones = "Barrens, Redridge, Duskwood, Ashenvale", npc = "Lvl 15-26 Mobs — Barrens, Redridge, Duskwood", zone = "Duskwood", x = 48.0, y = 52.0, note = "Early woolen cloak world drop" },
    { name = "Pattern: Reinforced Woolen Shoulders", prof = "Tailoring", reqSkill = 95, itemID = 4347, spellID = 3849, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 19-30", farmingZones = "Stonetalon, Hillsbrad, Duskwood, Wetlands", npc = "Lvl 19-30 Mobs — Stonetalon, Hillsbrad, Wetlands", zone = "Hillsbrad Foothills", x = 50.0, y = 46.0, note = "Woolen shoulders world drop" },
    { name = "Pattern: Phoenix Gloves", prof = "Tailoring", reqSkill = 100, itemID = 4348, spellID = 3868, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 20-32", farmingZones = "Hillsbrad, Wetlands, Thousand Needles", npc = "Lvl 20-32 Mobs — Hillsbrad, Wetlands, Thousand Needles", zone = "Wetlands", x = 50.0, y = 48.0, note = "+Fire spell damage gloves world drop" },
    { name = "Pattern: Phoenix Pants", prof = "Tailoring", reqSkill = 100, itemID = 4349, spellID = 3851, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 20-32", farmingZones = "Hillsbrad, Wetlands, Thousand Needles", npc = "Lvl 20-32 Mobs — Hillsbrad, Wetlands, Thousand Needles", zone = "Wetlands", x = 52.0, y = 50.0, note = "+Fire spell damage pants world drop" },
    { name = "Pattern: Spider Silk Slippers", prof = "Tailoring", reqSkill = 115, itemID = 4350, spellID = 3856, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 24-35", farmingZones = "Hillsbrad, Ashenvale, Thousand Needles, STV", npc = "Lvl 24-35 Mobs — Hillsbrad, Ashenvale, STV", zone = "Ashenvale", x = 52.0, y = 55.0, note = "Early silk boots world drop" },
    { name = "Pattern: Hands of Darkness", prof = "Tailoring", reqSkill = 120, itemID = 7092, spellID = 8780, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 25-36", farmingZones = "STV, Desolace, Arathi Highlands", npc = "Lvl 25-36 Mobs — STV, Desolace, Arathi Highlands", zone = "Arathi Highlands", x = 52.0, y = 48.0, note = "Shadow damage cloth gloves world drop" },
    { name = "Pattern: Robes of Arcana", prof = "Tailoring", reqSkill = 125, itemID = 5773, spellID = 6692, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 25-36", farmingZones = "Duskwood, Hillsbrad, Arathi Highlands", npc = "Dark Strand / Defias Enchanters — Duskwood, Hillsbrad", zone = "Duskwood", x = 45.0, y = 38.0, note = "Required for Warlock class quest & caster leveling" },
    { name = "Pattern: Truefaith Gloves", prof = "Tailoring", reqSkill = 125, itemID = 7091, spellID = 8782, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 25-36", farmingZones = "STV, Hillsbrad, Thousand Needles", npc = "Lvl 25-36 Mobs — STV, Hillsbrad, Thousand Needles", zone = "Hillsbrad Foothills", x = 54.0, y = 40.0, note = "Shadow/caster cloth gloves world drop" },
    { name = "Pattern: Shadow Hood", prof = "Tailoring", reqSkill = 135, itemID = 4351, spellID = 3858, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 27-39", farmingZones = "STV, Desolace, Arathi Highlands / Chests", npc = "Lvl 27-39 Mobs — STV, Desolace, Arathi Highlands / Chests", zone = "Desolace", x = 52.0, y = 50.0, note = "Mid-bracket caster hood world drop" },
    { name = "Pattern: Boots of the Enchanter", prof = "Tailoring", reqSkill = 140, itemID = 4352, spellID = 3860, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 28-40", farmingZones = "STV, Desolace, Arathi Highlands, Badlands", npc = "Lvl 28-40 Mobs — STV, Desolace, Arathi Highlands", zone = "Stranglethorn Vale", x = 40.0, y = 48.0, note = "Spirit/Intellect silk boots world drop" },
    { name = "Pattern: Green Silk Pack", prof = "Tailoring", reqSkill = 140, itemID = 5774, spellID = 6693, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 27-39", farmingZones = "STV, Desolace, Arathi Highlands / Iron & Strong Iron Lockboxes & Chests", npc = "Lvl 27-39 Mobs — STV, Desolace, Arathi Highlands / Iron & Strong Iron Lockboxes & Chests", zone = "Stranglethorn Vale", x = 38.0, y = 42.0, note = "Forever 1.60.1: 12-slot bag (Tailoring 140; +2 slots vs Classic)" },
    { name = "Pattern: Spider Belt", prof = "Tailoring", reqSkill = 145, itemID = 4353, spellID = 3863, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 30-42", farmingZones = "STV, Arathi Highlands, Badlands, Swamp of Sorrows", npc = "Lvl 30-42 Mobs — STV, Arathi Highlands, Badlands", zone = "Arathi Highlands", x = 55.0, y = 50.0, note = "Immobilize-removal silk belt world drop" },
    { name = "Pattern: Black Silk Pack", prof = "Tailoring", reqSkill = 150, itemID = 5775, spellID = 6695, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 32-44", farmingZones = "STV, Badlands, Swamp of Sorrows / Chests", npc = "Lvl 32-44 Mobs — STV, Badlands, Swamp of Sorrows / Chests", zone = "Stranglethorn Vale", x = 42.0, y = 46.0, note = "Forever 1.60.1: 12-slot bag (Tailoring 150)" },
    { name = "Pattern: Rich Purple Silk Shirt", prof = "Tailoring", reqSkill = 150, itemID = 4354, spellID = 3872, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 31-43", farmingZones = "STV, Badlands, Dustwallow Marsh / Chests", npc = "Lvl 31-43 Mobs — STV, Badlands, Dustwallow Marsh / Chests", zone = "Stranglethorn Vale", x = 44.0, y = 40.0, note = "Rare cosmetic purple silk shirt world drop" },
    { name = "Pattern: Icy Cloak", prof = "Tailoring", reqSkill = 165, itemID = 4355, spellID = 3862, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 35-46", farmingZones = "Tanaris, Feralas, Hinterlands, Badlands", npc = "Lvl 35-46 Mobs — Tanaris, Feralas, Hinterlands", zone = "Feralas", x = 52.0, y = 48.0, note = "Frost resistance cloak world drop" },
    { name = "Pattern: Star Belt", prof = "Tailoring", reqSkill = 165, itemID = 4356, spellID = 3864, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 35-46", farmingZones = "Tanaris, Feralas, Hinterlands, Searing Gorge", npc = "Lvl 35-46 Mobs — Tanaris, Feralas, Hinterlands", zone = "Tanaris", x = 50.0, y = 48.0, note = "Mid-tier silk caster belt world drop" },
    { name = "Pattern: Red Mageweave Pants", prof = "Tailoring", reqSkill = 180, itemID = 10302, spellID = 12060, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-48", farmingZones = "Tanaris, Feralas, Hinterlands, Azshara", npc = "Lvl 38-48 Mobs — Tanaris, Feralas, Hinterlands", zone = "Feralas", x = 50.0, y = 46.0, note = "Red Mageweave legs world drop" },
    { name = "Pattern: Red Mageweave Vest", prof = "Tailoring", reqSkill = 180, itemID = 10300, spellID = 12056, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-48", farmingZones = "Tanaris, Feralas, Hinterlands, Azshara", npc = "Lvl 38-48 Mobs — Tanaris, Feralas, Hinterlands", zone = "Tanaris", x = 54.0, y = 45.0, note = "Red Mageweave chest world drop" },
    { name = "Pattern: White Bandit Mask", prof = "Tailoring", reqSkill = 180, itemID = 10301, spellID = 12059, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-48", farmingZones = "Tanaris, Feralas, Hinterlands, Azshara", npc = "Lvl 38-48 Mobs — Tanaris, Feralas, Hinterlands", zone = "Tanaris", x = 52.0, y = 42.0, note = "Iconic White Bandit Mask world drop" },
    { name = "Pattern: Red Mageweave Gloves", prof = "Tailoring", reqSkill = 190, itemID = 10312, spellID = 12066, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 40-50", farmingZones = "Tanaris, Feralas, Blasted Lands, Searing Gorge", npc = "Lvl 40-50 Mobs — Tanaris, Feralas, Searing Gorge", zone = "Searing Gorge", x = 48.0, y = 46.0, note = "Red Mageweave gloves world drop" },
    { name = "Pattern: Red Mageweave Shoulders", prof = "Tailoring", reqSkill = 195, itemID = 10315, spellID = 12078, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 42-52", farmingZones = "Tanaris, Azshara, Un'Goro, Felwood", npc = "Lvl 42-52 Mobs — Tanaris, Azshara, Un'Goro", zone = "Azshara", x = 50.0, y = 48.0, note = "Red Mageweave shoulders world drop" },
    { name = "Pattern: Admiral's Hat", prof = "Tailoring", reqSkill = 200, itemID = 10318, spellID = 12081, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 43-54", farmingZones = "Tanaris, Feralas, Hinterlands, Azshara", npc = "Lvl 43-54 Mobs — Tanaris, Feralas, Azshara", zone = "Tanaris", x = 58.0, y = 46.0, note = "Party Stamina aura hat world drop" },
    { name = "Pattern: Red Mageweave Headband", prof = "Tailoring", reqSkill = 200, itemID = 10320, spellID = 12084, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 43-54", farmingZones = "Tanaris, Felwood, Un'Goro, Blasted Lands", npc = "Lvl 43-54 Mobs — Tanaris, Felwood, Un'Goro", zone = "Felwood", x = 50.0, y = 52.0, note = "Red Mageweave headband world drop" },
    { name = "Pattern: Ghostweave Belt", prof = "Tailoring", reqSkill = 220, itemID = 14473, spellID = 18410, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 48-56", farmingZones = "Felwood, Un'Goro, Western Plaguelands", npc = "Lvl 48-56 Mobs — Felwood, Un'Goro, WPL", zone = "Western Plaguelands", x = 50.0, y = 52.0, note = "Ghostweave caster belt world drop" },
    { name = "Pattern: Brightcloth Robe", prof = "Tailoring", reqSkill = 225, itemID = 14478, spellID = 18414, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 50-58", farmingZones = "Felwood, WPL, EPL, Winterspring", npc = "Lvl 50-58 Mobs — Felwood, WPL, EPL, Winterspring", zone = "Western Plaguelands", x = 52.0, y = 50.0, note = "Brightcloth robe world drop" },
    { name = "Pattern: Brightcloth Cloak", prof = "Tailoring", reqSkill = 230, itemID = 14484, spellID = 18420, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 50-58", farmingZones = "WPL, EPL, Burning Steppes, Winterspring", npc = "Lvl 50-58 Mobs — WPL, EPL, Burning Steppes", zone = "Burning Steppes", x = 50.0, y = 48.0, note = "Brightcloth cloak world drop" },
    { name = "Pattern: Wizardweave Leggings", prof = "Tailoring", reqSkill = 230, itemID = 14485, spellID = 18421, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 50-58", farmingZones = "WPL, EPL, Winterspring, Silithus", npc = "Lvl 50-58 Mobs — WPL, EPL, Winterspring", zone = "Eastern Plaguelands", x = 50.0, y = 50.0, note = "Wizardweave leggings world drop" },
    { name = "Pattern: Felcloth Boots", prof = "Tailoring", reqSkill = 240, itemID = 14492, spellID = 18437, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 52-60", farmingZones = "Felwood, Azshara, Winterspring (Satyrs/Demons)", npc = "Jadefire / Jaedenar Demons — Felwood, Azshara", zone = "Felwood", x = 41.0, y = 66.0, note = "Felcloth shadow boots world drop" },
    { name = "Pattern: Felcloth Hood", prof = "Tailoring", reqSkill = 245, itemID = 14496, spellID = 18442, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 53-60", farmingZones = "Felwood, Azshara, Blasted Lands, Winterspring", npc = "Lvl 53-60 Mobs — Felwood, EPL, Winterspring", zone = "Felwood", x = 44.0, y = 60.0, note = "Felcloth shadow hood world drop" },
    { name = "Pattern: Mooncloth Bag", prof = "Tailoring", reqSkill = 255, itemID = 14499, spellID = 18445, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus / Chests", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring, Silithus", zone = "Eastern Plaguelands", x = 52.0, y = 50.0, note = "Forever 1.60.1: 18-slot bag (Tailoring 255)" },
    { name = "Pattern: Wizardweave Robe", prof = "Tailoring", reqSkill = 255, itemID = 14500, spellID = 18446, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Winterspring", x = 54.0, y = 48.0, note = "Wizardweave robe world drop" },
    { name = "Pattern: Felcloth Robe", prof = "Tailoring", reqSkill = 260, itemID = 14506, spellID = 18451, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Felwood, Winterspring, EPL, Silithus", npc = "Lvl 55-60 Mobs — Felwood, Winterspring, EPL", zone = "Winterspring", x = 58.0, y = 74.0, note = "Felcloth shadow robe world drop" },
    { name = "Pattern: Wizardweave Turban", prof = "Tailoring", reqSkill = 260, itemID = 14505, spellID = 18450, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 55-60 Mobs — EPL, WPL, Winterspring", zone = "Winterspring", x = 56.0, y = 50.0, note = "Wizardweave turban world drop" },
    { name = "Pattern: Felcloth Shoulders", prof = "Tailoring", reqSkill = 265, itemID = 14508, spellID = 18453, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "Winterspring, EPL, Silithus, Burning Steppes", npc = "Lvl 56-60 Mobs — Winterspring, EPL, Silithus", zone = "Winterspring", x = 58.0, y = 78.0, note = "Felcloth shadow shoulders world drop" },
    { name = "Pattern: Mooncloth Vest", prof = "Tailoring", reqSkill = 270, itemID = 14501, spellID = 18447, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 55-60 Mobs — EPL, WPL, Winterspring", zone = "Eastern Plaguelands", x = 54.0, y = 48.0, note = "Mooncloth healer chest world drop" },
    { name = "Pattern: Mooncloth Shoulders", prof = "Tailoring", reqSkill = 275, itemID = 14507, spellID = 18448, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "EPL, Winterspring, Silithus", npc = "Lvl 56-60 Mobs — EPL, Winterspring, Silithus", zone = "Eastern Plaguelands", x = 56.0, y = 52.0, note = "Mooncloth healer shoulders world drop" },
    { name = "Pattern: Mooncloth Circlet", prof = "Tailoring", reqSkill = 280, itemID = 14509, spellID = 18452, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 57-60", farmingZones = "EPL, Winterspring, Silithus, Dire Maul", npc = "Lvl 57-60 Mobs — EPL, Winterspring, Silithus", zone = "Silithus", x = 50.0, y = 50.0, note = "Mooncloth healer circlet world drop" },
    { name = "Pattern: Gloves of Spell Mastery", prof = "Tailoring", reqSkill = 295, itemID = 14511, spellID = 18454, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 57-60", farmingZones = "EPL, Winterspring, Silithus, Endgame Dungeons", npc = "Lvl 57-60 Elites & World Drop — EPL, Silithus", zone = "Eastern Plaguelands", x = 50.0, y = 54.0, note = "+2% Spell Crit epic gloves pattern" },
    { name = "Pattern: Robe of the Archmage", prof = "Tailoring", reqSkill = 295, itemID = 14513, spellID = 18457, bop = true, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 56-60 Dungeon", farmingZones = "Lower Blackrock Spire (Firebrand Pyromancer)", npc = "Firebrand Pyromancer (LBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "Mage BiS BoP robe pattern (Tailoring 295)" },
    { name = "Pattern: Robe of the Void", prof = "Tailoring", reqSkill = 295, itemID = 14514, spellID = 18458, bop = true, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Scholomance (Darkmaster Gandling)", npc = "Darkmaster Gandling (Scholomance)", zone = "Western Plaguelands", x = 69.2, y = 73.0, note = "Warlock BiS BoP robe pattern (Tailoring 295)" },
    { name = "Pattern: Truefaith Vestments", prof = "Tailoring", reqSkill = 295, itemID = 14512, spellID = 18456, bop = true, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Stratholme Live (Balnazzar)", npc = "Balnazzar (Stratholme Live)", zone = "Eastern Plaguelands", x = 31.2, y = 13.0, note = "Priest BiS BoP healing chest pattern (Tailoring 295)" },
    { name = "Pattern: Bottomless Bag", prof = "Tailoring", reqSkill = 300, itemID = 14510, spellID = 18455, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 58-60", farmingZones = "EPL, Silithus, Winterspring, Raid Trash", npc = "Lvl 58-60 Elites & World Drop — EPL, Silithus", zone = "Silithus", x = 52.0, y = 48.0, note = "Forever 1.60.1: 20-slot Bottomless Bag (Tailoring 300)" },
    { name = "Pattern: Cloak of Earth and Sky", prof = "Tailoring", reqSkill = 300, itemID = 279319, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (ilvl 65 Cloak: +16 Stam, +14 Spi, +15 Nat/Arc/Fire SP; 1x Malleable Essence of Nature [274030])" },

    -- Alchemy (32 verified WoW: Forever 1.60.1 non-vendor drops)
    { name = "Recipe: Elixir of Minor Agility", prof = "Alchemy", reqSkill = 50, itemID = 2553, spellID = 3230, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 8-18", farmingZones = "Elwynn, Durotar, Barrens, Westfall, Silverpine", npc = "Lvl 8-18 Mobs — Barrens, Westfall, Silverpine", zone = "The Barrens", x = 50.0, y = 44.0, note = "Early agility elixir world drop" },
    { name = "Recipe: Swiftness Potion", prof = "Alchemy", reqSkill = 60, itemID = 2555, spellID = 2335, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 12-25", farmingZones = "Barrens, Westfall, Redridge, Silverpine, Hillsbrad", npc = "Lvl 12-25 Mobs — Barrens, Westfall, Hillsbrad", zone = "The Barrens", x = 50.0, y = 50.0, note = "+50% run speed potion world drop" },
    { name = "Recipe: Elixir of Giant Growth", prof = "Alchemy", reqSkill = 90, itemID = 6663, spellID = 8240, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 15-26", farmingZones = "The Barrens, Silverpine, Stonetalon", npc = "Lvl 15-26 Mobs — The Barrens, Silverpine", zone = "The Barrens", x = 48.0, y = 42.0, note = "+8 Strength & enlarged size elixir" },
    { name = "Recipe: Minor Magic Resistance Potion", prof = "Alchemy", reqSkill = 110, itemID = 3393, spellID = 3172, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 18-30", farmingZones = "Hillsbrad, Ashenvale, Wetlands, Duskwood", npc = "Lvl 18-30 Mobs — Hillsbrad, Ashenvale, Wetlands", zone = "Hillsbrad Foothills", x = 50.0, y = 48.0, note = "Magic resistance potion world drop" },
    { name = "Recipe: Potion of Poison Cleansing", prof = "Alchemy", reqSkill = 120, itemID = 3394, spellID = 3174, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 20-32", farmingZones = "Hillsbrad, Wetlands, Thousand Needles, STV", npc = "Lvl 20-32 Mobs — Hillsbrad, Wetlands, STV", zone = "Wetlands", x = 48.0, y = 50.0, note = "Poison cure potion world drop" },
    { name = "Recipe: Elixir of Lesser Agility", prof = "Alchemy", reqSkill = 140, itemID = 3396, spellID = 2333, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 24-36", farmingZones = "STV, Hillsbrad, Arathi Highlands, Desolace", npc = "Lvl 24-36 Mobs — STV, Arathi Highlands, Desolace", zone = "Arathi Highlands", x = 50.0, y = 50.0, note = "Lesser agility elixir world drop" },
    { name = "Recipe: Draught of Water Walking", prof = "Alchemy", reqSkill = 180, itemID = 288206, spellID = 11447, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 60 Fishing", farmingZones = "Mount Hyjal (Fishing — Waters / Pools) or Auction House", npc = "Fishing — Mount Hyjal Waters", zone = "Mount Hyjal", x = 56.4, y = 42.8, note = "Forever 1.60.1: Rare Fishing catch in Mount Hyjal (BoE/AH); crafts Draught of Water Walking (30m)" },
    { name = "Recipe: Magic Resistance Potion", prof = "Alchemy", reqSkill = 210, itemID = 9293, spellID = 11453, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-48", farmingZones = "Tanaris, Feralas, Hinterlands, Badlands", npc = "Lvl 38-48 Mobs — Tanaris, Feralas, Hinterlands", zone = "Tanaris", x = 50.0, y = 50.0, note = "All-school magic resistance potion" },
    { name = "Recipe: Wildvine Potion", prof = "Alchemy", reqSkill = 225, itemID = 9294, spellID = 11458, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 40-50", farmingZones = "STV, Hinterlands, Feralas (Trolls / World)", npc = "Lvl 40-50 Mobs — Hinterlands, Feralas, STV", zone = "The Hinterlands", x = 54.0, y = 52.0, note = "Health & mana restore potion" },
    { name = "Recipe: Invisibility Potion", prof = "Alchemy", reqSkill = 235, itemID = 9295, spellID = 11464, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 42-52", farmingZones = "Tanaris, Feralas, Azshara, Searing Gorge", npc = "Lvl 42-52 Mobs — Tanaris, Feralas, Azshara", zone = "Tanaris", x = 48.0, y = 46.0, note = "18-sec invisibility potion world drop" },
    { name = "Recipe: Draught of Dream Vision", prof = "Alchemy", reqSkill = 240, itemID = 9297, spellID = 11468, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 44-54", farmingZones = "Tanaris, Feralas, Un'Goro, Felwood", npc = "Lvl 44-54 Mobs — Tanaris, Un'Goro, Felwood", zone = "Un'Goro Crater", x = 50.0, y = 50.0, note = "Scout vision potion world drop" },
    { name = "Recipe: Gift of Arthas", prof = "Alchemy", reqSkill = 240, itemID = 9296, spellID = 11466, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 44-54", farmingZones = "Western Plaguelands, Felwood, Un'Goro", npc = "Skeletal Flayer / Slavering Ghoul — WPL", zone = "Western Plaguelands", x = 48.0, y = 56.0, note = "Raid debuff tank elixir" },
    { name = "Recipe: Elixir of Giants", prof = "Alchemy", reqSkill = 245, itemID = 9298, spellID = 11472, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 45-55", farmingZones = "Tanaris, Feralas, Azshara, Blasted Lands", npc = "Lvl 45-55 Mobs — Tanaris, Feralas, Blasted Lands", zone = "Tanaris", x = 52.0, y = 48.0, note = "+25 Strength melee raid elixir" },
    { name = "Recipe: Elixir of Holy Power", prof = "Alchemy", reqSkill = 250, itemID = 21547, spellID = 26277, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 48-58", farmingZones = "WPL, EPL, Blasted Lands, Felwood", npc = "Lvl 48-58 Mobs — WPL, EPL, Blasted Lands", zone = "Eastern Plaguelands", x = 52.0, y = 48.0, note = "Holy spell power elixir world drop" },
    { name = "Recipe: Limited Invulnerability Potion", prof = "Alchemy", reqSkill = 250, itemID = 3395, spellID = 3175, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 46-58", farmingZones = "Felwood, Un'Goro, WPL, EPL, Winterspring", npc = "Lvl 46-58 Mobs — Felwood, WPL, EPL, Winterspring", zone = "Western Plaguelands", x = 50.0, y = 48.0, note = "Physical immunity raid survival potion (LIP)" },
    { name = "Recipe: Elixir of the Sages", prof = "Alchemy", reqSkill = 270, itemID = 13479, spellID = 17555, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 52-60", farmingZones = "WPL, EPL, Burning Steppes, Winterspring", npc = "Scarlet Enchanter / Cleric — WPL, EPL", zone = "Western Plaguelands", x = 54.0, y = 26.0, note = "+18 Int & Spirit healer elixir" },
    { name = "Recipe: Transmute Earth to Life", prof = "Alchemy", reqSkill = 275, itemID = 13489, spellID = 17566, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Winterspring", x = 52.0, y = 48.0, note = "Earth to Life transmute world drop" },
    { name = "Recipe: Transmute Life to Earth", prof = "Alchemy", reqSkill = 275, itemID = 13488, spellID = 17565, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Winterspring", x = 54.0, y = 50.0, note = "Life to Earth transmute world drop" },
    { name = "Recipe: Transmute Undeath to Water", prof = "Alchemy", reqSkill = 275, itemID = 13486, spellID = 17563, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring, Silithus", zone = "Eastern Plaguelands", x = 52.0, y = 45.0, note = "High-profit Undeath to Water transmute" },
    { name = "Recipe: Transmute Water to Undeath", prof = "Alchemy", reqSkill = 275, itemID = 13487, spellID = 17564, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Eastern Plaguelands", x = 54.0, y = 46.0, note = "Water to Undeath transmute world drop" },
    { name = "Recipe: Elixir of the Mongoose", prof = "Alchemy", reqSkill = 280, itemID = 13491, spellID = 17571, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 52-58", farmingZones = "Felwood, Azshara (Jadefire Satyrs)", npc = "Jadefire Satyr — Felwood, Azshara", zone = "Felwood", x = 41.0, y = 66.0, note = "+25 Agility & 2% Crit BiS raid elixir" },
    { name = "Recipe: Greater Stoneshield Potion", prof = "Alchemy", reqSkill = 280, itemID = 13490, spellID = 17570, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Burning Steppes, Winterspring", npc = "Lvl 54-60 Mobs — EPL, Burning Steppes, Winterspring", zone = "Burning Steppes", x = 50.0, y = 50.0, note = "+2000 Armor raid tank potion" },
    { name = "Recipe: Greater Arcane Elixir", prof = "Alchemy", reqSkill = 285, itemID = 13493, spellID = 17573, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Winterspring", x = 56.0, y = 52.0, note = "+35 Spell Power BiS caster elixir" },
    { name = "Recipe: Purification Potion", prof = "Alchemy", reqSkill = 285, itemID = 13492, spellID = 17572, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Eastern Plaguelands", x = 50.0, y = 52.0, note = "Curse/Disease/Poison dispel potion" },
    { name = "Recipe: Greater Arcane Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13497, spellID = 17577, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "Winterspring (Cobalt Mageweavers)", npc = "Cobalt Mageweaver — Winterspring", zone = "Winterspring", x = 58.2, y = 52.0, note = "Raid Arcane Protection potion" },
    { name = "Recipe: Greater Fire Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13494, spellID = 17574, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 55-60 Dungeon", farmingZones = "Lower Blackrock Spire (Firebrand Invoker)", npc = "Firebrand Invoker (LBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "Essential raid Fire Protection potion" },
    { name = "Recipe: Greater Frost Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13495, spellID = 17575, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "Winterspring (Frostmaul Giants)", npc = "Frostmaul Giant — Winterspring", zone = "Winterspring", x = 62.0, y = 68.0, note = "Raid Frost Protection potion" },
    { name = "Recipe: Greater Holy Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13500, spellID = 17579, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Eastern Plaguelands, Western Plaguelands", npc = "Scarlet Cleric / High Priest — EPL, WPL", zone = "Eastern Plaguelands", x = 54.0, y = 38.0, note = "Holy Protection potion world drop" },
    { name = "Recipe: Greater Nature Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13496, spellID = 17576, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Western Plaguelands (Rotting Behemoths / Decaying Horrors)", npc = "Rotting Behemoth — Western Plaguelands", zone = "Western Plaguelands", x = 58.0, y = 40.0, note = "Raid Nature Protection potion" },
    { name = "Recipe: Greater Shadow Protection Potion", prof = "Alchemy", reqSkill = 290, itemID = 13499, spellID = 17578, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Eastern Plaguelands (Dark Adepts / Shadowmages)", npc = "Dark Adept — Eastern Plaguelands", zone = "Eastern Plaguelands", x = 56.0, y = 32.0, note = "Raid Shadow Protection potion" },
    { name = "Recipe: Major Mana Potion", prof = "Alchemy", reqSkill = 295, itemID = 13501, spellID = 17580, bop = true, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Scholomance (Darkmaster Gandling)", npc = "Darkmaster Gandling (Scholomance)", zone = "Western Plaguelands", x = 69.2, y = 73.0, note = "BoP Major Mana Potion recipe" },
    { name = "Recipe: Flask of Chromatic Resistance", prof = "Alchemy", reqSkill = 300, itemID = 13522, spellID = 17638, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 60 Dungeon", farmingZones = "Upper Blackrock Spire (General Drakkisath)", npc = "General Drakkisath (UBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "All-resist raid flask (Dec 11: 20x Icecap, 6x Mountain Silversage, 1x Black Lotus)" },
    { name = "Recipe: Flask of Natural Accuracy",   prof = "Alchemy", reqSkill = 300, itemID = 274277, spellID = 1293559, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Bosses — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (12x Demonsage, 9x Golden Sansam, 1x Death Lotus, 1x Imbued Vial)" },
    { name = "Recipe: Flask of Natural Aggression", prof = "Alchemy", reqSkill = 300, itemID = 274278, spellID = 1293560, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Bosses — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (18x Demonsage, 6x Mountain Silversage, 1x Death Lotus, 1x Imbued Vial)" },
    { name = "Recipe: Flask of Natural Precision",  prof = "Alchemy", reqSkill = 300, itemID = 274279, spellID = 1293561, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Bosses — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (12x Marefoil, 9x Dreamfoil, 1x Death Lotus, 1x Imbued Vial)" },
    { name = "Recipe: Flask of Natural Swiftness",  prof = "Alchemy", reqSkill = 300, itemID = 274280, spellID = 1293562, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Bosses — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "BoP Raid Drop (+60 Stam / +5% Haste in Hyjal & Barrow Deeps; 18x Marefoil, 6x Icecap, 1x Death Lotus)" },

    -- Blacksmithing (26 verified WoW: Forever 1.60.1 non-vendor drops)
    { name = "Plans: Copper Chain Vest", prof = "Blacksmithing", reqSkill = 30, itemID = 3609, spellID = 3321, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 6-16", farmingZones = "Elwynn, Durotar, Dun Morogh, Barrens", npc = "Lvl 6-16 Mobs — Elwynn, Durotar, Barrens", zone = "Durotar", x = 50.0, y = 48.0, note = "Early Copper Chain Vest world drop" },
    { name = "Plans: Runed Copper Breastplate", prof = "Blacksmithing", reqSkill = 55, itemID = 2881, spellID = 2667, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 10-20", farmingZones = "Westfall, Barrens, Silverpine, Loch Modan", npc = "Lvl 10-20 Mobs — Westfall, Barrens, Silverpine", zone = "Westfall", x = 48.0, y = 50.0, note = "Runed Copper Breastplate world drop" },
    { name = "Plans: Deadly Bronze Poniard", prof = "Blacksmithing", reqSkill = 100, itemID = 2883, spellID = 3295, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 18-30", farmingZones = "Wetlands, Hillsbrad, Redridge, Ashenvale", npc = "Lvl 18-30 Mobs — Wetlands, Hillsbrad, Ashenvale", zone = "Wetlands", x = 48.0, y = 45.0, note = "Deadly Bronze Poniard world drop" },
    { name = "Plans: Green Iron Boots", prof = "Blacksmithing", reqSkill = 120, itemID = 3611, spellID = 3334, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 24-35", farmingZones = "Hillsbrad, Wetlands, Thousand Needles, STV", npc = "Lvl 24-35 Mobs — Hillsbrad, Wetlands, STV", zone = "Hillsbrad Foothills", x = 50.0, y = 52.0, note = "Green Iron Boots world drop" },
    { name = "Plans: Iron Shield Spike", prof = "Blacksmithing", reqSkill = 125, itemID = 6044, spellID = 7221, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 24-36", farmingZones = "Hillsbrad, STV, Desolace, Arathi Highlands / Chests", npc = "Lvl 24-36 Mobs — Hillsbrad, STV, Arathi / Chests", zone = "Arathi Highlands", x = 50.0, y = 46.0, note = "Iron Shield Spike tank threat world drop" },
    { name = "Plans: Green Iron Shoulders", prof = "Blacksmithing", reqSkill = 135, itemID = 3870, spellID = 3504, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 26-38", farmingZones = "STV, Desolace, Arathi Highlands", npc = "Lvl 26-38 Mobs — STV, Desolace, Arathi Highlands", zone = "Desolace", x = 50.0, y = 48.0, note = "Green Iron Shoulders world drop" },
    { name = "Plans: Iron Counterweight", prof = "Blacksmithing", reqSkill = 140, itemID = 6045, spellID = 7222, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 27-39", farmingZones = "STV, Desolace, Arathi Highlands, Badlands", npc = "Lvl 27-39 Mobs — STV, Desolace, Arathi Highlands", zone = "Stranglethorn Vale", x = 40.0, y = 45.0, note = "+3% attack speed 2H weapon counterweight" },
    { name = "Plans: Steel Weapon Chain", prof = "Blacksmithing", reqSkill = 165, itemID = 6046, spellID = 7224, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 33-45", farmingZones = "STV, Badlands, Tanaris, Feralas / Chests", npc = "Lvl 33-45 Mobs — STV, Badlands, Tanaris / Chests", zone = "Badlands", x = 50.0, y = 52.0, note = "Disarm immunity weapon chain world drop" },
    { name = "Plans: Shadow Crescent Axe", prof = "Blacksmithing", reqSkill = 175, itemID = 3869, spellID = 3500, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 35-46", farmingZones = "Tanaris, Feralas, Badlands, Swamp of Sorrows", npc = "Lvl 35-46 Mobs — Tanaris, Feralas, Badlands", zone = "Feralas", x = 52.0, y = 50.0, note = "Shadow Crescent Axe world drop" },
    { name = "Plans: Mithril Shield Spike", prof = "Blacksmithing", reqSkill = 190, itemID = 7976, spellID = 9939, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-48", farmingZones = "Tanaris, Feralas, Hinterlands, Searing Gorge", npc = "Lvl 38-48 Mobs — Tanaris, Feralas, Hinterlands", zone = "Tanaris", x = 50.0, y = 48.0, note = "Mithril Shield Spike world drop" },
    { name = "Plans: Heavy Mithril Helm", prof = "Blacksmithing", reqSkill = 220, itemID = 7990, spellID = 9970, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 44-54", farmingZones = "Tanaris, Feralas, Azshara, Un'Goro", npc = "Lvl 44-54 Mobs — Tanaris, Azshara, Un'Goro", zone = "Azshara", x = 48.0, y = 50.0, note = "Heavy Mithril Helm world drop" },
    { name = "Plans: Thorium Armor", prof = "Blacksmithing", reqSkill = 225, itemID = 12682, spellID = 16642, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 48-56", farmingZones = "Felwood, Un'Goro, WPL, Burning Steppes", npc = "Lvl 48-56 Mobs — Felwood, Un'Goro, WPL", zone = "Western Plaguelands", x = 48.0, y = 50.0, note = "Thorium Armor world drop" },
    { name = "Plans: Radiant Breastplate", prof = "Blacksmithing", reqSkill = 245, itemID = 12689, spellID = 16648, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 50-58", farmingZones = "WPL, EPL, Burning Steppes, Winterspring", npc = "Lvl 50-58 Mobs — WPL, EPL, Burning Steppes", zone = "Western Plaguelands", x = 50.0, y = 54.0, note = "Radiant Breastplate world drop" },
    { name = "Plans: Dawn's Edge", prof = "Blacksmithing", reqSkill = 250, itemID = 12821, spellID = 16970, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 54-60 Dungeon", farmingZones = "Stratholme / Scholomance / LBRS Trash", npc = "Endgame Dungeon Elites — LBRS, Scholomance", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "Dawn's Edge 1H Axe plans" },
    { name = "Plans: Thorium Shield Spike", prof = "Blacksmithing", reqSkill = 250, itemID = 12692, spellID = 16651, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 52-60", farmingZones = "WPL, EPL, Winterspring, Silithus / Chests", npc = "Lvl 52-60 Mobs — WPL, EPL, Winterspring / Chests", zone = "Eastern Plaguelands", x = 50.0, y = 48.0, note = "Endgame Thorium Shield Spike world drop" },
    { name = "Plans: Radiant Gloves", prof = "Blacksmithing", reqSkill = 260, itemID = 12695, spellID = 16654, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 53-60", farmingZones = "WPL, EPL, Winterspring, Burning Steppes", npc = "Lvl 53-60 Mobs — WPL, EPL, Winterspring", zone = "Eastern Plaguelands", x = 52.0, y = 50.0, note = "Radiant Gloves world drop" },
    { name = "Plans: Whitesoul Helm", prof = "Blacksmithing", reqSkill = 290, itemID = 12711, spellID = 16724, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "EPL, Winterspring, Silithus, Endgame Dungeons", npc = "Lvl 56-60 Mobs — EPL, Winterspring, Silithus", zone = "Winterspring", x = 54.0, y = 46.0, note = "Paladin/Healer Whitesoul Helm world drop" },
    { name = "Plans: Annihilator", prof = "Blacksmithing", reqSkill = 300, itemID = 12835, spellID = 16991, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 56-60 Dungeon", farmingZones = "Lower Blackrock Spire (Quartermaster Zigris)", npc = "Quartermaster Zigris (LBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "Armor-shredding Annihilator raid axe" },
    { name = "Plans: Arcanite Reaper", prof = "Blacksmithing", reqSkill = 300, itemID = 12838, spellID = 16994, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 56-60 Dungeon", farmingZones = "Lower Blackrock Spire (Bannok Grimaxe)", npc = "Bannok Grimaxe (LBRS)", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "Iconic slow 2H Arcanite Reaper plans" },
    { name = "Plans: Frostguard", prof = "Blacksmithing", reqSkill = 300, itemID = 12836, spellID = 16992, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Scholomance (Foreman Marcrid / Trash)", npc = "Scholomance Elites", zone = "Western Plaguelands", x = 69.2, y = 73.0, note = "Frostguard 1H sword plans" },
    { name = "Plans: Heartseeker", prof = "Blacksmithing", reqSkill = 300, itemID = 12839, spellID = 16995, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Stratholme Live (Cannon Master Willey)", npc = "Cannon Master Willey (Stratholme Live)", zone = "Eastern Plaguelands", x = 31.2, y = 13.0, note = "Heartseeker epic dagger plans" },
    { name = "Plans: Lionheart Helm", prof = "Blacksmithing", reqSkill = 300, itemID = 12717, spellID = 16729, bop = false, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60+ Raid / World", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal, Endgame Elites", npc = "Lvl 60+ Raid Bosses & Elites — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4, note = "Armorsmithing BiS 2% Hit + 2% Crit epic helm" },
    { name = "Plans: Persuader", prof = "Blacksmithing", reqSkill = 300, itemID = 22390, spellID = 27830, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 58-60", farmingZones = "Silithus, EPL, Winterspring, Raid Trash", npc = "Lvl 58-60 Elites & World Drop — Silithus, EPL", zone = "Silithus", x = 54.0, y = 50.0, note = "Persuader epic 1H mace plans" },
    { name = "Plans: Sageblade", prof = "Blacksmithing", reqSkill = 300, itemID = 22389, spellID = 27832, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 58-60", farmingZones = "Silithus, EPL, Winterspring, Raid Trash", npc = "Lvl 58-60 Elites & World Drop — Silithus, EPL", zone = "Silithus", x = 52.0, y = 48.0, note = "Spellblade caster sword plans" },
    { name = "Plans: Stronghold Gauntlets", prof = "Blacksmithing", reqSkill = 300, itemID = 12720, spellID = 16741, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "EPL, Winterspring, Silithus, Raid Trash", npc = "Lvl 56-60 Elites & World Drop — Winterspring, EPL", zone = "Winterspring", x = 55.0, y = 45.0, note = "Disarm-immune tank/PvP epic gauntlets" },
    { name = "Plans: Titanic Leggings", prof = "Blacksmithing", reqSkill = 300, itemID = 22388, spellID = 27829, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 58-60", farmingZones = "Silithus, EPL, Winterspring, Raid Trash", npc = "Lvl 58-60 Elites & World Drop — Silithus, EPL", zone = "Silithus", x = 50.0, y = 50.0, note = "BiS plate DPS Titanic Leggings plans" },
    { name = "Plans: Ironwood Blade",   prof = "Blacksmithing", reqSkill = 300, itemID = 279308, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Blacksmithing Plan" },
    { name = "Plans: Evergreen Shield", prof = "Blacksmithing", reqSkill = 300, itemID = 279311, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Blacksmithing Shield Plan" },

    -- Cooking (4 verified WoW: Forever 1.60.1 non-vendor drops)
    { name = "Recipe: Tasty Raptor Bites", prof = "Cooking", reqSkill = 25, itemID = 250187, spellID = 1250156, bop = true, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 10-20", farmingZones = "The Barrens, Durotar (Raptors)", npc = "Raptors — The Barrens, Durotar", zone = "The Barrens", x = 54.0, y = 44.0, note = "WoW: Forever 1.60.1 custom BoP Cooking drop" },
    { name = "Recipe: Breakfast Omelette", prof = "Cooking", reqSkill = 75, itemID = 250188, spellID = 1250157, bop = true, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 15-25", farmingZones = "Redridge Mountains (Dire Condors)", npc = "Dire Condor — Redridge Mountains", zone = "Redridge Mountains", x = 58.6, y = 46.8, note = "WoW: Forever 1.60.1 custom BoP Cooking drop" },
    { name = "Recipe: Savory Deviate Delight", prof = "Cooking", reqSkill = 85, itemID = 6661, spellID = 8238, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 12-25", farmingZones = "The Barrens, Wailing Caverns", npc = "Lvl 12-25 Mobs — The Barrens / Wailing Caverns", zone = "The Barrens", x = 46.5, y = 36.2, note = "Iconic Ninja/Pirate Savory Deviate Delight" },
    { name = "Recipe: Clam Linguine", prof = "Cooking", reqSkill = 275, itemID = 250189, spellID = 1250158, bop = true, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 50-60", farmingZones = "Azshara, Feralas, Tanaris (Coastal Mobs)", npc = "Coastal Mobs — Azshara, Feralas, Tanaris", zone = "Azshara", x = 62.0, y = 52.0, note = "WoW: Forever 1.60.1 custom BoP Cooking drop" },

    -- Enchanting (27 verified WoW: Forever 1.60.1 non-vendor drops)
    { name = "Formula: Enchant Bracer - Minor Spirit", prof = "Enchanting", reqSkill = 60, itemID = 6344, spellID = 7766, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 10-20", farmingZones = "Westfall, Barrens, Silverpine, Loch Modan", npc = "Lvl 10-20 Mobs — Westfall, Barrens, Silverpine", zone = "The Barrens", x = 50.0, y = 46.0, note = "Early bracer spirit formula" },
    { name = "Formula: Enchant Bracer - Minor Strength", prof = "Enchanting", reqSkill = 80, itemID = 6347, spellID = 7782, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 12-22", farmingZones = "Westfall, Barrens, Redridge, Silverpine", npc = "Lvl 12-22 Mobs — Barrens, Redridge, Silverpine", zone = "Redridge Mountains", x = 48.0, y = 50.0, note = "Early bracer strength formula" },
    { name = "Formula: Enchant Weapon - Minor Beastslayer", prof = "Enchanting", reqSkill = 90, itemID = 6348, spellID = 7786, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 14-24", farmingZones = "Barrens, Redridge, Silverpine, Stonetalon", npc = "Lvl 14-24 Mobs — Barrens, Redridge, Stonetalon", zone = "Stonetalon Mountains", x = 50.0, y = 52.0, note = "Minor Beastslayer glowing weapon enchant" },
    { name = "Formula: Enchant Boots - Minor Agility", prof = "Enchanting", reqSkill = 125, itemID = 6377, spellID = 7867, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 20-32", farmingZones = "Hillsbrad, Wetlands, Duskwood, Ashenvale", npc = "Lvl 20-32 Mobs — Hillsbrad, Wetlands, Duskwood", zone = "Hillsbrad Foothills", x = 50.0, y = 50.0, note = "Minor Agility boots enchant" },
    { name = "Formula: Enchant Gloves - Herbalism", prof = "Enchanting", reqSkill = 145, itemID = 11151, spellID = 13617, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 25-36", farmingZones = "STV, Arathi Highlands, Desolace, Hillsbrad", npc = "Lvl 25-36 Mobs — STV, Arathi Highlands, Desolace", zone = "Desolace", x = 52.0, y = 48.0, note = "+2 Herbalism gloves enchant" },
    { name = "Formula: Enchant Gloves - Mining", prof = "Enchanting", reqSkill = 145, itemID = 11150, spellID = 13612, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 25-36", farmingZones = "STV, Arathi Highlands, Desolace, Thousand Needles", npc = "Lvl 25-36 Mobs — STV, Arathi Highlands, Desolace", zone = "Arathi Highlands", x = 50.0, y = 50.0, note = "+2 Mining gloves enchant" },
    { name = "Formula: Enchant Gloves - Skinning", prof = "Enchanting", reqSkill = 200, itemID = 11166, spellID = 13698, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 35-46", farmingZones = "STV, Tanaris, Feralas, Hinterlands", npc = "Lvl 35-46 Mobs — STV, Tanaris, Feralas", zone = "Stranglethorn Vale", x = 42.0, y = 46.0, note = "+5 Skinning gloves enchant" },
    { name = "Formula: Enchant Shield - Stamina", prof = "Enchanting", reqSkill = 210, itemID = 11202, spellID = 13817, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-48", farmingZones = "Tanaris, Feralas, Hinterlands, Searing Gorge", npc = "Lvl 38-48 Mobs — Tanaris, Feralas, Hinterlands", zone = "Tanaris", x = 50.0, y = 48.0, note = "+5 Stamina shield enchant" },
    { name = "Formula: Enchant Gloves - Advanced Mining", prof = "Enchanting", reqSkill = 215, itemID = 11203, spellID = 13841, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 40-50", farmingZones = "Searing Gorge, Badlands, Tanaris (Dark Iron)", npc = "Venture Co. / Dark Iron — Searing Gorge, Tanaris", zone = "Searing Gorge", x = 50.0, y = 48.0, note = "+5 Mining gloves enchant" },
    { name = "Formula: Enchant Cloak - Lesser Agility", prof = "Enchanting", reqSkill = 225, itemID = 11206, spellID = 13882, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 42-52", farmingZones = "Tanaris, Feralas, Azshara, Un'Goro", npc = "Lvl 42-52 Mobs — Tanaris, Feralas, Azshara", zone = "Feralas", x = 50.0, y = 48.0, note = "+3 Agility cloak enchant" },
    { name = "Formula: Enchant Gloves - Advanced Herbalism", prof = "Enchanting", reqSkill = 225, itemID = 11205, spellID = 13868, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 42-52", farmingZones = "Swamp of Sorrows, Feralas, Hinterlands", npc = "Mire Lord / Bog Beasts — Swamp of Sorrows, Feralas", zone = "Swamp of Sorrows", x = 48.0, y = 50.0, note = "+5 Herbalism gloves enchant" },
    { name = "Formula: Enchant Weapon - Demonslaying", prof = "Enchanting", reqSkill = 230, itemID = 11208, spellID = 13915, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 44-54", farmingZones = "Blasted Lands, Felwood, Azshara, Un'Goro", npc = "Lvl 44-54 Mobs — Blasted Lands, Felwood, Azshara", zone = "Blasted Lands", x = 52.0, y = 46.0, note = "Demonslaying weapon enchant" },
    { name = "Formula: Enchant Bracer - Greater Stamina", prof = "Enchanting", reqSkill = 245, itemID = 11225, spellID = 13945, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 46-56", farmingZones = "Felwood, Un'Goro, WPL, Burning Steppes", npc = "Lvl 46-56 Mobs — Felwood, Un'Goro, WPL", zone = "Un'Goro Crater", x = 52.0, y = 48.0, note = "+7 Stamina bracer enchant" },
    { name = "Formula: Enchant Gloves - Riding Skill", prof = "Enchanting", reqSkill = 250, itemID = 11226, spellID = 13947, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 46-56", farmingZones = "Felwood, Un'Goro, WPL, Burning Steppes / Chests", npc = "Lvl 46-56 Mobs — Felwood, Un'Goro, WPL / Chests", zone = "Un'Goro Crater", x = 50.0, y = 50.0, note = "+2% Mount Speed gloves enchant" },
    { name = "Formula: Enchant Weapon - Fiery Weapon", prof = "Enchanting", reqSkill = 265, itemID = 11207, spellID = 13898, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 52-58 Dungeon", farmingZones = "Blackrock Depths (Pyromancer Loregrain)", npc = "Pyromancer Loregrain (BRD)", zone = "Burning Steppes", x = 35.0, y = 84.0, note = "Classic Fiery Weapon melee leveling/twink enchant" },
    { name = "Formula: Smoking Heart of the Mountain", prof = "Enchanting", reqSkill = 265, itemID = 11813, spellID = 15596, bop = true, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 52-58 Dungeon", farmingZones = "Blackrock Depths (Lord Roccor)", npc = "Lord Roccor (BRD)", zone = "Burning Steppes", x = 35.0, y = 84.0, isBook = true, note = "BoP Tank trinket formula (Smoking Heart of the Mountain)" },
    { name = "Formula: Enchant Gloves - Greater Agility", prof = "Enchanting", reqSkill = 270, itemID = 16219, spellID = 20012, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 52-60", farmingZones = "Felwood, Winterspring, EPL, Silithus", npc = "Legashi Rogue — Azshara / Felwood", zone = "Azshara", x = 54.0, y = 26.0, note = "+7 Agility gloves enchant" },
    { name = "Formula: Enchant Weapon - Icy Chill", prof = "Enchanting", reqSkill = 285, itemID = 16223, spellID = 20029, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Winterspring (Anguished Highborne)", npc = "Anguished Highborne — Winterspring", zone = "Winterspring", x = 52.0, y = 43.0, note = "Icy Chill slow-proc weapon enchant" },
    { name = "Formula: Enchant Boots - Greater Agility", prof = "Enchanting", reqSkill = 295, itemID = 16245, spellID = 20023, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "EPL, Winterspring, Silithus", npc = "Lvl 56-60 Mobs — EPL, Winterspring, Silithus", zone = "Eastern Plaguelands", x = 50.0, y = 48.0, note = "+7 Agility BiS melee boots enchant" },
    { name = "Formula: Enchant Bracer - Superior Strength", prof = "Enchanting", reqSkill = 295, itemID = 16246, spellID = 20010, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "Burning Steppes, EPL, Silithus (Deadwind Warlocks)", npc = "Deadwind Warlock / EPL Elites", zone = "Deadwind Pass", x = 50.0, y = 52.0, note = "+9 Strength BiS melee bracer enchant" },
    { name = "Formula: Enchant Gloves - Greater Strength", prof = "Enchanting", reqSkill = 295, itemID = 16244, spellID = 20013, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "LBRS, EPL, Winterspring, Silithus", npc = "Spirestone Mystic (LBRS) / World Drop", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "+7 Strength melee gloves enchant" },
    { name = "Formula: Enchant Weapon - Unholy Weapon", prof = "Enchanting", reqSkill = 295, itemID = 16248, spellID = 20033, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Stratholme Undead (Thuzadin Shadowcaster)", npc = "Thuzadin Shadowcaster (Stratholme)", zone = "Eastern Plaguelands", x = 31.2, y = 13.0, note = "Unholy Weapon proc enchant" },
    { name = "Formula: Enchant Chest - Greater Stats", prof = "Enchanting", reqSkill = 300, itemID = 16253, spellID = 20025, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "EPL, Winterspring, Silithus, Endgame Dungeons", npc = "Lvl 56-60 Mobs — EPL, Winterspring, Silithus", zone = "Eastern Plaguelands", x = 50.0, y = 50.0, note = "+4 All Stats BiS chest enchant" },
    { name = "Formula: Enchant Weapon - Crusader", prof = "Enchanting", reqSkill = 300, itemID = 16252, spellID = 20034, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Western Plaguelands (Scarlet Spellbinder), EPL", npc = "Scarlet Spellbinder — WPL (Hearthglen/Tyr's Hand)", zone = "Western Plaguelands", x = 54.0, y = 24.0, note = "+100 Str & heal proc BiS melee weapon enchant" },
    { name = "Formula: Enchant Weapon - Healing Power", prof = "Enchanting", reqSkill = 300, itemID = 18260, spellID = 22750, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal Summit", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4, note = "+55 Healing Power BiS healer weapon enchant" },
    { name = "Formula: Enchant Weapon - Lifestealing", prof = "Enchanting", reqSkill = 300, itemID = 16254, spellID = 20032, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 57-60 Dungeon", farmingZones = "Scholomance (Spectral Researcher)", npc = "Spectral Researcher (Scholomance)", zone = "Western Plaguelands", x = 69.2, y = 73.0, note = "Lifestealing proc weapon enchant" },
    { name = "Formula: Enchant Weapon - Spell Power", prof = "Enchanting", reqSkill = 300, itemID = 18259, spellID = 22749, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal Summit", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4, note = "+30 Spell Power BiS caster weapon enchant" },
    { name = "Formula: Totem of Urgency", prof = "Enchanting", reqSkill = 300, itemID = 279298, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "The Barrow Deeps (10m)", npc = "Phase 1 Raid Drops — The Barrow Deeps", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Enchanting Formula (crafts Totem of Urgency [279249])" },

    -- Engineering (21 verified WoW: Forever 1.60.1 non-vendor drops)
    { name = "Schematic: Mechanical Squirrel", prof = "Engineering", reqSkill = 75, itemID = 4408, spellID = 3928, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 10-22", farmingZones = "Westfall, Barrens, Silverpine, Redridge / Chests", npc = "Lvl 10-22 Mobs — Westfall, Barrens, Redridge / Chests", zone = "The Barrens", x = 50.0, y = 48.0, note = "Mechanical Squirrel companion pet schematic" },
    { name = "Schematic: Small Seaforium Charge", prof = "Engineering", reqSkill = 100, itemID = 4409, spellID = 3933, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 16-26", farmingZones = "Hillsbrad, Wetlands, Ashenvale, Duskwood", npc = "Lvl 16-26 Mobs — Hillsbrad, Wetlands, Duskwood", zone = "Wetlands", x = 50.0, y = 48.0, note = "Small Seaforium Charge lockpicking bomb" },
    { name = "Schematic: Shadow Goggles", prof = "Engineering", reqSkill = 120, itemID = 4410, spellID = 3940, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 20-32", farmingZones = "Hillsbrad, STV, Thousand Needles, Ashenvale", npc = "Lvl 20-32 Mobs — Hillsbrad, STV, Ashenvale", zone = "Hillsbrad Foothills", x = 50.0, y = 50.0, note = "Shadow Goggles early cloth/caster headgear" },
    { name = "Schematic: Flame Deflector", prof = "Engineering", reqSkill = 125, itemID = 4411, spellID = 3944, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 22-34", farmingZones = "Hillsbrad, STV, Arathi Highlands, Desolace", npc = "Lvl 22-34 Mobs — Hillsbrad, STV, Arathi Highlands", zone = "Arathi Highlands", x = 52.0, y = 48.0, note = "Flame Deflector fire-resist trinket" },
    { name = "Schematic: Moonsight Rifle", prof = "Engineering", reqSkill = 145, itemID = 4412, spellID = 3954, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 26-38", farmingZones = "STV, Desolace, Arathi Highlands, Badlands", npc = "Lvl 26-38 Mobs — STV, Desolace, Arathi Highlands", zone = "Stranglethorn Vale", x = 42.0, y = 44.0, note = "Moonsight Rifle schematic" },
    { name = "Schematic: Discombobulator Ray", prof = "Engineering", reqSkill = 160, itemID = 4413, spellID = 3959, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 28-36 Dungeon", farmingZones = "Gnomeregan (Mekgineer Thermaplugg)", npc = "Mekgineer Thermaplugg (Gnomeregan)", zone = "Dun Morogh", x = 24.0, y = 39.8, note = "PvP Leper Gnome polymorph trinket" },
    { name = "Schematic: Goblin Jumper Cables", prof = "Engineering", reqSkill = 165, itemID = 7561, spellID = 9273, bop = true, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 30-42", farmingZones = "STV, Badlands, Dustwallow, Arathi / Chests", npc = "Lvl 30-42 Mobs — STV, Badlands, Arathi / Chests", zone = "Stranglethorn Vale", x = 40.0, y = 50.0, note = "Out-of-combat resurrection utility trinket" },
    { name = "Schematic: Bright-Eye Goggles", prof = "Engineering", reqSkill = 175, itemID = 10601, spellID = 12587, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 32-44", farmingZones = "STV, Badlands, Tanaris, Feralas", npc = "Lvl 32-44 Mobs — STV, Badlands, Tanaris", zone = "Badlands", x = 50.0, y = 48.0, note = "Bright-Eye Goggles schematic" },
    { name = "Schematic: Craftsman's Monocle", prof = "Engineering", reqSkill = 185, itemID = 4415, spellID = 3966, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 34-46", farmingZones = "STV, Badlands, Tanaris, Feralas", npc = "Lvl 34-46 Mobs — STV, Badlands, Tanaris", zone = "Tanaris", x = 48.0, y = 46.0, note = "Craftsman's Monocle schematic" },
    { name = "Schematic: Catseye Ultra Goggles", prof = "Engineering", reqSkill = 220, itemID = 10603, spellID = 12607, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 40-52", farmingZones = "Tanaris, Feralas, Hinterlands, Azshara", npc = "Lvl 40-52 Mobs — Tanaris, Feralas, Azshara", zone = "Tanaris", x = 50.0, y = 46.0, note = "Stealth-detection Catseye Ultra Goggles" },
    { name = "Schematic: Parachute Cloak", prof = "Engineering", reqSkill = 225, itemID = 10606, spellID = 12616, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 40-52", farmingZones = "Tanaris, Feralas, Hinterlands, Searing Gorge", npc = "Lvl 40-52 Mobs — Tanaris, Feralas, Searing Gorge", zone = "Tanaris", x = 48.0, y = 44.0, note = "Slow-fall Parachute Cloak schematic" },
    { name = "Schematic: Sniper Scope", prof = "Engineering", reqSkill = 240, itemID = 10608, spellID = 12620, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 44-55", farmingZones = "Tanaris, Un'Goro, Felwood, Azshara", npc = "Lvl 44-55 Mobs — Tanaris, Un'Goro, Felwood", zone = "Tanaris", x = 50.0, y = 50.0, note = "+7 Ranged Damage Sniper Scope" },
    { name = "Schematic: Lifelike Mechanical Toad", prof = "Engineering", reqSkill = 265, itemID = 16044, spellID = 19793, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 50-58", farmingZones = "Felwood, WPL, EPL, Winterspring", npc = "Lvl 50-58 Mobs — Felwood, WPL, EPL", zone = "Western Plaguelands", x = 50.0, y = 48.0, note = "Lifelike Mechanical Toad pet schematic" },
    { name = "Schematic: Spellpower Goggles Xtreme Plus", prof = "Engineering", reqSkill = 270, itemID = 16045, spellID = 19794, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 52-60", farmingZones = "WPL, EPL, Burning Steppes, Winterspring", npc = "Lvl 52-60 Mobs — WPL, EPL, Winterspring", zone = "Eastern Plaguelands", x = 50.0, y = 50.0, note = "Spellpower Goggles Xtreme Plus" },
    { name = "Schematic: Dark Iron Bomb", prof = "Engineering", reqSkill = 285, itemID = 16049, spellID = 19799, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "Burning Steppes, Searing Gorge, BRD", npc = "Weapon Technician (BRD) / World Drop", zone = "Burning Steppes", x = 35.0, y = 84.0, note = "3-sec AoE stun Dark Iron Bomb" },
    { name = "Schematic: Thorium Shells", prof = "Engineering", reqSkill = 285, itemID = 16051, spellID = 19800, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "EPL, WPL, Winterspring, Silithus", npc = "Lvl 54-60 Mobs — EPL, WPL, Winterspring", zone = "Eastern Plaguelands", x = 52.0, y = 48.0, note = "High-DPS Hunter Thorium Shells" },
    { name = "Schematic: Arcane Bomb", prof = "Engineering", reqSkill = 300, itemID = 16055, spellID = 19831, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "EPL, Winterspring, Silithus, Endgame Dungeons", npc = "Lvl 56-60 Mobs — EPL, Winterspring, Silithus", zone = "Silithus", x = 50.0, y = 48.0, note = "Mana-burn & silence AoE Arcane Bomb" },
    { name = "Schematic: Arcanite Dragonling", prof = "Engineering", reqSkill = 300, itemID = 16054, spellID = 19830, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "Winterspring (Cobalt Mageweaver)", npc = "Cobalt Mageweaver — Winterspring", zone = "Winterspring", x = 58.2, y = 52.0, note = "Fire-vulnerability debuff raid dragonling" },
    { name = "Schematic: Biznicks 247x128 Accurascope", prof = "Engineering", reqSkill = 300, itemID = 18290, spellID = 22793, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal Summit", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4, note = "+3% Ranged Hit BiS Hunter scope" },
    { name = "Schematic: Core Marksman Rifle", prof = "Engineering", reqSkill = 300, itemID = 18292, spellID = 22795, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal Summit", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4, note = "Epic Core Marksman Rifle schematic" },
    { name = "Schematic: Force Reactive Disk", prof = "Engineering", reqSkill = 300, itemID = 18291, spellID = 22797, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Onyxia's Lair, Barrow Deeps, Hyjal Summit", npc = "Lvl 60 Raid Bosses — Onyxia / Barrow Deeps / Hyjal", zone = "Dustwallow Marsh", x = 52.6, y = 76.4, note = "AoE threat Force Reactive Disk tank shield" },
    { name = "Schematic: Hyper Deluxe Sniper Rifle Mk XVII", prof = "Engineering", reqSkill = 300, itemID = 279322, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Engineering Rifle Schematic" },

    -- First Aid (10 verified WoW: Forever 1.60.1 non-vendor drops — strict nil on unverified spellIDs)
    { name = "Manual: Strong Anti-Venom", prof = "First Aid", reqSkill = 130, itemID = 6454, spellID = 7935, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 25-40", farmingZones = "Hillsbrad, STV, Arathi Highlands, Desolace / Chests", npc = "Lvl 25-40 Mobs — Hillsbrad, STV, Arathi / Chests", zone = "Hillsbrad Foothills", x = 50.0, y = 50.0, isBook = true, note = "World Drop First Aid Manual (Strong Anti-Venom)" },
    { name = "Manual: Clever Poultice", prof = "First Aid", reqSkill = 140, itemID = 255724, spellID = 1259343, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 24-30", farmingZones = "Duskwood (Defias Enchanter)", npc = "Defias Enchanter — Duskwood", zone = "Duskwood", x = 50.0, y = 50.0, isBook = true, note = "WoW: Forever First Aid drop" },
    { name = "Blueprint: Toxin Study", prof = "First Aid", reqSkill = 140, itemID = 273105, spellID = 1262996, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 20-26 Dungeon", farmingZones = "Shadowfang Keep (Commander Springvale)", npc = "Commander Springvale (Shadowfang Keep)", zone = "Silverpine Forest", x = 44.8, y = 67.8, isBook = true, note = "WoW: Forever First Aid dungeon blueprint" },
    { name = "Manual: Greater Healing Potion", prof = "First Aid", reqSkill = 155, itemID = 255723, spellID = nil, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 32-38", farmingZones = "Arathi Highlands (Syndicate Mercenary)", npc = "Syndicate Mercenary — Arathi Highlands", zone = "Arathi Highlands", x = 50.0, y = 50.0, isBook = true, note = "WoW: Forever First Aid drop" },
    { name = "Manual: Leather Tourniquet", prof = "First Aid", reqSkill = 200, itemID = 255726, spellID = nil, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-44", farmingZones = "Badlands (Shadowforge Tunneler)", npc = "Shadowforge Tunneler — Badlands", zone = "Badlands", x = 50.0, y = 50.0, isBook = true, note = "WoW: Forever First Aid drop" },
    { name = "Manual: Superior Poultice", prof = "First Aid", reqSkill = 210, itemID = 255727, spellID = 1259344, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 34-40", farmingZones = "Alterac Mountains (Syndicate Sentry)", npc = "Syndicate Sentry — Alterac Mountains", zone = "Alterac Mountains", x = 50.0, y = 50.0, isBook = true, note = "WoW: Forever First Aid drop" },
    { name = "Manual: Superior Healing Potion", prof = "First Aid", reqSkill = 215, itemID = 255725, spellID = nil, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 42-48", farmingZones = "Feralas (Gordunni Shaman)", npc = "Gordunni Shaman — Feralas", zone = "Feralas", x = 50.0, y = 50.0, isBook = true, note = "WoW: Forever First Aid drop" },
    { name = "Manual: Potent Anti-Venom", prof = "First Aid", reqSkill = 215, itemID = 255728, spellID = 1259341, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-44", farmingZones = "Swamp of Sorrows (Lost One Muckdweller)", npc = "Lost One Muckdweller — Swamp of Sorrows", zone = "Swamp of Sorrows", x = 50.0, y = 50.0, isBook = true, note = "WoW: Forever First Aid drop" },
    { name = "Manual: Surgical Tourniquet", prof = "First Aid", reqSkill = 265, itemID = 255730, spellID = 1259349, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 36-42 Dungeon", farmingZones = "Scarlet Monastery: Armory (Scarlet Trainee)", npc = "Scarlet Trainee (Scarlet Monastery: Armory)", zone = "Tirisfal Glades", x = 85.3, y = 32.2, isBook = true, note = "WoW: Forever First Aid dungeon drop" },
    { name = "Blueprint: Plague Doctor's Laboratory", prof = "First Aid", reqSkill = 300, itemID = 273118, spellID = 1263001, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 58-60 Dungeon", farmingZones = "Scholomance (Doctor Theolen Krastinov)", npc = "Doctor Theolen Krastinov (Scholomance)", zone = "Western Plaguelands", x = 69.2, y = 73.0, isBook = true, note = "WoW: Forever First Aid dungeon blueprint" },

    -- Leatherworking (26 verified WoW: Forever 1.60.1 non-vendor drops)
    { name = "Pattern: Deviate Scale Cloak", prof = "Leatherworking", reqSkill = 65, itemID = 6474, spellID = 7953, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 15-24 Dungeon", farmingZones = "Wailing Caverns (Deviate Mobs)", npc = "Deviate Mobs (Wailing Caverns)", zone = "The Barrens", x = 46.5, y = 36.2, note = "Deviate Scale Cloak dungeon drop" },
    { name = "Pattern: Fine Leather Boots", prof = "Leatherworking", reqSkill = 65, itemID = 2406, spellID = 2158, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 10-20", farmingZones = "Elwynn, Westfall, Barrens, Silverpine", npc = "Lvl 10-20 Mobs — Westfall, Barrens, Silverpine", zone = "The Barrens", x = 48.0, y = 46.0, note = "Early Fine Leather Boots world drop" },
    { name = "Pattern: Black Whelp Cloak", prof = "Leatherworking", reqSkill = 75, itemID = 7289, spellID = 9070, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 16-26", farmingZones = "Redridge Mountains, Wetlands (Black Whelps)", npc = "Black Whelps — Redridge Mountains, Wetlands", zone = "Redridge Mountains", x = 60.0, y = 50.0, note = "Black Whelp Cloak world drop" },
    { name = "Pattern: Dark Leather Tunic", prof = "Leatherworking", reqSkill = 75, itemID = 2409, spellID = 2169, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 14-24", farmingZones = "Westfall, Barrens, Redridge, Silverpine", npc = "Lvl 14-24 Mobs — Westfall, Barrens, Redridge", zone = "Redridge Mountains", x = 50.0, y = 48.0, note = "Early Dark Leather Tunic world drop" },
    { name = "Pattern: Deviate Scale Gloves", prof = "Leatherworking", reqSkill = 80, itemID = 6475, spellID = 7954, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 15-24 Dungeon", farmingZones = "Wailing Caverns (Deviate Mobs)", npc = "Deviate Mobs (Wailing Caverns)", zone = "The Barrens", x = 46.5, y = 36.2, note = "Deviate Scale Gloves dungeon drop" },
    { name = "Pattern: Deviate Scale Belt", prof = "Leatherworking", reqSkill = 90, itemID = 6476, spellID = 7955, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 15-24 Dungeon", farmingZones = "Wailing Caverns (Deviate Mobs)", npc = "Deviate Mobs (Wailing Caverns)", zone = "The Barrens", x = 46.5, y = 36.2, note = "Deviate Scale Belt dungeon drop" },
    { name = "Pattern: Red Whelp Gloves", prof = "Leatherworking", reqSkill = 95, itemID = 7290, spellID = 9072, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 20-30", farmingZones = "Wetlands (Crimson / Red Whelps)", npc = "Red Whelps — Wetlands", zone = "Wetlands", x = 66.0, y = 46.0, note = "Red Whelp Gloves world drop" },
    { name = "Pattern: Herbalist's Gloves", prof = "Leatherworking", reqSkill = 110, itemID = 7361, spellID = 9146, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 20-32", farmingZones = "Hillsbrad, Wetlands, Ashenvale, Duskwood", npc = "Lvl 20-32 Mobs — Hillsbrad, Wetlands, Duskwood", zone = "Hillsbrad Foothills", x = 50.0, y = 48.0, note = "+5 Herbalism leather gloves" },
    { name = "Pattern: Guardian Belt", prof = "Leatherworking", reqSkill = 145, itemID = 4298, spellID = 3775, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 28-40", farmingZones = "STV, Desolace, Arathi Highlands, Badlands", npc = "Lvl 28-40 Mobs — STV, Desolace, Arathi Highlands", zone = "Stranglethorn Vale", x = 40.0, y = 46.0, note = "Guardian Belt world drop" },
    { name = "Pattern: Green Whelp Armor", prof = "Leatherworking", reqSkill = 150, itemID = 7450, spellID = 9197, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 30-42", farmingZones = "Swamp of Sorrows (Green Whelps)", npc = "Dreaming / Green Whelps — Swamp of Sorrows", zone = "Swamp of Sorrows", x = 44.0, y = 48.0, note = "Green Whelp Armor sleep-proc chest" },
    { name = "Pattern: Comfortable Leather Hat", prof = "Leatherworking", reqSkill = 175, itemID = 8384, spellID = 10490, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 35-46", farmingZones = "STV, Tanaris, Feralas, Hinterlands", npc = "Lvl 35-46 Mobs — STV, Tanaris, Feralas", zone = "Feralas", x = 52.0, y = 48.0, note = "Comfortable Leather Hat world drop" },
    { name = "Pattern: Swift Boots", prof = "Leatherworking", reqSkill = 175, itemID = 7453, spellID = 9208, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 35-46", farmingZones = "STV, Tanaris, Feralas, Badlands / Chests", npc = "Lvl 35-46 Mobs — STV, Tanaris, Feralas / Chests", zone = "Tanaris", x = 50.0, y = 50.0, note = "On-use sprint speed Swift Boots" },
    { name = "Pattern: Big Voodoo Robe", prof = "Leatherworking", reqSkill = 190, itemID = 8386, spellID = 10520, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 38-48", farmingZones = "Tanaris, Feralas, Hinterlands, Zul'Farrak", npc = "Lvl 38-48 Mobs — Tanaris, Hinterlands, ZF", zone = "The Hinterlands", x = 54.0, y = 50.0, note = "Big Voodoo Robe world drop" },
    { name = "Pattern: Big Voodoo Mask", prof = "Leatherworking", reqSkill = 195, itemID = 8387, spellID = 10531, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 40-50", farmingZones = "Tanaris, Feralas, Hinterlands, Zul'Farrak", npc = "Lvl 40-50 Mobs — Tanaris, Hinterlands, ZF", zone = "The Hinterlands", x = 56.0, y = 52.0, note = "Big Voodoo Mask world drop" },
    { name = "Pattern: Green Dragonscale Breastplate", prof = "Leatherworking", reqSkill = 235, itemID = 15726, spellID = 19050, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 48-56", farmingZones = "Sunken Temple, Swamp of Sorrows, Felwood", npc = "Murk Worm / Green Dragonkin — Sunken Temple", zone = "Swamp of Sorrows", x = 69.0, y = 54.0, note = "Green Dragonscale Breastplate" },
    { name = "Pattern: Stormshroud Pants", prof = "Leatherworking", reqSkill = 250, itemID = 15741, spellID = 19067, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 52-58", farmingZones = "Silithus, Azshara (Air Elementals)", npc = "Dust Stormer — Silithus / Azshara", zone = "Silithus", x = 42.0, y = 40.0, note = "Stormshroud Pants melee set pattern" },
    { name = "Pattern: Stormshroud Armor", prof = "Leatherworking", reqSkill = 260, itemID = 15753, spellID = 19079, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 54-60", farmingZones = "Azshara (Arkkoran Oracles)", npc = "Arkkoran Oracle — Azshara", zone = "Azshara", x = 74.0, y = 44.0, note = "Stormshroud Armor melee set pattern" },
    { name = "Pattern: Black Dragonscale Breastplate", prof = "Leatherworking", reqSkill = 265, itemID = 15759, spellID = 19085, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 55-60 Dungeon", farmingZones = "Blackrock Depths (Anvilrage Medic)", npc = "Anvilrage Medic (BRD)", zone = "Burning Steppes", x = 35.0, y = 84.0, note = "Black Dragonscale Breastplate pattern" },
    { name = "Pattern: Black Dragonscale Shoulders", prof = "Leatherworking", reqSkill = 270, itemID = 15770, spellID = 19094, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 55-60 Dungeon", farmingZones = "Blackrock Depths (Anvilrage Marshal)", npc = "Anvilrage Marshal (BRD)", zone = "Burning Steppes", x = 35.0, y = 84.0, note = "Black Dragonscale Shoulders pattern" },
    { name = "Pattern: Stormshroud Shoulders", prof = "Leatherworking", reqSkill = 270, itemID = 15764, spellID = 19090, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 55-60", farmingZones = "Azshara (Son of Arkkoroc)", npc = "Son of Arkkoroc — Azshara", zone = "Azshara", x = 60.0, y = 50.0, note = "Stormshroud Shoulders melee set pattern" },
    { name = "Pattern: Black Dragonscale Leggings", prof = "Leatherworking", reqSkill = 290, itemID = 15781, spellID = 19107, bop = false, sourceType = "World Drop", dropSourceType = "dungeon_drop", levelRange = "Lvl 56-60 Dungeon", farmingZones = "Blackrock Depths (Anvilrage Captain)", npc = "Anvilrage Captain (BRD)", zone = "Burning Steppes", x = 35.0, y = 84.0, note = "Black Dragonscale Leggings pattern" },
    { name = "Pattern: Helm of the Great Chief", prof = "Leatherworking", reqSkill = 290, itemID = 12716, spellID = 16728, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 56-60", farmingZones = "EPL, Winterspring, Silithus, Endgame Dungeons", npc = "Lvl 56-60 Mobs — EPL, Winterspring, Silithus", zone = "Winterspring", x = 56.0, y = 48.0, note = "Helm of the Great Chief mail pattern" },
    { name = "Pattern: Invulnerable Mail", prof = "Leatherworking", reqSkill = 295, itemID = 12728, spellID = 16746, bop = false, sourceType = "World Drop", dropSourceType = "world_drop", levelRange = "Lvl 58-60", farmingZones = "EPL, Silithus, Winterspring, Raid Trash", npc = "Lvl 58-60 Elites & World Drop — Silithus, EPL", zone = "Silithus", x = 50.0, y = 50.0, note = "Invulnerable Mail epic pattern" },
    { name = "Pattern: Chromatic Cloak", prof = "Leatherworking", reqSkill = 300, itemID = 18517, spellID = 22926, bop = false, sourceType = "World Drop", dropSourceType = "chest_lockbox", levelRange = "Lvl 58-60 Cache", farmingZones = "Dire Maul North (Knot Thimblejack's Cache)", npc = "Knot Thimblejack's Cache (DMN)", zone = "Feralas", x = 60.2, y = 34.8, note = "Chromatic Cloak all-resist epic pattern" },
    { name = "Pattern: Hide of the Wild", prof = "Leatherworking", reqSkill = 300, itemID = 18518, spellID = 22927, bop = false, sourceType = "World Drop", dropSourceType = "chest_lockbox", levelRange = "Lvl 58-60 Cache", farmingZones = "Dire Maul North (Knot Thimblejack's Cache)", npc = "Knot Thimblejack's Cache (DMN)", zone = "Feralas", x = 60.2, y = 34.8, note = "BiS Healer +42 Healing Hide of the Wild cloak" },
    { name = "Pattern: Shifting Cloak", prof = "Leatherworking", reqSkill = 300, itemID = 18519, spellID = 22928, bop = false, sourceType = "World Drop", dropSourceType = "chest_lockbox", levelRange = "Lvl 58-60 Cache", farmingZones = "Dire Maul North (Knot Thimblejack's Cache)", npc = "Knot Thimblejack's Cache (DMN)", zone = "Feralas", x = 60.2, y = 34.8, note = "BiS Agi/Dodge Shifting Cloak pattern" },
    { name = "Pattern: Elderwild Waistcord", prof = "Leatherworking", reqSkill = 300, itemID = 279301, spellID = nil, bop = true, sourceType = "World Drop", dropSourceType = "raid_drop", levelRange = "Lvl 60 Raid", farmingZones = "Barrow Deeps (10m), Hyjal Summit (20m)", npc = "Phase 1 Raid Drops — Barrow Deeps / Hyjal Summit", zone = "Mount Hyjal", x = 71.0, y = 51.2, note = "WoW: Forever Phase 1 Raid Leatherworking Pattern" },
}
PM.WORLD_DROP_RECIPES = NS.WORLD_DROP_RECIPES

-- ============================================================
-- WOW: FOREVER 1.60.1 CAMP FEATURES & DUNGEON BLUEPRINTS (41 Verified Entries)
-- 100% H/A/N Parity | Strict nil coords for custom Forever dungeons until live /way sighted
-- ============================================================
PM.CAMP_RECIPES = {
    -- A. Tier 1 Trainer / Starter Camp Features (13 entries across all 12 professions + 2 passive camp actions)
    { name = "Basic Campfire", prof = "Cooking", tier = 1, reqSkill = 1, spellID = 1229737, outputItemID = 279981, unlockSource = "trainer", faction = "Neutral", npc = "Cooking Trainer / The Great Outdoors", zone = "Major Cities", x = nil, y = nil, note = "Starter Campfire (3 camp feature slots)" },
    { name = "Mana Well", prof = "Alchemy", tier = 1, reqSkill = 20, spellID = 1230564, outputItemID = 279956, unlockSource = "trainer", faction = "Neutral", npc = "Alchemy Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Mana regen camp buff" },
    { name = "Sharpening Wheel", prof = "Blacksmithing", tier = 1, reqSkill = 20, spellID = 1230171, outputItemID = 279944, unlockSource = "trainer", faction = "Neutral", npc = "Blacksmithing Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Melee AP camp buff" },
    { name = "Enchanted Lute", prof = "Enchanting", tier = 1, reqSkill = 20, spellID = 1230643, outputItemID = 279976, unlockSource = "trainer", faction = "Neutral", npc = "Enchanting Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Camp utility/buff" },
    { name = "Reagent Bot", prof = "Engineering", tier = 1, reqSkill = 20, spellID = 1230656, outputItemID = 279950, unlockSource = "trainer", faction = "Neutral", npc = "Engineering Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Field reagent vendor" },
    { name = "First Aid Kit", prof = "First Aid", tier = 1, reqSkill = 20, spellID = 1230117, outputItemID = 279968, unlockSource = "trainer", faction = "Neutral", npc = "First Aid Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Stamina camp buff (conflicts w/ Fortitude)" },
    { name = "Fish Bowl", prof = "Fishing", tier = 1, reqSkill = 20, spellID = 1229745, outputItemID = 279967, unlockSource = "trainer", faction = "Neutral", npc = "Fishing Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — +8% all stats (conflicts w/ BoK)" },
    { name = "Incense Candle", prof = "Herbalism", tier = 1, reqSkill = 20, spellID = 1229705, outputItemID = 279962, unlockSource = "trainer", faction = "Neutral", npc = "Herbalism Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Intellect buff (conflicts w/ AI)" },
    { name = "Gardening", prof = "Herbalism", tier = 1, reqSkill = 20, spellID = 1278062, outputItemID = nil, unlockSource = "trainer", faction = "Neutral", npc = "Herbalism Trainer", zone = "Major Cities", x = nil, y = nil, note = "Camp Passive Action — Herbalism camp gardening" },
    { name = "Camp Tent", prof = "Leatherworking", tier = 1, reqSkill = 20, spellID = 1229432, outputItemID = 279978, unlockSource = "trainer", faction = "Neutral", npc = "Leatherworking Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Open-world Rested XP" },
    { name = "Lodestone", prof = "Mining", tier = 1, reqSkill = 20, spellID = 1230161, outputItemID = 279960, unlockSource = "trainer", faction = "Neutral", npc = "Mining Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Camp stat/utility" },
    { name = "Camp Chair", prof = "Skinning", tier = 1, reqSkill = 20, spellID = 1229517, outputItemID = 279979, unlockSource = "trainer", faction = "Neutral", npc = "Skinning Trainer", zone = "Major Cities", x = nil, y = nil, note = "T1 Camp Feature — Crit camp buff (conflicts w/ Moonkin Aura)" },
    { name = "Tanning", prof = "Skinning", tier = 1, reqSkill = 20, spellID = 1278068, outputItemID = nil, unlockSource = "trainer", faction = "Neutral", npc = "Skinning Trainer", zone = "Major Cities", x = nil, y = nil, note = "Camp Passive Action — Skinning camp tanning" },
    { name = "Faction Banner (Alliance)", prof = "Tailoring", tier = 1, reqSkill = 20, spellID = 1229504, outputItemID = 279972, unlockSource = "trainer", faction = "Alliance", npc = "Tailoring Trainer", zone = "Stormwind City", x = nil, y = nil, note = "T1 Camp Feature — Alliance Spirit buff" },
    { name = "Faction Banner (Horde)", prof = "Tailoring", tier = 1, reqSkill = 20, spellID = 1263425, outputItemID = 279973, unlockSource = "trainer", faction = "Horde", npc = "Tailoring Trainer", zone = "Orgrimmar", x = nil, y = nil, note = "T1 Camp Feature — Horde Spirit buff" },

    -- B. Tier 2 & Campfire Upgrade Dungeon Blueprints (14 entries, Skill 90-200, BoE / AH-Tradeable)
    { name = "Blueprint: Journeyman Campfire", prof = "Cooking", tier = 2, reqSkill = 90, itemID = 273087, spellID = 1283400, outputItemID = 279961, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Early Dungeons (Deadmines / Wailing Caverns)", dungeon = "The Deadmines / Wailing Caverns", zone = "Westfall", x = 42.6, y = 71.8, note = "T2 Campfire Upgrade — 5 camp feature slots (BoE)" },
    { name = "Blueprint: Cookie's Feast", prof = "Cooking", tier = 2, reqSkill = 140, itemID = 273102, spellID = 1262978, outputItemID = 279957, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Cookie (The Deadmines)", dungeon = "The Deadmines", zone = "Westfall", x = 42.6, y = 71.8, note = "T2 Camp Feature — The Deadmines (BoE)" },
    { name = "Blueprint: Anvil", prof = "Blacksmithing", tier = 2, reqSkill = 140, itemID = 273086, spellID = 1263041, outputItemID = 279988, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Gilnid (The Deadmines)", dungeon = "The Deadmines", zone = "Westfall", x = 42.6, y = 71.8, note = "T2 Camp Feature — Portable Anvil (The Deadmines, BoE)" },
    { name = "Blueprint: Repair Bot", prof = "Engineering", tier = 2, reqSkill = 140, itemID = 273092, spellID = 1263034, outputItemID = 279949, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Sneed (The Deadmines)", dungeon = "The Deadmines", zone = "Westfall", x = 42.6, y = 71.8, note = "T2 Camp Feature — Field Repair Bot (The Deadmines, BoE)" },
    { name = "Blueprint: Tanning Rack", prof = "Leatherworking", tier = 2, reqSkill = 125, itemID = 273096, spellID = 1263031, outputItemID = 279941, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Razorclaw the Butcher (Shadowfang Keep)", dungeon = "Shadowfang Keep", zone = "Silverpine Forest", x = 44.8, y = 67.8, note = "T2 Camp Feature — Shadowfang Keep (BoE)" },
    { name = "Blueprint: Toxin Study", prof = "First Aid", tier = 2, reqSkill = 140, itemID = 273105, spellID = 1262996, outputItemID = 279940, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Commander Springvale (Shadowfang Keep)", dungeon = "Shadowfang Keep", zone = "Silverpine Forest", x = 44.8, y = 67.8, note = "T2 Camp Feature — Shadowfang Keep (BoE)" },
    { name = "Blueprint: Field Guide", prof = "Skinning", tier = 2, reqSkill = 140, itemID = 273098, spellID = 1262985, outputItemID = 279969, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Lady Anacondra (Wailing Caverns)", dungeon = "Wailing Caverns", zone = "The Barrens", x = 46.5, y = 36.2, note = "T2 Camp Feature — Wailing Caverns (BoE)" },
    { name = "Blueprint: Fishing Rack", prof = "Fishing", tier = 2, reqSkill = 140, itemID = 273141, spellID = 1262990, outputItemID = 279965, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Gelihast (Blackfathom Deeps)", dungeon = "Blackfathom Deeps", zone = "Ashenvale", x = 14.5, y = 14.2, note = "T2 Camp Feature — Blackfathom Deeps (BoE)" },
    { name = "Blueprint: Fermenter", prof = "Alchemy", tier = 2, reqSkill = 140, itemID = 273085, spellID = 1263005, outputItemID = 279970, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Rath'mael (Ruins of Lordaeron)", dungeon = "Ruins of Lordaeron", zone = "Tirisfal Glades", x = nil, y = nil, note = "T2 Camp Feature — Ruins of Lordaeron (Forever Dungeon, BoE)" },
    { name = "Blueprint: Arcane Salvager", prof = "Enchanting", tier = 2, reqSkill = 140, itemID = 273103, spellID = 1263056, outputItemID = 279985, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Charlga Razorflank (RFK) / Rath'mael (Ruins of Lordaeron)", dungeon = "Razorfen Kraul", zone = "The Barrens", x = 42.0, y = 90.0, note = "T2 Camp Feature — RFK & Ruins of Lordaeron (BoE)" },
    { name = "Blueprint: Rock Garden", prof = "Mining", tier = 2, reqSkill = 140, itemID = 273097, spellID = 1262975, outputItemID = 279948, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Relic Guardian (Excavation Site: Wetlands)", dungeon = "Excavation Site: Wetlands", zone = "Wetlands", x = nil, y = nil, note = "T2 Camp Feature — Excavation Site: Wetlands (Forever Dungeon, BoE)" },
    { name = "Blueprint: Greenhouse", prof = "Herbalism", tier = 2, reqSkill = 140, itemID = 273106, spellID = 1262980, outputItemID = 279964, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Shadetooth (Excavation Site: Wetlands)", dungeon = "Excavation Site: Wetlands", zone = "Wetlands", x = nil, y = nil, note = "T2 Camp Feature — Excavation Site: Wetlands (Forever Dungeon, BoE)" },
    { name = "Blueprint: Spinning Wheel", prof = "Tailoring", tier = 2, reqSkill = 140, itemID = 273099, spellID = 1263032, outputItemID = 279943, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Unstable Sentinel (City of Dalaran)", dungeon = "City of Dalaran", zone = "Alterac Mountains", x = nil, y = nil, note = "T2 Camp Feature — City of Dalaran (Forever Dungeon, BoE)" },
    { name = "Blueprint: Expert Campfire", prof = "Cooking", tier = 2, reqSkill = 200, itemID = 273101, spellID = 1291341, outputItemID = 279974, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Lvl 50-60 Dungeon Bosses", dungeon = "Endgame Dungeons (Lvl 50-60)", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "T2/T3 Campfire Upgrade — 10 camp feature slots (BoE)" },

    -- C. Tier 3 Endgame Workstation Dungeon Blueprints (12 entries, Skill 300, BoE / AH-Tradeable)
    { name = "Blueprint: Alchemy Laboratory", prof = "Alchemy", tier = 3, reqSkill = 300, itemID = 273112, spellID = 1263078, outputItemID = 279990, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Ras Frostwhisper (Scholomance)", dungeon = "Scholomance", zone = "Western Plaguelands", x = 69.2, y = 73.0, note = "T3 Endgame Workstation — Scholomance (BoE)" },
    { name = "Blueprint: Master Forge", prof = "Blacksmithing", tier = 3, reqSkill = 300, itemID = 273113, spellID = 1263073, outputItemID = 279955, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Golem Lord Argelmach (Blackrock Depths)", dungeon = "Blackrock Depths", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "T3 Endgame Workstation — Blackrock Depths (BoE)" },
    { name = "Blueprint: Iron Oven", prof = "Cooking", tier = 3, reqSkill = 300, itemID = 273115, spellID = 1263067, outputItemID = 279982, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Quartermaster Zigris (LBRS)", dungeon = "Lower Blackrock Spire", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "T3 Endgame Workstation — LBRS (BoE)" },
    { name = "Blueprint: Arcane Forge", prof = "Enchanting", tier = 3, reqSkill = 300, itemID = 273116, spellID = 1263082, outputItemID = 279987, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Nanaya (The Shaper's Terrace)", dungeon = "The Shaper's Terrace", zone = "Un'Goro Crater", x = nil, y = nil, note = "T3 Endgame Workstation — The Shaper's Terrace (Forever Dungeon, BoE)" },
    { name = "Blueprint: Anarchist's Workbench", prof = "Engineering", tier = 3, reqSkill = 300, itemID = 273117, spellID = 1263083, outputItemID = 279989, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Ezra Grimm (Stratholme Living)", dungeon = "Stratholme (Living)", zone = "Eastern Plaguelands", x = 31.2, y = 13.0, note = "T3 Endgame Workstation — Stratholme Living (BoE)" },
    { name = "Blueprint: Plague Doctor's Laboratory", prof = "First Aid", tier = 3, reqSkill = 300, itemID = 273118, spellID = 1263001, outputItemID = 279951, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Doctor Theolen Krastinov (Scholomance)", dungeon = "Scholomance", zone = "Western Plaguelands", x = 69.2, y = 73.0, note = "T3 Endgame Workstation — Scholomance (BoE)" },
    { name = "Blueprint: Fishing Hut", prof = "Fishing", tier = 3, reqSkill = 300, itemID = 273119, spellID = 1262998, outputItemID = 279966, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Jammal'an the Prophet (Sunken Temple)", dungeon = "Sunken Temple", zone = "Swamp of Sorrows", x = 69.0, y = 54.0, note = "T3 Endgame Workstation — Sunken Temple (BoE)" },
    { name = "Blueprint: Seed Hybridizer", prof = "Herbalism", tier = 3, reqSkill = 300, itemID = 273120, spellID = 1263070, outputItemID = 279947, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Tendris Warpwood (Dire Maul West)", dungeon = "Dire Maul West", zone = "Feralas", x = 59.0, y = 44.0, note = "T3 Endgame Workstation — Dire Maul West (BoE)" },
    { name = "Blueprint: Sewing Machine", prof = "Leatherworking", tier = 3, reqSkill = 300, itemID = 273121, spellID = 1263079, outputItemID = 279945, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Vectus (Scholomance)", dungeon = "Scholomance", zone = "Western Plaguelands", x = 69.2, y = 73.0, note = "T3 Endgame Workstation — Scholomance (BoE)" },
    { name = "Blueprint: Molten Foundry", prof = "Mining", tier = 3, reqSkill = 300, itemID = 273122, spellID = 1263071, outputItemID = 279952, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Ambassador Flamelash (Blackrock Depths)", dungeon = "Blackrock Depths", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "T3 Endgame Workstation — Blackrock Depths (BoE)" },
    { name = "Blueprint: Trapper's Workbench", prof = "Skinning", tier = 3, reqSkill = 300, itemID = 273109, spellID = 1262982, outputItemID = 279938, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "The Beast (UBRS)", dungeon = "Upper Blackrock Spire", zone = "Burning Steppes", x = 29.4, y = 38.2, note = "T3 Endgame Workstation — UBRS (BoE)" },
    { name = "Blueprint: Loom", prof = "Tailoring", tier = 3, reqSkill = 300, itemID = 273124, spellID = 1263080, outputItemID = 279959, bop = false, unlockSource = "dungeon_drop", faction = "Neutral", npc = "Baroness Anastari (Stratholme Undead)", dungeon = "Stratholme (Undead)", zone = "Eastern Plaguelands", x = 48.0, y = 22.0, note = "T3 Endgame Workstation — Stratholme Undead (BoE)" },
}

-- ============================================================
-- HELPERS: TRAINER BINDING, RECIPE STATUS & 4-SOURCE AGGREGATION
-- ============================================================

local function GetBestTrainerForProfession(profName, tier, faction)
    local WT = NS and NS.WaveTracker
    local catalog = (WT and type(WT.TRAINER_PINS) == "table") and (WT.TRAINER_PINS[faction] or WT.TRAINER_PINS.Horde) or nil
    local entries = catalog and catalog[profName] or nil
    if type(entries) ~= "table" or #entries == 0 then
        return { npc = tostring(profName) .. " Trainer", zone = (faction == "Alliance") and "Stormwind City" or "Orgrimmar", x = nil, y = nil }
    end
    local wantTier = string.lower(tostring(tier or ""))
    -- First Aid, Cooking, and Fishing Expert tiers in WT.TRAINER_PINS point to Book Vendors
    -- (Balai Lok'Wein / Deneb Walker / Wulan / Shandrina / Old Man Heming); trainer-taught Expert-skill
    -- spells (e.g. Silk Bandage, Spider Sausage) are taught by capital trainers, not book vendors.
    if (profName == "First Aid" or profName == "Cooking" or profName == "Fishing") and wantTier == "expert" then
        wantTier = "journeyman"
    end
    if wantTier ~= "" then
        for _, e in ipairs(entries) do
            if type(e) == "table" and string.find(string.lower(tostring(e.tier or "")), wantTier, 1, true) then
                return e
            end
        end
    end
    return entries[1]
end

local function GetCharacterAllProfessionsSafe(charInfo, charName)
    if NS and NS.VendorRecipeAlert and type(NS.VendorRecipeAlert.GetCharacterLearnedProfessions) == "function" then
        local okL, learned = pcall(NS.VendorRecipeAlert.GetCharacterLearnedProfessions, charInfo, charName)
        if okL and type(learned) == "table" then
            return learned
        end
    end
    local profs = {}
    local isSelf = (C and type(C.IsCurrentPlayer) == "function" and C.IsCurrentPlayer(charName)) or false
    if isSelf then
        local liveLoaded = false
        if type(C.GetPlayerProfessions) == "function" then
            local okP, liveP = pcall(C.GetPlayerProfessions)
            if okP and type(liveP) == "table" then
                if next(liveP) ~= nil then liveLoaded = true end
                for p, r in pairs(liveP) do
                    local rk = tonumber(r) or 0
                    local canon = (rk >= 1) and NormalizeProf(p) or nil
                    if canon then profs[canon] = math.max(rk, profs[canon] or 0) end
                end
            end
        end
        if type(C.GetPlayerSubProfessions) == "function" then
            local okS, liveS = pcall(C.GetPlayerSubProfessions)
            if okS and type(liveS) == "table" then
                if next(liveS) ~= nil then liveLoaded = true end
                for p, r in pairs(liveS) do
                    local rk = tonumber(r) or 0
                    local canon = (rk >= 1) and NormalizeProf(p) or nil
                    if canon then profs[canon] = math.max(rk, profs[canon] or 0) end
                end
            end
        end
        if liveLoaded or (type(GetNumSkillLines) == "function" and (tonumber(select(2, pcall(GetNumSkillLines))) or 0) > 0) then
            return profs
        end
    end
    if type(charInfo) == "table" and type(charInfo.professions) == "table" then
        for p, r in pairs(charInfo.professions) do
            local rk = tonumber(r) or 0
            local canon = (rk >= 1) and NormalizeProf(p) or nil
            if canon then profs[canon] = math.max(rk, profs[canon] or 0) end
        end
    end
    if type(charInfo) == "table" and type(charInfo.subProfessions) == "table" then
        for p, r in pairs(charInfo.subProfessions) do
            local rk = tonumber(r) or 0
            local canon = (rk >= 1) and NormalizeProf(p) or nil
            if canon then profs[canon] = math.max(rk, profs[canon] or 0) end
        end
    end
    return profs
end

-- ERR-105: Shared authoritative profession-ownership gate across VendorRecipeAlert & ProfessionMatrices.
-- Returns: hasProf (true | false | nil), skillRank (number), isAuthoritative (boolean)
function PM:CharHasProfession(charName, profName, charInfoOpt)
    local VRA = NS and NS.VendorRecipeAlert
    if VRA and type(VRA.CharHasProfession) == "function" then
        local okH, hasP, rk, isAuth = pcall(VRA.CharHasProfession, VRA, charName, profName, charInfoOpt)
        if okH then
            return hasP, tonumber(rk) or 0, isAuth == true
        end
    end
    local canon = NormalizeProf(profName) or (type(profName) == "string" and profName ~= "" and profName or nil)
    if not canon then return nil, 0, false end
    local profs = GetCharacterAllProfessionsSafe(charInfoOpt, charName)
    local rk = tonumber(profs[canon]) or 0
    if rk >= 1 then
        return true, rk, true
    end
    local isSelf = (C and type(C.IsCurrentPlayer) == "function" and C.IsCurrentPlayer(charName)) or false
    if isSelf or type(charInfoOpt) == "table" then
        return false, 0, true
    end
    return false, 0, false
end

local EXCLUSIVE_SPEC_PEERS = {
    [9787]  = { 9788 },         -- Weaponsmithing vs Armorsmithing
    [9788]  = { 9787 },
    [20219] = { 20222 },        -- Gnomish vs Goblin Engineering
    [20222] = { 20219 },
    [10656] = { 10658, 10660 }, -- Dragonscale vs Elemental vs Tribal LW
    [10658] = { 10656, 10660 },
    [10660] = { 10656, 10658 },
}

local function IsLiveSpellKnownDirect(spellID)
    local sid = tonumber(spellID)
    if not sid or sid <= 0 then return false end
    if type(IsPlayerSpell) == "function" then
        local okP, kn = pcall(IsPlayerSpell, sid)
        if okP and kn == true then return true end
    end
    if type(IsSpellKnown) == "function" then
        local okS, kn = pcall(IsSpellKnown, sid)
        if okS and kn == true then return true end
    end
    if C_SpellBook and type(C_SpellBook.IsSpellKnown) == "function" then
        local okSB, kn = pcall(C_SpellBook.IsSpellKnown, sid)
        if okSB and kn == true then return true end
    end
    return false
end

local function HasConflictingSpecializationSpell(spellID)
    local peers = spellID and EXCLUSIVE_SPEC_PEERS[tonumber(spellID)] or nil
    if type(peers) ~= "table" then return false end
    for _, peerID in ipairs(peers) do
        if IsLiveSpellKnownDirect(peerID) then
            return true
        end
    end
    return false
end

local function IsAnyQuestCompletedForRecipe(rec)
    if type(rec) ~= "table" then return false end
    local checkFn = nil
    if NS and NS.WaveTracker and type(NS.WaveTracker.IsQuestCompleted) == "function" then
        checkFn = function(qid)
            local okQ, done = pcall(NS.WaveTracker.IsQuestCompleted, NS.WaveTracker, qid)
            return okQ and done == true
        end
    elseif C and type(C.IsQuestFlaggedCompleted) == "function" then
        checkFn = function(qid)
            local okQ, done = pcall(C.IsQuestFlaggedCompleted, qid)
            return okQ and done == true
        end
    elseif C_QuestLog and type(C_QuestLog.IsQuestFlaggedCompleted) == "function" then
        checkFn = function(qid)
            local okQ, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
            return okQ and done == true
        end
    end
    if not checkFn then return false end
    local qid = tonumber(rec.questID)
    if qid and qid > 0 and checkFn(qid) then
        return true
    end
    if type(rec.altQuestIDs) == "table" then
        for _, altQ in ipairs(rec.altQuestIDs) do
            local aq = tonumber(altQ)
            if aq and aq > 0 and checkFn(aq) then
                return true
            end
        end
    end
    return false
end

-- Determine status ("known" | "owned" | "unknown" | "unscanned") for any recipe source (ERR-105 hardened)
function PM:GetRecipeStatusForChar(charName, rec)
    if type(rec) ~= "table" then return "unscanned", nil end
    local isSelf = (C and type(C.IsCurrentPlayer) == "function") and C.IsCurrentPlayer(charName) or false
    local recProf = NormalizeProf(rec.prof) or rec.prof
    local recItemID = tonumber(rec.itemID)
    if recItemID and recItemID <= 0 then recItemID = nil end

    -- 1. Authoritative Profession Ownership Gate (ERR-105 Fix #1):
    -- If the character does NOT currently have rec.prof trained (rank <= 0), NEVER return "known"
    -- across any sourceType (vendor, trainer, quest, drop, book, rep, camp) — even if stale caches exist!
    local hasProf, mySkill, profAuth = true, 0, false
    if recProf then
        hasProf, mySkill, profAuth = PM:CharHasProfession(charName, recProf)
    end
    if hasProf == false then
        if recItemID and C and type(C.GetOwnedItemLocation) == "function" then
            local okO, _, _, locLabel = pcall(C.GetOwnedItemLocation, charName, recItemID, nil)
            if okO and locLabel then
                return "owned", locLabel
            end
        end
        return (profAuth and "unknown" or "unscanned"), "Not Trained"
    end

    -- 2. For tier-unlock books & Artisan cap quests (e.g., Expert 225 / Artisan 300), check live profession cap on self
    if isSelf and hasProf == true and tonumber(rec.unlockCap) and C and type(C.GetPlayerProfessionCaps) == "function" and recProf then
        local okCap, caps = pcall(C.GetPlayerProfessionCaps)
        if okCap and type(caps) == "table" and type(caps[recProf]) == "table" then
            local maxRk = tonumber(caps[recProf].maxRank) or 0
            local curRk = tonumber(caps[recProf].rank) or 0
            local wantCap = tonumber(rec.unlockCap)
            if maxRk >= wantCap or curRk > (wantCap - 75) then
                return "known", nil
            end
        end
    end

    -- 3. Check VRA recipe knowledge check (live spellbook + TradeSkill/Craft cache + Altoholic + DataStore + Mastercraft)
    local VRA = NS and NS.VendorRecipeAlert
    local state = "unscanned"
    if VRA and type(VRA.GetCharRecipeStatus) == "function" then
        local okS, res = pcall(VRA.GetCharRecipeStatus, VRA, charName, rec)
        if okS and type(res) == "string" then
            state = res
        end
    end
    if state == "known" then
        return "known", nil
    end

    -- 4. Check if physical recipe scroll/book/blueprint item is currently held in Bag/Bank (ERR-105: strictly recItemID ~= nil so crafted consumables/kits never collide by name!)
    if recItemID and C and type(C.GetOwnedItemLocation) == "function" then
        local okO, _, _, locLabel = pcall(C.GetOwnedItemLocation, charName, recItemID, nil)
        if okO and locLabel then
            return "owned", locLabel
        end
    end

    -- 5. Quest Turn-In Handling (ERR-105 Fix #2 — Never equate scroll/gift quest turn-in with recipe learned!):
    if isSelf and hasProf == true and (rec.sourceType == "quest" or rec.sourceType == "book") and (tonumber(rec.questID) or type(rec.altQuestIDs) == "table") then
        if IsAnyQuestCompletedForRecipe(rec) then
            if rec.randomReward == true then
                return "unknown", "Gift Quest Done (Scroll Not Learned)"
            elseif recItemID ~= nil then
                return "unknown", "Quest Done (Scroll Unlearned)"
            else
                -- Case B: Direct spell / specialization / cap quest with NO scroll item (recItemID == nil)
                local reqSk = math.max(1, tonumber(rec.reqSkill) or 1)
                if mySkill >= reqSk and not HasConflictingSpecializationSpell(rec.spellID) then
                    return "known", "Quest Completed"
                end
            end
        end
    end

    -- 6. For Trainer specialization / tier unlocks, check trained skill caps on self
    if isSelf and rec.sourceType == "trainer" and C and type(C.GetPlayerProfessionCaps) == "function" and recProf and tonumber(rec.reqSkill) then
        local okC, caps = pcall(C.GetPlayerProfessionCaps)
        if okC and type(caps) == "table" and type(caps[recProf]) == "table" then
            local rk = tonumber(caps[recProf].rank) or 0
            if state == "unscanned" and rk > 0 then
                state = "unknown"
            end
        end
    end

    -- 7. For Quest recipes on current player when quest wasn't completed and no spell was found
    if isSelf and rec.sourceType == "quest" and state == "unscanned" then
        state = "unknown"
    end

    return state, nil
end

-- Memoization caches for heavy catalog builders (invalidated only on sighting/faction/recipe/trainer updates)
PM._catalogCacheVersion = PM._catalogCacheVersion or 1
PM._tqCache = PM._tqCache or {}
PM._masterCache = PM._masterCache or {}
PM._repCache = PM._repCache or {}
PM._bookCache = PM._bookCache or {}
PM._worldDropCache = nil

function PM:InvalidateCatalogCaches()
    PM._catalogCacheVersion = (PM._catalogCacheVersion or 0) + 1
    PM._tqCache = {}
    PM._masterCache = {}
    PM._repCache = {}
    PM._bookCache = {}
    PM._worldDropCache = nil
    if C and type(C.InvalidateRecipeLookupCaches) == "function" then
        C.InvalidateRecipeLookupCaches()
    end
end

-- Build unified list of Trainer + Quest recipes for active faction
function PM:BuildTrainerQuestCatalog()
    local realm, faction = NS:GetContextKeys()
    local cacheKey = tostring(faction or "Neutral") .. "::" .. tostring(PM._catalogCacheVersion or 1)
    if type(PM._tqCache) == "table" and type(PM._tqCache[cacheKey]) == "table" then
        return PM._tqCache[cacheKey]
    end
    local list = {}
    local seen = {}

    -- A. Quest recipes filtered by faction
    if type(PM.QUEST_RECIPES) == "table" then
        for _, q in ipairs(PM.QUEST_RECIPES) do
            if type(q) == "table" and q.name then
                local f = q.faction or "Neutral"
                if f == "Neutral" or not faction or f == faction then
                    local key = "quest:" .. (NormalizeRecipeKey(q.name) or tostring(q.name)) .. ":" .. tostring(q.prof or "")
                    if not seen[key] then
                        seen[key] = true
                        table.insert(list, {
                            key = NormalizeRecipeKey(q.name) or tostring(q.name),
                            name = tostring(q.name),
                            prof = NormalizeProf(q.prof) or tostring(q.prof or "Other"),
                            reqSkill = tonumber(q.reqSkill) or 0,
                            unlockCap = tonumber(q.unlockCap),
                            itemID = tonumber(q.itemID),
                            spellID = tonumber(q.spellID),
                            questID = tonumber(q.questID),
                            altQuestIDs = q.altQuestIDs,
                            randomReward = (q.randomReward == true),
                            bop = (q.bop == true),
                            sourceType = "quest",
                            sourceLabel = "Quest",
                            npc = tostring(q.npc or "Quest Giver"),
                            questName = q.questName,
                            zone = tostring(q.zone or "Azeroth"),
                            x = tonumber(q.x),
                            y = tonumber(q.y),
                            event = q.event,
                            eventNote = q.eventNote,
                            note = q.note,
                        })
                    end
                end
            end
        end
    end

    -- B. Trainer recipes bound to active faction trainers (with trainer-specific NPC overrides, ERR-076)
    if type(PM.TRAINER_RECIPES) == "table" then
        for _, tr in ipairs(PM.TRAINER_RECIPES) do
            if type(tr) == "table" and tr.name then
                local trFac = tr.faction or "Neutral"
                if trFac == "Neutral" or trFac == faction then
                    local prof = NormalizeProf(tr.prof) or tostring(tr.prof or "Other")
                    local isExclusive = (tr.exclusiveTrainer == true) or (type(tr.npc) == "string" and tr.npc ~= "")
                    local tPin = (not isExclusive) and GetBestTrainerForProfession(prof, tr.tier, faction) or nil
                    local key = "trainer:" .. (NormalizeRecipeKey(tr.name) or tostring(tr.name)) .. ":" .. prof
                    if not seen[key] then
                        seen[key] = true
                        table.insert(list, {
                            key = NormalizeRecipeKey(tr.name) or tostring(tr.name),
                            name = tostring(tr.name),
                            prof = prof,
                            reqSkill = tonumber(tr.reqSkill) or 0,
                            itemID = tonumber(tr.itemID),
                            spellID = tonumber(tr.spellID),
                            tier = tr.tier,
                            exclusiveTrainer = tr.exclusiveTrainer == true,
                            sourceType = "trainer",
                            sourceLabel = isExclusive and "Trainer (Specific)" or "Trainer",
                            npc = tostring((isExclusive and tr.npc) or (type(tPin) == "table" and tPin.npc) or (prof .. " Trainer")),
                            npcID = tonumber(tr.npcID) or (type(tPin) == "table" and tonumber(tPin.npcID)) or nil,
                            zone = tostring((isExclusive and tr.zone) or (type(tPin) == "table" and tPin.zone) or "Capital City"),
                            subzone = (isExclusive and tr.subzone) or ((type(tPin) == "table") and tPin.subzone) or nil,
                            mapID = tonumber(tr.mapID) or (type(tPin) == "table" and tonumber(tPin.mapID)) or nil,
                            x = (isExclusive and tonumber(tr.x)) or ((type(tPin) == "table") and tonumber(tPin.x)) or nil,
                            y = (isExclusive and tonumber(tr.y)) or ((type(tPin) == "table") and tonumber(tPin.y)) or nil,
                            event = tr.event,
                            eventNote = tr.eventNote,
                            note = tr.note or (tr.tier and (tr.tier .. (isExclusive and " Trainer-Specific" or " Trainer"))) or nil,
                        })
                    end
                end
            end
        end
    end

    -- C. Merge any live-scanned trainer recipes cached in SavedVariables
    local trDB = WOWEngineDB and WOWEngineDB.trainerCatalogByRealm and WOWEngineDB.trainerCatalogByRealm[realm]
    if type(trDB) == "table" then
        for _, tRec in pairs(trDB) do
            if type(tRec) == "table" and type(tRec.recipes) == "table" then
                local prof = NormalizeProf(tRec.prof)
                if prof then
                    for _, r in ipairs(tRec.recipes) do
                        if type(r) == "table" and type(r.name) == "string" and r.name ~= "" then
                            local rKey = NormalizeRecipeKey(r.name)
                            local dedup = "trainer:" .. tostring(rKey) .. ":" .. prof
                            if rKey and not seen[dedup] then
                                seen[dedup] = true
                                table.insert(list, {
                                    key = rKey,
                                    name = r.name,
                                    prof = prof,
                                    reqSkill = tonumber(r.reqSkill) or 0,
                                    spellID = tonumber(r.spellID),
                                    sourceType = "trainer",
                                    sourceLabel = "Trainer (Live)",
                                    npc = tostring(tRec.npc or "Profession Trainer"),
                                    zone = tostring(tRec.zone or "Capital City"),
                                    x = tonumber(tRec.x),
                                    y = tonumber(tRec.y),
                                    note = "Scanned from Trainer",
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.prof ~= b.prof then return a.prof < b.prof end
        if a.reqSkill ~= b.reqSkill then return a.reqSkill < b.reqSkill end
        return string.lower(a.name) < string.lower(b.name)
    end)

    if type(PM._tqCache) ~= "table" then PM._tqCache = {} end
    PM._tqCache[cacheKey] = list
    return list
end

-- Build Master 4-Source Recipe Catalog grouped by Profession: { [prof] = { recipes = {...}, counts = { vendor, trainer, quest, drop } } }
function PM:BuildMasterCatalogByProfession(locFilterOpt)
    local VRA = NS and NS.VendorRecipeAlert
    local _, playerFaction = NS:GetContextKeys()
    local activeLoc = tostring(locFilterOpt or "ALL")
    local vraVer = (VRA and tonumber(VRA._catalogVersion)) or 1
    local cacheKey = tostring(playerFaction or "Neutral") .. "::" .. activeLoc .. "::" .. tostring(vraVer) .. "::" .. tostring(PM._catalogCacheVersion or 1)
    if type(PM._masterCache) == "table" and type(PM._masterCache[cacheKey]) == "table" then
        return PM._masterCache[cacheKey]
    end

    local byProf = {}
    local seenByProf = {}

    for _, p in ipairs(TRACKED_PROFS) do
        byProf[p] = { prof = p, recipes = {}, counts = { vendor = 0, trainer = 0, quest = 0, drop = 0, book = 0, camp = 0 } }
        seenByProf[p] = {}
    end

    local function matchesLoc(rec)
        if activeLoc == "" or activeLoc == "ALL" then return true end
        if VRA and type(VRA.MatchesLocationFilter) == "function" then
            return VRA:MatchesLocationFilter(activeLoc, rec.zone, rec.subzone)
        end
        return true
    end

    local function addRec(rec)
        if type(rec) ~= "table" or not rec.name then return end
        local prof = NormalizeProf(rec.prof)
        if not prof or not byProf[prof] then return end
        if not matchesLoc(rec) then return end
        local rKey = rec.key or NormalizeRecipeKey(rec.name)
        if not rKey then return end
        local src = rec.sourceType or "vendor"
        local dedupKey
        if src == "vendor" and activeLoc ~= "ALL" then
            local idPart = tonumber(rec.itemID) and tostring(tonumber(rec.itemID)) or rKey
            local npcPart = string.lower(tostring(rec.npc or ""))
            dedupKey = idPart .. "::" .. npcPart .. "::" .. src
        else
            dedupKey = rKey .. "::" .. src
        end
        if seenByProf[prof][dedupKey] then return end
        seenByProf[prof][dedupKey] = true
        table.insert(byProf[prof].recipes, rec)
        byProf[prof].counts[src] = (byProf[prof].counts[src] or 0) + 1
    end

    -- 1. Vendors from VendorRecipeAlert (faction-filtered automatically by VRA:BuildZoneRecipeData; includes all non-capital towns & outposts)
    if VRA and type(VRA.BuildZoneRecipeData) == "function" then
        local okZ, zones = pcall(VRA.BuildZoneRecipeData, VRA, false)
        if okZ and type(zones) == "table" then
            for _, zObj in ipairs(zones) do
                if type(zObj) == "table" and type(zObj.recipeOrder) == "table" and type(zObj.recipes) == "table" then
                    for _, rKey in ipairs(zObj.recipeOrder) do
                        local r = zObj.recipes[rKey]
                        if type(r) == "table" then
                            addRec({
                                key = r.key or rKey,
                                name = tostring(r.name),
                                prof = r.prof,
                                reqSkill = tonumber(r.reqSkill) or 0,
                                itemID = tonumber(r.itemID),
                                spellID = tonumber(r.spellID),
                                bop = (r.bop == true),
                                faction = r.faction,
                                sourceType = "vendor",
                                sourceLabel = "Vendor",
                                npc = tostring(r.vendorName or "Vendor"),
                                npcID = tonumber(r.npcID),
                                entryKey = tonumber(r.npcID) and ("vendor:" .. tostring(tonumber(r.npcID))) or nil,
                                dynamicSpawn = (r.dynamicSpawn == true) or nil,
                                zone = tostring(r.zone or zObj.zone or "Azeroth"),
                                subzone = r.subzone or zObj.subzone,
                                mapID = tonumber(r.mapID),
                                x = tonumber(r.x),
                                y = tonumber(r.y),
                                note = (r.dynamicSpawn == true and ((r.repNote or r.currency or "Vendor") .. " [Found Live]")) or r.repNote or r.currency,
                            })
                        end
                    end
                end
            end
        end
    end

    -- 1b. Shared Coastal, Outpost & Remote Vendor Registry from FavorCatalogData.lua
    -- (ERR-016: Killian Sanatha npcID 5748 | ERR-020: Grimtak npcID 3172 Durotar 51.1, 42.6 -> Recipe: Scorpid Surprise 5483 | FU-030)
    -- Reconciled across VendorRecipeAlert.lua, FavorCatalogData.lua, and ProfessionMatrices.lua.
    PM.REMOTE_VENDOR_BY_NPC_ID = NS and NS.FOREVER_REMOTE_VENDORS_BY_NPC_ID or PM.REMOTE_VENDOR_BY_NPC_ID or {}
    if NS and type(NS.FOREVER_REMOTE_VENDORS) == "table" then
        for _, rv in ipairs(NS.FOREVER_REMOTE_VENDORS) do
            if type(rv) == "table" and type(rv.recipes) == "table" then
                local rvFac = rv.faction or "Neutral"
                if rvFac == "Neutral" or not playerFaction or rvFac == playerFaction then
                    for _, r in ipairs(rv.recipes) do
                        if type(r) == "table" and r.name then
                            addRec({
                                key = NormalizeRecipeKey(r.name),
                                name = tostring(r.name),
                                prof = r.prof or rv.prof,
                                reqSkill = tonumber(r.reqSkill) or 0,
                                itemID = tonumber(r.itemID),
                                spellID = tonumber(r.spellID),
                                bop = (r.bop == true),
                                faction = rvFac,
                                sourceType = "vendor",
                                sourceLabel = "Vendor",
                                npc = tostring(rv.name or "Vendor"),
                                npcID = tonumber(rv.npcID),
                                zone = tostring(rv.zone or "Azeroth"),
                                subzone = rv.subzone,
                                x = tonumber(rv.x),
                                y = tonumber(rv.y),
                                event = r.event,
                                eventNote = r.eventNote,
                                note = r.repNote,
                            })
                        end
                    end
                end
            end
        end
    end

    -- 2 & 3. Trainers + Quests (nil-safe)
    local okTQ, tqList = pcall(PM.BuildTrainerQuestCatalog, PM)
    if okTQ and type(tqList) == "table" then
        for _, rec in ipairs(tqList) do
            addRec(rec)
        end
    end

    -- 4. World / Dungeon / Raid / Cache Drops (NS.WORLD_DROP_RECIPES + PM.DROP_RECIPES, nil-safe)
    local function addDropList(srcList)
        if type(srcList) ~= "table" then return end
        for _, d in ipairs(srcList) do
            if type(d) == "table" and d.name then
                local zoneSummary = (d.levelRange and d.farmingZones)
                    and (tostring(d.levelRange) .. " — " .. tostring(d.farmingZones))
                    or tostring(d.note or "World Drop")
                addRec({
                    key = NormalizeRecipeKey(d.name),
                    name = tostring(d.name),
                    prof = d.prof,
                    reqSkill = tonumber(d.reqSkill) or 0,
                    itemID = tonumber(d.itemID),
                    spellID = tonumber(d.spellID),
                    bop = (d.bop == true),
                    sourceType = "drop",
                    dropSourceType = d.dropSourceType or "world_drop",
                    sourceLabel = "World Drop",
                    levelRange = d.levelRange,
                    farmingZones = d.farmingZones,
                    npc = tostring(d.npc or "World Drop"),
                    zone = tostring(d.zone or "Azeroth"),
                    subzone = d.subzone,
                    x = tonumber(d.x),
                    y = tonumber(d.y),
                    event = d.event,
                    eventNote = d.eventNote,
                    note = d.note or zoneSummary,
                })
            end
        end
    end
    addDropList(NS.WORLD_DROP_RECIPES)
    addDropList(PM.DROP_RECIPES)

    -- 5. Merge any Reputation-gated recipes not already present via Vendor catalog
    local okRep, repList = pcall(PM.BuildReputationRecipeCatalog, PM)
    if okRep and type(repList) == "table" then
        for _, rr in ipairs(repList) do
            if type(rr) == "table" then
                addRec({
                    key = rr.key or NormalizeRecipeKey(rr.name),
                    name = tostring(rr.name),
                    prof = rr.prof,
                    reqSkill = tonumber(rr.reqSkill) or 0,
                    itemID = tonumber(rr.itemID),
                    spellID = tonumber(rr.spellID),
                    sourceType = "vendor",
                    sourceLabel = "Reputation",
                    npc = tostring(rr.npc or "Quartermaster"),
                    zone = tostring(rr.zone or "Azeroth"),
                    x = tonumber(rr.x),
                    y = tonumber(rr.y),
                    note = string.format("%s (%s) • %s", tostring(rr.repFaction or "Reputation"), tostring(rr.repStanding or "Neutral"), tostring(rr.cost or "Gold")),
                })
            end
        end
    end

    -- 6. Merge Shared Profession Books & Manuals (ERR-013 / FU-014 — single source of truth via PM:BuildBookRecipeCatalog)
    if type(PM.BuildBookRecipeCatalog) == "function" then
        local okBk, bkList = pcall(PM.BuildBookRecipeCatalog, PM)
        if okBk and type(bkList) == "table" then
            for _, bk in ipairs(bkList) do
                if type(bk) == "table" and bk.name then
                    addRec({
                        key = bk.key or NormalizeRecipeKey(bk.name),
                        name = tostring(bk.name),
                        prof = bk.prof,
                        reqSkill = tonumber(bk.reqSkill) or 0,
                        unlockCap = tonumber(bk.unlockCap),
                        itemID = tonumber(bk.itemID),
                        spellID = tonumber(bk.spellID),
                        questID = tonumber(bk.questID),
                        altQuestIDs = bk.altQuestIDs,
                        randomReward = (bk.randomReward == true),
                        bop = bk.bop == true,
                        sourceType = "book",
                        originType = bk.originType or "vendor",
                        sourceLabel = "Book",
                        npc = tostring(bk.npc or "Book Source"),
                        npcID = tonumber(bk.npcID),
                        entryKey = bk.entryKey or (tonumber(bk.npcID) and (bk.originType or "vendor") == "vendor" and ("vendor:" .. tostring(tonumber(bk.npcID)))) or nil,
                        dynamicSpawn = (bk.dynamicSpawn == true) or nil,
                        zone = tostring(bk.zone or "Azeroth"),
                        subzone = bk.subzone,
                        mapID = tonumber(bk.mapID),
                        x = tonumber(bk.x),
                        y = tonumber(bk.y),
                        note = bk.note or "Profession Book",
                    })
                end
            end
        end
    end

    -- 7. Merge Verified WoW: Forever 1.60.1 Camp Features & Dungeon Blueprints (41 entries across all 12 professions)
    if type(PM.CAMP_RECIPES) == "table" then
        for _, cr in ipairs(PM.CAMP_RECIPES) do
            if type(cr) == "table" and cr.name then
                local crFac = cr.faction or "Neutral"
                if crFac == "Neutral" or crFac == playerFaction then
                    local npcName = cr.npc
                    local zName = cr.zone
                    local cx, cy = tonumber(cr.x), tonumber(cr.y)
                    if cr.unlockSource == "trainer" then
                        local bestTr = GetBestTrainerForProfession(cr.prof, "Apprentice", playerFaction)
                        if type(bestTr) == "table" then
                            npcName = bestTr.npc or npcName
                            zName = bestTr.zone or zName
                            cx = tonumber(bestTr.x) or cx
                            cy = tonumber(bestTr.y) or cy
                        end
                    end
                    addRec({
                        key = "camp:" .. tostring(cr.spellID or cr.itemID or NormalizeRecipeKey(cr.name)),
                        name = tostring(cr.name),
                        prof = cr.prof,
                        reqSkill = tonumber(cr.reqSkill) or 1,
                        itemID = tonumber(cr.itemID),
                        spellID = tonumber(cr.spellID),
                        outputItemID = tonumber(cr.outputItemID),
                        bop = (cr.bop == true),
                        sourceType = "camp",
                        campTier = tonumber(cr.tier) or 1,
                        unlockSource = cr.unlockSource,
                        sourceLabel = (cr.unlockSource == "trainer") and "Camp (Trainer)" or "Camp Blueprint",
                        npc = tostring(npcName or "Camp Unlock"),
                        zone = tostring(zName or "Azeroth"),
                        x = cx,
                        y = cy,
                        note = cr.note or "WoW: Forever Camp Feature",
                    })
                end
            end
        end
    end

    for _, p in ipairs(TRACKED_PROFS) do
        table.sort(byProf[p].recipes, function(a, b)
            if a.reqSkill ~= b.reqSkill then return a.reqSkill < b.reqSkill end
            return string.lower(a.name) < string.lower(b.name)
        end)
    end

    if type(PM._masterCache) ~= "table" then PM._masterCache = {} end
    PM._masterCache[cacheKey] = byProf
    return byProf
end

-- ============================================================
-- SHARED UI HELPERS (BLIZZARD BLUE & GOLD, NIL-SAFE)
-- ============================================================

local CLASS_COLORS = {
    WARRIOR     = "ffc79c6e", PALADIN     = "fff58cba", HUNTER      = "ffabd473",
    ROGUE       = "fffff569", PRIEST      = "ffffffff", DEATHKNIGHT = "ffc41f3b",
    SHAMAN      = "ff0070de", MAGE        = "ff69ccf0", WARLOCK     = "ff9482c9",
    MONK        = "ff00ff96", DRUID       = "ffff7d0a", DEMONHUNTER = "ffa330c9",
    EVOKER      = "ff33937f",
}

local function GetClassHex(classToken)
    local tok = string.upper(tostring(classToken or ""))
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[tok] then
        local c = RAID_CLASS_COLORS[tok]
        if c.colorStr then return c.colorStr end
        return string.format("ff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
    end
    return CLASS_COLORS[tok] or "ffffd100"
end

local function ApplyBlueGoldBackdrop(f, opts)
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, opts or { kind = "window" })
        return
    end
    if f and f.SetBackdrop then
        pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.039, 0.098, 0.184, 0.97)
            f:SetBackdropBorderColor(0.961, 0.651, 0.137, 1.0)
        end)
    end
end

local function StyleThickOutlineTitle(fs, text)
    if type(fs) ~= "table" or not fs.SetText then return end
    local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    if type(fs.GetFont) == "function" then
        local okF, p = pcall(fs.GetFont, fs)
        if okF and type(p) == "string" and p ~= "" then fontPath = p end
    end
    if type(fs.SetFont) == "function" then
        pcall(fs.SetFont, fs, fontPath, 15, "THICKOUTLINE")
    end
    fs:SetText(tostring(text or ""))
end

local STANDING_LABELS = {
    [1] = "Hated", [2] = "Hostile", [3] = "Unfriendly", [4] = "Neutral",
    [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted",
}

local STANDING_RANK_BY_NAME = {
    hated = 1, hostile = 2, unfriendly = 3, neutral = 4,
    friendly = 5, honored = 6, revered = 7, exalted = 8,
}

local function GetPlayerFactionStandingSafe(factionName)
    if type(factionName) ~= "string" or factionName == "" then return nil, nil end
    local wantLow = string.lower(factionName)
    if type(C_Reputation) == "table" and type(C_Reputation.GetNumFactions) == "function" and type(C_Reputation.GetFactionDataByIndex) == "function" then
        local okN, num = pcall(C_Reputation.GetNumFactions)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okD, data = pcall(C_Reputation.GetFactionDataByIndex, i)
                if okD and type(data) == "table" and type(data.name) == "string" then
                    local low = string.lower(data.name)
                    if low == wantLow or string.find(low, wantLow, 1, true) then
                        local sid = tonumber(data.reaction) or 4
                        return STANDING_LABELS[sid] or "Neutral", sid
                    end
                end
            end
        end
    end
    if type(GetNumFactions) == "function" and type(GetFactionInfo) == "function" then
        local okN, num = pcall(GetNumFactions)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okF, fName, _, standingID = pcall(GetFactionInfo, i)
                if okF and type(fName) == "string" then
                    local low = string.lower(fName)
                    if low == wantLow or string.find(low, wantLow, 1, true) then
                        local sid = tonumber(standingID) or 4
                        return STANDING_LABELS[sid] or "Neutral", sid
                    end
                end
            end
        end
    end
    return nil, nil
end

local function ParseRepFactionAndStanding(repNote, vendorSubzone, currency)
    if type(repNote) == "string" and repNote ~= "" then
        local fPart, sPart = string.match(repNote, "^(.-)%s*%-%s*(Neutral|Friendly|Honored|Revered|Exalted)")
        if fPart and sPart then
            return (string.gsub(fPart, "^%s*(.-)%s*$", "%1")), sPart
        end
        if string.find(repNote, "Durotar Supply and Logistics", 1, true) then
            return "Durotar Supply and Logistics", "Neutral–Exalted"
        elseif string.find(repNote, "Azeroth Commerce Authority", 1, true) then
            return "Azeroth Commerce Authority", "Neutral–Exalted"
        elseif string.find(repNote, "Guardians of Hyjal", 1, true) then
            return "Guardians of Hyjal", "Friendly–Exalted"
        elseif string.find(repNote, "Nightclaw Druids", 1, true) then
            return "Nightclaw Druids", "Friendly–Exalted"
        elseif string.find(repNote, "Thorium Brotherhood", 1, true) then
            return "Thorium Brotherhood", "Friendly–Exalted"
        elseif string.find(repNote, "Timbermaw Hold", 1, true) then
            return "Timbermaw Hold", "Friendly–Revered"
        elseif string.find(repNote, "Tarnished Undermine Real", 1, true) then
            return "Tarnished Undermine Real", "Neutral"
        end
    end
    if type(vendorSubzone) == "string" and vendorSubzone ~= "" then
        if string.find(vendorSubzone, "Durotar Supply", 1, true) then return "Durotar Supply and Logistics", "Neutral–Exalted" end
        if string.find(vendorSubzone, "Azeroth Commerce", 1, true) then return "Azeroth Commerce Authority", "Neutral–Exalted" end
    end
    if type(currency) == "string" and string.find(currency, "Undermine Real", 1, true) then
        return "Tarnished Undermine Real", "Neutral"
    end
    return nil, nil
end

-- Build unified faction-separated Reputation & Currency Recipe catalog (merges PM.REPUTATION_RECIPES + VRA rep/Favor hubs)
function PM:BuildReputationRecipeCatalog()
    local _, playerFaction = NS:GetContextKeys()
    local cacheKey = tostring(playerFaction or "Neutral") .. "::" .. tostring(PM._catalogCacheVersion or 1)
    if type(PM._repCache) == "table" and type(PM._repCache[cacheKey]) == "table" then
        return PM._repCache[cacheKey]
    end
    local list = {}
    local seen = {}

    local function addEntry(e)
        if type(e) ~= "table" or not e.name then return end
        local prof = NormalizeProf(e.prof) or tostring(e.prof or "Other")
        local rKey = NormalizeRecipeKey(e.name) or tostring(e.name)
        local repF = tostring(e.repFaction or "Reputation")
        local dedup = rKey .. "::" .. prof .. "::" .. string.lower(repF)
        if seen[dedup] then return end
        seen[dedup] = true
        table.insert(list, {
            key = rKey,
            name = tostring(e.name),
            prof = prof,
            reqSkill = tonumber(e.reqSkill) or 0,
            itemID = tonumber(e.itemID),
            spellID = tonumber(e.spellID),
            bop = e.bop == true,
            repFaction = repF,
            repStanding = tostring(e.repStanding or e.standing or "Neutral"),
            cost = tostring(e.cost or e.currency or "Gold"),
            npc = tostring(e.npc or "Quartermaster"),
            zone = tostring(e.zone or "Azeroth"),
            subzone = e.subzone,
            x = tonumber(e.x),
            y = tonumber(e.y),
            note = e.note,
            sourceType = "vendor",
            sourceLabel = "Reputation",
        })
    end

    -- 1. Curated PM.REPUTATION_RECIPES filtered by active player faction
    if type(PM.REPUTATION_RECIPES) == "table" then
        for _, r in ipairs(PM.REPUTATION_RECIPES) do
            if type(r) == "table" then
                local f = r.faction or "Neutral"
                if f == "Neutral" or not playerFaction or f == playerFaction then
                    addEntry(r)
                end
            end
        end
    end

    -- 2. Dynamically pull Merchant's Favor, Tarnished Undermine Real & Reputation vendors from VendorRecipeAlert
    local VRA = NS and NS.VendorRecipeAlert
    if type(VRA) == "table" and type(VRA.VENDORS_BY_FACTION) == "table" then
        local buckets = { "Neutral" }
        if playerFaction == "Horde" or playerFaction == "Alliance" then
            table.insert(buckets, 1, playerFaction)
        end
        for _, bKey in ipairs(buckets) do
            local bucket = VRA.VENDORS_BY_FACTION[bKey]
            if type(bucket) == "table" then
                for _, vData in pairs(bucket) do
                    if type(vData) == "table" and type(vData.recipes) == "table" then
                        local vRepF, vRepS = ParseRepFactionAndStanding(vData.repNote, vData.subzone, vData.currency)
                        for _, rec in ipairs(vData.recipes) do
                            if type(rec) == "table" and rec.name then
                                local rRepF, rRepS = ParseRepFactionAndStanding(rec.repNote, vData.subzone, rec.currency or vData.currency)
                                local finalRepF = rRepF or vRepF
                                local finalRepS = rRepS or vRepS
                                if finalRepF or rec.currency or vData.isFavorHub then
                                    addEntry({
                                        name = rec.name,
                                        prof = rec.prof or vData.prof,
                                        reqSkill = rec.reqSkill,
                                        itemID = rec.itemID,
                                        spellID = rec.spellID,
                                        bop = rec.bop == true,
                                        repFaction = finalRepF or (vData.subzone or "Merchant's Favor"),
                                        repStanding = rec.standing or finalRepS or "Neutral",
                                        cost = rec.currency or vData.currency or "Gold",
                                        npc = vData.name,
                                        zone = vData.zone,
                                        subzone = vData.subzone,
                                        x = vData.x,
                                        y = vData.y,
                                        note = rec.repNote or vData.repNote,
                                    })
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.repFaction ~= b.repFaction then return a.repFaction < b.repFaction end
        if a.prof ~= b.prof then return a.prof < b.prof end
        if a.reqSkill ~= b.reqSkill then return a.reqSkill < b.reqSkill end
        return string.lower(a.name) < string.lower(b.name)
    end)

    if type(PM._repCache) ~= "table" then PM._repCache = {} end
    PM._repCache[cacheKey] = list
    return list
end

local function GetMatrixThemeSpec()
    if NS and NS.Theme and type(NS.Theme.GetCurrent) == "function" then
        local spec = NS.Theme:GetCurrent()
        if type(spec) == "table" then return spec end
    end
    return {
        stripBgColor   = { 0.05, 0.14, 0.30, 0.98 },
        rowEvenColor   = { 0.04, 0.10, 0.21, 0.58 },
        rowOddColor    = { 0.04, 0.10, 0.21, 0.32 },
        rowHighlightBg = { 0.10, 0.28, 0.54, 0.85 },
    }
end

local function ApplyStripColor(tex, spec)
    if not tex or not tex.SetColorTexture then return end
    local c = (spec and spec.stripBgColor) or { 0.05, 0.14, 0.30, 0.98 }
    tex:SetColorTexture(c[1], c[2], c[3], c[4])
end

local function ApplyRowStripeColor(tex, isEven, isHighlight)
    if not tex or not tex.SetColorTexture then return end
    local spec = GetMatrixThemeSpec()
    local c = isHighlight and (spec.rowHighlightBg or { 0.10, 0.28, 0.54, 0.85 })
        or (isEven and (spec.rowEvenColor or { 0.04, 0.10, 0.21, 0.58 })
            or (spec.rowOddColor or { 0.04, 0.10, 0.21, 0.32 }))
    tex:SetColorTexture(c[1], c[2], c[3], c[4])
end

local function SafeSetMaxLines(obj, maxLines)
    if type(obj) == "table" and type(obj.SetMaxLines) == "function" then
        obj:SetMaxLines(tonumber(maxLines) or 1)
    end
end

local function FitBtnText(btn, text, pad, autoResize, minW, maxW)
    if type(btn) ~= "table" or not btn.SetText then return end
    local rawLabel = tostring(text or "")
    btn:SetText(rawLabel)
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    local p = math.max(8, tonumber(pad) or 10)
    -- Restore original button font size before measuring so repeated refreshes stay crisp
    if not btn._weOrigFontPath and type(fs.GetFont) == "function" then
        local okF, fp, fsz, ffl = pcall(fs.GetFont, fs)
        if okF and type(fp) == "string" and fp ~= "" then
            btn._weOrigFontPath = fp
            btn._weOrigFontSize = tonumber(fsz) or 11
            btn._weOrigFontFlags = ffl or ""
        end
    end
    if btn._weOrigFontPath and type(fs.SetFont) == "function" then
        pcall(fs.SetFont, fs, btn._weOrigFontPath, btn._weOrigFontSize, btn._weOrigFontFlags)
    end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", p, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -p, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    SafeSetMaxLines(fs, 1)

    local sw = 0
    if type(fs.GetUnboundedStringWidth) == "function" then
        local okU, w = pcall(fs.GetUnboundedStringWidth, fs)
        if okU and type(w) == "number" then sw = w end
    end
    if sw <= 0 and type(fs.GetStringWidth) == "function" then
        local okW, w = pcall(fs.GetStringWidth, fs)
        if okW and type(w) == "number" then sw = w end
    end

    if autoResize and type(btn.SetWidth) == "function" and sw > 0 then
        local targetW = math.ceil(sw + (p * 2) + 4)
        if type(minW) == "number" and targetW < minW then targetW = minW end
        if type(maxW) == "number" and targetW > maxW then targetW = maxW end
        btn:SetWidth(targetW)
    elseif type(btn.GetWidth) == "function" and btn._weOrigFontPath and type(fs.SetFont) == "function" then
        local okBW, bw = pcall(btn.GetWidth, btn)
        local innerW = (okBW and type(bw) == "number") and (bw - (p * 2)) or 0
        if innerW > 20 and sw > innerW then
            local sz = btn._weOrigFontSize or 11
            while sz > 8.5 and sw > innerW do
                sz = sz - 0.5
                pcall(fs.SetFont, fs, btn._weOrigFontPath, sz, btn._weOrigFontFlags)
                if type(fs.GetUnboundedStringWidth) == "function" then
                    local okU, w = pcall(fs.GetUnboundedStringWidth, fs)
                    sw = (okU and type(w) == "number") and w or sw
                elseif type(fs.GetStringWidth) == "function" then
                    local okW, w = pcall(fs.GetStringWidth, fs)
                    sw = (okW and type(w) == "number") and w or sw
                else
                    break
                end
            end
        end
    end
end

local function SplitFirstSecondName(rawName)
    local clean = tostring(rawName or "?")
    if C and type(C.StripLocalRealm) == "function" then
        clean = C.StripLocalRealm(clean) or clean
    end
    clean = string.gsub(clean, "^%s*(.-)%s*$", "%1")
    clean = string.gsub(clean, "%s+", " ")
    local first, second = string.match(clean, "^(%S+)%s+(.+)$")
    if first and second and second ~= "" then
        return first, second
    end
    return clean, ""
end

local function FitHeaderFont(fs, coloredText, maxWidth, baseSize)
    if type(fs) ~= "table" or not fs.SetText then return end
    local fontPath, fontFlags = nil, nil
    if type(fs.GetFont) == "function" then
        local okF, p, _, fl = pcall(fs.GetFont, fs)
        if okF and type(p) == "string" and p ~= "" then
            fontPath, fontFlags = p, fl or ""
        end
    end
    local startSz = tonumber(baseSize) or 11
    if fontPath and type(fs.SetFont) == "function" then
        pcall(fs.SetFont, fs, fontPath, startSz, fontFlags)
    end
    fs:SetText(coloredText or "")
    if fontPath and type(fs.SetFont) == "function" and type(fs.GetStringWidth) == "function" and type(maxWidth) == "number" and maxWidth > 20 then
        local sz = startSz
        while sz > 8 do
            local okW, sw = pcall(fs.GetStringWidth, fs)
            if not okW or type(sw) ~= "number" or sw <= maxWidth then break end
            sz = sz - 0.5
            pcall(fs.SetFont, fs, fontPath, sz, fontFlags)
        end
    end
end

-- Anchor tooltip cleanly outside parent matrix frame so it NEVER overlaps headers or bars
local function AnchorTooltipOutside(owner, matrixFrame)
    if not GameTooltip or not owner then return end
    if matrixFrame and type(matrixFrame.GetRight) == "function" and type(matrixFrame.GetLeft) == "function" then
        local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
        local mRight = matrixFrame:GetRight() or 0
        local mLeft = matrixFrame:GetLeft() or 0
        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        if (uiW - mRight) >= 270 or (uiW - mRight) >= mLeft then
            GameTooltip:SetPoint("TOPLEFT", matrixFrame, "TOPRIGHT", 10, -24)
        else
            GameTooltip:SetPoint("TOPRIGHT", matrixFrame, "TOPLEFT", -10, -24)
        end
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
end

local function LocateRecipeTarget(rec)
    if type(rec) ~= "table" then return end
    local srcType = rec.sourceLabel or rec.sourceType or "Target"
    local effX, effY, effSub, effMapID = rec.x, rec.y, rec.subzone, rec.mapID
    local srcLowCheck = string.lower(tostring(srcType))
    local isVendorBacked = (string.find(srcLowCheck, "vendor", 1, true) ~= nil)
        or (string.find(srcLowCheck, "book", 1, true) ~= nil and string.lower(tostring(rec.originType or "")) == "vendor")
    if isVendorBacked and NS and NS.VendorRecipeAlert
        and type(NS.VendorRecipeAlert.GetEffectiveVendorCoords) == "function"
    then
        local lx, ly, lsub, lmap = NS.VendorRecipeAlert:GetEffectiveVendorCoords(rec.npcID, {
            npcID = rec.npcID,
            name = rec.npc,
            zone = rec.zone,
            subzone = rec.subzone,
            mapID = rec.mapID,
            x = rec.x,
            y = rec.y,
        })
        if lx and ly then
            effX, effY = lx, ly
            effSub = lsub or effSub
            effMapID = lmap or effMapID
        end
    end
    local effEntryKey = rec.entryKey or (tonumber(rec.npcID) and isVendorBacked and ("vendor:" .. tostring(tonumber(rec.npcID)))) or nil
    local target = {
        npc = rec.npc or "NPC",
        npcID = rec.npcID,
        entryKey = effEntryKey,
        zone = rec.zone or "Current Zone",
        subzone = effSub,
        x = effX,
        y = effY,
        mapID = effMapID,
        sourceType = srcType,
        recipeName = rec.name,
        itemID = rec.itemID,
        spellID = rec.spellID,
        prof = rec.prof,
    }
    if NS.WaveTracker and type(NS.WaveTracker.LocateAndPinTarget) == "function" then
        NS.WaveTracker:LocateAndPinTarget(target)
    elseif NS.WaveTracker and type(NS.WaveTracker.PlaceMapPin) == "function" and effX and effY then
        local srcLow = string.lower(tostring(srcType))
        local pinKind = string.find(srcLow, "vendor", 1, true) and "vendor"
            or (string.find(srcLow, "trainer", 1, true) and "trainer" or "recipe")
        NS.WaveTracker:PlaceMapPin(effMapID, effX, effY, rec.zone, tostring(rec.npc) .. ": " .. tostring(rec.name), nil, {
            kind = pinKind,
            npcID = rec.npcID,
            npcName = rec.npc,
            entryKey = effEntryKey,
            recipeName = rec.name,
            itemID = rec.itemID,
            spellID = rec.spellID,
        })
    else
        NS:Print(string.format("|cffffd100%s|r (%s) — %s%s",
            tostring(rec.npc or "Target"), tostring(rec.sourceLabel or ""), tostring(rec.zone or "?"),
            (effX and effY) and string.format(" (%.1f, %.1f)", effX, effY) or ""))
    end
end

local function GetRosterCharsList()
    local list = {}
    local seen = {}
    if NS and NS.Roster and type(NS.Roster.GetOwnLevelingRoster) == "function" then
        local ok, res = pcall(NS.Roster.GetOwnLevelingRoster, NS.Roster)
        if ok and type(res) == "table" then
            for _, info in ipairs(res) do
                if type(info) == "table" and info.name then
                    local k = C.CanonicalCharKey(info.name)
                    if k and not seen[k] then
                        seen[k] = true
                        table.insert(list, info)
                    end
                end
            end
        end
    end
    local selfName = C.GetPlayerName and C.GetPlayerName() or nil
    if selfName then
        local sk = C.CanonicalCharKey(selfName)
        if sk and not seen[sk] then
            local _, ct = UnitClass and UnitClass("player")
            local lv = (UnitLevel and UnitLevel("player")) or 1
            table.insert(list, 1, {
                name = selfName,
                level = lv,
                class = ct or "UNKNOWN",
                professions = GetCharacterAllProfessionsSafe(nil, selfName),
            })
        end
    end
    table.sort(list, function(a, b)
        local aSelf = C.IsCurrentPlayer(a.name) and 0 or 1
        local bSelf = C.IsCurrentPlayer(b.name) and 0 or 1
        if aSelf ~= bSelf then return aSelf < bSelf end
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        if la ~= lb then return la > lb end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)
    return list
end

local function ApplyMiniProgressBarTheme(bar, isHover)
    if not bar then return end
    local spec = GetMatrixThemeSpec()
    local isWow = (spec and spec.id == "wow")
    if bar.border and bar.border.SetColorTexture then
        if isHover then
            local hc = (isWow and spec.cardActiveBorderColor) or { 0.95, 0.78, 0.18, 0.95 }
            bar.border:SetColorTexture(hc[1], hc[2], hc[3], hc[4] or 1.0)
        else
            local bc = (isWow and (spec.progressBorderColor or spec.cardBorderColor)) or { 0.28, 0.45, 0.72, 0.45 }
            bar.border:SetColorTexture(bc[1], bc[2], bc[3], bc[4] or 0.94)
        end
    end
    if bar.bg and bar.bg.SetColorTexture then
        local tc = (isWow and spec.barTrackColor) or { 0.05, 0.09, 0.16, 0.92 }
        bar.bg:SetColorTexture(tc[1], tc[2], tc[3], tc[4] or 0.96)
    end
end

local function CreateMiniProgressBar(parent, width, height, matrixFrame)
    local bar = CreateFrame("Button", nil, parent)
    bar:SetSize(width, height)

    local border = bar:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints(bar)
    bar.border = border

    local bg = bar:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bar.bg = bg
    ApplyMiniProgressBarTheme(bar, false)

    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    bar.fill = fill
    bar.fullW = math.max(1, width - 2)

    local txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetAllPoints(bar)
    txt:SetJustifyH("CENTER")
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    bar.txt = txt

    bar:SetScript("OnEnter", function(self)
        ApplyMiniProgressBarTheme(self, true)
        if GameTooltip and type(self.onTip) == "function" then
            AnchorTooltipOutside(self, matrixFrame)
            GameTooltip:ClearLines()
            pcall(self.onTip, self)
            GameTooltip:Show()
        end
    end)
    bar:SetScript("OnLeave", function(self)
        ApplyMiniProgressBarTheme(self, false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    bar:SetScript("OnClick", function(self)
        if type(self.onClick) == "function" then
            pcall(self.onClick, self)
        end
    end)
    return bar
end

local function SetBarVisual(bar, known, total, ownedOpt, labelOverride)
    if not bar then return end
    ApplyMiniProgressBarTheme(bar, false)
    local tot = tonumber(total) or 0
    local kn = tonumber(known) or 0
    if tot <= 0 then
        bar.fill:Hide()
        bar.txt:SetText(labelOverride or "|cff666666--|r")
        return
    end
    -- ERR-105 Fix #3: Bar fill & % strictly reflect confirmed learned (kn) recipes only — never unlearned scrolls in bags!
    local pct = math.min(100, math.floor(((kn / tot) * 100) + 0.5))
    bar.fill:Show()
    bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 80) * math.max(0.08, pct / 100))))
    local spec = GetMatrixThemeSpec()
    if spec and spec.id == "wow" then
        -- FU-124: Questie Journey crisp emerald green progress bar fill (#256B2A)
        local fc = spec.progressFillColor or { 0.145, 0.420, 0.165, 0.96 }
        if pct >= 100 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.180, 0.500, 0.205, 0.98) end
        elseif kn <= 0 then
            bar.fill:Hide()
        else
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(fc[1], fc[2], fc[3], fc[4] or 0.96) end
        end
    else
        if pct >= 100 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
        elseif pct >= 60 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.50, 0.82, 0.90) end
        elseif pct >= 25 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
        else
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.68, 0.24, 0.18, 0.88) end
        end
    end
    bar.txt:SetText(labelOverride or string.format("|cffffffff%d/%d (%d%%)|r", kn, tot, pct))
end

-- ============================================================
-- 1. TRAINER & QUEST RECIPE MATRIX (Blizzard Blue & Gold 768x554)
-- ============================================================

function PM:OpenTrainerQuestMatrix(initialProf)
    NS:CloseOtherMatrices("trainerquest")
    if initialProf then
        PM.tqProfFilter = NormalizeProf(initialProf) or "ALL"
    end
    if NS.VendorRecipeAlert and NS.VendorRecipeAlert.ScanOpenTradeSkill then
        pcall(NS.VendorRecipeAlert.ScanOpenTradeSkill, NS.VendorRecipeAlert)
    end

    if not PM.tqFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineTrainerQuestMatrixFrame", UIParent, template)
        f:SetSize(768, 554)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineTrainerQuestMatrixFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        StyleThickOutlineTitle(title, "|cff00aeffWOWEngine|r |cfff5a623Trainer & Quest Recipe Matrix|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.subtitle = sub
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                onThemeChanged = function(frame, _, spec)
                    ApplyStripColor(frame.chBg, spec)
                    if frame:IsShown() then PM:RefreshTrainerQuestMatrix() end
                end,
            })
        end

        -- Filter bar (y = -56)
        local profBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        profBtn:SetSize(150, 22)
        profBtn:SetPoint("TOPLEFT", 14, -56)
        profBtn:SetScript("OnClick", function()
            local cycle = { "ALL" }
            for _, p in ipairs(TRACKED_PROFS) do table.insert(cycle, p) end
            local nextIdx = 1
            for idx, v in ipairs(cycle) do
                if v == PM.tqProfFilter then
                    nextIdx = (idx % #cycle) + 1
                    break
                end
            end
            PM.tqProfFilter = cycle[nextIdx]
            PM:RefreshTrainerQuestMatrix()
        end)
        f.profBtn = profBtn

        local srcBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        srcBtn:SetSize(156, 22)
        srcBtn:SetPoint("LEFT", profBtn, "RIGHT", 6, 0)
        srcBtn:SetScript("OnClick", function()
            if PM.tqSourceFilter == "ALL" then PM.tqSourceFilter = "trainer"
            elseif PM.tqSourceFilter == "trainer" then PM.tqSourceFilter = "quest"
            else PM.tqSourceFilter = "ALL" end
            PM:RefreshTrainerQuestMatrix()
        end)
        f.srcBtn = srcBtn

        local unkBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        unkBtn:SetSize(142, 22)
        unkBtn:SetPoint("LEFT", srcBtn, "RIGHT", 6, 0)
        unkBtn:SetScript("OnClick", function()
            PM.tqOnlyUnlearned = not PM.tqOnlyUnlearned
            PM:RefreshTrainerQuestMatrix()
        end)
        f.unkBtn = unkBtn

        local masterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        masterBtn:SetSize(148, 22)
        masterBtn:SetPoint("TOPRIGHT", -14, -56)
        FitBtnText(masterBtn, "Master Prof Matrix", 4)
        masterBtn:SetScript("OnClick", function()
            PM:OpenMasterMatrix(PM.tqProfFilter ~= "ALL" and PM.tqProfFilter or nil)
        end)

        -- Column Header
        local colH = CreateFrame("Frame", nil, f)
        colH:SetPoint("TOPLEFT", 14, -84)
        colH:SetPoint("TOPRIGHT", -38, -84)
        colH:SetHeight(24)
        local chBg = colH:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colH)
        f.chBg = chBg
        ApplyStripColor(chBg, GetMatrixThemeSpec())

        local cols = {
            { x = 8,   w = 216, lbl = "Recipe / Unlock (Req Skill)" },
            { x = 228, w = 88,  lbl = "Profession" },
            { x = 320, w = 166, lbl = "Trainer / Quest Source" },
            { x = 490, w = 136, lbl = "Zone & Coords" },
            { x = 630, w = 82,  lbl = "Status" },
        }
        for _, cDef in ipairs(cols) do
            local h = colH:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("LEFT", colH, "LEFT", cDef.x, 0)
            h:SetWidth(cDef.w)
            h:SetJustifyH(cDef.lbl == "Status" and "CENTER" or "LEFT")
            h:SetText("|cffffd100" .. cDef.lbl .. "|r")
        end

        local scroll = CreateFrame("ScrollFrame", "WOWEngineTQMatrixScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", colH, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 46)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(716, 380)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Footer
        local vendorBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        vendorBtn:SetSize(114, 24)
        vendorBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitBtnText(vendorBtn, "Vendor Matrix", 4)
        vendorBtn:SetScript("OnClick", function()
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                NS.VendorRecipeAlert:OpenRecipeMatrix()
            end
        end)

        local repBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        repBtn:SetSize(102, 24)
        repBtn:SetPoint("LEFT", vendorBtn, "RIGHT", 6, 0)
        FitBtnText(repBtn, "Rep Recipes", 4)
        repBtn:SetScript("OnClick", function()
            PM:OpenReputationMatrix(PM.tqProfFilter ~= "ALL" and PM.tqProfFilter or nil)
        end)

        local hubBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubBtn:SetSize(110, 24)
        hubBtn:SetPoint("LEFT", repBtn, "RIGHT", 6, 0)
        FitBtnText(hubBtn, "Spreadsheets v", 4)
        hubBtn:SetScript("OnClick", function(self)
            if NS and type(NS.ToggleMatrixSwitcherMenu) == "function" then
                NS:ToggleMatrixSwitcherMenu(self, "trainer_quest")
            elseif NS.OpenMatricesHub then
                NS:OpenMatricesHub()
            end
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", hubBtn, "RIGHT", 8, 0)
        footTxt:SetPoint("RIGHT", closeFoot, "LEFT", -8, 0)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "trainer_quest", {
                closeBtn = closeBtn, titleFS = title, subFS = sub, existingHubBtns = { hubBtn },
            })
        end

        PM.tqFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PM.tqFrame)
    end
    PM:RefreshTrainerQuestMatrix()
    PM.tqFrame:Show()
    PM.tqFrame:Raise()
end

function PM:ToggleTrainerQuestMatrix(initialProf)
    if PM.tqFrame and PM.tqFrame.IsShown and PM.tqFrame:IsShown() then
        PM.tqFrame:Hide()
    else
        PM:OpenTrainerQuestMatrix(initialProf)
    end
end

function PM:RefreshTrainerQuestMatrix()
    local f = PM.tqFrame
    if not f or not f.scrollChild then return end

    local realm, faction = NS:GetContextKeys()
    local playerName = C.GetPlayerName and C.GetPlayerName() or "Player"
    local playerProfs = GetCharacterAllProfessionsSafe(nil, playerName)

    FitBtnText(f.profBtn, PM.tqProfFilter == "ALL" and "Prof: All Professions" or ("Prof: " .. PM.tqProfFilter), 6)
    local srcText = (PM.tqSourceFilter == "trainer" and "|cff00ff00Source: Trainers Only|r")
        or (PM.tqSourceFilter == "quest" and "|cff00ff00Source: Quests Only|r")
        or "Source: Trainers + Quests"
    FitBtnText(f.srcBtn, srcText, 6)
    FitBtnText(f.unkBtn, PM.tqOnlyUnlearned and "|cff00ff00Filter: Unlearned Only|r" or "Filter: All Recipes", 6)

    local catalog = PM:BuildTrainerQuestCatalog()
    local child = f.scrollChild
    local rowUsed = 0
    local curY = 2
    local knownCnt, missingCnt = 0, 0

    for _, rec in ipairs(catalog) do
        local mySk = tonumber(playerProfs[rec.prof]) or 0
        local hasProf = (mySk >= 1)
        local profMatch = (PM.tqProfFilter == "ALL") or (rec.prof == PM.tqProfFilter)
        local srcMatch = (PM.tqSourceFilter == "ALL") or (rec.sourceType == PM.tqSourceFilter)
        if profMatch and srcMatch then
            local state, locLabel = "notlearned", nil
            if hasProf then
                state, locLabel = PM:GetRecipeStatusForChar(playerName, rec)
                if state == "known" then
                    knownCnt = knownCnt + 1
                else
                    missingCnt = missingCnt + 1
                end
            else
                -- ERR-105: Untrained profession on active character can NEVER be "known"; check physical scroll in bags only
                local stRaw, locRaw = PM:GetRecipeStatusForChar(playerName, rec)
                if stRaw == "owned" then
                    state, locLabel = "owned", locRaw
                end
            end

            local showRow = true
            if PM.tqOnlyUnlearned then
                if PM.tqProfFilter == "ALL" then
                    showRow = hasProf and (state ~= "known")
                else
                    showRow = (state ~= "known")
                end
            end

            if showRow then
                rowUsed = rowUsed + 1
                local row = f.rows[rowUsed]
                if not row then
                    row = CreateFrame("Button", nil, child)
                    row:SetHeight(28)

                    local bg = row:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints(row)
                    row.bg = bg

                    local hl = row:CreateTexture(nil, "HIGHLIGHT")
                    hl:SetAllPoints(row)
                    if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.42, 0.78, 0.30) end

                    local rName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rName:SetPoint("LEFT", row, "LEFT", 8, 0)
                    rName:SetWidth(216)
                    rName:SetJustifyH("LEFT")
                    if rName.SetWordWrap then rName:SetWordWrap(false) end
                    SafeSetMaxLines(rName, 1)
                    row.rName = rName

                    local rProf = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    rProf:SetPoint("LEFT", row, "LEFT", 228, 0)
                    rProf:SetWidth(88)
                    rProf:SetJustifyH("LEFT")
                    if rProf.SetWordWrap then rProf:SetWordWrap(false) end
                    row.rProf = rProf

                    local rSrc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rSrc:SetPoint("LEFT", row, "LEFT", 320, 0)
                    rSrc:SetWidth(166)
                    rSrc:SetJustifyH("LEFT")
                    if rSrc.SetWordWrap then rSrc:SetWordWrap(false) end
                    SafeSetMaxLines(rSrc, 1)
                    row.rSrc = rSrc

                    local rZone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rZone:SetPoint("LEFT", row, "LEFT", 490, 0)
                    rZone:SetWidth(136)
                    rZone:SetJustifyH("LEFT")
                    if rZone.SetWordWrap then rZone:SetWordWrap(false) end
                    SafeSetMaxLines(rZone, 1)
                    row.rZone = rZone

                    local rStat = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rStat:SetPoint("LEFT", row, "LEFT", 630, 0)
                    rStat:SetWidth(82)
                    rStat:SetJustifyH("CENTER")
                    if rStat.SetWordWrap then rStat:SetWordWrap(false) end
                    row.rStat = rStat

                    row:SetScript("OnEnter", function(self)
                        if not GameTooltip or type(self.recData) ~= "table" then return end
                        local d = self.recData
                        C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, PM.tqFrame, function(tt, hasBlizz)
                            if not hasBlizz then
                                tt:AddLine("|cff00aeff" .. tostring(d.name) .. "|r" .. ((d.bop == true) and " |cffff4444[BoP]|r" or ""))
                            end
                            if d.bop == true then
                                tt:AddLine("|cffff4444WARNING: Binds when picked up — buy on the crafter only!|r", 1, 0.35, 0.35)
                            end
                            tt:AddLine(string.format("Profession: |cffffd100%s|r  |  Req Skill: |cffffffff%d|r",
                                tostring(d.prof), tonumber(d.reqSkill) or 0), 0.9, 0.95, 1.0)
                            local mySk = tonumber(self.mySkill) or 0
                            if mySk > 0 then
                                local skCol = (mySk >= (tonumber(d.reqSkill) or 0)) and "|cff00ff00" or "|cffff9900"
                                tt:AddLine(string.format("Your %s Skill: %s%d|r", tostring(d.prof), skCol, mySk), 0.9, 0.95, 1.0)
                            else
                                tt:AddLine("Profession not learned on current character.", 0.72, 0.78, 0.85)
                            end
                            tt:AddLine(" ")
                            tt:AddLine(string.format("Source: |cffffd100%s|r — %s", tostring(d.sourceLabel or ""), tostring(d.npc or "")), 1, 0.92, 0.65)
                            if d.questName then
                                tt:AddLine("Quest: |cff00ff00" .. tostring(d.questName) .. "|r", 0.75, 1, 0.75)
                            end
                            local coordStr = (d.x and d.y) and string.format(" (%.1f, %.1f)", d.x, d.y) or ""
                            tt:AddLine("Location: |cff00aeff" .. tostring(d.zone or "Azeroth") .. coordStr .. "|r", 0.8, 0.92, 1.0)
                            if d.event then
                                local evMsg = d.eventNote or ("Only available during " .. tostring(d.event))
                                tt:AddLine("|cffff77ff[Event: " .. tostring(d.event) .. "]|r " .. tostring(evMsg), 1.0, 0.55, 1.0, true)
                            end
                            if d.note then
                                tt:AddLine("Note: " .. tostring(d.note), 0.85, 0.85, 0.85)
                            end
                            if type(self.statusNote) == "string" and self.statusNote ~= "" then
                                tt:AddLine("Status Detail: |cffffd100" .. self.statusNote .. "|r", 1.0, 0.85, 0.35, true)
                            end
                            tt:AddLine(" ")
                            tt:AddLine("Click row to set Trainer Locator pin & zone guidance.", 0.25, 0.95, 0.45)
                        end)
                    end)
                    row:SetScript("OnLeave", function()
                        if GameTooltip then GameTooltip:Hide() end
                    end)
                    row:SetScript("OnClick", function(self)
                        if type(self.recData) == "table" then
                            LocateRecipeTarget(self.recData)
                        end
                    end)

                    f.rows[rowUsed] = row
                end

                row.recData = rec
                row.mySkill = mySk
                row.statusNote = (state ~= "owned" and state ~= "known" and hasProf and locLabel) or nil
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                if row.bg and row.bg.SetColorTexture then
                    ApplyRowStripeColor(row.bg, rowUsed % 2 == 0, false)
                end

                local reqTag = (tonumber(rec.reqSkill) or 0) > 0 and string.format(" |cffaaaaaa(%d)|r", rec.reqSkill) or ""
                local bopTag = (rec.bop == true) and " |cffff4444[BoP]|r" or ""
                local evTag = (type(rec.event) == "string" and rec.event ~= "") and (" |cffff77ff[Event: " .. rec.event .. "]|r") or ""
                row.rName:SetText("|cffffffff" .. tostring(rec.name) .. "|r" .. bopTag .. evTag .. reqTag)
                row.rProf:SetText("|cff00aeff" .. tostring(rec.prof) .. "|r")
                local srcBadge = (rec.sourceType == "quest") and "|cffffd100[Q]|r " or "|cff66ccff[T]|r "
                row.rSrc:SetText(srcBadge .. tostring(rec.npc or ""))
                local zText = tostring(rec.zone or "Azeroth")
                if rec.x and rec.y then
                    zText = string.format("%s (%.0f,%.0f)", zText, rec.x, rec.y)
                end
                row.rZone:SetText("|cffcccccc" .. zText .. "|r")

                if not hasProf then
                    if state == "owned" then
                        row.rStat:SetText("|cff33dddd" .. tostring(locLabel or "Bag") .. "|r")
                    else
                        row.rStat:SetText("|cff777777No Prof|r")
                    end
                elseif state == "known" then
                    row.rStat:SetText("|cff00ff00Known|r")
                elseif state == "owned" then
                    row.rStat:SetText("|cff33dddd" .. tostring(locLabel or "Bag") .. "|r")
                elseif state == "unknown" then
                    if mySk >= (tonumber(rec.reqSkill) or 0) and mySk > 0 then
                        row.rStat:SetText("|cffffd100Ready|r")
                    else
                        row.rStat:SetText("|cffff7755Missing|r")
                    end
                else
                    row.rStat:SetText("|cff999999Unscanned|r")
                end

                row:Show()
                curY = curY + 29
            end
        end
    end

    for i = rowUsed + 1, #f.rows do
        f.rows[i]:Hide()
    end

    child:SetHeight(math.max(360, curY + 10))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    f.subtitle:SetText(string.format("%s (%s) — %s | Click any Trainer or Quest recipe to pin NPC in Trainer Locator.",
        NS:GetDisplayRealmName(realm), tostring(faction), tostring(playerName)))
    f.footTxt:SetText(string.format("|cff00ff00%d Known|r • |cffffd100%d Remaining|r • Showing %d row(s)", knownCnt, missingCnt, rowUsed))
end

-- ============================================================
-- 2. MASTER PROFESSION COMPLETIONISM MATRIX (ALL 6 SOURCES AGGREGATED)
-- ============================================================

function PM:OpenMasterMatrix(initialProfOpt)
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("master")
    end
    local lowOpt = (type(initialProfOpt) == "string") and string.lower(initialProfOpt) or ""
    if lowOpt == "camp" or lowOpt == "camps" or lowOpt == "campfeatures" then
        if type(PM.OpenCampMatrix) == "function" then
            return PM:OpenCampMatrix()
        end
    else
        local normP = NormalizeProf(initialProfOpt)
        if normP then
            PM.masterViewMode = "prof"
            PM.masterSelectedProf = normP
            PM.masterSourceFilter = "ALL"
            PM.masterShowDrill = true
        end
    end
    if NS.Roster and NS.Roster.ScanAll then
        pcall(NS.Roster.ScanAll, NS.Roster, true)
    end
    if NS.VendorRecipeAlert and NS.VendorRecipeAlert.ScanOpenTradeSkill then
        pcall(NS.VendorRecipeAlert.ScanOpenTradeSkill, NS.VendorRecipeAlert)
    end

    if not PM.masterFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineMasterProfMatrixFrame", UIParent, template)
        f:SetSize(856, 560)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        f:SetScript("OnHide", function()
            if NS and NS.VendorRecipeAlert and NS.VendorRecipeAlert.locDropdownMenu and NS.VendorRecipeAlert.locDropdownMenu:IsShown() then
                NS.VendorRecipeAlert.locDropdownMenu:Hide()
            end
        end)
        ApplyBlueGoldBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineMasterProfMatrixFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        StyleThickOutlineTitle(title, "|cff00aeffWOWEngine|r |cfff5a623Master Profession Completionism Matrix|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.subtitle = sub
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                onThemeChanged = function(frame, _, spec)
                    ApplyStripColor(frame.cpBg, spec)
                    ApplyStripColor(frame.crBg, spec)
                    if frame.listBox and NS and NS.Theme and type(NS.Theme.ApplySubPanel) == "function" then
                        pcall(NS.Theme.ApplySubPanel, NS.Theme, frame.listBox, spec)
                    end
                    if frame:IsShown() then PM:RefreshMasterMatrix() end
                end,
            })
        end

        -- Top Bar (y = -56): View Toggle + All 4 Sources Drill + All Profs Overview + Loc Filter + Roster Pagination (zero overlap)
        local viewBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        viewBtn:SetSize(134, 22)
        viewBtn:SetPoint("TOPLEFT", 14, -56)
        viewBtn:SetScript("OnClick", function()
            PM.masterViewMode = (PM.masterViewMode == "prof") and "roster" or "prof"
            if f.scroll and type(f.scroll.SetVerticalScroll) == "function" then
                pcall(f.scroll.SetVerticalScroll, f.scroll, 0)
            end
            PM:RefreshMasterMatrix()
        end)
        f.viewBtn = viewBtn

        local srcFilterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        srcFilterBtn:SetSize(142, 22)
        srcFilterBtn:SetPoint("LEFT", viewBtn, "RIGHT", 6, 0)
        srcFilterBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        srcFilterBtn:SetScript("OnClick", function(_, mouseBtn)
            if mouseBtn == "RightButton" then
                local order = { "ALL", "vendor", "trainer", "quest", "drop", "book", "camp" }
                local nxt = "ALL"
                for i, v in ipairs(order) do
                    if v == PM.masterSourceFilter then
                        nxt = order[(i % #order) + 1]
                        break
                    end
                end
                PM.masterSourceFilter = nxt
                PM.masterShowDrill = true
                PM.masterDrillPage = 1
                PM.masterRosterDrillPage = 1
                PM._scrollToMasterDrill = true
            else
                if PM.masterSourceFilter ~= "ALL" then
                    -- Clear any single-source filter lock and aggregate all sources immediately
                    PM.masterSourceFilter = "ALL"
                    PM.masterShowDrill = true
                    PM.masterDrillPage = 1
                    PM.masterRosterDrillPage = 1
                    PM._scrollToMasterDrill = true
                else
                    -- Already aggregating all sources: toggle the drill-down in BOTH By Profession & Across Roster views
                    PM.masterSourceFilter = "ALL"
                    PM.masterShowDrill = not PM.masterShowDrill
                    if PM.masterShowDrill then
                        PM.masterDrillPage = 1
                        PM.masterRosterDrillPage = 1
                        PM._scrollToMasterDrill = true
                    end
                end
            end
            PM:RefreshMasterMatrix()
        end)
        srcFilterBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            AnchorTooltipOutside(self, PM.masterFrame)
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffAll 6 Sources Aggregation & Drill|r")
            GameTooltip:AddLine("Aggregates Vendors, Trainers, Quests, World/Dungeon Drops, Books, and Camp Features.", 0.9, 0.95, 1.0, true)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cff00ff00Left-Click:|r Clear any single-source lock -> aggregate All 6 Sources & toggle missing-recipe drill list.", 0.85, 1.0, 0.85, true)
            GameTooltip:AddLine("|cffffd100Right-Click:|r Cycle single-source filter (Vendors / Trainers / Quests / Drops / Books / Camp).", 1.0, 0.92, 0.65, true)
            GameTooltip:Show()
        end)
        srcFilterBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.srcFilterBtn = srcFilterBtn

        local clearSelBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        clearSelBtn:SetSize(124, 22)
        clearSelBtn:SetPoint("LEFT", srcFilterBtn, "RIGHT", 6, 0)
        FitBtnText(clearSelBtn, "All Profs Overview", 6)
        clearSelBtn:SetScript("OnClick", function()
            PM.masterViewMode = "prof"
            PM.masterSelectedProf = nil
            PM.masterRosterSelectedChar = nil
            PM.masterCharFilter = nil
            PM.masterStatusFilter = "missing"
            PM.masterSourceFilter = "ALL"
            PM.masterLocFilter = "ALL"
            PM.masterShowDrill = false
            if NS and NS.VendorRecipeAlert and NS.VendorRecipeAlert.locDropdownMenu then
                NS.VendorRecipeAlert.locDropdownMenu:Hide()
            end
            if f.scroll and type(f.scroll.SetVerticalScroll) == "function" then
                pcall(f.scroll.SetVerticalScroll, f.scroll, 0)
            end
            PM:RefreshMasterMatrix()
        end)
        clearSelBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            AnchorTooltipOutside(self, PM.masterFrame)
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cffffd100All Professions Overview|r")
            GameTooltip:AddLine("Switch to the cross-profession summary showing learned, remaining, and completion % across all professions, all 6 sources, and all locations.", 0.9, 0.95, 1.0, true)
            GameTooltip:Show()
        end)
        clearSelBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.clearSelBtn = clearSelBtn

        local locFilterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        locFilterBtn:SetSize(160, 22)
        locFilterBtn:SetPoint("LEFT", clearSelBtn, "RIGHT", 6, 0)
        locFilterBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        locFilterBtn:SetScript("OnClick", function(self, mouseBtn)
            local VRA = NS and NS.VendorRecipeAlert
            if mouseBtn == "RightButton" then
                local presets = { "ALL", "TOWNS_OUTPOSTS", "SUBZONE:The Crossroads", "MAJOR_CITIES" }
                local nxt = "ALL"
                for i, v in ipairs(presets) do
                    if v == (PM.masterLocFilter or "ALL") then
                        nxt = presets[(i % #presets) + 1]
                        break
                    end
                end
                PM.masterLocFilter = nxt
                if nxt ~= "ALL" then
                    PM.masterShowDrill = true
                    PM.masterDrillPage = 1
                    PM.masterRosterDrillPage = 1
                    PM._scrollToMasterDrill = true
                end
                if VRA and VRA.locDropdownMenu then VRA.locDropdownMenu:Hide() end
                PM:RefreshMasterMatrix()
            elseif VRA and type(VRA.BuildLocationFilterOptions) == "function" and type(VRA.ShowLocationDropdown) == "function" then
                local allRecs = {}
                local okAll, fullByProf = pcall(PM.BuildMasterCatalogByProfession, PM, "ALL")
                if okAll and type(fullByProf) == "table" then
                    for _, pData in pairs(fullByProf) do
                        if type(pData) == "table" and type(pData.recipes) == "table" then
                            for _, r in ipairs(pData.recipes) do table.insert(allRecs, r) end
                        end
                    end
                end
                local opts = VRA:BuildLocationFilterOptions(allRecs)
                VRA:ShowLocationDropdown(self, opts, PM.masterLocFilter or "ALL", function(val)
                    PM.masterLocFilter = val or "ALL"
                    if PM.masterLocFilter ~= "ALL" then
                        PM.masterShowDrill = true
                        PM.masterDrillPage = 1
                        PM.masterRosterDrillPage = 1
                        PM._scrollToMasterDrill = true
                    end
                    PM:RefreshMasterMatrix()
                end)
            end
        end)
        locFilterBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            local VRA = NS and NS.VendorRecipeAlert
            local lbl = (VRA and type(VRA.GetLocationFilterDisplayLabel) == "function")
                and VRA:GetLocationFilterDisplayLabel(PM.masterLocFilter or "ALL")
                or tostring(PM.masterLocFilter or "All Locations")
            AnchorTooltipOutside(self, PM.masterFrame)
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffTown & Zone Location Filter|r")
            GameTooltip:AddLine("Active: |cffffd100" .. tostring(lbl) .. "|r", 1, 1, 1)
            GameTooltip:AddLine("Left-Click: Pick All Locations, Major Cities, Towns & Outposts, The Crossroads, or any discovered town/zone.", 0.85, 0.92, 1.0, true)
            GameTooltip:AddLine("Right-Click: Quick-cycle All -> Towns & Outposts -> The Crossroads -> Major Cities.", 0.75, 0.95, 0.75, true)
            GameTooltip:Show()
        end)
        locFilterBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.locFilterBtn = locFilterBtn

        local nextAltBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        nextAltBtn:SetSize(58, 22)
        nextAltBtn:SetPoint("TOPRIGHT", -14, -56)
        FitBtnText(nextAltBtn, "Alts >", 4)
        nextAltBtn:SetScript("OnClick", function()
            PM.masterCharPage = (PM.masterCharPage or 1) + 1
            PM:RefreshMasterMatrix()
        end)
        f.nextAltBtn = nextAltBtn

        local pageLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pageLbl:SetPoint("RIGHT", nextAltBtn, "LEFT", -4, 0)
        pageLbl:SetWidth(70)
        pageLbl:SetJustifyH("CENTER")
        f.pageLbl = pageLbl

        local prevAltBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        prevAltBtn:SetSize(58, 22)
        prevAltBtn:SetPoint("RIGHT", pageLbl, "LEFT", -4, 0)
        FitBtnText(prevAltBtn, "< Alts", 4)
        prevAltBtn:SetScript("OnClick", function()
            PM.masterCharPage = math.max(1, (PM.masterCharPage or 1) - 1)
            PM:RefreshMasterMatrix()
        end)
        f.prevAltBtn = prevAltBtn

        -- Filter Bar Row 2 (y = -82): Status Filter (All | Missing | Learned) + Character Filter Dropdown
        local stLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        stLbl:SetPoint("TOPLEFT", 16, -86)
        stLbl:SetText("|cffffd100Show:|r")

        local function makeStatusBtn(key, label, width, anchorTo, offX)
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(width, 20)
            b:SetPoint("LEFT", anchorTo, "RIGHT", offX, 0)
            FitBtnText(b, label, 4)
            b:SetScript("OnClick", function()
                PM.masterStatusFilter = key
                PM.masterShowDrill = true
                PM.masterDrillPage = 1
                PM.masterRosterDrillPage = 1
                PM._scrollToMasterDrill = true
                PM:RefreshMasterMatrix()
            end)
            return b
        end

        f.stAllBtn = makeStatusBtn("all", "All", 64, stLbl, 8)
        f.stMissBtn = makeStatusBtn("missing", "Missing", 82, f.stAllBtn, 4)
        f.stLearnBtn = makeStatusBtn("learned", "Learned", 86, f.stMissBtn, 4)

        local charFilterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        charFilterBtn:SetSize(236, 20)
        charFilterBtn:SetPoint("LEFT", f.stLearnBtn, "RIGHT", 14, 0)
        charFilterBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        charFilterBtn:SetScript("OnClick", function(self, mouseBtn)
            local VRA = NS and NS.VendorRecipeAlert
            local chars = GetRosterCharsList() or {}
            if mouseBtn == "RightButton" then
                PM.masterCharFilter = nil
                PM.masterRosterSelectedChar = nil
                PM:RefreshMasterMatrix()
                return
            end
            if VRA and type(VRA.ShowLocationDropdown) == "function" then
                local opts = {
                    { value = "ALL_ROSTER", label = "All Roster (" .. tostring(#chars) .. " Characters)" },
                }
                for _, ch in ipairs(chars) do
                    if type(ch) == "table" and ch.name then
                        table.insert(opts, {
                            value = ch.name,
                            label = string.format("%s (Lv %d)", tostring(ch.name), tonumber(ch.level) or 1),
                        })
                    end
                end
                local curVal = PM.masterCharFilter or PM.masterRosterSelectedChar or (PM.masterViewMode == "roster" and "ALL_ROSTER" or ((C and C.GetPlayerName and C.GetPlayerName()) or "ALL_ROSTER"))
                VRA:ShowLocationDropdown(self, opts, curVal, function(val)
                    if val == "ALL_ROSTER" then
                        PM.masterCharFilter = "ALL_ROSTER"
                        PM.masterRosterSelectedChar = nil
                    else
                        PM.masterCharFilter = val
                        PM.masterRosterSelectedChar = val
                    end
                    PM.masterShowDrill = true
                    PM.masterDrillPage = 1
                    PM.masterRosterDrillPage = 1
                    PM._scrollToMasterDrill = true
                    PM:RefreshMasterMatrix()
                end)
            else
                -- Fallback cycle if dropdown helper unavailable
                local idx = 0
                for i, ch in ipairs(chars) do
                    if ch.name == PM.masterCharFilter then idx = i; break end
                end
                local nxt = chars[idx + 1]
                PM.masterCharFilter = nxt and nxt.name or "ALL_ROSTER"
                PM.masterRosterSelectedChar = (PM.masterCharFilter ~= "ALL_ROSTER") and PM.masterCharFilter or nil
                PM.masterShowDrill = true
                PM:RefreshMasterMatrix()
            end
        end)
        charFilterBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            AnchorTooltipOutside(self, PM.masterFrame)
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffCharacter Filter (Learned / Missing / All)|r")
            GameTooltip:AddLine("Left-Click: Pick |cffffd100All Roster|r or any individual character to inspect their Learned or Missing recipes.", 0.9, 0.95, 1.0, true)
            GameTooltip:AddLine("Right-Click: Reset to default character scope.", 0.75, 0.95, 0.75, true)
            GameTooltip:Show()
        end)
        charFilterBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.charFilterBtn = charFilterBtn

        -- Column Header A: By Profession (Clickable 4-Source Headers + Total %)
        local colProf = CreateFrame("Frame", nil, f)
        colProf:SetPoint("TOPLEFT", 14, -110)
        colProf:SetPoint("TOPRIGHT", -38, -110)
        colProf:SetHeight(28)
        local cpBg = colProf:CreateTexture(nil, "BACKGROUND")
        cpBg:SetAllPoints(colProf)
        f.cpBg = cpBg
        ApplyStripColor(cpBg, GetMatrixThemeSpec())
        f.colProf = colProf

        local pCols = {
            { x = 8,   w = 158, lbl = "Profession (Click to Drill)", filter = nil },
            { x = 172, w = 72,  lbl = "Vendors",  filter = "vendor" },
            { x = 248, w = 72,  lbl = "Trainers", filter = "trainer" },
            { x = 324, w = 72,  lbl = "Quests",   filter = "quest" },
            { x = 400, w = 72,  lbl = "Drops",    filter = "drop" },
            { x = 476, w = 72,  lbl = "Books",    filter = "book" },
            { x = 552, w = 72,  lbl = "Camp",     filter = "camp" },
            { x = 628, w = 106, lbl = "Total %",  filter = "ALL" },
        }
        f.colProfBtns = {}
        for _, pc in ipairs(pCols) do
            if pc.filter then
                local hb = CreateFrame("Button", nil, colProf)
                hb:SetPoint("LEFT", colProf, "LEFT", pc.x, 0)
                hb:SetSize(pc.w, 24)
                local hl = hb:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints(hb)
                if hl.SetColorTexture then hl:SetColorTexture(0.20, 0.48, 0.85, 0.25) end
                local h = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                h:SetAllPoints(hb)
                h:SetJustifyH("CENTER")
                h:SetText("|cffffd100" .. pc.lbl .. "|r")
                hb.lbl = h
                hb.baseLabel = pc.lbl
                hb.filterKey = pc.filter
                hb:SetScript("OnClick", function()
                    PM.masterSourceFilter = pc.filter
                    if pc.filter ~= "ALL" then
                        PM.masterShowDrill = true
                    end
                    PM:RefreshMasterMatrix()
                end)
                table.insert(f.colProfBtns, hb)
            else
                local h = colProf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                h:SetPoint("LEFT", colProf, "LEFT", pc.x, 0)
                h:SetWidth(pc.w)
                h:SetJustifyH("LEFT")
                h:SetText("|cffffd100" .. pc.lbl .. "|r")
            end
        end

        -- Column Header B: Across Roster (Two-Line Full-Contrast Character Headers)
        local colRoster = CreateFrame("Frame", nil, f)
        colRoster:SetPoint("TOPLEFT", 14, -110)
        colRoster:SetPoint("TOPRIGHT", -38, -110)
        colRoster:SetHeight(48)
        local crBg = colRoster:CreateTexture(nil, "BACKGROUND")
        crBg:SetAllPoints(colRoster)
        f.crBg = crBg
        ApplyStripColor(crBg, GetMatrixThemeSpec())
        f.colRoster = colRoster

        local hrProf = colRoster:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hrProf:SetPoint("LEFT", colRoster, "LEFT", 8, 0)
        hrProf:SetWidth(212)
        hrProf:SetJustifyH("LEFT")
        hrProf:SetText("|cffffd100Profession (All 6 Sources)|r")
        f.hrProf = hrProf

        f.rosterHeaders = {}
        for col = 1, 4 do
            local colX = 228 + (col - 1) * 122
            local hBox = CreateFrame("Button", nil, colRoster)
            hBox:SetPoint("TOPLEFT", colRoster, "TOPLEFT", colX, -1)
            hBox:SetSize(118, 46)
            local hHl = hBox:CreateTexture(nil, "HIGHLIGHT")
            hHl:SetAllPoints(hBox)
            if hHl.SetColorTexture then hHl:SetColorTexture(0.20, 0.48, 0.85, 0.25) end

            local cTop = hBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cTop:SetPoint("TOPLEFT", hBox, "TOPLEFT", 2, -3)
            cTop:SetPoint("TOPRIGHT", hBox, "TOPRIGHT", -2, -3)
            cTop:SetJustifyH("CENTER")
            cTop:SetTextColor(1, 1, 1, 1)
            if cTop.SetWordWrap then cTop:SetWordWrap(false) end

            local cSec = hBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cSec:SetPoint("TOPLEFT", hBox, "TOPLEFT", 2, -18)
            cSec:SetPoint("TOPRIGHT", hBox, "TOPRIGHT", -2, -18)
            cSec:SetJustifyH("CENTER")
            cSec:SetTextColor(1, 1, 1, 1)
            if cSec.SetWordWrap then cSec:SetWordWrap(false) end

            local cSub = hBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cSub:SetPoint("TOPLEFT", hBox, "TOPLEFT", 2, -33)
            cSub:SetPoint("TOPRIGHT", hBox, "TOPRIGHT", -2, -33)
            cSub:SetJustifyH("CENTER")
            cSub:SetTextColor(0.76, 0.88, 1.0, 1.0)
            if cSub.SetWordWrap then cSub:SetWordWrap(false) end

            f.rosterHeaders[col] = { box = hBox, top = cTop, second = cSec, sub = cSub }
        end

        -- Framed Scroll Container (ERR-018: prevents drill-down rows & scroll thumb clipping at bottom in both themes)
        local listBox = CreateFrame("Frame", nil, f, template)
        listBox:SetPoint("TOPLEFT", colProf, "BOTTOMLEFT", 0, -4)
        listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 50)
        if listBox.SetClipsChildren then pcall(listBox.SetClipsChildren, listBox, true) end
        if listBox.SetBackdrop then
            pcall(function()
                listBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                listBox:SetBackdropColor(0.02, 0.06, 0.14, 0.90)
                listBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.45)
            end)
        end
        f.listBox = listBox

        local scroll = CreateFrame("ScrollFrame", "WOWEngineMasterProfScroll", listBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 10)
        scroll:EnableMouseWheel(true)
        if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local maxR = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
            self:SetVerticalScroll(math.max(0, math.min(maxR, cur - (delta * 81))))
        end)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(748, 400)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.summaryRow = nil
        f.profRows = {}
        f.drillRows = {}
        f.rosterRows = {}

        -- Footer
        local tqBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tqBtn:SetSize(98, 24)
        tqBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitBtnText(tqBtn, "Trainer/Quest", 4)
        tqBtn:SetScript("OnClick", function()
            PM:OpenTrainerQuestMatrix(PM.masterSelectedProf)
        end)

        local vendBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        vendBtn:SetSize(92, 24)
        vendBtn:SetPoint("LEFT", tqBtn, "RIGHT", 5, 0)
        FitBtnText(vendBtn, "Vendor Matrix", 4)
        vendBtn:SetScript("OnClick", function()
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                NS.VendorRecipeAlert:OpenRecipeMatrix()
            end
        end)

        local bookBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bookBtn:SetSize(74, 24)
        bookBtn:SetPoint("LEFT", vendBtn, "RIGHT", 5, 0)
        FitBtnText(bookBtn, "Books", 4)
        bookBtn:SetScript("OnClick", function()
            PM:OpenBookMatrix(PM.masterSelectedProf)
        end)

        local dropBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        dropBtn:SetSize(88, 24)
        dropBtn:SetPoint("LEFT", bookBtn, "RIGHT", 5, 0)
        FitBtnText(dropBtn, "World Drops", 4)
        dropBtn:SetScript("OnClick", function()
            PM:OpenWorldDropMatrix(PM.masterSelectedProf)
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(68, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local themeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 104 })
            if themeBtn then
                themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -5, 0)
            end
        end

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", dropBtn, "RIGHT", 6, 0)
        footTxt:SetPoint("RIGHT", themeBtn or closeFoot, "LEFT", -6, 0)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        f:HookScript("OnShow", function()
            if NS and NS.Theme and type(NS.Theme.ApplyToFrame) == "function" then
                pcall(NS.Theme.ApplyToFrame, NS.Theme, f)
            end
            if f.listBox and NS and NS.Theme and type(NS.Theme.ApplySubPanel) == "function" then
                pcall(NS.Theme.ApplySubPanel, NS.Theme, f.listBox, GetMatrixThemeSpec())
            end
        end)

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "master_prof", {
                closeBtn = closeBtn, titleFS = title, subFS = sub,
            })
        end

        if NS and NS.Theme then
            if type(NS.Theme.AddSubPanel) == "function" and f.listBox then
                NS.Theme:AddSubPanel(f, f.listBox)
            end
            if type(NS.Theme.StyleButton) == "function" then
                NS.Theme:StyleButton(viewBtn, "tab", false, f)
                NS.Theme:StyleButton(srcFilterBtn, "chip", false, f)
                NS.Theme:StyleButton(clearSelBtn, "tab", true, f)
                NS.Theme:StyleButton(locFilterBtn, "chip", false, f)
                NS.Theme:StyleButton(stAllBtn or f.stAllBtn, "chip", false, f)
                NS.Theme:StyleButton(stMissBtn or f.stMissBtn, "chip", true, f)
                NS.Theme:StyleButton(stLearnBtn or f.stLearnBtn, "chip", false, f)
                NS.Theme:StyleButton(charFilterBtn, "chip", false, f)
                NS.Theme:StyleButton(prevAltBtn, "secondary", false, f)
                NS.Theme:StyleButton(nextAltBtn, "secondary", false, f)
                NS.Theme:StyleButton(tqBtn, "secondary", false, f)
                NS.Theme:StyleButton(vendBtn, "secondary", false, f)
                NS.Theme:StyleButton(bookBtn, "secondary", false, f)
                NS.Theme:StyleButton(dropBtn, "secondary", false, f)
                NS.Theme:StyleButton(closeFoot, "secondary", false, f)
                if f._matrixSwitcherBtn then
                    NS.Theme:StyleButton(f._matrixSwitcherBtn, "secondary", false, f)
                end
            end
            if type(NS.Theme.AttachSideTabs) == "function" then
                local function selectSideSource(srcKey)
                    if srcKey == "drop" and PM.masterSourceFilter == "drop" then
                        PM.masterSourceFilter = "book"
                    else
                        PM.masterSourceFilter = srcKey
                    end
                    if PM.masterSourceFilter ~= "ALL" then
                        PM.masterShowDrill = true
                        PM.masterDrillPage = 1
                        PM.masterRosterDrillPage = 1
                        PM._scrollToMasterDrill = true
                    end
                    PM:RefreshMasterMatrix()
                end
                NS.Theme:AttachSideTabs(f, {
                    {
                        id = "ALL",
                        label = "All Sources Combined",
                        desc = "Aggregate Vendors, Trainers, Quests, Drops, Books & Forever Camp Features.",
                        icon = "Interface\\Icons\\INV_Misc_Book_11",
                        onClick = function() selectSideSource("ALL") end,
                    },
                    {
                        id = "vendor",
                        label = "Vendors & Reputation",
                        desc = "Filter & drill down into Vendor and Reputation Quartermaster recipes.",
                        icon = "Interface\\Icons\\INV_Misc_Coin_02",
                        onClick = function() selectSideSource("vendor") end,
                    },
                    {
                        id = "trainer",
                        label = "Profession Trainers",
                        desc = "Filter & drill down into Horde & Alliance Profession Trainer recipes.",
                        icon = "Interface\\Icons\\INV_Scroll_03",
                        onClick = function() selectSideSource("trainer") end,
                    },
                    {
                        id = "quest",
                        label = "Quest Rewards",
                        desc = "Filter & drill down into Quest Reward recipes across Azeroth.",
                        icon = "Interface\\Icons\\INV_Misc_Note_06",
                        onClick = function() selectSideSource("quest") end,
                    },
                    {
                        id = "drop",
                        label = "Drops & Books",
                        desc = "Filter & drill down into World/Dungeon Drops (click again to toggle Books & Manuals).",
                        icon = "Interface\\Icons\\INV_Box_01",
                        onClick = function() selectSideSource("drop") end,
                    },
                    {
                        id = "camp",
                        label = "Camp Blueprints",
                        desc = "Filter & drill down into WoW: Forever 1.60.1 Camp Feature Blueprints.",
                        icon = "Interface\\Icons\\INV_Misc_Lantern_01",
                        onClick = function() selectSideSource("camp") end,
                    },
                }, { defaultId = "ALL", topOffset = 50, namePrefix = "WOWEngineMasterProfSideTab" })
            end
        end

        PM.masterFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PM.masterFrame)
    end
    PM.masterFrame:Show()
    PM.masterFrame:Raise()
    PM:RefreshMasterMatrix()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if PM.masterFrame and PM.masterFrame:IsShown() and PM.masterFrame.scroll and PM.masterFrame.scroll.UpdateScrollChildRect then
                pcall(PM.masterFrame.scroll.UpdateScrollChildRect, PM.masterFrame.scroll)
            end
        end)
    end
end

function PM:ToggleMasterMatrix(initialProfOpt)
    if PM.masterFrame and PM.masterFrame.IsShown and PM.masterFrame:IsShown() then
        PM.masterFrame:Hide()
    else
        PM:OpenMasterMatrix(initialProfOpt)
    end
end

function PM:RefreshMasterMatrix()
    local f = PM.masterFrame
    if type(f) ~= "table" or not f.scrollChild then return end

    local realm, faction = NS:GetContextKeys()
    local playerName = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or "Player"
    local rosterCharsAll = GetRosterCharsList() or {}
    local activeStatus = PM.masterStatusFilter or "missing"
    if activeStatus ~= "all" and activeStatus ~= "missing" and activeStatus ~= "learned" then
        activeStatus = "missing"
        PM.masterStatusFilter = "missing"
    end
    local activeCharKey = PM.masterCharFilter
    local evalCharName = playerName
    local evalIsAllRoster = false
    if activeCharKey == "ALL_ROSTER" then
        evalIsAllRoster = true
    elseif type(activeCharKey) == "string" and activeCharKey ~= "" then
        evalCharName = activeCharKey
    elseif PM.masterViewMode == "roster" then
        evalIsAllRoster = (PM.masterRosterSelectedChar == nil)
        evalCharName = PM.masterRosterSelectedChar or playerName
    end
    local evalCharInfo = nil
    for _, ch in ipairs(rosterCharsAll) do
        if type(ch) == "table" and ch.name == evalCharName then
            evalCharInfo = ch
            break
        end
    end
    local playerProfs = GetCharacterAllProfessionsSafe(evalCharInfo, evalCharName)
    local okCat, byProf = pcall(PM.BuildMasterCatalogByProfession, PM, PM.masterLocFilter or "ALL")
    if not okCat or type(byProf) ~= "table" then byProf = {} end

    if f.stAllBtn then FitBtnText(f.stAllBtn, (activeStatus == "all") and "|cff00ff00* All|r" or "All", 4) end
    if f.stMissBtn then FitBtnText(f.stMissBtn, (activeStatus == "missing") and "|cff00ff00* Missing|r" or "Missing", 4) end
    if f.stLearnBtn then FitBtnText(f.stLearnBtn, (activeStatus == "learned") and "|cff00ff00* Learned|r" or "Learned", 4) end
    if f.charFilterBtn then
        local cLbl = evalIsAllRoster and ("|cff00ff00Char: All Roster (" .. tostring(#rosterCharsAll) .. ")|r")
            or ("|cff00aeffChar: " .. tostring(evalCharName) .. "|r")
        FitBtnText(f.charFilterBtn, cLbl, 6)
    end

    local activeSrc = PM.masterSourceFilter or "ALL"
    if activeSrc ~= "ALL" and activeSrc ~= "vendor" and activeSrc ~= "trainer" and activeSrc ~= "quest" and activeSrc ~= "drop" and activeSrc ~= "book" and activeSrc ~= "camp" then
        activeSrc = "ALL"
        PM.masterSourceFilter = "ALL"
    end

    local activeLoc = PM.masterLocFilter or "ALL"
    local isRoster = (PM.masterViewMode == "roster")
    local isOverview = (not isRoster) and (PM.masterSelectedProf == nil) and (activeSrc == "ALL") and (activeLoc == "ALL") and (not PM.masterShowDrill)

    FitBtnText(f.viewBtn, isRoster and "|cff00ff00View: Across Roster|r" or "|cff00aeffView: By Profession|r", 6)
    local srcShortLabels = { ALL = "All Sources", vendor = "Vendors", trainer = "Trainers", quest = "Quests", drop = "Drops", book = "Books", camp = "Camp Features" }
    if activeSrc == "ALL" then
        if PM.masterShowDrill then
            FitBtnText(f.srcFilterBtn, "|cff00ff00All 6 Sources [Drill]|r", 6)
        else
            FitBtnText(f.srcFilterBtn, "|cff00ff00Drill: All 6 Sources|r", 6)
        end
    else
        FitBtnText(f.srcFilterBtn, "|cffffd100" .. (srcShortLabels[activeSrc] or activeSrc) .. " -> All 6|r", 6)
    end

    -- Keep All Profs Overview, All 6 Sources, and Loc Filter always visible with clear active indicators
    if f.srcFilterBtn then f.srcFilterBtn:Show() end
    if f.clearSelBtn then
        f.clearSelBtn:Show()
        FitBtnText(f.clearSelBtn, isOverview and "|cff00ff00* All Profs Overview|r" or "|cffffd100All Profs Overview|r", 6)
    end
    if f.locFilterBtn then
        local VRA = NS and NS.VendorRecipeAlert
        local locDisp = (VRA and type(VRA.GetLocationFilterDisplayLabel) == "function")
            and VRA:GetLocationFilterDisplayLabel(activeLoc)
            or tostring(activeLoc)
        local locTxt = (activeLoc ~= "ALL") and ("|cff00ff00Loc: " .. locDisp .. "|r") or ("Loc: " .. locDisp)
        FitBtnText(f.locFilterBtn, locTxt, 6)
        f.locFilterBtn:Show()
    end

    if NS and NS.Theme and type(NS.Theme.StyleButton) == "function" then
        if f.stAllBtn then NS.Theme:StyleButton(f.stAllBtn, "chip", activeStatus == "all", f) end
        if f.stMissBtn then NS.Theme:StyleButton(f.stMissBtn, "chip", activeStatus == "missing", f) end
        if f.stLearnBtn then NS.Theme:StyleButton(f.stLearnBtn, "chip", activeStatus == "learned", f) end
        if f.viewBtn then NS.Theme:StyleButton(f.viewBtn, "tab", isRoster, f) end
        if f.clearSelBtn then NS.Theme:StyleButton(f.clearSelBtn, "tab", isOverview, f) end
        if f.srcFilterBtn then NS.Theme:StyleButton(f.srcFilterBtn, "chip", activeSrc ~= "ALL" or PM.masterShowDrill == true, f) end
        if f.locFilterBtn then NS.Theme:StyleButton(f.locFilterBtn, "chip", activeLoc ~= "ALL", f) end
    end
    if type(f.RefreshSideTabs) == "function" then
        local sideId = (activeSrc == "book") and "drop" or activeSrc
        f:RefreshSideTabs(sideId)
    end

    if type(f.colProfBtns) == "table" then
        for _, hb in ipairs(f.colProfBtns) do
            if hb and hb.lbl then
                local isActiveCol = (hb.filterKey == activeSrc)
                if isActiveCol then
                    hb.lbl:SetText("|cff00ff00[" .. tostring(hb.baseLabel) .. "]|r")
                else
                    hb.lbl:SetText("|cffffd100" .. tostring(hb.baseLabel) .. "|r")
                end
            end
        end
    end

    if isRoster then
        if f.colProf then f.colProf:Hide() end
        if f.colRoster then f.colRoster:Show() end
        if f.hrProf then
            f.hrProf:SetText("|cffffd100Profession (" .. (srcShortLabels[activeSrc] or "All 6 Sources") .. ")|r")
        end
        if f.prevAltBtn then f.prevAltBtn:Show() end
        if f.nextAltBtn then f.nextAltBtn:Show() end
        if f.pageLbl then f.pageLbl:Show() end
        if f.listBox then
            f.listBox:ClearAllPoints()
            f.listBox:SetPoint("TOPLEFT", f.colRoster, "BOTTOMLEFT", 0, -4)
            f.listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 50)
        elseif f.scroll then
            f.scroll:ClearAllPoints()
            f.scroll:SetPoint("TOPLEFT", f.colRoster, "BOTTOMLEFT", 0, -4)
            f.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 50)
        end
    else
        if f.colProf then f.colProf:Show() end
        if f.colRoster then f.colRoster:Hide() end
        if f.prevAltBtn then f.prevAltBtn:Hide() end
        if f.nextAltBtn then f.nextAltBtn:Hide() end
        if f.pageLbl then f.pageLbl:Hide() end
        if f.listBox then
            f.listBox:ClearAllPoints()
            f.listBox:SetPoint("TOPLEFT", f.colProf, "BOTTOMLEFT", 0, -4)
            f.listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 50)
        elseif f.scroll then
            f.scroll:ClearAllPoints()
            f.scroll:SetPoint("TOPLEFT", f.colProf, "BOTTOMLEFT", 0, -4)
            f.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 50)
        end
    end

    if f.summaryRow and f.summaryRow.Hide then f.summaryRow:Hide() end
    if f.drillPager and f.drillPager.Hide then f.drillPager:Hide() end
    if type(f.profRows) == "table" then
        for _, r in ipairs(f.profRows) do if r and r.Hide then r:Hide() end end
    end
    if type(f.drillRows) == "table" then
        for _, r in ipairs(f.drillRows) do if r and r.Hide then r:Hide() end end
    end
    if type(f.rosterRows) == "table" then
        for _, r in ipairs(f.rosterRows) do if r and r.Hide then r:Hide() end end
    end

    local child = f.scrollChild
    local curY = 2
    local drillStartY = nil

    if not isRoster then
        -- BY PROFESSION / ALL PROFS OVERVIEW (Cross-Profession Summary Banner + 12 Prof Rows + Optional 6-Source Drill-Down)
        local aggAll = {
            vendor  = { k = 0, o = 0, t = 0, miss = {} },
            trainer = { k = 0, o = 0, t = 0, miss = {} },
            quest   = { k = 0, o = 0, t = 0, miss = {} },
            drop    = { k = 0, o = 0, t = 0, miss = {} },
            book    = { k = 0, o = 0, t = 0, miss = {} },
            camp    = { k = 0, o = 0, t = 0, miss = {} },
        }
        local profComputations = {}
        local drillList = {}
        local rosterCharEntries = {}
        if evalIsAllRoster then
            for _, ch in ipairs(rosterCharsAll) do
                if type(ch) == "table" and ch.name then
                    table.insert(rosterCharEntries, { info = ch, profs = GetCharacterAllProfessionsSafe(ch, ch.name) })
                end
            end
        end

        for _, pName in ipairs(TRACKED_PROFS) do
            local pData = byProf[pName]
            local recList = (type(pData) == "table" and type(pData.recipes) == "table") and pData.recipes or {}
            local mySkill = tonumber(playerProfs[pName]) or 0
            local hasProf = (mySkill >= 1)
            local trainedAltCnt = 0
            if evalIsAllRoster then
                for _, rce in ipairs(rosterCharEntries) do
                    if (tonumber(rce.profs[pName]) or 0) >= 1 then
                        trainedAltCnt = trainedAltCnt + 1
                    end
                end
            end
            -- ERR-105 Fix #4C: In single-character view, exclude untrained professions from personal ALL PROFESSIONS summary & footer!
            local includeInSummary = evalIsAllRoster or hasProf

            local stats = {
                vendor  = { k = 0, o = 0, t = 0, miss = {} },
                trainer = { k = 0, o = 0, t = 0, miss = {} },
                quest   = { k = 0, o = 0, t = 0, miss = {} },
                drop    = { k = 0, o = 0, t = 0, miss = {} },
                book    = { k = 0, o = 0, t = 0, miss = {} },
                camp    = { k = 0, o = 0, t = 0, miss = {} },
            }
            local pKnown, pOwned, pTotal = 0, 0, 0
            local pMissAll = {}
            local pKnownAll = {}
            local pAllItems = {}

            for _, rec in ipairs(recList) do
                if type(rec) == "table" then
                    local sKey = rec.sourceType or "vendor"
                    local st = stats[sKey] or stats.vendor
                    local ag = aggAll[sKey] or aggAll.vendor
                    st.t = st.t + 1
                    if includeInSummary then
                        ag.t = ag.t + 1
                    end
                    local state = "missing"
                    local locInfo = nil
                    local knownByList = nil
                    if evalIsAllRoster then
                        local kb = {}
                        local ownedLoc = nil
                        for _, rce in ipairs(rosterCharEntries) do
                            if (tonumber(rce.profs[pName]) or 0) >= 1 then
                                local cSt, cLoc = PM:GetRecipeStatusForChar(rce.info.name, rec)
                                if cSt == "known" then
                                    table.insert(kb, rce.info.name)
                                elseif cSt == "owned" and not ownedLoc then
                                    ownedLoc = cLoc or "Bag/Bank"
                                end
                            end
                        end
                        if #kb > 0 then
                            state = "known"
                            knownByList = kb
                        elseif ownedLoc then
                            state = "owned"
                            locInfo = ownedLoc
                        end
                    else
                        if hasProf then
                            state, locInfo = PM:GetRecipeStatusForChar(evalCharName, rec)
                            if state == "known" then
                                knownByList = { evalCharName }
                            end
                        else
                            -- ERR-105 Hard Invariant: Untrained profession on single character MUST NEVER be "known" (force k = 0)
                            local rawSt, rawLoc = PM:GetRecipeStatusForChar(evalCharName, rec)
                            if rawSt == "owned" then
                                state = "owned"
                                locInfo = rawLoc
                            else
                                state = "not_trained"
                                locInfo = "Not Trained"
                            end
                        end
                    end

                    -- ERR-105 Fix #3: Separate "owned" (unlearned scroll in bag/bank) from "known" ([Learned])!
                    if state == "known" then
                        st.k = st.k + 1
                        if includeInSummary then
                            ag.k = ag.k + 1
                        end
                    elseif state == "owned" then
                        st.o = st.o + 1
                        table.insert(st.miss, rec)
                        if includeInSummary then
                            ag.o = ag.o + 1
                            table.insert(ag.miss, rec)
                        end
                    else
                        table.insert(st.miss, rec)
                        if includeInSummary then
                            table.insert(ag.miss, rec)
                        end
                    end

                    if activeSrc == "ALL" or sKey == activeSrc then
                        pTotal = pTotal + 1
                        local drillWrap = {
                            rec = rec,
                            state = state,
                            locInfo = locInfo,
                            knownBy = knownByList,
                            notTrained = (not evalIsAllRoster and not hasProf),
                        }
                        table.insert(pAllItems, drillWrap)
                        if state == "known" then
                            pKnown = pKnown + 1
                            table.insert(pKnownAll, drillWrap)
                        else
                            if state == "owned" then
                                pOwned = pOwned + 1
                            end
                            table.insert(pMissAll, drillWrap)
                        end
                    end
                end
            end

            table.insert(profComputations, {
                pName = pName,
                mySkill = mySkill,
                hasProf = hasProf,
                trainedAltCnt = trainedAltCnt,
                stats = stats,
                pKnown = pKnown,
                pOwned = pOwned,
                pTotal = pTotal,
                pMissAll = pMissAll,
            })

            if PM.masterShowDrill then
                local profMatches = (PM.masterSelectedProf == pName) or (PM.masterSelectedProf == nil and includeInSummary)
                if profMatches then
                    if activeStatus == "learned" then
                        for _, item in ipairs(pKnownAll) do table.insert(drillList, item) end
                    elseif activeStatus == "all" then
                        for _, item in ipairs(pAllItems) do table.insert(drillList, item) end
                    else
                        -- Surface unlearned scrolls currently sitting in Bag/Bank at the top of Missing so players never miss them on later pages!
                        for _, item in ipairs(pMissAll) do
                            if item.state == "owned" then table.insert(drillList, item) end
                        end
                        for _, item in ipairs(pMissAll) do
                            if item.state ~= "owned" then table.insert(drillList, item) end
                        end
                    end
                end
            end
        end

        -- ERR-105 Fix #4B & #3: Compute cross-profession totals across all 6 sources (ALL = Vendors + Trainers + Quests + Drops + Books + Camp);
        -- completion % counts ONLY confirmed learned (grandKnown), never unlearned scrolls sitting in bags!
        local grandKnown, grandOwned, grandTotal, grandRemaining = 0, 0, 0, 0
        for _, sKey in ipairs({ "vendor", "trainer", "quest", "drop", "book", "camp" }) do
            if activeSrc == "ALL" or activeSrc == sKey then
                local ag = aggAll[sKey]
                grandKnown = grandKnown + (ag.k or 0)
                grandOwned = grandOwned + (ag.o or 0)
                grandTotal = grandTotal + (ag.t or 0)
                grandRemaining = grandRemaining + #(ag.miss or {})
            end
        end
        local grandPct = (grandTotal > 0) and math.floor(((grandKnown / grandTotal) * 100) + 0.5) or 0

        -- Top Cross-Profession Summary Row ("ALL PROFESSIONS SUMMARY")
        if not f.summaryRow then
            local sr = CreateFrame("Button", nil, child)
            sr:SetHeight(36)
            local sBg = sr:CreateTexture(nil, "BACKGROUND")
            sBg:SetAllPoints(sr)
            sr.bg = sBg

            local sBorder = sr:CreateTexture(nil, "BORDER")
            sBorder:SetPoint("BOTTOMLEFT", sr, "BOTTOMLEFT", 0, 0)
            sBorder:SetPoint("BOTTOMRIGHT", sr, "BOTTOMRIGHT", 0, 0)
            sBorder:SetHeight(1)
            if sBorder.SetColorTexture then sBorder:SetColorTexture(0.95, 0.78, 0.18, 0.70) end

            local sLbl = sr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            sLbl:SetPoint("TOPLEFT", sr, "TOPLEFT", 8, -4)
            sLbl:SetWidth(166)
            sLbl:SetJustifyH("LEFT")
            if sLbl.SetWordWrap then sLbl:SetWordWrap(false) end
            sr.sLbl = sLbl

            local sSub = sr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            sSub:SetPoint("TOPLEFT", sLbl, "BOTTOMLEFT", 0, -1)
            sSub:SetWidth(166)
            sSub:SetJustifyH("LEFT")
            if sSub.SetWordWrap then sSub:SetWordWrap(false) end
            sr.sSub = sSub

            sr.bars = {
                vendor  = CreateMiniProgressBar(sr, 70, 20, PM.masterFrame),
                trainer = CreateMiniProgressBar(sr, 70, 20, PM.masterFrame),
                quest   = CreateMiniProgressBar(sr, 70, 20, PM.masterFrame),
                drop    = CreateMiniProgressBar(sr, 70, 20, PM.masterFrame),
                book    = CreateMiniProgressBar(sr, 70, 20, PM.masterFrame),
                camp    = CreateMiniProgressBar(sr, 70, 20, PM.masterFrame),
                total   = CreateMiniProgressBar(sr, 104, 20, PM.masterFrame),
            }
            sr.bars.vendor:SetPoint("LEFT", sr, "LEFT", 172, 0)
            sr.bars.trainer:SetPoint("LEFT", sr, "LEFT", 248, 0)
            sr.bars.quest:SetPoint("LEFT", sr, "LEFT", 324, 0)
            sr.bars.drop:SetPoint("LEFT", sr, "LEFT", 400, 0)
            sr.bars.book:SetPoint("LEFT", sr, "LEFT", 476, 0)
            sr.bars.camp:SetPoint("LEFT", sr, "LEFT", 552, 0)
            sr.bars.total:SetPoint("LEFT", sr, "LEFT", 628, 0)

            f.summaryRow = sr
        end

        local sr = f.summaryRow
        sr:ClearAllPoints()
        sr:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        sr:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if sr.bg and sr.bg.SetColorTexture then
            sr.bg:SetColorTexture(0.08, 0.22, 0.44, 0.92)
        end
        local summaryTitle = evalIsAllRoster and "ALL PROFESSIONS" or "ALL PROFESSIONS (TRAINED)"
        sr.sLbl:SetText("|cff00aeff" .. summaryTitle .. "|r |cffffd100(" .. tostring(grandPct) .. "%)|r")
        sr.sSub:SetText(string.format("|cff00ff00%d learned|r • |cffffd100%d left|r (%s)",
            grandKnown, grandRemaining, srcShortLabels[activeSrc] or "All 6"))
        sr:SetScript("OnClick", function()
            PM.masterSelectedProf = nil
            PM.masterSourceFilter = "ALL"
            PM.masterShowDrill = not PM.masterShowDrill
            PM:RefreshMasterMatrix()
        end)

        local function bindSummaryBar(bar, sKey, sTitle, ag)
            SetBarVisual(bar, ag.k, ag.t, 0, (ag.t > 0) and string.format("|cffffffff%d/%d|r", ag.k, ag.t) or "|cff666666--|r")
            bar.onTip = function()
                local sp = (ag.t > 0) and math.floor(((ag.k / ag.t) * 100) + 0.5) or 0
                GameTooltip:AddLine("|cff00aeff" .. (evalIsAllRoster and "All Professions" or "Trained Professions") .. "|r — |cffffd100" .. sTitle .. "|r")
                GameTooltip:AddLine(string.format("Learned: |cff00ff00%d / %d|r (%d%%) • Remaining: |cffffd100%d|r", ag.k, ag.t, sp, #ag.miss), 1, 1, 1)
                if (ag.o or 0) > 0 then
                    GameTooltip:AddLine(string.format("In Bags/Bank (Unlearned): |cff33dddd%d|r", ag.o), 0.75, 0.95, 1.0)
                end
                GameTooltip:AddLine("Click to drill all missing " .. sTitle .. " across professions.", 0.25, 0.95, 0.45)
            end
            bar.onClick = function()
                PM.masterSelectedProf = nil
                PM.masterSourceFilter = sKey
                PM.masterShowDrill = true
                PM:RefreshMasterMatrix()
            end
        end

        bindSummaryBar(sr.bars.vendor,  "vendor",  "Vendor Recipes",             aggAll.vendor)
        bindSummaryBar(sr.bars.trainer, "trainer", "Trainer Recipes",            aggAll.trainer)
        bindSummaryBar(sr.bars.quest,   "quest",   "Quest Recipes",              aggAll.quest)
        bindSummaryBar(sr.bars.drop,    "drop",    "World/Dungeon Drops",        aggAll.drop)
        bindSummaryBar(sr.bars.book,    "book",    "Profession Books & Manuals", aggAll.book)
        bindSummaryBar(sr.bars.camp,    "camp",    "Forever Camp Features",      aggAll.camp)

        if grandTotal <= 0 then
            SetBarVisual(sr.bars.total, 0, 0, 0, "|cff666666--|r")
        else
            SetBarVisual(sr.bars.total, grandKnown, grandTotal, 0, string.format("|cffffffff%d%% (%d/%d)|r", grandPct, grandKnown, grandTotal))
        end
        sr.bars.total.onTip = function()
            GameTooltip:AddLine("|cff00aeff" .. (evalIsAllRoster and "All Professions Overview" or "Trained Professions Overview") .. "|r — |cffffd100" .. (srcShortLabels[activeSrc] or "All Sources") .. "|r")
            GameTooltip:AddLine(string.format("Learned: |cff00ff00%d / %d|r (%d%%) • Remaining: |cffffd100%d|r", grandKnown, grandTotal, grandPct, grandRemaining), 1, 1, 1)
            if grandOwned > 0 then
                GameTooltip:AddLine(string.format("In Bags/Bank (Unlearned): |cff33dddd%d|r", grandOwned), 0.75, 0.95, 1.0)
            end
            GameTooltip:AddLine(string.format("  Vendors: %d/%d  |  Trainers: %d/%d  |  Quests: %d/%d", aggAll.vendor.k, aggAll.vendor.t, aggAll.trainer.k, aggAll.trainer.t, aggAll.quest.k, aggAll.quest.t), 0.85, 0.92, 1.0)
            GameTooltip:AddLine(string.format("  Drops: %d/%d  |  Books: %d/%d  |  Camp Features: %d/%d", aggAll.drop.k, aggAll.drop.t, aggAll.book.k, aggAll.book.t, aggAll.camp.k, aggAll.camp.t), 0.85, 0.92, 1.0)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click to aggregate All 6 Sources and drill missing recipes.", 0.25, 0.95, 0.45)
        end
        sr.bars.total.onClick = function()
            PM.masterSelectedProf = nil
            PM.masterSourceFilter = "ALL"
            PM.masterShowDrill = true
            PM:RefreshMasterMatrix()
        end

        sr:Show()
        curY = curY + 38

        -- Individual Profession Rows
        for rowIdx, comp in ipairs(profComputations) do
            local pName = comp.pName
            local stats = comp.stats
            local pKnown, pOwned, pTotal = comp.pKnown, comp.pOwned, comp.pTotal
            local pMissAll = comp.pMissAll

            local row = f.profRows[rowIdx]
            if not row then
                row = CreateFrame("Button", nil, child)
                row:SetHeight(34)

                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                row.bg = bg

                local pLbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                pLbl:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
                pLbl:SetWidth(166)
                pLbl:SetJustifyH("LEFT")
                if pLbl.SetWordWrap then pLbl:SetWordWrap(false) end
                row.pLbl = pLbl

                local pSub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                pSub:SetPoint("TOPLEFT", pLbl, "BOTTOMLEFT", 0, -1)
                pSub:SetWidth(166)
                pSub:SetJustifyH("LEFT")
                if pSub.SetWordWrap then pSub:SetWordWrap(false) end
                row.pSub = pSub

                row.bars = {
                    vendor  = CreateMiniProgressBar(row, 70, 20, PM.masterFrame),
                    trainer = CreateMiniProgressBar(row, 70, 20, PM.masterFrame),
                    quest   = CreateMiniProgressBar(row, 70, 20, PM.masterFrame),
                    drop    = CreateMiniProgressBar(row, 70, 20, PM.masterFrame),
                    book    = CreateMiniProgressBar(row, 70, 20, PM.masterFrame),
                    camp    = CreateMiniProgressBar(row, 70, 20, PM.masterFrame),
                    total   = CreateMiniProgressBar(row, 104, 20, PM.masterFrame),
                }
                row.bars.vendor:SetPoint("LEFT", row, "LEFT", 172, 0)
                row.bars.trainer:SetPoint("LEFT", row, "LEFT", 248, 0)
                row.bars.quest:SetPoint("LEFT", row, "LEFT", 324, 0)
                row.bars.drop:SetPoint("LEFT", row, "LEFT", 400, 0)
                row.bars.book:SetPoint("LEFT", row, "LEFT", 476, 0)
                row.bars.camp:SetPoint("LEFT", row, "LEFT", 552, 0)
                row.bars.total:SetPoint("LEFT", row, "LEFT", 628, 0)

                f.profRows[rowIdx] = row
            end

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
            row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
            local isSel = (PM.masterSelectedProf == pName)
            if row.bg and row.bg.SetColorTexture then
                ApplyRowStripeColor(row.bg, rowIdx % 2 == 0, isSel)
            end

            local mySkill = comp.mySkill or (tonumber(playerProfs[pName]) or 0)
            local rowHasProf = evalIsAllRoster or (comp.hasProf == true)
            local selMark = isSel and "|cff00ff00> |r" or ""
            row.pLbl:SetText(selMark .. "|cffffd100" .. pName .. "|r")
            if evalIsAllRoster then
                local altCnt = tonumber(comp.trainedAltCnt) or 0
                if altCnt > 0 then
                    row.pSub:SetText(string.format("|cff00ff00%d alt%s trained|r • %d missing", altCnt, (altCnt == 1 and "" or "s"), #pMissAll))
                else
                    row.pSub:SetText("|cff777777No alt trained|r")
                end
            elseif rowHasProf then
                row.pSub:SetText(string.format("|cff00ff00Skill %d|r • %d missing", mySkill, #pMissAll))
            else
                -- ERR-105 Fix #4C: Untrained single-character row displays clean muted "Not trained" without "• N left"
                row.pSub:SetText("|cff777777Not trained|r")
            end

            row:SetScript("OnClick", function()
                if PM.masterSelectedProf == pName and PM.masterShowDrill then
                    PM.masterSelectedProf = nil
                    PM.masterShowDrill = false
                else
                    PM.masterSelectedProf = pName
                    PM.masterShowDrill = true
                    PM.masterDrillPage = 1
                    PM._scrollToMasterDrill = true
                end
                PM:RefreshMasterMatrix()
            end)

            local function bindSourceBar(bar, sKey, sTitle, st)
                if not rowHasProf then
                    SetBarVisual(bar, 0, 0, 0, "|cff666666--|r")
                    bar.onTip = function()
                        GameTooltip:AddLine(string.format("|cff00aeff%s|r — |cffffd100%s|r", pName, sTitle))
                        GameTooltip:AddLine(string.format("Not trained on %s. Click row (Show: All) to preview the %d %s recipes, or switch Char to All Roster.", tostring(evalCharName), st.t, pName), 0.72, 0.78, 0.85, true)
                        if (st.o or 0) > 0 then
                            GameTooltip:AddLine(string.format("In Bags/Bank (Unlearned): |cff33dddd%d|r", st.o), 0.75, 0.95, 1.0)
                        end
                    end
                    bar.onClick = function()
                        PM.masterSelectedProf = pName
                        PM.masterSourceFilter = sKey
                        PM.masterShowDrill = true
                        PM.masterDrillPage = 1
                        PM._scrollToMasterDrill = true
                        PM:RefreshMasterMatrix()
                    end
                    return
                end
                SetBarVisual(bar, st.k, st.t, 0, (st.t > 0) and string.format("|cffffffff%d/%d|r", st.k, st.t) or "|cff666666--|r")
                bar.onTip = function()
                    GameTooltip:AddLine(string.format("|cff00aeff%s|r — |cffffd100%s|r", pName, sTitle))
                    GameTooltip:AddLine(string.format("Learned: |cff00ff00%d / %d|r  |  Remaining: |cffffd100%d|r", st.k, st.t, #st.miss), 1, 1, 1)
                    if (st.o or 0) > 0 then
                        GameTooltip:AddLine(string.format("In Bags/Bank (Unlearned): |cff33dddd%d|r", st.o), 0.75, 0.95, 1.0)
                    end
                    if #st.miss > 0 then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("Missing Recipes:", 1.0, 0.82, 0.1)
                        for i = 1, math.min(8, #st.miss) do
                            local m = st.miss[i]
                            GameTooltip:AddLine(string.format("  |cffffd100•|r %s (%s — %s)", tostring(m.name), tostring(m.npc or "?"), tostring(m.zone or "?")), 1, 0.95, 0.78)
                        end
                        if #st.miss > 8 then
                            GameTooltip:AddLine(string.format("  ...and %d more", #st.miss - 8), 0.7, 0.7, 0.7)
                        end
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("Click bar to filter drill-down & locate NPCs.", 0.25, 0.95, 0.45)
                    else
                        GameTooltip:AddLine("Complete (0 missing)!", 0.2, 1.0, 0.35)
                    end
                end
                bar.onClick = function()
                    PM.masterSelectedProf = pName
                    PM.masterSourceFilter = sKey
                    PM.masterShowDrill = true
                    PM.masterDrillPage = 1
                    PM._scrollToMasterDrill = true
                    PM:RefreshMasterMatrix()
                end
            end

            bindSourceBar(row.bars.vendor,  "vendor",  "Vendor Recipes",             stats.vendor)
            bindSourceBar(row.bars.trainer, "trainer", "Trainer Recipes",            stats.trainer)
            bindSourceBar(row.bars.quest,   "quest",   "Quest Recipes",              stats.quest)
            bindSourceBar(row.bars.drop,    "drop",    "World/Dungeon Drops",        stats.drop)
            bindSourceBar(row.bars.book,    "book",    "Profession Books & Manuals", stats.book)
            bindSourceBar(row.bars.camp,    "camp",    "Forever Camp Features",      stats.camp)

            local totPct = (pTotal > 0) and math.floor(((pKnown / pTotal) * 100) + 0.5) or 0
            if (not rowHasProf) or (pTotal <= 0) then
                -- ERR-105 Fix #4A & #4C: Render clean muted "--" whenever untrained or pTotal == 0 (never "0% (0/0)")!
                SetBarVisual(row.bars.total, 0, 0, 0, "|cff666666--|r")
            else
                SetBarVisual(row.bars.total, pKnown, pTotal, 0, string.format("|cffffffff%d%% (%d/%d)|r", totPct, pKnown, pTotal))
            end
            row.bars.total.onTip = function()
                GameTooltip:AddLine(string.format("|cff00aeff%s|r — %s", pName, (activeSrc == "ALL" and "Master Completion (All 6 Sources)" or (srcShortLabels[activeSrc] or activeSrc))))
                if not rowHasProf then
                    GameTooltip:AddLine(string.format("Not trained on %s. Click row (Show: All) to preview the %d %s recipes, or switch Char to All Roster.", tostring(evalCharName), pTotal, pName), 0.72, 0.78, 0.85, true)
                    if pOwned > 0 then
                        GameTooltip:AddLine(string.format("In Bags/Bank (Unlearned): |cff33dddd%d|r", pOwned), 0.75, 0.95, 1.0)
                    end
                    return
                end
                GameTooltip:AddLine(string.format("Total: |cff00ff00%d / %d|r (%d%%) • Remaining: |cffffd100%d|r", pKnown, pTotal, totPct, #pMissAll), 1, 1, 1)
                if pOwned > 0 then
                    GameTooltip:AddLine(string.format("In Bags/Bank (Unlearned): |cff33dddd%d|r", pOwned), 0.75, 0.95, 1.0)
                end
                GameTooltip:AddLine(string.format("  Vendors: %d/%d  |  Trainers: %d/%d  |  Quests: %d/%d", stats.vendor.k, stats.vendor.t, stats.trainer.k, stats.trainer.t, stats.quest.k, stats.quest.t), 0.85, 0.92, 1.0)
                GameTooltip:AddLine(string.format("  Drops: %d/%d  |  Books: %d/%d  |  Camp Features: %d/%d", stats.drop.k, stats.drop.t, stats.book.k, stats.book.t, stats.camp.k, stats.camp.t), 0.85, 0.92, 1.0)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Click to expand all 6 sources for " .. pName .. ".", 0.25, 0.95, 0.45)
            end
            row.bars.total.onClick = function()
                PM.masterSelectedProf = pName
                PM.masterSourceFilter = "ALL"
                PM.masterShowDrill = true
                PM.masterDrillPage = 1
                PM._scrollToMasterDrill = true
                PM:RefreshMasterMatrix()
            end

            row:Show()
            curY = curY + 36
        end

        -- Drill-Down Section (works for BOTH a specific profession AND "All Professions" across All 6 Sources or single source!)
        if PM.masterShowDrill then
            curY = curY + 6
            drillStartY = curY
            local dHdr = f.drillRows[1]
            if not dHdr then
                dHdr = CreateFrame("Button", nil, child)
                dHdr:SetHeight(24)
                local bg = dHdr:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(dHdr)
                dHdr.bg = bg
                local txt = dHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                txt:SetPoint("LEFT", dHdr, "LEFT", 8, 0)
                txt:SetPoint("RIGHT", dHdr, "RIGHT", -8, 0)
                txt:SetJustifyH("LEFT")
                dHdr.txt = txt
                f.drillRows[1] = dHdr
            end
            dHdr:ClearAllPoints()
            dHdr:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
            dHdr:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
            if dHdr.bg and dHdr.bg.SetColorTexture then dHdr.bg:SetColorTexture(0.06, 0.18, 0.36, 0.96) end
            local scopeLabel = PM.masterSelectedProf or "All Professions"
            local srcName = srcShortLabels[activeSrc] or "All Sources"
            local statusLabel = (activeStatus == "learned") and "Learned" or ((activeStatus == "all") and "All Recipes" or "Missing")
            local charScopeLbl = evalIsAllRoster and "All Roster" or tostring(evalCharName)
            dHdr.txt:SetText(string.format("|cffffd100%s — %s %s [%s] (%d)|r — |cff00ff00Click row to locate (header collapses)|r",
                scopeLabel, srcName, statusLabel, charScopeLbl, #drillList))
            dHdr:SetScript("OnClick", function()
                PM.masterShowDrill = false
                PM:RefreshMasterMatrix()
            end)
            dHdr._rec = nil
            dHdr:Show()
            curY = curY + 26

            if #drillList == 0 then
                local emptyRow = f.drillRows[2]
                if not emptyRow then
                    emptyRow = CreateFrame("Button", nil, child)
                    emptyRow:SetHeight(24)
                    local bg = emptyRow:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints(emptyRow)
                    emptyRow.bg = bg
                    local hl = emptyRow:CreateTexture(nil, "HIGHLIGHT")
                    hl:SetAllPoints(emptyRow)
                    if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.42, 0.78, 0.20) end
                    local txt = emptyRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    txt:SetPoint("LEFT", emptyRow, "LEFT", 12, 0)
                    txt:SetPoint("RIGHT", emptyRow, "RIGHT", -12, 0)
                    txt:SetJustifyH("LEFT")
                    emptyRow.txt = txt
                    f.drillRows[2] = emptyRow
                end
                emptyRow:ClearAllPoints()
                emptyRow:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                emptyRow:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                if emptyRow.bg and emptyRow.bg.SetColorTexture then emptyRow.bg:SetColorTexture(0.03, 0.12, 0.08, 0.65) end
                if activeStatus == "learned" then
                    if (not evalIsAllRoster) and PM.masterSelectedProf and ((tonumber(playerProfs[PM.masterSelectedProf]) or 0) <= 0) then
                        emptyRow.txt:SetText("|cffaaaaaaNo learned " .. tostring(PM.masterSelectedProf) .. " recipes — " .. tostring(evalCharName) .. " does not have " .. tostring(PM.masterSelectedProf) .. " trained.|r")
                    else
                        emptyRow.txt:SetText("|cffaaaaaaNo learned recipes recorded yet for " .. charScopeLbl .. " (" .. scopeLabel .. " / " .. srcName .. "). Open TradeSkill or sync Altoholic/Mastercraft.|r")
                    end
                else
                    emptyRow.txt:SetText("|cff00ff00Complete (0 " .. string.lower(statusLabel) .. " recipes for " .. charScopeLbl .. " — " .. scopeLabel .. " / " .. srcName .. ")!|r")
                end
                emptyRow._rec = nil
                emptyRow:SetScript("OnClick", nil)
                emptyRow:SetScript("OnEnter", nil)
                emptyRow:SetScript("OnLeave", nil)
                emptyRow:Show()
                curY = curY + 26
            else
                -- Paginated pooled drill-down (caps frame allocation to <= 60 rows per page + shared static handlers)
                local DRILL_PAGE_SIZE = 60
                local totalDrill = #drillList
                local totalDrillPages = math.max(1, math.ceil(totalDrill / DRILL_PAGE_SIZE))
                PM.masterDrillPage = math.max(1, math.min(totalDrillPages, tonumber(PM.masterDrillPage) or 1))
                local dStart = ((PM.masterDrillPage - 1) * DRILL_PAGE_SIZE) + 1
                local dEnd = math.min(totalDrill, dStart + DRILL_PAGE_SIZE - 1)

                if not PM._masterDrillOnClick then
                    PM._masterDrillOnClick = function(self)
                        if self._rec then LocateRecipeTarget(self._rec) end
                    end
                    PM._masterDrillOnEnter = function(self)
                        local r = self._rec
                        if not GameTooltip or type(r) ~= "table" then return end
                        C.ShowBlizzardItemTooltip(self, r.itemLink, r.itemID, PM.masterFrame, function(tt, hasBlizz)
                            if not hasBlizz then
                                tt:AddLine("|cff00aeff" .. tostring(r.name) .. "|r" .. tostring(self._bopTag or ""))
                            end
                            if r.prof then
                                tt:AddLine("Profession: |cffffd100" .. tostring(r.prof) .. "|r  |  Req Skill: " .. tostring(tonumber(r.reqSkill) or 0), 0.9, 0.95, 1.0)
                            end
                            tt:AddLine(string.format("Source: %s — |cffffd100%s|r", tostring(r.sourceLabel or ""), tostring(r.npc or "")), 1, 1, 1)
                            tt:AddLine("Location: |cff00aeff" .. tostring(self._locFull or "?") .. "|r", 0.85, 0.92, 1.0)
                            if r.event then
                                local evMsg = r.eventNote or ("Only available during " .. tostring(r.event))
                                tt:AddLine("|cffff77ff[Event: " .. tostring(r.event) .. "]|r " .. tostring(evMsg), 1.0, 0.55, 1.0, true)
                            end
                            if type(self._knownBy) == "table" and #self._knownBy > 0 then
                                tt:AddLine("Learned by: |cff00ff00" .. table.concat(self._knownBy, ", ") .. "|r", 0.72, 1.0, 0.72, true)
                            end
                            if type(self._statusNote) == "string" and self._statusNote ~= "" then
                                tt:AddLine("Status: |cffffd100" .. tostring(self._statusNote) .. "|r", 1.0, 0.85, 0.35, true)
                            end
                            if r.note then tt:AddLine("Note: " .. tostring(r.note), 0.85, 0.85, 0.85) end
                            tt:AddLine("Click to set map pin & highlight in Trainer Locator.", 0.25, 0.95, 0.45)
                        end)
                    end
                    PM._masterDrillOnLeave = function()
                        if GameTooltip then GameTooltip:Hide() end
                    end
                end

                local VRA = NS and NS.VendorRecipeAlert
                local slotIdx = 0
                for idx = dStart, dEnd do
                    local dWrap = drillList[idx]
                    local rec = (type(dWrap) == "table" and type(dWrap.rec) == "table") and dWrap.rec or dWrap
                    local rState = (type(dWrap) == "table" and dWrap.state) or "missing"
                    local rLocInfo = (type(dWrap) == "table" and dWrap.locInfo) or nil
                    local rNotTrained = (type(dWrap) == "table" and dWrap.notTrained == true) or false
                    local rKnownBy = (type(dWrap) == "table" and dWrap.knownBy) or nil
                    slotIdx = slotIdx + 1
                    local dRow = f.drillRows[slotIdx + 1]
                    if not dRow then
                        dRow = CreateFrame("Button", nil, child)
                        dRow:SetHeight(26)
                        local bg = dRow:CreateTexture(nil, "BACKGROUND")
                        bg:SetAllPoints(dRow)
                        dRow.bg = bg
                        local hl = dRow:CreateTexture(nil, "HIGHLIGHT")
                        hl:SetAllPoints(dRow)
                        if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.42, 0.78, 0.32) end
                        local txt = dRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        txt:SetPoint("LEFT", dRow, "LEFT", 12, 0)
                        txt:SetPoint("RIGHT", dRow, "RIGHT", -12, 0)
                        txt:SetHeight(22)
                        txt:SetJustifyH("LEFT")
                        txt:SetJustifyV("MIDDLE")
                        if txt.SetWordWrap then txt:SetWordWrap(false) end
                        SafeSetMaxLines(txt, 1)
                        dRow.txt = txt
                        f.drillRows[slotIdx + 1] = dRow
                    end
                    dRow:SetHeight(26)
                    dRow:ClearAllPoints()
                    dRow:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                    dRow:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                    if dRow.bg and dRow.bg.SetColorTexture then
                        ApplyRowStripeColor(dRow.bg, slotIdx % 2 == 0, false)
                    end
                    local srcCol = (rec.sourceType == "vendor" and "|cff66ccff[Vendor]|r")
                        or (rec.sourceType == "trainer" and "|cff00ff00[Trainer]|r")
                        or (rec.sourceType == "quest" and "|cffffd100[Quest]|r")
                        or (rec.sourceType == "book" and "|cff33dddd[Book]|r")
                        or (rec.sourceType == "camp" and "|cff44dd88[Camp]|r")
                        or "|cffff77cc[Drop]|r"
                    local stBadge
                    if rState == "known" then
                        stBadge = "|cff00ff00[Learned]|r "
                    elseif rState == "owned" then
                        stBadge = "|cff33dddd[In Bag/Bank - Unlearned]|r " .. (rNotTrained and "|cff888888[Not Trained]|r " or "")
                    elseif rNotTrained then
                        stBadge = "|cff888888[Not Trained]|r "
                    elseif rLocInfo == "Gift Quest Done (Scroll Not Learned)" then
                        stBadge = "|cffffaa44[Gift Quest Done]|r "
                    elseif rLocInfo == "Quest Done (Scroll Unlearned)" then
                        stBadge = "|cffffaa44[Quest Done - Unlearned]|r "
                    elseif activeStatus == "all" then
                        stBadge = "|cffffd100[Missing]|r "
                    else
                        stBadge = ""
                    end
                    local profPrefix = (PM.masterSelectedProf == nil and rec.prof) and ("|cff88bbff[" .. tostring(rec.prof) .. "]|r ") or ""
                    local bopTag = (rec.bop == true) and " |cffff4444[BoP]|r" or ""
                    local evTag = (type(rec.event) == "string" and rec.event ~= "") and (" |cffff77ff[Event: " .. rec.event .. "]|r") or ""
                    local knownSuffix = ""
                    if evalIsAllRoster and type(rKnownBy) == "table" and #rKnownBy > 0 then
                        local kShort = (#rKnownBy <= 2) and table.concat(rKnownBy, ", ") or (tostring(rKnownBy[1]) .. " +" .. tostring(#rKnownBy - 1))
                        knownSuffix = " |cff00ff88[" .. kShort .. "]|r"
                    end
                    local locFull = (VRA and type(VRA.FormatLocationLabel) == "function")
                        and VRA:FormatLocationLabel(rec.subzone, rec.zone, rec.x, rec.y)
                        or (tostring(rec.zone or "?") .. ((rec.x and rec.y) and string.format(" (%.1f, %.1f)", rec.x, rec.y) or ""))
                    dRow._rec = rec
                    dRow._bopTag = bopTag
                    dRow._locFull = locFull
                    dRow._knownBy = rKnownBy
                    dRow._statusNote = (rState == "owned" and ("In " .. tostring(rLocInfo or "Bag/Bank") .. " (Unlearned)")) or rLocInfo or nil
                    dRow.txt:SetText(string.format("%s%s %s|cffffffff%s|r%s%s |cffaaaaaa(Req %d)|r  —  |cffffd100%s|r (%s)%s",
                        stBadge, srcCol, profPrefix, tostring(rec.name), bopTag, evTag, tonumber(rec.reqSkill) or 0, tostring(rec.npc or "?"), locFull, knownSuffix))
                    dRow:SetScript("OnClick", PM._masterDrillOnClick)
                    dRow:SetScript("OnEnter", PM._masterDrillOnEnter)
                    dRow:SetScript("OnLeave", PM._masterDrillOnLeave)
                    dRow:Show()
                    curY = curY + 27
                end

                if totalDrillPages > 1 then
                    if not f.drillPager then
                        local pg = CreateFrame("Frame", nil, child)
                        pg:SetHeight(26)
                        local pBg = pg:CreateTexture(nil, "BACKGROUND")
                        pBg:SetAllPoints(pg)
                        if pBg.SetColorTexture then pBg:SetColorTexture(0.05, 0.14, 0.28, 0.90) end
                        local prevB = CreateFrame("Button", nil, pg, "UIPanelButtonTemplate")
                        prevB:SetSize(92, 20)
                        prevB:SetPoint("LEFT", pg, "LEFT", 10, 0)
                        FitBtnText(prevB, "< Prev 60", 4)
                        prevB:SetScript("OnClick", function()
                            PM.masterDrillPage = math.max(1, (PM.masterDrillPage or 1) - 1)
                            PM:RefreshMasterMatrix()
                        end)
                        local nextB = CreateFrame("Button", nil, pg, "UIPanelButtonTemplate")
                        nextB:SetSize(92, 20)
                        nextB:SetPoint("RIGHT", pg, "RIGHT", -10, 0)
                        FitBtnText(nextB, "Next 60 >", 4)
                        nextB:SetScript("OnClick", function()
                            PM.masterDrillPage = (PM.masterDrillPage or 1) + 1
                            PM:RefreshMasterMatrix()
                        end)
                        local infoFS = pg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                        infoFS:SetPoint("LEFT", prevB, "RIGHT", 8, 0)
                        infoFS:SetPoint("RIGHT", nextB, "LEFT", -8, 0)
                        infoFS:SetJustifyH("CENTER")
                        pg.prevB = prevB
                        pg.nextB = nextB
                        pg.infoFS = infoFS
                        f.drillPager = pg
                    end
                    local pg = f.drillPager
                    pg:ClearAllPoints()
                    pg:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                    pg:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                    pg.prevB:SetScript("OnClick", function()
                        PM.masterDrillPage = math.max(1, (PM.masterDrillPage or 1) - 1)
                        PM._scrollToMasterDrill = true
                        PM:RefreshMasterMatrix()
                    end)
                    pg.nextB:SetScript("OnClick", function()
                        PM.masterDrillPage = (PM.masterDrillPage or 1) + 1
                        PM._scrollToMasterDrill = true
                        PM:RefreshMasterMatrix()
                    end)
                    pg.infoFS:SetText(string.format("|cffffd100Showing %d–%d of %d missing recipes (Page %d / %d)|r",
                        dStart, dEnd, totalDrill, PM.masterDrillPage, totalDrillPages))
                    if PM.masterDrillPage > 1 then pg.prevB:Enable() else pg.prevB:Disable() end
                    if PM.masterDrillPage < totalDrillPages then pg.nextB:Enable() else pg.nextB:Disable() end
                    pg:Show()
                    curY = curY + 28
                end
            end
        end

        f.subtitle:SetText(string.format("%s (%s) — %s | Mode: %s (%s).",
            NS:GetDisplayRealmName(realm), tostring(faction), tostring(evalIsAllRoster and "All Roster" or evalCharName),
            (PM.masterSelectedProf or (evalIsAllRoster and "All Profs Overview" or "Trained Profs Overview")), (srcShortLabels[activeSrc] or "All 6 Sources")))
        f.footTxt:SetText(string.format("|cff00ff00%d / %d Known (%d%%)|r • |cffffd100%d Remaining|r (%s)",
            grandKnown, grandTotal, grandPct, grandRemaining, srcShortLabels[activeSrc] or "All 6 Sources"))
    else
        -- ACROSS ROSTER VIEW (4-column two-line full-contrast character headers; respects active source filter)
        local chars = GetRosterCharsList()
        if type(chars) ~= "table" then chars = {} end
        local perPage = 4
        local totalPages = math.max(1, math.ceil(#chars / perPage))
        if (PM.masterCharPage or 1) > totalPages then PM.masterCharPage = totalPages end
        if (PM.masterCharPage or 1) < 1 then PM.masterCharPage = 1 end

        f.pageLbl:SetText(string.format("Alts %d/%d", PM.masterCharPage, totalPages))
        if PM.masterCharPage > 1 then f.prevAltBtn:Enable() else f.prevAltBtn:Disable() end
        if PM.masterCharPage < totalPages then f.nextAltBtn:Enable() else f.nextAltBtn:Disable() end

        local pageChars = {}
        local startIdx = ((PM.masterCharPage - 1) * perPage) + 1
        for col = 1, perPage do
            local ch = chars[startIdx + col - 1]
            local hdr = f.rosterHeaders and f.rosterHeaders[col] or nil
            if type(ch) == "table" and ch.name and hdr then
                local profs = GetCharacterAllProfessionsSafe(ch, ch.name)
                local first, second = SplitFirstSecondName(ch.name)
                local cHex = GetClassHex(ch.class)
                hdr.top:ClearAllPoints()
                local topY = (second ~= "") and -3 or -9
                hdr.top:SetPoint("TOPLEFT", hdr.box, "TOPLEFT", 2, topY)
                hdr.top:SetPoint("TOPRIGHT", hdr.box, "TOPRIGHT", -2, topY)
                FitHeaderFont(hdr.top, string.format("|c%s%s|r", cHex, first), 112, 11)
                if second ~= "" then
                    FitHeaderFont(hdr.second, string.format("|c%s%s|r", cHex, second), 112, 10.5)
                else
                    hdr.second:SetText("")
                end
                FitHeaderFont(hdr.sub, string.format("Lv %d", tonumber(ch.level) or 1), 112, 9.5)
                hdr.box:SetScript("OnClick", function()
                    if PM.masterRosterSelectedChar == ch.name and PM.masterSelectedProf == nil and PM.masterShowDrill then
                        PM.masterRosterSelectedChar = nil
                        PM.masterShowDrill = false
                    else
                        PM.masterRosterSelectedChar = ch.name
                        PM.masterSelectedProf = nil
                        PM.masterShowDrill = true
                        PM.masterRosterDrillPage = 1
                        PM._scrollToMasterDrill = true
                    end
                    PM:RefreshMasterMatrix()
                end)
                hdr.box:SetScript("OnEnter", function(self)
                    if not GameTooltip then return end
                    AnchorTooltipOutside(self, PM.masterFrame)
                    GameTooltip:ClearLines()
                    GameTooltip:AddLine(string.format("|c%s%s|r (Lv %d)", cHex, tostring(ch.name), tonumber(ch.level) or 1))
                    GameTooltip:AddLine("Click character header to drill all learned professions for this alt.", 0.25, 0.95, 0.45, true)
                    GameTooltip:Show()
                end)
                hdr.box:SetScript("OnLeave", function()
                    if GameTooltip then GameTooltip:Hide() end
                end)
                pageChars[col] = { info = ch, profs = profs }
            elseif hdr then
                hdr.top:SetText("")
                hdr.second:SetText("")
                hdr.sub:SetText("")
                hdr.box:SetScript("OnClick", nil)
                hdr.box:SetScript("OnEnter", nil)
                hdr.box:SetScript("OnLeave", nil)
                pageChars[col] = nil
            end
        end

        for rowIdx, pName in ipairs(TRACKED_PROFS) do
            local pData = byProf[pName]
            local rawRecs = (type(pData) == "table" and type(pData.recipes) == "table") and pData.recipes or {}
            local filteredRecs = {}
            for _, rec in ipairs(rawRecs) do
                if type(rec) == "table" and (activeSrc == "ALL" or (rec.sourceType or "vendor") == activeSrc) then
                    table.insert(filteredRecs, rec)
                end
            end

            local row = f.rosterRows[rowIdx]
            if not row then
                row = CreateFrame("Button", nil, child)
                row:SetHeight(36)
                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                row.bg = bg
                local hl = row:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints(row)
                if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.42, 0.78, 0.22) end
                local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                lbl:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
                lbl:SetWidth(212)
                lbl:SetJustifyH("LEFT")
                row.lbl = lbl
                local subL = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                subL:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -2)
                subL:SetWidth(212)
                subL:SetJustifyH("LEFT")
                row.subL = subL
                row.bars = {}
                for col = 1, 4 do
                    local pb = CreateMiniProgressBar(row, 114, 20, PM.masterFrame)
                    pb:SetPoint("LEFT", row, "LEFT", 230 + (col - 1) * 122, 0)
                    row.bars[col] = pb
                end
                f.rosterRows[rowIdx] = row
            end

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
            row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
            local isSelRow = PM.masterShowDrill and (PM.masterSelectedProf == pName)
            if row.bg and row.bg.SetColorTexture then
                ApplyRowStripeColor(row.bg, rowIdx % 2 == 0, isSelRow)
            end
            local selMark = isSelRow and "|cff00ff00> |r" or ""
            row.lbl:SetText(selMark .. "|cffffd100" .. pName .. "|r")
            local cnts = (type(pData) == "table" and type(pData.counts) == "table") and pData.counts or { vendor = 0, trainer = 0, quest = 0, drop = 0, book = 0, camp = 0 }
            row.subL:SetText(string.format("|cffaaaaaa%d tracked (V:%d T:%d Q:%d D:%d B:%d C:%d)|r",
                #filteredRecs, cnts.vendor or 0, cnts.trainer or 0, cnts.quest or 0, cnts.drop or 0, cnts.book or 0, cnts.camp or 0))
            row:SetScript("OnClick", function()
                if PM.masterSelectedProf == pName and PM.masterRosterSelectedChar == nil and PM.masterShowDrill then
                    PM.masterSelectedProf = nil
                    PM.masterShowDrill = false
                else
                    PM.masterSelectedProf = pName
                    PM.masterRosterSelectedChar = nil
                    PM.masterShowDrill = true
                    PM.masterRosterDrillPage = 1
                    PM._scrollToMasterDrill = true
                end
                PM:RefreshMasterMatrix()
            end)

            for col = 1, 4 do
                local pc = pageChars[col]
                if pc then
                    row.bars[col]:Show()
                    local hasProf = ((tonumber(pc.profs[pName]) or 0) >= 1)
                    if not hasProf then
                        SetBarVisual(row.bars[col], 0, 0, 0, "|cff666666--|r")
                        row.bars[col].onTip = function()
                            GameTooltip:AddLine(string.format("|cff00aeff%s|r — %s", pc.info.name, pName))
                            GameTooltip:AddLine("Character does not have " .. pName .. " learned.", 0.72, 0.78, 0.85)
                        end
                        row.bars[col].onClick = nil
                    else
                        local kn, own, tot = 0, 0, #filteredRecs
                        local firstMiss = nil
                        local sCounts = {
                            vendor  = { k = 0, t = 0 },
                            trainer = { k = 0, t = 0 },
                            quest   = { k = 0, t = 0 },
                            drop    = { k = 0, t = 0 },
                            book    = { k = 0, t = 0 },
                            camp    = { k = 0, t = 0 },
                        }
                        for _, rec in ipairs(filteredRecs) do
                            local sKey = rec.sourceType or "vendor"
                            local sc = sCounts[sKey] or sCounts.vendor
                            sc.t = sc.t + 1
                            local st = PM:GetRecipeStatusForChar(pc.info.name, rec)
                            if st == "known" then
                                kn = kn + 1
                                sc.k = sc.k + 1
                            elseif st == "owned" then
                                own = own + 1
                            elseif not firstMiss then
                                firstMiss = rec
                            end
                        end
                        local miss = math.max(0, tot - kn)
                        local pct = (tot > 0) and math.floor(((kn / tot) * 100) + 0.5) or 0
                        local barLbl
                        if tot <= 0 then
                            barLbl = "|cff666666--|r"
                        elseif activeStatus == "missing" then
                            barLbl = string.format("|cffffd100%d miss (%d%%)|r", miss, pct)
                        elseif activeStatus == "learned" then
                            barLbl = string.format("|cff00ff00%d learned (%d%%)|r", kn, pct)
                        else
                            barLbl = string.format("|cffffffff%d%% (%d/%d)|r", pct, kn, tot)
                        end
                        SetBarVisual(row.bars[col], kn, tot, 0, barLbl)
                        row.bars[col].onTip = function()
                            GameTooltip:AddLine(string.format("|cff00aeff%s|r — |cffffd100%s|r (Skill %d)", pc.info.name, pName, tonumber(pc.profs[pName]) or 1))
                            GameTooltip:AddLine(string.format("%s Mastery: |cff00ff00%d / %d|r (%d%%) | Missing: |cffffd100%d|r", (srcShortLabels[activeSrc] or "All Sources"), kn, tot, pct, miss), 1, 1, 1)
                            if own > 0 then
                                GameTooltip:AddLine(string.format("In Bags/Bank (Unlearned): |cff33dddd%d|r", own), 0.75, 0.95, 1.0)
                            end
                            GameTooltip:AddLine(string.format("  V: %d/%d  |  T: %d/%d  |  Q: %d/%d  |  D: %d/%d  |  B: %d/%d  |  C: %d/%d",
                                sCounts.vendor.k, sCounts.vendor.t, sCounts.trainer.k, sCounts.trainer.t,
                                sCounts.quest.k, sCounts.quest.t, sCounts.drop.k, sCounts.drop.t,
                                sCounts.book.k, sCounts.book.t, sCounts.camp.k, sCounts.camp.t), 0.85, 0.92, 1.0)
                            if firstMiss then
                                GameTooltip:AddLine("Next Missing: |cffffd100" .. tostring(firstMiss.name) .. "|r (" .. tostring(firstMiss.npc or "?") .. ")", 1, 0.92, 0.7)
                            else
                                GameTooltip:AddLine("Complete (0 missing)!", 0.2, 1.0, 0.35)
                            end
                            GameTooltip:AddLine(" ")
                            GameTooltip:AddLine("Click to open Roster Drill-Down breakdown & click-to-pin list.", 0.25, 0.95, 0.45)
                        end
                        row.bars[col].onClick = function()
                            if PM.masterShowDrill and PM.masterSelectedProf == pName and PM.masterRosterSelectedChar == pc.info.name then
                                PM.masterShowDrill = false
                                PM.masterRosterSelectedChar = nil
                            else
                                PM.masterSelectedProf = pName
                                PM.masterRosterSelectedChar = pc.info.name
                                PM.masterShowDrill = true
                                PM.masterRosterDrillPage = 1
                                PM._scrollToMasterDrill = true
                            end
                            PM:RefreshMasterMatrix()
                        end
                    end
                else
                    row.bars[col]:Hide()
                end
            end

            row:Show()
            curY = curY + 38
        end

        -- FU-029 / ERR-014: Across Roster Drill-Down Panel (per-character source counts + paginated missing recipe/book items w/ click-to-pin)
        if PM.masterShowDrill then
            curY = curY + 6
            drillStartY = curY
            local drillSlot = 0
            local function acquireDrillRow(height)
                drillSlot = drillSlot + 1
                local dr = f.drillRows[drillSlot]
                if not dr then
                    dr = CreateFrame("Button", nil, child)
                    local bg = dr:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints(dr)
                    dr.bg = bg
                    local hl = dr:CreateTexture(nil, "HIGHLIGHT")
                    hl:SetAllPoints(dr)
                    if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.42, 0.78, 0.30) end
                    local txt = dr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    txt:SetPoint("LEFT", dr, "LEFT", 10, 0)
                    txt:SetPoint("RIGHT", dr, "RIGHT", -10, 0)
                    txt:SetJustifyH("LEFT")
                    if txt.SetWordWrap then txt:SetWordWrap(false) end
                    SafeSetMaxLines(txt, 1)
                    dr.txt = txt
                    f.drillRows[drillSlot] = dr
                end
                dr:SetHeight(height or 24)
                dr:ClearAllPoints()
                dr:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                dr:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                dr._rec = nil
                dr._knownBy = nil
                dr._neededBy = nil
                dr._statusNote = nil
                dr:SetScript("OnClick", nil)
                dr:SetScript("OnEnter", nil)
                dr:SetScript("OnLeave", nil)
                return dr
            end

            local targetProfs = PM.masterSelectedProf and { PM.masterSelectedProf } or TRACKED_PROFS
            local targetChars = {}
            for _, ch in ipairs(chars) do
                if type(ch) == "table" and ch.name then
                    if (not PM.masterRosterSelectedChar) or (ch.name == PM.masterRosterSelectedChar) then
                        table.insert(targetChars, { info = ch, profs = GetCharacterAllProfessionsSafe(ch, ch.name) })
                    end
                end
            end

            local charBreakdowns = {}
            local missingOrder = {}
            local missingByKey = {}
            local learnedOrder = {}
            local learnedByKey = {}
            local allOrder = {}
            local allByKey = {}

            for _, tc in ipairs(targetChars) do
                local cb = {
                    name = tc.info.name,
                    class = tc.info.class,
                    level = tonumber(tc.info.level) or 1,
                    matchedProfs = {},
                    vendor  = { k = 0, t = 0 },
                    trainer = { k = 0, t = 0 },
                    quest   = { k = 0, t = 0 },
                    drop    = { k = 0, t = 0 },
                    book    = { k = 0, t = 0 },
                    camp    = { k = 0, t = 0 },
                    known = 0, owned = 0, total = 0, missing = 0,
                }
                for _, pName in ipairs(targetProfs) do
                    local sk = tonumber(tc.profs[pName]) or 0
                    if sk >= 1 then
                        table.insert(cb.matchedProfs, string.format("%s %d", pName, sk))
                        local pData = byProf[pName]
                        local rawRecs = (type(pData) == "table" and type(pData.recipes) == "table") and pData.recipes or {}
                        for _, rec in ipairs(rawRecs) do
                            local sKey = rec.sourceType or "vendor"
                            if type(rec) == "table" and (activeSrc == "ALL" or sKey == activeSrc) then
                                local bucket = cb[sKey] or cb.vendor
                                bucket.t = bucket.t + 1
                                cb.total = cb.total + 1
                                local mk = tostring(rec.itemID or rec.key or rec.name) .. "::" .. tostring(pName) .. "::" .. tostring(sKey)
                                local allEnt = allByKey[mk]
                                if not allEnt then
                                    allEnt = { rec = rec, prof = pName, knownBy = {}, neededBy = {} }
                                    allByKey[mk] = allEnt
                                    table.insert(allOrder, allEnt)
                                end
                                local st = PM:GetRecipeStatusForChar(tc.info.name, rec)
                                if st == "known" then
                                    bucket.k = bucket.k + 1
                                    cb.known = cb.known + 1
                                    table.insert(allEnt.knownBy, tc.info.name)
                                    local lEnt = learnedByKey[mk]
                                    if not lEnt then
                                        lEnt = { rec = rec, prof = pName, knownBy = {}, neededBy = {} }
                                        learnedByKey[mk] = lEnt
                                        table.insert(learnedOrder, lEnt)
                                    end
                                    table.insert(lEnt.knownBy, tc.info.name)
                                elseif st == "owned" then
                                    -- ERR-105 Fix #3: Unlearned scroll in bag/bank stays in Missing/All (never inflates Learned or %)
                                    cb.owned = cb.owned + 1
                                    cb.missing = cb.missing + 1
                                    local ownTag = tc.info.name .. " (In Bag/Bank - Unlearned)"
                                    table.insert(allEnt.neededBy, ownTag)
                                    local entry = missingByKey[mk]
                                    if not entry then
                                        entry = { rec = rec, prof = pName, knownBy = {}, neededBy = {}, hasOwned = true }
                                        missingByKey[mk] = entry
                                        table.insert(missingOrder, entry)
                                    else
                                        entry.hasOwned = true
                                    end
                                    table.insert(entry.neededBy, ownTag)
                                else
                                    cb.missing = cb.missing + 1
                                    table.insert(allEnt.neededBy, tc.info.name)
                                    local entry = missingByKey[mk]
                                    if not entry then
                                        entry = { rec = rec, prof = pName, knownBy = {}, neededBy = {} }
                                        missingByKey[mk] = entry
                                        table.insert(missingOrder, entry)
                                    end
                                    table.insert(entry.neededBy, tc.info.name)
                                end
                            end
                        end
                    end
                end
                if #cb.matchedProfs > 0 then
                    table.insert(charBreakdowns, cb)
                end
            end

            local displayOrder = (activeStatus == "learned") and learnedOrder or ((activeStatus == "all") and allOrder or missingOrder)
            local statusWord = (activeStatus == "learned") and "Learned" or ((activeStatus == "all") and "All" or "Missing")
            local scopeProf = PM.masterSelectedProf or "All Professions"
            local scopeChar = PM.masterRosterSelectedChar or ("All Roster (" .. tostring(#charBreakdowns) .. " Alts)")
            local srcTitle = srcShortLabels[activeSrc] or "All Sources"

            local hdrRow = acquireDrillRow(26)
            if hdrRow.bg and hdrRow.bg.SetColorTexture then hdrRow.bg:SetColorTexture(0.06, 0.18, 0.36, 0.96) end
            hdrRow.txt:SetText(string.format("|cffffd100Roster Drill: %s — %s (%s)|r |cff00ff00[%d %s • Click to collapse]|r",
                scopeProf, scopeChar, srcTitle, #displayOrder, statusWord))
            hdrRow:SetScript("OnClick", function()
                PM.masterShowDrill = false
                PM:RefreshMasterMatrix()
            end)
            hdrRow:Show()
            curY = curY + 28

            -- Per-Character Breakdown Summary Rows
            if #charBreakdowns == 0 then
                local emptyChar = acquireDrillRow(24)
                if emptyChar.bg and emptyChar.bg.SetColorTexture then emptyChar.bg:SetColorTexture(0.08, 0.10, 0.16, 0.72) end
                emptyChar.txt:SetText("|cffaaaaaaNo characters in your roster currently have " .. scopeProf .. " learned.|r")
                emptyChar:Show()
                curY = curY + 26
            else
                for cIdx, cb in ipairs(charBreakdowns) do
                    local cRow = acquireDrillRow(24)
                    local isPickedChar = (PM.masterRosterSelectedChar == cb.name)
                    if cRow.bg and cRow.bg.SetColorTexture then
                        ApplyRowStripeColor(cRow.bg, cIdx % 2 == 0, isPickedChar)
                    end
                    local cHex = GetClassHex(cb.class)
                    local pct = (cb.total > 0) and math.floor(((cb.known / cb.total) * 100) + 0.5) or 0
                    local mark = isPickedChar and "|cff00ff00* |r" or "  "
                    cRow.txt:SetText(string.format(
                        "%s|c%s%s|r |cffaaaaaa(Lv%d)|r — |cff00ff00%d%%|r |cff88ccff[V:%d/%d T:%d/%d Q:%d/%d D:%d/%d B:%d/%d C:%d/%d]|r • |cffffd100%d missing|r",
                        mark, cHex, tostring(cb.name), cb.level, pct,
                        cb.vendor.k, cb.vendor.t, cb.trainer.k, cb.trainer.t,
                        cb.quest.k, cb.quest.t, cb.drop.k, cb.drop.t,
                        cb.book.k, cb.book.t, cb.camp.k, cb.camp.t, cb.missing))
                    cRow:SetScript("OnClick", function()
                        if PM.masterRosterSelectedChar == cb.name then
                            PM.masterRosterSelectedChar = nil
                        else
                            PM.masterRosterSelectedChar = cb.name
                        end
                        PM:RefreshMasterMatrix()
                    end)
                    cRow:SetScript("OnEnter", function(self)
                        if not GameTooltip then return end
                        AnchorTooltipOutside(self, PM.masterFrame)
                        GameTooltip:ClearLines()
                        GameTooltip:AddLine(string.format("|c%s%s|r — Per-Source Breakdown", cHex, tostring(cb.name)))
                        GameTooltip:AddLine("Learned: " .. table.concat(cb.matchedProfs, ", "), 0.85, 0.92, 1.0, true)
                        GameTooltip:AddLine(string.format("Vendors: %d/%d  |  Trainers: %d/%d  |  Quests: %d/%d", cb.vendor.k, cb.vendor.t, cb.trainer.k, cb.trainer.t, cb.quest.k, cb.quest.t), 1, 1, 1)
                        GameTooltip:AddLine(string.format("Drops: %d/%d  |  Books: %d/%d  |  Camp: %d/%d  |  Missing: |cffffd100%d|r", cb.drop.k, cb.drop.t, cb.book.k, cb.book.t, cb.camp.k, cb.camp.t, cb.missing), 1, 1, 1)
                        if (cb.owned or 0) > 0 then
                            GameTooltip:AddLine(string.format("In Bags/Bank (Unlearned): |cff33dddd%d|r", cb.owned), 0.75, 0.95, 1.0)
                        end
                        GameTooltip:AddLine("Click to filter missing items to this character (click again for all alts).", 0.25, 0.95, 0.45, true)
                        GameTooltip:Show()
                    end)
                    cRow:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
                    cRow:Show()
                    curY = curY + 25
                end

                -- Filtered Recipes & Books List (Learned / Missing / All — Paginated & Pooled, Click-to-Pin)
                if #displayOrder == 0 then
                    local doneRow = acquireDrillRow(24)
                    if doneRow.bg and doneRow.bg.SetColorTexture then doneRow.bg:SetColorTexture(0.03, 0.14, 0.08, 0.72) end
                    doneRow.txt:SetText("|cff00ff000 " .. string.lower(statusWord) .. " recipes/books across " .. scopeChar .. " (" .. scopeProf .. " / " .. srcTitle .. ").|r")
                    doneRow:Show()
                    curY = curY + 26
                else
                    local DRILL_PAGE_SIZE = 60
                    local totalMiss = #displayOrder
                    local totalMissPages = math.max(1, math.ceil(totalMiss / DRILL_PAGE_SIZE))
                    PM.masterRosterDrillPage = math.max(1, math.min(totalMissPages, tonumber(PM.masterRosterDrillPage) or 1))
                    local rStart = ((PM.masterRosterDrillPage - 1) * DRILL_PAGE_SIZE) + 1
                    local rEnd = math.min(totalMiss, rStart + DRILL_PAGE_SIZE - 1)

                    if not PM._rosterDrillOnClick then
                        PM._rosterDrillOnClick = function(self)
                            if self._rec then LocateRecipeTarget(self._rec) end
                        end
                        PM._rosterDrillOnEnter = function(self)
                            local r = self._rec
                            if not GameTooltip or type(r) ~= "table" then return end
                            C.ShowBlizzardItemTooltip(self, r.itemLink, r.itemID, PM.masterFrame, function(tt, hasBlizz)
                                if not hasBlizz then
                                    tt:AddLine("|cff00aeff" .. tostring(r.name) .. "|r" .. tostring(self._bopTag or ""))
                                end
                                tt:AddLine("Profession: |cffffd100" .. tostring(r.prof or self._profFallback or "?") .. "|r  |  Req Skill: " .. tostring(tonumber(r.reqSkill) or 0), 0.9, 0.95, 1.0)
                                tt:AddLine("Source: |cffffffff" .. tostring(r.npc or "?") .. "|r", 1, 1, 1)
                                tt:AddLine("Location: |cff00aeff" .. tostring(self._locFull or "?") .. "|r", 0.85, 0.92, 1.0)
                                if type(self._knownBy) == "table" and #self._knownBy > 0 then
                                    tt:AddLine("Learned by: |cff00ff00" .. table.concat(self._knownBy, ", ") .. "|r", 0.72, 1.0, 0.72, true)
                                end
                                if type(self._neededBy) == "table" and #self._neededBy > 0 then
                                    tt:AddLine("Needed by: |cffffd100" .. table.concat(self._neededBy, ", ") .. "|r", 1, 0.95, 0.78, true)
                                end
                                if r.event then
                                    local evMsg = r.eventNote or ("Only available during " .. tostring(r.event))
                                    tt:AddLine("|cffff77ff[Event: " .. tostring(r.event) .. "]|r " .. tostring(evMsg), 1.0, 0.55, 1.0, true)
                                end
                                if r.note then tt:AddLine("Note: " .. tostring(r.note), 0.85, 0.85, 0.85, true) end
                                tt:AddLine("Click to pin NPC / farming zone on map.", 0.25, 0.95, 0.45)
                            end)
                        end
                        PM._rosterDrillOnLeave = function()
                            if GameTooltip then GameTooltip:Hide() end
                        end
                    end

                    local VRA = NS and NS.VendorRecipeAlert
                    for mIdx = rStart, rEnd do
                        local mEntry = displayOrder[mIdx]
                        local rec = mEntry.rec
                        local mRow = acquireDrillRow(26)
                        if mRow.bg and mRow.bg.SetColorTexture then
                            ApplyRowStripeColor(mRow.bg, mIdx % 2 == 0, false)
                        end
                        local srcCol = (rec.sourceType == "vendor" and "|cff66ccff[Vendor]|r")
                            or (rec.sourceType == "trainer" and "|cff00ff00[Trainer]|r")
                            or (rec.sourceType == "quest" and "|cffffd100[Quest]|r")
                            or (rec.sourceType == "book" and "|cff33dddd[Book]|r")
                            or (rec.sourceType == "camp" and "|cff44dd88[Camp]|r")
                            or "|cffff77cc[Drop]|r"
                        local profPrefix = (PM.masterSelectedProf == nil and rec.prof) and ("|cff88bbff[" .. tostring(rec.prof) .. "]|r ") or ""
                        local bopTag = (rec.bop == true) and " |cffff4444[BoP]|r" or ""
                        local evTag = (type(rec.event) == "string" and rec.event ~= "") and (" |cffff77ff[Event: " .. rec.event .. "]|r") or ""
                        local locFull = (VRA and type(VRA.FormatLocationLabel) == "function")
                            and VRA:FormatLocationLabel(rec.subzone, rec.zone, rec.x, rec.y)
                            or (tostring(rec.zone or "?") .. ((rec.x and rec.y) and string.format(" (%.1f, %.1f)", rec.x, rec.y) or ""))
                        local kbList = type(mEntry.knownBy) == "table" and mEntry.knownBy or {}
                        local nbList = type(mEntry.neededBy) == "table" and mEntry.neededBy or {}
                        local tagStr
                        local stPrefix = ""
                        if activeStatus == "learned" or (#kbList > 0 and #nbList == 0) then
                            stPrefix = "|cff00ff00[Learned]|r "
                            local kShort = (#kbList <= 2) and table.concat(kbList, ", ") or (tostring(kbList[1]) .. " +" .. tostring(#kbList - 1))
                            tagStr = "|cff00ff88[Known: " .. kShort .. "]|r"
                        elseif activeStatus == "all" and #kbList > 0 and #nbList > 0 then
                            stPrefix = "|cff88ccff[Partial]|r "
                            local kShort = (#kbList == 1) and tostring(kbList[1]) or (tostring(#kbList) .. " known")
                            tagStr = "|cff00ff88[" .. kShort .. "]|r |cffffd100[" .. tostring(#nbList) .. " need]|r"
                        else
                            if activeStatus == "all" then stPrefix = "|cffffd100[Missing]|r " end
                            local nShort = (#nbList <= 2) and table.concat(nbList, ", ") or (tostring(nbList[1]) .. " +" .. tostring(#nbList - 1))
                            tagStr = "|cff88ccff[" .. nShort .. "]|r"
                        end
                        mRow._rec = rec
                        mRow._bopTag = bopTag
                        mRow._locFull = locFull
                        mRow._profFallback = mEntry.prof
                        mRow._knownBy = kbList
                        mRow._neededBy = nbList
                        mRow.txt:SetText(string.format("%s%s %s|cffffffff%s|r%s%s — |cffffd100%s|r (%s) %s",
                            stPrefix, srcCol, profPrefix, tostring(rec.name), bopTag, evTag, tostring(rec.npc or "?"), locFull, tagStr))
                        mRow:SetScript("OnClick", PM._rosterDrillOnClick)
                        mRow:SetScript("OnEnter", PM._rosterDrillOnEnter)
                        mRow:SetScript("OnLeave", PM._rosterDrillOnLeave)
                        mRow:Show()
                        curY = curY + 27
                    end

                    if totalMissPages > 1 then
                        if not f.drillPager then
                            local pg = CreateFrame("Frame", nil, child)
                            pg:SetHeight(26)
                            local pBg = pg:CreateTexture(nil, "BACKGROUND")
                            pBg:SetAllPoints(pg)
                            if pBg.SetColorTexture then pBg:SetColorTexture(0.05, 0.14, 0.28, 0.90) end
                            local prevB = CreateFrame("Button", nil, pg, "UIPanelButtonTemplate")
                            prevB:SetSize(92, 20)
                            prevB:SetPoint("LEFT", pg, "LEFT", 10, 0)
                            FitBtnText(prevB, "< Prev 60", 4)
                            local nextB = CreateFrame("Button", nil, pg, "UIPanelButtonTemplate")
                            nextB:SetSize(92, 20)
                            nextB:SetPoint("RIGHT", pg, "RIGHT", -10, 0)
                            FitBtnText(nextB, "Next 60 >", 4)
                            local infoFS = pg:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                            infoFS:SetPoint("LEFT", prevB, "RIGHT", 8, 0)
                            infoFS:SetPoint("RIGHT", nextB, "LEFT", -8, 0)
                            infoFS:SetJustifyH("CENTER")
                            pg.prevB = prevB
                            pg.nextB = nextB
                            pg.infoFS = infoFS
                            f.drillPager = pg
                        end
                        local pg = f.drillPager
                        pg:ClearAllPoints()
                        pg:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                        pg:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                        pg.prevB:SetScript("OnClick", function()
                            PM.masterRosterDrillPage = math.max(1, (PM.masterRosterDrillPage or 1) - 1)
                            PM._scrollToMasterDrill = true
                            PM:RefreshMasterMatrix()
                        end)
                        pg.nextB:SetScript("OnClick", function()
                            PM.masterRosterDrillPage = (PM.masterRosterDrillPage or 1) + 1
                            PM._scrollToMasterDrill = true
                            PM:RefreshMasterMatrix()
                        end)
                        pg.infoFS:SetText(string.format("|cffffd100Showing %d–%d of %d %s roster items (Page %d / %d)|r",
                            rStart, rEnd, totalMiss, string.lower(statusWord), PM.masterRosterDrillPage, totalMissPages))
                        if PM.masterRosterDrillPage > 1 then pg.prevB:Enable() else pg.prevB:Disable() end
                        if PM.masterRosterDrillPage < totalMissPages then pg.nextB:Enable() else pg.nextB:Disable() end
                        pg:Show()
                        curY = curY + 28
                    end
                end
            end
        end

        f.subtitle:SetText(string.format("%s (%s) — Roster Completionism (%s, Page %d/%d)%s.",
            NS:GetDisplayRealmName(realm), tostring(faction), (srcShortLabels[activeSrc] or "All 6 Sources"), PM.masterCharPage, totalPages,
            PM.masterShowDrill and " [Drill Open]" or ""))
        f.footTxt:SetText(string.format("|cff00aeff%d Alts|r • Click any row, bar, or alt header to drill & pin", #chars))
    end

    local viewH = (f.scroll and f.scroll.GetHeight and f.scroll:GetHeight()) or 360
    if viewH < 200 then viewH = 360 end
    child:SetSize(748, math.max(viewH, curY + 42))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end
    if f.scroll and f.scroll.GetVerticalScroll and f.scroll.GetVerticalScrollRange and f.scroll.SetVerticalScroll then
        local maxR = f.scroll:GetVerticalScrollRange() or 0
        if PM._scrollToMasterDrill and drillStartY then
            PM._scrollToMasterDrill = nil
            local targetY = math.max(0, math.min(maxR, drillStartY - 8))
            f.scroll:SetVerticalScroll(targetY)
            if C_Timer and C_Timer.After then
                local capturedStart = drillStartY
                C_Timer.After(0, function()
                    if f and f:IsShown() and f.scroll and f.scroll.UpdateScrollChildRect then
                        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
                        local postMax = (f.scroll.GetVerticalScrollRange and f.scroll:GetVerticalScrollRange()) or 0
                        f.scroll:SetVerticalScroll(math.max(0, math.min(postMax, capturedStart - 8)))
                    end
                end)
            end
        elseif (f.scroll:GetVerticalScroll() or 0) > maxR then
            f.scroll:SetVerticalScroll(math.max(0, maxR))
        end
    end
end

-- ============================================================
-- 3. REPUTATION RECIPE MATRIX (Blizzard Blue & Gold #0A192F / #F5A623)
-- ============================================================

function PM:OpenReputationMatrix(initialProfOpt, initialFactionOpt)
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("reputation")
    end
    if initialProfOpt then
        PM.repProfFilter = NormalizeProf(initialProfOpt) or "ALL"
    end
    if type(initialFactionOpt) == "string" and initialFactionOpt ~= "" then
        PM.repFactionFilter = initialFactionOpt
    end
    if NS.VendorRecipeAlert and NS.VendorRecipeAlert.ScanOpenTradeSkill then
        pcall(NS.VendorRecipeAlert.ScanOpenTradeSkill, NS.VendorRecipeAlert)
    end

    if not PM.repFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineRepRecipeMatrixFrame", UIParent, template)
        f:SetSize(768, 554)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineRepRecipeMatrixFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        StyleThickOutlineTitle(title, "|cff00aeffWOWEngine|r |cfff5a623Reputation Recipe Matrix|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.subtitle = sub
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                onThemeChanged = function(frame, _, spec)
                    ApplyStripColor(frame.chBg, spec)
                    if frame:IsShown() then PM:RefreshReputationMatrix() end
                end,
            })
        end

        -- Top Filter Bar (y = -56, zero overlap, includes Standing Filter toggle)
        local facBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        facBtn:SetSize(166, 22)
        facBtn:SetPoint("TOPLEFT", 14, -56)
        facBtn:SetScript("OnClick", function()
            local cat = PM:BuildReputationRecipeCatalog()
            local facs = { "ALL" }
            local seenF = { ALL = true }
            for _, rec in ipairs(cat) do
                if rec.repFaction and not seenF[rec.repFaction] then
                    seenF[rec.repFaction] = true
                    table.insert(facs, rec.repFaction)
                end
            end
            local nextIdx = 1
            for i, v in ipairs(facs) do
                if v == PM.repFactionFilter then
                    nextIdx = (i % #facs) + 1
                    break
                end
            end
            PM.repFactionFilter = facs[nextIdx] or "ALL"
            PM:RefreshReputationMatrix()
        end)
        f.facBtn = facBtn

        local profBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        profBtn:SetSize(116, 22)
        profBtn:SetPoint("LEFT", facBtn, "RIGHT", 5, 0)
        profBtn:SetScript("OnClick", function()
            local cycle = { "ALL" }
            for _, p in ipairs(TRACKED_PROFS) do table.insert(cycle, p) end
            local nextIdx = 1
            for i, v in ipairs(cycle) do
                if v == PM.repProfFilter then
                    nextIdx = (i % #cycle) + 1
                    break
                end
            end
            PM.repProfFilter = cycle[nextIdx] or "ALL"
            PM:RefreshReputationMatrix()
        end)
        f.profBtn = profBtn

        local unkBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        unkBtn:SetSize(116, 22)
        unkBtn:SetPoint("LEFT", profBtn, "RIGHT", 5, 0)
        unkBtn:SetScript("OnClick", function()
            PM.repOnlyUnlearned = not PM.repOnlyUnlearned
            PM:RefreshReputationMatrix()
        end)
        f.unkBtn = unkBtn

        -- P1: Standing Filter comparing active character's live standing vs required standing gate (All -> Available Now -> Not Yet Available)
        PM.repStandingFilter = PM.repStandingFilter or "ALL"
        local standBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        standBtn:SetSize(156, 22)
        standBtn:SetPoint("LEFT", unkBtn, "RIGHT", 5, 0)
        standBtn:SetScript("OnClick", function()
            local cur = PM.repStandingFilter or "ALL"
            if cur == "ALL" then
                PM.repStandingFilter = "AVAILABLE"
            elseif cur == "AVAILABLE" then
                PM.repStandingFilter = "LOCKED"
            else
                PM.repStandingFilter = "ALL"
            end
            PM:RefreshReputationMatrix()
        end)
        standBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("|cfff5a623Reputation Standing Filter|r")
            GameTooltip:AddLine("Cycle between All items, Available Now (your live standing meets the faction gate), or Not Yet Available / Locked.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        standBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.standBtn = standBtn

        local masterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        masterBtn:SetSize(134, 22)
        masterBtn:SetPoint("TOPRIGHT", -14, -56)
        FitBtnText(masterBtn, "Master Prof Matrix", 4)
        masterBtn:SetScript("OnClick", function()
            PM:OpenMasterMatrix(PM.repProfFilter ~= "ALL" and PM.repProfFilter or nil)
        end)

        -- Column Header
        local colH = CreateFrame("Frame", nil, f)
        colH:SetPoint("TOPLEFT", 14, -84)
        colH:SetPoint("TOPRIGHT", -38, -84)
        colH:SetHeight(24)
        local chBg = colH:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colH)
        f.chBg = chBg
        ApplyStripColor(chBg, GetMatrixThemeSpec())

        local cols = {
            { x = 8,   w = 212, lbl = "Recipe (Req Skill)" },
            { x = 224, w = 82,  lbl = "Prof" },
            { x = 310, w = 186, lbl = "Faction & Standing Gate" },
            { x = 500, w = 122, lbl = "Cost / Currency" },
            { x = 626, w = 86,  lbl = "Status" },
        }
        for _, cDef in ipairs(cols) do
            local h = colH:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("LEFT", colH, "LEFT", cDef.x, 0)
            h:SetWidth(cDef.w)
            h:SetJustifyH(cDef.lbl == "Status" and "CENTER" or "LEFT")
            h:SetText("|cfff5a623" .. cDef.lbl .. "|r")
        end

        local scroll = CreateFrame("ScrollFrame", "WOWEngineRepRecipeMatrixScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", colH, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 46)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(716, 380)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Footer Navigation
        local vendBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        vendBtn:SetSize(112, 24)
        vendBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitBtnText(vendBtn, "Vendor Matrix", 4)
        vendBtn:SetScript("OnClick", function()
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                NS.VendorRecipeAlert:OpenRecipeMatrix()
            end
        end)

        local tqBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tqBtn:SetSize(114, 24)
        tqBtn:SetPoint("LEFT", vendBtn, "RIGHT", 6, 0)
        FitBtnText(tqBtn, "Trainer & Quest", 4)
        tqBtn:SetScript("OnClick", function()
            PM:OpenTrainerQuestMatrix(PM.repProfFilter ~= "ALL" and PM.repProfFilter or nil)
        end)

        local hubBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubBtn:SetSize(110, 24)
        hubBtn:SetPoint("LEFT", tqBtn, "RIGHT", 6, 0)
        FitBtnText(hubBtn, "Spreadsheets v", 4)
        hubBtn:SetScript("OnClick", function(self)
            if NS and type(NS.ToggleMatrixSwitcherMenu) == "function" then
                NS:ToggleMatrixSwitcherMenu(self, "rep_recipes")
            elseif NS.OpenMatricesHub then
                NS:OpenMatricesHub()
            end
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", hubBtn, "RIGHT", 8, 0)
        footTxt:SetPoint("RIGHT", closeFoot, "LEFT", -8, 0)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "rep_recipes", {
                closeBtn = closeBtn, titleFS = title, subFS = sub, existingHubBtns = { hubBtn },
            })
        end

        PM.repFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PM.repFrame)
    end
    PM:RefreshReputationMatrix()
    PM.repFrame:Show()
    PM.repFrame:Raise()
end

function PM:ToggleReputationMatrix(initialProfOpt, initialFactionOpt)
    if PM.repFrame and PM.repFrame.IsShown and PM.repFrame:IsShown() then
        PM.repFrame:Hide()
    else
        PM:OpenReputationMatrix(initialProfOpt, initialFactionOpt)
    end
end

function PM:RefreshReputationMatrix()
    local f = PM.repFrame
    if type(f) ~= "table" or not f.scrollChild then return end

    local realm, faction = NS:GetContextKeys()
    local playerName = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or "Player"
    local playerProfs = GetCharacterAllProfessionsSafe(nil, playerName)
    local okCat, catalog = pcall(PM.BuildReputationRecipeCatalog, PM)
    if not okCat or type(catalog) ~= "table" then catalog = {} end

    -- Reset faction filter if active faction doesn't exist for this player's Horde/Alliance side
    if PM.repFactionFilter ~= "ALL" then
        local foundFac = false
        for _, rec in ipairs(catalog) do
            if rec.repFaction == PM.repFactionFilter then
                foundFac = true
                break
            end
        end
        if not foundFac then PM.repFactionFilter = "ALL" end
    end

    FitBtnText(f.facBtn, PM.repFactionFilter == "ALL" and "Faction: All Reputations" or ("Fac: " .. PM.repFactionFilter), 4)
    FitBtnText(f.profBtn, PM.repProfFilter == "ALL" and "Prof: All Profs" or ("Prof: " .. PM.repProfFilter), 4)
    FitBtnText(f.unkBtn, PM.repOnlyUnlearned and "|cff00ff00Filter: Unlearned|r" or "Filter: All Recipes", 4)
    local stFilter = PM.repStandingFilter or "ALL"
    if f.standBtn then
        if stFilter == "AVAILABLE" then
            FitBtnText(f.standBtn, "|cff00ff00Standing: Available Now|r", 4)
        elseif stFilter == "LOCKED" then
            FitBtnText(f.standBtn, "|cffff7755Standing: Not Yet Avail|r", 4)
        else
            FitBtnText(f.standBtn, "Standing: All", 4)
        end
    end

    local standingCache = {}
    local function getStanding(facName)
        if standingCache[facName] == nil then
            local lbl, sid = GetPlayerFactionStandingSafe(facName)
            standingCache[facName] = { lbl = lbl, sid = sid }
        end
        return standingCache[facName].lbl, standingCache[facName].sid
    end

    local child = f.scrollChild
    local rowUsed = 0
    local curY = 2
    local knownCnt, missingCnt, availNowCnt = 0, 0, 0

    for _, rec in ipairs(catalog) do
        local mySk = tonumber(playerProfs[rec.prof]) or 0
        local hasProf = (mySk >= 1)
        local facMatch = (PM.repFactionFilter == "ALL") or (rec.repFaction == PM.repFactionFilter)
        local profMatch = (PM.repProfFilter == "ALL") or (rec.prof == PM.repProfFilter)
        if facMatch and profMatch then
            local state, locLabel = "notlearned", nil
            if hasProf then
                state, locLabel = PM:GetRecipeStatusForChar(playerName, rec)
                if state == "known" then knownCnt = knownCnt + 1 else missingCnt = missingCnt + 1 end
            else
                local stRaw, locRaw = PM:GetRecipeStatusForChar(playerName, rec)
                if stRaw == "owned" then
                    state, locLabel = "owned", locRaw
                end
            end

            local pStandLbl, pStandID = getStanding(rec.repFaction)
            local reqStandLow = string.lower(tostring(rec.repStanding or ""))
            local reqRank = STANDING_RANK_BY_NAME[reqStandLow]
            local isStandingAvail = (reqRank == nil) or (pStandID ~= nil and pStandID >= reqRank)
            if hasProf and isStandingAvail then availNowCnt = availNowCnt + 1 end

            local standMatch = (stFilter == "ALL")
                or (stFilter == "AVAILABLE" and isStandingAvail)
                or (stFilter == "LOCKED" and not isStandingAvail)

            local showRow = true
            if PM.repOnlyUnlearned then
                if PM.repProfFilter == "ALL" then
                    showRow = hasProf and (state ~= "known")
                else
                    showRow = (state ~= "known")
                end
            end

            if standMatch and showRow then
                rowUsed = rowUsed + 1
                local row = f.rows[rowUsed]
                if not row then
                    row = CreateFrame("Button", nil, child)
                    row:SetHeight(28)

                    local bg = row:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints(row)
                    row.bg = bg

                    local hl = row:CreateTexture(nil, "HIGHLIGHT")
                    hl:SetAllPoints(row)
                    if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.42, 0.78, 0.30) end

                    local rName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rName:SetPoint("LEFT", row, "LEFT", 8, 0)
                    rName:SetWidth(212)
                    rName:SetJustifyH("LEFT")
                    if rName.SetWordWrap then rName:SetWordWrap(false) end
                    SafeSetMaxLines(rName, 1)
                    row.rName = rName

                    local rProf = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    rProf:SetPoint("LEFT", row, "LEFT", 224, 0)
                    rProf:SetWidth(82)
                    rProf:SetJustifyH("LEFT")
                    if rProf.SetWordWrap then rProf:SetWordWrap(false) end
                    row.rProf = rProf

                    local rFac = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rFac:SetPoint("LEFT", row, "LEFT", 310, 0)
                    rFac:SetWidth(186)
                    rFac:SetJustifyH("LEFT")
                    if rFac.SetWordWrap then rFac:SetWordWrap(false) end
                    SafeSetMaxLines(rFac, 1)
                    row.rFac = rFac

                    local rCost = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rCost:SetPoint("LEFT", row, "LEFT", 500, 0)
                    rCost:SetWidth(122)
                    rCost:SetJustifyH("LEFT")
                    if rCost.SetWordWrap then rCost:SetWordWrap(false) end
                    SafeSetMaxLines(rCost, 1)
                    row.rCost = rCost

                    local rStat = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rStat:SetPoint("LEFT", row, "LEFT", 626, 0)
                    rStat:SetWidth(86)
                    rStat:SetJustifyH("CENTER")
                    if rStat.SetWordWrap then rStat:SetWordWrap(false) end
                    row.rStat = rStat

                    row:SetScript("OnEnter", function(self)
                        if not GameTooltip or type(self.recData) ~= "table" then return end
                        local d = self.recData
                        C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, PM.repFrame, function(tt, hasBlizz)
                            if not hasBlizz then
                                tt:AddLine("|cff00aeff" .. tostring(d.name) .. "|r" .. ((d.bop == true) and " |cffff4444[BoP]|r" or ""))
                            end
                            if d.bop == true then
                                tt:AddLine("|cffff4444WARNING: Binds when picked up — buy on the crafter only!|r", 1, 0.35, 0.35)
                            end
                            tt:AddLine(string.format("Profession: |cfff5a623%s|r  |  Req Skill: |cffffffff%d|r",
                                tostring(d.prof), tonumber(d.reqSkill) or 0), 0.9, 0.95, 1.0)
                            local mySk = tonumber(self.mySkill) or 0
                            if mySk > 0 then
                                local skCol = (mySk >= (tonumber(d.reqSkill) or 0)) and "|cff00ff00" or "|cffff9900"
                                tt:AddLine(string.format("Your %s Skill: %s%d|r", tostring(d.prof), skCol, mySk), 0.9, 0.95, 1.0)
                            else
                                tt:AddLine("Profession not trained on current character.", 0.72, 0.78, 0.85)
                            end
                            tt:AddLine(" ")
                            tt:AddLine(string.format("Faction Gate: |cfff5a623%s|r (%s)", tostring(d.repFaction), tostring(d.repStanding)), 1, 0.92, 0.65)
                            if self.playerStanding then
                                local stCol = self.isStandingAvail and "|cff00ff00" or "|cffff7755"
                                local availTag = self.isStandingAvail and " (Available Now)" or " (Not Yet Available)"
                                tt:AddLine("Your Standing: " .. stCol .. tostring(self.playerStanding) .. availTag .. "|r", 0.8, 1.0, 0.8)
                            else
                                tt:AddLine("Your Standing: |cffff7755Not Yet Discovered|r", 1.0, 0.55, 0.45)
                            end
                            tt:AddLine("Cost / Currency: |cff66ccff" .. tostring(d.cost or "Gold") .. "|r", 0.85, 0.95, 1.0)
                            local coordStr = (d.x and d.y) and string.format(" (%.1f, %.1f)", d.x, d.y) or ""
                            tt:AddLine(string.format("Quartermaster: |cffffd100%s|r — |cff00aeff%s%s|r",
                                tostring(d.npc or "Quartermaster"), tostring(d.zone or "Azeroth"), coordStr), 0.9, 0.95, 1.0)
                            if d.note then
                                tt:AddLine("Note: " .. tostring(d.note), 0.85, 0.85, 0.85, true)
                            end
                            tt:AddLine(" ")
                            tt:AddLine("Click row to pin quartermaster / hub in Trainer Locator.", 0.25, 0.95, 0.45)
                        end)
                    end)
                    row:SetScript("OnLeave", function()
                        if GameTooltip then GameTooltip:Hide() end
                    end)
                    row:SetScript("OnClick", function(self)
                        if type(self.recData) == "table" then
                            LocateRecipeTarget(self.recData)
                        end
                    end)

                    f.rows[rowUsed] = row
                end

                row.recData = rec
                row.mySkill = mySk
                row.statusNote = (state ~= "owned" and state ~= "known" and hasProf and locLabel) or nil
                row.playerStanding = pStandLbl
                row.isStandingAvail = isStandingAvail

                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                if row.bg and row.bg.SetColorTexture then
                    ApplyRowStripeColor(row.bg, rowUsed % 2 == 0, false)
                end

                local reqTag = (tonumber(rec.reqSkill) or 0) > 0 and string.format(" |cffaaaaaa(%d)|r", rec.reqSkill) or ""
                local bopTag = (rec.bop == true) and " |cffff4444[BoP]|r" or ""
                local evTag = (type(rec.event) == "string" and rec.event ~= "") and (" |cffff77ff[Event: " .. rec.event .. "]|r") or ""
                row.rName:SetText("|cffffffff" .. tostring(rec.name) .. "|r" .. bopTag .. evTag .. reqTag)
                row.rProf:SetText("|cff00aeff" .. tostring(rec.prof) .. "|r")

                local reqStandLow = string.lower(tostring(rec.repStanding or ""))
                local reqRank = STANDING_RANK_BY_NAME[reqStandLow]
                local standCol = "|cfff5a623"
                if reqRank and pStandID then
                    standCol = (pStandID >= reqRank) and "|cff00ff00" or "|cffff7755"
                end
                row.rFac:SetText(string.format("%s%s|r |cffaaaaaa(%s)|r", standCol, tostring(rec.repFaction), tostring(rec.repStanding)))
                row.rCost:SetText("|cff66ccff" .. tostring(rec.cost or "Gold") .. "|r")

                if not hasProf then
                    if state == "owned" then
                        row.rStat:SetText("|cff33dddd" .. tostring(locLabel or "Bag") .. "|r")
                    else
                        row.rStat:SetText("|cff777777No Prof|r")
                    end
                elseif state == "known" then
                    row.rStat:SetText("|cff00ff00Known|r")
                elseif state == "owned" then
                    row.rStat:SetText("|cff33dddd" .. tostring(locLabel or "Bag") .. "|r")
                elseif state == "unknown" then
                    if mySk >= (tonumber(rec.reqSkill) or 0) and mySk > 0 then
                        row.rStat:SetText("|cfff5a623Ready|r")
                    else
                        row.rStat:SetText("|cffff7755Missing|r")
                    end
                else
                    row.rStat:SetText("|cff999999Unscanned|r")
                end

                row:Show()
                curY = curY + 29
            end
        end
    end

    for i = rowUsed + 1, #f.rows do
        if f.rows[i] and f.rows[i].Hide then f.rows[i]:Hide() end
    end

    child:SetHeight(math.max(360, curY + 10))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    f.subtitle:SetText(string.format("%s (%s) — %s | Click any row to pin quartermaster / hub in Trainer Locator.",
        NS:GetDisplayRealmName(realm), tostring(faction), tostring(playerName)))
    f.footTxt:SetText(string.format("|cff00ff00%d Known|r • |cfff5a623%d Left|r • |cff66ccff%d Avail Now|r (%d shown)", knownCnt, missingCnt, availNowCnt, rowUsed))
end

-- ============================================================
-- 4. NATIVE PROFESSION WINDOW DEEP-DIVE BUTTONS (100% NIL-SAFE & TOS)
-- ============================================================

local function DetectOpenProfessionName()
    -- Modern / WoW Forever C_TradeSkillUI API
    if C_TradeSkillUI and type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
        local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if ok and type(info) == "table" and type(info.professionName) == "string" and info.professionName ~= "" then
            return NormalizeProf(info.professionName)
        end
    end
    if C_TradeSkillUI and type(C_TradeSkillUI.GetTradeSkillLine) == "function" then
        local ok, _, lineName = pcall(C_TradeSkillUI.GetTradeSkillLine)
        if ok and type(lineName) == "string" and lineName ~= "" then
            return NormalizeProf(lineName)
        end
    end
    -- Classic TradeSkillFrame API
    if type(GetTradeSkillLine) == "function" then
        local ok, lineName = pcall(GetTradeSkillLine)
        if ok and type(lineName) == "string" and lineName ~= "" then
            local norm = NormalizeProf(lineName)
            if norm then return norm end
        end
    end
    -- Classic Enchanting / CraftFrame API
    if type(GetCraftDisplaySkillLine) == "function" then
        local ok, lineName = pcall(GetCraftDisplaySkillLine)
        if ok and type(lineName) == "string" and lineName ~= "" then
            local norm = NormalizeProf(lineName)
            if norm then return norm end
        end
    end
    return nil
end

local function AttachButtonToFrame(hostFrame, keyName, xOff, yOff)
    if type(hostFrame) ~= "table" or not hostFrame.CreateFontString then return end
    local btn = PM.profWindowButtons[keyName]
    if not btn then
        local ok, created = pcall(CreateFrame, "Button", "WOWEngineProfDeepDiveBtn_" .. keyName, hostFrame, "UIPanelButtonTemplate")
        if not ok or not created then return end
        btn = created
        btn:SetSize(102, 20)
        FitBtnText(btn, "|cff00aeffMaster Matrix|r", 4)
        btn:SetScript("OnClick", function()
            local activeProf = DetectOpenProfessionName()
            PM:OpenMasterMatrix(activeProf)
        end)
        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("|cff00aeffWOWEngine|r |cfff5a623Master Profession Matrix|r")
            GameTooltip:AddLine("Open a deep-dive completionism view across Vendors, Trainers, Quests & Drops for this profession.", 0.85, 0.92, 1.0, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        PM.profWindowButtons[keyName] = btn
    end
    btn:SetParent(hostFrame)
    btn:ClearAllPoints()
    btn:SetPoint("TOPRIGHT", hostFrame, "TOPRIGHT", xOff or -36, yOff or -4)
    if btn.SetFrameLevel and hostFrame.GetFrameLevel then
        pcall(btn.SetFrameLevel, btn, (hostFrame:GetFrameLevel() or 10) + 5)
    end
    btn:Show()

    -- Secondary docked button: Reputation Recipe Matrix deep-dive for active profession (zero overlap)
    local repBtn = PM.profWindowRepButtons[keyName]
    if not repBtn then
        local okR, createdR = pcall(CreateFrame, "Button", "WOWEngineProfRepBtn_" .. keyName, hostFrame, "UIPanelButtonTemplate")
        if okR and createdR then
            repBtn = createdR
            repBtn:SetSize(88, 20)
            FitBtnText(repBtn, "|cfff5a623Rep Matrix|r", 4)
            repBtn:SetScript("OnClick", function()
                local activeProf = DetectOpenProfessionName()
                PM:OpenReputationMatrix(activeProf)
            end)
            repBtn:SetScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine("|cff00aeffWOWEngine|r |cfff5a623Reputation Recipe Matrix|r")
                GameTooltip:AddLine("Inspect faction-gated & Merchant's Favor recipes for this profession and pin quartermasters in Trainer Locator.", 0.85, 0.92, 1.0, true)
                GameTooltip:Show()
            end)
            repBtn:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)
            PM.profWindowRepButtons[keyName] = repBtn
        end
    end
    if repBtn then
        repBtn:SetParent(hostFrame)
        repBtn:ClearAllPoints()
        repBtn:SetPoint("RIGHT", btn, "LEFT", -4, 0)
        if repBtn.SetFrameLevel and hostFrame.GetFrameLevel then
            pcall(repBtn.SetFrameLevel, repBtn, (hostFrame:GetFrameLevel() or 10) + 5)
        end
        repBtn:Show()
    end
end

-- ============================================================
-- 4. BOOK & MANUAL RECIPE MATRIX / FILTER VIEW (FU-014)
-- ============================================================

local BOOK_PROFS = {
    "ALL", "First Aid", "Cooking", "Fishing",
    "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring",
}

function PM:BuildBookRecipeCatalog()
    local VRA = NS and NS.VendorRecipeAlert
    local vraVer = (VRA and tonumber(VRA._catalogVersion)) or 1
    local _, faction = NS:GetContextKeys()
    local cacheKey = tostring(faction or "Neutral") .. "::" .. tostring(vraVer) .. "::" .. tostring(PM._catalogCacheVersion or 1)
    if type(PM._bookCache) == "table" and type(PM._bookCache[cacheKey]) == "table" then
        return PM._bookCache[cacheKey]
    end
    local list = {}
    local seen = {}
    local srcTbl = (type(NS.PROFESSION_BOOK_RECIPES) == "table" and NS.PROFESSION_BOOK_RECIPES) or PM.BOOK_RECIPES
    if type(srcTbl) ~= "table" then return list end
    for _, bk in ipairs(srcTbl) do
        if type(bk) == "table" and bk.name then
            local bFac = bk.faction or "Neutral"
            if bFac == "Neutral" or bFac == faction then
                local rKey = NormalizeRecipeKey(bk.name)
                local dedup = tostring(bk.itemID or rKey) .. "::" .. tostring(bk.prof or "") .. "::" .. tostring(rKey or "")
                if not seen[dedup] then
                    seen[dedup] = true
                    local origType = tostring(bk.originType or "vendor")
                    local bNpcID = tonumber(bk.npcID)
                    local effX, effY, effSub, effMap, isDynB = tonumber(bk.x), tonumber(bk.y), bk.subzone, tonumber(bk.mapID), false
                    if origType == "vendor" and VRA and type(VRA.GetEffectiveVendorCoords) == "function" then
                        local dx, dy, dsub, dmap, ddyn = VRA:GetEffectiveVendorCoords(bNpcID, bk)
                        if dx and dy then
                            effX, effY = tonumber(dx), tonumber(dy)
                            effSub = dsub or effSub
                            effMap = tonumber(dmap) or effMap
                            isDynB = (ddyn == true)
                        end
                    end
                    local baseNote = bk.note
                    table.insert(list, {
                        key = rKey,
                        name = tostring(bk.name),
                        prof = tostring(bk.prof or "Profession"),
                        reqSkill = tonumber(bk.reqSkill) or 0,
                        unlockCap = tonumber(bk.unlockCap),
                        itemID = tonumber(bk.itemID),
                        spellID = tonumber(bk.spellID),
                        bop = bk.bop == true,
                        originType = origType,
                        sourceType = "book",
                        npc = tostring(bk.npc or "Book Source"),
                        npcID = bNpcID,
                        entryKey = (origType == "vendor" and bNpcID) and ("vendor:" .. tostring(bNpcID)) or nil,
                        dynamicSpawn = isDynB or nil,
                        zone = tostring(bk.zone or "Azeroth"),
                        subzone = effSub,
                        mapID = effMap,
                        x = effX,
                        y = effY,
                        questID = tonumber(bk.questID),
                        altQuestIDs = bk.altQuestIDs,
                        randomReward = (bk.randomReward == true),
                        note = (isDynB and baseNote and (tostring(baseNote) .. " [Found Live]")) or baseNote,
                    })
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.prof ~= b.prof then return a.prof < b.prof end
        if a.reqSkill ~= b.reqSkill then return a.reqSkill < b.reqSkill end
        return string.lower(a.name) < string.lower(b.name)
    end)
    if type(PM._bookCache) ~= "table" then PM._bookCache = {} end
    PM._bookCache[cacheKey] = list
    return list
end

function PM:OpenBookMatrix(initialProfOpt)
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("book")
    end
    if type(initialProfOpt) == "string" and initialProfOpt ~= "" then
        local normP = NormalizeProf(initialProfOpt)
        if normP then
            PM.bookProfFilter = normP
        elseif string.lower(initialProfOpt) == "fishing" then
            PM.bookProfFilter = "Fishing"
        end
    end
    if NS.VendorRecipeAlert and NS.VendorRecipeAlert.ScanOpenTradeSkill then
        pcall(NS.VendorRecipeAlert.ScanOpenTradeSkill, NS.VendorRecipeAlert)
    end

    if not PM.bookFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineBookRecipeMatrixFrame", UIParent, template)
        f:SetSize(824, 544)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineBookRecipeMatrixFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        StyleThickOutlineTitle(title, "|cff00aeffWOWEngine|r |cfff5a623Profession Book & Manual Recipes|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.subtitle = sub

        -- Filter Row (y = -56)
        local profBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        profBtn:SetSize(166, 22)
        profBtn:SetPoint("TOPLEFT", 14, -56)
        profBtn:SetScript("OnClick", function()
            local nxtIdx = 1
            for i, p in ipairs(BOOK_PROFS) do
                if p == PM.bookProfFilter then
                    nxtIdx = (i % #BOOK_PROFS) + 1
                    break
                end
            end
            PM.bookProfFilter = BOOK_PROFS[nxtIdx] or "ALL"
            PM:RefreshBookMatrix()
        end)
        f.profBtn = profBtn

        local originBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        originBtn:SetSize(136, 22)
        originBtn:SetPoint("LEFT", profBtn, "RIGHT", 6, 0)
        originBtn:SetScript("OnClick", function()
            local cycle = { "ALL", "vendor", "drop", "quest" }
            local nxt = "ALL"
            for i, v in ipairs(cycle) do
                if v == PM.bookOriginFilter then
                    nxt = cycle[(i % #cycle) + 1]
                    break
                end
            end
            PM.bookOriginFilter = nxt
            PM:RefreshBookMatrix()
        end)
        f.originBtn = originBtn

        local onlyBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        onlyBtn:SetSize(136, 22)
        onlyBtn:SetPoint("LEFT", originBtn, "RIGHT", 6, 0)
        onlyBtn:SetScript("OnClick", function()
            PM.bookOnlyUnlearned = not PM.bookOnlyUnlearned
            PM:RefreshBookMatrix()
        end)
        f.onlyBtn = onlyBtn

        local masterJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        masterJump:SetSize(124, 22)
        masterJump:SetPoint("TOPRIGHT", -14, -56)
        FitBtnText(masterJump, "Master Matrix", 6)
        masterJump:SetScript("OnClick", function()
            PM:OpenMasterMatrix()
        end)

        -- Column Header
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -84)
        colHeader:SetPoint("TOPRIGHT", -14, -84)
        colHeader:SetHeight(24)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        f.chBg = chBg
        ApplyStripColor(chBg, GetMatrixThemeSpec())

        local cols = {
            { x = 8,   w = 272, lbl = "Book / Manual (Req)", j = "LEFT" },
            { x = 286, w = 86,  lbl = "Profession",          j = "LEFT" },
            { x = 378, w = 164, lbl = "Source / NPC",        j = "LEFT" },
            { x = 548, w = 142, lbl = "Zone & Coords",       j = "LEFT" },
            { x = 694, w = 64,  lbl = "Status",              j = "RIGHT" },
        }
        for _, col in ipairs(cols) do
            local h = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("LEFT", colHeader, "LEFT", col.x, 0)
            h:SetWidth(col.w)
            h:SetJustifyH(col.j)
            h:SetText("|cffffd100" .. col.lbl .. "|r")
        end

        local listBox = CreateFrame("Frame", nil, f, template)
        listBox:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 48)
        if listBox.SetClipsChildren then pcall(listBox.SetClipsChildren, listBox, true) end
        if listBox.SetBackdrop then
            pcall(function()
                listBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                listBox:SetBackdropColor(0.02, 0.06, 0.14, 0.90)
                listBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.45)
            end)
        end
        f.listBox = listBox

        local scroll = CreateFrame("ScrollFrame", "WOWEngineBookMatrixScroll", listBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 8)
        scroll:EnableMouseWheel(true)
        if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local maxR = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
            self:SetVerticalScroll(math.max(0, math.min(maxR, cur - (delta * 90))))
        end)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(762, 360)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Footer
        local tqJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tqJump:SetSize(116, 24)
        tqJump:SetPoint("BOTTOMLEFT", 14, 12)
        FitBtnText(tqJump, "Trainer & Quest", 4)
        tqJump:SetScript("OnClick", function() PM:OpenTrainerQuestMatrix() end)

        local vendJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        vendJump:SetSize(102, 24)
        vendJump:SetPoint("LEFT", tqJump, "RIGHT", 6, 0)
        FitBtnText(vendJump, "Vendor Matrix", 4)
        vendJump:SetScript("OnClick", function()
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                NS.VendorRecipeAlert:OpenRecipeMatrix()
            end
        end)

        local dropJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        dropJump:SetSize(98, 24)
        dropJump:SetPoint("LEFT", vendJump, "RIGHT", 6, 0)
        FitBtnText(dropJump, "World Drops", 4)
        dropJump:SetScript("OnClick", function()
            PM:OpenWorldDropMatrix()
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(78, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local themeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 116 })
            if themeBtn then
                themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", dropJump, "RIGHT", 8, 0)
        footTxt:SetPoint("RIGHT", themeBtn or closeFoot, "LEFT", -8, 0)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                subPanels = { listBox },
                onThemeChanged = function(frame, _, spec)
                    ApplyStripColor(frame.chBg, spec)
                    if frame:IsShown() then PM:RefreshBookMatrix() end
                end,
            })
        end

        f:HookScript("OnShow", function()
            if NS and NS.Theme and type(NS.Theme.ApplyToFrame) == "function" then
                pcall(NS.Theme.ApplyToFrame, NS.Theme, f)
            end
        end)

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "book_recipes", {
                closeBtn = closeBtn, titleFS = title, subFS = sub,
            })
        end

        PM.bookFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PM.bookFrame)
    end
    PM.bookFrame:Show()
    PM.bookFrame:Raise()
    PM:RefreshBookMatrix()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if PM.bookFrame and PM.bookFrame:IsShown() and PM.bookFrame.scroll and PM.bookFrame.scroll.UpdateScrollChildRect then
                pcall(PM.bookFrame.scroll.UpdateScrollChildRect, PM.bookFrame.scroll)
            end
        end)
    end
end

function PM:ToggleBookMatrix(initialProfOpt)
    if PM.bookFrame and PM.bookFrame.IsShown and PM.bookFrame:IsShown() then
        PM.bookFrame:Hide()
    else
        PM:OpenBookMatrix(initialProfOpt)
    end
end

function PM:RefreshBookMatrix()
    local f = PM.bookFrame
    if type(f) ~= "table" or not f.scrollChild then return end

    local realm, faction = NS:GetContextKeys()
    local playerName = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or "Player"
    local playerProfs = GetCharacterAllProfessionsSafe(nil, playerName)
    if C and type(C.GetPlayerSubProfessions) == "function" then
        local okSub, subTbl = pcall(C.GetPlayerSubProfessions)
        if okSub and type(subTbl) == "table" then
            for k, v in pairs(subTbl) do
                if type(k) == "string" then
                    if string.find(string.lower(k), "fishing", 1, true) then
                        playerProfs["Fishing"] = tonumber(v) or 1
                    end
                end
            end
        end
    end

    FitBtnText(f.profBtn, "Prof: " .. tostring(PM.bookProfFilter or "ALL"), 6)
    local originLabels = { ALL = "Origin: ALL", vendor = "Origin: Vendor", drop = "Origin: Drop", quest = "Origin: Quest" }
    FitBtnText(f.originBtn, originLabels[PM.bookOriginFilter or "ALL"] or "Origin: ALL", 6)
    FitBtnText(f.onlyBtn, PM.bookOnlyUnlearned and "|cff00ff00Only Missing: ON|r" or "Only Missing: OFF", 6)

    local catalog = PM:BuildBookRecipeCatalog()
    local child = f.scrollChild
    local curY = 2
    local drillStartY = nil
    local rowUsed = 0
    local knownCnt, missingCnt = 0, 0

    for _, rec in ipairs(catalog) do
        local mySk = tonumber(playerProfs[rec.prof]) or 0
        local hasProf = (mySk >= 1)
        local passProf = (PM.bookProfFilter == "ALL") or (rec.prof == PM.bookProfFilter)
        local passOrig = (PM.bookOriginFilter == "ALL") or (rec.originType == PM.bookOriginFilter)
        if passProf and passOrig then
            local state, locLabel = "notlearned", nil
            if hasProf then
                state, locLabel = PM:GetRecipeStatusForChar(playerName, rec)
                if state == "known" then
                    knownCnt = knownCnt + 1
                else
                    missingCnt = missingCnt + 1
                end
            else
                local stRaw, locRaw = PM:GetRecipeStatusForChar(playerName, rec)
                if stRaw == "owned" then
                    state, locLabel = "owned", locRaw
                end
            end

            local showRow = true
            if PM.bookOnlyUnlearned then
                if PM.bookProfFilter == "ALL" then
                    showRow = hasProf and (state ~= "known")
                else
                    showRow = (state ~= "known")
                end
            end

            if showRow then
                rowUsed = rowUsed + 1
                local row = f.rows[rowUsed]
                if not row then
                    row = CreateFrame("Button", nil, child)
                    row:SetSize(762, 29)
                    local bg = row:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints(row)
                    row.bg = bg
                    local sep = row:CreateTexture(nil, "BORDER")
                    sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
                    sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
                    sep:SetHeight(1)
                    if sep.SetColorTexture then sep:SetColorTexture(0.28, 0.44, 0.72, 0.25) end
                    row.sep = sep
                    local hl = row:CreateTexture(nil, "HIGHLIGHT")
                    hl:SetAllPoints(row)
                    if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.45, 0.85, 0.25) end

                    local rName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rName:SetPoint("LEFT", row, "LEFT", 6, 0)
                    rName:SetSize(272, 24)
                    rName:SetJustifyH("LEFT")
                    rName:SetJustifyV("MIDDLE")
                    if rName.SetWordWrap then rName:SetWordWrap(false) end
                    SafeSetMaxLines(rName, 1)
                    row.rName = rName

                    local rProf = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rProf:SetPoint("LEFT", row, "LEFT", 284, 0)
                    rProf:SetSize(86, 24)
                    rProf:SetJustifyH("LEFT")
                    rProf:SetJustifyV("MIDDLE")
                    if rProf.SetWordWrap then rProf:SetWordWrap(false) end
                    SafeSetMaxLines(rProf, 1)
                    row.rProf = rProf

                    local rSrc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rSrc:SetPoint("LEFT", row, "LEFT", 376, 0)
                    rSrc:SetSize(164, 24)
                    rSrc:SetJustifyH("LEFT")
                    rSrc:SetJustifyV("MIDDLE")
                    if rSrc.SetWordWrap then rSrc:SetWordWrap(false) end
                    SafeSetMaxLines(rSrc, 1)
                    row.rSrc = rSrc

                    local rZone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rZone:SetPoint("LEFT", row, "LEFT", 546, 0)
                    rZone:SetSize(142, 24)
                    rZone:SetJustifyH("LEFT")
                    rZone:SetJustifyV("MIDDLE")
                    if rZone.SetWordWrap then rZone:SetWordWrap(false) end
                    SafeSetMaxLines(rZone, 1)
                    row.rZone = rZone

                    local rStat = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rStat:SetPoint("LEFT", row, "LEFT", 692, 0)
                    rStat:SetSize(64, 24)
                    rStat:SetJustifyH("RIGHT")
                    rStat:SetJustifyV("MIDDLE")
                    if rStat.SetWordWrap then rStat:SetWordWrap(false) end
                    SafeSetMaxLines(rStat, 1)
                    row.rStat = rStat

                    row:SetScript("OnEnter", function(self)
                        if not GameTooltip or type(self.recData) ~= "table" then return end
                        local d = self.recData
                        C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, PM.bookFrame, function(tt, hasBlizz)
                            if not hasBlizz then
                                tt:AddLine("|cffffd100" .. tostring(d.name) .. "|r")
                            end
                            tt:AddLine("Profession: |cff00aeff" .. tostring(d.prof) .. "|r (Req " .. tostring(d.reqSkill or 0) .. ")", 1, 1, 1)
                            local oTag = (d.originType == "drop" and "Dungeon / World Drop") or (d.originType == "quest" and "Quest Reward") or "Vendor Purchase"
                            tt:AddLine("Source (" .. oTag .. "): |cffffffff" .. tostring(d.npc) .. "|r", 0.9, 0.9, 0.9)
                            local locStr = tostring(d.zone or "Azeroth")
                            if d.subzone and d.subzone ~= "" then locStr = locStr .. " — " .. tostring(d.subzone) end
                            if d.x and d.y then locStr = locStr .. string.format(" (%.1f, %.1f)", d.x, d.y) end
                            tt:AddLine("Location: |cff00aeff" .. locStr .. "|r", 0.8, 0.92, 1.0)
                            tt:AddLine("Binding: " .. (d.bop and "|cffff4444Bind on Pickup (BoP)|r" or "|cff00ff00Tradeable (BoE / Non-BoP)|r"), 1, 1, 1)
                            if d.note then
                                tt:AddLine("Note: " .. tostring(d.note), 0.85, 0.85, 0.85, true)
                            end
                            tt:AddLine(" ")
                            tt:AddLine("Click row to set Map Pin & zone guidance.", 0.25, 0.95, 0.45)
                        end)
                    end)
                    row:SetScript("OnLeave", function()
                        if GameTooltip then GameTooltip:Hide() end
                    end)
                    row:SetScript("OnClick", function(self)
                        if type(self.recData) == "table" then
                            LocateRecipeTarget(self.recData)
                        end
                    end)

                    f.rows[rowUsed] = row
                end

                row.recData = rec
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                if row.bg and row.bg.SetColorTexture then
                    ApplyRowStripeColor(row.bg, rowUsed % 2 == 0, false)
                end

                local reqTag = (tonumber(rec.reqSkill) or 0) > 0 and string.format(" |cffaaaaaa(%d)|r", rec.reqSkill) or ""
                local bopTag = (rec.bop == true) and " |cffff4444[BoP]|r" or ""
                FitHeaderFont(row.rName, "|cffffffff" .. tostring(rec.name) .. "|r" .. bopTag .. reqTag, 270, 10.5)
                FitHeaderFont(row.rProf, "|cff00aeff" .. tostring(rec.prof) .. "|r", 84, 10.5)
                local oBadge = (rec.originType == "drop" and "|cffa335ee[D]|r ") or (rec.originType == "quest" and "|cffffd100[Q]|r ") or "|cff00ff88[V]|r "
                FitHeaderFont(row.rSrc, oBadge .. tostring(rec.npc), 162, 10.5)
                local zText = tostring(rec.subzone or rec.zone or "Azeroth")
                if rec.x and rec.y then
                    zText = string.format("%s (%.1f,%.1f)", zText, rec.x, rec.y)
                end
                FitHeaderFont(row.rZone, "|cffcccccc" .. zText .. "|r", 140, 10)

                if not hasProf then
                    if state == "owned" then
                        row.rStat:SetText("|cff33dddd" .. tostring(locLabel or "Bag") .. "|r")
                    else
                        row.rStat:SetText("|cff777777No Prof|r")
                    end
                elseif state == "known" then
                    row.rStat:SetText("|cff00ff00Known|r")
                elseif state == "owned" then
                    row.rStat:SetText("|cff33dddd" .. tostring(locLabel or "Bag") .. "|r")
                else
                    if mySk >= (tonumber(rec.reqSkill) or 0) and mySk > 0 then
                        row.rStat:SetText("|cffffd100Ready|r")
                    else
                        row.rStat:SetText("|cffff7755Missing|r")
                    end
                end

                row:Show()
                curY = curY + 30
            end
        end
    end

    for i = rowUsed + 1, #f.rows do
        f.rows[i]:Hide()
    end

    local viewH = (f.scroll and f.scroll.GetHeight and f.scroll:GetHeight()) or 360
    if viewH < 200 then viewH = 360 end
    child:SetSize(762, math.max(viewH, curY + 36))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end
    if f.scroll and f.scroll.GetVerticalScroll and f.scroll.GetVerticalScrollRange and f.scroll.SetVerticalScroll then
        local maxR = f.scroll:GetVerticalScrollRange() or 0
        if (f.scroll:GetVerticalScroll() or 0) > maxR then
            f.scroll:SetVerticalScroll(math.max(0, maxR))
        end
    end

    f.subtitle:SetText(string.format("%s (%s) — %s | Verified WoW: Forever (1.60.1) Profession Books & Manuals.",
        NS:GetDisplayRealmName(realm), tostring(faction), tostring(playerName)))
    f.footTxt:SetText(string.format("|cff00ff00%d Known|r • |cffffd100%d Missing|r • Showing %d", knownCnt, missingCnt, rowUsed))
end

-- ============================================================
-- FU-028(c): DEDICATED WORLD DROP RECIPES & BOOKS MATRIX
-- Exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- ============================================================

local WORLD_DROP_PROFS = {
    "ALL", "LEARNED", "Alchemy", "Blacksmithing", "Cooking",
    "Enchanting", "Engineering", "First Aid", "Leatherworking", "Tailoring",
}
local WORLD_DROP_TYPES = { "ALL", "RECIPES", "BOOKS" }

PM.worldDropFrame = nil
PM.worldDropProfFilter = "ALL"
PM.worldDropTypeFilter = "ALL"
PM.worldDropOnlyMissing = false
PM.worldDropSearch = ""
PM.worldDropCharIdx = 1

function PM:BuildWorldDropCatalog()
    if type(PM._worldDropCache) == "table" then
        return PM._worldDropCache
    end
    local list = {}
    local seen = {}

    local function ingest(rec, forceBook)
        if type(rec) ~= "table" or type(rec.name) ~= "string" or rec.name == "" then return end
        local canonProf = NormalizeProf(rec.prof) or tostring(rec.prof or "General")
        local dedupKey = (tonumber(rec.itemID) and ("id:" .. tostring(tonumber(rec.itemID))))
            or (string.lower(rec.name) .. "::" .. string.lower(canonProf))
        local existing = seen[dedupKey]
        if existing then
            if forceBook or rec.isBook then existing.isBook = true end
            if rec.bop == true then existing.bop = true end
            if rec.levelRange and (not existing.levelRange or existing.levelRange == "") then existing.levelRange = rec.levelRange end
            if rec.note and (not existing.note or existing.note == "") then existing.note = rec.note end
            if rec.subzone and (not existing.subzone or existing.subzone == "") then existing.subzone = rec.subzone end
            if rec.x and not existing.x then existing.x = rec.x end
            if rec.y and not existing.y then existing.y = rec.y end
            if tonumber(rec.spellID) and not existing.spellID then existing.spellID = tonumber(rec.spellID) end
            return
        end
        local entry = {
            name = rec.name,
            prof = canonProf,
            reqSkill = tonumber(rec.reqSkill) or 0,
            itemID = tonumber(rec.itemID),
            spellID = tonumber(rec.spellID),
            levelRange = rec.levelRange or "Lvl 15-60",
            farmingZones = rec.farmingZones or rec.zone or "Azeroth",
            dropSourceType = rec.dropSourceType or "world_drop",
            npc = rec.npc or "World Drop",
            zone = rec.zone or "Azeroth",
            subzone = rec.subzone,
            x = rec.x,
            y = rec.y,
            bop = (rec.bop == true),
            isBook = (forceBook == true) or (rec.isBook == true),
            note = rec.note,
            sourceType = "World Drop",
            sourceLabel = (forceBook or rec.isBook) and "World Drop Tome" or "World Drop",
        }
        seen[dedupKey] = entry
        table.insert(list, entry)
    end

    if type(NS.WORLD_DROP_RECIPES) == "table" then
        for _, r in ipairs(NS.WORLD_DROP_RECIPES) do
            ingest(r, r.isBook == true)
        end
    end
    if type(NS.PROFESSION_BOOK_RECIPES) == "table" then
        for _, bk in ipairs(NS.PROFESSION_BOOK_RECIPES) do
            if type(bk) == "table" and bk.originType == "drop" then
                ingest(bk, true)
            end
        end
    end
    if type(PM.DROP_RECIPES) == "table" then
        for _, dr in ipairs(PM.DROP_RECIPES) do
            ingest(dr, false)
        end
    end

    table.sort(list, function(a, b)
        if a.prof ~= b.prof then return a.prof < b.prof end
        if a.reqSkill ~= b.reqSkill then return a.reqSkill < b.reqSkill end
        return string.lower(a.name) < string.lower(b.name)
    end)
    PM._worldDropCache = list
    return list
end

function PM:OpenWorldDropMatrix(initialProfOpt)
    NS:CloseOtherMatrices("worlddrop")
    if type(initialProfOpt) == "string" and initialProfOpt ~= "" then
        local norm = NormalizeProf(initialProfOpt)
        if norm then
            PM.worldDropProfFilter = norm
        elseif string.lower(initialProfOpt) == "learned" then
            PM.worldDropProfFilter = "LEARNED"
        elseif string.lower(initialProfOpt) == "all" then
            PM.worldDropProfFilter = "ALL"
        end
    end
    if NS.VendorRecipeAlert and NS.VendorRecipeAlert.ScanOpenTradeSkill then
        pcall(NS.VendorRecipeAlert.ScanOpenTradeSkill, NS.VendorRecipeAlert)
    end

    if not PM.worldDropFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineWorldDropMatrixFrame", UIParent, template)
        f:SetSize(840, 548)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineWorldDropMatrixFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        StyleThickOutlineTitle(title, "|cff00aeffWOWEngine|r |cfff5a623World Drop Recipes & Books Matrix|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.subtitle = sub

        -- Filter Row 1 (y = -56): Character Cycle | Profession Filter | Type Filter | Only Missing | Master Jump
        local charBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        charBtn:SetSize(148, 22)
        charBtn:SetPoint("TOPLEFT", 14, -56)
        charBtn:SetScript("OnClick", function()
            local chars = GetRosterCharsList()
            if #chars > 1 then
                PM.worldDropCharIdx = (PM.worldDropCharIdx % #chars) + 1
            else
                PM.worldDropCharIdx = 1
            end
            PM:RefreshWorldDropMatrix()
        end)
        f.charBtn = charBtn

        local profBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        profBtn:SetSize(148, 22)
        profBtn:SetPoint("LEFT", charBtn, "RIGHT", 6, 0)
        profBtn:SetScript("OnClick", function()
            local nxtIdx = 1
            for i, p in ipairs(WORLD_DROP_PROFS) do
                if p == PM.worldDropProfFilter then
                    nxtIdx = (i % #WORLD_DROP_PROFS) + 1
                    break
                end
            end
            PM.worldDropProfFilter = WORLD_DROP_PROFS[nxtIdx] or "ALL"
            PM:RefreshWorldDropMatrix()
        end)
        f.profBtn = profBtn

        local typeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        typeBtn:SetSize(124, 22)
        typeBtn:SetPoint("LEFT", profBtn, "RIGHT", 6, 0)
        typeBtn:SetScript("OnClick", function()
            local nxtIdx = 1
            for i, t in ipairs(WORLD_DROP_TYPES) do
                if t == PM.worldDropTypeFilter then
                    nxtIdx = (i % #WORLD_DROP_TYPES) + 1
                    break
                end
            end
            PM.worldDropTypeFilter = WORLD_DROP_TYPES[nxtIdx] or "ALL"
            PM:RefreshWorldDropMatrix()
        end)
        f.typeBtn = typeBtn

        local onlyBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        onlyBtn:SetSize(134, 22)
        onlyBtn:SetPoint("LEFT", typeBtn, "RIGHT", 6, 0)
        onlyBtn:SetScript("OnClick", function()
            PM.worldDropOnlyMissing = not PM.worldDropOnlyMissing
            PM:RefreshWorldDropMatrix()
        end)
        f.onlyBtn = onlyBtn

        local masterJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        masterJump:SetSize(116, 22)
        masterJump:SetPoint("TOPRIGHT", -14, -56)
        FitBtnText(masterJump, "Master Matrix", 6)
        masterJump:SetScript("OnClick", function() PM:OpenMasterMatrix() end)

        -- Filter Row 2 (y = -84): Search Box + Clear
        local searchLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        searchLbl:SetPoint("TOPLEFT", 16, -88)
        searchLbl:SetText("|cffffd100Search:|r")

        local searchBox = CreateFrame("EditBox", "WOWEngineWorldDropSearchBox", f, "InputBoxTemplate")
        searchBox:SetSize(280, 20)
        searchBox:SetPoint("LEFT", searchLbl, "RIGHT", 10, 0)
        searchBox:SetAutoFocus(false)
        searchBox:SetScript("OnTextChanged", function(self)
            PM.worldDropSearch = tostring(self:GetText() or "")
            PM:RefreshWorldDropMatrix()
        end)
        searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        if C and type(C.AttachSearchBoxItemInput) == "function" then
            C.AttachSearchBoxItemInput(searchBox, function(_, itemName)
                PM.worldDropSearch = tostring(itemName or "")
                PM:RefreshWorldDropMatrix()
            end)
        end
        f.searchBox = searchBox

        local clearBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        clearBtn:SetSize(64, 20)
        clearBtn:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)
        FitBtnText(clearBtn, "Clear", 4)
        clearBtn:SetScript("OnClick", function()
            PM.worldDropSearch = ""
            if f.searchBox then f.searchBox:SetText("") end
            PM:RefreshWorldDropMatrix()
        end)

        local learnedNote = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        learnedNote:SetPoint("LEFT", clearBtn, "RIGHT", 10, 0)
        learnedNote:SetPoint("RIGHT", f, "RIGHT", -16, 0)
        learnedNote:SetJustifyH("RIGHT")
        if learnedNote.SetWordWrap then learnedNote:SetWordWrap(false) end
        learnedNote:SetText("Missing counts strictly match selected char's learned profs")
        f.learnedNote = learnedNote

        -- Column Header (y = -112)
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -112)
        colHeader:SetPoint("TOPRIGHT", -14, -112)
        colHeader:SetHeight(24)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        f.chBg = chBg
        ApplyStripColor(chBg, GetMatrixThemeSpec())

        local cols = {
            { x = 8,   w = 244, lbl = "World Drop Recipe / Tome (Req)", j = "LEFT" },
            { x = 256, w = 84,  lbl = "Profession",                     j = "LEFT" },
            { x = 344, w = 74,  lbl = "Lv Range",                       j = "LEFT" },
            { x = 422, w = 162, lbl = "Mob / Drop Source",              j = "LEFT" },
            { x = 588, w = 112, lbl = "Zone",                           j = "LEFT" },
            { x = 704, w = 66,  lbl = "Status",                         j = "RIGHT" },
        }
        for _, col in ipairs(cols) do
            local h = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("LEFT", colHeader, "LEFT", col.x, 0)
            h:SetWidth(col.w)
            h:SetJustifyH(col.j)
            h:SetText("|cffffd100" .. col.lbl .. "|r")
        end

        -- Framed Scroll Container (prevents bottom row & scroll thumb clipping in both Standard WoW & IllusoryBias themes)
        local listBox = CreateFrame("Frame", nil, f, template)
        listBox:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 50)
        if listBox.SetClipsChildren then pcall(listBox.SetClipsChildren, listBox, true) end
        if listBox.SetBackdrop then
            pcall(function()
                listBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                listBox:SetBackdropColor(0.02, 0.06, 0.14, 0.92)
                listBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.45)
            end)
        end
        f.listBox = listBox

        local scroll = CreateFrame("ScrollFrame", "WOWEngineWorldDropMatrixScroll", listBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 10)
        scroll:EnableMouseWheel(true)
        if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local maxR = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
            self:SetVerticalScroll(math.max(0, math.min(maxR, cur - (delta * 87))))
        end)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(776, 330)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Footer
        local vendJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        vendJump:SetSize(104, 24)
        vendJump:SetPoint("BOTTOMLEFT", 14, 12)
        FitBtnText(vendJump, "Vendor Matrix", 4)
        vendJump:SetScript("OnClick", function()
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                NS.VendorRecipeAlert:OpenRecipeMatrix()
            end
        end)

        local bookJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bookJump:SetSize(102, 24)
        bookJump:SetPoint("LEFT", vendJump, "RIGHT", 6, 0)
        FitBtnText(bookJump, "Book Matrix", 4)
        bookJump:SetScript("OnClick", function() PM:OpenBookMatrix() end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(78, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local themeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 116 })
            if themeBtn then
                themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", bookJump, "RIGHT", 8, 0)
        footTxt:SetPoint("RIGHT", themeBtn or closeFoot, "LEFT", -8, 0)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                subPanels = { listBox },
                onThemeChanged = function(frame, _, spec)
                    ApplyStripColor(frame.chBg, spec)
                    if frame:IsShown() then PM:RefreshWorldDropMatrix() end
                end,
            })
        end

        f:HookScript("OnShow", function()
            if NS and NS.Theme and type(NS.Theme.ApplyToFrame) == "function" then
                pcall(NS.Theme.ApplyToFrame, NS.Theme, f)
            end
        end)

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "world_drops", {
                closeBtn = closeBtn, titleFS = title, subFS = sub,
            })
        end

        PM.worldDropFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PM.worldDropFrame)
    end
    PM.worldDropFrame:Show()
    PM.worldDropFrame:Raise()
    PM:RefreshWorldDropMatrix()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if PM.worldDropFrame and PM.worldDropFrame:IsShown() and PM.worldDropFrame.scroll and PM.worldDropFrame.scroll.UpdateScrollChildRect then
                pcall(PM.worldDropFrame.scroll.UpdateScrollChildRect, PM.worldDropFrame.scroll)
            end
        end)
    end
end

function PM:ToggleWorldDropMatrix(initialProfOpt)
    if PM.worldDropFrame and PM.worldDropFrame.IsShown and PM.worldDropFrame:IsShown() then
        PM.worldDropFrame:Hide()
    else
        PM:OpenWorldDropMatrix(initialProfOpt)
    end
end

function PM:RefreshWorldDropMatrix()
    local f = PM.worldDropFrame
    if type(f) ~= "table" or not f.scrollChild then return end

    local realm, faction = NS:GetContextKeys()
    local chars = GetRosterCharsList()
    if #chars == 0 then
        chars = { { name = (C and C.GetPlayerName and C.GetPlayerName()) or "Player" } }
    end
    if PM.worldDropCharIdx < 1 or PM.worldDropCharIdx > #chars then
        PM.worldDropCharIdx = 1
    end
    local selChar = chars[PM.worldDropCharIdx]
    local charName = (selChar and selChar.name) or "Player"
    local charProfs = GetCharacterAllProfessionsSafe(selChar, charName)

    FitBtnText(f.charBtn, "Char: " .. tostring(charName), 6)
    local profLabel = (PM.worldDropProfFilter == "LEARNED") and "Prof: Learned Only" or ("Prof: " .. tostring(PM.worldDropProfFilter or "ALL"))
    FitBtnText(f.profBtn, profLabel, 6)
    local typeLabels = { ALL = "Type: All Drops", RECIPES = "Type: Recipes", BOOKS = "Type: Books/Tomes" }
    FitBtnText(f.typeBtn, typeLabels[PM.worldDropTypeFilter or "ALL"] or "Type: All Drops", 6)
    FitBtnText(f.onlyBtn, PM.worldDropOnlyMissing and "|cff00ff00Only Missing: ON|r" or "Only Missing: OFF", 6)

    local needle = string.lower(tostring(PM.worldDropSearch or ""))
    needle = string.gsub(needle, "^%s*(.-)%s*$", "%1")

    local catalog = PM:BuildWorldDropCatalog()
    local child = f.scrollChild
    local curY = 2
    local drillStartY = nil
    local rowUsed = 0
    local knownCnt, missingCnt, unlearnedProfCnt = 0, 0, 0

    for _, rec in ipairs(catalog) do
        local hasProf = ((tonumber(charProfs[rec.prof]) or 0) >= 1)
        local passProf = (PM.worldDropProfFilter == "ALL")
            or (PM.worldDropProfFilter == "LEARNED" and hasProf)
            or (rec.prof == PM.worldDropProfFilter)
        local passType = (PM.worldDropTypeFilter == "ALL")
            or (PM.worldDropTypeFilter == "BOOKS" and rec.isBook == true)
            or (PM.worldDropTypeFilter == "RECIPES" and rec.isBook ~= true)
        local passSearch = true
        if needle ~= "" then
            local hay = string.lower(table.concat({
                tostring(rec.name or ""),
                tostring(rec.prof or ""),
                tostring(rec.npc or ""),
                tostring(rec.zone or ""),
                tostring(rec.subzone or ""),
                tostring(rec.levelRange or ""),
                tostring(rec.note or ""),
            }, " "))
            passSearch = (string.find(hay, needle, 1, true) ~= nil)
        end

        if passProf and passType and passSearch then
            local state, locLabel = "notlearned", nil
            if hasProf then
                state, locLabel = PM:GetRecipeStatusForChar(charName, rec)
                if state == "known" then
                    knownCnt = knownCnt + 1
                else
                    missingCnt = missingCnt + 1
                end
            else
                unlearnedProfCnt = unlearnedProfCnt + 1
            end

            local showRow = true
            if PM.worldDropOnlyMissing then
                -- Strictly only show genuinely missing recipes for professions this character has learned
                showRow = hasProf and (state ~= "known")
            end

            if showRow then
                rowUsed = rowUsed + 1
                local row = f.rows[rowUsed]
                if not row then
                    row = CreateFrame("Button", nil, child)
                    row:SetSize(776, 28)
                    local bg = row:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints(row)
                    row.bg = bg
                    local sep = row:CreateTexture(nil, "BORDER")
                    sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
                    sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
                    sep:SetHeight(1)
                    if sep.SetColorTexture then sep:SetColorTexture(0.28, 0.44, 0.72, 0.22) end
                    row.sep = sep
                    local hl = row:CreateTexture(nil, "HIGHLIGHT")
                    hl:SetAllPoints(row)
                    if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.45, 0.85, 0.25) end

                    local rName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rName:SetPoint("LEFT", row, "LEFT", 6, 0)
                    rName:SetSize(244, 22)
                    rName:SetJustifyH("LEFT")
                    rName:SetJustifyV("MIDDLE")
                    if rName.SetWordWrap then rName:SetWordWrap(false) end
                    SafeSetMaxLines(rName, 1)
                    row.rName = rName

                    local rProf = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rProf:SetPoint("LEFT", row, "LEFT", 254, 0)
                    rProf:SetSize(84, 22)
                    rProf:SetJustifyH("LEFT")
                    rProf:SetJustifyV("MIDDLE")
                    if rProf.SetWordWrap then rProf:SetWordWrap(false) end
                    SafeSetMaxLines(rProf, 1)
                    row.rProf = rProf

                    local rLv = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rLv:SetPoint("LEFT", row, "LEFT", 342, 0)
                    rLv:SetSize(74, 22)
                    rLv:SetJustifyH("LEFT")
                    rLv:SetJustifyV("MIDDLE")
                    if rLv.SetWordWrap then rLv:SetWordWrap(false) end
                    SafeSetMaxLines(rLv, 1)
                    row.rLv = rLv

                    local rSrc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rSrc:SetPoint("LEFT", row, "LEFT", 420, 0)
                    rSrc:SetSize(162, 22)
                    rSrc:SetJustifyH("LEFT")
                    rSrc:SetJustifyV("MIDDLE")
                    if rSrc.SetWordWrap then rSrc:SetWordWrap(false) end
                    SafeSetMaxLines(rSrc, 1)
                    row.rSrc = rSrc

                    local rZone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rZone:SetPoint("LEFT", row, "LEFT", 586, 0)
                    rZone:SetSize(112, 22)
                    rZone:SetJustifyH("LEFT")
                    rZone:SetJustifyV("MIDDLE")
                    if rZone.SetWordWrap then rZone:SetWordWrap(false) end
                    SafeSetMaxLines(rZone, 1)
                    row.rZone = rZone

                    local rStat = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    rStat:SetPoint("LEFT", row, "LEFT", 702, 0)
                    rStat:SetSize(66, 22)
                    rStat:SetJustifyH("RIGHT")
                    rStat:SetJustifyV("MIDDLE")
                    if rStat.SetWordWrap then rStat:SetWordWrap(false) end
                    SafeSetMaxLines(rStat, 1)
                    row.rStat = rStat

                    row:SetScript("OnEnter", function(self)
                        if not GameTooltip or type(self.recData) ~= "table" then return end
                        local d = self.recData
                        C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, PM.worldDropFrame, function(tt, hasBlizz)
                            if not hasBlizz then
                                tt:AddLine("|cffffd100" .. tostring(d.name) .. "|r")
                            end
                            local kindStr = d.isBook and "|cff33ddddProfession Book / Tome|r" or "|cffa335eeWorld Drop Recipe|r"
                            tt:AddLine("Type: " .. kindStr .. "   Profession: |cff00aeff" .. tostring(d.prof) .. "|r (Req " .. tostring(d.reqSkill or 0) .. ")", 1, 1, 1)
                            tt:AddLine("Level Range: |cffffd100" .. tostring(d.levelRange or "Lv 15-60") .. "|r", 1, 1, 1)
                            tt:AddLine("Drop Source: |cffffffff" .. tostring(d.npc or "World Drop") .. "|r", 0.9, 0.95, 1.0)
                            local locStr = tostring(d.zone or "Azeroth")
                            if d.subzone and d.subzone ~= "" then locStr = locStr .. " — " .. tostring(d.subzone) end
                            if d.x and d.y then locStr = locStr .. string.format(" (%.1f, %.1f)", d.x, d.y) end
                            tt:AddLine("Zone / Coords: |cff00aeff" .. locStr .. "|r", 0.8, 0.92, 1.0)
                            tt:AddLine("Binding: " .. (d.bop and "|cffff4444Bind on Pickup (BoP)|r" or "|cff00ff00Tradeable (BoE / AH)|r"), 1, 1, 1)
                            tt:AddLine("Character (" .. tostring(self.charName or "?") .. "): " .. tostring(self.statusTip or ""), 1, 1, 1)
                            if d.note then
                                tt:AddLine("Note: " .. tostring(d.note), 0.85, 0.85, 0.85, true)
                            end
                            tt:AddLine(" ")
                            tt:AddLine("Click row to pin farming zone on map (visual guidance).", 0.25, 0.95, 0.45)
                        end)
                    end)
                    row:SetScript("OnLeave", function()
                        if GameTooltip then GameTooltip:Hide() end
                    end)
                    row:SetScript("OnClick", function(self)
                        if type(self.recData) == "table" then
                            LocateRecipeTarget(self.recData)
                        end
                    end)

                    f.rows[rowUsed] = row
                end

                row.recData = rec
                row.charName = charName
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                if row.bg and row.bg.SetColorTexture then
                    ApplyRowStripeColor(row.bg, rowUsed % 2 == 0, false)
                end

                local bookTag = (rec.isBook == true) and "|cff33dddd[Book]|r " or ""
                local bopTag = (rec.bop == true) and " |cffff4444[BoP]|r" or ""
                local reqTag = (tonumber(rec.reqSkill) or 0) > 0 and string.format(" |cffaaaaaa(%d)|r", rec.reqSkill) or ""
                FitHeaderFont(row.rName, bookTag .. "|cffffffff" .. tostring(rec.name) .. "|r" .. bopTag .. reqTag, 242, 10.5)
                FitHeaderFont(row.rProf, hasProf and ("|cff00aeff" .. tostring(rec.prof) .. "|r") or ("|cff777777" .. tostring(rec.prof) .. "|r"), 82, 10.5)
                FitHeaderFont(row.rLv, "|cffffd100" .. tostring(rec.levelRange or "Lv 15-60") .. "|r", 72, 10)
                FitHeaderFont(row.rSrc, "|cffe0d6ff" .. tostring(rec.npc or "World Drop") .. "|r", 160, 10)
                FitHeaderFont(row.rZone, "|cffcccccc" .. tostring(rec.zone or "Azeroth") .. "|r", 110, 10)

                if not hasProf then
                    row.rStat:SetText("|cff777777No Prof|r")
                    row.statusTip = "|cff888888Profession not learned on this character (excluded from missing count).|r"
                elseif state == "known" then
                    row.rStat:SetText("|cff00ff00Known|r")
                    row.statusTip = "|cff00ff00Known|r"
                elseif state == "owned" then
                    row.rStat:SetText("|cff33dddd" .. tostring(locLabel or "Bag") .. "|r")
                    row.statusTip = "|cff33ddddOwned in " .. tostring(locLabel or "Bag/Bank") .. "|r"
                else
                    local mySk = tonumber(charProfs[rec.prof]) or 0
                    if mySk >= (tonumber(rec.reqSkill) or 0) and mySk > 0 then
                        row.rStat:SetText("|cffffd100Ready|r")
                        row.statusTip = string.format("|cffffd100Missing — Ready to learn (Skill %d / %d)|r", mySk, tonumber(rec.reqSkill) or 0)
                    else
                        row.rStat:SetText("|cffff7755Missing|r")
                        row.statusTip = string.format("|cffff7755Missing (Skill %d / %d)|r", mySk, tonumber(rec.reqSkill) or 0)
                    end
                end

                row:Show()
                curY = curY + 29
            end
        end
    end

    for i = rowUsed + 1, #f.rows do
        f.rows[i]:Hide()
    end

    local viewH = (f.scroll and f.scroll.GetHeight and f.scroll:GetHeight()) or 330
    if viewH < 200 then viewH = 330 end
    child:SetSize(776, math.max(viewH, curY + 42))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end
    if f.scroll and f.scroll.GetVerticalScroll and f.scroll.GetVerticalScrollRange and f.scroll.SetVerticalScroll then
        local maxR = f.scroll:GetVerticalScrollRange() or 0
        if (f.scroll:GetVerticalScroll() or 0) > maxR then
            f.scroll:SetVerticalScroll(math.max(0, maxR))
        end
    end

    f.subtitle:SetText(string.format("%s (%s) — %s | Verified WoW: Forever (1.60.1) World Drop Recipes, Patterns, Formulas, Schematics, Plans & Tomes.",
        NS:GetDisplayRealmName(realm), tostring(faction), tostring(charName)))
    f.footTxt:SetText(string.format("|cff00ff00%d Known|r • |cffffd100%d Missing|r • Showing %d", knownCnt, missingCnt, rowUsed))
end

-- ============================================================
-- FU-022 / FU-039: MULTI-HUB AUCTIONATOR/AUCTIONEER BoE RECIPE RESALE MATRIX (WoW: Forever 1.60.1)
-- Separate Hub Buckets: Booty Bay AH, Merchant AH, Horde AH, Alliance AH (<24h Freshness)
-- ============================================================
PM.boeResaleFrame = nil
PM.boeResaleHubFilter = nil -- nil = auto-detect on open; "ALL", "booty_bay", "merchant", "horde", "alliance"
PM.boeResaleHubManual = false
PM.boeResaleProfFilter = "ALL"
PM.boeResaleSortMode = "PROFIT" -- "PROFIT", "CLOSEST", "AH_PRICE", "LISTED", "NAME", "PROF", "VENDOR_COST", "SCAN_AGE"
PM.boeResaleSortAsc = false     -- toggles ascending/descending when clicking the active column header
PM.boeResaleOnlyProfitable = false
PM.boeResaleSearch = ""

local BOE_RESALE_HUB_ORDER = (C and C.AH_HUB_ORDER) or { "ALL", "booty_bay", "merchant", "horde", "alliance" }
local BOE_RESALE_HUB_LABELS = (C and C.AH_HUB_LABELS) or {
    ALL = "All Hubs", booty_bay = "Booty Bay AH", merchant = "Merchant AH", horde = "Horde AH", alliance = "Alliance AH",
}
local BOE_RESALE_HUB_SHORT = (C and C.AH_HUB_SHORT) or {
    ALL = "All Hubs", booty_bay = "BB AH", merchant = "Merch AH", horde = "Horde AH", alliance = "Ally AH",
}
local BOE_RESALE_STALE_PROMPT = "Plz refresh Auctionator/Auctioneer (<24h) for live prices"

local BOE_RESALE_PROF_ORDER = {
    "ALL", "Alchemy", "Blacksmithing", "Cooking", "Enchanting",
    "Engineering", "First Aid", "Leatherworking", "Tailoring",
}
local BOE_RESALE_SORT_ORDER = { "PROFIT", "CLOSEST", "AH_PRICE", "LISTED", "NAME", "PROF", "VENDOR_COST", "SCAN_AGE" }
local BOE_RESALE_SORT_DEFAULT_ASC = {
    PROFIT      = false,
    CLOSEST     = true,
    AH_PRICE    = false,
    LISTED      = false,
    NAME        = true,
    PROF        = true,
    VENDOR_COST = true,
    SCAN_AGE    = true,
}
local BOE_RESALE_SORT_LABELS = {
    PROFIT      = "Sort: Profit",
    CLOSEST     = "Sort: Zone / Dist",
    AH_PRICE    = "Sort: AH Price",
    LISTED      = "Sort: Listed Cnt",
    NAME        = "Sort: Recipe",
    PROF        = "Sort: Profession",
    VENDOR_COST = "Sort: Vendor Cost",
    SCAN_AGE    = "Sort: Scan Age",
}

-- FU-040: Player position & vendor distance helpers for Closest Vendor sorting
local BOE_ZONE_ALIASES = {
    ["stormwind city"]            = "stormwind",
    ["the exodar"]                = "exodar",
    ["stonetalon"]                = "stonetalon mountains",
    ["stranglethorn vale"]        = "stranglethorn",
    ["the cape of stranglethorn"] = "stranglethorn",
    ["northern stranglethorn"]    = "stranglethorn",
    ["the hinterlands"]           = "hinterlands",
    ["northern barrens"]          = "the barrens",
    ["barrens"]                   = "the barrens",
}

local function CanonicalBoEZone(zoneName)
    if type(zoneName) ~= "string" then return "" end
    if C and type(C.IsSecret) == "function" and C.IsSecret(zoneName) then return "" end
    local z = string.lower((string.gsub(zoneName, "^%s*(.-)%s*$", "%1")))
    return BOE_ZONE_ALIASES[z] or z
end

local function IsInstanceLikeZone(zoneStr, noteStr)
    local blob = string.lower(tostring(zoneStr or "") .. " " .. tostring(noteStr or ""))
    return (string.find(blob, "depths", 1, true) ~= nil)
        or (string.find(blob, "spire", 1, true) ~= nil)
        or (string.find(blob, "stratholme", 1, true) ~= nil)
        or (string.find(blob, "scholomance", 1, true) ~= nil)
        or (string.find(blob, "dire maul", 1, true) ~= nil)
        or (string.find(blob, "inside dungeon", 1, true) ~= nil)
        or (string.find(blob, "instance", 1, true) ~= nil)
        or (string.find(blob, "raid", 1, true) ~= nil)
        or (string.find(blob, "uldaman", 1, true) ~= nil)
        or (string.find(blob, "gnomeregan", 1, true) ~= nil)
end

local function GetPlayerZoneAndCoordsSafe()
    local pZone = ""
    if type(GetRealZoneText) == "function" then
        local ok, z = pcall(GetRealZoneText)
        if ok and type(z) == "string" and z ~= "" then pZone = CanonicalBoEZone(z) end
    end
    if pZone == "" and type(GetZoneText) == "function" then
        local ok, z = pcall(GetZoneText)
        if ok and type(z) == "string" and z ~= "" then pZone = CanonicalBoEZone(z) end
    end

    local px, py = nil, nil
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" and type(C_Map.GetPlayerMapPosition) == "function" then
        local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and type(mapID) == "number" and mapID > 0 then
            local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
            if okP and type(pos) == "table" and type(pos.GetXY) == "function" then
                local okXY, x, y = pcall(pos.GetXY, pos)
                if okXY and type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) then
                    px, py = x * 100, y * 100
                end
            end
        end
    end
    if (not px or not py) and type(GetPlayerMapPosition) == "function" then
        local okP, x, y = pcall(GetPlayerMapPosition, "player")
        if okP and type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) then
            px, py = x * 100, y * 100
        end
    end
    return pZone, px, py
end

-- Returns (distTier, distValue, isSameZone)
-- Tier 1: Same zone with numeric coords (Euclidean distance in map units)
-- Tier 2: Same zone without coords
-- Tier 3: Other outdoor zone with coords
-- Tier 4: Instance / dungeon / unknown location
local function ComputeVendorDistanceMetric(rec, pZone, px, py)
    local vZone = CanonicalBoEZone(rec and rec.zone)
    local vx = tonumber(rec and rec.x)
    local vy = tonumber(rec and rec.y)
    local hasCoords = (vx ~= nil and vy ~= nil and vx > 0 and vy > 0)
    local isInst = IsInstanceLikeZone(rec and rec.zone, rec and rec.note)

    if pZone ~= "" and vZone ~= "" and vZone == pZone then
        if hasCoords and px and py then
            local dx = vx - px
            local dy = vy - py
            return 1, math.sqrt((dx * dx) + (dy * dy)), true
        end
        return 2, 999, true
    end
    if isInst or not hasCoords then
        return 4, 9999, false
    end
    return 3, 1000, false
end

local function FormatResaleCopper(copper, signed)
    local n = tonumber(copper)
    if not n then return "|cff888888No Scan Data|r" end
    local neg = (n < 0)
    local absN = math.floor(math.abs(n) + 0.5)
    local g = math.floor(absN / 10000)
    local s = math.floor((absN % 10000) / 100)
    local c = absN % 100
    local str
    if g > 0 then
        str = string.format("%dg %02ds", g, s)
    elseif s > 0 then
        str = string.format("%ds %02dc", s, c)
    else
        str = string.format("%dc", c)
    end
    if signed then
        if neg then
            return "|cffff6655-" .. str .. "|r"
        elseif absN > 0 then
            return "|cff00ff88+" .. str .. "|r"
        else
            return "|cffcccccc0c|r"
        end
    end
    return "|cffffd100" .. str .. "|r"
end

local function EstimateVendorBuyCopper(itemID, explicitCost, reqSkill)
    local exp = tonumber(explicitCost)
    if exp and exp > 0 then
        return exp, false
    end
    if itemID and C and type(C.GetItemInfo) == "function" then
        local _, _, _, _, _, _, _, _, _, _, sellPrice = C.GetItemInfo(itemID)
        local sp = tonumber(sellPrice)
        if sp and sp > 0 then
            -- Standard WoW vendor buy price is 4x item sell price
            return sp * 4, true
        end
    end
    local sk = tonumber(reqSkill) or 0
    if sk >= 275 then return 20000, true end
    if sk >= 200 then return 10000, true end
    if sk >= 125 then return 4000, true end
    if sk >= 50  then return 1000, true end
    return 250, true
end

local function IsBoERecipeCandidate(rec)
    if type(rec) ~= "table" then return false end
    if rec.bop == true or rec.soulbound == true then return false end
    local src = string.lower(tostring(rec.sourceType or rec.originType or ""))
    if src == "quest" or src == "trainer" then return false end
    local note = string.lower(tostring(rec.note or rec.repNote or ""))
    if string.find(note, "bind on pickup", 1, true)
        or string.find(note, "(bop)", 1, true)
        or string.find(note, "soulbound", 1, true)
        or string.find(note, "quest only", 1, true)
        or string.find(note, "trainer only", 1, true) then
        return false
    end
    return true
end

local AH_SCAN_MAX_AGE_SEC = (C and C.AH_SCAN_MAX_AGE_SECONDS) or 86400

local function FormatScanAgeCompact(ageSec)
    local s = tonumber(ageSec)
    if not s or s < 0 then return nil end
    if s < 60 then
        return "<1m ago"
    elseif s < 3600 then
        return string.format("%dm ago", math.floor(s / 60))
    elseif s < 86400 then
        return string.format("%dh ago", math.floor(s / 3600))
    else
        return string.format("%dd ago", math.floor(s / 86400))
    end
end

function PM:GetBoEResaleItemIDs()
    local _, faction = NS:GetContextKeys()
    local ids = {}
    local seen = {}
    local vra = NS and NS.VendorRecipeAlert
    if vra and type(vra.GetFactionVendors) == "function" then
        local okV, vendors = pcall(vra.GetFactionVendors, vra, faction)
        if okV and type(vendors) == "table" then
            -- ERR-026: GetFactionVendors returns a dictionary keyed by npcID/slug, so use pairs() not ipairs()
            for _, v in pairs(vendors) do
                if type(v) == "table" and type(v.recipes) == "table" then
                    for _, r in pairs(v.recipes) do
                        if IsBoERecipeCandidate(r) then
                            local idNum = tonumber(r.itemID)
                            if idNum and idNum > 0 and not seen[idNum] then
                                seen[idNum] = true
                                table.insert(ids, idNum)
                            end
                        end
                    end
                end
            end
        end
    end
    if type(NS.PROFESSION_BOOK_RECIPES) == "table" then
        for _, bk in ipairs(NS.PROFESSION_BOOK_RECIPES) do
            local isVendorBook = (type(bk) == "table") and (bk.originType == "vendor" or bk.sourceType == "Vendor")
            if isVendorBook and IsBoERecipeCandidate(bk) then
                local fac = bk.faction or "Neutral"
                if fac == "Neutral" or fac == "Both" or fac == faction then
                    local idNum = tonumber(bk.itemID)
                    if idNum and idNum > 0 and not seen[idNum] then
                        seen[idNum] = true
                        table.insert(ids, idNum)
                    end
                end
            end
        end
    end
    return ids
end

-- ERR-026: Collect all BoE resale recipes + Mats/Reagents/Craftables + Bank items as { itemID, name } descriptors for unified hub capture
function PM:GetAllTrackedEconomyItems()
    local _, faction = NS:GetContextKeys()
    local items = {}
    local seen = {}
    local function push(idVal, nameVal)
        local idNum = tonumber(idVal)
        if idNum and idNum > 0 and not seen[idNum] then
            seen[idNum] = true
            table.insert(items, { itemID = idNum, name = (type(nameVal) == "string" and nameVal ~= "") and nameVal or nil })
        end
    end

    local vra = NS and NS.VendorRecipeAlert
    if vra and type(vra.GetFactionVendors) == "function" then
        local okV, vendors = pcall(vra.GetFactionVendors, vra, faction)
        if okV and type(vendors) == "table" then
            for _, v in pairs(vendors) do
                if type(v) == "table" and type(v.recipes) == "table" then
                    for _, r in pairs(v.recipes) do
                        if IsBoERecipeCandidate(r) then
                            push(r.itemID, r.name)
                        end
                    end
                end
            end
        end
    end
    if type(NS.PROFESSION_BOOK_RECIPES) == "table" then
        for _, bk in ipairs(NS.PROFESSION_BOOK_RECIPES) do
            if type(bk) == "table" and (bk.originType == "vendor" or bk.sourceType == "Vendor") and IsBoERecipeCandidate(bk) then
                local fac = bk.faction or "Neutral"
                if fac == "Neutral" or fac == "Both" or fac == faction then
                    push(bk.itemID, bk.name)
                end
            end
        end
    end
    if type(PM.FOREVER_MATS_ECONOMY_CATALOG) == "table" then
        for _, entry in ipairs(PM.FOREVER_MATS_ECONOMY_CATALOG) do
            if type(entry) == "table" then
                push(entry.matID or entry.itemID, entry.label or entry.name)
                if type(entry.reagents) == "table" then
                    for _, rg in ipairs(entry.reagents) do
                        if type(rg) == "table" then
                            push(rg.matID or rg.itemID, rg.label or rg.name)
                        end
                    end
                end
            end
        end
    end
    if NS and NS.BankSorter and type(NS.BankSorter.GetOwnedItemCountsAcrossRoster) == "function" then
        local okI, inv = pcall(NS.BankSorter.GetOwnedItemCountsAcrossRoster, NS.BankSorter)
        if okI and type(inv) == "table" and type(inv.bankByItem) == "table" then
            for idNum in pairs(inv.bankByItem) do
                push(idNum, nil)
            end
        end
    end
    return items
end

function PM:BuildBoEResaleCatalog(hubKeyOpt)
    local _, faction = NS:GetContextKeys()
    local activeHub = (hubKeyOpt and BOE_RESALE_HUB_LABELS[hubKeyOpt]) and hubKeyOpt or (PM.boeResaleHubFilter or "ALL")
    local out = {}
    local seen = {}

    local function pushCandidate(entry)
        if not IsBoERecipeCandidate(entry) then return end
        local idNum = tonumber(entry.itemID)
        local name = tostring(entry.name or "")
        if name == "" then return end
        local key = (idNum and idNum > 0) and ("id:" .. tostring(idNum)) or ("n:" .. string.lower(name) .. "::" .. string.lower(tostring(entry.npc or "")))
        if seen[key] then return end
        seen[key] = true

        local vendorCopper, isEstCost = EstimateVendorBuyCopper(idNum, entry.costCopper or entry.vendorCost, entry.reqSkill)
        local ahPrice, listedCount, hasFreshScan, isStaleScan, scanAgeSec, ahSource = nil, nil, false, false, nil, nil
        local ahHubKey, ahHubLabel, ahHubShort, hubBreakdown = activeHub, BOE_RESALE_HUB_LABELS[activeHub] or "All Hubs", BOE_RESALE_HUB_SHORT[activeHub] or "All Hubs", nil
        if idNum and C and type(C.GetAuctionHouseItemData) == "function" then
            local okAH, ahData = pcall(C.GetAuctionHouseItemData, idNum, nil, AH_SCAN_MAX_AGE_SEC, activeHub, name)
            if okAH and type(ahData) == "table" then
                scanAgeSec = ahData.ageSeconds
                ahSource = ahData.source
                hubBreakdown = ahData.hubBreakdown
                if ahData.hubKey then
                    ahHubKey = ahData.hubKey
                    ahHubLabel = ahData.hubLabel or BOE_RESALE_HUB_LABELS[ahData.hubKey] or ahData.hubKey
                    ahHubShort = ahData.hubShort or BOE_RESALE_HUB_SHORT[ahData.hubKey] or ahHubLabel
                end
                if ahData.isFresh == true and type(ahData.price) == "number" and ahData.price > 0
                    and type(ahData.ageSeconds) == "number" and ahData.ageSeconds < AH_SCAN_MAX_AGE_SEC then
                    ahPrice = ahData.price
                    listedCount = ahData.listedCount
                    hasFreshScan = true
                elseif ahData.isStale == true then
                    -- Strictly suppress stale (>= 24h) buyout prices & profits
                    isStaleScan = true
                end
            end
        end

        local estProfit = nil
        if hasFreshScan and type(ahPrice) == "number" and ahPrice > 0 then
            -- Net resale profit after standard 5% Auction House cut (fresh <24h hub data only)
            estProfit = math.floor((ahPrice * 0.95) - vendorCopper)
        end

        table.insert(out, {
            itemID = idNum,
            name = name,
            prof = tostring(entry.prof or "Cooking"),
            reqSkill = tonumber(entry.reqSkill) or 0,
            npc = tostring(entry.npc or "Vendor"),
            npcID = tonumber(entry.npcID),
            zone = tostring(entry.zone or "Azeroth"),
            subzone = entry.subzone,
            x = tonumber(entry.x),
            y = tonumber(entry.y),
            limited = (entry.limited == true),
            vendorCopper = vendorCopper,
            isEstCost = isEstCost,
            ahPrice = ahPrice,
            listedCount = listedCount,
            hasScan = hasFreshScan,
            hasFreshScan = hasFreshScan,
            isStaleScan = isStaleScan,
            scanAgeSec = scanAgeSec,
            ahSource = ahSource,
            ahHubKey = ahHubKey,
            ahHubLabel = ahHubLabel,
            ahHubShort = ahHubShort,
            hubBreakdown = hubBreakdown,
            estProfit = estProfit,
            note = entry.note,
            sourceType = "Vendor",
        })
    end

    -- Authoritative live MERCHANT_SHOW vendor stock overrides (ERR-024 / ERR-026)
    local liveMerchantByID = {}
    local liveMerchantByName = {}
    if type(WOWEngineDB) == "table" and type(WOWEngineDB.vendorRecipeSightings) == "table" then
        for npcKey, sData in pairs(WOWEngineDB.vendorRecipeSightings) do
            if type(sData) == "table" and sData.source == "merchant" and type(sData.recipes) == "table" then
                local sid = tonumber(sData.npcID) or tonumber(npcKey)
                if sid then liveMerchantByID[sid] = sData end
                if type(sData.name) == "string" and sData.name ~= "" then
                    liveMerchantByName[string.lower(sData.name)] = sData
                end
            end
        end
    end

    -- 1. Verified faction-available & neutral WoW: Forever vendor recipes (pairs() on dictionary!)
    local vra = NS and NS.VendorRecipeAlert
    local vendors = nil
    if vra and type(vra.GetFactionVendors) == "function" then
        local okV, vTbl = pcall(vra.GetFactionVendors, vra, faction)
        if okV and type(vTbl) == "table" and next(vTbl) ~= nil then
            vendors = vTbl
        end
    end
    if (not vendors) and vra and type(vra.VENDOR_RECIPES) == "table" then
        vendors = {}
        for vKey, v in pairs(vra.VENDOR_RECIPES) do
            if type(v) == "table" then
                local vFac = v.faction or "Neutral"
                if vFac == "Neutral" or vFac == "Both" or (not faction) or vFac == faction then
                    vendors[vKey] = v
                end
            end
        end
    end
    if type(vendors) == "table" then
        for vKey, v in pairs(vendors) do
            if type(v) == "table" then
                local vnID = tonumber(v.npcID) or tonumber(vKey)
                local vLow = (type(v.name) == "string" and v.name ~= "") and string.lower(v.name) or nil
                local liveM = (vnID and liveMerchantByID[vnID]) or (vLow and liveMerchantByName[vLow]) or nil
                local recSource = (type(liveM) == "table" and type(liveM.recipes) == "table") and liveM.recipes or v.recipes
                local effVX, effVY, effVSub, effVMap, isDynV = v.x, v.y, v.subzone, v.mapID, false
                if vra and type(vra.GetEffectiveVendorCoords) == "function" then
                    local dx, dy, dsub, dmap, ddyn = vra:GetEffectiveVendorCoords(vnID, v)
                    if dx and dy then
                        effVX, effVY = dx, dy
                        effVSub = dsub or effVSub
                        effVMap = dmap or effVMap
                        isDynV = (ddyn == true)
                    end
                end
                if type(recSource) == "table" then
                    for _, r in pairs(recSource) do
                        if type(r) == "table" and r.bop ~= true then
                            local isLim = (r.limited == true) or (type(r.repNote) == "string" and string.find(string.lower(r.repNote), "limited", 1, true) ~= nil)
                            local baseNote = r.note or r.repNote or (isLim and "Limited stock vendor recipe (BoE)" or "Vendor recipe (BoE)")
                            pushCandidate({
                                itemID = r.itemID,
                                name = r.name,
                                prof = r.prof or v.prof,
                                reqSkill = r.reqSkill,
                                npc = v.name,
                                npcID = vnID,
                                mapID = effVMap,
                                zone = v.zone,
                                subzone = effVSub,
                                x = effVX,
                                y = effVY,
                                dynamicSpawn = isDynV or nil,
                                limited = isLim,
                                costCopper = r.costCopper,
                                bop = r.bop,
                                repNote = r.repNote,
                                note = isDynV and (tostring(baseNote) .. " [Found Live]") or baseNote,
                            })
                        end
                    end
                end
            end
        end
    end

    -- 2. Verified BoE Vendor Profession Books & Manuals (originType == "vendor", Neutral/Both/faction)
    if type(NS.PROFESSION_BOOK_RECIPES) == "table" then
        local vra = NS and NS.VendorRecipeAlert
        for _, bk in ipairs(NS.PROFESSION_BOOK_RECIPES) do
            if type(bk) == "table" and bk.bop ~= true and (bk.originType == "vendor" or bk.sourceType == "Vendor") then
                local fac = bk.faction or "Neutral"
                if fac == "Neutral" or fac == "Both" or fac == faction then
                    local effBX, effBY, effBSub, effBMap, isDynB = bk.x, bk.y, bk.subzone, bk.mapID, false
                    if vra and type(vra.GetEffectiveVendorCoords) == "function" then
                        local dx, dy, dsub, dmap, ddyn = vra:GetEffectiveVendorCoords(bk.npcID, bk)
                        if dx and dy then
                            effBX, effBY = dx, dy
                            effBSub = dsub or effBSub
                            effBMap = dmap or effBMap
                            isDynB = (ddyn == true)
                        end
                    end
                    local baseNote = bk.note or "Vendor manual/book (BoE)"
                    pushCandidate({
                        itemID = bk.itemID,
                        name = bk.name,
                        prof = bk.prof,
                        reqSkill = bk.reqSkill,
                        npc = bk.npc or "Vendor",
                        npcID = bk.npcID,
                        mapID = effBMap,
                        zone = bk.zone,
                        subzone = effBSub,
                        x = effBX,
                        y = effBY,
                        dynamicSpawn = isDynB or nil,
                        limited = bk.limited,
                        costCopper = bk.costCopper,
                        bop = bk.bop,
                        note = isDynB and (tostring(baseNote) .. " [Found Live]") or baseNote,
                    })
                end
            end
        end
    end

    return out
end

-- ============================================================
-- FU-040: 3D VENDOR MODEL PREVIEW & PIN LOCATION PANEL (BoE Resale Matrix)
-- Dual-themed, nil-safe PlayerModel with drag-to-rotate, scroll/button zoom & fallback label
-- ============================================================
PM.boeVendorPreviewFrame = nil
PM.boeSelectedRecipeKey = nil

local function PinBoEVendorLocation(rec)
    if type(rec) ~= "table" then return end
    if type(LocateRecipeTarget) == "function" then
        LocateRecipeTarget(rec)
    elseif NS and NS.MapPins and type(NS.MapPins.SetPin) == "function" and rec.zone and rec.x and rec.y then
        NS.MapPins:SetPin(rec.zone, rec.x, rec.y, tostring(rec.name or "BoE Recipe") .. " — " .. tostring(rec.npc or "Vendor"), {
            kind = "vendor",
            npcID = rec.npcID,
            npcName = rec.npc,
            recipeName = rec.name,
            itemID = rec.itemID,
            spellID = rec.spellID,
        })
    end
end

function PM:HideBoEVendorPreview()
    if PM.boeVendorPreviewFrame and PM.boeVendorPreviewFrame.Hide then
        pcall(PM.boeVendorPreviewFrame.Hide, PM.boeVendorPreviewFrame)
    end
end

local function ApplyVendorPreviewZoom(model, delta)
    if type(model) ~= "table" then return end
    local curZ = tonumber(model._zoom) or 0.15
    local nextZ = math.max(-0.25, math.min(0.85, curZ + (tonumber(delta) or 0)))
    model._zoom = nextZ
    if type(model.SetPortraitZoom) == "function" then
        pcall(model.SetPortraitZoom, model, math.max(0, nextZ))
    end
    if type(model.SetCamDistanceScale) == "function" then
        local scale = math.max(0.55, math.min(2.10, 1.15 - (nextZ * 0.65)))
        pcall(model.SetCamDistanceScale, model, scale)
    end
end

local function AnchorVendorPreviewBesideMatrix(pf)
    if type(pf) ~= "table" then return end
    pf:ClearAllPoints()
    local mf = PM.boeResaleFrame
    if type(mf) == "table" and mf.IsShown and mf:IsShown() then
        local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1366
        local mRight = (mf.GetRight and mf:GetRight()) or 0
        if (uiW - mRight) >= 312 then
            pf:SetPoint("TOPLEFT", mf, "TOPRIGHT", 8, 0)
        else
            pf:SetPoint("TOPRIGHT", mf, "TOPLEFT", -8, 0)
        end
    else
        pf:SetPoint("CENTER", UIParent, "CENTER", 260, 14)
    end
end

-- ERR-030: Verified fallback NPC ID table for 3D Vendor Model Preview (WoW: Forever 1.60.1)
PM.VENDOR_PREVIEW_NPC_IDS = {
    ["mahnott"] = 3077, ["mahnott roughwound"] = 3077,
    ["yonada"] = 5944, ["jandia"] = 4877, ["montarr"] = 4878, ["ogg'marr"] = 4879,
    ["crazk sparks"] = 2838, ["nerrist"] = 1148, ["christoph jeffcoat"] = 2393,
    ["derak nightfall"] = 2397, ["keena"] = 2821, ["blizrik buckshot"] = 8131,
    ["kriggon talsone"] = 4305, ["amy davenport"] = 777, ["bliztik"] = 2481,
    ["nandar branson"] = 2380, ["hammon karwn"] = 2810, ["jannos ironwill"] = 1471,
    ["kelsey yance"] = 2664, ["old man heming"] = 2626, ["glyx brewright"] = 2848,
    ["kilxx"] = 3495, ["grimtak"] = 3172, ["tari'qa"] = 3482, ["zargh"] = 3481,
    ["micha yance"] = 2381, ["killian sanatha"] = 5748, ["wik'tar"] = 11969,
    ["balai lok'wein"] = 13476, ["deneb walker"] = 2805, ["laird"] = 4166,
    ["pexmit"] = 266901,
}

local function ResolveVendorPreviewIds(rec)
    local npcID = tonumber(rec and rec.npcID)
    local displayID = tonumber(rec and rec.displayID)
    local lowName = (type(rec and rec.npc) == "string" and rec.npc ~= "") and string.lower(rec.npc) or ""
    if (not npcID or npcID <= 0) and lowName ~= "" then
        local vra = NS and NS.VendorRecipeAlert
        if vra and type(vra.VENDOR_BY_NAME) == "table" and type(vra.VENDOR_BY_NAME[lowName]) == "table" then
            npcID = tonumber(vra.VENDOR_BY_NAME[lowName].npcID)
        end
    end
    if (not npcID or npcID <= 0) and lowName ~= "" and type(WOWEngineDB) == "table" and type(WOWEngineDB.vendorRecipeSightings) == "table" then
        for sKey, sVal in pairs(WOWEngineDB.vendorRecipeSightings) do
            if type(sVal) == "table" and type(sVal.name) == "string" and string.lower(sVal.name) == lowName then
                local sid = tonumber(sVal.npcID) or tonumber(sKey)
                if sid and sid > 0 then
                    npcID = sid
                    break
                end
            end
        end
    end
    if (not npcID or npcID <= 0) and lowName ~= "" then
        npcID = PM.VENDOR_PREVIEW_NPC_IDS[lowName]
    end
    return npcID, displayID
end

local function ApplyVendorPreviewModel(pf, npcID, displayID, vendorName)
    if type(pf) ~= "table" or not pf.model then return false end
    local modelLoaded = false
    if type(pf.model.ClearModel) == "function" then
        pcall(pf.model.ClearModel, pf.model)
    end
    pf.model._facing = 0.15
    pf.model._zoom = 0.15
    pf.model:Show()

    if displayID and displayID > 0 and type(pf.model.SetDisplayInfo) == "function" then
        local okD = pcall(pf.model.SetDisplayInfo, pf.model, displayID)
        if okD then modelLoaded = true end
    end
    if not modelLoaded and npcID and npcID > 0 and type(pf.model.SetCreature) == "function" then
        local okC = pcall(pf.model.SetCreature, pf.model, npcID)
        if okC then modelLoaded = true end
    end
    if not modelLoaded and type(pf.model.SetUnit) == "function" and type(UnitName) == "function" then
        for _, unitTok in ipairs({ "npc", "target" }) do
            local okU, uName = pcall(UnitName, unitTok)
            if okU and type(uName) == "string" and string.lower(uName) == string.lower(tostring(vendorName or "")) then
                local okS = pcall(pf.model.SetUnit, pf.model, unitTok)
                if okS then
                    modelLoaded = true
                    break
                end
            end
        end
    end

    if modelLoaded then
        if type(pf.model.SetFacing) == "function" then pcall(pf.model.SetFacing, pf.model, 0.15) end
        ApplyVendorPreviewZoom(pf.model, 0)
        pf.model:Show()
        if pf.fallbackTxt then pf.fallbackTxt:Hide() end
        if pf.dragHint then pf.dragHint:Show() end
    else
        pf.model:Hide()
        if pf.fallbackTxt then
            pf.fallbackTxt:SetText(string.format("|cffaaaaaa3D model unavailable for %s\n(NPC ID missing or not cached)\nUse Pin Location to find vendor.|r", tostring(vendorName or "Vendor")))
            pf.fallbackTxt:Show()
        end
        if pf.dragHint then pf.dragHint:Hide() end
    end
    return modelLoaded
end

function PM:ShowBoEVendorPreview(rec)
    if type(rec) ~= "table" then return end
    local pf = PM.boeVendorPreviewFrame
    if not pf then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        pf = CreateFrame("Frame", "WOWEngineBoEVendorPreviewFrame", UIParent, template)
        pf:SetSize(304, 412)
        pf:SetFrameStrata("HIGH")
        pf:SetToplevel(true)
        pf:SetClampedToScreen(true)
        pf:SetMovable(true)
        pf:EnableMouse(true)
        pf:RegisterForDrag("LeftButton")
        pf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        pf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        if type(ApplyBlueGoldBackdrop) == "function" then
            ApplyBlueGoldBackdrop(pf)
        elseif pf.SetBackdrop then
            pcall(function()
                pf:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                pf:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
                pf:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end
        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineBoEVendorPreviewFrame")
        end

        local headerBg = pf:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(42)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, pf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() pf:Hide() end)

        local title = pf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        SafeSetMaxLines(title, 1)
        pf.title = title

        local sub = pf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        SafeSetMaxLines(sub, 1)
        pf.sub = sub

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(pf, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 42,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
            })
        end

        -- 3D Model Viewport Container
        local modelBox = CreateFrame("Frame", nil, pf, template)
        modelBox:SetPoint("TOPLEFT", pf, "TOPLEFT", 14, -52)
        modelBox:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -14, -52)
        modelBox:SetHeight(196)
        if modelBox.SetBackdrop then
            pcall(function()
                modelBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                modelBox:SetBackdropColor(0.02, 0.05, 0.11, 0.95)
                modelBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.55)
            end)
        end
        pf.modelBox = modelBox

        local okModel, model = pcall(CreateFrame, "PlayerModel", "WOWEngineBoEVendor3DModel", modelBox)
        if okModel and type(model) == "table" then
            model:SetPoint("TOPLEFT", modelBox, "TOPLEFT", 4, -4)
            model:SetPoint("BOTTOMRIGHT", modelBox, "BOTTOMRIGHT", -4, 4)
            model._facing = 0.15
            model._zoom = 0.15
            model._dragging = false
            model._lastX = 0
            if model.EnableMouse then model:EnableMouse(true) end
            if model.EnableMouseWheel then model:EnableMouseWheel(true) end
            local function OnModelDragUpdate(self)
                if not self._dragging or type(GetCursorPosition) ~= "function" then
                    self:SetScript("OnUpdate", nil)
                    return
                end
                local cx = select(1, GetCursorPosition()) or self._lastX
                local dx = cx - (self._lastX or cx)
                self._lastX = cx
                if dx ~= 0 then
                    self._facing = (self._facing or 0.15) + (dx * 0.016)
                    if type(self.SetFacing) == "function" then
                        pcall(self.SetFacing, self, self._facing)
                    end
                end
            end
            model:SetScript("OnMouseDown", function(self, btn)
                if btn == "LeftButton" and type(GetCursorPosition) == "function" then
                    self._dragging = true
                    self._lastX = select(1, GetCursorPosition()) or 0
                    self:SetScript("OnUpdate", OnModelDragUpdate)
                end
            end)
            model:SetScript("OnMouseUp", function(self)
                self._dragging = false
                self:SetScript("OnUpdate", nil)
            end)
            model:SetScript("OnHide", function(self)
                self._dragging = false
                self:SetScript("OnUpdate", nil)
            end)
            model:SetScript("OnMouseWheel", function(self, delta)
                ApplyVendorPreviewZoom(self, (delta or 0) * 0.12)
            end)
            pf.model = model
        end

        local fallbackTxt = modelBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fallbackTxt:SetPoint("CENTER", modelBox, "CENTER", 0, 0)
        fallbackTxt:SetWidth(244)
        fallbackTxt:SetJustifyH("CENTER")
        fallbackTxt:SetText("|cffaaaaaa3D vendor model preview unavailable\n(NPC model not cached on client)|r")
        fallbackTxt:Hide()
        pf.fallbackTxt = fallbackTxt

        local dragHint = modelBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        dragHint:SetPoint("BOTTOM", modelBox, "BOTTOM", 0, 4)
        dragHint:SetText("Drag to rotate • Scroll or +/- to zoom")
        pf.dragHint = dragHint

        -- Model Zoom / Rotate Controls Row
        local zOutBtn = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        zOutBtn:SetSize(46, 20)
        zOutBtn:SetPoint("TOPLEFT", modelBox, "BOTTOMLEFT", 0, -6)
        FitBtnText(zOutBtn, "Zoom -", 4)
        zOutBtn:SetScript("OnClick", function()
            if pf.model then ApplyVendorPreviewZoom(pf.model, -0.15) end
        end)

        local zInBtn = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        zInBtn:SetSize(48, 20)
        zInBtn:SetPoint("LEFT", zOutBtn, "RIGHT", 4, 0)
        FitBtnText(zInBtn, "Zoom +", 4)
        zInBtn:SetScript("OnClick", function()
            if pf.model then ApplyVendorPreviewZoom(pf.model, 0.15) end
        end)

        local rotBtn = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        rotBtn:SetSize(56, 20)
        rotBtn:SetPoint("LEFT", zInBtn, "RIGHT", 4, 0)
        FitBtnText(rotBtn, "Rotate", 4)
        rotBtn:SetScript("OnClick", function()
            if pf.model and type(pf.model.SetFacing) == "function" then
                pf.model._facing = (pf.model._facing or 0.15) + 0.75
                pcall(pf.model.SetFacing, pf.model, pf.model._facing)
            end
        end)

        local resetBtn = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        resetBtn:SetSize(54, 20)
        resetBtn:SetPoint("TOPRIGHT", modelBox, "BOTTOMRIGHT", 0, -6)
        FitBtnText(resetBtn, "Reset", 4)
        resetBtn:SetScript("OnClick", function()
            if pf.model then
                pf.model._facing = 0.15
                pf.model._zoom = 0.15
                if type(pf.model.SetFacing) == "function" then pcall(pf.model.SetFacing, pf.model, 0.15) end
                ApplyVendorPreviewZoom(pf.model, 0)
            end
        end)

        -- Vendor & Recipe Details Block
        local infoTxt = pf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        infoTxt:SetPoint("TOPLEFT", zOutBtn, "BOTTOMLEFT", 0, -8)
        infoTxt:SetPoint("TOPRIGHT", resetBtn, "BOTTOMRIGHT", 0, -8)
        infoTxt:SetPoint("BOTTOM", pf, "BOTTOM", 0, 42)
        infoTxt:SetJustifyH("LEFT")
        infoTxt:SetJustifyV("TOP")
        pf.infoTxt = infoTxt

        -- Footer: Pin Location + Close
        local pinBtn = CreateFrame("Button", "WOWEngineBoEVendorPinBtn", pf, "UIPanelButtonTemplate")
        pinBtn:SetSize(134, 24)
        pinBtn:SetPoint("BOTTOMLEFT", pf, "BOTTOMLEFT", 14, 12)
        FitBtnText(pinBtn, "Pin Location", 6)
        pinBtn:SetScript("OnClick", function()
            if pf._rec then
                PinBoEVendorLocation(pf._rec)
            end
        end)
        pf.pinBtn = pinBtn

        local closeFoot = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        closeFoot:SetSize(76, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -14, 12)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() pf:Hide() end)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(pf, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 42,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                subPanels = { modelBox },
            })
        end

        PM.boeVendorPreviewFrame = pf
    end

    pf._rec = rec
    PM.boeSelectedRecipeKey = tostring(rec.itemID or rec.name or "") .. "::" .. tostring(rec.npc or "")

    local npcID, displayID = ResolveVendorPreviewIds(rec)
    local npcIdStr = (npcID and npcID > 0) and (" |cff8899aa(#" .. tostring(npcID) .. ")|r") or ""
    pf.title:SetText("|cffffd100" .. tostring(rec.npc or "Vendor") .. "|r" .. npcIdStr)
    local coordStr = (rec.x and rec.y) and string.format("(%.1f, %.1f)", rec.x, rec.y) or "(Coords N/A)"
    local subZoneStr = (type(rec.subzone) == "string" and rec.subzone ~= "") and (" — " .. rec.subzone) or ""
    pf.sub:SetText(string.format("%s%s %s", tostring(rec.zone or "Azeroth"), subZoneStr, coordStr))

    local distLine = ""
    if rec.isSameZone and type(rec.distVal) == "number" and rec.distVal < 900 then
        distLine = string.format(" |cff00ff88(Same Zone: %.1f away)|r", rec.distVal)
    elseif rec.isSameZone then
        distLine = " |cff00ff88(Same Zone)|r"
    end
    local priceBlock
    if rec.hasFreshScan then
        local ageStr = FormatScanAgeCompact(rec.scanAgeSec) or "<24h"
        local lStr = (rec.listedCount ~= nil) and (tostring(rec.listedCount) .. " listed") or "listed N/A"
        priceBlock = string.format(
            "|cff00aeff%s:|r %s  •  |cff00ff88Profit:|r %s\n|cffaaaaaa%s • Scan: %s (%s)|r",
            tostring(rec.ahHubLabel or "Active AH"),
            FormatResaleCopper(rec.ahPrice, false),
            FormatResaleCopper(rec.estProfit, true),
            lStr, ageStr, tostring(rec.ahSource or "AH")
        )
    else
        priceBlock = "|cffff9944" .. BOE_RESALE_STALE_PROMPT .. "|r"
    end

    pf.infoTxt:SetText(string.format(
        "|cffffd100Recipe:|r |cffffffff%s|r |cff00ff88[BoE]|r\n|cff00aeffProf:|r %s (Req %d)%s\n|cff00aeffLocation:|r %s %s%s\n|cff00aeffVendor Buy:|r %s\n%s",
        tostring(rec.name or "Recipe"),
        tostring(rec.prof or "Cooking"),
        tonumber(rec.reqSkill) or 0,
        rec.limited and " • |cffff9900Limited Stock|r" or "",
        tostring(rec.zone or "Azeroth"),
        coordStr,
        distLine,
        FormatResaleCopper(rec.vendorCopper, false),
        priceBlock
    ))

    -- ERR-030: Show & layout the frame FIRST so PlayerModel has a valid viewport before SetCreature / SetDisplayInfo!
    AnchorVendorPreviewBesideMatrix(pf)
    pf:Show()
    pf:Raise()

    local previewToken = tostring(PM.boeSelectedRecipeKey)
    local okLoaded = ApplyVendorPreviewModel(pf, npcID, displayID, rec.npc)
    if okLoaded and C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.06, function()
            if pf and pf.IsShown and pf:IsShown() and tostring(PM.boeSelectedRecipeKey) == previewToken and pf.model then
                local hasFile = (type(pf.model.GetModelFileID) == "function") and select(2, pcall(pf.model.GetModelFileID, pf.model)) or nil
                if (not hasFile or hasFile == 0) and npcID and npcID > 0 and type(pf.model.SetCreature) == "function" then
                    pcall(pf.model.SetCreature, pf.model, npcID)
                end
                if type(pf.model.SetFacing) == "function" then pcall(pf.model.SetFacing, pf.model, pf.model._facing or 0.15) end
                ApplyVendorPreviewZoom(pf.model, 0)
            end
        end)
    end
end

function PM:RefreshBoEResaleMatrix()
    local f = PM.boeResaleFrame
    if type(f) ~= "table" or not f.scrollChild then return end
    if C and type(C.InvalidateAuctionHouseCaches) == "function" then
        C.InvalidateAuctionHouseCaches(true)
    end

    local realm, faction = NS:GetContextKeys()
    local activeHub = (PM.boeResaleHubFilter and BOE_RESALE_HUB_LABELS[PM.boeResaleHubFilter]) and PM.boeResaleHubFilter or "ALL"
    local activeHubLabel = BOE_RESALE_HUB_LABELS[activeHub] or "All Hubs"
    local realmSummary = (C and type(C.GetAuctionHouseScanFreshnessSummary) == "function")
        and C.GetAuctionHouseScanFreshnessSummary(AH_SCAN_MAX_AGE_SEC, activeHub)
        or { addonLoaded = false, addonLabel = "Auctionator/Auctioneer", hubKey = activeHub, hubLabel = activeHubLabel, isFresh = false, isStale = false }
    local ahLoaded = realmSummary.addonLoaded and true or false

    if f.hubBtn then
        FitBtnText(f.hubBtn, "Hub: " .. tostring(activeHubLabel), 6)
    end
    FitBtnText(f.profBtn, "Prof: " .. tostring(PM.boeResaleProfFilter or "ALL"), 6)
    FitBtnText(f.sortBtn, BOE_RESALE_SORT_LABELS[PM.boeResaleSortMode or "PROFIT"] or "Sort: Est. Profit", 6)
    FitBtnText(f.profitBtn, PM.boeResaleOnlyProfitable and "|cff00ff00Profitable: ON|r" or "Profitable: OFF", 6)

    local needle = string.lower(tostring(PM.boeResaleSearch or ""))
    needle = string.gsub(needle, "^%s*(.-)%s*$", "%1")

    local allRows = PM:BuildBoEResaleCatalog(activeHub)
    local pZone, px, py = GetPlayerZoneAndCoordsSafe()
    local filtered = {}
    local freshCount = 0
    local staleCount = 0
    local profitableCount = 0
    local freshestAgeSec = nil
    local activeSourceLabel = realmSummary.source or realmSummary.addonLabel or "Auctionator/Auctioneer"

    for _, rec in ipairs(allRows) do
        local dTier, dVal, sameZ = ComputeVendorDistanceMetric(rec, pZone, px, py)
        rec.distTier = dTier
        rec.distVal = dVal
        rec.isSameZone = sameZ

        if rec.hasFreshScan then
            freshCount = freshCount + 1
            if (tonumber(rec.estProfit) or 0) > 0 then
                profitableCount = profitableCount + 1
            end
            if type(rec.scanAgeSec) == "number" and ((not freshestAgeSec) or rec.scanAgeSec < freshestAgeSec) then
                freshestAgeSec = rec.scanAgeSec
            end
            if rec.ahSource then
                activeSourceLabel = rec.ahSource
            end
        elseif rec.isStaleScan then
            staleCount = staleCount + 1
        end

        local passProf = (PM.boeResaleProfFilter == "ALL") or (rec.prof == PM.boeResaleProfFilter)
        local passProfit = (not PM.boeResaleOnlyProfitable) or (rec.hasFreshScan and (tonumber(rec.estProfit) or 0) > 0)
        local passSearch = true
        if needle ~= "" then
            local hay = string.lower(table.concat({
                tostring(rec.name or ""),
                tostring(rec.prof or ""),
                tostring(rec.npc or ""),
                tostring(rec.zone or ""),
                tostring(rec.subzone or ""),
            }, " "))
            passSearch = (string.find(hay, needle, 1, true) ~= nil)
        end

        if passProf and passProfit and passSearch then
            table.insert(filtered, rec)
        end
    end

    local sortMode = PM.boeResaleSortMode or "PROFIT"
    local sortAsc = (PM.boeResaleSortAsc == true)
    local dirArrow = sortAsc and " |cffffd100^|r" or " |cffffd100v|r"
    if f.sortBtn then
        local baseLbl = BOE_RESALE_SORT_LABELS[sortMode] or "Sort: Profit"
        FitBtnText(f.sortBtn, baseLbl .. (sortAsc and " ^" or " v"), 6)
    end
    if type(f.colSortHeaders) == "table" then
        for _, ch in ipairs(f.colSortHeaders) do
            if ch and ch.fs then
                local arrow = (ch.sortKey and ch.sortKey == sortMode) and dirArrow or ""
                ch.fs:SetText(ch.baseLabel .. arrow)
            end
        end
    end

    table.sort(filtered, function(a, b)
        local function cmpVal(va, vb)
            if va == vb then return nil end
            if sortAsc then return va < vb else return va > vb end
        end

        if sortMode == "CLOSEST" then
            local ta, tb = tonumber(a.distTier) or 4, tonumber(b.distTier) or 4
            local r = cmpVal(ta, tb)
            if r ~= nil then return r end
            local da, db = tonumber(a.distVal) or 9999, tonumber(b.distVal) or 9999
            if math.abs(da - db) > 0.01 then
                return sortAsc and (da < db) or (da > db)
            end
            local rz = cmpVal(string.lower(a.zone or ""), string.lower(b.zone or ""))
            if rz ~= nil then return rz end
            return string.lower(a.name or "") < string.lower(b.name or "")
        elseif sortMode == "PROFIT" then
            if a.hasFreshScan ~= b.hasFreshScan then return a.hasFreshScan end
            local r = cmpVal(tonumber(a.estProfit) or -999999999, tonumber(b.estProfit) or -999999999)
            if r ~= nil then return r end
            return string.lower(a.name or "") < string.lower(b.name or "")
        elseif sortMode == "AH_PRICE" then
            if a.hasFreshScan ~= b.hasFreshScan then return a.hasFreshScan end
            local r = cmpVal(tonumber(a.ahPrice) or -1, tonumber(b.ahPrice) or -1)
            if r ~= nil then return r end
            return string.lower(a.name or "") < string.lower(b.name or "")
        elseif sortMode == "LISTED" then
            if a.hasFreshScan ~= b.hasFreshScan then return a.hasFreshScan end
            local r = cmpVal(tonumber(a.listedCount) or -1, tonumber(b.listedCount) or -1)
            if r ~= nil then return r end
            return string.lower(a.name or "") < string.lower(b.name or "")
        elseif sortMode == "PROF" then
            local r = cmpVal(string.lower(a.prof or ""), string.lower(b.prof or ""))
            if r ~= nil then return r end
            return string.lower(a.name or "") < string.lower(b.name or "")
        elseif sortMode == "VENDOR_COST" then
            local r = cmpVal(tonumber(a.vendorCopper) or 0, tonumber(b.vendorCopper) or 0)
            if r ~= nil then return r end
            return string.lower(a.name or "") < string.lower(b.name or "")
        elseif sortMode == "SCAN_AGE" then
            if a.hasFreshScan ~= b.hasFreshScan then return a.hasFreshScan end
            local r = cmpVal(tonumber(a.scanAgeSec) or 99999999, tonumber(b.scanAgeSec) or 99999999)
            if r ~= nil then return r end
            local rh = cmpVal(string.lower(a.ahHubLabel or ""), string.lower(b.ahHubLabel or ""))
            if rh ~= nil then return rh end
            return string.lower(a.name or "") < string.lower(b.name or "")
        else
            local r = cmpVal(string.lower(a.name or ""), string.lower(b.name or ""))
            if r ~= nil then return r end
            return string.lower(a.npc or "") < string.lower(b.npc or "")
        end
    end)

    -- Update prominent per-hub 24-hour freshness status banner above the column headers
    if f.freshBannerTxt then
        local bannerMsg
        if freshCount == 0 and (staleCount > 0 or realmSummary.isStale) then
            bannerMsg = string.format("|cffff6655[%s] AH Prices Stale (>24h) — %s.|r", tostring(activeHubLabel), BOE_RESALE_STALE_PROMPT)
            if f.freshBannerBg and f.freshBannerBg.SetColorTexture then
                f.freshBannerBg:SetColorTexture(0.28, 0.08, 0.08, 0.92)
            end
        elseif freshCount == 0 then
            bannerMsg = string.format("|cffffaa44[%s] No Fresh AH Scan (<24h) — %s.|r", tostring(activeHubLabel), BOE_RESALE_STALE_PROMPT)
            if f.freshBannerBg and f.freshBannerBg.SetColorTexture then
                f.freshBannerBg:SetColorTexture(0.24, 0.14, 0.04, 0.92)
            end
        elseif staleCount > 0 then
            local ageLabel = FormatScanAgeCompact(freshestAgeSec) or "<24h"
            bannerMsg = string.format("|cff00ff88[%s] Fresh (<24h):|r %d priced (%s, %s)  •  |cffff7755%d Stale (>24h) — %s|r",
                tostring(activeHubLabel), freshCount, tostring(activeSourceLabel), ageLabel, staleCount, BOE_RESALE_STALE_PROMPT)
            if f.freshBannerBg and f.freshBannerBg.SetColorTexture then
                f.freshBannerBg:SetColorTexture(0.18, 0.14, 0.05, 0.92)
            end
        else
            local ageLabel = FormatScanAgeCompact(freshestAgeSec) or "<24h"
            bannerMsg = string.format("|cff00ff88[%s] Scan Fresh (<24h):|r %d/%d BoE recipes priced via |cff88ccff%s|r (freshest: %s) • Click row to pin vendor.",
                tostring(activeHubLabel), freshCount, #allRows, tostring(activeSourceLabel), ageLabel)
            if f.freshBannerBg and f.freshBannerBg.SetColorTexture then
                f.freshBannerBg:SetColorTexture(0.05, 0.18, 0.12, 0.92)
            end
        end
        f.freshBannerTxt:SetText(bannerMsg)
    end

    local child = f.scrollChild
    local spec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
    local evenC = (spec and spec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.58 }
    local oddC = (spec and spec.rowOddColor) or { 0.04, 0.10, 0.21, 0.32 }
    local curY = 2
    local rowUsed = 0

    for _, rec in ipairs(filtered) do
        rowUsed = rowUsed + 1
        local row = f.rows[rowUsed]
        if not row then
            row = CreateFrame("Button", nil, child)
            row:SetSize(874, 30)
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg
            local sep = row:CreateTexture(nil, "BORDER")
            sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
            sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
            sep:SetHeight(1)
            if sep.SetColorTexture then sep:SetColorTexture(0.28, 0.44, 0.72, 0.22) end
            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(row)
            if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.45, 0.85, 0.25) end

            local rName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rName:SetPoint("LEFT", row, "LEFT", 6, 0)
            rName:SetSize(238, 24)
            rName:SetJustifyH("LEFT")
            if rName.SetWordWrap then rName:SetWordWrap(false) end
            SafeSetMaxLines(rName, 1)
            row.rName = rName

            local rProf = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rProf:SetPoint("LEFT", row, "LEFT", 248, 0)
            rProf:SetSize(72, 24)
            rProf:SetJustifyH("LEFT")
            if rProf.SetWordWrap then rProf:SetWordWrap(false) end
            SafeSetMaxLines(rProf, 1)
            row.rProf = rProf

            local rZone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rZone:SetPoint("LEFT", row, "LEFT", 324, 0)
            rZone:SetSize(104, 24)
            rZone:SetJustifyH("LEFT")
            if rZone.SetWordWrap then rZone:SetWordWrap(false) end
            SafeSetMaxLines(rZone, 1)
            row.rZone = rZone

            local rBuy = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rBuy:SetPoint("LEFT", row, "LEFT", 432, 0)
            rBuy:SetSize(64, 24)
            rBuy:SetJustifyH("RIGHT")
            if rBuy.SetWordWrap then rBuy:SetWordWrap(false) end
            row.rBuy = rBuy

            local rAH = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rAH:SetPoint("LEFT", row, "LEFT", 500, 0)
            rAH:SetSize(74, 24)
            rAH:SetJustifyH("RIGHT")
            if rAH.SetWordWrap then rAH:SetWordWrap(false) end
            row.rAH = rAH

            local rProfit = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rProfit:SetPoint("LEFT", row, "LEFT", 578, 0)
            rProfit:SetSize(76, 24)
            rProfit:SetJustifyH("RIGHT")
            if rProfit.SetWordWrap then rProfit:SetWordWrap(false) end
            row.rProfit = rProfit

            local rListed = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rListed:SetPoint("LEFT", row, "LEFT", 658, 0)
            rListed:SetSize(40, 24)
            rListed:SetJustifyH("CENTER")
            if rListed.SetWordWrap then rListed:SetWordWrap(false) end
            row.rListed = rListed

            local rAge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rAge:SetPoint("LEFT", row, "LEFT", 702, 0)
            rAge:SetSize(166, 24)
            rAge:SetJustifyH("RIGHT")
            if rAge.SetWordWrap then rAge:SetWordWrap(false) end
            SafeSetMaxLines(rAge, 1)
            row.rAge = rAge

            -- Pooled stale/missing prompt spanning AH Price..Hub/Age so zero stale buyout/profit values ever show
            local rStalePrompt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rStalePrompt:SetPoint("LEFT", row, "LEFT", 500, 0)
            rStalePrompt:SetSize(368, 24)
            rStalePrompt:SetJustifyH("RIGHT")
            if rStalePrompt.SetWordWrap then rStalePrompt:SetWordWrap(false) end
            SafeSetMaxLines(rStalePrompt, 1)
            rStalePrompt:Hide()
            row.rStalePrompt = rStalePrompt

            row:SetScript("OnClick", function(self)
                if self._rec then
                    if type(IsShiftKeyDown) == "function" and IsShiftKeyDown() then
                        PinBoEVendorLocation(self._rec)
                    else
                        PM:ShowBoEVendorPreview(self._rec)
                    end
                end
            end)
            row:SetScript("OnEnter", function(self)
                local d = self._rec
                if not d then return end
                C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, PM.boeResaleFrame or "ANCHOR_RIGHT", function(tt, hasBlizz)
                    if not hasBlizz then
                        tt:SetText("|cffffd100" .. tostring(d.name) .. "|r |cff00ff88[BoE]|r", 1, 1, 1)
                    end
                    tt:AddLine(string.format("Vendor: |cffffffff%s|r — %s%s",
                        tostring(d.npc), tostring(d.zone),
                        (d.x and d.y) and string.format(" (%.1f, %.1f)", d.x, d.y) or ""), 0.85, 0.9, 1, true)
                    tt:AddLine(string.format("Profession: %s (Req %d)%s",
                        tostring(d.prof), tonumber(d.reqSkill) or 0, d.limited and " • |cffff9900Limited Stock|r" or ""), 0.8, 0.85, 0.9, true)
                    tt:AddLine("Vendor Buy: " .. FormatResaleCopper(d.vendorCopper, false) .. (d.isEstCost and " |cff888888(est.)|r" or ""), 1, 1, 1, true)
                    if d.hasFreshScan then
                        local srcTag = d.ahSource or "Auctionator"
                        local ageStr = FormatScanAgeCompact(d.scanAgeSec) or "<24h"
                        tt:AddLine(string.format("AH Hub: |cff00aeff%s|r (%s)", tostring(d.ahHubLabel or "Active Hub"), tostring(srcTag)), 0.85, 0.95, 1, true)
                        tt:AddLine("AH Price: " .. FormatResaleCopper(d.ahPrice, false), 1, 1, 1, true)
                        tt:AddLine("Est. Profit (after 5% AH cut): " .. FormatResaleCopper(d.estProfit, true), 1, 1, 1, true)
                        local lStr = (d.listedCount ~= nil) and (tostring(d.listedCount) .. " listed at this price") or "Listed count unavailable"
                        tt:AddLine("Last Listed Count: |cff88ccff" .. lStr .. "|r", 0.85, 0.9, 1, true)
                        tt:AddLine("Scan Age: |cff00ff88" .. ageStr .. " (Fresh <24h)|r", 0.7, 1, 0.75, true)
                    elseif d.isStaleScan then
                        local oldAge = FormatScanAgeCompact(d.scanAgeSec) or ">24h"
                        tt:AddLine(string.format("|cffff6655[%s] AH Prices Stale (%s — >24h limit)|r", tostring(d.ahHubLabel or "Selected Hub"), oldAge), 1, 0.4, 0.35, true)
                        tt:AddLine("Stale buyout prices and profit calculations are withheld.", 0.85, 0.85, 0.85, true)
                        tt:AddLine(BOE_RESALE_STALE_PROMPT, 1, 0.82, 0.3, true)
                    else
                        tt:AddLine(string.format("|cffffaa44[%s] No Fresh AH Scan (<24h)|r", tostring(d.ahHubLabel or "Selected Hub")), 1, 0.7, 0.3, true)
                        tt:AddLine(BOE_RESALE_STALE_PROMPT, 0.85, 0.85, 0.85, true)
                    end
                    if type(d.hubBreakdown) == "table" then
                        tt:AddLine(" ")
                        tt:AddLine("|cffffd100Per-Hub Scan Status (<24h):|r", 1, 0.85, 0.2, true)
                        for _, hk in ipairs((C and C.AH_HUB_KEYS) or { "booty_bay", "merchant", "horde", "alliance" }) do
                            local hb = d.hubBreakdown[hk]
                            local hLbl = BOE_RESALE_HUB_LABELS[hk] or hk
                            if type(hb) == "table" and hb.isFresh and type(hb.price) == "number" then
                                local hAge = FormatScanAgeCompact(hb.ageSeconds) or "<24h"
                                tt:AddLine(string.format("  %s: %s |cff00ff88(%s)|r", hLbl, FormatResaleCopper(hb.price, false), hAge), 0.9, 0.95, 1, true)
                            elseif type(hb) == "table" and hb.isStale then
                                tt:AddLine(string.format("  %s: |cffff7755Stale (>24h) — refresh required|r", hLbl), 0.85, 0.65, 0.65, true)
                            else
                                tt:AddLine(string.format("  %s: |cff888888No <24h scan|r", hLbl), 0.65, 0.65, 0.65, true)
                            end
                        end
                    end
                    tt:AddLine("Click: 3D Vendor Preview & Pin Location • Shift-Click: Quick Pin", 0.4, 0.95, 1, true)
                end)
            end)
            row:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            f.rows[rowUsed] = row
        end

        row._rec = rec
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if row.bg and row.bg.SetColorTexture then
            local c = (rowUsed % 2 == 0) and evenC or oddC
            row.bg:SetColorTexture(c[1], c[2], c[3], c[4])
        end

        local limTag = rec.limited and "|cffff9900[Lim]|r " or ""
        row.rName:SetText(string.format("%s|cffffffff%s|r |cff8899aa— %s|r", limTag, tostring(rec.name), tostring(rec.npc)))
        row.rProf:SetText("|cff88ccff" .. tostring(rec.prof) .. "|r")
        if rec.isSameZone and type(rec.distVal) == "number" and rec.distVal < 900 then
            row.rZone:SetText(string.format("|cff00ff88%s (%.1f)|r", tostring(rec.zone), rec.distVal))
        elseif rec.isSameZone then
            row.rZone:SetText("|cff00ff88" .. tostring(rec.zone) .. "|r")
        else
            row.rZone:SetText("|cffcccccc" .. tostring(rec.zone) .. "|r")
        end
        row.rBuy:SetText(FormatResaleCopper(rec.vendorCopper, false))
        if rec.hasFreshScan then
            row.rStalePrompt:Hide()
            row.rAH:Show()
            row.rProfit:Show()
            row.rListed:Show()
            row.rAge:Show()
            row.rAH:SetText(FormatResaleCopper(rec.ahPrice, false))
            row.rProfit:SetText(FormatResaleCopper(rec.estProfit, true))
            row.rListed:SetText(rec.listedCount ~= nil and ("|cff88ccff" .. tostring(rec.listedCount) .. "x|r") or "|cff777777--|r")
            local hubTag = tostring(rec.ahHubShort or BOE_RESALE_HUB_SHORT[rec.ahHubKey] or "AH")
            local ageTxt = tostring(FormatScanAgeCompact(rec.scanAgeSec) or "<1m ago")
            row.rAge:SetText(string.format("|cff88ccff%s|r • |cff00ff88%s|r", hubTag, ageTxt))
        else
            -- Strictly hide buyout/profit/listed/age cells so stale prices are NEVER displayed
            row.rAH:Hide()
            row.rProfit:Hide()
            row.rListed:Hide()
            row.rAge:Hide()
            local promptCol = rec.isStaleScan and "|cffff7755" or "|cffffaa44"
            row.rStalePrompt:SetText(promptCol .. BOE_RESALE_STALE_PROMPT .. "|r")
            row.rStalePrompt:Show()
        end

        row:Show()
        curY = curY + 31
    end

    for i = rowUsed + 1, #f.rows do
        f.rows[i]:Hide()
    end

    local viewH = (f.scroll and f.scroll.GetHeight and f.scroll:GetHeight()) or 320
    if viewH < 200 then viewH = 320 end
    child:SetSize(874, math.max(viewH, curY + 42))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end
    if f.scroll and f.scroll.GetVerticalScroll and f.scroll.GetVerticalScrollRange and f.scroll.SetVerticalScroll then
        local maxR = f.scroll:GetVerticalScrollRange() or 0
        if (f.scroll:GetVerticalScroll() or 0) > maxR then
            f.scroll:SetVerticalScroll(math.max(0, maxR))
        end
    end

    local aucStatus
    if freshCount > 0 then
        aucStatus = string.format("|cff00ff88%s (%s) Fresh (<24h)|r (%d/%d priced)", tostring(activeHubLabel), tostring(activeSourceLabel), freshCount, #allRows)
    elseif staleCount > 0 or realmSummary.isStale then
        aucStatus = string.format("|cffff6655[%s] Stale (>24h)|r — %s", tostring(activeHubLabel), BOE_RESALE_STALE_PROMPT)
    elseif ahLoaded then
        aucStatus = string.format("|cffffaa44[%s] No <24h Scan|r — %s", tostring(activeHubLabel), BOE_RESALE_STALE_PROMPT)
    else
        aucStatus = string.format("|cffffaa44[%s]|r %s", tostring(activeHubLabel), BOE_RESALE_STALE_PROMPT)
    end
    f.subtitle:SetText(string.format("%s (%s) — %s • Click row to pin.", NS:GetDisplayRealmName(realm), tostring(faction), aucStatus))
    f.footTxt:SetText(string.format("|cff00aeff%s|r • %d BoE • |cff00ff88%d Fresh|r • |cffff7755%d Stale|r • |cff00ff88%d Profitable|r",
        tostring(activeHubLabel), #allRows, freshCount, staleCount, profitableCount))
end

function PM:OpenBoEResaleMatrix()
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("boeresale")
    end

    -- Auto-detect active AH hub when standing at a recognized AH/zone (unless user manually picked a hub)
    if C and type(C.DetectCurrentAHHub) == "function" then
        local detHub, isExact = C.DetectCurrentAHHub()
        if not PM.boeResaleHubManual then
            if isExact and detHub then
                PM.boeResaleHubFilter = detHub
            elseif not PM.boeResaleHubFilter then
                PM.boeResaleHubFilter = "ALL"
            end
        end
    elseif not PM.boeResaleHubFilter then
        PM.boeResaleHubFilter = "ALL"
    end

    if not PM.boeResaleFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineBoEResaleMatrixFrame", UIParent, template)
        f:SetSize(936, 568)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 14)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        -- ERR-023: Use defined ApplyBlueGoldBackdrop helper with nil-safety guard
        if type(ApplyBlueGoldBackdrop) == "function" then
            ApplyBlueGoldBackdrop(f)
        elseif f.SetBackdrop then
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
            table.insert(UISpecialFrames, "WOWEngineBoEResaleMatrixFrame")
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
        if type(StyleThickOutlineTitle) == "function" then
            StyleThickOutlineTitle(title, "|cff00aeffWOWEngine|r |cfff5a623BoE Recipe Resale Matrix (Multi-Hub AH)|r")
        else
            title:SetText("|cff00aeffWOWEngine|r |cffffd100BoE Recipe Resale Matrix (Multi-Hub AH)|r")
        end

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        f.subtitle = subtitle

        -- Filter bar (Hub | Prof | Sort | Profitable | Search | Refresh Prices)
        local hubBtn = CreateFrame("Button", "WOWEngineBoEResaleHubBtn", f, "UIPanelButtonTemplate")
        hubBtn:SetSize(134, 22)
        hubBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -56)
        hubBtn:SetScript("OnClick", function()
            local cur = PM.boeResaleHubFilter or "ALL"
            local idx = 1
            for i, v in ipairs(BOE_RESALE_HUB_ORDER) do
                if v == cur then idx = i; break end
            end
            PM.boeResaleHubFilter = BOE_RESALE_HUB_ORDER[(idx % #BOE_RESALE_HUB_ORDER) + 1]
            PM.boeResaleHubManual = true
            PM:RefreshBoEResaleMatrix()
        end)
        hubBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:SetText("|cff00aeffAH Hub Bucket Selector|r", 1, 1, 1)
            GameTooltip:AddLine("Cycle between All Hubs, Booty Bay AH, Merchant AH, Horde AH, and Alliance AH.", 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("Each hub stores its own isolated <24h scan bucket so scans never overwrite each other.", 0.7, 0.9, 1, true)
            GameTooltip:Show()
        end)
        hubBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.hubBtn = hubBtn

        local profBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        profBtn:SetSize(118, 22)
        profBtn:SetPoint("LEFT", hubBtn, "RIGHT", 6, 0)
        profBtn:SetScript("OnClick", function()
            local cur = PM.boeResaleProfFilter or "ALL"
            local idx = 1
            for i, v in ipairs(BOE_RESALE_PROF_ORDER) do
                if v == cur then idx = i; break end
            end
            PM.boeResaleProfFilter = BOE_RESALE_PROF_ORDER[(idx % #BOE_RESALE_PROF_ORDER) + 1]
            PM:RefreshBoEResaleMatrix()
        end)
        f.profBtn = profBtn

        local sortBtn = CreateFrame("Button", "WOWEngineBoEResaleSortBtn", f, "UIPanelButtonTemplate")
        sortBtn:SetSize(144, 22)
        sortBtn:SetPoint("LEFT", profBtn, "RIGHT", 6, 0)
        sortBtn:SetScript("OnClick", function()
            local cur = PM.boeResaleSortMode or "PROFIT"
            local idx = 1
            for i, v in ipairs(BOE_RESALE_SORT_ORDER) do
                if v == cur then idx = i; break end
            end
            local nextMode = BOE_RESALE_SORT_ORDER[(idx % #BOE_RESALE_SORT_ORDER) + 1]
            PM.boeResaleSortMode = nextMode
            PM.boeResaleSortAsc = (BOE_RESALE_SORT_DEFAULT_ASC[nextMode] == true)
            PM:RefreshBoEResaleMatrix()
        end)
        f.sortBtn = sortBtn

        local profitBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        profitBtn:SetSize(108, 22)
        profitBtn:SetPoint("LEFT", sortBtn, "RIGHT", 6, 0)
        profitBtn:SetScript("OnClick", function()
            PM.boeResaleOnlyProfitable = not PM.boeResaleOnlyProfitable
            PM:RefreshBoEResaleMatrix()
        end)
        f.profitBtn = profitBtn

        local searchBox = CreateFrame("EditBox", "WOWEngineBoEResaleSearchBox", f, "InputBoxTemplate")
        searchBox:SetSize(156, 20)
        searchBox:SetPoint("LEFT", profitBtn, "RIGHT", 12, 0)
        searchBox:SetAutoFocus(false)
        searchBox:SetText("")
        searchBox:SetScript("OnTextChanged", function(self)
            PM.boeResaleSearch = self:GetText() or ""
            PM:RefreshBoEResaleMatrix()
        end)
        searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        if C and type(C.AttachSearchBoxItemInput) == "function" then
            C.AttachSearchBoxItemInput(searchBox, function(_, itemName)
                PM.boeResaleSearch = tostring(itemName or "")
                PM:RefreshBoEResaleMatrix()
            end)
        end
        f.searchBox = searchBox

        local rescanBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        rescanBtn:SetSize(112, 22)
        rescanBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -56)
        FitBtnText(rescanBtn, "Refresh Prices", 6)
        rescanBtn:SetScript("OnClick", function()
            if C and type(C.InvalidateAuctionHouseCaches) == "function" then
                C.InvalidateAuctionHouseCaches(true)
            end
            if C and type(C.CaptureActiveAHHubSnapshot) == "function" then
                pcall(C.CaptureActiveAHHubSnapshot, nil, PM:GetAllTrackedEconomyItems())
            end
            PM:RefreshBoEResaleMatrix()
        end)

        -- Per-Hub 24-Hour AH Scan Freshness Status Banner
        local freshBanner = CreateFrame("Frame", nil, f)
        freshBanner:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -84)
        freshBanner:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -84)
        freshBanner:SetHeight(22)
        local freshBannerBg = freshBanner:CreateTexture(nil, "BACKGROUND")
        freshBannerBg:SetAllPoints(freshBanner)
        if freshBannerBg.SetColorTexture then freshBannerBg:SetColorTexture(0.24, 0.14, 0.04, 0.92) end
        f.freshBannerBg = freshBannerBg
        local freshBannerTxt = freshBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        freshBannerTxt:SetPoint("LEFT", freshBanner, "LEFT", 8, 0)
        freshBannerTxt:SetPoint("RIGHT", freshBanner, "RIGHT", -8, 0)
        freshBannerTxt:SetJustifyH("LEFT")
        if freshBannerTxt.SetWordWrap then freshBannerTxt:SetWordWrap(false) end
        SafeSetMaxLines(freshBannerTxt, 1)
        f.freshBannerTxt = freshBannerTxt

        -- Clickable Column Header Bar (FU-040 / ERR-031: ALL 8 columns sortable with Asc/Desc toggle & Sort: sync)
        local colHdr = CreateFrame("Frame", nil, f)
        colHdr:SetPoint("TOPLEFT", freshBanner, "BOTTOMLEFT", 0, -4)
        colHdr:SetPoint("TOPRIGHT", freshBanner, "BOTTOMRIGHT", 0, -4)
        colHdr:SetHeight(24)
        local chBg = colHdr:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHdr)
        f.chBg = chBg
        local initSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
        local initStrip = (initSpec and initSpec.stripBgColor) or { 0.05, 0.14, 0.30, 0.96 }
        if chBg.SetColorTexture then chBg:SetColorTexture(initStrip[1], initStrip[2], initStrip[3], initStrip[4]) end

        local cols = {
            { x = 6,   w = 238, j = "LEFT",   sortKey = "NAME",        lbl = "|cffffd100BoE Recipe — Vendor|r" },
            { x = 248, w = 72,  j = "LEFT",   sortKey = "PROF",        lbl = "|cff00aeffProf|r" },
            { x = 324, w = 104, j = "LEFT",   sortKey = "CLOSEST",     lbl = "|cff00aeffZone / Dist|r" },
            { x = 432, w = 64,  j = "RIGHT",  sortKey = "VENDOR_COST", lbl = "|cff00aeffVendor|r" },
            { x = 500, w = 74,  j = "RIGHT",  sortKey = "AH_PRICE",    lbl = "|cff00aeffAH Price|r" },
            { x = 578, w = 76,  j = "RIGHT",  sortKey = "PROFIT",      lbl = "|cff00ff88Profit|r" },
            { x = 658, w = 40,  j = "CENTER", sortKey = "LISTED",      lbl = "|cff00aeffList|r" },
            { x = 702, w = 166, j = "RIGHT",  sortKey = "SCAN_AGE",    lbl = "|cff00aeffAH Hub / Scan Age|r" },
        }
        f.colSortHeaders = {}
        for _, col in ipairs(cols) do
            local hb = CreateFrame("Button", nil, colHdr)
            hb:SetPoint("LEFT", colHdr, "LEFT", col.x, 0)
            hb:SetSize(col.w, 22)
            hb:EnableMouse(true)
            local hHl = hb:CreateTexture(nil, "HIGHLIGHT")
            hHl:SetAllPoints(hb)
            if hHl.SetColorTexture then hHl:SetColorTexture(0.95, 0.78, 0.18, 0.20) end
            local h = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetAllPoints(hb)
            h:SetJustifyH(col.j)
            if h.SetWordWrap then h:SetWordWrap(false) end
            SafeSetMaxLines(h, 1)
            h:SetText(col.lbl)
            hb:SetScript("OnClick", function()
                if PM.boeResaleSortMode == col.sortKey then
                    PM.boeResaleSortAsc = not (PM.boeResaleSortAsc == true)
                else
                    PM.boeResaleSortMode = col.sortKey
                    PM.boeResaleSortAsc = (BOE_RESALE_SORT_DEFAULT_ASC[col.sortKey] == true)
                end
                PM:RefreshBoEResaleMatrix()
            end)
            hb:SetScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText("Click to sort by " .. tostring(BOE_RESALE_SORT_LABELS[col.sortKey] or col.sortKey), 1, 0.85, 0.2)
                GameTooltip:AddLine("Click again to toggle Ascending / Descending.", 0.85, 0.9, 1.0, true)
                GameTooltip:Show()
            end)
            hb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            table.insert(f.colSortHeaders, { sortKey = col.sortKey, baseLabel = col.lbl, fs = h })
        end

        if type(f.HookScript) == "function" then
            pcall(f.HookScript, f, "OnHide", function()
                PM:HideBoEVendorPreview()
            end)
        end

        local listBox = CreateFrame("Frame", nil, f, template)
        listBox:SetPoint("TOPLEFT", colHdr, "BOTTOMLEFT", 0, -4)
        listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 42)
        if listBox.SetClipsChildren then pcall(listBox.SetClipsChildren, listBox, true) end
        if listBox.SetBackdrop then
            pcall(function()
                listBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                listBox:SetBackdropColor(0.02, 0.06, 0.14, 0.92)
                listBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.45)
            end)
        end
        f.listBox = listBox

        local scroll = CreateFrame("ScrollFrame", "WOWEngineBoEResaleScroll", listBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 8)
        scroll:EnableMouseWheel(true)
        if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local maxR = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
            self:SetVerticalScroll(math.max(0, math.min(maxR, cur - (delta * 93))))
        end)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(874, 340)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        local hubBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubBtn:SetSize(112, 22)
        hubBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 10)
        FitBtnText(hubBtn, "Spreadsheets v", 6)
        hubBtn:SetScript("OnClick", function(self)
            if NS and type(NS.ToggleMatrixSwitcherMenu) == "function" then
                NS:ToggleMatrixSwitcherMenu(self, "boe_resale")
            elseif NS and NS.OpenMatricesHub then
                NS:OpenMatricesHub()
            end
        end)

        local matsJumpBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        matsJumpBtn:SetSize(112, 22)
        matsJumpBtn:SetPoint("LEFT", hubBtn, "RIGHT", 6, 0)
        FitBtnText(matsJumpBtn, "Mats & Bank", 6)
        matsJumpBtn:SetScript("OnClick", function()
            PM:OpenMatsProfitMatrix()
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 22)
        closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local themeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 22, minWidth = 122 })
            if themeBtn then
                themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", matsJumpBtn, "RIGHT", 10, 0)
        footTxt:SetPoint("RIGHT", themeBtn or closeFoot, "LEFT", -10, 0)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 44,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = subtitle,
                subPanels = { listBox },
                onThemeChanged = function(frame, _, spec)
                    if type(spec) ~= "table" then return end
                    local sc = spec.stripBgColor or { 0.05, 0.14, 0.30, 0.96 }
                    if frame.chBg and frame.chBg.SetColorTexture then
                        frame.chBg:SetColorTexture(sc[1], sc[2], sc[3], sc[4])
                    end
                    if frame:IsShown() then
                        PM:RefreshBoEResaleMatrix()
                    end
                end,
            })
        end

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "boe_resale", {
                closeBtn = closeBtn, titleFS = title, subFS = subtitle, existingHubBtns = { hubBtn },
            })
        end

        PM.boeResaleFrame = f
    end

    if C and type(C.InvalidateAuctionHouseCaches) == "function" then
        C.InvalidateAuctionHouseCaches(true)
    end
    if C and type(C.CaptureActiveAHHubSnapshot) == "function" then
        pcall(C.CaptureActiveAHHubSnapshot, nil, PM:GetAllTrackedEconomyItems())
    end
    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PM.boeResaleFrame)
    end
    PM.boeResaleFrame:Show()
    PM.boeResaleFrame:Raise()
    PM:RefreshBoEResaleMatrix()
end

function PM:ToggleBoEResaleMatrix()
    if PM.boeResaleFrame and PM.boeResaleFrame.IsShown and PM.boeResaleFrame:IsShown() then
        PM.boeResaleFrame:Hide()
    else
        PM:OpenBoEResaleMatrix()
    end
end

-- ============================================================
-- FU-041: PER-PROFESSION REAGENT & RAW MATS PROFIT VIEW,
--         BANK VALUATION & EASY-FARM PROFIT RANKING (WoW: Forever 1.60.1)
-- ============================================================
PM.matsProfitFrame = nil
PM.matsProfitMode = "MATS_ONLY" -- "MATS_ONLY", "OWNED_MATS", "MIXED_ALL"
PM.matsProfitProfFilter = "ALL"
PM.matsProfitHubFilter = nil
PM.matsProfitHubManual = false
PM.matsProfitSearch = ""

local MATS_PROFIT_MODE_ORDER = { "MATS_ONLY", "OWNED_MATS", "MIXED_ALL" }
local MATS_PROFIT_MODE_LABELS = {
    MATS_ONLY  = "Mode: Reagents & Mats",
    OWNED_MATS = "Mode: Owned Mats Profit",
    MIXED_ALL  = "Mode: Mixed Mats+Crafts",
}
local MATS_PROFIT_PROF_ORDER = {
    "ALL", "Herbalism", "Mining", "Skinning", "Alchemy", "Blacksmithing",
    "Cooking", "Enchanting", "Engineering", "First Aid", "Leatherworking", "Tailoring",
}

-- Verified World of Warcraft: Forever (1.60.1 / Lv 1-60 Azeroth) Raw Mats, Reagents & High-Demand Craftables
-- Zero Classic Era/TBC/MoP/Retail leaks, zero unconfirmed PTR IDs.
-- Uses econProf/matID/label keys to distinguish Trade Goods/Craftables from static recipe schema entries.
PM.FOREVER_MATS_ECONOMY_CATALOG = {
    -- Herbalism (Easy-Farm Raw Herbs)
    { matID = 2447,  label = "Peacebloom",              econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "The Barrens",        x = 52.0, y = 32.0, note = "Abundant starter zone herb" },
    { matID = 765,   label = "Silverleaf",              econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "Tirisfal Glades",    x = 58.0, y = 52.0, note = "High-density starter herb" },
    { matID = 2450,  label = "Briarthorn",              econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "Silverpine Forest",  x = 46.0, y = 42.0, note = "Also drops Swiftthistle" },
    { matID = 2452,  label = "Swiftthistle",            econProf = "Herbalism",      kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "The Barrens",        x = 48.0, y = 38.0, note = "High-value Thistle Tea & Swiftness mat" },
    { matID = 3355,  label = "Wild Steelbloom",         econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "Arathi Highlands",   x = 45.0, y = 46.0, note = "Mid-level leveling herb" },
    { matID = 3818,  label = "Fadeleaf",                econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "Swamp of Sorrows",   x = 50.0, y = 52.0, note = "High-demand Rogue Blinding Powder mat" },
    { matID = 3821,  label = "Goldthorn",               econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "Arathi Highlands",   x = 52.0, y = 48.0, note = "Consistent Alchemy demand" },
    { matID = 13463, label = "Dreamfoil",               econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "Un'Goro Crater",     x = 54.0, y = 50.0, note = "Top endgame flask & elixir herb" },
    { matID = 13465, label = "Mountain Silversage",     econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "Winterspring",       x = 56.0, y = 44.0, note = "Core Mongoose & Flask herb" },
    { matID = 13466, label = "Plaguebloom",             econProf = "Herbalism",      kind = "MAT", subType = "Raw Herb", easyFarm = true,  farmZone = "Eastern Plaguelands",x = 52.0, y = 48.0, note = "High-demand raid consumable herb" },
    { matID = 13468, label = "Black Lotus",             econProf = "Herbalism",      kind = "MAT", subType = "Reagent",  easyFarm = false, farmZone = "Silithus",           x = 48.0, y = 46.0, note = "Rare endgame flask lotus" },

    -- Mining (Easy-Farm Ore & Stone)
    { matID = 2770,  label = "Copper Ore",              econProf = "Mining",         kind = "MAT", subType = "Raw Ore",  easyFarm = true,  farmZone = "Durotar",            x = 46.0, y = 42.0, note = "Fast starter Mining loop" },
    { matID = 2771,  label = "Tin Ore",                 econProf = "Mining",         kind = "MAT", subType = "Raw Ore",  easyFarm = true,  farmZone = "Hillsbrad Foothills",x = 52.0, y = 46.0, note = "Steady Bronze smelting demand" },
    { matID = 2772,  label = "Iron Ore",                econProf = "Mining",         kind = "MAT", subType = "Raw Ore",  easyFarm = true,  farmZone = "Arathi Highlands",   x = 48.0, y = 44.0, note = "Core Steel & Engineering ore" },
    { matID = 3858,  label = "Mithril Ore",             econProf = "Mining",         kind = "MAT", subType = "Raw Ore",  easyFarm = true,  farmZone = "Badlands",           x = 50.0, y = 48.0, note = "Dense loop in Badlands & Hinterlands" },
    { matID = 10620, label = "Thorium Ore",             econProf = "Mining",         kind = "MAT", subType = "Raw Ore",  easyFarm = true,  farmZone = "Un'Goro Crater",     x = 52.0, y = 48.0, note = "Fast perimeter Rich Thorium circuit" },
    { matID = 12365, label = "Dense Stone",             econProf = "Mining",         kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Un'Goro Crater",     x = 52.0, y = 48.0, note = "High-demand Dense Dynamite & Stones" },
    { matID = 12363, label = "Arcane Crystal",          econProf = "Mining",         kind = "MAT", subType = "Reagent",  easyFarm = false, farmZone = "Eastern Plaguelands",x = 55.0, y = 46.0, note = "Rare Rich Thorium Vein drop" },

    -- Skinning (Easy-Farm Leathers & Hides)
    { matID = 2318,  label = "Light Leather",           econProf = "Skinning",       kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "The Barrens",        x = 51.0, y = 36.0, note = "High-density starter beasts" },
    { matID = 2319,  label = "Medium Leather",          econProf = "Skinning",       kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Hillsbrad Foothills",x = 48.0, y = 42.0, note = "Fast beast clusters" },
    { matID = 4234,  label = "Heavy Leather",           econProf = "Skinning",       kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Stranglethorn Vale", x = 38.0, y = 34.0, note = "Dense STV tiger/raptor camps" },
    { matID = 4304,  label = "Thick Leather",           econProf = "Skinning",       kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Feralas",            x = 52.0, y = 46.0, note = "Consistent high-volume Yeti farm" },
    { matID = 8170,  label = "Rugged Leather",          econProf = "Skinning",       kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Un'Goro Crater",     x = 56.0, y = 52.0, note = "Core endgame Leatherworking mat" },
    { matID = 15417, label = "Devilsaur Leather",       econProf = "Skinning",       kind = "MAT", subType = "Reagent",  easyFarm = false, farmZone = "Un'Goro Crater",     x = 50.0, y = 44.0, note = "Elite Devilsaur skin for BiS set" },

    -- Tailoring / Cloth (Easy-Farm Humanoid Cloths)
    { matID = 2589,  label = "Linen Cloth",             econProf = "Tailoring",      kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Westfall",           x = 48.0, y = 46.0, note = "Easy humanoid cloth farm" },
    { matID = 2592,  label = "Wool Cloth",              econProf = "Tailoring",      kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Hillsbrad Foothills",x = 50.0, y = 44.0, note = "High demand for leveling" },
    { matID = 4306,  label = "Silk Cloth",              econProf = "Tailoring",      kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Scarlet Monastery",  x = 85.0, y = 32.0, note = "Abundant Lv 30-42 humanoids" },
    { matID = 4338,  label = "Mageweave Cloth",         econProf = "Tailoring",      kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Tanaris",            x = 68.0, y = 42.0, note = "Easy Tanaris Pirate camp farm" },
    { matID = 14047, label = "Runecloth",               econProf = "Tailoring",      kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Western Plaguelands",x = 52.0, y = 56.0, note = "Top bag, bandage & rep cloth" },
    { matID = 14256, label = "Felcloth",                econProf = "Tailoring",      kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Felwood",            x = 42.0, y = 24.0, note = "Easy Satyr camps for Mooncloth" },

    -- Enchanting (Dusts, Essences & Shards)
    { matID = 10940, label = "Strange Dust",            econProf = "Enchanting",     kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Orgrimmar",          x = 53.0, y = 69.0, note = "Disenchant cheap Lv 5-20 greens" },
    { matID = 11137, label = "Vision Dust",             econProf = "Enchanting",     kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Orgrimmar",          x = 53.0, y = 69.0, note = "Disenchant Lv 31-40 greens" },
    { matID = 11176, label = "Dream Dust",              econProf = "Enchanting",     kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Orgrimmar",          x = 53.0, y = 69.0, note = "Disenchant Lv 41-50 greens" },
    { matID = 16204, label = "Illusion Dust",           econProf = "Enchanting",     kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Orgrimmar",          x = 53.0, y = 69.0, note = "Endgame Lv 51-60 disenchant dust" },
    { matID = 14344, label = "Large Brilliant Shard",   econProf = "Enchanting",     kind = "MAT", subType = "Reagent",  easyFarm = false, farmZone = "Stratholme",         x = 31.0, y = 14.0, note = "High-value endgame enchant shard" },

    -- Elemental & Cooking / Alchemy Farm Reagents
    { matID = 7067,  label = "Elemental Earth",         econProf = "Alchemy",        kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Badlands",           x = 18.0, y = 42.0, note = "Easy Rock Elemental farm" },
    { matID = 7068,  label = "Elemental Fire",          econProf = "Alchemy",        kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Arathi Highlands",   x = 32.0, y = 44.0, note = "Core Fire Protection Potion mat" },
    { matID = 7082,  label = "Essence of Air",          econProf = "Enchanting",     kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Silithus",           x = 24.0, y = 26.0, note = "High-demand Silithus elemental farm" },
    { matID = 7080,  label = "Essence of Water",        econProf = "Alchemy",        kind = "MAT", subType = "Reagent",  easyFarm = true,  farmZone = "Felwood",            x = 50.0, y = 24.0, note = "Reliable Felwood elemental farm" },
    { matID = 6889,  label = "Small Egg",               econProf = "Cooking",        kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Mulgore",            x = 50.0, y = 52.0, note = "Fast early Cooking mat" },
    { matID = 6522,  label = "Deviate Fish",            econProf = "Cooking",        kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "The Barrens",        x = 46.0, y = 36.0, note = "Easy oasis fishing for Savory Delight" },
    { matID = 13422, label = "Stonescale Eel",          econProf = "Alchemy",        kind = "MAT", subType = "Raw Mat",  easyFarm = true,  farmZone = "Azshara",            x = 76.0, y = 48.0, note = "Coastal fishing for Stoneshield Oil" },

    -- High-Demand Craftables (Mixed Mats + Crafts & Owned Mats Profit)
    { matID = 2459,  label = "Swiftness Potion",        econProf = "Alchemy",        kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 60,  reagents = { { matID = 2452, qty = 1 }, { matID = 2450, qty = 1 } } },
    { matID = 5634,  label = "Free Action Potion",      econProf = "Alchemy",        kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 150, reagents = { { matID = 6370, qty = 2 }, { matID = 3820, qty = 1 } } },
    { matID = 13452, label = "Elixir of the Mongoose",  econProf = "Alchemy",        kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 280, reagents = { { matID = 13465, qty = 2 }, { matID = 13466, qty = 2 } } },
    { matID = 13457, label = "Greater Fire Protection Potion", econProf = "Alchemy", kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 290, reagents = { { matID = 7068, qty = 1 }, { matID = 13463, qty = 1 } } },
    { matID = 12404, label = "Dense Sharpening Stone",  econProf = "Blacksmithing",  kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 250, reagents = { { matID = 12365, qty = 1 } } },
    { matID = 7969,  label = "Mithril Spurs",           econProf = "Blacksmithing",  kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 215, reagents = { { matID = 3860, qty = 4 }, { matID = 7912, qty = 3 } } },
    { matID = 6657,  label = "Savory Deviate Delight",  econProf = "Cooking",        kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 85,  reagents = { { matID = 6522, qty = 1 } } },
    { matID = 11288, label = "Greater Magic Wand",      econProf = "Enchanting",     kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 70,  reagents = { { matID = 10939, qty = 1 } } },
    { matID = 18641, label = "Dense Dynamite",          econProf = "Engineering",    kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 250, reagents = { { matID = 12365, qty = 2 }, { matID = 14047, qty = 3 } } },
    { matID = 15993, label = "Thorium Grenade",         econProf = "Engineering",    kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 260, reagents = { { matID = 12359, qty = 3 }, { matID = 14047, qty = 3 }, { matID = 12365, qty = 3 } } },
    { matID = 14530, label = "Heavy Runecloth Bandage", econProf = "First Aid",      kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 290, reagents = { { matID = 14047, qty = 2 } } },
    { matID = 13446, label = "Major Healing Potion",    econProf = "First Aid",      kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 275, reagents = { { matID = 8925, qty = 1 }, { matID = 3713, qty = 3 }, { matID = 13464, qty = 1 } } },
    { matID = 15407, label = "Cured Rugged Hide",       econProf = "Leatherworking", kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 250, reagents = { { matID = 8171, qty = 1 } } },
    { matID = 15063, label = "Devilsaur Gauntlets",     econProf = "Leatherworking", kind = "CRAFT", subType = "Craftable", easyFarm = false, reqSkill = 290, reagents = { { matID = 15417, qty = 8 }, { matID = 8170, qty = 30 } } },
    { matID = 14048, label = "Bolt of Runecloth",       econProf = "Tailoring",      kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 250, reagents = { { matID = 14047, qty = 5 } } },
    { matID = 14046, label = "Runecloth Bag",           econProf = "Tailoring",      kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 260, reagents = { { matID = 14047, qty = 25 }, { matID = 8170, qty = 2 } } },
    { matID = 14342, label = "Mooncloth",               econProf = "Tailoring",      kind = "CRAFT", subType = "Craftable", easyFarm = true,  reqSkill = 250, reagents = { { matID = 14256, qty = 2 } } },
}

local _economyItemNameByID = nil
local function GetEconomyItemNameByID(idNum)
    if not _economyItemNameByID then
        _economyItemNameByID = {}
        for _, entry in ipairs(PM.FOREVER_MATS_ECONOMY_CATALOG or {}) do
            local mid = tonumber(entry.matID or entry.itemID)
            if mid and (entry.label or entry.name) then
                _economyItemNameByID[mid] = entry.label or entry.name
            end
        end
    end
    return idNum and _economyItemNameByID[idNum] or nil
end

local function EvaluateEconomyCatalogEntry(entry, activeHub, ownedTotals)
    local idNum = tonumber(entry.matID or entry.itemID)
    local itemName = entry.label or entry.name
    local ahData = (idNum and C and type(C.GetAuctionHouseItemData) == "function")
        and C.GetAuctionHouseItemData(idNum, nil, AH_SCAN_MAX_AGE_SEC, activeHub, itemName)
        or nil
    local hasFresh = (type(ahData) == "table" and ahData.isFresh == true and type(ahData.price) == "number" and ahData.price > 0) and true or false
    local isStale = (type(ahData) == "table" and ahData.isStale == true) and true or false
    local ahPrice = hasFresh and ahData.price or nil
    local listedCount = hasFresh and ahData.listedCount or nil
    local scanAgeSec = type(ahData) == "table" and ahData.ageSeconds or nil
    local ahSource = type(ahData) == "table" and ahData.source or nil
    local ahHubKey = (type(ahData) == "table" and ahData.hubKey) or activeHub
    local ahHubLabel = (type(ahData) == "table" and ahData.hubLabel) or BOE_RESALE_HUB_LABELS[activeHub] or "All Hubs"
    local ahHubShort = (type(ahData) == "table" and ahData.hubShort) or BOE_RESALE_HUB_SHORT[ahHubKey] or "AH"

    local vendorSell = 0
    if idNum and C and type(C.GetItemInfo) == "function" then
        local _, _, _, _, _, _, _, _, _, _, sp = C.GetItemInfo(idNum)
        vendorSell = tonumber(sp) or 0
    end

    local ownedQty = (type(ownedTotals) == "table" and idNum and tonumber(ownedTotals[idNum])) or 0
    local craftableFromOwned = 0
    local unitCostCopper = vendorSell
    local unitProfitCopper = nil
    local ownedProfitCopper = nil

    if entry.kind == "CRAFT" and type(entry.reagents) == "table" and #entry.reagents > 0 then
        local maxCraft = 999999
        local reagentCostSum = 0
        local allReagentsFresh = true
        for _, rg in ipairs(entry.reagents) do
            local rid = tonumber(rg.matID or rg.itemID)
            local rqty = tonumber(rg.qty) or 1
            local rOwned = (type(ownedTotals) == "table" and rid and tonumber(ownedTotals[rid])) or 0
            local canMake = math.floor(rOwned / math.max(1, rqty))
            if canMake < maxCraft then maxCraft = canMake end

            local rName = rg.label or rg.name or GetEconomyItemNameByID(rid)
            local rAH = (rid and C and type(C.GetAuctionHouseItemData) == "function")
                and C.GetAuctionHouseItemData(rid, nil, AH_SCAN_MAX_AGE_SEC, activeHub, rName)
                or nil
            if type(rAH) == "table" and rAH.isFresh and type(rAH.price) == "number" and rAH.price > 0 then
                reagentCostSum = reagentCostSum + (rAH.price * rqty)
            else
                allReagentsFresh = false
            end
        end
        craftableFromOwned = (maxCraft < 999999) and maxCraft or 0
        unitCostCopper = allReagentsFresh and reagentCostSum or 0
        if hasFresh and ahPrice then
            local netSale = math.floor(ahPrice * 0.95)
            if allReagentsFresh then
                unitProfitCopper = netSale - reagentCostSum
            else
                -- When reagent scan data is missing, fall back cleanly to net sale if player owns mats, else suppress
                unitProfitCopper = (craftableFromOwned > 0) and netSale or nil
            end
            if craftableFromOwned > 0 then
                ownedProfitCopper = craftableFromOwned * (allReagentsFresh and (netSale - reagentCostSum) or netSale)
            elseif ownedQty > 0 then
                ownedProfitCopper = ownedQty * (netSale - vendorSell)
            end
        end
    else
        -- Raw Mat or Reagent
        if hasFresh and ahPrice then
            local netSale = math.floor(ahPrice * 0.95)
            unitProfitCopper = netSale - vendorSell
            if ownedQty > 0 then
                ownedProfitCopper = ownedQty * unitProfitCopper
            end
        end
    end

    return {
        itemID = idNum,
        name = entry.label or entry.name,
        prof = entry.econProf or entry.prof,
        kind = entry.kind,
        subType = entry.subType,
        easyFarm = (entry.easyFarm == true),
        farmZone = entry.farmZone,
        x = entry.x,
        y = entry.y,
        note = entry.note,
        reqSkill = entry.reqSkill,
        hasFreshScan = hasFresh,
        isStaleScan = isStale,
        ahPrice = ahPrice,
        listedCount = listedCount,
        scanAgeSec = scanAgeSec,
        ahSource = ahSource,
        ahHubKey = ahHubKey,
        ahHubLabel = ahHubLabel,
        ahHubShort = ahHubShort,
        vendorSell = vendorSell,
        unitCostCopper = unitCostCopper,
        unitProfitCopper = unitProfitCopper,
        ownedQty = ownedQty,
        craftableFromOwned = craftableFromOwned,
        ownedProfitCopper = ownedProfitCopper,
    }
end

-- FU-041: Rank Roster Characters + Professions by Highest Profit from Easily Farmed Materials (1.60.1)
function PM:ComputeTopEasyFarmRosterRanking(activeHub, evaluatedItems)
    local chars = GetRosterCharsList()
    if #chars == 0 then
        chars = { { name = (C and C.GetPlayerName and C.GetPlayerName()) or "Player" } }
    end

    -- Group easily farmed items by profession
    local easyByProf = {}
    for _, item in ipairs(evaluatedItems or {}) do
        if item.easyFarm then
            easyByProf[item.prof] = easyByProf[item.prof] or {}
            table.insert(easyByProf[item.prof], item)
        end
    end

    local rankings = {}
    for _, ch in ipairs(chars) do
        local cName = (type(ch) == "table" and ch.name) or "Player"
        local profMap = GetCharacterAllProfessionsSafe(ch, cName)
        -- Everyone can farm Cloth / Cooking mats even if only primary profs are scanned; prioritize learned profs
        local checkedProfs = {}
        for pName, skillLv in pairs(profMap) do
            if (tonumber(skillLv) or 0) >= 1 and type(easyByProf[pName]) == "table" then
                checkedProfs[pName] = tonumber(skillLv) or 1
            end
        end
        for pName, skillLv in pairs(checkedProfs) do
            local bestItem = nil
            local bestProfit = -1
            for _, item in ipairs(easyByProf[pName]) do
                local req = tonumber(item.reqSkill) or 0
                if req <= 0 or skillLv >= req then
                    if item.hasFreshScan and type(item.unitProfitCopper) == "number" then
                        if item.unitProfitCopper > bestProfit then
                            bestProfit = item.unitProfitCopper
                            bestItem = item
                        end
                    elseif not bestItem then
                        bestItem = item
                    end
                end
            end
            if bestItem then
                table.insert(rankings, {
                    charName = cName,
                    prof = pName,
                    skillLv = skillLv,
                    bestItem = bestItem,
                    hasFresh = (bestItem.hasFreshScan and type(bestItem.unitProfitCopper) == "number") and true or false,
                    profitCopper = (bestItem.hasFreshScan and type(bestItem.unitProfitCopper) == "number") and bestItem.unitProfitCopper or nil,
                })
            end
        end
    end

    table.sort(rankings, function(a, b)
        if a.hasFresh ~= b.hasFresh then return a.hasFresh end
        local pa = tonumber(a.profitCopper) or -999999999
        local pb = tonumber(b.profitCopper) or -999999999
        if pa ~= pb then return pa > pb end
        if (tonumber(a.skillLv) or 0) ~= (tonumber(b.skillLv) or 0) then
            return (tonumber(a.skillLv) or 0) > (tonumber(b.skillLv) or 0)
        end
        return string.lower(a.charName or "") < string.lower(b.charName or "")
    end)

    return rankings
end

function PM:RefreshMatsProfitMatrix()
    local f = PM.matsProfitFrame
    if type(f) ~= "table" or not f.scrollChild then return end
    if C and type(C.InvalidateAuctionHouseCaches) == "function" then
        C.InvalidateAuctionHouseCaches(true)
    end

    local realm, faction = NS:GetContextKeys()
    local mode = PM.matsProfitMode or "MATS_ONLY"
    local activeHub = (PM.matsProfitHubFilter and BOE_RESALE_HUB_LABELS[PM.matsProfitHubFilter]) and PM.matsProfitHubFilter or "ALL"
    local activeHubLabel = BOE_RESALE_HUB_LABELS[activeHub] or "All Hubs"

    if f.modeBtn then FitBtnText(f.modeBtn, MATS_PROFIT_MODE_LABELS[mode] or "Mode: Reagents & Mats", 6) end
    if f.profBtn then FitBtnText(f.profBtn, "Prof: " .. tostring(PM.matsProfitProfFilter or "ALL"), 6) end
    if f.hubBtn then FitBtnText(f.hubBtn, "Hub: " .. tostring(activeHubLabel), 6) end

    if NS and NS.BankSorter and type(NS.BankSorter.ScanCurrentPlayerInventory) == "function" then
        pcall(NS.BankSorter.ScanCurrentPlayerInventory, NS.BankSorter, NS.BankSorter.isBankOpen == true)
    end
    local inv = (NS and NS.BankSorter and type(NS.BankSorter.GetOwnedItemCountsAcrossRoster) == "function")
        and NS.BankSorter:GetOwnedItemCountsAcrossRoster()
        or { totalByItem = {}, bagsByItem = {}, bankByItem = {}, charCount = 0, bankCharCount = 0 }
    local bankVal = (NS and NS.BankSorter and type(NS.BankSorter.ComputeBankValuation) == "function")
        and NS.BankSorter:ComputeBankValuation(activeHub)
        or { uniqueItems = 0, totalUnits = 0, freshPricedItems = 0, totalAHCopper = 0, totalEstProfitCopper = 0, hasAnyFresh = false }

    -- Evaluate catalog items once with < 24h freshness enforcement
    local evaluated = {}
    for _, entry in ipairs(PM.FOREVER_MATS_ECONOMY_CATALOG) do
        table.insert(evaluated, EvaluateEconomyCatalogEntry(entry, activeHub, inv.totalByItem))
    end

    -- 1. Bank Valuation Banner
    if f.bankBannerTxt then
        if bankVal.uniqueItems == 0 then
            f.bankBannerTxt:SetText("|cffffaa44Bank Valuation:|r Open your bank on any character to snapshot tracked bank items & calculate AH value.")
            if f.bankBannerBg and f.bankBannerBg.SetColorTexture then f.bankBannerBg:SetColorTexture(0.18, 0.14, 0.05, 0.92) end
        elseif bankVal.hasAnyFresh then
            f.bankBannerTxt:SetText(string.format(
                "|cff00ff88Bank AH Value (%s, <24h):|r %s  •  |cff00ff88Est. Bank Profit:|r %s  |cffaaaaaa(%d/%d bank items priced across %d char(s))|r",
                tostring(activeHubLabel),
                FormatResaleCopper(bankVal.totalAHCopper, false),
                FormatResaleCopper(bankVal.totalEstProfitCopper, true),
                bankVal.freshPricedItems, bankVal.uniqueItems, bankVal.bankCharCount
            ))
            if f.bankBannerBg and f.bankBannerBg.SetColorTexture then f.bankBannerBg:SetColorTexture(0.05, 0.18, 0.12, 0.92) end
        else
            f.bankBannerTxt:SetText(string.format(
                "|cffff6655Bank AH Value (%d tracked items):|r %s",
                bankVal.uniqueItems, BOE_RESALE_STALE_PROMPT
            ))
            if f.bankBannerBg and f.bankBannerBg.SetColorTexture then f.bankBannerBg:SetColorTexture(0.28, 0.08, 0.08, 0.92) end
        end
    end

    -- 2. Top Easy-Farm Character + Profession Banner
    local easyRankings = PM:ComputeTopEasyFarmRosterRanking(activeHub, evaluated)
    f._easyRankings = easyRankings
    if f.easyBannerTxt then
        local top = easyRankings[1]
        if top and top.hasFresh and top.bestItem then
            f.easyBannerTxt:SetText(string.format(
                "|cffffd100Top Easy-Farm:|r |cff00aeff%s|r (|cffffffff%s %d|r) -> |cff00ff88%s|r (%s/unit • %s)  |cffaaaaaa(Hover for Top 5)|r",
                tostring(top.charName), tostring(top.prof), tonumber(top.skillLv) or 0,
                tostring(top.bestItem.name), FormatResaleCopper(top.profitCopper, true),
                tostring(top.bestItem.farmZone or "Azeroth")
            ))
        elseif top and top.bestItem then
            f.easyBannerTxt:SetText(string.format(
                "|cffffd100Top Easy-Farm:|r |cff00aeff%s|r (%s %d) — |cffffaa44%s|r",
                tostring(top.charName), tostring(top.prof), tonumber(top.skillLv) or 0, BOE_RESALE_STALE_PROMPT
            ))
        else
            f.easyBannerTxt:SetText("|cffffd100Top Easy-Farm:|r Scan characters with gathering/crafting professions to rank top easy-farm profit.")
        end
    end

    -- 3. Filter & Sort Rows by Selected Profit Mode
        local needle = string.lower((string.gsub(tostring(PM.matsProfitSearch or ""), "^%s*(.-)%s*$", "%1")))
        local needleStripped = (needle ~= "") and string.gsub(needle, "^[a-z]+:%s*", "") or ""
        local rows = {}
        local freshCount = 0
        for _, item in ipairs(evaluated) do
            if item.hasFreshScan then freshCount = freshCount + 1 end
            local passMode = true
            if mode == "MATS_ONLY" then
                passMode = (item.kind == "MAT")
            elseif mode == "OWNED_MATS" then
                passMode = ((item.ownedQty or 0) > 0) or ((item.craftableFromOwned or 0) > 0)
            end
            local passProf = (PM.matsProfitProfFilter == "ALL") or (item.prof == PM.matsProfitProfFilter)
            local passSearch = true
            if needle ~= "" then
                local hay = string.lower(table.concat({
                    tostring(item.name or ""), tostring(item.prof or ""),
                    tostring(item.subType or ""), tostring(item.farmZone or ""),
                }, " "))
                passSearch = (string.find(hay, needle, 1, true) ~= nil)
                    or (needleStripped ~= "" and needleStripped ~= needle and string.find(hay, needleStripped, 1, true) ~= nil)
            end
        if passMode and passProf and passSearch then
            table.insert(rows, item)
        end
    end

    table.sort(rows, function(a, b)
        if a.hasFreshScan ~= b.hasFreshScan then return a.hasFreshScan end
        if mode == "OWNED_MATS" then
            local pa = tonumber(a.ownedProfitCopper) or -999999999
            local pb = tonumber(b.ownedProfitCopper) or -999999999
            if pa ~= pb then return pa > pb end
            if (a.ownedQty or 0) ~= (b.ownedQty or 0) then return (a.ownedQty or 0) > (b.ownedQty or 0) end
        else
            local pa = tonumber(a.unitProfitCopper) or -999999999
            local pb = tonumber(b.unitProfitCopper) or -999999999
            if pa ~= pb then return pa > pb end
        end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)

    local child = f.scrollChild
    local spec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
    local evenC = (spec and spec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.58 }
    local oddC = (spec and spec.rowOddColor) or { 0.04, 0.10, 0.21, 0.32 }
    local curY = 2
    local used = 0

    for _, item in ipairs(rows) do
        used = used + 1
        local row = f.rows[used]
        if not row then
            row = CreateFrame("Button", nil, child)
            row:SetSize(874, 30)
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg
            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(row)
            if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.45, 0.85, 0.25) end

            local rName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rName:SetPoint("LEFT", row, "LEFT", 6, 0)
            rName:SetSize(252, 24)
            rName:SetJustifyH("LEFT")
            if rName.SetWordWrap then rName:SetWordWrap(false) end
            SafeSetMaxLines(rName, 1)
            row.rName = rName

            local rProf = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rProf:SetPoint("LEFT", row, "LEFT", 262, 0)
            rProf:SetSize(96, 24)
            rProf:SetJustifyH("LEFT")
            if rProf.SetWordWrap then rProf:SetWordWrap(false) end
            SafeSetMaxLines(rProf, 1)
            row.rProf = rProf

            local rOwned = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rOwned:SetPoint("LEFT", row, "LEFT", 362, 0)
            rOwned:SetSize(94, 24)
            rOwned:SetJustifyH("CENTER")
            if rOwned.SetWordWrap then rOwned:SetWordWrap(false) end
            row.rOwned = rOwned

            local rAH = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rAH:SetPoint("LEFT", row, "LEFT", 460, 0)
            rAH:SetSize(96, 24)
            rAH:SetJustifyH("RIGHT")
            if rAH.SetWordWrap then rAH:SetWordWrap(false) end
            row.rAH = rAH

            local rProfit = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rProfit:SetPoint("LEFT", row, "LEFT", 560, 0)
            rProfit:SetSize(128, 24)
            rProfit:SetJustifyH("RIGHT")
            if rProfit.SetWordWrap then rProfit:SetWordWrap(false) end
            row.rProfit = rProfit

            local rHubAge = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rHubAge:SetPoint("LEFT", row, "LEFT", 692, 0)
            rHubAge:SetSize(176, 24)
            rHubAge:SetJustifyH("RIGHT")
            if rHubAge.SetWordWrap then rHubAge:SetWordWrap(false) end
            SafeSetMaxLines(rHubAge, 1)
            row.rHubAge = rHubAge

            local rStale = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rStale:SetPoint("LEFT", row, "LEFT", 460, 0)
            rStale:SetSize(408, 24)
            rStale:SetJustifyH("RIGHT")
            if rStale.SetWordWrap then rStale:SetWordWrap(false) end
            SafeSetMaxLines(rStale, 1)
            rStale:Hide()
            row.rStale = rStale

            row:SetScript("OnClick", function(self)
                local d = self._item
                if not d then return end
                if d.farmZone and d.x and d.y then
                    PinBoEVendorLocation({ name = d.name, npc = d.prof .. " Farm", zone = d.farmZone, x = d.x, y = d.y, prof = d.prof })
                else
                    NS:Print(string.format("|cffffd100%s|r (%s) — %s", tostring(d.name), tostring(d.prof), tostring(d.note or d.subType or "")))
                end
            end)
            row:SetScript("OnEnter", function(self)
                local d = self._item
                if not d then return end
                C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, PM.matsProfitFrame or "ANCHOR_RIGHT", function(tt, hasBlizz)
                    if not hasBlizz then
                        tt:SetText("|cffffd100" .. tostring(d.name) .. "|r |cff88ccff[" .. tostring(d.subType or d.kind) .. "]|r", 1, 1, 1)
                    end
                    tt:AddLine("Profession: |cffffffff" .. tostring(d.prof) .. "|r" .. (d.easyFarm and " • |cff00ff88Easy Farm|r" or ""), 0.85, 0.9, 1, true)
                    if d.farmZone then
                        tt:AddLine(string.format("Farm Zone: %s%s", tostring(d.farmZone), (d.x and d.y) and string.format(" (%.1f, %.1f)", d.x, d.y) or ""), 0.8, 0.9, 1, true)
                    end
                    tt:AddLine(string.format("Owned Across Roster: |cff00ff88%d|r%s",
                        tonumber(d.ownedQty) or 0,
                        (d.kind == "CRAFT" and (d.craftableFromOwned or 0) > 0) and (" (Can Craft: " .. tostring(d.craftableFromOwned) .. ")") or ""), 0.9, 0.95, 1, true)
                    if d.hasFreshScan then
                        tt:AddLine(string.format("AH Price (%s): %s", tostring(d.ahHubLabel or "Active AH"), FormatResaleCopper(d.ahPrice, false)), 1, 1, 1, true)
                        if d.unitProfitCopper ~= nil then
                            tt:AddLine("Unit Est. Profit: " .. FormatResaleCopper(d.unitProfitCopper, true), 1, 1, 1, true)
                        end
                        if d.ownedProfitCopper ~= nil then
                            tt:AddLine("Owned Inventory Profit: " .. FormatResaleCopper(d.ownedProfitCopper, true), 1, 1, 1, true)
                        end
                        tt:AddLine("Scan Age: |cff00ff88" .. tostring(FormatScanAgeCompact(d.scanAgeSec) or "<24h") .. "|r", 0.7, 1, 0.75, true)
                    else
                        tt:AddLine("|cffff9944" .. BOE_RESALE_STALE_PROMPT .. "|r", 1, 0.65, 0.3, true)
                    end
                    if d.farmZone and d.x and d.y then
                        tt:AddLine("Click row to place a Map Pin on the farm zone.", 0.4, 0.95, 1, true)
                    end
                end)
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

            f.rows[used] = row
        end

        row._item = item
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if row.bg and row.bg.SetColorTexture then
            local c = (used % 2 == 0) and evenC or oddC
            row.bg:SetColorTexture(c[1], c[2], c[3], c[4])
        end

        local kindTag = (item.kind == "CRAFT") and "|cffa335ee[Craft]|r " or (item.easyFarm and "|cff00ff88[Farm]|r " or "|cff88ccff[Mat]|r ")
        row.rName:SetText(kindTag .. "|cffffffff" .. tostring(item.name) .. "|r")
        row.rProf:SetText("|cff88ccff" .. tostring(item.prof) .. "|r")
        if item.kind == "CRAFT" and (item.craftableFromOwned or 0) > 0 then
            row.rOwned:SetText(string.format("|cff00ff88%d|r |cffaaaaaa(c:%d)|r", item.ownedQty or 0, item.craftableFromOwned or 0))
        else
            row.rOwned:SetText((item.ownedQty or 0) > 0 and ("|cff00ff88" .. tostring(item.ownedQty) .. "|r") or "|cff6666660|r")
        end

        if item.hasFreshScan then
            row.rStale:Hide()
            row.rAH:Show()
            row.rProfit:Show()
            row.rHubAge:Show()
            row.rAH:SetText(FormatResaleCopper(item.ahPrice, false))
            local profVal = (mode == "OWNED_MATS" and item.ownedProfitCopper ~= nil) and item.ownedProfitCopper or item.unitProfitCopper
            row.rProfit:SetText(profVal ~= nil and FormatResaleCopper(profVal, true) or "|cff888888--|r")
            row.rHubAge:SetText(string.format("|cff88ccff%s|r • |cff00ff88%s|r",
                tostring(item.ahHubShort or "AH"), tostring(FormatScanAgeCompact(item.scanAgeSec) or "<1m ago")))
        else
            row.rAH:Hide()
            row.rProfit:Hide()
            row.rHubAge:Hide()
            row.rStale:SetText((item.isStaleScan and "|cffff7755" or "|cffffaa44") .. BOE_RESALE_STALE_PROMPT .. "|r")
            row.rStale:Show()
        end

        row:Show()
        curY = curY + 31
    end

    for i = used + 1, #f.rows do
        f.rows[i]:Hide()
    end

    local viewH = (f.scroll and f.scroll.GetHeight and f.scroll:GetHeight()) or 290
    if viewH < 180 then viewH = 290 end
    child:SetSize(874, math.max(viewH, curY + 42))
    if f.scroll and f.scroll.UpdateScrollChildRect then pcall(f.scroll.UpdateScrollChildRect, f.scroll) end

    f.subtitle:SetText(string.format("%s (%s) — %s • %s • %d/%d items fresh (<24h).",
        NS:GetDisplayRealmName(realm), tostring(faction), tostring(MATS_PROFIT_MODE_LABELS[mode] or mode), tostring(activeHubLabel), freshCount, #evaluated))
    f.footTxt:SetText(string.format("Showing |cff00aeff%d|r items • Owned tracked across |cff00ff88%d|r char(s)", used, inv.charCount or 0))
end

function PM:OpenMatsProfitMatrix(profFilterOpt)
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("matsprofit")
    end

    if type(profFilterOpt) == "string" and profFilterOpt ~= "" then
        local wanted = string.lower(profFilterOpt)
        for _, p in ipairs(MATS_PROFIT_PROF_ORDER) do
            if string.lower(p) == wanted or string.find(string.lower(p), wanted, 1, true) then
                PM.matsProfitProfFilter = p
                break
            end
        end
    end

    if C and type(C.DetectCurrentAHHub) == "function" then
        local detHub, isExact = C.DetectCurrentAHHub()
        if not PM.matsProfitHubManual then
            if isExact and detHub then
                PM.matsProfitHubFilter = detHub
            elseif not PM.matsProfitHubFilter then
                PM.matsProfitHubFilter = "ALL"
            end
        end
    elseif not PM.matsProfitHubFilter then
        PM.matsProfitHubFilter = "ALL"
    end

    if not PM.matsProfitFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineMatsProfitMatrixFrame", UIParent, template)
        f:SetSize(936, 594)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 14)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        if type(ApplyBlueGoldBackdrop) == "function" then
            ApplyBlueGoldBackdrop(f)
        end
        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineMatsProfitMatrixFrame")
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
        if type(StyleThickOutlineTitle) == "function" then
            StyleThickOutlineTitle(title, "|cff00aeffWOWEngine|r |cfff5a623Reagents, Raw Mats, Bank & Easy-Farm Profit Matrix|r")
        else
            title:SetText("|cff00aeffWOWEngine|r |cffffd100Reagents, Raw Mats, Bank & Easy-Farm Profit Matrix|r")
        end

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        f.subtitle = subtitle

        -- Filter Row (Mode | Prof | Hub | Search | Refresh)
        local modeBtn = CreateFrame("Button", "WOWEngineMatsProfitModeBtn", f, "UIPanelButtonTemplate")
        modeBtn:SetSize(184, 22)
        modeBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -56)
        modeBtn:SetScript("OnClick", function()
            local cur = PM.matsProfitMode or "MATS_ONLY"
            local idx = 1
            for i, v in ipairs(MATS_PROFIT_MODE_ORDER) do
                if v == cur then idx = i; break end
            end
            PM.matsProfitMode = MATS_PROFIT_MODE_ORDER[(idx % #MATS_PROFIT_MODE_ORDER) + 1]
            PM:RefreshMatsProfitMatrix()
        end)
        f.modeBtn = modeBtn

        local profBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        profBtn:SetSize(134, 22)
        profBtn:SetPoint("LEFT", modeBtn, "RIGHT", 6, 0)
        profBtn:SetScript("OnClick", function()
            local cur = PM.matsProfitProfFilter or "ALL"
            local idx = 1
            for i, v in ipairs(MATS_PROFIT_PROF_ORDER) do
                if v == cur then idx = i; break end
            end
            PM.matsProfitProfFilter = MATS_PROFIT_PROF_ORDER[(idx % #MATS_PROFIT_PROF_ORDER) + 1]
            PM:RefreshMatsProfitMatrix()
        end)
        f.profBtn = profBtn

        local hubBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubBtn:SetSize(130, 22)
        hubBtn:SetPoint("LEFT", profBtn, "RIGHT", 6, 0)
        hubBtn:SetScript("OnClick", function()
            local cur = PM.matsProfitHubFilter or "ALL"
            local idx = 1
            for i, v in ipairs(BOE_RESALE_HUB_ORDER) do
                if v == cur then idx = i; break end
            end
            PM.matsProfitHubFilter = BOE_RESALE_HUB_ORDER[(idx % #BOE_RESALE_HUB_ORDER) + 1]
            PM.matsProfitHubManual = true
            PM:RefreshMatsProfitMatrix()
        end)
        f.hubBtn = hubBtn

        local searchBox = CreateFrame("EditBox", "WOWEngineMatsProfitSearchBox", f, "InputBoxTemplate")
        searchBox:SetSize(224, 20)
        searchBox:SetPoint("LEFT", hubBtn, "RIGHT", 12, 0)
        searchBox:SetAutoFocus(false)
        searchBox:SetText("")
        searchBox:SetScript("OnTextChanged", function(self)
            PM.matsProfitSearch = self:GetText() or ""
            PM:RefreshMatsProfitMatrix()
        end)
        searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        if C and type(C.AttachSearchBoxItemInput) == "function" then
            C.AttachSearchBoxItemInput(searchBox, function(_, itemName)
                PM.matsProfitSearch = tostring(itemName or "")
                PM:RefreshMatsProfitMatrix()
            end)
        end
        f.searchBox = searchBox

        local refBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        refBtn:SetSize(108, 22)
        refBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -56)
        FitBtnText(refBtn, "Refresh", 6)
        refBtn:SetScript("OnClick", function()
            if C and type(C.InvalidateAuctionHouseCaches) == "function" then
                C.InvalidateAuctionHouseCaches(true)
            end
            if C and type(C.CaptureActiveAHHubSnapshot) == "function" then
                pcall(C.CaptureActiveAHHubSnapshot, nil, PM:GetAllTrackedEconomyItems())
            end
            PM:RefreshMatsProfitMatrix()
        end)

        -- Strip 1: Total AH-Priced Bank Valuation & Total Estimated Profit
        local bankBanner = CreateFrame("Frame", nil, f)
        bankBanner:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -84)
        bankBanner:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -84)
        bankBanner:SetHeight(22)
        local bankBannerBg = bankBanner:CreateTexture(nil, "BACKGROUND")
        bankBannerBg:SetAllPoints(bankBanner)
        if bankBannerBg.SetColorTexture then bankBannerBg:SetColorTexture(0.05, 0.16, 0.24, 0.92) end
        f.bankBannerBg = bankBannerBg
        local bankBannerTxt = bankBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bankBannerTxt:SetPoint("LEFT", bankBanner, "LEFT", 8, 0)
        bankBannerTxt:SetPoint("RIGHT", bankBanner, "RIGHT", -8, 0)
        bankBannerTxt:SetJustifyH("LEFT")
        if bankBannerTxt.SetWordWrap then bankBannerTxt:SetWordWrap(false) end
        SafeSetMaxLines(bankBannerTxt, 1)
        f.bankBannerTxt = bankBannerTxt

        -- Strip 2: Top Character + Profession Easy-Farm Profit Callout (with Top-5 hover breakdown)
        local easyBanner = CreateFrame("Button", nil, f)
        easyBanner:SetPoint("TOPLEFT", bankBanner, "BOTTOMLEFT", 0, -4)
        easyBanner:SetPoint("TOPRIGHT", bankBanner, "BOTTOMRIGHT", 0, -4)
        easyBanner:SetHeight(22)
        local easyBannerBg = easyBanner:CreateTexture(nil, "BACKGROUND")
        easyBannerBg:SetAllPoints(easyBanner)
        if easyBannerBg.SetColorTexture then easyBannerBg:SetColorTexture(0.12, 0.14, 0.28, 0.92) end
        f.easyBannerBg = easyBannerBg
        local easyBannerTxt = easyBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        easyBannerTxt:SetPoint("LEFT", easyBanner, "LEFT", 8, 0)
        easyBannerTxt:SetPoint("RIGHT", easyBanner, "RIGHT", -8, 0)
        easyBannerTxt:SetJustifyH("LEFT")
        if easyBannerTxt.SetWordWrap then easyBannerTxt:SetWordWrap(false) end
        SafeSetMaxLines(easyBannerTxt, 1)
        f.easyBannerTxt = easyBannerTxt
        easyBanner:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:SetText("|cffffd100Top Roster Characters & Professions (Easy-Farm Mats)|r", 1, 0.85, 0.2)
            local ranks = f._easyRankings or {}
            if #ranks == 0 then
                GameTooltip:AddLine("No characters with gathering/crafting professions scanned yet.", 0.8, 0.8, 0.8, true)
            else
                for i = 1, math.min(5, #ranks) do
                    local rk = ranks[i]
                    local valStr = rk.hasFresh and (FormatResaleCopper(rk.profitCopper, true) .. "/unit") or ("|cffffaa44" .. BOE_RESALE_STALE_PROMPT .. "|r")
                    GameTooltip:AddLine(string.format("#%d |cff00aeff%s|r (%s %d) — |cffffffff%s|r: %s",
                        i, tostring(rk.charName), tostring(rk.prof), tonumber(rk.skillLv) or 0,
                        tostring(rk.bestItem and rk.bestItem.name or "?"), valStr), 0.9, 0.95, 1, true)
                end
            end
            GameTooltip:Show()
        end)
        easyBanner:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        -- Column Header Bar
        local colHdr = CreateFrame("Frame", nil, f)
        colHdr:SetPoint("TOPLEFT", easyBanner, "BOTTOMLEFT", 0, -4)
        colHdr:SetPoint("TOPRIGHT", easyBanner, "BOTTOMRIGHT", 0, -4)
        colHdr:SetHeight(24)
        local chBg = colHdr:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHdr)
        f.chBg = chBg
        local initSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
        local initStrip = (initSpec and initSpec.stripBgColor) or { 0.05, 0.14, 0.30, 0.96 }
        if chBg.SetColorTexture then chBg:SetColorTexture(initStrip[1], initStrip[2], initStrip[3], initStrip[4]) end

        local mCols = {
            { x = 6,   w = 252, j = "LEFT",   lbl = "|cffffd100Reagent / Raw Mat / Craftable (Click: Farm Pin)|r" },
            { x = 262, w = 96,  j = "LEFT",   lbl = "|cff00aeffProfession|r" },
            { x = 362, w = 94,  j = "CENTER", lbl = "|cff00aeffOwned (Roster)|r" },
            { x = 460, w = 96,  j = "RIGHT",  lbl = "|cff00aeffAH Price|r" },
            { x = 560, w = 128, j = "RIGHT",  lbl = "|cff00ff88Est. Profit|r" },
            { x = 692, w = 176, j = "RIGHT",  lbl = "|cff00aeffAH Hub / Scan Age|r" },
        }
        for _, col in ipairs(mCols) do
            local h = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("LEFT", colHdr, "LEFT", col.x, 0)
            h:SetWidth(col.w)
            h:SetJustifyH(col.j)
            h:SetText(col.lbl)
        end

        local listBox = CreateFrame("Frame", nil, f, template)
        listBox:SetPoint("TOPLEFT", colHdr, "BOTTOMLEFT", 0, -4)
        listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 42)
        if listBox.SetClipsChildren then pcall(listBox.SetClipsChildren, listBox, true) end
        if listBox.SetBackdrop then
            pcall(function()
                listBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                listBox:SetBackdropColor(0.02, 0.06, 0.14, 0.92)
                listBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.45)
            end)
        end
        f.listBox = listBox

        local scroll = CreateFrame("ScrollFrame", "WOWEngineMatsProfitScroll", listBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 8)
        scroll:EnableMouseWheel(true)
        if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local maxR = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
            self:SetVerticalScroll(math.max(0, math.min(maxR, cur - (delta * 93))))
        end)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(874, 300)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        local hubFootBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubFootBtn:SetSize(112, 22)
        hubFootBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 10)
        FitBtnText(hubFootBtn, "Spreadsheets v", 6)
        hubFootBtn:SetScript("OnClick", function(self)
            if NS and type(NS.ToggleMatrixSwitcherMenu) == "function" then
                NS:ToggleMatrixSwitcherMenu(self, "mats_profit")
            elseif NS and NS.OpenMatricesHub then
                NS:OpenMatricesHub()
            end
        end)

        local resaleBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        resaleBtn:SetSize(108, 22)
        resaleBtn:SetPoint("LEFT", hubFootBtn, "RIGHT", 6, 0)
        FitBtnText(resaleBtn, "BoE Resale", 6)
        resaleBtn:SetScript("OnClick", function() PM:OpenBoEResaleMatrix() end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 22)
        closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local themeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 22, minWidth = 122 })
            if themeBtn then themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0) end
        end

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", resaleBtn, "RIGHT", 10, 0)
        footTxt:SetPoint("RIGHT", themeBtn or closeFoot, "LEFT", -10, 0)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 44,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = subtitle,
                subPanels = { listBox },
                onThemeChanged = function(frame, _, spec)
                    if type(spec) ~= "table" then return end
                    local sc = spec.stripBgColor or { 0.05, 0.14, 0.30, 0.96 }
                    if frame.chBg and frame.chBg.SetColorTexture then
                        frame.chBg:SetColorTexture(sc[1], sc[2], sc[3], sc[4])
                    end
                    if frame:IsShown() then PM:RefreshMatsProfitMatrix() end
                end,
            })
        end

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "mats_profit", {
                closeBtn = closeBtn, titleFS = title, subFS = subtitle, existingHubBtns = { hubFootBtn },
            })
        end

        PM.matsProfitFrame = f
    end

    if C and type(C.InvalidateAuctionHouseCaches) == "function" then
        C.InvalidateAuctionHouseCaches(true)
    end
    if C and type(C.CaptureActiveAHHubSnapshot) == "function" then
        pcall(C.CaptureActiveAHHubSnapshot, nil, PM:GetAllTrackedEconomyItems())
    end
    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PM.matsProfitFrame)
    end
    PM.matsProfitFrame:Show()
    PM.matsProfitFrame:Raise()
    PM:RefreshMatsProfitMatrix()
end

function PM:ToggleMatsProfitMatrix()
    if PM.matsProfitFrame and PM.matsProfitFrame.IsShown and PM.matsProfitFrame:IsShown() then
        PM.matsProfitFrame:Hide()
    else
        PM:OpenMatsProfitMatrix()
    end
end

-- Theme-aware styling for the compact ProfessionsFrame overview button without altering native Blizzard frame borders
local function ApplyOverviewButtonTheme(btn)
    if type(btn) ~= "table" or not btn.SetText then return end
    local mode = "default"
    if NS and NS.Theme and type(NS.Theme.GetMode) == "function" then
        mode = NS.Theme:GetMode()
    end

    if mode == "wow" then
        -- Native Standard WoW In-Game Theme: pure Blizzard UIPanelButtonTemplate artwork + #FFD100 gold label
        FitBtnText(btn, "|cffffd100Master Prof Matrix|r", 8)
        if btn._weAccentTop then btn._weAccentTop:Hide() end
        if btn._weAccentBot then btn._weAccentBot:Hide() end
    else
        -- IllusoryBias Navy & Gold Theme (#0A192F / #F5A623) accent strictly inside the button chrome
        FitBtnText(btn, "|cff00aeffMaster|r |cfff5a623Prof Matrix|r", 8)
        if not btn._weAccentTop and type(btn.CreateTexture) == "function" then
            local topLine = btn:CreateTexture(nil, "OVERLAY")
            topLine:SetHeight(1)
            topLine:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -1)
            topLine:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -3, -1)
            if topLine.SetColorTexture then
                topLine:SetColorTexture(0.961, 0.651, 0.137, 0.85)
            end
            btn._weAccentTop = topLine

            local botLine = btn:CreateTexture(nil, "OVERLAY")
            botLine:SetHeight(1)
            botLine:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 3, 1)
            botLine:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 1)
            if botLine.SetColorTexture then
                botLine:SetColorTexture(0.961, 0.651, 0.137, 0.85)
            end
            btn._weAccentBot = botLine
        end
        if btn._weAccentTop then btn._weAccentTop:Show() end
        if btn._weAccentBot then btn._weAccentBot:Show() end
    end
end

-- Attach compact Master Profession Matrix launcher to the native Spellbook Professions overview frame (ProfessionsFrame)
local function AttachProfessionOverviewButton()
    local hostFrame = _G.ProfessionsFrame
    if type(hostFrame) ~= "table" or type(hostFrame.CreateFontString) ~= "function" then
        return nil
    end

    local btn = PM.profOverviewBtn or _G.WOWEngineProfOverviewMasterBtn
    if not btn then
        local ok, created = pcall(CreateFrame, "Button", "WOWEngineProfOverviewMasterBtn", hostFrame, "UIPanelButtonTemplate")
        if not ok or not created then return nil end
        btn = created
        btn:SetSize(136, 20)
        btn:SetScript("OnClick", function()
            if NS and type(NS.CloseOtherMatrices) == "function" then
                NS:CloseOtherMatrices("master")
            end
            if NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenMasterMatrix) == "function" then
                NS.ProfessionMatrices:OpenMasterMatrix()
            elseif type(PM.OpenMasterMatrix) == "function" then
                PM:OpenMasterMatrix()
            end
        end)
        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffWOWEngine|r |cfff5a623Master Profession Matrix|r")
            GameTooltip:AddLine("Open the account-wide Master Profession Completionism Matrix across Vendors, Trainers, Quests & Drops.", 0.85, 0.92, 1.0, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        PM.profOverviewBtn = btn

        if NS and NS.Theme and type(NS.Theme.RegisterListener) == "function" then
            NS.Theme:RegisterListener("WOWEngineProfOverviewMasterBtn", function()
                if PM.profOverviewBtn then
                    pcall(ApplyOverviewButtonTheme, PM.profOverviewBtn)
                end
            end)
        end
    end

    btn:SetParent(hostFrame)
    btn:SetSize(136, 20)
    btn:ClearAllPoints()
    local closeBtn = _G.ProfessionsFrameCloseButton or hostFrame.CloseButton
    local anchoredToClose = false
    if type(closeBtn) == "table" and type(closeBtn.GetPoint) == "function" then
        local okPt, pt = pcall(closeBtn.GetPoint, closeBtn)
        if okPt and pt then
            btn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
            anchoredToClose = true
        end
    end
    if not anchoredToClose then
        btn:SetPoint("TOPRIGHT", hostFrame, "TOPRIGHT", -32, -5)
    end
    if type(btn.SetFrameLevel) == "function" and type(hostFrame.GetFrameLevel) == "function" then
        pcall(btn.SetFrameLevel, btn, (hostFrame:GetFrameLevel() or 10) + 5)
    end
    pcall(ApplyOverviewButtonTheme, btn)
    btn:Show()
    return btn
end

PM.hookedOverviewFrames = PM.hookedOverviewFrames or {}

local function EnsureOverviewHooks()
    -- Idempotent OnShow + hooksecurefunc wiring for ProfessionsFrame and SpellBookFrame (zero taint, zero duplicate hooks)
    local pf = _G.ProfessionsFrame
    if type(pf) == "table" then
        if not PM.hookedOverviewFrames["ProfessionsFrame_OnShow"] and type(pf.HookScript) == "function" then
            PM.hookedOverviewFrames["ProfessionsFrame_OnShow"] = true
            pcall(pf.HookScript, pf, "OnShow", function()
                pcall(AttachProfessionOverviewButton)
            end)
        end
        if not PM.hookedOverviewFrames["ProfessionsFrame_Show"] and type(hooksecurefunc) == "function" and type(pf.Show) == "function" then
            PM.hookedOverviewFrames["ProfessionsFrame_Show"] = true
            pcall(hooksecurefunc, pf, "Show", function()
                pcall(AttachProfessionOverviewButton)
            end)
        end
    end

    local sbf = _G.SpellBookFrame
    if type(sbf) == "table" then
        if not PM.hookedOverviewFrames["SpellBookFrame_OnShow"] and type(sbf.HookScript) == "function" then
            PM.hookedOverviewFrames["SpellBookFrame_OnShow"] = true
            pcall(sbf.HookScript, sbf, "OnShow", function()
                pcall(EnsureOverviewHooks)
                pcall(AttachProfessionOverviewButton)
            end)
        end
        if not PM.hookedOverviewFrames["SpellBookFrame_Show"] and type(hooksecurefunc) == "function" and type(sbf.Show) == "function" then
            PM.hookedOverviewFrames["SpellBookFrame_Show"] = true
            pcall(hooksecurefunc, sbf, "Show", function()
                pcall(EnsureOverviewHooks)
                pcall(AttachProfessionOverviewButton)
            end)
        end
    end

    if not PM.hookedOverviewFrames["ToggleSpellBook"] and type(hooksecurefunc) == "function" and type(_G.ToggleSpellBook) == "function" then
        PM.hookedOverviewFrames["ToggleSpellBook"] = true
        pcall(hooksecurefunc, "ToggleSpellBook", function()
            pcall(EnsureOverviewHooks)
            pcall(AttachProfessionOverviewButton)
        end)
    end
end

function PM:AttachProfessionOverviewButton()
    EnsureOverviewHooks()
    return AttachProfessionOverviewButton()
end

function PM:AttachProfessionWindowButtons()
    EnsureOverviewHooks()
    if _G.ProfessionsFrame then
        pcall(AttachProfessionOverviewButton)
    end
    if _G.TradeSkillFrame then
        pcall(AttachButtonToFrame, _G.TradeSkillFrame, "TradeSkillFrame", -38, -14)
    end
    if _G.CraftFrame then
        pcall(AttachButtonToFrame, _G.CraftFrame, "CraftFrame", -38, -14)
    end
end

function PM:Init()
    if PM.initialized then return end
    PM.initialized = true

    local ev = CreateFrame("Frame")
    pcall(ev.RegisterEvent, ev, "TRADE_SKILL_SHOW")
    pcall(ev.RegisterEvent, ev, "CRAFT_SHOW")
    pcall(ev.RegisterEvent, ev, "ADDON_LOADED")
    pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
    pcall(ev.RegisterEvent, ev, "NEW_RECIPE_LEARNED")
    pcall(ev.RegisterEvent, ev, "QUEST_TURNED_IN")
    pcall(ev.RegisterEvent, ev, "UPDATE_FACTION")
    pcall(ev.RegisterEvent, ev, "SKILL_LINES_CHANGED")
    local pmEventRefreshPending = false
    local function ScheduleVisibleMatricesRefresh()
        if pmEventRefreshPending then return end
        local anyShown = (PM.tqFrame and PM.tqFrame.IsShown and PM.tqFrame:IsShown())
            or (PM.masterFrame and PM.masterFrame.IsShown and PM.masterFrame:IsShown())
            or (PM.repFrame and PM.repFrame.IsShown and PM.repFrame:IsShown())
            or (PM.bookFrame and PM.bookFrame.IsShown and PM.bookFrame:IsShown())
            or (PM.worldDropFrame and PM.worldDropFrame.IsShown and PM.worldDropFrame:IsShown())
            or (PM.campFrame and PM.campFrame.IsShown and PM.campFrame:IsShown())
        if not anyShown then return end
        pmEventRefreshPending = true
        local function doRefresh()
            pmEventRefreshPending = false
            pcall(function()
                if PM.tqFrame and PM.tqFrame.IsShown and PM.tqFrame:IsShown() then
                    PM:RefreshTrainerQuestMatrix()
                end
                if PM.masterFrame and PM.masterFrame.IsShown and PM.masterFrame:IsShown() then
                    PM:RefreshMasterMatrix()
                end
                if PM.repFrame and PM.repFrame.IsShown and PM.repFrame:IsShown() then
                    PM:RefreshReputationMatrix()
                end
                if PM.bookFrame and PM.bookFrame.IsShown and PM.bookFrame:IsShown() then
                    PM:RefreshBookMatrix()
                end
                if PM.worldDropFrame and PM.worldDropFrame.IsShown and PM.worldDropFrame:IsShown() then
                    PM:RefreshWorldDropMatrix()
                end
                if PM.campFrame and PM.campFrame.IsShown and PM.campFrame:IsShown() then
                    PM:RefreshCampMatrix()
                end
            end)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(0.20, doRefresh)
        else
            doRefresh()
        end
    end

    ev:SetScript("OnEvent", function(_, event, arg1)
        pcall(function()
            if event == "TRADE_SKILL_SHOW" or event == "CRAFT_SHOW" or event == "PLAYER_ENTERING_WORLD" then
                if event == "TRADE_SKILL_SHOW" or event == "CRAFT_SHOW" then
                    PM:InvalidateCatalogCaches()
                end
                PM:AttachProfessionWindowButtons()
            elseif event == "ADDON_LOADED" then
                if arg1 == "Blizzard_Professions"
                    or arg1 == "Blizzard_TrainerUI"
                    or arg1 == "Blizzard_TradeSkillUI"
                    or arg1 == "Blizzard_CraftUI"
                    or arg1 == "Blizzard_SpellBook"
                    or arg1 == "WOWEngine" then
                    PM:AttachProfessionWindowButtons()
                end
            elseif event == "NEW_RECIPE_LEARNED" or event == "QUEST_TURNED_IN" or event == "UPDATE_FACTION" or event == "SKILL_LINES_CHANGED" then
                PM:InvalidateCatalogCaches()
                if NS and NS.VendorRecipeAlert and type(NS.VendorRecipeAlert.InvalidateRecipeStatusCache) == "function" then
                    NS.VendorRecipeAlert:InvalidateRecipeStatusCache()
                end
                ScheduleVisibleMatricesRefresh()
            end
        end)
    end)

    PM:AttachProfessionWindowButtons()
end

-- ============================================================
-- 8. DEDICATED CAMP FEATURES & BLUEPRINTS MATRIX (41 FOREVER 1.60.1) — ERR-078
-- Dedicated standalone window (never shares Master Profession Completionist Matrix!)
-- ============================================================
PM.campTierFilter   = PM.campTierFilter   or "ALL"      -- "ALL" | "T1" | "T2" | "T3"
PM.campStatusFilter = PM.campStatusFilter or "ALL"      -- "ALL" | "MISSING" | "LEARNED"
PM.campCharIdx      = PM.campCharIdx      or 0          -- 0 = All Roster, 1..N = specific character
PM.campProfFilter   = PM.campProfFilter   or "ALL"      -- "ALL" | "LEARNED" | specific profession
PM.campSearch       = PM.campSearch       or ""

local CAMP_TIERS = { "ALL", "T1", "T2", "T3" }
local CAMP_STATUSES = { "ALL", "MISSING", "LEARNED" }
local CAMP_PROFS = {
    "ALL", "LEARNED",
    "Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering",
    "First Aid", "Fishing", "Herbalism", "Leatherworking", "Mining", "Skinning", "Tailoring",
}

local function PinCampFeatureLocation(cr)
    if type(cr) ~= "table" then return end
    local xNum, yNum = tonumber(cr.x), tonumber(cr.y)
    if not xNum or not yNum then
        if NS and NS.Print then
            NS:Print(string.format("|cffffd100%s|r — %s (%s). Exact coordinates not yet captured in-game.",
                tostring(cr.name or "Camp Feature"), tostring(cr.npc or cr.dungeon or "Trainer"), tostring(cr.zone or "Azeroth")))
        end
        return
    end
    if NS and NS.WaveTracker and type(NS.WaveTracker.LocateAndPinTarget) == "function" then
        NS.WaveTracker:LocateAndPinTarget({
            npc = cr.npc or cr.dungeon or cr.name,
            npcID = cr.npcID,
            zone = cr.zone,
            subzone = cr.dungeon or cr.subzone,
            x = xNum,
            y = yNum,
            mapID = cr.mapID,
            sourceType = (cr.unlockSource == "trainer") and "Trainer" or "Dungeon Drop",
            recipeName = cr.name,
            itemID = cr.itemID,
            spellID = cr.spellID,
        })
    elseif NS and NS.WaveTracker and type(NS.WaveTracker.PlaceMapPin) == "function" then
        NS.WaveTracker:PlaceMapPin(cr.mapID, xNum, yNum, cr.zone,
            tostring(cr.name or "Camp Blueprint"),
            "|cffffd100" .. tostring(cr.npc or cr.name or "Camp Blueprint") .. "|r", {
                kind = (cr.unlockSource == "trainer") and "trainer" or "recipe",
                npcID = cr.npcID,
                npcName = cr.npc or cr.dungeon or cr.name,
                recipeName = cr.name,
                itemID = cr.itemID,
                spellID = cr.spellID,
            })
    end
end

function PM:OpenCampMatrix(initialOpt)
    NS:CloseOtherMatrices("camp")
    if type(initialOpt) == "string" and initialOpt ~= "" then
        local low = string.lower(string.gsub(initialOpt, "^%s*(.-)%s*$", "%1"))
        if low == "t1" or low == "1" or low == "trainer" then
            PM.campTierFilter = "T1"
        elseif low == "t2" or low == "2" or low == "dungeon" then
            PM.campTierFilter = "T2"
        elseif low == "t3" or low == "3" or low == "endgame" then
            PM.campTierFilter = "T3"
        elseif low == "missing" then
            PM.campStatusFilter = "MISSING"
        elseif low == "learned" then
            PM.campStatusFilter = "LEARNED"
        elseif low == "all" then
            PM.campTierFilter = "ALL"
            PM.campStatusFilter = "ALL"
            PM.campProfFilter = "ALL"
        else
            local norm = NormalizeProf(initialOpt)
            if norm then PM.campProfFilter = norm end
        end
    end
    if NS.Roster and NS.Roster.ScanAll then
        pcall(NS.Roster.ScanAll, NS.Roster, true)
    end
    if NS.VendorRecipeAlert and NS.VendorRecipeAlert.ScanOpenTradeSkill then
        pcall(NS.VendorRecipeAlert.ScanOpenTradeSkill, NS.VendorRecipeAlert)
    end

    if not PM.campFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineCampMatrixFrame", UIParent, template)
        f:SetSize(864, 558)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineCampMatrixFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        StyleThickOutlineTitle(title, string.format("|cff00aeffWOWEngine|r |cfff5a623-- Camp Features & Blueprints Matrix (%d Forever 1.60.1)|r", #(PM.CAMP_RECIPES or {})))

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.subtitle = sub

        -- Filter Row 1 (y = -56): Tier | Status | Character | Profession | Master Matrix Jump
        local tierBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tierBtn:SetSize(136, 22)
        tierBtn:SetPoint("TOPLEFT", 14, -56)
        tierBtn:SetScript("OnClick", function()
            local nxtIdx = 1
            for i, t in ipairs(CAMP_TIERS) do
                if t == PM.campTierFilter then
                    nxtIdx = (i % #CAMP_TIERS) + 1
                    break
                end
            end
            PM.campTierFilter = CAMP_TIERS[nxtIdx] or "ALL"
            PM:RefreshCampMatrix()
        end)
        f.tierBtn = tierBtn

        local statusBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        statusBtn:SetSize(126, 22)
        statusBtn:SetPoint("LEFT", tierBtn, "RIGHT", 6, 0)
        statusBtn:SetScript("OnClick", function()
            local nxtIdx = 1
            for i, s in ipairs(CAMP_STATUSES) do
                if s == PM.campStatusFilter then
                    nxtIdx = (i % #CAMP_STATUSES) + 1
                    break
                end
            end
            PM.campStatusFilter = CAMP_STATUSES[nxtIdx] or "ALL"
            PM:RefreshCampMatrix()
        end)
        f.statusBtn = statusBtn

        local charBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        charBtn:SetSize(166, 22)
        charBtn:SetPoint("LEFT", statusBtn, "RIGHT", 6, 0)
        charBtn:SetScript("OnClick", function()
            local chars = GetRosterCharsList()
            local cur = tonumber(PM.campCharIdx) or 0
            if #chars == 0 then
                PM.campCharIdx = 0
            elseif cur >= #chars then
                PM.campCharIdx = 0
            else
                PM.campCharIdx = cur + 1
            end
            PM:RefreshCampMatrix()
        end)
        f.charBtn = charBtn

        local profBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        profBtn:SetSize(148, 22)
        profBtn:SetPoint("LEFT", charBtn, "RIGHT", 6, 0)
        profBtn:SetScript("OnClick", function()
            local nxtIdx = 1
            for i, p in ipairs(CAMP_PROFS) do
                if p == PM.campProfFilter then
                    nxtIdx = (i % #CAMP_PROFS) + 1
                    break
                end
            end
            PM.campProfFilter = CAMP_PROFS[nxtIdx] or "ALL"
            PM:RefreshCampMatrix()
        end)
        f.profBtn = profBtn

        local masterJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        masterJump:SetSize(116, 22)
        masterJump:SetPoint("TOPRIGHT", -14, -56)
        FitBtnText(masterJump, "Master Matrix", 6)
        masterJump:SetScript("OnClick", function() PM:OpenMasterMatrix() end)

        -- Filter Row 2 (y = -84): Search Box + Clear + Pin Guidance Hint
        local searchLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        searchLbl:SetPoint("TOPLEFT", 16, -88)
        searchLbl:SetText("|cffffd100Search:|r")

        local searchBox = CreateFrame("EditBox", "WOWEngineCampSearchBox", f, "InputBoxTemplate")
        searchBox:SetSize(270, 20)
        searchBox:SetPoint("LEFT", searchLbl, "RIGHT", 10, 0)
        searchBox:SetAutoFocus(false)
        searchBox:SetScript("OnTextChanged", function(self)
            PM.campSearch = tostring(self:GetText() or "")
            PM:RefreshCampMatrix()
        end)
        searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        f.searchBox = searchBox

        local clearBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        clearBtn:SetSize(60, 20)
        clearBtn:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)
        FitBtnText(clearBtn, "Clear", 4)
        clearBtn:SetScript("OnClick", function()
            PM.campSearch = ""
            if f.searchBox then f.searchBox:SetText("") end
            PM:RefreshCampMatrix()
        end)

        local hintTxt = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hintTxt:SetPoint("LEFT", clearBtn, "RIGHT", 10, 0)
        hintTxt:SetPoint("RIGHT", f, "RIGHT", -16, 0)
        hintTxt:SetJustifyH("RIGHT")
        if hintTxt.SetWordWrap then hintTxt:SetWordWrap(false) end
        hintTxt:SetText("Hover for full roster status | Click Pin or row for Map / TomTom")
        f.hintTxt = hintTxt

        -- Column Header (y = -112)
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -112)
        colHeader:SetPoint("TOPRIGHT", -14, -112)
        colHeader:SetHeight(24)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        f.chBg = chBg
        ApplyStripColor(chBg, GetMatrixThemeSpec())

        local cols = {
            { x = 8,   w = 222, lbl = "Camp Feature / Blueprint (Req)", j = "LEFT" },
            { x = 234, w = 88,  lbl = "Profession",                     j = "LEFT" },
            { x = 326, w = 216, lbl = "Source / Boss / Dungeon",        j = "LEFT" },
            { x = 546, w = 132, lbl = "Zone & Coords",                  j = "LEFT" },
            { x = 682, w = 64,  lbl = "Status",                         j = "RIGHT" },
            { x = 750, w = 48,  lbl = "Pin",                            j = "CENTER" },
        }
        for _, col in ipairs(cols) do
            local h = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("LEFT", colHeader, "LEFT", col.x, 0)
            h:SetWidth(col.w)
            h:SetJustifyH(col.j)
            h:SetText("|cffffd100" .. col.lbl .. "|r")
        end

        -- Framed Scroll Container
        local listBox = CreateFrame("Frame", nil, f, template)
        listBox:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 50)
        if listBox.SetClipsChildren then pcall(listBox.SetClipsChildren, listBox, true) end
        if listBox.SetBackdrop then
            pcall(function()
                listBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                listBox:SetBackdropColor(0.02, 0.06, 0.14, 0.92)
                listBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.45)
            end)
        end
        f.listBox = listBox

        local scroll = CreateFrame("ScrollFrame", "WOWEngineCampMatrixScroll", listBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 10)
        scroll:EnableMouseWheel(true)
        if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local maxR = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
            self:SetVerticalScroll(math.max(0, math.min(maxR, cur - (delta * 87))))
        end)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(800, 340)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Footer
        local dropsJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        dropsJump:SetSize(108, 24)
        dropsJump:SetPoint("BOTTOMLEFT", 14, 12)
        FitBtnText(dropsJump, "World Drops", 4)
        dropsJump:SetScript("OnClick", function() PM:OpenWorldDropMatrix() end)

        local tqJump = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tqJump:SetSize(116, 24)
        tqJump:SetPoint("LEFT", dropsJump, "RIGHT", 6, 0)
        FitBtnText(tqJump, "Trainer & Quest", 4)
        tqJump:SetScript("OnClick", function() PM:OpenTrainerQuestMatrix() end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(78, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitBtnText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local themeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 116 })
            if themeBtn then
                themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", tqJump, "RIGHT", 8, 0)
        footTxt:SetPoint("RIGHT", themeBtn or closeFoot, "LEFT", -8, 0)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                subPanels = { listBox },
                onThemeChanged = function(frame, _, spec)
                    ApplyStripColor(frame.chBg, spec)
                    if frame:IsShown() then PM:RefreshCampMatrix() end
                end,
            })
        end

        f:HookScript("OnShow", function()
            if NS and NS.Theme and type(NS.Theme.ApplyToFrame) == "function" then
                pcall(NS.Theme.ApplyToFrame, NS.Theme, f)
            end
        end)

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "camp_features", {
                closeBtn = closeBtn, titleFS = title, subFS = sub,
            })
        end

        PM.campFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PM.campFrame)
    end
    PM.campFrame:Show()
    PM.campFrame:Raise()
    PM:RefreshCampMatrix()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if PM.campFrame and PM.campFrame:IsShown() and PM.campFrame.scroll and PM.campFrame.scroll.UpdateScrollChildRect then
                pcall(PM.campFrame.scroll.UpdateScrollChildRect, PM.campFrame.scroll)
            end
        end)
    end
end

function PM:ToggleCampMatrix(initialOpt)
    if PM.campFrame and PM.campFrame.IsShown and PM.campFrame:IsShown() then
        PM.campFrame:Hide()
    else
        PM:OpenCampMatrix(initialOpt)
    end
end

function PM:RefreshCampMatrix()
    local f = PM.campFrame
    if type(f) ~= "table" or not f.scrollChild then return end

    local _, faction = NS:GetContextKeys()
    local chars = GetRosterCharsList()
    if #chars == 0 then
        chars = { { name = (C and C.GetPlayerName and C.GetPlayerName()) or "Player" } }
    end

    local charIdx = tonumber(PM.campCharIdx) or 0
    if charIdx < 0 or charIdx > #chars then
        charIdx = 0
        PM.campCharIdx = 0
    end
    local isAllRoster = (charIdx == 0)
    local selChar = (not isAllRoster) and chars[charIdx] or nil
    local selCharName = (selChar and selChar.name) or "All Roster"

    local profsByChar = {}
    for _, ch in ipairs(chars) do
        if type(ch) == "table" and ch.name then
            profsByChar[ch.name] = GetCharacterAllProfessionsSafe(ch, ch.name)
        end
    end
    local selProfs = (not isAllRoster) and (profsByChar[selCharName] or {}) or nil

    local tierLabels = {
        ALL = "Tier: All (41)",
        T1  = "Tier: T1 Trainer",
        T2  = "Tier: T2 Dungeon",
        T3  = "Tier: T3 Endgame",
    }
    local statusLabels = {
        ALL     = "Status: All",
        MISSING = "|cffffd100Status: Missing|r",
        LEARNED = "|cff00ff00Status: Learned|r",
    }
    FitBtnText(f.tierBtn, tierLabels[PM.campTierFilter or "ALL"] or "Tier: All (41)", 6)
    FitBtnText(f.statusBtn, statusLabels[PM.campStatusFilter or "ALL"] or "Status: All", 6)
    FitBtnText(f.charBtn, isAllRoster and "Char: All Roster" or ("Char: " .. tostring(selCharName)), 6)
    local profLabel = (PM.campProfFilter == "LEARNED") and "Prof: Learned Only" or ("Prof: " .. tostring(PM.campProfFilter or "ALL"))
    FitBtnText(f.profBtn, profLabel, 6)

    local needle = string.lower(tostring(PM.campSearch or ""))
    needle = string.gsub(needle, "^%s*(.-)%s*$", "%1")

    local child = f.scrollChild
    local curY = 2
    local rowUsed = 0
    local totalApplicable, totalLearned, totalMissing = 0, 0, 0
    local t1Cnt, t2Cnt, t3Cnt = 0, 0, 0

    for _, cr in ipairs(PM.CAMP_RECIPES or {}) do
        if type(cr) == "table" and cr.name then
            local crFac = cr.faction or "Neutral"
            local facOk = (crFac == "Neutral" or crFac == faction)
            if facOk then
                local tNum = tonumber(cr.tier) or 1
                if tNum == 1 then t1Cnt = t1Cnt + 1
                elseif tNum == 2 then t2Cnt = t2Cnt + 1
                else t3Cnt = t3Cnt + 1 end

                local tierTag = (tNum == 1 and "T1") or (tNum == 2 and "T2") or "T3"
                local passTier = (PM.campTierFilter == "ALL") or (PM.campTierFilter == tierTag)

                -- Compute per-character learned/missing status across roster or selected character
                local cProf = NormalizeProf(cr.prof) or tostring(cr.prof or "Cooking")
                local rosterDetail = {}
                local knownChars, eligChars, ownedChars = 0, 0, 0
                local singleHasProf, singleState, singleLoc = false, "notlearned", nil

                if isAllRoster then
                    for _, ch in ipairs(chars) do
                        local cn = ch.name
                        local cp = profsByChar[cn]
                        if cp and ((tonumber(cp[cProf]) or 0) >= 1) then
                            eligChars = eligChars + 1
                            local st, loc = PM:GetRecipeStatusForChar(cn, cr)
                            if st == "known" then
                                knownChars = knownChars + 1
                            elseif loc then
                                ownedChars = ownedChars + 1
                            end
                            table.insert(rosterDetail, { name = cn, state = st, loc = loc, skill = tonumber(cp[cProf]) or 0 })
                        end
                    end
                else
                    singleHasProf = (selProfs ~= nil) and ((tonumber(selProfs[cProf]) or 0) >= 1)
                    if singleHasProf then
                        eligChars = 1
                        singleState, singleLoc = PM:GetRecipeStatusForChar(selCharName, cr)
                        if singleState == "known" then knownChars = 1
                        elseif singleLoc then ownedChars = 1 end
                        table.insert(rosterDetail, { name = selCharName, state = singleState, loc = singleLoc, skill = tonumber(selProfs[cProf]) or 0 })
                    end
                end

                local isLearnedRow = (eligChars > 0) and (knownChars > 0)
                local isMissingRow = (eligChars > 0) and (knownChars < eligChars)
                if eligChars > 0 then
                    totalApplicable = totalApplicable + 1
                    if isLearnedRow then totalLearned = totalLearned + 1 end
                    if isMissingRow then totalMissing = totalMissing + 1 end
                end

                local passProf = (PM.campProfFilter == "ALL")
                    or (PM.campProfFilter == "LEARNED" and (eligChars > 0))
                    or (cProf == PM.campProfFilter)

                local passStatus = true
                if PM.campStatusFilter == "MISSING" then
                    passStatus = isMissingRow
                elseif PM.campStatusFilter == "LEARNED" then
                    passStatus = isLearnedRow
                end

                local passSearch = true
                if needle ~= "" then
                    local hay = string.lower(table.concat({
                        tostring(cr.name or ""),
                        tostring(cProf),
                        tostring(cr.npc or ""),
                        tostring(cr.dungeon or ""),
                        tostring(cr.zone or ""),
                        tostring(cr.note or ""),
                        tierTag,
                    }, " "))
                    passSearch = (string.find(hay, needle, 1, true) ~= nil)
                end

                if passTier and passProf and passStatus and passSearch then
                    rowUsed = rowUsed + 1
                    local row = f.rows[rowUsed]
                    if not row then
                        row = CreateFrame("Button", nil, child)
                        row:SetSize(800, 28)
                        local bg = row:CreateTexture(nil, "BACKGROUND")
                        bg:SetAllPoints(row)
                        row.bg = bg
                        local sep = row:CreateTexture(nil, "BORDER")
                        sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
                        sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
                        sep:SetHeight(1)
                        if sep.SetColorTexture then sep:SetColorTexture(0.28, 0.44, 0.72, 0.22) end
                        row.sep = sep
                        local hl = row:CreateTexture(nil, "HIGHLIGHT")
                        hl:SetAllPoints(row)
                        if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.45, 0.85, 0.25) end

                        local rName = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        rName:SetPoint("LEFT", row, "LEFT", 6, 0)
                        rName:SetSize(222, 22)
                        rName:SetJustifyH("LEFT")
                        rName:SetJustifyV("MIDDLE")
                        if rName.SetWordWrap then rName:SetWordWrap(false) end
                        SafeSetMaxLines(rName, 1)
                        row.rName = rName

                        local rProf = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        rProf:SetPoint("LEFT", row, "LEFT", 232, 0)
                        rProf:SetSize(88, 22)
                        rProf:SetJustifyH("LEFT")
                        rProf:SetJustifyV("MIDDLE")
                        if rProf.SetWordWrap then rProf:SetWordWrap(false) end
                        SafeSetMaxLines(rProf, 1)
                        row.rProf = rProf

                        local rSrc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        rSrc:SetPoint("LEFT", row, "LEFT", 324, 0)
                        rSrc:SetSize(216, 22)
                        rSrc:SetJustifyH("LEFT")
                        rSrc:SetJustifyV("MIDDLE")
                        if rSrc.SetWordWrap then rSrc:SetWordWrap(false) end
                        SafeSetMaxLines(rSrc, 1)
                        row.rSrc = rSrc

                        local rZone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        rZone:SetPoint("LEFT", row, "LEFT", 544, 0)
                        rZone:SetSize(132, 22)
                        rZone:SetJustifyH("LEFT")
                        rZone:SetJustifyV("MIDDLE")
                        if rZone.SetWordWrap then rZone:SetWordWrap(false) end
                        SafeSetMaxLines(rZone, 1)
                        row.rZone = rZone

                        local rStat = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        rStat:SetPoint("LEFT", row, "LEFT", 680, 0)
                        rStat:SetSize(64, 22)
                        rStat:SetJustifyH("RIGHT")
                        rStat:SetJustifyV("MIDDLE")
                        if rStat.SetWordWrap then rStat:SetWordWrap(false) end
                        SafeSetMaxLines(rStat, 1)
                        row.rStat = rStat

                        local pinBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
                        pinBtn:SetSize(44, 20)
                        pinBtn:SetPoint("LEFT", row, "LEFT", 750, 0)
                        FitBtnText(pinBtn, "Pin", 4)
                        pinBtn:SetScript("OnClick", function(self)
                            PinCampFeatureLocation(self._campRec)
                        end)
                        row.pinBtn = pinBtn

                        row:SetScript("OnClick", function(self)
                            PinCampFeatureLocation(self._campRec)
                        end)
                        row:SetScript("OnEnter", function(self)
                            local item = self._campRec
                            if not GameTooltip or type(item) ~= "table" then return end
                            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                            GameTooltip:ClearLines()
                            local tierTitle = (item.tier == 1 and "Tier 1 Trainer / Starter")
                                or (item.tier == 2 and "Tier 2 Dungeon Blueprint (BoE)")
                                or "Tier 3 Endgame Workstation Blueprint (BoE)"
                            GameTooltip:AddLine("|cffffd100" .. tostring(item.name or "Camp Feature") .. "|r")
                            GameTooltip:AddLine(string.format("%s  |  Requires %s (%d)", tierTitle, tostring(item.prof or "?"), tonumber(item.reqSkill) or 1), 0.35, 0.85, 1.0)
                            GameTooltip:AddLine("Source: |cffffffff" .. tostring(item.npc or "Trainer") .. "|r", 0.9, 0.9, 0.9, true)
                            if item.dungeon then
                                GameTooltip:AddLine("Dungeon: |cffa335ee" .. tostring(item.dungeon) .. "|r", 0.88, 0.78, 1.0)
                            end
                            if tonumber(item.x) and tonumber(item.y) then
                                GameTooltip:AddLine(string.format("Location: |cff00ff00%s (%.1f, %.1f)|r", tostring(item.zone or "Azeroth"), tonumber(item.x), tonumber(item.y)), 0.85, 0.95, 0.85)
                            else
                                GameTooltip:AddLine("Location: |cffaaaaaa" .. tostring(item.zone or "Major Cities") .. " (no fixed pin coords)|r", 0.8, 0.8, 0.8)
                            end
                            if type(item.note) == "string" and item.note ~= "" then
                                GameTooltip:AddLine("Effect / Note: " .. item.note, 0.95, 0.90, 0.70, true)
                            end
                            local details = self._rosterDetail or {}
                            if #details > 0 then
                                GameTooltip:AddLine(" ")
                                GameTooltip:AddLine("Character Status (" .. tostring(item.prof or "") .. "):", 1.0, 0.82, 0.1)
                                for _, rd in ipairs(details) do
                                    local tag
                                    if rd.state == "known" then
                                        tag = "|cff00ff00[Learned]|r"
                                    elseif rd.loc then
                                        tag = "|cff33dddd[Owned: " .. tostring(rd.loc) .. "]|r"
                                    else
                                        tag = "|cffffd100[Missing]|r"
                                    end
                                    GameTooltip:AddLine(string.format("  %s %s (Skill %d)", tag, tostring(rd.name), tonumber(rd.skill) or 0), 0.92, 0.92, 0.92)
                                end
                            else
                                GameTooltip:AddLine(" ")
                                GameTooltip:AddLine("No character in scope currently has " .. tostring(item.prof or "this profession") .. ".", 0.7, 0.7, 0.7)
                            end
                            if tonumber(item.x) and tonumber(item.y) then
                                GameTooltip:AddLine(" ")
                                GameTooltip:AddLine("Click row or [Pin] for Map Pin / TomTom waypoint.", 0.25, 0.95, 0.45)
                            end
                            GameTooltip:Show()
                        end)
                        row:SetScript("OnLeave", function()
                            if GameTooltip then GameTooltip:Hide() end
                        end)
                        f.rows[rowUsed] = row
                    end

                    row._campRec = cr
                    row._rosterDetail = rosterDetail
                    row.pinBtn._campRec = cr
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                    row:Show()
                    curY = curY + 29

                    local stripe = (rowUsed % 2 == 0) and 0.10 or 0.05
                    if row.bg.SetColorTexture then row.bg:SetColorTexture(0.06, 0.14, 0.28, stripe + 0.45) end

                    local tierColor = (tNum == 1 and "|cff66ccff[T1]|r") or (tNum == 2 and "|cff44dd88[T2]|r") or "|cffa335ee[T3]|r"
                    row.rName:SetText(string.format("%s %s |cffaaaaaa(%d)|r", tierColor, tostring(cr.name), tonumber(cr.reqSkill) or 1))
                    row.rProf:SetText("|cffffffff" .. tostring(cProf) .. "|r")
                    row.rSrc:SetText("|cffddddff" .. tostring(cr.npc or cr.dungeon or "Trainer") .. "|r")

                    local hasCoords = (tonumber(cr.x) ~= nil and tonumber(cr.y) ~= nil)
                    if hasCoords then
                        row.rZone:SetText(string.format("|cff88ee99%s (%.1f, %.1f)|r", tostring(cr.zone or ""), tonumber(cr.x), tonumber(cr.y)))
                        row.pinBtn:Show()
                    else
                        row.rZone:SetText("|cffaaaaaa" .. tostring(cr.zone or "Major Cities") .. "|r")
                        row.pinBtn:Hide()
                    end

                    if isAllRoster then
                        if eligChars == 0 then
                            row.rStat:SetText("|cff777777No Prof|r")
                        elseif knownChars == eligChars then
                            row.rStat:SetText(string.format("|cff00ff00%d/%d|r", knownChars, eligChars))
                        elseif ownedChars > 0 then
                            row.rStat:SetText(string.format("|cff33dddd%d/%d+|r", knownChars, eligChars))
                        else
                            row.rStat:SetText(string.format("|cffffd100%d/%d|r", knownChars, eligChars))
                        end
                    else
                        if not singleHasProf then
                            row.rStat:SetText("|cff777777No Prof|r")
                        elseif singleState == "known" then
                            row.rStat:SetText("|cff00ff00Learned|r")
                        elseif singleLoc then
                            row.rStat:SetText("|cff33ddddOwned|r")
                        else
                            row.rStat:SetText("|cffffd100Missing|r")
                        end
                    end
                end
            end
        end
    end

    for i = rowUsed + 1, #f.rows do
        if f.rows[i] then f.rows[i]:Hide() end
    end

    child:SetHeight(math.max(340, curY + 8))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    f.subtitle:SetText(string.format(
        "Scope: |cffffd100%s|r  |  T1 Trainer: %d  |  T2 Dungeon: %d  |  T3 Endgame: %d  |  |cff00ff00%d Learned|r / %d Applicable",
        tostring(selCharName), t1Cnt, t2Cnt, t3Cnt, totalLearned, totalApplicable))
    f.footTxt:SetText(string.format("Showing %d blueprint(s)  |  |cff00ff00%d Learned|r  |  |cffffd100%d Missing|r",
        rowUsed, totalLearned, totalMissing))
end
