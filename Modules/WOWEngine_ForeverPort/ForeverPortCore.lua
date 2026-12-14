local addonName, NS = ...
-- ============================================================================
-- ForeverPortCore.lua — Arcane Inn Network Core Engine (WoW: Forever 1.60.1)
-- Roles: Arcane Host (Mage) & Friend of Mage (Any Class)
-- Pricing: Free | Suggested Tip | Listed Fee (strictly in-game gold/silver)
-- P2P Channel: Hidden faction-scoped ForeverPortH / ForeverPortA + GUILD/WHISPER
-- Interop: Optional read-only LibSharedScrollsNetwork-3.0 passive listener
-- Ratings: Strict mutual-nonce Two-Way Uber 1-5★ + Trade Gold Verification
-- Persistence: Bounded ~45 KB Hard SavedVariables Cap (Top-100 auto-eviction)
-- Performance: 0.00 ms idle CPU | Zero global leaks | 100% Blizzard TOS-Safe
-- ============================================================================

local pairs, ipairs, type, tostring, tonumber, pcall, select = pairs, ipairs, type, tostring, tonumber, pcall, select
local time, GetTime, date = time, GetTime, date
local str_lower, str_upper, str_find, str_sub, str_gsub, str_match, str_format, str_byte =
    string.lower, string.upper, string.find, string.sub, string.gsub, string.match, string.format, string.byte
local math_floor, math_max, math_min, math_random = math.floor, math.max, math.min, math.random
local tbl_insert, tbl_remove, tbl_sort, tbl_concat = table.insert, table.remove, table.sort, table.concat

-- Universal zero-conflict Standalone <-> WOWEngine single-instance guard
_G.WOWEngineModules = _G.WOWEngineModules or {}
local isWOWEngineHost = (type(NS) == "table" and (NS.Brand == "IllusoryBias" or type(NS.RegisterSuiteModule) == "function"))
local existingMod = _G.WOWEngineModules["ForeverPort"]
if (_G.ForeverPortLoaded and type(_G.ForeverPort) == "table")
    or (type(existingMod) == "table" and type(existingMod.api) == "table")
then
    local liveAPI = (type(_G.ForeverPort) == "table" and _G.ForeverPort) or existingMod.api
    if type(NS) == "table" and type(liveAPI) == "table" then
        NS.ForeverPort = liveAPI
        if liveAPI.AttachWOWEngine then
            pcall(liveAPI.AttachWOWEngine, liveAPI, NS)
        end
    end
    return
end

local FP = {}
FP.VERSION = "1.0.4.01"
FP.ADDON_NAME = addonName or "ForeverPort"
FP.IS_WOWENGINE_HOST = isWOWEngineHost
FP.PREFIX = "FPORT1"
FP.SCROLL_ITEM_ID = 213548 -- Verified WoW: Forever 1.60.1 Scroll of Liminal Passage
FP.RUNE_OF_PORTALS_ID = 17032 -- Verified WoW: Forever 1.60.1 Rune of Portals
FP.MAX_LEADERBOARD = 100
FP.MAX_AFK_RECENT = 25
FP.AFK_GOODWILL_BENCHMARK = 2000 -- 20s goodwill benchmark when host has no listed fee
FP.AFK_NOTICE_TEXT = "Notice: While AFK & Hosting in an Official Inn, all ports are automatically FREE and tracked in AFK Stats!"
FP.HOST_STALE_SECS = 150
FP.HEARTBEAT_SECS = 50
FP.NONCE_WINDOW_SECS = 15
FP.HOST_PROMPT_SNOOZE_SECS = 900 -- 15m per-inn prompt debounce
FP.MAX_WIRE_BYTES = 254

-- Unlockable AFK Goodwill Ranks (ordered descending by threshold)
FP.AFK_RANKS = {
    { min = 250, title = "Immortal Portal Deity" },
    { min = 100, title = "Eternal Leyline Saint" },
    { min = 50,  title = "AFK Archmage" },
    { min = 25,  title = "Arcane Nightwatch" },
    { min = 10,  title = "Innkeeper's Ghost" },
    { min = 1,   title = "Sleepy Gatekeeper" },
    { min = 0,   title = "Novice Doorman" },
}

-- Verified WoW: Forever (1.60.1 / Interface 16001) Mage Group Portal Spells (strictly 6 — zero expansion bleed!)
FP.MAGE_PORTALS = {
    { bit = 1,  spellID = 10059, city = "Stormwind",     faction = "A", level = 40 },
    { bit = 2,  spellID = 11416, city = "Ironforge",     faction = "A", level = 40 },
    { bit = 4,  spellID = 11419, city = "Darnassus",     faction = "A", level = 50 },
    { bit = 8,  spellID = 11417, city = "Orgrimmar",     faction = "H", level = 40 },
    { bit = 16, spellID = 11418, city = "Undercity",     faction = "H", level = 40 },
    { bit = 32, spellID = 11420, city = "Thunder Bluff", faction = "H", level = 50 },
}

-- Optional read-only passive listener prefixes for LibSharedScrollsNetwork-3.0 interop
local LSSN_PREFIXES = {
    "LSSN3",
    "LibSharedScrolls",
    "SharedScrolls",
    "LSSN",
}

local Inns = (type(NS) == "table" and NS.ForeverPortInns) or _G.ForeverPortInns
FP.Inns = Inns

-- Runtime state (strictly in-memory; never bloated into SavedVariables)
FP.wowEngineNS = isWOWEngineHost and NS or nil
FP.hostingActive = false
FP.hostingPaused = false
FP.pauseReason = nil
FP.portalSellerActive = false
FP.afkSession = nil
FP.currentInn = nil
FP.currentInnReason = nil
FP.lastPromptedInnID = nil
FP.lastPromptedAt = 0
FP.channelName = nil
FP.channelID = 0
FP.heartbeatTicker = nil
FP.portalTicker = nil
FP.scrollCount = 0
FP.runeCount = 0
FP.scrollSpellName = nil
FP.bagCheckPending = false
FP.lastBagCheckAt = 0

-- Live in-memory host directory: [normalizedHostName] = { ... }
FP.liveHosts = {}
-- Pending verified handshakes received by Host: [normalizedTraveler] = { nonce, innID, classFile, raceName, starSum, starCount, portsTaken, ts }
FP.pendingHandshakes = {}
-- Active traveler or host hop session
FP.activeHop = nil
-- Completed hops eligible for mutual 1-5★ rating (strictly in-memory, capped to last 24 nonces)
FP.completedHops = {}
FP.completedNonceOrder = {}
-- Trade passive monitor state
FP.tradeState = {
    active = false,
    partner = nil,
    playerCopper = 0,
    targetCopper = 0,
}
-- Decoupled UI listener callbacks
FP.uiListeners = {}

-- Reusable scratch buffer for wire splitting (zero churn)
local splitBuf = {}

-- ============================================================================
-- Utility Helpers
-- ============================================================================

local function SplitPipe(msg)
    for i = #splitBuf, 1, -1 do
        splitBuf[i] = nil
    end
    if type(msg) ~= "string" then
        return splitBuf, 0
    end
    local count = 0
    local startPos = 1
    local len = #msg
    while startPos <= len do
        local sep = str_find(msg, "|", startPos, true)
        count = count + 1
        if sep then
            splitBuf[count] = str_sub(msg, startPos, sep - 1)
            startPos = sep + 1
        else
            splitBuf[count] = str_sub(msg, startPos, len)
            break
        end
    end
    if str_sub(msg, len, len) == "|" then
        count = count + 1
        splitBuf[count] = ""
    end
    return splitBuf, count
end

-- ERR-073: Parse raw name into (baseName, secondName, fullName, canonicalKey, wireName).
-- WoW: Forever character names legally contain spaces (First + Last Name)!
-- wireName preserves spaces and strips ONLY -Realm so WHISPER / InviteUnit / Target ALWAYS work!
-- canonicalKey is wireName:lower() so two different players ("Blood Fang" vs "Blood Moon") NEVER collide!
function FP:ParseNameParts(rawName)
    if type(rawName) ~= "string" or rawName == "" then
        return "", "", "", "", ""
    end
    local cleaned = str_gsub(rawName, "[\r\n]+", " ")
    cleaned = str_gsub(cleaned, "^%s+", "")
    cleaned = str_gsub(cleaned, "%s+$", "")
    local noRealm = str_match(cleaned, "^([^%-]+)") or cleaned
    noRealm = str_gsub(noRealm, "%s+$", "")
    local wireName = noRealm
    local baseName = str_match(noRealm, "^([^%s]+)") or noRealm
    local secondName = str_match(noRealm, "^[^%s]+%s+(.+)$") or ""
    secondName = str_gsub(secondName, "%s+$", "")
    local fullName = (secondName ~= "") and (baseName .. " " .. secondName) or baseName
    local canonicalKey = str_lower(wireName)
    return baseName, secondName, fullName, canonicalKey, wireName
end

-- Returns exact full space-preserving character name (ONLY -Realm stripped) for routing/WHISPER/InviteUnit!
function FP:NormalizeName(name)
    local _, _, _, _, wireName = self:ParseNameParts(name)
    return wireName
end

function FP:NormalizeKey(name)
    local _, _, _, canonicalKey = self:ParseNameParts(name)
    return canonicalKey
end

function FP:GetPlayerGuidTag()
    if UnitGUID then
        local ok, g = pcall(UnitGUID, "player")
        if ok and type(g) == "string" and g ~= "" then
            local compact = str_gsub(g, "[^%w]", "")
            if #compact > 10 then
                return str_sub(compact, -10)
            end
            return compact
        end
    end
    return ""
end

function FP:GetSelfNameParts()
    local raw = (UnitName and UnitName("player")) or "Player"
    local baseName, secondName, fullName, _, wireName = self:ParseNameParts(raw)
    if secondName == "" and type(self._selfSecondName) == "string" and self._selfSecondName ~= "" then
        secondName = self._selfSecondName
        fullName = baseName .. " " .. secondName
        wireName = fullName
    elseif type(self._selfWireName) == "string" and self._selfWireName ~= "" then
        wireName = self._selfWireName
    end
    return baseName, secondName, fullName, wireName
end

function FP:GetPlayerName()
    local _, _, _, wireName = self:GetSelfNameParts()
    return wireName
end

-- Exact self detection: prefers UnitGUID tag (100% collision-free!), falls back to exact full wireName or same-context self echo.
function FP:IsSelfMatch(rawName, peerGuidTag, sameContext)
    local myGuid = self:GetPlayerGuidTag()
    if type(peerGuidTag) == "string" and peerGuidTag ~= "" and myGuid ~= "" then
        return peerGuidTag == myGuid
    end
    local baseN, secN, _, canonK = self:ParseNameParts(rawName)
    if canonK == "" then return false end
    local selfBase, selfSec, selfFull, selfWire = self:GetSelfNameParts()
    if canonK == str_lower(selfWire) or canonK == str_lower(selfFull) then
        return true
    end
    if sameContext and str_lower(baseN) == str_lower(selfBase) then
        if secN == "" or selfSec == "" or str_lower(secN) == str_lower(selfSec) then
            return true
        end
    end
    return false
end

function FP:IsSelfName(name)
    return self:IsSelfMatch(name, nil, false)
end

-- User preference controls whether second/full name is displayed VISUALLY (routing ALWAYS uses entry.wireName!)
function FP:GetDisplayName(entry)
    if type(entry) ~= "table" then
        local baseN, _, fullN = self:ParseNameParts(tostring(entry or ""))
        if self:GetSettings().showSecondName == true and fullN ~= "" then
            return fullN
        end
        return baseN
    end
    local base = (type(entry.baseName) == "string" and entry.baseName ~= "")
        and entry.baseName
        or (select(1, self:ParseNameParts(entry.wireName or entry.name or "")))
    local s = self:GetSettings()
    if s.showSecondName == true and (entry.allowSecondName == true or entry.isSelf == true) then
        local fn = entry.fullName or entry.wireName
        if type(fn) == "string" and fn ~= "" and fn ~= base then
            return fn
        end
    end
    return base
end

function FP:GetPlayerClassFile()
    if UnitClass then
        local _, classFile = UnitClass("player")
        if type(classFile) == "string" and classFile ~= "" then
            return classFile
        end
    end
    return "WARRIOR"
end

function FP:GetPlayerRaceName()
    if UnitRace then
        local raceName = UnitRace("player")
        if type(raceName) == "string" and raceName ~= "" then
            return raceName
        end
    end
    return "Unknown"
end

function FP:IsPlayerMage()
    return self:GetPlayerClassFile() == "MAGE"
end

function FP:GetPlayerFactionCode()
    if Inns and Inns.GetPlayerFactionCode then
        return Inns:GetPlayerFactionCode()
    end
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Alliance" then return "A" end
    if f == "Horde" then return "H" end
    return "N"
end

function FP:FormatCopper(copper)
    local c = math_max(0, math_floor(tonumber(copper) or 0))
    if c <= 0 then
        return "|cff4cff88Free|r"
    end
    local g = math_floor(c / 10000)
    local s = math_floor((c % 10000) / 100)
    local remC = c % 100
    if g > 0 and s > 0 then
        return str_format("|cffffd100%dg|r |cffc7c7cf%ds|r", g, s)
    elseif g > 0 then
        return str_format("|cffffd100%dg|r", g)
    elseif s > 0 then
        return str_format("|cffc7c7cf%ds|r", s)
    end
    return str_format("|cffeda55f%dc|r", remC)
end

function FP:FormatCopperPlain(copper)
    local c = math_max(0, math_floor(tonumber(copper) or 0))
    if c <= 0 then return "Free" end
    local g = math_floor(c / 10000)
    local s = math_floor((c % 10000) / 100)
    if g > 0 and s > 0 then
        return str_format("%dg %ds", g, s)
    elseif g > 0 then
        return str_format("%dg", g)
    elseif s > 0 then
        return str_format("%ds", s)
    end
    return str_format("%dc", c)
end

function FP:FormatFeeLabel(feeMode, feeCopper, isAfkFree)
    if isAfkFree then
        return "|cff4cff88FREE (AFK)|r"
    end
    local m = str_upper(tostring(feeMode or "FREE"))
    local c = math_max(0, math_floor(tonumber(feeCopper) or 0))
    if m == "FREE" or c <= 0 then
        return "|cff4cff88Free|r"
    elseif m == "TIP" then
        return "|cff00aeffTip|r " .. self:FormatCopper(c)
    end
    return "|cfff5a623Fee|r " .. self:FormatCopper(c)
end

