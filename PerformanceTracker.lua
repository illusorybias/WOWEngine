local addonName, NS = ...
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

NS.PerformanceTracker = NS.PerformanceTracker or {}
local PT = NS.PerformanceTracker

PT.initialized = false
PT.hudBarFrame = nil
PT.hudPills = {}
PT.hudFrames = {}
PT.hudConfigFrame = nil
PT.hudContextMenu = nil
PT.graphFrame = nil
PT.matrixFrame = nil

-- Active UI state
PT.graphMetric = "gold"      -- "xp", "gold", "quests", "time"
PT.graphTimeframe = "hour"   -- "hour", "day", "week", "month", "3month", "mtd", "ytd", "all"
PT.graphScope = "account"    -- "account" or character key
PT.graphDeepDive = false

PT.matrixTimeframe = "day"   -- "hour", "day", "week", "month", "3month", "mtd", "ytd", "all"
PT.matrixSortKey = "gold_hr" -- "gold_hr", "xp_hr", "gold_total", "quests_hr", "active", "name"

-- Live runtime session & attribution state (in-memory only)
PT.session = {
    startedAt = 0,
    xp = 0,
    levelUps = 0,
    gAuc = 0,
    gLoot = 0,
    gQuest = 0,
    gTrade = 0,
    gTotal = 0,
    gNet = 0,
    quests = 0,
    activeSec = 0,
    afkSec = 0,
    matsCopper = 0,
    matsItems = 0,
}

local lastXP = nil
local lastXPMax = nil
local lastLevel = nil
local lastMoney = nil
local lastTickTime = nil
local lastActivityTime = nil
local isUnitAFK = false
local isAHOpen = false
local isMailOpen = false
local isTradeOpen = false
local isLootOpen = false

-- Pending gold-source attribution hints (reconciled cleanly on PLAYER_MONEY, never double-counted)
local pendingAuctionUntil = 0
local pendingAuctionCopper = 0
local lastInboxAuctionCopper = 0
local pendingLootUntil = 0
local pendingLootCopper = 0
local pendingQuestUntil = 0
local pendingQuestCopper = 0
local pendingTradeUntil = 0
local pendingTradeTargetCopper = 0
local pendingLevelUpFromMax = nil
local recentQuestTurnIns = {}

-- Constants
local TICK_INTERVAL = 3
local DEFAULT_IDLE_THRESHOLD = 120
local PRUNE_MIN5_SEC = 72 * 3600       -- 72 hours of 5-minute buckets
local PRUNE_HOURLY_SEC = 14 * 86400    -- 14 days of hourly buckets
local PRUNE_DAILY_SEC = 400 * 86400    -- ~13 months of daily buckets

local TIMEFRAMES = {
    { key = "hour",   label = "Hour",    short = "1H" },
    { key = "day",    label = "Day",     short = "1D" },
    { key = "week",   label = "Week",    short = "1W" },
    { key = "month",  label = "Month",   short = "1M" },
    { key = "3month", label = "3 Month", short = "3M" },
    { key = "mtd",    label = "MTD",     short = "MTD" },
    { key = "ytd",    label = "YTD",     short = "YTD" },
    { key = "all",    label = "All Time",short = "ALL" },
}

local METRICS = {
    { key = "xp",     label = "XP & Rate",      color = { 0.58, 0.36, 0.96, 0.95 }, hex = "|cff9b59ff" },
    { key = "gold",   label = "Gold & Sources", color = { 0.961, 0.651, 0.137, 0.95 }, hex = "|cfff5a623" },
    { key = "quests", label = "Quests & Pace",  color = { 0.22, 0.68, 0.96, 0.95 }, hex = "|cff38aef5" },
    { key = "time",   label = "Active vs AFK",  color = { 0.20, 0.80, 0.45, 0.95 }, hex = "|cff33cc73" },
}

local GOLD_SOURCE_COLORS = {
    auc   = { r = 0.961, g = 0.651, b = 0.137, hex = "|cfff5a623", label = "Auction" },
    loot  = { r = 0.180, g = 0.800, b = 0.443, hex = "|cff2ecc71", label = "Loot" },
    quest = { r = 0.204, g = 0.596, b = 0.859, hex = "|cff3498db", label = "Quest" },
    trade = { r = 0.698, g = 0.400, b = 1.000, hex = "|cffb266ff", label = "Trade" },
    other = { r = 0.580, g = 0.650, b = 0.740, hex = "|cff94a6bd", label = "Other" },
}

local HUD_COUNTER_DEFS = {
    { id = "xp_hr",      label = "XP / hr",      short = "XP/hr",  metric = "xp",     defaultOn = true,  defX = -18, defY = -120 },
    { id = "gold_hr",    label = "Gold / hr",    short = "G/hr",   metric = "gold",   defaultOn = true,  defX = -18, defY = -152 },
    { id = "gold_auc",   label = "Auction Gold", short = "AH",     metric = "gold",   defaultOn = false, defX = -18, defY = -184 },
    { id = "gold_loot",  label = "Loot Gold",    short = "Loot",   metric = "gold",   defaultOn = false, defX = -18, defY = -216 },
    { id = "gold_quest", label = "Quest Gold",   short = "Qst G",  metric = "gold",   defaultOn = false, defX = -18, defY = -248 },
    { id = "gold_trade", label = "Trade Gold",   short = "Trade",  metric = "gold",   defaultOn = false, defX = -18, defY = -280 },
    { id = "quests_hr",  label = "Quests / hr",   short = "Qst/hr", metric = "quests", defaultOn = true,  defX = -18, defY = -312 },
    { id = "afk_time",   label = "AFK / Idle %",  short = "Idle",   metric = "time",   defaultOn = true,  defX = -18, defY = -344 },
    { id = "mats_val",   label = "Gathered Mats", short = "Mats",   metric = "gold",   defaultOn = false, defX = -18, defY = -376 },
}

local HUD_DEF_BY_ID = {}
for _, d in ipairs(HUD_COUNTER_DEFS) do
    HUD_DEF_BY_ID[d.id] = d
end

local CLASS_COLORS = {
    WARRIOR     = "ffc79c6e", PALADIN     = "fff58cba", HUNTER      = "ffabd473",
    ROGUE       = "fffff569", PRIEST      = "ffffffff", DEATHKNIGHT = "ffc41f3b",
    SHAMAN      = "ff0070de", MAGE        = "ff69ccf0", WARLOCK     = "ff9482c9",
    MONK        = "ff00ff96", DRUID       = "ffff7d0a", DEMONHUNTER = "ffa330c9",
    EVOKER      = "ff33937f",
}

-- ============================================================
-- NIL-SAFE HELPERS & FORMATTING
-- ============================================================

local function SafeNow()
    if type(time) == "function" then
        local ok, t = pcall(time)
        if ok and type(t) == "number" and t > 0 then return t end
    end
    return 0
end

local function SafeGetTime()
    if type(GetTime) == "function" then
        local ok, t = pcall(GetTime)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

local function SafeNum(val)
    if val == nil then return nil end
    if C and type(C.IsSecret) == "function" and C.IsSecret(val) then return nil end
    return tonumber(val)
end

local function SafePlayerXP()
    local xp = (type(UnitXP) == "function") and SafeNum(select(2, pcall(UnitXP, "player"))) or nil
    local xpMax = (type(UnitXPMax) == "function") and SafeNum(select(2, pcall(UnitXPMax, "player"))) or nil
    local lvl = (type(UnitLevel) == "function") and SafeNum(select(2, pcall(UnitLevel, "player"))) or nil
    return xp, xpMax, lvl
end

local function SafePlayerMoney()
    if type(GetMoney) ~= "function" then return nil end
    local ok, m = pcall(GetMoney)
    if not ok then return nil end
    return SafeNum(m)
end

local function SafeUnitIsAFK()
    if type(UnitIsAFK) ~= "function" then return false end
    local ok, flag = pcall(UnitIsAFK, "player")
    if not ok or flag == nil then return false end
    if C and type(C.IsSecret) == "function" and C.IsSecret(flag) then return false end
    return flag == true or flag == 1
end

local function SafePlayerMoving()
    if type(GetUnitSpeed) == "function" then
        local ok, spd = pcall(GetUnitSpeed, "player")
        if ok then
            local n = SafeNum(spd)
            if n and n > 0.05 then return true end
        end
    end
    return false
end

local function GetCharIdentity()
    local name = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or nil
    if not name or name == "" then
        if type(UnitName) == "function" then
            local ok, n = pcall(UnitName, "player")
            if ok and type(n) == "string" and n ~= "" then name = n end
        end
    end
    name = name or "Player"
    local realm, faction = "UnknownRealm", "Neutral"
    if NS and type(NS.GetContextKeys) == "function" then
        realm, faction = NS:GetContextKeys()
    end
    local classToken = "UNKNOWN"
    if type(UnitClass) == "function" then
        local ok, _, tok = pcall(UnitClass, "player")
        if ok and type(tok) == "string" and tok ~= "" then classToken = tok end
    end
    local _, _, lvl = SafePlayerXP()
    local key = name .. " - " .. tostring(realm or "UnknownRealm")
    return key, name, realm, faction, classToken, lvl or 1
end

local function GetClassHex(tok)
    if type(tok) ~= "string" then return "ffffd100" end
    return CLASS_COLORS[string.upper(tok)] or "ffffd100"
end

local function FormatCompactNumber(n)
    n = tonumber(n) or 0
    local sign = (n < 0) and "-" or ""
    local a = math.abs(n)
    if a >= 1000000 then
        return string.format("%s%.2fM", sign, a / 1000000)
    elseif a >= 10000 then
        return string.format("%s%.1fk", sign, a / 1000)
    elseif a >= 1000 then
        return string.format("%s%.2fk", sign, a / 1000)
    end
    return string.format("%s%d", sign, math.floor(a + 0.5))
end

local function FormatCompactGold(copper, withColor)
    copper = tonumber(copper) or 0
    local sign = (copper < 0) and "-" or ""
    local a = math.abs(copper)
    local out
    if a >= 10000000 then -- >= 1000g
        out = string.format("%s%.1fk g", sign, a / 10000000)
    elseif a >= 100000 then -- >= 10g
        out = string.format("%s%.1fg", sign, a / 10000)
    elseif a >= 10000 then -- >= 1g
        out = string.format("%s%.2fg", sign, a / 10000)
    elseif a >= 100 then -- >= 1s
        out = string.format("%s%.1fs", sign, a / 100)
    else
        out = string.format("%s%dc", sign, math.floor(a + 0.5))
    end
    if withColor then
        if copper < 0 then return "|cffff5555" .. out .. "|r" end
        return "|cfff5a623" .. out .. "|r"
    end
    return out
end

local function FormatDuration(sec)
    sec = math.max(0, math.floor((tonumber(sec) or 0) + 0.5))
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h >= 100 then
        return string.format("%dh", h)
    elseif h > 0 then
        return string.format("%dh %02dm", h, m)
    elseif m > 0 then
        return string.format("%dm %02ds", m, s)
    end
    return string.format("%ds", s)
end

local function ApplyBlueGoldBackdrop(f, alphaOverride, opts)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        local regOpts = type(opts) == "table" and opts or {}
        if regOpts.kind == nil then regOpts.kind = "window" end
        if alphaOverride ~= nil and regOpts.alpha == nil then regOpts.alpha = tonumber(alphaOverride) end
        NS.Theme:RegisterFrame(f, regOpts)
        return
    end
    local bgAlpha = tonumber(alphaOverride) or 0.96
    if f.SetBackdrop then
        local ok = pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.039, 0.098, 0.184, bgAlpha)
            f:SetBackdropBorderColor(0.961, 0.651, 0.137, 1.0)
        end)
        if ok then return end
    end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then
        bg:SetColorTexture(0.039, 0.098, 0.184, bgAlpha)
    end
end

local function StyleThickOutline(fs, size, text)
    if type(fs) ~= "table" or not fs.SetText then return end
    local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    if type(fs.GetFont) == "function" then
        local okF, p = pcall(fs.GetFont, fs)
        if okF and type(p) == "string" and p ~= "" then fontPath = p end
    end
    if type(fs.SetFont) == "function" then
        pcall(fs.SetFont, fs, fontPath, tonumber(size) or 14, "THICKOUTLINE")
    end
    if text ~= nil then
        fs:SetText(tostring(text))
    end
end

local function FitBtnText(btn, label, padX, autoResize, minW, maxW)
    if type(btn) ~= "table" or not btn.SetText then return 0 end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return (btn.GetWidth and btn:GetWidth()) or 80 end
    local p = tonumber(padX) or 10
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", p, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -p, 0)
    fs:SetJustifyH("CENTER")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
    local rawW = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
        or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 60
    if autoResize and type(btn.SetWidth) == "function" then
        local desired = math.ceil(rawW) + (p * 2) + 4
        if tonumber(minW) and desired < tonumber(minW) then desired = tonumber(minW) end
        if tonumber(maxW) and desired > tonumber(maxW) then desired = tonumber(maxW) end
        btn:SetWidth(desired)
        return desired
    end
    return (btn.GetWidth and btn:GetWidth()) or (math.ceil(rawW) + p * 2)
end

-- Shorten a long character or scope label cleanly so it fits inside a dynamic-width button without ugly mid-letter clipping
local function ShortenLabelToWidth(btn, prefix, rawText, maxBtnW, padX)
    local p = tonumber(padX) or 12
    local fullText = tostring(prefix or "") .. tostring(rawText or "")
    if type(btn) ~= "table" or not btn.SetText then return fullText end
    btn:SetText(fullText)
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return fullText end
    local avail = math.max(48, (tonumber(maxBtnW) or (btn.GetWidth and btn:GetWidth()) or 140) - (p * 2) - 4)
    local sw = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
        or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
    if sw <= avail then
        return fullText
    end
    local s = tostring(rawText or "")
    local len = #s
    while len > 4 do
        len = len - 1
        local cand = tostring(prefix or "") .. string.sub(s, 1, len) .. ".."
        btn:SetText(cand)
        local cw = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
            or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
        if cw <= avail then
            return cand
        end
    end
    return tostring(prefix or "") .. string.sub(s, 1, 4) .. ".."
end

local function GetActiveThemeSpec()
    if NS and NS.Theme and type(NS.Theme.GetCurrent) == "function" then
        return NS.Theme:GetCurrent()
    end
    return {
        id = "default",
        stripBgColor  = { 0.05, 0.13, 0.27, 0.98 },
        barTrackColor = { 0.07, 0.12, 0.22, 0.98 },
        gridLineColor = { 0.24, 0.38, 0.62, 0.42 },
        rowEvenColor  = { 0.04, 0.09, 0.19, 0.92 },
        rowOddColor   = { 0.05, 0.12, 0.23, 0.92 },
        rowHighlightBg = { 0.08, 0.21, 0.42, 0.98 },
    }
end

local function AnchorTooltipOutside(owner, parentFrame)
    if not GameTooltip or not owner then return end
    if parentFrame and type(parentFrame.GetRight) == "function" and type(parentFrame.GetLeft) == "function" then
        local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
        local mRight = parentFrame:GetRight() or 0
        local mLeft = parentFrame:GetLeft() or 0
        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        if (uiW - mRight) >= 270 or (uiW - mRight) >= mLeft then
            GameTooltip:SetPoint("TOPLEFT", parentFrame, "TOPRIGHT", 8, -16)
        else
            GameTooltip:SetPoint("TOPRIGHT", parentFrame, "TOPLEFT", -8, -16)
        end
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
end

-- ============================================================
-- 1. SAVEDVARIABLES STORAGE & TIME-BUCKETED ROLLUPS
-- ============================================================

local function NewBucket()
    return {
        xp = 0,
        levelUps = 0,
        gAuc = 0,
        gLoot = 0,
        gQuest = 0,
        gTrade = 0,
        gTotal = 0,
        gNet = 0,
        quests = 0,
        activeSec = 0,
        afkSec = 0,
    }
end

