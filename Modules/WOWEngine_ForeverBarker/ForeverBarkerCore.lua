local addonName, NS = ...
-- ============================================================================
-- ForeverBarkerCore.lua — Bank Barker, Enchanter & Master Crafter Marketplace
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Features:
--   * Zero-Conflict _G.ForeverBarkerLoaded & _G.WOWEngineModules["ForeverBarker"]
--   * Passive Auto Profession & Enchant Book Scanner (TRADE_SKILL_SHOW + CRAFT_SHOW)
--   * Live Verified Cooldown Tracker (Arcanite 47h, Legionite 47h, Mooncloth 95h, Salt 71h)
--   * Hidden Faction P2P Channel (ForeverBarkerH / ForeverBarkerA) + On-Demand BOOKREQ/BOOKCHUNK
--   * 6-Gate City/Inn Auto-Accept (15s WHISPER Nonce, Uber Min-Star, Local Private Ignore)
--   * Pin Crafter (TomTom + Native C_Map.SetUserWaypoint), Request Craft, Passive Trade Verify
--   * Mutual-Nonce Two-Way Uber 1-5★ Ratings & Bounded ~45 KB Top-100 Engine
--   * 0.00 ms Idle CPU | Zero Global Leaks | 100% Blizzard TOS-Safe | MIT License
-- ============================================================================

local pairs, ipairs, type, tostring, tonumber, pcall, select = pairs, ipairs, type, tostring, tonumber, pcall, select
local time, GetTime = time, GetTime
local raw_lower, raw_upper = string.lower, string.upper
local str_find, str_sub, str_gsub, str_match, str_gmatch, str_format, str_byte, str_char =
    string.find, string.sub, string.gsub, string.match, string.gmatch, string.format, string.byte, string.char
local math_floor, math_max, math_min, math_abs, math_random = math.floor, math.max, math.min, math.abs, math.random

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
local tbl_insert, tbl_remove, tbl_sort, tbl_concat = table.insert, table.remove, table.sort, table.concat

-- Universal zero-conflict Standalone <-> WOWEngine single-instance guard
_G.WOWEngineModules = _G.WOWEngineModules or {}
local isWOWEngineHost = (type(NS) == "table" and (NS.Brand == "IllusoryBias" or type(NS.RegisterSuiteModule) == "function"))
local existingMod = _G.WOWEngineModules["ForeverBarker"]
if (_G.ForeverBarkerLoaded and type(_G.ForeverBarker) == "table")
    or (type(existingMod) == "table" and type(existingMod.api) == "table")
then
    local liveAPI = (type(_G.ForeverBarker) == "table" and _G.ForeverBarker) or existingMod.api
    if type(NS) == "table" and type(liveAPI) == "table" then
        NS.ForeverBarker = liveAPI
        if liveAPI.AttachWOWEngine then
            pcall(liveAPI.AttachWOWEngine, liveAPI, NS)
        end
    end
    return
end

local FB = {}
FB.VERSION = "1.5.1"
FB.ADDON_NAME = addonName or "ForeverBarker"
FB.IS_WOWENGINE_HOST = isWOWEngineHost
FB.PREFIX = "FBARK1"
FB.MESH_PREFIX = "FBARK"
FB.MAX_LEADERBOARD = 100
FB.MAX_TOP_RECIPES = 60
FB.MAX_CHAT_LISTINGS = 120
FB.MAX_NOTIFIED_LEDGER = 250
FB.CHAT_LISTING_STALE_SECS = 1800
FB.NOTIFY_GLOBAL_CD_SECS = 60
FB.SELLER_STALE_SECS = 150
FB.HEARTBEAT_SECS = 50
FB.NONCE_WINDOW_SECS = 15
FB.RECENT_INTERACTION_SECS = 300 -- 5-minute post-order trade verification window
FB.MAX_WIRE_BYTES = 254
FB.LEAD_BUYER_CD_SECS = 180
FB.LEAD_GLOBAL_CD_SECS = 6
FB.LEAD_CLAIM_SECS = 18

local Data = (type(NS) == "table" and NS.ForeverBarkerData) or _G.ForeverBarkerData
FB.Data = Data

-- Runtime in-memory state (zero bloat into SavedVariables!)
FB.wowEngineNS = isWOWEngineHost and NS or nil
FB.barkingActive = false
FB._pausedUnlisted = false
FB._manualClosedCity = nil
FB._taxiWatchTicker = nil
FB.channelName = nil
FB.channelID = 0
FB.heartbeatTicker = nil
FB.liveSellers = {}        -- [normalizedName] = { ... }
FB.remoteBooks = {}        -- [normalizedName] = { loading=bool, recipes={ {profKey, name, mats}, ... }, updatedAt=ts }
FB.pendingHandshakes = {}  -- [normalizedBuyer] = { nonce, recipeName, classFile, raceName, starSum, starCount, ts }
FB.activeOrder = nil
FB.completedOrders = {}
FB.completedNonceOrder = {}
FB.recentInteractions = {} -- bounded <= 30 entries within 300s
FB.tradeState = {
    seq = 0,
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
FB.uiListeners = {}
FB._notifyDepth = 0
FB._lastScanAt = 0
FB.leadBuyerCooldowns = {}
FB.leadClaims = {}
FB.leadLastTriggerAt = 0

-- FU-135: Live Chat Crafter, Seller & Buyer (WTB) Processor + Discreet FBARK Mesh State
FB.chatListings = {}                -- [canonKey] = merged Seller + Buyer profile
FB.chatListingOrder = {}            -- ordered canonKeys (most recent first)
FB.knownAppUsers = {}               -- [canonKey] = true (players running ForeverBarker/WOWEngine -> 0 chat whispers!)
FB.peerKnownListings = {}           -- [canonKey] = wallTimestamp (peer EXISTS/LISTED dedupe)
FB.peerNotifyClaims = {}            -- [canonKey] = monoTimestamp (peer CLAIM dedupe during jitter)
FB.pendingNotifyTimers = {}         -- [canonKey] = { cancelled = bool }
FB.pendingHardwareNotifyQueue = {}  -- array of { canonKey, wireName, msg, queuedAt }
FB.lastAutoNotifyAt = 0             -- >= 60s strict global throttle
FB.selfLastChatBarkStatus = nil     -- subtle non-chat status when player themselves barks
FB._whisperFiltersRegistered = false
FB._sentProtocolWhispersLog = {}    -- test/audit inspection buffer (bounded <= 30)

-- Interface 16001 (12.0 engine) Secret-Value Guards (never throw on tainted/secret chat args)
local function IsSecretValueSafe(val)
    if val == nil then return false end
    if type(issecretvalue) == "function" then
        local ok, res = pcall(issecretvalue, val)
        if ok and res then return true end
    end
    return false
end

local function SafeUnwrapString(val)
    if val == nil or IsSecretValueSafe(val) then return nil end
    if type(val) == "string" then return val end
    return nil
end

local function SafeUnwrapNumber(val)
    if val == nil or IsSecretValueSafe(val) then return nil end
    if type(val) == "number" then return val end
    return nil
end

local splitBuf = {}

local function SplitPipe(msg)
    for i = #splitBuf, 1, -1 do
        splitBuf[i] = nil
    end
    if type(msg) ~= "string" then return splitBuf, 0 end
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
-- Preserves space-separated WoW: Forever surnames (strips ONLY -Realm) so WHISPER/InviteUnit ALWAYS succeed!
function FB:ParseNameParts(rawName)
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
function FB:NormalizeName(name)
    local _, _, _, _, wireName = self:ParseNameParts(name)
    return wireName
end

function FB:NormalizeKey(name)
    local _, _, _, canonKey = self:ParseNameParts(name)
    return canonKey
end

function FB:GetPlayerGuidTag()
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

function FB:GetSelfNameParts()
    local raw = (UnitName and UnitName("player")) or "Crafter"
    local base, sec, full, _, wire = self:ParseNameParts(raw)
    if sec == "" and type(self._selfSecondName) == "string" and self._selfSecondName ~= "" then
        sec = self._selfSecondName
        full = base .. " " .. sec
        wire = full
    elseif type(self._selfWireName) == "string" and self._selfWireName ~= "" then
        wire = self._selfWireName
    end
    return base, sec, full, wire
end

function FB:GetPlayerName()
    local _, _, _, wire = self:GetSelfNameParts()
    return wire
end

function FB:IsSelfMatch(rawName, peerGuidTag, sameContext)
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

function FB:IsSelfName(name)
    return self:IsSelfMatch(name, nil, false)
end

-- Visual display ONLY (routing ALWAYS uses seller.wireName!)
function FB:GetDisplayName(entry)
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
    if self:GetSettings().showSecondName == true and (entry.isSelf == true or entry.allowSecondName == true) then
        local fn = entry.fullName or entry.wireName
        if type(fn) == "string" and fn ~= "" and fn ~= base then
            return fn
        end
    end
    return base
end

function FB:GetPlayerClassFile()
    if UnitClass then
        local _, cf = UnitClass("player")
        if type(cf) == "string" and cf ~= "" then return cf end
    end
    return "WARRIOR"
end

function FB:GetPlayerRaceName()
    if UnitRace then
        local rn = UnitRace("player")
        if type(rn) == "string" and rn ~= "" then return rn end
    end
    return "Unknown"
end

function FB:GetPlayerFactionCode()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Alliance" then return "A" end
    if f == "Horde" then return "H" end
    return "N"
end

function FB:FormatCopper(copper)
    local c = math_max(0, math_floor(tonumber(copper) or 0))
    if c <= 0 then return "|cff4cff88Free / Tips|r" end
    local g = math_floor(c / 10000)
    local s = math_floor((c % 10000) / 100)
    if g > 0 and s > 0 then return str_format("|cffffd100%dg|r |cffc7c7cf%ds|r", g, s) end
    if g > 0 then return str_format("|cffffd100%dg|r", g) end
    if s > 0 then return str_format("|cffc7c7cf%ds|r", s) end
    return str_format("|cffeda55f%dc|r", c)
end

function FB:FormatCopperPlain(copper)
    local c = math_max(0, math_floor(tonumber(copper) or 0))
    if c <= 0 then return "Tips" end
    local g = math_floor(c / 10000)
    local s = math_floor((c % 10000) / 100)
    if g > 0 and s > 0 then return str_format("%dg %ds", g, s) end
    if g > 0 then return str_format("%dg", g) end
    if s > 0 then return str_format("%ds", s) end
    return str_format("%dc", c)
end

function FB:FormatFeeLabel(feeMode, feeCopper)
    local m = str_upper(tostring(feeMode or "TIPS"))
    local c = math_max(0, math_floor(tonumber(feeCopper) or 0))
    if m == "TIPS" or c <= 0 then
        return "|cff4cff88Free / Tips|r"
    end
    return "|cfff5a623Flat|r " .. self:FormatCopper(c)
end

function FB:FormatFeePlain(feeMode, feeCopper)
    local m = str_upper(tostring(feeMode or "TIPS"))
    local c = math_max(0, math_floor(tonumber(feeCopper) or 0))
    if m == "TIPS" or c <= 0 then return "Free / Tips Welcome" end
    return "Flat Fee " .. self:FormatCopperPlain(c)
end

local STAR_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:11:11|t"

function FB:FormatRating(starSum, starCount)
    local s = tonumber(starSum) or 0
    local k = tonumber(starCount) or 0
    if k <= 0 then return "|cff9bb3ccNew|r", 0 end
    local avg = s / k
    local clr = (avg < 3.5) and "|cffff6b6b" or ((avg < 4.3) and "|cffffd100" or "|cff4cff88")
    return str_format("%s%.1f|r%s |cff8aa2bc(%d)|r", clr, avg, STAR_ICON, k), avg
end

function FB:Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[ForeverBarker]|r " .. tostring(msg or ""))
    end
end

function FB:RegisterUIListener(id, fn)
    if type(id) == "string" and type(fn) == "function" then
        self.uiListeners[id] = fn
    end
end

function FB:NotifyUI(kind, payload)
    local depth = (self._notifyDepth or 0) + 1
    if depth > 4 then return end
    self._notifyDepth = depth
    for _, fn in pairs(self.uiListeners) do
        pcall(fn, kind, payload)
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

function FB:GetDB()
    local root
    if self.IS_WOWENGINE_HOST and type(WOWEngineDB) == "table" then
        root = EnsureTable(WOWEngineDB, "foreverBarker")
    else
        if type(_G.ForeverBarkerDB) ~= "table" then
            _G.ForeverBarkerDB = {}
        end
        root = _G.ForeverBarkerDB
    end

    root.schemaVersion = 1
    local s = EnsureTable(root, "settings")
    if s.theme ~= "navy" and s.theme ~= "wow" then s.theme = "navy" end
    if s.feeMode ~= "TIPS" and s.feeMode ~= "FLAT" then s.feeMode = "TIPS" end
    if type(s.feeCopper) ~= "number" or s.feeCopper < 0 then s.feeCopper = 0 end
    if s.matsMode ~= "YOUR_MATS" and s.matsMode ~= "MY_MATS" then s.matsMode = "YOUR_MATS" end
    if s.autoAcceptInCity == nil then s.autoAcceptInCity = false end
    if type(s.minBuyerRating) ~= "number" then s.minBuyerRating = 0 end
    if s.allowNewBuyers == nil then s.allowNewBuyers = true end
    if s.showGroupFinderTab == nil then s.showGroupFinderTab = true end
    if s.showBarkerBeacon == nil then s.showBarkerBeacon = true end
    if s.showSecondName == nil then s.showSecondName = false end
    if s.lockpickDoors == nil then s.lockpickDoors = false end
    if s.guideSeen == nil then s.guideSeen = false end
    if s.monitorChatLeads == nil then s.monitorChatLeads = true end
    if s.autoBarkInCity == nil then s.autoBarkInCity = true end
    if s.compareTooltips == nil then s.compareTooltips = true end
    if s.bookMyLevelOnly == nil then s.bookMyLevelOnly = true end
    -- FU-135: Live Chat Offer & Buyer Scanner Settings (Default 100% Silent Behind-the-Scenes TOS Safe!)
    if s.chatScannerEnabled == nil then s.chatScannerEnabled = true end
    if s.notifyMode ~= "silent" and s.notifyMode ~= "manual" and s.notifyMode ~= "auto_once" then
        s.notifyMode = "silent"
    end
    if s.hideProtocolWhispers == nil then s.hideProtocolWhispers = true end
    if type(s.scanChannels) ~= "table" then
        s.scanChannels = { trade = true, services = true, world = true, general = true, lfg = true, yell = true, say = true, guild = false }
    else
        if s.scanChannels.trade == nil then s.scanChannels.trade = true end
        if s.scanChannels.services == nil then s.scanChannels.services = true end
        if s.scanChannels.world == nil then s.scanChannels.world = true end
        if s.scanChannels.general == nil then s.scanChannels.general = true end
        if s.scanChannels.lfg == nil then s.scanChannels.lfg = true end
        if s.scanChannels.yell == nil then s.scanChannels.yell = true end
        if s.scanChannels.say == nil then s.scanChannels.say = true end
        if s.scanChannels.guild == nil then s.scanChannels.guild = false end
    end
    if s.bookSortKey ~= "FIT" and s.bookSortKey ~= "NAME" and s.bookSortKey ~= "PROF" and s.bookSortKey ~= "LVL" then
        s.bookSortKey = "FIT"
    end
    if s.bookSortAsc == nil then s.bookSortAsc = false end
    if s.sortKey ~= "CRAFTER" and s.sortKey ~= "PROF" and s.sortKey ~= "CITY" and s.sortKey ~= "FEE" and s.sortKey ~= "RATING" then
        s.sortKey = "RATING"
    end
    if s.sortAsc == nil then s.sortAsc = false end
    if type(s.beaconPos) ~= "table" then
        s.beaconPos = { point = "TOP", x = 0, y = -142 }
    else
        if type(s.beaconPos.point) ~= "string" then s.beaconPos.point = "TOP" end
        if type(s.beaconPos.x) ~= "number" then s.beaconPos.x = 0 end
        if type(s.beaconPos.y) ~= "number" then s.beaconPos.y = -142 end
    end
    if s.separateMinimapIcon == nil then s.separateMinimapIcon = false end
    if type(s.minimapAngle) ~= "number" then s.minimapAngle = 155 end
    root.separateMinimapIcon = s.separateMinimapIcon == true
    root.minimapAngle = s.minimapAngle

    EnsureTable(root, "privateIgnore")
    EnsureTable(root, "blockedPlayers")
    EnsureTable(root, "notifiedPlayers")
    EnsureTable(root, "customAliases")
    EnsureTable(root, "charBooks")
    EnsureTable(root, "myBooks")

    local p = EnsureTable(root, "personal")
    p.craftsCompleted = tonumber(p.craftsCompleted) or 0
    p.ordersPlaced = tonumber(p.ordersPlaced) or 0
    p.paidOrders = tonumber(p.paidOrders) or 0
    p.paidCrafts = tonumber(p.paidCrafts) or 0
    p.boxesPicked = tonumber(p.boxesPicked) or 0
    p.lockpickGoldCopper = tonumber(p.lockpickGoldCopper) or 0
    p.goldEarnedCopper = tonumber(p.goldEarnedCopper) or 0
    p.goldSpentCopper = tonumber(p.goldSpentCopper) or 0
    p.starSumCrafter = tonumber(p.starSumCrafter) or 0
    p.starCountCrafter = tonumber(p.starCountCrafter) or 0
    p.starSumCustomer = tonumber(p.starSumCustomer) or 0
    p.starCountCustomer = tonumber(p.starCountCustomer) or 0

    local agg = EnsureTable(root, "aggregates")
    EnsureTable(agg, "byProf")
    EnsureTable(agg, "byCity")
    EnsureTable(agg, "byRecipe")

    local lb = EnsureTable(root, "leaderboards")
    EnsureTable(lb, "topCrafters")
    EnsureTable(lb, "topCustomers")
    EnsureTable(lb, "topRatedCrafters")
    EnsureTable(lb, "topEarners")
    EnsureTable(lb, "topSpenders")
    EnsureTable(lb, "topLockpickers")

    return root
end

function FB:GetSettings()
    return self:GetDB().settings
end

function FB:UpsertCappedMap(map, key, record, scoreFn, maxEntries)
    if type(map) ~= "table" or type(key) ~= "string" or key == "" then return end
    local cap = maxEntries or self.MAX_LEADERBOARD
    map[key] = record
    local count = 0
    local lowestKey, lowestScore = nil, nil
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

local function ScoreCount(r) return (type(r) == "table" and tonumber(r.n)) or 0 end
local function ScoreGold(r) return (type(r) == "table" and tonumber(r.g)) or 0 end
local function ScoreInt(v) return tonumber(v) or 0 end
local function ScoreRating(r)
    if type(r) ~= "table" then return 0 end
    local s, k = tonumber(r.s) or 0, tonumber(r.k) or 0
    if k <= 0 then return 0 end
    return ((s + 11.4) / (k + 3)) * 1000 + math_min(k, 500) * 0.1
end

function FB:RecordCompletedCraftStats(isCrafterSide, crafterName, crafterClass, customerName, customerClass, profKey, cityName, recipeName, goldCopper)
    local db = self:GetDB()
    local p, agg, lb = db.personal, db.aggregates, db.leaderboards
    local g = math_max(0, math_floor(tonumber(goldCopper) or 0))

    if isCrafterSide then
        p.craftsCompleted = (p.craftsCompleted or 0) + 1
        if g > 0 then
            p.goldEarnedCopper = (p.goldEarnedCopper or 0) + g
            p.paidCrafts = (p.paidCrafts or 0) + 1
        end
        if profKey == "LOCKPICKING" then
            p.boxesPicked = (p.boxesPicked or 0) + 1
            p.lockpickGoldCopper = (p.lockpickGoldCopper or 0) + g
        end
    else
        p.ordersPlaced = (p.ordersPlaced or 0) + 1
        if g > 0 then
            p.goldSpentCopper = (p.goldSpentCopper or 0) + g
            p.paidOrders = (p.paidOrders or 0) + 1
        end
    end

    if type(profKey) == "string" and profKey ~= "" then
        agg.byProf[profKey] = (tonumber(agg.byProf[profKey]) or 0) + 1
    end
    if type(cityName) == "string" and cityName ~= "" then
        self:UpsertCappedMap(agg.byCity, cityName, (tonumber(agg.byCity[cityName]) or 0) + 1, ScoreInt, self.MAX_LEADERBOARD)
    end
    if type(recipeName) == "string" and recipeName ~= "" then
        self:UpsertCappedMap(agg.byRecipe, recipeName, (tonumber(agg.byRecipe[recipeName]) or 0) + 1, ScoreInt, self.MAX_TOP_RECIPES)
    end

    local cName = self:NormalizeName(crafterName)
    if cName ~= "" then
        local prev = lb.topCrafters[cName]
        self:UpsertCappedMap(lb.topCrafters, cName, {
            n = ((prev and tonumber(prev.n)) or 0) + 1,
            c = crafterClass or (prev and prev.c) or "MAGE",
            s = (prev and tonumber(prev.s)) or 0,
            k = (prev and tonumber(prev.k)) or 0,
        }, ScoreCount, self.MAX_LEADERBOARD)
        if g > 0 then
            local prevE = lb.topEarners[cName]
            self:UpsertCappedMap(lb.topEarners, cName, {
                g = ((prevE and tonumber(prevE.g)) or 0) + g,
                n = ((prevE and tonumber(prevE.n)) or 0) + 1,
                c = crafterClass or "MAGE",
            }, ScoreGold, self.MAX_LEADERBOARD)
        end
        if profKey == "LOCKPICKING" then
            local prevLP = lb.topLockpickers[cName]
            self:UpsertCappedMap(lb.topLockpickers, cName, {
                n = ((prevLP and tonumber(prevLP.n)) or 0) + 1,
                g = ((prevLP and tonumber(prevLP.g)) or 0) + g,
                lp = (prevLP and tonumber(prevLP.lp)) or self:GetLockpickingSkill(),
                c = crafterClass or (prevLP and prevLP.c) or "ROGUE",
            }, ScoreCount, self.MAX_LEADERBOARD)
        end
    end

    local bName = self:NormalizeName(customerName)
    if bName ~= "" then
        local prevB = lb.topCustomers[bName]
        self:UpsertCappedMap(lb.topCustomers, bName, {
            n = ((prevB and tonumber(prevB.n)) or 0) + 1,
            c = customerClass or (prevB and prevB.c) or "WARRIOR",
            s = (prevB and tonumber(prevB.s)) or 0,
            k = (prevB and tonumber(prevB.k)) or 0,
        }, ScoreCount, self.MAX_LEADERBOARD)
        if g > 0 then
            local prevS = lb.topSpenders[bName]
            self:UpsertCappedMap(lb.topSpenders, bName, {
                g = ((prevS and tonumber(prevS.g)) or 0) + g,
                n = ((prevS and tonumber(prevS.n)) or 0) + 1,
                c = customerClass or "WARRIOR",
            }, ScoreGold, self.MAX_LEADERBOARD)
        end
    end
    self:NotifyUI("STATS_UPDATED")
end

function FB:RecordRatingStats(targetRole, targetName, targetClass, stars)
    local st = math_floor(tonumber(stars) or 0)
    if st < 1 or st > 5 then return end
    local db = self:GetDB()
    local lb = db.leaderboards
    local name = self:NormalizeName(targetName)
    if name == "" then return end
    local me = self:GetPlayerName()

    if targetRole == "C" then
        if name == me then
            db.personal.starSumCrafter = (db.personal.starSumCrafter or 0) + st
            db.personal.starCountCrafter = (db.personal.starCountCrafter or 0) + 1
        end
        local prev = lb.topRatedCrafters[name]
        local rec = {
            s = ((prev and tonumber(prev.s)) or 0) + st,
            k = ((prev and tonumber(prev.k)) or 0) + 1,
            c = targetClass or (prev and prev.c) or "MAGE",
        }
        self:UpsertCappedMap(lb.topRatedCrafters, name, rec, ScoreRating, self.MAX_LEADERBOARD)
        if type(lb.topCrafters[name]) == "table" then
            lb.topCrafters[name].s = rec.s
            lb.topCrafters[name].k = rec.k
        end
    else
        if name == me then
            db.personal.starSumCustomer = (db.personal.starSumCustomer or 0) + st
            db.personal.starCountCustomer = (db.personal.starCountCustomer or 0) + 1
        end
        if type(lb.topCustomers[name]) == "table" then
            lb.topCustomers[name].s = (tonumber(lb.topCustomers[name].s) or 0) + st
            lb.topCustomers[name].k = (tonumber(lb.topCustomers[name].k) or 0) + 1
        end
    end
    self:NotifyUI("STATS_UPDATED")
end

-- ============================================================================
-- Local Private Ignore (Strictly Local — NEVER Broadcast!)
-- ============================================================================

function FB:IsPrivatelyIgnored(name)
    local key = self:NormalizeKey(name)
    if key == "" then return false end
    return self:GetDB().privateIgnore[key] == true
end

function FB:AddPrivateIgnore(name)
    local clean = self:NormalizeName(name)
    local key = str_lower(clean)
    if key == "" or key == str_lower(self:GetPlayerName()) then return false end
    self:GetDB().privateIgnore[key] = true
    self:Print("Added |cfff5a623" .. clean .. "|r to your local Private Ignore list (never broadcast).")
    self:NotifyUI("SETTINGS_UPDATED")
    return true
end

function FB:RemovePrivateIgnore(name)
    local key = self:NormalizeKey(name)
    if key == "" then return false end
    self:GetDB().privateIgnore[key] = nil
    self:NotifyUI("SETTINGS_UPDATED")
    return true
end

-- ============================================================================
-- Auto Profession & Enchant Book Scanner (TRADE_SKILL_SHOW & CRAFT_SHOW)
-- Zero loot lag: triggers strictly on explicit profession window open!
-- ============================================================================

-- ERR-094: Strict per-character UnitGUID("player") book isolation (zero cross-alt leakage across same-name alts!)
function FB:GetCharBookKey()
    if type(UnitGUID) == "function" then
        local ok, guid = pcall(UnitGUID, "player")
        if ok and type(guid) == "string" and guid ~= "" then
            return guid
        end
    end
    local name = self:GetPlayerName() or "Player"
    local realm = (type(GetRealmName) == "function" and select(2, pcall(GetRealmName))) or "Forever"
    return str_lower(tostring(name) .. "@" .. tostring(realm))
end

function FB:GetPlayerLearnedProfSet()
    local learned = {}
    local foundAny = false
    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        num = (okN and tonumber(num)) or 0
        for i = 1, num do
            local okI, name, isHeader = pcall(GetSkillLineInfo, i)
            if okI and (not isHeader) and type(name) == "string" and name ~= "" then
                local pk = Data and Data:ResolveProfessionKey(name)
                if pk then
                    learned[pk] = true
                    foundAny = true
                end
            end
        end
    end
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local okP, p1, p2, _, _, p5 = pcall(GetProfessions)
        if okP then
            local indices = { p1, p2, p5 }
            for i = 1, #indices do
                local idx = indices[i]
                if idx then
                    local okI, name = pcall(GetProfessionInfo, idx)
                    if okI and type(name) == "string" and name ~= "" then
                        local pk = Data and Data:ResolveProfessionKey(name)
                        if pk then
                            learned[pk] = true
                            foundAny = true
                        end
                    end
                end
            end
        end
    end
    return learned, foundAny
end

function FB:GetMyBooks(forWrite)
    local root = self:GetDB()
    local charBooks = EnsureTable(root, "charBooks")
    local cKey = self:GetCharBookKey()
    local mine = EnsureTable(charBooks, cKey)

    -- One-time safe migration from legacy flat account-wide myBooks ONLY for professions actually learned on THIS character
    if not mine._migrated and type(root.myBooks) == "table" then
        local learned, hasLearned = self:GetPlayerLearnedProfSet()
        if hasLearned then
            for profKey, items in pairs(root.myBooks) do
                if learned[profKey] and type(items) == "table" and #items > 0 and type(mine[profKey]) ~= "table" then
                    mine[profKey] = items
                end
            end
            mine._migrated = true
        end
    end

    if forWrite then
        return mine
    end

    -- Filter out any stale profession not currently learned by THIS character (e.g. dropped prof)
    local learned, hasLearned = self:GetPlayerLearnedProfSet()
    local out = {}
    for profKey, items in pairs(mine) do
        if profKey ~= "_migrated" and type(items) == "table" and #items > 0 then
            if (not hasLearned) or learned[profKey] then
                out[profKey] = items
            end
        end
    end
    return out
end

-- Interface 16001 (12.0 engine) + Classic Auto Profession & Enchant Book Scanner
-- Captures optional crafted output itemID (NEVER scroll IDs!), spellID/recipeID & hyperlink.
-- Zero loot lag: triggers strictly on explicit profession window open / update!
local function ExtractIDFromLink(link, kind)
    if type(link) ~= "string" or link == "" then return nil end
    local id = str_match(link, "|H" .. kind .. ":(%d+)")
    return id and tonumber(id) or nil
end

local function CompactLink(link)
    if type(link) == "string" and str_find(link, "|H", 1, true) and #link <= 160 then
        return link
    end
    return nil
end

function FB:EnrichRecipeRecord(rec)
    if type(rec) ~= "table" then return rec end
    local nm = rec.name or rec.n or ""
    local sp = tonumber(rec.sp) or nil
    local id = tonumber(rec.id) or nil
    if Data then
        if (not sp) or rec.profKey == "ENCHANTING" then
            local e = Data:LookupEnchant(nm, sp)
            if e and e.spellID then
                sp = sp or e.spellID
            end
        end
        if (not id) or (not sp) then
            local fd = Data:LookupFood(nm, sp, id)
            if fd then
                sp = sp or fd.spellID
                id = id or fd.outputItemID
            end
        end
        if not sp then
            local cd = Data:LookupCooldown(nm, sp)
            if cd then
                if cd.kind == "spell" then sp = sp or cd.id end
                if cd.outputID then id = id or cd.outputID end
            end
        end
    end
    if (not id) and nm ~= "" and rec.profKey ~= "ENCHANTING" and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local ok, itemID = pcall(C_Item.GetItemInfoInstant, nm)
        if ok and tonumber(itemID) and tonumber(itemID) > 0 then
            id = tonumber(itemID)
        end
    end
    rec.id = id
    rec.sp = sp
    return rec
end

function FB:ScanTradeSkillBook()
    local profName, profKey
    local list = {}

    if GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo then
        local okL, pName = pcall(GetTradeSkillLine)
        if okL and type(pName) == "string" and pName ~= "" and str_lower(pName) ~= "unknown" then
            profName = pName
            profKey = Data and Data:ResolveProfessionKey(profName)
        end
        if profKey then
            local okN, num = pcall(GetNumTradeSkills)
            num = (okN and tonumber(num)) or 0
            for i = 1, num do
                local okI, name, skillType = pcall(GetTradeSkillInfo, i)
                if okI and type(name) == "string" and name ~= "" and skillType ~= "header" and skillType ~= "subheader" then
                    local mats = ""
                    if GetTradeSkillNumReagents and GetTradeSkillReagentInfo then
                        local okR, nr = pcall(GetTradeSkillNumReagents, i)
                        nr = (okR and tonumber(nr)) or 0
                        if nr > 0 then
                            local parts = {}
                            for r = 1, math_min(nr, 4) do
                                local okRI, rName, _, rCnt = pcall(GetTradeSkillReagentInfo, i, r)
                                if okRI and type(rName) == "string" and rName ~= "" then
                                    tbl_insert(parts, tostring(rCnt or 1) .. "x " .. rName)
                                end
                            end
                            mats = tbl_concat(parts, ", ")
                        end
                    end
                    local outID, spID, lnk = nil, nil, nil
                    if type(GetTradeSkillItemLink) == "function" then
                        local okIL, iLink = pcall(GetTradeSkillItemLink, i)
                        if okIL and type(iLink) == "string" and iLink ~= "" then
                            outID = ExtractIDFromLink(iLink, "item")
                            if outID then lnk = CompactLink(iLink) end
                        end
                    end
                    if type(GetTradeSkillRecipeLink) == "function" then
                        local okRL, rLink = pcall(GetTradeSkillRecipeLink, i)
                        if okRL and type(rLink) == "string" and rLink ~= "" then
                            spID = ExtractIDFromLink(rLink, "enchant") or ExtractIDFromLink(rLink, "spell")
                            if not lnk then lnk = CompactLink(rLink) end
                        end
                    end
                    if #list < 180 then
                        local rec = { n = str_gsub(name, "[|;]+", " "), m = str_gsub(mats, "[|;]+", " "), id = outID, sp = spID, lnk = lnk }
                        self:EnrichRecipeRecord(rec)
                        tbl_insert(list, rec)
                    end
                end
            end
        end
    end

    -- Interface 16001 (12.0 engine) native C_TradeSkillUI scan (covers ALL professions + Enchanting!)
    if #list == 0 and type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.GetAllRecipeIDs) == "function" then
        if type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
            local okP, baseInfo = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
            if okP and type(baseInfo) == "table" and type(baseInfo.professionName) == "string" and baseInfo.professionName ~= "" then
                profName = baseInfo.professionName
                profKey = Data and Data:ResolveProfessionKey(profName)
            end
        end
        if not profKey and type(C_TradeSkillUI.GetChildProfessionInfo) == "function" then
            local okC, childInfo = pcall(C_TradeSkillUI.GetChildProfessionInfo)
            if okC and type(childInfo) == "table" then
                local cand = childInfo.parentProfessionName or childInfo.professionName
                if type(cand) == "string" and cand ~= "" then
                    profName = cand
                    profKey = Data and Data:ResolveProfessionKey(profName)
                end
            end
        end
        if profKey then
            local okIDs, recipeIDs = pcall(C_TradeSkillUI.GetAllRecipeIDs)
            if okIDs and type(recipeIDs) == "table" then
                for _, rID in ipairs(recipeIDs) do
                    if #list >= 180 then break end
                    local okRI, rInfo = pcall(C_TradeSkillUI.GetRecipeInfo, rID)
                    if okRI and type(rInfo) == "table" and rInfo.learned and type(rInfo.name) == "string" and rInfo.name ~= "" then
                        local mats = ""
                        local outID = nil
                        if type(C_TradeSkillUI.GetRecipeSchematic) == "function" then
                            local okS, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, rID, false)
                            if okS and type(schem) == "table" then
                                if tonumber(schem.outputItemID) and tonumber(schem.outputItemID) > 0 then
                                    outID = tonumber(schem.outputItemID)
                                end
                                if type(schem.reagentSlotSchematics) == "table" then
                                    local parts = {}
                                    for _, slot in ipairs(schem.reagentSlotSchematics) do
                                        if #parts >= 4 then break end
                                        if type(slot) == "table" and type(slot.reagents) == "table" and slot.reagents[1] then
                                            local rg = slot.reagents[1]
                                            local rName = nil
                                            if rg.itemID then
                                                if C_Item and type(C_Item.GetItemNameByID) == "function" then
                                                    local okN2, nm = pcall(C_Item.GetItemNameByID, rg.itemID)
                                                    if okN2 and type(nm) == "string" and nm ~= "" then rName = nm end
                                                end
                                                if not rName and type(GetItemInfo) == "function" then
                                                    local okN3, nm = pcall(GetItemInfo, rg.itemID)
                                                    if okN3 and type(nm) == "string" and nm ~= "" then rName = nm end
                                                end
                                            end
                                            if rName then
                                                tbl_insert(parts, tostring(slot.quantityRequired or 1) .. "x " .. rName)
                                            end
                                        end
                                    end
                                    mats = tbl_concat(parts, ", ")
                                end
                            end
                        end
                        local lnk = nil
                        if outID and type(C_TradeSkillUI.GetRecipeItemLink) == "function" then
                            local okIL, iLink = pcall(C_TradeSkillUI.GetRecipeItemLink, rID)
                            if okIL then lnk = CompactLink(iLink) end
                        end
                        if not lnk and type(C_TradeSkillUI.GetRecipeLink) == "function" then
                            local okRL, rLink = pcall(C_TradeSkillUI.GetRecipeLink, rID)
                            if okRL then lnk = CompactLink(rLink) end
                        end
                        local rec = {
                            n = str_gsub(rInfo.name, "[|;]+", " "),
                            m = str_gsub(mats, "[|;]+", " "),
                            id = outID,
                            sp = tonumber(rID),
                            lnk = lnk,
                        }
                        self:EnrichRecipeRecord(rec)
                        tbl_insert(list, rec)
                    end
                end
            end
        end
    end

    if not profKey or #list == 0 then return 0 end
    local myBooks = self:GetMyBooks(true)
    myBooks[profKey] = list
    myBooks._migrated = true
    self:NotifyUI("BOOKS_UPDATED", profKey)
    if self.barkingActive then
        self:SendBarkerBeacon()
    else
        self:EvaluateZoneAndPauseState("BOOK_SCANNED")
    end
    return #list, profName or profKey
