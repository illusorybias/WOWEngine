local addonName, NS = ...
-- ============================================================================
-- ForeverPortInns.lua — Verified WoW: Forever (1.60.1 / Interface 16001) Inn DB
-- Covers ~60 official Inns & Major Capitals across Eastern Kingdoms, Kalimdor,
-- Zephras Isle (2521), The Riverglades (2548), and Mount Hyjal + dynamic official
-- rest-hub discovery (strictly excluding open-world Campfire / Tent / Sleeping Bag).
-- Zero external dependencies | Strictly WoW: Forever 1.60.1 | MIT License
-- ============================================================================

local existingMod = _G.WOWEngineModules and _G.WOWEngineModules["ForeverPort"]
if (_G.ForeverPortLoaded and type(_G.ForeverPort) == "table")
    or (type(existingMod) == "table" and type(existingMod.api) == "table")
then
    return
end

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local str_lower, str_find, str_gsub, str_match, str_format, str_sub = string.lower, string.find, string.gsub, string.match, string.format, string.sub
local tbl_insert = table.insert

local Inns = {}
Inns.VERSION = "1.2.0"

-- Verified WoW: Forever 1.60.1 Cozy Sleeping Bag resting auras (refused by Scroll of Liminal Passage outside Capitals!)
local SLEEPING_BAG_AURAS = { 1331671, 429960 }
local CAPITAL_MAPS = {
    [1453] = true, -- Stormwind City
    [1454] = true, -- Orgrimmar
    [1455] = true, -- Ironforge
    [1456] = true, -- Thunder Bluff
    [1457] = true, -- Darnassus
    [1458] = true, -- Undercity
}

-- Interface 16001 (12.0 engine) secret-value safe wrappers
local function IsSecretVal(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

local function SafeBoolCall(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) then return false end
    return v and true or false
end

local function SafeStrCall(fn, ...)
    if type(fn) ~= "function" then return "" end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) or type(v) ~= "string" then return "" end
    return v
end

local function SafeNumCall(fn, ...)
    if type(fn) ~= "function" then return 0 end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) then return 0 end
    return tonumber(v) or 0
end

