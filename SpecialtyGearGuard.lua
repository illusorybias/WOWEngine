local addonName, NS = ...
NS.SpecialtyGearGuard = NS.SpecialtyGearGuard or {}
local SGG = NS.SpecialtyGearGuard
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

-- ============================================================
-- FU-120 / FU-121 / FU-129 / FU-130: UNIFIED SPECIALTY GEAR, AQUATIC, SPECIAL-USE,
-- BOP RECIPE, DARKMOON FAIRE & REPUTATION TURN-IN TAGGER + SELL / DE / DELETE GUARD
-- (Across Player Bags, 48-Slot Personal Bank Vault, Personal Bank Bags & 98-Slot Guild Bank!)
-- Exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- 100% Blizzard TOS & Interface 16001 Combat-Safe:
--   * Profession Skill Gear & Tools (Herb+2/+5, Fish+2/+5/+25, Mine+2/+5/+7, Skin+5/+10, Rods, Poles)
--   * Movement & Mount Speed Gear (Speed+, Ride+: Minor Speed, Mithril Spurs, Rocket Boots, Stopwatch, Carrot)
--   * Aquatic Utility Gear (WWalk, Breath, Swim+: On-Use/Equip Water Walking, Underwater Breathing, Swim Speed)
--   * Situational Use/Equip Utility Gear (Port, Fall, Stealth, Gadget: Transporters, Parachute Cloak,
--     Catseye Goggles, Cloaking Device, Jumper Cables, Reflectors, Mind Control Cap, Net-o-Matic, PvP Insignia)
--   * Unified Bind-on-Pickup Recipes (BoP-Tail, BoP-Ench, BoP-BS, BoP-LW, BoP-Alch, BoP-Eng, BoP-Cook, BoP-FA, BoP Rec)
--     with live Learnable / Already Known / Wrong Profession tooltip breakdown
--   * Full Darkmoon Faire & Darkmoon Rep Turn-Ins (DMF REP, DMF TIX, DMF CARD, DMF DECK, DMF)
--     with exact batch size + Rep & Ticket reward breakdown and Grey-Junk / Guild Bank Trash immunity!
--   * Full Classic + WoW: Forever 1.60.1 Reputation Turn-In Items (TMH REP, HYJ REP, AD REP, CC REP, AQ REP,
--     ZG REP, TB REP, NC REP, ACA/DSL, PVP REP, REP: Deadwood Tribal Beads, Severed Legashi Horn,
--     Winterfall Spirit Beads, Deadwood Headdress Feather, Blackmaw Pouch, Al'Aketh Cultist's Ear,
--     Mote of Unstable Magic, Carved Centaur Totem, Unsullied Owl Statuette, Waylaid/Sealed Crates & Writs,
--     Scourgestones, Twilight Texts, ZG Coins/Bijous, Dark Iron Residue, Marks of Honor & more — excluding
--     everyday trade mats like Runecloth/Silk/Leather/Iron/Coal/Kingsblood!)
--   * Full Visual Corner Pill Badges, 1px Accent Borders & Rich Tooltips in Player Bags, Personal Bank & Guild Bank!
--   * Zero false positives on combat stat trinkets/gear, everyday crafting mats, or disposable stackable potions.
--   * Prompts BEFORE Vendor Sell, Disenchant (13262), or Drag-Delete (DELETE_ITEM_CONFIRM via ClearCursor, zero taint)!
-- ============================================================

local DISENCHANT_SPELL_ID = 13262

-- Verified Classic / WoW: Forever 1.60.1 Profession Skill Enchantment IDs from item hyperlinks
local PROF_ENCHANT_ID_TAGS = {
    [844]  = "Herb+2",  -- Enchant Gloves - Herbalism (+2)
    [906]  = "Herb+5",  -- Enchant Gloves - Advanced Herbalism (+5)
    [843]  = "Mine+2",  -- Enchant Gloves - Mining (+2)
    [909]  = "Mine+5",  -- Enchant Gloves - Advanced Mining (+5)
    [846]  = "Fish+2",  -- Enchant Gloves - Fishing (+2)
    [2603] = "Fish+5",  -- Eternium Line (+5 Fishing)
    [865]  = "Skin+5",  -- Enchant Gloves - Skinning (+5)
}

-- Verified Classic / WoW: Forever 1.60.1 Movement & Mount Speed Enchantment IDs (category = "speed")
local SPEED_ENCHANT_ID_TAGS = {
    [911]  = "Speed+",  -- Enchant Boots - Minor Speed
    [464]  = "Ride+",   -- Mithril Spurs (Boots)
    [930]  = "Ride+",   -- Enchant Gloves - Riding Skill
}

-- Verified Classic / WoW: Forever 1.60.1 Permanent Bag Tools, Rods, Fishing Poles & Iconic Profession Gear (category = "prof")
-- Cross-verified against WoW Forever 1.60.1.71139 ItemSparse TotemCategoryID tools & Wowhead Forever XML!
-- Strictly permanent tools & gear ONLY — stackable consumables (Simple/Star Wood, Flux, Vials, Thread, Lures) excluded!
local KNOWN_PROF_TOOL_META_BY_ID = {
    -- FU-131: Campfire & Cooking Permanent Bag Tool
    [4471]   = { name = "Flint and Tinder",                    tag = "CAMP",    detail = "Protected Tool: Flint and Tinder (Required for Basic Campfire & Cooking)" },
    -- Rogue & Forever 1.60.1 Multi-Profession Bag Tools
    [5060]   = { name = "Thieves' Tools",                      tag = "TOOL",    detail = "Protected Tool: Thieves' Tools (Permanent Rogue Lockpicking & Disarm Trap Tool)" },
    [260811] = { name = "Gnomish Army Knife",                  tag = "TOOL",    detail = "Protected Multi-Tool: Gnomish Army Knife (Spanner, Micro-Adjustor, Hammer & Mining Pick)" },
    -- Enchanting Rods (Irreplaceable Soulbound Required Bag Tools)
    [6218]   = { name = "Runed Copper Rod",                    tag = "EnchRod", detail = "Protected Enchanting Tool: Runed Copper Rod (Required Bag Tool)" },
    [6339]   = { name = "Runed Silver Rod",                    tag = "EnchRod", detail = "Protected Enchanting Tool: Runed Silver Rod (Required Bag Tool)" },
    [11130]  = { name = "Runed Golden Rod",                    tag = "EnchRod", detail = "Protected Enchanting Tool: Runed Golden Rod (Required Bag Tool)" },
    [11145]  = { name = "Runed Truesilver Rod",                tag = "EnchRod", detail = "Protected Enchanting Tool: Runed Truesilver Rod (Required Bag Tool)" },
    [16207]  = { name = "Runed Arcanite Rod",                  tag = "EnchRod", detail = "Protected Enchanting Tool: Runed Arcanite Rod (Required Bag Tool)" },
    -- Alchemy Transmute Tools (Classic + Forever 1.60.1)
    [9149]   = { name = "Philosopher's Stone",                 tag = "Alch",    detail = "Protected Alchemy Tool: Philosopher's Stone (Required in Bags for Transmutes)" },
    [13503]  = { name = "Alchemist's Stone",                   tag = "Alch",    detail = "Protected Alchemy Tool: Alchemist's Stone (Trinket & Philosopher's Stone Transmute Tool)" },
    -- Engineering, Blacksmithing, Mining & Skinning Required Bag Tools (Classic + Forever 1.60.1)
    [6219]   = { name = "Arclight Spanner",                    tag = "Eng",     detail = "Protected Engineering Tool: Arclight Spanner (Required Bag Tool)" },
    [10498]  = { name = "Gyromatic Micro-Adjustor",            tag = "Eng",     detail = "Protected Engineering Tool: Gyromatic Micro-Adjustor (Required Bag Tool)" },
    [5956]   = { name = "Blacksmith Hammer",                   tag = "BS",      detail = "Protected Blacksmithing Tool: Blacksmith Hammer (Required Bag Tool)" },
    [285280] = { name = "Mithril Blacksmith Hammer",           tag = "BS",      detail = "Protected Blacksmithing Tool: Mithril Blacksmith Hammer (Serves as Blacksmith Hammer)" },
    [285281] = { name = "Arcanite Blacksmith Hammer",          tag = "BS",      detail = "Protected Blacksmithing Tool: Arcanite Blacksmith Hammer (Serves as Blacksmith Hammer)" },
    [2901]   = { name = "Mining Pick",                         tag = "Mine",    detail = "Protected Mining Tool: Mining Pick (Required Bag Tool)" },
    [6206]   = { name = "Rock Chipper",                        tag = "Mine",    detail = "Protected Mining Tool: Rock Chipper (Serves as a Mining Pick)" },
    [259229] = { name = "Vindael's Spectral Pickaxe",          tag = "Mine",    detail = "Protected Mining Tool: Vindael's Spectral Pickaxe (Reveals Ghostly Iron & Serves as Mining Pick)" },
    [7005]   = { name = "Skinning Knife",                      tag = "Skin",    detail = "Protected Skinning Tool: Skinning Knife (Required Bag Tool)" },
    [269716] = { name = "Keen Skinning Knife",                 tag = "Skin+3",  detail = "Protected Skinning Tool: Keen Skinning Knife (+3 Skinning & Serves as Skinning Knife)" },
    -- Fishing Poles & Forever 1.60.1 Fishing Gear
    [6256]   = { name = "Fishing Pole",                        tag = "Fish",    detail = "Protected Fishing Tool: Fishing Pole" },
    [12225]  = { name = "Blump Family Fishing Pole",           tag = "Fish+3",  detail = "Protected Fishing Pole: Blump Family Fishing Pole (+3 Fishing)" },
    [6365]   = { name = "Strong Fishing Pole",                 tag = "Fish+5",  detail = "Protected Fishing Pole: Strong Fishing Pole (+5 Fishing)" },
    [6366]   = { name = "Darkwood Fishing Pole",               tag = "Fish+15", detail = "Protected Fishing Pole: Darkwood Fishing Pole (+15 Fishing)" },
    [6367]   = { name = "Big Iron Fishing Pole",               tag = "Fish+20", detail = "Protected Fishing Pole: Big Iron Fishing Pole (+20 Fishing)" },
    [19022]  = { name = "Nat Pagle's Extreme Angler FC-5000",  tag = "Fish+25", detail = "Protected Fishing Pole: Nat Pagle's Extreme Angler FC-5000 (+25 Fishing)" },
    [19970]  = { name = "Arcanite Fishing Pole",               tag = "Fish+35", detail = "Protected Fishing Pole: Arcanite Fishing Pole (+35 Fishing)" },
    [7996]   = { name = "Worn Fishing Hat",                    tag = "Fish+5",  detail = "Auto Profession Gear: Worn Fishing Hat (+5 Fishing)" },
    [19972]  = { name = "Lucky Fishing Hat",                   tag = "Fish+5",  detail = "Auto Profession Gear: Lucky Fishing Hat (+5 Fishing)" },
    [19969]  = { name = "Nat Pagle's Extreme Fishing Boots",   tag = "Fish+5",  detail = "Auto Profession Gear: Nat Pagle's Extreme Fishing Boots (+5 Fishing)" },
    [259846] = { name = "Wide-Brimmed Fishing Hat",            tag = "Fish+25", detail = "Auto Profession Gear: Wide-Brimmed Fishing Hat (On-Use +25 Fishing Lure)" },
    -- Iconic Profession-Buff Armor & Weapons
    [7349]   = { name = "Herbalist's Gloves",                  tag = "Herb+5",  detail = "Auto Profession Gear: Herbalist's Gloves (+5 Herbalism)" },
    [19727]  = { name = "Bloodscythe",                         tag = "Herb",    detail = "Protected Herbalism Tool: Bloodscythe (Bloodvine Harvesting Sickle)" },
    [12709]  = { name = "Pip's Skinner",                       tag = "Skin+5",  detail = "Auto Profession Gear: Pip's Skinner (+5 Skinning)" },
    [12738]  = { name = "Finkle's Skinner",                    tag = "Skin+10", detail = "Auto Profession Gear: Finkle's Skinner (+10 Skinning)" },
    [19901]  = { name = "Zulian Slicer",                       tag = "Skin+10", detail = "Auto Profession Gear: Zulian Slicer (+10 Skinning)" },
    [9375]   = { name = "Expert Goldminer's Helmet",           tag = "Mine+7",  detail = "Auto Profession Gear: Expert Goldminer's Helmet (+7 Mining)" },
    [10542]  = { name = "Goblin Mining Helmet",                tag = "Mine+5",  detail = "Auto Profession Gear: Goblin Mining Helmet (+5 Mining)" },
}

local KNOWN_PROF_GEAR_BY_ID = {}
local KNOWN_PROF_TOOL_META_BY_NAME = {}
for id, rec in pairs(KNOWN_PROF_TOOL_META_BY_ID) do
    KNOWN_PROF_GEAR_BY_ID[id] = rec.tag
    if type(rec.name) == "string" and rec.name ~= "" then
        KNOWN_PROF_TOOL_META_BY_NAME[string.lower(rec.name)] = rec
    end
end

-- Verified Classic / WoW: Forever 1.60.1 Movement & Mount Speed Equippable Gear (category = "speed")
-- Strictly equippable gear/trinkets/weapons ONLY — never consumables like Swiftness Potion (2459)!
local KNOWN_SPEED_GEAR_BY_ID = {
    [2820]  = "Speed+",  -- Nifty Stopwatch (Trinket)
    [4984]  = "Speed+",  -- Skull of Impending Doom (Off-Hand)
    [7189]  = "Speed+",  -- Goblin Rocket Boots (Feet)
    [10724] = "Speed+",  -- Gnomish Rocket Boots (Feet)
    [7391]  = "Speed+",  -- Swift Boots (Feet)
    [13505] = "Speed+",  -- Runeblade of Baron Rivendare (2H Sword)
    [11122] = "Ride+",   -- Carrot on a Stick (Trinket)
}

-- FU-129: Verified Aquatic Utility Equippable Gear (category = "aquatic": WWalk / Breath / Swim+)
local KNOWN_AQUATIC_GEAR_BY_ID = {
    [7052]  = "Swim+",   -- Azure Silk Belt (Waist: +15% Swim Speed)
    [9452]  = "Breath",  -- Hydrocane (Staff: Underwater Breathing)
    [10506] = "Breath",  -- Deepdive Helmet (Head: Underwater Breathing)
    [21526] = "Breath",  -- Band of Icy Depths (Finger: Underwater Breathing)
}

-- FU-129: Verified Situational Use/Equip Utility Gear & Reusable Gadgets (category = "use")
local KNOWN_SPECIAL_USE_BY_ID = {
    -- Teleport / Recall / Portal Gear
    [18986] = "Port",    -- Ultrasafe Transporter: Gadgetzan
    [18984] = "Port",    -- Dimensional Ripper - Everlook
    [17690] = "Port",    -- Frostwolf Insignia Rank 1
    [17905] = "Port",    -- Frostwolf Insignia Rank 2
    [17906] = "Port",    -- Frostwolf Insignia Rank 3
    [17907] = "Port",    -- Frostwolf Insignia Rank 4
    [17908] = "Port",    -- Frostwolf Insignia Rank 5
    [17909] = "Port",    -- Frostwolf Insignia Rank 6
    [17691] = "Port",    -- Stormpike Insignia Rank 1
    [17900] = "Port",    -- Stormpike Insignia Rank 2
    [17901] = "Port",    -- Stormpike Insignia Rank 3
    [17902] = "Port",    -- Stormpike Insignia Rank 4
    [17903] = "Port",    -- Stormpike Insignia Rank 5
    [17904] = "Port",    -- Stormpike Insignia Rank 6
    [22589] = "Port",    -- Atiesh, Greatstaff of the Guardian (Mage)
    [22630] = "Port",    -- Atiesh, Greatstaff of the Guardian (Warlock)
    [22631] = "Port",    -- Atiesh, Greatstaff of the Guardian (Priest)
    [22632] = "Port",    -- Atiesh, Greatstaff of the Guardian (Druid)
    -- Slow Fall / Parachute Gear
    [10518] = "Fall",    -- Parachute Cloak
    -- Stealth / Detection / Cloaking Gear
    [10501] = "Stealth", -- Catseye Ultra Goggles
    [10499] = "Stealth", -- Bright-Eye Goggles
    [8197]  = "Stealth", -- Nightscape Boots
    [4397]  = "Stealth", -- Gnomish Cloaking Device
    -- Engineering & Situational Utility Gadgets
    [7148]  = "Gadget",  -- Goblin Jumper Cables
    [18587] = "Gadget",  -- Goblin Jumper Cables XL
    [18634] = "Gadget",  -- Gyrofreeze Ice Reflector
    [18638] = "Gadget",  -- Hyper-Radiant Flame Reflector
    [18639] = "Gadget",  -- Ultra-Flash Shadow Reflector
    [10726] = "Gadget",  -- Gnomish Mind Control Cap
    [10720] = "Gadget",  -- Gnomish Net-o-Matic Projector
    [1973]  = "Gadget",  -- Orb of Deception
    [5462]  = "Gadget",  -- Dartol's Rod of Transformation
    -- PvP Insignias of the Horde & Alliance (CC Break Trinkets)
    [18834] = "Gadget", [18845] = "Gadget", [18846] = "Gadget", [18849] = "Gadget",
    [18850] = "Gadget", [18851] = "Gadget", [18852] = "Gadget", [18853] = "Gadget",
    [18854] = "Gadget", [18856] = "Gadget", [18857] = "Gadget", [18858] = "Gadget",
    [18859] = "Gadget", [18862] = "Gadget", [18863] = "Gadget", [18864] = "Gadget",
}

