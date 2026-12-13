local addonName, NS = ...

-- Zero-conflict ForeverWaves standalone bridge guard
if (addonName == "WOWEngine" or addonName == "WOWEngine_Waves") and type(_G.WOWEngineModules) == "table" then
    local fwMod = _G.WOWEngineModules["ForeverWaves"]
    if type(fwMod) == "table" and fwMod.loaded and type(fwMod.api) == "table" and fwMod.api.WavePlanner then
        NS.WavePlanner = fwMod.api.WavePlanner
        NS.ForeverWaves = fwMod.api
        if type(fwMod.attachWOWEngine) == "function" then
            pcall(fwMod.attachWOWEngine, NS)
        end
        return
    end
end

NS.WavePlanner = {}
local WP = NS.WavePlanner
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

-- ============================================================
-- WOWENGINE WAVE PLANNER 2.0 ENGINE (FU-090 — WoW: Forever 1.60.1)
-- Deterministic Constraint Optimizer + 18-Char IllusoryBias Parity
-- + 5 Macro Waves x 17 Atomic Phases + Bottom-Up Group Roll-Up
-- + Simplified 3-Step In-Game Plan Builder Wizard (/he waveplan)
-- ============================================================

WP.SCHEMA_REV = 2
WP.wizardFrame = nil
WP.wizardStep = 1
WP.draftConfig = nil
WP.draftSlots = nil
WP.draftGroups = nil

-- Verified WoW: Forever 1.60.1 quest-locked crafting Sub-Spec spellIDs
-- (Alchemy, Tailoring & Enchanting have zero hard-locked sub-specs in 1.60.1)
WP.SUBSPEC_SPELLS = {
    ["Armorsmith"]     = { spellID = 9788,  prof = "Blacksmithing",  short = "Armorsmith" },
    ["Weaponsmith"]    = { spellID = 9787,  prof = "Blacksmithing",  short = "Weaponsmith" },
    ["Gnomish Eng"]    = { spellID = 20219, prof = "Engineering",    short = "Gnomish Eng" },
    ["Goblin Eng"]     = { spellID = 20222, prof = "Engineering",    short = "Goblin Eng" },
    ["Elemental LW"]   = { spellID = 10658, prof = "Leatherworking", short = "Elemental LW" },
    ["Tribal LW"]      = { spellID = 10660, prof = "Leatherworking", short = "Tribal LW" },
    ["Dragonscale LW"] = { spellID = 10656, prof = "Leatherworking", short = "Dragonscale LW" },
}

WP.CAPITAL_BIND_KEYWORDS = {
    "orgrimmar", "thunder bluff", "undercity", "stormwind", "ironforge", "darnassus",
    "valley of strength", "valley of honor", "valley of spirits", "the drag", "cleft of shadow",
    "trade quarter", "apothecarium", "magic quarter", "rogues' quarter", "war quarter",
    "trade district", "dwarven district", "mage quarter", "cathedral square", "old town",
    "the commons", "great forge", "mystic ward", "tinker town", "craftsmen's terrace",
    "warrior's terrace", "cenarion enclave", "temple gardens",
}

-- Supply-Chain Group Metadata (Groups 1..5)
WP.GROUP_ROLES = {
    [1] = { id = "G1", name = "G1 — The Fuel",    short = "G1 Fuel",    role = "Gatherers, Bags, Wands, Elixirs, Smelting" },
    [2] = { id = "G2", name = "G2 — The Anvil",   short = "G2 Anvil",   role = "Plate Tanks, Forge, Weapons, Goblin/Gnomish Eng" },
    [3] = { id = "G3", name = "G3 — The Loom",    short = "G3 Loom",    role = "Leather Sub-Specs, Relics, Mid-Tier Gather" },
    [4] = { id = "G4", name = "G4 — The Foundry", short = "G4 Foundry", role = "CD Empire, Transmutes, Arcane DE, High-Zone Farm" },
    [5] = { id = "G5", name = "G5 — The Sanctum", short = "G5 Sanctum", role = "Twin Priests — Final Mooncloth & High-End Gather" },
}

-- ============================================================
-- GOLDEN ACCEPTANCE MASTER ROSTER (EXACT 18 HORDE + 18 ALLIANCE)
-- Matches WAVE_PLANNER_2_0_BLUEPRINT.md Section 3 verbatim!
-- ============================================================
WP.CANONICAL_18 = {
    -- G1 — The Fuel (4)
    {
        slot = 1, defaultGroup = 1, class = "HUNTER",
        hordeRace = "Troll",        hordeName = "Hunskindrg",
        allianceRace = "Night Elf", allianceName = "Ahunskindrg",
        specPrimary = "BM (31/20/0)", specSecondary = "Survival",
        p1 = "Skinning", p2 = "Leatherworking", subSpec = "Dragonscale LW", hardSubSpec = true,
        p2Label = "Dragonscale LW", nameTokens = { "hntrskinlw", "hunskindrg", "huntskin" },
    },
    {
        slot = 2, defaultGroup = 1, class = "DRUID",
        hordeRace = "Tauren",       hordeName = "Druherbalch",
        allianceRace = "Night Elf", allianceName = "Adruherbalc",
        specPrimary = "Feral (14/32/5)", specSecondary = "Restoration",
        p1 = "Herbalism", p2 = "Alchemy", subSpec = "Elixir/Flask Alch", hardSubSpec = false,
        p2Label = "Elixir/Flask Alchemy", nameTokens = { "druidherbalc", "druherbalch", "druherb" },
    },
    {
        slot = 3, defaultGroup = 1, class = "MAGE",
        hordeRace = "Orc",          hordeName = "Magtailench",
        allianceRace = "Gnome",     allianceName = "Amagtailenc",
        specPrimary = "Frost AoE (10/0/41)", specSecondary = "Arcane",
        p1 = "Tailoring", p2 = "Enchanting", subSpec = "Salvage/Gear Ench", hardSubSpec = false,
        p2Label = "Salvage/Gear Enchanting", nameTokens = { "magetailoren", "magtailench", "magetail" },
    },
    {
        slot = 4, defaultGroup = 1, class = "WARLOCK",
        hordeRace = "Undead",       hordeName = "Lockherbmine",
        allianceRace = "Human",     allianceName = "Alckherbmin",
        specPrimary = "Affliction (30/21/0)", specSecondary = "Demonology",
        p1 = "Herbalism", p2 = "Mining", subSpec = "Smelting", hardSubSpec = false,
        p2Label = "Mining (Smelting)", nameTokens = { "lockherbmine", "lckherbmin" },
    },
    -- G2 — The Anvil (4)
    {
        slot = 5, defaultGroup = 2, class = "WARRIOR",
        hordeRace = "Orc",          hordeName = "Warminewpn",
        allianceRace = "Human",     allianceName = "Awarminewpn",
        specPrimary = "Arms (31/20/0)", specSecondary = "Fury",
        p1 = "Mining", p2 = "Blacksmithing", subSpec = "Weaponsmith", hardSubSpec = true,
        p2Label = "Weaponsmith BS", nameTokens = { "warmineweap", "warminewpn", "warweap" },
    },
    {
        slot = 6, defaultGroup = 2, class = "WARRIOR",
        hordeRace = "Tauren",       hordeName = "Warminearm",
        allianceRace = "Dwarf",     allianceName = "Awarminearm",
        specPrimary = "Prot (11/5/35)", specSecondary = "Fury-Prot",
        p1 = "Mining", p2 = "Blacksmithing", subSpec = "Armorsmith", hardSubSpec = true,
        p2Label = "Armorsmith BS", nameTokens = { "warminarmor", "warminearm", "wararm" },
    },
    {
        slot = 7, defaultGroup = 2, class = "PALADIN",
        hordeRace = "Undead",       hordeName = "Palminegob",
        allianceRace = "Dwarf",     allianceName = "Apalminegob",
        specPrimary = "Prot AoE (11/31/9)", specSecondary = "Holy",
        p1 = "Mining", p2 = "Engineering", subSpec = "Goblin Eng", hardSubSpec = true,
        p2Label = "Goblin Engineering", nameTokens = { "palmingobeng", "palminegob", "palgob" },
    },
    {
        slot = 8, defaultGroup = 2, class = "PALADIN",
        hordeRace = "Undead",       hordeName = "Palminegnm",
        allianceRace = "Human",     allianceName = "Apalminegnm",
        specPrimary = "Retribution (11/5/35)", specSecondary = "Holy Shock",
        p1 = "Mining", p2 = "Engineering", subSpec = "Gnomish Eng", hardSubSpec = true,
        p2Label = "Gnomish Engineering", nameTokens = { "palmingnoeng", "palminegnm", "palgno" },
    },
    -- G3 — The Loom (4)
    {
        slot = 9, defaultGroup = 3, class = "ROGUE",
        hordeRace = "Skyborne [W]",    hordeName = "Rogskintrb",
        allianceRace = "Skyborne [H]", allianceName = "Arogskintrb",
        specPrimary = "Combat (19/32/0)", specSecondary = "Assassination",
        p1 = "Skinning", p2 = "Leatherworking", subSpec = "Tribal LW", hardSubSpec = true,
        p2Label = "Tribal LW", nameTokens = { "rogskinlwtri", "rogskintrb", "rogtri" },
    },
    {
        slot = 10, defaultGroup = 3, class = "ROGUE",
        hordeRace = "Undead",       hordeName = "Rogskinelm",
        allianceRace = "Gnome",     allianceName = "Arogskinelm",
        specPrimary = "Subtlety Hemo (21/3/27)", specSecondary = "Daggers",
        p1 = "Skinning", p2 = "Leatherworking", subSpec = "Elemental LW", hardSubSpec = true,
        p2Label = "Elemental LW", nameTokens = { "rogskinelelw", "rogskinelm", "rogele" },
    },
    {
        slot = 11, defaultGroup = 3, class = "SHAMAN",
        hordeRace = "Skyborne [W]", hordeName = "Shmtailench",
        allianceRace = "Dwarf",     allianceName = "Ashmtailenc",
        specPrimary = "Elemental (30/0/21)", specSecondary = "Restoration",
        p1 = "Tailoring", p2 = "Enchanting", subSpec = "Relic/Wand Ench", hardSubSpec = false,
        p2Label = "Relic/Wand Enchanting", nameTokens = { "shatailench", "shmtailench" },
    },
    {
        slot = 12, defaultGroup = 3, class = "SHAMAN",
        hordeRace = "Troll",        hordeName = "Shmherbmine",
        allianceRace = "Dwarf",     allianceName = "Ashmherbmin",
        specPrimary = "Enhancement (16/35/0)", specSecondary = "Shield Tank",
        p1 = "Herbalism", p2 = "Mining", subSpec = "Gatherer", hardSubSpec = false,
        p2Label = "Mining", nameTokens = { "shaherbmine", "shmherbmine" },
    },
    -- G4 — The Foundry (4)
    {
        slot = 13, defaultGroup = 4, class = "HUNTER",
        hordeRace = "Tauren",       hordeName = "Hunherbalch",
        allianceRace = "Human",     allianceName = "Ahunherbalc",
        specPrimary = "Marksmanship (20/31/0)", specSecondary = "Survival",
        p1 = "Herbalism", p2 = "Alchemy", subSpec = "Potion/Transmute Alch", hardSubSpec = false,
        p2Label = "Potion/Transmute Alch", nameTokens = { "hunherbalch", "hunherb" },
    },
    {
        slot = 14, defaultGroup = 4, class = "DRUID",
        hordeRace = "Skyborne [W]",    hordeName = "Drutailench",
        allianceRace = "Skyborne [H]", allianceName = "Adrutailenc",
        specPrimary = "Balance (31/0/20)", specSecondary = "Restoration",
        p1 = "Tailoring", p2 = "Enchanting", subSpec = "Arcane Forge DE", hardSubSpec = false,
        p2Label = "Arcane Forge DE", nameTokens = { "druitailench", "drutailench" },
    },
    {
        slot = 15, defaultGroup = 4, class = "MAGE",
        hordeRace = "Undead",          hordeName = "Magtailskin",
        allianceRace = "Skyborne [H]", allianceName = "Amagtailskn",
        specPrimary = "Fire Ignite (11/40/0)", specSecondary = "Shatter",
        p1 = "Tailoring", p2 = "Skinning", subSpec = "Fire/Frost Cloth", hardSubSpec = false,
        p2Label = "Skinning", nameTokens = { "magtailskin", "magskin" },
    },
    {
        slot = 16, defaultGroup = 4, class = "WARLOCK",
        hordeRace = "Troll",        hordeName = "Lockskinherb",
        allianceRace = "Gnome",     allianceName = "Alckskinhrb",
        specPrimary = "Destruction (7/14/30)", specSecondary = "SM-Ruin",
        p1 = "Skinning", p2 = "Herbalism", subSpec = "High-Zone Farm", hardSubSpec = false,
        p2Label = "Herbalism", nameTokens = { "warskinherb", "lockskinherb", "lckskinhrb" },
    },
    -- G5 — The Sanctum (2 Twin Priests)
    {
        slot = 17, defaultGroup = 5, class = "PRIEST",
        hordeRace = "Troll",        hordeName = "Pritailmine",
        allianceRace = "Gnome",     allianceName = "Apritailmin",
        specPrimary = "Shadow Weaving", specSecondary = "Disc PI",
        p1 = "Tailoring", p2 = "Mining", subSpec = "Mooncloth / Shadow", hardSubSpec = false,
        p2Label = "Mining", nameTokens = { "priskimine", "pritailmine", "primine" },
    },
    {
        slot = 18, defaultGroup = 5, class = "PRIEST",
        hordeRace = "Undead",       hordeName = "Pritailherb",
        allianceRace = "Dwarf",     allianceName = "Apritailhrb",
        specPrimary = "Holy Spiritual", specSecondary = "Deep Holy",
        p1 = "Tailoring", p2 = "Herbalism", subSpec = "Mooncloth / Holy", hardSubSpec = false,
        p2Label = "Herbalism", nameTokens = { "pritailherb", "priherb" },
    },
}