-- Official verified WoW: Forever (1.60.1) Capitals & Inns
-- faction: "A" (Alliance), "H" (Horde), "N" (Neutral / Both)
local STATIC_INNS = {
    -- Major Capitals (6) -- includes all flight pad & district subzones
    { id = "sw_city",       name = "Stormwind City",      zone = "Stormwind City",        continent = "Eastern Kingdoms", faction = "A", mapID = 1453, isCapital = true,  aliases = "trade district,pig and whistle,gilded rose,mage quarter,cathedral square,dwarven district,old town,the park,stormwind" },
    { id = "if_city",       name = "Ironforge",           zone = "Ironforge",             continent = "Eastern Kingdoms", faction = "A", mapID = 1455, isCapital = true,  aliases = "stonefire tavern,commons,the commons,the great forge,mystic ward,hall of explorers,military ward,tinker town,ironforge" },
    { id = "darn_city",     name = "Darnassus",           zone = "Darnassus",             continent = "Kalimdor",         faction = "A", mapID = 1457, isCapital = true,  aliases = "craftsmen's terrace,warrior's terrace,tradesmen's terrace,temple of the moon,cenarion enclave,darnassus" },
    { id = "org_city",      name = "Orgrimmar",           zone = "Orgrimmar",             continent = "Kalimdor",         faction = "H", mapID = 1454, isCapital = true,  aliases = "valley of strength,valley of honor,valley of spirits,valley of wisdom,the drag,cleft of shadow,skyway,orgrimmar" },
    { id = "tb_city",       name = "Thunder Bluff",       zone = "Thunder Bluff",         continent = "Kalimdor",         faction = "H", mapID = 1456, isCapital = true,  aliases = "lower rise,middle rise,high rise,central rise,wind rider roost,elder rise,hunter rise,spirit rise,thunder bluff" },
    { id = "uc_city",       name = "Undercity",           zone = "Undercity",             continent = "Eastern Kingdoms", faction = "H", mapID = 1458, isCapital = true,  aliases = "trade quarter,war quarter,magic quarter,rogues' quarter,apothecarium,royal quarter,sewers,undercity" },

    -- WoW: Forever Exclusive Zones (7)
    { id = "z_shendar",     name = "Shen'dar Village",    zone = "Zephras Isle",          continent = "Zephras Isle",     faction = "N", mapID = 2521, isCapital = false, aliases = "shendar,shen'dar,zephras" },
    { id = "z_valanaar",    name = "Valanaar",            zone = "Zephras Isle",          continent = "Zephras Isle",     faction = "N", mapID = 2521, isCapital = false, aliases = "valanaar,zephras isle" },
    { id = "rg_farholde",   name = "Farholde Keep",       zone = "The Riverglades",       continent = "Eastern Kingdoms", faction = "A", mapID = 2548, isCapital = false, aliases = "farholde,riverglades" },
    { id = "rg_rogmar",     name = "Rog'mar",             zone = "The Riverglades",       continent = "Eastern Kingdoms", faction = "H", mapID = 2548, isCapital = false, aliases = "rogmar,rog'mar,riverglades" },
    { id = "rg_powderfuse", name = "Powderfuse Port",     zone = "The Riverglades",       continent = "Eastern Kingdoms", faction = "N", mapID = 2548, isCapital = false, aliases = "powderfuse,powderfuse port,riverglades" },
    { id = "hyj_malorne",   name = "Malorne's Retreat",   zone = "Mount Hyjal",           continent = "Kalimdor",         faction = "N", mapID = 1467, isCapital = false, aliases = "malorne,hyjal,mount hyjal" },
    { id = "hyj_summit",    name = "Summit of Eternity",  zone = "Mount Hyjal",           continent = "Kalimdor",         faction = "N", mapID = 2482, isCapital = false, aliases = "summit of eternity,elderwild,mount hyjal,hyjal" },

    -- Eastern Kingdoms — Alliance Inns (14)
    { id = "ek_goldshire",  name = "Goldshire",           zone = "Elwynn Forest",         continent = "Eastern Kingdoms", faction = "A", mapID = 1429, isCapital = false, aliases = "lion's pride inn,goldshire" },
    { id = "ek_sentinel",   name = "Sentinel Hill",       zone = "Westfall",              continent = "Eastern Kingdoms", faction = "A", mapID = 1436, isCapital = false, aliases = "sentinel hill inn,westfall" },
    { id = "ek_lakeshire",  name = "Lakeshire",           zone = "Redridge Mountains",    continent = "Eastern Kingdoms", faction = "A", mapID = 1433, isCapital = false, aliases = "lakeshire inn,redridge" },
    { id = "ek_darkshire",  name = "Darkshire",           zone = "Duskwood",              continent = "Eastern Kingdoms", faction = "A", mapID = 1431, isCapital = false, aliases = "scarlet raven tavern,darkshire" },
    { id = "ek_kharanos",   name = "Kharanos",            zone = "Dun Morogh",            continent = "Eastern Kingdoms", faction = "A", mapID = 1426, isCapital = false, aliases = "thunderbrew distillery,kharanos" },
    { id = "ek_thelsamar",  name = "Thelsamar",           zone = "Loch Modan",            continent = "Eastern Kingdoms", faction = "A", mapID = 1432, isCapital = false, aliases = "stoutlager inn,thelsamar" },
    { id = "ek_menethil",   name = "Menethil Harbor",     zone = "Wetlands",              continent = "Eastern Kingdoms", faction = "A", mapID = 1437, isCapital = false, aliases = "deepwater tavern,menethil" },
    { id = "ek_southshore", name = "Southshore",          zone = "Hillsbrad Foothills",   continent = "Eastern Kingdoms", faction = "A", mapID = 1424, isCapital = false, aliases = "southshore inn,hillsbrad" },
    { id = "ek_refuge",     name = "Refuge Pointe",       zone = "Arathi Highlands",      continent = "Eastern Kingdoms", faction = "A", mapID = 1417, isCapital = false, aliases = "refuge pointe,arathi" },
    { id = "ek_aerie",      name = "Aerie Peak",          zone = "The Hinterlands",       continent = "Eastern Kingdoms", faction = "A", mapID = 1425, isCapital = false, aliases = "wildhammer keep,aerie peak" },
    { id = "ek_chillwind",  name = "Chillwind Camp",      zone = "Western Plaguelands",   continent = "Eastern Kingdoms", faction = "A", mapID = 1422, isCapital = false, aliases = "chillwind,wpl" },
    { id = "ek_nethergarde",name = "Nethergarde Keep",    zone = "Blasted Lands",         continent = "Eastern Kingdoms", faction = "A", mapID = 1419, isCapital = false, aliases = "nethergarde,blasted lands" },
    { id = "ek_morgans",    name = "Morgan's Vigil",      zone = "Burning Steppes",       continent = "Eastern Kingdoms", faction = "A", mapID = 1428, isCapital = false, aliases = "morgan's vigil,burning steppes" },
    { id = "ek_rebel",      name = "Rebel Camp",          zone = "Stranglethorn Vale",    continent = "Eastern Kingdoms", faction = "A", mapID = 1434, isCapital = false, aliases = "rebel camp,stv" },

    -- Eastern Kingdoms — Horde Inns (9)
    { id = "ek_brill",      name = "Brill",               zone = "Tirisfal Glades",       continent = "Eastern Kingdoms", faction = "H", mapID = 1420, isCapital = false, aliases = "gallows' end tavern,brill" },
    { id = "ek_sepulcher",  name = "The Sepulcher",       zone = "Silverpine Forest",     continent = "Eastern Kingdoms", faction = "H", mapID = 1421, isCapital = false, aliases = "sepulcher,silverpine" },
    { id = "ek_tarren",     name = "Tarren Mill",         zone = "Hillsbrad Foothills",   continent = "Eastern Kingdoms", faction = "H", mapID = 1424, isCapital = false, aliases = "tarren mill,tm" },
    { id = "ek_hammerfall", name = "Hammerfall",          zone = "Arathi Highlands",      continent = "Eastern Kingdoms", faction = "H", mapID = 1417, isCapital = false, aliases = "hammerfall,arathi" },
    { id = "ek_revantusk",  name = "Revantusk Village",   zone = "The Hinterlands",       continent = "Eastern Kingdoms", faction = "H", mapID = 1425, isCapital = false, aliases = "revantusk,hinterlands" },
    { id = "ek_kargath",    name = "Kargath",             zone = "Badlands",              continent = "Eastern Kingdoms", faction = "H", mapID = 1418, isCapital = false, aliases = "kargath,badlands" },
    { id = "ek_stonard",    name = "Stonard",             zone = "Swamp of Sorrows",      continent = "Eastern Kingdoms", faction = "H", mapID = 1435, isCapital = false, aliases = "stonard,swamp of sorrows" },
    { id = "ek_gromgol",    name = "Grom'gol Base Camp",  zone = "Stranglethorn Vale",    continent = "Eastern Kingdoms", faction = "H", mapID = 1434, isCapital = false, aliases = "gromgol,grom'gol,stv" },
    { id = "ek_flamecrest", name = "Flame Crest",         zone = "Burning Steppes",       continent = "Eastern Kingdoms", faction = "H", mapID = 1428, isCapital = false, aliases = "flame crest,burning steppes" },

    -- Eastern Kingdoms — Neutral Hubs (3)
    { id = "ek_bootybay",   name = "Booty Bay",           zone = "Stranglethorn Vale",    continent = "Eastern Kingdoms", faction = "N", mapID = 1434, isCapital = false, aliases = "salty sailor tavern,booty bay,bb" },
    { id = "ek_lightshope", name = "Light's Hope Chapel", zone = "Eastern Plaguelands",   continent = "Eastern Kingdoms", faction = "N", mapID = 1423, isCapital = false, aliases = "lights hope,lhc,epl" },
    { id = "ek_thorium",    name = "Thorium Point",       zone = "Searing Gorge",         continent = "Eastern Kingdoms", faction = "N", mapID = 1427, isCapital = false, aliases = "thorium point,searing gorge" },

    -- Kalimdor — Alliance Inns (10)
    { id = "kal_dolanaar",  name = "Dolanaar",            zone = "Teldrassil",            continent = "Kalimdor",         faction = "A", mapID = 1438, isCapital = false, aliases = "dolanaar,teldrassil" },
    { id = "kal_auberdine", name = "Auberdine",           zone = "Darkshore",             continent = "Kalimdor",         faction = "A", mapID = 1439, isCapital = false, aliases = "auberdine,darkshore" },
    { id = "kal_astranaar", name = "Astranaar",           zone = "Ashenvale",             continent = "Kalimdor",         faction = "A", mapID = 1440, isCapital = false, aliases = "astranaar,ashenvale" },
    { id = "kal_stonetalon",name = "Stonetalon Peak",     zone = "Stonetalon Mountains",  continent = "Kalimdor",         faction = "A", mapID = 1442, isCapital = false, aliases = "stonetalon peak" },
    { id = "kal_nijel",     name = "Nijel's Point",       zone = "Desolace",              continent = "Kalimdor",         faction = "A", mapID = 1443, isCapital = false, aliases = "nijels point,nijel's point,desolace" },
    { id = "kal_theramore", name = "Theramore Isle",      zone = "Dustwallow Marsh",      continent = "Kalimdor",         faction = "A", mapID = 1445, isCapital = false, aliases = "theramore,dustwallow" },
    { id = "kal_feather",   name = "Feathermoon Stronghold", zone = "Feralas",            continent = "Kalimdor",         faction = "A", mapID = 1444, isCapital = false, aliases = "feathermoon,feralas" },
    { id = "kal_thalanaar", name = "Thalanaar",           zone = "Feralas",               continent = "Kalimdor",         faction = "A", mapID = 1444, isCapital = false, aliases = "thalanaar,thousand needles" },
    { id = "kal_talonbr",   name = "Talonbranch Glade",   zone = "Felwood",               continent = "Kalimdor",         faction = "A", mapID = 1448, isCapital = false, aliases = "talonbranch,felwood" },
    { id = "kal_talrendis", name = "Talrendis Point",     zone = "Azshara",               continent = "Kalimdor",         faction = "A", mapID = 1447, isCapital = false, aliases = "talrendis,azshara" },

    -- Kalimdor — Horde Inns (11)
    { id = "kal_razorhill", name = "Razor Hill",          zone = "Durotar",               continent = "Kalimdor",         faction = "H", mapID = 1411, isCapital = false, aliases = "razor hill,durotar" },
    { id = "kal_bloodhoof", name = "Bloodhoof Village",   zone = "Mulgore",               continent = "Kalimdor",         faction = "H", mapID = 1412, isCapital = false, aliases = "bloodhoof,mulgore" },
    { id = "kal_crossroads",name = "The Crossroads",      zone = "The Barrens",           continent = "Kalimdor",         faction = "H", mapID = 1413, isCapital = false, aliases = "crossroads,xr,barrens" },
    { id = "kal_taurajo",   name = "Camp Taurajo",        zone = "The Barrens",           continent = "Kalimdor",         faction = "H", mapID = 1413, isCapital = false, aliases = "taurajo,camp taurajo" },
    { id = "kal_splinter",  name = "Splintertree Post",   zone = "Ashenvale",             continent = "Kalimdor",         faction = "H", mapID = 1440, isCapital = false, aliases = "splintertree,ashenvale" },
    { id = "kal_zoramgar",  name = "Zoram'gar Outpost",   zone = "Ashenvale",             continent = "Kalimdor",         faction = "H", mapID = 1440, isCapital = false, aliases = "zoramgar,zoram'gar" },
    { id = "kal_sunrock",   name = "Sun Rock Retreat",    zone = "Stonetalon Mountains",  continent = "Kalimdor",         faction = "H", mapID = 1442, isCapital = false, aliases = "sun rock,sunrock,stonetalon" },
    { id = "kal_shadowprey",name = "Shadowprey Village",  zone = "Desolace",              continent = "Kalimdor",         faction = "H", mapID = 1443, isCapital = false, aliases = "shadowprey,desolace" },
    { id = "kal_freewind",  name = "Freewind Post",       zone = "Thousand Needles",      continent = "Kalimdor",         faction = "H", mapID = 1441, isCapital = false, aliases = "freewind,thousand needles" },
    { id = "kal_bracken",   name = "Brackenwall Village", zone = "Dustwallow Marsh",      continent = "Kalimdor",         faction = "H", mapID = 1445, isCapital = false, aliases = "brackenwall,dustwallow" },
    { id = "kal_mojache",   name = "Camp Mojache",        zone = "Feralas",               continent = "Kalimdor",         faction = "H", mapID = 1444, isCapital = false, aliases = "mojache,camp mojache,feralas" },
    { id = "kal_bloodven",  name = "Bloodvenom Post",     zone = "Felwood",               continent = "Kalimdor",         faction = "H", mapID = 1448, isCapital = false, aliases = "bloodvenom,felwood" },

    -- Kalimdor — Neutral Hubs (5)
    { id = "kal_ratchet",   name = "Ratchet",             zone = "The Barrens",           continent = "Kalimdor",         faction = "N", mapID = 1413, isCapital = false, aliases = "broken keel tavern,ratchet" },
    { id = "kal_gadgetzan", name = "Gadgetzan",           zone = "Tanaris",               continent = "Kalimdor",         faction = "N", mapID = 1446, isCapital = false, aliases = "gadgetzan,gad,tanaris" },
    { id = "kal_everlook",  name = "Everlook",            zone = "Winterspring",          continent = "Kalimdor",         faction = "N", mapID = 1452, isCapital = false, aliases = "everlook,winterspring" },
    { id = "kal_cenarion",  name = "Cenarion Hold",       zone = "Silithus",              continent = "Kalimdor",         faction = "N", mapID = 1451, isCapital = false, aliases = "cenarion hold,silithus" },
    { id = "kal_nighthaven",name = "Nighthaven",          zone = "Moonglade",             continent = "Kalimdor",         faction = "N", mapID = 1450, isCapital = false, aliases = "nighthaven,moonglade" },
}

