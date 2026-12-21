local addonName, NS = ...
-- ============================================================================
-- ForeverBarkerData.lua — Verified WoW: Forever (1.60.1 / Interface 16001)
-- Profession Definitions & Icons, Craftable Cooldowns, Hub City Normalization,
-- Verified 1.60.1.71139 BiS Enchant (102) & Food (118) Catalogs, Spec Weights,
-- and Class Armor/Weapon Equip Proficiency Tables.
-- Verified directly against live Forever 1.60.1.71139 client data (zero
-- unverified IDs, zero expansion bleed, 100% Horde & Alliance parity).
-- Zero external dependencies | Strictly WoW: Forever 1.60.1 | MIT License
-- ============================================================================

local existingMod = _G.WOWEngineModules and _G.WOWEngineModules["ForeverBarker"]
if (_G.ForeverBarkerLoaded and type(_G.ForeverBarker) == "table")
    or (type(existingMod) == "table" and type(existingMod.api) == "table")
then
    return
end

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local str_lower, str_find, str_gsub, str_sub, str_match = string.lower, string.find, string.gsub, string.sub, string.match
local math_floor, math_max = math.floor, math.max
local tbl_insert, tbl_concat, tbl_sort = table.insert, table.concat, table.sort

local Data = {}
Data.VERSION = "1.5.0.01"

-- 8 Core Craft & Service Professions (bitmask-encoded for compact <= 254B P2P beacons)
Data.PROFESSIONS = {
    { key = "ENCHANTING",     bit = 1,   name = "Enchanting",     short = "Ench", hex = "c084fc", icon = "Interface\\Icons\\Trade_Engraving" },
    { key = "ALCHEMY",        bit = 2,   name = "Alchemy",        short = "Alch", hex = "4cff88", icon = "Interface\\Icons\\Trade_Alchemy" },
    { key = "BLACKSMITHING",  bit = 4,   name = "Blacksmithing",  short = "BS",   hex = "f59e0b", icon = "Interface\\Icons\\Trade_BlackSmithing" },
    { key = "TAILORING",      bit = 8,   name = "Tailoring",      short = "Tail", hex = "38bdf8", icon = "Interface\\Icons\\Trade_Tailoring" },
    { key = "LEATHERWORKING", bit = 16,  name = "Leatherworking", short = "LW",   hex = "d97706", icon = "Interface\\Icons\\Trade_LeatherWorking" },
    { key = "ENGINEERING",    bit = 32,  name = "Engineering",    short = "Eng",  hex = "94a3b8", icon = "Interface\\Icons\\Trade_Engineering" },
    { key = "COOKING",        bit = 64,  name = "Cooking",        short = "Cook", hex = "fb7185", icon = "Interface\\Icons\\INV_Misc_Food_15" },
    { key = "LOCKPICKING",    bit = 128, name = "Lockpicking",    short = "Lock", hex = "fff468", icon = "Interface\\Icons\\Spell_Nature_MoonKey" },
}

local PROF_BY_KEY = {}
local PROF_BY_NAME_LOW = {}
for i = 1, #Data.PROFESSIONS do
    local p = Data.PROFESSIONS[i]
    PROF_BY_KEY[p.key] = p
    PROF_BY_NAME_LOW[str_lower(p.name)] = p
end

-- Verified WoW: Forever (1.60.1.71139) Craftable Profession Cooldowns
-- kind = "spell" uses GetSpellCooldown(spellID); kind = "item" uses GetItemCooldown(itemID)
Data.COOLDOWNS = {
    -- Primary Marketable Cooldowns (bits 1..8)
    { bit = 1,    key = "arcanite",  name = "Transmute: Arcanite",           prof = "ALCHEMY",        kind = "spell", id = 17187,   outputID = 12360,  cdSecs = 169200, primary = true },
    { bit = 2,    key = "legionite", name = "Transmute: Legionite",          prof = "ALCHEMY",        kind = "spell", id = 1317279, outputID = 251290, cdSecs = 169200, primary = true },
    { bit = 4,    key = "mooncloth", name = "Mooncloth",                     prof = "TAILORING",      kind = "spell", id = 18560,   outputID = 14342,  cdSecs = 342000, primary = true },
    { bit = 8,    key = "salt",      name = "Salt Shaker (Deeprock)",        prof = "LEATHERWORKING", kind = "item",  id = 15846,   outputID = 15409,  cdSecs = 255600, primary = true },
    -- Secondary Alchemy Transmute Cooldowns (bits 16..32768)
    { bit = 16,   key = "air_fire",  name = "Transmute: Air to Fire",        prof = "ALCHEMY",        kind = "spell", id = 17559,   cdSecs = 82800, primary = false },
    { bit = 32,   key = "ear_life",  name = "Transmute: Earth to Life",      prof = "ALCHEMY",        kind = "spell", id = 17566,   cdSecs = 82800, primary = false },
    { bit = 64,   key = "ear_wat",   name = "Transmute: Earth to Water",     prof = "ALCHEMY",        kind = "spell", id = 17561,   cdSecs = 82800, primary = false },
    { bit = 128,  key = "fir_ear",   name = "Transmute: Fire to Earth",      prof = "ALCHEMY",        kind = "spell", id = 17560,   cdSecs = 82800, primary = false },
    { bit = 256,  key = "lif_ear",   name = "Transmute: Life to Earth",      prof = "ALCHEMY",        kind = "spell", id = 17565,   cdSecs = 82800, primary = false },
    { bit = 512,  key = "und_wat",   name = "Transmute: Undeath to Water",   prof = "ALCHEMY",        kind = "spell", id = 17563,   cdSecs = 82800, primary = false },
    { bit = 1024, key = "wat_air",   name = "Transmute: Water to Air",       prof = "ALCHEMY",        kind = "spell", id = 17562,   cdSecs = 82800, primary = false },
    { bit = 2048, key = "wat_und",   name = "Transmute: Water to Undeath",   prof = "ALCHEMY",        kind = "spell", id = 17564,   cdSecs = 82800, primary = false },
    { bit = 4096, key = "ele_fire",  name = "Transmute: Elemental Fire",     prof = "ALCHEMY",        kind = "spell", id = 25146,   cdSecs = 600,   primary = false },
    { bit = 8192, key = "iron_gold", name = "Transmute: Iron to Gold",       prof = "ALCHEMY",        kind = "spell", id = 11479,   cdSecs = 3600,  primary = false },
    { bit = 16384,key = "mith_ts",   name = "Transmute: Mithril to Truesilver", prof = "ALCHEMY",     kind = "spell", id = 11480,   cdSecs = 3600,  primary = false },
    { bit = 32768,key = "ony_scale", name = "Refined Scale of Onyxia",       prof = "ALCHEMY",        kind = "spell", id = 22430,   cdSecs = 7200,  primary = false },
}

-- Verified WoW: Forever (1.60.1 / Interface 16001) Lockbox & Locked Chest Skill Tiers
Data.LOCK_TIERS = { 0, 70, 125, 175, 225, 250, 300 }
Data.DUNGEON_DOORS_SUMMARY = "SM 175 / BRD 280 / Scholo 280 / Strat 300 / DM 300"

Data.LOCKBOXES = {
    { match = "ornate bronze lockbox",    name = "Ornate Bronze Lockbox",    skill = 1 },
    { match = "heavy bronze lockbox",     name = "Heavy Bronze Lockbox",     skill = 70 },
    { match = "strong iron lockbox",      name = "Strong Iron Lockbox",      skill = 125 },
    { match = "iron lockbox",             name = "Iron Lockbox",             skill = 125 },
    { match = "reinforced steel lockbox", name = "Reinforced Steel Lockbox", skill = 175 },
    { match = "steel lockbox",            name = "Steel Lockbox",            skill = 175 },
    { match = "mithril lockbox",          name = "Mithril Lockbox",          skill = 175 },
    { match = "sturdy locked chest",      name = "Sturdy Locked Chest",      skill = 175 },
    { match = "ironbound locked chest",   name = "Ironbound Locked Chest",   skill = 175 },
    { match = "thorium lockbox",          name = "Thorium Lockbox",          skill = 225 },
    { match = "eternium lockbox",         name = "Eternium Lockbox",         skill = 225 },
    { match = "reinforced locked chest",  name = "Reinforced Locked Chest",  skill = 250 },
    { match = "battered junkbox",         name = "Battered Junkbox",         skill = 1 },
    { match = "worn junkbox",             name = "Worn Junkbox",             skill = 75 },
    { match = "sturdy junkbox",           name = "Sturdy Junkbox",           skill = 175 },
    { match = "heavy junkbox",            name = "Heavy Junkbox",            skill = 250 },
}

function Data:MatchLockboxByName(itemName)
    if type(itemName) ~= "string" or itemName == "" then return nil, nil end
    local low = str_lower(itemName)
    for i = 1, #Data.LOCKBOXES do
        local lb = Data.LOCKBOXES[i]
        if str_find(low, lb.match, 1, true) then
            return lb.skill, lb.name
        end
    end
    return nil, nil
end

function Data:GetTierForSkill(skill)
    local req = math_floor(tonumber(skill) or 0)
    if req <= 0 then return 0 end
    local tiers = Data.LOCK_TIERS
    for i = #tiers, 1, -1 do
        if req >= tiers[i] then
            return tiers[i]
        end
    end
    return 0
end

-- Major City & Hub Normalization (Horde, Alliance, Neutral + Forever Exclusive Hubs)
local CITY_HUBS = {
    ["stormwind city"]   = "Stormwind City",
    ["stormwind"]        = "Stormwind City",
    ["ironforge"]        = "Ironforge",
    ["darnassus"]        = "Darnassus",
    ["orgrimmar"]        = "Orgrimmar",
    ["thunder bluff"]    = "Thunder Bluff",
    ["undercity"]        = "Undercity",
    ["silvermoon city"]  = "Silvermoon City",
    ["the exodar"]       = "The Exodar",
    ["exodar"]           = "The Exodar",
    ["booty bay"]        = "Booty Bay",
    ["gadgetzan"]        = "Gadgetzan",
    ["everlook"]         = "Everlook",
    ["ratchet"]          = "Ratchet",
    ["zephras isle"]     = "Zephras Isle",
    ["shen'dar village"] = "Shen'dar Village",
    ["valanaar"]         = "Valanaar",
    ["the riverglades"]  = "The Riverglades",
    ["farholde keep"]    = "Farholde Keep",
    ["rog'mar"]          = "Rog'mar",
    ["mount hyjal"]      = "Mount Hyjal",
    ["malorne's retreat"]= "Malorne's Retreat",
}

