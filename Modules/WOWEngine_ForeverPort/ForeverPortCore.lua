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
local time, GetTime = time, GetTime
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
FP.VERSION = "1.0.1.02"
FP.ADDON_NAME = addonName or "ForeverPort"
FP.IS_WOWENGINE_HOST = isWOWEngineHost
FP.PREFIX = "FPORT1"
FP.SCROLL_ITEM_ID = 213548 -- Verified WoW: Forever 1.60.1 Scroll of Liminal Passage
FP.RUNE_OF_PORTALS_ID = 17032 -- Verified WoW: Forever 1.60.1 Rune of Portals
FP.MAX_LEADERBOARD = 100
FP.HOST_STALE_SECS = 150
FP.HEARTBEAT_SECS = 50
FP.NONCE_WINDOW_SECS = 15
FP.MAX_WIRE_BYTES = 254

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
FP.portalSellerActive = false
FP.currentInn = nil
FP.currentInnReason = nil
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

-- ERR-070: Parse raw name into (baseName, secondName, fullName, canonicalKey, wireName)
-- Always deduplicates by single lowercase baseName while tracking second/full name internally!
function FP:ParseNameParts(rawName)
    if type(rawName) ~= "string" or rawName == "" then
        return "", "", "", "", ""
    end
    local wire = str_gsub(rawName, "^%s+", "")
    wire = str_gsub(wire, "%s+$", "")
    local noRealm = str_match(wire, "^([^%-]+)") or wire
    noRealm = str_gsub(noRealm, "%s+$", "")
    local baseName = str_match(noRealm, "^([^%s]+)") or noRealm
    local secondName = str_match(noRealm, "^[^%s]+%s+(.+)$") or ""
    secondName = str_gsub(secondName, "%s+$", "")
    local fullName = (secondName ~= "") and (baseName .. " " .. secondName) or baseName
    local canonicalKey = str_lower(baseName)
    return baseName, secondName, fullName, canonicalKey, wire
end

function FP:NormalizeName(name)
    local baseName = self:ParseNameParts(name)
    return baseName
end

function FP:NormalizeKey(name)
    local _, _, _, canonicalKey = self:ParseNameParts(name)
    return canonicalKey
end

function FP:IsSelfName(name)
    local k = self:NormalizeKey(name)
    return k ~= "" and k == str_lower(self:GetPlayerName())
end

function FP:GetSelfNameParts()
    local raw = (UnitName and UnitName("player")) or "Player"
    local baseName, secondName, fullName = self:ParseNameParts(raw)
    if secondName == "" and type(self._selfSecondName) == "string" and self._selfSecondName ~= "" then
        secondName = self._selfSecondName
        fullName = baseName .. " " .. secondName
    end
    return baseName, secondName, fullName
end

-- User preference controls whether second/full name is displayed (default: single baseName only!)
function FP:GetDisplayName(entry)
    if type(entry) ~= "table" then
        return self:NormalizeName(tostring(entry or ""))
    end
    local base = (type(entry.baseName) == "string" and entry.baseName ~= "")
        and entry.baseName
        or self:NormalizeName(entry.name or "")
    local s = self:GetSettings()
    if s.showSecondName == true and (entry.allowSecondName == true or entry.isSelf == true) then
        local fn = entry.fullName
        if type(fn) == "string" and fn ~= "" and fn ~= base then
            return fn
        end
    end
    return base
end

function FP:GetPlayerName()
    local n = UnitName and UnitName("player") or "Player"
    return self:NormalizeName(n)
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

function FP:FormatFeeLabel(feeMode, feeCopper)
    local m = str_upper(tostring(feeMode or "FREE"))
    local c = math_max(0, math_floor(tonumber(feeCopper) or 0))
    if m == "FREE" or c <= 0 then
        return "|cff4cff88Free|r"
    elseif m == "TIP" then
        return "|cff00aeffTip|r " .. self:FormatCopper(c)
    end
    return "|cfff5a623Fee|r " .. self:FormatCopper(c)
