local addonName, NS = ...
NS.MapPins = {}
local MP = NS.MapPins
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

MP.initialized = false
MP.entries = {}
MP.entriesByKey = {}
MP.entriesByNpcID = {}
MP.entriesByName = {}
MP.analysisCache = {}
MP.inRangeNow = {}
MP.rangeAlertCooldowns = {}
MP.mutedKeys = {}
MP.worldPinPool = {}
MP.minimapPinPool = {}
MP.worldProvider = nil
MP.worldToggleBtn = nil
MP.controlFrame = nil
MP.trainerAlertFrame = nil
MP.rangeTickerFrame = nil
MP.minimapUpdateFrame = nil
MP.RANGE_ALERT_COOLDOWN = 120

-- Comprehensive zone mapID table for World of Warcraft: Forever (1.60.1 / Interface 16001)
MP.ZONE_MAP_IDS = {
    ["orgrimmar"]                 = { retail = 85,  classic = 1454, isCity = true },
    ["thunder bluff"]             = { retail = 88,  classic = 1456, isCity = true },
    ["undercity"]                 = { retail = 90,  classic = 1458, isCity = true },
    ["silvermoon city"]           = { retail = 110, classic = 1954, isCity = true },
    ["stormwind"]                 = { retail = 84,  classic = 1453, isCity = true },
    ["stormwind city"]            = { retail = 84,  classic = 1453, isCity = true },
    ["ironforge"]                 = { retail = 87,  classic = 1455, isCity = true },
    ["darnassus"]                 = { retail = 89,  classic = 1457, isCity = true },
    ["exodar"]                    = { retail = 103, classic = 1947, isCity = true },
    ["the exodar"]                = { retail = 103, classic = 1947, isCity = true },
    ["arathi highlands"]          = { retail = 14,  classic = 1417, isCity = false },
    ["dustwallow marsh"]          = { retail = 70,  classic = 1445, isCity = false },
    ["desolace"]                  = { retail = 66,  classic = 1443, isCity = false },
    ["eastern plaguelands"]       = { retail = 23,  classic = 1423, isCity = false },
    ["un'goro crater"]            = { retail = 78,  classic = 1449, isCity = false },
    ["stonetalon"]                = { retail = 65,  classic = 1442, isCity = false },
    ["stonetalon mountains"]      = { retail = 65,  classic = 1442, isCity = false },
    ["ashenvale"]                 = { retail = 63,  classic = 1440, isCity = false },
    ["hillsbrad foothills"]       = { retail = 25,  classic = 1424, isCity = false },
    ["loch modan"]                = { retail = 48,  classic = 1432, isCity = false },
    ["moonglade"]                 = { retail = 80,  classic = 1450, isCity = false },
    ["silithus"]                  = { retail = 81,  classic = 1451, isCity = false },
    ["winterspring"]              = { retail = 83,  classic = 1452, isCity = false },
    ["stranglethorn"]             = { retail = 210, classic = 1434, isCity = false },
    ["stranglethorn vale"]        = { retail = 210, classic = 1434, isCity = false },
    ["the cape of stranglethorn"] = { retail = 210, classic = 1434, isCity = false },
    ["swamp of sorrows"]          = { retail = 51,  classic = 1435, isCity = false },
    ["feralas"]                   = { retail = 69,  classic = 1444, isCity = false },
    ["tanaris"]                   = { retail = 71,  classic = 1446, isCity = false },
    ["hinterlands"]               = { retail = 26,  classic = 1425, isCity = false },
    ["the hinterlands"]           = { retail = 26,  classic = 1425, isCity = false },
    ["the barrens"]               = { retail = 10,  classic = 1413, isCity = false },
    ["northern barrens"]          = { retail = 10,  classic = 1413, isCity = false },
    ["thousand needles"]          = { retail = 64,  classic = 1441, isCity = false },
    ["felwood"]                   = { retail = 77,  classic = 1448, isCity = false },
    ["blackrock depths"]          = { retail = 242, classic = 1428, isCity = false },
    ["redridge mountains"]        = { retail = 49,  classic = 1433, isCity = false },
    ["tirisfal glades"]           = { retail = 18,  classic = 1420, isCity = false },
    ["durotar"]                   = { retail = 1,   classic = 1411, isCity = false },
    ["mulgore"]                   = { retail = 7,   classic = 1412, isCity = false },
    ["elwynn forest"]             = { retail = 37,  classic = 1429, isCity = false },
    ["dun morogh"]                = { retail = 27,  classic = 1426, isCity = false },
    ["teldrassil"]                = { retail = 57,  classic = 1438, isCity = false },
    ["silverpine forest"]         = { retail = 21,  classic = 1421, isCity = false },
    ["westfall"]                  = { retail = 52,  classic = 1436, isCity = false },
    ["duskwood"]                  = { retail = 47,  classic = 1431, isCity = false },
    ["wetlands"]                  = { retail = 56,  classic = 1437, isCity = false },
    ["searing gorge"]             = { retail = 32,  classic = 1427, isCity = false },
    ["badlands"]                  = { retail = 15,  classic = 1418, isCity = false },
    ["azshara"]                   = { retail = 76,  classic = 1447, isCity = false },
    ["burning steppes"]           = { retail = 36,  classic = 1428, isCity = false },
    ["mount hyjal"]               = { retail = 198,  classic = 198,  isCity = false },
    ["zephras isle"]              = { retail = 2521, classic = 2521, isCity = false },
    ["riverglades"]               = { retail = 2548, classic = 2548, isCity = false },
    ["shen'dar village"]          = { retail = 2521, classic = 2521, isCity = false },
    ["shen'dralas"]               = { retail = nil,  classic = nil,  isCity = false },
}

-- Exact Blizzard / HereBeDragons minimap RADIUS in yards (diameter / 2); used ONLY as fallback if C_Minimap.GetViewRadius() is unavailable
local MINIMAP_RADIUS_OUTDOOR = { [0] = 233.333333, [1] = 200.0, [2] = 166.666667, [3] = 133.333333, [4] = 100.0, [5] = 66.666667 }
local MINIMAP_RADIUS_INDOOR  = { [0] = 150.0,      [1] = 120.0, [2] = 90.0,       [3] = 60.0,       [4] = 40.0,  [5] = 25.0 }

local resolvedMapIDCache = {}

local function SafeTime()
    if type(time) == "function" then
        local ok, t = pcall(time)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

local function SafeTrimLower(str)
    if type(str) ~= "string" then return "" end
    local trimmed = (C and type(C.Trim) == "function") and C.Trim(str) or string.gsub(str, "^%s*(.-)%s*$", "%1")
    return string.lower(trimmed or "")
end

local function ApplyBlueGoldBackdrop(f, alpha, opts)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        local regOpts = type(opts) == "table" and opts or { kind = "window" }
        if alpha ~= nil and regOpts.alpha == nil then regOpts.alpha = tonumber(alpha) end
        NS.Theme:RegisterFrame(f, regOpts)
        return
    end
    if f.SetBackdrop then
        local ok = pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 12,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.04, 0.09, 0.19, alpha or 0.96)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
        if ok then return end
    end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then
        bg:SetColorTexture(0.04, 0.09, 0.19, alpha or 0.96)
    else
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.04, 0.09, 0.19, alpha or 0.96)
    end
end

local function FitButtonText(btn, label, padX)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    padX = padX or 6
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", padX, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -padX, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

-- Nil-safe config getter (FU-043 / ERR-028: World Map & Minimap toggles default to OFF until user enables them)
function MP:GetConfig()
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.mapPins) ~= "table" then WOWEngineDB.mapPins = {} end
    local cfg = WOWEngineDB.mapPins
    if tonumber(cfg.defaultsRev) ~= 2 then
        if cfg.userSetWorldPins ~= true then cfg.showWorldPins = false end
        if cfg.userSetMinimapPins ~= true then cfg.showMinimapPins = false end
        cfg.defaultsRev = 2
    end
    if cfg.showWorldPins == nil then cfg.showWorldPins = false end
    if cfg.showMinimapPins == nil then cfg.showMinimapPins = false end
    if cfg.showVendors == nil then cfg.showVendors = true end
    if cfg.showTrainers == nil then cfg.showTrainers = true end
    if cfg.showCampFeatures == nil then cfg.showCampFeatures = true end
    if cfg.showOppositeFaction == nil then cfg.showOppositeFaction = false end
    if cfg.minimapRangeAnalysis == nil then cfg.minimapRangeAnalysis = true end
    if cfg.minimapAlerts == nil then cfg.minimapAlerts = true end
    if type(cfg.minimapRangeYards) ~= "number" or cfg.minimapRangeYards < 30 then
        cfg.minimapRangeYards = 120
    end
    if type(cfg.overrides) ~= "table" then cfg.overrides = {} end
    return cfg
end

function MP:SetWorldPinsEnabled(enabled, isUserExplicit)
    local cfg = MP:GetConfig()
    cfg.showWorldPins = enabled and true or false
    if isUserExplicit ~= false then
        cfg.userSetWorldPins = true
    end
    cfg.defaultsRev = 2
    MP:RefreshAllPins()
    if type(MP.UpdateWorldMapButtonVisual) == "function" then
        pcall(MP.UpdateWorldMapButtonVisual, MP)
    end
    if MP.controlFrame and MP.controlFrame.IsShown and MP.controlFrame:IsShown() then
        pcall(MP.RefreshControlWindow, MP)
    end
end

function MP:SetMinimapPinsEnabled(enabled, isUserExplicit)
    local cfg = MP:GetConfig()
    cfg.showMinimapPins = enabled and true or false
    if isUserExplicit ~= false then
        cfg.userSetMinimapPins = true
    end
    cfg.defaultsRev = 2
    MP:RefreshAllPins()
    if type(MP.UpdateWorldMapButtonVisual) == "function" then
        pcall(MP.UpdateWorldMapButtonVisual, MP)
    end
    if MP.controlFrame and MP.controlFrame.IsShown and MP.controlFrame:IsShown() then
        pcall(MP.RefreshControlWindow, MP)
    end
end

local function GetContextKeysSafe()
    if NS and type(NS.GetContextKeys) == "function" then
        local ok, r, f = pcall(NS.GetContextKeys, NS)
        if ok then
            return r or "Unknown", f or "Neutral"
        end
    end
    return "Unknown", "Neutral"
end

local function ExtractNPCIDFromGUID(guid)
    if type(guid) ~= "string" or guid == "" then return nil end
    if C and type(C.IsSecret) == "function" and C.IsSecret(guid) then return nil end
    if type(strsplit) == "function" then
        local _, _, _, _, _, idStr = strsplit("-", guid)
        if idStr then return tonumber(idStr) end
    end
    local idStr = string.match(guid, "^[^-]+%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)")
    return idStr and tonumber(idStr) or nil
end

local function GetTrainerCatalogDB()
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    local realm, faction = GetContextKeysSafe()
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.trainerCatalogByRealm) ~= "table" then WOWEngineDB.trainerCatalogByRealm = {} end
    if type(WOWEngineDB.trainerCatalogByRealm[realm]) ~= "table" then WOWEngineDB.trainerCatalogByRealm[realm] = {} end
    if type(WOWEngineDB.trainerCatalogByRealm[realm][faction]) ~= "table" then WOWEngineDB.trainerCatalogByRealm[realm][faction] = {} end
    return WOWEngineDB.trainerCatalogByRealm[realm][faction]
end

local function GetCharTrainerScanDB(charNameOverride)
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    local realm, faction = GetContextKeysSafe()
    local pName = charNameOverride or (C and type(C.GetPlayerName) == "function" and C.GetPlayerName()) or "Player"
    local cKey = (C and type(C.CanonicalCharKey) == "function" and C.CanonicalCharKey(pName)) or string.lower(tostring(pName))
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.trainerScansByRealm) ~= "table" then WOWEngineDB.trainerScansByRealm = {} end
    if type(WOWEngineDB.trainerScansByRealm[realm]) ~= "table" then WOWEngineDB.trainerScansByRealm[realm] = {} end
    if type(WOWEngineDB.trainerScansByRealm[realm][faction]) ~= "table" then WOWEngineDB.trainerScansByRealm[realm][faction] = {} end
    if type(WOWEngineDB.trainerScansByRealm[realm][faction][cKey]) ~= "table" then
        WOWEngineDB.trainerScansByRealm[realm][faction][cKey] = {}
    end
    return WOWEngineDB.trainerScansByRealm[realm][faction][cKey], cKey
end

-- Local SavedVariables overrides lookup (supports keying by entry.key, numeric/string npcID, or lowercase name)
function MP:GetEntryOverride(entry)
    if type(entry) ~= "table" then return nil end
    local cfg = MP:GetConfig()
    local ovs = cfg.overrides
    if type(ovs) ~= "table" then return nil end
    if entry.key and type(ovs[entry.key]) == "table" then return ovs[entry.key] end
    if entry.npcID then
        if type(ovs[entry.npcID]) == "table" then return ovs[entry.npcID] end
        if type(ovs[tostring(entry.npcID)]) == "table" then return ovs[tostring(entry.npcID)] end
    end
    local lowName = SafeTrimLower(entry.name)
    if lowName ~= "" and type(ovs[lowName]) == "table" then return ovs[lowName] end
    return nil
end

function MP:SetEntryOverride(entryKey, field, value)
    if type(entryKey) ~= "string" or entryKey == "" then return end
    local cfg = MP:GetConfig()
    if type(cfg.overrides[entryKey]) ~= "table" then
        cfg.overrides[entryKey] = {}
    end
    cfg.overrides[entryKey][field] = value
    if next(cfg.overrides[entryKey]) == nil then
        cfg.overrides[entryKey] = nil
    end
    MP:RebuildAndRefreshAll()
end

local ZONE_NAME_ALIASES = {
    ["stormwind city"]            = "stormwind",
    ["the exodar"]                = "exodar",
    ["stonetalon"]                = "stonetalon mountains",
    ["stranglethorn vale"]        = "stranglethorn",
    ["the cape of stranglethorn"] = "stranglethorn",
    ["northern stranglethorn"]    = "stranglethorn",
    ["the hinterlands"]           = "hinterlands",
    ["northern barrens"]          = "the barrens",
    ["barrens"]                   = "the barrens",
    ["hyjal"]                     = "mount hyjal",
    -- WoW: Forever 1.60.1 Zephras Isle (uiMapID 2521) verified subzones (ERR-063)
    ["bandit hideout"]            = "zephras isle",
    ["east pylon watchtower"]     = "zephras isle",
    ["fairweather stables"]       = "zephras isle",
    ["falaath village"]           = "zephras isle",
    ["gustberry lowlands"]        = "zephras isle",
    ["nightclaw cavern"]          = "zephras isle",
    ["overlook standing stones"]  = "zephras isle",
    ["rise of spirits"]           = "zephras isle",
    ["rohashi spires"]            = "zephras isle",
    ["ruins of ban'aethal"]       = "zephras isle",
    ["sanctum of storms"]         = "zephras isle",
    ["shadowgale forest"]         = "zephras isle",
    ["shen'dar highlands"]        = "zephras isle",
    ["shen'dar village"]          = "zephras isle",
    ["shriekling den"]            = "zephras isle",
    ["shrine of akir"]            = "zephras isle",
    ["skywall"]                   = "zephras isle",
    ["thendal cave"]              = "zephras isle",
    ["thendal grove"]             = "zephras isle",
    ["thendal standing stones"]   = "zephras isle",
    ["thendal village"]           = "zephras isle",
    ["valanaar"]                  = "zephras isle",
    ["valanaar skydocks"]         = "zephras isle",
    ["west pylon watchtower"]     = "zephras isle",
    ["windfield orchard"]         = "zephras isle",
    ["windsong lake"]             = "zephras isle",
    ["windsong standing stones"]  = "zephras isle",
}

local function CanonicalZoneName(zoneName)
    local z = SafeTrimLower(zoneName)
    if z == "" then return "" end
    return ZONE_NAME_ALIASES[z] or z
end

-- Normalize raw map coordinates (accepts either 0..1 or 0..100) into strict 0..1 space.
-- Returns (nx, ny) in [0, 1], or (nil, nil) if missing/out-of-range/NaN.
function MP:NormalizeCoordPair(rawX, rawY)
    local x = tonumber(rawX)
    local y = tonumber(rawY)
    if type(x) ~= "number" or type(y) ~= "number" then return nil, nil end
    if x ~= x or y ~= y or x == math.huge or y == math.huge or x == -math.huge or y == -math.huge then
        return nil, nil
    end
    if x < 0 or y < 0 or x > 100 or y > 100 then
        return nil, nil
    end
    if x == 0 and y == 0 then
        return nil, nil
    end
    -- Coordinates already in 0..1 normalized space
    if x <= 1 and y <= 1 then
        return x, y
    end
    -- Standard 0..100 percentage coordinates -> normalize to 0..1
    return x / 100, y / 100
end

local function IsZoneOrMicroMapType(mapType)
    if type(mapType) ~= "number" then return true end
    -- Exclude Cosmic (0), World (1), Continent (2), and Dungeon (4)
    return (mapType ~= 0 and mapType ~= 1 and mapType ~= 2 and mapType ~= 4)
end

-- Resolve zone mapID strictly via C_Map.GetMapInfo verification (supports WoW Forever 16001 & Classic IDs)
function MP:ResolveZoneMapIDs(zoneName, explicitMapID)
    local verifiedSet = {}
    local fallbackSet = {}
    local preferred = nil
    local verified = false

    local zCanon = CanonicalZoneName(zoneName)
    local zLow = SafeTrimLower(zoneName)
    local meta = (zLow ~= "") and (MP.ZONE_MAP_IDS[zLow] or MP.ZONE_MAP_IDS[zCanon]) or nil

    local candidates = {}
    local seenCand = {}
    local function addCand(id)
        local n = tonumber(id)
        if n and n > 0 and not seenCand[n] then
            seenCand[n] = true
            table.insert(candidates, n)
        end
    end
    addCand(explicitMapID)
    -- Prefer the player's live client uiMapID when currently in this zone (guarantees exact WoW: Forever 1.60.1 coords)
    if zCanon ~= "" and C_Map and type(C_Map.GetBestMapForUnit) == "function" and type(C_Map.GetMapInfo) == "function" then
        local okL, liveID = pcall(C_Map.GetBestMapForUnit, "player")
        if okL and type(liveID) == "number" and liveID > 0 then
            local okI, lInfo = pcall(C_Map.GetMapInfo, liveID)
            if okI and type(lInfo) == "table" and type(lInfo.name) == "string" and CanonicalZoneName(lInfo.name) == zCanon then
                addCand(liveID)
            end
        end
    end
    if meta then
        -- Prioritize WoW: Forever 1.60.1 mapIDs (e.g. Orgrimmar 1454, Zephras Isle 2521, Riverglades 2548)
        addCand(meta.classic)
        addCand(meta.retail)
    end
    -- Also include any dynamically learned custom-zone uiMapID captured during live play (ERR-063)
    if zCanon ~= "" and type(WOWEngineDB) == "table" and type(WOWEngineDB.learnedZoneMapIDs) == "table" then
        addCand(WOWEngineDB.learnedZoneMapIDs[zCanon])
    end
    if zLow ~= "" and resolvedMapIDCache[zLow] then
        addCand(resolvedMapIDCache[zLow])
    end

    if C_Map and type(C_Map.GetMapInfo) == "function" then
        for _, cand in ipairs(candidates) do
            local ok, info = pcall(C_Map.GetMapInfo, cand)
            if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
                if IsZoneOrMicroMapType(info.mapType) then
                    local infoCanon = CanonicalZoneName(info.name)
                    if zCanon == "" or infoCanon == zCanon then
                        verifiedSet[cand] = true
                        verified = true
                        if not preferred then preferred = cand end
                    end
                end
            end
        end
    end

    if verified then
        if zLow ~= "" and preferred then resolvedMapIDCache[zLow] = preferred end
        return preferred, verifiedSet, (meta and meta.isCity == true) or false, true
    end

    for _, cand in ipairs(candidates) do
        fallbackSet[cand] = true
        if not preferred then preferred = cand end
    end
    return preferred, fallbackSet, (meta and meta.isCity == true) or false, false
end

-- Nil-safe live player map position & zone text
-- Returns: mapID, pxPct (0..100), pyPct (0..100), zoneName, pxNorm (0..1), pyNorm (0..1)
function MP:GetPlayerMapContext()
    local mapID, px, py, zoneName, pxNorm, pyNorm = nil, nil, nil, nil, nil, nil
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local okM, m = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and type(m) == "number" and m > 0 then
            mapID = m
        end
    end
    if mapID and C_Map and type(C_Map.GetPlayerMapPosition) == "function" then
        local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
        if okP and pos and type(pos.GetXY) == "function" then
            local okXY, x, y = pcall(pos.GetXY, pos)
            if okXY and type(x) == "number" and type(y) == "number" then
                local nx, ny = MP:NormalizeCoordPair(x, y)
                if nx and ny then
                    pxNorm = nx
                    pyNorm = ny
                    px = nx * 100
                    py = ny * 100
                end
            end
        end
    end
    if mapID and C_Map and type(C_Map.GetMapInfo) == "function" then
        local okI, info = pcall(C_Map.GetMapInfo, mapID)
        if okI and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
            zoneName = info.name
        end
    end
    if not zoneName and type(GetRealZoneText) == "function" then
        local okZ, z = pcall(GetRealZoneText)
        if okZ and type(z) == "string" and z ~= "" then zoneName = z end
    end
    if not zoneName and type(GetZoneText) == "function" then
        local okZ, z = pcall(GetZoneText)
        if okZ and type(z) == "string" and z ~= "" then zoneName = z end
    end
    -- Auto-learn live custom-zone uiMapIDs into SavedVariables so new Forever zones resolve on future logins (ERR-063)
    if mapID and type(zoneName) == "string" and zoneName ~= "" then
        local zCanon = CanonicalZoneName(zoneName)
        if zCanon ~= "" then
            resolvedMapIDCache[SafeTrimLower(zoneName)] = mapID
            if type(WOWEngineDB) == "table" then
                if type(WOWEngineDB.learnedZoneMapIDs) ~= "table" then
                    WOWEngineDB.learnedZoneMapIDs = {}
                end
                if WOWEngineDB.learnedZoneMapIDs[zCanon] ~= mapID then
                    WOWEngineDB.learnedZoneMapIDs[zCanon] = mapID
                end
            end
        end
    end
    return mapID, px, py, zoneName, pxNorm, pyNorm
end

-- Nil-safe map world size in yards (used for accurate minimap offset & yard-range checks)
function MP:GetMapWorldSizeYards(mapID, isCityFallback)
    if mapID and C_Map and type(C_Map.GetMapWorldSize) == "function" then
        local ok, w, h = pcall(C_Map.GetMapWorldSize, mapID)
        if ok and type(w) == "number" and type(h) == "number" and w > 10 and h > 10 then
            return w, h
        end
    end
    if isCityFallback then
        return 1150, 770
    end
    return 3300, 2200
end

local function EntryMatchesMap(entry, targetMapID, targetZoneName, strictMapID)
    if type(entry) ~= "table" then return false end

    -- Never render zone pins on Cosmic, World, Continent, or Dungeon maps
    if targetMapID and C_Map and type(C_Map.GetMapInfo) == "function" then
        local okI, info = pcall(C_Map.GetMapInfo, targetMapID)
        if okI and type(info) == "table" and not IsZoneOrMicroMapType(info.mapType) then
            return false
        end
    end

    if targetMapID then
        if type(entry.mapIDs) == "table" and entry.mapIDs[targetMapID] then
            return true
        end
        if entry.mapID and entry.mapID == targetMapID then
            return true
        end
        -- When entry's mapID was verified against C_Map.GetMapInfo, require strict mapID match
        if entry.mapIDVerified then
            return false
        end
    end

    if strictMapID and targetMapID and entry.mapID then
        return false
    end

    local tz = CanonicalZoneName(targetZoneName)
    local ez = CanonicalZoneName(entry.zone)
    if tz ~= "" and ez ~= "" and tz == ez then
        return true
    end
    return false
end