-- Indexed lookup maps (O(1))
local BY_ID = {}
local ALL_LIST = {}
local DYNAMIC_BY_ID = {}

for _, entry in ipairs(STATIC_INNS) do
    entry.searchBlob = str_lower(
        (entry.name or "") .. " " ..
        (entry.zone or "") .. " " ..
        (entry.continent or "") .. " " ..
        (entry.aliases or "")
    )
    BY_ID[entry.id] = entry
    tbl_insert(ALL_LIST, entry)
end

-- Open-world camp/tent/sleeping-bag buff tokens strictly excluded from Official Inn hosting
-- Note: "camp benefits" (1229741) persists after leaving a camp and does NOT block Scroll of Liminal Passage!
local CAMP_BUFF_TOKENS = {
    "cozy sleeping bag",
    "sleeping bag",
    "basic campfire",
    "campfire nearby",
    "camp tent",
    "leatherworking tent",
    "cozy fire",
    "bright campfire",
}

-- Verified Classic AreaTableID -> ForeverPort Inn ID table for zero-slot MageLink (P:<areaID> / R:<areaID>) interop
local CLASSIC_AREA_TO_INN_ID = {
    [1519] = "sw_city",       [1537] = "if_city",       [1657] = "darn_city",
    [1637] = "org_city",      [1638] = "tb_city",       [1497] = "uc_city",
    [131]  = "ek_kharanos",   [87]   = "ek_goldshire",  [186]  = "kal_dolanaar",
    [144]  = "ek_thelsamar",  [108]  = "ek_sentinel",   [69]   = "ek_lakeshire",
    [42]   = "ek_darkshire",  [150]  = "ek_menethil",   [271]  = "ek_southshore",
    [272]  = "ek_tarren",     [320]  = "ek_refuge",     [321]  = "ek_hammerfall",
    [35]   = "ek_bootybay",   [117]  = "ek_gromgol",    [348]  = "ek_aerie",
    [3317] = "ek_revantusk",  [75]   = "ek_stonard",    [340]  = "ek_kargath",
    [159]  = "ek_brill",      [228]  = "ek_sepulcher",  [362]  = "kal_razorhill",
    [222]  = "kal_bloodhoof", [380]  = "kal_crossroads",[392]  = "kal_ratchet",
    [378]  = "kal_taurajo",   [442]  = "kal_auberdine", [415]  = "kal_astranaar",
    [431]  = "kal_splinter",  [467]  = "kal_stonetalon",[460]  = "kal_sunrock",
    [608]  = "kal_nijel",     [2408] = "kal_shadowprey",[484]  = "kal_freewind",
    [1116] = "kal_feather",   [1099] = "kal_mojache",   [513]  = "kal_theramore",
    [496]  = "kal_bracken",   [976]  = "kal_gadgetzan", [2361] = "kal_nighthaven",
    [3425] = "kal_cenarion",  [2255] = "kal_everlook",  [16849]= "hyj_summit",
    [2268] = "ek_lightshope",
}

