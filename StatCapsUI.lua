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

-- Returns sorted full-bracket BiS list (Easiest Uncollected at top -> Already Collected at bottom)
local function GetSortedBracketBisList(build, pClass, brKey)
    local archKey = ResolveBisArchetype(build, pClass)
    local archTbl = SPEC_BIS_CATALOG[archKey] or SPEC_BIS_CATALOG.MELEE_2H
    local rawList = (type(archTbl) == "table" and archTbl[brKey]) or (type(archTbl) == "table" and archTbl["60"]) or {}

    local out = {}
    local uncollectedOnly = {}
    local collectedCount = 0

    for _, item in ipairs(rawList) do
        if type(item) == "table" and item.name then
            local isCol, colLoc = IsBisItemCollected(item.itemID, item.name)
            if isCol then collectedCount = collectedCount + 1 end
            local entry = {
                itemID = item.itemID,
                icon = item.icon,
                q = item.q or 3,
                ease = tonumber(item.ease) or 3,
                slot = item.slot or "Gear",
                name = item.name,
                boss = item.boss or "Boss",
                zone = item.zone or "Azeroth",
                note = item.note,
                collected = isCol and true or false,
                collectedLoc = colLoc,
            }
            table.insert(out, entry)
        end
    end

    table.sort(out, function(a, b)
        if a.collected ~= b.collected then
            return (not a.collected) and b.collected
        end
        if a.ease ~= b.ease then
            return a.ease < b.ease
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
    f:SetSize(584, 480)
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
    scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(520, 100)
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
            "|cffffd100%s|r  |  |cffff9900Uncollected: %d|r  |  |cff00ff00Collected: %d / %d|r  |  |cff88ccffWoW: Forever 1.60.1|r",
            brLabel, #uncollectedOnly, collectedCount, totalCount))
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
                    or "|cffff9900Uncollected|r"
                GameTooltip:AddLine("Status: " .. statusStr .. "   Ease: " .. easeTxt, 1, 1, 1)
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
        row.l1:SetText(string.format("%s %s%s|r |cffaaaaaa[%s]|r",
            easeTag, qHex, tostring(item.name or "BiS"), tostring(item.slot or "Slot")))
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

    local viewW = (f.scroll and f.scroll.GetWidth and f.scroll:GetWidth()) or 520
    if viewW < 300 then viewW = 520 end
    content:SetSize(viewW, math.max(120, y + 6))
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