-- FU-129: All 21 Verified WoW: Forever 1.60.1 Darkmoon Faire Reputation Turn-In Items (category = "darkmoon")
-- Cross-verified against official Wowhead Forever Darkmoon Faire Guide (#35333) & Forever XML database!
local DARKMOON_REP_TURNINS_BY_ID = {
    -- Monster / Beast Drops (Yebb Neblegear)
    [5134]  = { batch = 5,  rep = 50,  tickets = 1,  npc = "Yebb Neblegear", group = "Beast Drop" },     -- Small Furry Paw
    [11407] = { batch = 5,  rep = 100, tickets = 4,  npc = "Yebb Neblegear", group = "Beast Drop" },     -- Torn Bear Pelt
    [4582]  = { batch = 5,  rep = 150, tickets = 8,  npc = "Yebb Neblegear", group = "Beast Drop" },     -- Soft Bushy Tail
    [5117]  = { batch = 5,  rep = 200, tickets = 12, npc = "Yebb Neblegear", group = "Beast Drop" },     -- Vibrant Plume
    [11404] = { batch = 5,  rep = 250, tickets = 20, npc = "Yebb Neblegear", group = "Beast Drop" },     -- Evil Bat Eye
    [19933] = { batch = 10, rep = 250, tickets = 20, npc = "Yebb Neblegear", group = "Beast Drop" },     -- Glowing Scorpid Blood
    -- Blacksmithing Turn-Ins (Kerri Hicks)
    [3240]  = { batch = 10, rep = 50,  tickets = 1,  npc = "Kerri Hicks",    group = "Blacksmithing" },  -- Coarse Weightstone
    [3486]  = { batch = 7,  rep = 100, tickets = 4,  npc = "Kerri Hicks",    group = "Blacksmithing" },  -- Heavy Grinding Stone
    [3835]  = { batch = 3,  rep = 150, tickets = 8,  npc = "Kerri Hicks",    group = "Blacksmithing" },  -- Green Iron Bracers
    [7945]  = { batch = 1,  rep = 200, tickets = 12, npc = "Kerri Hicks",    group = "Blacksmithing" },  -- Big Black Mace
    [12644] = { batch = 8,  rep = 250, tickets = 20, npc = "Kerri Hicks",    group = "Blacksmithing" },  -- Dense Grinding Stone
    -- Engineering Turn-Ins (Rinling)
    [4363]  = { batch = 5,  rep = 50,  tickets = 1,  npc = "Rinling",        group = "Engineering" },    -- Copper Modulator
    [4375]  = { batch = 7,  rep = 100, tickets = 4,  npc = "Rinling",        group = "Engineering" },    -- Whirring Bronze Gizmo
    [9313]  = { batch = 36, rep = 150, tickets = 8,  npc = "Rinling",        group = "Engineering" },    -- Green Firework
    [11590] = { batch = 6,  rep = 200, tickets = 12, npc = "Rinling",        group = "Engineering" },    -- Mechanical Repair Kit
    [15994] = { batch = 6,  rep = 250, tickets = 20, npc = "Rinling",        group = "Engineering" },    -- Thorium Widget
    -- Leatherworking Turn-Ins (Chronos)
    [2309]  = { batch = 3,  rep = 50,  tickets = 1,  npc = "Chronos",        group = "Leatherworking" }, -- Embossed Leather Boots
    [2314]  = { batch = 3,  rep = 100, tickets = 4,  npc = "Chronos",        group = "Leatherworking" }, -- Toughened Leather Armor
    [5739]  = { batch = 3,  rep = 150, tickets = 8,  npc = "Chronos",        group = "Leatherworking" }, -- Barbaric Harness
    [8185]  = { batch = 1,  rep = 200, tickets = 12, npc = "Chronos",        group = "Leatherworking" }, -- Turtle Scale Leggings
    [15564] = { batch = 8,  rep = 250, tickets = 20, npc = "Chronos",        group = "Leatherworking" }, -- Rugged Armor Kit
}

local DARKMOON_CARDS_BY_ID = {
    -- Beasts (Ace..Eight)
    [19227] = "Beasts", [19230] = "Beasts", [19231] = "Beasts", [19232] = "Beasts",
    [19233] = "Beasts", [19234] = "Beasts", [19235] = "Beasts", [19236] = "Beasts",
    -- Warlords (Ace..Eight)
    [19258] = "Warlords", [19259] = "Warlords", [19260] = "Warlords", [19261] = "Warlords",
    [19262] = "Warlords", [19263] = "Warlords", [19264] = "Warlords", [19265] = "Warlords",
    -- Elementals (Ace..Eight)
    [19268] = "Elementals", [19269] = "Elementals", [19270] = "Elementals", [19271] = "Elementals",
    [19272] = "Elementals", [19273] = "Elementals", [19274] = "Elementals", [19275] = "Elementals",
    -- Portals (Ace..Eight)
    [19276] = "Portals", [19278] = "Portals", [19279] = "Portals", [19280] = "Portals",
    [19281] = "Portals", [19282] = "Portals", [19283] = "Portals", [19284] = "Portals",
}

local DARKMOON_DECKS_BY_ID = {
    [19228] = "Beasts Deck (Darkmoon Card: Blue Dragon)",
    [19257] = "Warlords Deck (Darkmoon Card: Heroism)",
    [19267] = "Elementals Deck (Darkmoon Card: Maelstrom)",
    [19277] = "Portals Deck (Darkmoon Card: Twisting Nether)",
}

local DARKMOON_OTHER_BY_ID = {
    [19182] = "DMF TIX", -- Darkmoon Faire Prize Ticket
    [19287] = "DMF",     -- Darkmoon Card: Heroism (Epic Trinket)
    [19288] = "DMF",     -- Darkmoon Card: Blue Dragon (Epic Trinket)
    [19289] = "DMF",     -- Darkmoon Card: Maelstrom (Epic Trinket)
    [19290] = "DMF",     -- Darkmoon Card: Twisting Nether (Epic Trinket)
    [19291] = "DMF",     -- Darkmoon Storage Box
    [19295] = "DMF",     -- Darkmoon Flower
    [19296] = "DMF",     -- Greater Darkmoon Prize
    [19297] = "DMF",     -- Lesser Darkmoon Prize
    [19298] = "DMF",     -- Minor Darkmoon Prize
    [19302] = "DMF",     -- Darkmoon Ring
    [19303] = "DMF",     -- Darkmoon Necklace
    [19422] = "DMF",     -- Darkmoon Faire Fortune
    [19423] = "DMF",     -- Sayge's Fortune #23
    [19424] = "DMF",     -- Sayge's Fortune #24
    [19426] = "DMF",     -- Orb of the Darkmoon
    [19443] = "DMF",     -- Sayge's Fortune #25
    [19450] = "DMF",     -- Sayge's Fortune #29
    [19451] = "DMF",     -- Sayge's Fortune #26
    [19452] = "DMF",     -- Sayge's Fortune #27
    [19462] = "DMF",     -- Sayge's Fortune
    [19491] = "DMF",     -- Amulet of the Darkmoon
}

-- ============================================================
-- FU-130: VERIFIED CLASSIC + WOW: FOREVER 1.60.1 REPUTATION TURN-IN CATALOG
-- Cross-verified against QuestieDB_Forever.toc CBOR, WaylaidHelper & Wowhead Forever XML!
-- Everyday crafting materials (Runecloth, Wool/Silk/Mageweave/Linen Cloth, Heavy/Rugged Leather,
-- Iron/Mithril/Thorium/Arcanite Bars, Dark Iron Ore, Kingsblood, Coal, Shards/Crystals) are
-- STRICTLY EXCLUDED so normal trade goods are never spam-tagged!
-- ============================================================

local REP_EXCLUDED_EVERYDAY_MAT_IDS = {
    -- Everyday Cloths, Bolts, Threads & Dyes
    [2589] = true, [2592] = true, [4306] = true, [4338] = true, [14047] = true,
    [2996] = true, [2997] = true, [4305] = true, [4339] = true, [14048] = true,
    [14256] = true, [14342] = true, [14341] = true, [2604] = true, [14227] = true,
    -- Everyday Leathers, Cured Hides & Raid Crafting Cores (Fiery/Lava Core, Core Leather, Blood of the Mountain)
    [2318] = true, [2319] = true, [4234] = true, [4304] = true, [8170] = true,
    [4232] = true, [4235] = true, [8169] = true, [15407] = true, [12810] = true,
    [17010] = true, [17011] = true, [17012] = true, [11382] = true,
    -- Everyday Ores, Bars, Flux, Coal, Herbs, Vials & Enchanting Shards/Crystals
    [2770] = true, [2771] = true, [2772] = true, [2775] = true, [2776] = true,
    [3858] = true, [7911] = true, [10620] = true, [11370] = true, [18562] = true,
    [2840] = true, [3576] = true, [2841] = true, [2842] = true, [3575] = true,
    [3859] = true, [3577] = true, [3860] = true, [6037] = true, [12359] = true,
    [11371] = true, [12360] = true, [12655] = true, [17771] = true, [251290] = true,
    [3857] = true, [3466] = true, [2880] = true, [3356] = true, [3371] = true,
    [14344] = true, [11178] = true, [20725] = true, [12363] = true, [12364] = true,
}

local REP_EXCLUDED_EVERYDAY_MAT_NAMES = {
    ["linen cloth"] = true, ["wool cloth"] = true, ["silk cloth"] = true,
    ["mageweave cloth"] = true, ["runecloth"] = true, ["bolt of runecloth"] = true,
    ["mooncloth"] = true, ["rune thread"] = true, ["red dye"] = true,
    ["light leather"] = true, ["medium leather"] = true, ["heavy leather"] = true,
    ["thick leather"] = true, ["rugged leather"] = true, ["cured rugged hide"] = true,
    ["enchanted leather"] = true, ["iron bar"] = true, ["mithril bar"] = true,
    ["thorium bar"] = true, ["enchanted thorium bar"] = true, ["arcanite bar"] = true,
    ["dark iron ore"] = true, ["elementium ore"] = true, ["coal"] = true,
    ["strong flux"] = true, ["kingsblood"] = true, ["empty vial"] = true,
    ["fiery core"] = true, ["lava core"] = true, ["core leather"] = true, ["blood of the mountain"] = true,
    ["large brilliant shard"] = true, ["large radiant shard"] = true,
    ["nexus crystal"] = true, ["arcane crystal"] = true, ["huge emerald"] = true,
    ["ironweb spider silk"] = true,
}

local REP_TURNINS_BY_ID = {
    -- 1. Barkskin Burrow (2747 — WoW: Forever 1.60.1 Mount Hyjal)
    [263439] = {
        name = "Deadwood Tribal Beads", tag = "HYJ REP",
        detail = "Barkskin Burrow Rep Turn-In: 8x -> +150 Rep (Brerufa, Mount Hyjal 20.6, 71.7; also Quartermaster currency)",
    },

    -- 2. Timbermaw Hold (576 — Classic + WoW: Forever 1.60.1 Azshara Extensions)
    [235256] = {
        name = "Severed Legashi Horn", tag = "TMH REP",
        detail = "Timbermaw Hold Rep Turn-In: 5x -> +100 Rep (Ekkal, Azshara 42.0, 38.9)",
    },
    [273050] = {
        name = "Blackmaw Pouch", tag = "TMH REP",
        detail = "Timbermaw Hold Rep Turn-In: 5x -> +100 Rep (+150 first turn-in • Ekkal, Azshara 42.0, 38.9)",
    },
    [21377] = {
        name = "Deadwood Headdress Feather", tag = "TMH REP",
        detail = "Timbermaw Hold Rep Turn-In: 5x -> +50 Rep (Grazle 50.9, 85.0 / Nafien 64.8, 8.1, Felwood)",
    },
    [21383] = {
        name = "Winterfall Spirit Beads", tag = "TMH REP",
        detail = "Timbermaw Hold Rep Turn-In: 5x -> +50 Rep (Salfa, Winterspring 27.7, 34.5)",
    },
    [20741] = {
        name = "Deadwood Ritual Totem", tag = "TMH REP",
        detail = "Timbermaw Hold Rep Quest Starter: 1x -> +150 Rep at Neutral+ (Kernda, Timbermaw Hold 65.5, 3.5)",
    },
    [20742] = {
        name = "Winterfall Ritual Totem", tag = "TMH REP",
        detail = "Timbermaw Hold Rep Quest Starter: 1x -> +150 Rep at Neutral+ (Kernda, Timbermaw Hold 65.5, 3.5)",
    },

    -- 3. Nightclaw Druids (2758 — WoW: Forever 1.60.1 Zephras Isle)
    [258771] = {
        name = "Al'Aketh Cultist's Ear", tag = "NC REP",
        detail = "Nightclaw Druids Rep Turn-In: 5x -> +200 Rep (+1000 first turn-in • Vayn Moongaze, Zephras Isle 63.8, 36.0)",
    },

    -- 4. Kirin Tor (2740 [A]) & The Earthen Ring (2787 [H] — WoW: Forever 1.60.1)
    [274964] = {
        name = "Mote of Unstable Magic", tag = "KT/ER", tagA = "KT REP", tagH = "ER REP",
        detail = "Kirin Tor [A] / Earthen Ring [H] Rep Turn-In: 10x -> +150 Rep (+500 first • Celindra, Dalaran / Nuara Tremorhoof, Mulgore)",
        detailA = "Kirin Tor Rep Turn-In: 10x -> +150 Rep (+500 first, to Honored • Archmage Celindra, Dalaran 14.2, 60.1)",
        detailH = "The Earthen Ring Rep Turn-In: 10x -> +150 Rep (+500 first, to Honored • Nuara Tremorhoof, Mulgore 33.5, 22.6)",
    },

    -- 5. Gelkis (92) & Magram (93) Clan Centaur (Desolace, WoW: Forever 1.60.1)
    [254432] = {
        name = "Carved Centaur Totem", tag = "CENT REP",
        detail = "Gelkis / Magram Centaur Rep Turn-In: 5x -> +750 Rep (Molkar 35.7, 92.2 / Gorhak 66.3, 79.4, Desolace; also currency)",
    },
    [257685] = {
        name = "Totem Tote", tag = "CENT REP",
        detail = "Gelkis / Magram Centaur Rep Turn-In: 1x -> +3000 Rep (Molkar 35.7, 92.2 / Gorhak 66.3, 79.4, Desolace)",
    },

    -- 6. The Watchers (2819 — Barrow Deeps Raid, Winterspring, WoW: Forever 1.60.1)
    [275985] = {
        name = "Unsullied Owl Statuette", tag = "WTCH REP",
        detail = "The Watchers Rep Turn-In: 1x -> +1500 Rep (Thera Duskwhisper, Winterspring 53.0, 40.4)",
    },

    -- 7. Ravasaur Trainers (630 [H], Forever 1.60.1) & Wintersaber Trainers (589 [A])
    [264360] = {
        name = "Diemetradon Meat", tag = "RAV REP",
        detail = "Ravasaur Trainers Rep Turn-In: 5x Diemetradon + 5x Pterrordax Meat -> +50 Rep (Mor'vek, Un'Goro 71.6, 73.9)",
    },
    [264361] = {
        name = "Pterrordax Meat", tag = "RAV REP",
        detail = "Ravasaur Trainers Rep Turn-In: 5x Diemetradon + 5x Pterrordax Meat -> +50 Rep (Mor'vek, Un'Goro 71.6, 73.9)",
    },
    [12622] = {
        name = "Shardtooth Meat", tag = "WS REP",
        detail = "Wintersaber Trainers Rep Turn-In: 5x Shardtooth + 5x Chillwind Meat -> +50 Rep (Rivern Frostwind, Winterspring 49.8, 9.9)",
    },
    [12623] = {
        name = "Chillwind Meat", tag = "WS REP",
        detail = "Wintersaber Trainers Rep Turn-In: 5x Shardtooth + 5x Chillwind Meat -> +50 Rep (Rivern Frostwind, Winterspring 49.8, 9.9)",
    },

    -- 8. Azeroth Commerce Authority (2586 [A]) & Durotar Supply and Logistics (2587 [H] — Forever 1.60.1)
    --    (Note: Empty/Sealed Waylaid Crates pay Merchant's Favor currency 3402 only, so only actual Rep items are tagged!)
    [280179] = {
        name = "Shipping Label", tag = "ACA REP",
        detail = "Azeroth Commerce Authority Rep Quest Starter: 1x -> +2000 Rep (Marcy Baker, Redridge 9.7, 70.9)",
    },
    [280180] = {
        name = "Shipping Label", tag = "DSL REP",
        detail = "Durotar Supply & Logistics Rep Quest Starter: 1x -> +2000 Rep (Dokimi, The Barrens 50.1, 29.4)",
    },
    [262902] = {
        name = "Forged Delivery Receipt", tag = "ACA/DSL", tagA = "ACA REP", tagH = "DSL REP",
        detail = "ACA [A] / Durotar Supply & Logistics [H] Rep Item: Use on empty Waylaid Crate -> Notarized Container (+50 Rep)",
        detailA = "Azeroth Commerce Authority Rep Item: Use on empty Waylaid Crate -> Notarized Container (+50 Rep, Marcy Baker, Redridge)",
        detailH = "Durotar Supply & Logistics Rep Item: Use on empty Waylaid Crate -> Notarized Container (+50 Rep, Dokimi, The Barrens)",
    },
    [262917] = {
        name = "Notarized Shipping Container", tag = "ACA/DSL", tagA = "ACA REP", tagH = "DSL REP",
        detail = "ACA [A] / Durotar Supply & Logistics [H] Rep Turn-In: 1x -> +50 Rep (Marcy Baker, Redridge / Dokimi, The Barrens)",
        detailA = "Azeroth Commerce Authority Rep Turn-In: 1x -> +50 Rep (Marcy Baker, Redridge 9.7, 70.9)",
        detailH = "Durotar Supply & Logistics Rep Turn-In: 1x -> +50 Rep (Dokimi, The Barrens 50.1, 29.4)",
    },
    [248206] = {
        name = "Sealed Craftsman's Writ", tag = "WRIT REP",
        detail = "ACA [A] / Durotar Supply & Logistics [H] Sealed Craftsman's Writ (+175/+225/+300 Rep on delivery)",
    },
    [262887] = {
        name = "Sealed Apprentice's Writ", tag = "WRIT REP",
        detail = "ACA [A] / Durotar Supply & Logistics [H] Sealed Apprentice's Writ (+175 Rep Writ)",
    },
    [262888] = {
        name = "Sealed Journeyman's Writ", tag = "WRIT REP",
        detail = "ACA [A] / Durotar Supply & Logistics [H] Sealed Journeyman's Writ (+175 Rep Writ)",
    },
    [262889] = {
        name = "Sealed Expert's Writ", tag = "WRIT REP",
        detail = "ACA [A] / Durotar Supply & Logistics [H] Sealed Expert's Writ (+225 Rep Writ)",
    },
    [262890] = {
        name = "Sealed Artisan's Writ", tag = "WRIT REP",
        detail = "ACA [A] / Durotar Supply & Logistics [H] Sealed Artisan's Writ (+300 Rep Writ)",
    },

    -- 9. Argent Dawn (529)
    [12840]  = { name = "Minion's Scourgestone",     tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 20x -> +25 Rep + Valor Token (WPL / Light's Hope Chapel)" },
    [12841]  = { name = "Invader's Scourgestone",    tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 10x -> +25 Rep + Valor Token (WPL / Light's Hope Chapel)" },
    [12843]  = { name = "Corruptor's Scourgestone",  tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 1x -> +25 Rep + Valor Token (WPL / Light's Hope Chapel)" },
    [12844]  = { name = "Argent Dawn Valor Token",   tag = "AD REP", detail = "Argent Dawn Rep Token: Use for +25 Rep (or turn in for Craftsman's Writ)" },
    [13320]  = { name = "Arcane Quickener",          tag = "AD REP", detail = "Argent Dawn Cauldron Catalyst: 1x (+ Cauldron Drops) -> +25 Rep (WPL Cauldrons)" },
    [13354]  = { name = "Ectoplasmic Resonator",     tag = "AD REP", detail = "Argent Dawn Cauldron Rep Turn-In: 4x -> +25 Rep (Gahrron's Withering Cauldron, WPL)" },
    [13356]  = { name = "Somatic Intensifier",       tag = "AD REP", detail = "Argent Dawn Cauldron Rep Turn-In: 4x -> +25 Rep (Dalson's Tears / Writhing Haunt, WPL)" },
    [13357]  = { name = "Osseous Agitator",          tag = "AD REP", detail = "Argent Dawn Cauldron Rep Turn-In: 6x -> +25 Rep (Felstone Field Cauldron, WPL)" },
    [13920]  = { name = "Healthy Dragon Scale",      tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 1x -> +50 Rep (Betina Bigglezink, Light's Hope Chapel 81.5, 59.6)" },
    [22523]  = { name = "Insignia of the Dawn",      tag = "AD REP", detail = "Argent Dawn Rep Token: 6x+ -> +100 Rep (Miranda Breechlock, Light's Hope Chapel 81.5, 59.2)" },
    [22524]  = { name = "Insignia of the Crusade",   tag = "AD REP", detail = "Argent Dawn Rep Token: 6x+ -> +100 Rep (Miranda Breechlock, Light's Hope Chapel 81.5, 59.2)" },
    [22525]  = { name = "Crypt Fiend Parts",         tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 30x -> +10 Rep + Insignia of the Crusade (Huntsman Leopold, EPL)" },
    [22526]  = { name = "Bone Fragments",            tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 30x -> +10 Rep + Insignia of the Crusade (Rohan the Assassin, EPL)" },
    [22527]  = { name = "Core of Elements",          tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 30x -> +10 Rep + Insignia of the Dawn (Angela Dosantos, EPL)" },
    [22528]  = { name = "Dark Iron Scraps",          tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 30x -> +10 Rep + Insignia of the Dawn (Korfax, EPL)" },
    [22529]  = { name = "Savage Frond",              tag = "AD REP", detail = "Argent Dawn Rep Turn-In: 30x -> +10 Rep + Insignia of the Dawn (Rayne, EPL)" },
    [22568]  = { name = "Sealed Craftsman's Writ",   tag = "AD REP", detail = "Argent Dawn Sealed Craftsman's Writ (+50 Rep + Insignia • Light's Hope Chapel, EPL)" },
    [22373]  = { name = "Wartorn Leather Scrap",     tag = "AD REP", detail = "Argent Dawn Tier 3 Turn-In (+200 Rep quests, Light's Hope Chapel)" },
    [22374]  = { name = "Wartorn Chain Scrap",       tag = "AD REP", detail = "Argent Dawn Tier 3 Turn-In (+200 Rep quests, Light's Hope Chapel)" },
    [22375]  = { name = "Wartorn Plate Scrap",       tag = "AD REP", detail = "Argent Dawn Tier 3 Turn-In (+200 Rep quests, Light's Hope Chapel)" },
    [22376]  = { name = "Wartorn Cloth Scrap",       tag = "AD REP", detail = "Argent Dawn Tier 3 Turn-In (+200 Rep quests, Light's Hope Chapel)" },

    -- 10. Cenarion Circle (609) & Brood of Nozdormu (910)
    [20404]  = { name = "Encrypted Twilight Text",    tag = "CC REP", detail = "Cenarion Circle Rep Turn-In: 10x -> +100 Rep (Bor Wildmane, Silithus 48.6, 37.8)" },
    [20513]  = { name = "Abyssal Crest",              tag = "CC REP", detail = "Cenarion Circle Rep Turn-In: 3x -> +50 Rep (Bor Wildmane, Silithus 48.6, 37.8)" },
    [20514]  = { name = "Abyssal Signet",             tag = "CC REP", detail = "Cenarion Circle Rep Turn-In: 3x -> +100 Rep (Bor Wildmane, Silithus 48.6, 37.8)" },
    [20515]  = { name = "Abyssal Scepter",            tag = "CC REP", detail = "Cenarion Circle Rep Turn-In: 3x -> +150 Rep (Bor Wildmane, Silithus 48.6, 37.8)" },
    [20800]  = { name = "Cenarion Logistics Badge",   tag = "CC REP", detail = "Cenarion Circle Rep Badge: 1x each Badge -> +200 Rep (Windcaller Kaldon / Vargus, Silithus)" },
    [20801]  = { name = "Cenarion Tactical Badge",    tag = "CC REP", detail = "Cenarion Circle Rep Badge: 1x each Badge -> +200 Rep (Windcaller Kaldon / Vargus, Silithus)" },
    [20802]  = { name = "Cenarion Combat Badge",      tag = "CC REP", detail = "Cenarion Circle Rep Badge: 1x each Badge -> +200 Rep (Windcaller Kaldon / Vargus, Silithus)" },
    [20803]  = { name = "Twilight Battle Orders",     tag = "CC REP", detail = "Cenarion Circle Field Duty Turn-In: +50 Rep (Commander Mar'alith, Silithus)" },
    [20810]  = { name = "Signed Field Duty Papers",   tag = "CC REP", detail = "Cenarion Circle Field Duty Turn-In: +25 Rep (Windcaller Kaldon, Silithus)" },
    [21508]  = { name = "Mark of Cenarius",           tag = "CC REP", detail = "Cenarion Circle Rep Turn-In: 1x -> +50 Rep (Vargus, Silithus 51.2, 38.8)" },
    [21515]  = { name = "Mark of Remulos",            tag = "CC REP", detail = "Cenarion Circle Rep Turn-In: 1x -> +50 Rep (Vargus, Silithus 51.2, 38.8)" },
    [20866]  = { name = "Azure Idol",                 tag = "CC REP", detail = "Cenarion Circle AQ20 Set & Rep Turn-In: 2x -> +100 Rep (Ruins of Ahn'Qiraj)" },
    [20867]  = { name = "Onyx Idol",                  tag = "CC REP", detail = "Cenarion Circle AQ20 Set & Rep Turn-In: 2x -> +100 Rep (Ruins of Ahn'Qiraj)" },
    [20868]  = { name = "Lambent Idol",               tag = "CC REP", detail = "Cenarion Circle AQ20 Set & Rep Turn-In: 2x -> +100 Rep (Ruins of Ahn'Qiraj)" },
    [20869]  = { name = "Amber Idol",                 tag = "CC REP", detail = "Cenarion Circle AQ20 Set & Rep Turn-In: 2x -> +100 Rep (Ruins of Ahn'Qiraj)" },
    [20870]  = { name = "Jasper Idol",                tag = "CC REP", detail = "Cenarion Circle AQ20 Set & Rep Turn-In: 2x -> +100 Rep (Ruins of Ahn'Qiraj)" },
    [20871]  = { name = "Obsidian Idol",              tag = "CC REP", detail = "Cenarion Circle AQ20 Set & Rep Turn-In: 2x -> +100 Rep (Ruins of Ahn'Qiraj)" },
    [20872]  = { name = "Vermillion Idol",            tag = "CC REP", detail = "Cenarion Circle AQ20 Set & Rep Turn-In: 2x -> +100 Rep (Ruins of Ahn'Qiraj)" },
    [20873]  = { name = "Alabaster Idol",             tag = "CC REP", detail = "Cenarion Circle AQ20 Set & Rep Turn-In: 2x -> +100 Rep (Ruins of Ahn'Qiraj)" },
    [20384]  = { name = "Silithid Carapace Fragment", tag = "AQ REP", detail = "Brood of Nozdormu Rep Turn-In: 200x -> +200 Rep (Baristolth, Silithus 49.6, 36.6)" },
    [21229]  = { name = "Qiraji Lord's Insignia",     tag = "AQ REP", detail = "Brood of Nozdormu (+500 Rep) & Cenarion Circle (+100 Rep) Turn-In (Kandrostrasz, AQ40)" },
    [21230]  = { name = "Ancient Qiraji Artifact",    tag = "AQ REP", detail = "Brood of Nozdormu Rep Turn-In: 1x -> +1000 Rep (Andorgos, AQ40)" },
    [20858]  = { name = "Stone Scarab",               tag = "AQ REP", detail = "Ahn'Qiraj Scarab Rep & Set Turn-In: 5x -> +200 Brood / +100 Cenarion Rep (AQ20/40)" },
    [20859]  = { name = "Gold Scarab",                tag = "AQ REP", detail = "Ahn'Qiraj Scarab Rep & Set Turn-In: 5x -> +200 Brood / +100 Cenarion Rep (AQ20/40)" },
    [20860]  = { name = "Silver Scarab",              tag = "AQ REP", detail = "Ahn'Qiraj Scarab Rep & Set Turn-In: 5x -> +200 Brood / +100 Cenarion Rep (AQ20/40)" },
    [20861]  = { name = "Bronze Scarab",              tag = "AQ REP", detail = "Ahn'Qiraj Scarab Rep & Set Turn-In: 5x -> +200 Brood / +100 Cenarion Rep (AQ20/40)" },
    [20862]  = { name = "Crystal Scarab",             tag = "AQ REP", detail = "Ahn'Qiraj Scarab Rep & Set Turn-In: 5x -> +200 Brood / +100 Cenarion Rep (AQ20/40)" },
    [20863]  = { name = "Clay Scarab",                tag = "AQ REP", detail = "Ahn'Qiraj Scarab Rep & Set Turn-In: 5x -> +200 Brood / +100 Cenarion Rep (AQ20/40)" },
    [20864]  = { name = "Bone Scarab",                tag = "AQ REP", detail = "Ahn'Qiraj Scarab Rep & Set Turn-In: 5x -> +200 Brood / +100 Cenarion Rep (AQ20/40)" },
    [20865]  = { name = "Ivory Scarab",               tag = "AQ REP", detail = "Ahn'Qiraj Scarab Rep & Set Turn-In: 5x -> +200 Brood / +100 Cenarion Rep (AQ20/40)" },
    [20874]  = { name = "Idol of the Sun",            tag = "AQ REP", detail = "Brood of Nozdormu AQ40 Set & Rep Turn-In: 2x -> +200 Rep (Temple of Ahn'Qiraj)" },
    [20875]  = { name = "Idol of Night",              tag = "AQ REP", detail = "Brood of Nozdormu AQ40 Set & Rep Turn-In: 2x -> +200 Rep (Temple of Ahn'Qiraj)" },
    [20876]  = { name = "Idol of Death",              tag = "AQ REP", detail = "Brood of Nozdormu AQ40 Set & Rep Turn-In: 2x -> +200 Rep (Temple of Ahn'Qiraj)" },
    [20877]  = { name = "Idol of the Sage",           tag = "AQ REP", detail = "Brood of Nozdormu AQ40 Set & Rep Turn-In: 2x -> +200 Rep (Temple of Ahn'Qiraj)" },
    [20878]  = { name = "Idol of Rebirth",            tag = "AQ REP", detail = "Brood of Nozdormu AQ40 Set & Rep Turn-In: 2x -> +200 Rep (Temple of Ahn'Qiraj)" },
    [20879]  = { name = "Idol of Life",               tag = "AQ REP", detail = "Brood of Nozdormu AQ40 Set & Rep Turn-In: 2x -> +200 Rep (Temple of Ahn'Qiraj)" },
    [20881]  = { name = "Idol of Strife",             tag = "AQ REP", detail = "Brood of Nozdormu AQ40 Set & Rep Turn-In: 2x -> +200 Rep (Temple of Ahn'Qiraj)" },
    [20882]  = { name = "Idol of War",                tag = "AQ REP", detail = "Brood of Nozdormu AQ40 Set & Rep Turn-In: 2x -> +200 Rep (Temple of Ahn'Qiraj)" },

    -- 11. Zandalar Tribe (270)
    [19698]  = { name = "Zulian Coin",        tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Zulian/Razzashi/Hakkari Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19699]  = { name = "Razzashi Coin",      tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Zulian/Razzashi/Hakkari Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19700]  = { name = "Hakkari Coin",       tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Zulian/Razzashi/Hakkari Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19701]  = { name = "Gurubashi Coin",     tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Gurubashi/Vilebranch/Witherbark Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19702]  = { name = "Vilebranch Coin",    tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Gurubashi/Vilebranch/Witherbark Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19703]  = { name = "Witherbark Coin",    tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Gurubashi/Vilebranch/Witherbark Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19704]  = { name = "Sandfury Coin",      tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Sandfury/Skullsplitter/Bloodscalp Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19705]  = { name = "Skullsplitter Coin", tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Sandfury/Skullsplitter/Bloodscalp Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19706]  = { name = "Bloodscalp Coin",    tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Sandfury/Skullsplitter/Bloodscalp Coin Trio -> +25 Rep + Honor Token (Vinchaxa, Yojamba Isle)" },
    [19707]  = { name = "Red Hakkari Bijou",    tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19708]  = { name = "Blue Hakkari Bijou",   tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19709]  = { name = "Yellow Hakkari Bijou", tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19710]  = { name = "Orange Hakkari Bijou", tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19711]  = { name = "Green Hakkari Bijou",  tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19712]  = { name = "Purple Hakkari Bijou", tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19713]  = { name = "Bronze Hakkari Bijou", tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19714]  = { name = "Silver Hakkari Bijou", tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19715]  = { name = "Gold Hakkari Bijou",   tag = "ZG REP", detail = "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)" },
    [19858]  = { name = "Zandalar Honor Token", tag = "ZG REP", detail = "Zandalar Tribe Rep Token: Use for +50 Zandalar Tribe Rep" },
    [22637]  = { name = "Primal Hakkari Idol",  tag = "ZG REP", detail = "Zandalar Tribe Enchant & +100 Rep Turn-In (Zanza the Restless, Zul'Gurub)" },

    -- 12. Thorium Brotherhood (59 — Strictly dedicated rep drops only; everyday trade mats & MC cores excluded!)
    [18945]  = { name = "Dark Iron Residue", tag = "TB REP", detail = "Thorium Brotherhood Rep Turn-In: 4x -> +25 Rep (Master Smith Burninate, Searing Gorge 38.8, 28.5)" },
    [18944]  = { name = "Incendosaur Scale", tag = "TB REP", detail = "Thorium Brotherhood Rep Turn-In: 2x (+ Coal & Mat) -> +25 Rep (Master Smith Burninate, Searing Gorge)" },

    -- 13. Ravenholdt (349) & Shen'dralar (809 — Classic + Forever 1.60.1 Libram of Binding)
    [16885]  = { name = "Heavy Junkbox",        tag = "RAV REP", detail = "Ravenholdt Rep Turn-In: 5x -> +75 Rep (Fahrad, Ravenholdt Manor 84.6, 80.3)" },
    [17124]  = { name = "Syndicate Emblem",     tag = "RAV REP", detail = "Ravenholdt Rep Turn-In: 1x -> +250 Rep up to Friendly (Ravenholdt Guard, Hillsbrad 85.2, 79.4)" },
    [18332]  = { name = "Libram of Rapidity",   tag = "SD REP",  detail = "Shen'dralar Rep Turn-In: 1x -> +200 Rep + Arcanum of Rapidity (Lorekeeper Lydros, Dire Maul)" },
    [18333]  = { name = "Libram of Focus",      tag = "SD REP",  detail = "Shen'dralar Rep Turn-In: 1x -> +200 Rep + Arcanum of Focus (Lorekeeper Lydros, Dire Maul)" },
    [18334]  = { name = "Libram of Protection", tag = "SD REP",  detail = "Shen'dralar Rep Turn-In: 1x -> +200 Rep + Arcanum of Protection (Lorekeeper Lydros, Dire Maul)" },
    [282712] = { name = "Libram of Binding",    tag = "SD REP",  detail = "Shen'dralar Rep Turn-In: 1x -> +200 Rep + Arcanum of Binding (Lorekeeper Lydros, Dire Maul)" },

    -- 14. Capital Cities, Steamwheedle Cartel / Powderfuse & Wildhammer Clan
    [11040]  = {
        name = "Morrowgrain", tag = "CITY REP",
        detail = "Darnassus [A] / Thunder Bluff [H] Rep Turn-In: 10x -> +50 Rep (Mathrengyl Bearwalker / Bashana Runetotem)",
        detailA = "Darnassus Rep Turn-In: 10x -> +50 Rep (Mathrengyl Bearwalker, Darnassus 35.2, 8.0)",
        detailH = "Thunder Bluff Rep Turn-In: 10x -> +50 Rep (Bashana Runetotem, Thunder Bluff 70.8, 33.8)",
    },
    [6995]   = { name = "Corrupted Kor Gem",            tag = "CITY REP", detail = "Undercity Rep Turn-In: 1x -> +75 Rep (Ulric Frostveil, Ashenvale)" },
    [21436]  = { name = "Alliance Commendation Signet", tag = "CITY REP", detail = "Alliance Capital Rep Turn-In: 10x -> +75 Rep (Alliance Commendation Officers)" },
    [21438]  = { name = "Horde Commendation Signet",    tag = "CITY REP", detail = "Horde Capital Rep Turn-In: 10x -> +75 Rep (Horde Commendation Officers)" },
    [18969]  = { name = "Pristine Yeti Hide",           tag = "CITY REP", detail = "Darnassus Rep Turn-In: 1x -> +100 Rep (Pratt McGrubben, Feralas 30.6, 42.7)" },
    [18972]  = { name = "Perfect Yeti Hide",            tag = "CITY REP", detail = "Thunder Bluff Rep Turn-In: 1x -> +100 Rep (Jangdor Swiftstrider, Feralas 74.4, 42.9)" },
    [8483]   = { name = "Wastewander Water Pouch",      tag = "SWC REP",  detail = "Gadgetzan / Steamwheedle & Powderfuse Rep Turn-In: 5x -> +10 Rep (Luglunket, Tanaris 52.5, 28.5)" },
    [18250]  = { name = "Gordok Shackle Key",           tag = "SWC REP",  detail = "Steamwheedle Cartel & Powderfuse Rep Turn-In: 1x -> +150 Rep (Knot Thimblejack, Dire Maul North)" },
    [18240]  = { name = "Ogre Tannin",                  tag = "SWC REP",  detail = "Steamwheedle Cartel & Powderfuse Rep Turn-In: 1x -> +50 Rep (Knot Thimblejack, Dire Maul North)" },
    [18956]  = { name = "Miniaturization Residue",      tag = "SWC REP",  detail = "Steamwheedle Cartel & Powderfuse Rep Turn-In: 10x -> +25 Rep (Zorbin Fandazzle, Feralas 44.8, 43.4)" },
    [18958]  = { name = "Water Elemental Core",         tag = "SWC REP",  detail = "Steamwheedle Cartel & Powderfuse Rep Turn-In: 6x -> +25 Rep (Zorbin Fandazzle, Feralas 44.8, 43.4)" },
    [9259]   = { name = "Troll Tribal Necklace",        tag = "WH REP",   detail = "Wildhammer Clan Rep Turn-In: 5x -> +25 Rep (Fraggar Thundermantle, Aerie Peak 14.8, 44.6)" },

    -- 15. PvP Battlegrounds (Frostwolf / Stormpike / Warsong / Silverwing / Arathor / Defilers / Darkspear Raiders / Theramore Exp.)
    [20558]  = {
        name = "Warsong Gulch Mark of Honor", tag = "BG REP",
        detail = "Warsong Outriders [H] / Silverwing Sentinels [A] Rep Turn-In: 3x -> +100 Rep (Capital Battlemasters)",
        detailA = "Silverwing Sentinels Rep Turn-In: 3x -> +100 Rep (Alliance Brigadier General)",
        detailH = "Warsong Outriders Rep Turn-In: 3x -> +100 Rep (Horde Warbringer)",
    },
    [20559]  = {
        name = "Arathi Basin Mark of Honor", tag = "BG REP",
        detail = "The Defilers [H] / League of Arathor [A] Rep Turn-In: 3x -> +100 Rep (Capital Battlemasters)",
        detailA = "The League of Arathor Rep Turn-In: 3x -> +100 Rep (Alliance Brigadier General)",
        detailH = "The Defilers Rep Turn-In: 3x -> +100 Rep (Horde Warbringer)",
    },
    [20560]  = {
        name = "Alterac Valley Mark of Honor", tag = "BG REP",
        detail = "Frostwolf Clan [H] / Stormpike Guard [A] Rep Turn-In: 3x -> +100 Rep (Capital Battlemasters)",
        detailA = "Stormpike Guard Rep Turn-In: 3x -> +100 Rep (Alliance Brigadier General)",
        detailH = "Frostwolf Clan Rep Turn-In: 3x -> +100 Rep (Horde Warbringer)",
    },
    [274895] = {
        name = "Darkspear Islands Mark of Honor", tag = "BG REP",
        detail = "Darkspear Raiders [H] / Theramore Exp. Force [A] Rep Turn-In: 3x -> +100 Rep (+150 first • Capital Battlemasters)",
        detailA = "Theramore Expeditionary Force Rep Turn-In: 3x -> +100 Rep (+150 first • Alliance Brigadier General)",
        detailH = "Darkspear Raiders Rep Turn-In: 3x -> +100 Rep (+150 first • Horde Warbringer)",
    },
    [19213]  = { name = "Silverwing Talisman of Merit",   tag = "BG REP", detail = "Silverwing Sentinels Rep Turn-In: 1x -> +75 Rep (Sentinel Farsong, Ashenvale)" },
    [19322]  = { name = "Warsong Mark of Honor",          tag = "BG REP", detail = "Warsong Outriders Rep Turn-In: 1x -> +75 Rep (Mor'shan Base Camp, The Barrens)" },
    [19725]  = { name = "Arathi Resource Crate",          tag = "BG REP", detail = "League of Arathor [A] / The Defilers [H] Rep Turn-In: 1x -> +75 Rep (Arathi Highlands)" },
    [17422]  = { name = "Armor Scraps",                   tag = "AV REP", detail = "Stormpike [A] / Frostwolf [H] Rep Turn-In: 20x -> +10 Rep (Murgot Deepforge / Smith Regzar, AV)" },
    [17423]  = { name = "Storm Crystal",                  tag = "AV REP", detail = "Stormpike Guard & Darnassus Rep Turn-In: 5x -> +5 Rep (Arch Druid Renferal, Alterac Valley)" },
    [17306]  = { name = "Stormpike Soldier's Blood",      tag = "AV REP", detail = "Frostwolf Clan & Orgrimmar Rep Turn-In: 5x -> +5 Rep (Primalist Thurloga, Alterac Valley)" },
    [17642]  = { name = "Alterac Ram Hide",               tag = "AV REP", detail = "Frostwolf Clan Rep Turn-In: 1x -> +2.5 Rep (Frostwolf Wolf Rider Commander, Alterac Valley)" },
    [17643]  = { name = "Frostwolf Hide",                 tag = "AV REP", detail = "Stormpike Guard Rep Turn-In: 1x -> +2.5 Rep (Stormpike Ram Rider Commander, Alterac Valley)" },
    [17502]  = { name = "Frostwolf Soldier's Medal",      tag = "AV REP", detail = "Stormpike Guard & Ironforge Rep Turn-In: 1x -> +10 Rep (Wing Commander Slidore, Alterac Valley)" },
    [17503]  = { name = "Frostwolf Lieutenant's Medal",   tag = "AV REP", detail = "Stormpike Guard & Ironforge Rep Turn-In: 1x -> +10 Rep (Wing Commander Vipore, Alterac Valley)" },
    [17504]  = { name = "Frostwolf Commander's Medal",    tag = "AV REP", detail = "Stormpike Guard & Ironforge Rep Turn-In: 1x -> +10 Rep (Wing Commander Ichman, Alterac Valley)" },
    [17326]  = { name = "Stormpike Soldier's Flesh",      tag = "AV REP", detail = "Frostwolf Clan & Orgrimmar Rep Turn-In: 1x -> +10 Rep (Wing Commander Guse, Alterac Valley)" },
    [17327]  = { name = "Stormpike Lieutenant's Flesh",   tag = "AV REP", detail = "Frostwolf Clan & Orgrimmar Rep Turn-In: 1x -> +10 Rep (Wing Commander Jeztor, Alterac Valley)" },
    [17328]  = { name = "Stormpike Commander's Flesh",    tag = "AV REP", detail = "Frostwolf Clan & Orgrimmar Rep Turn-In: 1x -> +10 Rep (Wing Commander Mulverick, Alterac Valley)" },
    [17522]  = { name = "Irondeep Supplies",              tag = "AV REP", detail = "Stormpike [A] / Frostwolf [H] Mine Supply Rep Turn-In: 10x -> +10 Rep (AV Quartermaster)" },
    [17542]  = { name = "Coldtooth Supplies",             tag = "AV REP", detail = "Stormpike [A] / Frostwolf [H] Mine Supply Rep Turn-In: 10x -> +10 Rep (AV Quartermaster)" },
    [17353]  = { name = "Stormpike Assault Orders",       tag = "AV REP", detail = "Stormpike Guard & Ironforge Rep Turn-In: 1x -> +10 Rep (Field Marshal Teravaine, AV)" },
    [17442]  = { name = "Frostwolf Assault Orders",       tag = "AV REP", detail = "Frostwolf Clan & Orgrimmar Rep Turn-In: 1x -> +10 Rep (Warmaster Garrick, AV)" },
    [18142]  = { name = "Severed Night Elf Head",         tag = "AV REP", detail = "Darkspear Trolls & Frostwolf Clan Rep Turn-In: 1x -> +10 Rep (Najak Hexxen, Alterac Valley)" },
    [18143]  = { name = "Tuft of Gnome Hair",             tag = "AV REP", detail = "Thunder Bluff & Frostwolf Clan Rep Turn-In: 1x -> +10 Rep (Ravak Grimtotem, Alterac Valley)" },
    [18144]  = { name = "Human Bone Chip",                tag = "AV REP", detail = "Undercity & Frostwolf Clan Rep Turn-In: 1x -> +10 Rep (Commander Louis Philips, Alterac Valley)" },
    [18145]  = { name = "Tauren Hoof",                    tag = "AV REP", detail = "Gnomeregan Exiles & Stormpike Guard Rep Turn-In: 1x -> +10 Rep (Dirk Swindle, Alterac Valley)" },
    [18146]  = { name = "Darkspear Troll Mojo",           tag = "AV REP", detail = "Darnassus & Stormpike Guard Rep Turn-In: 1x -> +10 Rep (Athramanis, Alterac Valley)" },
    [18147]  = { name = "Forsaken Heart",                 tag = "AV REP", detail = "Stormwind & Stormpike Guard Rep Turn-In: 1x -> +10 Rep (Commander Karl Philips, Alterac Valley)" },
    [18148]  = { name = "Skull of Korrak",                tag = "AV REP", detail = "Frostwolf / Stormpike Rep Turn-In: 1x -> +25 Rep (Alterac Valley)" },
    [18206]  = { name = "Dwarf Spine",                    tag = "AV REP", detail = "Orgrimmar Rep Turn-In: 1x -> +10 Rep (Frostwolf Keep, Alterac Valley)" },
    [18207]  = { name = "Orc Tooth",                      tag = "AV REP", detail = "Ironforge Rep Turn-In: 1x -> +10 Rep (Dun Baldar, Alterac Valley)" },
}

-- Programmatically populate all 150 contiguous unsealed Forever Craftsman's Writs (264011..264160, Q3 Rare, BoE),
-- Classic Argent Dawn Craftsman's Writs (22600..22626), and ZG Punctured Voodoo Dolls (19813..19821)
for _, wr in ipairs({
    { first = 264011, last = 264055, rank = "Journeyman", rep = 175 },
    { first = 264056, last = 264115, rank = "Expert",     rep = 225 },
    { first = 264116, last = 264160, rank = "Artisan",    rep = 300 },
}) do
    for wid = wr.first, wr.last do
        REP_TURNINS_BY_ID[wid] = {
            tag = "WRIT REP",
            detail = string.format("ACA [A] / Durotar Supply & Logistics [H] %s Craftsman's Writ: 1x -> +%d Rep (3 Writs complete Special Deliveries +4000 Rep)", wr.rank, wr.rep),
            detailA = string.format("Azeroth Commerce Authority %s Craftsman's Writ: 1x -> +%d Rep (3 Writs complete Special Deliveries +4000 Rep)", wr.rank, wr.rep),
            detailH = string.format("Durotar Supply & Logistics %s Craftsman's Writ: 1x -> +%d Rep (3 Writs complete Special Deliveries +4000 Rep)", wr.rank, wr.rep),
        }
    end
end
for wid = 22600, 22626 do
    REP_TURNINS_BY_ID[wid] = { tag = "AD REP", detail = "Argent Dawn Craftsman's Writ: 1x -> +50 Rep + Insignia (Packmaster Stonebruiser, Light's Hope Chapel)" }
end
for vid = 19813, 19821 do
    REP_TURNINS_BY_ID[vid] = { tag = "ZG REP", detail = "Zandalar Tribe Enchant & +100 Rep Turn-In (Zanza the Restless, Zul'Gurub)" }
end

-- Exact lowercased name fallback (auto-indexed from verified catalog so uncached client items resolve immediately!)
local REP_TURNINS_BY_NAME = {}
for _, rec in pairs(REP_TURNINS_BY_ID) do
    if type(rec) == "table" and type(rec.name) == "string" and rec.name ~= "" then
        local k = string.lower(rec.name)
        if not REP_TURNINS_BY_NAME[k] then
            REP_TURNINS_BY_NAME[k] = rec
        end
    end
end
REP_TURNINS_BY_NAME["shipping label"] = {
    tag = "ACA/DSL", tagA = "ACA REP", tagH = "DSL REP",
    detail = "ACA [A] / Durotar Supply & Logistics [H] Rep Quest Starter: 1x -> +2000 Rep (Marcy Baker / Dokimi)",
    detailA = REP_TURNINS_BY_ID[280179].detail,
    detailH = REP_TURNINS_BY_ID[280180].detail,
}
REP_TURNINS_BY_NAME["sealed craftsman's writ"] = {
    tag = "WRIT REP",
    detail = "Sealed Craftsman's Writ (ACA / Durotar Supply & Logistics or Argent Dawn Rep Turn-In)",
}
REP_TURNINS_BY_NAME["sealed apprentice writ"] = REP_TURNINS_BY_ID[262887]
REP_TURNINS_BY_NAME["sealed journeyman writ"] = REP_TURNINS_BY_ID[262888]
REP_TURNINS_BY_NAME["sealed expert writ"]     = REP_TURNINS_BY_ID[262889]
REP_TURNINS_BY_NAME["sealed artisan writ"]    = REP_TURNINS_BY_ID[262890]

-- Authentic WoW: Forever 1.60.1 12 Professions for Tooltip Bonus & BoP Recipe Scanning
local PROF_BONUS_PATTERNS = {
    { key = "herbalism",      tag = "Herb",   bopTag = "BoP-Herb", canonical = "Herbalism" },
    { key = "fishing",        tag = "Fish",   bopTag = "BoP-Fish", canonical = "Fishing" },
    { key = "mining",         tag = "Mine",   bopTag = "BoP-Mine", canonical = "Mining" },
    { key = "skinning",       tag = "Skin",   bopTag = "BoP-Skin", canonical = "Skinning" },
    { key = "blacksmithing",  tag = "BS",     bopTag = "BoP-BS",   canonical = "Blacksmithing" },
    { key = "alchemy",        tag = "Alch",   bopTag = "BoP-Alch", canonical = "Alchemy" },
    { key = "enchanting",     tag = "Ench",   bopTag = "BoP-Ench", canonical = "Enchanting" },
    { key = "engineering",    tag = "Eng",    bopTag = "BoP-Eng",  canonical = "Engineering" },
    { key = "tailoring",      tag = "Tailor", bopTag = "BoP-Tail", canonical = "Tailoring" },
    { key = "leatherworking", tag = "LW",     bopTag = "BoP-LW",   canonical = "Leatherworking" },
    { key = "cooking",        tag = "Cook",   bopTag = "BoP-Cook", canonical = "Cooking" },
    { key = "first aid",      tag = "FA",     bopTag = "BoP-FA",   canonical = "First Aid" },
}

local RECIPE_SUBCLASS_BOP_TAGS = {
    [1] = { tag = "BoP-LW",   prof = "Leatherworking" },
    [2] = { tag = "BoP-Tail", prof = "Tailoring" },
    [3] = { tag = "BoP-Eng",  prof = "Engineering" },
    [4] = { tag = "BoP-BS",   prof = "Blacksmithing" },
    [5] = { tag = "BoP-Cook", prof = "Cooking" },
    [6] = { tag = "BoP-Alch", prof = "Alchemy" },
    [7] = { tag = "BoP-FA",   prof = "First Aid" },
    [8] = { tag = "BoP-Ench", prof = "Enchanting" },
    [9] = { tag = "BoP-Fish", prof = "Fishing" },
}

SGG.PRESET_TAGS = {
    "Herb+5", "Fish+5", "Mine+5", "Skin+5", "Speed+",
    "WWalk", "Breath", "BoP Rec", "DMF REP", "TMH REP",
}

SGG.isMerchantOpen = false
SGG._deCastArmed = false
SGG.unlockedSellKeys = {}
SGG.unlockedDisenchantKeys = {}
SGG.unlockedDeleteKeys = {}
SGG.autoTagCache = {}
SGG.guardPool = {}
SGG.activeGuardsByBtn = {}
SGG.knownBuybackLinks = {}
SGG.lastCursorItem = nil
SGG.managerFrame = nil
SGG.tagDialog = nil
SGG._hooksInstalled = false
SGG._gbankFrameHooked = false
SGG._gbankUpdateMethodHooked = false
SGG._gbankGlobalUpdateHooked = false
SGG._setGuildBankTabHooked = false
SGG._refreshPending = false

local scanTip = nil
local function GetSpecialtyScanTooltip()
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "WOWEngineSpecialtyScanTooltip", nil, "GameTooltipTemplate")
        scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return scanTip
end

local function SafeIsForbiddenFrame(f)
    if type(f) ~= "table" then return true end
    if type(f.IsForbidden) == "function" then
        local ok, forb = pcall(f.IsForbidden, f)
        if ok and forb then return true end
    end
    return false
end

local function SafeIsShown(f)
    if SafeIsForbiddenFrame(f) then return false end
    if type(f.IsShown) == "function" then
        local ok, shown = pcall(f.IsShown, f)
        return ok and shown == true
    end
    return false
end

local function StripColorCodes(raw)
    if type(raw) ~= "string" then return "" end
    local s = string.gsub(raw, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    return s
end

local function LockSingleLineFS(fs)
    if not fs then return end
    if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
    if fs.SetNonSpaceWrap then pcall(fs.SetNonSpaceWrap, fs, false) end
    if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 1) end
end

local function FitSingleLineBtn(btn, label)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", 4, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
        fs:SetJustifyH("CENTER")
        LockSingleLineFS(fs)
    end
end

-- ============================================================
-- SAVEDVARIABLES, CATEGORY FILTER TOGGLES & ITEM SIGNATURE
-- ============================================================

local function SyncFilterAliases(db)
    -- Allow both specialtyProtect* and filter* keys to stay synchronized
    if db.specialtyProtectProfessions == nil then
        db.specialtyProtectProfessions = (db.filterProfessions ~= false)
    end
    db.filterProfessions = (db.specialtyProtectProfessions ~= false)

    if db.specialtyProtectSpeedBonuses == nil then
        db.specialtyProtectSpeedBonuses = (db.filterSpeed ~= false)
    end
    db.filterSpeed = (db.specialtyProtectSpeedBonuses ~= false)

    if db.specialtyProtectAquatic == nil then
        db.specialtyProtectAquatic = (db.filterAquatic ~= false)
    end
    db.filterAquatic = (db.specialtyProtectAquatic ~= false)

    if db.specialtyProtectSpecialUse == nil then
        db.specialtyProtectSpecialUse = (db.filterSpecialUse ~= false)
    end
    db.filterSpecialUse = (db.specialtyProtectSpecialUse ~= false)

    if db.specialtyProtectBoPRecipes == nil then
        db.specialtyProtectBoPRecipes = (db.filterBoPRecipes ~= false)
    end
    db.filterBoPRecipes = (db.specialtyProtectBoPRecipes ~= false)

    if db.specialtyProtectDarkmoon == nil then
        db.specialtyProtectDarkmoon = (db.filterDarkmoon ~= false)
    end
    db.filterDarkmoon = (db.specialtyProtectDarkmoon ~= false)

    if db.specialtyProtectRepTurnIns == nil then
        db.specialtyProtectRepTurnIns = (db.filterRepTurnIns ~= false)
    end
    db.filterRepTurnIns = (db.specialtyProtectRepTurnIns ~= false)
end

local function EnsureSpecialtyDB()
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if WOWEngineDB.specialtyItemGuardEnabled == nil then
        WOWEngineDB.specialtyItemGuardEnabled = true
    end
    SyncFilterAliases(WOWEngineDB)
    if type(WOWEngineDB.specialtyItemTags) ~= "table" then
        WOWEngineDB.specialtyItemTags = {}
    end
    if type(WOWEngineDB.specialtyItemIgnored) ~= "table" then
        WOWEngineDB.specialtyItemIgnored = {}
    end
    return WOWEngineDB
end

local function RefreshAfterSettingChange()
    SGG:RefreshAllVisibleBags()
    if SGG.managerFrame and SafeIsShown(SGG.managerFrame) then
        SGG:RefreshManagerUI()
    end
end

function SGG:IsEnabled()
    local db = EnsureSpecialtyDB()
    return db.specialtyItemGuardEnabled ~= false
end

function SGG:SetEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    db.specialtyItemGuardEnabled = (enabled ~= false)
    if not db.specialtyItemGuardEnabled then
        SGG:HideAllGuardOverlays()
    end
    RefreshAfterSettingChange()
    if announce and NS and NS.Print then
        NS:Print("Specialty Item Sell/DE/Delete Guard: " .. (db.specialtyItemGuardEnabled and "|cff00ff88ENABLED|r" or "|cffff9900DISABLED|r"))
    end
    return db.specialtyItemGuardEnabled
end

function SGG:IsProfessionsEnabled()
    local db = EnsureSpecialtyDB()
    if db.filterProfessions == false or db.specialtyProtectProfessions == false then return false end
    return true
end

function SGG:SetProfessionsEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    local val = (enabled ~= false)
    db.specialtyProtectProfessions = val
    db.filterProfessions = val
    RefreshAfterSettingChange()
    if announce and NS and NS.Print then
        NS:Print("Specialty Guard — Profession Tools & Gear Filter: " .. (val and "|cff00ff88ON (Flint & Tinder / Rods / Tools / Skill+)|r" or "|cffff9900OFF|r"))
    end
    return val
end

function SGG:IsSpeedBonusesEnabled()
    local db = EnsureSpecialtyDB()
    if db.filterSpeed == false or db.specialtyProtectSpeedBonuses == false then return false end
    return true
end

function SGG:SetSpeedBonusesEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    local val = (enabled ~= false)
    db.specialtyProtectSpeedBonuses = val
    db.filterSpeed = val
    RefreshAfterSettingChange()
    if announce and NS and NS.Print then
        NS:Print("Specialty Guard — Speed & Mount Filter: " .. (val and "|cff00ff88ON (Speed+ / Ride+)|r" or "|cffff9900OFF|r"))
    end
    return val
end

function SGG:IsAquaticEnabled()
    local db = EnsureSpecialtyDB()
    if db.filterAquatic == false or db.specialtyProtectAquatic == false then return false end
    return true
end

function SGG:SetAquaticEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    local val = (enabled ~= false)
    db.specialtyProtectAquatic = val
    db.filterAquatic = val
    RefreshAfterSettingChange()
    if announce and NS and NS.Print then
        NS:Print("Specialty Guard — Water / Swim / Breath / Waterwalk Filter: " .. (val and "|cff00ff88ON (WWalk / Breath / Swim+)|r" or "|cffff9900OFF|r"))
    end
    return val
end

function SGG:IsSpecialUseEnabled()
    local db = EnsureSpecialtyDB()
    if db.filterSpecialUse == false or db.specialtyProtectSpecialUse == false then return false end
    return true
end

function SGG:SetSpecialUseEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    local val = (enabled ~= false)
    db.specialtyProtectSpecialUse = val
    db.filterSpecialUse = val
    RefreshAfterSettingChange()
    if announce and NS and NS.Print then
        NS:Print("Specialty Guard — Special Use & Gadgets Filter: " .. (val and "|cff00ff88ON (Port / Fall / Stealth / Gadget)|r" or "|cffff9900OFF|r"))
    end
    return val
end

function SGG:IsBoPRecipesEnabled()
    local db = EnsureSpecialtyDB()
    if db.filterBoPRecipes == false or db.specialtyProtectBoPRecipes == false then return false end
    return true
end

function SGG:SetBoPRecipesEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    local val = (enabled ~= false)
    db.specialtyProtectBoPRecipes = val
    db.filterBoPRecipes = val
    RefreshAfterSettingChange()
    if announce and NS and NS.Print then
        NS:Print("Specialty Guard — Bind-on-Pickup Recipes Filter: " .. (val and "|cff00ff88ON (BoP Recipes Protected)|r" or "|cffff9900OFF|r"))
    end
    return val
end

function SGG:IsDarkmoonEnabled()
    local db = EnsureSpecialtyDB()
    if db.filterDarkmoon == false or db.specialtyProtectDarkmoon == false then return false end
    return true
end

function SGG:SetDarkmoonEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    local val = (enabled ~= false)
    db.specialtyProtectDarkmoon = val
    db.filterDarkmoon = val
    RefreshAfterSettingChange()
    if announce and NS and NS.Print then
        NS:Print("Specialty Guard — Darkmoon Faire & Rep Filter: " .. (val and "|cff00ff88ON (DMF Rep / Tickets / Cards / Decks Protected)|r" or "|cffff9900OFF|r"))
    end
    return val
end

function SGG:IsRepTurnInsEnabled()
    local db = EnsureSpecialtyDB()
    if db.filterRepTurnIns == false or db.specialtyProtectRepTurnIns == false then return false end
    return true
end

function SGG:SetRepTurnInsEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    local val = (enabled ~= false)
    db.specialtyProtectRepTurnIns = val
    db.filterRepTurnIns = val
    RefreshAfterSettingChange()
    if announce and NS and NS.Print then
        NS:Print("Specialty Guard — Reputation Turn-Ins Filter: " .. (val and "|cff00ff88ON (Classic & Forever 1.60.1 Rep Items Protected)|r" or "|cffff9900OFF|r"))
    end
    return val
end

-- Extract normalized item signature "item:<itemID>:<enchantID>:<suffixID>"
function SGG:ParseLinkParts(itemLink, fallbackItemID)
    local itemID = tonumber(fallbackItemID)
    local enchantID = 0
    local suffixID = 0
    if type(itemLink) == "string" and itemLink ~= "" and not (C and C.IsSecret and C.IsSecret(itemLink)) then
        local payload = string.match(itemLink, "|Hitem:([%-%d:]+)|h") or string.match(itemLink, "item:([%-%d:]+)")
        if payload then
            local parts = {}
            for p in string.gmatch(payload .. ":", "([^:]*):") do
                table.insert(parts, p)
                if #parts >= 8 then break end
            end
            if tonumber(parts[1]) then itemID = tonumber(parts[1]) end
            enchantID = tonumber(parts[2]) or 0
            suffixID = tonumber(parts[7]) or 0
        end
    end
    if not itemID or itemID <= 0 then
        return nil, 0, 0, nil
    end
    local sig = string.format("item:%d:%d:%d", itemID, enchantID, suffixID)
    return itemID, enchantID, suffixID, sig
end

function SGG:SetCustomTag(itemLink, itemID, rawTag, itemNameOpt)
    local db = EnsureSpecialtyDB()
    local numID, _, _, sig = SGG:ParseLinkParts(itemLink, itemID)
    if not sig then return false, nil end
    local clean = (C and C.Trim and C.Trim(tostring(rawTag or ""))) or tostring(rawTag or "")
    clean = string.sub(clean, 1, 14)
    if clean == "" then
        return SGG:ClearCustomTag(itemLink, numID, false)
    end
    db.specialtyItemIgnored[sig] = nil
    db.specialtyItemTags[sig] = {
        tag = clean,
        itemID = numID,
        name = itemNameOpt or (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink)) or ("Item #" .. tostring(numID)),
        link = (type(itemLink) == "string" and itemLink ~= "") and itemLink or nil,
        updatedAt = (type(time) == "function" and time()) or 0,
    }
    SGG.unlockedSellKeys[sig] = nil
    SGG.unlockedDisenchantKeys[sig] = nil
    SGG.unlockedDeleteKeys[sig] = nil
    RefreshAfterSettingChange()
    return true, sig
end

function SGG:ClearCustomTag(itemLink, itemID, alsoIgnoreAuto)
    local db = EnsureSpecialtyDB()
    local _, _, _, sig = SGG:ParseLinkParts(itemLink, itemID)
    if not sig then return false, nil end
    db.specialtyItemTags[sig] = nil
    if alsoIgnoreAuto then
        db.specialtyItemIgnored[sig] = true
    else
        db.specialtyItemIgnored[sig] = nil
    end
    SGG.autoTagCache[sig] = nil
    RefreshAfterSettingChange()
    return true, sig
end

-- ============================================================
-- MULTI-LAYER TOOLTIP & METADATA CLASSIFIER (FU-120 / FU-121 / FU-129 / FU-130)
-- ============================================================

local function ReadItemTooltipTextLines(bag, slot, invSlot, itemLink, gbankTab, gbankSlot)
    local out = {}
    local function collectFromTipData(tipData)
        if type(tipData) ~= "table" or type(tipData.lines) ~= "table" then return end
        for i, line in ipairs(tipData.lines) do
            if type(line) == "table" then
                if type(TooltipUtil) == "table" and type(TooltipUtil.SurfaceArgs) == "function" then
                    pcall(TooltipUtil.SurfaceArgs, line)
                end
                local lt = (type(line.leftText) == "string" and not (C and C.IsSecret and C.IsSecret(line.leftText))) and line.leftText or nil
                if (not lt or lt == "") and type(line.args) == "table" then
                    for _, arg in ipairs(line.args) do
                        if type(arg) == "table" and arg.field == "leftText" and type(arg.stringVal) == "string"
                            and not (C and C.IsSecret and C.IsSecret(arg.stringVal)) then
                            lt = arg.stringVal
                        end
                    end
                end
                if lt and lt ~= "" then
                    table.insert(out, { index = i, text = StripColorCodes(lt) })
                end
            end
        end
    end

    if type(C_TooltipInfo) == "table" then
        if gbankTab ~= nil and gbankSlot ~= nil and type(C_TooltipInfo.GetGuildBankItem) == "function" then
            local ok, td = pcall(C_TooltipInfo.GetGuildBankItem, gbankTab, gbankSlot)
            if ok then collectFromTipData(td) end
        elseif bag ~= nil and slot ~= nil and type(C_TooltipInfo.GetBagItem) == "function" then
            local ok, td = pcall(C_TooltipInfo.GetBagItem, bag, slot)
            if ok then collectFromTipData(td) end
        elseif invSlot ~= nil and type(C_TooltipInfo.GetInventoryItem) == "function" then
            local ok, td = pcall(C_TooltipInfo.GetInventoryItem, "player", invSlot)
            if ok then collectFromTipData(td) end
        end
        if #out == 0 and type(itemLink) == "string" and itemLink ~= "" and type(C_TooltipInfo.GetHyperlink) == "function" then
            local ok, td = pcall(C_TooltipInfo.GetHyperlink, itemLink)
            if ok then collectFromTipData(td) end
        end
    end

    if #out == 0 then
        local tip = GetSpecialtyScanTooltip()
        if tip and type(tip.ClearLines) == "function" then
            if tip.SetOwner then pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE") end
            pcall(tip.ClearLines, tip)
            local okSet = false
            if gbankTab ~= nil and gbankSlot ~= nil and type(tip.SetGuildBankItem) == "function" then
                okSet = pcall(tip.SetGuildBankItem, tip, gbankTab, gbankSlot)
            elseif bag ~= nil and slot ~= nil and type(tip.SetBagItem) == "function" then
                okSet = pcall(tip.SetBagItem, tip, bag, slot)
            elseif invSlot ~= nil and type(tip.SetInventoryItem) == "function" then
                okSet = pcall(tip.SetInventoryItem, tip, "player", invSlot)
            end
            local nLines = okSet and ((tip.NumLines and tip:NumLines()) or 0) or 0
            if (not okSet or nLines == 0) and type(itemLink) == "string" and itemLink ~= "" and type(tip.SetHyperlink) == "function" then
                pcall(tip.ClearLines, tip)
                okSet = pcall(tip.SetHyperlink, tip, itemLink)
                nLines = okSet and ((tip.NumLines and tip:NumLines()) or 0) or 0
            end
            if okSet and nLines > 0 then
                for i = 1, nLines do
                    local fs = _G["WOWEngineSpecialtyScanTooltipTextLeft" .. i]
                    local lt = (fs and fs.GetText) and fs:GetText() or nil
                    if type(lt) == "string" and lt ~= "" and not (C and C.IsSecret and C.IsSecret(lt)) then
                        table.insert(out, { index = i, text = StripColorCodes(lt) })
                    end
                end
            end
        end
    end

    return out
end

local function GetNormalizedItemMetadata(itemLink, numID)
    local itemName, itemQuality, itemType, itemSubType, itemStackCount, itemEquipLoc, classID, subClassID, bindType =
        nil, nil, nil, nil, nil, nil, nil, nil, nil
    if C and type(C.GetItemInfo) == "function" then
        local n, _, q, _, _, it, ist, sc, eq, _, _, cid, scid, bt = C.GetItemInfo(itemLink or numID)
        itemName = n
        itemQuality = tonumber(q)
        itemType = it
        itemSubType = ist
        itemStackCount = tonumber(sc)
        itemEquipLoc = eq
        classID = tonumber(cid)
        subClassID = tonumber(scid)
        bindType = tonumber(bt)
    end
    if classID == nil or not itemEquipLoc or itemEquipLoc == "" then
        if C and type(C.GetItemInfoInstant) == "function" then
            local _, instType, instSub, instEquip, _, instClass, instSubClass = C.GetItemInfoInstant(itemLink or numID)
            itemType = itemType or instType
            itemSubType = itemSubType or instSub
            if not itemEquipLoc or itemEquipLoc == "" then itemEquipLoc = instEquip end
            if classID == nil then classID = tonumber(instClass) end
            if subClassID == nil then subClassID = tonumber(instSubClass) end
        end
    end
    if (not itemName or itemName == "") and type(itemLink) == "string" and C and C.ExtractItemName then
        itemName = C.ExtractItemName(itemLink)
    end

    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    local isEquipGear = false
    if itemEquipLoc ~= "INVTYPE_BAG" and itemEquipLoc ~= "INVTYPE_QUIVER" and itemEquipLoc ~= "INVTYPE_AMMO" then
        if classID == weaponClassID or classID == armorClassID then
            isEquipGear = true
        elseif type(itemEquipLoc) == "string" and string.sub(itemEquipLoc, 1, 8) == "INVTYPE_"
            and itemEquipLoc ~= "INVTYPE_NON_EQUIP" and itemEquipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" then
            isEquipGear = true
        end
    end

    return {
        name = itemName,
        quality = itemQuality,
        itemType = itemType,
        itemSubType = itemSubType,
        maxStack = itemStackCount,
        equipLoc = itemEquipLoc,
        classID = classID,
        subClassID = subClassID,
        bindType = bindType,
        isEquipGear = isEquipGear,
    }
end

local function TooltipHasCharges(lines)
    if type(lines) ~= "table" then return false end
    for _, rec in ipairs(lines) do
        local low = string.lower(tostring(rec.text or ""))
        if string.match(low, "^%d+%s+charges?$") ~= nil then
            return true
        end
    end
    return false
end

local function IsEligibleForUtilityScan(meta, lines)
    if type(meta) ~= "table" then return false end
    local consumableClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
    local containerClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
    local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    local quiverClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11

    -- Hard-block stackable/disposable Consumables (potions, elixirs, food, scrolls, bandages) & Trade Goods (bombs, cloth, ore)
    if meta.classID == consumableClassID or meta.itemType == "Consumable" then
        return false
    end
    if meta.classID == tradeGoodsClassID or meta.itemType == "Trade Goods" then
        return false
    end
    if meta.classID == containerClassID or meta.classID == recipeClassID or meta.classID == quiverClassID then
        return false
    end
    if meta.isEquipGear then
        return true
    end
    -- Non-equippable reusable tools/gadgets (e.g. Dartol's Rod, Forever reusable toys): must be non-stacking & non-charged
    if meta.maxStack and meta.maxStack > 1 then
        return false
    end
    if TooltipHasCharges(lines) then
        return false
    end
    -- Must actually have known item metadata (never scan unknown nil-class items blindly if they look like potions by name)
    local lowName = string.lower(tostring(meta.name or ""))
    if string.find(lowName, "potion", 1, true)
        or string.find(lowName, "elixir", 1, true)
        or string.find(lowName, "flask of ", 1, true)
        or string.find(lowName, "scroll of ", 1, true) then
        return false
    end
    return meta.classID ~= nil
end

local function ExtractProfessionBonusFromTooltipLines(lines)
    if type(lines) ~= "table" then return nil end
    for _, rec in ipairs(lines) do
        if (rec.index or 0) >= 2 and type(rec.text) == "string" and rec.text ~= "" then
            local low = string.lower((C and C.Trim and C.Trim(rec.text)) or rec.text)
            local isRequirement = (string.sub(low, 1, 8) == "requires")
            if not isRequirement then
                for _, pat in ipairs(PROF_BONUS_PATTERNS) do
                    if string.find(low, pat.key, 1, true) then
                        local n = string.match(low, "%+(%d+)%s+" .. pat.key)
                            or string.match(low, pat.key .. "%s*%+(%d+)")
                            or string.match(low, "increased%s+" .. pat.key .. "%s*%+?(%d+)")
                            or string.match(low, pat.key .. ".-by%s+(%d+)")
                        if n and tonumber(n) and tonumber(n) > 0 then
                            return pat.tag .. "+" .. tostring(tonumber(n))
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- FU-129: Full Aquatic Utility Scanner (Use:, Equip:, and Enchants -> WWalk / Breath / Swim+)
local function ExtractAquaticFromTooltipLines(lines)
    if type(lines) ~= "table" then return nil end
    for _, rec in ipairs(lines) do
        if (rec.index or 0) >= 2 and type(rec.text) == "string" and rec.text ~= "" then
            local low = string.lower((C and C.Trim and C.Trim(rec.text)) or rec.text)
            if string.sub(low, 1, 8) ~= "requires" then
                -- 1. Water Walking (Use: or Equip:)
                if string.find(low, "walk on water", 1, true)
                    or string.find(low, "walk across water", 1, true)
                    or string.find(low, "walking on water", 1, true)
                    or string.find(low, "water walking", 1, true)
                    or string.find(low, "tread on water", 1, true)
                    or string.find(low, "tread upon water", 1, true)
                    or string.find(low, "move across water", 1, true)
                    or string.find(low, "across the surface of water", 1, true) then
                    return "WWalk"
                end
                -- 2. Underwater Breathing (Use: or Equip:)
                if string.find(low, "underwater breathing", 1, true)
                    or string.find(low, "water breathing", 1, true)
                    or string.find(low, "breathe underwater", 1, true)
                    or string.find(low, "breathing underwater", 1, true)
                    or string.find(low, "allows underwater breathing", 1, true)
                    or string.find(low, "increases underwater breath", 1, true)
                    or string.find(low, "underwater breath", 1, true) then
                    return "Breath"
                end
                -- 3. Swim Speed (Use:, Equip:, or Enchant)
                if string.find(low, "swim speed", 1, true)
                    or string.find(low, "swimming speed", 1, true)
                    or string.find(low, "swim faster", 1, true)
                    or string.find(low, "increases swim", 1, true)
                    or string.find(low, "increase swim", 1, true)
                    or string.find(low, "faster swimming", 1, true) then
                    return "Swim+"
                end
            end
        end
    end
    return nil
end

-- FU-121 / FU-129: Live Equippable-Gear Movement & Mount Speed Scanner (Use:, Equip:, and Enchants)
local function ExtractSpeedBonusFromTooltipLines(lines)
    if type(lines) ~= "table" then return nil end
    for _, rec in ipairs(lines) do
        if (rec.index or 0) >= 2 and type(rec.text) == "string" and rec.text ~= "" then
            local low = string.lower((C and C.Trim and C.Trim(rec.text)) or rec.text)
            if string.sub(low, 1, 8) ~= "requires" then
                -- 1. Mount / Riding Speed
                if string.find(low, "mithril spurs", 1, true)
                    or string.find(low, "mount speed", 1, true)
                    or string.find(low, "mounted speed", 1, true)
                    or string.find(low, "riding skill", 1, true)
                    or string.find(low, "riding speed", 1, true) then
                    return "Ride+"
                end
                -- 2. Foot / Run / Movement Speed (exclude weapon haste/cast speed AND enemy slow/snare/impairing effects!)
                local isCombatHaste = string.find(low, "attack speed", 1, true)
                    or string.find(low, "casting speed", 1, true)
                    or string.find(low, "cast speed", 1, true)
                    or string.find(low, "ranged speed", 1, true)
                local isEnemySnare = string.find(low, "movement impairing", 1, true)
                    or string.find(low, "enemy", 1, true)
                    or string.find(low, "target", 1, true)
                    or string.find(low, "reduces ", 1, true)
                    or string.find(low, "decreases ", 1, true)
                    or string.find(low, "slows ", 1, true)
                if (not isCombatHaste) and (not isEnemySnare) then
                    if string.find(low, "minor speed", 1, true)
                        or string.find(low, "significantly increase your run speed", 1, true)
                        or string.find(low, "vastly increase your run speed", 1, true)
                        or string.find(low, "increases your run speed", 1, true)
                        or string.find(low, "increase your run speed", 1, true)
                        or string.find(low, "increases run speed", 1, true)
                        or string.find(low, "increase run speed", 1, true)
                        or string.find(low, "movement speed", 1, true)
                        or string.find(low, "running speed", 1, true)
                        or string.find(low, "run speed", 1, true)
                        or string.find(low, "increases speed", 1, true)
                        or string.find(low, "increase your speed", 1, true)
                        or string.find(low, "increases your speed", 1, true)
                        or string.find(low, "boar's speed", 1, true)
                        or string.find(low, "cat's swiftness", 1, true)
                        or string.find(low, "%f[%a]sprint%f[%A]")
                        or low == "speed"
                        or string.match(low, "^%+?%d+%%?%s+speed$") ~= nil
                        or string.match(low, "^speed%s*%+%d+%%?$") ~= nil then
                        return "Speed+"
                    end
                end
            end
        end
    end
    return nil
end

-- FU-129: Situational Use: / Equip: Bag-Swap Utility Gear Scanner (Zero Combat-Stat False Positives!)
local function ExtractSpecialUseFromTooltipLines(lines)
    if type(lines) ~= "table" then return nil end
    for _, rec in ipairs(lines) do
        if (rec.index or 0) >= 2 and type(rec.text) == "string" and rec.text ~= "" then
            local low = string.lower((C and C.Trim and C.Trim(rec.text)) or rec.text)
            local isUseLine = (string.sub(low, 1, 4) == "use:")
            local isEquipLine = (string.sub(low, 1, 6) == "equip:")
            if isUseLine or isEquipLine then
                -- 1. Teleport / Portal / Hearth / Recall (Port)
                if isUseLine and (
                    string.find(low, "teleports you", 1, true)
                    or string.find(low, "teleport to", 1, true)
                    or string.find(low, "teleport the caster", 1, true)
                    or string.find(low, "returns you to", 1, true)
                    or string.find(low, "return you to", 1, true)
                    or string.find(low, "portal to", 1, true)
                    or string.find(low, "creates a portal", 1, true)
                    or string.find(low, "hearth", 1, true)
                ) then
                    return "Port"
                end

                -- 2. Slow Fall / Parachute / Safe Fall (Fall)
                if string.find(low, "slows your falling speed", 1, true)
                    or string.find(low, "slow your falling speed", 1, true)
                    or string.find(low, "falling speed", 1, true)
                    or string.find(low, "slow fall", 1, true)
                    or string.find(low, "parachute", 1, true)
                    or string.find(low, "reduces falling damage", 1, true)
                    or string.find(low, "reduce falling damage", 1, true)
                    or string.find(low, "fall damage", 1, true)
                    or string.find(low, "%f[%a]levitate%f[%A]") then
                    return "Fall"
                end

                -- 3. Stealth / Detection / Cloaking (Stealth)
                if string.find(low, "effective stealth", 1, true)
                    or string.find(low, "stealth level", 1, true)
                    or string.find(low, "stealth detection", 1, true)
                    or string.find(low, "detects stealth", 1, true)
                    or string.find(low, "detect stealth", 1, true)
                    or string.find(low, "gives invisibility", 1, true)
                    or string.find(low, "grants invisibility", 1, true)
                    or string.find(low, "turn invisible", 1, true)
                    or string.find(low, "cloaking", 1, true) then
                    return "Stealth"
                end

                -- 4. Engineering & Situational Utility Gadgets (Gadget)
                if isUseLine then
                    local isReflector = (string.find(low, "reflects ", 1, true) or string.find(low, "reflect ", 1, true))
                        and (string.find(low, "spell", 1, true) or string.find(low, "fire", 1, true)
                            or string.find(low, "frost", 1, true) or string.find(low, "shadow", 1, true)
                            or string.find(low, "nature", 1, true) or string.find(low, "arcane", 1, true))
                    if string.find(low, "resurrect", 1, true)
                        or isReflector
                        or string.find(low, "mind control", 1, true)
                        or string.find(low, "engage in mental combat", 1, true)
                        or string.find(low, "captures ", 1, true)
                        or string.find(low, "net-o-matic", 1, true)
                        or (string.find(low, "%f[%a]net%f[%A]") and (string.find(low, "target", 1, true) or string.find(low, "enemy", 1, true) or string.find(low, "holds", 1, true)))
                        or string.find(low, "dispels all ", 1, true)
                        or string.find(low, "removes all movement impairing", 1, true)
                        or string.find(low, "removes all immobilizing", 1, true)
                        or string.find(low, "disguise", 1, true)
                        or string.find(low, "transforms you", 1, true)
                        or string.find(low, "feign death", 1, true) then
                        return "Gadget"
                    end
                end
            end
        end
    end
    return nil
end

-- ============================================================
-- FU-129: UNIFIED BOP RECIPE & DARKMOON FAIRE DETECTORS
-- ============================================================

local RECIPE_NAME_PREFIXES = {
    "^pattern:%s*", "^plans:%s*", "^formula:%s*", "^schematic:%s*",
    "^manual:%s*", "^recipe:%s*", "^technique:%s*", "^blueprint:%s*", "^grimoire:%s*",
}

local function HasRecipePrefix(rawName)
    if type(rawName) ~= "string" or rawName == "" then return false end
    local low = string.lower((C and C.Trim and C.Trim(rawName)) or rawName)
    for _, pat in ipairs(RECIPE_NAME_PREFIXES) do
        if string.find(low, pat) then
            return true
        end
    end
    return false
end

local function LookupCatalogRecipeMeta(numID, rawName)
    local fullLow = (type(rawName) == "string" and rawName ~= "") and string.lower((C and C.Trim and C.Trim(rawName)) or rawName) or nil
    local stripped = fullLow and string.gsub(fullLow, "^[a-z]+:%s*", "") or nil
    local VRA = NS and NS.VendorRecipeAlert
    if type(VRA) == "table" then
        local keyMeta = (fullLow and type(VRA.RECIPE_META_BY_KEY) == "table" and VRA.RECIPE_META_BY_KEY[fullLow])
            or (stripped and type(VRA.RECIPE_META_BY_KEY) == "table" and VRA.RECIPE_META_BY_KEY[stripped])
            or nil
        if type(keyMeta) == "table" then return keyMeta end
        local idMeta = (numID and type(VRA.RECIPE_META_BY_ITEM_ID) == "table" and VRA.RECIPE_META_BY_ITEM_ID[numID]) or nil
        if type(idMeta) == "table" then return idMeta end
    end
    local PM = NS and NS.ProfessionMatrices
    if type(PM) == "table" then
        for _, listKey in ipairs({ "DROP_RECIPES", "REPUTATION_RECIPES", "QUEST_RECIPES", "CAMP_RECIPES" }) do
            local tbl = PM[listKey]
            if type(tbl) == "table" then
                for _, entry in ipairs(tbl) do
                    if type(entry) == "table" then
                        if numID and (tonumber(entry.itemID) == numID or tonumber(entry.blueprintItemID) == numID) then
                            return entry
                        end
                        if stripped and type(entry.name) == "string" then
                            local ek = string.gsub(string.lower((C and C.Trim and C.Trim(entry.name)) or entry.name), "^[a-z]+:%s*", "")
                            if ek == stripped then return entry end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function IsContainerSlotBound(bag, slot)
    if bag == nil or slot == nil then return nil end
    if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" and info.isBound ~= nil then
            return info.isBound == true
        end
    end
    if C_Item and type(C_Item.IsBound) == "function" and ItemLocation and type(ItemLocation.CreateFromBagAndSlot) == "function" then
        local okL, loc = pcall(ItemLocation.CreateFromBagAndSlot, bag, slot)
        if okL and loc then
            local okB, bound = pcall(C_Item.IsBound, loc)
            if okB and type(bound) == "boolean" then return bound end
        end
    end
    return nil
end

local function ReadPlayerProfSkillsMap()
    local map = {}
    local count = 0
    if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local okN, n = pcall(GetNumSkillLines)
        if okN and type(n) == "number" and n > 0 then
            for i = 1, n do
                local okS, sName, isHdr, sRank = pcall(GetSkillLineInfo, i)
                if okS and not isHdr and type(sName) == "string" and sName ~= "" then
                    local low = string.lower(sName)
                    for _, pat in ipairs(PROF_BONUS_PATTERNS) do
                        if low == pat.key then
                            map[pat.canonical] = tonumber(sRank) or 1
                            count = count + 1
                        end
                    end
                end
            end
        end
    end
    if count == 0 and type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local okP, p1, p2, arch, fish, cook, fa = pcall(GetProfessions)
        if okP then
            for _, idx in ipairs({ p1, p2, arch, fish, cook, fa }) do
                if type(idx) == "number" then
                    local okI, pName, _, pRank = pcall(GetProfessionInfo, idx)
                    if okI and type(pName) == "string" and pName ~= "" then
                        local low = string.lower(pName)
                        for _, pat in ipairs(PROF_BONUS_PATTERNS) do
                            if low == pat.key then
                                map[pat.canonical] = tonumber(pRank) or 1
                                count = count + 1
                            end
                        end
                    end
                end
            end
        end
    end
    if count == 0 and NS and type(NS.GetActiveRoster) == "function" and C and type(C.GetPlayerName) == "function" then
        local roster = NS:GetActiveRoster()
        local pName = C.GetPlayerName()
        local pData = (type(roster) == "table" and pName) and roster[pName] or nil
        if type(pData) == "table" and type(pData.professions) == "table" then
            for profName, rankVal in pairs(pData.professions) do
                local low = string.lower(tostring(profName))
                for _, pat in ipairs(PROF_BONUS_PATTERNS) do
                    if low == pat.key then
                        map[pat.canonical] = (type(rankVal) == "table" and tonumber(rankVal.rank)) or tonumber(rankVal) or 1
                        count = count + 1
                    end
                end
            end
        end
    end
    return map, count
end

local function ResolveBoPRecipeSpecialty(bag, slot, invSlot, itemLink, numID, meta, lines, gbankTab, gbankSlot)
    if type(meta) ~= "table" or meta.isEquipGear then return nil, nil end
    local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if meta.classID == tradeGoodsClassID or meta.itemType == "Trade Goods" then
        return nil, nil
    end

    local catMeta = LookupCatalogRecipeMeta(numID, meta.name)
    local isRecipe = (meta.classID == recipeClassID)
        or (meta.itemType == "Recipe")
        or HasRecipePrefix(meta.name)
        or (catMeta ~= nil)

    if not isRecipe then
        return nil, nil
    end

    lines = lines or ReadItemTooltipTextLines(bag, slot, invSlot, itemLink, gbankTab, gbankSlot)
    local tipBoP = false
    local tipBoE = false
    local alreadyKnown = false
    local reqProf = nil
    local reqSkill = nil

    for _, rec in ipairs(lines) do
        local low = string.lower((C and C.Trim and C.Trim(rec.text)) or tostring(rec.text or ""))
        if (rec.index or 0) <= 6 then
            if string.find(low, "binds when picked up", 1, true)
                or string.find(low, "bind on pickup", 1, true)
                or low == "soulbound" then
                tipBoP = true
            elseif string.find(low, "binds when equipped", 1, true)
                or string.find(low, "binds when used", 1, true) then
                tipBoE = true
            end
        end
        if low == "already known" or string.find(low, "already known", 1, true) then
            alreadyKnown = true
        end
        if string.sub(low, 1, 8) == "requires" then
            for _, pat in ipairs(PROF_BONUS_PATTERNS) do
                if string.find(low, pat.key, 1, true) then
                    reqProf = pat.canonical
                    local sk = string.match(low, "%((%d+)%)") or string.match(low, "(%d+)")
                    if sk then reqSkill = tonumber(sk) end
                    break
                end
            end
        end
    end

    local slotBound = IsContainerSlotBound(bag, slot)
    local isBoP = tipBoP
        or (slotBound == true)
        or ((not tipBoE) and (slotBound ~= false) and (meta.bindType == 1))
        or ((not tipBoE) and type(catMeta) == "table" and catMeta.bop == true)

    if not isBoP then
        return nil, nil
    end

    local bopTag = nil
    if not reqProf and type(catMeta) == "table" and type(catMeta.prof) == "string" then
        reqProf = catMeta.prof
    end
    if not reqSkill and type(catMeta) == "table" and tonumber(catMeta.reqSkill) then
        reqSkill = tonumber(catMeta.reqSkill)
    end

    if reqProf then
        local rpLow = string.lower(reqProf)
        for _, pat in ipairs(PROF_BONUS_PATTERNS) do
            if rpLow == pat.key then
                reqProf = pat.canonical
                bopTag = pat.bopTag
                break
            end
        end
    end
    if not bopTag and meta.classID == recipeClassID and meta.subClassID and RECIPE_SUBCLASS_BOP_TAGS[meta.subClassID] then
        bopTag = RECIPE_SUBCLASS_BOP_TAGS[meta.subClassID].tag
        reqProf = reqProf or RECIPE_SUBCLASS_BOP_TAGS[meta.subClassID].prof
    end
    if not bopTag and type(meta.name) == "string" then
        local nLow = string.lower(meta.name)
        if string.find(nLow, "^formula:") then bopTag = "BoP-Ench"; reqProf = reqProf or "Enchanting"
        elseif string.find(nLow, "^plans:") then bopTag = "BoP-BS"; reqProf = reqProf or "Blacksmithing"
        elseif string.find(nLow, "^schematic:") then bopTag = "BoP-Eng"; reqProf = reqProf or "Engineering"
        elseif string.find(nLow, "^recipe:") then
            if string.find(nLow, "elixir", 1, true) or string.find(nLow, "potion", 1, true) or string.find(nLow, "transmute", 1, true) or string.find(nLow, "flask", 1, true) then
                bopTag = "BoP-Alch"; reqProf = reqProf or "Alchemy"
            end
        end
    end
    bopTag = bopTag or "BoP Rec"

    if (not alreadyKnown) and type(catMeta) == "table" and tonumber(catMeta.spellID) then
        local sid = tonumber(catMeta.spellID)
        if type(IsSpellKnown) == "function" then
            local okK, kn = pcall(IsSpellKnown, sid)
            if okK and kn == true then alreadyKnown = true end
        end
    end

    return bopTag, {
        reqProf = reqProf,
        reqSkill = reqSkill,
        alreadyKnown = alreadyKnown,
    }
end

local function BuildBoPRecipeTooltipStatus(bopInfo)
    if type(bopInfo) ~= "table" then return "Bind on Pickup Recipe" end
    if bopInfo.alreadyKnown then
        return "BoP Recipe — Already Known"
    end
    local reqProf = bopInfo.reqProf
    local reqSkill = tonumber(bopInfo.reqSkill)
    local profMap, profCount = ReadPlayerProfSkillsMap()
    if reqProf and profCount > 0 then
        local curRank = profMap[reqProf]
        if curRank ~= nil then
            if not reqSkill or curRank >= reqSkill then
                return string.format("BoP Recipe — Learnable Now (%s%s)", reqProf, reqSkill and (" " .. tostring(reqSkill)) or "")
            else
                return string.format("BoP Recipe — Requires %s (%d), You have %d", reqProf, reqSkill, curRank)
            end
        else
            return string.format("BoP Recipe — Wrong Profession (Requires %s%s — Not Learned)",
                reqProf, reqSkill and (" " .. tostring(reqSkill)) or "")
        end
    end
    if reqProf then
        return string.format("BoP Recipe — Requires %s%s", reqProf, reqSkill and (" (" .. tostring(reqSkill) .. ")") or "")
    end
    return "Bind on Pickup Recipe"
end

-- FU-129: Full Darkmoon Faire & Darkmoon Rep Turn-In Detector
local function ResolveDarkmoonSpecialty(bag, slot, invSlot, itemLink, numID, meta, lines, gbankTab, gbankSlot)
    local repInfo = numID and DARKMOON_REP_TURNINS_BY_ID[numID] or nil
    if repInfo then
        return "DMF REP", {
            kind = "rep",
            batch = repInfo.batch,
            rep = repInfo.rep,
            tickets = repInfo.tickets,
            npc = repInfo.npc,
            group = repInfo.group,
        }
    end

    if numID and DARKMOON_CARDS_BY_ID[numID] then
        return "DMF CARD", {
            kind = "card",
            suite = DARKMOON_CARDS_BY_ID[numID],
        }
    end

    if numID and DARKMOON_DECKS_BY_ID[numID] then
        return "DMF DECK", {
            kind = "deck",
            desc = DARKMOON_DECKS_BY_ID[numID],
        }
    end

    if numID and DARKMOON_OTHER_BY_ID[numID] then
        local tag = DARKMOON_OTHER_BY_ID[numID]
        return tag, {
            kind = (tag == "DMF TIX") and "ticket" or "item",
        }
    end

    -- Dynamic name & tooltip fallback for custom WoW: Forever 1.60.1 Darkmoon Cards, Decks, Tickets, Fortunes & Prizes
    local rawName = (type(meta) == "table" and meta.name) or (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink)) or ""
    local lowName = string.lower(tostring(rawName or ""))
    local hasNameCue = string.find(lowName, "darkmoon", 1, true) ~= nil
        or string.find(lowName, "sayge's", 1, true) ~= nil
        or string.find(lowName, " of beasts", 1, true) ~= nil
        or string.find(lowName, " of warlords", 1, true) ~= nil
        or string.find(lowName, " of elementals", 1, true) ~= nil
        or string.find(lowName, " of portals", 1, true) ~= nil
        or string.find(lowName, " deck", 1, true) ~= nil

    if hasNameCue then
        if string.find(lowName, "darkmoon", 1, true) and (string.find(lowName, "ticket", 1, true) or string.find(lowName, "voucher", 1, true)) then
            return "DMF TIX", { kind = "ticket" }
        end
    end

    -- Scan tooltip lines when name suggests a card/deck/Darkmoon item OR when lines are already available
    if hasNameCue or lines ~= nil then
        local tipLines = lines or ReadItemTooltipTextLines(bag, slot, invSlot, itemLink, gbankTab, gbankSlot)
        for _, rec in ipairs(tipLines) do
            local low = string.lower((C and C.Trim and C.Trim(rec.text)) or tostring(rec.text or ""))
            if string.find(low, "combine the ace through eight", 1, true) then
                return "DMF CARD", { kind = "card" }
            end
            if string.find(low, "bring the deck to the darkmoon faire", 1, true)
                or (string.find(low, "darkmoon faire", 1, true) and string.find(lowName, "deck", 1, true)) then
                return "DMF DECK", { kind = "deck" }
            end
        end
    end

    if string.find(lowName, "darkmoon", 1, true) then
        if string.find(lowName, "deck", 1, true) and not string.find(lowName, "darkmoon card:", 1, true) then
            return "DMF DECK", { kind = "deck" }
        end
        return "DMF", { kind = "item" }
    end
    if string.find(lowName, "sayge's", 1, true) then
        return "DMF", { kind = "fortune" }
    end

    return nil, nil
end

-- FU-130: Full Classic + WoW: Forever 1.60.1 Reputation Turn-In Detector
local function IsExcludedEverydayMatForRep(numID, lowName)
    if numID and REP_EXCLUDED_EVERYDAY_MAT_IDS[numID] then return true end
    if lowName ~= "" and REP_EXCLUDED_EVERYDAY_MAT_NAMES[lowName] then return true end
    return false
end

local function ResolveFactionSpecificRepFields(rec)
    if type(rec) ~= "table" then return nil, nil end
    local fac = nil
    if type(UnitFactionGroup) == "function" then
        local okF, f = pcall(UnitFactionGroup, "player")
        if okF and type(f) == "string" then fac = f end
    end
    if fac == "Alliance" then
        return rec.tagA or rec.tag, rec.detailA or rec.detail
    elseif fac == "Horde" then
        return rec.tagH or rec.tag, rec.detailH or rec.detail
    end
    return rec.tag, rec.detail
end

local function ResolveRepTurnInByIDOrName(itemLink, numID, meta)
    local rawName = (type(meta) == "table" and meta.name)
        or (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink))
        or ""
    local lowName = string.lower((C and C.Trim and C.Trim(tostring(rawName or ""))) or tostring(rawName or ""))
    if IsExcludedEverydayMatForRep(numID, lowName) then
        return nil, nil
    end

    local byID = numID and REP_TURNINS_BY_ID[numID] or nil
    if type(byID) == "table" then
        return ResolveFactionSpecificRepFields(byID)
    end

    if lowName ~= "" then
        local byName = REP_TURNINS_BY_NAME[lowName]
        if type(byName) == "table" then
            return ResolveFactionSpecificRepFields(byName)
        end
        if string.sub(lowName, 1, 17) == "craftsman's writ:" then
            return "WRIT REP", "ACA [A] / Durotar Supply & Logistics [H] Craftsman's Writ (+175/+225/+300 Rep on delivery)"
        end
        if string.sub(lowName, 1, 19) == "craftsman's writ - " then
            return "AD REP", "Argent Dawn Craftsman's Writ: 1x -> +50 Rep + Insignia (Packmaster Stonebruiser, Light's Hope Chapel)"
        end
        if string.sub(lowName, 1, 19) == "punctured voodoo do" then
            return "ZG REP", "Zandalar Tribe Enchant & +100 Rep Turn-In (Zanza the Restless, Zul'Gurub)"
        end
        if string.find(lowName, "hakkari bijou", 1, true) then
            return "ZG REP", "Zandalar Tribe Rep Turn-In: Destroy at Altar of Zanza -> +75 Rep + Honor Token (Yojamba Isle 14.5, 15.8)"
        end
    end

    return nil, nil
end

local function ExtractRepTurnInFromTooltipLines(numID, meta, lines)
    if type(meta) ~= "table" or meta.isEquipGear or type(lines) ~= "table" then return nil, nil end
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    local containerClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
    local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    local quiverClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11
    if meta.classID == weaponClassID or meta.classID == armorClassID
        or meta.classID == containerClassID or meta.classID == tradeGoodsClassID
        or meta.classID == recipeClassID or meta.classID == quiverClassID
        or meta.itemType == "Trade Goods" or meta.itemType == "Recipe" then
        return nil, nil
    end
    local lowName = string.lower((C and C.Trim and C.Trim(tostring(meta.name or ""))) or tostring(meta.name or ""))
    if IsExcludedEverydayMatForRep(numID, lowName) then
        return nil, nil
    end
    if string.find(lowName, "potion", 1, true)
        or string.find(lowName, "elixir", 1, true)
        or string.find(lowName, "flask of ", 1, true)
        or string.find(lowName, "scroll of ", 1, true)
        or string.find(lowName, "tabard", 1, true) then
        return nil, nil
    end

    for _, rec in ipairs(lines) do
        if (rec.index or 0) >= 2 and type(rec.text) == "string" and rec.text ~= "" then
            local low = string.lower((C and C.Trim and C.Trim(rec.text)) or rec.text)
            -- Never false-match vendor standing requirement lines like "Requires Timbermaw Hold - Friendly"
            if string.sub(low, 1, 8) ~= "requires" then
                if string.find(low, "to earn their trust", 1, true)
                    or string.find(low, "earn their trust", 1, true)
                    or string.find(low, "increase your faction", 1, true)
                    or string.find(low, "increase your reputation", 1, true)
                    or string.find(low, "increases your reputation", 1, true)
                    or string.find(low, "grants reputation with", 1, true)
                    or (string.find(low, "grants ", 1, true) and string.find(low, " reputation with ", 1, true))
                    or (string.find(low, "turn in", 1, true) and string.find(low, "reputation", 1, true))
                    or (string.find(low, "exchange", 1, true) and string.find(low, "reputation with", 1, true)) then
                    return "REP", "Reputation Turn-In Item"
                end
            end
        end
    end
    return nil, nil
end

local function BuildDarkmoonTooltipDetail(dmfInfo)
    if type(dmfInfo) ~= "table" then return "Darkmoon Faire Protected Item" end
    if dmfInfo.kind == "rep" then
        local tWord = (tonumber(dmfInfo.tickets) == 1) and "Ticket" or "Tickets"
        return string.format("Darkmoon %s Turn-In: %dx -> +%d DMF Rep & %d %s (%s)",
            tostring(dmfInfo.group or "Rep"),
            tonumber(dmfInfo.batch) or 1,
            tonumber(dmfInfo.rep) or 50,
            tonumber(dmfInfo.tickets) or 1,
            tWord,
            tostring(dmfInfo.npc or "Darkmoon Faire"))
    elseif dmfInfo.kind == "ticket" then
        return "Darkmoon Faire Prize Currency"
    elseif dmfInfo.kind == "card" then
        if dmfInfo.suite then
            return string.format("Darkmoon Card (%s Suite — Combine Ace-Eight into Deck)", tostring(dmfInfo.suite))
        end
        return "Darkmoon Card (Combine Ace-Eight into Deck)"
    elseif dmfInfo.kind == "deck" then
        return dmfInfo.desc and ("Darkmoon Deck — " .. tostring(dmfInfo.desc)) or "Completed Darkmoon Deck — Turn in at Darkmoon Faire"
    elseif dmfInfo.kind == "fortune" then
        return "Sayge's Darkmoon Faire Fortune"
    end
    return "Darkmoon Faire Item"
end

-- Returns: tagString (or nil), source, sig, category, detailTextOpt
function SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot, gbankTab, gbankSlot)
    local db = EnsureSpecialtyDB()
    if (not itemLink or itemLink == "") and gbankTab ~= nil and gbankSlot ~= nil and type(GetGuildBankItemLink) == "function" then
        local okG, gLink = pcall(GetGuildBankItemLink, gbankTab, gbankSlot)
        if okG and type(gLink) == "string" and gLink ~= "" then itemLink = gLink end
    end
    if (not itemLink or itemLink == "") and bag ~= nil and slot ~= nil and C and C.GetContainerItemLink then
        itemLink = C.GetContainerItemLink(bag, slot)
    end
    if (not itemLink or itemLink == "") and invSlot ~= nil and type(GetInventoryItemLink) == "function" then
        local okL, eqLink = pcall(GetInventoryItemLink, "player", invSlot)
        if okL and type(eqLink) == "string" then itemLink = eqLink end
    end
    local numID, enchantID, _, sig = SGG:ParseLinkParts(itemLink, itemID)
    if not sig or not numID then
        return nil, nil, nil, nil, nil
    end

    -- 1. Custom User Tag always takes highest priority
    local customRec = db.specialtyItemTags[sig]
    if type(customRec) == "table" and type(customRec.tag) == "string" and customRec.tag ~= "" then
        return customRec.tag, "custom", sig, "custom", "Custom User Tag"
    elseif type(customRec) == "string" and customRec ~= "" then
        return customRec, "custom", sig, "custom", "Custom User Tag"
    end

    -- 2. User explicit opt-out ([Unprotect Item])
    if db.specialtyItemIgnored[sig] == true then
        return nil, nil, sig, nil, nil
    end

    local profEnabled = SGG:IsProfessionsEnabled()

    -- 3A. O(1) Hyperlink Profession enchantID lookup (+2/+5 Herb, +2/+5 Fish, +2/+5 Mine, +5 Skin)
    if profEnabled and enchantID and enchantID > 0 and PROF_ENCHANT_ID_TAGS[enchantID] then
        return PROF_ENCHANT_ID_TAGS[enchantID], "auto", sig, "prof", "Auto Profession Enchant"
    end

    -- 3B. Known Permanent Bag Tools (Flint and Tinder, Thieves' Tools, Rods, Stones, Picks, Hammers, Spanners, Poles & Gear)
    if profEnabled and KNOWN_PROF_GEAR_BY_ID[numID] then
        local toolMeta = KNOWN_PROF_TOOL_META_BY_ID[numID]
        return KNOWN_PROF_GEAR_BY_ID[numID], "auto", sig, "prof", (toolMeta and toolMeta.detail) or "Auto Profession Gear"
    end

    local meta = GetNormalizedItemMetadata(itemLink, numID)
    if profEnabled then
        local rawToolName = (type(meta) == "table" and meta.name)
            or (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink))
            or ""
        local lowToolName = string.lower((C and C.Trim and C.Trim(tostring(rawToolName or ""))) or tostring(rawToolName or ""))
        local byToolName = (lowToolName ~= "") and KNOWN_PROF_TOOL_META_BY_NAME[lowToolName] or nil
        if type(byToolName) == "table" then
            return byToolName.tag, "auto", sig, "prof", byToolName.detail or "Auto Profession Gear"
        end
    end

    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    if profEnabled and meta.classID == weaponClassID and (meta.subClassID == 20 or string.lower(tostring(meta.itemSubType or "")) == "fishing poles") then
        local lines = ReadItemTooltipTextLines(bag, slot, invSlot, itemLink, gbankTab, gbankSlot)
        local tipTag = ExtractProfessionBonusFromTooltipLines(lines)
        return tipTag or "Fish", "auto", sig, "prof", "Auto Fishing Pole"
    end

    -- 3C. Darkmoon Faire & Darkmoon Rep Turn-Ins (O(1) ID lookup + dynamic Forever card/deck/fortune fallback)
    if SGG:IsDarkmoonEnabled() then
        local dmfTag, dmfInfo = ResolveDarkmoonSpecialty(bag, slot, invSlot, itemLink, numID, meta, nil, gbankTab, gbankSlot)
        if dmfTag then
            return dmfTag, "auto_dmf", sig, "darkmoon", BuildDarkmoonTooltipDetail(dmfInfo)
        end
    end

    -- 3C2. Classic + WoW: Forever 1.60.1 Reputation Turn-In Items (O(1) ID & exact/prefix name lookup)
    local repEnabled = SGG:IsRepTurnInsEnabled()
    if repEnabled then
        local repTag, repDetail = ResolveRepTurnInByIDOrName(itemLink, numID, meta)
        if repTag then
            return repTag, "auto_rep", sig, "rep_turnin", repDetail
        end
    end

    -- 3D. Unified Bind-on-Pickup Recipes (bag, personal bank, guild bank, or hyperlink)
    if SGG:IsBoPRecipesEnabled() then
        local bopTag, bopInfo = ResolveBoPRecipeSpecialty(bag, slot, invSlot, itemLink, numID, meta, nil, gbankTab, gbankSlot)
        if bopTag then
            return bopTag, "auto_bop", sig, "bop_recipe", BuildBoPRecipeTooltipStatus(bopInfo)
        end
    end

    local speedEnabled = SGG:IsSpeedBonusesEnabled()
    local aquaticEnabled = SGG:IsAquaticEnabled()
    local useEnabled = SGG:IsSpecialUseEnabled()

    -- 3E. O(1) Speed, Aquatic & Special-Use Known IDs / Enchant IDs
    if speedEnabled then
        if enchantID and enchantID > 0 and SPEED_ENCHANT_ID_TAGS[enchantID] then
            return SPEED_ENCHANT_ID_TAGS[enchantID], "auto_speed", sig, "speed", "Auto Speed Enchant"
        end
        if KNOWN_SPEED_GEAR_BY_ID[numID] then
            return KNOWN_SPEED_GEAR_BY_ID[numID], "auto_speed", sig, "speed", "Auto Speed Gear"
        end
    end
    if aquaticEnabled and KNOWN_AQUATIC_GEAR_BY_ID[numID] then
        return KNOWN_AQUATIC_GEAR_BY_ID[numID], "auto_aquatic", sig, "aquatic", "Auto Water / Swim Utility"
    end
    if useEnabled and KNOWN_SPECIAL_USE_BY_ID[numID] then
        return KNOWN_SPECIAL_USE_BY_ID[numID], "auto_use", sig, "use", "Auto Special-Use Utility"
    end

    -- 3F. Cached Tooltip Line Scan for Wearable Gear, Reusable Gadgets & Custom Forever Quest/Misc Rep Tokens
    local lines = nil
    local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
    local miscClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Miscellaneous) or 15
    if not meta.isEquipGear then
        local consumableClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
        local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
        if meta.classID == consumableClassID or meta.itemType == "Consumable"
            or meta.classID == tradeGoodsClassID or meta.itemType == "Trade Goods" then
            return nil, nil, sig, nil, nil
        end
        local canScanRepToken = repEnabled and (meta.classID == questClassID or meta.classID == miscClassID or meta.classID == nil)
        if (meta.maxStack and meta.maxStack > 1) and (not canScanRepToken) then
            return nil, nil, sig, nil, nil
        end
        local cachedNonEquip = SGG.autoTagCache[sig]
        if cachedNonEquip == nil then
            lines = ReadItemTooltipTextLines(bag, slot, invSlot, itemLink, gbankTab, gbankSlot)
            if #lines > 0 then
                local dmfTipTag, dmfTipInfo = ResolveDarkmoonSpecialty(bag, slot, invSlot, itemLink, numID, meta, lines, gbankTab, gbankSlot)
                local repTipTag, repTipDetail = ExtractRepTurnInFromTooltipLines(numID, meta, lines)
                local utilOk = IsEligibleForUtilityScan(meta, lines)
                cachedNonEquip = {
                    profTag    = false,
                    aquaticTag = (utilOk and ExtractAquaticFromTooltipLines(lines)) or false,
                    speedTag   = false,
                    useTag     = (utilOk and ExtractSpecialUseFromTooltipLines(lines)) or false,
                    dmfTag     = dmfTipTag or false,
                    dmfDetail  = (dmfTipTag and BuildDarkmoonTooltipDetail(dmfTipInfo)) or nil,
                    repTag     = repTipTag or false,
                    repDetail  = repTipDetail or nil,
                }
                SGG.autoTagCache[sig] = cachedNonEquip
            end
        end
        if type(cachedNonEquip) == "table" then
            if SGG:IsDarkmoonEnabled() and cachedNonEquip.dmfTag then
                return cachedNonEquip.dmfTag, "auto_dmf", sig, "darkmoon", cachedNonEquip.dmfDetail
            end
            if repEnabled and cachedNonEquip.repTag then
                return cachedNonEquip.repTag, "auto_rep", sig, "rep_turnin", cachedNonEquip.repDetail
            end
            if aquaticEnabled and cachedNonEquip.aquaticTag then
                return cachedNonEquip.aquaticTag, "auto_aquatic", sig, "aquatic", "Auto Water / Swim Utility"
            end
            if useEnabled and cachedNonEquip.useTag then
                return cachedNonEquip.useTag, "auto_use", sig, "use", "Auto Special-Use Utility"
            end
        end
        return nil, nil, sig, nil, nil
    end

    local cached = SGG.autoTagCache[sig]
    if cached == nil then
        lines = lines or ReadItemTooltipTextLines(bag, slot, invSlot, itemLink, gbankTab, gbankSlot)
        if #lines > 0 then
            -- Custom Forever Darkmoon card/deck tooltip check on equippable/misc items too
            local dmfTipTag, dmfTipInfo = ResolveDarkmoonSpecialty(bag, slot, invSlot, itemLink, numID, meta, lines, gbankTab, gbankSlot)
            cached = {
                profTag    = (meta.isEquipGear and ExtractProfessionBonusFromTooltipLines(lines)) or false,
                aquaticTag = ExtractAquaticFromTooltipLines(lines) or false,
                speedTag   = (meta.isEquipGear and ExtractSpeedBonusFromTooltipLines(lines)) or false,
                useTag     = ExtractSpecialUseFromTooltipLines(lines) or false,
                dmfTag     = dmfTipTag or false,
                dmfDetail  = (dmfTipTag and BuildDarkmoonTooltipDetail(dmfTipInfo)) or nil,
            }
            SGG.autoTagCache[sig] = cached
        end
    end

    if type(cached) == "table" then
        if SGG:IsDarkmoonEnabled() and cached.dmfTag then
            return cached.dmfTag, "auto_dmf", sig, "darkmoon", cached.dmfDetail
        end
        if profEnabled and cached.profTag then
            return cached.profTag, "auto", sig, "prof", "Auto Profession Bonus"
        end
        if aquaticEnabled and cached.aquaticTag then
            return cached.aquaticTag, "auto_aquatic", sig, "aquatic", "Auto Water / Swim Utility"
        end
        if speedEnabled and cached.speedTag then
            return cached.speedTag, "auto_speed", sig, "speed", "Auto Speed Bonus"
        end
        if useEnabled and cached.useTag then
            return cached.useTag, "auto_use", sig, "use", "Auto Special-Use Utility"
        end
    end

    return nil, nil, sig, nil, nil
end

-- Helper queried by MailRouter.lua, GuildBankSorter.lua, BagRouter.lua & bag/merchant/disenchant/delete guards
function SGG:IsItemProtected(bag, slot, itemLink, itemID, invSlot, gbankTab, gbankSlot)
    if not SGG:IsEnabled() then return false, nil, nil, nil, nil end
    local tag, src, sig, cat, detail = SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot, gbankTab, gbankSlot)
    if tag and tag ~= "" then
        return true, tag, src, sig, cat, detail
    end
    return false, nil, nil, sig, nil, nil
end

-- Helper specifically for grey-junk / auto-sell / Guild Bank trash immunity (O(1) fast-path!)
function SGG:IsDarkmoonProtectedItem(itemLink, itemID)
    if not SGG:IsEnabled() or not SGG:IsDarkmoonEnabled() then return false end
    local numID = tonumber(itemID) or (itemLink and C and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil
    if numID and (DARKMOON_REP_TURNINS_BY_ID[numID] or DARKMOON_CARDS_BY_ID[numID] or DARKMOON_DECKS_BY_ID[numID] or DARKMOON_OTHER_BY_ID[numID]) then
        return true
    end
    local dmfTag = ResolveDarkmoonSpecialty(nil, nil, nil, itemLink, numID, nil, nil, nil, nil)
    return dmfTag ~= nil
end

-- FU-130: O(1) fast-path helper for Reputation Turn-In classification & Grey/Guild Bank Trash immunity
function SGG:IsRepTurnInProtectedItem(itemLink, itemID)
    if not SGG:IsEnabled() or not SGG:IsRepTurnInsEnabled() then return false end
    local numID = tonumber(itemID) or (itemLink and C and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil
    if numID and REP_TURNINS_BY_ID[numID] then
        return true
    end
    local repTag = ResolveRepTurnInByIDOrName(itemLink, numID, nil)
    return repTag ~= nil
end

-- ============================================================
-- STATIC POPUP CONFIRMATIONS (SELL, DISENCHANT, DELETE & BUYBACK RESCUE)
-- ============================================================

if type(StaticPopupDialogs) == "table" then
    StaticPopupDialogs["WOWENGINE_CONFIRM_SPECIALTY_SELL"] = {
        text = "|cffffb300[Specialty Item Protected]|r\n\n|cffffd100%s|r  |cff10b981[%s]|r\n\nThis item has a |cff10b981WOWEngine Specialty Tag|r and is protected from accidental vendor sale.\n\nUnlock this item for this merchant visit so you can sell it manually?",
        button1 = "Unlock to Sell",
        button2 = _G.CANCEL or "Cancel",
        OnAccept = function(_, data)
            if type(data) == "table" and data.sig then
                SGG.unlockedSellKeys[data.sig] = true
                if NS and NS.Print then
                    NS:Print(string.format("|cffffd100Specialty Guard Unlocked:|r %s |cff10b981[%s]|r unlocked for this merchant visit — right-click again to sell manually.",
                        tostring(data.name or "Item"), tostring(data.tag or "Specialty")))
                end
                SGG:RefreshAllVisibleBags()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    StaticPopupDialogs["WOWENGINE_CONFIRM_SPECIALTY_DISENCHANT"] = {
        text = "|cffff4444[Specialty Item — Disenchant Warning]|r\n\n|cffffd100%s|r  |cff10b981[%s]|r\n\nThis item has a |cff10b981WOWEngine Specialty Tag|r! Disenchanting will destroy it permanently.\n\nUnlock this item for this session so you can cast Disenchant on it manually?",
        button1 = "Unlock to Disenchant",
        button2 = "Keep Protected",
        OnAccept = function(_, data)
            if type(data) == "table" and data.sig then
                SGG.unlockedDisenchantKeys[data.sig] = true
                if NS and NS.Print then
                    NS:Print(string.format("|cffffd100Specialty Disenchant Unlocked:|r %s |cff10b981[%s]|r unlocked for this session — cast Disenchant and click it again.",
                        tostring(data.name or "Item"), tostring(data.tag or "Specialty")))
                end
                SGG:RefreshAllVisibleBags()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    StaticPopupDialogs["WOWENGINE_CONFIRM_SPECIALTY_DELETE"] = {
        text = "|cffff4444[Specialty Item — Delete Blocked!]|r\n\n|cffffd100%s|r  |cff10b981[%s]|r\n\nThis protected item was returned safely to your bag!\n\nUnlock delete protection for this item this session so you can drag-delete it manually?",
        button1 = "Unlock to Delete",
        button2 = "Keep Protected",
        OnAccept = function(_, data)
            if type(data) == "table" and data.sig then
                SGG.unlockedDeleteKeys[data.sig] = true
                if NS and NS.Print then
                    NS:Print(string.format("|cffffd100Specialty Delete Unlocked:|r %s |cff10b981[%s]|r unlocked for this session — drag out of your bag again to delete manually.",
                        tostring(data.name or "Item"), tostring(data.tag or "Specialty")))
                end
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    StaticPopupDialogs["WOWENGINE_RESCUE_SOLD_SPECIALTY_ITEM"] = {
        text = "|cffff4444[Protected Specialty Item Sold!]|r\n\n|cffffd100%s|r  |cff10b981[%s]|r\n\nwas just sold to this vendor! Click |cff00ff88Buy Back Now|r to recover it immediately.",
        button1 = "Buy Back Now",
        button2 = "Leave Sold",
        OnAccept = function(_, data)
            if type(data) == "table" and tonumber(data.buybackIndex) and type(BuybackItem) == "function" then
                pcall(BuybackItem, tonumber(data.buybackIndex))
                if NS and NS.Print then
                    NS:Print(string.format("|cff00ff88Bought back protected specialty item:|r %s |cff10b981[%s]|r!",
                        tostring(data.name or "Item"), tostring(data.tag or "Specialty")))
                end
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

-- ============================================================
-- PASSIVE BAG BADGES + COMBAT-SAFE UIPARENT CONFIRMATION OVERLAYS
-- ============================================================

function SGG:IsMerchantGuardActive()
    if not SGG:IsEnabled() then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    return SGG.isMerchantOpen or SafeIsShown(_G.MerchantFrame)
end

function SGG:IsDisenchantGuardActive()
    if not SGG:IsEnabled() then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if not SGG._deCastArmed then return false end
    if type(SpellIsTargeting) == "function" and not SpellIsTargeting() then
        return false
    end
    return true
end

function SGG:HideAllGuardOverlays()
    for btn, guard in pairs(SGG.activeGuardsByBtn) do
        if guard and guard.Hide then
            guard:Hide()
        end
        SGG.activeGuardsByBtn[btn] = nil
    end
    for _, guard in ipairs(SGG.guardPool) do
        if guard and guard.Hide then
            guard:Hide()
        end
    end
end

local function FormatTagColorHex(tag, src, cat)
    local low = string.lower(tostring(tag or ""))
    if src == "custom" or cat == "custom" then return "|cff34d399", 0.20, 0.83, 0.60 end
    if cat == "bop_recipe" or string.sub(low, 1, 3) == "bop" then return "|cffff6b6b", 1.00, 0.42, 0.42 end
    if cat == "darkmoon" or string.sub(low, 1, 3) == "dmf" then return "|cffe879f9", 0.91, 0.47, 0.98 end
    if cat == "rep_turnin" or low == "rep" or low == "aca/dsl" or string.sub(low, -4) == " rep" then
        return "|cfffbbf24", 0.98, 0.75, 0.14
    end
    if cat == "aquatic" or low == "wwalk" or low == "breath" or string.sub(low, 1, 4) == "swim" then
        return "|cff38bdf8", 0.22, 0.74, 0.97
    end
    if cat == "use" or low == "port" or low == "fall" or low == "stealth" or low == "gadget" then
        return "|cffa78bfa", 0.65, 0.55, 0.98
    end
    if low == "camp" or low == "flint" then return "|cfff97316", 0.98, 0.45, 0.09 end
    if string.sub(low, 1, 4) == "herb" then return "|cff10b981", 0.06, 0.73, 0.51 end
    if string.sub(low, 1, 4) == "fish" then return "|cff38bdf8", 0.22, 0.74, 0.97 end
    if string.sub(low, 1, 4) == "mine" then return "|cfff59e0b", 0.96, 0.62, 0.04 end
    if string.sub(low, 1, 4) == "skin" then return "|cfffb923c", 0.98, 0.57, 0.24 end
    if string.sub(low, 1, 4) == "ench" then return "|cffc084fc", 0.75, 0.52, 0.99 end
    if string.sub(low, 1, 4) == "ride" then return "|cfffacc15", 0.98, 0.80, 0.08 end
    if string.sub(low, 1, 5) == "speed" then return "|cff22d3ee", 0.13, 0.83, 0.93 end
    return "|cff10b981", 0.06, 0.73, 0.51
end

local function GetOrCreatePassiveSpecialtyBadge(itemBtn)
    if itemBtn._wowEngineSpecialtyBadge then
        return itemBtn._wowEngineSpecialtyBadge
    end
    local badge = CreateFrame("Frame", nil, itemBtn)
    badge:SetSize(34, 12)
    badge:SetPoint("TOPRIGHT", itemBtn, "TOPRIGHT", -1, -1)
    if badge.EnableMouse then badge:EnableMouse(false) end
    if badge.SetFrameLevel and itemBtn.GetFrameLevel then
        pcall(badge.SetFrameLevel, badge, (itemBtn:GetFrameLevel() or 10) + 9)
    end
    -- 1px color-matched slot perimeter accent border around the 37x37 slot button (auto-shows/hides with badge!)
    local slotTop = badge:CreateTexture(nil, "OVERLAY")
    slotTop:SetPoint("TOPLEFT", itemBtn, "TOPLEFT", 0, 0)
    slotTop:SetPoint("TOPRIGHT", itemBtn, "TOPRIGHT", 0, 0)
    slotTop:SetHeight(1)
    local slotBottom = badge:CreateTexture(nil, "OVERLAY")
    slotBottom:SetPoint("BOTTOMLEFT", itemBtn, "BOTTOMLEFT", 0, 0)
    slotBottom:SetPoint("BOTTOMRIGHT", itemBtn, "BOTTOMRIGHT", 0, 0)
    slotBottom:SetHeight(1)
    local slotLeft = badge:CreateTexture(nil, "OVERLAY")
    slotLeft:SetPoint("TOPLEFT", itemBtn, "TOPLEFT", 0, -1)
    slotLeft:SetPoint("BOTTOMLEFT", itemBtn, "BOTTOMLEFT", 0, 1)
    slotLeft:SetWidth(1)
    local slotRight = badge:CreateTexture(nil, "OVERLAY")
    slotRight:SetPoint("TOPRIGHT", itemBtn, "TOPRIGHT", 0, -1)
    slotRight:SetPoint("BOTTOMRIGHT", itemBtn, "BOTTOMRIGHT", 0, 1)
    slotRight:SetWidth(1)

    local border = badge:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", badge, "TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", 1, -1)
    if border.SetColorTexture then
        border:SetColorTexture(0.06, 0.73, 0.51, 0.75)
    end
    local bg = badge:CreateTexture(nil, "ARTWORK")
    bg:SetAllPoints(badge)
    if bg.SetColorTexture then
        bg:SetColorTexture(0.03, 0.08, 0.14, 0.92)
    end
    local txt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetAllPoints(badge)
    txt:SetJustifyH("CENTER")
    txt:SetJustifyV("MIDDLE")
    LockSingleLineFS(txt)
    if txt.SetFont then
        local fp = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        pcall(txt.SetFont, txt, fp, 8, "OUTLINE")
    end
    badge.slotEdges = { slotTop, slotBottom, slotLeft, slotRight }
    badge.border = border
    badge.bg = bg
    badge.txt = txt
    badge:Hide()
    itemBtn._wowEngineSpecialtyBadge = badge
    return badge
end

local function AcquireUIParentGuardOverlay(itemBtn)
    local guard = SGG.activeGuardsByBtn[itemBtn]
    if not guard then
        for _, cand in ipairs(SGG.guardPool) do
            if not cand._inUse then
                guard = cand
                break
            end
        end
        if not guard then
            -- Strictly parented to UIParent (NEVER child of ContainerFrameItemButton -> ZERO secure container taint!)
            guard = CreateFrame("Button", nil, UIParent)
            guard:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local hl = guard:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(guard)
            if hl.SetColorTexture then
                hl:SetColorTexture(0.06, 0.85, 0.55, 0.24)
            end

            guard:SetScript("OnEnter", function(self)
                if not GameTooltip or not self._targetBtn then return end
                GameTooltip:SetOwner(self._targetBtn, "ANCHOR_RIGHT")
                if self._bagID ~= nil and self._slotID ~= nil and type(GameTooltip.SetBagItem) == "function" then
                    pcall(GameTooltip.SetBagItem, GameTooltip, self._bagID, self._slotID)
                elseif self._itemLink and type(GameTooltip.SetHyperlink) == "function" then
                    pcall(GameTooltip.SetHyperlink, GameTooltip, self._itemLink)
                end
                GameTooltip:Show()
            end)
            guard:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            guard:SetScript("OnClick", function(self)
                if InCombatLockdown and InCombatLockdown() then
                    self:Hide()
                    return
                end
                local link = self._itemLink
                if IsControlKeyDown and IsControlKeyDown() and IsAltKeyDown and IsAltKeyDown() then
                    SGG:OpenTagDialog(link, self._itemID, self._itemName)
                    return
                end
                if IsModifiedClick and IsModifiedClick("CHATLINK") and link and ChatEdit_InsertLink then
                    pcall(ChatEdit_InsertLink, link)
                    return
                end

                local data = {
                    sig = self._sig,
                    tag = self._tag,
                    name = self._itemName or "Specialty Item",
                    link = link,
                    bag = self._bagID,
                    slot = self._slotID,
                }

                if SGG:IsDisenchantGuardActive() then
                    if type(StaticPopup_Show) == "function" then
                        StaticPopup_Show("WOWENGINE_CONFIRM_SPECIALTY_DISENCHANT", tostring(data.name), tostring(data.tag), data)
                    end
                    return
                end

                if SGG:IsMerchantGuardActive() then
                    if type(StaticPopup_Show) == "function" then
                        StaticPopup_Show("WOWENGINE_CONFIRM_SPECIALTY_SELL", tostring(data.name), tostring(data.tag), data)
                    end
                    return
                end

                self:Hide()
            end)

            table.insert(SGG.guardPool, guard)
        end
        guard._inUse = true
        SGG.activeGuardsByBtn[itemBtn] = guard
    end

    guard:ClearAllPoints()
    guard:SetAllPoints(itemBtn)
    if itemBtn.GetFrameStrata and guard.SetFrameStrata then
        local okS, st = pcall(itemBtn.GetFrameStrata, itemBtn)
        if okS and type(st) == "string" and st ~= "" then
            pcall(guard.SetFrameStrata, guard, st)
        end
    end
    if itemBtn.GetFrameLevel and guard.SetFrameLevel then
        local okL, lvl = pcall(itemBtn.GetFrameLevel, itemBtn)
        if okL and type(lvl) == "number" then
            pcall(guard.SetFrameLevel, guard, lvl + 15)
        end
    end
    return guard
end

local function ReleaseGuardForBtn(itemBtn)
    local g = SGG.activeGuardsByBtn[itemBtn]
    if g then
        g._inUse = false
        g._targetBtn = nil
        g:Hide()
        SGG.activeGuardsByBtn[itemBtn] = nil
    end
end

local function RenderPassiveSpecialtyBadge(itemBtn, tag, src, cat)
    local badge = GetOrCreatePassiveSpecialtyBadge(itemBtn)
    local shortDisp = string.sub(tag, 1, 8)
    local w = math.max(24, math.min(35, math.floor(#shortDisp * 4.1 + 4)))
    badge:SetWidth(w)
    local hex, br, bgc, bb = FormatTagColorHex(tag, src, cat)
    if badge.border and badge.border.SetColorTexture then
        badge.border:SetColorTexture(br, bgc, bb, 0.78)
    end
    if type(badge.slotEdges) == "table" then
        for _, edgeTex in ipairs(badge.slotEdges) do
            if edgeTex and edgeTex.SetColorTexture then
                edgeTex:SetColorTexture(br, bgc, bb, 0.72)
            end
        end
    end
    local isWoWTheme = (NS and NS.Theme and type(NS.Theme.GetMode) == "function" and NS.Theme:GetMode() == "wow")
    if badge.bg and badge.bg.SetColorTexture then
        if isWoWTheme then
            badge.bg:SetColorTexture(0.086, 0.071, 0.055, 0.94)
        else
            badge.bg:SetColorTexture(0.03, 0.08, 0.14, 0.92)
        end
    end
    badge.txt:SetText(hex .. shortDisp .. "|r")
    badge:SetAlpha(SGG:IsEnabled() and 1.0 or 0.55)
    badge:Show()
    return badge
end

local function ResolveBagAndSlotFromButton(btn, fallbackBagID)
    if type(btn) ~= "table" then return nil, nil end
    local bagID = (type(fallbackBagID) == "number") and fallbackBagID or nil
    local slotID = nil
    if type(btn.GetSlotAndBagID) == "function" then
        local okSB, s, b = pcall(btn.GetSlotAndBagID, btn)
        if okSB then
            if type(s) == "number" and s > 0 then slotID = s end
            if bagID == nil and type(b) == "number" then bagID = b end
        end
    end
    if bagID == nil and type(btn.GetBankTabID) == "function" and type(btn.GetContainerSlotID) == "function" then
        local okT, bt = pcall(btn.GetBankTabID, btn)
        local okCS, cs = pcall(btn.GetContainerSlotID, btn)
        if okT and okCS and type(bt) == "number" and type(cs) == "number" and cs > 0 then
            return bt, cs
        end
    end
    if bagID == nil and type(btn.GetBagID) == "function" then
        local okB, b = pcall(btn.GetBagID, btn)
        if okB and type(b) == "number" then bagID = b end
    end
    if bagID == nil and type(btn.bagID) == "number" then
        bagID = btn.bagID
    end
    if slotID == nil and type(btn.GetID) == "function" then
        local okS, s = pcall(btn.GetID, btn)
        if okS and type(s) == "number" and s > 0 then slotID = s end
    end
    if not slotID or slotID <= 0 then
        return nil, nil
    end
    if bagID ~= nil then
        return bagID, slotID
    end
    local parent = (type(btn.GetParent) == "function") and select(2, pcall(btn.GetParent, btn)) or nil
    if type(parent) == "table" and type(parent.GetID) == "function" then
        local okP, pb = pcall(parent.GetID, parent)
        if okP and type(pb) == "number" then
            return pb, slotID
        end
    end
    return nil, nil
end

function SGG:UpdateBagButtonSpecialty(itemBtn, fallbackBagID)
    if type(itemBtn) ~= "table" or SafeIsForbiddenFrame(itemBtn) or not SafeIsShown(itemBtn) then
        if type(itemBtn) == "table" then
            if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
            ReleaseGuardForBtn(itemBtn)
        end
        return
    end

    local bagID, slotID = ResolveBagAndSlotFromButton(itemBtn, fallbackBagID)
    if bagID == nil or slotID == nil or slotID <= 0 then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        ReleaseGuardForBtn(itemBtn)
        return
    end

    local link = C and C.GetContainerItemLink and C.GetContainerItemLink(bagID, slotID) or nil
    if not link then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        ReleaseGuardForBtn(itemBtn)
        return
    end

    local itemID = (C and C.GetContainerItemID and C.GetContainerItemID(bagID, slotID))
        or (C and C.ExtractItemID and C.ExtractItemID(link))
        or nil
    local tag, src, sig, cat = SGG:ResolveItemSpecialty(bagID, slotID, link, itemID, nil, nil, nil)

    if not tag or tag == "" then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        ReleaseGuardForBtn(itemBtn)
        return
    end

    -- 1. Render passive corner tag pill + color-matched 1px accent border (fits 37x37 bag/bank slot cleanly!)
    RenderPassiveSpecialtyBadge(itemBtn, tag, src, cat)

    -- 2. Click-intercept confirmation guard ONLY out of combat while Vendor OR Disenchant targeting is active!
    local deActive = SGG:IsDisenchantGuardActive()
    local merchActive = SGG:IsMerchantGuardActive()
    local isPlayerBag = (bagID >= 0 and bagID <= 5)

    local needGuard = false
    if isPlayerBag and SGG:IsEnabled() and not (InCombatLockdown and InCombatLockdown()) then
        if deActive and not SGG.unlockedDisenchantKeys[sig] then
            needGuard = true
        elseif merchActive and not SGG.unlockedSellKeys[sig] then
            needGuard = true
        end
    end

    if needGuard then
        local guard = AcquireUIParentGuardOverlay(itemBtn)
        guard._targetBtn = itemBtn
        guard._bagID = bagID
        guard._slotID = slotID
        guard._itemID = itemID
        guard._itemLink = link
        guard._itemName = (C and C.ExtractItemName and C.ExtractItemName(link)) or ("Item #" .. tostring(itemID or ""))
        guard._tag = tag
        guard._sig = sig
        guard:Show()
    else
        ReleaseGuardForBtn(itemBtn)
    end
end

-- FU-130: Full Visual Pill Badge & 1px Accent Border Rendering on Guild Bank Slots (7 columns x 14 buttons = 98 slots)
function SGG:UpdateGuildBankButtonSpecialty(itemBtn, tab, slot)
    if type(itemBtn) ~= "table" or SafeIsForbiddenFrame(itemBtn) or not SafeIsShown(itemBtn) then
        if type(itemBtn) == "table" and itemBtn._wowEngineSpecialtyBadge then
            itemBtn._wowEngineSpecialtyBadge:Hide()
        end
        return
    end
    local tabNum = tonumber(tab) or 1
    local slotNum = tonumber(slot)
    if not slotNum or slotNum <= 0 then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        return
    end

    -- Post-hook OnClick once per Guild Bank slot button for zero-taint Ctrl+Alt+Click custom tag editor support
    if not itemBtn._wowEngineSGGClickHooked and type(itemBtn.HookScript) == "function" then
        itemBtn._wowEngineSGGClickHooked = true
        pcall(itemBtn.HookScript, itemBtn, "OnClick", function(self)
            if InCombatLockdown and InCombatLockdown() then return end
            if IsControlKeyDown and IsControlKeyDown() and IsAltKeyDown and IsAltKeyDown() then
                local cTab = self._wowEngineGBankTab or ((type(GetCurrentGuildBankTab) == "function" and tonumber(GetCurrentGuildBankTab())) or 1)
                local cSlot = self._wowEngineGBankSlot
                if cSlot and type(GetGuildBankItemLink) == "function" then
                    local okL, gLink = pcall(GetGuildBankItemLink, cTab, cSlot)
                    if okL and type(gLink) == "string" and gLink ~= "" then
                        SGG:OpenTagDialog(gLink, nil, nil)
                    end
                end
            end
        end)
    end
    itemBtn._wowEngineGBankTab = tabNum
    itemBtn._wowEngineGBankSlot = slotNum

    local link = nil
    if type(GetGuildBankItemLink) == "function" then
        local okL, gLink = pcall(GetGuildBankItemLink, tabNum, slotNum)
        if okL and type(gLink) == "string" and gLink ~= "" and not (C and C.IsSecret and C.IsSecret(gLink)) then
            link = gLink
        end
    end
    if not link then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        return
    end

    local itemID = (C and C.ExtractItemID and C.ExtractItemID(link)) or nil
    local tag, src, _, cat = SGG:ResolveItemSpecialty(nil, nil, link, itemID, nil, tabNum, slotNum)
    if not tag or tag == "" then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        return
    end

    RenderPassiveSpecialtyBadge(itemBtn, tag, src, cat)
end

function SGG:RefreshGuildBank()
    local gb = _G.GuildBankFrame
    if type(gb) ~= "table" or SafeIsForbiddenFrame(gb) or not SafeIsShown(gb) then return end
    local curTab = 1
    if type(GetCurrentGuildBankTab) == "function" then
        local okT, t = pcall(GetCurrentGuildBankTab)
        if okT and tonumber(t) and tonumber(t) >= 1 then
            curTab = tonumber(t)
        end
    end

    local seenBtn = {}
    local cols = (type(gb.Columns) == "table") and gb.Columns or nil
    for col = 1, 7 do
        local colFrame = (cols and type(cols[col]) == "table" and cols[col]) or _G["GuildBankColumn" .. col]
        local colBtns = (type(colFrame) == "table" and type(colFrame.Buttons) == "table") and colFrame.Buttons or nil
        for btnIdx = 1, 14 do
            local slot = (col - 1) * 14 + btnIdx
            local b1 = colBtns and colBtns[btnIdx] or nil
            local b2 = _G["GuildBankColumn" .. col .. "Button" .. btnIdx]
            if type(b1) == "table" and not seenBtn[b1] then
                seenBtn[b1] = true
                pcall(SGG.UpdateGuildBankButtonSpecialty, SGG, b1, curTab, slot)
            end
            if type(b2) == "table" and not seenBtn[b2] then
                seenBtn[b2] = true
                pcall(SGG.UpdateGuildBankButtonSpecialty, SGG, b2, curTab, slot)
            end
        end
    end
end

local function RefreshContainerFrameSpecialty(cf, forcedBagID)
    if type(cf) ~= "table" or SafeIsForbiddenFrame(cf) or not SafeIsShown(cf) then return end
    local cfBagID = forcedBagID
    if cfBagID == nil and type(cf.GetID) == "function" and cf ~= _G.ContainerFrameCombinedBags and cf ~= _G.BankPanel then
        local ok, id = pcall(cf.GetID, cf)
        if ok and type(id) == "number" then cfBagID = id end
    end

    if type(cf.EnumerateValidItems) == "function" then
        local ok, iter, state, init = pcall(cf.EnumerateValidItems, cf)
        if ok and type(iter) == "function" then
            local any = false
            for _, btn in iter, state, init do
                if btn then
                    any = true
                    SGG:UpdateBagButtonSpecialty(btn, cfBagID)
                end
            end
            if any then return end
        end
    end

    if type(cf.itemButtonPool) == "table" and type(cf.itemButtonPool.EnumerateActive) == "function" then
        local ok, iter, state, init = pcall(cf.itemButtonPool.EnumerateActive, cf.itemButtonPool)
        if ok and type(iter) == "function" then
            local any = false
            for btn in iter, state, init do
                if btn then
                    any = true
                    SGG:UpdateBagButtonSpecialty(btn, cfBagID)
                end
            end
            if any then return end
        end
    end

    if type(cf.Items) == "table" and #cf.Items > 0 then
        for _, btn in ipairs(cf.Items) do
            SGG:UpdateBagButtonSpecialty(btn, cfBagID)
        end
        return
    end

    local cfName = (type(cf.GetName) == "function") and cf:GetName() or nil
    if cfName then
        local size = tonumber(cf.size) or 36
        for i = 1, math.min(size, 36) do
            local btn = _G[cfName .. "Item" .. i]
            if btn then
                SGG:UpdateBagButtonSpecialty(btn, cfBagID)
            end
        end
    end
end

function SGG:RefreshAllVisibleBags()
    if InCombatLockdown and InCombatLockdown() then
        SGG:HideAllGuardOverlays()
    else
        for btn in pairs(SGG.activeGuardsByBtn) do
            if not SafeIsShown(btn) then
                ReleaseGuardForBtn(btn)
            end
        end
    end

    local seenCF = {}
    local maxCF = math.max(16, tonumber(_G.NUM_CONTAINER_FRAMES) or 16)
    for i = 1, maxCF do
        local cf = _G["ContainerFrame" .. i]
        if cf and not seenCF[cf] and SafeIsShown(cf) then
            seenCF[cf] = true
            pcall(RefreshContainerFrameSpecialty, cf, nil)
        end
    end
    if type(_G.ContainerFrameContainer) == "table" and type(_G.ContainerFrameContainer.ContainerFrames) == "table" then
        for _, cf in ipairs(_G.ContainerFrameContainer.ContainerFrames) do
            if cf and not seenCF[cf] and SafeIsShown(cf) then
                seenCF[cf] = true
                pcall(RefreshContainerFrameSpecialty, cf, nil)
            end
        end
    end
    if _G.ContainerFrameCombinedBags and SafeIsShown(_G.ContainerFrameCombinedBags) then
        pcall(RefreshContainerFrameSpecialty, _G.ContainerFrameCombinedBags, nil)
    end
    -- Personal Bank 48-Slot Vault (BankFrame / BankSlotsFrame / BankFrameItem1..48, bagID = -1)
    if _G.BankFrame and SafeIsShown(_G.BankFrame) then
        local baseBankID = (Enum and Enum.BagIndex and tonumber(Enum.BagIndex.Bank)) or tonumber(_G.BANK_CONTAINER) or -1
        for slot = 1, 48 do
            local bBtn = _G["BankFrameItem" .. slot] or (_G.BankSlotsFrame and _G.BankSlotsFrame["Item" .. slot])
            if bBtn and SafeIsShown(bBtn) then
                pcall(SGG.UpdateBagButtonSpecialty, SGG, bBtn, baseBankID)
            end
        end
    end
    -- Modern Personal BankPanel (if present on Interface 16001)
    if _G.BankPanel and SafeIsShown(_G.BankPanel) then
        pcall(RefreshContainerFrameSpecialty, _G.BankPanel, nil)
    end
    -- Guild Bank (Blizzard_GuildBankUI / GuildBankFrame — all 98 slots across 7 columns x 14 buttons)
    if _G.GuildBankFrame and SafeIsShown(_G.GuildBankFrame) then
        pcall(SGG.RefreshGuildBank, SGG)
    end
    -- Open Merchant Slots (non-BoP-recipe Specialty items on MerchantItem1..12ItemButton)
    if _G.MerchantFrame and SafeIsShown(_G.MerchantFrame) then
        pcall(SGG.RefreshMerchantSlots, SGG)
    end
end

function SGG:RefreshMerchantSlots()
    local mf = _G.MerchantFrame
    if type(mf) ~= "table" or SafeIsForbiddenFrame(mf) or not SafeIsShown(mf) then return end
    if type(GetMerchantItemLink) ~= "function" then return end
    local perPage = tonumber(_G.MERCHANT_ITEMS_PER_PAGE) or 10
    local page = (tonumber(mf.page) and tonumber(mf.page) >= 1) and tonumber(mf.page) or 1
    local selectedTab = tonumber(mf.selectedTab) or 1
    local VRA = NS and NS.VendorRecipeAlert
    for btnIdx = 1, math.max(12, perPage) do
        local mBtn = _G["MerchantItem" .. btnIdx .. "ItemButton"]
        if type(mBtn) == "table" then
            local vraOv = (type(VRA) == "table" and type(VRA.merchantBoPOverlays) == "table") and VRA.merchantBoPOverlays[btnIdx] or nil
            local vraBadgeShown = (type(vraOv) == "table" and vraOv.badge and SafeIsShown(vraOv.badge))
            if selectedTab ~= 1 or btnIdx > perPage or vraBadgeShown or not SafeIsShown(mBtn) then
                if mBtn._wowEngineSpecialtyBadge then mBtn._wowEngineSpecialtyBadge:Hide() end
            else
                local mSlot = (page - 1) * perPage + btnIdx
                local okL, mLink = pcall(GetMerchantItemLink, mSlot)
                if okL and type(mLink) == "string" and mLink ~= "" then
                    local itemID = (C and C.ExtractItemID and C.ExtractItemID(mLink)) or nil
                    local tag, src, _, cat = SGG:ResolveItemSpecialty(nil, nil, mLink, itemID, nil, nil, nil)
                    if tag and tag ~= "" and cat ~= "bop_recipe" then
                        RenderPassiveSpecialtyBadge(mBtn, tag, src, cat)
                    elseif mBtn._wowEngineSpecialtyBadge then
                        mBtn._wowEngineSpecialtyBadge:Hide()
                    end
                elseif mBtn._wowEngineSpecialtyBadge then
                    mBtn._wowEngineSpecialtyBadge:Hide()
                end
            end
        end
    end
end

function SGG:ScheduleRefresh()
    if SGG._refreshPending then return end
    SGG._refreshPending = true
    local function run()
        SGG._refreshPending = false
        SGG:RefreshAllVisibleBags()
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.05, run)
    else
        run()
    end
end

-- ============================================================
-- ZERO-TAINT DELETE PROTECTION, BUYBACK RESCUE & TOOLTIP POST-CALL
-- ============================================================

function SGG:UpdateCursorSnapshot()
    if type(GetCursorInfo) ~= "function" then return end
    local ok, kind, itemID, itemLink = pcall(GetCursorInfo)
    if ok and kind == "item" and (itemID or itemLink) then
        SGG.lastCursorItem = {
            itemID = tonumber(itemID),
            itemLink = (type(itemLink) == "string" and itemLink ~= "") and itemLink or nil,
        }
    end
end

function SGG:HandleDeleteItemConfirm(deletedItemName)
    if not SGG:IsEnabled() then return false end
    if InCombatLockdown and InCombatLockdown() then return false end

    local itemID, itemLink = nil, nil
    if type(GetCursorInfo) == "function" then
        local ok, kind, cid, clink = pcall(GetCursorInfo)
        if ok and kind == "item" then
            itemID = tonumber(cid)
            if type(clink) == "string" and clink ~= "" then itemLink = clink end
        end
    end
    if (not itemID and not itemLink) and type(SGG.lastCursorItem) == "table" then
        itemID = SGG.lastCursorItem.itemID
        itemLink = SGG.lastCursorItem.itemLink
    end
    if (not itemID and not itemLink) and type(deletedItemName) == "string" and deletedItemName ~= ""
        and C and type(C.GetContainerNumSlots) == "function" and type(C.GetContainerItemLink) == "function" then
        local targetLow = string.lower(deletedItemName)
        for bag = 0, 5 do
            local nSlots = C.GetContainerNumSlots(bag) or 0
            for slot = 1, nSlots do
                local l = C.GetContainerItemLink(bag, slot)
                if l then
                    local nm = C.ExtractItemName and C.ExtractItemName(l) or ""
                    if string.lower(nm) == targetLow then
                        itemLink = l
                        itemID = C.ExtractItemID and C.ExtractItemID(l) or nil
                        break
                    end
                end
            end
            if itemLink then break end
        end
    end

    if not itemID and not itemLink then return false end
    local isProt, tag, _, sig = SGG:IsItemProtected(nil, nil, itemLink, itemID, nil)
    if (not isProt) or (not sig) or SGG.unlockedDeleteKeys[sig] then
        return false
    end

    -- Safely return item from cursor to bag (ClearCursor is NOT protected!) and replace Blizzard's delete popup!
    if type(ClearCursor) == "function" then
        pcall(ClearCursor)
    end
    if type(StaticPopup_Hide) == "function" then
        pcall(StaticPopup_Hide, "DELETE_ITEM")
        pcall(StaticPopup_Hide, "DELETE_GOOD_ITEM")
        pcall(StaticPopup_Hide, "DELETE_QUEST_ITEM")
        pcall(StaticPopup_Hide, "DELETE_GOOD_QUEST_ITEM")
    end

    local nm = (type(deletedItemName) == "string" and deletedItemName ~= "" and deletedItemName)
        or (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink))
        or ("Item #" .. tostring(itemID or ""))

    if type(StaticPopup_Show) == "function" then
        StaticPopup_Show("WOWENGINE_CONFIRM_SPECIALTY_DELETE", tostring(nm), tostring(tag), {
            sig = sig,
            tag = tag,
            name = nm,
            link = itemLink,
        })
    end
    return true
end

function SGG:SnapshotBuybackList()
    local map = {}
    if type(GetNumBuybackItems) == "function" and type(GetBuybackItemLink) == "function" then
        local okN, n = pcall(GetNumBuybackItems)
        if okN and type(n) == "number" and n > 0 then
            for i = 1, n do
                local okL, link = pcall(GetBuybackItemLink, i)
                if okL and type(link) == "string" and link ~= "" then
                    map[i] = link
                end
            end
        end
    end
    SGG.knownBuybackLinks = map
end

function SGG:CheckBuybackForProtectedSale()
    if not SGG:IsEnabled() or not SGG:IsMerchantGuardActive() then return end
    if type(GetNumBuybackItems) ~= "function" or type(GetBuybackItemLink) ~= "function" then return end
    local okN, n = pcall(GetNumBuybackItems)
    if not okN or type(n) ~= "number" or n <= 0 then
        SGG.knownBuybackLinks = {}
        return
    end

    local prevLast = SGG.knownBuybackLinks[n]
    local okL, newestLink = pcall(GetBuybackItemLink, n)
    SGG:SnapshotBuybackList()
    if not okL or type(newestLink) ~= "string" or newestLink == "" or newestLink == prevLast then
        return
    end

    local tag, _, sig = SGG:ResolveItemSpecialty(nil, nil, newestLink, nil, nil)
    if tag and sig and not SGG.unlockedSellKeys[sig] then
        local nm = (C and C.ExtractItemName and C.ExtractItemName(newestLink)) or "Specialty Item"
        if type(StaticPopup_Show) == "function" then
            StaticPopup_Show("WOWENGINE_RESCUE_SOLD_SPECIALTY_ITEM", tostring(nm), tostring(tag), {
                buybackIndex = n,
                name = nm,
                tag = tag,
                sig = sig,
            })
        end
    end
end

local function TooltipHasNeedle(tooltip, needle)
    if type(tooltip) ~= "table" or type(tooltip.NumLines) ~= "function" then return false end
    local tName = (type(tooltip.GetName) == "function") and tooltip:GetName() or nil
    if not tName then return false end
    local n = tooltip:NumLines() or 0
    for i = 1, n do
        local left = _G[tName .. "TextLeft" .. i]
        local txt = (left and left.GetText) and left:GetText() or nil
        if type(txt) == "string" and not (C and C.IsSecret and C.IsSecret(txt)) and string.find(txt, needle, 1, true) then
            return true
        end
    end
    return false
end

function SGG:AppendSpecialtyTooltipLine(tooltip, bag, slot, invSlot, itemLink, itemID, gbankTab, gbankSlot)
    if type(tooltip) ~= "table" or type(tooltip.AddLine) ~= "function" then return end
    if TooltipHasNeedle(tooltip, "WOWEngine Specialty") then return end

    -- Map BankFrameItem1..48 tooltip owners (which fire SetInventoryItem("player", invSlot)) back to (-1, slot) if needed!
    if bag == nil and slot == nil and gbankTab == nil and type(tooltip.GetOwner) == "function" then
        local okO, owner = pcall(tooltip.GetOwner, tooltip)
        if okO and type(owner) == "table" then
            if owner._wowEngineGBankSlot and owner._wowEngineGBankTab then
                gbankTab = tonumber(owner._wowEngineGBankTab)
                gbankSlot = tonumber(owner._wowEngineGBankSlot)
            else
                local oName = (type(owner.GetName) == "function") and select(2, pcall(owner.GetName, owner)) or nil
                local bankVaultSlot = type(oName) == "string" and tonumber(string.match(oName, "^BankFrameItem(%d+)$")) or nil
                if bankVaultSlot and bankVaultSlot >= 1 and bankVaultSlot <= 48 then
                    bag = (Enum and Enum.BagIndex and tonumber(Enum.BagIndex.Bank)) or tonumber(_G.BANK_CONTAINER) or -1
                    slot = bankVaultSlot
                end
            end
        end
    end

    if not itemLink and gbankTab ~= nil and gbankSlot ~= nil and type(GetGuildBankItemLink) == "function" then
        local okG, gLink = pcall(GetGuildBankItemLink, gbankTab, gbankSlot)
        if okG and type(gLink) == "string" and gLink ~= "" then
            itemLink = gLink
        end
    end
    if not itemLink and bag ~= nil and slot ~= nil and C and C.GetContainerItemLink then
        itemLink = C.GetContainerItemLink(bag, slot)
    end
    if not itemLink and type(tooltip.GetItem) == "function" then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok and type(link) == "string" then
            itemLink = link
        end
    end

    local tag, src, _, cat, detail = SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot, gbankTab, gbankSlot)
    if not tag or tag == "" then return end

    local hex = FormatTagColorHex(tag, src, cat)
    local descTxt = (type(detail) == "string" and detail ~= "") and detail
        or ((src == "custom") and "Custom Tag" or "Auto-Tagged")

    if SGG:IsEnabled() then
        tooltip:AddLine(
            string.format("%sWOWEngine Specialty [%s]|r |cffdddddd%s|r |cffaaaaaa(Protected from Sell/DE/Delete; Ctrl+Alt+Click to edit)|r",
                hex, tostring(tag), descTxt),
            0.2, 0.95, 0.65, true
        )
    else
        tooltip:AddLine(
            string.format("|cff888888WOWEngine Specialty [%s] — %s (Guard disabled in /he specialty)|r",
                tostring(tag), descTxt),
            0.65, 0.65, 0.65, true
        )
    end
    if type(tooltip.Show) == "function" then
        pcall(tooltip.Show, tooltip)
    end
end

-- ============================================================
-- SPECIALTY TAG EDITOR DIALOG & /he specialty MANAGER WINDOW
-- ============================================================

function SGG:OpenTagDialog(itemLink, itemID, itemNameOpt)
    local numID, _, _, sig = SGG:ParseLinkParts(itemLink, itemID)
    if not sig then
        if NS and NS.Print then NS:Print("|cffff5555Could not read item signature to tag.|r") end
        return
    end

    if not SGG.tagDialog then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local d = CreateFrame("Frame", "WOWEngineSpecialtyTagDialog", UIParent, template)
        d:SetSize(412, 246)
        d:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        d:SetFrameStrata("HIGH")
        d:SetToplevel(true)
        d:SetClampedToScreen(true)
        d:EnableMouse(true)
        d:SetMovable(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", function(self) self:StartMoving() end)
        d:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

        if type(UISpecialFrames) == "table" then
            table.insert(UISpecialFrames, "WOWEngineSpecialtyTagDialog")
        end

        local hdrBg = d:CreateTexture(nil, "BACKGROUND", nil, 1)
        hdrBg:SetPoint("TOPLEFT", d, "TOPLEFT", 4, -4)
        hdrBg:SetPoint("TOPRIGHT", d, "TOPRIGHT", -4, -4)
        hdrBg:SetHeight(32)
        if hdrBg.SetColorTexture then hdrBg:SetColorTexture(0.06, 0.16, 0.34, 0.98) end

        local titleFS = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        titleFS:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -12)
        titleFS:SetPoint("RIGHT", d, "TOPRIGHT", -40, -12)
        titleFS:SetJustifyH("LEFT")
        LockSingleLineFS(titleFS)
        titleFS:SetText("|cff00aeffWOWEngine|r Set Specialty Item Tag")
        d.titleFS = titleFS

        local closeBtn = CreateFrame("Button", nil, d, "UIPanelCloseButton")
        closeBtn:SetSize(24, 24)
        closeBtn:SetPoint("TOPRIGHT", d, "TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() d:Hide() end)

        local itemFS = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        itemFS:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -44)
        itemFS:SetPoint("RIGHT", d, "RIGHT", -14, 0)
        itemFS:SetJustifyH("LEFT")
        LockSingleLineFS(itemFS)
        d.itemFS = itemFS

        local ebWrap = CreateFrame("Frame", nil, d, template)
        ebWrap:SetSize(384, 26)
        ebWrap:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -68)

        local eb = CreateFrame("EditBox", "WOWEngineSpecialtyTagEditBox", ebWrap)
        eb:SetPoint("TOPLEFT", ebWrap, "TOPLEFT", 8, -3)
        eb:SetPoint("BOTTOMRIGHT", ebWrap, "BOTTOMRIGHT", -8, 3)
        eb:SetAutoFocus(false)
        if eb.SetMaxLetters then eb:SetMaxLetters(14) end
        if eb.SetFontObject then
            eb:SetFontObject("ChatFontNormal")
        elseif eb.SetFont and STANDARD_TEXT_FONT then
            eb:SetFont(STANDARD_TEXT_FONT, 12, "")
        end
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); d:Hide() end)
        eb:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            if d.saveBtn and d.saveBtn:GetScript("OnClick") then
                d.saveBtn:GetScript("OnClick")(d.saveBtn)
            end
        end)
        d.editBox = eb

        d.presetBtns = {}
        for idx, pTag in ipairs(SGG.PRESET_TAGS) do
            local r = math.floor((idx - 1) / 5)
            local c = (idx - 1) % 5
            local pb = CreateFrame("Button", "WOWEngineSpecialtyPresetBtn" .. idx, d, "UIPanelButtonTemplate")
            pb:SetSize(73, 22)
            pb:SetPoint("TOPLEFT", d, "TOPLEFT", 14 + c * 78, -104 - r * 26)
            FitSingleLineBtn(pb, pTag)
            pb:SetScript("OnClick", function()
                eb:SetText(pTag)
            end)
            d.presetBtns[idx] = pb
        end

        local saveBtn = CreateFrame("Button", "WOWEngineSpecialtySaveTagBtn", d, "UIPanelButtonTemplate")
        saveBtn:SetSize(124, 26)
        saveBtn:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -196)
        FitSingleLineBtn(saveBtn, "Save Tag")
        saveBtn:SetScript("OnClick", function()
            local txt = (C and C.Trim and C.Trim(eb:GetText() or "")) or ""
            if txt == "" then
                SGG:ClearCustomTag(d._itemLink, d._itemID, false)
            else
                SGG:SetCustomTag(d._itemLink, d._itemID, txt, d._itemName)
                if NS and NS.Print then
                    NS:Print(string.format("Tagged |cffffd100%s|r as |cff10b981[%s]|r (protected from Sell, Disenchant & Delete).",
                        tostring(d._itemName or "Item"), txt))
                end
            end
            d:Hide()
        end)
        d.saveBtn = saveBtn

        local unprotectBtn = CreateFrame("Button", "WOWEngineSpecialtyUnprotectBtn", d, "UIPanelButtonTemplate")
        unprotectBtn:SetSize(124, 26)
        unprotectBtn:SetPoint("LEFT", saveBtn, "RIGHT", 6, 0)
        FitSingleLineBtn(unprotectBtn, "Unprotect Item")
        unprotectBtn:SetScript("OnClick", function()
            SGG:ClearCustomTag(d._itemLink, d._itemID, true)
            if NS and NS.Print then
                NS:Print(string.format("Removed specialty protection for |cffffd100%s|r.", tostring(d._itemName or "Item")))
            end
            d:Hide()
        end)
        d.unprotectBtn = unprotectBtn

        local cancelBtn = CreateFrame("Button", "WOWEngineSpecialtyCancelBtn", d, "UIPanelButtonTemplate")
        cancelBtn:SetSize(124, 26)
        cancelBtn:SetPoint("LEFT", unprotectBtn, "RIGHT", 6, 0)
        FitSingleLineBtn(cancelBtn, "Cancel")
        cancelBtn:SetScript("OnClick", function() d:Hide() end)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(d, {
                kind = "window",
                headerBg = hdrBg,
                headerHeight = 32,
                closeBtn = closeBtn,
                titleFS = titleFS,
                subPanels = { ebWrap },
            })
        end

        SGG.tagDialog = d
    end

    local d = SGG.tagDialog
    local nm = itemNameOpt or (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink)) or ("Item #" .. tostring(numID))
    local curTag = SGG:ResolveItemSpecialty(nil, nil, itemLink, numID, nil)
    d._itemLink = itemLink
    d._itemID = numID
    d._itemName = nm
    d.itemFS:SetText("Item: " .. tostring(itemLink or ("|cffffd100" .. nm .. "|r")))
    d.editBox:SetText(curTag or "Herb+5")
    d:Show()
    if d.Raise then pcall(d.Raise, d) end
end

function SGG:CollectGearRosterForManager()
    local rows = {}
    local seenSig = {}

    local function consider(link, itemID, locLabel, bag, slot, invSlot, gbankTab, gbankSlot)
        if not link and not itemID then return end
        local numID, _, _, sig = SGG:ParseLinkParts(link, itemID)
        if not sig or seenSig[sig] then return end
        local tag, src, _, cat = SGG:ResolveItemSpecialty(bag, slot, link, numID, invSlot, gbankTab, gbankSlot)
        local meta = GetNormalizedItemMetadata(link, numID)
        if not tag and not meta.isEquipGear then return end
        seenSig[sig] = true
        local nm = meta.name or ("Item #" .. tostring(numID))
        table.insert(rows, {
            sig = sig,
            itemID = numID,
            link = link,
            name = nm,
            tag = tag,
            source = src,
            category = cat,
            loc = locLabel,
        })
    end

    -- 1. Equipped slots (1..18)
    if type(GetInventoryItemLink) == "function" then
        for inv = 1, 18 do
            local okL, eqLink = pcall(GetInventoryItemLink, "player", inv)
            if okL and type(eqLink) == "string" and eqLink ~= "" then
                consider(eqLink, nil, "Equipped", nil, nil, inv, nil, nil)
            end
        end
    end

    -- 2. Player bags (0..5)
    if C and type(C.GetContainerNumSlots) == "function" and type(C.GetContainerItemLink) == "function" then
        for bag = 0, 5 do
            local nSlots = C.GetContainerNumSlots(bag) or 0
            for slot = 1, nSlots do
                local link = C.GetContainerItemLink(bag, slot)
                if link then
                    consider(link, nil, string.format("Bag %d:%d", bag, slot), bag, slot, nil, nil, nil)
                end
            end
        end
        -- 2B. Open Personal Bank Vault (-1) & Personal Bank Bags when Bank is open
        if (_G.BankFrame and SafeIsShown(_G.BankFrame)) or (_G.BankPanel and SafeIsShown(_G.BankPanel)) then
            local baseBankID = (Enum and Enum.BagIndex and tonumber(Enum.BagIndex.Bank)) or tonumber(_G.BANK_CONTAINER) or -1
            local firstBankBag, maxBank = 6, 8
            if C and type(C.GetBankBagIDRange) == "function" then
                local bBase, bFirst, bMax = C.GetBankBagIDRange()
                if tonumber(bBase) then baseBankID = tonumber(bBase) end
                if tonumber(bFirst) and tonumber(bFirst) > 5 then firstBankBag = tonumber(bFirst) end
                if tonumber(bMax) and tonumber(bMax) >= 1 then maxBank = tonumber(bMax) end
            end
            local bSlots = math.max(C.GetContainerNumSlots(baseBankID) or 0, 48)
            for slot = 1, bSlots do
                local link = C.GetContainerItemLink(baseBankID, slot)
                if link then
                    consider(link, nil, string.format("Bank:%d", slot), baseBankID, slot, nil, nil, nil)
                end
            end
            for bag = firstBankBag, (firstBankBag + maxBank - 1) do
                local nSlots = C.GetContainerNumSlots(bag) or 0
                for slot = 1, nSlots do
                    local link = C.GetContainerItemLink(bag, slot)
                    if link then
                        consider(link, nil, string.format("BankBag %d:%d", bag - firstBankBag + 1, slot), bag, slot, nil, nil, nil)
                    end
                end
            end
        end
    end

    -- 2C. Open Guild Bank Tabs (all 98 slots per tab) when GuildBankFrame is open
    if _G.GuildBankFrame and SafeIsShown(_G.GuildBankFrame) and type(GetGuildBankItemLink) == "function" then
        local nTabs = 1
        if type(GetNumGuildBankTabs) == "function" then
            local okN, nt = pcall(GetNumGuildBankTabs)
            if okN and tonumber(nt) and tonumber(nt) >= 1 then
                nTabs = math.min(8, tonumber(nt))
            end
        end
        for tab = 1, nTabs do
            for slot = 1, 98 do
                local okG, gLink = pcall(GetGuildBankItemLink, tab, slot)
                if okG and type(gLink) == "string" and gLink ~= "" then
                    consider(gLink, nil, string.format("GBank T%d:%d", tab, slot), nil, nil, nil, tab, slot)
                end
            end
        end
    end

    -- 3. Saved custom tags not currently in bags/equipped
    local db = EnsureSpecialtyDB()
    for sig, rec in pairs(db.specialtyItemTags) do
        if not seenSig[sig] and type(rec) == "table" and type(rec.tag) == "string" and rec.tag ~= "" then
            seenSig[sig] = true
            table.insert(rows, {
                sig = sig,
                itemID = rec.itemID,
                link = rec.link,
                name = rec.name or sig,
                tag = rec.tag,
                source = "custom",
                category = "custom",
                loc = "Saved Rule",
            })
        end
    end

    table.sort(rows, function(a, b)
        local ap = (a.tag ~= nil) and 0 or 1
        local bp = (b.tag ~= nil) and 0 or 1
        if ap ~= bp then return ap < bp end
        return string.lower(tostring(a.name)) < string.lower(tostring(b.name))
    end)

    return rows
end

local MANAGER_VISIBLE_ROWS = 9

local MANAGER_FILTER_CATEGORIES = {
    { key = "all",        label = "All",    btnName = "WOWEngineSpecialtyCatAllBtn",    width = 68 },
    { key = "prof",       label = "Prof",   btnName = "WOWEngineSpecialtyCatProfBtn",   width = 69 },
    { key = "speed",      label = "Speed",  btnName = "WOWEngineSpecialtyCatSpeedBtn",  width = 71 },
    { key = "aquatic",    label = "Water",  btnName = "WOWEngineSpecialtyCatWaterBtn",  width = 71 },
    { key = "use",        label = "Use",    btnName = "WOWEngineSpecialtyCatUseBtn",    width = 67 },
    { key = "bop_recipe", label = "BoP",    btnName = "WOWEngineSpecialtyCatBoPBtn",    width = 67 },
    { key = "darkmoon",   label = "DMF",    btnName = "WOWEngineSpecialtyCatDMFBtn",    width = 68 },
    { key = "rep_turnin", label = "Rep",    btnName = "WOWEngineSpecialtyCatRepBtn",    width = 68 },
    { key = "custom",     label = "Custom", btnName = "WOWEngineSpecialtyCatCustomBtn", width = 79 },
}

local VALID_MANAGER_CATS = {}
for _, cDef in ipairs(MANAGER_FILTER_CATEGORIES) do
    VALID_MANAGER_CATS[cDef.key] = true
end

function SGG:GetManagerFilteredRows()
    local f = SGG:CreateManagerWindow()
    local allRows = SGG:CollectGearRosterForManager()
    local counts = {
        all = 0, prof = 0, speed = 0, aquatic = 0, use = 0,
        bop_recipe = 0, darkmoon = 0, rep_turnin = 0, custom = 0, untagged = 0,
    }
    for _, r in ipairs(allRows) do
        if r.tag ~= nil and r.tag ~= "" then
            local cat = (r.category and counts[r.category] ~= nil) and r.category or "prof"
            counts[cat] = counts[cat] + 1
            counts.all = counts.all + 1
        else
            counts.untagged = counts.untagged + 1
        end
    end

    local activeCat = f.activeCategory or "all"
    local filtered = {}
    for _, r in ipairs(allRows) do
        local isTagged = (r.tag ~= nil and r.tag ~= "")
        if activeCat == "all" then
            if isTagged or f.showUntagged then
                table.insert(filtered, r)
            end
        else
            if isTagged and r.category == activeCat then
                table.insert(filtered, r)
            end
        end
    end
    return filtered, counts, allRows
end

function SGG:SetManagerCategoryFilter(catKey)
    local f = SGG:CreateManagerWindow()
    local valid = VALID_MANAGER_CATS[catKey] and catKey or "all"
    f.activeCategory = valid
    f.rowOffset = 0
    SGG:RefreshManagerUI()
    return valid
end

local function CreateManagerFilterCheckbox(parent, cbName, x, y, labelText, tipTitle, tipBody, onToggle)
    local cb = CreateFrame("CheckButton", cbName, parent, "UICheckButtonTemplate")
    cb:SetSize(20, 20)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local builtInTxt = _G[cbName .. "Text"] or cb.Text
    if builtInTxt and builtInTxt.SetText then builtInTxt:SetText("") end
    local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", cb, "RIGHT", 3, 0)
    lbl:SetWidth(83)
    lbl:SetJustifyH("LEFT")
    LockSingleLineFS(lbl)
    lbl:SetText(labelText)
    cb.labelFS = lbl
    cb:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(tipTitle, 1.0, 0.85, 0.1)
        GameTooltip:AddLine(tipBody, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    cb:SetScript("OnClick", function(self)
        onToggle(self:GetChecked() == true)
    end)
    return cb
end

function SGG:CreateManagerWindow()
    if SGG.managerFrame then return SGG.managerFrame end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineSpecialtyManagerFrame", UIParent, template)
    _G.WOWEngineSpecialtyGuardFrame = f
    f:SetSize(692, 512)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "WOWEngineSpecialtyManagerFrame")
    end

    local hdrBg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    hdrBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    hdrBg:SetHeight(36)
    if hdrBg.SetColorTexture then hdrBg:SetColorTexture(0.06, 0.16, 0.34, 0.98) end

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    titleFS:SetPoint("RIGHT", f, "TOPRIGHT", -44, -14)
    titleFS:SetJustifyH("LEFT")
    LockSingleLineFS(titleFS)
    titleFS:SetText("|cff00aeffWOWEngine|r Specialty Item, BoP Recipe, Darkmoon & Rep Guard")
    f.titleFS = titleFS

    local closeBtn = CreateFrame("Button", "WOWEngineSpecialtyMgrCloseBtn", f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- Toolbar Row 1: Master Guard Toggle + Untagged Toggle + Re-Lock Session (y = -48, h = 24; x = 16..676)
    local toggleGuardBtn = CreateFrame("Button", "WOWEngineSpecialtyToggleBtn", f, "UIPanelButtonTemplate")
    toggleGuardBtn:SetSize(204, 24)
    toggleGuardBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -48)
    toggleGuardBtn:SetScript("OnClick", function()
        SGG:SetEnabled(not SGG:IsEnabled(), true)
    end)
    f.toggleGuardBtn = toggleGuardBtn

    local filterBtn = CreateFrame("Button", "WOWEngineSpecialtyFilterBtn", f, "UIPanelButtonTemplate")
    filterBtn:SetSize(136, 24)
    filterBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 396, -48)
    f.showUntagged = false
    filterBtn:SetScript("OnClick", function()
        f.showUntagged = not f.showUntagged
        if f.showUntagged then
            f.activeCategory = "all"
        end
        f.rowOffset = 0
        SGG:RefreshManagerUI()
    end)
    f.filterBtn = filterBtn

    local resetUnlocksBtn = CreateFrame("Button", "WOWEngineSpecialtyRelockBtn", f, "UIPanelButtonTemplate")
    resetUnlocksBtn:SetSize(136, 24)
    resetUnlocksBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 540, -48)
    FitSingleLineBtn(resetUnlocksBtn, "Re-Lock Session")
    resetUnlocksBtn:SetScript("OnClick", function()
        SGG.unlockedSellKeys = {}
        SGG.unlockedDisenchantKeys = {}
        SGG.unlockedDeleteKeys = {}
        SGG:RefreshAllVisibleBags()
        if NS and NS.Print then NS:Print("|cff00ff88Re-locked all session-unlocked specialty items.|r") end
    end)

    -- Toolbar Row 2: 6 Independent Auto-Protection Category Checkboxes across 660px (y = -77, h = 20; 110px stride, 0 overlaps!)
    f.speedBonusesCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtySpeedCB", 16, -77, "Speed/Mount",
        "Movement & Mount Speed Gear",
        "Auto-tags Minor Speed, Mithril Spurs, Riding Skill, Goblin/Gnomish Rocket Boots, Nifty Stopwatch, Carrot on a Stick & equippable speed gear.",
        function(v) SGG:SetSpeedBonusesEnabled(v, true) end
    )
    f.aquaticCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyAquaticCB", 126, -77, "Water/Swim",
        "Water Walking, Underwater Breathing & Swim Speed",
        "Auto-tags On-Use & Equip Water-Walking gear (WWalk), Underwater Breathing gear (Breath: Hydrocane, Deepdive Helmet, Band of Icy Depths) & Swim Speed gear (Swim+: Azure Silk Belt).",
        function(v) SGG:SetAquaticEnabled(v, true) end
    )
    f.specialUseCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyUseCB", 236, -77, "Special Use",
        "Situational Use: / Equip: Utility Gear & Gadgets",
        "Auto-tags Teleport/Recall gear (Port), Parachute/Slow-Fall gear (Fall), Stealth/Detection gear (Stealth), and Jumper Cables, Reflectors, Mind Control Cap, Net-o-Matic, PvP Insignias & Disguises (Gadget).",
        function(v) SGG:SetSpecialUseEnabled(v, true) end
    )
    f.bopRecipesCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyBoPCB", 346, -77, "BoP Recipes",
        "Bind-on-Pickup Recipes & Blueprints",
        "Auto-tags Soulbound / Bind-on-Pickup recipes (BoP-Tail, BoP-Ench, BoP-BS, BoP-LW, BoP-Alch, BoP-Eng, BoP-Cook, BoP-FA, BoP Rec) with Learnable / Already Known / Wrong Profession tooltip info.",
        function(v) SGG:SetBoPRecipesEnabled(v, true) end
    )
    f.darkmoonCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyDMFCB", 456, -77, "Darkmoon",
        "Darkmoon Faire & Reputation Turn-Ins",
        "Auto-tags all 21 Darkmoon Faire Rep turn-ins (including Grey beast drops — protected from grey auto-sell & Guild Bank trash!), Prize Tickets, Darkmoon Cards, Decks, Fortunes & Prizes.",
        function(v) SGG:SetDarkmoonEnabled(v, true) end
    )
    f.repTurnInsCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyRepCB", 566, -77, "Rep Items",
        "Classic + WoW: Forever 1.60.1 Reputation Turn-In Items",
        "Auto-tags Deadwood Tribal Beads, Severed Legashi Horn, Winterfall Spirit Beads, Deadwood Headdress Feather, Blackmaw Pouch, Al'Aketh Cultist's Ear, Mote of Unstable Magic, Shipping Labels/Receipts & Writs, Scourgestones, Twilight Texts, ZG Coins/Bijous, Dark Iron Residue, Marks of Honor & more across Player Bags, Personal Bank & Guild Bank (everyday trade mats like Runecloth/Silk/Leather/Iron excluded).",
        function(v) SGG:SetRepTurnInsEnabled(v, true) end
    )

    -- Category Filter Bar Row 3: 9 Tabs across 660px (y = -104, h = 22)
    f.activeCategory = "all"
    f.categoryBtns = {}
    local catX = 16
    for idx, cDef in ipairs(MANAGER_FILTER_CATEGORIES) do
        local cb = CreateFrame("Button", cDef.btnName, f, "UIPanelButtonTemplate")
        cb:SetSize(cDef.width, 22)
        cb:SetPoint("TOPLEFT", f, "TOPLEFT", catX, -104)
        cb._catKey = cDef.key
        cb._baseLabel = cDef.label
        cb:SetScript("OnClick", function()
            SGG:SetManagerCategoryFilter(cDef.key)
        end)
        f.categoryBtns[idx] = cb
        f.categoryBtns[cDef.key] = cb
        catX = catX + cDef.width + 4
    end

    -- List Panel (x = 16, y = -132, w = 660, h = 328)
    local listPanel = CreateFrame("Frame", "WOWEngineSpecialtyListPanel", f, template)
    listPanel:SetSize(660, 328)
    listPanel:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -132)
    listPanel:EnableMouseWheel(true)
    f.rowOffset = 0
    listPanel:SetScript("OnMouseWheel", function(_, delta)
        f.rowOffset = math.max(0, (f.rowOffset or 0) - (delta > 0 and 2 or -2))
        SGG:RefreshManagerUI()
    end)
    f.listPanel = listPanel

    f.rows = {}
    for i = 1, MANAGER_VISIBLE_ROWS do
        local row = CreateFrame("Frame", nil, listPanel)
        row:SetSize(640, 30)
        row:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 10, -10 - (i - 1) * 33)

        local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameFS:SetPoint("LEFT", row, "LEFT", 4, 0)
        nameFS:SetWidth(324)
        nameFS:SetJustifyH("LEFT")
        LockSingleLineFS(nameFS)
        row.nameFS = nameFS

        local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusFS:SetPoint("LEFT", nameFS, "RIGHT", 6, 0)
        statusFS:SetWidth(162)
        statusFS:SetJustifyH("LEFT")
        LockSingleLineFS(statusFS)
        row.statusFS = statusFS

        local editBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        editBtn:SetSize(74, 22)
        editBtn:SetPoint("LEFT", statusFS, "RIGHT", 6, 0)
        row.editBtn = editBtn

        local clearBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        clearBtn:SetSize(56, 22)
        clearBtn:SetPoint("LEFT", editBtn, "RIGHT", 4, 0)
        FitSingleLineBtn(clearBtn, "Clear")
        row.clearBtn = clearBtn

        f.rows[i] = row
    end

    -- Footer Navigation & Hint (y = -474, h = 22)
    local prevBtn = CreateFrame("Button", "WOWEngineSpecialtyPrevBtn", f, "UIPanelButtonTemplate")
    prevBtn:SetSize(64, 22)
    prevBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -474)
    FitSingleLineBtn(prevBtn, "< Prev")
    prevBtn:SetScript("OnClick", function()
        f.rowOffset = math.max(0, (f.rowOffset or 0) - MANAGER_VISIBLE_ROWS)
        SGG:RefreshManagerUI()
    end)
    f.prevBtn = prevBtn

    local nextBtn = CreateFrame("Button", "WOWEngineSpecialtyNextBtn", f, "UIPanelButtonTemplate")
    nextBtn:SetSize(64, 22)
    nextBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -474)
    FitSingleLineBtn(nextBtn, "Next >")
    nextBtn:SetScript("OnClick", function()
        f.rowOffset = (f.rowOffset or 0) + MANAGER_VISIBLE_ROWS
        SGG:RefreshManagerUI()
    end)
    f.nextBtn = nextBtn

    local hintFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hintFS:SetPoint("LEFT", prevBtn, "RIGHT", 8, 0)
    hintFS:SetPoint("RIGHT", nextBtn, "LEFT", -8, 0)
    hintFS:SetJustifyH("CENTER")
    LockSingleLineFS(hintFS)
    hintFS:SetText("|cffbbbbbbCtrl+Alt+Click any item in Bags, Personal Bank, or Guild Bank to set or edit its Specialty Tag!|r")
    f.hintFS = hintFS

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = hdrBg,
            headerHeight = 36,
            closeBtn = closeBtn,
            titleFS = titleFS,
            subPanels = { listPanel },
        })
    end

    f:SetScript("OnShow", function()
        SGG:RefreshManagerUI()
    end)

    SGG.managerFrame = f
    SGG.guardFrame = f
    return f