local function GetBuffDataSafe(idx)
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
        local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", idx)
        if ok and (not IsSecretVal(aura)) and type(aura) == "table" then
            local nm = (not IsSecretVal(aura.name)) and type(aura.name) == "string" and aura.name or nil
            local sid = (not IsSecretVal(aura.spellId)) and tonumber(aura.spellId) or nil
            return nm, sid
        end
        return nil, nil
    end
    if UnitBuff then
        local ok, name, _, _, _, _, _, _, _, _, spellId = pcall(UnitBuff, "player", idx)
        if ok and (not IsSecretVal(name)) and type(name) == "string" then
            local sid = (not IsSecretVal(spellId)) and tonumber(spellId) or nil
            return name, sid
        end
    end
    return nil, nil
end

-- ERR-113: Verified O(1) Cozy Sleeping Bag resting-aura detector (1331671 "Resting" & 429960)
function Inns:HasSleepingBagAura()
    if C_UnitAuras and type(C_UnitAuras.GetPlayerAuraBySpellID) == "function" then
        for i = 1, #SLEEPING_BAG_AURAS do
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, SLEEPING_BAG_AURAS[i])
            if ok and aura ~= nil and (not IsSecretVal(aura)) then
                return true, SLEEPING_BAG_AURAS[i]
            end
        end
    end
    for i = 1, 40 do
        local name, sid = GetBuffDataSafe(i)
        if not name and not sid then break end
        if sid == 1331671 or sid == 429960 then
            return true, sid
        end
    end
    return false, nil
