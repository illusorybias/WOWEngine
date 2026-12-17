local addonName, NS = ...
-- ============================================================================
-- ForeverSenseCore.lua -- Automatic Dual Mining & Herbalism Tracking Swapper
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Path A: Smart Auto-Cycle via C_Minimap.SetTracking (9 Safety Pause Gates)
-- Path B: Zero-Taint SecureActionButtonTemplate 1-Click Pill + Native Keybind
-- Auto-Detects Dual Mining + Herbalism ONLY (0.00 ms dormant on all other alts)
-- 100% Free Forever (MIT) | 100% Blizzard TOS-Compliant | Zero Global Leaks
-- ============================================================================

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local GetTime = GetTime
local str_lower, str_find, str_gsub, str_format = string.lower, string.find, string.gsub, string.format
local math_floor, math_max, math_min = math.floor, math.max, math.min

-- Universal zero-conflict Standalone <-> WOWEngine single-instance guard
_G.WOWEngineModules = _G.WOWEngineModules or {}
local isWOWEngineHost = (type(NS) == "table" and (NS.Brand == "IllusoryBias" or type(NS.RegisterSuiteModule) == "function"))
local existingMod = _G.WOWEngineModules["ForeverSense"]
if (_G.ForeverSenseLoaded and type(_G.ForeverSense) == "table")
    or (type(existingMod) == "table" and type(existingMod.api) == "table")
then
    local liveAPI = (type(_G.ForeverSense) == "table" and _G.ForeverSense) or existingMod.api
    if type(NS) == "table" and type(liveAPI) == "table" then
        NS.ForeverSense = liveAPI
        if liveAPI.AttachWOWEngine then
            pcall(liveAPI.AttachWOWEngine, liveAPI, NS)
        end
    end
    return
end

-- Native WoW Keybindings UI labels for Bindings.xml
_G.BINDING_HEADER_FOREVERSENSE = "ForeverSense (Mining / Herbalism Swapper)"
_G["BINDING_NAME_CLICK ForeverSenseSwapBtn:LeftButton"] = "Swap Find Minerals / Find Herbs"

local FS = {}
FS.VERSION = "1.0.0"
FS.ADDON_NAME = addonName or "ForeverSense"
FS.IS_WOWENGINE_HOST = isWOWEngineHost

-- Verified WoW: Forever (1.60.1 / Interface 16001) Tracking Spells & Icons
FS.FIND_MINERALS_ID = 2580
FS.FIND_MINERALS_NAME = "Find Minerals"
FS.MINING_ICON = "Interface\\Icons\\Spell_Nature_Earthquake"

FS.FIND_HERBS_ID = 2383
FS.FIND_HERBS_NAME = "Find Herbs"
FS.HERB_ICON = "Interface\\Icons\\INV_Misc_Flower_02"

FS.MIN_INTERVAL = 2
FS.MAX_INTERVAL = 10
FS.DEFAULT_INTERVAL = 3

-- Runtime state (strictly in-memory)
FS.wowEngineNS = isWOWEngineHost and NS or nil
FS.hasMining = false
FS.hasHerbalism = false
FS.isDualGatherer = false
FS.miningTrackIndex = nil
FS.herbsTrackIndex = nil
FS.activeTrack = "NONE" -- "MINING" | "HERBS" | "OTHER" | "NONE"
FS.otherTrackName = nil
FS.isLooting = false
FS.userPaused = false
FS.pauseReason = nil
FS.setTrackingBlocked = false
FS.lastSwapAt = 0
FS.nextSwapAt = 0
FS.cycleTicker = nil
FS.uiListeners = {}
FS._everAnnouncedDual = false

-- ============================================================================
-- Interface 16001 (12.0 Engine) Secret-Value Safe Wrappers
-- ============================================================================

local function IsSecretVal(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

local function SafeBool(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) then return false end
    return v and true or false
end

local function SafeStr(fn, ...)
    if type(fn) ~= "function" then return "" end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) or type(v) ~= "string" then return "" end
    return v
end

