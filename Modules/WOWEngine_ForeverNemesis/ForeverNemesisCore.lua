local addonName, NS = ...
-- ============================================================================
-- ForeverNemesisCore.lua -- PvP Kill Ledger, Revenge Tracker & 6-Layer
-- NPCScan-Style 3D Character Auto-Scanner
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
--   * Subsystem A: Passive Hostile Player Intelligence & Live Character Stats
--   * Subsystem B: C_DeathRecap + 12s Hostile Engagement PvP Death Attribution
--                  & Honorable-Kill / Corpse Revenge Counter
--   * Subsystem C: 6-Layer Event-Driven Character Auto-Scanner (0.00 ms when OFF)
-- 100% Interface 16001 Compliant | Zero Restricted Combat-Log Hooks
-- 100% Free Forever (MIT) | 100% Blizzard TOS-Compliant | Zero Global Leaks
-- ============================================================================

local pairs, ipairs, type, tostring, tonumber, pcall, select = pairs, ipairs, type, tostring, tonumber, pcall, select
local time, GetTime = time, GetTime
local str_lower, str_upper, str_find, str_sub, str_gsub, str_match, str_format =
    string.lower, string.upper, string.find, string.sub, string.gsub, string.match, string.format
local math_floor, math_max, math_min = math.floor, math.max, math.min
local tbl_insert, tbl_remove, tbl_sort, tbl_concat = table.insert, table.remove, table.sort, table.concat

-- Universal zero-conflict Standalone <-> WOWEngine single-instance guard
_G.WOWEngineModules = _G.WOWEngineModules or {}
local isWOWEngineHost = (type(NS) == "table" and (NS.Brand == "IllusoryBias" or type(NS.RegisterSuiteModule) == "function"))
local existingMod = _G.WOWEngineModules["ForeverNemesis"]
if (_G.ForeverNemesisLoaded and type(_G.ForeverNemesis) == "table")
    or (type(existingMod) == "table" and type(existingMod.api) == "table")
then
    local liveAPI = (type(_G.ForeverNemesis) == "table" and _G.ForeverNemesis) or existingMod.api
    if type(NS) == "table" and type(liveAPI) == "table" then
        NS.ForeverNemesis = liveAPI
        if liveAPI.AttachWOWEngine then
            pcall(liveAPI.AttachWOWEngine, liveAPI, NS)
        end
    end
    return
end

local FN = {}
FN.VERSION = "1.0.1.02"
FN.ADDON_NAME = addonName or "ForeverNemesis"
FN.IS_WOWENGINE_HOST = isWOWEngineHost
FN.PREFIX = "FNEM"
FN.RADAR_TICK_INTERVAL = 0.45

-- Pre-allocated zero-GC unit token tables for 0.45s hands-free multi-token & *target radar sweep
local NAMEPLATE_TOKENS = {}
local NAMEPLATE_TARGET_TOKENS = {}
local RAID_TOKENS = {}
local RAID_TARGET_TOKENS = {}
local PARTY_TOKENS = {}
local PARTY_TARGET_TOKENS = {}
local ARENA_TOKENS = {}
local ARENA_TARGET_TOKENS = {}
for i = 1, 40 do
    NAMEPLATE_TOKENS[i] = "nameplate" .. i
    NAMEPLATE_TARGET_TOKENS[i] = "nameplate" .. i .. "target"
    RAID_TOKENS[i] = "raid" .. i
    RAID_TARGET_TOKENS[i] = "raid" .. i .. "target"
end
for i = 1, 4 do
    PARTY_TOKENS[i] = "party" .. i
    PARTY_TARGET_TOKENS[i] = "party" .. i .. "target"
end
for i = 1, 5 do
    ARENA_TOKENS[i] = "arena" .. i
    ARENA_TARGET_TOKENS[i] = "arena" .. i .. "target"
end

FN.SOUND_PRESETS = {
    { id = 8959,  label = "Raid Warning" },
    { id = 8174,  label = "PvP Flag" },
    { id = 8960,  label = "Ready Check" },
    { id = 11466, label = "Drum" },
}

FN.COOLDOWN_PRESETS = { 20, 45, 90, 180 }

FN.CLASS_LOCALIZED_NAMES = {
    WARRIOR     = "Warrior",
    PALADIN     = "Paladin",
    HUNTER      = "Hunter",
    ROGUE       = "Rogue",
    PRIEST      = "Priest",
    DEATHKNIGHT = "Death Knight",
    SHAMAN      = "Shaman",
    MAGE        = "Mage",
    WARLOCK     = "Warlock",
    MONK        = "Monk",
    DRUID       = "Druid",
    DEMONHUNTER = "Demon Hunter",
}

-- ERR-110: Deterministic WoW: Forever 1.60.1 class-exclusive spell fallback
-- Used ONLY when UnitClass / GetPlayerInfoByGUID is unavailable (e.g. post-BG saved records).
FN.INFERRABLE_SPELL_CLASS = {
    -- Hunter
    ["auto shot"]              = "HUNTER",
    ["serpent sting"]          = "HUNTER",
    ["arcane shot"]            = "HUNTER",
    ["aimed shot"]             = "HUNTER",
    ["multi-shot"]             = "HUNTER",
    ["concussive shot"]        = "HUNTER",
    ["viper sting"]            = "HUNTER",
    ["scorpid sting"]          = "HUNTER",
    ["wyvern sting"]           = "HUNTER",
    ["tranquilizing shot"]     = "HUNTER",
    ["scatter shot"]           = "HUNTER",
    ["raptor strike"]          = "HUNTER",
    ["mongoose bite"]          = "HUNTER",
    ["wing clip"]              = "HUNTER",
    ["counterattack"]          = "HUNTER",
    ["hunter's mark"]          = "HUNTER",
    ["volley"]                 = "HUNTER",
    ["explosive trap"]         = "HUNTER",
    ["explosive trap effect"]  = "HUNTER",
    ["immolation trap"]        = "HUNTER",
    ["immolation trap effect"] = "HUNTER",
    -- Warlock
    ["shadow bolt"]            = "WARLOCK",
    ["corruption"]             = "WARLOCK",
    ["immolate"]               = "WARLOCK",
    ["curse of agony"]         = "WARLOCK",
    ["curse of doom"]          = "WARLOCK",
    ["siphon life"]            = "WARLOCK",
    ["drain life"]             = "WARLOCK",
    ["drain soul"]             = "WARLOCK",
    ["searing pain"]           = "WARLOCK",
    ["soul fire"]              = "WARLOCK",
    ["shadowburn"]             = "WARLOCK",
    ["conflagrate"]            = "WARLOCK",
    ["death coil"]             = "WARLOCK",
    ["hellfire"]               = "WARLOCK",
    ["hellfire effect"]        = "WARLOCK",
    ["rain of fire"]           = "WARLOCK",
    -- Mage
    ["frostbolt"]              = "MAGE",
    ["fireball"]               = "MAGE",
    ["pyroblast"]              = "MAGE",
    ["arcane missiles"]        = "MAGE",
    ["arcane explosion"]       = "MAGE",
    ["fire blast"]             = "MAGE",
    ["cone of cold"]           = "MAGE",
    ["frost nova"]             = "MAGE",
    ["scorch"]                 = "MAGE",
    ["blast wave"]             = "MAGE",
    ["blizzard"]               = "MAGE",
    ["flamestrike"]            = "MAGE",
    -- Rogue
    ["sinister strike"]        = "ROGUE",
    ["backstab"]               = "ROGUE",
    ["eviscerate"]             = "ROGUE",
    ["ambush"]                 = "ROGUE",
    ["cheap shot"]             = "ROGUE",
    ["kidney shot"]            = "ROGUE",
    ["garrote"]                = "ROGUE",
    ["rupture"]                = "ROGUE",
    ["hemorrhage"]             = "ROGUE",
    ["ghostly strike"]         = "ROGUE",
    ["gouge"]                  = "ROGUE",
    ["deadly poison"]          = "ROGUE",
    ["instant poison"]         = "ROGUE",
    ["wound poison"]           = "ROGUE",
    -- Warrior
    ["mortal strike"]          = "WARRIOR",
    ["bloodthirst"]            = "WARRIOR",
    ["heroic strike"]          = "WARRIOR",
    ["execute"]                = "WARRIOR",
    ["overpower"]              = "WARRIOR",
    ["whirlwind"]              = "WARRIOR",
    ["hamstring"]              = "WARRIOR",
    ["rend"]                   = "WARRIOR",
    ["revenge"]                = "WARRIOR",
    ["shield slam"]            = "WARRIOR",
    ["cleave"]                 = "WARRIOR",
    ["slam"]                   = "WARRIOR",
    ["intercept"]              = "WARRIOR",
    ["charge"]                 = "WARRIOR",
    ["thunder clap"]           = "WARRIOR",
    -- Priest
    ["mind blast"]             = "PRIEST",
    ["shadow word: pain"]      = "PRIEST",
    ["mind flay"]              = "PRIEST",
    ["smite"]                  = "PRIEST",
    ["holy fire"]              = "PRIEST",
    ["holy nova"]              = "PRIEST",
    ["mana burn"]              = "PRIEST",
    ["devouring plague"]       = "PRIEST",
    ["starshards"]             = "PRIEST",
    ["touch of weakness"]      = "PRIEST",
    -- Shaman
    ["earth shock"]            = "SHAMAN",
    ["flame shock"]            = "SHAMAN",
    ["frost shock"]            = "SHAMAN",
    ["chain lightning"]        = "SHAMAN",
    ["lightning bolt"]         = "SHAMAN",
    ["stormstrike"]            = "SHAMAN",
    ["searing totem"]          = "SHAMAN",
    ["magma totem"]            = "SHAMAN",
    ["fire nova totem"]        = "SHAMAN",
    ["windfury attack"]        = "SHAMAN",
    -- Paladin
    ["hammer of wrath"]        = "PALADIN",
    ["consecration"]           = "PALADIN",
    ["judgement"]              = "PALADIN",
    ["judgement of command"]   = "PALADIN",
    ["judgement of righteousness"] = "PALADIN",
    ["judgement of blood"]     = "PALADIN",
    ["holy shock"]             = "PALADIN",
    ["exorcism"]               = "PALADIN",
    ["hammer of justice"]      = "PALADIN",
    ["holy shield"]            = "PALADIN",
    ["seal of command"]        = "PALADIN",
    ["seal of righteousness"]  = "PALADIN",
    -- Druid
    ["wrath"]                  = "DRUID",
    ["starfire"]               = "DRUID",
    ["moonfire"]               = "DRUID",
    ["insect swarm"]           = "DRUID",
    ["entangling roots"]       = "DRUID",
    ["feral charge"]           = "DRUID",
    ["shred"]                  = "DRUID",
    ["rake"]                   = "DRUID",
    ["rip"]                    = "DRUID",
    ["ferocious bite"]         = "DRUID",
    ["ravage"]                 = "DRUID",
    ["pounce"]                 = "DRUID",
    ["maul"]                   = "DRUID",
    ["swipe"]                  = "DRUID",
    ["claw"]                   = "DRUID",
}

FN.FOREVER_PVP_TITLES = {
    "Grand Marshal", "Field Marshal", "Lieutenant Commander", "Knight-Champion",
    "Knight-Captain", "Knight-Lieutenant", "Sergeant Major", "Master Sergeant",
    "Marshal", "Commander", "Knight", "Sergeant", "Corporal", "Private",
    "High Warlord", "Lieutenant General", "First Sergeant", "Senior Sergeant",
    "Blood Guard", "Stone Guard", "Warlord", "General", "Champion", "Centurion",
    "Legionnaire", "Grunt", "Scout",
}

FN.CLASS_COLORS = {
    WARRIOR     = "c79c6e",
    PALADIN     = "f58cba",
    HUNTER      = "abd473",
    ROGUE       = "fff569",
    PRIEST      = "ffffff",
    DEATHKNIGHT = "c41f3b",
    SHAMAN      = "0070de",
    MAGE        = "40c7eb",
    WARLOCK     = "8787ed",
    MONK        = "00ff96",
    DRUID       = "ff7d0a",
    DEMONHUNTER = "a330c9",
}

FN.POWER_NAMES = {
    [0] = "Mana",
    [1] = "Rage",
    [2] = "Focus",
    [3] = "Energy",
}

-- Runtime state (strictly in-memory; bounded)
FN.wowEngineNS = isWOWEngineHost and NS or nil
FN.intelCache = {}        -- [shortKey] = latest pulled live character stats
FN.intelByGUID = {}       -- [guid] = shortKey
FN.recentHostiles = {}    -- [shortKey] = hostile engagement entry (pruned > 90s, cap 60)
FN.activeWatchIndex = {}  -- [shortKey] = watchlist entry (O(1) lookup for enabled targets)
FN.activeWatchCount = 0
FN.lastAlertByKey = {}    -- [shortKey] = GetTime()
FN.lastRevengeByKey = {}  -- [shortKey] = GetTime() (60s dedupe)
FN.lastRelayByKey = {}    -- [shortKey] = GetTime()
FN.bgAnnouncedByKey = {}  -- [shortKey] = per-BG-instance early-warning dedupe key
FN._bgInstanceSeq = 0
FN._radarTicker = nil     -- 0.45s C_Timer.NewTicker (strictly nil / 0.00 ms when OFF or 0 targets)
FN._pendingSoftEnemyCVar = nil
FN._shownNameplateOffTip = false
FN._loginReady = false
FN.currentAlertKey = nil
FN.currentAlertUnit = nil
FN.selectedDossierKey = nil
FN._deathSeq = 0
FN._lastDeathMono = -999
FN._pendingDeaths = {}
FN.uiListeners = {}

-- ============================================================================
-- Interface 16001 (12.0 Engine) Secret-Value Safe Wrappers
-- ============================================================================

local function IsSecretVal(v)
    if v == nil then return false end
    if type(issecretvalue) == "function" then
        local ok, res = pcall(issecretvalue, v)
        if ok and res then return true end
    end
    local weCompat = (type(NS) == "table" and NS.Compat) or (type(_G.WOWEngine) == "table" and _G.WOWEngine.Compat)
    if type(weCompat) == "table" and type(weCompat.IsSecret) == "function" then
        local okC, resC = pcall(weCompat.IsSecret, v)
        if okC and resC then return true end
    end
    return false
end

function FN:IsSecret(v)
    return IsSecretVal(v)
end

local function SafeVal(v)
    if v == nil or IsSecretVal(v) then return nil end
    return v
end

local function SafeStrVal(v)
    if v == nil or IsSecretVal(v) or type(v) ~= "string" then return "" end
    return v
end

local function SafeStr(fn, ...)
    if type(fn) ~= "function" then return "" end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) or type(v) ~= "string" then return "" end
    return v
end

local function SafePairStr(fn, ...)
    if type(fn) ~= "function" then return "", "" end
    local ok, a, b = pcall(fn, ...)
    if not ok then return "", "" end
    local sa = (not IsSecretVal(a) and type(a) == "string") and a or ""
    local sb = (not IsSecretVal(b) and type(b) == "string") and b or ""
    return sa, sb
end

local function SafeNum(val)
    if val == nil or IsSecretVal(val) then return nil end
    local ok, n = pcall(function()
        local x = tonumber(val)
        if x and x == x then return x end
        return nil
    end)
    return ok and n or nil
end