local function AddIntoBucket(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then return end
    dst.xp        = (dst.xp or 0)        + (tonumber(src.xp) or 0)
    dst.levelUps  = (dst.levelUps or 0)  + (tonumber(src.levelUps) or 0)
    dst.gAuc      = (dst.gAuc or 0)      + (tonumber(src.gAuc) or 0)
    dst.gLoot     = (dst.gLoot or 0)     + (tonumber(src.gLoot) or 0)
    dst.gQuest    = (dst.gQuest or 0)    + (tonumber(src.gQuest) or 0)
    dst.gTrade    = (dst.gTrade or 0)    + (tonumber(src.gTrade) or 0)
    dst.gTotal    = (dst.gTotal or 0)    + (tonumber(src.gTotal) or 0)
    dst.gNet      = (dst.gNet or 0)      + (tonumber(src.gNet) or 0)
    dst.quests    = (dst.quests or 0)    + (tonumber(src.quests) or 0)
    dst.activeSec = (dst.activeSec or 0) + (tonumber(src.activeSec) or 0)
    dst.afkSec    = (dst.afkSec or 0)    + (tonumber(src.afkSec) or 0)
end

local function DateKeyFromTs(ts)
    local d = date("*t", ts)
    if type(d) ~= "table" then return "1970-01-01" end
    return string.format("%04d-%02d-%02d", d.year or 1970, d.month or 1, d.day or 1)
end

local function MonthKeyFromTs(ts)
    local d = date("*t", ts)
    if type(d) ~= "table" then return "1970-01" end
    return string.format("%04d-%02d", d.year or 1970, d.month or 1)
end

local function ParseDateKeyTs(dayKey)
    local y, m, d = string.match(tostring(dayKey or ""), "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then return nil end
    local ok, ts = pcall(time, { year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12, min = 0, sec = 0 })
    return (ok and type(ts) == "number") and ts or nil
end

function PT:EnsureDB()
    if NS and type(NS.EnsureDB) == "function" then
        NS:EnsureDB()
    end
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.performance) ~= "table" then
        WOWEngineDB.performance = {}
    end
    local db = WOWEngineDB.performance
    if type(db.chars) ~= "table" then db.chars = {} end
    if type(db.settings) ~= "table" then db.settings = {} end
    if type(db.settings.idleThreshold) ~= "number" or db.settings.idleThreshold < 30 then
        db.settings.idleThreshold = DEFAULT_IDLE_THRESHOLD
    end
    if type(db.hud) ~= "table" then db.hud = {} end
    if db.hud.enabled == nil then db.hud.enabled = false end
    if db.hud.locked == nil then db.hud.locked = false end
    -- FU-027: Default HUD layout = "top" (centered between mid-screen and right edge at top);
    -- toggleable to "side" (right-screen-side clear of Minimap & Questie) + collapsible small bar mode.
    if db.hud.layoutMode ~= "top" and db.hud.layoutMode ~= "side" then
        db.hud.layoutMode = "top"
    end
    if db.hud.collapsed == nil then db.hud.collapsed = false end
    -- ERR-021 / FU-027: User-selected counter displayed when HUD is minimized (persisted across /reload)
    if type(db.hud.minimizedCounterId) ~= "string" or not HUD_DEF_BY_ID[db.hud.minimizedCounterId] then
        db.hud.minimizedCounterId = "gold_hr"
    end
    if type(db.hud.topPos) ~= "table" then db.hud.topPos = nil end
    if type(db.hud.sidePos) ~= "table" then db.hud.sidePos = nil end
    -- FU-019: Persisted gathered reagent/material valuation ledger across sessions & /reload
    if type(db.gathered) ~= "table" then db.gathered = {} end
    if type(db.gathered.totalCopper) ~= "number" then db.gathered.totalCopper = 0 end
    if type(db.gathered.totalItems) ~= "number" then db.gathered.totalItems = 0 end
    if type(db.gathered.byChar) ~= "table" then db.gathered.byChar = {} end
    if type(db.gathered.byItem) ~= "table" then db.gathered.byItem = {} end
    if type(db.hud.counters) ~= "table" then db.hud.counters = {} end
    for _, def in ipairs(HUD_COUNTER_DEFS) do
        if type(db.hud.counters[def.id]) ~= "table" then
            db.hud.counters[def.id] = {
                enabled = def.defaultOn,
                scope = "char", -- "char" or "account"
                point = "TOPRIGHT",
                relPoint = "TOPRIGHT",
                x = def.defX,
                y = def.defY,
            }
        else
            local cCfg = db.hud.counters[def.id]
            if cCfg.enabled == nil then cCfg.enabled = def.defaultOn end
            if cCfg.scope ~= "char" and cCfg.scope ~= "account" then cCfg.scope = "char" end
            if type(cCfg.point) ~= "string" then cCfg.point = "TOPRIGHT" end
            if type(cCfg.relPoint) ~= "string" then cCfg.relPoint = "TOPRIGHT" end
            if type(cCfg.x) ~= "number" then cCfg.x = def.defX end
            if type(cCfg.y) ~= "number" then cCfg.y = def.defY end
        end
    end
    return db
end

function PT:GetOrCreateCurrentCharRecord()
    local db = PT:EnsureDB()
    local key, name, realm, faction, classToken, lvl = GetCharIdentity()
    local rec = db.chars[key]
    if type(rec) ~= "table" then
        rec = {
            key = key,
            name = name,
            realm = realm,
            faction = faction,
            class = classToken,
            level = lvl,
            lastSeen = SafeNow(),
            totals = NewBucket(),
            min5 = {},
            hourly = {},
            daily = {},
            monthly = {},
        }
        db.chars[key] = rec
    else
        rec.key = key
        rec.name = name
        rec.realm = realm
        rec.faction = faction
        rec.class = classToken
        rec.level = lvl
        rec.lastSeen = SafeNow()
        if type(rec.totals) ~= "table" then rec.totals = NewBucket() end
        if type(rec.min5) ~= "table" then rec.min5 = {} end
        if type(rec.hourly) ~= "table" then rec.hourly = {} end
        if type(rec.daily) ~= "table" then rec.daily = {} end
        if type(rec.monthly) ~= "table" then rec.monthly = {} end
    end
    return rec, key
end

function PT:PruneCharBuckets(rec, nowTs)
    if type(rec) ~= "table" then return end
    nowTs = nowTs or SafeNow()
    if nowTs <= 0 then return end

    local min5Cut = math.floor((nowTs - PRUNE_MIN5_SEC) / 300)
    if type(rec.min5) == "table" then
        for k in pairs(rec.min5) do
            local kn = tonumber(k)
            if not kn or kn < min5Cut then
                rec.min5[k] = nil
            end
        end
    end

    local hourCut = math.floor((nowTs - PRUNE_HOURLY_SEC) / 3600)
    if type(rec.hourly) == "table" then
        for k in pairs(rec.hourly) do
            local kn = tonumber(k)
            if not kn or kn < hourCut then
                rec.hourly[k] = nil
            end
        end
    end

    local dayCutTs = nowTs - PRUNE_DAILY_SEC
    if type(rec.daily) == "table" then
        for dayKey in pairs(rec.daily) do
            local dts = ParseDateKeyTs(dayKey)
            if not dts or dts < dayCutTs then
                rec.daily[dayKey] = nil
            end
        end
    end
end

function PT:PruneAllCharacters()
    local db = PT:EnsureDB()
    local nowTs = SafeNow()
    for _, rec in pairs(db.chars) do
        PT:PruneCharBuckets(rec, nowTs)
    end
end

local function RecordMetricDelta(field, amount, tsOverride)
    local delta = tonumber(amount)
    if not delta or delta == 0 then return end
    local nowTs = tsOverride or SafeNow()
    local rec = PT:GetOrCreateCurrentCharRecord()

    local b5Key = tostring(math.floor(nowTs / 300))
    local hrKey = tostring(math.floor(nowTs / 3600))
    local dKey  = DateKeyFromTs(nowTs)
    local mKey  = MonthKeyFromTs(nowTs)

    rec.min5[b5Key]   = rec.min5[b5Key]   or NewBucket()
    rec.hourly[hrKey] = rec.hourly[hrKey] or NewBucket()
    rec.daily[dKey]   = rec.daily[dKey]   or NewBucket()
    rec.monthly[mKey] = rec.monthly[mKey] or NewBucket()

    rec.min5[b5Key][field]   = (rec.min5[b5Key][field] or 0) + delta
    rec.hourly[hrKey][field] = (rec.hourly[hrKey][field] or 0) + delta
    rec.daily[dKey][field]   = (rec.daily[dKey][field] or 0) + delta
    rec.monthly[mKey][field] = (rec.monthly[mKey][field] or 0) + delta
    rec.totals[field]        = (rec.totals[field] or 0) + delta
    PT.session[field]        = (PT.session[field] or 0) + delta
end

-- ============================================================
-- 2. EVENT ATTRIBUTION (XP, 4-SOURCE GOLD, QUESTS, ACTIVE/AFK)
-- ============================================================

local function MarkPlayerActive()
    lastActivityTime = SafeGetTime()
end

-- Parse localized / English coin strings from CHAT_MSG_MONEY (100% Secret-safe)
local function ParseCopperFromMoneyChat(msg)
    if type(msg) ~= "string" then return 0 end
    if C and type(C.IsSecret) == "function" and C.IsSecret(msg) then return 0 end
    local low = string.lower(msg)
    local gWord = string.lower(tostring(GOLD_AMOUNT_SYMBOL or "gold"))
    local sWord = string.lower(tostring(SILVER_AMOUNT_SYMBOL or "silver"))
    local cWord = string.lower(tostring(COPPER_AMOUNT_SYMBOL or "copper"))

    local gold = tonumber(string.match(low, "(%d+)%s*gold")) or tonumber(string.match(low, "(%d+)%s*" .. gWord)) or 0
    local silver = tonumber(string.match(low, "(%d+)%s*silver")) or tonumber(string.match(low, "(%d+)%s*" .. sWord)) or 0
    local copper = tonumber(string.match(low, "(%d+)%s*copper")) or tonumber(string.match(low, "(%d+)%s*" .. cWord)) or 0
    return (gold * 10000) + (silver * 100) + copper
end

local function CheckInboxItemForAuction(mailIndex)
    if type(GetInboxHeaderInfo) ~= "function" then return false, 0 end
    local ok, _, _, sender, subject, money, _, _, _, _, _, _, _, isGM = pcall(GetInboxHeaderInfo, mailIndex)
    if not ok or isGM then return false, 0 end
    local mVal = SafeNum(money) or 0
    if mVal <= 0 then return false, 0 end
    local sLow = string.lower(tostring(C.SafeStr(sender) or ""))
    local subLow = string.lower(tostring(C.SafeStr(subject) or ""))
    local isAuc = string.find(sLow, "auction", 1, true) ~= nil
        or string.find(subLow, "auction successful", 1, true) ~= nil
        or string.find(subLow, "auction won", 1, true) ~= nil
        or string.find(subLow, "auction expired", 1, true) ~= nil
        or string.find(subLow, "outbid", 1, true) ~= nil
    if not isAuc and type(GetInboxInvoiceInfo) == "function" then
        local okI, invType = pcall(GetInboxInvoiceInfo, mailIndex)
        if okI and type(invType) == "string" and (invType == "seller" or invType == "buyer") then
            isAuc = true
        end
    end
    return isAuc, mVal
end

local function SumInboxAuctionCopper()
    if type(GetInboxNumItems) ~= "function" then return 0 end
    local okN, numItems = pcall(GetInboxNumItems)
    if not okN then return 0 end
    local count = SafeNum(numItems) or 0
    local total = 0
    for idx = 1, count do
        local isAuc, amt = CheckInboxItemForAuction(idx)
        if isAuc and amt > 0 then
            total = total + amt
        end
    end
    return total
end

local function HandleMoneyDelta()
    local curMoney = SafePlayerMoney()
    if curMoney == nil then return end
    if lastMoney == nil then
        lastMoney = curMoney
        return
    end
    local delta = curMoney - lastMoney
    lastMoney = curMoney
    if delta == 0 then return end

    local nowMono = SafeGetTime()
    local nowTs = SafeNow()
    RecordMetricDelta("gNet", delta, nowTs)

    if delta > 0 then
        RecordMetricDelta("gTotal", delta, nowTs)
        local attributed = false

        -- 1. Auction House / Auction Mail Payout (passive mailbox snapshot diff; zero Blizzard function hooks)
        local mailAuctionMatch = false
        if isMailOpen then
            local curInboxAuc = SumInboxAuctionCopper()
            if lastInboxAuctionCopper > curInboxAuc then
                local dropped = lastInboxAuctionCopper - curInboxAuc
                pendingAuctionCopper = pendingAuctionCopper + dropped
                pendingAuctionUntil = nowMono + 3.0
                lastInboxAuctionCopper = curInboxAuc
            end
            if pendingAuctionCopper > 0 and nowMono <= pendingAuctionUntil then
                mailAuctionMatch = true
            end
        end
        if isAHOpen or mailAuctionMatch or (nowMono <= pendingAuctionUntil and (pendingAuctionCopper <= 0 or math.abs(delta - pendingAuctionCopper) <= 5 or delta <= pendingAuctionCopper)) then
            RecordMetricDelta("gAuc", delta, nowTs)
            pendingAuctionCopper = math.max(0, pendingAuctionCopper - delta)
            attributed = true
        end

        -- 2. Quest Reward Money
        if not attributed and nowMono <= pendingQuestUntil and pendingQuestCopper > 0 then
            local qAmt = math.min(delta, pendingQuestCopper)
            RecordMetricDelta("gQuest", qAmt, nowTs)
            pendingQuestCopper = math.max(0, pendingQuestCopper - qAmt)
            attributed = true
        end

        -- 3. Player Trade Money
        if not attributed and (isTradeOpen or nowMono <= pendingTradeUntil) then
            RecordMetricDelta("gTrade", delta, nowTs)
            pendingTradeTargetCopper = math.max(0, pendingTradeTargetCopper - delta)
            attributed = true
        end

        -- 4. Looted Money
        if not attributed and (isLootOpen or (nowMono <= pendingLootUntil and pendingLootCopper > 0)) then
            RecordMetricDelta("gLoot", delta, nowTs)
            pendingLootCopper = math.max(0, pendingLootCopper - delta)
            attributed = true
        end

        if attributed then
            MarkPlayerActive()
        end
    else
        -- Negative delta during open trade tracks net trade spend separately in gNet (gTrade tracks earned)
        if isAHOpen or isTradeOpen then
            MarkPlayerActive()
        end
    end
end

local function HandleXPUpdate(fromLevelUp, newLevelArg)
    local curXP, curMax, curLvl = SafePlayerXP()
    if curXP == nil or curMax == nil or curLvl == nil then return end
    if fromLevelUp then
        local targetLvl = SafeNum(newLevelArg) or curLvl
        if lastLevel ~= nil and targetLvl > lastLevel and curLvl == lastLevel then
            -- PLAYER_LEVEL_UP fired slightly before UnitLevel/UnitXP refreshed; cache remainder for next PLAYER_XP_UPDATE
            pendingLevelUpFromMax = math.max(0, (lastXPMax or 0) - (lastXP or 0))
            lastLevel = targetLvl
            RecordMetricDelta("levelUps", 1)
            return
        end
    end
    if lastXP == nil or lastXPMax == nil or lastLevel == nil then
        lastXP, lastXPMax, lastLevel = curXP, curMax, curLvl
        return
    end

    local gained = 0
    if pendingLevelUpFromMax ~= nil then
        gained = pendingLevelUpFromMax + math.max(0, curXP)
        pendingLevelUpFromMax = nil
    elseif curLvl > lastLevel then
        -- Proper level-up rollover: remainder of previous level + XP into new level
        gained = math.max(0, (lastXPMax - lastXP)) + math.max(0, curXP)
        local lvDiff = curLvl - lastLevel
        RecordMetricDelta("levelUps", lvDiff)
    elseif curXP > lastXP then
        gained = curXP - lastXP
    end

    lastXP, lastXPMax, lastLevel = curXP, curMax, curLvl
    if gained > 0 then
        RecordMetricDelta("xp", gained)
        MarkPlayerActive()
    end
end

local function HandleQuestTurnedIn(questID, xpReward, moneyReward)
    local nowMono = SafeGetTime()
    local qid = SafeNum(questID) or 0
    local dedupKey = tostring(qid)
    if qid > 0 and recentQuestTurnIns[dedupKey] and (nowMono - recentQuestTurnIns[dedupKey]) < 2.0 then
        return
    end
    recentQuestTurnIns[dedupKey] = nowMono

    RecordMetricDelta("quests", 1)
    MarkPlayerActive()

    local mRew = SafeNum(moneyReward) or 0
    if mRew > 0 then
        pendingQuestCopper = pendingQuestCopper + mRew
        pendingQuestUntil = nowMono + 4.0
        -- Fallback: if PLAYER_MONEY does not fire separately for this quest reward within 1.2s, reconcile safely
        if C_Timer and C_Timer.After then
            local expected = mRew
            C_Timer.After(1.2, function()
                if pendingQuestCopper >= expected and SafeGetTime() <= pendingQuestUntil then
                    -- Only credit if money changed or quest reward wasn't consumed by PLAYER_MONEY
                    HandleMoneyDelta()
                end
            end)
        end
    end
end

local function HeartbeatTick()
    local nowMono = SafeGetTime()
    if lastTickTime == nil then
        lastTickTime = nowMono
        if lastActivityTime == nil then lastActivityTime = nowMono end
        return
    end
    local dt = nowMono - lastTickTime
    lastTickTime = nowMono
    if dt <= 0 then return end
    if dt > 15 then dt = 15 end -- Guard against sleep / loading screen spikes

    if SafePlayerMoving() then
        lastActivityTime = nowMono
    end

    isUnitAFK = SafeUnitIsAFK()
    local db = PT:EnsureDB()
    local idleThresh = tonumber(db.settings.idleThreshold) or DEFAULT_IDLE_THRESHOLD
    local isIdle = isUnitAFK or ((nowMono - (lastActivityTime or nowMono)) >= idleThresh)

    if isIdle then
        RecordMetricDelta("afkSec", dt)
    else
        RecordMetricDelta("activeSec", dt)
    end

    PT:RefreshAllHUDCounters()
    if PT.graphFrame and PT.graphFrame.IsShown and PT.graphFrame:IsShown() then
        PT:RefreshGraphPopup()
    end
    if PT.matrixFrame and PT.matrixFrame.IsShown and PT.matrixFrame:IsShown() then
        PT:RefreshPerformanceMatrix()
    end
end

-- ============================================================
-- 3. QUERY ENGINE (HOUR / DAY / WEEK / MONTH / 3M / MTD / YTD / ALL)
-- ============================================================

local function GetCharactersForScope(scope)
    local db = PT:EnsureDB()
    local list = {}
    if scope == "account" or scope == nil or scope == "" then
        for _, rec in pairs(db.chars) do
            if type(rec) == "table" then
                table.insert(list, rec)
            end
        end
    else
        local rec = db.chars[scope]
        if type(rec) == "table" then
            table.insert(list, rec)
        end
    end
    return list
end

local function CalcRatePerHour(amount, activeSec, totalSec)
    local denom = (activeSec and activeSec > 0) and activeSec or (totalSec or 0)
    if denom < 1 then return 0 end
    return (tonumber(amount) or 0) * (3600 / denom)
end

-- Returns (summaryBucket, seriesPoints)
-- Each seriesPoint = { label = string, fullLabel = string, bucket = BucketTable }
function PT:QueryTimeframe(scope, timeframeKey)
    local tf = tostring(timeframeKey or "hour")
    local chars = GetCharactersForScope(scope)
    local nowTs = SafeNow()
    if nowTs <= 0 then
        return NewBucket(), {}
    end

    local summary = NewBucket()
    local points = {}

    if tf == "hour" then
        -- 12 x 5-minute buckets covering the trailing 60 minutes
        local curB5 = math.floor(nowTs / 300)
        for i = 11, 0, -1 do
            local bKeyNum = curB5 - i
            local bKey = tostring(bKeyNum)
            local bTs = bKeyNum * 300
            local agg = NewBucket()
            for _, rec in ipairs(chars) do
                if type(rec.min5) == "table" and rec.min5[bKey] then
                    AddIntoBucket(agg, rec.min5[bKey])
                end
            end
            AddIntoBucket(summary, agg)
            local d = date("*t", bTs)
            local lbl = string.format("%02d:%02d", d.hour or 0, d.min or 0)
            table.insert(points, {
                label = lbl,
                fullLabel = string.format("%02d:%02d - %02d:%02d", d.hour or 0, d.min or 0, date("*t", bTs + 300).hour or 0, date("*t", bTs + 300).min or 0),
                bucket = agg,
            })
        end

    elseif tf == "day" then
        -- 24 x 1-hour buckets covering trailing 24 hours
        local curHr = math.floor(nowTs / 3600)
        for i = 23, 0, -1 do
            local hKeyNum = curHr - i
            local hKey = tostring(hKeyNum)
            local hTs = hKeyNum * 3600
            local agg = NewBucket()
            for _, rec in ipairs(chars) do
                if type(rec.hourly) == "table" and rec.hourly[hKey] then
                    AddIntoBucket(agg, rec.hourly[hKey])
                end
            end
            AddIntoBucket(summary, agg)
            local d = date("*t", hTs)
            local lbl = string.format("%02dh", d.hour or 0)
            table.insert(points, {
                label = lbl,
                fullLabel = string.format("%s %02d:00", DateKeyFromTs(hTs), d.hour or 0),
                bucket = agg,
            })
        end

    elseif tf == "week" then
        -- 7 daily buckets
        for i = 6, 0, -1 do
            local dTs = nowTs - (i * 86400)
            local dKey = DateKeyFromTs(dTs)
            local agg = NewBucket()
            for _, rec in ipairs(chars) do
                if type(rec.daily) == "table" and rec.daily[dKey] then
                    AddIntoBucket(agg, rec.daily[dKey])
                end
            end
            AddIntoBucket(summary, agg)
            local d = date("*t", dTs)
            table.insert(points, {
                label = string.format("%d/%d", d.month or 1, d.day or 1),
                fullLabel = dKey,
                bucket = agg,
            })
        end

    elseif tf == "month" then
        -- 30 daily buckets
        for i = 29, 0, -1 do
            local dTs = nowTs - (i * 86400)
            local dKey = DateKeyFromTs(dTs)
            local agg = NewBucket()
            for _, rec in ipairs(chars) do
                if type(rec.daily) == "table" and rec.daily[dKey] then
                    AddIntoBucket(agg, rec.daily[dKey])
                end
            end
            AddIntoBucket(summary, agg)
            local d = date("*t", dTs)
            local lbl = string.format("%d/%d", d.month or 1, d.day or 1)
            table.insert(points, {
                label = lbl,
                fullLabel = dKey,
                bucket = agg,
            })
        end

    elseif tf == "3month" then
        -- 90 days grouped cleanly into 30 x 3-day buckets
        for g = 29, 0, -1 do
            local agg = NewBucket()
            local endTs = nowTs - (g * 3 * 86400)
            local startTs = endTs - (2 * 86400)
            for offset = 0, 2 do
                local dKey = DateKeyFromTs(startTs + offset * 86400)
                for _, rec in ipairs(chars) do
                    if type(rec.daily) == "table" and rec.daily[dKey] then
                        AddIntoBucket(agg, rec.daily[dKey])
                    end
                end
            end
            AddIntoBucket(summary, agg)
            local d = date("*t", endTs)
            local lbl = string.format("%d/%d", d.month or 1, d.day or 1)
            table.insert(points, {
                label = lbl,
                fullLabel = DateKeyFromTs(startTs) .. " to " .. DateKeyFromTs(endTs),
                bucket = agg,
            })
        end

    elseif tf == "mtd" then
        -- 1st of current month through today
        local nowD = date("*t", nowTs)
        local dom = math.max(1, tonumber(nowD.day) or 1)
        for dayNum = 1, dom do
            local dKey = string.format("%04d-%02d-%02d", nowD.year or 1970, nowD.month or 1, dayNum)
            local agg = NewBucket()
            for _, rec in ipairs(chars) do
                if type(rec.daily) == "table" and rec.daily[dKey] then
                    AddIntoBucket(agg, rec.daily[dKey])
                end
            end
            AddIntoBucket(summary, agg)
            local lbl = string.format("%d/%d", nowD.month or 1, dayNum)
            table.insert(points, {
                label = lbl,
                fullLabel = dKey,
                bucket = agg,
            })
        end

    elseif tf == "ytd" then
        -- January through current month of current year
        local nowD = date("*t", nowTs)
        local curM = math.max(1, tonumber(nowD.month) or 1)
        local mNames = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
        for mNum = 1, curM do
            local mKey = string.format("%04d-%02d", nowD.year or 1970, mNum)
            local agg = NewBucket()
            for _, rec in ipairs(chars) do
                if type(rec.monthly) == "table" and rec.monthly[mKey] then
                    AddIntoBucket(agg, rec.monthly[mKey])
                end
            end
            AddIntoBucket(summary, agg)
            table.insert(points, {
                label = mNames[mNum] or tostring(mNum),
                fullLabel = mKey,
                bucket = agg,
            })
        end

    else
        -- All Time: exact totals from rec.totals + monthly trend series (or last 14 days if <= 1 month recorded)
        local monthSet = {}
        local monthList = {}
        for _, rec in ipairs(chars) do
            if type(rec.totals) == "table" then
                AddIntoBucket(summary, rec.totals)
            end
            if type(rec.monthly) == "table" then
                for mk in pairs(rec.monthly) do
                    if not monthSet[mk] then
                        monthSet[mk] = true
                        table.insert(monthList, mk)
                    end
                end
            end
        end
        table.sort(monthList)
        if #monthList >= 2 then
            for _, mk in ipairs(monthList) do
                local agg = NewBucket()
                for _, rec in ipairs(chars) do
                    if type(rec.monthly) == "table" and rec.monthly[mk] then
                        AddIntoBucket(agg, rec.monthly[mk])
                    end
                end
                table.insert(points, { label = mk, fullLabel = mk, bucket = agg })
            end
        else
            -- Show last 14 days so brand-new All Time charts still display a readable curve
            for i = 13, 0, -1 do
                local dTs = nowTs - (i * 86400)
                local dKey = DateKeyFromTs(dTs)
                local agg = NewBucket()
                for _, rec in ipairs(chars) do
                    if type(rec.daily) == "table" and rec.daily[dKey] then
                        AddIntoBucket(agg, rec.daily[dKey])
                    end
                end
                local d = date("*t", dTs)
                local lbl = string.format("%d/%d", d.month or 1, d.day or 1)
                table.insert(points, { label = lbl, fullLabel = dKey, bucket = agg })
            end
        end
    end

    return summary, points
end

-- ============================================================
-- 4. MOVABLE HUD OVERLAY COUNTERS (HIGH-CONTRAST INSTRUMENT BAR — FU-027 / FU-032)
-- ============================================================

local HUD_ACCENT_COLORS = {
    xp_hr      = { 0.78, 0.56, 1.00, 1.0 }, -- Bright violet-lavender
    gold_hr    = { 1.00, 0.82, 0.20, 1.0 }, -- Vivid Blizzard gold
    gold_auc   = { 0.96, 0.65, 0.14, 1.0 }, -- Warm amber-gold
    gold_loot  = { 0.26, 0.94, 0.56, 1.0 }, -- Vivid emerald
    gold_quest = { 0.36, 0.78, 1.00, 1.0 }, -- Crisp sky blue
    gold_trade = { 0.82, 0.58, 1.00, 1.0 }, -- Bright orchid
    quests_hr  = { 0.36, 0.88, 1.00, 1.0 }, -- Electric cyan
    afk_time   = { 0.26, 0.94, 0.56, 1.0 }, -- Dynamic idle indicator (green/gold/coral)
}

local function SetHUDTextureColor(tex, r, g, b, a)
    if type(tex) ~= "table" then return end
    if type(tex.SetColorTexture) == "function" then
        tex:SetColorTexture(r, g, b, a or 1.0)
    elseif type(tex.SetTexture) == "function" then
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        if type(tex.SetVertexColor) == "function" then
            tex:SetVertexColor(r, g, b, a or 1.0)
        end
    end
end

local function GetActiveThemeMode()
    if NS and NS.Theme and type(NS.Theme.GetMode) == "function" then
        local ok, m = pcall(NS.Theme.GetMode, NS.Theme)
        if ok and (m == "wow" or m == "default") then return m end
    end
    return "default"
end

local HUD_STAR_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:11:11:0:0|t"

local function MeasureHUDTextWidth(fs, leftTarget, leftPad, rightTarget, rightPad)
    if type(fs) ~= "table" then return 116 end
    if type(fs.GetUnboundedStringWidth) == "function" then
        local ok, w = pcall(fs.GetUnboundedStringWidth, fs)
        if ok and type(w) == "number" and w > 0 then
            return w
        end
    end
    if leftTarget and rightTarget and type(fs.ClearAllPoints) == "function" and type(fs.SetPoint) == "function" then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", leftTarget, "LEFT", leftPad or 10, 0)
        local w = (type(fs.GetStringWidth) == "function" and tonumber(fs:GetStringWidth())) or 116
        fs:SetPoint("RIGHT", rightTarget, "RIGHT", rightPad or -8, 0)
        return w
    end
    return (type(fs.GetStringWidth) == "function" and tonumber(fs:GetStringWidth())) or 116
end

local function FormatHUDCounterText(counterId, scope, isMinimized, isStarred)
    local def = HUD_DEF_BY_ID[counterId]
    if not def then return "", {} end
    local _, curKey = PT:GetOrCreateCurrentCharRecord()
    local qScope = (scope == "account") and "account" or curKey
    local hrSum = PT:QueryTimeframe(qScope, "hour")
    local daySum = PT:QueryTimeframe(qScope, "day")
    local themeMode = GetActiveThemeMode()
    local scopeTag = (scope == "account") and "|cff45d4ff[A]|r" or "|cffe6eef8[C]|r"
    local labelHex = (themeMode == "wow") and "|cffffd100" or "|cffffc043"

    local actHr = hrSum.activeSec or 0
    local totHr = actHr + (hrSum.afkSec or 0)
    local actDay = daySum.activeSec or 0
    local totDay = actDay + (daySum.afkSec or 0)

    local valueStr = "|cffffffff0|r"
    local accentOverride = nil
    if counterId == "xp_hr" then
        local rate = CalcRatePerHour(hrSum.xp, actHr, totHr)
        valueStr = "|cffcca0ff" .. FormatCompactNumber(rate) .. "/h|r"
    elseif counterId == "gold_hr" then
        local rate = CalcRatePerHour(hrSum.gTotal, actHr, totHr)
        local gCol = (rate < 0) and "|cffff6b6b" or "|cffffd94a"
        valueStr = gCol .. FormatCompactGold(rate, false) .. "/h|r"
    elseif counterId == "gold_auc" then
        local gCol = ((daySum.gAuc or 0) < 0) and "|cffff6b6b" or "|cffffbe3b"
        valueStr = gCol .. FormatCompactGold(daySum.gAuc, false) .. "|r"
    elseif counterId == "gold_loot" then
        valueStr = "|cff44f08e" .. FormatCompactGold(daySum.gLoot, false) .. "|r"
    elseif counterId == "gold_quest" then
        valueStr = "|cff5cc8ff" .. FormatCompactGold(daySum.gQuest, false) .. "|r"
    elseif counterId == "gold_trade" then
        valueStr = "|cffd194ff" .. FormatCompactGold(daySum.gTrade, false) .. "|r"
    elseif counterId == "quests_hr" then
        local rate = CalcRatePerHour(hrSum.quests, actHr, totHr)
        valueStr = string.format("|cff5ce1ff%.1f/h|r", rate)
    elseif counterId == "afk_time" then
        local afk = daySum.afkSec or 0
        local pct = (totDay > 0) and math.floor(((afk / totDay) * 100) + 0.5) or 0
        local col
        if pct >= 35 then
            col = "|cffff6b6b"
            accentOverride = { 1.00, 0.42, 0.42, 1.0 }
        elseif pct >= 15 then
            col = "|cffffc43d"
            accentOverride = { 1.00, 0.77, 0.24, 1.0 }
        else
            col = "|cff44f08e"
            accentOverride = { 0.26, 0.94, 0.56, 1.0 }
        end
        valueStr = string.format("%s%s (%d%%)|r", col, FormatDuration(afk), pct)
    elseif counterId == "mats_val" then
        local db = PT:EnsureDB()
        local gCopper = 0
        if scope == "account" then
            gCopper = tonumber(db.gathered.totalCopper) or 0
        else
            local cRec = db.gathered.byChar[curKey]
            gCopper = (type(cRec) == "table" and tonumber(cRec.totalCopper)) or 0
        end
        valueStr = "|cff44f08e" .. FormatCompactGold(gCopper, false) .. "|r"
    end

    local line
    if isMinimized then
        -- ERR-021 / FU-027: Clean minimized counter display without the [C] bare-minimum prefix
        local acctSuffix = (scope == "account") and " |cff45d4ff(A)|r" or ""
        line = string.format("%s%s:|r %s%s", labelHex, def.short, valueStr, acctSuffix)
    else
        local starPrefix = isStarred and (HUD_STAR_ICON .. " ") or ""
        line = string.format("%s%s %s%s:|r %s", starPrefix, scopeTag, labelHex, def.short, valueStr)
    end
    return line, { hr = hrSum, day = daySum, scope = scope, accentColor = accentOverride }
end

local function SaveHUDBarPosition(bar)
    if type(bar) ~= "table" then return end
    local db = PT:EnsureDB()
    local mode = (db.hud.layoutMode == "side") and "side" or "top"
    local uiW = (UIParent and type(UIParent.GetWidth) == "function" and tonumber(UIParent:GetWidth())) or nil
    local uiH = (UIParent and type(UIParent.GetHeight) == "function" and tonumber(UIParent:GetHeight())) or nil
    local l = (type(bar.GetLeft) == "function") and tonumber(bar:GetLeft()) or nil
    local r = (type(bar.GetRight) == "function") and tonumber(bar:GetRight()) or nil
    local t = (type(bar.GetTop) == "function") and tonumber(bar:GetTop()) or nil
    local saved = nil
    if uiW and uiH and t and ((mode == "side" and r) or (mode ~= "side" and l)) then
        if mode == "side" then
            saved = {
                point = "TOPRIGHT",
                relPoint = "TOPRIGHT",
                x = math.floor((r - uiW) + 0.5),
                y = math.floor((t - uiH) + 0.5),
            }
        else
            saved = {
                point = "TOPLEFT",
                relPoint = "TOPLEFT",
                x = math.floor(l + 0.5),
                y = math.floor((t - uiH) + 0.5),
            }
        end
    elseif type(bar.GetPoint) == "function" then
        local pt, _, relPt, x, y = bar:GetPoint(1)
        if pt and type(x) == "number" and type(y) == "number" then
            saved = {
                point = pt,
                relPoint = relPt or pt,
                x = math.floor(x + 0.5),
                y = math.floor(y + 0.5),
            }
        end
    end
    if saved then
        if mode == "side" then
            db.hud.sidePos = saved
        else
            db.hud.topPos = saved
        end
    end
end

local function SafeFrameBounds(fr)
    if type(fr) ~= "table" then return nil end
    if type(fr.IsForbidden) == "function" then
        local okF, forb = pcall(fr.IsForbidden, fr)
        if okF and forb then return nil end
    end
    if type(fr.IsShown) ~= "function" then return nil end
    local okS, shown = pcall(fr.IsShown, fr)
    if not okS or not shown then return nil end
    if type(fr.GetLeft) ~= "function" or type(fr.GetRight) ~= "function"
        or type(fr.GetTop) ~= "function" or type(fr.GetBottom) ~= "function" then
        return nil
    end
    local okL, l = pcall(fr.GetLeft, fr)
    local okR, r = pcall(fr.GetRight, fr)
    local okT, t = pcall(fr.GetTop, fr)
    local okB, b = pcall(fr.GetBottom, fr)
    if okL and okR and okT and okB
        and type(l) == "number" and type(r) == "number"
        and type(t) == "number" and type(b) == "number"
        and r > l and t > b then
        return l, r, t, b
    end
    return nil
end

-- FU-027: Top HUD default position centered horizontally between mid-screen and right screen edge at the top
local function ComputeDefaultTopPos(barW)
    local uiW = (UIParent and type(UIParent.GetWidth) == "function" and tonumber(UIParent:GetWidth())) or 1280
    if uiW < 640 then uiW = 1280 end
    local w = tonumber(barW) or 420
    local idealX = math.floor(uiW * 0.25) -- exact midpoint between mid-screen (0) and right edge (+uiW/2)
    local maxX = math.floor((uiW * 0.5) - (w * 0.5) - 14)
    local mmL = SafeFrameBounds(_G.MinimapCluster) or SafeFrameBounds(_G.Minimap)
    if type(mmL) == "number" and mmL > (uiW * 0.5) then
        local clearOfMinimapX = math.floor((mmL - (uiW * 0.5)) - (w * 0.5) - 10)
        if clearOfMinimapX >= 24 then
            maxX = math.min(maxX, clearOfMinimapX)
        end
    end
    local x = math.min(idealX, maxX)
    if x < 16 then x = math.min(idealX, math.floor((uiW * 0.5) - (w * 0.5) - 12)) end
    return "TOP", "TOP", x, -12
end

-- FU-027: Right-screen-side layout positioned cleanly with zero overlap on Minimap or Questie tracker
local function ComputeSafeRightSidePos(barW, barH)
    local uiW = (UIParent and type(UIParent.GetWidth) == "function" and tonumber(UIParent:GetWidth())) or 1280
    local uiH = (UIParent and type(UIParent.GetHeight) == "function" and tonumber(UIParent:GetHeight())) or 720
    if uiW < 640 then uiW = 1280 end
    if uiH < 400 then uiH = 720 end
    local h = tonumber(barH) or 140

    local minimapBottomY = uiH - 216
    for _, mf in ipairs({ _G.MinimapCluster, _G.Minimap }) do
        local l, r, _, b = SafeFrameBounds(mf)
        if l and r and b and r >= (uiW - 340) then
            if b < minimapBottomY then minimapBottomY = b end
        end
    end

    local trackerFrames = {
        _G.Questie_BaseFrame,
        _G.Questie_HeaderFrame,
        _G.QuestieTracker,
        _G.ObjectiveTrackerFrame,
        _G.QuestWatchFrame,
        NS and NS.WaveTracker and NS.WaveTracker.questieDock,
    }
    local hasRightTracker = false
    local trackerLeftX = uiW
    local trackerBottomY = minimapBottomY
    for _, tf in ipairs(trackerFrames) do
        local l, r, _, b = SafeFrameBounds(tf)
        if l and r and b and r >= (uiW - 360) and l >= (uiW * 0.52) then
            hasRightTracker = true
            if l < trackerLeftX then trackerLeftX = l end
            if b < trackerBottomY then trackerBottomY = b end
        end
    end

    if hasRightTracker then
        -- Prefer below Questie if clean vertical space remains above bottom action/bag bars
        local belowTopY = trackerBottomY - 14
        if (belowTopY - h) >= 108 and belowTopY <= (minimapBottomY - 8) then
            local yOff = -math.max(226, math.floor((uiH - belowTopY) + 0.5))
            return "TOPRIGHT", "TOPRIGHT", -12, yOff
        end
        -- Otherwise dock cleanly immediately to the left of the Questie/Minimap column, below Minimap line
        local leftOffset = math.max(246, math.ceil(uiW - trackerLeftX) + 12)
        local maxLeftOffset = math.floor(uiW * 0.42)
        if leftOffset > maxLeftOffset then leftOffset = maxLeftOffset end
        local yOff = -math.max(222, math.floor((uiH - minimapBottomY) + 12))
        return "TOPRIGHT", "TOPRIGHT", -leftOffset, yOff
    end

    -- No Questie tracker occupying right column: place cleanly on right edge below Minimap
    local yOff = -math.max(226, math.floor((uiH - minimapBottomY) + 14))
    return "TOPRIGHT", "TOPRIGHT", -12, yOff
end

local function OpenHUDContextMenu(counterId, anchorFrame)
    local db = PT:EnsureDB()
    local def = counterId and HUD_DEF_BY_ID[counterId] or nil
    local cCfg = (counterId and db.hud.counters[counterId]) or nil

    local menu = PT.hudContextMenu
    if not menu then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        menu = CreateFrame("Frame", "WOWEnginePerfHUDMenu", UIParent, template)
        menu:SetSize(218, 232)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetToplevel(true)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        ApplyBlueGoldBackdrop(menu, 0.97, { kind = "hud" })
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEnginePerfHUDMenu") end

        local title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", 10, -8)
        title:SetPoint("RIGHT", -24, 0)
        title:SetJustifyH("LEFT")
        menu.title = title

        local closeBtn = CreateFrame("Button", nil, menu, "UIPanelCloseButton")
        closeBtn:SetSize(20, 20)
        closeBtn:SetPoint("TOPRIGHT", -2, -2)
        closeBtn:SetScript("OnClick", function() menu:Hide() end)

        menu.btns = {}
        for i = 1, 7 do
            local b = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate")
            b:SetSize(198, 22)
            b:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 26)
            menu.btns[i] = b
        end
        PT.hudContextMenu = menu
    end

    menu.title:SetText(def and ("|cfff5a623" .. def.label .. "|r |cffaaaaaa(HUD)|r") or "|cff00aeffWOWEngine|r |cfff5a623Perf HUD|r")

    if cCfg and def then
        local nextScope = (cCfg.scope == "account") and "Character" or "Account"
        FitBtnText(menu.btns[1], "Scope: Switch to " .. nextScope)
        menu.btns[1]:SetScript("OnClick", function()
            cCfg.scope = (cCfg.scope == "account") and "char" or "account"
            PT:RefreshAllHUDCounters()
            menu:Hide()
        end)

        local isMinSel = (db.hud.minimizedCounterId == counterId)
        FitBtnText(menu.btns[2], isMinSel and (HUD_STAR_ICON .. " Minimized Metric (Active)") or (HUD_STAR_ICON .. " Show When Minimized"))
        menu.btns[2]:SetScript("OnClick", function()
            PT:SetHUDMinimizedCounter(counterId)
            menu:Hide()
        end)
    else
        FitBtnText(menu.btns[1], "Open Running Graph")
        menu.btns[1]:SetScript("OnClick", function()
            menu:Hide()
            PT:OpenGraphPopup("gold", "account", nil, false)
        end)

        local minDef = HUD_DEF_BY_ID[db.hud.minimizedCounterId or "gold_hr"]
        FitBtnText(menu.btns[2], HUD_STAR_ICON .. " Min: " .. (minDef and minDef.short or "G/hr") .. " (Change...)")
        menu.btns[2]:SetScript("OnClick", function()
            menu:Hide()
            PT:OpenHUDManager()
        end)
    end

    local nextLayoutLabel = (db.hud.layoutMode == "side") and "Layout: Switch to Top Bar" or "Layout: Switch to Right Side"
    FitBtnText(menu.btns[3], nextLayoutLabel)
    menu.btns[3]:SetScript("OnClick", function()
        PT:ToggleHUDLayoutMode()
        menu:Hide()
    end)

    FitBtnText(menu.btns[4], db.hud.collapsed and "Expand Full HUD Bar" or "Minimize to Small Bar")
    menu.btns[4]:SetScript("OnClick", function()
        PT:ToggleHUDCollapsed()
        menu:Hide()
    end)

    FitBtnText(menu.btns[5], db.hud.locked and "Unlock HUD Dragging" or "Lock HUD Position")
    menu.btns[5]:SetScript("OnClick", function()
        db.hud.locked = not db.hud.locked
        PT:RefreshAllHUDCounters()
        PT:RefreshHUDManager()
        NS:Print("Performance HUD " .. (db.hud.locked and "|cfff5a623Locked|r." or "|cff2ecc71Unlocked|r (drag bar freely to move)."))
        menu:Hide()
    end)

    FitBtnText(menu.btns[6], "Manage All Counters...")
    menu.btns[6]:SetScript("OnClick", function()
        menu:Hide()
        PT:OpenHUDManager()
    end)

    FitBtnText(menu.btns[7], "Hide HUD Bar")
    menu.btns[7]:SetScript("OnClick", function()
        menu:Hide()
        PT:HideHUD()
    end)

    menu:ClearAllPoints()
    if anchorFrame then
        local uiW = (UIParent and UIParent.GetWidth and tonumber(UIParent:GetWidth())) or 1280
        local uiH = (UIParent and UIParent.GetHeight and tonumber(UIParent:GetHeight())) or 720
        local ax, ay = uiW * 0.5, uiH * 0.5
        if anchorFrame.GetCenter then
            local okC, cx, cy = pcall(anchorFrame.GetCenter, anchorFrame)
            if okC and type(cx) == "number" and type(cy) == "number" then
                ax, ay = cx, cy
            end
        end
        local isRight = (ax > uiW * 0.5)
        if ay < (uiH * 0.35) then
            menu:SetPoint(isRight and "BOTTOMRIGHT" or "BOTTOMLEFT", anchorFrame, isRight and "TOPRIGHT" or "TOPLEFT", 0, 4)
        else
            menu:SetPoint(isRight and "TOPRIGHT" or "TOPLEFT", anchorFrame, isRight and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -4)
        end
    else
        menu:SetPoint("CENTER", UIParent, "CENTER")
    end
    menu:Show()
    menu:Raise()
