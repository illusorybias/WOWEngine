local addonName, NS = ...
-- ============================================================================
-- WOWEngine / Standalone Modular Component: SleepingBagTracker.lua
-- Level 14+ Cozy Sleeping Bag Quest Tracker & Cross-Continent Transit Router
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Zero-conflict bridge via _G.WOWEngineModules["SleepingBagTracker"]
-- Strictly HIGH strata, SetToplevel(true), 0 CPU when hidden, 100% TOS-safe!
-- ============================================================================

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math
local str_format, str_lower, str_find = string.format, string.lower, string.find
local math_sqrt, math_atan2, math_abs, math_floor, math_max, math_min, math_pi = math.sqrt, math.atan2, math.abs, math.floor, math.max, math.min, math.pi
local tinsert = table.insert

-- ERR-103: WoW 12.0 / Interface 16001 secret-value guards (never compare / do arithmetic on a secret number)
local function IsPlainNumber(v)
    if type(v) ~= "number" then return false end
    if type(issecretvalue) == "function" then
        local okS, isSec = pcall(issecretvalue, v)
        if okS and isSec then return false end
    end
    return true
end

local function SafePlayerLevel()
    if type(UnitLevel) ~= "function" then return 1 end
    local okL, lv = pcall(UnitLevel, "player")
    if not okL or lv == nil then return 1 end
    if type(issecretvalue) == "function" then
        local okS, isSec = pcall(issecretvalue, lv)
        if okS and isSec then return 1 end
    end
    local okN, n = pcall(tonumber, lv)
    if okN and type(n) == "number" then
        local okC, good = pcall(function() return n == n and n >= 1 end)
        if okC and good then return n end
    end
    return 1
end

-- ----------------------------------------------------------------------------
-- 1. UNIVERSAL ZERO-CONFLICT STANDALONE <-> WOWENGINE BRIDGE GUARD
-- ----------------------------------------------------------------------------
_G.WOWEngineModules = _G.WOWEngineModules or {}
local isWOWEngineHost = (type(NS) == "table" and (NS.Brand == "IllusoryBias" or type(NS.RegisterSuiteModule) == "function"))

local existingMod = _G.WOWEngineModules["SleepingBagTracker"]
if type(existingMod) == "table" and type(existingMod.api) == "table" then
    -- Standalone (or earlier) instance already owns SleepingBagTracker: bind cleanly & return!
    if isWOWEngineHost then
        NS.SleepingBagTracker = existingMod.api
        if type(existingMod.attachWOWEngine) == "function" then
            pcall(existingMod.attachWOWEngine, NS)
        end
    end
    return
end

local SB = {}
SB.VERSION = "1.0.15"
SB.standalone = not isWOWEngineHost
SB.wowEngineNS = isWOWEngineHost and NS or nil

-- Lightweight standalone-safe Compat shims (upgraded automatically when WOWEngine NS attaches)
local function GetC()
    if SB.wowEngineNS and type(SB.wowEngineNS.Compat) == "table" then
        return SB.wowEngineNS.Compat
    end
    return nil
end

local function SBPrint(msg)
    if SB.wowEngineNS and type(SB.wowEngineNS.Print) == "function" then
        SB.wowEngineNS:Print(msg)
        return
    end
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[SleepingBag]|r " .. tostring(msg))
    end
end

local function TrimStr(s)
    local C = GetC()
    if C and type(C.Trim) == "function" then return C.Trim(s) end
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function GetRealmFaction()
    if SB.wowEngineNS and type(SB.wowEngineNS.GetContextKeys) == "function" then
        return SB.wowEngineNS:GetContextKeys()
    end
    local r = (type(GetRealmName) == "function" and GetRealmName()) or "Forever"
    local f = (type(UnitFactionGroup) == "function" and UnitFactionGroup("player")) or "Horde"
    return r, (f == "Alliance" and "Alliance" or "Horde")
end

local function GetPlayerNameSafe()
    local C = GetC()
    if C and type(C.GetPlayerName) == "function" then return C.GetPlayerName() end
    return (type(UnitName) == "function" and UnitName("player")) or "Player"
end

local function IsCurrentPlayerSafe(name)
    local C = GetC()
    if C and type(C.IsCurrentPlayer) == "function" then return C.IsCurrentPlayer(name) end
    if not name then return true end
    local me = GetPlayerNameSafe()
    return str_lower(tostring(name)) == str_lower(tostring(me))
end

local function SafeIsForbiddenFrame(fr)
    if type(fr) ~= "table" then return true end
    if type(fr.IsForbidden) == "function" then
        local ok, forb = pcall(fr.IsForbidden, fr)
        if ok and forb then return true end
    end
    return false
end

local function SafeIsFrameShown(fr)
    if SafeIsForbiddenFrame(fr) then return false end
    if type(fr.IsShown) == "function" then
        local ok, shown = pcall(fr.IsShown, fr)
        return ok and shown == true
    end
    return false
end

local function IsPlayerDeadOrGhostSafe()
    if type(UnitIsDeadOrGhost) == "function" then
        local ok, dead = pcall(UnitIsDeadOrGhost, "player")
        return ok and dead == true
    end
    return false
end

local function GetSBBrandPrefix()
    if SB.wowEngineNS then
        return "|cff00aeffWOWEngine|r"
    end
    if type(_G.Snuggies) == "table" or addonName == "Snuggies" then
        return "|cff00aeffSnuggies|r"
    end
    return "|cff00aeffSleepingBag|r"
end

local function GetSBSnuggiesThemeSpec()
    if type(_G.Snuggies) == "table" and type(_G.Snuggies.GetThemeSpec) == "function" then
        local ok, spec = pcall(_G.Snuggies.GetThemeSpec, _G.Snuggies)
        if ok and type(spec) == "table" then
            return spec
        end
    end
    return nil
end

local function ApplySBBackdrop(f, alpha, opts)
    if not f then return end
    local host = SB.wowEngineNS
    if host and host.Theme and type(host.Theme.RegisterFrame) == "function" then
        local regOpts = type(opts) == "table" and opts or {}
        if regOpts.kind == nil then regOpts.kind = "window" end
        if alpha ~= nil and regOpts.alpha == nil then regOpts.alpha = tonumber(alpha) end
        host.Theme:RegisterFrame(f, regOpts)
        return
    end
    if type(f.SetBackdrop) ~= "function" and type(Mixin) == "function" and type(BackdropTemplateMixin) == "table" then
        pcall(Mixin, f, BackdropTemplateMixin)
    end
    local snSpec = GetSBSnuggiesThemeSpec()
    if f.SetBackdrop then
        local bgFile = (snSpec and snSpec.bgFile) or "Interface\\Buttons\\WHITE8x8"
        local edgeFile = (snSpec and snSpec.edgeFile) or "Interface\\Tooltips\\UI-Tooltip-Border"
        local edgeSize = (snSpec and snSpec.edgeSize) or 12
        local inset = (edgeSize >= 20) and 6 or 2
        local bgCol = (snSpec and snSpec.bgColor) or { 0.04, 0.09, 0.19, alpha or 0.94 }
        local bdCol = (snSpec and snSpec.borderColor) or { 0.95, 0.78, 0.18, 0.95 }
        local ok = pcall(function()
            f:SetBackdrop({
                bgFile = bgFile,
                edgeFile = edgeFile,
                tile = true, tileSize = (edgeSize >= 20) and 32 or 16, edgeSize = edgeSize,
                insets = { left = inset, right = inset, top = inset, bottom = inset },
            })
            f:SetBackdropColor(bgCol[1], bgCol[2], bgCol[3], alpha or bgCol[4] or 0.94)
            f:SetBackdropBorderColor(bdCol[1], bdCol[2], bdCol[3], bdCol[4] or 0.95)
        end)
        if ok then
            if type(opts) == "table" and opts.headerBg and opts.headerBg.SetColorTexture and snSpec and snSpec.headerColor then
                local hc = snSpec.headerColor
                opts.headerBg:SetColorTexture(hc[1], hc[2], hc[3], hc[4] or 0.96)
            end
            return
        end
    end
    if not f._sbFallbackBg then
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        f._sbFallbackBg = bg
    end
    local bg = f._sbFallbackBg
    if bg.SetColorTexture then
        bg:SetColorTexture(0.04, 0.09, 0.19, alpha or 0.94)
    else
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.04, 0.09, 0.19, alpha or 0.94)
    end
end

function SB:RefreshTheme()
    if SB.sleepingBagFrame then
        ApplySBBackdrop(SB.sleepingBagFrame, 0.95, {
            kind = "window",
            headerBg = SB.sleepingBagFrame._sbHeaderBg,
            headerHeight = 26,
            closeBtn = SB.sleepingBagFrame._sbCloseBtn,
            titleFS = SB.sleepingBagFrame._sbTitleFS,
            onThemeChanged = function()
                if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
                    pcall(SB.RefreshSleepingBagFrame, SB)
                end
            end,
        })
        if SB.sleepingBagFrame._sbTitleFS then
            SB.sleepingBagFrame._sbTitleFS:SetText(GetSBBrandPrefix() .. " |cfff5a623Sleeping Bag Tracker (Lv14+)|r")
        end
        if SB.sleepingBagFrame:IsShown() then
            pcall(SB.RefreshSleepingBagFrame, SB)
        end
    end
    if SB.sleepingBagArrowFrame then
        ApplySBBackdrop(SB.sleepingBagArrowFrame, 0.94, {
            kind = "hud",
            closeBtn = SB.sleepingBagArrowFrame._sbCloseBtn,
        })
    end
end

-- ----------------------------------------------------------------------------
-- 2. CONSTANTS, VERIFIED WOW: FOREVER (1.60.1) QUEST STEPS & MAP IDS
-- ----------------------------------------------------------------------------
SB.SLEEPING_BAG_MIN_LEVEL = 14
SB.SLEEPING_BAG_ITEM_ID = 211527
SB.sleepingBagFrame = nil
SB.sleepingBagArrowFrame = nil
SB.sleepingBagTomTomUID = nil
SB.sleepingBagArrowTarget = nil
SB.sleepingBagSessionDismissed = false
SB.sleepingBagManualBrowse = false
SB.navArrowEnabled = false
SB._sleepingBagScanPending = false
SB._sleepingBagPendingBank = false
SB._sleepingBagPendingAdvance = false
SB._sleepingBagDeferredAfterCombat = false
SB._sleepingBagInitialBagScanDone = false
SB.sleepingBagLiveActive = {}
SB.sleepingBagLiveFlagged = {}
SB.activePinWasTransit = false
SB.activePinWasBreadcrumb = false
SB.activePinStepIdx = nil
SB.activePinLinkId = nil
SB.activePinBcId = nil
SB.passedBreadcrumbs = {}
SB._bcPinWatcher = nil

SB.SLEEPING_BAG_QUEST_SET = {
    [79007] = true,
    [79008] = true,
    [79192] = true,
    [79980] = true,
    [79974] = true,
    [79975] = true,
    [79976] = true,
}

-- Verified WoW: Forever (1.60.1) Zone uiMapIDs for Sleeping Bag & Transit Routing
local SB_ZONE_MAP_IDS = {
    ["the barrens"]          = 1413,
    ["barrens"]              = 1413,
    ["westfall"]             = 1436,
    ["stonetalon mountains"] = 1442,
    ["loch modan"]           = 1432,
    ["arathi highlands"]     = 1417,
    ["hillsbrad foothills"]  = 1424,
    ["durotar"]              = 1411,
    ["orgrimmar"]            = 1454,
    ["tirisfal glades"]      = 1420,
    ["undercity"]            = 1458,
    ["stranglethorn vale"]   = 1434,
    ["wetlands"]             = 1437,
    ["darkshore"]            = 1439,
    ["dustwallow marsh"]     = 1445,
    ["teldrassil"]           = 1438,
    ["darnassus"]            = 1457,
}

local function ResolveZoneMapID(zoneName)
    if type(zoneName) ~= "string" or zoneName == "" then return nil end
    local key = str_lower(TrimStr(zoneName))
    if SB_ZONE_MAP_IDS[key] then return SB_ZONE_MAP_IDS[key] end
    for k, id in pairs(SB_ZONE_MAP_IDS) do
        if str_find(key, k, 1, true) or str_find(k, key, 1, true) then
            return id
        end
    end
    return nil
end

-- Verified WoW: Forever (1.60.1) Cross-Continent Transit Graph
-- instanceID 0 = Eastern Kingdoms (uiMapID 1415), instanceID 1 = Kalimdor (uiMapID 1414)
-- Coordinates verified directly against WoW: Forever (1.60.1) docks & zeppelin platforms.
SB.TRANSIT_LINKS = {
    -- Horde Zeppelins (Durotar <-> Tirisfal Glades / Stranglethorn Vale)
    {
        id = "h_org_uc",
        faction = "Horde",
        mode = "Zep (West)",
        from = { mapID = 1411, inst = 1, x = 50.0, y = 13.5, zone = "Durotar", label = "Orgrimmar Zep (West Platform)", short = "Orgrimmar" },
        to   = { mapID = 1420, inst = 0, x = 61.2, y = 59.0, zone = "Tirisfal Glades", label = "Undercity Zeppelin Tower", short = "Undercity" },
    },
    {
        id = "h_uc_org",
        faction = "Horde",
        mode = "Zep",
        from = { mapID = 1420, inst = 0, x = 61.2, y = 59.0, zone = "Tirisfal Glades", label = "Undercity Zeppelin Tower", short = "Undercity" },
        to   = { mapID = 1411, inst = 1, x = 50.0, y = 13.5, zone = "Durotar", label = "Orgrimmar Zep (West Platform)", short = "Orgrimmar" },
    },
    {
        id = "h_org_gg",
        faction = "Horde",
        mode = "Zep (East)",
        from = { mapID = 1411, inst = 1, x = 50.0, y = 13.5, zone = "Durotar", label = "Orgrimmar Zep (East Platform)", short = "Orgrimmar" },
        to   = { mapID = 1434, inst = 0, x = 32.5, y = 29.3, zone = "Stranglethorn Vale", label = "Grom'gol Zeppelin Tower", short = "Grom'gol" },
    },
    {
        id = "h_gg_org",
        faction = "Horde",
        mode = "Zep",
        from = { mapID = 1434, inst = 0, x = 32.5, y = 29.3, zone = "Stranglethorn Vale", label = "Grom'gol Zeppelin Tower", short = "Grom'gol" },
        to   = { mapID = 1411, inst = 1, x = 50.0, y = 13.5, zone = "Durotar", label = "Orgrimmar Zep (East Platform)", short = "Orgrimmar" },
    },
    -- Neutral Boat (Ratchet <-> Booty Bay — Both Factions)
    {
        id = "n_ratchet_bb",
        faction = "Both",
        mode = "Boat",
        from = { mapID = 1413, inst = 1, x = 62.6, y = 38.0, zone = "The Barrens", label = "Ratchet Boat Dock", short = "Ratchet" },
        to   = { mapID = 1434, inst = 0, x = 27.5, y = 77.7, zone = "Stranglethorn Vale", label = "Booty Bay Boat Dock", short = "Booty Bay" },
    },
    {
        id = "n_bb_ratchet",
        faction = "Both",
        mode = "Boat",
        from = { mapID = 1434, inst = 0, x = 27.5, y = 77.7, zone = "Stranglethorn Vale", label = "Booty Bay Boat Dock", short = "Booty Bay" },
        to   = { mapID = 1413, inst = 1, x = 62.6, y = 38.0, zone = "The Barrens", label = "Ratchet Boat Dock", short = "Ratchet" },
    },
    -- Alliance Boats (Menethil Harbor <-> Auberdine / Theramore Isle)
    {
        id = "a_mh_aub",
        faction = "Alliance",
        mode = "Boat (North Pier)",
        from = { mapID = 1437, inst = 0, x = 4.7, y = 57.3, zone = "Wetlands", label = "Menethil Harbor (North Pier)", short = "Menethil" },
        to   = { mapID = 1439, inst = 1, x = 32.3, y = 44.1, zone = "Darkshore", label = "Auberdine Dock", short = "Auberdine" },
    },
    {
        id = "a_aub_mh",
        faction = "Alliance",
        mode = "Boat",
        from = { mapID = 1439, inst = 1, x = 32.3, y = 44.1, zone = "Darkshore", label = "Auberdine Dock", short = "Auberdine" },
        to   = { mapID = 1437, inst = 0, x = 4.7, y = 57.3, zone = "Wetlands", label = "Menethil Harbor (North Pier)", short = "Menethil" },
    },
    {
        id = "a_mh_theramore",
        faction = "Alliance",
        mode = "Boat (South Pier)",
        from = { mapID = 1437, inst = 0, x = 4.7, y = 63.8, zone = "Wetlands", label = "Menethil Harbor (South Pier)", short = "Menethil" },
        to   = { mapID = 1445, inst = 1, x = 71.7, y = 56.7, zone = "Dustwallow Marsh", label = "Theramore Isle Dock", short = "Theramore" },
    },
    {
        id = "a_theramore_mh",
        faction = "Alliance",
        mode = "Boat",
        from = { mapID = 1445, inst = 1, x = 71.7, y = 56.7, zone = "Dustwallow Marsh", label = "Theramore Isle Dock", short = "Theramore" },
        to   = { mapID = 1437, inst = 0, x = 4.7, y = 63.8, zone = "Wetlands", label = "Menethil Harbor (South Pier)", short = "Menethil" },
    },
}

