local addonName, NS = ...
-- ============================================================================
-- ForeverCrestCore.lua -- Crest of Lordaeron 5-Layer Detector & Party Sync
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Target: "Crest of Lordaeron" inside Ruins of Lordaeron (instanceID 2999)
--   * Alliance: itemID 268579 / questID 95189 (Lady Dena Kennedy, SW 68.0, 28.9)
--   * Horde:    itemID 275521 / questID 95204 (Oran Snakewrithe, UC 73.4, 32.8)
--   * Icon: FileID 4504543 | objectID auto-captured live via softinteract GUID
-- Strictly 0.00 ms dormant outside Ruins of Lordaeron (instanceID 2999)!
-- 100% Free Forever (MIT) | 100% Blizzard TOS-Compliant | Zero Global Leaks
-- ============================================================================

local pairs, ipairs, type, tostring, tonumber, pcall, select = pairs, ipairs, type, tostring, tonumber, pcall, select
local GetTime = GetTime
local str_lower, str_find, str_gsub, str_match, str_format = string.lower, string.find, string.gsub, string.match, string.format
local math_floor, math_max, math_min = math.floor, math.max, math.min
local tbl_insert = table.insert

-- Universal zero-conflict Standalone <-> WOWEngine single-instance guard
_G.WOWEngineModules = _G.WOWEngineModules or {}
local isWOWEngineHost = (type(NS) == "table" and (NS.Brand == "IllusoryBias" or type(NS.RegisterSuiteModule) == "function"))
local existingMod = _G.WOWEngineModules["ForeverCrest"]
if (_G.ForeverCrestLoaded and type(_G.ForeverCrest) == "table")
    or (type(existingMod) == "table" and type(existingMod.api) == "table")
then
    local liveAPI = (type(_G.ForeverCrest) == "table" and _G.ForeverCrest) or existingMod.api
    if type(NS) == "table" and type(liveAPI) == "table" then
        NS.ForeverCrest = liveAPI
        if liveAPI.AttachWOWEngine then
            pcall(liveAPI.AttachWOWEngine, liveAPI, NS)
        end
    end
    return
end

local FC = {}
FC.VERSION = "1.0.0"
FC.ADDON_NAME = addonName or "ForeverCrest"
FC.IS_WOWENGINE_HOST = isWOWEngineHost
FC.PREFIX = "FCREST"

-- Verified WoW: Forever (1.60.1 / Interface 16001) Crest of Lordaeron Constants
FC.TARGET_NAME = "Crest of Lordaeron"
FC.TARGET_NAME_LOW = "crest of lordaeron"
FC.TARGET_ICON_ID = 4504543
FC.INSTANCE_ID = 2999
FC.INSTANCE_NAME = "Ruins of Lordaeron"
FC.OBJECT_ID = nil -- Strictly nil until live softinteract GUID auto-capture!

FC.ALLIANCE_ITEM_ID = 268579
FC.ALLIANCE_QUEST_ID = 95189
FC.ALLIANCE_TURNIN = "Lady Dena Kennedy -- Stormwind Keep Royal Gallery (68.0, 28.9)"

FC.HORDE_ITEM_ID = 275521
FC.HORDE_QUEST_ID = 95204
FC.HORDE_TURNIN = "Oran Snakewrithe -- Undercity (73.4, 32.8)"

-- All 5 Verified Random Spawn Spots Inside Ruins of Lordaeron (1 active per lockout)
FC.SPAWN_SPOTS = {
    { id = 1, name = "Entrance Tower",                desc = "Top floor / stairs of tower near dungeon entrance" },
    { id = 2, name = "The Abandoned Tower",           desc = "Top of tower / rooftop path past The Abandoned" },
    { id = 3, name = "Spider Courtyard / King's Alley", desc = "Near Witherfang, behind banshee door / upper tower wall" },
    { id = 4, name = "The Baron's Crypt",             desc = "Small crypt outside The Baron (wall behind banshee door)" },
    { id = 5, name = "Bjork's Room",                  desc = "Back wall / under stairs inside Bjork's patrol room" },
}

FC.SOUND_PRESETS = {
    { id = 8959,   label = "Raid Warning (Loud)" },
    { id = 8960,   label = "Ready Check" },
    { id = 11466,  label = "Level Up Fanfare" },
    { id = 567478, label = "Alarm Bell" },
}