end

-- ERR-021: Screen-edge-safe tooltip anchoring so HUD tooltips (Graph Popup, HUD Options, Drag hints)
-- NEVER clip off the left or right screen edges regardless of where the user drags the HUD bar.
local function AnchorHUDTooltipSafe(owner)
    if not GameTooltip or not owner then return end
    local uiW = (UIParent and UIParent.GetWidth and tonumber(UIParent:GetWidth())) or 1280
    local uiH = (UIParent and UIParent.GetHeight and tonumber(UIParent:GetHeight())) or 720
    local cx, cy = uiW * 0.5, uiH * 0.5
    if owner.GetCenter then
        local okC, x, y = pcall(owner.GetCenter, owner)
        if okC and type(x) == "number" and type(y) == "number" then
            cx, cy = x, y
        end
    end
    local isRightHalf = (cx > uiW * 0.55)
    local isBottomQuarter = (cy < uiH * 0.30)
    local anchor
    if isBottomQuarter then
        anchor = isRightHalf and "ANCHOR_TOPLEFT" or "ANCHOR_TOPRIGHT"
    else
        -- ANCHOR_BOTTOMLEFT extends LEFT (safe on right side); ANCHOR_BOTTOMRIGHT extends RIGHT (safe on left/center)
        anchor = isRightHalf and "ANCHOR_BOTTOMLEFT" or "ANCHOR_BOTTOMRIGHT"
    end
    GameTooltip:SetOwner(owner, anchor)
    if GameTooltip.SetClampedToScreen then
        pcall(GameTooltip.SetClampedToScreen, GameTooltip, true)
    end
end

local function ApplyHUDCounterTheme(f, themeMode, accentOverride)
    if type(f) ~= "table" then return end
    local mode = (themeMode == "wow" or themeMode == "default") and themeMode or GetActiveThemeMode()
    if mode == "wow" then
        SetHUDTextureColor(f.innerShade, 0.06, 0.05, 0.04, 0.96)
        SetHUDTextureColor(f.topGlow,    1.00, 0.84, 0.28, 0.55)
        SetHUDTextureColor(f.bottomGlow, 0.72, 0.56, 0.22, 0.40)
        SetHUDTextureColor(f.hoverGlow,  1.00, 0.84, 0.25, 0.18)
    else
        SetHUDTextureColor(f.innerShade, 0.031, 0.082, 0.160, 0.96)
        SetHUDTextureColor(f.topGlow,    0.961, 0.651, 0.137, 0.62)
        SetHUDTextureColor(f.bottomGlow, 0.180, 0.360, 0.620, 0.45)
        SetHUDTextureColor(f.hoverGlow,  0.961, 0.651, 0.137, 0.18)
    end
    if f.accentBar then
        local ac = accentOverride or f._lastAccentColor or HUD_ACCENT_COLORS[f.counterId] or { 0.961, 0.651, 0.137, 1.0 }
        SetHUDTextureColor(f.accentBar, ac[1], ac[2], ac[3], ac[4] or 1.0)
    end
end