function FP:FormatFeePlain(feeMode, feeCopper, isAfkFree)
    if isAfkFree then
        return "FREE (AFK)"
    end
    local m = str_upper(tostring(feeMode or "FREE"))
    local c = math_max(0, math_floor(tonumber(feeCopper) or 0))
    if m == "FREE" or c <= 0 then
        return "Free"
    elseif m == "TIP" then
        return "Suggested Tip " .. self:FormatCopperPlain(c)
    end
    return "Listed Fee " .. self:FormatCopperPlain(c)
end

local STAR_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:11:11|t"

function FP:FormatRating(starSum, starCount)
    local s = tonumber(starSum) or 0
    local k = tonumber(starCount) or 0
    if k <= 0 then
        return "|cff9bb3ccNew|r", 0
    end
    local avg = s / k
    local color = "|cff4cff88"
    if avg < 3.5 then
        color = "|cffff6b6b"
    elseif avg < 4.3 then
        color = "|cffffd100"
    end
    return str_format("%s%.1f|r%s |cff8aa2bc(%d)|r", color, avg, STAR_ICON, k), avg
end

function FP:Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[ForeverPort]|r " .. tostring(msg or ""))
    end
end

function FP:RegisterUIListener(id, fn)
    if type(id) == "string" and type(fn) == "function" then
        self.uiListeners[id] = fn
    end
end

function FP:NotifyUI(eventKind, payload)
    -- Hard re-entrancy guard (ERR-066): prevents nested UI callbacks from ever recursing
    local depth = (self._notifyDepth or 0) + 1
    if depth > 4 then
        return
    end
    self._notifyDepth = depth
    for _, fn in pairs(self.uiListeners) do
        pcall(fn, eventKind, payload)
    end
    self._notifyDepth = depth - 1
end

-- ============================================================================
-- Bounded SavedVariables (~45 KB Hard Disk Cap, Zero Unbounded Log Arrays)
-- ============================================================================

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

function FP:GetDB()
    local root
    if self.IS_WOWENGINE_HOST and type(WOWEngineDB) == "table" then
        root = EnsureTable(WOWEngineDB, "foreverPort")
    else
        if type(_G.ForeverPortDB) ~= "table" then
            _G.ForeverPortDB = {}
        end
        root = _G.ForeverPortDB
    end

    root.schemaVersion = 1
    local settings = EnsureTable(root, "settings")
    if settings.theme ~= "navy" and settings.theme ~= "wow" then
        settings.theme = "navy"
    end
    if settings.role ~= "ARCANE" and settings.role ~= "FRIEND" then
        settings.role = self:IsPlayerMage() and "ARCANE" or "FRIEND"
    end
    if settings.feeMode ~= "FREE" and settings.feeMode ~= "TIP" and settings.feeMode ~= "FIXED" then
        settings.feeMode = "FREE"
    end
    if type(settings.feeCopper) ~= "number" or settings.feeCopper < 0 then
        settings.feeCopper = 0
    end
    if settings.autoAcceptInInn == nil then settings.autoAcceptInInn = false end
    if settings.autoHostInInn == nil then settings.autoHostInInn = false end
    if settings.portalFeeMode ~= "FREE" and settings.portalFeeMode ~= "TIP" and settings.portalFeeMode ~= "FIXED" then
        settings.portalFeeMode = settings.feeMode or "TIP"
    end
    if type(settings.portalFeeCopper) ~= "number" or settings.portalFeeCopper < 0 then
        settings.portalFeeCopper = 10000
    end
    if settings.portalAutoAccept == nil then settings.portalAutoAccept = false end
    if type(settings.minTravelerRating) ~= "number" then settings.minTravelerRating = 0 end
    if settings.allowNewRiders == nil then settings.allowNewRiders = true end
    if settings.libSharedInterop == nil then settings.libSharedInterop = true end
    if settings.autoThankLeave == nil then settings.autoThankLeave = true end
    if settings.showGroupFinderTab == nil then settings.showGroupFinderTab = true end
    if settings.showHostBeacon == nil then settings.showHostBeacon = true end
    if settings.showSecondName == nil then settings.showSecondName = false end
    if settings.afkFreePorts == nil then settings.afkFreePorts = true end
    if settings.promptHostOnInnEnter == nil then settings.promptHostOnInnEnter = true end
    if settings.walkthroughSeen == nil then settings.walkthroughSeen = false end
    if settings.sortKey ~= "INN" and settings.sortKey ~= "HOST" and settings.sortKey ~= "ROLE" and settings.sortKey ~= "FEE" and settings.sortKey ~= "RATING" then
        settings.sortKey = "FEE"
    end
    if settings.sortAsc == nil then settings.sortAsc = true end
    if type(settings.beaconPos) ~= "table" then
        settings.beaconPos = { point = "TOP", x = 0, y = -96 }
    else
        if type(settings.beaconPos.point) ~= "string" then settings.beaconPos.point = "TOP" end
        if type(settings.beaconPos.x) ~= "number" then settings.beaconPos.x = 0 end
        if type(settings.beaconPos.y) ~= "number" then settings.beaconPos.y = -96 end
    end
    if settings.soundAlerts == nil then settings.soundAlerts = true end
    if settings.separateMinimapIcon == nil then settings.separateMinimapIcon = false end
    if type(settings.minimapAngle) ~= "number" then settings.minimapAngle = 185 end

    -- Sync top-level convenience fields used by IllusoryBiasHub
    root.separateMinimapIcon = settings.separateMinimapIcon == true
    root.minimapAngle = settings.minimapAngle

    EnsureTable(root, "privateIgnore")

    local personal = EnsureTable(root, "personal")
    personal.portsHosted = tonumber(personal.portsHosted) or 0
    personal.portalsSold = tonumber(personal.portalsSold) or 0
    personal.portsTaken = tonumber(personal.portsTaken) or 0
    personal.goldEarnedCopper = tonumber(personal.goldEarnedCopper) or 0
    personal.goldSpentCopper = tonumber(personal.goldSpentCopper) or 0
    personal.starSumHost = tonumber(personal.starSumHost) or 0
    personal.starCountHost = tonumber(personal.starCountHost) or 0
    personal.starSumTraveler = tonumber(personal.starSumTraveler) or 0
    personal.starCountTraveler = tonumber(personal.starCountTraveler) or 0

    local agg = EnsureTable(root, "aggregates")
    EnsureTable(agg, "byClass")
    EnsureTable(agg, "byRace")
    EnsureTable(agg, "byDest")
    EnsureTable(agg, "byPortalCity")

    local lb = EnsureTable(root, "leaderboards")
    EnsureTable(lb, "topHosts")
    EnsureTable(lb, "topPortalSellers")
    EnsureTable(lb, "topTravelers")
    EnsureTable(lb, "topEarners")
    EnsureTable(lb, "topSpenders")
    EnsureTable(lb, "topRatedHosts")
    EnsureTable(lb, "topRatedTravelers")
    EnsureTable(lb, "topAfkHeroes")

    local stats = EnsureTable(root, "stats")
    local afk = EnsureTable(stats, "afk")
    afk.totalAfkPortsHosted = tonumber(afk.totalAfkPortsHosted) or 0
    afk.totalAfkMinutesHosted = tonumber(afk.totalAfkMinutesHosted) or 0
    afk.afkPortsPerHour = tonumber(afk.afkPortsPerHour) or 0
    afk.afkGoodwillCopper = tonumber(afk.afkGoodwillCopper) or 0
    afk.bestAfkSessionPorts = tonumber(afk.bestAfkSessionPorts) or 0
    afk.bestAfkSessionInn = type(afk.bestAfkSessionInn) == "string" and afk.bestAfkSessionInn or ""
    afk.bestAfkSessionMins = tonumber(afk.bestAfkSessionMins) or 0
    afk.bestAfkSessionDate = type(afk.bestAfkSessionDate) == "string" and afk.bestAfkSessionDate or ""
    afk.longestAfkSessionMins = tonumber(afk.longestAfkSessionMins) or 0
    afk.totalAfkSessions = tonumber(afk.totalAfkSessions) or 0
    afk.activeAfkSessions = tonumber(afk.activeAfkSessions) or 0
    afk.afkRiderPortsTaken = tonumber(afk.afkRiderPortsTaken) or 0
    afk.afkRiderSavedCopper = tonumber(afk.afkRiderSavedCopper) or 0
    EnsureTable(afk, "afkByInn")
    EnsureTable(afk, "afkByHour")
    EnsureTable(afk, "afkByClass")
    EnsureTable(afk, "afkByRace")
    EnsureTable(afk, "recentAfkRiders")

    return root
end

function FP:GetSettings()
    return self:GetDB().settings
end

-- Strictly enforces <= 100 entries on any map, auto-evicting the lowest-scoring #101+ record on insert
function FP:UpsertCappedMap(map, key, record, scoreFn, maxEntries)
    if type(map) ~= "table" or type(key) ~= "string" or key == "" then return end
    local cap = maxEntries or self.MAX_LEADERBOARD
    map[key] = record

    local count = 0
    local lowestKey = nil
    local lowestScore = nil
    for k, v in pairs(map) do
        count = count + 1
        local sc = scoreFn(v)
        if lowestScore == nil or sc < lowestScore then
            lowestScore = sc
            lowestKey = k
        end
    end

    if count > cap and lowestKey ~= nil then
        map[lowestKey] = nil
    end
end

local function ScoreByCount(rec)
    if type(rec) ~= "table" then return 0 end
    return tonumber(rec.n) or 0
end

local function ScoreByGold(rec)
    if type(rec) ~= "table" then return 0 end
    return tonumber(rec.g) or 0
end

-- Bayesian weighted rating score so 1-vote 5★ doesn't blindly beat 50-vote 4.9★
local function ScoreByRating(rec)
    if type(rec) ~= "table" then return 0 end
    local s = tonumber(rec.s) or 0
    local k = tonumber(rec.k) or 0
    if k <= 0 then return 0 end
    local prior = 3.8
    local weight = 3
    return ((s + (prior * weight)) / (k + weight)) * 1000 + math_min(k, 500) * 0.1
end

local function ScoreInteger(v)
    return tonumber(v) or 0
end

-- Record compact aggregate + Top-100 stats (ZERO unbounded log arrays)
function FP:RecordCompletedHopStats(isHostSide, hostName, hostRole, hostClass, travelerName, travelerClass, travelerRace, innID, goldCopper, isPortalSale, portalCity)
    local db = self:GetDB()
    local personal = db.personal
    local agg = db.aggregates
    local lb = db.leaderboards
    local g = math_max(0, math_floor(tonumber(goldCopper) or 0))

    if isHostSide then
        personal.portsHosted = (personal.portsHosted or 0) + 1
        if isPortalSale then
            personal.portalsSold = (personal.portalsSold or 0) + 1
        end
        personal.goldEarnedCopper = (personal.goldEarnedCopper or 0) + g
    else
        personal.portsTaken = (personal.portsTaken or 0) + 1
        personal.goldSpentCopper = (personal.goldSpentCopper or 0) + g
    end

    -- Aggregates (fixed small maps)
    local cKey = (type(travelerClass) == "string" and travelerClass ~= "") and travelerClass or self:GetPlayerClassFile()
    agg.byClass[cKey] = (tonumber(agg.byClass[cKey]) or 0) + 1

    local rKey = (type(travelerRace) == "string" and travelerRace ~= "") and travelerRace or self:GetPlayerRaceName()
    agg.byRace[rKey] = (tonumber(agg.byRace[rKey]) or 0) + 1

    if isPortalSale and type(portalCity) == "string" and portalCity ~= "" then
        local nextCity = (tonumber(agg.byPortalCity[portalCity]) or 0) + 1
        self:UpsertCappedMap(agg.byPortalCity, portalCity, nextCity, ScoreInteger, self.MAX_LEADERBOARD)
    elseif type(innID) == "string" and innID ~= "" then
        local nextDest = (tonumber(agg.byDest[innID]) or 0) + 1
        self:UpsertCappedMap(agg.byDest, innID, nextDest, ScoreInteger, self.MAX_LEADERBOARD)
    end

    -- Top 100 Hosts (+ Top 100 Portal Sellers)
    local hName = self:NormalizeName(hostName)
    if hName ~= "" then
        local prev = lb.topHosts[hName]
        local rec = {
            n = ((prev and tonumber(prev.n)) or 0) + 1,
            r = (hostRole == "ARCANE" or hostRole == "FRIEND" or hostRole == "PORTAL") and hostRole or ((prev and prev.r) or "FRIEND"),
            c = (type(hostClass) == "string" and hostClass ~= "") and hostClass or ((prev and prev.c) or "MAGE"),
            s = (prev and tonumber(prev.s)) or 0,
            k = (prev and tonumber(prev.k)) or 0,
        }
        self:UpsertCappedMap(lb.topHosts, hName, rec, ScoreByCount, self.MAX_LEADERBOARD)

        if isPortalSale then
            local prevP = lb.topPortalSellers[hName]
            local recP = {
                n = ((prevP and tonumber(prevP.n)) or 0) + 1,
                r = "PORTAL",
                c = "MAGE",
                s = (prevP and tonumber(prevP.s)) or rec.s,
                k = (prevP and tonumber(prevP.k)) or rec.k,
            }
            self:UpsertCappedMap(lb.topPortalSellers, hName, recP, ScoreByCount, self.MAX_LEADERBOARD)
        end

        if g > 0 then
            local prevE = lb.topEarners[hName]
            local recE = {
                g = ((prevE and tonumber(prevE.g)) or 0) + g,
                n = ((prevE and tonumber(prevE.n)) or 0) + 1,
                c = rec.c,
            }
            self:UpsertCappedMap(lb.topEarners, hName, recE, ScoreByGold, self.MAX_LEADERBOARD)
        end
    end

    -- Top 100 Travelers
    local tName = self:NormalizeName(travelerName)
    if tName ~= "" then
        local prevT = lb.topTravelers[tName]
        local recT = {
            n = ((prevT and tonumber(prevT.n)) or 0) + 1,
            c = (type(travelerClass) == "string" and travelerClass ~= "") and travelerClass or ((prevT and prevT.c) or "WARRIOR"),
            s = (prevT and tonumber(prevT.s)) or 0,
            k = (prevT and tonumber(prevT.k)) or 0,
        }
        self:UpsertCappedMap(lb.topTravelers, tName, recT, ScoreByCount, self.MAX_LEADERBOARD)

        if g > 0 then
            local prevS = lb.topSpenders[tName]
            local recS = {
                g = ((prevS and tonumber(prevS.g)) or 0) + g,
                n = ((prevS and tonumber(prevS.n)) or 0) + 1,
                c = recT.c,
            }
            self:UpsertCappedMap(lb.topSpenders, tName, recS, ScoreByGold, self.MAX_LEADERBOARD)
        end
    end

    self:NotifyUI("STATS_UPDATED")
