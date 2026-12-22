local addonName, NS = ...
-- ============================================================================
-- DungeonBisTracker.lua — FU-116 Dungeon BiS Boss & Attempts Tracker Popup
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Zero Secure* descendants (closes & drags freely in combat) | HIGH strata
-- Dynamic instance-only combat/loot event registration (0.00 ms idle outside)
-- 100% Interface 16001 Secret-Value Safe | Dual Theme | Blizzard TOS-Safe
-- ============================================================================

NS.DungeonBisTracker = NS.DungeonBisTracker or {}
local DBT = NS.DungeonBisTracker

local pairs, ipairs, type, tostring, tonumber, pcall, select = pairs, ipairs, type, tostring, tonumber, pcall, select
local string, table, math = string, table, math
local str_lower, str_find, str_gsub, str_match, str_format, str_sub =
    string.lower, string.find, string.gsub, string.match, string.format, string.sub
local math_floor, math_max, math_min = math.floor, math.max, math.min
local tbl_insert, tbl_sort, tbl_concat = table.insert, table.sort, table.concat
local time, GetTime = time, GetTime

DBT.frame = nil
DBT.minimized = false
DBT.selectedDungeonKey = nil
DBT.currentDungeonKey = nil
DBT.instanceEventsActive = false
DBT._lastBossKillAt = {} -- [dungeonKey::bossKey] = GetTime() (60s multi-signal dedupe)
DBT._seenCorpseGUIDs = {} -- [guid] = true (anti-double-count guard for dead-corpse checks)
DBT._resetHooked = false

local RUN_PERSIST_WINDOW_SECS = 1800 -- 30 minutes without reset preserves corpse runs & /reload
local KILL_DEDUPE_WINDOW_SECS = 60

-- Blizzard ReadyCheck icons ONLY (zero Unicode check/cross glyphs!)
local ICON_GOT_IT = "|TInterface\\RAIDFRAME\\ReadyCheck-Ready:15:15|t"
local ICON_MISSED = "|TInterface\\RAIDFRAME\\ReadyCheck-NotReady:15:15|t"
local ICON_NEEDED = "|TInterface\\RAIDFRAME\\ReadyCheck-Waiting:15:15|t"
local TEX_GOT_IT  = "Interface\\RAIDFRAME\\ReadyCheck-Ready"
local TEX_MISSED  = "Interface\\RAIDFRAME\\ReadyCheck-NotReady"
local TEX_NEEDED  = "Interface\\RAIDFRAME\\ReadyCheck-Waiting"

local QUALITY_HEX = {
    [0] = "9d9d9d",
    [1] = "ffffff",
    [2] = "1eff00",
    [3] = "0070dd",
    [4] = "a335ee",
    [5] = "ff8000",
}

-- ============================================================================
-- Interface 16001 Secret-Value Safety Helpers
-- ============================================================================

local function IsSecretSafe(val)
    if val == nil then return false end
    local C = NS and NS.Compat
    if C and type(C.IsSecret) == "function" then
        local ok, res = pcall(C.IsSecret, val)
        if ok and res then return true end
    end
    if type(issecretvalue) == "function" then
        local ok, res = pcall(issecretvalue, val)
        if ok and res then return true end
    end
    return false
end

local function SafeStr(val)
    if val == nil or IsSecretSafe(val) then return nil end
    local ok, s = pcall(function()
        if type(val) == "string" then return val end
        return nil
    end)
    return ok and s or nil
end

local function SafeNum(val)
    if val == nil or IsSecretSafe(val) then return nil end
    local ok, n = pcall(function()
        local x = tonumber(val)
        if x and x == x then return x end
        return nil
    end)
    return ok and n or nil
end

local function SafeUnitBool(fn, unit)
    if type(fn) ~= "function" then return false end
    local ok, res = pcall(fn, unit)
    if (not ok) or IsSecretSafe(res) then return false end
    return res and true or false
end

local function SafeUnitStr(fn, unit)
    if type(fn) ~= "function" then return nil end
    local ok, res = pcall(fn, unit)
    if (not ok) or res == nil or IsSecretSafe(res) then return nil end
    return SafeStr(res)
end

local function Trim(s)
    if type(s) ~= "string" then return "" end
    local r = str_gsub(s, "^%s+", "")
    r = str_gsub(r, "%s+$", "")
    return r
end

local function NormKey(s)
    local t = str_lower(Trim(tostring(s or "")))
    t = str_gsub(t, "['`]", "")
    t = str_gsub(t, "[^%w]+", "_")
    t = str_gsub(t, "^_+", "")
    t = str_gsub(t, "_+$", "")
    return t
end

local function TruncateText(s, maxLen)
    local txt = tostring(s or "")
    if #txt <= maxLen then return txt end
    return str_sub(txt, 1, math_max(1, maxLen - 3)) .. "..."
end

-- ============================================================================
-- Canonical WoW: Forever 1.60.1 Dungeons, Raids, Wings, Aliases & End-Bosses
-- ============================================================================

DBT.DUNGEON_META = {
    ragefire_chasm    = { name = "Ragefire Chasm",    short = "RFC",   order = 1,  endBoss = "Taragaman the Hungerer" },
    wailing_caverns   = { name = "Wailing Caverns",   short = "WC",    order = 2,  endBoss = "Mutanus the Devourer" },
    deadmines         = { name = "The Deadmines",     short = "DM",    order = 3,  endBoss = "Edwin VanCleef" },
    shadowfang_keep   = { name = "Shadowfang Keep",   short = "SFK",   order = 4,  endBoss = "Archmage Arugal" },
    blackfathom_deeps = { name = "Blackfathom Deeps", short = "BFD",   order = 5,  endBoss = "Aku'mai" },
    stockade          = { name = "The Stockade",      short = "Stock", order = 6,  endBoss = "Bazil Thredd" },
    gnomeregan        = { name = "Gnomeregan",        short = "Gnomer",order = 7,  endBoss = "Mekgineer Thermaplugg" },
    razorfen_kraul    = { name = "Razorfen Kraul",    short = "RFK",   order = 8,  endBoss = "Charlga Razorflank" },
    scarlet_monastery = { name = "Scarlet Monastery", short = "SM",    order = 9,  endBoss = "High Inquisitor Whitemane" },
    razorfen_downs    = { name = "Razorfen Downs",    short = "RFD",   order = 10, endBoss = "Amnennar the Coldbringer" },
    uldaman           = { name = "Uldaman",           short = "Ulda",  order = 11, endBoss = "Archaedas" },
    zulfarrak         = { name = "Zul'Farrak",        short = "ZF",    order = 12, endBoss = "Chief Ukorz Sandscalp" },
    maraudon          = { name = "Maraudon",          short = "Mara",  order = 13, endBoss = "Princess Theradras" },
    sunken_temple     = { name = "Sunken Temple",     short = "ST",    order = 14, endBoss = "Shade of Eranikus" },
    blackrock_depths  = { name = "Blackrock Depths",  short = "BRD",   order = 15, endBoss = "Emperor Dagran Thaurissan" },
    blackrock_spire   = { name = "Blackrock Spire",   short = "BRS",   order = 16, endBoss = "General Drakkisath" },
    dire_maul         = { name = "Dire Maul",         short = "DMaul", order = 17, endBoss = "King Gordok" },
    stratholme        = { name = "Stratholme",        short = "Strat", order = 18, endBoss = "Baron Rivendare" },
    scholomance       = { name = "Scholomance",       short = "Scholo",order = 19, endBoss = "Darkmaster Gandling" },
    onyxias_lair      = { name = "Onyxia's Lair",     short = "Ony",   order = 20, endBoss = "Onyxia", isRaid = true },
    barrow_deeps      = { name = "Barrow Deeps",      short = "BD",    order = 21, endBoss = "Barrow Deeps End Boss", isRaid = true },
    hyjal_summit      = { name = "Hyjal Summit",      short = "Hyjal", order = 22, endBoss = "Hyjal Summit End Boss", isRaid = true },
}

local DUNGEON_PATTERNS = {
    { "ragefire chasm", "ragefire_chasm" },
    { "rfc", "ragefire_chasm" },
    { "wailing caverns", "wailing_caverns" },
    { "the deadmines", "deadmines" },
    { "deadmines", "deadmines" },
    { "shadowfang keep", "shadowfang_keep" },
    { "shadowfang", "shadowfang_keep" },
    { "sfk", "shadowfang_keep" },
    { "blackfathom deeps", "blackfathom_deeps" },
    { "blackfathom", "blackfathom_deeps" },
    { "bfd", "blackfathom_deeps" },
    { "stormwind stockade", "stockade" },
    { "the stockade", "stockade" },
    { "stockade", "stockade" },
    { "gnomeregan", "gnomeregan" },
    { "razorfen kraul", "razorfen_kraul" },
    { "rfk", "razorfen_kraul" },
    { "scarlet monastery", "scarlet_monastery" },
    { "sm armory", "scarlet_monastery" },
    { "sm cathedral", "scarlet_monastery" },
    { "sm library", "scarlet_monastery" },
    { "sm graveyard", "scarlet_monastery" },
    { "razorfen downs", "razorfen_downs" },
    { "rfd", "razorfen_downs" },
    { "uldaman", "uldaman" },
    { "zul'farrak", "zulfarrak" },
    { "zulfarrak", "zulfarrak" },
    { "maraudon", "maraudon" },
    { "sunken temple", "sunken_temple" },
    { "temple of atal'hakkar", "sunken_temple" },
    { "atal'hakkar", "sunken_temple" },
    { "blackrock depths", "blackrock_depths" },
    { "brd", "blackrock_depths" },
    { "upper blackrock spire", "blackrock_spire" },
    { "lower blackrock spire", "blackrock_spire" },
    { "blackrock spire", "blackrock_spire" },
    { "ubrs", "blackrock_spire" },
    { "lbrs", "blackrock_spire" },
    { "dire maul", "dire_maul" },
    { "dme", "dire_maul" },
    { "dmn", "dire_maul" },
    { "dmw", "dire_maul" },
    { "stratholme", "stratholme" },
    { "strat", "stratholme" },
    { "scholomance", "scholomance" },
    { "scholo", "scholomance" },
    { "onyxia's lair", "onyxias_lair" },
    { "onyxias lair", "onyxias_lair" },
    { "onyxia", "onyxias_lair" },
    { "barrow deeps", "barrow_deeps" },
    { "hyjal summit", "hyjal_summit" },
    { "mount hyjal", "hyjal_summit" },
    { "hyjal", "hyjal_summit" },
}

