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
FN.VERSION = "1.0.0"
FN.ADDON_NAME = addonName or "ForeverNemesis"
FN.IS_WOWENGINE_HOST = isWOWEngineHost
FN.PREFIX = "FNEM"

FN.SOUND_PRESETS = {
    { id = 8959,  label = "Raid Warning (NPCScan Loud)" },
    { id = 8174,  label = "PvP Flag Taken Horn" },
    { id = 8960,  label = "Ready Check Chime" },
    { id = 11466, label = "Level Up Fanfare" },
}

FN.COOLDOWN_PRESETS = { 20, 45, 90, 180 }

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

local function CapitalizeName(shortName)
    if type(shortName) ~= "string" or shortName == "" then return "" end
    -- Preserve existing mixed-case if user/API provided uppercase beyond char 1; otherwise TitleCase
    local first = str_upper(str_sub(shortName, 1, 1))
    local rest = str_sub(shortName, 2)
    if rest == str_upper(rest) then
        rest = str_lower(rest)
    end
    return first .. rest
end

function FN:NormalizeName(rawName, rawRealm)
    local nm = SafeStrVal(rawName)
    local rl = SafeStrVal(rawRealm)
    nm = TrimStr(nm)
    rl = TrimStr(rl)
    if nm == "" then return "", "", "", "" end

    -- Strip color codes or brackets if pasted from chat
    nm = str_gsub(nm, "|c%x%x%x%x%x%x%x%x", "")
    nm = str_gsub(nm, "|r", "")
    nm = str_gsub(nm, "^%[", "")
    nm = str_gsub(nm, "%]$", "")
    nm = TrimStr(nm)

    local dashPos = str_find(nm, "-", 1, true)
    if dashPos and dashPos > 1 then
        local splitRealm = TrimStr(str_sub(nm, dashPos + 1))
        nm = TrimStr(str_sub(nm, 1, dashPos - 1))
        if rl == "" and splitRealm ~= "" then
            rl = splitRealm
        end
    end
    -- Strip trailing whitespace/words if any invalid characters slipped in
    nm = str_match(nm, "^([^%s]+)") or nm
    if nm == "" then return "", "", "", "" end

    local shortKey = str_lower(nm)
    local cleanShort = CapitalizeName(nm)
    local fullDisplay = (rl ~= "") and (cleanShort .. "-" .. rl) or cleanShort
    return shortKey, cleanShort, rl, fullDisplay
end

function FN:GetPlayerShortKey()
    local pName = SafeStr(UnitName, "player")
    if pName == "" then return "" end
    local k = self:NormalizeName(pName)
    return k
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