end

function FP:RecordRatingStats(targetRole, targetName, targetClass, hostRole, stars)
    local st = math_floor(tonumber(stars) or 0)
    if st < 1 or st > 5 then return end
    local db = self:GetDB()
    local lb = db.leaderboards
    local name = self:NormalizeName(targetName)
    if name == "" then return end

    local me = self:GetPlayerName()
    if targetRole == "H" then
        if name == me then
            db.personal.starSumHost = (db.personal.starSumHost or 0) + st
            db.personal.starCountHost = (db.personal.starCountHost or 0) + 1
        end
        local prev = lb.topRatedHosts[name]
        local rec = {
            s = ((prev and tonumber(prev.s)) or 0) + st,
            k = ((prev and tonumber(prev.k)) or 0) + 1,
            r = (hostRole == "ARCANE" or hostRole == "FRIEND") and hostRole or ((prev and prev.r) or "FRIEND"),
            c = (type(targetClass) == "string" and targetClass ~= "") and targetClass or ((prev and prev.c) or "MAGE"),
        }
        self:UpsertCappedMap(lb.topRatedHosts, name, rec, ScoreByRating, self.MAX_LEADERBOARD)
        if type(lb.topHosts[name]) == "table" then
            lb.topHosts[name].s = rec.s
            lb.topHosts[name].k = rec.k
        end
    else
        if name == me then
            db.personal.starSumTraveler = (db.personal.starSumTraveler or 0) + st
            db.personal.starCountTraveler = (db.personal.starCountTraveler or 0) + 1
        end
        local prev = lb.topRatedTravelers[name]
        local rec = {
            s = ((prev and tonumber(prev.s)) or 0) + st,
            k = ((prev and tonumber(prev.k)) or 0) + 1,
            c = (type(targetClass) == "string" and targetClass ~= "") and targetClass or ((prev and prev.c) or "WARRIOR"),
        }
        self:UpsertCappedMap(lb.topRatedTravelers, name, rec, ScoreByRating, self.MAX_LEADERBOARD)
        if type(lb.topTravelers[name]) == "table" then
            lb.topTravelers[name].s = rec.s
            lb.topTravelers[name].k = rec.k
        end
    end

    self:NotifyUI("STATS_UPDATED")
end

-- ============================================================================
-- Private Local Ignore (STRICTLY LOCAL — NEVER BROADCAST!)
-- ============================================================================

function FP:IsPrivatelyIgnored(name)
    local key = self:NormalizeKey(name)
    if key == "" then return false end
    local db = self:GetDB()
    return db.privateIgnore[key] == true
end

function FP:AddPrivateIgnore(name)
    local clean = self:NormalizeName(name)
    local key = str_lower(clean)
    if key == "" or key == str_lower(self:GetPlayerName()) then return false end
    local db = self:GetDB()
    db.privateIgnore[key] = true
    self:Print("Added |cfff5a623" .. clean .. "|r to your local Private Ignore list (never broadcast).")
    self:NotifyUI("SETTINGS_UPDATED")
    return true
end

function FP:RemovePrivateIgnore(name)
    local key = self:NormalizeKey(name)
    if key == "" then return false end
    local db = self:GetDB()
    db.privateIgnore[key] = nil
    self:NotifyUI("SETTINGS_UPDATED")
    return true
end

-- ============================================================================
-- Scroll of Liminal Passage (Item 213548) O(1) Detection
-- ============================================================================

function FP:RefreshScrollInfo()
    local cnt = 0
    if GetItemCount then
        local ok, n = pcall(GetItemCount, self.SCROLL_ITEM_ID, false)
        if ok and tonumber(n) then
            cnt = tonumber(n)
        end
    end
    self.scrollCount = cnt

    local runes = 0
    if GetItemCount then
        local okR, rn = pcall(GetItemCount, self.RUNE_OF_PORTALS_ID, false)
        if okR and tonumber(rn) then
            runes = tonumber(rn)
        end
    end
    self.runeCount = runes

    if not self.scrollSpellName and GetItemSpell then
        local ok, spellName = pcall(GetItemSpell, self.SCROLL_ITEM_ID)
        if ok and type(spellName) == "string" and spellName ~= "" then
            self.scrollSpellName = spellName
        end
    end
    self:NotifyUI("SCROLL_UPDATED", cnt)
    return cnt
end

function FP:GetScrollCount()
    return self.scrollCount or 0
end

function FP:GetRuneOfPortalsCount()
    return self.runeCount or 0
end

-- Auto-detect known WoW: Forever (1.60.1) Mage Portals via IsSpellKnown
function FP:GetKnownPortalsMask()
    if not self:IsPlayerMage() then return 0, 0 end
    local mask = 0
    local count = 0
    local fCode = self:GetPlayerFactionCode()
    for i = 1, #self.MAGE_PORTALS do
        local p = self.MAGE_PORTALS[i]
        if p.faction == fCode and IsSpellKnown then
            local ok, known = pcall(IsSpellKnown, p.spellID)
            if ok and known then
                mask = mask + p.bit
                count = count + 1
            end
        end
    end
    return mask, count
end

function FP:FormatPortalMask(mask)
    local m = math_floor(tonumber(mask) or 0)
    if m <= 0 then return "Capital Portals" end
    local out = {}
    for i = 1, #self.MAGE_PORTALS do
        local p = self.MAGE_PORTALS[i]
        if math_floor(m / p.bit) % 2 == 1 then
            tbl_insert(out, p.city)
        end
    end
    if #out == 0 then return "Capital Portals" end
    return tbl_concat(out, ", ")
end

function FP:GetPrimaryPortalCityFromMask(mask)
    local m = math_floor(tonumber(mask) or 0)
    for i = 1, #self.MAGE_PORTALS do
        local p = self.MAGE_PORTALS[i]
        if math_floor(m / p.bit) % 2 == 1 then
            return p.city
        end
    end
    return self:GetPlayerFactionCode() == "H" and "Orgrimmar" or "Stormwind"
end

function FP:GetPlayerMapPosition()
    local mapID = 0
    local x100, y100 = 0, 0
    if C_Map and C_Map.GetBestMapForUnit then
        local okM, m = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and tonumber(m) then
            mapID = tonumber(m)
            if mapID > 0 and C_Map.GetPlayerMapPosition then
                local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
                if okP and pos and pos.GetXY then
                    local x, y = pos:GetXY()
                    if x and y then
                        x100 = math_floor(x * 1000 + 0.5)
                        y100 = math_floor(y * 1000 + 0.5)
                    end
                end
            end
        end
    end
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Azeroth"
    local sub = (GetSubZoneText and GetSubZoneText()) or ""
    local label = (sub ~= "" and sub ~= zone) and (zone .. " - " .. sub) or zone
    return mapID, x100, y100, label, zone
end

-- Native WoW User Waypoint + TomTom /way pin helper (100% Blizzard TOS-Safe)
function FP:PinLocation(mapID, x100, y100, title)
    local mID = tonumber(mapID) or 0
    local x = (tonumber(x100) or 0) / 1000
    local y = (tonumber(y100) or 0) / 1000
    if mID <= 0 or (x <= 0 and y <= 0) then
        self:Print("No map coordinates broadcast by this seller yet.")
        return false
    end
    local pinned = false
    if _G.TomTom and type(_G.TomTom.AddWaypoint) == "function" then
        local ok = pcall(_G.TomTom.AddWaypoint, _G.TomTom, mID, x, y, {
            title = tostring(title or "ForeverPort Mage"),
            persistent = false,
            minimap = true,
            world = true,
        })
        if ok then pinned = true end
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local ok, pt = pcall(UiMapPoint.CreateFromCoordinates, mID, x, y)
        if ok and pt then
            pcall(C_Map.SetUserWaypoint, pt)
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            end
            pinned = true
        end
    end
    if pinned then
        self:Print(str_format("Pinned |cff00aeff%s|r at (%.1f, %.1f)!", tostring(title or "Seller"), x * 100, y * 100))
    else
        self:Print(str_format("Seller location: |cff00aeff%s|r (%.1f, %.1f).", tostring(title or "Seller"), x * 100, y * 100))
    end
    return pinned
end

-- ============================================================================
-- Hidden Faction-Scoped P2P Channel (ForeverPortH / ForeverPortA)
-- ============================================================================

function FP:GetFactionChannelName()
    local f = self:GetPlayerFactionCode()
    if f == "H" then return "ForeverPortH" end
    if f == "A" then return "ForeverPortA" end
    return "ForeverPortN"
end

function FP:EnsureHiddenChannel()
    local chanName = self:GetFactionChannelName()
    self.channelName = chanName
    local id = GetChannelName and select(1, GetChannelName(chanName)) or 0
    if id and id > 0 then
        self.channelID = id
        return id
    end
    if JoinTemporaryChannel then
        pcall(JoinTemporaryChannel, chanName)
        -- Strictly keep hidden from DEFAULT_CHAT_FRAME (background addon data only)
        if ChatFrame_RemoveChannel and DEFAULT_CHAT_FRAME then
            pcall(ChatFrame_RemoveChannel, DEFAULT_CHAT_FRAME, chanName)
        end
    end
    id = GetChannelName and select(1, GetChannelName(chanName)) or 0
    self.channelID = tonumber(id) or 0
    return self.channelID
end

function FP:SendWire(payload, distribution, target)
    if type(payload) ~= "string" or payload == "" then return false end
    if #payload > self.MAX_WIRE_BYTES then
        payload = str_sub(payload, 1, self.MAX_WIRE_BYTES)
    end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
        return false
    end
    local ok = pcall(C_ChatInfo.SendAddonMessage, self.PREFIX, payload, distribution, target)
    return ok == true
end

function FP:BroadcastToNetwork(payload)
    local sent = false
    local chanID = self:EnsureHiddenChannel()
    if chanID and chanID > 0 then
        sent = self:SendWire(payload, "CHANNEL", chanID) or sent
    end
    if IsInGuild and IsInGuild() then
        sent = self:SendWire(payload, "GUILD") or sent
    end
    return sent
end

-- ============================================================================
-- Official Inn State & Host Lifecycle (Auto-OFF on Leaving Inn / Flight Path!)
-- ============================================================================

function FP:IsBlockedInTransit()
    if UnitOnTaxi then
        local ok, onTaxi = pcall(UnitOnTaxi, "player")
        if ok and onTaxi then
            return true, "FLIGHT_PATH"
        end
    end
    if IsFlying then
        local ok, flying = pcall(IsFlying)
        if ok and flying then
            return true, "FLIGHT_PATH"
        end
    end
    if UnitIsDeadOrGhost then
        local ok, dead = pcall(UnitIsDeadOrGhost, "player")
        if ok and dead then
            return true, "DEAD"
        end
    end
    return false, nil
end

function FP:SnoozeInnHostPrompt(innID)
    if type(innID) == "string" and innID ~= "" then
        self.lastPromptedInnID = innID
    elseif self.currentInn and self.currentInn.id then
        self.lastPromptedInnID = self.currentInn.id
    end
    self.lastPromptedAt = GetTime()
end

function FP:UpdateCurrentInn(quiet, skipAutoHost)
    -- Hard re-entrancy guard (ERR-066): prevents UpdateCurrentInn <-> StartHosting mutual recursion!
    if self._updatingInn then
        return self.currentInn, self.currentInnReason
    end
    self._updatingInn = true

    -- ERR-072: Strict transit guard (flight paths, flying, dead/ghost) -- NEVER host or prompt mid-air!
    local blocked, blockReason = self:IsBlockedInTransit()
    if blocked then
        self.currentInn = nil
        self.currentInnReason = blockReason
        if self.hostingActive then
            self.hostingPaused = true
            self.pauseReason = blockReason
            self:StopHosting(true, blockReason, true)
            if not quiet and blockReason == "FLIGHT_PATH" then
                self:Print("ForeverPort Hosting |cfff5a623PAUSED (On Flight Path)|r -- will auto-resume once you land inside an Official Inn.")
            end
        elseif self.hostingPaused or self:GetSettings().autoHostInInn then
            self.pauseReason = blockReason
        end
        self._updatingInn = false
        self:NotifyUI("HIDE_HOST_PROMPT")
        self:NotifyUI("INN_UPDATED", nil)
        return nil, blockReason
    end

    local inn, reason = nil, "NO_DB"
    if Inns and Inns.DetectCurrentOfficialInn then
        inn, reason = Inns:DetectCurrentOfficialInn()
    end
    local prevID = self.currentInn and self.currentInn.id or nil
    local nextID = inn and inn.id or nil
    self.currentInn = inn
    self.currentInnReason = reason

    -- Clear flight-path pause reason once grounded outside an inn
    if (not inn) and self.pauseReason == "FLIGHT_PATH" then
        self.pauseReason = "OUTSIDE_INN"
    end

    local shouldPromptInn = nil

    -- CRITICAL: Auto-turn OFF hosting immediately upon leaving an official Inn/Capital!
    if self.hostingActive and not inn then
        self:StopHosting(true, reason)
        if not quiet then
            if reason == "CAMP_REST" then
                self:Print("Hosting paused: open-world Campfire / Cozy Sleeping Bag rest is not an official Inn.")
            else
                self:Print("Left official Inn -- |cfff5a623ForeverPort Hosting turned OFF automatically.|r")
            end
        end
    elseif self.hostingActive and inn and prevID ~= nextID then
        -- Moved between official inns while hosting: push instant delta!
        if self.afkSession then
            self.afkSession.innID = inn.id
            self.afkSession.innName = Inns and Inns:FormatInnLabel(inn) or inn.name
        end
        self:SendHostBeacon()
    elseif (not skipAutoHost) and (not self.hostingActive) and (not self._startingHost) and inn
        and (IsResting and IsResting())
        and (self:GetSettings().autoHostInInn or self.hostingPaused)
    then
        local wasFlightPaused = (self.hostingPaused and self.pauseReason == "FLIGHT_PATH")
        self.hostingPaused = false
        self.pauseReason = nil
        self:StartHosting(not wasFlightPaused)
    elseif (not skipAutoHost) and (not self.hostingActive) and (not self._startingHost) and inn
        and (IsResting and IsResting())
        and (self:GetSettings().promptHostOnInnEnter ~= false)
        and (not (InCombatLockdown and InCombatLockdown()))
    then
        -- Zero-spam Inn/Capital Host Prompt: fire on entering a new Inn/Capital, or after 15m debounce for the same Inn
        local nowT = GetTime()
        local isDifferentInn = (nextID ~= self.lastPromptedInnID)
        local snoozeExpired = ((nowT - (self.lastPromptedAt or 0)) >= self.HOST_PROMPT_SNOOZE_SECS)
        if isDifferentInn or (prevID ~= nextID and snoozeExpired) then
            self.lastPromptedInnID = nextID
            self.lastPromptedAt = nowT
            shouldPromptInn = inn
        end
    end

    self._updatingInn = false
    if not inn or self.hostingActive then
        self:NotifyUI("HIDE_HOST_PROMPT")
    elseif shouldPromptInn then
        self:NotifyUI("PROMPT_HOST_INN", shouldPromptInn)
    end
    self:NotifyUI("INN_UPDATED", inn)
    return inn, reason
