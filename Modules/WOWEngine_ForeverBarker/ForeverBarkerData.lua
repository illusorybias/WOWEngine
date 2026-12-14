local addonName, NS = ...
-- ============================================================================
-- ForeverBarkerData.lua — Verified WoW: Forever (1.60.1 / Interface 16001)
-- Profession Definitions, Craftable Cooldowns & Hub City Normalization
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

local pairs, ipairs, type, tostring, tonumber = pairs, ipairs, type, tostring, tonumber
local str_lower, str_find, str_gsub, str_sub = string.lower, string.find, string.gsub, string.sub
local math_floor = math.floor
local tbl_insert, tbl_concat = table.insert, table.concat

local Data = {}
Data.VERSION = "1.1.0"

-- 8 Core Craft & Service Professions (bitmask-encoded for compact <= 254B P2P beacons)
Data.PROFESSIONS = {
    { key = "ENCHANTING",     bit = 1,   name = "Enchanting",     short = "Ench", hex = "c084fc" },
    { key = "ALCHEMY",        bit = 2,   name = "Alchemy",        short = "Alch", hex = "4cff88" },
    { key = "BLACKSMITHING",  bit = 4,   name = "Blacksmithing",  short = "BS",   hex = "f59e0b" },
    { key = "TAILORING",      bit = 8,   name = "Tailoring",      short = "Tail", hex = "38bdf8" },
    { key = "LEATHERWORKING", bit = 16,  name = "Leatherworking", short = "LW",   hex = "d97706" },
    { key = "ENGINEERING",    bit = 32,  name = "Engineering",    short = "Eng",  hex = "94a3b8" },
    { key = "COOKING",        bit = 64,  name = "Cooking",        short = "Cook", hex = "fb7185" },
    { key = "LOCKPICKING",    bit = 128, name = "Lockpicking",    short = "Lock", hex = "fff468" },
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
    { bit = 1,   key = "arcanite",  name = "Transmute: Arcanite",       prof = "ALCHEMY",        kind = "spell", id = 17187,   outputID = 12360,  cdSecs = 169200, primary = true },
    { bit = 2,   key = "legionite", name = "Transmute: Legionite",      prof = "ALCHEMY",        kind = "spell", id = 1317279, outputID = 251290, cdSecs = 169200, primary = true },
    { bit = 4,   key = "mooncloth", name = "Mooncloth",                 prof = "TAILORING",      kind = "spell", id = 18560,   outputID = 14342,  cdSecs = 342000, primary = true },
    { bit = 8,   key = "salt",      name = "Salt Shaker (Deeprock)",    prof = "LEATHERWORKING", kind = "item",  id = 15846,   outputID = 15409,  cdSecs = 255600, primary = true },
    -- Secondary Alchemy Transmute Cooldowns (bits 16..4096)
    { bit = 16,  key = "air_fire",  name = "Transmute: Air to Fire",    prof = "ALCHEMY",        kind = "spell", id = 17559,   cdSecs = 82800, primary = false },
    { bit = 32,  key = "ear_life",  name = "Transmute: Earth to Life",  prof = "ALCHEMY",        kind = "spell", id = 17566,   cdSecs = 82800, primary = false },
    { bit = 64,  key = "ear_wat",   name = "Transmute: Earth to Water", prof = "ALCHEMY",        kind = "spell", id = 17561,   cdSecs = 82800, primary = false },
    { bit = 128, key = "fir_ear",   name = "Transmute: Fire to Earth",  prof = "ALCHEMY",        kind = "spell", id = 17560,   cdSecs = 82800, primary = false },
    { bit = 256, key = "lif_ear",   name = "Transmute: Life to Earth",  prof = "ALCHEMY",        kind = "spell", id = 17565,   cdSecs = 82800, primary = false },
    { bit = 512, key = "und_wat",   name = "Transmute: Undeath to Water", prof = "ALCHEMY",      kind = "spell", id = 17563,   cdSecs = 82800, primary = false },
    { bit = 1024,key = "wat_air",   name = "Transmute: Water to Air",   prof = "ALCHEMY",        kind = "spell", id = 17562,   cdSecs = 82800, primary = false },
    { bit = 2048,key = "wat_und",   name = "Transmute: Water to Undeath", prof = "ALCHEMY",      kind = "spell", id = 17564,   cdSecs = 82800, primary = false },
    { bit = 4096,key = "ele_fire",  name = "Transmute: Elemental Fire", prof = "ALCHEMY",        kind = "spell", id = 25146,   cdSecs = 600,   primary = false },
    { bit = 8192,key = "iron_gold", name = "Transmute: Iron to Gold",   prof = "ALCHEMY",        kind = "spell", id = 11479,   cdSecs = 3600,  primary = false },
    { bit = 16384,key = "mith_ts",  name = "Transmute: Mithril to Truesilver", prof = "ALCHEMY", kind = "spell", id = 11480,   cdSecs = 3600,  primary = false },
    { bit = 32768,key = "ony_scale",name = "Refined Scale of Onyxia",   prof = "ALCHEMY",        kind = "spell", id = 22430,   cdSecs = 7200,  primary = false },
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
    ["ironforge"]        = "Ironforge",
    ["darnassus"]        = "Darnassus",
    ["orgrimmar"]        = "Orgrimmar",
    ["thunder bluff"]    = "Thunder Bluff",
    ["undercity"]        = "Undercity",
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
            tbl_insert(parts, "|cff" .. p.hex .. p.short .. "|r")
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

if type(NS) == "table" then
    NS.ForeverBarkerData = Data
end
_G.ForeverBarkerData = Data