local function MergeRecordsTable(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then return end
    for k, v in pairs(src) do
        if type(k) == "string" and type(v) == "table" then
            if type(dst[k]) ~= "table" then
                dst[k] = v
            else
                local d = dst[k]
                if (tonumber(v.deathsTo) or 0) > (tonumber(d.deathsTo) or 0) then
                    d.deathsTo = tonumber(v.deathsTo)
                    d.deathsToPlayer = d.deathsTo
                end
                if (tonumber(v.revengeKills) or 0) > (tonumber(d.revengeKills) or 0) then
                    d.revengeKills = tonumber(v.revengeKills)
                end
                if (tonumber(v.sightings) or 0) > (tonumber(d.sightings) or 0) then
                    d.sightings = tonumber(v.sightings)
                end
                for fk, fv in pairs(v) do
                    if d[fk] == nil or d[fk] == "" then
                        d[fk] = fv
                    end
                end
            end
        end
    end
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
    return root
end

function FN:GetSettings()
    return self:GetDB().settings
end

function FN:IsScannerEnabled()
    return self:GetSettings().scannerEnabled ~= false
end

function FN:RebuildWatchIndex()
    local db = self:GetDB()
    local idx = {}
    local cnt = 0
    for k, rec in pairs(db.watchlist) do
        if type(rec) == "table" then
            local sk, cleanName, rl = self:NormalizeName(rec.name or k, rec.realm)
            if sk ~= "" then
                rec.key = sk
                if not rec.name or rec.name == "" then rec.name = cleanName end
                if (not rec.realm or rec.realm == "") and rl ~= "" then rec.realm = rl end
                if rec.enabled ~= false then
                    rec.enabled = true
                    idx[sk] = rec
                    cnt = cnt + 1
                end
            end
        end
    end
    self.activeWatchIndex = idx
    self.activeWatchCount = cnt
    return cnt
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
        return "Nameplate Range"
    end
    return "In Sight"
end

local function ResolvePVPRank(u)
    local rankNum = SafeCallNum(UnitPVPRank, u)
    local rankName = ""
    if rankNum and rankNum > 0 and type(GetPVPRankInfo) == "function" then
        local rName, rNumber = SafePairStr(GetPVPRankInfo, rankNum)
        if rName ~= "" then
            rankName = rName
        end
        local rn = SafeNum(rNumber)
        if rn and rn > 0 then rankNum = rn end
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

    local rawName, rawRealm = "", ""
    if type(UnitFullName) == "function" then
        rawName, rawRealm = SafePairStr(UnitFullName, u)
    end
    if rawName == "" then
        rawName, rawRealm = SafePairStr(UnitName, u)
    end
    if rawName == "" then return nil end

    local shortKey, cleanName, cleanRealm, fullDisplay = self:NormalizeName(rawName, rawRealm)
    if shortKey == "" then return nil end
    if (not allowSelf) and shortKey == self:GetPlayerShortKey() then return nil end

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
    if (not allowSelf) and self:IsScannerEnabled() and self.activeWatchIndex[shortKey] then
        self:OnWatchedCharacterDetected(shortKey, u, sourceLabel or "Unit Scan", snap, loc)
    end

    return snap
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
    local candidates = { "target", "mouseover", "softenemy" }
    for i = 1, #candidates do
        local u = candidates[i]
        if SafeBool(UnitExists, u) and SafeBool(UnitIsPlayer, u) then
            local nm = SafeStr(UnitName, u)
            if nm ~= "" and self:NormalizeName(nm) == shortKey then
                return u
            end
        end
    end
    for i = 1, 40 do
        local u = "nameplate" .. i
        if SafeBool(UnitExists, u) and SafeBool(UnitIsPlayer, u) then
            local nm = SafeStr(UnitName, u)
            if nm ~= "" and self:NormalizeName(nm) == shortKey then
                return u
            end
        end
    end
    return nil
end

function FN:GetUnifiedDossier(nameOrKey)
    local shortKey, cleanName, cleanRealm = self:NormalizeName(nameOrKey)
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

function FN:RecordDeathToPlayer(killerName, killerRealm, killerGUID, spellName, amount, isCrit, pendingDeath, assistants)
    local shortKey, cleanName, cleanRealm = self:NormalizeName(killerName, killerRealm)
    if shortKey == "" or shortKey == self:GetPlayerShortKey() then return nil end

    local db = self:GetDB()
    local rec = db.killers[shortKey]
    if type(rec) ~= "table" then
        rec = {
            key = shortKey,
            name = cleanName,
            realm = cleanRealm,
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
    if cleanRealm ~= "" then rec.realm = cleanRealm end
    if killerGUID and killerGUID ~= "" then
        rec.guid = killerGUID
        self.intelByGUID[killerGUID] = shortKey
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

    -- Sync onto watchlist record if tracked
    local wRec = db.watchlist[shortKey]
    if type(wRec) == "table" then
        wRec.deathsTo = rec.deathsTo
        wRec.deathsToPlayer = rec.deathsTo
        MergePulledStats(wRec, rec)
    end

    -- Record Assisting Enemy Players without inflating their killing-blow count
    if type(assistants) == "table" then
        for aKey, aInfo in pairs(assistants) do
            if aKey ~= shortKey and aKey ~= self:GetPlayerShortKey() then
                local aRec = db.killers[aKey]
                if type(aRec) ~= "table" then
                    aRec = {
                        key = aKey,
                        name = aInfo.name,
                        realm = aInfo.realm or "",
                        deathsTo = 0,
                        deathsToPlayer = 0,
                        revengeKills = 0,
                        assistsAgainstMe = 0,
                        knownSpellsUsed = {},
                        killHistory = {},
                    }
                    db.killers[aKey] = aRec
                end
                aRec.assistsAgainstMe = (tonumber(aRec.assistsAgainstMe) or 0) + 1
                if aInfo.guid and aInfo.guid ~= "" then aRec.guid = aInfo.guid end
                if aInfo.spell and aInfo.spell ~= "" then
                    aRec.knownSpellsUsed = type(aRec.knownSpellsUsed) == "table" and aRec.knownSpellsUsed or {}
                    PushUniqueSpell(aRec.knownSpellsUsed, aInfo.spell)
                end
                local aSnap = (pendingDeath and pendingDeath.hostilesSnap and pendingDeath.hostilesSnap[aKey]) or self.intelCache[aKey]
                if aSnap then MergePulledStats(aRec, aSnap) end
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
            .. ")! Open |cfff5a623/nemesis|r or click |cff4cff88[+ Scan]|r to hunt them.")
    end

    self.selectedDossierKey = self.selectedDossierKey or shortKey
    self:NotifyUI("KILL_LEDGER_UPDATED", rec)
    return rec
end

function FN:TryResolvePendingDeath(pendingDeath, allowFallback)
    if type(pendingDeath) ~= "table" or pendingDeath.resolved then return false end

    local myGUID = SafeStr(UnitGUID, "player")
    local myKey = self:GetPlayerShortKey()

    -- 1. Primary Authoritative Source: Blizzard C_DeathRecap
    local events = FetchBlizzardDeathRecapEvents()
    if type(events) == "table" and #events > 0 then
        local order = BuildOrderedRecapIndices(events)
        local primaryKiller = nil
        local assistants = {}

        for idx = 1, #order do
            local ev = events[order[idx]]
            if type(ev) == "table" then
                local srcGUID = SafeStrVal(ev.sourceGUID)
                local srcName = SafeStrVal(ev.sourceName)
                local isSelf = (myGUID ~= "" and srcGUID ~= "" and srcGUID == myGUID)
                local sk, cleanName, cleanRealm = self:NormalizeName(srcName)
                if (not isSelf) and sk ~= "" and sk == myKey and (srcGUID == "" or srcGUID == myGUID) then
                    isSelf = true
                end

                if not isSelf then
                    local isPlayerGUID = (srcGUID ~= "" and str_sub(srcGUID, 1, 7) == "Player-")
                    local isKnownHostilePlayer = (srcGUID == "" and sk ~= "" and pendingDeath.hostilesSnap and pendingDeath.hostilesSnap[sk] ~= nil)

                    if isPlayerGUID or isKnownHostilePlayer then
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
                                -- Enrich known spells from earlier hits by the same killer
                                assistants[sk] = assistants[sk] or { spellOnly = spellName }
                            end
                        end
                    end
                end
            end
        end

        if primaryKiller then
            pendingDeath.resolved = true
            local extraSpell = assistants[primaryKiller.key] and assistants[primaryKiller.key].spellOnly
            assistants[primaryKiller.key] = nil
            local rec = self:RecordDeathToPlayer(
                primaryKiller.name,
                primaryKiller.realm,
                primaryKiller.guid,
                primaryKiller.spell,
                primaryKiller.amount,
                primaryKiller.crit,
                pendingDeath,
                assistants
            )
            if rec and extraSpell then
                PushUniqueSpell(rec.knownSpellsUsed, extraSpell)
            end
            return true
        end
    end

    -- 2. Secondary Fallback: 12s Recent Hostile Player Engagement Scorer
    if not allowFallback then return false end

    local bestHostile, bestScore = nil, -999
    local deathMono = pendingDeath.deathMono or 0
    for sk, h in pairs(pendingDeath.hostilesSnap or {}) do
        if sk ~= myKey then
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

    local victimToken = str_match(text, "^([^%s]+) dies, honorable kill")
        or str_match(text, "^([^%s]+) dies")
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
    local shortKey, cleanName, cleanRealm = self:NormalizeName(rawName)
    if shortKey == "" then
        if not silent then self:Print("Enter a valid character name to add to the Auto-Scanner.") end
        return nil
    end
    if shortKey == self:GetPlayerShortKey() then
        if not silent then self:Print("You cannot add yourself to your Nemesis Hit List.") end
        return nil
    end

    local db = self:GetDB()
    local rec = db.watchlist[shortKey]
    local isNew = (type(rec) ~= "table")
    if isNew then
        rec = {
            key = shortKey,
            name = cleanName,
            realm = cleanRealm,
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
        if cleanRealm ~= "" and (not rec.realm or rec.realm == "") then
            rec.realm = cleanRealm
        end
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
    local shortKey = self:NormalizeName(nameOrKey)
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
    local shortKey, cleanName = self:NormalizeName(nameOrKey)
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
    local shortKey, cleanName = self:NormalizeName(nameOrKey)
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
    local shortKey = self:NormalizeName(nameOrKey)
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

function FN:SweepVisibleUnits(reasonLabel)
    if not self:IsScannerEnabled() or self.activeWatchCount == 0 then return end
    self:PullUnitStats("target", reasonLabel or "Target")
    self:PullUnitStats("mouseover", reasonLabel or "Mouseover")
    self:PullUnitStats("softenemy", reasonLabel or "Soft-Enemy")
    for i = 1, 40 do
        local np = "nameplate" .. i
        if SafeBool(UnitExists, np) then
            self:PullUnitStats(np, reasonLabel or "Nameplate")
        end
    end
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
    if shortKey == "" or shortKey == self:GetPlayerShortKey() then return end
    if not self.activeWatchIndex[shortKey] then return end

    local g = SafeStrVal(guid)
    local snap = self.intelCache[shortKey] or { key = shortKey, name = cleanName, realm = cleanRealm }
    if g ~= "" and str_sub(g, 1, 7) == "Player-" then
        snap.guid = g
        self.intelByGUID[g] = shortKey
        if type(GetPlayerInfoByGUID) == "function" then
            local okP, cLoc, cFile, rLoc, rFile, sexNum = pcall(GetPlayerInfoByGUID, g)
            if okP then
                if not IsSecretVal(cLoc) and type(cLoc) == "string" and cLoc ~= "" then snap.classLoc = cLoc end
                if not IsSecretVal(cFile) and type(cFile) == "string" and cFile ~= "" then snap.classFile = cFile end
                if not IsSecretVal(rLoc) and type(rLoc) == "string" and rLoc ~= "" then snap.raceLoc = rLoc end
                if not IsSecretVal(rFile) and type(rFile) == "string" and rFile ~= "" then snap.raceFile = rFile end
                local sx = SafeNum(sexNum)
                if sx == 2 or sx == 3 then snap.sex = sx end
            end
        end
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
    if senderShort ~= "" and senderShort == self:GetPlayerShortKey() then return end

    local nm, cf, lvlStr, zone, mapStr, xStr, yStr =
        str_match(body, "^SIGHT|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
    if not nm or nm == "" then return end

    local shortKey, cleanName = self:NormalizeName(nm)
    if shortKey == "" or not self.activeWatchIndex[shortKey] then return end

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
        kCount = kCount + 1
        totalDeaths = totalDeaths + (tonumber(r.deathsTo) or 0)
        totalRev = totalRev + (tonumber(r.revengeKills) or 0)
    end
    self:Print(str_format(
        "v%s | Scanner: %s (%d active targets) | Kill Ledger: %d players (%d PvP deaths, %d revenge kills).",
        self.VERSION,
        self:IsScannerEnabled() and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r",
        self.activeWatchCount,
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
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_TARGET_CHANGED",
    "UPDATE_MOUSEOVER_UNIT",
    "NAME_PLATE_UNIT_ADDED",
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
    else
        scanOnlyEvtFrame:UnregisterAllEvents()
    end
end

coreEvtFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        FN:GetDB()
        FN:RebuildWatchIndex()
        if C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FN.PREFIX)
        end
        FN:UpdateScannerState()
        FN:NotifyUI("LOGIN_READY")
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        FN:UpdateScannerState()
        FN:NotifyUI("ZONE_UPDATED")
        if FN:IsScannerEnabled() and FN.activeWatchCount > 0 then
            FN:PullUnitStats("target", "Zone Scan")
            FN:PullUnitStats("softenemy", "Soft-Enemy")
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        FN:PullUnitStats("target", "Target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        FN:PullUnitStats("mouseover", "Mouseover")
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        local u = SafeStrVal(arg1)
        if u ~= "" then
            FN:PullUnitStats(u, "Nameplate")
        end
    elseif event == "UNIT_TARGET" then
        local u = SafeStrVal(arg1)
        if u ~= "" and u ~= "player" then
            FN:PullUnitStats(u, "Unit")
            FN:PullUnitStats(u .. "target", "Party/Raid Target")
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
        FN:PullUnitStats("softenemy", "Soft-Enemy")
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