local function StyleHUDMiniButton(btn, label, width, tipTitle, tipBody)
    btn:SetSize(width or 20, 18)
    btn:SetText(label)
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", 2, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -2, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
    end
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        AnchorHUDTooltipSafe(self)
        GameTooltip:ClearLines()
        GameTooltip:AddLine(tipTitle or "|cfff5a623HUD Control|r")
        if tipBody then
            GameTooltip:AddLine(tipBody, 0.9, 0.95, 1.0, true)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

-- ERR-021: Shared single-instance drag lifecycle prevents mid-drag HeartbeatTick layout mutations or duplicate frames
local function StartHUDBarDrag(bar)
    if type(bar) ~= "table" then return end
    local db = PT:EnsureDB()
    if db.hud.locked or bar._isDragging then return end
    if GameTooltip and GameTooltip.Hide then pcall(GameTooltip.Hide, GameTooltip) end
    if PT.hudContextMenu and PT.hudContextMenu.Hide then pcall(PT.hudContextMenu.Hide, PT.hudContextMenu) end
    bar._isDragging = true
    bar.wasDragged = true
    bar:StartMoving()
end

local function StopHUDBarDrag(bar)
    if type(bar) ~= "table" then return end
    if bar._isDragging then
        bar:StopMovingOrSizing()
        bar._isDragging = false
        SaveHUDBarPosition(bar)
        local db = PT:EnsureDB()
        bar._appliedLayoutMode = (db.hud.layoutMode == "side") and "side" or "top"
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.05, function()
            if bar then bar.wasDragged = false end
        end)
    else
        bar.wasDragged = false
    end
end