-- Non-dungeon source exclusions (never show in Dungeon BiS popup!)
local EXCLUDED_SOURCE_TOKENS = {
    "crafted", "tailoring", "blacksmithing", "leatherworking", "enchanting", "engineering",
    "world drop", "alterac valley", "warsong gulch", "arathi basin", "quartermaster",
    "rank ", "pix xizzix", "shimmering flats", "in dreams", "un'goro", "capital",
    "stranglethorn vale", "thousand needles", "eastern plaguelands",
}

-- BRD Ring of Law (6 possible Arena bosses -> canonical ring_of_law bossKey)
local BRD_ARENA_BOSSES = {
    ["gorosh the dervish"] = "Gorosh the Dervish",
    ["grizzle"]            = "Grizzle",
    ["eviscerator"]        = "Eviscerator",
    ["ok'thor the breaker"]= "Ok'thor the Breaker",
    ["okthor the breaker"] = "Ok'thor the Breaker",
    ["anub'shiah"]         = "Anub'shiah",
    ["anubshiah"]          = "Anub'shiah",
    ["hedrum the creeper"] = "Hedrum the Creeper",
}

-- Scholomance mini-bosses (counted once per run; Darkmaster Gandling is the end boss)
local SCHOLO_MINIBOSSES = {
    ["instructor malicia"]       = "Instructor Malicia",
    ["doctor theolen krastinov"] = "Doctor Theolen Krastinov",
    ["lorekeeper polkelt"]       = "Lorekeeper Polkelt",
    ["the ravenian"]             = "The Ravenian",
    ["lord alexei barov"]        = "Lord Alexei Barov",
    ["lady illucia barov"]       = "Lady Illucia Barov",
    ["kirtonos the herald"]      = "Kirtonos the Herald",
    ["jandice barov"]            = "Jandice Barov",
    ["rattlegore"]               = "Rattlegore",
    ["ras frostwhisper"]         = "Ras Frostwhisper",
}

-- Explicit slash-split overrides so multi-item/multi-dungeon entries split cleanly per dungeon
local SLASH_SPLIT_OVERRIDES = {
    -- Witchblade / Hammer of Grace
    ["witchblade"]           = { itemID = 13964, name = "Witchblade",           boss = "Darkmaster Gandling",     dungeon = "scholomance" },
    ["hammer of grace"]      = { itemID = 11923, name = "Hammer of Grace",      boss = "Chest of The Seven",      dungeon = "blackrock_depths" },
    -- Crimson Felt Hat
    ["crimson felt hat"]     = { itemID = 18727, name = "Crimson Felt Hat",     boss = "Magistrate Barthilas",    dungeon = "stratholme" },
    -- Ban'thok Sash
    ["ban'thok sash"]        = { itemID = 11662, name = "Ban'thok Sash",        boss = "Ok'thor the Breaker",     dungeon = "blackrock_depths" },
    -- Corpsemaker / Cruel Barb
    ["corpsemaker"]          = { itemID = 6687,  name = "Corpsemaker",          boss = "Overlord Ramtusk",        dungeon = "razorfen_kraul" },
    ["cruel barb"]           = { itemID = 5191,  name = "Cruel Barb",           boss = "Edwin VanCleef",          dungeon = "deadmines" },
    -- Sublime Wristguards / Flameweave Cuffs
    ["sublime wristguards"]  = { itemID = 18497, name = "Sublime Wristguards",  boss = "Guard Mol'dar",           dungeon = "dire_maul" },
    ["flameweave cuffs"]     = { itemID = 11766, name = "Flameweave Cuffs",     boss = "Lord Incendius",          dungeon = "blackrock_depths" },
    -- Blackcrow / Satyr's Bow
    ["blackcrow"]            = { itemID = 12651, name = "Blackcrow",            boss = "Shadow Hunter Vosh'gajin",dungeon = "blackrock_spire" },
    ["satyr's bow"]          = { itemID = 18323, name = "Satyr's Bow",          boss = "Zevrim Thornhoof",        dungeon = "dire_maul" },
    -- Shard of the Scale / Eye of the Beast
    ["shard of the scale"]   = { itemID = 17064, name = "Shard of the Scale",   boss = "Onyxia",                  dungeon = "onyxias_lair" },
    ["eye of the beast"]     = { itemID = 13968, name = "Eye of the Beast",     boss = "General Drakkisath",      dungeon = "blackrock_spire" },
}

-- Map generic boss labels by known verified itemID
local ITEM_BOSS_OVERRIDES = {
    [7724]  = { boss = "High Inquisitor Whitemane", dungeon = "scarlet_monastery" },
    [7685]  = { boss = "Bloodmage Thalnos",         dungeon = "scarlet_monastery" },
    [7726]  = { boss = "Scarlet Commander Mograine",dungeon = "scarlet_monastery" },
    [11815] = { boss = "General Angerforge",        dungeon = "blackrock_depths" },
    [18500] = { boss = "King Gordok",               dungeon = "dire_maul", bossLabel = "King Gordok (Tribute)" },
    [11662] = { boss = "Ok'thor the Breaker",       dungeon = "blackrock_depths" },
    [18727] = { boss = "Magistrate Barthilas",      dungeon = "stratholme" },
}

local function ContainsExcludedToken(text)
    local low = str_lower(tostring(text or ""))
    for i = 1, #EXCLUDED_SOURCE_TOKENS do
        if str_find(low, EXCLUDED_SOURCE_TOKENS[i], 1, true) then
            return true
        end
    end
    return false
end

function DBT:ResolveDungeonKey(rawText)
    local s = SafeStr(rawText)
    if not s or s == "" then return nil end
    local low = str_lower(Trim(s))
    if low == "" then return nil end
    -- Direct canonical key pass-through
    if DBT.DUNGEON_META[low] then return low end
    for i = 1, #DUNGEON_PATTERNS do
        local pat, key = DUNGEON_PATTERNS[i][1], DUNGEON_PATTERNS[i][2]
        if #pat <= 4 then
            if low == pat or str_find(low, "%f[%w]" .. pat .. "%f[%W]") then
                return key
            end
        else
            if str_find(low, pat, 1, true) then
                return key
            end
        end
    end
    return nil
end

function DBT:GetDungeonDisplayName(dungeonKey, shortOpt)
    local meta = DBT.DUNGEON_META[dungeonKey]
    if not meta then return tostring(dungeonKey or "Dungeon") end
    return shortOpt and meta.short or meta.name
end

local function NormalizeBossForDungeon(dungeonKey, rawBoss, itemID)
    local numID = tonumber(itemID)
    if numID and ITEM_BOSS_OVERRIDES[numID] then
        local ov = ITEM_BOSS_OVERRIDES[numID]
        if (not ov.dungeon) or ov.dungeon == dungeonKey then
            local disp = ov.bossLabel or ov.boss
            return NormKey(ov.boss), disp
        end
    end

    local b = Trim(tostring(rawBoss or ""))
    local low = str_lower(b)

    -- BRD Ring of Law / Arena canonicalization
    if dungeonKey == "blackrock_depths" then
        if str_find(low, "gorosh", 1, true) or str_find(low, "ring of law", 1, true) or str_find(low, "(arena)", 1, true) then
            return "ring_of_law", "Ring of Law (Arena)"
        end
    end

    -- Scholomance generic "Scholomance Bosses" -> Darkmaster Gandling (End Boss)
    if dungeonKey == "scholomance" and (str_find(low, "scholomance bosses", 1, true) or low == "scholomance") then
        return NormKey("Darkmaster Gandling"), "Darkmaster Gandling"
    end

    -- Generic "(Quest)" or "Quest Chain" entries -> tie to dungeon's canonical end-boss
    local meta = DBT.DUNGEON_META[dungeonKey]
    if meta and meta.endBoss then
        if str_find(low, "quest", 1, true) or low == "" or low == "boss" or low == "dungeon" then
            -- If a specific boss name precedes "(Quest)", keep that specific boss (e.g. "General Drakkisath (Quest)")
            local stripped = Trim(str_gsub(b, "%s*%([^%)]*quest[^%)]*%)", ""))
            local sLow = str_lower(stripped)
            if stripped ~= "" and (not str_find(sLow, "quest", 1, true))
                and (not str_find(sLow, "dungeon", 1, true))
                and (not str_find(sLow, "ubrs", 1, true))
                and (not str_find(sLow, "wc", 1, true))
                and (not str_find(sLow, "sm", 1, true))
                and (not str_find(sLow, "class", 1, true))
            then
                -- Normalize short end-boss prefixes like "Amnennar" -> "Amnennar the Coldbringer"
                if str_find(str_lower(meta.endBoss), sLow, 1, true) then
                    return NormKey(meta.endBoss), meta.endBoss
                end
                return NormKey(stripped), stripped
            end
            return NormKey(meta.endBoss), meta.endBoss
        end
    end

    -- Strip trailing parenthetical annotations for clean key while preserving display label
    local cleanName = Trim(str_gsub(b, "%s*%([^%)]*%)", ""))
    if cleanName == "" then cleanName = (meta and meta.endBoss) or "Boss" end
    return NormKey(cleanName), cleanName
end

-- ============================================================================
-- Per-Character SavedVariables Schema (WOWEngineDB.dungeonBisTracker[realm::name])
-- ============================================================================