-- 5 Built-In Plan Variants
WP.PRESETS = {
    {
        id = "illusorybias_18",
        label = "IllusoryBias 18-Char Empire",
        shortLabel = "18-Char Empire",
        desc = "Exact 1-to-1 match of all 18 Horde/Alliance alts (G1 Fuel, G2 Anvil, G3 Loom, G4 Foundry, G5 Sanctum): all 9 classes, 5 Forever races, 27 specs (zero respec), and all 7 crafting sub-specs.",
        toggles = { allClasses = true, allRaces = true, everySpec = true, everyProfSubSpec = true },
        groupSize = 4,
    },
    {
        id = "fast_fuel_4",
        label = "Fast 4-Char Economy (Fuel)",
        shortLabel = "4-Char Fuel",
        desc = "Reproduces G1 Slots 1-4 (Skin/LW, Herb/Alch, Tail/Ench, Herb/Mine) for instant 4-character self-sufficiency.",
        toggles = { allClasses = false, allRaces = false, everySpec = false, everyProfSubSpec = false },
        groupSize = 4,
    },
    {
        id = "prof_subspec_8",
        label = "Profession & Sub-Spec Core (8)",
        shortLabel = "8-Char Profs",
        desc = "G1(4) + G2(4): Covers all 9 primary professions plus BS Armorsmith/Weaponsmith, Goblin/Gnomish Eng & Dragonscale LW in 2 Groups.",
        toggles = { allClasses = false, allRaces = true, everySpec = false, everyProfSubSpec = true },
        groupSize = 4,
    },
    {
        id = "all_classes_9",
        label = "All-9-Classes Legacy Core (9)",
        shortLabel = "9-Char Legacy",
        desc = "Unlocks all 27 Class Legacy Points (Lv25/45/60) & all 9 base professions with minimum alts (1/class via Dual Spec).",
        toggles = { allClasses = true, allRaces = true, everySpec = false, everyProfSubSpec = false },
        groupSize = 4,
    },
    {
        id = "custom",
        label = "Custom Dynamic Mix",
        shortLabel = "Custom Mix",
        desc = "Flip any combination of the 4 toggles below or match only your existing alts into Groups of 2-5.",
        toggles = nil,
        groupSize = 4,
    },
}

-- ============================================================
-- 5 MACRO WAVES x 17 ATOMIC PHASES (P1.1 - P5.3)
-- ============================================================
WP.WAVES = {
    { wave = 1, id = "W1", name = "Wave 1 — Starter & Foundation",     short = "W1 (Lv1-15)",  minLv = 1,  gateLv = 15, profGate = 75 },
    { wave = 2, id = "W2", name = "Wave 2 — Journeyman & Legacy I",    short = "W2 (Lv15-25)", minLv = 15, gateLv = 25, profGate = 150 },
    { wave = 3, id = "W3", name = "Wave 3 — Artisan Rush & Mount",     short = "W3 (Lv25-40)", minLv = 25, gateLv = 40, profGate = 225 },
    { wave = 4, id = "W4", name = "Wave 4 — Experienced Legacy II",    short = "W4 (Lv40-50)", minLv = 40, gateLv = 50, profGate = 275 },
    { wave = 5, id = "W5", name = "Wave 5 — Endgame Cap & Raid Ready", short = "W5 (Lv50-60)", minLv = 50, gateLv = 60, profGate = 300 },
}

WP.PHASES = {
    -- Wave 1 (Lv 1 -> 15, Prof 0 -> 75)
    { id = "P1.1", wave = 1, order = 1,  short = "Lv5",         reqLv = 5,  profReq = 0,   auto = "level",      label = "Clear Starting Zone & Reach Lv 5" },
    { id = "P1.2", wave = 1, order = 2,  short = "Capital",     reqLv = 5,  profReq = 0,   auto = "capital",    label = "Travel to Capital City & Bind Hearth (Rested XP)" },
    { id = "P1.3", wave = 1, order = 3,  short = "2 Profs",     reqLv = 5,  profReq = 1,   auto = "targetProfs",label = "Learn 2 Targeted Primary Professions (1/75)" },
    { id = "P1.4", wave = 1, order = 4,  short = "2nd Profs",   reqLv = 5,  profReq = 0,   auto = "secProfs",   label = "Learn All 3 Secondary Profs (FA, Cook, Fish + Mage Comp)" },
    { id = "P1.5", wave = 1, order = 5,  short = "Lv10 Spec",   reqLv = 10, profReq = 0,   auto = "lv10",       label = "Reach Lv 10, Complete Class Quest & Lock Spec" },
    { id = "P1.6", wave = 1, order = 6,  short = "Lv15/75",     reqLv = 15, profReq = 75,  auto = "lvProf",     label = "Raise Primary & Secondary Profs to 75/75 & Reach Lv 15" },
    -- Wave 2 (Lv 15 -> 25, Prof 75 -> 150)
    { id = "P2.1", wave = 2, order = 7,  short = "Sleep Bag",   reqLv = 15, profReq = 0,   auto = "sleepBag",   label = "Complete Cozy Sleeping Bag (211527) Chain (Lv 14+) & Hub FPs" },
    { id = "P2.2", wave = 2, order = 8,  short = "Lv20/125",    reqLv = 20, profReq = 125, auto = "lvProf",     label = "Reach Lv 20, Train Journeyman (125/150) & Bag Check" },
    { id = "P2.3", wave = 2, order = 9,  short = "Nov Spelunk", reqLv = 22, profReq = 0,   auto = "manual",     label = "Clear Novice Spelunker Dungeons (RFC/WC/DM/SFK/RoL)" },
    { id = "P2.4", wave = 2, order = 10, short = "Lv25/150",    reqLv = 25, profReq = 150, auto = "lvProf",     label = "Hit Lv 25 Wave Gate (+1 Class Legacy Pt) & Crafting 150/150" },
    -- Wave 3 (Lv 25 -> 40, Prof 150 -> 225+)
    { id = "P3.1", wave = 3, order = 11, short = "Lv30/200",    reqLv = 30, profReq = 200, auto = "lvProf",     label = "Reach Lv 30, Train Expert (225 cap) & Mid Class Quests" },
    { id = "P3.2", wave = 3, order = 12, short = "Lv35 Art",    reqLv = 35, profReq = 225, auto = "lvProf",     label = "Hit Lv 35 Artisan Rush -> Train Artisan (300 cap) & Daily CDs" },
    { id = "P3.3", wave = 3, order = 13, short = "Lv40 Sub",    reqLv = 40, profReq = 225, auto = "mountSub",   label = "Reach Lv 40 -> Mount, Dual Spec (50g) & Sub-Spec Quest (BS/Eng/LW)" },
    -- Wave 4 (Lv 40 -> 50, Prof 225 -> 275)
    { id = "P4.1", wave = 4, order = 14, short = "Lv45/225",    reqLv = 45, profReq = 225, auto = "lvProf",     label = "Hit Lv 45 Wave Gate (+1 Class Legacy Pt) & Crafting 225+" },
    { id = "P4.2", wave = 4, order = 15, short = "Exp Spelunk", reqLv = 45, profReq = 0,   auto = "manual",     label = "Clear Experienced Spelunker Dungeons (Lv26-45)" },
    { id = "P4.3", wave = 4, order = 16, short = "Lv50/275",    reqLv = 50, profReq = 275, auto = "lvProf",     label = "Reach Lv 50, Lv 50 Class Quest & Profs 275" },
    -- Wave 5 (Lv 50 -> 60, Prof 275 -> 300)
    { id = "P5.1", wave = 5, order = 17, short = "Lv60 Cap",    reqLv = 60, profReq = 0,   auto = "level",      label = "Hit Lv 60 Cap (+1 Class Legacy Pt) & Master Spelunker" },
    { id = "P5.2", wave = 5, order = 18, short = "300/300",     reqLv = 60, profReq = 300, auto = "all300",     label = "Max Primary 300/300 (+1 Pt) & Secondary 300/300" },
    { id = "P5.3", wave = 5, order = 19, short = "Raid Ready",  reqLv = 60, profReq = 300, auto = "manual",     label = "Craft Pre-BiS / Crafted T1 (Aisarra 264797) & Raid Attunements" },
}
-- Note: Blueprint specifies 17-19 atomic phases spanning W1(6) + W2(4) + W3(3) + W4(3) + W5(3) = 19 atomic checks across 5 Macro Waves (W1 P1.1-P1.6 .. W5 P5.1-P5.3).

