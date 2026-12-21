local addonName, NS = ...
NS.StatCapsUI = {}
local SC = NS.StatCapsUI

-- Hot-path Lua stdlib localization (FU-068 / OPT-5)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

SC.frame = nil
SC.charBtn = nil

-- Unified WoW: Forever (Patch 1.60.1.71139, Dec 1-2, 2026 Hotfix) Combat Cap & Scaling Constants
local HIT_CAPS = {
    melee = { pvp = 5.0, dungeon = 6.0, raid = 9.0 },
    spell = { pvp = 3.0, dungeon = 5.0, raid = 16.0 },
}
local EXPERTISE_SOFT_CAP_PCT = 6.5
local DEFENSE_RAID_CRIT_IMMUNE = 440

-- Dec 1-2, 2026 WoW: Forever 1.60.1 Stamina -> Health scaling: 1 HP/Stam up to 20, 15 HP/Stam above 20
SC.HEALTH_PER_STAMINA = 15
SC.HEALTH_PER_STAMINA_THRESHOLD = 20
SC.HEALTH_PER_STAMINA_BASE = 1

function SC:CalculateStaminaHealth(stamina)
    local s = tonumber(stamina) or 0
    if s <= 0 then return 0 end
    local thresh = SC.HEALTH_PER_STAMINA_THRESHOLD or 20
    local basePart = math.min(s, thresh) * (SC.HEALTH_PER_STAMINA_BASE or 1)
    local scaledPart = math.max(0, s - thresh) * (SC.HEALTH_PER_STAMINA or 15)
    return basePart + scaledPart
end

-- Dec 1-2, 2026 WoW: Forever 1.60.1 Paladin Weapon, Enchant & Libram Rules
SC.PALADIN_WEAPON_RULES = {
    judgementOfCommand = {
        usesRangedHitTable = true,
        procsWeaponEnchants = false,
        procsChanceOnHit = false,
        note = "Judgement of Command does NOT proc weapon enchants or chance-on-hit effects (Dec 2, 2026 hotfix).",
    },
    libramOfLaw = {
        name = "Libram of Law",
        jocDamageBonusPct = 4,
        note = "Libram of Law grants +4% Judgement of Command damage (Dec 2, 2026 hotfix).",
    },
}

-- Dec 1-2, 2026 WoW: Forever 1.60.1 Unique-Equipped Groups & Item Class Eligibility
local ALL_FOREVER_CLASSES = {
    WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true,
    PRIEST = true, SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true,
}

SC.UNIQUE_EQUIPPED_GROUPS = {
    DonRing = {
        label = "Unique-Equipped: Don Ring (Don Julio's Band / Don Rodrigo's Band)",
        itemIDs = { [19325] = true, [21563] = true },
    },
}

SC.ITEM_ELIGIBILITY_RULES = {
    [19325] = {
        itemID = 19325,
        name = "Don Julio's Band",
        slot = "Ring",
        uniqueEquippedGroup = "DonRing",
        allClasses = true,
        classes = ALL_FOREVER_CLASSES,
        note = "Unique-Equipped with Don Rodrigo's Band.",
    },
    [21563] = {
        itemID = 21563,
        name = "Don Rodrigo's Band",
        slot = "Ring",
        uniqueEquippedGroup = "DonRing",
        allClasses = true,
        classes = ALL_FOREVER_CLASSES,
        note = "Usable by all classes; Unique-Equipped with Don Julio's Band.",
    },
    ["Magician's Cord"] = {
        name = "Magician's Cord",
        slot = "Waist",
        source = "Pix Xizzix (Tarnished Undermine Reals)",
        classes = { MAGE = true, PRIEST = true, WARLOCK = true },
        note = "Eligible for Mage, Priest, and Warlock (Dec 2, 2026 hotfix).",
    },
    ["Totem of the Maelstrom"] = {
        name = "Totem of the Maelstrom",
        slot = "Relic",
        classes = { SHAMAN = true },
        note = "Shaman Relic (Dec 2, 2026 rename).",
    },
}

function SC:GetUniqueEquippedGroup(itemID)
    local num = tonumber(itemID)
    if not num then return nil end
    local rule = SC.ITEM_ELIGIBILITY_RULES and SC.ITEM_ELIGIBILITY_RULES[num]
    if type(rule) == "table" and rule.uniqueEquippedGroup then
        return rule.uniqueEquippedGroup
    end
    for grpKey, grp in pairs(SC.UNIQUE_EQUIPPED_GROUPS or {}) do
        if type(grp) == "table" and type(grp.itemIDs) == "table" and grp.itemIDs[num] then
            return grpKey
        end
    end
    return nil
end

function SC:IsClassEligibleForItem(itemKey, classToken)
    if type(classToken) ~= "string" or classToken == "" then return true end
    local rule = SC.ITEM_ELIGIBILITY_RULES and (SC.ITEM_ELIGIBILITY_RULES[tonumber(itemKey) or itemKey] or SC.ITEM_ELIGIBILITY_RULES[tostring(itemKey)])
    if type(rule) ~= "table" then return true end
    if rule.allClasses then return true end
    if type(rule.classes) == "table" then
        return rule.classes[string.upper(classToken)] == true
    end
    return true
end

-- ============================================================
-- FU-017: BRACKET-APPROPRIATE SPEC BiS CATALOG (WoW: Forever 1.60.1 ONLY)
-- ============================================================
-- ease: 1 = Quest/Vendor/Crafted (easiest), 2 = Early/Easy Dungeon, 3 = Standard Dungeon Boss,
--       4 = High-End Dungeon / Rare Drop, 5 = Raid Boss / Epic Quest Chain
SC.bracketOverride = nil -- nil = Auto (player level), or "1-29", "30-44", "45-59", "60"
SC.fullBisFrame = nil

local BIS_BRACKET_ORDER = { "AUTO", "1-29", "30-44", "45-59", "60" }
local BIS_BRACKET_LABELS = {
    ["1-29"]  = "Lv 1-29",
    ["30-44"] = "Lv 30-44",
    ["45-59"] = "Lv 45-59",
    ["60"]    = "Lv 60 BiS",
}
local QUALITY_HEX = {
    [2] = "|cff1eff00",
    [3] = "|cff0070dd",
    [4] = "|cffa335ee",
}
local EASE_BADGES = {
    [1] = "|cff00ff88[Easy/Quest]|r",
    [2] = "|cff66ccff[Craft/Early]|r",
    [3] = "|cffffd100[Dungeon]|r",
    [4] = "|cffff9900[End Dungeon]|r",
    [5] = "|cffa335ee[Raid]|r",
}

