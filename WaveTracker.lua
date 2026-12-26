local addonName, NS = ...
NS.WaveTracker = {}
local WT = NS.WaveTracker
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

WT.frame = nil
WT.gatePrompt = nil
WT.questieDock = nil
WT.manageFrame = nil
WT.managePage = 1
WT.trainerPinFrame = nil
WT.trainerPinFullList = {}
WT.trainerPinList = {}
WT.trainerPinCityFilter = "All"
WT.trainerPinSelected = 1
WT.trainerPinPage = 1
WT.lastTomTomUID = nil
WT.activeTab = "checklist"

local function ApplyBlueGoldBackdrop(f, alpha, opts)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        local regOpts = type(opts) == "table" and opts or {}
        if regOpts.kind == nil then regOpts.kind = "window" end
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
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            f:SetBackdropColor(0.04, 0.09, 0.19, alpha or 0.94)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.95)
        end)
        if ok then return end
    end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then
        bg:SetColorTexture(0.04, 0.09, 0.19, alpha or 0.94)
    else
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.04, 0.09, 0.19, alpha or 0.94)
    end
end

-- Cross-client Quest Completion Check
function WT:IsQuestCompleted(questID)
    if not questID then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, questID)
        if ok and done then return true end
    elseif IsQuestFlaggedCompleted then
        local ok, done = pcall(IsQuestFlaggedCompleted, questID)
        if ok and done then return true end
    end
    return false
end

function WT:IsQuestieLoaded()
    return (_G.Questie ~= nil) or (_G.QuestieLoader ~= nil) or (_G.Questie_BaseFrame ~= nil) or C.IsAddOnLoaded("Questie")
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

-- Locate Questie's live Quest Tracker frame (which replaces Blizzard's quest list), with clean fallback
function WT:FindQuestTrackerAnchor()
    local candidates = {
        { frame = _G.Questie_HeaderFrame, name = "Questie Tracker" },
        { frame = _G.Questie_BaseFrame,   name = "Questie Tracker" },
        { frame = _G.QuestieTracker,      name = "Questie Tracker" },
        { frame = _G.ObjectiveTrackerFrame, name = "Objective Tracker" },
        { frame = _G.QuestWatchFrame,     name = "Quest Watch" },
    }
    for _, c in ipairs(candidates) do
        if SafeIsFrameShown(c.frame) then
            return c.frame, c.name
        end
    end
    -- Second pass: return Questie_BaseFrame even if currently collapsed/empty
    for _, c in ipairs(candidates) do
        if not SafeIsForbiddenFrame(c.frame) then
            return c.frame, c.name
        end
    end
    return nil, "HUD"
end

function WT:GetActiveQuestCount()
    local active = 0
    local completedInLog = 0

    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        local okNum, numEntries = pcall(C_QuestLog.GetNumQuestLogEntries)
        if okNum and numEntries then
            for i = 1, numEntries do
                local okInfo, info = pcall(C_QuestLog.GetInfo, i)
                if okInfo and info and not info.isHeader and not info.isHidden then
                    active = active + 1
                    if info.questID and C_QuestLog.IsComplete then
                        local okDone, isDone = pcall(C_QuestLog.IsComplete, info.questID)
                        if okDone and isDone then
                            completedInLog = completedInLog + 1
                        end
                    end
                end
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        local okNum, numEntries = pcall(GetNumQuestLogEntries)
        if okNum and numEntries then
            for i = 1, numEntries do
                local okT, _, _, _, isHeader, _, isComplete = pcall(GetQuestLogTitle, i)
                if okT and not isHeader then
                    active = active + 1
                    if isComplete == 1 then
                        completedInLog = completedInLog + 1
                    end
                end
            end
        end
    end

    return active, completedInLog
end

WT.TRAINERS = {
    Horde = {
        Herbalism      = "Orgrimmar (The Drag 55.6, 39.6) — Jandi | Thunder Bluff (49.8, 39.8) — Komin Winterhoof",
        Alchemy        = "Orgrimmar (The Drag 56.6, 33.4) — Yelmak | Undercity (Apothecarium 47.6, 73.2) — Doctor Herbert Halsey | Artisan: Swamp of Sorrows (Stonard 48.4, 55.8) — Rogvar",
        Enchanting     = "Orgrimmar (The Drag 53.8, 38.2) — Godan | Undercity (Magic Quarter 61.8, 61.2) — Lavinia Crowe",
        Mining         = "Orgrimmar (Valley of Honor 73.0, 26.8) — Makaru | Thunder Bluff (34.6, 57.6) — Brek Stonehoof",
        Blacksmithing  = "Orgrimmar (Valley of Honor 81.2, 22.8) — Saru Steelfury | Thunder Bluff (39.4, 55.6) — Karn Stonehoof",
        Engineering    = "Orgrimmar (Valley of Honor 75.8, 25.0) — Roxxik | Undercity (Rogues' Quarter 76.0, 73.8) — Graham Van Talen",
        Leatherworking = "Orgrimmar (The Drag 63.2, 44.6) — Karolek | Thunder Bluff (41.8, 42.6) — Una",
        Skinning       = "Orgrimmar (The Drag 63.2, 45.2) — Thuwd | Thunder Bluff (44.4, 43.2) — Mooranta",
        Tailoring      = "Orgrimmar (The Drag 63.4, 50.0) — Magar | Undercity (Magic Quarter 70.6, 30.2) — Josef Gregorian",
        Cooking        = "Orgrimmar (The Drag 57.4, 53.6) — Zamja | Thunder Bluff (51.0, 52.8) — Aska Mistrunner",
        Fishing        = "Orgrimmar (Valley of Honor 69.8, 29.6) — Lumak | Thunder Bluff (55.8, 46.8) — Kah Mistrunner",
        ["First Aid"]  = "Orgrimmar (Valley of Spirits 34.2, 84.4) — Arnok | Undercity (Rogues' Quarter 73.4, 55.6) — Mary Edras",
    },
    Alliance = {
        Herbalism      = "Stormwind (Mage Quarter 44.6, 77.6) — Tannysa | Ironforge (Mystic Ward 55.6, 58.6) — Reyna Stonebranch",
        Alchemy        = "Stormwind (Mage Quarter 46.6, 79.4) — Lilyssia Nightbreeze | Ironforge (Tinker Town 66.6, 55.2) — Tally Berryfizz | Artisan: Feralas (Feathermoon Stronghold 32.6, 43.8) — Kylanna Windwhisper",
        Enchanting     = "Stormwind (Mage Quarter 43.2, 64.2) — Lucan Cordell | Ironforge (Hall of Explorers 60.0, 45.4) — Gimble Thistlefuzz",
        Mining         = "Stormwind (Dwarven District 51.2, 17.2) — Gelman Stonehand | Ironforge (Great Forge 50.4, 26.8) — Geofram Bouldertoe",
        Blacksmithing  = "Stormwind (Dwarven District 56.2, 17.0) — Therum Deepforge | Ironforge (Great Forge 52.4, 41.8) — Bengus Deepforge",
        Engineering    = "Stormwind (Dwarven District 55.2, 8.2) — Lilliam Sparkspindle | Ironforge (Tinker Town 67.8, 42.8) — Springspindle Fizzlegear",
        Leatherworking = "Stormwind (Old Town 67.4, 49.4) — Simon Tanner | Ironforge (Great Forge 40.4, 33.4) — Fimble Finespindle",
        Skinning       = "Stormwind (Old Town 67.6, 49.2) — Maris Granger | Ironforge (Great Forge 40.0, 32.6) — Balthus Stoneflayer",
        Tailoring      = "Stormwind (Mage Quarter 43.4, 73.6) — Georgio Bolero | Ironforge (Great Forge 43.8, 29.2) — Jormund Stonebrow",
        Cooking        = "Stormwind (Old Town 77.6, 53.2) — Stephen Ryback | Ironforge (Great Forge 60.0, 36.8) — Daryl Riknussun",
        Fishing        = "Stormwind (Canals 45.8, 58.4) — Arnold Leland | Ironforge (Forlorn Cavern 48.0, 6.4) — Grimnur Stonebrand",
        ["First Aid"]  = "Stormwind (Cathedral Square 43.2, 26.2) — Shaina Fuller | Ironforge (Great Forge 54.8, 58.6) — Nissa Firestone",
    },
}

WT.CHECKLIST = {
    { id = "lv5_profs",      wave = 1, minLevel = 5,  autoType = "profs2",   label = "[Lv 5] Learn 2 Primary Profs + Sub-Profs & Verify Mail Routes" },
    { id = "lv10_class",     wave = 1, minLevel = 10, autoType = "prof50",   label = "[Lv 10] Spend Talents, Class Quest & Raise Profs to 50+" },
    { id = "lv15_novice",    wave = 1, minLevel = 15, autoType = "prof75",   label = "[Lv 15] Capital Flight Paths & Start Novice Spelunker (RFC/WC/DM/SFK/RoL)" },
    { id = "lv20_craft",     wave = 1, minLevel = 20, autoType = "prof125",  label = "[Lv 20] Journeyman Profs (125+) & Bag Upgrade Check (/he bagstatus)" },
    { id = "lv25_legacy",    wave = 1, minLevel = 25, autoType = "legacy25", label = "[Lv 25 WAVE 1 GATE] Class Legacy Pt + Crafting 150 Pt + Finish Novice Spelunker" },
    { id = "lv35_exp",       wave = 2, minLevel = 35, autoType = "prof200",  label = "[Lv 35] Artisan Profs (200+) & Experienced Spelunker Dungeons (Lv26-45)" },
    { id = "lv45_legacy",    wave = 2, minLevel = 45, autoType = "legacy45", label = "[Lv 45 WAVE 2 GATE] Mount + Class Legacy Pt + Crafting 225 Pt + Exp. Spelunker" },
    { id = "lv60_legacy",    wave = 3, minLevel = 60, autoType = "legacy60", label = "[Lv 60 WAVE 3 CAP] Class Legacy Pt + Crafting 300 Pt + Master Spelunker & Raids" },
}

-- Auto-evaluate whether a 5-level milestone is already satisfied on the current character
function WT:IsMilestoneAutoDone(item)
    if not item or not item.autoType then return false end
    local lv = UnitLevel("player") or 1
    local profs = C.GetPlayerProfessions()
    local pCount, maxRank = 0, 0
    for _, r in pairs(profs) do
        pCount = pCount + 1
        local nr = tonumber(r) or 0
        if nr > maxRank then maxRank = nr end
    end
    if item.autoType == "profs2" then return pCount >= 2 end
    if item.autoType == "prof50" then return lv >= 10 and maxRank >= 50 end
    if item.autoType == "prof75" then return lv >= 15 and maxRank >= 75 end
    if item.autoType == "prof125" then return lv >= 20 and maxRank >= 125 end
    if item.autoType == "legacy25" then return lv >= 25 and maxRank >= 150 end
    if item.autoType == "prof200" then return lv >= 35 and maxRank >= 200 end
    if item.autoType == "legacy45" then return lv >= 45 and maxRank >= 225 end
    if item.autoType == "legacy60" then return lv >= 60 and maxRank >= 300 end
    return false
end