local function EnsureHUDBarFrame()
    if PT.hudBarFrame then return PT.hudBarFrame end
    if type(_G.WOWEnginePerfHUDBar) == "table" and _G.WOWEnginePerfHUDBar.layoutBtn then
        PT.hudBarFrame = _G.WOWEnginePerfHUDBar
        return PT.hudBarFrame
    end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local bar = CreateFrame("Button", "WOWEnginePerfHUDBar", UIParent, template)
    bar:SetSize(440, 30)
    bar:SetFrameStrata("MEDIUM")
    bar:SetFrameLevel(65)
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    if bar.SetUserPlaced then pcall(bar.SetUserPlaced, bar, false) end
    bar:EnableMouse(true)
    bar:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    bar:RegisterForDrag("LeftButton")
    bar.wasDragged = false
    bar._isDragging = false

    local innerShade = bar:CreateTexture(nil, "BACKGROUND", nil, -4)
    innerShade:SetPoint("TOPLEFT", bar, "TOPLEFT", 3, -3)
    innerShade:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -3, 3)
    bar.innerShade = innerShade

    local topGlow = bar:CreateTexture(nil, "ARTWORK", nil, 0)
    topGlow:SetHeight(1)
    topGlow:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, -3)
    topGlow:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, -3)
    bar.topGlow = topGlow

    local bottomGlow = bar:CreateTexture(nil, "ARTWORK", nil, 0)
    bottomGlow:SetHeight(1)
    bottomGlow:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 4, 3)
    bottomGlow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -4, 3)
    bar.bottomGlow = bottomGlow

    local hoverGlow = bar:CreateTexture(nil, "HIGHLIGHT")
    hoverGlow:SetPoint("TOPLEFT", bar, "TOPLEFT", 3, -3)
    hoverGlow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -3, 3)
    bar.hoverGlow = hoverGlow

    -- Colored left metric accent stripe shown ONLY in minimized mode
    local minAccentBar = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    minAccentBar:SetWidth(3)
    minAccentBar:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, -4)
    minAccentBar:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 4, 4)
    minAccentBar:Hide()
    bar.minAccentBar = minAccentBar

    local headerFS = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    headerFS:SetJustifyH("LEFT")
    if headerFS.SetWordWrap then headerFS:SetWordWrap(false) end
    if headerFS.SetMaxLines then headerFS:SetMaxLines(1) end
    StyleThickOutline(headerFS, 11.5, "|cff00aeffWE|r |cfff5a623HUD|r")
    if headerFS.SetShadowColor then headerFS:SetShadowColor(0, 0, 0, 1.0) end
    if headerFS.SetShadowOffset then headerFS:SetShadowOffset(1, -1) end
    bar.headerFS = headerFS

    local layoutBtn = CreateFrame("Button", "WOWEnginePerfHUDLayoutBtn", bar, "UIPanelButtonTemplate")
    StyleHUDMiniButton(layoutBtn, "Side", 34, "|cff00aeffToggle HUD Layout|r", "Switch between default Top-Right-Center bar and Right-Screen-Side panel (positioned clear of Minimap & Questie).")
    layoutBtn:SetScript("OnClick", function()
        PT:ToggleHUDLayoutMode()
    end)
    bar.layoutBtn = layoutBtn

    local collapseBtn = CreateFrame("Button", "WOWEnginePerfHUDCollapseBtn", bar, "UIPanelButtonTemplate")
    StyleHUDMiniButton(collapseBtn, "-", 18, "|cfff5a623Minimize / Expand HUD|r", "Shrink into a compact small bar showing your selected metric, or expand back to full counters.")
    collapseBtn:SetScript("OnClick", function()
        PT:ToggleHUDCollapsed()
    end)
    bar.collapseBtn = collapseBtn

    local hideBtn = CreateFrame("Button", "WOWEnginePerfHUDHideBtn", bar, "UIPanelButtonTemplate")
    StyleHUDMiniButton(hideBtn, "x", 18, "|cffff6b6bHide Performance HUD|r", "Cleanly hide the HUD bar. Re-enable anytime with /he perf hud or the HUD Manager.")
    hideBtn:SetScript("OnClick", function()
        PT:HideHUD()
    end)
    bar.hideBtn = hideBtn

    ApplyBlueGoldBackdrop(bar, 0.97, {
        kind = "hud",
        onThemeChanged = function(fr, mode)
            ApplyHUDCounterTheme(fr, mode)
            if not fr._themeRefreshing then
                fr._themeRefreshing = true
                PT:RefreshAllHUDCounters()
                fr._themeRefreshing = false
            end
        end,
    })
    ApplyHUDCounterTheme(bar, nil)

    bar:SetScript("OnDragStart", function(self) StartHUDBarDrag(self) end)
    bar:SetScript("OnDragStop", function(self) StopHUDBarDrag(self) end)
    bar:SetScript("OnMouseUp", function(self)
        if self._isDragging then StopHUDBarDrag(self) end
    end)
    bar:SetScript("OnHide", function(self)
        if self._isDragging then
            self:StopMovingOrSizing()
            self._isDragging = false
        end
    end)
    bar:SetScript("OnClick", function(self, button)
        if self.wasDragged then
            self.wasDragged = false
            return
        end
        local db = PT:EnsureDB()
        if button == "RightButton" then
            OpenHUDContextMenu(db.hud.collapsed and db.hud.minimizedCounterId or nil, self)
        elseif db.hud.collapsed then
            PT:ToggleHUDCollapsed()
        else
            PT:OpenHUDManager()
        end
    end)
    bar:SetScript("OnEnter", function(self)
        if not GameTooltip or self._isDragging then return end
        local db = PT:EnsureDB()
        local minId = db.hud.minimizedCounterId or "gold_hr"
        local minDef = HUD_DEF_BY_ID[minId] or HUD_COUNTER_DEFS[2]
        local minCfg = db.hud.counters[minId]
        local minScope = (minCfg and minCfg.scope) or "char"
        AnchorHUDTooltipSafe(self)
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cff00aeffWOWEngine|r |cfff5a623Performance HUD|r")
        GameTooltip:AddLine("Layout: |cffffd100" .. ((db.hud.layoutMode == "side") and "Right-Side Panel" or "Top-Right-Center Bar") .. "|r"
            .. (db.hud.collapsed and " |cff88ccff(Minimized)|r" or ""), 1, 1, 1)
        if db.hud.collapsed and minDef then
            GameTooltip:AddLine(string.format("%s Minimized Metric: |cffffd100%s|r (%s)", HUD_STAR_ICON, minDef.label, (minScope == "account") and "Account" or "Character"), 0.9, 0.95, 1.0, true)
            local _, meta = FormatHUDCounterText(minId, minScope, true, false)
            if meta and meta.hr and meta.day then
                GameTooltip:AddLine(string.format("Rolling Hour: XP %s | Gold %s | Quests %d", FormatCompactNumber(meta.hr.xp), FormatCompactGold(meta.hr.gTotal, false), meta.hr.quests or 0), 0.85, 0.92, 1.0, true)
            end
            GameTooltip:AddLine("|cff2ecc71Left-Click:|r Expand back to full HUD bar", 0.85, 0.95, 0.85, true)
        else
            GameTooltip:AddLine("|cff2ecc71Left-Click Metric:|r Open Running Graph Popup", 0.85, 0.95, 0.85, true)
        end
        GameTooltip:AddLine("|cfff5a623Right-Click:|r Layout, Minimized Metric, Lock & HUD Options", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine(db.hud.locked and "|cffaaaaaaDrag disabled (Locked)|r" or "|cff00aeffDrag:|r Move freely anywhere on screen", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    PT.hudBarFrame = bar
    return bar
end

local function EnsureHUDMetricPill(counterId, parentBar)
    if PT.hudPills[counterId] then return PT.hudPills[counterId] end
    local def = HUD_DEF_BY_ID[counterId]
    if not def or not parentBar then return nil end

    local existing = _G["WOWEnginePerfHUD_" .. counterId]
    if type(existing) == "table" and existing.txt then
        if existing.SetParent then pcall(existing.SetParent, existing, parentBar) end
        PT.hudPills[counterId] = existing
        PT.hudFrames[counterId] = existing
        return existing
    end

    local f = CreateFrame("Button", "WOWEnginePerfHUD_" .. counterId, parentBar)
    f:SetSize(156, 22)
    f:EnableMouse(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f.counterId = counterId

    local innerShade = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    innerShade:SetAllPoints(f)
    f.innerShade = innerShade

    local topGlow = f:CreateTexture(nil, "ARTWORK", nil, 0)
    topGlow:SetHeight(1)
    topGlow:SetPoint("TOPLEFT", f, "TOPLEFT", 1, 0)
    topGlow:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, 0)
    f.topGlow = topGlow

    local bottomGlow = f:CreateTexture(nil, "ARTWORK", nil, 0)
    bottomGlow:SetHeight(1)
    bottomGlow:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 0)
    bottomGlow:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 0)
    f.bottomGlow = bottomGlow

    local accentBar = f:CreateTexture(nil, "ARTWORK", nil, 1)
    accentBar:SetWidth(3)
    accentBar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    accentBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
    f.accentBar = accentBar

    local hoverGlow = f:CreateTexture(nil, "HIGHLIGHT")
    hoverGlow:SetAllPoints(f)
    f.hoverGlow = hoverGlow

    -- ERR-021: Left-justified with explicit 10px left padding clear of the 3px accent stripe (zero left-edge text clipping)
    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", f, "LEFT", 10, 0)
    txt:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    txt:SetJustifyH("LEFT")
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    if txt.SetMaxLines then txt:SetMaxLines(1) end
    StyleThickOutline(txt, 11.5, "")
    if txt.SetShadowColor then txt:SetShadowColor(0, 0, 0, 1.0) end
    if txt.SetShadowOffset then txt:SetShadowOffset(1, -1) end
    f.txt = txt

    ApplyHUDCounterTheme(f, nil)

    f:SetScript("OnDragStart", function() StartHUDBarDrag(PT.hudBarFrame) end)
    f:SetScript("OnDragStop", function() StopHUDBarDrag(PT.hudBarFrame) end)
    f:SetScript("OnMouseUp", function()
        if PT.hudBarFrame and PT.hudBarFrame._isDragging then
            StopHUDBarDrag(PT.hudBarFrame)
        end
    end)

    f:SetScript("OnClick", function(self, button)
        if PT.hudBarFrame and PT.hudBarFrame.wasDragged then
            PT.hudBarFrame.wasDragged = false
            return
        end
        local db = PT:EnsureDB()
        local cCfg = db.hud.counters[self.counterId]
        if button == "RightButton" then
            OpenHUDContextMenu(self.counterId, self)
        else
            local _, curKey = PT:GetOrCreateCurrentCharRecord()
            local scopeArg = (cCfg and cCfg.scope == "account") and "account" or curKey
            PT:OpenGraphPopup(def.metric, scopeArg, nil, (self.counterId == "gold_auc" or self.counterId == "gold_loot" or self.counterId == "gold_quest" or self.counterId == "gold_trade" or self.counterId == "afk_time"))
        end
    end)

    f:SetScript("OnEnter", function(self)
        if not GameTooltip or (PT.hudBarFrame and PT.hudBarFrame._isDragging) then return end
        local db = PT:EnsureDB()
        local cCfg = db.hud.counters[self.counterId]
        local scope = (cCfg and cCfg.scope) or "char"
        local isMinSel = (db.hud.minimizedCounterId == self.counterId)
        local _, meta = FormatHUDCounterText(self.counterId, scope, false, isMinSel)
        AnchorHUDTooltipSafe(self)
        GameTooltip:ClearLines()
        GameTooltip:AddLine(string.format("|cff00aeffWOWEngine|r |cfff5a623%s|r (%s)", def.label, (scope == "account") and "Account" or "Character"))
        if isMinSel then
            GameTooltip:AddLine(HUD_STAR_ICON .. " |cffffd100Selected Minimized HUD Metric|r", 1, 0.9, 0.4)
        end
        if meta and meta.hr and meta.day then
            local hr, day = meta.hr, meta.day
            GameTooltip:AddLine(string.format("Rolling Hour: XP %s | Gold %s | Quests %d", FormatCompactNumber(hr.xp), FormatCompactGold(hr.gTotal, false), hr.quests or 0), 0.9, 0.95, 1.0, true)
            GameTooltip:AddLine(string.format("Last 24h Gold: AH %s | Loot %s | Qst %s | Trade %s",
                FormatCompactGold(day.gAuc, false), FormatCompactGold(day.gLoot, false),
                FormatCompactGold(day.gQuest, false), FormatCompactGold(day.gTrade, false)), 0.85, 0.90, 0.98, true)
            GameTooltip:AddLine(string.format("Last 24h Time: Active %s | AFK/Idle %s", FormatDuration(day.activeSec), FormatDuration(day.afkSec)), 0.78, 0.96, 0.82, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff2ecc71Left-Click:|r Open Running Graph Popup", 0.85, 0.85, 0.85, true)
        GameTooltip:AddLine("|cfff5a623Right-Click:|r Scope, Set Minimized Metric, Layout & HUD Options", 0.85, 0.85, 0.85, true)
        GameTooltip:AddLine(db.hud.locked and "|cffaaaaaaDrag disabled (Locked)|r" or "|cff00aeffDrag:|r Move HUD bar anywhere on screen", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    PT.hudPills[counterId] = f
    PT.hudFrames[counterId] = f
    return f
end

local function ApplyHUDBarAnchor(bar, barW, barH, forceReposition)
    if type(bar) ~= "table" or bar._isDragging then return end
    local db = PT:EnsureDB()
    local mode = (db.hud.layoutMode == "side") and "side" or "top"
    if (not forceReposition) and bar._appliedLayoutMode == mode then
        return
    end
    local saved = (mode == "side") and db.hud.sidePos or db.hud.topPos
    bar:ClearAllPoints()
    if type(saved) == "table" and type(saved.point) == "string" and type(saved.x) == "number" and type(saved.y) == "number" then
        bar:SetPoint(saved.point, UIParent, saved.relPoint or saved.point, saved.x, saved.y)
    elseif mode == "side" then
        local pt, relPt, x, y = ComputeSafeRightSidePos(barW, barH)
        bar:SetPoint(pt, UIParent, relPt, x, y)
    else
        local pt, relPt, x, y = ComputeDefaultTopPos(barW)
        bar:SetPoint(pt, UIParent, relPt, x, y)
    end
    bar._appliedLayoutMode = mode
end

-- Reusable HUD pill & signature lists to avoid table GC churn on every heartbeat (FU-068+)
local hudActivePills = {}
local hudActiveSigParts = {}

function PT:RefreshAllHUDCounters(forceReposition)
    local db = PT:EnsureDB()
    if PT.hudBarFrame and PT.hudBarFrame._isDragging then
        return
    end
    if not db.hud.enabled then
        if PT.hudBarFrame and PT.hudBarFrame:IsShown() then PT.hudBarFrame:Hide() end
        return
    end

    local bar = EnsureHUDBarFrame()
    if not bar then return end

    local themeMode = GetActiveThemeMode()
    if forceReposition or bar._lastAppliedTheme ~= themeMode then
        ApplyHUDCounterTheme(bar, themeMode)
        bar._lastAppliedTheme = themeMode
    end

    local layoutMode = (db.hud.layoutMode == "side") and "side" or "top"
    local collapsed = (db.hud.collapsed == true)
    local minCounterId = (type(db.hud.minimizedCounterId) == "string" and HUD_DEF_BY_ID[db.hud.minimizedCounterId])
        and db.hud.minimizedCounterId or "gold_hr"

    -- Collect enabled metric pills (reusing table + skipping unchanged SetText/Theme/Width work)
    for k = #hudActivePills, 1, -1 do hudActivePills[k] = nil end
    local layoutDirty = (forceReposition == true)
        or (bar._lastLayoutMode ~= layoutMode)
        or (bar._lastCollapsed ~= collapsed)
        or (bar._lastMinCounterId ~= minCounterId)
        or (not bar:IsShown())

    for k = #hudActiveSigParts, 1, -1 do hudActiveSigParts[k] = nil end
    for _, def in ipairs(HUD_COUNTER_DEFS) do
        local cCfg = db.hud.counters[def.id]
        local pill = EnsureHUDMetricPill(def.id, bar)
        if pill then
            if cCfg and cCfg.enabled and not collapsed then
                local isStarred = (def.id == minCounterId)
                local line, meta = FormatHUDCounterText(def.id, cCfg.scope, false, isStarred)
                local ac = meta and meta.accentColor or nil
                local acKey = ac and (tostring(ac[1]) .. "," .. tostring(ac[2]) .. "," .. tostring(ac[3])) or ""
                if forceReposition or pill._lastAppliedTheme ~= themeMode or pill._lastAccentKey ~= acKey then
                    if ac then pill._lastAccentColor = ac end
                    ApplyHUDCounterTheme(pill, themeMode, ac)
                    pill._lastAppliedTheme = themeMode
                    pill._lastAccentKey = acKey
                end
                if forceReposition or pill._lastLine ~= line or not pill._calcW then
                    pill.txt:SetText(line)
                    pill._lastLine = line
                    local strW = MeasureHUDTextWidth(pill.txt, pill, 10, pill, -8)
                    local starPad = isStarred and 6 or 0
                    local newW = math.max(128, math.min(252, math.ceil(strW) + 24 + starPad))
                    if newW ~= pill._calcW then
                        pill._calcW = newW
                        layoutDirty = true
                    end
                end
                if not pill:IsShown() then layoutDirty = true end
                table.insert(hudActivePills, pill)
                table.insert(hudActiveSigParts, def.id .. ":" .. tostring(pill._calcW))
            else
                if pill:IsShown() then
                    pill:Hide()
                    layoutDirty = true
                end
            end
        end
    end

    local activeSig = table.concat(hudActiveSigParts, "|")
    if bar._lastActiveSig ~= activeSig then
        bar._lastActiveSig = activeSig
        layoutDirty = true
    end

    -- Collapsed / minimized bar: update text & only re-layout if width or mode changed
    if collapsed or #hudActivePills == 0 then
        local minCfg = db.hud.counters[minCounterId]
        local minScope = (minCfg and minCfg.scope) or "char"
        local minLine, minMeta = FormatHUDCounterText(minCounterId, minScope, true, false)
        local displayMinLine = (minLine ~= "") and minLine or "|cff00aeffWE|r |cfff5a623HUD|r"
        local minAc = (minMeta and minMeta.accentColor) or HUD_ACCENT_COLORS[minCounterId] or { 0.961, 0.651, 0.137, 1.0 }
        local minAcKey = tostring(minAc[1]) .. "," .. tostring(minAc[2]) .. "," .. tostring(minAc[3])
        if bar.minAccentBar and (layoutDirty or bar._lastMinAcKey ~= minAcKey) then
            SetHUDTextureColor(bar.minAccentBar, minAc[1], minAc[2], minAc[3], minAc[4] or 1.0)
            bar.minAccentBar:Show()
            bar._lastMinAcKey = minAcKey
        end
        if not layoutDirty and bar._lastMinLine == displayMinLine then
            return
        end
        bar._lastMinLine = displayMinLine
        bar.layoutBtn:SetText((layoutMode == "side") and "Top" or "Side")
        bar.collapseBtn:SetText(collapsed and "+" or "-")

        bar.hideBtn:ClearAllPoints()
        bar.hideBtn:SetPoint("RIGHT", bar, "RIGHT", -5, 0)
        bar.collapseBtn:ClearAllPoints()
        bar.collapseBtn:SetPoint("RIGHT", bar.hideBtn, "LEFT", -2, 0)
        bar.layoutBtn:ClearAllPoints()
        bar.layoutBtn:SetPoint("RIGHT", bar.collapseBtn, "LEFT", -2, 0)
        bar.layoutBtn:SetWidth(34)

        bar.headerFS:ClearAllPoints()
        bar.headerFS:SetPoint("LEFT", bar, "LEFT", 11, 0)
        bar.headerFS:SetText(displayMinLine)
        local minStrW = MeasureHUDTextWidth(bar.headerFS)
        bar.headerFS:SetPoint("RIGHT", bar.layoutBtn, "LEFT", -6, 0)
        bar.headerFS:Show()

        local barW = math.max(176, math.min(286, math.ceil(minStrW) + 18 + 80))
        local barH = 26
        bar._lastLayoutMode = layoutMode
        bar._lastCollapsed = collapsed
        bar._lastMinCounterId = minCounterId
        bar:SetSize(barW, barH)
        ApplyHUDBarAnchor(bar, barW, barH, forceReposition)
        bar:Show()
        return
    end

    if not layoutDirty then
        return
    end

    -- Single unified control trio on WOWEnginePerfHUDBar (zero duplicate Side | x controls across sub-rows)
    bar.layoutBtn:SetText((layoutMode == "side") and "Top" or "Side")
    bar.collapseBtn:SetText(collapsed and "+" or "-")

    local barW, barH = 186, 26
    if layoutMode == "side" then
        -- Right-screen-side vertical instrument bar (positioned clear of Minimap & Questie tracker)
        if bar.minAccentBar then bar.minAccentBar:Hide() end
        local maxPillW = 178
        for _, pill in ipairs(hudActivePills) do
            if pill._calcW and pill._calcW > maxPillW then maxPillW = pill._calcW end
        end
        maxPillW = math.min(252, maxPillW)
        barW = maxPillW + 12
        local hdrH = 24

        bar.hideBtn:ClearAllPoints()
        bar.hideBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -5, -4)
        bar.collapseBtn:ClearAllPoints()
        bar.collapseBtn:SetPoint("RIGHT", bar.hideBtn, "LEFT", -2, 0)
        bar.layoutBtn:ClearAllPoints()
        bar.layoutBtn:SetPoint("RIGHT", bar.collapseBtn, "LEFT", -2, 0)
        bar.layoutBtn:SetWidth(34)

        bar.headerFS:ClearAllPoints()
        bar.headerFS:SetPoint("TOPLEFT", bar, "TOPLEFT", 10, -7)
        bar.headerFS:SetPoint("RIGHT", bar.layoutBtn, "LEFT", -6, 0)
        bar.headerFS:SetText("|cff00aeffWE|r |cfff5a623HUD|r")
        bar.headerFS:Show()

        local yOff = -(hdrH + 3)
        for _, pill in ipairs(hudActivePills) do
            pill:ClearAllPoints()
            pill:SetSize(maxPillW, 22)
            pill:SetPoint("TOPLEFT", bar, "TOPLEFT", 6, yOff)
            pill:Show()
            yOff = yOff - 25
        end
        barH = hdrH + 6 + (#hudActivePills * 25)
    else
        -- Default top-right-center horizontal instrument bar
        if bar.minAccentBar then bar.minAccentBar:Hide() end
        bar.headerFS:Hide()
        local xOff = 6
        for _, pill in ipairs(hudActivePills) do
            pill:ClearAllPoints()
            pill:SetSize(pill._calcW or 144, 22)
            pill:SetPoint("LEFT", bar, "LEFT", xOff, 0)
            pill:Show()
            xOff = xOff + (pill._calcW or 144) + 4
        end
        bar.layoutBtn:ClearAllPoints()
        bar.layoutBtn:SetWidth(34)
        bar.layoutBtn:SetPoint("LEFT", bar, "LEFT", xOff + 2, 0)
        bar.collapseBtn:ClearAllPoints()
        bar.collapseBtn:SetPoint("LEFT", bar.layoutBtn, "RIGHT", 2, 0)
        bar.hideBtn:ClearAllPoints()
        bar.hideBtn:SetPoint("LEFT", bar.collapseBtn, "RIGHT", 2, 0)
        barW = xOff + 34 + 18 + 18 + 12
        barH = 30
    end

    bar._lastLayoutMode = layoutMode
    bar._lastCollapsed = collapsed
    bar._lastMinCounterId = minCounterId
    bar:SetSize(barW, barH)
    ApplyHUDBarAnchor(bar, barW, barH, forceReposition)
    bar:Show()
end

function PT:SetHUDMinimizedCounter(counterId)
    if type(counterId) ~= "string" or not HUD_DEF_BY_ID[counterId] then return end
    local db = PT:EnsureDB()
    db.hud.minimizedCounterId = counterId
    PT:RefreshAllHUDCounters(false)
    PT:RefreshHUDManager()
    local def = HUD_DEF_BY_ID[counterId]
    if def and NS and type(NS.Print) == "function" then
        NS:Print(string.format("Minimized HUD metric set to %s |cfff5a623%s|r.", HUD_STAR_ICON, def.label))
    end
end

function PT:RefreshHUDCounter(counterId)
    PT:RefreshAllHUDCounters(false)
end

function PT:SetHUDLayoutMode(mode)
    if mode ~= "top" and mode ~= "side" then return end
    local db = PT:EnsureDB()
    db.hud.layoutMode = mode
    db.hud.enabled = true
    PT:RefreshAllHUDCounters(true)
    PT:RefreshHUDManager()
    NS:Print("Performance HUD layout: " .. ((mode == "side") and "|cff00aeffRight-Side Panel|r (clear of Minimap & Questie)" or "|cfff5a623Top-Right-Center Bar|r"))
end

function PT:ToggleHUDLayoutMode()
    local db = PT:EnsureDB()
    PT:SetHUDLayoutMode((db.hud.layoutMode == "side") and "top" or "side")
end

function PT:ToggleHUDCollapsed()
    local db = PT:EnsureDB()
    db.hud.collapsed = not db.hud.collapsed
    if not db.hud.enabled then db.hud.enabled = true end
    PT:RefreshAllHUDCounters(false)
    PT:RefreshHUDManager()
end

function PT:HideHUD()
    local db = PT:EnsureDB()
    db.hud.enabled = false
    PT:RefreshAllHUDCounters(false)
    PT:RefreshHUDManager()
    NS:Print("Performance HUD hidden. Type |cffffd100/he perf hud|r or open HUD Manager to show it again.")
end

function PT:ToggleHUDMaster()
    local db = PT:EnsureDB()
    db.hud.enabled = not db.hud.enabled
    PT:RefreshAllHUDCounters(false)
    PT:RefreshHUDManager()
    NS:Print("Performance HUD: " .. (db.hud.enabled and "|cff2ecc71ON|r (Drag freely • Toggle Top/Side, Collapse, or Hide inline)" or "|cffff9900OFF|r"))
end

function PT:OpenHUDManager()
    local db = PT:EnsureDB()
    local f = PT.hudConfigFrame
    if not f then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", "WOWEnginePerfHUDManagerFrame", UIParent, template)
        f:SetSize(468, 432)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f, 0.97)
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEnginePerfHUDManagerFrame") end

        local hdr = f:CreateTexture(nil, "ARTWORK")
        hdr:SetPoint("TOPLEFT", 4, -4)
        hdr:SetPoint("TOPRIGHT", -4, -4)
        hdr:SetHeight(42)
        if hdr.SetColorTexture then hdr:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        StyleThickOutline(title, 14, "|cff00aeffWOWEngine|r |cfff5a623HUD Counters Manager|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetText("Check Show for expanded metrics • Check Min " .. HUD_STAR_ICON .. " for minimized bar")

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = hdr,
                headerHeight = 42,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
            })
        end

        -- Master Controls Row (FU-027: Top/Side Layout + Compact Collapse toggles; NO reset-position button)
        local masterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        masterBtn:SetSize(112, 22)
        masterBtn:SetPoint("TOPLEFT", 14, -54)
        masterBtn:SetScript("OnClick", function()
            db.hud.enabled = not db.hud.enabled
            PT:RefreshAllHUDCounters(false)
            PT:RefreshHUDManager()
        end)
        f.masterBtn = masterBtn

        local layoutBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        layoutBtn:SetSize(154, 22)
        layoutBtn:SetPoint("LEFT", masterBtn, "RIGHT", 6, 0)
        layoutBtn:SetScript("OnClick", function()
            PT:ToggleHUDLayoutMode()
        end)
        f.layoutBtn = layoutBtn

        local collapseBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        collapseBtn:SetSize(162, 22)
        collapseBtn:SetPoint("LEFT", layoutBtn, "RIGHT", 6, 0)
        collapseBtn:SetScript("OnClick", function()
            PT:ToggleHUDCollapsed()
        end)
        f.collapseBtn = collapseBtn

        -- Column Header Strip (Show | Counter Metric | Min ★ | Scope | Graph)
        local colHdr = CreateFrame("Frame", nil, f)
        colHdr:SetPoint("TOPLEFT", 14, -82)
        colHdr:SetPoint("TOPRIGHT", -14, -82)
        colHdr:SetHeight(18)
        local chBg = colHdr:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHdr)
        if chBg.SetColorTexture then chBg:SetColorTexture(0.06, 0.16, 0.32, 0.85) end

        local hShow = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hShow:SetPoint("LEFT", colHdr, "LEFT", 2, 0)
        hShow:SetWidth(34)
        hShow:SetJustifyH("LEFT")
        hShow:SetText("|cffffd100Show|r")

        local hMet = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hMet:SetPoint("LEFT", colHdr, "LEFT", 36, 0)
        hMet:SetWidth(164)
        hMet:SetJustifyH("LEFT")
        hMet:SetText("|cffffd100HUD Metric|r")

        local hMin = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hMin:SetPoint("RIGHT", colHdr, "RIGHT", -182, 0)
        hMin:SetWidth(54)
        hMin:SetJustifyH("CENTER")
        hMin:SetText("|cffffd100Min|r " .. HUD_STAR_ICON)

        local hSc = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hSc:SetPoint("RIGHT", colHdr, "RIGHT", -84, 0)
        hSc:SetWidth(94)
        hSc:SetJustifyH("CENTER")
        hSc:SetText("|cffffd100Scope|r")

        local hGr = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hGr:SetPoint("RIGHT", colHdr, "RIGHT", -4, 0)
        hGr:SetWidth(74)
        hGr:SetJustifyH("CENTER")
        hGr:SetText("|cffffd100Graph|r")

        -- 8 Counter Toggle Rows (with Show checkbox + Minimized ★ selector checkbox)
        f.rows = {}
        for idx, def in ipairs(HUD_COUNTER_DEFS) do
            local rowY = -104 - (idx - 1) * 28
            local row = CreateFrame("Frame", nil, f)
            row:SetPoint("TOPLEFT", 14, rowY)
            row:SetPoint("TOPRIGHT", -14, rowY)
            row:SetHeight(24)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            if bg.SetColorTexture then
                bg:SetColorTexture(0.05, 0.12, 0.24, (idx % 2 == 0) and 0.65 or 0.42)
            end

            local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            cb:SetSize(22, 22)
            cb:SetPoint("LEFT", 4, 0)
            cb:SetScript("OnClick", function(self)
                local cCfg = db.hud.counters[def.id]
                cCfg.enabled = self:GetChecked() and true or false
                if cCfg.enabled and not db.hud.enabled then
                    db.hud.enabled = true
                end
                PT:RefreshAllHUDCounters(false)
                PT:RefreshHUDManager()
            end)

            local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("LEFT", cb, "RIGHT", 4, 0)
            lbl:SetWidth(166)
            lbl:SetJustifyH("LEFT")
            if lbl.SetWordWrap then lbl:SetWordWrap(false) end
            lbl:SetText("|cfff5a623" .. def.label .. "|r")

            -- ERR-021 / FU-027: Mutually exclusive checkbox selecting which counter displays when HUD is minimized
            local minCb = CreateFrame("CheckButton", "WOWEnginePerfHUDMinCb_" .. def.id, row, "UICheckButtonTemplate")
            minCb:SetSize(22, 22)
            minCb:SetPoint("RIGHT", row, "RIGHT", -198, 0)
            minCb:SetScript("OnClick", function(self)
                -- Always keep one selected minimized counter (clicking selects this counter)
                self:SetChecked(true)
                PT:SetHUDMinimizedCounter(def.id)
            end)
            minCb:SetScript("OnEnter", function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:ClearLines()
                GameTooltip:AddLine(HUD_STAR_ICON .. " |cffffd100Minimized HUD Counter|r")
                GameTooltip:AddLine("Display |cfff5a623" .. def.label .. "|r cleanly (without [C] prefix) when the HUD is minimized. Marked with a star when expanded.", 0.9, 0.95, 1.0, true)
                GameTooltip:Show()
            end)
            minCb:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            local scopeBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            scopeBtn:SetSize(94, 20)
            scopeBtn:SetPoint("RIGHT", row, "RIGHT", -84, 0)
            scopeBtn:SetScript("OnClick", function()
                local cCfg = db.hud.counters[def.id]
                cCfg.scope = (cCfg.scope == "account") and "char" or "account"
                PT:RefreshAllHUDCounters(false)
                PT:RefreshHUDManager()
            end)

            local graphBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            graphBtn:SetSize(74, 20)
            graphBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            FitBtnText(graphBtn, "Graph")
            graphBtn:SetScript("OnClick", function()
                local cCfg = db.hud.counters[def.id]
                local _, curKey = PT:GetOrCreateCurrentCharRecord()
                PT:OpenGraphPopup(def.metric, (cCfg.scope == "account") and "account" or curKey, nil, false)
            end)

            f.rows[def.id] = { cb = cb, lbl = lbl, minCb = minCb, scopeBtn = scopeBtn, def = def }
        end

        -- Footer Presets + Lock Dragging (no reset-position button)
        local allOnBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        allOnBtn:SetSize(74, 22)
        allOnBtn:SetPoint("BOTTOMLEFT", 14, 14)
        FitBtnText(allOnBtn, "All 9")
        allOnBtn:SetScript("OnClick", function()
            db.hud.enabled = true
            db.hud.collapsed = false
            for _, def in ipairs(HUD_COUNTER_DEFS) do db.hud.counters[def.id].enabled = true end
            PT:RefreshAllHUDCounters(false)
            PT:RefreshHUDManager()
        end)

        local coreBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        coreBtn:SetSize(80, 22)
        coreBtn:SetPoint("LEFT", allOnBtn, "RIGHT", 6, 0)
        FitBtnText(coreBtn, "Core 4")
        coreBtn:SetScript("OnClick", function()
            db.hud.enabled = true
            db.hud.collapsed = false
            for _, def in ipairs(HUD_COUNTER_DEFS) do db.hud.counters[def.id].enabled = def.defaultOn end
            PT:RefreshAllHUDCounters(false)
            PT:RefreshHUDManager()
        end)

        local lockBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        lockBtn:SetSize(104, 22)
        lockBtn:SetPoint("LEFT", coreBtn, "RIGHT", 6, 0)
        lockBtn:SetScript("OnClick", function()
            db.hud.locked = not db.hud.locked
            PT:RefreshAllHUDCounters(false)
            PT:RefreshHUDManager()
        end)
        f.lockBtn = lockBtn

        local hideAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hideAllBtn:SetSize(74, 22)
        hideAllBtn:SetPoint("LEFT", lockBtn, "RIGHT", 6, 0)
        FitBtnText(hideAllBtn, "Hide")
        hideAllBtn:SetScript("OnClick", function()
            PT:HideHUD()
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(72, 22)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 14)
        FitBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        PT.hudConfigFrame = f
    end

    PT:RefreshHUDManager()
    f:Show()
    f:Raise()
end

function PT:RefreshHUDManager()
    local f = PT.hudConfigFrame
    if not f then return end
    local db = PT:EnsureDB()
    local minId = (type(db.hud.minimizedCounterId) == "string" and HUD_DEF_BY_ID[db.hud.minimizedCounterId])
        and db.hud.minimizedCounterId or "gold_hr"
    FitBtnText(f.masterBtn, db.hud.enabled and "|cff2ecc71HUD: ON|r" or "HUD: OFF")
    if f.layoutBtn then
        FitBtnText(f.layoutBtn, (db.hud.layoutMode == "side") and "Layout: Right Side" or "Layout: Top Bar")
    end
    if f.collapseBtn then
        FitBtnText(f.collapseBtn, db.hud.collapsed and "Bar: Minimized" or "Bar: Expanded")
    end
    if f.lockBtn then
        FitBtnText(f.lockBtn, db.hud.locked and "Drag: Locked" or "Drag: Free")
    end
    for _, def in ipairs(HUD_COUNTER_DEFS) do
        local r = f.rows[def.id]
        local cCfg = db.hud.counters[def.id]
        if r and cCfg then
            local isMin = (def.id == minId)
            r.cb:SetChecked(cCfg.enabled and true or false)
            if r.minCb then r.minCb:SetChecked(isMin) end
            if r.lbl then
                r.lbl:SetText((isMin and (HUD_STAR_ICON .. " ") or "") .. "|cfff5a623" .. def.label .. "|r")
            end
            FitBtnText(r.scopeBtn, (cCfg.scope == "account") and "Scope: Acct" or "Scope: Char")
        end
    end
end

-- ============================================================
-- 5. STANDALONE RUNNING GRAPH POPUP WINDOW + DEEP-DIVE MODE
-- ============================================================

local function GetSortedCharList()
    local db = PT:EnsureDB()
    local list = {}
    for k, rec in pairs(db.chars) do
        if type(rec) == "table" then
            table.insert(list, rec)
        end
    end
    local _, curKey = PT:GetOrCreateCurrentCharRecord()
    table.sort(list, function(a, b)
        local aSelf = (a.key == curKey) and 0 or 1
        local bSelf = (b.key == curKey) and 0 or 1
        if aSelf ~= bSelf then return aSelf < bSelf end
        return (tonumber(a.lastSeen) or 0) > (tonumber(b.lastSeen) or 0)
    end)
    return list
end

local function DrawChartSegment(parent, linePool, idx, x1, y1, x2, y2, r, g, b, a)
    local line = linePool[idx]
    if not line then
        if type(parent.CreateLine) == "function" then
            local ok, ln = pcall(parent.CreateLine, parent, nil, "OVERLAY")
            if ok and ln then
                ln:SetThickness(2)
                line = ln
            end
        end
        if not line then
            -- Fallback thin dot marker if CreateLine is unavailable
            line = parent:CreateTexture(nil, "OVERLAY")
            line:SetSize(4, 4)
            line._isFallbackDot = true
        end
        linePool[idx] = line
    end

    if line._isFallbackDot then
        line:ClearAllPoints()
        line:SetPoint("CENTER", parent, "BOTTOMLEFT", x2, y2)
        if line.SetColorTexture then line:SetColorTexture(r, g, b, a) end
        line:Show()
    else
        line:SetColorTexture(r, g, b, a)
        line:SetStartPoint("BOTTOMLEFT", parent, x1, y1)
        line:SetEndPoint("BOTTOMLEFT", parent, x2, y2)
        line:Show()
    end
end

function PT:OpenGraphPopup(metricOpt, scopeOpt, timeframeOpt, deepDiveOpt)
    if metricOpt then PT.graphMetric = metricOpt end
    if scopeOpt then PT.graphScope = scopeOpt end
    if timeframeOpt then PT.graphTimeframe = timeframeOpt end
    if deepDiveOpt ~= nil then PT.graphDeepDive = deepDiveOpt and true or false end

    if not PT.graphFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEnginePerfGraphFrame", UIParent, template)
        f:SetSize(824, 444)
        f:SetPoint("CENTER", UIParent, "CENTER", 30, 10)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f, 0.99)
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEnginePerfGraphFrame") end

        local hdr = f:CreateTexture(nil, "ARTWORK")
        hdr:SetPoint("TOPLEFT", 4, -4)
        hdr:SetPoint("TOPRIGHT", -4, -4)
        hdr:SetHeight(46)
        if hdr.SetColorTexture then hdr:SetColorTexture(0.06, 0.16, 0.34, 0.98) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local graphThemeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            graphThemeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 22, minWidth = 132 })
            if graphThemeBtn then
                graphThemeBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
            end
        end

        local titleRightAnchor = graphThemeBtn or closeBtn
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 18, -10)
        title:SetPoint("RIGHT", titleRightAnchor, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        StyleThickOutline(title, 15, "|cff00aeffWOWEngine|r |cfff5a623Performance Running Graph|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", titleRightAnchor, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.subtitle = sub

        -- Row 1 (y = -58): Dynamically-sized Metric Tabs + Flexible Scope Selector + Deep-Dive Toggle (zero "..." truncation)
        f.metricBtns = {}
        local prevMetricBtn = nil
        for _, mDef in ipairs(METRICS) do
            local mb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            mb:SetHeight(22)
            if prevMetricBtn then
                mb:SetPoint("LEFT", prevMetricBtn, "RIGHT", 5, 0)
            else
                mb:SetPoint("TOPLEFT", 18, -58)
            end
            FitBtnText(mb, mDef.label, 12, true, 88, 134)
            mb:SetScript("OnClick", function()
                PT.graphMetric = mDef.key
                PT:RefreshGraphPopup()
            end)
            f.metricBtns[mDef.key] = mb
            prevMetricBtn = mb
        end
        f.lastMetricBtn = prevMetricBtn

        local ddBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        ddBtn:SetHeight(22)
        ddBtn:SetPoint("TOPRIGHT", -18, -58)
        FitBtnText(ddBtn, "Deep-Dive: OFF", 12, true, 126, 152)
        ddBtn:SetScript("OnClick", function()
            PT.graphDeepDive = not PT.graphDeepDive
            PT:RefreshGraphPopup()
        end)
        f.ddBtn = ddBtn

        local scopeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        scopeBtn:SetHeight(22)
        scopeBtn:SetPoint("LEFT", prevMetricBtn, "RIGHT", 6, 0)
        scopeBtn:SetPoint("RIGHT", ddBtn, "LEFT", -6, 0)
        scopeBtn:SetScript("OnClick", function()
            local chars = GetSortedCharList()
            local cycle = { "account" }
            for _, rec in ipairs(chars) do table.insert(cycle, rec.key) end
            local nextIdx = 1
            for idx, v in ipairs(cycle) do
                if v == PT.graphScope then
                    nextIdx = (idx % #cycle) + 1
                    break
                end
            end
            PT.graphScope = cycle[nextIdx] or "account"
            PT:RefreshGraphPopup()
        end)
        scopeBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            AnchorTooltipOutside(self, f)
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cfff5a623Active Scope|r")
            GameTooltip:AddLine(tostring(self.fullScopeText or "Account Rollup"), 1, 1, 1)
            GameTooltip:AddLine("Click to cycle between Account Rollup and individual characters.", 0.78, 0.86, 0.94, true)
            GameTooltip:Show()
        end)
        scopeBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.scopeBtn = scopeBtn

        -- Row 2 (y = -86): 8 Timeframe Filter Tabs evenly spaced inside 824px width (zero overlap/clipping)
        f.tfBtns = {}
        local tfW = 94
        for idx, tfDef in ipairs(TIMEFRAMES) do
            local tb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            tb:SetSize(tfW, 21)
            tb:SetPoint("TOPLEFT", 18 + (idx - 1) * (tfW + 5), -86)
            FitBtnText(tb, tfDef.label, 8)
            tb:SetScript("OnClick", function()
                PT.graphTimeframe = tfDef.key
                PT:RefreshGraphPopup()
            end)
            f.tfBtns[tfDef.key] = tb
        end

        -- KPI Summary Strip (y = -114, theme-aware solid fill)
        local kpiBar = CreateFrame("Frame", nil, f)
        kpiBar:SetPoint("TOPLEFT", 18, -114)
        kpiBar:SetPoint("TOPRIGHT", -18, -114)
        kpiBar:SetHeight(24)
        local kpiBg = kpiBar:CreateTexture(nil, "BACKGROUND")
        kpiBg:SetAllPoints(kpiBar)
        f.kpiBg = kpiBg
        local kpiTxt = kpiBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        kpiTxt:SetPoint("LEFT", 10, 0)
        kpiTxt:SetPoint("RIGHT", -10, 0)
        kpiTxt:SetJustifyH("LEFT")
        if kpiTxt.SetWordWrap then kpiTxt:SetWordWrap(false) end
        f.kpiTxt = kpiTxt

        -- Native Chart Canvas (y = -144, height = 236, solid opaque panel fill)
        local chartWrap = CreateFrame("Frame", nil, f, template)
        chartWrap:SetPoint("TOPLEFT", 18, -144)
        chartWrap:SetPoint("TOPRIGHT", -18, -144)
        chartWrap:SetHeight(236)

        -- Plot area inside chartWrap (leaving 68px left for Y-axis labels, 28px bottom for X-axis labels)
        local plot = CreateFrame("Frame", nil, chartWrap)
        plot:SetPoint("TOPLEFT", chartWrap, "TOPLEFT", 68, -14)
        plot:SetPoint("BOTTOMRIGHT", chartWrap, "BOTTOMRIGHT", -16, 28)
        f.plot = plot

        f.yLabels = {}
        f.gridLines = {}
        for g = 0, 4 do
            local gl = plot:CreateTexture(nil, "BORDER")
            gl:SetHeight(1)
            local frac = g / 4
            gl:SetPoint("LEFT", plot, "BOTTOMLEFT", 0, math.floor(frac * 192))
            gl:SetPoint("RIGHT", plot, "BOTTOMRIGHT", 0, math.floor(frac * 192))
            if gl.SetColorTexture then gl:SetColorTexture(0.24, 0.38, 0.62, (g == 0) and 0.65 or 0.30) end
            f.gridLines[g] = gl

            local yl = chartWrap:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            yl:SetPoint("RIGHT", plot, "BOTTOMLEFT", -6, math.floor(frac * 192))
            yl:SetWidth(58)
            yl:SetJustifyH("RIGHT")
            f.yLabels[g] = yl
        end

        f.barCols = {}
        f.trendLines = {}
        f.xLabels = {}

        -- Deep-Dive Expanded Pane (shown only when PT.graphDeepDive == true, y = -388, height = 160, solid opaque panel fill)
        local ddPane = CreateFrame("Frame", nil, f, template)
        ddPane:SetPoint("TOPLEFT", 18, -388)
        ddPane:SetPoint("TOPRIGHT", -18, -388)
        ddPane:SetHeight(160)
        local ddTitle = ddPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ddTitle:SetPoint("TOPLEFT", 12, -10)
        ddTitle:SetPoint("RIGHT", -12, 0)
        ddTitle:SetJustifyH("LEFT")
        ddPane.title = ddTitle

        ddPane.rows = {}
        ddPane.barTracks = {}
        for i = 1, 5 do
            local r = CreateFrame("Frame", nil, ddPane)
            r:SetPoint("TOPLEFT", 12, -30 - (i - 1) * 24)
            r:SetPoint("TOPRIGHT", -12, -30 - (i - 1) * 24)
            r:SetHeight(20)

            local lbl = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("LEFT", 0, 0)
            lbl:SetWidth(156)
            lbl:SetJustifyH("LEFT")

            local barBg = r:CreateTexture(nil, "BACKGROUND")
            barBg:SetPoint("LEFT", 162, 0)
            barBg:SetSize(340, 14)
            table.insert(ddPane.barTracks, barBg)

            local barFill = r:CreateTexture(nil, "ARTWORK")
            barFill:SetPoint("LEFT", barBg, "LEFT", 0, 0)
            barFill:SetSize(2, 14)

            local valTxt = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            valTxt:SetPoint("LEFT", barBg, "RIGHT", 10, 0)
            valTxt:SetPoint("RIGHT", r, "RIGHT", -4, 0)
            valTxt:SetJustifyH("RIGHT")

            r.lbl = lbl
            r.barBg = barBg
            r.barFill = barFill
            r.valTxt = valTxt
            ddPane.rows[i] = r
        end
        f.ddPane = ddPane

        -- Footer Controls (dynamically padded, zero overlap)
        local matrixBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        matrixBtn:SetHeight(24)
        matrixBtn:SetPoint("BOTTOMLEFT", 18, 16)
        FitBtnText(matrixBtn, "Performance Matrix", 12, true, 146, 178)
        matrixBtn:SetScript("OnClick", function()
            PT:OpenPerformanceMatrix()
        end)

        local hudBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hudBtn:SetHeight(24)
        hudBtn:SetPoint("LEFT", matrixBtn, "RIGHT", 6, 0)
        FitBtnText(hudBtn, "HUD Counters", 12, true, 118, 146)
        hudBtn:SetScript("OnClick", function()
            PT:OpenHUDManager()
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetHeight(24)
        closeFoot:SetPoint("BOTTOMRIGHT", -18, 16)
        FitBtnText(closeFoot, "Close", 12, true, 84, 100)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local footHint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        footHint:SetPoint("LEFT", hudBtn, "RIGHT", 8, 0)
        footHint:SetPoint("RIGHT", closeFoot, "LEFT", -8, 0)
        footHint:SetJustifyH("CENTER")
        if footHint.SetWordWrap then footHint:SetWordWrap(false) end
        footHint:SetText("Hover any chart column for exact bucket breakdown")

        local function ApplyGraphInternalTheme(_, _, spec)
            local st = spec or GetActiveThemeSpec()
            if f.kpiBg and f.kpiBg.SetColorTexture and type(st.stripBgColor) == "table" then
                local c = st.stripBgColor
                f.kpiBg:SetColorTexture(c[1], c[2], c[3], c[4])
            end
            if type(ddPane.barTracks) == "table" and type(st.barTrackColor) == "table" then
                local c = st.barTrackColor
                for _, trk in ipairs(ddPane.barTracks) do
                    if trk and trk.SetColorTexture then trk:SetColorTexture(c[1], c[2], c[3], c[4]) end
                end
            end
            if type(f.gridLines) == "table" and type(st.gridLineColor) == "table" then
                local c = st.gridLineColor
                for g, gl in pairs(f.gridLines) do
                    if gl and gl.SetColorTexture then
                        gl:SetColorTexture(c[1], c[2], c[3], (g == 0) and 0.72 or (c[4] or 0.35))
                    end
                end
            end
        end

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = hdr,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                subPanels = { chartWrap, ddPane },
                onThemeChanged = ApplyGraphInternalTheme,
            })
        else
            ApplyGraphInternalTheme(f, "default", GetActiveThemeSpec())
        end

        PT.graphFrame = f
    end

    PT:RefreshGraphPopup()
    PT.graphFrame:Show()
    PT.graphFrame:Raise()
end

function PT:ToggleGraphPopup(metricOpt)
    if PT.graphFrame and PT.graphFrame.IsShown and PT.graphFrame:IsShown() then
        PT.graphFrame:Hide()
    else
        PT:OpenGraphPopup(metricOpt)
    end
end

function PT:RefreshGraphPopup()
    local f = PT.graphFrame
    if not f then return end

    local db = PT:EnsureDB()
    local scope = PT.graphScope or "account"
    if scope ~= "account" and not db.chars[scope] then
        scope = "account"
        PT.graphScope = "account"
    end

    local metric = PT.graphMetric or "gold"
    local tf = PT.graphTimeframe or "hour"
    local deep = PT.graphDeepDive and true or false

    -- Toggle compact vs deep-dive window height
    f:SetHeight(deep and 598 or 434)
    if deep then f.ddPane:Show() else f.ddPane:Hide() end

    -- Update active tab highlights with dynamic widths (zero "..." truncation)
    for _, mDef in ipairs(METRICS) do
        local b = f.metricBtns[mDef.key]
        if b then
            if mDef.key == metric then
                FitBtnText(b, "|cff00ff00" .. mDef.label .. "|r", 12, true, 88, 134)
            else
                FitBtnText(b, mDef.label, 12, true, 88, 134)
            end
        end
    end
    for _, tfDef in ipairs(TIMEFRAMES) do
        local b = f.tfBtns[tfDef.key]
        if b then
            if tfDef.key == tf then
                FitBtnText(b, "|cfff5a623" .. tfDef.label .. "|r", 8)
            else
                FitBtnText(b, tfDef.label, 8)
            end
        end
    end

    FitBtnText(f.ddBtn, deep and "|cff00ff00Deep-Dive: ON|r" or "Deep-Dive: OFF", 12, true, 126, 152)

    local scopeLabel = "Account Rollup"
    local fullScopeDisplay = "Account Rollup (All Tracked Characters)"
    if scope ~= "account" and db.chars[scope] then
        scopeLabel = tostring(db.chars[scope].name or scope)
        fullScopeDisplay = scopeLabel .. (db.chars[scope].realm and (" - " .. tostring(db.chars[scope].realm)) or "")
    end
    f.scopeBtn.fullScopeText = fullScopeDisplay
    local scopeBtnW = (f.scopeBtn.GetWidth and tonumber(f.scopeBtn:GetWidth())) or 175
    if scopeBtnW < 80 then scopeBtnW = 175 end
    local compactScope = ShortenLabelToWidth(f.scopeBtn, "Scope: ", (scope == "account") and "Account" or scopeLabel, scopeBtnW, 10)
    FitBtnText(f.scopeBtn, compactScope, 10)

    local summary, points = PT:QueryTimeframe(scope, tf)
    local actSec = summary.activeSec or 0
    local afkSec = summary.afkSec or 0
    local totSec = actSec + afkSec
    local afkPct = (totSec > 0) and math.floor(((afkSec / totSec) * 100) + 0.5) or 0

    local tfName = tf
    for _, d in ipairs(TIMEFRAMES) do if d.key == tf then tfName = d.label break end end
    f.subtitle:SetText(string.format("%s  •  Timeframe: |cfff5a623%s|r  •  Active: %s | AFK/Idle: %s (%d%%)",
        scopeLabel, tfName, FormatDuration(actSec), FormatDuration(afkSec), afkPct))

    -- KPI Summary Strip
    if metric == "xp" then
        local xpHr = CalcRatePerHour(summary.xp, actSec, totSec)
        f.kpiTxt:SetText(string.format("|cff9b59ffXP:|r %s   |cfff5a623XP/hr (Active):|r %s   |cff2ecc71Level-Ups:|r %d   |cffaaaaaaActive:|r %s",
            FormatCompactNumber(summary.xp), FormatCompactNumber(xpHr), summary.levelUps or 0, FormatDuration(actSec)))
    elseif metric == "gold" then
        local gHr = CalcRatePerHour(summary.gTotal, actSec, totSec)
        f.kpiTxt:SetText(string.format("|cfff5a623Earned:|r %s  (|cfff5a623%s/hr|r)  |cffaaaaaaNet:|r %s  •  AH %s | Loot %s | Qst %s | Trade %s",
            FormatCompactGold(summary.gTotal, false), FormatCompactGold(gHr, false), FormatCompactGold(summary.gNet, true),
            FormatCompactGold(summary.gAuc, false), FormatCompactGold(summary.gLoot, false),
            FormatCompactGold(summary.gQuest, false), FormatCompactGold(summary.gTrade, false)))
    elseif metric == "quests" then
        local qHr = CalcRatePerHour(summary.quests, actSec, totSec)
        local avgG = (summary.quests and summary.quests > 0) and (summary.gQuest / summary.quests) or 0
        f.kpiTxt:SetText(string.format("|cff38aef5Quests:|r %d   |cfff5a623Quests/hr:|r %.1f   |cff2ecc71Quest Gold:|r %s (Avg %s/qst)",
            summary.quests or 0, qHr, FormatCompactGold(summary.gQuest, false), FormatCompactGold(avgG, false)))
    else
        local actPct = (totSec > 0) and (100 - afkPct) or 0
        f.kpiTxt:SetText(string.format("|cff2ecc71Active Time:|r %s (%d%%)   |cffff6655AFK / Idle:|r %s (%d%%)   |cffaaaaaaTotal Logged:|r %s",
            FormatDuration(actSec), actPct, FormatDuration(afkSec), afkPct, FormatDuration(totSec)))
    end

    -- Compute plot geometry & max Y scale
    local plotW = (f.plot.GetWidth and f.plot:GetWidth()) or 638
    local plotH = (f.plot.GetHeight and f.plot:GetHeight()) or 192
    if plotW < 100 then plotW = 638 end
    if plotH < 80 then plotH = 192 end

    local function GetPointValue(b)
        if metric == "xp" then return tonumber(b.xp) or 0
        elseif metric == "gold" then return tonumber(b.gTotal) or 0
        elseif metric == "quests" then return tonumber(b.quests) or 0
        else return (tonumber(b.activeSec) or 0) + (tonumber(b.afkSec) or 0) end
    end

    local maxVal = 0
    for _, pt in ipairs(points) do
        local v = GetPointValue(pt.bucket)
        if v > maxVal then maxVal = v end
    end
    if maxVal <= 0 then maxVal = 1 end

    -- Update Y-Axis labels
    for g = 0, 4 do
        local yv = maxVal * (g / 4)
        local lbl
        if metric == "xp" then lbl = FormatCompactNumber(yv)
        elseif metric == "gold" then lbl = FormatCompactGold(yv, false)
        elseif metric == "quests" then lbl = string.format("%.0f", yv)
        else lbl = FormatDuration(yv) end
        if f.yLabels[g] then f.yLabels[g]:SetText(lbl) end
    end

    -- Hide previous bars/lines/labels
    for _, c in ipairs(f.barCols) do c:Hide() end
    for _, ln in ipairs(f.trendLines) do ln:Hide() end
    for _, xl in ipairs(f.xLabels) do xl:Hide() end

    local nPts = #points
    if nPts > 0 then
        local colW = plotW / nPts
        local barW = math.max(4, math.min(28, math.floor(colW * 0.62)))
        local mColor = { 0.961, 0.651, 0.137, 0.95 }
        for _, md in ipairs(METRICS) do
            if md.key == metric then mColor = md.color break end
        end

        local prevX, prevY = nil, nil
        for i, pt in ipairs(points) do
            local col = f.barCols[i]
            if not col then
                col = CreateFrame("Button", nil, f.plot)
                col.segs = {}
                for s = 1, 5 do
                    local tex = col:CreateTexture(nil, "ARTWORK")
                    col.segs[s] = tex
                end
                local hl = col:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints(col)
                if hl.SetColorTexture then hl:SetColorTexture(1, 1, 1, 0.10) end
                f.barCols[i] = col
            end

            local xLeft = math.floor((i - 1) * colW)
            col:ClearAllPoints()
            col:SetPoint("BOTTOMLEFT", f.plot, "BOTTOMLEFT", xLeft, 0)
            col:SetSize(math.max(4, math.floor(colW)), plotH)

            for s = 1, 5 do col.segs[s]:Hide() end

            local b = pt.bucket
            local totalV = GetPointValue(b)
            local totalH = math.max(0, math.floor((totalV / maxVal) * (plotH - 6)))
            local barOffsetX = math.floor((math.max(4, math.floor(colW)) - barW) / 2)

            if totalV > 0 then
                if metric == "gold" and deep then
                    -- Stacked 4-source + other gold bar in Deep-Dive mode
                    local otherG = math.max(0, (b.gTotal or 0) - ((b.gAuc or 0) + (b.gLoot or 0) + (b.gQuest or 0) + (b.gTrade or 0)))
                    local stackData = {
                        { v = b.gAuc or 0,   c = GOLD_SOURCE_COLORS.auc },
                        { v = b.gLoot or 0,  c = GOLD_SOURCE_COLORS.loot },
                        { v = b.gQuest or 0, c = GOLD_SOURCE_COLORS.quest },
                        { v = b.gTrade or 0, c = GOLD_SOURCE_COLORS.trade },
                        { v = otherG,        c = GOLD_SOURCE_COLORS.other },
                    }
                    local curH = 0
                    for sIdx, sd in ipairs(stackData) do
                        if sd.v > 0 then
                            local sh = math.max(2, math.floor((sd.v / maxVal) * (plotH - 6)))
                            local seg = col.segs[sIdx]
                            seg:ClearAllPoints()
                            seg:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", barOffsetX, curH)
                            seg:SetSize(barW, sh)
                            if seg.SetColorTexture then seg:SetColorTexture(sd.c.r, sd.c.g, sd.c.b, 0.92) end
                            seg:Show()
                            curH = curH + sh
                        end
                    end
                elseif metric == "time" then
                    -- Dual-color Active (green) + AFK/Idle (red) stacked bar
                    local aH = ((b.activeSec or 0) > 0) and math.max(2, math.floor(((b.activeSec or 0) / maxVal) * (plotH - 6))) or 0
                    local iH = ((b.afkSec or 0) > 0) and math.max(2, math.floor(((b.afkSec or 0) / maxVal) * (plotH - 6))) or 0
                    if aH > 0 then
                        local seg = col.segs[1]
                        seg:ClearAllPoints()
                        seg:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", barOffsetX, 0)
                        seg:SetSize(barW, aH)
                        if seg.SetColorTexture then seg:SetColorTexture(0.18, 0.80, 0.44, 0.90) end
                        seg:Show()
                    end
                    if iH > 0 then
                        local seg = col.segs[2]
                        seg:ClearAllPoints()
                        seg:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", barOffsetX, aH)
                        seg:SetSize(barW, iH)
                        if seg.SetColorTexture then seg:SetColorTexture(0.90, 0.30, 0.24, 0.90) end
                        seg:Show()
                    end
                else
                    local seg = col.segs[1]
                    seg:ClearAllPoints()
                    seg:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", barOffsetX, 0)
                    seg:SetSize(barW, math.max(2, totalH))
                    if seg.SetColorTexture then seg:SetColorTexture(mColor[1], mColor[2], mColor[3], 0.72) end
                    seg:Show()
                end
            end

            -- Draw running trend line connecting point tops
            local cx = xLeft + (colW / 2)
            local cy = math.max(2, totalH)
            if prevX ~= nil then
                DrawChartSegment(f.plot, f.trendLines, i - 1, prevX, prevY, cx, cy, 0.98, 0.85, 0.35, 0.95)
            end
            prevX, prevY = cx, cy

            -- Tooltip per bucket
            col:SetScript("OnEnter", function(self)
                AnchorTooltipOutside(self, f)
                GameTooltip:ClearLines()
                GameTooltip:AddLine("|cfff5a623" .. tostring(pt.fullLabel or pt.label) .. "|r (" .. scopeLabel .. ")")
                GameTooltip:AddLine(string.format("XP: |cff9b59ff%s|r  •  Quests: |cff38aef5%d|r", FormatCompactNumber(b.xp), b.quests or 0), 1, 1, 1)
                GameTooltip:AddLine(string.format("Gold Earned: |cfff5a623%s|r  |  Net: %s", FormatCompactGold(b.gTotal, false), FormatCompactGold(b.gNet, true)), 1, 1, 1)
                GameTooltip:AddLine(string.format("  AH: %s  |  Loot: %s", FormatCompactGold(b.gAuc, false), FormatCompactGold(b.gLoot, false)), 0.85, 0.92, 1.0)
                GameTooltip:AddLine(string.format("  Quest: %s  |  Trade: %s", FormatCompactGold(b.gQuest, false), FormatCompactGold(b.gTrade, false)), 0.85, 0.92, 1.0)
                GameTooltip:AddLine(string.format("Active: |cff2ecc71%s|r  |  AFK/Idle: |cffff6655%s|r", FormatDuration(b.activeSec), FormatDuration(b.afkSec)), 0.9, 0.95, 1.0)
                GameTooltip:Show()
            end)
            col:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            col:Show()

            -- X-Axis tick label (stored for pixel-accurate collision avoidance pass below)
            col._xCenter = cx
            col._xLabelText = pt.label
        end

        -- Pixel-accurate X-Axis Label Collision Avoidance Pass:
        -- Never allows adjacent timestamps/dates ("16:25", "16:40", "11/29", "11/26") to overlap!
        local minGapPx = 12
        local lastShownIdx = nil
        local lastShownRight = -9999
        for i = 1, nPts do
            local col = f.barCols[i]
            local lblText = col and col._xLabelText or nil
            if lblText and lblText ~= "" then
                local xl = f.xLabels[i]
                if not xl then
                    xl = f.plot:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                    if xl.SetWordWrap then xl:SetWordWrap(false) end
                    f.xLabels[i] = xl
                end
                xl:SetText(lblText)
                local lw = (xl.GetUnboundedStringWidth and tonumber(xl:GetUnboundedStringWidth()))
                    or (xl.GetStringWidth and tonumber(xl:GetStringWidth())) or 36
                if lw < 18 then lw = 36 end

                local cx = col._xCenter or ((i - 0.5) * colW)
                local halfW = lw / 2
                local clampedCenter = math.max(halfW, math.min(plotW - halfW, cx))
                local leftEdge = clampedCenter - halfW
                local rightEdge = clampedCenter + halfW

                local isLast = (i == nPts)
                if leftEdge >= (lastShownRight + minGapPx) then
                    xl:ClearAllPoints()
                    xl:SetPoint("TOP", f.plot, "BOTTOMLEFT", math.floor(clampedCenter), -5)
                    xl:Show()
                    lastShownIdx = i
                    lastShownRight = rightEdge
                elseif isLast then
                    -- Always keep the newest rightmost timestamp visible cleanly without colliding with the prior tick
                    if lastShownIdx and f.xLabels[lastShownIdx] then
                        f.xLabels[lastShownIdx]:Hide()
                    end
                    xl:ClearAllPoints()
                    xl:SetPoint("TOP", f.plot, "BOTTOMLEFT", math.floor(clampedCenter), -5)
                    xl:Show()
                end
            end
        end
    end

    -- Deep-Dive Expanded Breakdown Pane
    if deep then
        local function SetDDRow(idx, labelText, frac, r, g, b, valText)
            local row = f.ddPane.rows[idx]
            if not row then return end
            row.lbl:SetText(labelText)
            local clamped = math.max(0, math.min(1, tonumber(frac) or 0))
            row.barFill:SetWidth(math.max(2, math.floor(340 * clamped)))
            if row.barFill.SetColorTexture then row.barFill:SetColorTexture(r, g, b, 0.90) end
            row.valTxt:SetText(valText)
            row:Show()
        end
        for i = 1, 5 do f.ddPane.rows[i]:Hide() end

        if metric == "gold" then
            f.ddPane.title:SetText("|cfff5a623Deep-Dive Gold Breakdown|r — 4-Source Comparative Share & Hourly Rates")
            local totG = math.max(1, summary.gTotal or 0)
            local otherG = math.max(0, (summary.gTotal or 0) - ((summary.gAuc or 0) + (summary.gLoot or 0) + (summary.gQuest or 0) + (summary.gTrade or 0)))
            local entries = {
                { k = "auc",   v = summary.gAuc or 0,   c = GOLD_SOURCE_COLORS.auc },
                { k = "loot",  v = summary.gLoot or 0,  c = GOLD_SOURCE_COLORS.loot },
                { k = "quest", v = summary.gQuest or 0, c = GOLD_SOURCE_COLORS.quest },
                { k = "trade", v = summary.gTrade or 0, c = GOLD_SOURCE_COLORS.trade },
                { k = "other", v = otherG,              c = GOLD_SOURCE_COLORS.other },
            }
            for i, e in ipairs(entries) do
                local pct = ((summary.gTotal or 0) > 0) and math.floor(((e.v / totG) * 100) + 0.5) or 0
                local rate = CalcRatePerHour(e.v, actSec, totSec)
                SetDDRow(i, e.c.hex .. e.c.label .. " Gold|r", e.v / totG, e.c.r, e.c.g, e.c.b,
                    string.format("%s  (%d%% • %s/hr)", FormatCompactGold(e.v, false), pct, FormatCompactGold(rate, false)))
            end

        elseif metric == "time" then
            f.ddPane.title:SetText("|cff2ecc71Deep-Dive Time & Efficiency Split|r — Active Play vs. AFK / Idle")
            local denom = math.max(1, totSec)
            local actFrac = actSec / denom
            local afkFrac = afkSec / denom
            local effXP = CalcRatePerHour(summary.xp, actSec, totSec)
            local grossXP = (totSec > 0) and ((summary.xp or 0) * (3600 / totSec)) or 0
            local effGold = CalcRatePerHour(summary.gTotal, actSec, totSec)
            SetDDRow(1, "|cff2ecc71Active Play Time|r", actFrac, 0.18, 0.80, 0.44, string.format("%s  (%d%%)", FormatDuration(actSec), math.floor(actFrac * 100 + 0.5)))
            SetDDRow(2, "|cffff6655AFK / Idle Time|r",  afkFrac, 0.90, 0.30, 0.24, string.format("%s  (%d%%)", FormatDuration(afkSec), math.floor(afkFrac * 100 + 0.5)))
            SetDDRow(3, "|cff9b59ffActive vs Gross XP/hr|r", (effXP > 0) and (grossXP / effXP) or 0, 0.58, 0.36, 0.96,
                string.format("Active %s/h  •  Gross %s/h", FormatCompactNumber(effXP), FormatCompactNumber(grossXP)))
            SetDDRow(4, "|cfff5a623Active Gold/hr|r", (effGold > 0) and 1 or 0, 0.961, 0.651, 0.137, FormatCompactGold(effGold, true) .. "/hr")

        elseif metric == "xp" then
            f.ddPane.title:SetText("|cff9b59ffDeep-Dive XP & Leveling Milestones|r")
            local curXP, curMax, curLvl = SafePlayerXP()
            local lvlFrac = (curXP and curMax and curMax > 0) and (curXP / curMax) or 0
            local xpHr = CalcRatePerHour(summary.xp, actSec, totSec)
            local ttlStr = "--"
            if curXP and curMax and xpHr > 0 and curMax > curXP then
                ttlStr = FormatDuration(((curMax - curXP) / xpHr) * 3600)
            end
            local peakXP = 0
            for _, pt in ipairs(points) do if (pt.bucket.xp or 0) > peakXP then peakXP = pt.bucket.xp end end
            SetDDRow(1, "|cff9b59ffCurrent Level Progress|r", lvlFrac, 0.58, 0.36, 0.96,
                string.format("Lv %d: %s / %s (%d%%)", curLvl or 1, FormatCompactNumber(curXP or 0), FormatCompactNumber(curMax or 0), math.floor(lvlFrac * 100 + 0.5)))
            SetDDRow(2, "|cfff5a623Active XP/hr & TTL|r", (xpHr > 0) and 1 or 0, 0.961, 0.651, 0.137,
                string.format("%s/hr  •  Est. TTL: %s", FormatCompactNumber(xpHr), ttlStr))
            SetDDRow(3, "|cff2ecc71Level-Ups in Window|r", math.min(1, (summary.levelUps or 0) / 5), 0.18, 0.80, 0.44,
                string.format("%d level(s) gained", summary.levelUps or 0))
            SetDDRow(4, "|cff38aef5Peak Bucket XP|r", (maxVal > 0) and (peakXP / maxVal) or 0, 0.22, 0.68, 0.96,
                FormatCompactNumber(peakXP) .. " XP")

        else
            f.ddPane.title:SetText("|cff38aef5Deep-Dive Quests & Pace Milestones|r")
            local qCnt = summary.quests or 0
            local qHr = CalcRatePerHour(qCnt, actSec, totSec)
            local avgXP = (qCnt > 0) and ((summary.xp or 0) / qCnt) or 0
            local avgG = (qCnt > 0) and ((summary.gQuest or 0) / qCnt) or 0
            local peakQ = 0
            for _, pt in ipairs(points) do if (pt.bucket.quests or 0) > peakQ then peakQ = pt.bucket.quests end end
            SetDDRow(1, "|cff38aef5Total Quests Completed|r", math.min(1, qCnt / 25), 0.22, 0.68, 0.96, string.format("%d quests  (%.1f/hr)", qCnt, qHr))
            SetDDRow(2, "|cfff5a623Quest Gold & Avg/Quest|r", (summary.gTotal and summary.gTotal > 0) and ((summary.gQuest or 0) / summary.gTotal) or 0, 0.961, 0.651, 0.137,
                string.format("%s total  •  %s/qst", FormatCompactGold(summary.gQuest, false), FormatCompactGold(avgG, false)))
            SetDDRow(3, "|cff9b59ffAvg Total XP / Quest|r", (avgXP > 0) and 0.75 or 0, 0.58, 0.36, 0.96, FormatCompactNumber(avgXP) .. " XP")
            SetDDRow(4, "|cff2ecc71Peak Bucket Turn-Ins|r", (maxVal > 0) and (peakQ / maxVal) or 0, 0.18, 0.80, 0.44, string.format("%d quests", peakQ))
        end
    end
end

-- ============================================================
-- 6. PERFORMANCE MATRIX (STRICT MUTUAL EXCLUSION)
-- ============================================================

function PT:OpenPerformanceMatrix(timeframeOpt)
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("perf")
    end
    if timeframeOpt then PT.matrixTimeframe = timeframeOpt end

    if not PT.matrixFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEnginePerfMatrixFrame", UIParent, template)
        f:SetSize(792, 554)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f, 0.97)
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEnginePerfMatrixFrame") end

        local hdr = f:CreateTexture(nil, "ARTWORK")
        hdr:SetPoint("TOPLEFT", 4, -4)
        hdr:SetPoint("TOPRIGHT", -4, -4)
        hdr:SetHeight(46)
        if hdr.SetColorTexture then hdr:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local matThemeBtn = nil
        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            matThemeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 22, minWidth = 132 })
            if matThemeBtn then
                matThemeBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
            end
        end

        local titleRightAnchor = matThemeBtn or closeBtn
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 18, -10)
        title:SetPoint("RIGHT", titleRightAnchor, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        StyleThickOutline(title, 15, "|cff00aeffWOWEngine|r |cfff5a623Performance Matrix|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", titleRightAnchor, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        f.subtitle = sub

        -- Row 1 (y = -58): 8 Timeframe Tabs
        f.tfBtns = {}
        local tfW = 90
        for idx, tfDef in ipairs(TIMEFRAMES) do
            local tb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            tb:SetSize(tfW, 21)
            tb:SetPoint("TOPLEFT", 18 + (idx - 1) * (tfW + 5), -58)
            FitBtnText(tb, tfDef.label, 8)
            tb:SetScript("OnClick", function()
                PT.matrixTimeframe = tfDef.key
                PT:RefreshPerformanceMatrix()
            end)
            f.tfBtns[tfDef.key] = tb
        end

        -- Row 2 (y = -85): Dynamically-sized Sort Selector + Graph Buttons + HUD Counters
        local sortBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        sortBtn:SetHeight(22)
        sortBtn:SetPoint("TOPLEFT", 18, -85)
        FitBtnText(sortBtn, "Sort: Gold/hr", 12, true, 148, 194)
        sortBtn:SetScript("OnClick", function()
            local cycle = { "gold_hr", "xp_hr", "gold_total", "quests_hr", "active", "name" }
            local nextIdx = 1
            for i, v in ipairs(cycle) do
                if v == PT.matrixSortKey then nextIdx = (i % #cycle) + 1 break end
            end
            PT.matrixSortKey = cycle[nextIdx]
            PT:RefreshPerformanceMatrix()
        end)
        f.sortBtn = sortBtn

        local openGraphBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        openGraphBtn:SetHeight(22)
        openGraphBtn:SetPoint("LEFT", sortBtn, "RIGHT", 6, 0)
        FitBtnText(openGraphBtn, "Running Graph", 12, true, 126, 152)
        openGraphBtn:SetScript("OnClick", function()
            PT:OpenGraphPopup("gold", "account", PT.matrixTimeframe, false)
        end)

        local deepGraphBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        deepGraphBtn:SetHeight(22)
        deepGraphBtn:SetPoint("LEFT", openGraphBtn, "RIGHT", 6, 0)
        FitBtnText(deepGraphBtn, "Deep-Dive Graph", 12, true, 134, 162)
        deepGraphBtn:SetScript("OnClick", function()
            PT:OpenGraphPopup("gold", "account", PT.matrixTimeframe, true)
        end)

        local hudMgrBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hudMgrBtn:SetHeight(22)
        hudMgrBtn:SetPoint("TOPRIGHT", -18, -85)
        FitBtnText(hudMgrBtn, "HUD Counters", 12, true, 118, 148)
        hudMgrBtn:SetScript("OnClick", function()
            PT:OpenHUDManager()
        end)
        f.hudMgrBtn = hudMgrBtn

        -- Column Headers (y = -113)
        local colHdr = CreateFrame("Frame", nil, f)
        colHdr:SetPoint("TOPLEFT", 18, -113)
        colHdr:SetPoint("TOPRIGHT", -38, -113)
        colHdr:SetHeight(24)
        local chBg = colHdr:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHdr)
        f.chBg = chBg

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = hdr,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                onThemeChanged = function(_, _, spec)
                    local st = spec or GetActiveThemeSpec()
                    if f.chBg and f.chBg.SetColorTexture and type(st.stripBgColor) == "table" then
                        local c = st.stripBgColor
                        f.chBg:SetColorTexture(c[1], c[2], c[3], c[4])
                    end
                    if f.IsShown and f:IsShown() then
                        pcall(PT.RefreshPerformanceMatrix, PT)
                    end
                end,
            })
        elseif chBg.SetColorTexture then
            chBg:SetColorTexture(0.05, 0.14, 0.30, 0.98)
        end

        local cols = {
            { lbl = "Character (Lv)", x = 6,   w = 152, align = "LEFT" },
            { lbl = "XP/hr",          x = 160, w = 68,  align = "CENTER" },
            { lbl = "Gold/hr",        x = 230, w = 72,  align = "CENTER" },
            { lbl = "Auction",        x = 304, w = 68,  align = "CENTER" },
            { lbl = "Loot",           x = 374, w = 62,  align = "CENTER" },
            { lbl = "Quest",          x = 438, w = 62,  align = "CENTER" },
            { lbl = "Trade",          x = 502, w = 62,  align = "CENTER" },
            { lbl = "Qst/hr",         x = 566, w = 54,  align = "CENTER" },
            { lbl = "Active / AFK",   x = 622, w = 114, align = "CENTER" },
        }
        f.colDefs = cols
        for _, cd in ipairs(cols) do
            local fs = colHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            fs:SetPoint("LEFT", colHdr, "LEFT", cd.x, 0)
            fs:SetWidth(cd.w)
            fs:SetJustifyH(cd.align)
            fs:SetText("|cfff5a623" .. cd.lbl .. "|r")
        end

        -- Scrollable Matrix Body
        local scroll = CreateFrame("ScrollFrame", "WOWEnginePerfMatrixScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", colHdr, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 46)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(740, 360)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Footer Navigation
        local hudToggleBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hudToggleBtn:SetSize(124, 24)
        hudToggleBtn:SetPoint("BOTTOMLEFT", 14, 12)
        hudToggleBtn:SetScript("OnClick", function()
            PT:ToggleHUDMaster()
            PT:RefreshPerformanceMatrix()
        end)
        f.hudToggleBtn = hudToggleBtn

        local hubBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubBtn:SetSize(112, 24)
        hubBtn:SetPoint("LEFT", hudToggleBtn, "RIGHT", 6, 0)
        FitBtnText(hubBtn, "Spreadsheets v")
        hubBtn:SetScript("OnClick", function(self)
            if NS and type(NS.ToggleMatrixSwitcherMenu) == "function" then
                NS:ToggleMatrixSwitcherMenu(self, "perf_matrix")
            elseif NS and type(NS.OpenMatricesHub) == "function" then
                NS:OpenMatricesHub()
            end
        end)

        local footTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footTxt:SetPoint("LEFT", hubBtn, "RIGHT", 10, 0)
        footTxt:SetPoint("RIGHT", f, "BOTTOMRIGHT", -104, 24)
        footTxt:SetJustifyH("CENTER")
        if footTxt.SetWordWrap then footTxt:SetWordWrap(false) end
        f.footTxt = footTxt

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "perf_matrix", {
                closeBtn = closeBtn, rightAnchor = matThemeBtn or closeBtn, titleFS = title, subFS = sub, existingHubBtns = { hubBtn },
            })
        end

        PT.matrixFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(PT.matrixFrame)
    end
    PT:RefreshPerformanceMatrix()
    PT.matrixFrame:Show()
    PT.matrixFrame:Raise()
