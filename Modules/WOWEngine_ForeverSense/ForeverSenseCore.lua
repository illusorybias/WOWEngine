local addonName, NS = ...
-- ============================================================================
-- ForeverSenseCore.lua -- Universal Multi-Tracker Swapper (WoW: Forever 1.60.1)
-- Auto-discovers ALL mutually-exclusive spell trackers on the character:
--   * Gathering: Find Minerals (2580), Find Herbs (2383)
--   * Hunter:    Track Beasts, Humanoids, Undead, Hidden, Elementals, Demons, Giants, Dragonkin
--   * Class/Racial: Undead Track Undead, Paladin Sense Undead, Warlock Sense Demons,
--                   Dwarf Find Treasure, Druid Track Humanoids (Cat Form safe) & any custom Forever tracker!
-- Path A: Smart N-Way Round-Robin Auto-Cycle (C_Minimap.SetTracking, 9 Safety Gates)
-- Path B: Zero-Taint SecureActionButtonTemplate 1-Click Pill + Native Keybind
-- Activates ONLY when >= 2 exclusive spell trackers are known (0.00 ms dormant otherwise!)
-- 100% Free Forever (MIT) | 100% Blizzard TOS-Compliant | Zero Global Leaks
-- ============================================================================

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local GetTime = GetTime
local str_lower, str_find, str_gsub, str_format = string.lower, string.find, string.gsub, string.format
local math_floor, math_max, math_min = math.floor, math.max, math.min
local tbl_insert = table.insert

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
_G.BINDING_HEADER_FOREVERSENSE = "ForeverSense (Universal Multi-Tracker Swapper)"
_G["BINDING_NAME_CLICK ForeverSenseSwapBtn:LeftButton"] = "Cycle Next Enabled Tracker"

local FS = {}
FS.VERSION = "1.2.0"
FS.ADDON_NAME = addonName or "ForeverSense"
FS.IS_WOWENGINE_HOST = isWOWEngineHost

-- Verified WoW: Forever (1.60.1 / Interface 16001) Exclusive Spell-Tracker Fallback Catalog
-- Primary discovery ALWAYS reads live C_Minimap.GetTrackingInfo(i) where type == "spell" first,
-- so any Undead racial or custom WoW: Forever 1.60.1 spell tracker is auto-discovered immediately!
FS.FIND_MINERALS_ID = 2580
FS.FIND_HERBS_ID = 2383
FS.TRACK_HUMANOIDS_HUNTER_ID = 19883
FS.FEIGN_DEATH_ID = 5384
FS.MINING_ICON = "Interface\\Icons\\Spell_Nature_Earthquake"
FS.HERB_ICON = "Interface\\Icons\\INV_Misc_Flower_02"