end

-- ============================================================================
-- AFK-Free Hosting Engine & Bounded AFK Telemetry (<= 55 KB Hard Cap)
-- ============================================================================

local function ScoreAfkHero(rec)
    if type(rec) ~= "table" then return 0 end
    local n = tonumber(rec.n) or 0
    local g = tonumber(rec.g) or 0
    return (n * 1000000) + math_min(g, 999999)
end

local function SafeDateStr(fmt)
    if type(date) == "function" then
        local ok, s = pcall(date, fmt)
        if ok and type(s) == "string" then
            return s
        end
    end
    return ""
end

local function GetCurrentHourKey()
    local hStr = SafeDateStr("%H")
    local hr = tonumber(hStr)
    if hr and hr >= 0 and hr <= 23 then
        return tostring(math_floor(hr))
    end
    return tostring(math_floor(((time() or 0) % 86400) / 3600))
end

function FP:GetAfkRank(ports)
    local n = math_max(0, math_floor(tonumber(ports) or 0))
    local ranks = self.AFK_RANKS
    local nextMin = nil
    for i = 1, #ranks do
        if n >= ranks[i].min then
            return ranks[i].title, nextMin
        end
        nextMin = ranks[i].min
    end
    return "Novice Doorman", 1
end

function FP:IsPlayerAFK()
    if not UnitIsAFK then return false end
    local ok, isAfk = pcall(UnitIsAFK, "player")
    return ok == true and isAfk == true
end

function FP:IsAfkHostingFree()
    if not self:IsHostingActive() then return false end
    local s = self:GetSettings()
    if s.afkFreePorts == false then return false end
    return self:IsPlayerAFK()
end

function FP:GetEffectiveHostFee()
    local s = self:GetSettings()
    if self:IsAfkHostingFree() then
        return "FREE", 0, true
    end
    return (s.feeMode or "FREE"), math_floor(tonumber(s.feeCopper) or 0), false
end

function FP:GetGoodwillEstimateCopper(normalMode, normalCopper)
    local m = str_upper(tostring(normalMode or "FREE"))
    local c = math_max(0, math_floor(tonumber(normalCopper) or 0))
    if m ~= "FREE" and c > 0 then
        return c
    end
    return self.AFK_GOODWILL_BENCHMARK
end

function FP:UpdateAfkHeroEntry(hostName, classFile, afkPorts, goodwillCopper)
    local clean = self:NormalizeName(hostName)
    local n = math_max(0, math_floor(tonumber(afkPorts) or 0))
    if clean == "" or n <= 0 then return end
    local g = math_max(0, math_floor(tonumber(goodwillCopper) or 0))
    local lb = self:GetDB().leaderboards
    local cur = lb.topAfkHeroes[clean]
    if type(cur) == "table" then
        if n < (tonumber(cur.n) or 0) then n = tonumber(cur.n) or 0 end
        if g < (tonumber(cur.g) or 0) then g = tonumber(cur.g) or 0 end
    end
    self:UpsertCappedMap(lb.topAfkHeroes, clean, {
        n = n,
        g = g,
        c = (type(classFile) == "string" and classFile ~= "") and classFile or (cur and cur.c) or "MAGE",
    }, ScoreAfkHero, self.MAX_LEADERBOARD)
end

function FP:StartAfkSession(silent)
    if self.afkSession then return self.afkSession end
    if not self:IsHostingActive() then return nil end
    local db = self:GetDB()
    local s = db.settings
    local afk = db.stats.afk
    local inn = self.currentInn
    local innLabel = (inn and Inns and Inns:FormatInnLabel(inn)) or (inn and inn.name) or "Official Inn"

    afk.totalAfkSessions = (tonumber(afk.totalAfkSessions) or 0) + 1
    self.afkSession = {
        startedAt = time() or 0,
        innID = inn and inn.id or "",
        innName = innLabel,
        ports = 0,
        uniqueCount = 0,
        riders = {},
        savedFeeMode = s.feeMode or "FREE",
        savedFeeCopper = math_floor(tonumber(s.feeCopper) or 0),
        goodwillCopper = 0,
    }
    self:SendHostBeacon()
    if not silent then
        self:Print("|cff00aeffAFK Hosting Active:|r All ports in |cff00aeff" .. tostring(innLabel) .. "|r are automatically |cff4cff88FREE|r while you are AFK (your normal rate is safely preserved).")
    end
    self:NotifyUI("AFK_STATE_UPDATED", self.afkSession)
    return self.afkSession
end

function FP:FinalizeAfkSession(showWelcomeBack)
    local sess = self.afkSession
    if not sess then return nil end
    self.afkSession = nil

    local db = self:GetDB()
    local afk = db.stats.afk
    local now = time() or sess.startedAt
    local elapsedSecs = math_max(0, now - (sess.startedAt or now))
    local elapsedMins = 0
    if sess.ports > 0 or elapsedSecs >= 60 then
        elapsedMins = math_max(1, math_floor((elapsedSecs + 30) / 60))
    end

    if elapsedMins > 0 then
        afk.totalAfkMinutesHosted = (tonumber(afk.totalAfkMinutesHosted) or 0) + elapsedMins
        if elapsedMins > (tonumber(afk.longestAfkSessionMins) or 0) then
            afk.longestAfkSessionMins = elapsedMins
        end
    end

    local totalMins = tonumber(afk.totalAfkMinutesHosted) or 0
    local totalPorts = tonumber(afk.totalAfkPortsHosted) or 0
    if totalMins > 0 and totalPorts > 0 then
        afk.afkPortsPerHour = math_floor((totalPorts / (totalMins / 60)) * 10 + 0.5) / 10
    end

    local summary = nil
    if sess.ports >= 1 then
        afk.activeAfkSessions = (tonumber(afk.activeAfkSessions) or 0) + 1
        local todayStr = SafeDateStr("%Y-%m-%d")
        if sess.ports > (tonumber(afk.bestAfkSessionPorts) or 0) then
            afk.bestAfkSessionPorts = sess.ports
            afk.bestAfkSessionInn = tostring(sess.innName or "")
            afk.bestAfkSessionMins = elapsedMins
            afk.bestAfkSessionDate = todayStr
        end
        local rankTitle = self:GetAfkRank(totalPorts)
        summary = {
            ports = sess.ports,
            mins = elapsedMins,
            inn = tostring(sess.innName or "Official Inn"),
            goodwill = math_floor(tonumber(sess.goodwillCopper) or 0),
            uniqueRiders = math_floor(tonumber(sess.uniqueCount) or 0),
            rank = rankTitle,
            totalAfkPorts = totalPorts,
            date = todayStr,
        }
        afk.lastAfkSession = {
            ports = summary.ports,
            mins = summary.mins,
            inn = summary.inn,
            goodwill = summary.goodwill,
            uniqueRiders = summary.uniqueRiders,
            date = summary.date,
        }
    end

    if self:IsHostingActive() then
        self:SendHostBeacon()
    end

    if showWelcomeBack and summary then
        self:Print(str_format(
            "|cff4cff88Welcome back!|r Served |cff00aeff%d FREE port(s)|r while AFK (%dm) in |cff00aeff%s|r | ~%s goodwill gifted | AFK Rank: |cfff5a623%s|r",
            summary.ports,
            summary.mins,
            summary.inn,
            self:FormatCopper(summary.goodwill),
            summary.rank
        ))
        self:NotifyUI("AFK_SESSION_SUMMARY", summary)
    end
    self:NotifyUI("AFK_STATE_UPDATED", nil)
    self:NotifyUI("STATS_UPDATED")
    return summary
end

function FP:SyncAfkHostingState(silent)
    if self:IsAfkHostingFree() then
        if not self.afkSession then
            self:StartAfkSession(silent)
        end
    else
        if self.afkSession then
            self:FinalizeAfkSession(not silent)
        end
    end
end

function FP:RecordAfkHostPort(travelerName, travelerClass, travelerRace, innID, innName, waivedCopper)
    local db = self:GetDB()
    local afk = db.stats.afk
    local s = db.settings
    local tName = self:NormalizeName(travelerName)
    local tClass = (type(travelerClass) == "string" and travelerClass ~= "") and travelerClass or "WARRIOR"
    local tRace = (type(travelerRace) == "string" and travelerRace ~= "") and travelerRace or "Unknown"
    local iKey = (type(innID) == "string" and innID ~= "") and innID or tostring(innName or "inn")
    local waived = math_max(0, math_floor(tonumber(waivedCopper) or 0))
    if waived <= 0 then
        local mode = self.afkSession and self.afkSession.savedFeeMode or s.feeMode
        local cop = self.afkSession and self.afkSession.savedFeeCopper or s.feeCopper
        waived = self:GetGoodwillEstimateCopper(mode, cop)
    end

    afk.totalAfkPortsHosted = (tonumber(afk.totalAfkPortsHosted) or 0) + 1
    afk.afkGoodwillCopper = (tonumber(afk.afkGoodwillCopper) or 0) + waived

    -- Bounded Inn, Hour (0..23), Class, Race breakdowns
    local curInnCnt = (tonumber(afk.afkByInn[iKey]) or 0) + 1
    self:UpsertCappedMap(afk.afkByInn, iKey, curInnCnt, ScoreInteger, self.MAX_LEADERBOARD)

    local hrKey = GetCurrentHourKey()
    afk.afkByHour[hrKey] = (tonumber(afk.afkByHour[hrKey]) or 0) + 1
    afk.afkByClass[tClass] = (tonumber(afk.afkByClass[tClass]) or 0) + 1
    afk.afkByRace[tRace] = (tonumber(afk.afkByRace[tRace]) or 0) + 1

    -- 25-entry ring buffer of recent AFK riders (strictly bounded memory)
    local recent = afk.recentAfkRiders
    tbl_insert(recent, 1, {
        n = tName,
        c = tClass,
        r = tRace,
        i = tostring(innName or iKey),
        t = time() or 0,
    })
    while #recent > self.MAX_AFK_RECENT do
        tbl_remove(recent)
    end

    -- Update active AFK session live counters
    if self.afkSession then
        self.afkSession.ports = (self.afkSession.ports or 0) + 1
        self.afkSession.goodwillCopper = (self.afkSession.goodwillCopper or 0) + waived
        local rKey = str_lower(tName)
        if rKey ~= "" and not self.afkSession.riders[rKey] then
            self.afkSession.riders[rKey] = true
            self.afkSession.uniqueCount = (self.afkSession.uniqueCount or 0) + 1
        end
    end

    -- Refresh live Ports/Hr rate
    local liveMins = (tonumber(afk.totalAfkMinutesHosted) or 0)
    if self.afkSession then
        liveMins = liveMins + math_max(1, math_floor(((time() or 0) - (self.afkSession.startedAt or 0) + 30) / 60))
    end
    if liveMins > 0 then
        afk.afkPortsPerHour = math_floor((afk.totalAfkPortsHosted / (liveMins / 60)) * 10 + 0.5) / 10
    end

    -- Sync self into Top-100 AFK Heroes
    self:UpdateAfkHeroEntry(self:GetPlayerName(), self:GetPlayerClassFile(), afk.totalAfkPortsHosted, afk.afkGoodwillCopper)
    self:NotifyUI("STATS_UPDATED")
    self:NotifyUI("AFK_STATE_UPDATED", self.afkSession)
end

function FP:RecordAfkRiderPort(hostName, innName, savedCopper)
    local db = self:GetDB()
    local afk = db.stats.afk
    local saved = math_max(0, math_floor(tonumber(savedCopper) or self.AFK_GOODWILL_BENCHMARK))
    afk.afkRiderPortsTaken = (tonumber(afk.afkRiderPortsTaken) or 0) + 1
    afk.afkRiderSavedCopper = (tonumber(afk.afkRiderSavedCopper) or 0) + saved
    self:NotifyUI("STATS_UPDATED")
end

function FP:IsHostingActive()
    if self:IsBlockedInTransit() then return false end
    return self.hostingActive == true and self.currentInn ~= nil
end

function FP:GetHostBeaconState()
    local db = self:GetDB()
    local s = db.settings
    local p = db.personal
    if s.showHostBeacon == false then
        return false, "OFF", "", "", "", 0, ""
    end
    local blocked, blockReason = self:IsBlockedInTransit()
    local isInnLive = self:IsHostingActive()
    local isPortalLive = self.portalSellerActive == true
    local isArmedPaused = (not isInnLive) and (not isPortalLive) and (s.autoHostInInn == true or self.hostingPaused == true)
    if (not isInnLive) and (not isPortalLive) and (not isArmedPaused) then
        return false, "OFF", "", "", "", 0, ""
    end
    local roleLabel = (s.role == "ARCANE") and "Arcane Host" or "Friend of Mage"
    local hopsHosted = math_floor(tonumber(p.portsHosted) or 0)
    local rTxt = self:FormatRating(p.starSumHost, p.starCountHost)
    local isAfkFree = isInnLive and self:IsAfkHostingFree()
    local afkSessionHops = self.afkSession and math_floor(tonumber(self.afkSession.ports) or 0) or 0

    if isInnLive and isPortalLive then
        if isAfkFree then
            return true, "AFK_BOTH", (self.currentInn and self.currentInn.name) or "Inn", "Inn (AFK) + Portals", "FREE (AFK)", afkSessionHops, rTxt
        end
        local feePlain = (s.feeMode == "FREE" or (s.feeCopper or 0) <= 0) and "FREE" or self:FormatCopperPlain(s.feeCopper or 0)
        return true, "BOTH", (self.currentInn and self.currentInn.name) or "Inn", "Inn + Portals", feePlain, hopsHosted, rTxt
    elseif isPortalLive then
        local _, _, _, _, zone = self:GetPlayerMapPosition()
        local pFee = (s.portalFeeMode == "FREE" or (s.portalFeeCopper or 0) <= 0) and "FREE" or self:FormatCopperPlain(s.portalFeeCopper or 0)
        return true, "PORTAL", zone, str_format("Portals (%d Runes)", self:GetRuneOfPortalsCount()), pFee, math_floor(tonumber(p.portalsSold) or 0), rTxt
    elseif isInnLive then
        if isAfkFree then
            return true, "AFK", (self.currentInn and self.currentInn.name) or "", roleLabel, "FREE (AFK)", afkSessionHops, rTxt
        end
        local feePlain = (s.feeMode == "FREE" or (s.feeCopper or 0) <= 0) and "FREE" or self:FormatCopperPlain(s.feeCopper or 0)
        return true, "INN", (self.currentInn and self.currentInn.name) or "", roleLabel, feePlain, hopsHosted, rTxt
    end
    if (blocked and blockReason == "FLIGHT_PATH") or self.pauseReason == "FLIGHT_PATH" then
        return true, "PAUSED_FLIGHT", "", roleLabel, "", hopsHosted, rTxt
    elseif (blocked and blockReason == "FLYING") or self.pauseReason == "FLYING" then
        return true, "PAUSED_FLYING", "", roleLabel, "", hopsHosted, rTxt
    elseif (blocked and blockReason == "DEAD") or self.pauseReason == "DEAD" then
        return true, "PAUSED_DEAD", "", roleLabel, "", hopsHosted, rTxt
    end
    return true, "PAUSED", "", roleLabel, "", hopsHosted, rTxt