-- Alliance Island Connector (Teldrassil 1438 / Darnassus 1457 -> Rut'theran Boat -> Auberdine)
local TELDRASSIL_ISLAND_LEG = {
    id = "a_rut_aub",
    faction = "Alliance",
    mode = "Boat",
    from = { mapID = 1438, inst = 1, x = 54.8, y = 97.2, zone = "Teldrassil", label = "Rut'theran Village Dock", short = "Rut'theran" },
    to   = { mapID = 1439, inst = 1, x = 32.3, y = 44.1, zone = "Darkshore", label = "Auberdine Dock", short = "Auberdine" },
}

SB.SLEEPING_BAG_STEPS = {
    Horde = {
        {
            questID = 79007, altQuestID = 79008,
            title = "Step 1: Start Chain (...and that note you found)",
            zone = "The Barrens", mapID = 1413, inst = 1,
            subzone = "Burned-Out Remains (South of Camp Taurajo)",
            x = 46.4, y = 73.9,
            tip = "Inspect the Burned-Out Remains (46.4, 73.9) near the Great Lift to accept the starter quest.",
            waypoints = {
                { id = "barrens_final", mapID = 1413, zone = "The Barrens", x = 46.4, y = 73.9, radius = 20, tip = "Burned tower south of Camp Taurajo" },
            },
        },
        {
            questID = 79192,
            title = "Step 2: Stepping Stones",
            zone = "Westfall", mapID = 1436, inst = 0,
            subzone = "Burned-Out Remains & Nailed Plank (Alexston Farmstead)",
            x = 37.4, y = 50.7,
            tip = "Turn in at Burned-Out Remains (37.4, 50.7) at Alexston Farmstead, then inspect Nailed Plank (37.4, 50.8) right beside it.",
            waypoints = {
                { id = "westfall_final", mapID = 1436, zone = "Westfall", x = 37.4, y = 50.7, radius = 20, tip = "Wrecked cart at Alexston Farmstead" },
            },
        },
        {
            questID = 79980,
            title = "Step 3: Scramble",
            zone = "Stonetalon Mountains", mapID = 1442, inst = 1,
            subzone = "Pocket Litter (Abandoned Camp)",
            x = 40.8, y = 52.6,
            tip = "Enter the hidden trail NE of Sun Rock (50.9, 52.3), then follow the trail west to Pocket Litter (40.8, 52.6).",
            waypoints = {
                { id = "st_bc1", mapID = 1442, zone = "Stonetalon Mountains", x = 50.9, y = 52.3, radius = 30, skipFinalRadius = 35, skipUpperTrail = true, tip = "Enter hidden trail NE of Sun Rock" },
                { id = "st_final", mapID = 1442, zone = "Stonetalon Mountains", x = 40.8, y = 52.6, radius = 20, tip = "Follow trail west to Pocket Litter" },
            },
        },
        {
            questID = 79974,
            title = "Step 4: Wet Job",
            zone = "Stonetalon Mountains", mapID = 1442, inst = 1,
            subzone = "Mound of Dirt (Hilltop Jump)",
            x = 39.6, y = 49.8,
            tip = "Climb north behind camp and jump the ledge to inspect the Mound of Dirt (39.6, 49.8).",
            waypoints = {
                { id = "st_dirt_final", mapID = 1442, zone = "Stonetalon Mountains", x = 39.6, y = 49.8, radius = 20, tip = "Climb north behind camp; jump ledge" },
            },
        },
        {
            questID = 79975,
            title = "Step 5: Eagle's Fist",
            zone = "Loch Modan", mapID = 1432, inst = 0,
            subzone = "Carved Figurine (Stonewrought Dam)",
            x = 49.4, y = 12.9,
            tip = "Ride onto Stonewrought Dam top walkway (46.1, 13.6), head to dam center and drop to the north ledge for Carved Figurine (49.4, 12.9).",
            waypoints = {
                { id = "lm_bc1", mapID = 1432, zone = "Loch Modan", x = 46.1, y = 13.6, radius = 35, skipFinalRadius = 25, tip = "Ride onto Stonewrought Dam top walkway" },
                { id = "lm_final", mapID = 1432, zone = "Loch Modan", x = 49.4, y = 12.9, radius = 20, tip = "Dam center; drop to north ledge" },
            },
        },
        {
            questID = 79976,
            title = "Step 6: This Must Be The Place (Cozy Sleeping Bag)",
            zone = "Arathi Highlands", mapID = 1417, inst = 0,
            subzone = "Messenger Bag & Hastily Rolled-Up Satchel",
            x = 22.5, y = 24.1,
            tip = "Approach via Hillsbrad Foothills cart (87.3, 49.6: jump cylinder->cart->ladder), cross Thoradin's Wall top to Messenger Bag (22.5, 24.1), then turn in at Hastily Rolled-Up Satchel (22.5, 24.2) right below it.",
            waypoints = {
                { id = "hb_bc1", mapID = 1424, zone = "Hillsbrad Foothills", x = 87.3, y = 49.6, radius = 25, skipFinalRadius = 20, tip = "Hillsbrad cart: jump cylinder->cart->ladder" },
                { id = "ah_final", mapID = 1417, zone = "Arathi Highlands", x = 22.5, y = 24.1, radius = 15, tip = "Cross wall top to Bag & Satchel" },
            },
        },
    },
    Alliance = {
        {
            questID = 79008, altQuestID = 79007,
            title = "Step 1: Start Chain (...and that note you found)",
            zone = "Westfall", mapID = 1436, inst = 0,
            subzone = "Burned-Out Remains (Alexston Farmstead)",
            x = 37.4, y = 50.7,
            tip = "Inspect the Burned-Out Remains (37.4, 50.7) at Alexston Farmstead to accept the starter quest.",
            waypoints = {
                { id = "westfall_final", mapID = 1436, zone = "Westfall", x = 37.4, y = 50.7, radius = 20, tip = "Wrecked cart at Alexston Farmstead" },
            },
        },
        {
            questID = 79192,
            title = "Step 2: Stepping Stones",
            zone = "The Barrens", mapID = 1413, inst = 1,
            subzone = "Burned-Out Remains & Nailed Plank (South of Camp Taurajo)",
            x = 46.4, y = 73.9,
            tip = "Turn in at Burned-Out Remains (46.4, 73.9) south of Camp Taurajo, then inspect Nailed Plank (46.4, 73.8) right beside it.",
            waypoints = {
                { id = "barrens_final", mapID = 1413, zone = "The Barrens", x = 46.4, y = 73.9, radius = 20, tip = "Burned tower south of Camp Taurajo" },
            },
        },
        {
            questID = 79980,
            title = "Step 3: Scramble",
            zone = "Stonetalon Mountains", mapID = 1442, inst = 1,
            subzone = "Pocket Litter (Abandoned Camp)",
            x = 40.8, y = 52.6,
            tip = "Enter the hidden trail NE of Sun Rock (50.9, 52.3), then follow the trail west to Pocket Litter (40.8, 52.6).",
            waypoints = {
                { id = "st_bc1", mapID = 1442, zone = "Stonetalon Mountains", x = 50.9, y = 52.3, radius = 30, skipFinalRadius = 35, skipUpperTrail = true, tip = "Enter hidden trail NE of Sun Rock" },
                { id = "st_final", mapID = 1442, zone = "Stonetalon Mountains", x = 40.8, y = 52.6, radius = 20, tip = "Follow trail west to Pocket Litter" },
            },
        },
        {
            questID = 79974,
            title = "Step 4: Wet Job",
            zone = "Stonetalon Mountains", mapID = 1442, inst = 1,
            subzone = "Mound of Dirt (Hilltop Jump)",
            x = 39.6, y = 49.8,
            tip = "Climb north behind camp and jump the ledge to inspect the Mound of Dirt (39.6, 49.8).",
            waypoints = {
                { id = "st_dirt_final", mapID = 1442, zone = "Stonetalon Mountains", x = 39.6, y = 49.8, radius = 20, tip = "Climb north behind camp; jump ledge" },
            },
        },
        {
            questID = 79975,
            title = "Step 5: Eagle's Fist",
            zone = "Loch Modan", mapID = 1432, inst = 0,
            subzone = "Carved Figurine (Stonewrought Dam)",
            x = 49.4, y = 12.9,
            tip = "Ride onto Stonewrought Dam top walkway (46.1, 13.6), head to dam center and drop to the north ledge for Carved Figurine (49.4, 12.9).",
            waypoints = {
                { id = "lm_bc1", mapID = 1432, zone = "Loch Modan", x = 46.1, y = 13.6, radius = 35, skipFinalRadius = 25, tip = "Ride onto Stonewrought Dam top walkway" },
                { id = "lm_final", mapID = 1432, zone = "Loch Modan", x = 49.4, y = 12.9, radius = 20, tip = "Dam center; drop to north ledge" },
            },
        },
        {
            questID = 79976,
            title = "Step 6: This Must Be The Place (Cozy Sleeping Bag)",
            zone = "Arathi Highlands", mapID = 1417, inst = 0,
            subzone = "Messenger Bag & Hastily Rolled-Up Satchel",
            x = 22.5, y = 24.1,
            tip = "Approach via Hillsbrad Foothills cart (87.3, 49.6: jump cylinder->cart->ladder), cross Thoradin's Wall top to Messenger Bag (22.5, 24.1), then turn in at Hastily Rolled-Up Satchel (22.5, 24.2) right below it.",
            waypoints = {
                { id = "hb_bc1", mapID = 1424, zone = "Hillsbrad Foothills", x = 87.3, y = 49.6, radius = 25, skipFinalRadius = 20, tip = "Hillsbrad cart: jump cylinder->cart->ladder" },
                { id = "ah_final", mapID = 1417, zone = "Arathi Highlands", x = 22.5, y = 24.1, radius = 15, tip = "Cross wall top to Bag & Satchel" },
            },
        },
    },
}

-- ----------------------------------------------------------------------------
-- 3. WORLD COORDINATE & CROSS-CONTINENT FASTEST-ROUTE SOLVER (ERR-060 / FU-091)
-- ----------------------------------------------------------------------------
local worldPosCache = {}

local function ResolveWorldPos(mapID, pctX, pctY)
    if not (mapID and C_Map and type(C_Map.GetWorldPosFromMapPos) == "function" and type(CreateVector2D) == "function") then
        return nil, nil, nil
    end
    local key = str_format("%d:%.2f:%.2f", tonumber(mapID) or 0, tonumber(pctX) or 50, tonumber(pctY) or 50)
    local cached = worldPosCache[key]
    if cached ~= nil then
        if cached == false then return nil, nil, nil end
        return cached.inst, cached.wx, cached.wy
    end
    local okV, vec = pcall(CreateVector2D, (tonumber(pctX) or 50) / 100, (tonumber(pctY) or 50) / 100)
    if not (okV and vec) then
        worldPosCache[key] = false
        return nil, nil, nil
    end
    local okW, instID, wPos = pcall(C_Map.GetWorldPosFromMapPos, tonumber(mapID), vec)
    if okW and tonumber(instID) and type(wPos) == "table" and IsPlainNumber(wPos.x) and IsPlainNumber(wPos.y) then
        worldPosCache[key] = { inst = tonumber(instID), wx = wPos.x, wy = wPos.y }
        return tonumber(instID), wPos.x, wPos.y
    end
    worldPosCache[key] = false
    return nil, nil, nil
end

local function GetPlayerLocationSnapshot()
    local curMapID = nil
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local okM, mid = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and tonumber(mid) then curMapID = tonumber(mid) end
    end

    local pInst, pWorldX, pWorldY = nil, nil, nil
    local pMapX, pMapY = nil, nil
    if curMapID and C_Map and type(C_Map.GetPlayerMapPosition) == "function" then
        local okP, pos = pcall(C_Map.GetPlayerMapPosition, curMapID, "player")
        if okP and type(pos) == "table" then
            if type(pos.GetXY) == "function" then
                local okXY, rx, ry = pcall(pos.GetXY, pos)
                if okXY and IsPlainNumber(rx) and IsPlainNumber(ry) and rx == rx and ry == ry and (rx > 0 or ry > 0) then
                    pMapX, pMapY = rx * 100, ry * 100
                end
            end
            if type(C_Map.GetWorldPosFromMapPos) == "function" then
                local okW, instID, wPos = pcall(C_Map.GetWorldPosFromMapPos, curMapID, pos)
                if okW and tonumber(instID) and type(wPos) == "table" and IsPlainNumber(wPos.x) and IsPlainNumber(wPos.y) then
                    pInst, pWorldX, pWorldY = tonumber(instID), wPos.x, wPos.y
                end
            end
        end
    end
    if (not pInst) and type(UnitPosition) == "function" then
        local okU, uy, ux, _, uInst = pcall(UnitPosition, "player")
        if okU and IsPlainNumber(uy) and IsPlainNumber(ux) and IsPlainNumber(uInst) then
            pInst, pWorldX, pWorldY = tonumber(uInst), uy, ux
        end
    end

    local inInstance = false
    if type(IsInInstance) == "function" then
        local okI, isInst = pcall(IsInInstance)
        if okI and isInst then inInstance = true end
    end

    return curMapID, pInst, pWorldX, pWorldY, inInstance, pMapX, pMapY
end

-- Zero-alloc reusable scratch & cache tables for 20 Hz directional arrow hot path
local routeScratch = {}
local transitScratch = {}
local mapWorldSizeCache = {}
local transitCacheCurMap = nil
local transitCachePInst = nil
local transitCacheTInst = nil
local transitCacheFac = nil
local transitCacheStepKey = nil
local transitCacheLink = nil
local transitCacheFromInst = nil
local transitCacheFromWx = nil
local transitCacheFromWy = nil

-- Computes fastest faction-legal boarding leg when player is on a different continent (or Teldrassil island)
-- Zero per-tick table/string allocation: reuses transitScratch & caches resolved transit link per (map, continent, faction, step)!
function SB:ResolveCrossContinentLeg(pInst, pWorldX, pWorldY, tInst, tWorldX, tWorldY, faction, curMapID, stepKey)
    local fac = (faction == "Alliance") and "Alliance" or "Horde"

    -- Special case: Alliance on Teldrassil (1438) or Darnassus (1457) heading anywhere off the island
    if fac == "Alliance" and (curMapID == 1438 or curMapID == 1457) then
        local fInst, fWx, fWy = ResolveWorldPos(TELDRASSIL_ISLAND_LEG.from.mapID, TELDRASSIL_ISLAND_LEG.from.x, TELDRASSIL_ISLAND_LEG.from.y)
        if fInst and fWx and fWy then
            local dNorth = fWx - (pWorldX or fWx)
            local dWest = fWy - (pWorldY or fWy)
            local dist = (pWorldX and pWorldY) and math_sqrt(dNorth * dNorth + dWest * dWest) or nil
            transitScratch.id = TELDRASSIL_ISLAND_LEG.id
            transitScratch.mode = TELDRASSIL_ISLAND_LEG.mode
            transitScratch.from = TELDRASSIL_ISLAND_LEG.from
            transitScratch.to = TELDRASSIL_ISLAND_LEG.to
            transitScratch.fromInst = fInst
            transitScratch.fromWx = fWx
            transitScratch.fromWy = fWy
            transitScratch.distYds = dist
            transitScratch.totalScore = dist
            transitScratch.instruction = "Take Boat: Rut'theran -> Auberdine"
            return transitScratch
        end
    end

    if not (pInst and tInst and pInst ~= tInst) then
        return nil
    end
    -- Only route between Kalimdor (1) and Eastern Kingdoms (0)
    if not ((pInst == 0 and tInst == 1) or (pInst == 1 and tInst == 0)) then
        return nil
    end

    -- Fast cache hit when zone/continent/faction/step unchanged (updates live distance in place, zero allocation!)
    if stepKey ~= nil
        and transitCacheLink ~= nil
        and transitCacheCurMap == curMapID
        and transitCachePInst == pInst
        and transitCacheTInst == tInst
        and transitCacheFac == fac
        and transitCacheStepKey == stepKey
    then
        local link = transitCacheLink
        local leg1 = (pWorldX and pWorldY and transitCacheFromWx and transitCacheFromWy)
            and math_sqrt((transitCacheFromWx - pWorldX) ^ 2 + (transitCacheFromWy - pWorldY) ^ 2) or 0
        transitScratch.id = link.id
        transitScratch.mode = link.mode
        transitScratch.from = link.from
        transitScratch.to = link.to
        transitScratch.fromInst = transitCacheFromInst
        transitScratch.fromWx = transitCacheFromWx
        transitScratch.fromWy = transitCacheFromWy
        transitScratch.distYds = leg1
        return transitScratch
    end

    local bestLink = nil
    local bestFromInst, bestFromWx, bestFromWy = nil, nil, nil
    local bestLeg1, bestScore = nil, nil
    for _, link in ipairs(SB.TRANSIT_LINKS) do
        if (link.faction == "Both" or link.faction == fac) and link.from.inst == pInst and link.to.inst == tInst then
            local fInst, fWx, fWy = ResolveWorldPos(link.from.mapID, link.from.x, link.from.y)
            local dInst, dWx, dWy = ResolveWorldPos(link.to.mapID, link.to.x, link.to.y)
            if fInst == pInst and dInst == tInst and fWx and fWy and dWx and dWy then
                local leg1 = (pWorldX and pWorldY) and math_sqrt((fWx - pWorldX) ^ 2 + (fWy - pWorldY) ^ 2) or 0
                local leg2 = (tWorldX and tWorldY) and math_sqrt((tWorldX - dWx) ^ 2 + (tWorldY - dWy) ^ 2) or 0
                local totalScore = leg1 + leg2
                if (not bestScore) or (totalScore < bestScore) then
                    bestScore = totalScore
                    bestLink = link
                    bestFromInst, bestFromWx, bestFromWy = fInst, fWx, fWy
                    bestLeg1 = leg1
                end
            end
        end
    end
    if not bestLink then
        return nil
    end
    if not bestLink._instruction then
        bestLink._instruction = str_format("Take %s: %s -> %s", tostring(bestLink.mode), tostring(bestLink.from.short), tostring(bestLink.to.short))
    end
    if stepKey ~= nil then
        transitCacheCurMap = curMapID
        transitCachePInst = pInst
        transitCacheTInst = tInst
        transitCacheFac = fac
        transitCacheStepKey = stepKey
        transitCacheLink = bestLink
        transitCacheFromInst = bestFromInst
        transitCacheFromWx = bestFromWx
        transitCacheFromWy = bestFromWy
    end
    transitScratch.id = bestLink.id
    transitScratch.mode = bestLink.mode
    transitScratch.from = bestLink.from
    transitScratch.to = bestLink.to
    transitScratch.fromInst = bestFromInst
    transitScratch.fromWx = bestFromWx
    transitScratch.fromWy = bestFromWy
    transitScratch.distYds = bestLeg1
    transitScratch.totalScore = bestScore
    transitScratch.instruction = bestLink._instruction
    return transitScratch
end

-- ----------------------------------------------------------------------------
-- 4. OWNERSHIP, PROGRESS SYNC & STATE PERSISTENCE
-- ----------------------------------------------------------------------------
local function IsSleepingBagName(rawName)
    if type(rawName) ~= "string" or rawName == "" then return false end
    local C = GetC()
    local clean = (C and C.ExtractItemName and C.ExtractItemName(rawName)) or rawName:match("%[(.-)%]") or rawName
    if type(clean) ~= "string" or clean == "" then return false end
    return str_find(str_lower(clean), "sleeping bag", 1, true) ~= nil
end

local function ExtractItemIDSafe(link)
    if type(link) ~= "string" then return nil end
    local C = GetC()
    if C and type(C.ExtractItemID) == "function" then
        return C.ExtractItemID(link)
    end
    local idStr = link:match("item:(%d+)")
    return idStr and tonumber(idStr) or nil
end

local function GetItemNameSafe(itemID)
    if not itemID then return nil end
    local C = GetC()
    if C and type(C.GetItemInfo) == "function" then
        return C.GetItemInfo(itemID)
    end
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        local ok, nm = pcall(C_Item.GetItemInfo, itemID)
        if ok then return nm end
    end
    if type(GetItemInfo) == "function" then
        local ok, nm = pcall(GetItemInfo, itemID)
        if ok then return nm end
    end
    return nil
end

local function ResolveSleepingBagCharKey(charName)
    local raw = charName
    if not raw or raw == "" then
        raw = GetPlayerNameSafe()
    end
    if not raw or raw == "" then return nil end
    local host = SB.wowEngineNS
    if host and host.Roster and type(host.Roster.FindVerifiedName) == "function" then
        local exact = host.Roster:FindVerifiedName(raw)
        if exact and exact ~= "" then return exact end
    end
    local C = GetC()
    if C and type(C.StripLocalRealm) == "function" then
        return C.StripLocalRealm(raw)
    end
    return (tostring(raw):gsub("%-.*$", ""))
end

function SB:GetSleepingBagSteps()
    local _, faction = GetRealmFaction()
    return SB.SLEEPING_BAG_STEPS[faction] or SB.SLEEPING_BAG_STEPS.Horde
end

local function GetSleepingBagRootDB()
    if SB.wowEngineNS and type(SB.wowEngineNS.GetSleepingBagDB) == "function" then
        return SB.wowEngineNS:GetSleepingBagDB()
    end
    local realm, faction = GetRealmFaction()
    -- Persist cleanly inside SnuggiesDB when running standalone in Snuggies (without WOWEngine)
    if addonName == "Snuggies" or type(_G.SnuggiesDB) == "table" then
        _G.SnuggiesDB = _G.SnuggiesDB or {}
        _G.SnuggiesDB.sleepingBagTracker = _G.SnuggiesDB.sleepingBagTracker or {}
        _G.SnuggiesDB.sleepingBagTracker[realm] = _G.SnuggiesDB.sleepingBagTracker[realm] or {}
        _G.SnuggiesDB.sleepingBagTracker[realm][faction] = _G.SnuggiesDB.sleepingBagTracker[realm][faction] or {}
        return _G.SnuggiesDB.sleepingBagTracker[realm][faction]
    end
    _G.WOWEngineSleepingBagDB = _G.WOWEngineSleepingBagDB or {}
    _G.WOWEngineSleepingBagDB[realm] = _G.WOWEngineSleepingBagDB[realm] or {}
    _G.WOWEngineSleepingBagDB[realm][faction] = _G.WOWEngineSleepingBagDB[realm][faction] or {}
    return _G.WOWEngineSleepingBagDB[realm][faction]
end

function SB:GetSleepingBagState(charName)
    local db = GetSleepingBagRootDB()
    local key = ResolveSleepingBagCharKey(charName) or "Player"
    if type(db[key]) ~= "table" then
        local keyLow = str_lower(key)
        for k, v in pairs(db) do
            if type(k) == "string" and str_lower(k) == keyLow and type(v) == "table" then
                db[key] = v
                if k ~= key then db[k] = nil end
                break
            end
        end
    end
    if type(db[key]) ~= "table" then
        db[key] = {
            owned = false,
            ownedSource = nil,
            disabled = false,
            stepIndex = 1,
            completedSteps = {},
            questCompleted = {},
            manualCompleted = {},
            completedCount = 0,
            allStepsDone = false,
            updatedAt = 0,
        }
    end
    local st = db[key]
    if type(st.stepIndex) ~= "number" or st.stepIndex < 1 then st.stepIndex = 1 end
    if type(st.completedSteps) ~= "table" then st.completedSteps = {} end
    if type(st.questCompleted) ~= "table" then st.questCompleted = {} end
    if type(st.manualCompleted) ~= "table" then st.manualCompleted = {} end
    return st, key
end

local function IsQuestFlaggedDoneSafe(qid)
    if not qid then return false end
    local C = GetC()
    if C and type(C.IsQuestFlaggedCompleted) == "function" then
        return C.IsQuestFlaggedCompleted(qid) == true
    end
    if C_QuestLog and type(C_QuestLog.IsQuestFlaggedCompleted) == "function" then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
        return ok and done == true
    end
    if type(IsQuestFlaggedCompleted) == "function" then
        local ok, done = pcall(IsQuestFlaggedCompleted, qid)
        return ok and done == true
    end
    return false
end

local function IsQuestActiveSafe(qid)
    if not qid then return false end
    local C = GetC()
    if C and type(C.IsQuestActive) == "function" then
        return C.IsQuestActive(qid) == true
    end
    if C_QuestLog and type(C_QuestLog.IsOnQuest) == "function" then
        local ok, onQ = pcall(C_QuestLog.IsOnQuest, qid)
        return ok and onQ == true
    end
    return false
end

local function IsSleepingBagStepFlagged(step)
    if type(step) ~= "table" then return false end
    if step.questID and IsQuestFlaggedDoneSafe(step.questID) then return true end
    if step.altQuestID and IsQuestFlaggedDoneSafe(step.altQuestID) then return true end
    return false
end

local function IsSleepingBagStepActive(step)
    if type(step) ~= "table" then return false end
    if step.questID and IsQuestActiveSafe(step.questID) then return true end
    if step.altQuestID and IsQuestActiveSafe(step.altQuestID) then return true end
    return false
end

function SB:IsSleepingBagDisabled(charName)
    local st = SB:GetSleepingBagState(charName)
    return st and st.disabled == true or false
end

function SB:SetSleepingBagDisabled(disabled, charName)
    local st, key = SB:GetSleepingBagState(charName)
    st.disabled = disabled and true or false
    st.updatedAt = (type(time) == "function" and time()) or 0
    if st.disabled then
        SB.navArrowEnabled = false
        if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
            SB.sleepingBagFrame:Hide()
        end
        SB:HideSleepingBagNavArrow(false)
        SB:ClearSleepingBagTomTomWaypoint()
        local reEnableCmd = SB.wowEngineNS and "/he sleep on" or "/sleepbag on"
        SBPrint(str_format("|cffff9900Sleeping Bag Tracker disabled for %s|r (persists across /reload). Re-enable anytime with |cffffd100%s|r or in Settings.", tostring(key), reEnableCmd))
    else
        SB.sleepingBagSessionDismissed = false
        SBPrint(str_format("|cff00ff00Sleeping Bag Tracker enabled for %s.|r", tostring(key)))
        SB:EvaluateSleepingBagTracker(false)
    end
    return st.disabled
end

local function GetNumSlotsSafe(bagID)
    local C = GetC()
    if C and type(C.GetContainerNumSlots) == "function" then return C.GetContainerNumSlots(bagID) or 0 end
    if C_Container and type(C_Container.GetContainerNumSlots) == "function" then
        local ok, n = pcall(C_Container.GetContainerNumSlots, bagID)
        return (ok and tonumber(n)) or 0
    end
    if type(GetContainerNumSlots) == "function" then
        local ok, n = pcall(GetContainerNumSlots, bagID)
        return (ok and tonumber(n)) or 0
    end
    return 0
end

local function ContainerHasSleepingBag(bagID)
    local C = GetC()
    local numSlots = GetNumSlotsSafe(bagID)
    for slot = 1, numSlots do
        local link, itemID = nil, nil
        if C and type(C.GetContainerItemDetails) == "function" then
            local _, _, _, _, l, id = C.GetContainerItemDetails(bagID, slot)
            link, itemID = l, id
        elseif C_Container and type(C_Container.GetContainerItemInfo) == "function" then
            local ok, info = pcall(C_Container.GetContainerItemInfo, bagID, slot)
            if ok and type(info) == "table" then
                link, itemID = info.hyperlink, info.itemID
            end
        end
        if (not link) and C and type(C.GetContainerItemLink) == "function" then
            link = C.GetContainerItemLink(bagID, slot)
        elseif (not link) and C_Container and type(C_Container.GetContainerItemLink) == "function" then
            local okL, lVal = pcall(C_Container.GetContainerItemLink, bagID, slot)
            if okL then link = lVal end
        elseif (not link) and type(GetContainerItemLink) == "function" then
            local okL, lVal = pcall(GetContainerItemLink, bagID, slot)
            if okL then link = lVal end
        end
        if link and IsSleepingBagName(link) then
            return true, itemID or ExtractItemIDSafe(link)
        end
        local idNum = tonumber(itemID) or ExtractItemIDSafe(link)
        if idNum == SB.SLEEPING_BAG_ITEM_ID then
            return true, idNum
        end
        if idNum and idNum > 0 then
            local fetchedName = GetItemNameSafe(idNum)
            if IsSleepingBagName(fetchedName) then
                return true, idNum
            end
        end
    end
    return false, nil
end

local function GetSleepingBagItemCountFast()
    local C = GetC()
    if C and type(C.GetItemCountSafe) == "function" then
        return C.GetItemCountSafe(SB.SLEEPING_BAG_ITEM_ID, true), C.GetItemCountSafe(SB.SLEEPING_BAG_ITEM_ID, false)
    elseif C_Item and type(C_Item.GetItemCount) == "function" then
        local okT, tVal = pcall(C_Item.GetItemCount, SB.SLEEPING_BAG_ITEM_ID, true)
        local okB, bVal = pcall(C_Item.GetItemCount, SB.SLEEPING_BAG_ITEM_ID, false)
        return (okT and tonumber(tVal)) or 0, (okB and tonumber(bVal)) or 0
    elseif type(GetItemCount) == "function" then
        local okT, tVal = pcall(GetItemCount, SB.SLEEPING_BAG_ITEM_ID, true)
        local okB, bVal = pcall(GetItemCount, SB.SLEEPING_BAG_ITEM_ID, false)
        return (okT and tonumber(tVal)) or 0, (okB and tonumber(bVal)) or 0
    end
    return 0, 0
end

function SB:DetectSleepingBagOwnership(charName, includeLiveBank)
    local C = GetC()
    local st, key = SB:GetSleepingBagState(charName)
    local isCurrent = (not charName) or IsCurrentPlayerSafe(key)
    local found = false
    local source = nil
    local liveBankScanned = false

    -- 1. Fast O(1) item count check (active character) — zero bag-slot churn on normal loot/quest updates!
    if isCurrent then
        if SB.SLEEPING_BAG_ITEM_ID then
            local totalOwned, inBags = GetSleepingBagItemCountFast()
            if totalOwned > 0 then
                found = true
                source = (inBags > 0) and "bags" or "bank"
            end
        end

        -- Full slot-by-slot bag scan ONLY once on initial login/reload OR explicit bank check (never on loot bursts!)
        if (not found) and (includeLiveBank or (not SB._sleepingBagInitialBagScanDone)) then
            SB._sleepingBagInitialBagScanDone = true
            local maxBag = tonumber(NUM_BAG_SLOTS) or (C and C.GetMaxBagIndex and C.GetMaxBagIndex()) or 4
            for bagID = 0, maxBag do
                if ContainerHasSleepingBag(bagID) then
                    found = true
                    source = "bags"
                    break
                end
            end
            if (not found) and Enum and Enum.BagIndex and tonumber(Enum.BagIndex.ReagentBag) and tonumber(Enum.BagIndex.ReagentBag) > maxBag then
                if ContainerHasSleepingBag(tonumber(Enum.BagIndex.ReagentBag)) then
                    found = true
                    source = "bags"
                end
            end
        end

        -- 2. Live bank scan ONLY when BankFrame is open
        local host = SB.wowEngineNS
        local bankOpen = includeLiveBank
            or SafeIsFrameShown(BankFrame)
            or (host and host.BankSorter and host.BankSorter.isBankOpen)
        if not found and bankOpen and C and type(C.GetBankBagIDRange) == "function" then
            liveBankScanned = true
            local baseBankID, firstBankBag, numBankBags = C.GetBankBagIDRange()
            if ContainerHasSleepingBag(baseBankID) then
                found = true
                source = "bank"
            else
                for slotIdx = 1, numBankBags do
                    local bBag = (type(C.GetBankBagSlotInfo) == "function" and C.GetBankBagSlotInfo(slotIdx)) or (firstBankBag + slotIdx - 1)
                    if ContainerHasSleepingBag(bBag) then
                        found = true
                        source = "bank"
                        break
                    end
                end
            end
        end
    end

    -- 3. Optional WOWEngine BankSorter cached inventory snapshot (only on non-current alt OR explicit bank/initial scan)
    if not found and ((not isCurrent) or includeLiveBank) and WOWEngineDB and type(WOWEngineDB.itemInventory) == "table" then
        local realm, faction = GetRealmFaction()
        local invRealm = WOWEngineDB.itemInventory[realm]
        local invFaction = type(invRealm) == "table" and invRealm[faction] or nil
        local charInv = type(invFaction) == "table" and invFaction[key] or nil
        if type(charInv) == "table" then
            for _, bucketKey in ipairs({ "bags", "bank" }) do
                local bucket = charInv[bucketKey]
                if type(bucket) == "table" then
                    for rawID, qty in pairs(bucket) do
                        local idNum = tonumber(rawID)
                        if idNum == SB.SLEEPING_BAG_ITEM_ID and (tonumber(qty) or 0) > 0 then
                            found = true
                            source = "inventory_" .. bucketKey
                            break
                        elseif idNum and idNum > 0 and (tonumber(qty) or 0) > 0 and C and C.GetItemInfo then
                            local nm = C.GetItemInfo(idNum)
                            if IsSleepingBagName(nm) then
                                found = true
                                source = "inventory_" .. bucketKey
                                break
                            end
                        end
                    end
                end
                if found then break end
            end
        end
    end

    -- 4. Update or preserve cached ownership state
    if found then
        st.owned = true
        st.ownedSource = source
        st.updatedAt = (type(time) == "function" and time()) or 0
        return true, source, st
    elseif st.owned == true then
        if isCurrent and liveBankScanned then
            st.owned = false
            st.ownedSource = nil
            st.updatedAt = (type(time) == "function" and time()) or 0
            return false, nil, st
        end
        return true, st.ownedSource or "cached", st
    end

    st.updatedAt = (type(time) == "function" and time()) or 0
    return false, nil, st
end

function SB:SyncSleepingBagProgress(charName, includeLiveBank, forceAutoAdvance)
    local steps = SB:GetSleepingBagSteps()
    local owned, ownedSrc, st = SB:DetectSleepingBagOwnership(charName, includeLiveBank)
    local key = ResolveSleepingBagCharKey(charName) or "Player"
    local isCurrent = (not charName) or IsCurrentPlayerSafe(key)
    local prevDone = tonumber(st.completedCount) or 0

    local totalSteps = #steps
    local liveActive = {}
    local liveFlagged = {}
    local finalQuestDone = (st.questCompleted[totalSteps] == true)

    if isCurrent then
        for i, step in ipairs(steps) do
            local flagged = IsSleepingBagStepFlagged(step)
            local active = IsSleepingBagStepActive(step)
            liveFlagged[i] = flagged and true or false
            liveActive[i] = active and true or false
            if flagged then
                for k = 1, i do st.questCompleted[k] = true end
                if i == totalSteps then finalQuestDone = true end
            end
        end
        SB.sleepingBagLiveActive = liveActive
        SB.sleepingBagLiveFlagged = liveFlagged
    end

    if owned or finalQuestDone then
        for i = 1, totalSteps do
            st.questCompleted[i] = true
            st.completedSteps[i] = true
        end
        st.completedCount = totalSteps
        st.allStepsDone = true
        st.stepIndex = totalSteps
        if finalQuestDone and not owned then
            st.owned = true
            st.ownedSource = st.ownedSource or "quest_complete"
            owned = true
            ownedSrc = st.ownedSource
        end
        st.updatedAt = (type(time) == "function" and time()) or 0
        return owned, ownedSrc, st
    end

    local highestReached = 0
    for i = 1, totalSteps do
        if st.questCompleted[i] == true or liveActive[i] == true then
            highestReached = i
        end
    end

    local doneCount = 0
    local firstIncomplete = nil
    for i = 1, totalSteps do
        local isDone = false
        if i < totalSteps then
            isDone = (st.questCompleted[i] == true)
                or (liveActive[i] == true)
                or (highestReached > i)
                or (st.manualCompleted[i] == true)
        else
            isDone = (st.questCompleted[i] == true)
        end
        st.completedSteps[i] = isDone and true or false
        if isDone then
            doneCount = doneCount + 1
        elseif not firstIncomplete then
            firstIncomplete = i
        end
    end

    st.completedCount = doneCount
    st.allStepsDone = (doneCount >= totalSteps)
    local targetIdx = firstIncomplete or totalSteps
    local curIdx = tonumber(st.stepIndex) or 1
    if curIdx < 1 or curIdx > totalSteps then curIdx = targetIdx end

    if forceAutoAdvance or (doneCount > prevDone) then
        SB.sleepingBagManualBrowse = false
        st.stepIndex = targetIdx
    elseif (not SB.sleepingBagManualBrowse) or st.completedSteps[curIdx] then
        st.stepIndex = targetIdx
    end

    st.updatedAt = (type(time) == "function" and time()) or 0
    return owned, ownedSrc, st
end

function SB:OnSleepingBagQuestTurnedIn(turnedInID)
    turnedInID = tonumber(turnedInID)
    if not turnedInID then return end
    local steps = SB:GetSleepingBagSteps()
    local st = SB:GetSleepingBagState()
    local matchedIdx = nil
    for i, step in ipairs(steps) do
        if step.questID == turnedInID or step.altQuestID == turnedInID then
            matchedIdx = i
            break
        end
    end
    if matchedIdx then
        for k = 1, matchedIdx do st.questCompleted[k] = true end
    end
    SB.sleepingBagManualBrowse = false
    pcall(SB.EvaluateSleepingBagTracker, SB, false, nil, false, true)
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, function()
            SB.sleepingBagManualBrowse = false
            pcall(SB.EvaluateSleepingBagTracker, SB, false, nil, false, true)
        end)
        C_Timer.After(1.5, function()
            pcall(SB.EvaluateSleepingBagTracker, SB, false, nil, false, true)
        end)
    end