local function SafeTrackingInfo(idx)
    if not (C_Minimap and type(C_Minimap.GetTrackingInfo) == "function") then
        return nil, false, nil, nil
    end
    local ok, a, _, c, d, _, f = pcall(C_Minimap.GetTrackingInfo, idx)
    if not ok or IsSecretVal(a) then
        return nil, false, nil, nil
    end
    if type(a) == "table" then
        local name = (not IsSecretVal(a.name) and type(a.name) == "string") and a.name or nil
        local active = (not IsSecretVal(a.active)) and (a.active == true)
        local spellID = (not IsSecretVal(a.spellID)) and tonumber(a.spellID) or nil
        local kind = (not IsSecretVal(a.type) and type(a.type) == "string") and a.type or nil
        return name, active, spellID, kind
    end
    local name = (type(a) == "string") and a or nil
    local active = (not IsSecretVal(c)) and (c == true)
    local kind = (not IsSecretVal(d) and type(d) == "string") and d or nil
    local spellID = (not IsSecretVal(f)) and tonumber(f) or nil
    return name, active, spellID, kind
end

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

-- ============================================================================
-- Print & UI Event Bus
-- ============================================================================

function FS:Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[ForeverSense]|r " .. tostring(msg))
    end
end

function FS:RegisterUIListener(id, fn)
    if type(id) == "string" and type(fn) == "function" then
        self.uiListeners[id] = fn
    end
end

function FS:NotifyUI(kind, payload)
    for _, fn in pairs(self.uiListeners) do
        pcall(fn, kind, payload)
    end
end

-- ============================================================================
-- SavedVariables Management (Account + Per-Char, Unified with WOWEngineDB)
-- ============================================================================

function FS:GetDB()
    local root
    if self.IS_WOWENGINE_HOST and type(WOWEngineDB) == "table" then
        root = EnsureTable(WOWEngineDB, "foreverSense")
    else
        if type(_G.ForeverSenseDB) ~= "table" then
            _G.ForeverSenseDB = {}
        end
        root = _G.ForeverSenseDB
    end

    root.schemaVersion = 1
    local s = EnsureTable(root, "settings")
    if s.theme ~= "navy" and s.theme ~= "wow" then s.theme = "navy" end
    if s.autoCycle == nil then s.autoCycle = true end
    local iv = tonumber(s.intervalSecs)
    if (not iv) or iv < self.MIN_INTERVAL or iv > self.MAX_INTERVAL then
        s.intervalSecs = self.DEFAULT_INTERVAL
    else
        s.intervalSecs = math_floor(iv + 0.5)
    end
    if s.pauseInCity == nil then s.pauseInCity = true end
    if s.pauseInInstance == nil then s.pauseInInstance = true end
    if s.showPill == nil then s.showPill = true end
    if s.pillLocked == nil then s.pillLocked = false end
    if type(s.pillPos) ~= "table" then
        s.pillPos = { point = "CENTER", x = 0, y = -170 }
    else
        if type(s.pillPos.point) ~= "string" then s.pillPos.point = "CENTER" end
        if type(s.pillPos.x) ~= "number" then s.pillPos.x = 0 end
        if type(s.pillPos.y) ~= "number" then s.pillPos.y = -170 end
    end
    if s.separateMinimapIcon == nil then s.separateMinimapIcon = false end
    if type(s.minimapAngle) ~= "number" then s.minimapAngle = 130 end
    if s.guideSeen == nil then s.guideSeen = false end

    -- Sync top-level convenience keys for IllusoryBiasHub
    root.separateMinimapIcon = (s.separateMinimapIcon == true)
    root.minimapAngle = s.minimapAngle

    return root
end

function FS:GetSettings()
    return self:GetDB().settings
end

function FS:GetCharDB()
    if type(_G.ForeverSenseCharDB) ~= "table" then
        _G.ForeverSenseCharDB = {}
    end
    return _G.ForeverSenseCharDB
end

-- ============================================================================
-- 3-Layer Dual-Gatherer Auto-Detection (Mining + Herbalism ONLY!)
-- ============================================================================