function Data:GetProfessionByKey(key)
    if type(key) ~= "string" then return nil end
    return PROF_BY_KEY[key]
end

function Data:GetProfessionIcon(profKey)
    local p = PROF_BY_KEY[profKey]
    if p and p.icon then return p.icon end
    return "Interface\\Icons\\INV_Misc_Note_01"
end

function Data:ResolveProfessionKey(localizedName)
    if type(localizedName) ~= "string" or localizedName == "" then return nil end
    local low = str_lower(localizedName)
    local exact = PROF_BY_NAME_LOW[low]
    if exact then return exact.key end
    for i = 1, #Data.PROFESSIONS do
        local p = Data.PROFESSIONS[i]
        if str_find(low, str_lower(p.name), 1, true) then
            return p.key
        end
    end
    return nil
end

function Data:FormatProfMask(mask)
    local m = math_floor(tonumber(mask) or 0)
    if m <= 0 then return "Crafter" end
    local parts = {}
    for i = 1, #Data.PROFESSIONS do
        local p = Data.PROFESSIONS[i]
        if math_floor(m / p.bit) % 2 == 1 then
            local ic = p.icon and ("|T" .. p.icon .. ":13:13:0:0:64:64:4:60:4:60|t") or ""
            tbl_insert(parts, ic .. "|cff" .. p.hex .. p.short .. "|r")
        end
    end
    if #parts == 0 then return "Crafter" end
    return tbl_concat(parts, " ")
end

function Data:FormatProfMaskPlain(mask)
    local m = math_floor(tonumber(mask) or 0)
    if m <= 0 then return "Crafter" end
    local parts = {}
    for i = 1, #Data.PROFESSIONS do
        local p = Data.PROFESSIONS[i]
        if math_floor(m / p.bit) % 2 == 1 then
            tbl_insert(parts, p.name)
        end
    end
    if #parts == 0 then return "Crafter" end
    return tbl_concat(parts, ", ")
end

-- Alphabetical primary profession sort key (fixes Live Market PROF column sort)
function Data:GetPrimaryProfSortKey(mask, lockSkill)
    local m = math_floor(tonumber(mask) or 0)
    local lp = math_floor(tonumber(lockSkill) or 0)
    local names = {}
    local hasLock = false
    for i = 1, #Data.PROFESSIONS do
        local p = Data.PROFESSIONS[i]
        if math_floor(m / p.bit) % 2 == 1 then
            tbl_insert(names, str_lower(p.name))
            if p.key == "LOCKPICKING" then hasLock = true end
        end
    end
    if lp > 0 and not hasLock then
        tbl_insert(names, "lockpicking")
    end
    if #names == 0 then return "zzz" end
    tbl_sort(names)
    return tbl_concat(names, "|")
end

function Data:MaskHasProf(mask, profKey)
    local p = PROF_BY_KEY[profKey]
    if not p then return false end
    local m = math_floor(tonumber(mask) or 0)
    return (math_floor(m / p.bit) % 2 == 1)
end

function Data:FormatCooldownMask(mask)
    local m = math_floor(tonumber(mask) or 0)
    if m <= 0 then return "" end
    local parts = {}
    for i = 1, #Data.COOLDOWNS do
        local c = Data.COOLDOWNS[i]
        if math_floor(m / c.bit) % 2 == 1 then
            if c.key == "arcanite" then tbl_insert(parts, "Arcanite CD")
            elseif c.key == "legionite" then tbl_insert(parts, "Legionite CD")
            elseif c.key == "mooncloth" then tbl_insert(parts, "Mooncloth CD")
            elseif c.key == "salt" then tbl_insert(parts, "Salt CD")
            elseif #parts < 3 then tbl_insert(parts, str_gsub(c.name, "^Transmute: ", "")) end
        end
    end
    if #parts == 0 then return "" end
    return tbl_concat(parts, ", ")
end

function Data:NormalizeCityName(zoneText, subZoneText)
    local zLow = str_lower(tostring(zoneText or ""))
    local szLow = str_lower(tostring(subZoneText or ""))
    if CITY_HUBS[szLow] then return CITY_HUBS[szLow] end
    if CITY_HUBS[zLow] then return CITY_HUBS[zLow] end
    if zoneText and zoneText ~= "" then
        return tostring(zoneText)
    end
    return "Azeroth"
end

function Data:IsMajorCityOrHub(zoneText, subZoneText)
    local zLow = str_lower(tostring(zoneText or ""))
    local szLow = str_lower(tostring(subZoneText or ""))
    return (CITY_HUBS[zLow] ~= nil) or (CITY_HUBS[szLow] ~= nil)
end

-- ============================================================================
-- VERIFIED WoW: Forever 1.60.1.71139 (Interface 16001) BiS Enchant & Food Catalogs
-- Verified by Ms. Herman against live Mastercraft 1.60.1.71139 DBC + Wowhead Forever
-- Zero expansion bleed | Zero recipe-scroll IDs in outputItemID | 100% H/A Parity
-- ============================================================================