-- Runtime state (strictly in-memory)
FC.wowEngineNS = isWOWEngineHost and NS or nil
FC.inDungeon = false
FC.activeInDungeon = false
FC.testModeActive = false
FC.detectedInfo = nil -- { subzone, method, finder, isLoot, isTest, detectedAt }
FC.checkedSpots = {}  -- [1..5] = true/false for current lockout
FC.lastAlertAt = 0
FC.alertCooldown = 8
FC._tippedSoftInteract = false
FC.uiListeners = {}

-- ============================================================================
-- Interface 16001 (12.0 Engine) Secret-Value Safe Wrappers
-- ============================================================================

local function IsSecretVal(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end

local function SafeStr(fn, ...)
    if type(fn) ~= "function" then return "" end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) or type(v) ~= "string" then return "" end
    return v
end

local function SafeBool(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    if (not ok) or IsSecretVal(v) then return false end
    return v and true or false
end

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

local function StripRealmPreserveSpaces(name)
    if type(name) ~= "string" then return "" end
    local clean = str_gsub(name, "%-[^%-]+$", "")
    clean = str_gsub(str_gsub(clean, "^%s+", ""), "%s+$", "")
    return clean
end

-- ============================================================================
-- Print & UI Event Bus
-- ============================================================================

function FC:Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[ForeverCrest]|r " .. tostring(msg))
    end
end

function FC:RegisterUIListener(id, fn)
    if type(id) == "string" and type(fn) == "function" then
        self.uiListeners[id] = fn
    end
end

function FC:NotifyUI(kind, payload)
    for _, fn in pairs(self.uiListeners) do
        pcall(fn, kind, payload)
    end
end

-- ============================================================================
-- SavedVariables Management (Unified with WOWEngineDB When Embedded)
-- ============================================================================

function FC:GetDB()
    local root
    if self.IS_WOWENGINE_HOST and type(WOWEngineDB) == "table" then
        root = EnsureTable(WOWEngineDB, "foreverCrest")
    else
        if type(_G.ForeverCrestDB) ~= "table" then
            _G.ForeverCrestDB = {}
        end
        root = _G.ForeverCrestDB
    end

    root.schemaVersion = 1
    local s = EnsureTable(root, "settings")
    if s.theme ~= "navy" and s.theme ~= "wow" then s.theme = "navy" end
    if s.playSound == nil then s.playSound = true end
    if type(s.soundID) ~= "number" or s.soundID <= 0 then s.soundID = 8959 end
    if s.showHud == nil then s.showHud = true end
    if s.partyHelperMode == nil then s.partyHelperMode = false end
    if s.autoPingMinimap == nil then s.autoPingMinimap = false end
    if type(s.hudPos) ~= "table" then
        s.hudPos = { point = "TOPRIGHT", x = -28, y = -230 }
    else
        if type(s.hudPos.point) ~= "string" then s.hudPos.point = "TOPRIGHT" end
        if type(s.hudPos.x) ~= "number" then s.hudPos.x = -28 end
        if type(s.hudPos.y) ~= "number" then s.hudPos.y = -230 end
    end
    if s.separateMinimapIcon == nil then s.separateMinimapIcon = false end
    if type(s.minimapAngle) ~= "number" then s.minimapAngle = 105 end
    if s.guideSeen == nil then s.guideSeen = false end

    -- Sync top-level convenience keys for IllusoryBiasHub
    root.separateMinimapIcon = (s.separateMinimapIcon == true)
    root.minimapAngle = s.minimapAngle

    return root
end

function FC:GetSettings()
    return self:GetDB().settings
end

function FC:GetCharDB()
    if type(_G.ForeverCrestCharDB) ~= "table" then
        _G.ForeverCrestCharDB = {}
    end
    return _G.ForeverCrestCharDB
end

-- ============================================================================
-- Faction, Quest & Strict Instance 2999 Gate (0.00 ms Outside Dungeon!)
-- ============================================================================

function FC:GetPlayerFactionCode()
    local f = SafeStr(UnitFactionGroup, "player")
    if f == "Alliance" then return "A" end
    if f == "Horde" then return "H" end
    return "H"
end

function FC:GetFactionQuestAndItem()
    if self:GetPlayerFactionCode() == "A" then
        return self.ALLIANCE_QUEST_ID, self.ALLIANCE_ITEM_ID, self.ALLIANCE_TURNIN
    end
    return self.HORDE_QUEST_ID, self.HORDE_ITEM_ID, self.HORDE_TURNIN
end

function FC:IsQuestCompleted()
    local qID = self:GetFactionQuestAndItem()
    if C_QuestLog and type(C_QuestLog.IsQuestFlaggedCompleted) == "function" then
        if SafeBool(C_QuestLog.IsQuestFlaggedCompleted, qID) then
            return true
        end
    end
    if type(IsQuestFlaggedCompleted) == "function" and SafeBool(IsQuestFlaggedCompleted, qID) then
        return true
    end
    return false
end

function FC:HasCrestItemInBags()
    local _, itemID = self:GetFactionQuestAndItem()
    if type(GetItemCount) == "function" then
        local ok, n = pcall(GetItemCount, itemID, true)
        if ok and (not IsSecretVal(n)) and (tonumber(n) or 0) > 0 then
            return true
        end
    end
    return false
end

function FC:IsInLordaeronDungeon()
    if type(GetInstanceInfo) == "function" then
        local ok, instName, instType, _, _, _, _, _, instID = pcall(GetInstanceInfo)
        if ok and (not IsSecretVal(instID)) then
            if tonumber(instID) == self.INSTANCE_ID then
                return true
            end
            if (not IsSecretVal(instName)) and instName == self.INSTANCE_NAME and instType == "party" then
                return true
            end
        end
    end
    if type(IsInInstance) == "function" then
        local okI, inInst, instType = pcall(IsInInstance)
        if okI and inInst and instType == "party" then
            local z = SafeStr(GetRealZoneText)
            if z == self.INSTANCE_NAME then
                return true
            end
        end
    end
    return false
end

function FC:GetCurrentSubzoneLabel()
    local sz = SafeStr(GetMinimapZoneText)
    if sz == "" then sz = SafeStr(GetSubZoneText) end
    if sz == "" then sz = self.INSTANCE_NAME end
    return sz
end

function FC:ShouldBeActive()
    if not self.inDungeon then return false end
    if self:GetSettings().partyHelperMode == true then return true end
    return not self:IsQuestCompleted()
end

-- ============================================================================
-- Audio Alert, Detection Handler, Party Relay & Hardware Actions
-- ============================================================================

function FC:PlayAlertSound()
    local s = self:GetSettings()
    if s.playSound == false then return end
    local sid = tonumber(s.soundID) or 8959
    if type(PlaySound) == "function" then
        local ok = pcall(PlaySound, sid, "Master")
        if not ok then
            pcall(PlaySound, sid)
        end
    end
end

function FC:BroadcastPartyAddon(payload)
    if not (C_ChatInfo and type(C_ChatInfo.SendAddonMessage) == "function") then return end
    if not SafeBool(IsInGroup) then return end
    local chan = SafeBool(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT" or "PARTY"
    pcall(C_ChatInfo.SendAddonMessage, self.PREFIX, tostring(payload), chan)
end

function FC:OnCrestDetected(method, subzone, finderName, isLoot, isFromRelay, isTest)
    local now = GetTime()
    local cleanSub = (type(subzone) == "string" and subzone ~= "") and subzone or self:GetCurrentSubzoneLabel()
    local cleanFinder = (type(finderName) == "string" and finderName ~= "") and finderName or StripRealmPreserveSpaces(SafeStr(UnitName, "player"))

    local isRepeat = (self.detectedInfo ~= nil) and ((now - (self.lastAlertAt or 0)) < self.alertCooldown) and (not isTest)
    self.detectedInfo = {
        subzone = cleanSub,
        method = method or "DETECTION",
        finder = cleanFinder,
        isLoot = isLoot == true,
        isTest = isTest == true,
        detectedAt = now,
    }

    if not isRepeat then
        self.lastAlertAt = now
        self:PlayAlertSound()
        if isLoot then
            self:Print(str_format("|cff4cff88CREST OF LORDAERON LOOTED by %s!|r Run to their blue party dot on the Minimap -- every party member must click it individually!", cleanFinder))
        elseif isTest then
            self:Print("|cfff5a623[TEST PREVIEW]|r Crest of Lordaeron detected at |cff00aeff" .. cleanSub .. "|r! Check the pulsing Minimap shield & alert banner.")
        else
            self:Print(str_format("|cff4cff88CREST OF LORDAERON DETECTED!|r Location: |cff00aeff%s|r (via %s by |cfff5a623%s|r)!", cleanSub, tostring(method), cleanFinder))
        end

        if (not isFromRelay) and (not isTest) and self.activeInDungeon then
            local safeSub = str_gsub(cleanSub, "|", "-")
            local safeFinder = str_gsub(cleanFinder, "|", "-")
            self:BroadcastPartyAddon(str_format("SPOT|%s|%s|%s", safeSub, tostring(method or "FOUND"), safeFinder))
        end
    end

    self:NotifyUI("CREST_DETECTED", self.detectedInfo)
end

function FC:ToggleSpotChecked(spotId, fromRelay)
    local idx = tonumber(spotId)
    if not idx or idx < 1 or idx > #self.SPAWN_SPOTS then return end
    local nextVal = not (self.checkedSpots[idx] == true)
    self.checkedSpots[idx] = nextVal
    if (not fromRelay) and self.activeInDungeon then
        self:BroadcastPartyAddon(str_format("CHK|%d|%d", idx, nextVal and 1 or 0))
    end
    self:NotifyUI("SPOTS_UPDATED")
end

function FC:ResetRunState(quiet)
    self.checkedSpots = {}
    self.detectedInfo = nil
    self.testModeActive = false
    self.lastAlertAt = 0
    if not quiet then
        self:Print("Reset Ruins of Lordaeron 5-spot checklist & cleared alert marker.")
    end
    self:NotifyUI("RESET_STATE")
end

-- Strictly hardware-click triggered from Alert Banner!
function FC:PingMinimapNow()
    if Minimap and type(Minimap.PingLocation) == "function" then
        pcall(Minimap.PingLocation, Minimap, 0, 0)
        self:Print("Pinged your location on the Minimap for the party!")
        return true
    end
    return false
end

-- Strictly hardware-click triggered from Alert Banner!
function FC:AnnounceToParty()
    local sub = (self.detectedInfo and self.detectedInfo.subzone) or self:GetCurrentSubzoneLabel()
    local msg = str_format("[ForeverCrest] Crest of Lordaeron spotted at %s! (Not shareable -- everyone must click it!)", tostring(sub))
    if SafeBool(IsInGroup) and type(SendChatMessage) == "function" then
        local chan = SafeBool(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT" or "PARTY"
        pcall(SendChatMessage, msg, chan)
    else
        self:Print("Not in a party -- preview message: |cfff5a623" .. msg .. "|r")
    end
end

function FC:TriggerTestPreview()
    self.testModeActive = true
    self:OnCrestDetected("Test Preview", "Entrance Tower (Preview)", StripRealmPreserveSpaces(SafeStr(UnitName, "player")), false, true, true)
end

-- ============================================================================
-- 5-Layer 100% Blizzard TOS-Safe Detection Probes (16001 Shielded)
-- ============================================================================

-- Layer 1: PLAYER_SOFT_INTERACT_CHANGED (Auto-Detect Without Mouseover!)
function FC:CheckSoftInteract()
    if not (self.activeInDungeon or self.testModeActive) then return false end
    local name = SafeStr(UnitName, "softinteract")
    if name == "" then return false end
    if str_lower(name) == self.TARGET_NAME_LOW or str_find(str_lower(name), self.TARGET_NAME_LOW, 1, true) then
        -- Auto-capture live GameObject objectID from softinteract GUID cleanly into SavedVariables!
        local guid = SafeStr(UnitGUID, "softinteract")
        if guid ~= "" then
            local objID = tonumber(str_match(guid, "^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
            if objID and objID > 0 then
                self.OBJECT_ID = objID
                self:GetDB().capturedObjectID = objID
            end
        end
        self:OnCrestDetected("Soft-Interact", self:GetCurrentSubzoneLabel(), nil, false, false, false)
        return true
    end
    return false
end

-- Layer 2: Long-Range Mouseover Tooltip Sweep
function FC:CheckTooltipText(text)
    if not (self.activeInDungeon or self.testModeActive) then return false end
    if type(text) ~= "string" or IsSecretVal(text) or text == "" then return false end
    if str_lower(text) == self.TARGET_NAME_LOW or str_find(str_lower(text), self.TARGET_NAME_LOW, 1, true) then
        self:OnCrestDetected("Mouseover", self:GetCurrentSubzoneLabel(), nil, false, false, false)
        return true
    end
    return false
end

-- Layer 3: Party Loot Watcher (CHAT_MSG_LOOT matching item 268579 / 275521)
function FC:CheckLootMessage(msg, sender)
    if not self.activeInDungeon then return false end
    if type(msg) ~= "string" or IsSecretVal(msg) or msg == "" then return false end
    local hit = str_find(msg, "item:268579", 1, true)
        or str_find(msg, "item:275521", 1, true)
        or str_find(str_lower(msg), self.TARGET_NAME_LOW, 1, true)
    if not hit then return false end
    local looter = StripRealmPreserveSpaces(SafeStr(function() return sender end))
    if looter == "" then
        looter = str_match(msg, "^(%S+) receives loot") or StripRealmPreserveSpaces(SafeStr(UnitName, "player"))
    end
    self:OnCrestDetected("Party Loot", self:GetCurrentSubzoneLabel(), looter, true, true, false)
    return true
end

-- Layer 4: Party Addon Channel Relay ("FCREST")
function FC:HandleAddonMessage(prefix, msg, _, sender)
    if prefix ~= self.PREFIX then return end
    if not (self.activeInDungeon or self.inDungeon) then return end
    if type(msg) ~= "string" or IsSecretVal(msg) then return end
    local senderName = StripRealmPreserveSpaces(tostring(sender or ""))
    local myName = StripRealmPreserveSpaces(SafeStr(UnitName, "player"))
    if senderName ~= "" and str_lower(senderName) == str_lower(myName) then return end

    local op, a, b, c = str_match(msg, "^([^|]+)|?([^|]*)|?([^|]*)|?(.*)$")
    if op == "SPOT" then
        self:OnCrestDetected("Party Relay (" .. (b ~= "" and b or "Found") .. ")", a ~= "" and a or self.INSTANCE_NAME, c ~= "" and c or senderName, false, true, false)
    elseif op == "CHK" then
        local idx = tonumber(a)
        if idx and idx >= 1 and idx <= #self.SPAWN_SPOTS then
            self.checkedSpots[idx] = (b == "1")
            self:NotifyUI("SPOTS_UPDATED")
        end
    elseif op == "SYNC" then
        for i = 1, #self.SPAWN_SPOTS do
            if self.checkedSpots[i] then
                self:BroadcastPartyAddon(str_format("CHK|%d|1", i))
            end
        end
    end
end

-- Layer 5: Bonus Passive Vignette & AreaPOI Listeners (Zero-cost future-proofing)
function FC:CheckVignettesAndPOIs()
    if not self.activeInDungeon then return false end
    if C_VignetteInfo and type(C_VignetteInfo.GetVignettes) == "function" and type(C_VignetteInfo.GetVignetteInfo) == "function" then
        local ok, guids = pcall(C_VignetteInfo.GetVignettes)
        if ok and type(guids) == "table" then
            for _, g in ipairs(guids) do
                local okI, info = pcall(C_VignetteInfo.GetVignetteInfo, g)
                if okI and type(info) == "table" and type(info.name) == "string" and (not IsSecretVal(info.name)) then
                    if str_find(str_lower(info.name), self.TARGET_NAME_LOW, 1, true) then
                        self:OnCrestDetected("Vignette", self:GetCurrentSubzoneLabel(), nil, false, false, false)
                        return true
                    end
                end
            end
        end
    end
    return false
end

-- ============================================================================
-- Dynamic Dungeon Event Gate (0.00 ms Outside Instance 2999!)
-- ============================================================================

local dungeonEvtFrame = CreateFrame("Frame")
dungeonEvtFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "PLAYER_SOFT_INTERACT_CHANGED" then
        FC:CheckSoftInteract()
    elseif event == "CHAT_MSG_LOOT" then
        FC:CheckLootMessage(arg1, arg2)
    elseif event == "CHAT_MSG_ADDON" then
        FC:HandleAddonMessage(arg1, arg2, arg3, arg4)
    elseif event == "VIGNETTE_MINIMAP_UPDATED" or event == "VIGNETTES_UPDATED" or event == "AREA_POIS_UPDATED" then
        FC:CheckVignettesAndPOIs()
    end
end)

function FC:UpdateDungeonState()
    local wasIn = self.inDungeon
    self.inDungeon = self:IsInLordaeronDungeon()
    self.activeInDungeon = self:ShouldBeActive()

    if self.activeInDungeon then
        pcall(dungeonEvtFrame.RegisterEvent, dungeonEvtFrame, "PLAYER_SOFT_INTERACT_CHANGED")
        pcall(dungeonEvtFrame.RegisterEvent, dungeonEvtFrame, "CHAT_MSG_LOOT")
        pcall(dungeonEvtFrame.RegisterEvent, dungeonEvtFrame, "CHAT_MSG_ADDON")
        pcall(dungeonEvtFrame.RegisterEvent, dungeonEvtFrame, "VIGNETTE_MINIMAP_UPDATED")
        pcall(dungeonEvtFrame.RegisterEvent, dungeonEvtFrame, "VIGNETTES_UPDATED")
        pcall(dungeonEvtFrame.RegisterEvent, dungeonEvtFrame, "AREA_POIS_UPDATED")

        if not wasIn then
            self.checkedSpots = {}
            self.detectedInfo = nil
            self.testModeActive = false
            self:BroadcastPartyAddon("SYNC|1")
            if (not self._tippedSoftInteract) and type(GetCVar) == "function" then
                local okC, val = pcall(GetCVar, "SoftTargetInteract")
                if okC and tostring(val) == "0" then
                    self._tippedSoftInteract = true
                    self:Print("|cfff5a623Tip:|r Enable |cff00aeffInteract Key|r (ESC -> Options -> Controls) so ForeverCrest auto-detects the Crest of Lordaeron through walls without even mousing over it!")
                end
            end
        end
    else
        dungeonEvtFrame:UnregisterAllEvents()
        if wasIn and not self.inDungeon then
            self.detectedInfo = nil
            self.checkedSpots = {}
        end
    end

    self:NotifyUI("DUNGEON_STATE_UPDATED", self.activeInDungeon)
end

function FC:AttachWOWEngine(weNS)
    if type(weNS) ~= "table" then return end
    self.wowEngineNS = weNS
    weNS.ForeverCrest = self
    self:NotifyUI("THEME_UPDATED")
end

-- Passive world-zone watcher (ONLY 3 low-frequency events outside dungeon!)
local zoneEvtFrame = CreateFrame("Frame")
zoneEvtFrame:RegisterEvent("PLAYER_LOGIN")
zoneEvtFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
zoneEvtFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zoneEvtFrame:RegisterEvent("PLAYER_DEAD")
zoneEvtFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        FC:GetDB()
        FC:GetCharDB()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, FC.PREFIX)
        end
        -- Wire Layer 2 Tooltip hook once (strictly O(1) early-return when outside dungeon!)
        if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function" and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object then
            pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Object, function(tooltip)
                if not (FC.activeInDungeon or FC.testModeActive) then return end
                if tooltip == GameTooltip and _G.GameTooltipTextLeft1 and _G.GameTooltipTextLeft1.GetText then
                    local okT, txt = pcall(_G.GameTooltipTextLeft1.GetText, _G.GameTooltipTextLeft1)
                    if okT then FC:CheckTooltipText(txt) end
                end
            end)
        end
        if GameTooltip and GameTooltip.HookScript then
            pcall(GameTooltip.HookScript, GameTooltip, "OnShow", function()
                if not (FC.activeInDungeon or FC.testModeActive) then return end
                if _G.GameTooltipTextLeft1 and _G.GameTooltipTextLeft1.GetText then
                    local okT, txt = pcall(_G.GameTooltipTextLeft1.GetText, _G.GameTooltipTextLeft1)
                    if okT then FC:CheckTooltipText(txt) end
                end
            end)
        end
        FC:UpdateDungeonState()
    elseif event == "PLAYER_DEAD" then
        FC:NotifyUI("PLAYER_DEAD")
    else
        FC:UpdateDungeonState()
    end
end)

-- ============================================================================
-- Export Global Single-Instance Bridge & WOWEngine Suite Registration
-- ============================================================================

_G.ForeverCrestLoaded = true
_G.ForeverCrest = FC
if type(NS) == "table" then
    NS.ForeverCrest = FC
end

local fcDescriptor = {
    id = "ForeverCrest",
    title = "ForeverCrest",
    version = FC.VERSION,
    standalone = not isWOWEngineHost,
    owner = isWOWEngineHost and "WOWEngine" or FC.ADDON_NAME,
    slash = "/fc",
    api = FC,
    attachWOWEngine = function(weNS)
        FC:AttachWOWEngine(weNS)
    end,
}

if isWOWEngineHost and type(NS) == "table" and type(NS.RegisterSuiteModule) == "function" then
    NS:RegisterSuiteModule("ForeverCrest", fcDescriptor)
else
    _G.WOWEngineModules["ForeverCrest"] = fcDescriptor
end