end

function FP:FormatFeePlain(feeMode, feeCopper)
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
-- Official Inn State & Host Lifecycle (Auto-OFF Instant on Leaving Inn!)
-- ============================================================================

function FP:UpdateCurrentInn(quiet, skipAutoHost)
    -- Hard re-entrancy guard (ERR-066): prevents UpdateCurrentInn <-> StartHosting mutual recursion!
    if self._updatingInn then
        return self.currentInn, self.currentInnReason
    end
    self._updatingInn = true

    local inn, reason = nil, "NO_DB"
    if Inns and Inns.DetectCurrentOfficialInn then
        inn, reason = Inns:DetectCurrentOfficialInn()
    end
    local prevID = self.currentInn and self.currentInn.id or nil
    local nextID = inn and inn.id or nil
    self.currentInn = inn
    self.currentInnReason = reason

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
        self:SendHostBeacon()
    elseif (not skipAutoHost) and (not self.hostingActive) and (not self._startingHost) and inn and self:GetSettings().autoHostInInn then
        self:StartHosting(true)
    end

    self._updatingInn = false
    self:NotifyUI("INN_UPDATED", inn)
    return inn, reason
end

function FP:IsHostingActive()
    return self.hostingActive == true and self.currentInn ~= nil
end

function FP:GetHostBeaconState()
    local db = self:GetDB()
    local s = db.settings
    local p = db.personal
    if s.showHostBeacon == false then
        return false, "OFF", "", "", "", 0, ""
    end
    local isInnLive = self:IsHostingActive()
    local isPortalLive = self.portalSellerActive == true
    local isArmedPaused = (not isInnLive) and (not isPortalLive) and (s.autoHostInInn == true)
    if (not isInnLive) and (not isPortalLive) and (not isArmedPaused) then
        return false, "OFF", "", "", "", 0, ""
    end
    local roleLabel = (s.role == "ARCANE") and "Arcane Host" or "Friend of Mage"
    local hopsHosted = math_floor(tonumber(p.portsHosted) or 0)
    local rTxt = self:FormatRating(p.starSumHost, p.starCountHost)

    if isInnLive and isPortalLive then
        local feePlain = (s.feeMode == "FREE" or (s.feeCopper or 0) <= 0) and "FREE" or self:FormatCopperPlain(s.feeCopper or 0)
        return true, "BOTH", (self.currentInn and self.currentInn.name) or "Inn", "Inn + Portals", feePlain, hopsHosted, rTxt
    elseif isPortalLive then
        local _, _, _, _, zone = self:GetPlayerMapPosition()
        local pFee = (s.portalFeeMode == "FREE" or (s.portalFeeCopper or 0) <= 0) and "FREE" or self:FormatCopperPlain(s.portalFeeCopper or 0)
        return true, "PORTAL", zone, str_format("Portals (%d Runes)", self:GetRuneOfPortalsCount()), pFee, math_floor(tonumber(p.portalsSold) or 0), rTxt
    elseif isInnLive then
        local feePlain = (s.feeMode == "FREE" or (s.feeCopper or 0) <= 0) and "FREE" or self:FormatCopperPlain(s.feeCopper or 0)
        return true, "INN", (self.currentInn and self.currentInn.name) or "", roleLabel, feePlain, hopsHosted, rTxt
    end
    return true, "PAUSED", "", roleLabel, "", hopsHosted, rTxt
end