-- Reusable 2D vector scratch for zero-GC C_Map.GetWorldPosFromMapPos queries (ERR-093)
local worldPosScratchVec = (type(CreateVector2D) == "function") and CreateVector2D(0, 0) or nil

local function GetWorldPosYardsFromMap(mapID, nx, ny)
    if not (mapID and type(nx) == "number" and type(ny) == "number") then return nil, nil, nil end
    if not (C_Map and type(C_Map.GetWorldPosFromMapPos) == "function" and type(CreateVector2D) == "function") then
        return nil, nil, nil
    end
    if not worldPosScratchVec then
        worldPosScratchVec = CreateVector2D(nx, ny)
    else
        worldPosScratchVec:SetXY(nx, ny)
    end
    local ok, instID, wPos = pcall(C_Map.GetWorldPosFromMapPos, mapID, worldPosScratchVec)
    if ok and type(instID) == "number" and type(wPos) == "table" then
        local northY, westX
        if type(wPos.GetXY) == "function" then
            northY, westX = wPos:GetXY()
        else
            northY, westX = wPos.x, wPos.y
        end
        if type(northY) == "number" and type(westX) == "number" then
            return instID, northY, westX
        end
    end
    return nil, nil, nil
end

local function GetPlayerWorldPosYards(mapID, pnx, pny)
    if type(UnitPosition) == "function" then
        local ok, pNorth, pWest, _, pInst = pcall(UnitPosition, "player")
        if ok and type(pNorth) == "number" and type(pWest) == "number" and type(pInst) == "number" then
            return pInst, pNorth, pWest
        end
    end
    return GetWorldPosYardsFromMap(mapID, pnx, pny)
end

-- Compute exact distance & (dxEast, dyNorth) in yards between player and target entry (ERR-093)
-- Uses exact 3D world-yard coordinates (UnitPosition + C_Map.GetWorldPosFromMapPos) so pins stay
-- pixel-locked to terrain across every zoom level, city/zone boundary, and aspect ratio!
function MP:ComputeDistanceYards(mapID, px, py, entry)
    if type(entry) ~= "table" then return nil, nil, nil end
    local pnx, pny = MP:NormalizeCoordPair(px, py)
    local tnx, tny = MP:NormalizeCoordPair(entry.nx or entry.x, entry.ny or entry.y)
    if not pnx or not pny or not tnx or not tny then
        return nil, nil, nil
    end

    local targetMapID = entry.mapID or mapID
    if targetMapID then
        local tInst, tNorth, tWest = GetWorldPosYardsFromMap(targetMapID, tnx, tny)
        if tInst then
            local pInst, pNorth, pWest = GetPlayerWorldPosYards(mapID, pnx, pny)
            if pInst and pInst == tInst then
                -- WoW world axes: worldX = North (+Y on minimap), worldY = West (-X on minimap)
                local dxEast  = pWest  - tWest
                local dyNorth = tNorth - pNorth
                local distYards = math.sqrt((dxEast * dxEast) + (dyNorth * dyNorth))
                return distYards, dxEast, dyNorth
            end
        end
    end

    -- Fallback: same-map world size projection
    local mapW, mapH = MP:GetMapWorldSizeYards(mapID or entry.mapID, entry.isCity)
    local dxYards = (tnx - pnx) * mapW
    local dyYards = (pny - tny) * mapH -- north is positive on minimap
    local distYards = math.sqrt((dxYards * dxYards) + (dyYards * dyYards))
    return distYards, dxYards, dyYards
end

local CANON_PROFS_MAP = {
    ["herbalism"]      = "Herbalism",
    ["alchemy"]        = "Alchemy",
    ["enchanting"]     = "Enchanting",
    ["mining"]         = "Mining",
    ["blacksmithing"]  = "Blacksmithing",
    ["engineering"]    = "Engineering",
    ["leatherworking"] = "Leatherworking",
    ["skinning"]       = "Skinning",
    ["tailoring"]      = "Tailoring",
    ["cooking"]        = "Cooking",
    ["fishing"]        = "Fishing",
    ["first aid"]      = "First Aid",
}

local function CanonicalizeProfName(rawProf)
    if type(rawProf) ~= "string" or rawProf == "" then return nil end
    local low = SafeTrimLower(rawProf)
    if CANON_PROFS_MAP[low] then return CANON_PROFS_MAP[low] end
    for pLow, pCanon in pairs(CANON_PROFS_MAP) do
        if string.find(low, pLow, 1, true) then return pCanon end
    end
    return rawProf
end

local PRIMARY_PROFS_SET = {
    ["Alchemy"]        = true,
    ["Blacksmithing"]  = true,
    ["Enchanting"]     = true,
    ["Engineering"]    = true,
    ["Herbalism"]      = true,
    ["Leatherworking"] = true,
    ["Mining"]         = true,
    ["Skinning"]       = true,
    ["Tailoring"]      = true,
}

local SECONDARY_PROFS_SET = {
    ["Cooking"]   = true,
    ["Fishing"]   = true,
    ["First Aid"] = true,
}

-- ERR-074: Infer canonical profession name from trainer service titles (e.g. "Apprentice Blacksmith" -> "Blacksmithing",
-- "Apprentice Alchemist" -> "Alchemy", "Apprentice Miner" -> "Mining") when GetTrainerServiceSkillReq returns nil.
local SERVICE_PROF_PATTERNS = {
    { pat = "blacksmith",  prof = "Blacksmithing" },
    { pat = "alchem",      prof = "Alchemy" },
    { pat = "enchant",     prof = "Enchanting" },
    { pat = "engineer",    prof = "Engineering" },
    { pat = "herbal",      prof = "Herbalism" },
    { pat = "leatherwork", prof = "Leatherworking" },
    { pat = "mining",      prof = "Mining" },
    { pat = "miner",       prof = "Mining" },
    { pat = "skinning",    prof = "Skinning" },
    { pat = "skinner",     prof = "Skinning" },
    { pat = "tailor",      prof = "Tailoring" },
    { pat = "first aid",   prof = "First Aid" },
    { pat = "cooking",     prof = "Cooking" },
    { pat = "cook",        prof = "Cooking" },
    { pat = "fishing",     prof = "Fishing" },
    { pat = "fisherman",   prof = "Fishing" },
}

local function InferProfessionFromServiceName(rawName)
    if type(rawName) ~= "string" or rawName == "" then return nil end
    local low = SafeTrimLower(rawName)
    if low == "" then return nil end
    for _, rule in ipairs(SERVICE_PROF_PATTERNS) do
        if string.find(low, rule.pat, 1, true) then
            return rule.prof
        end
    end
    return nil
end

local function IsApprenticeProfServiceName(rawName)
    if type(rawName) ~= "string" or rawName == "" then return false end
    local low = SafeTrimLower(rawName)
    if string.match(low, "^apprentice%s+") then return true end
    return CANON_PROFS_MAP[low] ~= nil
end

local function InferSingleTrainerProfession(entry)
    if type(entry) ~= "table" then return nil end
    local found = nil
    if type(entry.tiers) == "table" then
        for _, t in ipairs(entry.tiers) do
            if type(t) == "table" and t.profession then
                local cp = CanonicalizeProfName(t.profession)
                if cp then
                    if not found then
                        found = cp
                    elseif found ~= cp then
                        return nil
                    end
                end
            end
        end
    end
    if found then return found end
    if type(entry.prof) == "string" and entry.prof ~= "" and not string.find(entry.prof, "/", 1, true) and not string.find(entry.prof, ",", 1, true) then
        local cp = CanonicalizeProfName(entry.prof)
        if cp and (PRIMARY_PROFS_SET[cp] or SECONDARY_PROFS_SET[cp]) then
            return cp
        end
    end
    return nil
end

local function GetPlayerAllProfessionsSafe()
    local all = {}
    if C and type(C.GetPlayerProfessions) == "function" then
        local ok, prim = pcall(C.GetPlayerProfessions)
        if ok and type(prim) == "table" then
            for k, v in pairs(prim) do
                local ck = CanonicalizeProfName(k)
                if ck then all[ck] = math.max(tonumber(all[ck]) or 0, tonumber(v) or 1) end
            end
        end
    end
    if C and type(C.GetPlayerSubProfessions) == "function" then
        local ok, subs = pcall(C.GetPlayerSubProfessions)
        if ok and type(subs) == "table" then
            for k, v in pairs(subs) do
                local ck = CanonicalizeProfName(k)
                if ck then all[ck] = math.max(tonumber(all[ck]) or 0, tonumber(v) or 1) end
            end
        end
    end
    -- Direct WoW: Forever 16001 skill-line & GetProfessions fallback so primary/secondary profs are never missed
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local okG, p1, p2, p3, p4, p5 = pcall(GetProfessions)
        if okG then
            local slots = { p1, p2, p3, p4, p5 }
            for i = 1, 5 do
                local idx = slots[i]
                if idx then
                    local okI, pName, _, pRank = pcall(GetProfessionInfo, idx)
                    if okI and type(pName) == "string" and (not C or not C.IsSecret or not C.IsSecret(pName)) then
                        local ck = CanonicalizeProfName(pName)
                        if ck and (PRIMARY_PROFS_SET[ck] or SECONDARY_PROFS_SET[ck]) then
                            all[ck] = math.max(tonumber(all[ck]) or 0, tonumber(pRank) or 1)
                        end
                    end
                end
            end
        end
    end
    if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local okN, num = pcall(GetNumSkillLines)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okS, sName, isHeader, _, sRank = pcall(GetSkillLineInfo, i)
                if okS and not isHeader and type(sName) == "string" and (not C or not C.IsSecret or not C.IsSecret(sName)) then
                    local ck = CanonicalizeProfName(sName)
                    if ck and (PRIMARY_PROFS_SET[ck] or SECONDARY_PROFS_SET[ck]) then
                        all[ck] = math.max(tonumber(all[ck]) or 0, tonumber(sRank) or 1)
                    end
                end
            end
        end
    end
    return all
end

-- ERR-074: Count ONLY the 9 Primary Professions (never Cooking, First Aid, or Fishing) using all available 16001 APIs.
local function GetPlayerPrimaryCountSafe(playerProfsOpt)
    local seen = {}
    if type(playerProfsOpt) == "table" then
        for k in pairs(playerProfsOpt) do
            local ck = CanonicalizeProfName(k)
            if ck and PRIMARY_PROFS_SET[ck] then seen[ck] = true end
        end
    end
    if C and type(C.GetPlayerProfessions) == "function" then
        local ok, prim = pcall(C.GetPlayerProfessions)
        if ok and type(prim) == "table" then
            for k in pairs(prim) do
                local ck = CanonicalizeProfName(k)
                if ck and PRIMARY_PROFS_SET[ck] then seen[ck] = true end
            end
        end
    end
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local okG, p1, p2 = pcall(GetProfessions)
        if okG then
            local slots = { [1] = p1, [2] = p2 }
            for i = 1, 2 do
                local idx = slots[i]
                if idx then
                    local okI, pName = pcall(GetProfessionInfo, idx)
                    if okI and type(pName) == "string" and (not C or not C.IsSecret or not C.IsSecret(pName)) then
                        local ck = CanonicalizeProfName(pName)
                        if ck and PRIMARY_PROFS_SET[ck] then seen[ck] = true end
                    end
                end
            end
        end
    end
    if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local okN, num = pcall(GetNumSkillLines)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okS, sName, isHeader = pcall(GetSkillLineInfo, i)
                if okS and not isHeader and type(sName) == "string" and (not C or not C.IsSecret or not C.IsSecret(sName)) then
                    local ck = CanonicalizeProfName(sName)
                    if ck and PRIMARY_PROFS_SET[ck] then seen[ck] = true end
                end
            end
        end
    end
    local cnt = 0
    for _ in pairs(seen) do cnt = cnt + 1 end
    return cnt
end

local function GetPlayerLevelSafe()
    if type(UnitLevel) == "function" then
        local ok, lv = pcall(UnitLevel, "player")
        if ok and type(lv) == "number" and lv >= 1 then return lv end
    end
    return 1
end