function FS:ScanTrackingSlots()
    self.miningTrackIndex = nil
    self.herbsTrackIndex = nil
    self.activeTrack = "NONE"
    self.otherTrackName = nil

    if not (C_Minimap and type(C_Minimap.GetNumTrackingTypes) == "function") then
        return
    end
    local okN, numTypes = pcall(C_Minimap.GetNumTrackingTypes)
    if (not okN) or IsSecretVal(numTypes) or type(numTypes) ~= "number" then
        return
    end

    for i = 1, numTypes do
        local name, active, spellID, kind = SafeTrackingInfo(i)
        local isMining = (spellID == self.FIND_MINERALS_ID) or (name == self.FIND_MINERALS_NAME)
        local isHerbs = (spellID == self.FIND_HERBS_ID) or (name == self.FIND_HERBS_NAME)
        if isMining then
            self.miningTrackIndex = i
            if active then self.activeTrack = "MINING" end
        elseif isHerbs then
            self.herbsTrackIndex = i
            if active then self.activeTrack = "HERBS" end
        elseif active and kind == "spell" then
            -- Respect any other active spell tracker (Track Beasts, Find Treasure, Sense Demons, etc.)
            self.otherTrackName = name or "Other Tracking"
        end
    end
    if self.activeTrack == "NONE" and self.otherTrackName then
        self.activeTrack = "OTHER"
    end
end

function FS:DetectDualGatherer(announceIfNew)
    local hasMining = false
    local hasHerbalism = false

    -- Layer 1: Classic/Forever GetSkillLineInfo scan
    if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local okNum, numLines = pcall(GetNumSkillLines)
        if okNum and type(numLines) == "number" then
            for i = 1, numLines do
                local okL, sName, isHeader = pcall(GetSkillLineInfo, i)
                if okL and (not IsSecretVal(sName)) and (not isHeader) and type(sName) == "string" then
                    local low = str_lower(sName)
                    if low == "mining" then hasMining = true end
                    if low == "herbalism" then hasHerbalism = true end
                end
            end
        end
    end

    -- Layer 2: C_TradeSkillUI fallback (works even if Skills tab headers are collapsed!)
    if (not hasMining or not hasHerbalism)
        and type(C_TradeSkillUI) == "table"
        and type(C_TradeSkillUI.GetAllProfessionTradeSkillLines) == "function"
        and type(C_TradeSkillUI.GetProfessionInfoBySkillLineID) == "function"
    then
        local okList, ids = pcall(C_TradeSkillUI.GetAllProfessionTradeSkillLines)
        if okList and type(ids) == "table" then
            for _, lineID in ipairs(ids) do
                local okP, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, lineID)
                if okP and type(info) == "table" and type(info.professionName) == "string" then
                    local low = str_lower(info.professionName)
                    local rank = tonumber(info.skillLevel) or 0
                    if rank > 0 or (tonumber(info.maxSkillLevel) or 0) > 0 then
                        if low == "mining" then hasMining = true end
                        if low == "herbalism" then hasHerbalism = true end
                    end
                end
            end
        end
    end

    -- Layer 3: Spellbook (Find Minerals 2580 / Find Herbs 2383) + C_Minimap tracking presence
    self:ScanTrackingSlots()
    if (not hasMining) and (SafeBool(IsSpellKnown, self.FIND_MINERALS_ID) or self.miningTrackIndex ~= nil) then
        hasMining = true
    end
    if (not hasHerbalism) and (SafeBool(IsSpellKnown, self.FIND_HERBS_ID) or self.herbsTrackIndex ~= nil) then
        hasHerbalism = true
    end

    local prevDual = self.isDualGatherer
    self.hasMining = hasMining
    self.hasHerbalism = hasHerbalism
    self.isDualGatherer = (hasMining and hasHerbalism)

    if self.isDualGatherer then
        if (not prevDual) and announceIfNew and (not self._everAnnouncedDual) then
            self._everAnnouncedDual = true
            self:Print("Dual |cfff5a623Mining|r + |cff4cff88Herbalism|r detected! ForeverSense is active (/fs for settings, /fs guide for tutorial).")
        end
    end

    self:SyncCycleTicker()
    self:NotifyUI("DETECTION_UPDATED", self.isDualGatherer)
    return self.isDualGatherer