end

function PT:TogglePerformanceMatrix(timeframeOpt)
    if PT.matrixFrame and PT.matrixFrame.IsShown and PT.matrixFrame:IsShown() then
        PT.matrixFrame:Hide()
    else
        PT:OpenPerformanceMatrix(timeframeOpt)
    end
end

local function CreateMatrixCellButton(parent, x, w, align)
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("LEFT", parent, "LEFT", x, 0)
    b:SetSize(w, 28)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetAllPoints(b)
    fs:SetJustifyH(align or "CENTER")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    b.fs = fs
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    if hl.SetColorTexture then hl:SetColorTexture(0.961, 0.651, 0.137, 0.16) end
    return b
end

function PT:RefreshPerformanceMatrix()
    local f = PT.matrixFrame
    if not f then return end
    local db = PT:EnsureDB()
    local tf = PT.matrixTimeframe or "day"

    for _, tfDef in ipairs(TIMEFRAMES) do
        local b = f.tfBtns[tfDef.key]
        if b then
            FitBtnText(b, (tfDef.key == tf) and ("|cfff5a623" .. tfDef.label .. "|r") or tfDef.label, 8)
        end
    end

    local sortLabels = {
        gold_hr    = "Sort: Gold/hr",
        xp_hr      = "Sort: XP/hr",
        gold_total = "Sort: Total Gold",
        quests_hr  = "Sort: Quests/hr",
        active     = "Sort: Active Time",
        name       = "Sort: Character Name",
    }
    FitBtnText(f.sortBtn, sortLabels[PT.matrixSortKey] or "Sort: Gold/hr", 12, true, 148, 194)
    FitBtnText(f.hudToggleBtn, db.hud.enabled and "HUD Overlay: ON" or "HUD Overlay: OFF", 12, true, 134, 162)

    -- Build Account Rollup + Per-Character Rows
    local acctSum = PT:QueryTimeframe("account", tf)
    local chars = GetSortedCharList()
    local entries = {}
    for _, rec in ipairs(chars) do
        local s = PT:QueryTimeframe(rec.key, tf)
        local totSec = (s.activeSec or 0) + (s.afkSec or 0)
        table.insert(entries, {
            isAccount = false,
            scope = rec.key,
            name = rec.name or rec.key,
            level = rec.level or 1,
            class = rec.class or "UNKNOWN",
            sum = s,
            xpHr = CalcRatePerHour(s.xp, s.activeSec, totSec),
            goldHr = CalcRatePerHour(s.gTotal, s.activeSec, totSec),
            questsHr = CalcRatePerHour(s.quests, s.activeSec, totSec),
        })
    end

    local sk = PT.matrixSortKey or "gold_hr"
    table.sort(entries, function(a, b)
        if sk == "gold_hr" and a.goldHr ~= b.goldHr then return a.goldHr > b.goldHr end
        if sk == "xp_hr" and a.xpHr ~= b.xpHr then return a.xpHr > b.xpHr end
        if sk == "gold_total" and (a.sum.gTotal or 0) ~= (b.sum.gTotal or 0) then return (a.sum.gTotal or 0) > (b.sum.gTotal or 0) end
        if sk == "quests_hr" and a.questsHr ~= b.questsHr then return a.questsHr > b.questsHr end
        if sk == "active" and (a.sum.activeSec or 0) ~= (b.sum.activeSec or 0) then return (a.sum.activeSec or 0) > (b.sum.activeSec or 0) end
        return string.lower(a.name) < string.lower(b.name)
    end)

    -- Insert Account Rollup at index 1
    local acctTotSec = (acctSum.activeSec or 0) + (acctSum.afkSec or 0)
    table.insert(entries, 1, {
        isAccount = true,
        scope = "account",
        name = string.format("ACCOUNT ROLLUP (%d)", #chars),
        level = 0,
        class = nil,
        sum = acctSum,
        xpHr = CalcRatePerHour(acctSum.xp, acctSum.activeSec, acctTotSec),
        goldHr = CalcRatePerHour(acctSum.gTotal, acctSum.activeSec, acctTotSec),
        questsHr = CalcRatePerHour(acctSum.quests, acctSum.activeSec, acctTotSec),
    })

    for _, r in ipairs(f.rows) do r:Hide() end

    local child = f.scrollChild
    local curY = 2
    local cols = f.colDefs
    for idx, item in ipairs(entries) do
        local row = f.rows[idx]
        if not row then
            row = CreateFrame("Frame", nil, child)
            row:SetHeight(30)
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg
            row.cells = {}
            for cIdx, cd in ipairs(cols) do
                row.cells[cIdx] = CreateMatrixCellButton(row, cd.x, cd.w, cd.align)
            end
            f.rows[idx] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)

        local thSpec = GetActiveThemeSpec()
        if item.isAccount then
            local c = thSpec.rowHighlightBg or { 0.08, 0.21, 0.42, 0.98 }
            if row.bg.SetColorTexture then row.bg:SetColorTexture(c[1], c[2], c[3], c[4]) end
        else
            local c = (idx % 2 == 0) and (thSpec.rowEvenColor or { 0.04, 0.09, 0.19, 0.92 }) or (thSpec.rowOddColor or { 0.05, 0.12, 0.23, 0.92 })
            if row.bg.SetColorTexture then row.bg:SetColorTexture(c[1], c[2], c[3], c[4]) end
        end

        local s = item.sum
        local totSec = (s.activeSec or 0) + (s.afkSec or 0)
        local afkPct = (totSec > 0) and math.floor((((s.afkSec or 0) / totSec) * 100) + 0.5) or 0

        local nameDisplay
        if item.isAccount then
            nameDisplay = "|cfff5a623" .. item.name .. "|r"
        else
            local cHex = GetClassHex(item.class)
            nameDisplay = string.format("|c%s%s|r |cffaaaaaa(%d)|r", cHex, tostring(item.name), tonumber(item.level) or 1)
        end

        local vals = {
            nameDisplay,
            "|cff9b59ff" .. FormatCompactNumber(item.xpHr) .. "|r",
            FormatCompactGold(item.goldHr, true),
            FormatCompactGold(s.gAuc, false),
            "|cff2ecc71" .. FormatCompactGold(s.gLoot, false) .. "|r",
            "|cff3498db" .. FormatCompactGold(s.gQuest, false) .. "|r",
            "|cffb266ff" .. FormatCompactGold(s.gTrade, false) .. "|r",
            string.format("|cff38aef5%.1f|r", item.questsHr),
            string.format("|cff2ecc71%s|r / |cffff6655%d%%|r", FormatDuration(s.activeSec), afkPct),
        }

        local cellMetrics = { "gold", "xp", "gold", "gold", "gold", "gold", "gold", "quests", "time" }
        local cellDeep    = { false,  true, false,  true,   true,   true,   true,   true,     true }

        for cIdx = 1, #cols do
            local cell = row.cells[cIdx]
            cell.fs:SetText(vals[cIdx] or "--")
            cell:SetScript("OnClick", function()
                PT:OpenGraphPopup(cellMetrics[cIdx], item.scope, tf, cellDeep[cIdx])
            end)
            cell:SetScript("OnEnter", function(self)
                AnchorTooltipOutside(self, f)
                GameTooltip:ClearLines()
                GameTooltip:AddLine(item.isAccount and ("|cfff5a623" .. item.name .. "|r") or nameDisplay)
                GameTooltip:AddLine(string.format("XP: |cff9b59ff%s|r (%s/hr)  •  Quests: |cff38aef5%d|r (%.1f/hr)",
                    FormatCompactNumber(s.xp), FormatCompactNumber(item.xpHr), s.quests or 0, item.questsHr), 1, 1, 1)
                GameTooltip:AddLine(string.format("Gold Earned: |cfff5a623%s|r (%s/hr)  •  Net: %s",
                    FormatCompactGold(s.gTotal, false), FormatCompactGold(item.goldHr, false), FormatCompactGold(s.gNet, true)), 1, 1, 1)
                GameTooltip:AddLine(string.format("  AH: %s  |  Loot: %s  |  Quest: %s  |  Trade: %s",
                    FormatCompactGold(s.gAuc, false), FormatCompactGold(s.gLoot, false),
                    FormatCompactGold(s.gQuest, false), FormatCompactGold(s.gTrade, false)), 0.85, 0.92, 1.0)
                GameTooltip:AddLine(string.format("Active: |cff2ecc71%s|r  |  AFK/Idle: |cffff6655%s|r (%d%%)",
                    FormatDuration(s.activeSec), FormatDuration(s.afkSec), afkPct), 0.9, 0.96, 1.0)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("|cff2ecc71Click cell to open Running Graph drill-down.|r", 0.25, 0.95, 0.45)
                GameTooltip:Show()
            end)
            cell:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end

        row:Show()
        curY = curY + 32
    end

    child:SetHeight(math.max(340, curY + 8))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    local tfName = tf
    for _, d in ipairs(TIMEFRAMES) do if d.key == tf then tfName = d.label break end end
    local matTotalC = tonumber(db.gathered and db.gathered.totalCopper) or 0
    local matTotalN = tonumber(db.gathered and db.gathered.totalItems) or 0
    f.subtitle:SetText(string.format("Timeframe: |cfff5a623%s|r  •  %d Tracked Character(s)  •  Click any row/cell for Graph Popup drill-down.", tfName, #chars))
    f.footTxt:SetText(string.format("Account Earned: %s  •  Gathered Mats: |cff44f08e%s|r (%d)  •  Active: %s",
        FormatCompactGold(acctSum.gTotal, true), FormatCompactGold(matTotalC, false), matTotalN, FormatDuration(acctSum.activeSec)))
end

-- ============================================================
-- FU-019: GATHERED REAGENT / MATERIAL VALUE TRACKER (Persisted across /reload)
-- P0 loot-perf: session metadata + 60s AH price cache & 0.50s coalesced HUD/Matrix refresh
-- ============================================================
local gatheredItemMetaCache = {}
local gatheredAucPriceCache = {}
local perfLootUIRefreshPending = false

local function SchedulePerfLootUIRefresh()
    if perfLootUIRefreshPending then return end
    perfLootUIRefreshPending = true
    local function doRefresh()
        perfLootUIRefreshPending = false
        pcall(PT.RefreshAllHUDCounters, PT, false)
        if PT.matrixFrame and PT.matrixFrame.IsShown and PT.matrixFrame:IsShown() then
            pcall(PT.RefreshPerformanceMatrix, PT)
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.50, doRefresh)
    else
        doRefresh()
    end
end

local function IsGatheredMaterialItem(itemLink, itemID)
    if not itemLink and not itemID then return false, nil, 0 end
    local numID = tonumber(itemID)
    if numID and gatheredItemMetaCache[numID] then
        local cached = gatheredItemMetaCache[numID]
        return cached.isMat, cached.name, cached.sellPrice
    end
    local itemName, _, _, _, _, itemType, itemSubType, _, _, _, sellPrice, classID = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    if C and type(C.GetItemInfo) == "function" then
        itemName, _, _, _, _, itemType, itemSubType, _, _, _, sellPrice, classID = C.GetItemInfo(itemLink or itemID)
    end
    if classID == nil and C and type(C.GetItemInfoInstant) == "function" then
        local _, instType, instSub, _, _, instClassID = C.GetItemInfoInstant(itemLink or itemID)
        itemType = itemType or instType
        itemSubType = itemSubType or instSub
        classID = instClassID
    end
    itemName = itemName or (C and C.ExtractItemName and C.ExtractItemName(itemLink)) or ""
    local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
    local reagentClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Reagent) or 5
    local isMat = (classID == tradeGoodsClassID) or (classID == reagentClassID)
        or (itemType == "Trade Goods") or (itemType == "Reagent")
    if not isMat and itemName ~= "" then
        local low = string.lower(itemName)
        if string.find(low, " ore", 1, true) or string.find(low, " stone", 1, true)
            or string.find(low, " leather", 1, true) or string.find(low, " hide", 1, true)
            or string.find(low, " cloth", 1, true) or string.find(low, " dust", 1, true)
            or string.find(low, " essence", 1, true) or string.find(low, " shard", 1, true)
            or string.find(low, "lotus", 1, true) or string.find(low, "leaf", 1, true)
            or string.find(low, "weed", 1, true) or string.find(low, "bloom", 1, true)
            or string.find(low, "bar", 1, true) or string.find(low, "scale", 1, true) then
            isMat = true
        end
    end
    local cleanSell = tonumber(sellPrice) or 0
    if numID and classID ~= nil then
        gatheredItemMetaCache[numID] = { isMat = isMat, name = itemName, sellPrice = cleanSell }
    end
    return isMat, itemName, cleanSell
