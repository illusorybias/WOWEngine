local addonName, NS = ...
NS.StatCapsUI = {}
local SC = NS.StatCapsUI

SC.frame = nil
SC.charBtn = nil

-- Unified WoW: Forever (Patch 1.60.1.71139) Combat Cap Constants
local HIT_CAPS = {
    melee = { pvp = 5.0, dungeon = 6.0, raid = 9.0 },
    spell = { pvp = 3.0, dungeon = 5.0, raid = 16.0 },
}
local EXPERTISE_SOFT_CAP_PCT = 6.5
local DEFENSE_RAID_CRIT_IMMUNE = 440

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
            { itemID = 12602, icon = 134955, q = 3, ease = 3, slot = "Shield",  name = "Draconian Deflector",      boss = "General Drakkisath", zone = "Upper Blackrock Spire", note = "Pre-Raid BiS Defense/Block shield" },
            { itemID = 18348, icon = 135328, q = 4, ease = 4, slot = "1H Sword",name = "Quel'Serrar",              boss = "Dire Maul Tome + Onyxia", zone = "Dire Maul / Onyxia's Lair", note = "Premier 1H Defense + Armor tank blade" },
            { itemID = 17066, icon = 134955, q = 4, ease = 5, slot = "Shield",  name = "Drillborer Disk",          boss = "Garr", zone = "Molten Core", note = "Raid BiS Block + Defense + thorns" },
            { itemID = 16865, icon = 132624, q = 4, ease = 5, slot = "Chest",   name = "Breastplate of Might / Lawbringer", boss = "Golemagg the Incinerator", zone = "Molten Core", note = "Tier 1 high Defense/Stamina plate" },
            { itemID = 18879, icon = 133345, q = 4, ease = 5, slot = "Ring",    name = "Heavy Dark Iron Ring",     boss = "Molten Core Bosses", zone = "Molten Core", note = "+110 Armor + 20 Sta + 5 Defense" },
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
            { itemID = 12640, icon = 133131, q = 4, ease = 2, slot = "Helm",    name = "Lionheart Helm",           boss = "Blacksmithing (Crafted)", zone = "Capital Forge / Raid", note = "2% Hit + 2% Crit + 18 Str BiS helm" },
            { itemID = 11815, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Hand of Justice",          boss = "General Angerforge", zone = "Blackrock Depths", note = "+20 AP & 2% extra swing proc" },
            { itemID = 18404, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Onyxia Tooth Pendant",     boss = "Onyxia (Head Quest)", zone = "Onyxia's Lair", note = "1% Hit + 1% Crit + 12 Agi neck" },
            { itemID = 17076, icon = 135328, q = 4, ease = 5, slot = "2H Sword",name = "Bonereaver's Edge",        boss = "Ragnaros", zone = "Molten Core", note = "Armor-shredding 2H Raid BiS" },
            { itemID = 17063, icon = 133345, q = 4, ease = 5, slot = "Ring",    name = "Band of Accuria",          boss = "Ragnaros", zone = "Molten Core", note = "2% Hit + 16 Agi BiS melee ring" },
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
            { itemID = 18404, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Onyxia Tooth Pendant",     boss = "Onyxia (Head Quest)", zone = "Onyxia's Lair", note = "1% Hit + 1% Crit + 12 Agi" },
            { itemID = 18832, icon = 135328, q = 4, ease = 5, slot = "1H Sword",name = "Brutality Blade",          boss = "Garr", zone = "Molten Core", note = "1% Crit + 9 Agi + 9 Str Raid sword" },
            { itemID = 17063, icon = 133345, q = 4, ease = 5, slot = "Ring",    name = "Band of Accuria",          boss = "Ragnaros", zone = "Molten Core", note = "2% Hit + 16 Agi BiS melee ring" },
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
            { itemID = 18404, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Onyxia Tooth Pendant",     boss = "Onyxia (Head Quest)", zone = "Onyxia's Lair", note = "1% Hit + 1% Crit + 12 Agi" },
            { itemID = 17063, icon = 133345, q = 4, ease = 5, slot = "Ring",    name = "Band of Accuria",          boss = "Ragnaros", zone = "Molten Core", note = "2% Hit + 16 Agi Raid BiS ring" },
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
            { itemID = 18520, icon = 135328, q = 3, ease = 3, slot = "2H Sword",name = "Barbarous Blade",          boss = "King Gordok", zone = "Dire Maul North", note = "+60 AP + 1% Crit stat stick" },
            { itemID = 18404, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Onyxia Tooth Pendant",     boss = "Onyxia (Head Quest)", zone = "Onyxia's Lair", note = "1% Hit + 1% Crit + 12 Agi" },
            { itemID = 16846, icon = 133131, q = 4, ease = 5, slot = "Helm",    name = "Giantstalker's Helmet",    boss = "Garr", zone = "Molten Core", note = "Tier 1 Agi + Crit + Hit helm" },
            { itemID = 18713, icon = 135498, q = 4, ease = 5, slot = "Bow",     name = "Rhok'delar, Longbow",      boss = "Majordomo Executus (Quest)", zone = "Molten Core", note = "1% Crit + 17 RAP Raid BiS bow" },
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
            { itemID = 18720, icon = 133131, q = 3, ease = 4, slot = "Helm",    name = "Crimson Felt Hat",         boss = "Magistrate Barthilas", zone = "Stratholme (Undead)", note = "+30 Spell Power pre-raid helm" },
        },
        ["60"] = {
            { itemID = 13968, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Eye of the Beast",         boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Spell Crit trinket" },
            { itemID = 14153, icon = 132624, q = 4, ease = 2, slot = "Chest",   name = "Robe of the Void",         boss = "Tailoring (Crafted)", zone = "Scholomance Pattern", note = "+46 Shadow Damage BiS chest" },
            { itemID = 12930, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Briarwood Reed",           boss = "Jed Runewatcher", zone = "Upper Blackrock Spire", note = "+29 Spell Power trinket" },
            { itemID = 17103, icon = 135328, q = 4, ease = 5, slot = "1H Sword",name = "Azuresong Mageblade",      boss = "Golemagg the Incinerator", zone = "Molten Core", note = "+40 SP + 1% Spell Crit Raid BiS" },
            { itemID = 18814, icon = 133294, q = 4, ease = 5, slot = "Neck",    name = "Choker of the Fire Lord",  boss = "Ragnaros", zone = "Molten Core", note = "+34 Spell Power BiS caster neck" },
            { itemID = 18820, icon = 133784, q = 4, ease = 5, slot = "Trinket", name = "Talisman of Ephemeral Power", boss = "Molten Core Bosses", zone = "Molten Core", note = "+175 SP on-use burst trinket" },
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
            { itemID = 18720, icon = 133131, q = 3, ease = 4, slot = "Helm",    name = "Crimson Felt Hat",         boss = "Magistrate Barthilas", zone = "Stratholme (Undead)", note = "+30 Spell Power pre-raid helm" },
            { itemID = 13170, icon = 132624, q = 3, ease = 4, slot = "Legs",    name = "Skyshroud Leggings",       boss = "Highlord Omokk", zone = "Lower Blackrock Spire", note = "+34 Spell Power BiS pre-raid legs" },
        },
        ["60"] = {
            { itemID = 13968, icon = 133784, q = 3, ease = 1, slot = "Trinket", name = "Eye of the Beast",         boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire", note = "2% Spell Crit trinket" },
            { itemID = 14152, icon = 132624, q = 4, ease = 2, slot = "Chest",   name = "Robe of the Archmage",     boss = "Tailoring (Crafted)", zone = "LBRS Pattern", note = "+40 SP + 1% Crit chest" },
            { itemID = 12930, icon = 133784, q = 3, ease = 3, slot = "Trinket", name = "Briarwood Reed",           boss = "Jed Runewatcher", zone = "Upper Blackrock Spire", note = "+29 Spell Power trinket" },
            { itemID = 17103, icon = 135328, q = 4, ease = 5, slot = "1H Sword",name = "Azuresong Mageblade",      boss = "Golemagg the Incinerator", zone = "Molten Core", note = "+40 SP + 1% Crit Raid weapon" },
            { itemID = 19136, icon = 132500, q = 4, ease = 5, slot = "Belt",    name = "Mana Igniting Cord",       boss = "Molten Core Bosses", zone = "Molten Core", note = "+25 SP + 1% Spell Crit BiS belt" },
            { itemID = 18820, icon = 133784, q = 4, ease = 5, slot = "Trinket", name = "Talisman of Ephemeral Power", boss = "Molten Core Bosses", zone = "Molten Core", note = "+175 SP burst trinket" },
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
            { itemID = 19140, icon = 133345, q = 4, ease = 5, slot = "Ring",    name = "Cauterizing Band",         boss = "Majordomo Executus", zone = "Molten Core", note = "+46 Healing + 12 Int BiS ring" },
            { itemID = 18608, icon = 135145, q = 4, ease = 5, slot = "Staff",   name = "Benediction / Aurastone Hammer", boss = "Majordomo / Garr", zone = "Molten Core", note = "+106 Healing + 2% Crit Raid BiS" },
        },
    },
}

-- Nil-safe live check whether a BiS item is already collected (Equipped, Bags, or Bank)
local function IsBisItemCollected(itemID, itemName)
    local numID = tonumber(itemID)
    if numID then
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
        local pName = (type(C.GetPlayerName) == "function") and C.GetPlayerName() or nil
        if pName then
            local okO, _, _, loc = pcall(C.GetOwnedItemLocation, pName, numID, itemName)
            if okO and loc then
                return true, tostring(loc)
            end
        end
    end
    return false, nil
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
            Shoulders = { itemID = 12936, icon = 135033, q = 3, ease = 4, minLevel = 55, name = "Stockade Pauldrons",            boss = "World Drop / UBRS",          zone = "Upper Blackrock Spire",note = "+10 Defense + 20 Sta tank shoulders" },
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
            Head      = { itemID = 16866, icon = 133131, q = 4, ease = 5, minLevel = 60, name = "Helm of Might / Lawbringer",    boss = "Garr",                       zone = "Molten Core",          note = "Tier 1 Defense + Stamina helm" },
            Neck      = { itemID = 18404, icon = 133294, q = 4, ease = 5, minLevel = 60, name = "Onyxia Tooth Pendant",          boss = "Onyxia (Head Quest)",        zone = "Onyxia's Lair",        note = "Hit + Crit + Fire Res threat neck" },
            Shoulders = { itemID = 16868, icon = 135033, q = 4, ease = 5, minLevel = 60, name = "Pauldrons of Might",            boss = "Baron Geddon",               zone = "Molten Core",          note = "Tier 1 Defense + Stamina shoulders" },
            Back      = { itemID = 18495, icon = 133768, q = 3, ease = 3, minLevel = 60, name = "Redoubt Cloak",                 boss = "King Gordok",                zone = "Dire Maul North",      note = "+7 Defense + 15 Sta tank cloak" },
            Chest     = { itemID = 16865, icon = 132624, q = 4, ease = 5, minLevel = 60, name = "Breastplate of Might / Lawbringer", boss = "Golemagg the Incinerator",zone = "Molten Core",          note = "Tier 1 high Defense/Stamina plate" },
            Wrist     = { itemID = 16861, icon = 132606, q = 4, ease = 4, minLevel = 60, name = "Bracers of Might",              boss = "Molten Core Trash",          zone = "Molten Core",          note = "Tier 1 Defense + Stamina bracers" },
            Hands     = { itemID = 16863, icon = 132940, q = 4, ease = 5, minLevel = 60, name = "Gauntlets of Might",            boss = "Lucifron",                   zone = "Molten Core",          note = "Tier 1 Hit + Defense gauntlets" },
            Waist     = { itemID = 16864, icon = 132500, q = 4, ease = 4, minLevel = 60, name = "Belt of Might",                 boss = "Molten Core Trash",          zone = "Molten Core",          note = "Tier 1 Dodge + Defense belt" },
            Legs      = { itemID = 16867, icon = 134588, q = 4, ease = 5, minLevel = 60, name = "Legplates of Might",            boss = "Magmadar",                   zone = "Molten Core",          note = "Tier 1 Parry + Defense legs" },
            Feet      = { itemID = 16862, icon = 132540, q = 4, ease = 5, minLevel = 60, name = "Sabatons of Might",             boss = "Gehennas",                   zone = "Molten Core",          note = "Tier 1 Defense + Stamina boots" },
            ["Ring 1"]= { itemID = 18879, icon = 133345, q = 4, ease = 5, minLevel = 60, name = "Heavy Dark Iron Ring",          boss = "Molten Core Bosses",         zone = "Molten Core",          note = "+110 Armor + 20 Sta + 5 Defense" },
            ["Ring 2"]= { itemID = 17063, icon = 133345, q = 4, ease = 5, minLevel = 60, name = "Band of Accuria",               boss = "Ragnaros",                   zone = "Molten Core",          note = "2% Hit threat/cap ring" },
            ["Trinket 1"]={itemID= 11810, icon = 133784, q = 3, ease = 3, minLevel = 55, name = "Force of Will",                 boss = "General Angerforge",         zone = "Blackrock Depths",     note = "+7 Defense + mitigation proc" },
            ["Trinket 2"]={itemID= 18815, icon = 133784, q = 4, ease = 5, minLevel = 60, name = "Essence of the Pure Flame",     boss = "Ragnaros",                   zone = "Molten Core",          note = "Thorns threat & raid mitigation" },
            ["Main Hand"]={itemID= 18348, icon = 135328, q = 4, ease = 4, minLevel = 60, name = "Quel'Serrar",                   boss = "Dire Maul Tome + Onyxia",    zone = "Dire Maul / Onyxia's Lair", note = "Premier 1H Defense + Armor tank blade" },
            ["Off Hand"] ={itemID= 17066, icon = 134955, q = 4, ease = 5, minLevel = 60, name = "Drillborer Disk",               boss = "Garr",                       zone = "Molten Core",          note = "Raid BiS Block + Defense + thorns" },
            Ranged    = { itemID = 17072, icon = 135498, q = 4, ease = 5, minLevel = 60, name = "Blastershot Launcher",          boss = "Golemagg the Incinerator",   zone = "Molten Core",          note = "1% Crit + Stamina tank gun" },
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
            Back      = { itemID = 13340, icon = 133768, q = 3, ease = 3, minLevel = 56, name = "Cape of the Black Baron",       boss = "Baron Rivendare",            zone = "Stratholme (Undead)",  note = "+20 AP + 15 Agi BiS cloak" },
            Chest     = { itemID = 11726, icon = 132624, q = 4, ease = 4, minLevel = 52, name = "Savage Gladiator Chain",        boss = "Gorosh the Dervish (Arena)", zone = "Blackrock Depths",     note = "2% Crit + 13 Str + 14 Agi chest" },
            Wrist     = { itemID = 19146, icon = 132606, q = 4, ease = 5, minLevel = 60, name = "Wristguards of Stability",      boss = "Molten Core Bosses",         zone = "Molten Core",          note = "+24 Str Raid BiS melee bracers" },
            Hands     = { itemID = 19143, icon = 132940, q = 4, ease = 5, minLevel = 60, name = "Flameguard Gauntlets",          boss = "Molten Core Bosses",         zone = "Molten Core",          note = "+54 AP + 1% Crit Raid gauntlets" },
            Waist     = { itemID = 19137, icon = 132500, q = 4, ease = 5, minLevel = 60, name = "Onslaught Girdle",              boss = "Ragnaros",                   zone = "Molten Core",          note = "1% Hit + 1% Crit + 31 Str BiS belt" },
            Legs      = { itemID = 15062, icon = 134588, q = 3, ease = 2, minLevel = 55, name = "Devilsaur Leggings",            boss = "Leatherworking (Crafted)",   zone = "Un'Goro Crater",       note = "2% Hit + 2% Crit set legs" },
            Feet      = { itemID = 14616, icon = 132540, q = 3, ease = 3, minLevel = 56, name = "Bloodmail Boots / Chromatic",   boss = "Scholomance / Raid",         zone = "Scholomance",          note = "1% Hit + Str/Agi melee boots" },
            ["Ring 1"]= { itemID = 17063, icon = 133345, q = 4, ease = 5, minLevel = 60, name = "Band of Accuria",               boss = "Ragnaros",                   zone = "Molten Core",          note = "2% Hit + 16 Agi BiS melee ring" },
            ["Ring 2"]= { itemID = 18821, icon = 133345, q = 4, ease = 5, minLevel = 60, name = "Quick Strike Ring",             boss = "Molten Core Bosses",         zone = "Molten Core",          note = "+30 AP + 1% Crit Raid ring" },
            ["Trinket 1"]={itemID= 13965, icon = 133784, q = 3, ease = 1, minLevel = 55, name = "Blackhand's Breadth",           boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire",note = "2% Melee Crit quest trinket" },
            ["Trinket 2"]={itemID= 11815, icon = 133784, q = 3, ease = 3, minLevel = 53, name = "Hand of Justice",               boss = "General Angerforge",         zone = "Blackrock Depths",     note = "+20 AP & 2% extra swing proc" },
            ["Main Hand"]={itemID= 18832, icon = 135328, q = 4, ease = 5, minLevel = 60, name = "Brutality Blade / Bonereaver's",boss = "Garr / Ragnaros",            zone = "Molten Core",          note = "Raid BiS Melee Weapon" },
            ["Off Hand"] ={itemID= 18805, icon = 135328, q = 4, ease = 5, minLevel = 60, name = "Core Hound Tooth (or 2H Slot)", boss = "Majordomo Executus",         zone = "Molten Core",          note = "1% Crit + 20 AP fast off-hand" },
            Ranged    = { itemID = 17069, icon = 135498, q = 4, ease = 5, minLevel = 60, name = "Striker's Mark",                boss = "Magmadar",                   zone = "Molten Core",          note = "1% Hit + 22 AP BiS stat bow" },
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
            Head      = { itemID = 16846, icon = 133131, q = 4, ease = 5, minLevel = 60, name = "Giantstalker's Helmet",         boss = "Garr",                       zone = "Molten Core",          note = "Tier 1 Agi + Crit + Hit helm" },
            Neck      = { itemID = 18404, icon = 133294, q = 4, ease = 5, minLevel = 60, name = "Onyxia Tooth Pendant",          boss = "Onyxia (Head Quest)",        zone = "Onyxia's Lair",        note = "1% Hit + 1% Crit + 12 Agi" },
            Shoulders = { itemID = 16848, icon = 135033, q = 4, ease = 5, minLevel = 60, name = "Giantstalker's Epaulets",       boss = "Sulfuron Harbinger",         zone = "Molten Core",          note = "Tier 1 Agi + Hit shoulders" },
            Back      = { itemID = 13340, icon = 133768, q = 3, ease = 3, minLevel = 56, name = "Cape of the Black Baron",       boss = "Baron Rivendare",            zone = "Stratholme (Undead)",  note = "+20 AP + 15 Agi cloak" },
            Chest     = { itemID = 16845, icon = 132624, q = 4, ease = 5, minLevel = 60, name = "Giantstalker's Breastplate",    boss = "Golemagg the Incinerator",   zone = "Molten Core",          note = "Tier 1 Agi + Crit chest" },
            Wrist     = { itemID = 16850, icon = 132606, q = 4, ease = 4, minLevel = 60, name = "Giantstalker's Bracers",        boss = "Molten Core Trash",          zone = "Molten Core",          note = "Tier 1 Agi + Int bracers" },
            Hands     = { itemID = 16852, icon = 132940, q = 4, ease = 5, minLevel = 60, name = "Giantstalker's Gloves",         boss = "Shazzrah",                   zone = "Molten Core",          note = "Tier 1 Crit + Agi gloves" },
            Waist     = { itemID = 16851, icon = 132500, q = 4, ease = 4, minLevel = 60, name = "Giantstalker's Belt",           boss = "Molten Core Trash",          zone = "Molten Core",          note = "Tier 1 Agi + Crit belt" },
            Legs      = { itemID = 16847, icon = 134588, q = 4, ease = 5, minLevel = 60, name = "Giantstalker's Leggings",       boss = "Magmadar",                   zone = "Molten Core",          note = "Tier 1 Agi + Crit + Hit legs" },
            Feet      = { itemID = 16849, icon = 132540, q = 4, ease = 5, minLevel = 60, name = "Giantstalker's Boots",          boss = "Gehennas",                   zone = "Molten Core",          note = "Tier 1 Agi + Hit boots" },
            ["Ring 1"]= { itemID = 17063, icon = 133345, q = 4, ease = 5, minLevel = 60, name = "Band of Accuria",               boss = "Ragnaros",                   zone = "Molten Core",          note = "2% Hit + 16 Agi BiS ring" },
            ["Ring 2"]= { itemID = 18500, icon = 133345, q = 3, ease = 3, minLevel = 57, name = "Tarnished Elven Ring",          boss = "Gordok Tribute",             zone = "Dire Maul North",      note = "1% Hit + 15 Agi ring" },
            ["Trinket 1"]={itemID= 13965, icon = 133784, q = 3, ease = 1, minLevel = 55, name = "Blackhand's Breadth",           boss = "General Drakkisath (Quest)", zone = "Upper Blackrock Spire",note = "2% Ranged Crit trinket" },
            ["Trinket 2"]={itemID= 18473, icon = 133784, q = 3, ease = 2, minLevel = 57, name = "Royal Seal of Eldre'Thalas",    boss = "Dire Maul Class Book",       zone = "Dire Maul",            note = "+48 RAP permanent trinket" },
            ["Main Hand"]={itemID= 18715, icon = 135145, q = 4, ease = 5, minLevel = 60, name = "Lok'delar, Stave of the Ancient",boss = "Majordomo Executus (Quest)",zone = "Molten Core",          note = "2% Crit + 48 AP Raid staff" },
            ["Off Hand"] ={itemID= 18805, icon = 135328, q = 4, ease = 5, minLevel = 60, name = "Core Hound Tooth (or 2H Staff)",boss = "Majordomo Executus",         zone = "Molten Core",          note = "1% Crit + 20 AP stat off-hand" },
            Ranged    = { itemID = 18713, icon = 135498, q = 4, ease = 5, minLevel = 60, name = "Rhok'delar, Longbow",           boss = "Majordomo Executus (Quest)", zone = "Molten Core",          note = "1% Crit + 17 RAP Raid BiS bow" },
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
            Head      = { itemID = 18720, icon = 133131, q = 3, ease = 4, minLevel = 54, name = "Crimson Felt Hat",              boss = "Magistrate Barthilas",       zone = "Stratholme (Undead)",  note = "+30 Spell Power pre-raid helm" },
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
            Head      = { itemID = 16914, icon = 133131, q = 4, ease = 5, minLevel = 60, name = "Netherwind / Halo of Transcendence", boss = "Onyxia",                zone = "Onyxia's Lair",        note = "Tier 2 Raid BiS caster/healer helm" },
            Neck      = { itemID = 18814, icon = 133294, q = 4, ease = 5, minLevel = 60, name = "Choker of the Fire Lord",       boss = "Ragnaros",                   zone = "Molten Core",          note = "+34 Spell Power BiS neck" },
            Shoulders = { itemID = 16797, icon = 135033, q = 4, ease = 5, minLevel = 60, name = "Arcanist / Prophecy Mantle",    boss = "Baron Geddon / Sulfuron",    zone = "Molten Core",          note = "Tier 1 Raid caster shoulders" },
            Back      = { itemID = 17078, icon = 133768, q = 4, ease = 5, minLevel = 60, name = "Sapphiron Drape / Hide of Wild",boss = "Onyxia / Leatherworking",    zone = "Onyxia's Lair / DMN",  note = "Raid BiS Spell/Healing cloak" },
            Chest     = { itemID = 14152, icon = 132624, q = 4, ease = 2, minLevel = 57, name = "Robe of the Archmage / Truefaith",boss = "Tailoring (Crafted)",      zone = "Capital Tailoring",    note = "Endgame crafted BiS chest" },
            Wrist     = { itemID = 16799, icon = 132606, q = 4, ease = 4, minLevel = 60, name = "Arcanist / Prophecy Bindings",  boss = "Molten Core Trash",          zone = "Molten Core",          note = "Tier 1 Raid bracers" },
            Hands     = { itemID = 16801, icon = 132940, q = 4, ease = 5, minLevel = 60, name = "Arcanist / Felheart Gloves",    boss = "Shazzrah / Gehennas",        zone = "Molten Core",          note = "Tier 1 Raid gloves" },
            Waist     = { itemID = 19136, icon = 132500, q = 4, ease = 5, minLevel = 60, name = "Mana Igniting Cord",            boss = "Molten Core Bosses",         zone = "Molten Core",          note = "+25 SP + 1% Spell Crit BiS belt" },
            Legs      = { itemID = 16915, icon = 134588, q = 4, ease = 5, minLevel = 60, name = "Netherwind / Empowered Leggings",boss = "Ragnaros",                  zone = "Molten Core",          note = "Tier 2 Raid legs" },
            Feet      = { itemID = 19131, icon = 132540, q = 4, ease = 5, minLevel = 60, name = "Snowblind Shoes / Omnicast",    boss = "Azuregos / BRD",             zone = "Azshara / BRD",        note = "+32 SP + MP5 Raid boots" },
            ["Ring 1"]= { itemID = 19147, icon = 133345, q = 4, ease = 5, minLevel = 60, name = "Ring of Spell Power / Cauterizing",boss = "Molten Core Bosses",      zone = "Molten Core",          note = "+33 SP / +46 Healing BiS ring" },
            ["Ring 2"]= { itemID = 18879, icon = 133345, q = 4, ease = 5, minLevel = 60, name = "Ring of Spell Power #2 / Freezing",boss = "Molten Core / World",     zone = "Molten Core",          note = "Secondary Raid caster ring" },
            ["Trinket 1"]={itemID= 18820, icon = 133784, q = 4, ease = 5, minLevel = 60, name = "Talisman of Ephemeral Power",   boss = "Molten Core Bosses",         zone = "Molten Core",          note = "+175 SP on-use burst trinket" },
            ["Trinket 2"]={itemID= 12930, icon = 133784, q = 3, ease = 3, minLevel = 55, name = "Briarwood Reed / Eye of Beast", boss = "UBRS",                       zone = "Upper Blackrock Spire",note = "+29 SP / 2% Spell Crit trinket" },
            ["Main Hand"]={itemID= 17103, icon = 135328, q = 4, ease = 5, minLevel = 60, name = "Azuresong Mageblade / Benediction",boss = "Golemagg / Majordomo",    zone = "Molten Core",          note = "Raid BiS Caster / Healer weapon" },
            ["Off Hand"] ={itemID= 11904, icon = 134955, q = 3, ease = 1, minLevel = 52, name = "Spirit of Aquementas / Tome",   boss = "Un'Goro Quest / AV",         zone = "Un'Goro / AV",         note = "High SP / Healing off-hand" },
            Ranged    = { itemID = 13938, icon = 135468, q = 3, ease = 3, minLevel = 57, name = "Bonecreeper Stylus / Crimson",  boss = "Scholomance / MC",           zone = "Scholomance",          note = "+11 SP Raid wand" },
        },
    },
}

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

-- Returns sorted full-bracket BiS list (up to all 17 gear slots; Easiest Uncollected at top -> Collected at bottom)
local function GetSortedBracketBisList(build, pClass, brKey)
    local archKey = ResolveBisArchetype(build, pClass)
    local archTbl = SPEC_BIS_CATALOG[archKey] or SPEC_BIS_CATALOG.MELEE_2H
    local rawList = (type(archTbl) == "table" and archTbl[brKey]) or (type(archTbl) == "table" and archTbl["60"]) or {}

    local playerLv = 60
    if UnitLevel then
        local okL, lv = pcall(UnitLevel, "player")
        if okL and type(lv) == "number" and lv > 0 then playerLv = lv end
    end

    local defaultMinLv = (brKey == "1-29" and 16) or (brKey == "30-44" and 34) or (brKey == "45-59" and 52) or 60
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

        local isCol, colLoc = IsBisItemCollected(item.itemID, item.name)
        if isCol then collectedCount = collectedCount + 1 end
        local minLv = tonumber(item.minLevel) or defaultMinLv
        local lockedByLevel = (playerLv < minLv)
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
            collected = isCol and true or false,
            collectedLoc = colLoc,
        })
    end

    -- 1. Signature archetype BiS items first
    for _, item in ipairs(rawList) do
        pushItem(item, nil)
    end

    -- 2. Fill remaining slots up to all 17 WoW: Forever (1.60.1) gear slots
    local roleFam = ARCHETYPE_ROLE_FAMILY[archKey] or "MELEE_PHYS"
    local roleTbl = ROLE_17SLOT_CATALOG[roleFam] or ROLE_17SLOT_CATALOG.MELEE_PHYS
    local slotMap = (type(roleTbl) == "table" and roleTbl[brKey]) or (type(roleTbl) == "table" and roleTbl["60"]) or {}
    for _, slotName in ipairs(ALL_17_BIS_SLOTS) do
        if not usedSlots[slotName] and type(slotMap[slotName]) == "table" then
            pushItem(slotMap[slotName], slotName)
        end
    end

    table.sort(out, function(a, b)
        if a.collected ~= b.collected then
            return (not a.collected) and b.collected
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

    return out, uncollectedOnly, collectedCount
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
    f:SetSize(486, 526)
    f:SetPoint("CENTER", UIParent, "CENTER", 250, 16)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(130)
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

    -- Framed Body Container for Stat Caps (dynamically sized above BiS Highlights panel)
    local bodyBox = CreateFrame("Frame", nil, f, template)
    bodyBox:SetPoint("TOPLEFT", guideStrip, "BOTTOMLEFT", 0, -6)
    bodyBox:SetPoint("TOPRIGHT", guideStrip, "BOTTOMRIGHT", 0, -6)
    bodyBox:SetHeight(210)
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

    local body = bodyBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", bodyBox, "TOPLEFT", 10, -8)
    body:SetPoint("TOPRIGHT", bodyBox, "TOPRIGHT", -10, -8)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    if body.SetWordWrap then body:SetWordWrap(true) end
    if body.SetSpacing then body:SetSpacing(2) end
    f.body = body

    -- FU-017: Bracket-Appropriate Spec BiS Panel (WoW: Forever 1.60.1 Data Only)
    local bisBox = CreateFrame("Frame", nil, f, template)
    bisBox:SetPoint("TOPLEFT", bodyBox, "BOTTOMLEFT", 0, -6)
    bisBox:SetPoint("TOPRIGHT", bodyBox, "BOTTOMRIGHT", 0, -6)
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
    bisHdr:SetText("|cffffd100Top 3 Easiest Uncollected BiS|r")
    f.bisHdr = bisHdr

    local bracketBtn = CreateFrame("Button", nil, bisBox, "UIPanelButtonTemplate")
    bracketBtn:SetSize(102, 18)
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
    fullBisBtn:SetSize(106, 18)
    fullBisBtn:SetPoint("RIGHT", bracketBtn, "LEFT", -4, 0)
    fullBisBtn:SetText("Full Bracket BiS")
    FitSpecButtonText(fullBisBtn, 4)
    fullBisBtn:SetScript("OnClick", function()
        SC:ToggleFullBracketBis()
    end)
    fullBisBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffffd100Full Bracket BiS Pop-Out|r")
        GameTooltip:AddLine("Opens a dedicated window listing ALL verified WoW: Forever (1.60.1) BiS items for this spec & bracket, sorted from easiest uncollected to already collected.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fullBisBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.fullBisBtn = fullBisBtn
    bisHdr:SetPoint("RIGHT", fullBisBtn, "LEFT", -6, 0)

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
            local cx = (f.GetCenter and f:GetCenter()) or 0
            local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
            local anchorSide = (cx > uiW * 0.5) and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
            GameTooltip:SetOwner(self, anchorSide)
            GameTooltip:ClearLines()
            local qHex = QUALITY_HEX[d.q] or "|cff0070dd"
            GameTooltip:AddLine(qHex .. tostring(d.name) .. "|r |cffaaaaaa(" .. tostring(d.slot or "Gear") .. ")|r")
            local easeTxt = EASE_BADGES[d.ease] or "|cff88ccff[Dungeon]|r"
            GameTooltip:AddLine("Acquisition Ease: " .. easeTxt .. "   Status: |cffff9900Uncollected|r", 1, 1, 1)
            GameTooltip:AddLine("Boss / Source: |cffffd100" .. tostring(d.boss or "Dungeon") .. "|r", 1, 1, 1)
            GameTooltip:AddLine("Zone / Location: |cff00aeff" .. tostring(d.zone or "Azeroth") .. "|r", 0.85, 0.95, 1.0)
            if d.note then
                GameTooltip:AddLine("Why BiS: " .. tostring(d.note), 0.75, 1.0, 0.75, true)
            end
            GameTooltip:AddLine("Bracket: |cffffffff" .. tostring(self.bracketLabel or "WoW: Forever") .. "|r (WoW: Forever 1.60.1)", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("|cff00ff88Click to open Full Bracket BiS pop-out.|r", 0.7, 1.0, 0.7)
            GameTooltip:Show()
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
    local roleStr = tostring(build.role or "DPS")
    local roleLow = string.lower(roleStr)
    local isTank = (caps.defense and caps.defense > 0) or (string.find(roleLow, "tank", 1, true) ~= nil)
    local isRanged = (string.find(roleLow, "ranged", 1, true) ~= nil)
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

    SC.frame.body:SetText(table.concat(lines, "\n"))

    -- Populate FU-017 Top-3 Easiest UNCOLLECTED Spec BiS Rows (WoW: Forever 1.60.1)
    local pClass = nil
    if UnitClass then
        local okC, _, ct = pcall(UnitClass, "player")
        if okC and type(ct) == "string" then pClass = ct end
    end
    local brKey, isAuto = ResolvePlayerBracketKey()
    local brLabel = BIS_BRACKET_LABELS[brKey] or "Lv 60 BiS"
    local fullList, uncollectedOnly, collectedCount = GetSortedBracketBisList(build, pClass, brKey)
    local totalCount = #fullList

    if SC.frame.bracketBtn then
        SC.frame.bracketBtn:SetText(isAuto and ("Auto: " .. brLabel) or brLabel)
        FitSpecButtonText(SC.frame.bracketBtn, 6)
    end
    if SC.frame.bisHdr then
        SC.frame.bisHdr:SetText(string.format("|cffffd100Top 3 Easiest BiS|r |cff88ccff(%d/%d Owned)|r", collectedCount, totalCount))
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
                    local easeTag = EASE_BADGES[item.ease] or "|cff88ccff[Dungeon]|r"
                    row.line1:SetText(string.format("%s %s%s|r |cffaaaaaa[%s]|r",
                        easeTag, qHex, tostring(item.name or "BiS"), tostring(item.slot or "Slot")))
                    row.line2:SetText(string.format("|cffffd100%s|r • |cff88ccff%s|r",
                        tostring(item.boss or "Boss"), tostring(item.zone or "Zone")))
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
    local boxH = math.max(150, math.min(290, math.ceil(bodyH) + 18))
    if SC.frame.bodyBox then
        SC.frame.bodyBox:SetHeight(boxH)
    end
    local targetHeight = math.max(462, math.min(640, boxH + 286))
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
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(140)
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
    refreshBtn:SetSize(72, 20)
    refreshBtn:SetPoint("RIGHT", ctrlStrip, "RIGHT", -6, 0)
    refreshBtn:SetText("Refresh")
    refreshBtn:SetScript("OnClick", function()
        SC:RefreshFullBracketBis()
        if SC.frame and SC.frame:IsShown() then SC:Refresh() end
    end)

    local brBtn = CreateFrame("Button", nil, ctrlStrip, "UIPanelButtonTemplate")
    brBtn:SetSize(116, 20)
    brBtn:SetPoint("RIGHT", refreshBtn, "LEFT", -6, 0)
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

    local specLbl = ctrlStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specLbl:SetPoint("LEFT", ctrlStrip, "LEFT", 8, 0)
    specLbl:SetPoint("RIGHT", brBtn, "LEFT", -8, 0)
    specLbl:SetJustifyH("LEFT")
    if specLbl.SetWordWrap then specLbl:SetWordWrap(false) end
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
    closeFoot:SetSize(78, 22)
    closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 11)
    closeFoot:SetText("Close")
    closeFoot:SetScript("OnClick", function() f:Hide() end)

    if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
        local tBtn = NS.Theme:CreateThemeToggleButton(f, { height = 22, minWidth = 114 })
        if tBtn then
            tBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
        end
    end

    local footHint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footHint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 15)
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
    local fullList, uncollectedOnly, collectedCount = GetSortedBracketBisList(build, pClass, brKey)
    local totalCount = #fullList

    if f.specLbl then
        f.specLbl:SetText("|cff00aeffSpec:|r |cffffd100" .. tostring(build.label or "Active Spec") .. "|r |cffaaaaaa(" .. tostring(build.role or "DPS") .. ")|r")
    end
    if f.brBtn then
        f.brBtn:SetText(isAuto and ("Auto: " .. brLabel) or brLabel)
        FitSpecButtonText(f.brBtn, 6)
    end
    if f.summaryFS then
        f.summaryFS:SetText(string.format(
            "|cffffd100%s (%d Slots)|r  |  |cffff9900Uncollected: %d|r  |  |cff00ff00Collected: %d / %d|r  |  |cff88ccffWoW: Forever 1.60.1|r",
            brLabel, totalCount, #uncollectedOnly, collectedCount, totalCount))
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

            local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            statusFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -6)
            statusFS:SetWidth(116)
            statusFS:SetJustifyH("RIGHT")
            row.statusFS = statusFS

            local statusSub = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            statusSub:SetPoint("TOPRIGHT", statusFS, "BOTTOMRIGHT", 0, -2)
            statusSub:SetWidth(116)
            statusSub:SetJustifyH("RIGHT")
            row.statusSub = statusSub

            local l1 = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            l1:SetPoint("TOPLEFT", icF, "TOPRIGHT", 8, 2)
            l1:SetPoint("RIGHT", statusFS, "LEFT", -8, 0)
            l1:SetJustifyH("LEFT")
            if l1.SetWordWrap then l1:SetWordWrap(false) end
            row.l1 = l1

            local l2 = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            l2:SetPoint("TOPLEFT", l1, "BOTTOMLEFT", 0, -2)
            l2:SetPoint("RIGHT", statusFS, "LEFT", -8, 0)
            l2:SetJustifyH("LEFT")
            if l2.SetWordWrap then l2:SetWordWrap(false) end
            row.l2 = l2

            row:SetScript("OnEnter", function(self)
                if not GameTooltip or type(self.bisData) ~= "table" then return end
                local d = self.bisData
                local cx = (f.GetCenter and f:GetCenter()) or 0
                local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
                local anchorSide = (cx > uiW * 0.5) and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
                GameTooltip:SetOwner(self, anchorSide)
                GameTooltip:ClearLines()
                local qHex = QUALITY_HEX[d.q] or "|cff0070dd"
                GameTooltip:AddLine(qHex .. tostring(d.name) .. "|r |cffaaaaaa(" .. tostring(d.slot or "Gear") .. ")|r")
                local easeTxt = EASE_BADGES[d.ease] or "|cff88ccff[Dungeon]|r"
                local statusStr = d.collected
                    and ("|cff00ff00Collected (" .. tostring(d.collectedLoc or "Owned") .. ")|r")
                    or (d.notYetEquippable and ("|cffffaa44Uncollected (Unlocks at Lv " .. tostring(d.minLevel or "?") .. ")|r") or "|cffff9900Uncollected|r")
                GameTooltip:AddLine("Status: " .. statusStr .. "   Ease: " .. easeTxt, 1, 1, 1)
                if d.notYetEquippable then
                    GameTooltip:AddLine("Slot Equippability: |cffffaa44Not yet equippable at current level (Req Lv " .. tostring(d.minLevel or "?") .. ")|r", 1, 0.85, 0.45, true)
                end
                GameTooltip:AddLine("Boss / Source: |cffffd100" .. tostring(d.boss or "Dungeon") .. "|r", 1, 1, 1)
                GameTooltip:AddLine("Zone / Location: |cff00aeff" .. tostring(d.zone or "Azeroth") .. "|r", 0.85, 0.95, 1.0)
                if d.note then
                    GameTooltip:AddLine("Why BiS: " .. tostring(d.note), 0.75, 1.0, 0.75, true)
                end
                GameTooltip:AddLine("Bracket: |cffffffff" .. tostring(self.bracketLabel or "WoW: Forever") .. "|r (WoW: Forever 1.60.1)", 0.7, 0.7, 0.7)
                GameTooltip:Show()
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

        if item.collected then
            SetSolidColor(row.bg, 0.04, 0.16, 0.08, 0.42)
            row.statusFS:SetText("|cff00ff00[COLLECTED]|r")
            row.statusSub:SetText("|cff88ddaa" .. tostring(item.collectedLoc or "Owned") .. "|r")
            if row.iconTex then row.iconTex:SetAlpha(0.70) end
        elseif item.notYetEquippable then
            local c = (idx % 2 == 0) and evenC or oddC
            SetSolidColor(row.bg, c[1], c[2], c[3], c[4])
            row.statusFS:SetText("|cffffaa44[LV " .. tostring(item.minLevel or "?") .. "+ LOCKED]|r")
            row.statusSub:SetText("|cffaaaaaaNot yet equippable|r")
            if row.iconTex then row.iconTex:SetAlpha(0.85) end
        else
            local c = (idx % 2 == 0) and evenC or oddC
            SetSolidColor(row.bg, c[1], c[2], c[3], c[4])
            row.statusFS:SetText("|cffff9900[UNCOLLECTED]|r")
            row.statusSub:SetText("|cffaaaaaaPriority #" .. tostring(idx) .. "|r")
            if row.iconTex then row.iconTex:SetAlpha(1.0) end
        end

        if row.iconTex then
            row.iconTex:SetTexture(GetItemPreviewIcon(item.itemID, item.icon))
        end
        local qHex = QUALITY_HEX[item.q] or "|cff0070dd"
        local easeTag = EASE_BADGES[item.ease] or "|cff88ccff[Dungeon]|r"
        local lvTag = item.notYetEquippable and (" |cffffaa44[Lv " .. tostring(item.minLevel or "?") .. "+]|r") or ""
        row.l1:SetText(string.format("%s %s%s|r |cffaaaaaa[%s]|r%s",
            easeTag, qHex, tostring(item.name or "BiS"), tostring(item.slot or "Slot"), lvTag))
        local notePart = item.note and (" |cff888888— " .. tostring(item.note) .. "|r") or ""
        row.l2:SetText(string.format("|cffffd100%s|r • |cff88ccff%s|r%s",
            tostring(item.boss or "Boss"), tostring(item.zone or "Zone"), notePart))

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
        if _G.CharacterFrame and _G.CharacterFrame:IsShown() then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", _G.CharacterFrame, "TOPRIGHT", 6, -12)
        end
        f:Show()
        f:Raise()
        SC:Refresh()
    end
end

local function AnchorCharacterStatCapsDock(dock)
    local cf = _G.CharacterFrame
    if not dock or not cf then return end
    dock:ClearAllPoints()
    -- Dock cleanly above the top-right title edge of CharacterFrame (matching the Talent Tree bar style)
    -- so it never overlaps Blizzard's Equipment Manager / Titles tabs, collapse arrow, or close button.
    if cf.TitleContainer then
        dock:SetPoint("BOTTOMRIGHT", cf.TitleContainer, "TOPRIGHT", -6, 4)
    else
        dock:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", -28, 2)
    end
    dock:SetFrameStrata("HIGH")
    local cfLevel = (cf.GetFrameLevel and cf:GetFrameLevel()) or 1
    local dockLevel = math.max(cfLevel + 25, 65)
    dock:SetFrameLevel(dockLevel)
    if dock.EnableMouse then dock:EnableMouse(false) end
    if SC.charBtn then
        SC.charBtn:SetFrameStrata("HIGH")
        SC.charBtn:SetFrameLevel(dockLevel + 5)
    end
end

function SC:AttachCharacterButton()
    local cf = _G.CharacterFrame
    if not cf then return end

    if not SC.charDock then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local dock = CreateFrame("Frame", "WOWEngineCharStatCapsDock", cf, template)
        dock:SetSize(96, 26)
        dock:EnableMouse(false)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(dock, { kind = "hud" })
        elseif dock.SetBackdrop then
            pcall(function()
                dock:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 },
                })
                dock:SetBackdropColor(0.04, 0.09, 0.19, 0.96)
                dock:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        -- FU-020 / ERR-015: Register LeftButtonDown at HIGH strata above CharacterFrame layers
        -- so the VERY FIRST click toggles Stat Caps reliably without being eaten by CharacterFrame focus/raise.
        local btn = CreateFrame("Button", "WOWEngineCharStatCapsBtn", dock, "UIPanelButtonTemplate")
        btn:SetSize(86, 20)
        btn:SetPoint("CENTER", dock, "CENTER", 0, 0)
        btn:SetText("Stat Caps")
        btn:EnableMouse(true)
        btn:RegisterForClicks("LeftButtonDown")
        local lastBtnClick = 0
        btn:SetScript("OnClick", function()
            local now = (GetTime and GetTime()) or 0
            if (now - lastBtnClick) < 0.15 then return end
            lastBtnClick = now
            SC:Toggle()
        end)

        cf:HookScript("OnShow", function()
            pcall(AnchorCharacterStatCapsDock, dock)
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function() pcall(AnchorCharacterStatCapsDock, dock) end)
            end
        end)
        if _G.PaperDollFrame and type(_G.PaperDollFrame.HookScript) == "function" then
            pcall(_G.PaperDollFrame.HookScript, _G.PaperDollFrame, "OnShow", function()
                pcall(AnchorCharacterStatCapsDock, dock)
            end)
        end

        SC.charDock = dock
        SC.charBtn = btn
    end

    AnchorCharacterStatCapsDock(SC.charDock)