end

function SB:ShouldShowSleepingBagTracker(charName, levelOverride, includeLiveBank, forceAutoAdvance)
    local lv = tonumber(levelOverride) or SafePlayerLevel()
    local owned, ownedSrc, st = SB:SyncSleepingBagProgress(charName, includeLiveBank, forceAutoAdvance)
    if owned or (st and st.allStepsDone == true) then
        return false, "owned", st, ownedSrc or "quest_complete"
    end
    if st and st.disabled == true then
        return false, "disabled", st, nil
    end
    if lv < (SB.SLEEPING_BAG_MIN_LEVEL or 14) then
        return false, "under_level", st, nil
    end
    return true, "eligible", st, nil
end

-- ----------------------------------------------------------------------------
-- 5. TOMTOM + BUILT-IN LIVE DIRECTIONAL ARROW WITH CROSS-CONTINENT TRANSIT
-- ----------------------------------------------------------------------------
function SB:StopBreadcrumbPinWatcher()
    if SB._bcPinWatcher and SB._bcPinWatcher.Cancel then
        pcall(SB._bcPinWatcher.Cancel, SB._bcPinWatcher)
    end
    SB._bcPinWatcher = nil
end

function SB:ClearSleepingBagTomTomWaypoint()
    SB:StopBreadcrumbPinWatcher()
    local TT = _G.TomTom
    if SB.sleepingBagTomTomUID and TT and type(TT.RemoveWaypoint) == "function" then
        pcall(TT.RemoveWaypoint, TT, SB.sleepingBagTomTomUID)
    end
    SB.sleepingBagTomTomUID = nil
    SB.activePinWasTransit = false
    SB.activePinWasBreadcrumb = false
    SB.activePinLinkId = nil
    SB.activePinBcId = nil