end

function FS:IsDualGatherer()
    return self.isDualGatherer == true
end

-- ============================================================================
-- 9 Safety Pause Gates & Path A Smart Auto-Cycle (C_Minimap.SetTracking)
-- ============================================================================

local PAUSE_LABELS = {
    NOT_DUAL           = "Dormant (Needs Mining + Herbalism)",
    MANUAL_OFF         = "Manual Mode",
    USER_PAUSED        = "Paused",
    PROTECTED_FALLBACK = "Click/Keybind Only",
    COMBAT             = "Paused (Combat)",
    DEAD               = "Paused (Dead)",
    CASTING            = "Paused (Gathering)",
    LOOTING            = "Paused (Looting)",
    FLIGHT             = "Paused (Flight Path)",
    AFK                = "Paused (AFK)",
    INSTANCE           = "Paused (Instance)",
    CITY               = "Paused (Rested/City)",
    OTHER_TRACK        = "Yielding (Other Tracker)",
}

function FS:FormatPauseLabel(reason)
    if not reason then return "Auto-Cycling" end
    if reason == "OTHER_TRACK" and self.otherTrackName then
        return "Yielding (" .. tostring(self.otherTrackName) .. ")"
    end
    return PAUSE_LABELS[reason] or tostring(reason)
end

function FS:EvaluatePauseReason()
    if not self.isDualGatherer then return "NOT_DUAL" end
    local s = self:GetSettings()
    if s.autoCycle ~= true then return "MANUAL_OFF" end
    if self.userPaused == true then return "USER_PAUSED" end
    if self.setTrackingBlocked == true then return "PROTECTED_FALLBACK" end
    if SafeBool(InCombatLockdown) then return "COMBAT" end
    if SafeBool(UnitIsDeadOrGhost, "player") then return "DEAD" end
    if SafeStr(UnitCastingInfo, "player") ~= "" or SafeStr(UnitChannelInfo, "player") ~= "" then
        return "CASTING"
    end
    if self.isLooting == true then return "LOOTING" end
    if SafeBool(UnitOnTaxi, "player") or SafeBool(IsFlying) then return "FLIGHT" end
    if SafeBool(UnitIsAFK, "player") then return "AFK" end
    if s.pauseInInstance ~= false and type(IsInInstance) == "function" then
        local okI, inInst, instType = pcall(IsInInstance)
        if okI and (not IsSecretVal(inInst)) and inInst and instType ~= "none" then
            return "INSTANCE"
        end
    end
    if s.pauseInCity ~= false and SafeBool(IsResting) then
        return "CITY"
    end
    if self.otherTrackName ~= nil then
        return "OTHER_TRACK"
    end
    return nil
end

function FS:GetNextSwapTarget()
    if self.activeTrack == "MINING" then
        return "HERBS", self.FIND_HERBS_NAME, self.herbsTrackIndex
    end
    return "MINING", self.FIND_MINERALS_NAME, self.miningTrackIndex
end

function FS:GetNextSwapSpellName()
    local _, spellName = self:GetNextSwapTarget()
    return spellName
end

function FS:ExecuteTrackSwap()
    if not self.isDualGatherer then return false, "NOT_DUAL" end
    if SafeBool(InCombatLockdown) then return false, "COMBAT" end
    self:ScanTrackingSlots()
    if self.otherTrackName then return false, "OTHER_TRACK" end

    local nextKey, nextName, nextIdx = self:GetNextSwapTarget()
    if not nextIdx then
        return false, "NO_TRACK_INDEX"
    end
    if not (C_Minimap and type(C_Minimap.SetTracking) == "function") then
        self.setTrackingBlocked = true
        self:SyncCycleTicker()
        return false, "NO_API"
    end

    local ok, err = pcall(C_Minimap.SetTracking, nextIdx, true)
    if not ok then
        self.setTrackingBlocked = true
        self:SyncCycleTicker()
        self:Print("|cfff5a623Auto-Cycle paused:|r client restricted SetTracking. Use Left-Click on the pill or your ForeverSense keybind to swap anytime!")
        self:NotifyUI("TRACK_UPDATED")
        return false, tostring(err)
    end

    local now = GetTime()
    local iv = tonumber(self:GetSettings().intervalSecs) or self.DEFAULT_INTERVAL
    self.activeTrack = nextKey
    self.lastSwapAt = now
    self.nextSwapAt = now + iv
    self:GetCharDB().lastActiveTrack = nextKey
    self:NotifyUI("TRACK_UPDATED", nextKey)
    return true, nextName