-- ============================================================
-- ALWAYS-ON VENDOR & TRAINER ENTRY REGISTRY
-- All vendors and trainers are ALWAYS present regardless of visit/sighting status;
-- visibility is governed ONLY by the user's show/hide toggles.
-- ============================================================
function MP:BuildEntries()
    local list = {}
    local byKey = {}
    local byNpcID = {}
    local byName = {}

    local VRA = NS and NS.VendorRecipeAlert
    local WT = NS and NS.WaveTracker
    local cfg = MP:GetConfig()

    local function registerEntry(entry)
        if type(entry) ~= "table" or not entry.key then return end
        local ov = MP:GetEntryOverride(entry)
        if type(ov) == "table" then
            if tonumber(ov.x) then entry.x = tonumber(ov.x) end
            if tonumber(ov.y) then entry.y = tonumber(ov.y) end
            if tonumber(ov.mapID) then entry.mapID = tonumber(ov.mapID) end
            if type(ov.note) == "string" and ov.note ~= "" then entry.overrideNote = ov.note end
            if ov.ignored == true then entry.overrideIgnored = true end
        end

        local nx, ny = MP:NormalizeCoordPair(entry.x, entry.y)
        if not nx or not ny then return end
        entry.nx = nx
        entry.ny = ny
        entry.x = nx * 100
        entry.y = ny * 100

        local prefMapID, mapSet, isCity, mapIDVerified = MP:ResolveZoneMapIDs(entry.zone, entry.mapID)
        entry.mapID = prefMapID
        entry.mapIDs = mapSet
        entry.isCity = isCity
        entry.mapIDVerified = mapIDVerified

        table.insert(list, entry)
        byKey[entry.key] = entry
        if entry.npcID then
            byNpcID[entry.npcID] = entry
        end
        local lowN = SafeTrimLower(entry.name)
        if lowN ~= "" then
            byName[lowN] = byName[lowN] or {}
            table.insert(byName[lowN], entry)
        end
    end

    -- 1. ALL Curated Recipe Vendors (always present, even when unvisited)
    local seenVendorNpcIDs = {}
    local seenVendorKeys = {}
    if type(VRA) == "table" and type(VRA.VENDOR_RECIPES) == "table" then
        for npcID, vData in pairs(VRA.VENDOR_RECIPES) do
            if type(vData) == "table" and vData.name and vData.zone and tonumber(vData.x) and tonumber(vData.y) then
                local nid = tonumber(vData.npcID) or tonumber(npcID)
                local key = "vendor:" .. tostring(nid or SafeTrimLower(vData.name))
                local recCopy = {}
                if type(vData.recipes) == "table" then
                    for _, rec in ipairs(vData.recipes) do
                        if type(rec) == "table" and rec.name then
                            table.insert(recCopy, rec)
                        end
                    end
                end
                local entry = {
                    key = key,
                    kind = "vendor",
                    npcID = nid,
                    name = tostring(vData.name),
                    zone = tostring(vData.zone),
                    subzone = vData.subzone and tostring(vData.subzone) or nil,
                    faction = tostring(vData.faction or "Neutral"),
                    mapID = tonumber(vData.mapID),
                    x = tonumber(vData.x),
                    y = tonumber(vData.y),
                    recipes = recCopy,
                    currency = vData.currency and tostring(vData.currency) or nil,
                    repFaction = vData.repFaction and tostring(vData.repFaction) or nil,
                    repFactionID = tonumber(vData.repFactionID) or nil,
                    repNote = vData.repNote and tostring(vData.repNote) or nil,
                    note = vData.note and tostring(vData.note) or nil,
                    locationNote = (type(vData.locationNote) == "string" and vData.locationNote ~= "") and vData.locationNote or nil,
                    multiSpawn = (vData.multiSpawn == true) or false,
                    limitedSupply = (vData.limitedSupply == true) or false,
                    event = (type(vData.event) == "string" and vData.event ~= "") and vData.event or nil,
                    prof = vData.prof and tostring(vData.prof) or nil,
                    isFavorHub = (vData.isFavorHub == true) or false,
                    catalog = true,
                    sighted = false,
                }
                if nid then seenVendorNpcIDs[nid] = entry end
                seenVendorKeys[SafeTrimLower(entry.name) .. "::" .. SafeTrimLower(entry.zone)] = entry
                registerEntry(entry)
            end
        end
    end

    -- 2. Merge live-sighted vendors from SavedVariables (never drops unvisited catalog vendors)
    local sightings = (type(WOWEngineDB) == "table" and type(WOWEngineDB.vendorRecipeSightings) == "table")
        and WOWEngineDB.vendorRecipeSightings or nil
    if type(sightings) == "table" then
        for _, sData in pairs(sightings) do
            if type(sData) == "table" and type(sData.name) == "string" and sData.name ~= "" then
                local nid = tonumber(sData.npcID)
                local matchEntry = (nid and seenVendorNpcIDs[nid])
                    or seenVendorKeys[SafeTrimLower(sData.name) .. "::" .. SafeTrimLower(sData.zone or "")]
                if matchEntry then
                    matchEntry.sighted = true
                    matchEntry.lastSeen = tonumber(sData.lastSeen) or matchEntry.lastSeen
                    matchEntry.sightSource = sData.source or matchEntry.sightSource
                    -- FU-125: Apply live dynamic spawn coordinates & subzone from vendorRecipeSightings (e.g. Pexmit 266901 across Mount Hyjal)
                    local ov = MP:GetEntryOverride(matchEntry)
                    local hasManualCoordOverride = (type(ov) == "table" and (tonumber(ov.x) ~= nil or tonumber(ov.y) ~= nil))
                    local sx, sy = tonumber(sData.x), tonumber(sData.y)
                    local sameZone = (not sData.zone or sData.zone == "")
                        or (CanonicalZoneName(sData.zone) == CanonicalZoneName(matchEntry.zone))
                    local isPassiveRangeOnly = (sData.source == "minimap_range" and sData.dynamicSpawn ~= true)
                    if (not hasManualCoordOverride) and (not isPassiveRangeOnly) and sx and sy and sx > 0 and sy > 0 and sameZone then
                        local moved = (not matchEntry.x or not matchEntry.y)
                            or (math.abs(sx - matchEntry.x) >= 0.15 or math.abs(sy - matchEntry.y) >= 0.15)
                        if sData.dynamicSpawn == true or moved then
                            matchEntry.defaultX = matchEntry.defaultX or matchEntry.x
                            matchEntry.defaultY = matchEntry.defaultY or matchEntry.y
                            matchEntry.defaultSubzone = matchEntry.defaultSubzone or matchEntry.subzone
                            local nx, ny = MP:NormalizeCoordPair(sx, sy)
                            if nx and ny then
                                matchEntry.nx = nx
                                matchEntry.ny = ny
                                matchEntry.x = nx * 100
                                matchEntry.y = ny * 100
                            end
                            if tonumber(sData.mapID) and tonumber(sData.mapID) > 0 then
                                local prefMapID, mapSet, isCity, mapIDVerified = MP:ResolveZoneMapIDs(matchEntry.zone, tonumber(sData.mapID))
                                matchEntry.mapID = prefMapID
                                matchEntry.mapIDs = mapSet
                                matchEntry.isCity = isCity
                                matchEntry.mapIDVerified = mapIDVerified
                            end
                            if type(sData.subzone) == "string" and sData.subzone ~= ""
                                and SafeTrimLower(sData.subzone) ~= SafeTrimLower(matchEntry.zone)
                            then
                                matchEntry.subzone = tostring(sData.subzone)
                            end
                            matchEntry.dynamicSpawn = true
                        end
                    end
                    if type(sData.recipes) == "table" then
                        if sData.source == "merchant" then
                            -- ERR-024: Live MERCHANT_SHOW stock is authoritative and replaces static recipes cleanly
                            local liveRecs = {}
                            for _, rec in pairs(sData.recipes) do
                                if type(rec) == "table" and rec.name then
                                    table.insert(liveRecs, rec)
                                end
                            end
                            matchEntry.recipes = liveRecs
                        else
                            -- Merge any extra sighted recipes into the vendor entry
                            local haveRec = {}
                            for _, r in ipairs(matchEntry.recipes) do
                                haveRec[SafeTrimLower(r.name)] = true
                            end
                            for _, rec in pairs(sData.recipes) do
                                if type(rec) == "table" and rec.name then
                                    local rk = SafeTrimLower(rec.name)
                                    if rk ~= "" and not haveRec[rk] then
                                        haveRec[rk] = true
                                        table.insert(matchEntry.recipes, rec)
                                    end
                                end
                            end
                        end
                    end
                elseif tonumber(sData.x) and tonumber(sData.y) and type(sData.zone) == "string" and sData.zone ~= "" then
                    local recList = {}
                    if type(sData.recipes) == "table" then
                        for _, rec in pairs(sData.recipes) do
                            if type(rec) == "table" and rec.name then
                                table.insert(recList, rec)
                            end
                        end
                    end
                    if #recList > 0 then
                        local key = "vendor:" .. tostring(nid or (SafeTrimLower(sData.name) .. "@" .. SafeTrimLower(sData.zone)))
                        if not byKey[key] then
                            local entry = {
                                key = key,
                                kind = "vendor",
                                npcID = nid,
                                name = tostring(sData.name),
                                zone = tostring(sData.zone),
                                faction = tostring(sData.faction or "Neutral"),
                                mapID = tonumber(sData.mapID),
                                x = tonumber(sData.x),
                                y = tonumber(sData.y),
                                recipes = recList,
                                catalog = false,
                                sighted = true,
                                lastSeen = tonumber(sData.lastSeen),
                                sightSource = sData.source,
                            }
                            registerEntry(entry)
                        end
                    end
                end
            end
        end
    end

    -- 3. ALL Curated Profession Trainers (always present, grouped cleanly by NPC + Zone + Coords)
    if type(WT) == "table" and type(WT.TRAINER_PINS) == "table" then
        local trainerGroups = {}
        local trainerOrder = {}
        for _, facName in ipairs({ "Horde", "Alliance" }) do
            local facTbl = WT.TRAINER_PINS[facName]
            if type(facTbl) == "table" then
                for profName, tList in pairs(facTbl) do
                    if type(tList) == "table" then
                        for _, t in ipairs(tList) do
                            if type(t) == "table" and t.npc and t.zone and tonumber(t.x) and tonumber(t.y) then
                                local gKey = string.format("trainer:%s::%s::%.1f::%.1f",
                                    SafeTrimLower(t.npc), SafeTrimLower(t.zone), tonumber(t.x), tonumber(t.y))
                                local grp = trainerGroups[gKey]
                                if not grp then
                                    grp = {
                                        key = gKey,
                                        kind = "trainer",
                                        npcID = tonumber(t.npcID),
                                        name = tostring(t.npc),
                                        zone = tostring(t.zone),
                                        subzone = t.subzone and tostring(t.subzone) or nil,
                                        faction = facName,
                                        x = tonumber(t.x),
                                        y = tonumber(t.y),
                                        tiers = {},
                                        professions = {},
                                        catalog = true,
                                        sighted = false,
                                    }
                                    trainerGroups[gKey] = grp
                                    table.insert(trainerOrder, grp)
                                elseif grp.faction ~= facName then
                                    grp.faction = "Neutral"
                                end
                                grp.professions[profName] = true
                                table.insert(grp.tiers, {
                                    profession = profName,
                                    tier = tostring(t.tier or "Trainer"),
                                    minSkill = tonumber(t.minSkill) or 0,
                                    maxSkill = tonumber(t.maxSkill) or 300,
                                })
                            end
                        end
                    end
                end
            end
        end

        local trainerDB = GetTrainerCatalogDB()
        local seenTrainerKey = {}
        local seenTrainerNpcID = {}
        local seenTrainerNameZone = {}

        -- 3b. Merge WoW: Forever custom-zone & trainer-specific profession trainers (Zephras Isle / Riverglades / Hammerfall Slagg, ERR-063 / ERR-076)
        if type(WT.FOREVER_ZONE_TRAINERS) == "table" then
            for _, t in ipairs(WT.FOREVER_ZONE_TRAINERS) do
                if type(t) == "table" and t.npc and t.zone and tonumber(t.x) and tonumber(t.y) and t.profession then
                    local tFac = tostring(t.faction or "Neutral")
                    if tFac == "Neutral" or tFac == playerFaction then
                        local gKey = string.format("trainer:%s::%s::%.1f::%.1f",
                            SafeTrimLower(t.npc), SafeTrimLower(t.zone), tonumber(t.x), tonumber(t.y))
                        local grp = trainerGroups[gKey]
                        if not grp then
                            grp = {
                                key = gKey,
                                kind = "trainer",
                                npcID = tonumber(t.npcID),
                                name = tostring(t.npc),
                                zone = tostring(t.zone),
                                subzone = t.subzone and tostring(t.subzone) or nil,
                                faction = tFac,
                                mapID = tonumber(t.mapID),
                                x = tonumber(t.x),
                                y = tonumber(t.y),
                                tiers = {},
                                professions = {},
                                trainerExclusiveOnly = (t.trainerExclusiveOnly == true),
                                catalog = true,
                                sighted = false,
                            }
                            trainerGroups[gKey] = grp
                            table.insert(trainerOrder, grp)
                        elseif t.trainerExclusiveOnly == true then
                            grp.trainerExclusiveOnly = true
                        end
                        grp.professions[t.profession] = true
                        table.insert(grp.tiers, {
                            profession = t.profession,
                            tier = tostring(t.tier or "Apprentice"),
                            minSkill = tonumber(t.minSkill) or 0,
                            maxSkill = tonumber(t.maxSkill) or 75,
                        })
                    end
                end
            end
        end

        for _, grp in ipairs(trainerOrder) do
            local saved = trainerDB[grp.key] or trainerDB[SafeTrimLower(grp.name)]
            if type(saved) == "table" then
                grp.sighted = true
                grp.lastSeen = tonumber(saved.lastSeen)
                grp.npcID = grp.npcID or tonumber(saved.npcID)
                if not grp.mapID and tonumber(saved.mapID) then
                    grp.mapID = tonumber(saved.mapID)
                end
            end
            seenTrainerKey[grp.key] = true
            if grp.npcID then seenTrainerNpcID[grp.npcID] = true end
            seenTrainerNameZone[SafeTrimLower(grp.name) .. "::" .. CanonicalZoneName(grp.zone)] = true
            registerEntry(grp)
        end

        -- 3c. Also register live-scanned uncataloged profession trainers from SavedVariables (ERR-063)
        -- Strictly filtered to NPCs whose scanned services belong to a tracked profession (excludes class trainers).
        if type(trainerDB) == "table" then
            for tKey, sData in pairs(trainerDB) do
                if type(sData) == "table" and type(sData.name) == "string" and sData.name ~= ""
                    and type(sData.zone) == "string" and sData.zone ~= ""
                    and tonumber(sData.x) and tonumber(sData.y)
                    and type(sData.services) == "table" and #sData.services > 0 then
                    local nid = tonumber(sData.npcID)
                    local nzKey = SafeTrimLower(sData.name) .. "::" .. CanonicalZoneName(sData.zone)
                    if not seenTrainerKey[tKey] and not (nid and seenTrainerNpcID[nid]) and not seenTrainerNameZone[nzKey] then
                        local profSet = {}
                        local maxReqByProf = {}
                        for _, svc in ipairs(sData.services) do
                            if type(svc) == "table" then
                                local cProf = CanonicalizeProfName(svc.prof)
                                if not cProf and type(svc.name) == "string" then
                                    local lowSvc = SafeTrimLower(svc.name)
                                    if string.find(lowSvc, "cook", 1, true) then cProf = "Cooking"
                                    elseif string.find(lowSvc, "fishing", 1, true) then cProf = "Fishing"
                                    elseif string.find(lowSvc, "first aid", 1, true) then cProf = "First Aid"
                                    else cProf = CanonicalizeProfName(svc.name) end
                                end
                                if cProf and CANON_PROFS_MAP[SafeTrimLower(cProf)] then
                                    profSet[cProf] = true
                                    local rsk = tonumber(svc.reqSkill) or 0
                                    if rsk > (maxReqByProf[cProf] or 0) then
                                        maxReqByProf[cProf] = rsk
                                    end
                                end
                            end
                        end
                        if next(profSet) ~= nil then
                            local liveKey = (type(tKey) == "string" and string.sub(tKey, 1, 8) == "trainer:")
                                and tKey
                                or string.format("trainer:%s::%s::%.1f::%.1f",
                                    SafeTrimLower(sData.name), SafeTrimLower(sData.zone), tonumber(sData.x), tonumber(sData.y))
                            if not byKey[liveKey] then
                                local tiersList = {}
                                for pName in pairs(profSet) do
                                    local mx = maxReqByProf[pName] or 75
                                    local capMax = (mx >= 200) and 300 or ((mx >= 125) and 225 or ((mx >= 50) and 150 or 75))
                                    local tierName = (capMax >= 300) and "Artisan" or ((capMax >= 225) and "Expert" or ((capMax >= 150) and "Journeyman" or "Apprentice"))
                                    local reqMinSk = (tierName == "Artisan") and ((pName == "Cooking" or pName == "Fishing" or pName == "First Aid") and 225 or 200)
                                        or ((tierName == "Expert") and 125 or ((tierName == "Journeyman") and 50 or 0))
                                    table.insert(tiersList, {
                                        profession = pName,
                                        tier = tierName,
                                        minSkill = reqMinSk,
                                        maxSkill = capMax,
                                    })
                                end
                                seenTrainerKey[liveKey] = true
                                if nid then seenTrainerNpcID[nid] = true end
                                seenTrainerNameZone[nzKey] = true
                                registerEntry({
                                    key = liveKey,
                                    kind = "trainer",
                                    npcID = nid,
                                    name = tostring(sData.name),
                                    zone = tostring(sData.zone),
                                    faction = "Neutral",
                                    mapID = tonumber(sData.mapID),
                                    x = tonumber(sData.x),
                                    y = tonumber(sData.y),
                                    tiers = tiersList,
                                    professions = profSet,
                                    catalog = false,
                                    sighted = true,
                                    lastSeen = tonumber(sData.lastSeen),
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    -- 3c. Verified WoW: Forever 1.60.1 Camp Feature Dungeon Blueprint & Unlock Pins (toggleable; skips nil custom dungeon coords)
    local PM = NS and NS.ProfessionMatrices
    if type(PM) == "table" and type(PM.CAMP_RECIPES) == "table" then
        local campGroups = {}
        local campOrder = {}
        for _, cr in ipairs(PM.CAMP_RECIPES) do
            if type(cr) == "table" and cr.zone and tonumber(cr.x) and tonumber(cr.y) then
                local locName = tostring(cr.dungeon or cr.npc or "Camp Unlock")
                local cKey = string.format("camp:%s::%s::%.1f::%.1f",
                    SafeTrimLower(locName), SafeTrimLower(cr.zone), tonumber(cr.x), tonumber(cr.y))
                local grp = campGroups[cKey]
                if not grp then
                    grp = {
                        key = cKey,
                        kind = "camp",
                        name = locName,
                        zone = tostring(cr.zone),
                        subzone = cr.dungeon and tostring(cr.dungeon) or nil,
                        faction = tostring(cr.faction or "Neutral"),
                        x = tonumber(cr.x),
                        y = tonumber(cr.y),
                        recipes = {},
                        professions = {},
                        catalog = true,
                        sighted = false,
                        note = "WoW: Forever Camp Feature Blueprints (Click to set waypoint)",
                    }
                    campGroups[cKey] = grp
                    table.insert(campOrder, grp)
                end
                if cr.prof then grp.professions[cr.prof] = true end
                table.insert(grp.recipes, cr)
            end
        end
        for _, grp in ipairs(campOrder) do
            registerEntry(grp)
        end
    end

    -- 4. Optional user-added custom pin overrides in SavedVariables (WOWEngineDB.mapPins.overrides)
    if type(cfg.overrides) == "table" then
        for ovKey, ov in pairs(cfg.overrides) do
            if type(ov) == "table" and ov.custom == true and not byKey[ovKey]
                and type(ov.name) == "string" and type(ov.zone) == "string" and tonumber(ov.x) and tonumber(ov.y) then
                registerEntry({
                    key = tostring(ovKey),
                    kind = (ov.kind == "trainer") and "trainer" or "vendor",
                    npcID = tonumber(ov.npcID),
                    name = ov.name,
                    zone = ov.zone,
                    faction = tostring(ov.faction or "Neutral"),
                    mapID = tonumber(ov.mapID),
                    x = tonumber(ov.x),
                    y = tonumber(ov.y),
                    recipes = type(ov.recipes) == "table" and ov.recipes or {},
                    tiers = type(ov.tiers) == "table" and ov.tiers or {},
                    professions = type(ov.professions) == "table" and ov.professions or {},
                    catalog = false,
                    sighted = true,
                    overrideNote = ov.note,
                })
            end
        end
    end

    MP.entries = list
    MP.entriesByKey = byKey
    MP.entriesByNpcID = byNpcID
    MP.entriesByName = byName
    MP._entriesRev = (MP._entriesRev or 0) + 1
    MP._minimapZoneCache = nil
    MP._lastMinimapState = nil
    return list
end

-- Data-model faction eligibility (used by minimap-range analysis even when visual pins are toggled off)
function MP:IsEntryEligibleForFaction(entry)
    if type(entry) ~= "table" then return false end
    local cfg = MP:GetConfig()
    if not cfg.showOppositeFaction then
        local _, playerFaction = GetContextKeysSafe()
        if entry.faction and entry.faction ~= "Neutral" and playerFaction and playerFaction ~= "Neutral" and entry.faction ~= playerFaction then
            return false
        end
    end
    return true
end

local function IsLimitedSupplyAllowed()
    return (type(WOWEngineDB) == "table" and WOWEngineDB.showLimitedSupplyVendors == true)
end

local function IsEventRecipesAllowed(eventName)
    if NS and type(NS.IsSeasonalEventAllowed) == "function" then
        return NS:IsSeasonalEventAllowed(eventName)
    end
    return (type(WOWEngineDB) == "table" and WOWEngineDB.showEventRecipes == true)
end

-- Visual pin visibility check: ONLY controlled by user toggles (NEVER hides unvisited/unsighted entries!)
function MP:IsEntryVisibleByToggles(entry)
    if not MP:IsEntryEligibleForFaction(entry) then return false end
    local cfg = MP:GetConfig()
    if entry.kind == "vendor" and not cfg.showVendors then return false end
    if entry.kind == "vendor" and entry.limitedSupply == true and not IsLimitedSupplyAllowed() then return false end
    if entry.kind == "vendor" and type(entry.event) == "string" and entry.event ~= "" and not IsEventRecipesAllowed(entry.event) then return false end
    if entry.kind == "trainer" and not cfg.showTrainers then return false end
    if entry.kind == "camp" and not cfg.showCampFeatures then return false end
    return true
end

-- ============================================================
-- VENDOR & TRAINER RECIPE / SKILL ANALYSIS ENGINE
-- Evaluates known state, bag/bank ownership, required skill level,
-- and local SavedVariables overrides.
-- ============================================================
-- ERR-083: Recipes auto-granted automatically when learning Apprentice (verified WoW: Forever 1.60.1.71139 Mastercraft t="start").
-- Never flag these as trainable at a trainer (prevents false Cooking skill-1 popup before Spiced Wolf Meat at skill 10!).
local AUTO_GRANTED_STARTER_RECIPES = {
    ["rough sharpening stone"]        = true,
    ["charred wolf meat"]             = true,
    ["herb baked egg"]                = true,
    ["roasted boar meat"]             = true,
    ["basic campfire"]                = true,
    ["runed copper rod"]              = true,
    ["enchant bracer - minor health"] = true,
    ["rough blasting powder"]         = true,
    ["linen bandage"]                 = true,
    ["light armor kit"]               = true,
    ["bolt of linen cloth"]           = true,
}
local AUTO_GRANTED_STARTER_SPELLS = {
    [2660]    = true, -- Rough Sharpening Stone (Blacksmithing)
    [2538]    = true, -- Charred Wolf Meat (Cooking)
    [8604]    = true, -- Herb Baked Egg (Cooking)
    [2540]    = true, -- Roasted Boar Meat (Cooking)
    [818]     = true, -- Basic Campfire (Cooking)
    [1229737] = true, -- Basic Campfire (WoW: Forever Cooking)
    [7421]    = true, -- Runed Copper Rod (Enchanting)
    [7418]    = true, -- Enchant Bracer - Minor Health (Enchanting)
    [3918]    = true, -- Rough Blasting Powder (Engineering)
    [3275]    = true, -- Linen Bandage (First Aid)
    [2152]    = true, -- Light Armor Kit (Leatherworking)
    [2963]    = true, -- Bolt of Linen Cloth (Tailoring)
}

local function IsAutoGrantedStarterRecipe(rec)
    if type(rec) ~= "table" then return false end
    if rec.autoLearned == true then return true end
    local sid = tonumber(rec.spellID)
    if sid and AUTO_GRANTED_STARTER_SPELLS[sid] then return true end
    local lowN = SafeTrimLower(rec.name)
    if lowN ~= "" then
        if AUTO_GRANTED_STARTER_RECIPES[lowN] then return true end
        local stripped = string.gsub(lowN, "^[a-z]+:%s*", "")
        if stripped ~= "" and AUTO_GRANTED_STARTER_RECIPES[stripped] then return true end
    end
    return false
end

-- ERR-084: Canonical WoW: Forever 1.60.1.71139 minimum profession skill requirement per tier
local function GetRequiredSkillForTier(profName, tierName)
    if tierName == "Journeyman" then return 50 end
    if tierName == "Expert" then return 125 end
    if tierName == "Artisan" then
        if profName == "Cooking" or profName == "Fishing" or profName == "First Aid" then
            return 225
        end
        return 200
    end
    return 0
end

-- ERR-082: Verified WoW: Forever 1.60.1.71139 tier character-level requirements across all 12 professions
local function GetRequiredLevelForTier(profName, tierName)
    local isGather = (profName == "Herbalism" or profName == "Mining" or profName == "Skinning")
    local isFishing = (profName == "Fishing")
    local isSecond = (profName == "Cooking" or profName == "First Aid")
    if tierName == "Apprentice" then return (isGather or isSecond) and 1 or 5 end
    if tierName == "Journeyman" then return (isGather or isSecond) and 1 or 10 end
    if tierName == "Expert" then
        if isSecond then return 1 end
        if isGather then return 10 end
        return 20 -- Crafting + Fishing (Book requires Lv 20 & Skill 125)
    end
    if tierName == "Artisan" then
        if isGather then return 25 end
        return 35 -- Crafting + Fishing + Cooking + First Aid
    end
    return 1
end

function MP:AnalyzeVendorEntry(entry, opts)
    if type(entry) ~= "table" then return nil end
    local VRA = NS and NS.VendorRecipeAlert
    local playerName = (C and type(C.GetPlayerName) == "function" and C.GetPlayerName()) or "Player"
    local playerProfs = GetPlayerAllProfessionsSafe()
    local ov = MP:GetEntryOverride(entry)
    local recipeOvs = (type(ov) == "table" and type(ov.recipes) == "table") and ov.recipes or nil

    -- Merge catalog/sighted recipes with any local SavedVariables extraRecipes override
    local allRecipes = {}
    local seenRecKeys = {}
    local function pushRec(r)
        if type(r) ~= "table" or not r.name then return end
        local rk = SafeTrimLower(r.name)
        if rk == "" or seenRecKeys[rk] then return end
        seenRecKeys[rk] = true
        table.insert(allRecipes, r)
    end
    if type(entry.recipes) == "table" then
        for _, r in ipairs(entry.recipes) do pushRec(r) end
    end
    if type(ov) == "table" and type(ov.extraRecipes) == "table" then
        for _, r in ipairs(ov.extraRecipes) do pushRec(r) end
    end

    local result = {
        kind = "vendor",
        entryKey = entry.key,
        analyzedAt = SafeTime(),
        source = (type(opts) == "table" and opts.source) or "analysis",
        total = 0,
        matchingTotal = 0,
        known = 0,
        missingToBuy = {},
        ownedUnlearned = {},
        unscanned = {},
        knownList = {},
        allItems = {},
        status = "catalog",
        summary = "Catalog Vendor",
        overrideNote = (type(ov) == "table" and ov.note) or entry.overrideNote,
        overrideIgnored = (type(ov) == "table" and ov.ignored == true) or false,
    }

    for _, rawRec in ipairs(allRecipes) do
        local rk = SafeTrimLower(rawRec.name)
        local rOv = recipeOvs and (recipeOvs[rawRec.itemID] or recipeOvs[tostring(rawRec.itemID or "")] or recipeOvs[rk]) or nil
        local effectiveReqSkill = (type(rOv) == "table" and tonumber(rOv.reqSkill)) or tonumber(rawRec.reqSkill)
        local effectiveProf = CanonicalizeProfName((type(rOv) == "table" and rOv.prof) or rawRec.prof)
        local rec = {
            name = rawRec.name,
            itemID = tonumber(rawRec.itemID),
            spellID = tonumber(rawRec.spellID),
            prof = effectiveProf,
            reqSkill = effectiveReqSkill,
            event = rawRec.event,
            eventNote = rawRec.eventNote,
            limitedStock = rawRec.limitedStock == true or nil,
        }

        local hasProf = (not rec.prof) or (playerProfs[rec.prof] ~= nil)
        local curSkill = rec.prof and tonumber(playerProfs[rec.prof]) or nil
        local status = "unscanned"
        if type(rOv) == "table" and rOv.known == true then
            status = "known"
        elseif type(rOv) == "table" and rOv.ignored == true then
            status = "ignored"
        elseif VRA and type(VRA.GetCharRecipeStatus) == "function" then
            local okS, st = pcall(VRA.GetCharRecipeStatus, VRA, playerName, rec)
            if okS and type(st) == "string" then status = st end
        end
        -- ERR-085: For the active player, NEVER silently drop unscanned matching-profession vendor recipes!
        -- Verify live via IsConfirmedKnownOnActiveChar (spell + live tooltip + cap books) and alert regardless of level/skill/rep!
        if hasProf and status == "unscanned" and VRA and type(VRA.IsConfirmedKnownOnActiveChar) == "function" then
            local okK, isKnownNow = pcall(VRA.IsConfirmedKnownOnActiveChar, VRA, playerName, rec)
            if okK and isKnownNow == true then
                status = "known"
            else
                status = "unknown"
            end
        end

        local locLabel = nil
        if status ~= "known" and status ~= "ignored" and C and type(C.GetOwnedItemLocation) == "function" then
            local okL, _, _, loc = pcall(C.GetOwnedItemLocation, playerName, rec.itemID, rec.name)
            if okL and type(loc) == "string" and loc ~= "" then
                locLabel = loc
            end
        end

        local skillNote = ""
        if VRA and type(VRA.FormatRecipeSkillNote) == "function" then
            local okN, note = pcall(VRA.FormatRecipeSkillNote, VRA, playerName, rec, playerProfs, locLabel)
            if okN and type(note) == "string" then skillNote = note end
        elseif effectiveReqSkill and effectiveReqSkill > 0 then
            if locLabel then
                skillNote = string.format("Already owned in %s — requires Skill %d", locLabel, effectiveReqSkill)
            elseif curSkill then
                skillNote = string.format("Requires %s %d (have %d)", tostring(rec.prof or "Skill"), effectiveReqSkill, curSkill)
            else
                skillNote = string.format("Requires %s %d", tostring(rec.prof or "Skill"), effectiveReqSkill)
            end
        end

        local learnableNow = (curSkill ~= nil) and (not effectiveReqSkill or curSkill >= effectiveReqSkill)
        local itemDetail = {
            rec = rec,
            hasProf = hasProf,
            curSkill = curSkill,
            status = status,
            ownedLoc = locLabel,
            skillNote = skillNote,
            learnableNow = learnableNow,
        }
        table.insert(result.allItems, itemDetail)
        result.total = result.total + 1

        if hasProf and status ~= "ignored" then
            result.matchingTotal = result.matchingTotal + 1
            if status == "known" then
                result.known = result.known + 1
                table.insert(result.knownList, itemDetail)
            elseif locLabel then
                table.insert(result.ownedUnlearned, itemDetail)
            elseif status == "unknown" then
                table.insert(result.missingToBuy, itemDetail)
            else
                table.insert(result.unscanned, itemDetail)
            end
        end
    end

    if result.overrideIgnored then
        result.status = "catalog"
        result.summary = "Ignored via local override"
    elseif #result.missingToBuy > 0 then
        result.status = "actionable"
        result.summary = string.format("%d unlearned recipe%s to buy", #result.missingToBuy, (#result.missingToBuy == 1) and "" or "s")
    elseif #result.ownedUnlearned > 0 then
        result.status = "owned"
        result.summary = string.format("%d unlearned already in Bag/Bank", #result.ownedUnlearned)
    elseif result.matchingTotal > 0 and result.known >= result.matchingTotal then
        result.status = "known"
        result.summary = string.format("All %d matching recipe%s known", result.known, (result.known == 1) and "" or "s")
    elseif #result.unscanned > 0 then
        result.status = "catalog"
        result.summary = string.format("%d recipe%s (open TradeSkill to verify)", #result.unscanned, (#result.unscanned == 1) and "" or "s")
    else
        result.status = "catalog"
        result.summary = string.format("%d catalog recipe%s", result.total, (result.total == 1) and "" or "s")
    end

    MP.analysisCache[entry.key] = result

    -- When triggered from minimap range, persist passive sighting & optionally show visual recipe alert.
    -- FU-125: For multiSpawn rare vendors (e.g. Pexmit 266901) not yet spotted live, walking near the default
    -- pre-sighting fallback pin does NOT mean the NPC spawned there — wait for a real vignette/unit/merchant sighting.
    local isUnconfirmedMultiSpawnRange = (entry.multiSpawn == true and entry.dynamicSpawn ~= true
        and (type(opts) ~= "table" or not opts.source or opts.source == "minimap_range"))
    if type(opts) == "table" and opts.triggerAlert and not result.overrideIgnored and not isUnconfirmedMultiSpawnRange then
        local vendorInfo = {
            npcID = entry.npcID,
            name = entry.name,
            zone = entry.zone,
            subzone = entry.subzone,
            isFavorHub = entry.isFavorHub == true or nil,
            repFaction = entry.repFaction,
            repFactionID = entry.repFactionID,
            repNote = entry.repNote,
            currency = entry.currency,
            faction = entry.faction,
            mapID = entry.mapID,
            x = entry.x,
            y = entry.y,
        }
        if VRA and type(VRA.RecordPassiveRangeVendor) == "function" then
            pcall(VRA.RecordPassiveRangeVendor, VRA, vendorInfo, allRecipes, opts.source or "minimap_range")
        end

        if #result.missingToBuy > 0 and (not WOWEngineDB or WOWEngineDB.vendorRecipeAlertEnabled ~= false)
            and (entry.limitedSupply ~= true or IsLimitedSupplyAllowed()) then
            local cfg = MP:GetConfig()
            local now = SafeTime()
            local lastAlert = MP.rangeAlertCooldowns[entry.key] or 0
            local muted = MP.mutedKeys[entry.key]
                or (NS.Mutes and type(NS.Mutes.IsMuted) == "function" and NS.Mutes:IsMuted(entry.key, entry.npcID, entry.zone))
                or (entry.npcID and VRA and VRA.mutedNPCs and VRA.mutedNPCs[entry.npcID])
            if cfg.minimapAlerts and not muted and (now - lastAlert) >= MP.RANGE_ALERT_COOLDOWN then
                MP.rangeAlertCooldowns[entry.key] = now
                if VRA and type(VRA.ShowAlert) == "function" then
                    local missingRecs = {}
                    for _, item in ipairs(result.missingToBuy) do
                        local effEv = (type(item.rec) == "table" and item.rec.event) or entry.event
                        local evBlocked = (type(effEv) == "string" and effEv ~= "" and not IsEventRecipesAllowed(effEv))
                        if not evBlocked then
                            table.insert(missingRecs, item.rec)
                        end
                    end
                    if #missingRecs > 0 then
                        pcall(VRA.ShowAlert, VRA, vendorInfo, missingRecs, opts.unit)
                    end
                end
            end
        end
    end

    return result
end

function MP:AnalyzeTrainerEntry(entry, opts)
    if type(entry) ~= "table" then return nil end
    local playerProfs = GetPlayerAllProfessionsSafe()
    local primaryCount = GetPlayerPrimaryCountSafe(playerProfs)
    local playerLevel = GetPlayerLevelSafe()
    local playerName = (C and type(C.GetPlayerName) == "function" and C.GetPlayerName()) or "Player"
    local ov = MP:GetEntryOverride(entry)

    local result = {
        kind = "trainer",
        entryKey = entry.key,
        analyzedAt = SafeTime(),
        source = (type(opts) == "table" and opts.source) or "analysis",
        trainableTiers = {},
        trainableRecipes = {},
        upcomingTiers = {},
        maxedTiers = {},
        otherTiers = {},
        availableServices = {},
        ownedBooks = {},
        status = "catalog",
        summary = "Profession Trainer",
        overrideNote = (type(ov) == "table" and ov.note) or entry.overrideNote,
        overrideIgnored = (type(ov) == "table" and ov.ignored == true) or false,
    }

    local playerCaps = {}
    if C and type(C.GetPlayerProfessionCaps) == "function" then
        local okC, cTbl = pcall(C.GetPlayerProfessionCaps)
        if okC and type(cTbl) == "table" then
            for k, v in pairs(cTbl) do
                local ck = CanonicalizeProfName(k)
                if ck and type(v) == "table" then playerCaps[ck] = v end
            end
        end
    end

    local isSecondary = { Cooking = true, Fishing = true, ["First Aid"] = true }
    -- Pre-read live trainer scan so we can also respect liveTrainerVerifiedZero for tiers
    local trainerDBPre = GetTrainerCatalogDB()
    local charScanPre = GetCharTrainerScanDB(playerName)
    local charNpcScanPre = charScanPre and (charScanPre[entry.key] or charScanPre[SafeTrimLower(entry.name)]) or nil
    local liveTrainerVerifiedZeroPre = false
    if type(charNpcScanPre) == "table" and charNpcScanPre.liveAvailableCount == 0 and type(charNpcScanPre.skillSig) == "string" then
        local sigPartsPre = {}
        for pK, pV in pairs(playerProfs) do
            table.insert(sigPartsPre, tostring(pK) .. "=" .. tostring(tonumber(pV) or 0))
        end
        table.sort(sigPartsPre)
        local curSigPre = tostring(playerLevel) .. "|" .. table.concat(sigPartsPre, ",")
        if charNpcScanPre.skillSig == curSigPre then
            liveTrainerVerifiedZeroPre = true
        end
    end

    local seenTierKey = {}
    if type(entry.tiers) == "table" and entry.trainerExclusiveOnly ~= true then
        for _, t in ipairs(entry.tiers) do
            if type(t) == "table" and t.profession then
                local tk = tostring(t.profession) .. ":" .. tostring(t.tier)
                if not seenTierKey[tk] then
                    seenTierKey[tk] = true
                    local cProf = CanonicalizeProfName(t.profession) or t.profession
                    local capRec = playerCaps[cProf]
                    local curSkill = (type(capRec) == "table" and tonumber(capRec.rank)) or tonumber(playerProfs[cProf])
                    local curMaxRank = (type(capRec) == "table" and tonumber(capRec.maxRank)) or 0
                    -- ERR-084: Always enforce canonical Forever 1.60.1.71139 tier minSkill (50/125/200/225) & reqLevel!
                    local minSk = math.max(tonumber(t.minSkill) or 0, GetRequiredSkillForTier(cProf, t.tier))
                    local maxSk = tonumber(t.maxSkill) or 300
                    local reqLv = GetRequiredLevelForTier(cProf, t.tier)
                    local isBookOrQuestTier = isSecondary[cProf] and (t.tier == "Expert" or t.tier == "Artisan")
                    local info = {
                        profession = cProf,
                        tier = t.tier,
                        minSkill = minSk,
                        maxSkill = maxSk,
                        reqLevel = reqLv,
                        curSkill = curSkill,
                        curMaxRank = curMaxRank,
                    }

                    if curSkill ~= nil then
                        -- Suppress already-trained tiers once the player's trained skill cap (maxRank) or skill meets maxSk!
                        if curSkill >= maxSk or curMaxRank >= maxSk then
                            info.state = "maxed"
                            info.note = string.format("%s %s -- Already Trained (%d/%d)", cProf, t.tier, curSkill, math.max(curMaxRank, maxSk))
                            table.insert(result.maxedTiers, info)
                        elseif (not isBookOrQuestTier) and (not liveTrainerVerifiedZeroPre) and curSkill >= minSk and playerLevel >= reqLv and curMaxRank < maxSk then
                            info.state = "trainable"
                            info.note = string.format("%s %s -- Trainable now! (Skill %d/%d -> cap %d)", cProf, t.tier, curSkill, curMaxRank > 0 and curMaxRank or minSk, maxSk)
                            table.insert(result.trainableTiers, info)
                        else
                            info.state = "upcoming"
                            if curSkill < minSk then
                                info.note = string.format("%s %s -- Upcoming (need Skill %d, have %d)", cProf, t.tier, minSk, curSkill)
                            else
                                info.note = string.format("%s %s -- Upcoming (need Lv %d, have Lv %d)", cProf, t.tier, reqLv, playerLevel)
                            end
                            table.insert(result.upcomingTiers, info)
                        end
                    else
                        if t.tier == "Apprentice" and (not liveTrainerVerifiedZeroPre) and playerLevel >= reqLv and (isSecondary[cProf] or primaryCount < 2) then
                            info.state = "learnable_new"
                            info.note = string.format("%s Apprentice -- Can learn new profession (Lv %d+)", cProf, reqLv)
                            table.insert(result.trainableTiers, info)
                        else
                            info.state = "other"
                            info.note = string.format("%s %s (Skill %d-%d, Lv %d+)", cProf, t.tier, minSk, maxSk, reqLv)
                            table.insert(result.otherTiers, info)
                        end
                    end
                end
            end
        end
    end

    -- Check live-scanned trainer services (from TRAINER_SHOW / TRAINER_UPDATE) + local SavedVariables overrides
    local trainerDB = GetTrainerCatalogDB()
    local savedNpc = trainerDB[entry.key] or trainerDB[SafeTrimLower(entry.name)]
    local charScan = GetCharTrainerScanDB(playerName)
    local charNpcScan = charScan and (charScan[entry.key] or charScan[SafeTrimLower(entry.name)]) or nil
    local serviceList = {}
    if type(charNpcScan) == "table" and type(charNpcScan.services) == "table" then
        for _, svc in ipairs(charNpcScan.services) do table.insert(serviceList, svc) end
    elseif type(savedNpc) == "table" and type(savedNpc.services) == "table" then
        for _, svc in ipairs(savedNpc.services) do table.insert(serviceList, svc) end
    end
    if type(ov) == "table" and type(ov.extraTrainings) == "table" then
        for _, svc in ipairs(ov.extraTrainings) do table.insert(serviceList, svc) end
    end

    local VRA = NS and NS.VendorRecipeAlert
    local VALID_TRAINER_CAT = { available = true, unavailable = true, used = true, header = true }
    local singleTrainerProf = InferSingleTrainerProfession(entry)
    local seenAvailNames = {}
    local resolvedLiveNames = {}
    for _, svc in ipairs(serviceList) do
        if type(svc) == "table" and type(svc.name) == "string" and svc.name ~= "" then
            -- ERR-063: Normalize cached WoW: Forever 1.60.1 rows where GetTrainerServiceInfo returned (name, status, icon)
            local effStatus = svc.status
            if not VALID_TRAINER_CAT[effStatus] and VALID_TRAINER_CAT[svc.subText] then
                effStatus = svc.subText
            end
            if effStatus ~= "header" then
                local lowSvcName = SafeTrimLower(svc.name)
                -- ERR-082: Record every live-scanned service (available, used, or unavailable) so static PM.TRAINER_RECIPES
                -- NEVER re-injects a recipe the player just trained ("used") or cannot yet train ("unavailable")!
                if lowSvcName ~= "" and (effStatus == "used" or effStatus == "unavailable" or effStatus == "available") then
                    resolvedLiveNames[lowSvcName] = true
                    local strippedSvc = string.gsub(lowSvcName, "^[a-z]+:%s*", "")
                    if strippedSvc ~= "" then resolvedLiveNames[strippedSvc] = true end
                end
                local svcProf = CanonicalizeProfName(svc.prof) or InferProfessionFromServiceName(svc.name) or singleTrainerProf
                local svcReq = tonumber(svc.reqSkill)
                local playerSkillForSvc = svcProf and tonumber(playerProfs[svcProf]) or nil
                local isApprenticeUnlock = IsApprenticeProfServiceName(svc.name)
                local meetsProfSkill = false
                if not svcProf then
                    -- Class / Weapon / Riding trainer service (non-profession)
                    meetsProfSkill = true
                elseif PRIMARY_PROFS_SET[svcProf] then
                    -- ERR-074: Strict 2-Primary-Profession Cap Guard — NEVER alert unlearned primary professions (or Apprentice unlocks) at >= 2/2 primary slots!
                    if playerSkillForSvc ~= nil then
                        meetsProfSkill = (not isApprenticeUnlock) and (not svcReq or playerSkillForSvc >= svcReq)
                    else
                        meetsProfSkill = (primaryCount < 2) and isApprenticeUnlock
                    end
                elseif SECONDARY_PROFS_SET[svcProf] then
                    -- Secondary professions (Cooking, First Aid, Fishing) do NOT count toward the 2-primary cap
                    if playerSkillForSvc ~= nil then
                        meetsProfSkill = (not isApprenticeUnlock) and (not svcReq or playerSkillForSvc >= svcReq)
                    else
                        meetsProfSkill = isApprenticeUnlock
                    end
                else
                    meetsProfSkill = (playerSkillForSvc ~= nil and (not svcReq or playerSkillForSvc >= svcReq))
                end
                local alreadyKnown = (effStatus == "used")
                if not alreadyKnown and VRA and type(VRA.GetCharRecipeStatus) == "function" then
                    local okK, st = pcall(VRA.GetCharRecipeStatus, VRA, playerName, svc.name, svc.spellID, svc.itemID, svcProf or svc.prof)
                    if okK and st == "known" then alreadyKnown = true end
                end
                if not alreadyKnown and meetsProfSkill then
                    local locLabel = nil
                    if C and type(C.GetOwnedItemLocation) == "function" then
                        local okL, _, _, loc = pcall(C.GetOwnedItemLocation, playerName, svc.itemID, svc.name)
                        if okL and type(loc) == "string" and loc ~= "" then locLabel = loc end
                    end
                    if locLabel then
                        table.insert(result.ownedBooks, { name = svc.name, locLabel = locLabel, reqSkill = svcReq, prof = svcProf or svc.prof })
                    elseif effStatus == "available" or (effStatus == nil and playerSkillForSvc ~= nil) then
                        if not seenAvailNames[lowSvcName] then
                            seenAvailNames[lowSvcName] = true
                            table.insert(result.availableServices, svc)
                        end
                    end
                end
            end
        end
    end

    -- ERR-063 / ERR-082: Also check verified ProfessionMatrices.TRAINER_RECIPES for trainable recipes at this trainer's skill tier
    -- (skip when a live Blizzard Trainer scan at this exact player skill signature confirmed 0 available services!).
    local liveTrainerVerifiedZero = false
    if type(charNpcScan) == "table" and charNpcScan.liveAvailableCount == 0 and type(charNpcScan.skillSig) == "string" then
        local sigParts = {}
        for pK, pV in pairs(playerProfs) do
            table.insert(sigParts, tostring(pK) .. "=" .. tostring(tonumber(pV) or 0))
        end
        table.sort(sigParts)
        local curSig = tostring(playerLevel) .. "|" .. table.concat(sigParts, ",")
        if charNpcScan.skillSig == curSig then
            liveTrainerVerifiedZero = true
        end
    end
    local PM = NS and NS.ProfessionMatrices
    if (not liveTrainerVerifiedZero) and type(PM) == "table" and type(PM.TRAINER_RECIPES) == "table" and VRA and type(VRA.GetCharRecipeStatus) == "function" then
        local maxSkillByProf = {}
        if type(entry.tiers) == "table" then
            for _, t in ipairs(entry.tiers) do
                if type(t) == "table" and t.profession then
                    local cProf = CanonicalizeProfName(t.profession) or t.profession
                    local mx = tonumber(t.maxSkill) or 75
                    if mx > (maxSkillByProf[cProf] or 0) then
                        maxSkillByProf[cProf] = mx
                    end
                end
            end
        end
        local entryNpcID = tonumber(entry.npcID)
        local entryNameLow = SafeTrimLower(entry.name)
        local entryFac = tostring(entry.faction or "Neutral")
        for _, rec in ipairs(PM.TRAINER_RECIPES) do
            if type(rec) == "table" and type(rec.name) == "string" and rec.prof then
                local evBlocked = (type(rec.event) == "string" and rec.event ~= "" and not IsEventRecipesAllowed(rec.event))
                local cProf = CanonicalizeProfName(rec.prof) or rec.prof
                local trainerCap = maxSkillByProf[cProf]
                local curSk = tonumber(playerProfs[cProf])
                local reqSk = tonumber(rec.reqSkill) or 1
                -- ERR-076: Restrict exclusive trainer-specific recipes (e.g. Barbecued Buzzard Wing on Slagg 2818) strictly to their exact NPC,
                -- and ensure exclusive-only trainers never alert generic trainer recipes.
                local exclusiveMatch = true
                if rec.exclusiveTrainer == true then
                    local idOk = (tonumber(rec.npcID) ~= nil and entryNpcID ~= nil and tonumber(rec.npcID) == entryNpcID)
                    local nameOk = (type(rec.npc) == "string" and rec.npc ~= "" and SafeTrimLower(rec.npc) == entryNameLow)
                    local facOk = (not rec.faction or rec.faction == "Neutral" or entryFac == "Neutral" or rec.faction == entryFac)
                    exclusiveMatch = (idOk or nameOk) and facOk
                elseif entry.trainerExclusiveOnly == true then
                    exclusiveMatch = false
                end
                if not evBlocked and exclusiveMatch and (not IsAutoGrantedStarterRecipe(rec)) and trainerCap and curSk and curSk >= reqSk and reqSk <= trainerCap then
                    local lowN = SafeTrimLower(rec.name)
                    local strippedN = string.gsub(lowN, "^[a-z]+:%s*", "")
                    local liveAuthoritative = resolvedLiveNames[lowN] or (strippedN ~= "" and resolvedLiveNames[strippedN])
                    if not seenAvailNames[lowN] and not liveAuthoritative then
                        local okSt, st = pcall(VRA.GetCharRecipeStatus, VRA, playerName, rec)
                        if okSt and st == "unknown" then
                            seenAvailNames[lowN] = true
                            table.insert(result.trainableRecipes, rec)
                        end
                    end
                end
            end
        end
    end

    if result.overrideIgnored then
        result.status = "catalog"
        result.summary = "Ignored via local override"
    elseif #result.availableServices > 0 or #result.trainableRecipes > 0 then
        local totalRecs = #result.availableServices + #result.trainableRecipes
        result.status = "trainable"
        result.summary = string.format("%d trainable recipe/skill%s ready", totalRecs, (totalRecs == 1) and "" or "s")
    elseif #result.trainableTiers > 0 then
        result.status = "trainable"
        result.summary = result.trainableTiers[1].note or "Training available"
    elseif #result.ownedBooks > 0 then
        result.status = "owned"
        result.summary = string.format("%d training book%s owned in Bag/Bank", #result.ownedBooks, (#result.ownedBooks == 1) and "" or "s")
    elseif #result.upcomingTiers > 0 then
        result.status = "upcoming"
        result.summary = result.upcomingTiers[1].note or "Upcoming training tier"
    elseif #result.maxedTiers > 0 then
        result.status = "known"
        result.summary = "Profession tier already surpassed"
    else
        result.status = "catalog"
        local pNames = {}
        if type(entry.professions) == "table" then
            for p in pairs(entry.professions) do table.insert(pNames, p) end
        end
        table.sort(pNames)
        result.summary = (#pNames > 0) and (table.concat(pNames, ", ") .. " Trainer") or "Profession Trainer"
    end

    MP.analysisCache[entry.key] = result

    local actionable = (not result.overrideIgnored) and ((#result.availableServices > 0) or (#result.trainableRecipes > 0) or (#result.trainableTiers > 0))
    -- ERR-082: ALWAYS sync/auto-close any currently visible/queued Trainer Nearby alert for this trainer
    -- (even when opts.triggerAlert == false during TRAINER_SHOW / TRAINER_UPDATE / SKILL_LINES_CHANGED)!
    if type(MP.SyncVisibleTrainerAlert) == "function" then
        MP:SyncVisibleTrainerAlert(entry, result, actionable)
    end

    if type(opts) == "table" and opts.triggerAlert and not result.overrideIgnored then
        if actionable then
            local cfg = MP:GetConfig()
            local now = SafeTime()
            local lastAlert = MP.rangeAlertCooldowns[entry.key] or 0
            local trainerMuted = MP.mutedKeys[entry.key]
                or (NS.Mutes and type(NS.Mutes.IsMuted) == "function" and NS.Mutes:IsMuted(entry.key, entry.npcID, entry.zone))
            if cfg.minimapAlerts and not trainerMuted and (now - lastAlert) >= MP.RANGE_ALERT_COOLDOWN then
                MP.rangeAlertCooldowns[entry.key] = now
                MP:ShowTrainerRangeAlert(entry, result)
            end
        end
    end

    return result
end

function MP:AnalyzeCampEntry(entry, opts)
    if type(entry) ~= "table" then return nil end
    local PM = NS and NS.ProfessionMatrices
    local playerName = (C and type(C.GetPlayerName) == "function" and C.GetPlayerName()) or "Player"
    local playerProfs = GetPlayerAllProfessionsSafe()
    local result = {
        kind = "camp",
        allItems = {},
        knownCount = 0,
        ownedCount = 0,
        missingForProf = 0,
        status = "catalog",
        summary = "Camp Feature Blueprints",
    }
    for _, rec in ipairs(entry.recipes or {}) do
        if type(rec) == "table" then
            local hasProf = (rec.prof and (tonumber(playerProfs[rec.prof]) or 0) >= 1) and true or false
            local st = "unknown"
            local ownedLoc = nil
            if PM and type(PM.GetRecipeStatusForChar) == "function" then
                local okS, rSt, loc = pcall(PM.GetRecipeStatusForChar, PM, playerName, rec)
                if okS and type(rSt) == "string" then
                    st = rSt
                    ownedLoc = loc
                end
            end
            if st == "known" then
                result.knownCount = result.knownCount + 1
            elseif st == "owned" then
                result.ownedCount = result.ownedCount + 1
            elseif hasProf then
                result.missingForProf = result.missingForProf + 1
            end
            table.insert(result.allItems, { rec = rec, status = st, ownedLoc = ownedLoc, hasProf = hasProf })
        end
    end
    local tot = #result.allItems
    if result.missingForProf > 0 then
        result.status = "actionable"
        result.summary = string.format("%d Camp Blueprint(s) missing for your professions (%d/%d learned)", result.missingForProf, result.knownCount, tot)
    elseif result.ownedCount > 0 then
        result.status = "owned"
        result.summary = string.format("%d Camp Blueprint(s) owned in Bag/Bank (%d/%d learned)", result.ownedCount, result.knownCount, tot)
    elseif tot > 0 and result.knownCount >= tot then
        result.status = "known"
        result.summary = string.format("All %d Camp Blueprint(s) learned!", tot)
    else
        result.status = "catalog"
        result.summary = string.format("%d Forever Camp Blueprint drop(s)", tot)
    end
    MP.analysisCache[entry.key] = result
    return result
end

function MP:AnalyzeEntry(entry, opts)
    if type(entry) ~= "table" then return nil end
    if entry.kind == "vendor" then
        return MP:AnalyzeVendorEntry(entry, opts)
    elseif entry.kind == "camp" then
        return MP:AnalyzeCampEntry(entry, opts)
    else
        return MP:AnalyzeTrainerEntry(entry, opts)
    end
end

-- ============================================================
-- LIVE TRAINER WINDOW SCANNER (TRAINER_SHOW / TRAINER_UPDATE)
-- Pure read-only inspection (zero auto-training)
-- ============================================================
function MP:ScanOpenTrainer()
    if type(GetNumTrainerServices) ~= "function" or type(GetTrainerServiceInfo) ~= "function" then return end
    local okNum, num = pcall(GetNumTrainerServices)
    if not okNum or type(num) ~= "number" or num < 0 then return end

    local hasNpc = (UnitExists and UnitExists("npc")) and true or false
    -- ERR-082: When "Available Only" filter hides all learned recipes, num drops to 0 while npc is still open — do NOT early-return!
    if num == 0 and not hasNpc then return end

    local unit = hasNpc and "npc" or "target"
    local npcName = nil
    if UnitName and UnitExists then
        local okE, ex = pcall(UnitExists, unit)
        if okE and ex then
            local okN, n = pcall(UnitName, unit)
            if okN and type(n) == "string" and (not C or not C.IsSecret or not C.IsSecret(n)) then
                npcName = n
            end
        end
    end
    local npcID = nil
    if type(UnitGUID) == "function" then
        local okG, guid = pcall(UnitGUID, unit)
        if okG and type(guid) == "string" then
            npcID = ExtractNPCIDFromGUID(guid)
        end
    end

    local mapID, px, py, zoneName = MP:GetPlayerMapContext()
    local playerProfs = GetPlayerAllProfessionsSafe()
    local primaryCount = GetPlayerPrimaryCountSafe(playerProfs)
    local VALID_TRAINER_CAT = { available = true, unavailable = true, used = true, header = true }
    local services = {}
    local charServices = {}
    for i = 1, num do
        local okI, sName, arg2, arg3 = pcall(GetTrainerServiceInfo, i)
        if okI and type(sName) == "string" and sName ~= "" then
            -- ERR-063: WoW: Forever 1.60.1 (Interface 16001) returns (name, category, iconFileID). Detect status cleanly!
            local sSubText, sCategory
            if VALID_TRAINER_CAT[arg2] then
                sCategory = arg2
                sSubText = nil
            elseif VALID_TRAINER_CAT[arg3] then
                sSubText = type(arg2) == "string" and arg2 or nil
                sCategory = arg3
            else
                sSubText = type(arg2) == "string" and arg2 or nil
                sCategory = "available"
            end
            if sCategory ~= "header" then
                local reqSkill = nil
                local reqProf = nil
                if type(GetTrainerServiceSkillReq) == "function" then
                    local okSk, skName, skRank = pcall(GetTrainerServiceSkillReq, i)
                    if okSk and type(skName) == "string" and skName ~= "" then
                        reqProf = skName
                        reqSkill = tonumber(skRank)
                    end
                end
                local effProf = CanonicalizeProfName(reqProf) or InferProfessionFromServiceName(sName)
                local catRow = {
                    name = sName,
                    subText = sSubText,
                    status = tostring(sCategory or "available"),
                    prof = effProf or reqProf,
                    reqSkill = reqSkill,
                }
                table.insert(services, catRow)

                -- ERR-074: Filter out unlearnable primary-profession Apprentice/skills for this character when 2/2 primary slots are already full
                local charBlocked = false
                if effProf and PRIMARY_PROFS_SET[effProf] and playerProfs[effProf] == nil then
                    if primaryCount >= 2 or not IsApprenticeProfServiceName(sName) then
                        charBlocked = true
                    end
                end
                if not charBlocked then
                    table.insert(charServices, catRow)
                end
            end
        end
    end

    -- Match catalog entry or save under normalized trainer name
    local matchedEntry = nil
    if npcID and MP.entriesByNpcID[npcID] and MP.entriesByNpcID[npcID].kind == "trainer" then
        matchedEntry = MP.entriesByNpcID[npcID]
    elseif npcName then
        local cands = MP.entriesByName[SafeTrimLower(npcName)]
        if type(cands) == "table" then
            for _, cand in ipairs(cands) do
                if cand.kind == "trainer" and (not zoneName or EntryMatchesMap(cand, mapID, zoneName)) then
                    matchedEntry = cand
                    break
                end
            end
            matchedEntry = matchedEntry or cands[1]
        end
    end

    local liveAvailCount = 0
    for _, cs in ipairs(charServices) do
        if type(cs) == "table" and cs.status == "available" then
            local csProf = CanonicalizeProfName(cs.prof) or InferProfessionFromServiceName(cs.name)
            local csReq = tonumber(cs.reqSkill)
            local csCur = csProf and tonumber(playerProfs[csProf]) or nil
            local skillOk = (not csReq) or (csCur ~= nil and csCur >= csReq)
            local appOk = (not IsApprenticeProfServiceName(cs.name)) or (csCur == nil)
            if skillOk and appOk then
                liveAvailCount = liveAvailCount + 1
            end
        end
    end
    local sigParts = {}
    for pK, pV in pairs(playerProfs) do
        table.insert(sigParts, tostring(pK) .. "=" .. tostring(tonumber(pV) or 0))
    end
    table.sort(sigParts)
    local playerLvNow = (type(UnitLevel) == "function" and tonumber(UnitLevel("player"))) or 1
    local curSkillSig = tostring(playerLvNow) .. "|" .. table.concat(sigParts, ",")

    local storeKey = (matchedEntry and matchedEntry.key) or SafeTrimLower(npcName or "trainer")
    local trainerDB = GetTrainerCatalogDB()
    if #services > 0 or not trainerDB[storeKey] then
        trainerDB[storeKey] = {
            npcID = npcID,
            name = npcName or (matchedEntry and matchedEntry.name) or "Trainer",
            zone = zoneName or (matchedEntry and matchedEntry.zone) or "Unknown Zone",
            mapID = mapID,
            x = px or (matchedEntry and matchedEntry.x),
            y = py or (matchedEntry and matchedEntry.y),
            lastSeen = SafeTime(),
            services = services,
        }
    end
    local charScan = GetCharTrainerScanDB()
    charScan[storeKey] = {
        scannedAt = SafeTime(),
        services = charServices,
        liveAvailableCount = liveAvailCount,
        skillSig = curSkillSig,
    }

    if matchedEntry then
        matchedEntry.sighted = true
        matchedEntry.lastSeen = SafeTime()
        if npcID and not matchedEntry.npcID then
            matchedEntry.npcID = npcID
            MP.entriesByNpcID[npcID] = matchedEntry
        end
        MP:AnalyzeTrainerEntry(matchedEntry, { source = "trainer_open", triggerAlert = false })
        MP:RefreshAllPins()
    else
        -- ERR-063: Rebuild entries when a brand-new custom-zone profession trainer is opened
        MP:RebuildAndRefreshAll()
    end
    -- ERR-082 / FU-113: Re-evaluate active Trainer Nearby alert queue AND auto-clear completed trainer pin when 0 trainable left
    if liveAvailCount == 0 then
        local targetEntry = matchedEntry or { npcID = npcID, name = trainerName, mapID = liveMapID, x = liveX, y = liveY }
        if type(MP.CheckAndClearCompletedTrainerPin) == "function" then
            MP:CheckAndClearCompletedTrainerPin(targetEntry, 0)
        end
    end
    if type(MP.ReevaluateActiveTrainerAlerts) == "function" then
        MP:ReevaluateActiveTrainerAlerts()
    end
end

-- ============================================================
-- COMPACT VISUAL GUIDANCE BANNER FOR TRAINERS / TRACKED NPCS IN MINIMAP RANGE
-- (100% TOS-compliant: visual guidance + manual waypoint only)
-- FU-025: Closing/dismissing one card keeps remaining active entries visible until individually muted.
-- ============================================================
MP.activeTrainerAlerts = MP.activeTrainerAlerts or {}

local function IsTrainerEntryMuted(entry)
    if type(entry) ~= "table" then return false end
    if entry.key and MP.mutedKeys[entry.key] then return true end
    if NS.Mutes and type(NS.Mutes.IsMuted) == "function" then
        local m = NS.Mutes:IsMuted(entry.key, entry.npcID, entry.zone)
        if m then return true end
    end
    return false
end

local function RenderTopTrainerAlert()
    MP.activeTrainerAlerts = type(MP.activeTrainerAlerts) == "table" and MP.activeTrainerAlerts or {}
    for i = #MP.activeTrainerAlerts, 1, -1 do
        local item = MP.activeTrainerAlerts[i]
        if type(item) ~= "table" or type(item.entry) ~= "table" or IsTrainerEntryMuted(item.entry) then
            table.remove(MP.activeTrainerAlerts, i)
        end
    end

    local f = MP.trainerAlertFrame
    if #MP.activeTrainerAlerts == 0 then
        if f then
            f.activeEntryKey = nil
            f:Hide()
        end
        return
    end

    local top = MP.activeTrainerAlerts[1]
    local entry = top.entry
    local analysis = top.analysis or {}

    if NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup() then
        if f and f:IsShown() then f:Hide() end
        return
    end

    if not f then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", "WOWEngineTrainerRangeAlert", UIParent, template)
        f:SetSize(350, 118)
        f:SetPoint("TOP", UIParent, "TOP", 0, -142)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        ApplyBlueGoldBackdrop(f, 0.96)
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEngineTrainerRangeAlert") end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetPoint("TOPRIGHT", -32, -10)
        title:SetJustifyH("LEFT")
        f.title = title

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetSize(22, 22)
        closeBtn:SetPoint("TOPRIGHT", -3, -3)
        closeBtn:SetScript("OnClick", function()
            MP:DismissCurrentTrainerAlert()
        end)

        local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
        body:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -32)
        body:SetJustifyH("LEFT")
        body:SetHeight(42)
        f.body = body

        local pinBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        pinBtn:SetSize(112, 22)
        pinBtn:SetPoint("BOTTOMLEFT", 12, 10)
        FitButtonText(pinBtn, "Pin Waypoint", 6)
        f.pinBtn = pinBtn

        local muteBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        muteBtn:SetSize(112, 22)
        muteBtn:SetPoint("LEFT", pinBtn, "RIGHT", 8, 0)
        FitButtonText(muteBtn, "Mute...", 6)
        f.muteBtn = muteBtn

        local okBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        okBtn:SetSize(84, 22)
        okBtn:SetPoint("BOTTOMRIGHT", -12, 10)
        FitButtonText(okBtn, "Dismiss", 6)
        okBtn:SetScript("OnClick", function()
            MP:DismissCurrentTrainerAlert()
        end)

        MP.trainerAlertFrame = f
    end

    local queueTag = (#MP.activeTrainerAlerts > 1) and string.format(" |cffaaaaaa(1/%d)|r", #MP.activeTrainerAlerts) or ""
    f.title:SetText(string.format("|cff00aeffTrainer Nearby:|r |cffffd100%s|r%s", tostring(entry.name or "Trainer"), queueTag))
    local lines = {}
    local availCount = (type(analysis.availableServices) == "table" and #analysis.availableServices or 0)
        + (type(analysis.trainableRecipes) == "table" and #analysis.trainableRecipes or 0)
    if availCount > 0 then
        local sampleNames = {}
        for _, svc in ipairs(analysis.availableServices or {}) do
            if #sampleNames < 2 and svc.name then table.insert(sampleNames, tostring(svc.name)) end
        end
        for _, rec in ipairs(analysis.trainableRecipes or {}) do
            if #sampleNames < 2 and rec.name then table.insert(sampleNames, tostring(rec.name)) end
        end
        local sampleSuffix = (#sampleNames > 0) and (": " .. table.concat(sampleNames, ", ") .. ((availCount > #sampleNames) and "..." or "")) or ""
        table.insert(lines, string.format("|cff00ff00%d trainable recipe/skill(s) ready|r at %s (%.1f, %.1f)%s",
            availCount, tostring(entry.zone or ""), tonumber(entry.x) or 0, tonumber(entry.y) or 0, sampleSuffix))
    end
    if type(analysis.trainableTiers) == "table" then
        for i = 1, math.min(2, #analysis.trainableTiers) do
            table.insert(lines, "|cffffd100•|r " .. tostring(analysis.trainableTiers[i].note or ""))
        end
    end
    if #lines == 0 then
        table.insert(lines, tostring(analysis.summary or "Training available nearby."))
    end
    f.body:SetText(table.concat(lines, "\n"))

    f.pinBtn:SetScript("OnClick", function()
        if NS.WaveTracker and type(NS.WaveTracker.PlaceMapPin) == "function" then
            NS.WaveTracker:PlaceMapPin(entry.mapID, entry.x, entry.y, entry.zone,
                entry.name .. " (Trainer)", "|cffffd100" .. entry.name .. "|r", {
                    kind = "trainer",
                    npcID = entry.npcID,
                    npcName = entry.name,
                    entryKey = entry.key,
                })
        end
    end)
    f.muteBtn:SetScript("OnClick", function(self)
        if NS.Mutes and type(NS.Mutes.OpenDurationPicker) == "function" then
            NS.Mutes:OpenDurationPicker(self, {
                key = entry.key,
                label = entry.name or "Trainer",
                name = entry.name or "Trainer",
                kind = "trainer",
                npcID = entry.npcID,
                zone = entry.zone,
            }, function(_, scope)
                if scope == "zone" then
                    RenderTopTrainerAlert()
                else
                    MP:DismissCurrentTrainerAlert()
                end
            end)
        else
            MP:MuteCurrentTrainerAlert()
        end
    end)

    f.activeEntryKey = entry.key
    f:Show()
    f:Raise()
end

function MP:DismissCurrentTrainerAlert()
    if type(MP.activeTrainerAlerts) == "table" and #MP.activeTrainerAlerts > 0 then
        table.remove(MP.activeTrainerAlerts, 1)
    end
    RenderTopTrainerAlert()
end

function MP:MuteCurrentTrainerAlert()
    if type(MP.activeTrainerAlerts) == "table" and #MP.activeTrainerAlerts > 0 then
        local cur = MP.activeTrainerAlerts[1]
        if type(cur) == "table" and cur.key then
            MP.mutedKeys[cur.key] = true
        end
        table.remove(MP.activeTrainerAlerts, 1)
    end
    RenderTopTrainerAlert()
end

function MP:ShowTrainerRangeAlert(entry, analysis)
    if type(entry) ~= "table" or type(analysis) ~= "table" then return end
    if IsTrainerEntryMuted(entry) then return end

    MP.activeTrainerAlerts = type(MP.activeTrainerAlerts) == "table" and MP.activeTrainerAlerts or {}
    local updated = false
    for _, existing in ipairs(MP.activeTrainerAlerts) do
        if type(existing) == "table" and existing.key == entry.key then
            existing.entry = entry
            existing.analysis = analysis
            updated = true
            break
        end
    end
    if not updated then
        table.insert(MP.activeTrainerAlerts, {
            key = entry.key,
            entry = entry,
            analysis = analysis,
        })
    end

    RenderTopTrainerAlert()
end

-- FU-113: Clear placed map pin when a pinned trainer has 0 trainable recipes/skills left for this character
function MP:CheckAndClearCompletedTrainerPin(entry, remainingCount)
    if type(entry) ~= "table" then return false end
    if tonumber(remainingCount) ~= 0 then return false end
    local WT = NS and NS.WaveTracker
    if type(WT) ~= "table" or type(WT.activePlacedPin) ~= "table" then return false end
    if WT:DoesActivePinMatchNPC("trainer", entry.npcID, entry.name, entry.key, entry.mapID, entry.x, entry.y) then
        return WT:ClearPlacedMapPin("no recipes left to buy or learn")
    end
    return false
end

-- ERR-082 / FU-113: Live-update or immediately auto-close any visible/queued Trainer Nearby alert AND clear matching pin when remaining trainable count hits 0
function MP:SyncVisibleTrainerAlert(entry, analysis, actionable)
    if type(entry) ~= "table" then return end
    if not actionable then
        MP:CheckAndClearCompletedTrainerPin(entry, 0)
    end
    if type(MP.activeTrainerAlerts) ~= "table" or #MP.activeTrainerAlerts == 0 then
        return
    end
    local changed = false
    local entryNameLow = SafeTrimLower(entry.name)
    for i = #MP.activeTrainerAlerts, 1, -1 do
        local item = MP.activeTrainerAlerts[i]
        if type(item) == "table" and type(item.entry) == "table" then
            local keyMatch = (item.key == entry.key) or (item.entry.key == entry.key)
            local nameMatch = (entryNameLow ~= "" and SafeTrimLower(item.entry.name) == entryNameLow)
            if keyMatch or nameMatch then
                if actionable then
                    item.entry = entry
                    item.analysis = analysis
                else
                    table.remove(MP.activeTrainerAlerts, i)
                end
                changed = true
            end
        end
    end
    if changed then
        RenderTopTrainerAlert()
    end
end

function MP:ReevaluateActiveTrainerAlerts()
    local seenKeys = {}
    if type(MP.activeTrainerAlerts) == "table" and #MP.activeTrainerAlerts > 0 then
        local snapshot = {}
        for _, item in ipairs(MP.activeTrainerAlerts) do
            if type(item) == "table" and type(item.entry) == "table" then
                table.insert(snapshot, item.entry)
            end
        end
        for _, entry in ipairs(snapshot) do
            local latest = (entry.key and MP.entriesByKey[entry.key]) or entry
            if latest.key then seenKeys[latest.key] = true end
            MP:AnalyzeTrainerEntry(latest, { source = "alert_reeval", triggerAlert = false })
        end
    end
    -- FU-113: Also re-evaluate the currently pinned trainer even if no Trainer Nearby alert card is visible
    local WT = NS and NS.WaveTracker
    local pin = type(WT) == "table" and WT.activePlacedPin or nil
    if type(pin) == "table" and (pin.kind == "trainer" or pin.kind == "recipe") then
        local pinnedEntry = (pin.entryKey and MP.entriesByKey and MP.entriesByKey[pin.entryKey])
            or (pin.npcID and MP.entriesByNpcID and MP.entriesByNpcID[pin.npcID])
            or nil
        if (not pinnedEntry) and pin.npcNameLow and pin.npcNameLow ~= "" and type(MP.entries) == "table" then
            for _, e in ipairs(MP.entries) do
                if type(e) == "table" and e.kind == "trainer" and SafeTrimLower(e.name) == pin.npcNameLow then
                    pinnedEntry = e
                    break
                end
            end
        end
        if type(pinnedEntry) == "table" and pinnedEntry.kind == "trainer" and not (pinnedEntry.key and seenKeys[pinnedEntry.key]) then
            MP:AnalyzeTrainerEntry(pinnedEntry, { source = "pin_reeval", triggerAlert = false })
        end
    end
end

-- ============================================================
-- MINIMAP-RANGE CHECKER + UNIT (NAMEPLATE/TARGET/MOUSEOVER) SCAN
-- ============================================================
function MP:CheckUnitNPC(unit, sourceTag)
    if type(unit) ~= "string" or unit == "" or type(UnitExists) ~= "function" then return end
    local okEx, exists = pcall(UnitExists, unit)
    if not okEx or not exists then return end
    if type(UnitIsPlayer) == "function" then
        local okPl, isPl = pcall(UnitIsPlayer, unit)
        if okPl and isPl then return end
    end

    local npcID = nil
    if type(UnitGUID) == "function" then
        local okG, guid = pcall(UnitGUID, unit)
        if okG and type(guid) == "string" then
            npcID = ExtractNPCIDFromGUID(guid)
        end
    end
    local unitName = nil
    if type(UnitName) == "function" then
        local okN, raw = pcall(UnitName, unit)
        if okN and type(raw) == "string" and (not C or not C.IsSecret or not C.IsSecret(raw)) then
            unitName = raw
        end
    end

    local mapID, pxPct, pyPct, zoneName = MP:GetPlayerMapContext()
    local matched = nil
    if npcID and MP.entriesByNpcID[npcID] then
        matched = MP.entriesByNpcID[npcID]
    elseif unitName and unitName ~= "" then
        local cands = MP.entriesByName[SafeTrimLower(unitName)]
        if type(cands) == "table" then
            for _, cand in ipairs(cands) do
                if EntryMatchesMap(cand, mapID, zoneName) then
                    matched = cand
                    break
                end
            end
            matched = matched or cands[1]
        end
    end

    if matched then
        matched.sighted = true
        matched.lastSeen = SafeTime()
        -- FU-125: Dynamically snap multi-spawn / shifted vendor coordinates & active waypoints to live found spot
        if matched.kind == "vendor" and type(pxPct) == "number" and type(pyPct) == "number"
            and EntryMatchesMap(matched, mapID, zoneName)
        then
            local isDyn = (matched.multiSpawn == true) or (matched.dynamicSpawn == true)
                or (matched.x and matched.y and (math.abs(pxPct - matched.x) > 1.5 or math.abs(pyPct - matched.y) > 1.5))
            if isDyn then
                local liveSub = ""
                if type(GetSubZoneText) == "function" then
                    local okS, subRaw = pcall(GetSubZoneText)
                    if okS and type(subRaw) == "string" and (not C or not C.IsSecret or not C.IsSecret(subRaw)) then
                        liveSub = subRaw
                    end
                end
                local VRA = NS and NS.VendorRecipeAlert
                if VRA and type(VRA.UpdateDynamicVendorPosition) == "function" and matched.npcID then
                    VRA:UpdateDynamicVendorPosition(matched.npcID, mapID, pxPct, pyPct, matched.zone, liveSub, sourceTag or "unit", matched.name)
                else
                    MP:OnDynamicVendorPositionUpdated(matched.npcID, matched.name, matched.zone, liveSub, mapID, pxPct, pyPct, sourceTag or "unit")
                end
            end
        end
        MP:AnalyzeEntry(matched, { source = sourceTag or "unit", unit = unit, triggerAlert = (matched.kind == "trainer") })
        MP:RefreshAllPins()
    end
end

local function GetMinimapZoneEntries(mapID, zoneName)
    local rev = MP._entriesRev or 0
    local zc = MP._minimapZoneCache
    if zc and zc.rev == rev and zc.mapID == mapID and zc.zoneName == zoneName then
        return zc.list
    end
    local filtered = {}
    for _, entry in ipairs(MP.entries) do
        if EntryMatchesMap(entry, mapID, zoneName, true) then
            table.insert(filtered, entry)
        end
    end
    MP._minimapZoneCache = { rev = rev, mapID = mapID, zoneName = zoneName, list = filtered }
    return filtered
end

function MP:RunMinimapRangeScan(forceAnalyze)
    if not forceAnalyze and InCombatLockdown and InCombatLockdown() then return 0 end
    local cfg = MP:GetConfig()
    if not cfg.minimapRangeAnalysis and not forceAnalyze then return 0 end

    local mapID, _, _, zoneName, pxNorm, pyNorm = MP:GetPlayerMapContext()
    if not mapID or type(pxNorm) ~= "number" or type(pyNorm) ~= "number" then return 0 end

    -- P0 perf: skip full range loop when player hasn't moved materially in the same zone
    local prevR = MP._lastRangeScanPos
    if not forceAnalyze and prevR and prevR.mapID == mapID and prevR.zoneName == zoneName
        and math.abs(pxNorm - prevR.px) < 0.0020 and math.abs(pyNorm - prevR.py) < 0.0020 then
        return 0
    end
    MP._lastRangeScanPos = { mapID = mapID, zoneName = zoneName, px = pxNorm, py = pyNorm }

    local rangeYards = tonumber(cfg.minimapRangeYards) or 120
    local inRangeCount = 0
    local newlyEntered = false

    -- Iterate ONLY cached current-zone entries instead of all Azeroth entries every scan
    local scanList = GetMinimapZoneEntries(mapID, zoneName)
    for _, entry in ipairs(scanList) do
        if MP:IsEntryEligibleForFaction(entry) and EntryMatchesMap(entry, mapID, zoneName, true) then
            local dist = MP:ComputeDistanceYards(mapID, pxNorm, pyNorm, entry)
            entry.lastDistYards = dist
            if dist and dist <= rangeYards then
                inRangeCount = inRangeCount + 1
                local wasInRange = (MP.inRangeNow[entry.key] == true)
                MP.inRangeNow[entry.key] = true
                if forceAnalyze or not wasInRange or not MP.analysisCache[entry.key] then
                    newlyEntered = true
                    MP:AnalyzeEntry(entry, {
                        source = "minimap_range",
                        triggerAlert = (not wasInRange) or (forceAnalyze == true),
                    })
                end
            else
                MP.inRangeNow[entry.key] = nil
            end
        else
            entry.lastDistYards = nil
            MP.inRangeNow[entry.key] = nil
        end
    end

    if newlyEntered or forceAnalyze then
        MP:RefreshAllPins()
        if MP.controlFrame and MP.controlFrame:IsShown() then
            pcall(MP.RefreshControlWindow, MP)
        end
    end
    return inRangeCount
end

-- ============================================================
-- PIN TOOLTIP & VISUAL STYLING (SHARED BY WORLD MAP & MINIMAP)
-- ============================================================
local function GetPinVisualStyle(entry, analysis)
    local isVendor = (entry.kind == "vendor")
    local isCamp = (entry.kind == "camp")
    local icon = isCamp and 135805 or (isVendor and 134939 or 133741) -- Campfire (Camp) / Scroll (Vendor) / Book (Trainer)
    local st = (type(analysis) == "table" and analysis.status) or "catalog"
    local r, g, b = 0.25, 0.72, 1.0 -- Blizzard blue (catalog / always-on)
    if st == "actionable" or st == "trainable" then
        r, g, b = 1.0, 0.82, 0.10 -- Bright Blizzard gold
    elseif st == "owned" or st == "upcoming" then
        r, g, b = 0.20, 0.90, 0.92 -- Bright cyan
    elseif st == "known" then
        r, g, b = 0.22, 0.88, 0.35 -- Crisp green
    end
    return icon, r, g, b, st
end

local function PopulatePinTooltip(pinBtn, entry)
    if not GameTooltip or type(entry) ~= "table" then return end
    local analysis = MP:AnalyzeEntry(entry, { source = "tooltip", triggerAlert = false })
    GameTooltip:SetOwner(pinBtn, "ANCHOR_RIGHT")
    local kindTag = (entry.kind == "camp") and "|cffff8822[Camp Features & Blueprints]|r"
        or ((entry.kind == "vendor")
            and (entry.isFavorHub and "|cffff9900[Merchant's Favor Hub]|r" or "|cffffd100[Recipe Vendor]|r")
            or "|cff00aeff[Profession Trainer]|r")
    GameTooltip:AddLine(string.format("%s %s", tostring(entry.name or "NPC"), kindTag), 1, 1, 1)

    local sub = entry.subzone and (entry.zone .. " — " .. entry.subzone) or tostring(entry.zone or "")
    local dynTxt = (entry.dynamicSpawn == true) and "  |cff00ff88[Found Live]|r" or ""
    local distTxt = entry.lastDistYards and string.format("  |cff00ff00(%.0f yd)|r", entry.lastDistYards) or ""
    GameTooltip:AddLine(string.format("%s (%.1f, %.1f)%s  •  %s%s", sub, tonumber(entry.x) or 0, tonumber(entry.y) or 0, dynTxt, tostring(entry.faction or "Neutral"), distTxt), 0.78, 0.84, 0.92)
    if type(entry.prof) == "string" and entry.prof ~= "" and type(entry.currency) == "string" and entry.currency ~= "" then
        GameTooltip:AddLine("Profession: |cff00ff00" .. entry.prof .. "|r  •  Currency: |cffffd100" .. entry.currency .. "|r", 1, 0.92, 0.6)
    elseif type(entry.currency) == "string" and entry.currency ~= "" then
        GameTooltip:AddLine("Currency: |cffffd100" .. entry.currency .. "|r", 1, 0.9, 0.5)
    elseif type(entry.prof) == "string" and entry.prof ~= "" then
        GameTooltip:AddLine("Specialty: |cff00ff00" .. entry.prof .. "|r", 0.85, 0.95, 0.85)
    end
    if type(entry.locationNote) == "string" and entry.locationNote ~= "" then
        GameTooltip:AddLine("Location: |cffffd100" .. entry.locationNote .. "|r", 1.0, 0.92, 0.65, true)
    end
    if entry.limitedSupply == true then
        GameTooltip:AddLine("Stock Type: |cffff9900Limited Supply (Camped BoE — Opt-In)|r", 1.0, 0.72, 0.30, true)
    end
    if type(entry.repNote) == "string" and entry.repNote ~= "" then
        GameTooltip:AddLine("Standing / Note: |cff00aeff" .. entry.repNote .. "|r", 0.8, 0.92, 1.0, true)
    elseif type(entry.note) == "string" and entry.note ~= "" then
        GameTooltip:AddLine("Note: " .. entry.note, 0.85, 0.9, 1.0, true)
    end

    local inRange = (MP.inRangeNow[entry.key] == true)
    local stateBadge = inRange and "|cff00ff00In Minimap Range (Analyzed)|r"
        or (entry.sighted and "|cff00aeffVisited / Sighted|r" or "|cffaaaaaaAlways-On Catalog Pin|r")
    GameTooltip:AddLine("Status: " .. stateBadge, 0.9, 0.9, 0.9)

    if type(analysis) == "table" then
        GameTooltip:AddLine(" ")
        if entry.kind == "vendor" or entry.kind == "camp" then
            GameTooltip:AddLine((entry.kind == "camp" and "Camp Blueprints: " or "Recipe Analysis: ") .. tostring(analysis.summary or ""), 1.0, 0.84, 0.2)
            local shown = 0
            for _, item in ipairs(analysis.allItems or {}) do
                if shown >= 10 then
                    GameTooltip:AddLine(string.format("  ...and %d more", #analysis.allItems - shown), 0.7, 0.7, 0.7)
                    break
                end
                shown = shown + 1
                local tag
                local cr, cg, cb = 0.85, 0.85, 0.85
                if item.status == "known" then
                    tag = "|cff00ff00[Known]|r"
                    cr, cg, cb = 0.65, 0.95, 0.65
                elseif item.ownedLoc then
                    tag = "|cff33dddd[In " .. item.ownedLoc .. "]|r"
                    cr, cg, cb = 0.65, 0.95, 1.0
                elseif item.status == "unknown" and item.hasProf then
                    tag = "|cffffd100[Missing]|r"
                    cr, cg, cb = 1.0, 0.94, 0.70
                elseif item.status == "ignored" then
                    tag = "|cff888888[Ignored]|r"
                    cr, cg, cb = 0.6, 0.6, 0.6
                else
                    tag = item.hasProf and "|cffaaaaaa[Unscanned]|r" or "|cff777777[Other Prof]|r"
                end
                local evTag = (type(item.rec) == "table" and type(item.rec.event) == "string" and item.rec.event ~= "")
                    and (" |cffff77ff[Event: " .. item.rec.event .. "]|r") or ""
                local repTag = ""
                if NS and NS.VendorRecipeAlert and type(NS.VendorRecipeAlert.FormatRecipeReputationBadge) == "function" then
                    local okR, rBadge = pcall(NS.VendorRecipeAlert.FormatRecipeReputationBadge, NS.VendorRecipeAlert, item.rec, entry)
                    if okR and type(rBadge) == "string" and rBadge ~= "" then
                        repTag = " " .. rBadge
                    end
                end
                local notePart = (type(item.skillNote) == "string" and item.skillNote ~= "") and (" — " .. item.skillNote) or ""
                GameTooltip:AddLine(string.format("  %s %s%s%s%s", tag, tostring(item.rec.name or ""), evTag, notePart, repTag), cr, cg, cb)
            end
        else
            GameTooltip:AddLine("Training Analysis: " .. tostring(analysis.summary or ""), 0.4, 0.82, 1.0)
            for _, tInfo in ipairs(analysis.trainableTiers or {}) do
                GameTooltip:AddLine("  |cff00ff00•|r " .. tostring(tInfo.note or ""), 0.8, 1.0, 0.8)
            end
            for _, tInfo in ipairs(analysis.upcomingTiers or {}) do
                GameTooltip:AddLine("  |cff33dddd•|r " .. tostring(tInfo.note or ""), 0.75, 0.95, 1.0)
            end
            for _, tInfo in ipairs(analysis.maxedTiers or {}) do
                GameTooltip:AddLine("  |cff88aa88•|r " .. tostring(tInfo.note or ""), 0.65, 0.85, 0.65)
            end
            for _, tInfo in ipairs(analysis.otherTiers or {}) do
                GameTooltip:AddLine("  |cffaaaaaa•|r " .. tostring(tInfo.note or ""), 0.72, 0.72, 0.76)
            end
            if #(analysis.availableServices or {}) > 0 then
                GameTooltip:AddLine(string.format("  |cffffd100Live Trainer Scan:|r %d trainable spell(s) available", #analysis.availableServices), 1, 0.9, 0.4)
            end
            if #(analysis.trainableRecipes or {}) > 0 then
                local shownTR = 0
                for _, tr in ipairs(analysis.trainableRecipes) do
                    if shownTR >= 5 then
                        GameTooltip:AddLine(string.format("  ...and %d more trainable recipes", #analysis.trainableRecipes - shownTR), 0.75, 0.75, 0.75)
                        break
                    end
                    shownTR = shownTR + 1
                    GameTooltip:AddLine(string.format("  |cffffd100[Trainable]|r %s (Req %s %d)", tostring(tr.name), tostring(tr.prof or ""), tonumber(tr.reqSkill) or 1), 1.0, 0.94, 0.70)
                end
            end
            if #(analysis.ownedBooks or {}) > 0 then
                for _, bk in ipairs(analysis.ownedBooks) do
                    GameTooltip:AddLine(string.format("  |cff33dddd• Owned in %s:|r %s", tostring(bk.locLabel), tostring(bk.name)), 0.7, 0.95, 1.0)
                end
            end
        end

        if type(analysis.overrideNote) == "string" and analysis.overrideNote ~= "" then
            GameTooltip:AddLine("Local Override Note: " .. analysis.overrideNote, 0.95, 0.80, 0.30)
        end
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cff00ff00Left-Click:|r Place Waypoint & Analyze   |   |cffffd100Right-Click:|r Pin Options", 0.7, 0.8, 0.95)
    GameTooltip:Show()
end

local function CreatePinButton(parent, size)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local ring = btn:CreateTexture(nil, "BACKGROUND")
    ring:SetPoint("TOPLEFT", -2, 2)
    ring:SetPoint("BOTTOMRIGHT", 2, -2)
    ring:SetTexture("Interface\\Buttons\\WHITE8x8")
    btn.ring = ring

    local tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(btn)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = tex

    local badge = btn:CreateTexture(nil, "OVERLAY")
    badge:SetSize(math.max(5, math.floor(size * 0.36)), math.max(5, math.floor(size * 0.36)))
    badge:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 2, 2)
    badge:SetTexture("Interface\\Buttons\\WHITE8x8")
    btn.badge = badge

    btn:SetScript("OnEnter", function(self)
        if self.entry then
            pcall(PopulatePinTooltip, self, self.entry)
        end
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    btn:SetScript("OnClick", function(self, mouseBtn)
        local e = self.entry
        if not e then return end
        if mouseBtn == "RightButton" then
            MP:ToggleControlWindow()
            return
        end
        MP:AnalyzeEntry(e, { source = "pin_click", triggerAlert = false })
        if NS.WaveTracker and type(NS.WaveTracker.PlaceMapPin) == "function" then
            local kindLbl = (e.kind == "vendor") and "Recipe Vendor" or "Profession Trainer"
            NS.WaveTracker:PlaceMapPin(e.mapID, e.x, e.y, e.zone,
                string.format("%s (%s)", e.name, kindLbl),
                string.format("|cffffd100%s|r (%s)", e.name, kindLbl), {
                    kind = (e.kind == "vendor") and "vendor" or "trainer",
                    npcID = e.npcID,
                    npcName = e.name,
                    entryKey = e.key,
                })
        end
        MP:RefreshAllPins()
    end)

    return btn
end

-- Thoroughly hide a pin button and all child textures/borders/backdrops (nil-safe)
local function HidePinButton(btn)
    if type(btn) ~= "table" then return end
    if GameTooltip and type(GameTooltip.GetOwner) == "function" then
        local okOwn, owner = pcall(GameTooltip.GetOwner, GameTooltip)
        if okOwn and owner == btn and type(GameTooltip.Hide) == "function" then
            pcall(GameTooltip.Hide, GameTooltip)
        end
    end
    if btn.ring then
        if type(btn.ring.SetVertexColor) == "function" then btn.ring:SetVertexColor(0, 0, 0, 0) end
        if type(btn.ring.SetAlpha) == "function" then btn.ring:SetAlpha(0) end
        if type(btn.ring.Hide) == "function" then btn.ring:Hide() end
    end
    if btn.icon then
        if type(btn.icon.SetTexture) == "function" then btn.icon:SetTexture(nil) end
        if type(btn.icon.SetAlpha) == "function" then btn.icon:SetAlpha(0) end
        if type(btn.icon.Hide) == "function" then btn.icon:Hide() end
    end
    if btn.badge then
        if type(btn.badge.SetVertexColor) == "function" then btn.badge:SetVertexColor(0, 0, 0, 0) end
        if type(btn.badge.SetAlpha) == "function" then btn.badge:SetAlpha(0) end
        if type(btn.badge.Hide) == "function" then btn.badge:Hide() end
    end
    if type(btn.GetRegions) == "function" then
        local okR, r1, r2, r3, r4, r5 = pcall(btn.GetRegions, btn)
        if okR then
            for _, reg in ipairs({ r1, r2, r3, r4, r5 }) do
                if type(reg) == "table" and type(reg.Hide) == "function" then
                    pcall(reg.Hide, reg)
                end
            end
        end
    end
    if type(btn.EnableMouse) == "function" then btn:EnableMouse(false) end
    if type(btn.SetAlpha) == "function" then btn:SetAlpha(0) end
    if type(btn.ClearAllPoints) == "function" then btn:ClearAllPoints() end
    if type(btn.Hide) == "function" then btn:Hide() end
    btn.entry = nil
end

local function StylePinButton(btn, entry)
    if type(btn) ~= "table" or type(entry) ~= "table" then return end
    local analysis = MP.analysisCache[entry.key]
    local icon, r, g, b = GetPinVisualStyle(entry, analysis)
    btn.entry = entry
    if type(btn.EnableMouse) == "function" then btn:EnableMouse(true) end
    if btn.ring then
        if type(btn.ring.SetTexture) == "function" then btn.ring:SetTexture("Interface\\Buttons\\WHITE8x8") end
        if type(btn.ring.SetVertexColor) == "function" then btn.ring:SetVertexColor(r, g, b, 0.92) end
        if type(btn.ring.SetAlpha) == "function" then btn.ring:SetAlpha(1) end
        if type(btn.ring.Show) == "function" then btn.ring:Show() end
    end
    if btn.icon then
        if type(btn.icon.SetTexture) == "function" then btn.icon:SetTexture(icon) end
        if type(btn.icon.SetAlpha) == "function" then btn.icon:SetAlpha(1) end
        if type(btn.icon.Show) == "function" then btn.icon:Show() end
    end
    if btn.badge then
        if type(btn.badge.SetTexture) == "function" then btn.badge:SetTexture("Interface\\Buttons\\WHITE8x8") end
        if type(btn.badge.SetVertexColor) == "function" then btn.badge:SetVertexColor(r, g, b, 1.0) end
        if type(btn.badge.SetAlpha) == "function" then btn.badge:SetAlpha(1) end
        if type(btn.badge.Show) == "function" then btn.badge:Show() end
    end
end

-- ============================================================
-- WORLD MAP PIN PROVIDER (NATIVE AddDataProvider + SAFE FALLBACK)
-- ============================================================
local function GetWorldMapCanvas()
    if not WorldMapFrame then return nil end
    if type(WorldMapFrame.GetCanvas) == "function" then
        local ok, c = pcall(WorldMapFrame.GetCanvas, WorldMapFrame)
        if ok and c then return c end
    end
    if WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child then
        return WorldMapFrame.ScrollContainer.Child
    end
    return _G.WorldMapDetailFrame or _G.WorldMapButton or nil
end

local function GetViewedWorldMapIDAndZone()
    local mapID, zoneName = nil, nil
    if WorldMapFrame and type(WorldMapFrame.GetMapID) == "function" then
        local ok, m = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
        if ok and type(m) == "number" and m > 0 then mapID = m end
    end
    if mapID and C_Map and type(C_Map.GetMapInfo) == "function" then
        local okI, info = pcall(C_Map.GetMapInfo, mapID)
        if okI and type(info) == "table" and type(info.name) == "string" then
            zoneName = info.name
        end
    end
    return mapID, zoneName
end

-- ERR-082: Dedicated WOWEngine Active Waypoint Pin (renders on WorldMap + Minimap even on custom Forever maps 2521/2548
-- or when standard World/Minimap pin toggles are OFF!)
MP.activeWaypoint = nil
MP.worldWaypointPin = nil
MP.minimapWaypointPin = nil

local function CreateActiveWaypointButton(parent, size)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size, size)
    btn:RegisterForClicks("RightButtonUp")
    local ring = btn:CreateTexture(nil, "BACKGROUND")
    ring:SetAllPoints(btn)
    ring:SetTexture("Interface\\Minimap\\Ping\\ping4")
    ring:SetVertexColor(1.0, 0.82, 0.12, 0.95)
    btn.ring = ring

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    icon:SetVertexColor(0.0, 0.78, 1.0, 0.95)
    btn.icon = icon

    local dot = btn:CreateTexture(nil, "OVERLAY")
    dot:SetSize(math.max(6, math.floor(size * 0.48)), math.max(6, math.floor(size * 0.48)))
    dot:SetPoint("CENTER", 0, 0)
    dot:SetTexture("Interface\\RAIDFRAME\\ReadyCheck-Ready")
    dot:SetVertexColor(1.0, 0.90, 0.20, 1.0)
    btn.dot = dot

    btn:SetScript("OnEnter", function(self)
        if not GameTooltip or type(MP.activeWaypoint) ~= "table" then return end
        local wp = MP.activeWaypoint
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("|cff00aeffWOWEngine|r |cffffd100Pinned Waypoint|r")
        GameTooltip:AddLine(tostring(wp.label or "Waypoint"), 1, 1, 1, true)
        GameTooltip:AddLine(string.format("%s (%.1f, %.1f)", tostring(wp.zone or "Zone"), tonumber(wp.x) or 0, tonumber(wp.y) or 0), 0.75, 0.9, 1.0)
        GameTooltip:AddLine("Right-Click to clear pin.", 0.65, 0.65, 0.65)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    btn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            MP:ClearActiveWaypointPin()
        end
    end)
    btn:Hide()
    return btn
end

function MP:ClearActiveWaypointPin()
    MP.activeWaypoint = nil
    if MP.worldWaypointPin then MP.worldWaypointPin:Hide() end
    if MP.minimapWaypointPin then MP.minimapWaypointPin:Hide() end
    if type(MP.UpdateMinimapLoopState) == "function" then
        MP:UpdateMinimapLoopState()
    end
end

function MP:SetActiveWaypointPin(mapID, xPct, yPct, zoneName, label, metaOpt)
    local nx, ny = MP:NormalizeCoordPair(xPct, yPct)
    if not mapID or not nx or not ny then return false end
    local meta = type(metaOpt) == "table" and metaOpt or nil
    MP.activeWaypoint = {
        mapID = tonumber(mapID),
        x = nx * 100,
        y = ny * 100,
        nx = nx,
        ny = ny,
        zone = zoneName or "Zone",
        label = label or "WOWEngine Waypoint",
        npcID = meta and tonumber(meta.npcID) or nil,
        npcName = meta and meta.npcName or nil,
        entryKey = meta and meta.entryKey or nil,
        dynamicSnapped = meta and (meta.dynamicSnapped == true) or nil,
    }
    MP:RefreshAllPins()
    return true
end

-- FU-125: Live Dynamic Multi-Spawn Entry & Active Waypoint Snap
function MP:OnDynamicVendorPositionUpdated(npcID, vendorName, zoneName, subzoneName, mapID, liveX, liveY, sourceTag)
    local nid = tonumber(npcID)
    local nx, ny = MP:NormalizeCoordPair(liveX, liveY)
    if not nx or not ny then return false end
    local cx, cy = nx * 100, ny * 100

    if not MP.entries or #MP.entries == 0 then
        MP:BuildEntries()
    end

    local entry = (nid and MP.entriesByNpcID and MP.entriesByNpcID[nid]) or nil
    if not entry and type(vendorName) == "string" and vendorName ~= "" and MP.entriesByName then
        local cands = MP.entriesByName[SafeTrimLower(vendorName)]
        if type(cands) == "table" then
            for _, cand in ipairs(cands) do
                if not zoneName or CanonicalZoneName(cand.zone) == CanonicalZoneName(zoneName) then
                    entry = cand
                    break
                end
            end
            entry = entry or cands[1]
        end
    end

    local effMapID = tonumber(mapID)
    if entry then
        local ov = MP:GetEntryOverride(entry)
        local hasManualCoordOverride = (type(ov) == "table" and (tonumber(ov.x) ~= nil or tonumber(ov.y) ~= nil))
        if not hasManualCoordOverride then
            entry.defaultX = entry.defaultX or entry.x
            entry.defaultY = entry.defaultY or entry.y
            entry.defaultSubzone = entry.defaultSubzone or entry.subzone
            entry.nx = nx
            entry.ny = ny
            entry.x = cx
            entry.y = cy
            if effMapID and effMapID > 0 then
                local prefMapID, mapSet, isCity, mapIDVerified = MP:ResolveZoneMapIDs(entry.zone, effMapID)
                entry.mapID = prefMapID
                entry.mapIDs = mapSet
                entry.isCity = isCity
                entry.mapIDVerified = mapIDVerified
                effMapID = prefMapID or effMapID
            else
                effMapID = entry.mapID
            end
            if type(subzoneName) == "string" and subzoneName ~= "" and SafeTrimLower(subzoneName) ~= SafeTrimLower(entry.zone) then
                entry.subzone = tostring(subzoneName)
            end
            entry.dynamicSpawn = true
            entry.sighted = true
            entry.lastSeen = SafeTime()
            entry.sightSource = sourceTag or entry.sightSource
        end
    end

    if not effMapID and type(zoneName) == "string" and zoneName ~= "" then
        effMapID = tonumber(MP:ResolveZoneMapIDs(zoneName, nil))
    end

    -- Snap any active waypoint currently tracking this vendor (WT.activePlacedPin + MP.activeWaypoint + Native + TomTom)!
    local WT = NS and NS.WaveTracker
    local entryKey = (entry and entry.key) or (nid and ("vendor:" .. tostring(nid))) or nil
    local vLow = SafeTrimLower(vendorName or (entry and entry.name) or "")

    local wtMatched = false
    if type(WT) == "table" and type(WT.activePlacedPin) == "table" then
        local pin = WT.activePlacedPin
        if type(WT.DoesActivePinMatchNPC) == "function"
            and WT:DoesActivePinMatchNPC("vendor", nid, vendorName, entryKey, nil, nil, nil)
        then
            wtMatched = true
        elseif vLow ~= "" and type(pin.label) == "string" and string.find(SafeTrimLower(pin.label), vLow, 1, true) ~= nil then
            if not zoneName or not pin.zone or CanonicalZoneName(pin.zone) == CanonicalZoneName(zoneName) then
                wtMatched = true
            end
        end
    end

    local mpMatched = false
    local wp = MP.activeWaypoint
    if type(wp) == "table" then
        if wtMatched then
            mpMatched = true
        elseif nid and wp.npcID and tonumber(wp.npcID) == nid then
            mpMatched = true
        elseif entryKey and wp.entryKey and wp.entryKey == entryKey then
            mpMatched = true
        elseif vLow ~= "" and wp.npcName and SafeTrimLower(wp.npcName) == vLow then
            mpMatched = true
        elseif vLow ~= "" and type(wp.label) == "string" and string.find(SafeTrimLower(wp.label), vLow, 1, true) ~= nil then
            if not zoneName or not wp.zone or CanonicalZoneName(wp.zone) == CanonicalZoneName(zoneName) then
                mpMatched = true
            end
        end
    end

    if wtMatched or mpMatched then
        local targetMap = effMapID or (wp and tonumber(wp.mapID)) or (wtMatched and tonumber(WT.activePlacedPin.mapID)) or nil
        if targetMap then
            if mpMatched and type(wp) == "table" then
                wp.mapID = targetMap
                wp.x = cx
                wp.y = cy
                wp.nx = nx
                wp.ny = ny
                wp.zone = zoneName or (entry and entry.zone) or wp.zone
                wp.npcID = wp.npcID or nid
                wp.npcName = wp.npcName or vendorName or (entry and entry.name)
                wp.entryKey = wp.entryKey or entryKey
                wp.dynamicSnapped = true
            else
                local pinLbl = (wtMatched and WT.activePlacedPin.label) or ((vendorName or "Vendor") .. " (Found Live)")
                MP:SetActiveWaypointPin(targetMap, cx, cy, zoneName or (entry and entry.zone) or "Zone", pinLbl, {
                    npcID = nid,
                    npcName = vendorName or (entry and entry.name),
                    entryKey = entryKey,
                    dynamicSnapped = true,
                })
            end

            if wtMatched and type(WT.activePlacedPin) == "table" then
                local pin = WT.activePlacedPin
                local movedPin = (not pin.x or not pin.y) or (math.abs(pin.x - cx) >= 0.10 or math.abs(pin.y - cy) >= 0.10) or (pin.mapID ~= targetMap)
                pin.mapID = targetMap
                pin.x = cx
                pin.y = cy
                pin.nx = nx
                pin.ny = ny
                pin.npcID = pin.npcID or nid
                pin.entryKey = pin.entryKey or entryKey
                pin.dynamicSnapped = true

                if movedPin then
                    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
                        pcall(function()
                            local canPin = true
                            if C_Map.CanSetUserWaypointOnMap then
                                local okC, allowed = pcall(C_Map.CanSetUserWaypointOnMap, targetMap)
                                if okC and allowed == false then canPin = false end
                            end
                            if canPin then
                                local pt = UiMapPoint.CreateFromCoordinates(targetMap, nx, ny)
                                if pt then
                                    C_Map.SetUserWaypoint(pt)
                                    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                                        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                                    end
                                end
                            end
                        end)
                    end
                    local TT = _G.TomTom
                    if TT and type(TT.AddWaypoint) == "function" and WT.lastTomTomUID then
                        pcall(function()
                            if type(TT.RemoveWaypoint) == "function" then
                                TT:RemoveWaypoint(WT.lastTomTomUID)
                            end
                            WT.lastTomTomUID = TT:AddWaypoint(targetMap, nx, ny, {
                                title = pin.label or (tostring(vendorName or "Vendor") .. " [Found Live]"),
                                persistent = false,
                                minimap = true,
                                world = true,
                            })
                        end)
                    end
                end
            end
        end
    end

    MP._minimapZoneCache = nil
    MP._lastMinimapState = nil
    MP._lastRangeScanPos = nil
    MP:RefreshAllPins()
    if MP.controlFrame and MP.controlFrame.IsShown and MP.controlFrame:IsShown() then
        pcall(MP.RefreshControlWindow, MP)
    end
    return true
end

-- ERR-096: Unified MP:SetPin bridge (called by BagRouter & ProfessionMatrices) forwarding cleanly to WT:PlaceMapPin
function MP:SetPin(zoneName, x, y, label, ctx)
    local pinCtx = type(ctx) == "table" and ctx or { kind = "bag" }
    local mapID = tonumber(pinCtx.mapID)
    if (not mapID) and type(zoneName) == "string" and zoneName ~= "" and type(MP.ResolveZoneMapIDs) == "function" then
        local pref = MP:ResolveZoneMapIDs(zoneName, nil)
        mapID = tonumber(pref)
    end
    if NS and NS.WaveTracker and type(NS.WaveTracker.PlaceMapPin) == "function" then
        return NS.WaveTracker:PlaceMapPin(mapID, x, y, zoneName, label, nil, pinCtx)
    end
    if mapID then
        return MP:SetActiveWaypointPin(mapID, x, y, zoneName, label)
    end
    return false
end

function MP:RefreshWorldWaypointPin()
    if MP.worldWaypointPin then MP.worldWaypointPin:Hide() end
    local wp = MP.activeWaypoint
    if type(wp) ~= "table" or not WorldMapFrame or not (WorldMapFrame.IsShown and WorldMapFrame:IsShown()) then return end
    local canvas = GetWorldMapCanvas()
    if not canvas then return end
    local cw = (type(canvas.GetWidth) == "function" and canvas:GetWidth()) or 0
    local ch = (type(canvas.GetHeight) == "function" and canvas:GetHeight()) or 0
    if cw <= 10 or ch <= 10 then return end
    local mapID, zoneName = GetViewedWorldMapIDAndZone()
    local sameMap = (mapID and wp.mapID and mapID == wp.mapID)
        or (zoneName and wp.zone and CanonicalZoneName(zoneName) ~= "" and CanonicalZoneName(zoneName) == CanonicalZoneName(wp.zone))
    if not sameMap then return end

    local canvasScale = 1
    if type(WorldMapFrame.GetCanvasScale) == "function" then
        local okS, sc = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
        if okS and type(sc) == "number" and sc > 0.1 then canvasScale = sc end
    end
    local pinSize = math.max(18, math.min(28, math.floor((22 / canvasScale) + 0.5)))
    local btn = MP.worldWaypointPin
    if not btn then
        btn = CreateActiveWaypointButton(canvas, pinSize)
        MP.worldWaypointPin = btn
    elseif btn:GetParent() ~= canvas then
        btn:SetParent(canvas)
    end
    local canvasStrata = (type(canvas.GetFrameStrata) == "function" and canvas:GetFrameStrata()) or "MEDIUM"
    local canvasLevel = ((type(canvas.GetFrameLevel) == "function" and canvas:GetFrameLevel()) or 10) + 80
    btn:SetScale(1)
    btn:SetSize(pinSize, pinSize)
    btn:SetFrameStrata(canvasStrata)
    btn:SetFrameLevel(canvasLevel)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", canvas, "TOPLEFT", wp.nx * cw, -(wp.ny * ch))
    btn:Show()
end

function MP:HideWorldPins(kindFilter)
    for _, btn in ipairs(MP.worldPinPool) do
        if not kindFilter or (type(btn.entry) == "table" and btn.entry.kind == kindFilter) then
            HidePinButton(btn)
        end
    end
    if not kindFilter and MP.worldWaypointPin then
        MP.worldWaypointPin:Hide()
    end
end

function MP:RefreshWorldMapPins()
    MP:HideWorldPins()
    pcall(MP.RefreshWorldWaypointPin, MP)
    local cfg = MP:GetConfig()
    if not cfg.showWorldPins or (not cfg.showVendors and not cfg.showTrainers and not cfg.showCampFeatures) then return end
    if not WorldMapFrame or not (WorldMapFrame.IsShown and WorldMapFrame:IsShown()) then return end

    local canvas = GetWorldMapCanvas()
    if not canvas then return end
    local cw = (type(canvas.GetWidth) == "function" and canvas:GetWidth()) or 0
    local ch = (type(canvas.GetHeight) == "function" and canvas:GetHeight()) or 0
    if cw <= 10 or ch <= 10 then
        if C_Timer and type(C_Timer.After) == "function" and not MP.pendingWorldRefresh then
            MP.pendingWorldRefresh = true
            C_Timer.After(0.05, function()
                MP.pendingWorldRefresh = false
                pcall(MP.RefreshWorldMapPins, MP)
            end)
        end
        return
    end

    local mapID, zoneName = GetViewedWorldMapIDAndZone()
    if not mapID and not zoneName then return end

    local canvasScale = 1
    if type(WorldMapFrame.GetCanvasScale) == "function" then
        local okS, sc = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
        if okS and type(sc) == "number" and sc > 0.1 then canvasScale = sc end
    end
    -- Resize pin geometry directly at scale=1 so SetPoint offsets never multiply by pinScale and drift outside canvas!
    local pinSize = math.max(12, math.min(22, math.floor((16 / canvasScale) + 0.5)))
    local badgeSize = math.max(4, math.floor(pinSize * 0.34))
    local canvasStrata = (type(canvas.GetFrameStrata) == "function" and canvas:GetFrameStrata()) or "MEDIUM"
    local canvasLevel = ((type(canvas.GetFrameLevel) == "function" and canvas:GetFrameLevel()) or 10) + 60

    local used = 0
    for _, entry in ipairs(MP.entries) do
        if MP:IsEntryVisibleByToggles(entry) and EntryMatchesMap(entry, mapID, zoneName, true) then
            local nx, ny = MP:NormalizeCoordPair(entry.nx or entry.x, entry.ny or entry.y)
            if nx and ny and nx > 0 and nx < 1 and ny > 0 and ny < 1 then
                used = used + 1
                local btn = MP.worldPinPool[used]
                if not btn then
                    btn = CreatePinButton(canvas, pinSize)
                    MP.worldPinPool[used] = btn
                elseif btn:GetParent() ~= canvas then
                    btn:SetParent(canvas)
                end
                if not MP.analysisCache[entry.key] then
                    MP:AnalyzeEntry(entry, { source = "worldmap", triggerAlert = false })
                end
                StylePinButton(btn, entry)
                btn:SetScale(1)
                btn:SetAlpha(1)
                btn:SetSize(pinSize, pinSize)
                if btn.badge then btn.badge:SetSize(badgeSize, badgeSize) end
                btn:SetFrameStrata(canvasStrata)
                btn:SetFrameLevel(canvasLevel)
                btn:ClearAllPoints()
                btn:SetPoint("CENTER", canvas, "TOPLEFT", nx * cw, -(ny * ch))
                btn:Show()
            end
        end
    end
end

local function SafeIsForbidden(obj)
    if type(obj) ~= "table" then return true end
    if type(obj.IsForbidden) == "function" then
        local ok, forb = pcall(obj.IsForbidden, obj)
        if ok and forb then return true end
    end
    return false
end

-- FU-043 / ERR-028 / ERR-030: Nil-safe top-right WorldMap header positioning & dynamic strata/level sync
-- (Never buried behind fullscreen WorldMapFrame, never overlaps bottom-left/top map coordinates)
local function PositionWorldMapPinsButton(btn)
    if SafeIsForbidden(btn) or SafeIsForbidden(WorldMapFrame) then return end
    local border = (type(WorldMapFrame.BorderFrame) == "table" and not SafeIsForbidden(WorldMapFrame.BorderFrame)) and WorldMapFrame.BorderFrame or nil
    local host = border or WorldMapFrame
    if btn.GetParent and btn:GetParent() ~= host and btn.SetParent then
        pcall(btn.SetParent, btn, host)
    end
    local targetStrata = (host.GetFrameStrata and host:GetFrameStrata())
        or (WorldMapFrame.GetFrameStrata and WorldMapFrame:GetFrameStrata())
        or "FULLSCREEN_DIALOG"
    local baseLevel = (host.GetFrameLevel and host:GetFrameLevel())
        or (WorldMapFrame.GetFrameLevel and WorldMapFrame:GetFrameLevel())
        or 100
    if btn.SetFrameStrata then pcall(btn.SetFrameStrata, btn, targetStrata) end
    if btn.SetFrameLevel then pcall(btn.SetFrameLevel, btn, baseLevel + 30) end

    btn:ClearAllPoints()
    local maxMin = (border and type(border.MaximizeMinimizeFrame) == "table" and not SafeIsForbidden(border.MaximizeMinimizeFrame)) and border.MaximizeMinimizeFrame or nil
    local closeB = (border and type(border.CloseButton) == "table" and not SafeIsForbidden(border.CloseButton) and border.CloseButton)
        or (not SafeIsForbidden(_G.WorldMapFrameCloseButton) and _G.WorldMapFrameCloseButton) or nil

    local anchorTarget = nil
    if maxMin and maxMin.IsShown then
        local okS, shown = pcall(maxMin.IsShown, maxMin)
        local okW, mw = pcall(maxMin.GetWidth, maxMin)
        if okS and shown and (not okW or (tonumber(mw) or 0) > 4) then
            anchorTarget = maxMin
        end
    end
    if not anchorTarget and closeB and closeB.IsShown then
        local okS, shown = pcall(closeB.IsShown, closeB)
        if okS and shown then anchorTarget = closeB end
    end

    if anchorTarget then
        pcall(btn.SetPoint, btn, "RIGHT", anchorTarget, "LEFT", -8, 0)
    else
        pcall(btn.SetPoint, btn, "TOPRIGHT", host, "TOPRIGHT", -74, -3)
    end
    if btn.Show then pcall(btn.Show, btn) end
end

function MP:UpdateWorldMapButtonVisual()
    local btn = MP.worldToggleBtn
    if SafeIsForbidden(btn) then return end
    local cfg = MP:GetConfig()
    local worldOn = cfg.showWorldPins == true
    local miniOn = cfg.showMinimapPins == true
    local anyOn = worldOn or miniOn
    local label = anyOn and "|cff00ff88WOWEngine: ON|r" or "|cffccccccWOWEngine: OFF|r"
    FitButtonText(btn, label, 6)
    if NS and NS.Theme and type(NS.Theme.GetCurrent) == "function" then
        local spec = NS.Theme:GetCurrent()
        if type(spec) == "table" and btn.SetBackdropColor and btn.SetBackdropBorderColor then
            if spec.id == "default" then
                pcall(btn.SetBackdropColor, btn, 0.04, 0.10, 0.18, 0.96)
                pcall(btn.SetBackdropBorderColor, btn, 0.96, 0.65, 0.14, 0.95)
            else
                pcall(btn.SetBackdropColor, btn, 0.12, 0.10, 0.08, 0.92)
                pcall(btn.SetBackdropBorderColor, btn, 0.72, 0.60, 0.32, 0.95)
            end
        end
    end
end

function MP:AttachWorldMapProvider()
    if not WorldMapFrame or MP.worldProvider then return end

    local provider = (type(CreateFromMixins) == "function" and type(MapCanvasDataProviderMixin) == "table")
        and CreateFromMixins(MapCanvasDataProviderMixin) or {}

    function provider:RemoveAllData()
        pcall(MP.HideWorldPins, MP)
    end
    function provider:RefreshAllData()
        pcall(MP.RefreshWorldMapPins, MP)
    end
    function provider:OnMapChanged()
        pcall(MP.RefreshWorldMapPins, MP)
    end
    function provider:OnShow()
        pcall(MP.RefreshWorldMapPins, MP)
    end
    function provider:OnHide()
        pcall(MP.HideWorldPins, MP)
    end
    function provider:OnCanvasScaleChanged()
        pcall(MP.RefreshWorldMapPins, MP)
    end

    MP.worldProvider = provider

    if type(WorldMapFrame.AddDataProvider) == "function" then
        pcall(WorldMapFrame.AddDataProvider, WorldMapFrame, provider)
    else
        pcall(function()
            WorldMapFrame:HookScript("OnShow", function() MP:RefreshWorldMapPins() end)
            WorldMapFrame:HookScript("OnHide", function() MP:HideWorldPins() end)
        end)
    end

    -- FU-043 / ERR-028 / ERR-030: Non-overlapping World Map menu button anchored in the top-right header bar (clear of bottom coordinates)
    if not MP.worldToggleBtn then
        local hostParent = (type(WorldMapFrame.BorderFrame) == "table") and WorldMapFrame.BorderFrame or WorldMapFrame
        local btn = CreateFrame("Button", "WOWEngineWorldMapPinsBtn", hostParent, "UIPanelButtonTemplate")
        btn:SetSize(126, 22)
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        PositionWorldMapPinsButton(btn)
        btn:SetScript("OnClick", function(_, mouseBtn)
            if mouseBtn == "RightButton" then
                local cfg = MP:GetConfig()
                MP:SetWorldPinsEnabled(not cfg.showWorldPins, true)
                if NS and NS.Print then
                    NS:Print("World Map Vendor & Trainer Pins: " .. (MP:GetConfig().showWorldPins and "|cff00ff00ON|r" or "|cffff9900OFF|r"))
                end
            else
                MP:ToggleControlWindow()
            end
        end)
        btn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            local cfg = MP:GetConfig()
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:AddLine("|cff00aeffWOWEngine|r |cffffd100Map & Minimap Pins|r")
            GameTooltip:AddLine(string.format("World Map Pins: %s  •  Minimap Pins: %s",
                cfg.showWorldPins and "|cff00ff88ON|r" or "|cffff9900OFF|r",
                cfg.showMinimapPins and "|cff00ff88ON|r" or "|cffff9900OFF|r"), 1, 1, 1)
            GameTooltip:AddLine("Left-Click: Open Map & Minimap Pin Controls.", 0.85, 0.9, 1.0, true)
            GameTooltip:AddLine("Right-Click: Quick-toggle World Map Pins ON/OFF.", 0.75, 0.95, 0.80, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        pcall(function()
            WorldMapFrame:HookScript("OnShow", function()
                PositionWorldMapPinsButton(btn)
                MP:UpdateWorldMapButtonVisual()
            end)
            WorldMapFrame:HookScript("OnSizeChanged", function()
                PositionWorldMapPinsButton(btn)
            end)
        end)
        MP.worldToggleBtn = btn
        MP:UpdateWorldMapButtonVisual()
        if NS and NS.Theme and type(NS.Theme.RegisterListener) == "function" then
            NS.Theme:RegisterListener("MapPinsWorldMapBtn", function()
                MP:UpdateWorldMapButtonVisual()
            end)
        end
    else
        PositionWorldMapPinsButton(MP.worldToggleBtn)
        MP:UpdateWorldMapButtonVisual()
    end
end

-- ============================================================
-- MINIMAP PIN OVERLAY (ROTATING & STATIC MINIMAP SAFE)
-- ============================================================
local function GetMinimapRadiusYards()
    -- ERR-093: Prefer native Interface 16001 C_Minimap.GetViewRadius() for exact client pixel-to-yard scale!
    if C_Minimap and type(C_Minimap.GetViewRadius) == "function" then
        local okR, vr = pcall(C_Minimap.GetViewRadius)
        if okR and type(vr) == "number" and vr > 1 then
            return vr
        end
    end
    local zoom = 0
    if Minimap and type(Minimap.GetZoom) == "function" then
        local okZ, z = pcall(Minimap.GetZoom, Minimap)
        if okZ and type(z) == "number" then zoom = z end
    end
    -- Detect minimap indoor zoom state reliably via minimapZoom CVar (avoids false IsIndoors() 2x jumps under archways/buildings!)
    local indoor = false
    if type(GetCVar) == "function" then
        local okMZ, mz = pcall(GetCVar, "minimapZoom")
        local mzNum = okMZ and tonumber(mz) or nil
        if mzNum ~= nil then
            indoor = (mzNum ~= zoom)
        end
    elseif type(IsIndoors) == "function" then
        local okI, res = pcall(IsIndoors)
        if okI and res then indoor = true end
    end
    local tbl = indoor and MINIMAP_RADIUS_INDOOR or MINIMAP_RADIUS_OUTDOOR
    return tbl[zoom] or 133.333333
end

function MP:HideMinimapPins(kindFilter)
    local anyRemaining = false
    for _, btn in ipairs(MP.minimapPinPool) do
        if not kindFilter or (type(btn.entry) == "table" and btn.entry.kind == kindFilter) then
            HidePinButton(btn)
        elseif btn.IsShown and btn:IsShown() then
            anyRemaining = true
        end
    end
    if not kindFilter or not anyRemaining then
        MP.minimapHasVisiblePins = false
    end
end

function MP:RefreshMinimapWaypointPin(mapID, zoneName, pxNorm, pyNorm, mapHalfW, mapHalfH, viewRadiusYards, rotate, sinF, cosF)
    if MP.minimapWaypointPin then MP.minimapWaypointPin:Hide() end
    local wp = MP.activeWaypoint
    if type(wp) ~= "table" or not Minimap or not (Minimap.IsShown and Minimap:IsShown()) then return end
    if not mapID or type(pxNorm) ~= "number" or type(pyNorm) ~= "number" then return end

    local sameMap = (wp.mapID and mapID == wp.mapID)
        or (zoneName and wp.zone and CanonicalZoneName(zoneName) ~= "" and CanonicalZoneName(zoneName) == CanonicalZoneName(wp.zone))
    if not sameMap then
        -- ERR-093: Also allow seamless cross-map projection when player & waypoint share the same continent instanceID (e.g. Durotar <-> Orgrimmar)!
        local tnx, tny = MP:NormalizeCoordPair(wp.nx or wp.x, wp.ny or wp.y)
        local tInst = (wp.mapID and tnx and tny) and select(1, GetWorldPosYardsFromMap(wp.mapID, tnx, tny)) or nil
        local pInst = tInst and select(1, GetPlayerWorldPosYards(mapID, pxNorm, pyNorm)) or nil
        if not (tInst and pInst and tInst == pInst) then
            return
        end
    end

    local distYards, dxYards, dyYards = MP:ComputeDistanceYards(mapID, pxNorm, pyNorm, wp)
    if not distYards or not dxYards or not dyYards then return end
    local rx, ry = dxYards, dyYards
    if rotate then
        rx = (dxYards * cosF) + (dyYards * sinF)
        ry = -(dxYards * sinF) + (dyYards * cosF)
    end
    -- ERR-093: True unshrunk normalized minimap projection (matches Blizzard & HereBeDragons 1:1!)
    local diffX = rx / viewRadiusYards
    local diffY = ry / viewRadiusYards
    local rimLimit = 0.90
    local normDist = math.sqrt((diffX * diffX) + (diffY * diffY))
    if normDist > rimLimit and normDist > 0.0001 then
        -- Clamp active waypoint cleanly onto the minimap rim without distorting interior positions!
        local factor = rimLimit / normDist
        diffX = diffX * factor
        diffY = diffY * factor
    end
    local offX = diffX * mapHalfW
    local offY = diffY * mapHalfH
    local btn = MP.minimapWaypointPin
    if not btn then
        btn = CreateActiveWaypointButton(Minimap, 16)
        btn:SetFrameStrata("MEDIUM")
        btn:SetFrameLevel(22)
        MP.minimapWaypointPin = btn
    end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", offX, offY)
    btn:Show()
end

function MP:RefreshMinimapPins(force)
    if not Minimap or not (Minimap.IsShown and Minimap:IsShown()) then
        MP:HideMinimapPins()
        if MP.minimapWaypointPin then MP.minimapWaypointPin:Hide() end
        MP._lastMinimapState = nil
        return
    end
    local cfg = MP:GetConfig()
    local showRegular = (cfg.showMinimapPins == true) and (cfg.showVendors or cfg.showTrainers or cfg.showCampFeatures)
    local hasActiveWp = (type(MP.activeWaypoint) == "table")
    if (not showRegular) and (not hasActiveWp) then
        MP:HideMinimapPins()
        if MP.minimapWaypointPin then MP.minimapWaypointPin:Hide() end
        MP._lastMinimapState = nil
        return
    end

    local mapID, _, _, zoneName, pxNorm, pyNorm = MP:GetPlayerMapContext()
    -- Require valid live mapID and normalized player coords (hides pins cleanly in instances/loading)
    if not mapID or type(pxNorm) ~= "number" or type(pyNorm) ~= "number" then
        MP:HideMinimapPins()
        if MP.minimapWaypointPin then MP.minimapWaypointPin:Hide() end
        MP._lastMinimapState = nil
        return
    end

    local mmW = (type(Minimap.GetWidth) == "function" and Minimap:GetWidth()) or 140
    local mmH = (type(Minimap.GetHeight) == "function" and Minimap:GetHeight()) or 140
    -- ERR-093: Exact unshrunk half-dimensions (NO -6px shrinkage on projection scale!)
    local mapHalfW = mmW * 0.5
    local mapHalfH = mmH * 0.5
    if mapHalfW < 20 then mapHalfW = 70 end
    if mapHalfH < 20 then mapHalfH = 70 end
    local viewRadiusYards = GetMinimapRadiusYards()
    local cfgRangeYards = tonumber(cfg.minimapRangeYards)
    local maxRangeYards = (cfgRangeYards and cfgRangeYards > 0) and math.min(viewRadiusYards, cfgRangeYards) or viewRadiusYards

    local rotate = false
    if type(GetCVarBool) == "function" then
        local okR, rotVal = pcall(GetCVarBool, "rotateMinimap")
        if okR and rotVal == true then rotate = true end
    elseif type(GetCVar) == "function" then
        local okR, rotVal = pcall(GetCVar, "rotateMinimap")
        if okR and (rotVal == "1" or rotVal == 1 or rotVal == true) then rotate = true end
    end
    local facingVal = 0
    local sinF, cosF = 0, 1
    if rotate and type(GetPlayerFacing) == "function" then
        local okF, facing = pcall(GetPlayerFacing)
        if okF and type(facing) == "number" then
            facingVal = facing
            sinF = math.sin(facing)
            cosF = math.cos(facing)
        end
    end

    if hasActiveWp then
        pcall(MP.RefreshMinimapWaypointPin, MP, mapID, zoneName, pxNorm, pyNorm, mapHalfW, mapHalfH, viewRadiusYards, rotate, sinF, cosF)
    elseif MP.minimapWaypointPin then
        MP.minimapWaypointPin:Hide()
    end

    if not showRegular then
        MP:HideMinimapPins()
        return
    end

    -- O(1) stationary fast-skip: zero loop, zero SetPoint, zero GC when player & minimap state unchanged (FU-068)
    local rev = MP._entriesRev or 0
    local toggleSig = (cfg.showVendors and 1 or 0) + (cfg.showTrainers and 2 or 0) + (cfg.showOppositeFaction and 4 or 0) + (cfg.showCampFeatures and 8 or 0)
    local prev = MP._lastMinimapState
    if not force and prev
        and prev.rev == rev
        and prev.mapID == mapID
        and prev.zoneName == zoneName
        and prev.toggleSig == toggleSig
        and prev.rotate == rotate
        and prev.viewRadiusYards == viewRadiusYards
        and prev.maxRangeYards == maxRangeYards
        and prev.mapHalfW == mapHalfW
        and prev.mapHalfH == mapHalfH
        and math.abs(pxNorm - prev.px) < 0.00003
        and math.abs(pyNorm - prev.py) < 0.00003
        and (not rotate or math.abs(facingVal - prev.facing) < 0.004) then
        return
    end
    MP._lastMinimapState = {
        rev = rev,
        mapID = mapID,
        zoneName = zoneName,
        toggleSig = toggleSig,
        rotate = rotate,
        viewRadiusYards = viewRadiusYards,
        maxRangeYards = maxRangeYards,
        mapHalfW = mapHalfW,
        mapHalfH = mapHalfH,
        px = pxNorm,
        py = pyNorm,
        facing = facingVal,
    }

    local zoneEntries = GetMinimapZoneEntries(mapID, zoneName)
    local used = 0
    local rimLimitSq = 0.90 * 0.90
    for _, entry in ipairs(zoneEntries) do
        if MP:IsEntryVisibleByToggles(entry) then
            local distYards, dxYards, dyYards = MP:ComputeDistanceYards(mapID, pxNorm, pyNorm, entry)
            if distYards and dxYards and dyYards then
                entry.lastDistYards = distYards
                -- Only render pins strictly within active minimap range (never clamp/cluster far pins onto the rim)
                if distYards <= maxRangeYards then
                    local rx, ry = dxYards, dyYards
                    if rotate then
                        -- Counter-clockwise player facing: rotate world delta so player's facing points UP (+Y)
                        rx = (dxYards * cosF) + (dyYards * sinF)
                        ry = -(dxYards * sinF) + (dyYards * cosF)
                    end
                    local diffX = rx / viewRadiusYards
                    local diffY = ry / viewRadiusYards
                    if ((diffX * diffX) + (diffY * diffY)) <= rimLimitSq then
                        local offX = diffX * mapHalfW
                        local offY = diffY * mapHalfH
                        used = used + 1
                        local btn = MP.minimapPinPool[used]
                        if not btn then
                            btn = CreatePinButton(Minimap, 12)
                            btn:SetFrameStrata("MEDIUM")
                            btn:SetFrameLevel(15)
                            MP.minimapPinPool[used] = btn
                        end
                        if not MP.analysisCache[entry.key] then
                            MP:AnalyzeEntry(entry, { source = "minimap", triggerAlert = false })
                        end
                        StylePinButton(btn, entry)
                        btn:SetScale(1)
                        btn:SetAlpha(0.96)
                        btn:ClearAllPoints()
                        btn:SetPoint("CENTER", Minimap, "CENTER", offX, offY)
                        btn:Show()
                    end
                end
            end
        end
    end

    for i = used + 1, #MP.minimapPinPool do
        HidePinButton(MP.minimapPinPool[i])
    end
    MP.minimapHasVisiblePins = (used > 0)
end

function MP:RefreshAllPins()
    MP._lastMinimapState = nil
    if WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() then
        pcall(MP.HideWorldPins, MP)
        pcall(MP.RefreshWorldMapPins, MP)
    else
        pcall(MP.HideWorldPins, MP)
    end
    pcall(MP.RefreshMinimapPins, MP, true)
    if type(MP.UpdateMinimapLoopState) == "function" then
        MP:UpdateMinimapLoopState()
    end
end

local pinRefreshPending = false
local pinRefreshInvalidate = false
local pinRefreshDeferredCombat = false
function MP:SchedulePinRefresh(invalidateCache)
    if invalidateCache then
        pinRefreshInvalidate = true
    end
    if InCombatLockdown and InCombatLockdown() then
        pinRefreshDeferredCombat = true
        return
    end
    if pinRefreshPending then return end
    pinRefreshPending = true
    local function doPinRefresh()
        pinRefreshPending = false
        if InCombatLockdown and InCombatLockdown() then
            pinRefreshDeferredCombat = true
            return
        end
        pinRefreshDeferredCombat = false
        local doInv = pinRefreshInvalidate
        pinRefreshInvalidate = false
        if doInv then
            MP.analysisCache = {}
            MP._lastRangeScanPos = nil
        end
        pcall(MP.RunMinimapRangeScan, MP, false)
        pcall(MP.RefreshAllPins, MP)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.60, doPinRefresh)
    else
        doPinRefresh()
    end
end

function MP:RebuildAndRefreshAll()
    MP.analysisCache = {}
    MP:BuildEntries()
    MP:RunMinimapRangeScan(false)
    MP:RefreshAllPins()
    if MP.controlFrame and MP.controlFrame:IsShown() then
        pcall(MP.RefreshControlWindow, MP)
    end
end

-- ============================================================
-- STANDALONE BLIZZARD BLUE & GOLD PIN TOGGLES & RANGE WINDOW
-- ============================================================
local function CreatePinCheckbox(parent, label, getFn, setFn)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetWidth(210)
    txt:SetJustifyH("LEFT")
    txt:SetText(label)
    cb.labelText = txt
    cb:SetScript("OnClick", function(self)
        setFn(self:GetChecked() and true or false)
        MP:RefreshAllPins()
        if MP.controlFrame and MP.controlFrame:IsShown() then
            MP:RefreshControlWindow()
        end
    end)
    function cb:Refresh()
        self:SetChecked(getFn() and true or false)
    end
    return cb
end

function MP:RefreshControlWindow()
    local f = MP.controlFrame
    if not f then return end
    local cfg = MP:GetConfig()

    for _, cb in ipairs(f.checkboxes or {}) do
        cb:Refresh()
    end

    local mapID, _, _, zoneName, pxNorm, pyNorm = MP:GetPlayerMapContext()
    local rangeYards = tonumber(cfg.minimapRangeYards) or 120
    local zoneEntries = {}
    local totalVendors, totalTrainers = 0, 0
    for _, entry in ipairs(MP.entries) do
        if entry.kind == "vendor" then totalVendors = totalVendors + 1 else totalTrainers = totalTrainers + 1 end
        if MP:IsEntryEligibleForFaction(entry) and EntryMatchesMap(entry, mapID, zoneName, true) then
            local dist = (pxNorm and pyNorm) and MP:ComputeDistanceYards(mapID, pxNorm, pyNorm, entry) or nil
            entry.lastDistYards = dist
            if not MP.analysisCache[entry.key] then
                MP:AnalyzeEntry(entry, { source = "control_ui", triggerAlert = false })
            end
            table.insert(zoneEntries, entry)
        end
    end

    table.sort(zoneEntries, function(a, b)
        local da = a.lastDistYards or 999999
        local db = b.lastDistYards or 999999
        if math.abs(da - db) > 0.5 then return da < db end
        return tostring(a.name) < tostring(b.name)
    end)

    f.subtitle:SetText(string.format("Catalog: |cffffd100%d Vendors|r • |cff00aeff%d Trainers|r  |  Zone: |cff00ff00%s|r (Range: %d yd)",
        totalVendors, totalTrainers, tostring(zoneName or "Unknown"), rangeYards))

    local maxRows = 7
    for i = 1, maxRows do
        local row = f.rows[i]
        local entry = zoneEntries[i]
        if entry then
            local analysis = MP.analysisCache[entry.key]
            local inRange = (entry.lastDistYards ~= nil and entry.lastDistYards <= rangeYards)
            local kindTag = (entry.kind == "vendor") and "|cffffd100[V]|r" or "|cff00aeff[T]|r"
            local distStr = entry.lastDistYards and string.format("%.0fyd", entry.lastDistYards) or "--"
            local rangeCol = inRange and "|cff00ff00" or "|cffaaaaaa"
            row.nameTxt:SetText(string.format("%s %s %s(%s)|r", kindTag, tostring(entry.name), rangeCol, distStr))
            row.statTxt:SetText(tostring((analysis and analysis.summary) or "Always-On Pin"))
            row.pinBtn:SetScript("OnClick", function()
                if NS.WaveTracker and type(NS.WaveTracker.PlaceMapPin) == "function" then
                    NS.WaveTracker:PlaceMapPin(entry.mapID, entry.x, entry.y, entry.zone, entry.name, "|cffffd100" .. entry.name .. "|r", {
                        kind = (entry.kind == "vendor") and "vendor" or "trainer",
                        npcID = entry.npcID,
                        npcName = entry.name,
                        entryKey = entry.key,
                    })
                end
            end)
            row.scanBtn:SetScript("OnClick", function()
                MP:AnalyzeEntry(entry, { source = "manual_scan", triggerAlert = true })
                MP:RefreshAllPins()
                MP:RefreshControlWindow()
            end)
            row:Show()
        else
            row:Hide()
        end
    end

    if #zoneEntries == 0 then
        f.emptyTxt:Show()
    else
        f.emptyTxt:Hide()
    end
end

function MP:ToggleControlWindow()
    local f = MP.controlFrame
    if f and f:IsShown() then
        f:Hide()
        return
    end
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("mappins")
    end

    if not f then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        f = CreateFrame("Frame", "WOWEngineMapPinsFrame", UIParent, template)
        f:SetSize(500, 434)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        ApplyBlueGoldBackdrop(f, 0.96)
        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEngineMapPinsFrame") end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Map Pins & Minimap-Range Analyzer|r")

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetSize(24, 24)
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        subtitle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -34)
        subtitle:SetJustifyH("LEFT")
        f.subtitle = subtitle

        local cbs = {}
        local cbWorld = CreatePinCheckbox(f, "Show World Map Pins",
            function() return MP:GetConfig().showWorldPins end,
            function(v) MP:SetWorldPinsEnabled(v, true) end)
        cbWorld:SetPoint("TOPLEFT", 14, -56)
        table.insert(cbs, cbWorld)

        local cbMini = CreatePinCheckbox(f, "Show Minimap Pins",
            function() return MP:GetConfig().showMinimapPins end,
            function(v) MP:SetMinimapPinsEnabled(v, true) end)
        cbMini:SetPoint("TOPLEFT", 252, -56)
        table.insert(cbs, cbMini)

        local cbVend = CreatePinCheckbox(f, "Show All Recipe Vendors",
            function() return MP:GetConfig().showVendors end,
            function(v) MP:GetConfig().showVendors = v end)
        cbVend:SetPoint("TOPLEFT", 14, -80)
        table.insert(cbs, cbVend)

        local cbTrain = CreatePinCheckbox(f, "Show All Profession Trainers",
            function() return MP:GetConfig().showTrainers end,
            function(v) MP:GetConfig().showTrainers = v end)
        cbTrain:SetPoint("TOPLEFT", 252, -80)
        table.insert(cbs, cbTrain)

        local cbRange = CreatePinCheckbox(f, "Auto-Analyze in Minimap Range",
            function() return MP:GetConfig().minimapRangeAnalysis end,
            function(v) MP:GetConfig().minimapRangeAnalysis = v end)
        cbRange:SetPoint("TOPLEFT", 14, -104)
        table.insert(cbs, cbRange)

        local cbAlerts = CreatePinCheckbox(f, "Show Range Guidance Alerts",
            function() return MP:GetConfig().minimapAlerts end,
            function(v) MP:GetConfig().minimapAlerts = v end)
        cbAlerts:SetPoint("TOPLEFT", 252, -104)
        table.insert(cbs, cbAlerts)

        local cbOpp = CreatePinCheckbox(f, "Show Opposite Faction NPCs",
            function() return MP:GetConfig().showOppositeFaction end,
            function(v) MP:GetConfig().showOppositeFaction = v end)
        cbOpp:SetPoint("TOPLEFT", 14, -128)
        table.insert(cbs, cbOpp)

        local cbLim = CreatePinCheckbox(f, "Include Limited-Supply Vendors",
            function() return type(WOWEngineDB) == "table" and WOWEngineDB.showLimitedSupplyVendors == true end,
            function(v)
                if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
                WOWEngineDB = WOWEngineDB or {}
                WOWEngineDB.showLimitedSupplyVendors = v and true or false
                if NS.VendorRecipeAlert and NS.VendorRecipeAlert.matrixFrame and NS.VendorRecipeAlert.matrixFrame:IsShown() then
                    pcall(function() NS.VendorRecipeAlert:RefreshRecipeMatrix() end)
                end
            end)
        cbLim:SetPoint("TOPLEFT", 252, -128)
        table.insert(cbs, cbLim)

        local cbCamp = CreatePinCheckbox(f, "Show Camp Features & Unlocks",
            function() return MP:GetConfig().showCampFeatures end,
            function(v) MP:GetConfig().showCampFeatures = v end)
        cbCamp:SetPoint("TOPLEFT", 14, -152)
        table.insert(cbs, cbCamp)

        f.checkboxes = cbs

        local listHdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        listHdr:SetPoint("TOPLEFT", 14, -182)
        listHdr:SetText("|cffffd100Current Zone Vendors, Trainers & Camp Unlocks (Closest First):|r")

        local emptyTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        emptyTxt:SetPoint("TOPLEFT", 14, -208)
        emptyTxt:SetText("|cffaaaaaaNo catalog vendors, trainers, or camp unlocks in this zone (open World Map to inspect all zones).|r")
        emptyTxt:Hide()
        f.emptyTxt = emptyTxt

        f.rows = {}
        for i = 1, 7 do
            local row = CreateFrame("Frame", nil, f)
            row:SetSize(472, 26)
            row:SetPoint("TOPLEFT", 14, -204 - (i - 1) * 27)
            local rbg = row:CreateTexture(nil, "BACKGROUND")
            rbg:SetAllPoints(row)
            if rbg.SetColorTexture then
                rbg:SetColorTexture(0.06, 0.14, 0.28, (i % 2 == 0) and 0.55 or 0.30)
            end

            local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nameTxt:SetPoint("LEFT", 6, 0)
            nameTxt:SetWidth(182)
            nameTxt:SetJustifyH("LEFT")
            if nameTxt.SetWordWrap then nameTxt:SetWordWrap(false) end
            row.nameTxt = nameTxt

            local statTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            statTxt:SetPoint("LEFT", nameTxt, "RIGHT", 6, 0)
            statTxt:SetWidth(158)
            statTxt:SetJustifyH("LEFT")
            if statTxt.SetWordWrap then statTxt:SetWordWrap(false) end
            row.statTxt = statTxt

            local pinBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            pinBtn:SetSize(50, 20)
            pinBtn:SetPoint("RIGHT", -64, 0)
            FitButtonText(pinBtn, "Pin", 4)
            row.pinBtn = pinBtn

            local scanBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            scanBtn:SetSize(58, 20)
            scanBtn:SetPoint("RIGHT", -4, 0)
            FitButtonText(scanBtn, "Scan", 4)
            row.scanBtn = scanBtn

            row:Hide()
            f.rows[i] = row
        end

        local scanNowBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        scanNowBtn:SetSize(140, 24)
        scanNowBtn:SetPoint("BOTTOMLEFT", 14, 10)
        FitButtonText(scanNowBtn, "Analyze Range Now", 6)
        scanNowBtn:SetScript("OnClick", function()
            local n = MP:RunMinimapRangeScan(true)
            MP:RefreshControlWindow()
            if NS and NS.Print then
                NS:Print(string.format("Analyzed |cff00ff00%d|r vendor/trainer NPC(s) in minimap range.", n))
            end
        end)

        local matrixBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        matrixBtn:SetSize(124, 24)
        matrixBtn:SetPoint("LEFT", scanNowBtn, "RIGHT", 8, 0)
        FitButtonText(matrixBtn, "Recipe Matrix", 6)
        matrixBtn:SetScript("OnClick", function()
            -- ERR-029: Hide Map Pins Analyzer before opening Recipe Matrix so its close 'X' button never bleeds through
            f:Hide()
            if NS.VendorRecipeAlert and NS.VendorRecipeAlert.OpenRecipeMatrix then
                NS.VendorRecipeAlert:OpenRecipeMatrix()
            elseif NS.VendorRecipeAlert and NS.VendorRecipeAlert.ToggleRecipeMatrix then
                NS.VendorRecipeAlert:ToggleRecipeMatrix()
            end
        end)

        local closeFootBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFootBtn:SetSize(84, 24)
        closeFootBtn:SetPoint("BOTTOMRIGHT", -14, 10)
        FitButtonText(closeFootBtn, "Close", 6)
        closeFootBtn:SetScript("OnClick", function() f:Hide() end)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = subtitle,
                onThemeChanged = function()
                    if type(MP.UpdateWorldMapButtonVisual) == "function" then
                        pcall(MP.UpdateWorldMapButtonVisual, MP)
                    end
                end,
            })
        end

        MP.controlFrame = f
    end

    MP:RefreshControlWindow()
    f:Show()
    f:Raise()
end

-- ============================================================
-- INITIALIZATION, EVENT HANDLERS & THROTTLED UPDATE LOOPS
-- ============================================================
function MP:Init()
    if MP.initialized then
        MP:RebuildAndRefreshAll()
        return
    end
    MP.initialized = true

    MP:BuildEntries()
    MP:AttachWorldMapProvider()
    MP:RefreshAllPins()

    -- OPT-1: Zero-CPU dynamic minimap loop (attaches OnUpdate ONLY while pins or range analysis are active!)
    if not MP.minimapUpdateFrame then
        local uf = CreateFrame("Frame")
        local mmElapsed = 0
        local rangeElapsed = 0
        local function MinimapLoop_OnUpdate(self, dt)
            local step = dt or 0
            mmElapsed = mmElapsed + step
            rangeElapsed = rangeElapsed + step
            if mmElapsed < 0.05 and rangeElapsed < 5.0 then
                return
            end
            local cfg = MP:GetConfig()
            local needPins = ((cfg.showMinimapPins == true) and (cfg.showVendors or cfg.showTrainers or cfg.showCampFeatures))
                or (type(MP.activeWaypoint) == "table")
            local needHide = MP.minimapHasVisiblePins == true
            local needRange = cfg.minimapRangeAnalysis == true
            if mmElapsed >= 0.05 then
                mmElapsed = 0
                if needPins then
                    pcall(MP.RefreshMinimapPins, MP, false)
                elseif needHide then
                    pcall(MP.HideMinimapPins, MP)
                end
            end
            if rangeElapsed >= 5.0 then
                rangeElapsed = 0
                if needRange and not (InCombatLockdown and InCombatLockdown()) then
                    pcall(MP.RunMinimapRangeScan, MP, false)
                end
            end
            if (not needPins) and (not MP.minimapHasVisiblePins) and (not needRange) then
                self:SetScript("OnUpdate", nil)
                MP._minimapLoopActive = false
            end
        end
        function MP:UpdateMinimapLoopState()
            local cfg = MP:GetConfig()
            local need = ((cfg.showMinimapPins == true) and (cfg.showVendors or cfg.showTrainers or cfg.showCampFeatures))
                or (type(MP.activeWaypoint) == "table")
                or (MP.minimapHasVisiblePins == true)
                or (cfg.minimapRangeAnalysis == true)
            if need then
                if not MP._minimapLoopActive then
                    mmElapsed = 0
                    rangeElapsed = 0
                    uf:SetScript("OnUpdate", MinimapLoop_OnUpdate)
                    MP._minimapLoopActive = true
                end
            elseif MP._minimapLoopActive then
                uf:SetScript("OnUpdate", nil)
                MP._minimapLoopActive = false
            end
        end
        MP.minimapUpdateFrame = uf
        MP:UpdateMinimapLoopState()
    end

    -- Event listener for zone changes, nameplate/target/mouseover, merchant/trainer, bags/skills
    local ev = CreateFrame("Frame")
    local evList = {
        "PLAYER_ENTERING_WORLD",
        "ZONE_CHANGED_NEW_AREA",
        "ZONE_CHANGED",
        "ZONE_CHANGED_INDOORS",
        "MINIMAP_UPDATE_ZOOM",
        "CVAR_UPDATE",
        "NAME_PLATE_UNIT_ADDED",
        "UNIT_NAME_UPDATE",
        "PLAYER_TARGET_CHANGED",
        "UPDATE_MOUSEOVER_UNIT",
        "GOSSIP_SHOW",
        "PLAYER_SOFT_INTERACT_CHANGED",
        "VIGNETTE_MINIMAP_UPDATED",
        "VIGNETTES_UPDATED",
        "MERCHANT_SHOW",
        "TRAINER_SHOW",
        "TRAINER_UPDATE",
        "TRAINER_CLOSED",
        "PLAYER_REGEN_ENABLED",
        "BANKFRAME_OPENED",
        "SKILL_LINES_CHANGED",
        "NEW_RECIPE_LEARNED",
        "LEARNED_SPELL_IN_TAB",
        "PLAYER_LEVEL_UP",
    }
    for _, eName in ipairs(evList) do
        pcall(ev.RegisterEvent, ev, eName)
    end
    -- Top-level event dispatcher (eliminates per-event closure allocation, FU-068)
    local function HandleMapPinsEvent(event, arg1)
        if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            MP:AttachWorldMapProvider()
            MP:RebuildAndRefreshAll()
        elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
            MP:SchedulePinRefresh(false)
        elseif event == "MINIMAP_UPDATE_ZOOM" then
            MP._lastMinimapState = nil
            pcall(MP.RefreshMinimapPins, MP, true)
        elseif event == "CVAR_UPDATE" then
            if arg1 == "rotateMinimap" or arg1 == "ROTATE_MINIMAP" or arg1 == "minimapZoom" or arg1 == "minimapInsideZoom" then
                MP._lastMinimapState = nil
                pcall(MP.RefreshMinimapPins, MP, true)
            end
        elseif event == "NAME_PLATE_UNIT_ADDED" then
            if type(arg1) == "string" and arg1 ~= ""
                and not (InCombatLockdown and InCombatLockdown())
                and not (UnitCanAttack and UnitCanAttack("player", arg1))
                and not (UnitIsDead and UnitIsDead(arg1)) then
                MP:CheckUnitNPC(arg1, "nameplate")
            end
        elseif event == "UNIT_NAME_UPDATE" then
            if type(arg1) == "string" and string.sub(arg1, 1, 9) == "nameplate"
                and not (InCombatLockdown and InCombatLockdown())
                and not (UnitCanAttack and UnitCanAttack("player", arg1))
                and not (UnitIsDead and UnitIsDead(arg1)) then
                MP:CheckUnitNPC(arg1, "nameplate")
            end
        elseif event == "PLAYER_TARGET_CHANGED" then
            if not (InCombatLockdown and InCombatLockdown())
                and not (UnitIsPlayer and UnitIsPlayer("target"))
                and not (UnitCanAttack and UnitCanAttack("player", "target"))
                and not (UnitIsDead and UnitIsDead("target")) then
                MP:CheckUnitNPC("target", "target")
            end
        elseif event == "UPDATE_MOUSEOVER_UNIT" then
            if not (InCombatLockdown and InCombatLockdown())
                and not (UnitIsPlayer and UnitIsPlayer("mouseover"))
                and not (UnitCanAttack and UnitCanAttack("player", "mouseover"))
                and not (UnitIsDead and UnitIsDead("mouseover")) then
                MP:CheckUnitNPC("mouseover", "mouseover")
            end
        elseif event == "GOSSIP_SHOW" then
            local gUnit = (UnitExists and UnitExists("npc") and "npc") or "target"
            if not (UnitIsPlayer and UnitIsPlayer(gUnit))
                and not (UnitCanAttack and UnitCanAttack("player", gUnit))
                and not (UnitIsDead and UnitIsDead(gUnit)) then
                MP:CheckUnitNPC(gUnit, "gossip")
            end
        elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
            if not (InCombatLockdown and InCombatLockdown())
                and not (UnitIsPlayer and UnitIsPlayer("softinteract"))
                and not (UnitCanAttack and UnitCanAttack("player", "softinteract"))
                and not (UnitIsDead and UnitIsDead("softinteract")) then
                MP:CheckUnitNPC("softinteract", "softinteract")
            end
        elseif event == "VIGNETTE_MINIMAP_UPDATED" then
            local VRA = NS and NS.VendorRecipeAlert
            if VRA and type(VRA.ProcessVignetteGUID) == "function" then
                if arg1 then
                    VRA:ProcessVignetteGUID(arg1)
                elseif type(VRA.ScanActiveVignettes) == "function" then
                    VRA:ScanActiveVignettes()
                end
            end
        elseif event == "VIGNETTES_UPDATED" then
            local VRA = NS and NS.VendorRecipeAlert
            if VRA and type(VRA.ScanActiveVignettes) == "function" then
                VRA:ScanActiveVignettes()
            end
        elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
            MP:ScanOpenTrainer()
        elseif event == "TRAINER_CLOSED" then
            MP:ReevaluateActiveTrainerAlerts()
        elseif event == "MERCHANT_SHOW" then
            MP:RebuildAndRefreshAll()
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pinRefreshDeferredCombat then
                pinRefreshDeferredCombat = false
                MP:SchedulePinRefresh(pinRefreshInvalidate)
            end
        elseif event == "BANKFRAME_OPENED" then
            local cfg = MP:GetConfig()
            if cfg.showWorldPins or cfg.showMinimapPins or (MP.controlFrame and MP.controlFrame:IsShown()) then
                MP:SchedulePinRefresh(true)
            end
        elseif event == "SKILL_LINES_CHANGED" or event == "NEW_RECIPE_LEARNED" or event == "LEARNED_SPELL_IN_TAB" or event == "PLAYER_LEVEL_UP" then
            -- ERR-083: If the Blizzard Trainer window is open when learning a profession/recipe, refresh live trainer services FIRST
            -- so SKILL_LINES_CHANGED + TRAINER_UPDATE never race with stale pre-training scans!
            if TrainerFrame and TrainerFrame.IsShown and TrainerFrame:IsShown() then
                MP:ScanOpenTrainer()
            else
                MP:ReevaluateActiveTrainerAlerts()
            end
            local cfg = MP:GetConfig()
            if cfg.showWorldPins or cfg.showMinimapPins or cfg.minimapRangeAnalysis or (MP.controlFrame and MP.controlFrame:IsShown()) then
                MP:SchedulePinRefresh(true)
            end
        end
    end

    ev:SetScript("OnEvent", function(_, event, arg1)
        local ok, err = pcall(HandleMapPinsEvent, event, arg1)
        if not ok and NS and NS.RecordError then
            NS:RecordError("MapPins:" .. tostring(event), err)
        end
    end)

    MP:RunMinimapRangeScan(false)
end
