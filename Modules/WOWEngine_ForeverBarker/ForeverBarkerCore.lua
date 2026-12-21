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
local str_lower, str_upper, str_find, str_sub, str_gsub, str_match, str_format =
    string.lower, string.upper, string.find, string.sub, string.gsub, string.match, string.format
local math_floor, math_max, math_min, math_random = math.floor, math.max, math.min, math.random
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
FB.VERSION = "1.5.0.01"
FB.ADDON_NAME = addonName or "ForeverBarker"
FB.IS_WOWENGINE_HOST = isWOWEngineHost
FB.PREFIX = "FBARK1"
FB.MAX_LEADERBOARD = 100
FB.MAX_TOP_RECIPES = 60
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
    if prefix ~= self.PREFIX then return end
    local senderShort = self:NormalizeName(sender)
    if senderShort == "" then return end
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
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FB.PREFIX)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(2.0, function() FB:EvaluateZoneAndPauseState("LOGIN_SETTLE") end)
            C_Timer.After(4.0, function() FB:EnsureHiddenChannel() end)
        else
            FB:EvaluateZoneAndPauseState("PLAYER_LOGIN")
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