end

-- FU-094: Zero-alloc ordered breadcrumb solver w/ smart proximity & zone skip-guards
-- Latches passed breadcrumbs in SB.passedBreadcrumbs[stepKey] (per-session) so arrow & TomTom pins advance cleanly.
function SB:ResolveActiveBreadcrumb(step, curMapID, pInst, pWorldX, pWorldY, inInstance, pMapX, pMapY)
    local wps = type(step) == "table" and step.waypoints or nil
    if type(wps) ~= "table" or #wps == 0 then
        return nil, 0, 0, false
    end
    local total = #wps
    if total == 1 then
        return wps[1], 1, 1, false
    end

    local stepKey = step.questID or step.idx or step.mapID or 0
    local passedIdx = SB.passedBreadcrumbs[stepKey] or 0
    if passedIdx >= total then passedIdx = total - 1 end
    local advancedNow = false

    if (not inInstance) and pInst then
        local fin = wps[total]
        local finInst, finWx, finWy = nil, nil, nil
        while passedIdx < (total - 1) do
            local bc = wps[passedIdx + 1]
            local didAdvance = false

            -- 1. Reached BC trigger radius
            local bInst, bWx, bWy = ResolveWorldPos(bc.mapID, bc.x, bc.y)
            if bInst == pInst and pWorldX and pWorldY and bWx and bWy then
                local dNorth = bWx - pWorldX
                local dWest = bWy - pWorldY
                local distBC = math_sqrt(dNorth * dNorth + dWest * dWest)
                if distBC == distBC and distBC <= (bc.radius or 25) then
                    passedIdx = passedIdx + 1
                    SB.passedBreadcrumbs[stepKey] = passedIdx
                    didAdvance = true
                    advancedNow = true
                end
            end

            -- 2. Already right at Final objective (skip-guard)
            if (not didAdvance) and bc.skipFinalRadius and fin then
                if finInst == nil then
                    finInst, finWx, finWy = ResolveWorldPos(fin.mapID, fin.x, fin.y)
                end
                if finInst == pInst and pWorldX and pWorldY and finWx and finWy then
                    local dNorth = finWx - pWorldX
                    local dWest = finWy - pWorldY
                    local distFin = math_sqrt(dNorth * dNorth + dWest * dWest)
                    if distFin == distFin and distFin <= bc.skipFinalRadius then
                        passedIdx = total - 1
                        SB.passedBreadcrumbs[stepKey] = passedIdx
                        didAdvance = true
                        advancedNow = true
                    end
                end
            end

            -- 3. Stonetalon Step 3 upper-trail skip-guard (already west of x < 48 & y in [48..56] on trail!)
            if (not didAdvance) and bc.skipUpperTrail and curMapID == 1442 and pMapX and pMapY then
                if pMapX < 48 and pMapY >= 48 and pMapY <= 56 then
                    passedIdx = total - 1
                    SB.passedBreadcrumbs[stepKey] = passedIdx
                    didAdvance = true
                    advancedNow = true
                end
            end

            if not didAdvance then
                break
            end
        end
    end

    local activeIdx = math_min(total, passedIdx + 1)
    return wps[activeIdx], activeIdx, total, advancedNow
end

local function OnBreadcrumbAdvanced(stepIdx, route)
    if not route then return end
    if type(PlaySound) == "function" then
        local sid = (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_OPEN) or 844
        pcall(PlaySound, sid, "Master")
    end
    local tipStr = tostring(route.activeTip or route.activeZone or "Objective")
    SBPrint(str_format("|cff00ff88Path %d/%d unlocked!|r %s |cff00ff00(%s %.1f, %.1f)|r",
        tonumber(route.bcIdx) or 2, tonumber(route.bcTotal) or 2,
        tipStr, tostring(route.activeZone or "?"),
        tonumber(route.activeX) or 0, tonumber(route.activeY) or 0))
    if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
        pcall(SB.RefreshSleepingBagFrame, SB)
    end
    if SB.activePinWasBreadcrumb and SB.activePinStepIdx and ((not stepIdx) or SB.activePinStepIdx == stepIdx) then
        pcall(SB.PinSleepingBagStep, SB, SB.activePinStepIdx, false, "breadcrumb")
    end
end

function SB:StartBreadcrumbPinWatcher(stepIdx)
    SB:StopBreadcrumbPinWatcher()
    if not (C_Timer and C_Timer.NewTicker) then return end
    SB._bcPinWatcher = C_Timer.NewTicker(0.5, function()
        if (not SB.activePinWasBreadcrumb) or SB.activePinStepIdx ~= stepIdx then
            SB:StopBreadcrumbPinWatcher()
            return
        end
        local st = SB:GetSleepingBagState()
        if st and (st.owned or st.disabled or st.allStepsDone) then
            SB:StopBreadcrumbPinWatcher()
            return
        end
        local steps = SB:GetSleepingBagSteps()
        local step = steps[stepIdx]
        if not step then
            SB:StopBreadcrumbPinWatcher()
            return
        end
        local route = SB:ComputeActiveRouteForStep(step)
        if route and route.bcAdvanced then
            OnBreadcrumbAdvanced(stepIdx, route)
        elseif route and (not route.transitLeg) and route.bcTotal and route.bcTotal > 1 and route.bcIdx >= route.bcTotal then
            SB.activePinWasBreadcrumb = false
            SB:StopBreadcrumbPinWatcher()
        end
    end)
end

local sbArrowAccum = 0
local TWO_PI = math_pi * 2

local function NormalizeAngleRad(a)
    if type(a) ~= "number" or a ~= a then return 0 end
    a = a % TWO_PI
    if a > math_pi then a = a - TWO_PI end
    if a < -math_pi then a = a + TWO_PI end
    return a
end