end

function Inns:IsInMajorCapitalMap(mapID)
    local cur = tonumber(mapID) or 0
    for _ = 1, 4 do
        if cur <= 0 then return false end
        if CAPITAL_MAPS[cur] then return true end
        if not (C_Map and type(C_Map.GetMapInfo) == "function") then
            return false
        end
        local ok, info = pcall(C_Map.GetMapInfo, cur)
        if not ok or IsSecretVal(info) or type(info) ~= "table" then
            return false
        end
        local parent = (not IsSecretVal(info.parentMapID)) and tonumber(info.parentMapID) or 0
        if parent <= 0 or parent == cur then
            return false
        end
        cur = parent
    end
    return false
end

-- Returns true if the player has an open-world Campfire / Camp Tent / Cozy Sleeping Bag aura
function Inns:IsOpenWorldCampRest()
    local hasBag = self:HasSleepingBagAura()
    if hasBag then
        return true, "Cozy Sleeping Bag"
    end
    for i = 1, 40 do
        local name = GetBuffDataSafe(i)
        if not name then break end
        local low = str_lower(name)
        if low ~= "camp benefits" then
            for j = 1, #CAMP_BUFF_TOKENS do
                if str_find(low, CAMP_BUFF_TOKENS[j], 1, true) then
                    return true, name
                end
            end
        end
    end
    return false, nil