FS.KNOWN_TRACKER_CATALOG = {
    { spellID = 2580,  name = "Find Minerals",    short = "Minerals",   icon = "Interface\\Icons\\Spell_Nature_Earthquake",       isGathering = true },
    { spellID = 2383,  name = "Find Herbs",       short = "Herbs",      icon = "Interface\\Icons\\INV_Misc_Flower_02",            isGathering = true },
    { spellID = 2481,  name = "Find Treasure",    short = "Treasure",   icon = "Interface\\Icons\\Racial_Dwarf_FindTreasure",     isGathering = false },
    { spellID = 1494,  name = "Track Beasts",     short = "Beasts",     icon = "Interface\\Icons\\Ability_Tracking",              isGathering = false },
    { spellID = 19883, name = "Track Humanoids",  short = "Humanoids",  icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",    isGathering = false },
    { spellID = 5225,  name = "Track Humanoids",  short = "Humanoids",  icon = "Interface\\Icons\\Ability_Tracking",              isGathering = false, druidCat = true },
    { spellID = 19884, name = "Track Undead",     short = "Undead",     icon = "Interface\\Icons\\Spell_Shadow_DarkSummoning",    isGathering = false },
    { spellID = 5502,  name = "Sense Undead",     short = "Undead",     icon = "Interface\\Icons\\Spell_Holy_SenseUndead",        isGathering = false },
    { spellID = 19885, name = "Track Hidden",     short = "Hidden",     icon = "Interface\\Icons\\Ability_Stealth",               isGathering = false },
    { spellID = 19880, name = "Track Elementals", short = "Elementals", icon = "Interface\\Icons\\Spell_Frost_SummonWaterElemental", isGathering = false },
    { spellID = 19878, name = "Track Demons",     short = "Demons",     icon = "Interface\\Icons\\Spell_Shadow_SummonFelHunter",  isGathering = false },
    { spellID = 5500,  name = "Sense Demons",     short = "Demons",     icon = "Interface\\Icons\\Spell_Shadow_Metamorphosis",    isGathering = false },
    { spellID = 19882, name = "Track Giants",     short = "Giants",     icon = "Interface\\Icons\\Ability_Racial_Avatar",         isGathering = false },
    { spellID = 19879, name = "Track Dragonkin",  short = "Dragonkin",  icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01",       isGathering = false },
}

local CATALOG_BY_ID = {}
local CATALOG_BY_NAME = {}
for _, entry in ipairs(FS.KNOWN_TRACKER_CATALOG) do
    CATALOG_BY_ID[entry.spellID] = entry
    local nLow = str_lower(entry.name)
    if not CATALOG_BY_NAME[nLow] then
        CATALOG_BY_NAME[nLow] = entry
    end
end

FS.MIN_INTERVAL = 2
FS.MAX_INTERVAL = 10
FS.DEFAULT_INTERVAL = 3
FS.SINGLE_LOCK_RETRY_THROTTLE = 0.50
FS.SINGLE_LOCK_MAX_AUTO_RETRIES = 3
FS.PVP_HUMANOIDS_RETRY_THROTTLE = 0.50
FS.PVP_HUMANOIDS_MAX_RETRIES = 3

-- Runtime state (strictly in-memory)
FS.wowEngineNS = isWOWEngineHost and NS or nil
FS.availableTrackers = {}    -- ordered array of { key, spellID, name, short, icon, minimapIndex, active, isGathering, druidCat }
FS.availableByKey = {}       -- [key] = tracker record
FS.hasMultipleTrackers = false
FS.isDualGatherer = false    -- backwards-compatible alias (= hasMultipleTrackers)
FS.activeKey = nil           -- key of currently active exclusive spell tracker
FS.activeTracker = nil       -- table of currently active exclusive spell tracker
FS.unselectedActiveName = nil -- non-nil if player manually enabled an exclusive spell tracker NOT in cycle
FS._managedActiveKey = nil    -- last tracker key known to be selected/activated by ForeverSense
FS._singleLockAppliedKey = nil
FS._singleLockConfirmedByAPI = false
FS._singleLockPreSwapKey = nil
FS._externalOverrideKey = nil
FS._pendingSingleLock = false
FS._lastSingleLockAttemptAt = 0
FS._lastSingleLockAttemptKey = nil
FS._singleLockRetryCount = 0
FS._singleLockVerifyQueued = false
FS._pvpHumanoidsLockActive = false
FS._pendingPvPHumanoids = false
FS._pvpBlockedAlert = false
FS._pvpCombatSetTrackingBlocked = false
FS._pvpManualOverrideInCombat = false
FS._lastPvPHumanoidsAttemptAt = 0
FS._pvpHumanoidsRetryCount = 0
FS._pvpVerifyQueued = false
FS._prePvPActiveKey = nil
FS._prePvPWasAlreadyHumanoids = false
FS._pendingPostPvPRestoreKey = nil
FS._duelActive = false
FS._duelRequested = false
FS.isLooting = false
FS.userPaused = false
FS.pauseReason = nil
FS.setTrackingBlocked = false
FS.lastSwapAt = 0
FS.nextSwapAt = 0
FS.cycleTicker = nil
FS.uiListeners = {}
FS._everAnnouncedActive = false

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
        return nil, nil, false, nil, nil
    end
    local ok, a, b, c, d, _, f = pcall(C_Minimap.GetTrackingInfo, idx)
    if not ok or IsSecretVal(a) then
        return nil, nil, false, nil, nil
    end
    if type(a) == "table" then
        local name = (not IsSecretVal(a.name) and type(a.name) == "string") and a.name or nil
        local tex = (not IsSecretVal(a.texture)) and a.texture or nil
        local active = (not IsSecretVal(a.active)) and (a.active == true)
        local spellID = (not IsSecretVal(a.spellID)) and tonumber(a.spellID) or nil
        local kind = (not IsSecretVal(a.type) and type(a.type) == "string") and a.type or nil
        return name, tex, active, spellID, kind
    end
    local name = (type(a) == "string") and a or nil
    local tex = (not IsSecretVal(b)) and b or nil
    local active = (not IsSecretVal(c)) and (c == true)
    local kind = (not IsSecretVal(d) and type(d) == "string") and d or nil
    local spellID = (not IsSecretVal(f)) and tonumber(f) or nil
    return name, tex, active, spellID, kind
end

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

local function MakeTrackerKey(spellID, name)
    local sid = tonumber(spellID)
    if sid and sid > 0 then
        return "id:" .. tostring(sid)
    end
    local clean = str_lower(str_gsub(str_gsub(tostring(name or ""), "^%s+", ""), "%s+$", ""))
    return "name:" .. clean
end

local function DeriveShortName(name, catalogEntry)
    if catalogEntry and catalogEntry.short then
        return catalogEntry.short
    end
    local s = tostring(name or "Tracker")
    s = str_gsub(s, "^Track%s+", "")
    s = str_gsub(s, "^Find%s+", "")
    s = str_gsub(s, "^Sense%s+", "")
    if #s > 12 then
        s = string.sub(s, 1, 12)
    end
    return s
end

local function IsTrackerUsableNow(rec)
    if type(rec) ~= "table" then return false end
    if rec.druidCat then
        -- Druid Track Humanoids (5225) requires Cat Form -- skip cleanly when not usable!
        if type(IsUsableSpell) == "function" then
            local ok, usable = pcall(IsUsableSpell, rec.spellID or rec.name)
            if ok and (not IsSecretVal(usable)) and (not usable) then
                return false
            end
        elseif C_Spell and type(C_Spell.IsSpellUsable) == "function" then
            local ok, usable = pcall(C_Spell.IsSpellUsable, rec.spellID or rec.name)
            if ok and (not IsSecretVal(usable)) and (not usable) then
                return false
            end
        end
    end
    return true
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
-- SavedVariables Management (Account Settings + Per-Character Selected Trackers)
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

    root.schemaVersion = 2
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
    if s.hunterPvPHumanoids == nil then s.hunterPvPHumanoids = true end
    if s.showPill == nil then s.showPill = true end
    if s.showIconStrip == nil then s.showIconStrip = true end
    if s.stripCollapsed == nil then s.stripCollapsed = false end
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
    EnsureTable(_G.ForeverSenseCharDB, "selectedTrackers")
    return _G.ForeverSenseCharDB
end

-- ============================================================================
-- Universal Exclusive Spell-Tracker Auto-Discovery (C_Minimap + Spellbook)
-- Strictly ignores non-exclusive town/service filters (type ~= "spell")!
-- ============================================================================

function FS:InitDefaultSelectionsIfNeeded()
    local cdb = self:GetCharDB()
    if cdb.defaultsInitialized == true then return end
    if #self.availableTrackers < 2 then return end

    local sel = cdb.selectedTrackers
    local hasMineKey, hasHerbKey = nil, nil
    local firstGatherKey, firstOtherKey = nil, nil

    for _, t in ipairs(self.availableTrackers) do
        if t.spellID == self.FIND_MINERALS_ID or str_lower(t.name) == "find minerals" then
            hasMineKey = t.key
        elseif t.spellID == self.FIND_HERBS_ID or str_lower(t.name) == "find herbs" then
            hasHerbKey = t.key
        end
        if t.isGathering and not firstGatherKey then
            firstGatherKey = t.key
        elseif (not t.isGathering) and not firstOtherKey then
            firstOtherKey = t.key
        end
    end

    -- Smart first-time default:
    -- 1. If character has BOTH Mining + Herbalism -> default those 2 ON (others ready on strip!)
    -- 2. Else if 1 gathering + 1 class/racial tracker -> default those 2 ON
    -- 3. Else -> default first 2 discovered trackers ON
    if hasMineKey and hasHerbKey then
        sel[hasMineKey] = true
        sel[hasHerbKey] = true
    elseif firstGatherKey and firstOtherKey then
        sel[firstGatherKey] = true
        sel[firstOtherKey] = true
    else
        sel[self.availableTrackers[1].key] = true
        sel[self.availableTrackers[2].key] = true
    end
    cdb.defaultsInitialized = true
end

function FS:DiscoverTrackers(announceIfNew)
    local list = {}
    local byKey = {}
    local seenNameLow = {}
    local activeKey = nil
    local activeTracker = nil

    -- Pass 1 (Primary): Live C_Minimap exclusive spell trackers (type == "spell")
    if C_Minimap and type(C_Minimap.GetNumTrackingTypes) == "function" then
        local okN, numTypes = pcall(C_Minimap.GetNumTrackingTypes)
        if okN and (not IsSecretVal(numTypes)) and type(numTypes) == "number" then
            for i = 1, numTypes do
                local name, tex, active, spellID, kind = SafeTrackingInfo(i)
                if name and name ~= "" and kind == "spell" then
                    local cat = (spellID and CATALOG_BY_ID[spellID]) or CATALOG_BY_NAME[str_lower(name)]
                    local resolvedID = (spellID and spellID > 0) and spellID or (cat and cat.spellID) or 0
                    local key = MakeTrackerKey(resolvedID, name)
                    local nLow = str_lower(name)
                    if not byKey[key] and not seenNameLow[nLow] then
                        local rec = {
                            key = key,
                            spellID = resolvedID,
                            name = name,
                            short = DeriveShortName(name, cat),
                            icon = tex or (cat and cat.icon) or "Interface\\Icons\\INV_Misc_QuestionMark",
                            minimapIndex = i,
                            active = (active == true),
                            isGathering = (cat and cat.isGathering == true) or (resolvedID == 2580 or resolvedID == 2383),
                            druidCat = (cat and cat.druidCat == true) or (resolvedID == 5225),
                        }
                        byKey[key] = rec
                        seenNameLow[nLow] = rec
                        tbl_insert(list, rec)
                        if rec.active then
                            activeKey = key
                            activeTracker = rec
                        end
                    end
                end
            end
        end
    end

    -- Pass 2 (Fallback): Spellbook IsSpellKnown check for known 1.60.1 trackers
    for _, cat in ipairs(FS.KNOWN_TRACKER_CATALOG) do
        local nLow = str_lower(cat.name)
        local key = MakeTrackerKey(cat.spellID, cat.name)
        if (not byKey[key]) and (not seenNameLow[nLow]) and SafeBool(IsSpellKnown, cat.spellID) then
            local rec = {
                key = key,
                spellID = cat.spellID,
                name = cat.name,
                short = cat.short,
                icon = cat.icon,
                minimapIndex = nil,
                active = false,
                isGathering = cat.isGathering == true,
                druidCat = cat.druidCat == true,
            }
            byKey[key] = rec
            seenNameLow[nLow] = rec
            tbl_insert(list, rec)
        end
    end

    local prevEligible = self.hasMultipleTrackers
    self.availableTrackers = list
    self.availableByKey = byKey
    self.hasMultipleTrackers = (#list >= 2)
    self.isDualGatherer = self.hasMultipleTrackers
    self.activeKey = activeKey
    self.activeTracker = activeTracker

    if self.hasMultipleTrackers then
        self:InitDefaultSelectionsIfNeeded()
        if (not prevEligible) and announceIfNew and (not self._everAnnouncedActive) then
            self._everAnnouncedActive = true
            self:Print(str_format("|cff4cff88%d exclusive trackers detected!|r Click icons below the pill to customize your rotation (/fs for settings, /fs guide for tutorial).", #list))
        end
    end

    -- Determine whether the currently active spell tracker is an UNSELECTED manual override (Gate #9 / ERR-112)
    self:SyncManualOverrideState()

    self:SyncCycleTicker("DISCOVER")
    self:NotifyUI("DETECTION_UPDATED", self.hasMultipleTrackers)
    return self.hasMultipleTrackers
end

function FS:ClearManualOverride()
    self._externalOverrideKey = nil
    self.unselectedActiveName = nil
    self._singleLockRetryCount = 0
end

function FS:SyncManualOverrideState()
    local sel = self:GetCharDB().selectedTrackers
    local enabled = self:GetEnabledTrackers()
    local activeKey = self.activeKey
    local activeTracker = self.activeTracker

    if self._pvpHumanoidsLockActive == true then
        local humRec = self:GetHunterHumanoidsTracker()
        if humRec and activeKey == humRec.key then
            self._managedActiveKey = activeKey
            self._externalOverrideKey = nil
            self.unselectedActiveName = nil
            return
        elseif activeKey ~= nil and humRec and activeKey ~= humRec.key then
            if activeKey == self._prePvPActiveKey and (GetTime() - (self._lastPvPHumanoidsAttemptAt or 0)) < 0.60 then
                -- Async server swap still in-flight from pre-PvP buff: keep clean
                self._externalOverrideKey = nil
                self.unselectedActiveName = nil
                return
            end
            -- Hunter manually switched to another tracker mid-PvP fight (e.g. Track Hidden): respect it!
            self._pvpManualOverrideInCombat = true
            self._externalOverrideKey = activeKey
            self.unselectedActiveName = (activeTracker and activeTracker.name) or "Other Tracker"
            return
        end
    end

    if not activeKey then
        self._managedActiveKey = nil
        self._externalOverrideKey = nil
        self._singleLockAppliedKey = nil
        self._singleLockConfirmedByAPI = false
        self._singleLockPreSwapKey = nil
        self.unselectedActiveName = nil
        return
    end

    if sel[activeKey] == true then
        self._managedActiveKey = activeKey
        self._externalOverrideKey = nil
        self.unselectedActiveName = nil
        if #enabled == 1 and enabled[1].key == activeKey then
            self._singleLockAppliedKey = activeKey
            self._singleLockConfirmedByAPI = true
            self._singleLockPreSwapKey = nil
            self._pendingSingleLock = false
            self._singleLockRetryCount = 0
        else
            self._singleLockAppliedKey = nil
            self._singleLockConfirmedByAPI = false
            self._singleLockPreSwapKey = nil
        end
        return
    end

    -- activeKey is non-nil and NOT currently selected in ForeverSense
    if #enabled == 1 then
        local lockedRec = enabled[1]
        if self._externalOverrideKey == activeKey
            or (self._singleLockConfirmedByAPI == true and self._singleLockAppliedKey == lockedRec.key)
        then
            -- Genuine post-lock external manual override via Blizzard's tracking menu/spellbook
            self._externalOverrideKey = activeKey
            self.unselectedActiveName = (activeTracker and activeTracker.name) or "Other Tracker"
            self._pendingSingleLock = false
        else
            -- Leftover pre-lock/login/shapeshift buff (or async server swap still in-flight): switch to lockedRec!
            self._externalOverrideKey = nil
            self.unselectedActiveName = nil
        end
    else
        self._singleLockAppliedKey = nil
        self._singleLockConfirmedByAPI = false
        self._singleLockPreSwapKey = nil
        self._pendingSingleLock = false
        if activeKey == self._managedActiveKey then
            -- User just unchecked the currently active tracker inside ForeverSense: do not falsely yield!
            self._externalOverrideKey = nil
            self.unselectedActiveName = nil
        else
            self._externalOverrideKey = activeKey
            self.unselectedActiveName = (activeTracker and activeTracker.name) or "Other Tracker"
        end
    end
end

-- Backwards-compatible aliases
function FS:DetectDualGatherer(announceIfNew)
    return self:DiscoverTrackers(announceIfNew)
end

function FS:IsEligible()
    return self.hasMultipleTrackers == true
end

function FS:IsDualGatherer()
    return self.hasMultipleTrackers == true
end

function FS:IsTrackerSelected(key)
    local sel = self:GetCharDB().selectedTrackers
    return sel[key] == true
end

function FS:GetEnabledTrackers()
    local sel = self:GetCharDB().selectedTrackers
    local enabled = {}
    for _, t in ipairs(self.availableTrackers) do
        if sel[t.key] == true and IsTrackerUsableNow(t) then
            tbl_insert(enabled, t)
        end
    end
    return enabled
end

function FS:ToggleTrackerEnabled(key, quiet)
    if type(key) ~= "string" or not self.availableByKey[key] then return false end
    local rec = self.availableByKey[key]
    local sel = self:GetCharDB().selectedTrackers
    local nextVal = not (sel[key] == true)
    sel[key] = nextVal

    -- ERR-112: User toggled trackers inside ForeverSense -> clear stale external overrides so Single-Lock or rotation switches cleanly!
    self:ClearManualOverride()
    self._singleLockAppliedKey = nil
    self._singleLockConfirmedByAPI = false
    self._singleLockPreSwapKey = nil
    self._lastSingleLockAttemptAt = 0

    local enabled = self:GetEnabledTrackers()
    local s = self:GetSettings()
    if #enabled >= 2 and s.autoCycle == true and not self.userPaused then
        self.nextSwapAt = GetTime() + (tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL)
    end
    self:SyncCycleTicker("TOGGLE_TRACKER")

    -- If >= 2 trackers remain enabled and the user just unchecked the active tracker while auto-cycling, swap off it immediately
    if (not nextVal) and self.activeKey == key and #enabled >= 2 and s.autoCycle == true and (not self.userPaused) and self:EvaluatePauseReason() == nil then
        self:ExecuteTrackSwap(true)
    end

    if not quiet then
        self:Print(str_format(
            "%s %s cycle (%d enabled).",
            tostring(rec.name),
            nextVal and "|cff4cff88added to|r" or "|cfff5a623removed from|r",
            #enabled
        ))
    end
    self:NotifyUI("SELECTION_UPDATED", key)
    return nextVal
end

-- ============================================================================
-- FU-128: Hunter PvP Combat Auto-Track Humanoids (Zero-Taint 16001 Engine)
-- ============================================================================

function FS:IsPlayerHunter()
    if type(UnitClass) ~= "function" then return false end
    local ok, _, classFile = pcall(UnitClass, "player")
    if (not ok) or IsSecretVal(classFile) then return false end
    return classFile == "HUNTER"
end

function FS:GetHunterHumanoidsSpellName()
    if C_Spell and type(C_Spell.GetSpellName) == "function" then
        local n = SafeStr(C_Spell.GetSpellName, self.TRACK_HUMANOIDS_HUNTER_ID)
        if n ~= "" then return n end
    end
    return "Track Humanoids"
end

function FS:GetHunterHumanoidsTracker()
    if not self:IsPlayerHunter() then return nil end
    local locLow = str_lower(self:GetHunterHumanoidsSpellName())

    for _, rec in ipairs(self.availableTrackers or {}) do
        if (not rec.druidCat) and (
            rec.spellID == self.TRACK_HUMANOIDS_HUNTER_ID
            or (tonumber(rec.spellID or 0) == 0 and (str_lower(rec.name) == "track humanoids" or str_lower(rec.name) == locLow))
        ) then
            -- Refresh live minimapIndex if needed
            if (not rec.minimapIndex) and C_Minimap and type(C_Minimap.GetNumTrackingTypes) == "function" then
                local okN, numTypes = pcall(C_Minimap.GetNumTrackingTypes)
                if okN and (not IsSecretVal(numTypes)) and type(numTypes) == "number" then
                    for i = 1, numTypes do
                        local name, tex, active, spellID, kind = SafeTrackingInfo(i)
                        if kind == "spell" and name and (
                            spellID == self.TRACK_HUMANOIDS_HUNTER_ID
                            or str_lower(name) == "track humanoids"
                            or str_lower(name) == locLow
                        ) then
                            rec.minimapIndex = i
                            rec.icon = tex or rec.icon
                            rec.active = (active == true)
                            break
                        end
                    end
                end
            end
            return rec
        end
    end

    -- Direct C_Minimap fallback in case DiscoverTrackers has not run yet
    if C_Minimap and type(C_Minimap.GetNumTrackingTypes) == "function" then
        local okN, numTypes = pcall(C_Minimap.GetNumTrackingTypes)
        if okN and (not IsSecretVal(numTypes)) and type(numTypes) == "number" then
            for i = 1, numTypes do
                local name, tex, active, spellID, kind = SafeTrackingInfo(i)
                if kind == "spell" and name and spellID ~= 5225 and (
                    spellID == self.TRACK_HUMANOIDS_HUNTER_ID
                    or str_lower(name) == "track humanoids"
                    or str_lower(name) == locLow
                ) then
                    local resolvedID = (spellID and spellID > 0) and spellID or self.TRACK_HUMANOIDS_HUNTER_ID
                    return {
                        key = MakeTrackerKey(resolvedID, name),
                        spellID = resolvedID,
                        name = name,
                        short = "Humanoids",
                        icon = tex or "Interface\\Icons\\Spell_Holy_PrayerOfHealing",
                        minimapIndex = i,
                        active = (active == true),
                        isGathering = false,
                        druidCat = false,
                    }
                end
            end
        end
    end
    return nil
end

function FS:IsHunterHumanoidsCurrentlyActive(humanoidsRec)
    local rec = humanoidsRec or self:GetHunterHumanoidsTracker()
    if not rec then return false end
    local locLow = str_lower(self:GetHunterHumanoidsSpellName())

    -- 1. Authoritative live C_Minimap check (refreshes index if tracking slots shifted)
    local hasMinimapAPI = (C_Minimap and type(C_Minimap.GetTrackingInfo) == "function")
    local checkedMinimap = false
    if hasMinimapAPI and rec.minimapIndex then
        local name, _, active, spellID, kind = SafeTrackingInfo(rec.minimapIndex)
        if kind == "spell" and name and (
            spellID == self.TRACK_HUMANOIDS_HUNTER_ID
            or str_lower(name) == str_lower(rec.name)
            or str_lower(name) == locLow
        ) then
            checkedMinimap = true
            rec.active = (active == true)
            if active == true then
                self.activeKey = rec.key
                self.activeTracker = rec
                return true
            end
        elseif C_Minimap.GetNumTrackingTypes then
            local okN, numTypes = pcall(C_Minimap.GetNumTrackingTypes)
            if okN and (not IsSecretVal(numTypes)) and type(numTypes) == "number" then
                for i = 1, numTypes do
                    local n2, _, act2, sid2, k2 = SafeTrackingInfo(i)
                    if k2 == "spell" and n2 and sid2 ~= 5225 and (
                        sid2 == self.TRACK_HUMANOIDS_HUNTER_ID
                        or str_lower(n2) == "track humanoids"
                        or str_lower(n2) == locLow
                    ) then
                        rec.minimapIndex = i
                        rec.active = (act2 == true)
                        checkedMinimap = true
                        if act2 == true then
                            self.activeKey = rec.key
                            self.activeTracker = rec
                            return true
                        end
                        break
                    end
                end
            end
        end
    end

    -- 2. Aura check (19883)
    if C_UnitAuras and type(C_UnitAuras.GetPlayerAuraBySpellID) == "function" then
        local okA, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, self.TRACK_HUMANOIDS_HUNTER_ID)
        if okA and (not IsSecretVal(aura)) and aura ~= nil then
            return true
        end
    end

    -- 3. Fallback runtime state when C_Minimap slot was not available
    if (not checkedMinimap) and self.activeKey == rec.key then
        return true
    end
    return false
end

function FS:IsFeignDeathActive()
    if not self:IsPlayerHunter() then return false end
    if C_UnitAuras and type(C_UnitAuras.GetPlayerAuraBySpellID) == "function" then
        local okFD, fdAura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, self.FEIGN_DEATH_ID)
        if okFD and (not IsSecretVal(fdAura)) and fdAura ~= nil then
            return true
        end
    end
    local fdNameLow = "feign death"
    if C_Spell and type(C_Spell.GetSpellName) == "function" then
        local n = SafeStr(C_Spell.GetSpellName, self.FEIGN_DEATH_ID)
        if n ~= "" then fdNameLow = str_lower(n) end
    end
    if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
        for i = 1, 40 do
            local okA, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if (not okA) or IsSecretVal(aura) or type(aura) ~= "table" then break end
            local sid = (not IsSecretVal(aura.spellId)) and tonumber(aura.spellId) or nil
            local aname = (not IsSecretVal(aura.name) and type(aura.name) == "string") and str_lower(aura.name) or ""
            if sid == self.FEIGN_DEATH_ID or aname == "feign death" or aname == fdNameLow then
                return true
            end
        end
    elseif type(UnitBuff) == "function" then
        for i = 1, 40 do
            local okB, bName, _, _, _, _, _, _, _, _, bSpellID = pcall(UnitBuff, "player", i)
            if (not okB) or IsSecretVal(bName) or bName == nil then break end
            local sid = (not IsSecretVal(bSpellID)) and tonumber(bSpellID) or nil
            local aname = (type(bName) == "string") and str_lower(bName) or ""
            if sid == self.FEIGN_DEATH_ID or aname == "feign death" or aname == fdNameLow then
                return true
            end
        end
    end
    return false
end

function FS:IsInPvPInstance()
    if type(IsInInstance) ~= "function" then return false, "none" end
    local okI, _, instType = pcall(IsInInstance)
    if (not okI) or IsSecretVal(instType) or type(instType) ~= "string" then
        return false, "none"
    end
    if instType == "pvp" or instType == "arena" then
        return true, instType
    end
    return false, instType
end

function FS:IsHostilePlayerUnit(u)
    if type(u) ~= "string" or u == "" then return false end
    if not SafeBool(UnitExists, u) then return false end
    if not SafeBool(UnitIsPlayer, u) then return false end
    if SafeBool(UnitIsDeadOrGhost, u) then return false end
    if SafeBool(UnitCanAttack, "player", u) or SafeBool(UnitIsEnemy, "player", u) then
        return true
    end
    return false
end

local DIRECT_PVP_UNITS = { "target", "pettarget", "softenemy", "focus" }
local AMBIENT_PVP_UNITS = { "mouseover", "softenemy", "focus" }

function FS:IsInPvPCombatContext(triggerEvent)
    local isOutgoingEngage = (triggerEvent == "PLAYER_ENTER_COMBAT" or triggerEvent == "START_AUTOREPEAT_SPELL")
    local isPrearmCheck = (triggerEvent == "PREARM")
    local isInCombatNow = (triggerEvent == "PLAYER_REGEN_DISABLED")
        or SafeBool(InCombatLockdown)
        or SafeBool(UnitAffectingCombat, "player")
        or SafeBool(UnitAffectingCombat, "pet")

    -- 1. Battleground or Arena Instance
    local inPvPInst, instType = self:IsInPvPInstance()
    if inPvPInst and (isOutgoingEngage or isInCombatNow or isPrearmCheck) then
        return true, instType
    end

    if (not isOutgoingEngage) and (not isInCombatNow) and (not isPrearmCheck) then
        return false, nil
    end

    -- 2. Active Duel (DUEL_INBOUNDS / DUEL_REQUESTED -> DUEL_FINISHED)
    if self._duelActive == true then
        return true, "duel"
    end
    if self._duelRequested == true then
        local hasNonPlayerTarget = SafeBool(UnitExists, "target") and (not SafeBool(UnitIsPlayer, "target"))
        if not hasNonPlayerTarget then
            return true, "duel"
        end
    end

    -- 3A. Direct Hunter / Pet Target Engage
    if self:IsHostilePlayerUnit("target") or self:IsHostilePlayerUnit("pettarget") then
        return true, "target"
    end

    -- Check softenemy / focus when either no non-player PvE mob is targeted OR that unit is actively fighting/targeting us
    local hasPvEMobTarget = SafeBool(UnitExists, "target") and (not SafeBool(UnitIsPlayer, "target"))
    for _, u in ipairs(DIRECT_PVP_UNITS) do
        if u ~= "target" and u ~= "pettarget" and self:IsHostilePlayerUnit(u) then
            if (not hasPvEMobTarget)
                or SafeBool(UnitAffectingCombat, u)
                or SafeBool(UnitIsUnit, u .. "target", "player")
                or SafeBool(UnitIsUnit, u .. "target", "pet")
            then
                return true, u
            end
        end
    end

    if isPrearmCheck then
        return false, nil
    end

    -- 3B. Ambushed / Multi-Target World PvP (mouseover, nameplates, party/raid targets)
    if isInCombatNow then
        for _, u in ipairs(AMBIENT_PVP_UNITS) do
            if self:IsHostilePlayerUnit(u) and (
                SafeBool(UnitAffectingCombat, u)
                or SafeBool(UnitIsUnit, u .. "target", "player")
                or SafeBool(UnitIsUnit, u .. "target", "pet")
            ) then
                return true, u
            end
        end
        for i = 1, 40 do
            local np = "nameplate" .. tostring(i)
            if self:IsHostilePlayerUnit(np) and (
                SafeBool(UnitAffectingCombat, np)
                or SafeBool(UnitIsUnit, np .. "target", "player")
                or SafeBool(UnitIsUnit, np .. "target", "pet")
            ) then
                return true, np
            end
        end
        if SafeBool(IsInRaid) then
            for i = 1, 40 do
                local rt = "raid" .. tostring(i) .. "target"
                if self:IsHostilePlayerUnit(rt) and (
                    SafeBool(UnitAffectingCombat, rt)
                    or SafeBool(UnitIsUnit, rt .. "target", "player")
                    or SafeBool(UnitIsUnit, rt .. "target", "pet")
                ) then
                    return true, rt
                end
            end
        elseif SafeBool(IsInGroup) then
            for i = 1, 4 do
                local pt = "party" .. tostring(i) .. "target"
                if self:IsHostilePlayerUnit(pt) and (
                    SafeBool(UnitAffectingCombat, pt)
                    or SafeBool(UnitIsUnit, pt .. "target", "player")
                    or SafeBool(UnitIsUnit, pt .. "target", "pet")
                ) then
                    return true, pt
                end
            end
        end
    end

    return false, nil
end

function FS:EvaluateHunterPvPTracking(triggerEvent)
    local s = self:GetSettings()
    if s.hunterPvPHumanoids == false then return false, "DISABLED" end
    if not self:IsPlayerHunter() then return false, "NOT_HUNTER" end

    local humanoidsRec = self:GetHunterHumanoidsTracker()
    if not humanoidsRec then return false, "SPELL_NOT_KNOWN" end

    -- Respect manual mid-combat tracker switch (e.g. Hunter manually selected Track Hidden during PvP fight)
    if self._pvpHumanoidsLockActive and self._pvpManualOverrideInCombat and self.activeKey ~= nil then
        return false, "MANUAL_IN_COMBAT"
    end

    local inPvPCombat = self:IsInPvPCombatContext(triggerEvent)
    if (not inPvPCombat) and self._pendingPvPHumanoids and (
        SafeBool(InCombatLockdown) or SafeBool(UnitAffectingCombat, "player") or SafeBool(UnitAffectingCombat, "pet")
    ) then
        inPvPCombat = true
    end
    if not inPvPCombat then
        return false, "NOT_PVP_COMBAT"
    end

    -- Safety Guard 1: Dead / Ghost
    if SafeBool(UnitIsDeadOrGhost, "player") then
        return false, "DEAD"
    end

    -- Safety Guard 2: Flight Path Taxi
    if SafeBool(UnitOnTaxi, "player") then
        return false, "FLIGHT"
    end

    -- Already Active Check (Zero wasted 1.5s GCD, zero toggle-off!)
    if self:IsHunterHumanoidsCurrentlyActive(humanoidsRec) then
        if not self._pvpHumanoidsLockActive then
            self._prePvPActiveKey = humanoidsRec.key
            self._prePvPWasAlreadyHumanoids = true
            self._pvpHumanoidsLockActive = true
        end
        self._pendingPvPHumanoids = false
        self._pvpBlockedAlert = false
        self._externalOverrideKey = nil
        self.unselectedActiveName = nil
        self.pauseReason = self:EvaluatePauseReason()
        self:NotifyUI("TRACK_UPDATED", humanoidsRec.key)
        return true, "ALREADY_ACTIVE"
    end

    -- Safety Guard 3: Feign Death (5384) -- NEVER call SetTracking while Feign Death is active!
    if self:IsFeignDeathActive() then
        if (not self._pvpHumanoidsLockActive) and self._prePvPActiveKey == nil then
            self._prePvPActiveKey = self.activeKey or "NONE"
            self._prePvPWasAlreadyHumanoids = false
        end
        self._pendingPvPHumanoids = true
        self.pauseReason = self:EvaluatePauseReason()
        self:NotifyUI("PAUSE_UPDATED", self.pauseReason)
        return false, "FEIGN_DEATH"
    end

    -- Safety Guard 4: Active Hard-Cast / Channel (Aimed Shot, Volley, Revive Pet, Mend Pet, Eyes of the Beast)
    if SafeStr(UnitCastingInfo, "player") ~= "" or SafeStr(UnitChannelInfo, "player") ~= "" then
        if (not self._pvpHumanoidsLockActive) and self._prePvPActiveKey == nil then
            self._prePvPActiveKey = self.activeKey or "NONE"
            self._prePvPWasAlreadyHumanoids = false
        end
        self._pendingPvPHumanoids = true
        self.pauseReason = self:EvaluatePauseReason()
        self:NotifyUI("PAUSE_UPDATED", self.pauseReason)
        return false, "CASTING_DEFERRED"
    end

    -- Fallback alert if client blocked SetTracking
    if self.setTrackingBlocked == true or (SafeBool(InCombatLockdown) and self._pvpCombatSetTrackingBlocked == true) then
        self._pvpBlockedAlert = true
        self.pauseReason = self:EvaluatePauseReason()
        self:NotifyUI("PAUSE_UPDATED", self.pauseReason)
        return false, "PROTECTED_FALLBACK"
    end

    if not humanoidsRec.minimapIndex then
        return false, "NO_MINIMAP_INDEX"
    end
    if not (C_Minimap and type(C_Minimap.SetTracking) == "function") then
        self.setTrackingBlocked = true
        self._pvpBlockedAlert = true
        self.pauseReason = self:EvaluatePauseReason()
        self:NotifyUI("PAUSE_UPDATED", self.pauseReason)
        return false, "NO_API"
    end

    local now = GetTime()
    local isDirectSetting = (triggerEvent == "SETTINGS_ON")
    if not isDirectSetting then
        if (self._pvpHumanoidsRetryCount or 0) >= self.PVP_HUMANOIDS_MAX_RETRIES then
            return false, "MAX_RETRIES"
        end
        if (now - (self._lastPvPHumanoidsAttemptAt or 0)) < self.PVP_HUMANOIDS_RETRY_THROTTLE then
            self._pendingPvPHumanoids = true
            if (not self._pvpVerifyQueued) and C_Timer and C_Timer.After then
                self._pvpVerifyQueued = true
                local waitSec = math_max(0.10, self.PVP_HUMANOIDS_RETRY_THROTTLE - (now - (self._lastPvPHumanoidsAttemptAt or 0)) + 0.02)
                C_Timer.After(waitSec, function()
                    FS._pvpVerifyQueued = false
                    if FS._pendingPvPHumanoids then
                        FS:EvaluateHunterPvPTracking("RETRY_TIMER")
                    end
                end)
            end
            return false, "THROTTLED"
        end
    end

    if (not self._pvpHumanoidsLockActive) and self._prePvPActiveKey == nil then
        self._prePvPActiveKey = self.activeKey or "NONE"
        self._prePvPWasAlreadyHumanoids = false
    end

    self._lastPvPHumanoidsAttemptAt = now
    self._pvpHumanoidsRetryCount = (self._pvpHumanoidsRetryCount or 0) + 1
    -- Pre-set lock BEFORE C_Minimap.SetTracking fires synchronous MINIMAP_UPDATE_TRACKING
    self._pvpHumanoidsLockActive = true
    self._pvpManualOverrideInCombat = false

    local ok, err = pcall(C_Minimap.SetTracking, humanoidsRec.minimapIndex, true)
    if not ok then
        self._pvpHumanoidsLockActive = false
        if SafeBool(InCombatLockdown) then
            self._pvpCombatSetTrackingBlocked = true
        else
            self.setTrackingBlocked = true
        end
        self._pvpBlockedAlert = true
        self._pendingPvPHumanoids = false
        self.pauseReason = self:EvaluatePauseReason()
        self:NotifyUI("TRACK_UPDATED")
        return false, tostring(err)
    end

    for _, t in ipairs(self.availableTrackers) do
        t.active = (t.key == humanoidsRec.key)
    end
    humanoidsRec.active = true
    self.activeKey = humanoidsRec.key
    self.activeTracker = humanoidsRec
    self._managedActiveKey = humanoidsRec.key
    self._externalOverrideKey = nil
    self.unselectedActiveName = nil
    self._pendingPvPHumanoids = false
    self._pvpBlockedAlert = false
    self.lastSwapAt = now
    self:GetCharDB().lastActiveKey = humanoidsRec.key
    self.pauseReason = self:EvaluatePauseReason()
    self:NotifyUI("TRACK_UPDATED", humanoidsRec.key)
    return true, humanoidsRec.name
end

function FS:RestorePostPvPTracking(triggerEvent)
    local wasPvPLock = (self._pvpHumanoidsLockActive == true)
    local preKey = self._prePvPActiveKey
    local wasAlreadyHumanoids = (self._prePvPWasAlreadyHumanoids == true)

    self._pvpHumanoidsLockActive = false
    self._pendingPvPHumanoids = false
    self._pvpBlockedAlert = false
    self._pvpCombatSetTrackingBlocked = false
    self._pvpManualOverrideInCombat = false
    self._pvpHumanoidsRetryCount = 0
    self._lastPvPHumanoidsAttemptAt = 0
    self._prePvPActiveKey = nil
    self._prePvPWasAlreadyHumanoids = false

    if not self.hasMultipleTrackers then
        self.pauseReason = self:EvaluatePauseReason()
        return
    end

    if wasPvPLock then
        self._managedActiveKey = self.activeKey
        self._externalOverrideKey = nil
        self.unselectedActiveName = nil
        self._singleLockConfirmedByAPI = false
        self._singleLockAppliedKey = nil
    end

    -- Never call SetTracking while Feign Death is active (defer restore until Hunter stands up!)
    if self:IsFeignDeathActive() then
        local enabled = self:GetEnabledTrackers()
        if #enabled == 1 then
            self._pendingSingleLock = true
        elseif wasPvPLock and (not wasAlreadyHumanoids) and preKey and preKey ~= "NONE" then
            self._pendingPostPvPRestoreKey = preKey
        end
        self.pauseReason = self:EvaluatePauseReason()
        return
    end

    local enabled = self:GetEnabledTrackers()
    if #enabled == 1 then
        self._pendingPostPvPRestoreKey = nil
        self:EnsureSingleLockedTrackerActive(triggerEvent or "PLAYER_REGEN_ENABLED")
    elseif #enabled >= 2 then
        local s = self:GetSettings()
        local iv = tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL
        self:SyncCycleTicker(triggerEvent or "PLAYER_REGEN_ENABLED")
        local restoreKey = preKey or self._pendingPostPvPRestoreKey
        self._pendingPostPvPRestoreKey = nil
        if wasPvPLock and (not wasAlreadyHumanoids) and self:EvaluatePauseReason() == nil then
            if self.activeKey and self:IsTrackerSelected(self.activeKey) then
                -- Track Humanoids is already one of their enabled cycling trackers: keep smoothly with 0 extra casts!
                self.nextSwapAt = GetTime() + iv
            else
                local targetRec = (restoreKey and restoreKey ~= "NONE" and self:IsTrackerSelected(restoreKey) and self.availableByKey[restoreKey])
                    or enabled[1]
                if targetRec and targetRec.minimapIndex and targetRec.key ~= self.activeKey and (not self.setTrackingBlocked)
                    and C_Minimap and type(C_Minimap.SetTracking) == "function"
                then
                    local ok = pcall(C_Minimap.SetTracking, targetRec.minimapIndex, true)
                    if ok then
                        for _, t in ipairs(self.availableTrackers) do
                            t.active = (t.key == targetRec.key)
                        end
                        self.activeKey = targetRec.key
                        self.activeTracker = targetRec
                        self._managedActiveKey = targetRec.key
                    end
                end
                self.nextSwapAt = GetTime() + iv
            end
        end
    else
        self._pendingPostPvPRestoreKey = nil
    end

    self.pauseReason = self:EvaluatePauseReason()
end

function FS:SetHunterPvPHumanoids(enabled, quiet)
    local s = self:GetSettings()
    local nv = (enabled == true)
    s.hunterPvPHumanoids = nv
    if not nv then
        self._pvpHumanoidsLockActive = false
        self._pendingPvPHumanoids = false
        self._pvpBlockedAlert = false
        self._pvpManualOverrideInCombat = false
        self._pvpHumanoidsRetryCount = 0
        self._prePvPActiveKey = nil
        self._prePvPWasAlreadyHumanoids = false
        self._pendingPostPvPRestoreKey = nil
        self:SyncCycleTicker("SETTINGS")
    else
        self._pvpHumanoidsRetryCount = 0
        self:EvaluateHunterPvPTracking("SETTINGS_ON")
    end
    self.pauseReason = self:EvaluatePauseReason()
    if not quiet then
        self:Print("Hunter PvP Auto-Track Humanoids: " .. (nv and "|cff4cff88ON|r (auto-activates in PvP combat)" or "|cfff5a623OFF|r"))
    end
    self:NotifyUI("SETTINGS_UPDATED")
    return nv
end

function FS:ShouldPreArmHunterPvPHumanoids()
    local s = self:GetSettings()
    if s.hunterPvPHumanoids == false then return false, nil end
    if not self:IsPlayerHunter() then return false, nil end
    local humanoidsRec = self:GetHunterHumanoidsTracker()
    if not humanoidsRec then return false, nil end
    if self:IsHunterHumanoidsCurrentlyActive(humanoidsRec) then return false, nil end
    if self._pvpBlockedAlert or self._pendingPvPHumanoids then
        return true, humanoidsRec
    end
    if self:IsInPvPInstance() then
        return true, humanoidsRec
    end
    if self:IsInPvPCombatContext("PREARM") then
        return true, humanoidsRec
    end
    return false, nil
end

function FS:GetSecureMacroText()
    local preArm, humRec = self:ShouldPreArmHunterPvPHumanoids()
    local macro
    if preArm and humRec and type(humRec.name) == "string" and humRec.name ~= "" then
        macro = "/cast !" .. humRec.name
    else
        macro = "/cast " .. tostring(self:GetNextSwapSpellName())
    end
    if #macro > 255 then
        macro = string.sub(macro, 1, 255)
    end
    return macro
end

-- ============================================================================
-- 9 Safety Pause Gates & N-Way Round-Robin Auto-Cycle (Path A + Path B)
-- ============================================================================

local PAUSE_LABELS = {
    NOT_ELIGIBLE       = "Dormant (Needs 2+ Trackers)",
    NONE_ENABLED       = "No Trackers Selected",
    SINGLE_LOCK        = "Single Tracker Locked",
    MANUAL_OFF         = "Manual Mode",
    USER_PAUSED        = "Paused",
    PROTECTED_FALLBACK = "Click/Keybind Only",
    COMBAT             = "Paused (Combat)",
    DEAD               = "Paused (Dead)",
    FEIGN_DEATH        = "Paused (Feign Death)",
    CASTING            = "Paused (Gathering)",
    LOOTING            = "Paused (Looting)",
    FLIGHT             = "Paused (Flight Path)",
    AFK                = "Paused (AFK)",
    INSTANCE           = "Paused (Instance)",
    CITY               = "Paused (Rested/City)",
    OTHER_TRACK        = "Yielding (Manual Tracker)",
    PVP_HUMANOIDS      = "PvP: Track Humanoids",
    PVP_QUEUED         = "PvP: Queued (Casting)",
    PVP_ALERT          = "PvP! Track Humanoids",
}

function FS:GetSingleLockBlocker()
    if self._pvpHumanoidsLockActive or self._pendingPvPHumanoids then return "PVP_HUMANOIDS" end
    if self:IsFeignDeathActive() then return "FEIGN_DEATH" end
    if SafeBool(InCombatLockdown) then return "COMBAT" end
    if SafeBool(UnitIsDeadOrGhost, "player") then return "DEAD" end
    if SafeStr(UnitCastingInfo, "player") ~= "" or SafeStr(UnitChannelInfo, "player") ~= "" then
        return "CASTING"
    end
    if self.isLooting == true then return "LOOTING" end
    if SafeBool(UnitOnTaxi, "player") or SafeBool(IsFlying) then return "FLIGHT" end
    return nil
end

function FS:FormatPauseLabel(reason)
    if not reason then return "Auto-Cycling" end
    if reason == "OTHER_TRACK" and self.unselectedActiveName then
        return "Yielding (" .. tostring(self.unselectedActiveName) .. ")"
    end
    if reason == "SINGLE_LOCK" then
        local enabled = self:GetEnabledTrackers()
        local lockedRec = enabled[1]
        if lockedRec and self.activeKey ~= lockedRec.key then
            local blocker = self:GetSingleLockBlocker()
            if blocker == "COMBAT" then
                return "Single Lock (Queued - Combat)"
            elseif blocker == "DEAD" then
                return "Single Lock (Queued - Dead)"
            elseif self._pendingSingleLock then
                return "Single Lock (Queued)"
            end
            return "Click or Wait: " .. tostring(lockedRec.short)
        end
        return "Single Tracker Locked"
    end
    return PAUSE_LABELS[reason] or tostring(reason)
end

function FS:EvaluatePauseReason()
    if self._pvpBlockedAlert == true then return "PVP_ALERT" end
    if self._pvpHumanoidsLockActive == true then return "PVP_HUMANOIDS" end
    if self._pendingPvPHumanoids == true then return "PVP_QUEUED" end
    if not self.hasMultipleTrackers then return "NOT_ELIGIBLE" end
    local enabled = self:GetEnabledTrackers()
    if #enabled == 0 then return "NONE_ENABLED" end
    if #enabled == 1 then
        if self.userPaused == true then return "USER_PAUSED" end
        if self.setTrackingBlocked == true then return "PROTECTED_FALLBACK" end
        if self.unselectedActiveName ~= nil then return "OTHER_TRACK" end
        return "SINGLE_LOCK"
    end
    local s = self:GetSettings()
    if s.autoCycle ~= true then return "MANUAL_OFF" end
    if self.userPaused == true then return "USER_PAUSED" end
    if self.setTrackingBlocked == true then return "PROTECTED_FALLBACK" end
    if self:IsFeignDeathActive() then return "FEIGN_DEATH" end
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
    if self.unselectedActiveName ~= nil then
        return "OTHER_TRACK"
    end
    return nil
end

function FS:EnsureSingleLockedTrackerActive(triggerSource)
    if self._pvpHumanoidsLockActive or self._pendingPvPHumanoids then
        return false, "PVP_HUMANOIDS_HOLD"
    end
    if not self.hasMultipleTrackers then
        self._pendingSingleLock = false
        return false, "NOT_ELIGIBLE"
    end

    local enabled = self:GetEnabledTrackers()
    if #enabled ~= 1 then
        self._pendingSingleLock = false
        self._singleLockAppliedKey = nil
        self._singleLockConfirmedByAPI = false
        return false, "NOT_SINGLE_LOCK"
    end

    local lockedRec = enabled[1]
    if not lockedRec then
        self._pendingSingleLock = false
        return false, "NO_TARGET"
    end

    if self.activeKey == lockedRec.key then
        self._managedActiveKey = lockedRec.key
        self._singleLockAppliedKey = lockedRec.key
        self._pendingSingleLock = false
        self._singleLockRetryCount = 0
        return true, "ALREADY_ACTIVE"
    end

    if self.userPaused == true then
        self._pendingSingleLock = false
        return false, "USER_PAUSED"
    end
    if self.setTrackingBlocked == true then
        self._pendingSingleLock = false
        return false, "PROTECTED_FALLBACK"
    end
    if self.unselectedActiveName ~= nil and self._externalOverrideKey == self.activeKey and self.activeKey ~= nil then
        self._pendingSingleLock = false
        return false, "OTHER_TRACK"
    end

    -- Note: pauseInCity and pauseInInstance intentionally DO NOT block Single-Tracker Lock activation!
    local blocker = self:GetSingleLockBlocker()
    if blocker ~= nil then
        self._pendingSingleLock = true
        self.pauseReason = self:EvaluatePauseReason()
        return false, blocker
    end

    if not lockedRec.minimapIndex then
        self._pendingSingleLock = true
        self.pauseReason = self:EvaluatePauseReason()
        return false, "NO_MINIMAP_INDEX"
    end

    if not (C_Minimap and type(C_Minimap.SetTracking) == "function") then
        self.setTrackingBlocked = true
        self._pendingSingleLock = false
        self:SyncCycleTicker("BLOCKED_STOP")
        return false, "NO_API"
    end

    local now = GetTime()
    local isDirectUserAction = (triggerSource == "TOGGLE_TRACKER" or triggerSource == "USER_RESUME" or triggerSource == "MANUAL_SWAP")
    if isDirectUserAction or self._lastSingleLockAttemptKey ~= lockedRec.key then
        self._singleLockRetryCount = 0
    else
        if (self._singleLockRetryCount or 0) >= self.SINGLE_LOCK_MAX_AUTO_RETRIES then
            self._pendingSingleLock = true
            self.pauseReason = self:EvaluatePauseReason()
            return false, "MAX_RETRIES"
        end
        if (now - (self._lastSingleLockAttemptAt or 0)) < self.SINGLE_LOCK_RETRY_THROTTLE then
            self._pendingSingleLock = true
            if (not self._singleLockVerifyQueued) and C_Timer and C_Timer.After then
                self._singleLockVerifyQueued = true
                local waitSec = math_max(0.10, self.SINGLE_LOCK_RETRY_THROTTLE - (now - (self._lastSingleLockAttemptAt or 0)) + 0.02)
                C_Timer.After(waitSec, function()
                    FS._singleLockVerifyQueued = false
                    if FS.hasMultipleTrackers and FS._pendingSingleLock then
                        FS:DiscoverTrackers(false)
                    end
                end)
            end
            self.pauseReason = self:EvaluatePauseReason()
            return false, "THROTTLED"
        end
    end

    self._lastSingleLockAttemptAt = now
    self._lastSingleLockAttemptKey = lockedRec.key
    self._singleLockRetryCount = (self._singleLockRetryCount or 0) + 1
    self._singleLockPreSwapKey = self.activeKey
    self._singleLockConfirmedByAPI = false

    local ok, err = pcall(C_Minimap.SetTracking, lockedRec.minimapIndex, true)
    if not ok then
        self.setTrackingBlocked = true
        self._pendingSingleLock = false
        self:SyncCycleTicker("BLOCKED_STOP")
        self:Print("|cfff5a623Single-Tracker Lock:|r client restricted SetTracking. Left-Click the ForeverSense pill or press your keybind to activate " .. tostring(lockedRec.name) .. "!")
        self:NotifyUI("TRACK_UPDATED")
        return false, tostring(err)
    end

    for _, t in ipairs(self.availableTrackers) do
        t.active = (t.key == lockedRec.key)
    end
    self.activeKey = lockedRec.key
    self.activeTracker = lockedRec
    self._managedActiveKey = lockedRec.key
    self._singleLockAppliedKey = lockedRec.key
    self._externalOverrideKey = nil
    self.unselectedActiveName = nil
    self._pendingSingleLock = false
    self.lastSwapAt = now
    self:GetCharDB().lastActiveKey = lockedRec.key
    self.pauseReason = self:EvaluatePauseReason()
    self:NotifyUI("TRACK_UPDATED", lockedRec.key)
    return true, lockedRec.name
end

function FS:GetNextEnabledTracker()
    local enabled = self:GetEnabledTrackers()
    if #enabled == 0 then
        return self.availableTrackers[1]
    end
    if #enabled == 1 then
        return enabled[1]
    end
    if self.activeKey then
        for i, rec in ipairs(enabled) do
            if rec.key == self.activeKey then
                return enabled[(i % #enabled) + 1]
            end
        end
    end
    return enabled[1]
end

function FS:GetNextSwapSpellName()
    local nxt = self:GetNextEnabledTracker()
    return (nxt and nxt.name) or "Find Minerals"
end

function FS:ExecuteTrackSwap(isManualCommand)
    if not self.hasMultipleTrackers then return false, "NOT_ELIGIBLE" end
    if SafeBool(InCombatLockdown) then return false, "COMBAT" end
    if isManualCommand then
        self:ClearManualOverride()
    end
    self:DiscoverTrackers(false)
    if (not isManualCommand) and self.unselectedActiveName then return false, "OTHER_TRACK" end

    local enabled = self:GetEnabledTrackers()
    if #enabled < 1 then return false, "NONE_ENABLED" end
    local nxt = self:GetNextEnabledTracker()
    if not nxt then return false, "NO_TARGET" end
    if not nxt.minimapIndex then
        return false, "NO_MINIMAP_INDEX"
    end
    if not (C_Minimap and type(C_Minimap.SetTracking) == "function") then
        self.setTrackingBlocked = true
        self:SyncCycleTicker("BLOCKED_STOP")
        return false, "NO_API"
    end

    local ok, err = pcall(C_Minimap.SetTracking, nxt.minimapIndex, true)
    if not ok then
        self.setTrackingBlocked = true
        self:SyncCycleTicker("BLOCKED_STOP")
        self:Print("|cfff5a623Auto-Cycle paused:|r client restricted SetTracking. Use Left-Click on the pill or your ForeverSense keybind to cycle anytime!")
        self:NotifyUI("TRACK_UPDATED")
        return false, tostring(err)
    end

    local now = GetTime()
    local iv = tonumber(self:GetSettings().intervalSecs) or self.DEFAULT_INTERVAL
    for _, t in ipairs(self.availableTrackers) do
        t.active = (t.key == nxt.key)
    end
    self.activeKey = nxt.key
    self.activeTracker = nxt
    self._managedActiveKey = nxt.key
    if #enabled == 1 then
        self._singleLockAppliedKey = nxt.key
        self._pendingSingleLock = false
    end
    self.lastSwapAt = now
    self.nextSwapAt = now + iv
    self:GetCharDB().lastActiveKey = nxt.key
    self:NotifyUI("TRACK_UPDATED", nxt.key)
    return true, nxt.name
end

function FS:OnCycleTick()
    if not self.hasMultipleTrackers then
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

function FS:SyncCycleTicker(triggerSource)
    local s = self:GetSettings()
    local enabled = self:GetEnabledTrackers()
    local enabledCount = #enabled
    local shouldRun = self.hasMultipleTrackers
        and (enabledCount >= 2)
        and (s.autoCycle == true)
        and (not self.userPaused)
        and (not self.setTrackingBlocked)

    if shouldRun then
        self._pendingSingleLock = false
        self._singleLockAppliedKey = nil
        self._singleLockConfirmedByAPI = false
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
        if self.hasMultipleTrackers and enabledCount == 1 and triggerSource ~= "BLOCKED_STOP" then
            self:EnsureSingleLockedTrackerActive(triggerSource or "SYNC")
        elseif enabledCount ~= 1 then
            self._pendingSingleLock = false
            self._singleLockAppliedKey = nil
            self._singleLockConfirmedByAPI = false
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
        self:ClearManualOverride()
        self.nextSwapAt = GetTime() + (tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL)
    end
    self:SyncCycleTicker(s.autoCycle and "USER_RESUME" or "SETTINGS")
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
        self:ClearManualOverride()
        self.nextSwapAt = GetTime() + (tonumber(s.intervalSecs) or self.DEFAULT_INTERVAL)
    end
    self:SyncCycleTicker((not self.userPaused) and "USER_RESUME" or "USER_PAUSE")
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
evtFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
evtFrame:RegisterEvent("SKILL_LINES_CHANGED")
evtFrame:RegisterEvent("SPELLS_CHANGED")
evtFrame:RegisterEvent("MINIMAP_UPDATE_TRACKING")
evtFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
evtFrame:RegisterEvent("PLAYER_ENTER_COMBAT")
evtFrame:RegisterEvent("START_AUTOREPEAT_SPELL")
evtFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
evtFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
evtFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
evtFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
evtFrame:RegisterEvent("UNIT_TARGET")
evtFrame:RegisterEvent("UNIT_FLAGS")
evtFrame:RegisterEvent("UNIT_PET")
evtFrame:RegisterEvent("DUEL_REQUESTED")
evtFrame:RegisterEvent("DUEL_INBOUNDS")
evtFrame:RegisterEvent("DUEL_FINISHED")
evtFrame:RegisterEvent("ADDON_ACTION_BLOCKED")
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
    unitEvt:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    unitEvt:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    unitEvt:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    unitEvt:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    unitEvt:RegisterUnitEvent("UNIT_AURA", "player")
else
    unitEvt:RegisterEvent("PLAYER_FLAGS_CHANGED")
    unitEvt:RegisterEvent("UNIT_SPELLCAST_START")
    unitEvt:RegisterEvent("UNIT_SPELLCAST_STOP")
    unitEvt:RegisterEvent("UNIT_SPELLCAST_FAILED")
    unitEvt:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
    unitEvt:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
    unitEvt:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    unitEvt:RegisterEvent("UNIT_AURA")
end

unitEvt:SetScript("OnEvent", function(_, event, unit)
    if unit and unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_STOP"
        or event == "UNIT_SPELLCAST_CHANNEL_STOP"
        or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_INTERRUPTED"
    then
        if FS._pendingPvPHumanoids or FS:IsPlayerHunter() then
            FS:EvaluateHunterPvPTracking(event)
        end
        if FS.hasMultipleTrackers and (FS._pendingSingleLock or #(FS:GetEnabledTrackers()) == 1) then
            FS:EnsureSingleLockedTrackerActive(event)
        end
    elseif event == "UNIT_AURA" then
        if not FS:IsPlayerHunter() then return end
        if FS._pendingPvPHumanoids and (not FS:IsFeignDeathActive()) then
            FS:EvaluateHunterPvPTracking("UNIT_AURA")
        elseif (not FS._pvpHumanoidsLockActive) and (not FS:IsFeignDeathActive()) then
            if FS._pendingSingleLock and FS.hasMultipleTrackers then
                FS:EnsureSingleLockedTrackerActive("UNIT_AURA")
            elseif FS._pendingPostPvPRestoreKey and FS.hasMultipleTrackers then
                FS:RestorePostPvPTracking("UNIT_AURA")
            end
        end
    elseif event == "PLAYER_FLAGS_CHANGED" then
        if FS.hasMultipleTrackers and (FS._pendingSingleLock or #(FS:GetEnabledTrackers()) == 1) then
            FS:EnsureSingleLockedTrackerActive(event)
        end
    end
    if FS.hasMultipleTrackers or FS._pvpHumanoidsLockActive or FS._pendingPvPHumanoids or FS._pvpBlockedAlert then
        FS.pauseReason = FS:EvaluatePauseReason()
        FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
    end
end)

evtFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "PLAYER_LOGIN" then
        FS:GetDB()
        FS:GetCharDB()
        FS._singleLockRetryCount = 0
        FS._pvpHumanoidsRetryCount = 0
        FS:DiscoverTrackers(false)
        if C_Timer and C_Timer.After then
            C_Timer.After(1.5, function()
                FS:DiscoverTrackers(false)
            end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        FS._singleLockRetryCount = 0
        FS._pvpHumanoidsRetryCount = 0
        FS._lastPvPHumanoidsAttemptAt = 0
        FS._duelActive = false
        FS._duelRequested = false
        FS._pvpHumanoidsLockActive = false
        FS._pendingPvPHumanoids = false
        FS._pvpBlockedAlert = false
        FS:DiscoverTrackers(false)
        if FS:IsPlayerHunter() then
            FS:EvaluateHunterPvPTracking(event)
            FS:NotifyUI("ZONE_UPDATED")
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        if FS.hasMultipleTrackers or FS:IsPlayerHunter() then
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("ZONE_UPDATED")
        end
    elseif event == "SKILL_LINES_CHANGED" or event == "SPELLS_CHANGED" then
        FS:DiscoverTrackers(true)
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        FS._singleLockRetryCount = 0
        FS:DiscoverTrackers(false)
    elseif event == "MINIMAP_UPDATE_TRACKING" then
        FS:DiscoverTrackers(false)
    elseif event == "DUEL_REQUESTED" then
        FS._duelRequested = true
    elseif event == "DUEL_INBOUNDS" then
        FS._duelActive = true
        FS._duelRequested = false
        if FS:IsPlayerHunter() then
            FS:EvaluateHunterPvPTracking(event)
        end
    elseif event == "DUEL_FINISHED" then
        FS._duelActive = false
        FS._duelRequested = false
        if not (SafeBool(InCombatLockdown) or SafeBool(UnitAffectingCombat, "player")) then
            FS:RestorePostPvPTracking("DUEL_FINISHED")
            FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
        end
    elseif event == "PLAYER_ENTER_COMBAT" or event == "START_AUTOREPEAT_SPELL" then
        if FS:IsPlayerHunter() then
            FS:EvaluateHunterPvPTracking(event)
            FS:NotifyUI("PRE_COMBAT_ENGAGE")
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if FS:IsPlayerHunter() then
            FS:EvaluateHunterPvPTracking(event)
        end
        if FS.hasMultipleTrackers or FS._pvpHumanoidsLockActive or FS._pendingPvPHumanoids or FS._pvpBlockedAlert then
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if FS:IsPlayerHunter() then
            if SafeBool(InCombatLockdown) or SafeBool(UnitAffectingCombat, "player") or SafeBool(UnitAffectingCombat, "pet") then
                FS:EvaluateHunterPvPTracking(event)
            else
                FS:NotifyUI("TARGET_UPDATED")
            end
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "UNIT_TARGET" or event == "UNIT_FLAGS" or event == "UNIT_PET" then
        if FS:IsPlayerHunter()
            and (not FS._pvpHumanoidsLockActive)
            and (SafeBool(InCombatLockdown) or SafeBool(UnitAffectingCombat, "player") or SafeBool(UnitAffectingCombat, "pet"))
        then
            FS:EvaluateHunterPvPTracking(event)
        end
    elseif event == "ADDON_ACTION_BLOCKED" then
        local blockedAddon = (not IsSecretVal(arg1) and type(arg1) == "string") and arg1 or ""
        local blockedFunc = (not IsSecretVal(arg2) and type(arg2) == "string") and arg2 or ""
        if (blockedAddon == FS.ADDON_NAME or blockedAddon == "WOWEngine" or blockedAddon == "WOWEngine_ForeverSense")
            and str_find(str_lower(blockedFunc), "settracking", 1, true)
        then
            if SafeBool(InCombatLockdown) then
                FS._pvpCombatSetTrackingBlocked = true
            else
                FS.setTrackingBlocked = true
            end
            if FS:IsPlayerHunter() and FS:IsInPvPCombatContext("ADDON_ACTION_BLOCKED") then
                FS._pvpHumanoidsLockActive = false
                FS._pvpBlockedAlert = true
                FS.pauseReason = FS:EvaluatePauseReason()
                FS:NotifyUI("TRACK_UPDATED")
            end
        end
    elseif event == "LOOT_OPENED" then
        FS.isLooting = true
        if FS.hasMultipleTrackers then
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
        end
    elseif event == "LOOT_CLOSED" then
        FS.isLooting = false
        if FS.hasMultipleTrackers then
            FS:EnsureSingleLockedTrackerActive("LOOT_CLOSED")
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        FS._singleLockRetryCount = 0
        FS:RestorePostPvPTracking("PLAYER_REGEN_ENABLED")
        if FS.hasMultipleTrackers then
            FS:EnsureSingleLockedTrackerActive("PLAYER_REGEN_ENABLED")
            FS.pauseReason = FS:EvaluatePauseReason()
        end
        FS:NotifyUI("COMBAT_ENDED")
    elseif event == "PLAYER_DEAD" then
        FS._pvpHumanoidsLockActive = false
        FS._pendingPvPHumanoids = false
        FS._pvpBlockedAlert = false
        FS._pvpManualOverrideInCombat = false
        FS._prePvPActiveKey = nil
        if FS.hasMultipleTrackers then
            FS:DiscoverTrackers(false)
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PLAYER_DEAD")
        end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        FS._singleLockRetryCount = 0
        FS._pvpHumanoidsRetryCount = 0
        FS:DiscoverTrackers(false)
        if C_Timer and C_Timer.After then
            C_Timer.After(0.35, function()
                if FS.hasMultipleTrackers then
                    FS:DiscoverTrackers(false)
                end
            end)
        end
    elseif event == "PLAYER_CONTROL_GAINED" then
        FS._singleLockRetryCount = 0
        if FS.hasMultipleTrackers then
            FS:EnsureSingleLockedTrackerActive("PLAYER_CONTROL_GAINED")
            FS.pauseReason = FS:EvaluatePauseReason()
            FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
            if C_Timer and C_Timer.After then
                C_Timer.After(0.35, function()
                    if FS.hasMultipleTrackers and FS._pendingSingleLock then
                        FS:EnsureSingleLockedTrackerActive("PLAYER_CONTROL_GAINED_DELAY")
                        FS:NotifyUI("PAUSE_UPDATED", FS.pauseReason)
                    end
                end)
            end
        end
    else
        if FS.hasMultipleTrackers then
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