end

local function HandleGatheredLootMessage(msg)
    if type(msg) ~= "string" or msg == "" then return end
    if C and type(C.IsSecret) == "function" and C.IsSecret(msg) then return end
    -- Only count items received by the local player (ignore party/raid member loot lines)
    local isSelfLoot = (string.find(msg, "You receive loot:", 1, true) ~= nil)
        or (string.find(msg, "You receive item:", 1, true) ~= nil)
    if not isSelfLoot then return end

    local itemLink = string.match(msg, "(|c%x+|Hitem:[^|]+|h%[[^%]]+%]|h|r)")
        or string.match(msg, "(|Hitem:[^|]+|h%[[^%]]+%]|h)")
    if not itemLink then return end
    local itemID = (C and C.ExtractItemID) and C.ExtractItemID(itemLink) or tonumber(string.match(itemLink, "item:(%d+)"))
    if not itemID or itemID <= 0 then return end

    local isMat, itemName, sellPrice = IsGatheredMaterialItem(itemLink, itemID)
    if not isMat then return end

    local qty = tonumber(string.match(msg, "|h|r%s*x(%d+)")) or tonumber(string.match(msg, "|h%s*x(%d+)")) or 1
    if qty < 1 then qty = 1 end

    local unitCopper = 0
    local priceSource = "vendor"
    local nowMono = SafeGetTime()
    local cachedPrice = gatheredAucPriceCache[itemID]
    if cachedPrice and (nowMono - cachedPrice.at) < 60 then
        unitCopper = cachedPrice.copper
        priceSource = cachedPrice.source
    else
        if C and type(C.GetAuctionatorItemPrice) == "function" then
            local aucP, _, hasScan = C.GetAuctionatorItemPrice(itemID, itemLink)
            if hasScan and type(aucP) == "number" and aucP > 0 then
                unitCopper = aucP
                priceSource = "auctionator"
            end
        end
        if unitCopper <= 0 then
            unitCopper = sellPrice or 0
        end
        gatheredAucPriceCache[itemID] = { copper = unitCopper, source = priceSource, at = nowMono }
    end
    local deltaCopper = math.floor((unitCopper * qty) + 0.5)

    local db = PT:EnsureDB()
    local _, curKey = PT:GetOrCreateCurrentCharRecord()
    PT.session.matsCopper = (PT.session.matsCopper or 0) + deltaCopper
    PT.session.matsItems = (PT.session.matsItems or 0) + qty

    db.gathered.totalCopper = (tonumber(db.gathered.totalCopper) or 0) + deltaCopper
    db.gathered.totalItems = (tonumber(db.gathered.totalItems) or 0) + qty

    if curKey then
        if type(db.gathered.byChar[curKey]) ~= "table" then
            db.gathered.byChar[curKey] = { totalCopper = 0, totalItems = 0 }
        end
        db.gathered.byChar[curKey].totalCopper = (tonumber(db.gathered.byChar[curKey].totalCopper) or 0) + deltaCopper
        db.gathered.byChar[curKey].totalItems = (tonumber(db.gathered.byChar[curKey].totalItems) or 0) + qty
    end

    local idKey = tostring(itemID)
    local rec = db.gathered.byItem[idKey]
    if type(rec) ~= "table" then
        rec = { name = itemName or ("Item " .. idKey), qty = 0, copper = 0, source = priceSource }
        db.gathered.byItem[idKey] = rec
    end
    rec.name = (itemName and itemName ~= "") and itemName or rec.name
    rec.qty = (tonumber(rec.qty) or 0) + qty
    rec.copper = (tonumber(rec.copper) or 0) + deltaCopper
    rec.source = priceSource
    rec.updatedAt = SafeNow()

    SchedulePerfLootUIRefresh()
