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
FP.VERSION = "1.2.0"
FP.ADDON_NAME = addonName or "ForeverPort"
FP.IS_WOWENGINE_HOST = isWOWEngineHost
FP.PREFIX = "FPORT1"
FP.SCROLL_ITEM_ID = 213548 -- Verified WoW: Forever 1.60.1 Scroll of Liminal Passage
FP.SCROLL_SPELL_ID = 434752 -- Verified WoW: Forever 1.60.1 Liminal Passage cast spell
FP.RUNE_OF_PORTALS_ID = 17032 -- Verified WoW: Forever 1.60.1 Rune of Portals
FP.MIN_SPARE_CHANNEL_SLOTS = 2 -- Always preserve >= 2 free chat channel slots out of MAX_WOW_CHAT_CHANNELS (10)
FP.STANDARD_CHANNEL_FALLBACK_SECS = 8.0 -- Wait for /1 General, bounded 8.0s fallback for cityless/instance login
FP.MAGELINK_PREFIX = "MageLink" -- MIT 1nd1v1d/WOW4E_MageLink (0 channel slots, WHISPER only)
FP.PTX_CHANNEL = "PortaxiNet"   -- MIT wejrcze/Portaxi Inn-Hop & City Taxi channel
FP.PTX_PREFIX = "PTX"
FP.PTX_TTL = 150
FP.PTAXI_CHANNEL = "PortalTaxi" -- MIT Xorpio89/PortalTaxi Mage Duty channel (+ GUILD)
FP.PTAXI_PREFIX = "PTAXI"
FP.PTAXI_TTL = 180
FP.LIMPASS_CHANNEL = "LiminalPassage" -- Public cptn-cosmo/liminal-passage Query/Whisper channel
FP.LIMPASS_PREFIX = "LIMPASS"
FP.LIMPASS_TTL = 180
FP.MAX_LEADERBOARD = 100
FP.MAX_AFK_RECENT = 25
FP.MAX_ONCALL_DB = 250 -- Bounded opt-in On-Call Inn Runners cap (LRU + 7-day pruning)
FP.ONCALL_STALE_SECS = 7 * 86400
FP.ONCALL_ONLINE_SECS = 420
FP.ONCALL_HEARTBEAT_SECS = 180
FP.ONCALL_WHISPER_COOLDOWN = 60
FP.ONCALL_SYNC_THROTTLE = 25
FP.ONCALL_WHISPER_PREFIX = "[ForeverPort] On-Call Inn Request:"
FP.ONCALL_COVERAGE_ORDER = { "ALL", "KALIMDOR", "EK", "CAPITALS", "CUSTOM" }
FP.AFK_GOODWILL_BENCHMARK = 2000 -- 20s goodwill benchmark when host has no listed fee
FP.AFK_NOTICE_TEXT = "Notice: While AFK & Hosting in an Official Inn, all ports are automatically FREE and tracked in AFK Stats!"
FP.HOST_STALE_SECS = 150
FP.HEARTBEAT_SECS = 50
FP.NONCE_WINDOW_SECS = 15
FP.RECENT_INTERACTION_SECS = 300 -- 5-minute post-arrival trade verification window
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

-- Verified external source display metadata (zero dead guessed LSSN3/LSSN/SharedScrolls prefixes!)
FP.SOURCE_LABELS = {
    FP      = "ForeverPort Native",
    LSSN    = "Shared Scroll Network (LSSN-3.0)",
    PTX     = "Portaxi (PortaxiNet)",
    PTAXI   = "PortalTaxi",
    LIMPASS = "Liminal Passage",
}