WP.PHASES_BY_WAVE = {}
for _, ph in ipairs(WP.PHASES) do
    WP.PHASES_BY_WAVE[ph.wave] = WP.PHASES_BY_WAVE[ph.wave] or {}
    table.insert(WP.PHASES_BY_WAVE[ph.wave], ph)
end

-- ============================================================
-- LIVE SUB-SPEC & CHARACTER TELEMETRY SCANNER (WoW: Forever 1.60.1)
-- ============================================================
function WP:ScanCurrentPlayerSubSpecs()
    local found = {}
    local isKnownFn = (type(IsSpellKnown) == "function" and IsSpellKnown)
        or (C_SpellBook and type(C_SpellBook.IsSpellKnown) == "function" and C_SpellBook.IsSpellKnown)
        or nil
    if isKnownFn then
        for specKey, meta in pairs(WP.SUBSPEC_SPELLS) do
            local ok, known = pcall(isKnownFn, meta.spellID)
            if ok and known == true then
                found[specKey] = true
            end
        end
    end
    return found
end

function WP:IsCapitalBindLocation(bindLoc)
    if type(bindLoc) ~= "string" or bindLoc == "" then return false end
    local low = string.lower(bindLoc)
    for _, kw in ipairs(WP.CAPITAL_BIND_KEYWORDS) do
        if string.find(low, kw, 1, true) then
            return true
        end
    end
    return false
end

local function GetProfSkillCaseInsensitive(profTbl, targetProf)
    if type(profTbl) ~= "table" or type(targetProf) ~= "string" or targetProf == "" then
        return 0, false
    end
    if profTbl[targetProf] ~= nil then
        return tonumber(profTbl[targetProf]) or 0, true
    end
    local low = string.lower(targetProf)
    for k, v in pairs(profTbl) do
        if type(k) == "string" and string.lower(k) == low then
            return tonumber(v) or 0, true
        end
    end
    return 0, false
end

local function NormalizeFaction(f)
    local low = string.lower(tostring(f or ""))
    if low == "alliance" then return "Alliance" end
    return "Horde"
end

-- ============================================================
-- DETERMINISTIC CONSTRAINT OPTIMIZER ENGINE
-- ============================================================
function WP:BuildSlotFromCanonical(cSlot, faction, groupNum)
    local fac = NormalizeFaction(faction)
    local race = (fac == "Alliance") and cSlot.allianceRace or cSlot.hordeRace
    local suggestedName = (fac == "Alliance") and cSlot.allianceName or cSlot.hordeName
    return {
        slot = cSlot.slot,
        group = groupNum or cSlot.defaultGroup or 1,
        faction = fac,
        class = cSlot.class,
        race = race,
        suggestedName = suggestedName,
        matchedChar = nil,
        specPrimary = cSlot.specPrimary,
        specSecondary = cSlot.specSecondary,
        p1 = cSlot.p1,
        p2 = cSlot.p2,
        subSpec = cSlot.subSpec,
        hardSubSpec = cSlot.hardSubSpec == true,
        p2Label = cSlot.p2Label or cSlot.p2,
        nameTokens = cSlot.nameTokens,
    }
end

function WP:GenerateRosterPlan(opts)
    opts = type(opts) == "table" and opts or {}
    local _, activeFaction = (NS and NS.GetContextKeys) and NS:GetContextKeys() or "UnknownRealm", "Horde"
    local fac = NormalizeFaction(opts.faction or activeFaction)
    local presetId = opts.presetId or "illusorybias_18"
    local groupSize = math.max(2, math.min(5, math.floor(tonumber(opts.groupSize) or 4)))
    local allClasses = (opts.allClasses ~= false)
    local allRaces = (opts.allRaces ~= false)
    local everySpec = (opts.everySpec ~= false)
    local everyProfSubSpec = (opts.everyProfSubSpec ~= false)

    -- Apply preset toggle overrides if a named preset is chosen
    if presetId == "illusorybias_18" then
        allClasses, allRaces, everySpec, everyProfSubSpec = true, true, true, true
    elseif presetId == "fast_fuel_4" then
        allClasses, allRaces, everySpec, everyProfSubSpec = false, false, false, false
    elseif presetId == "prof_subspec_8" then
        allClasses, allRaces, everySpec, everyProfSubSpec = false, true, false, true
    elseif presetId == "all_classes_9" then
        allClasses, allRaces, everySpec, everyProfSubSpec = true, true, false, false
    end

    local selectedIndices = {}
    if allClasses and allRaces and everySpec and everyProfSubSpec then
        -- Golden Acceptance Test: exact 1-to-1 match of Slots 1..18 verbatim!
        for i = 1, 18 do table.insert(selectedIndices, i) end
    elseif presetId == "fast_fuel_4" or (not allClasses and not everySpec and not everyProfSubSpec) then
        -- Fast 4-Char Economy Squad (G1 Slots 1..4)
        selectedIndices = { 1, 2, 3, 4 }
    elseif presetId == "prof_subspec_8" or (not allClasses and everyProfSubSpec and not everySpec) then
        -- 8-Char Profession & Sub-Spec Core (G1 Slots 1..4 + G2 Slots 5..8)
        selectedIndices = { 1, 2, 3, 4, 5, 6, 7, 8 }
    elseif presetId == "all_classes_9" or (allClasses and not everySpec and not everyProfSubSpec) then
        -- 9-Char All-9-Classes Legacy Core (1 per class covering all 9 classes + all 9 base profs)
        -- Slots: 1(Hunter), 2(Druid), 3(Mage), 4(Warlock), 5(Warrior), 7(Paladin), 9(Rogue), 11(Shaman), 17(Priest)
        selectedIndices = { 1, 2, 3, 4, 5, 7, 9, 11, 17 }
    elseif allClasses and everyProfSubSpec and not everySpec then
        -- All 9 classes + all 7 hard sub-specs (11 chars: G1 1-4, G2 5-8, G3 9-11, G5 17)
        selectedIndices = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 17 }
    elseif everySpec then
        -- Every Spec (Zero Respec) requires 2 chars per class = 18 canonical slots
        for i = 1, 18 do table.insert(selectedIndices, i) end
    else
        -- Balanced fallback matching enabled constraints
        selectedIndices = { 1, 2, 3, 4, 5, 6, 7, 8 }
    end

    local slots = {}
    for outIdx, cIdx in ipairs(selectedIndices) do
        local cSlot = WP.CANONICAL_18[cIdx]
        if cSlot then
            local gNum
            if #selectedIndices == 18 and groupSize == 4 then
                gNum = cSlot.defaultGroup
            else
                gNum = math.ceil(outIdx / groupSize)
            end
            local built = WP:BuildSlotFromCanonical(cSlot, fac, gNum)
            built.orderIdx = outIdx
            table.insert(slots, built)
        end
    end

    -- Build group descriptors
    local maxGroup = 1
    for _, s in ipairs(slots) do
        if s.group > maxGroup then maxGroup = s.group end
    end
    local groups = {}
    for g = 1, maxGroup do
        local meta = WP.GROUP_ROLES[g] or {
            id = "G" .. tostring(g),
            name = "G" .. tostring(g) .. " — Squad " .. tostring(g),
            short = "G" .. tostring(g),
            role = "Wave Progression Group",
        }
        groups[g] = {
            index = g,
            id = meta.id,
            name = meta.name,
            short = meta.short,
            role = meta.role,
            expanded = (g == 1),
        }
    end

    return slots, groups
end

-- ============================================================
-- FUZZY AUTO-MATCHER: BINDS SLOTS 1:1 TO LIVE OWN ALTS
-- ============================================================
local function HasBothProfs(profTbl, p1, p2)
    if type(profTbl) ~= "table" then return 0 end
    local _, h1 = GetProfSkillCaseInsensitive(profTbl, p1)
    local _, h2 = GetProfSkillCaseInsensitive(profTbl, p2)
    return (h1 and 1 or 0) + (h2 and 1 or 0)
end

function WP:AutoMatchSlotsToRoster(slots, rosterOpt, legacyPlansOpt)
    if type(slots) ~= "table" then return slots end
    local roster = rosterOpt
    if type(roster) ~= "table" and NS and type(NS.GetActiveRoster) == "function" then
        roster = NS:GetActiveRoster()
    end
    roster = type(roster) == "table" and roster or {}

    local legacyPlans = legacyPlansOpt or {}
    if next(legacyPlans) == nil and type(WOWEngineDB) == "table" and type(WOWEngineDB.charPlansByRealm) == "table" then
        local realm, faction = (NS and NS.GetContextKeys) and NS:GetContextKeys() or "UnknownRealm", "Horde"
        local merged = {}
        for _, rk in ipairs({ "", realm }) do
            local t = WOWEngineDB.charPlansByRealm[rk] and WOWEngineDB.charPlansByRealm[rk][faction]
            if type(t) == "table" then
                for ck, pv in pairs(t) do
                    if type(pv) == "table" then merged[string.lower(tostring(ck))] = pv end
                end
            end
        end
        legacyPlans = merged
    end

    -- Collect own eligible characters
    local ownChars = {}
    for exactName, info in pairs(roster) do
        if type(info) == "table" and info.verified then
            local isOwn = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic")
                or (C and type(C.IsCurrentPlayer) == "function" and C.IsCurrentPlayer(exactName))
            if isOwn then
                local cKey = (C and C.CanonicalCharKey and C.CanonicalCharKey(exactName)) or string.lower(exactName)
                table.insert(ownChars, {
                    name = exactName,
                    key = cKey,
                    lowName = string.lower(exactName),
                    class = string.upper(tostring(info.class or "")),
                    level = tonumber(info.level) or 0,
                    professions = info.professions or {},
                    legacyPlan = legacyPlans[cKey],
                })
            end
        end
    end

    -- Score every (slot, char) pair of the same class and greedily assign highest-confidence 1:1 matches
    local pairsScored = {}
    for sIdx, slot in ipairs(slots) do
        local sClass = string.upper(tostring(slot.class or ""))
        local sugLow = string.lower(tostring(slot.suggestedName or ""))
        for _, ch in ipairs(ownChars) do
            if ch.class == sClass then
                local score = 10
                -- 1. Exact suggested name or token substring match (strongest signal)
                if sugLow ~= "" and string.find(ch.lowName, sugLow, 1, true) then
                    score = score + 100
                elseif type(slot.nameTokens) == "table" then
                    for _, tok in ipairs(slot.nameTokens) do
                        if type(tok) == "string" and tok ~= "" and string.find(ch.lowName, tok, 1, true) then
                            score = score + 95
                            break
                        end
                    end
                end
                -- 2. Live learned professions match
                local profHits = HasBothProfs(ch.professions, slot.p1, slot.p2)
                score = score + (profHits * 30)
                -- 3. Legacy charPlansByRealm p1/p2 match
                if type(ch.legacyPlan) == "table" then
                    local lp1 = string.lower(tostring(ch.legacyPlan.p1 or ""))
                    local lp2 = string.lower(tostring(ch.legacyPlan.p2 or ""))
                    local sp1 = string.lower(tostring(slot.p1 or ""))
                    local sp2 = string.lower(tostring(slot.p2 or ""))
                    if (lp1 == sp1 and lp2 == sp2) or (lp1 == sp2 and lp2 == sp1) then
                        score = score + 40
                    elseif lp1 == sp1 or lp2 == sp1 or lp1 == sp2 or lp2 == sp2 then
                        score = score + 15
                    end
                end
                -- 4. Tie-breaker: higher level first for earlier slots
                score = score + math.min(60, ch.level) * 0.1
                table.insert(pairsScored, { sIdx = sIdx, char = ch, score = score })
            end
        end
    end

    table.sort(pairsScored, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.sIdx < b.sIdx
    end)

    local usedSlot = {}
    local usedChar = {}
    for _, p in ipairs(pairsScored) do
        if not usedSlot[p.sIdx] and not usedChar[p.char.key] then
            usedSlot[p.sIdx] = true
            usedChar[p.char.key] = true
            slots[p.sIdx].matchedChar = p.char.name
            slots[p.sIdx].matchedKey = p.char.key
        end
    end

    return slots