end

function PT:GetGatheredMatsSummary(scope)
    local db = PT:EnsureDB()
    local _, curKey = PT:GetOrCreateCurrentCharRecord()
    if scope == "char" and curKey and type(db.gathered.byChar[curKey]) == "table" then
        return {
            totalCopper = tonumber(db.gathered.byChar[curKey].totalCopper) or 0,
            totalItems = tonumber(db.gathered.byChar[curKey].totalItems) or 0,
            sessionCopper = PT.session.matsCopper or 0,
            sessionItems = PT.session.matsItems or 0,
        }
    end
    return {
        totalCopper = tonumber(db.gathered.totalCopper) or 0,
        totalItems = tonumber(db.gathered.totalItems) or 0,
        sessionCopper = PT.session.matsCopper or 0,
        sessionItems = PT.session.matsItems or 0,
    }
end

function PT:PrintGatheredMatsSummary()
    local acct = PT:GetGatheredMatsSummary("account")
    local ch = PT:GetGatheredMatsSummary("char")
    NS:Print(string.format("|cff00aeffGathered Reagents & Materials:|r Session: |cff44f08e%s|r (%d items) • Char Lifetime: |cfff5a623%s|r (%d) • Account Lifetime: |cfff5a623%s|r (%d)",
        FormatCompactGold(acct.sessionCopper, false), acct.sessionItems,
        FormatCompactGold(ch.totalCopper, false), ch.totalItems,
        FormatCompactGold(acct.totalCopper, false), acct.totalItems))
end

function PT:ResetGatheredMats()
    local db = PT:EnsureDB()
    db.gathered = { totalCopper = 0, totalItems = 0, byChar = {}, byItem = {} }
    PT.session.matsCopper = 0
    PT.session.matsItems = 0
    PT:RefreshAllHUDCounters(false)
    if PT.matrixFrame and PT.matrixFrame.IsShown and PT.matrixFrame:IsShown() then
        PT:RefreshPerformanceMatrix()
    end
    NS:Print("|cff00ff88Gathered reagent/material value ledger reset.|r")
end

-- ============================================================
-- 7. INITIALIZATION, SAFE HOOKS & EVENT REGISTRATION
-- ============================================================

local evFrame = CreateFrame("Frame")
local tickerHandle = nil
local fallbackAccum = 0

local function OnPerfEvent(_, event, arg1, arg2, arg3)
    if event == "PLAYER_XP_UPDATE" then
        HandleXPUpdate(false)
    elseif event == "PLAYER_LEVEL_UP" then
        HandleXPUpdate(true, arg1)
    elseif event == "PLAYER_MONEY" then
        HandleMoneyDelta()
    elseif event == "QUEST_TURNED_IN" then
        HandleQuestTurnedIn(arg1, arg2, arg3)
    elseif event == "CHAT_MSG_LOOT" then
        HandleGatheredLootMessage(arg1)
        MarkPlayerActive()
    elseif event == "CHAT_MSG_MONEY" then
        local cAmt = ParseCopperFromMoneyChat(arg1)
        if cAmt > 0 then
            pendingLootCopper = pendingLootCopper + cAmt
            pendingLootUntil = SafeGetTime() + 2.5
            MarkPlayerActive()
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        local s = C and C.SafeStr and C.SafeStr(arg1) or nil
        if type(s) == "string" and string.find(string.lower(s), "auction", 1, true) and string.find(string.lower(s), "sold", 1, true) then
            pendingAuctionUntil = SafeGetTime() + 5.0
        end
    elseif event == "AUCTION_HOUSE_SHOW" then
        isAHOpen = true
        MarkPlayerActive()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        isAHOpen = false
        pendingAuctionUntil = SafeGetTime() + 2.5
    elseif event == "MAIL_SHOW" then
        isMailOpen = true
        lastInboxAuctionCopper = SumInboxAuctionCopper()
        MarkPlayerActive()
    elseif event == "MAIL_INBOX_UPDATE" then
        if isMailOpen then
            local curAuc = SumInboxAuctionCopper()
            if lastInboxAuctionCopper > curAuc then
                pendingAuctionCopper = pendingAuctionCopper + (lastInboxAuctionCopper - curAuc)
                pendingAuctionUntil = SafeGetTime() + 3.5
            end
            lastInboxAuctionCopper = curAuc
        end
    elseif event == "MAIL_CLOSED" then
        isMailOpen = false
        lastInboxAuctionCopper = 0
    elseif event == "TRADE_SHOW" then
        isTradeOpen = true
        pendingTradeTargetCopper = 0
        MarkPlayerActive()
    elseif event == "TRADE_MONEY_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
        if type(GetTargetTradeMoney) == "function" then
            local ok, tm = pcall(GetTargetTradeMoney)
            if ok then pendingTradeTargetCopper = SafeNum(tm) or 0 end
        end
        MarkPlayerActive()
    elseif event == "TRADE_CLOSED" then
        isTradeOpen = false
        pendingTradeUntil = SafeGetTime() + 2.5
    elseif event == "LOOT_OPENED" then
        isLootOpen = true
        pendingLootUntil = SafeGetTime() + 3.0
        MarkPlayerActive()
    elseif event == "LOOT_CLOSED" then
        isLootOpen = false
        pendingLootUntil = SafeGetTime() + 2.0
    elseif event == "PLAYER_FLAGS_CHANGED" then
        isUnitAFK = SafeUnitIsAFK()
        if not isUnitAFK then
            MarkPlayerActive()
        end
    elseif event == "PLAYER_STARTED_MOVING" or event == "MERCHANT_SHOW" or event == "BAG_UPDATE_DELAYED"
        or event == "CHAT_MSG_SAY" or event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_GUILD" or event == "CHAT_MSG_WHISPER_INFORM" then
        MarkPlayerActive()
    elseif event == "UNIT_SPELLCAST_SENT" then
        if arg1 == "player" then
            MarkPlayerActive()
        end
    elseif event == "PLAYER_LOGOUT" then
        HeartbeatTick()
        PT:PruneAllCharacters()
    end
end

local function InitPerfEvents()
    local events = {
        "PLAYER_XP_UPDATE",
        "PLAYER_LEVEL_UP",
        "PLAYER_MONEY",
        "QUEST_TURNED_IN",
        "CHAT_MSG_LOOT",
        "CHAT_MSG_MONEY",
        "CHAT_MSG_SYSTEM",
        "AUCTION_HOUSE_SHOW",
        "AUCTION_HOUSE_CLOSED",
        "MAIL_SHOW",
        "MAIL_INBOX_UPDATE",
        "MAIL_CLOSED",
        "TRADE_SHOW",
        "TRADE_MONEY_CHANGED",
        "TRADE_ACCEPT_UPDATE",
        "TRADE_CLOSED",
        "LOOT_OPENED",
        "LOOT_CLOSED",
        "PLAYER_FLAGS_CHANGED",
        "PLAYER_STARTED_MOVING",
        "UNIT_SPELLCAST_SENT",
        "MERCHANT_SHOW",
        "BAG_UPDATE_DELAYED",
        "CHAT_MSG_SAY",
        "CHAT_MSG_PARTY",
        "CHAT_MSG_GUILD",
        "CHAT_MSG_WHISPER_INFORM",
        "PLAYER_LOGOUT",
    }
    for _, ev in ipairs(events) do
        pcall(evFrame.RegisterEvent, evFrame, ev)
    end
    evFrame:SetScript("OnEvent", OnPerfEvent)
end

function PT:Init()
    if PT.initialized then return end
    PT.initialized = true

    PT:EnsureDB()
    PT:GetOrCreateCurrentCharRecord()
    PT:PruneAllCharacters()

    lastXP, lastXPMax, lastLevel = SafePlayerXP()
    lastMoney = SafePlayerMoney()
    local nowMono = SafeGetTime()
    lastTickTime = nowMono
    lastActivityTime = nowMono
    PT.session.startedAt = SafeNow()
    isUnitAFK = SafeUnitIsAFK()

    InitPerfEvents()

    if C_Timer and type(C_Timer.NewTicker) == "function" then
        tickerHandle = C_Timer.NewTicker(TICK_INTERVAL, HeartbeatTick)
    else
        evFrame:SetScript("OnUpdate", function(_, elapsed)
            fallbackAccum = fallbackAccum + (tonumber(elapsed) or 0)
            if fallbackAccum >= TICK_INTERVAL then
                fallbackAccum = 0
                HeartbeatTick()
            end
        end)
    end

    PT:RefreshAllHUDCounters()
end

function PT:HandleSlashCommand(rawArgs)
    local sub = string.lower(C and C.Trim and C.Trim(rawArgs or "") or tostring(rawArgs or ""))
    if sub == "hud" or sub == "overlay" or sub == "counters" then
        PT:ToggleHUDMaster()
    elseif sub == "hudconfig" or sub == "config" or sub == "manage" then
        PT:OpenHUDManager()
    elseif sub == "side" or sub == "right" then
        PT:SetHUDLayoutMode("side")
    elseif sub == "top" then
        PT:SetHUDLayoutMode("top")
    elseif sub == "layout" then
        PT:ToggleHUDLayoutMode()
    elseif sub == "collapse" or sub == "mini" or sub == "compact" then
        PT:ToggleHUDCollapsed()
    elseif sub == "hide" then
        PT:HideHUD()
    elseif sub == "show" then
        local db = PT:EnsureDB()
        db.hud.enabled = true
        PT:RefreshAllHUDCounters(false)
        PT:RefreshHUDManager()
    elseif sub == "lock" then
        local db = PT:EnsureDB()
        db.hud.locked = not db.hud.locked
        PT:RefreshAllHUDCounters(false)
        PT:RefreshHUDManager()
        NS:Print("Performance HUD " .. (db.hud.locked and "|cfff5a623Locked|r." or "|cff2ecc71Unlocked|r."))
    elseif sub == "graph" or sub == "chart" then
        PT:ToggleGraphPopup("gold")
    elseif sub == "deep" or sub == "deepdive" then
        PT:OpenGraphPopup("gold", "account", nil, true)
    elseif sub == "xp" or sub == "gold" or sub == "quests" or sub == "time" then
        PT:OpenGraphPopup(sub, "account", nil, false)
    elseif sub == "mats" or sub == "materials" or sub == "reagents" then
        PT:PrintGatheredMatsSummary()
    elseif sub == "mats reset" or sub == "resetmats" then
        PT:ResetGatheredMats()
    else
        PT:TogglePerformanceMatrix()
    end
end
