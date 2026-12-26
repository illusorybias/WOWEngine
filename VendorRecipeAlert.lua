local addonName, NS = ...
NS.VendorRecipeAlert = {}
local VRA = NS.VendorRecipeAlert
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

VRA.frame = nil
VRA.matrixFrame = nil
VRA.matrixCharPage = 1
VRA.matrixOnlyUnlearned = false
VRA.matrixOnlySighted = false
VRA.matrixLocFilter = "ALL"
VRA.npcCooldowns = {}
VRA.mutedNPCs = {}
VRA.activeAlerts = {}
VRA.COOLDOWN_SECONDS = 120
VRA.currentVendor = nil

-- Verified WoW: Forever (1.60.1 / Interface 16001) Faction-Separated Vendor Recipe Catalog.
-- Separated cleanly into Horde, Alliance, and Neutral buckets across all professions, capitals, non-capital towns & outposts,
-- reputation hubs, and WoW: Forever Merchant's Favor camps (Durotar Supply and Logistics / Azeroth Commerce Authority).
-- Triggers passively on NAME_PLATE_UNIT_ADDED (no mouseover required), minimap range, target, mouseover, and MERCHANT_SHOW.
VRA.CATALOG_REVISION = 26

-- Quest-only recipes that must NEVER trigger vendor alerts (tracked in ProfessionMatrices.lua PM.QUEST_RECIPES instead)
VRA.QUEST_ONLY_RECIPES = {
    ["recipe: soothing turtle bisque"] = true,
    ["soothing turtle bisque"] = true,
    [3736] = true,
    [3737] = true,
}

local function IsQuestOnlyRecipe(recOrName, itemIDOpt)
    local iid = tonumber(itemIDOpt) or (type(recOrName) == "table" and tonumber(recOrName.itemID)) or nil
    if iid and VRA.QUEST_ONLY_RECIPES[iid] then return true end
    local nm = (type(recOrName) == "table") and recOrName.name or recOrName
    if type(nm) == "string" and nm ~= "" then
        local low = string.lower(C and C.Trim and C.Trim(nm) or nm)
        if VRA.QUEST_ONLY_RECIPES[low] then return true end
        local stripped = string.gsub(low, "^[a-z]+:%s*", "")
        if VRA.QUEST_ONLY_RECIPES[stripped] then return true end
    end
    return false
end

-- Shared Merchant's Favor Recipe Source of Truth (loaded from FavorCatalogData.lua before VendorRecipeAlert.lua)
-- Zero Horde/Alliance drift: dynamically stamped with "Durotar Supply and Logistics" or "Azeroth Commerce Authority".
VRA.FAVOR_RECIPES_BY_PROF = (type(NS.FAVOR_RECIPES_BY_PROF) == "table") and NS.FAVOR_RECIPES_BY_PROF or {}
VRA.FAVOR_VENDOR_NPC_IDS  = (type(NS.FAVOR_VENDOR_NPC_IDS) == "table")  and NS.FAVOR_VENDOR_NPC_IDS  or {}

local function ResolveFavorNpcID(slug, fallbackID)
    local live = slug and VRA.FAVOR_VENDOR_NPC_IDS and tonumber(VRA.FAVOR_VENDOR_NPC_IDS[slug]) or nil
    return live or fallbackID
end

local function ResolveFavorNpcKey(slug, fallbackID, fallbackStrKey)
    return ResolveFavorNpcID(slug, fallbackID) or fallbackStrKey
end

local function BuildFactionFavorRecipes(profKey, factionRepName)
    local src = VRA.FAVOR_RECIPES_BY_PROF[profKey]
    local out = {}
    if type(src) ~= "table" then return out end
    for _, r in ipairs(src) do
        local copy = {}
        for k, v in pairs(r) do copy[k] = v end
        copy.repFaction = tostring(factionRepName)
        if copy.standing then
            copy.repNote = tostring(factionRepName) .. " - " .. tostring(copy.standing)
        elseif copy.currency then
            copy.repNote = tostring(factionRepName)
        end
        table.insert(out, copy)
    end
    return out
end

VRA.VENDORS_BY_FACTION = {
    Horde = {
        -- Orgrimmar (All Professions — WoW: Forever 1.60.1 mapID 1454 coordinates)
        [3348] = {
            npcID = 3348, name = "Kor'geld", zone = "Orgrimmar", subzone = "The Drag", x = 56.2, y = 34.2, prof = "Alchemy",
            recipes = {
                { itemID = 5642, spellID = 6624, reqSkill = 150, prof = "Alchemy", name = "Recipe: Free Action Potion", bop = false },
                { itemID = 13478, spellID = 17554, reqSkill = 265, prof = "Alchemy", name = "Recipe: Elixir of Superior Defense", bop = false },
            },
        },
        [3364] = {
            npcID = 3364, name = "Borya", zone = "Orgrimmar", subzone = "The Drag", x = 63.0, y = 51.2, prof = "Tailoring",
            recipes = {
                { itemID = 253665, spellID = 1257013, reqSkill = 5, prof = "Tailoring", name = "Pattern: Linen Reagent Bag", bop = false },
                { itemID = 6270, spellID = 7630, reqSkill = 35, prof = "Tailoring", name = "Pattern: Blue Linen Vest", bop = false },
                { itemID = 253668, spellID = 1257017, reqSkill = 70, prof = "Tailoring", name = "Pattern: Woolen Reagent Bag", bop = false },
                { itemID = 6274, spellID = 7639, reqSkill = 75, prof = "Tailoring", name = "Pattern: Blue Overalls", bop = false, limitedStock = true },
                { itemID = 5772, spellID = 6688, reqSkill = 90, prof = "Tailoring", name = "Pattern: Red Woolen Bag", bop = false, limitedStock = true },
                { itemID = 10314, spellID = 12075, reqSkill = 190, prof = "Tailoring", name = "Pattern: Lavender Mageweave Shirt", bop = false },
                { itemID = 10317, spellID = 12080, reqSkill = 195, prof = "Tailoring", name = "Pattern: Pink Mageweave Shirt", bop = false },
            },
        },
        [3413] = {
            npcID = 3413, name = "Sovik", zone = "Orgrimmar", subzone = "Valley of Honor", isMajorCity = true, x = 75.4, y = 25.0, prof = "Engineering",
            recipes = {
                { itemID = 16042, spellID = 19791, reqSkill = 260, prof = "Engineering", name = "Schematic: Thorium Widget", bop = false },
                { itemID = 16041, spellID = 19790, reqSkill = 260, prof = "Engineering", name = "Schematic: Thorium Grenade", bop = false },
                { itemID = 18647, spellID = 23066, reqSkill = 150, prof = "Engineering", name = "Schematic: Red Firework", bop = false },
            },
        },
        [3346] = {
            npcID = 3346, name = "Kithas", zone = "Orgrimmar", subzone = "The Drag", x = 53.6, y = 37.8, prof = "Enchanting",
            recipes = {
                { itemID = 6342, spellID = 7443, reqSkill = 20, prof = "Enchanting", name = "Formula: Enchant Chest - Minor Intellect", bop = false },
                { itemID = 6349, spellID = 7793, reqSkill = 100, prof = "Enchanting", name = "Formula: Enchant 2H Weapon - Lesser Intellect", bop = false },
                { itemID = 20758, spellID = 25124, reqSkill = 5, prof = "Enchanting", name = "Formula: Minor Wizard Oil", bop = false },
                { itemID = 20752, spellID = 25125, reqSkill = 150, prof = "Enchanting", name = "Formula: Minor Mana Oil", bop = false },
                { itemID = 20753, spellID = 25126, reqSkill = 200, prof = "Enchanting", name = "Formula: Lesser Wizard Oil", bop = false },
                { itemID = 22307, spellID = 27658, reqSkill = 190, prof = "Tailoring", name = "Pattern: Enchanted Mageweave Pouch", bop = false },
            },
        },
        [3366] = {
            npcID = 3366, name = "Tamar", zone = "Orgrimmar", subzone = "The Drag", x = 63.1, y = 45.5, prof = "Leatherworking",
            recipes = {
                { itemID = 18731, spellID = 23190, reqSkill = 125, prof = "Leatherworking", name = "Pattern: Heavy Leather Ball", bop = false },
            },
        },
        [3400] = {
            npcID = 3400, name = "Xen'to", zone = "Orgrimmar", subzone = "The Drag", x = 57.5, y = 53.2, prof = "Cooking",
            recipes = {
                { itemID = 21099, spellID = 25704, reqSkill = 80, prof = "Cooking", name = "Recipe: Smoked Sagefish", bop = false },
                { itemID = 21219, spellID = 25954, reqSkill = 175, prof = "Cooking", name = "Recipe: Sagefish Delight", bop = false },
            },
        },
        [3333] = {
            npcID = 3333, name = "Shankys", zone = "Orgrimmar", subzone = "Valley of Honor", x = 70.0, y = 29.8, prof = "Cooking",
            recipes = {
                { itemID = 6368, spellID = 7827, reqSkill = 50, prof = "Cooking", name = "Recipe: Rainbow Fin Albacore", bop = false },
                { itemID = 17062, spellID = 20916, reqSkill = 175, prof = "Cooking", name = "Recipe: Mithril Head Trout", bop = false },
                { itemID = 6369, spellID = 7828, reqSkill = 175, prof = "Cooking", name = "Recipe: Rockscale Cod", bop = false },
            },
        },
        -- Thunder Bluff
        [3005] = {
            npcID = 3005, name = "Mahu", zone = "Thunder Bluff", subzone = "Middle Rise", x = 43.6, y = 44.4, prof = "Leatherworking & Tailoring",
            recipes = {
                { itemID = 252784, spellID = 1255123, reqSkill = 80, prof = "Leatherworking", name = "Pattern: Forceful Medium Armor Kit", bop = false },
                { itemID = 252783, spellID = 1255124, reqSkill = 80, prof = "Leatherworking", name = "Pattern: Mystic Medium Armor Kit", bop = false },
                { itemID = 252812, spellID = 1255095, reqSkill = 135, prof = "Leatherworking", name = "Pattern: Forceful Heavy Armor Kit", bop = false },
                { itemID = 252811, spellID = 1255096, reqSkill = 135, prof = "Leatherworking", name = "Pattern: Mystic Heavy Armor Kit", bop = false },
                { itemID = 253665, spellID = 1257013, reqSkill = 5, prof = "Tailoring", name = "Pattern: Linen Reagent Bag", bop = false },
                { itemID = 5771, spellID = 6686, reqSkill = 50, prof = "Tailoring", name = "Pattern: Red Linen Bag", bop = false },
                { itemID = 253668, spellID = 1257017, reqSkill = 70, prof = "Tailoring", name = "Pattern: Woolen Reagent Bag", bop = false },
                { itemID = 5772, spellID = 6688, reqSkill = 90, prof = "Tailoring", name = "Pattern: Red Woolen Bag", bop = false, limitedStock = true },
                { itemID = 10325, spellID = 12091, reqSkill = 140, prof = "Tailoring", name = "Pattern: White Wedding Dress", bop = false },
                { itemID = 10311, spellID = 12064, reqSkill = 185, prof = "Tailoring", name = "Pattern: Orange Martial Shirt", bop = false },
            },
        },
        [3027] = {
            npcID = 3027, name = "Naal Mistrunner", zone = "Thunder Bluff", subzone = "High Rise", x = 51.0, y = 52.5, prof = "Cooking",
            recipes = {
                { itemID = 6328, spellID = 7753, reqSkill = 50, prof = "Cooking", name = "Recipe: Longjaw Mud Snapper", bop = false },
                { itemID = 21099, spellID = 25704, reqSkill = 80, prof = "Cooking", name = "Recipe: Smoked Sagefish", bop = false },
                { itemID = 6330, spellID = 7755, reqSkill = 100, prof = "Cooking", name = "Recipe: Bristle Whisker Catfish", bop = false },
                { itemID = 21219, spellID = 25954, reqSkill = 175, prof = "Cooking", name = "Recipe: Sagefish Delight", bop = false },
            },
        },
        [3029] = {
            npcID = 3029, name = "Sewa Mistrunner", zone = "Thunder Bluff", subzone = "Lower Rise", x = 55.8, y = 47.0, prof = "Cooking",
            recipes = {
                { itemID = 6325, spellID = 7751, reqSkill = 1, prof = "Cooking", name = "Recipe: Brilliant Smallfish", bop = false },
                { itemID = 6330, spellID = 7755, reqSkill = 100, prof = "Cooking", name = "Recipe: Bristle Whisker Catfish", bop = false },
            },
        },
        -- Undercity
        [4610] = {
            npcID = 4610, name = "Algernon", zone = "Undercity", subzone = "Apothecarium", x = 51.7, y = 74.7, prof = "Alchemy",
            recipes = {
                { itemID = 9301, spellID = 11476, reqSkill = 250, prof = "Alchemy", name = "Recipe: Elixir of Shadow Power", bop = false },
                { itemID = 13477, spellID = 17553, reqSkill = 260, prof = "Alchemy", name = "Recipe: Superior Mana Potion", bop = false },
            },
        },
        [4553] = {
            npcID = 4553, name = "Ronald Burch", zone = "Undercity", subzone = "Trade Quarter", x = 62.4, y = 43.2, prof = "Cooking",
            recipes = {
                { itemID = 6368, spellID = 7827, reqSkill = 50, prof = "Cooking", name = "Recipe: Rainbow Fin Albacore", bop = false },
            },
        },
        -- Horde Outdoor Zone Vendors
        [13476] = {
            npcID = 13476, name = "Balai Lok'Wein", zone = "Dustwallow Marsh", subzone = "Brackenwall Village", x = 36.4, y = 30.4, prof = "First Aid",
            recipes = {
                { itemID = 16084, spellID = 19903, reqSkill = 125, prof = "First Aid", name = "Expert First Aid - Under Wraps", bop = false, isBook = true, unlockCap = 225 },
                { itemID = 16112, spellID = 7929, reqSkill = 180, prof = "First Aid", name = "Manual: Heavy Silk Bandage", bop = false },
                { itemID = 16113, spellID = 10840, reqSkill = 210, prof = "First Aid", name = "Manual: Mageweave Bandage", bop = false },
            },
        },
        [12043] = {
            npcID = 12043, name = "Kulwia", zone = "Stonetalon Mountains", subzone = "Sun Rock Retreat", x = 45.4, y = 59.3, prof = "Enchanting",
            recipes = {
                { itemID = 11039, spellID = 13419, reqSkill = 110, prof = "Enchanting", name = "Formula: Enchant Cloak - Minor Agility", bop = true, limitedStock = true },
                { itemID = 11101, spellID = 13536, reqSkill = 140, prof = "Enchanting", name = "Formula: Enchant Bracer - Lesser Strength", bop = false },
            },
        },
        [2698] = {
            npcID = 2698, name = "George Candarte", zone = "Hillsbrad Foothills", subzone = "Thoradin's Wall", x = 92.0, y = 38.2, prof = "Leatherworking",
            recipes = {
                { itemID = 7613, spellID = 3772, reqSkill = 130, prof = "Leatherworking", name = "Pattern: Green Leather Armor", bop = true, limitedStock = true },
            },
        },
        [1146] = {
            npcID = 1146, name = "Vharr", zone = "Stranglethorn Vale", subzone = "Grom'gol Base Camp", x = 32.6, y = 28.0, prof = "Blacksmithing",
            recipes = {
                { itemID = 12164, spellID = 3498, reqSkill = 160, prof = "Blacksmithing", name = "Plans: Massive Iron Axe", bop = true, limitedStock = true },
                { itemID = 3868, spellID = 3497, reqSkill = 175, prof = "Blacksmithing", name = "Plans: Frost Tiger Blade", bop = false, limitedStock = true },
            },
        },
        -- Non-Capital Horde Towns & Outposts
        [3482] = {
            npcID = 3482, name = "Tari'qa", zone = "The Barrens", subzone = "The Crossroads", isMajorCity = false, x = 51.6, y = 30.0, prof = "Cooking",
            recipes = {
                { itemID = 5488, spellID = 6418, reqSkill = 100, prof = "Cooking", name = "Recipe: Crispy Lizard Tail", bop = false },
                { itemID = 5486, spellID = 6416, reqSkill = 50, prof = "Cooking", name = "Recipe: Strider Stew", bop = false },
            },
        },
        [3489] = {
            npcID = 3489, name = "Zargh", zone = "The Barrens", subzone = "The Crossroads", isMajorCity = false, x = 52.6, y = 29.8, prof = "Cooking",
            recipes = {
                { itemID = 3735, spellID = 3398, reqSkill = 125, prof = "Cooking", name = "Recipe: Hot Lion Chops", bop = true },
            },
        },
        [3077] = {
            npcID = 3077, name = "Mahnott Roughwound", zone = "Mulgore", subzone = "Bloodhoof Village", isMajorCity = false, x = 45.6, y = 58.6, prof = "Blacksmithing",
            recipes = {
                { itemID = 2882, spellID = 3330, reqSkill = 100, prof = "Blacksmithing", name = "Plans: Silvered Bronze Shoulders", bop = false },
                { itemID = 6047, spellID = 3503, reqSkill = 165, prof = "Blacksmithing", name = "Plans: Golden Scale Coif", bop = true },
            },
        },
        [5944] = {
            npcID = 5944, name = "Yonada", zone = "The Barrens", subzone = "Camp Taurajo", isMajorCity = false, x = 45.0, y = 59.2, prof = "Tailoring",
            recipes = {
                { itemID = 6274, spellID = 7639, reqSkill = 75, prof = "Tailoring", name = "Pattern: Blue Overalls", bop = false, limitedStock = true },
                { itemID = 5772, spellID = 6688, reqSkill = 90, prof = "Tailoring", name = "Pattern: Red Woolen Bag", bop = false, limitedStock = true },
            },
        },
        [4877] = {
            npcID = 4877, name = "Jandia", zone = "Thousand Needles", subzone = "Freewind Post", isMajorCity = false, x = 46.1, y = 51.5, prof = "Cooking",
            recipes = {
                { itemID = 12226, spellID = 15935, reqSkill = 1, prof = "Cooking", name = "Recipe: Crispy Bat Wing", bop = false },
            },
        },
        [4878] = {
            npcID = 4878, name = "Montarr", zone = "Thousand Needles", subzone = "Freewind Post", isMajorCity = false, x = 45.2, y = 50.6, prof = "Alchemy",
            recipes = {
                { itemID = 6068, spellID = 3449, reqSkill = 165, prof = "Alchemy", name = "Recipe: Shadow Oil", bop = true, limitedStock = true },
            },
        },
        [4879] = {
            npcID = 4879, name = "Ogg'marr", zone = "Dustwallow Marsh", subzone = "Brackenwall Village", isMajorCity = false, x = 36.7, y = 31.0, prof = "Cooking",
            recipes = {
                { itemID = 20075, spellID = 24418, reqSkill = 150, prof = "Cooking", name = "Recipe: Heavy Crocolisk Stew", bop = false },
            },
        },
        [1148] = {
            npcID = 1148, name = "Nerrist", zone = "Stranglethorn Vale", subzone = "Grom'gol Base Camp", isMajorCity = false, x = 32.6, y = 29.2, prof = "Cooking",
            recipes = {
                { itemID = 12231, spellID = 15861, reqSkill = 175, prof = "Cooking", name = "Recipe: Jungle Stew", bop = true },
                { itemID = 12228, spellID = 15855, reqSkill = 175, prof = "Cooking", name = "Recipe: Roast Raptor", bop = true },
            },
        },
        [2393] = {
            npcID = 2393, name = "Christoph Jeffcoat", zone = "Hillsbrad Foothills", subzone = "Tarren Mill", isMajorCity = false, x = 62.3, y = 19.0, prof = "Alchemy & Leatherworking",
            recipes = {
                { itemID = 6054, spellID = 7256, reqSkill = 135, prof = "Alchemy", name = "Recipe: Shadow Protection Potion", bop = true },
                { itemID = 5788, spellID = 6704, reqSkill = 145, prof = "Leatherworking", name = "Pattern: Thick Murloc Armor", bop = true },
            },
        },
        [2397] = {
            npcID = 2397, name = "Derak Nightfall", zone = "Hillsbrad Foothills", subzone = "Tarren Mill", isMajorCity = false, x = 63.0, y = 19.4, prof = "Cooking",
            recipes = {
                { itemID = 6330, spellID = 7755, reqSkill = 100, prof = "Cooking", name = "Recipe: Bristle Whisker Catfish", bop = false },
                { itemID = 21099, spellID = 25704, reqSkill = 80, prof = "Cooking", name = "Recipe: Smoked Sagefish", bop = false },
                { itemID = 21219, spellID = 25954, reqSkill = 175, prof = "Cooking", name = "Recipe: Sagefish Delight", bop = false },
            },
        },
        [2821] = {
            npcID = 2821, name = "Keena", zone = "Arathi Highlands", subzone = "Hammerfall", isMajorCity = false, x = 74.0, y = 32.6, prof = "Cooking / Enchanting / Leatherworking",
            recipes = {
                { itemID = 3682, spellID = 3376, reqSkill = 130, prof = "Cooking", name = "Recipe: Curiously Tasty Omelet", bop = false },
                { itemID = 12228, spellID = 15855, reqSkill = 175, prof = "Cooking", name = "Recipe: Roast Raptor", bop = true },
                { itemID = 11163, spellID = 13646, reqSkill = 170, prof = "Enchanting", name = "Formula: Enchant Bracer - Lesser Deflection", bop = true },
                { itemID = 5973, spellID = 7149, reqSkill = 145, prof = "Leatherworking", name = "Pattern: Barbaric Leggings", bop = true },
            },
        },
        [6574] = {
            npcID = 6574, name = "Jun'ha", zone = "Arathi Highlands", subzone = "Hammerfall", isMajorCity = false, x = 72.7, y = 36.5, prof = "Tailoring",
            recipes = {
                { itemID = 7089, spellID = 8786, reqSkill = 140, prof = "Tailoring", name = "Pattern: Azure Silk Cloak", bop = true, limitedStock = true },
            },
        },
        -- Tunkk (Hammerfall Limited-Supply BoE vendor; hidden from default alerts unless WOWEngineDB.showLimitedSupplyVendors = true)
        [2819] = {
            npcID = 2819, name = "Tunkk", zone = "Arathi Highlands", subzone = "Hammerfall", isMajorCity = false, x = 74.9, y = 34.6, prof = "Leatherworking",
            locationNote = "Inside the house with a hole in the roof", limitedSupply = true,
            recipes = {
                { itemID = 13287, spellID = 4096, reqSkill = 140, prof = "Leatherworking", name = "Pattern: Raptor Hide Harness", bop = false, repNote = "Limited Supply" },
            },
        },
        [2806] = {
            npcID = 2806, name = "Bale", zone = "Felwood", subzone = "Bloodvenom Post", isMajorCity = false, x = 34.6, y = 53.0, prof = "Alchemy",
            recipes = {
                { itemID = 13478, spellID = 17554, reqSkill = 265, prof = "Alchemy", name = "Recipe: Elixir of Superior Defense", bop = false },
                { itemID = 14634, spellID = 3454, reqSkill = 200, prof = "Alchemy", name = "Recipe: Frost Oil", bop = true },
            },
        },
        [8145] = {
            npcID = 8145, name = "Sheendra Tallgrass", zone = "Feralas", subzone = "Camp Mojache", isMajorCity = false, x = 74.6, y = 42.8, prof = "Cooking",
            recipes = {
                { itemID = 12229, spellID = 15856, reqSkill = 175, prof = "Cooking", name = "Recipe: Hot Wolf Ribs", bop = true },
                { itemID = 13947, spellID = 18245, reqSkill = 275, prof = "Cooking", name = "Recipe: Lobster Stew", bop = false },
                { itemID = 13948, spellID = 18246, reqSkill = 275, prof = "Cooking", name = "Recipe: Mightfish Steak", bop = false },
                { itemID = 13949, spellID = 18247, reqSkill = 275, prof = "Cooking", name = "Recipe: Baked Salmon", bop = false },
            },
        },
        [12033] = {
            npcID = 12033, name = "Wulan", zone = "Desolace", subzone = "Shadowprey Village", isMajorCity = false, x = 26.2, y = 69.8, prof = "Cooking",
            recipes = {
                { itemID = 21099, spellID = 25704, reqSkill = 80, prof = "Cooking", name = "Recipe: Smoked Sagefish", bop = false },
                { itemID = 17062, spellID = 20916, reqSkill = 175, prof = "Cooking", name = "Recipe: Mithril Head Trout", bop = false },
                { itemID = 6369, spellID = 7828, reqSkill = 175, prof = "Cooking", name = "Recipe: Rockscale Cod", bop = false },
            },
        },
        -- Starter & Mid-Zone Horde Vendors (Tirisfal / Durotar / Mulgore / Silverpine / Swamp of Sorrows)
        [3550] = {
            npcID = 3550, name = "Martine Tramblay", zone = "Tirisfal Glades", subzone = "Death's Watch Waystation", isMajorCity = false, x = 65.8, y = 59.6, prof = "Cooking",
            recipes = {
                { itemID = 6325, spellID = 7751, reqSkill = 1, prof = "Cooking", name = "Recipe: Brilliant Smallfish", bop = false },
                { itemID = 6326, spellID = 7752, reqSkill = 1, prof = "Cooking", name = "Recipe: Slitherskin Mackerel", bop = false },
            },
        },
        [3522] = {
            npcID = 3522, name = "Constance Brisboise", zone = "Tirisfal Glades", subzone = "Cold Hearth Manor", isMajorCity = false, x = 52.6, y = 55.6, prof = "Tailoring",
            locationNote = "Inside Cold Hearth Manor (Brill)",
            recipes = {
                { itemID = 6270, spellID = 7630, reqSkill = 35, prof = "Tailoring", name = "Pattern: Blue Linen Vest", bop = false },
            },
        },
        [3081] = {
            npcID = 3081, name = "Wunna Darkmane", zone = "Mulgore", subzone = "Bloodhoof Village", isMajorCity = false, x = 45.6, y = 61.7, prof = "Cooking",
            recipes = {
                { itemID = 5484, spellID = 6414, reqSkill = 35, prof = "Cooking", name = "Recipe: Roasted Kodo Meat", bop = false },
            },
        },
        [3881] = {
            npcID = 3881, name = "Grimtak", zone = "Durotar", subzone = "Razor Hill", isMajorCity = false, x = 51.2, y = 42.6, prof = "Cooking",
            recipes = {
                { itemID = 5483, spellID = 6413, reqSkill = 20, prof = "Cooking", name = "Recipe: Scorpid Surprise", bop = false },
            },
        },
        [3556] = {
            npcID = 3556, name = "Andrew Hilbert", zone = "Silverpine Forest", subzone = "The Sepulcher", isMajorCity = false, x = 43.2, y = 40.6, prof = "Tailoring / Leatherworking / Cooking",
            recipes = {
                { itemID = 6272, spellID = 7633, reqSkill = 45, prof = "Tailoring", name = "Pattern: Blue Linen Robe", bop = false },
                { itemID = 5786, spellID = 6702, reqSkill = 65, prof = "Leatherworking", name = "Pattern: Murloc Scale Belt", bop = true },
                { itemID = 5787, spellID = 6703, reqSkill = 70, prof = "Leatherworking", name = "Pattern: Murloc Scale Breastplate", bop = true },
                { itemID = 5771, spellID = 6686, reqSkill = 50, prof = "Tailoring", name = "Pattern: Red Linen Bag", bop = false },
                { itemID = 6892, spellID = 8607, reqSkill = 40, prof = "Cooking", name = "Recipe: Smoked Bear Meat", bop = false },
            },
        },
        [5757] = {
            npcID = 5757, name = "Lilly", zone = "Silverpine Forest", subzone = "The Sepulcher", isMajorCity = false, x = 43.0, y = 50.8, prof = "Enchanting & Tailoring",
            recipes = {
                { itemID = 20758, spellID = 25124, reqSkill = 5, prof = "Enchanting", name = "Formula: Minor Wizard Oil", bop = false },
                { itemID = 20752, spellID = 25125, reqSkill = 150, prof = "Enchanting", name = "Formula: Minor Mana Oil", bop = false },
                { itemID = 20753, spellID = 25126, reqSkill = 200, prof = "Enchanting", name = "Formula: Lesser Wizard Oil", bop = false },
                { itemID = 6342, spellID = 7443, reqSkill = 20, prof = "Enchanting", name = "Formula: Enchant Chest - Minor Intellect", bop = false },
                { itemID = 22307, spellID = 27658, reqSkill = 190, prof = "Tailoring", name = "Pattern: Enchanted Mageweave Pouch", bop = false },
            },
        },
        [5748] = {
            npcID = 5748, name = "Killian Sanatha", zone = "Silverpine Forest", subzone = "North Tide's Run", isMajorCity = false, x = 33.0, y = 17.8, prof = "Cooking",
            recipes = {
                { itemID = 6328, spellID = 7753, reqSkill = 50, prof = "Cooking", name = "Recipe: Longjaw Mud Snapper", bop = false },
                { itemID = 6368, spellID = 7827, reqSkill = 50, prof = "Cooking", name = "Recipe: Rainbow Fin Albacore", bop = false },
            },
        },
        [12962] = {
            npcID = 12962, name = "Wik'Tar", zone = "Ashenvale", subzone = "Zoram'gar Outpost", isMajorCity = false, x = 11.8, y = 34.0, prof = "Cooking",
            recipes = {
                { itemID = 17062, spellID = 20916, reqSkill = 175, prof = "Cooking", name = "Recipe: Mithril Head Trout", bop = false },
                { itemID = 6369, spellID = 7828, reqSkill = 175, prof = "Cooking", name = "Recipe: Rockscale Cod", bop = false },
            },
        },
        [9636] = {
            npcID = 9636, name = "Kireena", zone = "Desolace", subzone = "Ghost Walker Post", isMajorCity = false, x = 51.0, y = 53.4, prof = "Cooking",
            recipes = {
                { itemID = 12233, spellID = 15865, reqSkill = 175, prof = "Cooking", name = "Recipe: Mystery Stew", bop = true },
                { itemID = 12240, spellID = 15910, reqSkill = 200, prof = "Cooking", name = "Recipe: Heavy Kodo Stew", bop = true },
            },
        },
        [8878] = {
            npcID = 8878, name = "Muuran", zone = "Desolace", subzone = "Ghost Walker Post", isMajorCity = false, x = 55.6, y = 56.6, prof = "Blacksmithing",
            recipes = {
                { itemID = 7995, spellID = 9937, reqSkill = 190, prof = "Blacksmithing", name = "Plans: Mithril Plate Bracers", bop = true },
            },
        },
        [7854] = {
            npcID = 7854, name = "Jangdor Swiftstrider", zone = "Feralas", subzone = "Camp Mojache", isMajorCity = false, x = 74.4, y = 42.8, prof = "Leatherworking",
            recipes = {
                { itemID = 7451, spellID = 9202, reqSkill = 165, prof = "Leatherworking", name = "Pattern: Green Whelp Bracers", bop = true },
                { itemID = 8385, spellID = 10509, reqSkill = 180, prof = "Leatherworking", name = "Pattern: Turtle Scale Gloves", bop = true },
                { itemID = 15734, spellID = 19061, reqSkill = 245, prof = "Leatherworking", name = "Pattern: Living Shoulders", bop = false },
            },
        },
        [8158] = {
            npcID = 8158, name = "Bronk", zone = "Feralas", subzone = "Camp Mojache", isMajorCity = false, x = 76.0, y = 43.4, prof = "Alchemy",
            recipes = {
                { itemID = 6057, spellID = 7259, reqSkill = 190, prof = "Alchemy", name = "Recipe: Nature Protection Potion", bop = true },
                { itemID = 9302, spellID = 11473, reqSkill = 245, prof = "Alchemy", name = "Recipe: Ghost Dye", bop = true },
            },
        },
        [8176] = {
            npcID = 8176, name = "Gharash", zone = "Swamp of Sorrows", subzone = "Stonard", isMajorCity = false, x = 45.5, y = 51.6, prof = "Blacksmithing",
            recipes = {
                { itemID = 7995, spellID = 9937, reqSkill = 190, prof = "Blacksmithing", name = "Plans: Mithril Plate Bracers", bop = true },
            },
        },
        [8177] = {
            npcID = 8177, name = "Rartar", zone = "Swamp of Sorrows", subzone = "Stonard", isMajorCity = false, x = 45.4, y = 57.0, prof = "Alchemy",
            recipes = {
                { itemID = 6054, spellID = 7256, reqSkill = 135, prof = "Alchemy", name = "Recipe: Shadow Protection Potion", bop = true },
                { itemID = 13478, spellID = 17554, reqSkill = 265, prof = "Alchemy", name = "Recipe: Elixir of Superior Defense", bop = false },
            },
        },
        [14740] = {
            npcID = 14740, name = "Katoom the Angler", zone = "The Hinterlands", subzone = "Revantusk Village", isMajorCity = false, x = 80.3, y = 81.4, prof = "Cooking",
            recipes = {
                { itemID = 6369, spellID = 7828, reqSkill = 175, prof = "Cooking", name = "Recipe: Rockscale Cod", bop = false },
                { itemID = 17062, spellID = 20916, reqSkill = 175, prof = "Cooking", name = "Recipe: Mithril Head Trout", bop = false },
                { itemID = 16767, spellID = 20626, reqSkill = 225, prof = "Cooking", name = "Recipe: Undermine Clam Chowder", bop = true },
            },
        },
        [4083] = {
            npcID = 4083, name = "Jeeda", zone = "Stonetalon Mountains", subzone = "Sun Rock Retreat", isMajorCity = false, x = 47.6, y = 61.6, prof = "Alchemy",
            recipes = {
                { itemID = 6055, spellID = 7257, reqSkill = 165, prof = "Alchemy", name = "Recipe: Fire Protection Potion", bop = true },
                { itemID = 5640, spellID = 6617, reqSkill = 60, prof = "Alchemy", name = "Recipe: Rage Potion", bop = false },
            },
        },
        [989] = {
            npcID = 989, name = "Banalash", zone = "Swamp of Sorrows", subzone = "Stonard", isMajorCity = false, x = 44.6, y = 56.8, prof = "Cooking",
            recipes = {
                { itemID = 12233, spellID = 15865, reqSkill = 175, prof = "Cooking", name = "Recipe: Mystery Stew", bop = true },
            },
        },
        -- WoW: Forever Horde Merchant's Favor Camp (The Barrens, West of Crossroads — Durotar Supply and Logistics)
        [ResolveFavorNpcKey("apothecary_durelle", 248196, "favor:horde:apothecary_durelle")] = {
            npcID = ResolveFavorNpcID("apothecary_durelle", 248196), name = "Apothecary Durelle", zone = "The Barrens", subzone = "Durotar Supply and Logistics", x = 49.8, y = 29.5, prof = "Alchemy",
            currency = "Merchant's Favor", repFaction = "Durotar Supply and Logistics", repNote = "Durotar Supply and Logistics — Alchemy Recipes (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Alchemy", "Durotar Supply and Logistics"),
        },
        [ResolveFavorNpcKey("gormak", 248197, "favor:horde:gormak")] = {
            npcID = ResolveFavorNpcID("gormak", 248197), name = "Gor'mak", zone = "The Barrens", subzone = "Durotar Supply and Logistics", x = 49.8, y = 29.6, prof = "Blacksmithing",
            currency = "Merchant's Favor", repFaction = "Durotar Supply and Logistics", repNote = "Durotar Supply and Logistics — Blacksmithing Plans (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Blacksmithing", "Durotar Supply and Logistics"),
        },
        [ResolveFavorNpcKey("beneris", 248199, "favor:horde:beneris")] = {
            npcID = ResolveFavorNpcID("beneris", 248199), name = "Beneris", zone = "The Barrens", subzone = "Durotar Supply and Logistics", x = 49.6, y = 29.8, prof = "Enchanting",
            currency = "Merchant's Favor", repFaction = "Durotar Supply and Logistics", repNote = "Durotar Supply and Logistics — Enchanting Formulas (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Enchanting", "Durotar Supply and Logistics"),
        },
        [ResolveFavorNpcKey("fizzlefuse", 248200, "favor:horde:fizzlefuse")] = {
            npcID = ResolveFavorNpcID("fizzlefuse", 248200), name = "Fizzlefuse", zone = "The Barrens", subzone = "Durotar Supply and Logistics", x = 49.8, y = 29.6, prof = "Engineering",
            currency = "Merchant's Favor", repFaction = "Durotar Supply and Logistics", repNote = "Durotar Supply and Logistics — Engineering Schematics (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Engineering", "Durotar Supply and Logistics"),
        },
        [ResolveFavorNpcKey("pawani", 248201, "favor:horde:pawani")] = {
            npcID = ResolveFavorNpcID("pawani", 248201), name = "Pawani", zone = "The Barrens", subzone = "Durotar Supply and Logistics", x = 49.6, y = 29.6, prof = "Leatherworking",
            currency = "Merchant's Favor", repFaction = "Durotar Supply and Logistics", repNote = "Durotar Supply and Logistics — Leatherworking Patterns (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Leatherworking", "Durotar Supply and Logistics"),
        },
        [ResolveFavorNpcKey("jimbek", 248202, "favor:horde:jimbek")] = {
            npcID = ResolveFavorNpcID("jimbek", 248202), name = "Jim'bek", zone = "The Barrens", subzone = "Durotar Supply and Logistics", x = 49.6, y = 29.5, prof = "Tailoring",
            currency = "Merchant's Favor", repFaction = "Durotar Supply and Logistics", repNote = "Durotar Supply and Logistics — Tailoring Patterns (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Tailoring", "Durotar Supply and Logistics"),
        },
        [ResolveFavorNpcKey("azabek", 248198, "favor:horde:azabek")] = {
            npcID = ResolveFavorNpcID("azabek", 248198), name = "Aza'bek", zone = "The Barrens", subzone = "Durotar Supply and Logistics", x = 49.6, y = 29.4, prof = "Cooking",
            currency = "Merchant's Favor", repFaction = "Durotar Supply and Logistics", repNote = "Durotar Supply and Logistics — Cooking Recipes (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Cooking", "Durotar Supply and Logistics"),
        },
        -- Feast of Winter Veil — Smokywood Pastures (Horde: Dec 15 - Jan 2; 1.60.1.71139 verified)
        [13420] = {
            npcID = 13420, name = "Penney Copperpinch", zone = "Orgrimmar", subzone = "Valley of Strength", isMajorCity = true, mapID = 1454, x = 53.1, y = 66.0, prof = "Multi", event = "Feast of Winter Veil",
            recipes = {
                { itemID = 17200, spellID = 21143, reqSkill = 1,   prof = "Cooking",        name = "Recipe: Gingerbread Cookie",    bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 17201, spellID = 21144, reqSkill = 35,  prof = "Cooking",        name = "Recipe: Egg Nog",               bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34261, spellID = 44950, reqSkill = 250, prof = "Tailoring",      name = "Pattern: Green Winter Clothes", bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34262, spellID = 44953, reqSkill = 285, prof = "Leatherworking", name = "Pattern: Winter Boots",         bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
            },
        },
        [13429] = {
            npcID = 13429, name = "Nardstrum Copperpinch", zone = "Undercity", subzone = "Trade Quarter", isMajorCity = true, mapID = 1458, x = 68.1, y = 38.9, prof = "Multi", event = "Feast of Winter Veil",
            recipes = {
                { itemID = 17200, spellID = 21143, reqSkill = 1,   prof = "Cooking",        name = "Recipe: Gingerbread Cookie",    bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 17201, spellID = 21144, reqSkill = 35,  prof = "Cooking",        name = "Recipe: Egg Nog",               bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34261, spellID = 44950, reqSkill = 250, prof = "Tailoring",      name = "Pattern: Green Winter Clothes", bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34262, spellID = 44953, reqSkill = 285, prof = "Leatherworking", name = "Pattern: Winter Boots",         bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
            },
        },
        [13432] = {
            npcID = 13432, name = "Seersa Copperpinch", zone = "Thunder Bluff", subzone = "Lower Rise", isMajorCity = true, mapID = 1456, x = 43.9, y = 59.1, prof = "Multi", event = "Feast of Winter Veil",
            recipes = {
                { itemID = 17200, spellID = 21143, reqSkill = 1,   prof = "Cooking",        name = "Recipe: Gingerbread Cookie",    bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 17201, spellID = 21144, reqSkill = 35,  prof = "Cooking",        name = "Recipe: Egg Nog",               bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34261, spellID = 44950, reqSkill = 250, prof = "Tailoring",      name = "Pattern: Green Winter Clothes", bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34262, spellID = 44953, reqSkill = 285, prof = "Leatherworking", name = "Pattern: Winter Boots",         bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
            },
        },
    },

    Alliance = {
        -- Stormwind City
        [1313] = {
            npcID = 1313, name = "Maria Lumere", zone = "Stormwind", subzone = "Mage Quarter", x = 55.6, y = 85.6, prof = "Alchemy",
            recipes = {
                { itemID = 9301, spellID = 11476, reqSkill = 250, prof = "Alchemy", name = "Recipe: Elixir of Shadow Power", bop = false },
            },
        },
        [1347] = {
            npcID = 1347, name = "Alexandra Bolero", zone = "Stormwind", subzone = "Mage Quarter", x = 53.2, y = 81.4, prof = "Tailoring",
            recipes = {
                { itemID = 6274, spellID = 7639, reqSkill = 75, prof = "Tailoring", name = "Pattern: Blue Overalls", bop = false, limitedStock = true },
                { itemID = 10325, spellID = 12091, reqSkill = 140, prof = "Tailoring", name = "Pattern: White Wedding Dress", bop = false },
            },
        },
        [340] = {
            npcID = 340, name = "Kendor Kabonka", zone = "Stormwind", subzone = "Old Town", x = 76.6, y = 53.6, prof = "Cooking",
            recipes = {
                { itemID = 2889, spellID = 2795, reqSkill = 25, prof = "Cooking", name = "Recipe: Beer Basted Boar Ribs", bop = false },
                { itemID = 2697, spellID = 2542, reqSkill = 50, prof = "Cooking", name = "Recipe: Goretusk Liver Pie", bop = false },
                { itemID = 728, spellID = 2543, reqSkill = 75, prof = "Cooking", name = "Recipe: Westfall Stew", bop = false },
                { itemID = 3682, spellID = 3376, reqSkill = 130, prof = "Cooking", name = "Recipe: Curiously Tasty Omelet", bop = false },
            },
        },
        -- Ironforge
        [5178] = {
            npcID = 5178, name = "Soolie Berryfizz", zone = "Ironforge", subzone = "Tinker Town", x = 66.4, y = 54.5, prof = "Alchemy",
            recipes = {
                { itemID = 5642, spellID = 6624, reqSkill = 150, prof = "Alchemy", name = "Recipe: Free Action Potion", bop = false },
                { itemID = 5640, spellID = 6617, reqSkill = 60, prof = "Alchemy", name = "Recipe: Rage Potion", bop = false },
            },
        },
        [5175] = {
            npcID = 5175, name = "Gearcutter Cogspinner", zone = "Ironforge", subzone = "Tinker Town", x = 67.8, y = 43.2, prof = "Engineering",
            recipes = {
                { itemID = 7560, spellID = 9269, reqSkill = 125, prof = "Engineering", name = "Schematic: Gnomish Universal Remote", bop = true },
                { itemID = 14639, spellID = 3952, reqSkill = 140, prof = "Engineering", name = "Schematic: Minor Recombobulator", bop = false },
            },
        },
        [8681] = {
            npcID = 8681, name = "Outfitter Eric", zone = "Ironforge", subzone = "Great Forge", x = 43.2, y = 29.2, prof = "Tailoring",
            recipes = {
                { itemID = 10321, spellID = 12085, reqSkill = 200, prof = "Tailoring", name = "Pattern: Tuxedo Shirt", bop = false },
                { itemID = 10323, spellID = 12089, reqSkill = 140, prof = "Tailoring", name = "Pattern: Tuxedo Pants", bop = false },
                { itemID = 10326, spellID = 12093, reqSkill = 140, prof = "Tailoring", name = "Pattern: Tuxedo Jacket", bop = false },
            },
        },
        -- Darnassus
        [4226] = {
            npcID = 4226, name = "Ulthir", zone = "Darnassus", subzone = "Craftsmen's Terrace", x = 55.6, y = 24.5, prof = "Alchemy",
            recipes = {
                { itemID = 5642, spellID = 6624, reqSkill = 150, prof = "Alchemy", name = "Recipe: Free Action Potion", bop = false },
                { itemID = 5643, spellID = 6618, reqSkill = 175, prof = "Alchemy", name = "Recipe: Great Rage Potion", bop = false },
                { itemID = 13477, spellID = 17553, reqSkill = 260, prof = "Alchemy", name = "Recipe: Superior Mana Potion", bop = false },
            },
        },
        [4168] = {
            npcID = 4168, name = "Elynna", zone = "Darnassus", subzone = "Craftsmen's Terrace", x = 64.4, y = 21.6, prof = "Tailoring",
            recipes = {
                { itemID = 6270, spellID = 7630, reqSkill = 35, prof = "Tailoring", name = "Pattern: Blue Linen Vest", bop = false },
                { itemID = 6274, spellID = 7639, reqSkill = 75, prof = "Tailoring", name = "Pattern: Blue Overalls", bop = false, limitedStock = true },
                { itemID = 6275, spellID = 7643, reqSkill = 90, prof = "Tailoring", name = "Pattern: Greater Adept's Robe", bop = false },
            },
        },
        [4229] = {
            npcID = 4229, name = "Mythrin'dir", zone = "Darnassus", subzone = "Craftsmen's Terrace", x = 61.0, y = 17.6, prof = "Enchanting",
            recipes = {
                { itemID = 11101, spellID = 13536, reqSkill = 140, prof = "Enchanting", name = "Formula: Enchant Bracer - Lesser Strength", bop = false },
                { itemID = 11152, spellID = 13620, reqSkill = 145, prof = "Enchanting", name = "Formula: Enchant Gloves - Fishing", bop = false },
            },
        },
        -- Alliance Outdoor Zone Vendors
        [2805] = {
            npcID = 2805, name = "Deneb Walker", zone = "Arathi Highlands", subzone = "Stromgarde Keep", isMajorCity = false, x = 27.0, y = 58.8, prof = "First Aid",
            recipes = {
                { itemID = 16084, spellID = 19903, reqSkill = 125, prof = "First Aid", name = "Expert First Aid - Under Wraps", bop = false, isBook = true, unlockCap = 225 },
                { itemID = 16112, spellID = 7929, reqSkill = 180, prof = "First Aid", name = "Manual: Heavy Silk Bandage", bop = false },
                { itemID = 16113, spellID = 10840, reqSkill = 210, prof = "First Aid", name = "Manual: Mageweave Bandage", bop = false },
            },
        },
        [3954] = {
            npcID = 3954, name = "Dalria", zone = "Ashenvale", subzone = "Astranaar", isMajorCity = false, x = 35.1, y = 52.1, prof = "Enchanting",
            recipes = {
                { itemID = 11039, spellID = 13419, reqSkill = 110, prof = "Enchanting", name = "Formula: Enchant Cloak - Minor Agility", bop = true, limitedStock = true },
                { itemID = 11101, spellID = 13536, reqSkill = 140, prof = "Enchanting", name = "Formula: Enchant Bracer - Lesser Strength", bop = false },
            },
        },
        [7947] = {
            npcID = 7947, name = "Vivianna", zone = "Feralas", subzone = "Feathermoon Stronghold", isMajorCity = false, x = 31.2, y = 43.4, prof = "Cooking",
            recipes = {
                { itemID = 13939, spellID = 18238, reqSkill = 225, prof = "Cooking", name = "Recipe: Spotted Yellowtail", bop = false },
                { itemID = 13947, spellID = 18245, reqSkill = 275, prof = "Cooking", name = "Recipe: Lobster Stew", bop = false },
                { itemID = 13948, spellID = 18246, reqSkill = 275, prof = "Cooking", name = "Recipe: Mightfish Steak", bop = false },
                { itemID = 13949, spellID = 18247, reqSkill = 275, prof = "Cooking", name = "Recipe: Baked Salmon", bop = false },
            },
        },
        [6576] = {
            npcID = 6576, name = "Brienna Starglow", zone = "Feralas", subzone = "Thalanaar", isMajorCity = false, x = 89.0, y = 46.0, prof = "Tailoring",
            recipes = {
                { itemID = 7089, spellID = 8786, reqSkill = 140, prof = "Tailoring", name = "Pattern: Azure Silk Cloak", bop = true, limitedStock = true },
            },
        },
        [3956] = {
            npcID = 3956, name = "Harklan Moongrove", zone = "Ashenvale", subzone = "Silverwing Grove", isMajorCity = false, x = 50.8, y = 67.0, prof = "Alchemy",
            recipes = {
                { itemID = 6054, spellID = 7256, reqSkill = 135, prof = "Alchemy", name = "Recipe: Shadow Protection Potion", bop = true },
            },
        },
        [1685] = {
            npcID = 1685, name = "Xandar Goodbeard", zone = "Loch Modan", subzone = "Farstrider Lodge", isMajorCity = false, x = 82.5, y = 63.4, prof = "Alchemy",
            recipes = {
                { itemID = 5640, spellID = 6617, reqSkill = 60, prof = "Alchemy", name = "Recipe: Rage Potion", bop = false },
                { itemID = 6053, spellID = 7255, reqSkill = 100, prof = "Alchemy", name = "Recipe: Holy Protection Potion", bop = true },
            },
        },
        -- Starter & Mid-Zone Alliance Vendors
        [66] = {
            npcID = 66, name = "Tharynn Bouden", zone = "Elwynn Forest", subzone = "Goldshire", isMajorCity = false, x = 41.8, y = 67.0, prof = "Tailoring",
            recipes = {
                { itemID = 6270, spellID = 7630, reqSkill = 35, prof = "Tailoring", name = "Pattern: Blue Linen Vest", bop = false },
            },
        },
        [1684] = {
            npcID = 1684, name = "Khara Deepwater", zone = "Loch Modan", subzone = "Thelsamar", isMajorCity = false, x = 40.4, y = 39.2, prof = "Cooking",
            recipes = {
                { itemID = 6325, spellID = 7751, reqSkill = 1, prof = "Cooking", name = "Recipe: Brilliant Smallfish", bop = false },
                { itemID = 6328, spellID = 7753, reqSkill = 50, prof = "Cooking", name = "Recipe: Longjaw Mud Snapper", bop = false },
            },
        },
        [3178] = {
            npcID = 3178, name = "Stuart Fleming", zone = "Wetlands", subzone = "Menethil Harbor", isMajorCity = false, x = 8.0, y = 58.4, prof = "Cooking",
            recipes = {
                { itemID = 6325, spellID = 7751, reqSkill = 1, prof = "Cooking", name = "Recipe: Brilliant Smallfish", bop = false },
                { itemID = 6328, spellID = 7753, reqSkill = 50, prof = "Cooking", name = "Recipe: Longjaw Mud Snapper", bop = false },
                { itemID = 6368, spellID = 7827, reqSkill = 50, prof = "Cooking", name = "Recipe: Rainbow Fin Albacore", bop = false },
            },
        },
        [1694] = {
            npcID = 1694, name = "Loslor Rudge", zone = "Dun Morogh", subzone = "Steelgrill's Depot", isMajorCity = false, x = 50.0, y = 49.4, prof = "Engineering",
            recipes = {
                { itemID = 18649, spellID = 23067, reqSkill = 150, prof = "Engineering", name = "Schematic: Blue Firework", bop = false },
            },
        },
        [2816] = {
            npcID = 2816, name = "Androd Fadran", zone = "Arathi Highlands", subzone = "Refuge Pointe", isMajorCity = false, x = 45.0, y = 46.8, prof = "Leatherworking",
            recipes = {
                { itemID = 13288, spellID = 4097, reqSkill = 140, prof = "Leatherworking", name = "Pattern: Raptor Hide Belt", bop = false },
            },
        },
        [843] = {
            npcID = 843, name = "Gina MacGregor", zone = "Westfall", subzone = "Sentinel Hill", isMajorCity = false, x = 57.6, y = 54.0, prof = "Tailoring & Cooking",
            recipes = {
                { itemID = 5771, spellID = 6686, reqSkill = 50, prof = "Tailoring", name = "Pattern: Red Linen Bag", bop = false },
                { itemID = 6270, spellID = 7630, reqSkill = 35, prof = "Tailoring", name = "Pattern: Blue Linen Vest", bop = false },
                { itemID = 2699, spellID = 2547, reqSkill = 100, prof = "Cooking", name = "Recipe: Redridge Goulash", bop = false },
                { itemID = 2701, spellID = 2549, reqSkill = 100, prof = "Cooking", name = "Recipe: Seasoned Wolf Kabob", bop = false },
            },
        },
        [272] = {
            npcID = 272, name = "Chef Grual", zone = "Duskwood", subzone = "Darkshire", isMajorCity = false, x = 73.8, y = 43.5, prof = "Cooking",
            recipes = {
                { itemID = 3682, spellID = 3376, reqSkill = 130, prof = "Cooking", name = "Recipe: Curiously Tasty Omelet", bop = false },
                { itemID = 2701, spellID = 2549, reqSkill = 100, prof = "Cooking", name = "Recipe: Seasoned Wolf Kabob", bop = false },
            },
        },
        [4305] = {
            npcID = 4305, name = "Kriggon Talsone", zone = "Westfall", subzone = "Sentinel Hill", isMajorCity = false, x = 36.2, y = 90.1, prof = "Cooking",
            recipes = {
                { itemID = 728, spellID = 2543, reqSkill = 75, prof = "Cooking", name = "Recipe: Westfall Stew", bop = false },
            },
        },
        [777] = {
            npcID = 777, name = "Amy Davenport", zone = "Redridge Mountains", subzone = "Lakeshire", isMajorCity = false, x = 29.1, y = 47.5, prof = "Cooking",
            recipes = {
                { itemID = 3680, spellID = 3372, reqSkill = 90, prof = "Cooking", name = "Recipe: Murloc Fin Soup", bop = false },
                { itemID = 3681, spellID = 3373, reqSkill = 120, prof = "Cooking", name = "Recipe: Crocolisk Gumbo", bop = false },
            },
        },
        [2481] = {
            npcID = 2481, name = "Bliztik", zone = "Duskwood", subzone = "Darkshire", isMajorCity = false, x = 18.0, y = 54.4, prof = "Alchemy",
            recipes = {
                { itemID = 6054, spellID = 7256, reqSkill = 135, prof = "Alchemy", name = "Recipe: Shadow Protection Potion", bop = true },
                { itemID = 6053, spellID = 7255, reqSkill = 100, prof = "Alchemy", name = "Recipe: Holy Protection Potion", bop = true },
            },
        },
        [2381] = {
            npcID = 2381, name = "Micha Yance", zone = "Hillsbrad Foothills", subzone = "Southshore", isMajorCity = false, x = 49.0, y = 55.1, prof = "Cooking",
            recipes = {
                { itemID = 21099, spellID = 25704, reqSkill = 80, prof = "Cooking", name = "Recipe: Smoked Sagefish", bop = false },
                { itemID = 21219, spellID = 25954, reqSkill = 175, prof = "Cooking", name = "Recipe: Sagefish Delight", bop = false },
            },
        },
        [2380] = {
            npcID = 2380, name = "Nandar Branson", zone = "Hillsbrad Foothills", subzone = "Southshore", isMajorCity = false, x = 50.9, y = 57.1, prof = "Alchemy",
            recipes = {
                { itemID = 14634, spellID = 3454, reqSkill = 200, prof = "Alchemy", name = "Recipe: Frost Oil", bop = true },
            },
        },
        [2810] = {
            npcID = 2810, name = "Hammon Karwn", zone = "Arathi Highlands", subzone = "Refuge Pointe", isMajorCity = false, x = 46.4, y = 47.4, prof = "Cooking",
            recipes = {
                { itemID = 5489, spellID = 6419, reqSkill = 110, prof = "Cooking", name = "Recipe: Lean Venison", bop = true },
            },
        },
        [2814] = {
            npcID = 2814, name = "Narj Deepslice", zone = "Arathi Highlands", subzone = "Refuge Pointe", isMajorCity = false, x = 45.6, y = 47.4, prof = "Cooking",
            recipes = {
                { itemID = 4609, spellID = 4094, reqSkill = 175, prof = "Cooking", name = "Recipe: Barbecued Buzzard Wing", bop = true },
            },
        },
        [1471] = {
            npcID = 1471, name = "Jannos Ironwill", zone = "Arathi Highlands", subzone = "Refuge Pointe", isMajorCity = false, x = 46.0, y = 47.7, prof = "Blacksmithing",
            recipes = {
                { itemID = 3868, spellID = 3497, reqSkill = 175, prof = "Blacksmithing", name = "Plans: Frost Tiger Blade", bop = false, limitedStock = true },
            },
        },
        -- Remote, Coastal & Off-Path Alliance Vendors
        [8150] = {
            npcID = 8150, name = "Janet Hommers", zone = "Desolace", subzone = "Nijel's Point", isMajorCity = false, x = 66.2, y = 6.6, prof = "Cooking",
            recipes = {
                { itemID = 12233, spellID = 15865, reqSkill = 175, prof = "Cooking", name = "Recipe: Mystery Stew", bop = true },
                { itemID = 12240, spellID = 15910, reqSkill = 200, prof = "Cooking", name = "Recipe: Heavy Kodo Stew", bop = true },
            },
        },
        [7852] = {
            npcID = 7852, name = "Pratt McGrubben", zone = "Feralas", subzone = "Feathermoon Stronghold", isMajorCity = false, x = 30.6, y = 42.6, prof = "Leatherworking",
            recipes = {
                { itemID = 7451, spellID = 9202, reqSkill = 165, prof = "Leatherworking", name = "Pattern: Green Whelp Bracers", bop = true },
                { itemID = 8385, spellID = 10509, reqSkill = 180, prof = "Leatherworking", name = "Pattern: Turtle Scale Gloves", bop = true },
                { itemID = 15734, spellID = 19061, reqSkill = 245, prof = "Leatherworking", name = "Pattern: Living Shoulders", bop = false },
            },
        },
        [8157] = {
            npcID = 8157, name = "Logannas", zone = "Feralas", subzone = "Feathermoon Stronghold", isMajorCity = false, x = 32.6, y = 44.0, prof = "Alchemy",
            recipes = {
                { itemID = 6057, spellID = 7259, reqSkill = 190, prof = "Alchemy", name = "Recipe: Nature Protection Potion", bop = true },
                { itemID = 9302, spellID = 11473, reqSkill = 245, prof = "Alchemy", name = "Recipe: Ghost Dye", bop = true },
            },
        },
        [8161] = {
            npcID = 8161, name = "Harggan", zone = "The Hinterlands", subzone = "Aerie Peak", isMajorCity = false, x = 13.4, y = 44.0, prof = "Blacksmithing",
            recipes = {
                { itemID = 7995, spellID = 9937, reqSkill = 190, prof = "Blacksmithing", name = "Plans: Mithril Plate Bracers", bop = true },
            },
        },
        [4782] = {
            npcID = 4782, name = "Truk Wildbeard", zone = "The Hinterlands", subzone = "Aerie Peak", isMajorCity = false, x = 14.4, y = 42.5, prof = "Cooking",
            recipes = {
                { itemID = 18046, spellID = 22480, reqSkill = 225, prof = "Cooking", name = "Recipe: Tender Wolf Steak", bop = false },
            },
        },
        [4897] = {
            npcID = 4897, name = "Helenia Olden", zone = "Dustwallow Marsh", subzone = "Theramore Isle", isMajorCity = false, x = 66.4, y = 51.4, prof = "Leatherworking & Tailoring",
            recipes = {
                { itemID = 5789, spellID = 6705, reqSkill = 165, prof = "Leatherworking", name = "Pattern: Murloc Scale Bracers", bop = true },
                { itemID = 7090, spellID = 8784, reqSkill = 130, prof = "Tailoring", name = "Pattern: Green Silk Armor", bop = false },
            },
        },
        [4200] = {
            npcID = 4200, name = "Laird", zone = "Darkshore", subzone = "Auberdine", isMajorCity = false, x = 36.8, y = 44.2, prof = "Cooking",
            recipes = {
                { itemID = 6325, spellID = 7751, reqSkill = 1, prof = "Cooking", name = "Recipe: Brilliant Smallfish", bop = false },
                { itemID = 6328, spellID = 7753, reqSkill = 50, prof = "Cooking", name = "Recipe: Longjaw Mud Snapper", bop = false },
                { itemID = 6368, spellID = 7827, reqSkill = 50, prof = "Cooking", name = "Recipe: Rainbow Fin Albacore", bop = false },
            },
        },
        [2803] = {
            npcID = 2803, name = "Malygen", zone = "Felwood", subzone = "Talonbranch Glade", isMajorCity = false, x = 62.2, y = 25.5, prof = "Alchemy",
            recipes = {
                { itemID = 13478, spellID = 17554, reqSkill = 265, prof = "Alchemy", name = "Recipe: Elixir of Superior Defense", bop = false },
            },
        },
        -- WoW: Forever Alliance Merchant's Favor Camp (Redridge Mountains, Three Corners — Azeroth Commerce Authority)
        [ResolveFavorNpcKey("nina_surefire", 256729, "favor:alliance:nina_surefire")] = {
            npcID = ResolveFavorNpcID("nina_surefire", 256729), name = "Nina Surefire", zone = "Redridge Mountains", subzone = "Azeroth Commerce Authority", x = 10.8, y = 72.5, prof = "Alchemy",
            currency = "Merchant's Favor", repFaction = "Azeroth Commerce Authority", repNote = "Azeroth Commerce Authority — Alchemy Recipes (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Alchemy", "Azeroth Commerce Authority"),
        },
        [ResolveFavorNpcKey("stondry_darkhammer", 256730, "favor:alliance:stondry_darkhammer")] = {
            npcID = ResolveFavorNpcID("stondry_darkhammer", 256730), name = "Stondry Darkhammer", zone = "Redridge Mountains", subzone = "Azeroth Commerce Authority", x = 10.4, y = 74.5, prof = "Blacksmithing",
            currency = "Merchant's Favor", repFaction = "Azeroth Commerce Authority", repNote = "Azeroth Commerce Authority — Blacksmithing Plans (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Blacksmithing", "Azeroth Commerce Authority"),
        },
        [ResolveFavorNpcKey("alynsia", 256732, "favor:alliance:alynsia")] = {
            npcID = ResolveFavorNpcID("alynsia", 256732), name = "Alynsia", zone = "Redridge Mountains", subzone = "Azeroth Commerce Authority", x = 11.2, y = 71.5, prof = "Enchanting",
            currency = "Merchant's Favor", repFaction = "Azeroth Commerce Authority", repNote = "Azeroth Commerce Authority — Enchanting Formulas (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Enchanting", "Azeroth Commerce Authority"),
        },
        [ResolveFavorNpcKey("fritz_fizzle", 256733, "favor:alliance:fritz_fizzle")] = {
            npcID = ResolveFavorNpcID("fritz_fizzle", 256733), name = "Fritz Fizzle", zone = "Redridge Mountains", subzone = "Azeroth Commerce Authority", x = 10.4, y = 74.4, prof = "Engineering",
            currency = "Merchant's Favor", repFaction = "Azeroth Commerce Authority", repNote = "Azeroth Commerce Authority — Engineering Schematics (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Engineering", "Azeroth Commerce Authority"),
        },
        [ResolveFavorNpcKey("daniel_stitchsong", 256734, "favor:alliance:daniel_stitchsong")] = {
            npcID = ResolveFavorNpcID("daniel_stitchsong", 256734), name = "Daniel Stitchsong", zone = "Redridge Mountains", subzone = "Azeroth Commerce Authority", x = 10.0, y = 72.5, prof = "Leatherworking",
            currency = "Merchant's Favor", repFaction = "Azeroth Commerce Authority", repNote = "Azeroth Commerce Authority — Leatherworking Patterns (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Leatherworking", "Azeroth Commerce Authority"),
        },
        [ResolveFavorNpcKey("mivin_shadowweave", 256735, "favor:alliance:mivin_shadowweave")] = {
            npcID = ResolveFavorNpcID("mivin_shadowweave", 256735), name = "Mivin Shadowweave", zone = "Redridge Mountains", subzone = "Azeroth Commerce Authority", x = 10.0, y = 72.6, prof = "Tailoring",
            currency = "Merchant's Favor", repFaction = "Azeroth Commerce Authority", repNote = "Azeroth Commerce Authority — Tailoring Patterns (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Tailoring", "Azeroth Commerce Authority"),
        },
        [ResolveFavorNpcKey("kalsey_sanden", 256731, "favor:alliance:kalsey_sanden")] = {
            npcID = ResolveFavorNpcID("kalsey_sanden", 256731), name = "Kalsey Sanden", zone = "Redridge Mountains", subzone = "Azeroth Commerce Authority", x = 10.8, y = 72.5, prof = "Cooking",
            currency = "Merchant's Favor", repFaction = "Azeroth Commerce Authority", repNote = "Azeroth Commerce Authority — Cooking Recipes (Merchant's Favor)", isFavorHub = true,
            recipes = BuildFactionFavorRecipes("Cooking", "Azeroth Commerce Authority"),
        },
        -- Feast of Winter Veil — Smokywood Pastures (Alliance: Dec 15 - Jan 2; 1.60.1.71139 verified)
        [13433] = {
            npcID = 13433, name = "Wulmort Jinglepocket", zone = "Ironforge", subzone = "The Commons", isMajorCity = true, mapID = 1455, x = 33.4, y = 67.3, prof = "Multi", event = "Feast of Winter Veil",
            recipes = {
                { itemID = 17200, spellID = 21143, reqSkill = 1,   prof = "Cooking",        name = "Recipe: Gingerbread Cookie",  bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 17201, spellID = 21144, reqSkill = 35,  prof = "Cooking",        name = "Recipe: Egg Nog",             bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34319, spellID = 44958, reqSkill = 250, prof = "Tailoring",      name = "Pattern: Red Winter Clothes", bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34262, spellID = 44953, reqSkill = 285, prof = "Leatherworking", name = "Pattern: Winter Boots",       bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
            },
        },
        [13435] = {
            npcID = 13435, name = "Khole Jinglepocket", zone = "Stormwind", subzone = "Trade District", isMajorCity = true, mapID = 1453, x = 62.2, y = 70.3, prof = "Multi", event = "Feast of Winter Veil",
            recipes = {
                { itemID = 17200, spellID = 21143, reqSkill = 1,   prof = "Cooking",        name = "Recipe: Gingerbread Cookie",  bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 17201, spellID = 21144, reqSkill = 35,  prof = "Cooking",        name = "Recipe: Egg Nog",             bop = false, event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34319, spellID = 44958, reqSkill = 250, prof = "Tailoring",      name = "Pattern: Red Winter Clothes", bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
                { itemID = 34262, spellID = 44953, reqSkill = 285, prof = "Leatherworking", name = "Pattern: Winter Boots",       bop = true,  event = "Feast of Winter Veil", eventNote = "Feast of Winter Veil (Dec 15 - Jan 2)" },
            },
        },
    },

    Neutral = {
        [11189] = {
            npcID = 11189, name = "Qia", zone = "Winterspring", subzone = "Everlook", isMajorCity = false, x = 61.2, y = 37.2, prof = "Tailoring",
            recipes = {
                { itemID = 14468, spellID = 18405, reqSkill = 215, prof = "Tailoring", name = "Pattern: Runecloth Bag", bop = false },
                { itemID = 14481, spellID = 18417, reqSkill = 230, prof = "Tailoring", name = "Pattern: Runecloth Gloves", bop = true },
            },
        },
        [3537] = {
            npcID = 3537, name = "Zixil", zone = "Hillsbrad Foothills", subzone = "Tarren Mill / Southshore Road", isMajorCity = false, x = 50.4, y = 50.8, prof = "Engineering & Leatherworking",
            recipes = {
                { itemID = 6716, spellID = 8339, reqSkill = 100, prof = "Engineering", name = "Schematic: EZ-Thro Dynamite", bop = false },
                { itemID = 18239, spellID = 22711, reqSkill = 175, prof = "Leatherworking", name = "Pattern: Shadowskin Gloves", bop = false },
            },
        },
        -- Non-Capital Neutral Towns & Outposts (Ratchet / Booty Bay / Gadgetzan / Everlook)
        [3497] = {
            npcID = 3497, name = "Kilxx", zone = "The Barrens", subzone = "Ratchet", isMajorCity = false, x = 62.8, y = 38.2, prof = "Cooking",
            recipes = {
                { itemID = 6368, spellID = 7827, reqSkill = 50, prof = "Cooking", name = "Recipe: Rainbow Fin Albacore", bop = false },
                { itemID = 6330, spellID = 7755, reqSkill = 100, prof = "Cooking", name = "Recipe: Bristle Whisker Catfish", bop = false },
            },
        },
        [2664] = {
            npcID = 2664, name = "Kelsey Yance", zone = "Stranglethorn Vale", subzone = "Booty Bay", isMajorCity = false, x = 28.2, y = 74.4, prof = "Cooking",
            recipes = {
                { itemID = 21099, spellID = 25704, reqSkill = 80, prof = "Cooking", name = "Recipe: Smoked Sagefish", bop = false, costCopper = 500 },
                { itemID = 6039, spellID = 7213, reqSkill = 175, prof = "Cooking", name = "Recipe: Giant Clam Scorcho", bop = false, costCopper = 5000 },
                { itemID = 17062, spellID = 20916, reqSkill = 175, prof = "Cooking", name = "Recipe: Mithril Head Trout", bop = false, costCopper = 2200 },
                { itemID = 6369, spellID = 7828, reqSkill = 175, prof = "Cooking", name = "Recipe: Rockscale Cod", bop = false, costCopper = 2200 },
                { itemID = 21219, spellID = 25954, reqSkill = 175, prof = "Cooking", name = "Recipe: Sagefish Delight", bop = false, costCopper = 5000 },
                { itemID = 13940, spellID = 18239, reqSkill = 225, prof = "Cooking", name = "Recipe: Cooked Glossy Mightfish", bop = false, costCopper = 16000 },
                { itemID = 13941, spellID = 18241, reqSkill = 225, prof = "Cooking", name = "Recipe: Filet of Redgill", bop = false, costCopper = 16000 },
                { itemID = 13943, spellID = 18242, reqSkill = 240, prof = "Cooking", name = "Recipe: Hot Smoked Bass", bop = false, costCopper = 16000 },
            },
        },
        [2848] = {
            npcID = 2848, name = "Glyx Brewright", zone = "Stranglethorn Vale", subzone = "Booty Bay", isMajorCity = false, x = 28.0, y = 78.0, prof = "Alchemy",
            recipes = {
                { itemID = 6056, spellID = 7258, reqSkill = 190, prof = "Alchemy", name = "Recipe: Frost Protection Potion", bop = true },
                { itemID = 6057, spellID = 7259, reqSkill = 190, prof = "Alchemy", name = "Recipe: Nature Protection Potion", bop = true },
            },
        },
        [2838] = {
            npcID = 2838, name = "Crazk Sparks", zone = "Stranglethorn Vale", subzone = "Booty Bay", isMajorCity = false, x = 28.2, y = 76.6, prof = "Engineering",
            recipes = {
                { itemID = 10609, spellID = 12624, reqSkill = 250, prof = "Engineering", name = "Schematic: Mithril Mechanical Dragonling", bop = false },
            },
        },
        [8137] = {
            npcID = 8137, name = "Gikkix", zone = "Tanaris", subzone = "Steamwheedle Port", isMajorCity = false, x = 66.6, y = 22.0, prof = "Cooking",
            recipes = {
                { itemID = 13939, spellID = 18238, reqSkill = 225, prof = "Cooking", name = "Recipe: Spotted Yellowtail", bop = false, costCopper = 16000 },
                { itemID = 13942, spellID = 18240, reqSkill = 240, prof = "Cooking", name = "Recipe: Grilled Squid", bop = false, costCopper = 16000 },
                { itemID = 13945, spellID = 18243, reqSkill = 250, prof = "Cooking", name = "Recipe: Nightfin Soup", bop = false, costCopper = 16000 },
                { itemID = 13946, spellID = 18244, reqSkill = 250, prof = "Cooking", name = "Recipe: Poached Sunscale Salmon", bop = false, costCopper = 16000 },
            },
        },
        [8131] = {
            npcID = 8131, name = "Blizrik Buckshot", zone = "Tanaris", subzone = "Gadgetzan", isMajorCity = false, x = 50.8, y = 27.6, prof = "Engineering",
            recipes = {
                { itemID = 10602, spellID = 12597, reqSkill = 210, prof = "Engineering", name = "Schematic: Deadly Scope", bop = true },
            },
        },
        [11185] = {
            npcID = 11185, name = "Xizzer Fizzbolt", zone = "Winterspring", subzone = "Everlook", isMajorCity = false, x = 60.8, y = 38.6, prof = "Engineering",
            recipes = {
                { itemID = 16046, spellID = 19814, reqSkill = 275, prof = "Engineering", name = "Schematic: Masterwork Target Dummy", bop = true },
                { itemID = 16050, spellID = 19815, reqSkill = 285, prof = "Engineering", name = "Schematic: Delicate Arcanite Converter", bop = true },
            },
        },
        [12022] = {
            npcID = 12022, name = "Lorelae Wintersong", zone = "Moonglade", subzone = "Nighthaven", isMajorCity = false, x = 48.6, y = 40.2, prof = "Enchanting & Tailoring",
            recipes = {
                { itemID = 16224, spellID = 20015, reqSkill = 285, prof = "Enchanting", name = "Formula: Enchant Cloak - Superior Defense", bop = false },
                { itemID = 14483, spellID = 18419, reqSkill = 230, prof = "Tailoring", name = "Pattern: Felcloth Pants", bop = true },
            },
        },
        [15419] = {
            npcID = 15419, name = "Kania", zone = "Silithus", subzone = "Cenarion Hold", isMajorCity = false, x = 52.0, y = 39.6, prof = "Enchanting",
            recipes = {
                { itemID = 16242, spellID = 20028, reqSkill = 290, prof = "Enchanting", name = "Formula: Enchant Chest - Major Intellect", bop = false },
            },
        },
        [12959] = {
            npcID = 12959, name = "Nergal", zone = "Un'Goro Crater", subzone = "Marshal's Refuge", isMajorCity = false, x = 43.2, y = 7.8, prof = "Leatherworking",
            recipes = {
                { itemID = 15758, spellID = 19084, reqSkill = 265, prof = "Leatherworking", name = "Pattern: Devilsaur Gauntlets", bop = false },
                { itemID = 15772, spellID = 19097, reqSkill = 290, prof = "Leatherworking", name = "Pattern: Devilsaur Leggings", bop = false },
            },
        },
        [12941] = {
            npcID = 12941, name = "Jase Farlane", zone = "Eastern Plaguelands", subzone = "Light's Hope Chapel", isMajorCity = false, x = 70.8, y = 48.2, prof = "Blacksmithing",
            recipes = {
                { itemID = 12693, spellID = 16652, reqSkill = 255, prof = "Blacksmithing", name = "Plans: Thorium Boots", bop = false },
                { itemID = 12694, spellID = 16653, reqSkill = 255, prof = "Blacksmithing", name = "Plans: Thorium Helm", bop = false },
            },
        },
        [5594] = {
            npcID = 5594, name = "Alchemist Pestlezugg", zone = "Tanaris", subzone = "Gadgetzan", isMajorCity = false, x = 50.9, y = 27.0, prof = "Alchemy",
            recipes = {
                { itemID = 9300, spellID = 11477, reqSkill = 250, prof = "Alchemy", name = "Recipe: Potion of Demon Slaying", bop = true },
                { itemID = 9302, spellID = 11473, reqSkill = 245, prof = "Alchemy", name = "Recipe: Ghost Dye", bop = true },
                { itemID = 9303, spellID = 11459, reqSkill = 225, prof = "Alchemy", name = "Recipe: Philosopher's Stone", bop = true },
                { itemID = 9304, spellID = 11479, reqSkill = 225, prof = "Alchemy", name = "Recipe: Transmute Iron to Gold", bop = false },
                { itemID = 9305, spellID = 11480, reqSkill = 225, prof = "Alchemy", name = "Recipe: Transmute Mithril to Truesilver", bop = true },
                { itemID = 12958, spellID = 17187, reqSkill = 275, prof = "Alchemy", name = "Recipe: Transmute Arcanite", bop = false },
            },
        },
        [8125] = {
            npcID = 8125, name = "Dirge Quikcleave", zone = "Tanaris", subzone = "Gadgetzan", isMajorCity = false, x = 52.6, y = 28.0, prof = "Cooking",
            recipes = {
                { itemID = 18046, spellID = 22480, reqSkill = 225, prof = "Cooking", name = "Recipe: Tender Wolf Steak", bop = false },
            },
        },
        [11187] = {
            npcID = 11187, name = "Himmik", zone = "Winterspring", subzone = "Everlook", isMajorCity = false, x = 61.2, y = 39.0, prof = "Cooking",
            recipes = {
                { itemID = 16110, spellID = 15933, reqSkill = 225, prof = "Cooking", name = "Recipe: Monster Omelet", bop = false },
            },
        },
        [2626] = {
            npcID = 2626, name = "Old Man Heming", zone = "Stranglethorn Vale", subzone = "Booty Bay", isMajorCity = false, x = 27.4, y = 77.0, prof = "Fishing",
            recipes = {
                { itemID = 16083, spellID = 19889, reqSkill = 125, prof = "Fishing", name = "Expert Fishing - The Bass and You", bop = false, isBook = true, unlockCap = 225, costCopper = 10000 },
            },
        },
        -- Tarnished Undermine Real Vendor (Booty Bay)
        [227853] = {
            npcID = 227853, name = "Pix Xizzix", zone = "Stranglethorn Vale", subzone = "Booty Bay", isMajorCity = false, x = 28.4, y = 75.8, prof = "Alchemy",
            currency = "50 Tarnished Undermine Real", repNote = "Undermine Trader — Endgame Flask Recipes (Tarnished Undermine Real)",
            recipes = {
                { itemID = 13517, spellID = 17632, reqSkill = 275, prof = "Alchemy", name = "Recipe: Alchemist's Stone", bop = true, currency = "50 Tarnished Undermine Real" },
                { itemID = 13518, spellID = 17634, reqSkill = 300, prof = "Alchemy", name = "Recipe: Flask of Petrification", bop = false, currency = "50 Tarnished Undermine Real" },
                { itemID = 13519, spellID = 17635, reqSkill = 300, prof = "Alchemy", name = "Recipe: Flask of the Titans", bop = false, currency = "50 Tarnished Undermine Real" },
                { itemID = 13520, spellID = 17636, reqSkill = 300, prof = "Alchemy", name = "Recipe: Flask of Distilled Wisdom", bop = false, currency = "50 Tarnished Undermine Real" },
                { itemID = 13521, spellID = 17637, reqSkill = 300, prof = "Alchemy", name = "Recipe: Flask of Supreme Power", bop = false, currency = "50 Tarnished Undermine Real" },
            },
        },
        -- WoW: Forever 1.60.1 Custom Zone Recipe Vendor — Nightclaw Druids (Zephras Isle uiMapID 2521;
        -- Zephras supply NPCs Antelariaa Cloudgaze 252390 at 63.0, 77.8, Belandiel Farflight 254360 at 44.8, 45.0,
        -- Veena Vericloud 254358 at 44.7, 45.4, Iallion Featherfall at 59.0, 75.6 & Riverglades NPCs Friz Frazzlespark
        -- 255897 at 77.0, 52.8 & Dorb 263230 held pending live MERCHANT_SHOW recipe stock confirmation — auto-captured on visit)
        [254151] = {
            npcID = 254151, name = "Vayn Moongaze", zone = "Zephras Isle", subzone = "Nightclaw Cavern", mapID = 2521, isMajorCity = false, x = 63.8, y = 36.0,
            locationNote = "Inside Nightclaw Cavern (Shadowgale Forest)", repFaction = "Nightclaw Druids", repFactionID = 2758, repNote = "Nightclaw Druids Reputation Hub (Nightclaw Cavern, Zephras Isle)", isFavorHub = true,
            recipes = {
                { itemID = 276961, spellID = 1301454, reqSkill = 50, prof = "Leatherworking", name = "Pattern: Azure Gustwoven Belt", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276963, spellID = 1301456, reqSkill = 55, prof = "Leatherworking", name = "Pattern: Azure Gustwoven Boots", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276959, spellID = 1301452, reqSkill = 50, prof = "Leatherworking", name = "Pattern: Azure Gustwoven Bracers", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276960, spellID = 1301453, reqSkill = 55, prof = "Leatherworking", name = "Pattern: Azure Gustwoven Gloves", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276958, spellID = 1301451, reqSkill = 60, prof = "Leatherworking", name = "Pattern: Azure Gustwoven Harness", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276962, spellID = 1301455, reqSkill = 60, prof = "Leatherworking", name = "Pattern: Azure Gustwoven Trousers", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276973, spellID = 1301466, reqSkill = 50, prof = "Tailoring", name = "Pattern: Azure Stormsewn Cord", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276971, spellID = 1301464, reqSkill = 50, prof = "Tailoring", name = "Pattern: Azure Stormsewn Cuffs", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276972, spellID = 1301465, reqSkill = 55, prof = "Tailoring", name = "Pattern: Azure Stormsewn Handwraps", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276974, spellID = 1301468, reqSkill = 60, prof = "Tailoring", name = "Pattern: Azure Stormsewn Leggings", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276975, spellID = 1301469, reqSkill = 55, prof = "Tailoring", name = "Pattern: Azure Stormsewn Shoes", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276970, spellID = 1301463, reqSkill = 60, prof = "Tailoring", name = "Pattern: Azure Stormsewn Vest", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276965, spellID = 1301458, reqSkill = 50, prof = "Leatherworking", name = "Pattern: Azure Windraveled Armguards", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276969, spellID = 1301462, reqSkill = 55, prof = "Leatherworking", name = "Pattern: Azure Windraveled Footwraps", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276964, spellID = 1301457, reqSkill = 60, prof = "Leatherworking", name = "Pattern: Azure Windraveled Jerkin", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276966, spellID = 1301459, reqSkill = 55, prof = "Leatherworking", name = "Pattern: Azure Windraveled Mitts", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276968, spellID = 1301461, reqSkill = 60, prof = "Leatherworking", name = "Pattern: Azure Windraveled Pants", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276967, spellID = 1301460, reqSkill = 50, prof = "Leatherworking", name = "Pattern: Azure Windraveled Strap", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276937, spellID = 1301430, reqSkill = 50, prof = "Leatherworking", name = "Pattern: Cloudy Gustwoven Belt", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276939, spellID = 1301432, reqSkill = 55, prof = "Leatherworking", name = "Pattern: Cloudy Gustwoven Boots", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276935, spellID = 1301428, reqSkill = 50, prof = "Leatherworking", name = "Pattern: Cloudy Gustwoven Bracers", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276936, spellID = 1301429, reqSkill = 55, prof = "Leatherworking", name = "Pattern: Cloudy Gustwoven Gloves", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276934, spellID = 1301427, reqSkill = 60, prof = "Leatherworking", name = "Pattern: Cloudy Gustwoven Harness", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276938, spellID = 1301431, reqSkill = 60, prof = "Leatherworking", name = "Pattern: Cloudy Gustwoven Trousers", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276949, spellID = 1301442, reqSkill = 50, prof = "Tailoring", name = "Pattern: Cloudy Stormsewn Cord", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276947, spellID = 1301440, reqSkill = 50, prof = "Tailoring", name = "Pattern: Cloudy Stormsewn Cuffs", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276948, spellID = 1301441, reqSkill = 55, prof = "Tailoring", name = "Pattern: Cloudy Stormsewn Handwraps", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276950, spellID = 1301443, reqSkill = 60, prof = "Tailoring", name = "Pattern: Cloudy Stormsewn Leggings", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276951, spellID = 1301444, reqSkill = 55, prof = "Tailoring", name = "Pattern: Cloudy Stormsewn Shoes", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276946, spellID = 1301439, reqSkill = 60, prof = "Tailoring", name = "Pattern: Cloudy Stormsewn Vest", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276941, spellID = 1301434, reqSkill = 50, prof = "Leatherworking", name = "Pattern: Cloudy Windraveled Armguards", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276945, spellID = 1301438, reqSkill = 55, prof = "Leatherworking", name = "Pattern: Cloudy Windraveled Footwraps", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276940, spellID = 1301433, reqSkill = 60, prof = "Leatherworking", name = "Pattern: Cloudy Windraveled Jerkin", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276942, spellID = 1301435, reqSkill = 55, prof = "Leatherworking", name = "Pattern: Cloudy Windraveled Mitts", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276944, spellID = 1301437, reqSkill = 60, prof = "Leatherworking", name = "Pattern: Cloudy Windraveled Pants", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276943, spellID = 1301436, reqSkill = 50, prof = "Leatherworking", name = "Pattern: Cloudy Windraveled Strap", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276955, spellID = 1301448, reqSkill = 50, prof = "Blacksmithing", name = "Plans: Azure Skyforged Chain", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276952, spellID = 1301445, reqSkill = 60, prof = "Blacksmithing", name = "Plans: Azure Skyforged Chainmail", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276954, spellID = 1301447, reqSkill = 55, prof = "Blacksmithing", name = "Plans: Azure Skyforged Gauntlets", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276957, spellID = 1301450, reqSkill = 55, prof = "Blacksmithing", name = "Plans: Azure Skyforged Greaves", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276956, spellID = 1301449, reqSkill = 60, prof = "Blacksmithing", name = "Plans: Azure Skyforged Legguards", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276953, spellID = 1301446, reqSkill = 50, prof = "Blacksmithing", name = "Plans: Azure Skyforged Wristguards", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276931, spellID = 1301424, reqSkill = 50, prof = "Blacksmithing", name = "Plans: Cloudy Skyforged Chain", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276928, spellID = 1301421, reqSkill = 60, prof = "Blacksmithing", name = "Plans: Cloudy Skyforged Chainmail", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276930, spellID = 1301423, reqSkill = 55, prof = "Blacksmithing", name = "Plans: Cloudy Skyforged Gauntlets", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276933, spellID = 1301426, reqSkill = 55, prof = "Blacksmithing", name = "Plans: Cloudy Skyforged Greaves", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
                { itemID = 276932, spellID = 1301425, reqSkill = 60, prof = "Blacksmithing", name = "Plans: Cloudy Skyforged Legguards", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Honored", repNote = "Nightclaw Druids - Honored" },
                { itemID = 276929, spellID = 1301422, reqSkill = 50, prof = "Blacksmithing", name = "Plans: Cloudy Skyforged Wristguards", bop = true, repFaction = "Nightclaw Druids", repFactionID = 2758, standing = "Friendly", repNote = "Nightclaw Druids - Friendly" },
            },
        },
        -- Reputation & Endgame Recipe Vendors
        [11557] = {
            npcID = 11557, name = "Meilosh", zone = "Felwood", subzone = "Timbermaw Hold", isMajorCity = false, x = 65.7, y = 2.9,
            repFaction = "Timbermaw Hold", repFactionID = 576, repNote = "Timbermaw Hold Reputation (Friendly–Revered)",
            recipes = {
                { itemID = 22392, spellID = 27837, reqSkill = 290, prof = "Enchanting", name = "Formula: Enchant 2H Weapon - Agility", bop = true, currency = "2g", repFaction = "Timbermaw Hold", repFactionID = 576, standing = "Friendly", repNote = "Timbermaw Hold - Friendly" },
                { itemID = 15742, spellID = 19068, reqSkill = 250, prof = "Leatherworking", name = "Pattern: Warbear Harness", bop = false, currency = "2g", repFaction = "Timbermaw Hold", repFactionID = 576, standing = "Friendly", repNote = "Timbermaw Hold - Friendly" },
                { itemID = 13484, spellID = 17561, reqSkill = 275, prof = "Alchemy", name = "Recipe: Transmute Earth to Water", bop = true, currency = "2g", repFaction = "Timbermaw Hold", repFactionID = 576, standing = "Friendly", repNote = "Timbermaw Hold - Friendly" },
                { itemID = 19445, spellID = 23800, reqSkill = 290, prof = "Enchanting", name = "Formula: Enchant Weapon - Agility", bop = true, currency = "3g", repFaction = "Timbermaw Hold", repFactionID = 576, standing = "Honored", repNote = "Timbermaw Hold - Honored" },
            },
        },
        [12944] = {
            npcID = 12944, name = "Lokhtos Darkbargainer", zone = "Blackrock Depths", subzone = "The Grim Guzzler", isMajorCity = false, x = 35.0, y = 84.0,
            locationNote = "Inside The Grim Guzzler tavern (Blackrock Depths)", repFaction = "Thorium Brotherhood", repFactionID = 59, repNote = "Thorium Brotherhood Reputation (Friendly–Revered, inside BRD)",
            recipes = {
                { itemID = 17049, spellID = 20872, reqSkill = 270, prof = "Blacksmithing", name = "Plans: Fiery Chain Girdle", bop = true, currency = "5g", repFaction = "Thorium Brotherhood", repFactionID = 59, standing = "Honored", repNote = "Thorium Brotherhood - Honored" },
                { itemID = 18252, spellID = 22727, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Core Armor Kit", bop = true, currency = "4g", repFaction = "Thorium Brotherhood", repFactionID = 59, standing = "Friendly", repNote = "Thorium Brotherhood - Friendly" },
                { itemID = 17052, spellID = 20876, reqSkill = 300, prof = "Blacksmithing", name = "Plans: Dark Iron Leggings", bop = true, currency = "7g", repFaction = "Thorium Brotherhood", repFactionID = 59, standing = "Revered", repNote = "Thorium Brotherhood - Revered" },
                { itemID = 19448, spellID = 23803, reqSkill = 300, prof = "Enchanting", name = "Formula: Enchant Weapon - Mighty Spirit", bop = true, currency = "8g", repFaction = "Thorium Brotherhood", repFactionID = 59, standing = "Honored", repNote = "Thorium Brotherhood - Honored" },
                { itemID = 19449, spellID = 23804, reqSkill = 300, prof = "Enchanting", name = "Formula: Enchant Weapon - Mighty Intellect", bop = true, currency = "10g", repFaction = "Thorium Brotherhood", repFactionID = 59, standing = "Revered", repNote = "Thorium Brotherhood - Revered" },
                { itemID = 17059, spellID = 20890, reqSkill = 300, prof = "Blacksmithing", name = "Plans: Dark Iron Reaver", bop = true, currency = "15g", repFaction = "Thorium Brotherhood", repFactionID = 59, standing = "Honored", repNote = "Thorium Brotherhood - Honored" },
            },
        },
        -- Remote, Coastal, Wandering & Instance Neutral Vendors across Azeroth
        [14637] = {
            npcID = 14637, name = "Zorbin Fandazzle", zone = "Feralas", subzone = "The Forgotten Coast", isMajorCity = false, x = 44.8, y = 43.4, prof = "Engineering",
            recipes = {
                { itemID = 19027, spellID = 23507, reqSkill = 250, prof = "Engineering", name = "Schematic: Snake Burst Firework", bop = true },
            },
        },
        [12958] = {
            npcID = 12958, name = "Gigget Zipcoil", zone = "The Hinterlands", subzone = "Quel'Danil Lodge", isMajorCity = false, x = 34.5, y = 38.5, prof = "Leatherworking",
            recipes = {
                { itemID = 15735, spellID = 19062, reqSkill = 245, prof = "Leatherworking", name = "Pattern: Ironfeather Shoulders", bop = false },
            },
        },
        [2688] = {
            npcID = 2688, name = "Ruppo Zipcoil", zone = "The Hinterlands", subzone = "Quel'Danil Lodge", isMajorCity = false, x = 34.3, y = 37.9, prof = "Engineering",
            recipes = {
                { itemID = 10609, spellID = 12624, reqSkill = 250, prof = "Engineering", name = "Schematic: Mithril Mechanical Dragonling", bop = false },
            },
        },
        [9179] = {
            npcID = 9179, name = "Jazzrik", zone = "Badlands", subzone = "Valley of Fangs", isMajorCity = false, x = 42.6, y = 52.6, prof = "Blacksmithing",
            recipes = {
                { itemID = 10858, spellID = 3494, reqSkill = 130, prof = "Blacksmithing", name = "Plans: Solid Iron Maul", bop = true },
            },
        },
        [12246] = {
            npcID = 12246, name = "Super-Seller 680", zone = "Desolace", subzone = "Gizelton Caravan", isMajorCity = false, x = 40.6, y = 79.3, prof = "Leatherworking",
            recipes = {
                -- ERR-064: Recipe: Elixir of Frost Power (17709) is Feast of Winter Veil event-only (not sold by Super-Seller 680)
                { itemID = 18239, spellID = 22711, reqSkill = 175, prof = "Leatherworking", name = "Pattern: Shadowskin Gloves", bop = false, repNote = "Caravan Vendor" },
            },
        },
        [12245] = {
            npcID = 12245, name = "Vendor-Tron 1000", zone = "Desolace", subzone = "Gizelton Caravan", isMajorCity = false, x = 60.3, y = 38.1, prof = "Tailoring & Cooking",
            recipes = {
                { itemID = 7088, spellID = 8802, reqSkill = 170, prof = "Tailoring", name = "Pattern: Crimson Silk Robe", bop = true, repNote = "Caravan Vendor" },
                { itemID = 12232, spellID = 15863, reqSkill = 175, prof = "Cooking", name = "Recipe: Carrion Surprise", bop = true, repNote = "Caravan Vendor" },
            },
        },
        [4086] = {
            npcID = 4086, name = "Veenix", zone = "Stonetalon Mountains", subzone = "Windshear Crag", isMajorCity = false, x = 58.2, y = 51.6, prof = "Engineering",
            recipes = {
                { itemID = 6716, spellID = 8339, reqSkill = 100, prof = "Engineering", name = "Schematic: EZ-Thro Dynamite", bop = false },
            },
        },
        [11188] = {
            npcID = 11188, name = "Evie Whirlbrew", zone = "Winterspring", subzone = "Everlook", isMajorCity = false, x = 60.8, y = 37.8, prof = "Alchemy",
            recipes = {
                { itemID = 13485, spellID = 17562, reqSkill = 275, prof = "Alchemy", name = "Recipe: Transmute Water to Air", bop = true },
            },
        },
        [11536] = {
            npcID = 11536, name = "Quartermaster Miranda Breechlock", zone = "Eastern Plaguelands", subzone = "Light's Hope Chapel", isMajorCity = false, x = 81.5, y = 59.2, prof = "Alchemy / Enchanting / Tailoring / First Aid",
            repFaction = "Argent Dawn", repFactionID = 529, repNote = "Argent Dawn Reputation (Honored)",
            recipes = {
                { itemID = 13482, spellID = 17559, reqSkill = 275, prof = "Alchemy", name = "Recipe: Transmute Air to Fire", bop = true, repFaction = "Argent Dawn", repFactionID = 529, standing = "Honored", repNote = "Argent Dawn - Honored" },
                { itemID = 19446, spellID = 23801, reqSkill = 290, prof = "Enchanting", name = "Formula: Enchant Bracer - Mana Regeneration", bop = true, repFaction = "Argent Dawn", repFactionID = 529, standing = "Honored", repNote = "Argent Dawn - Honored" },
                { itemID = 19216, spellID = 23664, reqSkill = 255, prof = "Tailoring", name = "Pattern: Argent Boots", bop = true, repFaction = "Argent Dawn", repFactionID = 529, standing = "Honored", repNote = "Argent Dawn - Honored" },
                { itemID = 19442, spellID = 23787, reqSkill = 300, prof = "First Aid", name = "Formula: Powerful Anti-Venom", bop = true, repFaction = "Argent Dawn", repFactionID = 529, standing = "Honored", repNote = "Argent Dawn - Honored" },
            },
        },
        [266901] = {
            npcID = 266901, name = "Pexmit", zone = "Mount Hyjal", subzone = "Dae'gun", isMajorCity = false, x = 46.9, y = 80.7,
            multiSpawn = true,
            locationNote = "Multiple Mount Hyjal spawn points — pin updates dynamically where found",
            prof = "Blacksmithing / Engineering / First Aid / Leatherworking / Tailoring",
            repNote = "Rare Spawn (~40m active / ~2h respawn)",
            recipes = {
                { itemID = 251468, spellID = nil,     reqSkill = 270, prof = "Blacksmithing",  name = "Plans: Bold Dirk",                              bop = true,  currency = "10g", repNote = "Rare Spawn (~40m) • 10g" },
                { itemID = 264233, spellID = nil,     reqSkill = 300, prof = "Engineering",    name = "Schematic: Dimensional Transporter: Mt. Hyjal", bop = true,  currency = "10g", repNote = "Rare Spawn (~40m) • 10g" },
                { itemID = 255729, spellID = 1244436, reqSkill = 275, prof = "First Aid",      name = "Manual: Major Healing Potion",                  bop = false, currency = "8g",  repNote = "Rare Spawn (~40m) • 8g" },
                { itemID = 252877, spellID = nil,     reqSkill = 255, prof = "Leatherworking", name = "Pattern: Tooled Leather Armor",                 bop = true,  currency = "10g", repNote = "Rare Spawn (~40m) • 10g" },
                { itemID = 252933, spellID = nil,     reqSkill = 270, prof = "Leatherworking", name = "Pattern: Supple Scorpid Vest",                  bop = true,  currency = "10g", repNote = "Rare Spawn (~40m) • 10g" },
                { itemID = 254124, spellID = nil,     reqSkill = 250, prof = "Tailoring",      name = "Pattern: Runecloth Cuffs",                      bop = true,  currency = "10g", repNote = "Rare Spawn (~40m) • 10g" },
            },
        },
        [264797] = {
            npcID = 264797, name = "Aisarra Nightmeadow", zone = "Mount Hyjal", subzone = "Summit Camp", isMajorCity = false, x = 71.0, y = 51.2,
            prof = "Blacksmithing / Leatherworking / Tailoring",
            repNote = "Guardians of Hyjal — Crafted Tier 1 (Seal of Armorcrafting / Malleable Essence 274030)",
            recipes = {
                -- Blacksmithing (11 of 20 individually verified: Warrior Glory + Paladin Justice)
                { itemID = 273976, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Justice Leggings",           bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273977, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Justice Gauntlets",          bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273978, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Justice Spaulders",          bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273979, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Justice Greaves",            bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273980, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Justice Legplates",          bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273981, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Justice Gloves",             bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274012, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Legplates of Glory",         bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274013, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Gauntlets of Glory",         bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274014, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Shoulders of Glory",         bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274015, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Greaves of Glory",           bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274016, spellID = nil, reqSkill = 300, prof = "Blacksmithing",  name = "Plans: Legguards of Glory",         bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                -- Leatherworking (18 of 36 individually verified: Druid Grovekeeper + Hunter Wildstalker + Rogue Grimstitch + Shaman Spiritcaller)
                { itemID = 273954, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grovekeeper Shoulderpads", bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273957, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grovekeeper Mitts",        bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273960, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grovekeeper Legguards",    bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273962, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grovekeeper Pauldrons",    bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273963, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grovekeeper Boots",        bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273967, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grovekeeper Treads",       bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273968, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Wildstalker's Legguards",  bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273969, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Wildstalker's Gauntlets",  bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273970, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Wildstalker's Spaulders",  bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273971, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Wildstalker's Greaves",    bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273996, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grimstitch Pants",         bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273997, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grimstitch Gloves",        bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273998, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Grimstitch Spaulders",     bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274002, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Spiritcaller Spaulders",   bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274005, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Spiritcaller Gauntlets",   bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274006, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Spiritcaller Epaulets",    bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274007, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Spiritcaller Greaves",     bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 276545, spellID = nil, reqSkill = 300, prof = "Leatherworking", name = "Pattern: Spiritcaller Boots",       bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                -- Tailoring (10 of 16 individually verified: Mage Manaflare + Priest Conviction + Warlock Demonheart)
                { itemID = 273972, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Manaflare Pants",          bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273973, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Manaflare Gloves",         bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273974, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Manaflare Mantle",         bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273975, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Manaflare Boots",          bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273988, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Pants of Conviction",      bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 273991, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Treads of Conviction",     bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274008, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Demonheart Leggings",      bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274009, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Demonheart Gloves",        bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274010, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Demonheart Spaulders",     bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
                { itemID = 274011, spellID = nil, reqSkill = 300, prof = "Tailoring",      name = "Pattern: Demonheart Boots",         bop = true, repNote = "Guardians of Hyjal — Crafted T1" },
            },
        },
        [15179] = {
            npcID = 15179, name = "Mishta", zone = "Silithus", subzone = "Cenarion Hold", isMajorCity = false, x = 49.8, y = 37.0, prof = "Tailoring",
            repFaction = "Cenarion Circle", repFactionID = 609, repNote = "Cenarion Circle Reputation",
            recipes = {
                { itemID = 22773, spellID = 28481, reqSkill = 300, prof = "Tailoring", name = "Pattern: Sylvan Crown", bop = true, repFaction = "Cenarion Circle", repFactionID = 609, standing = "Honored", repNote = "Cenarion Circle - Honored" },
            },
        },
        [14371] = {
            npcID = 14371, name = "Shen'dralar Provisioner", zone = "Feralas", subzone = "Dire Maul Library", isMajorCity = false, x = 60.2, y = 34.8, prof = "Tailoring",
            locationNote = "Inside Dire Maul West Library",
            recipes = {
                { itemID = 18487, spellID = 22902, reqSkill = 275, prof = "Tailoring", name = "Pattern: Mooncloth Robe", bop = false, repNote = "Instance Vendor — Dire Maul West" },
            },
        },
        [9499] = {
            npcID = 9499, name = "Plugger Spazzring", zone = "Blackrock Depths", subzone = "The Grim Guzzler", isMajorCity = false, x = 35.4, y = 84.2, prof = "Blacksmithing",
            locationNote = "Inside The Grim Guzzler tavern (Blackrock Depths)",
            recipes = {
                { itemID = 11610, spellID = 15292, reqSkill = 240, prof = "Blacksmithing", name = "Plans: Dark Iron Pulverizer", bop = false, repNote = "Instance Vendor — BRD Grim Guzzler" },
            },
        },
        [14624] = {
            npcID = 14624, name = "Master Smith Burninate", zone = "Searing Gorge", subzone = "Thorium Point", isMajorCity = false, x = 38.8, y = 28.5, prof = "Blacksmithing",
            repFaction = "Thorium Brotherhood", repFactionID = 59, repNote = "Thorium Brotherhood — Thorium Point",
            recipes = {
                { itemID = 17051, spellID = 20874, reqSkill = 270, prof = "Blacksmithing", name = "Plans: Dark Iron Bracers", bop = true, repFaction = "Thorium Brotherhood", repFactionID = 59, standing = "Friendly", repNote = "Thorium Brotherhood - Friendly" },
            },
        },
    },
}

-- Major capital cities (used to cleanly separate Major Cities vs. Towns & Outposts in location filters)
VRA.MAJOR_CITIES = {
    ["orgrimmar"] = true,
    ["thunder bluff"] = true,
    ["undercity"] = true,
    ["stormwind"] = true,
    ["stormwind city"] = true,
    ["ironforge"] = true,
    ["darnassus"] = true,
}

function VRA:IsMajorCityZone(zoneName)
    if type(zoneName) ~= "string" or zoneName == "" then return false end
    local low = string.lower(C and C.Trim and C.Trim(zoneName) or zoneName)
    return VRA.MAJOR_CITIES[low] == true
end

function VRA:FormatLocationLabel(subzone, zone, x, y)
    local z = (type(zone) == "string" and zone ~= "") and zone or "Unknown Zone"
    local sz = (type(subzone) == "string" and subzone ~= "") and subzone or nil
    local base = (sz and string.lower(sz) ~= string.lower(z)) and (sz .. " — " .. z) or z
    local nx, ny = tonumber(x), tonumber(y)
    if nx and ny then
        return string.format("%s (%.1f, %.1f)", base, nx, ny)
    end
    return base
end

local function CanonicalZoneCompare(z)
    local low = string.lower(tostring(z or ""))
    if low == "stormwind city" then return "stormwind" end
    return low
end

function VRA:MatchesLocationFilter(filterVal, zone, subzone)
    local f = tostring(filterVal or "ALL")
    if f == "" or f == "ALL" then return true end
    local z = (type(zone) == "string") and zone or ""
    local sz = (type(subzone) == "string") and subzone or ""
    if f == "MAJOR_CITIES" then
        return VRA:IsMajorCityZone(z)
    elseif f == "TOWNS_OUTPOSTS" then
        return not VRA:IsMajorCityZone(z)
    elseif string.sub(f, 1, 8) == "SUBZONE:" then
        local want = CanonicalZoneCompare(string.sub(f, 9))
        return CanonicalZoneCompare(sz) == want or CanonicalZoneCompare(z) == want
    elseif string.sub(f, 1, 5) == "ZONE:" then
        local want = CanonicalZoneCompare(string.sub(f, 6))
        return CanonicalZoneCompare(z) == want
    end
    local wf = CanonicalZoneCompare(f)
    return CanonicalZoneCompare(z) == wf or CanonicalZoneCompare(sz) == wf
end

function VRA:GetLocationFilterDisplayLabel(filterVal)
    local f = tostring(filterVal or "ALL")
    if f == "" or f == "ALL" then return "All Locations" end
    if f == "MAJOR_CITIES" then return "Major Cities" end
    if f == "TOWNS_OUTPOSTS" then return "Towns & Outposts" end
    if string.sub(f, 1, 8) == "SUBZONE:" then return string.sub(f, 9) end
    if string.sub(f, 1, 5) == "ZONE:" then return string.sub(f, 6) end
    return f
end

-- Verified WoW: Forever (1.60.1 / Interface 16001) baseline zones so every represented zone/hub
-- is always selectable in the Location dropdown without dropping or truncating any zone.
VRA.FOREVER_CATALOG_ZONES = {
    "Arathi Highlands", "Ashenvale", "Azshara", "Badlands", "Blackrock Depths",
    "Burning Steppes", "Darkshore", "Darnassus", "Desolace", "Dun Morogh",
    "Durotar", "Duskwood", "Dustwallow Marsh", "Eastern Plaguelands", "Elwynn Forest",
    "Felwood", "Feralas", "Hillsbrad Foothills", "Ironforge", "Loch Modan",
    "Moonglade", "Mulgore", "Orgrimmar", "Redridge Mountains", "Rivendell",
    "Riverglades", "Searing Gorge", "Silithus", "Silverpine Forest",
    "Stonetalon Mountains", "Stormwind", "Stranglethorn Vale", "Swamp of Sorrows",
    "Tanaris", "Teldrassil", "The Barrens", "The Hinterlands", "Thousand Needles",
    "Thunder Bluff", "Tirisfal Glades", "Un'Goro Crater", "Undercity",
    "Western Plaguelands", "Westfall", "Wetlands", "Winterspring", "Zephras Isle",
}

-- Build ordered dynamic Location filter options from all represented WoW: Forever (1.60.1) zones, hubs & records
function VRA:BuildLocationFilterOptions(records)
    local opts = {
        { value = "ALL",                    label = "All Locations" },
        { value = "MAJOR_CITIES",           label = "Major Cities" },
        { value = "TOWNS_OUTPOSTS",         label = "Towns & Outposts" },
        { value = "SUBZONE:The Crossroads", label = "The Crossroads" },
    }
    local seenZones = {}
    local seenSubzones = { ["the crossroads"] = true }
    local zoneList = {}
    local townList = {}

    local function addLoc(z, sz)
        if type(z) == "string" and z ~= "" then
            local zl = string.lower(z)
            if not seenZones[zl] then
                seenZones[zl] = true
                table.insert(zoneList, z)
            end
        end
        if type(sz) == "string" and sz ~= "" and (not z or string.lower(sz) ~= string.lower(z)) and not VRA:IsMajorCityZone(z) then
            local szl = string.lower(sz)
            if not seenSubzones[szl] then
                seenSubzones[szl] = true
                table.insert(townList, { subzone = sz, zone = z })
            end
        end
    end

    -- 1. Seed all verified WoW: Forever (1.60.1) catalog zones (including Dustwallow Marsh, Rivendell, Riverglades, Tirisfal Glades)
    for _, z in ipairs(VRA.FOREVER_CATALOG_ZONES) do
        addLoc(z, nil)
    end

    -- 2. Include all active-faction + Neutral vendors (including Favor/Supply hubs with empty initial recipe lists)
    local facVendors = VRA:GetFactionVendors()
    if type(facVendors) == "table" then
        for _, vData in pairs(facVendors) do
            if type(vData) == "table" then
                addLoc(vData.zone, vData.subzone)
            end
        end
    end

    -- 3. Include all Profession Book & Manual vendor/quest/drop locations
    if NS and type(NS.PROFESSION_BOOK_RECIPES) == "table" then
        for _, bk in ipairs(NS.PROFESSION_BOOK_RECIPES) do
            if type(bk) == "table" then
                addLoc(bk.zone, bk.subzone)
            end
        end
    end

    -- 4. Include all passed-in dynamic/sighted records
    if type(records) == "table" then
        for _, r in ipairs(records) do
            if type(r) == "table" then
                addLoc(r.zone, r.subzone)
            end
        end
    end

    table.sort(zoneList, function(a, b) return string.lower(a) < string.lower(b) end)
    table.sort(townList, function(a, b) return string.lower(a.subzone) < string.lower(b.subzone) end)

    -- List all Zones alphabetically first so every zone (Dustwallow Marsh, Rivendell, Riverglades, Tirisfal Glades, etc.)
    -- is immediately discoverable without scrolling past 40+ subzones, followed by Towns & Outposts.
    for _, z in ipairs(zoneList) do
        table.insert(opts, { value = "ZONE:" .. z, label = "Zone: " .. z })
    end
    for _, t in ipairs(townList) do
        local lbl = t.zone and (t.subzone .. " — " .. t.zone) or t.subzone
        table.insert(opts, { value = "SUBZONE:" .. t.subzone, label = lbl })
    end
    return opts
end

-- Flattened lookup table (stamps explicit faction & deduplicates each vendor's recipes by itemID + npcName)
VRA.VENDOR_RECIPES = {}
for facKey, facTbl in pairs(VRA.VENDORS_BY_FACTION) do
    if type(facTbl) == "table" then
        for vKey, vData in pairs(facTbl) do
            if type(vData) == "table" then
                vData.faction = facKey
                if type(vData.recipes) == "table" and #vData.recipes > 1 then
                    local deduped = {}
                    local seenRec = {}
                    local npcLow = string.lower(tostring(vData.name or vKey))
                    for _, rec in ipairs(vData.recipes) do
                        if type(rec) == "table" then
                            local idPart = tonumber(rec.itemID) and tostring(tonumber(rec.itemID)) or string.lower(tostring(rec.name or ""))
                            local dk = idPart .. "::" .. npcLow
                            if not seenRec[dk] then
                                seenRec[dk] = rec
                                table.insert(deduped, rec)
                            else
                                -- Enrich existing entry without duplicating
                                local ex = seenRec[dk]
                                if rec.bop == true then ex.bop = true end
                                if rec.spellID and not ex.spellID then ex.spellID = rec.spellID end
                                if rec.repFaction and not ex.repFaction then ex.repFaction = rec.repFaction end
                                if rec.repFactionID and not ex.repFactionID then ex.repFactionID = rec.repFactionID end
                                if rec.standing and not ex.standing then ex.standing = rec.standing end
                                if rec.repNote and not ex.repNote then ex.repNote = rec.repNote end
                                if rec.currency and not ex.currency then ex.currency = rec.currency end
                            end
                        end
                    end
                    vData.recipes = deduped
                end
                VRA.VENDOR_RECIPES[vKey] = vData
            end
        end
    end
end

-- Nil-safe faction-filtered vendor table (returns ONLY active faction + Neutral vendors)
function VRA:GetFactionVendors(factionOpt)
    local fac = factionOpt
    if not fac and NS and type(NS.GetContextKeys) == "function" then
        local ok, _, f = pcall(NS.GetContextKeys, NS)
        if ok then fac = f end
    end
    local out = {}
    local function copyBucket(tbl)
        if type(tbl) ~= "table" then return end
        for k, v in pairs(tbl) do
            if type(v) == "table" then out[k] = v end
        end
    end
    if fac == "Horde" or fac == "Alliance" then
        copyBucket(VRA.VENDORS_BY_FACTION[fac])
    else
        copyBucket(VRA.VENDORS_BY_FACTION.Horde)
        copyBucket(VRA.VENDORS_BY_FACTION.Alliance)
    end
    copyBucket(VRA.VENDORS_BY_FACTION.Neutral)
    return out
end

local RECIPE_PREFIXES = {
    "pattern:", "plans:", "schematic:", "formula:", "recipe:", "manual:", "blueprint:",
    "expert first aid", "expert fishing", "expert cookbook",
}

local function IsRecipeItemName(name)
    if not name or (C and C.IsSecret and C.IsSecret(name)) then return false end
    local trimmed = (C and type(C.Trim) == "function") and C.Trim(tostring(name)) or string.gsub(tostring(name), "^%s*(.-)%s*$", "%1")
    local low = string.lower(trimmed)
    for _, prefix in ipairs(RECIPE_PREFIXES) do
        if string.sub(low, 1, #prefix) == prefix then
            return true
        end
    end
    return false
end

local KNOWN_PROFS_LOWER = {
    ["herbalism"] = "Herbalism",
    ["alchemy"] = "Alchemy",
    ["enchanting"] = "Enchanting",
    ["mining"] = "Mining",
    ["blacksmithing"] = "Blacksmithing",
    ["engineering"] = "Engineering",
    ["leatherworking"] = "Leatherworking",
    ["skinning"] = "Skinning",
    ["tailoring"] = "Tailoring",
    ["cooking"] = "Cooking",
    ["fishing"] = "Fishing",
    ["first aid"] = "First Aid",
}

local function ApplyAlertBackdrop(f, opts)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, opts or { kind = "window" })
        return
    end
    if f.SetBackdrop then
        local ok = pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.039, 0.098, 0.184, 0.97)
            f:SetBackdropBorderColor(0.961, 0.651, 0.137, 1.0)
        end)
        if ok then return end
    end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then
        bg:SetColorTexture(0.039, 0.098, 0.184, 0.97)
    else
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.039, 0.098, 0.184, 0.97)
    end
end

local function NormalizeRecipeKey(name)
    if not name or C.IsSecret(name) then return nil, nil end
    local clean = string.lower(C.Trim(tostring(name)))
    if clean == "" then return nil, nil end
    local stripped = string.gsub(clean, "^[a-z]+:%s*", "")
    return clean, stripped
end

local function GetCharLearnedTable(charNameOverride)
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.learnedRecipesByChar = WOWEngineDB.learnedRecipesByChar or {}
    local cKey = C.CanonicalCharKey(charNameOverride or C.GetPlayerName() or "Player") or "player"
    WOWEngineDB.learnedRecipesByChar[cKey] = WOWEngineDB.learnedRecipesByChar[cKey] or {}
    return WOWEngineDB.learnedRecipesByChar[cKey], cKey
end

local function GetCharUnknownTable(charNameOverride)
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.unknownRecipesByChar = WOWEngineDB.unknownRecipesByChar or {}
    local cKey = C.CanonicalCharKey(charNameOverride or C.GetPlayerName() or "Player") or "player"
    WOWEngineDB.unknownRecipesByChar[cKey] = WOWEngineDB.unknownRecipesByChar[cKey] or {}
    return WOWEngineDB.unknownRecipesByChar[cKey], cKey
end

local function GetVendorSightingsDB()
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.vendorRecipeSightings = WOWEngineDB.vendorRecipeSightings or {}
    return WOWEngineDB.vendorRecipeSightings
end

local function NormalizeProfName(rawProf)
    if type(rawProf) ~= "string" or rawProf == "" then return nil end
    local trimmed = (C and type(C.Trim) == "function") and C.Trim(rawProf) or string.gsub(rawProf, "^%s*(.-)%s*$", "%1")
    local low = string.lower(trimmed or "")
    if low == "" then return nil end
    if KNOWN_PROFS_LOWER[low] then return KNOWN_PROFS_LOWER[low] end
    for pLow, pCanon in pairs(KNOWN_PROFS_LOWER) do
        if string.find(low, pLow, 1, true) then
            return pCanon
        end
    end
    return trimmed
end

local function MergeNormalizedProfMap(dest, src, strictPositiveOnly)
    if type(dest) ~= "table" or type(src) ~= "table" then return end
    for k, v in pairs(src) do
        local ck = NormalizeProfName(k)
        if ck then
            local rawNum = tonumber(v)
            if strictPositiveOnly then
                if rawNum and rawNum >= 1 then
                    if not dest[ck] or rawNum > (tonumber(dest[ck]) or 0) then
                        dest[ck] = rawNum
                    end
                end
            else
                local rank = rawNum or 1
                if not dest[ck] or rank > (tonumber(dest[ck]) or 0) then
                    dest[ck] = rank
                end
            end
        end
    end
end

local function GetPlayerAllProfessions()
    local all = {}
    local prim = (C and C.GetPlayerProfessions) and C.GetPlayerProfessions() or {}
    local subs = (C and C.GetPlayerSubProfessions) and C.GetPlayerSubProfessions() or {}
    MergeNormalizedProfMap(all, prim, true)
    MergeNormalizedProfMap(all, subs, true)
    -- ERR-085: Direct WoW: Forever 16001 skill-line fallback so newly learned skill-1 professions are detected immediately
    if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local okN, num = pcall(GetNumSkillLines)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okS, sName, isHeader, _, sRank = pcall(GetSkillLineInfo, i)
                if okS and not isHeader and type(sName) == "string" and (not C or not C.IsSecret or not C.IsSecret(sName)) then
                    local ck = NormalizeProfName(sName)
                    local rn = tonumber(sRank)
                    if ck and rn and rn >= 1 and (not all[ck] or rn > all[ck]) then
                        all[ck] = rn
                    end
                end
            end
        end
    end
    return all
end

local function IsLivePlayerProfessionsLoaded(liveProfs)
    if type(liveProfs) == "table" and next(liveProfs) ~= nil then
        return true
    end
    if type(GetNumSkillLines) == "function" then
        local okN, num = pcall(GetNumSkillLines)
        if okN and (tonumber(num) or 0) > 0 then
            return true
        end
    end
    if type(GetProfessions) == "function" then
        local okP = pcall(GetProfessions)
        if okP then
            return true
        end
    end
    return false
end

local function PruneDroppedProfsFromScanMeta(charName, activeProfMap)
    if not charName or type(activeProfMap) ~= "table" then return end
    if type(WOWEngineDB) ~= "table" or type(WOWEngineDB.recipeScanMeta) ~= "table" then return end
    local ck = C and C.CanonicalCharKey and C.CanonicalCharKey(charName) or nil
    local meta = ck and WOWEngineDB.recipeScanMeta[ck] or nil
    if type(meta) == "table" and type(meta.profs) == "table" then
        for pName in pairs(meta.profs) do
            local canon = NormalizeProfName(pName)
            if not canon or (tonumber(activeProfMap[canon]) or 0) <= 0 then
                meta.profs[pName] = nil
            end
        end
    end
end

local function ResolveRosterEntryForChar(charInfo, charName)
    if type(charInfo) == "table" and (type(charInfo.professions) == "table" or type(charInfo.subProfessions) == "table" or charInfo.source ~= nil) then
        return charInfo
    end
    if not charName or not NS or type(NS.GetActiveRoster) ~= "function" then return charInfo end
    local roster = NS:GetActiveRoster()
    if type(roster) ~= "table" then return charInfo end
    if type(roster[charName]) == "table" then
        return roster[charName]
    end
    local wantKey = C and C.CanonicalCharKey and C.CanonicalCharKey(charName) or nil
    if wantKey then
        for rName, rInfo in pairs(roster) do
            if type(rInfo) == "table" and C.CanonicalCharKey(rName) == wantKey then
                return rInfo
            end
        end
    end
    return charInfo
end

local function HasScannedRosterProfData(rEntry)
    if type(rEntry) ~= "table" then return false end
    if rEntry.professionsScanned == true or rEntry.source == "login" or rEntry.source == "altoholic" then
        return true
    end
    if type(rEntry.professions) == "table" and next(rEntry.professions) ~= nil then
        return true
    end
    if type(rEntry.subProfessions) == "table" and next(rEntry.subProfessions) ~= nil then
        return true
    end
    return false
end

-- FU-028(b) & ERR-105: Strictly returns ONLY professions this character CURRENTLY has trained (rank >= 1).
-- Never pulls unlearned/planned professions (skill == 0) or stale dropped-profession recipeScanMeta into learned maps.
local function GetCharacterLearnedProfessions(charInfo, charName)
    local targetName = charName or (type(charInfo) == "table" and charInfo.name) or nil
    if targetName and C and C.IsCurrentPlayer and C.IsCurrentPlayer(targetName) then
        local live = GetPlayerAllProfessions()
        if IsLivePlayerProfessionsLoaded(live) then
            PruneDroppedProfsFromScanMeta(targetName, live)
            return live
        end
    end

    local learned = {}
    local rEntry = ResolveRosterEntryForChar(charInfo, targetName)
    local hasRosterScan = HasScannedRosterProfData(rEntry)

    if type(rEntry) == "table" then
        MergeNormalizedProfMap(learned, rEntry.professions, true)
        MergeNormalizedProfMap(learned, rEntry.subProfessions, true)
    end
    if type(charInfo) == "table" and charInfo ~= rEntry then
        MergeNormalizedProfMap(learned, charInfo.professions, true)
        MergeNormalizedProfMap(learned, charInfo.subProfessions, true)
    end
    if targetName and NS and NS.Roster and type(NS.Roster.GetCharacterProfessionProfile) == "function" then
        local okP, prof = pcall(NS.Roster.GetCharacterProfessionProfile, NS.Roster, targetName)
        if okP and type(prof) == "table" then
            if prof.p1 and type(prof.p1.name) == "string" and prof.p1.name ~= "" and prof.p1.name ~= "None" then
                local sk1 = tonumber(prof.p1.skill or prof.p1.rank) or 0
                local ck1 = (prof.p1.learned ~= false and sk1 >= 1) and NormalizeProfName(prof.p1.name) or nil
                if ck1 and (not learned[ck1] or sk1 > learned[ck1]) then learned[ck1] = sk1 end
            end
            if prof.p2 and type(prof.p2.name) == "string" and prof.p2.name ~= "" and prof.p2.name ~= "None" then
                local sk2 = tonumber(prof.p2.skill or prof.p2.rank) or 0
                local ck2 = (prof.p2.learned ~= false and sk2 >= 1) and NormalizeProfName(prof.p2.name) or nil
                if ck2 and (not learned[ck2] or sk2 > learned[ck2]) then learned[ck2] = sk2 end
            end
            if type(prof.subs) == "table" then
                MergeNormalizedProfMap(learned, prof.subs, true)
            end
        end
    end

    -- ERR-105: Only fall back to recipeScanMeta when no scanned roster entry exists at all,
    -- so a dropped profession's historical TradeSkill scan never resurrects on a scanned character!
    if (not hasRosterScan) and targetName and type(WOWEngineDB) == "table" and type(WOWEngineDB.recipeScanMeta) == "table" then
        local ck = C and C.CanonicalCharKey and C.CanonicalCharKey(targetName) or nil
        local meta = ck and WOWEngineDB.recipeScanMeta[ck] or nil
        if type(meta) == "table" and type(meta.profs) == "table" then
            for pName, hasIt in pairs(meta.profs) do
                local canon = hasIt and NormalizeProfName(pName) or nil
                if canon and not learned[canon] then
                    learned[canon] = 1
                end
            end
        end
    elseif hasRosterScan and targetName then
        PruneDroppedProfsFromScanMeta(targetName, learned)
    end
    return learned
end

-- ERR-105: Authoritative profession-ownership check for self & roster alts.
-- Returns: hasProf (true | false | nil), skillRank (number), isAuthoritative (boolean)
--   true,  rank, true  -> confirmed trained (rank >= 1)
--   false, 0,    true  -> definitively NOT trained on this character
--   nil,   0,    false -> offline character has zero scanned roster data yet
function VRA:CharHasProfession(charName, profName, charInfoOpt)
    local canonProf = NormalizeProfName(profName)
    if not canonProf then
        return nil, 0, false
    end
    local targetName = charName or (C and C.GetPlayerName and C.GetPlayerName()) or "Player"
    local isSelf = (C and C.IsCurrentPlayer and C.IsCurrentPlayer(targetName)) or false

    if isSelf then
        local live = GetPlayerAllProfessions()
        if IsLivePlayerProfessionsLoaded(live) then
            PruneDroppedProfsFromScanMeta(targetName, live)
            local rk = tonumber(live[canonProf]) or 0
            if rk >= 1 then
                return true, rk, true
            end
            return false, 0, true
        end
    end

    local rEntry = ResolveRosterEntryForChar(charInfoOpt, targetName)
    local hasRosterScan = HasScannedRosterProfData(rEntry)

    -- Also check live DataStore character profession slots if DataStore is loaded for an alt not yet imported into roster
    if (not hasRosterScan) and (not isSelf) and C and type(C.GetAltoholicCharacters) == "function" and _G.DataStore then
        local realm, faction = (NS and type(NS.GetContextKeys) == "function") and NS:GetContextKeys() or nil, nil
        local okDS, dsList = pcall(C.GetAltoholicCharacters, realm, faction)
        if okDS and type(dsList) == "table" then
            local wantKey = C.CanonicalCharKey and C.CanonicalCharKey(targetName) or nil
            for _, dch in ipairs(dsList) do
                if type(dch) == "table" and dch.name and (dch.name == targetName or (wantKey and C.CanonicalCharKey(dch.name) == wantKey)) then
                    rEntry = dch
                    hasRosterScan = true
                    break
                end
            end
        end
    end

    local learned = GetCharacterLearnedProfessions(rEntry, targetName)
    local rk = tonumber(learned[canonProf]) or 0
    if hasRosterScan then
        if rk >= 1 then
            return true, rk, true
        end
        return false, 0, true
    end
    if rk >= 1 then
        return true, rk, false
    end
    return nil, 0, false
end

VRA.GetCharacterLearnedProfessions = GetCharacterLearnedProfessions

local function GetCharacterAllProfessions(charInfo, charName)
    return GetCharacterLearnedProfessions(charInfo, charName)
end

local function GetCharScanMeta(charNameOverride)
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.recipeScanMeta = WOWEngineDB.recipeScanMeta or {}
    local cKey = C.CanonicalCharKey(charNameOverride or C.GetPlayerName() or "Player") or "player"
    if type(WOWEngineDB.recipeScanMeta[cKey]) ~= "table" then
        WOWEngineDB.recipeScanMeta[cKey] = { scannedAt = 0, profs = {}, count = 0 }
    end
    return WOWEngineDB.recipeScanMeta[cKey], cKey
end

local function GetCharOwnedRecipesTable(charNameOverride)
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.ownedRecipesByChar = WOWEngineDB.ownedRecipesByChar or {}
    local cKey = C.CanonicalCharKey(charNameOverride or C.GetPlayerName() or "Player") or "player"
    if type(WOWEngineDB.ownedRecipesByChar[cKey]) ~= "table" then
        WOWEngineDB.ownedRecipesByChar[cKey] = {}
    end
    return WOWEngineDB.ownedRecipesByChar[cKey], cKey
end

-- Scan current character's bags (and bank when open or via GetItemCount) for owned recipe items (nil-safe)
function VRA:ScanOwnedBagAndBankRecipes(includeBankSlots)
    local ownedTbl = GetCharOwnedRecipesTable()
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9

    -- Reset live bag counts (preserve previously scanned bank counts unless bank is open now)
    for k, v in pairs(ownedTbl) do
        if type(v) == "table" then
            v.bags = 0
            if includeBankSlots then v.bank = 0 end
        else
            ownedTbl[k] = nil
        end
    end

    local function recordOwned(itemID, itemName, count, isBank)
        local cnt = tonumber(count) or 1
        local numID = tonumber(itemID)
        local fullKey = NormalizeRecipeKey(itemName)
        local keys = {}
        if numID and numID > 0 then table.insert(keys, "item:" .. tostring(numID)) end
        if fullKey then table.insert(keys, fullKey) end
        for _, k in ipairs(keys) do
            local entry = type(ownedTbl[k]) == "table" and ownedTbl[k] or { bags = 0, bank = 0 }
            if isBank then
                entry.bank = (tonumber(entry.bank) or 0) + cnt
            else
                entry.bags = (tonumber(entry.bags) or 0) + cnt
            end
            entry.name = itemName or entry.name
            entry.itemID = numID or entry.itemID
            ownedTbl[k] = entry
        end
    end

    local function scanContainer(bagID, isBank)
        if not C.GetContainerNumSlots then return end
        local slots = C.GetContainerNumSlots(bagID)
        for slot = 1, slots do
            local _, count, _, _, link, itemID = C.GetContainerItemDetails(bagID, slot)
            if not link then link = C.GetContainerItemLink(bagID, slot) end
            if link then
                itemID = tonumber(itemID) or C.ExtractItemID(link)
                local itemName = C.ExtractItemName(link)
                local isRec = IsRecipeItemName(itemName)
                if not isRec then
                    local _, instType, _, _, _, classID = C.GetItemInfoInstant(link)
                    if classID == recipeClassID or instType == "Recipe" then
                        isRec = true
                    end
                end
                if isRec then
                    recordOwned(itemID, itemName, count, isBank)
                end
            end
        end
    end

    -- 1. Scan active bags 0..maxBags
    local maxBags = C.GetMaxBagIndex and C.GetMaxBagIndex() or 4
    for bag = 0, maxBags do
        scanContainer(bag, false)
    end

    -- 2. Scan live bank containers (-1 + B1-B8) when BankFrame is open
    if includeBankSlots or (BankFrame and BankFrame.IsShown and BankFrame:IsShown()) then
        local baseBankID, firstBankBag, numBankBags = C.GetBankBagIDRange()
        scanContainer(baseBankID, true)
        for slotIdx = 1, numBankBags do
            local bBag = (type(C.GetBankBagSlotInfo) == "function" and C.GetBankBagSlotInfo(slotIdx)) or (firstBankBag + slotIdx - 1)
            scanContainer(bBag, true)
        end
    end

    -- 3. Refresh bank counts for catalog recipe itemIDs ONLY when bank is open or once on initial login seed
    -- (P0 loot-perf: avoids 1,100+ GetItemCount API calls on every ordinary mob/container loot!)
    if (includeBankSlots or not VRA._bankRecipeCountsSeeded) and type(VRA.RECIPE_META_BY_ITEM_ID) == "table" then
        VRA._bankRecipeCountsSeeded = true
        for iid, rec in pairs(VRA.RECIPE_META_BY_ITEM_ID) do
            local bagCnt, totCnt = nil, nil
            if C_Item and type(C_Item.GetItemCount) == "function" then
                local okB, bc = pcall(C_Item.GetItemCount, iid, false)
                local okT, tc = pcall(C_Item.GetItemCount, iid, true)
                if okB and type(bc) == "number" then bagCnt = bc end
                if okT and type(tc) == "number" then totCnt = tc end
            elseif type(GetItemCount) == "function" then
                local okB, bc = pcall(GetItemCount, iid, false)
                local okT, tc = pcall(GetItemCount, iid, true)
                if okB and type(bc) == "number" then bagCnt = bc end
                if okT and type(tc) == "number" then totCnt = tc end
            end
            if totCnt and bagCnt and (totCnt - bagCnt) > 0 then
                local bankDelta = totCnt - bagCnt
                local kId = "item:" .. tostring(iid)
                local e = type(ownedTbl[kId]) == "table" and ownedTbl[kId] or { bags = bagCnt, bank = 0 }
                e.bank = math.max(tonumber(e.bank) or 0, bankDelta)
                e.itemID = iid
                e.name = rec.name or e.name
                ownedTbl[kId] = e
                local rk = NormalizeRecipeKey(rec.name)
                if rk then ownedTbl[rk] = e end
            end
        end
    end

    -- Prune empty entries & build lightweight fingerprint so MapPins only refreshes when owned recipes actually change
    local sigParts = {}
    for k, v in pairs(ownedTbl) do
        if type(v) ~= "table" or ((tonumber(v.bags) or 0) <= 0 and (tonumber(v.bank) or 0) <= 0) then
            ownedTbl[k] = nil
        elseif string.sub(tostring(k), 1, 5) == "item:" then
            sigParts[#sigParts + 1] = tostring(k) .. "=" .. tostring(tonumber(v.bags) or 0) .. ":" .. tostring(tonumber(v.bank) or 0)
        end
    end
    table.sort(sigParts)
    local newSig = table.concat(sigParts, ";")
    local changed = (VRA._lastOwnedRecipeSig ~= newSig)
    VRA._lastOwnedRecipeSig = newSig
    return changed
end

-- Build clear required-skill & bag/bank ownership annotation string (nil-safe)
function VRA:FormatRecipeSkillNote(charName, rec, charProfs, locLabel)
    if type(rec) ~= "table" then return "" end
    local prof = rec.prof
    local reqSkill = tonumber(rec.reqSkill)
    local curSkill = (type(charProfs) == "table" and prof) and tonumber(charProfs[prof]) or nil
    local profLabel = prof or "Skill"

    if locLabel and locLabel ~= "" then
        if reqSkill and reqSkill > 0 then
            if curSkill and curSkill >= reqSkill then
                return string.format("Already owned in %s — learnable now! (%s %d/%d)", locLabel, profLabel, curSkill, reqSkill)
            elseif curSkill then
                return string.format("Already owned in %s — requires %s %d (have %d)", locLabel, profLabel, reqSkill, curSkill)
            else
                return string.format("Already owned in %s — requires Skill %d", locLabel, reqSkill)
            end
        end
        return "Already owned in " .. locLabel
    end

    if reqSkill and reqSkill > 0 then
        if curSkill then
            return string.format("Requires %s %d (have %d)", profLabel, reqSkill, curSkill)
        end
        return string.format("Requires %s %d", profLabel, reqSkill)
    end
    return prof and ("Requires " .. prof) or ""
end

-- ERR-069: WoW Lua 1-indexed standingID labels & ranks (1=Hated..8=Exalted; 4=Neutral..8=Exalted)
VRA.REP_STANDING_LABELS = {
    [1] = "Hated",
    [2] = "Hostile",
    [3] = "Unfriendly",
    [4] = "Neutral",
    [5] = "Friendly",
    [6] = "Honored",
    [7] = "Revered",
    [8] = "Exalted",
}
VRA.REP_STANDING_RANK = {
    hated      = 1,
    hostile    = 2,
    unfriendly = 3,
    neutral    = 4,
    friendly   = 5,
    honored    = 6,
    revered    = 7,
    exalted    = 8,
}
VRA.REP_STANDING_CANON = {
    hated      = "Hated",
    hostile    = "Hostile",
    unfriendly = "Unfriendly",
    neutral    = "Neutral",
    friendly   = "Friendly",
    honored    = "Honored",
    revered    = "Revered",
    exalted    = "Exalted",
}

local REP_ICON_READY     = "|TInterface\\RaidFrame\\ReadyCheck-Ready:13:13|t"
local REP_ICON_NOT_READY = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:13:13|t"

VRA._playerRepCache = nil
VRA._pmRepIndexBuilt = false
VRA._pmRepByItemID = {}
VRA._pmRepBySpellID = {}
VRA._pmRepByKey = {}

function VRA:InvalidateReputationCache()
    VRA._playerRepCache = nil
end

local function NormalizeFactionKey(name)
    if type(name) ~= "string" then return nil end
    local s = string.lower(string.gsub(name, "^%s*(.-)%s*$", "%1"))
    if s == "" then return nil end
    return s
end

-- Parse strictly "<Faction> - <Standing>" where <Standing> is a valid WoW standing word.
-- Ignores descriptive non-rep notes ("Limited Supply", "Caravan Vendor", "Rare Spawn (~40m)", "Instance Vendor — ...").
local function ParseStrictRepNote(repNote)
    if type(repNote) ~= "string" or repNote == "" then return nil, nil end
    local fac, st = string.match(repNote, "^%s*(.-)%s*%-%s*([%a]+)%s*$")
    if not fac or fac == "" or not st then return nil, nil end
    local stLow = string.lower(st)
    local canon = VRA.REP_STANDING_CANON[stLow]
    if not canon then return nil, nil end
    return fac, canon
end

local function EnsurePMRepIndex()
    if VRA._pmRepIndexBuilt then return end
    local pm = NS and NS.ProfessionMatrices
    if type(pm) ~= "table" or type(pm.REPUTATION_RECIPES) ~= "table" then return end
    VRA._pmRepIndexBuilt = true
    for _, entry in ipairs(pm.REPUTATION_RECIPES) do
        if type(entry) == "table" then
            local fac, st = entry.repFaction, entry.standing
            if (not fac or not st) and type(entry.source) == "string" then
                fac, st = ParseStrictRepNote(entry.source)
            end
            if not fac and type(entry.faction) == "string" and entry.faction ~= "Neutral" and entry.faction ~= "Horde" and entry.faction ~= "Alliance" then
                fac = entry.faction
            end
            if fac and st then
                local stCanon = VRA.REP_STANDING_CANON[string.lower(tostring(st))]
                if stCanon then
                    local recInfo = { repFaction = fac, repFactionID = tonumber(entry.repFactionID or entry.factionID), standing = stCanon }
                    local iid = tonumber(entry.itemID)
                    local sid = tonumber(entry.spellID)
                    if iid and not VRA._pmRepByItemID[iid] then VRA._pmRepByItemID[iid] = recInfo end
                    if sid and not VRA._pmRepBySpellID[sid] then VRA._pmRepBySpellID[sid] = recInfo end
                    local fk, sk = NormalizeRecipeKey(entry.name)
                    if fk and not VRA._pmRepByKey[fk] then VRA._pmRepByKey[fk] = recInfo end
                    if sk and sk ~= "" and not VRA._pmRepByKey[sk] then VRA._pmRepByKey[sk] = recInfo end
                end
            end
        end
    end
end

-- Scan active player's live reputation standings safely on WoW: Forever 16001 (C_Reputation + GetFactionInfo).
-- Caches in memory until UPDATE_FACTION & persists a lightweight snapshot per character for Matrix alt lookups.
function VRA:ScanActivePlayerReputations(force)
    if (not force) and type(VRA._playerRepCache) == "table" then
        return VRA._playerRepCache
    end
    local byName = {}
    local byID = {}

    if C_Reputation and type(C_Reputation.GetNumFactions) == "function" and type(C_Reputation.GetFactionDataByIndex) == "function" then
        local okN, num = pcall(C_Reputation.GetNumFactions)
        num = (okN and type(num) == "number") and num or 0
        for i = 1, num do
            local okD, data = pcall(C_Reputation.GetFactionDataByIndex, i)
            if okD and type(data) == "table" then
                local rName = data.name
                local stID = tonumber(data.reaction or data.standingID)
                local fid = tonumber(data.factionID)
                if type(rName) == "string" and not (C and C.IsSecret and C.IsSecret(rName)) and stID then
                    local nk = NormalizeFactionKey(rName)
                    if nk then byName[nk] = stID end
                end
                if fid and stID then
                    byID[fid] = stID
                end
            end
        end
    elseif type(GetNumFactions) == "function" and type(GetFactionInfo) == "function" then
        local okN, num = pcall(GetNumFactions)
        num = (okN and type(num) == "number") and num or 0
        for i = 1, num do
            local okF, rName, _, standingID, _, _, _, _, _, isHeader, _, _, _, _, fid = pcall(GetFactionInfo, i)
            if okF and not isHeader and type(rName) == "string" and not (C and C.IsSecret and C.IsSecret(rName)) then
                local stID = tonumber(standingID)
                if stID then
                    local nk = NormalizeFactionKey(rName)
                    if nk then byName[nk] = stID end
                    local nfid = tonumber(fid)
                    if nfid then byID[nfid] = stID end
                end
            end
        end
    end

    local snap = { byName = byName, byID = byID }
    VRA._playerRepCache = snap

    -- Persist compact snapshot per character for cross-character Matrix tooltip badges
    if type(WOWEngineDB) == "table" then
        local playerName = C and type(C.GetPlayerName) == "function" and C.GetPlayerName() or nil
        if type(playerName) == "string" and playerName ~= "" then
            WOWEngineDB.reputationsByChar = type(WOWEngineDB.reputationsByChar) == "table" and WOWEngineDB.reputationsByChar or {}
            local persisted = {}
            for k, v in pairs(byName) do persisted[k] = v end
            for fid, v in pairs(byID) do persisted["id:" .. tostring(fid)] = v end
            WOWEngineDB.reputationsByChar[playerName] = persisted
        end
    end
    return snap
end

-- Returns: standingRank (1..8 or nil), standingLabel ("Friendly" or nil), isEvaluated (true for active player or cached alt)
function VRA:GetPlayerFactionStanding(factionName, factionID, targetCharName)
    local playerName = C and type(C.GetPlayerName) == "function" and C.GetPlayerName() or nil
    local isActivePlayer = (not targetCharName) or (playerName and string.lower(tostring(targetCharName)) == string.lower(tostring(playerName)))
    local nk = NormalizeFactionKey(factionName)
    local nfid = tonumber(factionID)

    if isActivePlayer then
        local snap = VRA:ScanActivePlayerReputations(false)
        local stID = nil
        if nfid and snap.byID[nfid] then
            stID = snap.byID[nfid]
        elseif nfid and C_Reputation and type(C_Reputation.GetFactionDataByID) == "function" then
            local okD, data = pcall(C_Reputation.GetFactionDataByID, nfid)
            if okD and type(data) == "table" then
                stID = tonumber(data.reaction or data.standingID)
                if stID then snap.byID[nfid] = stID end
            end
        end
        if not stID and nk and snap.byName[nk] then
            stID = snap.byName[nk]
        end
        if stID and VRA.REP_STANDING_LABELS[stID] then
            return stID, VRA.REP_STANDING_LABELS[stID], true
        end
        return nil, nil, true
    end

    -- Alt lookup from lightweight SavedVariables cache
    if type(WOWEngineDB) == "table" and type(WOWEngineDB.reputationsByChar) == "table" then
        local altRep = WOWEngineDB.reputationsByChar[targetCharName]
        if type(altRep) == "table" then
            local stID = (nfid and tonumber(altRep["id:" .. tostring(nfid)])) or (nk and tonumber(altRep[nk])) or nil
            if stID and VRA.REP_STANDING_LABELS[stID] then
                return stID, VRA.REP_STANDING_LABELS[stID], true
            end
            return nil, nil, true
        end
    end
    return nil, nil, false
end

-- ERR-080: Resolve active player/vendor faction side ("Horde" / "Alliance") & enforce strict faction-mirror parity
-- so Horde Merchant's Favor vendors (e.g. Aza'bek) NEVER inherit Alliance's "Azeroth Commerce Authority" (and vice versa).
local HORDE_MIRROR_FACTIONS = {
    ["azeroth commerce authority"] = "Durotar Supply and Logistics",
    ["the league of arathor"]      = "The Defilers",
    ["stormpike guard"]            = "Frostwolf Clan",
    ["silverwing sentinels"]       = "Warsong Outriders",
}
local ALLIANCE_MIRROR_FACTIONS = {
    ["durotar supply and logistics"] = "Azeroth Commerce Authority",
    ["the defilers"]                 = "The League of Arathor",
    ["frostwolf clan"]               = "Stormpike Guard",
    ["warsong outriders"]            = "Silverwing Sentinels",
}

local function ResolveEffectivePlayerSide(vendorData)
    if type(vendorData) == "table" then
        if vendorData.faction == "Horde" or vendorData.faction == "Alliance" then
            return vendorData.faction
        end
        if type(vendorData.subzone) == "string" then
            local lowSub = string.lower(vendorData.subzone)
            if lowSub == "durotar supply and logistics" then return "Horde" end
            if lowSub == "azeroth commerce authority" then return "Alliance" end
        end
    end
    if NS and type(NS.GetContextKeys) == "function" then
        local _, pFac = NS:GetContextKeys()
        if pFac == "Horde" or pFac == "Alliance" then return pFac end
    end
    if type(UnitFactionGroup) == "function" then
        local okF, pFac = pcall(UnitFactionGroup, "player")
        if okF and (pFac == "Horde" or pFac == "Alliance") then return pFac end
    end
    return nil
end

local function NormalizeFactionRepForSide(facName, side)
    if type(facName) ~= "string" or facName == "" then return facName end
    local low = NormalizeFactionKey(facName)
    if not low then return facName end
    if side == "Horde" and HORDE_MIRROR_FACTIONS[low] then
        return HORDE_MIRROR_FACTIONS[low]
    elseif side == "Alliance" and ALLIANCE_MIRROR_FACTIONS[low] then
        return ALLIANCE_MIRROR_FACTIONS[low]
    end
    return facName
end

-- Resolve structured reputation requirement (repFaction, reqStanding, reqRank, repFactionID) for any vendor recipe.
-- Strictly returns nil for non-rep recipes (e.g. Limited Supply, Caravan Vendor, Rare Spawn, Instance Vendor).
function VRA:ResolveRecipeReputationRequirement(rec, vendorData)
    if type(rec) ~= "table" then return nil, nil, nil, nil end

    local side = ResolveEffectivePlayerSide(vendorData)
    local vendorRepFac = (type(vendorData) == "table" and type(vendorData.repFaction) == "string" and vendorData.repFaction ~= "")
        and vendorData.repFaction or nil
    if not vendorRepFac and type(vendorData) == "table" and vendorData.isFavorHub == true then
        if side == "Horde" then
            vendorRepFac = "Durotar Supply and Logistics"
        elseif side == "Alliance" then
            vendorRepFac = "Azeroth Commerce Authority"
        end
    end

    local fac = (type(rec.repFaction) == "string" and rec.repFaction ~= "") and rec.repFaction or nil
    local fid = tonumber(rec.repFactionID) or (type(vendorData) == "table" and tonumber(vendorData.repFactionID)) or nil
    local stRaw = (type(rec.standing) == "string" and rec.standing ~= "") and rec.standing or nil

    -- Vendor-level explicit reputation faction (e.g. Horde/Alliance Favor Hubs) ALWAYS takes precedence over cross-faction fallbacks
    if vendorRepFac then
        if not fac then
            fac = vendorRepFac
        else
            local normFac = NormalizeFactionRepForSide(fac, side)
            if normFac ~= fac then
                fac = vendorRepFac
                fid = nil
            end
        end
    end

    if (not fac or not stRaw) and type(rec.repNote) == "string" and rec.repNote ~= "" then
        local pFac, pSt = ParseStrictRepNote(rec.repNote)
        if pFac and pSt then
            if not fac then fac = pFac end
            if not stRaw then stRaw = pSt end
        end
    end

    -- Fallback 1: Faction-scoped static VRA recipe catalog index (prefers active/vendor faction BEFORE Neutral/global)
    if not fac or not stRaw then
        local iid = tonumber(rec.itemID)
        local fk, sk = NormalizeRecipeKey(rec.name)
        local facIdIdx = side and VRA.RECIPE_META_BY_FACTION_ITEM_ID and VRA.RECIPE_META_BY_FACTION_ITEM_ID[side] or nil
        local facKeyIdx = side and VRA.RECIPE_META_BY_FACTION_KEY and VRA.RECIPE_META_BY_FACTION_KEY[side] or nil
        local meta = (iid and facIdIdx and facIdIdx[iid])
            or (fk and facKeyIdx and facKeyIdx[fk])
            or (sk and sk ~= "" and facKeyIdx and facKeyIdx[sk])
            or (iid and VRA.RECIPE_META_BY_ITEM_ID and VRA.RECIPE_META_BY_ITEM_ID[iid])
            or (fk and VRA.RECIPE_META_BY_KEY and VRA.RECIPE_META_BY_KEY[fk])
            or (sk and sk ~= "" and VRA.RECIPE_META_BY_KEY and VRA.RECIPE_META_BY_KEY[sk])
            or nil
        if type(meta) == "table" then
            if not fac and type(meta.repFaction) == "string" and meta.repFaction ~= "" then fac = meta.repFaction end
            if not fid and tonumber(meta.repFactionID) then fid = tonumber(meta.repFactionID) end
            if not stRaw and type(meta.standing) == "string" and meta.standing ~= "" then stRaw = meta.standing end
            if (not fac or not stRaw) and type(meta.repNote) == "string" and meta.repNote ~= "" then
                local pFac, pSt = ParseStrictRepNote(meta.repNote)
                if pFac and pSt then
                    if not fac then fac = pFac end
                    if not stRaw then stRaw = pSt end
                end
            end
        end
    end

    -- Fallback 2: Cross-reference ProfessionMatrices.REPUTATION_RECIPES by itemID / spellID / name
    if not fac or not stRaw then
        EnsurePMRepIndex()
        local iid = tonumber(rec.itemID)
        local sid = tonumber(rec.spellID)
        local fk, sk = NormalizeRecipeKey(rec.name)
        local pmMeta = (iid and VRA._pmRepByItemID[iid])
            or (sid and VRA._pmRepBySpellID[sid])
            or (fk and VRA._pmRepByKey[fk])
            or (sk and sk ~= "" and VRA._pmRepByKey[sk])
            or nil
        if type(pmMeta) == "table" then
            if not fac then fac = pmMeta.repFaction end
            if not fid then fid = pmMeta.repFactionID end
            if not stRaw then stRaw = pmMeta.standing end
        end
    end

    if not fac or not stRaw then return nil, nil, nil, nil end
    -- Final faction-safety guarantee: never leak opposite-faction mirror names onto Horde/Alliance alerts
    local finalFac = NormalizeFactionRepForSide(fac, side)
    if finalFac ~= fac then
        fac = finalFac
        fid = nil
    end

    local stLow = string.lower(tostring(stRaw))
    local reqRank = VRA.REP_STANDING_RANK[stLow]
    local reqCanon = VRA.REP_STANDING_CANON[stLow]
    if not reqRank or not reqCanon then return nil, nil, nil, nil end
    return fac, reqCanon, reqRank, fid
end

-- ERR-069 / ERR-080: Render crisp color-coded Reputation Badge with native Blizzard ReadyCheck check/X textures (zero Unicode tofu boxes!).
-- Green + Checkmark when standing is met; Red + X when not met.
function VRA:FormatRecipeReputationBadge(rec, vendorData, targetCharName)
    local reqFaction, reqStanding, reqRank, reqFactionID = VRA:ResolveRecipeReputationRequirement(rec, vendorData)
    if not reqFaction or not reqStanding or not reqRank then
        return ""
    end

    local curRank, curLabel, isEvaluated = VRA:GetPlayerFactionStanding(reqFaction, reqFactionID, targetCharName)
    if not isEvaluated then
        return string.format("|cffff9900[%s - %s]|r", tostring(reqFaction), tostring(reqStanding))
    end

    -- Neutral (rank 4) is met by default unless player is explicitly Hated/Hostile/Unfriendly (ranks 1..3)
    local isMet = false
    if curRank then
        isMet = (curRank >= reqRank)
    elseif reqRank <= 4 then
        isMet = true
        curLabel = "Neutral"
    end

    if isMet then
        return string.format("|cff33ff66[%s %s - %s (have %s)]|r",
            REP_ICON_READY, tostring(reqFaction), tostring(reqStanding), tostring(curLabel or reqStanding))
    else
        local haveStr = curLabel or "Not Met"
        return string.format("|cffff4444[%s %s - %s (have %s)]|r",
            REP_ICON_NOT_READY, tostring(reqFaction), tostring(reqStanding), tostring(haveStr))
    end
end

local liveRecipeItemTip = nil
local function GetLiveRecipeItemTooltip()
    if not liveRecipeItemTip then
        liveRecipeItemTip = CreateFrame("GameTooltip", "WOWEngineLiveRecipeKnownTip", nil, "GameTooltipTemplate")
        liveRecipeItemTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return liveRecipeItemTip
end

-- Per-revision caches for item tooltips & character recipe status (eliminates 400+ synchronous tooltip scans per matrix open)
VRA._liveItemTipCache = VRA._liveItemTipCache or {}
VRA._charStatusCache = VRA._charStatusCache or {}

function VRA:InvalidateRecipeStatusCache()
    VRA._liveItemTipCache = {}
    VRA._charStatusCache = {}
    if C and type(C.InvalidateRecipeLookupCaches) == "function" then
        C.InvalidateRecipeLookupCaches()
    end
end

-- Inspect Blizzard's live item tooltip for "Already known" on the active character (nil-safe, read-only, cached).
-- Returns: true (confirmed known), false (recipe tooltip loaded cleanly & NOT known), or nil (uncached / unavailable).
-- When allowUncached == true (single targeted/alerted vendor), queries tooltip even if item data wasn't pre-cached.
local function CheckLivePlayerItemRecipeKnown(itemID, allowUncached)
    local iid = tonumber(itemID)
    if not iid or iid <= 0 then return nil end
    local cached = VRA._liveItemTipCache[iid]
    if cached ~= nil and cached ~= "nil" then
        return cached
    end
    -- Avoid stalling the UI thread on uncached item IDs during bulk matrix renders
    if (not allowUncached) and C_Item and type(C_Item.IsItemDataCachedByID) == "function" then
        local okC, isCached = pcall(C_Item.IsItemDataCachedByID, iid)
        if okC and isCached == false then
            return nil
        end
    end

    local knownConst = ITEM_SPELL_KNOWN and string.lower(ITEM_SPELL_KNOWN) or "already known"
    local sawKnown = false
    local sawRecipeBody = false

    local function scanText(rawText)
        if not rawText or (C and C.IsSecret and C.IsSecret(rawText)) then return end
        local low = string.lower(tostring(rawText))
        if string.find(low, knownConst, 1, true) or string.find(low, "already known", 1, true) then
            sawKnown = true
        end
        if string.find(low, "requires ", 1, true) or string.find(low, "teaches you", 1, true) or string.find(low, "use:", 1, true) then
            sawRecipeBody = true
        end
    end

    if C_TooltipInfo and type(C_TooltipInfo.GetItemByID) == "function" then
        local ok, tipData = pcall(C_TooltipInfo.GetItemByID, iid)
        if ok and type(tipData) == "table" and type(tipData.lines) == "table" and #tipData.lines > 0 then
            for _, line in ipairs(tipData.lines) do
                if type(line) == "table" then
                    scanText(line.leftText)
                    scanText(line.rightText)
                end
            end
            if sawKnown then
                VRA._liveItemTipCache[iid] = true
                return true
            end
            if sawRecipeBody then
                VRA._liveItemTipCache[iid] = false
                return false
            end
        end
    end

    local tip = GetLiveRecipeItemTooltip()
    if tip and type(tip.SetItemByID) == "function" then
        tip:ClearLines()
        local okSet = pcall(tip.SetItemByID, tip, iid)
        if okSet then
            local nLines = (type(tip.NumLines) == "function") and tip:NumLines() or 0
            for i = 2, nLines do
                local left = _G["WOWEngineLiveRecipeKnownTipTextLeft" .. i]
                if left and left.GetText then scanText(left:GetText()) end
                local right = _G["WOWEngineLiveRecipeKnownTipTextRight" .. i]
                if right and right.GetText then scanText(right:GetText()) end
            end
            if sawKnown then
                VRA._liveItemTipCache[iid] = true
                return true
            end
            if sawRecipeBody then
                VRA._liveItemTipCache[iid] = false
                return false
            end
        end
    end
    return nil
end

-- Check live WoW APIs for the currently logged-in character.
-- Returns: true (confirmed learned), false (confirmed unlearned in matching open TradeSkill), or nil (unverified).
local function CheckLivePlayerSpellKnown(spellID, profName)
    local sid = tonumber(spellID)
    if not sid or sid <= 0 then return nil end

    if C_TradeSkillUI and type(C_TradeSkillUI.GetRecipeInfo) == "function" then
        local okR, info = pcall(C_TradeSkillUI.GetRecipeInfo, sid)
        if okR and type(info) == "table" then
            if info.learned == true then
                return true
            elseif info.learned == false then
                local ready = false
                if type(C_TradeSkillUI.IsTradeSkillReady) == "function" then
                    local okRd, rdy = pcall(C_TradeSkillUI.IsTradeSkillReady)
                    if okRd and rdy == true then ready = true end
                end
                if ready and C_TradeSkillUI.GetBaseProfessionInfo then
                    local okBP, bp = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
                    if okBP and type(bp) == "table" and type(bp.professionName) == "string" then
                        local openProf = KNOWN_PROFS_LOWER[string.lower(C.Trim(bp.professionName))] or bp.professionName
                        if (not profName) or string.lower(openProf) == string.lower(profName) then
                            return false
                        end
                    end
                end
            end
        end
    end
    if type(IsPlayerSpell) == "function" then
        local okP, known = pcall(IsPlayerSpell, sid)
        if okP and known == true then return true end
    end
    if type(IsSpellKnown) == "function" then
        local okS, known = pcall(IsSpellKnown, sid)
        if okS and known == true then return true end
    end
    if C_SpellBook and type(C_SpellBook.IsSpellKnown) == "function" then
        local okSB, known = pcall(C_SpellBook.IsSpellKnown, sid)
        if okSB and known == true then return true end
    end
    return nil
end

local function ClearCharUnknownMatch(unkTbl, fullKey, strippedKey, spellID, itemID)
    if type(unkTbl) ~= "table" then return end
    if fullKey then unkTbl[fullKey] = nil end
    if strippedKey and strippedKey ~= "" then unkTbl[strippedKey] = nil end
    for k, rec in pairs(unkTbl) do
        local kFull, kStrip = NormalizeRecipeKey(k)
        local match = false
        if strippedKey and strippedKey ~= "" and (kStrip == strippedKey or kFull == strippedKey) then
            match = true
        elseif type(rec) == "table" then
            if spellID and tonumber(rec.spellID) == spellID then match = true end
            if itemID and tonumber(rec.itemID) == itemID then match = true end
            if not match and strippedKey and strippedKey ~= "" and rec.name then
                local _, rStrip = NormalizeRecipeKey(rec.name)
                if rStrip == strippedKey then match = true end
            end
        end
        if match then
            unkTbl[k] = nil
        end
    end
end

local function CheckLearnedTableMatch(tbl, fullKey, strippedKey, spellID, itemID)
    if type(tbl) ~= "table" then return false end
    return (spellID and tbl["spell:" .. tostring(spellID)])
        or (itemID and tbl["item:" .. tostring(itemID)])
        or (fullKey and tbl[fullKey])
        or (strippedKey and strippedKey ~= "" and tbl[strippedKey])
        or false
end

local CAP_UNLOCK_BOOKS_BY_ITEM_ID = {
    [16083] = { prof = "Fishing",   cap = 225 }, -- Expert Fishing - The Bass and You
    [16084] = { prof = "First Aid", cap = 225 }, -- Expert First Aid - Under Wraps
    [16072] = { prof = "Cooking",   cap = 225 }, -- Expert Cookbook
}
local CAP_UNLOCK_BOOKS_BY_NAME = {
    ["expert fishing - the bass and you"] = { prof = "Fishing",   cap = 225 },
    ["expert first aid - under wraps"]    = { prof = "First Aid", cap = 225 },
    ["expert cookbook"]                   = { prof = "Cooking",   cap = 225 },
}

local function ResolveBookUnlockCap(recOrName, itemID, profName)
    local cap = (type(recOrName) == "table") and tonumber(recOrName.unlockCap) or nil
    local effProf = profName or ((type(recOrName) == "table") and recOrName.prof) or nil
    if (not cap) and itemID and CAP_UNLOCK_BOOKS_BY_ITEM_ID[itemID] then
        cap = CAP_UNLOCK_BOOKS_BY_ITEM_ID[itemID].cap
        effProf = effProf or CAP_UNLOCK_BOOKS_BY_ITEM_ID[itemID].prof
    end
    if not cap then
        local nm = (type(recOrName) == "table") and recOrName.name or recOrName
        if type(nm) == "string" and nm ~= "" then
            local low = string.lower(C and C.Trim and C.Trim(nm) or nm)
            if CAP_UNLOCK_BOOKS_BY_NAME[low] then
                cap = CAP_UNLOCK_BOOKS_BY_NAME[low].cap
                effProf = effProf or CAP_UNLOCK_BOOKS_BY_NAME[low].prof
            end
        end
    end
    return cap, effProf
end

-- Verified 3-state recipe status for a character:
--   "known"     = confirmed learned via verified spellID/itemID/name, live API/tooltip, Mastercraft, or Altoholic/DataStore
--   "unknown"   = confirmed unlearned via verified character scan / merchant or item tooltip / Mastercraft / DataStore / open TradeSkill
--   "unscanned" = no verified known-recipe data exists for this character yet (never blindly assumed unknown)
function VRA:GetCharRecipeStatus(charName, recOrName, spellIDOpt, itemIDOpt, profOpt)
    local recName = (type(recOrName) == "table") and recOrName.name or recOrName
    local spellID = tonumber(spellIDOpt or (type(recOrName) == "table" and recOrName.spellID))
    local itemID = tonumber(itemIDOpt or (type(recOrName) == "table" and recOrName.itemID))
    local profName = profOpt or (type(recOrName) == "table" and recOrName.prof) or nil
    local fullKey, strippedKey = NormalizeRecipeKey(recName)
    if not fullKey and not spellID and not itemID then return "unscanned" end

    local targetName = charName or (C.GetPlayerName and C.GetPlayerName()) or "Player"
    local effProf = NormalizeProfName(profName)
    if not effProf and itemID and VRA.RECIPE_META_BY_ITEM_ID and type(VRA.RECIPE_META_BY_ITEM_ID[itemID]) == "table" then
        effProf = NormalizeProfName(VRA.RECIPE_META_BY_ITEM_ID[itemID].prof)
    end
    if not effProf and fullKey and VRA.RECIPE_META_BY_KEY and type(VRA.RECIPE_META_BY_KEY[fullKey]) == "table" then
        effProf = NormalizeProfName(VRA.RECIPE_META_BY_KEY[fullKey].prof)
    end
    local statusKey = tostring(targetName) .. "::" .. tostring(spellID or "") .. "::" .. tostring(itemID or "")
        .. "::" .. tostring(fullKey or "") .. "::" .. tostring(effProf or "")
    if type(VRA._charStatusCache) == "table" and VRA._charStatusCache[statusKey] ~= nil then
        return VRA._charStatusCache[statusKey]
    end

    local function finishStatus(res)
        if type(VRA._charStatusCache) == "table" then
            VRA._charStatusCache[statusKey] = res
        end
        return res
    end

    -- ERR-105 Hard Invariant: If the character definitively does NOT have effProf trained (rank <= 0),
    -- NEVER return "known" even if learnedRecipesByChar, MastercraftDB, or DataStore_Crafts has stale dropped-prof data!
    if effProf then
        local hasProf, _, isAuth = VRA:CharHasProfession(targetName, effProf)
        if hasProf == false then
            return finishStatus(isAuth and "unknown" or "unscanned")
        end
    end

    local isSelf = C.IsCurrentPlayer and C.IsCurrentPlayer(targetName) or false

    -- 1. Persisted verified learned table (checked across primary canonical key & short/full name aliases)
    local tbl, primaryKey = GetCharLearnedTable(targetName)
    if CheckLearnedTableMatch(tbl, fullKey, strippedKey, spellID, itemID) then
        return finishStatus("known")
    end
    if isSelf and C.GetRawPlayerName and type(WOWEngineDB) == "table" and type(WOWEngineDB.learnedRecipesByChar) == "table" then
        local rawKey = C.CanonicalCharKey(C.GetRawPlayerName())
        if rawKey and rawKey ~= primaryKey and CheckLearnedTableMatch(WOWEngineDB.learnedRecipesByChar[rawKey], fullKey, strippedKey, spellID, itemID) then
            return finishStatus("known")
        end
    end
    if NS and type(NS.GetActiveRoster) == "function" and type(WOWEngineDB) == "table" and type(WOWEngineDB.learnedRecipesByChar) == "table" then
        local roster = NS:GetActiveRoster()
        local rEntry = type(roster) == "table" and roster[targetName] or nil
        if type(rEntry) == "table" and type(rEntry.shortName) == "string" and rEntry.shortName ~= "" then
            local sk = C.CanonicalCharKey(rEntry.shortName)
            if sk and sk ~= primaryKey and CheckLearnedTableMatch(WOWEngineDB.learnedRecipesByChar[sk], fullKey, strippedKey, spellID, itemID) then
                return finishStatus("known")
            end
        end
    end

    local function cacheConfirmedKnown()
        if spellID and spellID > 0 then tbl["spell:" .. tostring(spellID)] = true end
        if itemID and itemID > 0 then tbl["item:" .. tostring(itemID)] = true end
        if fullKey then tbl[fullKey] = true end
        if strippedKey and strippedKey ~= "" then tbl[strippedKey] = true end
        ClearCharUnknownMatch(GetCharUnknownTable(targetName), fullKey, strippedKey, spellID, itemID)
    end

    local hasVerifiedSource = false

    -- 2. Live current-player WoW API spell & profession cap unlock checks (fast O(1) calls)
    local unlockCap, capProfName = ResolveBookUnlockCap(recOrName, itemID, profName)
    if isSelf then
        if unlockCap and capProfName and C and type(C.GetPlayerProfessionCaps) == "function" then
            local okCaps, caps = pcall(C.GetPlayerProfessionCaps)
            if okCaps and type(caps) == "table" then
                local normP = NormalizeProfName(capProfName)
                local capEntry = caps[capProfName] or (normP and caps[normP]) or nil
                if not capEntry and normP then
                    for k, v in pairs(caps) do
                        if NormalizeProfName(k) == normP then
                            capEntry = v
                            break
                        end
                    end
                end
                if type(capEntry) == "table" then
                    local maxR = tonumber(capEntry.maxRank) or 0
                    local curR = tonumber(capEntry.rank) or 0
                    if maxR >= unlockCap or curR > (unlockCap - 75) then
                        cacheConfirmedKnown()
                        return finishStatus("known")
                    elseif maxR > 0 or curR > 0 then
                        hasVerifiedSource = true
                    end
                end
            end
        end
        if spellID then
            local liveKnown = CheckLivePlayerSpellKnown(spellID, profName)
            if liveKnown == true then
                cacheConfirmedKnown()
                return finishStatus("known")
            elseif liveKnown == false then
                hasVerifiedSource = true
            end
        end
    elseif unlockCap and capProfName and NS and type(NS.GetActiveRoster) == "function" then
        -- ERR-027: Also mark Expert skill-cap books (225) known for offline roster alts whose skill already exceeds 150
        local roster = NS:GetActiveRoster()
        local rEntry = type(roster) == "table" and roster[targetName] or nil
        if type(rEntry) == "table" then
            local normP = NormalizeProfName(capProfName)
            local altRank = 0
            for _, pTbl in ipairs({ rEntry.profs, rEntry.subProfs }) do
                if type(pTbl) == "table" then
                    for k, v in pairs(pTbl) do
                        if k == capProfName or (normP and NormalizeProfName(k) == normP) then
                            local rn = (type(v) == "table") and (tonumber(v.rank) or 0) or (tonumber(v) or 0)
                            local mr = (type(v) == "table") and (tonumber(v.maxRank) or 0) or 0
                            if mr >= unlockCap or rn > (unlockCap - 75) then
                                cacheConfirmedKnown()
                                return finishStatus("known")
                            end
                            if rn > altRank then altRank = rn end
                        end
                    end
                end
            end
            if altRank > 0 then hasVerifiedSource = true end
        end
    end

    -- 3. Optional Mastercraft bridge (O(1) pre-indexed hash lookup)
    if C and type(C.IsMastercraftRecipeKnown) == "function" then
        local okM, mcKnown, mcHasData = pcall(C.IsMastercraftRecipeKnown, targetName, spellID, itemID, recName)
        if okM then
            if mcKnown == true then
                cacheConfirmedKnown()
                return finishStatus("known")
            end
            if mcHasData == true then hasVerifiedSource = true end
        end
    end

    -- 4. Optional Altoholic / DataStore_Crafts bridge (O(1) pre-indexed hash lookup)
    if C and type(C.IsAltoholicRecipeKnown) == "function" then
        local okA, dsKnown, dsHasData = pcall(C.IsAltoholicRecipeKnown, targetName, recName, nil, spellID, profName)
        if okA then
            if dsKnown == true then
                cacheConfirmedKnown()
                return finishStatus("known")
            end
            if dsHasData == true then hasVerifiedSource = true end
        end
    end

    -- 4b. ERR-022: For the active character, ALWAYS check Blizzard's live cached item tooltip ("Already known")
    -- BEFORE trusting stale merchant-unknown tags or older TradeSkill scan snapshots!
    if isSelf and itemID then
        local tipKnown = CheckLivePlayerItemRecipeKnown(itemID, false)
        if tipKnown == true then
            cacheConfirmedKnown()
            return finishStatus("known")
        elseif tipKnown == false then
            hasVerifiedSource = true
        end
    end

    -- 5. Explicitly merchant-verified unknown tag for this character
    local unkTbl = GetCharUnknownTable(targetName)
    local unkRec = fullKey and unkTbl[fullKey] or nil
    if type(unkRec) == "table" and unkRec.verifiedMerchant == true then
        return finishStatus("unknown")
    end

    -- 6. Check whether this character has a verified TradeSkill/Craft scan snapshot for this profession
    local meta = GetCharScanMeta(targetName)
    if type(meta) == "table" and (tonumber(meta.scannedAt) or 0) > 0 then
        if (not profName) or (type(meta.profs) == "table" and (meta.profs[profName] or next(meta.profs) == nil)) then
            hasVerifiedSource = true
        end
    end

    if hasVerifiedSource then
        return finishStatus("unknown")
    end
    return finishStatus("unscanned")
end

local function IsRecipeLearnedForChar(charName, recOrName, spellIDOpt, itemIDOpt)
    return VRA:GetCharRecipeStatus(charName, recOrName, spellIDOpt, itemIDOpt) == "known"
end

local function IsRecipeLearned(recOrName, spellIDOpt, itemIDOpt)
    return IsRecipeLearnedForChar(C.GetPlayerName() or "Player", recOrName, spellIDOpt, itemIDOpt)
end

local function RecordLearnedRecipeName(recipeName, charNameOverride, spellID, itemID)
    local fullKey, strippedKey = NormalizeRecipeKey(recipeName)
    local sid = tonumber(spellID)
    local iid = tonumber(itemID)
    if not fullKey and not sid and not iid then return end
    local tbl = GetCharLearnedTable(charNameOverride)
    if fullKey then tbl[fullKey] = true end
    if strippedKey and strippedKey ~= "" then tbl[strippedKey] = true end
    if sid and sid > 0 then tbl["spell:" .. tostring(sid)] = true end
    if iid and iid > 0 then tbl["item:" .. tostring(iid)] = true end
    -- Clear all matching entries (by fullKey, strippedKey, spellID, or itemID) from unknown tag table once learned
    ClearCharUnknownMatch(GetCharUnknownTable(charNameOverride), fullKey, strippedKey, sid, iid)
    if type(VRA.InvalidateRecipeStatusCache) == "function" then
        VRA:InvalidateRecipeStatusCache()
    end
end

local function TagUnknownRecipeForChar(charNameOverride, rec, vendorInfo, verifiedMerchant)
    if type(rec) ~= "table" or not rec.name then return end
    local fullKey = NormalizeRecipeKey(rec.name)
    if not fullKey then return end
    local targetName = charNameOverride or C.GetPlayerName() or "Player"
    if IsRecipeLearnedForChar(targetName, rec) then
        return
    end
    local unkTbl = GetCharUnknownTable(targetName)
    local prev = type(unkTbl[fullKey]) == "table" and unkTbl[fullKey] or nil
    unkTbl[fullKey] = {
        name = tostring(rec.name),
        itemID = tonumber(rec.itemID) or (prev and tonumber(prev.itemID)) or nil,
        spellID = tonumber(rec.spellID) or (prev and tonumber(prev.spellID)) or nil,
        prof = rec.prof or (prev and prev.prof) or nil,
        reqSkill = tonumber(rec.reqSkill) or (prev and tonumber(prev.reqSkill)) or nil,
        zone = (type(vendorInfo) == "table" and vendorInfo.zone) or (prev and prev.zone) or "Unknown Zone",
        subzone = (type(vendorInfo) == "table" and type(vendorInfo.subzone) == "string" and vendorInfo.subzone ~= "" and vendorInfo.subzone) or (prev and prev.subzone) or nil,
        vendorName = (type(vendorInfo) == "table" and vendorInfo.name) or (prev and prev.vendorName) or "Vendor",
        npcID = (type(vendorInfo) == "table" and tonumber(vendorInfo.npcID)) or (prev and tonumber(prev.npcID)) or nil,
        x = (type(vendorInfo) == "table" and tonumber(vendorInfo.x)) or (prev and tonumber(prev.x)) or nil,
        y = (type(vendorInfo) == "table" and tonumber(vendorInfo.y)) or (prev and tonumber(prev.y)) or nil,
        verifiedMerchant = (verifiedMerchant == true) or (prev and prev.verifiedMerchant == true) or false,
        taggedAt = (type(time) == "function") and time() or 0,
    }
end

local function RecordVendorSighting(vendorInfo, recipesList, sourceTag)
    if type(vendorInfo) ~= "table" then return end
    local db = GetVendorSightingsDB()
    local npcKey = vendorInfo.npcID and tostring(vendorInfo.npcID)
        or (string.lower(tostring(vendorInfo.name or "vendor")) .. "::" .. string.lower(tostring(vendorInfo.zone or "zone")))
    local entry = type(db[npcKey]) == "table" and db[npcKey] or { recipes = {} }
    entry.npcID = tonumber(vendorInfo.npcID) or entry.npcID
    entry.name = vendorInfo.name or entry.name or "Vendor"
    entry.zone = vendorInfo.zone or entry.zone or "Unknown Zone"
    local preserveDynamicCoords = (entry.dynamicSpawn == true and vendorInfo.dynamicSpawn ~= true
        and (sourceTag == "minimap_range" or sourceTag == "proximity"))
    if not preserveDynamicCoords and type(vendorInfo.subzone) == "string" and vendorInfo.subzone ~= "" then
        entry.subzone = vendorInfo.subzone
    end
    if vendorInfo.dynamicSpawn == true then
        entry.dynamicSpawn = true
    end
    if type(vendorInfo.lastPosSource) == "string" and vendorInfo.lastPosSource ~= "" then
        entry.lastPosSource = vendorInfo.lastPosSource
    end
    entry.faction = vendorInfo.faction or entry.faction or "Neutral"
    if not preserveDynamicCoords then
        entry.mapID = vendorInfo.mapID or entry.mapID
        entry.x = tonumber(vendorInfo.x) or entry.x
        entry.y = tonumber(vendorInfo.y) or entry.y
    end
    entry.lastSeen = (type(time) == "function") and time() or 0
    local wasLiveMerchant = (entry.source == "merchant")
    if wasLiveMerchant and sourceTag ~= "merchant" then
        entry.source = "merchant"
    else
        entry.source = sourceTag or entry.source or "proximity"
    end

    if sourceTag == "merchant" then
        -- Replace recipes cleanly with live merchant inventory so stale prior-catalog recipes never stick permanently
        entry.recipes = {}
        -- ERR-024: Remove any legacy name::zone fallback sighting for this vendor once numeric npcID is known
        local lowVName = type(entry.name) == "string" and string.lower(C and C.Trim and C.Trim(entry.name) or entry.name) or ""
        if vendorInfo.npcID and lowVName ~= "" then
            for sKey, sVal in pairs(db) do
                if sKey ~= npcKey and type(sVal) == "table" and tonumber(sKey) == nil then
                    local sLow = type(sVal.name) == "string" and string.lower(C and C.Trim and C.Trim(sVal.name) or sVal.name) or ""
                    if sLow == lowVName then
                        db[sKey] = nil
                    end
                end
            end
        end
    else
        entry.recipes = type(entry.recipes) == "table" and entry.recipes or {}
    end

    -- Never overwrite a live-verified merchant's recipe list with passive proximity/catalog sightings
    if (sourceTag == "merchant" or not wasLiveMerchant) and type(recipesList) == "table" then
        for _, rec in ipairs(recipesList) do
            if type(rec) == "table" and rec.name then
                local rKey = NormalizeRecipeKey(rec.name)
                if rKey then
                    local existing = entry.recipes[rKey]
                    entry.recipes[rKey] = {
                        name = tostring(rec.name),
                        itemID = tonumber(rec.itemID) or (type(existing) == "table" and tonumber(existing.itemID)) or nil,
                        spellID = tonumber(rec.spellID) or (type(existing) == "table" and tonumber(existing.spellID)) or nil,
                        prof = rec.prof or (type(existing) == "table" and existing.prof) or nil,
                        reqSkill = tonumber(rec.reqSkill) or (type(existing) == "table" and tonumber(existing.reqSkill)) or nil,
                        bop = (rec.bop == true) or (type(existing) == "table" and existing.bop == true) or nil,
                        repFaction = rec.repFaction or (type(existing) == "table" and existing.repFaction) or nil,
                        repFactionID = tonumber(rec.repFactionID) or (type(existing) == "table" and tonumber(existing.repFactionID)) or nil,
                        standing = rec.standing or (type(existing) == "table" and existing.standing) or nil,
                        repNote = rec.repNote or (type(existing) == "table" and existing.repNote) or nil,
                        currency = rec.currency or (type(existing) == "table" and existing.currency) or nil,
                    }
                end
            end
        end
    end
    db[npcKey] = entry
end

-- Bridge for MapPins minimap-range analysis: persist passive sighting & tag verified unlearned recipes (nil-safe)
function VRA:RecordPassiveRangeVendor(vendorInfo, recipesList, sourceTag)
    if type(vendorInfo) ~= "table" or type(recipesList) ~= "table" then return end
    RecordVendorSighting(vendorInfo, recipesList, sourceTag or "minimap_range")
    local playerName = (C and type(C.GetPlayerName) == "function" and C.GetPlayerName()) or "Player"
    local playerProfs = GetPlayerAllProfessions()
    for _, rec in ipairs(recipesList) do
        if type(rec) == "table" and rec.name then
            local hasProf = (not rec.prof) or (playerProfs[rec.prof] ~= nil)
            if hasProf then
                local status = VRA:GetCharRecipeStatus(playerName, rec)
                if status == "unknown" then
                    local locLabel = nil
                    if tonumber(rec.itemID) and tonumber(rec.itemID) > 0 and C and type(C.GetOwnedItemLocation) == "function" then
                        local _, _, loc = C.GetOwnedItemLocation(playerName, tonumber(rec.itemID), nil)
                        locLabel = loc
                    end
                    if not locLabel then
                        TagUnknownRecipeForChar(playerName, rec, vendorInfo, false)
                    end
                end
            end
        end
    end
    if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
        pcall(function() VRA:RefreshRecipeMatrix() end)
    end
end

-- FU-125: Dynamic Multi-Spawn Vendor Coordinate Resolution & Live Vignette / Unit Position Recorder
local function ZonesMatchForDynamicSpawn(zoneA, zoneB)
    if type(zoneA) ~= "string" or type(zoneB) ~= "string" then return false end
    local a = string.lower((C and C.Trim and C.Trim(zoneA)) or string.gsub(zoneA, "^%s*(.-)%s*$", "%1"))
    local b = string.lower((C and C.Trim and C.Trim(zoneB)) or string.gsub(zoneB, "^%s*(.-)%s*$", "%1"))
    if a == "" or b == "" then return false end
    if a == b then return true end
    if (a == "hyjal" or a == "mount hyjal") and (b == "hyjal" or b == "mount hyjal") then return true end
    return false
end

function VRA:GetEffectiveVendorCoords(npcID, vData)
    local nid = tonumber(npcID) or (type(vData) == "table" and tonumber(vData.npcID)) or nil
    local cat = (nid and type(VRA.VENDOR_RECIPES) == "table" and VRA.VENDOR_RECIPES[nid]) or nil
    if not cat and type(vData) == "table" and type(vData.name) == "string" and vData.name ~= "" and type(VRA.VENDOR_BY_NAME) == "table" then
        local byN = VRA.VENDOR_BY_NAME[string.lower(vData.name)]
        if type(byN) == "table" and type(byN.data) == "table" then
            cat = byN.data
            nid = nid or tonumber(byN.npcID)
        end
    end
    local base = type(vData) == "table" and vData or cat
    local defX = tonumber(cat and cat.x) or tonumber(base and base.x)
    local defY = tonumber(cat and cat.y) or tonumber(base and base.y)
    local defSub = (cat and type(cat.subzone) == "string" and cat.subzone ~= "" and cat.subzone)
        or (base and type(base.subzone) == "string" and base.subzone ~= "" and base.subzone)
        or nil
    local defMapID = tonumber(cat and cat.mapID) or tonumber(base and base.mapID)
    local catZone = (cat and cat.zone) or (base and base.zone) or nil
    local isMulti = (cat and cat.multiSpawn == true) or (base and base.multiSpawn == true) or false

    local db = GetVendorSightingsDB()
    local sData = (nid and type(db[tostring(nid)]) == "table") and db[tostring(nid)] or nil
    if not sData and type(base) == "table" and type(base.name) == "string" and base.name ~= "" then
        local wantLow = string.lower(base.name)
        for _, cand in pairs(db) do
            if type(cand) == "table" and type(cand.name) == "string" and string.lower(cand.name) == wantLow then
                if not catZone or not cand.zone or cand.zone == "" or ZonesMatchForDynamicSpawn(catZone, cand.zone) then
                    sData = cand
                    break
                end
            end
        end
    end

    if type(sData) == "table" and not (sData.source == "minimap_range" and sData.dynamicSpawn ~= true) then
        local sx, sy = tonumber(sData.x), tonumber(sData.y)
        local zoneOk = (not catZone) or (not sData.zone) or sData.zone == "" or ZonesMatchForDynamicSpawn(catZone, sData.zone)
        if sx and sy and sx > 0 and sy > 0 and zoneOk then
            local moved = (not defX or not defY) or (math.abs(sx - defX) >= 0.15 or math.abs(sy - defY) >= 0.15)
            if sData.dynamicSpawn == true or moved then
                local effSub = (type(sData.subzone) == "string" and sData.subzone ~= "" and (not catZone or string.lower(sData.subzone) ~= string.lower(catZone)))
                    and sData.subzone or defSub
                local effMapID = tonumber(sData.mapID) or defMapID
                return sx, sy, effSub, effMapID, true, sData
            end
        end
    end

    return defX, defY, defSub, defMapID, false, nil
end

function VRA:UpdateDynamicVendorPosition(npcID, liveMapID, liveX, liveY, liveZone, liveSubzone, sourceTag, vendorNameOpt)
    if VRA._updatingDynamicPos then return false end
    local nid = tonumber(npcID)
    local catVendor = (nid and type(VRA.VENDOR_RECIPES) == "table" and VRA.VENDOR_RECIPES[nid]) or nil
    if not catVendor and type(vendorNameOpt) == "string" and vendorNameOpt ~= "" and type(VRA.VENDOR_BY_NAME) == "table" then
        local byN = VRA.VENDOR_BY_NAME[string.lower(vendorNameOpt)]
        if type(byN) == "table" and type(byN.data) == "table" then
            catVendor = byN.data
            nid = nid or tonumber(byN.npcID)
        end
    end
    if not catVendor or not nid then return false end

    local rx, ry = tonumber(liveX), tonumber(liveY)
    if not rx or not ry or rx <= 0 or ry <= 0 or rx > 100 or ry > 100 then return false end
    rx = math.floor(rx * 10 + 0.5) / 10
    ry = math.floor(ry * 10 + 0.5) / 10

    if type(liveZone) == "string" and liveZone ~= "" and type(catVendor.zone) == "string" and catVendor.zone ~= "" then
        if not ZonesMatchForDynamicSpawn(catVendor.zone, liveZone) then
            return false
        end
    end

    local isMulti = (catVendor.multiSpawn == true)
    local defX, defY = tonumber(catVendor.x), tonumber(catVendor.y)
    local shiftedFromDefault = (not defX or not defY) or (math.abs(rx - defX) > 1.5 or math.abs(ry - defY) > 1.5)

    local db = GetVendorSightingsDB()
    local sKey = tostring(nid)
    local entry = type(db[sKey]) == "table" and db[sKey] or { recipes = {} }
    local prevX, prevY = tonumber(entry.x), tonumber(entry.y)
    local prevSub = entry.subzone
    local prevMap = tonumber(entry.mapID)

    local cleanSub = nil
    if type(liveSubzone) == "string" and liveSubzone ~= "" and string.lower(liveSubzone) ~= string.lower(tostring(catVendor.zone or "")) then
        cleanSub = liveSubzone
    end

    if not isMulti and not shiftedFromDefault and entry.dynamicSpawn ~= true then
        return false
    end

    VRA._updatingDynamicPos = true
    entry.npcID = nid
    entry.name = catVendor.name
    entry.zone = catVendor.zone
    entry.faction = catVendor.faction or entry.faction or "Neutral"
    if tonumber(liveMapID) and tonumber(liveMapID) > 0 then
        entry.mapID = tonumber(liveMapID)
    end
    entry.x = rx
    entry.y = ry
    if cleanSub then
        entry.subzone = cleanSub
    elseif not entry.subzone or (shiftedFromDefault and entry.subzone == catVendor.subzone and sourceTag == "vignette") then
        entry.subzone = cleanSub or entry.subzone
    end
    entry.dynamicSpawn = true
    entry.lastSeen = (type(time) == "function") and time() or 0
    entry.lastPosSource = tostring(sourceTag or "live")
    if entry.source ~= "merchant" then
        entry.source = tostring(sourceTag or entry.source or "proximity")
    end
    if type(entry.recipes) ~= "table" or next(entry.recipes) == nil then
        entry.recipes = {}
        if type(catVendor.recipes) == "table" then
            for _, rec in ipairs(catVendor.recipes) do
                if type(rec) == "table" and rec.name then
                    local rKey = NormalizeRecipeKey(rec.name)
                    if rKey then
                        entry.recipes[rKey] = {
                            name = tostring(rec.name),
                            itemID = tonumber(rec.itemID),
                            spellID = tonumber(rec.spellID),
                            prof = rec.prof,
                            reqSkill = tonumber(rec.reqSkill),
                            bop = (rec.bop == true) or nil,
                            repFaction = rec.repFaction,
                            repFactionID = tonumber(rec.repFactionID),
                            standing = rec.standing,
                            repNote = rec.repNote,
                            currency = rec.currency,
                        }
                    end
                end
            end
        end
    end
    db[sKey] = entry

    local posChanged = (not prevX or not prevY)
        or (math.abs(prevX - rx) >= 0.05 or math.abs(prevY - ry) >= 0.05)
        or (cleanSub and cleanSub ~= prevSub)
        or (entry.mapID and entry.mapID ~= prevMap)

    if type(VRA.currentVendor) == "table" and tonumber(VRA.currentVendor.npcID) == nid then
        VRA.currentVendor.x = rx
        VRA.currentVendor.y = ry
        VRA.currentVendor.mapID = entry.mapID or VRA.currentVendor.mapID
        VRA.currentVendor.subzone = entry.subzone or VRA.currentVendor.subzone
        VRA.currentVendor.dynamicSpawn = true
    end

    if posChanged then
        VRA:InvalidateZoneDataCache()
        if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
            pcall(function() VRA:RefreshRecipeMatrix() end)
        end
        if NS and NS.ProfessionMatrices then
            if NS.ProfessionMatrices.masterFrame and NS.ProfessionMatrices.masterFrame:IsShown() then
                pcall(function() NS.ProfessionMatrices:RefreshMasterMatrix() end)
            end
            if NS.ProfessionMatrices.bookFrame and NS.ProfessionMatrices.bookFrame:IsShown() and type(NS.ProfessionMatrices.RefreshBookMatrix) == "function" then
                pcall(function() NS.ProfessionMatrices:RefreshBookMatrix() end)
            end
            if NS.ProfessionMatrices.boeResaleFrame and NS.ProfessionMatrices.boeResaleFrame:IsShown() then
                pcall(function() NS.ProfessionMatrices:RefreshBoEResaleMatrix() end)
            end
        end
    end

    if NS and NS.MapPins and type(NS.MapPins.OnDynamicVendorPositionUpdated) == "function" then
        pcall(NS.MapPins.OnDynamicVendorPositionUpdated, NS.MapPins,
            nid, catVendor.name, catVendor.zone, entry.subzone, entry.mapID, rx, ry, sourceTag)
    end

    VRA._updatingDynamicPos = false
    return true
end

-- Build lowercase vendor-name & faction-scoped catalog recipe-ID lookup indexes (strictly preserving bop = true flags across shared itemIDs)
VRA.VENDOR_BY_NAME = {}
VRA.RECIPE_META_BY_ITEM_ID = {}
VRA.RECIPE_META_BY_KEY = {}
VRA.RECIPE_META_BY_FACTION_ITEM_ID = { Horde = {}, Alliance = {}, Neutral = {} }
VRA.RECIPE_META_BY_FACTION_KEY = { Horde = {}, Alliance = {}, Neutral = {} }
for npcID, vData in pairs(VRA.VENDOR_RECIPES) do
    if type(vData) == "table" then
        local vFacBucket = (vData.faction == "Horde" or vData.faction == "Alliance") and vData.faction or "Neutral"
        local facIdIdx = VRA.RECIPE_META_BY_FACTION_ITEM_ID[vFacBucket]
        local facKeyIdx = VRA.RECIPE_META_BY_FACTION_KEY[vFacBucket]
        if type(vData.name) == "string" and vData.name ~= "" then
            local lowVName = string.lower(vData.name)
            local entryRef = { npcID = tonumber(vData.npcID) or tonumber(npcID), data = vData }
            VRA.VENDOR_BY_NAME[lowVName] = entryRef
            if lowVName == "tari'qa" then
                VRA.VENDOR_BY_NAME["tat'qa"] = entryRef
            end
        end
        if type(vData.recipes) == "table" then
            for _, rec in ipairs(vData.recipes) do
                if type(rec) == "table" then
                    local numID = tonumber(rec.itemID)
                    if numID then
                        local prevFacId = facIdIdx[numID]
                        if not prevFacId or (rec.bop == true and prevFacId.bop ~= true) then
                            facIdIdx[numID] = rec
                        end
                        local prevIdMeta = VRA.RECIPE_META_BY_ITEM_ID[numID]
                        if not prevIdMeta or (rec.bop == true and prevIdMeta.bop ~= true) then
                            VRA.RECIPE_META_BY_ITEM_ID[numID] = rec
                        end
                    end
                    local fullKey, strippedKey = NormalizeRecipeKey(rec.name)
                    if fullKey then
                        local prevFacKey = facKeyIdx[fullKey]
                        if not prevFacKey or (rec.bop == true and prevFacKey.bop ~= true) then
                            facKeyIdx[fullKey] = rec
                        end
                        local prevKeyMeta = VRA.RECIPE_META_BY_KEY[fullKey]
                        if not prevKeyMeta or (rec.bop == true and prevKeyMeta.bop ~= true) then
                            VRA.RECIPE_META_BY_KEY[fullKey] = rec
                        end
                    end
                    if strippedKey and strippedKey ~= "" and strippedKey ~= fullKey then
                        local prevFacStrip = facKeyIdx[strippedKey]
                        if not prevFacStrip or (rec.bop == true and prevFacStrip.bop ~= true) then
                            facKeyIdx[strippedKey] = rec
                        end
                        local prevStripMeta = VRA.RECIPE_META_BY_KEY[strippedKey]
                        if not prevStripMeta or (rec.bop == true and prevStripMeta.bop ~= true) then
                            VRA.RECIPE_META_BY_KEY[strippedKey] = rec
                        end
                    end
                end
            end
        end
    end
end

-- Scan currently open TradeSkill / Craft window to persist verified learned recipe IDs & scan metadata per character
function VRA:ScanOpenTradeSkill()
    local scannedAny = 0
    local detectedProf = nil

    -- 1. Modern C_TradeSkillUI (Retail / Mainline 12.x / WoW Forever)
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo then
        if C_TradeSkillUI.GetBaseProfessionInfo then
            local okBP, bp = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
            if okBP and type(bp) == "table" and type(bp.professionName) == "string" then
                detectedProf = KNOWN_PROFS_LOWER[string.lower(C.Trim(bp.professionName))] or bp.professionName
            end
        end
        local okIds, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
        if okIds and type(ids) == "table" and #ids > 0 then
            for _, rid in ipairs(ids) do
                local okInfo, info = pcall(C_TradeSkillUI.GetRecipeInfo, rid)
                if okInfo and type(info) == "table" and info.learned and info.name then
                    RecordLearnedRecipeName(info.name, nil, tonumber(info.recipeID) or tonumber(rid), nil)
                    scannedAny = scannedAny + 1
                end
            end
        end
    end

    -- 2. Classic TradeSkill API
    if GetNumTradeSkills and GetTradeSkillInfo then
        if GetTradeSkillLine then
            local okL, lineName = pcall(GetTradeSkillLine)
            if okL and type(lineName) == "string" and lineName ~= "" then
                detectedProf = detectedProf or KNOWN_PROFS_LOWER[string.lower(C.Trim(lineName))] or lineName
            end
        end
        local okN, num = pcall(GetNumTradeSkills)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okI, skillName, skillType = pcall(GetTradeSkillInfo, i)
                if okI and skillName and skillType ~= "header" and skillType ~= "subheader" then
                    local spellID = nil
                    if GetTradeSkillRecipeLink then
                        local okRL, rLink = pcall(GetTradeSkillRecipeLink, i)
                        if okRL and type(rLink) == "string" then
                            spellID = tonumber(string.match(rLink, "enchant:(%d+)") or string.match(rLink, "spell:(%d+)"))
                        end
                    end
                    RecordLearnedRecipeName(skillName, nil, spellID, nil)
                    scannedAny = scannedAny + 1
                end
            end
        end
    end

    -- 3. Classic Craft API (Enchanting, etc.)
    if GetNumCrafts and GetCraftInfo then
        if GetCraftDisplaySkillLine then
            local okL, lineName = pcall(GetCraftDisplaySkillLine)
            if okL and type(lineName) == "string" and lineName ~= "" then
                detectedProf = detectedProf or KNOWN_PROFS_LOWER[string.lower(C.Trim(lineName))] or lineName
            end
        end
        local okN, num = pcall(GetNumCrafts)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okI, craftName, _, craftType = pcall(GetCraftInfo, i)
                if okI and craftName and craftType ~= "header" then
                    RecordLearnedRecipeName(craftName, nil, nil, nil)
                    scannedAny = scannedAny + 1
                end
            end
        end
    end

    if scannedAny > 0 then
        local meta = GetCharScanMeta()
        meta.scannedAt = (type(time) == "function") and time() or 1
        meta.count = math.max(tonumber(meta.count) or 0, scannedAny)
        meta.profs = type(meta.profs) == "table" and meta.profs or {}
        if detectedProf and detectedProf ~= "" then
            meta.profs[detectedProf] = true
        end
    end
end

local function ExtractNPCID(unit)
    if not unit or not UnitExists or not UnitExists(unit) then return nil end
    if UnitIsPlayer and UnitIsPlayer(unit) then return nil end
    if UnitIsDead and UnitIsDead(unit) then return nil end
    if not UnitGUID then return nil end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or not guid or C.IsSecret(guid) or type(guid) ~= "string" then
        return nil
    end
    local npcID = string.match(guid, "Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")
        or string.match(guid, "Vehicle%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    return tonumber(npcID)
end

local scanTip = nil
local function GetVendorScanTooltip()
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "WOWEngineVendorRecipeScanTip", nil, "GameTooltipTemplate")
        scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return scanTip
end

-- Inspect merchant slot tooltip for "Already known", "Requires <Profession> (<Skill>)", BoP, and reputation gate (stopping before "Use:")
local function InspectMerchantSlotTooltip(slotIdx)
    local alreadyKnown = false
    local reqProf = nil
    local reqSkill = nil
    local isBoP = false
    local standing = nil
    local repFaction = nil
    local sawUseLine = false
    local knownConst = ITEM_SPELL_KNOWN and string.lower(ITEM_SPELL_KNOWN) or "already known"
    local bopConst = ITEM_BIND_ON_PICKUP and string.lower(ITEM_BIND_ON_PICKUP) or "binds when picked up"
    local standingWords = {
        neutral  = "Neutral",
        friendly = "Friendly",
        honored  = "Honored",
        revered  = "Revered",
        exalted  = "Exalted",
    }

    local function checkLine(rawText)
        if not rawText or C.IsSecret(rawText) then return end
        local rawStr = tostring(rawText)
        local low = string.lower(rawStr)
        if string.match(low, "^%s*use:") then
            sawUseLine = true
        end
        if not sawUseLine and (string.find(low, bopConst, 1, true) or string.find(low, "binds when picked up", 1, true)) then
            isBoP = true
        end
        if string.find(low, knownConst, 1, true) or string.find(low, "already known", 1, true) then
            alreadyKnown = true
        end
        if not reqProf and string.find(low, "requires ", 1, true) then
            for pLow, pCanon in pairs(KNOWN_PROFS_LOWER) do
                local sPos = string.find(low, "requires " .. pLow, 1, true)
                if sPos then
                    reqProf = pCanon
                    local afterProf = string.sub(low, sPos + #("requires " .. pLow))
                    local parsedNum = tonumber(string.match(afterProf, "%((%d+)%)") or string.match(afterProf, "%s+(%d+)"))
                    if parsedNum then reqSkill = parsedNum end
                    break
                end
            end
        end
        if not standing and not sawUseLine and string.find(low, "requires ", 1, true) then
            local capFac, capSt = string.match(rawStr, "[Rr]equires%s+(.-)%s*%-%s*([%a]+)%s*$")
            if capFac and capFac ~= "" and capSt then
                local stCanon = standingWords[string.lower(capSt)]
                if stCanon then
                    repFaction = capFac
                    standing = stCanon
                end
            end
            if not standing then
                for swLow, swCanon in pairs(standingWords) do
                    if string.find(low, "- " .. swLow, 1, true) or string.find(low, " " .. swLow .. "%s*$") then
                        standing = swCanon
                        break
                    end
                end
            end
        end
    end

    if C_TooltipInfo and C_TooltipInfo.GetMerchantItem then
        local ok, tipData = pcall(C_TooltipInfo.GetMerchantItem, slotIdx)
        if ok and type(tipData) == "table" and type(tipData.lines) == "table" then
            for _, line in ipairs(tipData.lines) do
                checkLine(line.leftText)
                checkLine(line.rightText)
            end
            return alreadyKnown, reqProf, reqSkill, isBoP, standing, repFaction
        end
    end

    local tip = GetVendorScanTooltip()
    tip:ClearLines()
    local okSet = pcall(tip.SetMerchantItem, tip, slotIdx)
    if okSet then
        for i = 2, tip:NumLines() do
            local left = _G["WOWEngineVendorRecipeScanTipTextLeft" .. i]
            if left then checkLine(left:GetText()) end
            local right = _G["WOWEngineVendorRecipeScanTipTextRight" .. i]
            if right then checkLine(right:GetText()) end
        end
    end
    return alreadyKnown, reqProf, reqSkill, isBoP, standing, repFaction
end

-- Read non-gold alternate currency cost (e.g. "45 Merchant's Favor") for a merchant slot (100% read-only, nil-safe)
local function InspectMerchantSlotCurrency(slotIdx)
    if type(GetMerchantItemCostInfo) ~= "function" or type(GetMerchantItemCostItem) ~= "function" then
        return nil
    end
    local okC, itemCount = pcall(GetMerchantItemCostInfo, slotIdx)
    if not okC or type(itemCount) ~= "number" or itemCount <= 0 then
        return nil
    end
    local parts = {}
    for cIdx = 1, itemCount do
        local okI, _, val, link, curName = pcall(GetMerchantItemCostItem, slotIdx, cIdx)
        if okI and type(val) == "number" and val > 0 then
            local label = (type(curName) == "string" and curName ~= "" and not C.IsSecret(curName)) and curName
                or (link and C.ExtractItemName and C.ExtractItemName(link))
                or "Currency"
            table.insert(parts, string.format("%d %s", val, tostring(label)))
        end
    end
    return (#parts > 0) and table.concat(parts, " + ") or nil
end

local function PlaySubtleAlertSound()
    if not PlaySound then return end
    local soundID = (SOUNDKIT and (SOUNDKIT.TELL_MESSAGE or SOUNDKIT.MAP_PING or SOUNDKIT.IG_QUEST_LIST_COMPLETE or SOUNDKIT.READY_CHECK)) or 3081
    pcall(PlaySound, soundID, "Master")
end

local function GetCurrentZoneAndCoords()
    local zoneName = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Current Zone"
    local mapID, px, py = nil, nil, nil
    if C_Map and C_Map.GetBestMapForUnit then
        local okM, mid = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and mid then
            mapID = mid
            if C_Map.GetMapInfo then
                local okI, info = pcall(C_Map.GetMapInfo, mid)
                if okI and type(info) == "table" and info.name then
                    zoneName = info.name
                end
            end
            if C_Map.GetPlayerMapPosition then
                local okP, pos = pcall(C_Map.GetPlayerMapPosition, mid, "player")
                if okP and pos and pos.GetXY then
                    local x, y = pos:GetXY()
                    if x and y then px, py = x * 100, y * 100 end
                end
            end
        end
    end
    return mapID, px, py, zoneName
end

-- Forward declarations for local helpers shared across Alert Frame, Mute Re-Enable Prompt, and Vendor Matrix
local GetVendorAlertKey, IsVendorAlertMuted, RenderTopActiveAlert
local NormalizeEntryRecipesList, FitMatrixButtonText, GetMatrixCharactersList

-- RareScanner-style Blizzard blue-and-gold alert frame (visual guidance only; zero automated purchasing)
function VRA:EnsureAlertFrame()
    if VRA.frame then return VRA.frame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineVendorRecipeAlertFrame", UIParent, template)
    f:SetSize(512, 222)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 145)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    ApplyAlertBackdrop(f)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEngineVendorRecipeAlertFrame")
    end

    -- Top Banner Bar
    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(32)
    if headerBg.SetColorTexture then
        headerBg:SetColorTexture(0.06, 0.17, 0.36, 0.96)
    else
        headerBg:SetTexture("Interface\\Buttons\\WHITE8x8")
        headerBg:SetVertexColor(0.06, 0.17, 0.36, 0.96)
    end

    -- Recipe Scroll Icon Marker
    local icon = f:CreateTexture(nil, "OVERLAY")
    icon:SetSize(22, 22)
    icon:SetPoint("TOPLEFT", 10, -9)
    icon:SetTexture("Interface\\Icons\\INV_Scroll_03")
    f.icon = icon

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 6, 4)
    title:SetPoint("RIGHT", f, "RIGHT", -32, 0)
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -1)
    sub:SetPoint("RIGHT", f, "RIGHT", -32, 0)
    sub:SetJustifyH("LEFT")
    if sub.SetWordWrap then sub:SetWordWrap(false) end
    f.sub = sub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function()
        VRA:DismissCurrentAlert()
    end)

    -- Left Column: 3D PlayerModel Portrait Container (x=10..106, y_from_top=42..210)
    local modelBox = CreateFrame("Frame", nil, f, template)
    modelBox:SetSize(96, 168)
    modelBox:SetPoint("TOPLEFT", 10, -42)

    -- Right Column Top: Strictly Clipped Scroll Container (x=116..502, y_from_bottom=44..180 -> 10px clear above buttons!)
    local listBox = CreateFrame("Frame", nil, f, template)
    listBox:SetPoint("TOPLEFT", f, "TOPLEFT", 116, -42)
    listBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 44)
    if listBox.SetClipsChildren then pcall(listBox.SetClipsChildren, listBox, true) end
    f.listBox = listBox

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = headerBg,
            headerHeight = 32,
            closeBtn = closeBtn,
            titleFS = title,
            bodyFS = sub,
            subPanels = { modelBox, listBox },
        })
    elseif modelBox.SetBackdrop then
        local function applySubBox(box)
            pcall(function()
                box:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                box:SetBackdropColor(0.02, 0.05, 0.12, 0.92)
                box:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.85)
            end)
        end
        applySubBox(modelBox)
        applySubBox(listBox)
    end

    local fallbackIcon = modelBox:CreateTexture(nil, "ARTWORK")
    fallbackIcon:SetSize(56, 56)
    fallbackIcon:SetPoint("CENTER", modelBox, "CENTER", 0, 0)
    fallbackIcon:SetTexture("Interface\\Icons\\INV_Scroll_03")
    f.fallbackIcon = fallbackIcon

    local okM, model = pcall(CreateFrame, "PlayerModel", "WOWEngineVendorAlertModel", modelBox)
    if okM and model then
        model:SetPoint("TOPLEFT", 2, -2)
        model:SetPoint("BOTTOMRIGHT", -2, 2)
        f.model = model
    end

    -- Right Column: Strictly Clipped Scrollable Unlearned Recipes List (zero bleed over bottom buttons!)
    local scroll = CreateFrame("ScrollFrame", "WOWEngineVendorAlertScroll", listBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -24, 4)
    if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end

    local listChild = CreateFrame("Frame", nil, scroll)
    listChild:SetSize(350, 128)
    scroll:SetScrollChild(listChild)

    local listTxt = listChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    listTxt:SetPoint("TOPLEFT", 2, -2)
    listTxt:SetWidth(346)
    listTxt:SetJustifyH("LEFT")
    if listTxt.SetWordWrap then listTxt:SetWordWrap(true) end
    f.listChild = listChild
    f.listTxt = listTxt
    f.scroll = scroll

    -- Bottom Action Buttons: "Pin Vendor" + "Recipe Matrix" + "Mute..." (y_from_bottom=12..34, 10px strictly below listBox)
    local pinBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    pinBtn:SetSize(112, 22)
    pinBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 116, 12)
    pinBtn:SetText("Pin Vendor")
    pinBtn:SetScript("OnClick", function()
        local v = VRA.currentVendor
        if not v then return end
        local px, py, pSub, pMap = v.x, v.y, v.subzone, v.mapID
        if VRA.GetEffectiveVendorCoords then
            local ex, ey, esub, emap = VRA:GetEffectiveVendorCoords(v.npcID, v)
            if ex and ey then
                px, py = ex, ey
                pSub = esub or pSub
                pMap = emap or pMap
            end
        end
        local pinTitle = string.format("%s (Unlearned Recipes)", v.name or "Vendor")
        if NS.WaveTracker and NS.WaveTracker.PlaceMapPin then
            NS.WaveTracker:PlaceMapPin(pMap, px, py, v.zone, pinTitle, "|cffffd100" .. (v.name or "Vendor") .. "|r (Recipe Vendor)", {
                kind = "vendor",
                npcID = v.npcID,
                npcName = v.name,
                entryKey = GetVendorAlertKey(v),
            })
        else
            NS:Print(string.format("|cffffd100Recipe Vendor:|r %s (%s, %.1f, %.1f)",
                v.name or "Vendor", v.zone or "Current Zone", px or 0, py or 0))
        end
    end)
    f.pinBtn = pinBtn

    local matrixBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    matrixBtn:SetSize(118, 22)
    matrixBtn:SetPoint("LEFT", pinBtn, "RIGHT", 8, 0)
    matrixBtn:SetText("Recipe Matrix")
    matrixBtn:SetScript("OnClick", function()
        if VRA.OpenRecipeMatrix then
            VRA:OpenRecipeMatrix()
        end
    end)
    f.matrixBtn = matrixBtn

    local muteBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    muteBtn:SetSize(96, 22)
    muteBtn:SetPoint("LEFT", matrixBtn, "RIGHT", 8, 0)
    muteBtn:SetText("Mute...")
    muteBtn:SetScript("OnClick", function(self)
        local cur = VRA.currentVendor
        if type(cur) == "table" and NS.Mutes and type(NS.Mutes.OpenDurationPicker) == "function" then
            local ak = GetVendorAlertKey(cur)
            NS.Mutes:OpenDurationPicker(self, {
                key = ak,
                label = cur.name or "Vendor",
                name = cur.name or "Vendor",
                kind = "vendor",
                npcID = cur.npcID,
                zone = cur.zone,
            }, function(_, scope)
                if scope == "zone" then
                    -- Remove all queued alerts in that muted zone; keep alerts from other zones visible
                    RenderTopActiveAlert(false)
                else
                    VRA:DismissCurrentAlert()
                end
            end)
        else
            VRA:MuteCurrentAlert("session")
        end
    end)
    muteBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("|cffffd100Mute Vendor or Zone Alerts|r")
        GameTooltip:AddLine("Choose |cffffffffMute Forever|r, |cffffffffThis Session|r, or |cffffffff30 Mins|r (auto-expires).", 0.9, 0.95, 1.0, true)
        GameTooltip:Show()
    end)
    muteBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.muteBtn = muteBtn

    f:Hide()
    VRA.frame = f
    return f
end

GetVendorAlertKey = function(vendorData)
    if type(vendorData) ~= "table" then return nil end
    if tonumber(vendorData.npcID) then
        return tostring(tonumber(vendorData.npcID))
    end
    local nm = string.lower(tostring(vendorData.name or "vendor"))
    local zn = string.lower(tostring(vendorData.zone or ""))
    return nm .. "::" .. zn
end

IsVendorAlertMuted = function(vendorData)
    if type(vendorData) ~= "table" then return false, nil, nil end
    local ak = GetVendorAlertKey(vendorData)
    if NS.Mutes and type(NS.Mutes.IsMuted) == "function" then
        local muted, rec, mKey = NS.Mutes:IsMuted(ak, vendorData.npcID, vendorData.zone)
        if muted then return true, rec, mKey end
    end
    if type(VRA.mutedNPCs) == "table" then
        local nid = tonumber(vendorData.npcID)
        if nid and VRA.mutedNPCs[nid] then return true, { mode = "session", label = vendorData.name or tostring(nid) }, tostring(nid) end
        if ak and VRA.mutedNPCs[ak] then return true, { mode = "session", label = vendorData.name or ak }, ak end
    end
    return false, nil, nil
end

VRA.reEnablePromptedKeys = VRA.reEnablePromptedKeys or {}
VRA.lastEnteredZoneForMutePrompt = VRA.lastEnteredZoneForMutePrompt or nil

-- Non-intrusive dual-themed confirmation card when entering a muted zone or interacting with a muted vendor with matching unlearned recipes
function VRA:ShowMutedReEnablePrompt(info)
    if type(info) ~= "table" then return end
    if NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup() then return end
    local pKey = tostring(info.promptKey or info.label or "muted")
    if VRA.reEnablePromptedKeys[pKey] then return end
    VRA.reEnablePromptedKeys[pKey] = true

    local f = VRA.reEnablePromptFrame
    if not f then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", "WOWEngineMutedReEnablePrompt", UIParent, template)
        f:SetSize(412, 162)
        f:SetPoint("TOP", UIParent, "TOP", 0, -172)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEngineMutedReEnablePrompt") end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(32)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -3, -3)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
        title:SetJustifyH("LEFT")
        title:SetText("|cff00aeffWOWEngine|r |cfff5a623— Muted Alerts Notice|r")
        f.title = title

        local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -42)
        body:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -42)
        body:SetHeight(76)
        body:SetJustifyH("LEFT")
        body:SetJustifyV("TOP")
        f.body = body

        local reEnableBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        reEnableBtn:SetSize(130, 22)
        reEnableBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitMatrixButtonText(reEnableBtn, "|cff00ff00Re-Enable|r", 8)
        f.reEnableBtn = reEnableBtn

        local keepMutedBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        keepMutedBtn:SetSize(130, 22)
        keepMutedBtn:SetPoint("LEFT", reEnableBtn, "RIGHT", 8, 0)
        FitMatrixButtonText(keepMutedBtn, "Keep Muted", 8)
        f.keepMutedBtn = keepMutedBtn

        local openMgrBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        openMgrBtn:SetSize(112, 22)
        openMgrBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        FitMatrixButtonText(openMgrBtn, "Manage Mutes", 8)
        openMgrBtn:SetScript("OnClick", function()
            f:Hide()
            if NS.Mutes and type(NS.Mutes.OpenMutedManager) == "function" then
                NS.Mutes:OpenMutedManager()
            end
        end)
        f.openMgrBtn = openMgrBtn

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 32,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = body,
            })
        else
            ApplyAlertBackdrop(f)
        end

        VRA.reEnablePromptFrame = f
    end

    local modeLbl = (NS.Mutes and type(NS.Mutes.FormatModeLabel) == "function" and info.muteRec)
        and NS.Mutes:FormatModeLabel(info.muteRec) or "Muted"
    local sampleStr = ""
    if type(info.sampleRecipes) == "table" and #info.sampleRecipes > 0 then
        sampleStr = "\n|cffaaaaaaMatching:|r " .. table.concat(info.sampleRecipes, ", ")
    end
    local unmutePath = (NS.Mutes and NS.Mutes.UNMUTE_PATH_TEXT) or "WOWEngine Menu -> Alerts / Mutes -> Muted Vendors & Zones"
    f.body:SetText(string.format(
        "|cffffd100%s|r is currently muted (|cfff5a623%s|r), and |cff00ff00%d matching unlearned recipe(s)|r were found for your character/alts.%s\nWould you like to re-enable alerts now?",
        tostring(info.label or "Vendor / Zone"),
        tostring(modeLbl),
        tonumber(info.matchCount) or 1,
        sampleStr
    ))

    f.reEnableBtn:SetScript("OnClick", function()
        f:Hide()
        VRA.reEnablePromptedKeys[pKey] = nil
        if NS.Mutes and type(NS.Mutes.ClearMute) == "function" then
            if type(info.clearTargets) == "table" then
                for _, t in ipairs(info.clearTargets) do
                    NS.Mutes:ClearMute(t.key, t.npcID, t.zone)
                end
            else
                NS.Mutes:ClearMute(info.matchedKey or info.entryKey, info.npcID, info.zone)
            end
        end
        NS:Print("|cff00ff00Re-enabled alerts for|r |cffffd100" .. tostring(info.label or "Vendor / Zone") .. "|r.")
        if type(info.onReEnabled) == "function" then
            pcall(info.onReEnabled)
        end
    end)

    f.keepMutedBtn:SetScript("OnClick", function()
        f:Hide()
        NS:Print(string.format("|cffffd100Kept muted:|r %s (%s). To unmute later, go to |cff00aeff%s|r (or |cffffd100/wowengine mutes|r).",
            tostring(info.label or "Vendor / Zone"), tostring(modeLbl), unmutePath))
    end)

    f:Show()
    f:Raise()
end

-- Check on zone entry if muted vendors/zone in the current zone carry matching unlearned recipes for player or alts
function VRA:CheckZoneMutedUnlearnedPrompt()
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then return end
    if not (NS.Mutes and type(NS.Mutes.IsMuted) == "function") then return end
    NS.Mutes:PruneExpired()

    local _, _, _, liveZone = GetCurrentZoneAndCoords()
    if type(GetRealZoneText) == "function" then
        local rz = C.SafeStr(GetRealZoneText())
        if type(rz) == "string" and rz ~= "" then liveZone = rz end
    end
    if type(liveZone) ~= "string" or liveZone == "" then return end

    local lowZone = string.lower(liveZone)
    if VRA.lastEnteredZoneForMutePrompt ~= lowZone then
        -- Reset per-visit zone prompts when moving into a new zone so re-entering later prompts cleanly
        VRA.reEnablePromptedKeys = {}
        VRA.lastEnteredZoneForMutePrompt = lowZone
    end

    local _, playerFaction = NS:GetContextKeys()
    local chars = GetMatrixCharactersList()
    local factionVendors = VRA:GetFactionVendors(playerFaction)
    local mutedVendorsMatched = {}
    local clearTargets = {}
    local seenClear = {}
    local sampleRecipes = {}
    local seenSample = {}
    local matchCount = 0
    local firstMuteRec = nil

    for vKey, vData in pairs(factionVendors) do
        if type(vData) == "table" and type(vData.zone) == "string" and string.lower(vData.zone) == lowZone then
            local ak = GetVendorAlertKey(vData)
            local isMuted, mRec, mKey = IsVendorAlertMuted(vData)
            if isMuted then
                local vHasMatch = false
                for _, rec in ipairs(NormalizeEntryRecipesList(vData)) do
                    if type(rec) == "table" and rec.name then
                        local recProf = NormalizeProfName(rec.prof)
                        for _, ch in ipairs(chars) do
                            local cProfs = GetCharacterAllProfessions(ch, ch.name)
                            if (not recProf) or (type(cProfs) == "table" and cProfs[recProf] ~= nil) then
                                local st = VRA:GetCharRecipeStatus(ch.name, rec)
                                if st == "unknown" then
                                    local ownedLoc = (tonumber(rec.itemID) and tonumber(rec.itemID) > 0 and C and C.GetOwnedItemLocation) and select(3, C.GetOwnedItemLocation(ch.name, tonumber(rec.itemID), nil)) or nil
                                    if not ownedLoc then
                                        vHasMatch = true
                                        matchCount = matchCount + 1
                                        if #sampleRecipes < 3 and not seenSample[rec.name] then
                                            seenSample[rec.name] = true
                                            table.insert(sampleRecipes, tostring(rec.name))
                                        end
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
                if vHasMatch then
                    firstMuteRec = firstMuteRec or mRec
                    table.insert(mutedVendorsMatched, tostring(vData.name or "Vendor"))
                    local ck = tostring(mKey or ak or vKey)
                    if not seenClear[ck] then
                        seenClear[ck] = true
                        table.insert(clearTargets, { key = mKey or ak, npcID = vData.npcID, zone = (mKey and string.sub(mKey, 1, 5) == "zone:") and vData.zone or nil })
                    end
                end
            end
        end
    end

    if matchCount > 0 and #clearTargets > 0 then
        table.sort(mutedVendorsMatched)
        local lbl = (#mutedVendorsMatched == 1)
            and (mutedVendorsMatched[1] .. " (" .. liveZone .. ")")
            or (liveZone .. " (" .. tostring(#mutedVendorsMatched) .. " muted vendors)")
        VRA:ShowMutedReEnablePrompt({
            promptKey = "zone:" .. lowZone,
            label = lbl,
            muteRec = firstMuteRec,
            matchCount = matchCount,
            sampleRecipes = sampleRecipes,
            clearTargets = clearTargets,
            onReEnabled = function()
                pcall(VRA.ScanActiveNameplates, VRA)
            end,
        })
    end
end

RenderTopActiveAlert = function(playSound)
    VRA.activeAlerts = type(VRA.activeAlerts) == "table" and VRA.activeAlerts or {}
    -- Prune any individually muted entries while preserving all remaining active alerts
    for i = #VRA.activeAlerts, 1, -1 do
        local item = VRA.activeAlerts[i]
        if type(item) ~= "table" or type(item.vendorData) ~= "table" or IsVendorAlertMuted(item.vendorData) then
            table.remove(VRA.activeAlerts, i)
        end
    end

    local f = VRA.frame
    if #VRA.activeAlerts == 0 then
        VRA.currentVendor = nil
        if f and f.Hide then f:Hide() end
        return
    end

    if NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup() then
        if f and f.Hide then f:Hide() end
        return
    end

    f = VRA:EnsureAlertFrame()
    local top = VRA.activeAlerts[1]
    local vendorData = top.vendorData
    local unlearnedList = top.unlearnedList or {}
    local unit = top.unit
    VRA.currentVendor = vendorData

    local queueTag = (#VRA.activeAlerts > 1) and string.format(" |cffaaaaaa(1/%d)|r", #VRA.activeAlerts) or ""
    f.title:SetText("|cff00aeffUnlearned Recipes:|r |cffffd100" .. tostring(vendorData.name or "Vendor") .. "|r" .. queueTag)
    local locStr = VRA.FormatLocationLabel and VRA:FormatLocationLabel(vendorData.subzone, vendorData.zone, vendorData.x, vendorData.y)
        or (vendorData.zone or "Current Zone")
    if vendorData.dynamicSpawn == true then
        locStr = locStr .. " |cff00ff88[Found Live]|r"
    end
    if type(vendorData.locationNote) == "string" and vendorData.locationNote ~= "" then
        locStr = locStr .. "  •  |cffffd100" .. vendorData.locationNote .. "|r"
    end
    f.sub:SetText(string.format("|cff00ff00%d unlearned|r  —  %s", #unlearnedList, locStr))

    -- Render 3D PlayerModel (nil-safe across WoW Forever 16001, Classic, and Retail)
    local modelRendered = false
    if f.model then
        pcall(function()
            if f.model.ClearModel then f.model:ClearModel() end
            if unit and UnitExists and UnitExists(unit) and f.model.SetUnit then
                f.model:SetUnit(unit)
                modelRendered = true
            elseif vendorData.npcID and f.model.SetCreature then
                f.model:SetCreature(vendorData.npcID)
                modelRendered = true
            end
            if modelRendered then
                if f.model.SetPortraitZoom then f.model:SetPortraitZoom(0.6) end
                if f.model.SetFacing then f.model:SetFacing(0.35) end
            end
        end)
    end
    if f.fallbackIcon then
        if modelRendered then f.fallbackIcon:Hide() else f.fallbackIcon:Show() end
    end

    local playerName = C.GetPlayerName() or "Player"
    local playerProfs = GetPlayerAllProfessions()
    local lines = {}
    local hasAnyLimitedStock = false
    local seenEventNotes = {}
    local eventFooterLines = {}
    for _, rec in ipairs(unlearnedList) do
        local locLabel = nil
        if C and type(C.GetOwnedItemLocation) == "function" then
            local _, _, loc = C.GetOwnedItemLocation(playerName, rec.itemID, rec.name)
            locLabel = loc
        end
        local note = VRA:FormatRecipeSkillNote(playerName, rec, playerProfs, locLabel)
        local repBadge = VRA:FormatRecipeReputationBadge(rec, vendorData, playerName)
        local bopBadge = (rec.bop == true) and " |cffff4444[BoP — Buy on Crafter Only!]|r" or ""
        local limBadge = (rec.limitedStock == true) and " |cffff9933[Limited Stock]|r" or ""
        local evLive = (type(rec.event) == "string" and rec.event ~= "" and NS.IsSeasonalEventActive and NS:IsSeasonalEventActive(rec.event))
        local evBadge = (type(rec.event) == "string" and rec.event ~= "")
            and (evLive and (" |cff00ff88[LIVE Event: " .. rec.event .. "]|r") or (" |cffff77ff[Event: " .. rec.event .. "]|r")) or ""
        if rec.limitedStock == true then hasAnyLimitedStock = true end
        if type(rec.event) == "string" and rec.event ~= "" and not seenEventNotes[rec.event] then
            seenEventNotes[rec.event] = true
            local evMsg = rec.eventNote or ("Only available during " .. rec.event)
            table.insert(eventFooterLines, "|cffff77ffEvent-Only:|r " .. tostring(evMsg))
        end
        if locLabel then
            table.insert(lines, string.format("|cff33dddd•|r %s |cff33dddd(%s)|r%s%s%s", tostring(rec.name), note, bopBadge, limBadge, evBadge))
        else
            local skillPart = (note ~= "") and (" |cff00aeff[" .. note .. "]|r") or (rec.prof and (" |cff00aeff[" .. rec.prof .. "]|r") or "")
            table.insert(lines, "|cffffd100•|r " .. tostring(rec.name) .. skillPart .. bopBadge .. limBadge .. evBadge)
        end
        if repBadge ~= "" then
            table.insert(lines, "   " .. repBadge)
        end
    end
    if hasAnyLimitedStock then
        table.insert(lines, "|cffff9933Note:|r Limited Stock (may be bought out — check vendor stock on arrival).")
    end
    for _, evLine in ipairs(eventFooterLines) do
        table.insert(lines, evLine)
    end
    f.listTxt:SetText(table.concat(lines, "\n"))
    local textH = (f.listTxt.GetStringHeight and f.listTxt:GetStringHeight()) or (#lines * 14)
    f.listChild:SetHeight(math.max(120, math.ceil(textH) + 12))
    if f.scroll then
        if f.scroll.SetVerticalScroll then pcall(f.scroll.SetVerticalScroll, f.scroll, 0) end
        if f.scroll.UpdateScrollChildRect then pcall(f.scroll.UpdateScrollChildRect, f.scroll) end
    end

    if playSound then
        PlaySubtleAlertSound()
    end
    f:Show()
    f:Raise()
end

function VRA:DismissCurrentAlert()
    if type(VRA.activeAlerts) == "table" and #VRA.activeAlerts > 0 then
        table.remove(VRA.activeAlerts, 1)
    end
    RenderTopActiveAlert(false)
end

function VRA:MuteCurrentAlert(modeOpt)
    local cur = VRA.currentVendor
    if type(cur) == "table" then
        local ak = GetVendorAlertKey(cur)
        local mode = modeOpt or "session"
        if NS.Mutes and type(NS.Mutes.SetMute) == "function" and ak then
            local rec = NS.Mutes:SetMute(ak, mode, {
                label = cur.name or "Vendor",
                name = cur.name or "Vendor",
                kind = "vendor",
                npcID = cur.npcID,
                zone = cur.zone,
            })
            NS:Print(string.format("Muted alerts for |cffffd100%s|r (%s). Unmute via |cff00aeff%s|r.",
                tostring(cur.name or "NPC"), NS.Mutes:FormatModeLabel(rec), NS.Mutes.UNMUTE_PATH_TEXT))
        else
            local nid = tonumber(cur.npcID)
            if nid then VRA.mutedNPCs[nid] = true end
            if ak then VRA.mutedNPCs[ak] = true end
            NS:Print("Muted alerts for |cffffd100" .. tostring(cur.name or "NPC") .. "|r for this session.")
        end
    end
    if type(VRA.activeAlerts) == "table" and #VRA.activeAlerts > 0 then
        table.remove(VRA.activeAlerts, 1)
    end
    RenderTopActiveAlert(false)
end

-- ERR-022: Authoritative active-character known-recipe verification before displaying any unlearned alert card.
-- Checks live spell API, live Blizzard item tooltip ("Already known", even if uncached), and 3-state status.
local function IsConfirmedKnownOnActiveChar(playerName, rec)
    if type(rec) ~= "table" then return false end
    local itemID = tonumber(rec.itemID)
    local spellID = tonumber(rec.spellID)
    local prof = NormalizeProfName(rec.prof)
    local fk = NormalizeRecipeKey(rec.name)
    if not spellID and itemID and VRA.RECIPE_META_BY_ITEM_ID and VRA.RECIPE_META_BY_ITEM_ID[itemID] then
        spellID = tonumber(VRA.RECIPE_META_BY_ITEM_ID[itemID].spellID)
    end
    if not spellID and fk and VRA.RECIPE_META_BY_KEY and VRA.RECIPE_META_BY_KEY[fk] then
        spellID = tonumber(VRA.RECIPE_META_BY_KEY[fk].spellID)
    end
    if not prof and itemID and VRA.RECIPE_META_BY_ITEM_ID and type(VRA.RECIPE_META_BY_ITEM_ID[itemID]) == "table" then
        prof = NormalizeProfName(VRA.RECIPE_META_BY_ITEM_ID[itemID].prof)
    end
    if not prof and fk and VRA.RECIPE_META_BY_KEY and type(VRA.RECIPE_META_BY_KEY[fk]) == "table" then
        prof = NormalizeProfName(VRA.RECIPE_META_BY_KEY[fk].prof)
    end
    -- ERR-105: Active character cannot know or record recipes for an untrained/dropped profession
    if prof and VRA:CharHasProfession(playerName, prof) == false then
        return false
    end
    -- ERR-027: Check skill-cap unlock books (e.g. Expert Fishing / First Aid / Cookbook) directly against active profession caps
    local unlockCap, capProf = ResolveBookUnlockCap(rec, itemID, prof)
    if unlockCap and capProf and C and type(C.GetPlayerProfessionCaps) == "function" then
        local okCaps, caps = pcall(C.GetPlayerProfessionCaps)
        if okCaps and type(caps) == "table" then
            local normP = NormalizeProfName(capProf)
            local capEntry = caps[capProf] or (normP and caps[normP]) or nil
            if type(capEntry) == "table" and ((tonumber(capEntry.maxRank) or 0) >= unlockCap or (tonumber(capEntry.rank) or 0) > (unlockCap - 75)) then
                RecordLearnedRecipeName(rec.name, playerName, spellID, itemID)
                return true
            end
        end
    end
    if spellID and CheckLivePlayerSpellKnown(spellID, prof) == true then
        RecordLearnedRecipeName(rec.name, playerName, spellID, itemID)
        return true
    end
    if itemID and CheckLivePlayerItemRecipeKnown(itemID, true) == true then
        RecordLearnedRecipeName(rec.name, playerName, spellID, itemID)
        return true
    end
    if VRA:GetCharRecipeStatus(playerName, rec, spellID, itemID, prof) == "known" then
        return true
    end
    return false
end

function VRA:IsConfirmedKnownOnActiveChar(playerName, rec)
    return IsConfirmedKnownOnActiveChar(playerName, rec)
end

local function IsEventRecipesAllowed(eventName)
    if NS and type(NS.IsSeasonalEventAllowed) == "function" then
        return NS:IsSeasonalEventAllowed(eventName)
    end
    return (type(WOWEngineDB) == "table" and WOWEngineDB.showEventRecipes == true)
end

function VRA:CountRemainingRecipesToBuyOrLearnAtVendor(vendor, liveSoldOutSet)
    if type(vendor) ~= "table" then return 0, 0 end
    local playerName = C.GetPlayerName and C.GetPlayerName() or "Player"
    local playerProfs = GetPlayerAllProfessions()

    local recipes = vendor.recipes
    if (type(recipes) ~= "table" or #recipes == 0) and vendor.npcID and type(VRA.VENDOR_RECIPES) == "table" then
        local cat = VRA.VENDOR_RECIPES[tonumber(vendor.npcID)]
        if type(cat) == "table" then recipes = cat.recipes end
    end
    if (type(recipes) ~= "table" or #recipes == 0) and type(vendor.name) == "string" and type(VRA.VENDOR_BY_NAME) == "table" then
        local byN = VRA.VENDOR_BY_NAME[string.lower(vendor.name)]
        if type(byN) == "table" and type(byN.data) == "table" then recipes = byN.data.recipes end
    end
    if type(recipes) ~= "table" or #recipes == 0 then return 0, 0 end

    local remainingToBuy = 0
    local remainingUnlearnedInclOwned = 0
    for _, rec in ipairs(recipes) do
        if type(rec) == "table" and not IsQuestOnlyRecipe(rec) then
            local effEv = rec.event or vendor.event
            local eventBlocked = (type(effEv) == "string" and effEv ~= "" and not IsEventRecipesAllowed(effEv))
            local canonProf = NormalizeProfName(rec.prof)
            local hasProf = (canonProf ~= nil) and ((tonumber(playerProfs[canonProf]) or 0) >= 1)
            if (not eventBlocked) and hasProf and not IsConfirmedKnownOnActiveChar(playerName, rec) then
                remainingUnlearnedInclOwned = remainingUnlearnedInclOwned + 1
                local isOwned = false
                if tonumber(rec.itemID) and tonumber(rec.itemID) > 0 and C and type(C.GetOwnedItemLocation) == "function" then
                    local _, _, loc = C.GetOwnedItemLocation(playerName, tonumber(rec.itemID), nil)
                    if loc then isOwned = true end
                end
                local isSoldOut = false
                if type(liveSoldOutSet) == "table" then
                    if rec.itemID and liveSoldOutSet[tonumber(rec.itemID)] then isSoldOut = true end
                    local rk = NormalizeRecipeKey(rec.name)
                    if rk and liveSoldOutSet[rk] then isSoldOut = true end
                end
                if (not isOwned) and (not isSoldOut) then
                    remainingToBuy = remainingToBuy + 1
                end
            end
        end
    end
    return remainingToBuy, remainingUnlearnedInclOwned
end

function VRA:CheckAndClearCompletedVendorPin(liveVendor, liveRemaining)
    local WT = NS and NS.WaveTracker
    if type(WT) ~= "table" or type(WT.activePlacedPin) ~= "table" then return false end
    local pin = WT.activePlacedPin
    if pin.kind ~= "vendor" and pin.kind ~= "recipe" then return false end

    if type(liveVendor) == "table" then
        local vKey = GetVendorAlertKey(liveVendor)
        if not WT:DoesActivePinMatchNPC("vendor", liveVendor.npcID, liveVendor.name, vKey, liveVendor.mapID, liveVendor.x, liveVendor.y) then
            return false
        end
        local rem = (type(liveRemaining) == "number") and liveRemaining or select(1, VRA:CountRemainingRecipesToBuyOrLearnAtVendor(liveVendor))
        if rem == 0 then
            return WT:ClearPlacedMapPin("no recipes left to buy or learn")
        end
        return false
    end

    -- No live merchant passed (bag update / learn event): resolve pinned vendor from catalog or single pinned recipe
    local pinnedVendor = nil
    if pin.npcID and type(VRA.VENDOR_RECIPES) == "table" then
        pinnedVendor = VRA.VENDOR_RECIPES[tonumber(pin.npcID)]
    end
    if not pinnedVendor and pin.npcNameLow and pin.npcNameLow ~= "" and type(VRA.VENDOR_BY_NAME) == "table" then
        local byN = VRA.VENDOR_BY_NAME[pin.npcNameLow]
        if type(byN) == "table" and type(byN.data) == "table" then
            pinnedVendor = byN.data
        end
    end
    if type(pinnedVendor) == "table" and type(pinnedVendor.recipes) == "table" and #pinnedVendor.recipes > 0 then
        local rem = select(1, VRA:CountRemainingRecipesToBuyOrLearnAtVendor(pinnedVendor))
        if rem == 0 then
            return WT:ClearPlacedMapPin("no recipes left to buy or learn")
        end
        return false
    end

    -- Fallback for single-recipe matrix pin whose vendor isn't in VENDOR_RECIPES
    if pin.kind == "recipe" and (pin.itemID or pin.spellID or (type(pin.recipeName) == "string" and pin.recipeName ~= "")) then
        local playerName = C.GetPlayerName and C.GetPlayerName() or "Player"
        local recProbe = { name = pin.recipeName, itemID = pin.itemID, spellID = pin.spellID }
        local known = IsConfirmedKnownOnActiveChar(playerName, recProbe)
        local owned = false
        if (not known) and C and type(C.GetOwnedItemLocation) == "function" then
            local _, _, loc = C.GetOwnedItemLocation(playerName, pin.itemID, pin.recipeName)
            if loc then owned = true end
        end
        if known or owned then
            return WT:ClearPlacedMapPin("no recipes left to buy or learn")
        end
    end
    return false
end

function VRA:PruneLearnedFromActiveAlerts()
    if type(VRA.activeAlerts) ~= "table" or #VRA.activeAlerts == 0 then
        VRA:CheckAndClearCompletedVendorPin()
        return
    end
    local playerName = C.GetPlayerName and C.GetPlayerName() or "Player"
    local playerProfs = GetPlayerAllProfessions()
    local keptAlerts = {}
    local clearedVendors = {}
    local changed = false
    for _, al in ipairs(VRA.activeAlerts) do
        if type(al) == "table" and type(al.unlearnedList) == "table" then
            local nextRecs = {}
            for _, rec in ipairs(al.unlearnedList) do
                local canonProf = NormalizeProfName(rec.prof)
                local hasProf = (canonProf ~= nil) and ((tonumber(playerProfs[canonProf]) or 0) >= 1)
                local isOwned = false
                if type(rec) == "table" and C and type(C.GetOwnedItemLocation) == "function" then
                    local _, _, loc = C.GetOwnedItemLocation(playerName, rec.itemID, rec.name)
                    if loc then isOwned = true end
                end
                if type(rec) == "table" and not IsQuestOnlyRecipe(rec) and hasProf and (not isOwned) and not IsConfirmedKnownOnActiveChar(playerName, rec) then
                    table.insert(nextRecs, rec)
                else
                    changed = true
                end
            end
            if #nextRecs > 0 then
                al.unlearnedList = nextRecs
                table.insert(keptAlerts, al)
            else
                changed = true
                if type(al.vendorData) == "table" then
                    table.insert(clearedVendors, al.vendorData)
                end
            end
        end
    end
    if changed then
        VRA.activeAlerts = keptAlerts
        RenderTopActiveAlert(false)
    end
    for _, cv in ipairs(clearedVendors) do
        VRA:CheckAndClearCompletedVendorPin(cv, 0)
    end
    VRA:CheckAndClearCompletedVendorPin()
end

local function IsLimitedSupplyVendorsAllowed()
    return (type(WOWEngineDB) == "table" and WOWEngineDB.showLimitedSupplyVendors == true)
end

function VRA:ShowAlert(vendorData, unlearnedList, unit)
    if not vendorData or not unlearnedList or #unlearnedList == 0 then return end
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then return end
    if vendorData.limitedSupply == true and not IsLimitedSupplyVendorsAllowed() then return end
    if IsVendorAlertMuted(vendorData) then return end

    -- ERR-022 / ERR-064 / ERR-092: Exclude quest-only recipes, unlearned professions, known recipes, and out-of-season event-only recipes (live holidays auto-enabled!)
    local playerName = C.GetPlayerName and C.GetPlayerName() or "Player"
    local playerProfs = GetPlayerAllProfessions()
    local filteredList = {}
    for _, rec in ipairs(unlearnedList) do
        if type(rec) == "table" and not IsQuestOnlyRecipe(rec) then
            local effEv = rec.event or vendorData.event
            local eventBlocked = (type(effEv) == "string" and effEv ~= "" and not IsEventRecipesAllowed(effEv))
            local canonProf = NormalizeProfName(rec.prof)
            local hasProf = (canonProf ~= nil) and ((tonumber(playerProfs[canonProf]) or 0) >= 1)
            if not eventBlocked and hasProf and not IsConfirmedKnownOnActiveChar(playerName, rec) then
                table.insert(filteredList, rec)
            end
        end
    end
    if #filteredList == 0 then return end
    unlearnedList = filteredList

    VRA.activeAlerts = type(VRA.activeAlerts) == "table" and VRA.activeAlerts or {}
    local key = GetVendorAlertKey(vendorData)
    local updated = false
    for _, existing in ipairs(VRA.activeAlerts) do
        if type(existing) == "table" and existing.key == key then
            existing.vendorData = vendorData
            existing.unlearnedList = unlearnedList
            existing.unit = unit
            updated = true
            break
        end
    end
    if not updated then
        table.insert(VRA.activeAlerts, {
            key = key,
            vendorData = vendorData,
            unlearnedList = unlearnedList,
            unit = unit,
        })
    end

    RenderTopActiveAlert(not updated)
end

-- One-time nil-safe migration: purge all non-merchant sightings and unverified unknown recipe tags on catalog revision bump
function VRA:ReconcileCatalogSightings()
    if NS and NS.EnsureDB then NS:EnsureDB() end
    if type(WOWEngineDB) ~= "table" then return end
    if tonumber(WOWEngineDB.vendorCatalogRev) == VRA.CATALOG_REVISION then return end

    local sightings = GetVendorSightingsDB()
    for npcKey, sData in pairs(sightings) do
        local lowNpcName = (type(sData) == "table" and string.lower(tostring(sData.name or ""))) or ""
        local nId = (type(sData) == "table" and tonumber(sData.npcID)) or tonumber(npcKey)
        local isStaleVendor = (nId == 3413 or nId == 3172 or nId == 3482 or nId == 3495 or nId == 2664 or nId == 2848 or nId == 2626 or nId == 2381 or nId == 3481
            or nId == 3010 or nId == 12027 or nId == 263664 or nId == 256386 or nId == 256384 or nId == 7089 or nId == 3090 or nId == 3572 or nId == 5944 or nId == 12246)
            or lowNpcName == "yonada"
            or lowNpcName == "super-seller 680"
            or lowNpcName == "sovik"
            or lowNpcName == "christoph jeffcoat"
            or lowNpcName == "grimtak"
            or lowNpcName == "tari'qa"
            or lowNpcName == "tat'qa"
            or lowNpcName == "kilxx"
            or lowNpcName == "kelsey yance"
            or lowNpcName == "glyx brewright"
            or lowNpcName == "old man heming"
            or lowNpcName == "micha yance"
            or lowNpcName == "zargh"
            or lowNpcName == "montarr"
            or lowNpcName == "mani winterhoof"
            or lowNpcName == "tukk"
            or lowNpcName == "raan wildwind"
            or lowNpcName == "dokimi"
            or lowNpcName == "gishah"
            or lowNpcName == "mooranta"
            or lowNpcName == "gerald crawley"
            or lowNpcName == "zizzek"
            or npcKey == "forever:riverglades_quartermaster"
        local keepDynamicSpawn = (type(sData) == "table")
            and (sData.dynamicSpawn == true)
            and tonumber(sData.x) ~= nil and tonumber(sData.y) ~= nil
        if type(sData) ~= "table" or (sData.source ~= "merchant" and not keepDynamicSpawn) or isStaleVendor then
            sightings[npcKey] = nil
        end
    end

    if type(WOWEngineDB.unknownRecipesByChar) == "table" then
        for _, charUnk in pairs(WOWEngineDB.unknownRecipesByChar) do
            if type(charUnk) == "table" then
                for uKey, rec in pairs(charUnk) do
                    local lowV = (type(rec) == "table") and string.lower(tostring(rec.vendorName or "")) or ""
                    local lowR = (type(rec) == "table") and string.lower(tostring(rec.name or "")) or ""
                    local isStaleSovikRec = (type(rec) == "table")
                        and (tonumber(rec.npcID) == 3413 or lowV == "sovik")
                        and (tonumber(rec.itemID) == 10602 or tonumber(rec.itemID) == 10601
                            or string.find(lowR, "deadly scope", 1, true)
                            or string.find(lowR, "mithril tube", 1, true))
                    local isStaleChristophRec = (type(rec) == "table")
                        and (lowV == "christoph jeffcoat")
                        and (tonumber(rec.itemID) == 3734 or tonumber(rec.itemID) == 3736 or tonumber(rec.itemID) == 3737
                            or string.find(lowR, "hot lion chops", 1, true)
                            or string.find(lowR, "soothing turtle bisque", 1, true))
                    local isStaleGrimtakRec = (type(rec) == "table")
                        and (tonumber(rec.npcID) == 3172 or lowV == "grimtak")
                        and (tonumber(rec.itemID) == 6325 or tonumber(rec.itemID) == 6328
                            or string.find(lowR, "brilliant smallfish", 1, true)
                            or string.find(lowR, "longjaw mud snapper", 1, true))
                    local isStaleTariqaRec = (type(rec) == "table")
                        and (tonumber(rec.npcID) == 3482 or lowV == "tari'qa" or lowV == "tat'qa")
                    local isStaleKilxxRec = (type(rec) == "table")
                        and (tonumber(rec.npcID) == 3495 or lowV == "kilxx")
                        and (tonumber(rec.itemID) == 6329
                            or string.find(lowR, "loch frenzy delight", 1, true))
                    local isStaleKelseyRec = (type(rec) == "table")
                        and (tonumber(rec.npcID) == 2664 or lowV == "kelsey yance")
                        and (tonumber(rec.itemID) == 13942
                            or string.find(lowR, "grilled squid", 1, true))
                    local isStaleMontarrRec = (type(rec) == "table")
                        and (lowV == "montarr")
                        and (tonumber(rec.itemID) == 5634)
                    local isStaleZarghRec = (type(rec) == "table")
                        and (tonumber(rec.npcID) == 3481 or lowV == "zargh")
                        and (tonumber(rec.itemID) == 3734)
                    local isStaleYonadaRec = (type(rec) == "table")
                        and (tonumber(rec.npcID) == 5944 or lowV == "yonada")
                        and (tonumber(rec.itemID) == 7089 or string.find(lowR, "azure silk cloak", 1, true))
                    local isStaleFrostPowerRec = (type(rec) == "table")
                        and (tonumber(rec.npcID) == 12246 or lowV == "super-seller 680")
                        and (tonumber(rec.itemID) == 17709 or string.find(lowR, "elixir of frost power", 1, true))
                    if type(rec) ~= "table" or rec.verifiedMerchant ~= true or isStaleSovikRec or isStaleChristophRec or isStaleGrimtakRec or isStaleTariqaRec or isStaleKilxxRec or isStaleKelseyRec or isStaleMontarrRec or isStaleZarghRec or isStaleYonadaRec or isStaleFrostPowerRec or IsQuestOnlyRecipe(rec) then
                        charUnk[uKey] = nil
                    end
                end
            end
        end
    end

    WOWEngineDB.vendorCatalogRev = VRA.CATALOG_REVISION
end

-- Resolve vendor catalog/sighting entry by NPC ID or lowercase unit name (nil-safe)
local function ResolveVendorEntryForUnit(unit)
    if not unit or not UnitExists then return nil, nil, nil end
    local okEx, exists = pcall(UnitExists, unit)
    if not okEx or not exists then return nil, nil, nil end
    if UnitIsPlayer then
        local okPl, isPl = pcall(UnitIsPlayer, unit)
        if okPl and isPl then return nil, nil, nil end
    end
    if UnitIsDead then
        local okD, isD = pcall(UnitIsDead, unit)
        if okD and isD then return nil, nil, nil end
    end

    local npcID = ExtractNPCID(unit)
    local unitName = nil
    if UnitName then
        local okN, rawName = pcall(UnitName, unit)
        if okN and rawName and not C.IsSecret(rawName) then
            unitName = C.SafeStr(rawName)
        end
    end

    local entry = nil
    local matchedID = npcID
    local staticEntry = nil
    if npcID and VRA.VENDOR_RECIPES[npcID] then
        staticEntry = VRA.VENDOR_RECIPES[npcID]
    elseif unitName and unitName ~= "" then
        local byName = VRA.VENDOR_BY_NAME and VRA.VENDOR_BY_NAME[string.lower(unitName)]
        if type(byName) == "table" then
            staticEntry = byName.data
            matchedID = matchedID or byName.npcID
        end
    end

    -- ERR-024: Prefer live MERCHANT_SHOW authoritative sightings over static catalog recipe lists
    local db = GetVendorSightingsDB()
    local liveSighted = nil
    if matchedID and type(db[tostring(matchedID)]) == "table" and db[tostring(matchedID)].source == "merchant" then
        liveSighted = db[tostring(matchedID)]
    elseif unitName and unitName ~= "" then
        local lowName = string.lower(unitName)
        for _, sData in pairs(db) do
            if type(sData) == "table" and sData.source == "merchant" and type(sData.name) == "string" and string.lower(sData.name) == lowName then
                liveSighted = sData
                matchedID = matchedID or tonumber(sData.npcID)
                break
            end
        end
    end

    if type(liveSighted) == "table" and type(liveSighted.recipes) == "table" then
        entry = {
            npcID = matchedID or tonumber(liveSighted.npcID) or (staticEntry and tonumber(staticEntry.npcID)) or nil,
            name = liveSighted.name or (staticEntry and staticEntry.name) or unitName,
            zone = (staticEntry and staticEntry.zone) or liveSighted.zone,
            subzone = liveSighted.subzone or (staticEntry and staticEntry.subzone),
            faction = (staticEntry and staticEntry.faction) or liveSighted.faction or "Neutral",
            mapID = liveSighted.mapID,
            x = tonumber(liveSighted.x) or (staticEntry and tonumber(staticEntry.x)) or nil,
            y = tonumber(liveSighted.y) or (staticEntry and tonumber(staticEntry.y)) or nil,
            repNote = staticEntry and staticEntry.repNote or nil,
            currency = staticEntry and staticEntry.currency or nil,
            source = "merchant",
            recipes = liveSighted.recipes,
        }
    elseif staticEntry then
        entry = staticEntry
    elseif matchedID then
        local sighted = db[tostring(matchedID)]
        if type(sighted) == "table" and type(sighted.recipes) == "table" then
            entry = sighted
        end
    end
    if not entry and unitName and unitName ~= "" then
        local lowName = string.lower(unitName)
        for _, sData in pairs(db) do
            if type(sData) == "table" and type(sData.name) == "string" and string.lower(sData.name) == lowName then
                entry = sData
                matchedID = matchedID or tonumber(sData.npcID)
                break
            end
        end
    end
    return entry, matchedID, unitName
end

NormalizeEntryRecipesList = function(entry)
    local list = {}
    if type(entry) ~= "table" or type(entry.recipes) ~= "table" then return list end
    if #entry.recipes > 0 then
        for _, rec in ipairs(entry.recipes) do
            if type(rec) == "table" and rec.name then
                table.insert(list, rec)
            end
        end
    else
        for _, rec in pairs(entry.recipes) do
            if type(rec) == "table" and rec.name then
                table.insert(list, rec)
            end
        end
    end
    return list
end

-- Scan nameplate, mouseover, or target NPC against curated vendor catalog + prior sightings (no trade window required)
function VRA:CheckUnitVendor(unit, sourceTag)
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then return end
    if type(unit) ~= "string" or unit == "" then return end
    if type(UnitExists) == "function" and not UnitExists(unit) then return end
    if type(UnitIsPlayer) == "function" and UnitIsPlayer(unit) then return end
    local catalogEntry, npcID, unitName = ResolveVendorEntryForUnit(unit)
    if not catalogEntry then return end
    if catalogEntry.limitedSupply == true and not IsLimitedSupplyVendorsAllowed() then return end

    local recipesList = NormalizeEntryRecipesList(catalogEntry)
    if #recipesList == 0 then return end

    -- Respect faction filter (neutral vendors alert everyone)
    local _, playerFaction = NS:GetContextKeys()
    if catalogEntry.faction and catalogEntry.faction ~= "Neutral" and playerFaction and catalogEntry.faction ~= playerFaction then
        return
    end

    local liveMapID, liveX, liveY, liveZone = GetCurrentZoneAndCoords()
    local liveSubzone = (type(GetSubZoneText) == "function" and C.SafeStr(GetSubZoneText())) or ""
    local zoneMatchesCatalog = (not catalogEntry.zone) or (not liveZone) or liveZone == ""
        or ZonesMatchForDynamicSpawn(catalogEntry.zone, liveZone)
    local effSubzone = (zoneMatchesCatalog and type(liveSubzone) == "string" and liveSubzone ~= ""
        and string.lower(liveSubzone) ~= string.lower(tostring(catalogEntry.zone or "")))
        and liveSubzone
        or catalogEntry.subzone
    local isDynVendor = (catalogEntry.multiSpawn == true)
        or (zoneMatchesCatalog and liveX and liveY and catalogEntry.x and catalogEntry.y
            and (math.abs(liveX - catalogEntry.x) > 1.5 or math.abs(liveY - catalogEntry.y) > 1.5))

    local vendorInfo = {
        npcID = npcID,
        name = unitName or catalogEntry.name or "Vendor",
        zone = (zoneMatchesCatalog and catalogEntry.zone) or liveZone or catalogEntry.zone or "Unknown Zone",
        subzone = effSubzone,
        locationNote = catalogEntry.locationNote,
        multiSpawn = catalogEntry.multiSpawn == true or nil,
        dynamicSpawn = isDynVendor or nil,
        lastPosSource = sourceTag or "nameplate",
        limitedSupply = catalogEntry.limitedSupply == true or nil,
        isFavorHub = catalogEntry.isFavorHub == true or nil,
        repFaction = catalogEntry.repFaction,
        repFactionID = catalogEntry.repFactionID,
        repNote = catalogEntry.repNote,
        currency = catalogEntry.currency,
        faction = catalogEntry.faction or playerFaction or "Neutral",
        mapID = liveMapID,
        x = (zoneMatchesCatalog and liveX) or catalogEntry.x,
        y = (zoneMatchesCatalog and liveY) or catalogEntry.y,
    }

    -- Always update dynamic multi-spawn position FIRST (so prevX/prevY diff detects coordinate change cleanly and invalidates all Matrix caches)
    if zoneMatchesCatalog and liveX and liveY and npcID then
        VRA:UpdateDynamicVendorPosition(npcID, liveMapID, liveX, liveY, vendorInfo.zone, effSubzone, sourceTag or "nameplate", vendorInfo.name)
    end
    RecordVendorSighting(vendorInfo, recipesList, sourceTag or "nameplate")

    -- ERR-085: Vendor recipe alerts trigger for ALL unlearned matching-profession recipes REGARDLESS of character level,
    -- current profession skill, reputation standing, or whether TradeSkill has been opened yet ("unscanned" -> actionable)!
    local playerName = C.GetPlayerName() or "Player"
    local playerProfs = GetPlayerAllProfessions()
    local missingToBuy = {}
    for _, rec in ipairs(recipesList) do
        local canonProf = NormalizeProfName(rec.prof)
        local hasProf = (canonProf ~= nil) and ((tonumber(playerProfs[canonProf]) or 0) >= 1)
        if hasProf and not IsConfirmedKnownOnActiveChar(playerName, rec) then
            local status = VRA:GetCharRecipeStatus(playerName, rec)
            if status ~= "known" then
                local locLabel = nil
                if tonumber(rec.itemID) and tonumber(rec.itemID) > 0 and C and type(C.GetOwnedItemLocation) == "function" then
                    local _, _, loc = C.GetOwnedItemLocation(playerName, tonumber(rec.itemID), nil)
                    locLabel = loc
                end
                if not locLabel then
                    TagUnknownRecipeForChar(playerName, rec, vendorInfo, false)
                    table.insert(missingToBuy, rec)
                end
            end
        end
    end

    if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
        pcall(function() VRA:RefreshRecipeMatrix() end)
    end

    -- Never alert to buy recipes that are already sitting in the player's Bags or Bank!
    if #missingToBuy == 0 then return end
    local isMuted, muteRec, matchedKey = IsVendorAlertMuted(vendorInfo)
    if isMuted then
        -- When player explicitly targets a muted vendor with matching unlearned recipes, offer non-intrusive Re-Enable prompt
        if sourceTag == "target" then
            local samples = {}
            for i = 1, math.min(3, #missingToBuy) do table.insert(samples, tostring(missingToBuy[i].name)) end
            VRA:ShowMutedReEnablePrompt({
                promptKey = "vendor:" .. tostring(GetVendorAlertKey(vendorInfo)),
                label = tostring(vendorInfo.name or "Vendor") .. (vendorInfo.zone and (" (" .. tostring(vendorInfo.zone) .. ")") or ""),
                muteRec = muteRec,
                matchedKey = matchedKey,
                entryKey = GetVendorAlertKey(vendorInfo),
                npcID = vendorInfo.npcID,
                zone = (matchedKey and string.sub(matchedKey, 1, 5) == "zone:") and vendorInfo.zone or nil,
                matchCount = #missingToBuy,
                sampleRecipes = samples,
                onReEnabled = function()
                    VRA:ShowAlert(vendorInfo, missingToBuy, unit)
                end,
            })
        end
        return
    end

    -- Per-NPC cooldown to avoid nameplate/hover/target spam
    local now = (type(time) == "function") and time() or 0
    local cdKey = npcID or string.lower(tostring(vendorInfo.name))
    local lastSeen = VRA.npcCooldowns[cdKey] or 0
    if (now - lastSeen) < VRA.COOLDOWN_SECONDS then return end

    VRA.npcCooldowns[cdKey] = now
    VRA:ShowAlert(vendorInfo, missingToBuy, unit)
end

-- Passive nameplate check with safe 0.25s retry if UnitName/GUID hasn't resolved on the first nameplate tick
function VRA:HandleNameplateUnitAdded(unitToken)
    if type(unitToken) ~= "string" or unitToken == "" then return end
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then return end
    local entry = ResolveVendorEntryForUnit(unitToken)
    if entry then
        VRA:CheckUnitVendor(unitToken, "nameplate")
        return
    end
    local rawName = nil
    if UnitName and UnitExists then
        local okEx, exists = pcall(UnitExists, unitToken)
        if okEx and exists then
            local okN, nm = pcall(UnitName, unitToken)
            if okN and type(nm) == "string" and not C.IsSecret(nm) then rawName = nm end
        end
    end
    local npcID = ExtractNPCID(unitToken)
    if (not npcID or not rawName or rawName == "" or rawName == UNKNOWNOBJECT or rawName == "Unknown")
        and C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.25, function()
            pcall(VRA.CheckUnitVendor, VRA, unitToken, "nameplate")
        end)
    end
end

-- Scan all currently visible nameplates in proximity (nil-safe; visual guidance only)
function VRA:ScanActiveNameplates()
    if not (C_NamePlate and type(C_NamePlate.GetNamePlates) == "function") then return 0 end
    local okN, plates = pcall(C_NamePlate.GetNamePlates)
    if not okN or type(plates) ~= "table" then return 0 end
    local scanned = 0
    for _, plate in ipairs(plates) do
        local u = (type(plate) == "table") and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)) or nil
        if type(u) == "string" and u ~= "" then
            scanned = scanned + 1
            pcall(VRA.HandleNameplateUnitAdded, VRA, u)
        end
    end
    return scanned
end

-- FU-125: Minimap Rare Vignette Scanner (C_VignetteInfo.GetVignettes / GetVignetteInfo / GetVignettePosition)
-- Extracts exact (vx, vy) map coordinates of Rare Spawn vendors like Pexmit (npcID 266901) the instant
-- their minimap star appears, snapping MapPins, Matrices & active Waypoints before the player even reaches them!
function VRA:ProcessVignetteGUID(vGUID, bestMapIDOpt)
    if not vGUID or (C and C.IsSecret and C.IsSecret(vGUID)) then return false end
    if not (C_VignetteInfo and type(C_VignetteInfo.GetVignetteInfo) == "function") then return false end
    local okI, info = pcall(C_VignetteInfo.GetVignetteInfo, vGUID)
    if not okI or type(info) ~= "table" or (C and C.IsSecret and C.IsSecret(info)) then return false end

    local objGUID = (not (C and C.IsSecret and C.IsSecret(info.objectGUID))) and info.objectGUID or nil
    local vName = (not (C and C.IsSecret and C.IsSecret(info.name)) and type(info.name) == "string") and C.SafeStr(info.name) or nil
    local npcID = nil
    if type(objGUID) == "string" and objGUID ~= "" then
        local idStr = string.match(objGUID, "^[^-]+%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)")
        npcID = idStr and tonumber(idStr) or nil
    end

    local catVendor = (npcID and type(VRA.VENDOR_RECIPES) == "table" and VRA.VENDOR_RECIPES[npcID]) or nil
    if not catVendor and vName and vName ~= "" and type(VRA.VENDOR_BY_NAME) == "table" then
        local byN = VRA.VENDOR_BY_NAME[string.lower(vName)]
        if type(byN) == "table" and type(byN.data) == "table" then
            catVendor = byN.data
            npcID = npcID or tonumber(byN.npcID)
        end
    end
    if not catVendor or not npcID then return false end
    if catVendor.limitedSupply == true and not IsLimitedSupplyVendorsAllowed() then return false end

    local _, playerFaction = NS:GetContextKeys()
    if catVendor.faction and catVendor.faction ~= "Neutral" and playerFaction and catVendor.faction ~= playerFaction then
        return false
    end

    local liveMapID, playerX, playerY, liveZone = GetCurrentZoneAndCoords()
    local uiMapID = tonumber(bestMapIDOpt) or tonumber(liveMapID)
    if (not uiMapID) and NS and NS.MapPins and type(NS.MapPins.ResolveZoneMapIDs) == "function" then
        uiMapID = tonumber(NS.MapPins:ResolveZoneMapIDs(catVendor.zone, nil))
    end

    local vx, vy = nil, nil
    if uiMapID and type(C_VignetteInfo.GetVignettePosition) == "function" then
        local okP, pos = pcall(C_VignetteInfo.GetVignettePosition, vGUID, uiMapID)
        if okP and pos and not (C and C.IsSecret and C.IsSecret(pos)) then
            local rx, ry = nil, nil
            if type(pos.GetXY) == "function" then
                local okXY, x1, y1 = pcall(pos.GetXY, pos)
                if okXY and not (C and C.IsSecret and C.IsSecret(x1)) and not (C and C.IsSecret and C.IsSecret(y1)) then
                    rx, ry = tonumber(x1), tonumber(y1)
                end
            end
            if rx == nil and type(pos) == "table" then
                if not (C and C.IsSecret and C.IsSecret(pos.x)) then rx = tonumber(pos.x) end
                if not (C and C.IsSecret and C.IsSecret(pos.y)) then ry = tonumber(pos.y) end
            end
            if rx and ry and rx > 0 and ry > 0 then
                if rx <= 1.001 and ry <= 1.001 then
                    vx = math.floor(rx * 1000 + 0.5) / 10
                    vy = math.floor(ry * 1000 + 0.5) / 10
                elseif rx <= 100 and ry <= 100 then
                    vx = math.floor(rx * 10 + 0.5) / 10
                    vy = math.floor(ry * 10 + 0.5) / 10
                end
            end
        end
    end

    local inVendorZone = (not liveZone or liveZone == "") or ZonesMatchForDynamicSpawn(catVendor.zone, liveZone)
    if (not vx or not vy) and inVendorZone and playerX and playerY then
        vx, vy = playerX, playerY
    end
    if not vx or not vy then return false end

    local liveSubzone = (inVendorZone and type(GetSubZoneText) == "function" and C.SafeStr(GetSubZoneText())) or ""
    local effSub = (type(liveSubzone) == "string" and liveSubzone ~= ""
        and string.lower(liveSubzone) ~= string.lower(tostring(catVendor.zone or "")))
        and liveSubzone
        or nil

    VRA:UpdateDynamicVendorPosition(npcID, uiMapID, vx, vy, catVendor.zone, effSub, "vignette", catVendor.name)

    -- Also evaluate unlearned matching-profession recipes for optional alert toast (when out of combat)
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then
        return true
    end
    local recipesList = NormalizeEntryRecipesList(catVendor)
    if #recipesList == 0 then return true end

    local vendorInfo = {
        npcID = npcID,
        name = catVendor.name,
        zone = catVendor.zone,
        subzone = effSub or catVendor.subzone,
        locationNote = catVendor.locationNote,
        multiSpawn = catVendor.multiSpawn == true or nil,
        dynamicSpawn = true,
        lastPosSource = "vignette",
        limitedSupply = catVendor.limitedSupply == true or nil,
        isFavorHub = catVendor.isFavorHub == true or nil,
        repFaction = catVendor.repFaction,
        repFactionID = catVendor.repFactionID,
        repNote = catVendor.repNote,
        currency = catVendor.currency,
        faction = catVendor.faction or playerFaction or "Neutral",
        mapID = uiMapID,
        x = vx,
        y = vy,
    }

    local playerName = C.GetPlayerName() or "Player"
    local playerProfs = GetPlayerAllProfessions()
    local missingToBuy = {}
    for _, rec in ipairs(recipesList) do
        local canonProf = NormalizeProfName(rec.prof)
        local hasProf = (canonProf ~= nil) and ((tonumber(playerProfs[canonProf]) or 0) >= 1)
        if hasProf and not IsConfirmedKnownOnActiveChar(playerName, rec) then
            local status = VRA:GetCharRecipeStatus(playerName, rec)
            if status ~= "known" then
                local locLabel = nil
                if tonumber(rec.itemID) and tonumber(rec.itemID) > 0 and C and type(C.GetOwnedItemLocation) == "function" then
                    local _, _, loc = C.GetOwnedItemLocation(playerName, tonumber(rec.itemID), nil)
                    locLabel = loc
                end
                if not locLabel then
                    TagUnknownRecipeForChar(playerName, rec, vendorInfo, false)
                    table.insert(missingToBuy, rec)
                end
            end
        end
    end

    if #missingToBuy > 0 and not (InCombatLockdown and InCombatLockdown()) and not IsVendorAlertMuted(vendorInfo) then
        local now = (type(time) == "function") and time() or 0
        local cdKey = npcID
        local lastSeen = VRA.npcCooldowns[cdKey] or 0
        if (now - lastSeen) >= VRA.COOLDOWN_SECONDS then
            VRA.npcCooldowns[cdKey] = now
            VRA:ShowAlert(vendorInfo, missingToBuy, nil)
        end
    end
    return true
end

function VRA:ScanActiveVignettes()
    if not (C_VignetteInfo and type(C_VignetteInfo.GetVignettes) == "function") then return 0 end
    local okV, list = pcall(C_VignetteInfo.GetVignettes)
    if not okV or type(list) ~= "table" or (C and C.IsSecret and C.IsSecret(list)) then return 0 end
    local matched = 0
    for i = 1, #list do
        local vGUID = list[i]
        if vGUID and VRA:ProcessVignetteGUID(vGUID) then
            matched = matched + 1
        end
    end
    return matched
end

-- 100% read-only passive merchant catalog audit on MERCHANT_SHOW.
-- Compares live npcID + merchant recipes against VRA.VENDORS_BY_FACTION and logs diffs to WOWEngineDB.VendorAuditLog.
function VRA:AuditOpenMerchantCatalog(npcID, vendorName, liveZone, liveMapID, liveX, liveY, liveRecipes)
    if type(liveRecipes) ~= "table" then return end
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.VendorAuditLog) ~= "table" then
        WOWEngineDB.VendorAuditLog = {}
    end

    -- Find matching vendor entry in VRA.VENDORS_BY_FACTION (by numeric npcID first, then lowercase name)
    local catVendor = nil
    local catFaction = nil
    local catKey = nil
    local vLow = type(vendorName) == "string" and string.lower(C.Trim(vendorName)) or nil
    for facKey, facTbl in pairs(VRA.VENDORS_BY_FACTION) do
        if type(facTbl) == "table" then
            if npcID and type(facTbl[npcID]) == "table" then
                catVendor, catFaction, catKey = facTbl[npcID], facKey, npcID
                break
            end
            if vLow and vLow ~= "" then
                for k, vData in pairs(facTbl) do
                    if type(vData) == "table" and type(vData.name) == "string" and string.lower(C.Trim(vData.name)) == vLow then
                        catVendor, catFaction, catKey = vData, facKey, k
                        break
                    end
                end
                if catVendor then break end
            end
        end
    end

    -- Ignore non-recipe merchants that are not in the recipe catalog
    if not catVendor and #liveRecipes == 0 then
        return
    end

    local logKey = tonumber(npcID) or ("name:" .. tostring(vLow or "unknown"))
    local liveSubzone = (type(GetSubZoneText) == "function" and C.SafeStr(GetSubZoneText())) or ""
    local nowTs = (type(time) == "function") and time() or 0
    local liveByKey = {}
    local compactLive = {}
    for _, r in ipairs(liveRecipes) do
        if type(r) == "table" and r.name then
            local _, sk = NormalizeRecipeKey(r.name)
            local rk = sk or string.lower(tostring(r.name))
            liveByKey[rk] = r
            table.insert(compactLive, {
                itemID = tonumber(r.itemID),
                name = r.name,
                prof = r.prof,
                reqSkill = tonumber(r.reqSkill),
                bop = r.bop == true or nil,
                currency = r.currency,
                standing = r.standing,
            })
        end
    end

    if not catVendor then
        WOWEngineDB.VendorAuditLog[logKey] = {
            status = "missing_vendor",
            timestamp = nowTs,
            npcID = tonumber(npcID),
            name = tostring(vendorName or "Merchant"),
            zone = tostring(liveZone or "Unknown"),
            subzone = (liveSubzone ~= "") and liveSubzone or nil,
            mapID = tonumber(liveMapID),
            x = liveX and (math.floor(liveX * 10 + 0.5) / 10) or nil,
            y = liveY and (math.floor(liveY * 10 + 0.5) / 10) or nil,
            liveRecipes = compactLive,
        }
        return
    end

    local catByKey = {}
    local missingRecipes = {}
    local extraRecipes = {}
    local mismatchedRecipes = {}
    local catList = type(catVendor.recipes) == "table" and catVendor.recipes or {}

    for _, cr in ipairs(catList) do
        if type(cr) == "table" and cr.name then
            local _, sk = NormalizeRecipeKey(cr.name)
            local rk = sk or string.lower(tostring(cr.name))
            catByKey[rk] = cr
            local lr = liveByKey[rk]
            if not lr then
                table.insert(missingRecipes, {
                    name = cr.name,
                    itemID = tonumber(cr.itemID),
                    prof = cr.prof,
                    reqSkill = tonumber(cr.reqSkill),
                })
            else
                local diffs = {}
                if tonumber(lr.itemID) and tonumber(cr.itemID) and tonumber(lr.itemID) ~= tonumber(cr.itemID) then
                    table.insert(diffs, string.format("itemID cat=%d live=%d", tonumber(cr.itemID), tonumber(lr.itemID)))
                elseif tonumber(lr.itemID) and not tonumber(cr.itemID) then
                    table.insert(diffs, string.format("discovered itemID=%d", tonumber(lr.itemID)))
                end
                if lr.prof and cr.prof and string.lower(tostring(lr.prof)) ~= string.lower(tostring(cr.prof)) then
                    table.insert(diffs, string.format("prof cat=%s live=%s", tostring(cr.prof), tostring(lr.prof)))
                end
                if tonumber(lr.reqSkill) and tonumber(cr.reqSkill) and tonumber(lr.reqSkill) ~= tonumber(cr.reqSkill) then
                    table.insert(diffs, string.format("reqSkill cat=%d live=%d", tonumber(cr.reqSkill), tonumber(lr.reqSkill)))
                end
                if (lr.bop == true) ~= (cr.bop == true) then
                    table.insert(diffs, string.format("bop cat=%s live=%s", tostring(cr.bop == true), tostring(lr.bop == true)))
                end
                if #diffs > 0 then
                    table.insert(mismatchedRecipes, {
                        name = lr.name,
                        itemID = tonumber(lr.itemID),
                        diffs = table.concat(diffs, "; "),
                    })
                end
            end
        end
    end

    for rk, lr in pairs(liveByKey) do
        if not catByKey[rk] then
            table.insert(extraRecipes, {
                name = lr.name,
                itemID = tonumber(lr.itemID),
                prof = lr.prof,
                reqSkill = tonumber(lr.reqSkill),
                bop = lr.bop == true or nil,
            })
        end
    end

    local discoveredNpcID = (catVendor.npcID == nil and tonumber(npcID) ~= nil)
    local isZeroStock = (#compactLive == 0)
    local hasDiff = (#missingRecipes > 0 or #extraRecipes > 0 or #mismatchedRecipes > 0 or discoveredNpcID or isZeroStock)
    local prevEntry = WOWEngineDB.VendorAuditLog[logKey]
    local lastZeroStockTs = isZeroStock and nowTs or (type(prevEntry) == "table" and tonumber(prevEntry.lastZeroStock) or nil)
    if hasDiff or #compactLive > 0 then
        WOWEngineDB.VendorAuditLog[logKey] = {
            status = isZeroStock and "zero_stock_observed" or (hasDiff and "diff_detected" or "verified_match"),
            timestamp = nowTs,
            lastZeroStock = lastZeroStockTs,
            npcID = tonumber(npcID),
            catalogKey = tostring(catKey),
            catalogFaction = tostring(catFaction or ""),
            name = tostring(vendorName or catVendor.name or "Merchant"),
            zone = tostring(liveZone or catVendor.zone or "Unknown"),
            subzone = (liveSubzone ~= "") and liveSubzone or catVendor.subzone,
            locationNote = catVendor.locationNote,
            mapID = tonumber(liveMapID),
            x = liveX and (math.floor(liveX * 10 + 0.5) / 10) or nil,
            y = liveY and (math.floor(liveY * 10 + 0.5) / 10) or nil,
            discoveredNpcID = discoveredNpcID or nil,
            liveRecipes = compactLive,
            missingRecipes = (#missingRecipes > 0) and missingRecipes or nil,
            extraRecipes = (#extraRecipes > 0) and extraRecipes or nil,
            mismatchedRecipes = (#mismatchedRecipes > 0) and mismatchedRecipes or nil,
        }
    end
end

-- Live scan of open merchant inventory on MERCHANT_SHOW (detects ANY vendor recipe via tooltip "Already known")
function VRA:ScanOpenMerchant()
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then return end
    if not GetMerchantNumItems then return end

    local okNum, numItems = pcall(GetMerchantNumItems)
    if not okNum or type(numItems) ~= "number" or numItems <= 0 then return end

    local unit = (UnitExists and UnitExists("npc")) and "npc" or "target"
    local npcID = ExtractNPCID(unit)

    local playerName = C.GetPlayerName() or "Player"
    local _, playerFaction = NS:GetContextKeys()
    local playerProfs = GetPlayerAllProfessions()
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    local allVendorRecipes = {}
    local unlearned = {}
    local seenNames = {}

    for i = 1, numItems do
        local itemName = nil
        local numAvail = -1
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
            local okM, info = pcall(C_MerchantFrame.GetItemInfo, i)
            if okM and type(info) == "table" then
                itemName = info.name
                if type(info.numAvailable) == "number" then numAvail = info.numAvailable end
            end
        elseif GetMerchantItemInfo then
            local okM, n, _, _, _, avail = pcall(GetMerchantItemInfo, i)
            if okM then
                itemName = n
                if type(avail) == "number" then numAvail = avail end
            end
        end

        local link = GetMerchantItemLink and select(2, pcall(GetMerchantItemLink, i)) or nil
        if not itemName and link then
            itemName = C.ExtractItemName(link)
        end

        if itemName and not C.IsSecret(itemName) then
            local isRecipe = IsRecipeItemName(itemName)
            if not isRecipe and link then
                local _, instType, _, _, _, classID = C.GetItemInfoInstant(link)
                if classID == recipeClassID or instType == "Recipe" then
                    isRecipe = true
                end
            end

            if isRecipe then
                local alreadyKnown, reqProf, reqSkill, tipBoP, tipStanding, tipRepFaction = InspectMerchantSlotTooltip(i)
                local liveCurrency = InspectMerchantSlotCurrency(i)
                local itemID = link and C.ExtractItemID(link) or nil
                local rk = NormalizeRecipeKey(itemName)
                local catMeta = (itemID and VRA.RECIPE_META_BY_ITEM_ID and VRA.RECIPE_META_BY_ITEM_ID[itemID])
                    or (rk and VRA.RECIPE_META_BY_KEY and VRA.RECIPE_META_BY_KEY[rk]) or nil
                local spellID = catMeta and tonumber(catMeta.spellID) or nil
                reqProf = NormalizeProfName(reqProf or (catMeta and catMeta.prof)) or nil
                if not reqProf then
                    local lowItem = string.lower(tostring(itemName or ""))
                    if string.find(lowItem, "^plans:") then reqProf = "Blacksmithing"
                    elseif string.find(lowItem, "^formula:") then reqProf = "Enchanting"
                    elseif string.find(lowItem, "^schematic:") then reqProf = "Engineering"
                    elseif string.find(lowItem, "^manual:") or string.find(lowItem, "first aid") then reqProf = "First Aid"
                    elseif string.find(lowItem, "cookbook") then reqProf = "Cooking"
                    elseif string.find(lowItem, "expert fishing") then reqProf = "Fishing"
                    end
                end
                reqSkill = tonumber(reqSkill) or (catMeta and tonumber(catMeta.reqSkill)) or nil
                local isBoP = (tipBoP == true) or (catMeta and catMeta.bop == true) or false
                local effCurrency = liveCurrency or (catMeta and catMeta.currency) or nil
                local effStanding = tipStanding or (catMeta and catMeta.standing) or nil
                local effRepFaction = tipRepFaction or (catMeta and catMeta.repFaction) or nil
                local effRepFactionID = (catMeta and tonumber(catMeta.repFactionID)) or nil
                local effRepNote = (effRepFaction and effStanding) and (tostring(effRepFaction) .. " - " .. tostring(effStanding))
                    or (catMeta and catMeta.repNote) or nil

                local recObj = {
                    name = itemName,
                    itemID = itemID,
                    spellID = spellID,
                    prof = reqProf,
                    reqSkill = reqSkill,
                    bop = isBoP,
                    currency = effCurrency,
                    standing = effStanding,
                    repFaction = effRepFaction,
                    repFactionID = effRepFactionID,
                    repNote = effRepNote,
                    event = catMeta and catMeta.event or nil,
                    eventNote = catMeta and catMeta.eventNote or nil,
                }
                table.insert(allVendorRecipes, recObj)
                if alreadyKnown or IsConfirmedKnownOnActiveChar(playerName, recObj) then
                    RecordLearnedRecipeName(itemName, playerName, spellID, itemID)
                elseif not IsRecipeLearnedForChar(playerName, recObj) then
                    local matchesProf = (reqProf ~= nil) and ((tonumber(playerProfs[reqProf]) or 0) >= 1)
                    if matchesProf and not seenNames[itemName] then
                        seenNames[itemName] = true
                        local locLabel = nil
                        if tonumber(itemID) and tonumber(itemID) > 0 and C and type(C.GetOwnedItemLocation) == "function" then
                            local _, _, loc = C.GetOwnedItemLocation(playerName, tonumber(itemID), nil)
                            locLabel = loc
                        end
                        if locLabel then
                            recObj.ownedLoc = locLabel
                        elseif numAvail ~= 0 then
                            table.insert(unlearned, recObj)
                        end
                    end
                end
            end
        end
    end

    local liveMapID, liveX, liveY, liveZone = GetCurrentZoneAndCoords()
    local liveSubzone = (type(GetSubZoneText) == "function" and C.SafeStr(GetSubZoneText())) or ""
    if type(GetRealZoneText) == "function" then
        local rz = C.SafeStr(GetRealZoneText())
        if type(rz) == "string" and rz ~= "" then
            liveZone = rz
        end
    end
    -- ERR-063: Canonicalize WoW: Forever custom-zone uiMapIDs so subzone strings never fragment sightings
    if liveMapID == 2521 then
        liveZone = "Zephras Isle"
    elseif liveMapID == 2548 then
        liveZone = "Riverglades"
    end
    local catMatch = (npcID and VRA.VENDOR_RECIPES[npcID]) or nil
    local vendorName = (UnitName and UnitExists and UnitExists(unit) and C.SafeStr(UnitName(unit)))
        or (catMatch and catMatch.name)
        or "Merchant"
    if not catMatch and type(vendorName) == "string" and type(VRA.VENDOR_BY_NAME) == "table" then
        local byN = VRA.VENDOR_BY_NAME[string.lower(vendorName)]
        if type(byN) == "table" and type(byN.data) == "table" then
            catMatch = byN.data
        end
    end

    -- Passive read-only verification against static catalog (logs missing/extra/mismatched recipes into WOWEngineDB.VendorAuditLog)
    pcall(VRA.AuditOpenMerchantCatalog, VRA, npcID, vendorName, liveZone, liveMapID, liveX, liveY, allVendorRecipes)

    local effSubzone = (type(liveSubzone) == "string" and liveSubzone ~= "") and liveSubzone
        or (catMatch and catMatch.subzone) or nil

    local vendorInfo = {
        npcID = npcID,
        name = vendorName,
        zone = liveZone,
        subzone = effSubzone,
        locationNote = catMatch and catMatch.locationNote or nil,
        multiSpawn = (catMatch and catMatch.multiSpawn == true) or nil,
        dynamicSpawn = (catMatch and (catMatch.multiSpawn == true
            or (liveX and liveY and catMatch.x and catMatch.y
                and (math.abs(liveX - catMatch.x) > 1.5 or math.abs(liveY - catMatch.y) > 1.5)))) or nil,
        lastPosSource = "merchant",
        isFavorHub = (catMatch and catMatch.isFavorHub == true) or nil,
        repFaction = catMatch and catMatch.repFaction or nil,
        repFactionID = catMatch and catMatch.repFactionID or nil,
        repNote = catMatch and catMatch.repNote or nil,
        currency = catMatch and catMatch.currency or nil,
        faction = (catMatch and catMatch.faction) or playerFaction or "Neutral",
        mapID = liveMapID,
        x = liveX,
        y = liveY,
    }

    if #allVendorRecipes > 0 or catMatch ~= nil then
        if npcID and liveX and liveY and catMatch then
            VRA:UpdateDynamicVendorPosition(npcID, liveMapID, liveX, liveY, liveZone, effSubzone, "merchant", vendorName)
        end
        RecordVendorSighting(vendorInfo, allVendorRecipes, "merchant")
        VRA:InvalidateZoneDataCache()

        -- ERR-024: Prune stale or already-known unknownRecipesByChar tags for this vendor against live merchant stock
        local liveKeySet = {}
        local liveIDSet = {}
        for _, lr in ipairs(allVendorRecipes) do
            if type(lr) == "table" then
                local lfk, lsk = NormalizeRecipeKey(lr.name)
                if lfk then liveKeySet[lfk] = true end
                if lsk and lsk ~= "" then liveKeySet[lsk] = true end
                if tonumber(lr.itemID) then liveIDSet[tonumber(lr.itemID)] = true end
            end
        end
        if type(WOWEngineDB) == "table" and type(WOWEngineDB.unknownRecipesByChar) == "table" then
            local charKey = C and C.GetPlayerName and C.GetPlayerName() or playerName
            local charUnk = WOWEngineDB.unknownRecipesByChar[charKey]
            local lowV = string.lower(tostring(vendorName or ""))
            if type(charUnk) == "table" then
                for uKey, uRec in pairs(charUnk) do
                    if type(uRec) == "table" then
                        local sameVendor = (npcID and tonumber(uRec.npcID) == npcID)
                            or (lowV ~= "" and string.lower(tostring(uRec.vendorName or "")) == lowV)
                        if sameVendor then
                            local ufk, usk = NormalizeRecipeKey(uRec.name)
                            local uid = tonumber(uRec.itemID)
                            local stillSold = (uid and liveIDSet[uid]) or (ufk and liveKeySet[ufk]) or (usk and liveKeySet[usk])
                            if not stillSold or IsConfirmedKnownOnActiveChar(playerName, uRec) then
                                charUnk[uKey] = nil
                            end
                        end
                    end
                end
            end
        end

        for _, rec in ipairs(unlearned) do
            TagUnknownRecipeForChar(playerName, rec, vendorInfo, true)
        end
        if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
            pcall(function() VRA:RefreshRecipeMatrix() end)
        end
        if NS.ProfessionMatrices and NS.ProfessionMatrices.masterFrame and NS.ProfessionMatrices.masterFrame:IsShown() then
            pcall(function() NS.ProfessionMatrices:RefreshMasterMatrix() end)
        end
        if NS.MapPins and type(NS.MapPins.RebuildAndRefreshAll) == "function" then
            pcall(NS.MapPins.RebuildAndRefreshAll, NS.MapPins)
        end
    end

    if #unlearned == 0 then
        -- ERR-024: Dismiss any stale proximity/target alert card for this vendor when live MERCHANT_SHOW confirms 0 unlearned recipes
        if type(VRA.activeAlerts) == "table" and #VRA.activeAlerts > 0 then
            local vKey = GetVendorAlertKey(vendorInfo)
            local lowV = string.lower(tostring(vendorName or ""))
            local kept = {}
            local removed = false
            for _, al in ipairs(VRA.activeAlerts) do
                local vd = type(al) == "table" and al.vendorData or nil
                local match = (type(al) == "table" and al.key == vKey)
                    or (type(vd) == "table" and npcID and tonumber(vd.npcID) == npcID)
                    or (type(vd) == "table" and lowV ~= "" and string.lower(tostring(vd.name or "")) == lowV)
                if match then
                    removed = true
                else
                    table.insert(kept, al)
                end
            end
            if removed then
                VRA.activeAlerts = kept
                RenderTopActiveAlert(false)
            end
        end
        VRA:CheckAndClearCompletedVendorPin(vendorInfo, 0)
        return
    end
    local isMuted, muteRec, matchedKey = IsVendorAlertMuted(vendorInfo)
    if isMuted then
        local samples = {}
        for i = 1, math.min(3, #unlearned) do table.insert(samples, tostring(unlearned[i].name)) end
        VRA:ShowMutedReEnablePrompt({
            promptKey = "merchant:" .. tostring(GetVendorAlertKey(vendorInfo)),
            label = tostring(vendorInfo.name or "Vendor") .. (vendorInfo.zone and (" (" .. tostring(vendorInfo.zone) .. ")") or ""),
            muteRec = muteRec,
            matchedKey = matchedKey,
            entryKey = GetVendorAlertKey(vendorInfo),
            npcID = vendorInfo.npcID,
            zone = (matchedKey and string.sub(matchedKey, 1, 5) == "zone:") and vendorInfo.zone or nil,
            matchCount = #unlearned,
            sampleRecipes = samples,
            onReEnabled = function()
                VRA:ShowAlert(vendorInfo, unlearned, unit)
            end,
        })
        return
    end

    local now = (type(time) == "function") and time() or 0
    if npcID then VRA.npcCooldowns[npcID] = now end

    VRA:ShowAlert(vendorInfo, unlearned, unit)
end

-- ============================================================
-- ZONE-BY-CHARACTER UNLEARNED RECIPE MATRIX (PHASE BAR-GRAPH STYLE)
-- ============================================================

local MATRIX_CLASS_COLORS = {
    WARRIOR     = "ffc79c6e", PALADIN     = "fff58cba", HUNTER      = "ffabd473",
    ROGUE       = "fffff569", PRIEST      = "ffffffff", DEATHKNIGHT = "ffc41f3b",
    SHAMAN      = "ff0070de", MAGE        = "ff69ccf0", WARLOCK     = "ff9482c9",
    MONK        = "ff00ff96", DRUID       = "ffff7d0a", DEMONHUNTER = "ffa330c9",
    EVOKER      = "ff33937f",
}

local function GetMatrixClassHex(classToken)
    local tok = string.upper(tostring(classToken or ""))
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[tok] then
        local c = RAID_CLASS_COLORS[tok]
        if c.colorStr then return c.colorStr end
        return string.format("ff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
    end
    return MATRIX_CLASS_COLORS[tok] or "ffffd100"
end

local function GetVendorMatrixThemeSpec()
    if NS and NS.Theme and type(NS.Theme.GetCurrent) == "function" then
        local spec = NS.Theme:GetCurrent()
        if type(spec) == "table" then return spec end
    end
    return {
        stripBgColor = { 0.05, 0.14, 0.30, 0.98 },
        rowEvenColor = { 0.04, 0.10, 0.21, 0.58 },
        rowOddColor  = { 0.04, 0.10, 0.21, 0.32 },
    }
end

FitMatrixButtonText = function(btn, label, padX, autoResize, minW, maxW)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    padX = math.max(8, tonumber(padX) or 10)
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
    fs:SetPoint("LEFT", btn, "LEFT", padX, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -padX, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end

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
        local targetW = math.ceil(sw + (padX * 2) + 4)
        if type(minW) == "number" and targetW < minW then targetW = minW end
        if type(maxW) == "number" and targetW > maxW then targetW = maxW end
        btn:SetWidth(targetW)
    elseif type(btn.GetWidth) == "function" and btn._weOrigFontPath and type(fs.SetFont) == "function" then
        local okBW, bw = pcall(btn.GetWidth, btn)
        local innerW = (okBW and type(bw) == "number") and (bw - (padX * 2)) or 0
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

-- Anchor GameTooltip cleanly outside the Recipe Matrix frame so it never covers adjacent headers or bars
local function AnchorMatrixTooltipOutside(owner)
    if not GameTooltip or not owner then return end
    local mf = VRA.matrixFrame
    if mf and type(mf.GetRight) == "function" and type(mf.GetLeft) == "function" and UIParent and type(UIParent.GetWidth) == "function" then
        local okR, mRight = pcall(mf.GetRight, mf)
        local okW, uiW = pcall(UIParent.GetWidth, UIParent)
        local okS, mScale = pcall(mf.GetEffectiveScale, mf)
        local okUS, uScale = pcall(UIParent.GetEffectiveScale, UIParent)
        local scaleRatio = (okS and okUS and type(mScale) == "number" and type(uScale) == "number" and uScale > 0) and (mScale / uScale) or 1
        local rightPx = (okR and type(mRight) == "number") and (mRight * scaleRatio) or nil
        local screenW = (okW and type(uiW) == "number") and uiW or nil

        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        if rightPx and screenW and (rightPx + 310) <= screenW then
            GameTooltip:SetPoint("TOPLEFT", mf, "TOPRIGHT", 8, -4)
        else
            GameTooltip:SetPoint("TOPRIGHT", mf, "TOPLEFT", -8, -4)
        end
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT", 12, 0)
end

local function CreateRecipeMatrixBar(parent, width, height)
    local bar = CreateFrame("Button", nil, parent)
    bar:SetSize(width, height)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    if bg.SetColorTexture then bg:SetColorTexture(0.03, 0.07, 0.15, 0.94) end
    bar.bg = bg

    local border = bar:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    if border.SetColorTexture then border:SetColorTexture(0.28, 0.45, 0.72, 0.45) end
    bar.border = border

    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    bar.fill = fill

    local txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", bar, "LEFT", 4, 0)
    txt:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    txt:SetJustifyH("CENTER")
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    if txt.SetMaxLines then txt:SetMaxLines(1) end
    bar.txt = txt
    bar.fullW = width - 2

    bar:SetScript("OnEnter", function(self)
        if self.border and self.border.SetColorTexture then
            self.border:SetColorTexture(0.95, 0.78, 0.18, 0.95)
        end
        if not GameTooltip or type(self.cellData) ~= "table" then return end
        local d = self.cellData
        AnchorMatrixTooltipOutside(self)
        GameTooltip:ClearLines()
        local locTitle = d.displayLocation or d.zoneName or "?"
        GameTooltip:AddLine(string.format("|cff00aeff%s|r — |cffffd100%s|r", tostring(d.charName or "?"), tostring(locTitle)))
        if (tonumber(d.total) or 0) <= 0 then
            GameTooltip:AddLine("No matching profession recipes at this location.", 0.78, 0.82, 0.88)
        else
            local unSc = tonumber(d.unscanned) or 0
            local ownedCnt = tonumber(d.ownedUnlearned) or 0
            local statusParts = {
                string.format("Learned: |cff00ff00%d/%d|r", tonumber(d.known) or 0, tonumber(d.total) or 0),
                string.format("Missing: |cffffd100%d|r", tonumber(d.unlearned) or 0),
            }
            if ownedCnt > 0 then
                table.insert(statusParts, string.format("Owned (Bag/Bank): |cff33dddd%d|r", ownedCnt))
            end
            if unSc > 0 then
                table.insert(statusParts, string.format("Unscanned: |cffaaaaaa%d|r", unSc))
            end
            GameTooltip:AddLine(table.concat(statusParts, "  |  "), 1, 1, 1)

            if type(d.ownedList) == "table" and #d.ownedList > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Already Owned in Bag/Bank (Unlearned):", 0.2, 0.88, 0.90)
                for i = 1, math.min(8, #d.ownedList) do
                    local o = d.ownedList[i]
                    if type(o) == "table" and type(o.rec) == "table" then
                        local note = VRA:FormatRecipeSkillNote(d.charName, o.rec, d.charProfs, o.locLabel)
                        GameTooltip:AddLine(string.format("  |cff33dddd•|r %s — %s", tostring(o.rec.name or "?"), tostring(note or "")), 0.75, 0.96, 1.0)
                    end
                end
            end

            if type(d.unlearnedList) == "table" and #d.unlearnedList > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Missing Unlearned Recipes (To Acquire):", 1.0, 0.82, 0.1)
                for i = 1, math.min(10, #d.unlearnedList) do
                    local item = d.unlearnedList[i]
                    if type(item) == "table" then
                        local srcTag = item.sighted and "|cff00ff00[Sighted]|r " or "|cffaaaaaa[Catalog]|r "
                        local skillNote = VRA:FormatRecipeSkillNote(d.charName, item, d.charProfs, nil)
                        local skillPart = (skillNote ~= "") and (" |cff00aeff[" .. skillNote .. "]|r") or ""
                        local repBadge = VRA:FormatRecipeReputationBadge(item, nil, d.charName)
                        local repPart = ""
                        if repBadge ~= "" then
                            repPart = " " .. repBadge
                            if type(item.currency) == "string" and item.currency ~= "" then
                                repPart = repPart .. " |cffffd100[" .. item.currency .. "]|r"
                            end
                        else
                            local repCur = item.repNote or item.currency
                            repPart = (type(repCur) == "string" and repCur ~= "") and (" |cffff9900[" .. repCur .. "]|r") or ""
                        end
                        local bopPart = (item.bop == true) and " |cffff4444[BoP]|r" or ""
                        local limPart = (item.limitedStock == true) and " |cffff9933[Limited Stock]|r" or ""
                        local evPart = (type(item.event) == "string" and item.event ~= "") and (" |cffff77ff[Event: " .. item.event .. "]|r") or ""
                        local bookPart = (item.isBook == true) and " |cff33dddd[Book]|r" or ""
                        local locPart = VRA:FormatLocationLabel(item.subzone, item.zone or d.zoneName, item.x, item.y)
                        local locStr = item.vendorName and (" (" .. tostring(item.vendorName) .. " — " .. locPart .. ")") or (" (" .. locPart .. ")")
                        GameTooltip:AddLine(string.format("  %s%s%s%s%s%s%s%s%s", srcTag, tostring(item.name or "?"), bookPart, bopPart, limPart, evPart, skillPart, repPart, locStr), 1, 0.95, 0.75)
                    end
                end
                if #d.unlearnedList > 10 then
                    GameTooltip:AddLine(string.format("  ...and %d more", #d.unlearnedList - 10), 0.7, 0.7, 0.7)
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Click to pin vendor on map (visual guidance).", 0.25, 0.95, 0.45)
            elseif ownedCnt > 0 and unSc == 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("No vendor purchases needed — all unlearned recipes are already in Bag/Bank!", 0.25, 0.95, 0.65)
            elseif unSc > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Not yet verified for this character (not assumed unknown).", 0.75, 0.82, 0.95)
                GameTooltip:AddLine("Open this alt's profession window or sync Altoholic/Mastercraft.", 0.65, 0.65, 0.65)
            else
                GameTooltip:AddLine("All matching recipes in this zone are learned!", 0.2, 1.0, 0.35)
                if type(d.knownList) == "table" and #d.knownList > 0 then
                    for i = 1, math.min(6, #d.knownList) do
                        local item = d.knownList[i]
                        if type(item) == "table" then
                            local vLoc = item.vendorName and (" (" .. tostring(item.vendorName) .. ")") or ""
                            GameTooltip:AddLine(string.format("  |cff00ff00[Known]|r %s%s", tostring(item.name or ""), vLoc), 0.72, 0.96, 0.72)
                        end
                    end
                    if #d.knownList > 6 then
                        GameTooltip:AddLine(string.format("  ...and %d more known", #d.knownList - 6), 0.65, 0.85, 0.65)
                    end
                end
            end
        end
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function(self)
        if self.border and self.border.SetColorTexture then
            self.border:SetColorTexture(0.28, 0.45, 0.72, 0.45)
        end
        if GameTooltip then GameTooltip:Hide() end
    end)
    bar:SetScript("OnClick", function(self)
        local d = self.cellData
        if type(d) == "table" and type(d.pinVendor) == "table" then
            local v = d.pinVendor
            local firstRec = (type(d.unlearnedList) == "table" and d.unlearnedList[1] and d.unlearnedList[1].name) or nil
            if NS.WaveTracker and type(NS.WaveTracker.LocateAndPinTarget) == "function" then
                NS.WaveTracker:LocateAndPinTarget({
                    npc = v.name or "Vendor",
                    npcID = v.npcID,
                    entryKey = GetVendorAlertKey(v),
                    zone = v.zone or d.zoneName,
                    subzone = v.subzone or d.subzone,
                    x = v.x,
                    y = v.y,
                    mapID = v.mapID,
                    sourceType = "Vendor",
                    recipeName = firstRec,
                })
            elseif NS.WaveTracker and NS.WaveTracker.PlaceMapPin then
                NS.WaveTracker:PlaceMapPin(v.mapID, v.x, v.y, v.zone or d.zoneName,
                    tostring(v.name or "Vendor") .. " (Unlearned Recipes)",
                    "|cffffd100" .. tostring(v.name or "Vendor") .. "|r", {
                        kind = "vendor",
                        npcID = v.npcID,
                        npcName = v.name,
                        entryKey = GetVendorAlertKey(v),
                        recipeName = firstRec,
                    })
            end
        end
    end)
    return bar
end

local function UpdateRecipeMatrixBar(bar, cellData)
    bar.cellData = cellData
    if type(cellData) ~= "table" or (tonumber(cellData.total) or 0) <= 0 then
        bar.fill:Hide()
        bar.txt:SetText("|cff666666--|r")
        return
    end
    local total = tonumber(cellData.total) or 1
    local unlearned = tonumber(cellData.unlearned) or 0
    local ownedUnlearned = tonumber(cellData.ownedUnlearned) or 0
    local unscanned = tonumber(cellData.unscanned) or 0
    local known = tonumber(cellData.known) or 0
    local verifiedTotal = known + unlearned + ownedUnlearned
    local pct = (verifiedTotal > 0) and math.floor(((known / verifiedTotal) * 100) + 0.5) or 0
    bar.fill:Show()

    if unlearned == 0 and ownedUnlearned == 0 and unscanned == 0 then
        bar.fill:SetWidth(bar.fullW)
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
        bar.txt:SetText("|cffffffff0 left|r")
    elseif unlearned == 0 and ownedUnlearned > 0 then
        bar.fill:SetWidth(bar.fullW)
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.56, 0.62, 0.92) end
        bar.txt:SetText(string.format("|cffffffffOwned (%d)|r", ownedUnlearned))
    elseif unlearned == 0 and unscanned > 0 then
        bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 100) * 0.25)))
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.24, 0.30, 0.42, 0.85) end
        bar.txt:SetText(string.format("|cffccccccScan (%d)|r", unscanned))
    else
        local barFrac = math.max(0.18, math.min(1.0, unlearned / math.max(1, total)))
        bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 100) * barFrac)))
        if unlearned <= 2 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
        else
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.48, 0.80, 0.90) end
        end
        if ownedUnlearned > 0 then
            bar.txt:SetText(string.format("|cffffffff%d unk +%d bag|r", unlearned, ownedUnlearned))
        else
            bar.txt:SetText(string.format("|cffffffff%d unk (%d%%)|r", unlearned, pct))
        end
    end
end

-- Aggregate all town/zone recipe records from curated catalog + proximity/merchant sightings + per-char tagged unknowns
-- Memoization cache for VRA:BuildZoneRecipeData (invalidated only on sighting/faction/recipe change)
VRA._catalogVersion = VRA._catalogVersion or 1
VRA._zoneDataCache = VRA._zoneDataCache or {}

function VRA:InvalidateZoneDataCache()
    VRA._catalogVersion = (VRA._catalogVersion or 0) + 1
    VRA._zoneDataCache = {}
    VRA:InvalidateRecipeStatusCache()
    if NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.InvalidateCatalogCaches) == "function" then
        pcall(NS.ProfessionMatrices.InvalidateCatalogCaches, NS.ProfessionMatrices)
    end
end

-- Groups Major Cities by city and Non-Capital zones by Town/Subzone — Zone so every town/outpost appears cleanly.
function VRA:BuildZoneRecipeData(onlySighted)
    local _, playerFaction = NS:GetContextKeys()
    local _, _, _, liveZone = GetCurrentZoneAndCoords()
    local liveSub = (type(GetSubZoneText) == "function" and C.SafeStr(GetSubZoneText())) or ""
    local cacheKey = tostring(playerFaction or "") .. "::" .. (onlySighted and "1" or "0") .. "::" .. (IsLimitedSupplyVendorsAllowed() and "L1" or "L0")
        .. "::" .. tostring(liveZone or "") .. "::" .. tostring(liveSub or "")
        .. "::" .. tostring(VRA._catalogVersion or 1)
    if type(VRA._zoneDataCache) == "table" and type(VRA._zoneDataCache[cacheKey]) == "table" then
        return VRA._zoneDataCache[cacheKey]
    end
    local zonesMap = {}

    local function ensureZone(zName, subzName)
        local cleanZ = (type(zName) == "string" and zName ~= "") and zName or "Unknown Zone"
        if string.lower(cleanZ) == "stormwind city" then cleanZ = "Stormwind" end
        local isCity = VRA:IsMajorCityZone(cleanZ)
        local cleanSub = (not isCity and type(subzName) == "string" and subzName ~= "" and string.lower(subzName) ~= string.lower(cleanZ))
            and subzName or nil
        local bucketKey = cleanSub and (string.lower(cleanZ) .. "::" .. string.lower(cleanSub)) or string.lower(cleanZ)
        if not zonesMap[bucketKey] then
            zonesMap[bucketKey] = {
                bucketKey = bucketKey,
                zone = cleanZ,
                subzone = cleanSub,
                isMajorCity = isCity,
                displayLocation = cleanSub and (cleanSub .. " — " .. cleanZ) or cleanZ,
                vendors = {},
                recipes = {},
                recipeOrder = {},
                bookCount = 0,
                hasSighted = false,
            }
        end
        return zonesMap[bucketKey]
    end

    local function ingestVendor(vData, npcID, isSighted)
        if type(vData) ~= "table" then return end
        local effNpcID = tonumber(npcID) or tonumber(vData.npcID)
        local catVendor = (effNpcID and type(VRA.VENDOR_RECIPES) == "table") and VRA.VENDOR_RECIPES[effNpcID] or nil
        if not catVendor and type(vData.name) == "string" and vData.name ~= "" and type(VRA.VENDOR_BY_NAME) == "table" then
            local byN = VRA.VENDOR_BY_NAME[string.lower(vData.name)]
            if type(byN) == "table" and type(byN.data) == "table" then
                catVendor = byN.data
                effNpcID = effNpcID or tonumber(byN.npcID)
            end
        end
        local effFaction = vData.faction or (catVendor and catVendor.faction) or "Neutral"
        if effFaction ~= "Neutral" and playerFaction and effFaction ~= playerFaction then
            return
        end
        local isLimSup = (vData.limitedSupply == true) or (catVendor and catVendor.limitedSupply == true)
        if isLimSup and not IsLimitedSupplyVendorsAllowed() then
            return
        end
        local recs = NormalizeEntryRecipesList(vData)
        if #recs == 0 then return end
        local effZone = (catVendor and type(catVendor.zone) == "string" and catVendor.zone ~= "") and catVendor.zone or vData.zone
        local effSubzone = (type(vData.subzone) == "string" and vData.subzone ~= "" and vData.subzone)
            or (catVendor and type(catVendor.subzone) == "string" and catVendor.subzone ~= "" and catVendor.subzone)
            or nil
        local zObj = ensureZone(effZone, effSubzone)
        if isSighted then zObj.hasSighted = true end
        local vName = tostring((catVendor and catVendor.name) or vData.name or "Vendor")
        local effX = tonumber(vData.x) or (catVendor and tonumber(catVendor.x)) or nil
        local effY = tonumber(vData.y) or (catVendor and tonumber(catVendor.y)) or nil
        local effMapID = tonumber(vData.mapID) or (catVendor and tonumber(catVendor.mapID)) or nil
        local isDynSpawn = (vData.dynamicSpawn == true) or nil
        local prevV = zObj.vendors[vName]
        zObj.vendors[vName] = {
            npcID = effNpcID or (prevV and prevV.npcID) or nil,
            name = vName,
            zone = zObj.zone,
            subzone = effSubzone or zObj.subzone or (prevV and prevV.subzone) or nil,
            faction = effFaction,
            mapID = effMapID or (prevV and prevV.mapID) or nil,
            x = effX or (prevV and prevV.x) or nil,
            y = effY or (prevV and prevV.y) or nil,
            dynamicSpawn = (isDynSpawn or (prevV and prevV.dynamicSpawn)) or nil,
            sighted = (isSighted or (prevV and prevV.sighted)) and true or false,
        }
        local npcLow = string.lower(vName)
        for _, rec in ipairs(recs) do
            if type(rec) == "table" and rec.name and not IsQuestOnlyRecipe(rec) then
                local rKey = NormalizeRecipeKey(rec.name)
                if rKey then
                    local catMeta = (VRA.RECIPE_META_BY_KEY and VRA.RECIPE_META_BY_KEY[rKey])
                        or (tonumber(rec.itemID) and VRA.RECIPE_META_BY_ITEM_ID and VRA.RECIPE_META_BY_ITEM_ID[tonumber(rec.itemID)]) or nil
                    local effItemID = tonumber(rec.itemID) or (catMeta and tonumber(catMeta.itemID)) or nil
                    local effSpellID = tonumber(rec.spellID) or (catMeta and tonumber(catMeta.spellID)) or nil
                    local effProf = NormalizeProfName(rec.prof or (catMeta and catMeta.prof)) or nil
                    local effReqSkill = tonumber(rec.reqSkill) or (catMeta and tonumber(catMeta.reqSkill)) or nil
                    local effRepFaction = rec.repFaction or (catMeta and catMeta.repFaction) or (catVendor and catVendor.repFaction) or vData.repFaction or nil
                    local effRepFactionID = tonumber(rec.repFactionID) or (catMeta and tonumber(catMeta.repFactionID)) or (catVendor and tonumber(catVendor.repFactionID)) or tonumber(vData.repFactionID) or nil
                    local effStanding = rec.standing or (catMeta and catMeta.standing) or nil
                    local effRepNote = rec.repNote or (catMeta and catMeta.repNote) or (catVendor and catVendor.repNote) or vData.repNote or nil
                    local effCurrency = rec.currency or (catVendor and catVendor.currency) or vData.currency or nil
                    local effBoP = (rec.bop == true) or (rec.bop ~= false and catMeta and catMeta.bop == true) or false
                    local effLimitedStock = (rec.limitedStock == true) or (catMeta and catMeta.limitedStock == true) or false
                    local effEvent = rec.event or (catMeta and catMeta.event) or nil
                    local effEventNote = rec.eventNote or (catMeta and catMeta.eventNote) or nil
                    local effIsBook = (rec.isBook == true) or (catMeta and catMeta.isBook == true) or false
                    local effUnlockCap = tonumber(rec.unlockCap) or (catMeta and tonumber(catMeta.unlockCap)) or nil
                    if effBoP then zObj.hasBoP = true end
                    if effLimitedStock then zObj.hasLimitedStock = true end
                    if effEvent then zObj.hasEventOnly = true end
                    local dedupKey = (effItemID and (tostring(effItemID) .. "::" .. npcLow)) or (rKey .. "::" .. npcLow)
                    local existing = zObj.recipes[dedupKey] or zObj.recipes[rKey]
                    if not existing then
                        zObj.recipes[dedupKey] = {
                            key = rKey,
                            dedupKey = dedupKey,
                            name = tostring(rec.name),
                            itemID = effItemID,
                            spellID = effSpellID,
                            prof = effProf,
                            reqSkill = effReqSkill,
                            bop = effBoP,
                            limitedStock = effLimitedStock,
                            event = effEvent,
                            eventNote = effEventNote,
                            isBook = effIsBook,
                            unlockCap = effUnlockCap,
                            faction = effFaction,
                            zone = zObj.zone,
                            subzone = effSubzone or zObj.subzone,
                            repFaction = effRepFaction,
                            repFactionID = effRepFactionID,
                            standing = effStanding,
                            repNote = effRepNote,
                            currency = effCurrency,
                            vendorName = vName,
                            npcID = effNpcID,
                            mapID = effMapID,
                            x = effX,
                            y = effY,
                            dynamicSpawn = isDynSpawn,
                            sighted = isSighted and true or false,
                        }
                        table.insert(zObj.recipeOrder, dedupKey)
                    else
                        if isSighted then existing.sighted = true end
                        if isDynSpawn then
                            existing.dynamicSpawn = true
                            if effX then existing.x = effX end
                            if effY then existing.y = effY end
                            if effMapID then existing.mapID = effMapID end
                            if effSubzone then existing.subzone = effSubzone end
                        end
                        if effBoP then existing.bop = true end
                        if effLimitedStock then existing.limitedStock = true end
                        if effEvent and not existing.event then existing.event = effEvent end
                        if effEventNote and not existing.eventNote then existing.eventNote = effEventNote end
                        if effIsBook then existing.isBook = true end
                        if effUnlockCap and not existing.unlockCap then existing.unlockCap = effUnlockCap end
                        if effItemID and not existing.itemID then existing.itemID = effItemID end
                        if effSpellID and not existing.spellID then existing.spellID = effSpellID end
                        if effProf and not existing.prof then existing.prof = effProf end
                        if effReqSkill and not existing.reqSkill then existing.reqSkill = effReqSkill end
                        if effRepFaction and not existing.repFaction then existing.repFaction = effRepFaction end
                        if effRepFactionID and not existing.repFactionID then existing.repFactionID = effRepFactionID end
                        if effStanding and not existing.standing then existing.standing = effStanding end
                        if effRepNote and not existing.repNote then existing.repNote = effRepNote end
                        if effCurrency and not existing.currency then existing.currency = effCurrency end
                        if effSubzone and not existing.subzone then existing.subzone = effSubzone end
                        if effX and not existing.x then existing.x = effX end
                        if effY and not existing.y then existing.y = effY end
                    end
                end
            end
        end
    end

    -- ERR-024: Index authoritative live MERCHANT_SHOW sightings so they replace static recipes cleanly
    local sightings = GetVendorSightingsDB()
    local liveMerchantByID = {}
    local liveMerchantByName = {}
    for npcKey, sData in pairs(sightings) do
        if type(sData) == "table" and sData.source == "merchant" then
            local sid = tonumber(sData.npcID) or tonumber(npcKey)
            if sid then liveMerchantByID[sid] = sData end
            if type(sData.name) == "string" and sData.name ~= "" then
                liveMerchantByName[string.lower(sData.name)] = sData
            end
        end
    end

    local alreadyIngestedSightingKeys = {}
    if not onlySighted then
        local factionVendors = VRA:GetFactionVendors(playerFaction)
        for vKey, vData in pairs(factionVendors) do
            local vnID = (type(vData) == "table" and tonumber(vData.npcID)) or tonumber(vKey)
            local vLow = (type(vData) == "table" and type(vData.name) == "string") and string.lower(vData.name) or nil
            local hasLiveMerchant = (vnID and liveMerchantByID[vnID] ~= nil) or (vLow and liveMerchantByName[vLow] ~= nil)
            if not hasLiveMerchant then
                local effX, effY, effSub, effMapID, isDyn, sEntry = VRA:GetEffectiveVendorCoords(vnID, vData)
                if isDyn and type(vData) == "table" then
                    local overlaid = {}
                    for fk, fv in pairs(vData) do overlaid[fk] = fv end
                    overlaid.x = effX
                    overlaid.y = effY
                    overlaid.subzone = effSub or vData.subzone
                    overlaid.mapID = effMapID or vData.mapID
                    overlaid.dynamicSpawn = true
                    ingestVendor(overlaid, vnID, sEntry ~= nil)
                    if vnID then alreadyIngestedSightingKeys[tostring(vnID)] = true end
                else
                    ingestVendor(vData, vnID, false)
                end
            end
        end

        -- FU-028(a): Merge all verified WoW: Forever (1.60.1) vendor-sold Profession Books & Manuals
        local bookCatalog = NS and NS.PROFESSION_BOOK_RECIPES or nil
        if type(bookCatalog) == "table" then
            for _, bk in ipairs(bookCatalog) do
                if type(bk) == "table" and bk.originType == "vendor" and bk.name then
                    local bkF = bk.faction or "Neutral"
                    if bkF == "Neutral" or bkF == playerFaction then
                        local bX, bY, bSub, bMap, bDyn = VRA:GetEffectiveVendorCoords(bk.npcID, bk)
                        ingestVendor({
                            npcID = bk.npcID,
                            name = bk.npc or "Profession Book Vendor",
                            zone = bk.zone or "Azeroth",
                            subzone = bSub or bk.subzone,
                            faction = bkF,
                            mapID = bMap,
                            x = bX or bk.x,
                            y = bY or bk.y,
                            dynamicSpawn = bDyn or nil,
                            repNote = bk.note,
                            recipes = {
                                {
                                    name = bk.name,
                                    itemID = bk.itemID,
                                    spellID = bk.spellID,
                                    prof = bk.prof,
                                    reqSkill = bk.reqSkill,
                                    bop = (bk.bop == true),
                                    isBook = true,
                                    unlockCap = bk.unlockCap,
                                    repNote = bk.note,
                                },
                            },
                        }, tonumber(bk.npcID), bDyn == true)
                    end
                end
            end
        end
    end

    for npcKey, sData in pairs(sightings) do
        if not alreadyIngestedSightingKeys[tostring(npcKey)] then
            ingestVendor(sData, tonumber(npcKey), true)
        end
    end

    -- Also merge any explicitly tagged per-character unknown recipes (pruning any that are now known or absent from live merchant stock)
    if type(WOWEngineDB) == "table" and type(WOWEngineDB.unknownRecipesByChar) == "table" then
        for cKey, charUnk in pairs(WOWEngineDB.unknownRecipesByChar) do
            if type(charUnk) == "table" then
                for uKey, rec in pairs(charUnk) do
                    if type(rec) == "table" and rec.name then
                        local learnedTbl = type(WOWEngineDB.learnedRecipesByChar) == "table" and WOWEngineDB.learnedRecipesByChar[cKey] or nil
                        local fk, sk = NormalizeRecipeKey(rec.name)
                        local liveM = (tonumber(rec.npcID) and liveMerchantByID[tonumber(rec.npcID)])
                            or (type(rec.vendorName) == "string" and liveMerchantByName[string.lower(rec.vendorName)])
                            or nil
                        local missingFromLiveMerchant = false
                        if type(liveM) == "table" and type(liveM.recipes) == "table" then
                            local found = false
                            for _, lr in pairs(liveM.recipes) do
                                if type(lr) == "table" then
                                    local lfk, lsk = NormalizeRecipeKey(lr.name)
                                    if (tonumber(rec.itemID) and tonumber(lr.itemID) == tonumber(rec.itemID))
                                        or (fk and lfk == fk) or (sk and sk ~= "" and lsk == sk) then
                                        found = true
                                        break
                                    end
                                end
                            end
                            if not found then missingFromLiveMerchant = true end
                        end
                        if missingFromLiveMerchant or CheckLearnedTableMatch(learnedTbl, fk, sk, tonumber(rec.spellID), tonumber(rec.itemID)) then
                            charUnk[uKey] = nil
                        else
                            ingestVendor({
                                npcID = rec.npcID,
                                name = rec.vendorName or "Sighted Vendor",
                                zone = rec.zone or "Unknown Zone",
                                subzone = rec.subzone,
                                faction = "Neutral",
                                x = rec.x,
                                y = rec.y,
                                recipes = { rec },
                            }, rec.npcID, true)
                        end
                    end
                end
            end
        end
    end

    local zoneList = {}
    for _, zObj in pairs(zonesMap) do
        if #zObj.recipeOrder > 0 then
            table.sort(zObj.recipeOrder, function(a, b)
                local ra, rb = zObj.recipes[a], zObj.recipes[b]
                return string.lower(tostring(ra and ra.name or a)) < string.lower(tostring(rb and rb.name or b))
            end)
            local vCount = 0
            local firstVendor = nil
            for _, v in pairs(zObj.vendors) do
                vCount = vCount + 1
                if not firstVendor or (v.sighted and not firstVendor.sighted) then
                    firstVendor = v
                end
            end
            local bCount = 0
            for _, rk in ipairs(zObj.recipeOrder) do
                local rr = zObj.recipes[rk]
                if type(rr) == "table" and rr.isBook == true then
                    bCount = bCount + 1
                end
            end
            zObj.bookCount = bCount
            zObj.vendorCount = vCount
            zObj.primaryVendor = firstVendor
            table.insert(zoneList, zObj)
        end
    end

    table.sort(zoneList, function(a, b)
        local aSubCur = (liveSub ~= "" and a.subzone and string.lower(a.subzone) == string.lower(liveSub)) and 0 or 1
        local bSubCur = (liveSub ~= "" and b.subzone and string.lower(b.subzone) == string.lower(liveSub)) and 0 or 1
        if aSubCur ~= bSubCur then return aSubCur < bSubCur end
        local aCur = (liveZone and a.zone == liveZone) and 0 or 1
        local bCur = (liveZone and b.zone == liveZone) and 0 or 1
        if aCur ~= bCur then return aCur < bCur end
        if a.hasSighted ~= b.hasSighted then return a.hasSighted and not b.hasSighted end
        return string.lower(a.displayLocation or a.zone) < string.lower(b.displayLocation or b.zone)
    end)

    if type(VRA._zoneDataCache) ~= "table" then VRA._zoneDataCache = {} end
    VRA._zoneDataCache[cacheKey] = zoneList
    return zoneList
end

GetMatrixCharactersList = function()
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
            local engClass = "UNKNOWN"
            if type(UnitClass) == "function" then
                local okC, _, ct = pcall(UnitClass, "player")
                if okC and type(ct) == "string" and ct ~= "" then engClass = ct end
            end
            local pLv = 1
            if type(UnitLevel) == "function" then
                local okL, lv = pcall(UnitLevel, "player")
                if okL and type(lv) == "number" and lv >= 1 then pLv = lv end
            end
            table.insert(list, 1, {
                name = selfName,
                level = pLv,
                class = engClass,
                professions = GetPlayerAllProfessions(),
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

-- Split two-part WoW Forever character names into (firstName, secondName) with nil-safe fallback
local function SplitCharacterFirstAndSecondName(rawName)
    local clean = tostring(rawName or "?")
    if C and type(C.StripLocalRealm) == "function" then
        clean = C.StripLocalRealm(clean) or clean
    end
    clean = (C and type(C.Trim) == "function") and C.Trim(clean) or string.gsub(clean, "^%s*(.-)%s*$", "%1")
    clean = string.gsub(clean, "%s+", " ")
    local first, second = string.match(clean, "^(%S+)%s+(.+)$")
    if first and second and second ~= "" then
        return first, second
    end
    return clean, ""
end

-- Auto-size FontString down cleanly if a single name word exceeds column width (prevents ellipsis clipping)
local function FitHeaderNameFont(fs, coloredText, maxWidth, baseSize)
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

-- Reusable themed Location dropdown picker (zero UIDropDownMenu taint; live filter + full wheel scroll; Default & WoW themes)
function VRA:ShowLocationDropdown(anchorBtn, options, currentVal, onSelect)
    if type(anchorBtn) ~= "table" or type(options) ~= "table" then return end
    local menu = VRA.locDropdownMenu
    if menu and menu:IsShown() and menu._anchorBtn == anchorBtn then
        menu:Hide()
        return
    end
    if not menu then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        menu = CreateFrame("Frame", "WOWEngineLocationDropdownMenu", UIParent, template)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetToplevel(true)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        menu:EnableMouseWheel(true)
        ApplyAlertBackdrop(menu, { kind = "panel" })
        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineLocationDropdownMenu")
        end

        local searchBox = CreateFrame("EditBox", "WOWEngineLocationDropdownSearch", menu, "InputBoxTemplate")
        searchBox:SetHeight(20)
        searchBox:SetPoint("TOPLEFT", menu, "TOPLEFT", 12, -8)
        searchBox:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -12, -8)
        searchBox:SetAutoFocus(false)
        searchBox:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            menu:Hide()
        end)
        searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        if C and type(C.AttachSearchBoxItemInput) == "function" then
            C.AttachSearchBoxItemInput(searchBox, function()
                if type(menu._renderList) == "function" then
                    menu._renderList()
                end
            end, "Filter zones / towns, or Shift+Left-Click / Drag & Drop an item here.")
        end
        menu.searchBox = searchBox

        local searchHint = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        searchHint:SetPoint("LEFT", searchBox, "LEFT", 6, 0)
        searchHint:SetText("Filter zones / towns...")
        menu.searchHint = searchHint

        local scroll = CreateFrame("ScrollFrame", "WOWEngineLocationDropdownScroll", menu, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", menu, "TOPLEFT", 8, -34)
        scroll:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -28, 10)
        scroll:EnableMouseWheel(true)
        if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
        menu.scroll = scroll

        local function DoWheelScroll(delta)
            if not menu.scroll or not menu.scroll.GetVerticalScroll then return end
            local cur = menu.scroll:GetVerticalScroll() or 0
            local maxR = (menu.scroll.GetVerticalScrollRange and menu.scroll:GetVerticalScrollRange()) or 0
            local nxt = math.max(0, math.min(maxR, cur - (delta * 66)))
            menu.scroll:SetVerticalScroll(nxt)
        end
        scroll:SetScript("OnMouseWheel", function(_, delta) DoWheelScroll(delta) end)
        menu:SetScript("OnMouseWheel", function(_, delta) DoWheelScroll(delta) end)

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(256, 260)
        scroll:SetScrollChild(child)
        menu.scrollChild = child
        menu.rows = {}

        menu._renderList = function()
            local needle = string.lower(tostring((menu.searchBox and menu.searchBox:GetText()) or ""))
            needle = string.gsub(needle, "^%s*(.-)%s*$", "%1")
            if menu.searchHint then
                if needle == "" then menu.searchHint:Show() else menu.searchHint:Hide() end
            end

            local allOpts = menu._allOptions or {}
            local filtered = {}
            for _, opt in ipairs(allOpts) do
                if needle == ""
                    or string.find(string.lower(tostring(opt.label or "")), needle, 1, true)
                    or string.find(string.lower(tostring(opt.value or "")), needle, 1, true) then
                    table.insert(filtered, opt)
                end
            end

            local childFr = menu.scrollChild
            local spec = GetVendorMatrixThemeSpec()
            local curY = 2
            local activeVal = tostring(menu._currentVal or "ALL")

            for idx, opt in ipairs(filtered) do
                local row = menu.rows[idx]
                if not row then
                    row = CreateFrame("Button", nil, childFr)
                    row:SetHeight(21)
                    local bg = row:CreateTexture(nil, "BACKGROUND")
                    bg:SetAllPoints(row)
                    row.bg = bg
                    local hl = row:CreateTexture(nil, "HIGHLIGHT")
                    hl:SetAllPoints(row)
                    if hl.SetColorTexture then hl:SetColorTexture(0.95, 0.72, 0.16, 0.28) end
                    local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    txt:SetPoint("LEFT", row, "LEFT", 6, 0)
                    txt:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                    txt:SetJustifyH("LEFT")
                    if txt.SetWordWrap then txt:SetWordWrap(false) end
                    if txt.SetMaxLines then txt:SetMaxLines(1) end
                    row.txt = txt
                    menu.rows[idx] = row
                end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", childFr, "TOPLEFT", 0, -curY)
                row:SetPoint("TOPRIGHT", childFr, "TOPRIGHT", 0, -curY)
                local isSel = (activeVal == tostring(opt.value))
                if row.bg and row.bg.SetColorTexture then
                    if isSel then
                        local hc = spec.rowHighlightBg or { 0.12, 0.30, 0.56, 0.88 }
                        row.bg:SetColorTexture(hc[1], hc[2], hc[3], hc[4])
                    else
                        local rc = (idx % 2 == 0) and (spec.rowEvenColor or { 0.04, 0.10, 0.21, 0.45 })
                            or (spec.rowOddColor or { 0.04, 0.10, 0.21, 0.22 })
                        row.bg:SetColorTexture(rc[1], rc[2], rc[3], rc[4])
                    end
                end
                local prefix = isSel and "|cff00ff00* |r" or "  "
                local colorPrefix = (opt.value == "ALL" or opt.value == "MAJOR_CITIES" or opt.value == "TOWNS_OUTPOSTS" or opt.value == "SUBZONE:The Crossroads")
                    and "|cffffd100"
                    or (string.sub(tostring(opt.value or ""), 1, 5) == "ZONE:" and "|cff88ddff" or "|cffffffff")
                row.txt:SetText(prefix .. colorPrefix .. tostring(opt.label or opt.value) .. "|r")
                row:SetScript("OnClick", function()
                    menu:Hide()
                    if type(menu._onSelect) == "function" then
                        pcall(menu._onSelect, opt.value, opt.label)
                    end
                end)
                row:Show()
                curY = curY + 22
            end
            for i = #filtered + 1, #menu.rows do
                menu.rows[i]:Hide()
            end
            local viewH = math.max(120, (menu:GetHeight() or 320) - 48)
            childFr:SetWidth(256)
            childFr:SetHeight(math.max(viewH, curY + 14))
            if menu.scroll and menu.scroll.SetVerticalScroll then
                pcall(menu.scroll.SetVerticalScroll, menu.scroll, 0)
            end
            if menu.scroll and menu.scroll.UpdateScrollChildRect then
                pcall(menu.scroll.UpdateScrollChildRect, menu.scroll)
            end
        end

        searchBox:SetScript("OnTextChanged", function()
            if menu._renderList then menu._renderList() end
        end)

        VRA.locDropdownMenu = menu
    end

    menu._anchorBtn = anchorBtn
    menu._allOptions = options
    menu._currentVal = currentVal
    menu._onSelect = onSelect

    local visibleRows = math.min(16, math.max(5, #options))
    local menuH = (visibleRows * 22) + 48
    menu:SetSize(296, menuH)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchorBtn, "BOTTOMLEFT", 0, -2)

    if menu.searchBox then
        menu.searchBox:SetText("")
    end
    menu._renderList()
    menu:Show()
    menu:Raise()
end

VRA.matrixSourceMode = VRA.matrixSourceMode or "VENDORS" -- "VENDORS", "WORLD_DROPS", "ALL"

local MATRIX_SOURCE_MODE_ORDER = { "VENDORS", "WORLD_DROPS", "ALL" }
local MATRIX_SOURCE_MODE_LABELS = {
    VENDORS     = "Show: Vendors",
    WORLD_DROPS = "|cffa335eeShow: World Drops|r",
    ALL         = "|cff00ff88Show: All|r",
}

-- Build virtual zone-grouped World Drop rows directly from NS.WORLD_DROP_RECIPES (zero pollution of VRA.VENDORS_BY_FACTION / Vendor Locator)
function VRA:BuildWorldDropZoneData()
    local srcList = (NS and type(NS.WORLD_DROP_RECIPES) == "table") and NS.WORLD_DROP_RECIPES or {}
    local byZone = {}
    local zoneOrder = {}

    for _, d in ipairs(srcList) do
        if type(d) == "table" and type(d.name) == "string" and d.name ~= "" then
            local zName = tostring(d.zone or "Azeroth")
            local zKey = "WD::" .. string.lower(zName)
            local zObj = byZone[zKey]
            if not zObj then
                zObj = {
                    zone = zName,
                    subzone = "World Drops",
                    displayLocation = zName .. " (World Drops)",
                    isMajorCity = false,
                    isWorldDrop = true,
                    sourceType = "World Drop",
                    hasSighted = false,
                    hasBoP = false,
                    bookCount = 0,
                    vendorCount = 0,
                    vendors = {},
                    recipes = {},
                    recipeOrder = {},
                    levelBands = {},
                    farmingSummary = d.farmingZones or zName,
                    primaryVendor = {
                        name = tostring(d.npc or ("World Drop — " .. zName)),
                        zone = zName,
                        subzone = d.farmingZones or "World Drops",
                        x = tonumber(d.x),
                        y = tonumber(d.y),
                        isWorldDrop = true,
                    },
                }
                byZone[zKey] = zObj
                table.insert(zoneOrder, zKey)
            end

            local rKey = (tonumber(d.itemID) and ("wd:" .. tostring(tonumber(d.itemID))))
                or ("wd:" .. string.lower(d.name))
            if not zObj.recipes[rKey] then
                local lr = tostring(d.levelRange or "Lvl 15-60")
                local fz = tostring(d.farmingZones or zName)
                local srcLabel = tostring(d.npc or (lr .. " Mobs — " .. fz))
                local rec = {
                    key = rKey,
                    name = d.name,
                    prof = d.prof,
                    reqSkill = tonumber(d.reqSkill) or 0,
                    itemID = tonumber(d.itemID),
                    spellID = tonumber(d.spellID),
                    bop = (d.bop == true),
                    isBook = (d.isBook == true),
                    sourceType = "World Drop",
                    dropSourceType = d.dropSourceType or "world_drop",
                    levelRange = lr,
                    farmingZones = fz,
                    vendorName = srcLabel,
                    zone = zName,
                    subzone = fz,
                    x = tonumber(d.x),
                    y = tonumber(d.y),
                    note = d.note,
                    isWorldDrop = true,
                }
                zObj.recipes[rKey] = rec
                table.insert(zObj.recipeOrder, rKey)
                if rec.bop then zObj.hasBoP = true end
                if rec.isBook then zObj.bookCount = (zObj.bookCount or 0) + 1 end
                if not zObj.vendors[srcLabel] then
                    zObj.vendors[srcLabel] = {
                        name = srcLabel,
                        zone = zName,
                        subzone = fz,
                        x = tonumber(d.x),
                        y = tonumber(d.y),
                        sighted = false,
                        isWorldDrop = true,
                    }
                    zObj.vendorCount = (zObj.vendorCount or 0) + 1
                end
            end
        end
    end

    local out = {}
    for _, zk in ipairs(zoneOrder) do
        local zObj = byZone[zk]
        table.sort(zObj.recipeOrder, function(a, b)
            local ra, rb = zObj.recipes[a], zObj.recipes[b]
            local sa = tonumber(ra and ra.reqSkill) or 0
            local sb = tonumber(rb and rb.reqSkill) or 0
            if sa ~= sb then return sa < sb end
            return string.lower(tostring(ra and ra.name or a)) < string.lower(tostring(rb and rb.name or b))
        end)
        table.insert(out, zObj)
    end
    table.sort(out, function(a, b)
        return string.lower(tostring(a.zone or "")) < string.lower(tostring(b.zone or ""))
    end)
    return out
end

function VRA:OpenRecipeMatrix()
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("vendor")
    end
    if NS and NS.Roster and NS.Roster.ScanAll then
        pcall(NS.Roster.ScanAll, NS.Roster, true)
    end
    pcall(VRA.ScanOpenTradeSkill, VRA)
    pcall(VRA.ScanOwnedBagAndBankRecipes, VRA, false)
    VRA:ScanActiveNameplates()

    if not VRA.matrixFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineRecipeMatrixFrame", UIParent, template)
        f:SetSize(800, 560)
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
            if VRA.locDropdownMenu and VRA.locDropdownMenu:IsShown() then
                VRA.locDropdownMenu:Hide()
            end
        end)
        ApplyAlertBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineRecipeMatrixFrame")
        end

        -- Header Bar (official Blizzard blue-and-gold)
        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then
            headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96)
        end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        if type(title.SetFont) == "function" then
            local fPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
            if type(title.GetFont) == "function" then
                local okF, p = pcall(title.GetFont, title)
                if okF and type(p) == "string" and p ~= "" then fPath = p end
            end
            pcall(title.SetFont, title, fPath, 15, "THICKOUTLINE")
        end
        title:SetText("|cff00aeffWOWEngine|r |cfff5a623Zone-by-Character Unlearned Recipe Matrix|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        f.subtitle = subtitle

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = subtitle,
                onThemeChanged = function(frame, _, spec)
                    if frame.chBg and frame.chBg.SetColorTexture then
                        local c = (spec and spec.stripBgColor) or { 0.05, 0.14, 0.30, 0.98 }
                        frame.chBg:SetColorTexture(c[1], c[2], c[3], c[4])
                    end
                    if frame.listBox and NS and NS.Theme and type(NS.Theme.ApplySubPanel) == "function" then
                        pcall(NS.Theme.ApplySubPanel, NS.Theme, frame.listBox, spec)
                    end
                    if frame:IsShown() then VRA:RefreshRecipeMatrix() end
                end,
            })
        end

        -- Top Filter & Character Pagination Row (y = -56, explicit left/right bounds, zero overlap)
        local filterUnkBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        filterUnkBtn:SetSize(114, 22)
        filterUnkBtn:SetPoint("TOPLEFT", 14, -56)
        filterUnkBtn:SetScript("OnClick", function()
            VRA.matrixOnlyUnlearned = not VRA.matrixOnlyUnlearned
            VRA:RefreshRecipeMatrix()
        end)
        f.filterUnkBtn = filterUnkBtn

        local sourceModeBtn = CreateFrame("Button", "WOWEngineRecipeSourceModeBtn", f, "UIPanelButtonTemplate")
        sourceModeBtn:SetSize(134, 22)
        sourceModeBtn:SetPoint("LEFT", filterUnkBtn, "RIGHT", 6, 0)
        sourceModeBtn:SetScript("OnClick", function()
            local cur = VRA.matrixSourceMode or "VENDORS"
            local nxt = "VENDORS"
            for i, mode in ipairs(MATRIX_SOURCE_MODE_ORDER) do
                if mode == cur then
                    nxt = MATRIX_SOURCE_MODE_ORDER[(i % #MATRIX_SOURCE_MODE_ORDER) + 1]
                    break
                end
            end
            VRA.matrixSourceMode = nxt
            VRA:RefreshRecipeMatrix()
        end)
        sourceModeBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            AnchorMatrixTooltipOutside(self)
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffRecipe Source Filter|r")
            GameTooltip:AddLine("Cycles cleanly between |cffffd100Vendors|r, |cffa335eeWorld Drops|r, and |cff00ff88All|r.", 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("World Drops stay strictly isolated from Vendor Locator & live vendor alerts.", 0.75, 0.92, 1.0, true)
            GameTooltip:Show()
        end)
        sourceModeBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.sourceModeBtn = sourceModeBtn

        local filterSrcBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        filterSrcBtn:SetSize(116, 22)
        filterSrcBtn:SetPoint("LEFT", sourceModeBtn, "RIGHT", 6, 0)
        filterSrcBtn:SetScript("OnClick", function()
            VRA.matrixOnlySighted = not VRA.matrixOnlySighted
            VRA:RefreshRecipeMatrix()
        end)
        f.filterSrcBtn = filterSrcBtn

        local nextAltBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        nextAltBtn:SetSize(60, 22)
        nextAltBtn:SetPoint("TOPRIGHT", -14, -56)
        FitMatrixButtonText(nextAltBtn, "Alts >", 6)
        nextAltBtn:SetScript("OnClick", function()
            VRA.matrixCharPage = (VRA.matrixCharPage or 1) + 1
            VRA:RefreshRecipeMatrix()
        end)
        f.nextAltBtn = nextAltBtn

        local pageLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pageLbl:SetPoint("RIGHT", nextAltBtn, "LEFT", -6, 0)
        pageLbl:SetWidth(76)
        pageLbl:SetJustifyH("CENTER")
        f.pageLbl = pageLbl

        local prevAltBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        prevAltBtn:SetSize(60, 22)
        prevAltBtn:SetPoint("RIGHT", pageLbl, "LEFT", -6, 0)
        FitMatrixButtonText(prevAltBtn, "< Alts", 6)
        prevAltBtn:SetScript("OnClick", function()
            VRA.matrixCharPage = math.max(1, (VRA.matrixCharPage or 1) - 1)
            VRA:RefreshRecipeMatrix()
        end)
        f.prevAltBtn = prevAltBtn

        local locFilterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        locFilterBtn:SetHeight(22)
        locFilterBtn:SetPoint("LEFT", filterSrcBtn, "RIGHT", 6, 0)
        locFilterBtn:SetPoint("RIGHT", prevAltBtn, "LEFT", -6, 0)
        locFilterBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        locFilterBtn:SetScript("OnClick", function(self, mouseBtn)
            if mouseBtn == "RightButton" then
                local presets = { "ALL", "TOWNS_OUTPOSTS", "SUBZONE:The Crossroads", "MAJOR_CITIES" }
                local nxt = "ALL"
                for i, v in ipairs(presets) do
                    if v == (VRA.matrixLocFilter or "ALL") then
                        nxt = presets[(i % #presets) + 1]
                        break
                    end
                end
                VRA.matrixLocFilter = nxt
                if VRA.locDropdownMenu then VRA.locDropdownMenu:Hide() end
                VRA:RefreshRecipeMatrix()
            else
                local allLocs = VRA:BuildZoneRecipeData(false)
                local opts = VRA:BuildLocationFilterOptions(allLocs)
                VRA:ShowLocationDropdown(self, opts, VRA.matrixLocFilter or "ALL", function(val)
                    VRA.matrixLocFilter = val or "ALL"
                    VRA:RefreshRecipeMatrix()
                end)
            end
        end)
        locFilterBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            AnchorMatrixTooltipOutside(self)
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cff00aeffTown & Zone Location Filter|r")
            GameTooltip:AddLine("Active: |cffffd100" .. VRA:GetLocationFilterDisplayLabel(VRA.matrixLocFilter) .. "|r", 1, 1, 1)
            GameTooltip:AddLine("Left-Click: Open dropdown (All Locations, Major Cities, Towns & Outposts, The Crossroads, and all discovered towns/zones).", 0.85, 0.92, 1.0, true)
            GameTooltip:AddLine("Right-Click: Quick-cycle All -> Towns & Outposts -> The Crossroads -> Major Cities.", 0.75, 0.95, 0.75, true)
            GameTooltip:Show()
        end)
        locFilterBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.locFilterBtn = locFilterBtn

        -- Column Header Bar (Full-Contrast Two-Line Character Names + Profession Summary, explicit horizontal padding)
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -84)
        colHeader:SetPoint("TOPRIGHT", -38, -84)
        colHeader:SetHeight(50)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        f.chBg = chBg
        if chBg.SetColorTexture then
            local sc = GetVendorMatrixThemeSpec().stripBgColor or { 0.05, 0.14, 0.30, 0.98 }
            chBg:SetColorTexture(sc[1], sc[2], sc[3], sc[4])
        end
        f.colHeader = colHeader

        local hZone = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hZone:SetPoint("LEFT", colHeader, "LEFT", 8, 0)
        hZone:SetWidth(244)
        hZone:SetJustifyH("LEFT")
        hZone:SetText("|cffffd100Town / Subzone — Zone (Coords)|r")

        f.charHeaders = {}
        for col = 1, 4 do
            local colX = 260 + (col - 1) * 122
            local sep = colHeader:CreateTexture(nil, "BORDER")
            sep:SetPoint("TOPLEFT", colHeader, "TOPLEFT", colX - 2, -4)
            sep:SetPoint("BOTTOMLEFT", colHeader, "BOTTOMLEFT", colX - 2, 4)
            sep:SetWidth(1)
            if sep.SetColorTexture then sep:SetColorTexture(0.32, 0.52, 0.82, 0.38) end

            local hBox = CreateFrame("Frame", nil, colHeader)
            hBox:SetPoint("TOPLEFT", colHeader, "TOPLEFT", colX, -1)
            hBox:SetSize(118, 48)
            hBox:SetAlpha(1)
            hBox:EnableMouse(true)

            local cTop = hBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cTop:SetPoint("TOPLEFT", hBox, "TOPLEFT", 2, -3)
            cTop:SetPoint("TOPRIGHT", hBox, "TOPRIGHT", -2, -3)
            cTop:SetJustifyH("CENTER")
            cTop:SetTextColor(1, 1, 1, 1)
            cTop:SetAlpha(1)
            if cTop.SetShadowOffset then cTop:SetShadowOffset(1, -1) end
            if cTop.SetShadowColor then cTop:SetShadowColor(0, 0, 0, 0.95) end
            if cTop.SetWordWrap then cTop:SetWordWrap(false) end
            if cTop.SetMaxLines then cTop:SetMaxLines(1) end

            local cSecond = hBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cSecond:SetPoint("TOPLEFT", hBox, "TOPLEFT", 2, -18)
            cSecond:SetPoint("TOPRIGHT", hBox, "TOPRIGHT", -2, -18)
            cSecond:SetJustifyH("CENTER")
            cSecond:SetTextColor(1, 1, 1, 1)
            cSecond:SetAlpha(1)
            if cSecond.SetShadowOffset then cSecond:SetShadowOffset(1, -1) end
            if cSecond.SetShadowColor then cSecond:SetShadowColor(0, 0, 0, 0.95) end
            if cSecond.SetWordWrap then cSecond:SetWordWrap(false) end
            if cSecond.SetMaxLines then cSecond:SetMaxLines(1) end

            local cSub = hBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cSub:SetPoint("TOPLEFT", hBox, "TOPLEFT", 2, -34)
            cSub:SetPoint("TOPRIGHT", hBox, "TOPRIGHT", -2, -34)
            cSub:SetJustifyH("CENTER")
            cSub:SetTextColor(0.76, 0.88, 1.0, 1.0)
            cSub:SetAlpha(1)
            if cSub.SetShadowOffset then cSub:SetShadowOffset(1, -1) end
            if cSub.SetShadowColor then cSub:SetShadowColor(0, 0, 0, 0.90) end
            if cSub.SetWordWrap then cSub:SetWordWrap(false) end
            if cSub.SetMaxLines then cSub:SetMaxLines(1) end

            hBox:SetScript("OnEnter", function(self)
                if not GameTooltip or type(self.charMeta) ~= "table" then return end
                local m = self.charMeta
                AnchorMatrixTooltipOutside(self)
                GameTooltip:ClearLines()
                local cHex = GetMatrixClassHex(m.class)
                GameTooltip:AddLine(string.format("|c%s%s|r (Lv %d)", cHex, tostring(m.name or "?"), tonumber(m.level) or 1))
                local pLines = {}
                if type(m.profs) == "table" then
                    for pName, pRank in pairs(m.profs) do
                        table.insert(pLines, { name = tostring(pName), rank = tonumber(pRank) or 1 })
                    end
                end
                table.sort(pLines, function(a, b) return a.name < b.name end)
                if #pLines > 0 then
                    GameTooltip:AddLine("Tracked Professions:", 1.0, 0.82, 0.1)
                    for _, pl in ipairs(pLines) do
                        GameTooltip:AddLine(string.format("  |cff00aeff•|r %s (%d)", pl.name, pl.rank), 0.9, 0.95, 1.0)
                    end
                else
                    GameTooltip:AddLine("No professions scanned yet.", 0.75, 0.80, 0.88)
                end
                GameTooltip:Show()
            end)
            hBox:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            f.charHeaders[col] = { box = hBox, top = cTop, second = cSecond, sub = cSub }
        end

        -- Framed Scrollable Matrix Body (dual-themed, clipped, full wheel scroll, zero bottom row truncation)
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

        local scroll = CreateFrame("ScrollFrame", "WOWEngineRecipeMatrixScroll", listBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", listBox, "TOPLEFT", 4, -4)
        scroll:SetPoint("BOTTOMRIGHT", listBox, "BOTTOMRIGHT", -28, 8)
        scroll:EnableMouseWheel(true)
        if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local cur = self:GetVerticalScroll() or 0
            local maxR = (self.GetVerticalScrollRange and self:GetVerticalScrollRange()) or 0
            self:SetVerticalScroll(math.max(0, math.min(maxR, cur - (delta * 80))))
        end)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(740, 380)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.zoneRows = {}

        -- Footer Controls (explicit spacing, zero clipping)
        local scanBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        scanBtn:SetSize(112, 24)
        scanBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitMatrixButtonText(scanBtn, "Scan / Refresh", 6)
        scanBtn:SetScript("OnClick", function()
            if NS and NS.Roster and NS.Roster.ScanAll then pcall(NS.Roster.ScanAll, NS.Roster, true) end
            VRA:ScanOpenTradeSkill()
            local n = VRA:ScanActiveNameplates()
            VRA:InvalidateZoneDataCache()
            VRA:RefreshRecipeMatrix()
            NS:Print(string.format("Recipe Matrix refreshed (%d nearby nameplate(s) checked).", tonumber(n) or 0))
        end)

        local bookMatBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bookMatBtn:SetSize(92, 24)
        bookMatBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
        FitMatrixButtonText(bookMatBtn, "Book Matrix", 6)
        bookMatBtn:SetScript("OnClick", function()
            if NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenBookMatrix) == "function" then
                NS.ProfessionMatrices:OpenBookMatrix()
            end
        end)

        local dropMatBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        dropMatBtn:SetSize(96, 24)
        dropMatBtn:SetPoint("LEFT", bookMatBtn, "RIGHT", 6, 0)
        FitMatrixButtonText(dropMatBtn, "World Drops", 6)
        dropMatBtn:SetScript("OnClick", function()
            if NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenWorldDropMatrix) == "function" then
                NS.ProfessionMatrices:OpenWorldDropMatrix()
            end
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(74, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitMatrixButtonText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local themeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 108 })
            if themeBtn then
                themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        local footSummary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footSummary:SetPoint("LEFT", dropMatBtn, "RIGHT", 8, 0)
        footSummary:SetPoint("RIGHT", themeBtn or closeFoot, "LEFT", -8, 0)
        footSummary:SetJustifyH("CENTER")
        if footSummary.SetWordWrap then footSummary:SetWordWrap(false) end
        f.footSummary = footSummary

        f:HookScript("OnShow", function()
            if NS and NS.Theme and type(NS.Theme.ApplyToFrame) == "function" then
                pcall(NS.Theme.ApplyToFrame, NS.Theme, f)
            end
            if f.listBox and NS and NS.Theme and type(NS.Theme.ApplySubPanel) == "function" then
                pcall(NS.Theme.ApplySubPanel, NS.Theme, f.listBox, GetVendorMatrixThemeSpec())
            end
        end)

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "vendor_recipes", {
                closeBtn = closeBtn, titleFS = title, subFS = subtitle,
            })
        end

        VRA.matrixFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(VRA.matrixFrame)
    end
    VRA.matrixFrame:Show()
    VRA.matrixFrame:Raise()
    VRA:RefreshRecipeMatrix()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if VRA.matrixFrame and VRA.matrixFrame:IsShown() and VRA.matrixFrame.scroll and VRA.matrixFrame.scroll.UpdateScrollChildRect then
                pcall(VRA.matrixFrame.scroll.UpdateScrollChildRect, VRA.matrixFrame.scroll)
            end
        end)
    end
end

function VRA:ToggleRecipeMatrix()
    if VRA.matrixFrame and VRA.matrixFrame.IsShown and VRA.matrixFrame:IsShown() then
        VRA.matrixFrame:Hide()
    else
        VRA:OpenRecipeMatrix()
    end
end

function VRA:RefreshRecipeMatrix()
    local f = VRA.matrixFrame
    if not f or not f.scrollChild then return end

    local chars = GetMatrixCharactersList()
    if type(chars) ~= "table" then chars = {} end
    local perPage = 4
    local totalPages = math.max(1, math.ceil(#chars / perPage))
    if (VRA.matrixCharPage or 1) > totalPages then VRA.matrixCharPage = totalPages end
    if (VRA.matrixCharPage or 1) < 1 then VRA.matrixCharPage = 1 end

    local srcMode = VRA.matrixSourceMode or "VENDORS"
    FitMatrixButtonText(f.filterUnkBtn, VRA.matrixOnlyUnlearned and "|cff00ff00Unlearned|r" or "All Hubs", 6)
    if f.sourceModeBtn then
        FitMatrixButtonText(f.sourceModeBtn, MATRIX_SOURCE_MODE_LABELS[srcMode] or "Show: Vendors", 6)
    end
    if f.filterSrcBtn then
        if srcMode == "WORLD_DROPS" then
            FitMatrixButtonText(f.filterSrcBtn, "|cff777777Sighted (N/A)|r", 6)
            if f.filterSrcBtn.Disable then f.filterSrcBtn:Disable() end
        else
            if f.filterSrcBtn.Enable then f.filterSrcBtn:Enable() end
            FitMatrixButtonText(f.filterSrcBtn, VRA.matrixOnlySighted and "|cff00ff00Sighted Only|r" or "All Vendors", 6)
        end
    end
    if f.locFilterBtn then
        local locDisp = VRA:GetLocationFilterDisplayLabel(VRA.matrixLocFilter or "ALL")
        local locColored = ((VRA.matrixLocFilter or "ALL") ~= "ALL")
            and ("|cff00ff00Loc: " .. locDisp .. "|r")
            or ("Loc: " .. locDisp)
        FitMatrixButtonText(f.locFilterBtn, locColored, 8)
    end
    f.pageLbl:SetText(string.format("Alts %d/%d", VRA.matrixCharPage, totalPages))
    if VRA.matrixCharPage > 1 then f.prevAltBtn:Enable() else f.prevAltBtn:Disable() end
    if VRA.matrixCharPage < totalPages then f.nextAltBtn:Enable() else f.nextAltBtn:Disable() end

    -- Populate visible 4 character column headers (Full-contrast First Name on top, Second Name below, zero ellipsis clipping)
    local pageChars = {}
    local startIdx = ((VRA.matrixCharPage - 1) * perPage) + 1
    for col = 1, perPage do
        local ch = chars[startIdx + col - 1]
        local hdr = type(f.charHeaders) == "table" and f.charHeaders[col] or nil
        if type(ch) == "table" and ch.name and hdr then
            local profs = GetCharacterLearnedProfessions(ch, ch.name)
            if type(profs) ~= "table" then profs = {} end
            local pShort = {}
            for pName in pairs(profs) do
                table.insert(pShort, string.sub(tostring(pName), 1, 4))
            end
            table.sort(pShort)
            local firstName, secondName = SplitCharacterFirstAndSecondName(ch.name)
            local cHex = GetMatrixClassHex(ch.class)
            if hdr.top then
                hdr.top:ClearAllPoints()
                local topY = (secondName ~= "") and -3 or -9
                hdr.top:SetPoint("TOPLEFT", hdr.box, "TOPLEFT", 2, topY)
                hdr.top:SetPoint("TOPRIGHT", hdr.box, "TOPRIGHT", -2, topY)
                hdr.top:SetAlpha(1)
                FitHeaderNameFont(hdr.top, string.format("|c%s%s|r", cHex, firstName), 112, 11)
            end
            if hdr.second then
                hdr.second:SetAlpha(1)
                if secondName ~= "" then
                    FitHeaderNameFont(hdr.second, string.format("|c%s%s|r", cHex, secondName), 112, 10.5)
                else
                    hdr.second:SetText("")
                end
            end
            if hdr.sub then
                hdr.sub:SetAlpha(1)
                FitHeaderNameFont(hdr.sub, (#pShort > 0) and table.concat(pShort, "/") or "No Profs", 112, 9.5)
            end
            if hdr.box then
                hdr.box:SetAlpha(1)
                hdr.box.charMeta = { name = ch.name, class = ch.class, level = ch.level, profs = profs }
            end
            pageChars[col] = { info = ch, profs = profs }
        elseif hdr then
            if hdr.top then hdr.top:SetText("") end
            if hdr.second then hdr.second:SetText("") end
            if hdr.sub then hdr.sub:SetText("") end
            if hdr.box then hdr.box.charMeta = nil end
            pageChars[col] = nil
        end
    end

    local zones = {}
    if srcMode == "VENDORS" or srcMode == "ALL" then
        local vZones = VRA:BuildZoneRecipeData(VRA.matrixOnlySighted)
        if type(vZones) == "table" then
            for _, z in ipairs(vZones) do table.insert(zones, z) end
        end
    end
    if srcMode == "WORLD_DROPS" or srcMode == "ALL" then
        local wdZones = VRA:BuildWorldDropZoneData()
        if type(wdZones) == "table" then
            for _, z in ipairs(wdZones) do table.insert(zones, z) end
        end
    end
    local child = f.scrollChild
    local rowUsed = 0
    local curY = 2
    local totalUnlearnedVisible = 0
    local sightedZoneCount = 0

    local activeLocFilter = VRA.matrixLocFilter or "ALL"
    for _, zObj in ipairs(zones) do
        if type(zObj) == "table" and type(zObj.recipeOrder) == "table" and type(zObj.recipes) == "table"
            and VRA:MatchesLocationFilter(activeLocFilter, zObj.zone, zObj.subzone) then
        if zObj.hasSighted then sightedZoneCount = sightedZoneCount + 1 end
        local cells = {}
        local rowUnlearnedSum = 0

        for col = 1, perPage do
            local pc = pageChars[col]
            if type(pc) == "table" and type(pc.info) == "table" then
                local chName = pc.info.name
                local profs = type(pc.profs) == "table" and pc.profs or {}
                local totalMatch, knownCnt, unlearnedCnt, ownedCnt, unscannedCnt = 0, 0, 0, 0, 0
                local knownList = {}
                local unlearnedList = {}
                local ownedList = {}
                local pinVendor = zObj.primaryVendor

                for _, rKey in ipairs(zObj.recipeOrder) do
                    local rec = zObj.recipes[rKey]
                    if rec then
                        local recProf = NormalizeProfName(rec.prof)
                        -- FU-028(b): Strictly evaluate vendor recipes/books ONLY for professions this character has learned (rank >= 1)
                        local hasProf = (recProf ~= nil) and ((tonumber(profs[recProf]) or 0) >= 1)
                        if hasProf then
                            totalMatch = totalMatch + 1
                            local state = VRA:GetCharRecipeStatus(chName, rec)
                            if state == "known" then
                                knownCnt = knownCnt + 1
                                table.insert(knownList, rec)
                            else
                                local locLabel = nil
                                if tonumber(rec.itemID) and tonumber(rec.itemID) > 0 and C and type(C.GetOwnedItemLocation) == "function" then
                                    local _, _, loc = C.GetOwnedItemLocation(chName, tonumber(rec.itemID), nil)
                                    locLabel = loc
                                end
                                if locLabel then
                                    ownedCnt = ownedCnt + 1
                                    table.insert(ownedList, { rec = rec, locLabel = locLabel })
                                elseif state == "unknown" then
                                    unlearnedCnt = unlearnedCnt + 1
                                    table.insert(unlearnedList, rec)
                                    if not pinVendor or rec.sighted then
                                        pinVendor = {
                                            name = rec.vendorName,
                                            zone = zObj.zone,
                                            subzone = rec.subzone or zObj.subzone,
                                            mapID = rec.mapID,
                                            x = rec.x,
                                            y = rec.y,
                                        }
                                    end
                                else
                                    unscannedCnt = unscannedCnt + 1
                                end
                            end
                        end
                    end
                end
                rowUnlearnedSum = rowUnlearnedSum + unlearnedCnt
                cells[col] = {
                    charName = chName,
                    charProfs = profs,
                    zoneName = zObj.zone,
                    subzone = zObj.subzone,
                    displayLocation = VRA:FormatLocationLabel(zObj.subzone, zObj.zone, pinVendor and pinVendor.x, pinVendor and pinVendor.y),
                    total = totalMatch,
                    known = knownCnt,
                    unlearned = unlearnedCnt,
                    ownedUnlearned = ownedCnt,
                    unscanned = unscannedCnt,
                    knownList = knownList,
                    unlearnedList = unlearnedList,
                    ownedList = ownedList,
                    pinVendor = pinVendor,
                }
            else
                cells[col] = nil
            end
        end

        if (not VRA.matrixOnlyUnlearned) or rowUnlearnedSum > 0 then
            totalUnlearnedVisible = totalUnlearnedVisible + rowUnlearnedSum
            rowUsed = rowUsed + 1
            local row = f.zoneRows[rowUsed]
            if not row then
                row = CreateFrame("Frame", nil, child)
                row:SetHeight(38)

                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                row.bg = bg

                local locBtn = CreateFrame("Button", nil, row)
                locBtn:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -1)
                locBtn:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 1)
                locBtn:SetWidth(252)
                local locHL = locBtn:CreateTexture(nil, "HIGHLIGHT")
                locHL:SetAllPoints(locBtn)
                if locHL.SetColorTexture then locHL:SetColorTexture(0.95, 0.72, 0.16, 0.20) end
                locBtn:SetScript("OnClick", function(self)
                    local z = self.zObj
                    local pv = z and z.primaryVendor
                    if type(pv) == "table" then
                        local firstKey = z.recipeOrder and z.recipeOrder[1]
                        local firstRec = firstKey and z.recipes and z.recipes[firstKey] and z.recipes[firstKey].name or nil
                        if z.isWorldDrop then
                            if NS.WaveTracker and NS.WaveTracker.PlaceMapPin then
                                NS.WaveTracker:PlaceMapPin(pv.mapID, pv.x, pv.y, pv.zone or z.zone,
                                    "World Drops: " .. tostring(z.zone or "Azeroth"),
                                    "|cffa335ee[World Drop]|r " .. tostring(z.zone or "Azeroth"), {
                                        kind = "recipe",
                                        npcName = pv.name,
                                        recipeName = firstRec,
                                    })
                            end
                        elseif NS.WaveTracker and type(NS.WaveTracker.LocateAndPinTarget) == "function" then
                            NS.WaveTracker:LocateAndPinTarget({
                                npc = pv.name or "Vendor",
                                npcID = pv.npcID,
                                entryKey = GetVendorAlertKey(pv),
                                zone = pv.zone or z.zone,
                                subzone = pv.subzone or z.subzone,
                                x = pv.x,
                                y = pv.y,
                                mapID = pv.mapID,
                                sourceType = "Vendor",
                                recipeName = firstRec,
                            })
                        elseif NS.WaveTracker and NS.WaveTracker.PlaceMapPin then
                            NS.WaveTracker:PlaceMapPin(pv.mapID, pv.x, pv.y, pv.zone or z.zone,
                                tostring(pv.name or "Vendor"), "|cffffd100" .. tostring(pv.name or "Vendor") .. "|r", {
                                    kind = "vendor",
                                    npcID = pv.npcID,
                                    npcName = pv.name,
                                    entryKey = GetVendorAlertKey(pv),
                                    recipeName = firstRec,
                                })
                        end
                    end
                end)
                locBtn:SetScript("OnEnter", function(self)
                    local z = self.zObj
                    if not GameTooltip or type(z) ~= "table" then return end
                    AnchorMatrixTooltipOutside(self)
                    GameTooltip:ClearLines()
                    local pv = z.primaryVendor
                    local hdrLoc = z.isWorldDrop and ("|cffa335ee[World Drop]|r " .. tostring(z.zone or "Azeroth")) or VRA:FormatLocationLabel(z.subzone, z.zone, pv and pv.x, pv and pv.y)
                    GameTooltip:AddLine("|cffffd100" .. tostring(hdrLoc) .. "|r")
                    if z.isWorldDrop then
                        GameTooltip:AddLine(string.format("World / Dungeon / Raid / Cache Drops • %d recipe(s)", #(z.recipeOrder or {})), 0.85, 0.75, 1.0)
                        GameTooltip:AddLine(" ")
                        local shownWD = 0
                        for _, rk in ipairs(z.recipeOrder or {}) do
                            local rItem = z.recipes and z.recipes[rk]
                            if type(rItem) == "table" and shownWD < 8 then
                                shownWD = shownWD + 1
                                GameTooltip:AddLine(string.format("  |cffa335ee•|r %s (%s %d) — |cffaaaaaa%s • %s|r",
                                    tostring(rItem.name), tostring(rItem.prof or "?"), tonumber(rItem.reqSkill) or 0,
                                    tostring(rItem.levelRange or ""), tostring(rItem.farmingZones or z.zone)), 0.95, 0.95, 0.95, true)
                            end
                        end
                        if #(z.recipeOrder or {}) > shownWD then
                            GameTooltip:AddLine(string.format("  |cff888888...and %d more world-drop recipe(s)|r", #(z.recipeOrder or {}) - shownWD), 0.7, 0.7, 0.7)
                        end
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("Click to pin primary farming zone on map (visual guidance).", 0.25, 0.95, 0.45)
                        GameTooltip:Show()
                        return
                    end
                    local hubKind = z.isMajorCity and "Major City" or "Town / Outpost"
                    GameTooltip:AddLine(string.format("%s • %d vendor(s) • %d recipe(s)", hubKind, tonumber(z.vendorCount) or 0, #(z.recipeOrder or {})), 0.75, 0.88, 1.0)
                    GameTooltip:AddLine(" ")
                    local vList = {}
                    for _, v in pairs(z.vendors or {}) do table.insert(vList, v) end
                    table.sort(vList, function(a, b) return string.lower(a.name or "") < string.lower(b.name or "") end)
                    for i = 1, math.min(8, #vList) do
                        local v = vList[i]
                        local xy = (v.x and v.y) and string.format(" (%.1f, %.1f)", tonumber(v.x) or 0, tonumber(v.y) or 0) or ""
                        local sTag = v.sighted and " |cff00ff00[Sighted]|r" or ""
                        GameTooltip:AddLine("  |cff00aeff•|r " .. tostring(v.name or "Vendor") .. xy .. sTag, 0.95, 0.95, 0.95)
                    end
                    if (tonumber(z.bookCount) or 0) > 0 then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("|cff33dddd[Books & Manuals]|r Sold at this location:", 0.20, 0.88, 0.90)
                        local shownBk = 0
                        for _, rk in ipairs(z.recipeOrder or {}) do
                            local rItem = z.recipes and z.recipes[rk]
                            if type(rItem) == "table" and rItem.isBook == true and shownBk < 6 then
                                shownBk = shownBk + 1
                                GameTooltip:AddLine("  |cff33dddd[Book]|r " .. tostring(rItem.name) .. (rItem.prof and (" (" .. tostring(rItem.prof) .. ")") or ""), 0.78, 0.96, 1.0)
                            end
                        end
                    end
                    if z.hasBoP then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("|cffff4444[BoP]|r Contains Bind on Pickup recipe(s) — buy on crafter only:", 1.0, 0.45, 0.45)
                        local shownBoP = 0
                        for _, rk in ipairs(z.recipeOrder or {}) do
                            local rItem = z.recipes and z.recipes[rk]
                            if type(rItem) == "table" and rItem.bop == true and shownBoP < 6 then
                                shownBoP = shownBoP + 1
                                GameTooltip:AddLine("  |cffff4444[BoP]|r " .. tostring(rItem.name) .. (rItem.prof and (" (" .. tostring(rItem.prof) .. ")") or ""), 1.0, 0.80, 0.80)
                            end
                        end
                    end
                    if z.hasLimitedStock then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("|cffff9933[Limited Stock]|r Limited Stock (may be bought out — restocks on timer):", 1.0, 0.72, 0.25)
                        local shownLim = 0
                        for _, rk in ipairs(z.recipeOrder or {}) do
                            local rItem = z.recipes and z.recipes[rk]
                            if type(rItem) == "table" and rItem.limitedStock == true and shownLim < 6 then
                                shownLim = shownLim + 1
                                GameTooltip:AddLine("  |cffff9933[Limited Stock]|r " .. tostring(rItem.name) .. (rItem.prof and (" (" .. tostring(rItem.prof) .. ")") or ""), 1.0, 0.88, 0.65)
                            end
                        end
                    end
                    if z.hasEventOnly then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("|cffff77ff[Event-Only]|r Holiday / Seasonal Event Recipes (only available during active event):", 1.0, 0.55, 1.0)
                        local shownEv = 0
                        for _, rk in ipairs(z.recipeOrder or {}) do
                            local rItem = z.recipes and z.recipes[rk]
                            if type(rItem) == "table" and type(rItem.event) == "string" and rItem.event ~= "" and shownEv < 6 then
                                shownEv = shownEv + 1
                                GameTooltip:AddLine("  |cffff77ff[Event: " .. tostring(rItem.event) .. "]|r " .. tostring(rItem.name), 1.0, 0.80, 1.0)
                            end
                        end
                    end
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("Click to pin vendor in Trainer Locator (visual guidance).", 0.25, 0.95, 0.45)
                    GameTooltip:Show()
                end)
                locBtn:SetScript("OnLeave", function()
                    if GameTooltip then GameTooltip:Hide() end
                end)
                row.locBtn = locBtn

                local zTxt = locBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                zTxt:SetPoint("TOPLEFT", locBtn, "TOPLEFT", 6, -4)
                zTxt:SetPoint("TOPRIGHT", locBtn, "TOPRIGHT", -4, -4)
                zTxt:SetJustifyH("LEFT")
                if zTxt.SetWordWrap then zTxt:SetWordWrap(false) end
                if zTxt.SetMaxLines then zTxt:SetMaxLines(1) end
                row.zTxt = zTxt

                local vTxt = locBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                vTxt:SetPoint("TOPLEFT", zTxt, "BOTTOMLEFT", 0, -2)
                vTxt:SetPoint("TOPRIGHT", locBtn, "TOPRIGHT", -4, -18)
                vTxt:SetJustifyH("LEFT")
                if vTxt.SetWordWrap then vTxt:SetWordWrap(false) end
                if vTxt.SetMaxLines then vTxt:SetMaxLines(1) end
                row.vTxt = vTxt

                row.bars = {}
                for col = 1, 4 do
                    local pb = CreateRecipeMatrixBar(row, 114, 20)
                    pb:SetPoint("LEFT", row, "LEFT", 262 + (col - 1) * 122, 0)
                    row.bars[col] = pb
                end

                f.zoneRows[rowUsed] = row
            end

            row.locBtn.zObj = zObj
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
            row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
            if row.bg and row.bg.SetColorTexture then
                local vSpec = GetVendorMatrixThemeSpec()
                local rc = (rowUsed % 2 == 0)
                    and (vSpec.rowEvenColor or { 0.04, 0.10, 0.21, 0.58 })
                    or (vSpec.rowOddColor or { 0.04, 0.10, 0.21, 0.32 })
                row.bg:SetColorTexture(rc[1], rc[2], rc[3], rc[4])
            end

            local sightBadge = zObj.hasSighted and " |cff00ff00[Sighted]|r" or ""
            local wdBadge = zObj.isWorldDrop and "|cffa335ee[World Drop]|r " or ""
            local bopHubBadge = zObj.hasBoP and " |cffff4444[BoP]|r" or ""
            local limHubBadge = zObj.hasLimitedStock and " |cffff9933[Limited Stock]|r" or ""
            local bookHubBadge = ((tonumber(zObj.bookCount) or 0) > 0) and string.format(" |cff33dddd[%d Book%s]|r", zObj.bookCount, zObj.bookCount == 1 and "" or "s") or ""
            local locHead = zObj.isWorldDrop and (zObj.zone or "Azeroth") or (zObj.displayLocation or zObj.zone or "Unknown Zone")
            local pv = zObj.primaryVendor
            local coordTag = (pv and pv.x and pv.y) and string.format("(%.1f, %.1f) • ", tonumber(pv.x) or 0, tonumber(pv.y) or 0) or ""
            row.zTxt:SetText(wdBadge .. "|cffffd100" .. tostring(locHead) .. "|r" .. sightBadge)
            if zObj.isWorldDrop then
                row.vTxt:SetText(string.format("|cffaaaaaa%d drop recipe(s) • %s|r%s%s%s", #zObj.recipeOrder, tostring(zObj.farmingSummary or zObj.zone or "Farming Zone"), bookHubBadge, bopHubBadge, limHubBadge))
            else
                row.vTxt:SetText(string.format("|cffaaaaaa%s%d vendor(s) • %d item(s)|r%s%s%s", coordTag, zObj.vendorCount or 0, #zObj.recipeOrder, bookHubBadge, bopHubBadge, limHubBadge))
            end

            for col = 1, 4 do
                if pageChars[col] then
                    row.bars[col]:Show()
                    UpdateRecipeMatrixBar(row.bars[col], cells[col])
                else
                    row.bars[col]:Hide()
                end
            end

            row:Show()
            curY = curY + 40
        end
        end
    end

    for i = rowUsed + 1, #f.zoneRows do
        f.zoneRows[i]:Hide()
    end

    local viewH = (f.scroll and f.scroll.GetHeight and f.scroll:GetHeight()) or 360
    if viewH < 200 then viewH = 360 end
    child:SetSize(740, math.max(viewH, curY + 34))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end
    if f.scroll and f.scroll.GetVerticalScroll and f.scroll.GetVerticalScrollRange and f.scroll.SetVerticalScroll then
        local maxR = f.scroll:GetVerticalScrollRange() or 0
        if (f.scroll:GetVerticalScroll() or 0) > maxR then
            f.scroll:SetVerticalScroll(math.max(0, maxR))
        end
    end

    local realm, faction = NS:GetContextKeys()
    local modeLabel = (srcMode == "WORLD_DROPS" and "World Drops") or (srcMode == "ALL" and "Vendors + World Drops") or "Vendors"
    f.subtitle:SetText(string.format("%s (%s) [%s] — Click any row or bar to pin location (visual guidance).", tostring(realm), tostring(faction), modeLabel))
    f.footSummary:SetText(string.format("|cff00aeff%d Hubs|r (%d Sighted) • |cffffd100%d Unlearned|r (%s)", rowUsed, sightedZoneCount, totalUnlearnedVisible, VRA:GetLocationFilterDisplayLabel(activeLocFilter)))
end

-- ============================================================
-- FU-024: MERCHANT BoP BADGE & UNLEARNED-PROFESSION CONFIRMATION PROMPT
-- 100% Blizzard TOS Compliant: visual overlay + manual StaticPopupDialogs confirmation only.
-- Zero protected function hooks, zero automated BuyMerchantItem(), zero /run or /script.
-- ============================================================
VRA.merchantBoPUnlockedSlots = VRA.merchantBoPUnlockedSlots or {}
VRA.merchantBoPOverlays = VRA.merchantBoPOverlays or {}
VRA.merchantHooksInstalled = VRA.merchantHooksInstalled or false

if type(StaticPopupDialogs) == "table" then
    StaticPopupDialogs["WOWENGINE_CONFIRM_BOP_UNLEARNED_RECIPE"] = {
        text = "|cffff4444[BoP Warning — Unlearned Profession]|r\n\n|cffffd100%s|r\n\nThis pattern/recipe is |cffff4444Bind on Pickup (BoP)|r and requires |cff00aeff%s|r, which this character has |cffff4444NOT learned|r.\n\nYou will NOT be able to mail or trade it to an alt.\nUnlock this merchant slot so you can purchase it manually?",
        button1 = "Unlock Slot",
        button2 = _G.CANCEL or "Cancel",
        OnAccept = function(_, data)
            if type(data) == "table" and tonumber(data.slot) then
                VRA.merchantBoPUnlockedSlots[tonumber(data.slot)] = true
                if NS and type(NS.Print) == "function" then
                    NS:Print(string.format("|cffffd100BoP Guard Unlocked:|r %s unlocked for this merchant visit — right-click the item again to purchase manually.", tostring(data.name or "Recipe")))
                end
                pcall(VRA.UpdateMerchantBoPOverlays, VRA)
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

local function HideAllMerchantBoPOverlays()
    for _, ov in pairs(VRA.merchantBoPOverlays) do
        if type(ov) == "table" then
            if ov.badge and ov.badge.Hide then ov.badge:Hide() end
            if ov.guard and ov.guard.Hide then ov.guard:Hide() end
        end
    end
end

local function EnsureMerchantSlotOverlay(btnIndex, itemBtn)
    local ov = VRA.merchantBoPOverlays[btnIndex]
    if ov and ov.parent == itemBtn then return ov end

    -- Unified Specialty-Style BoP Recipe Pill Badge (FU-129: matches SpecialtyGearGuard pill & dual themes)
    local badge = CreateFrame("Frame", nil, itemBtn)
    badge:SetSize(34, 12)
    badge:SetPoint("TOPRIGHT", itemBtn, "TOPRIGHT", -1, -1)
    if badge.EnableMouse then badge:EnableMouse(false) end
    if badge.SetFrameLevel and itemBtn.GetFrameLevel then
        pcall(badge.SetFrameLevel, badge, (itemBtn:GetFrameLevel() or 5) + 6)
    end
    local bBorder = badge:CreateTexture(nil, "BACKGROUND")
    bBorder:SetPoint("TOPLEFT", badge, "TOPLEFT", -1, 1)
    bBorder:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", 1, -1)
    if bBorder.SetColorTexture then bBorder:SetColorTexture(1.00, 0.42, 0.42, 0.80) end
    local bBg = badge:CreateTexture(nil, "ARTWORK")
    bBg:SetAllPoints(badge)
    if bBg.SetColorTexture then bBg:SetColorTexture(0.03, 0.08, 0.14, 0.92) end
    local bTxt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bTxt:SetAllPoints(badge)
    bTxt:SetJustifyH("CENTER")
    bTxt:SetJustifyV("MIDDLE")
    if bTxt.SetWordWrap then bTxt:SetWordWrap(false) end
    if bTxt.SetMaxLines then bTxt:SetMaxLines(1) end
    if type(bTxt.SetFont) == "function" then
        local fPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        pcall(bTxt.SetFont, bTxt, fPath, 8, "OUTLINE")
    end
    bTxt:SetText("|cffff6b6bBoP Rec|r")
    badge.border = bBorder
    badge.bg = bBg
    badge.txt = bTxt
    badge:Hide()

    -- Manual Confirmation Guard Overlay (shown ONLY on BoP recipes for UNLEARNED professions; hidden for learned professions)
    local guard = CreateFrame("Button", nil, itemBtn)
    guard:SetAllPoints(itemBtn)
    if guard.SetFrameLevel and itemBtn.GetFrameLevel then
        pcall(guard.SetFrameLevel, guard, (itemBtn:GetFrameLevel() or 5) + 8)
    end
    guard:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local gHL = guard:CreateTexture(nil, "HIGHLIGHT")
    gHL:SetAllPoints(guard)
    if gHL.SetColorTexture then gHL:SetColorTexture(1.0, 0.25, 0.25, 0.22) end

    guard:SetScript("OnEnter", function(self)
        if not GameTooltip or not self._slotIdx then return end
        GameTooltip:SetOwner(itemBtn, "ANCHOR_RIGHT")
        if type(GameTooltip.SetMerchantItem) == "function" then
            pcall(GameTooltip.SetMerchantItem, GameTooltip, self._slotIdx)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("|cffff4444[BoP Warning]|r You have NOT learned |cffffd100%s|r!", tostring(self._reqProf or "this profession")), 1.0, 0.35, 0.35, true)
        GameTooltip:AddLine("Cannot be mailed or traded to alts. Click to confirm before purchasing.", 1.0, 0.82, 0.25, true)
        GameTooltip:Show()
    end)
    guard:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    guard:SetScript("OnClick", function(self)
        local slotIdx = self._slotIdx
        if not slotIdx then return end
        -- Extra guard: never fire BoP recipe purchase prompt while MailFrame is shown or MerchantFrame is closed
        if (_G.MailFrame and _G.MailFrame.IsShown and _G.MailFrame:IsShown())
            or not (_G.MerchantFrame and _G.MerchantFrame.IsShown and _G.MerchantFrame:IsShown()) then
            self:Hide()
            return
        end
        if IsModifiedClick and IsModifiedClick("CHATLINK") and GetMerchantItemLink then
            local okL, link = pcall(GetMerchantItemLink, slotIdx)
            if okL and link and ChatEdit_InsertLink then
                pcall(ChatEdit_InsertLink, link)
                return
            end
        end
        local profDesc = tostring(self._reqProf or "Unknown Profession")
        if tonumber(self._reqSkill) and tonumber(self._reqSkill) > 0 then
            profDesc = profDesc .. " (" .. tostring(tonumber(self._reqSkill)) .. ")"
        end
        if type(StaticPopup_Show) == "function" and type(StaticPopupDialogs) == "table" and StaticPopupDialogs["WOWENGINE_CONFIRM_BOP_UNLEARNED_RECIPE"] then
            StaticPopup_Show("WOWENGINE_CONFIRM_BOP_UNLEARNED_RECIPE", tostring(self._itemName or "BoP Recipe"), profDesc, {
                slot = slotIdx,
                name = self._itemName,
                prof = self._reqProf,
            })
        end
    end)
    guard:Hide()

    ov = { parent = itemBtn, badge = badge, guard = guard }
    VRA.merchantBoPOverlays[btnIndex] = ov
    return ov
end

local function SafeIsFrameShown(fr)
    if type(fr) ~= "table" then return false end
    if type(fr.IsForbidden) == "function" then
        local okF, forb = pcall(fr.IsForbidden, fr)
        if okF and forb then return false end
    end
    if type(fr.IsShown) == "function" then
        local okS, shown = pcall(fr.IsShown, fr)
        return okS and shown == true
    end
    return false
end

function VRA:UpdateMerchantBoPOverlays()
    local mf = _G.MerchantFrame
    -- Never show merchant BoP purchase overlays while MailFrame is open or MerchantFrame is hidden
    if SafeIsFrameShown(_G.MailFrame)
        or not SafeIsFrameShown(mf) or not GetMerchantNumItems then
        HideAllMerchantBoPOverlays()
        return
    end
    -- Skip Buyback tab (selectedTab == 2)
    if tonumber(mf.selectedTab) == 2 then
        HideAllMerchantBoPOverlays()
        return
    end

    local okNum, numItems = pcall(GetMerchantNumItems)
    if not okNum or type(numItems) ~= "number" or numItems <= 0 then
        HideAllMerchantBoPOverlays()
        return
    end

    local perPage = tonumber(_G.MERCHANT_ITEMS_PER_PAGE) or 10
    local page = tonumber(mf.page) or 1
    local offset = (page - 1) * perPage
    local playerProfs = GetPlayerAllProfessions()
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
    local isWoWTheme = (NS and NS.Theme and type(NS.Theme.GetMode) == "function" and NS.Theme:GetMode() == "wow")

    for i = 1, math.max(12, perPage) do
        local itemBtn = _G["MerchantItem" .. i .. "ItemButton"]
        local slotIdx = offset + i
        if type(itemBtn) == "table" and slotIdx >= 1 and slotIdx <= numItems then
            local itemName = nil
            if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
                local okM, info = pcall(C_MerchantFrame.GetItemInfo, slotIdx)
                if okM and type(info) == "table" then itemName = info.name end
            elseif GetMerchantItemInfo then
                local okM, n = pcall(GetMerchantItemInfo, slotIdx)
                if okM then itemName = n end
            end
            local link = GetMerchantItemLink and select(2, pcall(GetMerchantItemLink, slotIdx)) or nil
            if not itemName and link then itemName = C.ExtractItemName(link) end

            local isRecipe = false
            if itemName and not C.IsSecret(itemName) then
                local instType, classID = nil, nil
                if link then
                    local _, it, _, _, _, cid = C.GetItemInfoInstant(link)
                    instType, classID = it, tonumber(cid)
                end
                -- Strictly exclude Trade Goods / Cloth / Materials (e.g. Wool Cloth) from BoP recipe purchase prompts
                if classID ~= tradeGoodsClassID and instType ~= "Trade Goods" then
                    if classID == recipeClassID or instType == "Recipe" or IsRecipeItemName(itemName) then
                        isRecipe = true
                    end
                end
            end

            if isRecipe then
                local _, reqProf, reqSkill, tipBoP = InspectMerchantSlotTooltip(slotIdx)
                local itemID = link and C.ExtractItemID(link) or nil
                local rk = NormalizeRecipeKey(itemName)
                local catMeta = (rk and VRA.RECIPE_META_BY_KEY and VRA.RECIPE_META_BY_KEY[rk])
                    or (itemID and VRA.RECIPE_META_BY_ITEM_ID and VRA.RECIPE_META_BY_ITEM_ID[itemID]) or nil
                reqProf = NormalizeProfName(reqProf or (catMeta and catMeta.prof)) or reqProf
                reqSkill = tonumber(reqSkill) or (catMeta and tonumber(catMeta.reqSkill)) or nil
                local isBoP = (tipBoP == true) or (catMeta and catMeta.bop == true) or false

                if isBoP then
                    local ov = EnsureMerchantSlotOverlay(i, itemBtn)
                    local profShortMap = {
                        ["Tailoring"] = "BoP-Tail", ["Enchanting"] = "BoP-Ench", ["Blacksmithing"] = "BoP-BS",
                        ["Leatherworking"] = "BoP-LW", ["Alchemy"] = "BoP-Alch", ["Engineering"] = "BoP-Eng",
                        ["Cooking"] = "BoP-Cook", ["First Aid"] = "BoP-FA", ["Fishing"] = "BoP-Fish",
                    }
                    local shortLabel = (reqProf and profShortMap[reqProf]) or "BoP Rec"
                    if ov.badge then
                        local w = math.max(26, math.min(35, math.floor(#shortLabel * 4.1 + 4)))
                        ov.badge:SetWidth(w)
                        if ov.badge.txt then
                            ov.badge.txt:SetText("|cffff6b6b" .. shortLabel .. "|r")
                        end
                        if ov.badge.bg and ov.badge.bg.SetColorTexture then
                            if isWoWTheme then
                                ov.badge.bg:SetColorTexture(0.086, 0.071, 0.055, 0.94)
                            else
                                ov.badge.bg:SetColorTexture(0.03, 0.08, 0.14, 0.92)
                            end
                        end
                    end
                    ov.badge:Show()

                    local needsConfirm = (type(reqProf) == "string" and reqProf ~= "")
                        and (playerProfs[reqProf] == nil)
                        and (not VRA.merchantBoPUnlockedSlots[slotIdx])
                    if needsConfirm then
                        ov.guard._slotIdx = slotIdx
                        ov.guard._itemName = itemName
                        ov.guard._reqProf = reqProf
                        ov.guard._reqSkill = reqSkill
                        ov.guard:Show()
                    else
                        ov.guard:Hide()
                    end
                else
                    local ov = VRA.merchantBoPOverlays[i]
                    if ov then
                        if ov.badge then ov.badge:Hide() end
                        if ov.guard then ov.guard:Hide() end
                    end
                end
            else
                local ov = VRA.merchantBoPOverlays[i]
                if ov then
                    if ov.badge then ov.badge:Hide() end
                    if ov.guard then ov.guard:Hide() end
                end
            end
        else
            local ov = VRA.merchantBoPOverlays[i]
            if ov then
                if ov.badge then ov.badge:Hide() end
                if ov.guard then ov.guard:Hide() end
            end
        end
    end
end

function VRA:EnsureMerchantFrameBoPHooks()
    if VRA.merchantHooksInstalled or type(hooksecurefunc) ~= "function" then return end
    VRA.merchantHooksInstalled = true
    if type(_G.MerchantFrame_Update) == "function" then
        pcall(hooksecurefunc, "MerchantFrame_Update", function()
            pcall(VRA.UpdateMerchantBoPOverlays, VRA)
        end)
    end
    if type(_G.MerchantFrame_UpdateMerchantInfo) == "function" then
        pcall(hooksecurefunc, "MerchantFrame_UpdateMerchantInfo", function()
            pcall(VRA.UpdateMerchantBoPOverlays, VRA)
        end)
    end
    if NS and NS.Theme and type(NS.Theme.RegisterListener) == "function" then
        NS.Theme:RegisterListener("MerchantBoPOverlays", function()
            if _G.MerchantFrame and _G.MerchantFrame.IsShown and _G.MerchantFrame:IsShown() then
                pcall(VRA.UpdateMerchantBoPOverlays, VRA)
            end
        end)
    end
end

local vraBagScanPending = false
local vraBagScanIncludeBank = false
local vraBagScanDeferredCombat = false
local function ScheduleDebouncedBagRecipeScan(includeBank)
    if C and type(C.InvalidateLiveBagIndex) == "function" then
        C.InvalidateLiveBagIndex()
    end
    if includeBank then vraBagScanIncludeBank = true end
    -- P0 perf: defer full bag recipe scans during active combat looting
    if not includeBank and InCombatLockdown and InCombatLockdown() then
        vraBagScanDeferredCombat = true
        return
    end
    if vraBagScanPending then return end
    vraBagScanPending = true
    local function runScan()
        vraBagScanPending = false
        if not vraBagScanIncludeBank and InCombatLockdown and InCombatLockdown() then
            vraBagScanDeferredCombat = true
            return
        end
        local doBank = vraBagScanIncludeBank
        vraBagScanIncludeBank = false
        vraBagScanDeferredCombat = false
        local ok, changed = pcall(VRA.ScanOwnedBagAndBankRecipes, VRA, doBank)
        if ok and changed then
            pcall(VRA.PruneLearnedFromActiveAlerts, VRA)
            if VRA.matrixFrame and VRA.matrixFrame.IsShown and VRA.matrixFrame:IsShown() then
                pcall(VRA.RefreshRecipeMatrix, VRA)
            end
            -- Only rebuild MapPins when the player's owned recipe items actually changed (eliminates loot-lag!)
            if NS and NS.MapPins and type(NS.MapPins.SchedulePinRefresh) == "function" then
                local cfg = type(NS.MapPins.GetConfig) == "function" and NS.MapPins:GetConfig() or nil
                if cfg and (cfg.showWorldPins or cfg.showMinimapPins or (NS.MapPins.controlFrame and NS.MapPins.controlFrame:IsShown())) then
                    pcall(NS.MapPins.SchedulePinRefresh, NS.MapPins, true)
                end
            end
        elseif ok and NS and NS.WaveTracker and type(NS.WaveTracker.activePlacedPin) == "table" then
            pcall(VRA.CheckAndClearCompletedVendorPin, VRA)
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(1.25, runScan)
    else
        runScan()
    end
end

local vraEvents = CreateFrame("Frame")
pcall(vraEvents.RegisterEvent, vraEvents, "PLAYER_REGEN_ENABLED")
pcall(vraEvents.RegisterEvent, vraEvents, "NAME_PLATE_UNIT_ADDED")
pcall(vraEvents.RegisterEvent, vraEvents, "UNIT_NAME_UPDATE")
pcall(vraEvents.RegisterEvent, vraEvents, "ZONE_CHANGED_NEW_AREA")
pcall(vraEvents.RegisterEvent, vraEvents, "UPDATE_MOUSEOVER_UNIT")
pcall(vraEvents.RegisterEvent, vraEvents, "PLAYER_TARGET_CHANGED")
pcall(vraEvents.RegisterEvent, vraEvents, "MERCHANT_SHOW")
pcall(vraEvents.RegisterEvent, vraEvents, "MERCHANT_UPDATE")
pcall(vraEvents.RegisterEvent, vraEvents, "MERCHANT_CLOSED")
pcall(vraEvents.RegisterEvent, vraEvents, "MAIL_SHOW")
pcall(vraEvents.RegisterEvent, vraEvents, "TRADE_SKILL_SHOW")
pcall(vraEvents.RegisterEvent, vraEvents, "TRADE_SKILL_DATA_SOURCE_READY")
pcall(vraEvents.RegisterEvent, vraEvents, "CRAFT_SHOW")
pcall(vraEvents.RegisterEvent, vraEvents, "NEW_RECIPE_LEARNED")
pcall(vraEvents.RegisterEvent, vraEvents, "LEARNED_SPELL_IN_TAB")
pcall(vraEvents.RegisterEvent, vraEvents, "CHAT_MSG_SYSTEM")
pcall(vraEvents.RegisterEvent, vraEvents, "PLAYER_ENTERING_WORLD")
pcall(vraEvents.RegisterEvent, vraEvents, "UPDATE_FACTION")
pcall(vraEvents.RegisterEvent, vraEvents, "BAG_UPDATE_DELAYED")
pcall(vraEvents.RegisterEvent, vraEvents, "BANKFRAME_OPENED")
pcall(vraEvents.RegisterEvent, vraEvents, "PLAYERBANKSLOTS_CHANGED")
pcall(vraEvents.RegisterEvent, vraEvents, "GOSSIP_SHOW")
pcall(vraEvents.RegisterEvent, vraEvents, "PLAYER_SOFT_INTERACT_CHANGED")
pcall(vraEvents.RegisterEvent, vraEvents, "VIGNETTE_MINIMAP_UPDATED")
pcall(vraEvents.RegisterEvent, vraEvents, "VIGNETTES_UPDATED")
-- Debounced MERCHANT_UPDATE & top-level VRA event dispatcher (zero per-event closure allocations, FU-068)
local merchantOverlayPending = false
local function ScheduleMerchantBoPOverlayUpdate()
    if merchantOverlayPending then return end
    merchantOverlayPending = true
    local function doUpd()
        merchantOverlayPending = false
        pcall(VRA.UpdateMerchantBoPOverlays, VRA)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.08, doUpd)
    else
        doUpd()
    end
end

local merchantPinRecheckPending = false
local function ScheduleMerchantPinRecheck()
    if merchantPinRecheckPending then return end
    merchantPinRecheckPending = true
    local function doCheck()
        merchantPinRecheckPending = false
        pcall(VRA.ScanOwnedBagAndBankRecipes, VRA, false)
        if MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() then
            pcall(VRA.ScanOpenMerchant, VRA)
        end
        pcall(VRA.PruneLearnedFromActiveAlerts, VRA)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.15, doCheck)
    else
        doCheck()
    end
end

local function HandleVRAEvent(event, arg1)
    if event == "PLAYER_REGEN_ENABLED" then
        if vraBagScanDeferredCombat then
            vraBagScanDeferredCombat = false
            ScheduleDebouncedBagRecipeScan(false)
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if type(arg1) == "string" and arg1 ~= ""
            and not (InCombatLockdown and InCombatLockdown())
            and not (UnitCanAttack and UnitCanAttack("player", arg1))
            and not (UnitIsDead and UnitIsDead(arg1)) then
            VRA:HandleNameplateUnitAdded(arg1)
        end
    elseif event == "UNIT_NAME_UPDATE" then
        if type(arg1) == "string" and string.sub(arg1, 1, 9) == "nameplate"
            and not (InCombatLockdown and InCombatLockdown())
            and not (UnitCanAttack and UnitCanAttack("player", arg1))
            and not (UnitIsDead and UnitIsDead(arg1)) then
            VRA:CheckUnitVendor(arg1, "nameplate")
        end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        if not (InCombatLockdown and InCombatLockdown())
            and not (UnitIsPlayer and UnitIsPlayer("mouseover"))
            and not (UnitCanAttack and UnitCanAttack("player", "mouseover"))
            and not (UnitIsDead and UnitIsDead("mouseover")) then
            VRA:CheckUnitVendor("mouseover", "mouseover")
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if not (InCombatLockdown and InCombatLockdown())
            and not (UnitIsPlayer and UnitIsPlayer("target"))
            and not (UnitCanAttack and UnitCanAttack("player", "target"))
            and not (UnitIsDead and UnitIsDead("target")) then
            VRA:CheckUnitVendor("target", "target")
        end
    elseif event == "GOSSIP_SHOW" then
        local gUnit = (UnitExists and UnitExists("npc") and "npc") or "target"
        if not (UnitIsPlayer and UnitIsPlayer(gUnit))
            and not (UnitCanAttack and UnitCanAttack("player", gUnit))
            and not (UnitIsDead and UnitIsDead(gUnit)) then
            VRA:CheckUnitVendor(gUnit, "gossip")
        end
    elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
        if not (InCombatLockdown and InCombatLockdown())
            and not (UnitIsPlayer and UnitIsPlayer("softinteract"))
            and not (UnitCanAttack and UnitCanAttack("player", "softinteract"))
            and not (UnitIsDead and UnitIsDead("softinteract")) then
            VRA:CheckUnitVendor("softinteract", "softinteract")
        end
    elseif event == "VIGNETTE_MINIMAP_UPDATED" then
        if arg1 then
            VRA:ProcessVignetteGUID(arg1)
        else
            VRA:ScanActiveVignettes()
        end
    elseif event == "VIGNETTES_UPDATED" then
        VRA:ScanActiveVignettes()
    elseif event == "MERCHANT_SHOW" then
        VRA.merchantBoPUnlockedSlots = {}
        VRA:EnsureMerchantFrameBoPHooks()
        VRA:ScanOwnedBagAndBankRecipes(false)
        VRA:ScanOpenMerchant()
        VRA:InvalidateZoneDataCache()
        VRA:UpdateMerchantBoPOverlays()
        ScheduleMerchantBoPOverlayUpdate()
    elseif event == "MERCHANT_UPDATE" then
        ScheduleMerchantBoPOverlayUpdate()
        ScheduleMerchantPinRecheck()
    elseif event == "MERCHANT_CLOSED" or event == "MAIL_SHOW" then
        VRA.merchantBoPUnlockedSlots = {}
        HideAllMerchantBoPOverlays()
    elseif event == "BAG_UPDATE_DELAYED" then
        ScheduleDebouncedBagRecipeScan(false)
        if MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() then
            ScheduleMerchantPinRecheck()
        end
    elseif event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
        ScheduleDebouncedBagRecipeScan(true)
    elseif event == "CHAT_MSG_SYSTEM" then
        if type(arg1) == "string" and not C.IsSecret(arg1) then
            local lowMsg = string.lower(arg1)
            if string.find(lowMsg, "learned how to create", 1, true)
                or string.find(lowMsg, "learned a new", 1, true) then
                VRA:InvalidateRecipeStatusCache()
                VRA:InvalidateZoneDataCache()
                VRA:PruneLearnedFromActiveAlerts()
                if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
                    VRA:RefreshRecipeMatrix()
                end
            end
        end
    elseif event == "UPDATE_FACTION" then
        VRA:InvalidateReputationCache()
        VRA:ScanActivePlayerReputations(true)
        if VRA.frame and VRA.frame:IsShown() and type(VRA.activeAlerts) == "table" and #VRA.activeAlerts > 0 then
            RenderTopActiveAlert(false)
        end
        if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
            VRA:RefreshRecipeMatrix()
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        VRA:InvalidateReputationCache()
        VRA:ScanActivePlayerReputations(true)
        VRA:EnsureMerchantFrameBoPHooks()
        VRA:ReconcileCatalogSightings()
        VRA:InvalidateRecipeStatusCache()
        VRA:InvalidateZoneDataCache()
        ScheduleDebouncedBagRecipeScan(false)
        if C_Timer and C_Timer.After then
            C_Timer.After(1.5, function()
                pcall(VRA.ScanActiveNameplates, VRA)
                pcall(VRA.ScanActiveVignettes, VRA)
                pcall(VRA.CheckZoneMutedUnlearnedPrompt, VRA)
            end)
        else
            VRA:ScanActiveNameplates()
            pcall(VRA.ScanActiveVignettes, VRA)
            pcall(VRA.CheckZoneMutedUnlearnedPrompt, VRA)
        end
    else
        VRA:InvalidateRecipeStatusCache()
        VRA:ScanOpenTradeSkill()
        VRA:InvalidateZoneDataCache()
        VRA:PruneLearnedFromActiveAlerts()
        -- ERR-085: When a player learns a brand-new profession, reset per-NPC vendor cooldowns & scan nearby nameplates
        -- so recipe vendors right next to the player alert immediately regardless of level/skill!
        if event == "SKILL_LINES_CHANGED" then
            local curProfs = GetPlayerAllProfessions()
            local learnedNewProf = false
            if type(VRA._knownProfSet) == "table" then
                for pName in pairs(curProfs) do
                    if not VRA._knownProfSet[pName] then
                        learnedNewProf = true
                        break
                    end
                end
            end
            VRA._knownProfSet = {}
            for pName in pairs(curProfs) do VRA._knownProfSet[pName] = true end
            if learnedNewProf then
                VRA.npcCooldowns = {}
                pcall(VRA.ScanActiveNameplates, VRA)
                if NS.MapPins then
                    NS.MapPins.inRangeNow = {}
                    NS.MapPins.rangeAlertCooldowns = {}
                    NS.MapPins._lastRangeScanPos = nil
                end
            end
        end
        if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
            VRA:RefreshRecipeMatrix()
        end
        if NS.MapPins then
            if type(NS.MapPins.SchedulePinRefresh) == "function" then
                pcall(NS.MapPins.SchedulePinRefresh, NS.MapPins, true)
            elseif type(NS.MapPins.RefreshAllPins) == "function" then
                NS.MapPins.analysisCache = {}
                pcall(NS.MapPins.RefreshAllPins, NS.MapPins)
            end
        end
    end
end

vraEvents:SetScript("OnEvent", function(self, event, arg1)
    local ok, err = pcall(HandleVRAEvent, event, arg1)
    if not ok and NS and NS.RecordError then
        NS:RecordError("VendorRecipeAlert:" .. tostring(event), err)
    end
end)