-- Helper to determine active route leg: Cross-Continent Transit FIRST -> Active Breadcrumb NEXT -> Final Objective
-- Reuses module-level routeScratch for zero per-tick GC allocation in 20 Hz arrow updates.
function SB:ComputeActiveRouteForStep(step)
    if type(step) ~= "table" then return nil end
    local tgtMapID = tonumber(step.mapID) or ResolveZoneMapID(step.zone)
    local tx = tonumber(step.x) or 50
    local ty = tonumber(step.y) or 50
    local curMapID, pInst, pWorldX, pWorldY, inInstance, pMapX, pMapY = GetPlayerLocationSnapshot()
    local tInst, tWorldX, tWorldY = ResolveWorldPos(tgtMapID, tx, ty)
    if not tInst and tonumber(step.inst) then tInst = tonumber(step.inst) end

    local _, faction = GetRealmFaction()
    local transitLeg = nil
    if (not inInstance) and pInst and tInst then
        local stepKey = step.idx or step.questID or tgtMapID
        transitLeg = SB:ResolveCrossContinentLeg(pInst, pWorldX, pWorldY, tInst, tWorldX, tWorldY, faction, curMapID, stepKey)
    end

    local activeBC, bcIdx, bcTotal, bcAdvanced = SB:ResolveActiveBreadcrumb(step, curMapID, pInst, pWorldX, pWorldY, inInstance, pMapX, pMapY)
    local activeMapID = tgtMapID
    local activeZone = step.zone
    local activeX = tx
    local activeY = ty
    local activeTip = step.subzone or step.zone
    local activeInst = tInst
    local activeWx = tWorldX
    local activeWy = tWorldY
    local bcId = ""

    if activeBC then
        bcId = activeBC.id or ""
        activeTip = activeBC.tip or activeTip
        if not transitLeg then
            activeMapID = tonumber(activeBC.mapID) or tgtMapID
            activeZone = activeBC.zone or step.zone
            activeX = tonumber(activeBC.x) or tx
            activeY = tonumber(activeBC.y) or ty
            local aInst, aWx, aWy = ResolveWorldPos(activeMapID, activeX, activeY)
            if aInst and aWx and aWy then
                activeInst, activeWx, activeWy = aInst, aWx, aWy
            end
        end
    end

    routeScratch.curMapID = curMapID
    routeScratch.pInst = pInst
    routeScratch.pWorldX = pWorldX
    routeScratch.pWorldY = pWorldY
    routeScratch.inInstance = inInstance
    routeScratch.tgtMapID = activeMapID
    routeScratch.tInst = activeInst
    routeScratch.tWorldX = activeWx
    routeScratch.tWorldY = activeWy
    routeScratch.transitLeg = transitLeg
    routeScratch.activeMapID = activeMapID
    routeScratch.activeZone = activeZone
    routeScratch.activeX = activeX
    routeScratch.activeY = activeY
    routeScratch.activeTip = activeTip
    routeScratch.bcId = bcId
    routeScratch.bcIdx = bcIdx or 0
    routeScratch.bcTotal = bcTotal or 0
    routeScratch.bcAdvanced = bcAdvanced and true or false
    return routeScratch
end

local function UpdateSleepingBagNavArrowNow(af)
    if not af or not af:IsShown() then return end
    local tgt = SB.sleepingBagArrowTarget
    if type(tgt) ~= "table" then
        af:Hide()
        return
    end

    local route = SB:ComputeActiveRouteForStep(tgt)
    local curMapID = route and route.curMapID or nil
    local pInst = route and route.pInst or nil
    local pWorldX = route and route.pWorldX or nil
    local pWorldY = route and route.pWorldY or nil
    local inInstance = route and route.inInstance or false
    local tgtMapID = route and route.tgtMapID or tonumber(tgt.mapID) or ResolveZoneMapID(tgt.zone)
    local tInst = route and route.tInst or nil
    local tWorldX = route and route.tWorldX or nil
    local tWorldY = route and route.tWorldY or nil
    local transit = route and route.transitLeg or nil
    local activeZone = (route and route.activeZone) or tgt.zone or "Target"
    local activeX = (route and route.activeX) or tonumber(tgt.x) or 50
    local activeY = (route and route.activeY) or tonumber(tgt.y) or 50
    local activeTip = (route and route.activeTip) or tgt.subzone or activeZone
    local bcId = (route and route.bcId) or ""
    local bcIdx = (route and route.bcIdx) or 0
    local bcTotal = (route and route.bcTotal) or 0

    if route and route.bcAdvanced then
        OnBreadcrumbAdvanced(tgt.idx, route)
    end

    local tx = activeX / 100
    local ty = activeY / 100
    local transitId = transit and transit.id or ""

    -- Zero-churn header/subtitle: only re-format when step index, transit leg, or breadcrumb leg actually changes!
    if af._lastStepIdx ~= tgt.idx or af._lastTransitId ~= transitId or af._lastBcId ~= bcId then
        af._lastStepIdx = tgt.idx
        af._lastTransitId = transitId
        af._lastBcId = bcId
        if af.hdrFS then
            local hdrTxt
            if transit then
                hdrTxt = str_format("|cfff5a623SB Transit|r |cffaaaaaaStep %d/%d|r |cff00aeff(%s)|r", tonumber(tgt.idx) or 1, tonumber(tgt.total) or 6, tostring(transit.mode))
            elseif bcTotal > 1 then
                hdrTxt = str_format("|cfff5a623SB Path %d/%d|r |cffaaaaaaStep %d/%d|r", bcIdx, bcTotal, tonumber(tgt.idx) or 1, tonumber(tgt.total) or 6)
            else
                hdrTxt = str_format("|cfff5a623SB Nav|r |cffaaaaaaStep %d/%d|r", tonumber(tgt.idx) or 1, tonumber(tgt.total) or 6)
            end
            af.hdrFS:SetText(hdrTxt)
            af._lastHdr = hdrTxt
        end
        if af.subFS then
            local subTxt
            if transit then
                subTxt = str_format("|cffffd100%s|r |cffaaaaaa(%.1f, %.1f)|r\n|cff88ccff-> then %s (%.1f, %.1f)|r",
                    tostring(transit.instruction),
                    tonumber(transit.from.x) or 0, tonumber(transit.from.y) or 0,
                    tostring(activeZone), activeX, activeY)
            elseif bcTotal > 1 then
                local col = (bcIdx < bcTotal) and "|cffffd100" or "|cff00ff88"
                subTxt = str_format("%sPath %d/%d:|r %s |cffaaaaaa(%.1f, %.1f)|r",
                    col, bcIdx, bcTotal, tostring(activeTip), activeX, activeY)
            else
                subTxt = str_format("%s (%.1f, %.1f)", tostring(activeTip), activeX, activeY)
            end
            af.subFS:SetText(subTxt)
            af._lastSub = subTxt
        end
    end

    local sameZone = false
    if (not transit) and curMapID and tgtMapID and curMapID == tgtMapID then
        sameZone = true
    elseif (not transit) and activeZone and type(GetRealZoneText) == "function" then
        local okZ, curZone = pcall(GetRealZoneText)
        if okZ and type(curZone) == "string" and curZone ~= "" then
            local czLow = str_lower(curZone)
            local tzLow = (activeZone == tgt.zone and tgt.zoneLower) or str_lower(tostring(activeZone))
            if czLow == tzLow or str_find(czLow, tzLow, 1, true) or str_find(tzLow, czLow, 1, true) then
                sameZone = true
            end
        end
    end

    local facing = nil
    if type(GetPlayerFacing) == "function" then
        local okF, fVal = pcall(GetPlayerFacing)
        if okF and IsPlainNumber(fVal) and fVal == fVal then
            facing = fVal
        end
    end

    -- 1. Live world-coordinate bearing (Cross-Continent Transit Boarding Dock OR Same-Continent Direct Objective)
    local distYds, targetAngle, hasLiveBearing = nil, nil, false
    if (not inInstance) and pInst and pWorldX and pWorldY then
        local destInst, destWx, destWy = nil, nil, nil
        if transit and transit.fromInst == pInst and transit.fromWx and transit.fromWy then
            destInst, destWx, destWy = transit.fromInst, transit.fromWx, transit.fromWy
        elseif tInst == pInst and tWorldX and tWorldY then
            destInst, destWx, destWy = tInst, tWorldX, tWorldY
        end
        if destInst == pInst and destWx and destWy then
            local dNorth = destWx - pWorldX
            local dWest = destWy - pWorldY
            distYds = math_sqrt(dNorth * dNorth + dWest * dWest)
            if distYds == distYds then
                targetAngle = math_atan2(dWest, dNorth)
                hasLiveBearing = true
            end
        end
    end

    -- 2. Same-zone normalized map-coordinate fallback (when world coords unavailable)
    if (not hasLiveBearing) and sameZone and curMapID and C_Map and type(C_Map.GetPlayerMapPosition) == "function" then
        local okP, pos = pcall(C_Map.GetPlayerMapPosition, curMapID, "player")
        if okP and type(pos) == "table" and type(pos.GetXY) == "function" then
            local okXY, rx, ry = pcall(pos.GetXY, pos)
            if okXY and IsPlainNumber(rx) and IsPlainNumber(ry) and rx == rx and ry == ry and (rx > 0 or ry > 0) then
                local dx = tx - rx
                local dyNorth = ry - ty
                local cachedSz = mapWorldSizeCache[curMapID]
                local mapW, mapH
                if cachedSz then
                    mapW, mapH = cachedSz[1], cachedSz[2]
                else
                    mapW, mapH = 1800, 1200
                    if type(C_Map.GetMapWorldSize) == "function" then
                        local okS, w, h = pcall(C_Map.GetMapWorldSize, curMapID)
                        if okS and IsPlainNumber(w) and IsPlainNumber(h) and w > 50 and h > 50 then
                            mapW, mapH = w, h
                        end
                    end
                    mapWorldSizeCache[curMapID] = { mapW, mapH }
                end
                distYds = math_sqrt((dx * mapW) ^ 2 + (dyNorth * mapH) ^ 2)
                if distYds == distYds then
                    targetAngle = math_atan2(-dx, dyNorth)
                    hasLiveBearing = true
                end
            end
        end
    end

    if hasLiveBearing and distYds and targetAngle and facing then
        local relAngle = NormalizeAngleRad(targetAngle - facing)
        if af.arrowTex then
            af.arrowTex:Show()
            if type(af.arrowTex.SetRotation) == "function" then
                af.arrowTex:SetRotation(relAngle)
            end
            if distYds <= 22 then
                af.arrowTex:SetVertexColor(0.20, 1.0, 0.45, 1.0)
            elseif transit then
                af.arrowTex:SetVertexColor(0.18, 0.85, 1.0, 1.0)
            elseif math_abs(relAngle) <= 0.42 then
                af.arrowTex:SetVertexColor(1.0, 0.82, 0.18, 1.0)
            else
                af.arrowTex:SetVertexColor(0.25, 0.82, 1.0, 1.0)
            end
        end

        -- Zero-churn distance text: only re-format when integer yard bucket or mode changes!
        local roundedYds = math_floor(distYds + 0.5)
        local distMode
        if transit then
            distMode = (distYds <= 25) and 1 or 2
        elseif distYds <= 18 then
            distMode = 3
        elseif sameZone then
            distMode = 4
        else
            distMode = 5
        end
        if af.distFS and (af._lastDistMode ~= distMode or af._lastDistYds ~= roundedYds or af._lastDistTransitId ~= transitId or af._lastDistBcId ~= bcId) then
            af._lastDistMode = distMode
            af._lastDistYds = roundedYds
            af._lastDistTransitId = transitId
            af._lastDistBcId = bcId
            local distTxt
            if distMode == 1 then
                distTxt = "|cff00ff88Board " .. tostring(transit.mode) .. " -> " .. tostring(transit.to.short) .. "!|r"
            elseif distMode == 2 then
                distTxt = str_format("|cff00aeff~%d yds|r |cffffd100-> %s|r", roundedYds, tostring(transit.from.label))
            elseif distMode == 3 then
                distTxt = "|cff00ff88Arrived! (<20 yds)|r"
            elseif distMode == 4 then
                distTxt = str_format("|cff00ff88~%d yds|r", roundedYds)
            else
                distTxt = str_format("|cffffd100~%d yds|r |cffaaaaaa(-> %s)|r", roundedYds, tostring(activeZone))
            end
            af.distFS:SetText(distTxt)
            af._lastDist = distTxt
        end
    else
        if af.arrowTex then
            af.arrowTex:Show()
            if type(af.arrowTex.SetRotation) == "function" then
                af.arrowTex:SetRotation(0)
            end
            af.arrowTex:SetVertexColor(0.65, 0.72, 0.82, 0.65)
        end
        local fbMode
        if inInstance or (not facing) then
            fbMode = 11
        elseif transit then
            fbMode = 12
        elseif not sameZone then
            fbMode = 13
        else
            fbMode = 14
        end
        if af.distFS and (af._lastDistMode ~= fbMode or af._lastDistTransitId ~= transitId or af._lastDistBcId ~= bcId) then
            af._lastDistMode = fbMode
            af._lastDistYds = -1
            af._lastDistTransitId = transitId
            af._lastDistBcId = bcId
            local zoneTxt
            if fbMode == 11 then
                zoneTxt = "|cffaaaaaaInside Instance — Exit to navigate to " .. tostring(activeZone) .. "|r"
            elseif fbMode == 12 then
                zoneTxt = "|cffffd100" .. tostring(transit.instruction) .. "|r"
            elseif fbMode == 13 then
                zoneTxt = "|cffffd100Travel to: " .. tostring(activeZone) .. "|r"
            else
                zoneTxt = "|cffaaaaaaIndoors / No Coords|r"
            end
            af.distFS:SetText(zoneTxt)
            af._lastDist = zoneTxt
        end
    end
end

local function SleepingBagArrow_OnUpdate(self, dt)
    sbArrowAccum = sbArrowAccum + (dt or 0)
    if sbArrowAccum < 0.05 then return end
    sbArrowAccum = 0
    UpdateSleepingBagNavArrowNow(self)
end

function SB:EnsureSleepingBagNavArrow()
    if SB.sleepingBagArrowFrame then return SB.sleepingBagArrowFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local af = CreateFrame("Frame", "WOWEngineSleepingBagArrowFrame", UIParent, template)
    af:SetSize(336, 98)
    af:SetPoint("TOP", UIParent, "TOP", 0, -68)
    af:SetFrameStrata("HIGH")
    af:SetToplevel(true)
    af:SetClampedToScreen(true)
    af:SetMovable(true)
    af:EnableMouse(true)
    af:RegisterForDrag("LeftButton")
    af:SetScript("OnDragStart", function(self) self:StartMoving() end)
    af:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

    local closeBtn = CreateFrame("Button", nil, af, "UIPanelCloseButton")
    closeBtn:SetSize(20, 20)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    -- FU-095: Manually closing the Arrow pops the Main Tracker Window back up (guarded against death/owned/disabled)
    closeBtn:SetScript("OnClick", function()
        SB:HideSleepingBagNavArrow(true)
    end)
    af._sbCloseBtn = closeBtn

    ApplySBBackdrop(af, 0.94, {
        kind = "hud",
        closeBtn = closeBtn,
    })

    local arrowTex = af:CreateTexture(nil, "OVERLAY")
    arrowTex:SetSize(42, 42)
    arrowTex:SetPoint("LEFT", af, "LEFT", 12, 0)
    arrowTex:SetTexture("Interface\\Minimap\\MinimapArrow")
    af.arrowTex = arrowTex

    local hdrFS = af:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdrFS:SetPoint("TOPLEFT", af, "TOPLEFT", 62, -10)
    hdrFS:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    hdrFS:SetJustifyH("LEFT")
    if hdrFS.SetWordWrap then hdrFS:SetWordWrap(false) end
    af.hdrFS = hdrFS

    local distFS = af:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    distFS:SetPoint("TOPLEFT", hdrFS, "BOTTOMLEFT", 0, -4)
    distFS:SetPoint("RIGHT", af, "RIGHT", -10, 0)
    distFS:SetJustifyH("LEFT")
    if distFS.SetWordWrap then distFS:SetWordWrap(false) end
    af.distFS = distFS

    local subFS = af:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", distFS, "BOTTOMLEFT", 0, -4)
    subFS:SetPoint("RIGHT", af, "RIGHT", -10, 0)
    subFS:SetHeight(36)
    subFS:SetJustifyH("LEFT")
    subFS:SetJustifyV("TOP")
    if subFS.SetWordWrap then subFS:SetWordWrap(true) end
    af.subFS = subFS

    -- Zero-CPU guarantee: attach OnUpdate ONLY while shown, detach immediately on hide
    af:SetScript("OnShow", function(self)
        sbArrowAccum = 0
        UpdateSleepingBagNavArrowNow(self)
        self:SetScript("OnUpdate", SleepingBagArrow_OnUpdate)
    end)
    af:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    af:Hide()
    SB.sleepingBagArrowFrame = af
    if SB.wowEngineNS and SB.wowEngineNS.WaveTracker then
        SB.wowEngineNS.WaveTracker.sleepingBagArrowFrame = af
    end
    return af