end

function Inns:DoesInnMatchClassicAreaID(inn, areaID)
    if type(inn) ~= "table" then return false end
    local aid = tonumber(areaID) or 0
    if aid <= 0 then return false end
    local mappedID = CLASSIC_AREA_TO_INN_ID[aid]
    if mappedID then
        if inn.id == mappedID then return true end
        if (mappedID == "hyj_summit" or mappedID == "hyj_malorne") and str_find(str_lower(inn.zone or ""), "hyjal", 1, true) then
            return true
        end
    end
    if C_Map and type(C_Map.GetAreaInfo) == "function" then
        local ok, areaName = pcall(C_Map.GetAreaInfo, aid)
        if ok and (not IsSecretVal(areaName)) and type(areaName) == "string" and areaName ~= "" then
            local aLow = str_lower(areaName)
            local nLow = str_lower(inn.name or "")
            local zLow = str_lower(inn.zone or "")
            if aLow == nLow or (inn.isCapital and aLow == zLow) or str_find(inn.searchBlob or "", aLow, 1, true) then
                return true
            end
        end
    end
    return false
end

function Inns:GetPlayerFactionCode()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Alliance" then return "A" end
    if f == "Horde" then return "H" end
    return "N"
end

function Inns:GetInnByID(id)
    if type(id) ~= "string" or id == "" then return nil end
    return BY_ID[id] or DYNAMIC_BY_ID[id]