end

function FS:OnCycleTick()
    if not self.isDualGatherer then
        self:SyncCycleTicker()
        return
    end
    local reason = self:EvaluatePauseReason()
    local reasonChanged = (reason ~= self.pauseReason)
    self.pauseReason = reason

    if reason ~= nil then
        if reasonChanged then
            self:NotifyUI("PAUSE_UPDATED", reason)
        end
        return
    end

    local now = GetTime()
    local iv = tonumber(self:GetSettings().intervalSecs) or self.DEFAULT_INTERVAL
    if (self.nextSwapAt or 0) <= 0 then
        self.nextSwapAt = now + iv
    end
    if now >= self.nextSwapAt then
        self:ExecuteTrackSwap()
    else
        self:NotifyUI("TICK_PROGRESS")
    end
end

function FS:SyncCycleTicker()
    local s = self:GetSettings()
    local shouldRun = self.isDualGatherer
        and (s.autoCycle == true)
        and (not self.userPaused)
        and (not self.setTrackingBlocked)

    if shouldRun then
        if not self.cycleTicker and C_Timer and C_Timer.NewTicker then
            local now = GetTime()
            local iv = tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL
            if (self.nextSwapAt or 0) <= now then
                self.nextSwapAt = now + iv
            end
            self.cycleTicker = C_Timer.NewTicker(0.25, function()
                FS:OnCycleTick()
            end)
        end
    else
        if self.cycleTicker and self.cycleTicker.Cancel then
            self.cycleTicker:Cancel()
            self.cycleTicker = nil
        end
    end
    self.pauseReason = self:EvaluatePauseReason()
end

function FS:SetAutoCycle(enabled, quiet)
    local s = self:GetSettings()
    s.autoCycle = (enabled == true)
    if s.autoCycle then
        self.userPaused = false
        self.setTrackingBlocked = false
        self.nextSwapAt = GetTime() + (tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL)
    end
    self:SyncCycleTicker()
    if not quiet then
        self:Print("Auto-Cycle: " .. (s.autoCycle and ("|cff4cff88ON|r (every " .. tostring(s.intervalSecs) .. "s)") or "|cfff5a623OFF (Manual Pill / Keybind)|r"))
    end
    self:NotifyUI("SETTINGS_UPDATED")
end

function FS:TogglePause(quiet)
    local s = self:GetSettings()
    if s.autoCycle ~= true then
        self:SetAutoCycle(true, quiet)
        return
    end
    self.userPaused = not self.userPaused
    if not self.userPaused then
        self.nextSwapAt = GetTime() + (tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL)
    end
    self:SyncCycleTicker()
    if not quiet then
        self:Print("Auto-Cycle: " .. (self.userPaused and "|cfff5a623PAUSED|r (Right-Click pill or /fs toggle to resume)" or "|cff4cff88RESUMED|r"))
    end
    self:NotifyUI("SETTINGS_UPDATED")
end

function FS:SetInterval(secs, quiet)
    local n = math_floor((tonumber(secs) or self.DEFAULT_INTERVAL) + 0.5)
    n = math_max(self.MIN_INTERVAL, math_min(self.MAX_INTERVAL, n))
    local s = self:GetSettings()
    s.intervalSecs = n
    self.nextSwapAt = GetTime() + n
    if not quiet then
        self:Print(str_format("Auto-Cycle interval set to |cff00aeff%ds|r.", n))
    end
    self:NotifyUI("SETTINGS_UPDATED")
    return n
end

-- ============================================================================
-- WOWEngine Bridge Attachment
-- ============================================================================