function WT:GetCurrentWaveInfo()
    local ws = (NS and type(NS.GetWaveState) == "function") and NS:GetWaveState() or nil
    local waveIdx = (type(ws) == "table" and tonumber(ws.currentWave)) or 1
    local gates = (type(ws) == "table" and type(ws.gates) == "table" and #ws.gates > 0) and ws.gates or { 25, 45, 60 }
    if waveIdx < 1 then waveIdx = 1 end
    if waveIdx > #gates then waveIdx = #gates end
    local targetLevel = tonumber(gates[waveIdx]) or 25
    return waveIdx, targetLevel, gates
end

WT.PHASE_LABELS = {
    [1] = "Starter",
    [2] = "Mid-Tier",
    [3] = "Pre-Raid",
    [4] = "Raid/BIS",
}

local function GetPlayerLevelSafe()
    if type(UnitLevel) == "function" then
        local ok, lv = pcall(UnitLevel, "player")
        if ok and type(lv) == "number" and lv >= 1 then
            return lv
        end
    end
    return 1
end

-- Resolve active Phase (1..4) cleanly with nil/type guards from config, active wave, and character progress
function WT:GetActivePhaseInfo(waveIdxOverride, targetLevelOverride)
    local ws = (NS and type(NS.GetWaveState) == "function") and NS:GetWaveState() or nil
    local waveIdx, targetLevel = waveIdxOverride, targetLevelOverride
    if not waveIdx or not targetLevel then
        local w, tl = WT:GetCurrentWaveInfo()
        waveIdx = waveIdx or w
        targetLevel = targetLevel or tl
    end
    waveIdx = tonumber(waveIdx) or 1
    targetLevel = tonumber(targetLevel) or 25

    local phaseNum = nil
    -- 1. Optional explicit phase override stored in wave state or SavedVariables
    if type(ws) == "table" then
        local rawP = ws.currentPhase or ws.activePhase or ws.phase
        if type(rawP) == "number" then
            phaseNum = math.floor(rawP)
        elseif type(rawP) == "string" then
            local parsed = tonumber(string.match(rawP, "(%d+)"))
            if parsed then phaseNum = parsed end
        end
    end
    if not phaseNum and type(WOWEngineDB) == "table" then
        local rawDbP = WOWEngineDB.currentPhase or WOWEngineDB.activePhase
        if type(rawDbP) == "number" then
            phaseNum = math.floor(rawDbP)
        elseif type(rawDbP) == "string" then
            local parsed = tonumber(string.match(rawDbP, "(%d+)"))
            if parsed then phaseNum = parsed end
        end
    end

    -- 2. Derive cleanly from active Wave & Gate level (with Phase 4 promotion at Lv60 + 2x 300 profs)
    if not phaseNum then
        if waveIdx >= 4 then
            phaseNum = 4
        elseif waveIdx == 3 or targetLevel >= 50 then
            phaseNum = 3
            local pLv = GetPlayerLevelSafe()
            if pLv >= 60 and C and type(C.GetPlayerProfessions) == "function" then
                local okP, profs = pcall(C.GetPlayerProfessions)
                if okP and type(profs) == "table" then
                    local maxed = 0
                    for _, rank in pairs(profs) do
                        if (tonumber(rank) or 0) >= 300 then maxed = maxed + 1 end
                    end
                    if maxed >= 2 then phaseNum = 4 end
                end
            end
        elseif waveIdx == 2 or targetLevel >= 35 then
            phaseNum = 2
        else
            phaseNum = 1
        end
    end

    if phaseNum < 1 then phaseNum = 1 end
    if phaseNum > 4 then phaseNum = 4 end

    local shortTag = "P" .. tostring(phaseNum)
    local phaseName = WT.PHASE_LABELS[phaseNum] or ("Phase " .. tostring(phaseNum))
    return phaseNum, shortTag, phaseName
end

-- Remove redundant leading "[Lv X]" / "[Lv X ...]" prefix from checklist labels when prepending "[LvX]"
local function FormatCompactMilestoneText(item)
    if type(item) ~= "table" then return "" end
    local minLv = tonumber(item.minLevel) or 1
    local raw = tostring(item.label or "")
    local rest = string.match(raw, "^%s*%[[Ll][Vv]%s*%d+%s*%]%s*(.*)$")
    if rest and rest ~= "" then
        return string.format("|cffffd100[Lv%d]|r %s", minLv, rest)
    end
    local tagSuffix, tail = string.match(raw, "^%s*%[[Ll][Vv]%s*%d+%s+([^%]]+)%]%s*(.*)$")
    if tagSuffix and tail and tail ~= "" then
        return string.format("|cffffd100[Lv%d]|r |cff00ff00%s:|r %s", minLv, tagSuffix, tail)
    end
    return string.format("|cffffd100[Lv%d]|r %s", minLv, raw)
end

function WT:GetCharKey()
    local name = C.GetPlayerName() or "Player"
    return C.CanonicalCharKey(name) or string.lower(name)
end

function WT:IsSnoozed()
    local ws = NS:GetWaveState()
    local key = WT:GetCharKey()
    local untilTs = ws.snoozedUntilByChar and tonumber(ws.snoozedUntilByChar[key]) or 0
    if untilTs > time() then
        return true, math.ceil((untilTs - time()) / 60)
    end
    return false, 0
end

function WT:Snooze(minutes)
    local mins = tonumber(minutes) or 30
    local ws = NS:GetWaveState()
    ws.snoozedUntilByChar = ws.snoozedUntilByChar or {}
    local key = WT:GetCharKey()
    ws.snoozedUntilByChar[key] = time() + (mins * 60)
    if WT.gatePrompt and WT.gatePrompt:IsShown() then
        WT.gatePrompt:Hide()
    end
    NS:Print(string.format("Wave Gate prompt snoozed for |cffffd100%d minutes|r on %s.", mins, C.GetPlayerName() or "Player"))
end

function WT:ClearSnooze()
    local ws = NS:GetWaveState()
    if ws.snoozedUntilByChar then
        ws.snoozedUntilByChar[WT:GetCharKey()] = nil
    end
end

-- Uses ONLY your own leveling characters (excludes non-yours Altoholic/Guild/Friends characters!)
function WT:GetWaveRosterStatus()
    local waveIdx, targetLevel = WT:GetCurrentWaveInfo()
    local list = {}
    if NS and type(NS.Roster) == "table" and type(NS.Roster.GetOwnLevelingRoster) == "function" then
        local ok, res = pcall(NS.Roster.GetOwnLevelingRoster, NS.Roster)
        if ok and type(res) == "table" then list = res end
    end
    local ready = {}
    local behind = {}

    for _, info in ipairs(list) do
        if type(info) == "table" then
            local lv = tonumber(info.level) or 0
            if lv >= targetLevel then
                table.insert(ready, info)
            else
                table.insert(behind, info)
            end
        end
    end

    return waveIdx, targetLevel, ready, behind
end

function WT:CycleWave(delta)
    local ws = NS:GetWaveState()
    local gates = ws.gates or { 20, 40, 50, 60 }
    local count = #gates
    if count < 1 then return end
    local cur = tonumber(ws.currentWave) or 1
    local step = delta or 1
    local nextWave = ((cur - 1 + step) % count) + 1
    ws.currentWave = nextWave
    ws.snoozedUntilByChar = {}
    NS:Print(string.format("Active leveling wave set to |cff00ff00Wave %d|r (Target Level: |cffffd100%d|r).", nextWave, gates[nextWave]))
    WT:RefreshUI()
    WT:RefreshQuestieDock()
end

function WT:AdvanceWave()
    WT:CycleWave(1)
end

-- Structured trainer/vendor zone mapIDs for WoW: Forever (1.60.1 / Interface 16001)
local ZONE_MAP_IDS = {
    ["Orgrimmar"]            = { classic = 1454, retail = 85 },
    ["Thunder Bluff"]        = { classic = 1456, retail = 88 },
    ["Undercity"]            = { classic = 1458, retail = 90 },
    ["Stormwind"]            = { classic = 1453, retail = 84 },
    ["Stormwind City"]       = { classic = 1453, retail = 84 },
    ["Ironforge"]            = { classic = 1455, retail = 87 },
    ["Darnassus"]            = { classic = 1457, retail = 89 },
    ["Swamp of Sorrows"]     = { classic = 1435, retail = 51 },
    ["Arathi Highlands"]     = { classic = 1417, retail = 14 },
    ["Dustwallow Marsh"]     = { classic = 1445, retail = 70 },
    ["Stranglethorn"]        = { classic = 1434, retail = 210 },
    ["Stranglethorn Vale"]   = { classic = 1434, retail = 210 },
    ["Feralas"]              = { classic = 1444, retail = 69 },
    ["Tanaris"]              = { classic = 1446, retail = 71 },
    ["Hinterlands"]          = { classic = 1425, retail = 26 },
    ["The Hinterlands"]      = { classic = 1425, retail = 26 },
    ["Stonetalon"]           = { classic = 1442, retail = 65 },
    ["Stonetalon Mountains"] = { classic = 1442, retail = 65 },
    ["The Barrens"]          = { classic = 1413, retail = 10 },
    ["Thousand Needles"]     = { classic = 1441, retail = 64 },
    ["Ashenvale"]            = { classic = 1440, retail = 63 },
    ["Hillsbrad Foothills"]  = { classic = 1424, retail = 25 },
    ["Loch Modan"]           = { classic = 1432, retail = 48 },
    ["Desolace"]             = { classic = 1443, retail = 66 },
    ["Moonglade"]            = { classic = 1450, retail = 80 },
    ["Silithus"]             = { classic = 1451, retail = 81 },
    ["Winterspring"]         = { classic = 1452, retail = 83 },
    ["Un'Goro Crater"]       = { classic = 1449, retail = 78 },
    ["Eastern Plaguelands"]  = { classic = 1423, retail = 23 },
    ["Felwood"]              = { classic = 1448, retail = 77 },
    ["Blackrock Depths"]     = { classic = 1428, retail = 242 },
    ["Burning Steppes"]      = { classic = 1428, retail = 36 },
    ["Redridge Mountains"]   = { classic = 1433, retail = 49 },
    ["Tirisfal Glades"]      = { classic = 1420, retail = 18 },
    ["Durotar"]              = { classic = 1411, retail = 1 },
    ["Mulgore"]              = { classic = 1412, retail = 7 },
    ["Elwynn Forest"]        = { classic = 1429, retail = 37 },
    ["Dun Morogh"]           = { classic = 1426, retail = 27 },
    ["Teldrassil"]           = { classic = 1438, retail = 57 },
    ["Silverpine Forest"]    = { classic = 1421, retail = 21 },
    ["Westfall"]             = { classic = 1436, retail = 52 },
    ["Duskwood"]             = { classic = 1431, retail = 47 },
    ["Wetlands"]             = { classic = 1437, retail = 56 },
    ["Searing Gorge"]        = { classic = 1427, retail = 32 },
    ["Badlands"]             = { classic = 1418, retail = 15 },
    ["Azshara"]              = { classic = 1447, retail = 76 },
    ["Darkshore"]            = { classic = 1439, retail = 62 },
    ["Western Plaguelands"]  = { classic = 1422, retail = 22 },
    ["Blasted Lands"]        = { classic = 1419, retail = 17 },
    ["Mount Hyjal"]          = { classic = 198,  retail = 198 },
    ["Zephras Isle"]         = { classic = 2521, retail = 2521 },
    ["Riverglades"]          = { classic = 2548, retail = 2548 },
    ["Shen'dar Village"]     = { classic = 2521, retail = 2521 },
}

local TIER_ORDER = { Apprentice = 1, Journeyman = 2, Expert = 3, Artisan = 4, ["Forever Hub"] = 5 }
local TIER_COLOR = {
    Apprentice      = "|cff00ff00",
    Journeyman      = "|cff00aeff",
    Expert          = "|cffffd100",
    Artisan         = "|cffff8000",
    ["Forever Hub"] = "|cfff5a623",
}
local PROF_TIER_GROUP = {
    Herbalism = "gathering",
    Mining    = "gathering",
    Skinning  = "gathering",
    Fishing   = "fishing",
    Cooking   = "secondary",
    ["First Aid"] = "secondary",
}

local TIER_META_BY_GROUP = {
    crafting = {
        Apprentice = { minSkill = 1,   maxSkill = 75,  reqLevel = 5,  rangeText = "Skill 1-75 | Req Lv 5" },
        Journeyman = { minSkill = 50,  maxSkill = 150, reqLevel = 10, rangeText = "Skill 50-150 | Req Lv 10" },
        Expert     = { minSkill = 125, maxSkill = 225, reqLevel = 20, rangeText = "Skill 125-225 | Req Lv 20" },
        Artisan    = { minSkill = 200, maxSkill = 300, reqLevel = 35, rangeText = "Skill 200-300 | Req Lv 35" },
    },
    gathering = {
        Apprentice = { minSkill = 1,   maxSkill = 75,  reqLevel = 1,  rangeText = "Skill 1-75 | Req Lv 1" },
        Journeyman = { minSkill = 50,  maxSkill = 150, reqLevel = 1,  rangeText = "Skill 50-150 | Req Lv 1" },
        Expert     = { minSkill = 125, maxSkill = 225, reqLevel = 10, rangeText = "Skill 125-225 | Req Lv 10" },
        Artisan    = { minSkill = 200, maxSkill = 300, reqLevel = 25, rangeText = "Skill 200-300 | Req Lv 25" },
    },
    fishing = {
        Apprentice = { minSkill = 1,   maxSkill = 75,  reqLevel = 5,  rangeText = "Skill 1-75 | Req Lv 5" },
        Journeyman = { minSkill = 50,  maxSkill = 150, reqLevel = 10, rangeText = "Skill 50-150 | Req Lv 10" },
        Expert     = { minSkill = 125, maxSkill = 225, reqLevel = 20, rangeText = "Skill 125-225 | Book / Req Lv 20" },
        Artisan    = { minSkill = 225, maxSkill = 300, reqLevel = 35, rangeText = "Skill 225-300 | Quest / Req Lv 35" },
    },
    secondary = {
        Apprentice = { minSkill = 1,   maxSkill = 75,  reqLevel = 1,  rangeText = "Skill 1-75 | Req Lv 1" },
        Journeyman = { minSkill = 50,  maxSkill = 150, reqLevel = 1,  rangeText = "Skill 50-150 | Req Lv 1" },
        Expert     = { minSkill = 125, maxSkill = 225, reqLevel = 1,  rangeText = "Skill 125-225 | Book / Req Lv 1" },
        Artisan    = { minSkill = 225, maxSkill = 300, reqLevel = 35, rangeText = "Skill 225-300 | Quest / Req Lv 35" },
    },
}

local function GetTierMetaForProf(profName, tierName)
    local grp = (profName and PROF_TIER_GROUP[profName]) or "crafting"
    local tbl = TIER_META_BY_GROUP[grp] or TIER_META_BY_GROUP.crafting
    return tbl[tierName]
end

local function FormatTierWithRange(tierName, profName)
    local meta = GetTierMetaForProf(profName, tierName)
    if meta then
        return string.format("%s (%s)", tostring(tierName), meta.rangeText)
    end
    return tostring(tierName or "Trainer")
end

WT.TRAINER_PINS = {
    Horde = {
        Herbalism = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Jandi",             zone = "Orgrimmar",        subzone = "The Drag",           x = 55.6, y = 39.6 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Komin Winterhoof",  zone = "Thunder Bluff",    subzone = "High Rise",          x = 49.8, y = 39.8 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Martha Alliestar",  zone = "Undercity",        subzone = "Apothecarium",       x = 54.4, y = 49.8 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Ruak Stronghorn",   zone = "Swamp of Sorrows", subzone = "Stonard",            x = 48.4, y = 55.8 },
        },
        Alchemy = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Yelmak",                zone = "Orgrimmar",        subzone = "The Drag",      x = 56.6, y = 33.4 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Bena Winterhoof",       zone = "Thunder Bluff",    subzone = "Middle Rise",   x = 46.8, y = 33.6 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Doctor Herbert Halsey", zone = "Undercity",        subzone = "Apothecarium",  x = 47.6, y = 73.2 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Rogvar",                zone = "Swamp of Sorrows", subzone = "Stonard",       x = 48.4, y = 55.8 },
        },
        Enchanting = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Godan",          zone = "Orgrimmar",     subzone = "The Drag",       x = 53.8, y = 38.2 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Lavinia Crowe",  zone = "Undercity",     subzone = "Magic Quarter",  x = 61.8, y = 61.2 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Hgarth",         zone = "Stonetalon",    subzone = "Sun Rock",       x = 49.2, y = 57.2 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Godan",          zone = "Orgrimmar",     subzone = "The Drag",       x = 53.8, y = 38.2 },
        },
        Mining = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Makaru",         zone = "Orgrimmar",     subzone = "Valley of Honor", x = 73.0, y = 26.8 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Brek Stonehoof", zone = "Thunder Bluff", subzone = "Lower Rise",      x = 34.6, y = 57.6 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Brom Killian",   zone = "Undercity",     subzone = "War Quarter",     x = 56.0, y = 37.0 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Pikkle",         zone = "Tanaris",       subzone = "Gadgetzan",       x = 51.0, y = 28.0 },
        },
        Blacksmithing = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Saru Steelfury", zone = "Orgrimmar",     subzone = "Valley of Honor", x = 81.2, y = 22.8 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Karn Stonehoof", zone = "Thunder Bluff", subzone = "Lower Rise",      x = 39.4, y = 55.6 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Saru Steelfury", zone = "Orgrimmar",     subzone = "Valley of Honor", x = 81.2, y = 22.8 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Brikk Keencraft",zone = "Stranglethorn", subzone = "Booty Bay",       x = 29.0, y = 75.4 },
        },
        Engineering = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Roxxik",           zone = "Orgrimmar",     subzone = "Valley of Honor",  x = 75.8, y = 25.0 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Graham Van Talen", zone = "Undercity",     subzone = "Rogues' Quarter",  x = 76.0, y = 73.8 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Roxxik",           zone = "Orgrimmar",     subzone = "Valley of Honor",  x = 75.8, y = 25.0 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Buzzek Bracketswing", zone = "Tanaris",    subzone = "Gadgetzan",        x = 52.2, y = 27.6 },
        },
        Leatherworking = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Karolek",         zone = "Orgrimmar",     subzone = "The Drag",      x = 63.2, y = 44.6 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Una",             zone = "Thunder Bluff", subzone = "Middle Rise",   x = 41.8, y = 42.6 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Una",             zone = "Thunder Bluff", subzone = "Middle Rise",   x = 41.8, y = 42.6 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Hahrana Ironhide",zone = "Feralas",       subzone = "Camp Mojache",  x = 74.4, y = 43.0 },
        },
        Skinning = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Thuwd",          zone = "Orgrimmar",     subzone = "The Drag",      x = 63.2, y = 45.2 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Mooranta",       zone = "Thunder Bluff", subzone = "Middle Rise",   x = 44.4, y = 43.2 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Killian Hagey",  zone = "Undercity",     subzone = "Trade Quarter", x = 70.8, y = 58.6 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Thuwd",          zone = "Orgrimmar",     subzone = "The Drag",      x = 63.2, y = 45.2 },
        },
        Tailoring = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Magar",           zone = "Orgrimmar",     subzone = "The Drag",      x = 63.4, y = 50.0 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Josef Gregorian", zone = "Undercity",     subzone = "Magic Quarter", x = 70.6, y = 30.2 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Josef Gregorian", zone = "Undercity",     subzone = "Magic Quarter", x = 70.6, y = 30.2 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Daryl Stack",     zone = "Undercity",     subzone = "Magic Quarter", x = 70.4, y = 29.8 },
        },
        Cooking = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Zamja",          zone = "Orgrimmar",     subzone = "The Drag",      x = 57.4, y = 53.6, method = "Trainer" },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Aska Mistrunner",zone = "Thunder Bluff", subzone = "Middle Rise",   x = 51.0, y = 52.8, method = "Trainer" },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Wulan",          zone = "Desolace",      subzone = "Shadowprey Village", x = 26.2, y = 69.7, method = "Book Vendor", bookName = "Expert Cookbook" },
            { tier = "Artisan",    minSkill = 225, maxSkill = 300, npc = "Dirge Quikcleave",zone = "Tanaris",      subzone = "Gadgetzan",     x = 52.6, y = 28.1, method = "Quest NPC", questName = "Clamlette Surprise" },
        },
        Fishing = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Lumak",          zone = "Orgrimmar",     subzone = "Valley of Honor", x = 69.8, y = 29.6, method = "Trainer" },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Kah Mistrunner", zone = "Thunder Bluff", subzone = "Lower Rise",      x = 55.8, y = 46.8, method = "Trainer" },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Old Man Heming", zone = "Stranglethorn Vale", subzone = "Booty Bay",  x = 27.4, y = 77.0, method = "Book Vendor", bookName = "Expert Fishing - The Bass and You" },
            { tier = "Artisan",    minSkill = 225, maxSkill = 300, npc = "Nat Pagle",      zone = "Dustwallow Marsh", subzone = "Tidefury Cove", x = 58.6, y = 60.1, method = "Quest NPC", questName = "Nat Pagle, Angler Extreme" },
        },
        ["First Aid"] = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Arnok",                 zone = "Orgrimmar",        subzone = "Valley of Spirits", x = 34.2, y = 84.4, method = "Trainer" },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Mary Edras",            zone = "Undercity",        subzone = "Rogues' Quarter",   x = 73.4, y = 55.6, method = "Trainer" },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Balai Lok'Wein",        zone = "Dustwallow Marsh", subzone = "Brackenwall Village", x = 36.4, y = 30.4, method = "Book Vendor", bookName = "Expert First Aid - Under Wraps" },
            { tier = "Artisan",    minSkill = 225, maxSkill = 300, npc = "Doctor Gregory Victor", zone = "Arathi Highlands", subzone = "Hammerfall",        x = 73.4, y = 36.8, method = "Quest NPC", questName = "Triage" },
        },
    },
    Alliance = {
        Herbalism = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Tannysa",          zone = "Stormwind",  subzone = "Mage Quarter",    x = 44.6, y = 77.6 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Reyna Stonebranch",zone = "Ironforge",  subzone = "Mystic Ward",     x = 55.6, y = 58.6 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Firodren Mooncaller", zone = "Darnassus", subzone = "Craftsmen's Terrace", x = 48.0, y = 68.8 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Tannysa",          zone = "Stormwind",  subzone = "Mage Quarter",    x = 44.6, y = 77.6 },
        },
        Alchemy = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Lilyssia Nightbreeze", zone = "Stormwind",  subzone = "Mage Quarter",         x = 46.6, y = 79.4 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Tally Berryfizz",      zone = "Ironforge",  subzone = "Tinker Town",          x = 66.6, y = 55.2 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Ainethil",             zone = "Darnassus",  subzone = "Craftsmen's Terrace",  x = 55.0, y = 24.0 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Kylanna Windwhisper",  zone = "Feralas",    subzone = "Feathermoon Stronghold", x = 32.6, y = 43.8 },
        },
        Enchanting = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Lucan Cordell",      zone = "Stormwind", subzone = "Mage Quarter",      x = 43.2, y = 64.2 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Gimble Thistlefuzz", zone = "Ironforge", subzone = "Hall of Explorers", x = 60.0, y = 45.4 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Taladan",            zone = "Darnassus", subzone = "Craftsmen's Terrace", x = 59.0, y = 13.8 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Lucan Cordell",      zone = "Stormwind", subzone = "Mage Quarter",      x = 43.2, y = 64.2 },
        },
        Mining = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Gelman Stonehand",   zone = "Stormwind", subzone = "Dwarven District", x = 51.2, y = 17.2 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Geofram Bouldertoe", zone = "Ironforge", subzone = "Great Forge",      x = 50.4, y = 26.8 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Geofram Bouldertoe", zone = "Ironforge", subzone = "Great Forge",      x = 50.4, y = 26.8 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Pikkle",             zone = "Tanaris",   subzone = "Gadgetzan",        x = 51.0, y = 28.0 },
        },
        Blacksmithing = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Therum Deepforge", zone = "Stormwind",     subzone = "Dwarven District", x = 56.2, y = 17.0 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Bengus Deepforge", zone = "Ironforge",     subzone = "Great Forge",      x = 52.4, y = 41.8 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Bengus Deepforge", zone = "Ironforge",     subzone = "Great Forge",      x = 52.4, y = 41.8 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Brikk Keencraft",  zone = "Stranglethorn", subzone = "Booty Bay",        x = 29.0, y = 75.4 },
        },
        Engineering = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Lilliam Sparkspindle",   zone = "Stormwind", subzone = "Dwarven District", x = 55.2, y = 8.2 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Springspindle Fizzlegear",zone = "Ironforge", subzone = "Tinker Town",     x = 67.8, y = 42.8 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Springspindle Fizzlegear",zone = "Ironforge", subzone = "Tinker Town",     x = 67.8, y = 42.8 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Buzzek Bracketswing",    zone = "Tanaris",   subzone = "Gadgetzan",        x = 52.2, y = 27.6 },
        },
        Leatherworking = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Simon Tanner",      zone = "Stormwind", subzone = "Old Town",         x = 67.4, y = 49.4 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Fimble Finespindle",zone = "Ironforge", subzone = "Great Forge",      x = 40.4, y = 33.4 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Telonis",           zone = "Darnassus", subzone = "Craftsmen's Terrace", x = 64.4, y = 21.6 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Drakk Stonehand",   zone = "Hinterlands", subzone = "Aerie Peak",     x = 13.4, y = 43.4 },
        },
        Skinning = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Maris Granger",      zone = "Stormwind", subzone = "Old Town",        x = 67.6, y = 49.2 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Balthus Stoneflayer",zone = "Ironforge", subzone = "Great Forge",     x = 40.0, y = 32.6 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Eladriel",           zone = "Darnassus", subzone = "Craftsmen's Terrace", x = 64.4, y = 23.0 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Maris Granger",      zone = "Stormwind", subzone = "Old Town",        x = 67.6, y = 49.2 },
        },
        Tailoring = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Georgio Bolero",    zone = "Stormwind",        subzone = "Mage Quarter", x = 43.4, y = 73.6 },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Jormund Stonebrow", zone = "Ironforge",        subzone = "Great Forge",  x = 43.8, y = 29.2 },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Georgio Bolero",    zone = "Stormwind",        subzone = "Mage Quarter", x = 43.4, y = 73.6 },
            { tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Timothy Worthington", zone = "Dustwallow Marsh", subzone = "Theramore",  x = 66.2, y = 51.6 },
        },
        Cooking = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Stephen Ryback",  zone = "Stormwind", subzone = "Old Town",       x = 77.6, y = 53.2, method = "Trainer" },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Daryl Riknussun", zone = "Ironforge", subzone = "Great Forge",    x = 60.0, y = 36.8, method = "Trainer" },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Shandrina",       zone = "Ashenvale", subzone = "Silverwind Refuge", x = 49.5, y = 67.1, method = "Book Vendor", bookName = "Expert Cookbook" },
            { tier = "Artisan",    minSkill = 225, maxSkill = 300, npc = "Dirge Quikcleave",zone = "Tanaris",   subzone = "Gadgetzan",      x = 52.6, y = 28.1, method = "Quest NPC", questName = "Clamlette Surprise" },
        },
        Fishing = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Arnold Leland",      zone = "Stormwind",        subzone = "Canals",         x = 45.8, y = 58.4, method = "Trainer" },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Grimnur Stonebrand", zone = "Ironforge",        subzone = "Forlorn Cavern", x = 48.0, y = 6.4, method = "Trainer" },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Old Man Heming",     zone = "Stranglethorn Vale", subzone = "Booty Bay",    x = 27.4, y = 77.0, method = "Book Vendor", bookName = "Expert Fishing - The Bass and You" },
            { tier = "Artisan",    minSkill = 225, maxSkill = 300, npc = "Nat Pagle",          zone = "Dustwallow Marsh", subzone = "Tidefury Cove",  x = 58.6, y = 60.1, method = "Quest NPC", questName = "Nat Pagle, Angler Extreme" },
        },
        ["First Aid"] = {
            { tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Shaina Fuller",          zone = "Stormwind",        subzone = "Cathedral Square", x = 43.2, y = 26.2, method = "Trainer" },
            { tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Nissa Firestone",        zone = "Ironforge",        subzone = "Great Forge",      x = 54.8, y = 58.6, method = "Trainer" },
            { tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Deneb Walker",           zone = "Arathi Highlands", subzone = "Stromgarde Keep",  x = 27.0, y = 58.8, method = "Book Vendor", bookName = "Expert First Aid - Under Wraps" },
            { tier = "Artisan",    minSkill = 225, maxSkill = 300, npc = "Doctor Gustaf VanHowzen",zone = "Dustwallow Marsh", subzone = "Theramore Isle",   x = 67.8, y = 49.0, method = "Quest NPC", questName = "Triage" },
        },
    },
}

-- WoW: Forever (1.60.1 / Interface 16001) Zone Crafting & Reputation Hub Pins
-- Kept separate from progression tiers so post-training tier chat spam stays 0.
WT.FOREVER_HUB_PINS = {
    { faction = "Neutral",  profession = "Reputation",       tier = "Forever Hub", npc = "Vayn Moongaze",         zone = "Zephras Isle",       subzone = "Nightclaw Cavern (Nightclaw Druids)",    x = 63.8, y = 36.0 },
    { faction = "Neutral",  profession = "Reputation",       tier = "Forever Hub", npc = "Pix Xizzix",            zone = "Stranglethorn Vale", subzone = "Booty Bay (Tarnished Undermine Reals)",  x = 28.4, y = 75.8 },
    { faction = "Neutral",  profession = "Reputation",       tier = "Forever Hub", npc = "Lokhtos Darkbargainer", zone = "Blackrock Depths",   subzone = "The Grim Guzzler (Thorium Brotherhood)", x = 35.0, y = 84.0 },
    { faction = "Horde",    profession = "Merchant's Favor", tier = "Forever Hub", npc = "Apothecary Durelle",    zone = "The Barrens",        subzone = "Durotar Supply and Logistics",           x = 49.8, y = 29.5 },
    { faction = "Alliance", profession = "Merchant's Favor", tier = "Forever Hub", npc = "Nina Surefire",         zone = "Redridge Mountains", subzone = "Azeroth Commerce Authority",             x = 10.8, y = 72.5 },
}

-- WoW: Forever (1.60.1 / Interface 16001) Custom-Zone Neutral & Zone-Specific Profession Trainers (ERR-063 / ERR-082)
-- All npcIDs, coordinates, and tiers verified from live WoW: Forever 1.60.1.71139 client captures.
WT.FOREVER_ZONE_TRAINERS = {
    -- Zephras Isle — Shen'dar Village (uiMapID 2521, Neutral / Both Factions)
    { faction = "Neutral", profession = "Alchemy",        tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Nyassa Swiftdraught",  npcID = 257019, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.7, y = 43.5 },
    { faction = "Neutral", profession = "Blacksmithing",  tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Aedi Thriceforged",    npcID = 251913, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 44.9, y = 44.3 },
    { faction = "Neutral", profession = "Enchanting",     tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Nasalanna Windsinger", npcID = 257020, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.2, y = 43.3 },
    { faction = "Neutral", profession = "Engineering",    tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Strange Hermit",       npcID = 251684, zone = "Zephras Isle", subzone = "Zephras Isle",     mapID = 2521, x = 54.0, y = 39.0 },
    { faction = "Neutral", profession = "Herbalism",      tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Halassa Fernbreeze",   npcID = 257021, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.0, y = 43.5 },
    { faction = "Neutral", profession = "Herbalism",      tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Halassa Fernbreeze",   npcID = 257021, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.0, y = 43.5 },
    { faction = "Neutral", profession = "Herbalism",      tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Halassa Fernbreeze",   npcID = 257021, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.0, y = 43.5 },
    { faction = "Neutral", profession = "Herbalism",      tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Halassa Fernbreeze",   npcID = 257021, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.0, y = 43.5 },
    { faction = "Neutral", profession = "Leatherworking", tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Indari Sunseam",       npcID = 251993, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 44.7, y = 44.5 },
    { faction = "Neutral", profession = "Tailoring",      tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Taleen Shimmerthread", npcID = 251991, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 44.8, y = 44.3 },
    { faction = "Neutral", profession = "Tailoring",      tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Taleen Shimmerthread", npcID = 251991, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 44.8, y = 44.3 },
    { faction = "Neutral", profession = "Cooking",        tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Zerril Softbreeze",    npcID = 251905, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.9, y = 43.9 },
    { faction = "Neutral", profession = "Cooking",        tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Zerril Softbreeze",    npcID = 251905, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.9, y = 43.9 },
    { faction = "Neutral", profession = "First Aid",      tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Naleeia Tattermend",   npcID = 257018, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.1, y = 46.3 },
    { faction = "Neutral", profession = "First Aid",      tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Naleeia Tattermend",   npcID = 257018, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.1, y = 46.3 },
    { faction = "Neutral", profession = "Fishing",        tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Fenn Fairweather",     npcID = 251992, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 45.0, y = 48.4 },
    { faction = "Neutral", profession = "Fishing",        tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Fenn Fairweather",     npcID = 251992, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 45.0, y = 48.4 },
    { faction = "Neutral", profession = "Mining",         tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Messana Crestwind",    npcID = 257022, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 44.8, y = 44.5 },
    { faction = "Neutral", profession = "Mining",         tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Messana Crestwind",    npcID = 257022, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 44.8, y = 44.5 },
    { faction = "Neutral", profession = "Mining",         tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Messana Crestwind",    npcID = 257022, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 44.8, y = 44.5 },
    { faction = "Neutral", profession = "Mining",         tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Messana Crestwind",    npcID = 257022, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 44.8, y = 44.5 },
    { faction = "Neutral", profession = "Skinning",       tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Mendalass Tattermend", npcID = 257024, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.3, y = 43.4 },
    { faction = "Neutral", profession = "Skinning",       tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Mendalass Tattermend", npcID = 257024, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.3, y = 43.4 },
    { faction = "Neutral", profession = "Skinning",       tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Mendalass Tattermend", npcID = 257024, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.3, y = 43.4 },
    { faction = "Neutral", profession = "Skinning",       tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Mendalass Tattermend", npcID = 257024, zone = "Zephras Isle", subzone = "Shen'dar Village", mapID = 2521, x = 43.3, y = 43.4 },
    -- Riverglades (uiMapID 2548; npcIDs, factions & coords verified from live Forever 1.60.1.71139 client captures)
    { faction = "Neutral", profession = "Mining",         tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Grungle",              npcID = 255891, zone = "Riverglades",  subzone = "Riverglades",      mapID = 2548, x = 77.8, y = 52.0 },
    { faction = "Neutral", profession = "Mining",         tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Grungle",              npcID = 255891, zone = "Riverglades",  subzone = "Riverglades",      mapID = 2548, x = 77.8, y = 52.0 },
    { faction = "Neutral", profession = "Mining",         tier = "Expert",     minSkill = 125, maxSkill = 225, npc = "Grungle",              npcID = 255891, zone = "Riverglades",  subzone = "Riverglades",      mapID = 2548, x = 77.8, y = 52.0 },
    { faction = "Neutral", profession = "Mining",         tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Grungle",              npcID = 255891, zone = "Riverglades",  subzone = "Riverglades",      mapID = 2548, x = 77.8, y = 52.0 },
    { faction = "Neutral", profession = "Fishing",        tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Krix",                 npcID = 260558, zone = "Riverglades",  subzone = "Riverglades",      mapID = 2548, x = 79.3, y = 54.7 },
    { faction = "Neutral", profession = "Fishing",        tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Krix",                 npcID = 260558, zone = "Riverglades",  subzone = "Riverglades",      mapID = 2548, x = 79.3, y = 54.7 },
    { faction = "Horde",   profession = "Cooking",        tier = "Apprentice", minSkill = 0,   maxSkill = 75,  npc = "Gorg",                 npcID = 256655, zone = "Riverglades",  subzone = "Rog'mar",          mapID = 2548, x = 58.7, y = 44.7 },
    { faction = "Horde",   profession = "Cooking",        tier = "Journeyman", minSkill = 50,  maxSkill = 150, npc = "Gorg",                 npcID = 256655, zone = "Riverglades",  subzone = "Rog'mar",          mapID = 2548, x = 58.7, y = 44.7 },
    { faction = "Neutral", profession = "Engineering",    tier = "Artisan",    minSkill = 200, maxSkill = 300, npc = "Melbin Powderfuse",    npcID = 260562, zone = "Riverglades",  subzone = "Riverglades",      mapID = 2548, x = 77.8, y = 50.9 },
    -- Arathi Highlands — Hammerfall (ERR-076: Slagg is a Horde trainer-specific Cooking recipe NPC teaching Barbecued Buzzard Wing 4094 only)
    { faction = "Horde",   profession = "Cooking",        tier = "Expert",     minSkill = 175, maxSkill = 225, npc = "Slagg",                npcID = 2818,   zone = "Arathi Highlands", subzone = "Hammerfall", mapID = 1417, x = 74.0, y = 33.8, trainerExclusiveOnly = true },
}

local function ResolveTrainerMapID(zoneName)
    local cleanZone = tostring(zoneName or "")
    local stripped = string.match(cleanZone, "^(.-)%s+—")
    if stripped and stripped ~= "" then
        cleanZone = stripped
    end
    local wantLow = string.lower(C and C.Trim and C.Trim(cleanZone) or cleanZone)

    -- 1. If the player is currently in this exact zone, always use the live client uiMapID (zero offset on WoW: Forever 1.60.1)
    if wantLow ~= "" and C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo then
        local okLive, liveID = pcall(C_Map.GetBestMapForUnit, "player")
        if okLive and type(liveID) == "number" and liveID > 0 then
            local okInfo, info = pcall(C_Map.GetMapInfo, liveID)
            if okInfo and type(info) == "table" and type(info.name) == "string" then
                local liveLow = string.lower(info.name)
                if liveLow == wantLow or string.find(liveLow, wantLow, 1, true) or string.find(wantLow, liveLow, 1, true) then
                    return liveID
                end
            end
        end
    end

    -- 2. Delegate to MapPins zone resolver (prefers WoW: Forever 1.60.1 mapIDs like Orgrimmar 1454)
    if NS and NS.MapPins and type(NS.MapPins.ResolveZoneMapIDs) == "function" then
        local okMP, prefID, _, _, verified = pcall(NS.MapPins.ResolveZoneMapIDs, NS.MapPins, cleanZone, nil)
        if okMP and type(prefID) == "number" and prefID > 0 and verified then
            return prefID
        end
    end

    -- 3. Local table lookup (WoW: Forever 1.60.1 mapID first)
    local zIds = ZONE_MAP_IDS[cleanZone]
    if not zIds and wantLow ~= "" then
        for k, v in pairs(ZONE_MAP_IDS) do
            if string.lower(k) == wantLow then
                zIds = v
                break
            end
        end
    end
    if C_Map and C_Map.GetMapInfo and zIds then
        for _, candidateID in ipairs({ zIds.classic, zIds.retail }) do
            if candidateID then
                local ok, info = pcall(C_Map.GetMapInfo, candidateID)
                if ok and type(info) == "table" and info.name then
                    if string.find(string.lower(info.name), wantLow, 1, true) or string.find(wantLow, string.lower(info.name), 1, true) then
                        return candidateID
                    end
                end
            end
        end
        return zIds.classic or zIds.retail
    end
    return zIds and (zIds.classic or zIds.retail) or nil
end

local function GetPlayerMapPositionSafe()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil, nil, nil end
    local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not okM or not mapID then return nil, nil, nil end
    local px, py = nil, nil
    if C_Map.GetPlayerMapPosition then
        local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
        if okP and pos and pos.GetXY then
            local x, y = pos:GetXY()
            if x and y then px, py = x * 100, y * 100 end
        end
    end
    return mapID, px, py
end

-- Reusable 100% nil-safe map waypoint helper (shared by Trainer Pin Selector & Vendor Recipe Alert)
-- ERR-082: Always draws a dedicated WOWEngine WorldMap + Minimap active waypoint pin even on custom Forever zones (2521/2548)
-- or when WorldMap/Minimap pin toggles are OFF, verifies C_Map.HasUserWaypoint, and flags cross-zone pins cleanly!
-- FU-113: Stores WT.activePlacedPin context so completing all recipes at a pinned vendor/trainer cleanly auto-clears the pin.
function WT:PlaceMapPin(mapID, x, y, zoneName, label, chatPrefix, pinContext)
    if not mapID and zoneName then
        mapID = ResolveTrainerMapID(zoneName)
    end
    local coordX = tonumber(x) or 50
    local coordY = tonumber(y) or 50
    local pinTitle = label or zoneName or "WOWEngine Pin"
    local pinnedNative = false
    local pinnedTomTom = false
    local pinnedOverlay = false

    -- 1. Native Blizzard Map Waypoint (C_Map.SetUserWaypoint + C_SuperTrack.SetSuperTrackedUserWaypoint)
    if mapID and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local canPin = true
        if C_Map.CanSetUserWaypointOnMap then
            local okCan, allowed = pcall(C_Map.CanSetUserWaypointOnMap, mapID)
            if okCan and allowed == false then
                canPin = false
            end
        end
        if canPin then
            local ok, didSet = pcall(function()
                if C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
                local pt = UiMapPoint.CreateFromCoordinates(mapID, coordX / 100, coordY / 100)
                if not pt then return false end
                C_Map.SetUserWaypoint(pt)
                if C_Map.HasUserWaypoint then
                    local okH, hasW = pcall(C_Map.HasUserWaypoint)
                    if okH and hasW == false then return false end
                end
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
                end
                return true
            end)
            if ok and didSet then pinnedNative = true end
        end
    end

    -- 2. TomTom fallback / dual-pin (when native waypoint isn't available or TomTom is installed)
    if (not pinnedNative) or (_G.TomTom ~= nil) then
        local TT = _G.TomTom
        if TT and type(TT.AddWaypoint) == "function" and mapID then
            local ok = pcall(function()
                if WT.lastTomTomUID and type(TT.RemoveWaypoint) == "function" then
                    TT:RemoveWaypoint(WT.lastTomTomUID)
                end
                WT.lastTomTomUID = TT:AddWaypoint(mapID, coordX / 100, coordY / 100, {
                    title = pinTitle,
                    persistent = false,
                    minimap = true,
                    world = true,
                })
            end)
            if ok then pinnedTomTom = true end
        elseif not pinnedNative and SlashCmdList and type(SlashCmdList["TOMTOM_WAY"]) == "function" then
            local ok = pcall(function()
                SlashCmdList["TOMTOM_WAY"](string.format("%s %.1f %.1f %s", zoneName or "", coordX, coordY, pinTitle))
            end)
            if ok then pinnedTomTom = true end
        end
    end

    -- 3. Dedicated WOWEngine WorldMap + Minimap Active Waypoint Pin (works on ALL custom Forever maps 2521/2548!)
    if mapID and NS and NS.MapPins and type(NS.MapPins.SetActiveWaypointPin) == "function" then
        local ctxMeta = type(pinContext) == "table" and {
            npcID = pinContext.npcID,
            npcName = pinContext.npcName or pinContext.npc,
            entryKey = pinContext.entryKey,
        } or nil
        local okO, didO = pcall(NS.MapPins.SetActiveWaypointPin, NS.MapPins, mapID, coordX, coordY, zoneName, pinTitle, ctxMeta)
        if okO and didO then pinnedOverlay = true end
    end

    -- If WorldMapFrame is currently open on another map, focus it straight onto the pinned zone so the pin is visible immediately
    if mapID and WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() and type(WorldMapFrame.SetMapID) == "function" then
        local okCur, curMap = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
        if okCur and curMap ~= mapID then
            pcall(WorldMapFrame.SetMapID, WorldMapFrame, mapID)
        end
    end

    local pMapID = GetPlayerMapPositionSafe()
    local crossZoneNote = ""
    if pMapID and mapID and pMapID ~= mapID then
        crossZoneNote = string.format(" |cffffd100[Different Zone — Open World Map to %s to view pin]|r", tostring(zoneName or "Target Zone"))
    end

    if pinnedNative or pinnedTomTom or pinnedOverlay then
        local ctx = type(pinContext) == "table" and pinContext or {}
        local normZone = tostring(zoneName or "")
        local normNpc = tostring(ctx.npcName or ctx.npc or "")
        WT.activePlacedPin = {
            mapID = tonumber(mapID),
            x = coordX,
            y = coordY,
            nx = coordX / 100,
            ny = coordY / 100,
            zone = normZone,
            zoneLow = string.lower(normZone),
            label = pinTitle,
            kind = tostring(ctx.kind or "recipe"),
            npcID = tonumber(ctx.npcID),
            npcName = normNpc,
            npcNameLow = string.lower(normNpc),
            entryKey = ctx.entryKey,
            recipeName = ctx.recipeName,
            itemID = tonumber(ctx.itemID),
            spellID = tonumber(ctx.spellID),
            placedAt = (type(time) == "function") and time() or 0,
        }
        local viaParts = {}
        if pinnedNative then table.insert(viaParts, "Map Pin") end
        if pinnedTomTom then table.insert(viaParts, "TomTom") end
        if (not pinnedNative) and pinnedOverlay then table.insert(viaParts, "WOWEngine Map Pin") end
        local via = table.concat(viaParts, " + ")
        NS:Print(string.format("|cff00ff00Placed %s:|r %s (%s, %.1f, %.1f)%s",
            via, chatPrefix or pinTitle, zoneName or "Current Zone", coordX, coordY, crossZoneNote))
        return true
    end

    NS:Print(string.format("|cffffd100Waypoint Coordinates:|r %s (%s, %.1f, %.1f)%s",
        chatPrefix or pinTitle, zoneName or "Current Zone", coordX, coordY, crossZoneNote))
    return false
end

-- FU-113: Strict match check so completing recipes at one NPC NEVER clears a pin placed for a different NPC
function WT:DoesActivePinMatchNPC(kind, npcID, npcName, entryKey, mapID, x, y)
    local pin = WT.activePlacedPin
    if type(pin) ~= "table" then return false end

    local pinKind = tostring(pin.kind or "recipe")
    if kind == "vendor" and pinKind == "trainer" then return false end
    if kind == "trainer" and pinKind == "vendor" then return false end
    if kind and pinKind == "bag" then return false end

    if type(entryKey) == "string" and entryKey ~= "" and type(pin.entryKey) == "string" and pin.entryKey ~= "" then
        if pin.entryKey == entryKey then return true end
    end

    local nid = tonumber(npcID)
    if nid and pin.npcID then
        if nid == pin.npcID then return true end
        return false
    end

    local nLow = string.lower(tostring(npcName or ""))
    if nLow ~= "" and pin.npcNameLow and pin.npcNameLow ~= "" then
        if nLow == pin.npcNameLow then return true end
        return false
    end

    if nLow ~= "" and (not pin.npcNameLow or pin.npcNameLow == "") and type(pin.label) == "string" then
        local lblLow = string.lower(pin.label)
        if string.sub(lblLow, 1, #nLow) == nLow then return true end
    end

    local mID = tonumber(mapID)
    local cx, cy = tonumber(x), tonumber(y)
    if mID and pin.mapID and mID == pin.mapID and cx and cy and pin.x and pin.y then
        if math.abs(pin.x - cx) <= 1.5 and math.abs(pin.y - cy) <= 1.5 then
            return true
        end
    end
    return false
end

-- FU-113: Clear all 3 pin layers safely (NEVER deletes a Blizzard user waypoint the player moved elsewhere!)
function WT:ClearPlacedMapPin(reasonLabel, silent)
    local pin = WT.activePlacedPin
    WT.activePlacedPin = nil
    if type(pin) ~= "table" then return false end

    -- Layer 1: Native Blizzard C_Map user waypoint (ONLY clear if it still matches our placed pin!)
    if C_Map and type(C_Map.ClearUserWaypoint) == "function" then
        local shouldClearNative = false
        if type(C_Map.HasUserWaypoint) == "function" and type(C_Map.GetUserWaypoint) == "function" then
            local okH, hasWp = pcall(C_Map.HasUserWaypoint)
            if okH and hasWp then
                local okG, wp = pcall(C_Map.GetUserWaypoint)
                if okG and type(wp) == "table" and wp.uiMapID and pin.mapID and tonumber(wp.uiMapID) == tonumber(pin.mapID) then
                    local wx, wy = nil, nil
                    if wp.position and type(wp.position.GetXY) == "function" then
                        local okXY, px, py = pcall(wp.position.GetXY, wp.position)
                        if okXY then wx, wy = tonumber(px), tonumber(py) end
                    elseif type(wp.position) == "table" then
                        wx, wy = tonumber(wp.position.x), tonumber(wp.position.y)
                    end
                    if wx and wy and pin.nx and pin.ny
                        and math.abs(wx - pin.nx) <= 0.015
                        and math.abs(wy - pin.ny) <= 0.015
                    then
                        shouldClearNative = true
                    end
                end
            end
        end
        if shouldClearNative then
            pcall(C_Map.ClearUserWaypoint)
        end
    end

    -- Layer 2: TomTom waypoint placed by WOWEngine
    if WT.lastTomTomUID then
        local uid = WT.lastTomTomUID
        WT.lastTomTomUID = nil
        if _G.TomTom and type(_G.TomTom.RemoveWaypoint) == "function" then
            pcall(_G.TomTom.RemoveWaypoint, _G.TomTom, uid)
        end
    end

    -- Layer 3: WOWEngine WorldMap + Minimap active waypoint overlay
    if NS and NS.MapPins and type(NS.MapPins.ClearActiveWaypointPin) == "function" then
        pcall(NS.MapPins.ClearActiveWaypointPin, NS.MapPins)
    end

    if not silent then
        local disp = (type(pin.npcName) == "string" and pin.npcName ~= "") and pin.npcName or (pin.label or "Target")
        local why = (type(reasonLabel) == "string" and reasonLabel ~= "") and reasonLabel or "no recipes left to buy or learn"
        NS:Print(string.format("|cff00ff00Cleared Map Pin:|r |cffffd100%s|r (%s)", tostring(disp), why))
    end
    return true
end

function WT:PlaceTrainerMapPin(entry)
    if not entry then return false end
    local mapID = tonumber(entry.mapID) or ResolveTrainerMapID(entry.zone)
    local tierDisplay = FormatTierWithRange(entry.tier, entry.profession)
    local label = string.format("%s — %s %s (%s)", entry.npc or "Trainer", tierDisplay, entry.profession or "", entry.subzone or entry.zone or "")
    local chatPrefix = string.format("%s%s|r |cffffd100%s|r — %s",
        TIER_COLOR[entry.tier] or "|cffffd100", tierDisplay, entry.profession or "", entry.npc or "Trainer")
    return WT:PlaceMapPin(mapID, entry.x, entry.y, entry.zone, label, chatPrefix, {
        kind = "trainer",
        npcID = entry.npcID,
        npcName = entry.npc or entry.name,
        entryKey = entry.key,
    })
end

function WT:BuildTrainerPinList(query)
    local _, faction = NS:GetContextKeys()
    local catalog = WT.TRAINER_PINS[faction] or WT.TRAINER_PINS.Horde
    local q = string.lower(C.Trim(query or ""))

    local playerProfs = C.GetPlayerProfessions()
    local playerSubs = C.GetPlayerSubProfessions and C.GetPlayerSubProfessions() or {}
    local allKnown = {}
    for k, v in pairs(playerProfs) do allKnown[k] = tonumber(v) or 1 end
    for k, v in pairs(playerSubs) do allKnown[k] = tonumber(v) or 1 end

    local wantedProfs = {}
    if q == "" then
        for pName in pairs(allKnown) do
            if catalog[pName] then wantedProfs[pName] = true end
        end
        if next(wantedProfs) == nil then
            for pName in pairs(catalog) do wantedProfs[pName] = true end
        end
    elseif q == "all" then
        for pName in pairs(catalog) do wantedProfs[pName] = true end
    else
        for pName in pairs(catalog) do
            if string.find(string.lower(pName), q, 1, true) then
                wantedProfs[pName] = true
            end
        end
    end

    local pMapID, px, py = GetPlayerMapPositionSafe()
    local playerLv = GetPlayerLevelSafe()
    local results = {}

    for pName in pairs(wantedProfs) do
        local list = catalog[pName]
        local skillRank = allKnown[pName] or 0
        if type(list) == "table" then
            for _, t in ipairs(list) do
                local mapID = ResolveTrainerMapID(t.zone)
                local sameZone = (pMapID ~= nil and mapID ~= nil and pMapID == mapID)
                local dist = nil
                if sameZone and px and py and t.x and t.y then
                    local dx = t.x - px
                    local dy = t.y - py
                    dist = math.sqrt(dx * dx + dy * dy)
                end
                local meta = GetTierMetaForProf(pName, t.tier)
                local minSk = (meta and meta.minSkill) or t.minSkill or 0
                local maxSk = (meta and meta.maxSkill) or t.maxSkill or 300
                local reqLv = (meta and meta.reqLevel) or 1
                local tierMatches = (skillRank >= (minSk == 1 and 0 or minSk) and skillRank < maxSk and playerLv >= reqLv)
                table.insert(results, {
                    profession = pName,
                    tier = t.tier,
                    minSkill = minSk,
                    maxSkill = maxSk,
                    reqLevel = reqLv,
                    npc = t.npc,
                    zone = t.zone,
                    subzone = t.subzone,
                    x = t.x,
                    y = t.y,
                    mapID = mapID,
                    sameZone = sameZone,
                    dist = dist,
                    tierMatches = tierMatches,
                    skillRank = skillRank,
                })
            end
        end
    end

    -- Include WoW: Forever custom-zone trainers when viewing "all", matching query, or standing in that zone (ERR-063 / ERR-082)
    if type(WT.FOREVER_ZONE_TRAINERS) == "table" then
        for _, zt in ipairs(WT.FOREVER_ZONE_TRAINERS) do
            if type(zt) == "table" and (zt.faction == "Neutral" or zt.faction == faction) then
                local mapID = tonumber(zt.mapID) or ResolveTrainerMapID(zt.zone)
                local sameZone = (pMapID ~= nil and mapID ~= nil and pMapID == mapID)
                local hay = string.lower(table.concat({
                    tostring(zt.profession or ""),
                    tostring(zt.npc or ""),
                    tostring(zt.zone or ""),
                    tostring(zt.subzone or ""),
                }, " "))
                local profMatched = wantedProfs[zt.profession] == true
                local includeZT = (q == "all")
                    or (q ~= "" and string.find(hay, q, 1, true) ~= nil)
                    or (sameZone and profMatched)
                if includeZT then
                    local skillRank = allKnown[zt.profession] or 0
                    local dist = nil
                    if sameZone and px and py and zt.x and zt.y then
                        local dx = zt.x - px
                        local dy = zt.y - py
                        dist = math.sqrt(dx * dx + dy * dy)
                    end
                    local meta = GetTierMetaForProf(zt.profession, zt.tier)
                    local minSk = (meta and meta.minSkill) or zt.minSkill or 0
                    local maxSk = (meta and meta.maxSkill) or zt.maxSkill or 300
                    local reqLv = (meta and meta.reqLevel) or 1
                    local tierMatches = (skillRank >= (minSk == 1 and 0 or minSk) and skillRank < maxSk and playerLv >= reqLv)
                    table.insert(results, {
                        profession = zt.profession,
                        tier = zt.tier,
                        minSkill = minSk,
                        maxSkill = maxSk,
                        reqLevel = reqLv,
                        npc = zt.npc,
                        zone = zt.zone,
                        subzone = zt.subzone,
                        x = zt.x,
                        y = zt.y,
                        mapID = mapID,
                        sameZone = sameZone,
                        dist = dist,
                        tierMatches = tierMatches,
                        skillRank = skillRank,
                    })
                end
            end
        end
    end

    -- Include WoW: Forever zone hubs / reputation quartermasters when viewing "all" or matching query
    if type(WT.FOREVER_HUB_PINS) == "table" then
        for _, hub in ipairs(WT.FOREVER_HUB_PINS) do
            if type(hub) == "table" and (hub.faction == "Neutral" or hub.faction == faction) then
                local hay = string.lower(table.concat({
                    tostring(hub.profession or ""),
                    tostring(hub.npc or ""),
                    tostring(hub.zone or ""),
                    tostring(hub.subzone or ""),
                    "forever hub reputation",
                }, " "))
                local includeHub = (q == "all") or (q ~= "" and string.find(hay, q, 1, true) ~= nil)
                if includeHub then
                    local mapID = ResolveTrainerMapID(hub.zone)
                    local sameZone = (pMapID ~= nil and mapID ~= nil and pMapID == mapID)
                    local dist = nil
                    if sameZone and px and py and hub.x and hub.y then
                        local dx = hub.x - px
                        local dy = hub.y - py
                        dist = math.sqrt(dx * dx + dy * dy)
                    end
                    table.insert(results, {
                        profession = hub.profession,
                        tier = hub.tier,
                        minSkill = 0,
                        maxSkill = 300,
                        npc = hub.npc,
                        zone = hub.zone,
                        subzone = hub.subzone,
                        x = hub.x,
                        y = hub.y,
                        mapID = mapID,
                        sameZone = sameZone,
                        dist = dist,
                        tierMatches = false,
                        skillRank = 0,
                        isCraftHub = true,
                    })
                end
            end
        end
    end

    -- Sort closest available trainers first (same zone by distance -> matching skill tier -> tier order -> profession)
    table.sort(results, function(a, b)
        if a.sameZone ~= b.sameZone then return a.sameZone end
        if a.sameZone and b.sameZone and a.dist and b.dist and math.abs(a.dist - b.dist) > 0.1 then
            return a.dist < b.dist
        end
        if a.tierMatches ~= b.tierMatches then return a.tierMatches end
        local ta = TIER_ORDER[a.tier] or 9
        local tb = TIER_ORDER[b.tier] or 9
        if ta ~= tb then return ta < tb end
        if a.profession ~= b.profession then return a.profession < b.profession end
        return (a.zone or "") < (b.zone or "")
    end)

    return results
end

function WT:RefreshTrainerPinPopup()
    local tf = WT.trainerPinFrame
    if not tf then return end
    local list = WT.trainerPinList or {}
    local perPage = 8
    local totalPages = math.max(1, math.ceil(#list / perPage))
    if WT.trainerPinPage < 1 then WT.trainerPinPage = 1 end
    if WT.trainerPinPage > totalPages then WT.trainerPinPage = totalPages end
    if WT.trainerPinSelected < 1 or WT.trainerPinSelected > #list then
        WT.trainerPinSelected = (#list > 0) and 1 or 0
    end

    local startIdx = (WT.trainerPinPage - 1) * perPage + 1
    for i = 1, perPage do
        local row = tf.rows[i]
        local idx = startIdx + i - 1
        local entry = list[idx]
        if entry then
            local selected = (idx == WT.trainerPinSelected)
            row.entryIndex = idx
            row.radioTxt:SetText(selected and "|cffffd100(O)|r" or "|cff777777( )|r")
            local distTag = entry.sameZone and " |cff00ff00[Here]|r" or ""
            local tierCol = TIER_COLOR[entry.tier] or "|cffffd100"
            local tierDisplay = FormatTierWithRange(entry.tier, entry.profession)
            row.labelTxt:SetText(string.format("%s%s|r |cffffd100%s|r — %s (%s, %.1f, %.1f)%s",
                tierCol, tierDisplay, entry.profession or "", entry.npc or "Trainer",
                entry.zone or "", entry.x or 0, entry.y or 0, distTag))
            if selected then
                row.bg:SetColorTexture(0.14, 0.30, 0.56, 0.85)
            else
                row.bg:SetColorTexture(0.06, 0.14, 0.28, (i % 2 == 0) and 0.45 or 0.25)
            end
            row:Show()
        else
            row.entryIndex = nil
            row:Hide()
        end
    end

    tf.pageTxt:SetText(string.format("Page %d/%d (%d trainers)", WT.trainerPinPage, totalPages, #list))
    if WT.trainerPinPage > 1 then tf.prevBtn:Enable() else tf.prevBtn:Disable() end
    if WT.trainerPinPage < totalPages then tf.nextBtn:Enable() else tf.nextBtn:Disable() end
    if WT.trainerPinSelected > 0 and list[WT.trainerPinSelected] then
        tf.pinBtn:Enable()
    else
        tf.pinBtn:Disable()
    end
end

local function GetUniqueTrainerCities(fullList)
    local cities = { "All" }
    local seen = { ["All"] = true }
    local others = {}
    for _, entry in ipairs(fullList or {}) do
        local z = entry and entry.zone
        if z and z ~= "" and not seen[z] then
            seen[z] = true
            table.insert(others, z)
        end
    end
    table.sort(others)
    for _, z in ipairs(others) do
        table.insert(cities, z)
    end
    return cities
end

function WT:ApplyTrainerCityFilter(cityName)
    WT.trainerPinCityFilter = (cityName and cityName ~= "") and cityName or "All"
    local filtered = {}
    for _, entry in ipairs(WT.trainerPinFullList or {}) do
        if WT.trainerPinCityFilter == "All" or entry.zone == WT.trainerPinCityFilter then
            table.insert(filtered, entry)
        end
    end
    WT.trainerPinList = filtered
    WT.trainerPinPage = 1
    WT.trainerPinSelected = (#filtered > 0) and 1 or 0
    if WT.trainerPinFrame and WT.trainerPinFrame.cityBtn then
        WT.trainerPinFrame.cityBtn:SetText(WT.trainerPinCityFilter .. "  v")
    end
    if WT.trainerPinFrame and WT.trainerPinFrame.cityMenu then
        WT.trainerPinFrame.cityMenu:Hide()
    end
    WT:RefreshTrainerPinPopup()
end

function WT:ToggleTrainerCityMenu()
    local tf = WT.trainerPinFrame
    if not tf or not tf.cityBtn then return end
    if tf.cityMenu and tf.cityMenu:IsShown() then
        tf.cityMenu:Hide()
        return
    end

    if not tf.cityMenu then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local menu = CreateFrame("Frame", "WOWEngineTrainerCityDropdown", tf, template)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetToplevel(true)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        ApplyBlueGoldBackdrop(menu, 0.98)
        menu.optionBtns = {}
        tf.cityMenu = menu
    end

    local menu = tf.cityMenu
    local cities = GetUniqueTrainerCities(WT.trainerPinFullList)
    local rowH = 22
    local menuH = (#cities * rowH) + 12
    menu:SetSize(210, math.max(36, menuH))
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", tf.cityBtn, "BOTTOMLEFT", 0, -2)

    for i, city in ipairs(cities) do
        local btn = menu.optionBtns[i]
        if not btn then
            btn = CreateFrame("Button", nil, menu)
            btn:SetHeight(20)
            local bg = btn:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(btn)
            btn.bg = bg
            local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("LEFT", 8, 0)
            lbl:SetPoint("RIGHT", -8, 0)
            lbl:SetJustifyH("LEFT")
            if lbl.SetWordWrap then lbl:SetWordWrap(false) end
            btn.lbl = lbl
            menu.optionBtns[i] = btn
        end
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -6 - (i - 1) * rowH)
        btn:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, -6 - (i - 1) * rowH)

        local isSel = (city == WT.trainerPinCityFilter)
        btn.lbl:SetText(isSel and ("|cffffd100> " .. city .. "|r") or city)
        if btn.bg.SetColorTexture then
            if isSel then
                btn.bg:SetColorTexture(0.14, 0.30, 0.56, 0.90)
            else
                btn.bg:SetColorTexture(0.05, 0.12, 0.24, (i % 2 == 0) and 0.50 or 0.30)
            end
        end
        btn:SetScript("OnClick", function()
            WT:ApplyTrainerCityFilter(city)
        end)
        btn:Show()
    end
    for i = #cities + 1, #menu.optionBtns do
        menu.optionBtns[i]:Hide()
    end

    menu:Show()
    menu:Raise()
end

function WT:OpenTrainerPinPopup(query)
    if not WT.trainerPinFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local tf = CreateFrame("Frame", "WOWEngineTrainerPinFrame", UIParent, template)
        tf:SetSize(620, 380)
        tf:SetPoint("CENTER", UIParent, "CENTER", 0, 25)
        tf:SetFrameStrata("HIGH")
        tf:SetToplevel(true)
        tf:SetClampedToScreen(true)
        tf:SetMovable(true)
        tf:EnableMouse(true)
        tf:RegisterForDrag("LeftButton")
        tf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        tf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        tf:HookScript("OnHide", function()
            if tf.cityMenu then tf.cityMenu:Hide() end
        end)
        ApplyBlueGoldBackdrop(tf, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineTrainerPinFrame")
        end

        local headerBg = tf:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(42)
        headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.95)

        local title = tf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -10)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Trainer Map Pin Selector|r")

        local sub = tf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetText("Filter by city/hub or choose ONE closest trainer by tier, then click |cffffd100Place Map Pin|r.")
        tf.sub = sub

        local closeBtn = CreateFrame("Button", nil, tf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() tf:Hide() end)

        -- City / Hub Filter Dropdown Row
        local cityLbl = tf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cityLbl:SetPoint("TOPLEFT", 14, -58)
        cityLbl:SetText("|cffffd100City / Hub Filter:|r")

        local cityBtn = CreateFrame("Button", nil, tf, "UIPanelButtonTemplate")
        cityBtn:SetSize(210, 22)
        cityBtn:SetPoint("LEFT", cityLbl, "RIGHT", 8, 0)
        cityBtn:SetText("All  v")
        cityBtn:SetScript("OnClick", function()
            WT:ToggleTrainerCityMenu()
        end)
        tf.cityBtn = cityBtn

        local resetCityBtn = CreateFrame("Button", nil, tf, "UIPanelButtonTemplate")
        resetCityBtn:SetSize(64, 22)
        resetCityBtn:SetPoint("LEFT", cityBtn, "RIGHT", 6, 0)
        resetCityBtn:SetText("All")
        resetCityBtn:SetScript("OnClick", function()
            WT:ApplyTrainerCityFilter("All")
        end)
        tf.resetCityBtn = resetCityBtn

        tf.rows = {}
        for i = 1, 8 do
            local rowY = -86 - (i - 1) * 28
            local row = CreateFrame("Button", nil, tf)
            row:SetPoint("TOPLEFT", 12, rowY)
            row:SetPoint("TOPRIGHT", -12, rowY)
            row:SetHeight(24)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            bg:SetColorTexture(0.06, 0.14, 0.28, 0.35)
            row.bg = bg

            local radioTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            radioTxt:SetPoint("LEFT", row, "LEFT", 6, 0)
            radioTxt:SetWidth(26)
            radioTxt:SetJustifyH("CENTER")
            row.radioTxt = radioTxt

            local labelTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            labelTxt:SetPoint("LEFT", radioTxt, "RIGHT", 4, 0)
            labelTxt:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            labelTxt:SetJustifyH("LEFT")
            if labelTxt.SetWordWrap then labelTxt:SetWordWrap(false) end
            row.labelTxt = labelTxt

            row:SetScript("OnClick", function(self)
                if self.entryIndex then
                    WT.trainerPinSelected = self.entryIndex
                    WT:RefreshTrainerPinPopup()
                end
            end)

            tf.rows[i] = row
        end

        local prevBtn = CreateFrame("Button", nil, tf, "UIPanelButtonTemplate")
        prevBtn:SetSize(28, 22)
        prevBtn:SetPoint("BOTTOMLEFT", 14, 14)
        prevBtn:SetText("<")
        prevBtn:SetScript("OnClick", function()
            WT.trainerPinPage = WT.trainerPinPage - 1
            WT:RefreshTrainerPinPopup()
        end)
        tf.prevBtn = prevBtn

        local pageTxt = tf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pageTxt:SetPoint("LEFT", prevBtn, "RIGHT", 8, 0)
        pageTxt:SetWidth(145)
        pageTxt:SetJustifyH("CENTER")
        tf.pageTxt = pageTxt

        local nextBtn = CreateFrame("Button", nil, tf, "UIPanelButtonTemplate")
        nextBtn:SetSize(28, 22)
        nextBtn:SetPoint("LEFT", pageTxt, "RIGHT", 8, 0)
        nextBtn:SetText(">")
        nextBtn:SetScript("OnClick", function()
            WT.trainerPinPage = WT.trainerPinPage + 1
            WT:RefreshTrainerPinPopup()
        end)
        tf.nextBtn = nextBtn

        local closeFoot = CreateFrame("Button", nil, tf, "UIPanelButtonTemplate")
        closeFoot:SetSize(72, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 14)
        closeFoot:SetText("Close")
        closeFoot:SetScript("OnClick", function() tf:Hide() end)

        local pinBtn = CreateFrame("Button", nil, tf, "UIPanelButtonTemplate")
        pinBtn:SetSize(126, 24)
        pinBtn:SetPoint("RIGHT", closeFoot, "LEFT", -8, 0)
        pinBtn:SetText("Place Map Pin")
        pinBtn:SetScript("OnClick", function()
            local sel = WT.trainerPinList and WT.trainerPinList[WT.trainerPinSelected]
            if sel then
                WT:PlaceTrainerMapPin(sel)
            end
        end)
        tf.pinBtn = pinBtn

        WT.trainerPinFrame = tf
    end

    WT.trainerPinFullList = WT:BuildTrainerPinList(query)
    WT:ApplyTrainerCityFilter("All")
    WT.trainerPinFrame:Show()
    WT.trainerPinFrame:Raise()
end

-- Unified Trainer / Vendor / Quest-Giver Locator integration (called by Vendor, Trainer & Quest, and Master Matrices)
function WT:LocateAndPinTarget(targetInfo)
    if type(targetInfo) ~= "table" then return false end
    local npcName = tostring(targetInfo.npc or targetInfo.vendorName or targetInfo.name or "Target NPC")
    local zoneName = tostring(targetInfo.zone or "Current Zone")
    local subzone = (type(targetInfo.subzone) == "string" and targetInfo.subzone ~= "") and (" — " .. targetInfo.subzone) or ""
    local x = tonumber(targetInfo.x)
    local y = tonumber(targetInfo.y)
    local mapID = tonumber(targetInfo.mapID) or ResolveTrainerMapID(zoneName)
    local roleTag = tostring(targetInfo.sourceType or targetInfo.role or "Target")
    local recipeName = (type(targetInfo.recipeName) == "string" and targetInfo.recipeName ~= "") and (": " .. targetInfo.recipeName) or ""
    local label = string.format("%s (%s%s)", npcName, roleTag, recipeName)
    local chatPrefix = string.format("|cffffd100%s|r |cff00aeff[%s]|r%s", npcName, roleTag, recipeName)

    WT.lastLocatedTarget = {
        npc = npcName,
        zone = zoneName,
        subzone = targetInfo.subzone,
        x = x,
        y = y,
        mapID = mapID,
        role = roleTag,
        recipeName = targetInfo.recipeName,
        prof = targetInfo.prof,
    }

    -- Highlight matching trainer/zone inside Trainer Pin Selector if open
    if WT.trainerPinFrame and WT.trainerPinFrame.IsShown and WT.trainerPinFrame:IsShown() and type(WT.trainerPinList) == "table" then
        local wantLow = string.lower(npcName)
        for idx, e in ipairs(WT.trainerPinList) do
            if type(e) == "table" and string.lower(tostring(e.npc or "")) == wantLow then
                WT.trainerPinSelected = idx
                WT.trainerPinPage = math.floor((idx - 1) / 8) + 1
                pcall(WT.RefreshTrainerPinPopup, WT)
                break
            end
        end
    end

    if x and y then
        local pinLabel = (subzone ~= "") and (label .. subzone) or label
        local pinChat = (subzone ~= "") and (chatPrefix .. " |cffaaaaaa(" .. tostring(targetInfo.subzone) .. ")|r") or chatPrefix
        local roleLow = string.lower(roleTag)
        local pinKind = tostring(targetInfo.kind or "")
        if pinKind == "" then
            if string.find(roleLow, "vendor", 1, true) then pinKind = "vendor"
            elseif string.find(roleLow, "trainer", 1, true) then pinKind = "trainer"
            else pinKind = "recipe" end
        end
        return WT:PlaceMapPin(mapID, x, y, zoneName, pinLabel, pinChat, {
            kind = pinKind,
            npcID = targetInfo.npcID,
            npcName = npcName,
            entryKey = targetInfo.entryKey,
            recipeName = targetInfo.recipeName,
            itemID = targetInfo.itemID,
            spellID = targetInfo.spellID,
        })
    end
    NS:Print(string.format("|cffffd100Located:|r %s in |cff00aeff%s%s|r", chatPrefix, zoneName, subzone))
    return true
end

local function PrintProfessionTrainerTiers(pName, catalog, skipTrainedTiers, profCaps)
    local entries = catalog and catalog[pName]
    if type(entries) ~= "table" or #entries == 0 then return false end
    local capRec = (type(profCaps) == "table") and profCaps[pName] or nil
    local curRank = (type(capRec) == "table" and tonumber(capRec.rank)) or 0
    local curMax = (type(capRec) == "table" and tonumber(capRec.maxRank)) or 0

    local toPrint = {}
    for _, t in ipairs(entries) do
        local tierMax = tonumber(t.maxSkill) or 300
        -- Suppress already-trained / completed tiers so post-training chat stays clean!
        if (not skipTrainedTiers) or (curMax < tierMax and curRank < tierMax) then
            table.insert(toPrint, t)
        end
    end

    if #toPrint == 0 then
        return true -- Already fully trained through Artisan; suppress reminder spam
    end

    NS:Print("  |cffffd100" .. pName .. "|r" .. ((curMax > 0) and string.format(" |cffaaaaaa(%d/%d)|r:", curRank, curMax) or ":"))
    for _, t in ipairs(toPrint) do
        local tierCol = TIER_COLOR[t.tier] or "|cffffd100"
        local tierDisplay = FormatTierWithRange(t.tier, pName)
        local subStr = (t.subzone and t.subzone ~= "") and (" - " .. t.subzone) or ""
        NS:Print(string.format("    %s%s|r — %s (%s%s, %.1f, %.1f)",
            tierCol, tierDisplay, t.npc or "Trainer", t.zone or "", subStr, t.x or 0, t.y or 0))
    end
    return true
end

function WT:PrintTrainerLookup(query, suppressPopup)
    local _, faction = NS:GetContextKeys()
    local catalog = WT.TRAINER_PINS[faction] or WT.TRAINER_PINS.Horde
    local q = string.lower(C.Trim(query or ""))
    local profCaps = (C and type(C.GetPlayerProfessionCaps) == "function") and C.GetPlayerProfessionCaps() or {}

    if q == "gates" or q == "ready" or q == "unlocks" then
        if type(WT.HandleProfGatesSlash) == "function" then
            WT:HandleProfGatesSlash("")
            return
        end
    end

    if q == "" then
        local profs = C.GetPlayerProfessions()
        local subs = C.GetPlayerSubProfessions and C.GetPlayerSubProfessions() or {}
        local pendingLines = 0
        local hadAnyProf = false
        for pName in pairs(profs) do
            hadAnyProf = true
            local capRec = profCaps[pName]
            if not capRec or (tonumber(capRec.maxRank) or 0) < 300 then pendingLines = pendingLines + 1 end
        end
        for sName in pairs(subs) do
            hadAnyProf = true
            local capRec = profCaps[sName]
            if not capRec or (tonumber(capRec.maxRank) or 0) < 300 then pendingLines = pendingLines + 1 end
        end
        if pendingLines > 0 then
            NS:Print("=== " .. faction .. " Next Profession Trainer Tiers (Completed Tiers Hidden) ===")
            for pName in pairs(profs) do PrintProfessionTrainerTiers(pName, catalog, true, profCaps) end
            for sName in pairs(subs) do PrintProfessionTrainerTiers(sName, catalog, true, profCaps) end
        elseif not hadAnyProf then
            NS:Print("  No professions detected yet. Showing all " .. faction .. " trainers in Map Pin Selector (or use /he trainer <profession>).")
        end
        if type(WT.GetReadyProfessionGates) == "function" then
            local readyGates = WT:GetReadyProfessionGates({ includeSnoozed = true, includeDismissed = false })
            if type(readyGates) == "table" and #readyGates > 0 then
                local g = readyGates[1]
                NS:Print(string.format("  |cff00ff88Ready Trainer Unlock:|r |cffffd100%s %d/%d -> %s (%d)|r (%d ready) — type |cffffd100/he profgates|r to view & pin!",
                    tostring(g.profession), tonumber(g.rank) or 0, tonumber(g.maxRank) or 75, tostring(g.nextTier), tonumber(g.nextCap) or 150, #readyGates))
            end
        end
        if not suppressPopup then
            WT:OpenTrainerPinPopup("")
        end
        return
    end

    if q == "all" then
        NS:Print("=== All " .. faction .. " Trainer Coordinates (WoW Forever Tiers) ===")
        local ordered = {}
        for pName in pairs(catalog) do table.insert(ordered, pName) end
        table.sort(ordered)
        for _, pName in ipairs(ordered) do
            PrintProfessionTrainerTiers(pName, catalog, false, profCaps)
        end
        if not suppressPopup then
            WT:OpenTrainerPinPopup("all")
        end
        return
    end

    local hits = 0
    local ordered = {}
    for pName in pairs(catalog) do table.insert(ordered, pName) end
    table.sort(ordered)
    for _, pName in ipairs(ordered) do
        if string.find(string.lower(pName), q, 1, true) then
            if PrintProfessionTrainerTiers(pName, catalog, true, profCaps) then
                hits = hits + 1
            end
        end
    end
    if hits == 0 then
        NS:Print("No trainer match for '" .. q .. "'. Try: herb, alch, ench, min, bs, eng, lw, skin, tail, cook, fish, first aid, or all.")
    elseif not suppressPopup then
        WT:OpenTrainerPinPopup(q)
    end
end

-- ==========================================
-- DOCKED QUESTIE TRACKER HEADING (Replaces/Extends Questie Quest List Header)
-- ==========================================
local dockCbCounter = 0

local function MeasureUnboundedWidth(fs, restoreLeftTarget, restoreRightTarget)
    if not fs then return 0 end
    if fs.GetUnboundedStringWidth then
        local ok, w = pcall(fs.GetUnboundedStringWidth, fs)
        if ok and type(w) == "number" and w > 0 then
            return w
        end
    end
    if restoreLeftTarget and restoreRightTarget then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", restoreLeftTarget, "LEFT", 10, 0)
        local w = (fs.GetStringWidth and fs:GetStringWidth()) or 0
        fs:SetPoint("RIGHT", restoreRightTarget, "LEFT", -8, 0)
        return w
    end
    return (fs.GetStringWidth and fs:GetStringWidth()) or 0
end

local function FitDockButtonText(btn, label)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", 4, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

local function LayoutDockFooterButtons(dock)
    if type(dock) ~= "table" or not dock.body or not dock.bFull or not dock.bTrain or not dock.bSetup then return end
    local dockW = (dock.GetWidth and tonumber(dock:GetWidth())) or 264
    local innerW = math.max(210, dockW - 16) -- 4px body inset each side + 4px outer button pad each side
    local gap = 4
    local usableW = innerW - (gap * 2)
    local wFull = math.max(72, math.floor(usableW * 0.37))
    local wTrain = math.max(68, math.floor(usableW * 0.35))
    local wSetup = math.max(54, usableW - wFull - wTrain)

    dock.bFull:ClearAllPoints()
    dock.bFull:SetSize(wFull, 20)
    dock.bFull:SetPoint("BOTTOMLEFT", dock.body, "BOTTOMLEFT", 4, 4)

    dock.bTrain:ClearAllPoints()
    dock.bTrain:SetSize(wTrain, 20)
    dock.bTrain:SetPoint("LEFT", dock.bFull, "RIGHT", gap, 0)

    dock.bSetup:ClearAllPoints()
    dock.bSetup:SetSize(wSetup, 20)
    dock.bSetup:SetPoint("LEFT", dock.bTrain, "RIGHT", gap, 0)
end

local function UpdateQuestieDockWidth(dock)
    if type(dock) ~= "table" then return end
    local minWidth = math.max(256, tonumber(dock.baseWidth) or 256)
    local maxWidth = 368
    local toggleW = math.max(MeasureUnboundedWidth(dock.toggleTxt), 22)
    if dock.toggleTxt and dock.toggleTxt.SetWidth then
        pcall(dock.toggleTxt.SetWidth, dock.toggleTxt, math.ceil(toggleW) + 2)
    end
    local fontPath, fontFlags = nil, nil
    if dock.hdrTxt and dock.hdrTxt.GetFont and dock.hdrTxt.SetFont then
        local fp, _, ff = dock.hdrTxt:GetFont()
        fontPath = fp or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        fontFlags = ff
        pcall(dock.hdrTxt.SetFont, dock.hdrTxt, fontPath, 11, fontFlags)
    end
    local titleW = MeasureUnboundedWidth(dock.hdrTxt, dock.hdrBtn, dock.toggleTxt)
    -- 2px left inset + 10px left pad + titleW + 10px clearance + toggleW + 8px right pad + 2px right inset + 6px buffer
    local neededW = math.ceil(math.max(titleW + 56, titleW + toggleW + 38))
    local finalW = math.max(minWidth, math.min(maxWidth, neededW))
    dock:SetWidth(finalW)

    -- If header text is still wider than finalW allows, step font size down slightly so it never clips into [-]
    if dock.hdrTxt and fontPath and dock.hdrTxt.SetFont then
        local availTitleW = math.max(120, finalW - (math.ceil(toggleW) + 38))
        for _, sz in ipairs({ 11, 10, 9 }) do
            pcall(dock.hdrTxt.SetFont, dock.hdrTxt, fontPath, sz, fontFlags)
            local curW = MeasureUnboundedWidth(dock.hdrTxt, dock.hdrBtn, dock.toggleTxt)
            if curW <= availTitleW then break end
        end
    end

    LayoutDockFooterButtons(dock)
end

function WT:AttachQuestieDockPosition()
    local dock = WT.questieDock
    if not dock then return end

    local anchorFrame, anchorLabel = WT:FindQuestTrackerAnchor()
    dock.anchorLabel = anchorLabel
    dock:ClearAllPoints()

    if anchorFrame then
        local w = anchorFrame.GetWidth and anchorFrame:GetWidth() or 248
        if w < 240 then w = 248 end
        if w > 320 then w = 320 end
        dock.baseWidth = w
        dock:SetPoint("BOTTOMRIGHT", anchorFrame, "TOPRIGHT", 0, 4)
    else
        dock.baseWidth = 248
        dock:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -220)
    end
    UpdateQuestieDockWidth(dock)
end

-- Zero-conflict ForeverWaves standalone bridge helper (Profession Gate Notifications stay owned by WOWEngine)
local function GetStandaloneForeverWaves()
    if type(_G.WOWEngineModules) ~= "table" then return nil end
    local fwMod = _G.WOWEngineModules["ForeverWaves"]
    if type(fwMod) == "table" and fwMod.loaded and fwMod.standalone and type(fwMod.api) == "table" then
        return fwMod.api
    end
    return nil
end

function WT:InitQuestieDock()
    local fw = GetStandaloneForeverWaves()
    if fw and fw.WavePlannerUI and type(fw.WavePlannerUI.InitQuestieDock) == "function" then
        if WT.questieDock then WT.questieDock:Hide() end
        pcall(fw.WavePlannerUI.InitQuestieDock, fw.WavePlannerUI)
        return
    end
    local ws = NS:GetWaveState()
    if not ws.dockQuestieHeader then
        if WT.questieDock then WT.questieDock:Hide() end
        return
    end

    if not WT.questieDock then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local dock = CreateFrame("Frame", "WOWEngineQuestieHeading", UIParent, template)
        dock:SetSize(248, 26)
        dock:SetFrameStrata("MEDIUM")
        dock:SetFrameLevel(30)
        dock:SetClampedToScreen(true)
        dock:EnableMouse(true)
        ApplyBlueGoldBackdrop(dock, 0.90, { kind = "hud" })

        -- Clickable Header Bar ("WOWEngine: Wave X (Lv Y)")
        local hdrBtn = CreateFrame("Button", nil, dock)
        hdrBtn:SetPoint("TOPLEFT", 2, -2)
        hdrBtn:SetPoint("TOPRIGHT", -2, -2)
        hdrBtn:SetHeight(22)
        hdrBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        dock.hdrBtn = hdrBtn

        local hdrBg = hdrBtn:CreateTexture(nil, "BACKGROUND")
        hdrBg:SetAllPoints(hdrBtn)
        hdrBg:SetColorTexture(0.06, 0.17, 0.36, 0.92)

        local toggleTxt = hdrBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        toggleTxt:SetPoint("RIGHT", hdrBtn, "RIGHT", -8, 0)
        toggleTxt:SetJustifyH("RIGHT")
        if toggleTxt.SetWordWrap then toggleTxt:SetWordWrap(false) end
        dock.toggleTxt = toggleTxt

        local hdrTxt = hdrBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hdrTxt:SetPoint("LEFT", hdrBtn, "LEFT", 10, 0)
        hdrTxt:SetPoint("RIGHT", toggleTxt, "LEFT", -8, 0)
        hdrTxt:SetJustifyH("LEFT")
        if hdrTxt.SetWordWrap then hdrTxt:SetWordWrap(false) end
        if hdrTxt.SetMaxLines then hdrTxt:SetMaxLines(1) end
        dock.hdrTxt = hdrTxt

        hdrBtn:SetScript("OnClick", function(self, btn)
            if btn == "RightButton" then
                WT:ShowUI()
            else
                local curWs = NS:GetWaveState()
                curWs.questieHeaderCollapsed = not curWs.questieHeaderCollapsed
                WT:RefreshQuestieDock()
            end
        end)

        hdrBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            local wIdx, tLv = WT:GetCurrentWaveInfo()
            local pNum, pShort, pName = WT:GetActivePhaseInfo(wIdx, tLv)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("|cff00aeffWOWEngine|r Compact Wave & Phase Tracker")
            GameTooltip:AddLine(string.format("|cff4dc3ffPhase %d (%s)|r • |cffffd100Wave %d|r (Gate Lv %d)", pNum, pName, wIdx, tLv), 1.0, 0.85, 0.2)
            GameTooltip:AddLine("|cffffffffLeft-Click:|r Expand / Collapse Wave Milestones", 0.85, 0.85, 0.85)
            GameTooltip:AddLine("|cffffffffRight-Click:|r Open Full Wave & Phase Checklist", 0.85, 0.85, 0.85)
            GameTooltip:Show()
        end)
        hdrBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        -- Collapsible Body (FU-090 Wave Planner 2.0 Auto-Targeting 3-Line HUD + Quick Footer)
        local body = CreateFrame("Frame", nil, dock)
        body:SetPoint("TOPLEFT", 4, -26)
        body:SetPoint("BOTTOMRIGHT", -4, 4)
        dock.body = body

        -- Line 1: Active target character + [Pin] / [Auto] toggle button
        local bPin = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
        bPin:SetSize(46, 18)
        bPin:SetPoint("TOPRIGHT", body, "TOPRIGHT", -4, -3)
        FitDockButtonText(bPin, "Auto")
        bPin:SetScript("OnClick", function()
            if NS.WavePlanner and type(NS.WavePlanner.GetPlanDB) == "function" then
                local pdb = NS.WavePlanner:GetPlanDB()
                if type(pdb) == "table" and type(pdb.planConfig) == "table" then
                    pdb.planConfig.pinMyGroup = not (pdb.planConfig.pinMyGroup == true)
                    WT:RefreshQuestieDock()
                    if WT.frame and WT.frame:IsShown() then WT:RefreshUI() end
                end
            end
        end)
        bPin:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("|cff00aeffHUD Group Targeting|r")
            GameTooltip:AddLine("|cff00ff88Auto:|r Targets the lowest incomplete Group -> Wave -> Phase.", 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("|cffffd100Pin:|r Locks HUD to your currently logged-in character's Group.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        bPin:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        dock.bPin = bPin

        local focusTxt = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        focusTxt:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -5)
        focusTxt:SetPoint("RIGHT", bPin, "LEFT", -4, 0)
        focusTxt:SetJustifyH("LEFT")
        if focusTxt.SetWordWrap then focusTxt:SetWordWrap(false) end
        if focusTxt.SetMaxLines then focusTxt:SetMaxLines(1) end
        dock.focusTxt = focusTxt

        -- Line 2: Active phase requirement / delta
        local deltaTxt = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        deltaTxt:SetPoint("TOPLEFT", focusTxt, "BOTTOMLEFT", 0, -4)
        deltaTxt:SetPoint("RIGHT", body, "RIGHT", -6, 0)
        deltaTxt:SetJustifyH("LEFT")
        if deltaTxt.SetWordWrap then deltaTxt:SetWordWrap(false) end
        if deltaTxt.SetMaxLines then deltaTxt:SetMaxLines(1) end
        dock.deltaTxt = deltaTxt

        -- Line 3: Visual Group Roll-Up Bar + Roster Progress
        local barBg = CreateFrame("Frame", nil, body)
        barBg:SetHeight(15)
        barBg:SetPoint("TOPLEFT", deltaTxt, "BOTTOMLEFT", 0, -5)
        barBg:SetPoint("TOPRIGHT", body, "TOPRIGHT", -6, -42)
        local bgTex = barBg:CreateTexture(nil, "BACKGROUND")
        bgTex:SetAllPoints(barBg)
        if bgTex.SetColorTexture then bgTex:SetColorTexture(0.05, 0.10, 0.20, 0.92) end
        local fillTex = barBg:CreateTexture(nil, "ARTWORK")
        fillTex:SetPoint("TOPLEFT", barBg, "TOPLEFT", 1, -1)
        fillTex:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 1, 1)
        fillTex:SetWidth(2)
        if fillTex.SetColorTexture then fillTex:SetColorTexture(0.14, 0.62, 0.28, 0.92) end
        local barTxt = barBg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        barTxt:SetAllPoints(barBg)
        barTxt:SetJustifyH("CENTER")
        if barTxt.SetWordWrap then barTxt:SetWordWrap(false) end
        dock.rollupBar = barBg
        dock.rollupFill = fillTex
        dock.rollupTxt = barTxt

        local bFull = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
        bFull:SetSize(74, 20)
        FitDockButtonText(bFull, "Wave")
        bFull:SetScript("OnClick", function() WT:ShowUI("groups") end)
        dock.bFull = bFull

        local bTrain = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
        bTrain:SetSize(74, 20)
        FitDockButtonText(bTrain, "Gantt")
        bTrain:SetScript("OnClick", function()
            if NS.WaveGantt and type(NS.WaveGantt.Toggle) == "function" then
                NS.WaveGantt:Toggle()
            else
                WT:ShowUI("matrix")
            end
        end)
        dock.bTrain = bTrain

        local bSetup = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
        bSetup:SetSize(64, 20)
        FitDockButtonText(bSetup, "Plan")
        bSetup:SetScript("OnClick", function()
            if NS.WavePlanner and type(NS.WavePlanner.OpenPlanWizard) == "function" then
                NS.WavePlanner:OpenPlanWizard()
            elseif NS.Onboarding and NS.Onboarding.Show then
                NS.Onboarding:Show(1)
            end
        end)
        dock.bSetup = bSetup

        LayoutDockFooterButtons(dock)
        WT.questieDock = dock
    end

    WT:AttachQuestieDockPosition()
    WT:RefreshQuestieDock()
    WT.questieDock:Show()
end

local questieDockRefreshPending = false
function WT:ScheduleQuestieDockRefresh()
    local fw = GetStandaloneForeverWaves()
    if fw and fw.WavePlannerUI and type(fw.WavePlannerUI.ScheduleQuestieDockRefresh) == "function" then
        pcall(fw.WavePlannerUI.ScheduleQuestieDockRefresh, fw.WavePlannerUI)
        return
    end
    if questieDockRefreshPending then return end
    questieDockRefreshPending = true
    local function doRefresh()
        questieDockRefreshPending = false
        pcall(WT.RefreshQuestieDock, WT)
        if WT.frame and WT.frame.IsShown and WT.frame:IsShown() then
            pcall(WT.RefreshUI, WT)
        end
        if NS.WaveGantt and NS.WaveGantt.frame and NS.WaveGantt.frame.IsShown and NS.WaveGantt.frame:IsShown() then
            pcall(NS.WaveGantt.Refresh, NS.WaveGantt)
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.25, doRefresh)
    else
        doRefresh()
    end
end

function WT:RefreshQuestieDock()
    local fw = GetStandaloneForeverWaves()
    if fw and fw.WavePlannerUI and type(fw.WavePlannerUI.RefreshQuestieDock) == "function" then
        if WT.questieDock then WT.questieDock:Hide() end
        pcall(fw.WavePlannerUI.RefreshQuestieDock, fw.WavePlannerUI)
        return
    end
    local ws = (NS and type(NS.GetWaveState) == "function") and NS:GetWaveState() or nil
    if type(ws) ~= "table" or not ws.dockQuestieHeader then
        if WT.questieDock then WT.questieDock:Hide() end
        return
    end
    if not WT.questieDock then return end

    WT:AttachQuestieDockPosition()
    local dock = WT.questieDock
    local collapsed = ws.questieHeaderCollapsed and true or false

    local hud = (NS.WavePlanner and type(NS.WavePlanner.ResolveAutoHudTarget) == "function")
        and NS.WavePlanner:ResolveAutoHudTarget() or nil

    if hud and hud.group then
        local g = hud.group
        local wIdx = hud.wave or 1
        local wMeta = hud.waveMeta or { gateLv = 15, profGate = 75 }
        local ph = hud.phase or { id = "P1.1", short = "Lv5", label = "Start" }
        local gReady = (g.waveReady and g.waveReady[wIdx]) or 0
        local gTotal = #(g.chars or {})
        local gPct = (g.wavePct and g.wavePct[wIdx]) or 0
        local rReady = (hud.snapshot and hud.snapshot.rosterWaveReady and hud.snapshot.rosterWaveReady[wIdx]) or 0
        local rTotal = (hud.snapshot and hud.snapshot.totalChars) or gTotal

        if dock.hdrTxt then
            dock.hdrTxt:SetText(string.format("|cff00aeffWOWEngine|r |cffffd100%s|r • |cff4dc3ffW%d %s|r (%d/%d)",
                tostring(g.short or "G1"), wIdx, tostring(ph.id or "P1.1"), gReady, gTotal))
        end
        if dock.toggleTxt then
            dock.toggleTxt:SetText(collapsed and "|cffffd100[+]|r" or "|cffaaaaaa[-]|r")
        end
        UpdateQuestieDockWidth(dock)

        if collapsed then
            if dock.body then dock.body:Hide() end
            dock:SetHeight(26)
            return
        end

        if dock.body then dock.body:Show() end
        if dock.bPin then
            FitDockButtonText(dock.bPin, hud.pinMyGroup and "|cffffd100Pin|r" or "Auto")
        end

        local fc = hud.focusChar
        if dock.focusTxt then
            if fc and fc.isLive then
                dock.focusTxt:SetText(string.format("|cff00ff88>|r |cffffffff%s|r (You) • Lv%d/%d",
                    tostring(fc.name or "?"), tonumber(fc.level) or 1, tonumber(wMeta.gateLv) or 15))
            elseif fc then
                dock.focusTxt:SetText(string.format("|cffffd100Switch ->|r |cffffffff%s|r (%s W%d %s)",
                    tostring(fc.name or "?"), tostring(g.short or "G1"), wIdx, tostring(ph.id or "")))
            else
                dock.focusTxt:SetText("|cff00ff00All Groups Complete!|r")
            end
        end

        if dock.deltaTxt then
            local pr = fc and ph and fc.phaseResults and fc.phaseResults[ph.id]
            if pr and type(pr.missing) == "table" and #pr.missing > 0 then
                dock.deltaTxt:SetText("|cffffaa44Next:|r " .. tostring(pr.missing[1]))
            elseif pr and pr.done then
                dock.deltaTxt:SetText("|cff00ff88" .. tostring(ph.id) .. " Complete!|r")
            else
                dock.deltaTxt:SetText("|cffaaaaaa" .. tostring(ph.label or "") .. "|r")
            end
        end

        if dock.rollupBar and dock.rollupFill and dock.rollupTxt then
            local barW = math.max(120, (dock:GetWidth() or 264) - 20)
            local fillW = math.max(2, math.floor((barW - 2) * (math.max(0, math.min(100, gPct)) / 100)))
            dock.rollupFill:SetWidth(fillW)
            if dock.rollupFill.SetColorTexture then
                if gPct >= 100 then
                    dock.rollupFill:SetColorTexture(0.12, 0.68, 0.24, 0.92)
                elseif gPct >= 50 then
                    dock.rollupFill:SetColorTexture(0.82, 0.62, 0.12, 0.90)
                else
                    dock.rollupFill:SetColorTexture(0.14, 0.48, 0.80, 0.90)
                end
            end
            dock.rollupTxt:SetText(string.format("%s W%d: %d%%  |  Roster W%d: %d/%d",
                tostring(g.short or "G1"), wIdx, gPct, wIdx, rReady, rTotal))
        end

        dock:SetHeight(114)
        LayoutDockFooterButtons(dock)
        return
    end

    -- Fallback if WavePlanner not initialized
    local waveIdx, targetLevel, ready, behind = WT:GetWaveRosterStatus()
    local pLevel = GetPlayerLevelSafe()
    local _, phaseShort = WT:GetActivePhaseInfo(waveIdx, targetLevel)
    if dock.hdrTxt then
        dock.hdrTxt:SetText(string.format("|cff00aeffWOWEngine|r |cff4dc3ff%s|r • |cffffd100W%d|r (Lv%d/%d | %d/%d)",
            tostring(phaseShort or "P1"), waveIdx, pLevel, targetLevel, #(ready or {}), #(ready or {}) + #(behind or {})))
    end
    if dock.toggleTxt then
        dock.toggleTxt:SetText(collapsed and "|cffffd100[+]|r" or "|cffaaaaaa[-]|r")
    end
    UpdateQuestieDockWidth(dock)
    if collapsed then
        if dock.body then dock.body:Hide() end
        dock:SetHeight(26)
        return
    end
    if dock.body then dock.body:Show() end
    dock:SetHeight(114)
    LayoutDockFooterButtons(dock)
end

-- ==========================================
-- WAVE GATE SNOOZE POPUP
-- ==========================================
function WT:ShowGatePrompt(forceShow)
    local waveIdx, targetLevel, ready, behind = WT:GetWaveRosterStatus()
    local playerLevel = UnitLevel("player") or 1
    if not forceShow then
        if playerLevel < targetLevel then return end
        local snoozed = WT:IsSnoozed()
        if snoozed then return end
    end

    if (not force) and NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup() then
        return
    end

    if not WT.gatePrompt then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineWaveGatePrompt", UIParent, template)
        f:SetSize(430, 215)
        f:SetPoint("TOP", UIParent, "TOP", 0, -110)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f, 0.97)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineWaveGatePrompt")
        end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Wave Gate Reached!|r")

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
        body:SetWidth(398)
        body:SetJustifyH("LEFT")
        f.body = body

        local bSnooze30 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bSnooze30:SetSize(96, 24)
        bSnooze30:SetPoint("BOTTOMLEFT", 14, 14)
        bSnooze30:SetText("Snooze 30m")
        bSnooze30:SetScript("OnClick", function() WT:Snooze(30) end)

        local bSnooze120 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bSnooze120:SetSize(96, 24)
        bSnooze120:SetPoint("LEFT", bSnooze30, "RIGHT", 6, 0)
        bSnooze120:SetText("Snooze 2h")
        bSnooze120:SetScript("OnClick", function() WT:Snooze(120) end)

        local bOpenWave = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bOpenWave:SetSize(110, 24)
        bOpenWave:SetPoint("LEFT", bSnooze120, "RIGHT", 6, 0)
        bOpenWave:SetText("Open Checklist")
        bOpenWave:SetScript("OnClick", function()
            f:Hide()
            WT:ShowUI()
        end)

        local bNextWave = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bNextWave:SetSize(92, 24)
        bNextWave:SetPoint("BOTTOMRIGHT", -14, 14)
        bNextWave:SetText("Next Wave")
        bNextWave:SetScript("OnClick", function()
            WT:AdvanceWave()
            f:Hide()
        end)

        WT.gatePrompt = f
    end

    local nextAltHint = "All of your tracked alts have reached Wave " .. waveIdx .. "! Click Next Wave to advance."
    if #behind > 0 then
        local names = {}
        for i = 1, math.min(4, #behind) do
            table.insert(names, string.format("%s (Lv%d)", behind[i].name, behind[i].level or 0))
        end
        nextAltHint = "Your alts still leveling in Wave " .. waveIdx .. " (" .. #behind .. "): |cffffd100" .. table.concat(names, ", ") .. "|r"
    end

    WT.gatePrompt.body:SetText(string.format(
        "|cff00ff00%s|r reached |cffffd100Level %d|r (Wave %d Gate: Lv %d).\n\nYour Own Alts Progress: |cff00ff00%d Ready|r / |cffff9900%d Remaining|\n%s\n\nTip: Visit a mailbox to run |cffffd100/hordeship|r before rotating to your next alt.",
        C.GetPlayerName() or "Player", playerLevel, waveIdx, targetLevel, #ready, #behind, nextAltHint
    ))

    WT.gatePrompt:Show()
    WT.gatePrompt:Raise()
end

-- ==========================================
-- FULL QUESTIE CHECKLIST & WAVE SYNC WINDOW (/he wave)
-- ==========================================
local wtCbCounter = 0

local FALLBACK_CLASS_COLORS = {
    WARRIOR     = "ffc79c6e",
    PALADIN     = "fff58cba",
    HUNTER      = "ffabd473",
    ROGUE       = "fffff569",
    PRIEST      = "ffffffff",
    DEATHKNIGHT = "ffc41f3b",
    SHAMAN      = "ff0070de",
    MAGE        = "ff69ccf0",
    WARLOCK     = "ff9482c9",
    MONK        = "ff00ff96",
    DRUID       = "ffff7d0a",
    DEMONHUNTER = "ffa330c9",
    EVOKER      = "ff33937f",
}

local function GetClassColorHex(classToken)
    local tok = string.upper(tostring(classToken or ""))
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[tok] then
        local c = RAID_CLASS_COLORS[tok]
        if c.colorStr then return c.colorStr end
        return string.format("ff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
    end
    return FALLBACK_CLASS_COLORS[tok] or "ffffd100"
end

local PHASE_MATRIX_TITLES = {
    [1] = "P1: Starter",
    [2] = "P2: Mid-Tier",
    [3] = "P3: Pre-Raid",
    [4] = "P4: Raid/BIS",
}

local function GetChecklistLabelById(checkId)
    if type(WT.CHECKLIST) ~= "table" or type(checkId) ~= "string" then return tostring(checkId or "") end
    for _, item in ipairs(WT.CHECKLIST) do
        if type(item) == "table" and item.id == checkId and type(item.label) == "string" then
            return item.label
        end
    end
    return checkId
end

local function ComputeCharacterPhasePercentsAndDetails(charInfo, ws, waveNum, gateLv)
    local safeChar = (type(charInfo) == "table") and charInfo or {}
    local lv = tonumber(safeChar.level) or 1
    local maxProf = 0
    local profCount = 0
    local maxedProfCount = 0
    if type(safeChar.professions) == "table" then
        for _, r in pairs(safeChar.professions) do
            profCount = profCount + 1
            local nr = tonumber(r) or 0
            if nr > maxProf then maxProf = nr end
            if nr >= 300 then maxedProfCount = maxedProfCount + 1 end
        end
    end

    local charName = tostring(safeChar.name or "?")
    local cKey = (C and type(C.CanonicalCharKey) == "function" and C.CanonicalCharKey(charName)) or string.lower(charName)
    local checks = (type(ws) == "table" and type(ws.completedChecklist) == "table" and type(ws.completedChecklist[cKey]) == "table")
        and ws.completedChecklist[cKey] or {}

    local function countChecks(ids)
        if type(ids) ~= "table" or #ids == 0 then return 0 end
        local done = 0
        for _, id in ipairs(ids) do
            if checks[id] then done = done + 1 end
        end
        return done / #ids
    end

    local clamp01 = function(x) return math.max(0, math.min(1, x)) end

    local p1Checks = { "lv5_profs", "lv10_class", "lv15_novice", "lv20_craft", "lv25_legacy" }
    local p2Checks = { "lv35_exp", "lv45_legacy" }
    local p3Checks = { "lv60_legacy" }
    local p4Checks = { "lv60_legacy" }

    -- Phase 1: Starter / Cap (Lv 25 + Prof 150 + Wave 1 milestones)
    local p1 = math.floor(100 * (0.50 * clamp01(lv / 25) + 0.30 * clamp01(maxProf / 150) + 0.20 * countChecks(p1Checks)) + 0.5)
    if lv >= 25 and maxProf >= 150 then p1 = 100 end

    -- Phase 2: Mid-Tier (Lv 45 + Prof 225 + Wave 2 milestones)
    local p2 = math.floor(100 * (0.50 * clamp01((lv - 25) / 20) + 0.30 * clamp01((maxProf - 150) / 75) + 0.20 * countChecks(p2Checks)) + 0.5)
    if lv >= 45 and maxProf >= 225 then p2 = 100 end

    -- Phase 3: Endgame / Pre-Raid (Lv 60 + Prof 300 + Wave 3 milestone)
    local p3 = math.floor(100 * (0.55 * clamp01((lv - 45) / 15) + 0.30 * clamp01((maxProf - 225) / 75) + 0.15 * countChecks(p3Checks)) + 0.5)
    if lv >= 60 and maxProf >= 300 then p3 = 100 end

    -- Phase 4: Raid / BIS (Lv 60 + 2x Prof 300 + Endgame Checklist)
    local p4 = math.floor(100 * (0.40 * clamp01((lv - 55) / 5) + 0.30 * clamp01(maxedProfCount / 2) + 0.30 * countChecks(p4Checks)) + 0.5)
    if lv >= 60 and maxedProfCount >= 2 and checks["lv60_legacy"] then p4 = 100 end

    local classHex = GetClassColorHex(safeChar.class)
    local function buildDetail(phaseIdx, pctVal, reqLv, reqProf, reqMaxedProfs, checkIds)
        local missing = {}
        local completed = {}
        local pClamped = math.max(0, math.min(100, tonumber(pctVal) or 0))

        if lv >= reqLv then
            table.insert(completed, string.format("Level %d/%d", lv, reqLv))
        elseif pClamped < 100 then
            table.insert(missing, string.format("Reach Lv %d (have Lv %d, need +%d)", reqLv, lv, reqLv - lv))
        end

        if reqMaxedProfs and reqMaxedProfs > 0 then
            if maxedProfCount >= reqMaxedProfs then
                table.insert(completed, string.format("%d/%d Primary Professions at 300", maxedProfCount, reqMaxedProfs))
            elseif pClamped < 100 then
                table.insert(missing, string.format("Max %d Primary Professions to 300 (have %d/%d, highest %d)", reqMaxedProfs, maxedProfCount, reqMaxedProfs, maxProf))
            end
        elseif reqProf and reqProf > 0 then
            if maxProf >= reqProf then
                table.insert(completed, string.format("Profession Skill %d/%d", maxProf, reqProf))
            elseif pClamped < 100 then
                if profCount == 0 then
                    table.insert(missing, string.format("Learn primary professions & reach Skill %d (current 0)", reqProf))
                else
                    table.insert(missing, string.format("Raise Profession Skill to %d (highest %d, need +%d)", reqProf, maxProf, reqProf - maxProf))
                end
            end
        end

        if type(checkIds) == "table" then
            for _, cid in ipairs(checkIds) do
                local lbl = GetChecklistLabelById(cid)
                if checks[cid] then
                    table.insert(completed, lbl)
                elseif pClamped < 100 then
                    table.insert(missing, lbl)
                end
            end
        end

        return {
            charName = charName,
            classHex = classHex,
            level = lv,
            waveNum = tonumber(waveNum) or 1,
            gateLv = tonumber(gateLv) or reqLv,
            phaseIdx = phaseIdx,
            phaseTitle = PHASE_MATRIX_TITLES[phaseIdx] or ("Phase " .. tostring(phaseIdx)),
            pct = pClamped,
            missing = missing,
            completed = completed,
        }
    end

    local details = {
        [1] = buildDetail(1, p1, 25, 150, 0, p1Checks),
        [2] = buildDetail(2, p2, 45, 225, 0, p2Checks),
        [3] = buildDetail(3, p3, 60, 300, 0, p3Checks),
        [4] = buildDetail(4, p4, 60, 300, 2, p4Checks),
    }

    return p1, p2, p3, p4, details
end

-- Anchor Wave & Phases matrix tooltip cleanly outside WT.frame so it never covers neighboring headers or bars
local function AnchorWaveMatrixTooltipOutside(owner)
    if not GameTooltip or not owner then return end
    local mf = WT.frame
    if mf and type(mf.GetRight) == "function" and type(mf.GetLeft) == "function" and UIParent and type(UIParent.GetWidth) == "function" then
        local okR, mRight = pcall(mf.GetRight, mf)
        local okW, uiW = pcall(UIParent.GetWidth, UIParent)
        local okS, mScale = pcall(mf.GetEffectiveScale, mf)
        local okUS, uScale = pcall(UIParent.GetEffectiveScale, UIParent)
        local scaleRatio = (okS and okUS and type(mScale) == "number" and type(uScale) == "number" and uScale > 0) and (mScale / uScale) or 1
        local rightPx = (okR and type(mRight) == "number") and (mRight * scaleRatio) or nil
        local screenW = (okW and type(uiW) == "number") and uiW or nil

        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        if rightPx and screenW and (rightPx + 320) <= screenW then
            GameTooltip:SetPoint("TOPLEFT", mf, "TOPRIGHT", 8, -4)
        else
            GameTooltip:SetPoint("TOPRIGHT", mf, "TOPLEFT", -8, -4)
        end
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT", 12, 0)
end

local function ShowWavePhaseCellTooltip(bar)
    if not GameTooltip or type(bar) ~= "table" or type(bar.tooltipData) ~= "table" then return end
    local d = bar.tooltipData
    AnchorWaveMatrixTooltipOutside(bar)
    GameTooltip:ClearLines()

    local cHex = tostring(d.classHex or "ffffd100")
    local pct = tonumber(d.pct) or 0
    local pctColor = (pct >= 100) and "|cff00ff00" or ((pct >= 50) and "|cffffd100" or "|cff00aeff")
    GameTooltip:AddLine(string.format("|c%s%s|r  —  |cffffd100%s|r", cHex, tostring(d.charName or "?"), tostring(d.phaseTitle or "Phase")))
    GameTooltip:AddLine(string.format("Wave %d (Gate Lv %d)  •  Progress: %s%d%%|r",
        tonumber(d.waveNum) or 1, tonumber(d.gateLv) or 25, pctColor, pct), 0.85, 0.92, 1.0)

    local missing = (type(d.missing) == "table") and d.missing or {}
    local completed = (type(d.completed) == "table") and d.completed or {}

    GameTooltip:AddLine(" ")
    if pct >= 100 or #missing == 0 then
        GameTooltip:AddLine("|cff00ff00Complete (0 missing)|r", 0.2, 1.0, 0.35)
    else
        GameTooltip:AddLine(string.format("Missing Objectives (%d):", #missing), 1.0, 0.82, 0.1)
        for i = 1, math.min(10, #missing) do
            GameTooltip:AddLine("  |cffff8800•|r " .. tostring(missing[i] or ""), 1.0, 0.94, 0.78, true)
        end
        if #missing > 10 then
            GameTooltip:AddLine(string.format("  ...and %d more", #missing - 10), 0.75, 0.75, 0.75)
        end
    end

    if #completed > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format("Completed (%d):", #completed), 0.45, 0.90, 0.55)
        for i = 1, math.min(6, #completed) do
            GameTooltip:AddLine("  |cff00ff00•|r " .. tostring(completed[i] or ""), 0.72, 0.95, 0.75, true)
        end
        if #completed > 6 then
            GameTooltip:AddLine(string.format("  ...and %d more", #completed - 6), 0.65, 0.85, 0.65)
        end
    end

    GameTooltip:Show()
end

local function CreateMiniPhaseBar(parent, width, height)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, height)
    bar:EnableMouse(true)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    if bg.SetColorTexture then bg:SetColorTexture(0.03, 0.07, 0.15, 0.92) end
    bar.bg = bg

    local border = bar:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    if border.SetColorTexture then border:SetColorTexture(0.28, 0.45, 0.72, 0.45) end
    bar.border = border

    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    bar.fill = fill

    local txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", bar, "CENTER", 0, 0)
    bar.txt = txt
    bar.fullW = width - 2

    bar:SetScript("OnEnter", function(self)
        if self.border and self.border.SetColorTexture then
            self.border:SetColorTexture(0.95, 0.78, 0.18, 0.95)
        end
        pcall(ShowWavePhaseCellTooltip, self)
    end)
    bar:SetScript("OnLeave", function(self)
        if self.border and self.border.SetColorTexture then
            self.border:SetColorTexture(0.28, 0.45, 0.72, 0.45)
        end
        if GameTooltip then
            if type(GameTooltip.ClearLines) == "function" then pcall(GameTooltip.ClearLines, GameTooltip) end
            if type(GameTooltip.Hide) == "function" then pcall(GameTooltip.Hide, GameTooltip) end
        end
    end)

    return bar
end

local function UpdateMiniPhaseBar(bar, pct, tooltipData)
    if type(bar) ~= "table" then return end
    bar.tooltipData = (type(tooltipData) == "table") and tooltipData or nil
    local p = math.max(0, math.min(100, tonumber(pct) or 0))
    local fillW = math.max(1, math.floor((bar.fullW or 86) * (p / 100)))
    bar.fill:SetWidth(fillW)
    if p <= 0 then
        bar.fill:Hide()
        bar.txt:SetText("|cff777777--|r")
    else
        bar.fill:Show()
        if p >= 100 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
            bar.txt:SetText("|cffffffff100%|r")
        elseif p >= 50 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
            bar.txt:SetText("|cffffffff" .. p .. "%|r")
        else
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.48, 0.78, 0.88) end
            bar.txt:SetText("|cffffffff" .. p .. "%|r")
        end
    end
end

function WT:SetWaveTrackerTab(tabId)
    local f = WT.frame
    if not f then return end
    if tabId == "matrix" or tabId == "checklist" or tabId == "groups" then
        WT.activeTab = tabId
    else
        WT.activeTab = "groups"
    end

    if f.groupsPanel then f.groupsPanel:Hide() end
    if f.checklistPanel then f.checklistPanel:Hide() end
    if f.matrixPanel then f.matrixPanel:Hide() end

    if WT.activeTab == "groups" then
        f:SetSize(760, 585)
        if f.groupsPanel then f.groupsPanel:Show() end
        if f.tabGroupsBtn then f.tabGroupsBtn:SetText("|cffffd100Groups & Waves|r") end
        if f.tabChecklistBtn then f.tabChecklistBtn:SetText("Checklist") end
        if f.tabMatrixBtn then f.tabMatrixBtn:SetText("Phase Matrix") end
        WT:RefreshGroupsDashboard()
    elseif WT.activeTab == "matrix" then
        if NS and type(NS.CloseOtherMatrices) == "function" then
            NS:CloseOtherMatrices("wave")
        end
        f:SetSize(760, 585)
        f.matrixPanel:Show()
        if f.tabGroupsBtn then f.tabGroupsBtn:SetText("Groups & Waves") end
        if f.tabChecklistBtn then f.tabChecklistBtn:SetText("Checklist") end
        if f.tabMatrixBtn then f.tabMatrixBtn:SetText("|cffffd100Phase Matrix|r") end
        WT:RefreshWavePhaseMatrix()
    else
        f:SetSize(760, 585)
        f.checklistPanel:Show()
        if f.tabGroupsBtn then f.tabGroupsBtn:SetText("Groups & Waves") end
        if f.tabChecklistBtn then f.tabChecklistBtn:SetText("|cffffd100Checklist|r") end
        if f.tabMatrixBtn then f.tabMatrixBtn:SetText("Phase Matrix") end
    end
end

-- FU-090 View A: Upgraded Group x Wave x Phase Dashboard (Groups of 4 + Auto Roll-Ups)
function WT:RefreshGroupsDashboard()
    local f = WT.frame
    if not f or not f.groupsScrollChild or not NS.WavePlanner then return end

    local snap = NS.WavePlanner:ComputePlanSnapshot()
    local db = snap.db
    local groups = snap.groups or {}
    local activeFilter = (db and db.planConfig and tonumber(db.planConfig.activeGroupFilter)) or 0
    local waveView = tonumber(WT.dashboardWaveView) or 0 -- 0 = Auto (each group's active wave), 1..5 = specific wave

    -- Update Group Filter Pills
    for idx, pill in ipairs(f.groupPills or {}) do
        if idx == 1 then
            local sel = (activeFilter == 0)
            pill:SetText((sel and "|cff00ff00* |r" or "") .. "All (" .. tostring(#groups) .. ")")
            pill:Show()
        else
            local g = groups[idx - 1]
            if g then
                local sel = (activeFilter == g.index)
                pill:SetText(string.format("%s%s %d%%", sel and "|cff00ff00*|r" or "", tostring(g.short or ("G" .. g.index)), tonumber(g.overallPct) or 0))
                pill:Show()
            else
                pill:Hide()
            end
        end
    end

    -- Update Wave View Pills
    for idx, wp in ipairs(f.wavePills or {}) do
        local wVal = idx - 1
        local sel = (waveView == wVal)
        local lbl = (wVal == 0) and "Auto" or ("W" .. tostring(wVal))
        wp:SetText(sel and ("|cffffd100[" .. lbl .. "]|r") or lbl)
    end

    local child = f.groupsScrollChild
    f.groupCards = f.groupCards or {}
    f.groupCharRows = f.groupCharRows or {}
    local cardUsed, rowUsed = 0, 0
    local curY = 2

    for _, g in ipairs(groups) do
        if activeFilter == 0 or activeFilter == g.index then
            local showWave = (waveView > 0) and waveView or (g.activeWave or 1)
            local wPct = (g.wavePct and g.wavePct[showWave]) or 0
            local wReady = (g.waveReady and g.waveReady[showWave]) or 0
            local gExpanded = not (db and db.dashCollapsed and db.dashCollapsed[g.index] == true)

            cardUsed = cardUsed + 1
            local hdr = f.groupCards[cardUsed]
            if not hdr then
                hdr = CreateFrame("Button", nil, child)
                hdr:SetHeight(28)
                local bg = hdr:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(hdr)
                hdr.bg = bg
                local fill = hdr:CreateTexture(nil, "ARTWORK")
                fill:SetPoint("TOPLEFT", hdr, "TOPLEFT", 1, -1)
                fill:SetPoint("BOTTOMLEFT", hdr, "BOTTOMLEFT", 1, 1)
                hdr.fill = fill
                local txt = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                txt:SetPoint("LEFT", 10, 0)
                txt:SetPoint("RIGHT", -96, 0)
                txt:SetJustifyH("LEFT")
                hdr.txt = txt
                local rollTxt = hdr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                rollTxt:SetPoint("RIGHT", -8, 0)
                rollTxt:SetJustifyH("RIGHT")
                hdr.rollTxt = rollTxt
                f.groupCards[cardUsed] = hdr
            end
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
            hdr:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
            if hdr.bg.SetColorTexture then hdr.bg:SetColorTexture(0.06, 0.14, 0.28, 0.94) end
            hdr.fill:SetWidth(math.max(2, math.floor(690 * (wPct / 100))))
            if hdr.fill.SetColorTexture then
                if wPct >= 100 then hdr.fill:SetColorTexture(0.10, 0.44, 0.20, 0.55)
                else hdr.fill:SetColorTexture(0.14, 0.34, 0.62, 0.45) end
            end
            hdr.txt:SetText(string.format("%s |cffffd100%s|r |cffaaaaaa(%s)|r",
                gExpanded and "[-]" or "[+]", tostring(g.name), tostring(g.role or "")))
            hdr.rollTxt:SetText(string.format("|cff00ff88W%d: %d%% (%d/%d)|r", showWave, wPct, wReady, #(g.chars or {})))
            hdr:SetScript("OnClick", function()
                if db then
                    db.dashCollapsed = db.dashCollapsed or {}
                    db.dashCollapsed[g.index] = not (db.dashCollapsed[g.index] == true)
                end
                WT:RefreshGroupsDashboard()
            end)
            hdr:Show()
            curY = curY + 30

            if gExpanded then
                local wPhases = NS.WavePlanner.PHASES_BY_WAVE[showWave] or {}
                for _, cEval in ipairs(g.chars or {}) do
                    rowUsed = rowUsed + 1
                    local row = f.groupCharRows[rowUsed]
                    if not row then
                        row = CreateFrame("Frame", nil, child)
                        row:SetHeight(44)
                        local bg = row:CreateTexture(nil, "BACKGROUND")
                        bg:SetAllPoints(row)
                        row.bg = bg
                        local topTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        topTxt:SetPoint("TOPLEFT", 12, -5)
                        topTxt:SetWidth(680)
                        topTxt:SetJustifyH("LEFT")
                        if topTxt.SetWordWrap then topTxt:SetWordWrap(false) end
                        row.topTxt = topTxt
                        row.pills = {}
                        for pIdx = 1, 6 do
                            local pb = CreateFrame("Button", nil, row)
                            pb:SetSize(108, 18)
                            pb:SetPoint("TOPLEFT", 12 + (pIdx - 1) * 112, -22)
                            local pbg = pb:CreateTexture(nil, "BACKGROUND")
                            pbg:SetAllPoints(pb)
                            pb.bg = pbg
                            local pt = pb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                            pt:SetAllPoints(pb)
                            pt:SetJustifyH("CENTER")
                            pb.txt = pt
                            -- OPT-4: Bind once on pool creation (0 closures per refresh!)
                            pb:SetScript("OnClick", function(self)
                                local ctx = self._phaseCtx
                                if ctx and ctx.cEval and ctx.cEval.isCreated and ctx.ph then
                                    NS.WavePlanner:ToggleManualPhaseCheck(ctx.cEval.key, ctx.ph.id)
                                    WT:RefreshGroupsDashboard()
                                    WT:ScheduleQuestieDockRefresh()
                                end
                            end)
                            pb:SetScript("OnEnter", function(self)
                                local ctx = self._phaseCtx
                                if not (GameTooltip and ctx and ctx.cEval and ctx.ph) then return end
                                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                                GameTooltip:AddLine(string.format("|cff00aeff%s|r — %s: %s", tostring(ctx.cEval.name), ctx.ph.id, ctx.ph.label or ctx.ph.name or ctx.ph.short))
                                GameTooltip:AddLine(string.format("Progress: |cffffd100%d%%|r (Click to toggle manual override)", tonumber(ctx.pct) or 0), 0.9, 0.9, 0.9)
                                if ctx.pr and ctx.pr.completed then
                                    for _, line in ipairs(ctx.pr.completed) do GameTooltip:AddLine("  + " .. tostring(line), 0.3, 1.0, 0.4, true) end
                                end
                                if ctx.pr and ctx.pr.missing then
                                    for _, line in ipairs(ctx.pr.missing) do GameTooltip:AddLine("  - " .. tostring(line), 1.0, 0.65, 0.3, true) end
                                end
                                GameTooltip:Show()
                            end)
                            pb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
                            row.pills[pIdx] = pb
                        end
                        f.groupCharRows[rowUsed] = row
                    end
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
                    row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
                    if row.bg.SetColorTexture then
                        row.bg:SetColorTexture(0.04, 0.09, 0.19, (rowUsed % 2 == 0) and 0.60 or 0.35)
                    end

                    local s = cEval.slot
                    local cHex = GetClassColorHex(s.class)
                    local liveTag = cEval.isLive and " |cff00aeff(You)|r" or (not cEval.isCreated and " |cffff6655[Uncreated]|r" or "")
                    local restTag = (cEval.restedPct and cEval.restedPct > 0) and string.format(" |cff69ccf0Rest:%d%%|r", cEval.restedPct) or ""
                    local subStr = (s.subSpec and s.subSpec ~= "") and (" [" .. s.subSpec .. "]") or ""
                    row.topTxt:SetText(string.format("|c%s%s|r%s • Lv%d %s • |cffffd100%s|r | |cff00ff88%s + %s%s|r%s",
                        cHex, tostring(cEval.name), liveTag, tonumber(cEval.level) or 0, tostring(s.race or ""),
                        tostring(s.specPrimary or ""), tostring(s.p1 or ""), tostring(s.p2 or ""), subStr, restTag))

                    for pIdx = 1, 6 do
                        local pb = row.pills[pIdx]
                        local ph = wPhases[pIdx]
                        if ph then
                            local pr = cEval.phaseResults[ph.id]
                            local isDone = pr and pr.done
                            local pct = pr and pr.pct or 0
                            if pb.bg.SetColorTexture then
                                if isDone then pb.bg:SetColorTexture(0.12, 0.58, 0.24, 0.90)
                                elseif pct >= 40 then pb.bg:SetColorTexture(0.76, 0.54, 0.10, 0.88)
                                else pb.bg:SetColorTexture(0.16, 0.22, 0.34, 0.88) end
                            end
                            pb.txt:SetText(string.format("%s %s", ph.id, isDone and "OK" or (pct .. "%")))
                            pb._phaseCtx = pb._phaseCtx or {}
                            pb._phaseCtx.cEval = cEval
                            pb._phaseCtx.ph = ph
                            pb._phaseCtx.pr = pr
                            pb._phaseCtx.pct = pct
                            pb:Show()
                        else
                            pb:Hide()
                        end
                    end
                    row:Show()
                    curY = curY + 46
                end
            end
            curY = curY + 4
        end
    end

    for i = cardUsed + 1, #f.groupCards do f.groupCards[i]:Hide() end
    for i = rowUsed + 1, #f.groupCharRows do f.groupCharRows[i]:Hide() end
    child:SetHeight(math.max(360, curY + 10))
end

function WT:RefreshWavePhaseMatrix()
    local f = WT.frame
    if not f or not f.matrixPanel or not f.matrixScrollChild then return end
    local child = f.matrixScrollChild
    local ws = (NS and type(NS.GetWaveState) == "function") and NS:GetWaveState() or {}
    if type(ws) ~= "table" then ws = {} end
    local gates = (type(ws.gates) == "table" and #ws.gates > 0) and ws.gates or { 25, 45, 60 }
    local list = {}
    if NS and type(NS.Roster) == "table" and type(NS.Roster.GetOwnLevelingRoster) == "function" then
        local okR, res = pcall(NS.Roster.GetOwnLevelingRoster, NS.Roster)
        if okR and type(res) == "table" then list = res end
    end

    -- Group characters into Waves 1..4
    local numWaves = math.max(4, #gates)
    local byWave = {}
    for w = 1, numWaves do byWave[w] = {} end
    for _, info in ipairs(list) do
        if type(info) == "table" and info.name then
            local cKey = (C and type(C.CanonicalCharKey) == "function" and C.CanonicalCharKey(info.name)) or string.lower(tostring(info.name))
            local assigned = (type(ws.waveAssignments) == "table" and tonumber(ws.waveAssignments[cKey])) or 1
            if assigned < 1 then assigned = 1 end
            if assigned > numWaves then assigned = numWaves end
            table.insert(byWave[assigned], info)
        end
    end

    for w = 1, numWaves do
        table.sort(byWave[w], function(a, b)
            local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
            if la ~= lb then return la > lb end
            return string.lower(a.name or "") < string.lower(b.name or "")
        end)
    end

    f.matrixWaveHeaders = f.matrixWaveHeaders or {}
    f.matrixCharRows = f.matrixCharRows or {}
    local hdrUsed, rowUsed = 0, 0
    local curY = 4

    for w = 1, numWaves do
        local chars = byWave[w]
        local gateLv = tonumber(gates[w]) or (w == 4 and 60 or 25)
        local readyCount = 0
        for _, ch in ipairs(chars) do
            if (tonumber(ch.level) or 0) >= gateLv then readyCount = readyCount + 1 end
        end

        hdrUsed = hdrUsed + 1
        local hdr = f.matrixWaveHeaders[hdrUsed]
        if not hdr then
            hdr = CreateFrame("Frame", nil, child)
            hdr:SetHeight(22)
            local bg = hdr:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(hdr)
            if bg.SetColorTexture then bg:SetColorTexture(0.08, 0.20, 0.42, 0.92) end
            hdr.bg = bg
            local txt = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            txt:SetPoint("LEFT", 8, 0)
            txt:SetPoint("RIGHT", -8, 0)
            txt:SetJustifyH("LEFT")
            hdr.txt = txt
            f.matrixWaveHeaders[hdrUsed] = hdr
        end
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -curY)
        hdr:SetPoint("TOPRIGHT", child, "TOPRIGHT", -2, -curY)
        local statusPart = (#chars > 0)
            and string.format("(%d/%d at Gate Lv %d)", readyCount, #chars, gateLv)
            or "(No characters assigned)"
        hdr.txt:SetText(string.format("|cffffd100WAVE %d|r  |cff00aeff%s|r", w, statusPart))
        hdr:Show()
        curY = curY + 26

        for _, ch in ipairs(chars) do
            rowUsed = rowUsed + 1
            local row = f.matrixCharRows[rowUsed]
            if not row then
                row = CreateFrame("Frame", nil, child)
                row:SetHeight(38)
                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                row.bg = bg

                local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                nameTxt:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
                nameTxt:SetWidth(234)
                nameTxt:SetJustifyH("LEFT")
                if nameTxt.SetWordWrap then nameTxt:SetWordWrap(false) end
                row.nameTxt = nameTxt

                local profTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                profTxt:SetPoint("TOPLEFT", nameTxt, "BOTTOMLEFT", 0, -2)
                profTxt:SetWidth(234)
                profTxt:SetJustifyH("LEFT")
                if profTxt.SetWordWrap then profTxt:SetWordWrap(false) end
                row.profTxt = profTxt

                row.phaseBars = {}
                for pIdx = 1, 4 do
                    local pb = CreateMiniPhaseBar(row, 92, 18)
                    pb:SetPoint("LEFT", row, "LEFT", 248 + (pIdx - 1) * 98, 0)
                    row.phaseBars[pIdx] = pb
                end

                f.matrixCharRows[rowUsed] = row
            end

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -curY)
            row:SetPoint("TOPRIGHT", child, "TOPRIGHT", -2, -curY)
            if row.bg.SetColorTexture then
                row.bg:SetColorTexture(0.04, 0.10, 0.21, (rowUsed % 2 == 0) and 0.55 or 0.30)
            end

            local classHex = GetClassColorHex(ch.class)
            local selfTag = C.IsCurrentPlayer(ch.name) and " |cff00aeff(You)|r" or ""
            row.nameTxt:SetText(string.format("|c%s%s|r%s  |cffffffffLv%d|r", classHex, ch.name or "?", selfTag, tonumber(ch.level) or 0))

            local pParts = {}
            if type(ch.professions) == "table" then
                for pn, pr in pairs(ch.professions) do
                    table.insert(pParts, string.format("%s %d", string.sub(pn, 1, 4), tonumber(pr) or 1))
                end
                table.sort(pParts)
            end
            if type(ch.subProfessions) == "table" and ch.subProfessions["First Aid"] then
                table.insert(pParts, "FA " .. tostring(ch.subProfessions["First Aid"]))
            end
            row.profTxt:SetText((#pParts > 0) and ("|cffaaaaaa" .. table.concat(pParts, " | ") .. "|r") or "|cff777777No professions scanned|r")

            local p1, p2, p3, p4, phaseDetails = ComputeCharacterPhasePercentsAndDetails(ch, ws, w, gateLv)
            UpdateMiniPhaseBar(row.phaseBars[1], p1, phaseDetails and phaseDetails[1])
            UpdateMiniPhaseBar(row.phaseBars[2], p2, phaseDetails and phaseDetails[2])
            UpdateMiniPhaseBar(row.phaseBars[3], p3, phaseDetails and phaseDetails[3])
            UpdateMiniPhaseBar(row.phaseBars[4], p4, phaseDetails and phaseDetails[4])

            row:Show()
            curY = curY + 40
        end
        curY = curY + 4
    end

    for i = hdrUsed + 1, #f.matrixWaveHeaders do f.matrixWaveHeaders[i]:Hide() end
    for i = rowUsed + 1, #f.matrixCharRows do f.matrixCharRows[i]:Hide() end

    child:SetHeight(math.max(360, curY + 12))
    if f.matrixScroll and f.matrixScroll.UpdateScrollChildRect then
        pcall(f.matrixScroll.UpdateScrollChildRect, f.matrixScroll)
    end
end

function WT:ShowUI(initialTab)
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("wave")
    end
    local fw = GetStandaloneForeverWaves()
    if fw and fw.WavePlannerUI and type(fw.WavePlannerUI.ShowUI) == "function" and (initialTab == nil or initialTab == "groups") then
        if WT.activeGroupFilter then fw.WavePlannerUI.activeGroupFilter = WT.activeGroupFilter end
        if WT.activeWaveFilter then fw.WavePlannerUI.activeWaveFilter = WT.activeWaveFilter end
        pcall(fw.WavePlannerUI.ShowUI, fw.WavePlannerUI)
        return
    end
    NS.Roster:ScanAll(true)
    if not WT.frame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineWaveTrackerFrame", UIParent, template)
        f:SetSize(565, 575)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f, 0.96)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineWaveTrackerFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.95)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -12)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Wave Planner 2.0 — Groups, Waves & Phases|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        f.subtitle = subtitle

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        -- Top Tab Selector Row: [Groups & Waves] [Checklist] [Phase Matrix] [Gantt Chart] [Plan Wizard]
        local tabGroupsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tabGroupsBtn:SetSize(124, 22)
        tabGroupsBtn:SetPoint("TOPLEFT", 16, -56)
        tabGroupsBtn:SetText("|cffffd100Groups & Waves|r")
        tabGroupsBtn:SetScript("OnClick", function() WT:SetWaveTrackerTab("groups") end)
        f.tabGroupsBtn = tabGroupsBtn

        local tabChecklistBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tabChecklistBtn:SetSize(88, 22)
        tabChecklistBtn:SetPoint("LEFT", tabGroupsBtn, "RIGHT", 6, 0)
        tabChecklistBtn:SetText("Checklist")
        tabChecklistBtn:SetScript("OnClick", function() WT:SetWaveTrackerTab("checklist") end)
        f.tabChecklistBtn = tabChecklistBtn

        local tabMatrixBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tabMatrixBtn:SetSize(102, 22)
        tabMatrixBtn:SetPoint("LEFT", tabChecklistBtn, "RIGHT", 6, 0)
        tabMatrixBtn:SetText("Phase Matrix")
        tabMatrixBtn:SetScript("OnClick", function() WT:SetWaveTrackerTab("matrix") end)
        f.tabMatrixBtn = tabMatrixBtn

        local ganttTopBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        ganttTopBtn:SetSize(102, 22)
        ganttTopBtn:SetPoint("LEFT", tabMatrixBtn, "RIGHT", 6, 0)
        ganttTopBtn:SetText("|cff00ff88Gantt Chart|r")
        ganttTopBtn:SetScript("OnClick", function()
            if NS.WaveGantt and type(NS.WaveGantt.Open) == "function" then
                NS.WaveGantt:Open()
            end
        end)
        f.ganttTopBtn = ganttTopBtn

        local matricesTopBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        matricesTopBtn:SetSize(108, 22)
        matricesTopBtn:SetPoint("LEFT", ganttTopBtn, "RIGHT", 6, 0)
        matricesTopBtn:SetText("Spreadsheets v")
        matricesTopBtn:SetScript("OnClick", function(self)
            if NS and type(NS.ToggleMatrixSwitcherMenu) == "function" then
                NS:ToggleMatrixSwitcherMenu(self, "wave_planner")
            elseif NS.ToggleMatricesHub then
                NS:ToggleMatricesHub()
            elseif NS.VendorRecipeAlert and NS.VendorRecipeAlert.ToggleRecipeMatrix then
                NS.VendorRecipeAlert:ToggleRecipeMatrix()
            end
        end)
        f.matricesTopBtn = matricesTopBtn

        local planTopBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        planTopBtn:SetSize(104, 22)
        planTopBtn:SetPoint("TOPRIGHT", -16, -56)
        planTopBtn:SetText("|cffffd100Plan Wizard|r")
        planTopBtn:SetScript("OnClick", function()
            if NS.WavePlanner and type(NS.WavePlanner.OpenPlanWizard) == "function" then
                NS.WavePlanner:OpenPlanWizard()
            elseif NS.PlanBuilder and NS.PlanBuilder.Show then
                NS.PlanBuilder:Show()
            end
        end)

        -- ==========================================
        -- TAB 1 PANEL: WAVE PLANNER 2.0 GROUPS x WAVES x PHASES DASHBOARD
        -- ==========================================
        local groupsPanel = CreateFrame("Frame", nil, f)
        groupsPanel:SetPoint("TOPLEFT", 14, -84)
        groupsPanel:SetPoint("BOTTOMRIGHT", -14, 46)
        f.groupsPanel = groupsPanel

        f.groupPills = {}
        for i = 1, 6 do
            local gp = CreateFrame("Button", nil, groupsPanel, "UIPanelButtonTemplate")
            gp:SetSize(i == 1 and 66 or 100, 20)
            if i == 1 then gp:SetPoint("TOPLEFT", 2, -2)
            else gp:SetPoint("LEFT", f.groupPills[i - 1], "RIGHT", 4, 0) end
            gp:SetScript("OnClick", function()
                if NS.WavePlanner and type(NS.WavePlanner.GetPlanDB) == "function" then
                    local pdb = NS.WavePlanner:GetPlanDB()
                    if pdb and pdb.planConfig then
                        pdb.planConfig.activeGroupFilter = (i == 1) and 0 or (i - 1)
                    end
                end
                WT:RefreshGroupsDashboard()
            end)
            f.groupPills[i] = gp
        end

        f.wavePills = {}
        for i = 1, 6 do
            local wp = CreateFrame("Button", nil, groupsPanel, "UIPanelButtonTemplate")
            wp:SetSize(i == 1 and 56 or 44, 18)
            if i == 1 then wp:SetPoint("TOPLEFT", 2, -26)
            else wp:SetPoint("LEFT", f.wavePills[i - 1], "RIGHT", 4, 0) end
            wp:SetScript("OnClick", function()
                WT.dashboardWaveView = i - 1
                WT:RefreshGroupsDashboard()
            end)
            f.wavePills[i] = wp
        end

        local grpScroll = CreateFrame("ScrollFrame", "WOWEngineWaveGroupsScroll", groupsPanel, "UIPanelScrollFrameTemplate")
        grpScroll:SetPoint("TOPLEFT", 0, -48)
        grpScroll:SetPoint("BOTTOMRIGHT", -24, 2)
        local grpChild = CreateFrame("Frame", nil, grpScroll)
        grpChild:SetSize(696, 380)
        grpScroll:SetScrollChild(grpChild)
        f.groupsScroll = grpScroll
        f.groupsScrollChild = grpChild

        -- ==========================================
        -- TAB 1 PANEL: QUESTIE & CHECKLIST (Intact)
        -- ==========================================
        local checklistPanel = CreateFrame("Frame", nil, f)
        checklistPanel:SetPoint("TOPLEFT", 0, -84)
        checklistPanel:SetPoint("BOTTOMRIGHT", 0, 44)
        f.checklistPanel = checklistPanel

        local statusTxt = checklistPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        statusTxt:SetPoint("TOPLEFT", 16, -4)
        statusTxt:SetWidth(520)
        statusTxt:SetJustifyH("LEFT")
        f.statusTxt = statusTxt

        local bPrevWave = CreateFrame("Button", nil, checklistPanel, "UIPanelButtonTemplate")
        bPrevWave:SetSize(22, 24)
        bPrevWave:SetPoint("TOPLEFT", 16, -48)
        bPrevWave:SetText("<")
        bPrevWave:SetScript("OnClick", function() WT:CycleWave(-1) end)

        local bAdvance = CreateFrame("Button", nil, checklistPanel, "UIPanelButtonTemplate")
        bAdvance:SetSize(88, 24)
        bAdvance:SetPoint("LEFT", bPrevWave, "RIGHT", 2, 0)
        bAdvance:SetText("Switch Wave")
        bAdvance:SetScript("OnClick", function() WT:CycleWave(1) end)

        local bNextWave = CreateFrame("Button", nil, checklistPanel, "UIPanelButtonTemplate")
        bNextWave:SetSize(22, 24)
        bNextWave:SetPoint("LEFT", bAdvance, "RIGHT", 2, 0)
        bNextWave:SetText(">")
        bNextWave:SetScript("OnClick", function() WT:CycleWave(1) end)

        local bTestGate = CreateFrame("Button", nil, checklistPanel, "UIPanelButtonTemplate")
        bTestGate:SetSize(124, 24)
        bTestGate:SetPoint("LEFT", bNextWave, "RIGHT", 6, 0)
        bTestGate:SetText("Test Gate Prompt")
        bTestGate:SetScript("OnClick", function() WT:ShowGatePrompt(true) end)

        local bTrainers = CreateFrame("Button", nil, checklistPanel, "UIPanelButtonTemplate")
        bTrainers:SetSize(130, 24)
        bTrainers:SetPoint("LEFT", bTestGate, "RIGHT", 6, 0)
        bTrainers:SetText("My Prof Trainers")
        bTrainers:SetScript("OnClick", function()
            local ok, err = pcall(function() WT:PrintTrainerLookup("") end)
            if not ok then
                if NS.RecordError then NS:RecordError("WaveTracker:Trainers", err) end
                NS:Print("|cffff4444Trainer lookup error:|r " .. tostring(err))
            end
        end)

        local bSnooze = CreateFrame("Button", nil, checklistPanel, "UIPanelButtonTemplate")
        bSnooze:SetSize(74, 24)
        bSnooze:SetPoint("LEFT", bTrainers, "RIGHT", 6, 0)
        bSnooze:SetText("Snooze")
        bSnooze:SetScript("OnClick", function()
            WT:Snooze(30)
            WT:RefreshUI()
        end)

        -- Toggle 1: Dock Heading on Questie Tracker
        wtCbCounter = wtCbCounter + 1
        local cbDock = CreateFrame("CheckButton", "WOWEngineWaveCB" .. wtCbCounter, checklistPanel, "UICheckButtonTemplate")
        cbDock:SetSize(22, 22)
        cbDock:SetPoint("TOPLEFT", 16, -78)
        local cbDockOld = _G["WOWEngineWaveCB" .. wtCbCounter .. "Text"] or cbDock.Text
        if cbDockOld and cbDockOld.SetText then cbDockOld:SetText("") end
        local cbDockLbl = cbDock:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cbDockLbl:SetPoint("LEFT", cbDock, "RIGHT", 4, 0)
        cbDockLbl:SetText("Dock WOWEngine Heading onto Questie Quest List (HUD)")
        cbDock:SetScript("OnClick", function(self)
            local ws = NS:GetWaveState()
            ws.dockQuestieHeader = self:GetChecked() and true or false
            if ws.dockQuestieHeader then
                WT:InitQuestieDock()
            elseif WT.questieDock then
                WT.questieDock:Hide()
            end
            WT:RefreshUI()
        end)
        f.cbDock = cbDock

        -- Toggle 2: Own Logged-In Characters ONLY vs Include Altoholic
        wtCbCounter = wtCbCounter + 1
        local cbAltoWave = CreateFrame("CheckButton", "WOWEngineWaveCB" .. wtCbCounter, checklistPanel, "UICheckButtonTemplate")
        cbAltoWave:SetSize(22, 22)
        cbAltoWave:SetPoint("TOPLEFT", cbDock, "BOTTOMLEFT", 0, -2)
        local cbAltoOld = _G["WOWEngineWaveCB" .. wtCbCounter .. "Text"] or cbAltoWave.Text
        if cbAltoOld and cbAltoOld.SetText then cbAltoOld:SetText("") end
        local cbAltoLbl = cbAltoWave:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cbAltoLbl:SetPoint("LEFT", cbAltoWave, "RIGHT", 4, 0)
        cbAltoLbl:SetText("Also include Altoholic alts in Wave Sync (OFF = Only alts you logged into; Mailing keeps all)")
        cbAltoWave:SetScript("OnClick", function(self)
            local ws = NS:GetWaveState()
            ws.includeAltoholicInWave = self:GetChecked() and true or false
            WT:RefreshUI()
            WT:RefreshQuestieDock()
        end)
        f.cbAltoWave = cbAltoWave

        local chkHeader = checklistPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        chkHeader:SetPoint("TOPLEFT", 16, -130)
        chkHeader:SetText("|cffffd100Wave & Questie Milestone Checklist (Per Character):|r")

        f.checkRows = {}
        for idx, item in ipairs(WT.CHECKLIST) do
            wtCbCounter = wtCbCounter + 1
            local cbName = "WOWEngineWaveCB" .. wtCbCounter
            local cb = CreateFrame("CheckButton", cbName, checklistPanel, "UICheckButtonTemplate")
            cb:SetSize(22, 22)
            cb:SetPoint("TOPLEFT", 16, -150 - (idx - 1) * 24)

            local builtInText = _G[cbName .. "Text"] or cb.Text
            if builtInText and builtInText.SetText then
                builtInText:SetText("")
            end

            local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("LEFT", cb, "RIGHT", 4, 0)
            lbl:SetWidth(495)
            lbl:SetJustifyH("LEFT")
            cb.lbl = lbl

            cb:SetScript("OnClick", function(self)
                local ws = NS:GetWaveState()
                ws.completedChecklist = ws.completedChecklist or {}
                local cKey = WT:GetCharKey()
                ws.completedChecklist[cKey] = ws.completedChecklist[cKey] or {}
                ws.completedChecklist[cKey][item.id] = self:GetChecked() and true or false
                WT:RefreshUI()
                WT:RefreshQuestieDock()
            end)

            f.checkRows[idx] = { cb = cb, item = item }
        end

        local rosterTxt = checklistPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rosterTxt:SetPoint("TOPLEFT", 16, -348)
        rosterTxt:SetWidth(525)
        rosterTxt:SetJustifyH("LEFT")
        f.rosterTxt = rosterTxt

        -- ==========================================
        -- TAB 2 PANEL: WAVES & PHASES PROGRESS MATRIX
        -- ==========================================
        local matrixPanel = CreateFrame("Frame", nil, f)
        matrixPanel:SetPoint("TOPLEFT", 14, -86)
        matrixPanel:SetPoint("BOTTOMRIGHT", -14, 46)
        matrixPanel:Hide()
        f.matrixPanel = matrixPanel

        -- Fixed Column Header Row
        local colHeader = CreateFrame("Frame", nil, matrixPanel)
        colHeader:SetPoint("TOPLEFT", 0, 0)
        colHeader:SetPoint("TOPRIGHT", -22, 0)
        colHeader:SetHeight(24)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        if chBg.SetColorTexture then chBg:SetColorTexture(0.05, 0.14, 0.30, 0.95) end

        local hChar = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hChar:SetPoint("LEFT", colHeader, "LEFT", 10, 0)
        hChar:SetWidth(234)
        hChar:SetJustifyH("LEFT")
        hChar:SetText("|cffffd100Character / Lv / Professions|r")

        local phaseHeaders = { "P1: Starter", "P2: Mid-Tier", "P3: Pre-Raid", "P4: Raid/BIS" }
        for pIdx, pLabel in ipairs(phaseHeaders) do
            local hP = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            hP:SetPoint("LEFT", colHeader, "LEFT", 250 + (pIdx - 1) * 98, 0)
            hP:SetWidth(92)
            hP:SetJustifyH("CENTER")
            hP:SetText("|cff00aeff" .. pLabel .. "|r")
        end

        local matrixScroll = CreateFrame("ScrollFrame", "WOWEngineWaveMatrixScroll", matrixPanel, "UIPanelScrollFrameTemplate")
        matrixScroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        matrixScroll:SetPoint("BOTTOMRIGHT", matrixPanel, "BOTTOMRIGHT", -24, 2)
        f.matrixScroll = matrixScroll

        local matrixChild = CreateFrame("Frame", nil, matrixScroll)
        matrixChild:SetSize(646, 380)
        matrixScroll:SetScrollChild(matrixChild)
        f.matrixScrollChild = matrixChild

        -- Shared Footer Buttons
        local bManage = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bManage:SetSize(96, 24)
        bManage:SetPoint("BOTTOMLEFT", 14, 12)
        bManage:SetText("Manage Alts")
        bManage:SetScript("OnClick", function()
            WT:OpenManageAltsPopup()
        end)

        local bWizard = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bWizard:SetSize(118, 24)
        bWizard:SetPoint("LEFT", bManage, "RIGHT", 6, 0)
        bWizard:SetText("3-Step Plan Wizard")
        bWizard:SetScript("OnClick", function()
            if NS.WavePlanner and type(NS.WavePlanner.OpenPlanWizard) == "function" then
                NS.WavePlanner:OpenPlanWizard()
            else
                WT:OpenWaveWizard()
            end
        end)

        local bProcess = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bProcess:SetSize(108, 24)
        bProcess:SetPoint("LEFT", bWizard, "RIGHT", 6, 0)
        bProcess:SetText("Wave Process")
        bProcess:SetScript("OnClick", function()
            WT:ShowWaveProcessPopup()
        end)

        local doneBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        doneBtn:SetSize(90, 24)
        doneBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        doneBtn:SetText("Close")
        doneBtn:SetScript("OnClick", function() f:Hide() end)

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "wave_planner", {
                closeBtn = closeBtn, titleFS = title, subFS = subtitle, existingHubBtns = { matricesTopBtn },
            })
        end

        WT.frame = f
    end

    WT:RefreshUI()
    WT:SetWaveTrackerTab(initialTab or WT.activeTab or "groups")
    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(WT.frame)
    end
    WT.frame:Show()
    WT.frame:Raise()
end

function WT:RefreshUI()
    if not WT.frame then return end
    local fp = NS:GetFactionProfile()
    local realm = NS:GetContextKeys()
    local player = C.GetPlayerName() or "Player"
    local pLevel = UnitLevel("player") or 1
    local waveIdx, targetLevel, ready, behind = WT:GetWaveRosterStatus()
    local activeQ, doneQ = WT:GetActiveQuestCount()
    local questieStr = WT:IsQuestieLoaded() and "|cff00ff00Connected|r" or "|cffaaaaaaNot Loaded|r"
    local snoozed, minsLeft = WT:IsSnoozed()
    local snoozeStr = snoozed and ("|cffff9900Snoozed (" .. minsLeft .. "m)|r") or "|cff00ff00Armed|r"
    local ws = NS:GetWaveState()

    WT.frame.subtitle:SetText(string.format("%s (%s) | %s (Lv%d) | %s",
        fp.suiteName, realm, player, pLevel, fp.plan))

    local phaseNum, _, phaseName = WT:GetActivePhaseInfo(waveIdx, targetLevel)
    WT.frame.statusTxt:SetText(string.format(
        "Active: |cff4dc3ffPhase %d (%s)|r • |cff00ff00Wave %d|r (Gate Lv |cffffd100%d|r)   |   Gate Alert: %s\nQuestie Bridge: %s   |   Active Quests: |cffffd100%d|r (%d ready to turn in)",
        phaseNum, phaseName, waveIdx, targetLevel, snoozeStr, questieStr, activeQ, doneQ
    ))

    WT.frame.cbDock:SetChecked(ws.dockQuestieHeader and true or false)
    WT.frame.cbAltoWave:SetChecked(ws.includeAltoholicInWave and true or false)

    local cKey = WT:GetCharKey()
    local charChecks = (ws.completedChecklist and ws.completedChecklist[cKey]) or {}

    for _, row in ipairs(WT.frame.checkRows) do
        local item = row.item
        local autoDone = WT:IsMilestoneAutoDone(item)
        local checked = (charChecks[item.id] or autoDone) and true or false
        row.cb:SetChecked(checked)
        local overdue = (not checked) and (pLevel >= item.minLevel)
        local color = checked and "|cff00ff00" or (overdue and "|cffff6633" or "|cffaaaaaa")
        local tag = overdue and " [OVERDUE]" or (autoDone and " [AUTO]" or "")
        row.cb.lbl:SetText(string.format("%s[W%d] %s%s|r", color, item.wave, item.label, tag))
    end

    local filterMode = ws.includeAltoholicInWave and "Own + Altoholic" or "My Logged-In Alts Only"
    local profCapByWave = { [1] = 150, [2] = 225, [3] = 300, [4] = 300 }
    local stageNameByWave = {
        [1] = "Wave 1 Gate (Lv20 + Journeyman 150)",
        [2] = "Wave 2 Gate (Lv40 + Mount + Artisan 225)",
        [3] = "Wave 3 Gate (Lv50 + Master 300)",
        [4] = "Wave 4 Cap (Lv60 + Pre-BiS)",
    }
    local targetProfCap = profCapByWave[waveIdx] or 150
    local nextStageLabel = stageNameByWave[waveIdx] or ("Wave " .. waveIdx .. " Gate")

    -- Sort remaining alts by lowest level first so the 4 most behind appear at the top
    table.sort(behind, function(a, b)
        local la = tonumber(a.level) or 0
        local lb = tonumber(b.level) or 0
        if la ~= lb then return la < lb end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)

    local lines = {
        string.format("|cff00aeffNext 4 Characters to Progress (%s):|r |cff00ff00%d Ready|r | |cffff9900%d Remaining|r",
            filterMode, #ready, #behind)
    }

    if #behind == 0 then
        table.insert(lines, "|cff00ff00All tracked characters reached Wave " .. waveIdx .. "! Click Advance Wave > for the next tier.|r")
    else
        for i = 1, math.min(4, #behind) do
            local ch = behind[i]
            local lv = tonumber(ch.level) or 1
            local profSummary = "Learn 2 Profs"
            if ch.professions and next(ch.professions) ~= nil then
                local pParts = {}
                for pn, pr in pairs(ch.professions) do
                    table.insert(pParts, string.format("%s %d/%d", string.sub(pn, 1, 4), tonumber(pr) or 1, targetProfCap))
                end
                table.sort(pParts)
                profSummary = table.concat(pParts, ", ")
            end
            table.insert(lines, string.format("  %d. |cffffd100%s|r — Lv%d -> |cff00ff00Lv%d|r | Profs: |cff00aeff%s|r | %s",
                i, ch.name or "?", lv, targetLevel, profSummary, nextStageLabel))
        end
    end

    WT.frame.rosterTxt:SetText(table.concat(lines, "\n"))
    if WT.activeTab == "groups" then
        WT:RefreshGroupsDashboard()
    elseif WT.activeTab == "matrix" then
        WT:RefreshWavePhaseMatrix()
    end
end

function WT:OnLogin()
    -- Delay dock init slightly so Questie has finished creating Questie_BaseFrame
    if C_Timer and C_Timer.After then
        C_Timer.After(2.0, function()
            pcall(function() WT:InitQuestieDock() end)
        end)
        C_Timer.After(5.0, function()
            pcall(function() WT:RefreshQuestieDock() end)
        end)
    else
        pcall(function() WT:InitQuestieDock() end)
    end

    local ws = NS:GetWaveState()
    if ws.autoPromptEnabled then
        local _, targetLevel = WT:GetCurrentWaveInfo()
        local pLevel = UnitLevel("player") or 1
        if pLevel >= targetLevel and not WT:IsSnoozed() then
            if C_Timer and C_Timer.After then
                C_Timer.After(2.5, function()
                    WT:ShowGatePrompt(false)
                end)
            end
        end
    end

    -- Sleeping Bag Tracker (FU-048 / FU-077 / FU-091) now lives in modular SleepingBagTracker.lua
end

local levelWatch = CreateFrame("Frame")
levelWatch:RegisterEvent("PLAYER_LEVEL_UP")
levelWatch:RegisterEvent("PLAYER_ENTERING_WORLD")
levelWatch:RegisterEvent("QUEST_LOG_UPDATE")
pcall(levelWatch.RegisterEvent, levelWatch, "SKILL_LINES_CHANGED")
pcall(levelWatch.RegisterEvent, levelWatch, "TRADE_SKILL_UPDATE")
pcall(levelWatch.RegisterEvent, levelWatch, "SPELLS_CHANGED")
pcall(levelWatch.RegisterEvent, levelWatch, "PLAYER_UPDATE_RESTING")
pcall(levelWatch.RegisterEvent, levelWatch, "UPDATE_EXHAUSTION")
pcall(levelWatch.RegisterEvent, levelWatch, "PLAYER_REGEN_ENABLED")
levelWatch:SetScript("OnEvent", function(self, event, arg1)
    if event == "PLAYER_LEVEL_UP" then
        if NS.Roster and NS.Roster.ScanCurrentPlayer then
            NS.Roster:ScanCurrentPlayer()
        end
        local _, targetLevel = WT:GetCurrentWaveInfo()
        local lv = tonumber(arg1) or UnitLevel("player") or 1
        if lv >= targetLevel then
            WT:ClearSnooze()
            WT:ShowGatePrompt(false)
        end
        if WT.frame and WT.frame:IsShown() then
            WT:RefreshUI()
        end
        WT:RefreshQuestieDock()
        -- FU-078: Re-evaluate Profession Gate Trainer Unlocks on level-up (debounced, combat-safe)
        if WT and type(WT.ScheduleProfGateCheck) == "function" then
            WT.profGateLastLevelUp = lv
            WT:ScheduleProfGateCheck(1.1, true)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if NS.WavePlanner and type(NS.WavePlanner.SyncCurrentPlayerTelemetry) == "function" then
            pcall(NS.WavePlanner.SyncCurrentPlayerTelemetry, NS.WavePlanner)
        end
        WT:ScheduleQuestieDockRefresh()
        if WT and type(WT.ScheduleProfGateCheck) == "function" then
            WT:ScheduleProfGateCheck(4.0, false)
        end
    elseif event == "SKILL_LINES_CHANGED" or event == "TRADE_SKILL_UPDATE" or event == "SPELLS_CHANGED" or event == "PLAYER_UPDATE_RESTING" or event == "UPDATE_EXHAUSTION" then
        if NS.Roster and type(NS.Roster.ScheduleScanCurrentPlayer) == "function" then
            NS.Roster:ScheduleScanCurrentPlayer()
        elseif NS.Roster and type(NS.Roster.ScanCurrentPlayer) == "function" then
            pcall(NS.Roster.ScanCurrentPlayer, NS.Roster)
        end
        WT:ScheduleQuestieDockRefresh()
        if event == "SKILL_LINES_CHANGED" and WT and type(WT.ScheduleProfGateCheck) == "function" then
            WT:ScheduleProfGateCheck(1.1, false)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if WT and WT.profGatePendingPostCombat and type(WT.ScheduleProfGateCheck) == "function" then
            WT.profGatePendingPostCombat = false
            WT:ScheduleProfGateCheck(1.0, false)
        end
    elseif event == "QUEST_LOG_UPDATE" then
        WT:ScheduleQuestieDockRefresh()
    end
end)


-- ==========================================
-- INCLUDE / EXCLUDE CHARACTERS POPUP (Wave Leveling Roster Filter)
-- ==========================================
local manageCbCounter = 0

function WT:OpenManageAltsPopup()
    NS.Roster:ScanAll(true)
    if not WT.manageFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local mf = CreateFrame("Frame", "WOWEngineManageAltsFrame", UIParent, template)
        mf:SetSize(440, 355)
        mf:SetPoint("CENTER", UIParent, "CENTER", 40, 10)
        mf:SetFrameStrata("HIGH")
        mf:SetToplevel(true)
        mf:SetClampedToScreen(true)
        mf:SetMovable(true)
        mf:EnableMouse(true)
        mf:RegisterForDrag("LeftButton")
        mf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        mf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(mf, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineManageAltsFrame")
        end

        local title = mf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("|cff00aeffManage Wave Alts|r |cffffd100(Include / Exclude)|r")

        local closeBtn = CreateFrame("Button", nil, mf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() mf:Hide() end)

        local desc = mf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        desc:SetWidth(410)
        desc:SetJustifyH("LEFT")
        desc:SetText("Checked = Included in Wave Leveling Sync. Unchecked = Excluded from Wave Sync (still available for Mail Routing).")

        mf.rows = {}
        for i = 1, 9 do
            manageCbCounter = manageCbCounter + 1
            local cbName = "WOWEngineManageAltCB" .. manageCbCounter
            local cb = CreateFrame("CheckButton", cbName, mf, "UICheckButtonTemplate")
            cb:SetSize(22, 22)
            cb:SetPoint("TOPLEFT", 14, -74 - (i - 1) * 24)

            local builtIn = _G[cbName .. "Text"] or cb.Text
            if builtIn and builtIn.SetText then builtIn:SetText("") end

            local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("LEFT", cb, "RIGHT", 6, 0)
            lbl:SetWidth(375)
            lbl:SetJustifyH("LEFT")
            cb.lbl = lbl

            cb:SetScript("OnClick", function(self)
                if self.charName then
                    local includeNow = self:GetChecked() and true or false
                    NS.Roster:SetWaveExcluded(self.charName, not includeNow)
                    WT:RefreshManageAltsPopup()
                    WT:RefreshUI()
                    WT:RefreshQuestieDock()
                    if NS.Onboarding and NS.Onboarding.RefreshIfShown then
                        NS.Onboarding:RefreshIfShown()
                    end
                end
            end)

            mf.rows[i] = cb
        end

        local prevBtn = CreateFrame("Button", nil, mf, "UIPanelButtonTemplate")
        prevBtn:SetSize(64, 22)
        prevBtn:SetPoint("BOTTOMLEFT", 14, 12)
        prevBtn:SetText("< Prev")
        prevBtn:SetScript("OnClick", function()
            if WT.managePage > 1 then
                WT.managePage = WT.managePage - 1
                WT:RefreshManageAltsPopup()
            end
        end)
        mf.prevBtn = prevBtn

        local nextBtn = CreateFrame("Button", nil, mf, "UIPanelButtonTemplate")
        nextBtn:SetSize(64, 22)
        nextBtn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        nextBtn:SetText("Next >")
        nextBtn:SetScript("OnClick", function()
            local total = #NS.Roster:GetSortedVerifiedList()
            local maxPage = math.max(1, math.ceil(total / 9))
            if WT.managePage < maxPage then
                WT.managePage = WT.managePage + 1
                WT:RefreshManageAltsPopup()
            end
        end)
        mf.nextBtn = nextBtn

        local pageTxt = mf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        pageTxt:SetPoint("LEFT", nextBtn, "RIGHT", 10, 0)
        mf.pageTxt = pageTxt

        local doneBtn = CreateFrame("Button", nil, mf, "UIPanelButtonTemplate")
        doneBtn:SetSize(74, 22)
        doneBtn:SetPoint("BOTTOMRIGHT", -14, 12)
        doneBtn:SetText("Done")
        doneBtn:SetScript("OnClick", function() mf:Hide() end)

        WT.manageFrame = mf
    end

    WT:RefreshManageAltsPopup()
    WT.manageFrame:Show()
    WT.manageFrame:Raise()
end

function WT:RefreshManageAltsPopup()
    local mf = WT.manageFrame
    if not mf then return end
    local list = NS.Roster:GetSortedVerifiedList()
    local perPage = 9
    local totalPages = math.max(1, math.ceil(#list / perPage))
    if WT.managePage > totalPages then WT.managePage = totalPages end
    if WT.managePage < 1 then WT.managePage = 1 end

    for i = 1, perPage do
        local cb = mf.rows[i]
        local idx = ((WT.managePage - 1) * perPage) + i
        local info = list[idx]
        if info then
            local included = NS.Roster:IsIncludedInWave(info)
            cb.charName = info.name
            cb:SetChecked(included)
            local statusColor = included and "|cff00ff00" or "|cff888888"
            local srcTag = info.source or "scan"
            cb.lbl:SetText(string.format("%s%s|r  [Lv%d %s | via %s]",
                statusColor, info.name, tonumber(info.level) or 0, info.class or "?", srcTag))
            cb:Show()
        else
            cb.charName = nil
            cb:Hide()
        end
    end

    if WT.managePage > 1 then mf.prevBtn:Enable() else mf.prevBtn:Disable() end
    if WT.managePage < totalPages then mf.nextBtn:Enable() else mf.nextBtn:Disable() end
    mf.pageTxt:SetText(string.format("Page %d/%d (%d alts)", WT.managePage, totalPages, #list))
end


-- ==========================================
-- SELF-SUFFICIENT WAVE INTENT WIZARD & WAVE PROCESS POP-UP
-- ==========================================
WT.INTENTS = {
    { id = "economy",    label = "Self-Sustaining Economy", desc = "Wave 1 prioritizes Gatherers, Tailor (Bags) & Enchanter to feed all later waves." },
    { id = "raidpvp",    label = "Main + Endgame Raid/PvP", desc = "Wave 1 pushes your top 1-2 highest level mains; Waves 2-3 group support alts." },
    { id = "allclass",   label = "All-Class Legacy Rotation", desc = "Spreads unique classes across waves to unlock 27 Class Legacy Points (Lv 25/45/60)." },
    { id = "goldhub",    label = "Gold & AH Hub Focus",     desc = "Keeps Bank/AH alt parked at hub while prioritizing farming & crafting alts first." },
}

function WT:AutoMapWavesByIntent(intentId)
    local ws = NS:GetWaveState()
    ws.intent = intentId or ws.intent or "economy"
    ws.waveAssignments = {}
    local list = NS.Roster:GetOwnLevelingRoster()

    table.sort(list, function(a, b)
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        if ws.intent == "economy" then
            local aEcon = (a.professions and (a.professions.Tailoring or a.professions.Enchanting or a.professions.Herbalism)) and 1 or 0
            local bEcon = (b.professions and (b.professions.Tailoring or b.professions.Enchanting or b.professions.Herbalism)) and 1 or 0
            if aEcon ~= bEcon then return aEcon > bEcon end
        end
        if la ~= lb then return la > lb end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)

    for idx, info in ipairs(list) do
        local cKey = C.CanonicalCharKey(info.name)
        local waveNum = math.min(3, math.ceil(idx / 4))
        if ws.intent == "raidpvp" and idx <= 2 then waveNum = 1 end
        ws.waveAssignments[cKey] = waveNum
    end
    ws.wizardCompleted = true
end

-- OPT-7: Delegate legacy OpenWaveWizard() cleanly to Wave Planner 2.0 3-step Plan Builder (/he waveplan)
function WT:OpenWaveWizard()
    if NS.WavePlanner and type(NS.WavePlanner.OpenPlanWizard) == "function" then
        NS.WavePlanner:OpenPlanWizard()
        return
    end
    WT:ShowUI("groups")
end

function WT:RefreshWaveWizard()
    if NS.WavePlanner and type(NS.WavePlanner.RefreshPlanWizard) == "function" then
        NS.WavePlanner:RefreshPlanWizard()
    end
end

function WT:ShowWaveProcessPopup()
    if not WT.processFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local pf = CreateFrame("Frame", "WOWEngineWaveProcessFrame", UIParent, template)
        pf:SetSize(460, 290)
        pf:SetPoint("CENTER", UIParent, "CENTER", -40, 20)
        pf:SetFrameStrata("HIGH")
        pf:SetToplevel(true)
        pf:SetMovable(true)
        pf:EnableMouse(true)
        pf:RegisterForDrag("LeftButton")
        pf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        pf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(pf, 0.98)

        if UISpecialFrames then table.insert(UISpecialFrames, "WOWEngineWaveProcessFrame") end

        local title = pf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100WoW Forever Wave Process Guide|r")

        local closeBtn = CreateFrame("Button", nil, pf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() pf:Hide() end)

        local body = pf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
        body:SetWidth(430)
        body:SetJustifyH("LEFT")
        pf.body = body

        local closeFoot = CreateFrame("Button", nil, pf, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 22)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        closeFoot:SetText("Got It")
        closeFoot:SetScript("OnClick", function() pf:Hide() end)

        WT.processFrame = pf
    end

    local waveIdx, targetLevel = WT:GetCurrentWaveInfo()
    local pLevel = UnitLevel("player") or 1
    local nextStep = math.min(60, (math.floor(pLevel / 5) + 1) * 5)

    WT.processFrame.body:SetText(string.format(
        "|cffffd100Current Character:|r %s (Lv%d)   |   |cff00ff00Active Wave %d (Gate Lv%d)|r\n" ..
        "|cffffd100Next 5-Level Checkpoint:|r Lv %d\n\n" ..
        "|cff00aeffWoW Forever Wave & Legacy Process:|r\n" ..
        "1. |cffffd100Lv 1 -> 5:|r Clear starter zone, mail starter bags, learn 2 Primary Profs + Sub-Profs.\n" ..
        "2. |cffffd100Lv 5 -> 25 (Wave 1 Gate):|r Hit Lv 25 for Class Legacy Point (+1), train Crafting to 150 (+1), and finish Novice Spelunker dungeons (RFC, WC, Deadmines, SFK, Ruins of Lordaeron, Excavation Site) before outleveling!\n" ..
        "3. |cffffd100Lv 26 -> 45 (Wave 2 Gate):|r Buy Mount at Lv 40, hit Lv 45 for Class Legacy Point (+1), raise Crafting to 225 (+1), and finish Experienced Spelunker dungeons.\n" ..
        "4. |cffffd100Lv 46 -> 60 (Wave 3 Cap):|r Hit Lv 60 (+1), Crafting 300 (+1), Master Spelunker dungeons, and Onyxia / Barrow Deeps / Hyjal Summit raids.",
        C.GetPlayerName() or "Player", pLevel, waveIdx, targetLevel, nextStep
    ))
    WT.processFrame:Show()
    WT.processFrame:Raise()
end

-- ============================================================
-- FU-048 / FU-077 / FU-091: SLEEPING BAG TRACKER & CROSS-CONTINENT ARROW
-- Extracted into modular standalone-ready SleepingBagTracker.lua
-- (zero-conflict bridge via _G.WOWEngineModules["SleepingBagTracker"]).
-- ============================================================

-- =========================================================================
-- FU-078: PROFESSION GATE TRAINER UNLOCK NOTIFICATIONS (Event-Driven, 0 CPU)
-- Authentic WoW: Forever (1.60.1 / Interface 16001) Crafting, Gathering & Secondary Gates
-- =========================================================================

WT.profGateToastFrame = nil
WT.profGateReadyList = {}
WT.profGateActiveIndex = 1
WT.profGateSnoozed = {}
WT.profGateCheckQueued = false
WT.profGatePendingPostCombat = false
WT.profGateLastLevelUp = nil

-- Verified WoW: Forever (1.60.1.71139 / Interface 16001) profession tier unlock thresholds (ERR-082)
-- Handles standard caps (75/150/225) and +15 racial caps (90/165/240 for Tauren Herb / Gnome Eng).
local PROF_GATE_RULES = {
    crafting = {
        { maxCapUpper = 90,  baseCap = 75,  nextTier = "Journeyman", nextCap = 150, minSkill = 50,  reqLevel = 10, method = "Trainer" },
        { maxCapUpper = 165, baseCap = 150, nextTier = "Expert",     nextCap = 225, minSkill = 125, reqLevel = 20, method = "Trainer" },
        { maxCapUpper = 240, baseCap = 225, nextTier = "Artisan",    nextCap = 300, minSkill = 200, reqLevel = 35, method = "Trainer" },
    },
    gathering = {
        { maxCapUpper = 90,  baseCap = 75,  nextTier = "Journeyman", nextCap = 150, minSkill = 50,  reqLevel = 1,  method = "Trainer" },
        { maxCapUpper = 165, baseCap = 150, nextTier = "Expert",     nextCap = 225, minSkill = 125, reqLevel = 10, method = "Trainer" },
        { maxCapUpper = 240, baseCap = 225, nextTier = "Artisan",    nextCap = 300, minSkill = 200, reqLevel = 25, method = "Trainer" },
    },
    fishing = {
        { maxCapUpper = 90,  baseCap = 75,  nextTier = "Journeyman", nextCap = 150, minSkill = 50,  reqLevel = 10, method = "Trainer" },
        { maxCapUpper = 165, baseCap = 150, nextTier = "Expert",     nextCap = 225, minSkill = 125, reqLevel = 20, method = "Book Vendor" },
        { maxCapUpper = 240, baseCap = 225, nextTier = "Artisan",    nextCap = 300, minSkill = 225, reqLevel = 35, method = "Quest NPC" },
    },
    secondary = {
        { maxCapUpper = 90,  baseCap = 75,  nextTier = "Journeyman", nextCap = 150, minSkill = 50,  reqLevel = 1,  method = "Trainer" },
        { maxCapUpper = 165, baseCap = 150, nextTier = "Expert",     nextCap = 225, minSkill = 125, reqLevel = 1,  method = "Book Vendor" },
        { maxCapUpper = 240, baseCap = 225, nextTier = "Artisan",    nextCap = 300, minSkill = 225, reqLevel = 35, method = "Quest NPC" },
    },
}

local function GetProfGateCharKey()
    local realm = "Forever"
    if NS and type(NS.GetContextKeys) == "function" then
        realm = NS:GetContextKeys() or realm
    end
    local charName = (C and type(C.GetPlayerName) == "function" and C.GetPlayerName())
        or (type(UnitName) == "function" and UnitName("player"))
        or "Player"
    return string.format("%s::%s", tostring(realm), tostring(charName))
end

local function MakeProfGateTierKey(profName, nextCap)
    return tostring(profName or "") .. ":" .. tostring(tonumber(nextCap) or 0)
end

function WT:IsProfGateAlertsEnabled()
    return not (type(WOWEngineDB) == "table" and WOWEngineDB.profGateEnabled == false)
end

function WT:SetProfGateAlertsEnabled(enabled)
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    if type(WOWEngineDB) ~= "table" then WOWEngineDB = {} end
    WOWEngineDB.profGateEnabled = (enabled ~= false)
    if not WOWEngineDB.profGateEnabled then
        if WT.profGateToastFrame and WT.profGateToastFrame:IsShown() then
            WT.profGateToastFrame:Hide()
        end
    else
        WT:ScheduleProfGateCheck(0.2, false)
    end
end

function WT:GetProfGateDismissedMap()
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    if type(WOWEngineDB) ~= "table" then WOWEngineDB = {} end
    if type(WOWEngineDB.profGateDismissed) ~= "table" then
        WOWEngineDB.profGateDismissed = {}
    end
    local key = GetProfGateCharKey()
    if type(WOWEngineDB.profGateDismissed[key]) ~= "table" then
        WOWEngineDB.profGateDismissed[key] = {}
    end
    return WOWEngineDB.profGateDismissed[key], key
end

local function GetNextProfGateRule(profName, curMaxRank)
    local mr = tonumber(curMaxRank) or 0
    if mr < 1 or mr > 240 then return nil end
    local grp = (profName and PROF_TIER_GROUP[profName]) or "crafting"
    local rules = PROF_GATE_RULES[grp] or PROF_GATE_RULES.crafting
    for _, rule in ipairs(rules) do
        if mr <= rule.maxCapUpper then
            return rule, grp
        end
    end
    return nil
end

-- ERR-082: Prefer a verified trainer in the player's CURRENT zone (e.g. Fenn Fairweather on Zephras Isle 2521)
-- before falling back to distant capital / other-zone trainers.
local function FindVerifiedTrainerForGate(profName, nextTier, faction)
    local wantTier = string.lower(tostring(nextTier or ""))
    local pMapID = GetPlayerMapPositionSafe()
    if pMapID and type(WT.FOREVER_ZONE_TRAINERS) == "table" then
        for _, zt in ipairs(WT.FOREVER_ZONE_TRAINERS) do
            if type(zt) == "table"
                and zt.trainerExclusiveOnly ~= true
                and zt.profession == profName
                and string.lower(tostring(zt.tier or "")) == wantTier
                and (zt.faction == "Neutral" or zt.faction == faction) then
                local zMapID = tonumber(zt.mapID) or ResolveTrainerMapID(zt.zone)
                if zMapID and zMapID == pMapID then
                    return zt
                end
            end
        end
    end

    local catalog = WT.TRAINER_PINS and (WT.TRAINER_PINS[faction] or WT.TRAINER_PINS.Horde)
    local list = catalog and catalog[profName]
    if type(list) ~= "table" or #list == 0 then
        return nil
    end
    for _, t in ipairs(list) do
        if type(t) == "table" and string.lower(tostring(t.tier or "")) == wantTier then
            return t
        end
    end
    return list[1]
end

function WT:GetReadyProfessionGates(opts)
    opts = type(opts) == "table" and opts or {}
    local includeDismissed = (opts.includeDismissed == true)
    local includeSnoozed = (opts.includeSnoozed == true)

    local _, faction = "Forever", "Horde"
    if NS and type(NS.GetContextKeys) == "function" then
        _, faction = NS:GetContextKeys()
    end
    local catalog = WT.TRAINER_PINS and (WT.TRAINER_PINS[faction] or WT.TRAINER_PINS.Horde) or {}
    local charLevel = tonumber(opts.levelOverride) or GetPlayerLevelSafe()
    if WT.profGateLastLevelUp and WT.profGateLastLevelUp > charLevel then
        charLevel = WT.profGateLastLevelUp
    end

    local profCaps = (C and type(C.GetPlayerProfessionCaps) == "function") and C.GetPlayerProfessionCaps() or {}
    local dismissedMap = WT:GetProfGateDismissedMap()
    local ready = {}
    local upcoming = {}

    for profName, capRec in pairs(profCaps) do
        if type(capRec) == "table" and type(catalog[profName]) == "table" then
            local rank = tonumber(capRec.rank) or 0
            local maxRank = tonumber(capRec.maxRank) or 0
            local rule = (rank >= 1 and maxRank >= 75 and maxRank <= 240) and GetNextProfGateRule(profName, maxRank) or nil
            if rule then
                local tierKey = MakeProfGateTierKey(profName, rule.nextCap)
                local trainer = FindVerifiedTrainerForGate(profName, rule.nextTier, faction)
                local mapID = trainer and trainer.zone and ResolveTrainerMapID(trainer.zone) or nil
                local meetsSkill = (rank >= rule.minSkill)
                local meetsLevel = (charLevel >= rule.reqLevel)

                if meetsSkill and meetsLevel then
                    local isDismissed = (dismissedMap[tierKey] == true)
                    local snoozedAt = WT.profGateSnoozed[tierKey]
                    -- Auto-unsnooze if player leveled up the skill since snoozing
                    if snoozedAt ~= nil and rank > snoozedAt then
                        WT.profGateSnoozed[tierKey] = nil
                        snoozedAt = nil
                    end
                    local isSnoozed = (snoozedAt ~= nil)

                    if (includeDismissed or not isDismissed) and (includeSnoozed or not isSnoozed) then
                        local effectiveMethod = (trainer and trainer.method) or rule.method or "Trainer"
                        table.insert(ready, {
                            profession = profName,
                            rank = rank,
                            maxRank = maxRank,
                            nextTier = rule.nextTier,
                            nextCap = rule.nextCap,
                            minSkill = rule.minSkill,
                            reqLevel = rule.reqLevel,
                            method = effectiveMethod,
                            bookName = trainer and trainer.bookName or nil,
                            questName = trainer and trainer.questName or nil,
                            tierKey = tierKey,
                            faction = faction,
                            trainer = trainer,
                            mapID = mapID,
                            npc = trainer and trainer.npc or (tostring(profName) .. " Trainer"),
                            zone = trainer and trainer.zone or ((faction == "Alliance") and "Stormwind" or "Orgrimmar"),
                            subzone = trainer and trainer.subzone or nil,
                            x = trainer and trainer.x or nil,
                            y = trainer and trainer.y or nil,
                            isDismissed = isDismissed,
                            isSnoozed = isSnoozed,
                        })
                    end
                else
                    table.insert(upcoming, {
                        profession = profName,
                        rank = rank,
                        maxRank = maxRank,
                        nextTier = rule.nextTier,
                        nextCap = rule.nextCap,
                        minSkill = rule.minSkill,
                        reqLevel = rule.reqLevel,
                        method = rule.method or "Trainer",
                    })
                end
            end
        end
    end

    table.sort(ready, function(a, b)
        local pa = (a.maxRank - a.rank)
        local pb = (b.maxRank - b.rank)
        if pa ~= pb then return pa < pb end -- Closest to hitting cap first
        return tostring(a.profession) < tostring(b.profession)
    end)
    table.sort(upcoming, function(a, b)
        return tostring(a.profession) < tostring(b.profession)
    end)

    return ready, upcoming
end

local function FramesOverlap(f1, f2)
    if not (f1 and f2 and f1.IsShown and f2.IsShown and f1:IsShown() and f2:IsShown()) then
        return false
    end
    local ok1, l1, b1, w1, h1 = pcall(f1.GetRect, f1)
    local ok2, l2, b2, w2, h2 = pcall(f2.GetRect, f2)
    if not (ok1 and ok2 and l1 and b1 and w1 and h1 and l2 and b2 and w2 and h2) then
        return false
    end
    local r1, t1 = l1 + w1, b1 + h1
    local r2, t2 = l2 + w2, b2 + h2
    return (l1 < r2 and r1 > l2 and b1 < t2 and t1 > b2)
end

local function PositionProfGateToast(f)
    if not f then return end
    f:ClearAllPoints()
    local saved = (type(WOWEngineDB) == "table" and type(WOWEngineDB.profGateToastPos) == "table") and WOWEngineDB.profGateToastPos or nil
    if saved and saved.point and saved.x and saved.y then
        f:SetPoint(saved.point, UIParent, saved.relPoint or saved.point, saved.x, saved.y)
        return
    end
    -- Default: clean lower-center toast above action bars (far clear of TOP-anchored SleepingBagFrame & SnuggiesToastFrame)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 168)
    -- Extra live collision guard if either frame was dragged to lower-center
    local sb = _G.WOWEngineSleepingBagFrame
    local sn = _G.SnuggiesToastFrame
    if FramesOverlap(f, sb) or FramesOverlap(f, sn) then
        f:ClearAllPoints()
        f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 304)
    end
end

function WT:RefreshProfGateToast()
    local f = WT.profGateToastFrame
    if not f then return end
    local list = WT.profGateReadyList or {}
    if #list == 0 then
        f:Hide()
        return
    end
    if WT.profGateActiveIndex < 1 or WT.profGateActiveIndex > #list then
        WT.profGateActiveIndex = 1
    end
    local item = list[WT.profGateActiveIndex]
    if not item then
        f:Hide()
        return
    end

    local tierCol = TIER_COLOR[item.nextTier] or "|cffffd100"
    local isBook = (item.method == "Book Vendor")
    local isQuest = (item.method == "Quest NPC")
    local methodTag = isBook and " |cff9ec5ff(Book)|r" or (isQuest and " |cff9ec5ff(Quest)|r" or "")
    local demoTag = item.isDemo and " |cff9ec5ff[Preview]|r" or ""

    if f.titleFS then
        if isBook then
            f.titleFS:SetText("|cff00aeffWOWEngine|r |cfff5a623Profession Book Unlock|r")
        elseif isQuest then
            f.titleFS:SetText("|cff00aeffWOWEngine|r |cfff5a623Profession Quest Unlock|r")
        else
            f.titleFS:SetText("|cff00aeffWOWEngine|r |cfff5a623Profession Trainer Unlock|r")
        end
    end

    f.headline:SetText(string.format("|cff00ff88%s|r |cffffffff%d / %d|r  |cffaaaaaa->|r  %s%s (%d)|r |cff00ff88Unlocked!|r%s%s",
        tostring(item.profession), tonumber(item.rank) or 0, tonumber(item.maxRank) or 75,
        tierCol, tostring(item.nextTier), tonumber(item.nextCap) or 150, methodTag, demoTag))

    local locStr = tostring(item.zone or "")
    if type(item.subzone) == "string" and item.subzone ~= "" then
        locStr = locStr .. " — " .. item.subzone
    end
    local coordStr = (item.x and item.y) and string.format(" (%.1f, %.1f)", tonumber(item.x) or 0, tonumber(item.y) or 0) or ""
    if isBook then
        local bk = (item.bookName and item.bookName ~= "") and (" — |cff00ff88" .. tostring(item.bookName) .. "|r") or ""
        f.trainerLine:SetText(string.format("|cfff5a623Buy Book from|r |cffffffff%s|r%s\n|cffaaaaaa%s%s|r",
            tostring(item.npc or "Book Vendor"), bk, locStr, coordStr))
        if f.openPinBtn then f.openPinBtn:SetText("Pin Book Vendor") end
    elseif isQuest then
        local qn = (item.questName and item.questName ~= "") and (" — |cff00ff88" .. tostring(item.questName) .. "|r") or ""
        f.trainerLine:SetText(string.format("|cfff5a623Complete Quest at|r |cffffffff%s|r%s\n|cffaaaaaa%s%s|r",
            tostring(item.npc or "Quest NPC"), qn, locStr, coordStr))
        if f.openPinBtn then f.openPinBtn:SetText("Pin Quest NPC") end
    else
        f.trainerLine:SetText(string.format("|cfff5a623Visit Trainer|r |cffffffff%s|r\n|cffaaaaaa%s%s|r",
            tostring(item.npc or "Profession Trainer"), locStr, coordStr))
        if f.openPinBtn then f.openPinBtn:SetText("Open Trainers / Pin") end
    end

    if #list > 1 then
        f.prevBtn:Show()
        f.nextBtn:Show()
        f.countTxt:SetText(string.format("%d/%d", WT.profGateActiveIndex, #list))
        f.countTxt:Show()
    else
        f.prevBtn:Hide()
        f.nextBtn:Hide()
        f.countTxt:Hide()
    end

    PositionProfGateToast(f)
end

function WT:EnsureProfGateToastFrame()
    if WT.profGateToastFrame then return WT.profGateToastFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineProfGateToastFrame", UIParent, template)
    f:SetSize(456, 136)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local pt, _, relPt, x, y = self:GetPoint(1)
        if pt and x and y then
            if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
            if type(WOWEngineDB) == "table" then
                WOWEngineDB.profGateToastPos = { point = pt, relPoint = relPt or pt, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
            end
        end
    end)

    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(24)
    if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function()
        -- Closing via X acts as a session snooze for the active item so it doesn't pop back immediately
        local item = WT.profGateReadyList and WT.profGateReadyList[WT.profGateActiveIndex]
        if item and not item.isDemo and item.tierKey then
            WT.profGateSnoozed[item.tierKey] = item.rank
        end
        f:Hide()
    end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -8)
    title:SetJustifyH("LEFT")
    title:SetText("|cff00aeffWOWEngine|r |cfff5a623Profession Trainer Unlock|r")
    f.titleFS = title

    -- Optional multi-ready pager in header (hidden when only 1 profession is ready)
    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(22, 18)
    nextBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    nextBtn:SetText(">")
    nextBtn:SetScript("OnClick", function()
        local n = #(WT.profGateReadyList or {})
        if n > 1 then
            WT.profGateActiveIndex = (WT.profGateActiveIndex % n) + 1
            WT:RefreshProfGateToast()
        end
    end)
    f.nextBtn = nextBtn

    local countTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countTxt:SetPoint("RIGHT", nextBtn, "LEFT", -5, 0)
    countTxt:SetText("1/1")
    f.countTxt = countTxt

    local prevBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    prevBtn:SetSize(22, 18)
    prevBtn:SetPoint("RIGHT", countTxt, "LEFT", -5, 0)
    prevBtn:SetText("<")
    prevBtn:SetScript("OnClick", function()
        local n = #(WT.profGateReadyList or {})
        if n > 1 then
            WT.profGateActiveIndex = ((WT.profGateActiveIndex - 2) % n) + 1
            WT:RefreshProfGateToast()
        end
    end)
    f.prevBtn = prevBtn

    ApplyBlueGoldBackdrop(f, 0.96, {
        kind = "window",
        headerBg = headerBg,
        headerHeight = 24,
        closeBtn = closeBtn,
        titleFS = title,
        onThemeChanged = function()
            if WT.profGateToastFrame and WT.profGateToastFrame:IsShown() then
                pcall(WT.RefreshProfGateToast, WT)
            end
        end,
    })

    local headline = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    headline:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -36)
    headline:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -36)
    headline:SetJustifyH("LEFT")
    if headline.SetWordWrap then headline:SetWordWrap(false) end
    f.headline = headline

    local trainerLine = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    trainerLine:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -58)
    trainerLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -58)
    trainerLine:SetJustifyH("LEFT")
    if trainerLine.SetWordWrap then trainerLine:SetWordWrap(true) end
    f.trainerLine = trainerLine

    -- Action buttons: Open Trainers / Pin (156px) | Snooze (94px) | Dismiss (100px) -> 366px inside 420px
    local openPinBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    openPinBtn:SetSize(156, 24)
    openPinBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
    openPinBtn:SetText("Open Trainers / Pin")
    openPinBtn:SetScript("OnClick", function()
        local item = WT.profGateReadyList and WT.profGateReadyList[WT.profGateActiveIndex]
        if not item then return end
        if item.x and item.y then
            WT:PlaceTrainerMapPin({
                profession = item.profession,
                tier = item.nextTier,
                npc = item.npc,
                zone = item.zone,
                subzone = item.subzone,
                mapID = item.mapID,
                x = item.x,
                y = item.y,
            })
        end
        if type(IsShiftKeyDown) == "function" and IsShiftKeyDown() and NS.ProfessionMatrices and type(NS.ProfessionMatrices.ToggleTrainerQuestMatrix) == "function" then
            pcall(NS.ProfessionMatrices.ToggleTrainerQuestMatrix, NS.ProfessionMatrices, item.profession)
        elseif item.method ~= "Book Vendor" and item.method ~= "Quest NPC" and type(WT.OpenTrainerPinPopup) == "function" then
            pcall(WT.OpenTrainerPinPopup, WT, item.profession)
        end
    end)
    openPinBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        local item = WT.profGateReadyList and WT.profGateReadyList[WT.profGateActiveIndex]
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if item and item.method == "Book Vendor" then
            GameTooltip:SetText("Pin Verified Book Vendor", 0, 0.68, 1)
            GameTooltip:AddLine("Click: Pins this verified Book Vendor directly (Map Pin + TomTom) so you can buy the skill book.", 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("Shift-Click: Pins vendor and opens the Trainer & Quest Recipe Matrix.", 0.96, 0.65, 0.14, true)
        elseif item and item.method == "Quest NPC" then
            GameTooltip:SetText("Pin Verified Quest NPC", 0, 0.68, 1)
            GameTooltip:AddLine("Click: Pins this verified Artisan Quest NPC directly (Map Pin + TomTom).", 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("Shift-Click: Pins NPC and opens the Trainer & Quest Recipe Matrix.", 0.96, 0.65, 0.14, true)
        else
            GameTooltip:SetText("Open Trainers & Place Waypoint", 0, 0.68, 1)
            GameTooltip:AddLine("Click: Pins this verified trainer (Map Pin + TomTom) and opens the Trainer Selector.", 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine("Shift-Click: Pins trainer and opens the Trainer & Quest Recipe Matrix.", 0.96, 0.65, 0.14, true)
        end
        GameTooltip:Show()
    end)
    openPinBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.openPinBtn = openPinBtn

    local snoozeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    snoozeBtn:SetSize(94, 24)
    snoozeBtn:SetPoint("LEFT", openPinBtn, "RIGHT", 8, 0)
    snoozeBtn:SetText("Snooze")
    snoozeBtn:SetScript("OnClick", function()
        local item = WT.profGateReadyList and WT.profGateReadyList[WT.profGateActiveIndex]
        if item then
            if not item.isDemo and item.tierKey then
                WT.profGateSnoozed[item.tierKey] = item.rank
                NS:Print(string.format("|cffffd100Snoozed:|r %s %s (%d) trainer alert until next login or skill-up.",
                    tostring(item.profession), tostring(item.nextTier), tonumber(item.nextCap) or 150))
            end
            table.remove(WT.profGateReadyList, WT.profGateActiveIndex)
            if #WT.profGateReadyList == 0 then
                f:Hide()
            else
                if WT.profGateActiveIndex > #WT.profGateReadyList then
                    WT.profGateActiveIndex = 1
                end
                WT:RefreshProfGateToast()
            end
        else
            f:Hide()
        end
    end)
    snoozeBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Snooze Alert", 1, 0.82, 0)
        GameTooltip:AddLine("Hides this trainer alert until next login/reload or your next skill-up in this profession.", 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    snoozeBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.snoozeBtn = snoozeBtn

    local dismissBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    dismissBtn:SetSize(100, 24)
    dismissBtn:SetPoint("LEFT", snoozeBtn, "RIGHT", 8, 0)
    dismissBtn:SetText("Dismiss Tier")
    dismissBtn:SetScript("OnClick", function()
        local item = WT.profGateReadyList and WT.profGateReadyList[WT.profGateActiveIndex]
        if item then
            if not item.isDemo and item.tierKey then
                local dismissedMap = WT:GetProfGateDismissedMap()
                dismissedMap[item.tierKey] = true
                NS:Print(string.format("|cffff9900Dismissed:|r %s %s (%d) trainer alert for this character. (Restore anytime with |cffffd100/he profgates reset|r)",
                    tostring(item.profession), tostring(item.nextTier), tonumber(item.nextCap) or 150))
            end
            table.remove(WT.profGateReadyList, WT.profGateActiveIndex)
            if #WT.profGateReadyList == 0 then
                f:Hide()
            else
                if WT.profGateActiveIndex > #WT.profGateReadyList then
                    WT.profGateActiveIndex = 1
                end
                WT:RefreshProfGateToast()
            end
        else
            f:Hide()
        end
    end)
    dismissBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Dismiss This Tier", 1, 0.55, 0.2)
        GameTooltip:AddLine("Remembers dismissal for this character & tier across reloads so it will not nag again until the next profession tier.", 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    dismissBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.dismissBtn = dismissBtn

    PositionProfGateToast(f)
    f:Hide()
    WT.profGateToastFrame = f
    return f
end

function WT:EvaluateProfGateAlerts(manualOpen, levelOverride)
    if (not manualOpen) and (not WT:IsProfGateAlertsEnabled()) then
        if WT.profGateToastFrame and WT.profGateToastFrame:IsShown() then
            WT.profGateToastFrame:Hide()
        end
        return {}
    end
    if (not manualOpen) and NS and type(NS.ShouldYieldToDeathOrResPopup) == "function" and NS:ShouldYieldToDeathOrResPopup() then
        if WT.profGateToastFrame and WT.profGateToastFrame:IsShown() then
            WT.profGateToastFrame:Hide()
        end
        return {}
    end
    if (not manualOpen) and type(InCombatLockdown) == "function" and InCombatLockdown() then
        WT.profGatePendingPostCombat = true
        return {}
    end

    local ready = WT:GetReadyProfessionGates({
        includeSnoozed = manualOpen and true or false,
        includeDismissed = false,
        levelOverride = levelOverride,
    })

    WT.profGateReadyList = ready
    if #ready == 0 then
        if WT.profGateToastFrame and WT.profGateToastFrame:IsShown() then
            WT.profGateToastFrame:Hide()
        end
        return ready
    end

    if WT.profGateActiveIndex < 1 or WT.profGateActiveIndex > #ready then
        WT.profGateActiveIndex = 1
    end
    local f = WT:EnsureProfGateToastFrame()
    WT:RefreshProfGateToast()
    f:Show()
    f:Raise()
    return ready
end

local function RunDeferredProfGateCheck()
    WT.profGateCheckQueued = false
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        WT.profGatePendingPostCombat = true
        return
    end
    pcall(WT.EvaluateProfGateAlerts, WT, false, WT.profGateLastLevelUp)
    WT.profGateLastLevelUp = nil
end

function WT:ScheduleProfGateCheck(delaySec, clearSnoozeOnLevelUp)
    if clearSnoozeOnLevelUp then
        -- Reaching a new character level may unlock new profession tier gates; clear session snooze
        for k in pairs(WT.profGateSnoozed) do
            WT.profGateSnoozed[k] = nil
        end
    end
    if not WT:IsProfGateAlertsEnabled() then return end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        WT.profGatePendingPostCombat = true
        return
    end
    if WT.profGateCheckQueued then return end
    WT.profGateCheckQueued = true
    local d = tonumber(delaySec) or 1.1
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(d, RunDeferredProfGateCheck)
    else
        RunDeferredProfGateCheck()
    end
end

function WT:HandleProfGatesSlash(rest)
    local sub = string.lower(C.Trim(rest or ""))
    if sub == "off" or sub == "disable" then
        WT:SetProfGateAlertsEnabled(false)
        NS:Print("Profession Gate Trainer Unlock alerts: |cffff9900OFF|r (re-enable anytime with |cffffd100/he profgates on|r).")
        return
    elseif sub == "on" or sub == "enable" then
        WT:SetProfGateAlertsEnabled(true)
        NS:Print("Profession Gate Trainer Unlock alerts: |cff00ff00ON|r.")
        return
    elseif sub == "reset" or sub == "clear" then
        local dismissedMap, charKey = WT:GetProfGateDismissedMap()
        for k in pairs(dismissedMap) do dismissedMap[k] = nil end
        for k in pairs(WT.profGateSnoozed) do WT.profGateSnoozed[k] = nil end
        if type(WOWEngineDB) == "table" then WOWEngineDB.profGateToastPos = nil end
        NS:Print(string.format("|cff00ff00Cleared dismissed/snoozed Profession Gate alerts|r for %s.", tostring(charKey)))
        WT:EvaluateProfGateAlerts(true)
        return
    elseif sub == "test" or sub == "demo" or sub == "preview" then
        local ready = WT:EvaluateProfGateAlerts(true)
        if #ready > 0 then
            NS:Print(string.format("Showing live Profession Gate alert (%d ready).", #ready))
            return
        end
        local _, faction = "Forever", "Horde"
        if NS and type(NS.GetContextKeys) == "function" then _, faction = NS:GetContextKeys() end
        local demoProf = "Skinning"
        local demoRank, demoMax, demoNextTier, demoNextCap, demoMethod = 135, 150, "Expert", 225, "Trainer"
        local profCaps = (C and type(C.GetPlayerProfessionCaps) == "function") and C.GetPlayerProfessionCaps() or {}
        for pName, capRec in pairs(profCaps) do
            if type(capRec) == "table" and WT.TRAINER_PINS[faction] and WT.TRAINER_PINS[faction][pName] then
                local rule = GetNextProfGateRule(pName, capRec.maxRank)
                if rule then
                    demoProf = pName
                    demoRank = tonumber(capRec.rank) or rule.minSkill
                    demoMax = tonumber(capRec.maxRank) or rule.baseCap
                    demoNextTier = rule.nextTier
                    demoNextCap = rule.nextCap
                    demoMethod = rule.method or "Trainer"
                    break
                end
            end
        end
        local tr = FindVerifiedTrainerForGate(demoProf, demoNextTier, faction)
        WT.profGateReadyList = {
            {
                profession = demoProf,
                rank = demoRank,
                maxRank = demoMax,
                nextTier = demoNextTier,
                nextCap = demoNextCap,
                method = demoMethod,
                tierKey = MakeProfGateTierKey(demoProf, demoNextCap),
                faction = faction,
                npc = tr and tr.npc or (demoProf .. " Trainer"),
                zone = tr and tr.zone or ((faction == "Alliance") and "Stormwind" or "Orgrimmar"),
                subzone = tr and tr.subzone or nil,
                x = tr and tr.x or nil,
                y = tr and tr.y or nil,
                isDemo = true,
            },
        }
        WT.profGateActiveIndex = 1
        local f = WT:EnsureProfGateToastFrame()
        WT:RefreshProfGateToast()
        f:Show()
        f:Raise()
        NS:Print(string.format("|cff00aeffProfession Gate Preview Toast opened|r (%s -> %s %d). Drag to reposition or click Open Trainers / Pin to test!",
            tostring(demoProf), tostring(demoNextTier), tonumber(demoNextCap) or 225))
        return
    end

    -- Default /he profgates: inspect all ready + upcoming profession trainer gates on demand
    local ready, upcoming = WT:GetReadyProfessionGates({ includeSnoozed = true, includeDismissed = true })
    local activeReady = WT:EvaluateProfGateAlerts(true)
    NS:Print(string.format("=== Profession Gate Trainer Unlocks (%s Lv%d) ===",
        tostring((C and C.GetPlayerName and C.GetPlayerName()) or "Player"), GetPlayerLevelSafe()))
    if #ready > 0 then
        for _, g in ipairs(ready) do
            local stateTag = g.isDismissed and " |cffaaaaaa[Dismissed]|r" or (g.isSnoozed and " |cffffd100[Snoozed]|r" or " |cff00ff88[READY]|r")
            local locStr = tostring(g.zone or "") .. ((g.subzone and g.subzone ~= "") and (" - " .. g.subzone) or "")
            local coordStr = (g.x and g.y) and string.format(" (%.1f, %.1f)", tonumber(g.x) or 0, tonumber(g.y) or 0) or ""
            NS:Print(string.format("  |cffffd100%s|r %d/%d -> %s%s (%d)|r%s — %s (%s%s)",
                tostring(g.profession), tonumber(g.rank) or 0, tonumber(g.maxRank) or 75,
                TIER_COLOR[g.nextTier] or "|cffffd100", tostring(g.nextTier), tonumber(g.nextCap) or 150,
                stateTag, tostring(g.npc or "Trainer"), locStr, coordStr))
        end
        if #activeReady == 0 then
            NS:Print("  All ready gates above are currently dismissed. Run |cffffd100/he profgates reset|r to re-enable toast notifications.")
        end
    else
        NS:Print("  No profession trainer tier upgrades are unlocked yet on this character.")
    end
    if #upcoming > 0 then
        NS:Print("  |cff9ec5ffUpcoming Gates:|r")
        for _, u in ipairs(upcoming) do
            NS:Print(string.format("    %s %d/%d -> %s (%d) unlocks at Skill %d + Lv %d (%s)",
                tostring(u.profession), tonumber(u.rank) or 0, tonumber(u.maxRank) or 75,
                tostring(u.nextTier), tonumber(u.nextCap) or 150,
                tonumber(u.minSkill) or 50, tonumber(u.reqLevel) or 1, tostring(u.method or "Trainer")))
        end
    end
    NS:Print("  Subcommands: |cffffd100/he profgates test|r | |cffffd100reset|r | |cffffd100on|r | |cffffd100off|r")
end