local function SafeCallNum(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return SafeNum(v)
end

local function SafeBool(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) then return false end
    return v and true or false
end

local function SafeGetCVar(name)
    if C_CVar and type(C_CVar.GetCVar) == "function" then
        local s = SafeStr(C_CVar.GetCVar, name)
        if s ~= "" then return s end
    end
    if type(GetCVar) == "function" then
        local s = SafeStr(GetCVar, name)
        if s ~= "" then return s end
    end
    if C_CVar and type(C_CVar.GetCVarBool) == "function" then
        local ok, b = pcall(C_CVar.GetCVarBool, name)
        if ok and not IsSecretVal(b) and type(b) == "boolean" then
            return b and "1" or "0"
        end
    end
    if type(GetCVarBool) == "function" then
        local ok, b = pcall(GetCVarBool, name)
        if ok and not IsSecretVal(b) and type(b) == "boolean" then
            return b and "1" or "0"
        end
    end
    return ""
end

local function SafeSetCVar(name, value)
    if C_CVar and type(C_CVar.SetCVar) == "function" then
        local ok = pcall(C_CVar.SetCVar, name, tostring(value))
        if ok then return true end
    end
    if type(SetCVar) == "function" then
        local ok = pcall(SetCVar, name, tostring(value))
        if ok then return true end
    end
    return false
end

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

local function TrimStr(s)
    if type(s) ~= "string" then return "" end
    return str_gsub(str_gsub(s, "^%s+", ""), "%s+$", "")
end

-- ERR-111: Filter out frame-0 uncached nameplate/unit names ("Unknown", UNKNOWNOBJECT, UKNOWNBEING)
local function IsUnknownUnitName(nm)
    if type(nm) ~= "string" or nm == "" then return true end
    local low = str_lower(TrimStr(nm))
    if low == "" or low == "unknown" then return true end
    local unkObj = SafeStrVal(_G.UNKNOWNOBJECT)
    if unkObj ~= "" and low == str_lower(TrimStr(unkObj)) then return true end
    local unkBeing = SafeStrVal(_G.UKNOWNBEING)
    if unkBeing ~= "" and low == str_lower(TrimStr(unkBeing)) then return true end
    return false
end

local function ContainsWordBoundaryPhrase(haystackLow, needleLow)
    if type(haystackLow) ~= "string" or type(needleLow) ~= "string" then return false end
    if haystackLow == "" or needleLow == "" then return false end
    local startIdx = 1
    local nLen = #needleLow
    local hLen = #haystackLow
    while startIdx <= hLen do
        local s, e = str_find(haystackLow, needleLow, startIdx, true)
        if not s then return false end
        local prevCh = (s > 1) and str_sub(haystackLow, s - 1, s - 1) or ""
        local nextCh = (e < hLen) and str_sub(haystackLow, e + 1, e + 1) or ""
        local prevIsWord = (prevCh ~= "" and str_match(prevCh, "[%w]") ~= nil)
        local nextIsWord = (nextCh ~= "" and str_match(nextCh, "[%w]") ~= nil)
        if (not prevIsWord) and (not nextIsWord) then
            return true
        end
        startIdx = s + 1
    end
    return false
end

local function CapitalizeWord(word)
    if type(word) ~= "string" or word == "" then return "" end
    local first = str_upper(str_sub(word, 1, 1))
    local rest = str_sub(word, 2)
    if rest == str_upper(rest) or rest == str_lower(rest) then
        rest = str_lower(rest)
    end
    return first .. rest
end

local function CapitalizeName(fullName)
    if type(fullName) ~= "string" or fullName == "" then return "" end
    local collapsed = TrimStr(str_gsub(fullName, "%s+", " "))
    if collapsed == "" then return "" end
    local parts = {}
    for tok in string.gmatch(collapsed, "%S+") do
        parts[#parts + 1] = CapitalizeWord(tok)
    end
    return tbl_concat(parts, " ")
end

local function NormRealmToken(s)
    if type(s) ~= "string" or s == "" then return "" end
    return str_lower(str_gsub(s, "[%s%-']", ""))
end

function FN:IsKnownServerRealm(candidate)
    local norm = NormRealmToken(SafeStrVal(candidate))
    if norm == "" or #norm < 2 or tonumber(norm) ~= nil then
        return false
    end
    if norm == "forever" or norm == "wowforever" then
        return true
    end
    if type(GetRealmName) == "function" then
        local liveR = NormRealmToken(SafeStr(GetRealmName))
        if liveR ~= "" and #liveR >= 2 and tonumber(liveR) == nil and norm == liveR then
            return true
        end
    end
    if type(GetNormalizedRealmName) == "function" then
        local normR = NormRealmToken(SafeStr(GetNormalizedRealmName))
        if normR ~= "" and #normR >= 2 and tonumber(normR) == nil and norm == normR then
            return true
        end
    end
    return false
end

-- ERR-110: Preserve spaces in WoW: Forever 1.60.1 two-part character names
-- ("Sarrid Backwood", "Illusorybias Lockherbmine"). Never turn surnames into fake "-Realm"
-- suffixes, and heal C++ UnitFullName / DeathRecap "First-Surname" splits when the suffix
-- is not the player's server realm.
function FN:StripRealmPreserveSpaces(rawName, rawRealm)
    local nm = TrimStr(SafeStrVal(rawName))
    local rl = TrimStr(SafeStrVal(rawRealm))
    if nm == "" then return "", "" end

    nm = str_gsub(nm, "|c%x%x%x%x%x%x%x%x", "")
    nm = str_gsub(nm, "|r", "")
    nm = str_gsub(nm, "^%[", "")
    nm = str_gsub(nm, "%]$", "")
    nm = TrimStr(str_gsub(nm, "%s+", " "))
    if nm == "" then return "", "" end

    local dashPos = str_find(nm, "-", 1, true)
    if dashPos and dashPos > 1 then
        local leftPart = TrimStr(str_sub(nm, 1, dashPos - 1))
        local rightPart = TrimStr(str_sub(nm, dashPos + 1))
        if leftPart ~= "" then
            if rightPart ~= "" and self:IsKnownServerRealm(rightPart) then
                nm = leftPart
            elseif rightPart ~= "" then
                -- Forever 1.60.1 single megarealm: non-realm suffix is the character's surname!
                nm = leftPart .. " " .. rightPart
            else
                nm = leftPart
            end
        end
    end

    if rl ~= "" then
        if self:IsKnownServerRealm(rl) then
            rl = ""
        else
            -- UnitFullName / GetPlayerInfoByGUID returned Forever surname as 2nd value
            local lowNm = str_lower(nm)
            local lowRl = str_lower(rl)
            if lowNm ~= lowRl and str_sub(lowNm, -(#lowRl + 1)) ~= (" " .. lowRl) then
                nm = nm .. " " .. rl
            end
            rl = ""
        end
    end

    nm = TrimStr(str_gsub(nm, "%s+", " "))
    return nm, rl
end

function FN:NormalizeName(rawName, rawRealm)
    local nm, rl = self:StripRealmPreserveSpaces(rawName, rawRealm)
    if nm == "" then return "", "", "", "" end

    local cleanName = CapitalizeName(nm)
    local shortKey = str_lower(cleanName)
    local fullDisplay = (rl ~= "") and (cleanName .. "-" .. rl) or cleanName
    return shortKey, cleanName, rl, fullDisplay
end

function FN:GetFirstNameKey(shortKey)
    if type(shortKey) ~= "string" or shortKey == "" then return "" end
    return str_match(shortKey, "^(%S+)") or shortKey
end

function FN:IsEligibleKillLedgerRecord(rec)
    if type(rec) ~= "table" then return false end
    return (tonumber(rec.deathsTo) or 0) > 0 or (tonumber(rec.revengeKills) or 0) > 0
end

function FN:InferClassFromSpell(spellName)
    local s = TrimStr(str_lower(SafeStrVal(spellName)))
    if s == "" then return nil, nil end
    s = TrimStr(str_gsub(s, "%s*%(%s*rank%s+%d+%s*%)$", ""))
    local cf = self.INFERRABLE_SPELL_CLASS[s]
    if cf then
        return cf, self.CLASS_LOCALIZED_NAMES[cf] or CapitalizeWord(cf)
    end
    return nil, nil
end

function FN:EnrichFromPlayerGUID(guid, dst)
    local g = SafeStrVal(guid)
    if g == "" or str_sub(g, 1, 7) ~= "Player-" or type(dst) ~= "table" then return false end
    dst.guid = (dst.guid and dst.guid ~= "") and dst.guid or g
    if type(GetPlayerInfoByGUID) ~= "function" then return false end
    local okP, cLoc, cFile, rLoc, rFile, sexNum, gName, gRealm = pcall(GetPlayerInfoByGUID, g)
    if not okP then return false end
    local scFile = SafeStrVal(cFile)
    local scLoc = SafeStrVal(cLoc)
    local srLoc = SafeStrVal(rLoc)
    local srFile = SafeStrVal(rFile)
    local sx = SafeNum(sexNum)
    if scFile ~= "" then
        dst.classFile = str_upper(scFile)
        dst.classLoc = (scLoc ~= "" and scLoc) or self.CLASS_LOCALIZED_NAMES[dst.classFile] or dst.classLoc
    elseif scLoc ~= "" and (not dst.classLoc or dst.classLoc == "") then
        dst.classLoc = scLoc
    end
    if srLoc ~= "" then dst.raceLoc = srLoc end
    if srFile ~= "" then dst.raceFile = srFile end
    if sx == 2 or sx == 3 then dst.sex = sx end
    local sgName = SafeStrVal(gName)
    local sgRealm = SafeStrVal(gRealm)
    if sgName ~= "" then
        local _, cleanGName, cleanGRealm, fullGDisp = self:NormalizeName(sgName, sgRealm)
        if cleanGName ~= "" then
            -- Upgrade single-word name to full two-part Forever name if GUID resolved surname
            if (not dst.name or dst.name == "")
                or (not str_find(dst.name, " ", 1, true) and str_find(cleanGName, " ", 1, true)
                    and self:GetFirstNameKey(str_lower(dst.name)) == self:GetFirstNameKey(str_lower(cleanGName)))
            then
                dst.name = cleanGName
                dst.realm = cleanGRealm
                dst.fullName = fullGDisp
            end
        end
    end
    return (dst.classFile ~= nil and dst.classFile ~= "")
end

function FN:BackfillRecordClassAndRank(rec)
    if type(rec) ~= "table" then return rec end
    if (not rec.classFile or rec.classFile == "") and rec.guid and rec.guid ~= "" then
        self:EnrichFromPlayerGUID(rec.guid, rec)
    end
    if not rec.classFile or rec.classFile == "" then
        local cf, cl = self:InferClassFromSpell(rec.lastKillingSpell)
        if not cf and type(rec.knownSpellsUsed) == "table" then
            for i = 1, #rec.knownSpellsUsed do
                cf, cl = self:InferClassFromSpell(rec.knownSpellsUsed[i])
                if cf then break end
            end
        end
        if not cf and type(rec.killHistory) == "table" then
            for i = 1, #rec.killHistory do
                local h = rec.killHistory[i]
                if type(h) == "table" then
                    cf, cl = self:InferClassFromSpell(h.spell)
                    if cf then break end
                end
            end
        end
        if cf then
            rec.classFile = cf
            rec.classLoc = cl
        end
    elseif not rec.classLoc or rec.classLoc == "" then
        local up = str_upper(tostring(rec.classFile))
        rec.classLoc = self.CLASS_LOCALIZED_NAMES[up] or CapitalizeWord(up)
    end

    if (not rec.pvpRankName or rec.pvpRankName == "") then
        local altRank = SafeStrVal(rec.pvpTitle)
        if altRank == "" then altRank = SafeStrVal(rec.rankName) end
        if altRank ~= "" then
            rec.pvpRankName = altRank
        end
    end
    return rec
end

function FN:GetDisplayRank(rec)
    if type(rec) ~= "table" then return "Unranked" end
    for _, field in ipairs({ "pvpRankName", "pvpTitle", "rankName", "guildRankName" }) do
        local v = TrimStr(SafeStrVal(rec[field]))
        if v ~= "" then return v end
    end
    return "Unranked"
end

function FN:GetPlayerShortKey()
    local uName, uRealm = SafePairStr(UnitName, "player")
    local fName, fRealm = "", ""
    if type(UnitFullName) == "function" then
        fName, fRealm = SafePairStr(UnitFullName, "player")
    end
    if str_find(uName, " ", 1, true) then
        local k = self:NormalizeName(uName, uRealm)
        return k
    end
    if fName ~= "" then
        local k = self:NormalizeName(fName, (fRealm ~= "" and fRealm) or uRealm)
        if k ~= "" then return k end
    end
    if uName == "" then return "" end
    local k = self:NormalizeName(uName, uRealm)
    return k
end

function FN:IsSelfKey(shortKey)
    if type(shortKey) ~= "string" or shortKey == "" then return false end
    local myKey = self:GetPlayerShortKey()
    if myKey == "" then return false end
    if shortKey == myKey then return true end
    local rawOnly = SafeStr(UnitName, "player")
    if rawOnly ~= "" then
        local rk = self:NormalizeName(rawOnly)
        if rk ~= "" and shortKey == rk then return true end
    end
    return false
end

function FN:GetClassHex(classFile)
    local cf = str_upper(SafeStrVal(classFile))
    return self.CLASS_COLORS[cf] or "f5a623"
end

function FN:ColorizeName(name, classFile)
    local disp = (type(name) == "string" and name ~= "") and name or "Unknown"
    return "|cff" .. self:GetClassHex(classFile) .. disp .. "|r"
end

function FN:FormatNumber(n)
    local num = tonumber(n)
    if not num then return "--" end
    num = math_floor(num + 0.5)
    local s = tostring(num)
    local k
    while true do
        s, k = str_gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return s
end

-- ============================================================================
-- Print & UI Event Bus
-- ============================================================================

function FN:Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[ForeverNemesis]|r " .. tostring(msg))
    end
end

function FN:RegisterUIListener(id, fn)
    if type(id) == "string" and type(fn) == "function" then
        self.uiListeners[id] = fn
    end
end

function FN:NotifyUI(kind, payload)
    for _, fn in pairs(self.uiListeners) do
        pcall(fn, kind, payload)
    end
end

-- ============================================================================
-- SavedVariables Management (Unified Standalone ForeverNemesisDB <-> WOWEngineDB)
-- ============================================================================

local function MergeSingleRecord(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" or dst == src then return dst end
    if (tonumber(src.deathsTo) or 0) > (tonumber(dst.deathsTo) or 0) then
        dst.deathsTo = tonumber(src.deathsTo)
        dst.deathsToPlayer = dst.deathsTo
    end
    if (tonumber(src.revengeKills) or 0) > (tonumber(dst.revengeKills) or 0) then
        dst.revengeKills = tonumber(src.revengeKills)
    end
    if (tonumber(src.sightings) or 0) > (tonumber(dst.sightings) or 0) then
        dst.sightings = tonumber(src.sightings)
    end
    if type(src.knownSpellsUsed) == "table" then
        dst.knownSpellsUsed = type(dst.knownSpellsUsed) == "table" and dst.knownSpellsUsed or {}
        for i = #src.knownSpellsUsed, 1, -1 do
            local sp = src.knownSpellsUsed[i]
            if type(sp) == "string" and sp ~= "" then
                local dup = false
                for j = 1, #dst.knownSpellsUsed do
                    if str_lower(dst.knownSpellsUsed[j]) == str_lower(sp) then dup = true; break end
                end
                if not dup then tbl_insert(dst.knownSpellsUsed, sp) end
            end
        end
    end
    for fk, fv in pairs(src) do
        if dst[fk] == nil or dst[fk] == "" then
            dst[fk] = fv
        end
    end
    return dst
end

local function MergeRecordsTable(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then return end
    for k, v in pairs(src) do
        if type(k) == "string" and type(v) == "table" then
            if type(dst[k]) ~= "table" then
                dst[k] = v
            else
                MergeSingleRecord(dst[k], v)
            end
        end
    end
end

-- ERR-110: One-pass SavedVariables migration & sanitizer:
--   1. Reconciles legacy "First-Surname" / fake realm="Surname" into "First Surname" ("sarrid backwood")
--   2. Prunes 0x / 0x untracked bystander records (e.g. BG assists/scans) while preserving tracked/noted records
--   3. Backfills missing classFile / classLoc from Player GUID or Forever 1.60.1 signature spells (e.g. Serpent Sting -> Hunter)
function FN:MigrateDB(rootOpt)
    local root = type(rootOpt) == "table" and rootOpt or _G.ForeverNemesisDB
    if type(root) ~= "table" then return end
    EnsureTable(root, "killers")
    EnsureTable(root, "watchlist")

    -- Support migrating any legacy `db.players` table if present
    if type(root.players) == "table" then
        for pk, pv in pairs(root.players) do
            if type(pv) == "table" then
                local d = tonumber(pv.deathsTo) or 0
                local r = tonumber(pv.revengeKills) or 0
                local tr = (pv.tracked == true or pv.watchEnabled == true)
                local nt = TrimStr(SafeStrVal(pv.note))
                if tr then
                    if not root.watchlist[pk] then
                        root.watchlist[pk] = {
                            key = pk,
                            name = pv.name or pk,
                            realm = pv.realm or "",
                            fullName = pv.fullName,
                            enabled = (pv.enabled ~= false),
                            sightings = tonumber(pv.sightings) or 0,
                            deathsTo = d,
                            revengeKills = r,
                            note = nt,
                        }
                        MergeSingleRecord(root.watchlist[pk], pv)
                    end
                end
                if d > 0 or r > 0 then
                    if not root.killers[pk] then
                        root.killers[pk] = pv
                    else
                        MergeSingleRecord(root.killers[pk], pv)
                    end
                end
            end
            root.players[pk] = nil
        end
    end

    local function NormalizeTableKeys(tbl)
        local moves = {}
        for k, rec in pairs(tbl) do
            if type(k) == "string" and type(rec) == "table" then
                local rawSource = SafeStrVal(rec.name)
                if rawSource == "" then rawSource = k end
                local rawRealm = SafeStrVal(rec.realm)
                -- If fullName had "First-Surname" where Suffix isn't a server realm, recover full two-part name
                local rawFull = SafeStrVal(rec.fullName)
                if rawFull ~= "" and str_find(rawFull, "-", 1, true) and rawRealm == "" then
                    rawSource = rawFull
                elseif str_find(k, "-", 1, true) and not str_find(rawSource, " ", 1, true) and rawRealm == "" then
                    rawSource = k
                end
                local sk, cleanName, cleanRealm, fullDisp = self:NormalizeName(rawSource, rawRealm)
                if sk ~= "" then
                    rec.key = sk
                    rec.name = cleanName
                    rec.realm = cleanRealm
                    rec.fullName = fullDisp
                    if sk ~= k then
                        moves[#moves + 1] = { oldKey = k, newKey = sk, rec = rec }
                    end
                end
            end
        end
        for i = 1, #moves do
            local mv = moves[i]
            if tbl[mv.oldKey] == mv.rec then
                tbl[mv.oldKey] = nil
            end
            if type(tbl[mv.newKey]) == "table" then
                MergeSingleRecord(tbl[mv.newKey], mv.rec)
                tbl[mv.newKey].key = mv.newKey
                tbl[mv.newKey].name = mv.rec.name
                tbl[mv.newKey].realm = mv.rec.realm
                tbl[mv.newKey].fullName = mv.rec.fullName
            else
                tbl[mv.newKey] = mv.rec
            end
        end
    end

    NormalizeTableKeys(root.watchlist)
    NormalizeTableKeys(root.killers)

    -- Merge any 1-word key ("sarrid") into its full 2-word key ("sarrid backwood") if both exist
    local function MergeFirstWordDuplicates(tbl, otherTbl)
        local fullByFirst = {}
        local counts = {}
        local function scanForTwoWord(t)
            for k, rec in pairs(t) do
                if type(k) == "string" and type(rec) == "table" and str_find(k, " ", 1, true) then
                    local fk = self:GetFirstNameKey(k)
                    if fk ~= "" and fk ~= k then
                        if fullByFirst[fk] and fullByFirst[fk] ~= k then
                            counts[fk] = 2
                        else
                            fullByFirst[fk] = k
                            counts[fk] = 1
                        end
                    end
                end
            end
        end
        scanForTwoWord(tbl)
        if type(otherTbl) == "table" then scanForTwoWord(otherTbl) end

        local toUpgrade = {}
        for k, rec in pairs(tbl) do
            if type(k) == "string" and type(rec) == "table" and not str_find(k, " ", 1, true) then
                if counts[k] == 1 and fullByFirst[k] then
                    toUpgrade[#toUpgrade + 1] = { oldKey = k, newKey = fullByFirst[k], rec = rec }
                end
            end
        end
        for i = 1, #toUpgrade do
            local u = toUpgrade[i]
            tbl[u.oldKey] = nil
            local _, cleanFull, cleanRl, fullDisp = self:NormalizeName(u.newKey)
            if type(tbl[u.newKey]) == "table" then
                MergeSingleRecord(tbl[u.newKey], u.rec)
            else
                tbl[u.newKey] = u.rec
            end
            tbl[u.newKey].key = u.newKey
            tbl[u.newKey].name = cleanFull
            tbl[u.newKey].realm = cleanRl
            tbl[u.newKey].fullName = fullDisp
        end
    end

    MergeFirstWordDuplicates(root.watchlist, root.killers)
    MergeFirstWordDuplicates(root.killers, root.watchlist)

    -- Prune 0x / 0x untracked bystanders from Kill Ledger while preserving any tracked/noted entry
    local pruneKeys = {}
    for k, rec in pairs(root.killers) do
        if type(rec) ~= "table" then
            pruneKeys[#pruneKeys + 1] = k
        else
            local d = tonumber(rec.deathsTo) or 0
            local r = tonumber(rec.revengeKills) or 0
            if d <= 0 and r <= 0 then
                local nt = TrimStr(SafeStrVal(rec.note))
                local isTracked = (root.watchlist[k] ~= nil) or (rec.tracked == true)
                if rec.tracked == true and not root.watchlist[k] then
                    root.watchlist[k] = {
                        key = k,
                        name = rec.name or CapitalizeName(k),
                        realm = rec.realm or "",
                        fullName = rec.fullName or rec.name or CapitalizeName(k),
                        enabled = true,
                        sightings = tonumber(rec.sightings) or 0,
                        deathsTo = 0,
                        revengeKills = 0,
                        note = nt,
                    }
                    MergeSingleRecord(root.watchlist[k], rec)
                elseif nt ~= "" and root.watchlist[k] and TrimStr(SafeStrVal(root.watchlist[k].note)) == "" then
                    root.watchlist[k].note = nt
                end
                -- Remove 0x / 0x record from killers so Kill Ledger strictly contains >= 1x kill/revenge records!
                if not isTracked and nt == "" then
                    pruneKeys[#pruneKeys + 1] = k
                elseif root.watchlist[k] ~= nil then
                    pruneKeys[#pruneKeys + 1] = k
                end
            end
        end
    end
    for i = 1, #pruneKeys do
        root.killers[pruneKeys[i]] = nil
    end

    -- Backfill missing classFile / classLoc & PvP Rank across killers and watchlist
    for k, rec in pairs(root.killers) do
        self:BackfillRecordClassAndRank(rec)
        if type(root.watchlist[k]) == "table" then
            MergeSingleRecord(root.watchlist[k], rec)
            self:BackfillRecordClassAndRank(root.watchlist[k])
        end
    end
    for k, rec in pairs(root.watchlist) do
        if type(root.killers[k]) == "table" then
            MergeSingleRecord(rec, root.killers[k])
        end
        self:BackfillRecordClassAndRank(rec)
    end

    root.schemaVersion = 2
    root._err110Migrated = true
end

function FN:GetDB()
    local root
    if self.IS_WOWENGINE_HOST then
        if type(_G.ForeverNemesisDB) == "table" then
            root = _G.ForeverNemesisDB
            if type(WOWEngineDB) == "table" then
                if type(WOWEngineDB.foreverNemesis) == "table" and WOWEngineDB.foreverNemesis ~= root then
                    MergeRecordsTable(EnsureTable(root, "killers"), WOWEngineDB.foreverNemesis.killers)
                    MergeRecordsTable(EnsureTable(root, "watchlist"), WOWEngineDB.foreverNemesis.watchlist)
                end
                WOWEngineDB.foreverNemesis = root
            end
        elseif type(WOWEngineDB) == "table" then
            root = EnsureTable(WOWEngineDB, "foreverNemesis")
            _G.ForeverNemesisDB = root
        else
            _G.ForeverNemesisDB = {}
            root = _G.ForeverNemesisDB
        end
    else
        if type(_G.ForeverNemesisDB) ~= "table" then
            _G.ForeverNemesisDB = {}
        end
        root = _G.ForeverNemesisDB
        if type(WOWEngineDB) == "table" and type(WOWEngineDB.foreverNemesis) == "table" and WOWEngineDB.foreverNemesis ~= root then
            if not root._mergedFromWOWEngine then
                MergeRecordsTable(EnsureTable(root, "killers"), WOWEngineDB.foreverNemesis.killers)
                MergeRecordsTable(EnsureTable(root, "watchlist"), WOWEngineDB.foreverNemesis.watchlist)
                root._mergedFromWOWEngine = true
            end
            WOWEngineDB.foreverNemesis = root
        end
    end

    root.schemaVersion = tonumber(root.schemaVersion) or 1
    EnsureTable(root, "killers")
    EnsureTable(root, "watchlist")
    local s = EnsureTable(root, "settings")

    if s.theme ~= "navy" and s.theme ~= "wow" then s.theme = "navy" end
    if s.scannerEnabled == nil then s.scannerEnabled = true end
    if s.enableSoftEnemyCone == nil then s.enableSoftEnemyCone = false end
    if s.showStatusPill == nil then s.showStatusPill = true end
    if s.playSound == nil then s.playSound = true end
    if type(s.soundID) ~= "number" or s.soundID <= 0 then s.soundID = 8959 end
    if s.flashAlertBorder == nil then s.flashAlertBorder = true end
    if s.autoWatchOnKill == nil then s.autoWatchOnKill = false end
    if s.chatKillPrompt == nil then s.chatKillPrompt = true end
    if s.partyAlertSync == nil then s.partyAlertSync = true end
    if type(s.alertCooldownSecs) ~= "number" or s.alertCooldownSecs < 5 then s.alertCooldownSecs = 45 end
    if s.separateMinimapIcon == nil then s.separateMinimapIcon = false end
    if type(s.minimapAngle) ~= "number" then s.minimapAngle = 142 end
    if s.guideSeen == nil then s.guideSeen = false end

    if type(s.pillPos) ~= "table" then
        s.pillPos = { point = "TOP", x = 180, y = -36 }
    else
        if type(s.pillPos.point) ~= "string" then s.pillPos.point = "TOP" end
        if type(s.pillPos.x) ~= "number" then s.pillPos.x = 180 end
        if type(s.pillPos.y) ~= "number" then s.pillPos.y = -36 end
    end

    if type(s.alertPos) ~= "table" then
        s.alertPos = { point = "TOP", x = 0, y = -132 }
    else
        if type(s.alertPos.point) ~= "string" then s.alertPos.point = "TOP" end
        if type(s.alertPos.x) ~= "number" then s.alertPos.x = 0 end
        if type(s.alertPos.y) ~= "number" then s.alertPos.y = -132 end
    end

    root.separateMinimapIcon = (s.separateMinimapIcon == true)
    root.minimapAngle = s.minimapAngle
    if not root._err110Migrated or (tonumber(root.schemaVersion) or 1) < 2 then
        self:MigrateDB(root)
    end
    return root
end

function FN:GetSettings()
    return self:GetDB().settings
end

function FN:IsScannerEnabled()
    return self:GetSettings().scannerEnabled ~= false
end

function FN:AreEnemyNameplatesEnabled()
    local v = SafeGetCVar("nameplateShowEnemies")
    if v == "" then return true end
    local low = str_lower(TrimStr(v))
    return (low ~= "0" and low ~= "false")
end

function FN:AreFriendlyNameplatesEnabled()
    local v = SafeGetCVar("nameplateShowFriends")
    if v == "" then return false end
    local low = str_lower(TrimStr(v))
    return (low ~= "0" and low ~= "false")
end

function FN:SyncSoftEnemyConeCVar()
    local db = self:GetDB()
    local s = db.settings
    local wantEnable = (s.enableSoftEnemyCone == true) and self:IsScannerEnabled()
    local inCombat = (type(InCombatLockdown) == "function" and SafeBool(InCombatLockdown))

    if wantEnable then
        if inCombat then
            self._pendingSoftEnemyCVar = "enable"
            return false
        end
        self._pendingSoftEnemyCVar = nil
        local cur = SafeGetCVar("SoftTargetEnemy")
        if cur ~= "3" then
            if db.savedSoftEnemyCVar == nil then
                db.savedSoftEnemyCVar = (cur ~= "") and cur or "0"
            end
            SafeSetCVar("SoftTargetEnemy", "3")
        end
        return true
    else
        if db.savedSoftEnemyCVar == nil then
            self._pendingSoftEnemyCVar = nil
            return false
        end
        if inCombat then
            self._pendingSoftEnemyCVar = "restore"
            return false
        end
        self._pendingSoftEnemyCVar = nil
        SafeSetCVar("SoftTargetEnemy", tostring(db.savedSoftEnemyCVar))
        db.savedSoftEnemyCVar = nil
        return true
    end
end

function FN:FlushPendingSoftEnemyCVar()
    if not self._pendingSoftEnemyCVar then return end
    if type(InCombatLockdown) == "function" and SafeBool(InCombatLockdown) then return end
    self:SyncSoftEnemyConeCVar()
end

function FN:SetSoftEnemyConeEnabled(enabled, silent)
    local s = self:GetSettings()
    s.enableSoftEnemyCone = (enabled == true)
    local applied = self:SyncSoftEnemyConeCVar()
    if not silent then
        if s.enableSoftEnemyCone then
            if applied then
                self:Print("45-yd Forward Cone Radar (SoftTargetEnemy): |cff4cff88ENABLED|r (auto-restores when unchecked or Scanner OFF).")
            else
                self:Print("45-yd Forward Cone Radar (SoftTargetEnemy): |cfff5a623QUEUED|r (applies automatically on combat end).")
            end
        else
            self:Print("45-yd Forward Cone Radar (SoftTargetEnemy): |cff9bb3ccDISABLED|r (previous CVar restored).")
        end
    end
    self:NotifyUI("SETTINGS_UPDATED", s.enableSoftEnemyCone)
    if s.enableSoftEnemyCone and self:IsScannerEnabled() and self.activeWatchCount > 0 then
        self:QuickMatchOrTrackUnit("softenemy", "Soft-Enemy", true)
    end
end

function FN:CheckNameplateDiagnosticTip()
    if not self._loginReady then return end
    if self._shownNameplateOffTip then return end
    if not self:IsScannerEnabled() or self.activeWatchCount == 0 then return end
    if not self:AreEnemyNameplatesEnabled() then
        self._shownNameplateOffTip = true
        self:Print("|cffffb84dTip:|r Enemy Nameplates are currently OFF. Press |cfff5a623'V'|r (Enemy Nameplates ON) or enable |cfff5a62345-yd Forward Cone Radar|r in |cfff5a623/nemesis settings|r for automatic hands-free 3D scanning!")
    end
end

function FN:RebuildWatchIndex()
    local db = self:GetDB()
    local idx = {}
    local prefixIdx = {}
    local prefixCounts = {}
    local cnt = 0
    for k, rec in pairs(db.watchlist) do
        if type(rec) == "table" then
            local sk, cleanName, rl, fullDisp = self:NormalizeName(rec.name or k, rec.realm)
            if sk ~= "" then
                rec.key = sk
                rec.name = cleanName
                rec.realm = rl
                rec.fullName = fullDisp
                if rec.enabled ~= false then
                    rec.enabled = true
                    idx[sk] = rec
                    cnt = cnt + 1
                    local fk = self:GetFirstNameKey(sk)
                    if fk ~= "" then
                        prefixCounts[fk] = (prefixCounts[fk] or 0) + 1
                        prefixIdx[fk] = sk
                    end
                end
            end
        end
    end
    local cleanPrefix = {}
    for fk, sk in pairs(prefixIdx) do
        if prefixCounts[fk] == 1 then
            cleanPrefix[fk] = sk
        end
    end
    self.activeWatchIndex = idx
    self.activeWatchPrefixIndex = cleanPrefix
    self.activeWatchCount = cnt
    return cnt
end

function FN:UpgradeShortKeyToFullName(oldShortKey, newFullKey, newCleanName)
    if type(oldShortKey) ~= "string" or type(newFullKey) ~= "string" then return end
    if oldShortKey == "" or newFullKey == "" or oldShortKey == newFullKey then return end
    if str_find(oldShortKey, " ", 1, true) or not str_find(newFullKey, " ", 1, true) then return end
    if self:GetFirstNameKey(newFullKey) ~= oldShortKey then return end

    local db = self:GetDB()
    local changedWatch = false
    for _, tbl in ipairs({ db.watchlist, db.killers }) do
        local oldRec = tbl[oldShortKey]
        if type(oldRec) == "table" then
            tbl[oldShortKey] = nil
            if tbl == db.watchlist then changedWatch = true end
            if type(tbl[newFullKey]) == "table" then
                MergeSingleRecord(tbl[newFullKey], oldRec)
            else
                tbl[newFullKey] = oldRec
            end
            tbl[newFullKey].key = newFullKey
            tbl[newFullKey].name = newCleanName
            tbl[newFullKey].realm = ""
            tbl[newFullKey].fullName = newCleanName
        end
    end
    if self.intelCache[oldShortKey] and not self.intelCache[newFullKey] then
        self.intelCache[newFullKey] = self.intelCache[oldShortKey]
        self.intelCache[newFullKey].key = newFullKey
        self.intelCache[newFullKey].name = newCleanName
        self.intelCache[newFullKey].fullName = newCleanName
    end
    if self.lastAlertByKey[oldShortKey] and not self.lastAlertByKey[newFullKey] then
        self.lastAlertByKey[newFullKey] = self.lastAlertByKey[oldShortKey]
    end
    if self.lastRevengeByKey[oldShortKey] and not self.lastRevengeByKey[newFullKey] then
        self.lastRevengeByKey[newFullKey] = self.lastRevengeByKey[oldShortKey]
    end
    if self.selectedDossierKey == oldShortKey then self.selectedDossierKey = newFullKey end
    if self.currentAlertKey == oldShortKey then self.currentAlertKey = newFullKey end
    if changedWatch then
        self:RebuildWatchIndex()
    end
end

function FN:ResolveExistingKey(nameOrKey)
    local shortKey, cleanName, cleanRealm, fullDisplay = self:NormalizeName(nameOrKey)
    if shortKey == "" then return "", "", "", "" end
    local db = self:GetDB()
    if db.watchlist[shortKey] or db.killers[shortKey] or self.intelCache[shortKey] or self.recentHostiles[shortKey] then
        return shortKey, cleanName, cleanRealm, fullDisplay
    end
    if not str_find(shortKey, " ", 1, true) then
        local matchKey = nil
        local ambiguous = false
        for _, tbl in ipairs({ db.watchlist, db.killers, self.intelCache, self.recentHostiles }) do
            for k, rec in pairs(tbl) do
                if type(k) == "string" and type(rec) == "table" and self:GetFirstNameKey(k) == shortKey then
                    if matchKey and matchKey ~= k then
                        ambiguous = true
                        break
                    end
                    matchKey = k
                end
            end
            if ambiguous then break end
        end
        if matchKey and not ambiguous then
            local _, mClean, mRl, mFull = self:NormalizeName(matchKey)
            return matchKey, mClean, mRl, mFull
        end
    end
    return shortKey, cleanName, cleanRealm, fullDisplay
end

function FN:FindWatchMatchKey(shortKey, cleanName)
    if type(shortKey) ~= "string" or shortKey == "" then return nil end
    if self.activeWatchIndex[shortKey] then
        return shortKey
    end
    local fk = self:GetFirstNameKey(shortKey)
    local prefMatch = self.activeWatchPrefixIndex and self.activeWatchPrefixIndex[fk] or nil
    if prefMatch then
        if str_find(shortKey, " ", 1, true) and not str_find(prefMatch, " ", 1, true) then
            self:UpgradeShortKeyToFullName(prefMatch, shortKey, cleanName or CapitalizeName(shortKey))
            return shortKey
        end
        return prefMatch
    end
    return nil
end

-- ============================================================================
-- Location Context & Stat Merging Helpers
-- ============================================================================

function FN:CapturePlayerLocation()
    local zone = SafeStr(GetRealZoneText)
    if zone == "" then zone = SafeStr(GetZoneText) end
    local subZone = SafeStr(GetSubZoneText)
    local mapID, mx, my = nil, nil, nil
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        mapID = SafeCallNum(C_Map.GetBestMapForUnit, "player")
        if mapID and type(C_Map.GetPlayerMapPosition) == "function" then
            local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
            if okP and pos and not IsSecretVal(pos) then
                local rx, ry = nil, nil
                if type(pos.GetXY) == "function" then
                    local okXY, x1, y1 = pcall(pos.GetXY, pos)
                    if okXY then
                        rx = SafeNum(x1)
                        ry = SafeNum(y1)
                    end
                end
                if rx == nil then rx = SafeNum(pos.x) end
                if ry == nil then ry = SafeNum(pos.y) end
                if rx and ry and (rx > 0 or ry > 0) then
                    mx = math_floor(rx * 1000 + 0.5) / 10
                    my = math_floor(ry * 1000 + 0.5) / 10
                end
            end
        end
    end
    return {
        zone = (zone ~= "") and zone or "Unknown Zone",
        subZone = subZone,
        mapID = mapID,
        x = mx,
        y = my,
    }
end

local function MergePulledStats(dst, snap)
    if type(dst) ~= "table" or type(snap) ~= "table" then return dst end
    if snap.name and snap.name ~= "" then dst.name = snap.name end
    if snap.realm and snap.realm ~= "" then dst.realm = snap.realm end
    if snap.fullName and snap.fullName ~= "" then dst.fullName = snap.fullName end
    if snap.guid and snap.guid ~= "" then dst.guid = snap.guid end
    if snap.classFile and snap.classFile ~= "" then dst.classFile = snap.classFile end
    if snap.classLoc and snap.classLoc ~= "" then dst.classLoc = snap.classLoc end
    if snap.raceFile and snap.raceFile ~= "" then dst.raceFile = snap.raceFile end
    if snap.raceLoc and snap.raceLoc ~= "" then dst.raceLoc = snap.raceLoc end
    if snap.sex and (snap.sex == 2 or snap.sex == 3) then dst.sex = snap.sex end
    if snap.faction and snap.faction ~= "" then dst.faction = snap.faction end
    if snap.classification and snap.classification ~= "" then dst.classification = snap.classification end

    if type(snap.level) == "number" and snap.level > 0 then
        local prev = tonumber(dst.level) or 0
        if snap.level >= prev then
            dst.level = snap.level
        end
        dst.isSkullLevel = false
    elseif snap.isSkullLevel then
        if not (type(dst.level) == "number" and dst.level > 0) then
            dst.level = -1
            dst.isSkullLevel = true
        end
    end

    if snap.guildName and snap.guildName ~= "" then
        dst.guildName = snap.guildName
        if snap.guildRankName and snap.guildRankName ~= "" then
            dst.guildRankName = snap.guildRankName
        end
        if type(snap.guildRankIndex) == "number" then
            dst.guildRankIndex = snap.guildRankIndex
        end
    end

    if type(snap.pvpRankNum) == "number" and snap.pvpRankNum > 0 then
        dst.pvpRankNum = snap.pvpRankNum
    end
    if snap.pvpRankName and snap.pvpRankName ~= "" then
        dst.pvpRankName = snap.pvpRankName
    end

    if type(snap.maxHP) == "number" and snap.maxHP > 100 then
        dst.maxHP = snap.maxHP
    end
    if type(snap.curHP) == "number" and snap.curHP >= 0 then
        dst.curHP = snap.curHP
    end
    if type(snap.powerType) == "number" then
        dst.powerType = snap.powerType
    end
    if snap.powerName and snap.powerName ~= "" then
        dst.powerName = snap.powerName
    end
    if type(snap.maxPower) == "number" and snap.maxPower > 0 then
        if snap.powerType ~= 0 or snap.maxPower > 100 then
            dst.maxPower = snap.maxPower
        end
    end
    if type(snap.curPower) == "number" and snap.curPower >= 0 then
        dst.curPower = snap.curPower
    end
    if snap.rangeBand and snap.rangeBand ~= "" then
        dst.rangeBand = snap.rangeBand
    end
    if snap.specName and snap.specName ~= "" then
        dst.specName = snap.specName
    end
    if type(snap.inspectIlvl) == "number" and snap.inspectIlvl > 0 then
        dst.inspectIlvl = snap.inspectIlvl
    end
    return dst
end

-- ============================================================================
-- Subsystem A: Continuous Hostile Player Intelligence & Live Character Stats
-- ============================================================================

local function EstimateUnitRangeBand(u)
    if type(u) ~= "string" or u == "" then return "" end
    -- Avoid protected distance calls during combat lockdown if client restricts them
    local inCombat = (type(InCombatLockdown) == "function" and SafeBool(InCombatLockdown))
    if not inCombat and type(CheckInteractDistance) == "function" then
        if SafeBool(CheckInteractDistance, u, 3) then return "< 10 yd" end
        if SafeBool(CheckInteractDistance, u, 2) then return "< 11 yd" end
        if SafeBool(CheckInteractDistance, u, 1) or SafeBool(CheckInteractDistance, u, 4) then
            return "< 28 yd"
        end
    end
    if type(UnitInRange) == "function" then
        local okR, inR = pcall(UnitInRange, u)
        if okR and not IsSecretVal(inR) and inR == true then
            return "< 40 yd"
        end
    end
    if str_sub(u, 1, 9) == "nameplate" then
        if str_sub(u, -6) == "target" then
            return "Enemy Target"
        end
        return "Nameplate Range"
    end
    if str_sub(u, 1, 4) == "raid" and str_sub(u, -6) == "target" then
        return "BG/Raid Target"
    end
    if str_sub(u, 1, 5) == "party" and str_sub(u, -6) == "target" then
        return "Party Target"
    end
    return "In Sight"
end

function FN:FormatUnitSourceLabel(u)
    if type(u) ~= "string" or u == "" then return "Unit" end
    if u == "target" then return "Target" end
    if u == "targettarget" then return "Target's Target" end
    if u == "focus" then return "Focus" end
    if u == "focustarget" then return "Focus Target" end
    if u == "mouseover" then return "Mouseover" end
    if u == "mouseovertarget" then return "Mouseover Target" end
    if u == "pettarget" then return "Pet Target" end
    if u == "softenemy" then return "Soft-Enemy" end
    if u == "softfriend" then return "Soft-Friend" end
    if u == "softinteract" then return "Soft-Interact" end
    if str_sub(u, 1, 9) == "nameplate" then
        return (str_sub(u, -6) == "target") and "Nameplate Target" or "Nameplate"
    end
    if str_sub(u, 1, 4) == "raid" then
        return (str_sub(u, -6) == "target") and "Teammate Target" or "Raid Member"
    end
    if str_sub(u, 1, 5) == "party" then
        return (str_sub(u, -6) == "target") and "Party Target" or "Party Member"
    end
    if str_sub(u, 1, 5) == "arena" then
        return (str_sub(u, -6) == "target") and "Arena Target" or "Arena"
    end
    return "Unit"
end

local function ResolvePVPRank(u)
    local rankNum = SafeCallNum(UnitPVPRank, u)
    local rankName = ""
    if rankNum and rankNum > 0 and type(GetPVPRankInfo) == "function" then
        local okR, rName, rNumber = pcall(GetPVPRankInfo, rankNum)
        if okR then
            local sr = SafeStrVal(rName)
            if sr ~= "" then rankName = sr end
            local rn = SafeNum(rNumber)
            if rn and rn > 0 then rankNum = rn end
        end
    end
    if rankName == "" and type(UnitPVPName) == "function" then
        local pvpFull = TrimStr(SafeStr(UnitPVPName, u))
        if pvpFull ~= "" then
            local lowP = str_lower(pvpFull)
            for i = 1, #FN.FOREVER_PVP_TITLES do
                local t = FN.FOREVER_PVP_TITLES[i]
                local lowT = str_lower(t)
                if str_sub(lowP, 1, #lowT + 1) == (lowT .. " ") then
                    rankName = t
                    break
                end
            end
        end
    end
    return rankNum, rankName
end

local function PruneRecentHostiles(nowMono)
    local count = 0
    local oldestKey, oldestTime = nil, nil
    for k, h in pairs(FN.recentHostiles) do
        if (nowMono - (h.lastHostileSeenAt or 0)) > 90 then
            FN.recentHostiles[k] = nil
        else
            count = count + 1
            if not oldestTime or (h.lastHostileSeenAt or 0) < oldestTime then
                oldestTime = h.lastHostileSeenAt or 0
                oldestKey = k
            end
        end
    end
    if count > 60 and oldestKey then
        FN.recentHostiles[oldestKey] = nil
    end
end

function FN:PullUnitStats(u, sourceLabel, allowSelf)
    if type(u) ~= "string" or u == "" then return nil end
    if not SafeBool(UnitExists, u) then return nil end
    if not SafeBool(UnitIsPlayer, u) then return nil end
    if (not allowSelf) and SafeBool(UnitIsUnit, u, "player") then return nil end

    local uName, uRealm = SafePairStr(UnitName, u)
    if IsUnknownUnitName(uName) then uName = "" end
    local fName, fRealm = "", ""
    if type(UnitFullName) == "function" then
        fName, fRealm = SafePairStr(UnitFullName, u)
        if IsUnknownUnitName(fName) then fName = "" end
    end
    local rawName, rawRealm = "", ""
    if str_find(uName, " ", 1, true) then
        rawName, rawRealm = uName, (uRealm ~= "" and uRealm) or fRealm
    elseif fName ~= "" then
        rawName, rawRealm = fName, (fRealm ~= "" and fRealm) or uRealm
    else
        rawName, rawRealm = uName, uRealm
    end
    if IsUnknownUnitName(rawName) then return nil end

    local shortKey, cleanName, cleanRealm, fullDisplay = self:NormalizeName(rawName, rawRealm)
    if shortKey == "" then return nil end
    if (not allowSelf) and self:IsSelfKey(shortKey) then return nil end

    if str_find(shortKey, " ", 1, true) then
        local fk = self:GetFirstNameKey(shortKey)
        if fk ~= "" and fk ~= shortKey then
            self:UpgradeShortKeyToFullName(fk, shortKey, cleanName)
        end
    else
        local resolvedKey, resolvedClean, resolvedRealm, resolvedFull = self:ResolveExistingKey(shortKey)
        if resolvedKey ~= "" and str_find(resolvedKey, " ", 1, true) then
            shortKey, cleanName, cleanRealm, fullDisplay = resolvedKey, resolvedClean, resolvedRealm, resolvedFull
        end
    end

    local guid = SafeStr(UnitGUID, u)
    if guid ~= "" and str_sub(guid, 1, 7) ~= "Player-" then
        guid = ""
    end

    local classLoc, classFile = SafePairStr(UnitClass, u)
    local raceLoc, raceFile = SafePairStr(UnitRace, u)
    local sex = SafeCallNum(UnitSex, u)
    local lvl = SafeCallNum(UnitLevel, u)
    local faction = SafeStr(UnitFactionGroup, u)
    local classification = SafeStr(UnitClassification, u)

    local guildName, guildRankName, guildRankIndex = "", "", nil
    if type(GetGuildInfo) == "function" then
        local okG, gName, gRank, gIdx = pcall(GetGuildInfo, u)
        if okG then
            guildName = SafeStrVal(gName)
            guildRankName = SafeStrVal(gRank)
            guildRankIndex = SafeNum(gIdx)
        end
    end

    local pvpRankNum, pvpRankName = ResolvePVPRank(u)

    local curHP = SafeCallNum(UnitHealth, u)
    local maxHP = SafeCallNum(UnitHealthMax, u)
    local powerType = nil
    local powerToken = ""
    if type(UnitPowerType) == "function" then
        local okPT, ptNum, ptTok = pcall(UnitPowerType, u)
        if okPT then
            powerType = SafeNum(ptNum)
            powerToken = SafeStrVal(ptTok)
        end
    end
    local curPower = SafeCallNum(UnitPower, u)
    local maxPower = SafeCallNum(UnitPowerMax, u)
    local powerName = (powerType and self.POWER_NAMES[powerType]) or (powerToken ~= "" and CapitalizeName(powerToken)) or ""
    local rangeBand = EstimateUnitRangeBand(u)
    local loc = self:CapturePlayerLocation()
    local nowMono = (type(GetTime) == "function" and GetTime()) or 0

    local snap = self.intelCache[shortKey] or { key = shortKey }
    snap.key = shortKey
    snap.name = cleanName
    if cleanRealm ~= "" then snap.realm = cleanRealm end
    snap.fullName = (snap.realm and snap.realm ~= "") and (cleanName .. "-" .. snap.realm) or fullDisplay
    if guid ~= "" then
        snap.guid = guid
        self.intelByGUID[guid] = shortKey
    end
    if classLoc ~= "" then snap.classLoc = classLoc end
    if classFile ~= "" then snap.classFile = classFile end
    if raceLoc ~= "" then snap.raceLoc = raceLoc end
    if raceFile ~= "" then snap.raceFile = raceFile end
    if sex == 2 or sex == 3 then snap.sex = sex end
    if (not snap.classFile or snap.classFile == "") and guid ~= "" then
        self:EnrichFromPlayerGUID(guid, snap)
    end
    if lvl and lvl > 0 then
        snap.level = math_max(tonumber(snap.level) or 0, lvl)
        snap.isSkullLevel = false
    elseif lvl == -1 then
        if not (type(snap.level) == "number" and snap.level > 0) then
            snap.level = -1
            snap.isSkullLevel = true
        end
    end
    if faction ~= "" then snap.faction = faction end
    if classification ~= "" then snap.classification = classification end
    if guildName ~= "" then
        snap.guildName = guildName
        snap.guildRankName = guildRankName
        snap.guildRankIndex = guildRankIndex
    end
    if pvpRankNum and pvpRankNum > 0 then snap.pvpRankNum = pvpRankNum end
    if pvpRankName ~= "" then snap.pvpRankName = pvpRankName end
    if maxHP and maxHP > 100 then snap.maxHP = maxHP end
    snap.curHP = (maxHP and maxHP > 100 and curHP) or nil
    if powerType ~= nil then snap.powerType = powerType end
    if powerName ~= "" then snap.powerName = powerName end
    if maxPower and maxPower > 0 and (powerType ~= 0 or maxPower > 100) then
        snap.maxPower = maxPower
        snap.curPower = curPower
    end
    snap.rangeBand = rangeBand
    snap.lastUnitToken = u
    snap.lastSeenMono = nowMono
    snap.lastZone = loc.zone
    snap.lastSubZone = loc.subZone
    snap.lastMapID = loc.mapID
    snap.lastX = loc.x
    snap.lastY = loc.y
    self.intelCache[shortKey] = snap

    -- Hostile Engagement & Corpse Revenge Tracking
    local myFaction = SafeStr(UnitFactionGroup, "player")
    local isEnemy = SafeBool(UnitIsEnemy, "player", u)
        or SafeBool(UnitCanAttack, "player", u)
        or (myFaction ~= "" and faction ~= "" and faction ~= myFaction)

    local db = self:GetDB()
    local killRec = db.killers[shortKey]
    local watchRec = db.watchlist[shortKey]

    if isEnemy and not allowSelf then
        local h = self.recentHostiles[shortKey]
        local prevAliveMono = h and h.lastAliveMono or nil
        if not h then
            h = { shortKey = shortKey, name = cleanName, realm = cleanRealm }
            self.recentHostiles[shortKey] = h
        end
        MergePulledStats(h, snap)
        h.lastHostileSeenAt = nowMono
        h.lastUnitToken = u
        h.zone = loc.zone
        h.subZone = loc.subZone
        h.mapID = loc.mapID
        h.x = loc.x
        h.y = loc.y

        local tgtUnit = u .. "target"
        if SafeBool(UnitExists, tgtUnit) and SafeBool(UnitIsUnit, tgtUnit, "player") then
            h.lastTargetedMeAt = nowMono
        end
        if SafeBool(UnitAffectingCombat, u) then
            h.lastInCombatAt = nowMono
        end

        local isDeadNow = SafeBool(UnitIsDeadOrGhost, u) or (curHP == 0 and maxHP and maxHP > 0)
        if isDeadNow then
            if (killRec or watchRec) and prevAliveMono and (nowMono - prevAliveMono) <= 25.0 then
                self:RecordRevengeKill(shortKey, cleanName, "Slain Nearby")
            end
        else
            h.lastAliveMono = nowMono
        end
        PruneRecentHostiles(nowMono)
    end

    -- Persist updated character stats if already in Kill Ledger or Watchlist
    if killRec then
        MergePulledStats(killRec, snap)
    end
    if watchRec then
        MergePulledStats(watchRec, snap)
    end

    -- Live-upgrade open 3D Alert / Dossier whenever a direct unit token is acquired
    if self.currentAlertKey == shortKey then
        self.currentAlertUnit = u
        self:NotifyUI("LIVE_UNIT_UPGRADE", {
            key = shortKey,
            unit = u,
            source = sourceLabel or "Unit",
            rec = self:GetUnifiedDossier(shortKey),
        })
    elseif self.selectedDossierKey == shortKey then
        self:NotifyUI("DOSSIER_UNIT_REFRESH", {
            key = shortKey,
            unit = u,
            rec = self:GetUnifiedDossier(shortKey),
        })
    end

    -- Subsystem C: 6-Layer NPCScan-Style Auto-Scanner Trigger
    if (not allowSelf) and self:IsScannerEnabled() then
        local matchedWatchKey = self:FindWatchMatchKey(shortKey, cleanName)
        if matchedWatchKey then
            self:OnWatchedCharacterDetected(matchedWatchKey, u, sourceLabel or "Unit Scan", snap, loc)
        end
    end

    return snap
end

-- ERR-111: Fast <0.05 ms O(1) pre-filter for 0.45s multi-token & *target radar sweeps.
-- Skips expensive GetGuildInfo / CapturePlayerLocation for non-watched BG bystanders!
function FN:QuickMatchOrTrackUnit(u, sourceLabel, trackHostileCandidate)
    if type(u) ~= "string" or u == "" then return nil end
    if not SafeBool(UnitExists, u) then return nil end
    if not SafeBool(UnitIsPlayer, u) then return nil end
    if SafeBool(UnitIsUnit, u, "player") then return nil end

    local uName, uRealm = SafePairStr(UnitName, u)
    if IsUnknownUnitName(uName) then uName = "" end
    local fName, fRealm = "", ""
    if not str_find(uName, " ", 1, true) and type(UnitFullName) == "function" then
        fName, fRealm = SafePairStr(UnitFullName, u)
        if IsUnknownUnitName(fName) then fName = "" end
    end
    local rawName, rawRealm = "", ""
    if str_find(uName, " ", 1, true) then
        rawName, rawRealm = uName, (uRealm ~= "" and uRealm) or fRealm
    elseif fName ~= "" then
        rawName, rawRealm = fName, (fRealm ~= "" and fRealm) or uRealm
    else
        rawName, rawRealm = uName, uRealm
    end
    if IsUnknownUnitName(rawName) then return nil end

    local shortKey, cleanName = self:NormalizeName(rawName, rawRealm)
    if shortKey == "" or self:IsSelfKey(shortKey) then return nil end

    local matchedWatchKey = (self:IsScannerEnabled() and self.activeWatchCount > 0)
        and self:FindWatchMatchKey(shortKey, cleanName)
        or nil

    if matchedWatchKey ~= nil then
        return self:PullUnitStats(u, sourceLabel or self:FormatUnitSourceLabel(u))
    end

    if trackHostileCandidate then
        local nowMono = (type(GetTime) == "function" and GetTime()) or 0
        local prevH = self.recentHostiles[shortKey]
        if u == "target" or u == "mouseover" or u == "softenemy" then
            if not prevH or (nowMono - (prevH.lastHostileSeenAt or 0)) >= 2.0 then
                return self:PullUnitStats(u, sourceLabel or self:FormatUnitSourceLabel(u))
            end
        elseif str_sub(u, 1, 9) == "nameplate" and str_sub(u, -6) ~= "target" then
            if (SafeBool(UnitAffectingCombat, "player") or SafeBool(UnitAffectingCombat, u))
                and (SafeBool(UnitIsEnemy, "player", u) or SafeBool(UnitCanAttack, "player", u))
            then
                if not prevH or (nowMono - (prevH.lastHostileSeenAt or 0)) >= 2.5 then
                    return self:PullUnitStats(u, sourceLabel or "Nameplate")
                end
            end
        end
    end
    return nil
end

-- Passive INSPECT_READY enrichment (never spams NotifyInspect; reads only when already inspected)
function FN:OnPassiveInspectReady(inspectGUID)
    local g = SafeStrVal(inspectGUID)
    if g == "" then return end
    local shortKey = self.intelByGUID[g]
    if not shortKey then return end
    local snap = self.intelCache[shortKey]
    if not snap then return end

    if type(GetInspectSpecialization) == "function" and type(GetSpecializationInfoByID) == "function" then
        local specID = SafeCallNum(GetInspectSpecialization, "target")
        if specID and specID > 0 then
            local okS, _, specName = pcall(GetSpecializationInfoByID, specID)
            if okS and not IsSecretVal(specName) and type(specName) == "string" and specName ~= "" then
                snap.specName = specName
            end
        end
    end
    if C_PaperDollInfo and type(C_PaperDollInfo.GetInspectItemLevel) == "function" then
        local ilvl = SafeCallNum(C_PaperDollInfo.GetInspectItemLevel, "target")
        if ilvl and ilvl > 0 then
            snap.inspectIlvl = math_floor(ilvl + 0.5)
        end
    end
    local db = self:GetDB()
    if db.killers[shortKey] then MergePulledStats(db.killers[shortKey], snap) end
    if db.watchlist[shortKey] then MergePulledStats(db.watchlist[shortKey], snap) end
end

-- ============================================================================
-- Unified Dossier Helper (Merges Kill Ledger + Watchlist + Live Intel Cache)
-- ============================================================================

function FN:FindLiveUnitForKey(shortKey)
    if type(shortKey) ~= "string" or shortKey == "" then return nil end
    local wantFirst = self:GetFirstNameKey(shortKey)
    local function MatchesUnit(u)
        if not SafeBool(UnitExists, u) or not SafeBool(UnitIsPlayer, u) then return false end
        local uName, uRealm = SafePairStr(UnitName, u)
        if IsUnknownUnitName(uName) then uName = "" end
        local fName, fRealm = "", ""
        if not str_find(uName, " ", 1, true) and type(UnitFullName) == "function" then
            fName, fRealm = SafePairStr(UnitFullName, u)
            if IsUnknownUnitName(fName) then fName = "" end
        end
        local nm = str_find(uName, " ", 1, true) and uName or ((fName ~= "" and fName) or uName)
        local rl = (fRealm ~= "" and fRealm) or uRealm
        if IsUnknownUnitName(nm) then return false end
        local uk = self:NormalizeName(nm, rl)
        if uk == shortKey then return true end
        if (not str_find(uk, " ", 1, true) or not str_find(shortKey, " ", 1, true)) and self:GetFirstNameKey(uk) == wantFirst then
            return true
        end
        return false
    end

    local directCandidates = {
        "target", "mouseover", "focus", "softenemy", "softfriend", "softinteract",
        "targettarget", "focustarget", "mouseovertarget", "pettarget",
    }
    for i = 1, #directCandidates do
        local u = directCandidates[i]
        if MatchesUnit(u) then
            return u
        end
    end
    for i = 1, 40 do
        local np = NAMEPLATE_TOKENS[i]
        if MatchesUnit(np) then return np end
    end
    for i = 1, 40 do
        local npt = NAMEPLATE_TARGET_TOKENS[i]
        if MatchesUnit(npt) then return npt end
    end
    if SafeBool(IsInRaid) then
        for i = 1, 40 do
            local rt = RAID_TARGET_TOKENS[i]
            if MatchesUnit(rt) then return rt end
        end
        for i = 1, 40 do
            local ru = RAID_TOKENS[i]
            if MatchesUnit(ru) then return ru end
        end
    elseif SafeBool(IsInGroup) then
        for i = 1, 4 do
            local pt = PARTY_TARGET_TOKENS[i]
            if MatchesUnit(pt) then return pt end
        end
        for i = 1, 4 do
            local pu = PARTY_TOKENS[i]
            if MatchesUnit(pu) then return pu end
        end
    end
    for i = 1, 5 do
        local au = ARENA_TOKENS[i]
        if MatchesUnit(au) then return au end
        local at = ARENA_TARGET_TOKENS[i]
        if MatchesUnit(at) then return at end
    end
    return nil
end

function FN:GetUnifiedDossier(nameOrKey)
    local shortKey, cleanName, cleanRealm = self:ResolveExistingKey(nameOrKey)
    if shortKey == "" then return nil end
    local db = self:GetDB()
    local kRec = db.killers[shortKey]
    local wRec = db.watchlist[shortKey]
    local iRec = self.intelCache[shortKey]
    if not kRec and not wRec and not iRec then
        return nil
    end

    local out = {
        key = shortKey,
        name = (wRec and wRec.name) or (kRec and kRec.name) or (iRec and iRec.name) or cleanName,
        realm = (wRec and wRec.realm) or (kRec and kRec.realm) or (iRec and iRec.realm) or cleanRealm or "",
        deathsTo = (kRec and tonumber(kRec.deathsTo)) or (wRec and tonumber(wRec.deathsTo)) or 0,
        revengeKills = math_max((kRec and tonumber(kRec.revengeKills)) or 0, (wRec and tonumber(wRec.revengeKills)) or 0),
        assistsAgainstMe = (kRec and tonumber(kRec.assistsAgainstMe)) or 0,
        isWatched = (wRec ~= nil),
        watchEnabled = (wRec ~= nil and wRec.enabled ~= false),
        sightings = (wRec and tonumber(wRec.sightings)) or 0,
        note = (wRec and wRec.note) or (kRec and kRec.note) or "",
        lastKillingSpell = kRec and kRec.lastKillingSpell or nil,
        lastKillingAmount = kRec and kRec.lastKillingAmount or nil,
        lastKillingCrit = kRec and kRec.lastKillingCrit or false,
        lastKilledMeAt = kRec and kRec.lastKilledMeAt or nil,
        lastSeenAt = (wRec and wRec.lastSeenAt) or (kRec and kRec.lastKilledMeAt) or nil,
        lastZone = (wRec and wRec.lastSeenZone) or (kRec and kRec.lastZone) or (iRec and iRec.lastZone) or nil,
        lastSubZone = (wRec and wRec.lastSeenSubZone) or (kRec and kRec.lastSubZone) or (iRec and iRec.lastSubZone) or nil,
        lastMapID = (wRec and wRec.lastMapID) or (kRec and kRec.lastMapID) or (iRec and iRec.lastMapID) or nil,
        lastX = (wRec and wRec.lastX) or (kRec and kRec.lastX) or (iRec and iRec.lastX) or nil,
        lastY = (wRec and wRec.lastY) or (kRec and kRec.lastY) or (iRec and iRec.lastY) or nil,
        lastSeenSource = wRec and wRec.lastSeenSource or nil,
        knownSpellsUsed = (kRec and kRec.knownSpellsUsed) or {},
        killHistory = (kRec and kRec.killHistory) or {},
    }
    out.deathsToPlayer = out.deathsTo

    if kRec then MergePulledStats(out, kRec) end
    if wRec then MergePulledStats(out, wRec) end
    if iRec then MergePulledStats(out, iRec) end
    self:BackfillRecordClassAndRank(out)
    out.displayRank = self:GetDisplayRank(out)

    if out.realm and out.realm ~= "" then
        out.fullName = out.name .. "-" .. out.realm
    else
        out.fullName = out.name
    end
    return out
end

-- ============================================================================
-- Subsystem B: PvP Death Attribution (C_DeathRecap + 12s Hostile Fallback)
-- ============================================================================

local function FetchBlizzardDeathRecapEvents()
    if C_DeathRecap and type(C_DeathRecap.GetRecapEvents) == "function" then
        local hasOk, hasEv = true, true
        if type(C_DeathRecap.HasRecapEvents) == "function" then
            hasOk, hasEv = pcall(C_DeathRecap.HasRecapEvents)
        end
        if hasOk and (not IsSecretVal(hasEv)) and hasEv ~= false then
            local okE, list = pcall(C_DeathRecap.GetRecapEvents)
            if okE and type(list) == "table" and #list > 0 then
                return list
            end
        end
    end
    if type(DeathRecap_GetEvents) == "function" then
        local okE, list = pcall(DeathRecap_GetEvents)
        if okE and type(list) == "table" and #list > 0 then
            return list
        end
    end
    return nil
end

local function ResolveRecapSpellName(ev)
    if type(ev) ~= "table" then return "Melee" end
    local sName = SafeStrVal(ev.spellName)
    if sName ~= "" then return sName end
    local spellId = SafeNum(ev.spellId)
    if spellId and spellId > 0 then
        if C_Spell and type(C_Spell.GetSpellName) == "function" then
            local n = SafeStr(C_Spell.GetSpellName, spellId)
            if n ~= "" then return n end
        end
        if type(GetSpellInfo) == "function" then
            local n = SafeStr(GetSpellInfo, spellId)
            if n ~= "" then return n end
        end
    end
    local evType = SafeStrVal(ev.event)
    if str_find(str_upper(evType), "SWING", 1, true) then
        return "Melee"
    end
    if ev.environmentalType and SafeStrVal(ev.environmentalType) ~= "" then
        return ""
    end
    return "Attack"
end

local function BuildOrderedRecapIndices(events)
    local n = #events
    local order = {}
    if n == 0 then return order end
    if n == 1 then
        order[1] = 1
        return order
    end
    -- Detect whether events[1] or events[n] is the final fatal blow
    local first = events[1]
    local last = events[n]
    local tFirst = type(first) == "table" and SafeNum(first.timestamp) or nil
    local tLast = type(last) == "table" and SafeNum(last.timestamp) or nil
    local reverseWalk = true -- default: chronological array where events[n] is fatal hit

    if type(first) == "table" and first.tombstone == true and not (type(last) == "table" and last.tombstone == true) then
        reverseWalk = false
    elseif tFirst and tLast and tFirst ~= tLast then
        reverseWalk = (tLast > tFirst)
    end

    if reverseWalk then
        for i = n, 1, -1 do order[#order + 1] = i end
    else
        for i = 1, n do order[#order + 1] = i end
    end
    return order
end

local function PushUniqueSpell(list, spellName)
    if type(list) ~= "table" or type(spellName) ~= "string" or spellName == "" then return end
    if spellName == "PvP Engagement (Fallback)" or spellName == "Attack" then return end
    for i = 1, #list do
        if str_lower(list[i]) == str_lower(spellName) then return end
    end
    tbl_insert(list, 1, spellName)
    while #list > 8 do
        tbl_remove(list)
    end
end

function FN:RecordDeathToPlayer(killerName, killerRealm, killerGUID, spellName, amount, isCrit, pendingDeath, assistants, extraSpells)
    local shortKey, cleanName, cleanRealm, fullDisplay = self:NormalizeName(killerName, killerRealm)
    if shortKey == "" or self:IsSelfKey(shortKey) then return nil end

    if str_find(shortKey, " ", 1, true) then
        local fk = self:GetFirstNameKey(shortKey)
        if fk ~= "" and fk ~= shortKey then
            self:UpgradeShortKeyToFullName(fk, shortKey, cleanName)
        end
    else
        local rKey, rClean, rRealm, rFull = self:ResolveExistingKey(shortKey)
        if rKey ~= "" and str_find(rKey, " ", 1, true) then
            shortKey, cleanName, cleanRealm, fullDisplay = rKey, rClean, rRealm, rFull
        end
    end

    local db = self:GetDB()
    local rec = db.killers[shortKey]
    if type(rec) ~= "table" then
        rec = {
            key = shortKey,
            name = cleanName,
            realm = cleanRealm,
            fullName = fullDisplay,
            deathsTo = 0,
            deathsToPlayer = 0,
            revengeKills = 0,
            assistsAgainstMe = 0,
            knownSpellsUsed = {},
            killHistory = {},
        }
        db.killers[shortKey] = rec
    end

    if cleanName ~= "" then rec.name = cleanName end
    rec.realm = cleanRealm
    rec.fullName = fullDisplay
    if killerGUID and killerGUID ~= "" then
        rec.guid = killerGUID
        self.intelByGUID[killerGUID] = shortKey
        self:EnrichFromPlayerGUID(killerGUID, rec)
        -- If GetPlayerInfoByGUID resolved a two-part Forever name, upgrade key cleanly
        if rec.name and str_find(rec.name, " ", 1, true) then
            local gKey, gClean, gRealm, gFull = self:NormalizeName(rec.name, rec.realm)
            if gKey ~= "" and gKey ~= shortKey then
                self:UpgradeShortKeyToFullName(shortKey, gKey, gClean)
                shortKey, cleanName, cleanRealm, fullDisplay = gKey, gClean, gRealm, gFull
                rec = db.killers[shortKey] or rec
                db.killers[shortKey] = rec
                self.intelByGUID[killerGUID] = shortKey
            end
        end
    end

    local snapHostile = pendingDeath and pendingDeath.hostilesSnap and pendingDeath.hostilesSnap[shortKey]
    if snapHostile then MergePulledStats(rec, snapHostile) end
    if self.intelCache[shortKey] then MergePulledStats(rec, self.intelCache[shortKey]) end

    local deathTs = (pendingDeath and pendingDeath.deathTs) or (type(time) == "function" and time()) or 0
    local loc = (pendingDeath and pendingDeath.loc) or self:CapturePlayerLocation()

    rec.deathsTo = (tonumber(rec.deathsTo) or 0) + 1
    rec.deathsToPlayer = rec.deathsTo
    rec.firstKilledMeAt = rec.firstKilledMeAt or deathTs
    rec.lastKilledMeAt = deathTs
    rec.lastKillingSpell = (type(spellName) == "string" and spellName ~= "") and spellName or "Melee"
    rec.lastKillingAmount = tonumber(amount) or 0
    rec.lastKillingCrit = (isCrit == true)
    rec.lastZone = loc.zone
    rec.lastSubZone = loc.subZone
    rec.lastMapID = loc.mapID
    rec.lastX = loc.x
    rec.lastY = loc.y

    rec.knownSpellsUsed = type(rec.knownSpellsUsed) == "table" and rec.knownSpellsUsed or {}
    if type(extraSpells) == "table" then
        for i = #extraSpells, 1, -1 do
            PushUniqueSpell(rec.knownSpellsUsed, extraSpells[i])
        end
    end
    PushUniqueSpell(rec.knownSpellsUsed, rec.lastKillingSpell)

    rec.killHistory = type(rec.killHistory) == "table" and rec.killHistory or {}
    tbl_insert(rec.killHistory, 1, {
        ts = deathTs,
        zone = loc.zone,
        subZone = loc.subZone,
        mapID = loc.mapID,
        x = loc.x,
        y = loc.y,
        spell = rec.lastKillingSpell,
        amount = rec.lastKillingAmount,
        crit = rec.lastKillingCrit,
    })
    while #rec.killHistory > 10 do
        tbl_remove(rec.killHistory)
    end

    -- ERR-110: Backfill class from GUID or Forever 1.60.1 iconic spells before chat/UI sync
    self:BackfillRecordClassAndRank(rec)

    -- Sync onto watchlist record if tracked
    local wRec = db.watchlist[shortKey]
    if type(wRec) == "table" then
        wRec.deathsTo = rec.deathsTo
        wRec.deathsToPlayer = rec.deathsTo
        MergePulledStats(wRec, rec)
        self:BackfillRecordClassAndRank(wRec)
    end

    -- ERR-110: NEVER create 0x / 0x bystander entries in db.killers for assisting enemy players!
    -- Only enrich existing real killers/revenge records; keep bystanders strictly in-memory.
    if type(assistants) == "table" then
        for aKey, aInfo in pairs(assistants) do
            if aKey ~= shortKey and not self:IsSelfKey(aKey) then
                local aRec = db.killers[aKey]
                if self:IsEligibleKillLedgerRecord(aRec) then
                    aRec.assistsAgainstMe = (tonumber(aRec.assistsAgainstMe) or 0) + 1
                    if aInfo.guid and aInfo.guid ~= "" then
                        aRec.guid = aInfo.guid
                        self:EnrichFromPlayerGUID(aInfo.guid, aRec)
                    end
                    if aInfo.spell and aInfo.spell ~= "" then
                        aRec.knownSpellsUsed = type(aRec.knownSpellsUsed) == "table" and aRec.knownSpellsUsed or {}
                        PushUniqueSpell(aRec.knownSpellsUsed, aInfo.spell)
                    end
                    local aSnap = (pendingDeath and pendingDeath.hostilesSnap and pendingDeath.hostilesSnap[aKey]) or self.intelCache[aKey]
                    if aSnap then MergePulledStats(aRec, aSnap) end
                    self:BackfillRecordClassAndRank(aRec)
                end
            end
        end
    end

    local settings = self:GetSettings()
    if settings.autoWatchOnKill == true and not db.watchlist[shortKey] then
        self:AddToWatchlist(rec.name, "Auto-added after PvP death in " .. tostring(loc.zone), true)
    elseif settings.chatKillPrompt ~= false and not db.watchlist[shortKey] then
        local kbExtra = (rec.lastKillingAmount and rec.lastKillingAmount > 0)
            and (" with " .. tostring(rec.lastKillingSpell) .. " (" .. self:FormatNumber(rec.lastKillingAmount) .. ")")
            or ""
        self:Print("Slain by " .. self:ColorizeName(rec.name, rec.classFile)
            .. " (|cffff4d4d" .. tostring(rec.deathsTo) .. "x|r" .. kbExtra
            .. ")! Open |cfff5a623/nemesis|r or click |cff4cff88[+]|r to hunt them.")
    end

    self.selectedDossierKey = self.selectedDossierKey or shortKey
    self:NotifyUI("KILL_LEDGER_UPDATED", rec)
    return rec
end

function FN:TryResolvePendingDeath(pendingDeath, allowFallback)
    if type(pendingDeath) ~= "table" or pendingDeath.resolved then return false end

    local myGUID = SafeStr(UnitGUID, "player")

    -- 1. Primary Authoritative Source: Blizzard C_DeathRecap
    local events = FetchBlizzardDeathRecapEvents()
    if type(events) == "table" and #events > 0 then
        local order = BuildOrderedRecapIndices(events)
        local primaryKiller = nil
        local primaryExtraSpells = {}
        local assistants = {}

        for idx = 1, #order do
            local ev = events[order[idx]]
            if type(ev) == "table" then
                local srcGUID = SafeStrVal(ev.sourceGUID)
                local srcName = SafeStrVal(ev.sourceName)
                local isSelf = (myGUID ~= "" and srcGUID ~= "" and srcGUID == myGUID)
                local sk, cleanName, cleanRealm = self:NormalizeName(srcName)
                if (not isSelf) and sk ~= "" and self:IsSelfKey(sk) and (srcGUID == "" or srcGUID == myGUID) then
                    isSelf = true
                end

                if not isSelf then
                    local isPlayerGUID = (srcGUID ~= "" and str_sub(srcGUID, 1, 7) == "Player-")
                    local isKnownHostilePlayer = (srcGUID == "" and sk ~= "" and pendingDeath.hostilesSnap and pendingDeath.hostilesSnap[sk] ~= nil)

                    if isPlayerGUID or isKnownHostilePlayer then
                        if isPlayerGUID then
                            local guidSnap = (sk ~= "" and self.intelCache[sk]) or {}
                            self:EnrichFromPlayerGUID(srcGUID, guidSnap)
                            if cleanName == "" and guidSnap.name and guidSnap.name ~= "" then
                                sk, cleanName, cleanRealm = self:NormalizeName(guidSnap.name, guidSnap.realm)
                            elseif guidSnap.name and str_find(guidSnap.name, " ", 1, true) and not str_find(cleanName, " ", 1, true) then
                                sk, cleanName, cleanRealm = self:NormalizeName(guidSnap.name, guidSnap.realm)
                            end
                            if sk ~= "" then
                                guidSnap.key = sk
                                guidSnap.name = (guidSnap.name and guidSnap.name ~= "") and guidSnap.name or cleanName
                                self.intelCache[sk] = MergePulledStats(self.intelCache[sk] or { key = sk }, guidSnap)
                                self.intelByGUID[srcGUID] = sk
                            end
                        end
                        if cleanName == "" and srcGUID ~= "" and self.intelByGUID[srcGUID] then
                            sk = self.intelByGUID[srcGUID]
                            local cached = self.intelCache[sk]
                            cleanName = (cached and cached.name) or CapitalizeName(sk)
                            cleanRealm = (cached and cached.realm) or ""
                        end
                        if sk ~= "" and cleanName ~= "" then
                            local spellName = ResolveRecapSpellName(ev)
                            local amount = SafeNum(ev.amount) or 0
                            local isCrit = (not IsSecretVal(ev.critical)) and (ev.critical == true)
                            if not primaryKiller then
                                primaryKiller = {
                                    key = sk,
                                    name = cleanName,
                                    realm = cleanRealm,
                                    guid = srcGUID,
                                    spell = (spellName ~= "") and spellName or "Melee",
                                    amount = amount,
                                    crit = isCrit,
                                }
                            elseif sk ~= primaryKiller.key and not assistants[sk] then
                                assistants[sk] = {
                                    key = sk,
                                    name = cleanName,
                                    realm = cleanRealm,
                                    guid = srcGUID,
                                    spell = spellName,
                                }
                            elseif sk == primaryKiller.key and spellName ~= "" then
                                primaryExtraSpells[#primaryExtraSpells + 1] = spellName
                            end
                        end
                    end
                end
            end
        end

        if primaryKiller then
            pendingDeath.resolved = true
            assistants[primaryKiller.key] = nil
            local rec = self:RecordDeathToPlayer(
                primaryKiller.name,
                primaryKiller.realm,
                primaryKiller.guid,
                primaryKiller.spell,
                primaryKiller.amount,
                primaryKiller.crit,
                pendingDeath,
                assistants,
                primaryExtraSpells
            )
            if rec then
                self:BackfillRecordClassAndRank(rec)
            end
            return true
        end
    end

    -- 2. Secondary Fallback: 12s Recent Hostile Player Engagement Scorer
    if not allowFallback then return false end

    local bestHostile, bestScore = nil, -999
    local deathMono = pendingDeath.deathMono or 0
    for sk, h in pairs(pendingDeath.hostilesSnap or {}) do
        if not self:IsSelfKey(sk) then
            local age = deathMono - (h.lastHostileSeenAt or 0)
            if age >= -0.5 and age <= 12.0 then
                local score = 100 - (math_max(0, age) * 4)
                if h.lastTargetedMeAt and (deathMono - h.lastTargetedMeAt) <= 6.0 then
                    score = score + 80
                end
                if h.lastInCombatAt and (deathMono - h.lastInCombatAt) <= 8.0 then
                    score = score + 50
                end
                if h.lastUnitToken == "target" then
                    score = score + 25
                end
                if score > bestScore then
                    bestScore = score
                    bestHostile = h
                end
            end
        end
    end

    if bestHostile then
        pendingDeath.resolved = true
        self:RecordDeathToPlayer(
            bestHostile.name,
            bestHostile.realm,
            bestHostile.guid,
            "PvP Engagement (Fallback)",
            0,
            false,
            pendingDeath,
            nil,
            nil
        )
        return true
    end

    pendingDeath.resolved = true
    return false
end

function FN:OnPlayerDead()
    local nowMono = (type(GetTime) == "function" and GetTime()) or 0
    -- Guard against duplicate PLAYER_DEAD bursts within 1.5s of the same death
    if (nowMono - (self._lastDeathMono or -999)) < 1.5 then
        return
    end
    self._lastDeathMono = nowMono

    -- Snapshot current target / mouseover / softenemy right at the instant of death
    self:PullUnitStats("target", "Death Snapshot")
    self:PullUnitStats("mouseover", "Death Snapshot")
    self:PullUnitStats("softenemy", "Death Snapshot")

    local snapHostiles = {}
    for sk, h in pairs(self.recentHostiles) do
        if (nowMono - (h.lastHostileSeenAt or 0)) <= 15.0 then
            local copy = {}
            for fk, fv in pairs(h) do copy[fk] = fv end
            snapHostiles[sk] = copy
        end
    end

    self._deathSeq = (self._deathSeq or 0) + 1
    local pd = {
        id = self._deathSeq,
        resolved = false,
        deathTs = (type(time) == "function" and time()) or 0,
        deathMono = nowMono,
        loc = self:CapturePlayerLocation(),
        hostilesSnap = snapHostiles,
    }
    self._pendingDeaths[pd.id] = pd

    -- Immediately notify UI so alert/guide yields cleanly to Blizzard Release Spirit popup
    self:NotifyUI("PLAYER_DEAD")

    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.40, function()
            FN:TryResolvePendingDeath(pd, false)
        end)
        C_Timer.After(1.25, function()
            FN:TryResolvePendingDeath(pd, true)
            FN._pendingDeaths[pd.id] = nil
        end)
    else
        self:TryResolvePendingDeath(pd, true)
        self._pendingDeaths[pd.id] = nil
    end
end

-- ============================================================================
-- Revenge Kills (CHAT_MSG_COMBAT_HONOR_GAIN + Nearby Enemy Corpse Confirmation)
-- ============================================================================

function FN:RecordRevengeKill(shortKey, rawDisplayName, methodLabel, parsedRankName)
    if type(shortKey) ~= "string" or shortKey == "" then return false end
    local resolvedKey, resolvedClean = self:ResolveExistingKey(rawDisplayName or shortKey)
    if resolvedKey ~= "" then
        if str_find(shortKey, " ", 1, true) and not str_find(resolvedKey, " ", 1, true) then
            self:UpgradeShortKeyToFullName(resolvedKey, shortKey, CapitalizeName(rawDisplayName or shortKey))
        else
            shortKey = resolvedKey
            if (not rawDisplayName or rawDisplayName == "") and resolvedClean ~= "" then
                rawDisplayName = resolvedClean
            end
        end
    end
    local db = self:GetDB()
    local kRec = db.killers[shortKey]
    local wRec = db.watchlist[shortKey]
    if not kRec and not wRec then return false end

    local nowMono = (type(GetTime) == "function" and GetTime()) or 0
    local lastRev = self.lastRevengeByKey[shortKey] or -999
    if (nowMono - lastRev) < 60.0 then
        return false
    end
    self.lastRevengeByKey[shortKey] = nowMono

    local nowTs = (type(time) == "function" and time()) or 0
    local newRev = 1
    if not kRec and wRec then
        -- Tracked Hit List target slain in revenge -> create real Kill Ledger revenge record!
        kRec = {
            key = shortKey,
            name = wRec.name or CapitalizeName(rawDisplayName or shortKey),
            realm = wRec.realm or "",
            fullName = wRec.fullName or wRec.name or CapitalizeName(rawDisplayName or shortKey),
            deathsTo = tonumber(wRec.deathsTo) or 0,
            deathsToPlayer = tonumber(wRec.deathsTo) or 0,
            revengeKills = tonumber(wRec.revengeKills) or 0,
            assistsAgainstMe = 0,
            knownSpellsUsed = {},
            killHistory = {},
        }
        MergePulledStats(kRec, wRec)
        db.killers[shortKey] = kRec
    end
    if kRec then
        kRec.revengeKills = (tonumber(kRec.revengeKills) or 0) + 1
        kRec.lastRevengeAt = nowTs
        if parsedRankName and parsedRankName ~= "" then kRec.pvpRankName = parsedRankName end
        newRev = kRec.revengeKills
    end
    if wRec then
        wRec.revengeKills = kRec and kRec.revengeKills or ((tonumber(wRec.revengeKills) or 0) + 1)
        wRec.lastRevengeAt = nowTs
        if parsedRankName and parsedRankName ~= "" then wRec.pvpRankName = parsedRankName end
        newRev = wRec.revengeKills
    end

    local dispName = (kRec and kRec.name) or (wRec and wRec.name) or CapitalizeName(rawDisplayName or shortKey)
    local classFile = (kRec and kRec.classFile) or (wRec and wRec.classFile)
    local deaths = (kRec and tonumber(kRec.deathsTo)) or (wRec and tonumber(wRec.deathsTo)) or 0
    self:Print("|cff4cff88VENGEANCE!|r Slain " .. self:ColorizeName(dispName, classFile)
        .. " (Killed You: |cffff4d4d" .. tostring(deaths) .. "x|r | Revenge: |cff4cff88" .. tostring(newRev) .. "x|r)!")
    self:NotifyUI("KILL_LEDGER_UPDATED", self:GetUnifiedDossier(shortKey))
    return true
end

function FN:OnCombatHonorGain(msg)
    local text = SafeStrVal(msg)
    if text == "" then return end

    local victimToken = str_match(text, "^(.-)%s+dies,%s*honorable kill")
        or str_match(text, "^(.-)%s+dies[%.,!]?$")
        or str_match(text, "^(.-)%s+dies%s")
    if not victimToken or victimToken == "" then return end

    local rankName = str_match(text, "Rank:%s*([^%(%\r%\n]+)")
    if rankName then rankName = TrimStr(rankName) end

    local shortKey, cleanName = self:NormalizeName(victimToken)
    if shortKey == "" then return end
    self:RecordRevengeKill(shortKey, cleanName, "Honorable Kill", rankName)
end

-- ============================================================================
-- Manual Hit List Management & Subsystem C: 6-Layer NPCScan Auto-Scanner
-- ============================================================================

function FN:AddToWatchlist(rawName, note, silent)
    local shortKey, cleanName, cleanRealm, fullDisplay = self:NormalizeName(rawName)
    if shortKey == "" then
        if not silent then self:Print("Enter a valid character name to add to the Auto-Scanner.") end
        return nil
    end
    if self:IsSelfKey(shortKey) then
        if not silent then self:Print("You cannot add yourself to your Nemesis Hit List.") end
        return nil
    end

    -- Upgrade 1-word add ("Sarrid") if full Forever two-part name ("Sarrid Backwood") is already known
    if not str_find(shortKey, " ", 1, true) then
        local rKey, rClean, rRealm, rFull = self:ResolveExistingKey(shortKey)
        if rKey ~= "" and str_find(rKey, " ", 1, true) then
            shortKey, cleanName, cleanRealm, fullDisplay = rKey, rClean, rRealm, rFull
        end
    else
        local fk = self:GetFirstNameKey(shortKey)
        if fk ~= "" and fk ~= shortKey then
            self:UpgradeShortKeyToFullName(fk, shortKey, cleanName)
        end
    end

    local db = self:GetDB()
    local rec = db.watchlist[shortKey]
    local isNew = (type(rec) ~= "table")
    if isNew then
        rec = {
            key = shortKey,
            name = cleanName,
            realm = cleanRealm,
            fullName = fullDisplay,
            enabled = true,
            addedAt = (type(time) == "function" and time()) or 0,
            sightings = 0,
            deathsTo = 0,
            revengeKills = 0,
            note = "",
        }
        db.watchlist[shortKey] = rec
    else
        rec.enabled = true
        rec.name = cleanName
        rec.realm = cleanRealm
        rec.fullName = fullDisplay
    end

    if type(note) == "string" and TrimStr(note) ~= "" then
        rec.note = TrimStr(note)
    end

    -- Enrich immediately from Kill Ledger or Live Intel Cache if already seen
    if db.killers[shortKey] then
        rec.deathsTo = tonumber(db.killers[shortKey].deathsTo) or 0
        rec.deathsToPlayer = rec.deathsTo
        rec.revengeKills = tonumber(db.killers[shortKey].revengeKills) or 0
        MergePulledStats(rec, db.killers[shortKey])
    end
    if self.intelCache[shortKey] then
        MergePulledStats(rec, self.intelCache[shortKey])
    end
    self:BackfillRecordClassAndRank(rec)

    self:RebuildWatchIndex()
    self:UpdateScannerState()
    self.selectedDossierKey = shortKey

    if not silent then
        self:Print((isNew and "Added " or "Updated ") .. self:ColorizeName(rec.name, rec.classFile)
            .. " on your Auto-Scanner Hit List"
            .. ((rec.note and rec.note ~= "") and (" (" .. rec.note .. ")") or "") .. ".")
    end
    self:NotifyUI("WATCHLIST_UPDATED", rec)

    -- If Scanner is ON and target is already visible right in front of us, scan immediately!
    if self:IsScannerEnabled() then
        local liveUnit = self:FindLiveUnitForKey(shortKey)
        if liveUnit then
            self:PullUnitStats(liveUnit, "Immediate Scan")
        end
    end
    return rec
end

function FN:AddCurrentTargetToWatchlist(note)
    if not SafeBool(UnitExists, "target") or not SafeBool(UnitIsPlayer, "target") then
        self:Print("Target an in-game player character first (or type their name manually).")
        return nil
    end
    if SafeBool(UnitIsUnit, "target", "player") then
        self:Print("Target another player character to add to your Nemesis Hit List.")
        return nil
    end
    local snap = self:PullUnitStats("target", "Manual Target Add")
    if not snap or not snap.name then
        self:Print("Unable to read target player's name right now.")
        return nil
    end
    return self:AddToWatchlist(snap.fullName or snap.name, note, false)
end

function FN:RemoveFromWatchlist(nameOrKey, silent)
    local shortKey = self:ResolveExistingKey(nameOrKey)
    if shortKey == "" then return false end
    local db = self:GetDB()
    local old = db.watchlist[shortKey]
    if not old then return false end
    local disp = self:ColorizeName(old.name, old.classFile)
    db.watchlist[shortKey] = nil
    self.lastAlertByKey[shortKey] = nil
    self:RebuildWatchIndex()
    self:UpdateScannerState()
    if not silent then
        self:Print("Removed " .. disp .. " from your Auto-Scanner Hit List.")
    end
    self:NotifyUI("WATCHLIST_UPDATED", nil)
    return true
end

function FN:SetWatchEnabled(nameOrKey, enabled)
    local shortKey, cleanName = self:ResolveExistingKey(nameOrKey)
    if shortKey == "" then return nil end
    local db = self:GetDB()
    local rec = db.watchlist[shortKey]
    if not rec then
        if enabled then
            return self:AddToWatchlist(cleanName, nil, false)
        end
        return nil
    end
    rec.enabled = (enabled == true)
    self:RebuildWatchIndex()
    self:UpdateScannerState()
    self:NotifyUI("WATCHLIST_UPDATED", rec)
    return rec
end

function FN:ToggleWatchTarget(nameOrKey)
    local shortKey, cleanName = self:ResolveExistingKey(nameOrKey)
    if shortKey == "" then return false end
    local db = self:GetDB()
    local rec = db.watchlist[shortKey]
    if not rec then
        self:AddToWatchlist(cleanName, nil, false)
        return true
    elseif rec.enabled == false then
        self:SetWatchEnabled(shortKey, true)
        self:Print("Auto-Scan |cff4cff88ENABLED|r for " .. self:ColorizeName(rec.name, rec.classFile) .. ".")
        return true
    else
        self:RemoveFromWatchlist(shortKey, false)
        return false
    end
end

function FN:SetNote(nameOrKey, noteText)
    local shortKey = self:ResolveExistingKey(nameOrKey)
    if shortKey == "" then return false end
    local cleanNote = TrimStr(tostring(noteText or ""))
    local db = self:GetDB()
    if db.watchlist[shortKey] then
        db.watchlist[shortKey].note = cleanNote
    end
    if db.killers[shortKey] then
        db.killers[shortKey].note = cleanNote
    end
    self:NotifyUI("WATCHLIST_UPDATED", self:GetUnifiedDossier(shortKey))
    return true
end

function FN:SetScannerEnabled(enabled, silent)
    local s = self:GetSettings()
    s.scannerEnabled = (enabled == true)
    self:UpdateScannerState()
    if not silent then
        self:Print("6-Layer Nemesis Auto-Scanner: "
            .. (s.scannerEnabled and ("|cff4cff88ON|r (" .. tostring(self.activeWatchCount) .. " tracked)") or "|cff9bb3ccOFF (0.00 ms dormant)|r"))
    end
    self:NotifyUI("SCANNER_STATE_UPDATED", s.scannerEnabled)
    if s.scannerEnabled then
        self:SweepVisibleUnits("Scanner Activated")
    end
end

function FN:ToggleScanner(silent)
    self:SetScannerEnabled(not self:IsScannerEnabled(), silent)
end

function FN:IsRadarTickerActive()
    return self._radarTicker ~= nil
end

function FN:StopRadarTicker()
    local tk = self._radarTicker
    self._radarTicker = nil
    if tk and type(tk.Cancel) == "function" then
        pcall(tk.Cancel, tk)
    end
end

function FN:StartRadarTicker()
    if not self:IsScannerEnabled() or self.activeWatchCount == 0 then
        self:StopRadarTicker()
        return
    end
    if self._radarTicker ~= nil then return end
    if C_Timer and type(C_Timer.NewTicker) == "function" then
        local okT, tk = pcall(C_Timer.NewTicker, self.RADAR_TICK_INTERVAL, function()
            FN:RunRadarSweepTick()
        end)
        if okT and tk then
            self._radarTicker = tk
        end
    end
end

function FN:RunRadarSweepTick(reasonOverride)
    if not self:IsScannerEnabled() or self.activeWatchCount == 0 then
        self:StopRadarTicker()
        return
    end

    self:QuickMatchOrTrackUnit("target", reasonOverride or "Target", true)
    self:QuickMatchOrTrackUnit("targettarget", reasonOverride or "Target's Target", false)
    self:QuickMatchOrTrackUnit("focus", reasonOverride or "Focus", false)
    self:QuickMatchOrTrackUnit("focustarget", reasonOverride or "Focus Target", false)
    self:QuickMatchOrTrackUnit("mouseover", reasonOverride or "Mouseover", true)
    self:QuickMatchOrTrackUnit("mouseovertarget", reasonOverride or "Mouseover Target", false)
    self:QuickMatchOrTrackUnit("pettarget", reasonOverride or "Pet Target", false)
    self:QuickMatchOrTrackUnit("softenemy", reasonOverride or "Soft-Enemy", true)
    self:QuickMatchOrTrackUnit("softfriend", reasonOverride or "Soft-Friend", false)
    self:QuickMatchOrTrackUnit("softinteract", reasonOverride or "Soft-Interact", false)

    for i = 1, 40 do
        local np = NAMEPLATE_TOKENS[i]
        local npt = NAMEPLATE_TARGET_TOKENS[i]
        if SafeBool(UnitExists, np) then
            self:QuickMatchOrTrackUnit(np, reasonOverride or "Nameplate", true)
            self:QuickMatchOrTrackUnit(npt, reasonOverride or "Nameplate Target", false)
        elseif SafeBool(UnitExists, npt) then
            self:QuickMatchOrTrackUnit(npt, reasonOverride or "Nameplate Target", false)
        end
    end

    if SafeBool(IsInRaid) then
        for i = 1, 40 do
            local ru = RAID_TOKENS[i]
            local rt = RAID_TARGET_TOKENS[i]
            if SafeBool(UnitExists, ru) then
                self:QuickMatchOrTrackUnit(ru, reasonOverride or "Raid Member", false)
                self:QuickMatchOrTrackUnit(rt, reasonOverride or "Teammate Target", false)
            elseif SafeBool(UnitExists, rt) then
                self:QuickMatchOrTrackUnit(rt, reasonOverride or "Teammate Target", false)
            end
        end
    elseif SafeBool(IsInGroup) then
        for i = 1, 4 do
            local pu = PARTY_TOKENS[i]
            local pt = PARTY_TARGET_TOKENS[i]
            if SafeBool(UnitExists, pu) then
                self:QuickMatchOrTrackUnit(pu, reasonOverride or "Party Member", false)
                self:QuickMatchOrTrackUnit(pt, reasonOverride or "Party Target", false)
            elseif SafeBool(UnitExists, pt) then
                self:QuickMatchOrTrackUnit(pt, reasonOverride or "Party Target", false)
            end
        end
    end

    for i = 1, 5 do
        local au = ARENA_TOKENS[i]
        local at = ARENA_TARGET_TOKENS[i]
        if SafeBool(UnitExists, au) then
            self:QuickMatchOrTrackUnit(au, reasonOverride or "Arena", true)
            self:QuickMatchOrTrackUnit(at, reasonOverride or "Arena Target", false)
        elseif SafeBool(UnitExists, at) then
            self:QuickMatchOrTrackUnit(at, reasonOverride or "Arena Target", false)
        end
    end
end

function FN:SweepVisibleUnits(reasonLabel)
    if not self:IsScannerEnabled() or self.activeWatchCount == 0 then return end
    self:RunRadarSweepTick(reasonLabel)
end

function FN:BroadcastPartySighting(rec, loc)
    local s = self:GetSettings()
    if s.partyAlertSync == false then return end
    if not (C_ChatInfo and type(C_ChatInfo.SendAddonMessage) == "function") then return end
    if not SafeBool(IsInGroup) or SafeBool(IsInRaid) then return end

    local nowMono = (type(GetTime) == "function" and GetTime()) or 0
    if (nowMono - (self.lastRelayByKey[rec.key] or -999)) < 30 then return end
    self.lastRelayByKey[rec.key] = nowMono

    local wire = str_format("SIGHT|%s|%s|%s|%s|%s|%s|%s",
        tostring(rec.name or ""),
        tostring(rec.classFile or ""),
        tostring(rec.level or 0),
        tostring((loc and loc.zone) or rec.lastSeenZone or ""),
        tostring((loc and loc.mapID) or ""),
        tostring((loc and loc.x) or ""),
        tostring((loc and loc.y) or "")
    )
    if #wire <= 240 then
        pcall(C_ChatInfo.SendAddonMessage, self.PREFIX, wire, "PARTY")
    end
end

function FN:OnWatchedCharacterDetected(shortKey, unitToken, sourceLabel, snap, loc, fromPartyRelay)
    if not self:IsScannerEnabled() then return false end
    local watchRec = self.activeWatchIndex[shortKey]
    if not watchRec then return false end

    loc = loc or self:CapturePlayerLocation()
    if snap then
        MergePulledStats(watchRec, snap)
    end

    local nowMono = (type(GetTime) == "function" and GetTime()) or 0
    local cd = tonumber(self:GetSettings().alertCooldownSecs) or 45
    local prevAlert = self.lastAlertByKey[shortKey]

    if prevAlert ~= nil and (nowMono - prevAlert) < cd then
        -- Within anti-spam cooldown: keep coordinates & live 3D model fresh without re-popping sound/counter
        watchRec.lastSeenZone = loc.zone
        watchRec.lastSeenSubZone = loc.subZone
        if loc.mapID then watchRec.lastMapID = loc.mapID end
        if loc.x then watchRec.lastX = loc.x end
        if loc.y then watchRec.lastY = loc.y end
        if unitToken and self.currentAlertKey == shortKey then
            self.currentAlertUnit = unitToken
            self:NotifyUI("LIVE_UNIT_UPGRADE", {
                key = shortKey,
                unit = unitToken,
                source = sourceLabel,
                rec = self:GetUnifiedDossier(shortKey),
            })
        end
        return false
    end

    self.lastAlertByKey[shortKey] = nowMono
    watchRec.sightings = (tonumber(watchRec.sightings) or 0) + 1
    watchRec.lastSeenAt = (type(time) == "function" and time()) or 0
    watchRec.lastSeenZone = loc.zone
    watchRec.lastSeenSubZone = loc.subZone
    watchRec.lastMapID = loc.mapID
    watchRec.lastX = loc.x
    watchRec.lastY = loc.y
    watchRec.lastSeenSource = sourceLabel or "Scanner"

    local dossier = self:GetUnifiedDossier(shortKey)
    self.currentAlertKey = shortKey
    self.currentAlertUnit = unitToken
    self.selectedDossierKey = shortKey

    if not fromPartyRelay then
        self:BroadcastPartySighting(watchRec, loc)
    end

    self:NotifyUI("NEMESIS_DETECTED", {
        key = shortKey,
        rec = dossier,
        unit = unitToken,
        source = sourceLabel or "Auto-Scanner",
        isTest = false,
    })
    return true
end

-- Layer 5: Nearby Emote / Say / Yell Detection (catches stealthed enemy Rogues/Druids nearby!)
function FN:OnNearbyChatOrEmote(event, msg, sender, _, _, _, _, _, _, _, _, _, guid)
    if not self:IsScannerEnabled() or self.activeWatchCount == 0 then return end
    local cleanSender = SafeStrVal(sender)
    if cleanSender == "" then
        local txt = SafeStrVal(msg)
        if txt ~= "" and event == "CHAT_MSG_TEXT_EMOTE" then
            cleanSender = str_match(txt, "^([^%s]+)%s") or ""
        end
    end
    if cleanSender == "" then return end

    local shortKey, cleanName, cleanRealm = self:NormalizeName(cleanSender)
    if shortKey == "" or self:IsSelfKey(shortKey) then return end
    local matchedWatchKey = self:FindWatchMatchKey(shortKey, cleanName)
    if not matchedWatchKey then return end
    shortKey = matchedWatchKey

    local g = SafeStrVal(guid)
    local snap = self.intelCache[shortKey] or { key = shortKey, name = cleanName, realm = cleanRealm }
    if g ~= "" and str_sub(g, 1, 7) == "Player-" then
        snap.guid = g
        self.intelByGUID[g] = shortKey
        self:EnrichFromPlayerGUID(g, snap)
    end
    self.intelCache[shortKey] = snap

    local liveUnit = self:FindLiveUnitForKey(shortKey)
    local srcLabel = (event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL") and "Nearby Speech" or "Nearby Emote"
    self:OnWatchedCharacterDetected(shortKey, liveUnit, srcLabel, snap, self:CapturePlayerLocation(), false)
end

-- Layer 6: Party Addon Message Sighting Relay ("FNEM")
function FN:OnAddonMessage(prefix, message, channel, sender)
    if SafeStrVal(prefix) ~= self.PREFIX then return end
    if not self:IsScannerEnabled() or self:GetSettings().partyAlertSync == false then return end
    local body = SafeStrVal(message)
    if str_sub(body, 1, 6) ~= "SIGHT|" then return end

    local senderShort = self:NormalizeName(sender)
    if senderShort ~= "" and self:IsSelfKey(senderShort) then return end

    local nm, cf, lvlStr, zone, mapStr, xStr, yStr =
        str_match(body, "^SIGHT|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
    if not nm or nm == "" then return end

    local shortKey, cleanName = self:NormalizeName(nm)
    if shortKey == "" then return end
    local matchedWatchKey = self:FindWatchMatchKey(shortKey, cleanName)
    if not matchedWatchKey then return end
    shortKey = matchedWatchKey

    local snap = self.intelCache[shortKey] or { key = shortKey, name = cleanName }
    if cf and cf ~= "" then snap.classFile = cf end
    local lvl = tonumber(lvlStr)
    if lvl and lvl > 0 then snap.level = lvl end
    self.intelCache[shortKey] = snap

    local loc = {
        zone = (zone and zone ~= "") and zone or "Nearby",
        subZone = "",
        mapID = tonumber(mapStr),
        x = tonumber(xStr),
        y = tonumber(yStr),
    }
    local liveUnit = self:FindLiveUnitForKey(shortKey)
    local relayFrom = (senderShort ~= "") and CapitalizeName(senderShort) or "Party"
    self:OnWatchedCharacterDetected(shortKey, liveUnit, "Party (" .. relayFrom .. ")", snap, loc, true)
end

-- ERR-111 Layer 7: Battleground Objective System Announcements (WSG Flag / AB Base / AV Tower)
function FN:OnBattlegroundSystemMessage(event, msg, sender)
    if not self:IsScannerEnabled() or self.activeWatchCount == 0 then return end
    local text = SafeStrVal(msg)
    local cleanSender = SafeStrVal(sender)
    local loc = self:CapturePlayerLocation()
    local triggered = {}

    if cleanSender ~= "" and not IsUnknownUnitName(cleanSender) then
        local sk, cleanName = self:NormalizeName(cleanSender)
        if sk ~= "" and not self:IsSelfKey(sk) then
            local mk = self:FindWatchMatchKey(sk, cleanName)
            if mk then
                triggered[mk] = true
                local wRec = self.activeWatchIndex[mk]
                local snap = self.intelCache[mk] or { key = mk, name = (wRec and wRec.name) or cleanName }
                self.intelCache[mk] = snap
                local liveUnit = self:FindLiveUnitForKey(mk)
                self:OnWatchedCharacterDetected(mk, liveUnit, "BG Objective Alert", snap, loc, false)
            end
        end
    end

    if text == "" then return end
    local lowText = str_lower(text)

    -- 1. Check exact activeWatchIndex keys with strict word boundaries
    for watchKey, watchRec in pairs(self.activeWatchIndex) do
        if not triggered[watchKey] and not self:IsSelfKey(watchKey) then
            if ContainsWordBoundaryPhrase(lowText, watchKey) then
                triggered[watchKey] = true
                local snap = self.intelCache[watchKey] or { key = watchKey, name = watchRec.name, realm = watchRec.realm }
                self.intelCache[watchKey] = snap
                local liveUnit = self:FindLiveUnitForKey(watchKey)
                self:OnWatchedCharacterDetected(watchKey, liveUnit, "BG Objective Alert", snap, loc, false)
            end
        end
    end

    -- 2. Check unambiguous 1-word prefix aliases (e.g. "/nemesis add Sarrid" matching "...picked up by Sarrid Backwood!")
    if type(self.activeWatchPrefixIndex) == "table" then
        for firstKey, watchKey in pairs(self.activeWatchPrefixIndex) do
            if not triggered[watchKey] and not self:IsSelfKey(watchKey) then
                if ContainsWordBoundaryPhrase(lowText, firstKey) then
                    triggered[watchKey] = true
                    local watchRec = self.activeWatchIndex[watchKey]
                    local snap = self.intelCache[watchKey] or { key = watchKey, name = (watchRec and watchRec.name) or CapitalizeName(watchKey) }
                    self.intelCache[watchKey] = snap
                    local liveUnit = self:FindLiveUnitForKey(watchKey)
                    self:OnWatchedCharacterDetected(watchKey, liveUnit, "BG Objective Alert", snap, loc, false)
                end
            end
        end
    end
end

-- ERR-111 Layer 8: Battleground Scoreboard Match Presence Radar (UPDATE_BATTLEFIELD_SCORE)
-- Enriches class/race/faction & prints 1-time per-BG-instance early-warning heads-up WITHOUT
-- touching lastAlertByKey[shortKey] so the full 3D PlayerModel popup still fires on proximity!
function FN:OnUpdateBattlefieldScore()
    if not self:IsScannerEnabled() or self.activeWatchCount == 0 then return end

    local numScores = 0
    if type(GetNumBattlefieldScores) == "function" then
        numScores = SafeCallNum(GetNumBattlefieldScores) or 0
    end
    local hasPvPScoreInfo = (type(C_PvP) == "table" and type(C_PvP.GetScoreInfo) == "function")
    if numScores <= 0 and hasPvPScoreInfo then
        for probe = 1, 80 do
            local okP, inf = pcall(C_PvP.GetScoreInfo, probe)
            if (not okP) or IsSecretVal(inf) or type(inf) ~= "table" then break end
            numScores = probe
        end
    end
    if numScores <= 0 then return end

    local myFaction = SafeStr(UnitFactionGroup, "player")
    local loc = self:CapturePlayerLocation()
    local bgSessionID = tostring(self._bgInstanceSeq or 1) .. ":" .. str_lower(tostring(loc.zone or "bg"))
    local db = self:GetDB()
    local enrichedAny = false

    for i = 1, math_min(numScores, 120) do
        local rawName, guid, factionVal, raceLoc, classLoc, classFile = "", "", nil, "", "", ""

        if hasPvPScoreInfo then
            local okI, info = pcall(C_PvP.GetScoreInfo, i)
            if okI and not IsSecretVal(info) and type(info) == "table" then
                rawName = SafeStrVal(info.name)
                guid = SafeStrVal(info.guid)
                factionVal = SafeVal(info.faction)
                raceLoc = SafeStrVal(info.raceName)
                classLoc = SafeStrVal(info.className)
                classFile = str_upper(SafeStrVal(info.classToken))
            end
        end

        if type(GetBattlefieldScore) == "function" then
            local okS, sName, _, _, _, _, sFaction, a7, a8, a9, a10 = pcall(GetBattlefieldScore, i)
            if okS then
                if rawName == "" then rawName = SafeStrVal(sName) end
                if factionVal == nil then factionVal = SafeVal(sFaction) end
                if not IsSecretVal(a7) and type(a7) == "number" then
                    if raceLoc == "" then raceLoc = SafeStrVal(a8) end
                    if classLoc == "" then classLoc = SafeStrVal(a9) end
                    if classFile == "" then classFile = str_upper(SafeStrVal(a10)) end
                else
                    if raceLoc == "" then raceLoc = SafeStrVal(a7) end
                    if classLoc == "" then classLoc = SafeStrVal(a8) end
                    if classFile == "" then classFile = str_upper(SafeStrVal(a9)) end
                end
            end
        end

        if not IsUnknownUnitName(rawName) then
            local shortKey, cleanName, cleanRealm = self:NormalizeName(rawName)
            if shortKey ~= "" and not self:IsSelfKey(shortKey) then
                local matchedWatchKey = self:FindWatchMatchKey(shortKey, cleanName)
                if matchedWatchKey then
                    local factionStr = ""
                    if factionVal == 0 or factionVal == "0" or str_lower(tostring(factionVal or "")) == "horde" then
                        factionStr = "Horde"
                    elseif factionVal == 1 or factionVal == "1" or str_lower(tostring(factionVal or "")) == "alliance" then
                        factionStr = "Alliance"
                    end

                    local snap = self.intelCache[matchedWatchKey] or { key = matchedWatchKey }
                    snap.key = matchedWatchKey
                    if str_find(cleanName, " ", 1, true) or not snap.name or snap.name == "" then
                        snap.name = cleanName
                    end
                    if cleanRealm ~= "" then snap.realm = cleanRealm end
                    snap.fullName = (snap.realm and snap.realm ~= "") and (snap.name .. "-" .. snap.realm) or snap.name
                    if guid ~= "" and str_sub(guid, 1, 7) == "Player-" then
                        snap.guid = guid
                        self.intelByGUID[guid] = matchedWatchKey
                    end
                    if classFile ~= "" then
                        snap.classFile = classFile
                        snap.classLoc = (classLoc ~= "" and classLoc) or self.CLASS_LOCALIZED_NAMES[classFile] or snap.classLoc
                    elseif classLoc ~= "" then
                        snap.classLoc = classLoc
                    end
                    if raceLoc ~= "" then snap.raceLoc = raceLoc end
                    if factionStr ~= "" then snap.faction = factionStr end
                    self:BackfillRecordClassAndRank(snap)
                    self.intelCache[matchedWatchKey] = snap

                    local wRec = db.watchlist[matchedWatchKey]
                    if wRec then
                        MergePulledStats(wRec, snap)
                        self:BackfillRecordClassAndRank(wRec)
                    end
                    local kRec = db.killers[matchedWatchKey]
                    if kRec then
                        MergePulledStats(kRec, snap)
                        self:BackfillRecordClassAndRank(kRec)
                    end
                    enrichedAny = true

                    local isEnemyBG = (myFaction == "" or factionStr == "" or factionStr ~= myFaction)
                    if isEnemyBG and self.bgAnnouncedByKey[matchedWatchKey] ~= bgSessionID then
                        self.bgAnnouncedByKey[matchedWatchKey] = bgSessionID
                        local dispName = (wRec and wRec.name) or snap.name or cleanName
                        local cf = (wRec and wRec.classFile) or snap.classFile or classFile
                        local clsDisp = (wRec and wRec.classLoc and wRec.classLoc ~= "" and wRec.classLoc)
                            or (snap.classLoc and snap.classLoc ~= "" and snap.classLoc)
                            or (cf ~= "" and self.CLASS_LOCALIZED_NAMES[cf])
                            or "Player"
                        local plainMsg = str_format(
                            "BG RADAR: Tracked Nemesis %s (%s) is in this Battleground! Auto-scanning nameplates & teammate targets...",
                            tostring(dispName),
                            tostring(clsDisp)
                        )
                        self:Print("|cffffb84dBG RADAR:|r Tracked Nemesis "
                            .. self:ColorizeName(dispName, cf)
                            .. " (" .. tostring(clsDisp) .. ") is in this Battleground! Auto-scanning nameplates & teammate targets...")
                        if RaidNotice_AddMessage and RaidWarningFrame then
                            pcall(RaidNotice_AddMessage, RaidWarningFrame, plainMsg, { r = 1.0, g = 0.72, b = 0.20 })
                        end
                    end
                end
            end
        end
    end

    if enrichedAny then
        self:NotifyUI("WATCHLIST_UPDATED", nil)
    end
end

-- Test Preview (renders player's own live 3D model + live stats anywhere!)
function FN:TriggerTestPreview(targetKeyOrNil)
    local dossier = nil
    local previewUnit = "player"
    if type(targetKeyOrNil) == "string" and targetKeyOrNil ~= "" then
        dossier = self:GetUnifiedDossier(targetKeyOrNil)
        if dossier then
            local lu = self:FindLiveUnitForKey(dossier.key)
            previewUnit = lu or nil
        end
    end
    if not dossier then
        local selfSnap = self:PullUnitStats("player", "Test Preview", true) or {}
        local loc = self:CapturePlayerLocation()
        dossier = {
            key = selfSnap.key or "nemesispreview",
            name = (selfSnap.name and selfSnap.name ~= "") and selfSnap.name or "Dreadstalker",
            realm = selfSnap.realm or "",
            fullName = selfSnap.fullName or selfSnap.name or "Dreadstalker",
            classLoc = (selfSnap.classLoc and selfSnap.classLoc ~= "") and selfSnap.classLoc or "Rogue",
            classFile = (selfSnap.classFile and selfSnap.classFile ~= "") and selfSnap.classFile or "ROGUE",
            raceLoc = (selfSnap.raceLoc and selfSnap.raceLoc ~= "") and selfSnap.raceLoc or "Undead",
            raceFile = selfSnap.raceFile or "Scourge",
            sex = selfSnap.sex or 2,
            level = (selfSnap.level and selfSnap.level > 0) and selfSnap.level or 60,
            faction = selfSnap.faction or "Horde",
            guildName = (selfSnap.guildName and selfSnap.guildName ~= "") and selfSnap.guildName or "Deathstalkers",
            guildRankName = selfSnap.guildRankName or "Centurion",
            pvpRankName = (selfSnap.pvpRankName and selfSnap.pvpRankName ~= "") and selfSnap.pvpRankName or "Centurion",
            curHP = selfSnap.curHP or 4410,
            maxHP = selfSnap.maxHP or 4410,
            powerType = selfSnap.powerType or 3,
            powerName = selfSnap.powerName or "Energy",
            maxPower = selfSnap.maxPower or 100,
            rangeBand = "< 28 yd",
            deathsTo = 3,
            deathsToPlayer = 3,
            revengeKills = 1,
            sightings = 2,
            lastKillingSpell = "Ambush",
            lastKillingAmount = 1540,
            lastKillingCrit = true,
            note = "3D NPCScan Alert Preview (/nemesis test)",
            lastZone = loc.zone,
            lastSubZone = loc.subZone,
            lastMapID = loc.mapID,
            lastX = loc.x or 38.4,
            lastY = loc.y or 71.2,
            isWatched = true,
            watchEnabled = true,
        }
        previewUnit = "player"
    end

    self.currentAlertKey = dossier.key
    self.currentAlertUnit = previewUnit
    self:NotifyUI("NEMESIS_DETECTED", {
        key = dossier.key,
        rec = dossier,
        unit = previewUnit,
        source = "Test Preview",
        isTest = true,
    })
end

function FN:PinLocation(zone, mapID, x, y, labelName)
    local numMap = tonumber(mapID)
    local nx = tonumber(x)
    local ny = tonumber(y)
    if not numMap or not nx or not ny then
        self:Print("No map coordinates recorded yet for " .. tostring(labelName or "this Nemesis") .. ".")
        return false
    end

    local weNS = self.wowEngineNS or _G.WOWEngine
    if type(weNS) == "table" and weNS.MapPins and type(weNS.MapPins.SetManualPin) == "function" then
        local okW = pcall(weNS.MapPins.SetManualPin, weNS.MapPins, numMap, nx / 100, ny / 100, "Nemesis: " .. tostring(labelName or "Target"))
        if okW then
            self:Print(str_format("Pinned %s at %s (%.1f, %.1f).", tostring(labelName or "Nemesis"), tostring(zone or "Map"), nx, ny))
            return true
        end
    end

    if TomTom and type(TomTom.AddWaypoint) == "function" then
        local okT = pcall(TomTom.AddWaypoint, TomTom, numMap, nx / 100, ny / 100, {
            title = "Nemesis: " .. tostring(labelName or "Target"),
        })
        if okT then
            self:Print(str_format("Added TomTom waypoint for %s at %s (%.1f, %.1f).", tostring(labelName or "Nemesis"), tostring(zone or "Map"), nx, ny))
            return true
        end
    end

    if C_Map and type(C_Map.SetUserWaypoint) == "function" and UiMapPoint and type(UiMapPoint.CreateFromCoordinates) == "function" then
        local okPt, pt = pcall(UiMapPoint.CreateFromCoordinates, numMap, nx / 100, ny / 100)
        if okPt and pt then
            pcall(C_Map.SetUserWaypoint, pt)
            if C_SuperTrack and type(C_SuperTrack.SetSuperTrackedUserWaypoint) == "function" then
                pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            end
            self:Print(str_format("Pinned map waypoint for %s at %s (%.1f, %.1f).", tostring(labelName or "Nemesis"), tostring(zone or "Map"), nx, ny))
            return true
        end
    end

    self:Print(str_format("Last sighting for %s: %s (%.1f, %.1f).", tostring(labelName or "Nemesis"), tostring(zone or "Unknown"), nx, ny))
    return true
end

function FN:PrintStatus()
    local db = self:GetDB()
    local kCount, totalDeaths, totalRev = 0, 0, 0
    for _, r in pairs(db.killers) do
        if self:IsEligibleKillLedgerRecord(r) then
            kCount = kCount + 1
            totalDeaths = totalDeaths + (tonumber(r.deathsTo) or 0)
            totalRev = totalRev + (tonumber(r.revengeKills) or 0)
        end
    end
    local npOn = self:AreEnemyNameplatesEnabled()
    local coneOn = (db.settings.enableSoftEnemyCone == true)
    local tickerOn = self:IsRadarTickerActive()
    self:Print(str_format(
        "v%s | Scanner: %s (%d active, Radar: %s) | Nameplates (V): %s | 45-yd Cone: %s | Kill Ledger: %d players (%d PvP deaths, %d revenge kills).",
        self.VERSION,
        self:IsScannerEnabled() and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r",
        self.activeWatchCount,
        tickerOn and "|cff4cff880.45s Active|r" or "|cff9bb3cc0.00ms Dormant|r",
        npOn and "|cff4cff88ON|r" or "|cffffb84dOFF (Press V)|r",
        coneOn and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r",
        kCount,
        totalDeaths,
        totalRev
    ))
end

-- ============================================================================
-- Event Wiring (Zero Forbidden Events; Scanner-Only Events Unregistered When OFF)
-- ============================================================================

local coreEvtFrame = CreateFrame("Frame")
local scanOnlyEvtFrame = CreateFrame("Frame")

local CORE_EVENTS = {
    "ADDON_LOADED",
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_TARGET_CHANGED",
    "PLAYER_FOCUS_CHANGED",
    "UPDATE_MOUSEOVER_UNIT",
    "NAME_PLATE_UNIT_ADDED",
    "UNIT_NAME_UPDATE",
    "UNIT_TARGET",
    "UNIT_FLAGS",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD",
    "CHAT_MSG_COMBAT_HONOR_GAIN",
    "INSPECT_READY",
}

local SCANNER_ONLY_EVENTS = {
    "PLAYER_SOFT_ENEMY_CHANGED",
    "PLAYER_SOFT_FRIEND_CHANGED",
    "PLAYER_SOFT_INTERACT_CHANGED",
    "UNIT_AURA",
    "UNIT_SPELLCAST_START",
    "CHAT_MSG_BG_SYSTEM_ALLIANCE",
    "CHAT_MSG_BG_SYSTEM_HORDE",
    "CHAT_MSG_BG_SYSTEM_NEUTRAL",
    "UPDATE_BATTLEFIELD_SCORE",
    "CHAT_MSG_TEXT_EMOTE",
    "CHAT_MSG_EMOTE",
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
    "CHAT_MSG_ADDON",
}

for i = 1, #CORE_EVENTS do
    pcall(coreEvtFrame.RegisterEvent, coreEvtFrame, CORE_EVENTS[i])
end

function FN:UpdateScannerState()
    if self:IsScannerEnabled() and self.activeWatchCount > 0 then
        for i = 1, #SCANNER_ONLY_EVENTS do
            pcall(scanOnlyEvtFrame.RegisterEvent, scanOnlyEvtFrame, SCANNER_ONLY_EVENTS[i])
        end
        self:StartRadarTicker()
        self:CheckNameplateDiagnosticTip()
    else
        scanOnlyEvtFrame:UnregisterAllEvents()
        self:StopRadarTicker()
    end
    self:SyncSoftEnemyConeCVar()
end

coreEvtFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        local loadedName = SafeStrVal(arg1)
        if loadedName == "" or loadedName == FN.ADDON_NAME or loadedName == "ForeverNemesis" or loadedName == "WOWEngine" or loadedName == "WOWEngine_ForeverNemesis" then
            local db = FN:GetDB()
            FN:MigrateDB(db)
            FN:RebuildWatchIndex()
        end
    elseif event == "PLAYER_LOGIN" then
        FN._loginReady = true
        local db = FN:GetDB()
        FN:MigrateDB(db)
        FN:RebuildWatchIndex()
        if C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FN.PREFIX)
        end
        FN:UpdateScannerState()
        FN:NotifyUI("LOGIN_READY")
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        if event == "PLAYER_ENTERING_WORLD" then
            FN._bgInstanceSeq = (FN._bgInstanceSeq or 0) + 1
            FN.bgAnnouncedByKey = {}
        end
        FN:UpdateScannerState()
        FN:NotifyUI("ZONE_UPDATED")
        if FN:IsScannerEnabled() and FN.activeWatchCount > 0 then
            if event == "PLAYER_ENTERING_WORLD" and type(IsInInstance) == "function" and type(RequestBattlefieldScoreData) == "function" then
                local okIn, inInst, instType = pcall(IsInInstance)
                if okIn and not IsSecretVal(inInst) and inInst == true and SafeStrVal(instType) == "pvp" then
                    pcall(RequestBattlefieldScoreData)
                end
            end
            FN:SweepVisibleUnits("Zone Scan")
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        FN:PullUnitStats("target", "Target")
        if FN:IsScannerEnabled() and FN.activeWatchCount > 0 then
            FN:QuickMatchOrTrackUnit("targettarget", "Target's Target", false)
        end
    elseif event == "PLAYER_FOCUS_CHANGED" then
        FN:PullUnitStats("focus", "Focus")
        if FN:IsScannerEnabled() and FN.activeWatchCount > 0 then
            FN:QuickMatchOrTrackUnit("focustarget", "Focus Target", false)
        end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        FN:PullUnitStats("mouseover", "Mouseover")
        if FN:IsScannerEnabled() and FN.activeWatchCount > 0 then
            FN:QuickMatchOrTrackUnit("mouseovertarget", "Mouseover Target", false)
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        local u = SafeStrVal(arg1)
        if u ~= "" then
            FN:PullUnitStats(u, "Nameplate")
            if FN:IsScannerEnabled() and FN.activeWatchCount > 0 then
                FN:QuickMatchOrTrackUnit(u .. "target", "Nameplate Target", false)
            end
        end
    elseif event == "UNIT_NAME_UPDATE" then
        local u = SafeStrVal(arg1)
        if u ~= "" and u ~= "player" then
            if FN:IsScannerEnabled() and FN.activeWatchCount > 0 then
                local isDirect = (u == "target" or u == "mouseover" or u == "softenemy" or str_sub(u, 1, 9) == "nameplate")
                FN:QuickMatchOrTrackUnit(u, FN:FormatUnitSourceLabel(u), isDirect)
                if str_sub(u, -6) ~= "target" then
                    FN:QuickMatchOrTrackUnit(u .. "target", FN:FormatUnitSourceLabel(u .. "target"), false)
                end
            elseif u == "target" or u == "mouseover" or str_sub(u, 1, 9) == "nameplate" then
                FN:PullUnitStats(u, FN:FormatUnitSourceLabel(u))
            end
        end
    elseif event == "UNIT_TARGET" then
        local u = SafeStrVal(arg1)
        if u ~= "" and u ~= "player" then
            local isDirect = (u == "target" or u == "mouseover" or str_sub(u, 1, 9) == "nameplate")
            if FN:IsScannerEnabled() and FN.activeWatchCount > 0 then
                FN:QuickMatchOrTrackUnit(u, FN:FormatUnitSourceLabel(u), isDirect)
                if str_sub(u, -6) ~= "target" then
                    local tgtTok = u .. "target"
                    FN:QuickMatchOrTrackUnit(tgtTok, FN:FormatUnitSourceLabel(tgtTok), false)
                end
            elseif isDirect then
                FN:PullUnitStats(u, "Unit")
            end
        end
    elseif event == "UNIT_FLAGS" then
        local u = SafeStrVal(arg1)
        if u ~= "" and u ~= "player" and (u == "target" or u == "mouseover" or str_sub(u, 1, 9) == "nameplate") then
            FN:PullUnitStats(u, "Unit State")
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        FN:PullUnitStats("target", "Combat Start")
        FN:PullUnitStats("softenemy", "Soft-Enemy")
        FN:NotifyUI("COMBAT_LOCKDOWN_START")
    elseif event == "PLAYER_REGEN_ENABLED" then
        FN:FlushPendingSoftEnemyCVar()
        FN:PullUnitStats("target", "Combat End")
        FN:NotifyUI("COMBAT_LOCKDOWN_END")
    elseif event == "PLAYER_DEAD" then
        FN:OnPlayerDead()
    elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
        FN:OnCombatHonorGain(arg1)
    elseif event == "INSPECT_READY" then
        FN:OnPassiveInspectReady(arg1)
    end
end)

scanOnlyEvtFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12)
    if not FN:IsScannerEnabled() or FN.activeWatchCount == 0 then return end
    if event == "PLAYER_SOFT_ENEMY_CHANGED" then
        FN:QuickMatchOrTrackUnit("softenemy", "Soft-Enemy", true)
    elseif event == "PLAYER_SOFT_FRIEND_CHANGED" then
        FN:QuickMatchOrTrackUnit("softfriend", "Soft-Friend", false)
    elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
        FN:QuickMatchOrTrackUnit("softinteract", "Soft-Interact", false)
    elseif event == "UNIT_AURA" or event == "UNIT_SPELLCAST_START" then
        local u = SafeStrVal(arg1)
        if u ~= "" and u ~= "player" then
            local isDirect = (u == "target" or u == "mouseover" or u == "softenemy" or str_sub(u, 1, 9) == "nameplate")
            FN:QuickMatchOrTrackUnit(u, FN:FormatUnitSourceLabel(u), isDirect)
            if str_sub(u, -6) ~= "target" then
                FN:QuickMatchOrTrackUnit(u .. "target", FN:FormatUnitSourceLabel(u .. "target"), false)
            end
        end
    elseif event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" or event == "CHAT_MSG_BG_SYSTEM_HORDE" or event == "CHAT_MSG_BG_SYSTEM_NEUTRAL" then
        FN:OnBattlegroundSystemMessage(event, arg1, arg2)
    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
        FN:OnUpdateBattlefieldScore()
    elseif event == "CHAT_MSG_ADDON" then
        FN:OnAddonMessage(arg1, arg2, arg3, arg4)
    else
        FN:OnNearbyChatOrEmote(event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12)
    end
end)

function FN:AttachWOWEngine(weNS)
    if type(weNS) ~= "table" then return end
    self.wowEngineNS = weNS
    weNS.ForeverNemesis = self
    self:GetDB()
    self:NotifyUI("THEME_UPDATED")
end

-- ============================================================================
-- Export Global Single-Instance Bridge & WOWEngine Suite Registration
-- ============================================================================

_G.ForeverNemesisLoaded = true
_G.ForeverNemesis = FN
if type(NS) == "table" then
    NS.ForeverNemesis = FN
end

local fnDescriptor = {
    id = "ForeverNemesis",
    title = "ForeverNemesis",
    version = FN.VERSION,
    standalone = not isWOWEngineHost,
    owner = isWOWEngineHost and "WOWEngine" or FN.ADDON_NAME,
    slash = "/nemesis",
    api = FN,
    attachWOWEngine = function(weNS)
        FN:AttachWOWEngine(weNS)
    end,
}

if isWOWEngineHost and type(NS) == "table" and type(NS.RegisterSuiteModule) == "function" then
    NS:RegisterSuiteModule("ForeverNemesis", fnDescriptor)
else
    _G.WOWEngineModules["ForeverNemesis"] = fnDescriptor
end