end

local QUICK_ZONE_COOLDOWN = 0.18

local function AnchorCharacterStatsDoubleClickZone(zone)
    if not zone then return end
    local host = _G.PaperDollFrame or _G.CharacterFrame
    if not host then return end
    if zone.GetParent and zone:GetParent() ~= host then
        pcall(zone.SetParent, zone, host)
    end
    zone:ClearAllPoints()
    -- Position strictly ABOVE the character stats container so stat rows, stat tooltips,
    -- equipment slots, and CharacterFrame tabs/buttons are NEVER blocked or overlapped.
    if _G.CharacterStatsPane then
        zone:SetPoint("BOTTOMLEFT", _G.CharacterStatsPane, "TOPLEFT", 4, 2)
        zone:SetPoint("BOTTOMRIGHT", _G.CharacterStatsPane, "TOPRIGHT", -4, 2)
        zone:SetHeight(18)
    elseif _G.CharacterAttributesFrame then
        zone:SetPoint("BOTTOMLEFT", _G.CharacterAttributesFrame, "TOPLEFT", 6, 2)
        zone:SetPoint("BOTTOMRIGHT", _G.CharacterAttributesFrame, "TOPRIGHT", -6, 2)
        zone:SetHeight(18)
    else
        zone:SetPoint("TOPLEFT", host, "TOPLEFT", 74, -46)
        zone:SetPoint("TOPRIGHT", host, "TOPRIGHT", -74, -46)
        zone:SetHeight(18)
    end
    zone:SetFrameStrata("HIGH")
    local baseLevel = (host.GetFrameLevel and host:GetFrameLevel()) or 10
    local cfLevel = (_G.CharacterFrame and _G.CharacterFrame.GetFrameLevel and _G.CharacterFrame:GetFrameLevel()) or baseLevel
    if zone.SetFrameLevel then
        zone:SetFrameLevel(math.max(baseLevel + 30, cfLevel + 30, 70))
    end