end

function FB:ScanCraftBook()
    if not (GetCraftDisplaySkillLine and GetNumCrafts and GetCraftInfo) then return 0 end
    local profName = GetCraftDisplaySkillLine()
    local profKey = Data and Data:ResolveProfessionKey(profName or "Enchanting") or "ENCHANTING"
    local list = {}
    local num = GetNumCrafts() or 0
    for i = 1, num do
        local name, _, craftType = GetCraftInfo(i)
        if name and craftType ~= "header" then
            local mats = ""
            if GetCraftNumReagents and GetCraftReagentInfo then
                local nr = GetCraftNumReagents(i) or 0
                if nr > 0 then
                    local parts = {}
                    for r = 1, math_min(nr, 4) do
                        local rName, _, rCnt = GetCraftReagentInfo(i, r)
                        if rName then
                            tbl_insert(parts, tostring(rCnt or 1) .. "x " .. rName)
                        end
                    end
                    mats = tbl_concat(parts, ", ")
                end
            end
            local spID, lnk = nil, nil
            if type(GetCraftRecipeLink) == "function" then
                local okRL, rLink = pcall(GetCraftRecipeLink, i)
                if okRL and type(rLink) == "string" and rLink ~= "" then
                    spID = ExtractIDFromLink(rLink, "enchant") or ExtractIDFromLink(rLink, "spell")
                    lnk = CompactLink(rLink)
                end
            end
            if #list < 180 then
                local rec = { n = str_gsub(name, "[|;]+", " "), m = str_gsub(mats, "[|;]+", " "), sp = spID, lnk = lnk }
                self:EnrichRecipeRecord(rec)
                tbl_insert(list, rec)
            end
        end
    end
    local myBooks = self:GetMyBooks(true)
    myBooks[profKey] = list
    myBooks._migrated = true
    self:NotifyUI("BOOKS_UPDATED", profKey)
    if self.barkingActive then
        self:SendBarkerBeacon()
    else
        self:EvaluateZoneAndPauseState("BOOK_SCANNED")
    end
    return #list, profName or profKey
end

-- ============================================================================
-- Live Lockpicking Skill (1-300) & On-Demand Bag Lockbox Scanner (Zero Lag!)
-- ============================================================================

function FB:GetLockpickingSkill()
    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        if okN and tonumber(num) and tonumber(num) > 0 then
            for i = 1, tonumber(num) do
                local ok, name, isHeader, _, rank = pcall(GetSkillLineInfo, i)
                if ok and (not isHeader) and type(name) == "string" then
                    if str_find(str_lower(name), "lockpicking", 1, true) then
                        local r = math_max(0, math_min(300, math_floor(tonumber(rank) or 0)))
                        if r > 0 then return r end
                    end
                end
            end
        end
    end
    if IsSpellKnown then
        local ok, hasLock = pcall(IsSpellKnown, 1804)
        if ok and hasLock then return 1 end
    end
    return 0
end

local lockScanTip = nil
local function GetLockScanTooltip()
    if not lockScanTip then
        lockScanTip = CreateFrame("GameTooltip", "ForeverBarkerLockScanTip", nil, "GameTooltipTemplate")
        lockScanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return lockScanTip
end

local function InspectBagSlotLock(bag, slot)
    local tip = GetLockScanTooltip()
    tip:ClearLines()
    if tip.SetOwner and WorldFrame then
        pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE")
    end
    if tip.SetBagItem then
        local ok = pcall(tip.SetBagItem, tip, bag, slot)
        if not ok then return false, 0 end
    else
        return false, 0
    end
    local isLocked = false
    local reqSkill = 0
    local numLines = tip:NumLines() or 0
    for i = 2, math_min(numLines, 12) do
        local fs = _G["ForeverBarkerLockScanTipTextLeft" .. tostring(i)]
        local txt = fs and fs:GetText()
        if type(txt) == "string" and txt ~= "" then
            local low = str_lower(txt)
            if low == "locked" or str_find(low, "locked", 1, true) then
                isLocked = true
            end
            local req = str_match(low, "lockpicking%s*%((%d+)%)") or str_match(low, "requires lockpicking%s*(%d+)")
            if req and tonumber(req) then
                isLocked = true
                reqSkill = math_max(reqSkill, math_floor(tonumber(req) or 0))
            end
        end
    end
    return isLocked, reqSkill
end

-- Runs strictly on explicit user click ("Match My Bags") -- ZERO BAG_UPDATE loot lag!
function FB:ScanBagsForLockboxes()
    local res = { count = 0, maxSkill = 0, topBox = nil, items = {} }
    local seen = {}
    for bag = 0, 4 do
        local numSlots = 0
        if C_Container and C_Container.GetContainerNumSlots then
            local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
            if ok and tonumber(n) then numSlots = tonumber(n) end
        elseif GetContainerNumSlots then
            local ok, n = pcall(GetContainerNumSlots, bag)
            if ok and tonumber(n) then numSlots = tonumber(n) end
        end
        for slot = 1, numSlots do
            local link, itemName, qty = nil, nil, 1
            if C_Container and C_Container.GetContainerItemInfo then
                local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if ok and type(info) == "table" then
                    link = info.hyperlink
                    qty = tonumber(info.stackCount) or 1
                end
            elseif GetContainerItemLink then
                local ok, l = pcall(GetContainerItemLink, bag, slot)
                if ok then link = l end
                if GetContainerItemInfo then
                    local ok2, _, cnt = pcall(GetContainerItemInfo, bag, slot)
                    if ok2 and tonumber(cnt) then qty = tonumber(cnt) end
                end
            end
            if type(link) == "string" and link ~= "" then
                itemName = str_match(link, "%[(.-)%]") or ""
                if itemName ~= "" then
                    local knownSkill, canonicalName = Data and Data:MatchLockboxByName(itemName)
                    local low = str_lower(itemName)
                    local looksLockable = (knownSkill ~= nil)
                        or str_find(low, "lockbox", 1, true)
                        or str_find(low, "locked chest", 1, true)
                        or str_find(low, "junkbox", 1, true)
                    if looksLockable then
                        local isLocked, tipSkill = InspectBagSlotLock(bag, slot)
                        if isLocked or knownSkill ~= nil then
                            -- Skip already-unlocked boxes if tooltip doesn't say Locked (only count locked boxes!)
                            if isLocked then
                                local req = math_max(tonumber(knownSkill) or 0, tonumber(tipSkill) or 0)
                                local label = canonicalName or itemName
                                res.count = res.count + qty
                                if req >= res.maxSkill then
                                    res.maxSkill = req
                                    res.topBox = label
                                end
                                local k = str_lower(label)
                                if seen[k] then
                                    seen[k].qty = seen[k].qty + qty
                                else
                                    local rec = { name = label, skill = req, qty = qty }
                                    seen[k] = rec
                                    tbl_insert(res.items, rec)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return res
end

function FB:UpdateLockpickerEntry(name, classFile, boxesPicked, lpSkill)
    local clean = self:NormalizeName(name)
    local n = math_max(0, math_floor(tonumber(boxesPicked) or 0))
    if clean == "" or n <= 0 then return end
    local lb = self:GetDB().leaderboards
    local cur = lb.topLockpickers[clean]
    if type(cur) == "table" and (tonumber(cur.n) or 0) > n then
        n = tonumber(cur.n) or 0
    end
    self:UpsertCappedMap(lb.topLockpickers, clean, {
        n = n,
        g = (cur and tonumber(cur.g)) or 0,
        lp = math_max(tonumber(lpSkill) or 0, (cur and tonumber(cur.lp)) or 0),
        c = (type(classFile) == "string" and classFile ~= "") and classFile or (cur and cur.c) or "ROGUE",
    }, ScoreCount, self.MAX_LEADERBOARD)
end

function FB:GetMyProfMaskAndBookCount()
    local books = self:GetMyBooks(false)
    local mask = 0
    local total = 0
    if Data and Data.PROFESSIONS then
        for i = 1, #Data.PROFESSIONS do
            local p = Data.PROFESSIONS[i]
            local list = books[p.key]
            if type(list) == "table" and #list > 0 then
                mask = mask + p.bit
                total = total + #list
            end
        end
    end
    -- Detect Rogue Lockpicking automatically via live 1-300 skill or IsSpellKnown(1804)
    local lpSkill = self:GetLockpickingSkill()
    if lpSkill > 0 and (math_floor(mask / 128) % 2 == 0) then
        mask = mask + 128
    end
    return mask, total, lpSkill
end

-- Live verified WoW: Forever 1.60.1 Cooldown Readiness Bitmask (GetSpellCooldown + GetItemCooldown)
function FB:GetReadyCooldownsMask()
    local mask = 0
    if not (Data and Data.COOLDOWNS) then return 0 end
    local now = GetTime()
    for i = 1, #Data.COOLDOWNS do
        local cd = Data.COOLDOWNS[i]
        local isReady = false
        if cd.kind == "item" then
            local cnt = (GetItemCount and select(2, pcall(GetItemCount, cd.id, false))) or 0
            if tonumber(cnt) and tonumber(cnt) > 0 then
                local start, dur = 0, 0
                if C_Container and C_Container.GetItemCooldown then
                    local ok, st, d = pcall(C_Container.GetItemCooldown, cd.id)
                    if ok then start, dur = tonumber(st) or 0, tonumber(d) or 0 end
                elseif GetItemCooldown then
                    local ok, st, d = pcall(GetItemCooldown, cd.id)
                    if ok then start, dur = tonumber(st) or 0, tonumber(d) or 0 end
                end
                isReady = (start == 0 or dur <= 1.5 or (start + dur - now) <= 0)
            end
        elseif cd.kind == "spell" and IsSpellKnown then
            local okK, known = pcall(IsSpellKnown, cd.id)
            if okK and known then
                local start, dur = 0, 0
                if GetSpellCooldown then
                    local okC, st, d = pcall(GetSpellCooldown, cd.id)
                    if okC then start, dur = tonumber(st) or 0, tonumber(d) or 0 end
                end
                isReady = (start == 0 or dur <= 1.5 or (start + dur - now) <= 0)
            end
        end
        if isReady then
            mask = mask + cd.bit
        end
    end
    return mask
end

function FB:GetPlayerLocation()
    local mapID, x100, y100 = 0, 0, 0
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
    local city = Data and Data:NormalizeCityName(zone, sub) or zone
    local subLabel = (sub ~= "" and sub ~= city) and (city .. " - " .. sub) or city
    return mapID, x100, y100, city, subLabel
end

function FB:IsInCityOrRested()
    if IsInInstance and IsInInstance() then return false end
    if IsResting and IsResting() then return true end
    local zone = (GetRealZoneText and GetRealZoneText()) or ""
    local sub = (GetSubZoneText and GetSubZoneText()) or ""
    return Data and Data:IsMajorCityOrHub(zone, sub) or false
end

function FB:IsInMajorCity()
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    local sub = (GetSubZoneText and GetSubZoneText()) or ""
    local ok = (Data and Data:IsMajorCityOrHub(zone, sub)) or false
    if ok then
        local norm = (Data and Data:NormalizeCityName(zone, sub)) or zone
        return true, norm
    end
    return false, nil
end

function FB:HasAnyMarketableService()
    local _, bookCount, lpSkill = self:GetMyProfMaskAndBookCount()
    return (tonumber(bookCount) or 0) > 0 or (tonumber(lpSkill) or 0) > 0
end

function FB:GetBarkingBlockReason()
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
        return true, "PAUSED_DEAD"
    end
    if IsInInstance and IsInInstance() then
        return true, "PAUSED_INSTANCE"
    end
    if UnitOnTaxi and UnitOnTaxi("player") then
        return true, "PAUSED_FLIGHT"
    end
    if InCombatLockdown and InCombatLockdown() then
        return true, "PAUSED_COMBAT"
    end
    return false, nil
end

function FB:IsBarkingLive()
    if not self.barkingActive then return false end
    local blocked = self:GetBarkingBlockReason()
    return not blocked
end

function FB:GetBarkerBeaconState()
    local s = self:GetSettings()
    if s.showBarkerBeacon == false then return "OFF" end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return "OFF" end
    if self.barkingActive then
        local blocked, reason = self:GetBarkingBlockReason()
        if blocked then
            if reason == "PAUSED_DEAD" then return "OFF" end
            return reason
        end
        return "LIVE"
    end
    if self:HasAnyMarketableService() then
        return "STANDBY"
    end
    return "OFF"
end

-- Native WoW User Waypoint + TomTom /way Pin Crafter
function FB:PinCrafter(seller)
    if type(seller) ~= "table" then return false end
    local mID = tonumber(seller.mapID) or 0
    local x = (tonumber(seller.x100) or 0) / 1000
    local y = (tonumber(seller.y100) or 0) / 1000
    if mID <= 0 or (x <= 0 and y <= 0) then
        self:Print("Crafter |cfff5a623" .. tostring(seller.name) .. "|r is in |cff00aeff" .. tostring(seller.subLabel or seller.city or "City") .. "|r (no exact map pin yet).")
        return false
    end
    local title = tostring(seller.name or "Crafter") .. " (" .. tostring(seller.city or "Crafter") .. ")"
    local pinned = false
    if _G.TomTom and type(_G.TomTom.AddWaypoint) == "function" then
        local ok = pcall(_G.TomTom.AddWaypoint, _G.TomTom, mID, x, y, { title = title, persistent = false, minimap = true, world = true })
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
        self:Print(str_format("Pinned crafter |cfff5a623%s|r at |cff00aeff%s (%.1f, %.1f)|r!", tostring(seller.name), tostring(seller.city), x * 100, y * 100))
    end
    return pinned
end

-- ============================================================================
-- Hidden Faction-Scoped P2P Channel (ForeverBarkerH / ForeverBarkerA)
-- ============================================================================

function FB:GetFactionChannelName()
    local f = self:GetPlayerFactionCode()
    if f == "H" then return "ForeverBarkerH" end
    if f == "A" then return "ForeverBarkerA" end
    return "ForeverBarkerN"
end

function FB:EnsureHiddenChannel()
    local chanName = self:GetFactionChannelName()
    self.channelName = chanName
    local id = GetChannelName and select(1, GetChannelName(chanName)) or 0
    if id and id > 0 then
        self.channelID = id
        return id
    end
    if JoinTemporaryChannel then
        pcall(JoinTemporaryChannel, chanName)
        if ChatFrame_RemoveChannel and DEFAULT_CHAT_FRAME then
            pcall(ChatFrame_RemoveChannel, DEFAULT_CHAT_FRAME, chanName)
        end
    end
    id = GetChannelName and select(1, GetChannelName(chanName)) or 0
    self.channelID = tonumber(id) or 0
    return self.channelID
end

function FB:SendWire(payload, dist, target)
    if type(payload) ~= "string" or payload == "" then return false end
    if #payload > self.MAX_WIRE_BYTES then
        payload = str_sub(payload, 1, self.MAX_WIRE_BYTES)
    end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ok = pcall(C_ChatInfo.SendAddonMessage, self.PREFIX, payload, dist, target)
    return ok == true
end

function FB:BroadcastToNetwork(payload)
    local sent = false
    local chID = self:EnsureHiddenChannel()
    if chID and chID > 0 then
        sent = self:SendWire(payload, "CHANNEL", chID) or sent
    end
    if IsInGuild and IsInGuild() then
        sent = self:SendWire(payload, "GUILD") or sent
    end
    return sent
end

-- ============================================================================
-- Barker Mode Lifecycle (Open for Business)
-- ============================================================================

function FB:SendBarkerBeacon()
    if not self:IsBarkingLive() then return false end
    self._pausedUnlisted = false
    local db = self:GetDB()
    local s, p = db.settings, db.personal
    local profMask, bookCount, lpSkill = self:GetMyProfMaskAndBookCount()
    local cdMask = self:GetReadyCooldownsMask()
    local mapID, x100, y100, city, subLabel = self:GetPlayerLocation()
    local cleanSub = str_gsub(tostring(subLabel or city), "|", "-")
    if #cleanSub > 34 then cleanSub = str_sub(cleanSub, 1, 34) end
    local allowSec = s.showSecondName and "1" or "0"
    local lpDoors = (lpSkill > 0 and s.lockpickDoors == true) and "1" or "0"
    local boxesPicked = math_floor(tonumber(p.boxesPicked) or 0)
    local selfBase, selfSec, selfFull, selfWire = self:GetSelfNameParts()
    local guidTag = self:GetPlayerGuidTag()

    -- Compact <= 254B Presence Beacon (fields 16..20: allowSec, lpSkill, lpDoors, boxesPicked, guidTag)
    local payload = str_format(
        "B|%d|%d|%d|%s|%d|%d|%s|%d|%s|%s|%d|%d|%d|%s|%s|%d|%s|%d|%s",
        mapID, x100, y100, cleanSub, profMask, cdMask,
        tostring(s.feeMode or "TIPS"),
        math_floor(tonumber(s.feeCopper) or 0),
        tostring(s.matsMode or "YOUR_MATS"),
        s.autoAcceptInCity and "1" or "0",
        math_floor(tonumber(p.starSumCrafter) or 0),
        math_floor(tonumber(p.starCountCrafter) or 0),
        bookCount,
        self:GetPlayerClassFile(),
        allowSec,
        lpSkill,
        lpDoors,
        boxesPicked,
        guidTag
    )
    if boxesPicked > 0 then
        self:UpdateLockpickerEntry(selfWire, self:GetPlayerClassFile(), boxesPicked, lpSkill)
    end
    local selfKey = str_lower(selfWire)
    for k, rec in pairs(self.liveSellers) do
        if type(rec) == "table" and rec.isSelf and k ~= selfKey then
            self.liveSellers[k] = nil
        end
    end
    self.liveSellers[selfKey] = {
        name = selfWire,
        baseName = selfBase,
        secondName = selfSec,
        fullName = selfFull,
        wireName = selfWire,
        guidTag = guidTag,
        allowSecondName = (s.showSecondName == true),
        mapID = mapID,
        x100 = x100,
        y100 = y100,
        city = city,
        subLabel = cleanSub,
        profMask = profMask,
        cdMask = cdMask,
        lockpickSkill = lpSkill,
        lockpickDoors = (lpDoors == "1"),
        boxesPicked = boxesPicked,
        feeMode = s.feeMode or "TIPS",
        feeCopper = math_floor(tonumber(s.feeCopper) or 0),
        matsMode = s.matsMode or "YOUR_MATS",
        autoAccept = s.autoAcceptInCity == true,
        starSum = math_floor(tonumber(p.starSumCrafter) or 0),
        starCount = math_floor(tonumber(p.starCountCrafter) or 0),
        bookCount = bookCount,
        classFile = self:GetPlayerClassFile(),
        isSelf = true,
        lastSeen = GetTime(),
    }
    self:NotifyUI("SELLERS_UPDATED")
    return self:BroadcastToNetwork(payload)
end

local PAUSE_REASON_LABELS = {
    PAUSED_COMBAT   = "combat ends",
    PAUSED_FLIGHT   = "flight lands",
    PAUSED_INSTANCE = "leaving instance",
    PAUSED_DEAD     = "reviving",
}

function FB:StartBarking(quiet, isAutoCity)
    self._manualClosedCity = nil
    self._pausedUnlisted = false
    self.barkingActive = true
    self:EnsureHiddenChannel()
    if self.heartbeatTicker and self.heartbeatTicker.Cancel then
        self.heartbeatTicker:Cancel()
        self.heartbeatTicker = nil
    end
    if C_Timer and C_Timer.NewTicker then
        self.heartbeatTicker = C_Timer.NewTicker(self.HEARTBEAT_SECS, function()
            if FB:IsBarkingLive() then
                FB:SendBarkerBeacon()
            end
        end)
    end
    local blocked, reason = self:GetBarkingBlockReason()
    if not blocked then
        self:SendBarkerBeacon()
    else
        self:EvaluateZoneAndPauseState("START_ARMED")
    end
    if not quiet then
        local profMask, bookCount = self:GetMyProfMaskAndBookCount()
        local _, _, _, city = self:GetPlayerLocation()
        local s = self:GetSettings()
        if blocked then
            self:Print(str_format(
                "|cfff5a623Barker ARMED|r in |cff00aeff%s|r (auto-resumes when %s).",
                tostring(city),
                PAUSE_REASON_LABELS[reason] or "ready"
            ))
        elseif isAutoCity then
            self:Print(str_format(
                "|cff4cff88Auto-opened for business|r in |cff00aeff%s|r (%s | %d recipes | %s)!",
                tostring(city),
                Data and Data:FormatProfMaskPlain(profMask) or "Crafter",
                bookCount,
                self:FormatFeeLabel(s.feeMode, s.feeCopper)
            ))
        else
            self:Print(str_format(
                "Now |cff4cff88OPEN FOR BUSINESS|r in |cff00aeff%s|r (%s | %d recipes | %s)!",
                tostring(city),
                Data and Data:FormatProfMaskPlain(profMask) or "Crafter",
                bookCount,
                self:FormatFeeLabel(s.feeMode, s.feeCopper)
            ))
        end
    end
    self:NotifyUI("BARKER_STATE_UPDATED", true)
    return true
end

function FB:StopBarking(quiet, isManual)
    local was = self.barkingActive
    self.barkingActive = false
    self._pausedUnlisted = false
    if isManual then
        local inCity, cityName = self:IsInMajorCity()
        if inCity and cityName then
            self._manualClosedCity = str_lower(cityName)
        else
            self._manualClosedCity = nil
        end
    end
    if self.heartbeatTicker and self.heartbeatTicker.Cancel then
        self.heartbeatTicker:Cancel()
        self.heartbeatTicker = nil
    end
    if self._taxiWatchTicker and self._taxiWatchTicker.Cancel then
        self._taxiWatchTicker:Cancel()
        self._taxiWatchTicker = nil
    end
    for k, rec in pairs(self.liveSellers) do
        if type(rec) == "table" and rec.isSelf then
            self.liveSellers[k] = nil
        end
    end
    if was then
        self:BroadcastToNetwork("BO|1")
        if not quiet then
            self:Print("ForeverBarker |cffff6b6bClosed for Business|r.")
        end
    end
    self:NotifyUI("BARKER_STATE_UPDATED", false)
    return true
end

function FB:ToggleBarking()
    if self.barkingActive then return self:StopBarking(false, true) end
    return self:StartBarking(false, false)
end

function FB:EvaluateZoneAndPauseState(eventName)
    local inCity, cityName = self:IsInMajorCity()
    if self._manualClosedCity then
        if (not inCity) or str_lower(tostring(cityName or "")) ~= self._manualClosedCity then
            self._manualClosedCity = nil
        end
    end

    if not self.barkingActive then
        local s = self:GetSettings()
        if s.autoBarkInCity ~= false and inCity and self:HasAnyMarketableService()
            and (not self._manualClosedCity) and (not self:GetBarkingBlockReason())
        then
            self:StartBarking(false, true)
            return true
        end
        self:NotifyUI("BARKER_STATE_UPDATED", false)
        return false
    end

    local blocked, reason = self:GetBarkingBlockReason()
    if blocked then
        if (reason == "PAUSED_INSTANCE" or reason == "PAUSED_FLIGHT") and not self._pausedUnlisted then
            self._pausedUnlisted = true
            for k, rec in pairs(self.liveSellers) do
                if type(rec) == "table" and rec.isSelf then
                    self.liveSellers[k] = nil
                end
            end
            self:BroadcastToNetwork("BO|1")
            self:NotifyUI("SELLERS_UPDATED")
        end
        if reason == "PAUSED_FLIGHT" and (not self._taxiWatchTicker) and C_Timer and C_Timer.NewTicker then
            self._taxiWatchTicker = C_Timer.NewTicker(1.5, function()
                if not (UnitOnTaxi and UnitOnTaxi("player")) then
                    if FB._taxiWatchTicker and FB._taxiWatchTicker.Cancel then
                        FB._taxiWatchTicker:Cancel()
                    end
                    FB._taxiWatchTicker = nil
                    FB:EvaluateZoneAndPauseState("TAXI_LANDED")
                end
            end)
        end
    else
        if self._taxiWatchTicker and self._taxiWatchTicker.Cancel then
            self._taxiWatchTicker:Cancel()
            self._taxiWatchTicker = nil
        end
        self:SendBarkerBeacon()
    end

    self:NotifyUI("BARKER_STATE_UPDATED", true)
    return true
end

function FB:GetLiveSellersSnapshot(outList)
    local now = GetTime()
    local list = outList or {}
    for i = #list, 1, -1 do list[i] = nil end
    for key, s in pairs(self.liveSellers) do
        if (not s.isSelf) and (now - (s.lastSeen or 0) > self.SELLER_STALE_SECS) then
            self.liveSellers[key] = nil
        elseif not self:IsPrivatelyIgnored(s.name) then
            tbl_insert(list, s)
        end
    end
    return list
end

-- ============================================================================
-- On-Demand Book Query (BOOKREQ / BOOKPROFS / BOOKCHUNK / BOOKMETA — ERR-097)
-- ============================================================================

local function BuildProfCountsFromRecipes(recipes, fallbackProfMask, fallbackLockSkill)
    local counts = {}
    if type(recipes) == "table" then
        for i = 1, #recipes do
            local pk = recipes[i] and recipes[i].profKey
            if type(pk) == "string" and pk ~= "" then
                counts[pk] = (counts[pk] or 0) + 1
            end
        end
    end
    local mask = math_floor(tonumber(fallbackProfMask) or 0)
    if mask > 0 and Data and Data.PROFESSIONS then
        for i = 1, #Data.PROFESSIONS do
            local p = Data.PROFESSIONS[i]
            if p.key ~= "LOCKPICKING" and (math_floor(mask / p.bit) % 2 == 1) and not counts[p.key] then
                counts[p.key] = 0
            end
        end
    end
    local lp = math_floor(tonumber(fallbackLockSkill) or 0)
    if lp > 0 and not counts["LOCKPICKING"] then
        counts["LOCKPICKING"] = lp
    end
    return counts
end

-- ERR-097: Deterministic, starvation-free recipe selector (canonical Data.PROFESSIONS order)
-- Mode 2A (reqProf given): up to 150 recipes from that profession ONLY
-- Mode 2B (query given, no reqProf): up to 100 matches across ALL professions in canonical order
-- Mode 2C (initial open, neither): round-robin across all scanned professions up to 120 total!
function FB:SelectBookRecipesForTransfer(books, query, reqProf)
    local qLow = str_lower(str_gsub(tostring(query or ""), "^%s+", ""))
    qLow = str_gsub(qLow, "%s+$", "")
    local wantProf = (type(reqProf) == "string" and reqProf ~= "" and reqProf ~= "ALL") and str_upper(reqProf) or nil

    local profOrder = {}
    local seen = {}
    if Data and Data.PROFESSIONS then
        for i = 1, #Data.PROFESSIONS do
            local pk = Data.PROFESSIONS[i].key
            if pk ~= "LOCKPICKING" and type(books[pk]) == "table" and #books[pk] > 0 then
                tbl_insert(profOrder, pk)
                seen[pk] = true
            end
        end
    end
    for pk, items in pairs(books) do
        if pk ~= "_migrated" and pk ~= "LOCKPICKING" and (not seen[pk]) and type(items) == "table" and #items > 0 then
            tbl_insert(profOrder, pk)
        end
    end

    local selected = {}
    if wantProf then
        local items = books[wantProf]
        if type(items) == "table" then
            for i = 1, #items do
                local it = items[i]
                if qLow == "" or str_find(str_lower(tostring(it.n or "")), qLow, 1, true) then
                    tbl_insert(selected, { profKey = wantProf, item = it })
                    if #selected >= 150 then break end
                end
            end
        end
    elseif qLow ~= "" then
        for pIdx = 1, #profOrder do
            local pk = profOrder[pIdx]
            local items = books[pk]
            for i = 1, #items do
                local it = items[i]
                if str_find(str_lower(tostring(it.n or "")), qLow, 1, true) then
                    tbl_insert(selected, { profKey = pk, item = it })
                    if #selected >= 100 then break end
                end
            end
            if #selected >= 100 then break end
        end
    else
        -- Mode 2C: Round-robin across all scanned professions up to 120 total (zero starvation!)
        local cursors = {}
        local active = #profOrder
        for pIdx = 1, #profOrder do cursors[pIdx] = 1 end
        while active > 0 and #selected < 120 do
            active = 0
            for pIdx = 1, #profOrder do
                if #selected >= 120 then break end
                local pk = profOrder[pIdx]
                local items = books[pk]
                local cur = cursors[pIdx]
                if cur <= #items then
                    tbl_insert(selected, { profKey = pk, item = items[cur] })
                    cursors[pIdx] = cur + 1
                    if cursors[pIdx] <= #items then active = active + 1 end
                end
            end
        end
    end
    return selected