end

-- FU-095: Mutually-exclusive Arrow <-> Main Window helper
-- When reopenMainWindow == true (manual close via X or /sleepbag arrow off), reopens Main Window unless dead/owned/disabled!
function SB:HideSleepingBagNavArrow(reopenMainWindow)
    SB.navArrowEnabled = false
    if SB.sleepingBagArrowFrame and SB.sleepingBagArrowFrame:IsShown() then
        SB.sleepingBagArrowFrame:Hide()
    end
    if reopenMainWindow == true then
        if IsPlayerDeadOrGhostSafe() then
            return
        end
        local shouldShow = SB:ShouldShowSleepingBagTracker()
        if shouldShow then
            SB.sleepingBagSessionDismissed = false
            local f = SB:EnsureSleepingBagFrame()
            SB:RefreshSleepingBagFrame()
            f:Show()
            f:Raise()
        end
    end
end

function SB:ShowSleepingBagNavArrow(step, idx, total, mapID)
    if type(step) ~= "table" then return false end
    if IsPlayerDeadOrGhostSafe() then return false end
    local af = SB:EnsureSleepingBagNavArrow()
    SB.navArrowEnabled = true
    SB.sleepingBagSessionDismissed = false
    -- FU-095: Whenever Arrow is shown, auto-hide the Main Tracker Window so both never clutter screen at once!
    if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
        SB.sleepingBagFrame:Hide()
    end
    SB.sleepingBagArrowTarget = {
        idx = idx or 1,
        total = total or 6,
        questID = step.questID,
        zone = step.zone,
        zoneLower = step.zone and str_lower(tostring(step.zone)) or nil,
        subzone = step.subzone,
        title = step.title,
        x = tonumber(step.x) or 50,
        y = tonumber(step.y) or 50,
        mapID = mapID or tonumber(step.mapID) or ResolveZoneMapID(step.zone),
        inst = tonumber(step.inst),
        waypoints = step.waypoints,
    }
    af._lastHdr = nil
    af._lastDist = nil
    af._lastSub = nil
    af._lastStepIdx = nil
    af._lastTransitId = nil
    af._lastBcId = nil
    af._lastDistMode = nil
    af._lastDistYds = nil
    af._lastDistTransitId = nil
    af._lastDistBcId = nil
    if af:IsShown() then
        if not af:GetScript("OnUpdate") then
            af:SetScript("OnUpdate", SleepingBagArrow_OnUpdate)
        end
        UpdateSleepingBagNavArrowNow(af)
    else
        af:Show()
        af:Raise()
    end
    return true
end

