local addonName, NS = ...
NS.SpecialtyGearGuard = NS.SpecialtyGearGuard or {}
local SGG = NS.SpecialtyGearGuard
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

-- ============================================================
-- FU-120 / FU-121 / FU-129: UNIFIED SPECIALTY GEAR, AQUATIC, SPECIAL-USE,
-- BOP RECIPE & DARKMOON FAIRE TAGGER & SELL / DISENCHANT / DELETE GUARD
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
--   * Zero false positives on combat stat trinkets/gear or disposable stackable potions/elixirs/consumables.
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

-- Verified Classic / WoW: Forever 1.60.1 Profession Tools, Rods & Iconic Profession Gear (category = "prof")
local KNOWN_PROF_GEAR_BY_ID = {
    -- Enchanting Rods
    [6218]  = "EnchRod", -- Runed Copper Rod
    [6339]  = "EnchRod", -- Runed Silver Rod
    [11130] = "EnchRod", -- Runed Golden Rod
    [11145] = "EnchRod", -- Runed Truesilver Rod
    [16207] = "EnchRod", -- Runed Arcanite Rod
    -- Gathering & Crafting Tools
    [2901]  = "Mine",    -- Mining Pick
    [7005]  = "Skin",    -- Skinning Knife
    [5956]  = "BS",      -- Blacksmith Hammer
    [6219]  = "Eng",     -- Arclight Spanner
    [10498] = "Eng",     -- Gyromatic Micro-Adjustor
    [9149]  = "Alch",    -- Philosopher's Stone
    -- Fishing Poles (Verified Forever 1.60.1)
    [6256]  = "Fish",    -- Fishing Pole
    [6365]  = "Fish+5",  -- Strong Fishing Pole
    [6366]  = "Fish+15", -- Darkwood Fishing Pole
    [6367]  = "Fish+20", -- Big Iron Fishing Pole
    [12225] = "Fish+3",  -- Blump Family Fishing Pole
    [19022] = "Fish+25", -- Nat Pagle's Extreme Angler FC-5000
    -- Iconic Profession-Buff Armor & Weapons
    [7349]  = "Herb+5",  -- Herbalist's Gloves
    [19727] = "Herb",    -- Bloodscythe
    [12709] = "Skin+5",  -- Pip's Skinner
    [12738] = "Skin+10", -- Finkle's Skinner
    [19901] = "Skin+10", -- Zulian Slicer
    [9375]  = "Mine+7",  -- Expert Goldminer's Helmet
    [10542] = "Mine+5",  -- Goblin Mining Helmet
    [19972] = "Fish+5",  -- Lucky Fishing Hat
    [19969] = "Fish+5",  -- Nat Pagle's Extreme Fishing Boots
}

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
    "WWalk", "Breath", "Swim+", "BoP Rec", "DMF REP",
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
-- MULTI-LAYER TOOLTIP & METADATA CLASSIFIER (FU-120 / FU-121 / FU-129)
-- ============================================================

local function ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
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
        if bag ~= nil and slot ~= nil and type(C_TooltipInfo.GetBagItem) == "function" then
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
            if bag ~= nil and slot ~= nil and type(tip.SetBagItem) == "function" then
                okSet = pcall(tip.SetBagItem, tip, bag, slot)
            elseif invSlot ~= nil and type(tip.SetInventoryItem) == "function" then
                okSet = pcall(tip.SetInventoryItem, tip, "player", invSlot)
            elseif type(itemLink) == "string" and itemLink ~= "" and type(tip.SetHyperlink) == "function" then
                okSet = pcall(tip.SetHyperlink, tip, itemLink)
            end
            if okSet then
                local nLines = (tip.NumLines and tip:NumLines()) or 0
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