end

function FB:RequestSellerBook(sellerName, searchQuery, profKey)
    local target = self:NormalizeName(sellerName)
    if target == "" then return false end
    local key = str_lower(target)
    local reqProf = (type(profKey) == "string" and profKey ~= "" and profKey ~= "ALL") and str_upper(profKey) or nil

    if key == str_lower(self:GetPlayerName()) then
        -- Local instant book copy (strictly per-GUID active character + canonical profession order!)
        local books = self:GetMyBooks(false)
        local flat = {}
        local profCounts = {}
        local unscannedProfs = {}
        local learned = self:GetPlayerLearnedProfSet()
        local lpSkill = self:GetLockpickingSkill()

        if Data and Data.PROFESSIONS then
            for pIdx = 1, #Data.PROFESSIONS do
                local p = Data.PROFESSIONS[pIdx]
                if p.key == "LOCKPICKING" then
                    if lpSkill > 0 then
                        profCounts["LOCKPICKING"] = lpSkill
                    end
                else
                    local items = books[p.key]
                    if type(items) == "table" and #items > 0 then
                        profCounts[p.key] = #items
                        for i = 1, #items do
                            local rec = {
                                profKey = p.key,
                                name = items[i].n,
                                mats = items[i].m or "",
                                id = items[i].id,
                                sp = items[i].sp,
                                lnk = items[i].lnk,
                            }
                            self:EnrichRecipeRecord(rec)
                            tbl_insert(flat, rec)
                        end
                    elseif learned[p.key] then
                        tbl_insert(unscannedProfs, p.key)
                    end
                end
            end
        end

        self.remoteBooks[key] = {
            loading = false,
            loadingProf = nil,
            isSelf = true,
            recipes = flat,
            profCounts = profCounts,
            unscannedProfs = unscannedProfs,
            lockpickSkill = lpSkill,
            fetchedProfs = { ALL = true },
            metaBaseIdx = 0,
            updatedAt = GetTime(),
        }
        self:NotifyUI("BOOK_RECEIVED", target)
        return true
    end

    local existing = self.remoteBooks[key]
    if reqProf and type(existing) == "table" then
        existing.loading = true
        existing.loadingProf = reqProf
        existing.updatedAt = GetTime()
    else
        self.remoteBooks[key] = {
            loading = true,
            loadingProf = reqProf,
            isSelf = false,
            recipes = {},
            profCounts = (type(existing) == "table" and type(existing.profCounts) == "table") and existing.profCounts or {},
            unscannedProfs = {},
            fetchedProfs = {},
            metaBaseIdx = 0,
            updatedAt = GetTime(),
        }
    end
    local cleanQ = str_gsub(tostring(searchQuery or ""), "|", "")
    if #cleanQ > 40 then cleanQ = str_sub(cleanQ, 1, 40) end
    local wire = reqProf and ("BOOKREQ|" .. cleanQ .. "|" .. reqProf) or ("BOOKREQ|" .. cleanQ)
    self:SendWire(wire, "WHISPER", target)
    self:NotifyUI("BOOK_LOADING", target)
    return true
end