-- Verified WoW: Forever (1.60.1, Lv 1-60) Full-Bracket BiS Catalog by Spec Archetype & Level Bracket
local SPEC_BIS_CATALOG = {
    TANK_PLATE = {
        ["1-29"] = {
            { itemID = 6414,  icon = 133345, q = 3, ease = 1, slot = "Ring",    name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain", zone = "Shadowfang Keep / Stockade", note = "Guaranteed quest ring with Str & Sta" },
            { itemID = 6447,  icon = 134955, q = 3, ease = 2, slot = "Shield",  name = "Worn Turtle Shell Shield", boss = "Ghamoo-ra", zone = "Blackfathom Deeps", note = "High Armor & Stamina early tank shield" },
            { itemID = 10399, icon = 132624, q = 3, ease = 2, slot = "Chest",   name = "Blackened Defias Armor",   boss = "Edwin VanCleef", zone = "The Deadmines", note = "Strong early armor + Stamina" },
            { itemID = 6689,  icon = 133053, q = 3, ease = 2, slot = "1H Mace", name = "Stinging Viper",           boss = "Lord Cobrahn", zone = "Wailing Caverns", note = "Fast 1H threat opener + stats" },
            { itemID = 6686,  icon = 132940, q = 3, ease = 3, slot = "Hands",   name = "Tusken Helm / Cobrahn's Grasp", boss = "Lord Cobrahn", zone = "Wailing Caverns", note = "Early Stamina + Armor upgrade" },
            { itemID = 6335,  icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Grizzled Boots / Commander Pauldrons", boss = "Commander Springvale", zone = "Shadowfang Keep", note = "Solid defense/armor shoulders" },
        },
        ["30-44"] = {
            { itemID = 10761, icon = 132624, q = 3, ease = 2, slot = "Chest",   name = "Carapace of Tuten'kash",   boss = "Tuten'kash", zone = "Razorfen Downs", note = "High Armor & Stamina plate chest" },
            { itemID = 7726,  icon = 134955, q = 3, ease = 3, slot = "Shield",  name = "Aegis of the Scarlet Commander", boss = "Herod / Scarlet Commander", zone = "Scarlet Monastery (Armory)", note = "Top Lv38-44 Block & Stamina shield" },
            { itemID = 7717,  icon = 133131, q = 3, ease = 3, slot = "Helm",    name = "Raging Berserker's Helm",  boss = "Herod", zone = "Scarlet Monastery (Armory)", note = "High Armor mail/plate transition helm" },
            { itemID = 7718,  icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Herod's Shoulder",        boss = "Herod", zone = "Scarlet Monastery (Armory)", note = "Strong Armor + Stamina shoulders" },
            { itemID = 9394,  icon = 132624, q = 3, ease = 3, slot = "Legs",    name = "Stonegrip Gauntlets / Scarlet Leggings", boss = "Uldaman / SM Armory", zone = "Uldaman / Scarlet Monastery", note = "Mid-bracket Armor + Stamina legs" },
            { itemID = 10749, icon = 135328, q = 3, ease = 3, slot = "1H Sword",name = "Knightly Longsword / Coldrage Dagger", boss = "Amnennar the Coldbringer", zone = "Razorfen Downs", note = "Fast 1H weapon for threat generation" },
        },
        ["45-59"] = {
            { itemID = 11703, icon = 133345, q = 3, ease = 2, slot = "Ring",    name = "Naglering",                boss = "Golem Lord Argelmach", zone = "Blackrock Depths", note = "Defense + Stamina + thorns threat" },
            { itemID = 11810, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Force of Will",            boss = "General Angerforge", zone = "Blackrock Depths", note = "Defense + damage-reduction proc trinket" },
            { itemID = 12602, icon = 134955, q = 3, ease = 3, slot = "Shield",  name = "Draconian Deflector",      boss = "General Drakkisath", zone = "Upper Blackrock Spire", note = "Defense + Block Value + Fire Res" },
            { itemID = 12640, icon = 133131, q = 3, ease = 4, slot = "Helm",    name = "Helm of the Executioner",  boss = "Baron Rivendare", zone = "Stratholme (Undead)", note = "Strong pre-60 tank plate helm" },
            { itemID = 14624, icon = 132624, q = 3, ease = 4, slot = "Chest",   name = "Deathbone Chestplate",     boss = "Scholomance Bosses", zone = "Scholomance", note = "High Defense + MP5/Stamina tank plate" },
            { itemID = 12936, icon = 135033, q = 3, ease = 4, slot = "Shoulders",name = "Battleborn Armbraces / Stockade Pauldrons", boss = "Warchief Rend / World Drop", zone = "Upper Blackrock Spire", note = "Defense + Stamina tank shoulders" },
        },
        ["60"] = {
            { itemID = 11810, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Force of Will",            boss = "General Angerforge", zone = "Blackrock Depths", note = "+7 Defense + mitigation proc" },
            { itemID = 12602, icon = 134955, q = 3, ease = 3, slot = "Shield",  name = "Draconian Deflector",      boss = "General Drakkisath", zone = "Upper Blackrock Spire", note = "Pre-Raid Defense/Block shield (upgrade in Barrow Deeps / Hyjal)" },
            { itemID = 18348, icon = 135328, q = 4, ease = 4, slot = "1H Sword",name = "Quel'Serrar",              boss = "Dire Maul Tome + Onyxia", zone = "Dire Maul / Onyxia's Lair", note = "Premier 1H Defense + Armor tank blade" },
            { itemID = 12895, icon = 132624, q = 4, ease = 4, slot = "Chest",   name = "Breastplate of the Chromatic Flight", boss = "UBRS Quest / Crafted", zone = "Upper Blackrock Spire", note = "+20 Str/+30 Sta/+15 Fire Res epic chest" },
            { itemID = 16963, icon = 133131, q = 4, ease = 5, slot = "Helm",    name = "Helm of Wrath",            boss = "Onyxia", zone = "Onyxia's Lair", note = "Tier 2 Defense + Stamina Onyxia tank helm" },
            { itemID = 18813, icon = 133345, q = 4, ease = 5, slot = "Ring",    name = "Ring of Binding",          boss = "Onyxia", zone = "Onyxia's Lair", note = "+10 Defense + All Resistances Onyxia tank ring" },
        },
    },
    MELEE_2H = {
        ["1-29"] = {
            { itemID = 6414,  icon = 133345, q = 3, ease = 1, slot = "Ring",    name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain", zone = "Shadowfang Keep / Stockade", note = "Guaranteed Str/Sta/Agi quest ring" },
            { itemID = 6449,  icon = 132624, q = 3, ease = 2, slot = "Cloak",   name = "Glowing Lizardscale Cloak", boss = "Skum", zone = "Wailing Caverns", note = "Strength & Agility leveling boost" },
            { itemID = 6687,  icon = 132400, q = 3, ease = 2, slot = "2H Axe",  name = "Corpsemaker",              boss = "Overlord Ramtusk", zone = "Razorfen Kraul", note = "Huge slow top-end damage for 2H bursts" },
            { itemID = 5194,  icon = 132400, q = 3, ease = 2, slot = "2H Axe",  name = "Taskmaster Axe",           boss = "Sneed's Shredder", zone = "The Deadmines", note = "Early slow 2H melee upgrade" },
            { itemID = 10399, icon = 132624, q = 3, ease = 3, slot = "Chest",   name = "Blackened Defias Armor",   boss = "Edwin VanCleef", zone = "The Deadmines", note = "High early Str/Agi/Sta chest" },
            { itemID = 6688,  icon = 133131, q = 3, ease = 3, slot = "Helm",    name = "Whisperwind Headdress / RFK Mail", boss = "Charlga Razorflank", zone = "Razorfen Kraul", note = "Strong late-20s melee stats" },
        },
        ["30-44"] = {
            { itemID = 6975,  icon = 132400, q = 3, ease = 1, slot = "2H Axe",  name = "Whirlwind Axe / Bonebiter", boss = "Class / SM Quest Chain", zone = "Stranglethorn / Scarlet Monastery", note = "Guaranteed quest slow 2H powerhouse" },
            { itemID = 7717,  icon = 132400, q = 3, ease = 3, slot = "2H Axe",  name = "Ravager",                  boss = "Herod", zone = "Scarlet Monastery (Armory)", note = "Iconic 30-44 AoE cleave 2H axe" },
            { itemID = 7718,  icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Herod's Shoulder",        boss = "Herod", zone = "Scarlet Monastery (Armory)", note = "High Strength & Crit shoulders" },
            { itemID = 7719,  icon = 132624, q = 3, ease = 3, slot = "Legs",    name = "Scarlet Leggings",         boss = "Herod", zone = "Scarlet Monastery (Armory)", note = "Best 36-45 Str/Crit melee legs" },
            { itemID = 7720,  icon = 133131, q = 3, ease = 3, slot = "Helm",    name = "Raging Berserker's Helm",  boss = "Herod", zone = "Scarlet Monastery (Armory)", note = "1% Crit + Strength helm" },
            { itemID = 9375,  icon = 132940, q = 3, ease = 3, slot = "Hands",   name = "Gauntlets of Divinity / Revelosh", boss = "Scarlet Monastery / Uldaman", zone = "Scarlet Monastery / Uldaman", note = "High Strength & AP gloves" },
        },
        ["45-59"] = {
            { itemID = 19106, icon = 135328, q = 3, ease = 1, slot = "Polearm", name = "Ice Barbed Spear",         boss = "Alterac Valley Win Quest", zone = "Alterac Valley", note = "Guaranteed massive slow 2H at Lv51" },
            { itemID = 13965, icon = 133784, q = 3, ease = 2, slot = "Trinket", name = "Blackhand's Breadth",      boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "Guaranteed 2% Melee Crit trinket" },
            { itemID = 11815, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Hand of Justice",          boss = "General Angerforge", zone = "Blackrock Depths", note = "+20 AP & 2% extra swing proc" },
            { itemID = 12936, icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Truestrike Shoulders",    boss = "Pyroguard Emberseer", zone = "Upper Blackrock Spire", note = "2% Hit + 24 AP pre-raid BiS" },
            { itemID = 11726, icon = 132624, q = 4, ease = 4, slot = "Chest",   name = "Savage Gladiator Chain",   boss = "Gorosh the Dervish (Arena)", zone = "Blackrock Depths", note = "2% Crit + massive Str/Agi chest" },
            { itemID = 12640, icon = 133131, q = 4, ease = 4, slot = "Helm",    name = "Lionheart Helm",           boss = "Blacksmithing (Crafted)", zone = "Capital Forge", note = "2% Hit + 2% Crit + 18 Str BiS helm" },
        },
        ["60"] = {
            { itemID = 13965, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Blackhand's Breadth",      boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Melee Crit quest trinket" },
            { itemID = 12640, icon = 133131, q = 4, ease = 2, slot = "Helm",    name = "Lionheart Helm",           boss = "Blacksmithing (Crafted)", zone = "Capital Forge", note = "2% Hit + 2% Crit + 18 Str BiS helm" },
            { itemID = 11815, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Hand of Justice",          boss = "General Angerforge", zone = "Blackrock Depths", note = "+20 AP & 2% extra swing proc" },
            { itemID = 19325, icon = 133345, q = 4, ease = 4, slot = "Ring",    name = "Don Julio's Band",         boss = "Alterac Valley Exalted", zone = "Alterac Valley", uniqueEquippedGroup = "DonRing", note = "1% Hit + 1% Crit + 16 AP melee ring (Unique-Equipped w/ Don Rodrigo's Band)" },
            { itemID = 19323, icon = 135145, q = 4, ease = 4, slot = "2H Mace", name = "The Unstoppable Force",    boss = "Alterac Valley Exalted", zone = "Alterac Valley", note = "2% Crit slow 2H epic (upgrade in Barrow Deeps / Hyjal)" },
            { itemID = 18404, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Onyxia Tooth Pendant",     boss = "Onyxia (Head Quest)", zone = "Onyxia's Lair", note = "1% Hit + 1% Crit + 12 Agi neck" },
        },
    },
    MELEE_DW = {
        ["1-29"] = {
            { itemID = 6685,  icon = 135328, q = 3, ease = 1, slot = "1H Sword",name = "Wingblade / Outlaw Sabre", boss = "WC / BFD Quest", zone = "Wailing Caverns / BFD", note = "Guaranteed quest MH sword" },
            { itemID = 5191,  icon = 135328, q = 3, ease = 2, slot = "1H Sword",name = "Cruel Barb",               boss = "Edwin VanCleef", zone = "The Deadmines", note = "+12 AP slow main-hand sword" },
            { itemID = 6472,  icon = 132624, q = 3, ease = 2, slot = "Chest",   name = "Armor of the Fang",        boss = "Lord Pythas", zone = "Wailing Caverns", note = "Early Agi/Sta leather set piece" },
            { itemID = 6414,  icon = 133345, q = 3, ease = 2, slot = "Ring",    name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain", zone = "Shadowfang Keep / Stockade", note = "Core leveling ring" },
            { itemID = 6449,  icon = 132624, q = 3, ease = 3, slot = "Cloak",   name = "Glowing Lizardscale Cloak", boss = "Skum", zone = "Wailing Caverns", note = "Agility + Spirit melee cloak" },
            { itemID = 6465,  icon = 132940, q = 3, ease = 3, slot = "Belt",    name = "Belt of the Fang",         boss = "Lady Anacondra", zone = "Wailing Caverns", note = "Strong early Agi belt" },
        },
        ["30-44"] = {
            { itemID = 10823, icon = 135328, q = 3, ease = 1, slot = "1H Sword",name = "Vanquisher's Sword",       boss = "Amnennar (Quest)", zone = "Razorfen Downs", note = "+28 AP slow MH quest sword" },
            { itemID = 6802,  icon = 135328, q = 3, ease = 1, slot = "1H Sword",name = "Sword of Omen / Serenity", boss = "SM Quest Chain", zone = "Scarlet Monastery", note = "Guaranteed paired off-hand sword" },
            { itemID = 9394,  icon = 132624, q = 3, ease = 1, slot = "Legs",    name = "Triprunner Dungarees",     boss = "Gnomeregan Quest", zone = "Gnomeregan", note = "+18 Agi leveling pants" },
            { itemID = 7718,  icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Herod's Shoulder / Mantles", boss = "Scarlet Monastery", zone = "Scarlet Monastery", note = "Strong 35-44 DPS shoulders" },
            { itemID = 9375,  icon = 132940, q = 3, ease = 3, slot = "Hands",   name = "Expert Goldminer's / Shadowcraft", boss = "Uldaman / RFD", zone = "Uldaman", note = "Agi + weapon skill / AP boost" },
            { itemID = 10762, icon = 133131, q = 3, ease = 3, slot = "Helm",    name = "Mask of the Unforgiven / RFD Helm", boss = "Razorfen Downs", zone = "Razorfen Downs", note = "Hit/Agi transition helm" },
        },
        ["45-59"] = {
            { itemID = 17705, icon = 135328, q = 3, ease = 1, slot = "1H Sword",name = "Thrash Blade",             boss = "Princess Theradras (Quest)", zone = "Maraudon", note = "Guaranteed extra-attack proc MH BiS" },
            { itemID = 13965, icon = 133784, q = 3, ease = 2, slot = "Trinket", name = "Blackhand's Breadth",      boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "Guaranteed 2% Crit trinket" },
            { itemID = 15062, icon = 132624, q = 3, ease = 2, slot = "Legs/Hands",name = "Devilsaur Set (2pc)",    boss = "Leatherworking (Crafted)", zone = "Un'Goro Crater", note = "2% Hit + 2% Crit + AP set bonus" },
            { itemID = 11815, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Hand of Justice",          boss = "General Angerforge", zone = "Blackrock Depths", note = "2% extra swing + 20 AP" },
            { itemID = 12927, icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Truestrike Shoulders",    boss = "Pyroguard Emberseer", zone = "Upper Blackrock Spire", note = "2% Hit + 24 AP shoulders" },
            { itemID = 12940, icon = 135328, q = 3, ease = 4, slot = "1H Sword",name = "Dal'Rend's Sacred Charge", boss = "Warchief Rend Blackhand", zone = "Upper Blackrock Spire", note = "Pre-Raid BiS DW sword set" },
        },
        ["60"] = {
            { itemID = 13965, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Blackhand's Breadth",      boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Crit permanent trinket" },
            { itemID = 15062, icon = 132624, q = 3, ease = 2, slot = "Legs/Hands",name = "Devilsaur Set (2pc)",    boss = "Leatherworking (Crafted)", zone = "Un'Goro Crater", note = "2% Hit + 2% Crit + AP set bonus" },
            { itemID = 11815, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Hand of Justice",          boss = "General Angerforge", zone = "Blackrock Depths", note = "2% extra swing + 20 AP" },
            { itemID = 19325, icon = 133345, q = 4, ease = 4, slot = "Ring",    name = "Don Julio's Band",         boss = "Alterac Valley Exalted", zone = "Alterac Valley", uniqueEquippedGroup = "DonRing", note = "1% Hit + 1% Crit + 16 AP melee ring (Unique-Equipped w/ Don Rodrigo's Band)" },
            { itemID = 18404, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Onyxia Tooth Pendant",     boss = "Onyxia (Head Quest)", zone = "Onyxia's Lair", note = "1% Hit + 1% Crit + 12 Agi" },
            { itemID = 17075, icon = 135328, q = 4, ease = 5, slot = "1H Sword",name = "Vis'kag the Bloodletter",  boss = "Onyxia", zone = "Onyxia's Lair", note = "Iconic Onyxia slow 1H proc sword" },
        },
    },
    FERAL = {
        ["1-29"] = {
            { itemID = 6414,  icon = 133345, q = 3, ease = 1, slot = "Ring",    name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain", zone = "Shadowfang Keep / Stockade", note = "Str/Sta/Agi quest ring" },
            { itemID = 6473,  icon = 132624, q = 3, ease = 2, slot = "Chest",   name = "Armor of the Fang",        boss = "Lord Pythas", zone = "Wailing Caverns", note = "High Agi & Armor Feral chest" },
            { itemID = 5201,  icon = 135145, q = 3, ease = 2, slot = "2H Mace", name = "Smite's Mighty Hammer",    boss = "Mr. Smite", zone = "The Deadmines", note = "+11 Str / +4 Agi Feral stat stick" },
            { itemID = 6686,  icon = 132940, q = 3, ease = 2, slot = "Belt",    name = "Belt of the Fang",         boss = "Lady Anacondra", zone = "Wailing Caverns", note = "Core early Agi/Sta leather belt" },
            { itemID = 6449,  icon = 132624, q = 3, ease = 3, slot = "Cloak",   name = "Glowing Lizardscale Cloak", boss = "Skum", zone = "Wailing Caverns", note = "Agility Feral cloak" },
            { itemID = 6688,  icon = 133131, q = 3, ease = 3, slot = "Legs",    name = "Leggings of the Fang",     boss = "Lord Cobrahn", zone = "Wailing Caverns", note = "High early Agi/Str legs" },
        },
        ["30-44"] = {
            { itemID = 9394,  icon = 132624, q = 3, ease = 1, slot = "Legs",    name = "Triprunner Dungarees",     boss = "Gnomeregan Quest", zone = "Gnomeregan", note = "+18 Agi Feral leveling pants" },
            { itemID = 8345,  icon = 133131, q = 3, ease = 2, slot = "Helm",    name = "Wolfshead Helm",           boss = "Leatherworking (Crafted)", zone = "Tribal Leatherworking", note = "+20 Energy / +5 Rage on shift (Forever BiS!)" },
            { itemID = 9449,  icon = 135145, q = 3, ease = 2, slot = "2H Mace", name = "Manual Crowd Pummeler",    boss = "Crowd Pummeler 9-60", zone = "Gnomeregan", note = "+50% Attack Speed on-use Feral BiS" },
            { itemID = 7718,  icon = 135033, q = 3, ease = 3, slot = "Hands",   name = "Brawler Gloves / Razorfen", boss = "Scarlet Monastery / RFD", zone = "Scarlet Monastery / RFD", note = "High Agi/Str leather gloves" },
            { itemID = 10762, icon = 133345, q = 3, ease = 3, slot = "Ring",    name = "Ring of Precision / Aquamarine", boss = "Uldaman / Jewelcraft", zone = "Uldaman", note = "Agi + Sta Feral ring" },
            { itemID = 943,   icon = 135145, q = 4, ease = 4, slot = "Staff",   name = "Warden Staff",             boss = "World Drop (Lv 43+)", zone = "Azeroth / AH", note = "+260 Armor + Defense Bear Tank BiS" },
        },
        ["45-59"] = {
            { itemID = 8345,  icon = 133131, q = 3, ease = 2, slot = "Helm",    name = "Wolfshead Helm",           boss = "Leatherworking (Crafted)", zone = "Tribal Leatherworking", note = "Unmatched powershift Cat DPS helm" },
            { itemID = 15062, icon = 132624, q = 3, ease = 2, slot = "Legs/Hands",name = "Devilsaur Set (2pc)",    boss = "Leatherworking (Crafted)", zone = "Un'Goro Crater", note = "2% Hit + 2% Crit for Cat & Bear" },
            { itemID = 13965, icon = 133784, q = 3, ease = 2, slot = "Trinket", name = "Blackhand's Breadth",      boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Crit permanent trinket" },
            { itemID = 11815, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Hand of Justice",          boss = "General Angerforge", zone = "Blackrock Depths", note = "2% extra attack + 20 AP" },
            { itemID = 12927, icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Truestrike Shoulders",    boss = "Pyroguard Emberseer", zone = "Upper Blackrock Spire", note = "2% Hit + 24 AP Feral shoulders" },
            { itemID = 943,   icon = 135145, q = 4, ease = 4, slot = "Staff",   name = "Warden Staff",             boss = "World Drop (Lv 43+)", zone = "Azeroth / AH", note = "+260 Armor Bear Tank BiS" },
        },
        ["60"] = {
            { itemID = 8345,  icon = 133131, q = 3, ease = 2, slot = "Helm",    name = "Wolfshead Helm",           boss = "Leatherworking (Crafted)", zone = "Tribal Leatherworking", note = "Endgame Cat powershifting BiS" },
            { itemID = 15062, icon = 132624, q = 3, ease = 2, slot = "Legs/Hands",name = "Devilsaur Set (2pc)",    boss = "Leatherworking (Crafted)", zone = "Un'Goro Crater", note = "2% Hit + 2% Crit for Cat & Bear" },
            { itemID = 13965, icon = 133784, q = 3, ease = 2, slot = "Trinket", name = "Blackhand's Breadth",      boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Melee Crit trinket" },
            { itemID = 11815, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Hand of Justice",          boss = "General Angerforge", zone = "Blackrock Depths", note = "Cat extra swing + 20 AP" },
            { itemID = 19325, icon = 133345, q = 4, ease = 4, slot = "Ring",    name = "Don Julio's Band",         boss = "Alterac Valley Exalted", zone = "Alterac Valley", uniqueEquippedGroup = "DonRing", note = "1% Hit + 1% Crit + 16 AP Feral ring (Unique-Equipped w/ Don Rodrigo's Band)" },
            { itemID = 18404, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Onyxia Tooth Pendant",     boss = "Onyxia (Head Quest)", zone = "Onyxia's Lair", note = "1% Hit + 1% Crit + 12 Agi" },
        },
    },
    RANGED_HUNTER = {
        ["1-29"] = {
            { itemID = 6469,  icon = 135498, q = 3, ease = 2, slot = "Bow",     name = "Venomstrike",              boss = "Lord Serpentis", zone = "Wailing Caverns", note = "Top Lv20-29 bow with poison proc" },
            { itemID = 6473,  icon = 132624, q = 3, ease = 2, slot = "Chest",   name = "Armor of the Fang",        boss = "Lord Pythas", zone = "Wailing Caverns", note = "High Agi leveling armor" },
            { itemID = 6463,  icon = 133345, q = 3, ease = 2, slot = "Ring",    name = "Deep Fathom Ring",         boss = "Baron Aquanis", zone = "Blackfathom Deeps", note = "Early Agi/Sta ring" },
            { itemID = 6686,  icon = 132940, q = 3, ease = 2, slot = "Belt",    name = "Belt of the Fang",         boss = "Lady Anacondra", zone = "Wailing Caverns", note = "Core Agi leather belt" },
            { itemID = 6449,  icon = 132624, q = 3, ease = 3, slot = "Cloak",   name = "Glowing Lizardscale Cloak", boss = "Skum", zone = "Wailing Caverns", note = "Strong early Agi cloak" },
            { itemID = 6688,  icon = 132624, q = 3, ease = 3, slot = "Legs",    name = "Leggings of the Fang",     boss = "Lord Cobrahn", zone = "Wailing Caverns", note = "High early Agi legs" },
        },
        ["30-44"] = {
            { itemID = 9394,  icon = 132624, q = 3, ease = 1, slot = "Legs",    name = "Triprunner Dungarees",     boss = "Gnomeregan Quest", zone = "Gnomeregan", note = "+18 Agi quest legs" },
            { itemID = 9426,  icon = 135498, q = 3, ease = 2, slot = "Bow",     name = "Monolithic Bow / Silencer", boss = "Stranglethorn / SM", zone = "Stranglethorn Vale", note = "High slow ranged DPS" },
            { itemID = 7724,  icon = 132940, q = 3, ease = 3, slot = "Gloves",  name = "Gauntlets of Divinity / RFD Mail", boss = "Scarlet Monastery / RFD", zone = "Scarlet Monastery", note = "Agi + AP mail transition" },
            { itemID = 10758, icon = 132624, q = 3, ease = 3, slot = "Chest",   name = "RFD Mail Chest",           boss = "Mordresh Fire Eye", zone = "Razorfen Downs", note = "Strong Lv40 Mail upgrade" },
            { itemID = 7718,  icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Herod's Shoulder",        boss = "Herod", zone = "Scarlet Monastery (Armory)", note = "High AP mail shoulders" },
            { itemID = 10762, icon = 133131, q = 3, ease = 3, slot = "Helm",    name = "Raging Berserker's Helm",  boss = "Herod", zone = "Scarlet Monastery (Armory)", note = "1% Crit mail helm" },
        },
        ["45-59"] = {
            { itemID = 19107, icon = 135498, q = 3, ease = 1, slot = "Crossbow",name = "Bloodseeker",              boss = "Alterac Valley Win Quest", zone = "Alterac Valley", note = "Guaranteed huge slow Lv51 crossbow" },
            { itemID = 13965, icon = 133784, q = 3, ease = 2, slot = "Trinket", name = "Blackhand's Breadth",      boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Ranged Crit trinket" },
            { itemID = 15062, icon = 132624, q = 3, ease = 2, slot = "Legs/Hands",name = "Devilsaur Set (2pc)",    boss = "Leatherworking (Crafted)", zone = "Un'Goro Crater", note = "2% Hit + 2% Crit set" },
            { itemID = 12651, icon = 135498, q = 3, ease = 3, slot = "Crossbow",name = "Blackcrow",                boss = "Shadow Hunter Vosh'gajin", zone = "Lower Blackrock Spire", note = "1% Hit + slow Aimed Shot bow" },
            { itemID = 12927, icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Truestrike Shoulders",    boss = "Pyroguard Emberseer", zone = "Upper Blackrock Spire", note = "2% Hit + 24 AP shoulders" },
            { itemID = 18520, icon = 135328, q = 3, ease = 4, slot = "2H Sword",name = "Barbarous Blade",          boss = "King Gordok", zone = "Dire Maul North", note = "+60 AP + 1% Crit Hunter stat stick" },
        },
        ["60"] = {
            { itemID = 13965, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Blackhand's Breadth",      boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Ranged Crit trinket" },
            { itemID = 18473, icon = 133784, q = 3, ease = 2, slot = "Trinket", name = "Royal Seal of Eldre'Thalas", boss = "Dire Maul Class Book", zone = "Dire Maul", note = "+48 RAP permanent Hunter trinket" },
            { itemID = 12651, icon = 135498, q = 3, ease = 3, slot = "Crossbow",name = "Blackcrow",                boss = "Shadow Hunter Vosh'gajin", zone = "Lower Blackrock Spire", note = "1% Hit slow Aimed Shot crossbow (upgrade in Barrow Deeps / Hyjal)" },
            { itemID = 18520, icon = 135328, q = 3, ease = 3, slot = "2H Sword",name = "Barbarous Blade",          boss = "King Gordok", zone = "Dire Maul North", note = "+60 AP + 1% Crit stat stick" },
            { itemID = 18404, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Onyxia Tooth Pendant",     boss = "Onyxia (Head Quest)", zone = "Onyxia's Lair", note = "1% Hit + 1% Crit + 12 Agi" },
            { itemID = 16939, icon = 133131, q = 4, ease = 5, slot = "Helm",    name = "Dragonstalker's Helm",     boss = "Onyxia", zone = "Onyxia's Lair", note = "Tier 2 Agi + Crit + Hit Onyxia helm" },
        },
    },
    CASTER_SHADOW = {
        ["1-29"] = {
            { itemID = 6505,  icon = 135145, q = 3, ease = 1, slot = "Staff",   name = "Crescent Staff",           boss = "Leaders of the Fang (Quest)", zone = "Wailing Caverns", note = "+7 Int/+7 Spi/+7 Sta quest staff" },
            { itemID = 5208,  icon = 135468, q = 2, ease = 1, slot = "Wand",    name = "Greater Magic Wand",       boss = "Enchanting (Crafted)", zone = "Enchanting 70", note = "Huge DPS leveling wand" },
            { itemID = 6414,  icon = 133345, q = 3, ease = 1, slot = "Ring",    name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain", zone = "Shadowfang Keep / Stockade", note = "Early Sta/Int quest ring" },
            { itemID = 6320,  icon = 132624, q = 3, ease = 2, slot = "Chest",   name = "Robes of Arugal",          boss = "Archmage Arugal", zone = "Shadowfang Keep", note = "Best Lv24-35 Int/Spi cloth" },
            { itemID = 6392,  icon = 132940, q = 3, ease = 2, slot = "Belt",    name = "Belt of Arugal",           boss = "Archmage Arugal", zone = "Shadowfang Keep", note = "Top early caster belt" },
            { itemID = 6685,  icon = 135468, q = 3, ease = 3, slot = "Wand",    name = "Gravestone Scepter",       boss = "Blackfathom Deeps Quest", zone = "Blackfathom Deeps", note = "Best Lv25-38 Shadow wand" },
        },
        ["30-44"] = {
            { itemID = 10021, icon = 132624, q = 2, ease = 1, slot = "Chest",   name = "Shadoweave Robe",          boss = "Tailoring (Crafted)", zone = "Tailoring 215", note = "+21 Shadow Spell Damage" },
            { itemID = 10003, icon = 132940, q = 2, ease = 1, slot = "Hands",   name = "Shadoweave Gloves",        boss = "Tailoring (Crafted)", zone = "Tailoring 225", note = "+17 Shadow Spell Damage" },
            { itemID = 7713,  icon = 135145, q = 3, ease = 3, slot = "Staff",   name = "Illusionary Rod",          boss = "Arcanist Doan", zone = "Scarlet Monastery (Library)", note = "Top Lv34-44 Int/Spi staff" },
            { itemID = 7714,  icon = 135328, q = 3, ease = 3, slot = "1H Dagger",name = "Hypnotic Blade",          boss = "Arcanist Doan", zone = "Scarlet Monastery (Library)", note = "+9 Spell Power 1H caster dagger" },
            { itemID = 7720,  icon = 133131, q = 3, ease = 3, slot = "Helm",    name = "Whitemane's Chapeau",      boss = "High Inquisitor Whitemane", zone = "Scarlet Monastery (Cathedral)", note = "+14 Int/+14 Spi caster hat" },
            { itemID = 10762, icon = 132624, q = 3, ease = 3, slot = "Chest",   name = "Robes of the Lich",        boss = "Amnennar the Coldbringer", zone = "Razorfen Downs", note = "High Int/Spi leveling robe" },
        },
        ["45-59"] = {
            { itemID = 13968, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Eye of the Beast",         boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "Guaranteed 2% Spell Crit trinket" },
            { itemID = 14153, icon = 132624, q = 4, ease = 2, slot = "Chest",   name = "Robe of the Void",         boss = "Tailoring (Scholomance Pattern)", zone = "Scholomance", note = "+46 Shadow Damage Warlock BiS" },
            { itemID = 18407, icon = 132940, q = 3, ease = 2, slot = "Hands",   name = "Felcloth Gloves",          boss = "Tailoring (Crafted)", zone = "Tailoring 285", note = "+33 Shadow Spell Damage" },
            { itemID = 12930, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Briarwood Reed",           boss = "Jed Runewatcher", zone = "Upper Blackrock Spire", note = "+29 Spell Power pre-raid BiS" },
            { itemID = 11782, icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Boreal Mantle / Kentic Amice", boss = "Blackrock Depths", zone = "Blackrock Depths", note = "High Spell Power shoulders" },
            { itemID = 18727, icon = 133131, q = 3, ease = 4, slot = "Helm",    name = "Crimson Felt Hat",         boss = "Magistrate Barthilas", zone = "Stratholme (Undead)", note = "+30 Spell Power pre-raid helm" },
        },
        ["60"] = {
            { itemID = 13968, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Eye of the Beast",         boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Spell Crit trinket" },
            { itemID = 14153, icon = 132624, q = 4, ease = 2, slot = "Chest",   name = "Robe of the Void",         boss = "Tailoring (Crafted)", zone = "Scholomance Pattern", note = "+46 Shadow Damage BiS chest" },
            { itemID = 12930, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Briarwood Reed",           boss = "Jed Runewatcher", zone = "Upper Blackrock Spire", note = "+29 Spell Power trinket" },
            { itemID = 18727, icon = 133131, q = 3, ease = 4, slot = "Helm",    name = "Crimson Felt Hat / Crafted T1", boss = "Barthilas / Aisarra", zone = "Stratholme / Mount Hyjal", note = "+30 SP pre-raid helm (upgrade to R13 PvP / Crafted T1)" },
            { itemID = 17078, icon = 133768, q = 4, ease = 5, slot = "Cloak",   name = "Sapphiron Drape",          boss = "Onyxia", zone = "Onyxia's Lair", note = "+14 Spell Power + Int Onyxia cloak" },
            { itemID = 13964, icon = 135328, q = 3, ease = 3, slot = "1H Sword",name = "Witchblade",               boss = "Darkmaster Gandling", zone = "Scholomance", note = "+14 SP + 1% Spell Crit (upgrade in Barrow Deeps / Hyjal)" },
        },
    },
    CASTER_ELE_ARC = {
        ["1-29"] = {
            { itemID = 6505,  icon = 135145, q = 3, ease = 1, slot = "Staff",   name = "Crescent Staff",           boss = "Leaders of the Fang (Quest)", zone = "Wailing Caverns", note = "Top early Int/Spi/Sta staff" },
            { itemID = 5208,  icon = 135468, q = 2, ease = 1, slot = "Wand",    name = "Greater Magic Wand",       boss = "Enchanting (Crafted)", zone = "Enchanting 70", note = "Strong early caster wand" },
            { itemID = 6320,  icon = 132624, q = 3, ease = 2, slot = "Chest",   name = "Robes of Arugal",          boss = "Archmage Arugal", zone = "Shadowfang Keep", note = "Premier Lv24-35 caster chest" },
            { itemID = 6392,  icon = 132940, q = 3, ease = 2, slot = "Belt",    name = "Belt of Arugal",           boss = "Archmage Arugal", zone = "Shadowfang Keep", note = "High early Int/Spi belt" },
            { itemID = 6900,  icon = 133345, q = 3, ease = 3, slot = "Ring",    name = "Band of the Unicorn",      boss = "World Drop / Dungeon", zone = "Hillsbrad / SFK", note = "+Spell Power ring" },
            { itemID = 6685,  icon = 135468, q = 3, ease = 3, slot = "Wand",    name = "Gravestone Scepter",       boss = "Blackfathom Deeps Quest", zone = "Blackfathom Deeps", note = "High-DPS Lv25+ wand" },
        },
        ["30-44"] = {
            { itemID = 10042, icon = 132940, q = 3, ease = 1, slot = "Hands",   name = "Dreamweave Gloves",        boss = "Tailoring (Crafted)", zone = "Tailoring 225", note = "+18 Spell Power gloves" },
            { itemID = 10021, icon = 132624, q = 3, ease = 1, slot = "Chest",   name = "Dreamweave Vest",          boss = "Tailoring (Crafted)", zone = "Tailoring 225", note = "+18 Spell Power chest" },
            { itemID = 7713,  icon = 135145, q = 3, ease = 3, slot = "Staff",   name = "Illusionary Rod",          boss = "Arcanist Doan", zone = "Scarlet Monastery (Library)", note = "+15 Int/+10 Spi Lv34-44 staff" },
            { itemID = 7714,  icon = 135328, q = 3, ease = 3, slot = "1H Dagger",name = "Hypnotic Blade",          boss = "Arcanist Doan", zone = "Scarlet Monastery (Library)", note = "+9 Spell Power caster dagger" },
            { itemID = 7720,  icon = 133131, q = 3, ease = 3, slot = "Helm",    name = "Whitemane's Chapeau",      boss = "High Inquisitor Whitemane", zone = "Scarlet Monastery (Cathedral)", note = "+14 Int/+14 Spi caster hat" },
            { itemID = 10762, icon = 132624, q = 3, ease = 3, slot = "Chest",   name = "Robes of the Lich",        boss = "Amnennar the Coldbringer", zone = "Razorfen Downs", note = "+15 Int/+12 Spi robe" },
        },
        ["45-59"] = {
            { itemID = 13968, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Eye of the Beast",         boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "Guaranteed 2% Spell Crit trinket" },
            { itemID = 14152, icon = 132624, q = 4, ease = 2, slot = "Chest",   name = "Robe of the Archmage",     boss = "Tailoring (LBRS Pattern)", zone = "Lower Blackrock Spire", note = "+40 SP + 1% Crit + Mana restore" },
            { itemID = 12930, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Briarwood Reed",           boss = "Jed Runewatcher", zone = "Upper Blackrock Spire", note = "+29 Spell Power trinket" },
            { itemID = 11782, icon = 135033, q = 3, ease = 3, slot = "Shoulders",name = "Boreal Mantle",           boss = "Warder Stilgiss", zone = "Blackrock Depths", note = "+29 Frost/Spell Power shoulders" },
            { itemID = 18727, icon = 133131, q = 3, ease = 4, slot = "Helm",    name = "Crimson Felt Hat",         boss = "Magistrate Barthilas", zone = "Stratholme (Undead)", note = "+30 Spell Power pre-raid helm" },
            { itemID = 13170, icon = 132624, q = 3, ease = 4, slot = "Legs",    name = "Skyshroud Leggings",       boss = "Highlord Omokk", zone = "Lower Blackrock Spire", note = "+34 Spell Power BiS pre-raid legs" },
        },
        ["60"] = {
            { itemID = 13968, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Eye of the Beast",         boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Spell Crit trinket" },
            { itemID = 14152, icon = 132624, q = 4, ease = 2, slot = "Chest",   name = "Robe of the Archmage",     boss = "Tailoring (Crafted)", zone = "LBRS Pattern", note = "+40 SP + 1% Crit chest" },
            { itemID = 12930, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Briarwood Reed",           boss = "Jed Runewatcher", zone = "Upper Blackrock Spire", note = "+29 Spell Power trinket" },
            { itemID = 18727, icon = 133131, q = 3, ease = 4, slot = "Helm",    name = "Crimson Felt Hat / Crafted T1", boss = "Barthilas / Aisarra", zone = "Stratholme / Mount Hyjal", note = "+30 SP pre-raid helm (upgrade to R13 PvP / Crafted T1)" },
            { itemID = 17078, icon = 133768, q = 4, ease = 5, slot = "Cloak",   name = "Sapphiron Drape",          boss = "Onyxia", zone = "Onyxia's Lair", note = "+14 Spell Power + Int Onyxia cloak" },
            { itemID = 13964, icon = 135328, q = 3, ease = 3, slot = "1H Sword",name = "Witchblade",               boss = "Darkmaster Gandling", zone = "Scholomance", note = "+14 SP + 1% Spell Crit (upgrade in Barrow Deeps / Hyjal)" },
        },
    },
    HEALER = {
        ["1-29"] = {
            { itemID = 6505,  icon = 135145, q = 3, ease = 1, slot = "Staff",   name = "Crescent Staff",           boss = "Leaders of the Fang (Quest)", zone = "Wailing Caverns", note = "Guaranteed Int + Spirit sustain staff" },
            { itemID = 6320,  icon = 132624, q = 3, ease = 2, slot = "Chest",   name = "Robes of Arugal",          boss = "Archmage Arugal", zone = "Shadowfang Keep", note = "High Int/Spirit healing robe" },
            { itemID = 5200,  icon = 135145, q = 3, ease = 2, slot = "Staff",   name = "Emberstone Staff",         boss = "Captain Greenskin", zone = "The Deadmines", note = "Early Int + Spirit caster weapon" },
            { itemID = 6392,  icon = 132940, q = 3, ease = 2, slot = "Belt",    name = "Belt of Arugal",           boss = "Archmage Arugal", zone = "Shadowfang Keep", note = "Strong Int/Spi belt" },
            { itemID = 6414,  icon = 133345, q = 3, ease = 2, slot = "Ring",    name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain", zone = "Shadowfang Keep / Stockade", note = "Core early Int/Sta ring" },
            { itemID = 6685,  icon = 135468, q = 3, ease = 3, slot = "Wand",    name = "Cookie's Stirring Rod",    boss = "Cookie", zone = "The Deadmines", note = "Int + Spirit early wand" },
        },
        ["30-44"] = {
            { itemID = 10042, icon = 132940, q = 3, ease = 1, slot = "Hands",   name = "Dreamweave Gloves",        boss = "Tailoring (Crafted)", zone = "Tailoring 225", note = "+18 Healing/SP gloves" },
            { itemID = 7721,  icon = 133053, q = 3, ease = 3, slot = "1H Mace", name = "Hand of Righteousness",    boss = "High Inquisitor Whitemane", zone = "Scarlet Monastery (Cathedral)", note = "+16 Healing 1H mace" },
            { itemID = 7720,  icon = 133131, q = 3, ease = 3, slot = "Helm",    name = "Whitemane's Chapeau",      boss = "High Inquisitor Whitemane", zone = "Scarlet Monastery (Cathedral)", note = "+14 Int/+14 Spi healing helm" },
            { itemID = 7713,  icon = 135145, q = 3, ease = 3, slot = "Staff",   name = "Illusionary Rod",          boss = "Arcanist Doan", zone = "Scarlet Monastery (Library)", note = "High Int/Spirit healing staff" },
            { itemID = 10762, icon = 132624, q = 3, ease = 3, slot = "Chest",   name = "Robes of the Lich",        boss = "Amnennar the Coldbringer", zone = "Razorfen Downs", note = "+15 Int/+12 Spi healing robe" },
            { itemID = 7710,  icon = 133294, q = 3, ease = 3, slot = "Neck",    name = "Triune Amulet",            boss = "High Inquisitor Whitemane", zone = "Scarlet Monastery (Cathedral)", note = "Strong Int/Spi neck" },
        },
        ["45-59"] = {
            { itemID = 18470, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Royal Seal of Eldre'Thalas", boss = "Dire Maul Class Book", zone = "Dire Maul", note = "+44 Healing + MP5 quest trinket" },
            { itemID = 14154, icon = 132624, q = 4, ease = 2, slot = "Chest",   name = "Truefaith Vestments",      boss = "Tailoring (Stratholme Pattern)", zone = "Stratholme (Live)", note = "+73 Healing + MP5 pre-raid BiS" },
            { itemID = 18510, icon = 133768, q = 4, ease = 2, slot = "Cloak",   name = "Hide of the Wild",         boss = "Leatherworking (DMN Cache)", zone = "Dire Maul North", note = "+42 Healing BiS healer cloak" },
            { itemID = 12930, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Briarwood Reed",           boss = "Jed Runewatcher", zone = "Upper Blackrock Spire", note = "+29 Healing/SP trinket" },
            { itemID = 11923, icon = 133053, q = 3, ease = 3, slot = "1H Mace", name = "The Hammer of Grace",      boss = "Chest of The Seven", zone = "Blackrock Depths", note = "+31 Healing pre-raid mace" },
            { itemID = 13178, icon = 133345, q = 3, ease = 4, slot = "Ring",    name = "Rosewine Circle",          boss = "Urok Doomhowl", zone = "Lower Blackrock Spire", note = "+29 Healing + Spirit ring" },
        },
        ["60"] = {
            { itemID = 18470, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Royal Seal of Eldre'Thalas", boss = "Dire Maul Class Book", zone = "Dire Maul", note = "+44 Healing + MP5 trinket" },
            { itemID = 14154, icon = 132624, q = 4, ease = 2, slot = "Chest",   name = "Truefaith Vestments",      boss = "Tailoring (Crafted)", zone = "Stratholme Pattern", note = "+73 Healing + MP5 chest" },
            { itemID = 18510, icon = 133768, q = 4, ease = 2, slot = "Cloak",   name = "Hide of the Wild",         boss = "Leatherworking (Crafted)", zone = "Dire Maul North", note = "+42 Healing BiS cloak" },
            { itemID = 12930, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Briarwood Reed",           boss = "Jed Runewatcher", zone = "Upper Blackrock Spire", note = "+29 Healing trinket" },
            { itemID = 18727, icon = 133131, q = 3, ease = 4, slot = "Helm",    name = "Crimson Felt Hat / Crafted T1", boss = "Barthilas / Aisarra", zone = "Stratholme / Mount Hyjal", note = "Pre-raid / Crafted T1 Healer helm (upgrade in Hyjal / Barrow Deeps)" },
            { itemID = 17064, icon = 133784, q = 4, ease = 5, slot = "Trinket", name = "Shard of the Scale",       boss = "Onyxia", zone = "Onyxia's Lair", note = "+16 MP5 Onyxia Raid BiS healer trinket" },
        },
    },
}

-- Pre-index equipped itemIDs once per refresh pass (O(1) lookup across all 17 BiS slots)
local function BuildEquippedItemSet()
    local eqSet = {}
    if type(GetInventoryItemID) == "function" then
        for invSlot = 1, 19 do
            local okI, eqID = pcall(GetInventoryItemID, "player", invSlot)
            local num = okI and tonumber(eqID) or nil
            if num then
                eqSet[num] = true
            end
        end
    end
    return eqSet
end

-- Nil-safe live check whether a BiS item is already collected (Equipped, Bags, or Bank)
local function IsBisItemCollected(itemID, itemName, equippedSet, playerNameCache)
    local numID = tonumber(itemID)
    if numID then
        if type(equippedSet) == "table" then
            if equippedSet[numID] then return true, "Equipped" end
        else
            if type(IsEquippedItem) == "function" then
                local okE, eq = pcall(IsEquippedItem, numID)
                if okE and eq then return true, "Equipped" end
            end
            if type(GetInventoryItemID) == "function" then
                for invSlot = 1, 19 do
                    local okI, eqID = pcall(GetInventoryItemID, "player", invSlot)
                    if okI and tonumber(eqID) == numID then
                        return true, "Equipped"
                    end
                end
            end
        end
        if C_Item and type(C_Item.GetItemCount) == "function" then
            local okB, cnt = pcall(C_Item.GetItemCount, numID, true)
            if okB and type(cnt) == "number" and cnt > 0 then
                return true, "Bag/Bank"
            end
        elseif type(GetItemCount) == "function" then
            local okB, cnt = pcall(GetItemCount, numID, true)
            if okB and type(cnt) == "number" and cnt > 0 then
                return true, "Bag/Bank"
            end
        end
    end
    local C = NS and NS.Compat
    if C and type(C.GetOwnedItemLocation) == "function" then
        local pName = playerNameCache or ((type(C.GetPlayerName) == "function") and C.GetPlayerName() or nil)
        if pName then
            local okO, _, _, loc = pcall(C.GetOwnedItemLocation, pName, numID, itemName)
            if okO and loc then
                return true, tostring(loc)
            end
        end
    end
    return false, nil
end

function SC:BuildEquippedItemSetPublic()
    return BuildEquippedItemSet()
end

function SC:IsBisItemCollectedPublic(itemID, itemName, equippedSet, playerNameCache)
    return IsBisItemCollected(itemID, itemName, equippedSet, playerNameCache)
end

local function ResolvePlayerBracketKey()
    if SC.bracketOverride and BIS_BRACKET_LABELS[SC.bracketOverride] then
        return SC.bracketOverride, false
    end
    local lv = 60
    if UnitLevel then
        local ok, v = pcall(UnitLevel, "player")
        if ok and type(v) == "number" and v > 0 then lv = v end
    end
    if lv <= 29 then return "1-29", true end
    if lv <= 44 then return "30-44", true end
    if lv <= 59 then return "45-59", true end
    return "60", true
end

local function ResolveBisArchetype(build, pClass)
    local id = string.lower(tostring((build and build.id) or ""))
    local role = string.lower(tostring((build and build.role) or ""))
    if string.find(role, "healer", 1, true) or string.find(id, "holy", 1, true) or string.find(id, "resto", 1, true) then
        return "HEALER"
    end
    if string.find(id, "feral", 1, true) or (pClass == "DRUID" and (string.find(role, "tank", 1, true) or string.find(role, "feral", 1, true) or string.find(role, "pvp", 1, true))) then
        return "FERAL"
    end
    if string.find(role, "tank", 1, true) or string.find(id, "prot", 1, true) then
        return "TANK_PLATE"
    end
    if pClass == "HUNTER" or string.find(role, "ranged", 1, true) then
        return "RANGED_HUNTER"
    end
    if pClass == "WARLOCK" or string.find(id, "shadow", 1, true) or (pClass == "PRIEST" and string.find(role, "pvp", 1, true)) then
        return "CASTER_SHADOW"
    end
    if pClass == "MAGE" or string.find(id, "bal", 1, true) or string.find(id, "ele", 1, true) or string.find(role, "caster", 1, true) then
        return "CASTER_ELE_ARC"
    end
    if pClass == "ROGUE" or string.find(id, "fury", 1, true) then
        return "MELEE_DW"
    end
    return "MELEE_2H"
end

local ALL_17_BIS_SLOTS = {
    "Head", "Neck", "Shoulders", "Back", "Chest", "Wrist",
    "Hands", "Waist", "Legs", "Feet",
    "Ring 1", "Ring 2", "Trinket 1", "Trinket 2",
    "Main Hand", "Off Hand", "Ranged",
}

local ARCHETYPE_ROLE_FAMILY = {
    TANK_PLATE     = "PLATE_TANK",
    MELEE_2H       = "MELEE_PHYS",
    MELEE_DW       = "MELEE_PHYS",
    FERAL          = "MELEE_PHYS",
    RANGED_HUNTER  = "RANGED_HUNTER",
    CASTER_SHADOW  = "CASTER_HEALER",
    CASTER_ELE_ARC = "CASTER_HEALER",
    HEALER         = "CASTER_HEALER",
}

-- Verified WoW: Forever (1.60.1) 17-Slot Role Completion Catalog (fills all 17 gear slots across every bracket)
-- Includes minLevel so slots not yet equippable at lower character levels are clearly labeled in Full Bracket BiS.
local ROLE_17SLOT_CATALOG = {
    PLATE_TANK = {
        ["1-29"] = {
            Head      = { itemID = 6688,  icon = 133131, q = 3, ease = 3, minLevel = 22, name = "Tusken Helm",                   boss = "Lord Cobrahn / RFK",         zone = "Razorfen Kraul",       note = "Early Stamina + Armor helm (slot unlocks ~Lv 20)" },
            Neck      = { itemID = 6447,  icon = 133294, q = 2, ease = 2, minLevel = 20, name = "Thick Bronze Necklace",         boss = "Blacksmithing / Quest",      zone = "The Barrens / Redridge", note = "Early Stamina neck (slot unlocks ~Lv 20)" },
            Shoulders = { itemID = 6335,  icon = 135033, q = 3, ease = 3, minLevel = 18, name = "Commander Pauldrons",           boss = "Commander Springvale",       zone = "Shadowfang Keep",      note = "Armor + Stamina shoulders" },
            Back      = { itemID = 6449,  icon = 133768, q = 3, ease = 2, minLevel = 16, name = "Glowing Lizardscale Cloak",     boss = "Skum",                       zone = "Wailing Caverns",      note = "Strong early Armor & Stats cloak" },
            Chest     = { itemID = 10399, icon = 132624, q = 3, ease = 2, minLevel = 18, name = "Blackened Defias Armor",        boss = "Edwin VanCleef",             zone = "The Deadmines",        note = "High early Armor + Stamina chest" },
            Wrist     = { itemID = 3228,  icon = 132606, q = 2, ease = 1, minLevel = 14, name = "Jimmied Handcuffs",             boss = "Stockade / WC Quests",       zone = "Wailing Caverns",      note = "Easy quest Stamina/Armor bracers" },
            Hands     = { itemID = 6686,  icon = 132940, q = 3, ease = 2, minLevel = 18, name = "Cobrahn's Grasp",               boss = "Lord Cobrahn",               zone = "Wailing Caverns",      note = "High Armor & Stamina gloves" },
            Waist     = { itemID = 6465,  icon = 132500, q = 3, ease = 2, minLevel = 17, name = "Belt of the Fang",              boss = "Lady Anacondra",             zone = "Wailing Caverns",      note = "Early Stamina/Agility belt" },
            Legs      = { itemID = 6087,  icon = 134588, q = 3, ease = 2, minLevel = 18, name = "Chausses of Westfall",          boss = "Deadmines / WC Quest",       zone = "Westfall / Barrens",   note = "High Armor & Stamina leveling legs" },
            Feet      = { itemID = 6459,  icon = 132540, q = 3, ease = 2, minLevel = 18, name = "Savage Trodders",               boss = "Blackfathom Deeps",          zone = "Blackfathom Deeps",    note = "High Stamina & Armor tank boots" },
            ["Ring 1"]= { itemID = 6414,  icon = 133345, q = 3, ease = 1, minLevel = 18, name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain",     zone = "SFK / Stockade",       note = "Guaranteed Str & Sta quest ring" },
            ["Ring 2"]= { itemID = 6463,  icon = 133345, q = 3, ease = 2, minLevel = 22, name = "Deep Fathom Ring",              boss = "Baron Aquanis",              zone = "Blackfathom Deeps",    note = "Secondary Stamina/Stats ring" },
            ["Trinket 1"]={itemID= 19024, icon = 133784, q = 3, ease = 2, minLevel = 18, name = "Arena Grand Master / PvP Insignia", boss = "Faction PvP / STV Arena", zone = "Capital / STV",        note = "Early Stamina / CC-break trinket" },
            ["Trinket 2"]={itemID= 10645, icon = 133784, q = 2, ease = 2, minLevel = 25, name = "Gnomish / Goblin Utility Trinket",  boss = "Engineering / Quest",     zone = "Azeroth",              note = "Optional early utility slot (Lv 25+)" },
            ["Main Hand"]={itemID= 6689,  icon = 133053, q = 3, ease = 2, minLevel = 18, name = "Stinging Viper",                boss = "Lord Cobrahn",               zone = "Wailing Caverns",      note = "Fast 1H threat opener" },
            ["Off Hand"] ={itemID= 6447,  icon = 134955, q = 3, ease = 2, minLevel = 21, name = "Worn Turtle Shell Shield",      boss = "Ghamoo-ra",                  zone = "Blackfathom Deeps",    note = "High Armor & Stamina shield" },
            Ranged    = { itemID = 6469,  icon = 135498, q = 3, ease = 2, minLevel = 18, name = "Venomstrike / Pulling Bow",     boss = "Lord Serpentis / Vendor",    zone = "Wailing Caverns",      note = "Reliable ranged pulling weapon" },
        },
        ["30-44"] = {
            Head      = { itemID = 7717,  icon = 133131, q = 3, ease = 3, minLevel = 37, name = "Raging Berserker's Helm",       boss = "Herod",                      zone = "Scarlet Monastery",    note = "High Armor mail/plate transition helm" },
            Neck      = { itemID = 7710,  icon = 133294, q = 3, ease = 2, minLevel = 34, name = "Amulet of Truesight / SM Neck", boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Mid-bracket Stamina/Stats neck" },
            Shoulders = { itemID = 7718,  icon = 135033, q = 3, ease = 3, minLevel = 37, name = "Herod's Shoulder",              boss = "Herod",                      zone = "Scarlet Monastery",    note = "Strong Armor + Stamina shoulders" },
            Back      = { itemID = 10776, icon = 133768, q = 3, ease = 2, minLevel = 35, name = "Silky Spider Cape / RFD Cloak", boss = "Tuten'kash",                 zone = "Razorfen Downs",       note = "High Armor & Stamina tank cloak" },
            Chest     = { itemID = 10761, icon = 132624, q = 3, ease = 2, minLevel = 40, name = "Carapace of Tuten'kash",        boss = "Tuten'kash",                 zone = "Razorfen Downs",       note = "High Armor & Stamina plate chest" },
            Wrist     = { itemID = 9409,  icon = 132606, q = 3, ease = 2, minLevel = 38, name = "Ironaya's Bracers",             boss = "Ironaya",                    zone = "Uldaman",              note = "High Stamina & Armor bracers" },
            Hands     = { itemID = 9394,  icon = 132940, q = 3, ease = 3, minLevel = 40, name = "Stonegrip Gauntlets",           boss = "Archaedas",                  zone = "Uldaman",              note = "Plate Defense + Stamina gloves" },
            Waist     = { itemID = 10768, icon = 132500, q = 3, ease = 2, minLevel = 38, name = "Ogron's Sash / Scarlet Belt",   boss = "Scarlet Monastery / Uldaman",zone = "Scarlet Monastery",    note = "Armor + Stamina tank waist" },
            Legs      = { itemID = 10330, icon = 134588, q = 3, ease = 3, minLevel = 38, name = "Scarlet Leggings",              boss = "Herod",                      zone = "Scarlet Monastery",    note = "Strong Stamina + Armor legs" },
            Feet      = { itemID = 10332, icon = 132540, q = 3, ease = 3, minLevel = 38, name = "Scarlet Boots",                 boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Matching Armor + Stamina boots" },
            ["Ring 1"]= { itemID = 10710, icon = 133345, q = 3, ease = 2, minLevel = 37, name = "Ring of Precision / SM Ring",   boss = "Scarlet Monastery / RFD",    zone = "Scarlet Monastery",    note = "Mid-bracket Stamina ring" },
            ["Ring 2"]= { itemID = 7553,  icon = 133345, q = 3, ease = 2, minLevel = 38, name = "Band of the Unicorn / Uldaman", boss = "Uldaman Bosses",             zone = "Uldaman",              note = "Secondary Stamina/Defense ring" },
            ["Trinket 1"]={itemID= 11122, icon = 133784, q = 3, ease = 1, minLevel = 35, name = "Carrot on a Stick / PvP Trinket",boss = "Shimmering Flats Quest",    zone = "Thousand Needles",     note = "Easy quest utility trinket" },
            ["Trinket 2"]={itemID= 10725, icon = 133784, q = 3, ease = 2, minLevel = 40, name = "Gnomish Battle Chicken / Mark", boss = "Engineering / Quest",        zone = "Azeroth",              note = "Threat/utility trinket slot" },
            ["Main Hand"]={itemID= 10749, icon = 135328, q = 3, ease = 3, minLevel = 39, name = "Coldrage Dagger / Knightly Blade", boss = "Amnennar the Coldbringer",zone = "Razorfen Downs",       note = "Fast 1H threat weapon" },
            ["Off Hand"] ={itemID= 7726,  icon = 134955, q = 3, ease = 3, minLevel = 39, name = "Aegis of the Scarlet Commander",boss = "Herod / Commander",          zone = "Scarlet Monastery",    note = "Top Lv38-44 Block & Stamina shield" },
            Ranged    = { itemID = 9426,  icon = 135498, q = 3, ease = 2, minLevel = 38, name = "Monolithic Bow / Pulling Gun",  boss = "Uldaman / Engineering",      zone = "Uldaman",              note = "Ranged pulling stat stick" },
        },
        ["45-59"] = {
            Head      = { itemID = 12640, icon = 133131, q = 3, ease = 4, minLevel = 55, name = "Helm of the Executioner",       boss = "Baron Rivendare",            zone = "Stratholme (Undead)",  note = "Pre-60 Defense + Stamina plate helm" },
            Neck      = { itemID = 13091, icon = 133294, q = 3, ease = 3, minLevel = 54, name = "Medallion of Grand Marshal / Morris", boss = "World / Stratholme",   zone = "Stratholme",           note = "+7 Defense + Stamina tank neck" },
            Shoulders = { itemID = 14552, icon = 135033, q = 4, ease = 4, minLevel = 55, name = "Stockade Pauldrons",            boss = "World Drop / UBRS",          zone = "Upper Blackrock Spire",note = "+10 Defense + 20 Sta tank shoulders" },
            Back      = { itemID = 11930, icon = 133768, q = 3, ease = 3, minLevel = 54, name = "The Emperor's New Cape",        boss = "Emperor Dagran Thaurissan",  zone = "Blackrock Depths",     note = "High Armor + Stamina tank cloak" },
            Chest     = { itemID = 14624, icon = 132624, q = 3, ease = 4, minLevel = 56, name = "Deathbone Chestplate",          boss = "Scholomance Bosses",         zone = "Scholomance",          note = "High Defense + Stamina plate" },
            Wrist     = { itemID = 18754, icon = 132606, q = 3, ease = 3, minLevel = 55, name = "Fel Hardened Bracers",          boss = "Immol'thar",                 zone = "Dire Maul West",       note = "Defense + Stamina plate bracers" },
            Hands     = { itemID = 14622, icon = 132940, q = 3, ease = 4, minLevel = 56, name = "Deathbone Gauntlets",           boss = "Scholomance Bosses",         zone = "Scholomance",          note = "Defense + Stamina plate gloves" },
            Waist     = { itemID = 14620, icon = 132500, q = 3, ease = 4, minLevel = 56, name = "Deathbone Girdle",              boss = "Scholomance Bosses",         zone = "Scholomance",          note = "Defense + Stamina plate belt" },
            Legs      = { itemID = 14623, icon = 134588, q = 3, ease = 4, minLevel = 56, name = "Deathbone Legguards",           boss = "Scholomance Bosses",         zone = "Scholomance",          note = "Defense + Stamina plate legs" },
            Feet      = { itemID = 14621, icon = 132540, q = 3, ease = 4, minLevel = 56, name = "Deathbone Sabatons",            boss = "Scholomance Bosses",         zone = "Scholomance",          note = "Defense + Stamina plate boots" },
            ["Ring 1"]= { itemID = 11703, icon = 133345, q = 3, ease = 2, minLevel = 52, name = "Naglering",                     boss = "Golem Lord Argelmach",       zone = "Blackrock Depths",     note = "Defense + Stamina + thorns threat" },
            ["Ring 2"]= { itemID = 18674, icon = 133345, q = 3, ease = 3, minLevel = 55, name = "Hardened Stone Band",           boss = "Maraudon / BRD",             zone = "Blackrock Depths",     note = "Bonus Armor + Defense ring" },
            ["Trinket 1"]={itemID= 11810, icon = 133784, q = 3, ease = 3, minLevel = 52, name = "Force of Will",                 boss = "General Angerforge",         zone = "Blackrock Depths",     note = "+7 Defense + mitigation proc" },
            ["Trinket 2"]={itemID= 11811, icon = 133784, q = 3, ease = 2, minLevel = 50, name = "Smoking Heart of the Mountain", boss = "Enchanting (Crafted)",       zone = "Blackrock Depths",     note = "+150 Armor + All Resistances" },
            ["Main Hand"]={itemID= 15806, icon = 135328, q = 3, ease = 1, minLevel = 56, name = "Mirah's Song",                  boss = "Scholomance Quest",          zone = "Scholomance",          note = "Fast 1.80 1H threat sword" },
            ["Off Hand"] ={itemID= 12602, icon = 134955, q = 3, ease = 3, minLevel = 58, name = "Draconian Deflector",           boss = "General Drakkisath",         zone = "Upper Blackrock Spire",note = "Defense + Block + Fire Res shield" },
            Ranged    = { itemID = 18323, icon = 135498, q = 3, ease = 2, minLevel = 55, name = "Satyr's Bow",                   boss = "Zevrim Thornhoof",           zone = "Dire Maul East",       note = "1% Hit pulling bow" },
        },
        ["60"] = {
            Head      = { itemID = 16963, icon = 133131, q = 4, ease = 5, minLevel = 60, name = "Helm of Wrath",                 boss = "Onyxia",                     zone = "Onyxia's Lair",        note = "Tier 2 Defense + Stamina Onyxia helm" },
            Neck      = { itemID = 18404, icon = 133294, q = 4, ease = 5, minLevel = 60, name = "Onyxia Tooth Pendant",          boss = "Onyxia (Head Quest)",        zone = "Onyxia's Lair",        note = "Hit + Crit + Fire Res threat neck" },
            Shoulders = { itemID = 14552, icon = 135033, q = 4, ease = 4, minLevel = 55, name = "Stockade Pauldrons",            boss = "World Drop / UBRS",          zone = "Upper Blackrock Spire",note = "+10 Defense + 20 Sta (upgrade in Barrow Deeps / Hyjal)" },
            Back      = { itemID = 18495, icon = 133768, q = 3, ease = 3, minLevel = 60, name = "Redoubt Cloak",                 boss = "King Gordok",                zone = "Dire Maul North",      note = "+7 Defense + 15 Sta tank cloak" },
            Chest     = { itemID = 12895, icon = 132624, q = 4, ease = 4, minLevel = 60, name = "Breastplate of the Chromatic Flight", boss = "UBRS Quest / Crafted", zone = "Upper Blackrock Spire",note = "+20 Str/+30 Sta/+15 Fire Res epic chest" },
            Wrist     = { itemID = 18754, icon = 132606, q = 3, ease = 3, minLevel = 55, name = "Fel Hardened Bracers",          boss = "Immol'thar",                 zone = "Dire Maul West",       note = "Defense + Stamina plate bracers" },
            Hands     = { itemID = 12639, icon = 132940, q = 4, ease = 3, minLevel = 57, name = "Stronghold Gauntlets",          boss = "Blacksmithing (Crafted)",    zone = "Capital Forge",        note = "1% Crit + 1% Parry + Disarm Immune gauntlets" },
            Waist     = { itemID = 13142, icon = 132500, q = 3, ease = 3, minLevel = 58, name = "Brigam Girdle",                 boss = "General Drakkisath",         zone = "Upper Blackrock Spire",note = "1% Hit + 16 Sta + 15 Str tank belt" },
            Legs      = { itemID = 14623, icon = 134588, q = 3, ease = 4, minLevel = 56, name = "Deathbone Legguards",           boss = "Scholomance Bosses",         zone = "Scholomance",          note = "High Defense + Stamina legs (upgrade in Barrow Deeps / Hyjal)" },
            Feet      = { itemID = 14549, icon = 132540, q = 4, ease = 4, minLevel = 57, name = "Boots of Avoidance",            boss = "World Drop",                 zone = "Azeroth / AH",         note = "2% Dodge + 11 Defense epic plate boots" },
            ["Ring 1"]= { itemID = 18813, icon = 133345, q = 4, ease = 5, minLevel = 60, name = "Ring of Binding",               boss = "Onyxia",                     zone = "Onyxia's Lair",        note = "+10 Defense + All Resistances Onyxia ring" },
            ["Ring 2"]= { itemID = 19325, icon = 133345, q = 4, ease = 4, minLevel = 60, uniqueEquippedGroup = "DonRing", name = "Don Julio's Band",              boss = "Alterac Valley Exalted",     zone = "Alterac Valley",       note = "1% Hit + 1% Crit + 16 AP threat ring (Unique-Equipped w/ Don Rodrigo's Band)" },
            ["Trinket 1"]={itemID= 11810, icon = 133784, q = 3, ease = 3, minLevel = 55, name = "Force of Will",                 boss = "General Angerforge",         zone = "Blackrock Depths",     note = "+7 Defense + mitigation proc" },
            ["Trinket 2"]={itemID= 13966, icon = 133784, q = 3, ease = 1, minLevel = 55, name = "Mark of Tyranny",               boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire",note = "+180 Armor + 1% Dodge tank trinket" },
            ["Main Hand"]={itemID= 18348, icon = 135328, q = 4, ease = 4, minLevel = 60, name = "Quel'Serrar",                   boss = "Dire Maul Tome + Onyxia",    zone = "Dire Maul / Onyxia's Lair", note = "Premier 1H Defense + Armor tank blade" },
            ["Off Hand"] ={itemID= 12602, icon = 134955, q = 3, ease = 3, minLevel = 58, name = "Draconian Deflector",           boss = "General Drakkisath",         zone = "Upper Blackrock Spire",note = "Defense + Block + Fire Res (upgrade in Barrow Deeps / Hyjal)" },
            Ranged    = { itemID = 18323, icon = 135498, q = 3, ease = 2, minLevel = 55, name = "Satyr's Bow",                   boss = "Zevrim Thornhoof",           zone = "Dire Maul East",       note = "1% Hit tank pulling bow" },
        },
    },
    MELEE_PHYS = {
        ["1-29"] = {
            Head      = { itemID = 6688,  icon = 133131, q = 3, ease = 3, minLevel = 22, name = "Whisperwind / RFK Helm",        boss = "Charlga Razorflank",         zone = "Razorfen Kraul",       note = "Strong late-20s melee helm (Lv 22+)" },
            Neck      = { itemID = 6447,  icon = 133294, q = 2, ease = 2, minLevel = 20, name = "Bronze / Sentinel Necklace",    boss = "Quest / Crafting",           zone = "Ashenvale / Barrens",  note = "Early Agi/Str neck (Lv 20+)" },
            Shoulders = { itemID = 6597,  icon = 135033, q = 3, ease = 2, minLevel = 18, name = "Serpent's Shoulders",           boss = "Lady Anacondra",             zone = "Wailing Caverns",      note = "Strong early Agi/Sta shoulders" },
            Back      = { itemID = 6449,  icon = 133768, q = 3, ease = 2, minLevel = 16, name = "Glowing Lizardscale Cloak",     boss = "Skum",                       zone = "Wailing Caverns",      note = "Agility + Strength melee cloak" },
            Chest     = { itemID = 10399, icon = 132624, q = 3, ease = 2, minLevel = 18, name = "Blackened Defias Armor",        boss = "Edwin VanCleef",             zone = "The Deadmines",        note = "Top early Agi/Str/Sta chest" },
            Wrist     = { itemID = 3228,  icon = 132606, q = 2, ease = 1, minLevel = 15, name = "Forest Leather / Defias Bracers",boss = "Deadmines / WC",            zone = "The Deadmines",        note = "Easy early Agi/Str bracers" },
            Hands     = { itemID = 6468,  icon = 132940, q = 3, ease = 2, minLevel = 18, name = "Gloves of the Fang",            boss = "Wailing Caverns",            zone = "Wailing Caverns",      note = "Early Agi/Str melee gloves" },
            Waist     = { itemID = 6465,  icon = 132500, q = 3, ease = 2, minLevel = 17, name = "Belt of the Fang",              boss = "Lady Anacondra",             zone = "Wailing Caverns",      note = "Core early Agi belt" },
            Legs      = { itemID = 6472,  icon = 134588, q = 3, ease = 2, minLevel = 18, name = "Leggings of the Fang",          boss = "Lord Cobrahn",               zone = "Wailing Caverns",      note = "High early Agi/Str legs" },
            Feet      = { itemID = 6460,  icon = 132540, q = 3, ease = 2, minLevel = 18, name = "Footpads of the Fang",          boss = "Lord Serpentis",             zone = "Wailing Caverns",      note = "Early Agi/Sta boots" },
            ["Ring 1"]= { itemID = 6414,  icon = 133345, q = 3, ease = 1, minLevel = 18, name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain",     zone = "SFK / Stockade",       note = "Guaranteed Str/Sta/Agi quest ring" },
            ["Ring 2"]= { itemID = 6463,  icon = 133345, q = 3, ease = 2, minLevel = 22, name = "Deep Fathom Ring",              boss = "Baron Aquanis",              zone = "Blackfathom Deeps",    note = "Secondary Agi/Sta ring (Lv 22+)" },
            ["Trinket 1"]={itemID= 19024, icon = 133784, q = 3, ease = 2, minLevel = 18, name = "Arena Grand Master / PvP Insignia", boss = "Faction PvP / STV Arena", zone = "Capital / STV",        note = "Early Trinket slot (Lv 18+)" },
            ["Trinket 2"]={itemID= 10645, icon = 133784, q = 2, ease = 2, minLevel = 25, name = "Minor Recombobulator / Utility",boss = "Engineering / Quest",        zone = "Azeroth",              note = "Second trinket slot (Lv 25+)" },
            ["Main Hand"]={itemID= 6687,  icon = 132400, q = 3, ease = 2, minLevel = 24, name = "Corpsemaker / Cruel Barb",      boss = "Overlord Ramtusk / VanCleef",zone = "RFK / Deadmines",      note = "High top-end melee main hand" },
            ["Off Hand"] ={itemID= 5191,  icon = 135328, q = 3, ease = 2, minLevel = 19, name = "Cruel Barb / 2H Off-Hand Slot", boss = "Edwin VanCleef (DW Only)",   zone = "The Deadmines",        note = "Fast off-hand (or 2H weapon slot)" },
            Ranged    = { itemID = 6469,  icon = 135498, q = 3, ease = 2, minLevel = 18, name = "Venomstrike / Throwing Weapon", boss = "Lord Serpentis",             zone = "Wailing Caverns",      note = "Ranged stat / pull slot" },
        },
        ["30-44"] = {
            Head      = { itemID = 7720,  icon = 133131, q = 3, ease = 3, minLevel = 37, name = "Raging Berserker's Helm",       boss = "Herod",                      zone = "Scarlet Monastery",    note = "1% Crit + Strength helm" },
            Neck      = { itemID = 10711, icon = 133294, q = 3, ease = 2, minLevel = 35, name = "Dragon's Blood / SM Necklace",  boss = "Scarlet Monastery / Quest",  zone = "Scarlet Monastery",    note = "Mid-bracket Agi/Str neck" },
            Shoulders = { itemID = 7718,  icon = 135033, q = 3, ease = 3, minLevel = 37, name = "Herod's Shoulder",              boss = "Herod",                      zone = "Scarlet Monastery",    note = "High Strength & Crit shoulders" },
            Back      = { itemID = 10776, icon = 133768, q = 3, ease = 2, minLevel = 36, name = "Cabalist / RFD Agility Cloak",  boss = "Razorfen Downs",             zone = "Razorfen Downs",       note = "Agi/Str melee cloak" },
            Chest     = { itemID = 10328, icon = 132624, q = 3, ease = 3, minLevel = 38, name = "Scarlet Chestpiece",            boss = "Herod",                      zone = "Scarlet Monastery",    note = "Strong 35-44 Str/Agi chest" },
            Wrist     = { itemID = 10333, icon = 132606, q = 3, ease = 3, minLevel = 36, name = "Scarlet Wristguards",           boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Str/Agi melee bracers" },
            Hands     = { itemID = 9375,  icon = 132940, q = 3, ease = 3, minLevel = 38, name = "Gauntlets of Divinity / Revelosh", boss = "Scarlet Monastery / Uldaman",zone = "Uldaman",            note = "High Strength & AP gloves" },
            Waist     = { itemID = 10329, icon = 132500, q = 3, ease = 3, minLevel = 36, name = "Scarlet Belt",                  boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Str/Agi leveling belt" },
            Legs      = { itemID = 7719,  icon = 134588, q = 3, ease = 3, minLevel = 37, name = "Scarlet Leggings / Triprunner", boss = "Herod / Gnomeregan Quest",   zone = "Scarlet Monastery",    note = "Best 35-44 DPS legs" },
            Feet      = { itemID = 10332, icon = 132540, q = 3, ease = 3, minLevel = 37, name = "Scarlet Boots / Swift Boots",   boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Str/Agi melee boots" },
            ["Ring 1"]= { itemID = 10710, icon = 133345, q = 3, ease = 2, minLevel = 37, name = "Ring of Precision",             boss = "Uldaman / RFD",              zone = "Uldaman",              note = "Agi + Sta melee ring" },
            ["Ring 2"]= { itemID = 10795, icon = 133345, q = 3, ease = 2, minLevel = 40, name = "Drakeclaw Band",                boss = "Zul'Farrak / Sunken Temple", zone = "Zul'Farrak",           note = "Secondary Str/Agi ring" },
            ["Trinket 1"]={itemID= 11122, icon = 133784, q = 3, ease = 1, minLevel = 35, name = "Carrot on a Stick / PvP Trinket",boss = "Shimmering Flats Quest",    zone = "Thousand Needles",     note = "Easy quest utility trinket" },
            ["Trinket 2"]={itemID= 10725, icon = 133784, q = 3, ease = 2, minLevel = 40, name = "Gnomish Battle Chicken",        boss = "Engineering (Crafted)",      zone = "Engineering",          note = "+5% Haste squawk proc" },
            ["Main Hand"]={itemID= 6975,  icon = 132400, q = 3, ease = 1, minLevel = 30, name = "Whirlwind Axe / Vanquisher's",  boss = "Class / RFD Quest",          zone = "Stranglethorn / RFD",  note = "Guaranteed powerhouse MH" },
            ["Off Hand"] ={itemID= 6802,  icon = 135328, q = 3, ease = 1, minLevel = 34, name = "Sword of Omen / 2H Slot",       boss = "Scarlet Monastery Quest",    zone = "Scarlet Monastery",    note = "Paired DW off-hand (or 2H slot)" },
            Ranged    = { itemID = 9426,  icon = 135498, q = 3, ease = 2, minLevel = 38, name = "Monolithic Bow / Silencer",     boss = "Stranglethorn / Uldaman",    zone = "Stranglethorn Vale",   note = "Ranged pull / stat weapon" },
        },
        ["45-59"] = {
            Head      = { itemID = 13404, icon = 133131, q = 3, ease = 3, minLevel = 55, name = "Mask of the Unforgiven",        boss = "The Unforgiven",             zone = "Stratholme (Live)",    note = "2% Hit + 12 Sta pre-raid helm" },
            Neck      = { itemID = 15411, icon = 133294, q = 3, ease = 1, minLevel = 52, name = "Mark of Fordring",              boss = "In Dreams (Quest)",          zone = "Eastern Plaguelands",  note = "+26 AP + 1% Crit quest neck" },
            Shoulders = { itemID = 12927, icon = 135033, q = 3, ease = 3, minLevel = 55, name = "Truestrike Shoulders",          boss = "Pyroguard Emberseer",        zone = "Upper Blackrock Spire",note = "2% Hit + 24 AP shoulders" },
            Back      = { itemID = 13340, icon = 133768, q = 3, ease = 3, minLevel = 56, name = "Cape of the Black Baron",       boss = "Baron Rivendare",            zone = "Stratholme (Undead)",  note = "+20 AP + 15 Agi pre-raid cloak" },
            Chest     = { itemID = 11726, icon = 132624, q = 4, ease = 4, minLevel = 52, name = "Savage Gladiator Chain",        boss = "Gorosh the Dervish (Arena)", zone = "Blackrock Depths",     note = "2% Crit + massive Str/Agi chest" },
            Wrist     = { itemID = 12936, icon = 132606, q = 3, ease = 3, minLevel = 56, name = "Battleborn Armbraces",          boss = "Warchief Rend Blackhand",    zone = "Upper Blackrock Spire",note = "1% Hit + 1% Crit bracers" },
            Hands     = { itemID = 15063, icon = 132940, q = 3, ease = 2, minLevel = 53, name = "Devilsaur Gauntlets",           boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2pc Hit + Crit + AP BiS gloves" },
            Waist     = { itemID = 13959, icon = 132500, q = 3, ease = 3, minLevel = 54, name = "Omokk's Girth Restrainer",      boss = "Highlord Omokk",             zone = "Lower Blackrock Spire",note = "1% Crit + 15 Str pre-raid belt" },
            Legs      = { itemID = 15062, icon = 134588, q = 3, ease = 2, minLevel = 55, name = "Devilsaur Leggings",            boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2pc Hit + Crit + AP BiS legs" },
            Feet      = { itemID = 14616, icon = 132540, q = 3, ease = 3, minLevel = 56, name = "Bloodmail Boots / Windreaver",  boss = "Scholomance Bosses",         zone = "Scholomance",          note = "1% Hit + Str/Agi pre-raid boots" },
            ["Ring 1"]= { itemID = 17713, icon = 133345, q = 3, ease = 2, minLevel = 49, name = "Blackstone Ring",               boss = "Princess Theradras",         zone = "Maraudon",             note = "1% Hit + 20 AP pre-raid ring" },
            ["Ring 2"]= { itemID = 18500, icon = 133345, q = 3, ease = 3, minLevel = 57, name = "Tarnished Elven Ring",          boss = "Gordok Tribute",             zone = "Dire Maul North",      note = "1% Hit + 15 Agi tribute ring" },
            ["Trinket 1"]={itemID= 13965, icon = 133784, q = 3, ease = 2, minLevel = 55, name = "Blackhand's Breadth",           boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire",note = "Guaranteed 2% Melee Crit trinket" },
            ["Trinket 2"]={itemID= 11815, icon = 133784, q = 3, ease = 3, minLevel = 53, name = "Hand of Justice",               boss = "General Angerforge",         zone = "Blackrock Depths",     note = "+20 AP & 2% extra swing proc" },
            ["Main Hand"]={itemID= 17705, icon = 135328, q = 3, ease = 1, minLevel = 48, name = "Thrash Blade / Ice Barbed Spear",boss = "Maraudon / AV Quest",       zone = "Maraudon / AV",        note = "Guaranteed quest BiS weapon" },
            ["Off Hand"] ={itemID= 15806, icon = 135328, q = 3, ease = 1, minLevel = 56, name = "Mirah's Song (or 2H Slot)",     boss = "Scholomance Quest",          zone = "Scholomance",          note = "Top pre-raid DW off-hand" },
            Ranged    = { itemID = 18323, icon = 135498, q = 3, ease = 2, minLevel = 55, name = "Satyr's Bow",                   boss = "Zevrim Thornhoof",           zone = "Dire Maul East",       note = "1% Hit stat stick bow" },
        },
        ["60"] = {
            Head      = { itemID = 12640, icon = 133131, q = 4, ease = 2, minLevel = 56, name = "Lionheart Helm",                boss = "Blacksmithing (Crafted)",    zone = "Capital Forge",        note = "2% Hit + 2% Crit + 18 Str BiS helm" },
            Neck      = { itemID = 18404, icon = 133294, q = 4, ease = 5, minLevel = 60, name = "Onyxia Tooth Pendant",          boss = "Onyxia (Head Quest)",        zone = "Onyxia's Lair",        note = "1% Hit + 1% Crit + 12 Agi neck" },
            Shoulders = { itemID = 12927, icon = 135033, q = 3, ease = 3, minLevel = 55, name = "Truestrike Shoulders",          boss = "Pyroguard Emberseer",        zone = "Upper Blackrock Spire",note = "2% Hit + 24 AP raid shoulders" },
            Back      = { itemID = 13340, icon = 133768, q = 3, ease = 3, minLevel = 56, name = "Cape of the Black Baron",       boss = "Baron Rivendare",            zone = "Stratholme (Undead)",  note = "+20 AP + 15 Agi (upgrade in Barrow Deeps / Hyjal)" },
            Chest     = { itemID = 11726, icon = 132624, q = 4, ease = 4, minLevel = 52, name = "Savage Gladiator Chain",        boss = "Gorosh the Dervish (Arena)", zone = "Blackrock Depths",     note = "2% Crit + 13 Str + 14 Agi chest" },
            Wrist     = { itemID = 12936, icon = 132606, q = 3, ease = 3, minLevel = 56, name = "Battleborn Armbraces",          boss = "Warchief Rend Blackhand",    zone = "Upper Blackrock Spire",note = "1% Hit + 1% Crit melee bracers" },
            Hands     = { itemID = 15063, icon = 132940, q = 3, ease = 2, minLevel = 53, name = "Devilsaur Gauntlets",           boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2pc Hit + Crit + AP BiS gloves" },
            Waist     = { itemID = 13959, icon = 132500, q = 3, ease = 3, minLevel = 54, name = "Omokk's Girth Restrainer",      boss = "Highlord Omokk",             zone = "Lower Blackrock Spire",note = "1% Crit + 15 Str (upgrade in Barrow Deeps / Hyjal)" },
            Legs      = { itemID = 15062, icon = 134588, q = 3, ease = 2, minLevel = 55, name = "Devilsaur Leggings",            boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2% Hit + 2% Crit set legs" },
            Feet      = { itemID = 14616, icon = 132540, q = 3, ease = 3, minLevel = 56, name = "Bloodmail Boots / Windreaver",  boss = "Scholomance Bosses",         zone = "Scholomance",          note = "1% Hit + Str/Agi melee boots" },
            ["Ring 1"]= { itemID = 19325, icon = 133345, q = 4, ease = 4, minLevel = 60, uniqueEquippedGroup = "DonRing", name = "Don Julio's Band",              boss = "Alterac Valley Exalted",     zone = "Alterac Valley",       note = "1% Hit + 1% Crit + 16 AP melee ring (Unique-Equipped w/ Don Rodrigo's Band)" },
            ["Ring 2"]= { itemID = 18500, icon = 133345, q = 3, ease = 3, minLevel = 57, name = "Tarnished Elven Ring",          boss = "Gordok Tribute",             zone = "Dire Maul North",      note = "1% Hit + 15 Agi tribute ring" },
            ["Trinket 1"]={itemID= 13965, icon = 133784, q = 3, ease = 1, minLevel = 55, name = "Blackhand's Breadth",           boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire",note = "2% Melee Crit quest trinket" },
            ["Trinket 2"]={itemID= 11815, icon = 133784, q = 3, ease = 3, minLevel = 53, name = "Hand of Justice",               boss = "General Angerforge",         zone = "Blackrock Depths",     note = "+20 AP & 2% extra swing proc" },
            ["Main Hand"]={itemID= 17075, icon = 135328, q = 4, ease = 5, minLevel = 60, name = "Vis'kag / Unstoppable Force",   boss = "Onyxia / AV Exalted",        zone = "Onyxia's Lair / AV",   note = "Launch Raid / AV BiS melee weapon" },
            ["Off Hand"] ={itemID= 15806, icon = 135328, q = 3, ease = 1, minLevel = 56, name = "Mirah's Song (or 2H Slot)",     boss = "Scholomance Quest",          zone = "Scholomance",          note = "Fast 1.80 DW off-hand (upgrade in Barrow Deeps / Hyjal)" },
            Ranged    = { itemID = 12651, icon = 135498, q = 3, ease = 3, minLevel = 55, name = "Blackcrow / Satyr's Bow",       boss = "LBRS / Dire Maul East",      zone = "Lower Blackrock Spire",note = "1% Hit melee stat stick" },
        },
    },
    RANGED_HUNTER = {
        ["1-29"] = {
            Head      = { itemID = 6688,  icon = 133131, q = 3, ease = 3, minLevel = 22, name = "Whisperwind / RFK Helm",        boss = "Charlga Razorflank",         zone = "Razorfen Kraul",       note = "Early Agi/Sta helm (Lv 22+)" },
            Neck      = { itemID = 6447,  icon = 133294, q = 2, ease = 2, minLevel = 20, name = "Sentinel / Tiger Necklace",     boss = "Quest / Crafting",           zone = "Ashenvale / Barrens",  note = "Early Agi neck (Lv 20+)" },
            Shoulders = { itemID = 6597,  icon = 135033, q = 3, ease = 2, minLevel = 18, name = "Serpent's Shoulders",           boss = "Lady Anacondra",             zone = "Wailing Caverns",      note = "Strong early Agi shoulders" },
            Back      = { itemID = 6449,  icon = 133768, q = 3, ease = 2, minLevel = 16, name = "Glowing Lizardscale Cloak",     boss = "Skum",                       zone = "Wailing Caverns",      note = "High early Agi cloak" },
            Chest     = { itemID = 6473,  icon = 132624, q = 3, ease = 2, minLevel = 18, name = "Armor of the Fang",             boss = "Lord Pythas",                zone = "Wailing Caverns",      note = "High Agi leveling armor" },
            Wrist     = { itemID = 3228,  icon = 132606, q = 2, ease = 1, minLevel = 15, name = "Forest Leather Bracers",        boss = "Quest / Leatherworking",     zone = "Barrens / Westfall",   note = "Easy Agi leather bracers" },
            Hands     = { itemID = 6468,  icon = 132940, q = 3, ease = 2, minLevel = 18, name = "Gloves of the Fang",            boss = "Wailing Caverns",            zone = "Wailing Caverns",      note = "Early Agi Hunter gloves" },
            Waist     = { itemID = 6686,  icon = 132500, q = 3, ease = 2, minLevel = 17, name = "Belt of the Fang",              boss = "Lady Anacondra",             zone = "Wailing Caverns",      note = "Core Agi leather belt" },
            Legs      = { itemID = 6688,  icon = 134588, q = 3, ease = 2, minLevel = 18, name = "Leggings of the Fang",          boss = "Lord Cobrahn",               zone = "Wailing Caverns",      note = "High early Agi legs" },
            Feet      = { itemID = 6460,  icon = 132540, q = 3, ease = 2, minLevel = 18, name = "Footpads of the Fang",          boss = "Lord Serpentis",             zone = "Wailing Caverns",      note = "Early Agi Hunter boots" },
            ["Ring 1"]= { itemID = 6463,  icon = 133345, q = 3, ease = 2, minLevel = 22, name = "Deep Fathom Ring",              boss = "Baron Aquanis",              zone = "Blackfathom Deeps",    note = "Early Agi/Sta ring" },
            ["Ring 2"]= { itemID = 6414,  icon = 133345, q = 3, ease = 1, minLevel = 18, name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain",     zone = "SFK / Stockade",       note = "Quest stats ring" },
            ["Trinket 1"]={itemID= 19024, icon = 133784, q = 3, ease = 2, minLevel = 18, name = "PvP Insignia / Arena Trinket",  boss = "Faction PvP / STV Arena",    zone = "Capital / STV",        note = "Early Trinket slot (Lv 18+)" },
            ["Trinket 2"]={itemID= 10645, icon = 133784, q = 2, ease = 2, minLevel = 25, name = "Engineering Utility Trinket",   boss = "Engineering / Quest",        zone = "Azeroth",              note = "Second trinket slot (Lv 25+)" },
            ["Main Hand"]={itemID= 6685,  icon = 135328, q = 3, ease = 1, minLevel = 18, name = "Wingblade / Staff of Westfall", boss = "WC / Deadmines Quest",       zone = "Wailing Caverns",      note = "Early Agi stat stick" },
            ["Off Hand"] ={itemID= 5191,  icon = 135328, q = 3, ease = 2, minLevel = 19, name = "Cruel Barb (or 2H Stat Stick)", boss = "Edwin VanCleef",             zone = "The Deadmines",        note = "AP/Agi off-hand (or 2H slot)" },
            Ranged    = { itemID = 6469,  icon = 135498, q = 3, ease = 2, minLevel = 18, name = "Venomstrike",                   boss = "Lord Serpentis",             zone = "Wailing Caverns",      note = "Top Lv20-29 bow with poison proc" },
        },
        ["30-44"] = {
            Head      = { itemID = 10762, icon = 133131, q = 3, ease = 3, minLevel = 37, name = "Raging Berserker's Helm",       boss = "Herod",                      zone = "Scarlet Monastery",    note = "1% Crit mail helm" },
            Neck      = { itemID = 10711, icon = 133294, q = 3, ease = 2, minLevel = 35, name = "Amulet of Truesight",           boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Agi/Sta Hunter neck" },
            Shoulders = { itemID = 7718,  icon = 135033, q = 3, ease = 3, minLevel = 37, name = "Herod's Shoulder",              boss = "Herod",                      zone = "Scarlet Monastery",    note = "High AP mail shoulders" },
            Back      = { itemID = 10776, icon = 133768, q = 3, ease = 2, minLevel = 36, name = "RFD Agility Cloak",             boss = "Razorfen Downs",             zone = "Razorfen Downs",       note = "Agi Hunter cloak" },
            Chest     = { itemID = 10758, icon = 132624, q = 3, ease = 3, minLevel = 40, name = "RFD Mail Chest",                boss = "Mordresh Fire Eye",          zone = "Razorfen Downs",       note = "Strong Lv40 Mail upgrade" },
            Wrist     = { itemID = 10333, icon = 132606, q = 3, ease = 3, minLevel = 36, name = "Scarlet Wristguards",           boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Agi/Str mail bracers" },
            Hands     = { itemID = 7724,  icon = 132940, q = 3, ease = 3, minLevel = 38, name = "Gauntlets of Divinity",         boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Agi + AP mail gloves" },
            Waist     = { itemID = 10329, icon = 132500, q = 3, ease = 3, minLevel = 36, name = "Scarlet Belt",                  boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Mail Agi belt" },
            Legs      = { itemID = 9394,  icon = 134588, q = 3, ease = 1, minLevel = 32, name = "Triprunner Dungarees",          boss = "Gnomeregan Quest",           zone = "Gnomeregan",           note = "+18 Agi quest legs" },
            Feet      = { itemID = 10332, icon = 132540, q = 3, ease = 3, minLevel = 37, name = "Scarlet Boots",                 boss = "Scarlet Monastery",          zone = "Scarlet Monastery",    note = "Mail Agi boots" },
            ["Ring 1"]= { itemID = 10710, icon = 133345, q = 3, ease = 2, minLevel = 37, name = "Ring of Precision",             boss = "Uldaman",                    zone = "Uldaman",              note = "Agi + Sta Hunter ring" },
            ["Ring 2"]= { itemID = 10795, icon = 133345, q = 3, ease = 2, minLevel = 40, name = "Drakeclaw Band",                boss = "Zul'Farrak",                 zone = "Zul'Farrak",           note = "Secondary Agi ring" },
            ["Trinket 1"]={itemID= 11122, icon = 133784, q = 3, ease = 1, minLevel = 35, name = "Carrot on a Stick",             boss = "Shimmering Flats Quest",     zone = "Thousand Needles",     note = "Quest utility trinket" },
            ["Trinket 2"]={itemID= 10725, icon = 133784, q = 3, ease = 2, minLevel = 40, name = "Gnomish Battle Chicken",        boss = "Engineering (Crafted)",      zone = "Engineering",          note = "Ranged haste utility trinket" },
            ["Main Hand"]={itemID= 10823, icon = 135328, q = 3, ease = 1, minLevel = 37, name = "Vanquisher's Sword",            boss = "Amnennar (Quest)",           zone = "Razorfen Downs",       note = "+28 AP Hunter stat sword" },
            ["Off Hand"] ={itemID= 6802,  icon = 135328, q = 3, ease = 1, minLevel = 34, name = "Sword of Omen (or 2H Stick)",   boss = "Scarlet Monastery Quest",    zone = "Scarlet Monastery",    note = "Stat stick off-hand" },
            Ranged    = { itemID = 9426,  icon = 135498, q = 3, ease = 2, minLevel = 38, name = "Monolithic Bow / Silencer",     boss = "Stranglethorn / SM",         zone = "Stranglethorn Vale",   note = "High slow ranged DPS" },
        },
        ["45-59"] = {
            Head      = { itemID = 13404, icon = 133131, q = 3, ease = 3, minLevel = 55, name = "Mask of the Unforgiven",        boss = "The Unforgiven",             zone = "Stratholme (Live)",    note = "2% Hit pre-raid helm" },
            Neck      = { itemID = 15411, icon = 133294, q = 3, ease = 1, minLevel = 52, name = "Mark of Fordring",              boss = "In Dreams (Quest)",          zone = "Eastern Plaguelands",  note = "+26 AP + 1% Crit quest neck" },
            Shoulders = { itemID = 12927, icon = 135033, q = 3, ease = 3, minLevel = 55, name = "Truestrike Shoulders",          boss = "Pyroguard Emberseer",        zone = "Upper Blackrock Spire",note = "2% Hit + 24 AP shoulders" },
            Back      = { itemID = 13340, icon = 133768, q = 3, ease = 3, minLevel = 56, name = "Cape of the Black Baron",       boss = "Baron Rivendare",            zone = "Stratholme (Undead)",  note = "+20 AP + 15 Agi cloak" },
            Chest     = { itemID = 11726, icon = 132624, q = 4, ease = 4, minLevel = 52, name = "Savage Gladiator Chain",        boss = "Gorosh the Dervish",         zone = "Blackrock Depths",     note = "2% Crit + Agi mail chest" },
            Wrist     = { itemID = 13211, icon = 132606, q = 3, ease = 3, minLevel = 55, name = "Slashclaw Bracers",             boss = "Gizrul the Slavener",        zone = "Lower Blackrock Spire",note = "1% Hit + Agi mail bracers" },
            Hands     = { itemID = 15063, icon = 132940, q = 3, ease = 2, minLevel = 53, name = "Devilsaur Gauntlets",           boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2pc Hit + Crit + AP gloves" },
            Waist     = { itemID = 18393, icon = 132500, q = 3, ease = 2, minLevel = 56, name = "Warpwood Binding",              boss = "Tendris Warpwood",           zone = "Dire Maul West",       note = "High Agi + Sta Hunter belt" },
            Legs      = { itemID = 15062, icon = 134588, q = 3, ease = 2, minLevel = 55, name = "Devilsaur Leggings",            boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2pc Hit + Crit + AP legs" },
            Feet      = { itemID = 13967, icon = 132540, q = 3, ease = 3, minLevel = 56, name = "Windreaver Greaves",            boss = "Kirtonos the Herald",        zone = "Scholomance",          note = "1% Hit + 20 Agi mail boots" },
            ["Ring 1"]= { itemID = 18500, icon = 133345, q = 3, ease = 3, minLevel = 57, name = "Tarnished Elven Ring",          boss = "Gordok Tribute",             zone = "Dire Maul North",      note = "1% Hit + 15 Agi tribute ring" },
            ["Ring 2"]= { itemID = 17713, icon = 133345, q = 3, ease = 2, minLevel = 49, name = "Blackstone Ring",               boss = "Princess Theradras",         zone = "Maraudon",             note = "1% Hit + 20 AP ring" },
            ["Trinket 1"]={itemID= 13965, icon = 133784, q = 3, ease = 2, minLevel = 55, name = "Blackhand's Breadth",           boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire",note = "2% Ranged Crit trinket" },
            ["Trinket 2"]={itemID= 18473, icon = 133784, q = 3, ease = 2, minLevel = 57, name = "Royal Seal of Eldre'Thalas",    boss = "Dire Maul Class Book",       zone = "Dire Maul",            note = "+48 RAP permanent trinket" },
            ["Main Hand"]={itemID= 18520, icon = 135328, q = 3, ease = 3, minLevel = 58, name = "Barbarous Blade",               boss = "King Gordok",                zone = "Dire Maul North",      note = "+60 AP + 1% Crit stat stick" },
            ["Off Hand"] ={itemID= 18738, icon = 135328, q = 3, ease = 3, minLevel = 56, name = "Bone Slicing Hatchet (or 2H)",  boss = "Maleki the Pallid",          zone = "Stratholme (Undead)",  note = "+13 Agi DW stat stick" },
            Ranged    = { itemID = 19107, icon = 135498, q = 3, ease = 1, minLevel = 51, name = "Bloodseeker / Blackcrow",       boss = "AV Win Quest / LBRS",        zone = "Alterac Valley / LBRS",note = "High slow Aimed Shot crossbow" },
        },
        ["60"] = {
            Head      = { itemID = 16939, icon = 133131, q = 4, ease = 5, minLevel = 60, name = "Dragonstalker's Helm",          boss = "Onyxia",                     zone = "Onyxia's Lair",        note = "Tier 2 Agi + Crit + Hit Onyxia helm" },
            Neck      = { itemID = 18404, icon = 133294, q = 4, ease = 5, minLevel = 60, name = "Onyxia Tooth Pendant",          boss = "Onyxia (Head Quest)",        zone = "Onyxia's Lair",        note = "1% Hit + 1% Crit + 12 Agi" },
            Shoulders = { itemID = 12927, icon = 135033, q = 3, ease = 3, minLevel = 55, name = "Truestrike Shoulders",          boss = "Pyroguard Emberseer",        zone = "Upper Blackrock Spire",note = "2% Hit + 24 AP Hunter shoulders" },
            Back      = { itemID = 13340, icon = 133768, q = 3, ease = 3, minLevel = 56, name = "Cape of the Black Baron",       boss = "Baron Rivendare",            zone = "Stratholme (Undead)",  note = "+20 AP + 15 Agi cloak" },
            Chest     = { itemID = 11726, icon = 132624, q = 4, ease = 4, minLevel = 52, name = "Savage Gladiator Chain",        boss = "Gorosh the Dervish (Arena)", zone = "Blackrock Depths",     note = "2% Crit + Agi mail chest" },
            Wrist     = { itemID = 13211, icon = 132606, q = 3, ease = 3, minLevel = 55, name = "Slashclaw Bracers",             boss = "Gizrul the Slavener",        zone = "Lower Blackrock Spire",note = "1% Hit + Agi mail bracers" },
            Hands     = { itemID = 15063, icon = 132940, q = 3, ease = 2, minLevel = 53, name = "Devilsaur Gauntlets",           boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2pc Hit + Crit + AP gloves" },
            Waist     = { itemID = 18393, icon = 132500, q = 3, ease = 2, minLevel = 56, name = "Warpwood Binding",              boss = "Tendris Warpwood",           zone = "Dire Maul West",       note = "High Agi + Sta Hunter belt" },
            Legs      = { itemID = 15062, icon = 134588, q = 3, ease = 2, minLevel = 55, name = "Devilsaur Leggings",            boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2pc Hit + Crit + AP legs" },
            Feet      = { itemID = 13967, icon = 132540, q = 3, ease = 3, minLevel = 56, name = "Windreaver Greaves",            boss = "Kirtonos the Herald",        zone = "Scholomance",          note = "1% Hit + 20 Agi mail boots" },
            ["Ring 1"]= { itemID = 19325, icon = 133345, q = 4, ease = 4, minLevel = 60, uniqueEquippedGroup = "DonRing", name = "Don Julio's Band",              boss = "Alterac Valley Exalted",     zone = "Alterac Valley",       note = "1% Hit + 1% Crit + 16 AP ring (Unique-Equipped w/ Don Rodrigo's Band)" },
            ["Ring 2"]= { itemID = 18500, icon = 133345, q = 3, ease = 3, minLevel = 57, name = "Tarnished Elven Ring",          boss = "Gordok Tribute",             zone = "Dire Maul North",      note = "1% Hit + 15 Agi ring" },
            ["Trinket 1"]={itemID= 13965, icon = 133784, q = 3, ease = 1, minLevel = 55, name = "Blackhand's Breadth",           boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire",note = "2% Ranged Crit trinket" },
            ["Trinket 2"]={itemID= 18473, icon = 133784, q = 3, ease = 2, minLevel = 57, name = "Royal Seal of Eldre'Thalas",    boss = "Dire Maul Class Book",       zone = "Dire Maul",            note = "+48 RAP permanent trinket" },
            ["Main Hand"]={itemID= 18520, icon = 135328, q = 3, ease = 3, minLevel = 58, name = "Barbarous Blade",               boss = "King Gordok",                zone = "Dire Maul North",      note = "+60 AP + 1% Crit Hunter stat stick" },
            ["Off Hand"] ={itemID= 18738, icon = 135328, q = 3, ease = 3, minLevel = 56, name = "Bone Slicing Hatchet (or 2H)",  boss = "Maleki the Pallid",          zone = "Stratholme (Undead)",  note = "+13 Agi DW stat stick" },
            Ranged    = { itemID = 12651, icon = 135498, q = 3, ease = 3, minLevel = 55, name = "Blackcrow / Bloodseeker",       boss = "LBRS / AV Win Quest",        zone = "LBRS / Alterac Valley",note = "1% Hit slow Aimed Shot (upgrade in Barrow Deeps / Hyjal)" },
        },
    },
    CASTER_HEALER = {
        ["1-29"] = {
            Head      = { itemID = 4373,  icon = 133131, q = 2, ease = 2, minLevel = 20, name = "Shadow Goggles / Green Lens",   boss = "Engineering / Tailoring",    zone = "Capital Crafting",     note = "Early Int/Spi helm (Lv 20+)" },
            Neck      = { itemID = 6447,  icon = 133294, q = 2, ease = 2, minLevel = 20, name = "Pendant of the Agate Shield",   boss = "Quest / World Drop",         zone = "Silverpine / Westfall",note = "Early Int/Spi neck (Lv 20+)" },
            Shoulders = { itemID = 6617,  icon = 135033, q = 3, ease = 2, minLevel = 18, name = "Berylline Pads / Mantle",       boss = "Shadowfang Keep / BFD",      zone = "Shadowfang Keep",      note = "Early Int/Spi cloth shoulders" },
            Back      = { itemID = 6667,  icon = 133768, q = 3, ease = 2, minLevel = 18, name = "Engineer's Cloak / SFK Cloak",  boss = "Shadowfang Keep",            zone = "Shadowfang Keep",      note = "Int/Spi caster cloak" },
            Chest     = { itemID = 6320,  icon = 132624, q = 3, ease = 2, minLevel = 24, name = "Robes of Arugal",               boss = "Archmage Arugal",            zone = "Shadowfang Keep",      note = "Best Lv24-35 Int/Spi cloth" },
            Wrist     = { itemID = 6461,  icon = 132606, q = 2, ease = 1, minLevel = 16, name = "Crystalline Cuffs",             boss = "Blackfathom Deeps / WC",     zone = "Blackfathom Deeps",    note = "Early Int/Spi bracers" },
            Hands     = { itemID = 6615,  icon = 132940, q = 3, ease = 2, minLevel = 18, name = "Sage's Gloves / Phoenix Gloves",boss = "Tailoring / SFK",            zone = "Shadowfang Keep",      note = "Early Spell Power/Int gloves" },
            Waist     = { itemID = 6392,  icon = 132500, q = 3, ease = 2, minLevel = 24, name = "Belt of Arugal",                boss = "Archmage Arugal",            zone = "Shadowfang Keep",      note = "Top early Int/Spi belt" },
            Legs      = { itemID = 6903,  icon = 134588, q = 3, ease = 2, minLevel = 20, name = "Gaze Dreamer Pants",            boss = "Blackfathom Deeps",          zone = "Blackfathom Deeps",    note = "Strong early Int/Spi legs" },
            Feet      = { itemID = 6612,  icon = 132540, q = 3, ease = 2, minLevel = 19, name = "Spidersilk Boots",              boss = "Tailoring (Crafted)",        zone = "Tailoring 125",        note = "Int + Spirit cloth boots" },
            ["Ring 1"]= { itemID = 6414,  icon = 133345, q = 3, ease = 1, minLevel = 18, name = "Seal of Sylvanas / Seal of Wrynn", boss = "Dungeon Quest Chain",     zone = "SFK / Stockade",       note = "Early Sta/Int quest ring" },
            ["Ring 2"]= { itemID = 6900,  icon = 133345, q = 3, ease = 2, minLevel = 22, name = "Band of the Unicorn / BFD Ring",boss = "Blackfathom Deeps",          zone = "Blackfathom Deeps",    note = "Secondary Int/SP ring (Lv 22+)" },
            ["Trinket 1"]={itemID= 19024, icon = 133784, q = 3, ease = 2, minLevel = 18, name = "PvP Insignia / Arena Trinket",  boss = "Faction PvP / STV Arena",    zone = "Capital / STV",        note = "Early Trinket slot (Lv 18+)" },
            ["Trinket 2"]={itemID= 10645, icon = 133784, q = 2, ease = 2, minLevel = 25, name = "Minor Recombobulator",          boss = "Engineering (Crafted)",      zone = "Engineering 140",      note = "Mana restore trinket (Lv 25+)" },
            ["Main Hand"]={itemID= 6505,  icon = 135145, q = 3, ease = 1, minLevel = 18, name = "Crescent Staff",                boss = "Leaders of the Fang (Quest)",zone = "Wailing Caverns",      note = "+7 Int/+7 Spi/+7 Sta quest staff" },
            ["Off Hand"] ={itemID= 6898,  icon = 134955, q = 3, ease = 2, minLevel = 22, name = "Orb of Soran'ruk (or Staff)",   boss = "Blackfathom Deeps / Quest",  zone = "Blackfathom Deeps",    note = "Early Spell Power off-hand" },
            Ranged    = { itemID = 5208,  icon = 135468, q = 2, ease = 1, minLevel = 13, name = "Greater Magic Wand / Gravestone",boss = "Enchanting / BFD Quest",    zone = "Enchanting / BFD",     note = "Huge early leveling wand DPS" },
        },
        ["30-44"] = {
            Head      = { itemID = 7720,  icon = 133131, q = 3, ease = 3, minLevel = 39, name = "Whitemane's Chapeau",           boss = "High Inquisitor Whitemane",  zone = "Scarlet Monastery",    note = "+14 Int/+14 Spi caster helm" },
            Neck      = { itemID = 7710,  icon = 133294, q = 3, ease = 3, minLevel = 39, name = "Triune Amulet",                 boss = "High Inquisitor Whitemane",  zone = "Scarlet Monastery",    note = "Strong Int/Spi neck" },
            Shoulders = { itemID = 10028, icon = 135033, q = 2, ease = 1, minLevel = 38, name = "Shadoweave / Dreamweave Mantle",boss = "Tailoring (Crafted)",        zone = "Tailoring 210",        note = "Spell Power shoulders" },
            Back      = { itemID = 7709,  icon = 133768, q = 3, ease = 2, minLevel = 34, name = "Mantle / Cloak of the Lich",    boss = "Scarlet Monastery / RFD",    zone = "Scarlet Monastery",    note = "Int/Spi caster cloak" },
            Chest     = { itemID = 10021, icon = 132624, q = 3, ease = 1, minLevel = 40, name = "Dreamweave Vest / Robes of Lich",boss = "Tailoring / RFD",           zone = "Tailoring / RFD",      note = "+18 Spell Power / Healing chest" },
            Wrist     = { itemID = 9434,  icon = 132606, q = 3, ease = 2, minLevel = 38, name = "Elemental Rockridge Bracers",   boss = "Uldaman / SM",               zone = "Uldaman",              note = "Int + Spell Power bracers" },
            Hands     = { itemID = 10042, icon = 132940, q = 3, ease = 1, minLevel = 40, name = "Dreamweave Gloves",             boss = "Tailoring (Crafted)",        zone = "Tailoring 225",        note = "+18 Spell Power / Healing gloves" },
            Waist     = { itemID = 10771, icon = 132500, q = 3, ease = 3, minLevel = 39, name = "Deathmage Sash",                boss = "Mordresh Fire Eye",          zone = "Razorfen Downs",       note = "Int/Spi caster belt" },
            Legs      = { itemID = 10002, icon = 134588, q = 2, ease = 1, minLevel = 38, name = "Shadoweave / Crimson Silk Pants",boss = "Tailoring (Crafted)",       zone = "Tailoring 210",        note = "Spell Power cloth legs" },
            Feet      = { itemID = 10031, icon = 132540, q = 2, ease = 1, minLevel = 40, name = "Shadoweave / Dreamweave Boots", boss = "Tailoring (Crafted)",        zone = "Tailoring 225",        note = "Spell Power cloth boots" },
            ["Ring 1"]= { itemID = 7553,  icon = 133345, q = 3, ease = 2, minLevel = 35, name = "Band of the Unicorn",           boss = "World / SM",                 zone = "Scarlet Monastery",    note = "+Spell Power caster ring" },
            ["Ring 2"]= { itemID = 10710, icon = 133345, q = 3, ease = 2, minLevel = 38, name = "Underworld / Aquamarine Ring",  boss = "Uldaman / RFD",              zone = "Uldaman",              note = "Secondary Int/SP ring" },
            ["Trinket 1"]={itemID= 11122, icon = 133784, q = 3, ease = 1, minLevel = 35, name = "Carrot on a Stick / PvP Trinket",boss = "Shimmering Flats Quest",    zone = "Thousand Needles",     note = "Easy quest utility trinket" },
            ["Trinket 2"]={itemID= 10645, icon = 133784, q = 2, ease = 2, minLevel = 35, name = "Minor Recombobulator",          boss = "Engineering (Crafted)",      zone = "Engineering",          note = "Mana restore trinket" },
            ["Main Hand"]={itemID= 7713,  icon = 135145, q = 3, ease = 3, minLevel = 34, name = "Illusionary Rod / Hypnotic Blade",boss = "Arcanist Doan",            zone = "Scarlet Monastery",    note = "Top Lv34-44 caster weapon" },
            ["Off Hand"] ={itemID= 7685,  icon = 134955, q = 3, ease = 3, minLevel = 34, name = "Orb of the Forgotten Seer",     boss = "Scarlet Monastery (GY)",     zone = "Scarlet Monastery",    note = "+12 Spell Power off-hand" },
            Ranged    = { itemID = 11263, icon = 135468, q = 3, ease = 2, minLevel = 38, name = "Nether Force Wand / RFD Wand",  boss = "Scarlet Monastery / RFD",    zone = "Razorfen Downs",       note = "Mid-bracket caster wand" },
        },
        ["45-59"] = {
            Head      = { itemID = 18727, icon = 133131, q = 3, ease = 4, minLevel = 54, name = "Crimson Felt Hat",              boss = "Magistrate Barthilas",       zone = "Stratholme (Undead)",  note = "+30 Spell Power pre-raid helm" },
            Neck      = { itemID = 12103, icon = 133294, q = 3, ease = 3, minLevel = 55, name = "Star of Mystaria",              boss = "Balnazzar",                  zone = "Stratholme (Live)",    note = "1% Spell Hit + Int neck" },
            Shoulders = { itemID = 11782, icon = 135033, q = 3, ease = 3, minLevel = 52, name = "Boreal Mantle",                 boss = "Warder Stilgiss",            zone = "Blackrock Depths",     note = "+29 Spell Power shoulders" },
            Back      = { itemID = 13386, icon = 133768, q = 3, ease = 3, minLevel = 56, name = "Archivist Cape / Hide of Wild", boss = "Archivist Galford / LW",     zone = "Stratholme / DMN",     note = "High Spell/Healing Power cloak" },
            Chest     = { itemID = 14152, icon = 132624, q = 4, ease = 2, minLevel = 57, name = "Robe of the Archmage / Void",   boss = "Tailoring (Crafted)",        zone = "LBRS / Scholomance",   note = "+40+ SP pre-raid BiS robe" },
            Wrist     = { itemID = 11766, icon = 132606, q = 3, ease = 3, minLevel = 52, name = "Flameweave Cuffs",              boss = "Lord Incendius",             zone = "Blackrock Depths",     note = "High Spell Power bracers" },
            Hands     = { itemID = 18407, icon = 132940, q = 3, ease = 2, minLevel = 54, name = "Felcloth Gloves / Hands of Power",boss = "Tailoring / LBRS",         zone = "Winterspring / LBRS",  note = "+26-33 Spell Power gloves" },
            Waist     = { itemID = 11662, icon = 132500, q = 3, ease = 3, minLevel = 53, name = "Ban'thok Sash",                 boss = "Ok'thor the Breaker (Arena)",zone = "Blackrock Depths",     note = "1% Spell Hit + 12 SP belt" },
            Legs      = { itemID = 13170, icon = 134588, q = 3, ease = 4, minLevel = 55, name = "Skyshroud Leggings",            boss = "Highlord Omokk",             zone = "Lower Blackrock Spire",note = "+34 Spell Power pre-raid legs" },
            Feet      = { itemID = 11822, icon = 132540, q = 3, ease = 3, minLevel = 54, name = "Omnicast Boots",                boss = "Golem Lord Argelmach",       zone = "Blackrock Depths",     note = "+22 Spell Power pre-raid boots" },
            ["Ring 1"]= { itemID = 12543, icon = 133345, q = 3, ease = 1, minLevel = 52, name = "Songstone of Ironforge / Eye of Org", boss = "Princess Saved (Quest)",zone = "Blackrock Depths",    note = "+18 Spell Power quest ring" },
            ["Ring 2"]= { itemID = 13001, icon = 133345, q = 3, ease = 3, minLevel = 56, name = "Maiden's Circle / Rosewine",    boss = "World / LBRS",               zone = "Lower Blackrock Spire",note = "+18-29 SP / Healing ring" },
            ["Trinket 1"]={itemID= 13968, icon = 133784, q = 3, ease = 1, minLevel = 55, name = "Eye of the Beast / Royal Seal", boss = "UBRS / Dire Maul Quest",     zone = "UBRS / Dire Maul",     note = "2% Spell Crit / Healing trinket" },
            ["Trinket 2"]={itemID= 12930, icon = 133784, q = 3, ease = 3, minLevel = 55, name = "Briarwood Reed",                boss = "Jed Runewatcher",            zone = "Upper Blackrock Spire",note = "+29 Spell / Healing Power trinket" },
            ["Main Hand"]={itemID= 13964, icon = 135328, q = 3, ease = 3, minLevel = 56, name = "Witchblade / Hammer of Grace",  boss = "Darkmaster Gandling / BRD",  zone = "Scholomance / BRD",    note = "Pre-raid BiS 1H caster weapon" },
            ["Off Hand"] ={itemID= 11904, icon = 134955, q = 3, ease = 1, minLevel = 52, name = "Spirit of Aquementas",          boss = "Un'Goro Quest Chain",        zone = "Un'Goro Crater",       note = "Guaranteed mana-saving off-hand" },
            Ranged    = { itemID = 13938, icon = 135468, q = 3, ease = 3, minLevel = 57, name = "Bonecreeper Stylus",            boss = "Darkmaster Gandling",        zone = "Scholomance",          note = "+11 Spell Power pre-raid wand" },
        },
        ["60"] = {
            Head      = { itemID = 18727, icon = 133131, q = 3, ease = 4, minLevel = 54, name = "Crimson Felt Hat / Crafted T1",      boss = "Barthilas / Aisarra",   zone = "Stratholme / Mount Hyjal", note = "+30 SP pre-raid helm (upgrade to R13 PvP / Crafted T1)" },
            Neck      = { itemID = 12103, icon = 133294, q = 3, ease = 3, minLevel = 55, name = "Star of Mystaria / Animated Chain",  boss = "Stratholme Bosses",     zone = "Stratholme",           note = "1% Spell Hit / +33 Healing neck" },
            Shoulders = { itemID = 11782, icon = 135033, q = 3, ease = 3, minLevel = 52, name = "Boreal Mantle / Living Shoulders",   boss = "Warder Stilgiss / LW",  zone = "Blackrock Depths",     note = "+29 SP / +33 Healing (upgrade in Barrow Deeps / Hyjal)" },
            Back      = { itemID = 17078, icon = 133768, q = 4, ease = 5, minLevel = 60, name = "Sapphiron Drape / Hide of Wild",boss = "Onyxia / Leatherworking",    zone = "Onyxia's Lair / DMN",  note = "Raid BiS Spell/Healing cloak" },
            Chest     = { itemID = 14152, icon = 132624, q = 4, ease = 2, minLevel = 57, name = "Robe of the Archmage / Truefaith",boss = "Tailoring (Crafted)",      zone = "Capital Tailoring",    note = "Endgame crafted BiS chest" },
            Wrist     = { itemID = 18497, icon = 132606, q = 3, ease = 3, minLevel = 57, name = "Sublime Wristguards / Flameweave",boss = "Guard Mol'dar / BRD",      zone = "Dire Maul North",      note = "+12 SP + Int caster bracers" },
            Hands     = { itemID = 18407, icon = 132940, q = 3, ease = 2, minLevel = 54, name = "Felcloth Gloves / Hands of Power",boss = "Tailoring / LBRS",         zone = "Winterspring / LBRS",  note = "+26-33 Spell Power gloves" },
            Waist     = { itemID = 272393, icon = 132500, q = 3, ease = 3, minLevel = 58, classes = { MAGE = true, PRIEST = true, WARLOCK = true }, name = "Magician's Cord / Ban'thok Sash", boss = "Pix Xizzix (Reals) / BRD Arena", zone = "Booty Bay / Blackrock Depths", note = "Pre-Raid Waist BiS: Magician's Cord (272393, Undermine Reals) or Ban'thok Sash (11662)" },
            Legs      = { itemID = 13170, icon = 134588, q = 3, ease = 4, minLevel = 55, name = "Skyshroud Leggings",            boss = "Highlord Omokk",             zone = "Lower Blackrock Spire",note = "+34 Spell Power legs (upgrade in Barrow Deeps / Hyjal)" },
            Feet      = { itemID = 11822, icon = 132540, q = 3, ease = 3, minLevel = 54, name = "Omnicast Boots",                boss = "Golem Lord Argelmach",       zone = "Blackrock Depths",     note = "+22 Spell Power (upgrade in Barrow Deeps / Hyjal)" },
            ["Ring 1"]= { itemID = 16058, icon = 133345, q = 3, ease = 1, minLevel = 52, name = "Songstone / Fordring's Seal",   boss = "BRD / In Dreams Quest",      zone = "BRD / EPL",            note = "+18 SP / +37 Healing quest ring" },
            ["Ring 2"]= { itemID = 13178, icon = 133345, q = 3, ease = 4, minLevel = 55, name = "Rosewine Circle / Maiden's",    boss = "Urok Doomhowl / World",      zone = "Lower Blackrock Spire",note = "+29 Healing / +18 SP ring" },
            ["Trinket 1"]={itemID= 17064, icon = 133784, q = 4, ease = 5, minLevel = 60, name = "Shard of the Scale / Eye of Beast",boss = "Onyxia / UBRS Quest",     zone = "Onyxia's Lair / UBRS", note = "+16 MP5 Onyxia / 2% Spell Crit trinket" },
            ["Trinket 2"]={itemID= 12930, icon = 133784, q = 3, ease = 3, minLevel = 55, name = "Briarwood Reed",                boss = "Jed Runewatcher",            zone = "Upper Blackrock Spire",note = "+29 SP / Healing Power trinket" },
            ["Main Hand"]={itemID= 13964, icon = 135328, q = 3, ease = 3, minLevel = 56, name = "Witchblade / Hammer of Grace",  boss = "Darkmaster Gandling / BRD",  zone = "Scholomance / BRD",    note = "+14 SP + 1% Crit / +31 Healing (upgrade in Barrow Deeps / Hyjal)" },
            ["Off Hand"] ={itemID= 17067, icon = 134955, q = 4, ease = 5, minLevel = 60, name = "Ancient Cornerstone / Aquementas",boss = "Onyxia / Un'Goro Quest",   zone = "Onyxia's Lair / Un'Goro",note = "Onyxia Raid / Quest caster off-hand" },
            Ranged    = { itemID = 13938, icon = 135468, q = 3, ease = 3, minLevel = 57, name = "Bonecreeper Stylus",            boss = "Darkmaster Gandling",        zone = "Scholomance",          note = "+11 SP caster wand (upgrade in Barrow Deeps / Hyjal)" },
        },
    },
}

-- ============================================================
-- FU-036: VERIFIED WoW: FOREVER (1.60.1) PvP 17-SLOT BiS CATALOG,
-- HONOR / BG MARK / RANK / EMBOLDENED SEAL METADATA & BUY-ORDER ENGINE
-- ============================================================
-- Default recommended PvP buy order (user-overridable per spec & bracket in SavedVariables):
--   #1 Rank 2 PvP Trinket -> #2-#5 High-impact Rare Base armor (Hands/Feet/Chest/Legs) ->
--   #6-#7 Rank 10 Head/Shoulders -> #8-#13 BG Honor/Mark Jewelry & Off-pieces ->
--   #14 Trinket 2 -> #15-#17 Rank 14 Weapons
local PVP_DEFAULT_SLOT_ORDER = {
    "Trinket 1", "Hands", "Feet", "Chest", "Legs", "Head", "Shoulders",
    "Neck", "Back", "Waist", "Wrist", "Ring 1", "Ring 2", "Trinket 2",
    "Main Hand", "Off Hand", "Ranged",
}

local PVP_VALID_SLOT_SET = {}
for _, _s in ipairs(PVP_DEFAULT_SLOT_ORDER) do
    PVP_VALID_SLOT_SET[_s] = true
end

local PVP_ROLE_LABELS = {
    PLATE_TANK    = { armor = "Plate",   setRare = "Lieutenant Commander's / Champion's Plate",  mh = "High Warlord's / Grand Marshal's Blade",   oh = "High Warlord's / Grand Marshal's Aegis",      rng = "High Warlord's / Grand Marshal's Crossbow", ring1 = "Don Julio's Band",   ring1ID = 19325, wrist = "Berserker Bracers",       wristID = 19578, waist = "Highlander's / Defiler's Plate Girdle", waistID = 20041 },
    MELEE_PHYS    = { armor = "Melee",   setRare = "Lieutenant Commander's / Champion's Battlegear", mh = "High Warlord's / Grand Marshal's Greatsword", oh = "High Warlord's / Grand Marshal's Swiftblade", rng = "High Warlord's / Grand Marshal's Recurve",  ring1 = "Don Julio's Band",   ring1ID = 19325, wrist = "Berserker Bracers",       wristID = 19578, waist = "Highlander's / Defiler's Girdle",       waistID = 20041 },
    RANGED_HUNTER = { armor = "Mail",    setRare = "Lieutenant Commander's / Champion's Pursuit", mh = "High Warlord's / Grand Marshal's Claymore", oh = "High Warlord's / Grand Marshal's Stat Blade", rng = "High Warlord's / Grand Marshal's Longbow",  ring1 = "Don Julio's Band",   ring1ID = 19325, wrist = "Windtalker's / Berserker Bracers", wristID = 19582, waist = "Highlander's / Defiler's Chain Girdle", waistID = 20043 },
    CASTER_HEALER = { armor = "Caster",  setRare = "Lieutenant Commander's / Champion's Regalia",  mh = "High Warlord's / Grand Marshal's Spellblade", oh = "High Warlord's / Grand Marshal's Tome",       rng = "High Warlord's / Grand Marshal's Wand",     ring1 = "Don Rodrigo's Band", ring1ID = 21563, wrist = "Dryad's Wrist Bindings",  wristID = 19595, waist = "Highlander's / Defiler's Cloth Girdle", waistID = 20047 },
}

-- Verified 1.60.1 Class + Faction PvP Insignia IDs (Horde / Alliance)
local CLASS_PVP_INSIGNIA = {
    WARRIOR = { H = 18834, A = 18854 },
    PALADIN = { H = 18864, A = 18864 },
    HUNTER  = { H = 18846, A = 18856 },
    ROGUE   = { H = 18849, A = 18857 },
    PRIEST  = { H = 18851, A = 18862 },
    SHAMAN  = { H = 18845, A = 18845 },
    MAGE    = { H = 18850, A = 18859 },
    WARLOCK = { H = 18852, A = 18858 },
    DRUID   = { H = 18853, A = 18863 },
}

local function GetClassFactionInsigniaID(clsTag)
    local isAlly = false
    if UnitFactionGroup then
        local okF, fac = pcall(UnitFactionGroup, "player")
        if okF and fac == "Alliance" then isAlly = true end
    end
    local pair = CLASS_PVP_INSIGNIA[clsTag]
    if pair then
        return isAlly and pair.A or pair.H, isAlly and "A" or "H"
    end
    return isAlly and 18854 or 18834, isAlly and "A" or "H"
end

local _pvpBracketMapCache = {}

local function BuildPvPBracketSlotMap(roleFam, brKey, pClassOpt)
    local clsTag = (type(pClassOpt) == "string" and pClassOpt ~= "") and string.upper(pClassOpt) or "ANY"
    local insigID, facKey = GetClassFactionInsigniaID(clsTag)
    local cacheKey = tostring(roleFam) .. "::" .. tostring(brKey) .. "::" .. clsTag .. "::" .. facKey
    if _pvpBracketMapCache[cacheKey] then
        return _pvpBracketMapCache[cacheKey]
    end
    local rl = PVP_ROLE_LABELS[roleFam] or PVP_ROLE_LABELS.MELEE_PHYS
    local baseRoleTbl = ROLE_17SLOT_CATALOG[roleFam] or ROLE_17SLOT_CATALOG.MELEE_PHYS
    local baseMap = (type(baseRoleTbl) == "table" and baseRoleTbl[brKey]) or (type(baseRoleTbl) == "table" and baseRoleTbl["60"]) or {}
    local isCasterOrHealer = (roleFam == "CASTER_HEALER")
    local out = {}

    if brKey == "60" then
        out["Trinket 1"] = {
            itemID = insigID, icon = 133784, q = 3, ease = 1, minLevel = 18, pvpMode = true,
            pvpRank = 2, honorCost = 2500, marksText = "None",
            upgradePath = "Rank 2 Rare Class-Specific CC-Break Trinket (Mandatory PvP #1 Buy)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = (facKey == "A") and "Insignia of the Alliance" or "Insignia of the Horde", boss = "Rank 2 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "Instant CC break -- #1 mandatory PvP purchase for every class",
        }
        out["Hands"] = {
            itemID = 16484, icon = 132940, q = 3, ease = 2, minLevel = 60, pvpMode = true,
            pvpRank = 7, honorCost = 4500, marksText = "10 WSG / AB Marks",
            upgradePath = "Rank 7 Rare Base -> Rank 12 Epic via Emboldened Seal (7,500 Honor + 20 AB/DSI)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = "Knight-Lieutenant's / Blood Guard's Hands (" .. rl.armor .. ")", boss = "Rank 7 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "High Stamina + spec PvP bonus; upgradeable to Epic with Rank 12 Emboldened Seal",
        }
        out["Feet"] = {
            itemID = 16483, icon = 132540, q = 3, ease = 2, minLevel = 60, pvpMode = true,
            pvpRank = 7, honorCost = 4500, marksText = "10 WSG / AB Marks",
            upgradePath = "Rank 7 Rare Base -> Rank 12 Epic via Emboldened Seal (7,500 Honor + 20 AB/DSI)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = "Knight-Lieutenant's / Blood Guard's Boots (" .. rl.armor .. ")", boss = "Rank 7 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "2pc PvP set stamina/stat bonus with Hands; upgradeable via Rank 12 Emboldened Seal",
        }
        out["Chest"] = {
            itemID = 16491, icon = 132624, q = 3, ease = 3, minLevel = 60, pvpMode = true,
            pvpRank = 8, honorCost = 6000, marksText = "15 AB / Darkspear Islands Marks",
            upgradePath = "Rank 8 Rare Base -> Rank 13 Epic via Emboldened Seal (10,000 Honor + 20 AV/DSI)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = "Knight-Captain's / Legionnaire's Chest (" .. rl.armor .. ")", boss = "Rank 8 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "Massive Stamina & survivability core; upgradeable via Rank 13 Emboldened Seal",
        }
        out["Legs"] = {
            itemID = 16490, icon = 134588, q = 3, ease = 3, minLevel = 60, pvpMode = true,
            pvpRank = 8, honorCost = 6000, marksText = "15 AB / Darkspear Islands Marks",
            upgradePath = "Rank 8 Rare Base -> Rank 12 Epic via Emboldened Seal (9,000 Honor + 20 AB/DSI)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = "Knight-Captain's / Legionnaire's Legs (" .. rl.armor .. ")", boss = "Rank 8 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "4pc PvP cooldown/utility bonus; upgradeable via Rank 12 Emboldened Seal",
        }
        out["Head"] = {
            itemID = 16503, icon = 133131, q = 3, ease = 4, minLevel = 60, pvpMode = true,
            pvpRank = 10, honorCost = 7000, marksText = "20 WSG / Darkspear Islands Marks",
            upgradePath = "Rank 10 Rare Base -> Rank 13 Epic via Emboldened Seal (11,000 Honor + 20 WSG/DSI)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = "Lt. Commander's / Champion's Helm (" .. rl.armor .. ")", boss = "Rank 10 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "Top Stamina + Crit PvP helm; upgradeable via Rank 13 Emboldened Seal",
        }
        out["Shoulders"] = {
            itemID = 16507, icon = 135033, q = 3, ease = 4, minLevel = 60, pvpMode = true,
            pvpRank = 10, honorCost = 6500, marksText = "15 AB / Darkspear Islands Marks",
            upgradePath = "Rank 10 Rare Base -> Rank 13 Epic via Emboldened Seal (10,000 Honor + 20 AB/DSI)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = "Lt. Commander's / Champion's Shoulders (" .. rl.armor .. ")", boss = "Rank 10 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "Completes 6pc PvP bonus; upgradeable via Rank 13 Emboldened Seal",
        }
        out["Neck"] = isCasterOrHealer and {
            itemID = 18691, icon = 133294, q = 3, ease = 3, minLevel = 58, pvpMode = true,
            pvpRank = 0, honorCost = 0, marksText = "Scholomance / Stratholme",
            upgradePath = "Dark Advisor's Pendant (18691) / Star of Mystaria (12103) -> Phase 1 Raid",
            vendorName = "Darkmaster Gandling / Balnazzar", vendorZone = "Scholomance / Stratholme",
            name = "Dark Advisor's Pendant / Star of Mystaria", boss = "Scholomance / Stratholme", zone = "Scholomance / Stratholme",
            note = "High Stamina + Spell Power / Spell Hit PvP caster neck (never melee Scout's Medallion!)",
        } or {
            itemID = 18404, icon = 133294, q = 4, ease = 4, minLevel = 60, pvpMode = true,
            pvpRank = 0, honorCost = 0, marksText = "Onyxia Head Quest (or WSG Medallion)",
            upgradePath = "Scout's/Sentinel's Medallion (19534) -> Onyxia Tooth Pendant (18404)",
            vendorName = "Onyxia Quest / WSG Outfitter", vendorZone = "Onyxia's Lair / Capital",
            name = "Onyxia Tooth Pendant / WSG Medallion", boss = "Onyxia Quest / WSG", zone = "Onyxia's Lair / WSG Hub",
            note = "+1% Hit + +1% Crit + Stamina physical PvP BiS neck",
        }
        out["Back"] = isCasterOrHealer and {
            itemID = 17078, icon = 133768, q = 4, ease = 4, minLevel = 60, pvpMode = true,
            pvpRank = 0, honorCost = 0, marksText = "Onyxia / Dire Maul LW",
            upgradePath = "Archivist Cape (13386) / Hide of the Wild (18510) -> Sapphiron Drape (17078)",
            vendorName = "Onyxia / Leatherworking", vendorZone = "Onyxia's Lair / Dire Maul North",
            name = "Sapphiron Drape / Hide of the Wild", boss = "Onyxia / Leatherworking", zone = "Onyxia's Lair / DMN",
            note = "Premier Spell Power / Healing + Stamina PvP cloak (never melee Cloak of Honor Guard!)",
        } or {
            itemID = 20073, icon = 133768, q = 3, ease = 2, minLevel = 58, pvpMode = true,
            pvpRank = 3, honorCost = 3500, marksText = "10 AB / Darkspear Islands Marks",
            upgradePath = "Rank 3 / AB Honored Honor & Mark Reward",
            vendorName = "AB / PvP Quartermaster", vendorZone = "Arathi Highlands / Capital PvP Hall",
            name = "Cloak of the Honor Guard / Sergeant's Cloak", boss = "Arathi Basin / Rank 3 Vendor", zone = "Arathi Highlands / Capital",
            note = "High Stamina + physical survivability PvP cloak",
        }
        out["Waist"] = {
            itemID = rl.waistID, icon = 132500, q = 3, ease = 3, minLevel = 58, pvpMode = true,
            pvpRank = 0, honorCost = 4500, marksText = "15 AB Marks",
            upgradePath = "Arathi Basin Honored Honor & Mark Reward",
            vendorName = "AB Quartermaster (Rutherford / Samuel)", vendorZone = "Arathi Highlands (AB Hub)",
            name = rl.waist, boss = "Arathi Basin Quartermaster", zone = "Arathi Highlands (AB Hub)",
            note = "High Stamina + Crit PvP belt",
        }
        out["Wrist"] = {
            itemID = rl.wristID, icon = 132606, q = 4, ease = 4, minLevel = 60, pvpMode = true,
            pvpRank = 0, honorCost = 5000, marksText = "15 WSG Marks",
            upgradePath = "Warsong Gulch Exalted Epic Honor & Mark Reward",
            vendorName = "WSG Outfitter (Kelm Hargunth / Illiyana)", vendorZone = "Ashenvale / Northern Barrens",
            name = rl.wrist, boss = "Warsong Gulch Exalted", zone = "Ashenvale / Barrens BG Hub",
            note = "BiS Epic Stamina + combat stat PvP bracers",
        }
        out["Ring 1"] = {
            itemID = rl.ring1ID, icon = 133345, q = 4, ease = 4, minLevel = 60, pvpMode = true,
            uniqueEquippedGroup = "DonRing",
            allClasses = (rl.ring1ID == 21563) and true or nil,
            pvpRank = 0, honorCost = 5000, marksText = "15 AV Marks",
            upgradePath = "Alterac Valley Exalted Epic Reward",
            vendorName = "AV Quartermaster (Jekyll / Gaelden)", vendorZone = "Alterac Valley Entrance",
            name = rl.ring1, boss = "Alterac Valley Exalted", zone = "Hillsbrad / Alterac Valley",
            note = (rl.ring1ID == 21563)
                and "Usable by ALL classes; Unique-Equipped with Don Julio's Band (Dec 2, 2026)"
                or "Top Stamina + Crit/Hit Epic PvP ring (Unique-Equipped with Don Rodrigo's Band)",
        }
        out["Ring 2"] = isCasterOrHealer and {
            itemID = (facKey == "A") and 19522 or 19518, icon = 133345, q = 3, ease = 3, minLevel = 58, pvpMode = true,
            pvpRank = 0, honorCost = 4000, marksText = "15 WSG Marks",
            upgradePath = "Warsong Gulch Revered Caster Ring",
            vendorName = "WSG Outfitter (Kelm Hargunth / Illiyana)", vendorZone = "Ashenvale / Northern Barrens",
            name = (facKey == "A") and "Lorekeeper's Ring (Lv 58)" or "Advisor's Ring (Lv 58)", boss = "Warsong Gulch Quartermaster", zone = "Ashenvale / Barrens BG Hub",
            note = "Spell Power + Stamina + MP5 secondary PvP caster ring",
        } or {
            itemID = 19514, icon = 133345, q = 3, ease = 3, minLevel = 58, pvpMode = true,
            pvpRank = 0, honorCost = 4000, marksText = "15 WSG Marks",
            upgradePath = "Warsong Gulch Revered Honor & Mark Reward",
            vendorName = "WSG Outfitter (Kelm Hargunth / Illiyana)", vendorZone = "Ashenvale / Northern Barrens",
            name = "Legionnaire's / Protector's Band (Lv 58)", boss = "Warsong Gulch Quartermaster", zone = "Ashenvale / Barrens BG Hub",
            note = "Stamina + Hit/AP secondary physical PvP ring",
        }
        out["Trinket 2"] = isCasterOrHealer and {
            itemID = (facKey == "A") and 20071 or 20072, icon = 133784, q = 3, ease = 3, minLevel = 58, pvpMode = true,
            pvpRank = 0, honorCost = 3500, marksText = "15 AB Marks (or Tidal Charm 1404)",
            upgradePath = "Defiler's/Arathor Talisman (20072/20071) / Tidal Charm (1404) / Eye of the Beast (13968)",
            vendorName = "AB Quartermaster / Prince Nazjak", vendorZone = "Arathi Highlands",
            name = (facKey == "A") and "Talisman of Arathor / Tidal Charm" or "Defiler's Talisman / Tidal Charm", boss = "AB Exalted / Rare", zone = "Arathi Highlands",
            note = "On-use shield absorb or Tidal Charm (1404) 3s stun for PvP burst/survival",
        } or {
            itemID = 11815, icon = 133784, q = 3, ease = 3, minLevel = 55, pvpMode = true,
            pvpRank = 0, honorCost = 0, marksText = "BRD / Rare / Sunken Temple",
            upgradePath = "Hand of Justice (11815) / Tidal Charm (1404) / Diamond Flask (20130)",
            vendorName = "Emperor Dagran Thaurissan / Prince Nazjak", vendorZone = "Blackrock Depths / Arathi Highlands",
            name = "Hand of Justice / Tidal Charm", boss = "BRD / Prince Nazjak", zone = "Blackrock Depths / Arathi",
            note = "Extra-attack burst proc (HoJ) or Tidal Charm (1404) 3s PvP stun",
        }
        out["Main Hand"] = {
            itemID = 18876, icon = 135328, q = 4, ease = 5, minLevel = 60, pvpMode = true,
            pvpRank = 14, honorCost = 12000, marksText = "30 WSG / AB / AV / DSI Marks",
            upgradePath = "Rank 14 Epic PvP Weapon (Endgame Pinnacle)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = rl.mh, boss = "Rank 14 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "Premier Rank 14 burst/survivability PvP weapon",
        }
        out["Off Hand"] = {
            itemID = 18825, icon = 134955, q = 4, ease = 5, minLevel = 60, pvpMode = true,
            pvpRank = 14, honorCost = 8000, marksText = "20 AB / AV / DSI Marks",
            upgradePath = "Rank 14 Epic PvP Off-Hand / Shield",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = rl.oh, boss = "Rank 14 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "Rank 14 off-hand / shield (or 2H slot)",
        }
        out["Ranged"] = {
            itemID = 18833, icon = 135498, q = 4, ease = 5, minLevel = 60, pvpMode = true,
            pvpRank = 14, honorCost = 7500, marksText = "20 WSG / Darkspear Islands Marks",
            upgradePath = "Rank 14 Epic PvP Ranged / Wand",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = rl.rng, boss = "Rank 14 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "Rank 14 Stamina + burst ranged/wand slot",
        }
        -- v1.61.21: Verified 9-Class WoW: Forever 1.60.1 Recalculated 17-Slot PvP BiS (Zero Unusable Items, Zero 404 Helms)
        if clsTag == "WARLOCK" then
            out["Head"] = {
                itemID = 16503, icon = 133131, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 10, honorCost = 7000, marksText = "20 WSG / DSI Marks (or Crafted T1)",
                upgradePath = "Champion's/Lt. Commander's Dreadweave -> Warlord's/Field Marshal's or Demonheart Cowl (Aisarra)",
                vendorName = "Capital PvP Quartermaster / Aisarra Nightmeadow", vendorZone = "Capital PvP Hall / Mount Hyjal",
                name = "Warlord's/Field Marshal's Dreadweave Helm", boss = "Rank 10-13 PvP / Crafted T1", zone = "Capital PvP Hall / Mount Hyjal",
                note = "Massive Stamina (15 HP/Stam) + Spell Crit (Pandemic 2.0x DoTs) + Spell Power",
            }
            out["Shoulders"] = {
                itemID = 16507, icon = 135033, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 10, honorCost = 6500, marksText = "15 AB / DSI Marks (or Crafted T1)",
                upgradePath = "Champion's/Lt. Commander's -> Warlord's/Marshal's Dreadweave or Demonheart Spaulders (Aisarra)",
                vendorName = "Capital PvP Quartermaster / Aisarra Nightmeadow", vendorZone = "Capital PvP Hall / Mount Hyjal",
                name = "Warlord's/Marshal's Dreadweave or Demonheart Spaulders", boss = "Rank 10-13 PvP / Crafted T1", zone = "Capital PvP Hall / Mount Hyjal",
                note = "High Stamina + Shadow Power + 6pc PvP bonus (or Crafted T1 Demonheart)",
            }
            out["Chest"] = {
                itemID = 16491, icon = 132624, q = 4, ease = 3, minLevel = 60, pvpMode = true,
                pvpRank = 8, honorCost = 6000, marksText = "15 AB / DSI Marks",
                upgradePath = "Legionnaire's/Knight-Captain's -> Warlord's/Field Marshal's Dreadweave Robe",
                vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
                name = "Warlord's/Field Marshal's Dreadweave Robe", boss = "Rank 8-13 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
                note = "Core Stamina (19.17-21.56 EHP/Stam) + Spell Crit + Armor PvP chest",
            }
            out["Hands"] = {
                itemID = 16484, icon = 132940, q = 4, ease = 2, minLevel = 60, pvpMode = true,
                pvpRank = 7, honorCost = 4500, marksText = "10 WSG / AB Marks (or Crafted T1)",
                upgradePath = "Blood Guard's/Knight-Lt.'s -> General's/Marshal's Dreadweave or Demonheart Gloves",
                vendorName = "Capital PvP Quartermaster / Aisarra Nightmeadow", vendorZone = "Capital PvP Hall / Mount Hyjal",
                name = "General's/Marshal's Dreadweave or Demonheart Gloves", boss = "Rank 7-12 PvP / Crafted T1", zone = "Capital PvP Hall / Mount Hyjal",
                note = "High Stamina + Spell Crit + Immolate/DoT PvP bonus",
            }
            out["Waist"] = {
                itemID = 272393, icon = 132500, q = 3, ease = 2, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "Undermine Reals (or 15 AB Marks)",
                upgradePath = "Magician's Cord (272393, Pix Xizzix) / Defiler's-Highlander's Cloth Girdle (20163/20047)",
                vendorName = "Pix Xizzix / AB Quartermaster", vendorZone = "Booty Bay / Arathi Highlands",
                name = "Magician's Cord (Reals) / AB Cloth Girdle", boss = "Pix Xizzix / AB Quartermaster", zone = "Booty Bay / Arathi Highlands",
                note = "Top Spell Crit (Pandemic 2.0x) + Stamina PvP waist",
            }
            out["Legs"] = {
                itemID = 16490, icon = 134588, q = 4, ease = 3, minLevel = 60, pvpMode = true,
                pvpRank = 8, honorCost = 6000, marksText = "15 AB / DSI Marks (or Crafted T1)",
                upgradePath = "Legionnaire's/Knight-Captain's -> General's/Marshal's Dreadweave or Demonheart Leggings",
                vendorName = "Capital PvP Quartermaster / Aisarra Nightmeadow", vendorZone = "Capital PvP Hall / Mount Hyjal",
                name = "General's/Marshal's Dreadweave or Demonheart Leggings", boss = "Rank 8-12 PvP / Crafted T1", zone = "Capital PvP Hall / Mount Hyjal",
                note = "Massive Stamina + Spell Power + 4pc PvP cooldown bonus",
            }
            out["Feet"] = {
                itemID = 16483, icon = 132540, q = 4, ease = 2, minLevel = 60, pvpMode = true,
                pvpRank = 7, honorCost = 4500, marksText = "10 WSG / AB Marks",
                upgradePath = "Blood Guard's/Knight-Lt.'s -> General's/Marshal's Dreadweave Boots (+ Minor Speed)",
                vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
                name = "General's/Marshal's Dreadweave Boots (+ Minor Speed)", boss = "Rank 7-12 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
                note = "High Stamina + 2pc PvP bonus; ALWAYS enchant Minor Speed for CoEx kiting",
            }
            out["Trinket 2"] = {
                itemID = 13968, icon = 133784, q = 3, ease = 2, minLevel = 55, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "UBRS Quest / Rare / AB",
                upgradePath = "Eye of the Beast (13968) / Tidal Charm (1404) / Defiler's-Arathor Talisman",
                vendorName = "General Drakkisath Quest / Prince Nazjak", vendorZone = "UBRS / Arathi Highlands",
                name = "Eye of the Beast / Tidal Charm / AB Talisman", boss = "UBRS Quest / Prince Nazjak", zone = "Upper Blackrock Spire / Arathi",
                note = "+2% Spell Crit scales Pandemic 2.0x DoTs; swap Tidal Charm (1404) in 1v1/WPvP",
            }
            out["Main Hand"] = {
                itemID = (facKey == "A") and 23451 or 23466, icon = 135328, q = 4, ease = 5, minLevel = 60, pvpMode = true,
                pvpRank = 14, honorCost = 12000, marksText = "R14 / AB Exalted / Scholomance",
                upgradePath = "Witchblade (13964) / Mindfang-Sageclaw (20214/20070) -> HWL Spellblade (23466) / GM Mageblade (23451)",
                vendorName = "Rank 14 Quartermaster / AB Exalted", vendorZone = "Capital PvP Hall / Arathi Highlands",
                name = (facKey == "A") and "Grand Marshal's Mageblade / Sageclaw" or "High Warlord's Spellblade / Mindfang", boss = "Rank 14 / AB Exalted", zone = "Capital / Arathi Highlands",
                note = "Pair 1H Spellblade w/ Tome of Shadow Force (19309), or 2H Staff",
            }
            out["Off Hand"] = {
                itemID = 19309, icon = 134955, q = 4, ease = 3, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AV Marks (Exalted)",
                upgradePath = "Tome of Shadow Force (19309, AV Exalted -- +34 Shadow Power + Stamina)",
                vendorName = "AV Quartermaster (Jekyll / Gaelden)", vendorZone = "Alterac Valley Entrance",
                name = "Tome of Shadow Force", boss = "Alterac Valley Exalted", zone = "Alterac Valley",
                note = "BiS Shadow PvP off-hand (+34 Shadow Power) for 1H + Off-Hand Warlock PvP",
            }
            out["Ranged"] = {
                itemID = 13396, icon = 135468, q = 3, ease = 3, minLevel = 54, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "Stratholme / Scholomance",
                upgradePath = "Skul's Ghastly Touch (13396, +14 Shadow Power) / Bonecreeper Stylus (13938)",
                vendorName = "Skul / Darkmaster Gandling", vendorZone = "Stratholme / Scholomance",
                name = "Skul's Ghastly Touch / Bonecreeper Stylus", boss = "Skul / Gandling", zone = "Stratholme / Scholomance",
                note = "+14 Shadow Power PvP wand (Skul's Ghastly Touch) or +11 SP + Int (Bonecreeper Stylus)",
            }
        elseif clsTag == "MAGE" then
            out["Waist"] = {
                itemID = 272393, icon = 132500, q = 3, ease = 2, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "Undermine Reals (or 15 AB Marks)",
                upgradePath = "Magician's Cord (272393, Pix Xizzix) / AB Cloth Girdle (20163/20047)",
                vendorName = "Pix Xizzix / AB Quartermaster", vendorZone = "Booty Bay / Arathi Highlands",
                name = "Magician's Cord (Reals) / AB Cloth Girdle", boss = "Pix Xizzix / AB Quartermaster", zone = "Booty Bay / Arathi Highlands",
                note = "Top Spell Crit + Stamina PvP waist (Precision 2/3 already caps 3% PvP Hit!)",
            }
            out["Feet"].note = "High Stamina + 2pc PvP bonus; ALWAYS enchant Minor Speed for Blink/Nova kiting"
            out["Main Hand"] = {
                itemID = (facKey == "A") and 23451 or 23466, icon = 135328, q = 4, ease = 5, minLevel = 60, pvpMode = true,
                pvpRank = 14, honorCost = 12000, marksText = "R14 / AB Exalted",
                upgradePath = "Mindfang/Sageclaw (20214/20070) -> HWL Spellblade (23466) / GM Mageblade (23451)",
                vendorName = "Rank 14 / AB Quartermaster", vendorZone = "Capital PvP Hall / Arathi Highlands",
                name = (facKey == "A") and "Grand Marshal's Mageblade / Sageclaw" or "High Warlord's Spellblade / Mindfang", boss = "Rank 14 / AB Exalted", zone = "Capital / Arathi Highlands",
                note = "Premier Mage PvP 1H Spellblade paired with AV Exalted Tome",
            }
            out["Off Hand"] = {
                itemID = 19310, icon = 134955, q = 4, ease = 3, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AV Marks (Exalted)",
                upgradePath = "Tome of the Ice Lord (19310, Frost) / Tome of Fiery Arcana (19311, Fire)",
                vendorName = "AV Quartermaster", vendorZone = "Alterac Valley Entrance",
                name = "Tome of the Ice Lord / Fiery Arcana", boss = "Alterac Valley Exalted", zone = "Alterac Valley",
                note = "BiS +34 Frost or +40 Fire PvP off-hand for 17/0/34 Frost & 15/34/2 Fire",
            }
            out["Ranged"] = {
                itemID = 13938, icon = 135468, q = 3, ease = 3, minLevel = 57, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "Scholomance",
                upgradePath = "Bonecreeper Stylus (13938, +11 SP + Int)",
                vendorName = "Darkmaster Gandling", vendorZone = "Scholomance",
                name = "Bonecreeper Stylus", boss = "Darkmaster Gandling", zone = "Scholomance",
                note = "+11 Spell Power + Intellect pre-raid/PvP Mage wand",
            }
        elseif clsTag == "PRIEST" then
            out["Hands"].note = "General's/Marshal's Satin Gloves grant 50% Mind Blast pushback resist + Stamina!"
            out["Waist"] = {
                itemID = 272393, icon = 132500, q = 3, ease = 2, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "Undermine Reals (or 15 AB Marks)",
                upgradePath = "Magician's Cord (272393, Pix Xizzix) / AB Cloth Girdle (20163/20047)",
                vendorName = "Pix Xizzix / AB Quartermaster", vendorZone = "Booty Bay / Arathi Highlands",
                name = "Magician's Cord (Reals) / AB Cloth Girdle", boss = "Pix Xizzix / AB Quartermaster", zone = "Booty Bay / Arathi Highlands",
                note = "Pre-Raid & PvP BiS Cloth Waist for Shadow and Discipline Priests",
            }
            out["Feet"].note = "High Stamina + 2pc PvP bonus; ALWAYS enchant Minor Speed"
            out["Main Hand"] = {
                itemID = (facKey == "A") and 23451 or 23466, icon = 135328, q = 4, ease = 5, minLevel = 60, pvpMode = true,
                pvpRank = 14, honorCost = 12000, marksText = "R14 / AB Exalted",
                upgradePath = "Mindfang/Sageclaw (20214/20070) -> HWL Spellblade (23466) / GM Mageblade (23451)",
                vendorName = "Rank 14 / AB Quartermaster", vendorZone = "Capital PvP Hall / Arathi Highlands",
                name = (facKey == "A") and "Grand Marshal's Mageblade / Sageclaw" or "High Warlord's Spellblade / Mindfang", boss = "Rank 14 / AB Exalted", zone = "Capital / Arathi Highlands",
                note = "Pair with Tome of Shadow Force (19309, Shadow) or Lei of the Lifegiver (19312, Disc/Holy)",
            }
            out["Off Hand"] = {
                itemID = 19309, icon = 134955, q = 4, ease = 3, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AV Marks (Exalted)",
                upgradePath = "Tome of Shadow Force (19309, Shadow) / Lei of the Lifegiver (19312, Disc/Holy)",
                vendorName = "AV Quartermaster", vendorZone = "Alterac Valley Entrance",
                name = "Tome of Shadow Force / Lei of the Lifegiver", boss = "Alterac Valley Exalted", zone = "Alterac Valley",
                note = "AV Exalted PvP BiS off-hand for Shadow (19309) or Discipline/Holy (19312)",
            }
            out["Ranged"] = {
                itemID = 13396, icon = 135468, q = 3, ease = 3, minLevel = 54, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "Stratholme / Scholomance",
                upgradePath = "Skul's Ghastly Touch (13396, Shadow) / Bonecreeper Stylus (13938, Disc/Holy)",
                vendorName = "Skul / Darkmaster Gandling", vendorZone = "Stratholme / Scholomance",
                name = "Skul's Ghastly Touch / Bonecreeper Stylus", boss = "Skul / Gandling", zone = "Stratholme / Scholomance",
                note = "Top Shadow/Caster PvP wand (+14 Shadow SP or +11 SP + Int)",
            }
        elseif clsTag == "SHAMAN" then
            out["Wrist"] = {
                itemID = 19582, icon = 132606, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 5000, marksText = "15 WSG Marks",
                upgradePath = "Windtalker's Wristguards (19582, WSG Exalted)",
                vendorName = "WSG Outfitter", vendorZone = "Northern Barrens",
                name = "Windtalker's Wristguards", boss = "Warsong Gulch Exalted", zone = "Northern Barrens",
                note = "BiS Epic Mail Spell/Hybrid PvP bracers",
            }
            out["Waist"] = {
                itemID = 20043, icon = 132500, q = 3, ease = 3, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AB Marks",
                upgradePath = "Defiler's Mail/Chain Girdle (20043)",
                vendorName = "AB Quartermaster", vendorZone = "Arathi Highlands",
                name = "Defiler's Mail / Chain Girdle", boss = "Arathi Basin Quartermaster", zone = "Arathi Highlands",
                note = "High Stamina + Crit Mail PvP belt",
            }
            out["Feet"].note = "High Stamina + 2pc PvP bonus; ALWAYS enchant Minor Speed"
            out["Main Hand"] = isCasterOrHealer and {
                itemID = 23466, icon = 135328, q = 4, ease = 5, minLevel = 60, pvpMode = true,
                pvpRank = 14, honorCost = 12000, marksText = "R14 / AB Exalted",
                upgradePath = "Mindfang (20214) -> High Warlord's Spellblade (23466) / R14 Mace",
                vendorName = "Rank 14 / AB Quartermaster", vendorZone = "Orgrimmar PvP Hall / Arathi",
                name = "High Warlord's Spellblade / Mindfang", boss = "Rank 14 / AB Exalted", zone = "Orgrimmar / Arathi",
                note = "Pair with The Immovable Object (19321) or R14 Shield (Shamans cannot use Swords!)",
            } or {
                itemID = 19323, icon = 135328, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 5000, marksText = "AV Exalted (or R14 2H Axe/Mace)",
                upgradePath = "The Unstoppable Force (19323, AV Exalted) -> High Warlord's 2H Mace / Axe",
                vendorName = "AV / Rank 14 Quartermaster", vendorZone = "Alterac Valley / Orgrimmar",
                name = "The Unstoppable Force / HWL 2H Mace", boss = "AV Exalted / Rank 14", zone = "Alterac Valley / Orgrimmar",
                note = "Slow 2H Mace/Axe maximizes Windfury & Maelstrom procs (Shamans cannot use Swords!)",
            }
            out["Off Hand"] = {
                itemID = 19321, icon = 134955, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AV Marks (Exalted)",
                upgradePath = "The Immovable Object (19321, AV Exalted) -> High Warlord's Shield Wall",
                vendorName = "AV / Rank 14 Quartermaster", vendorZone = "Alterac Valley / Orgrimmar",
                name = "The Immovable Object / R14 Shield", boss = "AV Exalted / Rank 14", zone = "Alterac Valley / Orgrimmar",
                note = "Massive Armor + Stamina PvP Shield for Ele/Resto & Enh defensive swaps",
            }
            out["Ranged"] = {
                itemID = 279249, icon = 135498, q = 3, ease = 2, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "WoW: Forever Relic Slot",
                upgradePath = "Totem of Urgency (279249) / Totem of the Maelstrom (Shamans use Totems -- NO Wands/Bows!)",
                vendorName = "WoW: Forever Relic Vendor / Drop", vendorZone = "Azeroth",
                name = "Totem of Urgency / Totem of the Maelstrom", boss = "Forever Relic Slot", zone = "WoW: Forever 1.60.1",
                note = "Shaman Relic Slot -- Totem of Urgency (279249) or Totem of the Maelstrom (zero Wands/Bows!)",
            }
        elseif clsTag == "DRUID" then
            out["Wrist"] = {
                itemID = 19587, icon = 132606, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 5000, marksText = "15 WSG Marks",
                upgradePath = "Forest Stalker's Bracers (19587, WSG Exalted)",
                vendorName = "WSG Outfitter", vendorZone = "Ashenvale / Northern Barrens",
                name = "Forest Stalker's Bracers", boss = "Warsong Gulch Exalted", zone = "WSG Hub",
                note = "BiS Leather Stamina + Agility/Attack PvP bracers",
            }
            out["Waist"] = {
                itemID = 20045, icon = 132500, q = 3, ease = 3, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AB Marks",
                upgradePath = "Highlander's / Defiler's Leather Girdle (20045)",
                vendorName = "AB Quartermaster", vendorZone = "Arathi Highlands",
                name = "Highlander's / Defiler's Leather Girdle", boss = "Arathi Basin Quartermaster", zone = "Arathi Highlands",
                note = "High Stamina + Agility/Crit Leather PvP belt",
            }
            out["Feet"].note = "High Stamina + 2pc PvP bonus; ALWAYS enchant Minor Speed for Flag Carrying"
            out["Ring 2"] = {
                itemID = 18813, icon = 133345, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "Onyxia / Quest (FC Armor)",
                upgradePath = "Ring of Binding (18813, Onyxia) + Ring of Protection (15855) for Flag Carrier Armor!",
                vendorName = "Onyxia / EPL Quest", vendorZone = "Onyxia's Lair / EPL",
                name = "Ring of Binding / Ring of Protection", boss = "Onyxia / Quest", zone = "Onyxia's Lair / EPL",
                note = "Flag Carrier Bonus Armor rings (or WSG ring for Balance/Feral offense)",
            }
            out["Trinket 2"] = {
                itemID = 11811, icon = 133784, q = 3, ease = 2, minLevel = 50, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "Enchanting 265 / Rare",
                upgradePath = "Smoking Heart of the Mountain (11811, +150 Armor) / Tidal Charm (1404)",
                vendorName = "Enchanting (BoP) / Prince Nazjak", vendorZone = "Enchanting / Arathi Highlands",
                name = "Smoking Heart of the Mountain / Tidal Charm", boss = "Enchanting / Rare", zone = "Blackrock Depths / Arathi",
                note = "+150 Bonus Armor scales Bear Form 4.6x for Flag Carrying; swap Tidal Charm for 1v1",
            }
            out["Main Hand"] = {
                itemID = 943, icon = 135145, q = 4, ease = 3, minLevel = 43, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "World BoE / Rank 14 Mace-Staff",
                upgradePath = "Warden Staff (943, +260 Armor FC BiS!) -> Rank 14 2H Mace / Staff (Druids cannot use Swords!)",
                vendorName = "Auction House / Rank 14 Quartermaster", vendorZone = "World / Capital PvP Hall",
                name = "Warden Staff / Rank 14 Mace or Staff", boss = "World BoE / Rank 14", zone = "World / Capital",
                note = "Warden Staff (+260 Armor + Defense) is immortal WSG Flag Carrier BiS (zero Swords!)",
            }
            out["Off Hand"] = {
                itemID = 4984, icon = 134955, q = 3, ease = 1, minLevel = 40, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "Badlands Quest (Swap)",
                upgradePath = "Skull of Impending Doom (4984, +60% sprint & CC break!) / Lei of the Lifegiver (19312)",
                vendorName = "Forbidden Knowledge Quest", vendorZone = "Badlands (Uldaman)",
                name = "Skull of Impending Doom / Lei of the Lifegiver", boss = "Badlands Quest / AV Exalted", zone = "Badlands / Alterac Valley",
                note = "Mandatory WSG Flag Carrier sprint & polymorph-break swap off-hand",
            }
            out["Ranged"] = {
                itemID = 23198, icon = 135498, q = 3, ease = 2, minLevel = 55, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "Stratholme (Relic Slot)",
                upgradePath = "Idol of Brutality (23198, Stratholme -- Druids use Idols, NO Wands/Bows!)",
                vendorName = "Magistrate Barthilas", vendorZone = "Stratholme",
                name = "Idol of Brutality (Druid Idol)", boss = "Magistrate Barthilas", zone = "Stratholme",
                note = "Druid Relic Slot -- Idol of Brutality (23198) cuts Maul/Swipe rage cost (zero Wands/Bows!)",
            }
        elseif clsTag == "ROGUE" then
            out["Wrist"] = {
                itemID = 19587, icon = 132606, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 5000, marksText = "15 WSG Marks",
                upgradePath = "Forest Stalker's Bracers (19587, WSG Exalted)",
                vendorName = "WSG Outfitter", vendorZone = "Ashenvale / Northern Barrens",
                name = "Forest Stalker's Bracers", boss = "Warsong Gulch Exalted", zone = "WSG Hub",
                note = "BiS Epic Leather Agility + Stamina PvP bracers",
            }
            out["Waist"] = {
                itemID = 20045, icon = 132500, q = 3, ease = 3, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AB Marks",
                upgradePath = "Highlander's / Defiler's Leather Girdle (20045)",
                vendorName = "AB Quartermaster", vendorZone = "Arathi Highlands",
                name = "Highlander's / Defiler's Leather Girdle", boss = "Arathi Basin Quartermaster", zone = "Arathi Highlands",
                note = "High Stamina + Crit Leather PvP belt (pair with Grimstitch 3pc for -3s Kidney Shot!)",
            }
            out["Feet"].note = "High Stamina + 2pc PvP bonus; ALWAYS enchant Minor Speed"
            out["Main Hand"] = {
                itemID = 17075, icon = 135328, q = 4, ease = 5, minLevel = 60, pvpMode = true,
                pvpRank = 14, honorCost = 12000, marksText = "Onyxia / Rank 14",
                upgradePath = "Vis'kag the Bloodletter (17075, Onyxia) -> Rank 14 Sword / Dagger",
                vendorName = "Onyxia / Rank 14 Quartermaster", vendorZone = "Onyxia's Lair / Capital PvP Hall",
                name = "Vis'kag the Bloodletter / R14 Sword-Dagger", boss = "Onyxia / Rank 14", zone = "Onyxia's Lair / Capital",
                note = "Slow MH Sword (21/0/30 Hemo) or high top-end Dagger (31/0/20 Mutilate)",
            }
        elseif clsTag == "HUNTER" then
            out["Feet"].note = "High Stamina + 2pc PvP bonus; enchant Minor Speed for Aspect of the Hawk kiting"
            out["Ranged"] = {
                itemID = 19107, icon = 135498, q = 4, ease = 2, minLevel = 51, pvpMode = true,
                pvpRank = 14, honorCost = 7500, marksText = "AV Win Quest -> Rank 14 Crossbow",
                upgradePath = "Bloodseeker (19107, AV Win Quest) -> Rank 14 Crossbow / Longbow",
                vendorName = "AV Quest / Rank 14 Quartermaster", vendorZone = "Alterac Valley / Capital PvP Hall",
                name = "Bloodseeker -> Rank 14 Crossbow", boss = "AV Quest / Rank 14", zone = "Alterac Valley / Capital",
                note = "Slow 3.30 speed Aimed/Multi-Shot burst crossbow (Pet Hit scales from Ranged Hit!)",
            }
        elseif clsTag == "WARRIOR" then
            out["Feet"].note = "High Stamina + 2pc PvP bonus; ALWAYS enchant Minor Speed for uptime"
            out["Main Hand"] = {
                itemID = 19323, icon = 135328, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 14, honorCost = 12000, marksText = "AV Exalted -> Rank 14 2H",
                upgradePath = "The Unstoppable Force (19323, AV Exalted) -> Rank 14 2H Claymore / Battle Axe",
                vendorName = "AV / Rank 14 Quartermaster", vendorZone = "Alterac Valley / Capital PvP Hall",
                name = "The Unstoppable Force -> R14 2H Weapon", boss = "AV Exalted / Rank 14", zone = "Alterac Valley / Capital",
                note = "Slow high top-end 2H maximizes Mortal Strike & Overpower burst (5% PvP Hit from gear!)",
            }
            out["Trinket 2"] = {
                itemID = 20130, icon = 133784, q = 3, ease = 2, minLevel = 50, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "Sunken Temple Quest / BRD / Rare",
                upgradePath = "Diamond Flask (20130) / Hand of Justice (11815) / Tidal Charm (1404)",
                vendorName = "Warrior Class Quest / BRD / Prince Nazjak", vendorZone = "Sunken Temple / BRD / Arathi",
                name = "Diamond Flask / HoJ / Tidal Charm", boss = "Class Quest / BRD / Rare", zone = "Sunken Temple / Arathi",
                note = "+75 Strength + heal-over-time burst window (Diamond Flask) or Tidal Charm stun",
            }
        elseif clsTag == "PALADIN" then
            out["Waist"] = {
                itemID = 20041, icon = 132500, q = 3, ease = 3, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AB Marks",
                upgradePath = "Highlander's Plate / Lamellar Girdle (20041 / 20042)",
                vendorName = "AB Quartermaster", vendorZone = "Arathi Highlands",
                name = "Highlander's Plate / Lamellar Girdle", boss = "Arathi Basin Quartermaster", zone = "Arathi Highlands",
                note = "High Stamina + Crit/SP Plate PvP belt",
            }
            out["Feet"].note = "High Stamina + 2pc PvP bonus; enchant +7 Stam on Ret/Shockadin (Pursuit of Justice) or Minor Speed on Holy"
            out["Main Hand"] = isCasterOrHealer and {
                itemID = 23451, icon = 135328, q = 4, ease = 5, minLevel = 60, pvpMode = true,
                pvpRank = 14, honorCost = 12000, marksText = "R14 / AB Exalted",
                upgradePath = "Sageclaw (20070) -> Grand Marshal's Mageblade (23451) / Warhammer",
                vendorName = "Rank 14 / AB Quartermaster", vendorZone = "Stormwind PvP Hall / Arathi",
                name = "Grand Marshal's Mageblade / Sageclaw", boss = "Rank 14 / AB Exalted", zone = "Stormwind / Arathi",
                note = "BiS Shockadin (21/0/30) & Holy Arena (31/14/6) Spellblade + Shield",
            } or {
                itemID = 19323, icon = 135328, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 14, honorCost = 12000, marksText = "AV Exalted -> Rank 14 2H",
                upgradePath = "The Unstoppable Force (19323) -> Grand Marshal's Claymore (or Spellblade + Shield for Shockadin)",
                vendorName = "AV / Rank 14 Quartermaster", vendorZone = "Alterac Valley / Stormwind",
                name = "The Unstoppable Force / GM Claymore", boss = "AV Exalted / Rank 14", zone = "Alterac Valley / Stormwind",
                note = "Slow 2H burst weapon (swap Spellblade + Shield for 21/0/30 Shockadin)",
            }
            out["Off Hand"] = {
                itemID = 19321, icon = 134955, q = 4, ease = 4, minLevel = 60, pvpMode = true,
                pvpRank = 0, honorCost = 4500, marksText = "15 AV Marks (Exalted)",
                upgradePath = "The Immovable Object (19321, AV Exalted) -> Grand Marshal's Aegis",
                vendorName = "AV / Rank 14 Quartermaster", vendorZone = "Alterac Valley / Stormwind",
                name = "The Immovable Object / GM Aegis", boss = "AV Exalted / Rank 14", zone = "Alterac Valley / Stormwind",
                note = "Massive Armor + Stamina PvP Shield for Shockadin & Holy Arena Paladins",
            }
            out["Ranged"] = {
                itemID = nil, icon = 133738, q = 3, ease = 2, minLevel = 58, pvpMode = true,
                pvpRank = 0, honorCost = 0, marksText = "WoW: Forever Relic Slot",
                upgradePath = "Libram of Law (+4% Judgement of Command damage -- Paladins use Librams, NO Bows/Crossbows!)",
                vendorName = "WoW: Forever Relic Slot", vendorZone = "Azeroth",
                name = "Libram of Law (+4% JoC Relic)", boss = "Forever Relic Slot", zone = "WoW: Forever 1.60.1",
                note = "Paladin Relic Slot -- Libram of Law (+4% JoC damage; zero Bows/Crossbows!)",
            }
        end
    else
        -- Lower brackets (1-29, 30-44, 45-59): Stamina/Survivability baseline + bracket BG Honor/Mark & Rank 2 rewards
        for _, slotName in ipairs(ALL_17_BIS_SLOTS) do
            local src = baseMap[slotName]
            if type(src) == "table" then
                out[slotName] = {
                    itemID = src.itemID, icon = src.icon, q = src.q, ease = src.ease,
                    minLevel = src.minLevel, pvpMode = true,
                    pvpRank = 0, honorCost = 0, marksText = "Dungeon / Crafted (Stamina Focus)",
                    upgradePath = "Bracket Stamina/Burst Piece -> Replace with Lv 60 Rare Base + Emboldened Seal",
                    vendorName = src.boss, vendorZone = src.zone,
                    name = src.name, boss = src.boss, zone = src.zone,
                    note = tostring(src.note or "Bracket Stamina/survivability upgrade") .. " (PvP Survivability)",
                }
            end
        end
        local bMin = (brKey == "1-29" and 18) or (brKey == "30-44" and 38) or 48
        out["Trinket 1"] = {
            itemID = insigID, icon = 133784, q = 3, ease = 1, minLevel = 18, pvpMode = true,
            pvpRank = 2, honorCost = 2500, marksText = "None",
            upgradePath = "Rank 2 Rare Class-Specific CC-Break Trinket (#1 PvP Buy)",
            vendorName = "Capital PvP Quartermaster", vendorZone = "Orgrimmar / Stormwind PvP Hall",
            name = (facKey == "A") and "Insignia of the Alliance" or "Insignia of the Horde", boss = "Rank 2 PvP Quartermaster", zone = "Orgrimmar / Stormwind PvP Hall",
            note = "CC-break trinket usable from Lv 18 through Lv 60",
        }
        out["Neck"] = {
            itemID = (brKey == "1-29" and 19537) or (brKey == "30-44" and 19536) or 19535,
            icon = 133294, q = 3, ease = 2, minLevel = bMin, pvpMode = true,
            pvpRank = 0, honorCost = 1500, marksText = "5 WSG Marks",
            upgradePath = "Warsong Gulch Bracket Honor & Mark Reward",
            vendorName = "WSG Outfitter", vendorZone = "Ashenvale / Northern Barrens",
            name = string.format("Scout's / Sentinel's Medallion (Lv %d)", bMin), boss = "Warsong Gulch Quartermaster", zone = "Ashenvale / Barrens BG Hub",
            note = "Bracket-scaled Stamina & offensive PvP neck",
        }
        out["Ring 1"] = {
            itemID = (brKey == "1-29" and 19517) or (brKey == "30-44" and 19515) or 19513,
            icon = 133345, q = 3, ease = 2, minLevel = bMin, pvpMode = true,
            pvpRank = 0, honorCost = 1800, marksText = "10 WSG Marks",
            upgradePath = "Warsong Gulch Bracket Honor & Mark Reward",
            vendorName = "WSG Outfitter", vendorZone = "Ashenvale / Northern Barrens",
            name = string.format("Legionnaire's / Protector's Band (Lv %d)", bMin), boss = "Warsong Gulch Quartermaster", zone = "Ashenvale / Barrens BG Hub",
            note = "High Stamina bracket PvP ring",
        }
        if brKey ~= "1-29" then
            out["Waist"] = {
                itemID = (brKey == "30-44" and 20206) or 20205,
                icon = 132500, q = 3, ease = 2, minLevel = bMin, pvpMode = true,
                pvpRank = 0, honorCost = 2000, marksText = "10 AB Marks",
                upgradePath = "Arathi Basin Bracket Honor & Mark Reward",
                vendorName = "AB Quartermaster", vendorZone = "Arathi Highlands (AB Hub)",
                name = string.format("Defiler's / Highlander's Girdle (Lv %d)", bMin), boss = "Arathi Basin Quartermaster", zone = "Arathi Highlands (AB Hub)",
                note = "Stamina + Crit/Resist bracket PvP waist",
            }
            out["Feet"] = {
                itemID = (brKey == "30-44" and 20209) or 20208,
                icon = 132540, q = 3, ease = 2, minLevel = bMin, pvpMode = true,
                pvpRank = 0, honorCost = 2000, marksText = "10 AB Marks",
                upgradePath = "Arathi Basin Bracket Honor & Mark Reward",
                vendorName = "AB Quartermaster", vendorZone = "Arathi Highlands (AB Hub)",
                name = string.format("Defiler's / Highlander's Boots (Lv %d)", bMin), boss = "Arathi Basin Quartermaster", zone = "Arathi Highlands (AB Hub)",
                note = "Stamina + speed-enchantable bracket PvP boots",
            }
            out["Back"] = {
                itemID = 20073, icon = 133768, q = 3, ease = 2, minLevel = bMin, pvpMode = true,
                pvpRank = 3, honorCost = 1800, marksText = "5 AB / DSI Marks",
                upgradePath = "Rank 3 / AB Bracket Honor & Mark Reward",
                vendorName = "AB / PvP Quartermaster", vendorZone = "Arathi Highlands / Capital PvP Hall",
                name = string.format("Sergeant's / Battle Cloak (Lv %d)", bMin), boss = "Rank 3 / AB Quartermaster", zone = "Capital / Arathi Highlands",
                note = "High Stamina bracket PvP cloak",
            }
        end
        if brKey == "45-59" then
            out["Trinket 2"] = {
                itemID = 17904, icon = 133784, q = 3, ease = 1, minLevel = 51, pvpMode = true,
                pvpRank = 0, honorCost = 1500, marksText = "5 AV Marks",
                upgradePath = "Alterac Valley Quest / Rep Insignia",
                vendorName = "AV Quartermaster", vendorZone = "Alterac Valley",
                name = "Frostwolf / Stormpike Insignia (Lv 51)", boss = "Alterac Valley Quest", zone = "Alterac Valley",
                note = "Stamina/Dodge/Health Regen + BG recall trinket",
            }
        end
    end

    _pvpBracketMapCache[cacheKey] = out
    return out
end

-- SavedVariables persistence for FU-036 (PvP/PvE mode overrides, custom PvP buy order, dismissed eligibility toasts)
local function EnsureStatCapsBisDB()
    if type(WOWEngineDB) ~= "table" then WOWEngineDB = {} end
    if type(WOWEngineDB.statCapsBis) ~= "table" then WOWEngineDB.statCapsBis = {} end
    local db = WOWEngineDB.statCapsBis
    if type(db.modeOverrides) ~= "table" then db.modeOverrides = {} end
    if type(db.pvpBuyOrder) ~= "table" then db.pvpBuyOrder = {} end
    if type(db.dismissedToasts) ~= "table" then db.dismissedToasts = {} end
    return db
end

local function GetSpecOverrideKey(build)
    if type(build) == "table" then
        if type(build.id) == "string" and build.id ~= "" then return build.id end
        if type(build.label) == "string" and build.label ~= "" then return build.label end
    end
    return "ACTIVE_SPEC"
end

local function IsSpecDefaultPvP(build)
    if type(build) ~= "table" then return false end
    local blob = string.lower(tostring(build.id or "") .. " " .. tostring(build.role or "") .. " " .. tostring(build.label or ""))
    if string.find(blob, "pvp", 1, true) or string.find(blob, "battleground", 1, true)
        or string.find(blob, "arena", 1, true) or string.find(blob, "rank 14", 1, true) then
        return true
    end
    return false
end

function SC:InvalidateBisCache()
    SC._bisListCache = {}
    SC._activeBisLookupCache = nil
    if NS and NS.BagRouter and type(NS.BagRouter.ScheduleBagBiSOverlayRefresh) == "function" then
        NS.BagRouter:ScheduleBagBiSOverlayRefresh()
    end
end

function SC:GetActiveBisMode(build)
    local ta = NS and NS.TalentAdvisor
    local b = build or ((ta and ta.GetSelectedBuild) and ta:GetSelectedBuild()) or nil
    local specKey = GetSpecOverrideKey(b)
    local db = EnsureStatCapsBisDB()
    local ov = db.modeOverrides[specKey]
    if ov == "PVP" or ov == "PVE" then
        return ov, true, specKey
    end
    return (IsSpecDefaultPvP(b) and "PVP" or "PVE"), false, specKey
end

function SC:SetActiveBisMode(mode, build)
    if mode ~= "PVP" and mode ~= "PVE" then return end
    local ta = NS and NS.TalentAdvisor
    local b = build or ((ta and ta.GetSelectedBuild) and ta:GetSelectedBuild()) or nil
    local specKey = GetSpecOverrideKey(b)
    local db = EnsureStatCapsBisDB()
    db.modeOverrides[specKey] = mode
    SC:InvalidateBisCache()
    if SC.frame and SC.frame:IsShown() then SC:Refresh() end
    if SC.fullBisFrame and SC.fullBisFrame:IsShown() then SC:RefreshFullBracketBis() end
end

function SC:ToggleBisMode()
    local cur = SC:GetActiveBisMode(nil)
    SC:SetActiveBisMode((cur == "PVP") and "PVE" or "PVP", nil)
end

local function GetPvPBuyOrderScopeKey(archKey, brKey)
    return tostring(archKey or "MELEE_2H") .. "::" .. tostring(brKey or "60")
end

local function GetPvPBuyOrderList(scopeKey)
    local db = EnsureStatCapsBisDB()
    local saved = db.pvpBuyOrder[scopeKey]
    local order = {}
    local seen = {}
    if type(saved) == "table" and #saved > 0 then
        for _, slotName in ipairs(saved) do
            if type(slotName) == "string" and PVP_VALID_SLOT_SET[slotName] and not seen[slotName] then
                seen[slotName] = true
                table.insert(order, slotName)
            end
        end
    end
    for _, slotName in ipairs(PVP_DEFAULT_SLOT_ORDER) do
        if not seen[slotName] then
            seen[slotName] = true
            table.insert(order, slotName)
        end
    end
    return order
end

function SC:MovePvPBuyOrder(scopeKey, slotName, delta, uncollectedSlotSet)
    if not scopeKey or not slotName or not delta or delta == 0 then return end
    local step = (delta < 0) and -1 or 1
    local order = GetPvPBuyOrderList(scopeKey)
    local pos = nil
    for i, s in ipairs(order) do
        if s == slotName then pos = i; break end
    end
    if not pos then return end
    local target = pos + step
    if type(uncollectedSlotSet) == "table" then
        while target >= 1 and target <= #order and not uncollectedSlotSet[order[target]] do
            target = target + step
        end
    end
    if target < 1 or target > #order then return end
    order[pos], order[target] = order[target], order[pos]
    local db = EnsureStatCapsBisDB()
    db.pvpBuyOrder[scopeKey] = order
    SC:InvalidateBisCache()
    if SC.frame and SC.frame:IsShown() then
        SC:Refresh()
    elseif SC.fullBisFrame and SC.fullBisFrame:IsShown() then
        SC:RefreshFullBracketBis()
    end
end

function SC:ResetPvPBuyOrder(scopeKey)
    if not scopeKey then return end
    local db = EnsureStatCapsBisDB()
    db.pvpBuyOrder[scopeKey] = nil
    SC:InvalidateBisCache()
    if SC.frame and SC.frame:IsShown() then
        SC:Refresh()
    elseif SC.fullBisFrame and SC.fullBisFrame:IsShown() then
        SC:RefreshFullBracketBis()
    end
end

local function FormatHonorCompact(h)
    local n = tonumber(h) or 0
    if n <= 0 then return "0 Honor" end
    if n >= 1000 then
        local k = n / 1000
        if math.floor(k) == k then
            return string.format("%dk Honor", k)
        end
        return string.format("%.1fk Honor", k)
    end
    return string.format("%d Honor", n)
end

local function NormalizeBisSlotName(rawSlot, usedSlots)
    local s = string.lower(tostring(rawSlot or ""))
    if s == "head" or s == "helm" then return "Head" end
    if s == "neck" then return "Neck" end
    if s == "shoulders" or s == "shoulder" then return "Shoulders" end
    if s == "back" or s == "cloak" then return "Back" end
    if s == "chest" or s == "robe" then return "Chest" end
    if s == "wrist" or s == "bracers" then return "Wrist" end
    if s == "hands" or s == "gloves" then return "Hands" end
    if s == "waist" or s == "belt" then return "Waist" end
    if s == "legs" or s == "legs/hands" then return "Legs" end
    if s == "feet" or s == "boots" then return "Feet" end
    if s == "ring" or s == "ring 1" or s == "ring 2" then
        if not usedSlots["Ring 1"] then return "Ring 1" end
        if not usedSlots["Ring 2"] then return "Ring 2" end
        return "Ring 1"
    end
    if s == "trinket" or s == "trinket 1" or s == "trinket 2" then
        if not usedSlots["Trinket 1"] then return "Trinket 1" end
        if not usedSlots["Trinket 2"] then return "Trinket 2" end
        return "Trinket 1"
    end
    if s == "shield" or s == "off hand" or s == "off-hand" then return "Off Hand" end
    if s == "bow" or s == "crossbow" or s == "gun" or s == "wand" or s == "ranged" then return "Ranged" end
    if string.find(s, "1h", 1, true) or string.find(s, "2h", 1, true) or s == "staff" or s == "polearm" or s == "main hand" then
        if not usedSlots["Main Hand"] then return "Main Hand" end
        if not usedSlots["Off Hand"] then return "Off Hand" end
        return "Main Hand"
    end
    return tostring(rawSlot or "Gear")
end

-- Returns sorted full-bracket BiS list (up to all 17 gear slots; supports PvE and PvP modes with cached lookups)
local function GetSortedBracketBisList(build, pClass, brKey, modeOpt)
    local archKey = ResolveBisArchetype(build, pClass)
    local activeMode = (modeOpt == "PVP" or modeOpt == "PVE") and modeOpt or SC:GetActiveBisMode(build)
    local roleFam = ARCHETYPE_ROLE_FAMILY[archKey] or "MELEE_PHYS"
    local orderScopeKey = GetPvPBuyOrderScopeKey(archKey, brKey)

    local playerLv = 60
    if UnitLevel then
        local okL, lv = pcall(UnitLevel, "player")
        if okL and type(lv) == "number" and lv > 0 then playerLv = lv end
    end

    SC._bisListCache = SC._bisListCache or {}
    local cacheKey = tostring(archKey) .. "::" .. tostring(brKey) .. "::" .. tostring(activeMode) .. "::" .. tostring(playerLv)
    local cached = SC._bisListCache[cacheKey]
    if type(cached) == "table" then
        return cached.out, cached.uncollectedOnly, cached.collectedCount, cached.activeMode, cached.orderScopeKey
    end

    local defaultMinLv = (brKey == "1-29" and 16) or (brKey == "30-44" and 34) or (brKey == "45-59" and 52) or 60
    local equippedSet = BuildEquippedItemSet()
    local C = NS and NS.Compat
    local playerNameCache = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or nil

    local buyRankMap = {}
    if activeMode == "PVP" then
        local orderList = GetPvPBuyOrderList(orderScopeKey)
        for i, sName in ipairs(orderList) do
            buyRankMap[sName] = i
        end
    end

    local out = {}
    local uncollectedOnly = {}
    local collectedCount = 0
    local usedSlots = {}
    local seenKeys = {}

    local function pushItem(item, forcedSlot)
        if type(item) ~= "table" or not item.name then return end
        local canonSlot = forcedSlot or NormalizeBisSlotName(item.slot, usedSlots)
        if usedSlots[canonSlot] then return end
        local dedupK = string.lower(tostring(item.name)) .. "::" .. tostring(canonSlot)
        if seenKeys[dedupK] then return end
        seenKeys[dedupK] = true
        usedSlots[canonSlot] = true

        local isCol, colLoc = IsBisItemCollected(item.itemID, item.name, equippedSet, playerNameCache)
        if isCol then collectedCount = collectedCount + 1 end
        local minLv = tonumber(item.minLevel) or defaultMinLv
        local lockedByLevel = (playerLv < minLv)
        local buyPrio = (activeMode == "PVP") and (buyRankMap[canonSlot] or 99) or nil
        table.insert(out, {
            itemID = item.itemID,
            icon = item.icon,
            q = item.q or 3,
            ease = tonumber(item.ease) or 3,
            slot = canonSlot,
            rawSlot = item.slot or canonSlot,
            minLevel = minLv,
            notYetEquippable = lockedByLevel,
            name = item.name,
            boss = item.boss or "Boss",
            zone = item.zone or "Azeroth",
            note = item.note,
            uniqueEquippedGroup = item.uniqueEquippedGroup or SC:GetUniqueEquippedGroup(item.itemID),
            allClasses = item.allClasses,
            classes = item.classes,
            collected = isCol and true or false,
            collectedLoc = colLoc,
            pvpMode = (activeMode == "PVP"),
            pvpRank = tonumber(item.pvpRank) or 0,
            honorCost = tonumber(item.honorCost) or 0,
            marksText = item.marksText,
            upgradePath = item.upgradePath,
            vendorName = item.vendorName or item.boss,
            vendorZone = item.vendorZone or item.zone,
            buyPriority = buyPrio,
            orderScopeKey = orderScopeKey,
        })
    end

    if activeMode == "PVP" then
        local pvpSlotMap = BuildPvPBracketSlotMap(roleFam, brKey, pClass)
        for _, slotName in ipairs(ALL_17_BIS_SLOTS) do
            if type(pvpSlotMap[slotName]) == "table" then
                pushItem(pvpSlotMap[slotName], slotName)
            end
        end
    else
        local archTbl = SPEC_BIS_CATALOG[archKey] or SPEC_BIS_CATALOG.MELEE_2H
        local rawList = (type(archTbl) == "table" and archTbl[brKey]) or (type(archTbl) == "table" and archTbl["60"]) or {}
        for _, item in ipairs(rawList) do
            pushItem(item, nil)
        end
        local roleTbl = ROLE_17SLOT_CATALOG[roleFam] or ROLE_17SLOT_CATALOG.MELEE_PHYS
        local slotMap = (type(roleTbl) == "table" and roleTbl[brKey]) or (type(roleTbl) == "table" and roleTbl["60"]) or {}
        for _, slotName in ipairs(ALL_17_BIS_SLOTS) do
            if not usedSlots[slotName] and type(slotMap[slotName]) == "table" then
                pushItem(slotMap[slotName], slotName)
            end
        end
    end

    table.sort(out, function(a, b)
        if a.collected ~= b.collected then
            return (not a.collected) and b.collected
        end
        if activeMode == "PVP" then
            -- ERR-019: Strictly ascending PvP buy priority (#1 at top -> #2 -> #3 -> ... -> #17 at bottom).
            -- Never let level-lock partition invert higher priority ranks (#1-#13) below lower priority ranks (#14-#17).
            local pa = tonumber(a.buyPriority) or 999
            local pb = tonumber(b.buyPriority) or 999
            if pa ~= pb then
                return pa < pb
            end
            if a.slot ~= b.slot then
                return a.slot < b.slot
            end
            return string.lower(a.name) < string.lower(b.name)
        end
        if (not a.collected) and (a.notYetEquippable ~= b.notYetEquippable) then
            return (not a.notYetEquippable) and b.notYetEquippable
        end
        if a.ease ~= b.ease then
            return a.ease < b.ease
        end
        if a.slot ~= b.slot then
            return a.slot < b.slot
        end
        return string.lower(a.name) < string.lower(b.name)
    end)

    for _, entry in ipairs(out) do
        if not entry.collected then
            table.insert(uncollectedOnly, entry)
        end
    end

    SC._bisListCache[cacheKey] = {
        out = out,
        uncollectedOnly = uncollectedOnly,
        collectedCount = collectedCount,
        activeMode = activeMode,
        orderScopeKey = orderScopeKey,
    }

    return out, uncollectedOnly, collectedCount, activeMode, orderScopeKey
end

-- FU-116: Public PvE Dungeon BiS candidate collector for NS.DungeonBisTracker
-- Always reads PvE tables (even if StatCapsUI is in PvP mode), merges GetSortedBracketBisList
-- + SPEC_BIS_CATALOG (and merges 45-59 + 60 at player level >= 45), respects entry.classes,
-- and dedupes by itemID + normalized name.
function SC:GetDungeonBisCandidates(buildOpt)
    local ta = NS and NS.TalentAdvisor
    local build = buildOpt
    if type(build) ~= "table" then
        build = (ta and type(ta.GetSelectedBuild) == "function") and ta:GetSelectedBuild()
            or { label = "Active Spec", id = "", role = "DPS" }
    end
    local pClass = nil
    if UnitClass then
        local okC, _, ct = pcall(UnitClass, "player")
        if okC and type(ct) == "string" and ct ~= "" then pClass = string.upper(ct) end
    end
    local playerLv = 60
    if UnitLevel then
        local okL, lv = pcall(UnitLevel, "player")
        if okL and type(lv) == "number" and lv > 0 then playerLv = lv end
    end
    local brKey = ResolvePlayerBracketKey()
    local brLabel = BIS_BRACKET_LABELS[brKey] or "Lv 60 BiS"
    local archKey = ResolveBisArchetype(build, pClass)
    local specLabel = tostring(build.label or "Active Spec")

    local bracketsToMerge = { brKey }
    local seenBr = { [brKey] = true }
    if playerLv >= 45 then
        if not seenBr["45-59"] then
            table.insert(bracketsToMerge, "45-59")
            seenBr["45-59"] = true
        end
        if not seenBr["60"] then
            table.insert(bracketsToMerge, "60")
            seenBr["60"] = true
        end
    end

    local equippedSet = BuildEquippedItemSet()
    local C = NS and NS.Compat
    local playerNameCache = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or nil

    local candidates = {}
    local seenKeys = {}

    local function pushCandidate(item, sourceBracket)
        if type(item) ~= "table" or not item.name or item.name == "" then return end
        if pClass then
            if type(item.classes) == "table" and not item.allClasses then
                if item.classes[pClass] ~= true then return end
            end
            if not SC:IsClassEligibleForItem(item.itemID or item.name, pClass) then
                return
            end
        end
        local normName = string.lower(tostring(item.name))
        normName = string.gsub(normName, "^%s+", "")
        normName = string.gsub(normName, "%s+$", "")
        local numID = tonumber(item.itemID) or 0
        local dedupKey = tostring(numID) .. "::" .. normName
        if seenKeys[dedupKey] then return end
        seenKeys[dedupKey] = true

        local isCol, colLoc = IsBisItemCollected(item.itemID, item.name, equippedSet, playerNameCache)
        table.insert(candidates, {
            itemID = (numID > 0) and numID or nil,
            icon = item.icon,
            q = item.q or 3,
            ease = tonumber(item.ease) or 3,
            slot = tostring(item.slot or item.rawSlot or "Gear"),
            rawSlot = tostring(item.rawSlot or item.slot or "Gear"),
            minLevel = tonumber(item.minLevel) or 1,
            name = tostring(item.name),
            boss = tostring(item.boss or "Boss"),
            zone = tostring(item.zone or "Azeroth"),
            note = tostring(item.note or ""),
            classes = item.classes,
            allClasses = item.allClasses,
            bracket = sourceBracket,
            collected = isCol and true or false,
            collectedLoc = colLoc,
        })
    end

    local archTbl = SPEC_BIS_CATALOG[archKey] or SPEC_BIS_CATALOG.MELEE_2H
    for _, bk in ipairs(bracketsToMerge) do
        local sortedList = GetSortedBracketBisList(build, pClass, bk, "PVE")
        if type(sortedList) == "table" then
            for _, item in ipairs(sortedList) do
                pushCandidate(item, bk)
            end
        end
        local rawCat = (type(archTbl) == "table" and type(archTbl[bk]) == "table") and archTbl[bk] or nil
        if rawCat then
            for _, item in ipairs(rawCat) do
                pushCandidate(item, bk)
            end
        end
    end

    return candidates, specLabel, brKey, brLabel
end

-- ============================================================
-- FU-038: O(1) ACTIVE SPEC/BRACKET/MODE BiS LOOKUP (For Bag Badges & Tooltips)
-- ============================================================
local function IndexBisEntryName(map, rawName, entry)
    if type(rawName) ~= "string" or rawName == "" then return end
    local trimmed = rawName:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed ~= "" then
        map[string.lower(trimmed)] = entry
    end
    if string.find(trimmed, "/", 1, true) then
        for part in string.gmatch(trimmed, "([^/]+)") do
            local p = part:gsub("^%s+", ""):gsub("%s+$", "")
            if p ~= "" and #p >= 4 then
                map[string.lower(p)] = entry
            end
        end
    end
end

function SC:GetActiveBisLookup()
    local ta = NS and NS.TalentAdvisor
    local build = (ta and type(ta.GetSelectedBuild) == "function") and ta:GetSelectedBuild() or nil
    local pClass = nil
    local pClassLocal = nil
    if UnitClass then
        local okC, loc, ct = pcall(UnitClass, "player")
        if okC then
            if type(ct) == "string" then pClass = ct end
            if type(loc) == "string" then pClassLocal = loc end
        end
    end
    local brKey = ResolvePlayerBracketKey()
    local activeMode = SC:GetActiveBisMode(build)
    local specKey = GetSpecOverrideKey(build)
    local lookupKey = tostring(specKey) .. "::" .. tostring(pClass or "CLASS") .. "::" .. tostring(brKey) .. "::" .. tostring(activeMode)

    if type(SC._activeBisLookupCache) == "table" and SC._activeBisLookupCache.key == lookupKey then
        return SC._activeBisLookupCache
    end

    local fullList = GetSortedBracketBisList(build, pClass, brKey, activeMode)
    local byItemID = {}
    local byLowerName = {}
    if type(fullList) == "table" then
        for _, entry in ipairs(fullList) do
            if type(entry) == "table" then
                local idNum = tonumber(entry.itemID)
                if idNum and idNum > 0 then
                    byItemID[idNum] = entry
                end
                IndexBisEntryName(byLowerName, entry.name, entry)
            end
        end
    end

    local specLabel = (type(build) == "table" and type(build.label) == "string" and build.label ~= "")
        and build.label
        or (pClassLocal or "Active Spec")
    local modeLabel = (activeMode == "PVP") and "PvP" or "PvE"
    local bracketLabel = BIS_BRACKET_LABELS[brKey] or ("Lv " .. tostring(brKey))

    local cache = {
        key = lookupKey,
        byItemID = byItemID,
        byLowerName = byLowerName,
        specLabel = specLabel,
        mode = activeMode,
        modeLabel = modeLabel,
        bracketKey = brKey,
        bracketLabel = bracketLabel,
    }
    SC._activeBisLookupCache = cache
    return cache
end

function SC:GetActiveBisMatch(itemID, itemName)
    local lookup = SC:GetActiveBisLookup()
    if type(lookup) ~= "table" then return nil end

    local entry = nil
    local idNum = tonumber(itemID)
    if idNum and idNum > 0 then
        entry = lookup.byItemID[idNum]
    end
    if not entry and type(itemName) == "string" and itemName ~= "" then
        entry = lookup.byLowerName[string.lower(itemName)]
    end
    if not entry then return nil end
    return entry, lookup.specLabel, lookup.modeLabel, lookup.bracketLabel, lookup.mode
end

local function GetItemPreviewIcon(itemID, fallbackIcon)
    if itemID then
        if C_Item and type(C_Item.GetItemIconByID) == "function" then
            local ok, ic = pcall(C_Item.GetItemIconByID, itemID)
            if ok and ic then return ic end
        end
        if type(GetItemIcon) == "function" then
            local ok, ic = pcall(GetItemIcon, itemID)
            if ok and ic then return ic end
        end
    end
    return fallbackIcon or 134400
end

local function SetSolidColor(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a)
    else
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        tex:SetVertexColor(r, g, b, a)
    end
end

local function ApplyThickFont(fs, size)
    if not fs or not fs.SetFont then return end
    local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    pcall(fs.SetFont, fs, fontPath, size or 12, "THICKOUTLINE")
    if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) end
    if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 0.9) end
end

local function GetLivePlayerStats()
    local meleeHit = 0
    if GetHitModifier then
        local ok, v = pcall(GetHitModifier)
        if ok and type(v) == "number" then meleeHit = v end
    end

    local rangedHit = meleeHit
    if GetRangedHitModifier then
        local ok, v = pcall(GetRangedHitModifier)
        if ok and type(v) == "number" then rangedHit = v end
    end

    local spellHit = 0
    if GetSpellHitModifier then
        local ok, v = pcall(GetSpellHitModifier)
        if ok and type(v) == "number" then spellHit = v end
    end

    local meleeCrit = 0
    if GetCritChance then
        local ok, v = pcall(GetCritChance)
        if ok and type(v) == "number" then meleeCrit = v end
    end

    local rangedCrit = meleeCrit
    if GetRangedCritChance then
        local ok, v = pcall(GetRangedCritChance)
        if ok and type(v) == "number" then rangedCrit = v end
    end

    local spellCrit = 0
    if GetSpellCritChance then
        for school = 2, 7 do
            local ok, v = pcall(GetSpellCritChance, school)
            if ok and type(v) == "number" and v > spellCrit then spellCrit = v end
        end
    end

    local spellPower = 0
    if GetSpellBonusDamage then
        for school = 2, 7 do
            local ok, v = pcall(GetSpellBonusDamage, school)
            if ok and type(v) == "number" and v > spellPower then spellPower = v end
        end
    end

    local healPower = 0
    if GetSpellBonusHealing then
        local ok, v = pcall(GetSpellBonusHealing)
        if ok and type(v) == "number" then healPower = v end
    end

    local baseDef, modDef = 0, 0
    if UnitDefense then
        local ok, b, m = pcall(UnitDefense, "player")
        if ok then baseDef, modDef = tonumber(b) or 0, tonumber(m) or 0 end
    end
    local totalDef = baseDef + modDef

    local apBase, apPos, apNeg = 0, 0, 0
    if UnitAttackPower then
        local ok, b, p, n = pcall(UnitAttackPower, "player")
        if ok then apBase, apPos, apNeg = tonumber(b) or 0, tonumber(p) or 0, tonumber(n) or 0 end
    end
    local totalAP = apBase + apPos + apNeg

    local rapBase, rapPos, rapNeg = 0, 0, 0
    if UnitRangedAttackPower then
        local ok, b, p, n = pcall(UnitRangedAttackPower, "player")
        if ok then rapBase, rapPos, rapNeg = tonumber(b) or 0, tonumber(p) or 0, tonumber(n) or 0 end
    end
    local totalRAP = rapBase + rapPos + rapNeg

    local expertisePct = nil
    if GetExpertisePercent then
        local ok, mhPct = pcall(GetExpertisePercent)
        if ok and type(mhPct) == "number" then
            expertisePct = mhPct
        end
    end
    if expertisePct == nil and GetExpertise then
        local ok, mhExp = pcall(GetExpertise)
        if ok and type(mhExp) == "number" then
            expertisePct = mhExp * 0.25
        end
    end

    local staminaTotal = 0
    if UnitStat then
        local okS, _, effStam = pcall(UnitStat, "player", 3)
        if okS and type(effStam) == "number" then
            staminaTotal = effStam
        end
    end

    return {
        meleeHit = meleeHit,
        rangedHit = rangedHit,
        spellHit = spellHit,
        meleeCrit = meleeCrit,
        rangedCrit = rangedCrit,
        spellCrit = spellCrit,
        spellPower = spellPower,
        healPower = healPower,
        defense = totalDef,
        ap = totalAP,
        rap = totalRAP,
        expertisePct = expertisePct,
        stamina = staminaTotal,
        staminaHealth = SC:CalculateStaminaHealth(staminaTotal),
    }
end

local function FormatHitTierStatus(label, capPct, effectiveHitPct, talentBonusPct)
    local gearTarget = math.max(0, capPct - (talentBonusPct or 0))
    local remain = math.max(0, capPct - (effectiveHitPct or 0))
    if remain <= 0.05 then
        return string.format("  %s (%.0f%%): |cff00ff00CAPPED|r |cffaaaaaa(Gear Target %.0f%%)|r", label, capPct, gearTarget)
    end
    return string.format("  %s (%.0f%%): |cffff9900Need %.1f%% Gear Hit|r |cffaaaaaa(Gear Target %.0f%%)|r",
        label, capPct, remain, gearTarget)
end

local function FitSpecButtonText(btn, padX)
    if not btn or not btn.GetFontString then return end
    local fs = btn:GetFontString()
    if not fs then return end
    padX = padX or 10
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", padX, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -padX, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end

    local btnW = (btn.GetWidth and btn:GetWidth()) or 0
    local maxW = (btnW > 0 and btnW or 344) - (padX * 2)
    if maxW <= 0 then return end

    local fontPath, _, fontFlags = fs:GetFont()
    fontPath = fontPath or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    for _, size in ipairs({ 12, 11, 10, 9 }) do
        pcall(fs.SetFont, fs, fontPath, size, fontFlags)
        local textW = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or (fs.GetStringWidth and fs:GetStringWidth()) or 0
        if textW <= maxW then
            break
        end
    end
end

function SC:BuildFrame()
    if SC.frame then return SC.frame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineStatCapsFrame", UIParent, template)
    f:SetSize(486, 540)
    f:SetPoint("CENTER", UIParent, "CENTER", 250, 16)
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
            f:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEngineStatCapsFrame")
    end

    -- Official Blizzard Blue & Gold Header Strip
    local hdrBg = f:CreateTexture(nil, "ARTWORK")
    hdrBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    hdrBg:SetHeight(34)
    SetSolidColor(hdrBg, 0.06, 0.16, 0.34, 0.96)
    f.hdrBg = hdrBg

    local hdrLine = f:CreateTexture(nil, "OVERLAY")
    hdrLine:SetPoint("TOPLEFT", hdrBg, "BOTTOMLEFT", 0, 0)
    hdrLine:SetPoint("TOPRIGHT", hdrBg, "BOTTOMRIGHT", 0, 0)
    hdrLine:SetHeight(1)
    SetSolidColor(hdrLine, 0.95, 0.78, 0.18, 0.85)
    f.hdrLine = hdrLine

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    local sourceBadge = nil
    if NS.PlanBuilder and NS.PlanBuilder.CreateSourceBadge then
        sourceBadge = NS.PlanBuilder:CreateSourceBadge(f, true)
        sourceBadge:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    end
    f.sourceBadge = sourceBadge

    -- Explicit left & right padding so title NEVER collides with source badge or close button
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ApplyThickFont(title, 13)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    if sourceBadge then
        title:SetPoint("RIGHT", sourceBadge, "LEFT", -8, 0)
    else
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    end
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    title:SetText("|cff00aeffWOWEngine|r |cffffd100Stat Caps|r")
    f.title = title

    local specPrevBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specPrevBtn:SetSize(24, 24)
    specPrevBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -44)
    specPrevBtn:SetText("<")
    specPrevBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(-1)
        end
    end)
    f.specPrevBtn = specPrevBtn

    local specNextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specNextBtn:SetSize(24, 24)
    specNextBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -44)
    specNextBtn:SetText(">")
    specNextBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(1)
        end
    end)
    f.specNextBtn = specNextBtn

    local specBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specBtn:SetHeight(24)
    specBtn:SetPoint("LEFT", specPrevBtn, "RIGHT", 4, 0)
    specBtn:SetPoint("RIGHT", specNextBtn, "LEFT", -4, 0)
    specBtn:SetText("")
    FitSpecButtonText(specBtn, 10)
    specBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(1)
        end
    end)
    f.specBtn = specBtn

    -- Master Guide Index Ribbon (THICKOUTLINE overlay with explicit left/right padding)
    local guideStrip = CreateFrame("Frame", nil, f, template)
    guideStrip:SetPoint("TOPLEFT", specPrevBtn, "BOTTOMLEFT", 0, -6)
    guideStrip:SetPoint("TOPRIGHT", specNextBtn, "BOTTOMRIGHT", 0, -6)
    guideStrip:SetHeight(20)
    if guideStrip.SetBackdrop then
        pcall(function()
            guideStrip:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            guideStrip:SetBackdropColor(0.03, 0.08, 0.18, 0.96)
            guideStrip:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.75)
        end)
    end
    local guideTxt = guideStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ApplyThickFont(guideTxt, 9)
    guideTxt:SetPoint("LEFT", guideStrip, "LEFT", 8, 0)
    guideTxt:SetPoint("RIGHT", guideStrip, "RIGHT", -8, 0)
    guideTxt:SetJustifyH("LEFT")
    if guideTxt.SetWordWrap then guideTxt:SetWordWrap(false) end
    f.guideTxt = guideTxt
    f.guideStrip = guideStrip

    -- ERR-086: Strictly Clipped Scrollable Body Container for Stat Caps (ends 10px cleanly above bisBox!)
    local bodyBox = CreateFrame("Frame", nil, f, template)
    bodyBox:SetPoint("TOPLEFT", guideStrip, "BOTTOMLEFT", 0, -6)
    bodyBox:SetPoint("TOPRIGHT", guideStrip, "BOTTOMRIGHT", 0, -6)
    bodyBox:SetHeight(238)
    if bodyBox.SetClipsChildren then pcall(bodyBox.SetClipsChildren, bodyBox, true) end
    if bodyBox.SetBackdrop then
        pcall(function()
            bodyBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            bodyBox:SetBackdropColor(0.03, 0.07, 0.16, 0.92)
            bodyBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.50)
        end)
    end
    f.bodyBox = bodyBox

    local bodyScroll = CreateFrame("ScrollFrame", "WOWEngineStatCapsBodyScroll", bodyBox, "UIPanelScrollFrameTemplate")
    bodyScroll:SetPoint("TOPLEFT", bodyBox, "TOPLEFT", 6, -6)
    bodyScroll:SetPoint("BOTTOMRIGHT", bodyBox, "BOTTOMRIGHT", -26, 6)
    if bodyScroll.SetClipsChildren then pcall(bodyScroll.SetClipsChildren, bodyScroll, true) end
    f.bodyScroll = bodyScroll

    local bodyChild = CreateFrame("Frame", nil, bodyScroll)
    bodyChild:SetSize(420, 224)
    bodyScroll:SetScrollChild(bodyChild)
    f.bodyChild = bodyChild

    local body = bodyChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", bodyChild, "TOPLEFT", 4, -2)
    body:SetWidth(412)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    if body.SetWordWrap then body:SetWordWrap(true) end
    if body.SetSpacing then body:SetSpacing(2) end
    f.body = body

    -- FU-017: Bracket-Appropriate Spec BiS Panel (WoW: Forever 1.60.1 Data Only; 10px strict gap below bodyBox)
    local bisBox = CreateFrame("Frame", nil, f, template)
    bisBox:SetPoint("TOPLEFT", bodyBox, "BOTTOMLEFT", 0, -10)
    bisBox:SetPoint("TOPRIGHT", bodyBox, "BOTTOMRIGHT", 0, -10)
    bisBox:SetHeight(134)
    if bisBox.SetBackdrop then
        pcall(function()
            bisBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            bisBox:SetBackdropColor(0.03, 0.07, 0.16, 0.94)
            bisBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.65)
        end)
    end
    f.bisBox = bisBox

    local bisHdr = bisBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bisHdr:SetPoint("TOPLEFT", bisBox, "TOPLEFT", 8, -6)
    bisHdr:SetJustifyH("LEFT")
    if bisHdr.SetWordWrap then bisHdr:SetWordWrap(false) end
    if bisHdr.SetMaxLines then bisHdr:SetMaxLines(1) end
    bisHdr:SetText("|cffffd100Top 3 BiS|r")
    f.bisHdr = bisHdr

    local bracketBtn = CreateFrame("Button", nil, bisBox, "UIPanelButtonTemplate")
    bracketBtn:SetSize(92, 18)
    bracketBtn:SetPoint("TOPRIGHT", bisBox, "TOPRIGHT", -6, -4)
    bracketBtn:SetScript("OnClick", function()
        local cur = SC.bracketOverride or "AUTO"
        local nxt = "AUTO"
        for i, k in ipairs(BIS_BRACKET_ORDER) do
            if k == cur then
                nxt = BIS_BRACKET_ORDER[(i % #BIS_BRACKET_ORDER) + 1]
                break
            end
        end
        SC.bracketOverride = (nxt == "AUTO") and nil or nxt
        SC:Refresh()
        if SC.fullBisFrame and SC.fullBisFrame:IsShown() then
            SC:RefreshFullBracketBis()
        end
    end)
    f.bracketBtn = bracketBtn

    local fullBisBtn = CreateFrame("Button", "WOWEngineFullBracketBisBtn", bisBox, "UIPanelButtonTemplate")
    fullBisBtn:SetSize(92, 18)
    fullBisBtn:SetPoint("RIGHT", bracketBtn, "LEFT", -4, 0)
    fullBisBtn:SetText("Full BiS")
    FitSpecButtonText(fullBisBtn, 4)
    fullBisBtn:SetScript("OnClick", function()
        SC:ToggleFullBracketBis()
    end)
    fullBisBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Full Bracket BiS Pop-Out|r")
        GameTooltip:AddLine("Opens a dedicated window listing ALL 17 verified WoW: Forever (1.60.1) BiS slots for this spec, mode, and bracket (including custom PvP buy order).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fullBisBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.fullBisBtn = fullBisBtn

    local modeBtn = CreateFrame("Button", "WOWEngineStatCapsModeBtn", bisBox, "UIPanelButtonTemplate")
    modeBtn:SetSize(74, 18)
    modeBtn:SetPoint("RIGHT", fullBisBtn, "LEFT", -4, 0)
    modeBtn:SetText("Mode: PvE")
    FitSpecButtonText(modeBtn, 4)
    modeBtn:SetScript("OnClick", function()
        SC:ToggleBisMode()
    end)
    modeBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local curMode, isOv = SC:GetActiveBisMode(nil)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cff00aeffWOWEngine|r |cffffd100BiS Mode Toggle (PvP / PvE)|r")
        GameTooltip:AddLine("Current Mode: " .. (curMode == "PVP" and "|cffff6655PvP|r" or "|cff44ddffPvE|r") .. (isOv and " |cffaaaaaa(Manual Override)|r" or " |cffaaaaaa(Auto by Spec)|r"), 1, 1, 1)
        GameTooltip:AddLine("Click to switch between verified WoW: Forever (1.60.1) PvP Honor/Mark/Seal BiS and PvE Dungeon/Raid BiS. Persists across /reload.", 0.85, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    modeBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.modeBtn = modeBtn
    bisHdr:SetPoint("RIGHT", modeBtn, "LEFT", -6, 0)

    local bisAllDoneFS = bisBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bisAllDoneFS:SetPoint("CENTER", bisBox, "CENTER", 0, -10)
    bisAllDoneFS:SetWidth(420)
    bisAllDoneFS:SetJustifyH("CENTER")
    bisAllDoneFS:SetText("|cff00ff00All BiS items in this bracket collected!|r Click |cffffd100Full Bracket BiS|r to review.")
    bisAllDoneFS:Hide()
    f.bisAllDoneFS = bisAllDoneFS

    f.bisRows = {}
    for idx = 1, 3 do
        local row = CreateFrame("Button", nil, bisBox)
        row:SetPoint("TOPLEFT", bisBox, "TOPLEFT", 6, -26 - (idx - 1) * 34)
        row:SetPoint("TOPRIGHT", bisBox, "TOPRIGHT", -6, -26 - (idx - 1) * 34)
        row:SetHeight(32)

        local rBg = row:CreateTexture(nil, "BACKGROUND")
        rBg:SetAllPoints(row)
        row.bg = rBg

        local rHl = row:CreateTexture(nil, "HIGHLIGHT")
        rHl:SetAllPoints(row)
        SetSolidColor(rHl, 0.20, 0.48, 0.85, 0.24)

        local icFrame = CreateFrame("Frame", nil, row)
        icFrame:SetSize(24, 24)
        icFrame:SetPoint("LEFT", row, "LEFT", 4, 0)
        local icTex = icFrame:CreateTexture(nil, "ARTWORK")
        icTex:SetAllPoints(icFrame)
        icTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.iconTex = icTex

        local line1 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        line1:SetPoint("TOPLEFT", icFrame, "TOPRIGHT", 6, 0)
        line1:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -2)
        line1:SetJustifyH("LEFT")
        if line1.SetWordWrap then line1:SetWordWrap(false) end
        row.line1 = line1

        local line2 = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        line2:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -1)
        line2:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -15)
        line2:SetJustifyH("LEFT")
        if line2.SetWordWrap then line2:SetWordWrap(false) end
        row.line2 = line2

        row:SetScript("OnClick", function()
            SC:OpenFullBracketBis()
        end)

        row:SetScript("OnEnter", function(self)
            if not GameTooltip or type(self.bisData) ~= "table" then return end
            local d = self.bisData
            local C = NS and NS.Compat
            local function addExtra(tt, hasBlizz)
                if not hasBlizz then
                    local qHex = QUALITY_HEX[d.q] or "|cff0070dd"
                    tt:AddLine(qHex .. tostring(d.name) .. "|r |cffaaaaaa(" .. tostring(d.slot or "Gear") .. ")|r")
                end
                if d.pvpMode then
                    local rkStr = (tonumber(d.pvpRank) or 0) > 0 and ("Rank " .. tostring(d.pvpRank)) or "No Rank Req"
                    tt:AddLine(string.format("PvP Buy Priority: |cffffd100#%d|r   Req: |cffff6655%s|r", tonumber(d.buyPriority) or 1, rkStr), 1, 1, 1)
                    if (tonumber(d.honorCost) or 0) > 0 or d.marksText then
                        tt:AddLine(string.format("Cost: |cffffd100%s|r  |  Marks: |cff66ccff%s|r", FormatHonorCompact(d.honorCost), tostring(d.marksText or "None")), 1, 1, 1)
                    end
                    if d.upgradePath then
                        tt:AddLine("Upgrade Path: |cffa335ee" .. tostring(d.upgradePath) .. "|r", 0.9, 0.8, 1.0, true)
                    end
                else
                    local easeTxt = EASE_BADGES[d.ease] or "|cff88ccff[Dungeon]|r"
                    tt:AddLine("Acquisition Ease: " .. easeTxt .. "   Status: |cffff9900Uncollected|r", 1, 1, 1)
                end
                tt:AddLine("Vendor / Source: |cffffd100" .. tostring(d.boss or "Dungeon") .. "|r", 1, 1, 1)
                tt:AddLine("Zone / Location: |cff00aeff" .. tostring(d.zone or "Azeroth") .. "|r", 0.85, 0.95, 1.0)
                if d.note then
                    tt:AddLine("Why BiS: " .. tostring(d.note), 0.75, 1.0, 0.75, true)
                end
                if d.uniqueEquippedGroup and SC.UNIQUE_EQUIPPED_GROUPS and SC.UNIQUE_EQUIPPED_GROUPS[d.uniqueEquippedGroup] then
                    tt:AddLine("|cffff9900" .. tostring(SC.UNIQUE_EQUIPPED_GROUPS[d.uniqueEquippedGroup].label) .. "|r", 1.0, 0.75, 0.35, true)
                end
                tt:AddLine("Bracket: |cffffffff" .. tostring(self.bracketLabel or "WoW: Forever") .. "|r (WoW: Forever 1.60.1)", 0.7, 0.7, 0.7)
                tt:AddLine("|cff00ff88Click to open Full Bracket BiS pop-out.|r", 0.7, 1.0, 0.7)
            end
            if C and type(C.ShowBlizzardItemTooltip) == "function" then
                C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, f, addExtra)
            else
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:ClearLines()
                addExtra(GameTooltip, false)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        f.bisRows[idx] = row
    end

    -- Footer Action Buttons (spaced cleanly with zero overlap)
    local planFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    planFoot:SetSize(96, 22)
    planFoot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 11)
    planFoot:SetText("Plan Builder")
    planFoot:SetScript("OnClick", function()
        if NS.PlanBuilder and NS.PlanBuilder.Show then NS.PlanBuilder:Show() end
    end)

    local guideFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    guideFoot:SetSize(88, 22)
    guideFoot:SetPoint("LEFT", planFoot, "RIGHT", 6, 0)
    guideFoot:SetText("Spec Guide")
    guideFoot:SetScript("OnClick", function()
        if NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
            pcall(function() NS.GuideReferenceUI:Toggle() end)
        end
    end)

    local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFoot:SetSize(72, 22)
    closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 11)
    closeFoot:SetText("Close")
    closeFoot:SetScript("OnClick", function() f:Hide() end)

    if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
        local tBtn = NS.Theme:CreateThemeToggleButton(f, { height = 22, minWidth = 114 })
        if tBtn then
            tBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
        end
    end

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = hdrBg,
            headerHeight = 34,
            closeBtn = closeBtn,
            titleFS = title,
            subPanels = { guideStrip, bodyBox, bisBox },
            onThemeChanged = function(frame, _, spec)
                if type(spec) ~= "table" then return end
                local evenC = spec.rowEvenColor or { 0.04, 0.10, 0.21, 0.60 }
                local oddC = spec.rowOddColor or { 0.04, 0.10, 0.21, 0.35 }
                if type(frame.bisRows) == "table" then
                    for idx, r in ipairs(frame.bisRows) do
                        if r and r.bg then
                            local c = (idx % 2 == 0) and evenC or oddC
                            SetSolidColor(r.bg, c[1], c[2], c[3], c[4])
                        end
                    end
                end
            end,
        })
    end

    SC.frame = f
    return f
end

function SC:Refresh()
    if not SC.frame or not SC.frame:IsShown() then return end
    local ta = NS.TalentAdvisor
    local build = (ta and ta.GetSelectedBuild) and ta:GetSelectedBuild() or nil
    local stats = GetLivePlayerStats()
    if not build then return end

    SC.frame.specBtn:SetText(tostring(build.label or "Spec") .. " (Click to Switch)")
    FitSpecButtonText(SC.frame.specBtn, 10)

    local activeGrp = (ta and ta.GetActiveSpecGroup) and ta:GetActiveSpecGroup() or 1
    if SC.frame.sourceBadge and NS.PlanBuilder and NS.PlanBuilder.GetSourceInfo then
        SC.frame.sourceBadge:SetSource(NS.PlanBuilder:GetSourceInfo(activeGrp, build))
    end

    local summary = (ta and ta.GetActiveGuideSummary) and ta:GetActiveGuideSummary(build) or nil
    if SC.frame.guideTxt then
        if summary then
            local slotPart = (summary.slot and summary.slot ~= "") and (" |cff00ff00[" .. tostring(summary.slot) .. "]|r") or ""
            SC.frame.guideTxt:SetText(string.format("%s[%s]|r |cffffd100%s|r |cff88ccff[%s]|r%s",
                summary.sourceColor or "|cff00aeff", tostring(summary.sourceLabel or "WOWENGINE"),
                tostring(summary.allocation or "51/51"),
                tostring(summary.bracketLabel or "Lv 10-60"), slotPart))
        else
            SC.frame.guideTxt:SetText("|cff00aeff[WOWENGINE]|r |cffffd10051/51|r |cff88ccff[Lv 10-60]|r")
        end
    end

    local caps = build.caps or {}
    local planLabel = (NS.PlanBuilder and NS.PlanBuilder.GetPlanDisplayLabel) and NS.PlanBuilder:GetPlanDisplayLabel() or "PvE"
    local pClassTop = nil
    if UnitClass then
        local okCT, _, ctTop = pcall(UnitClass, "player")
        if okCT and type(ctTop) == "string" then pClassTop = ctTop end
    end
    local roleStr = tostring(build.role or "DPS")
    local roleLow = string.lower(roleStr)
    local isTank = (caps.defense and caps.defense > 0) or (string.find(roleLow, "tank", 1, true) ~= nil)
    -- ERR-089: PvP Hunters (role = "PvP") must always read Ranged Hit & Ranged Crit!
    local isRanged = (pClassTop == "HUNTER") or (string.find(roleLow, "ranged", 1, true) ~= nil)
    local isMelee = isTank or (string.find(roleLow, "melee", 1, true) ~= nil) or (string.find(roleLow, "feral", 1, true) ~= nil)
    local isCaster = (caps.spellHit and caps.spellHit > 0) or (string.find(roleLow, "caster", 1, true) ~= nil)
    local isHealer = (string.find(roleLow, "healer", 1, true) ~= nil)
    local usesPhysicalHit = (caps.meleeHit and caps.meleeHit > 0) or isMelee or isRanged
    local usesSpellHit = isCaster or (not usesPhysicalHit and not isHealer)

    local talHit = (ta and ta.GetLiveTalentHitBonus) and ta:GetLiveTalentHitBonus(build) or {
        meleeTotal = 0, meleeConditional = 0, spellTotal = 0, spellConditional = 0, sources = {}, fromLive = false,
    }

    local lines = {
        "|cff00aeffPlan Focus:|r |cffffd100" .. planLabel .. "|r   |   |cffffd100Role:|r " .. roleStr,
        "|cffffd100Weapon:|r " .. tostring(build.weapon or "Class Standard"),
        "|cffffd100Priority:|r " .. tostring(build.priority or "Hit Cap > Crit > Primary Stat"),
        "",
    }

    -- Section 1: Unified Hit Caps (PvP Lv 60 / Dungeon Lv 62 / Raid Boss Lv 63) + Remaining Gear Hit Needed
    if usesPhysicalHit then
        local livePhysHit = isRanged and stats.rangedHit or stats.meleeHit
        local effPhysHit = livePhysHit + (talHit.meleeConditional or 0)
        local pClass = nil
        if UnitClass then
            local okC, _, ct = pcall(UnitClass, "player")
            if okC and type(ct) == "string" then pClass = ct end
        end
        local physLabel = isRanged and "Ranged Hit" or ((pClass == "PALADIN") and "Melee / Judgement Hit" or "Melee Hit")
        local talNote = ""
        if (talHit.meleeTotal or 0) > 0 then
            talNote = string.format(" |cff00ff88(+%d%% Talents%s)|r",
                talHit.meleeTotal, talHit.fromLive and "" or " planned")
        end
        table.insert(lines, string.format("|cff00aeff%s Caps (WoW: Forever 1.60.1):|r Live |cffffd100%.1f%%|r%s",
            physLabel, effPhysHit, talNote))
        table.insert(lines, FormatHitTierStatus("PvP Lv 60", HIT_CAPS.melee.pvp, effPhysHit, talHit.meleeTotal))
        table.insert(lines, FormatHitTierStatus("Dungeon Lv 62", HIT_CAPS.melee.dungeon, effPhysHit, talHit.meleeTotal))
        table.insert(lines, FormatHitTierStatus("Raid Boss Lv 63", HIT_CAPS.melee.raid, effPhysHit, talHit.meleeTotal))
    end

    if usesSpellHit then
        local effSpellHit = stats.spellHit + (talHit.spellConditional or 0)
        local talNote = ""
        if (talHit.spellTotal or 0) > 0 then
            talNote = string.format(" |cff00ff88(+%d%% Talents%s)|r",
                talHit.spellTotal, talHit.fromLive and "" or " planned")
        end
        table.insert(lines, string.format("|cff00aeffSpell Hit Caps (WoW: Forever 1.60.1):|r Live |cffffd100%.1f%%|r%s",
            effSpellHit, talNote))
        table.insert(lines, FormatHitTierStatus("PvP Lv 60", HIT_CAPS.spell.pvp, effSpellHit, talHit.spellTotal))
        table.insert(lines, FormatHitTierStatus("Dungeon Lv 62", HIT_CAPS.spell.dungeon, effSpellHit, talHit.spellTotal))
        table.insert(lines, FormatHitTierStatus("Raid Boss Lv 63", HIT_CAPS.spell.raid, effSpellHit, talHit.spellTotal))
    end

    if type(talHit.sources) == "table" and #talHit.sources > 0 then
        table.insert(lines, "  |cff88ccffSpec Hit Talents:|r " .. table.concat(talHit.sources, ", "))
    end

    -- Section 2: Expertise 6.5% Soft Cap & Defense 440 Raid Boss Crit-Immunity Cap
    if isMelee or isTank then
        table.insert(lines, "")
        table.insert(lines, "|cff00aeffMelee & Tank Combat Caps:|r")
        if stats.expertisePct ~= nil then
            local okExp = stats.expertisePct >= EXPERTISE_SOFT_CAP_PCT
            local remExp = math.max(0, EXPERTISE_SOFT_CAP_PCT - stats.expertisePct)
            table.insert(lines, string.format("  Expertise Soft Cap: %s%.2f%% / %.1f%% (%s)|r",
                okExp and "|cff00ff00" or "|cffff9900", stats.expertisePct, EXPERTISE_SOFT_CAP_PCT,
                okExp and "CAPPED" or string.format("Need %.2f%%", remExp)))
        else
            table.insert(lines, "  Expertise Soft Cap: |cffffd1006.5%|r |cffaaaaaa(26 Expertise — 0% Boss Dodge from behind)|r")
        end
    end

    if isTank then
        local defTarget = DEFENSE_RAID_CRIT_IMMUNE
        local okDef = stats.defense >= defTarget
        local remDef = math.max(0, defTarget - stats.defense)
        table.insert(lines, string.format("  Defense (Lv 63 Raid Crit-Immune): %s%d / %d (%s)|r",
            okDef and "|cff00ff00" or "|cffff9900", stats.defense, defTarget,
            okDef and "CAPPED" or string.format("Need +%d Def", remDef)))
    end

    -- Section 3: Unified Crit Rules & Live Throughput
    table.insert(lines, "")
    table.insert(lines, "|cff00aeffUnified Crit & Power:|r")
    local liveCrit = isRanged and stats.rangedCrit or (usesSpellHit and not usesPhysicalHit and stats.spellCrit or stats.meleeCrit)
    local critTarget = tonumber(caps.critTarget) or 0
    if critTarget > 0 then
        local okC = liveCrit >= critTarget
        table.insert(lines, string.format("  Crit Target: %s%.1f%% / %d%%|r |cffaaaaaa(PvE/PvP Scaling Milestone)|r",
            okC and "|cff00ff00" or "|cffffd100", liveCrit, critTarget))
    else
        table.insert(lines, string.format("  Live Crit: |cffffd100%.1f%%|r", liveCrit))
    end
    if usesSpellHit and not usesPhysicalHit then
        table.insert(lines, "  |cffaaaaaaSpell Crit: 150% base dmg (200% w/ Ruin/Ice Shards/Vengeance)|r")
    else
        table.insert(lines, "  |cffaaaaaaMelee/Ranged Crit: 200% base; Boss Hit/Exp lifts white crit cap|r")
    end
    table.insert(lines, string.format("  AP: |cffffd100%d|r  |  RAP: |cffffd100%d|r  |  SP: |cffffd100%d|r  |  Heal: |cffffd100%d|r",
        stats.ap, stats.rap, stats.spellPower, stats.healPower))
    if (stats.stamina or 0) > 0 then
        table.insert(lines, string.format("  Stamina: |cffffd100%d|r (+|cff00ff88%d HP|r @ %d HP/Stam > %d)",
            stats.stamina, stats.staminaHealth or 0, SC.HEALTH_PER_STAMINA, SC.HEALTH_PER_STAMINA_THRESHOLD))
    end
    local pClassStat = nil
    if UnitClass then
        local okCS, _, ctS = pcall(UnitClass, "player")
        if okCS and type(ctS) == "string" then pClassStat = ctS end
    end
    -- ERR-086 / ERR-089: Keep Stat Caps crisp & class-focused (max 1 compact verified 1.60.1 tip per class!)
    local CLASS_FOREVER_TIPS = {
        WARRIOR = "|cff88ccffWarrior Tip:|r Furious Precision is Off-Hand Hit only; gear full yellow Hit (5% PvP / 8% Raid).",
        PALADIN = "|cff88ccffPaladin Tip:|r Holy Shock +20% (21/0/30 Shockadin); JoC skips weapon procs; Libram of Law +4% JoC.",
        HUNTER  = "|cff88ccffHunter Tip:|r Pet Hit scales from Ranged Hit; Surefooted 3/3 = +3% Hit; Explosive Trap procs Entrapment.",
        ROGUE   = "|cff88ccffRogue Tip:|r Precision 3/3 = +3% Hit; Grimstitch 3pc cuts Kidney Shot CD by 3s; 6.5% Expertise Raid cap.",
        PRIEST  = "|cff88ccffPriest Tip:|r Shadow Focus = 1% Hit/rk (3/5 = 3% PvP); Holy Precision = 6%/rk; Chastise works in Shadowform.",
        SHAMAN  = "|cff88ccffShaman Tip:|r Ele/Resto have 0% Hit talents (gear full Hit); Enh Maelstrom = +1-9% Spell Hit; use Totems.",
        MAGE    = "|cff88ccffMage Tip:|r Frost Precision = +2% ALL Spell Hit/rk (2/3 = 4% PvP, 3/3 = 6% Raid); zero hit bleed talents.",
        WARLOCK = "|cff88ccffWarlock Tip:|r Suppression = 1% ALL Spell Hit/rk (3/5 = 3% PvP, 5/5 = 5% Raid); Pandemic 2.0x DoTs.",
        DRUID   = "|cff88ccffDruid Tip:|r Zero Druid hit talents in 1.60.1 (gear full Hit); Naturalist 5/5 = +10% Cat/Bear dmg; use Idols.",
    }
    if pClassStat and CLASS_FOREVER_TIPS[pClassStat] then
        table.insert(lines, "  " .. CLASS_FOREVER_TIPS[pClassStat])
    end

    SC.frame.body:SetText(table.concat(lines, "\n"))
    if SC.frame.bodyChild and SC.frame.body then
        local textH = (SC.frame.body.GetStringHeight and SC.frame.body:GetStringHeight()) or (#lines * 14)
        SC.frame.bodyChild:SetHeight(math.max(216, math.ceil(textH) + 12))
    end
    if SC.frame.bodyScroll then
        if SC.frame.bodyScroll.SetVerticalScroll then pcall(SC.frame.bodyScroll.SetVerticalScroll, SC.frame.bodyScroll, 0) end
        if SC.frame.bodyScroll.UpdateScrollChildRect then pcall(SC.frame.bodyScroll.UpdateScrollChildRect, SC.frame.bodyScroll) end
    end

    -- Populate FU-017 Top-3 Easiest UNCOLLECTED Spec BiS Rows (WoW: Forever 1.60.1)
    local pClass = nil
    if UnitClass then
        local okC, _, ct = pcall(UnitClass, "player")
        if okC and type(ct) == "string" then pClass = ct end
    end
    local brKey, isAuto = ResolvePlayerBracketKey()
    local brLabel = BIS_BRACKET_LABELS[brKey] or "Lv 60 BiS"
    local fullList, uncollectedOnly, collectedCount, activeMode = GetSortedBracketBisList(build, pClass, brKey)
    local totalCount = #fullList

    if SC.frame.modeBtn then
        SC.frame.modeBtn:SetText((activeMode == "PVP") and "|cffff6655Mode: PvP|r" or "|cff44ddffMode: PvE|r")
        FitSpecButtonText(SC.frame.modeBtn, 4)
    end
    if SC.frame.bracketBtn then
        SC.frame.bracketBtn:SetText(isAuto and ("Auto: " .. brLabel) or brLabel)
        FitSpecButtonText(SC.frame.bracketBtn, 6)
    end
    if SC.frame.bisHdr then
        local modeTitle = (activeMode == "PVP") and "|cffff6655Top 3 PvP BiS|r" or "|cffffd100Top 3 PvE BiS|r"
        SC.frame.bisHdr:SetText(string.format("%s |cff88ccff(%d/%d)|r", modeTitle, collectedCount, totalCount))
    end

    local themeSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
    local evenC = (themeSpec and themeSpec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.60 }
    local oddC = (themeSpec and themeSpec.rowOddColor) or { 0.04, 0.10, 0.21, 0.35 }

    if #uncollectedOnly == 0 then
        if SC.frame.bisAllDoneFS then SC.frame.bisAllDoneFS:Show() end
        if type(SC.frame.bisRows) == "table" then
            for _, row in ipairs(SC.frame.bisRows) do
                row.bisData = nil
                row:Hide()
            end
        end
    else
        if SC.frame.bisAllDoneFS then SC.frame.bisAllDoneFS:Hide() end
        if type(SC.frame.bisRows) == "table" then
            for idx, row in ipairs(SC.frame.bisRows) do
                local item = uncollectedOnly[idx]
                if item then
                    row.bisData = item
                    row.bracketLabel = brLabel
                    if row.bg then
                        local c = (idx % 2 == 0) and evenC or oddC
                        SetSolidColor(row.bg, c[1], c[2], c[3], c[4])
                    end
                    if row.iconTex then
                        row.iconTex:SetTexture(GetItemPreviewIcon(item.itemID, item.icon))
                    end
                    local qHex = QUALITY_HEX[item.q] or "|cff0070dd"
                    if item.pvpMode then
                        local prioTag = string.format("|cffff6655[#%d]|r", tonumber(item.buyPriority) or idx)
                        row.line1:SetText(string.format("%s %s%s|r |cffaaaaaa[%s]|r",
                            prioTag, qHex, tostring(item.name or "BiS"), tostring(item.slot or "Slot")))
                        local rkPart = (tonumber(item.pvpRank) or 0) > 0 and ("Rk " .. tostring(item.pvpRank) .. " • ") or ""
                        local hPart = (tonumber(item.honorCost) or 0) > 0 and (FormatHonorCompact(item.honorCost) .. " • ") or ""
                        row.line2:SetText(string.format("|cffffd100%s%s%s|r • |cff88ccff%s|r",
                            rkPart, hPart, tostring(item.marksText or "BG Reward"), tostring(item.zone or "Capital")))
                    else
                        local easeTag = EASE_BADGES[item.ease] or "|cff88ccff[Dungeon]|r"
                        row.line1:SetText(string.format("%s %s%s|r |cffaaaaaa[%s]|r",
                            easeTag, qHex, tostring(item.name or "BiS"), tostring(item.slot or "Slot")))
                        row.line2:SetText(string.format("|cffffd100%s|r • |cff88ccff%s|r",
                            tostring(item.boss or "Boss"), tostring(item.zone or "Zone")))
                    end
                    row:Show()
                else
                    row.bisData = nil
                    row:Hide()
                end
            end
        end
    end

    -- Dynamic height sizing so stat caps bodyBox, bisBox, and footer buttons NEVER clip or collide
    local bodyH = (SC.frame.body.GetStringHeight and SC.frame.body:GetStringHeight()) or (#lines * 14)
    if type(bodyH) ~= "number" or bodyH <= 0 then
        bodyH = #lines * 14
    end
    local boxH = math.max(150, math.min(325, math.ceil(bodyH) + 18))
    if SC.frame.bodyBox then
        SC.frame.bodyBox:SetHeight(boxH)
    end
    local targetHeight = math.max(462, math.min(675, boxH + 286))
    SC.frame:SetHeight(targetHeight)

    if SC.fullBisFrame and SC.fullBisFrame:IsShown() then
        SC:RefreshFullBracketBis()
    end
end

-- FU-017: Dedicated Dual-Themed Full-Bracket BiS Pop-Out Window (WoW: Forever 1.60.1)
function SC:BuildFullBracketBisFrame()
    if SC.fullBisFrame then return SC.fullBisFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineFullBracketBisFrame", UIParent, template)
    f:SetSize(624, 512)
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
            f:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEngineFullBracketBisFrame")
    end

    local hdrBg = f:CreateTexture(nil, "ARTWORK")
    hdrBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    hdrBg:SetHeight(34)
    SetSolidColor(hdrBg, 0.06, 0.16, 0.34, 0.96)
    f.hdrBg = hdrBg

    local hdrLine = f:CreateTexture(nil, "OVERLAY")
    hdrLine:SetPoint("TOPLEFT", hdrBg, "BOTTOMLEFT", 0, 0)
    hdrLine:SetPoint("TOPRIGHT", hdrBg, "BOTTOMRIGHT", 0, 0)
    hdrLine:SetHeight(1)
    SetSolidColor(hdrLine, 0.95, 0.78, 0.18, 0.85)
    f.hdrLine = hdrLine

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ApplyThickFont(title, 13)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    title:SetText("|cff00aeffWOWEngine|r |cffffd100Full Bracket BiS (WoW: Forever 1.60.1)|r")
    f.title = title

    -- Control Strip (Spec label + Bracket Cycle + Refresh)
    local ctrlStrip = CreateFrame("Frame", nil, f, template)
    ctrlStrip:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -44)
    ctrlStrip:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -44)
    ctrlStrip:SetHeight(28)
    if ctrlStrip.SetBackdrop then
        pcall(function()
            ctrlStrip:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            ctrlStrip:SetBackdropColor(0.03, 0.08, 0.18, 0.95)
            ctrlStrip:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.65)
        end)
    end
    f.ctrlStrip = ctrlStrip

    local refreshBtn = CreateFrame("Button", nil, ctrlStrip, "UIPanelButtonTemplate")
    refreshBtn:SetSize(64, 20)
    refreshBtn:SetPoint("RIGHT", ctrlStrip, "RIGHT", -6, 0)
    refreshBtn:SetText("Refresh")
    refreshBtn:SetScript("OnClick", function()
        SC:RefreshFullBracketBis()
        if SC.frame and SC.frame:IsShown() then SC:Refresh() end
    end)

    local brBtn = CreateFrame("Button", nil, ctrlStrip, "UIPanelButtonTemplate")
    brBtn:SetSize(108, 20)
    brBtn:SetPoint("RIGHT", refreshBtn, "LEFT", -4, 0)
    brBtn:SetScript("OnClick", function()
        local cur = SC.bracketOverride or "AUTO"
        local nxt = "AUTO"
        for i, k in ipairs(BIS_BRACKET_ORDER) do
            if k == cur then
                nxt = BIS_BRACKET_ORDER[(i % #BIS_BRACKET_ORDER) + 1]
                break
            end
        end
        SC.bracketOverride = (nxt == "AUTO") and nil or nxt
        SC:RefreshFullBracketBis()
        if SC.frame and SC.frame:IsShown() then SC:Refresh() end
    end)
    f.brBtn = brBtn

    local modeBtn = CreateFrame("Button", "WOWEngineFullBisModeBtn", ctrlStrip, "UIPanelButtonTemplate")
    modeBtn:SetSize(82, 20)
    modeBtn:SetPoint("RIGHT", brBtn, "LEFT", -4, 0)
    modeBtn:SetText("Mode: PvE")
    FitSpecButtonText(modeBtn, 4)
    modeBtn:SetScript("OnClick", function()
        SC:ToggleBisMode()
    end)
    modeBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local curMode, isOv = SC:GetActiveBisMode(nil)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cff00aeffWOWEngine|r |cffffd100BiS Mode Toggle (PvP / PvE)|r")
        GameTooltip:AddLine("Current Mode: " .. (curMode == "PVP" and "|cffff6655PvP|r" or "|cff44ddffPvE|r") .. (isOv and " |cffaaaaaa(Manual Override)|r" or " |cffaaaaaa(Auto by Spec)|r"), 1, 1, 1)
        GameTooltip:AddLine("Switch between verified WoW: Forever (1.60.1) PvP Honor/Mark/Emboldened Seal BiS and PvE Dungeon/Raid BiS.", 0.85, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    modeBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.modeBtn = modeBtn

    local specLbl = ctrlStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specLbl:SetPoint("LEFT", ctrlStrip, "LEFT", 8, 0)
    specLbl:SetPoint("RIGHT", modeBtn, "LEFT", -8, 0)
    specLbl:SetJustifyH("LEFT")
    if specLbl.SetWordWrap then specLbl:SetWordWrap(false) end
    if specLbl.SetMaxLines then specLbl:SetMaxLines(1) end
    f.specLbl = specLbl

    -- Summary Banner
    local summaryStrip = CreateFrame("Frame", nil, f, template)
    summaryStrip:SetPoint("TOPLEFT", ctrlStrip, "BOTTOMLEFT", 0, -6)
    summaryStrip:SetPoint("TOPRIGHT", ctrlStrip, "BOTTOMRIGHT", 0, -6)
    summaryStrip:SetHeight(22)
    if summaryStrip.SetBackdrop then
        pcall(function()
            summaryStrip:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            summaryStrip:SetBackdropColor(0.03, 0.07, 0.16, 0.92)
            summaryStrip:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.45)
        end)
    end
    f.summaryStrip = summaryStrip

    local summaryFS = summaryStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryFS:SetPoint("LEFT", summaryStrip, "LEFT", 8, 0)
    summaryFS:SetPoint("RIGHT", summaryStrip, "RIGHT", -8, 0)
    summaryFS:SetJustifyH("LEFT")
    if summaryFS.SetWordWrap then summaryFS:SetWordWrap(false) end
    f.summaryFS = summaryFS

    -- Scrollable Full-Bracket Container
    local listBox = CreateFrame("Frame", nil, f, template)
    listBox:SetPoint("TOPLEFT", summaryStrip, "BOTTOMLEFT", 0, -6)
    listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 42)
    if listBox.SetBackdrop then
        pcall(function()
            listBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            listBox:SetBackdropColor(0.02, 0.06, 0.14, 0.94)
            listBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.55)
        end)
    end
    f.listBox = listBox

    local scroll = CreateFrame("ScrollFrame", "WOWEngineFullBracketBisScroll", listBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 10)
    scroll:EnableMouseWheel(true)
    if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local cur = self:GetVerticalScroll() or 0
        local maxR = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
        self:SetVerticalScroll(math.max(0, math.min(maxR, cur - (delta * 88))))
    end)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(556, 120)
    scroll:SetScrollChild(content)
    f.scroll = scroll
    f.content = content
    f.rows = {}

    -- Footer Bar
    local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFoot:SetSize(74, 22)
    closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 11)
    closeFoot:SetText("Close")
    closeFoot:SetScript("OnClick", function() f:Hide() end)

    local rightAnchor = closeFoot
    if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
        local tBtn = NS.Theme:CreateThemeToggleButton(f, { height = 22, minWidth = 110 })
        if tBtn then
            tBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            rightAnchor = tBtn
        end
    end

    local dungeonBisBtn = CreateFrame("Button", "WOWEngineFullBisDungeonBtn", f, "UIPanelButtonTemplate")
    dungeonBisBtn:SetSize(92, 22)
    dungeonBisBtn:SetPoint("RIGHT", rightAnchor, "LEFT", -6, 0)
    dungeonBisBtn:SetText("Dungeon BiS")
    FitSpecButtonText(dungeonBisBtn, 4)
    dungeonBisBtn:SetScript("OnClick", function()
        if NS and NS.DungeonBisTracker and type(NS.DungeonBisTracker.Toggle) == "function" then
            NS.DungeonBisTracker:Toggle()
        end
    end)
    f.dungeonBisBtn = dungeonBisBtn

    local resetOrderBtn = CreateFrame("Button", "WOWEnginePvPResetOrderBtn", f, "UIPanelButtonTemplate")
    resetOrderBtn:SetSize(128, 22)
    resetOrderBtn:SetPoint("RIGHT", dungeonBisBtn, "LEFT", -6, 0)
    resetOrderBtn:SetText("Reset Default Order")
    FitSpecButtonText(resetOrderBtn, 4)
    resetOrderBtn:SetScript("OnClick", function()
        if f._activeOrderScopeKey then
            SC:ResetPvPBuyOrder(f._activeOrderScopeKey)
        end
    end)
    resetOrderBtn:Hide()
    f.resetOrderBtn = resetOrderBtn

    local footHint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footHint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 15)
    footHint:SetPoint("RIGHT", dungeonBisBtn, "LEFT", -8, 0)
    footHint:SetJustifyH("LEFT")
    if footHint.SetWordWrap then footHint:SetWordWrap(false) end
    footHint:SetText("Sorted: Easiest Uncollected (top) -> Already Collected (bottom)")
    f.footHint = footHint

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = hdrBg,
            headerHeight = 34,
            closeBtn = closeBtn,
            titleFS = title,
            subPanels = { ctrlStrip, summaryStrip, listBox },
            onThemeChanged = function()
                if f:IsShown() then
                    SC:RefreshFullBracketBis()
                end
            end,
        })
    end

    f:HookScript("OnShow", function()
        if NS and NS.Theme and type(NS.Theme.ApplyToFrame) == "function" then
            pcall(NS.Theme.ApplyToFrame, NS.Theme, f)
        end
        SC:RefreshFullBracketBis()
    end)

    SC.fullBisFrame = f
    return f
end

function SC:RefreshFullBracketBis()
    if not SC.fullBisFrame or not SC.fullBisFrame:IsShown() then return end
    local f = SC.fullBisFrame
    local ta = NS.TalentAdvisor
    local build = (ta and ta.GetSelectedBuild) and ta:GetSelectedBuild() or { label = "Active Spec", id = "", role = "DPS" }
    local pClass = nil
    if UnitClass then
        local okC, _, ct = pcall(UnitClass, "player")
        if okC and type(ct) == "string" then pClass = ct end
    end
    local brKey, isAuto = ResolvePlayerBracketKey()
    local brLabel = BIS_BRACKET_LABELS[brKey] or "Lv 60 BiS"
    local fullList, uncollectedOnly, collectedCount, activeMode, orderScopeKey = GetSortedBracketBisList(build, pClass, brKey)
    local totalCount = #fullList
    local uncollectedCount = #uncollectedOnly
    f._activeOrderScopeKey = orderScopeKey
    local uncollectedSlotSet = {}
    for _, uItem in ipairs(uncollectedOnly) do
        if uItem and uItem.slot then
            uncollectedSlotSet[uItem.slot] = true
        end
    end
    f._uncollectedSlotSet = uncollectedSlotSet

    if f.modeBtn then
        f.modeBtn:SetText((activeMode == "PVP") and "|cffff6655Mode: PvP|r" or "|cff44ddffMode: PvE|r")
        FitSpecButtonText(f.modeBtn, 4)
    end
    if f.resetOrderBtn then
        if activeMode == "PVP" then
            f.resetOrderBtn:Show()
        else
            f.resetOrderBtn:Hide()
        end
    end
    if f.footHint then
        f.footHint:ClearAllPoints()
        f.footHint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 15)
        if activeMode == "PVP" and f.resetOrderBtn then
            f.footHint:SetPoint("RIGHT", f.resetOrderBtn, "LEFT", -8, 0)
            f.footHint:SetText("PvP Buy Order: ^ / v to prioritize upgrades")
        elseif f.dungeonBisBtn then
            f.footHint:SetPoint("RIGHT", f.dungeonBisBtn, "LEFT", -8, 0)
            f.footHint:SetText("Sorted: Easiest Uncollected (top) -> Collected (bottom)")
        end
    end
    if f.specLbl then
        f.specLbl:SetText("|cff00aeffSpec:|r |cffffd100" .. tostring(build.label or "Active Spec") .. "|r |cffaaaaaa(" .. tostring(build.role or "DPS") .. ")|r")
    end
    if f.brBtn then
        f.brBtn:SetText(isAuto and ("Auto: " .. brLabel) or brLabel)
        FitSpecButtonText(f.brBtn, 6)
    end
    if f.summaryFS then
        local modeBadge = (activeMode == "PVP") and "|cffff6655PvP Honor/Seal BiS|r" or "|cff44ddffPvE BiS|r"
        f.summaryFS:SetText(string.format(
            "%s • |cffffd100%s (%d Slots)|r  |  |cffff9900Uncollected: %d|r  |  |cff00ff00Owned: %d/%d|r  |  |cff88ccffForever 1.60.1|r",
            modeBadge, brLabel, totalCount, #uncollectedOnly, collectedCount, totalCount))
    end

    local themeSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
    local evenC = (themeSpec and themeSpec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.62 }
    local oddC = (themeSpec and themeSpec.rowOddColor) or { 0.04, 0.10, 0.21, 0.36 }

    local content = f.content
    local rowH = 44
    local y = 0
    for idx, item in ipairs(fullList) do
        local row = f.rows[idx]
        if not row then
            row = CreateFrame("Button", nil, content)
            row:SetHeight(rowH - 2)
            row:SetPoint("LEFT", content, "LEFT", 0, 0)
            row:SetPoint("RIGHT", content, "RIGHT", 0, 0)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg

            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(row)
            SetSolidColor(hl, 0.20, 0.48, 0.85, 0.22)

            local icF = CreateFrame("Frame", nil, row)
            icF:SetSize(28, 28)
            icF:SetPoint("LEFT", row, "LEFT", 6, 0)
            local icTex = icF:CreateTexture(nil, "ARTWORK")
            icTex:SetAllPoints(icF)
            icTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.iconTex = icTex

            -- Pooled PvP Buy-Order Move Up / Move Down buttons (shown only in PvP mode on uncollected rows)
            local dnBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            dnBtn:SetSize(20, 18)
            dnBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            dnBtn:SetText("v")
            dnBtn:SetScript("OnClick", function()
                local d = row.bisData
                if d and d.orderScopeKey and d.slot then
                    SC:MovePvPBuyOrder(d.orderScopeKey, d.slot, 1, f._uncollectedSlotSet)
                end
            end)
            row.dnBtn = dnBtn

            local upBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            upBtn:SetSize(20, 18)
            upBtn:SetPoint("RIGHT", dnBtn, "LEFT", -2, 0)
            upBtn:SetText("^")
            upBtn:SetScript("OnClick", function()
                local d = row.bisData
                if d and d.orderScopeKey and d.slot then
                    SC:MovePvPBuyOrder(d.orderScopeKey, d.slot, -1, f._uncollectedSlotSet)
                end
            end)
            row.upBtn = upBtn

            local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            statusFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -6)
            statusFS:SetWidth(112)
            statusFS:SetJustifyH("RIGHT")
            row.statusFS = statusFS

            local statusSub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            statusSub:SetPoint("TOPRIGHT", statusFS, "BOTTOMRIGHT", 0, -2)
            statusSub:SetWidth(112)
            statusSub:SetJustifyH("RIGHT")
            row.statusSub = statusSub

            local l1 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            l1:SetPoint("TOPLEFT", icF, "TOPRIGHT", 8, 2)
            l1:SetPoint("RIGHT", statusFS, "LEFT", -6, 0)
            l1:SetJustifyH("LEFT")
            if l1.SetWordWrap then l1:SetWordWrap(false) end
            row.l1 = l1

            local l2 = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            l2:SetPoint("TOPLEFT", l1, "BOTTOMLEFT", 0, -2)
            l2:SetPoint("RIGHT", statusFS, "LEFT", -6, 0)
            l2:SetJustifyH("LEFT")
            if l2.SetWordWrap then l2:SetWordWrap(false) end
            row.l2 = l2

            row:SetScript("OnEnter", function(self)
                if not GameTooltip or type(self.bisData) ~= "table" then return end
                local d = self.bisData
                local C = NS and NS.Compat
                local function addExtra(tt, hasBlizz)
                    if not hasBlizz then
                        local qHex = QUALITY_HEX[d.q] or "|cff0070dd"
                        tt:AddLine(qHex .. tostring(d.name) .. "|r |cffaaaaaa(" .. tostring(d.slot or "Gear") .. ")|r")
                    end
                    local statusStr = d.collected
                        and ("|cff00ff00Collected (" .. tostring(d.collectedLoc or "Owned") .. ")|r")
                        or (d.notYetEquippable and ("|cffffaa44Uncollected (Unlocks at Lv " .. tostring(d.minLevel or "?") .. ")|r") or "|cffff9900Uncollected|r")
                    if d.pvpMode then
                        local rkStr = (tonumber(d.pvpRank) or 0) > 0 and ("Rank " .. tostring(d.pvpRank)) or "No Rank Req"
                        tt:AddLine("Status: " .. statusStr .. "   Buy Order: |cffffd100#" .. tostring(d.buyPriority or "?") .. "|r", 1, 1, 1)
                        tt:AddLine(string.format("PvP Req: |cffff6655%s|r  |  Cost: |cffffd100%s|r  |  Marks: |cff66ccff%s|r",
                            rkStr, FormatHonorCompact(d.honorCost), tostring(d.marksText or "None")), 1, 1, 1)
                        if d.upgradePath then
                            tt:AddLine("Upgrade Path: |cffa335ee" .. tostring(d.upgradePath) .. "|r", 0.9, 0.8, 1.0, true)
                        end
                    else
                        local easeTxt = EASE_BADGES[d.ease] or "|cff88ccff[Dungeon]|r"
                        tt:AddLine("Status: " .. statusStr .. "   Ease: " .. easeTxt, 1, 1, 1)
                    end
                    if d.notYetEquippable then
                        tt:AddLine("Slot Equippability: |cffffaa44Not yet equippable at current level (Req Lv " .. tostring(d.minLevel or "?") .. ")|r", 1, 0.85, 0.45, true)
                    end
                    tt:AddLine("Vendor / Source: |cffffd100" .. tostring(d.boss or "Dungeon") .. "|r", 1, 1, 1)
                    tt:AddLine("Zone / Location: |cff00aeff" .. tostring(d.zone or "Azeroth") .. "|r", 0.85, 0.95, 1.0)
                    if d.note then
                        tt:AddLine("Why BiS: " .. tostring(d.note), 0.75, 1.0, 0.75, true)
                    end
                    tt:AddLine("Bracket: |cffffffff" .. tostring(self.bracketLabel or "WoW: Forever") .. "|r (WoW: Forever 1.60.1)", 0.7, 0.7, 0.7)
                end
                if C and type(C.ShowBlizzardItemTooltip) == "function" then
                    C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, f, addExtra)
                else
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:ClearLines()
                    addExtra(GameTooltip, false)
                    GameTooltip:Show()
                end
            end)
            row:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            f.rows[idx] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
        row.bisData = item
        row.bracketLabel = brLabel

        local showReorder = (activeMode == "PVP") and (not item.collected)
        if row.upBtn and row.dnBtn then
            if showReorder then
                row.upBtn:Show()
                row.dnBtn:Show()
                if row.upBtn.SetEnabled then row.upBtn:SetEnabled(idx > 1) end
                if row.dnBtn.SetEnabled then row.dnBtn:SetEnabled(idx < uncollectedCount) end
                row.statusFS:ClearAllPoints()
                row.statusFS:SetPoint("TOPRIGHT", row.upBtn, "TOPLEFT", -6, 6)
            else
                row.upBtn:Hide()
                row.dnBtn:Hide()
                row.statusFS:ClearAllPoints()
                row.statusFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -6)
            end
        end

        if item.collected then
            SetSolidColor(row.bg, 0.04, 0.16, 0.08, 0.42)
            row.statusFS:SetText("|cff00ff00[COLLECTED]|r")
            row.statusSub:SetText("|cff88ddaa" .. tostring(item.collectedLoc or "Owned") .. "|r")
            if row.iconTex then row.iconTex:SetAlpha(0.70) end
        elseif item.notYetEquippable then
            local c = (idx % 2 == 0) and evenC or oddC
            SetSolidColor(row.bg, c[1], c[2], c[3], c[4])
            row.statusFS:SetText("|cffffaa44[LV " .. tostring(item.minLevel or "?") .. "+ LOCKED]|r")
            row.statusSub:SetText(item.pvpMode and ("|cffff6655Buy #" .. tostring(item.buyPriority or idx) .. "|r") or "|cffaaaaaaNot yet equippable|r")
            if row.iconTex then row.iconTex:SetAlpha(0.85) end
        else
            local c = (idx % 2 == 0) and evenC or oddC
            SetSolidColor(row.bg, c[1], c[2], c[3], c[4])
            row.statusFS:SetText("|cffff9900[UNCOLLECTED]|r")
            row.statusSub:SetText(item.pvpMode and ("|cffff6655Buy #" .. tostring(item.buyPriority or idx) .. "|r") or ("|cffaaaaaaPriority #" .. tostring(idx) .. "|r"))
            if row.iconTex then row.iconTex:SetAlpha(1.0) end
        end

        if row.iconTex then
            row.iconTex:SetTexture(GetItemPreviewIcon(item.itemID, item.icon))
        end
        local qHex = QUALITY_HEX[item.q] or "|cff0070dd"
        local lvTag = item.notYetEquippable and (" |cffffaa44[Lv " .. tostring(item.minLevel or "?") .. "+]|r") or ""
        if item.pvpMode then
            local prioTag = string.format("|cffff6655[Buy #%d]|r", tonumber(item.buyPriority) or idx)
            row.l1:SetText(string.format("%s %s%s|r |cffaaaaaa[%s]|r%s",
                prioTag, qHex, tostring(item.name or "BiS"), tostring(item.slot or "Slot"), lvTag))
            local rkPart = (tonumber(item.pvpRank) or 0) > 0 and ("Rk " .. tostring(item.pvpRank) .. " • ") or ""
            local hPart = (tonumber(item.honorCost) or 0) > 0 and (FormatHonorCompact(item.honorCost) .. " • ") or ""
            local sealTag = (item.upgradePath and string.find(item.upgradePath, "Emboldened Seal", 1, true)) and " |cffa335ee[Emboldened Seal]|r" or ""
            row.l2:SetText(string.format("|cffffd100%s%s%s|r%s • |cff88ccff%s|r",
                rkPart, hPart, tostring(item.marksText or "BG Reward"), sealTag, tostring(item.zone or "Capital")))
        else
            local easeTag = EASE_BADGES[item.ease] or "|cff88ccff[Dungeon]|r"
            row.l1:SetText(string.format("%s %s%s|r |cffaaaaaa[%s]|r%s",
                easeTag, qHex, tostring(item.name or "BiS"), tostring(item.slot or "Slot"), lvTag))
            local notePart = item.note and (" |cff888888— " .. tostring(item.note) .. "|r") or ""
            row.l2:SetText(string.format("|cffffd100%s|r • |cff88ccff%s|r%s",
                tostring(item.boss or "Boss"), tostring(item.zone or "Zone"), notePart))
        end

        row:Show()
        y = y + rowH
    end

    for idx = #fullList + 1, #f.rows do
        if f.rows[idx] then
            f.rows[idx].bisData = nil
            f.rows[idx]:Hide()
        end
    end

    local viewW = (f.scroll and f.scroll.GetWidth and f.scroll:GetWidth()) or 556
    if viewW < 300 then viewW = 556 end
    content:SetSize(viewW, math.max(300, y + 26))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end
    if f.scroll and f.scroll.GetVerticalScroll and f.scroll.GetVerticalScrollRange and f.scroll.SetVerticalScroll then
        local maxR = f.scroll:GetVerticalScrollRange() or 0
        if (f.scroll:GetVerticalScroll() or 0) > maxR then
            f.scroll:SetVerticalScroll(math.max(0, maxR))
        end
    end
end

function SC:OpenFullBracketBis()
    local f = SC:BuildFullBracketBisFrame()
    if SC.frame and SC.frame:IsShown() then
        local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
        local cx = (SC.frame.GetCenter and SC.frame:GetCenter()) or (uiW * 0.5)
        f:ClearAllPoints()
        if cx > uiW * 0.55 then
            f:SetPoint("TOPRIGHT", SC.frame, "TOPLEFT", -8, 0)
        else
            f:SetPoint("TOPLEFT", SC.frame, "TOPRIGHT", 8, 0)
        end
    end
    f:Show()
    f:Raise()
    SC:RefreshFullBracketBis()
end

function SC:ToggleFullBracketBis()
    if SC.fullBisFrame and SC.fullBisFrame:IsShown() then
        SC.fullBisFrame:Hide()
    else
        SC:OpenFullBracketBis()
    end
end

function SC:Toggle()
    local f = SC:BuildFrame()
    if f:IsShown() then
        f:Hide()
    else
        if NS and type(NS.CloseOtherMatrices) == "function" then
            NS:CloseOtherMatrices("statcaps")
        end
        if _G.CharacterFrame and _G.CharacterFrame:IsShown() then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", _G.CharacterFrame, "TOPRIGHT", 6, -12)
        end
        f:Show()
        f:Raise()
        SC:Refresh()
    end
end

-- FU-020 / FU-032 / beta.31:
-- 1) Keep the floating "Stat Caps" button above character stats REMOVED so it never
--    blocks or interferes with CharacterFrame clicks, focus, or tooltips.
-- 2) Restore the working Stat Caps bar located cleanly under the three sidebar icons
--    on CharacterFrame so it opens Stat Caps cleanly with zero Lua errors.
local function DisableLegacyCharacterStatOverlay(frame)
    if type(frame) ~= "table" then return end
    if type(frame.EnableMouse) == "function" then
        pcall(frame.EnableMouse, frame, false)
    end
    if type(frame.Hide) == "function" then
        pcall(frame.Hide, frame)
    end
end

function SC:AttachCharacterButton()
    DisableLegacyCharacterStatOverlay(SC.charBtn or _G.WOWEngineCharStatCapsBtn)
    DisableLegacyCharacterStatOverlay(SC.charDock or _G.WOWEngineCharStatCapsDock)
    SC.charBtn = nil
    SC.charDock = nil
end

local QUICK_ZONE_COOLDOWN = 0.18

local function SafeIsUsableFrame(fr)
    if type(fr) ~= "table" then return false end
    if type(fr.IsForbidden) == "function" then
        local okF, forb = pcall(fr.IsForbidden, fr)
        if okF and forb then return false end
    end
    return true
end

local function AnchorCharacterStatCapsBar(bar)
    if not SafeIsUsableFrame(bar) then return end
    local host = (SafeIsUsableFrame(_G.PaperDollFrame) and _G.PaperDollFrame)
        or (SafeIsUsableFrame(_G.CharacterFrame) and _G.CharacterFrame) or nil
    if not host then return end
    if bar.GetParent and bar:GetParent() ~= host then
        pcall(bar.SetParent, bar, host)
    end
    bar:ClearAllPoints()
    -- Position cleanly under the three CharacterFrame sidebar icons (PaperDollSidebarTabs)
    -- and strictly above the stat rows so character stats and tooltips stay unobstructed.
    if SafeIsUsableFrame(_G.CharacterStatsPane) then
        bar:SetPoint("BOTTOMLEFT", _G.CharacterStatsPane, "TOPLEFT", 4, 2)
        bar:SetPoint("BOTTOMRIGHT", _G.CharacterStatsPane, "TOPRIGHT", -4, 2)
        bar:SetHeight(18)
    elseif SafeIsUsableFrame(_G.PaperDollSidebarTabs) then
        bar:SetPoint("TOPLEFT", _G.PaperDollSidebarTabs, "BOTTOMLEFT", 0, -2)
        bar:SetPoint("TOPRIGHT", _G.PaperDollSidebarTabs, "BOTTOMRIGHT", 0, -2)
        bar:SetHeight(18)
    elseif SafeIsUsableFrame(_G.CharacterAttributesFrame) then
        bar:SetPoint("BOTTOMLEFT", _G.CharacterAttributesFrame, "TOPLEFT", 6, 2)
        bar:SetPoint("BOTTOMRIGHT", _G.CharacterAttributesFrame, "TOPRIGHT", -6, 2)
        bar:SetHeight(18)
    else
        bar:SetPoint("TOPLEFT", host, "TOPLEFT", 74, -46)
        bar:SetPoint("TOPRIGHT", host, "TOPRIGHT", -74, -46)
        bar:SetHeight(18)
    end
    bar:SetFrameStrata("HIGH")
    local baseLevel = (host.GetFrameLevel and host:GetFrameLevel()) or 10
    local cfLevel = (SafeIsUsableFrame(_G.CharacterFrame) and _G.CharacterFrame.GetFrameLevel and _G.CharacterFrame:GetFrameLevel()) or baseLevel
    if bar.SetFrameLevel then
        bar:SetFrameLevel(math.max(baseLevel + 30, cfLevel + 30, 70))
    end
end

local function ApplyCharacterStatCapsBarLabel(bar, spec)
    if type(bar) ~= "table" or not bar.lbl then return end
    local mode = (type(spec) == "table" and spec.id)
        or (NS and NS.Theme and type(NS.Theme.GetMode) == "function" and NS.Theme:GetMode())
        or "default"
    if mode == "wow" then
        bar.lbl:SetText("|cffffd100WOWEngine • Click: Stat Caps | R-Click: Menu|r")
    else
        bar.lbl:SetText("|cff00aeffWOWEngine|r |cfff5a623• Click: Stat Caps | R-Click: Menu|r")
    end
end

function SC:AttachCharacterStatsDoubleClickZone()
    local host = _G.PaperDollFrame or _G.CharacterFrame
    if not host then return end

    if not SC.statsDoubleClickZone then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local bar = CreateFrame("Button", "WOWEngineCharStatsDoubleClickZone", host, template)
        bar:SetHeight(18)
        bar:EnableMouse(true)
        bar:RegisterForClicks("LeftButtonDown", "RightButtonDown")

        local hl = bar:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(bar)
        SetSolidColor(hl, 0.96, 0.65, 0.14, 0.22)

        local lbl = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", bar, "LEFT", 6, 0)
        lbl:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
        lbl:SetJustifyH("CENTER")
        if lbl.SetWordWrap then lbl:SetWordWrap(false) end
        if lbl.SetMaxLines then lbl:SetMaxLines(1) end
        bar.lbl = lbl

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(bar, {
                kind = "hud",
                onThemeChanged = function(fr, _, spec)
                    ApplyCharacterStatCapsBarLabel(fr, spec)
                end,
            })
        elseif bar.SetBackdrop then
            pcall(function()
                bar:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                bar:SetBackdropColor(0.04, 0.09, 0.19, 0.92)
                bar:SetBackdropBorderColor(0.96, 0.65, 0.14, 0.90)
            end)
        end
        ApplyCharacterStatCapsBarLabel(bar, nil)

        local lastTriggerTime = 0
        bar:SetScript("OnClick", function(_, mouseBtn)
            local now = (GetTime and GetTime()) or 0
            if (now - lastTriggerTime) < QUICK_ZONE_COOLDOWN then return end
            lastTriggerTime = now

            local wantMenu = (mouseBtn == "RightButton") or (IsShiftKeyDown and IsShiftKeyDown())
            if wantMenu then
                if NS and type(NS.ToggleMatricesHub) == "function" then
                    pcall(NS.ToggleMatricesHub, NS)
                elseif NS and type(NS.ToggleMinimapMenu) == "function" then
                    pcall(NS.ToggleMinimapMenu, NS)
                else
                    pcall(SC.Toggle, SC)
                end
            else
                pcall(SC.Toggle, SC)
            end
        end)

        bar:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffWOWEngine|r |cffffd100Stat Caps Bar|r")
            GameTooltip:AddLine("|cff00ff00Left-Click:|r Toggle Stat Caps & Spec BiS", 1, 1, 1)
            GameTooltip:AddLine("|cffffd100Right-Click (or Shift-Click):|r Open WOWEngine Spreadsheets & Matrices", 0.9, 0.95, 1.0)
            GameTooltip:Show()
        end)
        bar:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        if _G.PaperDollFrame and type(_G.PaperDollFrame.HookScript) == "function" then
            pcall(_G.PaperDollFrame.HookScript, _G.PaperDollFrame, "OnShow", function()
                pcall(AnchorCharacterStatCapsBar, bar)
                bar:Show()
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function() pcall(AnchorCharacterStatCapsBar, bar) end)
                end
            end)
            pcall(_G.PaperDollFrame.HookScript, _G.PaperDollFrame, "OnHide", function()
                bar:Hide()
            end)
        end
        if _G.CharacterFrame and type(_G.CharacterFrame.HookScript) == "function" then
            pcall(_G.CharacterFrame.HookScript, _G.CharacterFrame, "OnShow", function()
                pcall(AnchorCharacterStatCapsBar, bar)
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function() pcall(AnchorCharacterStatCapsBar, bar) end)
                end
            end)
        end

        SC.statsDoubleClickZone = bar
    end

    AnchorCharacterStatCapsBar(SC.statsDoubleClickZone)
end

-- ============================================================
-- FU-036: NON-INTRUSIVE PvP BiS ELIGIBILITY TOAST / ROAST ALERT CARD
-- Deduplicated per item/session + dismissible in SavedVariables (zero spam, dual-themed).
-- ============================================================
SC._toastedPvpItemsSession = SC._toastedPvpItemsSession or {}
SC.pvpToastFrame = nil

local PVP_TOAST_ROASTS = {
    "You earned the rank & Honor — go claim it before the next BG queue pops!",
    "Your PvP Quartermaster is literally waiting with your upgrade — stop hoarding Honor!",
    "Unspent Honor won't save you in a 1v2 — go grab your unlocked PvP BiS piece!",
    "Rank unlocked, vendor waiting — upgrade now before your next WSG/AB/DSI match!",
}

local function GetPlayerLivePvPRankAndHonor()
    local pvpRank = 0
    if type(UnitPVPRank) == "function" then
        local okR, rawRank = pcall(UnitPVPRank, "player")
        if okR and type(rawRank) == "number" and rawRank > 0 then
            if type(GetPVPRankInfo) == "function" then
                local okI, _, rNum = pcall(GetPVPRankInfo, rawRank)
                if okI and type(rNum) == "number" and rNum >= 0 then
                    pvpRank = rNum
                else
                    pvpRank = math.max(0, rawRank - 4)
                end
            else
                pvpRank = math.max(0, rawRank - 4)
            end
        end
    end

    local honor = nil
    if C_CurrencyInfo and type(C_CurrencyInfo.GetCurrencyInfo) == "function" then
        local okH, info = pcall(C_CurrencyInfo.GetCurrencyInfo, 1901)
        if okH and type(info) == "table" and type(info.quantity) == "number" then
            honor = info.quantity
        end
    end
    if honor == nil and type(GetHonorCurrency) == "function" then
        local okH, hVal = pcall(GetHonorCurrency)
        if okH and type(hVal) == "number" then
            honor = hVal
        end
    end
    return pvpRank, honor
end

local function BuildPvPBisToastFrame()
    if SC.pvpToastFrame then return SC.pvpToastFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEnginePvPBisToastFrame", UIParent, template)
    f:SetSize(356, 112)
    f:SetPoint("TOP", UIParent, "TOP", 0, -108)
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
            f:SetBackdropColor(0.039, 0.098, 0.184, 0.97)
            f:SetBackdropBorderColor(0.961, 0.651, 0.137, 1.0)
        end)
    end

    local hdrBg = f:CreateTexture(nil, "ARTWORK")
    hdrBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    hdrBg:SetHeight(22)
    SetSolidColor(hdrBg, 0.14, 0.06, 0.08, 0.96)
    f.hdrBg = hdrBg

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(20, 20)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -8)
    titleFS:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    titleFS:SetJustifyH("LEFT")
    if titleFS.SetWordWrap then titleFS:SetWordWrap(false) end
    titleFS:SetText("|cffff6655PvP BiS UNLOCKED!|r |cffffd100(WoW: Forever 1.60.1)|r")
    f.titleFS = titleFS

    local icF = CreateFrame("Frame", nil, f)
    icF:SetSize(34, 34)
    icF:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -32)
    local icTex = icF:CreateTexture(nil, "ARTWORK")
    icTex:SetAllPoints(icF)
    icTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.iconTex = icTex

    local itemFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    itemFS:SetPoint("TOPLEFT", icF, "TOPRIGHT", 8, 1)
    itemFS:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    itemFS:SetJustifyH("LEFT")
    if itemFS.SetWordWrap then itemFS:SetWordWrap(false) end
    f.itemFS = itemFS

    local metaFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    metaFS:SetPoint("TOPLEFT", itemFS, "BOTTOMLEFT", 0, -2)
    metaFS:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    metaFS:SetJustifyH("LEFT")
    if metaFS.SetWordWrap then metaFS:SetWordWrap(false) end
    f.metaFS = metaFS

    local roastFS = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    roastFS:SetPoint("TOPLEFT", metaFS, "BOTTOMLEFT", 0, -2)
    roastFS:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    roastFS:SetJustifyH("LEFT")
    if roastFS.SetWordWrap then roastFS:SetWordWrap(true) end
    f.roastFS = roastFS

    local openBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    openBtn:SetSize(112, 20)
    openBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
    openBtn:SetText("Open PvP BiS")
    FitSpecButtonText(openBtn, 4)
    openBtn:SetScript("OnClick", function()
        f:Hide()
        SC:SetActiveBisMode("PVP", nil)
        SC:OpenFullBracketBis()
    end)

    local dismissBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    dismissBtn:SetSize(110, 20)
    dismissBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 8)
    dismissBtn:SetText("Dismiss Alert")
    FitSpecButtonText(dismissBtn, 4)
    dismissBtn:SetScript("OnClick", function()
        if f._toastDedupKey then
            local db = EnsureStatCapsBisDB()
            db.dismissedToasts[f._toastDedupKey] = true
        end
        f:Hide()
    end)

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "hud",
            headerBg = hdrBg,
            headerHeight = 22,
            closeBtn = closeBtn,
            titleFS = titleFS,
        })
    end

    f:Hide()
    SC.pvpToastFrame = f
    return f
end

function SC:ShowPvPBisEligibilityToast(item)
    if type(item) ~= "table" or not item.name then return end
    if NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup() then return end
    local f = BuildPvPBisToastFrame()
    local dedupKey = tostring(item.itemID or item.name) .. "::" .. tostring(item.slot or "Slot")
    f._toastDedupKey = dedupKey
    SC._toastedPvpItemsSession[dedupKey] = true

    if f.iconTex then
        f.iconTex:SetTexture(GetItemPreviewIcon(item.itemID, item.icon))
    end
    local qHex = QUALITY_HEX[item.q] or "|cff0070dd"
    f.itemFS:SetText(string.format("|cffff6655[Buy #%d]|r %s%s|r |cffaaaaaa[%s]|r",
        tonumber(item.buyPriority) or 1, qHex, tostring(item.name), tostring(item.slot or "Gear")))
    local rkStr = (tonumber(item.pvpRank) or 0) > 0 and ("Rk " .. tostring(item.pvpRank) .. " • ") or ""
    f.metaFS:SetText(string.format("|cffffd100%s%s|r • |cff88ccff%s|r",
        rkStr, FormatHonorCompact(item.honorCost), tostring(item.vendorZone or item.zone or "Capital PvP Hall")))
    local rIdx = ((tonumber(item.buyPriority) or 1) % #PVP_TOAST_ROASTS) + 1
    f.roastFS:SetText("|cffdddddd" .. PVP_TOAST_ROASTS[rIdx] .. "|r")

    if NS and NS.Theme and type(NS.Theme.ApplyToFrame) == "function" then
        pcall(NS.Theme.ApplyToFrame, NS.Theme, f)
    end
    f:Show()
    f:Raise()

    f._toastToken = (f._toastToken or 0) + 1
    local tok = f._toastToken
    if C_Timer and C_Timer.After then
        C_Timer.After(18.0, function()
            if f and f._toastToken == tok and f:IsShown() and not (f.IsMouseOver and f:IsMouseOver()) then
                f:Hide()
            end
        end)
    end
end

function SC:CheckPvPBisEligibility()
    if type(InCombatLockdown) == "function" and InCombatLockdown() then return end
    if SC.pvpToastFrame and SC.pvpToastFrame:IsShown() then return end

    local ta = NS and NS.TalentAdvisor
    local build = (ta and ta.GetSelectedBuild) and ta:GetSelectedBuild() or { label = "Active Spec", id = "", role = "DPS" }
    local pClass = nil
    if UnitClass then
        local okC, _, ct = pcall(UnitClass, "player")
        if okC and type(ct) == "string" then pClass = ct end
    end
    local playerLv = 1
    if UnitLevel then
        local okL, lv = pcall(UnitLevel, "player")
        if okL and type(lv) == "number" and lv > 0 then playerLv = lv end
    end
    local pvpRank, honor = GetPlayerLivePvPRankAndHonor()
    local activeMode = SC:GetActiveBisMode(build)
    -- Only alert when the player has earned a PvP rank or Honor (or is actively in PvP mode with Honor/Rank)
    if (pvpRank or 0) < 2 and ((tonumber(honor) or 0) < 1500) then
        return
    end
    if activeMode ~= "PVP" and (pvpRank or 0) < 2 then
        return
    end

    local brKey = ResolvePlayerBracketKey()
    local _, uncollected = GetSortedBracketBisList(build, pClass, brKey, "PVP")
    local db = EnsureStatCapsBisDB()
    for _, item in ipairs(uncollected) do
        if type(item) == "table" and not item.collected and not item.notYetEquippable then
            local reqLv = tonumber(item.minLevel) or 1
            local reqRank = tonumber(item.pvpRank) or 0
            local reqHonor = tonumber(item.honorCost) or 0
            local meetsRank = (pvpRank >= reqRank)
            local meetsHonor = (reqHonor <= 0) or (honor ~= nil and honor >= reqHonor) or (reqRank > 0 and pvpRank >= reqRank and honor == nil)
            if playerLv >= reqLv and meetsRank and meetsHonor and (reqRank > 0 or reqHonor > 0) then
                local dedupKey = tostring(item.itemID or item.name) .. "::" .. tostring(item.slot or "Slot")
                if not SC._toastedPvpItemsSession[dedupKey] and not db.dismissedToasts[dedupKey] then
                    SC:ShowPvPBisEligibilityToast(item)
                    return
                end
            end
        end
    end
end

local pvpToastCheckPending = false
local function SchedulePvPBisEligibilityCheck(delaySec)
    if pvpToastCheckPending then return end
    pvpToastCheckPending = true
    local function runCheck()
        pvpToastCheckPending = false
        pcall(SC.CheckPvPBisEligibility, SC)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(tonumber(delaySec) or 2.0, runCheck)
    else
        runCheck()
    end
end

-- Lazy & debounced event refresh: ZERO work on UNIT_STATS / BAG_UPDATE_DELAYED while Stat Caps windows are hidden
local scRefreshPending = false
local function ScheduleLazyStatCapsRefresh()
    SC:InvalidateBisCache()
    local statShown = (SC.frame and SC.frame.IsShown and SC.frame:IsShown()) and true or false
    local bisShown  = (SC.fullBisFrame and SC.fullBisFrame.IsShown and SC.fullBisFrame:IsShown()) and true or false
    local dbtShown  = (NS and NS.DungeonBisTracker and NS.DungeonBisTracker.frame and NS.DungeonBisTracker.frame.IsShown and NS.DungeonBisTracker.frame:IsShown()) and true or false
    if not statShown and not bisShown and not dbtShown then
        SC._dirty = true
        return
    end
    if scRefreshPending then return end
    scRefreshPending = true
    local function doRefresh()
        scRefreshPending = false
        SC._dirty = false
        SC:InvalidateBisCache()
        if SC.frame and SC.frame.IsShown and SC.frame:IsShown() then
            pcall(function() SC:Refresh() end)
        elseif SC.fullBisFrame and SC.fullBisFrame.IsShown and SC.fullBisFrame:IsShown() then
            pcall(function() SC:RefreshFullBracketBis() end)
        end
        if NS and NS.DungeonBisTracker and NS.DungeonBisTracker.frame and NS.DungeonBisTracker.frame.IsShown and NS.DungeonBisTracker.frame:IsShown() then
            pcall(function() NS.DungeonBisTracker:Refresh() end)
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.15, doRefresh)
    else
        doRefresh()
    end
end

local scEvents = CreateFrame("Frame")
scEvents:RegisterEvent("PLAYER_LOGIN")
scEvents:RegisterEvent("UNIT_STATS")
scEvents:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
scEvents:RegisterEvent("PLAYER_LEVEL_UP")
pcall(scEvents.RegisterEvent, scEvents, "BAG_UPDATE_DELAYED")
pcall(scEvents.RegisterEvent, scEvents, "PLAYER_TALENT_UPDATE")
pcall(scEvents.RegisterEvent, scEvents, "TRAIT_CONFIG_UPDATED")
pcall(scEvents.RegisterEvent, scEvents, "PLAYER_PVP_RANK_CHANGED")
pcall(scEvents.RegisterEvent, scEvents, "CURRENCY_DISPLAY_UPDATE")
pcall(scEvents.RegisterEvent, scEvents, "HONOR_XP_UPDATE")
scEvents:SetScript("OnEvent", function(self, event, arg1)
    if event == "PLAYER_LOGIN" then
        -- Keep the floating button above stats removed; restore the bar under the three sidebar icons.
        pcall(function() SC:AttachCharacterButton() end)
        pcall(function() SC:AttachCharacterStatsDoubleClickZone() end)
        SchedulePvPBisEligibilityCheck(3.5)
        if NS and NS.BagRouter and type(NS.BagRouter.ScheduleBagBiSOverlayRefresh) == "function" then
            NS.BagRouter:ScheduleBagBiSOverlayRefresh()
        end
    elseif event == "PLAYER_PVP_RANK_CHANGED" or event == "CURRENCY_DISPLAY_UPDATE" or event == "HONOR_XP_UPDATE" then
        SchedulePvPBisEligibilityCheck(2.0)
        ScheduleLazyStatCapsRefresh()
    elseif event == "PLAYER_LEVEL_UP" then
        SchedulePvPBisEligibilityCheck(2.5)
        ScheduleLazyStatCapsRefresh()
    elseif event == "UNIT_STATS" and arg1 ~= nil and arg1 ~= "player" then
        return
    else
        ScheduleLazyStatCapsRefresh()
    end
end)