local function ResolveBoPRecipeSpecialty(bag, slot, invSlot, itemLink, numID, meta, lines)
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

    lines = lines or ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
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
local function ResolveDarkmoonSpecialty(bag, slot, invSlot, itemLink, numID, meta, lines)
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
        local tipLines = lines or ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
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
function SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot)
    local db = EnsureSpecialtyDB()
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

    -- 3A. O(1) Hyperlink Profession enchantID lookup (+2/+5 Herb, +2/+5 Fish, +2/+5 Mine, +5 Skin)
    if enchantID and enchantID > 0 and PROF_ENCHANT_ID_TAGS[enchantID] then
        return PROF_ENCHANT_ID_TAGS[enchantID], "auto", sig, "prof", "Auto Profession Enchant"
    end

    -- 3B. Known Profession Tools, Enchanting Rods, Fishing Poles & Iconic Profession Gear
    if KNOWN_PROF_GEAR_BY_ID[numID] then
        return KNOWN_PROF_GEAR_BY_ID[numID], "auto", sig, "prof", "Auto Profession Gear"
    end

    local meta = GetNormalizedItemMetadata(itemLink, numID)
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    if meta.classID == weaponClassID and (meta.subClassID == 20 or string.lower(tostring(meta.itemSubType or "")) == "fishing poles") then
        local lines = ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
        local tipTag = ExtractProfessionBonusFromTooltipLines(lines)
        return tipTag or "Fish", "auto", sig, "prof", "Auto Fishing Pole"
    end

    -- 3C. Darkmoon Faire & Darkmoon Rep Turn-Ins (O(1) ID lookup + dynamic Forever card/deck/fortune fallback)
    if SGG:IsDarkmoonEnabled() then
        local dmfTag, dmfInfo = ResolveDarkmoonSpecialty(bag, slot, invSlot, itemLink, numID, meta, nil)
        if dmfTag then
            return dmfTag, "auto_dmf", sig, "darkmoon", BuildDarkmoonTooltipDetail(dmfInfo)
        end
    end

    -- 3D. Unified Bind-on-Pickup Recipes (bag, bank, or hyperlink)
    if SGG:IsBoPRecipesEnabled() then
        local bopTag, bopInfo = ResolveBoPRecipeSpecialty(bag, slot, invSlot, itemLink, numID, meta, nil)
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

    -- 3F. Cached Tooltip Line Scan for Wearable Gear & Reusable Non-Consumable Utility Items
    local lines = nil
    if not meta.isEquipGear then
        -- Check eligibility before reading tooltip for obvious consumables/trade goods
        local consumableClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
        local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
        if meta.classID == consumableClassID or meta.itemType == "Consumable"
            or meta.classID == tradeGoodsClassID or meta.itemType == "Trade Goods"
            or (meta.maxStack and meta.maxStack > 1) then
            return nil, nil, sig, nil, nil
        end
        lines = ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
        -- Also check dynamic Darkmoon card/deck tooltip lines on custom Forever items whose name didn't contain "Darkmoon"
        if SGG:IsDarkmoonEnabled() and #lines > 0 then
            local dmfTag, dmfInfo = ResolveDarkmoonSpecialty(bag, slot, invSlot, itemLink, numID, meta, lines)
            if dmfTag then
                return dmfTag, "auto_dmf", sig, "darkmoon", BuildDarkmoonTooltipDetail(dmfInfo)
            end
        end
        if not IsEligibleForUtilityScan(meta, lines) then
            return nil, nil, sig, nil, nil
        end
    end

    local cached = SGG.autoTagCache[sig]
    if cached == nil then
        lines = lines or ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
        if #lines > 0 then
            -- Custom Forever Darkmoon card/deck tooltip check on equippable/misc items too
            local dmfTipTag, dmfTipInfo = ResolveDarkmoonSpecialty(bag, slot, invSlot, itemLink, numID, meta, lines)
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
        if cached.profTag then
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
function SGG:IsItemProtected(bag, slot, itemLink, itemID, invSlot)
    if not SGG:IsEnabled() then return false, nil, nil, nil, nil end
    local tag, src, sig, cat, detail = SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot)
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
    local dmfTag = ResolveDarkmoonSpecialty(nil, nil, nil, itemLink, numID, nil, nil)
    return dmfTag ~= nil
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
    if cat == "aquatic" or low == "wwalk" or low == "breath" or string.sub(low, 1, 4) == "swim" then
        return "|cff38bdf8", 0.22, 0.74, 0.97
    end
    if cat == "use" or low == "port" or low == "fall" or low == "stealth" or low == "gadget" then
        return "|cffa78bfa", 0.65, 0.55, 0.98
    end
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