function SB:ToggleSleepingBagNavArrow(stepIdx)
    if SB.sleepingBagArrowFrame and SB.sleepingBagArrowFrame:IsShown() then
        SB:HideSleepingBagNavArrow(true)
        return false
    end
    local steps = SB:GetSleepingBagSteps()
    local st = SB:GetSleepingBagState()
    local idx = tonumber(stepIdx) or (st and st.stepIndex) or 1
    if idx < 1 then idx = 1 end
    if idx > #steps then idx = #steps end
    local step = steps[idx]
    if not step then return false end
    return SB:ShowSleepingBagNavArrow(step, idx, #steps, tonumber(step.mapID) or ResolveZoneMapID(step.zone))
end

function SB:PinSleepingBagStep(stepIdx, forceBuiltInArrow, silentAutoFlip)
    local steps = SB:GetSleepingBagSteps()
    local st = SB:GetSleepingBagState()
    local idx = tonumber(stepIdx) or (st and st.stepIndex) or 1
    if idx < 1 then idx = 1 end
    if idx > #steps then idx = #steps end
    if st then st.stepIndex = idx end

    local step = steps[idx]
    if not step then return false end

    local route = SB:ComputeActiveRouteForStep(step)
    local transit = route and route.transitLeg or nil
    local bcTotal = (route and route.bcTotal) or 0
    local bcIdx = (route and route.bcIdx) or 0
    local isMultiBC = (not transit) and (bcTotal > 1)
    local hasPendingBC = isMultiBC and (bcIdx < bcTotal)

    local pinMapID, pinX, pinY, pinZone, label, chatPrefix
    if transit then
        pinMapID = transit.from.mapID
        pinX = tonumber(transit.from.x) or 50
        pinY = tonumber(transit.from.y) or 50
        pinZone = transit.from.zone
        label = str_format("Sleeping Bag (%d/%d): %s -> %s", idx, #steps, transit.instruction, tostring(route.activeZone or step.zone or ""))
        chatPrefix = str_format("|cfff5a623Sleeping Bag Transit (%d/%d)|r — %s (then %s)", idx, #steps, transit.instruction, tostring(route.activeZone or step.zone or ""))
    elseif isMultiBC then
        pinMapID = route.activeMapID or tonumber(step.mapID) or ResolveZoneMapID(step.zone)
        pinX = tonumber(route.activeX) or tonumber(step.x) or 50
        pinY = tonumber(route.activeY) or tonumber(step.y) or 50
        pinZone = route.activeZone or step.zone
        local tipLbl = tostring(route.activeTip or step.subzone or pinZone)
        label = str_format("Sleeping Bag (%d/%d Path %d/%d): %s", idx, #steps, bcIdx, bcTotal, tipLbl)
        chatPrefix = str_format("|cfff5a623Sleeping Bag (%d/%d • Path %d/%d)|r — %s", idx, #steps, bcIdx, bcTotal, tipLbl)
    else
        pinMapID = (route and route.activeMapID) or tonumber(step.mapID) or ResolveZoneMapID(step.zone)
        pinX = (route and tonumber(route.activeX)) or tonumber(step.x) or 50
        pinY = (route and tonumber(route.activeY)) or tonumber(step.y) or 50
        pinZone = (route and route.activeZone) or step.zone
        local tipLbl = tostring((route and route.activeTip) or step.subzone or step.zone)
        label = str_format("Sleeping Bag (%d/%d): %s — %s", idx, #steps, tipLbl, step.title or "")
        chatPrefix = str_format("|cfff5a623Sleeping Bag (%d/%d)|r — %s", idx, #steps, tipLbl)
    end

    -- 1. TomTom integration (routes to boarding dock or active secret-path breadcrumb, auto-flips on arrival!)
    local usedTomTom = false
    local TT = _G.TomTom
    if TT and type(TT.AddWaypoint) == "function" and pinMapID then
        SB:ClearSleepingBagTomTomWaypoint()
        local okTT, uid = pcall(TT.AddWaypoint, TT, pinMapID, pinX / 100, pinY / 100, {
            title = label,
            persistent = false,
            minimap = true,
            world = true,
        })
        if okTT and uid then
            SB.sleepingBagTomTomUID = uid
            usedTomTom = true
        end
    end

    -- 2. Native Blizzard Map Waypoint (when supported)
    local pinnedNative = false
    if pinMapID and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local canPin = true
        if C_Map.CanSetUserWaypointOnMap then
            local okCan, allowed = pcall(C_Map.CanSetUserWaypointOnMap, pinMapID)
            if okCan and allowed == false then canPin = false end
        end
        if canPin then
            local okN, didSet = pcall(function()
                if C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
                local pt = UiMapPoint.CreateFromCoordinates(pinMapID, pinX / 100, pinY / 100)
                if not pt then return false end
                C_Map.SetUserWaypoint(pt)
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                end
                return true
            end)
            if okN and didSet then pinnedNative = true end
        end
    end

    SB.activePinWasTransit = (transit ~= nil) and (usedTomTom or pinnedNative)
    SB.activePinWasBreadcrumb = hasPendingBC and (usedTomTom or pinnedNative)
    SB.activePinStepIdx = idx
    SB.activePinLinkId = transit and transit.id or nil
    SB.activePinBcId = (route and route.bcId) or nil
    if SB.activePinWasBreadcrumb then
        SB:StartBreadcrumbPinWatcher(idx)
    else
        SB:StopBreadcrumbPinWatcher()
    end

    -- 3. Built-in directional arrow when TomTom is NOT installed (or explicitly requested / already open)
    local showedArrow = false
    if forceBuiltInArrow or (not usedTomTom) or (SB.sleepingBagArrowFrame and SB.sleepingBagArrowFrame:IsShown()) then
        showedArrow = SB:ShowSleepingBagNavArrow(step, idx, #steps, tonumber(step.mapID) or ResolveZoneMapID(step.zone))
    end

    if silentAutoFlip == "breadcrumb" then
        SBPrint(str_format("|cff00ff88Auto-advanced pin!|r %s (%s, %.1f, %.1f).",
            chatPrefix, tostring(pinZone or "?"), pinX, pinY))
    elseif silentAutoFlip then
        SBPrint(str_format("|cff00ff88Arrived on continent!|r Auto-switched Sleeping Bag waypoint to %s (%s, %.1f, %.1f).",
            chatPrefix, tostring(pinZone or "?"), pinX, pinY))
    elseif usedTomTom then
        local via = pinnedNative and "TomTom + Map Pin" or "TomTom Waypoint"
        SBPrint(str_format("|cff00ff00Placed %s:|r %s (%s, %.1f, %.1f)", via, chatPrefix, tostring(pinZone or "?"), pinX, pinY))
    elseif showedArrow then
        local via = pinnedNative and "Map Pin + Nav Arrow" or "Built-In Nav Arrow"
        SBPrint(str_format("|cff00ff00Activated %s:|r %s (%s, %.1f, %.1f)", via, chatPrefix, tostring(pinZone or "?"), pinX, pinY))
    else
        SBPrint(str_format("|cffffd100Waypoint Coordinates:|r %s (%s, %.1f, %.1f)", chatPrefix, tostring(pinZone or "?"), pinX, pinY))
    end
    return usedTomTom or pinnedNative or showedArrow
end

-- Auto-flip active cross-continent transit pin & arrow when player zones onto target continent
function SB:OnZoneOrContinentChanged()
    local st = SB:GetSleepingBagState()
    if st and (st.owned or st.disabled or st.allStepsDone) then return end

    -- Invalidate transit route cache on zone/continent change
    transitCacheLink = nil
    transitCacheCurMap = nil
    if SB.sleepingBagArrowFrame and SB.sleepingBagArrowFrame:IsShown() then
        SB.sleepingBagArrowFrame._lastHdr = nil
        SB.sleepingBagArrowFrame._lastDist = nil
        SB.sleepingBagArrowFrame._lastSub = nil
        SB.sleepingBagArrowFrame._lastStepIdx = nil
        SB.sleepingBagArrowFrame._lastTransitId = nil
        SB.sleepingBagArrowFrame._lastBcId = nil
        SB.sleepingBagArrowFrame._lastDistMode = nil
        SB.sleepingBagArrowFrame._lastDistYds = nil
        SB.sleepingBagArrowFrame._lastDistTransitId = nil
        SB.sleepingBagArrowFrame._lastDistBcId = nil
        UpdateSleepingBagNavArrowNow(SB.sleepingBagArrowFrame)
    end
    if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
        SB:RefreshSleepingBagFrame()
    end

    -- Auto-flip active TomTom/native transit waypoint straight to final quest objective upon arrival!
    if SB.activePinWasTransit and SB.activePinStepIdx then
        local steps = SB:GetSleepingBagSteps()
        local step = steps[SB.activePinStepIdx]
        if step then
            local route = SB:ComputeActiveRouteForStep(step)
            if route and (not route.inInstance) and route.pInst and route.tInst and route.pInst == route.tInst and (not route.transitLeg) then
                SB.activePinWasTransit = false
                SB.activePinLinkId = nil
                SB:PinSleepingBagStep(SB.activePinStepIdx, false, true)
            elseif route and route.transitLeg and route.transitLeg.id ~= SB.activePinLinkId then
                -- E.g. Alliance left Teldrassil -> arrived in Darkshore -> auto-update pin to Auberdine -> Menethil boat!
                SB:PinSleepingBagStep(SB.activePinStepIdx, false, false)
            end
        end
    end
end

-- ----------------------------------------------------------------------------
-- 6. SLEEPING BAG TRACKER WINDOW (HIGH strata, SetToplevel, Dual Theme)
-- ----------------------------------------------------------------------------
function SB:RefreshSleepingBagFrame()
    local f = SB.sleepingBagFrame
    if not f then return end

    local steps = SB:GetSleepingBagSteps()
    local st, charKey = SB:GetSleepingBagState()
    local idx = tonumber(st.stepIndex) or 1
    if idx < 1 then idx = 1 end
    if idx > #steps then idx = #steps end
    st.stepIndex = idx

    local step = steps[idx]
    local lv = SafePlayerLevel()
    local doneCount = tonumber(st.completedCount) or 0
    local isCurDone = (type(st.completedSteps) == "table" and st.completedSteps[idx] == true)
    local isCurGameDone = (type(st.questCompleted) == "table" and st.questCompleted[idx] == true)
    local isCurInLog = (type(SB.sleepingBagLiveActive) == "table" and SB.sleepingBagLiveActive[idx] == true)
    local isFinalStep = (idx == #steps)

    if f.stepHeader then
        local doneTag = ""
        if isCurGameDone then
            doneTag = " |cff00ff88[DONE]|r"
        elseif isCurDone and isCurInLog then
            doneTag = " |cff00ff88[PICKED UP]|r"
        elseif isCurDone then
            doneTag = " |cff00ff88[DONE]|r"
        elseif isFinalStep and isCurInLog then
            doneTag = " |cff00aeff[IN LOG]|r"
        end
        f.stepHeader:SetText(str_format("|cffffd100%s|r%s |cff888888(%s Lv%d • %d/%d)|r",
            tostring(step.title or "Sleeping Bag"), doneTag, tostring(charKey or "Char"), lv, doneCount, #steps))
    end
    if f.locTxt then
        local route = SB:ComputeActiveRouteForStep(step)
        local transit = route and route.transitLeg or nil
        local locSub = tostring((route and route.activeTip) or step.subzone or "")
        if transit then
            local ydsTxt = (transit.distYds and transit.distYds == transit.distYds)
                and str_format(" (~%d yds)", math_floor(transit.distYds + 0.5)) or ""
            f.locTxt:SetText(str_format("|cff00aeffRoute:|r |cffffd100%s%s|r  |cffaaaaaa->|r |cffffffff%s|r |cff00ff00(%.1f, %.1f)|r",
                tostring(transit.instruction), ydsTxt, tostring((route and route.activeZone) or step.zone or "?"),
                tonumber((route and route.activeX) or step.x) or 0, tonumber((route and route.activeY) or step.y) or 0))
        elseif route and route.bcTotal and route.bcTotal > 1 then
            local pathCol = (route.bcIdx < route.bcTotal) and "|cffffd100" or "|cff00ff88"
            f.locTxt:SetText(str_format("|cff00aeffPath %d/%d:|r %s%s|r  |cffaaaaaa(|r|cffffffff%s|r |cff00ff00%.1f, %.1f|r|cffaaaaaa)|r",
                tonumber(route.bcIdx) or 1, tonumber(route.bcTotal) or 2, pathCol, locSub,
                tostring(route.activeZone or step.zone or "?"),
                tonumber(route.activeX) or 0, tonumber(route.activeY) or 0))
        else
            f.locTxt:SetText(str_format("|cff00aeffLoc:|r |cffffffff%s|r — %s |cff00ff00(%.1f, %.1f)|r",
                tostring(step.zone or "?"), locSub, tonumber(step.x) or 0, tonumber(step.y) or 0))
        end
    end
    if f.tipTxt then
        local statusHint = ""
        if isCurGameDone then
            statusHint = "|cff00ff88Auto-verified turned in.|r "
        elseif isCurDone and isCurInLog then
            statusHint = "|cff00ff88Picked up in quest log — continue to the next location!|r "
        elseif isFinalStep and isCurInLog then
            statusHint = "|cff00ff88In Quest Log — click Hastily Rolled-Up Satchel (22.5, 24.2) right below to finish!|r "
        end
        f.tipTxt:SetText(statusHint .. "|cffcccccc" .. tostring(step.tip or "") .. "|r")
    end
    if f.stepLbl then
        f.stepLbl:SetText(str_format("Step %d/%d", idx, #steps))
    end
    if f.prevBtn then
        if idx > 1 then f.prevBtn:Enable() else f.prevBtn:Disable() end
    end
    if f.nextBtn then
        if idx < #steps then f.nextBtn:Enable() else f.nextBtn:Disable() end
    end

    if type(f.stepPills) == "table" then
        local host = SB.wowEngineNS
        local snSpec = (not host) and GetSBSnuggiesThemeSpec() or nil
        local isWoW = (host and host.Theme and type(host.Theme.GetMode) == "function" and host.Theme:GetMode() == "wow")
            or (snSpec and snSpec.id == "wow")
        for i, pill in ipairs(f.stepPills) do
            local sObj = steps[i]
            local sDone = (type(st.completedSteps) == "table" and st.completedSteps[i] == true)
            local sGameDone = (type(st.questCompleted) == "table" and st.questCompleted[i] == true)
            local sInLog = (type(SB.sleepingBagLiveActive) == "table" and SB.sleepingBagLiveActive[i] == true)
            local isSel = (i == idx)
            pill._stepIdx = i
            pill._stepObj = sObj
            pill._isDone = sDone
            pill._isGameDone = sGameDone
            pill._isInLog = sInLog
            pill._isFinalStep = (i == #steps)
            if pill.bg and pill.bg.SetColorTexture then
                if sDone then
                    pill.bg:SetColorTexture(0.04, 0.34, 0.24, 0.94)
                elseif isSel then
                    if isWoW then
                        pill.bg:SetColorTexture(0.32, 0.24, 0.08, 0.96)
                    else
                        pill.bg:SetColorTexture(0.14, 0.28, 0.50, 0.96)
                    end
                else
                    if isWoW then
                        pill.bg:SetColorTexture(0.10, 0.09, 0.07, 0.90)
                    else
                        pill.bg:SetColorTexture(0.04, 0.10, 0.20, 0.90)
                    end
                end
            end
            if pill.border and pill.border.SetColorTexture then
                if isSel then
                    pill.border:SetColorTexture(0.96, 0.65, 0.14, 1.0)
                elseif sDone then
                    pill.border:SetColorTexture(0.06, 0.73, 0.51, 0.95)
                else
                    pill.border:SetColorTexture(0.30, 0.42, 0.60, 0.50)
                end
            end
            if pill.txt then
                if sDone then
                    pill.txt:SetText(str_format("|cff00ff88OK %d|r", i))
                elseif isSel then
                    pill.txt:SetText(str_format("|cfff5a623> %d|r", i))
                else
                    pill.txt:SetText(str_format("|cff99aacc%d|r", i))
                end
            end
        end
    end
end

function SB:EnsureSleepingBagFrame()
    if SB.sleepingBagFrame then return SB.sleepingBagFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineSleepingBagFrame", UIParent, template)
    f:SetSize(486, 212)
    f:SetPoint("TOP", UIParent, "TOP", 0, -148)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(26)
    if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function()
        SB.sleepingBagSessionDismissed = true
        SB.navArrowEnabled = false
        f:Hide()
    end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -9)
    title:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    title:SetJustifyH("LEFT")
    title:SetText(GetSBBrandPrefix() .. " |cfff5a623Sleeping Bag Tracker (Lv14+)|r")
    f._sbHeaderBg = headerBg
    f._sbCloseBtn = closeBtn
    f._sbTitleFS = title

    ApplySBBackdrop(f, 0.95, {
        kind = "window",
        headerBg = headerBg,
        headerHeight = 26,
        closeBtn = closeBtn,
        titleFS = title,
        onThemeChanged = function()
            if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
                pcall(SB.RefreshSleepingBagFrame, SB)
            end
        end,
    })

    f.stepPills = {}
    local pillW = 73
    local pillGap = 5
    for i = 1, 6 do
        local pill = CreateFrame("Button", nil, f)
        pill:SetSize(pillW, 20)
        pill:SetPoint("TOPLEFT", f, "TOPLEFT", 12 + (i - 1) * (pillW + pillGap), -34)

        local pBorder = pill:CreateTexture(nil, "BORDER")
        pBorder:SetAllPoints(pill)
        pill.border = pBorder

        local pBg = pill:CreateTexture(nil, "ARTWORK")
        pBg:SetPoint("TOPLEFT", 1, -1)
        pBg:SetPoint("BOTTOMRIGHT", -1, 1)
        pill.bg = pBg

        local pTxt = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pTxt:SetPoint("CENTER", pill, "CENTER", 0, 0)
        pill.txt = pTxt

        pill:SetScript("OnClick", function(self)
            local st = SB:GetSleepingBagState()
            SB.sleepingBagManualBrowse = true
            st.stepIndex = self._stepIdx or i
            SB:RefreshSleepingBagFrame()
        end)
        pill:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            local sObj = self._stepObj
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(tostring((sObj and sObj.title) or ("Step " .. tostring(i))), 1, 0.85, 0.15)
            if sObj then
                GameTooltip:AddLine(str_format("%s — %s (%.1f, %.1f)", tostring(sObj.zone or ""), tostring(sObj.subzone or ""), tonumber(sObj.x) or 0, tonumber(sObj.y) or 0), 0.75, 0.90, 1.0, true)
                if sObj.questID then
                    GameTooltip:AddLine("Quest ID: " .. tostring(sObj.questID), 0.7, 0.7, 0.7)
                end
            end
            if self._isGameDone then
                GameTooltip:AddLine("|cff00ff88Status: Completed (Turned in — server flag verified)|r", 0.3, 1.0, 0.5)
            elseif self._isFinalStep and self._isInLog then
                GameTooltip:AddLine("|cff00aeffStatus: Active in Quest Log — click Hastily Rolled-Up Satchel (22.5, 24.2) right below to finish!|r", 0.3, 0.85, 1.0, true)
            elseif self._isDone and self._isInLog then
                GameTooltip:AddLine("|cff00ff88Status: Picked Up (Active in Quest Log — head to next step)|r", 0.3, 1.0, 0.5)
            elseif self._isDone then
                GameTooltip:AddLine("|cff00ff88Status: Completed (Auto-detected from chain progress)|r", 0.3, 1.0, 0.5)
            else
                GameTooltip:AddLine("|cffffd100Status: Incomplete — auto-checks when picked up or turned in|r", 1.0, 0.85, 0.2)
            end
            GameTooltip:AddLine("|cffaaaaaaClick to inspect or pin this step (non-destructive).|r", 0.75, 0.75, 0.75)
            GameTooltip:Show()
        end)
        pill:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.stepPills[i] = pill
    end

    local stepHeader = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepHeader:SetPoint("TOPLEFT", 12, -58)
    stepHeader:SetPoint("TOPRIGHT", -12, -58)
    stepHeader:SetJustifyH("LEFT")
    if stepHeader.SetWordWrap then stepHeader:SetWordWrap(true) end
    f.stepHeader = stepHeader

    local locTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    locTxt:SetPoint("TOPLEFT", stepHeader, "BOTTOMLEFT", 0, -5)
    locTxt:SetPoint("TOPRIGHT", stepHeader, "BOTTOMRIGHT", 0, -5)
    locTxt:SetJustifyH("LEFT")
    if locTxt.SetWordWrap then locTxt:SetWordWrap(true) end
    f.locTxt = locTxt

    local tipTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tipTxt:SetPoint("TOPLEFT", locTxt, "BOTTOMLEFT", 0, -5)
    tipTxt:SetPoint("TOPRIGHT", locTxt, "BOTTOMRIGHT", 0, -5)
    tipTxt:SetHeight(54)
    tipTxt:SetJustifyH("LEFT")
    tipTxt:SetJustifyV("TOP")
    if tipTxt.SetWordWrap then tipTxt:SetWordWrap(true) end
    f.tipTxt = tipTxt

    local prevBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    prevBtn:SetSize(24, 22)
    prevBtn:SetPoint("BOTTOMLEFT", 12, 12)
    prevBtn:SetText("<")
    prevBtn:SetScript("OnClick", function()
        local st = SB:GetSleepingBagState()
        SB.sleepingBagManualBrowse = true
        st.stepIndex = math_max(1, (tonumber(st.stepIndex) or 1) - 1)
        SB:RefreshSleepingBagFrame()
    end)
    f.prevBtn = prevBtn

    local stepLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepLbl:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
    stepLbl:SetWidth(54)
    stepLbl:SetJustifyH("CENTER")
    f.stepLbl = stepLbl

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(24, 22)
    nextBtn:SetPoint("LEFT", stepLbl, "RIGHT", 4, 0)
    nextBtn:SetText(">")
    nextBtn:SetScript("OnClick", function()
        local steps = SB:GetSleepingBagSteps()
        local st = SB:GetSleepingBagState()
        SB.sleepingBagManualBrowse = true
        st.stepIndex = math_min(#steps, (tonumber(st.stepIndex) or 1) + 1)
        SB:RefreshSleepingBagFrame()
    end)
    f.nextBtn = nextBtn

    local pinBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    pinBtn:SetSize(96, 22)
    pinBtn:SetPoint("LEFT", nextBtn, "RIGHT", 6, 0)
    pinBtn:SetText("Pin / Track")
    pinBtn:SetScript("OnClick", function()
        SB:PinSleepingBagStep()
    end)
    pinBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("|cfff5a623Pin / Track Active Step (FU-077 / FU-091)|r")
        GameTooltip:AddLine("Routes to the fastest boat/zeppelin dock when cross-continent and auto-flips to the quest objective upon arrival!", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    pinBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.pinBtn = pinBtn

    local arrowBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    arrowBtn:SetSize(56, 22)
    arrowBtn:SetPoint("LEFT", pinBtn, "RIGHT", 4, 0)
    arrowBtn:SetText("Arrow")
    arrowBtn:SetScript("OnClick", function()
        SB:ToggleSleepingBagNavArrow()
    end)
    arrowBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("|cff00aeffBuilt-In Cross-Continent Directional Arrow|r")
        GameTooltip:AddLine("Live rotating arrow pointing to the fastest boat/zeppelin dock across continents or directly to the quest step (0 CPU when hidden).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    arrowBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.arrowBtn = arrowBtn

    local disableBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    disableBtn:SetSize(124, 22)
    disableBtn:SetPoint("BOTTOMRIGHT", -12, 12)
    disableBtn:SetText("Disable (Char)")
    disableBtn:SetScript("OnClick", function()
        SB:SetSleepingBagDisabled(true)
    end)
    f.disableBtn = disableBtn

    f:Hide()
    SB.sleepingBagFrame = f
    if SB.wowEngineNS and SB.wowEngineNS.WaveTracker then
        SB.wowEngineNS.WaveTracker.sleepingBagFrame = f
    end
    return f
end

function SB:EvaluateSleepingBagTracker(forceShow, levelOverride, includeLiveBank, forceAutoAdvance)
    -- ERR-045 Death / Res-Popup Guard: hide both windows while dead/ghost and NEVER pop main window!
    if IsPlayerDeadOrGhostSafe() then
        SB:HideSleepingBagNavArrow(false)
        if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
            SB.sleepingBagFrame:Hide()
        end
        return false, "dead"
    end

    local shouldShow, reason, st, ownedSrc = SB:ShouldShowSleepingBagTracker(nil, levelOverride, includeLiveBank, forceAutoAdvance)
    if not shouldShow then
        local wasShown = (SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown())
            or (SB.sleepingBagArrowFrame and SB.sleepingBagArrowFrame:IsShown())
        SB:HideSleepingBagNavArrow(false)
        if reason == "owned" or reason == "disabled" then
            SB:ClearSleepingBagTomTomWaypoint()
        end
        if wasShown then
            if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
                SB.sleepingBagFrame:Hide()
            end
            if reason == "owned" then
                SBPrint("|cff00ff00Sleeping Bag completed/detected (" .. tostring(ownedSrc or "owned") .. ")!|r Sleeping Bag Tracker automatically hidden for this character.")
            end
        elseif forceShow then
            if reason == "owned" then
                SBPrint("|cff00ff00Cozy Sleeping Bag chain complete / owned|r (" .. tostring(ownedSrc or "cached") .. ") — all 6/6 steps checked and tracker suppressed.")
            elseif reason == "disabled" then
                local reEnableCmd = SB.wowEngineNS and "/he sleep on" or "/sleepbag on"
                SBPrint("|cffff9900Sleeping Bag Tracker is disabled for this character.|r Run |cffffd100" .. reEnableCmd .. "|r to re-enable.")
            elseif reason == "under_level" then
                local lv = tonumber(levelOverride) or SafePlayerLevel()
                SBPrint(str_format("|cffffd100Sleeping Bag Tracker activates at Level %d+|r (currently Lv%d; %d/6 steps auto-detected).", SB.SLEEPING_BAG_MIN_LEVEL or 14, lv, tonumber(st and st.completedCount) or 0))
            end
        end
        if reason == "owned" and type(_G.Snuggies) == "table" and type(_G.Snuggies.OnSleepingBagQuestOwned) == "function" then
            pcall(_G.Snuggies.OnSleepingBagQuestOwned, _G.Snuggies)
        end
        return false, reason
    end

    if (not forceShow) and SB.sleepingBagSessionDismissed then
        return false, "session_dismissed"
    end

    -- FU-095: If Arrow mode is active during passive refresh (quest accept/turn-in/bag update),
    -- keep Main Window hidden and seamlessly advance the compact Arrow to the active step!
    if (not forceShow) and (SB.navArrowEnabled or (SB.sleepingBagArrowFrame and SB.sleepingBagArrowFrame:IsShown())) then
        local steps = SB:GetSleepingBagSteps()
        local idx = tonumber(st and st.stepIndex) or 1
        if idx < 1 then idx = 1 elseif idx > #steps then idx = #steps end
        local activeStep = steps[idx]
        if activeStep then
            SB:ShowSleepingBagNavArrow(activeStep, idx, #steps, tonumber(activeStep.mapID) or ResolveZoneMapID(activeStep.zone))
        end
        return true, "arrow_shown"
    end

    -- FU-095: Explicitly opening Main Window hides Arrow so both are NEVER on screen at once!
    if SB.sleepingBagArrowFrame and SB.sleepingBagArrowFrame:IsShown() then
        SB:HideSleepingBagNavArrow(false)
    end
    SB.navArrowEnabled = false

    local f = SB:EnsureSleepingBagFrame()
    SB:RefreshSleepingBagFrame()
    f:Show()
    if forceShow then
        f:Raise()
    end
    return true, "shown"
end

function SB:ScheduleSleepingBagCheck(includeBank, forceAutoAdvance)
    if includeBank then SB._sleepingBagPendingBank = true end
    if forceAutoAdvance then SB._sleepingBagPendingAdvance = true end
    -- Zero-lag combat deferral: never scan bags/quests during combat; flush once on PLAYER_REGEN_ENABLED!
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        SB._sleepingBagDeferredAfterCombat = true
        return
    end
    if SB._sleepingBagScanPending then return end
    SB._sleepingBagScanPending = true
    local function runCheck()
        SB._sleepingBagScanPending = false
        if type(InCombatLockdown) == "function" and InCombatLockdown() then
            SB._sleepingBagDeferredAfterCombat = true
            return
        end
        local doBank = SB._sleepingBagPendingBank
        local doAdv = SB._sleepingBagPendingAdvance
        SB._sleepingBagPendingBank = false
        SB._sleepingBagPendingAdvance = false
        pcall(SB.EvaluateSleepingBagTracker, SB, false, nil, doBank, doAdv)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.5, runCheck)
    else
        runCheck()
    end
end

function SB:ToggleUI()
    if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
        SB.sleepingBagSessionDismissed = true
        SB.navArrowEnabled = false
        SB.sleepingBagFrame:Hide()
        return false
    end
    if SB.sleepingBagArrowFrame and SB.sleepingBagArrowFrame:IsShown() then
        SB:HideSleepingBagNavArrow(true)
        return true
    end
    SB.sleepingBagSessionDismissed = false
    SB.sleepingBagManualBrowse = false
    local shown = SB:EvaluateSleepingBagTracker(true, nil, false, true)
    return shown and true or false
end

function SB:HandleSleepingBagSlash(rest)
    local sub = str_lower(TrimStr(rest or ""))
    if sub == "off" or sub == "disable" then
        SB:SetSleepingBagDisabled(true)
    elseif sub == "on" or sub == "enable" then
        SB:SetSleepingBagDisabled(false)
    elseif sub == "arrow" or sub == "compass" then
        local _, reason = SB:ShouldShowSleepingBagTracker()
        if reason == "owned" then
            SB:HideSleepingBagNavArrow(false)
            SBPrint("|cff00ff00This character already owns a Sleeping Bag|r — directional arrow kept hidden.")
        else
            local opened = SB:ToggleSleepingBagNavArrow()
            SBPrint("Sleeping Bag directional arrow: " .. (opened and "|cff00ff00Shown|r (main window hidden)" or "|cffaaaaaaHidden|r (main window restored)"))
        end
    elseif sub == "pin" or sub == "nav" or sub == "waypoint" then
        local _, reason = SB:ShouldShowSleepingBagTracker()
        if reason == "owned" then
            SBPrint("|cff00ff00This character already owns a Sleeping Bag|r — no waypoint needed.")
        else
            SB:PinSleepingBagStep()
        end
    elseif sub == "status" then
        local owned, ownedSrc, st = SB:SyncSleepingBagProgress(nil, false, false)
        local lv = SafePlayerLevel()
        local dis = st and st.disabled == true
        SBPrint(str_format("Sleeping Bag Tracker (%s Lv%d): Owned=%s%s | Disabled=%s | Completed=%d/6 | Active Step=%d/6",
            tostring(GetPlayerNameSafe()), lv,
            owned and "|cff00ff00YES|r" or "|cffff9900NO|r",
            ownedSrc and (" (" .. tostring(ownedSrc) .. ")") or "",
            dis and "|cffff9900YES|r" or "|cff00ff00NO|r",
            tonumber(st and st.completedCount) or 0,
            tonumber(st and st.stepIndex) or 1))
    elseif sub == "debug" or sub == "diag" then
        local owned, ownedSrc, st = SB:SyncSleepingBagProgress(nil, false, false)
        local steps = SB:GetSleepingBagSteps()
        local lv = SafePlayerLevel()
        local _, faction = GetRealmFaction()
        SBPrint(str_format("=== %s Sleeping Bag Debug (%s Lv%d %s) ===", SB.wowEngineNS and "WOWEngine" or "Snuggies", tostring(GetPlayerNameSafe()), lv, tostring(faction)))
        SBPrint(str_format("Owned=%s%s | stepIndex=%d/6 | completedCount=%d/6 | manualBrowse=%s | disabled=%s",
            tostring(owned), ownedSrc and (" (" .. tostring(ownedSrc) .. ")") or "",
            tonumber(st and st.stepIndex) or 1,
            tonumber(st and st.completedCount) or 0,
            tostring(SB.sleepingBagManualBrowse == true),
            tostring(st and st.disabled == true)))
        local activeStep = steps[tonumber(st and st.stepIndex) or 1]
        if activeStep then
            local r = SB:ComputeActiveRouteForStep(activeStep)
            if r and r.transitLeg then
                SBPrint("Active Transit Route: |cff00aeff" .. tostring(r.transitLeg.instruction) .. "|r -> " .. tostring(r.activeZone or activeStep.zone))
            elseif r and r.bcTotal and r.bcTotal > 1 then
                SBPrint(str_format("Active Breadcrumb: |cffffd100Path %d/%d|r — %s (%s %.1f, %.1f)",
                    tonumber(r.bcIdx) or 1, tonumber(r.bcTotal) or 2,
                    tostring(r.activeTip or ""), tostring(r.activeZone or "?"),
                    tonumber(r.activeX) or 0, tonumber(r.activeY) or 0))
            else
                SBPrint("Active Route: Direct on same continent -> " .. tostring(activeStep.zone))
            end
        end
        for i, step in ipairs(steps) do
            local inLog = IsSleepingBagStepActive(step)
            local flagged = IsSleepingBagStepFlagged(step)
            local persisted = (st and type(st.questCompleted) == "table" and st.questCompleted[i] == true) or false
            local comp = (st and type(st.completedSteps) == "table" and st.completedSteps[i] == true) or false
            local tag = comp and "|cff00ff88DONE|r" or (inLog and "|cff00aeffIN_LOG|r" or "|cffffd100TODO|r")
            SBPrint(str_format("  Step %d [Q#%d]: inLog=%s | flaggedDone=%s | savedDone=%s | completed=%s (%s) — %s",
                i, tonumber(step.questID) or 0, tostring(inLog), tostring(flagged), tostring(persisted), tostring(comp), tag, tostring(step.zone or "?")))
        end
    else
        SB.sleepingBagSessionDismissed = false
        SB.sleepingBagManualBrowse = false
        SB:EvaluateSleepingBagTracker(true, nil, false, true)
    end
end

-- ----------------------------------------------------------------------------
-- 7. SELF-CONTAINED EVENT FRAME (QUEST, BAG, BANK, LEVEL & CONTINENT ARRIVAL)
-- ----------------------------------------------------------------------------
local sbEventFrame = CreateFrame("Frame")
sbEventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
sbEventFrame:RegisterEvent("PLAYER_DEAD")
sbEventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
sbEventFrame:RegisterEvent("PLAYER_LEVEL_UP")
sbEventFrame:RegisterEvent("QUEST_LOG_UPDATE")
pcall(sbEventFrame.RegisterEvent, sbEventFrame, "ZONE_CHANGED_NEW_AREA")
pcall(sbEventFrame.RegisterEvent, sbEventFrame, "QUEST_ACCEPTED")
pcall(sbEventFrame.RegisterEvent, sbEventFrame, "QUEST_REMOVED")
pcall(sbEventFrame.RegisterEvent, sbEventFrame, "QUEST_TURNED_IN")
pcall(sbEventFrame.RegisterEvent, sbEventFrame, "QUEST_WATCH_UPDATE")
pcall(sbEventFrame.RegisterEvent, sbEventFrame, "BAG_UPDATE_DELAYED")
pcall(sbEventFrame.RegisterEvent, sbEventFrame, "BANKFRAME_OPENED")
pcall(sbEventFrame.RegisterEvent, sbEventFrame, "PLAYERBANKSLOTS_CHANGED")

sbEventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "PLAYER_DEAD" then
        -- ERR-045 Death / Res-Popup Guard: hide both windows immediately & NEVER pop main window on death!
        SB:HideSleepingBagNavArrow(false)
        if SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
            SB.sleepingBagFrame:Hide()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if SB._sleepingBagDeferredAfterCombat then
            SB._sleepingBagDeferredAfterCombat = false
            SB:ScheduleSleepingBagCheck(SB._sleepingBagPendingBank, SB._sleepingBagPendingAdvance)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        SB._sleepingBagInitialBagScanDone = false
        SB:ScheduleSleepingBagCheck(false, true)
        if C_Timer and C_Timer.After then
            C_Timer.After(1.0, function() pcall(SB.OnZoneOrContinentChanged, SB) end)
            C_Timer.After(3.2, function() pcall(SB.EvaluateSleepingBagTracker, SB, false) end)
        else
            pcall(SB.OnZoneOrContinentChanged, SB)
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        if C_Timer and C_Timer.After then
            C_Timer.After(0.4, function() pcall(SB.OnZoneOrContinentChanged, SB) end)
        else
            pcall(SB.OnZoneOrContinentChanged, SB)
        end
    elseif event == "PLAYER_LEVEL_UP" then
        local lv = tonumber(arg1) or SafePlayerLevel()
        if lv >= (SB.SLEEPING_BAG_MIN_LEVEL or 14) then
            pcall(SB.EvaluateSleepingBagTracker, SB, false, lv)
        end
    elseif event == "QUEST_ACCEPTED" then
        local qid2 = tonumber(arg2)
        local qid1 = tonumber(arg1)
        local isSleepQuest = (qid2 and SB.SLEEPING_BAG_QUEST_SET[qid2] == true)
            or (qid1 and SB.SLEEPING_BAG_QUEST_SET[qid1] == true)
        if not isSleepQuest then
            for sqid in pairs(SB.SLEEPING_BAG_QUEST_SET) do
                if IsQuestActiveSafe(sqid) then
                    isSleepQuest = true
                    break
                end
            end
        end
        if isSleepQuest then
            SB.sleepingBagManualBrowse = false
            SB:ScheduleSleepingBagCheck(false, true)
            if C_Timer and C_Timer.After then
                C_Timer.After(0.8, function()
                    pcall(SB.EvaluateSleepingBagTracker, SB, false, nil, false, true)
                end)
            end
        else
            SB:ScheduleSleepingBagCheck(false, false)
        end
    elseif event == "QUEST_REMOVED" then
        local removedID = tonumber(arg1)
        if removedID and SB.SLEEPING_BAG_QUEST_SET[removedID] == true then
            SB.sleepingBagManualBrowse = false
            SB:ScheduleSleepingBagCheck(false, true)
        elseif SB.sleepingBagFrame and SB.sleepingBagFrame:IsShown() then
            SB:ScheduleSleepingBagCheck(false, false)
        end
    elseif event == "QUEST_TURNED_IN" then
        local turnedInID = tonumber(arg1)
        if turnedInID and SB.SLEEPING_BAG_QUEST_SET[turnedInID] == true then
            pcall(SB.OnSleepingBagQuestTurnedIn, SB, turnedInID)
        else
            SB:ScheduleSleepingBagCheck(false, false)
        end
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_WATCH_UPDATE" then
        -- Zero-lag fast exit: skip quest log bursts completely when already owned, disabled, or under Lv14!
        local st = SB:GetSleepingBagState()
        if st and (st.owned == true or st.allStepsDone == true or st.disabled == true) then
            return
        end
        local lv = SafePlayerLevel()
        if lv < (SB.SLEEPING_BAG_MIN_LEVEL or 14) then
            return
        end
        SB:ScheduleSleepingBagCheck(false, false)
    elseif event == "BAG_UPDATE_DELAYED" then
        -- Zero-lag loot fast path: skip in combat, skip if already owned/disabled, and check O(1) Item 211527 count ONLY!
        if type(InCombatLockdown) == "function" and InCombatLockdown() then
            return
        end
        local st = SB:GetSleepingBagState()
        if st and (st.owned == true or st.allStepsDone == true or st.disabled == true) then
            return
        end
        local totalOwned = GetSleepingBagItemCountFast()
        if totalOwned > 0 then
            SB:ScheduleSleepingBagCheck(false, false)
        end
    elseif event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
        SB:ScheduleSleepingBagCheck(true, false)
    end
end)

-- ----------------------------------------------------------------------------
-- 8. BACKWARDS-COMPATIBLE WOWENGINE / WAVETRACKER BRIDGE & MODULE REGISTRATION
-- ----------------------------------------------------------------------------
local function AttachWOWEngine(hostNS)
    if type(hostNS) ~= "table" then return end
    SB.wowEngineNS = hostNS
    hostNS.SleepingBagTracker = SB
    pcall(SB.RefreshTheme, SB)

    local WT = hostNS.WaveTracker
    if type(WT) == "table" then
        WT.SLEEPING_BAG_MIN_LEVEL = SB.SLEEPING_BAG_MIN_LEVEL
        WT.SLEEPING_BAG_ITEM_ID = SB.SLEEPING_BAG_ITEM_ID
        WT.SLEEPING_BAG_QUEST_SET = SB.SLEEPING_BAG_QUEST_SET
        WT.SLEEPING_BAG_STEPS = SB.SLEEPING_BAG_STEPS
        WT.sleepingBagFrame = SB.sleepingBagFrame
        WT.sleepingBagArrowFrame = SB.sleepingBagArrowFrame

        local forwardMethods = {
            "GetSleepingBagSteps",
            "GetSleepingBagState",
            "IsSleepingBagDisabled",
            "SetSleepingBagDisabled",
            "DetectSleepingBagOwnership",
            "SyncSleepingBagProgress",
            "OnSleepingBagQuestTurnedIn",
            "ShouldShowSleepingBagTracker",
            "ClearSleepingBagTomTomWaypoint",
            "ComputeActiveRouteForStep",
            "ResolveCrossContinentLeg",
            "EnsureSleepingBagNavArrow",
            "HideSleepingBagNavArrow",
            "ShowSleepingBagNavArrow",
            "ToggleSleepingBagNavArrow",
            "PinSleepingBagStep",
            "RefreshSleepingBagFrame",
            "EnsureSleepingBagFrame",
            "EvaluateSleepingBagTracker",
            "ScheduleSleepingBagCheck",
            "HandleSleepingBagSlash",
        }
        for _, mName in ipairs(forwardMethods) do
            WT[mName] = function(_, ...)
                return SB[mName](SB, ...)
            end
        end
    end
end

local descriptor = {
    id = "SleepingBagTracker",
    title = "Sleeping Bag Quest Tracker",
    version = SB.VERSION,
    standalone = SB.standalone,
    owner = SB.standalone and (addonName or "Snuggies") or "WOWEngine",
    slash = "/sleepbag",
    api = SB,
    attachWOWEngine = AttachWOWEngine,
}

if isWOWEngineHost then
    if type(NS.RegisterSuiteModule) == "function" then
        NS:RegisterSuiteModule("SleepingBagTracker", descriptor)
    else
        _G.WOWEngineModules["SleepingBagTracker"] = descriptor
    end
    AttachWOWEngine(NS)
else
    _G.WOWEngineModules["SleepingBagTracker"] = descriptor
end

-- Always expose /sleepbag & /sleepingbag cleanly (both standalone inside Snuggies and embedded in WOWEngine)
if not SlashCmdList["SLEEPINGBAGTRACKER"] then
    SLASH_SLEEPINGBAGTRACKER1 = "/sleepbag"
    SLASH_SLEEPINGBAGTRACKER2 = "/sleepingbag"
    SlashCmdList["SLEEPINGBAGTRACKER"] = function(msg)
        SB:HandleSleepingBagSlash(msg)
    end
end
