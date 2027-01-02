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
local raw_lower, raw_upper = string.lower, string.upper
local str_find, str_gsub, str_sub, str_match, str_gmatch, str_format, str_byte, str_char =
    string.find, string.gsub, string.sub, string.match, string.gmatch, string.format, string.byte, string.char
local math_floor, math_max, math_min, math_abs = math.floor, math.max, math.min, math.abs

local ASCII_LOWER_MAP, ASCII_UPPER_MAP, UTF8_C3_LOWER_MAP, UTF8_C3_UPPER_MAP = {}, {}, {}, {}
for b = 65, 90 do
    local u, l = str_char(b), str_char(b + 32)
    ASCII_LOWER_MAP[u] = l
    ASCII_UPPER_MAP[l] = u
end
for b = 128, 158 do
    if b ~= 151 then
        local uSeq, lSeq = "\195" .. str_char(b), "\195" .. str_char(b + 32)
        UTF8_C3_LOWER_MAP[uSeq] = lSeq
        UTF8_C3_UPPER_MAP[lSeq] = uSeq
    end
end
local function str_lower(s)
    if type(s) ~= "string" then s = tostring(s or "") end
    if not str_find(s, "[\128-\255]") then return raw_lower(s) end
    s = str_gsub(s, "[A-Z]", ASCII_LOWER_MAP)
    return (str_gsub(s, "\195[\128-\158]", UTF8_C3_LOWER_MAP))
end
local function str_upper(s)
    if type(s) ~= "string" then s = tostring(s or "") end
    if not str_find(s, "[\128-\255]") then return raw_upper(s) end
    s = str_gsub(s, "[a-z]", ASCII_UPPER_MAP)
    return (str_gsub(s, "\195[\160-\190]", UTF8_C3_UPPER_MAP))
end
local tbl_insert, tbl_concat, tbl_sort = table.insert, table.concat, table.sort

local Data = {}
Data.VERSION = "1.5.1"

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