Data.ENCHANT_CATALOG = { -- 102 live-verified 1.60.1.71139 enchants across all 10 slots
    { spellID = 20034, enchantID = nil, slot = "WEAPON", reqSkill = 300, name = "Enchant Weapon - Crusader", stats = { str = 100, proc = 1 }, bis = { melee_str = 1, tank = 1, melee_agi = 2 }, custom = false },
    { spellID = 22749, enchantID = nil, slot = "WEAPON", reqSkill = 300, name = "Enchant Weapon - Spell Power", stats = { sp = 30 }, bis = { caster = 1 }, custom = false },
    { spellID = 22750, enchantID = nil, slot = "WEAPON", reqSkill = 300, name = "Enchant Weapon - Healing Power", stats = { heal = 55, sp = 19 }, bis = { healer = 1 }, custom = false },
    { spellID = 23800, enchantID = nil, slot = "WEAPON", reqSkill = 290, name = "Enchant Weapon - Agility", stats = { agi = 15 }, bis = { melee_agi = 1, hunter = 1, tank = 2 }, custom = false },
    { spellID = 23799, enchantID = nil, slot = "WEAPON", reqSkill = 290, name = "Enchant Weapon - Strength", stats = { str = 15 }, bis = { melee_str = 2 }, custom = false },
    { spellID = 23804, enchantID = nil, slot = "WEAPON", reqSkill = 300, name = "Enchant Weapon - Mighty Intellect", stats = { int = 22 }, bis = { caster = 2, healer = 2 }, custom = false },
    { spellID = 23803, enchantID = nil, slot = "WEAPON", reqSkill = 300, name = "Enchant Weapon - Mighty Spirit", stats = { spi = 22 }, bis = { healer = 2 }, custom = false },
    { spellID = 20031, enchantID = nil, slot = "WEAPON", reqSkill = 300, name = "Enchant Weapon - Superior Striking", stats = { wepdmg = 5 }, bis = { melee_str = 3, melee_agi = 3 }, custom = false },
    { spellID = 20032, enchantID = nil, slot = "WEAPON", reqSkill = 300, name = "Enchant Weapon - Lifestealing", stats = { proc = 1 }, bis = { tank = 3 }, custom = false },
    { spellID = 13898, enchantID = nil, slot = "WEAPON", reqSkill = 265, name = "Enchant Weapon - Fiery Weapon", stats = { proc = 1, fire = 40 }, bis = { melee_str = 3, melee_agi = 3 }, custom = false },
    { spellID = 21931, enchantID = nil, slot = "WEAPON", reqSkill = 190, name = "Enchant Weapon - Winter's Might", stats = { frost = 15 }, bis = { caster_frost = 2 }, custom = false },
    { spellID = 20029, enchantID = nil, slot = "WEAPON", reqSkill = 285, name = "Enchant Weapon - Icy Chill", stats = { proc = 1 }, bis = {}, custom = false },
    { spellID = 20033, enchantID = nil, slot = "WEAPON", reqSkill = 295, name = "Enchant Weapon - Unholy Weapon", stats = { proc = 1 }, bis = {}, custom = false },
    { spellID = 13943, enchantID = nil, slot = "WEAPON", reqSkill = 1, name = "Enchant Weapon - Greater Striking", stats = { wepdmg = 4 }, bis = {}, custom = false },
    { spellID = 13693, enchantID = nil, slot = "WEAPON", reqSkill = 1, name = "Enchant Weapon - Striking", stats = { wepdmg = 3 }, bis = {}, custom = false },
    { spellID = 1248757, enchantID = nil, slot = "WEAPON", reqSkill = 140, name = "Enchant Weapon - Insight", stats = { spi = 25, proc = 1 }, bis = { healer = 3 }, custom = true },
    { spellID = 1248760, enchantID = nil, slot = "WEAPON", reqSkill = 140, name = "Enchant Weapon - Recovery", stats = { sta = 10, proc = 1 }, bis = { tank = 3 }, custom = true },
    { spellID = 1248805, enchantID = nil, slot = "WEAPON", reqSkill = 140, name = "Enchant Weapon - Revelation", stats = { crit = 2, proc = 1 }, bis = { caster = 2 }, custom = true },
    { spellID = 1219580, enchantID = nil, slot = "2HWEAPON", reqSkill = 300, name = "Enchant 2H Weapon - Spellblasting", stats = { sp = 65 }, bis = { caster = 1 }, custom = true },
    { spellID = 1248636, enchantID = nil, slot = "2HWEAPON", reqSkill = 300, name = "Enchant 2H Weapon - Mighty Healing Power", stats = { heal = 100, sp = 34 }, bis = { healer = 1 }, custom = true },
    { spellID = 1248607, enchantID = nil, slot = "2HWEAPON", reqSkill = 300, name = "Enchant 2H Weapon - Mighty Spell Power", stats = { sp = 55, heal = 55 }, bis = { caster = 2, healer = 2 }, custom = true },
    { spellID = 1248668, enchantID = nil, slot = "2HWEAPON", reqSkill = 290, name = "Enchant 2H Weapon - Strength", stats = { str = 25 }, bis = { melee_str = 1 }, custom = true },
    { spellID = 27837, enchantID = nil, slot = "2HWEAPON", reqSkill = 290, name = "Enchant 2H Weapon - Agility", stats = { agi = 25 }, bis = { hunter = 1, melee_agi = 1, tank = 2 }, custom = false },
    { spellID = 20030, enchantID = nil, slot = "2HWEAPON", reqSkill = 295, name = "Enchant 2H Weapon - Superior Impact", stats = { wepdmg = 9 }, bis = { melee_str = 2, melee_agi = 2 }, custom = false },
    { spellID = 20036, enchantID = nil, slot = "2HWEAPON", reqSkill = 300, name = "Enchant 2H Weapon - Major Intellect", stats = { int = 9 }, bis = { caster = 3 }, custom = false },
    { spellID = 20035, enchantID = nil, slot = "2HWEAPON", reqSkill = 300, name = "Enchant 2H Weapon - Major Spirit", stats = { spi = 9 }, bis = { healer = 3 }, custom = false },
    { spellID = 1248511, enchantID = nil, slot = "2HWEAPON", reqSkill = 220, name = "Enchant 2H Weapon - Lesser Strength", stats = { str = 15 }, bis = { melee_str = 3 }, custom = true },
    { spellID = 1248510, enchantID = nil, slot = "2HWEAPON", reqSkill = 210, name = "Enchant 2H Weapon - Lesser Agility", stats = { agi = 15 }, bis = { hunter = 2, melee_agi = 3 }, custom = true },
    { spellID = 13937, enchantID = nil, slot = "2HWEAPON", reqSkill = 1, name = "Enchant 2H Weapon - Greater Impact", stats = { wepdmg = 7 }, bis = {}, custom = false },
    { spellID = 1249019, enchantID = nil, slot = "NECK", reqSkill = 210, name = "Enchant Necklace - Strength", stats = { str = 5 }, bis = { melee_str = 1 }, custom = true },
    { spellID = 1249059, enchantID = nil, slot = "NECK", reqSkill = 210, name = "Enchant Necklace - Agility", stats = { agi = 5 }, bis = { melee_agi = 1, hunter = 1 }, custom = true },
    { spellID = 1249057, enchantID = nil, slot = "NECK", reqSkill = 210, name = "Enchant Necklace - Spell Power", stats = { sp = 6, heal = 6 }, bis = { caster = 1 }, custom = true },
    { spellID = 1249058, enchantID = nil, slot = "NECK", reqSkill = 210, name = "Enchant Necklace - Healing Power", stats = { heal = 11, sp = 4 }, bis = { healer = 1 }, custom = true },
    { spellID = 1249060, enchantID = nil, slot = "NECK", reqSkill = 210, name = "Enchant Necklace - Deflection", stats = { def = 5 }, bis = { tank = 1 }, custom = true },
    { spellID = 20025, enchantID = nil, slot = "CHEST", reqSkill = 300, name = "Enchant Chest - Greater Stats", stats = { str = 4, agi = 4, sta = 4, int = 4, spi = 4 }, bis = { melee_str = 1, melee_agi = 1, hunter = 1, tank = 1, caster = 2, healer = 2 }, custom = false },
    { spellID = 20026, enchantID = nil, slot = "CHEST", reqSkill = 275, name = "Enchant Chest - Major Stamina", stats = { sta = 10 }, bis = { tank = 1 }, custom = false },
    { spellID = 20028, enchantID = nil, slot = "CHEST", reqSkill = 290, name = "Enchant Chest - Major Intellect", stats = { int = 10 }, bis = { caster = 1, healer = 1 }, custom = false },
    { spellID = 1249071, enchantID = nil, slot = "CHEST", reqSkill = 220, name = "Enchant Chest - Absorption", stats = { def = 4, proc = 1 }, bis = { tank = 2 }, custom = true },
    { spellID = 13941, enchantID = nil, slot = "CHEST", reqSkill = 1, name = "Enchant Chest - Stats", stats = { str = 3, agi = 3, sta = 3, int = 3, spi = 3 }, bis = { melee_str = 2, melee_agi = 2, hunter = 2 }, custom = false },
    { spellID = 13858, enchantID = nil, slot = "CHEST", reqSkill = 1, name = "Enchant Chest - Superior Stamina", stats = { sta = 8 }, bis = { tank = 2 }, custom = false },
    { spellID = 13917, enchantID = nil, slot = "CHEST", reqSkill = 1, name = "Enchant Chest - Superior Intellect", stats = { int = 8 }, bis = { caster = 2, healer = 2 }, custom = false },
    { spellID = 13700, enchantID = nil, slot = "CHEST", reqSkill = 1, name = "Enchant Chest - Lesser Stats", stats = { str = 2, agi = 2, sta = 2, int = 2, spi = 2 }, bis = {}, custom = false },
    { spellID = 1219587, enchantID = nil, slot = "CLOAK", reqSkill = 300, name = "Enchant Cloak - Agility", stats = { agi = 5 }, bis = { melee_agi = 1, hunter = 1, melee_str = 1 }, custom = true },
    { spellID = 25084, enchantID = nil, slot = "CLOAK", reqSkill = 300, name = "Enchant Cloak - Subtlety", stats = { threat = -2 }, bis = { caster = 1, healer = 1, melee_str = 2, melee_agi = 2 }, custom = false },
    { spellID = 25086, enchantID = nil, slot = "CLOAK", reqSkill = 300, name = "Enchant Cloak - Dodge", stats = { dodge = 1 }, bis = { tank = 1 }, custom = false },
    { spellID = 20015, enchantID = nil, slot = "CLOAK", reqSkill = 285, name = "Enchant Cloak - Superior Defense", stats = { armor = 70 }, bis = { tank = 2 }, custom = false },
    { spellID = 20014, enchantID = nil, slot = "CLOAK", reqSkill = 265, name = "Enchant Cloak - Greater Resistance", stats = { res = 5 }, bis = { tank = 3, caster = 2, healer = 2 }, custom = false },
    { spellID = 13882, enchantID = nil, slot = "CLOAK", reqSkill = 225, name = "Enchant Cloak - Lesser Agility", stats = { agi = 3 }, bis = { melee_agi = 2, hunter = 2 }, custom = false },
    { spellID = 25081, enchantID = nil, slot = "CLOAK", reqSkill = 300, name = "Enchant Cloak - Greater Fire Resistance", stats = { fire_res = 15 }, bis = {}, custom = false },
    { spellID = 25082, enchantID = nil, slot = "CLOAK", reqSkill = 300, name = "Enchant Cloak - Greater Nature Resistance", stats = { nature_res = 15 }, bis = {}, custom = false },
    { spellID = 25083, enchantID = nil, slot = "CLOAK", reqSkill = 300, name = "Enchant Cloak - Stealth", stats = { stealth = 1 }, bis = {}, custom = false },
    { spellID = 20010, enchantID = nil, slot = "BRACER", reqSkill = 295, name = "Enchant Bracer - Superior Strength", stats = { str = 9 }, bis = { melee_str = 1 }, custom = false },
    { spellID = 1248599, enchantID = nil, slot = "BRACER", reqSkill = 295, name = "Enchant Bracer - Superior Agility", stats = { agi = 9 }, bis = { melee_agi = 1, hunter = 1 }, custom = true },
    { spellID = 20011, enchantID = nil, slot = "BRACER", reqSkill = 300, name = "Enchant Bracer - Superior Stamina", stats = { sta = 9 }, bis = { tank = 1 }, custom = false },
    { spellID = 1248665, enchantID = nil, slot = "BRACER", reqSkill = 300, name = "Enchant Bracer - Superior Deflection", stats = { def = 9 }, bis = { tank = 1 }, custom = true },
    { spellID = 1220624, enchantID = nil, slot = "BRACER", reqSkill = 300, name = "Enchant Bracer - Greater Spellpower", stats = { sp = 16 }, bis = { caster = 1 }, custom = true },
    { spellID = 23802, enchantID = nil, slot = "BRACER", reqSkill = 300, name = "Enchant Bracer - Healing Power", stats = { heal = 24, sp = 8 }, bis = { healer = 1 }, custom = false },
    { spellID = 1248661, enchantID = nil, slot = "BRACER", reqSkill = 300, name = "Enchant Bracer - Superior Intellect", stats = { int = 9 }, bis = { caster = 2, healer = 2 }, custom = true },
    { spellID = 23801, enchantID = nil, slot = "BRACER", reqSkill = 290, name = "Enchant Bracer - Mana Regeneration", stats = { mp5 = 4 }, bis = { healer = 2 }, custom = false },
    { spellID = 1217189, enchantID = nil, slot = "BRACER", reqSkill = 1, name = "Enchant Bracer - Spell Power", stats = { sp = 12 }, bis = { caster = 2 }, custom = true },
    { spellID = 20009, enchantID = nil, slot = "BRACER", reqSkill = 270, name = "Enchant Bracer - Superior Spirit", stats = { spi = 9 }, bis = { healer = 3 }, custom = false },
    { spellID = 1248500, enchantID = nil, slot = "BRACER", reqSkill = 240, name = "Enchant Bracer - Greater Agility", stats = { agi = 7 }, bis = { melee_agi = 2, hunter = 2 }, custom = true },
    { spellID = 13939, enchantID = nil, slot = "BRACER", reqSkill = 1, name = "Enchant Bracer - Greater Strength", stats = { str = 7 }, bis = { melee_str = 2 }, custom = false },
    { spellID = 13945, enchantID = nil, slot = "BRACER", reqSkill = 245, name = "Enchant Bracer - Greater Stamina", stats = { sta = 7 }, bis = { tank = 2 }, custom = false },
    { spellID = 13931, enchantID = nil, slot = "BRACER", reqSkill = 235, name = "Enchant Bracer - Deflection", stats = { def = 7 }, bis = { tank = 2 }, custom = false },
    { spellID = 20008, enchantID = nil, slot = "BRACER", reqSkill = 255, name = "Enchant Bracer - Greater Intellect", stats = { int = 7 }, bis = { caster = 3 }, custom = false },
    { spellID = 1248498, enchantID = nil, slot = "BRACER", reqSkill = 205, name = "Enchant Bracer - Lesser Healing Power", stats = { heal = 16, sp = 6 }, bis = { healer = 3 }, custom = true },
    { spellID = 1248640, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Superior Strength", stats = { str = 15 }, bis = { melee_str = 1 }, custom = true },
    { spellID = 25080, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Superior Agility", stats = { agi = 15 }, bis = { melee_agi = 1, hunter = 1 }, custom = false },
    { spellID = 25072, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Threat", stats = { threat = 2 }, bis = { tank = 1 }, custom = false },
    { spellID = 25079, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Healing Power", stats = { heal = 35, sp = 12 }, bis = { healer = 1 }, custom = false },
    { spellID = 25078, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Fire Power", stats = { fire = 20 }, bis = { caster_fire = 1 }, custom = false },
    { spellID = 25074, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Frost Power", stats = { frost = 20 }, bis = { caster_frost = 1 }, custom = false },
    { spellID = 25073, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Shadow Power", stats = { shadow = 20 }, bis = { caster_shadow = 1 }, custom = false },
    { spellID = 1213626, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Arcane Power", stats = { arcane = 20 }, bis = { caster_arcane = 1 }, custom = true },
    { spellID = 1248645, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Natural Power", stats = { nature = 20 }, bis = { caster_nature = 1 }, custom = true },
    { spellID = 1213622, enchantID = nil, slot = "GLOVES", reqSkill = 300, name = "Enchant Gloves - Holy Power", stats = { holy = 20 }, bis = { caster_holy = 1 }, custom = true },
    { spellID = 20013, enchantID = nil, slot = "GLOVES", reqSkill = 295, name = "Enchant Gloves - Greater Strength", stats = { str = 10 }, bis = { melee_str = 2 }, custom = false },
    { spellID = 20012, enchantID = nil, slot = "GLOVES", reqSkill = 270, name = "Enchant Gloves - Greater Agility", stats = { agi = 10 }, bis = { melee_agi = 2, hunter = 2, tank = 2 }, custom = false },
    { spellID = 13948, enchantID = nil, slot = "GLOVES", reqSkill = 1, name = "Enchant Gloves - Minor Haste", stats = { haste = 1 }, bis = { melee_str = 2, melee_agi = 2, caster = 2, healer = 2 }, custom = false },
    { spellID = 13887, enchantID = nil, slot = "GLOVES", reqSkill = 1, name = "Enchant Gloves - Strength", stats = { str = 7 }, bis = { melee_str = 3 }, custom = false },
    { spellID = 13815, enchantID = nil, slot = "GLOVES", reqSkill = 1, name = "Enchant Gloves - Agility", stats = { agi = 7 }, bis = { melee_agi = 3, hunter = 3 }, custom = false },
    { spellID = 13947, enchantID = nil, slot = "GLOVES", reqSkill = 250, name = "Enchant Gloves - Riding Skill", stats = { riding = 1 }, bis = {}, custom = false },
    { spellID = 1294054, enchantID = nil, slot = "GLOVES", reqSkill = 295, name = "Enchant Gloves - Lotus Claw", stats = { herb = 1 }, bis = {}, custom = true },
    { spellID = 1328948, enchantID = nil, slot = "BOOTS", reqSkill = 280, name = "Enchant Boots - Speed", stats = { speed = 8 }, bis = { tank = 1, melee_str = 1, melee_agi = 1, hunter = 2, caster = 1, healer = 1 }, custom = true },
    { spellID = 20023, enchantID = nil, slot = "BOOTS", reqSkill = 295, name = "Enchant Boots - Greater Agility", stats = { agi = 7 }, bis = { hunter = 1, melee_agi = 1, melee_str = 2 }, custom = false },
    { spellID = 20020, enchantID = nil, slot = "BOOTS", reqSkill = 260, name = "Enchant Boots - Greater Stamina", stats = { sta = 7 }, bis = { tank = 1, caster = 2, healer = 2 }, custom = false },
    { spellID = 20024, enchantID = nil, slot = "BOOTS", reqSkill = 275, name = "Enchant Boots - Spirit", stats = { spi = 5 }, bis = { healer = 2 }, custom = false },
    { spellID = 13890, enchantID = nil, slot = "BOOTS", reqSkill = 1, name = "Enchant Boots - Minor Speed", stats = { speed = 4 }, bis = { caster = 3, healer = 3, melee_str = 3 }, custom = false },
    { spellID = 13935, enchantID = nil, slot = "BOOTS", reqSkill = 1, name = "Enchant Boots - Agility", stats = { agi = 5 }, bis = { hunter = 3, melee_agi = 3 }, custom = false },
    { spellID = 13836, enchantID = nil, slot = "BOOTS", reqSkill = 1, name = "Enchant Boots - Stamina", stats = { sta = 5 }, bis = { tank = 3 }, custom = false },
    { spellID = 1219581, enchantID = nil, slot = "SHIELD", reqSkill = 300, name = "Enchant Shield - Excellent Stamina", stats = { sta = 12 }, bis = { tank = 1 }, custom = true },
    { spellID = 1220623, enchantID = nil, slot = "SHIELD", reqSkill = 300, name = "Enchant Shield - Critical Strike", stats = { crit = 1 }, bis = { caster = 1, healer = 1 }, custom = true },
    { spellID = 20017, enchantID = nil, slot = "SHIELD", reqSkill = 265, name = "Enchant Shield - Greater Stamina", stats = { sta = 9 }, bis = { tank = 2 }, custom = false },
    { spellID = 20016, enchantID = nil, slot = "SHIELD", reqSkill = 280, name = "Enchant Shield - Superior Spirit", stats = { spi = 9 }, bis = { healer = 2 }, custom = false },
    { spellID = 13689, enchantID = nil, slot = "SHIELD", reqSkill = 195, name = "Enchant Shield - Lesser Block", stats = { block = 2 }, bis = { tank = 2 }, custom = false },
    { spellID = 13817, enchantID = nil, slot = "SHIELD", reqSkill = 210, name = "Enchant Shield - Stamina", stats = { sta = 7 }, bis = { tank = 3 }, custom = false },
    { spellID = 13905, enchantID = nil, slot = "SHIELD", reqSkill = 1, name = "Enchant Shield - Greater Spirit", stats = { spi = 7 }, bis = { healer = 3 }, custom = false },
    { spellID = 13933, enchantID = nil, slot = "SHIELD", reqSkill = 235, name = "Enchant Shield - Frost Resistance", stats = { frost_res = 8 }, bis = {}, custom = false },
    { spellID = 1219577, enchantID = nil, slot = "OFFHAND", reqSkill = 300, name = "Enchant Off-Hand - Superior Intellect", stats = { int = 9 }, bis = { caster = 1, healer = 2 }, custom = true },
    { spellID = 1219578, enchantID = nil, slot = "OFFHAND", reqSkill = 300, name = "Enchant Off-Hand - Excellent Spirit", stats = { spi = 12 }, bis = { healer = 1 }, custom = true },
    { spellID = 1219579, enchantID = nil, slot = "OFFHAND", reqSkill = 300, name = "Enchant Off-Hand - Wisdom", stats = { int = 6, spi = 5 }, bis = { healer = 1, caster = 2 }, custom = true },
}

Data.FOOD_CATALOG = { -- 118 live-verified 1.60.1.71139 buff foods, smoothies & teas (reqLevel 0-55)
    { spellID = 1225759, outputItemID = 238638, reqLevel = 55, reqSkill = 250, name = "Filet o' Flank", stats = { agi = 25, sta = 10 }, isDrink = false, custom = true },
    { spellID = 1225763, outputItemID = 238642, reqLevel = 55, reqSkill = 280, name = "Grand Lobster Banquet", stats = { ap = 20, sp = 23, heal = 44, sta = 10 }, isDrink = false, custom = true, note = "40-player Raid Feast (45 min)" },
    { spellID = 1225758, outputItemID = 238637, reqLevel = 55, reqSkill = 250, name = "Prowler Steak", stats = { str = 25, sta = 10 }, isDrink = false, custom = true },
    { spellID = 1225762, outputItemID = 238641, reqLevel = 55, reqSkill = 280, name = "Specklefin Feast", stats = { ap = 20, sp = 23, heal = 44, sta = 10 }, isDrink = false, custom = true, note = "40-player Raid Feast (45 min)" },
    { spellID = 1225760, outputItemID = 238639, reqLevel = 55, reqSkill = 250, name = "Sunrise Omelette", stats = { sp = 25, heal = 55, sta = 10 }, isDrink = false, custom = true },
    { spellID = 1294014, outputItemID = 267341, reqLevel = 55, reqSkill = 275, name = "Sweetpaw Jam", stats = { speed = 15 }, isDrink = false, custom = true, utility = true, note = "+15% speed in Mount Hyjal" },
    { spellID = 18247, outputItemID = 13935, reqLevel = 45, reqSkill = 275, name = "Baked Salmon", stats = { sp = 28 }, isDrink = false, custom = false },
    { spellID = 1250144, outputItemID = 250067, reqLevel = 45, reqSkill = 275, name = "Bat Hachee", stats = { int = 20 }, isDrink = false, custom = true },
    { spellID = 1250147, outputItemID = 250070, reqLevel = 45, reqSkill = 275, name = "Bear Bruscitti", stats = { str = 20 }, isDrink = false, custom = true },
    { spellID = 1250158, outputItemID = 250081, reqLevel = 45, reqSkill = 275, name = "Clam Linguine", stats = { sta = 20 }, isDrink = false, custom = true },
    { spellID = 25659, outputItemID = 21023, reqLevel = 45, reqSkill = 300, name = "Dirge's Kickin' Chimaerok Chops", stats = { sta = 25 }, isDrink = false, custom = false },
    { spellID = 1250146, outputItemID = 250069, reqLevel = 45, reqSkill = 275, name = "Flank au Poivre", stats = { agi = 20 }, isDrink = false, custom = true },
    { spellID = 18245, outputItemID = 13933, reqLevel = 45, reqSkill = 275, name = "Lobster Stew", stats = { sp = 28 }, isDrink = false, custom = false },
    { spellID = 18246, outputItemID = 13934, reqLevel = 45, reqSkill = 275, name = "Mightfish Steak", stats = { ap = 40 }, isDrink = false, custom = false },
    { spellID = 1250152, outputItemID = 250075, reqLevel = 45, reqSkill = 275, name = "Prehistoric Pulled Raptor", stats = { int = 20 }, isDrink = false, custom = true },
    { spellID = 1249962, outputItemID = 249870, reqLevel = 45, reqSkill = 250, name = "Sage's Tea", stats = { heal = 44 }, isDrink = true, custom = true },
    { spellID = 1250145, outputItemID = 250068, reqLevel = 45, reqSkill = 275, name = "Savory Turtle Stew", stats = { sta = 20 }, isDrink = false, custom = true },
    { spellID = 24801, outputItemID = 20452, reqLevel = 45, reqSkill = 1, name = "Smoked Desert Dumplings", stats = { str = 20 }, isDrink = false, custom = false },
    { spellID = 1250143, outputItemID = 250066, reqLevel = 45, reqSkill = 275, name = "Soaring Pamplona", stats = { int = 20 }, isDrink = false, custom = true },
    { spellID = 1247741, outputItemID = 8957, reqLevel = 45, reqSkill = 1, name = "Spinefin Halibut", stats = { fishing = 18 }, isDrink = false, custom = true, utility = true },
    { spellID = 1250148, outputItemID = 250071, reqLevel = 45, reqSkill = 275, name = "Steaming Stag Steak", stats = { str = 20 }, isDrink = false, custom = true },
    { spellID = 1250149, outputItemID = 250072, reqLevel = 45, reqSkill = 275, name = "Swiftstrike Steak", stats = { agi = 20 }, isDrink = false, custom = true },
    { spellID = 1249968, outputItemID = 249876, reqLevel = 45, reqSkill = 250, name = "Wicked Smoothie", stats = { spi = 20 }, isDrink = true, custom = true },
    { spellID = 18239, outputItemID = 13927, reqLevel = 35, reqSkill = 225, name = "Cooked Glossy Mightfish", stats = { ap = 30 }, isDrink = false, custom = false },
    { spellID = 18241, outputItemID = 13930, reqLevel = 35, reqSkill = 225, name = "Filet of Redgill", stats = { fishing = 18 }, isDrink = false, custom = false, utility = true },
    { spellID = 18240, outputItemID = 13928, reqLevel = 35, reqSkill = 240, name = "Grilled Squid", stats = { crit = 1 }, isDrink = false, custom = false },
    { spellID = 18242, outputItemID = 13929, reqLevel = 35, reqSkill = 240, name = "Hot Smoked Bass", stats = { crit = 1 }, isDrink = false, custom = false },
    { spellID = 15861, outputItemID = 12212, reqLevel = 35, reqSkill = 175, name = "Jungle Stew", stats = { agi = 15 }, isDrink = false, custom = false },
    { spellID = 15933, outputItemID = 12218, reqLevel = 35, reqSkill = 225, name = "Monster Omelet", stats = { sta = 15 }, isDrink = false, custom = false },
    { spellID = 18243, outputItemID = 13931, reqLevel = 35, reqSkill = 250, name = "Nightfin Soup", stats = { sp = 22 }, isDrink = false, custom = false },
    { spellID = 1319313, outputItemID = 286152, reqLevel = 35, reqSkill = 225, name = "Plated Armorfish", stats = { armor = 150 }, isDrink = false, custom = true },
    { spellID = 18244, outputItemID = 13932, reqLevel = 35, reqSkill = 250, name = "Poached Sunscale Salmon", stats = { ap = 40 }, isDrink = false, custom = false },
    { spellID = 1250153, outputItemID = 250076, reqLevel = 35, reqSkill = 225, name = "Raptor Rouladen", stats = { int = 15 }, isDrink = false, custom = true },
    { spellID = 22761, outputItemID = 18254, reqLevel = 35, reqSkill = 275, name = "Runn Tum Tuber Surprise", stats = { int = 15 }, isDrink = false, custom = false },
    { spellID = 1250142, outputItemID = 250065, reqLevel = 35, reqSkill = 225, name = "Savory Stag Sliders", stats = { str = 15 }, isDrink = false, custom = true },
    { spellID = 1249967, outputItemID = 249875, reqLevel = 35, reqSkill = 200, name = "Spicy Smoothie", stats = { spi = 15 }, isDrink = true, custom = true },
    { spellID = 21175, outputItemID = 17222, reqLevel = 35, reqSkill = 1, name = "Spider Sausage", stats = { sta = 15 }, isDrink = false, custom = false },
    { spellID = 18238, outputItemID = 6887, reqLevel = 35, reqSkill = 225, name = "Spotted Yellowtail", stats = { sp = 22 }, isDrink = false, custom = false },
    { spellID = 1249961, outputItemID = 249869, reqLevel = 35, reqSkill = 200, name = "Sunny Tea", stats = { heal = 33 }, isDrink = true, custom = true },
    { spellID = 22480, outputItemID = 18045, reqLevel = 35, reqSkill = 225, name = "Tender Wolf Steak", stats = { agi = 15 }, isDrink = false, custom = false },
    { spellID = 20626, outputItemID = 16766, reqLevel = 35, reqSkill = 225, name = "Undermine Clam Chowder", stats = { sta = 15 }, isDrink = false, custom = false },
    { spellID = 25954, outputItemID = 21217, reqLevel = 30, reqSkill = 175, name = "Sagefish Delight", stats = { sp = 7 }, isDrink = false, custom = false },
    { spellID = 4094, outputItemID = 4457, reqLevel = 25, reqSkill = 175, name = "Barbecued Buzzard Wing", stats = { int = 10 }, isDrink = false, custom = false },
    { spellID = 1250151, outputItemID = 250074, reqLevel = 25, reqSkill = 175, name = "Bear Brisket", stats = { str = 10 }, isDrink = false, custom = true },
    { spellID = 1295805, outputItemID = 274971, reqLevel = 25, reqSkill = 200, name = "Briny Seafood Stew", stats = { sp = 14 }, isDrink = false, custom = true },
    { spellID = 1249966, outputItemID = 249874, reqLevel = 25, reqSkill = 180, name = "Calcified Smoothie", stats = { spi = 10 }, isDrink = true, custom = true },
    { spellID = 15906, outputItemID = 12217, reqLevel = 25, reqSkill = 200, name = "Dragonbreath Chili", stats = { fire = 10, proc = 1 }, isDrink = false, custom = false, note = "Melee fire breath proc (10m)" },
    { spellID = 7213, outputItemID = 6038, reqLevel = 25, reqSkill = 175, name = "Giant Clam Scorcho", stats = { sta = 10 }, isDrink = false, custom = false },
    { spellID = 1250155, outputItemID = 250078, reqLevel = 25, reqSkill = 175, name = "Giant Scrambled Eggs", stats = { sta = 10 }, isDrink = false, custom = true },
    { spellID = 13028, outputItemID = 10841, reqLevel = 25, reqSkill = 1, name = "Goldthorn Tea", stats = { herb = 15 }, isDrink = true, custom = false, utility = true },
    { spellID = 24418, outputItemID = 20074, reqLevel = 25, reqSkill = 150, name = "Heavy Crocolisk Stew", stats = { agi = 10 }, isDrink = false, custom = false },
    { spellID = 15910, outputItemID = 12215, reqLevel = 25, reqSkill = 200, name = "Heavy Kodo Stew", stats = { sta = 10 }, isDrink = false, custom = false },
    { spellID = 15856, outputItemID = 13851, reqLevel = 25, reqSkill = 175, name = "Hot Wolf Ribs", stats = { agi = 10 }, isDrink = false, custom = false },
    { spellID = 20916, outputItemID = 8364, reqLevel = 25, reqSkill = 175, name = "Mithril Headed Trout", stats = { ap = 20 }, isDrink = false, custom = false },
    { spellID = 1295834, outputItemID = 274976, reqLevel = 25, reqSkill = 185, name = "Plain Ol' Paletusk", stats = { str = 10 }, isDrink = false, custom = true },
    { spellID = 1250150, outputItemID = 250073, reqLevel = 25, reqSkill = 180, name = "Raging Raptor Ribs", stats = { int = 10 }, isDrink = false, custom = true },
    { spellID = 7828, outputItemID = 4594, reqLevel = 25, reqSkill = 175, name = "Rockscale Cod", stats = { fishing = 12 }, isDrink = false, custom = false, utility = true },
    { spellID = 15915, outputItemID = 12216, reqLevel = 25, reqSkill = 225, name = "Spiced Chili Crab", stats = { int = 10 }, isDrink = false, custom = false },
    { spellID = 3399, outputItemID = 3728, reqLevel = 25, reqSkill = 150, name = "Tasty Lion Steak", stats = { agi = 10 }, isDrink = false, custom = false },
    { spellID = 1249960, outputItemID = 249868, reqLevel = 25, reqSkill = 180, name = "Triage Tea", stats = { heal = 22 }, isDrink = true, custom = true },
    { spellID = 3372, outputItemID = 3663, reqLevel = 16, reqSkill = 90, name = "Murloc Fin Soup", stats = { sta = 3 }, isDrink = false, custom = false },
    { spellID = 7755, outputItemID = 4593, reqLevel = 15, reqSkill = 100, name = "Bristle Whisker Catfish", stats = { fishing = 8 }, isDrink = false, custom = false, utility = true },
    { spellID = 3373, outputItemID = 3664, reqLevel = 15, reqSkill = 120, name = "Crocolisk Gumbo", stats = { agi = 5 }, isDrink = false, custom = false },
    { spellID = 3376, outputItemID = 3665, reqLevel = 15, reqSkill = 130, name = "Curiously Tasty Omelet", stats = { sta = 5 }, isDrink = false, custom = false },
    { spellID = 6500, outputItemID = 5527, reqLevel = 15, reqSkill = 1, name = "Goblin Deviled Clams", stats = { sta = 5 }, isDrink = false, custom = false },
    { spellID = 3377, outputItemID = 3666, reqLevel = 15, reqSkill = 110, name = "Gooey Spider Cake", stats = { sta = 5 }, isDrink = false, custom = false },
    { spellID = 3398, outputItemID = 3727, reqLevel = 15, reqSkill = 125, name = "Hot Lion Chops", stats = { agi = 5 }, isDrink = false, custom = false },
    { spellID = 6419, outputItemID = 5480, reqLevel = 15, reqSkill = 110, name = "Lean Venison", stats = { str = 5 }, isDrink = false, custom = false },
    { spellID = 15853, outputItemID = 12209, reqLevel = 15, reqSkill = 125, name = "Lean Wolf Steak", stats = { agi = 5 }, isDrink = false, custom = false },
    { spellID = 1249965, outputItemID = 249873, reqLevel = 15, reqSkill = 125, name = "Mrrggl Smrrthle", stats = { spi = 5 }, isDrink = true, custom = true },
    { spellID = 15865, outputItemID = 12214, reqLevel = 15, reqSkill = 175, name = "Mystery Stew", stats = { sta = 5 }, isDrink = false, custom = false },
    { spellID = 15855, outputItemID = 12210, reqLevel = 15, reqSkill = 175, name = "Roast Raptor", stats = { int = 5 }, isDrink = false, custom = false },
    { spellID = 1249959, outputItemID = 249867, reqLevel = 15, reqSkill = 125, name = "Root Tea", stats = { heal = 11 }, isDrink = true, custom = true },
    { spellID = 2549, outputItemID = 1017, reqLevel = 15, reqSkill = 100, name = "Seasoned Wolf Kabob", stats = { agi = 5 }, isDrink = false, custom = false },
    { spellID = 3400, outputItemID = 3729, reqLevel = 15, reqSkill = 175, name = "Soothing Turtle Bisque", stats = { sta = 5 }, isDrink = false, custom = false },
    { spellID = 2548, outputItemID = 2685, reqLevel = 15, reqSkill = 110, name = "Succulent Pork Ribs", stats = { str = 5 }, isDrink = false, custom = false },
    { spellID = 25704, outputItemID = 21072, reqLevel = 10, reqSkill = 80, name = "Smoked Sagefish", stats = { sp = 4 }, isDrink = false, custom = false },
    { spellID = 6416, outputItemID = 5477, reqLevel = 9, reqSkill = 50, name = "Strider Stew", stats = { int = 1 }, isDrink = false, custom = false },
    { spellID = 7751, outputItemID = 6290, reqLevel = 7, reqSkill = 1, name = "Brilliant Smallfish", stats = { ap = 2 }, isDrink = false, custom = false },
    { spellID = 2795, outputItemID = 2888, reqLevel = 5, reqSkill = 25, name = "Beer Basted Boar Ribs", stats = { str = 1 }, isDrink = false, custom = false },
    { spellID = 3397, outputItemID = 3726, reqLevel = 5, reqSkill = 110, name = "Big Bear Steak", stats = { str = 3 }, isDrink = false, custom = false },
    { spellID = 3371, outputItemID = 3220, reqLevel = 5, reqSkill = 60, name = "Blood Sausage", stats = { str = 3 }, isDrink = false, custom = false },
    { spellID = 1250157, outputItemID = 250080, reqLevel = 5, reqSkill = 75, name = "Breakfast Omelette", stats = { sta = 3 }, isDrink = false, custom = true },
    { spellID = 15863, outputItemID = 12213, reqLevel = 5, reqSkill = 175, name = "Carrion Surprise", stats = { sta = 3 }, isDrink = false, custom = false },
    { spellID = 6501, outputItemID = 5526, reqLevel = 5, reqSkill = 90, name = "Clam Chowder", stats = { sta = 3 }, isDrink = false, custom = false },
    { spellID = 2541, outputItemID = 2684, reqLevel = 5, reqSkill = 1, name = "Coyote Steak", stats = { agi = 3 }, isDrink = false, custom = false },
    { spellID = 2544, outputItemID = 2683, reqLevel = 5, reqSkill = 1, name = "Crab Cake", stats = { int = 3 }, isDrink = false, custom = false },
    { spellID = 6418, outputItemID = 5479, reqLevel = 5, reqSkill = 100, name = "Crispy Lizard Tail", stats = { sta = 3 }, isDrink = false, custom = false },
    { spellID = 3370, outputItemID = 3662, reqLevel = 5, reqSkill = 80, name = "Crocolisk Steak", stats = { agi = 3 }, isDrink = false, custom = false },
    { spellID = 2546, outputItemID = 2687, reqLevel = 5, reqSkill = 1, name = "Dry Pork Ribs", stats = { str = 3 }, isDrink = false, custom = false },
    { spellID = 6415, outputItemID = 5476, reqLevel = 5, reqSkill = 50, name = "Fillet of Frenzy", stats = { fishing = 5 }, isDrink = false, custom = false, utility = true },
    { spellID = 2542, outputItemID = 724, reqLevel = 5, reqSkill = 50, name = "Goretusk Liver Pie", stats = { str = 3 }, isDrink = false, custom = false },
    { spellID = 7754, outputItemID = 6316, reqLevel = 5, reqSkill = 50, name = "Loch Frenzy Delight", stats = { fishing = 3 }, isDrink = false, custom = false, utility = true },
    { spellID = 7753, outputItemID = 4592, reqLevel = 5, reqSkill = 50, name = "Longjaw Mud Snapper", stats = { ap = 10 }, isDrink = false, custom = false },
    { spellID = 1270635, outputItemID = 263512, reqLevel = 5, reqSkill = 35, name = "Pincer Bites", stats = { int = 1 }, isDrink = false, custom = true },
    { spellID = 7827, outputItemID = 5095, reqLevel = 5, reqSkill = 50, name = "Rainbow Fin Albacore", stats = { sp = 1 }, isDrink = false, custom = false },
    { spellID = 2547, outputItemID = 1082, reqLevel = 5, reqSkill = 100, name = "Redridge Goulash", stats = { int = 3 }, isDrink = false, custom = false },
    { spellID = 1249958, outputItemID = 249866, reqLevel = 5, reqSkill = 100, name = "Royal Tea", stats = { heal = 7 }, isDrink = true, custom = true },
    { spellID = 1270633, outputItemID = 263509, reqLevel = 5, reqSkill = 25, name = "Skywall Souffle", stats = { sta = 1 }, isDrink = false, custom = true },
    { spellID = 1249964, outputItemID = 249872, reqLevel = 5, reqSkill = 100, name = "Slimy Smoothie", stats = { spi = 3 }, isDrink = true, custom = true },
    { spellID = 9513, outputItemID = 7676, reqLevel = 5, reqSkill = 60, name = "Thistle Tea", stats = { energy = 100 }, isDrink = false, custom = false, note = "Rogue instant +100 Energy (5m CD)" },
    { spellID = 1250154, outputItemID = 250077, reqLevel = 5, reqSkill = 75, name = "Twice-Spiced Raptor Slice", stats = { int = 3 }, isDrink = false, custom = true },
    { spellID = 2543, outputItemID = 733, reqLevel = 5, reqSkill = 75, name = "Westfall Stew", stats = { speed = 15 }, isDrink = false, custom = false, utility = true, note = "+15% speed in Westfall" },
    { spellID = 6412, outputItemID = 5472, reqLevel = 1, reqSkill = 10, name = "Kaldorei Spider Kabob", stats = { sta = 1 }, isDrink = false, custom = false },
    { spellID = 6499, outputItemID = 5525, reqLevel = 0, reqSkill = 1, name = "Boiled Clams", stats = { sta = 1 }, isDrink = false, custom = false },
    { spellID = 2545, outputItemID = 2682, reqLevel = 0, reqSkill = 85, name = "Cooked Crab Claw", stats = { int = 1 }, isDrink = false, custom = false },
    { spellID = 15935, outputItemID = 12224, reqLevel = 0, reqSkill = 1, name = "Crispy Bat Wing", stats = { int = 1 }, isDrink = false, custom = false },
    { spellID = 21144, outputItemID = 17198, reqLevel = 0, reqSkill = 35, name = "Egg Nog", stats = { sta = 2, spi = 2 }, isDrink = false, custom = false },
    { spellID = 21143, outputItemID = 17197, reqLevel = 0, reqSkill = 1, name = "Gingerbread Cookie", stats = { sta = 2, spi = 2 }, isDrink = false, custom = false },
    { spellID = 8604, outputItemID = 6888, reqLevel = 0, reqSkill = 1, name = "Herb Baked Egg", stats = { sta = 1 }, isDrink = false, custom = false },
    { spellID = 1249957, outputItemID = 249865, reqLevel = 0, reqSkill = 25, name = "Peace Tea", stats = { heal = 2 }, isDrink = true, custom = true },
    { spellID = 2540, outputItemID = 2681, reqLevel = 0, reqSkill = 1, name = "Roasted Boar Meat", stats = { str = 1 }, isDrink = false, custom = false },
    { spellID = 6414, outputItemID = 5474, reqLevel = 0, reqSkill = 35, name = "Roasted Kodo Meat", stats = { sta = 1 }, isDrink = false, custom = false },
    { spellID = 7752, outputItemID = 787, reqLevel = 0, reqSkill = 1, name = "Slitherskin Mackerel", stats = { ap = 6 }, isDrink = false, custom = false },
    { spellID = 8607, outputItemID = 6890, reqLevel = 0, reqSkill = 40, name = "Smoked Bear Meat", stats = { str = 1 }, isDrink = false, custom = false },
    { spellID = 2539, outputItemID = 2680, reqLevel = 0, reqSkill = 1, name = "Spiced Wolf Meat", stats = { agi = 1 }, isDrink = false, custom = false },
    { spellID = 1250156, outputItemID = 250079, reqLevel = 0, reqSkill = 25, name = "Tasty Raptor Bites", stats = { int = 1 }, isDrink = false, custom = true },
    { spellID = 1249963, outputItemID = 249871, reqLevel = 0, reqSkill = 25, name = "Venomous Smoothie", stats = { spi = 1 }, isDrink = true, custom = true },
}

-- Fast Normalized Recipe / Enchant / Food / Cooldown Indices
function Data:NormalizeRecipeKey(name)
    if type(name) ~= "string" or name == "" then return "" end
    local s = str_lower(name)
    s = str_gsub(s, "^%s+", "")
    s = str_gsub(s, "%s+$", "")
    s = str_gsub(s, "^formula:%s*", "")
    s = str_gsub(s, "^recipe:%s*", "")
    s = str_gsub(s, "^pattern:%s*", "")
    s = str_gsub(s, "^plans:%s*", "")
    s = str_gsub(s, "^schematic:%s*", "")
    s = str_gsub(s, "^manual:%s*", "")
    s = str_gsub(s, "off%-hand", "off hand")
    s = str_gsub(s, "%s+", " ")
    return s
end

local ENCHANT_BY_SPELL = {}
local ENCHANT_BY_NAME = {}
for i = 1, #Data.ENCHANT_CATALOG do
    local e = Data.ENCHANT_CATALOG[i]
    if e.spellID then ENCHANT_BY_SPELL[e.spellID] = e end
    local nk = Data:NormalizeRecipeKey(e.name)
    if nk ~= "" then
        ENCHANT_BY_NAME[nk] = e
        local short = str_gsub(nk, "^enchant%s+", "")
        if short ~= nk and not ENCHANT_BY_NAME[short] then
            ENCHANT_BY_NAME[short] = e
        end
    end
end

local FOOD_BY_SPELL = {}
local FOOD_BY_NAME = {}
local FOOD_BY_OUTPUT = {}
for i = 1, #Data.FOOD_CATALOG do
    local fd = Data.FOOD_CATALOG[i]
    if fd.spellID then FOOD_BY_SPELL[fd.spellID] = fd end
    if fd.outputItemID then FOOD_BY_OUTPUT[fd.outputItemID] = fd end
    local nk = Data:NormalizeRecipeKey(fd.name)
    if nk ~= "" then FOOD_BY_NAME[nk] = fd end
end

local COOLDOWN_BY_SPELL = {}
local COOLDOWN_BY_NAME = {}
for i = 1, #Data.COOLDOWNS do
    local c = Data.COOLDOWNS[i]
    if c.id then COOLDOWN_BY_SPELL[c.id] = c end
    local nk = Data:NormalizeRecipeKey(c.name)
    if nk ~= "" then
        COOLDOWN_BY_NAME[nk] = c
        local short = str_gsub(nk, "^transmute:%s*", "")
        if short ~= nk and not COOLDOWN_BY_NAME[short] then
            COOLDOWN_BY_NAME[short] = c
        end
    end
end

function Data:LookupEnchant(name, spellID)
    local sp = tonumber(spellID)
    if sp and ENCHANT_BY_SPELL[sp] then return ENCHANT_BY_SPELL[sp] end
    if type(name) == "string" and name ~= "" then
        local nk = self:NormalizeRecipeKey(name)
        if ENCHANT_BY_NAME[nk] then return ENCHANT_BY_NAME[nk] end
        local short = str_gsub(nk, "^enchant%s+", "")
        if ENCHANT_BY_NAME[short] then return ENCHANT_BY_NAME[short] end
    end
    return nil
end

function Data:LookupFood(name, spellID, outputItemID)
    local sp = tonumber(spellID)
    if sp and FOOD_BY_SPELL[sp] then return FOOD_BY_SPELL[sp] end
    local oi = tonumber(outputItemID)
    if oi and FOOD_BY_OUTPUT[oi] then return FOOD_BY_OUTPUT[oi] end
    if type(name) == "string" and name ~= "" then
        local nk = self:NormalizeRecipeKey(name)
        if FOOD_BY_NAME[nk] then return FOOD_BY_NAME[nk] end
    end
    return nil
end

function Data:LookupCooldown(name, spellID)
    local sp = tonumber(spellID)
    if sp and COOLDOWN_BY_SPELL[sp] then return COOLDOWN_BY_SPELL[sp] end
    if type(name) == "string" and name ~= "" then
        local nk = self:NormalizeRecipeKey(name)
        if COOLDOWN_BY_NAME[nk] then return COOLDOWN_BY_NAME[nk] end
        if str_find(nk, "arcanite", 1, true) and (str_find(nk, "transmute", 1, true) or str_find(nk, "xmute", 1, true)) then
            return Data.COOLDOWNS[1]
        end
        if str_find(nk, "legionite", 1, true) and (str_find(nk, "transmute", 1, true) or str_find(nk, "xmute", 1, true)) then
            return Data.COOLDOWNS[2]
        end
        if nk == "mooncloth" then return Data.COOLDOWNS[3] end
        if str_find(nk, "salt shaker", 1, true) or str_find(nk, "refined deeprock salt", 1, true) then
            return Data.COOLDOWNS[4]
        end
    end
    return nil
end

local ENCHANT_SLOT_INFO = {
    WEAPON   = { slots = { 16, 17 }, label = "Weapon" },
    ["2HWEAPON"] = { slots = { 16 }, label = "2H Wep" },
    NECK     = { slots = { 2 },  label = "Neck" },
    CHEST    = { slots = { 5 },  label = "Chest" },
    CLOAK    = { slots = { 15 }, label = "Cloak" },
    BRACER   = { slots = { 9 },  label = "Bracer" },
    GLOVES   = { slots = { 10 }, label = "Gloves" },
    BOOTS    = { slots = { 8 },  label = "Boots" },
    SHIELD   = { slots = { 17 }, label = "Shield" },
    OFFHAND  = { slots = { 17 }, label = "Off-Hand" },
}

function Data:GetEnchantSlotInfo(slotKey)
    return ENCHANT_SLOT_INFO[slotKey] or { slots = {}, label = tostring(slotKey or "Slot") }
end

local EQUIP_LOC_MAP = {
    INVTYPE_HEAD            = { slots = { 1 },      label = "Head" },
    INVTYPE_NECK            = { slots = { 2 },      label = "Neck" },
    INVTYPE_SHOULDER        = { slots = { 3 },      label = "Shoulder" },
    INVTYPE_CHEST           = { slots = { 5 },      label = "Chest" },
    INVTYPE_ROBE            = { slots = { 5 },      label = "Chest" },
    INVTYPE_WAIST           = { slots = { 6 },      label = "Waist" },
    INVTYPE_LEGS            = { slots = { 7 },      label = "Legs" },
    INVTYPE_FEET            = { slots = { 8 },      label = "Feet" },
    INVTYPE_WRIST           = { slots = { 9 },      label = "Wrist" },
    INVTYPE_HAND            = { slots = { 10 },     label = "Hands" },
    INVTYPE_FINGER          = { slots = { 11, 12 }, label = "Finger" },
    INVTYPE_TRINKET         = { slots = { 13, 14 }, label = "Trinket" },
    INVTYPE_CLOAK           = { slots = { 15 },     label = "Cloak" },
    INVTYPE_WEAPON          = { slots = { 16, 17 }, label = "1H Wep" },
    INVTYPE_WEAPONMAINHAND  = { slots = { 16 },     label = "Main Hand" },
    INVTYPE_WEAPONOFFHAND   = { slots = { 17 },     label = "Off Hand", isOffHand = true },
    INVTYPE_2HWEAPON        = { slots = { 16 },     label = "2H Wep",   is2H = true },
    INVTYPE_SHIELD          = { slots = { 17 },     label = "Shield",   isOffHand = true },
    INVTYPE_HOLDABLE        = { slots = { 17 },     label = "Off Hand", isOffHand = true },
    INVTYPE_RANGED          = { slots = { 18 },     label = "Ranged" },
    INVTYPE_RANGEDRIGHT     = { slots = { 18 },     label = "Ranged" },
    INVTYPE_THROWN          = { slots = { 18 },     label = "Thrown" },
    INVTYPE_RELIC           = { slots = { 18 },     label = "Relic" },
}

function Data:GetEquipSlotInfo(equipLoc)
    if type(equipLoc) ~= "string" then return nil end
    return EQUIP_LOC_MAP[equipLoc]
end

-- ============================================================================
-- Spec Context & Stat Weight Engine (1.60.1 Forever Archetypes + Schools)
-- ============================================================================

local ARCHETYPE_WEIGHTS = {
    melee_str = {
        str = 2.2, ap = 1.0, agi = 1.6, crit = 22.0, hit = 24.0, haste = 16.0, wepdmg = 10.0,
        sta = 0.7, armor = 0.03, speed = 3.0, proc = 15.0, int = 0.05, spi = 0.05,
    },
    melee_agi = {
        agi = 2.3, ap = 1.0, str = 1.1, crit = 22.0, hit = 24.0, haste = 16.0, wepdmg = 10.0,
        sta = 0.7, armor = 0.03, speed = 3.0, proc = 15.0, energy = 0.45,
    },
    hunter = {
        agi = 2.4, rap = 1.0, ap = 0.9, crit = 22.0, hit = 24.0, haste = 14.0, wepdmg = 6.0,
        int = 0.5, sta = 0.6, mp5 = 1.0, speed = 2.5,
    },
    tank = {
        sta = 2.6, def = 3.2, dodge = 18.0, parry = 18.0, block = 14.0, armor = 0.14,
        str = 1.4, agi = 1.5, hit = 14.0, threat = 12.0, speed = 3.0, proc = 12.0, res = 2.0,
    },
    caster = {
        sp = 2.2, int = 1.1, crit = 20.0, hit = 22.0, haste = 16.0, sta = 0.6, spi = 0.45,
        mp5 = 1.5, threat = -6.0, speed = 2.5, proc = 10.0,
    },
    healer = {
        heal = 1.9, sp = 0.7, int = 1.3, spi = 1.4, mp5 = 3.2, crit = 14.0, haste = 14.0,
        sta = 0.6, threat = -4.0, speed = 2.5, proc = 10.0,
    },
}

local SCHOOL_BONUS_KEY = {
    caster_fire   = "fire",
    caster_frost  = "frost",
    caster_shadow = "shadow",
    caster_arcane = "arcane",
    caster_nature = "nature",
    caster_holy   = "holy",
}

local function DetectTalentArchetype(classFile)
    local tabs = { 0, 0, 0 }
    if type(GetNumTalentTabs) == "function" and type(GetTalentTabInfo) == "function" then
        local okN, n = pcall(GetNumTalentTabs)
        n = (okN and tonumber(n)) or 0
        for i = 1, math_max(0, math_floor(n)) do
            local okI, a, b, c, d, e = pcall(GetTalentTabInfo, i)
            if okI then
                -- Classic returns (name, texture, pointsSpent, ...); modern returns (id, name, desc, icon, pointsSpent, ...)
                local pts = (type(c) == "number") and c or ((type(e) == "number") and e or 0)
                if i <= 3 then tabs[i] = pts end
            end
        end
    end
    local maxIdx, maxPts = 0, 0
    for i = 1, 3 do
        if tabs[i] > maxPts then
            maxPts = tabs[i]
            maxIdx = i
        end
    end

    if classFile == "WARRIOR" then
        if maxIdx == 3 and maxPts >= 15 then return "tank", nil end
        return "melee_str", nil
    elseif classFile == "PALADIN" then
        if maxIdx == 2 and maxPts >= 15 then return "tank", nil end
        if maxIdx == 3 and maxPts >= 15 then return "melee_str", nil end
        return "healer", "caster_holy"
    elseif classFile == "HUNTER" then
        return "hunter", nil
    elseif classFile == "ROGUE" then
        return "melee_agi", nil
    elseif classFile == "PRIEST" then
        if maxIdx == 3 and maxPts >= 15 then return "caster", "caster_shadow" end
        return "healer", "caster_holy"
    elseif classFile == "SHAMAN" then
        if maxIdx == 1 and maxPts >= 15 then return "caster", "caster_nature" end
        if maxIdx == 2 and maxPts >= 15 then return "melee_str", nil end
        return "healer", "caster_nature"
    elseif classFile == "MAGE" then
        if maxIdx == 1 and maxPts >= 15 then return "caster", "caster_arcane" end
        if maxIdx == 2 and maxPts >= 15 then return "caster", "caster_fire" end
        return "caster", "caster_frost"
    elseif classFile == "WARLOCK" then
        return "caster", "caster_shadow"
    elseif classFile == "DRUID" then
        if maxIdx == 1 and maxPts >= 15 then return "caster", "caster_nature" end
        if maxIdx == 2 and maxPts >= 15 then return "melee_agi", nil end
        return "healer", "caster_nature"
    end
    return "melee_str", nil
end

function Data:GetPlayerSpecContext(overrideClass, overrideLevel, overrideArchetype, overrideSchool)
    local classFile = overrideClass
    if not classFile and type(UnitClass) == "function" then
        local ok, _, cf = pcall(UnitClass, "player")
        if ok and type(cf) == "string" and cf ~= "" then classFile = cf end
    end
    classFile = classFile or "WARRIOR"

    local level = tonumber(overrideLevel)
    if not level and type(UnitLevel) == "function" then
        local ok, lv = pcall(UnitLevel, "player")
        if ok and tonumber(lv) then level = tonumber(lv) end
    end
    level = math_max(1, math_floor(level or 60))

    local archetype, schoolTag = overrideArchetype, overrideSchool
    if not archetype then
        archetype, schoolTag = DetectTalentArchetype(classFile)
    end
    local baseW = ARCHETYPE_WEIGHTS[archetype] or ARCHETYPE_WEIGHTS.melee_str
    local weights = {}
    for k, v in pairs(baseW) do weights[k] = v end
    if schoolTag and SCHOOL_BONUS_KEY[schoolTag] then
        weights[SCHOOL_BONUS_KEY[schoolTag]] = 2.4
    end
    if classFile == "ROGUE" then
        weights.energy = 0.6
    end
    return {
        classFile = classFile,
        level = level,
        archetype = archetype,
        schoolTag = schoolTag,
        weights = weights,
    }
end

-- ============================================================================
-- Class Armor & Weapon Equip Proficiency (WoW: Forever 1.60.1 Rules)
-- ============================================================================

local CLASS_ARMOR_PROF = {
    PRIEST  = { cloth = true },
    MAGE    = { cloth = true },
    WARLOCK = { cloth = true },
    ROGUE   = { cloth = true, leather = true },
    DRUID   = { cloth = true, leather = true },
    HUNTER  = { cloth = true, leather = true, mail = 40 },
    SHAMAN  = { cloth = true, leather = true, mail = 40, shield = true },
    WARRIOR = { cloth = true, leather = true, mail = true, plate = 40, shield = true },
    PALADIN = { cloth = true, leather = true, mail = true, plate = 40, shield = true },
}

local CLASS_WEAPON_PROF = {
    WARRIOR = {
        ["one-handed axes"] = true, ["two-handed axes"] = true,
        ["one-handed maces"] = true, ["two-handed maces"] = true,
        ["one-handed swords"] = true, ["two-handed swords"] = true,
        ["polearms"] = true, ["staves"] = true, ["daggers"] = true, ["fist weapons"] = true,
        ["bows"] = true, ["crossbows"] = true, ["guns"] = true, ["thrown"] = true,
    },
    PALADIN = {
        ["one-handed axes"] = true, ["two-handed axes"] = true,
        ["one-handed maces"] = true, ["two-handed maces"] = true,
        ["one-handed swords"] = true, ["two-handed swords"] = true,
        ["polearms"] = true,
    },
    HUNTER = {
        ["one-handed axes"] = true, ["two-handed axes"] = true,
        ["one-handed swords"] = true, ["two-handed swords"] = true,
        ["polearms"] = true, ["staves"] = true, ["daggers"] = true, ["fist weapons"] = true,
        ["bows"] = true, ["crossbows"] = true, ["guns"] = true,
    },
    ROGUE = {
        ["daggers"] = true, ["fist weapons"] = true,
        ["one-handed maces"] = true, ["one-handed swords"] = true,
        ["bows"] = true, ["crossbows"] = true, ["guns"] = true, ["thrown"] = true,
    },
    PRIEST  = { ["daggers"] = true, ["one-handed maces"] = true, ["staves"] = true, ["wands"] = true },
    SHAMAN  = {
        ["one-handed axes"] = true, ["two-handed axes"] = true,
        ["one-handed maces"] = true, ["two-handed maces"] = true,
        ["daggers"] = true, ["fist weapons"] = true, ["staves"] = true,
    },
    MAGE    = { ["daggers"] = true, ["one-handed swords"] = true, ["staves"] = true, ["wands"] = true },
    WARLOCK = { ["daggers"] = true, ["one-handed swords"] = true, ["staves"] = true, ["wands"] = true },
    DRUID   = { ["daggers"] = true, ["fist weapons"] = true, ["one-handed maces"] = true, ["two-handed maces"] = true, ["staves"] = true },
}

local function NormalizeArmorKey(subType, equipLoc)
    if equipLoc == "INVTYPE_SHIELD" then return "shield" end
    if equipLoc == "INVTYPE_CLOAK" or equipLoc == "INVTYPE_NECK" or equipLoc == "INVTYPE_FINGER"
        or equipLoc == "INVTYPE_TRINKET" or equipLoc == "INVTYPE_HOLDABLE"
    then
        return "universal"
    end
    local low = str_lower(tostring(subType or ""))
    if low == "cloth" then return "cloth" end
    if low == "leather" then return "leather" end
    if low == "mail" then return "mail" end
    if low == "plate" then return "plate" end
    if str_find(low, "shield", 1, true) then return "shield" end
    if low == "miscellaneous" or low == "misc" or low == "" then return "universal" end
    return low
end

function Data:CanPlayerEquipItem(itemLinkOrID, playerClass, playerLevel, itemTypeOverride, itemSubTypeOverride, equipLocOverride)
    local cls = playerClass
    if not cls and type(UnitClass) == "function" then
        local ok, _, cf = pcall(UnitClass, "player")
        if ok and cf then cls = cf end
    end
    cls = cls or "WARRIOR"

    local lvl = tonumber(playerLevel)
    if not lvl and type(UnitLevel) == "function" then
        local ok, l = pcall(UnitLevel, "player")
        if ok and tonumber(l) then lvl = tonumber(l) end
    end
    lvl = math_max(1, math_floor(lvl or 60))

    local itemType, itemSubType, equipLoc = itemTypeOverride, itemSubTypeOverride, equipLocOverride
    if (not equipLoc or equipLoc == "") and itemLinkOrID then
        if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
            local ok, _, it, ist, el = pcall(C_Item.GetItemInfoInstant, itemLinkOrID)
            if ok then
                itemType = itemType or it
                itemSubType = itemSubType or ist
                equipLoc = equipLoc or el
            end
        elseif type(GetItemInfoInstant) == "function" then
            local ok, _, it, ist, el = pcall(GetItemInfoInstant, itemLinkOrID)
            if ok then
                itemType = itemType or it
                itemSubType = itemSubType or ist
                equipLoc = equipLoc or el
            end
        end
    end

    if not equipLoc or equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP" or equipLoc == "INVTYPE_BAG" then
        return false, "Not equipment"
    end
    if not EQUIP_LOC_MAP[equipLoc] then
        return false, "Non-gear slot"
    end

    local tLow = str_lower(tostring(itemType or ""))
    local sLow = str_lower(tostring(itemSubType or ""))

    if tLow == "armor" or equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_CLOAK" or equipLoc == "INVTYPE_HEAD"
        or equipLoc == "INVTYPE_SHOULDER" or equipLoc == "INVTYPE_CHEST" or equipLoc == "INVTYPE_ROBE"
        or equipLoc == "INVTYPE_WAIST" or equipLoc == "INVTYPE_LEGS" or equipLoc == "INVTYPE_FEET"
        or equipLoc == "INVTYPE_WRIST" or equipLoc == "INVTYPE_HAND"
    then
        local ak = NormalizeArmorKey(itemSubType, equipLoc)
        if ak == "universal" then return true, nil end
        local allowed = CLASS_ARMOR_PROF[cls]
        local rule = allowed and allowed[ak]
        if not rule then return false, "Cannot wear " .. tostring(itemSubType or ak) end
        if type(rule) == "number" and lvl < rule then
            return false, "Requires Lv " .. tostring(rule) .. " for " .. tostring(itemSubType or ak)
        end
        return true, nil
    end

    if tLow == "weapon" or equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_2HWEAPON"
        or equipLoc == "INVTYPE_WEAPONMAINHAND" or equipLoc == "INVTYPE_WEAPONOFFHAND"
        or equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT" or equipLoc == "INVTYPE_THROWN"
    then
        if sLow == "" then return true, nil end
        local allowed = CLASS_WEAPON_PROF[cls]
        if allowed and allowed[sLow] then return true, nil end
        return false, "Cannot wield " .. tostring(itemSubType or sLow)
    end

    return true, nil
end

-- ============================================================================
-- Stat / Enchant / Food Scoring Helpers
-- ============================================================================

function Data:ScoreStatsForSpec(stats, specCtx)
    if type(stats) ~= "table" then return 0 end
    local ctx = specCtx or self:GetPlayerSpecContext()
    local w = ctx.weights or ARCHETYPE_WEIGHTS.melee_str
    local total = 0
    for k, v in pairs(stats) do
        local num = tonumber(v) or 0
        local wt = w[k]
        if wt then
            total = total + (num * wt)
        elseif k == "threat" then
            -- Fallback if threat weight omitted
            total = total + 0
        end
    end
    return total
end

function Data:ScoreEnchantForSpec(ench, specCtx)
    if type(ench) ~= "table" then return 0, nil end
    local ctx = specCtx or self:GetPlayerSpecContext()
    local bis = ench.bis or {}
    local rank = nil
    if ctx.schoolTag and bis[ctx.schoolTag] then
        rank = bis[ctx.schoolTag]
    elseif bis[ctx.archetype] then
        rank = bis[ctx.archetype]
    end
    local statScore = self:ScoreStatsForSpec(ench.stats, ctx)
    local bisBonus = 0
    if rank == 1 then bisBonus = 220
    elseif rank == 2 then bisBonus = 120
    elseif rank == 3 then bisBonus = 60 end
    return bisBonus + statScore, rank
end

function Data:ScoreFoodForSpec(food, specCtx)
    if type(food) ~= "table" then return 0 end
    local ctx = specCtx or self:GetPlayerSpecContext()
    if food.utility then return 0.5 end
    local sc = self:ScoreStatsForSpec(food.stats, ctx)
    return sc
end

function Data:GetTopBiSFoodScoreForLevel(specCtx, playerLevel)
    local ctx = specCtx or self:GetPlayerSpecContext()
    local lvl = math_max(1, math_floor(tonumber(playerLevel) or ctx.level or 60))
    local best = 0
    for i = 1, #Data.FOOD_CATALOG do
        local fd = Data.FOOD_CATALOG[i]
        if (not fd.utility) and (tonumber(fd.reqLevel) or 0) <= lvl then
            local sc = self:ScoreFoodForSpec(fd, ctx)
            if sc > best then best = sc end
        end
    end
    return best
end

if type(NS) == "table" then
    NS.ForeverBarkerData = Data
end
_G.ForeverBarkerData = Data