end

function Inns:GetAllInns()
    return ALL_LIST
end

function Inns:GetFactionInns(factionCode)
    local fCode = factionCode or self:GetPlayerFactionCode()
    local res = {}
    for i = 1, #ALL_LIST do
        local inn = ALL_LIST[i]
        if self:IsInnValidForFaction(inn, fCode) then
            tbl_insert(res, inn)
        end
    end
    return res
end

function Inns:GetStaticCount()
    return #STATIC_INNS
end

function Inns:IsInnValidForFaction(inn, factionCode)
    if type(inn) ~= "table" then return false end
    if inn.faction == "N" or not factionCode or factionCode == "N" then
        return true
    end
    return inn.faction == factionCode
end

local function Slugify(txt)
    local s = str_lower(tostring(txt or ""))
    s = str_gsub(s, "[^a-z0-9]+", "_")
    s = str_gsub(s, "^_+", "")
    s = str_gsub(s, "_+$", "")
    if #s > 28 then
        s = str_sub(s, 1, 28)
    end
    return s ~= "" and s or "hub"
end

-- Register or fetch a dynamically discovered official WoW: Forever Inn
function Inns:RegisterDynamicInn(name, zone, mapID, factionCode)
    local cleanName = tostring(name or zone or "Unknown Inn")
    local cleanZone = tostring(zone or cleanName)
    local id = "dyn_" .. Slugify(cleanZone .. "_" .. cleanName)
    local existing = BY_ID[id] or DYNAMIC_BY_ID[id]
    if existing then
        return existing
    end
    local entry = {
        id = id,
        name = cleanName,
        zone = cleanZone,
        continent = "Azeroth",
        faction = factionCode or "N",
        mapID = tonumber(mapID) or 0,
        isCapital = false,
        isDynamic = true,
        aliases = str_lower(cleanName .. "," .. cleanZone),
        searchBlob = str_lower(cleanName .. " " .. cleanZone .. " dynamic inn"),
    }
    DYNAMIC_BY_ID[id] = entry
    tbl_insert(ALL_LIST, entry)
    return entry
end