-- Major City & Hub Normalization (Strictly WoW: Forever 1.60.1 Horde, Alliance, Neutral + Forever Exclusive Hubs; zero TBC bleed)
local CITY_HUBS = {
    ["stormwind city"]   = "Stormwind City",
    ["stormwind"]        = "Stormwind City",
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
    ["powderfuse port"]  = "Powderfuse Port",
    ["barkskin burrow"]  = "Barkskin Burrow",
    ["city of dalaran"]  = "City of Dalaran",
    ["dalaran"]          = "City of Dalaran",
    ["barrow deeps"]     = "Barrow Deeps",
    ["hyjal summit"]     = "Hyjal Summit",
    ["darkspear islands"]= "Darkspear Islands",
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

-- ============================================================================
-- FU-135: Dedicated Trade & Crafting Common Terms & Meanings Directory (LEXICON)
-- 6 Structured Dictionaries + Custom User Alias Support + Grammar Matrix
-- Verified strictly for WoW: Forever (1.60.1 / Interface 16001) | Zero Guessed IDs
-- ============================================================================

local math_min, math_abs = math.min, math.abs

Data.OFFER_CATEGORIES = {
    { id = "ALL",            label = "All",               short = "All" },
    { id = "ENCHANTING",     label = "Enchanting",        short = "Enchants" },
    { id = "ALCHEMY",        label = "Alchemy",           short = "Alchemy" },
    { id = "BLACKSMITHING",  label = "Blacksmithing",     short = "Smithing" },
    { id = "ENGINEERING",    label = "Engineering",       short = "Eng" },
    { id = "LEATHERWORKING", label = "Leatherworking",    short = "Leather" },
    { id = "TAILORING",      label = "Tailoring",         short = "Tailor" },
    { id = "PORTALS_LOCKS",  label = "Portals / Locks",   short = "Port/Lock" },
    { id = "MATERIALS",      label = "Materials / Items", short = "Materials" },
}

local LEXICON = {}
Data.LEXICON = LEXICON
Data.BarkerTermDirectory = LEXICON

-- 1. PROFESSIONS (Aliases -> Canonical Profession Key & Display Label)
LEXICON.PROFESSIONS = {
    { key = "ENCHANTING",     name = "Enchanting",         category = "ENCHANTING",     meaning = "Weapon, armor & custom Forever neck/off-hand enchanting + disenchanting", aliases = { "enchanting", "enchanter", "enchant", "enchants", "ench", "chant", "chanter", "chants", "de", "disenchant", "disenchanting", "enchating" } },
    { key = "ALCHEMY",        name = "Alchemy",            category = "ALCHEMY",        meaning = "Transmutes (Arcanite, Legionite, Elements), flasks, elixirs & potions", aliases = { "alchemy", "alchemist", "alch", "xmute", "xmutes", "transmute", "transmutes", "transmutation", "flask", "flasks", "pot", "pots", "potion", "potions", "elixir", "elixirs" } },
    { key = "BLACKSMITHING",  name = "Blacksmithing",      category = "BLACKSMITHING",  meaning = "Plate/mail smithing, weaponsmithing, spurs, shield spikes & stones", aliases = { "blacksmithing", "blacksmith", "bs", "smith", "smithing", "armorsmith", "weaponsmith", "axesmith", "hammersmith", "swordsmith", "spurs", "shield spike", "spike", "counterweight", "sharpening" } },
    { key = "LEATHERWORKING", name = "Leatherworking",     category = "LEATHERWORKING", meaning = "Tribal/Elemental/Dragonscale leatherworking, armor kits & Deeprock Salt CD", aliases = { "leatherworking", "leatherworker", "leatherwork", "lw", "armor kit", "armor kits", "salt shaker", "deeprock salt", "tribal lw", "elemental lw", "dragonscale lw" } },
    { key = "TAILORING",      name = "Tailoring",          category = "TAILORING",      meaning = "Cloth gear, Mooncloth cooldown & 14-18 slot bags", aliases = { "tailoring", "tailor", "bags", "bag maker", "mooncloth cd" } },
    { key = "ENGINEERING",    name = "Engineering",        category = "ENGINEERING",    meaning = "Gnomish/Goblin engineering scopes, repair bots, cables, disks & ammo", aliases = { "engineering", "engineer", "eng", "engi", "scope", "scopes", "cables", "jumper cables", "repair bot", "gnomish", "goblin eng" } },
    { key = "COOKING",        name = "Cooking",            category = "ALL",            meaning = "Classic & Forever 1.60.1 buff foods, smoothies, teas & Lv 55 raid feasts", aliases = { "cooking", "cook", "chef", "smoothie", "smoothies", "feast", "feasts" } },
    { key = "MINING",         name = "Mining & Smelting",  category = "MATERIALS",      meaning = "Ore smelting (Dark Iron, Thorium, Truesilver, Mithril, Gold, Silver)", aliases = { "mining", "miner", "smelt", "smelting" } },
    { key = "LOCKPICKING",    name = "Lockpicking",        category = "PORTALS_LOCKS",  meaning = "Rogue lockbox unlocking (1-300) & dungeon doors", aliases = { "lockpicking", "lockpick", "lockpicker", "lockboxes", "lockbox", "junkbox", "boxes", "pick lock", "unlock", "doors" } },
    { key = "PORTALS",        name = "Portals & Travel",   category = "PORTALS_LOCKS",  meaning = "Mage capital portals, Lv 55 water/food & Forever Scroll of Liminal Passage", aliases = { "portals", "portal", "port", "ports", "55 water", "mage water", "food/water", "liminal", "liminal passage", "summon", "summons", "taxi" } },
    { key = "LIBRAMS",        name = "Librams & Arcanums", category = "MATERIALS",      meaning = "Head/Leg Arcanum & ZG/Forever Libram turn-in enchants", aliases = { "arcanum", "arcanums", "libram", "librams" } },
}

-- 2. ENCHANTS_AND_CRAFTS (Slang, Abbreviations & Typos -> Canonical Display Name + Slot + Profession + Verified SpellID/ItemID)
LEXICON.ENCHANTS_AND_CRAFTS = {
    -- Weapon Enchants (Classic + WoW: Forever 1.60.1 Verified)
    { name = "Crusader",                  prof = "ENCHANTING", slot = "Weapon",     spellID = 20034,   meaning = "Enchant Weapon - Crusader (100 Str + heal proc)", aliases = { "crusader", "crus", "sader", "crusder", "cruzader", "enchant weapon - crusader" } },
    { name = "Fiery Weapon",              prof = "ENCHANTING", slot = "Weapon",     spellID = 13898,   meaning = "Enchant Weapon - Fiery Weapon (40 Fire dmg proc)", aliases = { "fiery", "fiery weapon", "fiery wep", "firey", "firey weapon", "enchant weapon - fiery weapon" } },
    { name = "Lifestealing",              prof = "ENCHANTING", slot = "Weapon",     spellID = 20032,   meaning = "Enchant Weapon - Lifestealing (30 Shadow drain proc)", aliases = { "lifestealing", "lifesteal", "life steal", "ls", "enchant weapon - lifestealing" } },
    { name = "Icy Chill",                 prof = "ENCHANTING", slot = "Weapon",     spellID = 20029,   meaning = "Enchant Weapon - Icy Chill (chill slow proc)", aliases = { "icy chill", "icy", "ice chill", "enchant weapon - icy chill" } },
    { name = "Unholy Weapon",             prof = "ENCHANTING", slot = "Weapon",     spellID = 20033,   meaning = "Enchant Weapon - Unholy Weapon (curse melee dmg proc)", aliases = { "unholy", "unholy weapon", "unholy wep", "enchant weapon - unholy weapon" } },
    { name = "+30 Spell Power (Weapon)",  prof = "ENCHANTING", slot = "Weapon",     spellID = 22749,   meaning = "Enchant Weapon - Spell Power (+30 Spell Damage)", aliases = { "30 sp", "+30 sp", "30sp", "+30sp", "30 spell power", "+30 spell power", "spell power weapon", "spellpower wep", "enchant weapon - spell power" } },
    { name = "+55 Healing (Weapon)",      prof = "ENCHANTING", slot = "Weapon",     spellID = 22750,   meaning = "Enchant Weapon - Healing Power (+55 Healing / +19 SP)", aliases = { "55 heal", "+55 heal", "55heal", "+55heal", "55 healing", "+55 healing", "healing power weapon", "enchant weapon - healing power" } },
    { name = "+15 Agility (Weapon)",      prof = "ENCHANTING", slot = "Weapon",     spellID = 23800,   meaning = "Enchant Weapon - Agility (+15 Agility 1H)", aliases = { "15 agi 1h", "+15 agi 1h", "15 agi wep", "+15 agi wep", "15 agi weapon", "+15 agi weapon", "1h agi", "enchant weapon - agility" } },
    { name = "+15 Strength (Weapon)",     prof = "ENCHANTING", slot = "Weapon",     spellID = 23799,   meaning = "Enchant Weapon - Strength (+15 Strength 1H)", aliases = { "15 str 1h", "+15 str 1h", "15 str wep", "+15 str wep", "15 str weapon", "+15 str weapon", "1h str", "enchant weapon - strength" } },
    { name = "+22 Intellect (Weapon)",    prof = "ENCHANTING", slot = "Weapon",     spellID = 23804,   meaning = "Enchant Weapon - Mighty Intellect (+22 Intellect)", aliases = { "22 int", "+22 int", "22int", "+22int", "mighty int", "mighty intellect", "enchant weapon - mighty intellect" } },
    { name = "+22 Spirit (Weapon)",       prof = "ENCHANTING", slot = "Weapon",     spellID = 23803,   meaning = "Enchant Weapon - Mighty Spirit (+20/+22 Spirit)", aliases = { "22 spi", "+22 spi", "20 spi", "+20 spi", "22 spirit", "+22 spirit", "mighty spirit", "enchant weapon - mighty spirit" } },
    { name = "+5 Weapon Damage",          prof = "ENCHANTING", slot = "Weapon",     spellID = 20031,   meaning = "Enchant Weapon - Superior Striking (+5 Weapon Damage)", aliases = { "+5 wep", "5 wep dmg", "+5 wep dmg", "+5 dmg", "superior striking", "+5 striking", "enchant weapon - superior striking" } },
    { name = "Winter's Might",            prof = "ENCHANTING", slot = "Weapon",     spellID = 21931,   meaning = "Enchant Weapon - Winter's Might (+7/+15 Frost Spell Power)", aliases = { "winter's might", "winters might" } },
    { name = "Demonslaying",              prof = "ENCHANTING", slot = "Weapon",     spellID = 13915,   meaning = "Enchant Weapon - Demonslaying (proc vs Demons)", aliases = { "demonslaying", "demonslayer" } },
    -- WoW: Forever 1.60.1 Custom Barrens & Weapon Enchants
    { name = "Revelation",                prof = "ENCHANTING", slot = "Weapon",     spellID = 1248805, meaning = "WoW: Forever Barrens/Redridge Enchant Weapon - Revelation (next non-periodic spell +100% Crit proc)", aliases = { "rev", "revelation", "enchant weapon - revelation" } },
    { name = "Insight",                   prof = "ENCHANTING", slot = "Weapon",     spellID = 1248757, meaning = "WoW: Forever Barrens/Redridge Enchant Weapon - Insight (+100% Spirit for 10s spellcast proc)", aliases = { "insight", "enchant weapon - insight" } },
    { name = "Recovery",                  prof = "ENCHANTING", slot = "Weapon",     spellID = 1248760, meaning = "WoW: Forever Barrens/Redridge Enchant Weapon - Recovery (Parry/Dodge heals 5% max HP, 10s ICD)", aliases = { "rec", "recovery", "enchant weapon - recovery" } },
    { name = "All Barrens Enchants",      prof = "ENCHANTING", slot = "All Slots",  spellID = nil,     meaning = "All 22 WoW: Forever Merchant's Favor Enchants (Barrens DSL [H] / Redridge ACA [A]: Rev/Insight/Rec, 5 Necklaces, +8% Speed, +65 SP 2H, Wisdom OH, Bracers, Gloves, Cloak & Chest)", aliases = { "all barens enchants", "all barrens enchants", "barens enchants", "barrens enchants", "all barens", "all barrens", "barens", "barrens enchant", "all dsl enchants", "all favor enchants", "all merchant patterns", "all suppliers" } },
    { name = "All Redridge Enchants",     prof = "ENCHANTING", slot = "All Slots",  spellID = nil,     meaning = "All 22 WoW: Forever Alliance ACA Redridge Mountains Favor enchants (Alliance counterpart to Barrens DSL enchants)", aliases = { "all redridge enchants", "redridge enchants", "all redridge", "all aca enchants", "aca enchants" } },
    { name = "Grand Crusader",            prof = "ENCHANTING", slot = "Weapon",     spellID = 1231128, meaning = "WoW: Forever Enchant Weapon - Grand Crusader", aliases = { "grand crusader" } },
    { name = "Grand Sorcerer",            prof = "ENCHANTING", slot = "Weapon",     spellID = 1231164, meaning = "WoW: Forever Enchant Weapon - Grand Sorcerer", aliases = { "grand sorcerer" } },
    -- 2H Weapon Enchants (Classic + Forever 1.60.1 Custom)
    { name = "2H Agi Weapon",             prof = "ENCHANTING", slot = "2H Weapon",  spellID = 27837,   meaning = "Enchant 2H Weapon - Agility (+25 Agility on 2H)", aliases = { "2h agi weapon", "2h agi wep", "2h agi", "25 agi 2h", "+25 agi 2h", "+25 agi", "25 agi", "agi 2h", "2h agility", "enchant 2h weapon - agility" } },
    { name = "+15 Agility 2H",            prof = "ENCHANTING", slot = "2H Weapon",  spellID = 1248510, meaning = "WoW: Forever Enchant 2H Weapon - Lesser Agility (+15 Agility 2H)", aliases = { "15 agi 2h", "+15 agi 2h", "lesser agility 2h" } },
    { name = "+25 Strength 2H",           prof = "ENCHANTING", slot = "2H Weapon",  spellID = 1248668, meaning = "WoW: Forever Enchant 2H Weapon - Strength (+25 Strength 2H)", aliases = { "25 str 2h", "+25 str 2h", "2h str", "2h strength" } },
    { name = "+65 Spell Power 2H",        prof = "ENCHANTING", slot = "2H Weapon",  spellID = 1219580, meaning = "WoW: Forever Enchant 2H Weapon - Spellblasting (+65 Spell Power 2H)", aliases = { "+65 sp 2h", "65 sp 2h", "+65sp 2h", "65sp 2h", "65 sp", "+65 sp", "spellblasting", "2h spellblasting", "enchant 2h weapon - spellblasting" } },
    { name = "+100 Healing Power 2H",     prof = "ENCHANTING", slot = "2H Weapon",  spellID = 1248636, meaning = "WoW: Forever Enchant 2H Weapon - Mighty Healing Power (+100 Heal 2H)", aliases = { "+100 heal 2h", "100 heal 2h", "mighty healing 2h", "mighty healing power" } },
    { name = "+55 Spell Power 2H",        prof = "ENCHANTING", slot = "2H Weapon",  spellID = 1248607, meaning = "WoW: Forever Enchant 2H Weapon - Mighty Spell Power (+55 SP/Heal 2H)", aliases = { "+55 sp 2h", "55 sp 2h", "mighty spell power 2h" } },
    { name = "+9 2H Weapon Damage",       prof = "ENCHANTING", slot = "2H Weapon",  spellID = 20030,   meaning = "Enchant 2H Weapon - Superior Impact (+9 2H Damage)", aliases = { "+9 2h", "9 2h dmg", "+9 2h dmg", "superior impact", "+9 impact" } },
    { name = "+9 Intellect 2H",           prof = "ENCHANTING", slot = "2H Weapon",  spellID = 20036,   meaning = "Enchant 2H Weapon - Major Intellect (+9 Intellect)", aliases = { "9 int 2h", "+9 int 2h", "major int 2h", "major intellect 2h" } },
    { name = "+9 Spirit 2H",              prof = "ENCHANTING", slot = "2H Weapon",  spellID = 20035,   meaning = "Enchant 2H Weapon - Major Spirit (+9 Spirit)", aliases = { "9 spi 2h", "+9 spi 2h", "major spirit 2h" } },
    -- Custom Forever 1.60.1 Necklace & Off-Hand & Gloves Enchants
    { name = "Necklace Enchants",         prof = "ENCHANTING", slot = "Neck",       spellID = 1249057, meaning = "WoW: Forever custom Necklace enchants (+5 Str/Agi/Def, +6 SP, +11 Heal)", aliases = { "necklace", "necklaces", "neck", "neck enchant", "neck enchants", "necklace enchant", "necklace enchants" } },
    { name = "Cloak Enchants",            prof = "ENCHANTING", slot = "Cloak",      spellID = nil,     meaning = "Cloak enchants (+5 Agi, Subtlety, Dodge, Greater Resistance, Defense)", aliases = { "cloaks", "cloak", "cloak enchant", "cloak enchants" } },
    { name = "+12 Spirit Off-Hand",       prof = "ENCHANTING", slot = "Off-Hand",   spellID = 1219578, meaning = "WoW: Forever Enchant Off-Hand - Excellent Spirit (+12 Spirit)", aliases = { "+12 spirit off-hand", "12 spirit off-hand", "+12 spirit offhand", "12 spirit offhand", "+12 spi oh", "12 spi oh", "+12 spi off-hand", "excellent spirit" } },
    { name = "+9 Intellect Off-Hand",     prof = "ENCHANTING", slot = "Off-Hand",   spellID = 1219577, meaning = "WoW: Forever Enchant Off-Hand - Superior Intellect (+9 Intellect)", aliases = { "+9 int off-hand", "9 int off-hand", "+9 int oh", "9 int oh", "+9 intellect off-hand" } },
    { name = "Wisdom Off-Hand",           prof = "ENCHANTING", slot = "Off-Hand",   spellID = 1219579, meaning = "WoW: Forever Enchant Off-Hand - Wisdom (+6 Int / +5 Spi)", aliases = { "wisdom off-hand", "wisdom offhand", "wisdom oh" } },
    { name = "Lotus Claw",                prof = "ENCHANTING", slot = "Gloves",     spellID = 1294054, meaning = "WoW: Forever Enchant Gloves - Lotus Claw (Mount Hyjal bonus Death Lotus proc)", aliases = { "lotus claw", "lotus gloves", "death lotus enchant", "enchant gloves - lotus claw" } },
    { name = "Skinning +10",              prof = "ENCHANTING", slot = "Gloves",     spellID = 1248528, meaning = "WoW: Forever Enchant Gloves - Advanced Skinning (+10 Skinning)", aliases = { "skinning+10", "skinning +10", "+10 skin", "10 skin", "+10 skinning", "10 skinning", "skin+10", "skin +10", "10skin", "+10skin", "adv skinning", "advanced skinning", "enchant gloves - advanced skinning" } },
    { name = "Skinning +5",               prof = "ENCHANTING", slot = "Gloves",     spellID = 13698,   meaning = "Enchant Gloves - Skinning (+5 Skinning)", aliases = { "skinning+5", "skinning +5", "+5 skin", "5 skin", "+5 skinning", "enchant gloves - skinning" } },
    -- Chest Enchants
    { name = "+4 All Stats (Chest)",      prof = "ENCHANTING", slot = "Chest",      spellID = 20025,   meaning = "Enchant Chest - Greater Stats (+4 All Stats)", aliases = { "+4 all stats", "4 all stats", "+4 stats", "4 stats", "4stats", "+4stats", "greater stats", "+4 stats chest", "4 stats chest", "enchant chest - greater stats" } },
    { name = "+3 All Stats (Chest)",      prof = "ENCHANTING", slot = "Chest",      spellID = 13941,   meaning = "Enchant Chest - Stats (+3 All Stats)", aliases = { "+3 all stats", "3 all stats", "+3 stats", "3 stats", "+3 stats chest", "3 stats chest" } },
    { name = "+100 Health (Chest)",       prof = "ENCHANTING", slot = "Chest",      spellID = 20026,   meaning = "Classic shorthand (reworked in WoW: Forever 1.60.1 to +10 Stamina Chest on spell 20026)", aliases = { "100 hp", "+100 hp", "100hp", "+100hp", "100 health", "+100 health", "major health" } },
    { name = "+150 Mana (Chest)",         prof = "ENCHANTING", slot = "Chest",      spellID = 20028,   meaning = "Classic shorthand (reworked in WoW: Forever 1.60.1 to +10 Intellect Chest on spell 20028)", aliases = { "150 mana", "+150 mana", "150mp", "major mana chest" } },
    { name = "+10 Stamina Chest",         prof = "ENCHANTING", slot = "Chest",      spellID = 20026,   meaning = "Enchant Chest - Major Stamina (+10 Stamina)", aliases = { "10stamchest", "+10 stam chest", "10 stam chest", "+10 stamina chest", "10 stamina chest", "major stamina chest" } },
    { name = "+10 Intellect Chest",       prof = "ENCHANTING", slot = "Chest",      spellID = 20028,   meaning = "Enchant Chest - Major Intellect (+10 Intellect)", aliases = { "10intchest", "+10 int chest", "10 int chest", "+10 intellect chest", "10 intellect chest", "major intellect chest" } },
    { name = "Absorption (Chest)",        prof = "ENCHANTING", slot = "Chest",      spellID = 1249071, meaning = "WoW: Forever Enchant Chest - Absorption (+4 Def & absorb proc)", aliases = { "absorption chest", "enchant chest - absorption" } },
    -- Bracer, Gloves, Boots, Cloak, Shield Enchants
    { name = "+9 Strength Bracers",       prof = "ENCHANTING", slot = "Bracers",    spellID = 20010,   meaning = "Enchant Bracer - Superior Strength (+9 Strength)", aliases = { "9strg bracer", "9strgbracer", "9 strg bracer", "9 str bracer", "+9 str bracer", "+9 str bracers", "9 str bracers", "+9 strength bracers", "superior strength bracer" } },
    { name = "+9 Agility Bracers",        prof = "ENCHANTING", slot = "Bracers",    spellID = 1248599, meaning = "WoW: Forever Enchant Bracer - Superior Agility (+9 Agility)", aliases = { "+9 agi bracers", "9 agi bracers", "+9 agi bracer", "9 agi bracer", "9agi bracer", "9agibracer", "superior agility bracer" } },
    { name = "+9 Stamina Bracers",        prof = "ENCHANTING", slot = "Bracers",    spellID = 20011,   meaning = "Enchant Bracer - Superior Stamina (+9 Stamina)", aliases = { "+9 stam bracers", "9 stam bracers", "+9 stam bracer", "9 stam bracer", "9stam bracer", "superior stamina bracer" } },
    { name = "+16 Spell Power Bracers",   prof = "ENCHANTING", slot = "Bracers",    spellID = 1220624, meaning = "WoW: Forever Enchant Bracer - Greater Spellpower (+16 SP)", aliases = { "+16 sp bracers", "16 sp bracers", "16sp bracer", "greater spellpower bracer" } },
    { name = "+24 Healing Bracers",       prof = "ENCHANTING", slot = "Bracers",    spellID = 23802,   meaning = "Enchant Bracer - Healing Power (+24 Healing)", aliases = { "+24 heal bracers", "24 heal bracers", "24 heal bracer", "healing power bracer" } },
    { name = "+4 MP5 Bracers",            prof = "ENCHANTING", slot = "Bracers",    spellID = 23801,   meaning = "Enchant Bracer - Mana Regeneration (+4 MP5)", aliases = { "+4 mp5", "4 mp5", "4mp5", "mp5 bracers", "mana regen bracer" } },
    { name = "+8% Speed",                 prof = "ENCHANTING", slot = "Boots",      spellID = 1328948, meaning = "WoW: Forever Enchant Boots - Speed (+8% Move Speed)", aliases = { "8% speed", "+8% speed", "8% move speed", "8 speed", "boots speed", "enchant boots - speed" } },
    { name = "Minor Speed (Boots)",       prof = "ENCHANTING", slot = "Boots",      spellID = 13890,   meaning = "Enchant Boots - Minor Speed (+4% Move Speed)", aliases = { "minor speed", "boot speed", "minor speed boots", "enchant boots - minor speed" } },
    { name = "Riding Skill (Gloves)",     prof = "ENCHANTING", slot = "Gloves",     spellID = 13947,   meaning = "Enchant Gloves - Riding Skill (+Mount Speed)", aliases = { "riding skill", "riding", "riding gloves", "mount speed gloves" } },
    { name = "+15 Agility Gloves",        prof = "ENCHANTING", slot = "Gloves",     spellID = 25080,   meaning = "Enchant Gloves - Superior Agility (+15 Agility)", aliases = { "15agi gloves", "+15 agi gloves", "15 agi gloves", "superior agility gloves" } },
    { name = "+15 Strength Gloves",       prof = "ENCHANTING", slot = "Gloves",     spellID = 1248640, meaning = "WoW: Forever Enchant Gloves - Superior Strength (+15 Strength)", aliases = { "15str gloves", "+15 str gloves", "15 str gloves", "superior strength gloves" } },
    { name = "+35 Healing Gloves",        prof = "ENCHANTING", slot = "Gloves",     spellID = 25079,   meaning = "Enchant Gloves - Healing Power (+35 Healing)", aliases = { "+35 heal gloves", "35 heal gloves", "35 healing gloves" } },
    { name = "+20 Fire Power Gloves",     prof = "ENCHANTING", slot = "Gloves",     spellID = 25078,   meaning = "Enchant Gloves - Fire Power (+20 Fire Damage)", aliases = { "fire power", "+20 fire", "20 fire gloves", "+20 fire gloves" } },
    { name = "+20 Frost Power Gloves",    prof = "ENCHANTING", slot = "Gloves",     spellID = 25074,   meaning = "Enchant Gloves - Frost Power (+20 Frost Damage)", aliases = { "frost power", "+20 frost", "20 frost gloves", "+20 frost gloves" } },
    { name = "+20 Shadow Power Gloves",   prof = "ENCHANTING", slot = "Gloves",     spellID = 25073,   meaning = "Enchant Gloves - Shadow Power (+20 Shadow Damage)", aliases = { "shadow power", "+20 shadow", "20 shadow gloves", "+20 shadow gloves" } },
    { name = "+20 Arcane Power Gloves",   prof = "ENCHANTING", slot = "Gloves",     spellID = 1213626, meaning = "WoW: Forever Enchant Gloves - Arcane Power (+20 Arcane)", aliases = { "arcane power", "+20 arcane", "20 arcane gloves" } },
    { name = "+20 Nature Power Gloves",   prof = "ENCHANTING", slot = "Gloves",     spellID = 1248645, meaning = "WoW: Forever Enchant Gloves - Natural Power (+20 Nature)", aliases = { "natural power", "nature power", "+20 nature", "20 nature gloves" } },
    { name = "+20 Holy Power Gloves",     prof = "ENCHANTING", slot = "Gloves",     spellID = 1213622, meaning = "WoW: Forever Enchant Gloves - Holy Power (+20 Holy)", aliases = { "holy power", "+20 holy", "20 holy gloves" } },
    { name = "+2% Threat Gloves",         prof = "ENCHANTING", slot = "Gloves",     spellID = 25072,   meaning = "Enchant Gloves - Threat (+2% Threat)", aliases = { "threat gloves", "+2% threat", "2% threat" } },
    { name = "Minor Haste Gloves",        prof = "ENCHANTING", slot = "Gloves",     spellID = 13948,   meaning = "Enchant Gloves - Minor Haste (+1% Attack Speed)", aliases = { "minor haste", "1% haste gloves" } },
    { name = "Subtlety Cloak",            prof = "ENCHANTING", slot = "Cloak",      spellID = 25084,   meaning = "Enchant Cloak - Subtlety (-2% Threat)", aliases = { "subtlety", "subtlety cloak" } },
    { name = "+1% Dodge Cloak",           prof = "ENCHANTING", slot = "Cloak",      spellID = 25086,   meaning = "Enchant Cloak - Dodge (+1% Dodge)", aliases = { "1% dodge", "+1% dodge", "dodge cloak" } },
    { name = "Stealth Cloak",             prof = "ENCHANTING", slot = "Cloak",      spellID = 25083,   meaning = "Enchant Cloak - Stealth (+Stealth Level)", aliases = { "stealth cloak" } },
    { name = "+5 Agility Cloak",          prof = "ENCHANTING", slot = "Cloak",      spellID = 1219587, meaning = "WoW: Forever Enchant Cloak - Agility (+5 Agility)", aliases = { "+5 agi cloak", "5 agi cloak" } },
    { name = "+5 All Resist Cloak",       prof = "ENCHANTING", slot = "Cloak",      spellID = 20014,   meaning = "Enchant Cloak - Greater Resistance (+5 All Resist)", aliases = { "+5 all res", "5 all res", "greater resistance", "+5 resist cloak" } },
    { name = "+15 Fire Resist Cloak",     prof = "ENCHANTING", slot = "Cloak",      spellID = 25081,   meaning = "Enchant Cloak - Greater Fire Resistance (+15 FR)", aliases = { "15 fr", "+15 fr", "15 fire res", "greater fire resistance" } },
    { name = "+15 Nature Resist Cloak",   prof = "ENCHANTING", slot = "Cloak",      spellID = 25082,   meaning = "Enchant Cloak - Greater Nature Resistance (+15 NR)", aliases = { "15 nr", "+15 nr", "15 nature res", "greater nature resistance" } },
    { name = "+12 Stamina Shield",        prof = "ENCHANTING", slot = "Shield",     spellID = 1219581, meaning = "WoW: Forever Enchant Shield - Excellent Stamina (+12 Stamina)", aliases = { "+12 stam shield", "12 stam shield", "12stam shield", "+12 stamina shield", "12 stamina shield", "excellent stamina" } },
    { name = "+9 Stamina Shield",         prof = "ENCHANTING", slot = "Shield",     spellID = 20017,   meaning = "Enchant Shield - Greater Stamina (+9 Stamina)", aliases = { "+9 stam shield", "9 stam shield", "9stam shield" } },
    { name = "+1% Crit Shield",           prof = "ENCHANTING", slot = "Shield",     spellID = 1220623, meaning = "WoW: Forever Enchant Shield - Critical Strike (+1% Crit)", aliases = { "crit shield", "1% crit shield", "+1% crit shield" } },
    { name = "Brilliant Wizard Oil",      prof = "ENCHANTING", slot = "Weapon Oil", spellID = 25129, itemID = 20749, meaning = "Brilliant Wizard Oil (+36 SP & +1% Spell Crit)", aliases = { "brilliant wizard oil", "bwo", "wizard oil" } },
    { name = "Brilliant Mana Oil",        prof = "ENCHANTING", slot = "Weapon Oil", spellID = 25130, itemID = 20748, meaning = "Brilliant Mana Oil (+12 MP5 & +25 Healing)", aliases = { "brilliant mana oil", "bmo", "mana oil" } },
    -- Alchemy Transmutes, Flasks & Potions
    { name = "Transmute: Arcanite",       prof = "ALCHEMY",    slot = "Cooldown",   spellID = 17187,   meaning = "47h Alchemy cooldown: Arcane Crystal + Thorium Bar -> Arcanite Bar", aliases = { "arcanite xmute", "arc xmute", "xmute arcanite", "transmute arcanite", "transmute: arcanite", "arcanite cd", "arcanite transmute" } },
    { name = "Transmute: Legionite",      prof = "ALCHEMY",    slot = "Cooldown",   spellID = 1317279, meaning = "WoW: Forever 47h Alchemy cooldown -> Legionite", aliases = { "legionite xmute", "xmute legionite", "transmute legionite", "transmute: legionite", "legionite cd" } },
    { name = "Transmute: Undeath to Water", prof = "ALCHEMY",  slot = "Cooldown",   spellID = 17563,   meaning = "23h Alchemy cooldown: Essence of Undeath -> Essence of Water", aliases = { "undeath to water", "u2w", "xmute undeath", "transmute undeath to water" } },
    { name = "Transmute: Earth to Water", prof = "ALCHEMY",    slot = "Cooldown",   spellID = 17561,   meaning = "23h Alchemy cooldown: Essence of Earth -> Essence of Water", aliases = { "earth to water", "e2w", "transmute earth to water" } },
    { name = "Transmute: Air to Fire",    prof = "ALCHEMY",    slot = "Cooldown",   spellID = 17559,   meaning = "23h Alchemy cooldown: Essence of Air -> Essence of Fire", aliases = { "air to fire", "a2f", "transmute air to fire" } },
    { name = "Transmute: Water to Air",   prof = "ALCHEMY",    slot = "Cooldown",   spellID = 17562,   meaning = "23h Alchemy cooldown: Essence of Water -> Essence of Air", aliases = { "water to air", "w2a", "transmute water to air" } },
    { name = "Transmute: Elemental Fire", prof = "ALCHEMY",    slot = "Cooldown",   spellID = 25146,   meaning = "10m Alchemy cooldown: Heart of Fire -> 3x Elemental Fire", aliases = { "elemental fire xmute", "transmute elemental fire" } },
    { name = "Flask of Supreme Power",    prof = "ALCHEMY",    slot = "Consumable", spellID = nil,     meaning = "Alchemy Flask (+150 Spell Damage for 2h)", aliases = { "flask of supreme power", "supreme power", "sp flask" } },
    { name = "Flask of the Titans",       prof = "ALCHEMY",    slot = "Consumable", spellID = nil,     meaning = "Alchemy Flask (+1200 Max Health for 2h)", aliases = { "flask of the titans", "titans flask", "titan flask" } },
    { name = "Flask of Distilled Wisdom", prof = "ALCHEMY",    slot = "Consumable", spellID = nil,     meaning = "Alchemy Flask (+2000 Max Mana for 2h)", aliases = { "flask of distilled wisdom", "distilled wisdom", "wisdom flask" } },
    { name = "Greater Fire Protection Potion", prof = "ALCHEMY", slot = "Potion",   spellID = nil,     meaning = "Fire Absorb raid potion (GFPP)", aliases = { "gfpp", "greater fire protection potion", "greater fire prot" } },
    { name = "Greater Nature Protection Potion", prof = "ALCHEMY", slot = "Potion", spellID = nil,     meaning = "Nature Absorb raid potion (GNPP)", aliases = { "gnpp", "greater nature protection potion" } },
    { name = "Greater Shadow Protection Potion", prof = "ALCHEMY", slot = "Potion", spellID = nil,     meaning = "Shadow Absorb raid potion (GSPP)", aliases = { "gspp", "greater shadow protection potion" } },
    { name = "Elixir of the Mongoose",    prof = "ALCHEMY",    slot = "Elixir",     spellID = nil,     meaning = "+25 Agility & +2% Melee Crit Elixir", aliases = { "mongoose", "elixir of the mongoose" } },
    { name = "Flask of Natural Accuracy", prof = "ALCHEMY",    slot = "Consumable", spellID = 1293559, itemID = 274273, meaning = "WoW: Forever Raid Flask of Natural Accuracy", aliases = { "flask of natural accuracy", "natural accuracy" } },
    { name = "Flask of Natural Aggression", prof = "ALCHEMY",  slot = "Consumable", spellID = 1293560, itemID = 274274, meaning = "WoW: Forever Raid Flask of Natural Aggression", aliases = { "flask of natural aggression", "natural aggression" } },
    { name = "Flask of Natural Precision", prof = "ALCHEMY",   slot = "Consumable", spellID = 1293561, itemID = 274275, meaning = "WoW: Forever Raid Flask of Natural Precision", aliases = { "flask of natural precision", "natural precision" } },
    { name = "Flask of Natural Swiftness", prof = "ALCHEMY",   slot = "Consumable", spellID = 1293562, itemID = 274276, meaning = "WoW: Forever Raid Flask of Natural Swiftness", aliases = { "flask of natural swiftness", "natural swiftness" } },
    { name = "Major Spellblasting Potion", prof = "ALCHEMY",   slot = "Potion",     spellID = 1251734, itemID = 250937, meaning = "WoW: Forever Major Spellblasting Potion", aliases = { "major spellblasting potion", "spellblasting potion" } },
    -- Blacksmithing
    { name = "Lionheart Helm",            prof = "BLACKSMITHING", slot = "Head",    spellID = nil,     meaning = "Epic Plate DPS Helm (+2% Hit, +2% Crit, +18 Str)", aliases = { "lionheart", "lionheart helm" } },
    { name = "Titanic Leggings",          prof = "BLACKSMITHING", slot = "Legs",    spellID = nil,     meaning = "Epic Plate DPS Legs (+2% Hit, +1% Crit, +30 Str)", aliases = { "titanic", "titanic leggings" } },
    { name = "Stronghold Gauntlets",      prof = "BLACKSMITHING", slot = "Hands",   spellID = nil,     meaning = "Epic Plate PvP/Tank Gloves (Disarm immune, +1% Parry)", aliases = { "stronghold", "stronghold gauntlets" } },
    { name = "Nightfall",                 prof = "BLACKSMITHING", slot = "2H Axe",  spellID = nil,     meaning = "2H Axe with +15% Spell Vulnerability raid proc", aliases = { "nightfall", "nightfall axe" } },
    { name = "Annihilator",               prof = "BLACKSMITHING", slot = "1H Axe",  spellID = nil,     meaning = "1H Axe with stacking Armor Reduction proc", aliases = { "annihilator" } },
    { name = "Arcanite Reaper",           prof = "BLACKSMITHING", slot = "2H Axe",  spellID = nil,     meaning = "Classic 2H Warrior/Shaman/Paladin Axe", aliases = { "arcanite reaper" } },
    { name = "Thorium Shield Spike",      prof = "BLACKSMITHING", slot = "Shield",  spellID = nil,     meaning = "Blacksmithing Shield Spike (20-30 block damage)", aliases = { "thorium shield spike", "shield spike" } },
    { name = "Mithril Spurs",             prof = "BLACKSMITHING", slot = "Boots",   spellID = nil,     meaning = "Blacksmithing Boot Attachment (+Mount Speed)", aliases = { "mithril spurs", "spurs" } },
    { name = "Iron Counterweight",        prof = "BLACKSMITHING", slot = "2H Wep",  spellID = nil,     meaning = "Blacksmithing 2H Weapon Attachment (+3% Attack Speed)", aliases = { "iron counterweight", "counterweight" } },
    { name = "Elemental Sharpening Stone", prof = "BLACKSMITHING", slot = "Weapon", spellID = 22757,   meaning = "+2% Critical Strike temporary weapon stone", aliases = { "elemental sharpening stone", "ele sharpening", "ess" } },
    { name = "Stalwart Helm",             prof = "BLACKSMITHING", slot = "Head",    spellID = 1252348, itemID = 250599, meaning = "WoW: Forever Blacksmithing Stalwart Helm", aliases = { "stalwart helm" } },
    { name = "Martyr's Legplates",        prof = "BLACKSMITHING", slot = "Legs",    spellID = 1252349, itemID = 250600, meaning = "WoW: Forever Blacksmithing Martyr's Legplates", aliases = { "martyr's legplates", "martyrs legplates" } },
    { name = "Legionite Glaive",          prof = "BLACKSMITHING", slot = "Weapon",  spellID = 1252368, meaning = "WoW: Forever Blacksmithing Legionite Glaive", aliases = { "legionite glaive" } },
    -- Leatherworking
    { name = "Hide of the Wild",          prof = "LEATHERWORKING", slot = "Cloak",  spellID = nil,     meaning = "Epic Healer Cloak (+42 Healing)", aliases = { "hide of the wild", "hotw" } },
    { name = "Devilsaur Set",             prof = "LEATHERWORKING", slot = "Leather", spellID = nil,    meaning = "Devilsaur Gauntlets & Leggings (+2% Hit set)", aliases = { "devilsaur", "devilsaur set", "devilsaur gauntlets", "devilsaur leggings" } },
    { name = "Corehound Belt",            prof = "LEATHERWORKING", slot = "Waist",  spellID = nil,     meaning = "Epic Leather Healer/Caster Belt", aliases = { "corehound belt", "corehound" } },
    { name = "Core Armor Kit",            prof = "LEATHERWORKING", slot = "Armor",  spellID = nil,     meaning = "+3 Defense armor kit", aliases = { "core armor kit", "rugged armor kit" } },
    { name = "Onyxia Scale Cloak",        prof = "LEATHERWORKING", slot = "Cloak",  spellID = nil,     meaning = "Required Nefarian/BWL Shadow Flame Cloak", aliases = { "onyxia scale cloak", "ony cloak" } },
    { name = "Salt Shaker (Deeprock)",    prof = "LEATHERWORKING", slot = "Cooldown", itemID = 15846,  meaning = "71h Leatherworking CD -> Refined Deeprock Salt", aliases = { "salt cd", "shaker cd", "deeprock cd" } },
    { name = "Crafted Tier 1 (Artisan's Tier)", prof = "BLACKSMITHING", slot = "Armor Set", spellID = nil, meaning = "WoW: Forever Crafted T1 Artisan's Tier sets (Glory, Justice, Wildstalker, Grimstitch, Grovekeeper, Spiritcaller, Manaflare, Demonheart, Conviction)", aliases = { "crafted t1", "artisan's tier", "artisans tier" } },
    -- Tailoring
    { name = "Mooncloth CD",              prof = "TAILORING",  slot = "Cooldown",   spellID = 18560,   meaning = "95h Tailoring cooldown: 2x Felcloth -> Mooncloth", aliases = { "mooncloth cd", "mooncloth xmute" } },
    { name = "Bottomless Bag",            prof = "TAILORING",  slot = "Bag",        spellID = nil,     meaning = "18-slot Epic Tailoring Bag", aliases = { "bottomless bag", "18 slot bag" } },
    { name = "Bottomless Reagent Bag",    prof = "TAILORING",  slot = "Reagent Bag", itemID = 254139,  meaning = "WoW: Forever Tailoring Bottomless Reagent Bag", aliases = { "bottomless reagent bag", "reagent bag", "reagent bags" } },
    { name = "Runecloth Reagent Bag",     prof = "TAILORING",  slot = "Reagent Bag", itemID = 254080,  meaning = "WoW: Forever Tailoring Runecloth Reagent Bag", aliases = { "runecloth reagent bag" } },
    { name = "Felblood Soul Bag",         prof = "TAILORING",  slot = "Soul Bag",   itemID = 279271,   meaning = "WoW: Forever Tailoring Felblood Soul Bag", aliases = { "felblood soul bag" } },
    { name = "Mooncloth Bag",             prof = "TAILORING",  slot = "Bag",        spellID = nil,     meaning = "16-slot Mooncloth Tailoring Bag", aliases = { "mooncloth bag", "16 slot bag", "mooncloth bags" } },
    { name = "Runecloth Bag",             prof = "TAILORING",  slot = "Bag",        spellID = nil,     meaning = "14-slot Runecloth Tailoring Bag", aliases = { "runecloth bag", "14 slot bag", "runecloth bags" } },
    { name = "Robe of the Archmage",      prof = "TAILORING",  slot = "Chest",      spellID = nil,     meaning = "Epic Mage Tailoring Robe", aliases = { "robe of the archmage", "robes of the archmage", "archmage robe" } },
    { name = "Truefaith Vestments",       prof = "TAILORING",  slot = "Chest",      spellID = nil,     meaning = "Epic Priest Healer Robe", aliases = { "truefaith", "truefaith vestments" } },
    { name = "Bloodvine Set",             prof = "TAILORING",  slot = "Cloth",      spellID = nil,     meaning = "Bloodvine Vest, Leggings & Boots (+Spell Hit/Crit)", aliases = { "bloodvine", "bloodvine set", "bloodvine vest", "bloodvine leggings", "bloodvine boots" } },
    { name = "Flarecore Gear",            prof = "TAILORING",  slot = "Cloth",      spellID = nil,     meaning = "Fire Resist / Caster Tailoring Pieces", aliases = { "flarecore", "flarecore gloves", "flarecore mantle" } },
    -- Engineering
    { name = "Biznicks 247x128 Accurascope", prof = "ENGINEERING", slot = "Ranged", spellID = nil,     meaning = "+3% Ranged Hit Epic Scope", aliases = { "biznicks", "accurascope", "3% hit scope", "+3% hit scope", "biznicks scope" } },
    { name = "Sniper Scope",              prof = "ENGINEERING", slot = "Ranged",    spellID = nil,     meaning = "+7 Ranged Damage Scope", aliases = { "sniper scope", "+7 scope", "7 dmg scope" } },
    { name = "Field Repair Bot 74A",      prof = "ENGINEERING", slot = "Gadget",    spellID = nil,     meaning = "Deployable Raid Repair Bot", aliases = { "repair bot", "field repair bot", "field repair bot 74a" } },
    { name = "Force Reactive Disk",       prof = "ENGINEERING", slot = "Shield",    spellID = nil,     meaning = "Epic AoE Lightning Engineering Tank Shield", aliases = { "force reactive disk", "frd" } },
    { name = "Goblin Jumper Cables XL",   prof = "ENGINEERING", slot = "Trinket",   spellID = nil,     meaning = "Out-of-combat Engineering Resurrection Trinket", aliases = { "jumper cables xl", "goblin jumper cables xl", "goblin jumper cables" } },
    { name = "Goblin Sapper Charge",      prof = "ENGINEERING", slot = "Explosive", spellID = nil,     meaning = "Instant AoE Fire Explosive", aliases = { "goblin sapper", "goblin sapper charge", "sapper charge", "sappers" } },
    { name = "Thorium Shells / Arrows",   prof = "ENGINEERING", slot = "Ammo",      spellID = nil,     meaning = "High-DPS Engineering Ammunition", aliases = { "thorium shells", "thorium arrows" } },
    -- Portals & Lockpicking
    { name = "All Capital Portals",       prof = "PORTALS",    slot = "Travel",     spellID = nil,     meaning = "Mage portals to all faction capitals", aliases = { "all portals", "any portal" } },
    { name = "Portal: Orgrimmar",         prof = "PORTALS",    slot = "Travel",     spellID = 11417,   meaning = "Mage Portal to Orgrimmar", aliases = { "port org", "portal org", "portal: orgrimmar", "org port", "org portal" } },
    { name = "Portal: Undercity",         prof = "PORTALS",    slot = "Travel",     spellID = 11418,   meaning = "Mage Portal to Undercity", aliases = { "port uc", "portal uc", "portal: undercity", "uc port", "uc portal" } },
    { name = "Portal: Thunder Bluff",     prof = "PORTALS",    slot = "Travel",     spellID = 11420,   meaning = "Mage Portal to Thunder Bluff", aliases = { "port tb", "portal tb", "portal: thunder bluff", "tb port", "tb portal" } },
    { name = "Portal: Stormwind",         prof = "PORTALS",    slot = "Travel",     spellID = 10059,   meaning = "Mage Portal to Stormwind", aliases = { "port sw", "portal sw", "portal: stormwind", "sw port", "sw portal" } },
    { name = "Portal: Ironforge",         prof = "PORTALS",    slot = "Travel",     spellID = 11416,   meaning = "Mage Portal to Ironforge", aliases = { "port if", "portal if", "portal: ironforge", "if port", "if portal" } },
    { name = "Portal: Darnassus",         prof = "PORTALS",    slot = "Travel",     spellID = 11419,   meaning = "Mage Portal to Darnassus", aliases = { "port darn", "portal darn", "portal: darnassus", "darn port" } },
    { name = "Scroll of Liminal Passage", prof = "PORTALS",    slot = "Travel",     itemID = 213548,   meaning = "WoW: Forever Inn Summon Scroll (item 213548)", aliases = { "scroll of liminal passage", "liminal scroll", "inn summon" } },
    { name = "Grand Lobster Banquet",     prof = "COOKING",    slot = "Raid Feast", spellID = 1225763, itemID = 238642, meaning = "WoW: Forever 40-player Raid Feast (+20 AP/+23 SP/+44 Heal/+10 Sta)", aliases = { "grand lobster banquet", "lobster banquet" } },
    { name = "Specklefin Feast",          prof = "COOKING",    slot = "Raid Feast", spellID = 1225762, itemID = 238641, meaning = "WoW: Forever 40-player Raid Feast (+20 AP/+23 SP/+44 Heal/+10 Sta)", aliases = { "specklefin feast" } },
    { name = "Lockpicking (300)",         prof = "LOCKPICKING", slot = "Service",   spellID = 1804,    meaning = "Max-skill Rogue Lockbox & Dungeon Door unlocking", aliases = { "300 lockpicking", "max lockpicking", "all lockboxes", "open lockboxes" } },
}

-- 3. MATERIALS_AND_ITEMS (Abbreviations & Typos -> Canonical Item Name + Category + Verified ItemID + Related Profession)
LEXICON.MATERIALS_AND_ITEMS = {
    -- Enchanting Materials
    { name = "Nexus Crystal",             category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 20725, meaning = "Epic Disenchanting Crystal for AQ/Endgame enchants", aliases = { "nexus crystal", "nexus crystals", "nexus cryustal", "nexus cryustals", "nexus", "nexus crys", "nexus xtal" } },
    { name = "Large Brilliant Shard",     category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 14344, meaning = "Lv 51-60 Rare Disenchanting Shard (Crusader, +4 Stats, Oils)", aliases = { "large brilliant shard", "large brilliant shards", "large brilliant", "lbs" } },
    { name = "Small Brilliant Shard",     category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 14343, meaning = "Lv 46-50 Rare Disenchanting Shard", aliases = { "small brilliant shard", "small brilliant shards", "small brilliant", "sbs" } },
    { name = "Large Radiant Shard",       category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 11178, meaning = "Lv 41-45 Rare Disenchanting Shard (Fiery, Riding, +7 Stats)", aliases = { "large radiant shard", "large radiant shards", "large radiant", "lrs" } },
    { name = "Small Radiant Shard",       category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 11177, meaning = "Lv 36-40 Rare Disenchanting Shard (Minor Speed)", aliases = { "small radiant shard", "small radiant", "srs" } },
    { name = "Greater Eternal Essence",   category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 16203, meaning = "High-level Enchanting Essence", aliases = { "greater eternal essence", "greater eternal essences", "greater eternal", "gee", "geq" } },
    { name = "Lesser Eternal Essence",    category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 16202, meaning = "3x Lesser <-> 1x Greater Eternal Essence", aliases = { "lesser eternal essence", "lesser eternal", "lee" } },
    { name = "Illusion Dust",             category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 16204, meaning = "Lv 51-60 Uncommon Disenchanting Dust", aliases = { "illusion dust", "illusion" } },
    { name = "Dream Dust",                category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 11176, meaning = "Lv 41-50 Uncommon Disenchanting Dust", aliases = { "dream dust" } },
    { name = "Righteous Orb",             category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 12811, meaning = "Stratholme Live Scarlet drop (2x required for Crusader)", aliases = { "righteous orb", "righteous orbs", "rorb", "orb", "orbs" } },
    { name = "Golden Pearl",              category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 13926, meaning = "Rare Clam Pearl (+30 SP & +55 Healing Weapon reagent)", aliases = { "golden pearl", "golden pearls" } },
    { name = "Black Pearl",               category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 7971,  meaning = "Clam Pearl enchanting reagent", aliases = { "black pearl", "black pearls" } },
    -- Blood & BoP Enchanter-Supplied Reagents (Verified Forever 1.60.1: Blood of Heroes 12938 for Spellblasting / 1% Crit Shield / Grand Enchants)
    { name = "Blood",                     category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 12938, bop = true, meaning = "BoP Blood of Heroes (12938) supplied by Enchanter for 2H Spellblasting, 1% Crit Shield & Grand enchants", aliases = { "blood", "the blood", "bloods" } },
    { name = "Blood of Heroes",           category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 12938, bop = true, meaning = "Plaguelands BoP Blood of Heroes (Spellblasting, 1% Crit Shield, Libram turn-ins)", aliases = { "blood of heroes", "boh" } },
    { name = "Blood of the Mountain",     category = "MATERIALS", relatedProf = "BLACKSMITHING",  itemID = 11382, meaning = "Molten Core / Dark Iron rare gem", aliases = { "blood of the mountain", "botm" } },
    { name = "Death Lotus",               category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 248822, meaning = "WoW: Forever Mount Hyjal rare lotus (Lotus Claw & Natural Flasks)", aliases = { "death lotus" } },
    { name = "Demonsage",                 category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 248821, meaning = "WoW: Forever Mount Hyjal herb", aliases = { "demonsage" } },
    { name = "Marefoil",                  category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 248823, meaning = "WoW: Forever high-level herb", aliases = { "marefoil" } },
    { name = "Malleable Essence of Nature", category = "MATERIALS", relatedProf = "ALCHEMY",      itemID = 274030, meaning = "WoW: Forever Natural Flask crafting reagent", aliases = { "malleable essence of nature", "malleable essence" } },
    { name = "Deadwood Tribal Beads",     category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 263439, meaning = "WoW: Forever Mount Hyjal Barkskin Burrow currency & rep turn-in", aliases = { "deadwood tribal beads", "tribal beads" } },
    { name = "Frayed Abomination Stitching", category = "MATERIALS", relatedProf = "ENCHANTING",  itemID = 12735, bop = true, meaning = "BoP Stratholme reagent supplied by Enchanter for Gloves - Holy Power", aliases = { "frayed abomination stitching", "stitching" } },
    { name = "Stratholme Holy Water",     category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 13180, bop = true, meaning = "BoP Stratholme Holy Water (2x required for Gloves - Holy Power)", aliases = { "stratholme holy water", "holy water" } },
    -- Bars, Crystals & Mining
    { name = "Arcanite Bar",              category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 12360, meaning = "Transmuted Arcanite Bar (Lionheart, Reaper, Thunderfury)", aliases = { "arcanite bar", "arcanite bars", "arc bar", "arc bars", "arcanite" } },
    { name = "Arcane Crystal",            category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 12363, meaning = "Rich Thorium Vein crystal for Transmute: Arcanite", aliases = { "arcane crystal", "arcane crystals", "arcanite crystal", "arc crystal" } },
    { name = "Legionite",                 category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 251290, meaning = "WoW: Forever transmuted Legionite material", aliases = { "legionite", "legionite bar" } },
    { name = "Thorium Bar",               category = "MATERIALS", relatedProf = "BLACKSMITHING",  itemID = 12359, meaning = "Smelted Thorium Bar", aliases = { "thorium bar", "thorium bars" } },
    { name = "Dark Iron Bar",             category = "MATERIALS", relatedProf = "BLACKSMITHING",  itemID = 11371, meaning = "Blackrock Depths Black Forge Dark Iron Bar", aliases = { "dark iron bar", "dark iron bars", "dark iron ore" } },
    -- Herbs
    { name = "Black Lotus",               category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 13468, meaning = "Rare high-zone herb for all Lv 60 Flasks", aliases = { "black lotus", "blotus" } },
    { name = "Plaguebloom",               category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 13466, meaning = "High-level herb (Mongoose, Supreme Power)", aliases = { "plaguebloom" } },
    { name = "Mountain Silversage",       category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 13465, meaning = "High-level herb (Mongoose, Supreme Power)", aliases = { "mountain silversage", "silversage" } },
    { name = "Dreamfoil",                 category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 13463, meaning = "High-level herb (Flasks, GFPP, Major Mana)", aliases = { "dreamfoil" } },
    { name = "Gromsblood",                category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 8846,  meaning = "Demon-zone herb (Titans, Giants, Mighty Rage)", aliases = { "gromsblood" } },
    { name = "Icecap",                    category = "MATERIALS", relatedProf = "ALCHEMY",        itemID = 13467, meaning = "Winterspring herb (Major Mana, Distilled Wisdom)", aliases = { "icecap" } },
    -- Leather, Cloth & Raid Reagents
    { name = "Cured Rugged Hide",         category = "MATERIALS", relatedProf = "LEATHERWORKING", itemID = 15407, meaning = "Refined Deeprock Salt + Rugged Hide cooldown material", aliases = { "cured rugged hide", "cured rugged hides", "crh" } },
    { name = "Refined Deeprock Salt",     category = "MATERIALS", relatedProf = "LEATHERWORKING", itemID = 15409, meaning = "Salt Shaker 71h output", aliases = { "refined deeprock salt", "deeprock salt" } },
    { name = "Devilsaur Leather",         category = "MATERIALS", relatedProf = "LEATHERWORKING", itemID = 15417, meaning = "Un'Goro Devilsaur skinning leather", aliases = { "devilsaur leather" } },
    { name = "Mooncloth",                 category = "MATERIALS", relatedProf = "TAILORING",      itemID = 14342, meaning = "Tailoring 95h Mooncloth cooldown cloth", aliases = { "mooncloth" } },
    { name = "Felcloth",                  category = "MATERIALS", relatedProf = "TAILORING",      itemID = 14256, meaning = "Satyr/Demon cloth (2x -> Mooncloth)", aliases = { "felcloth" } },
    { name = "Runecloth",                 category = "MATERIALS", relatedProf = "TAILORING",      itemID = 14047, meaning = "Lv 50-60 humanoid cloth", aliases = { "runecloth" } },
    { name = "Larval Acid",               category = "MATERIALS", relatedProf = "LEATHERWORKING", itemID = 18512, meaning = "EPL Carrion Grub drop (Hide of the Wild)", aliases = { "larval acid" } },
    { name = "Pristine Black Diamond",    category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 18335, meaning = "Rare dungeon gem for Shen'dralar Arcanums & Paladin mount", aliases = { "pristine black diamond", "pbd" } },
    { name = "Dark Rune",                 category = "MATERIALS", relatedProf = "TAILORING",      itemID = 20520, meaning = "Scholomance mana/crafting rune", aliases = { "dark rune", "dark runes" } },
    { name = "Skin of Shadow",            category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 12753, meaning = "Scholomance BoP Arcanum reagent", aliases = { "skin of shadow" } },
    { name = "Fiery Core",                category = "MATERIALS", relatedProf = "BLACKSMITHING",  itemID = 17010, meaning = "Molten Core crafting reagent", aliases = { "fiery core" } },
    { name = "Lava Core",                 category = "MATERIALS", relatedProf = "BLACKSMITHING",  itemID = 17011, meaning = "Molten Core crafting reagent", aliases = { "lava core" } },
    -- Librams & Arcanums
    { name = "Arcanum of Focus",          category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 18330, meaning = "+8 Spell Power Head/Leg Enchant", aliases = { "arcanum of focus", "focus arcanum" } },
    { name = "Arcanum of Protection",     category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 18331, meaning = "+1% Dodge Head/Leg Enchant", aliases = { "arcanum of protection", "protection arcanum" } },
    { name = "Arcanum of Rapidity",       category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 18329, meaning = "+1% Haste Head/Leg Enchant", aliases = { "arcanum of rapidity", "rapidity arcanum" } },
    { name = "Libram of Focus",           category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 18333, meaning = "Dire Maul Libram -> Arcanum of Focus", aliases = { "libram of focus" } },
    { name = "Libram of Protection",      category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 18334, meaning = "Dire Maul Libram -> Arcanum of Protection", aliases = { "libram of protection" } },
    { name = "Libram of Rapidity",        category = "MATERIALS", relatedProf = "ENCHANTING",     itemID = 18332, meaning = "Dire Maul Libram -> Arcanum of Rapidity", aliases = { "libram of rapidity" } },
}

-- 4. STATS & SLOTS GRAMMAR MATRIX (<±N><stat><slot> + zero-space & stray-slash normalization)
LEXICON.STATS_AND_SLOTS = {
    STATS = {
        { key = "str",   name = "Strength",     short = "Strength",    aliases = { "strength", "strgth", "strngth", "strng", "strg", "str" } },
        { key = "agi",   name = "Agility",      short = "Agility",     aliases = { "agility", "agil", "agi" } },
        { key = "sta",   name = "Stamina",      short = "Stamina",     aliases = { "stamina", "stam", "sta" } },
        { key = "int",   name = "Intellect",    short = "Intellect",   aliases = { "intellect", "intell", "intel", "int" } },
        { key = "spi",   name = "Spirit",       short = "Spirit",      aliases = { "spirit", "spir", "spr", "spi" } },
        { key = "sp",    name = "Spell Power",  short = "Spell Power", aliases = { "spellpower", "spell power", "spdmg", "spell dmg", "sp" } },
        { key = "heal",  name = "Healing",      short = "Healing",     aliases = { "healing power", "healing", "heals", "heal" } },
        { key = "stats", name = "All Stats",    short = "All Stats",   aliases = { "all stats", "allstats", "stats", "stat" } },
        { key = "hp",    name = "Health",       short = "Health",      aliases = { "health", "hp" } },
        { key = "mana",  name = "Mana",         short = "Mana",        aliases = { "mana", "mp" } },
        { key = "mp5",   name = "MP5",          short = "MP5",         aliases = { "mana regen", "mp5" } },
        { key = "def",   name = "Defense",      short = "Defense",     aliases = { "deflection", "defense", "def" } },
        { key = "armor", name = "Armor",        short = "Armor",       aliases = { "armor", "armour" } },
        { key = "ap",    name = "Attack Power", short = "Attack Power", aliases = { "attack power", "ap" } },
        { key = "dmg",   name = "Weapon Damage", short = "Damage",     aliases = { "wep dmg", "weapon dmg", "damage", "dmg" } },
        { key = "speed", name = "Speed",        short = "Speed",       aliases = { "move speed", "movespeed", "speed", "spd" } },
        { key = "dodge", name = "Dodge",        short = "Dodge",       aliases = { "dodge" } },
        { key = "crit",  name = "Crit",         short = "Crit",        aliases = { "critical", "crit" } },
        { key = "hit",   name = "Hit",          short = "Hit",         aliases = { "hit" } },
        { key = "haste", name = "Haste",        short = "Haste",       aliases = { "haste" } },
        { key = "fr",    name = "Fire Resist",  short = "Fire Resist", aliases = { "fire resist", "fire res", "fireres", "fr" } },
        { key = "nr",    name = "Nature Resist", short = "Nature Resist", aliases = { "nature resist", "nature res", "natureres", "nr" } },
        { key = "sr",    name = "Shadow Resist", short = "Shadow Resist", aliases = { "shadow resist", "shadow res", "shadowres", "sr" } },
        { key = "frst",  name = "Frost Resist", short = "Frost Resist", aliases = { "frost resist", "frost res", "frostres" } },
        { key = "res",   name = "All Resist",   short = "All Resist",  aliases = { "all resist", "all res", "resist", "res" } },
        { key = "skin",  name = "Skinning",     short = "Skinning",    aliases = { "skinning", "skin" } },
        { key = "herb",  name = "Herbalism",    short = "Herbalism",   aliases = { "herbalism", "herb" } },
        { key = "mine",  name = "Mining",       short = "Mining",      aliases = { "mining", "mine" } },
        { key = "fish",  name = "Fishing",      short = "Fishing",     aliases = { "fishing", "fish" } },
    },
    SLOTS = {
        { key = "2H",      name = "2H",       full = "2H Weapon", aliases = { "2h weapon", "2h weap", "2h wep", "two hand", "two-hand", "2hand", "2h", "staff" } },
        { key = "WEAPON",  name = "Weapon",   full = "Weapon",    aliases = { "1h weapon", "1h wep", "mainhand", "main hand", "weapon", "weapons", "weap", "wep", "1h" } },
        { key = "OFFHAND", name = "Off-Hand", full = "Off-Hand",  aliases = { "off-hand", "off hand", "offhand", "oh" } },
        { key = "SHIELD",  name = "Shield",   full = "Shield",    aliases = { "shields", "shield", "shld" } },
        { key = "BRACER",  name = "Bracers",  full = "Bracers",   aliases = { "bracers", "bracer", "wrists", "wrist", "brcr" } },
        { key = "GLOVES",  name = "Gloves",   full = "Gloves",    aliases = { "gauntlets", "gloves", "glove", "hands", "hand" } },
        { key = "BOOTS",   name = "Boots",    full = "Boots",     aliases = { "greaves", "boots", "boot", "feet", "foot" } },
        { key = "CHEST",   name = "Chest",    full = "Chest",     aliases = { "breastplate", "tunic", "chest", "robe", "chst" } },
        { key = "CLOAK",   name = "Cloak",    full = "Cloak",     aliases = { "cloaks", "cloak", "back", "cape" } },
        { key = "NECK",    name = "Necklace", full = "Necklace",  aliases = { "necklaces", "necklace", "neck" } },
        { key = "HEAD",    name = "Head",     full = "Head",      aliases = { "helmet", "helm", "head" } },
        { key = "LEGS",    name = "Legs",     full = "Legs",      aliases = { "leggings", "pants", "legs", "leg" } },
        { key = "SHOULDER", name = "Shoulders", full = "Shoulders", aliases = { "shoulders", "shoulder" } },
        { key = "RING",    name = "Ring",     full = "Ring",      aliases = { "rings", "ring", "finger" } },
    },
}

-- 5. TRADE_TERMS_AND_PRICING (Intent + Buyer-Perspective Flip Semantics + Noise Filters)
LEXICON.TRADE_TERMS_AND_PRICING = {
    SELLER_CUES = {
        { term = "wts",              meaning = "Want To Sell (Seller offering items or crafts)" },
        { term = "lfw",              meaning = "Looking For Work (Crafter advertising services)" },
        { term = "offering",         meaning = "Crafter listing available enchants/crafts" },
        { term = "selling",          meaning = "Seller advertising goods or services" },
        { term = "your mats",        meaning = "Crafter crafts using buyer-supplied materials" },
        { term = "ur mats",          meaning = "Crafter crafts using buyer-supplied materials" },
        { term = "my mats",          meaning = "Crafter supplies materials -> displayed as '(their mats)'" },
        { term = "tips appreciated", meaning = "No flat fee required; tips welcome" },
        { term = "tips welcome",     meaning = "No flat fee required; tips welcome" },
        { term = "cd ready",         meaning = "Profession cooldown ready to craft now" },
    },
    BUYER_CUES = {
        { term = "wtb",              meaning = "Want To Buy (Buyer seeking items or craft service)" },
        { term = "buying",           meaning = "Buyer seeking items at stated price" },
        { term = "lf enchanter",     meaning = "Buyer looking for an Enchanter" },
        { term = "lf alchemist",     meaning = "Buyer looking for an Alchemist / Transmute" },
        { term = "lf blacksmith",    meaning = "Buyer looking for a Blacksmith" },
        { term = "lf tailor",        meaning = "Buyer looking for a Tailor" },
        { term = "lf lw",            meaning = "Buyer looking for a Leatherworker" },
        { term = "lf eng",           meaning = "Buyer looking for an Engineer" },
        { term = "lf port",          meaning = "Buyer looking for a Mage Portal" },
        { term = "lf lockpick",      meaning = "Buyer looking for a Rogue Lockpicker" },
    },
    PERSPECTIVE_FLIPS = {
        { raw = "my mats / mats incl", flipped = "their mats",              meaning = "Seller provides the reagents" },
        { raw = "ur mats / your mats", flipped = "your mats",               meaning = "You (buyer) bring the reagents" },
        { raw = "your mats + tips",    flipped = "your mats + tips",        meaning = "You bring reagents + optional tip" },
        { raw = "i have <item> <Xg>",  flipped = "Has <Item> needed — <Xg>", meaning = "Seller has optional rare reagent in stock for <Xg>" },
        { raw = "x3 / 3x + ea / each", flipped = "3x <Item> — <Unit> each (<Total> total)", meaning = "Normalized quantity + automatic unit/total gold math" },
    },
    NOISE_REJECT_CUES = {
        "lf1m", "lf2m", "lf3m", "lf4m", "lfm", "need tank", "need healer", "need dps",
        "guild recruiting", "is recruiting", "casual guild", "raiding guild", "dkp", "loot council",
        "boost", "wtb boost", "wts boost", "gdkp",
    },
    TRAILING_FILLER = {
        "always appreciated", "greatly appreciated", "much appreciated",
        "and many more", "and much more", "and more", "plus more", "& more",
        "whisper me", "wisp me", "msg me", "pm me", "dm me", "hit me up",
        "pst", "pls", "plz", "please", "ty", "thx", "thanks",
    },
}

-- 6. LOCATIONS (City/Zone Slang -> Canonical WoW: Forever 1.60.1 Zone Name)
LEXICON.LOCATIONS = {
    { canonical = "Orgrimmar",         aliases = { "orgrimmar", "org bank", "org ah", "org mailbox", "org", "vos", "valley of strength", "valley of spirits", "valley of wisdom", "valley of honor", "cleft of shadow" } },
    { canonical = "Thunder Bluff",     aliases = { "thunder bluff", "thunderbluff", "tb bank", "tb ah", "tb" } },
    { canonical = "Undercity",         aliases = { "undercity", "uc bank", "uc ah", "uc" } },
    { canonical = "Stormwind",         aliases = { "stormwind city", "stormwind", "sw bank", "sw ah", "sw trade", "sw" } },
    { canonical = "Ironforge",         aliases = { "ironforge", "if bridge", "if bank", "if ah", "if" } },
    { canonical = "Darnassus",         aliases = { "darnassus", "darn bank", "darn ah", "darn" } },
    { canonical = "Kargath",           aliases = { "kargath", "karg" } },
    { canonical = "Gadgetzan",         aliases = { "gadgetzan", "gadg", "gadget" } },
    { canonical = "Booty Bay",         aliases = { "booty bay", "bb bank", "bb ah", "bb" } },
    { canonical = "The Crossroads",    aliases = { "the crossroads", "crossroads", "xroads", "xr" } },
    { canonical = "Ratchet",           aliases = { "ratchet" } },
    { canonical = "Everlook",          aliases = { "everlook" } },
    { canonical = "Cenarion Hold",     aliases = { "cenarion hold", "silithus", "ch" } },
    { canonical = "Zephras Isle",      aliases = { "zephras isle", "zephras" } },
    { canonical = "Mount Hyjal",       aliases = { "mount hyjal", "malorne's retreat", "hyjal" } },
    { canonical = "Shen'dar Village",  aliases = { "shen'dar village", "shen'dar", "shendar" } },
    { canonical = "Valanaar",          aliases = { "valanaar" } },
    { canonical = "The Riverglades",   aliases = { "the riverglades", "riverglades" } },
    { canonical = "Farholde Keep",     aliases = { "farholde keep", "farholde" } },
    { canonical = "Rog'mar",           aliases = { "rog'mar", "rogmar" } },
    { canonical = "Light's Hope Chapel", aliases = { "light's hope chapel", "lights hope", "lhc" } },
    { canonical = "Thorium Point",     aliases = { "thorium point", "tp" } },
    { canonical = "Powderfuse Port",   aliases = { "powderfuse port", "powderfuse" } },
    { canonical = "Barkskin Burrow",   aliases = { "barkskin burrow", "barkskin" } },
    { canonical = "City of Dalaran",   aliases = { "city of dalaran", "dalaran", "dala" } },
    { canonical = "Barrow Deeps",      aliases = { "barrow deeps", "barrows" } },
    { canonical = "Hyjal Summit",      aliases = { "hyjal summit" } },
    { canonical = "Darkspear Islands", aliases = { "darkspear islands", "dsi" } },
}

-- ============================================================================
-- Fast Pre-Built Lexicon Lookup Tables & Fuzzy / Grammar Normalizers
-- ============================================================================

local PROF_ALIAS_MAP = {}
for i = 1, #LEXICON.PROFESSIONS do
    local p = LEXICON.PROFESSIONS[i]
    for j = 1, #p.aliases do
        PROF_ALIAS_MAP[str_lower(p.aliases[j])] = p
    end
end

local CRAFT_ALIAS_MAP = {}
local CRAFT_PHRASES_SORTED = {}
for i = 1, #LEXICON.ENCHANTS_AND_CRAFTS do
    local e = LEXICON.ENCHANTS_AND_CRAFTS[i]
    CRAFT_ALIAS_MAP[str_lower(e.name)] = e
    for j = 1, #e.aliases do
        local al = str_lower(e.aliases[j])
        CRAFT_ALIAS_MAP[al] = e
        if #al >= 5 and str_find(al, " ", 1, true) then
            tbl_insert(CRAFT_PHRASES_SORTED, { alias = al, entry = e })
        end
    end
end
tbl_sort(CRAFT_PHRASES_SORTED, function(a, b) return #a.alias > #b.alias end)

local ITEM_ALIAS_MAP = {}
for i = 1, #LEXICON.MATERIALS_AND_ITEMS do
    local m = LEXICON.MATERIALS_AND_ITEMS[i]
    ITEM_ALIAS_MAP[str_lower(m.name)] = m
    for j = 1, #m.aliases do
        ITEM_ALIAS_MAP[str_lower(m.aliases[j])] = m
    end
end

local STAT_ALIAS_LIST = {}
for i = 1, #LEXICON.STATS_AND_SLOTS.STATS do
    local st = LEXICON.STATS_AND_SLOTS.STATS[i]
    for j = 1, #st.aliases do
        tbl_insert(STAT_ALIAS_LIST, { alias = str_lower(st.aliases[j]), stat = st })
    end
end
tbl_sort(STAT_ALIAS_LIST, function(a, b) return #a.alias > #b.alias end)

local SLOT_ALIAS_LIST = {}
for i = 1, #LEXICON.STATS_AND_SLOTS.SLOTS do
    local sl = LEXICON.STATS_AND_SLOTS.SLOTS[i]
    for j = 1, #sl.aliases do
        tbl_insert(SLOT_ALIAS_LIST, { alias = str_lower(sl.aliases[j]), slot = sl })
    end
end
tbl_sort(SLOT_ALIAS_LIST, function(a, b) return #a.alias > #b.alias end)

local function TrimSpaces(s)
    if type(s) ~= "string" then return "" end
    s = str_gsub(s, "%s+", " ")
    s = str_gsub(s, "^%s+", "")
    s = str_gsub(s, "%s+$", "")
    return s
end

local function EscapePat(s)
    return str_gsub(tostring(s or ""), "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
end

-- Bounded Damerau-Levenshtein distance for fuzzy typo tolerance (e.g. "Cryustal" -> "Crystal", "Barens" -> "Barrens")
function Data:EditDistance(a, b, maxDist)
    if a == b then return 0 end
    local la, lb = #a, #b
    local cap = maxDist or 2
    if math_abs(la - lb) > cap then return cap + 1 end
    if la == 0 then return lb end
    if lb == 0 then return la end

    local prevPrev = {}
    local prev = {}
    local curr = {}
    for j = 0, lb do prev[j] = j end

    for i = 1, la do
        curr[0] = i
        local rowMin = curr[0]
        local ca = str_sub(a, i, i)
        for j = 1, lb do
            local cb = str_sub(b, j, j)
            local cost = (ca == cb) and 0 or 1
            local val = math_min(
                (prev[j] or 99) + 1,
                (curr[j - 1] or 99) + 1,
                (prev[j - 1] or 99) + cost
            )
            if i > 1 and j > 1 and ca == str_sub(b, j - 1, j - 1) and str_sub(a, i - 1, i - 1) == cb then
                local trans = (prevPrev[j - 2] or 99) + 1
                if trans < val then val = trans end
            end
            curr[j] = val
            if val < rowMin then rowMin = val end
        end
        if rowMin > cap then return cap + 1 end
        for j = 0, lb do
            prevPrev[j] = prev[j]
            prev[j] = curr[j]
        end
    end
    return prev[lb] or (cap + 1)
end

function Data:FuzzyMatchesQuery(haystackLow, queryLow)
    if type(haystackLow) ~= "string" or type(queryLow) ~= "string" then return false end
    local q = TrimSpaces(str_lower(queryLow))
    if q == "" then return true end
    if str_find(haystackLow, q, 1, true) then return true end
    if #q < 5 then return false end
    local maxD = (#q >= 7) and 2 or 1
    for word in str_gmatch(haystackLow, "[%a%d\128-\255]+") do
        if #word >= 5 and math_abs(#word - #q) <= maxD then
            if self:EditDistance(word, q, maxD) <= maxD then
                return true
            end
        end
    end
    return false
end

function Data:ResolveCustomAlias(rawToken, customAliases)
    if type(customAliases) ~= "table" or type(rawToken) ~= "string" then return nil end
    local key = TrimSpaces(str_lower(rawToken))
    if key == "" then return nil end
    local hit = customAliases[key]
    if type(hit) == "string" and hit ~= "" then
        return { name = hit, isCustom = true }
    elseif type(hit) == "table" and type(hit.name) == "string" and hit.name ~= "" then
        return hit
    end
    return nil
end

-- Authoritative WoW Interface 16001 TradeSkill skillLineID -> Canonical Profession Key
-- Handles specialized trade links like |Htrade:Player-...:9788:164|h[Armorsmith]|h!
Data.SKILL_LINE_ID_TO_PROF = {
    [333] = "ENCHANTING",
    [171] = "ALCHEMY",
    [164] = "BLACKSMITHING",
    [197] = "TAILORING",
    [165] = "LEATHERWORKING",
    [202] = "ENGINEERING",
    [185] = "COOKING",
    [129] = "COOKING",
}

function Data:ResolveProfessionFromTradeLink(skillLineID, displayLabel)
    local sid = tonumber(skillLineID)
    if sid and self.SKILL_LINE_ID_TO_PROF[sid] then
        return self.SKILL_LINE_ID_TO_PROF[sid]
    end
    if type(displayLabel) == "string" and displayLabel ~= "" then
        local hit = self:LookupProfessionAlias(displayLabel)
        if hit then return hit.key end
        local low = str_lower(displayLabel)
        if str_find(low, "smith", 1, true) then return "BLACKSMITHING" end
        if str_find(low, "leather", 1, true) then return "LEATHERWORKING" end
        if str_find(low, "engineer", 1, true) or str_find(low, "gnomish", 1, true) or str_find(low, "goblin", 1, true) then return "ENGINEERING" end
        local base = self:ResolveProfessionKey(displayLabel)
        if base then return base end
    end
    return nil
end

function Data:LookupProfessionAlias(token)
    if type(token) ~= "string" or token == "" then return nil end
    local k = TrimSpaces(str_lower(token))
    return PROF_ALIAS_MAP[k]
end

function Data:LookupCraftLexicon(token, customAliases)
    if type(token) ~= "string" or token == "" then return nil end
    local cust = self:ResolveCustomAlias(token, customAliases)
    if cust then return cust end
    local k = TrimSpaces(str_lower(token))
    k = str_gsub(k, "^[%-%+%/]+%s*", function(p)
        return (str_sub(p, 1, 1) == "+") and "+" or ""
    end)
    if CRAFT_ALIAS_MAP[k] then return CRAFT_ALIAS_MAP[k] end
    local noPlus = str_gsub(k, "^%+", "")
    if CRAFT_ALIAS_MAP[noPlus] then return CRAFT_ALIAS_MAP[noPlus] end

    -- Fuzzy fallback for >= 6-char craft names (e.g. "Crusder" -> "Crusader", "all barens" -> "All Barrens Enchants")
    -- Never mutate numeric tier digits (e.g. +8 Strength must NEVER fuzzy-snap to +9 Strength!)
    if #noPlus >= 6 then
        local numSig = str_gsub(noPlus, "%D+", "|")
        local bestEntry, bestDist = nil, 3
        for al, entry in pairs(CRAFT_ALIAS_MAP) do
            if #al >= 6 and math_abs(#al - #noPlus) <= 2 and str_gsub(al, "%D+", "|") == numSig then
                local maxD = (#noPlus >= 8) and 2 or 1
                local d = self:EditDistance(noPlus, al, maxD)
                if d <= maxD and d < bestDist then
                    bestDist = d
                    bestEntry = entry
                end
            end
        end
        if bestEntry then return bestEntry end
    end
    return nil
end

function Data:LookupMaterialLexicon(token, customAliases)
    if type(token) ~= "string" or token == "" then return nil end
    local cust = self:ResolveCustomAlias(token, customAliases)
    if cust then
        return { name = cust.name, category = cust.category or "MATERIALS", relatedProf = cust.prof, itemID = cust.itemID }
    end
    local k = TrimSpaces(str_lower(token))
    k = str_gsub(k, "^the%s+", "")
    if ITEM_ALIAS_MAP[k] then return ITEM_ALIAS_MAP[k] end
    local singular = str_gsub(k, "s$", "")
    if singular ~= k and ITEM_ALIAS_MAP[singular] then return ITEM_ALIAS_MAP[singular] end

    -- Fuzzy typo match (e.g. "Nexus Cryustal" -> "Nexus Crystal", "Arcnite Bar" -> "Arcanite Bar")
    if #k >= 6 then
        local numSig = str_gsub(k, "%D+", "|")
        local bestEntry, bestDist = nil, 3
        for al, entry in pairs(ITEM_ALIAS_MAP) do
            if #al >= 6 and math_abs(#al - #k) <= 2 and str_gsub(al, "%D+", "|") == numSig then
                local maxD = (#k >= 8) and 2 or 1
                local d = self:EditDistance(k, al, maxD)
                if d <= maxD and d < bestDist then
                    bestDist = d
                    bestEntry = entry
                end
            end
        end
        if bestEntry then return bestEntry end
    end
    return nil
end

-- Parses arbitrary <±N><stat><slot> or <slot><stat><±N> combinations:
-- e.g. "9strg bracer" -> "+9 Strength Bracers", "8strgth bracers" -> "+8 Strength Bracers",
-- "10stamchest" -> "+10 Stamina Chest", "+25 / +15 Agi 2H" -> "+25 / +15 Agility 2H",
-- "Skinning+10" -> "Skinning +10", "2h agi Weapon" -> "2H Agi Weapon"
function Data:ParseStatSlotToken(rawToken, customAliases, skipDirectLexicon)
    if type(rawToken) ~= "string" then return nil end
    local cleaned = TrimSpaces(rawToken)
    if cleaned == "" then return nil end

    -- 1. Direct Lexicon / Custom Alias hit first (preserves exact curated names like "2H Agi Weapon", "Skinning +10", "+4 All Stats (Chest)")
    if not skipDirectLexicon then
        local direct = self:LookupCraftLexicon(cleaned, customAliases)
        if direct then
            return {
                name = direct.name,
                prof = direct.prof or "ENCHANTING",
                slot = direct.slot,
                spellID = direct.spellID,
                itemID = direct.itemID,
            }
        end
    end

    local low = str_lower(cleaned)

    -- 2. Stitched multi-tier stat numbers (e.g. "+25 / +15 Agi 2H" or "+25 +15 Agi 2H")
    local n1, n2, restAfterNums = str_match(low, "^%+?(%d+)%s*[%/,&%s]+%+?(%d+)%s+(.+)$")
    if n1 and n2 and restAfterNums then
        local subParsed = self:ParseStatSlotToken("+" .. n1 .. " " .. restAfterNums, customAliases, true)
        if subParsed and subParsed.statName then
            local slotPart = subParsed.slotDisplay and (" " .. subParsed.slotDisplay) or ""
            return {
                name = "+" .. n1 .. " / +" .. n2 .. " " .. subParsed.statName .. slotPart,
                prof = subParsed.prof or "ENCHANTING",
                slot = subParsed.slot,
                spellID = subParsed.spellID,
                statName = subParsed.statName,
                slotDisplay = subParsed.slotDisplay,
            }
        end
    end

    -- 3. "<Stat> +<N>" trailing-number pattern (e.g. "Skinning+10", "Herbalism +5", "Mining+5")
    local leadWord, trailNum = str_match(low, "^([%a]+)%s*%+?(%d+)$")
    if leadWord and trailNum then
        for i = 1, #STAT_ALIAS_LIST do
            if STAT_ALIAS_LIST[i].alias == leadWord then
                local st = STAT_ALIAS_LIST[i].stat
                return {
                    name = st.name .. " +" .. trailNum,
                    prof = "ENCHANTING",
                    slot = (st.key == "skin" or st.key == "herb" or st.key == "mine" or st.key == "fish") and "Gloves" or nil,
                    statName = st.name,
                }
            end
        end
    end

    -- 4. Leading number (+ optional %) + zero-or-more spaces + stat + zero-or-more spaces + optional slot
    -- Covers: "10stamchest", "9strg bracer", "8strgth bracers", "7stam boots", "15agi gloves", "+12 spirit Off-hand", "+65 SP 2H", "8% speed"
    local signNum, pctMark, afterNum = str_match(low, "^%+?(%d+)(%%?)%s*(.+)$")
    if signNum and afterNum and afterNum ~= "" then
        -- Reject bare gold/silver prices ("20g", "5g", "50s") or "2h ..." weapon prefix
        if afterNum == "g" or afterNum == "s" or afterNum == "gold"
            or (signNum == "2" and str_sub(afterNum, 1, 1) == "h" and not str_find(afterNum, "^hp"))
            or (signNum == "1" and str_sub(afterNum, 1, 1) == "h" and not str_find(afterNum, "^hp"))
        then
            signNum = nil
        end
    end

    if signNum and afterNum then
        local matchedStat = nil
        local afterStat = nil
        for i = 1, #STAT_ALIAS_LIST do
            local entry = STAT_ALIAS_LIST[i]
            local al = entry.alias
            if str_sub(afterNum, 1, #al) == al then
                local rem = str_sub(afterNum, #al + 1)
                -- Valid boundary: end of string, space/hyphen, OR direct zero-space transition into a known slot ("10stamchest")!
                if rem == "" or str_find(rem, "^[%s%-]+") then
                    matchedStat = entry.stat
                    afterStat = TrimSpaces(str_gsub(rem, "^[%s%-]+", ""))
                    break
                else
                    for j = 1, #SLOT_ALIAS_LIST do
                        local slAl = SLOT_ALIAS_LIST[j].alias
                        if rem == slAl then
                            matchedStat = entry.stat
                            afterStat = rem
                            break
                        end
                    end
                    if matchedStat then break end
                end
            end
        end

        if matchedStat then
            local matchedSlot = nil
            if afterStat and afterStat ~= "" then
                for j = 1, #SLOT_ALIAS_LIST do
                    local slEntry = SLOT_ALIAS_LIST[j]
                    if afterStat == slEntry.alias then
                        matchedSlot = slEntry.slot
                        break
                    end
                end
            end
            if (not afterStat or afterStat == "") or matchedSlot then
                if matchedStat.key == "skin" and not matchedSlot then
                    return {
                        name = "Skinning +" .. signNum,
                        prof = "ENCHANTING",
                        slot = "Gloves",
                        statName = matchedStat.name,
                    }
                end
                local slotDisp = matchedSlot and matchedSlot.name or nil
                local disp
                if matchedStat.key == "stats" then
                    disp = "+" .. signNum .. " All Stats" .. (slotDisp and (" (" .. slotDisp .. ")") or " (Chest)")
                else
                    disp = "+" .. signNum .. (pctMark or "") .. " " .. matchedStat.name .. (slotDisp and (" " .. slotDisp) or "")
                end
                local catHit = self:LookupCraftLexicon(disp, customAliases)
                return {
                    name = (catHit and catHit.name) or disp,
                    prof = "ENCHANTING",
                    slot = (matchedSlot and matchedSlot.full) or (catHit and catHit.slot) or nil,
                    spellID = catHit and catHit.spellID or nil,
                    statName = matchedStat.name,
                    slotDisplay = slotDisp,
                }
            end
        end
    end

    -- 5. Slot-first shorthand (e.g. "2h agi", "bracer 9 str", "boots 7 stam")
    for j = 1, #SLOT_ALIAS_LIST do
        local slEntry = SLOT_ALIAS_LIST[j]
        local slAl = slEntry.alias
        if str_sub(low, 1, #slAl) == slAl and str_find(str_sub(low, #slAl + 1), "^%s+") then
            local rem = TrimSpaces(str_sub(low, #slAl + 1))
            -- Check "<slot> +<N> <stat>" or "<slot> <stat> +<N>"
            local sub = self:ParseStatSlotToken(rem, customAliases)
            if sub and sub.statName and not sub.slotDisplay then
                local disp = str_gsub(sub.name, "%s+$", "") .. " " .. slEntry.slot.name
                return {
                    name = disp,
                    prof = "ENCHANTING",
                    slot = slEntry.slot.full,
                    statName = sub.statName,
                    slotDisplay = slEntry.slot.name,
                }
            end
            for i = 1, #STAT_ALIAS_LIST do
                local stEntry = STAT_ALIAS_LIST[i]
                if rem == stEntry.alias or str_find(rem, "^" .. EscapePat(stEntry.alias) .. "%s+weapon$") then
                    local slotLabel = (slEntry.slot.key == "2H") and "2H" or slEntry.slot.name
                    if slEntry.slot.key == "2H" and stEntry.stat.key == "agi" then
                        return { name = "2H Agi Weapon", prof = "ENCHANTING", slot = "2H Weapon", spellID = 27837 }
                    end
                    return {
                        name = slotLabel .. " " .. stEntry.stat.name,
                        prof = "ENCHANTING",
                        slot = slEntry.slot.full,
                    }
                end
            end
        end
    end

    return nil
end

-- Stitches stray slashes inside a single multi-tier stat enchant (e.g. {"+25 +15", "Agi 2H"} -> {"+25 / +15 Agi 2H"})
function Data:StitchStraySlashTokens(tokens)
    if type(tokens) ~= "table" or #tokens < 2 then return tokens end
    local out = {}
    local i = 1
    while i <= #tokens do
        local cur = TrimSpaces(tokens[i] or "")
        local nxt = tokens[i + 1] and TrimSpaces(tokens[i + 1]) or nil
        if nxt and cur ~= "" and nxt ~= "" then
            -- Pure signed/unsigned bonus numbers WITHOUT gold/silver units ("g", "s")
            local isOrphanNums = (str_find(cur, "^[%+%-]?%d+[%s,&%-]*[%+%-]?%d*$") ~= nil)
            if isOrphanNums then
                local nxtLow = str_lower(nxt)
                local startsWithStat = false
                for sIdx = 1, #STAT_ALIAS_LIST do
                    local al = STAT_ALIAS_LIST[sIdx].alias
                    if nxtLow == al or str_find(nxtLow, "^" .. EscapePat(al) .. "%f[%W]") then
                        startsWithStat = true
                        break
                    end
                end
                if startsWithStat then
                    local nums = {}
                    for d in string.gmatch(cur, "%d+") do tbl_insert(nums, "+" .. d) end
                    tbl_insert(out, tbl_concat(nums, " / ") .. " " .. nxt)
                    i = i + 2
                else
                    tbl_insert(out, cur)
                    i = i + 1
                end
            else
                tbl_insert(out, cur)
                i = i + 1
            end
        else
            tbl_insert(out, cur)
            i = i + 1
        end
    end
    return out
end

-- Splits missing-delimiter compound tokens like "10stamchest lotus claw" -> {"10stamchest", "lotus claw"}
function Data:SplitCompoundOfferingChunk(chunk, customAliases)
    local t = TrimSpaces(chunk)
    if t == "" then return {} end
    -- Never split if the whole chunk is already a single known lexicon entry or stat+slot token
    if self:LookupCraftLexicon(t, customAliases) or self:ParseStatSlotToken(t, customAliases) then
        return { t }
    end

    local low = str_lower(t)
    -- Pass A: Check if chunk ends with or starts with a multi-word lexicon craft phrase ("lotus claw", "all barens enchants", etc.)
    -- separated by whitespace from another valid non-modifier offering!
    for i = 1, #CRAFT_PHRASES_SORTED do
        local ph = CRAFT_PHRASES_SORTED[i].alias
        local sPos, ePos = str_find(low, ph, 1, true)
        if sPos and sPos > 2 then
            local before = TrimSpaces(str_sub(t, 1, sPos - 1))
            local matchedPart = TrimSpaces(str_sub(t, sPos, ePos))
            local after = TrimSpaces(str_sub(t, ePos + 1))
            local beforeLow = str_lower(before)
            if before ~= "" and beforeLow ~= "all" and not str_find(beforeLow, "mats$") and not str_find(beforeLow, "%d+%s*[gs]$") then
                if self:ParseStatSlotToken(before, customAliases) or self:LookupCraftLexicon(before, customAliases) then
                    local res = { before, matchedPart }
                    if after ~= "" then
                        local tailParts = self:SplitCompoundOfferingChunk(after, customAliases)
                        for k = 1, #tailParts do tbl_insert(res, tailParts[k]) end
                    end
                    return res
                end
            end
        end
    end

    -- Pass B: Check if chunk starts with a complete <±N><stat><slot> token (e.g. "10stamchest" or "9strg bracer")
    -- followed by another distinct offering (NOT a price/mats modifier like "20g my mats"!)
    local words = {}
    for w in string.gmatch(t, "%S+") do tbl_insert(words, w) end
    if #words >= 2 then
        for splitAt = 1, math_min(3, #words - 1) do
            local left = tbl_concat(words, " ", 1, splitAt)
            local right = tbl_concat(words, " ", splitAt + 1, #words)
            local rightLow = str_lower(right)
            local rightIsModifier = (str_find(rightLow, "^%d+%s*[gs]%f[%W]") ~= nil)
                or (str_find(rightLow, "^my%s+mats") ~= nil)
                or (str_find(rightLow, "^ur%s+mats") ~= nil)
                or (str_find(rightLow, "^your%s+mats") ~= nil)
                or (str_find(rightLow, "^their%s+mats") ~= nil)
                or (str_find(rightLow, "^%+?%s*tips") ~= nil)
                or (str_find(rightLow, "^free") ~= nil)
            if not rightIsModifier then
                local leftParsed = self:ParseStatSlotToken(left, customAliases)
                if leftParsed and leftParsed.slot then
                    local rightParsed = self:ParseStatSlotToken(right, customAliases) or self:LookupCraftLexicon(right, customAliases)
                    if rightParsed then
                        local res = { left }
                        local tailParts = self:SplitCompoundOfferingChunk(right, customAliases)
                        for k = 1, #tailParts do tbl_insert(res, tailParts[k]) end
                        return res
                    end
                end
            end
        end
    end

    return { t }
end

-- Extracts explicit city/hub mentions from chat text (e.g. "Arcanum of Protection 35g in Org" -> "Orgrimmar", strippedText)
function Data:ExtractLocationFromChat(rawText)
    if type(rawText) ~= "string" or rawText == "" then return nil, rawText end
    local plain = str_gsub(rawText, "|c%x%x%x%x%x%x%x%x", "")
    plain = str_gsub(plain, "|r", "")
    plain = str_gsub(plain, "|H[^|]+|h", "")
    plain = str_gsub(plain, "|h", "")
    local low = str_lower(plain)

    -- 1. Check explicit preposition phrases first ("in Org", "at SW bank", "@ IF bridge", "near XR")
    for i = 1, #LEXICON.LOCATIONS do
        local loc = LEXICON.LOCATIONS[i]
        for j = 1, #loc.aliases do
            local al = loc.aliases[j]
            local prepPat = "%f[%a][ia@n][nt]?%s+" .. EscapePat(al) .. "%f[%A]"
            if str_find(low, "%f[%a]in%s+" .. EscapePat(al) .. "%f[%A]")
                or str_find(low, "%f[%a]at%s+" .. EscapePat(al) .. "%f[%A]")
                or str_find(low, "@%s*" .. EscapePat(al) .. "%f[%A]")
                or str_find(low, "%f[%a]near%s+" .. EscapePat(al) .. "%f[%A]")
            then
                return loc.canonical, prepPat
            end
        end
    end

    -- 2. Check unambiguous multi-word or >= 4-char city names ("org bank", "org ah", "orgrimmar", "stormwind", "ironforge", "gadgetzan", "zephras")
    for i = 1, #LEXICON.LOCATIONS do
        local loc = LEXICON.LOCATIONS[i]
        for j = 1, #loc.aliases do
            local al = loc.aliases[j]
            -- Short 2-3 letter codes ("if", "sw", "tb", "uc", "bb", "ch", "tp") require preposition or "bank"/"ah"/"bridge" to avoid matching English "if"!
            if #al >= 4 or al == "org" or al == "xr" then
                if str_find(low, "%f[%a]" .. EscapePat(al) .. "%f[%A]") then
                    -- Guard "org" against "portal: org" / "port org" when it's actually a portal destination rather than seller location, unless "in org" / "org bank"
                    if al == "org" and (str_find(low, "port%s+org") or str_find(low, "portal:?%s+org")) and not str_find(low, "in%s+org") then
                        -- skip portal destination false hit
                    else
                        return loc.canonical, al
                    end
                end
            end
        end
    end
    return nil, nil
end

function Data:StripTrailingLocationPhrase(itemText)
    if type(itemText) ~= "string" or itemText == "" then return "" end
    local out = itemText
    local low = str_lower(out)
    for i = 1, #LEXICON.LOCATIONS do
        local loc = LEXICON.LOCATIONS[i]
        for j = 1, #loc.aliases do
            local al = EscapePat(loc.aliases[j])
            local sIdx = str_find(low, "%s+in%s+" .. al .. "%s*$")
                or str_find(low, "%s+at%s+" .. al .. "%s*$")
                or str_find(low, "%s+near%s+" .. al .. "%s*$")
                or str_find(low, "%s+@%s*" .. al .. "%s*$")
            if sIdx and sIdx > 1 then
                out = str_sub(out, 1, sIdx - 1)
                low = str_lower(out)
            end
        end
    end
    return TrimSpaces(out)
end

-- Returns total alias count + flat browseable rows for the in-app Terms & Meanings Glossary UI & `/barker terms`
function Data:GetGlossaryEntries(searchQuery, categoryFilter, customAliases)
    local rows = {}
    local totalAliases = 0
    local q = TrimSpaces(str_lower(tostring(searchQuery or "")))
    local cat = str_upper(TrimSpaces(tostring(categoryFilter or "ALL")))

    local function maybePush(groupKey, groupLabel, shorthand, canonical, meaning, extraTag)
        if cat ~= "ALL" and cat ~= "" and cat ~= groupKey then return end
        if q ~= "" then
            local blob = str_lower(tostring(shorthand) .. " " .. tostring(canonical) .. " " .. tostring(meaning) .. " " .. tostring(extraTag or ""))
            if not self:FuzzyMatchesQuery(blob, q) then return end
        end
        tbl_insert(rows, {
            groupKey = groupKey,
            groupLabel = groupLabel,
            shorthand = shorthand,
            canonical = canonical,
            meaning = meaning,
            tag = extraTag or groupLabel,
        })
    end

    -- Custom User Aliases first (persisted in ForeverBarkerDB.customAliases)
    if type(customAliases) == "table" then
        local keys = {}
        for k in pairs(customAliases) do tbl_insert(keys, k) end
        tbl_sort(keys)
        for i = 1, #keys do
            local k = keys[i]
            local v = customAliases[k]
            local cname = (type(v) == "table" and v.name) or tostring(v)
            totalAliases = totalAliases + 1
            maybePush("CUSTOM", "Custom Alias", k, cname, "User-defined custom trade term (/barker alias)", "Custom")
        end
    end

    for i = 1, #LEXICON.PROFESSIONS do
        local p = LEXICON.PROFESSIONS[i]
        totalAliases = totalAliases + #p.aliases
        maybePush("PROFESSIONS", "Professions", tbl_concat(p.aliases, ", "), p.name, p.meaning, p.name)
    end
    for i = 1, #LEXICON.ENCHANTS_AND_CRAFTS do
        local e = LEXICON.ENCHANTS_AND_CRAFTS[i]
        totalAliases = totalAliases + #e.aliases
        local preview = {}
        for j = 1, math_min(4, #e.aliases) do tbl_insert(preview, e.aliases[j]) end
        maybePush("ENCHANTS_AND_CRAFTS", "Enchants & Crafts", tbl_concat(preview, ", "), e.name, e.meaning, (e.prof or "CRAFT") .. (e.slot and (" · " .. e.slot) or ""))
    end
    for i = 1, #LEXICON.MATERIALS_AND_ITEMS do
        local m = LEXICON.MATERIALS_AND_ITEMS[i]
        totalAliases = totalAliases + #m.aliases
        local preview = {}
        for j = 1, math_min(4, #m.aliases) do tbl_insert(preview, m.aliases[j]) end
        maybePush("MATERIALS_AND_ITEMS", "Materials & Items", tbl_concat(preview, ", "), m.name, m.meaning, m.relatedProf or "Materials")
    end
    for i = 1, #LEXICON.STATS_AND_SLOTS.STATS do
        local st = LEXICON.STATS_AND_SLOTS.STATS[i]
        totalAliases = totalAliases + #st.aliases
        maybePush("STATS_AND_SLOTS", "Stats & Slots", tbl_concat(st.aliases, ", "), st.name, "Grammar stat token (<±N><stat><slot>)", "Stat")
    end
    for i = 1, #LEXICON.STATS_AND_SLOTS.SLOTS do
        local sl = LEXICON.STATS_AND_SLOTS.SLOTS[i]
        totalAliases = totalAliases + #sl.aliases
        maybePush("STATS_AND_SLOTS", "Stats & Slots", tbl_concat(sl.aliases, ", "), sl.full, "Grammar equipment slot token", "Slot")
    end
    for i = 1, #LEXICON.TRADE_TERMS_AND_PRICING.PERSPECTIVE_FLIPS do
        local pf = LEXICON.TRADE_TERMS_AND_PRICING.PERSPECTIVE_FLIPS[i]
        totalAliases = totalAliases + 2
        maybePush("TRADE_TERMS_AND_PRICING", "Trade Terms", pf.raw, pf.flipped, pf.meaning, "Perspective Flip")
    end
    for i = 1, #LEXICON.TRADE_TERMS_AND_PRICING.SELLER_CUES do
        local sc = LEXICON.TRADE_TERMS_AND_PRICING.SELLER_CUES[i]
        totalAliases = totalAliases + 1
        maybePush("TRADE_TERMS_AND_PRICING", "Trade Terms", sc.term, "Seller / Crafter Cue", sc.meaning, "Seller Intent")
    end
    for i = 1, #LEXICON.TRADE_TERMS_AND_PRICING.BUYER_CUES do
        local bc = LEXICON.TRADE_TERMS_AND_PRICING.BUYER_CUES[i]
        totalAliases = totalAliases + 1
        maybePush("TRADE_TERMS_AND_PRICING", "Trade Terms", bc.term, "Buyer (WTB) Cue", bc.meaning, "Buyer Intent")
    end
    for i = 1, #LEXICON.LOCATIONS do
        local loc = LEXICON.LOCATIONS[i]
        totalAliases = totalAliases + #loc.aliases
        local preview = {}
        for j = 1, math_min(5, #loc.aliases) do tbl_insert(preview, loc.aliases[j]) end
        maybePush("LOCATIONS", "Locations", tbl_concat(preview, ", "), loc.canonical, "City / hub location tag extracted from bark", "Location")
    end

    return rows, totalAliases
end

if type(NS) == "table" then
    NS.ForeverBarkerData = Data
end
_G.ForeverBarkerData = Data