end

local CATEGORY_SHORT_LABELS = {
    custom     = "Custom",
    prof       = "Prof",
    speed      = "Speed",
    aquatic    = "Water",
    use        = "Use",
    bop_recipe = "BoP",
    darkmoon   = "DMF",
    rep_turnin = "Rep",
}

function SGG:RefreshManagerUI()
    local f = SGG:CreateManagerWindow()
    if SGG:IsEnabled() then
        FitSingleLineBtn(f.toggleGuardBtn, "|cff00ff88Guard: ON (Sell/DE/Del)|r")
    else
        FitSingleLineBtn(f.toggleGuardBtn, "|cffff9900Guard: OFF (Disabled)|r")
    end
    if f.speedBonusesCB then f.speedBonusesCB:SetChecked(SGG:IsSpeedBonusesEnabled()) end
    if f.aquaticCB then f.aquaticCB:SetChecked(SGG:IsAquaticEnabled()) end
    if f.specialUseCB then f.specialUseCB:SetChecked(SGG:IsSpecialUseEnabled()) end
    if f.bopRecipesCB then f.bopRecipesCB:SetChecked(SGG:IsBoPRecipesEnabled()) end
    if f.darkmoonCB then f.darkmoonCB:SetChecked(SGG:IsDarkmoonEnabled()) end
    if f.repTurnInsCB then f.repTurnInsCB:SetChecked(SGG:IsRepTurnInsEnabled()) end

    if f.showUntagged then
        FitSingleLineBtn(f.filterBtn, "|cff00ff88Untagged: ON|r")
    else
        FitSingleLineBtn(f.filterBtn, "Untagged: OFF")
    end

    local filtered, counts = SGG:GetManagerFilteredRows()
    local activeCat = f.activeCategory or "all"
    for _, cDef in ipairs(MANAGER_FILTER_CATEGORIES) do
        local cb = f.categoryBtns and f.categoryBtns[cDef.key]
        if cb then
            local n = counts[cDef.key] or 0
            if cDef.key == "all" and f.showUntagged then
                n = (counts.all or 0) + (counts.untagged or 0)
            end
            local rawTxt = string.format("%s (%d)", cDef.label, n)
            if activeCat == cDef.key then
                FitSingleLineBtn(cb, "|cffffd100" .. rawTxt .. "|r")
            else
                FitSingleLineBtn(cb, "|cffcccccc" .. rawTxt .. "|r")
            end
        end
    end

    local maxOff = math.max(0, #filtered - MANAGER_VISIBLE_ROWS)
    if (f.rowOffset or 0) > maxOff then f.rowOffset = maxOff end
    if (f.rowOffset or 0) < 0 then f.rowOffset = 0 end

    for i = 1, MANAGER_VISIBLE_ROWS do
        local rowUI = f.rows[i]
        local rec = filtered[(f.rowOffset or 0) + i]
        if rec then
            rowUI.nameFS:SetText(string.format("%s |cff888888(%s)|r", tostring(rec.link or ("|cffffd100" .. tostring(rec.name) .. "|r")), tostring(rec.loc)))
            if rec.tag and rec.tag ~= "" then
                local srcShort = CATEGORY_SHORT_LABELS[rec.category or ""] or "Auto"
                local hex = FormatTagColorHex(rec.tag, rec.source, rec.category)
                rowUI.statusFS:SetText(string.format("%s[%s]|r |cffaaaaaa(%s)|r", hex, tostring(rec.tag), srcShort))
                FitSingleLineBtn(rowUI.editBtn, "Edit Tag")
                rowUI.clearBtn:Show()
            else
                rowUI.statusFS:SetText("|cff777777Untagged|r")
                FitSingleLineBtn(rowUI.editBtn, "+ Tag")
                rowUI.clearBtn:Hide()
            end
            rowUI.editBtn:SetScript("OnClick", function()
                SGG:OpenTagDialog(rec.link, rec.itemID, rec.name)
            end)
            rowUI.clearBtn:SetScript("OnClick", function()
                SGG:ClearCustomTag(rec.link, rec.itemID, rec.source ~= "custom")
            end)
            rowUI:Show()
        else
            rowUI:Hide()
        end
    end

    f.prevBtn:SetEnabled((f.rowOffset or 0) > 0)
    f.nextBtn:SetEnabled((f.rowOffset or 0) < maxOff)
end

function SGG:ToggleManagerWindow()
    local f = SGG:CreateManagerWindow()
    if SafeIsShown(f) then
        f:Hide()
    else
        SGG:RefreshManagerUI()
        f:Show()
        if f.Raise then pcall(f.Raise, f) end
    end
end

local function ParseToggleSubArg(sub, curVal)
    if sub == "on" or sub == "enable" or sub == "1" or sub == "true" then return true end
    if sub == "off" or sub == "disable" or sub == "0" or sub == "false" then return false end
    return not curVal
end

function SGG:HandleSlash(rawArgs)
    local arg = string.lower((C and C.Trim and C.Trim(rawArgs or "")) or tostring(rawArgs or ""))
    local head, tail = string.match(arg, "^(%S+)%s*(.*)$")
    head = head or ""
    tail = (C and C.Trim and C.Trim(tail or "")) or ""

    if arg == "on" or arg == "enable" then
        SGG:SetEnabled(true, true)
    elseif arg == "off" or arg == "disable" then
        SGG:SetEnabled(false, true)
    elseif head == "prof" or head == "profs" or head == "profession" or head == "professions" or head == "tools" then
        SGG:SetProfessionsEnabled(ParseToggleSubArg(tail, SGG:IsProfessionsEnabled()), true)
    elseif head == "speed" then
        SGG:SetSpeedBonusesEnabled(ParseToggleSubArg(tail, SGG:IsSpeedBonusesEnabled()), true)
    elseif head == "water" or head == "aquatic" or head == "swim" or head == "breath" then
        SGG:SetAquaticEnabled(ParseToggleSubArg(tail, SGG:IsAquaticEnabled()), true)
    elseif head == "use" or head == "specialuse" or head == "gadget" or head == "gadgets" then
        SGG:SetSpecialUseEnabled(ParseToggleSubArg(tail, SGG:IsSpecialUseEnabled()), true)
    elseif head == "bop" or head == "boprecipe" or head == "boprecipes" or head == "recipes" then
        SGG:SetBoPRecipesEnabled(ParseToggleSubArg(tail, SGG:IsBoPRecipesEnabled()), true)
    elseif head == "dmf" or head == "darkmoon" then
        SGG:SetDarkmoonEnabled(ParseToggleSubArg(tail, SGG:IsDarkmoonEnabled()), true)
    elseif head == "rep" or head == "repturnin" or head == "repturnins" or head == "reputation" then
        SGG:SetRepTurnInsEnabled(ParseToggleSubArg(tail, SGG:IsRepTurnInsEnabled()), true)
    elseif arg == "relock" or arg == "reset" then
        SGG.unlockedSellKeys = {}
        SGG.unlockedDisenchantKeys = {}
        SGG.unlockedDeleteKeys = {}
        SGG:RefreshAllVisibleBags()
        if NS and NS.Print then
            NS:Print("|cff00ff88Re-locked all session-unlocked specialty items.|r")
        end
    else
        SGG:ToggleManagerWindow()
    end
end

-- ============================================================
-- HOOKS & EVENT WIRING (PLAYER BAGS, PERSONAL BANK & GUILD BANK)
-- ============================================================

local function IsGuildBankerInteraction(interactionType)
    local num = tonumber(interactionType)
    if not num then return false end
    local enumVal = (type(Enum) == "table" and type(Enum.PlayerInteractionType) == "table"
        and (Enum.PlayerInteractionType.GuildBanker or Enum.PlayerInteractionType.GuildBank)) or 10
    return num == tonumber(enumVal) or num == 10
end

local function IsPersonalBankerInteraction(interactionType)
    local num = tonumber(interactionType)
    if not num then return false end
    local enumVal = (type(Enum) == "table" and type(Enum.PlayerInteractionType) == "table"
        and Enum.PlayerInteractionType.Banker) or 8
    return num == tonumber(enumVal) or num == 8
end

function SGG:TryHookGuildBankFrame()
    if type(hooksecurefunc) == "function" then
        if not SGG._gbankGlobalUpdateHooked and type(_G.GuildBankFrame_Update) == "function" then
            SGG._gbankGlobalUpdateHooked = true
            pcall(hooksecurefunc, "GuildBankFrame_Update", function()
                SGG:ScheduleRefresh()
            end)
        end
        if not SGG._setGuildBankTabHooked and type(_G.SetCurrentGuildBankTab) == "function" then
            SGG._setGuildBankTabHooked = true
            pcall(hooksecurefunc, "SetCurrentGuildBankTab", function()
                SGG:ScheduleRefresh()
            end)
        end
    end

    local gb = _G.GuildBankFrame
    if type(gb) ~= "table" or SafeIsForbiddenFrame(gb) then return false end
    if not SGG._gbankFrameHooked and type(gb.HookScript) == "function" then
        SGG._gbankFrameHooked = true
        pcall(gb.HookScript, gb, "OnShow", function()
            SGG:ScheduleRefresh()
        end)
    end
    if not SGG._gbankUpdateMethodHooked and type(hooksecurefunc) == "function" and type(gb.Update) == "function" then
        SGG._gbankUpdateMethodHooked = true
        pcall(hooksecurefunc, gb, "Update", function()
            SGG:ScheduleRefresh()
        end)
    end
    return true
end

function SGG:InstallHooks()
    if SGG._hooksInstalled then return end
    SGG._hooksInstalled = true

    if type(hooksecurefunc) == "function" then
        if type(_G.HandleModifiedItemClick) == "function" then
            pcall(hooksecurefunc, "HandleModifiedItemClick", function(link)
                if type(link) == "string" and link ~= ""
                    and not (InCombatLockdown and InCombatLockdown())
                    and IsControlKeyDown and IsControlKeyDown()
                    and IsAltKeyDown and IsAltKeyDown() then
                    SGG:OpenTagDialog(link, nil, nil)
                end
            end)
        end

        if type(_G.ContainerFrame_Update) == "function" then
            pcall(hooksecurefunc, "ContainerFrame_Update", function()
                SGG:ScheduleRefresh()
            end)
        end
        for _, fnName in ipairs({ "OpenBag", "ToggleBag", "ToggleAllBags", "OpenAllBags" }) do
            if type(_G[fnName]) == "function" then
                pcall(hooksecurefunc, fnName, function()
                    SGG:ScheduleRefresh()
                end)
            end
        end
        local maxCF = math.max(16, tonumber(_G.NUM_CONTAINER_FRAMES) or 16)
        for i = 1, maxCF do
            local cf = _G["ContainerFrame" .. i]
            if cf then
                if type(cf.HookScript) == "function" then
                    pcall(cf.HookScript, cf, "OnShow", function() SGG:ScheduleRefresh() end)
                    pcall(cf.HookScript, cf, "OnHide", function() SGG:ScheduleRefresh() end)
                end
                if type(cf.UpdateItems) == "function" then
                    pcall(hooksecurefunc, cf, "UpdateItems", function() SGG:ScheduleRefresh() end)
                end
            end
        end
        if _G.ContainerFrameCombinedBags then
            if type(_G.ContainerFrameCombinedBags.HookScript) == "function" then
                pcall(_G.ContainerFrameCombinedBags.HookScript, _G.ContainerFrameCombinedBags, "OnShow", function() SGG:ScheduleRefresh() end)
                pcall(_G.ContainerFrameCombinedBags.HookScript, _G.ContainerFrameCombinedBags, "OnHide", function() SGG:ScheduleRefresh() end)
            end
            if type(_G.ContainerFrameCombinedBags.UpdateItems) == "function" then
                pcall(hooksecurefunc, _G.ContainerFrameCombinedBags, "UpdateItems", function() SGG:ScheduleRefresh() end)
            end
        end
        if _G.BankFrame and type(_G.BankFrame.HookScript) == "function" then
            pcall(_G.BankFrame.HookScript, _G.BankFrame, "OnShow", function() SGG:ScheduleRefresh() end)
        end
        if _G.BankPanel and type(_G.BankPanel.HookScript) == "function" then
            pcall(_G.BankPanel.HookScript, _G.BankPanel, "OnShow", function() SGG:ScheduleRefresh() end)
        end
        if type(_G.BankFrameItemButton_Update) == "function" then
            pcall(hooksecurefunc, "BankFrameItemButton_Update", function(btn)
                if btn and SafeIsShown(btn) then
                    local baseBankID = (Enum and Enum.BagIndex and tonumber(Enum.BagIndex.Bank)) or tonumber(_G.BANK_CONTAINER) or -1
                    pcall(SGG.UpdateBagButtonSpecialty, SGG, btn, baseBankID)
                end
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetBagItem) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetBagItem", function(tt, bag, slot)
                if tt == _G.GameTooltip then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, bag, slot, nil, nil, nil, nil, nil)
                end
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetInventoryItem) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetInventoryItem", function(tt, unit, invSlot)
                if tt == _G.GameTooltip and unit == "player" then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, nil, nil, invSlot, nil, nil, nil, nil)
                end
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetGuildBankItem) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetGuildBankItem", function(tt, tab, slot)
                if tt == _G.GameTooltip and tonumber(tab) and tonumber(slot) then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, nil, nil, nil, nil, nil, tonumber(tab), tonumber(slot))
                end
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetMerchantItem) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetMerchantItem", function(tt, mSlot)
                if tt == _G.GameTooltip and tonumber(mSlot) and type(GetMerchantItemLink) == "function" then
                    local okL, mLink = pcall(GetMerchantItemLink, tonumber(mSlot))
                    if okL and type(mLink) == "string" and mLink ~= "" then
                        pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, nil, nil, nil, mLink, nil, nil, nil)
                    end
                end
            end)
        end
        if type(_G.MerchantFrame_UpdateMerchantInfo) == "function" then
            pcall(hooksecurefunc, "MerchantFrame_UpdateMerchantInfo", function()
                SGG:ScheduleRefresh()
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetHyperlink) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetHyperlink", function(tt, link)
                if tt == _G.GameTooltip and type(link) == "string" then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, nil, nil, nil, link, nil, nil, nil)
                end
            end)
        end
    end

    if NS and NS.Theme and type(NS.Theme.RegisterListener) == "function" then
        NS.Theme:RegisterListener("SpecialtyGearGuardBadges", function()
            SGG:RefreshAllVisibleBags()
        end)
    end

    SGG:TryHookGuildBankFrame()

    if _G.TooltipDataProcessor and type(_G.TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        pcall(_G.TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip == _G.GameTooltip or tooltip == _G.ItemRefTooltip then
                local id = (type(data) == "table") and tonumber(data.id) or nil
                local link = (type(data) == "table" and type(data.hyperlink) == "string") and data.hyperlink or nil
                pcall(SGG.AppendSpecialtyTooltipLine, SGG, tooltip, nil, nil, nil, link, id, nil, nil)
            end
        end)
    end
end

local sggEventFrame = CreateFrame("Frame")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_LOGIN")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_ENTERING_WORLD")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "ADDON_LOADED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "BAG_UPDATE_DELAYED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "BANKFRAME_OPENED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYERBANKSLOTS_CHANGED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYERBANKBAGSLOTS_CHANGED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "GUILDBANKFRAME_OPENED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "GUILDBANKFRAME_CLOSED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "GUILDBANKBAGSLOTS_CHANGED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "GUILDBANK_UPDATE_TABS")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "MERCHANT_SHOW")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "MERCHANT_CLOSED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "MERCHANT_UPDATE")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "DELETE_ITEM_CONFIRM")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_SENT")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_SUCCEEDED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_FAILED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_INTERRUPTED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_STOP")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "CURRENT_SPELL_CAST_CHANGED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "CURSOR_CHANGED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "LOOT_CLOSED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_REGEN_DISABLED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_REGEN_ENABLED")

sggEventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "PLAYER_REGEN_DISABLED" then
        SGG._deCastArmed = false
        SGG:HideAllGuardOverlays()
        return
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        EnsureSpecialtyDB()
        SGG:InstallHooks()
        SGG:ScheduleRefresh()
    elseif event == "ADDON_LOADED" then
        if arg1 == "Blizzard_GuildBankUI" or arg1 == addonName then
            SGG:TryHookGuildBankFrame()
            SGG:ScheduleRefresh()
        end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if IsGuildBankerInteraction(arg1) then
            SGG:TryHookGuildBankFrame()
            SGG:ScheduleRefresh()
        elseif IsPersonalBankerInteraction(arg1) then
            SGG:ScheduleRefresh()
        end
    elseif event == "GUILDBANKFRAME_OPENED" then
        SGG:TryHookGuildBankFrame()
        SGG:RefreshGuildBank()
        SGG:ScheduleRefresh()
    elseif event == "GUILDBANKBAGSLOTS_CHANGED" or event == "GUILDBANK_UPDATE_TABS" or event == "GUILDBANKFRAME_CLOSED" then
        SGG:ScheduleRefresh()
    elseif event == "MERCHANT_SHOW" then
        SGG.isMerchantOpen = true
        SGG.unlockedSellKeys = {}
        SGG:SnapshotBuybackList()
        SGG:RefreshAllVisibleBags()
    elseif event == "MERCHANT_CLOSED" then
        SGG.isMerchantOpen = false
        SGG.unlockedSellKeys = {}
        SGG.knownBuybackLinks = {}
        if not SGG:IsDisenchantGuardActive() then
            SGG:HideAllGuardOverlays()
        end
        SGG:ScheduleRefresh()
    elseif event == "MERCHANT_UPDATE" then
        SGG:CheckBuybackForProtectedSale()
    elseif event == "DELETE_ITEM_CONFIRM" then
        SGG:HandleDeleteItemConfirm(arg1)
    elseif event == "CURSOR_CHANGED" then
        SGG:UpdateCursorSnapshot()
        if SGG._deCastArmed then
            if type(SpellIsTargeting) == "function" and not SpellIsTargeting() then
                SGG._deCastArmed = false
                if not SGG:IsMerchantGuardActive() then
                    SGG:HideAllGuardOverlays()
                end
            end
            SGG:RefreshAllVisibleBags()
        end
    elseif event == "UNIT_SPELLCAST_SENT" then
        if arg1 == "player" then
            local sid = tonumber(arg4) or tonumber(arg3)
            local sName = (type(arg2) == "string" and not (C and C.IsSecret and C.IsSecret(arg2))) and arg2 or nil
            if sid == DISENCHANT_SPELL_ID or (sName and string.lower(sName) == "disenchant") then
                SGG._deCastArmed = true
                SGG:RefreshAllVisibleBags()
            end
        end
    elseif event == "CURRENT_SPELL_CAST_CHANGED" then
        if SGG._deCastArmed then
            if type(SpellIsTargeting) == "function" and not SpellIsTargeting() then
                SGG._deCastArmed = false
                if not SGG:IsMerchantGuardActive() then
                    SGG:HideAllGuardOverlays()
                end
            end
            SGG:RefreshAllVisibleBags()
        end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED"
        or event == "UNIT_SPELLCAST_STOP" or event == "LOOT_CLOSED" then
        if event == "LOOT_CLOSED" or arg1 == "player" then
            if type(SpellIsTargeting) ~= "function" or not SpellIsTargeting() then
                if SGG._deCastArmed then
                    SGG._deCastArmed = false
                    if not SGG:IsMerchantGuardActive() then
                        SGG:HideAllGuardOverlays()
                    end
                    SGG:ScheduleRefresh()
                end
            end
        end
    elseif event == "BAG_UPDATE_DELAYED" or event == "BANKFRAME_OPENED"
        or event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED"
        or event == "PLAYER_REGEN_ENABLED" then
        SGG:ScheduleRefresh()
    end
end)