function DBT:GetCharKey()
    local C = NS and NS.Compat
    local pName = (C and type(C.GetPlayerName) == "function" and C.GetPlayerName())
        or (UnitName and SafeStr(UnitName("player")))
        or "Player"
    local realm = (GetRealmName and SafeStr(GetRealmName())) or "Forever"
    return tostring(realm) .. "::" .. tostring(pName)
end

function DBT:EnsureCharDB()
    if NS and type(NS.EnsureDB) == "function" then
        NS:EnsureDB()
    else
        WOWEngineDB = WOWEngineDB or {}
    end
    if type(WOWEngineDB.dungeonBisTracker) ~= "table" then
        WOWEngineDB.dungeonBisTracker = {}
    end
    if WOWEngineDB.dungeonBisPopupEnabled == nil then
        WOWEngineDB.dungeonBisPopupEnabled = true
    end
    if WOWEngineDB.dungeonBisCompareTooltip == nil then
        WOWEngineDB.dungeonBisCompareTooltip = true
    end
    local ck = self:GetCharKey()
    local cdb = WOWEngineDB.dungeonBisTracker[ck]
    if type(cdb) ~= "table" then
        cdb = {}
        WOWEngineDB.dungeonBisTracker[ck] = cdb
    end
    if type(cdb.bossStats) ~= "table" then cdb.bossStats = {} end
    if type(cdb.itemStats) ~= "table" then cdb.itemStats = {} end
    if type(cdb.activeRun) ~= "table" then cdb.activeRun = nil end
    return cdb
end

local function MakeBossStatKey(dungeonKey, bossKey)
    return tostring(dungeonKey or "") .. "::" .. tostring(bossKey or "")
end

local function MakeItemStatKey(itemID, itemName)
    local nid = tonumber(itemID)
    if nid and nid > 0 then
        return "id:" .. tostring(nid)
    end
    return "name:" .. NormKey(itemName or "")
end

function DBT:GetBossStats(dungeonKey, bossKey, create)
    local cdb = self:EnsureCharDB()
    local k = MakeBossStatKey(dungeonKey, bossKey)
    local rec = cdb.bossStats[k]
    if type(rec) ~= "table" and create then
        rec = { attempts = 0, lastKillAt = 0 }
        cdb.bossStats[k] = rec
    end
    return rec
end

function DBT:GetItemStats(itemID, itemName, create)
    local cdb = self:EnsureCharDB()
    local k = MakeItemStatKey(itemID, itemName)
    local rec = cdb.itemStats[k]
    if type(rec) ~= "table" and create then
        rec = { obtained = false, obtainedAtAttempt = nil, obtainedAt = nil }
        cdb.itemStats[k] = rec
    end
    return rec
end

-- ============================================================================
-- Build Per-Dungeon BiS Boss -> Items Map from StatCapsUI PvE Candidates
-- ============================================================================

local function SplitBySlash(s)
    local out = {}
    for part in string.gmatch(tostring(s or ""), "([^/]+)") do
        local t = Trim(part)
        if t ~= "" then tbl_insert(out, t) end
    end
    return out
end

function DBT:BuildDungeonCatalog(buildOpt)
    local SC = NS and NS.StatCapsUI
    local rawCandidates, specLabel, brKey, brLabel = {}, "Active Spec", "60", "Lv 60 BiS"
    if SC and type(SC.GetDungeonBisCandidates) == "function" then
        rawCandidates, specLabel, brKey, brLabel = SC:GetDungeonBisCandidates(buildOpt)
    end

    local equippedSet = (SC and type(SC.BuildEquippedItemSetPublic) == "function") and SC:BuildEquippedItemSetPublic() or {}
    local C = NS and NS.Compat
    local playerNameCache = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or nil

    local byDungeon = {} -- [dungeonKey] = { key, name, short, order, bosses = {}, bossOrder = {}, bossByKey = {}, totalItems = 0, obtainedItems = 0 }
    local seenPerDungeon = {} -- [dungeonKey..::..itemKey] = true

    local function ensureDungeonBucket(dKey)
        local meta = DBT.DUNGEON_META[dKey]
        if not meta then return nil end
        local d = byDungeon[dKey]
        if not d then
            d = {
                key = dKey,
                name = meta.name,
                short = meta.short,
                order = meta.order or 99,
                endBoss = meta.endBoss,
                isRaid = meta.isRaid == true,
                bossOrder = {},
                bossByKey = {},
                totalItems = 0,
                obtainedItems = 0,
            }
            byDungeon[dKey] = d
        end
        return d
    end

    local function addResolvedItem(dKey, itemObj)
        local d = ensureDungeonBucket(dKey)
        if not d then return end
        local bKey, bName = NormalizeBossForDungeon(dKey, itemObj.boss, itemObj.itemID)
        local iKey = MakeItemStatKey(itemObj.itemID, itemObj.name)
        local dedupK = dKey .. "::" .. iKey
        if seenPerDungeon[dedupK] then return end
        seenPerDungeon[dedupK] = true

        local bRec = d.bossByKey[bKey]
        if not bRec then
            bRec = {
                bossKey = bKey,
                bossName = bName,
                isEndBoss = (d.endBoss and NormKey(d.endBoss) == bKey) and true or false,
                items = {},
            }
            d.bossByKey[bKey] = bRec
            tbl_insert(d.bossOrder, bRec)
        end

        local liveCollected = false
        if SC and type(SC.IsBisItemCollectedPublic) == "function" then
            local okC, col = pcall(SC.IsBisItemCollectedPublic, SC, itemObj.itemID, itemObj.name, equippedSet, playerNameCache)
            if okC and col then liveCollected = true end
        elseif itemObj.collected then
            liveCollected = true
        end

        local iStat = self:GetItemStats(itemObj.itemID, itemObj.name, false)
        local obtained = liveCollected or (type(iStat) == "table" and iStat.obtained == true)
        if liveCollected and not (type(iStat) == "table" and iStat.obtained == true) then
            local st = self:GetItemStats(itemObj.itemID, itemObj.name, true)
            st.obtained = true
            if not st.obtainedAt then st.obtainedAt = time() end
        end

        tbl_insert(bRec.items, {
            itemID = itemObj.itemID,
            itemKey = iKey,
            icon = itemObj.icon,
            q = itemObj.q or 3,
            slot = itemObj.slot or "Gear",
            name = itemObj.name,
            note = itemObj.note or "",
            bossKey = bKey,
            bossName = bName,
            dungeonKey = dKey,
            obtained = obtained,
            liveCollected = liveCollected,
        })
        d.totalItems = d.totalItems + 1
        if obtained then d.obtainedItems = d.obtainedItems + 1 end
    end

    for i = 1, #(rawCandidates or {}) do
        local cand = rawCandidates[i]
        local nameParts = SplitBySlash(cand.name)
        local zoneParts = SplitBySlash(cand.zone)
        local bossParts = SplitBySlash(cand.boss)

        if #nameParts > 1 then
            for pIdx = 1, #nameParts do
                local subName = nameParts[pIdx]
                local lowSub = str_lower(subName)
                local ov = SLASH_SPLIT_OVERRIDES[lowSub]
                if ov then
                    addResolvedItem(ov.dungeon, {
                        itemID = ov.itemID,
                        icon = cand.icon,
                        q = cand.q,
                        slot = cand.slot,
                        name = ov.name,
                        boss = ov.boss,
                        note = cand.note,
                    })
                else
                    local zTxt = zoneParts[pIdx] or zoneParts[1] or cand.zone
                    local bTxt = bossParts[pIdx] or bossParts[1] or cand.boss
                    if not ContainsExcludedToken(zTxt) and not ContainsExcludedToken(bTxt) then
                        local dk = self:ResolveDungeonKey(zTxt) or self:ResolveDungeonKey(bTxt)
                        if dk then
                            addResolvedItem(dk, {
                                itemID = (pIdx == 1) and cand.itemID or nil,
                                icon = cand.icon,
                                q = cand.q,
                                slot = cand.slot,
                                name = subName,
                                boss = bTxt,
                                note = cand.note,
                            })
                        end
                    end
                end
            end
        else
            local lowName = str_lower(Trim(cand.name or ""))
            local ov = SLASH_SPLIT_OVERRIDES[lowName]
            if ov then
                addResolvedItem(ov.dungeon, {
                    itemID = ov.itemID or cand.itemID,
                    icon = cand.icon,
                    q = cand.q,
                    slot = cand.slot,
                    name = ov.name,
                    boss = ov.boss,
                    note = cand.note,
                })
            else
                -- Check if zone has multiple dungeons (e.g. "Shadowfang Keep / Stockade" or "Dire Maul / Onyxia's Lair")
                local matchedAny = false
                for zIdx = 1, #zoneParts do
                    local zp = zoneParts[zIdx]
                    local bp = bossParts[zIdx] or cand.boss
                    if not ContainsExcludedToken(zp) and not ContainsExcludedToken(bp) then
                        local dk = self:ResolveDungeonKey(zp)
                        if dk then
                            matchedAny = true
                            addResolvedItem(dk, {
                                itemID = cand.itemID,
                                icon = cand.icon,
                                q = cand.q,
                                slot = cand.slot,
                                name = cand.name,
                                boss = bp,
                                note = cand.note,
                                collected = cand.collected,
                            })
                        end
                    end
                end
                if not matchedAny and not ContainsExcludedToken(cand.zone) and not ContainsExcludedToken(cand.boss) then
                    local dk = self:ResolveDungeonKey(cand.zone) or self:ResolveDungeonKey(cand.boss)
                    if dk then
                        addResolvedItem(dk, cand)
                    end
                end
            end
        end
    end

    -- Sort bosses within each dungeon (end boss last, others alphabetical) and build ordered dungeon list
    local orderedKeys = {}
    for dKey, d in pairs(byDungeon) do
        tbl_sort(d.bossOrder, function(a, b)
            if a.isEndBoss ~= b.isEndBoss then return (not a.isEndBoss) and b.isEndBoss end
            return str_lower(a.bossName) < str_lower(b.bossName)
        end)
        tbl_insert(orderedKeys, dKey)
    end
    tbl_sort(orderedKeys, function(a, b)
        return (byDungeon[a].order or 99) < (byDungeon[b].order or 99)
    end)

    return byDungeon, orderedKeys, specLabel, brKey, brLabel