end

-- ============================================================
-- ZERO-LOSS SCHEMA REV 2 SAVEDVARIABLES MIGRATOR
-- ============================================================
function WP:MigrateWavePlannerV2(forceReset)
    if not (NS and type(NS.GetWavePlannerDB) == "function") then return nil end
    local db = NS:GetWavePlannerDB()
    if not forceReset and type(db) == "table" and tonumber(db.schemaRev) == WP.SCHEMA_REV and type(db.slots) == "table" and #db.slots > 0 then
        return db
    end

    local realm, faction = NS:GetContextKeys()
    local fac = NormalizeFaction(faction)

    -- 1. Merge legacy charPlansByRealm[""][faction] + [realm][faction] cleanly (zero data loss!)
    local mergedLegacyPlans = {}
    if type(WOWEngineDB) == "table" and type(WOWEngineDB.charPlansByRealm) == "table" then
        for _, rk in ipairs({ "", realm }) do
            local tbl = WOWEngineDB.charPlansByRealm[rk] and WOWEngineDB.charPlansByRealm[rk][faction]
            if type(tbl) == "table" then
                for ck, pv in pairs(tbl) do
                    if type(pv) == "table" then
                        mergedLegacyPlans[string.lower(tostring(ck))] = { p1 = pv.p1, p2 = pv.p2 }
                    end
                end
            end
        end
    end

    -- 2. Read legacy waveByRealm checklist & settings (never deleting legacy tables!)
    local legacyWave = (NS and type(NS.GetWaveState) == "function") and NS:GetWaveState() or {}
    local manualChecks = {}
    if type(legacyWave.completedChecklist) == "table" then
        for ck, map in pairs(legacyWave.completedChecklist) do
            if type(map) == "table" then
                local lowKey = string.lower(tostring(ck))
                manualChecks[lowKey] = manualChecks[lowKey] or {}
                for mid, done in pairs(map) do
                    if done == true then
                        manualChecks[lowKey][mid] = true
                    end
                end
            end
        end
    end

    -- 3. Generate default 18-char IllusoryBias plan & auto-match all existing live alts!
    local defaultCfg = {
        presetId = "illusorybias_18",
        faction = fac,
        allClasses = true,
        allRaces = true,
        everySpec = true,
        everyProfSubSpec = true,
        groupSize = 4,
        scheduleMode = "leapfrog", -- "leapfrog" (Horizontal Rested XP) | "vertical" (Sprint G1 first)
        pinMyGroup = false,
        activeGroupFilter = 0, -- 0 = All Groups, 1..5 = specific group
    }
    local slots, groups = WP:GenerateRosterPlan(defaultCfg)
    WP:AutoMatchSlotsToRoster(slots, nil, mergedLegacyPlans)

    db.schemaRev = WP.SCHEMA_REV
    db.migratedAt = (type(time) == "function" and time()) or 0
    db.planConfig = defaultCfg
    db.slots = slots
    db.groups = groups
    db.manualPhaseChecks = db.manualPhaseChecks or manualChecks
    db.subSpecsByChar = db.subSpecsByChar or {}
    db.legacyPlansSnapshot = mergedLegacyPlans
    db.ganttExpandState = db.ganttExpandState or { [1] = true, [2] = false, [3] = false, [4] = false, [5] = false }
    db.ganttActiveWaveOnly = (db.ganttActiveWaveOnly == true)
    db.locked = true
    return db
end

function WP:GetPlanDB()
    return WP:MigrateWavePlannerV2(false)
end

-- Sync live character sub-specs / telemetry into WavePlanner DB on login & events
function WP:SyncCurrentPlayerTelemetry()
    local db = WP:GetPlanDB()
    if type(db) ~= "table" then return end
    local playerName = C.GetPlayerName and C.GetPlayerName() or nil
    if not playerName then return end
    local cKey = (C.CanonicalCharKey and C.CanonicalCharKey(playerName)) or string.lower(playerName)

    db.subSpecsByChar = db.subSpecsByChar or {}
    local liveSubSpecs = WP:ScanCurrentPlayerSubSpecs()
    if next(liveSubSpecs) ~= nil then
        db.subSpecsByChar[cKey] = liveSubSpecs
    else
        db.subSpecsByChar[cKey] = db.subSpecsByChar[cKey] or {}
    end

    -- Ensure current player is auto-matched if they weren't matched yet
    local alreadyMatched = false
    for _, s in ipairs(db.slots or {}) do
        if s.matchedKey == cKey or (s.matchedChar and C.IsCurrentPlayer(s.matchedChar)) then
            alreadyMatched = true
            break
        end
    end
    if not alreadyMatched and type(db.slots) == "table" then
        WP:AutoMatchSlotsToRoster(db.slots, nil, db.legacyPlansSnapshot)
    end
end

-- ============================================================
-- LIVE AUTO-TRACKING & BOTTOM-UP ROLL-UP EVALUATOR (5 WAVES x 19 PHASES)
-- ============================================================
local function GetCharInfoForSlot(slot, roster)
    if type(slot) ~= "table" then return nil end
    if not slot.matchedChar or slot.matchedChar == "" then return nil end
    if type(roster) ~= "table" then return nil end
    if roster[slot.matchedChar] then return roster[slot.matchedChar], slot.matchedChar end
    local low = string.lower(slot.matchedChar)
    for k, v in pairs(roster) do
        if type(k) == "string" and string.lower(k) == low then
            return v, k
        end
    end
    return nil
end

function WP:IsManualPhaseChecked(charKey, phaseId)
    local db = WP:GetPlanDB()
    if type(db) ~= "table" or type(db.manualPhaseChecks) ~= "table" or not charKey then return false end
    local tbl = db.manualPhaseChecks[string.lower(tostring(charKey))]
    return (type(tbl) == "table" and tbl[phaseId] == true) and true or false
end

function WP:ToggleManualPhaseCheck(charKey, phaseId)
    local db = WP:GetPlanDB()
    if type(db) ~= "table" or not charKey or not phaseId then return false end
    db.manualPhaseChecks = db.manualPhaseChecks or {}
    local k = string.lower(tostring(charKey))
    db.manualPhaseChecks[k] = db.manualPhaseChecks[k] or {}
    local nextVal = not (db.manualPhaseChecks[k][phaseId] == true)
    db.manualPhaseChecks[k][phaseId] = nextVal
    return nextVal
end