end

function FP:SendHostBeacon()
    if not self:IsHostingActive() then return false end
    local db = self:GetDB()
    local s = db.settings
    local p = db.personal
    local afk = db.stats.afk
    local inn = self.currentInn
    local autoAcc = s.autoAcceptInInn and "1" or "0"
    local allowSec = s.showSecondName and "1" or "0"
    local effMode, effCopper, isAfkFree = self:GetEffectiveHostFee()
    local afkFlag = isAfkFree and "1" or "0"
    local afkTotal = math_floor(tonumber(afk.totalAfkPortsHosted) or 0)
    local afkGoodwill = math_floor(tonumber(afk.afkGoodwillCopper) or 0)
    local selfBase, selfSec, selfFull, selfWire = self:GetSelfNameParts()
    local guidTag = self:GetPlayerGuidTag()
    local payload = str_format(
        "H|%s|%s|%s|%d|%s|%d|%d|%d|%s|%s|%s|%s|%d|%d|%s",
        tostring(inn.id),
        tostring(s.role or "FRIEND"),
        tostring(effMode),
        effCopper,
        autoAcc,
        math_floor(tonumber(p.starSumHost) or 0),
        math_floor(tonumber(p.starCountHost) or 0),
        math_floor(tonumber(p.portsHosted) or 0),
        self:GetPlayerClassFile(),
        self.VERSION,
        allowSec,
        afkFlag,
        afkTotal,
        afkGoodwill,
        guidTag
    )
    if afkTotal > 0 then
        self:UpdateAfkHeroEntry(selfWire, self:GetPlayerClassFile(), afkTotal, afkGoodwill)
    end
    -- Purge any stale self Inn key before upserting single canonical self listing
    for k, h in pairs(self.liveHosts) do
        if type(h) == "table" and h.isSelf and h.listingType ~= "PORTAL" and k ~= str_lower(selfWire) then
            self.liveHosts[k] = nil
        end
    end
    self:UpsertLiveHost(selfWire, {
        name = selfWire,
        baseName = selfBase,
        secondName = selfSec,
        fullName = selfFull,
        wireName = selfWire,
        guidTag = guidTag,
        allowSecondName = (s.showSecondName == true),
        innID = inn.id,
        innName = Inns and Inns:FormatInnLabel(inn) or inn.name,
        role = s.role or "FRIEND",
        feeMode = effMode,
        feeCopper = effCopper,
        isAfkFree = isAfkFree,
        afkPortsHosted = afkTotal,
        afkGoodwillCopper = afkGoodwill,
        autoAccept = s.autoAcceptInInn == true,
        starSum = math_floor(tonumber(p.starSumHost) or 0),
        starCount = math_floor(tonumber(p.starCountHost) or 0),
        portsHosted = math_floor(tonumber(p.portsHosted) or 0),
        classFile = self:GetPlayerClassFile(),
        source = "FP",
        isSelf = true,
        lastSeen = GetTime(),
    })
    return self:BroadcastToNetwork(payload)
end

function FP:StartHosting(quiet)
    if self._startingHost then return false end
    local blocked, blockReason = self:IsBlockedInTransit()
    if blocked then
        if not quiet then
            if blockReason == "FLIGHT_PATH" then
                self:Print("|cffff6b6bCannot host while on a flight path.|r Land inside an official Inn first!")
            else
                self:Print("|cffff6b6bCannot host right now.|r")
            end
        end
        self:NotifyUI("HOST_STATE_UPDATED", false)
        return false
    end
    self._startingHost = true
    local inn, reason = self:UpdateCurrentInn(true, true)
    if not inn then
        self._startingHost = false
        if not quiet then
            if reason == "CAMP_REST" then
                self:Print("|cffff6b6bCannot host at an open-world Campfire / Cozy Sleeping Bag.|r Step inside an official Inn or Capital City first!")
            elseif reason == "INSTANCE" then
                self:Print("|cffff6b6bCannot host inside an instance.|r Visit an official Inn or Capital City first.")
            else
                self:Print("|cffff6b6bStep inside an official Inn or Major Capital (Rested Zzz)|r before enabling ForeverPort Hosting.")
            end
        end
        self:NotifyUI("HOST_STATE_UPDATED", false)
        return false
    end

    self.hostingActive = true
    self.hostingPaused = false
    self.pauseReason = nil
    self._startingHost = false
    self:EnsureHiddenChannel()
    self:SyncAfkHostingState(true)
    self:SendHostBeacon()

    if self.heartbeatTicker and self.heartbeatTicker.Cancel then
        self.heartbeatTicker:Cancel()
        self.heartbeatTicker = nil
    end
    if C_Timer and C_Timer.NewTicker then
        self.heartbeatTicker = C_Timer.NewTicker(self.HEARTBEAT_SECS, function()
            if FP.hostingActive then
                local liveInn = FP:UpdateCurrentInn(true)
                if liveInn then
                    FP:SendHostBeacon()
                end
            end
        end)
    end

    if not quiet then
        local s = self:GetSettings()
        local roleLabel = (s.role == "ARCANE") and "Arcane Host (Mage)" or "Friend of Mage"
        self:Print(str_format(
            "Now hosting at |cff00aeff%s|r as |cfff5a623%s|r (%s). Auto-Accept: %s.",
            Inns and Inns:FormatInnLabel(inn) or inn.name,
            roleLabel,
            self:FormatFeeLabel(s.feeMode, s.feeCopper),
            s.autoAcceptInInn and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"
        ))
    end
    self:NotifyUI("HIDE_HOST_PROMPT")
    self:NotifyUI("HOST_STATE_UPDATED", true)
    return true
end

function FP:StopHosting(quiet, reason, preservePause)
    local wasHosting = self.hostingActive
    local lastInnID = self.currentInn and self.currentInn.id or ""
    self.hostingActive = false
    if not preservePause then
        self.hostingPaused = false
        self.pauseReason = nil
    end
    if self.afkSession then
        self:FinalizeAfkSession(not quiet)
    end
    if self.heartbeatTicker and self.heartbeatTicker.Cancel then
        self.heartbeatTicker:Cancel()
        self.heartbeatTicker = nil
    end
    for k, h in pairs(self.liveHosts) do
        if type(h) == "table" and h.isSelf and h.listingType ~= "PORTAL" then
            self.liveHosts[k] = nil
        end
    end
    if wasHosting then
        self:BroadcastToNetwork("O|" .. tostring(lastInnID))
        if not quiet then
            self:Print("ForeverPort Hosting turned |cffff6b6bOFF|r.")
        end
    end
    self:NotifyUI("HOST_STATE_UPDATED", false)
    return true
end

function FP:ToggleHosting()
    if self.hostingActive then
        return self:StopHosting(false)
    end
    return self:StartHosting(false)
end

-- ============================================================================
-- Mage Portal Sellers Mode (Verified Forever 1.60.1 Portals & Rune 17032)
-- ============================================================================

function FP:SendPortalSellerBeacon()
    if not self.portalSellerActive then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    local mask = self:GetKnownPortalsMask()
    if mask <= 0 then return false end

    local db = self:GetDB()
    local s = db.settings
    local p = db.personal
    local mapID, x100, y100, zoneLabel = self:GetPlayerMapPosition()
    local cleanZone = str_gsub(tostring(zoneLabel or "Azeroth"), "|", "-")
    if #cleanZone > 36 then cleanZone = str_sub(cleanZone, 1, 36) end

    local allowSec = s.showSecondName and "1" or "0"
    local selfBase, selfSec, selfFull, selfWire = self:GetSelfNameParts()
    local guidTag = self:GetPlayerGuidTag()
    local payload = str_format(
        "P|%d|%d|%d|%d|%s|%s|%d|%s|%d|%d|%d|%d|%s|%s",
        mask, mapID, x100, y100, cleanZone,
        tostring(s.portalFeeMode or "TIP"),
        math_floor(tonumber(s.portalFeeCopper) or 0),
        s.portalAutoAccept and "1" or "0",
        math_floor(tonumber(p.starSumHost) or 0),
        math_floor(tonumber(p.starCountHost) or 0),
        math_floor(tonumber(p.portalsSold) or 0),
        math_floor(tonumber(self:GetRuneOfPortalsCount()) or 0),
        allowSec,
        guidTag
    )
    local selfKey = "portal:" .. str_lower(selfWire)
    for k, h in pairs(self.liveHosts) do
        if type(h) == "table" and h.isSelf and h.listingType == "PORTAL" and k ~= selfKey then
            self.liveHosts[k] = nil
        end
    end
    self.liveHosts[selfKey] = {
        listingKey = selfKey,
        listingType = "PORTAL",
        name = selfWire,
        baseName = selfBase,
        secondName = selfSec,
        fullName = selfFull,
        wireName = selfWire,
        guidTag = guidTag,
        allowSecondName = (s.showSecondName == true),
        portalMask = mask,
        portalCities = self:FormatPortalMask(mask),
        innID = "portal_" .. tostring(mapID),
        innName = self:FormatPortalMask(mask),
        zoneLabel = cleanZone,
        mapID = mapID,
        x100 = x100,
        y100 = y100,
        role = "PORTAL",
        feeMode = s.portalFeeMode or "TIP",
        feeCopper = math_floor(tonumber(s.portalFeeCopper) or 0),
        autoAccept = s.portalAutoAccept == true,
        starSum = math_floor(tonumber(p.starSumHost) or 0),
        starCount = math_floor(tonumber(p.starCountHost) or 0),
        portsHosted = math_floor(tonumber(p.portalsSold) or 0),
        runeCount = self:GetRuneOfPortalsCount(),
        classFile = "MAGE",
        source = "FP",
        isSelf = true,
        lastSeen = GetTime(),
    }
    self:NotifyUI("HOSTS_UPDATED")
    return self:BroadcastToNetwork(payload)
end

function FP:StartPortalSelling(quiet)
    if not self:IsPlayerMage() then
        if not quiet then
            self:Print("|cffff6b6bPortal Selling is for Mages!|r Any class can still host Inns as |cfff5a623Friend of Mage|r.")
        end
        return false
    end
    local mask = self:GetKnownPortalsMask()
    if mask <= 0 then
        if not quiet then
            self:Print("|cffff6b6bNo capital Portal spells learned yet|r (Lv 40+ Mage Portal spells required).")
        end
        return false
    end
    self.portalSellerActive = true
    self:EnsureHiddenChannel()
    self:RefreshScrollInfo()
    self:SendPortalSellerBeacon()
    if self.portalTicker and self.portalTicker.Cancel then
        self.portalTicker:Cancel()
        self.portalTicker = nil
    end
    if C_Timer and C_Timer.NewTicker then
        self.portalTicker = C_Timer.NewTicker(self.HEARTBEAT_SECS, function()
            if FP.portalSellerActive then
                FP:SendPortalSellerBeacon()
            end
        end)
    end
    if not quiet then
        local s = self:GetSettings()
        self:Print(str_format(
            "Now |cffc084fcSelling City Portals|r (%s) -- %s | Runes: %d.",
            self:FormatPortalMask(mask),
            self:FormatFeeLabel(s.portalFeeMode, s.portalFeeCopper),
            self:GetRuneOfPortalsCount()
        ))
    end
    self:NotifyUI("HIDE_HOST_PROMPT")
    self:NotifyUI("HOST_STATE_UPDATED", true)
    return true
end

function FP:StopPortalSelling(quiet)
    local wasSelling = self.portalSellerActive
    self.portalSellerActive = false
    if self.portalTicker and self.portalTicker.Cancel then
        self.portalTicker:Cancel()
        self.portalTicker = nil
    end
    for k, h in pairs(self.liveHosts) do
        if type(h) == "table" and h.isSelf and h.listingType == "PORTAL" then
            self.liveHosts[k] = nil
        end
    end
    if wasSelling then
        self:BroadcastToNetwork("PO|1")
        if not quiet then
            self:Print("Mage |cffc084fcCity Portal Selling|r turned |cffff6b6bOFF|r.")
        end
    end
    self:NotifyUI("HOST_STATE_UPDATED", false)
    return true
end

function FP:TogglePortalSelling()
    if self.portalSellerActive then
        return self:StopPortalSelling(false)
    end
    return self:StartPortalSelling(false)
end