end

-- ============================================================================
-- Active Instance Detection, Run Persistence & Kill/Loot Recording
-- ============================================================================

function DBT:DetectCurrentDungeonKey()
    if type(IsInInstance) == "function" then
        local okIn, inInst, instType = pcall(IsInInstance)
        if not okIn or not inInst or (instType ~= "party" and instType ~= "raid") then
            return nil
        end
    else
        return nil
    end
    if type(GetInstanceInfo) == "function" then
        local okI, instName = pcall(GetInstanceInfo)
        if okI then
            local k = self:ResolveDungeonKey(SafeStr(instName))
            if k then return k end
        end
    end
    if type(GetRealZoneText) == "function" then
        local okZ, zName = pcall(GetRealZoneText)
        if okZ then
            local k = self:ResolveDungeonKey(SafeStr(zName))
            if k then return k end
        end
    end
    return nil
end

function DBT:MarkInstancesReset()
    local cdb = self:EnsureCharDB()
    if type(cdb.activeRun) == "table" then
        cdb.activeRun.wasReset = true
    end
    self._seenCorpseGUIDs = {}
    self._lastBossKillAt = {}
end

function DBT:StartOrResumeRun(dungeonKey)
    local cdb = self:EnsureCharDB()
    local nowTs = time()
    local run = cdb.activeRun
    local canResume = (type(run) == "table")
        and (run.dungeonKey == dungeonKey)
        and (run.wasReset ~= true)
        and ((nowTs - (tonumber(run.lastSeenInsideAt) or 0)) <= RUN_PERSIST_WINDOW_SECS)

    if canResume then
        run.lastSeenInsideAt = nowTs
        if type(run.clearedBosses) ~= "table" then run.clearedBosses = {} end
        if type(run.lootedItems) ~= "table" then run.lootedItems = {} end
        if type(run.seenSubBosses) ~= "table" then run.seenSubBosses = {} end
        if type(run.spawnNotes) ~= "table" then run.spawnNotes = {} end
        return run, false
    end

    self._seenCorpseGUIDs = {}
    for k in pairs(self._lastBossKillAt) do
        if str_find(k, tostring(dungeonKey) .. "::", 1, true) == 1 then
            self._lastBossKillAt[k] = nil
        end
    end

    run = {
        dungeonKey = dungeonKey,
        runId = str_format("%s-%d", tostring(dungeonKey), nowTs),
        startedAt = nowTs,
        lastSeenInsideAt = nowTs,
        wasReset = false,
        dismissedByUser = false,
        clearedBosses = {},
        lootedItems = {},
        seenSubBosses = {},
        spawnNotes = {},
    }
    cdb.activeRun = run
    return run, true
end

function DBT:ResetCurrentRun(dungeonKey, resetAttempts)
    local cdb = self:EnsureCharDB()
    local dKey = dungeonKey or self.selectedDungeonKey or self.currentDungeonKey
    if not dKey then return end
    local nowTs = time()
    if type(cdb.activeRun) == "table" and cdb.activeRun.dungeonKey == dKey then
        cdb.activeRun.clearedBosses = {}
        cdb.activeRun.lootedItems = {}
        cdb.activeRun.seenSubBosses = {}
        cdb.activeRun.spawnNotes = {}
        cdb.activeRun.wasReset = false
        cdb.activeRun.startedAt = nowTs
        cdb.activeRun.lastSeenInsideAt = nowTs
    end
    self._seenCorpseGUIDs = {}
    for k in pairs(self._lastBossKillAt) do
        if str_find(k, dKey .. "::", 1, true) == 1 then
            self._lastBossKillAt[k] = nil
        end
    end
    if resetAttempts then
        local prefix = dKey .. "::"
        for k, st in pairs(cdb.bossStats) do
            if str_find(k, prefix, 1, true) == 1 and type(st) == "table" then
                st.attempts = 0
                st.lastKillAt = 0
            end
        end
        if NS and NS.Print then
            NS:Print("Dungeon BiS Tracker: Reset run checkmarks & lifetime attempts for |cff00aeff" .. self:GetDungeonDisplayName(dKey) .. "|r.")
        end
    elseif NS and NS.Print then
        NS:Print("Dungeon BiS Tracker: Reset current run checkmarks for |cff00aeff" .. self:GetDungeonDisplayName(dKey) .. "|r (lifetime attempts preserved).")
    end
    self:Refresh()
end