-- Evaluate a single atomic Phase for a planned character slot
-- Returns: done (bool), pct (0..100), statusText (string), missingList (table), completedList (table)
function WP:EvaluateSlotPhase(slot, phase, charInfo, db)
    local missing = {}
    local completed = {}
    if type(slot) ~= "table" or type(phase) ~= "table" then
        return false, 0, "Invalid", missing, completed
    end

    local isCreated = (type(charInfo) == "table")
    local charName = (isCreated and charInfo.name) or slot.matchedChar or slot.suggestedName
    local cKey = (charName and C.CanonicalCharKey and C.CanonicalCharKey(charName)) or string.lower(tostring(charName or ""))
    local isLivePlayer = isCreated and C.IsCurrentPlayer and C.IsCurrentPlayer(charName)

    if not isCreated then
        table.insert(missing, "Create " .. tostring(slot.race) .. " " .. tostring(slot.class) .. " (" .. tostring(slot.suggestedName) .. ")")
        return false, 0, "Uncreated", missing, completed
    end

    local lv = isLivePlayer and (UnitLevel("player") or tonumber(charInfo.level) or 1) or (tonumber(charInfo.level) or 1)
    local profs = (isLivePlayer and C.GetPlayerProfessions and C.GetPlayerProfessions()) or charInfo.professions or {}
    if next(profs) == nil and type(charInfo.professions) == "table" then profs = charInfo.professions end
    local subProfs = (isLivePlayer and C.GetPlayerSubProfessions and C.GetPlayerSubProfessions()) or charInfo.subProfessions or {}
    if next(subProfs) == nil and type(charInfo.subProfessions) == "table" then subProfs = charInfo.subProfessions end

    local p1Rank, hasP1 = GetProfSkillCaseInsensitive(profs, slot.p1)
    local p2Rank, hasP2 = GetProfSkillCaseInsensitive(profs, slot.p2)
    local faRank, hasFA = GetProfSkillCaseInsensitive(subProfs, "First Aid")
    local ckRank, hasCK = GetProfSkillCaseInsensitive(subProfs, "Cooking")
    local fiRank, hasFI = GetProfSkillCaseInsensitive(subProfs, "Fishing")
    local manualDone = WP:IsManualPhaseChecked(cKey, phase.id)

    local function finish(passed, frac, summary)
        if manualDone then
            passed = true
            frac = 1
        end
        local pct = math.floor(math.max(0, math.min(1, frac)) * 100 + 0.5)
        if passed then pct = 100 end
        return passed, pct, summary, missing, completed
    end

    local mode = phase.auto
    if mode == "level" then
        local req = phase.reqLv or 5
        if lv >= req then
            table.insert(completed, string.format("Level %d/%d", lv, req))
            return finish(true, 1, "Lv" .. req .. " Done")
        else
            table.insert(missing, string.format("Reach Lv %d (have %d, need +%d)", req, lv, req - lv))
            return finish(false, lv / math.max(1, req), string.format("Lv%d/%d", lv, req))
        end

    elseif mode == "capital" then
        local bindLoc = (isLivePlayer and type(GetBindLocation) == "function" and GetBindLocation()) or charInfo.bindLocation
        local inCap = WP:IsCapitalBindLocation(bindLoc) or (lv >= 12)
        if inCap then
            table.insert(completed, bindLoc and ("Bound at " .. tostring(bindLoc)) or "Capital Hub Reached")
            return finish(true, 1, "Capital OK")
        else
            table.insert(missing, "Travel to Capital City & bind Hearthstone for Rested XP")
            return finish(false, (lv >= 5) and 0.4 or 0.1, "Bind Capital")
        end

    elseif mode == "targetProfs" then
        local hits = 0
        if hasP1 then
            hits = hits + 1
            table.insert(completed, string.format("%s (%d)", tostring(slot.p1), p1Rank))
        else
            table.insert(missing, "Learn " .. tostring(slot.p1))
        end
        if hasP2 then
            hits = hits + 1
            table.insert(completed, string.format("%s (%d)", tostring(slot.p2), p2Rank))
        else
            table.insert(missing, "Learn " .. tostring(slot.p2))
        end
        return finish(hits == 2, hits / 2, string.format("%d/2 Profs", hits))

    elseif mode == "secProfs" then
        local hits, total = 0, 3
        if hasFA then hits = hits + 1; table.insert(completed, "First Aid (" .. faRank .. ")") else table.insert(missing, "Learn First Aid") end
        if hasCK then hits = hits + 1; table.insert(completed, "Cooking (" .. ckRank .. ")") else table.insert(missing, "Learn Cooking") end
        if hasFI then hits = hits + 1; table.insert(completed, "Fishing (" .. fiRank .. ")") else table.insert(missing, "Learn Fishing") end
        if slot.class == "MAGE" and lv >= 6 then
            local compRank, hasComp = GetProfSkillCaseInsensitive(subProfs, "Comprehension")
            if not hasComp then
                local savedComp = tonumber(charInfo.comprehension or charInfo.comprehensionSkill) or 0
                if savedComp <= 0 and NS and NS.Roster and type(NS.Roster.GetCharacterComprehensionSkill) == "function" then
                    local okC, rc = pcall(NS.Roster.GetCharacterComprehensionSkill, NS.Roster, charName)
                    if okC and tonumber(rc) and tonumber(rc) > 0 then savedComp = tonumber(rc) end
                end
                if savedComp > 0 then
                    compRank, hasComp = savedComp, true
                elseif isLivePlayer and type(GetSpellInfo) == "function" then
                    local okSp, spName = pcall(GetSpellInfo, "Comprehend Scroll")
                    if okSp and type(spName) == "string" and spName ~= "" then
                        compRank, hasComp = 1, true
                    end
                end
            end
            total = 4
            if hasComp then
                hits = hits + 1
                table.insert(completed, (compRank > 1) and ("Comprehension (" .. compRank .. ")") or "Comprehension (Learned)")
            else
                table.insert(missing, "Train Comprehension (Mage Char Lv 6+)")
            end
        end
        return finish(hits >= total, hits / total, string.format("%d/%d 2nd", hits, total))

    elseif mode == "lv10" then
        local okLv = (lv >= 10)
        if okLv then
            table.insert(completed, string.format("Level %d/10 • Spec: %s", lv, tostring(slot.specPrimary)))
            return finish(true, 1, "Lv10 OK")
        else
            table.insert(missing, string.format("Reach Lv 10 (+%d), complete Class Quest & lock %s", 10 - lv, tostring(slot.specPrimary)))
            return finish(false, lv / 10, string.format("Lv%d/10", lv))
        end

    elseif mode == "sleepBag" then
        local hasBag = (charInfo.hasSleepingBag == true) or (lv >= 25)
        if not hasBag and NS and NS.WaveTracker and type(NS.WaveTracker.GetSleepingBagState) == "function" then
            local sb = NS.WaveTracker:GetSleepingBagState(charName)
            if type(sb) == "table" and sb.owned == true then hasBag = true end
        end
        if hasBag then
            table.insert(completed, "Cozy Sleeping Bag (211527) owned")
            return finish(true, 1, "Bag OK")
        else
            table.insert(missing, "Complete Cozy Sleeping Bag (211527) chain (Lv 14+) & unlock hub FPs")
            return finish(false, (lv >= 14) and 0.45 or 0.1, "Sleep Bag")
        end

    elseif mode == "lvProf" then
        local reqLv = phase.reqLv or 15
        local reqPr = phase.profReq or 75
        local lvFrac = math.min(1, lv / math.max(1, reqLv))
        local p1Frac = math.min(1, p1Rank / math.max(1, reqPr))
        local p2Frac = math.min(1, p2Rank / math.max(1, reqPr))
        local okLv = (lv >= reqLv)
        local okP1 = (p1Rank >= reqPr)
        local okP2 = (p2Rank >= reqPr)
        if okLv then table.insert(completed, string.format("Level %d/%d", lv, reqLv))
        else table.insert(missing, string.format("Reach Lv %d (have %d, +%d)", reqLv, lv, reqLv - lv)) end
        if okP1 then table.insert(completed, string.format("%s %d/%d", tostring(slot.p1), p1Rank, reqPr))
        else table.insert(missing, string.format("%s %d/%d (+%d)", tostring(slot.p1), p1Rank, reqPr, reqPr - p1Rank)) end
        if okP2 then table.insert(completed, string.format("%s %d/%d", tostring(slot.p2), p2Rank, reqPr))
        else table.insert(missing, string.format("%s %d/%d (+%d)", tostring(slot.p2), p2Rank, reqPr, reqPr - p2Rank)) end
        local allOk = okLv and okP1 and okP2
        local avgFrac = (lvFrac * 0.40) + (p1Frac * 0.30) + (p2Frac * 0.30)
        return finish(allOk, avgFrac, allOk and "Done" or string.format("Lv%d %d/%d", lv, math.min(p1Rank, p2Rank), reqPr))

    elseif mode == "mountSub" then
        local okLv = (lv >= 40)
        local numSpec = (isLivePlayer and type(GetNumSpecGroups) == "function" and (GetNumSpecGroups() or 1)) or (tonumber(charInfo.numSpecGroups) or 1)
        local okDual = (numSpec >= 2) or manualDone
        local subMap = (db and db.subSpecsByChar and db.subSpecsByChar[cKey]) or charInfo.subSpecs or {}
        local okSub = true
        if slot.hardSubSpec and slot.subSpec and WP.SUBSPEC_SPELLS[slot.subSpec] then
            okSub = (subMap[slot.subSpec] == true)
        end
        if okLv then table.insert(completed, "Level 40+ (Mount Unlocked)") else table.insert(missing, string.format("Reach Lv 40 (+%d) & buy Mount", 40 - lv)) end
        if okDual then table.insert(completed, "Dual Spec Active") else table.insert(missing, "Train Dual Spec (50g) for " .. tostring(slot.specSecondary)) end
        if slot.hardSubSpec then
            if okSub then table.insert(completed, "Sub-Spec: " .. tostring(slot.subSpec))
            else table.insert(missing, "Complete Sub-Spec Quest: " .. tostring(slot.subSpec)) end
        end
        local score = (okLv and 0.45 or (math.min(1, lv / 40) * 0.45)) + (okDual and 0.25 or 0) + (okSub and 0.30 or 0)
        return finish(okLv and okDual and okSub, score, (okLv and okDual and okSub) and "Lv40+Sub OK" or "Mount/Sub")

    elseif mode == "all300" then
        local okLv = (lv >= 60)
        local okP1 = (p1Rank >= 300)
        local okP2 = (p2Rank >= 300)
        local secBest = math.max(faRank, ckRank, fiRank)
        local okSec = (faRank >= 300 and ckRank >= 300 and fiRank >= 300)
        if okLv then table.insert(completed, "Level 60") else table.insert(missing, string.format("Reach Lv 60 (+%d)", 60 - lv)) end
        if okP1 then table.insert(completed, tostring(slot.p1) .. " 300/300") else table.insert(missing, string.format("%s %d/300", tostring(slot.p1), p1Rank)) end
        if okP2 then table.insert(completed, tostring(slot.p2) .. " 300/300") else table.insert(missing, string.format("%s %d/300", tostring(slot.p2), p2Rank)) end
        if okSec then table.insert(completed, "All 3 Secondary Profs 300/300")
        else table.insert(missing, string.format("Max Secondaries (FA %d, Cook %d, Fish %d / 300)", faRank, ckRank, fiRank)) end
        local frac = (math.min(1, lv / 60) * 0.25) + (math.min(1, p1Rank / 300) * 0.30) + (math.min(1, p2Rank / 300) * 0.30) + (math.min(1, secBest / 300) * 0.15)
        return finish(okLv and okP1 and okP2 and okSec, frac, "300/300")

    else -- "manual" (Spelunker dungeons / Crafted T1 & Raid Attunements)
        if manualDone then
            table.insert(completed, phase.label .. " (Checked)")
            return finish(true, 1, "Checked")
        else
            table.insert(missing, phase.label .. " (Click to check off)")
            local lvHint = (phase.reqLv and lv >= phase.reqLv) and 0.25 or 0
            return finish(false, lvHint, "Pending")
        end
    end
end