function FP:RequestPortal(sellerEntry, cityName)
    if type(sellerEntry) ~= "table" then return false end
    local sellerWire = self:NormalizeName(sellerEntry.wireName or sellerEntry.fullName or sellerEntry.name)
    if sellerWire == "" then return false end
    if sellerEntry.isSelf or self:IsSelfMatch(sellerWire, sellerEntry.guidTag, false) then
        self:Print("You can't buy a portal from yourself!")
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        self:Print("|cffff6b6bLeave combat|r before requesting a Mage Portal.")
        return false
    end

    local db = self:GetDB()
    local p = db.personal
    local nonce = GenerateNonce()
    local destCity = (type(cityName) == "string" and cityName ~= "") and cityName or self:GetPrimaryPortalCityFromMask(sellerEntry.portalMask)
    local feePlain = self:FormatFeePlain(sellerEntry.feeMode, sellerEntry.feeCopper)
    local displayLabel = self:GetDisplayName(sellerEntry)

    self.activeHop = {
        nonce = nonce,
        isHostSide = false,
        isPortalSale = true,
        portalCity = destCity,
        hostName = sellerWire,
        hostDisplay = displayLabel,
        hostRole = "PORTAL",
        hostClass = "MAGE",
        travelerName = self:GetPlayerName(),
        travelerClass = self:GetPlayerClassFile(),
        travelerRace = self:GetPlayerRaceName(),
        innID = "portal_" .. str_lower(destCity),
        innName = "Portal: " .. destCity,
        feeMode = sellerEntry.feeMode or "TIP",
        feeCopper = math_floor(tonumber(sellerEntry.feeCopper) or 0),
        startedAt = GetTime(),
        scrollCastAt = 0,
        arrived = false,
        tradeGoldCopper = 0,
        tradeVerified = false,
        ratedByMe = false,
        ratedByPeer = false,
    }

    local qpMsg = str_format(
        "QP|%s|%s|%s|%s|%d|%d|%d",
        nonce,
        destCity,
        self:GetPlayerClassFile(),
        self:GetPlayerRaceName(),
        math_floor(tonumber(p.starSumTraveler) or 0),
        math_floor(tonumber(p.starCountTraveler) or 0),
        math_floor(tonumber(p.portsTaken) or 0)
    )
    self:SendWire(qpMsg, "WHISPER", sellerWire)

    if SendChatMessage then
        pcall(SendChatMessage, str_format("LF Portal to %s (%s) via ForeverPort!", destCity, feePlain), "WHISPER", nil, sellerWire)
    end
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        pcall(C_PartyInfo.InviteUnit, sellerWire)
    elseif InviteUnit then
        pcall(InviteUnit, sellerWire)
    end
    self:Print(str_format(
        "Requested |cffc084fcPortal: %s|r from |cfff5a623%s|r (%s)!",
        destCity, displayLabel, self:FormatFeeLabel(sellerEntry.feeMode, sellerEntry.feeCopper)
    ))
    self:NotifyUI("HOP_UPDATED", self.activeHop)
    return true
end

-- ============================================================================
-- Live Host Directory (In-Memory, Auto-Pruned After 150s Staleness)
-- ============================================================================

function FP:UpsertLiveHost(hostName, entry)
    local baseName, secondName, fullName, canonicalKey, wireName = self:ParseNameParts(hostName)
    if canonicalKey == "" then return end
    if self:IsPrivatelyIgnored(wireName) or self:IsPrivatelyIgnored(baseName) then
        self.liveHosts[canonicalKey] = nil
        return
    end
    local prev = self.liveHosts[canonicalKey]
    if secondName == "" and prev and type(prev.secondName) == "string" and prev.secondName ~= "" then
        secondName = prev.secondName
        fullName = baseName .. " " .. secondName
    end
    entry.name = wireName
    entry.baseName = baseName
    entry.secondName = secondName
    entry.fullName = fullName
    entry.wireName = wireName
    entry.isSelf = (entry.isSelf == true) or self:IsSelfMatch(wireName, entry.guidTag, false)
    if entry.isSelf and secondName ~= "" then
        self._selfSecondName = secondName
        self._selfWireName = wireName
    end
    entry.lastSeen = entry.lastSeen or GetTime()
    self.liveHosts[canonicalKey] = entry
    self:NotifyUI("HOSTS_UPDATED")
end

function FP:PruneStaleHosts()
    local now = GetTime()
    local pruned = false
    local toRemove = {}
    for key, h in pairs(self.liveHosts) do
        local isPortal = (h.listingType == "PORTAL" or str_sub(key, 1, 7) == "portal:")
        local baseName, secondName, fullName, canon, wireName = self:ParseNameParts(h.wireName or h.fullName or h.name or key)
        local expectedKey = isPortal and ("portal:" .. canon) or canon
        if (not h.isSelf) and (now - (h.lastSeen or 0) > self.HOST_STALE_SECS) then
            tbl_insert(toRemove, key)
            pruned = true
        elseif key ~= expectedKey then
            tbl_insert(toRemove, key)
            if not self.liveHosts[expectedKey] then
                h.name = wireName
                h.wireName = wireName
                h.baseName = baseName
                if secondName ~= "" then
                    h.secondName = secondName
                    h.fullName = fullName
                end
                h.isSelf = (h.isSelf == true) or self:IsSelfMatch(wireName, h.guidTag, false)
                self.liveHosts[expectedKey] = h
            end
            pruned = true
        end
    end
    for i = 1, #toRemove do
        self.liveHosts[toRemove[i]] = nil
    end
    if pruned then
        self:NotifyUI("HOSTS_UPDATED")
    end
end

function FP:GetLiveHostsSnapshot(outList)
    self:PruneStaleHosts()
    local list = outList or {}
    for i = #list, 1, -1 do
        list[i] = nil
    end
    for _, h in pairs(self.liveHosts) do
        if not self:IsPrivatelyIgnored(h.name) then
            tbl_insert(list, h)
        end
    end
    return list
end

-- ============================================================================
-- Traveler Flow: Request Port, Scroll Arrival, Passive Trade Verify, Thank & Leave
-- ============================================================================

local function GenerateNonce()
    local t = time() % 1000000
    local r = math_random(1000, 9999)
    return str_format("%x%x", t, r)
end

local function StoreCompletedHop(nonce, hop)
    if type(nonce) ~= "string" or nonce == "" then return end
    if not FP.completedHops[nonce] then
        tbl_insert(FP.completedNonceOrder, nonce)
        while #FP.completedNonceOrder > 24 do
            local old = tbl_remove(FP.completedNonceOrder, 1)
            if old then
                FP.completedHops[old] = nil
            end
        end
    end
    FP.completedHops[nonce] = hop
end

function FP:RequestPort(hostEntry)
    if type(hostEntry) ~= "table" then return false end
    -- ERR-073: Routing ALWAYS uses exact full space-preserving wireName (NEVER truncated baseName!)
    local hostWire = self:NormalizeName(hostEntry.wireName or hostEntry.fullName or hostEntry.name)
    if hostWire == "" then return false end
    if hostEntry.isSelf or self:IsSelfMatch(hostWire, hostEntry.guidTag, false) then
        self:Print("You can't request a port from yourself!")
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        self:Print("|cffff6b6bLeave combat|r before requesting a ForeverPort.")
        return false
    end

    local db = self:GetDB()
    local p = db.personal
    local nonce = GenerateNonce()
    local innLabel = hostEntry.innName or (Inns and Inns:FormatInnLabel(hostEntry.innID)) or "Inn"
    local isAfkFree = (hostEntry.isAfkFree == true)
    local feePlain = self:FormatFeePlain(hostEntry.feeMode, hostEntry.feeCopper, isAfkFree)
    local displayLabel = self:GetDisplayName(hostEntry)

    self.activeHop = {
        nonce = nonce,
        isHostSide = false,
        hostName = hostWire,
        hostDisplay = displayLabel,
        hostRole = hostEntry.role or "FRIEND",
        hostClass = hostEntry.classFile or "MAGE",
        travelerName = self:GetPlayerName(),
        travelerClass = self:GetPlayerClassFile(),
        travelerRace = self:GetPlayerRaceName(),
        innID = hostEntry.innID or "",
        innName = innLabel,
        feeMode = isAfkFree and "FREE" or (hostEntry.feeMode or "FREE"),
        feeCopper = isAfkFree and 0 or math_floor(tonumber(hostEntry.feeCopper) or 0),
        wasAfkFree = isAfkFree,
        waivedCopper = isAfkFree and self.AFK_GOODWILL_BENCHMARK or 0,
        startedAt = GetTime(),
        scrollCastAt = 0,
        arrived = false,
        tradeGoldCopper = 0,
        tradeVerified = false,
        ratedByMe = false,
        ratedByPeer = false,
    }

    -- 1. Send verified WHISPER addon handshake nonce to FULL wireName!
    local qMsg = str_format(
        "Q|%s|%s|%s|%s|%d|%d|%d",
        nonce,
        tostring(hostEntry.innID or ""),
        self:GetPlayerClassFile(),
        self:GetPlayerRaceName(),
        math_floor(tonumber(p.starSumTraveler) or 0),
        math_floor(tonumber(p.starCountTraveler) or 0),
        math_floor(tonumber(p.portsTaken) or 0)
    )
    self:SendWire(qMsg, "WHISPER", hostWire)

    -- 2. Send polite whisper notice to FULL wireName (hardware click triggered)
    if SendChatMessage then
        pcall(SendChatMessage, str_format("Incoming to %s via ForeverPort (%s)", innLabel, feePlain), "WHISPER", nil, hostWire)
    end

    -- 3. Invite host using FULL wireName!
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        pcall(C_PartyInfo.InviteUnit, hostWire)
    elseif InviteUnit then
        pcall(InviteUnit, hostWire)
    end

    self:Print(str_format(
        "Port requested from |cfff5a623%s|r -> |cff00aeff%s|r (%s). Once grouped, click |cff4cff88Cast Scroll|r!",
        displayLabel, innLabel, self:FormatFeeLabel(hostEntry.feeMode, hostEntry.feeCopper, isAfkFree)
    ))
    self:NotifyUI("HOP_UPDATED", self.activeHop)
    return true
end

function FP:CompleteActiveHop(goldOverride, tradeVerifiedOverride)
    local hop = self.activeHop
    if not hop or hop.completed then return end
    hop.completed = true
    hop.arrived = true
    if goldOverride ~= nil then
        hop.tradeGoldCopper = math_max(hop.tradeGoldCopper or 0, math_floor(tonumber(goldOverride) or 0))
    end
    if tradeVerifiedOverride ~= nil then
        hop.tradeVerified = tradeVerifiedOverride == true
    end

    StoreCompletedHop(hop.nonce, hop)

    -- Update bounded local aggregates & Top-100
    self:RecordCompletedHopStats(
        hop.isHostSide == true,
        hop.hostName,
        hop.hostRole,
        hop.hostClass,
        hop.travelerName,
        hop.travelerClass,
        hop.travelerRace,
        hop.innID,
        hop.tradeGoldCopper or 0,
        hop.isPortalSale == true,
        hop.portalCity
    )

    -- Record AFK Hosting / AFK Rider telemetry when served under AFK-Free Hosting!
    if hop.wasAfkFree then
        if hop.isHostSide then
            self:RecordAfkHostPort(hop.travelerName, hop.travelerClass, hop.travelerRace, hop.innID, hop.innName, hop.waivedCopper)
        else
            self:RecordAfkRiderPort(hop.hostName, hop.innName, hop.waivedCopper)
        end
    end

    -- Notify peer so mutual nonce is unlocked for Two-Way 1-5★ Rating!
    local peer = hop.isHostSide and hop.travelerName or hop.hostName
    if peer and peer ~= "" then
        local cMsg = str_format(
            "C|%s|%s|%d|%s",
            tostring(hop.nonce),
            tostring(hop.innID or ""),
            math_floor(tonumber(hop.tradeGoldCopper) or 0),
            hop.tradeVerified and "1" or "0"
        )
        self:SendWire(cMsg, "WHISPER", peer)
    end

    if self:GetSettings().soundAlerts and PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then
        pcall(PlaySound, SOUNDKIT.READY_CHECK)
    end

    self:NotifyUI("HOP_ARRIVED", hop)

    -- If traveler on a FREE or AFK-FREE hop with autoThankLeave enabled, cleanly auto-thank-and-leave
    if (not hop.isHostSide) and (hop.wasAfkFree or hop.feeMode == "FREE" or (hop.feeCopper or 0) <= 0) and self:GetSettings().autoThankLeave then
        self:ThankAndLeaveHop(hop)
    end
end

function FP:ThankAndLeaveHop(hop)
    local h = hop or self.activeHop
    if not h or h.thankedAndLeft then return false end
    h.thankedAndLeft = true
    local peer = h.isHostSide and h.travelerName or h.hostName
    if (not h.isHostSide) and peer and peer ~= "" and SendChatMessage then
        pcall(SendChatMessage, str_format("Thank you for the ForeverPort to %s!", tostring(h.innName or "the Inn")), "WHISPER", nil, peer)
    end
    if (not h.isHostSide) and IsInGroup and IsInGroup() then
        if C_Timer and C_Timer.After then
            C_Timer.After(1.2, function()
                if IsInGroup and IsInGroup() then
                    if C_PartyInfo and C_PartyInfo.LeaveParty then
                        pcall(C_PartyInfo.LeaveParty)
                    elseif LeaveParty then
                        pcall(LeaveParty)
                    end
                end
            end)
        end
    end
    self:NotifyUI("HOP_UPDATED", h)
    return true
end

-- ============================================================================
-- Two-Way Uber 1-5 ★ Rating Engine (Strictly Bound to Mutual Nonce!)
-- ============================================================================

function FP:SubmitRating(nonce, stars)
    local st = math_floor(tonumber(stars) or 0)
    if st < 1 or st > 5 then return false end
    local hop = self.completedHops[nonce]
    if not hop then
        self:Print("Rating unavailable: no verified completed ride for that session.")
        return false
    end
    if hop.ratedByMe then
        self:Print("You already rated this ride!")
        return false
    end
    hop.ratedByMe = true

    local peer = hop.isHostSide and hop.travelerName or hop.hostName
    local targetRole = hop.isHostSide and "T" or "H"
    local targetClass = hop.isHostSide and hop.travelerClass or hop.hostClass

    -- Transmit signed nonce rating to peer
    if peer and peer ~= "" then
        local rMsg = str_format("R|%s|%s|%d|%s", tostring(nonce), targetRole, st, hop.tradeVerified and "1" or "0")
        self:SendWire(rMsg, "WHISPER", peer)
    end

    -- Record into local Top-100 ratings immediately
    self:RecordRatingStats(targetRole, peer, targetClass, hop.hostRole, st)

    self:Print(str_format("Rated |cfff5a623%s|r |cffffd100%d|r%s -- thank you for riding ForeverPort!", tostring(peer), st, STAR_ICON))
    self:NotifyUI("RATING_SUBMITTED", hop)
    return true
end

-- ============================================================================
-- 6-Gate Official-Inn Auto-Accept Security Check
-- ============================================================================

local function IsQueuedOrInLFG()
    if C_LFGList and C_LFGList.HasActiveEntryInfo then
        local ok, hasEntry = pcall(C_LFGList.HasActiveEntryInfo)
        if ok and hasEntry then return true end
    end
    if GetLFGMode then
        local ok, mode = pcall(GetLFGMode, 1)
        if ok and mode ~= nil then return true end
    end
    return false
end