-- Match a slain NPC/encounter name to tracked bossKey(s) in dungeonKey
function DBT:MatchSlainBoss(dungeonKey, rawBossName)
    local clean = Trim(SafeStr(rawBossName) or "")
    if clean == "" or not dungeonKey then return {}, nil end
    local low = str_lower(clean)
    local normKilled = NormKey(clean)

    local catalog = self:BuildDungeonCatalog()
    local d = catalog[dungeonKey]
    if not d then return {}, nil end

    local matched = {}
    local seen = {}
    local spawnNote = nil

    -- Special Case 1: BRD Ring of Law (any of the 6 arena bosses counts as ring_of_law!)
    if dungeonKey == "blackrock_depths" then
        local arenaName = BRD_ARENA_BOSSES[low] or BRD_ARENA_BOSSES[str_gsub(low, "['`]", "")]
        if arenaName and d.bossByKey["ring_of_law"] then
            tbl_insert(matched, "ring_of_law")
            seen["ring_of_law"] = true
            spawnNote = arenaName
        end
    end

    -- Special Case 2: Scholomance mini-boss tracking (each counted once per run in seenSubBosses)
    if dungeonKey == "scholomance" then
        local miniName = SCHOLO_MINIBOSSES[low]
        if miniName then
            local cdb = self:EnsureCharDB()
            if type(cdb.activeRun) == "table" and cdb.activeRun.dungeonKey == "scholomance" then
                cdb.activeRun.seenSubBosses = cdb.activeRun.seenSubBosses or {}
                cdb.activeRun.seenSubBosses[NormKey(miniName)] = miniName
            end
        end
    end

    -- Direct / substring boss matching against tracked bosses in this dungeon
    for _, bRec in ipairs(d.bossOrder) do
        if not seen[bRec.bossKey] then
            local bLow = str_lower(bRec.bossName)
            if bRec.bossKey == normKilled
                or bLow == low
                or (#bLow >= 5 and str_find(low, bLow, 1, true))
                or (#low >= 5 and str_find(bLow, low, 1, true))
            then
                tbl_insert(matched, bRec.bossKey)
                seen[bRec.bossKey] = true
            end
        end
    end

    return matched, spawnNote
end

-- Deduplicated boss kill handler: BOSS_KILL + ENCOUNTER_END + Out-of-Combat Corpse Check => strictly +1 attempt!
function DBT:RecordBossKill(dungeonKey, rawBossName, sourceTag)
    local dKey = dungeonKey or self.currentDungeonKey
    if not dKey then return false end
    local matchedKeys, spawnNote = self:MatchSlainBoss(dKey, rawBossName)
    if #matchedKeys == 0 then return false end

    local cdb = self:EnsureCharDB()
    local run = cdb.activeRun
    if type(run) ~= "table" or run.dungeonKey ~= dKey then
        run = self:StartOrResumeRun(dKey)
    end
    run.lastSeenInsideAt = time()

    local nowMono = (GetTime and GetTime()) or 0
    local nowWall = time()
    local changed = false

    for _, bossKey in ipairs(matchedKeys) do
        local statKey = MakeBossStatKey(dKey, bossKey)
        local lastMono = self._lastBossKillAt[statKey] or 0
        local alreadyCleared = (run.clearedBosses[bossKey] == true)
        local inDedupeLock = (lastMono > 0 and (nowMono - lastMono) < KILL_DEDUPE_WINDOW_SECS)

        if (not alreadyCleared) and (not inDedupeLock) then
            self._lastBossKillAt[statKey] = nowMono
            run.clearedBosses[bossKey] = true
            if spawnNote and bossKey == "ring_of_law" then
                run.spawnNotes = run.spawnNotes or {}
                run.spawnNotes[bossKey] = spawnNote
            end
            local bs = self:GetBossStats(dKey, bossKey, true)
            bs.attempts = (tonumber(bs.attempts) or 0) + 1
            bs.lastKillAt = nowWall
            changed = true
        elseif spawnNote and bossKey == "ring_of_law" then
            run.spawnNotes = run.spawnNotes or {}
            if not run.spawnNotes[bossKey] then
                run.spawnNotes[bossKey] = spawnNote
                changed = true
            end
        end
    end

    if changed then
        self:Refresh()
    end
    return changed
end

function DBT:MarkItemObtained(itemID, itemName, dungeonKeyOpt)
    local dKey = dungeonKeyOpt or self.currentDungeonKey or self.selectedDungeonKey
    local catalog = self:BuildDungeonCatalog()
    local matchedEntry = nil
    local targetID = tonumber(itemID)
    local normName = str_lower(Trim(tostring(itemName or "")))

    local function searchDungeon(d)
        if not d then return nil end
        for _, bRec in ipairs(d.bossOrder) do
            for _, it in ipairs(bRec.items) do
                if (targetID and targetID > 0 and it.itemID == targetID)
                    or (normName ~= "" and str_lower(it.name) == normName)
                then
                    return it
                end
            end
        end
        return nil
    end

    if dKey and catalog[dKey] then
        matchedEntry = searchDungeon(catalog[dKey])
    end
    if not matchedEntry then
        for _, d in pairs(catalog) do
            matchedEntry = searchDungeon(d)
            if matchedEntry then break end
        end
    end
    if not matchedEntry then return false end

    local iStat = self:GetItemStats(matchedEntry.itemID, matchedEntry.name, true)
    local bs = self:GetBossStats(matchedEntry.dungeonKey, matchedEntry.bossKey, false)
    local curAtt = (type(bs) == "table" and tonumber(bs.attempts)) or 0
    if curAtt <= 0 then curAtt = 1 end

    if not iStat.obtained then
        iStat.obtained = true
        iStat.obtainedAtAttempt = curAtt
        iStat.obtainedAt = time()
    elseif not iStat.obtainedAtAttempt then
        iStat.obtainedAtAttempt = curAtt
    end

    local cdb = self:EnsureCharDB()
    if type(cdb.activeRun) == "table" and cdb.activeRun.dungeonKey == matchedEntry.dungeonKey then
        cdb.activeRun.lootedItems = cdb.activeRun.lootedItems or {}
        cdb.activeRun.lootedItems[matchedEntry.itemKey] = true
    end

    self:Refresh()
    return true
end

-- Self-loot ONLY parser: strictly ignores other players' loot ("Bob receives loot:" etc.)!
function DBT:HandleSelfLootMessage(rawMsg)
    local msg = SafeStr(rawMsg)
    if not msg or msg == "" then return false end
    local low = str_lower(msg)
    local isSelfLoot = (str_find(low, "^you receive loot:") ~= nil)
        or (str_find(low, "^you receive item:") ~= nil)
        or (str_find(low, "^you won:") ~= nil)
        or (str_find(low, "^you create:") ~= nil)
    if not isSelfLoot then
        return false
    end
    local itemIDStr = str_match(msg, "|Hitem:(%d+):")
    local itemName = str_match(msg, "%[(.-)%]")
    if not itemIDStr and not itemName then return false end
    return self:MarkItemObtained(tonumber(itemIDStr), itemName, self.currentDungeonKey)
end

-- Sync owned items from bags/equipped (also catches delayed group-roll wins on BAG_UPDATE_DELAYED!)
function DBT:SyncOwnedItemsInActiveDungeon()
    local dKey = self.currentDungeonKey or self.selectedDungeonKey
    if not dKey then return false end
    local catalog = self:BuildDungeonCatalog()
    local d = catalog[dKey]
    if not d then return false end
    local SC = NS and NS.StatCapsUI
    local eqSet = (SC and type(SC.BuildEquippedItemSetPublic) == "function") and SC:BuildEquippedItemSetPublic() or {}
    local C = NS and NS.Compat
    local pName = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or nil
    local changed = false

    for _, bRec in ipairs(d.bossOrder) do
        for _, it in ipairs(bRec.items) do
            local isCol = false
            if SC and type(SC.IsBisItemCollectedPublic) == "function" then
                local okC, res = pcall(SC.IsBisItemCollectedPublic, SC, it.itemID, it.name, eqSet, pName)
                if okC and res then isCol = true end
            end
            if isCol then
                local st = self:GetItemStats(it.itemID, it.name, false)
                if not (type(st) == "table" and st.obtained) then
                    self:MarkItemObtained(it.itemID, it.name, dKey)
                    changed = true
                end
            end
        end
    end
    return changed
end

function DBT:ToggleBossClearedManual(dungeonKey, bossKey)
    if not dungeonKey or not bossKey then return end
    local cdb = self:EnsureCharDB()
    local run = cdb.activeRun
    if type(run) ~= "table" or run.dungeonKey ~= dungeonKey then
        run = self:StartOrResumeRun(dungeonKey)
    end
    run.clearedBosses = run.clearedBosses or {}
    local nowCleared = not (run.clearedBosses[bossKey] == true)
    run.clearedBosses[bossKey] = nowCleared
    if nowCleared then
        local bs = self:GetBossStats(dungeonKey, bossKey, true)
        if (tonumber(bs.attempts) or 0) <= 0 then
            bs.attempts = 1
            bs.lastKillAt = time()
        end
    end
    self:Refresh()
end

function DBT:AdjustBossAttempts(dungeonKey, bossKey, bossName, delta)
    if not dungeonKey or not bossKey then return end
    local bs = self:GetBossStats(dungeonKey, bossKey, true)
    local nextVal = math_max(0, (tonumber(bs.attempts) or 0) + (tonumber(delta) or 0))
    bs.attempts = nextVal
    if NS and NS.Print then
        NS:Print(str_format("Dungeon BiS Tracker: |cfff5a623%s|r attempts set to |cff00aeff%d|r.", tostring(bossName or bossKey), nextVal))
    end
    self:Refresh()
end

-- ERR-106: 100% Interface 16001-safe out-of-combat dead-boss corpse check for Classic mini-bosses,
-- rare spawns, BRD Ring of Law arena bosses, and Scholomance mini-bosses that may not fire BOSS_KILL.
local CORPSE_UNITS = { "target", "mouseover", "softinteract" }

function DBT:InspectDeadBossUnits(sourceTag)
    local dKey = self.currentDungeonKey
    if not dKey then return false end
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    if type(UnitExists) ~= "function" then return false end

    self._seenCorpseGUIDs = self._seenCorpseGUIDs or {}
    local cdb = self:EnsureCharDB()
    local run = cdb.activeRun
    if type(run) ~= "table" or run.dungeonKey ~= dKey then
        run = self:StartOrResumeRun(dKey)
    end
    run.clearedBosses = run.clearedBosses or {}
    run.seenSubBosses = run.seenSubBosses or {}

    local anyRecorded = false
    local subBossChanged = false

    for i = 1, #CORPSE_UNITS do
        local u = CORPSE_UNITS[i]
        if SafeUnitBool(UnitExists, u)
            and (not SafeUnitBool(UnitIsPlayer, u))
            and (SafeUnitBool(UnitIsDead, u) or SafeUnitBool(UnitIsDeadOrGhost, u))
        then
            local guid = SafeUnitStr(UnitGUID, u)
            local alreadySeenGUID = (guid ~= nil and guid ~= "" and self._seenCorpseGUIDs[guid] == true)
            if not alreadySeenGUID then
                local unitName = SafeUnitStr(UnitName, u)
                if unitName and unitName ~= "" then
                    local prevSubCount = 0
                    if dKey == "scholomance" then
                        for _ in pairs(run.seenSubBosses) do prevSubCount = prevSubCount + 1 end
                    end

                    local matchedKeys = self:MatchSlainBoss(dKey, unitName)

                    if dKey == "scholomance" then
                        local newSubCount = 0
                        for _ in pairs(run.seenSubBosses) do newSubCount = newSubCount + 1 end
                        if newSubCount > prevSubCount then
                            subBossChanged = true
                            if guid and guid ~= "" then
                                self._seenCorpseGUIDs[guid] = true
                            end
                        end
                    end

                    if #matchedKeys > 0 then
                        if guid and guid ~= "" then
                            self._seenCorpseGUIDs[guid] = true
                        end
                        -- Anti-double-count guard: never re-increment attempts from corpse target/mouseover/loot
                        -- if this bossKey is already cleared in the current activeRun!
                        local needsRecord = false
                        for kIdx = 1, #matchedKeys do
                            local bKey = matchedKeys[kIdx]
                            if run.clearedBosses[bKey] ~= true then
                                needsRecord = true
                                break
                            end
                        end
                        if needsRecord then
                            if self:RecordBossKill(dKey, unitName, sourceTag or "CORPSE_CHECK") then
                                anyRecorded = true
                            end
                        end
                    end
                end
            end
        end
    end

    if subBossChanged and (not anyRecorded) and self.frame and self.frame:IsShown() then
        self:Refresh()
    end
    return anyRecorded or subBossChanged
end

-- ============================================================================
-- Dynamic Event Frame (0.00 ms Idle Outside Tracked Instances)
-- ============================================================================

local evtFrame = CreateFrame("Frame")
local INSTANCE_ONLY_EVENTS = {
    "BOSS_KILL",
    "ENCOUNTER_END",
    "LOOT_OPENED",
    "LOOT_CLOSED",
    "CHAT_MSG_LOOT",
    "BAG_UPDATE_DELAYED",
    "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_TARGET_CHANGED",
    "UPDATE_MOUSEOVER_UNIT",
}

local function SafeReg(ev)
    if evtFrame and evtFrame.RegisterEvent then pcall(evtFrame.RegisterEvent, evtFrame, ev) end
end
local function SafeUnreg(ev)
    if evtFrame and evtFrame.UnregisterEvent then pcall(evtFrame.UnregisterEvent, evtFrame, ev) end
end

function DBT:SetInstanceEventsActive(active)
    local want = active == true
    if self.instanceEventsActive == want then return end
    self.instanceEventsActive = want
    for i = 1, #INSTANCE_ONLY_EVENTS do
        if want then SafeReg(INSTANCE_ONLY_EVENTS[i]) else SafeUnreg(INSTANCE_ONLY_EVENTS[i]) end
    end
end

function DBT:EvaluateInstanceState(allowAutoPop)
    local dKey = self:DetectCurrentDungeonKey()
    self.currentDungeonKey = dKey
    if not dKey then
        self:SetInstanceEventsActive(false)
        if self.frame and self.frame:IsShown() then
            self:Refresh()
        end
        return false
    end

    local catalog = self:BuildDungeonCatalog()
    local d = catalog[dKey]
    if not d or d.totalItems <= 0 then
        self:SetInstanceEventsActive(false)
        if self.frame and self.frame:IsShown() then
            self:Refresh()
        end
        return false
    end

    local run = self:StartOrResumeRun(dKey)
    self.selectedDungeonKey = dKey
    self:SetInstanceEventsActive(true)
    self:SyncOwnedItemsInActiveDungeon()

    -- Re-evaluate uncollected count after live bag/equip sync
    catalog = self:BuildDungeonCatalog()
    d = catalog[dKey]
    local hasUncollected = d and (d.obtainedItems < d.totalItems) or false

    if allowAutoPop then
        local enabled = (type(WOWEngineDB) ~= "table" or WOWEngineDB.dungeonBisPopupEnabled ~= false)
        local yieldDeath = (NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup()) and true or false
        if enabled and hasUncollected and (not run.dismissedByUser) and (not yieldDeath) then
            self:Show(dKey, true)
            return true
        end
    end

    if self.frame and self.frame:IsShown() then
        self:Refresh()
    end
    return true
end

-- ============================================================================
-- Popup UI: WOWEngineDungeonBisFrame (384px, ZERO Secure* Descendants!)
-- ============================================================================

local FRAME_W = 384
local MINIMIZED_H = 32
local HEADER_H = 32
local CTRL_H = 44
local FOOTER_H = 34
local BOSS_ROW_H = 24
local ITEM_ROW_H = 34

local function LockLine(fs)
    if not fs then return end
    if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
    if fs.SetNonSpaceWrap then pcall(fs.SetNonSpaceWrap, fs, false) end
    if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 1) end
end

local function SaveFramePos(f)
    if not f or not f.GetPoint then return end
    NS:EnsureDB()
    local pt, _, relPt, x, y = f:GetPoint(1)
    WOWEngineDB.dungeonBisPos = {
        point = pt or "TOPRIGHT",
        relPoint = relPt or pt or "TOPRIGHT",
        x = math_floor((x or -22) + 0.5),
        y = math_floor((y or -190) + 0.5),
    }
end

local function InsertItemLinkToChat(itemID, itemName)
    local link = nil
    if tonumber(itemID) and GetItemInfo then
        local ok, _, l = pcall(GetItemInfo, tonumber(itemID))
        if ok and type(l) == "string" and l ~= "" then link = l end
    end
    if not link then
        link = "[" .. tostring(itemName or "BiS Item") .. "]"
    end
    if type(ChatEdit_GetActiveWindow) == "function" then
        local ok, eb = pcall(ChatEdit_GetActiveWindow)
        if ok and eb and eb.Insert then
            pcall(eb.Insert, eb, link)
            return
        end
    end
    if type(ChatEdit_InsertLink) == "function" then
        local ok, ins = pcall(ChatEdit_InsertLink, link)
        if ok and ins then return end
    end
    if NS and NS.Print then NS:Print("BiS Link: " .. tostring(link)) end
end

function DBT:EnsureFrame()
    if self.frame then return self.frame end
    local tmpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineDungeonBisFrame", UIParent, tmpl)
    f:SetSize(FRAME_W, 340)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF)
        selfF:StopMovingOrSizing()
        SaveFramePos(selfF)
        if NS and type(NS.SyncSharedMatrixPosition) == "function" then
            NS:SyncSharedMatrixPosition(selfF)
        end
    end)
    if UISpecialFrames then
        tbl_insert(UISpecialFrames, "WOWEngineDungeonBisFrame")
    end

    local pos = (type(WOWEngineDB) == "table" and type(WOWEngineDB.dungeonBisPos) == "table") and WOWEngineDB.dungeonBisPos or nil
    f:ClearAllPoints()
    if pos then
        f:SetPoint(pos.point or "TOPRIGHT", UIParent, pos.relPoint or pos.point or "TOPRIGHT", tonumber(pos.x) or -22, tonumber(pos.y) or -190)
    else
        f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -22, -190)
    end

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

    -- Header Bar (32px)
    local hdrBg = f:CreateTexture(nil, "ARTWORK")
    hdrBg:SetPoint("TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", -4, -4)
    hdrBg:SetHeight(24)
    hdrBg:SetColorTexture(0.06, 0.16, 0.34, 0.95)
    f.hdrBg = hdrBg

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", -4, -5)
    closeBtn:SetScript("OnClick", function() DBT:DismissAndHide() end)
    f.closeBtn = closeBtn

    local minBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    minBtn:SetSize(20, 20)
    minBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
    minBtn:SetText("-")
    minBtn:SetScript("OnClick", function()
        DBT.minimized = not DBT.minimized
        DBT:Refresh()
    end)
    f.minBtn = minBtn

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", 10, -9)
    titleFS:SetPoint("RIGHT", minBtn, "LEFT", -6, 0)
    titleFS:SetJustifyH("LEFT")
    LockLine(titleFS)
    titleFS:SetText("|cff00aeffWOWEngine|r |cfff5a623Dungeon BiS|r")
    f.titleFS = titleFS

    -- Body Container (hidden cleanly when minimized to 384x32 bar)
    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 0, -HEADER_H)
    body:SetPoint("BOTTOMRIGHT", 0, 0)
    f.body = body

    -- Control Strip (44px): Row 1 (< [Dungeon Cycle] >) + Row 2 (Spec + Summary)
    local ctrl = CreateFrame("Frame", nil, body, tmpl)
    ctrl:SetPoint("TOPLEFT", 10, -2)
    ctrl:SetPoint("TOPRIGHT", -10, -2)
    ctrl:SetHeight(CTRL_H)
    if ctrl.SetBackdrop then
        pcall(function()
            ctrl:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            ctrl:SetBackdropColor(0.03, 0.08, 0.18, 0.92)
            ctrl:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.55)
        end)
    end
    f.ctrl = ctrl

    local prevDunBtn = CreateFrame("Button", nil, ctrl, "UIPanelButtonTemplate")
    prevDunBtn:SetSize(22, 20)
    prevDunBtn:SetPoint("TOPLEFT", 4, -3)
    prevDunBtn:SetText("<")
    prevDunBtn:SetScript("OnClick", function() DBT:CycleDungeon(-1) end)
    f.prevDunBtn = prevDunBtn

    local nextDunBtn = CreateFrame("Button", nil, ctrl, "UIPanelButtonTemplate")
    nextDunBtn:SetSize(22, 20)
    nextDunBtn:SetPoint("TOPRIGHT", -4, -3)
    nextDunBtn:SetText(">")
    nextDunBtn:SetScript("OnClick", function() DBT:CycleDungeon(1) end)
    f.nextDunBtn = nextDunBtn

    local dunCycleBtn = CreateFrame("Button", nil, ctrl, "UIPanelButtonTemplate")
    dunCycleBtn:SetHeight(20)
    dunCycleBtn:SetPoint("LEFT", prevDunBtn, "RIGHT", 4, 0)
    dunCycleBtn:SetPoint("RIGHT", nextDunBtn, "LEFT", -4, 0)
    dunCycleBtn:SetText("Dungeon")
    dunCycleBtn:SetScript("OnClick", function() DBT:CycleDungeon(1) end)
    f.dunCycleBtn = dunCycleBtn

    local specSummaryFS = ctrl:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specSummaryFS:SetPoint("BOTTOMLEFT", 6, 4)
    specSummaryFS:SetPoint("BOTTOMRIGHT", -6, 4)
    specSummaryFS:SetJustifyH("LEFT")
    LockLine(specSummaryFS)
    f.specSummaryFS = specSummaryFS

    -- Scroll List Container
    local listBox = CreateFrame("Frame", nil, body, tmpl)
    listBox:SetPoint("TOPLEFT", ctrl, "BOTTOMLEFT", 0, -4)
    listBox:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -10, FOOTER_H + 4)
    if listBox.SetBackdrop then
        pcall(function()
            listBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            listBox:SetBackdropColor(0.02, 0.06, 0.14, 0.90)
            listBox:SetBackdropBorderColor(0.20, 0.45, 0.70, 0.65)
        end)
    end
    f.listBox = listBox

    local scroll = CreateFrame("ScrollFrame", "WOWEngineDungeonBisScroll", listBox, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -24, 4)
    scroll:EnableMouseWheel(true)
    if scroll.SetClipsChildren then pcall(scroll.SetClipsChildren, scroll, true) end
    scroll:SetScript("OnMouseWheel", function(selfS, delta)
        local cur = selfS:GetVerticalScroll() or 0
        local maxR = (selfS.GetVerticalScrollRange and selfS:GetVerticalScrollRange()) or 0
        selfS:SetVerticalScroll(math_max(0, math_min(maxR, cur - (delta * 36))))
    end)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(332, 100)
    scroll:SetScrollChild(content)
    f.scroll = scroll
    f.content = content
    f.bossRows = {}
    f.itemRows = {}

    local emptyFS = listBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyFS:SetPoint("CENTER", 0, 0)
    emptyFS:SetWidth(310)
    emptyFS:SetJustifyH("CENTER")
    f.emptyFS = emptyFS

    -- Footer Bar: 4 non-overlapping buttons inside 384px (12..90 | 98..172 | 180..270 | 308..372)
    local resetBtn = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    resetBtn:SetSize(78, 22)
    resetBtn:SetPoint("BOTTOMLEFT", 12, 8)
    resetBtn:SetText("Reset Run")
    resetBtn:SetScript("OnClick", function()
        local shift = (IsShiftKeyDown and IsShiftKeyDown()) and true or false
        DBT:ResetCurrentRun(DBT.selectedDungeonKey, shift)
    end)
    resetBtn:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfB, "ANCHOR_TOP")
        GameTooltip:AddLine("Reset Run Checkmarks")
        GameTooltip:AddLine("Click: Clear current run boss checkmarks (keeps lifetime attempts).", 0.85, 0.92, 1.0, true)
        GameTooltip:AddLine("Shift-Click: Also reset lifetime attempts for this dungeon.", 1.0, 0.75, 0.25, true)
        GameTooltip:Show()
    end)
    resetBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.resetBtn = resetBtn

    local fullBisBtn = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    fullBisBtn:SetSize(74, 22)
    fullBisBtn:SetPoint("LEFT", resetBtn, "RIGHT", 8, 0)
    fullBisBtn:SetText("Full BiS")
    fullBisBtn:SetScript("OnClick", function()
        if NS.StatCapsUI and type(NS.StatCapsUI.ToggleFullBracketBis) == "function" then
            NS.StatCapsUI:ToggleFullBracketBis()
        end
    end)
    f.fullBisBtn = fullBisBtn

    local autoBtn = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    autoBtn:SetSize(90, 22)
    autoBtn:SetPoint("LEFT", fullBisBtn, "RIGHT", 8, 0)
    autoBtn:SetText("Auto: ON")
    autoBtn:SetScript("OnClick", function()
        NS:EnsureDB()
        WOWEngineDB.dungeonBisPopupEnabled = (WOWEngineDB.dungeonBisPopupEnabled == false)
        DBT:Refresh()
    end)
    f.autoBtn = autoBtn

    local footCloseBtn = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
    footCloseBtn:SetSize(64, 22)
    footCloseBtn:SetPoint("BOTTOMRIGHT", -12, 8)
    footCloseBtn:SetText("Close")
    footCloseBtn:SetScript("OnClick", function() DBT:DismissAndHide() end)
    f.footCloseBtn = footCloseBtn

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = hdrBg,
            headerHeight = 28,
            closeBtn = closeBtn,
            titleFS = titleFS,
            subPanels = { ctrl, listBox },
            onThemeChanged = function()
                if f:IsShown() then DBT:Refresh() end
            end,
        })
    end

    if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
        NS:AttachMatrixSwitcherButton(f, "dungeon_bis", {
            closeBtn = closeBtn, rightAnchor = minBtn, titleFS = titleFS, width = 104, height = 20, gap = 4, skipAutoPosOnShow = true,
        })
    end

    f:Hide()
    self.frame = f
    return f