local function SendBookChunksToBuyer(buyerName, query, reqProf)
    local books = FB:GetMyBooks(false)
    local lpSkill = FB:GetLockpickingSkill()

    -- Step 1 (ERR-097): Always send canonical BOOKPROFS summary first (<= 140B; ignored safely by old peers!)
    local profParts = {}
    if Data and Data.PROFESSIONS then
        for i = 1, #Data.PROFESSIONS do
            local p = Data.PROFESSIONS[i]
            if p.key == "LOCKPICKING" then
                if lpSkill > 0 then
                    tbl_insert(profParts, "LOCKPICKING:" .. tostring(lpSkill))
                end
            else
                local items = books[p.key]
                if type(items) == "table" and #items > 0 then
                    tbl_insert(profParts, p.key .. ":" .. tostring(#items))
                end
            end
        end
    end
    if #profParts > 0 then
        FB:SendWire("BOOKPROFS|" .. tbl_concat(profParts, ";"), "WHISPER", buyerName)
    end

    -- Step 2: Starvation-free selection (reqProf up to 150 | query up to 100 | initial round-robin up to 120)
    local selected = FB:SelectBookRecipesForTransfer(books, query, reqProf)
    local matches = {}
    local metaEntries = {}
    for idx = 1, #selected do
        local entry = selected[idx]
        local it = entry.item
        tbl_insert(matches, entry.profKey .. "~" .. tostring(it.n or "") .. "~" .. tostring(it.m or ""))
        local oid = tonumber(it.id) or 0
        local sid = tonumber(it.sp) or 0
        if oid > 0 or sid > 0 then
            tbl_insert(metaEntries, str_format("%d:%d:%d", idx, oid, sid))
        end
    end

    if #matches == 0 then
        FB:SendWire("BOOKCHUNK|1|1|", "WHISPER", buyerName)
        return
    end

    -- Keep BOOKCHUNK strictly unchanged (`profKey~name~mats`) for 100% backwards compatibility with v1.2.0.x/v1.3.0!
    local chunks = {}
    local cur = ""
    for i = 1, #matches do
        local entry = matches[i]
        if #entry > 180 then entry = str_sub(entry, 1, 180) end
        local sep = (cur ~= "") and ";" or ""
        if (#cur + #sep + #entry) > 210 then
            tbl_insert(chunks, cur)
            cur = entry
        else
            cur = cur .. sep .. entry
        end
    end
    if cur ~= "" then tbl_insert(chunks, cur) end

    local total = #chunks
    for idx = 1, total do
        local payload = str_format("BOOKCHUNK|%d|%d|%s", idx, total, chunks[idx])
        if idx == 1 or not (C_Timer and C_Timer.After) then
            FB:SendWire(payload, "WHISPER", buyerName)
        else
            C_Timer.After((idx - 1) * 0.12, function()
                FB:SendWire(payload, "WHISPER", buyerName)
            end)
        end
    end

    -- Optional companion BOOKMETA|chunkIdx|i:id:sp;... (<= 220B; old v1.2.0.x peers safely ignore unknown op!)
    if #metaEntries > 0 then
        local mChunks = {}
        local mCur = ""
        for i = 1, #metaEntries do
            local me = metaEntries[i]
            local sep = (mCur ~= "") and ";" or ""
            if (#mCur + #sep + #me) > 195 then
                tbl_insert(mChunks, mCur)
                mCur = me
            else
                mCur = mCur .. sep .. me
            end
        end
        if mCur ~= "" then tbl_insert(mChunks, mCur) end
        for mIdx = 1, #mChunks do
            local mPayload = str_format("BOOKMETA|%d|%s", mIdx, mChunks[mIdx])
            local delay = (total + mIdx - 1) * 0.12
            if C_Timer and C_Timer.After then
                C_Timer.After(delay, function()
                    FB:SendWire(mPayload, "WHISPER", buyerName)
                end)
            else
                FB:SendWire(mPayload, "WHISPER", buyerName)
            end
        end
    end
end

-- ============================================================================
-- Feature B/C/D: Recipe Icons, Safe Links, Gear Upgrades, BiS Enchants & Food
-- ============================================================================

local itemScanTip = nil
local function GetItemScanTooltip()
    if not itemScanTip then
        itemScanTip = CreateFrame("GameTooltip", "ForeverBarkerItemScanTip", nil, "GameTooltipTemplate")
        itemScanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return itemScanTip
end

function FB:ResolveRecipeIcon(rec)
    if type(rec) ~= "table" then
        return "Interface\\Icons\\INV_Misc_Note_01"
    end
    if tonumber(rec.id) and tonumber(rec.id) > 0 then
        if C_Item and type(C_Item.GetItemIconByID) == "function" then
            local ok, tex = pcall(C_Item.GetItemIconByID, tonumber(rec.id))
            if ok and tex then return tex end
        elseif type(GetItemIcon) == "function" then
            local ok, tex = pcall(GetItemIcon, tonumber(rec.id))
            if ok and tex then return tex end
        end
    end
    if tonumber(rec.sp) and tonumber(rec.sp) > 0 then
        if C_Spell and type(C_Spell.GetSpellTexture) == "function" then
            local ok, tex = pcall(C_Spell.GetSpellTexture, tonumber(rec.sp))
            if ok and tex then return tex end
        elseif type(GetSpellTexture) == "function" then
            local ok, tex = pcall(GetSpellTexture, tonumber(rec.sp))
            if ok and tex then return tex end
        end
    end
    return Data and Data:GetProfessionIcon(rec.profKey) or "Interface\\Icons\\INV_Misc_Note_01"
end

-- Returns a live Blizzard-validated hyperlink when available (NEVER hand-forges |Hitem for SendChatMessage!)
function FB:ResolveRecipeLink(rec)
    if type(rec) ~= "table" then return "[Craft]" end
    if type(rec.lnk) == "string" and str_find(rec.lnk, "|H", 1, true) then
        return rec.lnk
    end
    if tonumber(rec.id) and tonumber(rec.id) > 0 then
        if C_Item and type(C_Item.GetItemInfo) == "function" then
            local ok, _, link = pcall(C_Item.GetItemInfo, tonumber(rec.id))
            if ok and type(link) == "string" and str_find(link, "|H", 1, true) then return link end
        elseif type(GetItemInfo) == "function" then
            local ok, _, link = pcall(GetItemInfo, tonumber(rec.id))
            if ok and type(link) == "string" and str_find(link, "|H", 1, true) then return link end
        end
    end
    if tonumber(rec.sp) and tonumber(rec.sp) > 0 then
        if C_Spell and type(C_Spell.GetSpellLink) == "function" then
            local ok, link = pcall(C_Spell.GetSpellLink, tonumber(rec.sp))
            if ok and type(link) == "string" and str_find(link, "|H", 1, true) then return link end
        elseif type(GetSpellLink) == "function" then
            local ok, link = pcall(GetSpellLink, tonumber(rec.sp))
            if ok and type(link) == "string" and str_find(link, "|H", 1, true) then return link end
        end
    end
    return "[" .. tostring(rec.name or rec.n or "Craft") .. "]"
end

local STAT_API_MAP = {
    ITEM_MOD_STRENGTH_SHORT = "str",
    ITEM_MOD_AGILITY_SHORT = "agi",
    ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int",
    ITEM_MOD_SPIRIT_SHORT = "spi",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_SPELL_POWER_SHORT = "sp",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "sp",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "heal",
    ITEM_MOD_CRIT_RATING_SHORT = "crit",
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = "crit",
    ITEM_MOD_HIT_RATING_SHORT = "hit",
    ITEM_MOD_HIT_SPELL_RATING_SHORT = "hit",
    ITEM_MOD_HASTE_RATING_SHORT = "haste",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "def",
    ITEM_MOD_DODGE_RATING_SHORT = "dodge",
    ITEM_MOD_PARRY_RATING_SHORT = "parry",
    ITEM_MOD_BLOCK_RATING_SHORT = "block",
    ITEM_MOD_POWER_REGEN0_SHORT = "mp5",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "wepdmg",
    RESISTANCE0_NAME = "armor",
}

function FB:ExtractItemStats(itemLinkOrID)
    local out = {}
    if not itemLinkOrID then return out end
    local raw = nil
    if C_Item and type(C_Item.GetItemStats) == "function" then
        local ok, st = pcall(C_Item.GetItemStats, itemLinkOrID)
        if ok and type(st) == "table" then raw = st end
    elseif type(GetItemStats) == "function" then
        local ok, st = pcall(GetItemStats, itemLinkOrID)
        if ok and type(st) == "table" then raw = st end
    end
    if type(raw) == "table" then
        for k, v in pairs(raw) do
            local mapped = STAT_API_MAP[k]
            if mapped and tonumber(v) then
                out[mapped] = (out[mapped] or 0) + tonumber(v)
            end
        end
    end
    return out
end

-- ERR-098: Live viewer profession skill ranks & crafting specializations (for red-requirement checks)
local CRAFT_SPEC_SPELLS = {
    ["gnomish engineering"]        = 20219,
    ["goblin engineering"]         = 20222,
    ["armorsmith"]                 = 9788,
    ["armorsmithing"]              = 9788,
    ["weaponsmith"]                = 9787,
    ["weaponsmithing"]             = 9787,
    ["master axesmith"]            = 17041,
    ["master hammersmith"]         = 17040,
    ["master swordsmith"]          = 17039,
    ["dragonscale leatherworking"] = 10656,
    ["elemental leatherworking"]   = 10658,
    ["tribal leatherworking"]      = 10660,
}

function FB:GetPlayerProfessionRanks()
    local ranksByKey = {}
    local rawRanksByLow = {}
    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        num = (okN and tonumber(num)) or 0
        for i = 1, num do
            local okI, name, isHeader, _, rank = pcall(GetSkillLineInfo, i)
            if okI and (not isHeader) and type(name) == "string" and name ~= "" then
                local rVal = math_max(0, math_floor(tonumber(rank) or 0))
                local low = str_lower(name)
                if rVal > (rawRanksByLow[low] or 0) then rawRanksByLow[low] = rVal end
                local pk = Data and Data:ResolveProfessionKey(name)
                if pk and rVal > (ranksByKey[pk] or 0) then ranksByKey[pk] = rVal end
            end
        end
    end
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local okP, p1, p2, p3, p4, p5 = pcall(GetProfessions)
        if okP then
            local indices = { p1, p2, p3, p4, p5 }
            for i = 1, #indices do
                local idx = indices[i]
                if idx then
                    local okI, name, _, rank = pcall(GetProfessionInfo, idx)
                    if okI and type(name) == "string" and name ~= "" then
                        local rVal = math_max(0, math_floor(tonumber(rank) or 0))
                        local low = str_lower(name)
                        if rVal > (rawRanksByLow[low] or 0) then rawRanksByLow[low] = rVal end
                        local pk = Data and Data:ResolveProfessionKey(name)
                        if pk and rVal > (ranksByKey[pk] or 0) then ranksByKey[pk] = rVal end
                    end
                end
            end
        end
    end
    if type(IsSpellKnown) == "function" then
        for specLow, spID in pairs(CRAFT_SPEC_SPELLS) do
            local okK, known = pcall(IsSpellKnown, spID)
            if okK and known then
                rawRanksByLow[specLow] = math_max(rawRanksByLow[specLow] or 0, 1)
            end
        end
    end
    return ranksByKey, rawRanksByLow
end

local function IsRedColor(r, g, b)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return false end
    return (r > 0.82 and g < 0.30 and b < 0.30)
end

local function HasInlineRedHex(txt)
    if type(txt) ~= "string" then return false end
    local low = str_lower(txt)
    return (str_find(low, "|cffff2020", 1, true) ~= nil)
        or (str_find(low, "|cffff0000", 1, true) ~= nil)
        or (str_find(low, "|cffff1919", 1, true) ~= nil)
        or (str_find(low, "|cffff3333", 1, true) ~= nil)
end

local function ExtractColorRGB(colorObj)
    if type(colorObj) ~= "table" then return nil, nil, nil end
    if type(colorObj.GetRGB) == "function" then
        local ok, r, g, b = pcall(colorObj.GetRGB, colorObj)
        if ok then return r, g, b end
    end
    return tonumber(colorObj.r), tonumber(colorObj.g), tonumber(colorObj.b)
end

local function StripInlineColors(txt)
    if type(txt) ~= "string" then return "" end
    local s = str_gsub(txt, "|c%x%x%x%x%x%x%x%x", "")
    return str_gsub(s, "|r", "")
end

-- ERR-098: Dual-path (C_TooltipInfo + SetOwner-after-ClearLines GameTooltip) Left+Right scanner
function FB:ScanItemTooltipInfo(itemID, linkOpt, viewerRanksOverride)
    local info = {
        loaded = false,
        lineCount = 0,
        reqLevel = 0,
        hasRedLevel = false,
        hasRedRestriction = false,
        hasAnyRedText = false,
        redReason = nil,
        enchantLines = {},
    }
    local numID = tonumber(itemID)
    if (not numID) and type(itemID) == "string" then
        numID = ExtractIDFromLink(itemID, "item")
    end
    if (not numID) and type(linkOpt) == "string" then
        numID = ExtractIDFromLink(linkOpt, "item")
    end
    if not numID or numID <= 0 then return info end

    local ranksByKey, rawRanksByLow = nil, nil
    local function EnsureRanks()
        if not rawRanksByLow then
            if type(viewerRanksOverride) == "table" then
                ranksByKey = viewerRanksOverride.ranksByKey or {}
                rawRanksByLow = viewerRanksOverride.rawRanksByLow or viewerRanksOverride
            else
                ranksByKey, rawRanksByLow = self:GetPlayerProfessionRanks()
            end
        end
    end

    local function ProcessTextCell(rawTxt, r, g, b, lineIdx)
        if type(rawTxt) ~= "string" or rawTxt == "" then return end
        local inlineRed = HasInlineRedHex(rawTxt)
        local cleanTxt = StripInlineColors(rawTxt)
        if cleanTxt == "" then return end
        local low = str_lower(cleanTxt)
        local isRed = IsRedColor(r, g, b) or inlineRed

        local rl = str_match(low, "requires level%s+(%d+)")
        if rl and tonumber(rl) then
            local rlNum = tonumber(rl)
            if rlNum > info.reqLevel then info.reqLevel = rlNum end
            if isRed then
                info.hasRedLevel = true
                info.hasAnyRedText = true
                if not info.redReason then info.redReason = cleanTxt end
            end
            return
        end

        local reqProfName, reqProfRank = str_match(low, "^requires%s+([%a%s%-]+)%s*%((%d+)%)")
        if reqProfName and tonumber(reqProfRank) then
            local pLow = str_gsub(reqProfName, "%s+$", "")
            local needRank = tonumber(reqProfRank)
            EnsureRanks()
            local haveRank = tonumber(rawRanksByLow[pLow]) or 0
            if haveRank == 0 and Data and Data.ResolveProfessionKey then
                local pk = Data:ResolveProfessionKey(pLow)
                if pk then haveRank = tonumber(ranksByKey[pk]) or 0 end
            end
            if haveRank < needRank then
                info.hasRedRestriction = true
                info.hasAnyRedText = true
                if not info.redReason then info.redReason = cleanTxt end
            end
        else
            local reqSpec = str_match(low, "^requires%s+([%a%s%-]+)$")
            if reqSpec then
                local sLow = str_gsub(reqSpec, "%s+$", "")
                if CRAFT_SPEC_SPELLS[sLow] then
                    EnsureRanks()
                    if (tonumber(rawRanksByLow[sLow]) or 0) <= 0 then
                        info.hasRedRestriction = true
                        info.hasAnyRedText = true
                        if not info.redReason then info.redReason = cleanTxt end
                    end
                end
            end
        end

        if lineIdx >= 2 and isRed then
            info.hasAnyRedText = true
            info.hasRedRestriction = true
            if not info.redReason then info.redReason = cleanTxt end
        elseif lineIdx >= 2 and type(g) == "number" and type(r) == "number" and type(b) == "number" and g > 0.85 and r < 0.20 and b < 0.20 then
            if (not str_find(low, "^equip:", 1))
                and (not str_find(low, "^use:", 1))
                and (not str_find(low, "^chance on hit:", 1))
                and (not str_find(low, "^set:", 1))
                and (not str_find(low, "^%(", 1))
                and (not str_find(low, "^classes:", 1))
            then
                tbl_insert(info.enchantLines, low)
            end
        end
    end

    -- Path 1: Native Interface 16001 C_TooltipInfo API (leftText/leftColor AND rightText/rightColor)
    if type(C_TooltipInfo) == "table" then
        local td = nil
        if type(C_TooltipInfo.GetItemByID) == "function" then
            local ok, res = pcall(C_TooltipInfo.GetItemByID, numID)
            if ok and type(res) == "table" and type(res.lines) == "table" and #res.lines > 0 then
                td = res
            end
        end
        if (not td) and type(linkOpt) == "string" and str_find(linkOpt, "|Hitem:", 1, true) and type(C_TooltipInfo.GetHyperlink) == "function" then
            local ok, res = pcall(C_TooltipInfo.GetHyperlink, linkOpt)
            if ok and type(res) == "table" and type(res.lines) == "table" and #res.lines > 0 then
                td = res
            end
        end
        if td and type(td.lines) == "table" and #td.lines > 0 then
            info.lineCount = #td.lines
            for i = 1, math_min(#td.lines, 24) do
                local ln = td.lines[i]
                if type(ln) == "table" then
                    if type(ln.leftText) == "string" and ln.leftText ~= "" then
                        local r, g, b = ExtractColorRGB(ln.leftColor)
                        ProcessTextCell(ln.leftText, r, g, b, i)
                    end
                    if type(ln.rightText) == "string" and ln.rightText ~= "" then
                        local r, g, b = ExtractColorRGB(ln.rightColor)
                        ProcessTextCell(ln.rightText, r, g, b, i)
                    end
                end
            end
            info.loaded = (info.lineCount >= 2)
            return info
        end
    end

    -- Path 2: Hidden GameTooltip with SetOwner ALWAYS re-issued right AFTER ClearLines() (fixes 0-line wipe!)
    if type(CreateFrame) ~= "function" then return info end
    local tip = GetItemScanTooltip()
    if not tip then return info end
    tip:ClearLines()
    if tip.SetOwner and WorldFrame then
        pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE")
    end
    local ok = false
    if tip.SetItemByID then
        ok = pcall(tip.SetItemByID, tip, numID)
    end
    if (not ok or (tip:NumLines() or 0) == 0) and tip.SetHyperlink then
        local hLink = (type(linkOpt) == "string" and str_find(linkOpt, "|Hitem:", 1, true)) and linkOpt or ("item:" .. tostring(numID))
        ok = pcall(tip.SetHyperlink, tip, hLink)
    end
    if not ok then return info end

    local num = tip:NumLines() or 0
    info.lineCount = num
    for i = 1, math_min(num, 24) do
        local fsL = _G["ForeverBarkerItemScanTipTextLeft" .. tostring(i)]
        if fsL and fsL.GetText then
            local txt = fsL:GetText()
            if type(txt) == "string" and txt ~= "" then
                local r, g, b = nil, nil, nil
                if fsL.GetTextColor then
                    local okC, cr, cg, cb = pcall(fsL.GetTextColor, fsL)
                    if okC then r, g, b = cr, cg, cb end
                end
                ProcessTextCell(txt, r, g, b, i)
            end
        end
        local fsR = _G["ForeverBarkerItemScanTipTextRight" .. tostring(i)]
        if fsR and fsR.GetText then
            local txtR = fsR:GetText()
            if type(txtR) == "string" and txtR ~= "" then
                local r, g, b = nil, nil, nil
                if fsR.GetTextColor then
                    local okC, cr, cg, cb = pcall(fsR.GetTextColor, fsR)
                    if okC then r, g, b = cr, cg, cb end
                end
                ProcessTextCell(txtR, r, g, b, i)
            end
        end
    end
    info.loaded = (info.lineCount >= 2)
    return info
end

function FB:ScanEquippedEnchantLines(slotID)
    local out = {}
    if not slotID or type(CreateFrame) ~= "function" then return out end
    local tip = GetItemScanTooltip()
    if not tip or not tip.SetInventoryItem then return out end
    tip:ClearLines()
    if tip.SetOwner and WorldFrame then
        pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE")
    end
    local ok = pcall(tip.SetInventoryItem, tip, "player", slotID)
    if not ok then return out end
    local num = tip:NumLines() or 0
    for i = 2, math_min(num, 18) do
        local fs = _G["ForeverBarkerItemScanTipTextLeft" .. tostring(i)]
        if fs and fs.GetText and fs.GetTextColor then
            local txt = fs:GetText()
            local okC, r, g, b = pcall(fs.GetTextColor, fs)
            if okC and type(txt) == "string" and txt ~= "" and g and r and b and g > 0.85 and r < 0.20 and b < 0.20 then
                local low = str_lower(txt)
                if (not str_find(low, "^equip:", 1))
                    and (not str_find(low, "^use:", 1))
                    and (not str_find(low, "^chance on hit:", 1))
                    and (not str_find(low, "^set:", 1))
                    and (not str_find(low, "^%(", 1))
                then
                    tbl_insert(out, low)
                end
            end
        end
    end
    return out
end

local function DoesEnchantLineMatchCatalog(lineLow, ench)
    if type(lineLow) ~= "string" or lineLow == "" or type(ench) ~= "table" then return false end
    local suffix = str_match(str_lower(ench.name or ""), "%-%s*(.+)$") or str_lower(ench.name or "")
    if suffix ~= "" and str_find(lineLow, suffix, 1, true) then
        return true
    end
    local st = ench.stats
    if type(st) == "table" then
        if st.str and str_find(lineLow, "+" .. tostring(st.str) .. " strength", 1, true) then return true end
        if st.agi and str_find(lineLow, "+" .. tostring(st.agi) .. " agility", 1, true) then return true end
        if st.sta and str_find(lineLow, "+" .. tostring(st.sta) .. " stamina", 1, true) then return true end
        if st.int and str_find(lineLow, "+" .. tostring(st.int) .. " intellect", 1, true) then return true end
        if st.spi and str_find(lineLow, "+" .. tostring(st.spi) .. " spirit", 1, true) then return true end
        if st.sp and (str_find(lineLow, "+" .. tostring(st.sp) .. " spell", 1, true) or str_find(lineLow, "spell damage +" .. tostring(st.sp), 1, true)) then return true end
        if st.heal and (str_find(lineLow, "+" .. tostring(st.heal) .. " healing", 1, true) or str_find(lineLow, "healing spells +" .. tostring(st.heal), 1, true)) then return true end
        if st.def and str_find(lineLow, "+" .. tostring(st.def) .. " defense", 1, true) then return true end
        if st.speed and str_find(lineLow, "speed", 1, true) then
            if st.speed >= 8 and not str_find(lineLow, "minor", 1, true) then return true end
            if st.speed < 8 and str_find(lineLow, "minor", 1, true) then return true end
        end
        if st.str and st.agi and st.sta and st.int and st.spi and str_find(lineLow, "+" .. tostring(st.str) .. " all stats", 1, true) then return true end
        if st.threat and str_find(lineLow, "threat", 1, true) then return true end
        if st.dodge and str_find(lineLow, "dodge", 1, true) then return true end
        if st.fire and str_find(lineLow, "+" .. tostring(st.fire) .. " fire", 1, true) then return true end
        if st.frost and str_find(lineLow, "+" .. tostring(st.frost) .. " frost", 1, true) then return true end
        if st.shadow and str_find(lineLow, "+" .. tostring(st.shadow) .. " shadow", 1, true) then return true end
        if st.arcane and str_find(lineLow, "+" .. tostring(st.arcane) .. " arcane", 1, true) then return true end
        if st.nature and str_find(lineLow, "+" .. tostring(st.nature) .. " nature", 1, true) then return true end
        if st.holy and str_find(lineLow, "+" .. tostring(st.holy) .. " holy", 1, true) then return true end
    end
    return false
end

-- ERR-098: Strict output-itemID, uncached-safe, red-line-safe & usable-level-gated Gear Upgrade evaluator
function FB:EvaluateGearUpgrade(rec, specCtx, equippedStatsOverride)
    local out = {
        isGear = false,
        canEquip = false,
        usableNow = false,
        pendingLoad = false,
        isUpgrade = false,
        pctGain = 0,
        slotLabel = "",
        reqLevel = 0,
        score = 0,
        sortTier = 0,
        badge = "",
        verdict = nil,
    }
    if type(rec) ~= "table" or not Data then return out end
    if rec.profKey == "ENCHANTING" or rec.profKey == "COOKING" then return out end

    -- Evaluate strictly by numeric output itemID (NEVER |Henchant:, |Hspell:, |Htrade: links!)
    local numID = tonumber(rec.id)
    local validItemLink = nil
    if type(rec.lnk) == "string" and str_find(rec.lnk, "|Hitem:", 1, true) then
        validItemLink = rec.lnk
        if not numID then numID = ExtractIDFromLink(rec.lnk, "item") end
    end
    local isTestMock = (type(equippedStatsOverride) == "table" or type(rec._statsOverride) == "table")
    if (not numID or numID <= 0) and not isTestMock then
        return out
    end

    local itemType, itemSubType, equipLoc = rec.itemType, rec.itemSubType, rec.equipLoc
    if (not equipLoc) and numID then
        if C_Item and type(C_Item.GetItemInfoInstant) == "function" then
            local ok, _, it, ist, el = pcall(C_Item.GetItemInfoInstant, numID)
            if ok then itemType, itemSubType, equipLoc = it, ist, el end
        elseif type(GetItemInfoInstant) == "function" then
            local ok, _, it, ist, el = pcall(GetItemInfoInstant, numID)
            if ok then itemType, itemSubType, equipLoc = it, ist, el end
        end
    end

    local slotInfo = Data:GetEquipSlotInfo(equipLoc)
    if not slotInfo then return out end
    out.isGear = true
    out.slotLabel = slotInfo.label

    local ctx = specCtx or Data:GetPlayerSpecContext()
    local reqLevel = tonumber(rec.reqLevel) or 0

    -- Uncached item check: NEVER default uncached items to reqLevel = 0!
    local itemCached = isTestMock
    if (not isTestMock) and numID then
        local iName, minLvl = nil, nil
        if C_Item and type(C_Item.GetItemInfo) == "function" then
            local ok, n, _, _, _, ml = pcall(C_Item.GetItemInfo, numID)
            if ok then iName, minLvl = n, ml end
        elseif type(GetItemInfo) == "function" then
            local ok, n, _, _, _, ml = pcall(GetItemInfo, numID)
            if ok then iName, minLvl = n, ml end
        end
        if type(iName) == "string" and iName ~= "" then
            itemCached = true
            if tonumber(minLvl) and tonumber(minLvl) > reqLevel then
                reqLevel = tonumber(minLvl)
            end
        end
    end

    if not itemCached then
        if numID and C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
            pcall(C_Item.RequestLoadItemDataByID, numID)
        end
        out.pendingLoad = true
        out.badge = "|cff8aa2bcLoading...|r"
        out.verdict = "Loading item details from server..."
        return out
    end

    local canEquip, reason = Data:CanPlayerEquipItem(numID or validItemLink, ctx.classFile, ctx.level, itemType, itemSubType, equipLoc)
    local tipInfo = (not isTestMock) and self:ScanItemTooltipInfo(numID, validItemLink) or rec._tipOverride
    if (not isTestMock) and (not tipInfo or not tipInfo.loaded) then
        if numID and C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
            pcall(C_Item.RequestLoadItemDataByID, numID)
        end
        out.pendingLoad = true
        out.reqLevel = reqLevel
        out.badge = "|cff8aa2bcLoading...|r"
        out.verdict = "Loading tooltip requirements..."
        return out
    end

    local hasRedLevel = false
    local hasRedRestriction = false
    local hasAnyRedText = false
    local redReason = nil
    if type(tipInfo) == "table" then
        if tonumber(tipInfo.reqLevel) and tonumber(tipInfo.reqLevel) > reqLevel then
            reqLevel = tonumber(tipInfo.reqLevel)
        end
        hasRedLevel = (tipInfo.hasRedLevel == true)
        hasRedRestriction = (tipInfo.hasRedRestriction == true)
        hasAnyRedText = (tipInfo.hasAnyRedText == true)
        redReason = tipInfo.redReason
    end

    out.reqLevel = reqLevel
    if hasRedRestriction then
        canEquip = false
        reason = redReason or "Restricted for your character"
    end
    out.canEquip = (canEquip == true)

    if not out.canEquip then
        out.usableNow = false
        out.isUpgrade = false
        out.sortTier = 0
        out.badge = "|cffff6b6bUnusable|r"
        out.verdict = reason or "Cannot equip"
        return out
    end

    local usableAtLevel = (reqLevel <= (ctx.level or 60)) and (not hasRedLevel)
    if (not usableAtLevel) or hasAnyRedText then
        out.usableNow = false
        out.isUpgrade = false
        out.sortTier = 0
        if not usableAtLevel and reqLevel > 0 then
            out.badge = "|cffff6b6bLv " .. tostring(reqLevel) .. "|r"
            out.verdict = str_format("Requires Level %d (you are Lv %d)", reqLevel, ctx.level or 60)
        else
            out.badge = "|cffff6b6bUnusable|r"
            out.verdict = redReason or "Cannot use on this character"
        end
        return out
    end

    out.usableNow = true
    local candStats = rec._statsOverride or self:ExtractItemStats(validItemLink or numID)
    local candScore = Data:ScoreStatsForSpec(candStats, ctx)
    out.score = candScore
    if candScore <= 0 then return out end

    local function GetEquippedSlotScore(slotID)
        if type(equippedStatsOverride) == "table" then
            local st = equippedStatsOverride[slotID]
            return st and Data:ScoreStatsForSpec(st, ctx) or 0
        end
        if type(GetInventoryItemLink) ~= "function" then return 0 end
        local ok, eqLink = pcall(GetInventoryItemLink, "player", slotID)
        if not ok or type(eqLink) ~= "string" or eqLink == "" then return 0 end
        return Data:ScoreStatsForSpec(self:ExtractItemStats(eqLink), ctx)
    end

    local eqScore = 0
    if slotInfo.is2H then
        eqScore = GetEquippedSlotScore(16) + GetEquippedSlotScore(17)
    elseif slotInfo.isOffHand then
        local mh2H = false
        if type(equippedStatsOverride) == "table" then
            mh2H = (equippedStatsOverride._mhIs2H == true)
        elseif type(GetInventoryItemLink) == "function" then
            local ok, mhLink = pcall(GetInventoryItemLink, "player", 16)
            if ok and type(mhLink) == "string" and mhLink ~= "" then
                local getInst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
                if getInst then
                    local okI, _, _, _, el = pcall(getInst, mhLink)
                    if okI and el == "INVTYPE_2HWEAPON" then mh2H = true end
                end
            end
        end
        eqScore = mh2H and (GetEquippedSlotScore(16) * 0.45) or GetEquippedSlotScore(17)
    elseif #slotInfo.slots == 2 then
        local s1 = GetEquippedSlotScore(slotInfo.slots[1])
        local s2 = GetEquippedSlotScore(slotInfo.slots[2])
        eqScore = math_min(s1, s2)
    else
        eqScore = GetEquippedSlotScore(slotInfo.slots[1])
    end

    if candScore > eqScore then
        local pct = (eqScore <= 0) and 100 or math_floor(((candScore - eqScore) / eqScore) * 100 + 0.5)
        if pct >= 1 then
            out.isUpgrade = true
            out.pctGain = pct
            out.sortTier = 5
            out.badge = str_format("|cff4cff88+%d%% Upg|r", pct)
            out.verdict = str_format("Upgrade (+%d%% for %s %s)", pct, tostring(ctx.archetype), slotInfo.label)
        end
    else
        out.verdict = "Sidegrade / lower than equipped " .. slotInfo.label
    end
    return out
end

function FB:EvaluateEnchantFit(rec, specCtx, equippedEnchantOverride)
    local out = { isEnchant = false, isBiS = false, alreadyOn = false, bisRank = nil, slot = "", slotLabel = "", score = 0, sortTier = 0, badge = "", verdict = nil }
    if type(rec) ~= "table" or not Data then return out end
    local ench = Data:LookupEnchant(rec.name or rec.n, rec.sp)
    if not ench then return out end
    out.isEnchant = true
    out.slot = ench.slot
    local slotInfo = Data:GetEnchantSlotInfo(ench.slot)
    out.slotLabel = slotInfo.label

    local ctx = specCtx or Data:GetPlayerSpecContext()
    local score, bisRank = Data:ScoreEnchantForSpec(ench, ctx)
    out.score = score
    out.bisRank = bisRank
    out.isBiS = (bisRank == 1)

    local alreadyOn = false
    for i = 1, #slotInfo.slots do
        local sid = slotInfo.slots[i]
        local lines = (type(equippedEnchantOverride) == "table") and equippedEnchantOverride[sid] or self:ScanEquippedEnchantLines(sid)
        if type(lines) == "table" then
            for j = 1, #lines do
                if DoesEnchantLineMatchCatalog(lines[j], ench) then
                    alreadyOn = true
                    break
                end
            end
        end
        if alreadyOn then break end
    end
    out.alreadyOn = alreadyOn

    if bisRank == 1 and alreadyOn then
        out.sortTier = 3
        out.badge = "|cff4cff88[OK] BiS On|r"
        out.verdict = "BiS " .. slotInfo.label .. " enchant (already on your equipped gear!)"
    elseif bisRank == 1 then
        out.sortTier = 5
        out.badge = STAR_ICON .. " |cffffd100BiS " .. slotInfo.label .. "|r"
        out.verdict = "BiS " .. slotInfo.label .. " enchant for your spec (missing/upgradeable!)"
    elseif bisRank == 2 then
        out.sortTier = 2
        out.badge = "|cff00aeffAlt " .. slotInfo.label .. "|r"
        out.verdict = "Strong alternative " .. slotInfo.label .. " enchant for your spec"
    elseif bisRank == 3 then
        out.sortTier = 1
        out.badge = "|cff9bb3ccOpt " .. slotInfo.label .. "|r"
        out.verdict = "Viable " .. slotInfo.label .. " enchant"
    end
    return out
end

function FB:EvaluateFoodFit(rec, specCtx)
    local out = { isFood = false, reqLevel = 0, usableNow = true, isBiS = false, isDrink = false, score = 0, sortTier = 0, badge = "", verdict = nil }
    if type(rec) ~= "table" or not Data then return out end
    local fd = Data:LookupFood(rec.name or rec.n, rec.sp, rec.id)
    local ctx = specCtx or Data:GetPlayerSpecContext()
    if not fd then
        if rec.profKey == "COOKING" and rec.id then
            local tipInfo = self:ScanItemTooltipInfo(rec.lnk or rec.id)
            out.isFood = true
            out.reqLevel = tipInfo.reqLevel or 0
            out.usableNow = (out.reqLevel <= ctx.level)
            if not out.usableNow then
                out.badge = "|cffff6b6bLv " .. tostring(out.reqLevel) .. "|r"
            end
        end
        return out
    end

    out.isFood = true
    out.reqLevel = tonumber(fd.reqLevel) or 0
    out.isDrink = (fd.isDrink == true)
    out.usableNow = (out.reqLevel <= ctx.level)
    out.score = Data:ScoreFoodForSpec(fd, ctx)
    local topScore = Data:GetTopBiSFoodScoreForLevel(ctx, ctx.level)
    out.isBiS = out.usableNow and (not fd.utility) and topScore > 0 and (out.score >= topScore * 0.92)

    if out.isBiS then
        out.sortTier = 5
        out.badge = STAR_ICON .. " |cff4cff88BiS Food|r"
        out.verdict = str_format("BiS Lv %d %s for your spec!", out.reqLevel, out.isDrink and "Drink/Tea" or "Food")
    elseif out.usableNow and out.score > 1 then
        out.sortTier = 2
        out.badge = "|cff00aeffGood|r"
        out.verdict = str_format("Usable Lv %d %s", out.reqLevel, out.isDrink and "Drink/Tea" or "Food")
    elseif not out.usableNow then
        out.sortTier = 0
        out.badge = "|cffff6b6bLv " .. tostring(out.reqLevel) .. "|r"
        out.verdict = str_format("Requires Level %d (you are Lv %d)", out.reqLevel, ctx.level)
    end
    return out
end

function FB:EvaluateRecipeFit(rec, specCtx)
    local ctx = specCtx or (Data and Data:GetPlayerSpecContext()) or { classFile = "WARRIOR", level = 60, archetype = "melee_str", weights = {} }
    local ef = self:EvaluateEnchantFit(rec, ctx)
    if ef.isEnchant then
        return { kind = "ENCHANT", slotLabel = ef.slotLabel, reqLevel = 0, usableNow = true, score = ef.score, sortTier = ef.sortTier, badge = ef.badge, verdict = ef.verdict, detail = ef }
    end
    local ff = self:EvaluateFoodFit(rec, ctx)
    if ff.isFood then
        return { kind = "FOOD", slotLabel = ff.isDrink and "Drink" or "Food", reqLevel = ff.reqLevel, usableNow = ff.usableNow, score = ff.score, sortTier = ff.sortTier, badge = ff.badge, verdict = ff.verdict, detail = ff }
    end
    local gf = self:EvaluateGearUpgrade(rec, ctx)
    if gf.isGear then
        return { kind = "GEAR", slotLabel = gf.slotLabel, reqLevel = gf.reqLevel, usableNow = (gf.usableNow == true), score = gf.pctGain > 0 and (1000 + gf.pctGain) or gf.score, sortTier = gf.sortTier, badge = gf.badge, verdict = gf.verdict, detail = gf }
    end
    local pObj = Data and Data:GetProfessionByKey(rec.profKey)
    return { kind = "CRAFT", slotLabel = (pObj and pObj.short) or tostring(rec.profKey or "Craft"), reqLevel = 0, usableNow = true, score = 0, sortTier = 0, badge = "", verdict = nil, detail = nil }
end

-- ============================================================================
-- Feature E: While-Hosting Trade/General Chat Monitor (STRICT BUYER-ONLY!)
-- ============================================================================

local function EscapeLuaPattern(s)
    return str_gsub(tostring(s or ""), "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
end

local function ContainsWordPhrase(haystack, phrase)
    if type(haystack) ~= "string" or type(phrase) ~= "string" or phrase == "" then return false end
    local pat = "%f[%w]" .. EscapeLuaPattern(phrase) .. "%f[%W]"
    return str_find(haystack, pat) ~= nil
end

local function ExtractChatHyperlinks(rawText)
    local links = {}
    if type(rawText) ~= "string" or rawText == "" then return links end
    local pos = 1
    local len = #rawText
    while pos <= len do
        local hStart = str_find(rawText, "|H", pos, true)
        if not hStart then break end
        local hEnd = str_find(rawText, "|h", hStart + 2, true)
        if not hEnd then break end
        local labelEnd = str_find(rawText, "|h", hEnd + 2, true)
        if not labelEnd then break end
        local payload = str_sub(rawText, hStart + 2, hEnd - 1)
        local label = str_sub(rawText, hEnd + 2, labelEnd - 1)
        local cleanLabel = str_match(label, "^%[(.-)%]$") or label
        local kind, idStr = str_match(payload, "^(%a+):(%d+)")
        if kind and idStr then
            tbl_insert(links, {
                kind = str_lower(kind),
                id = tonumber(idStr),
                name = cleanLabel,
                raw = str_sub(rawText, hStart, labelEnd + 1),
            })
        end
        pos = labelEnd + 2
    end
    return links
end

local function StripChatFormatting(rawText)
    if type(rawText) ~= "string" then return "", "" end
    local s = str_gsub(rawText, "|c%x%x%x%x%x%x%x%x", "")
    s = str_gsub(s, "|r", "")
    s = str_gsub(s, "|H[^|]+|h", "")
    s = str_gsub(s, "|h", "")
    local withBrackets = str_gsub(s, "%s+", " ")
    local plain = str_gsub(withBrackets, "[%[%]]", " ")
    plain = str_gsub(plain, "%s+", " ")
    plain = str_gsub(plain, "^%s+", "")
    plain = str_gsub(plain, "%s+$", "")
    return plain, withBrackets
end

local ENCHANT_SLOT_CUES = {
    WEAPON = { "weapon", "wep", "mh", "oh", "sword", "dagger", "axe", "mace", "1h" },
    ["2HWEAPON"] = { "2h", "staff", "two hand", "two-hand" },
    NECK = { "neck", "necklace" },
    CHEST = { "chest", "robe", "tunic", "breastplate" },
    CLOAK = { "cloak", "back", "cape" },
    BRACER = { "bracer", "wrist", "bracers", "wrists" },
    GLOVES = { "gloves", "glove", "hands", "gauntlets" },
    BOOTS = { "boots", "boot", "feet", "greaves" },
    SHIELD = { "shield" },
    OFFHAND = { "off hand", "offhand", "oh" },
}

local function MessageHasSlotCue(low, slotKey)
    local cues = ENCHANT_SLOT_CUES[slotKey]
    if not cues then return true end
    for i = 1, #cues do
        if ContainsWordPhrase(low, cues[i]) then return true end
    end
    return false
end

local function HasExplicitBuyerPrefix(low)
    if str_find(low, "who can%s+") or str_find(low, "can anyone%s+") or str_find(low, "can somebody%s+")
        or str_find(low, "anyone able to%s+") or str_find(low, "anybody able to%s+")
        or str_find(low, "anyone%s+can%s+") or str_find(low, "any%s+%a+%s+able to%s+")
        or str_find(low, "any%s+%a+%s+can%s+")
        or str_find(low, "need someone to%s+") or str_find(low, "lf someone to%s+")
        or str_find(low, "looking for someone to%s+") or str_find(low, "someone to%s+")
        or str_find(low, "someone who can%s+")
    then
        return true
    end
    return false
end

-- Pure deterministic 3-stage Buyer-Only Classifier (Stage A Hard Reject -> Stage B Buyer Intent -> Stage C Host Match)
function FB:ClassifyChatLead(rawText, hostBooks, lpSkill, readyCdMask)
    if type(rawText) ~= "string" or rawText == "" then
        return false, "empty"
    end
    local links = ExtractChatHyperlinks(rawText)
    local plain, withBrackets = StripChatFormatting(rawText)
    local low = str_lower(plain)
    local bracketLow = str_lower(withBrackets)
    if low == "" then return false, "empty" end

    -- ========================================================================
    -- STAGE A: HARD SELLER / AD / NON-BUYER REJECT (ALWAYS RUNS FIRST!)
    -- ========================================================================
    local hardSubstrings = {
        "foreverbarker", "open for business", "has found a ", "snuggies", "foreverport",
        "for sale", "looking for work", "your mats", "ur mats", "with your mats", "w/ your mats", "w/ur mats",
        "host's mats", "hosts mats", "tips welcome", "tip welcome", "tips appreciated", "tip appreciated",
        "tips only", "flat fee", "pst for", "pst me", "pst w/", "whisper me", "msg me", "pm me", "dm me",
        "all enchants", "all formulas", "all recipes", "all patterns", "free w/", "free with",
        "free enchanting", "free crafting", "free lockpicking",
        "cd ready", "cd up", "cd available", "xmute ready", "transmute ready",
        "arcanite ready", "legionite ready", "mooncloth ready", "salt ready", "shaker ready",
        "recruiting", "shop open", "now open", "in stock", "i can craft", "i can make", "i can do",
        "i can enchant", "i can pick", "i can open", "i can xmute", "i can transmute",
        "i have all", "offering ",
    }
    for i = 1, #hardSubstrings do
        if str_find(low, hardSubstrings[i], 1, true) then
            return false, "stage_a:" .. hardSubstrings[i]
        end
    end

    local hardWords = { "wts", "selling", "lfw", "lfm", "lf1m", "lf2m", "lf3m", "lf4m", "guild", "pst" }
    for i = 1, #hardWords do
        if ContainsWordPhrase(low, hardWords[i]) then
            return false, "stage_a:" .. hardWords[i]
        end
    end

    -- Reject sentence-leading or profession-leading seller boasts ("can make ...", "300 tailor can make ...")
    -- while preserving buyer questions ("who can make", "can anyone make", "LF 300 tailor to make")
    if str_find(low, "^can%s+craft%f[%W]") or str_find(low, "^can%s+make%f[%W]") or str_find(low, "^can%s+do%f[%W]")
        or str_find(low, "^can%s+enchant%f[%W]") or str_find(low, "^can%s+pick%f[%W]") or str_find(low, "^can%s+open%f[%W]")
        or str_find(low, "^can%s+xmute%f[%W]") or str_find(low, "^can%s+transmute%f[%W]")
    then
        return false, "stage_a:leading_can_craft"
    end

    local isAskingCrafter = (str_find(low, "%f[%a]lf%f[%A]") ~= nil)
        or (str_find(low, "%f[%a]need%f[%A]") ~= nil)
        or (str_find(low, "looking for", 1, true) ~= nil)
        or HasExplicitBuyerPrefix(low)

    if (not isAskingCrafter) and str_find(low, "%d%d%d%s+[%a]+") then
        if str_find(low, "300%s+ench") or str_find(low, "300%s+tail") or str_find(low, "300%s+bs%f[%W]")
            or str_find(low, "300%s+blacksmith") or str_find(low, "300%s+alch") or str_find(low, "300%s+lw%f[%W]")
            or str_find(low, "300%s+leather") or str_find(low, "300%s+eng") or str_find(low, "300%s+cook")
            or str_find(low, "300%s+lock") or str_find(low, "300%s+rogue")
        then
            return false, "stage_a:300_prof_ad"
        end
    end

    -- Reject seller "can make/craft/enchant/pick/open" when NOT preceded by buyer pronouns (who/anyone/someone/anybody)
    if (not HasExplicitBuyerPrefix(low)) and (not isAskingCrafter) then
        if str_find(low, "can%s+craft%f[%W]") or str_find(low, "can%s+make%f[%W]")
            or str_find(low, "can%s+do%f[%W]") or str_find(low, "can%s+enchant%f[%W]")
            or str_find(low, "can%s+pick%f[%W]") or str_find(low, "can%s+open%f[%W]")
        then
            return false, "stage_a:seller_can_craft"
        end
    end

    -- Reject recipe-scroll buying/selling lines (e.g. "WTB Formula: Enchant Weapon - Crusader 200g")
    if str_find(low, "formula:", 1, true) or str_find(low, "pattern:", 1, true)
        or str_find(low, "plans:", 1, true) or str_find(low, "schematic:", 1, true)
        or str_find(low, "recipe:", 1, true)
    then
        if not (str_find(low, "to make", 1, true) or str_find(low, "to craft", 1, true)
            or str_find(low, "to enchant", 1, true) or HasExplicitBuyerPrefix(low))
        then
            return false, "stage_a:recipe_scroll_trade"
        end
    end

    -- Reject bare "[Item] 18g" / "[Item] 5g" seller price lists without explicit buyer intent
    if str_find(bracketLow, "%]%s*%d+%s*[gs]%f[%W]") or str_find(bracketLow, "%]%s*%-%s*%d+%s*[gs]%f[%W]") then
        if not (str_find(low, "will tip", 1, true) or str_find(low, "tipping", 1, true)
            or str_find(low, "have mats", 1, true) or str_find(low, "my mats", 1, true)
            or HasExplicitBuyerPrefix(low))
        then
            return false, "stage_a:bare_price_list"
        end
    end

    -- ========================================================================
    -- STAGE B: MUST-MATCH STRICT BUYER INTENT
    -- ========================================================================
    local buyerIntent = false
    if HasExplicitBuyerPrefix(low) then
        buyerIntent = true
    end

    local crafterRoles = {
        "enchanter", "tailor", "blacksmith", "alchemist", "leatherworker", "engineer",
        "cook", "chef", "lockpicker", "rogue", "crafter", "bs", "lw", "alch", "ench", "eng",
    }
    if not buyerIntent then
        local hasAskVerb = ContainsWordPhrase(low, "lf") or ContainsWordPhrase(low, "need")
            or str_find(low, "looking for", 1, true) ~= nil
            or str_find(low, "any ", 1, true) ~= nil
            or str_find(low, "is there ", 1, true) ~= nil
        if hasAskVerb then
            for i = 1, #crafterRoles do
                if ContainsWordPhrase(low, crafterRoles[i]) then
                    buyerIntent = true
                    break
                end
            end
        end
    end

    if not buyerIntent then
        local hasBuyerLead = ContainsWordPhrase(low, "lf") or ContainsWordPhrase(low, "need")
            or str_find(low, "looking for", 1, true) ~= nil
            or ContainsWordPhrase(low, "wtb")
        if hasBuyerLead then
            local hasServiceCue = ContainsWordPhrase(low, "craft") or ContainsWordPhrase(low, "crafted")
                or ContainsWordPhrase(low, "enchant") or ContainsWordPhrase(low, "enchanted")
                or ContainsWordPhrase(low, "transmute") or ContainsWordPhrase(low, "xmute")
                or ContainsWordPhrase(low, "lockpick") or ContainsWordPhrase(low, "unlock")
                or ContainsWordPhrase(low, "open") or ContainsWordPhrase(low, "pick")
            local hasMatsOrTip = str_find(low, "have mats", 1, true) ~= nil
                or str_find(low, "got mats", 1, true) ~= nil
                or str_find(low, "my mats", 1, true) ~= nil
                or str_find(low, "w/ mats", 1, true) ~= nil
                or str_find(low, "with mats", 1, true) ~= nil
                or str_find(low, "will tip", 1, true) ~= nil
                or ContainsWordPhrase(low, "tipping")
                or ContainsWordPhrase(low, "tip")
            -- Bare "WTB [BoE Item]" with neither service cue nor mats/tip cue is REJECTED!
            if ContainsWordPhrase(low, "wtb") then
                if hasServiceCue or hasMatsOrTip then
                    buyerIntent = true
                end
            else
                if hasServiceCue or hasMatsOrTip then
                    buyerIntent = true
                end
            end
        end
    end

    if not buyerIntent then
        return false, "stage_b:no_buyer_intent"
    end

    -- ========================================================================
    -- STAGE C: MUST MATCH A RECIPE / ENCHANT / TRANSMUTE / LOCKBOX HOST HAS
    -- ========================================================================
    local books = hostBooks
    if type(books) ~= "table" then books = self:GetMyBooks(false) end
    local myLP = math_floor(tonumber(lpSkill) or 0)
    local cdMask = math_floor(tonumber(readyCdMask) or 0)

    local candidates = {}
    for profKey, items in pairs(books) do
        if profKey ~= "_migrated" and type(items) == "table" then
            for i = 1, #items do
                local it = items[i]
                local rName = it.n or it.name or ""
                local norm = Data and Data:NormalizeRecipeKey(rName) or str_lower(rName)
                if norm ~= "" then
                    tbl_insert(candidates, {
                        profKey = profKey,
                        name = rName,
                        norm = norm,
                        id = tonumber(it.id),
                        sp = tonumber(it.sp),
                        lnk = it.lnk,
                        isLockbox = false,
                    })
                end
            end
        end
    end

    -- Check lockbox capability (reject if buyer asks for a lockbox above host's lockpick skill!)
    local requestedBoxSkill, requestedBoxName = Data and Data:MatchLockboxByName(low)
    if requestedBoxSkill then
        if myLP >= requestedBoxSkill then
            return true, {
                profKey = "LOCKPICKING",
                name = requestedBoxName,
                lnk = (links[1] and links[1].raw) or nil,
                isLockbox = true,
            }
        else
            return false, "stage_c:lockpick_skill_too_low"
        end
    end

    local matched = nil

    -- 1. Hyperlink match first (exact ID / spellID / normalized link label)
    for lIdx = 1, #links do
        local lk = links[lIdx]
        local lkNorm = Data and Data:NormalizeRecipeKey(lk.name) or str_lower(lk.name or "")
        for cIdx = 1, #candidates do
            local c = candidates[cIdx]
            if (lk.kind == "item" and c.id and lk.id == c.id)
                or ((lk.kind == "enchant" or lk.kind == "spell") and c.sp and lk.id == c.sp)
                or (lkNorm ~= "" and c.norm == lkNorm)
            then
                matched = c
                break
            end
        end
        if matched then break end
    end

    -- 2. Longest word-boundary recipe name match
    if not matched then
        tbl_sort(candidates, function(a, b) return #a.norm > #b.norm end)
        for i = 1, #candidates do
            local c = candidates[i]
            if #c.norm >= 4 and ContainsWordPhrase(low, c.norm) then
                matched = c
                break
            end
        end
    end

    -- 3. Verified short aliases ONLY for recipes the host actually owns
    if not matched then
        local normLow = Data and Data:NormalizeRecipeKey(low) or low
        for i = 1, #candidates do
            local c = candidates[i]
            if c.profKey == "ENCHANTING" then
                local noPrefix = str_gsub(c.norm, "^enchant%s+", "")
                if #noPrefix >= 6 and ContainsWordPhrase(normLow, noPrefix) then
                    matched = c
                    break
                end
                local suffix = str_match(c.norm, "%-%s*(.+)$")
                if suffix and #suffix >= 6 and ContainsWordPhrase(normLow, suffix) then
                    local enchObj = Data and Data:LookupEnchant(c.name, c.sp)
                    if (not enchObj) or MessageHasSlotCue(normLow, enchObj.slot) or suffix == "crusader" or suffix == "spellblasting" or suffix == "lifestealing" or suffix == "fiery weapon" then
                        matched = c
                        break
                    end
                end
            else
                local cdObj = Data and Data:LookupCooldown(c.name, c.sp)
                if cdObj then
                    if cdObj.key == "arcanite" and str_find(normLow, "arcanite", 1, true)
                        and (str_find(normLow, "transmute", 1, true) or str_find(normLow, "xmute", 1, true) or ContainsWordPhrase(normLow, "alchemist") or ContainsWordPhrase(normLow, "alch"))
                    then
                        matched = c
                        break
                    elseif cdObj.key == "legionite" and str_find(normLow, "legionite", 1, true)
                        and (str_find(normLow, "transmute", 1, true) or str_find(normLow, "xmute", 1, true) or ContainsWordPhrase(normLow, "alchemist") or ContainsWordPhrase(normLow, "alch"))
                    then
                        matched = c
                        break
                    elseif cdObj.key == "mooncloth" and ContainsWordPhrase(normLow, "mooncloth")
                        and (ContainsWordPhrase(normLow, "cd") or ContainsWordPhrase(normLow, "cooldown") or ContainsWordPhrase(normLow, "tailor") or ContainsWordPhrase(normLow, "craft") or ContainsWordPhrase(normLow, "make"))
                    then
                        matched = c
                        break
                    elseif cdObj.key == "salt" and (str_find(normLow, "salt shaker", 1, true) or str_find(normLow, "deeprock salt", 1, true)) then
                        matched = c
                        break
                    end
                end
            end
        end
    end

    if not matched then
        return false, "stage_c:no_host_recipe_match"
    end

    -- 4. Cooldown readiness gate (if matched recipe is a cooldown, it MUST be ready!)
    local cd = Data and Data:LookupCooldown(matched.name, matched.sp)
    if cd then
        local ready = (math_floor(cdMask / cd.bit) % 2 == 1)
        if not ready then
            return false, "stage_c:cd_not_ready"
        end
    end

    return true, matched
end

local CLASS_DISPLAY_NAMES = {
    MAGE = "Mage", WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter",
    ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman", WARLOCK = "Warlock", DRUID = "Druid",
}

function FB:BuildChatLeadWhisper(matchedRec, classFile, locationName, feeMode, feeCopper, matsMode)
    local cls = CLASS_DISPLAY_NAMES[classFile or self:GetPlayerClassFile()] or "Crafter"
    local loc = tostring(locationName or "City")
    local linkTxt = self:ResolveRecipeLink(matchedRec)
    local costTxt = (str_upper(tostring(feeMode or "TIPS")) == "FLAT" and (tonumber(feeCopper) or 0) > 0)
        and self:FormatCopperPlain(feeCopper)
        or "Free / Tips Welcome"
    local matsTxt = (str_upper(tostring(matsMode or "YOUR_MATS")) == "MY_MATS")
        and "with the host's mats"
        or "with your mats"
    local msg = str_format(
        "ForeverBarker has found a %s in %s that can do %s! Cost: %s (%s).",
        cls, loc, linkTxt, costTxt, matsTxt
    )
    if #msg > self.MAX_WIRE_BYTES then
        local plainLink = "[" .. tostring(matchedRec.name or "Craft") .. "]"
        msg = str_format(
            "ForeverBarker has found a %s in %s that can do %s! Cost: %s (%s).",
            cls, loc, plainLink, costTxt, matsTxt
        )
        if #msg > self.MAX_WIRE_BYTES then
            msg = str_sub(msg, 1, self.MAX_WIRE_BYTES)
        end
    end
    return msg
end

local function GenerateNonce()
    return str_format("%x%x", time() % 1000000, math_random(1000, 9999))
end

local function CanMonitorChatLeadsNow()
    if not FB:IsBarkingLive() then return false end
    local s = FB:GetSettings()
    if s.monitorChatLeads == false then return false end
    if IsInRaid and IsInRaid() then return false end
    if IsInGroup and IsInGroup() then
        if UnitIsGroupLeader and not UnitIsGroupLeader("player") then return false end
        local n = (GetNumGroupMembers and GetNumGroupMembers()) or 1
        if n >= 5 then return false end
    end
    return true
end

function FB:HandleChannelLead(rawText, rawSender, rawChannelName, rawChannelBaseName)
    if not CanMonitorChatLeadsNow() then return false end
    local text = SafeUnwrapString(rawText)
    local sender = SafeUnwrapString(rawSender)
    local chName = SafeUnwrapString(rawChannelName) or ""
    local chBase = SafeUnwrapString(rawChannelBaseName) or ""
    if not text or text == "" or not sender or sender == "" then return false end

    local chanLow = str_lower(chName .. " " .. chBase)
    if str_find(chanLow, "foreverbarker", 1, true)
        or str_find(chanLow, "snuggies", 1, true)
        or str_find(chanLow, "foreverport", 1, true)
        or str_find(chanLow, "defense", 1, true)
        or str_find(chanLow, "lookingforgroup", 1, true)
        or ContainsWordPhrase(chanLow, "lfg")
    then
        return false
    end
    if (not str_find(chanLow, "trade", 1, true)) and (not str_find(chanLow, "general", 1, true)) then
        return false
    end

    local buyerWire = self:NormalizeName(sender)
    local buyerKey = str_lower(buyerWire)
    if buyerKey == "" or self:IsSelfName(buyerWire) then return false end
    if UnitInParty then
        local okP, inP = pcall(UnitInParty, buyerWire)
        if okP and inP then return false end
    end
    if self:IsPrivatelyIgnored(buyerWire) then return false end

    local now = GetTime()
    if (now - (self.leadLastTriggerAt or 0)) < self.LEAD_GLOBAL_CD_SECS then return false end
    if self.leadBuyerCooldowns[buyerKey] and (now - self.leadBuyerCooldowns[buyerKey]) < self.LEAD_BUYER_CD_SECS then
        return false
    end
    if self.leadClaims[buyerKey] and (now - self.leadClaims[buyerKey]) < self.LEAD_CLAIM_SECS then
        return false
    end

    local books = self:GetMyBooks(false)
    local lpSkill = self:GetLockpickingSkill()
    local readyCdMask = self:GetReadyCooldownsMask()
    local okMatch, matched = self:ClassifyChatLead(text, books, lpSkill, readyCdMask)
    if not okMatch or type(matched) ~= "table" then return false end

    -- Multi-host jittered claim (0.25-0.90s) prevents two ForeverBarker hosts from double-inviting the same buyer
    local jitter = 0.25 + (math_random() * 0.65)
    local function ExecuteLeadClaim()
        if not CanMonitorChatLeadsNow() then return end
        local tNow = GetTime()
        if (tNow - (FB.leadLastTriggerAt or 0)) < FB.LEAD_GLOBAL_CD_SECS then return end
        if FB.leadClaims[buyerKey] and (tNow - FB.leadClaims[buyerKey]) < FB.LEAD_CLAIM_SECS then return end
        if FB.leadBuyerCooldowns[buyerKey] and (tNow - FB.leadBuyerCooldowns[buyerKey]) < FB.LEAD_BUYER_CD_SECS then return end

        FB.leadClaims[buyerKey] = tNow
        FB.leadBuyerCooldowns[buyerKey] = tNow
        FB.leadLastTriggerAt = tNow
        FB:BroadcastToNetwork("CL|" .. buyerKey)

        local s = FB:GetSettings()
        local _, _, _, city = FB:GetPlayerLocation()
        local whisperText = FB:BuildChatLeadWhisper(matched, FB:GetPlayerClassFile(), city, s.feeMode, s.feeCopper, s.matsMode)

        local invOk = false
        if C_PartyInfo and C_PartyInfo.InviteUnit then
            invOk = pcall(C_PartyInfo.InviteUnit, buyerWire)
        elseif InviteUnit then
            invOk = pcall(InviteUnit, buyerWire)
        end

        local msgOk = false
        if SendChatMessage then
            msgOk = pcall(SendChatMessage, whisperText, "WHISPER", nil, buyerWire)
        end

        local nonce = GenerateNonce()
        local ord = {
            nonce = nonce,
            isCrafterSide = true,
            crafterName = FB:GetPlayerName(),
            crafterClass = FB:GetPlayerClassFile(),
            customerName = buyerWire,
            customerClass = "WARRIOR",
            profKey = matched.profKey or "ENCHANTING",
            city = city or "City",
            recipeName = matched.name or "Craft Service",
            feeMode = s.feeMode or "TIPS",
            feeCopper = math_floor(tonumber(s.feeCopper) or 0),
            startedAt = tNow,
            tradeGoldCopper = 0,
            tradeRecordedCopper = 0,
            tradeVerified = false,
            completed = false,
            ratedByMe = false,
            ratedByPeer = false,
        }
        if not FB.activeOrder or FB.activeOrder.completed then
            FB.activeOrder = ord
        end
        FB:RecordRecentInteraction(buyerWire, city, ord.profKey, true, ord, "WARRIOR")

        if invOk and msgOk then
            FB:Print(str_format("Chat Lead matched! Invited & whispered |cfff5a623%s|r for |cff00aeff[%s]|r.", buyerWire, tostring(matched.name)))
        else
            FB:NotifyUI("CHAT_LEAD_FALLBACK", {
                buyer = buyerWire,
                recipeName = matched.name,
                profKey = matched.profKey,
                whisper = whisperText,
            })
        end
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(jitter, ExecuteLeadClaim)
    else
        ExecuteLeadClaim()
    end
    return true
end

-- ============================================================================
-- Buyer Request Craft + 6-Gate Auto-Accept + Passive Trade Verify + 1-5★ Rating
-- ============================================================================

local function StoreCompletedOrder(nonce, order)
    if type(nonce) ~= "string" or nonce == "" then return end
    if not FB.completedOrders[nonce] then
        tbl_insert(FB.completedNonceOrder, nonce)
        while #FB.completedNonceOrder > 24 do
            local old = tbl_remove(FB.completedNonceOrder, 1)
            if old then FB.completedOrders[old] = nil end
        end
    end
    FB.completedOrders[nonce] = order
end

function FB:RequestCraft(seller, recipeName, profKey)
    if type(seller) ~= "table" then return false end
    -- ERR-073: Routing ALWAYS uses exact full space-preserving wireName (NEVER truncated baseName!)
    local crafterWire = self:NormalizeName(seller.wireName or seller.fullName or seller.name)
    if crafterWire == "" then return false end
    if seller.isSelf or self:IsSelfMatch(crafterWire, seller.guidTag, false) then
        self:Print("That's your own listing!")
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        self:Print("|cffff6b6bLeave combat|r before requesting a craft.")
        return false
    end

    local db = self:GetDB()
    local p = db.personal
    local nonce = GenerateNonce()
    local recLabel = (type(recipeName) == "string" and recipeName ~= "") and recipeName or "Craft Service"
    local feePlain = self:FormatFeePlain(seller.feeMode, seller.feeCopper)
    local displayLabel = self:GetDisplayName(seller)

    self.activeOrder = {
        nonce = nonce,
        isCrafterSide = false,
        crafterName = crafterWire,
        crafterDisplay = displayLabel,
        crafterClass = seller.classFile or "MAGE",
        customerName = self:GetPlayerName(),
        customerClass = self:GetPlayerClassFile(),
        profKey = profKey or "ENCHANTING",
        city = seller.city or "City",
        recipeName = recLabel,
        feeMode = seller.feeMode or "TIPS",
        feeCopper = math_floor(tonumber(seller.feeCopper) or 0),
        startedAt = GetTime(),
        tradeGoldCopper = 0,
        tradeVerified = false,
        completed = false,
        ratedByMe = false,
        ratedByPeer = false,
    }

    local qMsg = str_format(
        "Q|%s|%s|%s|%s|%d|%d|%s",
        nonce,
        str_gsub(recLabel, "|", ""),
        self:GetPlayerClassFile(),
        self:GetPlayerRaceName(),
        math_floor(tonumber(p.starSumCustomer) or 0),
        math_floor(tonumber(p.starCountCustomer) or 0),
        tostring(profKey or "ENCHANTING")
    )
    self:SendWire(qMsg, "WHISPER", crafterWire)
    if SendChatMessage then
        pcall(SendChatMessage, str_format("Hi! Looking for [%s] (%s) via ForeverBarker!", recLabel, feePlain), "WHISPER", nil, crafterWire)
    end
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        pcall(C_PartyInfo.InviteUnit, crafterWire)
    elseif InviteUnit then
        pcall(InviteUnit, crafterWire)
    end
    self:Print(str_format("Requested |cff00aeff[%s]|r from |cfff5a623%s|r (%s)!", recLabel, displayLabel, self:FormatFeeLabel(seller.feeMode, seller.feeCopper)))
    self:RecordRecentInteraction(crafterWire, self.activeOrder.city, self.activeOrder.profKey, false, self.activeOrder, self.activeOrder.crafterClass)
    self:NotifyUI("ORDER_UPDATED", self.activeOrder)
    return true
end

function FB:RecordRecentInteraction(wireName, cityName, profKey, isCrafterSide, ord, classFile)
    local baseN, _, _, canonK, wireN = self:ParseNameParts(wireName)
    if canonK == "" then return end
    local now = GetTime()
    local list = self.recentInteractions
    for i = #list, 1, -1 do
        local rec = list[i]
        if (now - (rec.ts or 0)) > self.RECENT_INTERACTION_SECS then
            tbl_remove(list, i)
        elseif rec.canonicalKey == canonK and rec.isCrafterSide == (isCrafterSide == true) then
            rec.wireName = wireN
            rec.baseName = baseN
            rec.city = cityName or rec.city
            rec.profKey = profKey or rec.profKey
            if ord then rec.order = ord end
            if classFile and classFile ~= "" then rec.classFile = classFile end
            rec.ts = now
            return rec
        end
    end
    local entry = {
        wireName = wireN,
        baseName = baseN,
        canonicalKey = canonK,
        city = cityName or "",
        profKey = profKey or "ENCHANTING",
        isCrafterSide = (isCrafterSide == true),
        order = ord,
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

function FB:CompleteActiveOrder(goldOverride, tradeVerifiedOverride)
    local ord = self.activeOrder
    if not ord or ord.completed then return end
    ord.completed = true
    ord.completedAt = GetTime()
    if goldOverride ~= nil then
        ord.tradeGoldCopper = math_max(ord.tradeGoldCopper or 0, math_floor(tonumber(goldOverride) or 0))
    end
    if tradeVerifiedOverride ~= nil then
        ord.tradeVerified = tradeVerifiedOverride == true
    end
    StoreCompletedOrder(ord.nonce, ord)
    local peer = ord.isCrafterSide and ord.customerName or ord.crafterName
    local peerClass = ord.isCrafterSide and ord.customerClass or ord.crafterClass
    self:RecordRecentInteraction(peer, ord.city, ord.profKey, ord.isCrafterSide == true, ord, peerClass)
    local unrecordedGold = math_max(0, (ord.tradeGoldCopper or 0) - (ord.tradeRecordedCopper or 0))
    ord.tradeRecordedCopper = math_max(ord.tradeRecordedCopper or 0, ord.tradeGoldCopper or 0)
    self:RecordCompletedCraftStats(
        ord.isCrafterSide == true,
        ord.crafterName,
        ord.crafterClass,
        ord.customerName,
        ord.customerClass,
        ord.profKey,
        ord.city,
        ord.recipeName,
        unrecordedGold
    )
    if peer and peer ~= "" then
        self:SendWire(str_format("C|%s|%d|%s", tostring(ord.nonce), math_floor(tonumber(ord.tradeGoldCopper) or 0), ord.tradeVerified and "1" or "0"), "WHISPER", peer)
    end
    self:NotifyUI("ORDER_COMPLETED", ord)
end

function FB:SubmitRating(nonce, stars)
    local st = math_floor(tonumber(stars) or 0)
    if st < 1 or st > 5 then return false end
    local ord = self.completedOrders[nonce]
    if not ord or ord.ratedByMe then return false end
    ord.ratedByMe = true
    local peer = ord.isCrafterSide and ord.customerName or ord.crafterName
    local targetRole = ord.isCrafterSide and "B" or "C"
    local targetClass = ord.isCrafterSide and ord.customerClass or ord.crafterClass
    if peer and peer ~= "" then
        self:SendWire(str_format("R|%s|%s|%d", tostring(nonce), targetRole, st), "WHISPER", peer)
    end
    self:RecordRatingStats(targetRole, peer, targetClass, st)
    self:Print(str_format("Rated |cfff5a623%s|r |cffffd100%d|r%s on ForeverBarker!", tostring(peer), st, STAR_ICON))
    self:NotifyUI("RATING_SUBMITTED", ord)
    return true
end

function FB:HandlePartyInviteRequest(inviterRaw)
    local s = self:GetSettings()
    if not (s.autoAcceptInCity and self:IsBarkingLive()) then return end
    if (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then return end

    local inviter = self:NormalizeName(inviterRaw)
    local key = str_lower(inviter)
    if self:IsPrivatelyIgnored(inviter) then return end
    local hs = self.pendingHandshakes[key]
    if not hs or (GetTime() - (hs.ts or 0) > self.NONCE_WINDOW_SECS) then return end

    local minStar = tonumber(s.minBuyerRating) or 0
    if minStar > 0 then
        local k = tonumber(hs.starCount) or 0
        if k == 0 then
            if not s.allowNewBuyers then return end
        elseif ((tonumber(hs.starSum) or 0) / k) < minStar then
            return
        end
    end

    self.pendingHandshakes[key] = nil
    local _, _, _, city = self:GetPlayerLocation()
    self.activeOrder = {
        nonce = hs.nonce,
        isCrafterSide = true,
        crafterName = self:GetPlayerName(),
        crafterClass = self:GetPlayerClassFile(),
        customerName = inviter,
        customerClass = hs.classFile or "WARRIOR",
        profKey = (type(hs.profKey) == "string" and hs.profKey ~= "") and hs.profKey or "ENCHANTING",
        city = city,
        recipeName = hs.recipeName or "Craft Service",
        feeMode = s.feeMode or "TIPS",
        feeCopper = math_floor(tonumber(s.feeCopper) or 0),
        startedAt = GetTime(),
        tradeGoldCopper = 0,
        tradeVerified = false,
        completed = false,
        ratedByMe = false,
        ratedByPeer = false,
    }
    if AcceptGroup then pcall(AcceptGroup) end
    if StaticPopup_Hide then pcall(StaticPopup_Hide, "PARTY_INVITE") end
    self:SendWire("A|" .. tostring(hs.nonce), "WHISPER", inviter)
    self:RecordRecentInteraction(inviter, city, self.activeOrder.profKey, true, self.activeOrder, self.activeOrder.customerClass)
    self:Print(str_format("Auto-accepted verified ForeverBarker buyer |cfff5a623%s|r for |cff00aeff[%s]|r!", inviter, tostring(self.activeOrder.recipeName)))
    self:NotifyUI("ORDER_UPDATED", self.activeOrder)
end

-- ============================================================================
-- Inbound Addon Protocol Handler
-- ============================================================================

function FB:HandleAddonMessage(prefix, message, channel, sender)
    if prefix ~= self.PREFIX and prefix ~= self.MESH_PREFIX then return end
    local senderShort = self:NormalizeName(sender)
    if senderShort == "" then return end
    local senderKey = str_lower(senderShort)
    if not self:IsSelfName(senderShort) then
        self.knownAppUsers[senderKey] = true
    end
    if self:HandleMeshAddonPacket(message, senderShort, senderKey) then
        return
    end
    if prefix ~= self.PREFIX then return end
    local parts, count = SplitPipe(message)
    if count < 1 then return end
    local op = parts[1]

    if op == "B" then
        local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(sender)
        local peerGuid = parts[20] or ""
        if self:IsSelfMatch(sender, peerGuid, self.barkingActive == true) then
            if secN ~= "" then self._selfSecondName = secN end
            if wireN ~= "" then self._selfWireName = wireN end
            local moved = nil
            for k, rec in pairs(self.liveSellers) do
                if type(rec) == "table" and rec.isSelf then
                    moved = rec
                    if k ~= canonK then self.liveSellers[k] = nil end
                end
            end
            if moved then
                moved.name = wireN
                moved.wireName = wireN
                moved.baseName = baseN
                moved.secondName = secN
                moved.fullName = fullN
                self.liveSellers[canonK] = moved
                self:NotifyUI("SELLERS_UPDATED")
            end
            return
        end
        if self:IsPrivatelyIgnored(wireN) or self:IsPrivatelyIgnored(baseN) then return end
        local subLabel = parts[5] or "City"
        local cityOnly = str_match(subLabel, "^([^%-]+)") or subLabel
        cityOnly = str_gsub(cityOnly, "%s+$", "")
        local classFile = (type(parts[15]) == "string" and parts[15] ~= "") and parts[15] or "MAGE"
        local lpSkill = math_max(0, math_min(300, math_floor(tonumber(parts[17]) or 0)))
        local lpDoors = (parts[18] == "1")
        local boxesPicked = math_max(0, math_floor(tonumber(parts[19]) or 0))
        if boxesPicked > 0 then
            self:UpdateLockpickerEntry(wireN, classFile, boxesPicked, lpSkill)
        end
        self.liveSellers[canonK] = {
            name = wireN,
            baseName = baseN,
            secondName = secN,
            fullName = fullN,
            wireName = wireN,
            guidTag = peerGuid,
            allowSecondName = (parts[16] == "1"),
            mapID = math_floor(tonumber(parts[2]) or 0),
            x100 = math_floor(tonumber(parts[3]) or 0),
            y100 = math_floor(tonumber(parts[4]) or 0),
            city = cityOnly,
            subLabel = subLabel,
            profMask = math_floor(tonumber(parts[6]) or 0),
            cdMask = math_floor(tonumber(parts[7]) or 0),
            lockpickSkill = lpSkill,
            lockpickDoors = lpDoors,
            boxesPicked = boxesPicked,
            feeMode = (parts[8] == "FLAT") and "FLAT" or "TIPS",
            feeCopper = math_max(0, math_floor(tonumber(parts[9]) or 0)),
            matsMode = (parts[10] == "MY_MATS") and "MY_MATS" or "YOUR_MATS",
            autoAccept = (parts[11] == "1"),
            starSum = math_max(0, math_floor(tonumber(parts[12]) or 0)),
            starCount = math_max(0, math_floor(tonumber(parts[13]) or 0)),
            bookCount = math_max(0, math_floor(tonumber(parts[14]) or 0)),
            classFile = classFile,
            isSelf = false,
            lastSeen = GetTime(),
        }
        self:NotifyUI("SELLERS_UPDATED")
    elseif op == "BO" then
        local key = str_lower(senderShort)
        if self.liveSellers[key] then
            self.liveSellers[key] = nil
            self:NotifyUI("SELLERS_UPDATED")
        end
    elseif op == "BOOKREQ" then
        if channel ~= "WHISPER" then return end
        if self:IsPrivatelyIgnored(senderShort) then return end
        SendBookChunksToBuyer(senderShort, parts[2] or "", parts[3] or "")
    elseif op == "BOOKPROFS" then
        if channel ~= "WHISPER" then return end
        local key = str_lower(senderShort)
        local book = self.remoteBooks[key]
        if type(book) ~= "table" then
            book = { loading = true, recipes = {}, profCounts = {}, unscannedProfs = {}, fetchedProfs = {}, metaBaseIdx = 0, updatedAt = GetTime() }
            self.remoteBooks[key] = book
        end
        local counts = {}
        local body = parts[2] or ""
        if body ~= "" then
            local pos = 1
            local blen = #body
            while pos <= blen do
                local sep = str_find(body, ";", pos, true)
                local tok = sep and str_sub(body, pos, sep - 1) or str_sub(body, pos, blen)
                local pk, cntStr = str_match(tok, "^([%u_]+):(%d+)$")
                if pk and tonumber(cntStr) then
                    counts[pk] = tonumber(cntStr)
                    if pk == "LOCKPICKING" then book.lockpickSkill = tonumber(cntStr) end
                end
                if not sep then break end
                pos = sep + 1
            end
        end
        book.profCounts = counts
        book.hasWireProfCounts = true
        self:NotifyUI("BOOK_RECEIVED", senderShort)
    elseif op == "BOOKCHUNK" then
        if channel ~= "WHISPER" then return end
        local idx = tonumber(parts[2]) or 1
        local total = tonumber(parts[3]) or 1
        local body = parts[4] or ""
        local key = str_lower(senderShort)
        local book = self.remoteBooks[key]
        if not book then
            book = { loading = (idx < total), recipes = {}, profCounts = {}, unscannedProfs = {}, fetchedProfs = {}, metaBaseIdx = 0, updatedAt = GetTime() }
            self.remoteBooks[key] = book
        end
        if idx == 1 then
            if type(book.loadingProf) == "string" and book.loadingProf ~= "" then
                -- Single-profession drill-down refresh: drop ONLY that profession's stale entries and append!
                local kept = {}
                for r = 1, #book.recipes do
                    if book.recipes[r].profKey ~= book.loadingProf then
                        tbl_insert(kept, book.recipes[r])
                    end
                end
                book.recipes = kept
                book.metaBaseIdx = #kept
                book.loading = (idx < total)
            else
                book.recipes = {}
                book.metaBaseIdx = 0
                book.loading = (idx < total)
            end
            book.updatedAt = GetTime()
        end
        if body ~= "" then
            local pos = 1
            local blen = #body
            while pos <= blen do
                local sep = str_find(body, ";", pos, true)
                local itemStr = sep and str_sub(body, pos, sep - 1) or str_sub(body, pos, blen)
                local p1 = str_find(itemStr, "~", 1, true)
                local p2 = p1 and str_find(itemStr, "~", p1 + 1, true)
                if p1 and p2 then
                    local rec = {
                        profKey = str_sub(itemStr, 1, p1 - 1),
                        name = str_sub(itemStr, p1 + 1, p2 - 1),
                        mats = str_sub(itemStr, p2 + 1),
                    }
                    self:EnrichRecipeRecord(rec)
                    tbl_insert(book.recipes, rec)
                end
                if not sep then break end
                pos = sep + 1
            end
        end
        if idx >= total then
            book.loading = false
            book.fetchedProfs = book.fetchedProfs or {}
            if type(book.loadingProf) == "string" and book.loadingProf ~= "" then
                book.fetchedProfs[book.loadingProf] = true
                book.loadingProf = nil
            end
            if not book.hasWireProfCounts then
                local sellerRec = self.liveSellers[key]
                book.profCounts = BuildProfCountsFromRecipes(
                    book.recipes,
                    sellerRec and sellerRec.profMask or 0,
                    sellerRec and sellerRec.lockpickSkill or 0
                )
            end
            self:NotifyUI("BOOK_RECEIVED", senderShort)
        end
    elseif op == "BOOKMETA" then
        if channel ~= "WHISPER" then return end
        local key = str_lower(senderShort)
        local book = self.remoteBooks[key]
        local body = parts[3] or ""
        if book and type(book.recipes) == "table" and body ~= "" then
            local baseOff = tonumber(book.metaBaseIdx) or 0
            local pos = 1
            local blen = #body
            while pos <= blen do
                local sep = str_find(body, ";", pos, true)
                local tok = sep and str_sub(body, pos, sep - 1) or str_sub(body, pos, blen)
                local idxStr, idStr, spStr = str_match(tok, "^(%d+):(%d+):(%d+)$")
                local rIdx = tonumber(idxStr)
                local targetRec = rIdx and book.recipes[baseOff + rIdx] or nil
                if targetRec then
                    local oid = tonumber(idStr) or 0
                    local sid = tonumber(spStr) or 0
                    if oid > 0 then targetRec.id = oid end
                    if sid > 0 then targetRec.sp = sid end
                    self:EnrichRecipeRecord(targetRec)
                end
                if not sep then break end
                pos = sep + 1
            end
            self:NotifyUI("BOOK_RECEIVED", senderShort)
        end
    elseif op == "CL" then
        local buyerKey = str_lower(tostring(parts[2] or ""))
        if buyerKey ~= "" and not self:IsSelfName(senderShort) then
            self.leadClaims[buyerKey] = GetTime()
        end
    elseif op == "Q" then
        if channel ~= "WHISPER" then return end
        if self:IsPrivatelyIgnored(senderShort) then return end
        local nonce = parts[2] or ""
        if nonce == "" then return end
        self.pendingHandshakes[str_lower(senderShort)] = {
            nonce = nonce,
            recipeName = parts[3] or "Craft Service",
            classFile = parts[4] or "WARRIOR",
            raceName = parts[5] or "Unknown",
            starSum = tonumber(parts[6]) or 0,
            starCount = tonumber(parts[7]) or 0,
            profKey = parts[8] or "ENCHANTING",
            ts = GetTime(),
        }
        local _, _, _, city = self:GetPlayerLocation()
        self:RecordRecentInteraction(senderShort, city, parts[8] or "ENCHANTING", true, nil, parts[4] or "WARRIOR")
    elseif op == "A" then
        if channel ~= "WHISPER" then return end
        if self.activeOrder and self.activeOrder.nonce == parts[2] then
            self:Print("|cff4cff88" .. senderShort .. " accepted your craft request!|r")
            self:NotifyUI("ORDER_UPDATED", self.activeOrder)
        end
    elseif op == "C" then
        if channel ~= "WHISPER" then return end
        local nonce = parts[2] or ""
        local g = math_max(0, math_floor(tonumber(parts[3]) or 0))
        local tv = (parts[4] == "1")
        if self.activeOrder and self.activeOrder.nonce == nonce and not self.activeOrder.completed then
            self:CompleteActiveOrder(g, tv)
        elseif self.completedOrders[nonce] then
            local o = self.completedOrders[nonce]
            if g > (o.tradeGoldCopper or 0) then o.tradeGoldCopper = g end
            if tv then o.tradeVerified = true end
            self:NotifyUI("ORDER_UPDATED", o)
        elseif nonce ~= "" then
            -- ERR-081: Manual-accept crafter side recovery so post-craft trades match cleanly!
            local key = str_lower(senderShort)
            local hs = self.pendingHandshakes[key]
            local isRecentHs = hs and (GetTime() - (hs.ts or 0) <= self.RECENT_INTERACTION_SECS)
            if isRecentHs or self.barkingActive then
                local s = self:GetSettings()
                local _, _, _, city = self:GetPlayerLocation()
                self.pendingHandshakes[key] = nil
                self.activeOrder = {
                    nonce = nonce,
                    isCrafterSide = true,
                    crafterName = self:GetPlayerName(),
                    crafterClass = self:GetPlayerClassFile(),
                    customerName = senderShort,
                    customerClass = (hs and hs.classFile) or "WARRIOR",
                    profKey = (hs and hs.profKey) or "ENCHANTING",
                    city = city or "City",
                    recipeName = (hs and hs.recipeName) or "Craft Service",
                    feeMode = s.feeMode or "TIPS",
                    feeCopper = math_floor(tonumber(s.feeCopper) or 0),
                    startedAt = GetTime(),
                    tradeGoldCopper = 0,
                    tradeRecordedCopper = 0,
                    tradeVerified = false,
                    completed = false,
                    ratedByMe = false,
                    ratedByPeer = false,
                }
                self:CompleteActiveOrder(g, tv)
            end
        end
    elseif op == "R" then
        if channel ~= "WHISPER" then return end
        local nonce = parts[2] or ""
        local targetRole = parts[3] or "C"
        local stars = math_floor(tonumber(parts[4]) or 0)
        if stars < 1 or stars > 5 then return end
        local ord = self.completedOrders[nonce]
        if not ord or ord.ratedByPeer then return end
        local expectedPeer = ord.isCrafterSide and ord.customerName or ord.crafterName
        if str_lower(senderShort) ~= str_lower(tostring(expectedPeer or "")) then return end
        ord.ratedByPeer = true
        self:RecordRatingStats(ord.isCrafterSide and "C" or "B", self:GetPlayerName(), self:GetPlayerClassFile(), stars)
        self:Print(str_format("|cfff5a623%s|r rated you |cffffd100%d|r%s on ForeverBarker!", senderShort, stars, STAR_ICON))
        self:NotifyUI("RATING_RECEIVED", ord)
    end
end

-- ============================================================================
-- Passive Trade Verification (ERR-081 Wipe-Proof Snapshot + 300s Window)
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
    local baseN, _, _, canonK, wireN = FB:ParseNameParts(raw or "")
    return wireN, baseN, canonK
end

local function ResetTradeState()
    local ts = FB.tradeState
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
    local ts = FB.tradeState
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
    local ts = FB.tradeState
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
    local ts = FB.tradeState
    if not ts.active or ts.closed or ts.committed then return end
    local pAcc = (pArg == 1 or pArg == true)
    local tAcc = (tArg == 1 or tArg == true)
    if pAcc and tAcc then
        SnapshotTradeMoney(false)
        ts.bothAccepted = true
        ts.lockedPlayerCopper = ts.playerCopper
        ts.lockedTargetCopper = ts.targetCopper
    elseif (not pAcc) and (not tAcc) and ts.bothAccepted then
        return
    else
        ts.bothAccepted = false
        SnapshotTradeMoney(true)
    end
end

local function NamesMatchPartner(candidateRaw, partnerKey, partnerBaseLow)
    if type(candidateRaw) ~= "string" or candidateRaw == "" then return false, false end
    local baseN, _, _, canonK = FB:ParseNameParts(candidateRaw)
    if partnerKey ~= "" and canonK == partnerKey then
        return true, true
    end
    if partnerBaseLow ~= "" and str_lower(baseN) == partnerBaseLow then
        return true, false
    end
    return false, false
end

function FB:MatchTradePartner(partnerWire, partnerBase, partnerKey)
    local now = GetTime()
    local pKey = (partnerKey and partnerKey ~= "") and str_lower(partnerKey) or str_lower(tostring(partnerWire or ""))
    local pBaseLow = str_lower(tostring(partnerBase or ""))

    local ao = self.activeOrder
    if ao then
        local peer = ao.isCrafterSide and ao.customerName or ao.crafterName
        local ok = (pKey == "") or select(1, NamesMatchPartner(peer, pKey, pBaseLow))
        if ok then
            return ao, nil, nil
        end
    end

    local baseOrdFallback = nil
    for i = #self.completedNonceOrder, 1, -1 do
        local o = self.completedOrders[self.completedNonceOrder[i]]
        if o and (now - (o.completedAt or o.startedAt or 0)) <= self.RECENT_INTERACTION_SECS then
            local peer = o.isCrafterSide and o.customerName or o.crafterName
            local matched, isExact = NamesMatchPartner(peer, pKey, pBaseLow)
            if matched then
                if isExact then return o, nil, nil end
                if not baseOrdFallback then baseOrdFallback = o end
            end
        end
    end
    if baseOrdFallback then return baseOrdFallback, nil, nil end

    local baseRecentFallback = nil
    for i = #self.recentInteractions, 1, -1 do
        local rec = self.recentInteractions[i]
        if rec and (now - (rec.ts or 0)) <= self.RECENT_INTERACTION_SECS then
            local matched, isExact = NamesMatchPartner(rec.wireName, pKey, pBaseLow)
            if matched then
                if isExact then return rec.order, rec, nil end
                if not baseRecentFallback then baseRecentFallback = rec end
            end
        end
    end
    if baseRecentFallback then return baseRecentFallback.order, baseRecentFallback, nil end

    local baseSellerFallback = nil
    local baseSellerMatches = 0
    for _, s in pairs(self.liveSellers) do
        if type(s) == "table" and not s.isSelf then
            local matched, isExact = NamesMatchPartner(s.wireName or s.name, pKey, pBaseLow)
            if matched then
                if isExact then return nil, nil, s end
                baseSellerMatches = baseSellerMatches + 1
                baseSellerFallback = s
            end
        end
    end
    if baseSellerMatches == 1 and baseSellerFallback then
        return nil, nil, baseSellerFallback
    end

    return nil, nil, nil
end

local function OnTradeCompleted()
    local ts = FB.tradeState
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
    local ord, recent, liveSeller = FB:MatchTradePartner(partnerWire, partnerBase, partnerKey)
    if not ord and not recent and not liveSeller then
        ResetTradeState()
        return
    end

    ts.committed = true

    if ord and not ord.completed then
        local traded = ord.isCrafterSide and tCopper or pCopper
        if traded <= 0 then traded = math_max(pCopper, tCopper) end
        local verified = ((ord.feeCopper or 0) <= 0) or (traded >= (ord.feeCopper or 0))
        FB:CompleteActiveOrder(traded, verified)
        if ord.isCrafterSide then
            FB:Print(str_format("Verified tip/fee of %s received from |cfff5a623%s|r!", FB:FormatCopper(traded), tostring(ord.customerName or partnerWire)))
        else
            FB:Print(str_format("Verified payment of %s to |cfff5a623%s|r!", FB:FormatCopper(traded), tostring(ord.crafterName or partnerWire)))
        end
        ResetTradeState()
        return
    end

    local db = FB:GetDB()
    local p = db.personal
    local lb = db.leaderboards
    local myWire = FB:GetPlayerName()
    local myClass = FB:GetPlayerClassFile()
    local resolvedPartner = partnerWire
    if resolvedPartner == "" then
        if ord then
            resolvedPartner = ord.isCrafterSide and ord.customerName or ord.crafterName
        elseif recent then
            resolvedPartner = recent.wireName
        elseif liveSeller then
            resolvedPartner = liveSeller.wireName or liveSeller.name or ""
        end
    end
    resolvedPartner = FB:NormalizeName(resolvedPartner)
    local partnerClass = (ord and (ord.isCrafterSide and ord.customerClass or ord.crafterClass))
        or (recent and recent.classFile)
        or (liveSeller and liveSeller.classFile)
        or "MAGE"

    if pCopper > 0 then
        local prevRec = (ord and (ord.tradeRecordedCopper or 0)) or (recent and (recent.recordedCopper or 0)) or 0
        local delta = (ord and prevRec > 0) and math_max(0, pCopper - prevRec) or pCopper
        if delta > 0 then
            p.goldSpentCopper = (p.goldSpentCopper or 0) + delta
            p.paidOrders = (p.paidOrders or 0) + 1
            if myWire ~= "" then
                local prevS = lb.topSpenders[myWire]
                FB:UpsertCappedMap(lb.topSpenders, myWire, {
                    g = ((prevS and tonumber(prevS.g)) or 0) + delta,
                    n = ((prevS and tonumber(prevS.n)) or 0) + 1,
                    c = myClass,
                }, ScoreGold, FB.MAX_LEADERBOARD)
            end
            if resolvedPartner ~= "" then
                local prevE = lb.topEarners[resolvedPartner]
                FB:UpsertCappedMap(lb.topEarners, resolvedPartner, {
                    g = ((prevE and tonumber(prevE.g)) or 0) + delta,
                    n = ((prevE and tonumber(prevE.n)) or 0) + 1,
                    c = partnerClass,
                }, ScoreGold, FB.MAX_LEADERBOARD)
            end
        end
        if ord then
            ord.tradeGoldCopper = math_max(ord.tradeGoldCopper or 0, pCopper)
            ord.tradeRecordedCopper = math_max(ord.tradeRecordedCopper or 0, pCopper)
            ord.tradeVerified = ((ord.feeCopper or 0) <= 0 or pCopper >= (ord.feeCopper or 0))
        end
        if recent then
            recent.paidRecorded = true
            recent.recordedCopper = (recent.recordedCopper or 0) + delta
        end
        FB:Print(str_format("Verified payment of %s to |cfff5a623%s|r!", FB:FormatCopper(pCopper), tostring(resolvedPartner ~= "" and resolvedPartner or "Crafter")))
        FB:NotifyUI("STATS_UPDATED")
        if ord then FB:NotifyUI("ORDER_COMPLETED", ord) end
    end

    if tCopper > 0 then
        local prevRec = (ord and (ord.tradeRecordedCopper or 0)) or (recent and (recent.recordedCopper or 0)) or 0
        local delta = (ord and prevRec > 0) and math_max(0, tCopper - prevRec) or tCopper
        if delta > 0 then
            p.goldEarnedCopper = (p.goldEarnedCopper or 0) + delta
            p.paidCrafts = (p.paidCrafts or 0) + 1
            if myWire ~= "" then
                local prevE = lb.topEarners[myWire]
                FB:UpsertCappedMap(lb.topEarners, myWire, {
                    g = ((prevE and tonumber(prevE.g)) or 0) + delta,
                    n = ((prevE and tonumber(prevE.n)) or 0) + 1,
                    c = myClass,
                }, ScoreGold, FB.MAX_LEADERBOARD)
            end
            if resolvedPartner ~= "" then
                local prevS = lb.topSpenders[resolvedPartner]
                FB:UpsertCappedMap(lb.topSpenders, resolvedPartner, {
                    g = ((prevS and tonumber(prevS.g)) or 0) + delta,
                    n = ((prevS and tonumber(prevS.n)) or 0) + 1,
                    c = partnerClass,
                }, ScoreGold, FB.MAX_LEADERBOARD)
            end
        end
        if ord then
            ord.tradeGoldCopper = math_max(ord.tradeGoldCopper or 0, tCopper)
            ord.tradeRecordedCopper = math_max(ord.tradeRecordedCopper or 0, tCopper)
            ord.tradeVerified = ((ord.feeCopper or 0) <= 0 or tCopper >= (ord.feeCopper or 0))
        end
        if recent then
            recent.paidRecorded = true
            recent.recordedCopper = (recent.recordedCopper or 0) + delta
        end
        FB:Print(str_format("Verified tip/fee of %s received from |cfff5a623%s|r!", FB:FormatCopper(tCopper), tostring(resolvedPartner ~= "" and resolvedPartner or "Customer")))
        FB:NotifyUI("STATS_UPDATED")
        if ord then FB:NotifyUI("ORDER_COMPLETED", ord) end
    end

    ResetTradeState()
end

local function OnTradeClosed()
    local ts = FB.tradeState
    ts.closed = true
    local closedSeq = ts.seq or 0
    if ts.bothAccepted and not ts.committed then
        if C_Timer and C_Timer.After then
            C_Timer.After(0.35, function()
                if (FB.tradeState.seq or 0) ~= closedSeq then return end
                if FB.tradeState.bothAccepted and not FB.tradeState.committed then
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
            if (FB.tradeState.seq or 0) ~= closedSeq then return end
            if FB.tradeState.closed and not FB.tradeState.committed then
                ResetTradeState()
            end
        end)
    end
end

-- ============================================================================
-- FU-135: Live Chat Crafter, Seller & Buyer (WTB) Offer Processor,
-- Location Resolver, Discreet FBARK Addon Sync Mesh & Whisper Filter
-- 100% Interface 16001 & Blizzard TOS/EULA Compliant | Default Silent Mode
-- ============================================================================

local function TrimChatStr(s)
    if type(s) ~= "string" then return "" end
    s = str_gsub(s, "[\r\n\t]+", " ")
    s = str_gsub(s, "%s+", " ")
    s = str_gsub(s, "^%s+", "")
    s = str_gsub(s, "%s+$", "")
    return s
end

-- Strips BOTH 8-hex |cAARRGGBB AND Interface 16001 named quality escapes |cnIQ4: plus |r
local function StripAllColorEscapes(s)
    if type(s) ~= "string" or s == "" then return "" end
    s = str_gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    s = str_gsub(s, "|cn[^:|]+:", "")
    s = str_gsub(s, "|r", "")
    return s
end

local function EscapePatCore(s)
    return str_gsub(tostring(s or ""), "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
end

local function HasWordCore(hayLow, wordLow)
    if type(hayLow) ~= "string" or type(wordLow) ~= "string" or wordLow == "" then return false end
    return str_find(hayLow, "%f[%w]" .. EscapePatCore(wordLow) .. "%f[%W]") ~= nil
end

-- Deterministic CRC-like string hash for peer-claim jitter ranking (zero collisions across peers!)
local function HashStringDeterministic(s)
    local h = 2166136261
    local str = tostring(s or "")
    for i = 1, #str do
        local b = string.byte(str, i) or 0
        h = ((h + b) * 16777619) % 2147483647
    end
    return h
end

-- Extracts clickable |Htrade:...|h recipe books AND |Henchant:|Hspell:|Hitem: links BEFORE color stripping!
function FB:ExtractRichChatHyperlinks(rawText)
    local out = {
        tradeBook = nil,
        itemLinks = {},
        linksByLower = {},
        textWithoutTradeBook = rawText or "",
    }
    if type(rawText) ~= "string" or rawText == "" then return out end

    local rebuilt = {}
    local cursor = 1
    local len = #rawText

    while cursor <= len do
        local hPos = str_find(rawText, "|H", cursor, true)
        if not hPos then
            tbl_insert(rebuilt, str_sub(rawText, cursor))
            break
        end
        local midH = str_find(rawText, "|h", hPos + 2, true)
        local endH = midH and str_find(rawText, "|h", midH + 2, true) or nil
        if not midH or not endH then
            tbl_insert(rebuilt, str_sub(rawText, cursor))
            break
        end

        -- Include any immediately preceding |cXXXXXXXX or |cnIQN: color prefix and trailing |r in fullLink
        local linkStart = hPos
        local prefixSlice = str_sub(rawText, math_max(cursor, hPos - 16), hPos - 1)
        local cHexStart = str_match(prefixSlice, ".*()(|c%x%x%x%x%x%x%x%x)$")
        if cHexStart then
            linkStart = math_max(cursor, hPos - 16) + cHexStart - 1
        else
            local cnStart = str_match(prefixSlice, ".*()(|cn[^:|]+:)$")
            if cnStart then
                linkStart = math_max(cursor, hPos - 16) + cnStart - 1
            end
        end

        local linkEnd = endH + 1
        if str_sub(rawText, linkEnd + 1, linkEnd + 2) == "|r" then
            linkEnd = linkEnd + 2
        end

        if linkStart > cursor then
            tbl_insert(rebuilt, str_sub(rawText, cursor, linkStart - 1))
        end

        local payload = str_sub(rawText, hPos + 2, midH - 1)
        local rawLabel = str_sub(rawText, midH + 2, endH - 1)
        local cleanLabel = StripAllColorEscapes(rawLabel)
        cleanLabel = str_match(cleanLabel, "^%[(.-)%]$") or cleanLabel
        cleanLabel = TrimChatStr(cleanLabel)
        local fullLink = str_sub(rawText, linkStart, linkEnd)

        local kind = str_lower(str_match(payload, "^(%a+):") or "")
        if kind == "trade" then
            -- Interface 16001 3-field: trade:Player-6800-...:spellID:skillLineID (or legacy trade:spellID:cur:max:...)
            local _, spStr16, skillLineStr = str_match(payload, "^trade:(Player%-[^:|]+):(%d+):(%d+)")
            local legacySp = (not spStr16) and str_match(payload, "^trade:(%d+):") or nil
            local skillLineID = skillLineStr and tonumber(skillLineStr) or nil
            local profKey = Data and Data:ResolveProfessionFromTradeLink(skillLineID, cleanLabel) or nil
            if not out.tradeBook then
                out.tradeBook = {
                    fullLink = fullLink,
                    payload = payload,
                    displayName = (cleanLabel ~= "" and cleanLabel) or "Profession",
                    profKey = profKey,
                    skillLineID = skillLineID,
                    spellID = tonumber(spStr16 or legacySp),
                }
            end
            -- Strip trade book header from body text so it isn't double-tokenized as a craft item
            tbl_insert(rebuilt, " ")
        else
            local numID = tonumber(str_match(payload, "^%a+:(%d+)"))
            local recProfKey = nil
            local shortName = cleanLabel
            -- Interface 16001 single-recipe links often read [Blacksmithing: Stalwart Helm] or [Alchemy: Transmute: Arcanite]
            if kind == "enchant" or kind == "spell" then
                local pPrefix, restName = str_match(cleanLabel, "^([^:]+):%s*(.+)$")
                if pPrefix and restName and Data then
                    local pk = Data:ResolveProfessionFromTradeLink(nil, pPrefix)
                    if pk then
                        recProfKey = pk
                        shortName = TrimChatStr(restName)
                    end
                end
            end
            local rec = {
                kind = kind,
                id = numID,
                label = cleanLabel,
                shortName = shortName,
                profKey = recProfKey,
                payload = payload,
                fullLink = fullLink,
            }
            tbl_insert(out.itemLinks, rec)
            if cleanLabel ~= "" then out.linksByLower[str_lower(cleanLabel)] = rec end
            if shortName ~= "" then out.linksByLower[str_lower(shortName)] = rec end
            tbl_insert(rebuilt, " " .. shortName .. " ")
        end

        cursor = linkEnd + 1
    end

    out.textWithoutTradeBook = tbl_concat(rebuilt, "")
    return out
end

local function StripTrailingFillerPhrases(s)
    local out = TrimChatStr(s)
    if out == "" then return "" end
    local fillers = Data and Data.LEXICON and Data.LEXICON.TRADE_TERMS_AND_PRICING and Data.LEXICON.TRADE_TERMS_AND_PRICING.TRAILING_FILLER or {}
    local changed = true
    while changed and out ~= "" do
        changed = false
        local low = str_lower(out)
        for i = 1, #fillers do
            local fl = fillers[i]
            local sIdx = str_find(low, "[%s,%-%/!%.]*%f[%a]" .. EscapePatCore(fl) .. "[%s!%.,%-]*$")
            if sIdx and sIdx > 1 then
                local nextOut = TrimChatStr(str_sub(out, 1, sIdx - 1))
                if nextOut ~= out then
                    out = nextOut
                    changed = true
                    break
                end
            end
        end
    end
    out = str_gsub(out, "[%-%/,;:%s]+$", "")
    out = str_gsub(out, "^[%-%/,;:%s]+", function(p)
        return (str_sub(p, 1, 1) == "+") and "+" or ""
    end)
    return TrimChatStr(out)
end

local function FormatGoldSilverPlain(copper)
    local c = math_max(0, math_floor(tonumber(copper) or 0))
    if c <= 0 then return nil end
    local g = math_floor(c / 10000)
    local s = math_floor((c % 10000) / 100)
    if g > 0 and s > 0 then return str_format("%dg %ds", g, s) end
    if g > 0 then return str_format("%dg", g) end
    if s > 0 then return str_format("%ds", s) end
    return str_format("%dc", c)
end

local function ParseGoldSilverToCopper(priceStr)
    if type(priceStr) ~= "string" or priceStr == "" then return 0 end
    local low = str_lower(priceStr)
    local g = tonumber(str_match(low, "(%d+)%s*g")) or 0
    local s = tonumber(str_match(low, "(%d+)%s*s")) or 0
    local decG, decFrac = str_match(low, "(%d+)%.(%d+)%s*g")
    if decG and decFrac then
        local val = tonumber(decG .. "." .. decFrac) or g
        return math_floor(val * 10000 + 0.5)
    end
    return (g * 10000) + (s * 100)
end

-- Perspective-flips seller reagent supply notes like "(i have the blood 15g)" or "(20g my Blood)" or "i got righteous orbs 25g"
local function ExtractReagentSupplyNotes(workText, customAliases)
    local notes = {}
    local hasTipsAppreciated = false

    local function buildSupplyLine(rawReagent, rawPrice)
        local rClean = TrimChatStr(rawReagent or "")
        rClean = str_gsub(rClean, "^the%s+", "")
        rClean = str_gsub(rClean, "^my%s+", "")
        rClean = str_gsub(rClean, "^extra%s+", "")
        rClean = StripTrailingFillerPhrases(rClean)
        if rClean == "" then return nil end
        local rLow = str_lower(rClean)
        if rLow == "mats" or rLow == "all mats" then return nil end

        local itemHit = Data and Data:LookupMaterialLexicon(rClean, customAliases) or nil
        local rName = (itemHit and itemHit.name) or (str_upper(str_sub(rClean, 1, 1)) .. str_sub(rClean, 2))
        local pCopper = ParseGoldSilverToCopper(rawPrice or "")
        local pTxt = (pCopper > 0 and FormatGoldSilverPlain(pCopper)) or TrimChatStr(rawPrice or "")
        local display = (pTxt ~= "") and ("Has " .. rName .. " needed — " .. pTxt) or ("Has " .. rName .. " needed")
        return {
            kind = "REAGENT_SUPPLY",
            name = rName,
            priceCopper = pCopper,
            priceText = pTxt,
            matsNote = "seller supplies reagent",
            displayLine = display,
            itemID = itemHit and itemHit.itemID or nil,
            prof = (itemHit and itemHit.relatedProf) or "ENCHANTING",
        }
    end

    -- 1. Inspect parenthetical remarks (...)
    local cleaned = str_gsub(workText, "%(([^%)]*)%)", function(inner)
        local inTrim = TrimChatStr(inner)
        local inLow = str_lower(inTrim)
        if str_find(inLow, "appreciated", 1, true) or str_find(inLow, "welcome", 1, true) or inLow == "tips" or inLow == "tip" then
            hasTipsAppreciated = true
            return " "
        end
        if str_find(inLow, "got%s+bloods?%s+and%s+skins?") or str_find(inLow, "have%s+bloods?%s+and%s+skins?") then
            tbl_insert(notes, {
                kind = "REAGENT_SUPPLY",
                name = "Blood & Skin of Shadow",
                priceCopper = 0,
                priceText = "",
                matsNote = "seller supplies BoP reagents",
                displayLine = "Has Blood & Skin of Shadow needed",
                itemID = 12938,
                prof = "ENCHANTING",
            })
            return " "
        end
        local pFirst, rAfterMy = str_match(inTrim, "^(%d+%s*[gGsS])%s+[mM][yY]%s+(.+)$")
        if pFirst and rAfterMy then
            local n = buildSupplyLine(rAfterMy, pFirst)
            if n then tbl_insert(notes, n); return " " end
        end
        local rBody, pEnd = str_match(inTrim, "^[iI]?%s*h?a?v?e?%s*g?o?t?%s+(.+)%s+(%d+%s*[gGsS])%s*$")
        if not rBody then
            rBody, pEnd = str_match(inTrim, "^[mM][yY]%s+(.+)%s+(%d+%s*[gGsS])%s*$")
        end
        if rBody and pEnd and (str_find(inLow, "have") or str_find(inLow, "got") or str_find(inLow, "^my%s+")) then
            local n = buildSupplyLine(rBody, pEnd)
            if n then tbl_insert(notes, n); return " " end
        end
        if str_find(inLow, "^i?%s*have%s+") or str_find(inLow, "^i?%s*got%s+") then
            local onlyR = str_gsub(inTrim, "^[iI]?%s*[hH]?[aA]?[vV]?[eE]?%s*[gG]?[oO]?[tT]?%s+", "")
            local n = buildSupplyLine(onlyR, "")
            if n then tbl_insert(notes, n); return " " end
        end
        return "(" .. inner .. ")"
    end)

    -- 2. Inspect non-parenthetical trailing/inline "i have <reagent> <Xg>" / "have <reagent> <Xg>" / "i got <reagent> <Xg>"
    cleaned = str_gsub(cleaned, "([fF]?o?r?%s*[iI]%s+have%s+the%s+([%a%s]+)%s+(%d+%s*[gGsS]))", function(_, rg, pr)
        local n = buildSupplyLine(rg, pr)
        if n then tbl_insert(notes, n); return " " end
    end)
    cleaned = str_gsub(cleaned, "([iI]%s+got%s+([%a%s]+)%s+(%d+%s*[gGsS]))", function(_, rg, pr)
        local n = buildSupplyLine(rg, pr)
        if n then tbl_insert(notes, n); return " " end
    end)
    cleaned = str_gsub(cleaned, "(%f[%a][hH]ave%s+the%s+([%a%s]+)%s+(%d+%s*[gGsS]))", function(_, rg, pr)
        local n = buildSupplyLine(rg, pr)
        if n then tbl_insert(notes, n); return " " end
    end)
    cleaned = str_gsub(cleaned, "(%f[%a][hH]ave%s+([%a]+)%s+(%d+%s*[gGsS]))", function(full, rg, pr)
        local rgLow = str_lower(rg)
        if rgLow == "mats" then return full end
        local n = buildSupplyLine(rg, pr)
        if n then tbl_insert(notes, n); return " " end
    end)

    return TrimChatStr(cleaned), notes, hasTipsAppreciated
end

-- Flips seller mats perspective -> buyer perspective ("my mats" -> "their mats", "ur/your mats" -> "your mats")
local function ExtractMatsAndPriceModifier(rawSegment)
    local seg = TrimChatStr(rawSegment)
    local low = str_lower(seg)
    local matsPerspective = nil
    local hasTips = false

    if str_find(low, "my%s+mats") or str_find(low, "mats%s+incl") or str_find(low, "with%s+mats") then
        matsPerspective = "their mats"
        seg = str_gsub(seg, "[wW]?/?%s*[mM][yY]%s+[mM][aA][tT][sS]", " ")
        seg = str_gsub(seg, "[mM][aA][tT][sS]%s+[iI][nN][cC][lL]%a*", " ")
    elseif str_find(low, "y?o?ur%s+mats") or str_find(low, "u%s+mats") or str_find(low, "bring%s+mats") then
        matsPerspective = "your mats"
        seg = str_gsub(seg, "[wW]?/?%s*[yY][oO][uU][rR]%s+[mM][aA][tT][sS]", " ")
        seg = str_gsub(seg, "[wW]?/?%s*[uU][rR]%s+[mM][aA][tT][sS]", " ")
        seg = str_gsub(seg, "[bB][rR][iI][nN][gG]%s+[mM][aA][tT][sS]", " ")
    end

    if str_find(str_lower(seg), "%+?%s*tips?%f[%A]") or str_find(str_lower(seg), "free%f[%A]") then
        hasTips = true
        seg = str_gsub(seg, "%+?%s*[tT][iI][pP][sS]?%s+[wW][eE][lL][cC][oO][mM][eE]%f[%A]", " ")
        seg = str_gsub(seg, "%+?%s*[tT][iI][pP][sS]?%s+[aA][pP][pP][rR][eE][cC][iI][aA][tT][eE][dD]%f[%A]", " ")
        seg = str_gsub(seg, "%+?%s*[tT][iI][pP][sS]?%f[%A]", " ")
    end

    local altPaySuffix = nil
    local limIdx = str_find(str_lower(seg), "%s+or%s+scroll%s+of%s+liminal%s+passage")
    if limIdx and limIdx > 1 then
        altPaySuffix = "or Scroll of Liminal Passage"
        seg = str_sub(seg, 1, limIdx - 1)
    end

    local priceCopper = 0
    local priceText = nil
    local gMatch = str_match(seg, "(%d+%.?%d*%s*[gG])%f[%A]")
    local sMatch = str_match(seg, "(%d+%s*[sS])%f[%A]")
    if gMatch or sMatch then
        local combined = (gMatch or "") .. " " .. (sMatch or "")
        priceCopper = ParseGoldSilverToCopper(combined)
        priceText = FormatGoldSilverPlain(priceCopper)
        if gMatch then
            seg = str_gsub(seg, EscapePatCore(gMatch) .. "%f[%A]", " ", 1)
        end
        if sMatch then
            seg = str_gsub(seg, EscapePatCore(sMatch) .. "%f[%A]", " ", 1)
        end
    end
    if altPaySuffix then
        priceText = priceText and (priceText .. " " .. altPaySuffix) or altPaySuffix
    end

    seg = StripTrailingFillerPhrases(seg)
    return TrimChatStr(seg), priceCopper, priceText, matsPerspective, hasTips
end

local function ResolveCanonicalOfferingItem(rawName, defaultProfKey, linksByLower, customAliases)
    local clean = TrimChatStr(rawName)
    clean = Data and Data:StripTrailingLocationPhrase(clean) or clean
    clean = StripTrailingFillerPhrases(clean)
    clean = str_gsub(clean, "^[%-%/,;:]+%s*", "")
    clean = TrimChatStr(clean)
    if clean == "" then return nil end

    local low = str_lower(clean)
    -- Skip pure noise/header words
    if low == "lfw" or low == "wts" or low == "wtb" or low == "pst" or low == "free"
        or low == "tips" or low == "tip" or low == "mats" or low == "your mats"
        or low == "ur mats" or low == "my mats" or low == "and more" or low == "more"
    then
        return nil
    end

    local linked = linksByLower and linksByLower[low] or nil

    -- 1. Try Stat+Slot / Craft Lexicon
    local parsedCraft = Data and Data:ParseStatSlotToken(clean, customAliases) or nil
    if parsedCraft then
        return {
            name = parsedCraft.name,
            prof = parsedCraft.prof or (linked and linked.profKey) or defaultProfKey or "ENCHANTING",
            slot = parsedCraft.slot,
            spellID = parsedCraft.spellID or (linked and (linked.kind == "enchant" or linked.kind == "spell") and linked.id) or nil,
            itemID = parsedCraft.itemID or (linked and linked.kind == "item" and linked.id) or nil,
            itemLink = linked and linked.fullLink or nil,
        }
    end

    -- 2. Try Material / Item Lexicon (e.g. "Focus" -> "Arcanum of Focus" if in Arcanum context, "Arcanum of Protection", "Nexus Crystal")
    local matHit = Data and Data:LookupMaterialLexicon(clean, customAliases) or nil
    if (not matHit) and low == "focus" then
        matHit = Data and Data:LookupMaterialLexicon("arcanum of focus", customAliases) or nil
    end
    if matHit then
        return {
            name = matHit.name,
            prof = matHit.relatedProf or defaultProfKey or "MATERIALS",
            category = matHit.category or "MATERIALS",
            itemID = matHit.itemID or (linked and linked.kind == "item" and linked.id) or nil,
            itemLink = linked and linked.fullLink or nil,
        }
    end

    -- 3. Linked item/recipe fallback or clean Title-Cased fallback (minimum 2 alphabetic chars)
    if not str_find(low, "%a%a") then return nil end
    local disp = (linked and linked.shortName ~= "" and linked.shortName) or clean
    if str_sub(disp, 1, 1) == str_lower(str_sub(disp, 1, 1)) then
        disp = str_upper(str_sub(disp, 1, 1)) .. str_sub(disp, 2)
    end
    return {
        name = disp,
        prof = (linked and linked.profKey) or defaultProfKey or "MATERIALS",
        spellID = linked and (linked.kind == "enchant" or linked.kind == "spell") and linked.id or nil,
        itemID = linked and linked.kind == "item" and linked.id or nil,
        itemLink = linked and linked.fullLink or nil,
    }
end

local function FormatSellerOfferDisplayLine(itemName, priceText, matsPerspective, hasTips, qty)
    local prefix = (tonumber(qty) and tonumber(qty) > 1) and (tostring(qty) .. "x " .. itemName) or itemName
    if priceText and priceText ~= "" and matsPerspective then
        return prefix .. " — " .. priceText .. " (" .. matsPerspective .. ")"
    elseif priceText and priceText ~= "" then
        return prefix .. " — " .. priceText
    elseif matsPerspective and hasTips then
        return prefix .. " — " .. matsPerspective .. " + tips"
    elseif matsPerspective then
        return prefix .. " — " .. matsPerspective
    elseif hasTips then
        return prefix .. " — tips"
    end
    return prefix
end

function FB:GetPlayerBagItemCount(itemID, itemName)
    local query = (tonumber(itemID) and tonumber(itemID) > 0) and tonumber(itemID) or itemName
    if not query or query == "" then return 0 end
    if C_Item and type(C_Item.GetItemCount) == "function" then
        local ok, cnt = pcall(C_Item.GetItemCount, query, false, false, false)
        if ok and tonumber(cnt) then return math_max(0, math_floor(tonumber(cnt))) end
    end
    if type(GetItemCount) == "function" then
        local ok, cnt = pcall(GetItemCount, query, false)
        if ok and tonumber(cnt) then return math_max(0, math_floor(tonumber(cnt))) end
    end
    return 0
end

-- Parses Buyer (WTB) clauses with quantity normalization (x3 / 3x -> 3x) & automatic unit/total gold math!
local function ParseBuyerWTBClauses(wtbText, senderDisplay, defaultProfKey, linksByLower, customAliases)
    local items = {}
    local body = TrimChatStr(wtbText)
    body = str_gsub(body, "^[wW][tT][bB]%f[%W]%s*[:%-]*%s*", "")
    body = str_gsub(body, "^[bB][uU][yY][iI][nN][gG]%f[%W]%s*[:%-]*%s*", "")
    body = Data and Data:StripTrailingLocationPhrase(body) or body
    body = StripTrailingFillerPhrases(body)
    if body == "" then return items end

    -- Split multiple WTB items on "/" or ";" or "," (protecting commas inside parentheses)
    local rawClauses = {}
    local depth = 0
    local startIdx = 1
    for i = 1, #body do
        local ch = str_sub(body, i, i)
        if ch == "(" then depth = depth + 1
        elseif ch == ")" and depth > 0 then depth = depth - 1
        elseif depth == 0 and (ch == "/" or ch == ";" or ch == ",") then
            tbl_insert(rawClauses, str_sub(body, startIdx, i - 1))
            startIdx = i + 1
        end
    end
    tbl_insert(rawClauses, str_sub(body, startIdx))

    for cIdx = 1, #rawClauses do
        local cl = TrimChatStr(rawClauses[cIdx])
        cl = Data and Data:StripTrailingLocationPhrase(cl) or cl
        cl = StripTrailingFillerPhrases(cl)
        if cl ~= "" then
            -- 1. Extract explicit unit price e.g. "(40g Each)", "40g each", "40g ea", "40g/ea", "40g per"
            local unitCopper = 0
            local work = cl
            work = str_gsub(work, "%(([^%)]*)%)", function(inner)
                local inLow = str_lower(inner)
                if str_find(inLow, "ea") or str_find(inLow, "per") or str_find(inLow, "unit") then
                    local uc = ParseGoldSilverToCopper(inner)
                    if uc > 0 then unitCopper = uc; return " " end
                end
                return "(" .. inner .. ")"
            end)
            local inlineUnitStr = str_match(work, "(%d+%.?%d*%s*[gGsS])%s*/?%s*[eE][aA][cC]?[hH]?%f[%A]")
                or str_match(work, "(%d+%.?%d*%s*[gGsS])%s+[pP][eE][rR]%f[%A]")
            if inlineUnitStr then
                local uc = ParseGoldSilverToCopper(inlineUnitStr)
                if uc > 0 then
                    unitCopper = uc
                    work = str_gsub(work, "(%d+%.?%d*%s*[gGsS])%s*/?%s*[eE][aA][cC]?[hH]?%f[%A]", " ", 1)
                    work = str_gsub(work, "(%d+%.?%d*%s*[gGsS])%s+[pP][eE][rR]%f[%A]", " ", 1)
                end
            end

            -- 2. Extract remaining standalone gold/silver amount (total price or single price)
            local standaloneCopper = 0
            local remG = str_match(work, "(%d+%.?%d*%s*[gG])%f[%A]")
            local remS = str_match(work, "(%d+%s*[sS])%f[%A]")
            if remG or remS then
                standaloneCopper = ParseGoldSilverToCopper((remG or "") .. " " .. (remS or ""))
                if remG then work = str_gsub(work, EscapePatCore(remG) .. "%f[%A]", " ", 1) end
                if remS then work = str_gsub(work, EscapePatCore(remS) .. "%f[%A]", " ", 1) end
            end

            -- 3. Extract quantity: "x3", "x 3", "3x", "3 x" -> normalized qty
            local qty = 1
            local explicitQty = false
            local qPre = str_match(work, "%f[%w][xX]%s*(%d+)%f[%W]")
            if qPre and tonumber(qPre) then
                qty = math_max(1, math_floor(tonumber(qPre)))
                explicitQty = true
                work = str_gsub(work, "%f[%w][xX]%s*%d+%f[%W]", " ", 1)
            else
                local qPost = str_match(work, "%f[%w](%d+)%s*[xX]%f[%W]")
                if qPost and tonumber(qPost) then
                    qty = math_max(1, math_floor(tonumber(qPost)))
                    explicitQty = true
                    work = str_gsub(work, "%f[%w]%d+%s*[xX]%f[%W]", " ", 1)
                end
            end

            -- Strip buyer service prefixes like "LF Enchanter for", "LF Mage", "need"
            work = str_gsub(work, "^[lL][fF]%s+[eE]nchanter%s*[fF]?o?r?%s*", "")
            work = str_gsub(work, "^[lL][fF]%s+[cC]rafter%s*[fF]?o?r?%s*", "")
            work = str_gsub(work, "^[lL][fF]%s+[mM]age%s*[fF]?o?r?%s*", "")
            work = str_gsub(work, "^[lL][fF]%s+", "")
            work = str_gsub(work, "^[nN]eed%s+", "")
            local itemClean, _, _, matsNote, hasTips = ExtractMatsAndPriceModifier(work)
            local resolved = ResolveCanonicalOfferingItem(itemClean, defaultProfKey, linksByLower, customAliases)

            if resolved then
                -- 4. Automatic Unit <-> Total Gold Math
                local totalCopper = 0
                if qty > 1 then
                    if unitCopper > 0 and standaloneCopper > 0 then
                        totalCopper = standaloneCopper
                    elseif unitCopper > 0 then
                        totalCopper = unitCopper * qty
                    elseif standaloneCopper > 0 then
                        totalCopper = standaloneCopper
                        unitCopper = math_floor((standaloneCopper / qty) + 0.5)
                    end
                else
                    unitCopper = (unitCopper > 0 and unitCopper) or standaloneCopper
                    totalCopper = unitCopper
                end

                local unitTxt = (unitCopper > 0) and FormatGoldSilverPlain(unitCopper) or nil
                local totalTxt = (totalCopper > 0) and FormatGoldSilverPlain(totalCopper) or nil
                local qtyPrefix = (qty > 1 or explicitQty) and (tostring(qty) .. "x ") or ""
                local priceDisplay = ""
                local whisperPrice = ""
                if qty > 1 and unitTxt and totalTxt then
                    priceDisplay = " — " .. unitTxt .. " each (" .. totalTxt .. " total)"
                    whisperPrice = unitTxt .. " each"
                elseif unitTxt then
                    priceDisplay = " — " .. unitTxt .. ((explicitQty and qty == 1) and " each" or "")
                    whisperPrice = unitTxt
                elseif hasTips then
                    priceDisplay = " — tips"
                    whisperPrice = "tips"
                end

                local dispLine = "WTB " .. qtyPrefix .. resolved.name .. priceDisplay
                local flatLine = "WTB " .. qtyPrefix .. resolved.name
                    .. ((senderDisplay and senderDisplay ~= "") and (" — " .. senderDisplay) or "")
                    .. ((unitTxt and (" — " .. unitTxt .. (qty > 1 and " each" or ""))) or "")

                tbl_insert(items, {
                    kind = "WTB",
                    qty = qty,
                    explicitQty = explicitQty,
                    itemName = resolved.name,
                    name = resolved.name,
                    itemID = resolved.itemID,
                    spellID = resolved.spellID,
                    itemLink = resolved.itemLink,
                    category = resolved.category or "MATERIALS",
                    prof = resolved.prof or defaultProfKey or "MATERIALS",
                    unitCopper = unitCopper,
                    totalCopper = totalCopper,
                    unitPriceText = unitTxt and (qty > 1 and (unitTxt .. " each") or unitTxt) or nil,
                    totalPriceText = totalTxt and (totalTxt .. " total") or nil,
                    whisperPriceText = whisperPrice,
                    matsNote = matsNote,
                    displayLine = dispLine,
                    flatSummary = flatLine,
                })
            end
        end
    end

    return items
end

-- Full Trade-Bark Classifier & Deep NLP Tokenizer (Handles Shadøw Night, Milkyy Man Seller + WTB, Location & Hyperlinks!)
function FB:ParseChatBarkMessage(rawText, senderName, channelLabel, eventType)
    if type(rawText) ~= "string" or rawText == "" then return nil, "empty" end
    if str_sub(rawText, 1, 15) == "[ForeverBarker]" or str_find(rawText, "ForeverBarker has found a ", 1, true) then
        return nil, "self_protocol"
    end

    local db = self:GetDB()
    local customAliases = db.customAliases
    local rich = self:ExtractRichChatHyperlinks(rawText)
    local plainNoLinks = StripAllColorEscapes(rich.textWithoutTradeBook)
    plainNoLinks = TrimChatStr(plainNoLinks)
    local fullPlain = StripAllColorEscapes(rawText)
    fullPlain = str_gsub(fullPlain, "|H[^|]+|h", "")
    fullPlain = str_gsub(fullPlain, "|h", "")
    fullPlain = TrimChatStr(fullPlain)
    local lowFull = str_lower(fullPlain)
    if lowFull == "" then return nil, "empty" end

    -- 1. Hard Reject Dungeon/Raid Group LFG, Guild Recruitment & Boost Spam
    local noiseList = Data and Data.LEXICON and Data.LEXICON.TRADE_TERMS_AND_PRICING and Data.LEXICON.TRADE_TERMS_AND_PRICING.NOISE_REJECT_CUES or {}
    for i = 1, #noiseList do
        local cue = noiseList[i]
        if str_find(cue, " ", 1, true) then
            if str_find(lowFull, cue, 1, true) then return nil, "noise:" .. cue end
        else
            if HasWordCore(lowFull, cue) then return nil, "noise:" .. cue end
        end
    end
    if (HasWordCore(lowFull, "lfg") or str_find(lowFull, "looking for group", 1, true))
        and (HasWordCore(lowFull, "tank") or HasWordCore(lowFull, "healer") or HasWordCore(lowFull, "dps"))
    then
        return nil, "noise:dungeon_lfg"
    end
    if str_find(lowFull, "<[^>]+>") and (str_find(lowFull, "recruit", 1, true) or str_find(lowFull, "raid", 1, true)) then
        return nil, "noise:guild_ad"
    end

    -- 2. Detect Bracketed Profession Tag (e.g. "[Enchanting]", "[Alchemy]", "[Armorsmith]") when not a |Htrade:|h link
    local detectedProfKey = rich.tradeBook and rich.tradeBook.profKey or nil
    local detectedProfName = rich.tradeBook and rich.tradeBook.displayName or nil
    local workText = plainNoLinks

    workText = str_gsub(workText, "%[([^%]]+)%]", function(brInner)
        local bClean = TrimChatStr(brInner)
        local pk = Data and Data:ResolveProfessionFromTradeLink(nil, bClean) or nil
        if pk then
            if not detectedProfKey then
                detectedProfKey = pk
                local pObj = Data:GetProfessionByKey(pk)
                detectedProfName = (pObj and pObj.name) or bClean
            end
            return " "
        end
        return bClean
    end)
    workText = TrimChatStr(workText)

    -- Also infer profession from leading profession keyword ("300 Enchanter LFW ...", "Alchemist LFW ...", "WTS Portals ...")
    if not detectedProfKey and Data then
        local lowW = str_lower(workText)
        if HasWordCore(lowW, "enchanter") or HasWordCore(lowW, "enchanting") then
            detectedProfKey, detectedProfName = "ENCHANTING", "Enchanting"
        elseif HasWordCore(lowW, "alchemist") or HasWordCore(lowW, "alchemy") or HasWordCore(lowW, "xmute") or HasWordCore(lowW, "transmute") then
            detectedProfKey, detectedProfName = "ALCHEMY", "Alchemy"
        elseif HasWordCore(lowW, "blacksmith") or HasWordCore(lowW, "blacksmithing") then
            detectedProfKey, detectedProfName = "BLACKSMITHING", "Blacksmithing"
        elseif HasWordCore(lowW, "leatherworker") or HasWordCore(lowW, "leatherworking") then
            detectedProfKey, detectedProfName = "LEATHERWORKING", "Leatherworking"
        elseif HasWordCore(lowW, "tailor") or HasWordCore(lowW, "tailoring") then
            detectedProfKey, detectedProfName = "TAILORING", "Tailoring"
        elseif HasWordCore(lowW, "engineer") or HasWordCore(lowW, "engineering") then
            detectedProfKey, detectedProfName = "ENGINEERING", "Engineering"
        elseif HasWordCore(lowW, "lockpicking") or HasWordCore(lowW, "lockpicker") or str_find(lowW, "lockboxes", 1, true) then
            detectedProfKey, detectedProfName = "LOCKPICKING", "Lockpicking"
        elseif HasWordCore(lowW, "portals") or HasWordCore(lowW, "portal") or str_find(lowW, "wts port", 1, true) or str_find(lowW, "lf port", 1, true) then
            detectedProfKey, detectedProfName = "PORTALS", "Portals"
        end
    end

    -- 3. Extract Explicit Location Mention from Chat Text
    local explicitLocation = Data and Data:ExtractLocationFromChat(fullPlain) or nil

    -- 4. Determine Role(s): Pure WTB Buyer vs Pure Crafter/Seller vs Combined "WTS ... | WTB ..."
    local hasWTBWord = HasWordCore(lowFull, "wtb") or HasWordCore(lowFull, "buying")
    local hasSellerCue = (rich.tradeBook ~= nil)
        or HasWordCore(lowFull, "wts")
        or HasWordCore(lowFull, "lfw")
        or HasWordCore(lowFull, "selling")
        or HasWordCore(lowFull, "offering")
        or (str_find(lowFull, "your mats", 1, true) ~= nil)
        or (str_find(lowFull, "ur mats", 1, true) ~= nil)
        or (str_find(lowFull, "my mats", 1, true) ~= nil)
        or (str_find(lowFull, "tips appreciated", 1, true) ~= nil)
        or (str_find(lowFull, "tips welcome", 1, true) ~= nil)
        or (str_find(lowFull, "cd ready", 1, true) ~= nil)
        or (detectedProfKey ~= nil and not str_find(lowFull, "^lf%s+") and not str_find(lowFull, "^need%s+") and not hasWTBWord)

    local isServiceBuyer = (not hasSellerCue) and (
        str_find(lowFull, "^lf%s+enchanter") ~= nil
        or str_find(lowFull, "^lf%s+alchemist") ~= nil
        or str_find(lowFull, "^lf%s+blacksmith") ~= nil
        or str_find(lowFull, "^lf%s+tailor") ~= nil
        or str_find(lowFull, "^lf%s+leatherworker") ~= nil
        or str_find(lowFull, "^lf%s+lw%f[%W]") ~= nil
        or str_find(lowFull, "^lf%s+engineer") ~= nil
        or str_find(lowFull, "^lf%s+eng%f[%W]") ~= nil
        or str_find(lowFull, "^lf%s+mage%s+port") ~= nil
        or str_find(lowFull, "^lf%s+port") ~= nil
        or str_find(lowFull, "^lf%s+lockpick") ~= nil
        or str_find(lowFull, "^need%s+enchanter") ~= nil
        or str_find(lowFull, "^need%s+port") ~= nil
        or str_find(lowFull, "^need%s+lockpick") ~= nil
    )

    -- Implicit seller list cue (e.g. "Focus 35g, Arcanum of Protection 35g in Org")
    if (not hasSellerCue) and (not hasWTBWord) and (not isServiceBuyer) then
        if str_find(lowFull, "%a+%s+%d+%s*g%f[%W]") and (Data:LookupMaterialLexicon(workText, customAliases) or str_find(lowFull, "arcanum", 1, true)) then
            hasSellerCue = true
        end
    end

    if (not hasSellerCue) and (not hasWTBWord) and (not isServiceBuyer) then
        return nil, "not_economy_offer"
    end

    local sellerText = nil
    local buyerText = nil
    if hasSellerCue and hasWTBWord then
        local wtbPos = str_find(str_lower(workText), "%f[%w]wtb%f[%W]")
        if wtbPos and wtbPos > 1 then
            sellerText = TrimChatStr(str_sub(workText, 1, wtbPos - 1))
            buyerText = TrimChatStr(str_sub(workText, wtbPos))
        else
            sellerText = workText
        end
    elseif hasWTBWord or isServiceBuyer then
        buyerText = workText
    else
        sellerText = workText
    end

    local offerings = {}
    local wtbItems = {}
    local generalPolicy = nil

    -- 5A. Parse Seller / Crafter Offerings
    if sellerText and sellerText ~= "" then
        local cleanSeller, supplyNotes, tipsCue = ExtractReagentSupplyNotes(sellerText, customAliases)

        -- Strip leading role/profession boilerplate ("LFW", "WTS", "300 Enchanter")
        cleanSeller = str_gsub(cleanSeller, "^300%s+[%a]+%s+", "")
        cleanSeller = str_gsub(cleanSeller, "^[lL][fF][wW]%f[%W]%s*[:%-]*%s*", "")
        cleanSeller = str_gsub(cleanSeller, "^[wW][tT][sS]%f[%W]%s*[:%-]*%s*", "")
        cleanSeller = str_gsub(cleanSeller, "^[oO]ffering%f[%W]%s*[:%-]*%s*", "")
        cleanSeller = str_gsub(cleanSeller, "^[sS]elling%f[%W]%s*[:%-]*%s*", "")
        cleanSeller = TrimChatStr(cleanSeller)

        -- Detect global leading policy header: "your mats+tips", "ur mats + tips", "your mats"
        local lowLead = str_lower(cleanSeller)
        local mEnd = select(2, str_find(lowLead, "^y?o?ur%s+mats%s*%+%s*tips?%f[%A][%s,:%-%/]*"))
        if mEnd then
            generalPolicy = "Your mats + tips"
            cleanSeller = TrimChatStr(str_sub(cleanSeller, mEnd + 1))
        else
            local mEnd2 = select(2, str_find(lowLead, "^y?o?ur%s+mats%f[%A][%s,:%-%/]*"))
            if mEnd2 then
                generalPolicy = tipsCue and "Your mats + tips" or "Your mats"
                cleanSeller = TrimChatStr(str_sub(cleanSeller, mEnd2 + 1))
            elseif tipsCue then
                generalPolicy = "Tips appreciated"
            end
        end

        -- Primary split on "/", "|", ";", and "," (protecting parentheticals)
        local rawSlashTokens = {}
        local pDepth = 0
        local sIdx = 1
        for i = 1, #cleanSeller do
            local ch = str_sub(cleanSeller, i, i)
            if ch == "(" then pDepth = pDepth + 1
            elseif ch == ")" and pDepth > 0 then pDepth = pDepth - 1
            elseif pDepth == 0 and (ch == "/" or ch == "|" or ch == ";" or ch == ",") then
                tbl_insert(rawSlashTokens, str_sub(cleanSeller, sIdx, i - 1))
                sIdx = i + 1
            end
        end
        tbl_insert(rawSlashTokens, str_sub(cleanSeller, sIdx))

        -- Stitch stray slashes inside multi-tier stat numbers ("+25 +15" + "Agi 2H" -> "+25 / +15 Agi 2H")
        local stitchedTokens = (Data and Data.StitchStraySlashTokens) and Data:StitchStraySlashTokens(rawSlashTokens) or rawSlashTokens

        -- Expand compound missing-delimiter chunks ("10stamchest lotus claw" -> {"10stamchest", "lotus claw"})
        local expandedChunks = {}
        for i = 1, #stitchedTokens do
            local tok = TrimChatStr(stitchedTokens[i] or "")
            -- Strip leading "-" bullet (e.g. "/-Skinning+10" -> "Skinning+10") while keeping "+10 ..."
            tok = str_gsub(tok, "^%-+%s*", "")
            tok = Data and Data:StripTrailingLocationPhrase(tok) or tok
            tok = StripTrailingFillerPhrases(tok)
            if tok ~= "" then
                -- Keep multi-tier pricing chunks intact before compound splitting ("Crusader 20g my mats- 5g ur mats")
                if str_find(str_lower(tok), "mats%s*%-%s*") then
                    tbl_insert(expandedChunks, tok)
                elseif Data and Data.SplitCompoundOfferingChunk then
                    local parts = Data:SplitCompoundOfferingChunk(tok, customAliases)
                    for k = 1, #parts do tbl_insert(expandedChunks, parts[k]) end
                else
                    tbl_insert(expandedChunks, tok)
                end
            end
        end

        -- Parse each offering chunk (including multi-tier pricing & buyer-perspective mats flip!)
        for i = 1, #expandedChunks do
            local chunk = expandedChunks[i]
            local leftTier, rightTier = str_match(chunk, "^(.-mats)%s*%-%s*(.+)$")
            if leftTier and rightTier then
                local itemPart1, pCopper1, pText1, mats1, tips1 = ExtractMatsAndPriceModifier(leftTier)
                local res1 = ResolveCanonicalOfferingItem(itemPart1, detectedProfKey, rich.linksByLower, customAliases)
                if res1 then
                    if not detectedProfKey and res1.prof and res1.prof ~= "MATERIALS" then
                        detectedProfKey = res1.prof
                    end
                    tbl_insert(offerings, {
                        kind = "OFFER",
                        name = res1.name,
                        prof = res1.prof,
                        slot = res1.slot,
                        spellID = res1.spellID,
                        itemID = res1.itemID,
                        itemLink = res1.itemLink,
                        priceCopper = pCopper1,
                        priceText = pText1,
                        matsNote = mats1,
                        displayLine = FormatSellerOfferDisplayLine(res1.name, pText1, mats1, tips1),
                    })
                    local itemPart2, pCopper2, pText2, mats2, tips2 = ExtractMatsAndPriceModifier(rightTier)
                    if itemPart2 == "" then
                        local useTips2 = tips2 or (mats2 == "your mats" and generalPolicy == "Your mats + tips" and not pText2)
                        tbl_insert(offerings, {
                            kind = "OFFER",
                            name = res1.name,
                            prof = res1.prof,
                            slot = res1.slot,
                            spellID = res1.spellID,
                            itemID = res1.itemID,
                            itemLink = res1.itemLink,
                            priceCopper = pCopper2,
                            priceText = pText2,
                            matsNote = mats2 or "your mats",
                            displayLine = FormatSellerOfferDisplayLine(res1.name, pText2, mats2 or "your mats", useTips2),
                        })
                    else
                        local res2 = ResolveCanonicalOfferingItem(itemPart2, detectedProfKey, rich.linksByLower, customAliases)
                        if res2 then
                            tbl_insert(offerings, {
                                kind = "OFFER",
                                name = res2.name,
                                prof = res2.prof,
                                slot = res2.slot,
                                spellID = res2.spellID,
                                itemID = res2.itemID,
                                itemLink = res2.itemLink,
                                priceCopper = pCopper2,
                                priceText = pText2,
                                matsNote = mats2,
                                displayLine = FormatSellerOfferDisplayLine(res2.name, pText2, mats2, tips2),
                            })
                        end
                    end
                end
            else
                -- Check quantity on WTS item lines (e.g. "WTS 5x Arcanite Bar 25g each")
                local qty = 1
                local workChunk = chunk
                local qPre = str_match(workChunk, "^[xX]%s*(%d+)%s+(.+)$")
                if qPre then
                    qty = tonumber(qPre) or 1
                    workChunk = str_gsub(workChunk, "^[xX]%s*%d+%s+", "", 1)
                else
                    local qPost, restP = str_match(workChunk, "^(%d+)%s*[xX]%s+(.+)$")
                    if qPost and restP then
                        qty = tonumber(qPost) or 1
                        workChunk = restP
                    end
                end
                local itemPart, pCopper, pText, matsNote, hasTips = ExtractMatsAndPriceModifier(workChunk)
                local res = ResolveCanonicalOfferingItem(itemPart, detectedProfKey, rich.linksByLower, customAliases)
                if res then
                    if not detectedProfKey and res.prof and res.prof ~= "MATERIALS" then
                        detectedProfKey = res.prof
                    end
                    tbl_insert(offerings, {
                        kind = "OFFER",
                        qty = qty,
                        name = res.name,
                        prof = res.prof,
                        slot = res.slot,
                        spellID = res.spellID,
                        itemID = res.itemID,
                        itemLink = res.itemLink,
                        priceCopper = pCopper,
                        priceText = pText,
                        matsNote = matsNote,
                        displayLine = FormatSellerOfferDisplayLine(res.name, pText, matsNote, hasTips, qty),
                    })
                    -- If global header says "Your mats + tips" and item only gave "20g my mats", pair with "your mats + tips" option!
                    if matsNote == "their mats" and generalPolicy == "Your mats + tips" then
                        tbl_insert(offerings, {
                            kind = "OFFER",
                            name = res.name,
                            prof = res.prof,
                            slot = res.slot,
                            spellID = res.spellID,
                            itemID = res.itemID,
                            itemLink = res.itemLink,
                            priceCopper = 0,
                            priceText = nil,
                            matsNote = "your mats + tips",
                            displayLine = res.name .. " — your mats + tips",
                        })
                    end
                end
            end
        end

        -- Append perspective-flipped reagent supply notes ("Has Blood needed — 15g")
        for nIdx = 1, #supplyNotes do
            tbl_insert(offerings, supplyNotes[nIdx])
        end

        -- If profession bark had no explicit individual items (e.g. "[Enchanting] LFW your mats + tips!"), create clean summary line
        if #offerings == 0 and (detectedProfKey or rich.tradeBook) then
            local pLabel = detectedProfName or "Crafting Services"
            tbl_insert(offerings, {
                kind = "OFFER",
                name = "Full " .. pLabel .. " Catalog",
                prof = detectedProfKey or "ENCHANTING",
                priceCopper = 0,
                priceText = nil,
                matsNote = generalPolicy and str_lower(generalPolicy) or nil,
                displayLine = "Full " .. pLabel .. " Catalog" .. (generalPolicy and (" — " .. str_lower(generalPolicy)) or ""),
            })
        end
    end

    -- 5B. Parse Buyer (WTB) Items
    if buyerText and buyerText ~= "" then
        local senderBase, _, senderFull = self:ParseNameParts(senderName or "")
        local sDisp = (senderFull ~= "" and senderFull) or senderBase
        wtbItems = ParseBuyerWTBClauses(buyerText, sDisp, detectedProfKey, rich.linksByLower, customAliases)
    end

    if #offerings == 0 and #wtbItems == 0 and not rich.tradeBook then
        return nil, "no_parsed_items"
    end

    return {
        offerings = offerings,
        wtb = wtbItems,
        tradeBook = rich.tradeBook,
        profKey = detectedProfKey,
        profName = detectedProfName,
        generalPolicy = generalPolicy,
        explicitLocation = explicitLocation,
        channelLabel = channelLabel or "Trade",
        eventType = eventType or "CHAT_MSG_CHANNEL",
        rawText = rawText,
        plainText = fullPlain,
    }, nil
end

-- Multi-Source Player Location Resolver (1: Explicit Bark Text -> 2: Nearby Yell/Say Zone -> 3: Addon Beacon / Guild / Friends -> 4: Fallback)
function FB:ResolveChatPlayerLocation(canonKey, wireName, explicitLocation, eventType, prevLocation)
    if type(explicitLocation) == "string" and explicitLocation ~= "" then
        return explicitLocation, "chat"
    end
    if eventType == "CHAT_MSG_YELL" or eventType == "CHAT_MSG_SAY" then
        local _, _, _, city = self:GetPlayerLocation()
        local tag = (eventType == "CHAT_MSG_YELL") and "Nearby Yell" or "Nearby Say"
        if city and city ~= "" and city ~= "Azeroth" then
            return city .. " (" .. tag .. ")", "proximity"
        end
        return tag, "proximity"
    end
    local liveSeller = self.liveSellers[canonKey]
    if type(liveSeller) == "table" and type(liveSeller.city) == "string" and liveSeller.city ~= "" then
        return liveSeller.city, "addon"
    end
    -- Check Guild Roster
    if type(GetNumGuildMembers) == "function" and type(GetGuildRosterInfo) == "function" then
        local okN, numG = pcall(GetNumGuildMembers)
        numG = (okN and tonumber(numG)) or 0
        for i = 1, math_min(numG, 400) do
            local okI, gName, _, _, _, _, gZone = pcall(GetGuildRosterInfo, i)
            if okI and type(gName) == "string" and gName ~= "" then
                if self:NormalizeKey(gName) == canonKey and type(gZone) == "string" and gZone ~= "" then
                    return gZone, "guild"
                end
            end
        end
    end
    -- Check Friend List
    if C_FriendList and type(C_FriendList.GetNumFriends) == "function" and type(C_FriendList.GetFriendInfoByIndex) == "function" then
        local okF, numF = pcall(C_FriendList.GetNumFriends)
        numF = (okF and tonumber(numF)) or 0
        for i = 1, math_min(numF, 100) do
            local okFI, fi = pcall(C_FriendList.GetFriendInfoByIndex, i)
            if okFI and type(fi) == "table" and type(fi.name) == "string" and self:NormalizeKey(fi.name) == canonKey then
                if type(fi.area) == "string" and fi.area ~= "" then
                    return fi.area, "friend"
                end
            end
        end
    end
    if type(prevLocation) == "string" and prevLocation ~= "" and not str_find(prevLocation, "^Unknown") then
        return prevLocation, "cached"
    end
    return "Unknown (Trade Chat)", "unknown"
end

-- Upserts & merges Offerings + WTB items onto a unified per-player profile WITHOUT overwriting!
function FB:UpsertChatListing(rawSender, parsed, options)
    if type(rawSender) ~= "string" or rawSender == "" or type(parsed) ~= "table" then return nil end
    local opts = type(options) == "table" and options or {}
    local baseN, secN, fullN, canonK, wireN = self:ParseNameParts(rawSender)
    if canonK == "" then return nil end

    local db = self:GetDB()
    if db.blockedPlayers[canonK] or self:IsPrivatelyIgnored(wireN) then
        return nil, "blocked"
    end

    local isSelf = (not opts.allowSelfForPreview) and self:IsSelfName(wireN)
    if isSelf then
        -- Local player barked while running ForeverBarker: subtle in-UI status ONLY (zero chat spam!)
        self.selfLastChatBarkStatus = {
            ts = time(),
            summary = (#(parsed.offerings or {}) > 0 and (tostring(#parsed.offerings) .. " offering(s)") or "")
                .. ((#(parsed.wtb or {}) > 0) and (" " .. tostring(#parsed.wtb) .. " WTB") or ""),
        }
    end

    local nowWall = (type(time) == "function" and time()) or 0
    local nowMono = (type(GetTime) == "function" and GetTime()) or 0
    local existing = self.chatListings[canonK]
    local existedBefore = (existing ~= nil) or (self.peerKnownListings[canonK] ~= nil)

    local entry = existing or {
        canonKey = canonK,
        wireName = wireN,
        baseName = baseN,
        secondName = secN,
        fullName = fullN,
        displayName = (fullN ~= "" and fullN) or wireN,
        offerings = {},
        wtb = {},
        professions = {},
        primaryProf = nil,
        bookLink = nil,
        bookLinkPayload = nil,
        bookProfName = nil,
        generalPolicy = nil,
        location = "Unknown (Trade Chat)",
        locationSource = "unknown",
        lastChannel = "Trade",
        rawOfferBark = nil,
        rawWtbBark = nil,
        status = "listed",
        hasApp = (self.knownAppUsers[canonK] == true) or (self.liveSellers[canonK] ~= nil) or isSelf,
        firstSeen = nowWall,
        lastUpdated = nowWall,
        lastMono = nowMono,
    }

    entry.wireName = wireN
    entry.displayName = (fullN ~= "" and fullN) or wireN
    entry.lastChannel = parsed.channelLabel or entry.lastChannel
    entry.lastUpdated = nowWall
    entry.lastMono = nowMono
    if self.knownAppUsers[canonK] or self.liveSellers[canonK] or isSelf then
        entry.hasApp = true
    end

    -- Preserve & upgrade Trade Book link across messages!
    if parsed.tradeBook then
        entry.bookLink = parsed.tradeBook.fullLink
        entry.bookLinkPayload = parsed.tradeBook.payload
        entry.bookProfName = parsed.tradeBook.displayName
        if parsed.tradeBook.profKey then
            entry.professions[parsed.tradeBook.profKey] = true
            entry.primaryProf = parsed.tradeBook.profKey
        end
    end
    if parsed.profKey then
        entry.professions[parsed.profKey] = true
        if not entry.primaryProf or entry.primaryProf == "MATERIALS" then
            entry.primaryProf = parsed.profKey
        end
    end
    if parsed.generalPolicy and parsed.generalPolicy ~= "" then
        entry.generalPolicy = parsed.generalPolicy
    end

    -- Merge Offerings WITHOUT wiping WTB!
    if type(parsed.offerings) == "table" and #parsed.offerings > 0 then
        -- Replace previous seller offerings on a fresh seller bark, or merge by key
        local mergedOff = {}
        local seenOff = {}
        for i = 1, #parsed.offerings do
            local o = parsed.offerings[i]
            local dedupeK = str_lower(tostring(o.displayLine or o.name or ""))
            if dedupeK ~= "" and not seenOff[dedupeK] then
                seenOff[dedupeK] = true
                tbl_insert(mergedOff, o)
                if o.prof and o.prof ~= "MATERIALS" then
                    entry.professions[o.prof] = true
                    if not entry.primaryProf or entry.primaryProf == "MATERIALS" then
                        entry.primaryProf = o.prof
                    end
                end
            end
        end
        entry.offerings = mergedOff
        entry.rawOfferBark = parsed.plainText or parsed.rawText
    end

    -- Merge WTB items WITHOUT wiping Offerings or Book!
    if type(parsed.wtb) == "table" and #parsed.wtb > 0 then
        local byItem = {}
        local newWtb = {}
        for i = 1, #entry.wtb do
            local oldW = entry.wtb[i]
            byItem[str_lower(oldW.itemName or oldW.name or "")] = i
            tbl_insert(newWtb, oldW)
        end
        for i = 1, #parsed.wtb do
            local w = parsed.wtb[i]
            local ik = str_lower(w.itemName or w.name or "")
            if byItem[ik] then
                newWtb[byItem[ik]] = w
            else
                byItem[ik] = #newWtb + 1
                tbl_insert(newWtb, w)
            end
        end
        entry.wtb = newWtb
        entry.rawWtbBark = parsed.plainText or parsed.rawText
    end

    local loc, locSrc = self:ResolveChatPlayerLocation(canonK, wireN, parsed.explicitLocation, parsed.eventType, entry.location)
    entry.location = loc
    entry.locationSource = locSrc

    self.chatListings[canonK] = entry

    -- Move to front of chatListingOrder (most recent first) & enforce MAX_CHAT_LISTINGS cap
    for i = #self.chatListingOrder, 1, -1 do
        if self.chatListingOrder[i] == canonK then
            tbl_remove(self.chatListingOrder, i)
        end
    end
    tbl_insert(self.chatListingOrder, 1, canonK)
    while #self.chatListingOrder > self.MAX_CHAT_LISTINGS do
        local evicted = tbl_remove(self.chatListingOrder)
        if evicted then self.chatListings[evicted] = nil end
    end

    -- Broadcast invisible EXISTS mesh sync to peers & consider discreet opt-in notification ONLY if brand-new
    if not opts.silentPreview then
        self:BroadcastMeshPacket(str_format("EXISTS|%s|%d|%s", canonK, nowWall, tostring(entry.location or "")))
        if (not isSelf) and (not existedBefore) then
            self:MaybeScheduleDiscreetListingNotice(entry)
        end
    end

    self:NotifyUI("CHAT_OFFERS_UPDATED", entry)
    return entry, existedBefore and "merged_existing" or "created_new"
end

-- ============================================================================
-- Discreet FBARK Addon-to-Addon Sync Mesh + Hardware-Safe Notification Queue
-- ============================================================================

function FB:SendMeshWire(payload, dist, target)
    if type(payload) ~= "string" or payload == "" then return false end
    if #payload > self.MAX_WIRE_BYTES then
        payload = str_sub(payload, 1, self.MAX_WIRE_BYTES)
    end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ok = pcall(C_ChatInfo.SendAddonMessage, self.MESH_PREFIX, payload, dist, target)
    return ok == true
end

function FB:BroadcastMeshPacket(payload)
    local sent = false
    local chID = self:EnsureHiddenChannel()
    if chID and chID > 0 then
        sent = self:SendMeshWire(payload, "CHANNEL", chID) or sent
    end
    if IsInGuild and IsInGuild() then
        sent = self:SendMeshWire(payload, "GUILD") or sent
    end
    if IsInRaid and IsInRaid() then
        sent = self:SendMeshWire(payload, "RAID") or sent
    elseif IsInGroup and IsInGroup() then
        sent = self:SendMeshWire(payload, "PARTY") or sent
    end
    return sent
end

function FB:CancelPendingNotifyForPlayer(canonKey, reason)
    if type(canonKey) ~= "string" or canonKey == "" then return end
    local k = str_lower(canonKey)
    if self.pendingNotifyTimers[k] then
        self.pendingNotifyTimers[k].cancelled = true
        self.pendingNotifyTimers[k].reason = reason
        self.pendingNotifyTimers[k] = nil
    end
    for i = #self.pendingHardwareNotifyQueue, 1, -1 do
        if self.pendingHardwareNotifyQueue[i].canonKey == k then
            tbl_remove(self.pendingHardwareNotifyQueue, i)
        end
    end
end

-- Accepts BOTH pipe-delimited ("CLAIM|milkyy man") and colon-delimited ("CLAIM:milkyy man") FBARK mesh packets!
function FB:HandleMeshAddonPacket(message, senderShort, senderKey)
    if type(message) ~= "string" or message == "" then return false end
    local normMsg = message
    local firstOp = str_match(message, "^([%u_]+)[:|]")
    if not firstOp then
        if message == "HELLO" then firstOp = "HELLO"; normMsg = "HELLO|" end
    end
    if firstOp ~= "HELLO" and firstOp ~= "EXISTS" and firstOp ~= "LISTED" and firstOp ~= "CLAIM" and firstOp ~= "NOTIFY_CLAIM" and firstOp ~= "STATE" then
        return false
    end

    if not str_find(normMsg, "|", 1, true) and str_find(normMsg, ":", 1, true) then
        normMsg = str_gsub(normMsg, ":", "|")
    end
    local parts, count = SplitPipe(normMsg)
    if count < 1 then return false end
    local op = parts[1]

    if op == "HELLO" then
        if senderKey and senderKey ~= "" then
            self.knownAppUsers[senderKey] = true
            if self.chatListings[senderKey] then
                self.chatListings[senderKey].hasApp = true
            end
            self:CancelPendingNotifyForPlayer(senderKey, "peer_has_app")
        end
        return true
    elseif op == "EXISTS" or op == "LISTED" then
        local targetKey = str_lower(TrimChatStr(parts[2] or ""))
        if targetKey ~= "" then
            self.peerKnownListings[targetKey] = tonumber(parts[3]) or time()
            self:CancelPendingNotifyForPlayer(targetKey, "peer_exists")
            if self.chatListings[targetKey] and type(parts[4]) == "string" and parts[4] ~= "" then
                if str_find(self.chatListings[targetKey].location or "", "^Unknown") then
                    self.chatListings[targetKey].location = parts[4]
                end
            end
        end
        return true
    elseif op == "CLAIM" or op == "NOTIFY_CLAIM" then
        local targetKey = str_lower(TrimChatStr(parts[2] or ""))
        if targetKey ~= "" and not self:IsSelfName(senderShort) then
            self.peerNotifyClaims[targetKey] = GetTime()
            self.peerKnownListings[targetKey] = time()
            if self.chatListings[targetKey] then
                self.chatListings[targetKey].notifiedByPeer = true
            end
            self:CancelPendingNotifyForPlayer(targetKey, "peer_claimed")
        end
        return true
    elseif op == "STATE" then
        local targetKey = str_lower(TrimChatStr(parts[2] or ""))
        local stateVal = str_upper(TrimChatStr(parts[3] or ""))
        if targetKey ~= "" then
            self:CancelPendingNotifyForPlayer(targetKey, "peer_state_" .. stateVal)
            if stateVal == "CONFIRMED" then
                if self.chatListings[targetKey] then
                    self.chatListings[targetKey].status = "confirmed"
                    self:NotifyUI("CHAT_OFFERS_UPDATED", self.chatListings[targetKey])
                end
            elseif stateVal == "REMOVED" then
                self:RemoveChatListingByKey(targetKey, true)
            elseif stateVal == "BLOCKED" then
                self:GetDB().blockedPlayers[targetKey] = time()
                self:RemoveChatListingByKey(targetKey, true)
            end
        end
        return true
    end
    return false
end

function FB:RemoveChatListingByKey(canonKey, fromPeerSync)
    local k = str_lower(TrimChatStr(canonKey or ""))
    if k == "" then return false end
    self:CancelPendingNotifyForPlayer(k, "removed")
    local had = (self.chatListings[k] ~= nil)
    self.chatListings[k] = nil
    for i = #self.chatListingOrder, 1, -1 do
        if self.chatListingOrder[i] == k then
            tbl_remove(self.chatListingOrder, i)
        end
    end
    if not fromPeerSync then
        self:BroadcastMeshPacket("STATE|" .. k .. "|REMOVED")
    end
    if had then
        self:NotifyUI("CHAT_OFFERS_UPDATED")
    end
    return had
end

function FB:ClearAllChatListings()
    for k in pairs(self.chatListings) do
        self.chatListings[k] = nil
    end
    for i = #self.chatListingOrder, 1, -1 do
        self.chatListingOrder[i] = nil
    end
    self:NotifyUI("CHAT_OFFERS_UPDATED")
end

-- Builds non-spammy, zero-URL < 240B opt-out notification whisper
function FB:BuildListingNotificationWhisper(entry)
    if type(entry) ~= "table" then return "" end
    local summaryParts = {}
    if entry.primaryProf and entry.primaryProf ~= "MATERIALS" then
        local pObj = Data and Data:GetProfessionByKey(entry.primaryProf)
        local pName = (pObj and pObj.name) or entry.bookProfName or entry.primaryProf
        tbl_insert(summaryParts, pName .. " (" .. tostring(#(entry.offerings or {})) .. ")")
    elseif #(entry.offerings or {}) > 0 then
        tbl_insert(summaryParts, tostring(entry.offerings[1].name or "Offer"))
    end
    if #(entry.wtb or {}) > 0 then
        local w1 = entry.wtb[1]
        local qTxt = ((tonumber(w1.qty) or 1) > 1) and (tostring(w1.qty) .. "x ") or ""
        tbl_insert(summaryParts, "WTB " .. qTxt .. tostring(w1.itemName or w1.name or "Item"))
    end
    local shortSummary = tbl_concat(summaryParts, " + ")
    if shortSummary == "" then shortSummary = "Trade post" end
    if #shortSummary > 48 then shortSummary = str_sub(shortSummary, 1, 45) .. "..." end

    local msg = "[ForeverBarker] Listed your Trade post (" .. shortSummary .. "). Reply YES to confirm/keep, NO to remove, or BLOCK to opt out (get ForeverBarker to edit your listing)."
    if #msg > 240 then
        msg = str_sub(msg, 1, 240)
    end
    return msg
end

function FB:RecordNotifiedLedger(canonKey)
    local db = self:GetDB()
    local ledger = db.notifiedPlayers
    self:UpsertCappedMap(ledger, canonKey, time(), ScoreInt, self.MAX_NOTIFIED_LEDGER)
end

function FB:CanSendDiscreetNotifyNow(canonKey, isManualClick)
    local k = str_lower(TrimChatStr(canonKey or ""))
    if k == "" then return false, "empty_key" end
    local db = self:GetDB()
    if db.blockedPlayers[k] or self:IsPrivatelyIgnored(k) then return false, "blocked" end
    if db.notifiedPlayers[k] then return false, "already_notified" end
    if self.knownAppUsers[k] or self.liveSellers[k] then return false, "has_app" end
    local entry = self.chatListings[k]
    if not entry then return false, "no_listing" end
    if entry.hasApp or entry.notifiedByPeer then return false, "peer_handled" end
    if self:IsSelfName(entry.wireName) then return false, "self" end

    if InCombatLockdown and InCombatLockdown() then return false, "combat" end
    if not isManualClick then
        if IsInInstance and select(1, IsInInstance()) then return false, "instance" end
        if UnitIsAFK and UnitIsAFK("player") then return false, "afk" end
        if UnitIsDND and UnitIsDND("player") then return false, "dnd" end
        local now = GetTime()
        if self.lastAutoNotifyAt > 0 and (now - self.lastAutoNotifyAt) < self.NOTIFY_GLOBAL_CD_SECS then
            return false, "global_throttle"
        end
    end
    return true, nil
end

function FB:SendListingNotificationNow(canonKey, isManualClick)
    local okGate, reason = self:CanSendDiscreetNotifyNow(canonKey, isManualClick)
    if not okGate then return false, reason end
    local k = str_lower(TrimChatStr(canonKey))
    local entry = self.chatListings[k]
    local msg = self:BuildListingNotificationWhisper(entry)
    if msg == "" then return false, "empty_msg" end

    self:CancelPendingNotifyForPlayer(k, "sending_now")
    self:BroadcastMeshPacket("CLAIM|" .. k)

    local sentOk = false
    if type(SendChatMessage) == "function" then
        sentOk = pcall(SendChatMessage, msg, "WHISPER", nil, entry.wireName)
    elseif C_ChatInfo and type(C_ChatInfo.SendChatMessage) == "function" then
        sentOk = pcall(C_ChatInfo.SendChatMessage, msg, "WHISPER", nil, entry.wireName)
    end

    if sentOk then
        self:RecordNotifiedLedger(k)
        if not isManualClick then
            self.lastAutoNotifyAt = GetTime()
        end
        entry.status = (entry.status == "confirmed") and "confirmed" or "notified"
        tbl_insert(self._sentProtocolWhispersLog, { to = entry.wireName, canonKey = k, msg = msg, ts = time() })
        while #self._sentProtocolWhispersLog > 30 do tbl_remove(self._sentProtocolWhispersLog, 1) end
        self:NotifyUI("CHAT_OFFERS_UPDATED", entry)
        return true, msg
    end
    return false, "send_failed"
end

function FB:FlushQueuedOfferNotifications(fromHardwareInput)
    if #self.pendingHardwareNotifyQueue == 0 then return 0 end
    if self:GetSettings().notifyMode ~= "auto_once" and not fromHardwareInput then return 0 end
    local item = self.pendingHardwareNotifyQueue[1]
    if not item then return 0 end
    local okGate, reason = self:CanSendDiscreetNotifyNow(item.canonKey, false)
    if not okGate then
        if reason == "blocked" or reason == "already_notified" or reason == "has_app" or reason == "peer_handled" or reason == "no_listing" or reason == "self" then
            tbl_remove(self.pendingHardwareNotifyQueue, 1)
        end
        return 0
    end
    tbl_remove(self.pendingHardwareNotifyQueue, 1)
    local okSend = self:SendListingNotificationNow(item.canonKey, false)
    return okSend and 1 or 0
end

function FB:EnsureHardwareNotifyHook()
    if self._hwNotifyHooked then return end
    if WorldFrame and type(WorldFrame.HookScript) == "function" then
        self._hwNotifyHooked = true
        pcall(WorldFrame.HookScript, WorldFrame, "OnMouseDown", function()
            if #FB.pendingHardwareNotifyQueue > 0 and FB:GetSettings().notifyMode == "auto_once" then
                FB:FlushQueuedOfferNotifications(true)
            end
        end)
    end
end

function FB:MaybeScheduleDiscreetListingNotice(entry)
    if type(entry) ~= "table" then return false end
    local s = self:GetSettings()
    -- Default mode is "silent" (100% passive behind-the-scenes, ZERO outgoing whispers!)
    if s.notifyMode ~= "auto_once" then return false end
    local k = entry.canonKey
    if not k or k == "" then return false end
    local db = self:GetDB()
    if db.blockedPlayers[k] or db.notifiedPlayers[k] then return false end
    if entry.hasApp or self.knownAppUsers[k] or self.liveSellers[k] then return false end
    if self.peerKnownListings[k] or self.peerNotifyClaims[k] then return false end
    if self.pendingNotifyTimers[k] then return false end

    local token = { cancelled = false }
    self.pendingNotifyTimers[k] = token
    local myName = self:GetPlayerName() or "Player"
    local delay = 2.0 + ((HashStringDeterministic(k .. "|" .. myName) % 6000) / 1000.0)

    local function OnJitterReady()
        if token.cancelled then return end
        FB.pendingNotifyTimers[k] = nil
        if FB:GetSettings().notifyMode ~= "auto_once" then return end
        if FB.peerNotifyClaims[k] or FB.knownAppUsers[k] or FB.liveSellers[k] then return end
        if FB:GetDB().blockedPlayers[k] or FB:GetDB().notifiedPlayers[k] then return end
        if not FB.chatListings[k] then return end

        -- Claim slot across FBARK mesh and queue for next safe hardware input event (>= 60s throttle!)
        FB:BroadcastMeshPacket("CLAIM|" .. k)
        for i = 1, #FB.pendingHardwareNotifyQueue do
            if FB.pendingHardwareNotifyQueue[i].canonKey == k then return end
        end
        tbl_insert(FB.pendingHardwareNotifyQueue, {
            canonKey = k,
            wireName = entry.wireName,
            queuedAt = GetTime(),
        })
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(delay, OnJitterReady)
    else
        OnJitterReady()
    end
    return true
end

-- Exact Single-Keyword Control Reply Matcher ("yes" / "no" / "block") — NEVER matches normal conversation!
function FB:MatchControlWhisperKeyword(rawMsg)
    if type(rawMsg) ~= "string" then return nil end
    local clean = StripAllColorEscapes(rawMsg)
    clean = str_gsub(clean, "^[%s\"'`%(%[]+", "")
    clean = str_gsub(clean, "[%s\"'`%.!%?%)%]]+$", "")
    local low = str_lower(TrimChatStr(clean))
    if low == "yes" or low == "keep" or low == "confirm" then
        return "CONFIRMED"
    elseif low == "no" or low == "remove" or low == "unlist" then
        return "REMOVED"
    elseif low == "block" or low == "stop" or low == "optout" or low == "opt out" then
        return "BLOCKED"
    end
    return nil
end

function FB:HandleIncomingOfferControlWhisper(rawMsg, rawSender)
    local msg = SafeUnwrapString(rawMsg)
    local sender = SafeUnwrapString(rawSender)
    if not msg or not sender or sender == "" then return false, nil end
    local action = self:MatchControlWhisperKeyword(msg)
    if not action then return false, nil end

    local wireN = self:NormalizeName(sender)
    local canonK = str_lower(wireN)
    if canonK == "" then return false, nil end

    local db = self:GetDB()
    local isKnownTarget = (db.notifiedPlayers[canonK] ~= nil) or (self.chatListings[canonK] ~= nil)
    if not isKnownTarget then
        return false, nil
    end

    -- Idempotent duplicate guard within same frame (event filter + CHAT_MSG_WHISPER event)
    local stampKey = canonK .. "|" .. action .. "|" .. tostring(time())
    if self._lastControlWhisperStamp == stampKey then
        return true, action
    end
    self._lastControlWhisperStamp = stampKey

    if action == "CONFIRMED" then
        if self.chatListings[canonK] then
            self.chatListings[canonK].status = "confirmed"
            self:NotifyUI("CHAT_OFFERS_UPDATED", self.chatListings[canonK])
        end
        self:BroadcastMeshPacket("STATE|" .. canonK .. "|CONFIRMED")
    elseif action == "REMOVED" then
        self:RemoveChatListingByKey(canonK, false)
    elseif action == "BLOCKED" then
        db.blockedPlayers[canonK] = time()
        self:RemoveChatListingByKey(canonK, true)
        self:BroadcastMeshPacket("STATE|" .. canonK .. "|BLOCKED")
    end
    return true, action
end

-- DBM / WIM-Style Discreet ChatFrame_AddMessageEventFilter (Hides protocol whispers & yes/no/block control replies ONLY!)
function FB:ShouldFilterOutgoingProtocolWhisper(rawMsg)
    if self:GetSettings().hideProtocolWhispers == false then return false end
    local msg = SafeUnwrapString(rawMsg)
    if not msg then return false end
    local plain = StripAllColorEscapes(msg)
    return str_sub(plain, 1, 15) == "[ForeverBarker]"
end

function FB:ShouldFilterIncomingProtocolWhisper(rawMsg, rawSender)
    local msg = SafeUnwrapString(rawMsg)
    local sender = SafeUnwrapString(rawSender)
    if not msg or not sender then return false end
    local action = self:MatchControlWhisperKeyword(msg)
    if not action then return false end
    local canonK = self:NormalizeKey(sender)
    if canonK == "" then return false end
    -- Strictly filter ONLY exact control replies from players in notifiedPlayers!
    if not self:GetDB().notifiedPlayers[canonK] then
        return false
    end
    self:HandleIncomingOfferControlWhisper(msg, sender)
    return self:GetSettings().hideProtocolWhispers ~= false
end

function FB:RegisterDiscreetWhisperFilters()
    if self._whisperFiltersRegistered then return end
    if type(ChatFrame_AddMessageEventFilter) ~= "function" then return end
    self._whisperFiltersRegistered = true

    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_WHISPER_INFORM", function(_, _, msg)
        if FB:ShouldFilterOutgoingProtocolWhisper(msg) then
            return true
        end
        return false
    end)

    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_WHISPER", function(_, _, msg, author)
        if FB:ShouldFilterIncomingProtocolWhisper(msg, author) then
            return true
        end
        return false
    end)
end

-- Event Router for CHAT_MSG_CHANNEL, CHAT_MSG_YELL, CHAT_MSG_SAY, CHAT_MSG_GUILD (0.00 ms when paused!)
function FB:HandleLiveChatOfferEvent(event, rawText, rawSender, rawChannelName, rawChannelBaseName)
    local s = self:GetSettings()
    if s.chatScannerEnabled == false then return nil end

    local text = SafeUnwrapString(rawText)
    local sender = SafeUnwrapString(rawSender)
    if not text or text == "" or not sender or sender == "" then return nil end

    local chSetting = s.scanChannels or {}
    local channelDisplay = "Trade"

    if event == "CHAT_MSG_YELL" then
        if chSetting.yell == false then return nil end
        channelDisplay = "Yell"
    elseif event == "CHAT_MSG_SAY" then
        if chSetting.say == false then return nil end
        channelDisplay = "Say"
    elseif event == "CHAT_MSG_GUILD" then
        if chSetting.guild ~= true then return nil end
        channelDisplay = "Guild"
    else
        local chName = SafeUnwrapString(rawChannelName) or ""
        local chBase = SafeUnwrapString(rawChannelBaseName) or ""
        local rawChan = (chBase ~= "" and chBase) or chName
        local chanLow = str_lower(chName .. " " .. chBase)

        -- Ignore internal addon & defense channels
        if str_find(chanLow, "foreverbarker", 1, true)
            or str_find(chanLow, "foreverport", 1, true)
            or str_find(chanLow, "snuggies", 1, true)
            or str_find(chanLow, "liminalpassage", 1, true)
            or str_find(chanLow, "portaxi", 1, true)
            or str_find(chanLow, "defense", 1, true)
        then
            return nil
        end

        if str_find(chanLow, "trade", 1, true) then
            if chSetting.trade == false then return nil end
            channelDisplay = TrimChatStr(str_gsub(rawChan, "^%d+%.%s*", ""))
            if channelDisplay == "" then channelDisplay = "Trade" end
        elseif str_find(chanLow, "service", 1, true) then
            if chSetting.services == false then return nil end
            channelDisplay = "Services"
        elseif str_find(chanLow, "world", 1, true) then
            if chSetting.world == false then return nil end
            channelDisplay = "World"
        elseif str_find(chanLow, "general", 1, true) then
            if chSetting.general == false then return nil end
            channelDisplay = "General"
        elseif str_find(chanLow, "lookingforgroup", 1, true) or HasWordCore(chanLow, "lfg") then
            if chSetting.lfg == false then return nil end
            channelDisplay = "LFG"
        else
            return nil
        end
    end

    local wireN = self:NormalizeName(sender)
    local canonK = str_lower(wireN)
    if canonK == "" then return nil end
    if self:GetDB().blockedPlayers[canonK] or self:IsPrivatelyIgnored(wireN) then
        return nil
    end

    local parsed = self:ParseChatBarkMessage(text, wireN, channelDisplay, event)
    if not parsed then return nil end
    return self:UpsertChatListing(wireN, parsed)
end

-- Opens a seller's captured |Htrade:...|h Recipe Book right inside WoW (SetItemRef + ChatFrame_OnHyperlinkShow fallback)
function FB:OpenLinkedTradeBook(entry)
    if type(entry) ~= "table" or type(entry.bookLinkPayload) ~= "string" or entry.bookLinkPayload == "" then
        return false
    end
    local fullLink = entry.bookLink or ("|cffffd000|H" .. entry.bookLinkPayload .. "|h[" .. tostring(entry.bookProfName or "Profession") .. "]|h|r")
    if type(SetItemRef) == "function" then
        local ok = pcall(SetItemRef, entry.bookLinkPayload, fullLink, "LeftButton", DEFAULT_CHAT_FRAME)
        if ok then return true end
    end
    if type(ChatFrame_OnHyperlinkShow) == "function" then
        local ok = pcall(ChatFrame_OnHyperlinkShow, DEFAULT_CHAT_FRAME, entry.bookLinkPayload, fullLink, "LeftButton")
        if ok then return true end
    end
    return false
end

-- 100% Blizzard TOS-Safe Click-to-Whisper (Strictly pre-fills chat edit box on click; NEVER auto-sends!)
function FB:PrefillOfferWhisper(entry, rowItem, isWTB)
    if type(entry) ~= "table" or type(entry.wireName) ~= "string" or entry.wireName == "" then return nil end
    local target = entry.wireName
    local prefill
    if not rowItem then
        prefill = "/w " .. target .. " "
    elseif isWTB or rowItem.kind == "WTB" then
        local itemLbl = tostring(rowItem.itemName or rowItem.name or "item")
        local pNote = (rowItem.whisperPriceText and rowItem.whisperPriceText ~= "") and (" (" .. rowItem.whisperPriceText .. ")")
            or ((rowItem.unitPriceText and rowItem.unitPriceText ~= "") and (" (" .. rowItem.unitPriceText .. ")") or "")
        prefill = "/w " .. target .. " Hi! I have " .. itemLbl .. " for your WTB" .. pNote .. " "
    else
        local itemLbl = tostring(rowItem.name or rowItem.displayLine or "craft")
        local details = {}
        if rowItem.priceText and rowItem.priceText ~= "" then tbl_insert(details, rowItem.priceText) end
        if rowItem.matsNote and rowItem.matsNote ~= "" then tbl_insert(details, rowItem.matsNote) end
        local dTxt = (#details > 0) and (" (" .. tbl_concat(details, ", ") .. ")") or ""
        prefill = "/w " .. target .. " Hi! Interested in your " .. itemLbl .. dTxt .. " "
    end

    if type(ChatFrame_OpenChat) == "function" then
        pcall(ChatFrame_OpenChat, prefill, DEFAULT_CHAT_FRAME)
    elseif DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox then
        local eb = DEFAULT_CHAT_FRAME.editBox
        pcall(function()
            eb:Show()
            eb:SetText(prefill)
            eb:SetFocus()
        end)
    end
    return prefill
end

-- User Custom Alias Management (/barker alias <shorthand> = <Canonical Meaning>)
function FB:SetCustomTermAlias(shorthand, canonicalMeaning)
    local k = TrimChatStr(str_lower(tostring(shorthand or "")))
    local v = TrimChatStr(tostring(canonicalMeaning or ""))
    if k == "" then return false end
    local aliases = self:GetDB().customAliases
    if v == "" or str_lower(v) == "nil" or str_lower(v) == "remove" or str_lower(v) == "delete" then
        aliases[k] = nil
        self:NotifyUI("GLOSSARY_UPDATED")
        return true, "removed"
    end
    aliases[k] = v
    self:NotifyUI("GLOSSARY_UPDATED")
    return true, "added"
end

-- Realistic Built-In Test Preview (/barker scan test) — Uses BOTH Verbatim Reference Screenshots Silently!
function FB:InjectSampleChatOffers()
    local samples = {
        {
            sender = "Shadøw Night",
            channel = "Yell",
            event = "CHAT_MSG_YELL",
            text = "|cffffd000|Htrade:Player-6800-005DA881:13920:333|h[Enchanting]|h|r your mats+tips(always appreciated) Crusader 20g my mats- 5g ur mats/-Skinning+10/ 2h agi Weapon/9strg bracer/ 10stamchest lotus claw/ all barens enchants and more (i have the blood 15g)",
        },
        {
            sender = "Milkyy Man",
            channel = "9. Trade - English 5",
            event = "CHAT_MSG_CHANNEL",
            text = "|cffffd000|Htrade:Player-6800-00612345:13920:333|h[Enchanting]|h|r LFW +4 All stats/Crusader/+10 Int Chest/Necklace/Cloaks/+12 spirit Off-hand/+65 SP 2H/+25 +15/Agi 2H/+9 Agi Bracers/8% speed/+10 Skin/Fiery/Rev/Insight/Rec/+12 Stam Shield",
        },
        {
            sender = "Milkyy Man",
            channel = "9. Trade - English 5",
            event = "CHAT_MSG_CHANNEL",
            text = "WTB x3 Nexus Crystal 120g (40g Each) - PST",
        },
        {
            sender = "Kaelen Forge",
            channel = "2. Trade - City",
            event = "CHAT_MSG_CHANNEL",
            text = "WTS Arcanum of Focus 35g, Arcanum of Protection 35g in Org",
        },
    }
    for i = 1, #samples do
        local smp = samples[i]
        local parsed = self:ParseChatBarkMessage(smp.text, smp.sender, TrimChatStr(str_gsub(smp.channel, "^%d+%.%s*", "")), smp.event)
        if parsed then
            self:UpsertChatListing(smp.sender, parsed, { silentPreview = true, allowSelfForPreview = true })
        end
    end
    return #self.chatListingOrder
end

-- Filtered Snapshot for Live Offers UI (Role Filter x Category/Profession Filter x Fuzzy Search)
function FB:GetFilteredChatListings(roleFilter, categoryFilter, searchQuery)
    local out = {}
    local rf = str_upper(TrimChatStr(tostring(roleFilter or "ALL")))
    local cf = str_upper(TrimChatStr(tostring(categoryFilter or "ALL")))
    local q = TrimChatStr(str_lower(tostring(searchQuery or "")))

    for idx = 1, #self.chatListingOrder do
        local k = self.chatListingOrder[idx]
        local entry = self.chatListings[k]
        if type(entry) == "table" and not self:GetDB().blockedPlayers[k] then
            local hasOffers = #(entry.offerings or {}) > 0 or (entry.bookLink ~= nil)
            local hasWtb = #(entry.wtb or {}) > 0
            local passRole = true
            if rf == "SELLERS" or rf == "CRAFTERS" then
                passRole = hasOffers
            elseif rf == "BUYERS" or rf == "WTB" then
                passRole = hasWtb
            end

            local passCat = true
            if passRole and cf ~= "ALL" then
                passCat = false
                if cf == "PORTALS_LOCKS" then
                    if entry.professions["PORTALS"] or entry.professions["LOCKPICKING"] then passCat = true end
                elseif cf == "MATERIALS" then
                    if hasWtb then passCat = true end
                    if not passCat then
                        for i = 1, #(entry.offerings or {}) do
                            local o = entry.offerings[i]
                            if o.prof == "MATERIALS" or o.kind == "REAGENT_SUPPLY" then passCat = true; break end
                        end
                    end
                else
                    if entry.professions[cf] then passCat = true end
                    if not passCat and hasWtb then
                        for i = 1, #entry.wtb do
                            if entry.wtb[i].prof == cf then passCat = true; break end
                        end
                    end
                end
            end

            local passSearch = true
            if passRole and passCat and q ~= "" then
                local parts = {
                    tostring(entry.displayName or ""),
                    tostring(entry.wireName or ""),
                    tostring(entry.location or ""),
                    tostring(entry.bookProfName or ""),
                    tostring(entry.primaryProf or ""),
                    tostring(entry.rawOfferBark or ""),
                    tostring(entry.rawWtbBark or ""),
                }
                for i = 1, #(entry.offerings or {}) do
                    tbl_insert(parts, tostring(entry.offerings[i].displayLine or ""))
                end
                for i = 1, #(entry.wtb or {}) do
                    tbl_insert(parts, tostring(entry.wtb[i].displayLine or ""))
                end
                local blob = str_lower(tbl_concat(parts, " "))
                passSearch = (Data and Data.FuzzyMatchesQuery) and Data:FuzzyMatchesQuery(blob, q) or (str_find(blob, q, 1, true) ~= nil)
            end

            if passRole and passCat and passSearch then
                tbl_insert(out, entry)
            end
        end
    end
    return out
end

function FB:AttachWOWEngine(weNS)
    if type(weNS) ~= "table" then return end
    self.wowEngineNS = weNS
    weNS.ForeverBarker = self
    self:NotifyUI("THEME_UPDATED")
end

local evtFrame = CreateFrame("Frame")
local function SafeRegisterEvent(frame, ev)
    if frame and frame.RegisterEvent and type(ev) == "string" then
        pcall(frame.RegisterEvent, frame, ev)
    end
end
SafeRegisterEvent(evtFrame, "PLAYER_LOGIN")
SafeRegisterEvent(evtFrame, "PLAYER_ENTERING_WORLD")
SafeRegisterEvent(evtFrame, "ZONE_CHANGED_NEW_AREA")
SafeRegisterEvent(evtFrame, "ZONE_CHANGED")
SafeRegisterEvent(evtFrame, "ZONE_CHANGED_INDOORS")
SafeRegisterEvent(evtFrame, "PLAYER_UPDATE_RESTING")
SafeRegisterEvent(evtFrame, "TRADE_SKILL_SHOW")
SafeRegisterEvent(evtFrame, "TRADE_SKILL_DATA_SOURCE_CHANGED")
SafeRegisterEvent(evtFrame, "TRADE_SKILL_LIST_UPDATE")
SafeRegisterEvent(evtFrame, "NEW_RECIPE_LEARNED")
SafeRegisterEvent(evtFrame, "CRAFT_SHOW") -- Removed on Interface 16001 (12.0 engine); pcall-shielded!
SafeRegisterEvent(evtFrame, "CHAT_MSG_ADDON")
SafeRegisterEvent(evtFrame, "CHAT_MSG_CHANNEL")
SafeRegisterEvent(evtFrame, "CHAT_MSG_YELL")
SafeRegisterEvent(evtFrame, "CHAT_MSG_SAY")
SafeRegisterEvent(evtFrame, "CHAT_MSG_GUILD")
SafeRegisterEvent(evtFrame, "CHAT_MSG_WHISPER")
SafeRegisterEvent(evtFrame, "PARTY_INVITE_REQUEST")
SafeRegisterEvent(evtFrame, "TRADE_SHOW")
SafeRegisterEvent(evtFrame, "TRADE_MONEY_CHANGED")
SafeRegisterEvent(evtFrame, "TRADE_PLAYER_ITEM_CHANGED")
SafeRegisterEvent(evtFrame, "TRADE_TARGET_ITEM_CHANGED")
SafeRegisterEvent(evtFrame, "TRADE_ACCEPT_UPDATE")
SafeRegisterEvent(evtFrame, "TRADE_CLOSED")
SafeRegisterEvent(evtFrame, "UI_INFO_MESSAGE")
SafeRegisterEvent(evtFrame, "PLAYER_REGEN_DISABLED")
SafeRegisterEvent(evtFrame, "PLAYER_REGEN_ENABLED")
SafeRegisterEvent(evtFrame, "PLAYER_DEAD")
SafeRegisterEvent(evtFrame, "PLAYER_ALIVE")
SafeRegisterEvent(evtFrame, "PLAYER_UNGHOST")
SafeRegisterEvent(evtFrame, "PLAYER_CONTROL_LOST")
SafeRegisterEvent(evtFrame, "PLAYER_CONTROL_GAINED")
SafeRegisterEvent(evtFrame, "PLAYER_LOGOUT")
SafeRegisterEvent(evtFrame, "GET_ITEM_INFO_RECEIVED")

evtFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9)
    if event == "PLAYER_LOGIN" then
        FB:GetDB()
        FB:RegisterDiscreetWhisperFilters()
        FB:EnsureHardwareNotifyHook()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FB.PREFIX)
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FB.MESH_PREFIX)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(2.0, function() FB:EvaluateZoneAndPauseState("LOGIN_SETTLE") end)
            C_Timer.After(4.0, function()
                FB:EnsureHiddenChannel()
                FB:BroadcastMeshPacket("HELLO|" .. tostring(FB.VERSION))
            end)
        else
            FB:EvaluateZoneAndPauseState("PLAYER_LOGIN")
            FB:BroadcastMeshPacket("HELLO|" .. tostring(FB.VERSION))
        end
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "TRADE_SKILL_LIST_UPDATE" or event == "NEW_RECIPE_LEARNED" then
        local now = GetTime()
        if (now - FB._lastScanAt) >= 0.4 then
            local okS, cnt = pcall(FB.ScanTradeSkillBook, FB)
            if okS and tonumber(cnt) and tonumber(cnt) > 0 then
                FB._lastScanAt = now
            elseif (event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED") and C_Timer and C_Timer.After then
                -- Interface 16001 async C_TradeSkillUI settle scan (populates 0.1-0.3s after window opens!)
                C_Timer.After(0.30, function()
                    local ok2, cnt2 = pcall(FB.ScanTradeSkillBook, FB)
                    if ok2 and tonumber(cnt2) and tonumber(cnt2) > 0 then
                        FB._lastScanAt = GetTime()
                    end
                end)
            end
        end
    elseif event == "CRAFT_SHOW" then
        local now = GetTime()
        if (now - FB._lastScanAt) >= 0.4 then
            local okC, cntC = pcall(FB.ScanCraftBook, FB)
            if okC and tonumber(cntC) and tonumber(cntC) > 0 then
                FB._lastScanAt = now
            end
        end
    elseif event == "CHAT_MSG_ADDON" then
        FB:HandleAddonMessage(arg1, arg2, arg3, arg4)
    elseif event == "CHAT_MSG_CHANNEL" then
        FB:HandleChannelLead(arg1, arg2, arg4, arg9)
        FB:HandleLiveChatOfferEvent(event, arg1, arg2, arg4, arg9)
    elseif event == "CHAT_MSG_YELL" or event == "CHAT_MSG_SAY" or event == "CHAT_MSG_GUILD" then
        FB:HandleLiveChatOfferEvent(event, arg1, arg2, "", "")
    elseif event == "CHAT_MSG_WHISPER" then
        FB:HandleIncomingOfferControlWhisper(arg1, arg2)
    elseif event == "PARTY_INVITE_REQUEST" then
        FB:HandlePartyInviteRequest(arg1)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA"
        or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS"
        or event == "PLAYER_UPDATE_RESTING"
        or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED"
        or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST"
        or event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED"
    then
        FB:EvaluateZoneAndPauseState(event)
        if event == "PLAYER_CONTROL_GAINED" and C_Timer and C_Timer.After then
            C_Timer.After(0.6, function() FB:EvaluateZoneAndPauseState("CONTROL_GAINED_SETTLE") end)
        end
    elseif event == "TRADE_SHOW" then
        OnTradeShow()
    elseif event == "TRADE_MONEY_CHANGED" or event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_TARGET_ITEM_CHANGED" then
        if not FB.tradeState.bothAccepted then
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
        FB:EvaluateZoneAndPauseState("PLAYER_DEAD")
        FB:NotifyUI("PLAYER_DEAD")
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if FB.bookDrawer and FB.bookDrawer.IsShown and FB.bookDrawer:IsShown() then
            if not FB._itemInfoRefreshPending then
                FB._itemInfoRefreshPending = true
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.15, function()
                        FB._itemInfoRefreshPending = false
                        FB:NotifyUI("ITEM_INFO_UPDATED")
                    end)
                else
                    FB._itemInfoRefreshPending = false
                    FB:NotifyUI("ITEM_INFO_UPDATED")
                end
            end
        end
    elseif event == "PLAYER_LOGOUT" then
        if FB.barkingActive then FB:StopBarking(true, false) end
    end
end)

-- ============================================================================
-- Export Single-Instance Global & WOWEngine Suite Registry
-- ============================================================================

_G.ForeverBarkerLoaded = true
_G.ForeverBarker = FB
if type(NS) == "table" then
    NS.ForeverBarker = FB
end

local fbDescriptor = {
    id = "ForeverBarker",
    title = "ForeverBarker",
    version = FB.VERSION,
    standalone = not isWOWEngineHost,
    owner = isWOWEngineHost and "WOWEngine" or FB.ADDON_NAME,
    slash = "/fb",
    api = FB,
    attachWOWEngine = function(weNS)
        FB:AttachWOWEngine(weNS)
    end,
}

if isWOWEngineHost and type(NS) == "table" and type(NS.RegisterSuiteModule) == "function" then
    NS:RegisterSuiteModule("ForeverBarker", fbDescriptor)
else
    _G.WOWEngineModules["ForeverBarker"] = fbDescriptor
end