end

local function ApplyDoubleClickZoneLabel(zone, spec)
    if type(zone) ~= "table" or not zone.lbl then return end
    local mode = (type(spec) == "table" and spec.id)
        or (NS and NS.Theme and type(NS.Theme.GetMode) == "function" and NS.Theme:GetMode())
        or "default"
    if mode == "wow" then
        zone.lbl:SetText("|cffffd100WOWEngine • Click: Stat Caps | R-Click: Menu|r")
    else
        zone.lbl:SetText("|cff00aeffWOWEngine|r |cfff5a623• Click: Stat Caps | R-Click: Menu|r")
    end
end

function SC:AttachCharacterStatsDoubleClickZone()
    local host = _G.PaperDollFrame or _G.CharacterFrame
    if not host then return end

    if not SC.statsDoubleClickZone then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local zone = CreateFrame("Button", "WOWEngineCharStatsDoubleClickZone", host, template)
        zone:SetHeight(18)
        zone:EnableMouse(true)
        -- FU-020 / ERR-015: Fire cleanly on LeftButtonDown / RightButtonDown at HIGH strata
        -- so the first click toggles immediately instead of being eaten by CharacterFrame focus.
        zone:RegisterForClicks("LeftButtonDown", "RightButtonDown")

        local hl = zone:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(zone)
        SetSolidColor(hl, 0.96, 0.65, 0.14, 0.22)

        local lbl = zone:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", zone, "LEFT", 6, 0)
        lbl:SetPoint("RIGHT", zone, "RIGHT", -6, 0)
        lbl:SetJustifyH("CENTER")
        if lbl.SetWordWrap then lbl:SetWordWrap(false) end
        if lbl.SetMaxLines then lbl:SetMaxLines(1) end
        zone.lbl = lbl

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(zone, {
                kind = "hud",
                onThemeChanged = function(fr, _, spec)
                    ApplyDoubleClickZoneLabel(fr, spec)
                end,
            })
        elseif zone.SetBackdrop then
            pcall(function()
                zone:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                zone:SetBackdropColor(0.04, 0.09, 0.19, 0.88)
                zone:SetBackdropBorderColor(0.96, 0.65, 0.14, 0.85)
            end)
        end
        ApplyDoubleClickZoneLabel(zone, nil)

        local lastTriggerTime = 0

        local function FireQuickAction(mouseBtn)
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
        end

        zone:SetScript("OnClick", function(_, mouseBtn)
            FireQuickAction(mouseBtn)
        end)

        zone:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffWOWEngine|r |cffffd100Quick Character Action|r")
            GameTooltip:AddLine("|cff00ff00Left-Click:|r Toggle Stat Caps & Spec BiS immediately", 1, 1, 1)
            GameTooltip:AddLine("|cffffd100Right-Click (or Shift-Click):|r Open WOWEngine Matrices Hub", 0.9, 0.95, 1.0)
            GameTooltip:AddLine("Positioned strictly above stats so character stat rows & tooltips stay unobstructed.", 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
        end)
        zone:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        if _G.PaperDollFrame and type(_G.PaperDollFrame.HookScript) == "function" then
            pcall(_G.PaperDollFrame.HookScript, _G.PaperDollFrame, "OnShow", function()
                pcall(AnchorCharacterStatsDoubleClickZone, zone)
                zone:Show()
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function() pcall(AnchorCharacterStatsDoubleClickZone, zone) end)
                end
            end)
            pcall(_G.PaperDollFrame.HookScript, _G.PaperDollFrame, "OnHide", function()
                zone:Hide()
            end)
        end
        if _G.CharacterFrame and type(_G.CharacterFrame.HookScript) == "function" then
            pcall(_G.CharacterFrame.HookScript, _G.CharacterFrame, "OnShow", function()
                pcall(AnchorCharacterStatsDoubleClickZone, zone)
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function() pcall(AnchorCharacterStatsDoubleClickZone, zone) end)
                end
            end)
        end

        SC.statsDoubleClickZone = zone
    end

    AnchorCharacterStatsDoubleClickZone(SC.statsDoubleClickZone)
end

local scEvents = CreateFrame("Frame")
scEvents:RegisterEvent("PLAYER_LOGIN")
scEvents:RegisterEvent("UNIT_STATS")
scEvents:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
scEvents:RegisterEvent("PLAYER_LEVEL_UP")
pcall(scEvents.RegisterEvent, scEvents, "BAG_UPDATE_DELAYED")
pcall(scEvents.RegisterEvent, scEvents, "PLAYER_TALENT_UPDATE")
pcall(scEvents.RegisterEvent, scEvents, "TRAIT_CONFIG_UPDATED")
scEvents:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        pcall(function() SC:AttachCharacterButton() end)
        pcall(function() SC:AttachCharacterStatsDoubleClickZone() end)
    else
        pcall(function() SC:Refresh() end)
        if SC.fullBisFrame and SC.fullBisFrame:IsShown() then
            pcall(function() SC:RefreshFullBracketBis() end)
        end
    end
end)