end

function DBT:AcquireBossRow(idx)
    local f = self.frame
    local row = f.bossRows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, f.content)
    row:SetSize(330, BOSS_ROW_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0.08, 0.20, 0.38, 0.85)
    row.bg = bg
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetColorTexture(1, 1, 1, 0.08)

    row.attFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.attFS:SetPoint("RIGHT", -6, 0)
    row.attFS:SetWidth(84)
    row.attFS:SetJustifyH("RIGHT")
    LockLine(row.attFS)

    row.nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.nameFS:SetPoint("LEFT", 6, 0)
    row.nameFS:SetPoint("RIGHT", row.attFS, "LEFT", -6, 0)
    row.nameFS:SetJustifyH("LEFT")
    LockLine(row.nameFS)

    row:SetScript("OnClick", function(selfR, btn)
        if not selfR._dungeonKey or not selfR._bossKey then return end
        local shift = (IsShiftKeyDown and IsShiftKeyDown()) and true or false
        if btn == "RightButton" and shift then
            DBT:AdjustBossAttempts(selfR._dungeonKey, selfR._bossKey, selfR._bossName, 1)
        elseif btn == "LeftButton" and shift then
            DBT:AdjustBossAttempts(selfR._dungeonKey, selfR._bossKey, selfR._bossName, -1)
        else
            DBT:ToggleBossClearedManual(selfR._dungeonKey, selfR._bossKey)
        end
    end)
    row:SetScript("OnEnter", function(selfR)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfR, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|cfff5a623" .. tostring(selfR._bossName or "Boss") .. "|r")
        GameTooltip:AddLine("Click: Toggle Boss Cleared/Alive for this run (manual override).", 0.85, 0.92, 1.0, true)
        GameTooltip:AddLine("Shift-Right-Click: Attempts +1  |  Shift-Left-Click: Attempts -1", 0.70, 0.95, 0.75, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    f.bossRows[idx] = row
    return row
end

function DBT:AcquireItemRow(idx)
    local f = self.frame
    local row = f.itemRows[idx]
    if row then return row end
    row = CreateFrame("Button", nil, f.content)
    row:SetSize(330, ITEM_ROW_H)
    row:RegisterForClicks("LeftButtonUp")
    if row.SetClipsChildren then pcall(row.SetClipsChildren, row, true) end
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(1, 1, 1, (idx % 2 == 0) and 0.05 or 0.02)
    row.bg = bg
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetColorTexture(0, 0.68, 1.0, 0.10)

    local chk = CreateFrame("Button", nil, row)
    chk:SetSize(18, 18)
    chk:SetPoint("LEFT", 4, 0)
    chk.tex = chk:CreateTexture(nil, "ARTWORK")
    chk.tex:SetAllPoints(chk)
    chk.tex:SetTexture(TEX_NEEDED)
    chk:SetScript("OnClick", function()
        if row._item then
            DBT:ToggleBossClearedManual(row._item.dungeonKey, row._item.bossKey)
        end
    end)
    row.chk = chk

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", chk, "RIGHT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.statusFS:SetPoint("RIGHT", -4, 0)
    row.statusFS:SetWidth(96)
    row.statusFS:SetJustifyH("RIGHT")
    LockLine(row.statusFS)

    row.nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.nameFS:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1)
    row.nameFS:SetPoint("RIGHT", row.statusFS, "LEFT", -6, 0)
    row.nameFS:SetHeight(14)
    row.nameFS:SetJustifyH("LEFT")
    LockLine(row.nameFS)

    row.subFS = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.subFS:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, 1)
    row.subFS:SetPoint("RIGHT", row.statusFS, "LEFT", -6, 0)
    row.subFS:SetHeight(12)
    row.subFS:SetJustifyH("LEFT")
    LockLine(row.subFS)

    row:SetScript("OnClick", function(selfR)
        local it = selfR._item
        if not it then return end
        if IsShiftKeyDown and IsShiftKeyDown() then
            InsertItemLinkToChat(it.itemID, it.name)
        else
            DBT:ToggleBossClearedManual(it.dungeonKey, it.bossKey)
        end
    end)
    row:SetScript("OnEnter", function(selfR)
        local it = selfR._item
        if not it or not GameTooltip then return end
        local C = NS and NS.Compat
        local extraFn = function(tip)
            tip:AddLine(" ")
            tip:AddLine("|cff00aeffWOWEngine Dungeon BiS|r")
            tip:AddLine("Dungeon: " .. DBT:GetDungeonDisplayName(it.dungeonKey), 0.96, 0.65, 0.14)
            tip:AddLine("Boss: " .. tostring(it.bossName), 0.85, 0.92, 1.0)
            local bs = DBT:GetBossStats(it.dungeonKey, it.bossKey, false)
            local att = (type(bs) == "table" and tonumber(bs.attempts)) or 0
            tip:AddLine("Boss Attempts: " .. tostring(att), 0.70, 0.95, 0.75)
            tip:AddLine("Click: Toggle boss cleared  |  Shift-Click: Link item in chat", 0.65, 0.75, 0.85)
        end
        if C and type(C.ShowBlizzardItemTooltip) == "function" then
            pcall(C.ShowBlizzardItemTooltip, selfR, nil, it.itemID, "ANCHOR_RIGHT", extraFn)
        else
            GameTooltip:SetOwner(selfR, "ANCHOR_RIGHT")
            if it.itemID and GameTooltip.SetItemByID then
                pcall(GameTooltip.SetItemByID, GameTooltip, it.itemID)
            else
                GameTooltip:AddLine(tostring(it.name), 0, 0.68, 1)
            end
            extraFn(GameTooltip)
            GameTooltip:Show()
        end
        if (type(WOWEngineDB) ~= "table" or WOWEngineDB.dungeonBisCompareTooltip ~= false)
            and type(GameTooltip_ShowCompareItem) == "function"
        then
            pcall(GameTooltip_ShowCompareItem, GameTooltip)
        end
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end
        if ShoppingTooltip1 then pcall(ShoppingTooltip1.Hide, ShoppingTooltip1) end
        if ShoppingTooltip2 then pcall(ShoppingTooltip2.Hide, ShoppingTooltip2) end
    end)

    f.itemRows[idx] = row
    return row