function FS:AttachWOWEngine(weNS)
    if type(weNS) ~= "table" then return end
    self.wowEngineNS = weNS
    weNS.ForeverSense = self
    self:NotifyUI("THEME_UPDATED")
end

-- ============================================================================
-- Event Wiring (Strictly Passive When Dormant -- 0.00 ms Idle CPU!)
-- ============================================================================

local evtFrame = CreateFrame("Frame")
evtFrame:RegisterEvent("PLAYER_LOGIN")
evtFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
evtFrame:RegisterEvent("SKILL_LINES_CHANGED")
evtFrame:RegisterEvent("SPELLS_CHANGED")
evtFrame:RegisterEvent("MINIMAP_UPDATE_TRACKING")
evtFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
evtFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
evtFrame:RegisterEvent("LOOT_OPENED")
evtFrame:RegisterEvent("LOOT_CLOSED")
evtFrame:RegisterEvent("PLAYER_UPDATE_RESTING")
evtFrame:RegisterEvent("PLAYER_CONTROL_LOST")
evtFrame:RegisterEvent("PLAYER_CONTROL_GAINED")
evtFrame:RegisterEvent("PLAYER_DEAD")
evtFrame:RegisterEvent("PLAYER_ALIVE")
evtFrame:RegisterEvent("PLAYER_UNGHOST")

local unitEvt = CreateFrame("Frame")
if unitEvt.RegisterUnitEvent then
    unitEvt:RegisterUnitEvent("PLAYER_FLAGS_CHANGED", "player")
    unitEvt:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
    unitEvt:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
    unitEvt:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    unitEvt:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
else
    unitEvt:RegisterEvent("PLAYER_FLAGS_CHANGED")
end

unitEvt:SetScript("OnEvent", function(_, _, unit)
    if unit and unit ~= "player" then return end
    if not FS.isDualGatherer then return end
    FS.pauseReason = FS:EvaluatePauseReason()
    FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
end)

evtFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        FS:GetDB()
        FS:GetCharDB()
        FS:DetectDualGatherer(false)
        if C_Timer and C_Timer.After then
            -- Second pass after 1.5s once client finishes populating C_Minimap tracking list
            C_Timer.After(1.5, function()
                FS:DetectDualGatherer(false)
            end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        FS:DetectDualGatherer(false)
    elseif event == "SKILL_LINES_CHANGED" or event == "SPELLS_CHANGED" then
        FS:DetectDualGatherer(true)
    elseif event == "MINIMAP_UPDATE_TRACKING" then
        if not FS.isDualGatherer then return end
        FS:ScanTrackingSlots()
        FS.pauseReason = FS:EvaluatePauseReason()
        FS:NotifyUI("TRACK_UPDATED", FS.activeTrack)
    elseif event == "LOOT_OPENED" then
        FS.isLooting = true
        if FS.isDualGatherer then
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
        end
    elseif event == "LOOT_CLOSED" then
        FS.isLooting = false
        if FS.isDualGatherer then
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if FS.isDualGatherer then
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("COMBAT_ENDED")
        end
    elseif event == "PLAYER_DEAD" then
        if FS.isDualGatherer then
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PLAYER_DEAD")
        end
    else
        if FS.isDualGatherer then
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
        end
    end
end)

-- ============================================================================
-- Export Global Single-Instance Bridge & WOWEngine Suite Registration
-- ============================================================================

_G.ForeverSenseLoaded = true
_G.ForeverSense = FS
if type(NS) == "table" then
    NS.ForeverSense = FS
end

local fsDescriptor = {
    id = "ForeverSense",
    title = "ForeverSense",
    version = FS.VERSION,
    standalone = not isWOWEngineHost,
    owner = isWOWEngineHost and "WOWEngine" or FS.ADDON_NAME,
    slash = "/fs",
    api = FS,
    attachWOWEngine = function(weNS)
        FS:AttachWOWEngine(weNS)
    end,
}

if isWOWEngineHost and type(NS) == "table" and type(NS.RegisterSuiteModule) == "function" then
    NS:RegisterSuiteModule("ForeverSense", fsDescriptor)
else
    _G.WOWEngineModules["ForeverSense"] = fsDescriptor
end