local function ResolveBagAndSlotFromButton(btn, fallbackBagID)
    if type(btn) ~= "table" then return nil, nil end
    if type(btn.GetBagID) == "function" and type(btn.GetID) == "function" then
        local okB, b = pcall(btn.GetBagID, btn)
        local okS, s = pcall(btn.GetID, btn)
        if okB and okS and type(b) == "number" and type(s) == "number" and s > 0 then
            return b, s
        end
    end
    local slotID = (type(btn.GetID) == "function") and select(2, pcall(btn.GetID, btn)) or nil
    if type(slotID) ~= "number" or slotID <= 0 then
        return nil, nil
    end
    if type(fallbackBagID) == "number" then
        return fallbackBagID, slotID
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
    local tag, src, sig, cat = SGG:ResolveItemSpecialty(bagID, slotID, link, itemID, nil)

    if not tag or tag == "" then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        ReleaseGuardForBtn(itemBtn)
        return
    end

    -- 1. Render passive corner tag pill + color-matched 1px accent border (fits 37x37 bag/bank slot cleanly!)
    local badge = GetOrCreatePassiveSpecialtyBadge(itemBtn)
    local shortDisp = string.sub(tag, 1, 8)
    local w = math.max(24, math.min(35, math.floor(#shortDisp * 4.1 + 4)))
    badge:SetWidth(w)
    local hex, br, bgc, bb = FormatTagColorHex(tag, src, cat)
    if badge.border and badge.border.SetColorTexture then
        badge.border:SetColorTexture(br, bgc, bb, 0.78)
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

local function RefreshContainerFrameSpecialty(cf, forcedBagID)
    if type(cf) ~= "table" or SafeIsForbiddenFrame(cf) or not SafeIsShown(cf) then return end
    local cfBagID = forcedBagID
    if cfBagID == nil and type(cf.GetID) == "function" and cf ~= _G.ContainerFrameCombinedBags then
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

    for i = 1, 13 do
        local cf = _G["ContainerFrame" .. i]
        if cf and SafeIsShown(cf) then
            pcall(RefreshContainerFrameSpecialty, cf, nil)
        end
    end
    if _G.ContainerFrameCombinedBags and SafeIsShown(_G.ContainerFrameCombinedBags) then
        pcall(RefreshContainerFrameSpecialty, _G.ContainerFrameCombinedBags, nil)
    end
    if _G.BankFrame and SafeIsShown(_G.BankFrame) then
        local baseBankID = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
        for slot = 1, 48 do
            local bBtn = _G["BankFrameItem" .. slot]
            if bBtn and SafeIsShown(bBtn) then
                pcall(SGG.UpdateBagButtonSpecialty, SGG, bBtn, baseBankID)
            end
        end
    end
    if _G.BankPanel and SafeIsShown(_G.BankPanel) and type(_G.BankPanel.EnumerateValidItems) == "function" then
        pcall(RefreshContainerFrameSpecialty, _G.BankPanel, nil)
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

function SGG:AppendSpecialtyTooltipLine(tooltip, bag, slot, invSlot, itemLink, itemID)
    if type(tooltip) ~= "table" or type(tooltip.AddLine) ~= "function" then return end
    if TooltipHasNeedle(tooltip, "WOWEngine Specialty") then return end

    if not itemLink and type(tooltip.GetItem) == "function" then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok and type(link) == "string" then
            itemLink = link
        end
    end

    local tag, src, _, cat, detail = SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot)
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

    local function consider(link, itemID, locLabel, bag, slot, invSlot)
        if not link and not itemID then return end
        local numID, _, _, sig = SGG:ParseLinkParts(link, itemID)
        if not sig or seenSig[sig] then return end
        local tag, src, _, cat = SGG:ResolveItemSpecialty(bag, slot, link, numID, invSlot)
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
                consider(eqLink, nil, "Equipped", nil, nil, inv)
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
                    consider(link, nil, string.format("Bag %d:%d", bag, slot), bag, slot, nil)
                end
            end
        end
        -- 2B. Open Bank Vault (-1) & Bank Bags (6..13) when Bank is open
        if _G.BankFrame and SafeIsShown(_G.BankFrame) then
            local baseBankID = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
            local bSlots = C.GetContainerNumSlots(baseBankID) or 0
            for slot = 1, bSlots do
                local link = C.GetContainerItemLink(baseBankID, slot)
                if link then
                    consider(link, nil, string.format("Bank:%d", slot), baseBankID, slot, nil)
                end
            end
            for bag = 6, 13 do
                local nSlots = C.GetContainerNumSlots(bag) or 0
                for slot = 1, nSlots do
                    local link = C.GetContainerItemLink(bag, slot)
                    if link then
                        consider(link, nil, string.format("BankBag %d:%d", bag - 5, slot), bag, slot, nil)
                    end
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
    { key = "all",        label = "All",    btnName = "WOWEngineSpecialtyCatAllBtn",    width = 72 },
    { key = "prof",       label = "Prof",   btnName = "WOWEngineSpecialtyCatProfBtn",   width = 72 },
    { key = "speed",      label = "Speed",  btnName = "WOWEngineSpecialtyCatSpeedBtn",  width = 73 },
    { key = "aquatic",    label = "Water",  btnName = "WOWEngineSpecialtyCatWaterBtn",  width = 73 },
    { key = "use",        label = "Use",    btnName = "WOWEngineSpecialtyCatUseBtn",    width = 72 },
    { key = "bop_recipe", label = "BoP",    btnName = "WOWEngineSpecialtyCatBoPBtn",    width = 72 },
    { key = "darkmoon",   label = "DMF",    btnName = "WOWEngineSpecialtyCatDMFBtn",    width = 73 },
    { key = "custom",     label = "Custom", btnName = "WOWEngineSpecialtyCatCustomBtn", width = 73 },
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
        bop_recipe = 0, darkmoon = 0, custom = 0, untagged = 0,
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
    lbl:SetWidth(94)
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
    f:SetSize(640, 512)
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
    titleFS:SetText("|cff00aeffWOWEngine|r Specialty Item, BoP Recipe & Darkmoon Guard")
    f.titleFS = titleFS

    local closeBtn = CreateFrame("Button", "WOWEngineSpecialtyMgrCloseBtn", f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- Toolbar Row 1: Master Guard Toggle + Untagged Toggle + Re-Lock Session (y = -48, h = 24; x = 16..624)
    local toggleGuardBtn = CreateFrame("Button", "WOWEngineSpecialtyToggleBtn", f, "UIPanelButtonTemplate")
    toggleGuardBtn:SetSize(196, 24)
    toggleGuardBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -48)
    toggleGuardBtn:SetScript("OnClick", function()
        SGG:SetEnabled(not SGG:IsEnabled(), true)
    end)
    f.toggleGuardBtn = toggleGuardBtn

    local filterBtn = CreateFrame("Button", "WOWEngineSpecialtyFilterBtn", f, "UIPanelButtonTemplate")
    filterBtn:SetSize(132, 24)
    filterBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 352, -48)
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
    resetUnlocksBtn:SetSize(132, 24)
    resetUnlocksBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 492, -48)
    FitSingleLineBtn(resetUnlocksBtn, "Re-Lock Session")
    resetUnlocksBtn:SetScript("OnClick", function()
        SGG.unlockedSellKeys = {}
        SGG.unlockedDisenchantKeys = {}
        SGG.unlockedDeleteKeys = {}
        SGG:RefreshAllVisibleBags()
        if NS and NS.Print then NS:Print("|cff00ff88Re-locked all session-unlocked specialty items.|r") end
    end)

    -- Toolbar Row 2: 5 Independent Auto-Protection Category Checkboxes (y = -77, h = 20; 0 overlaps!)
    f.speedBonusesCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtySpeedCB", 16, -77, "Speed/Mount",
        "Movement & Mount Speed Gear",
        "Auto-tags Minor Speed, Mithril Spurs, Riding Skill, Goblin/Gnomish Rocket Boots, Nifty Stopwatch, Carrot on a Stick & equippable speed gear.",
        function(v) SGG:SetSpeedBonusesEnabled(v, true) end
    )
    f.aquaticCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyAquaticCB", 138, -77, "Water/Swim",
        "Water Walking, Underwater Breathing & Swim Speed",
        "Auto-tags On-Use & Equip Water-Walking gear (WWalk), Underwater Breathing gear (Breath: Hydrocane, Deepdive Helmet, Band of Icy Depths) & Swim Speed gear (Swim+: Azure Silk Belt).",
        function(v) SGG:SetAquaticEnabled(v, true) end
    )
    f.specialUseCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyUseCB", 260, -77, "Special Use",
        "Situational Use: / Equip: Utility Gear & Gadgets",
        "Auto-tags Teleport/Recall gear (Port), Parachute/Slow-Fall gear (Fall), Stealth/Detection gear (Stealth), and Jumper Cables, Reflectors, Mind Control Cap, Net-o-Matic, PvP Insignias & Disguises (Gadget).",
        function(v) SGG:SetSpecialUseEnabled(v, true) end
    )
    f.bopRecipesCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyBoPCB", 382, -77, "BoP Recipes",
        "Bind-on-Pickup Recipes & Blueprints",
        "Auto-tags Soulbound / Bind-on-Pickup recipes (BoP-Tail, BoP-Ench, BoP-BS, BoP-LW, BoP-Alch, BoP-Eng, BoP-Cook, BoP-FA, BoP Rec) with Learnable / Already Known / Wrong Profession tooltip info.",
        function(v) SGG:SetBoPRecipesEnabled(v, true) end
    )
    f.darkmoonCB = CreateManagerFilterCheckbox(
        f, "WOWEngineSpecialtyDMFCB", 504, -77, "Darkmoon",
        "Darkmoon Faire & Reputation Turn-Ins",
        "Auto-tags all 21 Darkmoon Faire Rep turn-ins (including Grey beast drops — protected from grey auto-sell & Guild Bank trash!), Prize Tickets, Darkmoon Cards, Decks, Fortunes & Prizes.",
        function(v) SGG:SetDarkmoonEnabled(v, true) end
    )

    -- Category Filter Bar Row 3: 8 Tabs across 608px (y = -104, h = 22)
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

    -- List Panel (x = 16, y = -132, w = 608, h = 328)
    local listPanel = CreateFrame("Frame", "WOWEngineSpecialtyListPanel", f, template)
    listPanel:SetSize(608, 328)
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
        row:SetSize(588, 30)
        row:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 10, -10 - (i - 1) * 33)

        local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameFS:SetPoint("LEFT", row, "LEFT", 4, 0)
        nameFS:SetWidth(284)
        nameFS:SetJustifyH("LEFT")
        LockSingleLineFS(nameFS)
        row.nameFS = nameFS

        local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusFS:SetPoint("LEFT", nameFS, "RIGHT", 6, 0)
        statusFS:SetWidth(150)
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
    hintFS:SetText("|cffbbbbbbCtrl+Alt+Click any item in your bags to set or edit its Specialty Tag!|r")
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
-- HOOKS & EVENT WIRING
-- ============================================================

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
        for i = 1, 13 do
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
        if type(_G.BankFrameItemButton_Update) == "function" then
            pcall(hooksecurefunc, "BankFrameItemButton_Update", function(btn)
                if btn and SafeIsShown(btn) then
                    local baseBankID = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
                    pcall(SGG.UpdateBagButtonSpecialty, SGG, btn, baseBankID)
                end
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetBagItem) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetBagItem", function(tt, bag, slot)
                if tt == _G.GameTooltip then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, bag, slot, nil, nil, nil)
                end
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetInventoryItem) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetInventoryItem", function(tt, unit, invSlot)
                if tt == _G.GameTooltip and unit == "player" then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, nil, nil, invSlot, nil, nil)
                end
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetHyperlink) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetHyperlink", function(tt, link)
                if tt == _G.GameTooltip and type(link) == "string" then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, nil, nil, nil, link, nil)
                end
            end)
        end
    end

    if _G.TooltipDataProcessor and type(_G.TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        pcall(_G.TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip == _G.GameTooltip or tooltip == _G.ItemRefTooltip then
                local id = (type(data) == "table") and tonumber(data.id) or nil
                local link = (type(data) == "table" and type(data.hyperlink) == "string") and data.hyperlink or nil
                pcall(SGG.AppendSpecialtyTooltipLine, SGG, tooltip, nil, nil, nil, link, id)
            end
        end)
    end
end

local sggEventFrame = CreateFrame("Frame")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_LOGIN")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_ENTERING_WORLD")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "BAG_UPDATE_DELAYED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "BANKFRAME_OPENED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYERBANKSLOTS_CHANGED")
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
        or event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        SGG:ScheduleRefresh()
    end
end)