end

function DBT:CycleDungeon(step)
    local _, orderedKeys = self:BuildDungeonCatalog()
    if #orderedKeys == 0 then return end
    local cur = self.selectedDungeonKey or orderedKeys[1]
    local curIdx = 1
    for i = 1, #orderedKeys do
        if orderedKeys[i] == cur then curIdx = i; break end
    end
    local nxt = ((curIdx - 1 + (step or 1)) % #orderedKeys) + 1
    self.selectedDungeonKey = orderedKeys[nxt]
    self:Refresh()
end

function DBT:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end

    local catalog, orderedKeys, specLabel = self:BuildDungeonCatalog()
    local dKey = self.selectedDungeonKey
    if (not dKey) or (not catalog[dKey]) then
        dKey = (self.currentDungeonKey and catalog[self.currentDungeonKey]) and self.currentDungeonKey or orderedKeys[1]
        self.selectedDungeonKey = dKey
    end

    local d = dKey and catalog[dKey] or nil
    local cdb = self:EnsureCharDB()
    local run = (type(cdb.activeRun) == "table" and cdb.activeRun.dungeonKey == dKey) and cdb.activeRun or nil

    local clearedBossesCount = 0
    local totalBosses = d and #d.bossOrder or 0
    if d and run and type(run.clearedBosses) == "table" then
        for _, bRec in ipairs(d.bossOrder) do
            if run.clearedBosses[bRec.bossKey] then
                clearedBossesCount = clearedBossesCount + 1
            end
        end
    end

    local gotCount = d and d.obtainedItems or 0
    local totItems = d and d.totalItems or 0

    f.minBtn:SetText(self.minimized and "+" or "-")
    if self.minimized then
        f.body:Hide()
        f:SetSize(FRAME_W, MINIMIZED_H)
        if d then
            f.titleFS:SetText(str_format("|cff00aeffDungeon BiS|r | %s: %d/%d Bosses | %d/%d Got",
                tostring(d.short), clearedBossesCount, totalBosses, gotCount, totItems))
        else
            f.titleFS:SetText("|cff00aeffDungeon BiS|r | No Dungeon BiS Tracked")
        end
        return
    end

    f.body:Show()
    f.titleFS:SetText("|cff00aeffWOWEngine|r |cfff5a623Dungeon BiS Boss & Attempts|r")

    local autoOn = (type(WOWEngineDB) ~= "table" or WOWEngineDB.dungeonBisPopupEnabled ~= false)
    f.autoBtn:SetText(autoOn and "|cff4cff88Auto: ON|r" or "|cff9bb3ccAuto: OFF|r")

    for i = 1, #f.bossRows do f.bossRows[i]:Hide() end
    for i = 1, #f.itemRows do f.itemRows[i]:Hide() end

    if not d then
        f.dunCycleBtn:SetText("No Dungeon BiS")
        f.specSummaryFS:SetText(str_format("|cff00aeff%s|r | Bosses: 0/0 | BiS: 0/0 Got", TruncateText(specLabel, 22)))
        f.emptyFS:SetText("No dungeon BiS drops for this spec/bracket.")
        f.emptyFS:Show()
        f:SetSize(FRAME_W, 250)
        return
    end

    f.emptyFS:Hide()
    local isAutoInst = (self.currentDungeonKey == dKey)
    f.dunCycleBtn:SetText((isAutoInst and "Auto: " or "") .. tostring(d.name))
    f.specSummaryFS:SetText(str_format("|cff00aeff%s|r | Bosses: %d/%d Cleared | BiS: %d/%d Got",
        TruncateText(specLabel, 18), clearedBossesCount, totalBosses, gotCount, totItems))

    local yOff = 0
    local bIdx = 0
    local iIdx = 0

    for _, bRec in ipairs(d.bossOrder) do
        bIdx = bIdx + 1
        local bRow = self:AcquireBossRow(bIdx)
        bRow._dungeonKey = dKey
        bRow._bossKey = bRec.bossKey
        bRow._bossName = bRec.bossName
        bRow:ClearAllPoints()
        bRow:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -yOff)

        local isCleared = (run and type(run.clearedBosses) == "table" and run.clearedBosses[bRec.bossKey] == true) and true or false
        local bs = self:GetBossStats(dKey, bRec.bossKey, false)
        local attempts = (type(bs) == "table" and tonumber(bs.attempts)) or 0
        local stateTag = isCleared and "|cff4cff88[Cleared]|r" or "|cfff5a623[Alive]|r"
        bRow.nameFS:SetText("|cfff5a623" .. TruncateText(bRec.bossName, 24) .. "|r " .. stateTag)
        bRow.attFS:SetText("|cff88ccffAttempts: " .. tostring(attempts) .. "|r")
        bRow:Show()
        yOff = yOff + BOSS_ROW_H + 2

        local spawnNote = (run and type(run.spawnNotes) == "table") and run.spawnNotes[bRec.bossKey] or nil

        for _, it in ipairs(bRec.items) do
            iIdx = iIdx + 1
            local iRow = self:AcquireItemRow(iIdx)
            iRow._item = it
            iRow:ClearAllPoints()
            iRow:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -yOff)

            local tex = it.icon
            if (not tex) and it.itemID and GetItemIcon then
                local okIc, ic = pcall(GetItemIcon, it.itemID)
                if okIc and ic then tex = ic end
            end
            iRow.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")

            local qHex = QUALITY_HEX[it.q or 3] or "0070dd"
            iRow.nameFS:SetText("|cff" .. qHex .. TruncateText(it.name, 26) .. "|r")
            local subNote = (it.note and it.note ~= "") and ("[" .. tostring(it.slot) .. "] - " .. tostring(it.note)) or ("[" .. tostring(it.slot) .. "]")
            iRow.subFS:SetText(TruncateText(subNote, 32))

            local iStat = self:GetItemStats(it.itemID, it.name, false)
            local gotAtt = (type(iStat) == "table" and tonumber(iStat.obtainedAtAttempt)) or attempts
            if it.obtained then
                iRow.chk.tex:SetTexture(TEX_GOT_IT)
                local badge = (gotAtt and gotAtt > 0) and ("|cff4cff88GOT IT (#" .. tostring(gotAtt) .. ")|r") or "|cff4cff88GOT IT|r"
                iRow.statusFS:SetText(badge)
            elseif isCleared then
                iRow.chk.tex:SetTexture(TEX_MISSED)
                if spawnNote and spawnNote ~= "" then
                    iRow.statusFS:SetText("|cffff6b6bMISSED (" .. TruncateText(spawnNote, 9) .. ")|r")
                else
                    iRow.statusFS:SetText("|cffff6b6bMISSED (#" .. tostring(math_max(1, attempts)) .. ")|r")
                end
            else
                iRow.chk.tex:SetTexture(TEX_NEEDED)
                if attempts > 0 then
                    iRow.statusFS:SetText("|cfff5a623NEEDED (" .. tostring(attempts) .. ")|r")
                else
                    iRow.statusFS:SetText("|cfff5a623NEEDED|r")
                end
            end

            iRow:Show()
            yOff = yOff + ITEM_ROW_H + 2
        end
    end

    f.content:SetHeight(math_max(40, yOff))
    local desiredH = math_max(250, math_min(430, HEADER_H + CTRL_H + FOOTER_H + yOff + 24))
    f:SetSize(FRAME_W, desiredH)