-- Match an Inn entry from arbitrary zone/subZone/mapID text (used for detection & cross-addon interop)
-- Returns (inn, matchTier): tier 1 = subZone, 2 = Major Capital, 3 = single-inn zone, 4 = free-text
function Inns:MatchInnByLocation(zoneText, subZoneText, mapID, factionCode)
    local zLow = str_lower(tostring(zoneText or ""))
    local szLow = str_lower(tostring(subZoneText or ""))
    local mID = tonumber(mapID) or 0
    local fCode = factionCode or self:GetPlayerFactionCode()

    -- Pass 1: Direct subZone match on name or aliases (highest precision)
    if szLow ~= "" then
        for i = 1, #ALL_LIST do
            local inn = ALL_LIST[i]
            if self:IsInnValidForFaction(inn, fCode) then
                local nLow = str_lower(inn.name)
                if szLow == nLow or str_find(szLow, nLow, 1, true) or str_find(inn.searchBlob, szLow, 1, true) then
                    if mID == 0 or inn.mapID == 0 or inn.mapID == mID or zLow == "" or str_find(str_lower(inn.zone), zLow, 1, true) then
                        return inn, 1
                    end
                end
            end
        end
    end

    -- Pass 2: Major capital exact zone or mapID match (matches TB 1456 / capitals even if zone text lags!)
    if zLow ~= "" or mID > 0 then
        for i = 1, #ALL_LIST do
            local inn = ALL_LIST[i]
            if inn.isCapital and self:IsInnValidForFaction(inn, fCode) then
                if (zLow ~= "" and zLow == str_lower(inn.zone)) or (mID > 0 and inn.mapID == mID) then
                    return inn, 2
                end
            end
        end
    end

    -- Pass 3: Zone + MapID unique match for faction
    if zLow ~= "" or mID > 0 then
        local matchInn = nil
        local matchCount = 0
        for i = 1, #ALL_LIST do
            local inn = ALL_LIST[i]
            if self:IsInnValidForFaction(inn, fCode) then
                local zoneHit = (zLow ~= "" and (zLow == str_lower(inn.zone) or zLow == str_lower(inn.name)))
                local mapHit = (mID > 0 and inn.mapID == mID)
                if zoneHit or mapHit then
                    matchInn = inn
                    matchCount = matchCount + 1
                end
            end
        end
        if matchCount == 1 and matchInn then
            return matchInn, 3
        end
    end

    -- Pass 4: Fallback free-text match (for external broadcasts)
    local combined = (szLow ~= "" and szLow) or zLow
    if combined ~= "" then
        for i = 1, #ALL_LIST do
            local inn = ALL_LIST[i]
            if self:IsInnValidForFaction(inn, fCode) and str_find(inn.searchBlob, combined, 1, true) then
                return inn, 4
            end
        end
    end

    return nil, 0
end

-- Detects whether the player is currently inside an OFFICIAL Inn or Major Capital.
-- Strictly returns (innEntry, nil) when valid, or (nil, reasonCode) when not eligible.
function Inns:DetectCurrentOfficialInn()
    if SafeBoolCall(IsInInstance) then
        return nil, "INSTANCE"
    end

    local resting = SafeBoolCall(IsResting)
    if not resting then
        return nil, "NOT_RESTING"
    end

    local zone = SafeStrCall(GetRealZoneText)
    if zone == "" then
        zone = SafeStrCall(GetZoneText)
    end
    local subZone = SafeStrCall(GetSubZoneText)
    local mapID = 0
    if C_Map and C_Map.GetBestMapForUnit then
        mapID = SafeNumCall(C_Map.GetBestMapForUnit, "player")
    end

    local fCode = self:GetPlayerFactionCode()
    local matched, matchTier = self:MatchInnByLocation(zone, subZone, mapID, fCode)
    local inCapital = (matched and matched.isCapital == true) or self:IsInMajorCapitalMap(mapID)

    -- ERR-113: Strict Cozy Sleeping Bag (1331671 "Resting" & 429960) & open-world Campfire / Tent exclusion!
    -- Even in single-inn zones (e.g. Durotar 1411 -> Razor Hill), an outdoor Cozy Sleeping Bag MUST return CAMP_REST
    -- because Scroll of Liminal Passage refuses aura 1331671 everywhere outside the 6 Major Capitals!
    if self:HasSleepingBagAura() and (not inCapital) then
        return nil, "CAMP_REST"
    end

    local isCampRest = self:IsOpenWorldCampRest()
    if isCampRest and (not inCapital) and (not (matched and matchTier == 1)) then
        return nil, "CAMP_REST"
    end

    if matched then
        return matched, nil
    end

    -- Official rest area not yet in static table (dynamic WoW: Forever rest-hub discovery!)
    local displayName = (subZone ~= "" and subZone) or (zone ~= "" and zone) or "Official Inn"
    local dyn = self:RegisterDynamicInn(displayName, zone ~= "" and zone or displayName, mapID, fCode)
    return dyn, nil
end

function Inns:FormatInnLabel(innOrID)
    local inn = type(innOrID) == "table" and innOrID or self:GetInnByID(innOrID)
    if not inn then
        return tostring(innOrID or "Unknown Inn")
    end
    if inn.isCapital or inn.name == inn.zone then
        return inn.name
    end
    return str_format("%s (%s)", inn.name, inn.zone)
end

-- Export cleanly onto addon namespace (no rawget/pairs on NS for Bridge.lua compatibility)
if type(NS) == "table" then
    NS.ForeverPortInns = Inns
end
_G.ForeverPortInns = Inns