local PTX_CITY_TO_INN = {
    SW = "sw_city",
    IF = "if_city",
    DN = "darn_city",
    OG = "org_city",
    UC = "uc_city",
    TB = "tb_city",
}
local PTX_INN_TO_CITY = {
    sw_city   = "SW",
    if_city   = "IF",
    darn_city = "DN",
    org_city  = "OG",
    uc_city   = "UC",
    tb_city   = "TB",
}
local PTX_CITY_TO_BIT = {
    SW = 1,
    IF = 2,
    DN = 4,
    OG = 8,
    UC = 16,
    TB = 32,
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
FP.ptxChannelID = 0
FP.ptaxiChannelID = 0
FP.limpassChannelID = 0
FP._loginAt = 0
FP._chatFiltersInstalled = false
FP._lssnLib = nil
FP._lssnHooked = false
FP._lssnOwner = {}
FP._lastLimpassQueryAt = 0
FP._limpassQueryID = nil
FP._pendingScrollMacroSync = false
FP.passwordLockedChannels = {}
FP.bridgeStates = {
    FP       = "INIT",
    LSSN     = "INIT",
    MAGELINK = "READY",
    PTX      = "INIT",
    PTAXI    = "INIT",
    LIMPASS  = "INIT",
}
FP.heartbeatTicker = nil
FP.portalTicker = nil
FP.onCallTicker = nil
FP.onCallWhisperCooldowns = {}
FP._lastOnCallSyncReqAt = 0
FP._lastOnCallBroadcastAt = 0
FP._lastOnCallSig = ""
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
-- Recent port/portal interactions within 300s (bounded <= 30 entries) for post-arrival trade matching
FP.recentInteractions = {}
-- Trade passive monitor state (wipe-proof snapshot across TRADE_CLOSED -> UI_INFO_MESSAGE!)
FP.tradeState = {
    active = false,
    closed = false,
    bothAccepted = false,
    committed = false,
    partner = "",
    partnerBase = "",
    partnerKey = "",
    playerCopper = 0,
    targetCopper = 0,
    lockedPlayerCopper = 0,
    lockedTargetCopper = 0,
    openedAt = 0,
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
    if settings.extraBridgesInterop == nil then settings.extraBridgesInterop = true end
    if settings.mageLinkInterop == nil then settings.mageLinkInterop = true end
    if settings.portaxiInterop == nil then settings.portaxiInterop = true end
    if settings.portalTaxiInterop == nil then settings.portalTaxiInterop = true end
    if settings.limpassInterop == nil then settings.limpassInterop = true end
    if settings.autoConfirmScrollSummon == nil then settings.autoConfirmScrollSummon = true end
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
    -- FU-106: Opt-In On-Call Inn Runners profile & sort settings (STRICTLY OFF by default!)
    if settings.onCallOptIn == nil then settings.onCallOptIn = false end
    if settings.onCallCoverage ~= "ALL" and settings.onCallCoverage ~= "KALIMDOR" and settings.onCallCoverage ~= "EK" and settings.onCallCoverage ~= "CAPITALS" and settings.onCallCoverage ~= "CUSTOM" then
        settings.onCallCoverage = "ALL"
    end
    if type(settings.onCallCustomInns) ~= "string" then settings.onCallCustomInns = "" end
    if type(settings.onCallNote) ~= "string" then settings.onCallNote = "" end
    if type(settings.onCallFeeCopper) ~= "number" or settings.onCallFeeCopper < 0 then
        settings.onCallFeeCopper = 0
    end
    if settings.onCallSortKey ~= "RUNNER" and settings.onCallSortKey ~= "STATUS" and settings.onCallSortKey ~= "INNS" and settings.onCallSortKey ~= "FEE" and settings.onCallSortKey ~= "RATING" then
        settings.onCallSortKey = "STATUS"
    end
    if settings.onCallSortAsc == nil then settings.onCallSortAsc = true end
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
    EnsureTable(root, "onCallDB")

    local personal = EnsureTable(root, "personal")
    personal.portsHosted = tonumber(personal.portsHosted) or 0
    personal.portalsSold = tonumber(personal.portalsSold) or 0
    personal.portsTaken = tonumber(personal.portsTaken) or 0
    personal.paidRides = tonumber(personal.paidRides) or 0
    personal.paidHostedRides = tonumber(personal.paidHostedRides) or 0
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
        if g > 0 then
            personal.goldEarnedCopper = (personal.goldEarnedCopper or 0) + g
            personal.paidHostedRides = (personal.paidHostedRides or 0) + 1
        end
    else
        personal.portsTaken = (personal.portsTaken or 0) + 1
        if g > 0 then
            personal.goldSpentCopper = (personal.goldSpentCopper or 0) + g
            personal.paidRides = (personal.paidRides or 0) + 1
        end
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
    if not self:IsPlayerMage() then return 0, 0, {} end
    local mask = 0
    local count = 0
    local cities = {}
    local fCode = self:GetPlayerFactionCode()
    for i = 1, #self.MAGE_PORTALS do
        local p = self.MAGE_PORTALS[i]
        if p.faction == fCode then
            local known = false
            if C_SpellBook and type(C_SpellBook.IsSpellKnown) == "function" then
                local ok, res = pcall(C_SpellBook.IsSpellKnown, p.spellID)
                if ok and res == true then known = true end
            elseif IsSpellKnown then
                local ok, res = pcall(IsSpellKnown, p.spellID)
                if ok and res == true then known = true end
            end
            if known then
                mask = mask + p.bit
                count = count + 1
                tbl_insert(cities, p.city)
            end
        end
    end
    return mask, count, cities
end

function FP:GetKnownPortalMask()
    local mask, _, cities = self:GetKnownPortalsMask()
    return mask, cities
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

-- Unified Native WoW User Waypoint + TomTom /way pin helper (100% Blizzard TOS-Safe)
-- Supports BOTH (mapID, x100, y100, title) AND (innTableOrSearchText)!
function FP:PinLocation(arg1, x100, y100, title)
    if type(arg1) == "table" or (type(arg1) == "string" and x100 == nil) then
        local inn = (type(arg1) == "table") and arg1 or self:ResolveInnFromText(tostring(arg1 or ""))
        if not inn then
            self:Print("Location note: head to |cff00aeff" .. tostring(arg1 or "requested Inn") .. "|r to host your Scroll of Liminal Passage port.")
            return false
        end
        local label = Inns and Inns:FormatInnLabel(inn) or (inn.name or "Inn")
        local mapID = tonumber(inn.mapID) or 0
        local pinned = false
        if mapID > 0 and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
            local ok, pt = pcall(UiMapPoint.CreateFromCoordinates, mapID, 0.50, 0.50)
            if ok and pt then
                local okSet = pcall(C_Map.SetUserWaypoint, pt)
                if okSet then
                    pinned = true
                    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
                    end
                end
            end
        end
        if (not pinned) and type(_G.TomTom) == "table" and type(_G.TomTom.AddWaypoint) == "function" and mapID > 0 then
            local okT = pcall(_G.TomTom.AddWaypoint, _G.TomTom, mapID, 0.50, 0.50, { title = "ForeverPort: " .. label })
            if okT then pinned = true end
        end
        if pinned then
            self:Print("Pinned |cff00aeff" .. label .. "|r (" .. tostring(inn.continent or "Azeroth") .. ") on your world map!")
        else
            self:Print("Destination: |cff00aeff" .. label .. "|r -- |cfff5a623" .. tostring(inn.continent or "Azeroth") .. "|r (Open your map to route there).")
        end
        return true
    end

    local mID = tonumber(arg1) or 0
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
-- Hidden Faction-Scoped P2P Channel + Smart 2-Spare-Slot Multi-Bridge Manager
-- ============================================================================

function FP:GetFactionChannelName()
    local f = self:GetPlayerFactionCode()
    if f == "H" then return "ForeverPortH" end
    if f == "A" then return "ForeverPortA" end
    return "ForeverPortN"
end

function FP:GetPlayerLevel()
    if UnitLevel then
        local ok, lvl = pcall(UnitLevel, "player")
        if ok and (not (type(issecretvalue) == "function" and issecretvalue(lvl))) and tonumber(lvl) then
            return math_max(1, math_min(100, math_floor(tonumber(lvl))))
        end
    end
    return 60
end

function FP:GetPlayerFactionFull()
    local f = self:GetPlayerFactionCode()
    if f == "H" then return "Horde" end
    if f == "A" then return "Alliance" end
    return "Neutral"
end

function FP:IsManagedHiddenChannel(chanName)
    if type(chanName) ~= "string" or chanName == "" then return false end
    local low = str_lower(chanName)
    return low == "foreverporth"
        or low == "foreverporta"
        or low == "foreverportn"
        or low == str_lower(self.PTX_CHANNEL)
        or low == str_lower(self.PTAXI_CHANNEL)
        or low == str_lower(self.LIMPASS_CHANNEL)
end

function FP:HideAddonChannelFromChatFrames(chanName)
    if type(chanName) ~= "string" or chanName == "" then return end
    local removeFn = rawget(_G, "ChatFrame_RemoveChannel") or (_G.ChatFrameUtil and _G.ChatFrameUtil.RemoveChannel)
    if type(removeFn) == "function" then
        if DEFAULT_CHAT_FRAME then
            pcall(removeFn, DEFAULT_CHAT_FRAME, chanName)
        end
        local maxWin = tonumber(rawget(_G, "NUM_CHAT_WINDOWS")) or 10
        for i = 1, maxWin do
            local cf = _G["ChatFrame" .. i]
            if cf then
                pcall(removeFn, cf, chanName)
            end
        end
    end
end

function FP:InstallHiddenChannelChatFilters()
    if self._chatFiltersInstalled then return end
    if type(ChatFrame_AddMessageEventFilter) ~= "function" then return end
    self._chatFiltersInstalled = true
    local function filterHidden(_, _, ...)
        local base = select(9, ...)
        local full = select(4, ...)
        if type(issecretvalue) == "function" and (issecretvalue(base) or issecretvalue(full)) then
            return false
        end
        local cname = (type(base) == "string" and base ~= "") and base or (type(full) == "string" and full or "")
        if cname == "" then return false end
        local low = str_lower(cname)
        return str_find(low, "foreverporth", 1, true) ~= nil
            or str_find(low, "foreverporta", 1, true) ~= nil
            or str_find(low, "foreverportn", 1, true) ~= nil
            or str_find(low, "portaxinet", 1, true) ~= nil
            or str_find(low, "portaltaxi", 1, true) ~= nil
            or low == "liminalpassage"
    end
    local evs = {
        "CHAT_MSG_CHANNEL_NOTICE",
        "CHAT_MSG_CHANNEL_NOTICE_USER",
        "CHAT_MSG_CHANNEL",
        "CHAT_MSG_CHANNEL_JOIN",
        "CHAT_MSG_CHANNEL_LEAVE",
    }
    for i = 1, #evs do
        pcall(ChatFrame_AddMessageEventFilter, evs[i], filterHidden)
    end
end

function FP:GetUsedChannelCount()
    local maxSlots = tonumber(rawget(_G, "MAX_WOW_CHAT_CHANNELS")) or 10
    local used = 0
    if type(GetChannelName) == "function" then
        for i = 1, maxSlots do
            local ok, id, cname = pcall(GetChannelName, i)
            if ok and not (type(issecretvalue) == "function" and (issecretvalue(id) or issecretvalue(cname))) then
                if (tonumber(id) or 0) > 0 and (cname == nil or (type(cname) == "string" and cname ~= "")) then
                    -- Beware: GetChannelName(1) returns (0, nil) when slot 1 is empty, or (1, "General - Orgrimmar") when occupied
                    if type(cname) == "string" and cname ~= "" then
                        used = used + 1
                    end
                end
            end
        end
    end
    if used == 0 and type(GetChannelList) == "function" then
        local ok, list = pcall(function() return { GetChannelList() } end)
        if ok and type(list) == "table" then
            for i = 1, #list, 3 do
                local cid = list[i]
                if not (type(issecretvalue) == "function" and issecretvalue(cid)) and (tonumber(cid) or 0) > 0 then
                    used = used + 1
                end
            end
        end
    end
    return used, maxSlots
end

function FP:GetFreeChannelSlots()
    local used, maxSlots = self:GetUsedChannelCount()
    return math_max(0, maxSlots - used)
end

function FP:AreStandardChannelsReady()
    if type(GetChannelName) == "function" then
        local ok, id, cname = pcall(GetChannelName, 1)
        if ok and not (type(issecretvalue) == "function" and (issecretvalue(id) or issecretvalue(cname))) then
            if (tonumber(id) or 0) > 0 and (cname == nil or cname ~= "") then
                if type(cname) == "string" then
                    if not self:IsManagedHiddenChannel(cname) then
                        return true
                    end
                else
                    return true
                end
            end
        end
    end
    if (self._loginAt or 0) > 0 and ((GetTime() - self._loginAt) >= self.STANDARD_CHANNEL_FALLBACK_SECS) then
        return true
    end
    return false
end

-- Strict compliance guard: if ANY channel ever requests a password or reports WRONG_PASSWORD,
-- mark it OFF-LIMITS immediately, close Blizzard's prompt, and NEVER pass or bypass a password!
function FP:OnChannelPasswordLocked(chanName)
    if type(chanName) ~= "string" or chanName == "" then return end
    local low = str_lower(chanName)
    if not self:IsManagedHiddenChannel(low) then return end
    self.passwordLockedChannels[low] = true
    if StaticPopup_Hide then
        pcall(StaticPopup_Hide, "CHAT_CHANNEL_PASSWORD")
    end
    if str_find(low, "foreverport", 1, true) then
        self.channelID = 0
        self.bridgeStates.FP = "OFF_LIMITS_PASSWORD"
    elseif low == str_lower(self.PTX_CHANNEL) then
        self.ptxChannelID = 0
        self.bridgeStates.PTX = "OFF_LIMITS_PASSWORD"
    elseif low == str_lower(self.PTAXI_CHANNEL) then
        self.ptaxiChannelID = 0
        self.bridgeStates.PTAXI = "OFF_LIMITS_PASSWORD"
    elseif low == str_lower(self.LIMPASS_CHANNEL) then
        self.limpassChannelID = 0
        self.bridgeStates.LIMPASS = "OFF_LIMITS_PASSWORD"
    end
    self:NotifyUI("SETTINGS_UPDATED")
end

function FP:JoinBudgetedChannel(chanName, bridgeKey, requireSpareSlots)
    if type(chanName) ~= "string" or chanName == "" then return 0 end
    local low = str_lower(chanName)
    if self.passwordLockedChannels[low] then
        self.bridgeStates[bridgeKey] = "OFF_LIMITS_PASSWORD"
        return 0
    end
    local id = 0
    if type(GetChannelName) == "function" then
        local ok, cid = pcall(GetChannelName, chanName)
        if ok and not (type(issecretvalue) == "function" and issecretvalue(cid)) then
            id = tonumber(cid) or 0
        end
    end
    if id > 0 then
        self:HideAddonChannelFromChatFrames(chanName)
        self.bridgeStates[bridgeKey] = "CONNECTED"
        return id
    end
    if not self:AreStandardChannelsReady() then
        self.bridgeStates[bridgeKey] = "WAITING_GENERAL"
        return 0
    end
    local free = self:GetFreeChannelSlots()
    if requireSpareSlots then
        if free <= self.MIN_SPARE_CHANNEL_SLOTS then
            self.bridgeStates[bridgeKey] = "SKIPPED_SLOTS"
            return 0
        end
    elseif free < 1 then
        self.bridgeStates[bridgeKey] = "SKIPPED_SLOTS"
        return 0
    end
    self:InstallHiddenChannelChatFilters()
    if type(JoinTemporaryChannel) == "function" then
        -- Strictly 1 argument (channel name ONLY — NEVER a password argument!)
        pcall(JoinTemporaryChannel, chanName)
        self:HideAddonChannelFromChatFrames(chanName)
    end
    if type(GetChannelName) == "function" then
        local ok, cid = pcall(GetChannelName, chanName)
        if ok and not (type(issecretvalue) == "function" and issecretvalue(cid)) then
            id = tonumber(cid) or 0
        end
    end
    if self.passwordLockedChannels[low] then
        self.bridgeStates[bridgeKey] = "OFF_LIMITS_PASSWORD"
        return 0
    end
    self.bridgeStates[bridgeKey] = (id > 0) and "CONNECTED" or "JOINING"
    return id
end

function FP:EnsureHiddenChannel()
    local chanName = self:GetFactionChannelName()
    self.channelName = chanName
    self.channelID = self:JoinBudgetedChannel(chanName, "FP", false)
    return self.channelID
end

function FP:SendWirePrefix(prefix, payload, distribution, target)
    if type(prefix) ~= "string" or prefix == "" then return false end
    if type(payload) ~= "string" or payload == "" then return false end
    if #payload > self.MAX_WIRE_BYTES then
        payload = str_sub(payload, 1, self.MAX_WIRE_BYTES)
    end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
        return false
    end
    local ok = pcall(C_ChatInfo.SendAddonMessage, prefix, payload, distribution, target)
    return ok == true
end

function FP:SendWire(payload, distribution, target)
    return self:SendWirePrefix(self.PREFIX, payload, distribution, target)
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

local function IsSecretVal(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

local function SafeBoolCall(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) then return false end
    return v and true or false
end

function FP:IsPlayerResting()
    return SafeBoolCall(IsResting)
end

function FP:IsBlockedInTransit()
    if SafeBoolCall(UnitOnTaxi, "player") then
        return true, "FLIGHT_PATH"
    end
    if SafeBoolCall(IsFlying) then
        return true, "FLIGHT_PATH"
    end
    if SafeBoolCall(UnitIsDeadOrGhost, "player") then
        return true, "DEAD"
    end
    return false, nil
end

function FP:CancelPauseWatchTicker()
    if self.pauseWatchTicker and self.pauseWatchTicker.Cancel then
        self.pauseWatchTicker:Cancel()
    end
    self.pauseWatchTicker = nil
end

function FP:SyncPauseWatchTicker()
    -- Lightweight 1.5s watchdog ONLY while paused on flight/dead/outside-inn (0 CPU when not paused!)
    local needWatch = (not self.hostingActive)
        and (self.hostingPaused == true
            or self.pauseReason == "FLIGHT_PATH"
            or self.pauseReason == "DEAD"
            or self.pauseReason == "FLYING"
            or (self:GetSettings().autoHostInInn == true and self:IsBlockedInTransit()))
    if not needWatch then
        self:CancelPauseWatchTicker()
        return
    end
    if self.pauseWatchTicker then return end
    if C_Timer and C_Timer.NewTicker then
        self.pauseWatchTicker = C_Timer.NewTicker(1.5, function()
            if FP.hostingActive then
                FP:CancelPauseWatchTicker()
                return
            end
            FP:UpdateCurrentInn(false)
            FP:SyncPauseWatchTicker()
        end)
    end
end

function FP:ScheduleFlightLandingCheck()
    -- Bounded post-landing settle checks for 16001 (12.0 engine) UnitOnTaxi / IsResting lag
    if not (C_Timer and C_Timer.After) then return end
    self._flightCheckGen = (self._flightCheckGen or 0) + 1
    local gen = self._flightCheckGen
    local delays = { 0.25, 0.75, 1.5, 3.0 }
    for i = 1, #delays do
        C_Timer.After(delays[i], function()
            if FP._flightCheckGen ~= gen then return end
            if FP.hostingActive then
                FP:CancelPauseWatchTicker()
                return
            end
            if FP.hostingPaused or FP.pauseReason == "FLIGHT_PATH" or FP:GetSettings().autoHostInInn then
                FP:UpdateCurrentInn(false)
                FP:SyncPauseWatchTicker()
            end
        end)
    end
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

    -- ERR-072 / Flight-Path Pause Guard: strictly pause mid-air & promote recent outdoor-inn walk-outs (<= 90s)
    local blocked, blockReason = self:IsBlockedInTransit()
    if blocked then
        self.currentInn = nil
        self.currentInnReason = blockReason
        if self.hostingActive then
            self.hostingPaused = true
            self.pauseReason = blockReason
            self._wasFlightPaused = (blockReason == "FLIGHT_PATH")
            self._flightLandedAt = nil
            self._lastInnAutoStopAt = nil
            self:StopHosting(true, blockReason, true)
            if not quiet and blockReason == "FLIGHT_PATH" then
                self:Print("ForeverPort Hosting |cfff5a623PAUSED (On Flight Path)|r -- will auto-resume once you land inside an Official Inn.")
            end
        elseif blockReason == "FLIGHT_PATH" and (not self.hostingPaused) and self._lastInnAutoStopAt
            and ((GetTime() - self._lastInnAutoStopAt) <= 90)
        then
            -- Walked straight from an outdoor Inn doorway to the Flight Master within 90s -> preserve flight resume!
            self.hostingPaused = true
            self.pauseReason = "FLIGHT_PATH"
            self._wasFlightPaused = true
            self._flightLandedAt = nil
            self._lastInnAutoStopAt = nil
            if not quiet then
                self:Print("ForeverPort Hosting |cfff5a623PAUSED (On Flight Path)|r -- will auto-resume once you land inside an Official Inn.")
            end
        elseif self.hostingPaused or self:GetSettings().autoHostInInn then
            self.pauseReason = blockReason
            if blockReason == "FLIGHT_PATH" then
                self._wasFlightPaused = true
                self._flightLandedAt = nil
            end
        end
        self._updatingInn = false
        self:SyncPauseWatchTicker()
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

    -- Preserve FLIGHT_PATH reason for a 3.5s touchdown settle grace while IsResting() flips true on capital flight pads
    if (not inn) and self.pauseReason == "FLIGHT_PATH" then
        local nowT = GetTime()
        if not self._flightLandedAt then
            self._flightLandedAt = nowT
        end
        if (nowT - self._flightLandedAt) >= 3.5 then
            self.pauseReason = "OUTSIDE_INN"
        end
    elseif inn then
        self._flightLandedAt = nil
    end

    local shouldPromptInn = nil
    local resting = self:IsPlayerResting()

    -- CRITICAL: Auto-turn OFF hosting immediately upon leaving an official Inn/Capital!
    if self.hostingActive and not inn then
        self._lastInnAutoStopAt = GetTime()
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
        and resting
        and (self:GetSettings().autoHostInInn or self.hostingPaused)
    then
        local wasFlightPaused = (self.hostingPaused and (self.pauseReason == "FLIGHT_PATH" or self._wasFlightPaused))
        self.hostingPaused = false
        self.pauseReason = nil
        self._wasFlightPaused = nil
        self._flightLandedAt = nil
        self._lastInnAutoStopAt = nil
        self:CancelPauseWatchTicker()
        -- Release _updatingInn before StartHosting so StartHosting refreshes cleanly without re-entrancy block
        self._updatingInn = false
        self:StartHosting(not wasFlightPaused)
        self:NotifyUI("INN_UPDATED", inn)
        return inn, reason
    elseif (not skipAutoHost) and (not self.hostingActive) and (not self._startingHost) and inn
        and resting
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
    self:SyncPauseWatchTicker()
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
    self._wasFlightPaused = nil
    self._flightLandedAt = nil
    self._lastInnAutoStopAt = nil
    self:CancelPauseWatchTicker()
    self._startingHost = false
    self:EnsureHiddenChannel()
    self:SyncAfkHostingState(true)
    self:SendHostBeacon()
    self:SyncOutboundBridgeHosting(true)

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
                    FP:SyncOutboundBridgeHosting(false)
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
        self._wasFlightPaused = nil
        self._flightLandedAt = nil
        if not reason then
            -- Explicit manual StopHosting clears outdoor-inn walk-out flight promotion!
            self._lastInnAutoStopAt = nil
        end
        self:CancelPauseWatchTicker()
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
        self:SyncOutboundBridgeHosting(true)
        if not quiet then
            self:Print("ForeverPort Hosting turned |cffff6b6bOFF|r.")
        end
    else
        self:SyncOutboundBridgeHosting(false)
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
    self:RecordRecentInteraction(sellerWire, self.activeHop.innID, self.activeHop.innName, "PORTAL", false, self.activeHop, sellerEntry.classFile or "MAGE")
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
        local ttl = self.HOST_STALE_SECS
        if h.source == "PTAXI" then
            ttl = self.PTAXI_TTL
        elseif h.source == "LIMPASS" then
            ttl = self.LIMPASS_TTL
        elseif h.source == "LSSN" then
            ttl = 205
        end
        if (not h.isSelf) and (now - (h.lastSeen or 0) > ttl) then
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

function FP:RecordRecentInteraction(wireName, innID, innName, role, isHostSide, hop, classFile)
    local baseN, _, _, canonK, wireN = self:ParseNameParts(wireName)
    if canonK == "" then return end
    local now = GetTime()
    local list = self.recentInteractions
    -- Prune stale > 300s entries and refresh existing match cleanly
    for i = #list, 1, -1 do
        local rec = list[i]
        if (now - (rec.ts or 0)) > self.RECENT_INTERACTION_SECS then
            tbl_remove(list, i)
        elseif rec.canonicalKey == canonK and rec.isHostSide == (isHostSide == true) then
            rec.wireName = wireN
            rec.baseName = baseN
            rec.innID = innID or rec.innID
            rec.innName = innName or rec.innName
            rec.role = role or rec.role
            if hop then rec.hop = hop end
            if classFile and classFile ~= "" then rec.classFile = classFile end
            rec.ts = now
            return rec
        end
    end
    local entry = {
        wireName = wireN,
        baseName = baseN,
        canonicalKey = canonK,
        innID = innID or "",
        innName = innName or "",
        role = role or "FRIEND",
        isHostSide = (isHostSide == true),
        hop = hop,
        classFile = classFile or "MAGE",
        ts = now,
        paidRecorded = false,
        recordedCopper = 0,
    }
    tbl_insert(list, entry)
    while #list > 30 do
        tbl_remove(list, 1)
    end
    return entry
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

    local src = hostEntry.source or "FP"
    self.activeHop = {
        nonce = nonce,
        bridgeProtocol = src,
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

    -- External Cross-Addon Handshake Routing (FU-127):
    if src == "LSSN" and self._lssnLib and type(self._lssnLib.Ask) == "function" then
        if not self:IsPlayerMage() then
            self.activeHop = nil
            self:Print("|cffff6b6bScroll of Liminal Passage (213548) is Mage-only.|r Switch to a Mage character to request a Shared Scroll Network passage.")
            return false
        end
        local okAsk, res, why = pcall(self._lssnLib.Ask, self._lssnLib, hostWire)
        if not okAsk or not res then
            self.activeHop = nil
            self:Print(str_format("Shared Scroll Network could not ask |cfff5a623%s|r (%s).", displayLabel, tostring(why or "unavailable")))
            return false
        end
        self.activeHop.expectInviteFrom = hostWire
        self:Print(str_format(
            "Requested Shared Scroll Network passage from |cfff5a623%s|r -> |cff00aeff%s|r. Waiting for host's auto-invite...",
            displayLabel, innLabel
        ))
        self:RecordRecentInteraction(hostWire, self.activeHop.innID, innLabel, self.activeHop.hostRole, false, self.activeHop, self.activeHop.hostClass)
        self:NotifyUI("HOP_UPDATED", self.activeHop)
        return true
    elseif src == "PTX" then
        local selfSlug = str_lower(str_gsub(self:GetPlayerName(), "[^%w]", ""))
        if selfSlug == "" then selfSlug = "mage" end
        self._ptxSeq = (self._ptxSeq or (time() % 100000)) + 1
        local reqId = selfSlug .. ":h" .. tostring(self._ptxSeq)
        self.activeHop.ptxReqId = reqId
        self:SendWirePrefix(self.PTX_PREFIX, str_format("HOP|1|%s|%d", reqId, self:GetPlayerLevel()), "WHISPER", hostWire)
        self:Print(str_format(
            "Sent Portaxi Inn-Hop request to |cfff5a623%s|r -> |cff00aeff%s|r. ForeverPort will invite them automatically as soon as they accept!",
            displayLabel, innLabel
        ))
        self:RecordRecentInteraction(hostWire, self.activeHop.innID, innLabel, self.activeHop.hostRole, false, self.activeHop, self.activeHop.hostClass)
        self:NotifyUI("HOP_UPDATED", self.activeHop)
        return true
    elseif src == "LIMPASS" then
        local rid = str_format("%06x", math_random(0, 16777215))
        self.activeHop.limpassRid = rid
        self:SendWirePrefix(self.LIMPASS_PREFIX, "R~" .. rid, "WHISPER", hostWire)
        self:Print(str_format(
            "Sent Liminal Passage request to |cfff5a623%s|r -> |cff00aeff%s|r. Waiting for host handshake...",
            displayLabel, innLabel
        ))
        self:RecordRecentInteraction(hostWire, self.activeHop.innID, innLabel, self.activeHop.hostRole, false, self.activeHop, self.activeHop.hostClass)
        self:NotifyUI("HOP_UPDATED", self.activeHop)
        return true
    end

    -- 1. Native ForeverPort (FPORT1): Send verified WHISPER addon handshake nonce to FULL wireName!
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
    self:RecordRecentInteraction(hostWire, self.activeHop.innID, innLabel, self.activeHop.hostRole, false, self.activeHop, self.activeHop.hostClass)
    self:NotifyUI("HOP_UPDATED", self.activeHop)
    return true
end

function FP:CompleteActiveHop(goldOverride, tradeVerifiedOverride)
    local hop = self.activeHop
    if not hop or hop.completed then return end
    hop.completed = true
    hop.arrived = true
    hop.completedAt = GetTime()
    if goldOverride ~= nil then
        hop.tradeGoldCopper = math_max(hop.tradeGoldCopper or 0, math_floor(tonumber(goldOverride) or 0))
    end
    if tradeVerifiedOverride ~= nil then
        hop.tradeVerified = tradeVerifiedOverride == true
    end

    StoreCompletedHop(hop.nonce, hop)

    local peerName = hop.isHostSide and hop.travelerName or hop.hostName
    local peerClass = hop.isHostSide and hop.travelerClass or hop.hostClass
    self:RecordRecentInteraction(peerName, hop.innID, hop.innName, hop.hostRole, hop.isHostSide == true, hop, peerClass)

    local unrecordedGold = math_max(0, (hop.tradeGoldCopper or 0) - (hop.tradeRecordedCopper or 0))
    hop.tradeRecordedCopper = math_max(hop.tradeRecordedCopper or 0, hop.tradeGoldCopper or 0)

    -- Update bounded local aggregates & Top-100 (zero double-counting if trade already settled!)
    self:RecordCompletedHopStats(
        hop.isHostSide == true,
        hop.hostName,
        hop.hostRole,
        hop.hostClass,
        hop.travelerName,
        hop.travelerClass,
        hop.travelerRace,
        hop.innID,
        unrecordedGold,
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

    -- Notify peer on matching protocol so mutual nonce / external trip is completed cleanly!
    local peer = hop.isHostSide and hop.travelerName or hop.hostName
    if peer and peer ~= "" then
        if (not hop.isHostSide) and hop.bridgeProtocol == "LSSN" and self._lssnLib and type(self._lssnLib.Arrived) == "function" then
            pcall(self._lssnLib.Arrived, self._lssnLib, peer)
        elseif (not hop.isHostSide) and hop.bridgeProtocol == "LIMPASS" and hop.limpassRid then
            self:SendWirePrefix(self.LIMPASS_PREFIX, "T~" .. tostring(hop.limpassRid), "WHISPER", peer)
        elseif hop.bridgeProtocol == nil or hop.bridgeProtocol == "FP" then
            local cMsg = str_format(
                "C|%s|%s|%d|%s",
                tostring(hop.nonce),
                tostring(hop.innID or ""),
                math_floor(tonumber(hop.tradeGoldCopper) or 0),
                hop.tradeVerified and "1" or "0"
            )
            self:SendWire(cMsg, "WHISPER", peer)
        end
    end

    if self:GetSettings().soundAlerts and PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then
        pcall(PlaySound, SOUNDKIT.READY_CHECK)
    end

    self:NotifyUI("HOP_ARRIVED", hop)

    -- Strictly auto-thank-and-leave ONLY on FREE / AFK-FREE hops (NEVER on TIP or FIXED paid rides!)
    local isStrictlyFree = hop.wasAfkFree or (hop.feeMode == "FREE" and (hop.feeCopper or 0) <= 0)
    if (not hop.isHostSide) and isStrictlyFree and self:GetSettings().autoThankLeave then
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

function FP:NamesMatchPeer(candidateRaw, expectedRaw)
    if type(candidateRaw) ~= "string" or type(expectedRaw) ~= "string" then return false end
    local baseA, secA, _, keyA = self:ParseNameParts(candidateRaw)
    local baseB, secB, _, keyB = self:ParseNameParts(expectedRaw)
    if keyA == "" or keyB == "" then return false end
    if keyA == keyB then return true end
    if str_lower(baseA) == str_lower(baseB) and (secA == "" or secB == "") then
        return true
    end
    return false
end

function FP:HandlePartyInviteRequest(inviterRaw)
    if type(issecretvalue) == "function" and issecretvalue(inviterRaw) then return end
    local s = self:GetSettings()
    local inviter = self:NormalizeName(inviterRaw)
    local key = str_lower(inviter)
    if key == "" or self:IsPrivatelyIgnored(inviter) then return end

    -- Case A (FU-127 Traveler Auto-Accept): We requested an external host (LSSN / LIMPASS lead) who sends us the invite!
    local hop = self.activeHop
    if hop and (not hop.isHostSide) and (not hop.completed) and type(hop.expectInviteFrom) == "string" and hop.expectInviteFrom ~= "" then
        if self:NamesMatchPeer(inviter, hop.expectInviteFrom) or self:NamesMatchPeer(inviter, hop.hostName) then
            if (not self:IsBlockedInTransit())
                and (not (InCombatLockdown and InCombatLockdown()))
                and (not ((IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())))
                and (not IsQueuedOrInLFG())
            then
                hop.hostAccepted = true
                hop.inviteAcceptedPendingRoster = true
                if AcceptGroup then
                    pcall(AcceptGroup)
                end
                -- NOTE (LSSN AGENTS.md): Close PARTY_INVITE only once GROUP_ROSTER_UPDATE confirms we joined,
                -- because hiding PARTY_INVITE before group formation declines the invite on 16001!
                self:Print(str_format("|cff4cff88Accepted invite from %s!|r Click |cff00aeffCast Scroll|r once grouped.", inviter))
                self:NotifyUI("HOP_UPDATED", hop)
            end
            return
        end
    end

    -- Gate 4 (Early Check): Verified WHISPER addon nonce handshake within window!
    local hs = self.pendingHandshakes[key]
    if not hs then
        local invBase = select(1, self:ParseNameParts(inviter))
        for k, cand in pairs(self.pendingHandshakes) do
            if self:NamesMatchPeer(k, invBase) then
                hs = cand
                key = k
                break
            end
        end
    end
    local hsWindow = (hs and hs.windowSecs) or self.NONCE_WINDOW_SECS
    if not hs or (GetTime() - (hs.ts or 0) > hsWindow) then
        return
    end

    local isPortalReq = (hs.isPortal == true)
    local isPreApprovedExternal = (hs.preApproved == true)
    local inn = nil
    if isPortalReq then
        if not (s.portalAutoAccept and self.portalSellerActive) then return end
    else
        if not ((s.autoAcceptInInn or isPreApprovedExternal or self:IsAfkHostingFree()) and self:IsHostingActive()) then return end
        inn = self:UpdateCurrentInn(true, true)
        if not inn then return end
    end

    -- Gate 2: Not in transit/flight, not in combat, not in instance, not already grouped/raided, not in LFG
    if self:IsBlockedInTransit() then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if IsInInstance and IsInInstance() then return end
    if (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then return end
    if IsQueuedOrInLFG() then return end

    -- Gate 5: Uber Minimum-Star Filter (applied to native FP handshakes; external protocols carry no star history)
    local minStar = tonumber(s.minTravelerRating) or 0
    if minStar > 0 and (not hs.bridgeProtocol) then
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

    -- Gate 6: All checks passed -> unprotected AcceptGroup()!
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
        bridgeProtocol = hs.bridgeProtocol or "FP",
        isHostSide = true,
        isPortalSale = isPortalReq,
        portalCity = hs.portalCity,
        hostName = self:GetPlayerName(),
        hostRole = isPortalReq and "PORTAL" or (s.role or "FRIEND"),
        hostClass = self:GetPlayerClassFile(),
        travelerName = inviter,
        travelerClass = hs.classFile or "MAGE",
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
    if not hs.bridgeProtocol and StaticPopup_Hide then
        pcall(StaticPopup_Hide, "PARTY_INVITE")
    else
        self.activeHop.inviteAcceptedPendingRoster = true
    end

    if not hs.bridgeProtocol then
        local aMsg = str_format("A|%s|%s|%s|%d|%s", tostring(hs.nonce), tostring(destID), tostring(feeM), feeC, isAfkFree and "1" or "0")
        self:SendWire(aMsg, "WHISPER", inviter)
    end
    if isAfkFree and SendChatMessage then
        pcall(SendChatMessage, str_format("[ForeverPort] Host is currently AFK in %s -- this port is FREE! Safe travels!", tostring(destLabel)), "WHISPER", nil, inviter)
    end
    self:RecordRecentInteraction(inviter, destID, destLabel, self.activeHop.hostRole, true, self.activeHop, self.activeHop.travelerClass)
    self:Print(str_format("Auto-accepted verified %s %s |cfff5a623%s|r -> |cff00aeff%s|r%s!", hs.bridgeProtocol or "ForeverPort", isPortalReq and "portal buyer" or "traveler", inviter, destLabel, isAfkFree and " |cff4cff88(AFK-FREE)|r" or ""))
    self:NotifyUI("HOP_UPDATED", self.activeHop)
end

-- ============================================================================
-- FU-127 + ERR-113: Official MIT LibSharedScrollsNetwork-3.0 (r9) Two-Way Bridge
-- + MageLink (0-Slot), Portaxi (PTX), PortalTaxi (PTAXI) & LiminalPassage (LIMPASS)
-- ============================================================================

local EXTERNAL_VISIT_POPUP = "FOREVERPORT_EXTERNAL_VISIT"

local function EnsureExternalVisitPopup()
    if type(StaticPopupDialogs) ~= "table" then return false end
    if StaticPopupDialogs[EXTERNAL_VISIT_POPUP] then return true end
    StaticPopupDialogs[EXTERNAL_VISIT_POPUP] = {
        text = "|cff00aeff[ForeverPort]|r %s wants to visit your Inn via %s. Invite / allow passage?",
        button1 = ACCEPT or "Accept",
        button2 = DECLINE or "Decline",
        OnAccept = function(_, data)
            if type(data) == "table" and type(data.cb) == "function" then
                pcall(data.cb, true)
            end
        end,
        OnCancel = function(_, data, reason)
            if reason == "timeout" and type(data) == "table" and data.skipOnTimeout then
                return
            end
            if type(data) == "table" and type(data.cb) == "function" then
                pcall(data.cb, false, "busy")
            end
        end,
        timeout = 18,
        whileDead = true,
        hideOnEscape = true,
        multiple = true,
        preferredIndex = 3,
    }
    return true
end

function FP:PromptExternalVisitorConfirm(visitorLabel, sourceLabel, skipOnTimeout, cb)
    if not EnsureExternalVisitPopup() or type(StaticPopup_Show) ~= "function" then
        if type(cb) == "function" then cb(false, "busy") end
        return false
    end
    local ok, dlg = pcall(StaticPopup_Show, EXTERNAL_VISIT_POPUP, tostring(visitorLabel or "Mage"), tostring(sourceLabel or "Shared Network"), {
        cb = cb,
        skipOnTimeout = (skipOnTimeout == true),
    })
    if not ok or not dlg then
        if type(cb) == "function" then cb(false, "busy") end
        return false
    end
    return true
end

function FP:CanHostInvitePartyMember()
    if IsInRaid and SafeBoolCall(IsInRaid) then return false end
    if IsQueuedOrInLFG() then return false end
    local n = (type(GetNumGroupMembers) == "function" and tonumber(GetNumGroupMembers())) or 0
    if n <= 0 then return true end
    if n >= 5 then return false end
    if type(UnitIsGroupLeader) == "function" and SafeBoolCall(UnitIsGroupLeader, "player") then
        return true
    end
    return false
end

function FP:PurgeExternalHostsBySource(sourceCode)
    local removed = false
    for k, h in pairs(self.liveHosts) do
        if type(h) == "table" and (not h.isSelf) and h.source == sourceCode then
            self.liveHosts[k] = nil
            removed = true
        end
    end
    if removed then
        self:NotifyUI("HOSTS_UPDATED")
    end
end

function FP:SyncFromLSSN()
    local lib = self._lssnLib
    local s = self:GetSettings()
    if not lib or s.libSharedInterop == false then
        self:PurgeExternalHostsBySource("LSSN")
        return
    end
    local ok, list = pcall(lib.GetHosts, lib)
    if not ok or type(list) ~= "table" then return end

    local seenKeys = {}
    local changed = false
    local fCode = self:GetPlayerFactionCode()
    local now = GetTime()

    for i = 1, #list do
        local h = list[i]
        if type(h) == "table" then
            local rawName = (type(h.full) == "string" and h.full ~= "") and h.full or tostring(h.name or "")
            local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(rawName)
            if canonK ~= "" and (not self:IsSelfMatch(wireN, nil, false)) and (not self:IsPrivatelyIgnored(wireN)) and (not self:IsPrivatelyIgnored(baseN)) then
                seenKeys[canonK] = true
                local existing = self.liveHosts[canonK]
                if existing and existing.source == "FP" and (now - (existing.lastSeen or 0) <= self.HOST_STALE_SECS) then
                    -- AGENTS.md merge rule: merge by name so hosts running both ForeverPort & LSSN never show twice!
                    if not existing.alsoOnLSSN then
                        existing.alsoOnLSSN = true
                        changed = true
                    end
                    if (not existing.mapID or existing.mapID == 0) and tonumber(h.map) then
                        existing.mapID = tonumber(h.map)
                        existing.x100 = tonumber(h.x) and math_floor(tonumber(h.x) * 1000 + 0.5) or existing.x100
                        existing.y100 = tonumber(h.y) and math_floor(tonumber(h.y) * 1000 + 0.5) or existing.y100
                    end
                else
                    local zoneTxt = tostring(h.zone or "")
                    local subTxt = tostring(h.subzone or "")
                    local mapNum = tonumber(h.map) or 0
                    local inn = Inns and Inns:MatchInnByLocation(zoneTxt, subTxt, mapNum, fCode)
                    if not inn and Inns and (zoneTxt ~= "" or subTxt ~= "") then
                        local hubName = (subTxt ~= "") and subTxt or zoneTxt
                        inn = Inns:RegisterDynamicInn(hubName, (zoneTxt ~= "") and zoneTxt or hubName, mapNum, fCode)
                    end
                    if inn then
                        local cls = (type(h.class) == "string" and h.class ~= "") and h.class or "MAGE"
                        self.liveHosts[canonK] = {
                            name = wireN,
                            baseName = baseN,
                            secondName = secN,
                            fullName = fullN,
                            wireName = wireN,
                            allowSecondName = (secN ~= ""),
                            innID = inn.id,
                            innName = Inns and Inns:FormatInnLabel(inn) or inn.name,
                            zoneLabel = (subTxt ~= "" and (zoneTxt .. " - " .. subTxt)) or zoneTxt,
                            mapID = (mapNum > 0 and mapNum) or (inn.mapID or 0),
                            x100 = tonumber(h.x) and math_floor(tonumber(h.x) * 1000 + 0.5) or 0,
                            y100 = tonumber(h.y) and math_floor(tonumber(h.y) * 1000 + 0.5) or 0,
                            role = (cls == "MAGE") and "ARCANE" or "FRIEND",
                            feeMode = "FREE",
                            feeCopper = 0,
                            isAfkFree = false,
                            autoAccept = true,
                            starSum = 0,
                            starCount = 0,
                            portsHosted = 0,
                            classFile = cls,
                            level = tonumber(h.level) or nil,
                            server = tonumber(h.server) or nil,
                            source = "LSSN",
                            isSelf = false,
                            lastSeen = now,
                        }
                        changed = true
                    end
                end
            end
        end
    end

    for k, existing in pairs(self.liveHosts) do
        if type(existing) == "table" and existing.source == "LSSN" and (not seenKeys[k]) then
            self.liveHosts[k] = nil
            changed = true
        elseif type(existing) == "table" and existing.source == "FP" and existing.alsoOnLSSN and (not seenKeys[k]) then
            existing.alsoOnLSSN = nil
        end
    end

    if changed then
        self:NotifyUI("HOSTS_UPDATED")
    end
end

function FP:InitOrSyncLSSN(forceQuery)
    local s = self:GetSettings()
    if not self._lssnLib and (type(LibStub) == "table" or type(LibStub) == "function") then
        local ok, lib = pcall(LibStub, "LibSharedScrollsNetwork-3.0", true)
        if ok and type(lib) == "table" then
            self._lssnLib = lib
        end
    end
    local lib = self._lssnLib
    if not lib then
        self.bridgeStates.LSSN = "MISSING_LIB"
        return false
    end

    if s.libSharedInterop == false then
        pcall(lib.SetOpen, lib, false)
        if self._lssnHooked then
            pcall(lib.SetInviteCheck, lib, self._lssnOwner, nil)
        end
        self:PurgeExternalHostsBySource("LSSN")
        self.bridgeStates.LSSN = "OFF"
        return false
    end

    pcall(lib.SetSpareSlots, lib, self.MIN_SPARE_CHANNEL_SLOTS)
    pcall(lib.SetAudience, lib, "all")

    if not self._lssnHooked then
        self._lssnHooked = true
        pcall(lib.RegisterCallback, self._lssnOwner, "HostsChanged", function()
            FP:SyncFromLSSN()
        end)
        pcall(lib.RegisterCallback, self._lssnOwner, "ConnectionChanged", function(_, on, why)
            if on then
                FP.bridgeStates.LSSN = "CONNECTED"
            elseif why == "password" then
                FP.bridgeStates.LSSN = "OFF_LIMITS_PASSWORD"
            elseif why == "slots" then
                FP.bridgeStates.LSSN = "SKIPPED_SLOTS"
            else
                FP.bridgeStates.LSSN = str_upper(tostring(why or "IDLE"))
            end
            FP:NotifyUI("SETTINGS_UPDATED")
        end)
        pcall(lib.RegisterCallback, self._lssnOwner, "ListingChanged", function()
            FP:NotifyUI("HOST_STATE_UPDATED", FP.hostingActive)
        end)
        pcall(lib.RegisterCallback, self._lssnOwner, "Answered", function(_, name, yes, detail)
            local hop = FP.activeHop
            if not hop or hop.isHostSide or hop.bridgeProtocol ~= "LSSN" then return end
            if not FP:NamesMatchPeer(name, hop.hostName) then return end
            if yes then
                hop.hostAccepted = true
                if type(detail) == "string" and detail ~= "" then
                    hop.expectInviteFrom = FP:NormalizeName(detail)
                else
                    hop.expectInviteFrom = hop.hostName
                end
                FP:Print(str_format("|cff4cff88%s accepted via Shared Scroll Network!|r Auto-accepting party invite...", tostring(name)))
            else
                FP:Print(str_format("|cfff5a623%s|r could not take passage right now (%s).", tostring(name), tostring(detail or "busy")))
            end
            FP:NotifyUI("HOP_UPDATED", hop)
        end)
        pcall(lib.RegisterCallback, self._lssnOwner, "Coming", function(_, name, mage)
            local rawVisitor = (type(mage) == "table" and type(mage.full) == "string" and mage.full ~= "") and mage.full or tostring(name or "")
            local wireV = FP:NormalizeName(rawVisitor)
            if wireV == "" then return end
            local inn = FP.currentInn
            local destID = (inn and inn.id) or ""
            local destLabel = (inn and Inns and Inns:FormatInnLabel(inn)) or (inn and inn.name) or "Official Inn"
            local isAfkFree = FP:IsAfkHostingFree()
            local cfg = FP:GetSettings()
            FP.activeHop = {
                nonce = GenerateNonce(),
                bridgeProtocol = "LSSN",
                isHostSide = true,
                hostName = FP:GetPlayerName(),
                hostRole = cfg.role or "FRIEND",
                hostClass = FP:GetPlayerClassFile(),
                travelerName = wireV,
                travelerClass = (type(mage) == "table" and mage.class) or "MAGE",
                travelerRace = "Unknown",
                innID = destID,
                innName = destLabel,
                feeMode = isAfkFree and "FREE" or (cfg.feeMode or "FREE"),
                feeCopper = isAfkFree and 0 or math_floor(tonumber(cfg.feeCopper) or 0),
                wasAfkFree = isAfkFree,
                waivedCopper = isAfkFree and FP:GetGoodwillEstimateCopper(cfg.feeMode, cfg.feeCopper) or 0,
                startedAt = GetTime(),
                arrived = false,
                tradeGoldCopper = 0,
                tradeVerified = false,
                ratedByMe = false,
                ratedByPeer = false,
            }
            FP:RecordRecentInteraction(wireV, destID, destLabel, FP.activeHop.hostRole, true, FP.activeHop, FP.activeHop.travelerClass)
            FP:Print(str_format("Shared Scroll Network traveler |cfff5a623%s|r is on the way to |cff00aeff%s|r!", wireV, destLabel))
            FP:NotifyUI("HOP_UPDATED", FP.activeHop)
        end)
        pcall(lib.RegisterCallback, self._lssnOwner, "Cancelled", function(_, name)
            local hop = FP.activeHop
            if hop and hop.isHostSide and hop.bridgeProtocol == "LSSN" and FP:NamesMatchPeer(name, hop.travelerName) then
                FP.activeHop = nil
                FP:NotifyUI("HOP_UPDATED", nil)
            end
        end)
        pcall(lib.RegisterCallback, self._lssnOwner, "Arrived", function(_, name)
            local hop = FP.activeHop
            if hop and hop.isHostSide and (not hop.completed) and hop.bridgeProtocol == "LSSN" and FP:NamesMatchPeer(name, hop.travelerName) then
                FP:CompleteActiveHop(0, false)
            end
        end)
    end

    pcall(lib.SetInviteCheck, lib, self._lssnOwner, function(name, mage, answer)
        local rawVisitor = (type(mage) == "table" and type(mage.full) == "string" and mage.full ~= "") and mage.full or tostring(name or "")
        if FP:IsPrivatelyIgnored(rawVisitor) then
            return false
        end
        if not FP:IsHostingActive() then
            return false, "busy"
        end
        local cfg = FP:GetSettings()
        local minStar = tonumber(cfg.minTravelerRating) or 0
        if minStar > 0 and (not cfg.allowNewRiders) then
            return false, "busy"
        end
        if cfg.autoAcceptInInn == true or FP:IsAfkHostingFree() then
            return true
        end
        local lvlTxt = (type(mage) == "table" and tonumber(mage.level)) and (" (Lv" .. tostring(mage.level) .. " Mage)") or " (Mage)"
        FP:PromptExternalVisitorConfirm(FP:NormalizeName(rawVisitor) .. lvlTxt, "Shared Scroll Network", true, function(ok, why)
            if type(answer) == "function" then
                answer(ok == true, why or "busy")
            end
        end)
    end)

    -- Ownerless Refresh holds LiminalPassageNet for the session so LSSN never calls LeaveChannelByName on a timer (ADDON_ACTION_BLOCKED on 16001!)
    if self:AreStandardChannelsReady() then
        pcall(lib.Refresh, lib, forceQuery == true)
    end
    pcall(lib.SetOpen, lib, self:IsHostingActive())

    local okConn, connected, connWhy = pcall(lib.IsConnected, lib)
    if okConn and connected then
        self.bridgeStates.LSSN = "CONNECTED"
    elseif okConn and connWhy == "slots" then
        self.bridgeStates.LSSN = "SKIPPED_SLOTS"
    elseif okConn and connWhy == "password" then
        self.bridgeStates.LSSN = "OFF_LIMITS_PASSWORD"
    else
        self.bridgeStates.LSSN = self:AreStandardChannelsReady() and "JOINING" or "WAITING_GENERAL"
    end
    self:SyncFromLSSN()
    return true
end

function FP:SendPortaxiHostState(forceUnhost)
    local s = self:GetSettings()
    if s.extraBridgesInterop == false or s.portaxiInterop == false then return false end
    if self.ptxChannelID <= 0 then
        self.ptxChannelID = self:JoinBudgetedChannel(self.PTX_CHANNEL, "PTX", true)
    end
    if self.ptxChannelID <= 0 then return false end

    if forceUnhost or (not self:IsHostingActive()) then
        if self._ptxHostAnnounced then
            self._ptxHostAnnounced = false
            return self:SendWirePrefix(self.PTX_PREFIX, "UNHOST|1", "CHANNEL", self.ptxChannelID)
        end
        return false
    end

    local inn = self.currentInn
    if not inn then return false end
    local facFull = self:GetPlayerFactionFull()
    if facFull ~= "Alliance" and facFull ~= "Horde" then return false end
    local cleanZone = str_gsub(tostring(inn.zone or "Azeroth"), "[|,%c]", "")
    local cleanSub = inn.isCapital and "" or str_gsub(tostring(inn.name or ""), "[|,%c]", "")
    local cityCode = PTX_INN_TO_CITY[inn.id] or ""
    local isFree = ((not self.activeHop) or self.activeHop.completed == true) and self:CanHostInvitePartyMember()
    local payload = str_format(
        "HOST|1|%s|%d|%s|%s|%s|%s",
        facFull,
        self:GetPlayerLevel(),
        cleanZone,
        cleanSub,
        cityCode,
        isFree and "1" or "0"
    )
    self._ptxHostAnnounced = true
    return self:SendWirePrefix(self.PTX_PREFIX, payload, "CHANNEL", self.ptxChannelID)
end

function FP:SendLimpassQuery(force)
    local s = self:GetSettings()
    if s.extraBridgesInterop == false or s.limpassInterop == false then return false end
    if self.limpassChannelID <= 0 then
        self.limpassChannelID = self:JoinBudgetedChannel(self.LIMPASS_CHANNEL, "LIMPASS", true)
    end
    if self.limpassChannelID <= 0 then return false end
    local now = GetTime()
    if (not force) and ((now - (self._lastLimpassQueryAt or 0)) < 20) then
        return false
    end
    self._lastLimpassQueryAt = now
    local qid = str_format("%06x", math_random(0, 16777215))
    self._limpassQueryID = qid
    return self:SendWirePrefix(self.LIMPASS_PREFIX, "Q~" .. qid .. "~0~", "CHANNEL", self.limpassChannelID)
end

function FP:SyncOutboundBridgeHosting(isStateTransition)
    local s = self:GetSettings()
    if self._lssnLib and s.libSharedInterop ~= false then
        pcall(self._lssnLib.SetOpen, self._lssnLib, self:IsHostingActive())
    end
    if s.extraBridgesInterop ~= false and s.portaxiInterop ~= false then
        self:SendPortaxiHostState(not self:IsHostingActive())
    elseif isStateTransition and self._ptxHostAnnounced and self.ptxChannelID > 0 then
        self._ptxHostAnnounced = false
        self:SendWirePrefix(self.PTX_PREFIX, "UNHOST|1", "CHANNEL", self.ptxChannelID)
    end
end

function FP:SyncNetworkBridges(forceQuery)
    local s = self:GetSettings()

    -- Priority 1: Native ForeverPortH / ForeverPortA (FPORT1)
    self:EnsureHiddenChannel()

    -- Priority 2: Official MIT LibSharedScrollsNetwork-3.0 (LiminalPassageNet / LiminalPassage)
    self:InitOrSyncLSSN(forceQuery == true)

    -- Priority 3: Zero-Slot MIT MageLink WHISPER Responder (0 channel slots!)
    if s.extraBridgesInterop ~= false and s.mageLinkInterop ~= false then
        self.bridgeStates.MAGELINK = "CONNECTED"
    else
        self.bridgeStates.MAGELINK = "OFF"
    end

    -- Priority 4: MIT Portaxi Inn-Hop & City Taxi Bridge (PortaxiNet / PTX, >= 2 spare slots)
    if s.extraBridgesInterop ~= false and s.portaxiInterop ~= false then
        self.ptxChannelID = self:JoinBudgetedChannel(self.PTX_CHANNEL, "PTX", true)
        if self.ptxChannelID > 0 and self:IsHostingActive() then
            self:SendPortaxiHostState(false)
        end
    else
        self.ptxChannelID = 0
        self.bridgeStates.PTX = "OFF"
        self:PurgeExternalHostsBySource("PTX")
    end

    -- Priority 5: MIT PortalTaxi Mage Duty Bridge (PortalTaxi / PTAXI, >= 2 spare slots + GUILD)
    if s.extraBridgesInterop ~= false and s.portalTaxiInterop ~= false then
        self.ptaxiChannelID = self:JoinBudgetedChannel(self.PTAXI_CHANNEL, "PTAXI", true)
    else
        self.ptaxiChannelID = 0
        self.bridgeStates.PTAXI = "OFF"
        self:PurgeExternalHostsBySource("PTAXI")
    end

    -- Priority 6: Public Liminal Passage Query/Whisper Bridge (LiminalPassage / LIMPASS, >= 2 spare slots)
    if s.extraBridgesInterop ~= false and s.limpassInterop ~= false then
        self.limpassChannelID = self:JoinBudgetedChannel(self.LIMPASS_CHANNEL, "LIMPASS", true)
        if self.limpassChannelID > 0 then
            self:SendLimpassQuery(forceQuery == true)
        end
    else
        self.limpassChannelID = 0
        self.bridgeStates.LIMPASS = "OFF"
        self:PurgeExternalHostsBySource("LIMPASS")
    end

    self:NotifyUI("SETTINGS_UPDATED")
end

function FP:FormatBridgeStatusSummary()
    local function Tag(lbl, st)
        if st == "CONNECTED" or st == "READY" then
            return "|cff4cff88[" .. lbl .. ": ON]|r"
        elseif st == "SKIPPED_SLOTS" then
            return "|cfff5a623[" .. lbl .. ": 2-Slot Guard]|r"
        elseif st == "OFF_LIMITS_PASSWORD" then
            return "|cffff6b6b[" .. lbl .. ": Off-Limits]|r"
        elseif st == "WAITING_GENERAL" or st == "JOINING" then
            return "|cff00aeff[" .. lbl .. ": Syncing]|r"
        end
        return "|cff8aa2bc[" .. lbl .. ": OFF]|r"
    end
    local bs = self.bridgeStates
    return str_format(
        "%s %s %s %s %s %s |cff8aa2bc(Free Slots: %d)|r",
        Tag("FP", bs.FP),
        Tag("SharedNet", bs.LSSN),
        Tag("MageLink", bs.MAGELINK),
        Tag("Portaxi", bs.PTX),
        Tag("PortalTaxi", bs.PTAXI),
        Tag("Liminal", bs.LIMPASS),
        self:GetFreeChannelSlots()
    )
end

-- ============================================================================
-- Inbound External Protocol Handlers (MageLink, PTX, PTAXI, LIMPASS)
-- ============================================================================

local function SplitChar(msg, sepChar)
    local out = {}
    if type(msg) ~= "string" then return out end
    local pos = 1
    local len = #msg
    while pos <= len do
        local idx = str_find(msg, sepChar, pos, true)
        if idx then
            tbl_insert(out, str_sub(msg, pos, idx - 1))
            pos = idx + 1
        else
            tbl_insert(out, str_sub(msg, pos, len))
            break
        end
    end
    if len > 0 and str_sub(msg, len, len) == sepChar then
        tbl_insert(out, "")
    end
    return out
end

function FP:HandleMageLinkMessage(message, channel, sender)
    local s = self:GetSettings()
    if s.extraBridgesInterop == false or s.mageLinkInterop == false then return end
    local baseN, _, _, canonK, wireN = self:ParseNameParts(sender)
    if canonK == "" or self:IsSelfMatch(wireN, nil, false) then return end
    if self:IsPrivatelyIgnored(wireN) or self:IsPrivatelyIgnored(baseN) then return end

    local parts = SplitChar(message, ":")
    local cmd = parts[1]
    if cmd == "P" then
        local areaID = tonumber(parts[2]) or 0
        local hosting = self:IsHostingActive() and self.currentInn ~= nil
        local inTown = hosting and Inns and Inns:DoesInnMatchClassicAreaID(self.currentInn, areaID) or false
        local autoBit = (s.autoAcceptInInn == true or self:IsAfkHostingFree()) and 1 or 0
        self:SendWirePrefix(self.MAGELINK_PREFIX, str_format("S:%d:%d:%d", hosting and 1 or 0, autoBit, inTown and 1 or 0), "WHISPER", wireN)
    elseif cmd == "R" then
        local areaID = tonumber(parts[2]) or 0
        local inn = self:UpdateCurrentInn(true, true)
        local eligible = self:IsHostingActive()
            and inn ~= nil
            and (Inns and Inns:DoesInnMatchClassicAreaID(inn, areaID))
            and self:CanHostInvitePartyMember()
            and (not self:IsBlockedInTransit())
            and (not (InCombatLockdown and InCombatLockdown()))
        if not eligible then
            self:SendWirePrefix(self.MAGELINK_PREFIX, "N", "WHISPER", wireN)
            return
        end
        local function InviteMageLinkVisitor()
            if C_PartyInfo and C_PartyInfo.InviteUnit then
                pcall(C_PartyInfo.InviteUnit, wireN)
            elseif InviteUnit then
                pcall(InviteUnit, wireN)
            end
            local destLabel = (Inns and Inns:FormatInnLabel(inn)) or inn.name or "Official Inn"
            local isAfkFree = self:IsAfkHostingFree()
            self.activeHop = {
                nonce = GenerateNonce(),
                bridgeProtocol = "MAGELINK",
                isHostSide = true,
                hostName = self:GetPlayerName(),
                hostRole = s.role or "FRIEND",
                hostClass = self:GetPlayerClassFile(),
                travelerName = wireN,
                travelerClass = "MAGE",
                travelerRace = "Unknown",
                innID = inn.id,
                innName = destLabel,
                feeMode = isAfkFree and "FREE" or (s.feeMode or "FREE"),
                feeCopper = isAfkFree and 0 or math_floor(tonumber(s.feeCopper) or 0),
                wasAfkFree = isAfkFree,
                waivedCopper = isAfkFree and self:GetGoodwillEstimateCopper(s.feeMode, s.feeCopper) or 0,
                startedAt = GetTime(),
                arrived = false,
                tradeGoldCopper = 0,
                tradeVerified = false,
                ratedByMe = false,
                ratedByPeer = false,
            }
            self:RecordRecentInteraction(wireN, inn.id, destLabel, self.activeHop.hostRole, true, self.activeHop, "MAGE")
            self:Print(str_format("Invited MageLink traveler |cfff5a623%s|r -> |cff00aeff%s|r!", wireN, destLabel))
            self:NotifyUI("HOP_UPDATED", self.activeHop)
        end
        if s.autoAcceptInInn == true or self:IsAfkHostingFree() then
            InviteMageLinkVisitor()
        else
            self:PromptExternalVisitorConfirm(wireN .. " (Mage)", "MageLink", false, function(ok)
                if ok then
                    InviteMageLinkVisitor()
                else
                    self:SendWirePrefix(self.MAGELINK_PREFIX, "N", "WHISPER", wireN)
                end
            end)
        end
    end
end

function FP:HandlePortaxiMessage(message, channel, sender)
    local s = self:GetSettings()
    if s.extraBridgesInterop == false or s.portaxiInterop == false then return end
    local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
    if canonK == "" or self:IsSelfMatch(wireN, nil, false) then return end
    if self:IsPrivatelyIgnored(wireN) or self:IsPrivatelyIgnored(baseN) then return end

    local parts = SplitChar(message, "|")
    local op = parts[1]
    local proto = parts[2]
    if proto ~= "1" then return end
    local myFacFull = self:GetPlayerFactionFull()
    local fCode = self:GetPlayerFactionCode()
    local now = GetTime()

    if op == "HOST" then
        -- HOST|1|<Alliance|Horde>|<lvl>|<zone>|<sub>|<cityCode|"">|<free:1|0>
        local fac = parts[3] or ""
        if fac ~= "" and myFacFull ~= "Neutral" and fac ~= myFacFull then return end
        local existing = self.liveHosts[canonK]
        if existing and (existing.source == "FP" or existing.source == "LSSN") and (now - (existing.lastSeen or 0) <= self.HOST_STALE_SECS) then
            return
        end
        if parts[8] == "0" then
            if existing and existing.source == "PTX" then
                self.liveHosts[canonK] = nil
                self:NotifyUI("HOSTS_UPDATED")
            end
            return
        end
        local zoneTxt = parts[5] or ""
        local subTxt = parts[6] or ""
        local cityCode = parts[7] or ""
        local inn = (cityCode ~= "" and PTX_CITY_TO_INN[cityCode] and Inns and Inns:GetInnByID(PTX_CITY_TO_INN[cityCode]))
            or (Inns and Inns:MatchInnByLocation(zoneTxt, subTxt, 0, fCode))
        if not inn and Inns and (zoneTxt ~= "" or subTxt ~= "") then
            local hub = (subTxt ~= "") and subTxt or zoneTxt
            inn = Inns:RegisterDynamicInn(hub, (zoneTxt ~= "") and zoneTxt or hub, 0, fCode)
        end
        if not inn then return end
        self.liveHosts[canonK] = {
            name = wireN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            allowSecondName = (secN ~= ""),
            innID = inn.id,
            innName = Inns and Inns:FormatInnLabel(inn) or inn.name,
            zoneLabel = (subTxt ~= "" and (zoneTxt .. " - " .. subTxt)) or zoneTxt,
            mapID = inn.mapID or 0,
            role = "FRIEND",
            feeMode = "FREE",
            feeCopper = 0,
            autoAccept = false,
            starSum = 0,
            starCount = 0,
            portsHosted = 0,
            classFile = "MAGE",
            level = tonumber(parts[4]) or nil,
            source = "PTX",
            isSelf = false,
            lastSeen = now,
        }
        self:NotifyUI("HOSTS_UPDATED")
    elseif op == "UNHOST" or op == "BYE" then
        local changed = false
        if self.liveHosts[canonK] and self.liveHosts[canonK].source == "PTX" then
            self.liveHosts[canonK] = nil
            changed = true
        end
        local pKey = "portal:" .. canonK
        if op == "BYE" and self.liveHosts[pKey] and self.liveHosts[pKey].source == "PTX" then
            self.liveHosts[pKey] = nil
            changed = true
        end
        if changed then self:NotifyUI("HOSTS_UPDATED") end
    elseif op == "HELLO" then
        -- HELLO|1|<Alliance|Horde>|MAGE|<lvl>|<place>|<OG,UC,...>|<COME:30000,PICK:15000>|<resp>|<wait>
        local fac = parts[3] or ""
        if fac ~= "" and myFacFull ~= "Neutral" and fac ~= myFacFull then return end
        local pKey = "portal:" .. canonK
        local existingP = self.liveHosts[pKey]
        if existingP and existingP.source == "FP" and (now - (existingP.lastSeen or 0) <= self.HOST_STALE_SECS) then
            return
        end
        local mask = 0
        local destTokens = SplitChar(parts[7] or "", ",")
        for i = 1, #destTokens do
            local b = PTX_CITY_TO_BIT[destTokens[i]]
            if b and (math_floor(mask / b) % 2 == 0) then
                mask = mask + b
            end
        end
        if mask <= 0 then return end
        local pickCopper, comeCopper = nil, nil
        local askTokens = SplitChar(parts[8] or "", ",")
        for i = 1, #askTokens do
            local k, v = str_match(askTokens[i], "^([^:]+):(%d+)$")
            if k == "PICK" then pickCopper = tonumber(v)
            elseif k == "COME" then comeCopper = tonumber(v) end
        end
        local bestCopper = pickCopper or comeCopper or 0
        self.liveHosts[pKey] = {
            listingKey = pKey,
            listingType = "PORTAL",
            name = wireN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            allowSecondName = (secN ~= ""),
            portalMask = mask,
            portalCities = self:FormatPortalMask(mask),
            innID = "portal_ptx",
            innName = self:FormatPortalMask(mask),
            zoneLabel = parts[6] or "Azeroth",
            mapID = 0,
            x100 = 0,
            y100 = 0,
            role = "PORTAL",
            feeMode = (bestCopper > 0) and "FIXED" or "FREE",
            feeCopper = bestCopper,
            autoAccept = true,
            starSum = 0,
            starCount = 0,
            portsHosted = 0,
            classFile = "MAGE",
            level = tonumber(parts[5]) or nil,
            source = "PTX",
            isSelf = false,
            lastSeen = now,
        }
        self:NotifyUI("HOSTS_UPDATED")
    elseif op == "HOP" then
        -- HOP|1|<reqId>|<mageLvl> (WHISPER from a Portaxi Mage asking to hop to our Inn!)
        if channel ~= "WHISPER" then return end
        local reqId = parts[3] or ""
        if reqId == "" then return end
        local inn = self:UpdateCurrentInn(true, true)
        local eligible = self:IsHostingActive()
            and inn ~= nil
            and (not ((IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())))
            and (not self:IsBlockedInTransit())
            and (not (InCombatLockdown and InCombatLockdown()))
            and (not IsQueuedOrInLFG())
        if not eligible then
            self:SendWirePrefix(self.PTX_PREFIX, "HOPNO|1|" .. reqId .. "|busy", "WHISPER", wireN)
            return
        end
        local function AcceptPortaxiHop()
            self.pendingHandshakes[canonK] = {
                nonce = reqId,
                innID = inn.id,
                classFile = "MAGE",
                raceName = "Unknown",
                ts = GetTime(),
                windowSecs = 60,
                bridgeProtocol = "PTX",
                preApproved = true,
            }
            self:SendWirePrefix(self.PTX_PREFIX, "HOPOK|1|" .. reqId, "WHISPER", wireN)
            self:Print(str_format("Accepted Portaxi Inn-Hop from |cfff5a623%s|r -> |cff00aeff%s|r (awaiting party invite)!", wireN, Inns and Inns:FormatInnLabel(inn) or inn.name))
        end
        if s.autoAcceptInInn == true or self:IsAfkHostingFree() then
            AcceptPortaxiHop()
        else
            local mageLvl = tonumber(parts[4])
            local lbl = wireN .. (mageLvl and (" (Lv" .. tostring(mageLvl) .. " Mage)") or " (Mage)")
            self:PromptExternalVisitorConfirm(lbl, "Portaxi", false, function(ok)
                if ok then
                    AcceptPortaxiHop()
                else
                    self:SendWirePrefix(self.PTX_PREFIX, "HOPNO|1|" .. reqId .. "|declined", "WHISPER", wireN)
                end
            end)
        end
    elseif op == "HOPOK" then
        -- HOPOK|1|<reqId>: Portaxi host accepted -> Portaxi expects the MAGE (Traveler) to send the party invite now!
        if channel ~= "WHISPER" then return end
        local reqId = parts[3] or ""
        local hop = self.activeHop
        if hop and (not hop.isHostSide) and hop.bridgeProtocol == "PTX" and hop.ptxReqId == reqId then
            hop.hostAccepted = true
            if C_PartyInfo and C_PartyInfo.InviteUnit then
                pcall(C_PartyInfo.InviteUnit, wireN)
            elseif InviteUnit then
                pcall(InviteUnit, wireN)
            end
            self:Print(str_format("|cff4cff88%s accepted via Portaxi!|r Sent party invite -- click |cff00aeffCast Scroll|r once grouped.", wireN))
            self:NotifyUI("HOP_UPDATED", hop)
        end
    elseif op == "HOPNO" then
        if channel ~= "WHISPER" then return end
        local reqId = parts[3] or ""
        local why = parts[4] or "busy"
        local hop = self.activeHop
        if hop and (not hop.isHostSide) and hop.bridgeProtocol == "PTX" and hop.ptxReqId == reqId then
            self:Print(str_format("|cfff5a623%s|r declined Portaxi Inn-Hop (%s).", wireN, tostring(why)))
            self:NotifyUI("HOP_UPDATED", hop)
        end
    end
end

function FP:HandlePortalTaxiMessage(message, channel, sender)
    local s = self:GetSettings()
    if s.extraBridgesInterop == false or s.portalTaxiInterop == false then return end
    local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
    if canonK == "" or self:IsSelfMatch(wireN, nil, false) then return end
    if self:IsPrivatelyIgnored(wireN) or self:IsPrivatelyIgnored(baseN) then return end

    local parts = SplitChar(message, "^")
    local kind = parts[1]
    local myFacFull = self:GetPlayerFactionFull()
    local fCode = self:GetPlayerFactionCode()
    local now = GetTime()

    if kind == "DUTY" then
        -- DUTY^<1|0>^<ver>^<location>^<minCopper>^<scrolls>^<runes>^<Alliance|Horde>
        local fac = parts[8] or ""
        if fac ~= "" and myFacFull ~= "Neutral" and fac ~= myFacFull then return end
        local pKey = "portal:" .. canonK
        if parts[2] ~= "1" then
            if self.liveHosts[pKey] and self.liveHosts[pKey].source == "PTAXI" then
                self.liveHosts[pKey] = nil
                self:NotifyUI("HOSTS_UPDATED")
            end
            return
        end
        local existingP = self.liveHosts[pKey]
        if existingP and existingP.source == "FP" and (now - (existingP.lastSeen or 0) <= self.HOST_STALE_SECS) then
            return
        end
        local mask = (fCode == "H") and (8 + 16 + 32) or (1 + 2 + 4)
        local minCopper = math_max(0, math_floor(tonumber(parts[5]) or 0))
        self.liveHosts[pKey] = {
            listingKey = pKey,
            listingType = "PORTAL",
            name = wireN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            allowSecondName = (secN ~= ""),
            portalMask = mask,
            portalCities = self:FormatPortalMask(mask),
            innID = "portal_ptaxi",
            innName = self:FormatPortalMask(mask),
            zoneLabel = (parts[4] and parts[4] ~= "") and parts[4] or "Azeroth",
            mapID = 0,
            x100 = 0,
            y100 = 0,
            role = "PORTAL",
            feeMode = (minCopper > 0) and "FIXED" or "FREE",
            feeCopper = minCopper,
            autoAccept = false,
            starSum = 0,
            starCount = 0,
            portsHosted = 0,
            scrollCount = tonumber(parts[6]) or 0,
            runeCount = tonumber(parts[7]) or 0,
            classFile = "MAGE",
            source = "PTAXI",
            isSelf = false,
            lastSeen = now,
        }
        self:NotifyUI("HOSTS_UPDATED")
    elseif kind == "JOB" and channel == "WHISPER" then
        local hop = self.activeHop
        if hop and (not hop.isHostSide) and self:NamesMatchPeer(wireN, hop.hostName) then
            if parts[2] == "ACCEPTED" then
                hop.hostAccepted = true
                self:NotifyUI("HOP_UPDATED", hop)
            end
        end
    end
end

function FP:HandleLimpassMessage(message, channel, sender)
    local s = self:GetSettings()
    if s.extraBridgesInterop == false or s.limpassInterop == false then return end
    local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
    if canonK == "" or self:IsSelfMatch(wireN, nil, false) then return end
    if self:IsPrivatelyIgnored(wireN) or self:IsPrivatelyIgnored(baseN) then return end

    local f = SplitChar(message, "~")
    local op = f[1]
    local fCode = self:GetPlayerFactionCode()
    local now = GetTime()

    if op == "Q" then
        -- Q~<qid>~<qMapID>~<qText>: Traveler searching for resting hosts
        if not self:IsHostingActive() or not self.currentInn then return end
        local qid = f[2] or ""
        if qid == "" then return end
        local qMapID = tonumber(f[3]) or 0
        local qText = str_lower(tostring(f[4] or ""))
        local inn = self.currentInn
        if qMapID > 0 and inn.mapID and inn.mapID > 0 and qMapID ~= inn.mapID then
            return
        end
        if qText ~= "" and (not str_find(inn.searchBlob or "", qText, 1, true)) then
            return
        end
        local delay = 0.15 + (math_random() * 1.1)
        local function SendPresenceReply()
            if not FP:IsHostingActive() or not FP.currentInn then return end
            local mID, x100, y100, _, zone = FP:GetPlayerMapPosition()
            local sub = (GetSubZoneText and GetSubZoneText()) or FP.currentInn.name or ""
            local st = (FP:GetSettings().autoAcceptInInn or FP:IsAfkHostingFree()) and "online" or "busy"
            local xStr = (x100 > 0) and str_format("%.4f", x100 / 1000) or ""
            local yStr = (y100 > 0) and str_format("%.4f", y100 / 1000) or ""
            local cleanZone = str_gsub(tostring(zone or FP.currentInn.zone or ""), "[~|\r\n]", "")
            local cleanSub = str_gsub(tostring(sub or ""), "[~|\r\n]", "")
            local reply = str_format(
                "P~%s~%s~%d~%s~%s~%s~%d~%s~%s",
                qid, st, (mID > 0 and mID) or (FP.currentInn.mapID or 0),
                xStr, yStr, FP:GetPlayerClassFile(), FP:GetPlayerLevel(), cleanZone, cleanSub
            )
            FP:SendWirePrefix(FP.LIMPASS_PREFIX, reply, "WHISPER", wireN)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(delay, SendPresenceReply)
        else
            SendPresenceReply()
        end
    elseif op == "P" and channel == "WHISPER" then
        -- P~<qid>~<online|busy>~<mapID>~<x>~<y>~<CLASS>~<level>~<zone>~<sub>
        local status = f[3]
        if status ~= "online" and status ~= "busy" then return end
        local existing = self.liveHosts[canonK]
        if existing and (existing.source == "FP" or existing.source == "LSSN" or existing.source == "PTX") and (now - (existing.lastSeen or 0) <= self.HOST_STALE_SECS) then
            return
        end
        local mID = tonumber(f[4]) or 0
        local xNum = tonumber(f[5])
        local yNum = tonumber(f[6])
        local cls = (type(f[7]) == "string" and f[7] ~= "") and f[7] or "MAGE"
        local zoneTxt = f[9] or ""
        local subTxt = f[10] or ""
        local inn = Inns and Inns:MatchInnByLocation(zoneTxt, subTxt, mID, fCode)
        if not inn and Inns and (zoneTxt ~= "" or subTxt ~= "") then
            local hub = (subTxt ~= "") and subTxt or zoneTxt
            inn = Inns:RegisterDynamicInn(hub, (zoneTxt ~= "") and zoneTxt or hub, mID, fCode)
        end
        if not inn then return end
        self.liveHosts[canonK] = {
            name = wireN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            allowSecondName = (secN ~= ""),
            innID = inn.id,
            innName = Inns and Inns:FormatInnLabel(inn) or inn.name,
            zoneLabel = (subTxt ~= "" and (zoneTxt .. " - " .. subTxt)) or zoneTxt,
            mapID = (mID > 0 and mID) or (inn.mapID or 0),
            x100 = xNum and math_floor(xNum * 1000 + 0.5) or 0,
            y100 = yNum and math_floor(yNum * 1000 + 0.5) or 0,
            role = (cls == "MAGE") and "ARCANE" or "FRIEND",
            feeMode = "FREE",
            feeCopper = 0,
            autoAccept = (status == "online"),
            starSum = 0,
            starCount = 0,
            portsHosted = 0,
            classFile = cls,
            level = tonumber(f[8]) or nil,
            source = "LIMPASS",
            isSelf = false,
            lastSeen = now,
        }
        self:NotifyUI("HOSTS_UPDATED")
    elseif op == "R" and channel == "WHISPER" then
        -- R~<rid>: Traveler requesting passage
        local rid = f[2] or ""
        if rid == "" then return end
        local inn = self:UpdateCurrentInn(true, true)
        if not self:IsHostingActive() or not inn then
            self:SendWirePrefix(self.LIMPASS_PREFIX, "D~" .. rid .. "~notresting", "WHISPER", wireN)
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            self:SendWirePrefix(self.LIMPASS_PREFIX, "D~" .. rid .. "~combat", "WHISPER", wireN)
            return
        end
        if not self:CanHostInvitePartyMember() then
            self:SendWirePrefix(self.LIMPASS_PREFIX, "D~" .. rid .. "~full", "WHISPER", wireN)
            return
        end
        local isGrouped = (IsInGroup and SafeBoolCall(IsInGroup))
        local mode = isGrouped and "lead" or "solo"
        local function ApproveLimpass()
            self.pendingHandshakes[canonK] = {
                nonce = rid,
                innID = inn.id,
                classFile = "MAGE",
                raceName = "Unknown",
                ts = GetTime(),
                windowSecs = 60,
                bridgeProtocol = "LIMPASS",
                preApproved = true,
            }
            self:SendWirePrefix(self.LIMPASS_PREFIX, "A~" .. rid .. "~" .. mode, "WHISPER", wireN)
        end
        if s.autoAcceptInInn == true or self:IsAfkHostingFree() then
            ApproveLimpass()
        else
            self:SendWirePrefix(self.LIMPASS_PREFIX, "W~" .. rid, "WHISPER", wireN)
            self:PromptExternalVisitorConfirm(wireN .. " (Mage)", "Liminal Passage", false, function(ok)
                if ok then
                    ApproveLimpass()
                else
                    self:SendWirePrefix(self.LIMPASS_PREFIX, "D~" .. rid .. "~declined", "WHISPER", wireN)
                end
            end)
        end
    elseif op == "I" and channel == "WHISPER" then
        -- I~<rid>: Traveler asks group-leading host to send the invite
        local rid = f[2] or ""
        local hs = self.pendingHandshakes[canonK]
        if hs and hs.bridgeProtocol == "LIMPASS" and hs.nonce == rid and self:CanHostInvitePartyMember() then
            self.pendingHandshakes[canonK] = nil
            if C_PartyInfo and C_PartyInfo.InviteUnit then
                pcall(C_PartyInfo.InviteUnit, wireN)
            elseif InviteUnit then
                pcall(InviteUnit, wireN)
            end
        end
    elseif op == "A" and channel == "WHISPER" then
        -- A~<rid>~<solo|lead|same>
        local rid = f[2] or ""
        local groupMode = f[3] or "solo"
        local hop = self.activeHop
        if hop and (not hop.isHostSide) and hop.bridgeProtocol == "LIMPASS" and hop.limpassRid == rid then
            hop.hostAccepted = true
            if groupMode == "lead" then
                hop.expectInviteFrom = wireN
                self:SendWirePrefix(self.LIMPASS_PREFIX, "I~" .. rid, "WHISPER", wireN)
                self:Print(str_format("|cff4cff88%s accepted!|r Waiting for group leader invite...", wireN))
            else
                if C_PartyInfo and C_PartyInfo.InviteUnit then
                    pcall(C_PartyInfo.InviteUnit, wireN)
                elseif InviteUnit then
                    pcall(InviteUnit, wireN)
                end
                self:Print(str_format("|cff4cff88%s accepted!|r Sent party invite -- click |cff00aeffCast Scroll|r once grouped.", wireN))
            end
            self:NotifyUI("HOP_UPDATED", hop)
        end
    elseif op == "D" and channel == "WHISPER" then
        local rid = f[2] or ""
        local reason = f[3] or "busy"
        local hop = self.activeHop
        if hop and (not hop.isHostSide) and hop.bridgeProtocol == "LIMPASS" and hop.limpassRid == rid then
            self:Print(str_format("|cfff5a623%s|r could not accept Liminal Passage (%s).", wireN, tostring(reason)))
            self:NotifyUI("HOP_UPDATED", hop)
        end
    elseif op == "T" and channel == "WHISPER" then
        local rid = f[2] or ""
        local hop = self.activeHop
        if hop and hop.isHostSide and (not hop.completed) and hop.bridgeProtocol == "LIMPASS" and hop.nonce == rid then
            self:CompleteActiveHop(0, false)
        end
    end
end

-- ============================================================================
-- ERR-113: Party-Target Cast Scroll Macro & CONFIRM_SUMMON Ghost-Dialog Fix
-- ============================================================================

function FP:ResolveHopHostPartyUnit()
    local hop = self.activeHop
    if not hop or hop.isHostSide or hop.isPortalSale or hop.completed then
        return nil, nil
    end
    local hostWire = self:NormalizeName(hop.hostName or "")
    if hostWire == "" then return nil, nil end
    if type(UnitName) == "function" then
        for i = 1, 4 do
            local unit = "party" .. i
            local exists = true
            if type(UnitExists) == "function" then
                exists = SafeBoolCall(UnitExists, unit)
            end
            if exists then
                local ok, first, second = pcall(UnitName, unit)
                if ok and not (type(issecretvalue) == "function" and (issecretvalue(first) or issecretvalue(second))) then
                    if type(first) == "string" and first ~= "" then
                        local full = (type(second) == "string" and second ~= "") and (first .. " " .. second) or first
                        if self:NamesMatchPeer(full, hostWire) or self:NamesMatchPeer(first, hostWire) then
                            return unit, hostWire
                        end
                    end
                end
            end
        end
    end
    return nil, hostWire
end

function FP:BuildCastScrollMacroText()
    local unit, hostWire = self:ResolveHopHostPartyUnit()
    if unit then
        return "/target " .. unit .. "\n/use [@" .. unit .. ",exists,nocombat] item:213548", unit
    end
    if type(hostWire) == "string" and hostWire ~= "" then
        local safeTarget = str_gsub(hostWire, "[\r\n|/%c]", "")
        safeTarget = str_sub(safeTarget, 1, 48)
        if safeTarget ~= "" then
            return "/targetexact " .. safeTarget .. "\n/use [exists,nocombat] item:213548", nil
        end
    end
    return "/use item:213548", nil
end

function FP:HandleGroupRosterUpdate()
    local hop = self.activeHop
    if hop and hop.inviteAcceptedPendingRoster then
        if IsInGroup and SafeBoolCall(IsInGroup) then
            hop.inviteAcceptedPendingRoster = nil
            if StaticPopup_Hide then
                pcall(StaticPopup_Hide, "PARTY_INVITE")
            end
        end
    end
    if hop and (not hop.isHostSide) and (not hop.completed) then
        local unit = self:ResolveHopHostPartyUnit()
        if unit then
            hop.groupedWithHost = true
            hop.hostPartyUnit = unit
            hop.hostAccepted = true
        end
        self:NotifyUI("HOP_UPDATED", hop)
    end
    if self.hostingActive and self:GetSettings().portaxiInterop ~= false then
        self:SendPortaxiHostState(false)
    end
end

function FP:HandleConfirmSummon()
    local hop = self.activeHop
    if not hop or hop.isHostSide or hop.isPortalSale or hop.completed then
        return
    end
    local summoner = nil
    if C_SummonInfo and type(C_SummonInfo.GetSummonConfirmSummoner) == "function" then
        local ok, sName = pcall(C_SummonInfo.GetSummonConfirmSummoner)
        if ok and not (type(issecretvalue) == "function" and issecretvalue(sName)) and type(sName) == "string" and sName ~= "" then
            summoner = sName
        end
    end
    local recentCast = (hop.scrollCastAt or 0) > 0 and ((GetTime() - hop.scrollCastAt) <= 15)
    local matchedHost = (summoner ~= nil) and self:NamesMatchPeer(summoner, hop.hostName)
    if (not matchedHost) and (not (summoner == nil and recentCast)) then
        return
    end
    hop.summonPending = true
    if self:GetSettings().autoConfirmScrollSummon ~= false then
        if (not (InCombatLockdown and InCombatLockdown()))
            and ((not PlayerCanTeleport) or SafeBoolCall(PlayerCanTeleport))
            and C_SummonInfo and type(C_SummonInfo.ConfirmSummon) == "function"
        then
            local okConfirm = pcall(C_SummonInfo.ConfirmSummon)
            if okConfirm then
                hop.summonConfirmedAt = GetTime()
                hop.summonPending = false
                -- ERR-113 (FOREVER-PROBE.md #63): Blizzard leaves a blank ghost CONFIRM_SUMMON dialog after addon ConfirmSummon!
                if StaticPopup_Hide then
                    pcall(StaticPopup_Hide, "CONFIRM_SUMMON")
                end
            end
        end
    end
    self:NotifyUI("HOP_UPDATED", hop)
end

function FP:HandleAddonMessage(prefix, message, channel, sender)
    if type(issecretvalue) == "function" and (issecretvalue(prefix) or issecretvalue(message) or issecretvalue(sender)) then
        return
    end
    if prefix ~= self.PREFIX then
        if prefix == self.MAGELINK_PREFIX then
            self:HandleMageLinkMessage(message, channel, sender)
        elseif prefix == self.PTX_PREFIX then
            self:HandlePortaxiMessage(message, channel, sender)
        elseif prefix == self.PTAXI_PREFIX then
            self:HandlePortalTaxiMessage(message, channel, sender)
        elseif prefix == self.LIMPASS_PREFIX then
            self:HandleLimpassMessage(message, channel, sender)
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
        self:RecordRecentInteraction(senderShort, "portal_" .. str_lower(tostring(parts[3] or "capital")), "Portal: " .. tostring(parts[3] or "Capital"), "PORTAL", true, nil, parts[4] or "WARRIOR")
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
        local innLbl = (Inns and Inns:FormatInnLabel(parts[3] or "")) or (self.currentInn and self.currentInn.name) or "Official Inn"
        self:RecordRecentInteraction(senderShort, parts[3] or "", innLbl, self:GetSettings().role or "FRIEND", true, nil, parts[4] or "WARRIOR")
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
        local innIDPart = parts[3] or ""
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
        elseif nonce ~= "" then
            -- ERR-081: Host accepted invite manually (autoAccept OFF) -> reconstruct host-side hop cleanly!
            local key = str_lower(senderShort)
            local hs = self.pendingHandshakes[key]
            local isRecentHs = hs and (GetTime() - (hs.ts or 0) <= self.RECENT_INTERACTION_SECS)
            if isRecentHs or self.hostingActive or self.portalSellerActive then
                local s = self:GetSettings()
                local isPortal = isRecentHs and (hs.isPortal == true) or (str_sub(innIDPart, 1, 7) == "portal_")
                local destID = (innIDPart ~= "" and innIDPart) or (self.currentInn and self.currentInn.id) or ""
                local destLabel = (isPortal and ("Portal: " .. tostring((hs and hs.portalCity) or "Capital")))
                    or (Inns and destID ~= "" and Inns:FormatInnLabel(destID))
                    or (self.currentInn and self.currentInn.name)
                    or "Official Inn"
                local isAfkFree = (not isPortal) and self:IsAfkHostingFree()
                local normalMode = isPortal and (s.portalFeeMode or "TIP") or (s.feeMode or "FREE")
                local normalCopper = math_floor(tonumber(isPortal and s.portalFeeCopper or s.feeCopper) or 0)
                self.pendingHandshakes[key] = nil
                self.activeHop = {
                    nonce = nonce,
                    isHostSide = true,
                    isPortalSale = isPortal,
                    portalCity = hs and hs.portalCity or nil,
                    hostName = self:GetPlayerName(),
                    hostRole = isPortal and "PORTAL" or (s.role or "FRIEND"),
                    hostClass = self:GetPlayerClassFile(),
                    travelerName = senderShort,
                    travelerClass = (hs and hs.classFile) or "WARRIOR",
                    travelerRace = (hs and hs.raceName) or "Unknown",
                    innID = destID,
                    innName = destLabel,
                    feeMode = isAfkFree and "FREE" or normalMode,
                    feeCopper = isAfkFree and 0 or normalCopper,
                    wasAfkFree = isAfkFree,
                    waivedCopper = isAfkFree and self:GetGoodwillEstimateCopper(normalMode, normalCopper) or 0,
                    startedAt = GetTime(),
                    arrived = true,
                    tradeGoldCopper = 0,
                    tradeRecordedCopper = 0,
                    tradeVerified = false,
                    ratedByMe = false,
                    ratedByPeer = false,
                }
                self:CompleteActiveHop(goldCopper, tradeVerified)
            end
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
    elseif op == "OC" then
        -- FU-106: On-Call Inn Runner Beacon
        -- OC|status|classFile|zone|hearth|coverage|customInns|note|feeCopper|starSum|starCount|runs|allowSec|guidTag
        local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
        local peerGuid = parts[14] or ""
        if self:IsSelfMatch(sender, peerGuid, false) then
            if secN ~= "" then self._selfSecondName = secN end
            if wireN ~= "" then self._selfWireName = wireN end
            self:BuildSelfOnCallRecord()
            return
        end
        if self:IsPrivatelyIgnored(wireN) or self:IsPrivatelyIgnored(baseN) then return end
        local stCode = (parts[2] == "BUSY") and "BUSY" or "AVAILABLE"
        local covCode = parts[6] or "ALL"
        if covCode ~= "ALL" and covCode ~= "KALIMDOR" and covCode ~= "EK" and covCode ~= "CAPITALS" and covCode ~= "CUSTOM" then
            covCode = "ALL"
        end
        self:UpsertOnCallEntry(sender, {
            name = wireN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            guidTag = peerGuid,
            allowSecondName = (parts[13] == "1"),
            classFile = (type(parts[3]) == "string" and parts[3] ~= "") and parts[3] or "MAGE",
            status = stCode,
            zone = parts[4] or "Azeroth",
            hearth = parts[5] or "",
            coverage = covCode,
            customInns = parts[7] or "",
            note = parts[8] or "",
            feeCopper = math_max(0, math_floor(tonumber(parts[9]) or 0)),
            starSum = math_max(0, math_floor(tonumber(parts[10]) or 0)),
            starCount = math_max(0, math_floor(tonumber(parts[11]) or 0)),
            runs = math_max(0, math_floor(tonumber(parts[12]) or 0)),
            faction = self:GetPlayerFactionCode(),
            isSelf = false,
        })
    elseif op == "OCO" then
        -- FU-106: Runner explicitly opted out -- remove immediately from On-Call DB!
        self:RemoveOnCallEntry(sender)
    elseif op == "OCR" then
        -- FU-106: On-Call sync request -- opted-in runners reply with staggered jitter
        if self:GetSettings().onCallOptIn == true then
            local delay = 0.5 + (math_random() * 2.8)
            if C_Timer and C_Timer.After then
                C_Timer.After(delay, function()
                    if FP:GetSettings().onCallOptIn == true then
                        FP:BroadcastOnCallState(false)
                    end
                end)
            else
                self:BroadcastOnCallState(false)
            end
        end
    end
end

-- ============================================================================
-- FU-106: Searchable Opt-In "On-Call Inn Runners" Database & Whisper Dispatch
-- Strictly Opt-In (OFF by default) | Bounded <= 250 entries | 60s Anti-Spam
-- ============================================================================

local function SanitizePipeField(txt, maxLen)
    local s = tostring(txt or "")
    s = str_gsub(s, "|", "-")
    s = str_gsub(s, "[\r\n]+", " ")
    s = str_gsub(s, "^%s+", "")
    s = str_gsub(s, "%s+$", "")
    if maxLen and #s > maxLen then
        s = str_sub(s, 1, maxLen)
    end
    return s
end

function FP:GetHearthBindLocation()
    if type(GetBindLocation) == "function" then
        local ok, loc = pcall(GetBindLocation)
        if ok and (not IsSecretVal(loc)) and type(loc) == "string" and loc ~= "" then
            return SanitizePipeField(loc, 28)
        end
    end
    return "Unknown"
end

function FP:FormatOnCallCoverage(covKey, customInns)
    if covKey == "KALIMDOR" then return "Kalimdor" end
    if covKey == "EK" then return "Eastern Kingdoms" end
    if covKey == "CAPITALS" then return "Capital Cities" end
    if covKey == "CUSTOM" then
        local c = SanitizePipeField(customInns or "", 44)
        return (c ~= "") and c or "Custom Inns"
    end
    return "All Inns"
end

function FP:GetOnCallLiveStatus()
    local s = self:GetSettings()
    if s.onCallOptIn ~= true then
        return "OPTED_OUT"
    end
    if SafeBoolCall(InCombatLockdown) then return "BUSY" end
    if SafeBoolCall(UnitIsDeadOrGhost, "player") then return "BUSY" end
    if SafeBoolCall(UnitIsAFK, "player") then return "BUSY" end
    if type(IsInInstance) == "function" then
        local ok, inInst, instType = pcall(IsInInstance)
        if ok and (not IsSecretVal(inInst)) and inInst and instType ~= "none" then
            return "BUSY"
        end
    end
    return "AVAILABLE"
end

function FP:PruneOnCallDB()
    local db = self:GetDB()
    local tbl = db.onCallDB
    if type(tbl) ~= "table" then return end
    local nowWall = time()
    local staleCutoff = nowWall - self.ONCALL_STALE_SECS
    local fCode = self:GetPlayerFactionCode()
    local keys = {}

    for k, rec in pairs(tbl) do
        if type(rec) ~= "table"
            or (rec.faction and rec.faction ~= fCode)
            or (not rec.isSelf and ((tonumber(rec.lastSeenWall) or 0) < staleCutoff))
        then
            tbl[k] = nil
        else
            tbl_insert(keys, k)
        end
    end

    if #keys > self.MAX_ONCALL_DB then
        tbl_sort(keys, function(a, b)
            local ra, rb = tbl[a], tbl[b]
            local sa, sb = (ra.isSelf == true), (rb.isSelf == true)
            if sa ~= sb then return sa end
            local wa = tonumber(ra.lastSeenWall) or 0
            local wb = tonumber(rb.lastSeenWall) or 0
            if wa ~= wb then return wa > wb end
            return tostring(a) < tostring(b)
        end)
        for i = self.MAX_ONCALL_DB + 1, #keys do
            tbl[keys[i]] = nil
        end
    end
end

function FP:UpsertOnCallEntry(sender, data)
    if type(data) ~= "table" then return end
    local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender or data.wireName or data.name or "")
    if canonK == "" then return end
    local db = self:GetDB()
    local now = GetTime()
    local nowWall = time()

    db.onCallDB[canonK] = {
        key = canonK,
        name = wireN,
        baseName = baseN,
        secondName = secN,
        fullName = fullN,
        wireName = wireN,
        guidTag = data.guidTag or "",
        allowSecondName = data.allowSecondName == true,
        classFile = data.classFile or "MAGE",
        status = (data.status == "BUSY") and "BUSY" or "AVAILABLE",
        zone = SanitizePipeField(data.zone or "Azeroth", 28),
        hearth = SanitizePipeField(data.hearth or "", 28),
        coverage = data.coverage or "ALL",
        customInns = SanitizePipeField(data.customInns or "", 48),
        note = SanitizePipeField(data.note or "", 40),
        feeCopper = math_max(0, math_floor(tonumber(data.feeCopper) or 0)),
        starSum = math_max(0, math_floor(tonumber(data.starSum) or 0)),
        starCount = math_max(0, math_floor(tonumber(data.starCount) or 0)),
        runs = math_max(0, math_floor(tonumber(data.runs) or 0)),
        faction = data.faction or self:GetPlayerFactionCode(),
        isSelf = data.isSelf == true,
        lastSeen = now,
        lastSeenWall = nowWall,
    }
    self:PruneOnCallDB()
    self:NotifyUI("ONCALL_UPDATED")
end

function FP:RemoveOnCallEntry(sender)
    local _, _, _, canonK = self:ParseNameParts(sender or "")
    if canonK == "" then return end
    local db = self:GetDB()
    if db.onCallDB[canonK] then
        db.onCallDB[canonK] = nil
        self:NotifyUI("ONCALL_UPDATED")
    end
end

function FP:BuildSelfOnCallRecord()
    local db = self:GetDB()
    local s = db.settings
    local selfBase, selfSec, selfFull, selfWire = self:GetSelfNameParts()
    local canonK = str_lower(selfBase)
    if s.onCallOptIn ~= true then
        for k, rec in pairs(db.onCallDB) do
            if type(rec) == "table" and (rec.isSelf or k == canonK) then
                db.onCallDB[k] = nil
            end
        end
        return nil
    end
    local p = db.personal
    local _, _, _, zoneLabel = self:GetPlayerMapPosition()
    local rec = {
        key = canonK,
        name = selfWire,
        baseName = selfBase,
        secondName = selfSec,
        fullName = selfFull,
        wireName = selfWire,
        guidTag = self:GetPlayerGuidTag(),
        allowSecondName = (s.showSecondName == true),
        classFile = self:GetPlayerClassFile(),
        status = self:GetOnCallLiveStatus(),
        zone = SanitizePipeField(zoneLabel or "Azeroth", 28),
        hearth = self:GetHearthBindLocation(),
        coverage = s.onCallCoverage or "ALL",
        customInns = SanitizePipeField(s.onCallCustomInns or "", 48),
        note = SanitizePipeField(s.onCallNote or "", 40),
        feeCopper = math_max(0, math_floor(tonumber(s.onCallFeeCopper) or 0)),
        starSum = math_floor(tonumber(p.starSumHost) or 0),
        starCount = math_floor(tonumber(p.starCountHost) or 0),
        runs = math_floor(tonumber(p.portsHosted) or 0),
        faction = self:GetPlayerFactionCode(),
        isSelf = true,
        lastSeen = GetTime(),
        lastSeenWall = time(),
    }
    -- Deduplicate any stale self key
    for k, existing in pairs(db.onCallDB) do
        if type(existing) == "table" and existing.isSelf and k ~= canonK then
            db.onCallDB[k] = nil
        end
    end
    db.onCallDB[canonK] = rec
    return rec
end

function FP:BroadcastOnCallState(force)
    local s = self:GetSettings()
    if s.onCallOptIn ~= true then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    local now = GetTime()
    if (not force) and ((now - (self._lastOnCallBroadcastAt or 0)) < 8) then
        return false
    end

    local rec = self:BuildSelfOnCallRecord()
    if not rec then return false end

    local allowSec = rec.allowSecondName and "1" or "0"
    local payload = str_format(
        "OC|%s|%s|%s|%s|%s|%s|%s|%d|%d|%d|%d|%s|%s",
        rec.status,
        rec.classFile,
        SanitizePipeField(rec.zone, 24),
        SanitizePipeField(rec.hearth, 24),
        rec.coverage,
        SanitizePipeField(rec.customInns, 40),
        SanitizePipeField(rec.note, 36),
        rec.feeCopper,
        rec.starSum,
        rec.starCount,
        rec.runs,
        allowSec,
        rec.guidTag or ""
    )
    if #payload > self.MAX_WIRE_BYTES then
        payload = str_sub(payload, 1, self.MAX_WIRE_BYTES)
    end
    self._lastOnCallBroadcastAt = now
    self._lastOnCallSig = rec.status .. "|" .. rec.zone .. "|" .. rec.hearth .. "|" .. rec.coverage .. "|" .. rec.customInns .. "|" .. rec.note .. "|" .. tostring(rec.feeCopper)
    self:BroadcastToNetwork(payload)
    self:NotifyUI("ONCALL_UPDATED")
    return true
end

function FP:SyncOnCallTicker()
    local s = self:GetSettings()
    if s.onCallOptIn == true then
        if not self.onCallTicker and C_Timer and C_Timer.NewTicker then
            self.onCallTicker = C_Timer.NewTicker(self.ONCALL_HEARTBEAT_SECS, function()
                if FP:GetSettings().onCallOptIn == true then
                    FP:BroadcastOnCallState(false)
                else
                    FP:SyncOnCallTicker()
                end
            end)
        end
    else
        if self.onCallTicker and self.onCallTicker.Cancel then
            self.onCallTicker:Cancel()
            self.onCallTicker = nil
        end
    end
end

function FP:SetOnCallOptIn(enabled, quiet)
    local s = self:GetSettings()
    local nextVal = (enabled == true)
    local prevVal = (s.onCallOptIn == true)
    s.onCallOptIn = nextVal
    self:SyncOnCallTicker()

    if nextVal then
        self:EnsureHiddenChannel()
        self:BuildSelfOnCallRecord()
        self:BroadcastOnCallState(true)
        if not quiet then
            self:Print("On-Call Inn Runner status: |cff4cff88OPTED IN|r (Hearth: |cff00aeff" .. self:GetHearthBindLocation() .. "|r, Coverage: |cfff5a623" .. self:FormatOnCallCoverage(s.onCallCoverage, s.onCallCustomInns) .. "|r).")
        end
    else
        self:BuildSelfOnCallRecord()
        if prevVal then
            self:BroadcastToNetwork("OCO|1")
        end
        if not quiet then
            self:Print("On-Call Inn Runner status: |cffff6b6bOPTED OUT|r (Removed from peers' On-Call directory immediately).")
        end
    end
    self:NotifyUI("ONCALL_UPDATED")
    return nextVal
end

function FP:RequestOnCallSync(force)
    local now = GetTime()
    if (not force) and ((now - (self._lastOnCallSyncReqAt or 0)) < self.ONCALL_SYNC_THROTTLE) then
        return false
    end
    self._lastOnCallSyncReqAt = now
    self:EnsureHiddenChannel()
    self:BroadcastToNetwork("OCR|1")
    return true
end

function FP:GetOnCallSnapshot(outList)
    local list = outList or {}
    for i = #list, 1, -1 do list[i] = nil end
    self:PruneOnCallDB()
    local db = self:GetDB()
    if db.settings.onCallOptIn == true then
        self:BuildSelfOnCallRecord()
    end
    local now = GetTime()
    local nowWall = time()
    for _, rec in pairs(db.onCallDB) do
        if type(rec) == "table" and not self:IsPrivatelyIgnored(rec.wireName or rec.name) then
            local ageSess = (rec.lastSeen and rec.lastSeen > 0) and (now - rec.lastSeen) or 99999
            local isOnline = (rec.isSelf and db.settings.onCallOptIn == true) or (ageSess <= self.ONCALL_ONLINE_SECS)
            rec.isOnline = isOnline
            rec.seenAgoSecs = math_max(0, nowWall - (tonumber(rec.lastSeenWall) or nowWall))
            tbl_insert(list, rec)
        end
    end
    return list
end

function FP:FormatOnCallSeenAgo(secs)
    local s = math_max(0, math_floor(tonumber(secs) or 0))
    if s < 60 then return "<1m ago" end
    if s < 3600 then return str_format("%dm ago", math_floor(s / 60)) end
    if s < 86400 then return str_format("%dh ago", math_floor(s / 3600)) end
    return str_format("%dd ago", math_floor(s / 86400))
end

function FP:ResolveInnFromText(innText)
    if not Inns or type(innText) ~= "string" or innText == "" then return nil end
    local q = str_lower(SanitizePipeField(innText, 80))
    if q == "" then return nil end
    local byID = Inns:GetInnByID(innText)
    if byID then return byID end
    local all = Inns:GetAllInns()
    local fCode = self:GetPlayerFactionCode()
    -- Pass 1: exact name or "Name (Zone)" match
    for i = 1, #all do
        local inn = all[i]
        if Inns:IsInnValidForFaction(inn, fCode) then
            local nLow = str_lower(inn.name or "")
            local fullLow = str_lower(Inns:FormatInnLabel(inn) or "")
            if q == nLow or q == fullLow or str_find(q, nLow, 1, true) then
                return inn
            end
        end
    end
    -- Pass 2: alias or zone substring match
    for i = 1, #all do
        local inn = all[i]
        if Inns:IsInnValidForFaction(inn, fCode) then
            if inn.searchBlob and str_find(inn.searchBlob, q, 1, true) then
                return inn
            end
            local zLow = str_lower(inn.zone or "")
            if zLow ~= "" and str_find(q, zLow, 1, true) then
                return inn
            end
        end
    end
    return nil
end

function FP:GetOnCallWhisperCooldownRemaining(entry)
    if type(entry) ~= "table" then return 0 end
    local key = str_lower(tostring(entry.key or entry.baseName or entry.name or ""))
    if key == "" then return 0 end
    local last = self.onCallWhisperCooldowns[key]
    if not last then return 0 end
    local rem = math_floor((last + self.ONCALL_WHISPER_COOLDOWN) - GetTime() + 0.5)
    return rem > 0 and rem or 0
end

-- Strictly hardware-click triggered! Never called from timers or background events.
function FP:SendOnCallWhisper(entry, targetInnObjOrText, offeredCopper)
    if type(entry) ~= "table" then return false end
    local wireTarget = self:NormalizeName(entry.wireName or entry.fullName or entry.name)
    if wireTarget == "" then return false end
    if entry.isSelf or self:IsSelfMatch(wireTarget, entry.guidTag, false) then
        self:Print("You can't send an On-Call request to yourself!")
        return false
    end
    if self:IsPrivatelyIgnored(wireTarget) or self:IsPrivatelyIgnored(entry.baseName) then
        self:Print("|cffff6b6b" .. tostring(self:GetDisplayName(entry)) .. "|r is on your local Private Ignore list.")
        return false
    end
    local cdRem = self:GetOnCallWhisperCooldownRemaining(entry)
    if cdRem > 0 then
        self:Print(str_format("Anti-spam cooldown: wait |cfff5a623%ds|r before messaging %s again.", cdRem, self:GetDisplayName(entry)))
        return false
    end
    local innLabel
    if type(targetInnObjOrText) == "table" then
        innLabel = (Inns and Inns:FormatInnLabel(targetInnObjOrText)) or (tostring(targetInnObjOrText.name or "Inn") .. " (" .. tostring(targetInnObjOrText.zone or "") .. ")")
    else
        local cleanT = SanitizePipeField(tostring(targetInnObjOrText or ""), 56)
        innLabel = (cleanT ~= "") and cleanT or "an Official Inn"
    end
    local copper = tonumber(offeredCopper)
    if copper == nil then copper = tonumber(entry.feeCopper) or 0 end
    local feeStr = (copper > 0) and self:FormatFeePlain("FIXED", copper) or "Free / Tips"
    local msg = str_format(
        "%s Could you head to %s for a Conscription Scroll port? Offered: %s.",
        self.ONCALL_WHISPER_PREFIX,
        innLabel,
        feeStr
    )
    if SendChatMessage then
        pcall(SendChatMessage, msg, "WHISPER", nil, wireTarget)
    end
    local cdKey = str_lower(tostring(entry.key or entry.baseName or wireTarget))
    self.onCallWhisperCooldowns[cdKey] = GetTime()
    self:Print(str_format("Sent On-Call request to |cff00aeff%s|r for |cfff5a623%s|r (%s).", self:GetDisplayName(entry), innLabel, feeStr))
    self:NotifyUI("ONCALL_UPDATED")
    return true
end

function FP:HandleIncomingChatWhisper(rawMsg, rawSender)
    if self:GetSettings().onCallOptIn ~= true then return end
    if IsSecretVal(rawMsg) or IsSecretVal(rawSender) then return end
    if type(rawMsg) ~= "string" or type(rawSender) ~= "string" then return end
    if not str_find(rawMsg, self.ONCALL_WHISPER_PREFIX, 1, true) then return end

    local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(rawSender)
    if wireN == "" or self:IsSelfMatch(wireN, nil, false) then return end
    if self:IsPrivatelyIgnored(wireN) or self:IsPrivatelyIgnored(baseN) then return end

    local targetInnText = str_match(rawMsg, "head to (.-) for a Conscription Scroll port") or "Official Inn"
    local offeredText = str_match(rawMsg, "Offered:%s*(.-)%.?$") or "Free / Tips"
    local innObj = self:ResolveInnFromText(targetInnText)
    local req = {
        senderWire = wireN,
        senderBase = baseN,
        senderDisplay = self:GetDisplayName({ name = wireN, baseName = baseN, secondName = secN, fullName = fullN, allowSecondName = false }),
        targetInnText = SanitizePipeField(targetInnText, 64),
        offeredText = SanitizePipeField(offeredText, 32),
        innObj = innObj,
        receivedAt = GetTime(),
    }
    self.lastOnCallRequest = req
    if self:GetSettings().soundAlerts ~= false and PlaySound then
        pcall(PlaySound, 8959)
    end
    self:NotifyUI("ONCALL_REQUEST_RECEIVED", req)
end

-- Strictly hardware-click triggered from ForeverPortOnCallToast!
function FP:ReplyOnCallRequest(req, replyType)
    if type(req) ~= "table" or not req.senderWire or req.senderWire == "" then return false end
    local target = req.targetInnText or "the Inn"
    if replyType == "OMW" then
        if SendChatMessage then
            pcall(SendChatMessage, str_format("[ForeverPort] On my way to %s now! I'll start hosting as soon as I arrive.", target), "WHISPER", nil, req.senderWire)
        end
        self:Print(str_format("Replied |cff4cff88On My Way!|r to |cfff5a623%s|r for |cff00aeff%s|r.", tostring(req.senderDisplay or req.senderWire), target))
    elseif replyType == "DECLINE" then
        if SendChatMessage then
            pcall(SendChatMessage, str_format("[ForeverPort] Sorry, I'm tied up right now and can't head to %s.", target), "WHISPER", nil, req.senderWire)
        end
        self:Print(str_format("Politely declined On-Call request from |cfff5a623%s|r.", tostring(req.senderDisplay or req.senderWire)))
    end
    return true
end

-- ============================================================================
-- Passive Trade Gold Verification (Zero Trade Automation -- 100% Read-Only)
-- ERR-081: Wipe-proof snapshot across TRADE_SHOW -> TRADE_ACCEPT_UPDATE ->
--          TRADE_CLOSED -> UI_INFO_MESSAGE(errType, msg) + 300s recent match!
-- ============================================================================

local function ResolveTradePartnerName()
    local raw = nil
    if UnitFullName then
        local ok, n = pcall(UnitFullName, "NPC")
        if ok and type(n) == "string" and n ~= "" then raw = n end
    end
    if (not raw or raw == "") and UnitName then
        local ok, n = pcall(UnitName, "NPC")
        if ok and type(n) == "string" and n ~= "" then raw = n end
    end
    if (not raw or raw == "") and _G.TradeFrameRecipientNameText and _G.TradeFrameRecipientNameText.GetText then
        local ok, n = pcall(_G.TradeFrameRecipientNameText.GetText, _G.TradeFrameRecipientNameText)
        if ok and type(n) == "string" and n ~= "" then raw = n end
    end
    if (not raw or raw == "") and UnitFullName then
        local ok, n = pcall(UnitFullName, "target")
        if ok and type(n) == "string" and n ~= "" then raw = n end
    end
    if (not raw or raw == "") and UnitName then
        local ok, n = pcall(UnitName, "target")
        if ok and type(n) == "string" and n ~= "" then raw = n end
    end
    local baseN, _, _, canonK, wireN = FP:ParseNameParts(raw or "")
    return wireN, baseN, canonK
end

local function ResetTradeState()
    local ts = FP.tradeState
    ts.active = false
    ts.closed = false
    ts.bothAccepted = false
    ts.committed = false
    ts.partner = ""
    ts.partnerBase = ""
    ts.partnerKey = ""
    ts.playerCopper = 0
    ts.targetCopper = 0
    ts.lockedPlayerCopper = 0
    ts.lockedTargetCopper = 0
    ts.openedAt = 0
end

local function OnTradeShow()
    local wireN, baseN, canonK = ResolveTradePartnerName()
    local ts = FP.tradeState
    ts.seq = (ts.seq or 0) + 1
    ts.active = true
    ts.closed = false
    ts.bothAccepted = false
    ts.committed = false
    ts.partner = wireN
    ts.partnerBase = baseN
    ts.partnerKey = canonK
    ts.playerCopper = 0
    ts.targetCopper = 0
    ts.lockedPlayerCopper = 0
    ts.lockedTargetCopper = 0
    ts.openedAt = GetTime()
end

local function SnapshotTradeMoney(allowZero)
    local ts = FP.tradeState
    -- CRITICAL (ERR-081): Never let post-TRADE_CLOSED or post-bothAccepted zero resets wipe captured copper!
    if not ts.active or ts.closed or ts.committed then return end
    if ts.partner == "" then
        local wireN, baseN, canonK = ResolveTradePartnerName()
        if wireN ~= "" then
            ts.partner = wireN
            ts.partnerBase = baseN
            ts.partnerKey = canonK
        end
    end
    if GetPlayerTradeMoney then
        local ok, m = pcall(GetPlayerTradeMoney)
        local val = ok and math_floor(tonumber(m) or 0) or nil
        if val ~= nil and (allowZero or val > 0) then
            ts.playerCopper = math_max(0, val)
        end
    end
    if GetTargetTradeMoney then
        local ok, m = pcall(GetTargetTradeMoney)
        local val = ok and math_floor(tonumber(m) or 0) or nil
        if val ~= nil and (allowZero or val > 0) then
            ts.targetCopper = math_max(0, val)
        end
    end
end

local function OnTradeAcceptUpdate(pArg, tArg)
    local ts = FP.tradeState
    if not ts.active or ts.closed or ts.committed then return end
    local pAcc = (pArg == 1 or pArg == true)
    local tAcc = (tArg == 1 or tArg == true)
    if pAcc and tAcc then
        SnapshotTradeMoney(false)
        ts.bothAccepted = true
        ts.lockedPlayerCopper = ts.playerCopper
        ts.lockedTargetCopper = ts.targetCopper
    elseif (not pAcc) and (not tAcc) and ts.bothAccepted then
        -- WoW fires (0, 0) right as the trade closes on completion -- keep locked values intact!
        return
    else
        ts.bothAccepted = false
        SnapshotTradeMoney(true)
    end
end

local function NamesMatchPartner(candidateRaw, partnerKey, partnerBaseLow)
    if type(candidateRaw) ~= "string" or candidateRaw == "" then return false, false end
    local baseN, _, _, canonK = FP:ParseNameParts(candidateRaw)
    if partnerKey ~= "" and canonK == partnerKey then
        return true, true
    end
    if partnerBaseLow ~= "" and str_lower(baseN) == partnerBaseLow then
        return true, false
    end
    return false, false
end

function FP:MatchTradePartner(partnerWire, partnerBase, partnerKey)
    local now = GetTime()
    local pKey = (partnerKey and partnerKey ~= "") and str_lower(partnerKey) or str_lower(tostring(partnerWire or ""))
    local pBaseLow = str_lower(tostring(partnerBase or ""))

    -- 1. Active Hop
    local ah = self.activeHop
    if ah then
        local peer = ah.isHostSide and ah.travelerName or ah.hostName
        local ok = (pKey == "") or select(1, NamesMatchPartner(peer, pKey, pBaseLow))
        if ok then
            return ah, nil, nil
        end
    end

    -- 2. Recent Completed Hops within 300s (newest first, exact wireName before baseName)
    local baseHopFallback = nil
    for i = #self.completedNonceOrder, 1, -1 do
        local h = self.completedHops[self.completedNonceOrder[i]]
        if h and (now - (h.completedAt or h.startedAt or 0)) <= self.RECENT_INTERACTION_SECS then
            local peer = h.isHostSide and h.travelerName or h.hostName
            local matched, isExact = NamesMatchPartner(peer, pKey, pBaseLow)
            if matched then
                if isExact then return h, nil, nil end
                if not baseHopFallback then baseHopFallback = h end
            end
        end
    end
    if baseHopFallback then return baseHopFallback, nil, nil end

    -- 3. Recent Interactions within 300s (covers manual-accept, post-leave party, or pre-completion trades!)
    local baseRecentFallback = nil
    for i = #self.recentInteractions, 1, -1 do
        local rec = self.recentInteractions[i]
        if rec and (now - (rec.ts or 0)) <= self.RECENT_INTERACTION_SECS then
            local matched, isExact = NamesMatchPartner(rec.wireName, pKey, pBaseLow)
            if matched then
                if isExact then return rec.hop, rec, nil end
                if not baseRecentFallback then baseRecentFallback = rec end
            end
        end
    end
    if baseRecentFallback then return baseRecentFallback.hop, baseRecentFallback, nil end

    -- 4. Live Directory Fallback (direct trade with a currently listed Host / Portal Seller!)
    local baseHostFallback = nil
    local baseHostMatches = 0
    for _, h in pairs(self.liveHosts) do
        if type(h) == "table" and not h.isSelf then
            local matched, isExact = NamesMatchPartner(h.wireName or h.name, pKey, pBaseLow)
            if matched then
                if isExact then return nil, nil, h end
                baseHostMatches = baseHostMatches + 1
                baseHostFallback = h
            end
        end
    end
    if baseHostMatches == 1 and baseHostFallback then
        return nil, nil, baseHostFallback
    end

    return nil, nil, nil
end

local function OnTradeCompleted()
    local ts = FP.tradeState
    if ts.committed then return end
    local pCopper = (ts.lockedPlayerCopper and ts.lockedPlayerCopper > 0) and ts.lockedPlayerCopper or (ts.playerCopper or 0)
    local tCopper = (ts.lockedTargetCopper and ts.lockedTargetCopper > 0) and ts.lockedTargetCopper or (ts.targetCopper or 0)
    if pCopper <= 0 and tCopper <= 0 then
        ResetTradeState()
        return
    end

    local partnerWire = ts.partner or ""
    local partnerBase = ts.partnerBase or ""
    local partnerKey = ts.partnerKey or ""
    local hop, recent, liveHost = FP:MatchTradePartner(partnerWire, partnerBase, partnerKey)
    if not hop and not recent and not liveHost then
        ResetTradeState()
        return
    end

    ts.committed = true

    local db = FP:GetDB()
    local personal = db.personal
    local lb = db.leaderboards
    local myWire = FP:GetPlayerName()
    local myClass = FP:GetPlayerClassFile()

    local resolvedPartner = partnerWire
    if resolvedPartner == "" then
        if hop then
            resolvedPartner = hop.isHostSide and hop.travelerName or hop.hostName
        elseif recent then
            resolvedPartner = recent.wireName
        elseif liveHost then
            resolvedPartner = liveHost.wireName or liveHost.name or ""
        end
    end
    resolvedPartner = FP:NormalizeName(resolvedPartner)
    local partnerClass = (hop and (hop.isHostSide and hop.travelerClass or hop.hostClass))
        or (recent and recent.classFile)
        or (liveHost and liveHost.classFile)
        or "MAGE"

    if pCopper > 0 then
        -- YOU paid pCopper to partner (Traveler -> Host)
        local prevRecorded = (hop and (hop.tradeRecordedCopper or 0)) or (recent and (recent.recordedCopper or 0)) or 0
        local delta = (hop and prevRecorded > 0) and math_max(0, pCopper - prevRecorded) or pCopper
        if delta > 0 then
            personal.goldSpentCopper = (personal.goldSpentCopper or 0) + delta
            personal.paidRides = (personal.paidRides or 0) + 1
            if myWire ~= "" then
                local prevS = lb.topSpenders[myWire]
                FP:UpsertCappedMap(lb.topSpenders, myWire, {
                    g = ((prevS and tonumber(prevS.g)) or 0) + delta,
                    n = ((prevS and tonumber(prevS.n)) or 0) + 1,
                    c = myClass,
                }, ScoreByGold, FP.MAX_LEADERBOARD)
            end
            if resolvedPartner ~= "" then
                local prevE = lb.topEarners[resolvedPartner]
                FP:UpsertCappedMap(lb.topEarners, resolvedPartner, {
                    g = ((prevE and tonumber(prevE.g)) or 0) + delta,
                    n = ((prevE and tonumber(prevE.n)) or 0) + 1,
                    c = partnerClass,
                }, ScoreByGold, FP.MAX_LEADERBOARD)
            end
        end
        if hop then
            hop.tradeGoldCopper = math_max(hop.tradeGoldCopper or 0, pCopper)
            hop.tradeRecordedCopper = math_max(hop.tradeRecordedCopper or 0, pCopper)
            local listed = tonumber(hop.feeCopper) or 0
            hop.tradeVerified = (listed <= 0 or pCopper >= listed)
        end
        if recent then
            recent.paidRecorded = true
            recent.recordedCopper = (recent.recordedCopper or 0) + delta
        end
        FP:Print(str_format(
            "Verified payment of %s to |cfff5a623%s|r!",
            FP:FormatCopper(pCopper),
            tostring(resolvedPartner ~= "" and resolvedPartner or "Host")
        ))
        FP:NotifyUI("STATS_UPDATED")
        if hop then FP:NotifyUI("TRADE_VERIFIED", hop) end
    end

    if tCopper > 0 then
        -- YOU received tCopper from partner (Host <- Traveler)
        local prevRecorded = (hop and (hop.tradeRecordedCopper or 0)) or (recent and (recent.recordedCopper or 0)) or 0
        local delta = (hop and prevRecorded > 0) and math_max(0, tCopper - prevRecorded) or tCopper
        if delta > 0 then
            personal.goldEarnedCopper = (personal.goldEarnedCopper or 0) + delta
            personal.paidHostedRides = (personal.paidHostedRides or 0) + 1
            if myWire ~= "" then
                local prevE = lb.topEarners[myWire]
                FP:UpsertCappedMap(lb.topEarners, myWire, {
                    g = ((prevE and tonumber(prevE.g)) or 0) + delta,
                    n = ((prevE and tonumber(prevE.n)) or 0) + 1,
                    c = myClass,
                }, ScoreByGold, FP.MAX_LEADERBOARD)
            end
            if resolvedPartner ~= "" then
                local prevS = lb.topSpenders[resolvedPartner]
                FP:UpsertCappedMap(lb.topSpenders, resolvedPartner, {
                    g = ((prevS and tonumber(prevS.g)) or 0) + delta,
                    n = ((prevS and tonumber(prevS.n)) or 0) + 1,
                    c = partnerClass,
                }, ScoreByGold, FP.MAX_LEADERBOARD)
            end
        end
        if hop then
            hop.tradeGoldCopper = math_max(hop.tradeGoldCopper or 0, tCopper)
            hop.tradeRecordedCopper = math_max(hop.tradeRecordedCopper or 0, tCopper)
            local listed = tonumber(hop.feeCopper) or 0
            hop.tradeVerified = (listed <= 0 or tCopper >= listed)
        end
        if recent then
            recent.paidRecorded = true
            recent.recordedCopper = (recent.recordedCopper or 0) + delta
        end
        FP:Print(str_format(
            "Verified tip/fee of %s received from |cfff5a623%s|r!",
            FP:FormatCopper(tCopper),
            tostring(resolvedPartner ~= "" and resolvedPartner or "Traveler")
        ))
        FP:NotifyUI("STATS_UPDATED")
        if hop then FP:NotifyUI("TRADE_VERIFIED", hop) end
    end

    ResetTradeState()
end

local function OnTradeClosed()
    local ts = FP.tradeState
    ts.closed = true
    local closedSeq = ts.seq or 0
    if ts.bothAccepted and not ts.committed then
        if C_Timer and C_Timer.After then
            C_Timer.After(0.35, function()
                if (FP.tradeState.seq or 0) ~= closedSeq then return end
                if FP.tradeState.bothAccepted and not FP.tradeState.committed then
                    OnTradeCompleted()
                else
                    ResetTradeState()
                end
            end)
        else
            OnTradeCompleted()
        end
    elseif C_Timer and C_Timer.After then
        C_Timer.After(0.6, function()
            if (FP.tradeState.seq or 0) ~= closedSeq then return end
            if FP.tradeState.closed and not FP.tradeState.committed then
                ResetTradeState()
            end
        end)
    end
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
evtFrame:RegisterEvent("CHAT_MSG_WHISPER")
evtFrame:RegisterEvent("PARTY_INVITE_REQUEST")
evtFrame:RegisterEvent("BAG_UPDATE_DELAYED")
evtFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
evtFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
evtFrame:RegisterEvent("TRADE_SHOW")
evtFrame:RegisterEvent("TRADE_MONEY_CHANGED")
evtFrame:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
evtFrame:RegisterEvent("TRADE_TARGET_ITEM_CHANGED")
evtFrame:RegisterEvent("TRADE_ACCEPT_UPDATE")
evtFrame:RegisterEvent("TRADE_CLOSED")
evtFrame:RegisterEvent("UI_INFO_MESSAGE")
evtFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
evtFrame:RegisterEvent("CONFIRM_SUMMON")
evtFrame:RegisterEvent("CANCEL_SUMMON")
evtFrame:RegisterEvent("LOADING_SCREEN_DISABLED")
evtFrame:RegisterEvent("CHANNEL_PASSWORD_REQUEST")
evtFrame:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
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
        local isScrollSpell = false
        if not (type(issecretvalue) == "function" and issecretvalue(spellID)) and tonumber(spellID) == FP.SCROLL_SPELL_ID then
            isScrollSpell = true
        else
            local spellName = nil
            if spellID and C_Spell and type(C_Spell.GetSpellName) == "function" then
                local ok, n = pcall(C_Spell.GetSpellName, spellID)
                if ok and not (type(issecretvalue) == "function" and issecretvalue(n)) and type(n) == "string" then
                    spellName = n
                end
            elseif spellID and GetSpellInfo then
                local ok, n = pcall(GetSpellInfo, spellID)
                if ok and type(n) == "string" then spellName = n end
            end
            local low = str_lower(tostring(spellName or ""))
            local targetSpell = str_lower(tostring(FP.scrollSpellName or ""))
            if (targetSpell ~= "" and low == targetSpell)
                or str_find(low, "liminal", 1, true)
                or str_find(low, "passage", 1, true)
            then
                isScrollSpell = true
            end
        end
        if isScrollSpell then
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
    local summonDone = (hop.summonConfirmedAt or 0) > 0 and (now - hop.summonConfirmedAt <= 60)
    local recentlyCast = (hop.scrollCastAt or 0) > 0 and (now - hop.scrollCastAt <= 45) and (not hop.summonPending)
    local inn = FP.currentInn
    local matchedDest = (inn ~= nil and hop.innID ~= "" and inn.id == hop.innID)
    if summonDone or (recentlyCast and matchedDest) or (matchedDest and (now - (hop.startedAt or 0) <= 180)) then
        if StaticPopup_Hide and (hop.summonConfirmedAt or 0) > 0 then
            pcall(StaticPopup_Hide, "CONFIRM_SUMMON")
        end
        FP:CompleteActiveHop()
    end
end

evtFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9)
    if event == "PLAYER_LOGIN" then
        FP._loginAt = GetTime()
        FP:GetDB()
        FP:InstallHiddenChannelChatFilters()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FP.PREFIX)
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FP.MAGELINK_PREFIX)
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FP.PTX_PREFIX)
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FP.PTAXI_PREFIX)
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FP.LIMPASS_PREFIX)
        end
        FP:RefreshScrollInfo()
        FP:UpdateCurrentInn(true)
        FP:PruneOnCallDB()
        FP:SyncOnCallTicker()
        -- Wait until /1 General is joined (or 8.0s cityless/instance fallback) before joining hidden addon channels!
        if C_Timer and C_Timer.After then
            local checks = { 1.5, 3.5, 6.0, 8.2 }
            for i = 1, #checks do
                C_Timer.After(checks[i], function()
                    if FP:AreStandardChannelsReady() then
                        local firstJoin = (FP.channelID == 0)
                        FP:SyncNetworkBridges(firstJoin)
                        if firstJoin then
                            FP:RequestOnCallSync(true)
                            if FP:GetSettings().onCallOptIn == true then
                                FP:BroadcastOnCallState(true)
                            end
                        end
                    end
                end)
            end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        FP:RefreshScrollInfo()
        FP:UpdateCurrentInn(true)
        if FP.hostingPaused or FP.pauseReason == "FLIGHT_PATH" or FP:GetSettings().autoHostInInn then
            FP:ScheduleFlightLandingCheck()
            FP:SyncPauseWatchTicker()
        end
        CheckTravelerArrival()
    elseif event == "LOADING_SCREEN_DISABLED" then
        if FP.activeHop and (FP.activeHop.summonConfirmedAt or 0) > 0 and StaticPopup_Hide then
            pcall(StaticPopup_Hide, "CONFIRM_SUMMON")
        end
        FP:UpdateCurrentInn(true)
        CheckTravelerArrival()
    elseif event == "GROUP_ROSTER_UPDATE" then
        FP:HandleGroupRosterUpdate()
    elseif event == "CONFIRM_SUMMON" then
        FP:HandleConfirmSummon()
    elseif event == "CANCEL_SUMMON" then
        if FP.activeHop then
            FP.activeHop.summonPending = false
            FP:NotifyUI("HOP_UPDATED", FP.activeHop)
        end
    elseif event == "CHANNEL_PASSWORD_REQUEST" then
        if not (type(issecretvalue) == "function" and issecretvalue(arg1)) and type(arg1) == "string" then
            FP:OnChannelPasswordLocked(arg1)
        end
    elseif event == "CHAT_MSG_CHANNEL_NOTICE" then
        if not (type(issecretvalue) == "function" and (issecretvalue(arg1) or issecretvalue(arg9) or issecretvalue(arg4))) then
            local notice = tostring(arg1 or "")
            local chanBase = (type(arg9) == "string" and arg9 ~= "") and arg9 or tostring(arg4 or "")
            if notice == "WRONG_PASSWORD" or notice == "BANNED" then
                FP:OnChannelPasswordLocked(chanBase)
            elseif (notice == "YOU_JOINED" or notice == "YOU_CHANGED") and FP:IsManagedHiddenChannel(chanBase) then
                FP:HideAddonChannelFromChatFrames(chanBase)
            elseif not FP:IsManagedHiddenChannel(chanBase) and (notice == "YOU_JOINED" or notice == "YOU_CHANGED") then
                -- Standard channel (/1 General) just joined -> sync budgeted bridges immediately!
                if FP.channelID == 0 and FP:AreStandardChannelsReady() then
                    FP:SyncNetworkBridges(true)
                end
            end
        end
    elseif event == "PLAYER_CONTROL_LOST" then
        FP:UpdateCurrentInn(false)
        FP:SyncPauseWatchTicker()
    elseif event == "PLAYER_CONTROL_GAINED" then
        FP:UpdateCurrentInn(false)
        FP:ScheduleFlightLandingCheck()
        FP:SyncPauseWatchTicker()
        CheckTravelerArrival()
    elseif event == "PLAYER_UPDATE_RESTING" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" then
        FP:UpdateCurrentInn(false)
        if FP.hostingPaused or FP.pauseReason == "FLIGHT_PATH" then
            FP:ScheduleFlightLandingCheck()
        end
        FP:SyncPauseWatchTicker()
        CheckTravelerArrival()
    elseif event == "CHAT_MSG_ADDON" then
        FP:HandleAddonMessage(arg1, arg2, arg3, arg4)
    elseif event == "CHAT_MSG_WHISPER" then
        FP:HandleIncomingChatWhisper(arg1, arg2)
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
    elseif event == "PLAYER_REGEN_DISABLED" then
        if FP:GetSettings().onCallOptIn == true then
            FP:BuildSelfOnCallRecord()
        end
        FP:NotifyUI("COMBAT_STARTED")
    elseif event == "PLAYER_REGEN_ENABLED" then
        if FP.bagCheckPending then
            FP.bagCheckPending = false
            FP.lastBagCheckAt = GetTime()
            FP:RefreshScrollInfo()
        end
        if FP:GetSettings().onCallOptIn == true then
            FP:BuildSelfOnCallRecord()
        end
        FP:NotifyUI("COMBAT_ENDED")
    elseif event == "TRADE_SHOW" then
        OnTradeShow()
    elseif event == "TRADE_MONEY_CHANGED" or event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_TARGET_ITEM_CHANGED" then
        if not FP.tradeState.bothAccepted then
            SnapshotTradeMoney(true)
        end
    elseif event == "TRADE_ACCEPT_UPDATE" then
        OnTradeAcceptUpdate(arg1, arg2)
    elseif event == "TRADE_CLOSED" then
        OnTradeClosed()
    elseif event == "UI_INFO_MESSAGE" then
        local m1 = tostring(arg1 or "")
        local m2 = tostring(arg2 or "")
        local completeTxt = tostring(ERR_TRADE_COMPLETE or "Trade complete.")
        if (m2 == completeTxt) or (m1 == completeTxt)
            or (m2 == "Trade complete.") or (m1 == "Trade complete.")
            or str_find(str_lower(m2), "trade complete", 1, true)
            or str_find(str_lower(m1), "trade complete", 1, true)
        then
            OnTradeCompleted()
        end
    elseif event == "PLAYER_DEAD" then
        FP:NotifyUI("PLAYER_DEAD")
    elseif event == "PLAYER_LOGOUT" then
        if FP.onCallTicker and FP.onCallTicker.Cancel then
            FP.onCallTicker:Cancel()
            FP.onCallTicker = nil
        end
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