end

function DBT:Show(dungeonKeyOpt, isAutoPop)
    if not isAutoPop and NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("dungeonbis")
    end
    local f = self:EnsureFrame()
    if dungeonKeyOpt then
        self.selectedDungeonKey = dungeonKeyOpt
    elseif not self.selectedDungeonKey and self.currentDungeonKey then
        self.selectedDungeonKey = self.currentDungeonKey
    end
    if not isAutoPop and NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(f)
    end
    f:Show()
    if f.Raise then f:Raise() end
    self:Refresh()
end

function DBT:Open(dungeonKeyOpt)
    self.minimized = false
    self:Show(dungeonKeyOpt or self.currentDungeonKey or self.selectedDungeonKey, false)
end

function DBT:DismissAndHide()
    local cdb = self:EnsureCharDB()
    if self.currentDungeonKey and type(cdb.activeRun) == "table" and cdb.activeRun.dungeonKey == self.currentDungeonKey then
        cdb.activeRun.dismissedByUser = true
    end
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
    end
end

function DBT:Toggle()
    local f = self:EnsureFrame()
    if f:IsShown() then
        self:DismissAndHide()
    else
        self:Show(self.currentDungeonKey or self.selectedDungeonKey)
    end
end

function DBT:HandleSlash(argStr)
    local sub = str_lower(Trim(argStr or ""))
    if sub == "" or sub == "toggle" then
        self:Toggle()
    elseif sub == "on" then
        NS:EnsureDB()
        WOWEngineDB.dungeonBisPopupEnabled = true
        if NS.Print then NS:Print("Dungeon BiS Auto-Popup: |cff4cff88ON|r.") end
        self:EvaluateInstanceState(true)
        self:Refresh()
    elseif sub == "off" then
        NS:EnsureDB()
        WOWEngineDB.dungeonBisPopupEnabled = false
        if NS.Print then NS:Print("Dungeon BiS Auto-Popup: |cffff6b6bOFF|r (use /he dungeon to open manually).") end
        self:Refresh()
    elseif sub == "reset" then
        self:ResetCurrentRun(self.selectedDungeonKey or self.currentDungeonKey, false)
    elseif sub == "min" or sub == "minimize" then
        self.minimized = not self.minimized
        self:Show(self.currentDungeonKey or self.selectedDungeonKey)
    else
        self:Toggle()
    end
end

-- ============================================================================
-- Always-On Lifecycle Events + hooksecurefunc("ResetInstances")
-- ============================================================================

SafeReg("PLAYER_LOGIN")
SafeReg("PLAYER_ENTERING_WORLD")
SafeReg("ZONE_CHANGED_NEW_AREA")
SafeReg("CHAT_MSG_SYSTEM")

evtFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5)
    if event == "PLAYER_LOGIN" then
        DBT:EnsureCharDB()
        if (not DBT._resetHooked) and type(hooksecurefunc) == "function" and type(_G.ResetInstances) == "function" then
            DBT._resetHooked = true
            pcall(hooksecurefunc, "ResetInstances", function()
                DBT:MarkInstancesReset()
            end)
        end
        DBT:EvaluateInstanceState(true)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        DBT:EvaluateInstanceState(true)
    elseif event == "CHAT_MSG_SYSTEM" then
        local msg = SafeStr(arg1)
        if msg and str_find(str_lower(msg), "has been reset", 1, true) then
            DBT:MarkInstancesReset()
        end
    elseif event == "BOSS_KILL" then
        local bossName = SafeStr(arg2)
        if bossName and bossName ~= "" then
            DBT:RecordBossKill(DBT.currentDungeonKey, bossName, "BOSS_KILL")
        end
    elseif event == "ENCOUNTER_END" then
        local encName = SafeStr(arg2)
        local success = SafeNum(arg5)
        if success == 1 and encName and encName ~= "" then
            DBT:RecordBossKill(DBT.currentDungeonKey, encName, "ENCOUNTER_END")
        end
    elseif event == "LOOT_OPENED" or event == "LOOT_CLOSED" then
        DBT:InspectDeadBossUnits(event)
        if DBT:SyncOwnedItemsInActiveDungeon() and DBT.frame and DBT.frame:IsShown() then
            DBT:Refresh()
        end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
        DBT:InspectDeadBossUnits(event)
    elseif event == "CHAT_MSG_LOOT" then
        DBT:HandleSelfLootMessage(arg1)
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
        if DBT:SyncOwnedItemsInActiveDungeon() and DBT.frame and DBT.frame:IsShown() then
            DBT:Refresh()
        end
    end
end)