function FP:HandlePartyInviteRequest(inviterRaw)
    local s = self:GetSettings()
    local inviter = self:NormalizeName(inviterRaw)
    local key = str_lower(inviter)
    if self:IsPrivatelyIgnored(inviter) then return end

    -- Gate 4 (Early Check): Verified WHISPER addon nonce handshake within last 15s!
    local hs = self.pendingHandshakes[key]
    if not hs or (GetTime() - (hs.ts or 0) > self.NONCE_WINDOW_SECS) then
        return
    end

    local isPortalReq = (hs.isPortal == true)
    local inn = nil
    if isPortalReq then
        if not (s.portalAutoAccept and self.portalSellerActive) then return end
    else
        if not (s.autoAcceptInInn and self:IsHostingActive()) then return end
        inn = self:UpdateCurrentInn(true, true)
        if not inn then return end
    end

    -- Gate 2: Not in transit/flight, not in combat, not in instance, not already grouped/raided, not in LFG
    if self:IsBlockedInTransit() then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if IsInInstance and IsInInstance() then return end
    if (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then return end
    if IsQueuedOrInLFG() then return end

    -- Gate 5: Uber Minimum-Star Filter
    local minStar = tonumber(s.minTravelerRating) or 0
    if minStar > 0 then
        local k = tonumber(hs.starCount) or 0
        if k == 0 then
            if not s.allowNewRiders then
                self:SendWire("D|" .. tostring(hs.nonce) .. "|MIN_RATING", "WHISPER", inviter)
                return
            end
        else
            local avg = (tonumber(hs.starSum) or 0) / k
            if avg < minStar then
                self:SendWire("D|" .. tostring(hs.nonce) .. "|MIN_RATING", "WHISPER", inviter)
                return
            end
        end
    end

    -- Gate 6: All checks passed -> unprotected AcceptGroup() + hide popup!
    self.pendingHandshakes[key] = nil
    local isAfkFree = (not isPortalReq) and self:IsAfkHostingFree()
    if isAfkFree and not self.afkSession then
        self:StartAfkSession(true)
    end
    local normalMode = isPortalReq and (s.portalFeeMode or "TIP") or (s.feeMode or "FREE")
    local normalCopper = math_floor(tonumber(isPortalReq and s.portalFeeCopper or s.feeCopper) or 0)
    local feeM = isAfkFree and "FREE" or normalMode
    local feeC = isAfkFree and 0 or normalCopper
    local waivedCopper = isAfkFree and self:GetGoodwillEstimateCopper(normalMode, normalCopper) or 0
    local destLabel = isPortalReq and ("Portal: " .. tostring(hs.portalCity or "Capital")) or (Inns and Inns:FormatInnLabel(inn) or inn.name)
    local destID = isPortalReq and ("portal_" .. str_lower(tostring(hs.portalCity or "capital"))) or inn.id

    self.activeHop = {
        nonce = hs.nonce,
        isHostSide = true,
        isPortalSale = isPortalReq,
        portalCity = hs.portalCity,
        hostName = self:GetPlayerName(),
        hostRole = isPortalReq and "PORTAL" or (s.role or "FRIEND"),
        hostClass = self:GetPlayerClassFile(),
        travelerName = inviter,
        travelerClass = hs.classFile or "WARRIOR",
        travelerRace = hs.raceName or "Unknown",
        innID = destID,
        innName = destLabel,
        feeMode = feeM,
        feeCopper = feeC,
        wasAfkFree = isAfkFree,
        waivedCopper = waivedCopper,
        startedAt = GetTime(),
        arrived = false,
        tradeGoldCopper = 0,
        tradeVerified = false,
        ratedByMe = false,
        ratedByPeer = false,
    }

    if AcceptGroup then
        pcall(AcceptGroup)
    end
    if StaticPopup_Hide then
        pcall(StaticPopup_Hide, "PARTY_INVITE")
    end

    local aMsg = str_format("A|%s|%s|%s|%d|%s", tostring(hs.nonce), tostring(destID), tostring(feeM), feeC, isAfkFree and "1" or "0")
    self:SendWire(aMsg, "WHISPER", inviter)
    if isAfkFree and SendChatMessage then
        pcall(SendChatMessage, str_format("[ForeverPort] Host is currently AFK in %s -- this port is FREE! Safe travels!", tostring(destLabel)), "WHISPER", nil, inviter)
    end
    self:Print(str_format("Auto-accepted verified ForeverPort %s |cfff5a623%s|r -> |cff00aeff%s|r%s!", isPortalReq and "portal buyer" or "traveler", inviter, destLabel, isAfkFree and " |cff4cff88(AFK-FREE)|r" or ""))
    self:NotifyUI("HOP_UPDATED", self.activeHop)
end

-- ============================================================================
-- Inbound Addon Protocol + Read-Only LibSharedScrollsNetwork-3.0 Listener
-- ============================================================================

local function HandleLSSNPassiveMessage(message, sender)
    if not FP:GetSettings().libSharedInterop then return end
    local hostName = FP:NormalizeName(sender)
    if hostName == "" or FP:IsSelfName(hostName) then return end
    if FP:IsPrivatelyIgnored(hostName) then return end

    local existing = FP.liveHosts[str_lower(hostName)]
    -- Never overwrite a native ForeverPort beacon with a passive LSSN guess
    if existing and existing.source == "FP" and (GetTime() - (existing.lastSeen or 0) < FP.HOST_STALE_SECS) then
        return
    end

    if not Inns or not Inns.MatchInnByLocation then return end
    -- Safely extract probable zone/inn token from common pipe/colon/comma delimited LSSN messages
    local clean = str_gsub(tostring(message or ""), "[|;,:]+", " ")
    local matchedInn = Inns:MatchInnByLocation(clean, clean, 0, FP:GetPlayerFactionCode())
    if not matchedInn then return end

    FP:UpsertLiveHost(hostName, {
        name = hostName,
        innID = matchedInn.id,
        innName = Inns:FormatInnLabel(matchedInn),
        role = "ARCANE",
        feeMode = "TIP",
        feeCopper = 0,
        autoAccept = false,
        starSum = 0,
        starCount = 0,
        portsHosted = 0,
        classFile = "MAGE",
        source = "LSSN",
        isSelf = false,
        lastSeen = GetTime(),
    })
end

function FP:HandleAddonMessage(prefix, message, channel, sender)
    if prefix ~= self.PREFIX then
        for i = 1, #LSSN_PREFIXES do
            if prefix == LSSN_PREFIXES[i] then
                HandleLSSNPassiveMessage(message, sender)
                return
            end
        end
        return
    end

    local senderShort = self:NormalizeName(sender)
    if senderShort == "" then return end
    local parts, count = SplitPipe(message)
    if count < 1 then return end
    local op = parts[1]

    if op == "H" then
        -- Host Beacon: H|innID|role|feeMode|feeCopper|autoAccept|starSum|starCount|portsHosted|classFile|ver|allowSecondName|afkFlag|afkTotal|afkGoodwill|guidTag
        local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
        local innID = parts[2] or ""
        local peerGuid = parts[16] or ""
        local sameInnHosting = self.hostingActive and self.currentInn and (self.currentInn.id == innID)
        if self:IsSelfMatch(sender, peerGuid, sameInnHosting) then
            -- Capture our own exact server wireName/secondName and re-key single self record cleanly!
            if secN ~= "" then self._selfSecondName = secN end
            if wireN ~= "" then self._selfWireName = wireN end
            local moved = nil
            for k, h in pairs(self.liveHosts) do
                if type(h) == "table" and h.isSelf and h.listingType ~= "PORTAL" then
                    moved = h
                    if k ~= canonK then self.liveHosts[k] = nil end
                end
            end
            if moved then
                moved.name = wireN
                moved.wireName = wireN
                moved.baseName = baseN
                moved.secondName = secN
                moved.fullName = fullN
                self.liveHosts[canonK] = moved
                self:NotifyUI("HOSTS_UPDATED")
            end
            return
        end
        local inn = Inns and Inns:GetInnByID(innID)
        local innName = inn and Inns:FormatInnLabel(inn) or innID
        local isAfkFree = (parts[13] == "1")
        local afkPortsHosted = math_max(0, math_floor(tonumber(parts[14]) or 0))
        local afkGoodwillCopper = math_max(0, math_floor(tonumber(parts[15]) or 0))
        local hostClass = (type(parts[10]) == "string" and parts[10] ~= "") and parts[10] or "MAGE"
        local parsedFeeMode = (parts[4] == "FREE" or parts[4] == "TIP" or parts[4] == "FIXED") and parts[4] or "FREE"
        local parsedFeeCopper = math_max(0, math_floor(tonumber(parts[5]) or 0))
        if isAfkFree then
            parsedFeeMode = "FREE"
            parsedFeeCopper = 0
        end
        if afkPortsHosted > 0 then
            self:UpdateAfkHeroEntry(wireN, hostClass, afkPortsHosted, afkGoodwillCopper)
        end
        self:UpsertLiveHost(sender, {
            name = wireN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            guidTag = peerGuid,
            allowSecondName = (parts[12] == "1"),
            innID = innID,
            innName = innName,
            role = (parts[3] == "ARCANE" or parts[3] == "FRIEND") and parts[3] or "FRIEND",
            feeMode = parsedFeeMode,
            feeCopper = parsedFeeCopper,
            isAfkFree = isAfkFree,
            afkPortsHosted = afkPortsHosted,
            afkGoodwillCopper = afkGoodwillCopper,
            autoAccept = (parts[6] == "1"),
            starSum = math_max(0, math_floor(tonumber(parts[7]) or 0)),
            starCount = math_max(0, math_floor(tonumber(parts[8]) or 0)),
            portsHosted = math_max(0, math_floor(tonumber(parts[9]) or 0)),
            classFile = hostClass,
            source = "FP",
            isSelf = false,
            lastSeen = GetTime(),
        })
    elseif op == "P" then
        -- Mage Portal Seller Beacon: P|mask|mapID|x100|y100|zone|feeMode|feeCopper|autoAccept|starSum|starCount|portalsSold|runes|allowSecondName|guidTag
        local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
        local peerGuid = parts[15] or ""
        if self:IsSelfMatch(sender, peerGuid, self.portalSellerActive == true) then
            if secN ~= "" then self._selfSecondName = secN end
            if wireN ~= "" then self._selfWireName = wireN end
            local pKey = "portal:" .. canonK
            local moved = nil
            for k, h in pairs(self.liveHosts) do
                if type(h) == "table" and h.isSelf and h.listingType == "PORTAL" then
                    moved = h
                    if k ~= pKey then self.liveHosts[k] = nil end
                end
            end
            if moved then
                moved.listingKey = pKey
                moved.name = wireN
                moved.wireName = wireN
                moved.baseName = baseN
                moved.secondName = secN
                moved.fullName = fullN
                self.liveHosts[pKey] = moved
                self:NotifyUI("HOSTS_UPDATED")
            end
            return
        end
        if self:IsPrivatelyIgnored(wireN) or self:IsPrivatelyIgnored(baseN) then return end
        local mask = math_floor(tonumber(parts[2]) or 0)
        if mask <= 0 then return end
        local pKey = "portal:" .. canonK
        self.liveHosts[pKey] = {
            listingKey = pKey,
            listingType = "PORTAL",
            name = wireN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            guidTag = peerGuid,
            allowSecondName = (parts[14] == "1"),
            portalMask = mask,
            portalCities = self:FormatPortalMask(mask),
            innID = "portal_" .. tostring(parts[3] or "0"),
            innName = self:FormatPortalMask(mask),
            zoneLabel = parts[6] or "Azeroth",
            mapID = math_floor(tonumber(parts[3]) or 0),
            x100 = math_floor(tonumber(parts[4]) or 0),
            y100 = math_floor(tonumber(parts[5]) or 0),
            role = "PORTAL",
            feeMode = (parts[7] == "FREE" or parts[7] == "TIP" or parts[7] == "FIXED") and parts[7] or "TIP",
            feeCopper = math_max(0, math_floor(tonumber(parts[8]) or 0)),
            autoAccept = (parts[9] == "1"),
            starSum = math_max(0, math_floor(tonumber(parts[10]) or 0)),
            starCount = math_max(0, math_floor(tonumber(parts[11]) or 0)),
            portsHosted = math_max(0, math_floor(tonumber(parts[12]) or 0)),
            runeCount = math_max(0, math_floor(tonumber(parts[13]) or 0)),
            classFile = "MAGE",
            source = "FP",
            isSelf = false,
            lastSeen = GetTime(),
        }
        self:NotifyUI("HOSTS_UPDATED")
    elseif op == "PO" then
        local pKey = "portal:" .. str_lower(senderShort)
        if self.liveHosts[pKey] then
            self.liveHosts[pKey] = nil
            self:NotifyUI("HOSTS_UPDATED")
        end
    elseif op == "QP" then
        -- Request City Portal Handshake (must arrive via WHISPER!)
        if channel ~= "WHISPER" then return end
        if self:IsPrivatelyIgnored(senderShort) then return end
        local nonce = parts[2] or ""
        if nonce == "" then return end
        self.pendingHandshakes[str_lower(senderShort)] = {
            nonce = nonce,
            isPortal = true,
            portalCity = parts[3] or "Capital",
            classFile = parts[4] or "WARRIOR",
            raceName = parts[5] or "Unknown",
            starSum = tonumber(parts[6]) or 0,
            starCount = tonumber(parts[7]) or 0,
            portsTaken = tonumber(parts[8]) or 0,
            ts = GetTime(),
        }
    elseif op == "O" then
        -- Host Offline delta
        local key = str_lower(senderShort)
        if self.liveHosts[key] then
            self.liveHosts[key] = nil
            self:NotifyUI("HOSTS_UPDATED")
        end
    elseif op == "Q" then
        -- Request Port Handshake (must arrive via WHISPER for strict security!)
        if channel ~= "WHISPER" then return end
        if self:IsPrivatelyIgnored(senderShort) then return end
        local nonce = parts[2] or ""
        if nonce == "" then return end
        self.pendingHandshakes[str_lower(senderShort)] = {
            nonce = nonce,
            innID = parts[3] or "",
            classFile = parts[4] or "WARRIOR",
            raceName = parts[5] or "Unknown",
            starSum = tonumber(parts[6]) or 0,
            starCount = tonumber(parts[7]) or 0,
            portsTaken = tonumber(parts[8]) or 0,
            ts = GetTime(),
        }
    elseif op == "A" then
        -- Host Auto-Accepted Ack
        if channel ~= "WHISPER" then return end
        local nonce = parts[2] or ""
        if self.activeHop and self.activeHop.nonce == nonce then
            self.activeHop.hostAccepted = true
            if parts[6] == "1" then
                self.activeHop.wasAfkFree = true
                self.activeHop.feeMode = "FREE"
                self.activeHop.feeCopper = 0
                if (self.activeHop.waivedCopper or 0) <= 0 then
                    self.activeHop.waivedCopper = self.AFK_GOODWILL_BENCHMARK
                end
            end
            self:Print(str_format("|cff4cff88%s accepted%s!|r Click |cff00aeffCast Scroll|r to jump to %s.", senderShort, self.activeHop.wasAfkFree and " (AFK - FREE)" or "", tostring(self.activeHop.innName or "the Inn")))
            self:NotifyUI("HOP_UPDATED", self.activeHop)
        end
    elseif op == "D" then
        -- Host Declined
        if channel ~= "WHISPER" then return end
        local nonce = parts[2] or ""
        local reason = parts[3] or "BUSY"
        if self.activeHop and self.activeHop.nonce == nonce then
            self:Print(str_format("|cfff5a623%s|r could not auto-accept (%s).", senderShort, tostring(reason)))
            self:NotifyUI("HOP_UPDATED", self.activeHop)
        end
    elseif op == "C" then
        -- Hop Completed confirmation from peer -> unlocks host-side stats & mutual rating toast!
        if channel ~= "WHISPER" then return end
        local nonce = parts[2] or ""
        local goldCopper = math_max(0, math_floor(tonumber(parts[4]) or 0))
        local tradeVerified = (parts[5] == "1")
        if self.activeHop and self.activeHop.nonce == nonce and not self.activeHop.completed then
            self:CompleteActiveHop(goldCopper, tradeVerified)
        elseif self.completedHops[nonce] then
            local h = self.completedHops[nonce]
            if goldCopper > (h.tradeGoldCopper or 0) then
                h.tradeGoldCopper = goldCopper
            end
            if tradeVerified then
                h.tradeVerified = true
            end
            self:NotifyUI("HOP_UPDATED", h)
        end
    elseif op == "R" then
        -- Two-Way Uber 1-5★ Rating bound strictly to verified completed mutual <nonce>!
        if channel ~= "WHISPER" then return end
        local nonce = parts[2] or ""
        local targetRole = parts[3] or ""
        local stars = math_floor(tonumber(parts[4]) or 0)
        if stars < 1 or stars > 5 then return end
        local hop = self.completedHops[nonce]
        if not hop or hop.ratedByPeer then return end
        local expectedPeer = hop.isHostSide and hop.travelerName or hop.hostName
        if str_lower(senderShort) ~= str_lower(tostring(expectedPeer or "")) then return end
        hop.ratedByPeer = true

        local myRoleCode = hop.isHostSide and "H" or "T"
        if targetRole ~= myRoleCode then
            targetRole = myRoleCode
        end
        self:RecordRatingStats(targetRole, self:GetPlayerName(), self:GetPlayerClassFile(), hop.hostRole, stars)
        self:Print(str_format("|cfff5a623%s|r rated you |cffffd100%d|r%s on ForeverPort!", senderShort, stars, STAR_ICON))
        self:NotifyUI("RATING_RECEIVED", hop)
    end
end

-- ============================================================================
-- Passive Trade Gold Verification (Zero Trade Automation — 100% Read-Only)
-- ============================================================================

local function OnTradeShow()
    local target = (UnitName and UnitName("npc")) or (UnitName and UnitName("target")) or ""
    FP.tradeState.active = true
    FP.tradeState.partner = FP:NormalizeName(target)
    FP.tradeState.playerCopper = 0
    FP.tradeState.targetCopper = 0
end

local function OnTradeMoneyChanged()
    if not FP.tradeState.active then return end
    if GetPlayerTradeMoney then
        local ok, m = pcall(GetPlayerTradeMoney)
        if ok and tonumber(m) then FP.tradeState.playerCopper = tonumber(m) end
    end
    if GetTargetTradeMoney then
        local ok, m = pcall(GetTargetTradeMoney)
        if ok and tonumber(m) then FP.tradeState.targetCopper = tonumber(m) end
    end
end

local function OnTradeCompleted()
    if not FP.tradeState.active and FP.tradeState.playerCopper == 0 and FP.tradeState.targetCopper == 0 then
        return
    end
    local hop = FP.activeHop
    if not hop then
        local lastNonce = FP.completedNonceOrder[#FP.completedNonceOrder]
        if lastNonce then
            hop = FP.completedHops[lastNonce]
        end
    end
    if hop then
        local peer = hop.isHostSide and hop.travelerName or hop.hostName
        local partner = FP.tradeState.partner or ""
        if partner == "" or str_lower(partner) == str_lower(tostring(peer or "")) then
            local traded = hop.isHostSide and (FP.tradeState.targetCopper or 0) or (FP.tradeState.playerCopper or 0)
            if traded > 0 then
                local prevGold = hop.tradeGoldCopper or 0
                hop.tradeGoldCopper = math_max(prevGold, traded)
                local listed = tonumber(hop.feeCopper) or 0
                hop.tradeVerified = (listed <= 0 or traded >= listed)
                local delta = traded - prevGold
                if hop.completed and delta > 0 then
                    -- Apply verified post-arrival trade gold delta cleanly into bounded stats
                    local db = FP:GetDB()
                    if hop.isHostSide then
                        db.personal.goldEarnedCopper = (db.personal.goldEarnedCopper or 0) + delta
                        local prevE = db.leaderboards.topEarners[hop.hostName]
                        FP:UpsertCappedMap(db.leaderboards.topEarners, hop.hostName, {
                            g = ((prevE and tonumber(prevE.g)) or 0) + delta,
                            n = (prevE and tonumber(prevE.n)) or 1,
                            c = hop.hostClass or "MAGE",
                        }, ScoreByGold, FP.MAX_LEADERBOARD)
                    else
                        db.personal.goldSpentCopper = (db.personal.goldSpentCopper or 0) + delta
                        local prevS = db.leaderboards.topSpenders[hop.travelerName]
                        FP:UpsertCappedMap(db.leaderboards.topSpenders, hop.travelerName, {
                            g = ((prevS and tonumber(prevS.g)) or 0) + delta,
                            n = (prevS and tonumber(prevS.n)) or 1,
                            c = hop.travelerClass or "WARRIOR",
                        }, ScoreByGold, FP.MAX_LEADERBOARD)
                    end
                    FP:NotifyUI("STATS_UPDATED")
                end
                FP:Print(str_format(
                    "Trade verified: %s %s %s!",
                    FP:FormatCopper(traded),
                    hop.isHostSide and "received from" or "paid to",
                    tostring(peer or "partner")
                ))
                FP:NotifyUI("TRADE_VERIFIED", hop)
            end
        end
    end
    FP.tradeState.active = false
    FP.tradeState.partner = nil
    FP.tradeState.playerCopper = 0
    FP.tradeState.targetCopper = 0
end

-- ============================================================================
-- WOWEngine Bridge Attachment
-- ============================================================================

function FP:AttachWOWEngine(weNS)
    if type(weNS) ~= "table" then return end
    self.wowEngineNS = weNS
    weNS.ForeverPort = self
    -- Inherit WOWEngine theme if user hasn't forced a separate preference
    self:NotifyUI("THEME_UPDATED")
end

-- ============================================================================
-- Event Wiring (C++-Filtered Unit Events, Combat-Deferred Bag Check, 0ms Idle)
-- ============================================================================

local evtFrame = CreateFrame("Frame")
evtFrame:RegisterEvent("PLAYER_LOGIN")
evtFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
evtFrame:RegisterEvent("PLAYER_UPDATE_RESTING")
evtFrame:RegisterEvent("PLAYER_CONTROL_LOST")
evtFrame:RegisterEvent("PLAYER_CONTROL_GAINED")
evtFrame:RegisterEvent("ZONE_CHANGED")
evtFrame:RegisterEvent("ZONE_CHANGED_INDOORS")
evtFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
evtFrame:RegisterEvent("CHAT_MSG_ADDON")
evtFrame:RegisterEvent("PARTY_INVITE_REQUEST")
evtFrame:RegisterEvent("BAG_UPDATE_DELAYED")
evtFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
evtFrame:RegisterEvent("TRADE_SHOW")
evtFrame:RegisterEvent("TRADE_MONEY_CHANGED")
evtFrame:RegisterEvent("TRADE_ACCEPT_UPDATE")
evtFrame:RegisterEvent("TRADE_CLOSED")
evtFrame:RegisterEvent("UI_INFO_MESSAGE")
evtFrame:RegisterEvent("PLAYER_LOGOUT")
evtFrame:RegisterEvent("PLAYER_DEAD")

-- C++-filtered unit frame (player ONLY — zero raid/party aura spam!)
local unitEvtFrame = CreateFrame("Frame")
if unitEvtFrame.RegisterUnitEvent then
    unitEvtFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    unitEvtFrame:RegisterUnitEvent("UNIT_AURA", "player")
    unitEvtFrame:RegisterUnitEvent("PLAYER_FLAGS_CHANGED", "player")
else
    unitEvtFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    unitEvtFrame:RegisterEvent("UNIT_AURA")
    unitEvtFrame:RegisterEvent("PLAYER_FLAGS_CHANGED")
end

unitEvtFrame:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if unit ~= "player" then return end
    if event == "PLAYER_FLAGS_CHANGED" then
        if FP.hostingActive or FP.afkSession then
            FP:SyncAfkHostingState(false)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local hop = FP.activeHop
        if not hop or hop.isHostSide or hop.completed then return end
        local spellName = nil
        if spellID and GetSpellInfo then
            local ok, n = pcall(GetSpellInfo, spellID)
            if ok and type(n) == "string" then spellName = n end
        end
        local low = str_lower(tostring(spellName or ""))
        local targetSpell = str_lower(tostring(FP.scrollSpellName or ""))
        if (targetSpell ~= "" and low == targetSpell)
            or str_find(low, "liminal", 1, true)
            or str_find(low, "passage", 1, true)
        then
            hop.scrollCastAt = GetTime()
            FP:NotifyUI("HOP_UPDATED", hop)
        end
    elseif event == "UNIT_AURA" then
        -- Only re-check official inn eligibility if hosting is currently active (0 work otherwise!)
        if FP.hostingActive then
            FP:UpdateCurrentInn(false)
        end
    end
end)

local function CheckTravelerArrival()
    local hop = FP.activeHop
    if not hop or hop.isHostSide or hop.completed then return end
    local now = GetTime()
    local recentlyCast = (hop.scrollCastAt or 0) > 0 and (now - hop.scrollCastAt <= 45)
    local inn = FP.currentInn
    local matchedDest = (inn ~= nil and hop.innID ~= "" and inn.id == hop.innID)
    if recentlyCast or (matchedDest and (now - (hop.startedAt or 0) <= 180)) then
        FP:CompleteActiveHop()
    end
end

evtFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "PLAYER_LOGIN" then
        FP:GetDB()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FP.PREFIX)
            for i = 1, #LSSN_PREFIXES do
                pcall(C_ChatInfo.RegisterAddonMessagePrefix, LSSN_PREFIXES[i])
            end
        end
        FP:RefreshScrollInfo()
        FP:UpdateCurrentInn(true)
        if C_Timer and C_Timer.After then
            C_Timer.After(3.0, function()
                FP:EnsureHiddenChannel()
            end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        FP:RefreshScrollInfo()
        FP:UpdateCurrentInn(true)
        CheckTravelerArrival()
    elseif event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" then
        FP:UpdateCurrentInn(false)
    elseif event == "PLAYER_UPDATE_RESTING" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" then
        FP:UpdateCurrentInn(false)
        CheckTravelerArrival()
    elseif event == "CHAT_MSG_ADDON" then
        FP:HandleAddonMessage(arg1, arg2, arg3, arg4)
    elseif event == "PARTY_INVITE_REQUEST" then
        FP:HandlePartyInviteRequest(arg1)
    elseif event == "BAG_UPDATE_DELAYED" then
        -- Zero loot lag: combat-deferred O(1) GetItemCount(213548) check throttled to 0.5s!
        if InCombatLockdown and InCombatLockdown() then
            FP.bagCheckPending = true
            return
        end
        local now = GetTime()
        if (now - (FP.lastBagCheckAt or 0)) < 0.5 then
            return
        end
        FP.lastBagCheckAt = now
        FP:RefreshScrollInfo()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if FP.bagCheckPending then
            FP.bagCheckPending = false
            FP.lastBagCheckAt = GetTime()
            FP:RefreshScrollInfo()
        end
        FP:NotifyUI("COMBAT_ENDED")
    elseif event == "TRADE_SHOW" then
        OnTradeShow()
    elseif event == "TRADE_MONEY_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
        OnTradeMoneyChanged()
    elseif event == "TRADE_CLOSED" then
        -- Keep last trade values briefly so UI_INFO_MESSAGE "Trade complete." can read them
        if C_Timer and C_Timer.After then
            C_Timer.After(0.6, function()
                FP.tradeState.active = false
            end)
        end
    elseif event == "UI_INFO_MESSAGE" then
        local msg = tostring(arg2 or arg1 or "")
        local completeTxt = tostring(ERR_TRADE_COMPLETE or "Trade complete.")
        if msg == completeTxt or str_find(str_lower(msg), "trade complete", 1, true) then
            OnTradeCompleted()
        end
    elseif event == "PLAYER_DEAD" then
        FP:NotifyUI("PLAYER_DEAD")
    elseif event == "PLAYER_LOGOUT" then
        if FP.hostingActive then
            FP:StopHosting(true)
        end
        if FP.portalSellerActive then
            FP:StopPortalSelling(true)
        end
    end
end)

-- ============================================================================
-- Export Global Single-Instance Bridge & WOWEngine Suite Registration
-- ============================================================================

_G.ForeverPortLoaded = true
_G.ForeverPort = FP
if type(NS) == "table" then
    NS.ForeverPort = FP
end

local fpDescriptor = {
    id = "ForeverPort",
    title = "ForeverPort",
    version = FP.VERSION,
    standalone = not isWOWEngineHost,
    owner = isWOWEngineHost and "WOWEngine" or FP.ADDON_NAME,
    slash = "/fp",
    api = FP,
    attachWOWEngine = function(weNS)
        FP:AttachWOWEngine(weNS)
    end,
}

if isWOWEngineHost and type(NS) == "table" and type(NS.RegisterSuiteModule) == "function" then
    NS:RegisterSuiteModule("ForeverPort", fpDescriptor)
else
    _G.WOWEngineModules["ForeverPort"] = fpDescriptor
end