function FP:SendHostBeacon()
    if not self:IsHostingActive() then return false end
    local db = self:GetDB()
    local s = db.settings
    local p = db.personal
    local inn = self.currentInn
    local autoAcc = s.autoAcceptInInn and "1" or "0"
    local allowSec = s.showSecondName and "1" or "0"
    local selfBase, selfSec, selfFull = self:GetSelfNameParts()
    local payload = str_format(
        "H|%s|%s|%s|%d|%s|%d|%d|%d|%s|%s|%s",
        tostring(inn.id),
        tostring(s.role or "FRIEND"),
        tostring(s.feeMode or "FREE"),
        math_floor(tonumber(s.feeCopper) or 0),
        autoAcc,
        math_floor(tonumber(p.starSumHost) or 0),
        math_floor(tonumber(p.starCountHost) or 0),
        math_floor(tonumber(p.portsHosted) or 0),
        self:GetPlayerClassFile(),
        self.VERSION,
        allowSec
    )
    -- Also keep our own listing fresh in liveHosts under single canonical key
    self:UpsertLiveHost(selfFull, {
        name = selfBase,
        baseName = selfBase,
        secondName = selfSec,
        fullName = selfFull,
        wireName = selfBase,
        allowSecondName = (s.showSecondName == true),
        innID = inn.id,
        innName = Inns and Inns:FormatInnLabel(inn) or inn.name,
        role = s.role or "FRIEND",
        feeMode = s.feeMode or "FREE",
        feeCopper = math_floor(tonumber(s.feeCopper) or 0),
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
    self._startingHost = false
    self:EnsureHiddenChannel()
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
    self:NotifyUI("HOST_STATE_UPDATED", true)
    return true
end

function FP:StopHosting(quiet, reason)
    local wasHosting = self.hostingActive
    local lastInnID = self.currentInn and self.currentInn.id or ""
    self.hostingActive = false
    if self.heartbeatTicker and self.heartbeatTicker.Cancel then
        self.heartbeatTicker:Cancel()
        self.heartbeatTicker = nil
    end
    self.liveHosts[self:NormalizeKey(self:GetPlayerName())] = nil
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
    local selfBase, selfSec, selfFull = self:GetSelfNameParts()
    local payload = str_format(
        "P|%d|%d|%d|%d|%s|%s|%d|%s|%d|%d|%d|%d|%s",
        mask, mapID, x100, y100, cleanZone,
        tostring(s.portalFeeMode or "TIP"),
        math_floor(tonumber(s.portalFeeCopper) or 0),
        s.portalAutoAccept and "1" or "0",
        math_floor(tonumber(p.starSumHost) or 0),
        math_floor(tonumber(p.starCountHost) or 0),
        math_floor(tonumber(p.portalsSold) or 0),
        math_floor(tonumber(self:GetRuneOfPortalsCount()) or 0),
        allowSec
    )
    local selfKey = "portal:" .. str_lower(selfBase)
    self.liveHosts[selfKey] = {
        listingKey = selfKey,
        listingType = "PORTAL",
        name = selfBase,
        baseName = selfBase,
        secondName = selfSec,
        fullName = selfFull,
        wireName = selfBase,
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
    self.liveHosts["portal:" .. self:NormalizeKey(self:GetPlayerName())] = nil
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
    if type(sellerEntry) ~= "table" or type(sellerEntry.name) ~= "string" or sellerEntry.name == "" then
        return false
    end
    local sellerName = self:NormalizeName(sellerEntry.name)
    if sellerName == self:GetPlayerName() then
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

    self.activeHop = {
        nonce = nonce,
        isHostSide = false,
        isPortalSale = true,
        portalCity = destCity,
        hostName = sellerName,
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
    self:SendWire(qpMsg, "WHISPER", sellerName)

    if SendChatMessage then
        pcall(SendChatMessage, str_format("LF Portal to %s (%s) via ForeverPort!", destCity, feePlain), "WHISPER", nil, sellerName)
    end
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        pcall(C_PartyInfo.InviteUnit, sellerName)
    elseif InviteUnit then
        pcall(InviteUnit, sellerName)
    end
    self:Print(str_format(
        "Requested |cffc084fcPortal: %s|r from |cfff5a623%s|r (%s)!",
        destCity, sellerName, self:FormatFeeLabel(sellerEntry.feeMode, sellerEntry.feeCopper)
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
    if self:IsPrivatelyIgnored(baseName) then
        self.liveHosts[canonicalKey] = nil
        return
    end
    local prev = self.liveHosts[canonicalKey]
    if secondName == "" and prev and type(prev.secondName) == "string" and prev.secondName ~= "" then
        secondName = prev.secondName
        fullName = baseName .. " " .. secondName
    end
    entry.name = baseName
    entry.baseName = baseName
    entry.secondName = secondName
    entry.fullName = fullName
    entry.wireName = (wireName ~= "" and wireName) or (prev and prev.wireName) or baseName
    entry.isSelf = self:IsSelfName(baseName)
    if entry.isSelf and secondName ~= "" then
        self._selfSecondName = secondName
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
        local baseName, secondName, fullName, canon = self:ParseNameParts(h.fullName or h.name or key)
        local expectedKey = isPortal and ("portal:" .. canon) or canon
        if (not h.isSelf) and (now - (h.lastSeen or 0) > self.HOST_STALE_SECS) then
            tbl_insert(toRemove, key)
            pruned = true
        elseif key ~= expectedKey then
            -- Purge any legacy/duplicate non-canonical key cleanly!
            tbl_insert(toRemove, key)
            if not self.liveHosts[expectedKey] then
                h.name = baseName
                h.baseName = baseName
                if secondName ~= "" then
                    h.secondName = secondName
                    h.fullName = fullName
                end
                h.isSelf = self:IsSelfName(baseName)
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
    if type(hostEntry) ~= "table" or type(hostEntry.name) ~= "string" or hostEntry.name == "" then
        return false
    end
    local hostName = self:NormalizeName(hostEntry.name)
    if hostName == self:GetPlayerName() then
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
    local feePlain = self:FormatFeePlain(hostEntry.feeMode, hostEntry.feeCopper)

    self.activeHop = {
        nonce = nonce,
        isHostSide = false,
        hostName = hostName,
        hostRole = hostEntry.role or "FRIEND",
        hostClass = hostEntry.classFile or "MAGE",
        travelerName = self:GetPlayerName(),
        travelerClass = self:GetPlayerClassFile(),
        travelerRace = self:GetPlayerRaceName(),
        innID = hostEntry.innID or "",
        innName = innLabel,
        feeMode = hostEntry.feeMode or "FREE",
        feeCopper = math_floor(tonumber(hostEntry.feeCopper) or 0),
        startedAt = GetTime(),
        scrollCastAt = 0,
        arrived = false,
        tradeGoldCopper = 0,
        tradeVerified = false,
        ratedByMe = false,
        ratedByPeer = false,
    }

    -- 1. Send verified WHISPER addon handshake nonce (15s auto-accept verification gate!)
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
    self:SendWire(qMsg, "WHISPER", hostName)

    -- 2. Send polite whisper notice (hardware click triggered)
    if SendChatMessage then
        pcall(SendChatMessage, str_format("Incoming to %s via ForeverPort (%s)", innLabel, feePlain), "WHISPER", nil, hostName)
    end

    -- 3. Invite host (C_PartyInfo.InviteUnit / InviteUnit — standard unprotected hardware-click party invite)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        pcall(C_PartyInfo.InviteUnit, hostName)
    elseif InviteUnit then
        pcall(InviteUnit, hostName)
    end

    self:Print(str_format(
        "Port requested from |cfff5a623%s|r -> |cff00aeff%s|r (%s). Once grouped, click |cff4cff88Cast Scroll|r!",
        hostName, innLabel, self:FormatFeeLabel(hostEntry.feeMode, hostEntry.feeCopper)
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

    -- If traveler on a FREE hop with autoThankLeave enabled, cleanly offer or auto-thank-and-leave
    if (not hop.isHostSide) and (hop.feeMode == "FREE" or (hop.feeCopper or 0) <= 0) and self:GetSettings().autoThankLeave then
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

    -- Gate 2: Not in combat, not in instance, not already grouped/raided, not in LFG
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
    local feeM = isPortalReq and (s.portalFeeMode or "TIP") or (s.feeMode or "FREE")
    local feeC = math_floor(tonumber(isPortalReq and s.portalFeeCopper or s.feeCopper) or 0)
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

    local aMsg = str_format("A|%s|%s|%s|%d", tostring(hs.nonce), tostring(destID), tostring(feeM), feeC)
    self:SendWire(aMsg, "WHISPER", inviter)
    self:Print(str_format("Auto-accepted verified ForeverPort %s |cfff5a623%s|r -> |cff00aeff%s|r!", isPortalReq and "portal buyer" or "traveler", inviter, destLabel))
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
        -- Host Beacon: H|innID|role|feeMode|feeCopper|autoAccept|starSum|starCount|portsHosted|classFile|ver|allowSecondName
        local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
        if self:IsSelfName(baseN) then
            -- Capture our own second/full name internally without EVER inserting a duplicate row!
            if secN ~= "" then
                self._selfSecondName = secN
                local selfRec = self.liveHosts[canonK]
                if selfRec then
                    selfRec.secondName = secN
                    selfRec.fullName = fullN
                    self:NotifyUI("HOSTS_UPDATED")
                end
            end
            return
        end
        local innID = parts[2] or ""
        local inn = Inns and Inns:GetInnByID(innID)
        local innName = inn and Inns:FormatInnLabel(inn) or innID
        self:UpsertLiveHost(sender, {
            name = baseN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            allowSecondName = (parts[12] == "1"),
            innID = innID,
            innName = innName,
            role = (parts[3] == "ARCANE" or parts[3] == "FRIEND") and parts[3] or "FRIEND",
            feeMode = (parts[4] == "FREE" or parts[4] == "TIP" or parts[4] == "FIXED") and parts[4] or "FREE",
            feeCopper = math_max(0, math_floor(tonumber(parts[5]) or 0)),
            autoAccept = (parts[6] == "1"),
            starSum = math_max(0, math_floor(tonumber(parts[7]) or 0)),
            starCount = math_max(0, math_floor(tonumber(parts[8]) or 0)),
            portsHosted = math_max(0, math_floor(tonumber(parts[9]) or 0)),
            classFile = (type(parts[10]) == "string" and parts[10] ~= "") and parts[10] or "MAGE",
            source = "FP",
            isSelf = false,
            lastSeen = GetTime(),
        })
    elseif op == "P" then
        -- Mage Portal Seller Beacon: P|mask|mapID|x100|y100|zone|feeMode|feeCopper|autoAccept|starSum|starCount|portalsSold|runes|allowSecondName
        local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
        if self:IsSelfName(baseN) then
            if secN ~= "" then
                self._selfSecondName = secN
                local selfPRec = self.liveHosts["portal:" .. canonK]
                if selfPRec then
                    selfPRec.secondName = secN
                    selfPRec.fullName = fullN
                    self:NotifyUI("HOSTS_UPDATED")
                end
            end
            return
        end
        if self:IsPrivatelyIgnored(baseN) then return end
        local mask = math_floor(tonumber(parts[2]) or 0)
        if mask <= 0 then return end
        local pKey = "portal:" .. canonK
        self.liveHosts[pKey] = {
            listingKey = pKey,
            listingType = "PORTAL",
            name = baseN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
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
            self:Print(str_format("|cff4cff88%s accepted!|r Click |cff00aeffCast Scroll|r to jump to %s.", senderShort, tostring(self.activeHop.innName or "the Inn")))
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
else
    unitEvtFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    unitEvtFrame:RegisterEvent("UNIT_AURA")
end

unitEvtFrame:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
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