-- Evaluate full Plan -> Groups -> Characters -> Waves -> Phases roll-up snapshot
function WP:ComputePlanSnapshot()
    local db = WP:GetPlanDB()
    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}
    local slots = (type(db) == "table" and type(db.slots) == "table") and db.slots or {}
    local groupsMeta = (type(db) == "table" and type(db.groups) == "table") and db.groups or {}

    local groupMap = {}
    local groupList = {}

    local function ensureGroup(gIdx)
        if not groupMap[gIdx] then
            local gm = groupsMeta[gIdx] or WP.GROUP_ROLES[gIdx] or {
                id = "G" .. tostring(gIdx),
                name = "G" .. tostring(gIdx) .. " — Squad " .. tostring(gIdx),
                short = "G" .. tostring(gIdx),
                role = "Wave Group",
            }
            local gObj = {
                index = gIdx,
                id = gm.id or ("G" .. tostring(gIdx)),
                name = gm.name or ("Group " .. tostring(gIdx)),
                short = gm.short or ("G" .. tostring(gIdx)),
                role = gm.role or "",
                chars = {},
                wavePct = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
                waveReady = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
                phasePct = {},
                overallPct = 0,
                activeWave = 1,
                activePhase = nil,
            }
            groupMap[gIdx] = gObj
            table.insert(groupList, gObj)
        end
        return groupMap[gIdx]
    end

    local totalChars = #slots
    local rosterWaveReady = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 }

    for _, slot in ipairs(slots) do
        local gObj = ensureGroup(tonumber(slot.group) or 1)
        local charInfo, resolvedName = GetCharInfoForSlot(slot, roster)
        local isLive = resolvedName and C.IsCurrentPlayer and C.IsCurrentPlayer(resolvedName)
        local lv = isLive and (UnitLevel("player") or tonumber(charInfo and charInfo.level) or 0) or (tonumber(charInfo and charInfo.level) or 0)
        local restedPct = 0
        if isLive and type(GetXPExhaustion) == "function" and type(UnitXPMax) == "function" then
            local ex = tonumber(GetXPExhaustion()) or 0
            local mx = tonumber(UnitXPMax("player")) or 1
            if mx > 0 then restedPct = math.min(150, math.floor((ex / mx) * 100 + 0.5)) end
        elseif type(charInfo) == "table" then
            restedPct = tonumber(charInfo.restedPct) or 0
        end

        local cEval = {
            slot = slot,
            charInfo = charInfo,
            name = resolvedName or slot.matchedChar or slot.suggestedName,
            key = (resolvedName and C.CanonicalCharKey and C.CanonicalCharKey(resolvedName)) or string.lower(tostring(slot.suggestedName or "")),
            isCreated = (charInfo ~= nil),
            isLive = isLive and true or false,
            level = lv,
            restedPct = restedPct,
            phaseResults = {},
            wavePct = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
            waveDone = { [1] = false, [2] = false, [3] = false, [4] = false, [5] = false },
            overallPct = 0,
            firstIncompleteWave = 5,
            firstIncompletePhase = nil,
        }

        local overallSum = 0
        for wIdx = 1, 5 do
            local wPhases = WP.PHASES_BY_WAVE[wIdx] or {}
            local wSum = 0
            local wAllDone = (#wPhases > 0)
            for _, ph in ipairs(wPhases) do
                local done, pct, statusTxt, missing, completed = WP:EvaluateSlotPhase(slot, ph, charInfo, db)
                cEval.phaseResults[ph.id] = {
                    phase = ph,
                    done = done,
                    pct = pct,
                    status = statusTxt,
                    missing = missing,
                    completed = completed,
                }
                wSum = wSum + pct
                if not done then
                    wAllDone = false
                    if not cEval.firstIncompletePhase then
                        cEval.firstIncompletePhase = ph
                        cEval.firstIncompleteWave = wIdx
                    end
                end
            end
            local wPct = (#wPhases > 0) and math.floor((wSum / #wPhases) + 0.5) or 0
            if wAllDone then wPct = 100 end
            cEval.wavePct[wIdx] = wPct
            cEval.waveDone[wIdx] = wAllDone
            if wAllDone then
                rosterWaveReady[wIdx] = rosterWaveReady[wIdx] + 1
            end
            overallSum = overallSum + wPct
        end
        cEval.overallPct = math.floor((overallSum / 5) + 0.5)
        table.insert(gObj.chars, cEval)
    end

    table.sort(groupList, function(a, b) return a.index < b.index end)

    -- Compute bottom-up Group Roll-Ups across all 5 Waves & 19 Phases
    for _, gObj in ipairs(groupList) do
        local nChars = #gObj.chars
        local gOverallSum = 0
        local foundActive = false
        for wIdx = 1, 5 do
            local wSum = 0
            local readyCnt = 0
            for _, cEval in ipairs(gObj.chars) do
                wSum = wSum + (cEval.wavePct[wIdx] or 0)
                if cEval.waveDone[wIdx] then readyCnt = readyCnt + 1 end
            end
            local gWPct = (nChars > 0) and math.floor((wSum / nChars) + 0.5) or 0
            if nChars > 0 and readyCnt == nChars then gWPct = 100 end
            gObj.wavePct[wIdx] = gWPct
            gObj.waveReady[wIdx] = readyCnt
            gOverallSum = gOverallSum + gWPct

            for _, ph in ipairs(WP.PHASES_BY_WAVE[wIdx] or {}) do
                local pSum = 0
                local pReady = 0
                for _, cEval in ipairs(gObj.chars) do
                    local pr = cEval.phaseResults[ph.id]
                    pSum = pSum + (pr and pr.pct or 0)
                    if pr and pr.done then pReady = pReady + 1 end
                end
                local pPct = (nChars > 0) and math.floor((pSum / nChars) + 0.5) or 0
                if nChars > 0 and pReady == nChars then pPct = 100 end
                gObj.phasePct[ph.id] = pPct
                if not foundActive and pPct < 100 then
                    foundActive = true
                    gObj.activeWave = wIdx
                    gObj.activePhase = ph
                end
            end
        end
        gObj.overallPct = math.floor((gOverallSum / 5) + 0.5)
        if not foundActive then
            gObj.activeWave = 5
            gObj.activePhase = WP.PHASES[#WP.PHASES]
        end
    end

    return {
        db = db,
        groups = groupList,
        totalChars = totalChars,
        rosterWaveReady = rosterWaveReady,
        scheduleMode = (db and db.planConfig and db.planConfig.scheduleMode) or "leapfrog",
    }
end

-- ============================================================
-- AUTO-TARGETING HUD SOLVER (Lowest Incomplete Group -> Wave -> Phase)
-- ============================================================
function WP:ResolveAutoHudTarget(snapshotOpt)
    local snap = snapshotOpt or WP:ComputePlanSnapshot()
    local db = snap.db
    local groups = snap.groups or {}
    local mode = snap.scheduleMode or "leapfrog"
    local pinMyGroup = (db and db.planConfig and db.planConfig.pinMyGroup == true)

    -- Locate logged-in character's group/eval if present
    local playerName = C.GetPlayerName and C.GetPlayerName() or nil
    local myGroup, myCharEval = nil, nil
    for _, g in ipairs(groups) do
        for _, cEval in ipairs(g.chars) do
            if cEval.isLive or (playerName and cEval.name and string.lower(cEval.name) == string.lower(playerName)) then
                myGroup = g
                myCharEval = cEval
                break
            end
        end
        if myGroup then break end
    end

    local targetGroup, targetWave, targetPhase = nil, 1, WP.PHASES[1]

    if pinMyGroup and myGroup then
        targetGroup = myGroup
        targetWave = myGroup.activeWave or 1
        targetPhase = myGroup.activePhase or WP.PHASES[1]
    elseif mode == "vertical" then
        -- Vertical Sprint: Finish G1 (W1..W5) before G2, etc.
        for _, g in ipairs(groups) do
            if g.overallPct < 100 then
                targetGroup = g
                targetWave = g.activeWave or 1
                targetPhase = g.activePhase or WP.PHASES[1]
                break
            end
        end
    else
        -- Leapfrog Horizontal (Default): Lowest incomplete Wave (W1..W5) -> lowest incomplete Group (G1..GN) -> lowest incomplete Phase
        for wIdx = 1, 5 do
            for _, g in ipairs(groups) do
                if (g.wavePct[wIdx] or 0) < 100 then
                    targetGroup = g
                    targetWave = wIdx
                    for _, ph in ipairs(WP.PHASES_BY_WAVE[wIdx] or {}) do
                        if (g.phasePct[ph.id] or 0) < 100 then
                            targetPhase = ph
                            break
                        end
                    end
                    break
                end
            end
            if targetGroup then break end
        end
    end

    if not targetGroup and #groups > 0 then
        targetGroup = groups[1]
        targetWave = 5
        targetPhase = WP.PHASES[#WP.PHASES]
    end

    -- Pick focus character inside targetGroup: logged-in char if in targetGroup and incomplete, else first incomplete alt
    local focusChar = nil
    local isLoggedInInGroup = false
    if targetGroup then
        for _, cEval in ipairs(targetGroup.chars) do
            if cEval.isLive then
                isLoggedInInGroup = true
                local pr = targetPhase and cEval.phaseResults[targetPhase.id]
                if not pr or not pr.done then
                    focusChar = cEval
                end
                break
            end
        end
        if not focusChar then
            for _, cEval in ipairs(targetGroup.chars) do
                local pr = targetPhase and cEval.phaseResults[targetPhase.id]
                if not pr or not pr.done then
                    focusChar = cEval
                    break
                end
            end
        end
        if not focusChar then
            focusChar = targetGroup.chars[1]
        end
    end

    return {
        snapshot = snap,
        group = targetGroup,
        wave = targetWave,
        waveMeta = WP.WAVES[targetWave] or WP.WAVES[1],
        phase = targetPhase,
        focusChar = focusChar,
        myGroup = myGroup,
        myChar = myCharEval,
        isLoggedInInGroup = isLoggedInInGroup,
        pinMyGroup = pinMyGroup,
    }
end

-- ============================================================
-- SIMPLIFIED 3-STEP IN-GAME PLAN BUILDER WIZARD (/he waveplan)
-- Strictly HIGH strata, SetToplevel(true), dual-theme parity!
-- ============================================================
local function ApplyWizardBackdrop(f)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        return
    end
    if f.SetBackdrop then
        pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.04, 0.10, 0.20, 0.98)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
    end
end

local function FitWizBtn(btn, txt)
    if not btn then return end
    btn:SetText(txt)
    local fs = btn.GetFontString and btn:GetFontString()
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
    end
end

local function RefreshDraftPlan()
    if not WP.draftConfig then return end
    local slots, groups = WP:GenerateRosterPlan(WP.draftConfig)
    WP:AutoMatchSlotsToRoster(slots)
    WP.draftSlots = slots
    WP.draftGroups = groups
end

function WP:RefreshPlanWizard()
    local wf = WP.wizardFrame
    if not wf then return end
    local step = WP.wizardStep or 1
    local cfg = WP.draftConfig
    if not cfg then return end

    wf.stepLbl:SetText(string.format("|cffffd100Step %d of 3:|r %s",
        step,
        (step == 1 and "Pick Goal or 4 Simple Toggles")
            or (step == 2 and "Review Auto-Generated Roster & Matched Alts")
            or "Auto-Group into Groups of 4 & Lock Plan"))

    wf.p1:SetShown(step == 1)
    wf.p2:SetShown(step == 2)
    wf.p3:SetShown(step == 3)

    wf.backBtn:SetEnabled(step > 1)
    if step < 3 then
        FitWizBtn(wf.nextBtn, "Next Step >")
    else
        FitWizBtn(wf.nextBtn, "Lock & Activate Plan")
    end

    -- Step 1 sync
    if step == 1 then
        FitWizBtn(wf.facBtn, "Faction: " .. tostring(cfg.faction))
        for _, pb in ipairs(wf.presetBtns) do
            local sel = (cfg.presetId == pb.preset.id)
            FitWizBtn(pb.btn, (sel and "|cff00ff00* |r" or "") .. pb.preset.shortLabel)
            if sel and wf.presetDesc then
                wf.presetDesc:SetText("|cff00ff88Selected:|r " .. pb.preset.desc)
            end
        end
        wf.cbClasses:SetChecked(cfg.allClasses == true)
        wf.cbRaces:SetChecked(cfg.allRaces == true)
        wf.cbSpecs:SetChecked(cfg.everySpec == true)
        wf.cbProfs:SetChecked(cfg.everyProfSubSpec == true)
        FitWizBtn(wf.grpSizeBtn, "Group Size: " .. tostring(cfg.groupSize or 4))
        FitWizBtn(wf.modeBtn, "Mode: " .. ((cfg.scheduleMode == "vertical") and "Vertical Sprint" or "Leapfrog Horizontal"))

        local nSlots = type(WP.draftSlots) == "table" and #WP.draftSlots or 0
        local nGroups = type(WP.draftGroups) == "table" and #WP.draftGroups or 1
        local matchedCnt = 0
        for _, s in ipairs(WP.draftSlots or {}) do
            if s.matchedChar then matchedCnt = matchedCnt + 1 end
        end
        wf.step1Summary:SetText(string.format("|cff00aeffPreview:|r |cffffd100%d Characters|r across |cff00ff88%d Group(s)|r • Auto-Matched: |cff00ff88%d/%d|r existing alts",
            nSlots, nGroups, matchedCnt, nSlots))

    -- Step 2 sync (Scrollable Roster Review — ZERO 8-row cap!)
    elseif step == 2 then
        local slots = WP.draftSlots or {}
        local roster = (NS and NS.GetActiveRoster) and NS:GetActiveRoster() or {}
        local ownList = {}
        for exactName, info in pairs(roster) do
            if type(info) == "table" and info.verified and ((info.isOwnAlt == true) or info.source == "login" or info.source == "altoholic" or C.IsCurrentPlayer(exactName)) then
                table.insert(ownList, exactName)
            end
        end
        table.sort(ownList)

        local y = 2
        for idx, slot in ipairs(slots) do
            local row = wf.p2Rows[idx]
            if not row then
                row = CreateFrame("Frame", nil, wf.p2Child)
                row:SetHeight(24)
                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                row.bg = bg

                local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                txt:SetPoint("LEFT", 6, 0)
                txt:SetWidth(498)
                txt:SetJustifyH("LEFT")
                if txt.SetWordWrap then txt:SetWordWrap(false) end
                if txt.SetMaxLines then txt:SetMaxLines(1) end
                row.txt = txt

                local matchBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
                matchBtn:SetSize(134, 20)
                matchBtn:SetPoint("RIGHT", -4, 0)
                -- OPT-4: Bind once on pool creation (0 closures per wizard refresh!)
                matchBtn:SetScript("OnClick", function(self)
                    local s = self._slot
                    local ol = self._ownList
                    if not (s and ol and #ol > 0) then return end
                    local curIdx = 0
                    for oi, nm in ipairs(ol) do
                        if nm == s.matchedChar then curIdx = oi; break end
                    end
                    local nextIdx = curIdx + 1
                    if nextIdx > #ol then
                        s.matchedChar = nil
                        s.matchedKey = nil
                    else
                        s.matchedChar = ol[nextIdx]
                        s.matchedKey = (C.CanonicalCharKey and C.CanonicalCharKey(ol[nextIdx])) or string.lower(ol[nextIdx])
                    end
                    WP:RefreshPlanWizard()
                end)
                row.matchBtn = matchBtn

                wf.p2Rows[idx] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", wf.p2Child, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", wf.p2Child, "TOPRIGHT", 0, -y)
            if row.bg.SetColorTexture then
                row.bg:SetColorTexture(0.05, 0.12, 0.24, (idx % 2 == 0) and 0.65 or 0.35)
            end

            local subTag = (slot.subSpec and slot.subSpec ~= "") and (" [" .. slot.subSpec .. "]") or ""
            row.txt:SetText(string.format("|cffffd100#%d G%d|r %s |cff00aeff%s|r • %s | |cff00ff88%s + %s%s|r",
                slot.slot, slot.group, tostring(slot.race), tostring(slot.class), tostring(slot.specPrimary),
                tostring(slot.p1), tostring(slot.p2), subTag))

            local matchLabel = slot.matchedChar and string.sub(slot.matchedChar, 1, 18) or ("+" .. tostring(slot.suggestedName))
            FitWizBtn(row.matchBtn, slot.matchedChar and ("|cff00ff88" .. matchLabel .. "|r") or ("|cffffaa44" .. matchLabel .. "|r"))
            row.matchBtn._slot = slot
            row.matchBtn._ownList = ownList
            row:Show()
            y = y + 26
        end
        for i = #slots + 1, #wf.p2Rows do wf.p2Rows[i]:Hide() end
        wf.p2Child:SetHeight(math.max(280, y + 6))

    -- Step 3 sync (Groups of 4 Supply-Chain Review with < / > moves)
    elseif step == 3 then
        local slots = WP.draftSlots or {}
        local maxG = math.max(1, #(WP.draftGroups or {}))
        local y = 2
        for idx, slot in ipairs(slots) do
            local row = wf.p3Rows[idx]
            if not row then
                row = CreateFrame("Frame", nil, wf.p3Child)
                row:SetHeight(24)
                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                row.bg = bg

                local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                txt:SetPoint("LEFT", 6, 0)
                txt:SetWidth(472)
                txt:SetJustifyH("LEFT")
                if txt.SetWordWrap then txt:SetWordWrap(false) end
                if txt.SetMaxLines then txt:SetMaxLines(1) end
                row.txt = txt

                local nextG = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
                nextG:SetSize(22, 20)
                nextG:SetPoint("RIGHT", -4, 0)
                FitWizBtn(nextG, ">")
                nextG:SetScript("OnClick", function(self)
                    local s = self._slot
                    if not s then return end
                    s.group = (s.group % (self._maxG or 1)) + 1
                    WP:RefreshPlanWizard()
                end)
                row.nextG = nextG

                local grpLbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                grpLbl:SetPoint("RIGHT", nextG, "LEFT", -4, 0)
                grpLbl:SetWidth(94)
                grpLbl:SetJustifyH("CENTER")
                row.grpLbl = grpLbl

                local prevG = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
                prevG:SetSize(22, 20)
                prevG:SetPoint("RIGHT", grpLbl, "LEFT", -4, 0)
                FitWizBtn(prevG, "<")
                prevG:SetScript("OnClick", function(self)
                    local s = self._slot
                    if not s then return end
                    s.group = ((s.group - 2) % (self._maxG or 1)) + 1
                    WP:RefreshPlanWizard()
                end)
                row.prevG = prevG

                wf.p3Rows[idx] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", wf.p3Child, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", wf.p3Child, "TOPRIGHT", 0, -y)
            if row.bg.SetColorTexture then
                row.bg:SetColorTexture(0.05, 0.12, 0.24, (idx % 2 == 0) and 0.65 or 0.35)
            end

            local dispName = slot.matchedChar or ("[" .. tostring(slot.suggestedName) .. "]")
            row.txt:SetText(string.format("|cffffd100#%d|r %s (|cff00aeff%s|r • %s + %s)",
                slot.slot, dispName, tostring(slot.class), tostring(slot.p1), tostring(slot.p2)))
            local gm = WP.GROUP_ROLES[slot.group] or { short = "G" .. tostring(slot.group) }
            row.grpLbl:SetText("|cff00ff88" .. tostring(gm.short) .. "|r")

            row.prevG._slot = slot
            row.prevG._maxG = maxG
            row.nextG._slot = slot
            row.nextG._maxG = maxG
            row:Show()
            y = y + 26
        end
        for i = #slots + 1, #wf.p3Rows do wf.p3Rows[i]:Hide() end
        wf.p3Child:SetHeight(math.max(280, y + 6))
    end
end

function WP:CommitDraftPlan()
    local db = WP:GetPlanDB()
    if not db or not WP.draftConfig or not WP.draftSlots then return end
    db.schemaRev = WP.SCHEMA_REV
    db.planConfig = WP.draftConfig
    db.slots = WP.draftSlots
    db.groups = WP.draftGroups or db.groups
    db.locked = true
    db.updatedAt = (type(time) == "function" and time()) or 0

    -- Keep legacy charPlansByRealm + waveByRealm synced cleanly for MailRouter/OnboardingUI
    local legacyPlans = (NS and type(NS.GetCharPlans) == "function") and NS:GetCharPlans() or nil
    local ws = (NS and type(NS.GetWaveState) == "function") and NS:GetWaveState() or nil
    if type(ws) == "table" then
        ws.waveAssignments = ws.waveAssignments or {}
        ws.wizardCompleted = true
    end
    for _, s in ipairs(db.slots) do
        if s.matchedChar and s.matchedChar ~= "" then
            local ck = (C.CanonicalCharKey and C.CanonicalCharKey(s.matchedChar)) or string.lower(s.matchedChar)
            if type(legacyPlans) == "table" then
                legacyPlans[ck] = { p1 = s.p1, p2 = s.p2 }
            end
            if type(ws) == "table" then
                ws.waveAssignments[ck] = math.min(3, tonumber(s.group) or 1)
            end
        end
    end

    NS:Print(string.format("|cff00ff88Wave Planner 2.0 Locked!|r %d characters organized into %d Supply-Chain Group(s) (%s mode).",
        #db.slots, #(db.groups or {}), (db.planConfig.scheduleMode == "vertical") and "Vertical Sprint" or "Leapfrog Horizontal"))

    if NS.WaveTracker then
        if type(NS.WaveTracker.RefreshUI) == "function" then pcall(NS.WaveTracker.RefreshUI, NS.WaveTracker) end
        if type(NS.WaveTracker.RefreshQuestieDock) == "function" then pcall(NS.WaveTracker.RefreshQuestieDock, NS.WaveTracker) end
    end
    if NS.WaveGantt and type(NS.WaveGantt.Refresh) == "function" then
        pcall(NS.WaveGantt.Refresh, NS.WaveGantt)
    end
end

function WP:OpenPlanWizard()
    local db = WP:GetPlanDB()
    WP.wizardStep = 1
    -- Clone current config into draft so cancelling leaves active plan untouched
    local srcCfg = (db and db.planConfig) or {}
    WP.draftConfig = {
        presetId = srcCfg.presetId or "illusorybias_18",
        faction = srcCfg.faction or select(2, NS:GetContextKeys()) or "Horde",
        allClasses = (srcCfg.allClasses ~= false),
        allRaces = (srcCfg.allRaces ~= false),
        everySpec = (srcCfg.everySpec ~= false),
        everyProfSubSpec = (srcCfg.everyProfSubSpec ~= false),
        groupSize = tonumber(srcCfg.groupSize) or 4,
        scheduleMode = srcCfg.scheduleMode or "leapfrog",
        pinMyGroup = (srcCfg.pinMyGroup == true),
        activeGroupFilter = tonumber(srcCfg.activeGroupFilter) or 0,
    }
    RefreshDraftPlan()

    if not WP.wizardFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local wf = CreateFrame("Frame", "WOWEngineWavePlanWizardFrame", UIParent, template)
        wf:SetSize(700, 480)
        wf:SetPoint("CENTER", UIParent, "CENTER", 0, 14)
        wf:SetFrameStrata("HIGH")
        wf:SetToplevel(true)
        wf:SetClampedToScreen(true)
        wf:SetMovable(true)
        wf:EnableMouse(true)
        wf:RegisterForDrag("LeftButton")
        wf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        wf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyWizardBackdrop(wf)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineWavePlanWizardFrame")
        end

        local title = wf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -14)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Wave Planner 2.0 — 3-Step Plan Builder|r")

        local closeBtn = CreateFrame("Button", nil, wf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() wf:Hide() end)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(wf, { kind = "window", closeBtn = closeBtn, titleFS = title })
        end

        local stepLbl = wf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        stepLbl:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
        wf.stepLbl = stepLbl

        -- STEP 1 PANEL
        local p1 = CreateFrame("Frame", nil, wf)
        p1:SetPoint("TOPLEFT", 16, -64)
        p1:SetPoint("BOTTOMRIGHT", -16, 48)
        wf.p1 = p1

        local facBtn = CreateFrame("Button", nil, p1, "UIPanelButtonTemplate")
        facBtn:SetSize(148, 22)
        facBtn:SetPoint("TOPLEFT", 0, 0)
        facBtn:SetScript("OnClick", function()
            WP.draftConfig.faction = (WP.draftConfig.faction == "Horde") and "Alliance" or "Horde"
            RefreshDraftPlan()
            WP:RefreshPlanWizard()
        end)
        wf.facBtn = facBtn

        local grpSizeBtn = CreateFrame("Button", nil, p1, "UIPanelButtonTemplate")
        grpSizeBtn:SetSize(124, 22)
        grpSizeBtn:SetPoint("LEFT", facBtn, "RIGHT", 8, 0)
        grpSizeBtn:SetScript("OnClick", function()
            local cur = tonumber(WP.draftConfig.groupSize) or 4
            WP.draftConfig.groupSize = (cur >= 5) and 2 or (cur + 1)
            RefreshDraftPlan()
            WP:RefreshPlanWizard()
        end)
        wf.grpSizeBtn = grpSizeBtn

        local modeBtn = CreateFrame("Button", nil, p1, "UIPanelButtonTemplate")
        modeBtn:SetSize(196, 22)
        modeBtn:SetPoint("LEFT", grpSizeBtn, "RIGHT", 8, 0)
        modeBtn:SetScript("OnClick", function()
            WP.draftConfig.scheduleMode = (WP.draftConfig.scheduleMode == "vertical") and "leapfrog" or "vertical"
            WP:RefreshPlanWizard()
        end)
        wf.modeBtn = modeBtn

        local preHdr = p1:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        preHdr:SetPoint("TOPLEFT", 0, -34)
        preHdr:SetText("|cffffd1001. Quick Playstyle Presets (1-Click):|r")

        wf.presetBtns = {}
        for idx, preset in ipairs(WP.PRESETS) do
            local b = CreateFrame("Button", nil, p1, "UIPanelButtonTemplate")
            b:SetSize(126, 24)
            b:SetPoint("TOPLEFT", (idx - 1) * 132, -56)
            FitWizBtn(b, preset.shortLabel)
            b:SetScript("OnClick", function()
                WP.draftConfig.presetId = preset.id
                if type(preset.toggles) == "table" then
                    WP.draftConfig.allClasses = preset.toggles.allClasses
                    WP.draftConfig.allRaces = preset.toggles.allRaces
                    WP.draftConfig.everySpec = preset.toggles.everySpec
                    WP.draftConfig.everyProfSubSpec = preset.toggles.everyProfSubSpec
                end
                if preset.groupSize then WP.draftConfig.groupSize = preset.groupSize end
                RefreshDraftPlan()
                WP:RefreshPlanWizard()
            end)
            wf.presetBtns[idx] = { btn = b, preset = preset }
        end

        local presetDesc = p1:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        presetDesc:SetPoint("TOPLEFT", 0, -88)
        presetDesc:SetWidth(656)
        presetDesc:SetJustifyH("LEFT")
        wf.presetDesc = presetDesc

        local togHdr = p1:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        togHdr:SetPoint("TOPLEFT", 0, -126)
        togHdr:SetText("|cffffd1002. Or Flip the 4 Core Optimizer Toggles:|r")

        local function MakeToggle(name, yOff, label, fieldKey)
            local cb = CreateFrame("CheckButton", name, p1, "UICheckButtonTemplate")
            cb:SetSize(24, 24)
            cb:SetPoint("TOPLEFT", 0, yOff)
            local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            lbl:SetPoint("LEFT", cb, "RIGHT", 6, 0)
            lbl:SetText(label)
            cb:SetScript("OnClick", function(self)
                WP.draftConfig[fieldKey] = self:GetChecked() and true or false
                if WP.draftConfig.allClasses and WP.draftConfig.allRaces and WP.draftConfig.everySpec and WP.draftConfig.everyProfSubSpec then
                    WP.draftConfig.presetId = "illusorybias_18"
                else
                    WP.draftConfig.presetId = "custom"
                end
                RefreshDraftPlan()
                WP:RefreshPlanWizard()
            end)
            return cb
        end

        wf.cbClasses = MakeToggle("WOWEngineWP_CBClasses", -150, "|cffffffffAll 9 Classes|r — includes WoW: Forever Undead Paladin & Dwarf/Skyborne Shaman", "allClasses")
        wf.cbRaces   = MakeToggle("WOWEngineWP_CBRaces",   -178, "|cffffffffAll 5 Forever Races|r — balanced racial coverage across faction roster", "allRaces")
        wf.cbSpecs   = MakeToggle("WOWEngineWP_CBSpecs",   -206, "|cffffffffEvery Spec (Zero Respec)|r — 2 chars/class covering all 27 trees + Lv40 Dual Spec", "everySpec")
        wf.cbProfs   = MakeToggle("WOWEngineWP_CBProfs",   -234, "|cffffffffEvery Profession & Sub-Spec|r — all 9 primary profs + BS/Eng/LW sub-specs", "everyProfSubSpec")

        local step1Summary = p1:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        step1Summary:SetPoint("TOPLEFT", 0, -282)
        step1Summary:SetWidth(656)
        step1Summary:SetJustifyH("LEFT")
        wf.step1Summary = step1Summary

        -- STEP 2 PANEL (Scrollable Roster Review)
        local p2 = CreateFrame("Frame", nil, wf)
        p2:SetPoint("TOPLEFT", 16, -64)
        p2:SetPoint("BOTTOMRIGHT", -16, 48)
        p2:Hide()
        wf.p2 = p2

        local p2Hint = p2:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        p2Hint:SetPoint("TOPLEFT", 0, 0)
        p2Hint:SetText("Click any right-hand character button to cycle/reassign matched live alt (gold = uncreated suggestion).")

        local p2Scroll = CreateFrame("ScrollFrame", "WOWEngineWP2Scroll", p2, "UIPanelScrollFrameTemplate")
        p2Scroll:SetPoint("TOPLEFT", 0, -20)
        p2Scroll:SetPoint("BOTTOMRIGHT", -24, 2)
        local p2Child = CreateFrame("Frame", nil, p2Scroll)
        p2Child:SetSize(640, 320)
        p2Scroll:SetScrollChild(p2Child)
        wf.p2Child = p2Child
        wf.p2Rows = {}

        -- STEP 3 PANEL (Groups of 4 Supply-Chain Review)
        local p3 = CreateFrame("Frame", nil, wf)
        p3:SetPoint("TOPLEFT", 16, -64)
        p3:SetPoint("BOTTOMRIGHT", -16, 48)
        p3:Hide()
        wf.p3 = p3

        local p3Hint = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        p3Hint:SetPoint("TOPLEFT", 0, 0)
        p3Hint:SetText("Supply-Chain Order: G1 Fuel -> G2 Anvil -> G3 Loom -> G4 Foundry -> G5 Sanctum. Use < / > to adjust any character's Group.")

        local p3Scroll = CreateFrame("ScrollFrame", "WOWEngineWP3Scroll", p3, "UIPanelScrollFrameTemplate")
        p3Scroll:SetPoint("TOPLEFT", 0, -20)
        p3Scroll:SetPoint("BOTTOMRIGHT", -24, 2)
        local p3Child = CreateFrame("Frame", nil, p3Scroll)
        p3Child:SetSize(640, 320)
        p3Scroll:SetScrollChild(p3Child)
        wf.p3Child = p3Child
        wf.p3Rows = {}

        -- Footer Navigation
        local backBtn = CreateFrame("Button", nil, wf, "UIPanelButtonTemplate")
        backBtn:SetSize(110, 24)
        backBtn:SetPoint("BOTTOMLEFT", 16, 14)
        FitWizBtn(backBtn, "< Back")
        backBtn:SetScript("OnClick", function()
            if WP.wizardStep > 1 then
                WP.wizardStep = WP.wizardStep - 1
                WP:RefreshPlanWizard()
            end
        end)
        wf.backBtn = backBtn

        local ganttBtn = CreateFrame("Button", nil, wf, "UIPanelButtonTemplate")
        ganttBtn:SetSize(124, 24)
        ganttBtn:SetPoint("LEFT", backBtn, "RIGHT", 8, 0)
        FitWizBtn(ganttBtn, "Open Gantt Chart")
        ganttBtn:SetScript("OnClick", function()
            if NS.WaveGantt and type(NS.WaveGantt.Open) == "function" then
                NS.WaveGantt:Open()
            end
        end)

        local nextBtn = CreateFrame("Button", nil, wf, "UIPanelButtonTemplate")
        nextBtn:SetSize(156, 24)
        nextBtn:SetPoint("BOTTOMRIGHT", -16, 14)
        nextBtn:SetScript("OnClick", function()
            if WP.wizardStep < 3 then
                WP.wizardStep = WP.wizardStep + 1
                WP:RefreshPlanWizard()
            else
                WP:CommitDraftPlan()
                wf:Hide()
                if NS.WaveTracker and type(NS.WaveTracker.ShowUI) == "function" then
                    NS.WaveTracker:ShowUI("checklist")
                end
            end
        end)
        wf.nextBtn = nextBtn

        WP.wizardFrame = wf
    end

    WP:RefreshPlanWizard()
    WP.wizardFrame:Show()
    WP.wizardFrame:Raise()
end

NS:RegisterModule("WavePlanner", WP)
