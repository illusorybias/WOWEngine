local addonName, NS = ...

-- ============================================================
-- Snuggies — WoW: Forever (1.60.1 / Interface 16001)
-- Standalone CurseForge Addon + Zero-Conflict WOWEngine Module
-- By IllusoryBias
-- 100% Blizzard TOS & Hardware-Event Compliant:
--   * Zero /run or /script macros (native slash commands only)
--   * Zero runtime HTTP calls in Lua
--   * Open-world /say triggered strictly via user click or macro
--   * Automated replies use WHISPER / PARTY + strict anti-spam cooldowns
-- ============================================================

-- Single-instance guard so running standalone Snuggies + WOWEngine never conflicts
if _G.SnuggiesLoaded and type(_G.Snuggies) == "table" then
    if type(NS) == "table" then
        NS.Snuggies = _G.Snuggies
        if _G.Snuggies.AttachWOWEngine then
            pcall(_G.Snuggies.AttachWOWEngine, _G.Snuggies, NS)
        end
    end
    return
end

_G.SnuggiesLoaded = true

local S = {}
_G.Snuggies = S
if type(NS) == "table" then
    NS.Snuggies = S
end

S.VERSION = "1.0.0-beta.8"
S.PREFIX = "SNUGGIES"
S.CHANNEL_NAME = "SnuggiesNet"
S.BAG_DOWN_DURATION = 300        -- 5 minutes after placing Sleeping Bag
S.REDIRECT_COOLDOWN = 300        -- 5 minutes per player anti-spam cooldown
S.CLAIM_WINDOW = 10              -- 10s multi-host deduplication window
S.TOAST_COOLDOWN = 90            -- Minimum seconds between automatic refresh toasts
S.REFRESH_WARN_SECS = 3600       -- Warn when 3/3 Sleeping Bag buff < 60 minutes remaining (and no Bonus XP buff)

-- Runtime state
S.bagDownUntil = 0
S.snoozeUntil = 0
S.lastToastAt = 0
S.lastStackCount = 0
S.turnoverNotified = false
S._lastBagPlacedAt = 0
S._lastBagCooldownStart = 0
S._cachedBagSpellID = nil
S._cachedBagSpellName = nil
S._wasInGroup = false
S.redirectCooldowns = {}
S.claimedRequests = {}
S.pendingInvites = {}
S.recentInvited = {}
S.activeTab = "Horde"
S.wowEngineNS = nil

local HUMOROUS_TOASTS = {
    "Your toes are turning into frostbolts! Refresh your Snuggies buff before the coyotes get you!",
    "Campfire warm, Snuggies cold -- click below to politely beg for Snuggies!",
    "Warning: Critically low coziness detected. Ask for a Snuggies invite immediately!",
    "A nearby campfire crackles... and judges your lack of a 3/3 Sleeping Bag buff.",
    "Don't grind cold! Grab a Snuggies invite and level in maximum blanket luxury.",
    "Scientifically proven: Azeroth heroes with fresh Snuggies crit 100% harder (citation needed).",
    "Your Sleeping Bag XP buff is fading fast -- deploy emergency Snuggies protocol!",
    "Smells like marshmallows and bonus XP nearby. Time to ask for Snuggies!",
    "No Sleeping Bag? No problem. One click below and the Snuggies Squad has your back.",
    "Rumor has it the Supreme Snuggle Lord is nearby. Ask for Snuggies!",
}

local THEMES = {
    default = {
        id = "default",
        label = "IllusoryBias",
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        bgColor = { 0.039, 0.098, 0.184, 0.98 },
        panelColor = { 0.059, 0.137, 0.259, 0.96 },
        headerColor = { 0.06, 0.16, 0.34, 0.98 },
        borderColor = { 0.961, 0.651, 0.137, 0.98 },
        barTrack = { 0.07, 0.12, 0.22, 0.96 },
        rowEven = { 0.04, 0.09, 0.19, 0.90 },
        rowOdd = { 0.06, 0.13, 0.24, 0.90 },
        titleColor = { 0.961, 0.651, 0.137, 1.0 },
        accentHex = "|cfff5a623",
        brandHex = "|cff00aeff",
    },
    wow = {
        id = "wow",
        label = "Standard WoW",
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 24,
        bgColor = { 0.14, 0.11, 0.08, 0.98 },
        panelColor = { 0.18, 0.14, 0.10, 0.96 },
        headerColor = { 0.22, 0.17, 0.11, 0.96 },
        borderColor = { 0.85, 0.72, 0.45, 0.98 },
        barTrack = { 0.12, 0.10, 0.08, 0.96 },
        rowEven = { 0.14, 0.11, 0.08, 0.90 },
        rowOdd = { 0.19, 0.15, 0.11, 0.90 },
        titleColor = { 1.0, 0.82, 0.0, 1.0 },
        accentHex = "|cffffd100",
        brandHex = "|cffffd100",
    },
}

-- ============================================================
-- Helpers & Safe API Wrappers
-- ============================================================

local function Trim(str)
    if type(str) ~= "string" then return "" end
    return (str:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function StripRealm(name)
    if type(name) ~= "string" then return "" end
    local short = name:match("^([^%-]+)")
    return short or name
end

local function GetPlayerKey()
    local name = UnitName("player") or "Unknown"
    local realm = (GetRealmName and GetRealmName()) or "Forever"
    return name .. "-" .. realm, name, realm
end

local function GetPlayerFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if f == "Horde" or f == "Alliance" then
        return f
    end
    return "Neutral"
end

local function GetTodayKey()
    if type(date) == "function" then
        return date("%Y-%m-%d")
    end
    return "today"
end

local function GetCurrentHour()
    if type(date) == "function" then
        local h = tonumber(date("%H"))
        if h and h >= 0 and h <= 23 then
            return h
        end
    end
    return 12
end

function S:Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00aeff[Snuggies]|r " .. tostring(msg or ""))
    end
end

function S:EnsureDB()
    -- Use standalone SnuggiesDB when available; otherwise attach cleanly under WOWEngineDB
    local root
    if addonName == "Snuggies" or type(_G.SnuggiesDB) == "table" then
        if type(_G.SnuggiesDB) ~= "table" then
            _G.SnuggiesDB = {}
        end
        root = _G.SnuggiesDB
    elseif type(_G.WOWEngineDB) == "table" then
        if type(_G.WOWEngineDB.snuggies) ~= "table" then
            _G.WOWEngineDB.snuggies = {}
        end
        root = _G.WOWEngineDB.snuggies
    else
        if type(_G.SnuggiesDB) ~= "table" then
            _G.SnuggiesDB = {}
        end
        root = _G.SnuggiesDB
    end

    if type(root.settings) ~= "table" then root.settings = {} end
    local cfg = root.settings
    if cfg.hostEnabled == nil then cfg.hostEnabled = false end
    if cfg.autoArmOnBagCast == nil then cfg.autoArmOnBagCast = true end
    if cfg.autoInviteAllRequests == nil then cfg.autoInviteAllRequests = true end
    if cfg.redirectDerivatives == nil then cfg.redirectDerivatives = true end
    if cfg.refreshToasts == nil then cfg.refreshToasts = true end
    if cfg.hostSayButtonToast == nil then cfg.hostSayButtonToast = true end
    if cfg.turnoverToast == nil then cfg.turnoverToast = true end
    if cfg.channelSync == nil then cfg.channelSync = false end
    if cfg.theme ~= "wow" and cfg.theme ~= "default" then cfg.theme = "default" end
    if (cfg.settingsRev or 0) < 2 then
        if cfg.refreshWarnMins == nil or cfg.refreshWarnMins == 10 then
            cfg.refreshWarnMins = 60
        end
        cfg.settingsRev = 2
    end
    if type(cfg.refreshWarnMins) ~= "number" or cfg.refreshWarnMins < 1 then cfg.refreshWarnMins = 60 end

    if type(root.leaderboard) ~= "table" then root.leaderboard = {} end
    if type(root.leaderboard.Horde) ~= "table" then root.leaderboard.Horde = {} end
    if type(root.leaderboard.Alliance) ~= "table" then root.leaderboard.Alliance = {} end

    if type(root.stats) ~= "table" then root.stats = {} end
    if type(root.stats.daily) ~= "table" then root.stats.daily = {} end
    if type(root.stats.hourly) ~= "table" then root.stats.hourly = {} end
    if type(root.stats.totals) ~= "table" then
        root.stats.totals = {
            hosted = 0,
            invitesSent = 0,
            redirects = 0,
            buffRefreshes = 0,
            snuggiesJoined = 0,
        }
    end

    if type(root.toastPos) ~= "table" then
        root.toastPos = { point = "TOP", x = 0, y = -135 }
    end

    self.db = root
    return root
end

function S:GetThemeSpec()
    local db = self:EnsureDB()
    local mode = db.settings.theme or "default"
    if self.wowEngineNS and self.wowEngineNS.Theme and self.wowEngineNS.Theme.GetMode then
        local ok, m = pcall(self.wowEngineNS.Theme.GetMode, self.wowEngineNS.Theme)
        if ok and (m == "wow" or m == "default") then
            mode = m
        end
    end
    return THEMES[mode] or THEMES.default
end

function S:ApplyBackdrop(frame, kind)
    if not frame then return end
    if type(frame.SetBackdrop) ~= "function" and type(Mixin) == "function" and type(BackdropTemplateMixin) == "table" then
        pcall(Mixin, frame, BackdropTemplateMixin)
    end
    if type(frame.SetBackdrop) ~= "function" then return end
    local spec = self:GetThemeSpec()
    local bgCol = (kind == "panel") and spec.panelColor or spec.bgColor
    local edgeSz = (kind == "panel") and 12 or spec.edgeSize
    local inset = (edgeSz >= 20) and 6 or 4
    pcall(frame.SetBackdrop, frame, {
        bgFile = spec.bgFile,
        edgeFile = spec.edgeFile,
        tile = true,
        tileSize = (edgeSz >= 20) and 32 or 16,
        edgeSize = edgeSz,
        insets = { left = inset, right = inset, top = inset, bottom = inset },
    })
    if frame.SetBackdropColor then
        pcall(frame.SetBackdropColor, frame, bgCol[1], bgCol[2], bgCol[3], bgCol[4])
    end
    if frame.SetBackdropBorderColor then
        pcall(frame.SetBackdropBorderColor, frame, spec.borderColor[1], spec.borderColor[2], spec.borderColor[3], spec.borderColor[4])
    end
end

function S:AttachWOWEngine(weNS)
    if type(weNS) ~= "table" then return end
    self.wowEngineNS = weNS
    if weNS.Theme and type(weNS.Theme.listeners) == "table" then
        local already = false
        for _, fn in ipairs(weNS.Theme.listeners) do
            if fn == self._themeListener then
                already = true
                break
            end
        end
        if not already then
            self._themeListener = function()
                S:RefreshAllThemes()
            end
            table.insert(weNS.Theme.listeners, self._themeListener)
        end
    end
    self:RefreshAllThemes()
end

function S:RefreshAllThemes()
    if self.mainFrame then
        self:ApplyBackdrop(self.mainFrame, "window")
        local spec = self:GetThemeSpec()
        if self.mainFrame.headerBg then
            self.mainFrame.headerBg:SetColorTexture(spec.headerColor[1], spec.headerColor[2], spec.headerColor[3], spec.headerColor[4])
        end
        if self.mainFrame.titleText then
            self.mainFrame.titleText:SetTextColor(spec.titleColor[1], spec.titleColor[2], spec.titleColor[3], 1)
        end
        if self.mainFrame.contentBg then
            self:ApplyBackdrop(self.mainFrame.contentBg, "panel")
        end
        if self.mainFrame:IsShown() then
            self:RefreshMainUI()
        end
    end
    if self.toastFrame then
        self:ApplyBackdrop(self.toastFrame, "window")
    end
end

-- ============================================================
-- Blizzard State Guards (Combat, LFG, Instance, Party, Auras)
-- ============================================================

function S:IsInLFGOrQueue()
    if C_LFGList and C_LFGList.HasActiveEntryInfo then
        local ok, active = pcall(C_LFGList.HasActiveEntryInfo)
        if ok and active then return true end
    end
    if type(GetLFGMode) == "function" then
        local cats = { 1, 2, 3, 4 }
        for _, cat in ipairs(cats) do
            local ok, mode = pcall(GetLFGMode, cat)
            if ok and mode and mode ~= "" then
                return true
            end
        end
    end
    return false
end

function S:IsAutoPaused()
    if InCombatLockdown and InCombatLockdown() then
        return true, "in combat"
    end
    if IsInInstance then
        local ok, inInst = pcall(IsInInstance)
        if ok and inInst then
            return true, "in instance"
        end
    end
    if UnitIsAFK then
        local ok, afk = pcall(UnitIsAFK, "player")
        if ok and afk then return true, "AFK" end
    end
    if UnitIsDND then
        local ok, dnd = pcall(UnitIsDND, "player")
        if ok and dnd then return true, "DND" end
    end
    if self:IsInLFGOrQueue() then
        return true, "searching for group (LFG)"
    end
    return false, nil
end

function S:HasOpenPartySlot()
    if IsInRaid and IsInRaid() then
        return false
    end
    local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    if count == 0 then
        return true
    end
    if count >= 5 then
        return false
    end
    if UnitIsGroupLeader and not UnitIsGroupLeader("player") then
        return false
    end
    return true
end

function S:HasSleepingBagInBags()
    local count = 0
    if C_Item and C_Item.GetItemCount then
        local okId, cId = pcall(C_Item.GetItemCount, 211527)
        if okId and type(cId) == "number" and cId > 0 then count = cId end
        if count == 0 then
            local ok, c = pcall(C_Item.GetItemCount, "Cozy Sleeping Bag")
            if ok and type(c) == "number" then count = c end
        end
    elseif type(GetItemCount) == "function" then
        local okId, cId = pcall(GetItemCount, 211527)
        if okId and type(cId) == "number" and cId > 0 then count = cId end
        if count == 0 then
            local ok, c = pcall(GetItemCount, "Cozy Sleeping Bag")
            if ok and type(c) == "number" then count = c end
        end
    end
    if count > 0 then return true end

    -- Bridge with WOWEngine FU-048 Sleeping Bag ownership tracker if present
    if self.wowEngineNS and type(self.wowEngineNS.GetSleepingBagDB) == "function" then
        local ok, sbdb = pcall(self.wowEngineNS.GetSleepingBagDB, self.wowEngineNS)
        if ok and type(sbdb) == "table" then
            local _, name = GetPlayerKey()
            local rec = sbdb[name]
            if type(rec) == "table" and rec.owned then
                return true
            end
        end
    end
    return false
end

function S:IsHostActive()
    local db = self:EnsureDB()
    if not db.settings.hostEnabled then
        return false
    end
    local paused = self:IsAutoPaused()
    if paused then
        return false
    end
    if not self:HasOpenPartySlot() then
        return false
    end
    -- Host must either have bag actively down OR own a Cozy Sleeping Bag in bags
    if time() <= (self.bagDownUntil or 0) then
        return true
    end
    if self:HasSleepingBagInBags() then
        return true
    end
    return false
end

-- Known WoW: Forever (1.60.1) / Classic Cozy Sleeping Bag (Item 211527) spell IDs
local SLEEPING_BAG_ITEM_ID = 211527

local SLEEPING_BAG_BUFF_SPELL_IDS = {
    [429959] = true, -- Well-Rested (+1%..+3% XP stacking buff)
    [439879] = true, -- Cozy Sleeping Bag / Well-Rested (alt)
    [439880] = true,
    [439881] = true,
}

local SLEEPING_BAG_AURA_SPELL_IDS = {
    [429960] = true, -- Well-Rested Tracking Aura (actively inside sleeping bag)
}

local SLEEPING_BAG_CAST_SPELL_IDS = {
    [429958] = true, -- Cozy Sleeping Bag cast/family
    [429961] = true, -- Unroll Bag (Item 211527 Use spell)
    [439879] = true,
    [439880] = true,
    [439881] = true,
}

function S:GetSleepingBagItemSpell()
    if self._cachedBagSpellID or self._cachedBagSpellName then
        return self._cachedBagSpellName, self._cachedBagSpellID
    end
    local sName, sID
    if C_Item and C_Item.GetItemSpell then
        local ok, n, id = pcall(C_Item.GetItemSpell, SLEEPING_BAG_ITEM_ID)
        if ok then sName, sID = n, id end
    elseif type(GetItemSpell) == "function" then
        local ok, n, id = pcall(GetItemSpell, SLEEPING_BAG_ITEM_ID)
        if ok then sName, sID = n, id end
    end
    if type(sName) == "string" and sName ~= "" then
        self._cachedBagSpellName = string.lower(sName)
    end
    if type(sID) == "number" and sID > 0 then
        self._cachedBagSpellID = sID
    end
    return self._cachedBagSpellName, self._cachedBagSpellID
end

function S:IsSleepingBagCastSpell(spellID, spellName)
    if spellID and SLEEPING_BAG_CAST_SPELL_IDS[spellID] then
        return true
    end
    local cachedName, cachedID = self:GetSleepingBagItemSpell()
    if spellID and cachedID and spellID == cachedID then
        return true
    end
    local low = string.lower(spellName or "")
    if low ~= "" then
        if cachedName and cachedName ~= "" and low == cachedName then
            return true
        end
        if low:find("sleeping bag", 1, true)
            or low:find("unroll bag", 1, true)
            or low:find("unfurl", 1, true)
            or low:find("cozy sleeping", 1, true)
        then
            return true
        end
    end
    return false
end

function S:CheckSleepingBagCooldown()
    local start, duration, enable
    if C_Container and C_Container.GetItemCooldown then
        local ok, s, d, e = pcall(C_Container.GetItemCooldown, SLEEPING_BAG_ITEM_ID)
        if ok then start, duration, enable = s, d, e end
    elseif type(GetItemCooldown) == "function" then
        local ok, s, d, e = pcall(GetItemCooldown, SLEEPING_BAG_ITEM_ID)
        if ok then start, duration, enable = s, d, e end
    end
    if not start or start <= 0 or not duration or duration < 10 then
        return
    end
    if enable ~= nil and enable == 0 then
        return
    end
    local now = (GetTime and GetTime()) or 0
    -- Only trigger when the Cozy Sleeping Bag cooldown JUST started (within last 3 seconds)
    if math.abs(start - (self._lastBagCooldownStart or 0)) > 1 and (now - start) >= -0.5 and (now - start) <= 3 then
        self._lastBagCooldownStart = start
        self:OnSleepingBagPlaced()
    end
end

function S:GetPartyLeaderName()
    if not (IsInGroup and IsInGroup()) then return nil end
    if UnitIsGroupLeader and UnitIsGroupLeader("player") then
        local key = GetPlayerKey()
        return key
    end
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists and UnitExists(unit) and UnitIsGroupLeader and UnitIsGroupLeader(unit) then
            local name, realm = UnitName(unit)
            if name and name ~= "" then
                if realm and realm ~= "" then
                    return name .. "-" .. realm, name
                end
                return name, name
            end
        end
    end
    return nil
end

function S:HasPartyRoom()
    if IsInRaid and IsInRaid() then return false end
    local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    return count < 5
end

function S:ScanUnitBuffs(unit)
    local hasCampfire = false
    local bagStacks = 0
    local bagRemaining = 0
    local inSleepingBag = false
    local hasBonusXP = false
    local now = (GetTime and GetTime()) or 0

    for i = 1, 40 do
        local name, applications, expirationTime, spellID
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not ok or not aura then break end
            name = aura.name
            applications = aura.applications or 0
            expirationTime = aura.expirationTime or 0
            spellID = aura.spellId
        elseif type(UnitBuff) == "function" then
            local ok, bName, _, bCount, _, _, bExp, _, _, _, bSpellID = pcall(UnitBuff, unit, i)
            if not ok or not bName then break end
            name = bName
            applications = bCount or 0
            expirationTime = bExp or 0
            spellID = bSpellID
        else
            break
        end

        if type(name) == "string" then
            -- Normalize hyphens/underscores to spaces so "Well-Rested" and "Well Rested" both match
            local low = string.lower(name):gsub("[%-_]+", " ")
            local isBagBuffSpell = spellID and SLEEPING_BAG_BUFF_SPELL_IDS[spellID] or false
            local isBagTrackAura = spellID and SLEEPING_BAG_AURA_SPELL_IDS[spellID] or false

            if low:find("cozy fire", 1, true) or low:find("campfire", 1, true) or low:find("camp fire", 1, true) or low:find("camp tent", 1, true) then
                hasCampfire = true
            end
            if isBagTrackAura or low:find("sleeping bag", 1, true) or low:find("cozy sleeping", 1, true) then
                inSleepingBag = true
            end
            if low:find("bonus experience", 1, true) or low:find("bonus xp", 1, true) or low:find("student fodder", 1, true) or low:find("discoverer", 1, true) then
                hasBonusXP = true
            end
            if (not isBagTrackAura) and (isBagBuffSpell or low:find("well rested", 1, true) or low:find("sleeping bag", 1, true) or low:find("cozy sleeping", 1, true)) then
                local st = tonumber(applications) or 0
                if st < 1 then st = 1 end
                local rem = (expirationTime and expirationTime > now) and (expirationTime - now) or 0
                if st > bagStacks or (st == bagStacks and rem > bagRemaining) then
                    bagStacks = st
                    bagRemaining = rem
                end
            end
        end
    end

    return hasCampfire, bagStacks, bagRemaining, inSleepingBag, hasBonusXP
end

-- ============================================================
-- Leaderboard, Ranks, Stats & Peer Addon-Comm Sync
-- ============================================================

function S:GetRankTitle(score)
    score = tonumber(score) or 0
    if score >= 100 then
        return "Supreme Snuggle Lord"
    elseif score >= 40 then
        return "Master of Warmth"
    elseif score >= 15 then
        return "Campfire Cuddler"
    elseif score >= 5 then
        return "Blanket Squire"
    end
    return "Chilly Initiate"
end

function S:GetOrCreateLeaderEntry(faction, playerKey, displayName, realm)
    local db = self:EnsureDB()
    if faction ~= "Horde" and faction ~= "Alliance" then
        faction = GetPlayerFaction()
    end
    if faction ~= "Horde" and faction ~= "Alliance" then
        faction = "Horde"
    end
    local bucket = db.leaderboard[faction]
    local entry = bucket[playerKey]
    if type(entry) ~= "table" then
        entry = {
            key = playerKey,
            name = displayName or StripRealm(playerKey),
            realm = realm or "Forever",
            faction = faction,
            hosted = 0,
            invitesSent = 0,
            redirects = 0,
            buffRefreshes = 0,
            lastSeen = time(),
        }
        bucket[playerKey] = entry
    else
        entry.lastSeen = time()
    end
    return entry
end

function S:RecordStat(statType, amount)
    amount = tonumber(amount) or 1
    local db = self:EnsureDB()
    local playerKey, displayName, realm = GetPlayerKey()
    local faction = GetPlayerFaction()
    local entry = self:GetOrCreateLeaderEntry(faction, playerKey, displayName, realm)

    if statType == "invite" then
        entry.invitesSent = (entry.invitesSent or 0) + amount
        entry.hosted = (entry.hosted or 0) + amount
        db.stats.totals.invitesSent = (db.stats.totals.invitesSent or 0) + amount
        db.stats.totals.hosted = (db.stats.totals.hosted or 0) + amount
    elseif statType == "redirect" then
        entry.redirects = (entry.redirects or 0) + amount
        db.stats.totals.redirects = (db.stats.totals.redirects or 0) + amount
    elseif statType == "refresh" then
        entry.buffRefreshes = (entry.buffRefreshes or 0) + amount
        db.stats.totals.buffRefreshes = (db.stats.totals.buffRefreshes or 0) + amount
    elseif statType == "joined" then
        db.stats.totals.snuggiesJoined = (db.stats.totals.snuggiesJoined or 0) + amount
    end

    local today = GetTodayKey()
    db.stats.daily[today] = (db.stats.daily[today] or 0) + amount
    local hr = tostring(GetCurrentHour())
    db.stats.hourly[hr] = (db.stats.hourly[hr] or 0) + amount

    self:BroadcastSelfStats()
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

function S:SendAddonMsg(payload, channel, target)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    pcall(C_ChatInfo.SendAddonMessage, self.PREFIX, payload, channel, target)
end

function S:BroadcastSelfStats(whisperTarget)
    local db = self:EnsureDB()
    local playerKey, displayName, realm = GetPlayerKey()
    local faction = GetPlayerFaction()
    if faction ~= "Horde" and faction ~= "Alliance" then return end
    local entry = self:GetOrCreateLeaderEntry(faction, playerKey, displayName, realm)
    local payload = string.format(
        "STAT|%s|%s|%s|%d|%d|%d|%d",
        faction,
        displayName,
        realm,
        tonumber(entry.hosted) or 0,
        tonumber(entry.invitesSent) or 0,
        tonumber(entry.redirects) or 0,
        tonumber(entry.buffRefreshes) or 0
    )
    if whisperTarget then
        self:SendAddonMsg(payload, "WHISPER", whisperTarget)
        return
    end
    if IsInGroup and IsInGroup() then
        self:SendAddonMsg(payload, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    end
    if IsInGuild and IsInGuild() then
        self:SendAddonMsg(payload, "GUILD")
    end
    if db.settings.channelSync and type(GetChannelName) == "function" then
        local ok, chId = pcall(GetChannelName, self.CHANNEL_NAME)
        if ok and chId and chId > 0 then
            self:SendAddonMsg(payload, "CHANNEL", chId)
        end
    end
end

function S:BroadcastClaim(targetShort)
    local db = self:EnsureDB()
    local payload = "CLAIM|" .. string.lower(targetShort or "")
    if IsInGroup and IsInGroup() then
        self:SendAddonMsg(payload, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    end
    if IsInGuild and IsInGuild() then
        self:SendAddonMsg(payload, "GUILD")
    end
    if db.settings.channelSync and type(GetChannelName) == "function" then
        local ok, chId = pcall(GetChannelName, self.CHANNEL_NAME)
        if ok and chId and chId > 0 then
            self:SendAddonMsg(payload, "CHANNEL", chId)
        end
    end
end

function S:HandleAddonMessage(prefix, message, channel, sender)
    if prefix ~= self.PREFIX or type(message) ~= "string" then return end
    local _, myName = GetPlayerKey()
    if StripRealm(sender or "") == myName then return end

    local kind, a, b, c, d, e, f, g = strsplit("|", message)
    if kind == "STAT" then
        local faction = a
        local dispName = b
        local realm = c or "Forever"
        if (faction == "Horde" or faction == "Alliance") and dispName and dispName ~= "" then
            local key = dispName .. "-" .. realm
            local entry = self:GetOrCreateLeaderEntry(faction, key, dispName, realm)
            entry.hosted = math.max(tonumber(entry.hosted) or 0, tonumber(d) or 0)
            entry.invitesSent = math.max(tonumber(entry.invitesSent) or 0, tonumber(e) or 0)
            entry.redirects = math.max(tonumber(entry.redirects) or 0, tonumber(f) or 0)
            entry.buffRefreshes = math.max(tonumber(entry.buffRefreshes) or 0, tonumber(g) or 0)
            entry.lastSeen = time()
            if self.mainFrame and self.mainFrame:IsShown() then
                self:RefreshMainUI()
            end
        end
    elseif kind == "CLAIM" and a and a ~= "" then
        self.claimedRequests[string.lower(a)] = time() + self.CLAIM_WINDOW
    elseif kind == "SUGGEST" and a and a ~= "" then
        local targetFull = a
        local targetShort = (b and b ~= "") and b or StripRealm(targetFull)
        local suggesterShort = StripRealm(sender or "Party member")
        if UnitIsGroupLeader and UnitIsGroupLeader("player") and self:HasPartyRoom() and not self:IsAutoPaused() then
            if self:IsHostActive() then
                self:InvitePlayerForSnuggies(targetFull, targetShort)
            else
                self:ShowToast(
                    "|cff00ff00Snuggies Invite Suggested!|r",
                    suggesterShort .. " suggested inviting " .. targetShort .. " for Snuggies!",
                    "Invite " .. string.sub(targetShort, 1, 16),
                    function()
                        S:InvitePlayerForSnuggies(targetFull, targetShort, true)
                    end,
                    "Dismiss",
                    function() end
                )
            end
        end
    elseif kind == "PING" then
        self:BroadcastSelfStats(sender)
    end
end

function S:GetSortedLeaders(scope)
    local db = self:EnsureDB()
    local list = {}
    local function addBucket(bucket, fac)
        for _, entry in pairs(bucket) do
            if type(entry) == "table" then
                local score = (tonumber(entry.hosted) or 0) + (tonumber(entry.invitesSent) or 0)
                table.insert(list, {
                    name = entry.name or StripRealm(entry.key or "?"),
                    realm = entry.realm or "Forever",
                    faction = fac,
                    hosted = tonumber(entry.hosted) or 0,
                    invitesSent = tonumber(entry.invitesSent) or 0,
                    redirects = tonumber(entry.redirects) or 0,
                    buffRefreshes = tonumber(entry.buffRefreshes) or 0,
                    score = score,
                    lastSeen = tonumber(entry.lastSeen) or 0,
                })
            end
        end
    end

    if scope == "Horde" then
        addBucket(db.leaderboard.Horde, "Horde")
    elseif scope == "Alliance" then
        addBucket(db.leaderboard.Alliance, "Alliance")
    else
        addBucket(db.leaderboard.Horde, "Horde")
        addBucket(db.leaderboard.Alliance, "Alliance")
    end

    table.sort(list, function(x, y)
        if x.score ~= y.score then return x.score > y.score end
        if x.hosted ~= y.hosted then return x.hosted > y.hosted end
        return tostring(x.name) < tostring(y.name)
    end)
    return list
end

-- ============================================================
-- Humorous Toast Frame (Hardware-Click Compliant /s & Actions)
-- ============================================================

function S:EnsureToastFrame()
    if self.toastFrame then return self.toastFrame end
    local db = self:EnsureDB()
    local f = CreateFrame("Frame", "SnuggiesToastFrame", UIParent, "BackdropTemplate")
    f:SetSize(380, 108)
    f:SetPoint(db.toastPos.point or "TOP", UIParent, db.toastPos.point or "TOP", db.toastPos.x or 0, db.toastPos.y or -135)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        local p, _, _, x, y = selfFrame:GetPoint(1)
        db.toastPos.point = p or "TOP"
        db.toastPos.x = math.floor((x or 0) + 0.5)
        db.toastPos.y = math.floor((y or -135) + 0.5)
    end)

    self:ApplyBackdrop(f, "window")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -10)
    title:SetJustifyH("LEFT")
    title:SetText("|cfff5a623Snuggies Camp Alert|r")
    f.titleText = title

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -28)
    body:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -28)
    body:SetHeight(38)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetWordWrap(true)
    f.bodyText = body

    local primaryBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    primaryBtn:SetSize(210, 24)
    primaryBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 12)
    f.primaryBtn = primaryBtn

    -- SecureActionButtonTemplate for open-world /say (100% Blizzard hardware-event compliant, zero ADDON_ACTION_BLOCKED)
    -- Register both AnyDown & AnyUp + useOnKeyDown=false and NEVER call SetScript("OnClick", ...) on this button.
    -- FU-062: Keep the toast open after clicking /s so the player can re-click if no one invites right away;
    -- show non-intrusive "(Sent #N)" feedback on release via HookScript("PostClick") without hiding the frame.
    local securePrimaryBtn = CreateFrame("Button", "SnuggiesToastSecureBtn", f, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    securePrimaryBtn:SetSize(210, 24)
    securePrimaryBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 12)
    securePrimaryBtn:RegisterForClicks("AnyDown", "AnyUp")
    securePrimaryBtn:SetAttribute("useOnKeyDown", false)
    securePrimaryBtn:SetAttribute("type", "macro")
    securePrimaryBtn:SetAttribute("type1", "macro")
    securePrimaryBtn:HookScript("PostClick", function(_, _, down)
        if not down and f and f.titleText then
            f._sayClicks = (f._sayClicks or 0) + 1
            local baseTitle = f._baseTitle or "|cfff5a623Snuggies Alert|r"
            f.titleText:SetText(baseTitle .. " |cff10b981(Sent #" .. f._sayClicks .. ")|r")
        end
    end)
    securePrimaryBtn:Hide()
    f.securePrimaryBtn = securePrimaryBtn

    local secondaryBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    secondaryBtn:SetSize(124, 24)
    secondaryBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
    f.secondaryBtn = secondaryBtn

    f:Hide()
    self.toastFrame = f
    return f
end

function S:HideToastIfKind(kind)
    if self.toastFrame and self.toastFrame.IsShown and self.toastFrame:IsShown() then
        if (not kind) or (self._toastKind == kind) then
            if not (InCombatLockdown and InCombatLockdown()) then
                self.toastFrame:Hide()
            end
        end
    end
end

function S:ShowToast(titleText, bodyText, primaryLabel, primaryAction, secondaryLabel, secondaryFn)
    if InCombatLockdown and InCombatLockdown() then return end
    local f = self:EnsureToastFrame()
    self:ApplyBackdrop(f, "window")
    f._baseTitle = titleText or "|cfff5a623Snuggies Alert|r"
    f._sayClicks = 0
    f.titleText:SetText(f._baseTitle)
    f.bodyText:SetText(bodyText or "")

    if type(primaryAction) == "string" and primaryAction ~= "" then
        f.primaryBtn:Hide()
        f.securePrimaryBtn:SetText(primaryLabel or "OK")
        f.securePrimaryBtn:SetAttribute("useOnKeyDown", false)
        f.securePrimaryBtn:SetAttribute("type", "macro")
        f.securePrimaryBtn:SetAttribute("type1", "macro")
        f.securePrimaryBtn:SetAttribute("macrotext", primaryAction)
        f.securePrimaryBtn:SetAttribute("macrotext1", primaryAction)
        f.securePrimaryBtn:Show()
    else
        f.securePrimaryBtn:Hide()
        f.primaryBtn:SetText(primaryLabel or "OK")
        f.primaryBtn:SetScript("OnClick", function()
            if not (InCombatLockdown and InCombatLockdown()) then
                f:Hide()
            end
            if type(primaryAction) == "function" then
                pcall(primaryAction)
            end
        end)
        f.primaryBtn:Show()
    end

    f.secondaryBtn:SetText(secondaryLabel or "Snooze 15m")
    f.secondaryBtn:SetScript("OnClick", function()
        if not (InCombatLockdown and InCombatLockdown()) then
            f:Hide()
        end
        if type(secondaryFn) == "function" then
            pcall(secondaryFn)
        else
            S.snoozeUntil = time() + 900
            S:Print("Snuggies alerts snoozed for 15 minutes.")
        end
    end)

    f:Show()
end

function S:ShowRefreshToast(forceDemo, remainingSecs)
    local db = self:EnsureDB()
    if not forceDemo then
        if not db.settings.refreshToasts then return end
        if time() < (self.snoozeUntil or 0) then return end
        if (time() - (self.lastToastAt or 0)) < self.TOAST_COOLDOWN then return end
        if self:IsAutoPaused() then return end
    end
    self.lastToastAt = time()
    self._toastKind = "refresh"
    local line = HUMOROUS_TOASTS[math.random(1, #HUMOROUS_TOASTS)]
    if type(remainingSecs) == "number" and remainingSecs > 0 then
        local minsLeft = math.max(1, math.ceil(remainingSecs / 60))
        line = string.format("Only %dm left on your 3/3 Well-Rested buff (no Bonus XP)! %s", minsLeft, line)
    end
    self:ShowToast(
        "|cfff5a623Snuggies Refresh Check!|r",
        line,
        "Ask for Snuggies (/s)",
        "/say Looking for a snuggies invite!",
        "Snooze 15m",
        function()
            S.snoozeUntil = time() + 900
            S:Print("Snuggies refresh toasts snoozed for 15 minutes.")
        end
    )
end

function S:ShowHostInviteToast(forceShow)
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    if not self:HasOpenPartySlot() then return end
    if not forceShow then
        if not db.settings.refreshToasts then return end
        if time() < (self.snoozeUntil or 0) then return end
        if (time() - (self.lastToastAt or 0)) < self.TOAST_COOLDOWN then return end
        if self:IsAutoPaused() then return end
    else
        -- Even when forced by placing a Cozy Sleeping Bag, respect combat/instance/LFG safety
        local paused = self:IsAutoPaused()
        if paused then return end
    end

    self.lastToastAt = time()
    self._toastKind = "host"
    local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    local partySize = (count == 0) and 1 or count
    local bodyMsg = db.settings.hostEnabled
        and "Your Cozy Sleeping Bag is down & Host Mode is ON! Shout in /s to invite nearby campers for Snuggies."
        or "Your Cozy Sleeping Bag is down! Shout in /s to invite nearby campers, or click Host Mode ON."

    self:ShowToast(
        "|cff00ff00Cozy Sleeping Bag Down! (" .. partySize .. "/5)|r",
        bodyMsg,
        "Invite for Snuggies (/s)",
        "/say Join me for some snuggies!!!",
        db.settings.hostEnabled and "Dismiss" or "Host Mode ON",
        function()
            if not db.settings.hostEnabled then
                S:ToggleHostMode(true)
            end
        end
    )
end

function S:OnSleepingBagPlaced()
    local now = time()
    if (now - (self._lastBagPlacedAt or 0)) < 10 then
        return
    end
    self._lastBagPlacedAt = now

    local db = self:EnsureDB()
    if db.settings.autoArmOnBagCast then
        self:ArmBagDown(5)
        return
    end

    self.bagDownUntil = now + (5 * 60)
    if self:HasOpenPartySlot() then
        self:ShowHostInviteToast(true)
    elseif IsInGroup and IsInGroup() and self:HasPartyRoom() then
        self:Print("Cozy Sleeping Bag down! You're not party leader, so Snuggies will offer 1-click Suggest Invite for nearby campers.")
    end
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

-- Open-world Blizzard API blocks addon SendChatMessage(..., "SAY") outside instances;
-- route /snuggies ask safely to the 1-click SecureActionButtonTemplate toast when outdoors.
function S:SayLookingForSnuggies()
    local inInst = false
    if IsInInstance then
        local ok, res = pcall(IsInInstance)
        if ok and res then inInst = true end
    end
    if inInst and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, "Looking for a snuggies invite!", "SAY")
        return
    end
    self:ShowRefreshToast(true)
    self:Print("Click |cfff5a623'Ask for Snuggies (/s)'|r on the toast (or use a native macro: |cff00ff00/s Looking for a snuggies invite!|r).")
end

-- ============================================================
-- Chat Matching (FU-061 Robust Natural-Language Classifier),
-- Host Auto-Invite & Multi-Host Deduplication
-- ============================================================

local HOST_EXCLUSION_PHRASES = {
    "join me",
    "ask for snuggies",
    "bag down",
    "bag is down",
    "dropped a bag",
    "dropped my bag",
    "putting bag",
    "put bag down",
    "putting down a bag",
    "dropping bag",
    "dropping a bag",
    "drop my bag",
    "i have a bag",
    "i have bag",
    "we have a bag",
    "free snuggies",
    "giving snuggies",
    "whisper for",
    "pst for",
    "whisper me",
    "pst me",
    "inviting for",
}

local HOST_EXCLUSION_WORDS = {
    "hosting",
}

local TRADE_LFG_EXCLUSION_WORDS = {
    "wtb", "wts", "wtt", "selling", "buying", "lfm",
    "rfc", "wc", "dm", "vc", "sfk", "bfd", "gnomer", "sm",
    "rfk", "rfd", "ulda", "zf", "mara", "brd", "lbrs", "ubrs",
    "strat", "scholo", "mc", "ony", "bwl", "zg", "aq20", "aq40", "naxx",
}

local TRADE_LFG_EXCLUSION_PHRASES = {
    "lf tank", "lf heal", "lf healer", "lf heals", "lf dps",
    "need tank", "need heal", "need healer", "need dps",
}

local EXIT_EXCLUSION_WORDS = {
    "thanks", "thx", "ty", "tyvm", "leaving", "nvm", "full",
}

local EXIT_EXCLUSION_PHRASES = {
    "thank you", "already got", "already have", "have 3 3", "got 3 3",
    "no thanks", "all set", "good now",
}

-- Tier 1: Direct Snuggies / Cuddle / Cozy-Nap keywords
local TIER1_STEMS = {
    "snuggies", "snuggie", "snuggy", "snuggs",
    "snuggle", "snuggles", "snuggling", "snuggly",
    "cuddle", "cuddles", "cuddling", "cuddly",
    "spooning", "naptime", "slumber",
}

-- Collapsed-repeat stems (catches "cuuuddles", "snugggiesss", "snugggle")
local TIER1_DEDUP_STEMS = {
    "snugie", "snugy", "snugl", "cudl",
}

local TIER1_WORDS = {
    "snug", "snugs", "spoon", "spoons", "blanket", "blankets",
}

local TIER1_PHRASES = {
    "nap time",
}

-- Tier 2: Sleeping Bag / Camp / Tent / Rested XP Buff topics
local TIER2_PHRASES = {
    "sleeping bag", "sleep bag", "cozy bag", "cozy fire",
    "bag buff", "bag inv", "bag invite", "bag group", "bag party", "bag refresh",
    "camp buff", "camp inv", "camp invite", "camp fire",
    "tent buff", "tent inv", "tent invite",
    "xp buff", "exp buff",
    "well rested", "rested buff", "rested xp", "rested exp",
    "buff inv", "buff invite", "buff group", "buff party", "buff refresh",
    "sleeping buff",
}

local TIER2_WORDS = {
    "sleepingbag", "cozy", "campfire", "tent", "rested", "wellrested",
    "stack", "stacks", "refresh",
}

local REQUEST_INTENT_WORDS = {
    "inv", "invite", "invites", "join", "group", "grp", "party", "pt",
    "lf", "lfg", "need", "want", "anyone", "anybody", "any",
    "share", "sharing", "room", "spot", "spots", "slot", "slots",
    "pls", "plz", "please", "mind", "squeeze", "refresh",
}

local REQUEST_INTENT_PHRASES = {
    "can i", "could i", "may i", "hook me up",
    "hop in", "get in", "pop in", "tag along",
    "buff me", "let me in", "got room", "have room", "open spot", "any room", "any spot",
}

local CASUAL_COMMENT_WORDS = {
    "nice", "cool", "awesome", "neat", "love", "pretty", "sick",
}

local WHISPER_SHORT_WORDS = {
    "inv", "invite", "bag", "buff", "cuddle", "cuddles", "snug", "snuggies",
    "snuggle", "tent", "camp", "rested", "cozy", "xp", "refresh", "join", "spot", "room",
}

local function NormalizeChatText(msg)
    local rawLow = string.lower(Trim(msg or ""))
    local hasQuestion = rawLow:find("?", 1, true) ~= nil
    local hasThreeOfThree = rawLow:find("3/3", 1, true) ~= nil
    local norm = rawLow:gsub("[%p]+", " ")
    norm = Trim(norm:gsub("%s+", " "))
    local padded = " " .. norm .. " "
    local dedup = norm:gsub("(%a)%1+", "%1")
    local wordCount = 0
    for _ in norm:gmatch("%S+") do
        wordCount = wordCount + 1
    end
    return norm, padded, dedup, wordCount, hasQuestion, hasThreeOfThree
end

local function HasWord(padded, word)
    return padded:find(" " .. word .. " ", 1, true) ~= nil
end

local function HasPhrase(padded, phrase)
    return padded:find(" " .. phrase .. " ", 1, true) ~= nil
end

local function HasExactSnuggiesWord(norm, padded, dedup)
    if norm:find("snuggie", 1, true) or norm:find("snuggy", 1, true) or norm:find("snuggs", 1, true) then
        return true
    end
    if dedup:find("snugie", 1, true) or dedup:find("snugy", 1, true) then
        return true
    end
    if HasWord(padded, "snug") or HasWord(padded, "snugs") then
        return true
    end
    return false
end

function S:ClassifySnuggiesChat(msg, event)
    if type(msg) ~= "string" then
        return "IGNORE", "none", "empty"
    end
    local norm, padded, dedup, wordCount, hasQuestion, hasThreeOfThree = NormalizeChatText(msg)
    if norm == "" then
        return "IGNORE", "none", "empty"
    end

    -- 1. False-positive exclusions (Host chatter, Trade/Dungeon LFG, Exits/Thanks)
    if hasThreeOfThree then
        return "IGNORE", "excluded", "exit(3/3)"
    end
    for _, ph in ipairs(HOST_EXCLUSION_PHRASES) do
        if HasPhrase(padded, ph) then
            return "IGNORE", "excluded", "host(" .. ph .. ")"
        end
    end
    for _, w in ipairs(HOST_EXCLUSION_WORDS) do
        if HasWord(padded, w) then
            return "IGNORE", "excluded", "host(" .. w .. ")"
        end
    end
    for _, ph in ipairs(TRADE_LFG_EXCLUSION_PHRASES) do
        if HasPhrase(padded, ph) then
            return "IGNORE", "excluded", "lfg(" .. ph .. ")"
        end
    end
    for _, w in ipairs(TRADE_LFG_EXCLUSION_WORDS) do
        if HasWord(padded, w) then
            return "IGNORE", "excluded", "lfg/trade(" .. w .. ")"
        end
    end
    for _, ph in ipairs(EXIT_EXCLUSION_PHRASES) do
        if HasPhrase(padded, ph) then
            return "IGNORE", "excluded", "exit(" .. ph .. ")"
        end
    end
    for _, w in ipairs(EXIT_EXCLUSION_WORDS) do
        if HasWord(padded, w) then
            return "IGNORE", "excluded", "exit(" .. w .. ")"
        end
    end

    local db = self:EnsureDB()
    local inviteAll = (db.settings.autoInviteAllRequests ~= false)
    local exactSnuggies = HasExactSnuggiesWord(norm, padded, dedup)

    local function resolveAction(tier, reason)
        if inviteAll or exactSnuggies then
            return "INVITE", tier, reason
        end
        if db.settings.redirectDerivatives then
            return "REDIRECT", tier, reason .. " (strict-snuggies redirect)"
        end
        return "IGNORE", tier, reason .. " (strict-snuggies ignored)"
    end

    -- 2. Tier 1: Direct Snuggies / Cuddle / Cozy-Nap keywords
    for _, ph in ipairs(TIER1_PHRASES) do
        if HasPhrase(padded, ph) then
            return resolveAction("tier1", "tier1:" .. ph)
        end
    end
    for _, stem in ipairs(TIER1_STEMS) do
        if norm:find(stem, 1, true) then
            return resolveAction("tier1", "tier1:" .. stem)
        end
    end
    for _, w in ipairs(TIER1_WORDS) do
        if HasWord(padded, w) then
            return resolveAction("tier1", "tier1:" .. w)
        end
    end
    for _, dstem in ipairs(TIER1_DEDUP_STEMS) do
        if dedup:find(dstem, 1, true) then
            return resolveAction("tier1", "tier1:" .. dstem)
        end
    end

    -- 3. Tier 2: Sleeping Bag / Camp / Tent / Rested XP Buff topics
    local matchedTopic = nil
    for _, ph in ipairs(TIER2_PHRASES) do
        if HasPhrase(padded, ph) then
            matchedTopic = ph
            break
        end
    end
    if not matchedTopic then
        for _, w in ipairs(TIER2_WORDS) do
            if HasWord(padded, w) then
                matchedTopic = w
                break
            end
        end
    end

    if matchedTopic then
        local matchedIntent = nil
        if hasQuestion then
            matchedIntent = "?"
        end
        if not matchedIntent then
            for _, ph in ipairs(REQUEST_INTENT_PHRASES) do
                if HasPhrase(padded, ph) then
                    matchedIntent = ph
                    break
                end
            end
        end
        if not matchedIntent then
            for _, w in ipairs(REQUEST_INTENT_WORDS) do
                if HasWord(padded, w) then
                    matchedIntent = w
                    break
                end
            end
        end
        if matchedIntent then
            return resolveAction("tier2", "tier2:" .. matchedTopic .. "+" .. matchedIntent)
        end
        -- Standalone short request (<= 4 words), skipping casual observations like "nice tent"
        if wordCount <= 4 then
            local isCasual = false
            for _, cw in ipairs(CASUAL_COMMENT_WORDS) do
                if HasWord(padded, cw) then
                    isCasual = true
                    break
                end
            end
            if not isCasual then
                return resolveAction("tier2", "tier2:" .. matchedTopic .. "+short")
            end
        end
    end

    -- 4. Whisper-only short asks (e.g. "inv", "inv pls", "bag?", "buff?")
    if event == "CHAT_MSG_WHISPER" and wordCount <= 4 then
        for _, w in ipairs(WHISPER_SHORT_WORDS) do
            if HasWord(padded, w) then
                return resolveAction("whisper", "whisper:" .. w)
            end
        end
    end

    return "IGNORE", "none", "no-match"
end

function S:InvitePlayerForSnuggies(senderFull, senderShort, manualClick)
    if not manualClick and not self:IsHostActive() then return end
    if manualClick then
        if self:IsAutoPaused() or not self:HasOpenPartySlot() then return end
    end
    local claimExp = self.claimedRequests[string.lower(senderShort)] or 0
    if not manualClick and time() < claimExp then
        return
    end

    self.claimedRequests[string.lower(senderShort)] = time() + self.CLAIM_WINDOW
    self.recentInvited[string.lower(senderShort)] = time()
    self:BroadcastClaim(senderShort)

    -- 1. Invite to party
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        pcall(C_PartyInfo.InviteUnit, senderFull)
    elseif type(InviteUnit) == "function" then
        pcall(InviteUnit, senderFull)
    end

    -- 2. Immediate TOS-compliant Whisper reply (works automatically in open world)
    if type(SendChatMessage) == "function" then
        pcall(SendChatMessage, "Join me for some snuggies!!!", "WHISPER", nil, senderFull)
    end

    self:RecordStat("invite", 1)
    self:Print("Invited |cff00ff00" .. senderShort .. "|r for Snuggies! (Whispered welcome)")

    -- 3. Optional 1-click /s shout button so host can say it in /s cleanly via hardware click
    local db = self:EnsureDB()
    if db.settings.hostSayButtonToast then
        self._toastKind = "host"
        self:ShowToast(
            "|cff00ff00Snuggies Invite Sent!|r",
            "Invited " .. senderShort .. " and whispered welcome. Click below to shout it in /s too!",
            "Say 'Join me for some snuggies!!!'",
            "/say Join me for some snuggies!!!",
            "Dismiss",
            function() end
        )
    end
end

function S:SuggestInviteToLeader(targetFull, targetShort)
    if not (IsInGroup and IsInGroup()) then return end
    local payload = "SUGGEST|" .. tostring(targetFull or targetShort or "") .. "|" .. tostring(targetShort or "")
    self:SendAddonMsg(payload, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")

    local leaderFull, leaderShort = self:GetPartyLeaderName()
    if type(SendChatMessage) == "function" then
        pcall(SendChatMessage, "Snuggies: Suggesting invite for " .. tostring(targetShort) .. " (asking for snuggies)!", "PARTY")
        if leaderFull and leaderFull ~= "" then
            pcall(SendChatMessage, "Snuggies: Please invite " .. tostring(targetShort) .. " for snuggies!", "WHISPER", nil, leaderFull)
        end
    end
    self:Print("Suggested |cff00ff00" .. tostring(targetShort) .. "|r to " .. tostring(leaderShort or "party leader") .. " for Snuggies!")
end

function S:HandleChatMessage(event, msg, sender)
    if type(msg) ~= "string" or type(sender) ~= "string" or sender == "" then return end
    local _, myName = GetPlayerKey()
    local senderShort = StripRealm(sender)
    if string.lower(senderShort) == string.lower(myName or "") then return end
    if UnitInParty and UnitInParty(senderShort) then return end

    local lowSender = string.lower(senderShort)
    local action, tier, reason = self:ClassifySnuggiesChat(msg, event)
    if action == "IGNORE" then return end

    -- If Host Mode is ON and active, handle full auto-invite & optional strict redirect
    if self:IsHostActive() then
        if action == "INVITE" then
            -- Avoid re-inviting the same player within 20 seconds
            if (time() - (self.recentInvited[lowSender] or 0)) < 20 then return end
            local jitter = 0.25 + (math.random() * 0.85)
            if C_Timer and C_Timer.After then
                C_Timer.After(jitter, function()
                    S:InvitePlayerForSnuggies(sender, senderShort)
                end)
            else
                self:InvitePlayerForSnuggies(sender, senderShort)
            end
        elseif action == "REDIRECT" then
            local db = self:EnsureDB()
            if not db.settings.redirectDerivatives then return end
            local lastRedir = self.redirectCooldowns[lowSender] or 0
            if (time() - lastRedir) < self.REDIRECT_COOLDOWN then return end
            local claimExp = self.claimedRequests[lowSender] or 0
            if time() < claimExp then return end

            self.redirectCooldowns[lowSender] = time()
            self.claimedRequests[lowSender] = time() + self.CLAIM_WINDOW
            self:BroadcastClaim(senderShort)

            if type(SendChatMessage) == "function" then
                pcall(SendChatMessage, "Ask for snuggies if you want an invite! ;)", "WHISPER", nil, sender)
            end
            self:RecordStat("redirect", 1)
            self:Print("Playfully nudged |cffffd100" .. senderShort .. "|r to ask for Snuggies! (" .. tostring(reason) .. ")")

            if db.settings.hostSayButtonToast then
                self._toastKind = "host"
                self:ShowToast(
                    "|cfff5a623Sleeping Bag Request Spotted|r",
                    senderShort .. " asked for a camp/bag invite without saying 'snuggies'! Whisper sent -- click below to reply in /s too.",
                    "Say 'Ask for snuggies...'",
                    "/say Ask for snuggies if you want an invite!",
                    "Dismiss",
                    function() end
                )
            end
        end
        return
    end

    -- In a party at a camp/sleeping bag with open spots: switch to manual Invite (Leader) or Suggest Invite (Non-Leader)
    if (action == "INVITE" or action == "REDIRECT") and IsInGroup and IsInGroup() and self:HasPartyRoom() and not self:IsAutoPaused() then
        local hasFire, stacks, _, inBag = self:ScanUnitBuffs("player")
        if not (hasFire or inBag or stacks > 0 or time() <= (self.bagDownUntil or 0)) then return end
        if (time() - (self.recentInvited[lowSender] or 0)) < 20 then return end
        self.recentInvited[lowSender] = time()

        if UnitIsGroupLeader and UnitIsGroupLeader("player") then
            self:ShowToast(
                "|cff00ff00Snuggies Seeker Nearby!|r",
                senderShort .. " is asking for Snuggies/camp buff! Click below to invite them to your camp.",
                "Invite " .. string.sub(senderShort, 1, 16),
                function()
                    S:InvitePlayerForSnuggies(sender, senderShort, true)
                end,
                "Dismiss",
                function() end
            )
        else
            local _, leaderShort = self:GetPartyLeaderName()
            self:ShowToast(
                "|cfff5a623Suggest Snuggies Invite|r",
                senderShort .. " asked for Snuggies/camp buff! Suggest inviting them to " .. tostring(leaderShort or "your party leader") .. "?",
                "Suggest " .. string.sub(senderShort, 1, 15),
                function()
                    S:SuggestInviteToLeader(sender, senderShort)
                end,
                "Dismiss",
                function() end
            )
        end
    end
end

-- ============================================================
-- Campfire, Buff Refresh & 3/3 Stack Turnover Monitoring
-- ============================================================

function S:EvaluatePlayerBuffs()
    local db = self:EnsureDB()
    local hasCampfire, stacks, rem, inBag, hasBonusXP = self:ScanUnitBuffs("player")

    -- Track buff refresh gains
    if stacks > (self.lastStackCount or 0) then
        self:RecordStat("refresh", 1)
    end
    self.lastStackCount = stacks

    local warnSecs = (tonumber(db.settings.refreshWarnMins) or 60) * 60
    -- No refresh needed if:
    --   (1) 3/3 stacks AND Bonus XP buff is active, OR
    --   (2) 3/3 stacks AND >= 60 minutes (warnSecs) remaining (or permanent/0 duration).
    -- If Bonus XP buff is NOT present and 3-stack buff has < 60 minutes left, allow refresh toast!
    local needsRefreshByDuration = (stacks >= 3) and (not hasBonusXP) and (rem > 0 and rem < warnSecs)
    local isFullyCovered = (stacks >= 3) and (not needsRefreshByDuration)

    -- Auto-dismiss Host Invite toast if party is now full (5/5) or player is no longer eligible to invite
    if not self:HasOpenPartySlot() then
        self:HideToastIfKind("host")
    end

    if isFullyCovered then
        self:HideToastIfKind("refresh")
        if db.settings.turnoverToast and not self.turnoverNotified and IsInGroup and IsInGroup() and not (UnitIsGroupLeader and UnitIsGroupLeader("player")) and not self:IsAutoPaused() then
            self.turnoverNotified = true
            self._toastKind = "turnover"
            self:ShowToast(
                "|cff10b9813/3 Snuggies Stacks Reached!|r",
                "You're maximally cozy (3/3 stacks)! Ready to free up a camp spot for the next adventurer?",
                "Leave Party",
                function()
                    if C_PartyInfo and C_PartyInfo.LeaveParty then
                        pcall(C_PartyInfo.LeaveParty)
                    elseif type(LeaveParty) == "function" then
                        pcall(LeaveParty)
                    end
                end,
                "Stay Cozy",
                function() end
            )
        end
        return
    else
        self.turnoverNotified = false
    end

    -- Entering a Cozy Sleeping Bag (solo or in group) means you're already refreshing -> dismiss Ask/Refresh toast
    if inBag then
        self:HideToastIfKind("refresh")
    end

    -- In a group and already in a sleeping bag / campfire:
    --   * Group leader with open spots -> Host Invite toast
    --   * Non-leader inside sleeping bag -> stay quiet (already refreshing)
    --   * Non-leader NOT inside sleeping bag with expiring 3/3 stacks -> fall through to refresh toast!
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
    if inParty and (inBag or hasCampfire) then
        if UnitIsGroupLeader and UnitIsGroupLeader("player") and self:HasPartyRoom() and not self:IsAutoPaused() then
            self:ShowHostInviteToast(false)
            return
        end
        if inBag or not needsRefreshByDuration then
            return
        end
    end

    -- Expiring 3/3 Well-Rested buff (< refreshWarnMins, default 60m) with NO Bonus XP buff:
    -- Warn reliably anywhere out of combat/instances (even if not right next to a Cozy Fire or if Host Mode is ON),
    -- unless actively sitting inside a sleeping bag or own bag was just dropped.
    if needsRefreshByDuration and not inBag and time() > (self.bagDownUntil or 0) then
        self:ShowRefreshToast(false, rem)
        return
    end

    -- Solo / not yet in a bag group: campfire/tent detected + missing or partial (< 3) stacks
    if hasCampfire and (stacks < 3) and not inBag and not self:IsHostActive() then
        self:ShowRefreshToast(false)
    end
end

function S:ArmBagDown(mins)
    mins = tonumber(mins) or 5
    local db = self:EnsureDB()
    db.settings.hostEnabled = true
    self.bagDownUntil = time() + (mins * 60)
    self:Print("|cff00ff00Snuggies Host Mode ARMED|r for " .. mins .. " minutes! Responding to nearby snuggies requests.")
    if self:HasOpenPartySlot() then
        self:ShowHostInviteToast(true)
    elseif IsInGroup and IsInGroup() and self:HasPartyRoom() then
        self:Print("You're in a group as a non-leader — Snuggies will offer 1-click Suggest Invite when nearby players ask for snuggies.")
    end
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

function S:ToggleHostMode(explicitState)
    local db = self:EnsureDB()
    if explicitState == true then
        db.settings.hostEnabled = true
    elseif explicitState == false then
        db.settings.hostEnabled = false
        self.bagDownUntil = 0
    else
        db.settings.hostEnabled = not db.settings.hostEnabled
        if not db.settings.hostEnabled then
            self.bagDownUntil = 0
        end
    end

    local status = db.settings.hostEnabled and "|cff00ff00ON|r" or "|cffff5555OFF|r"
    self:Print("Snuggies Auto-Invite Host Mode: " .. status)
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

-- ============================================================
-- Main UI: Horde & Alliance Leaderboard + Pure-Lua Stats Graph
-- ============================================================

function S:CreateMainFrame()
    if self.mainFrame then return self.mainFrame end
    local db = self:EnsureDB()

    local f = CreateFrame("Frame", "SnuggiesMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(640, 470)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    self:ApplyBackdrop(f, "window")

    -- Header Bar
    local hbg = f:CreateTexture(nil, "ARTWORK")
    hbg:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -6)
    hbg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    hbg:SetHeight(44)
    f.headerBg = hbg

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetText("Snuggies — WoW: Forever Campfire & Leaderboard Hub")
    f.titleText = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -34)
    sub:SetText("100% Free & Blizzard TOS-Compliant | v" .. self.VERSION)
    f.subText = sub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- Status Strip
    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -56)
    statusText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -56)
    statusText:SetJustifyH("LEFT")
    f.statusText = statusText

    -- Quick Action Buttons Row
    local btnDefs = {
        { label = "Toggle Host",  w = 104, fn = function() S:ToggleHostMode() end },
        { label = "Bag Down 5m",  w = 104, fn = function() S:ArmBagDown(5) end },
        { label = "Ask (/s)",     w = 88,  secureMacro = "/say Looking for a snuggies invite!" },
        { label = "Test Toast",   w = 94,  fn = function() S:ShowRefreshToast(true) end },
        { label = "Sync Peers",   w = 94,  fn = function()
            S:BroadcastSelfStats()
            if IsInGroup and IsInGroup() then
                S:SendAddonMsg("PING", (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
            end
            if IsInGuild and IsInGuild() then
                S:SendAddonMsg("PING", "GUILD")
            end
            if db.settings.channelSync and type(GetChannelName) == "function" then
                local ok, chId = pcall(GetChannelName, S.CHANNEL_NAME)
                if ok and chId and chId > 0 then
                    S:SendAddonMsg("PING", "CHANNEL", chId)
                end
            end
            S:Print("Broadcasted Snuggies leaderboard sync to peers.")
        end },
        { label = "Theme",        w = 82,  fn = function()
            if S.wowEngineNS and S.wowEngineNS.Theme and S.wowEngineNS.Theme.Toggle then
                pcall(S.wowEngineNS.Theme.Toggle, S.wowEngineNS.Theme)
            else
                db.settings.theme = (db.settings.theme == "wow") and "default" or "wow"
                S:RefreshAllThemes()
            end
        end },
    }
    local bx = 16
    for _, bd in ipairs(btnDefs) do
        local b
        if bd.secureMacro then
            b = CreateFrame("Button", "SnuggiesHubAskSecureBtn", f, "SecureActionButtonTemplate, UIPanelButtonTemplate")
            b:RegisterForClicks("AnyDown", "AnyUp")
            b:SetAttribute("useOnKeyDown", false)
            b:SetAttribute("type", "macro")
            b:SetAttribute("type1", "macro")
            b:SetAttribute("macrotext", bd.secureMacro)
            b:SetAttribute("macrotext1", bd.secureMacro)
        else
            b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetScript("OnClick", bd.fn)
        end
        b:SetSize(bd.w, 22)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", bx, -74)
        b:SetText(bd.label)
        bx = bx + bd.w + 6
    end

    -- Tabs Row
    local tabNames = {
        { key = "Horde",    label = "Horde Leaders" },
        { key = "Alliance", label = "Alliance Leaders" },
        { key = "Combined", label = "Combined" },
        { key = "Graph",    label = "Stats Graph" },
        { key = "Settings", label = "Settings & Macros" },
    }
    f.tabButtons = {}
    local tx = 16
    for _, td in ipairs(tabNames) do
        local tb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tb:SetSize(118, 24)
        tb:SetPoint("TOPLEFT", f, "TOPLEFT", tx, -104)
        tb:SetText(td.label)
        tb:SetScript("OnClick", function()
            S.activeTab = td.key
            S:RefreshMainUI()
        end)
        f.tabButtons[td.key] = tb
        tx = tx + 122
    end

    -- Content Panel
    local contentBg = CreateFrame("Frame", nil, f, "BackdropTemplate")
    contentBg:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -134)
    contentBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 16)
    self:ApplyBackdrop(contentBg, "panel")
    f.contentBg = contentBg

    -- Leaderboard Container (10 rows)
    local lbPanel = CreateFrame("Frame", nil, contentBg)
    lbPanel:SetAllPoints(contentBg)
    f.lbPanel = lbPanel

    local lbHeader = lbPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbHeader:SetPoint("TOPLEFT", lbPanel, "TOPLEFT", 14, -12)
    lbHeader:SetText("#    Player                           Faction     Rank                        Hosted   Invites   Nudges")
    lbPanel.header = lbHeader

    lbPanel.rows = {}
    for i = 1, 10 do
        local row = CreateFrame("Frame", nil, lbPanel)
        row:SetSize(580, 24)
        row:SetPoint("TOPLEFT", lbPanel, "TOPLEFT", 12, -32 - ((i - 1) * 26))
        local rbg = row:CreateTexture(nil, "BACKGROUND")
        rbg:SetAllPoints(row)
        row.bg = rbg

        local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", row, "LEFT", 6, 0)
        txt:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        txt:SetJustifyH("LEFT")
        row.text = txt
        lbPanel.rows[i] = row
    end

    local lbEmpty = lbPanel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    lbEmpty:SetPoint("CENTER", lbPanel, "CENTER", 0, 0)
    lbEmpty:SetText("No Snuggies hosts recorded for this tab yet.\nEnable Host Mode or click 'Sync Peers' near fellow Snuggies users!")
    lbPanel.emptyText = lbEmpty

    -- Stats Graph Container
    local graphPanel = CreateFrame("Frame", nil, contentBg)
    graphPanel:SetAllPoints(contentBg)
    f.graphPanel = graphPanel

    local kpiText = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    kpiText:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", 16, -14)
    kpiText:SetPoint("TOPRIGHT", graphPanel, "TOPRIGHT", -16, -14)
    kpiText:SetJustifyH("LEFT")
    graphPanel.kpiText = kpiText

    -- Faction Tug-of-War Progress Bar
    local facLabel = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    facLabel:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", 16, -44)
    facLabel:SetText("Horde vs. Alliance Snuggies Share:")
    graphPanel.facLabel = facLabel

    local facTrack = graphPanel:CreateTexture(nil, "ARTWORK")
    facTrack:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", 16, -62)
    facTrack:SetSize(572, 18)
    facTrack:SetColorTexture(0.15, 0.35, 0.78, 0.90) -- Alliance blue right side
    graphPanel.facTrack = facTrack

    local facHordeBar = graphPanel:CreateTexture(nil, "OVERLAY")
    facHordeBar:SetPoint("TOPLEFT", facTrack, "TOPLEFT", 0, 0)
    facHordeBar:SetHeight(18)
    facHordeBar:SetWidth(286)
    facHordeBar:SetColorTexture(0.82, 0.16, 0.16, 0.95) -- Horde crimson left side
    graphPanel.facHordeBar = facHordeBar

    local facPctText = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    facPctText:SetPoint("CENTER", facTrack, "CENTER", 0, 0)
    graphPanel.facPctText = facPctText

    -- 12-Bucket Activity Bar Chart (Hourly / Peak Camp Hours)
    local chartTitle = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    chartTitle:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", 16, -96)
    chartTitle:SetText("Snuggies Activity by Time of Day (2-Hour Buckets, Local Time):")
    graphPanel.chartTitle = chartTitle

    graphPanel.bars = {}
    local barAreaTop = -118
    local barMaxH = 145
    local barW = 36
    local barGap = 11
    for bIdx = 1, 12 do
        local bxPos = 22 + ((bIdx - 1) * (barW + barGap))
        local track = graphPanel:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("TOPLEFT", graphPanel, "TOPLEFT", bxPos, barAreaTop)
        track:SetSize(barW, barMaxH)
        track:SetColorTexture(0.08, 0.12, 0.20, 0.75)

        local fill = graphPanel:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 2, 2)
        fill:SetSize(barW - 4, 4)
        fill:SetColorTexture(0.961, 0.651, 0.137, 0.95)

        local valLbl = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        valLbl:SetPoint("BOTTOM", fill, "TOP", 0, 2)
        valLbl:SetText("0")

        local hrLbl = graphPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hrLbl:SetPoint("TOP", track, "BOTTOM", 0, -4)
        hrLbl:SetText(string.format("%02dh", (bIdx - 1) * 2))

        graphPanel.bars[bIdx] = { track = track, fill = fill, val = valLbl, hr = hrLbl, maxH = barMaxH - 4 }
    end

    -- Settings & Macros Panel
    local setPanel = CreateFrame("Frame", nil, contentBg)
    setPanel:SetAllPoints(contentBg)
    f.setPanel = setPanel

    local cbDefs = {
        { key = "hostEnabled",           label = "Enable Auto-Invite Host Mode (responds when party < 5, out of combat, not in LFG)" },
        { key = "autoArmOnBagCast",      label = "Auto-arm 5-minute Host Mode when you place a Cozy Sleeping Bag" },
        { key = "autoInviteAllRequests", label = "Auto-invite ALL cuddle, sleeping bag, tent & rested buff requests (uncheck for strict 'snuggies')" },
        { key = "redirectDerivatives",   label = "When strict 'snuggies' mode is ON, whisper playful redirect to non-'snuggies' asks (5m CD)" },
        { key = "refreshToasts",         label = "Show humorous refresh toasts (< 3 stacks at camp, or < 60m on 3/3 without Bonus XP)" },
        { key = "hostSayButtonToast",    label = "Show 1-click '/s' shout toast for hosts after sending invite/whisper" },
        { key = "turnoverToast",         label = "Show 3/3 stack turnover reminder toast for guests to free up camp spots" },
        { key = "channelSync",           label = "Join optional 'SnuggiesNet' channel for realm-wide leaderboard sync" },
    }
    setPanel.checks = {}
    for idx, cd in ipairs(cbDefs) do
        local cb = CreateFrame("CheckButton", nil, setPanel, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 14, -10 - ((idx - 1) * 25))
        cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cb.text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        cb.text:SetText(cd.label)
        cb:SetScript("OnClick", function(selfBtn)
            local checked = selfBtn:GetChecked() and true or false
            db.settings[cd.key] = checked
            if cd.key == "channelSync" and checked and type(JoinTemporaryChannel) == "function" then
                pcall(JoinTemporaryChannel, S.CHANNEL_NAME)
            end
            S:RefreshMainUI()
        end)
        setPanel.checks[cd.key] = cb
    end

    local macroBox = setPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    macroBox:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 18, -220)
    macroBox:SetPoint("TOPRIGHT", setPanel, "TOPRIGHT", -18, -220)
    macroBox:SetJustifyH("LEFT")
    macroBox:SetText(
        "|cfff5a623100% Blizzard TOS-Compliant Native Macros (Zero /run or /script):|r\n" ..
        "|cff00ff00Toggle Host:|r  /snuggies toggle     |cff00ff00Ask in /s:|r  /s Looking for a snuggies invite!\n" ..
        "|cff00ff00Drop Bag & Host:|r  /use Cozy Sleeping Bag  (line 2: /snuggies down)\n" ..
        "|cff00ff00Open Hub:|r  /snuggies   or   /snug   (or /he snuggies inside WOWEngine)"
    )

    f:Hide()
    self.mainFrame = f
    self:RefreshAllThemes()
    return f
end

function S:RefreshMainUI()
    local f = self:CreateMainFrame()
    local db = self:EnsureDB()
    local spec = self:GetThemeSpec()

    -- Update top status strip
    local hasFire, stacks, rem = self:ScanUnitBuffs("player")
    local paused, pauseReason = self:IsAutoPaused()
    local hostStr
    if db.settings.hostEnabled then
        if paused then
            hostStr = "|cffffaa00PAUSED (" .. tostring(pauseReason) .. ")|r"
        elseif time() <= (self.bagDownUntil or 0) then
            hostStr = "|cff00ff00HOSTING (Bag Down " .. math.max(1, math.ceil((self.bagDownUntil - time()) / 60)) .. "m)|r"
        elseif self:HasSleepingBagInBags() then
            hostStr = "|cff00ff00READY (Bag Owned)|r"
        else
            hostStr = "|cffffaa00ON (Need Sleeping Bag or /snuggies down)|r"
        end
    else
        hostStr = "|cffff5555OFF|r"
    end
    local fireStr = hasFire and "|cff00ff00Nearby|r" or "|cffaaaaaaNone|r"
    local buffStr = (stacks > 0) and string.format("|cff10b981%d/3 (%dm)|r", stacks, math.floor((rem or 0) / 60)) or "|cffff5555None|r"
    f.statusText:SetText("Host Mode: " .. hostStr .. "   |   Campfire: " .. fireStr .. "   |   Sleeping Bag Buff: " .. buffStr)

    -- Show active tab panel
    f.lbPanel:Hide()
    f.graphPanel:Hide()
    f.setPanel:Hide()

    if self.activeTab == "Horde" or self.activeTab == "Alliance" or self.activeTab == "Combined" then
        f.lbPanel:Show()
        local leaders = self:GetSortedLeaders(self.activeTab)
        local count = #leaders
        f.lbPanel.emptyText:SetShown(count == 0)
        for i = 1, 10 do
            local row = f.lbPanel.rows[i]
            local item = leaders[i]
            if item then
                row:Show()
                local col = (i % 2 == 0) and spec.rowEven or spec.rowOdd
                row.bg:SetColorTexture(col[1], col[2], col[3], col[4])
                local facCol = (item.faction == "Horde") and "|cffff4444Horde|r" or "|cff4499ffAlliance|r"
                local rankStr = (i == 1 and item.score > 0) and ("|cfff5a623[CROWN] " .. self:GetRankTitle(item.score) .. "|r") or self:GetRankTitle(item.score)
                row.text:SetText(string.format(
                    "%s%-2d|r  %-22s  %-17s  %-26s  %4d     %4d     %4d",
                    (i == 1) and "|cfff5a623" or "|cffffffff",
                    i,
                    string.sub(item.name, 1, 22),
                    facCol,
                    rankStr,
                    item.hosted,
                    item.invitesSent,
                    item.redirects
                ))
            else
                row:Hide()
            end
        end
    elseif self.activeTab == "Graph" then
        f.graphPanel:Show()
        local t = db.stats.totals
        local hordeList = self:GetSortedLeaders("Horde")
        local allyList = self:GetSortedLeaders("Alliance")
        local hordeSum, allySum = 0, 0
        for _, it in ipairs(hordeList) do hordeSum = hordeSum + it.hosted end
        for _, it in ipairs(allyList) do allySum = allySum + it.hosted end
        local totalSum = hordeSum + allySum

        local topHorde = (hordeList[1] and hordeList[1].name) or "None yet"
        local topAlly = (allyList[1] and allyList[1].name) or "None yet"

        f.graphPanel.kpiText:SetText(string.format(
            "Hosted: %s%d|r  |  Invites: %s%d|r  |  Redirects: %s%d|r  |  Refreshes: %s%d|r  |  Horde #1: |cffff4444%s|r  |  Alliance #1: |cff4499ff%s|r",
            spec.accentHex, t.hosted or 0,
            spec.accentHex, t.invitesSent or 0,
            spec.accentHex, t.redirects or 0,
            spec.accentHex, t.buffRefreshes or 0,
            topHorde, topAlly
        ))

        local hordeFrac = (totalSum > 0) and (hordeSum / totalSum) or 0.5
        local barW = math.max(8, math.min(564, math.floor(572 * hordeFrac)))
        f.graphPanel.facHordeBar:SetWidth(barW)
        f.graphPanel.facPctText:SetText(string.format("Horde %d (%.0f%%)  vs  Alliance %d (%.0f%%)", hordeSum, hordeFrac * 100, allySum, (1 - hordeFrac) * 100))

        local bucketVals = {}
        local maxVal = 1
        for bIdx = 1, 12 do
            local h1 = tostring((bIdx - 1) * 2)
            local h2 = tostring(((bIdx - 1) * 2) + 1)
            local v = (tonumber(db.stats.hourly[h1]) or 0) + (tonumber(db.stats.hourly[h2]) or 0)
            bucketVals[bIdx] = v
            if v > maxVal then maxVal = v end
        end
        for bIdx = 1, 12 do
            local bar = f.graphPanel.bars[bIdx]
            local v = bucketVals[bIdx]
            local h = (v > 0) and math.max(6, math.floor((v / maxVal) * bar.maxH)) or 3
            bar.fill:SetHeight(h)
            bar.val:SetText(tostring(v))
        end
    elseif self.activeTab == "Settings" then
        f.setPanel:Show()
        for key, cb in pairs(f.setPanel.checks) do
            cb:SetChecked(db.settings[key] and true or false)
        end
    end
end

function S:ToggleMainUI()
    local f = self:CreateMainFrame()
    if f:IsShown() then
        f:Hide()
    else
        self:RefreshMainUI()
        f:Show()
    end
end

-- ============================================================
-- Slash Commands & Addon Compartment Handler
-- ============================================================

function S:HandleSlash(msg)
    local raw = Trim(msg or "")
    local cmd = string.lower(raw)
    if cmd == "" or cmd == "ui" or cmd == "show" or cmd == "leaderboard" or cmd == "graph" then
        if cmd == "graph" then self.activeTab = "Graph" end
        self:ToggleMainUI()
    elseif cmd == "toggle" then
        self:ToggleHostMode()
    elseif cmd == "on" or cmd == "enable" then
        self:ToggleHostMode(true)
    elseif cmd == "off" or cmd == "disable" then
        self:ToggleHostMode(false)
    elseif cmd == "ask" or cmd == "lf" then
        self:SayLookingForSnuggies()
    elseif cmd == "down" or cmd == "bag" then
        self:ArmBagDown(5)
    elseif cmd == "demo" or cmd == "toast" then
        self:ShowRefreshToast(true)
    elseif cmd:sub(1, 10) == "testphrase" or cmd:sub(1, 5) == "test " or cmd == "test" then
        local sample = Trim(raw:gsub("^%S+%s*", ""))
        if sample == "" then
            self:Print("Usage: |cfff5a623/snuggies testphrase <chat message>|r (e.g., |cff00ff00/snuggies testphrase can i get a cuddle inv?|r)")
            return
        end
        local sayAct, sayTier, sayReason = self:ClassifySnuggiesChat(sample, "CHAT_MSG_SAY")
        local whAct, whTier, whReason = self:ClassifySnuggiesChat(sample, "CHAT_MSG_WHISPER")
        local actCol = (sayAct == "INVITE") and "|cff00ff00" or ((sayAct == "REDIRECT") and "|cffffd100" or "|cffaaaaaa")
        local out = string.format(
            "Phrase Test \"%s\" -> /s: %s%s|r (%s / %s)",
            sample, actCol, sayAct, tostring(sayTier), tostring(sayReason)
        )
        if whAct ~= sayAct then
            local whCol = (whAct == "INVITE") and "|cff00ff00" or ((whAct == "REDIRECT") and "|cffffd100" or "|cffaaaaaa")
            out = out .. string.format(" | /w: %s%s|r (%s / %s)", whCol, whAct, tostring(whTier), tostring(whReason))
        end
        self:Print(out)
    elseif cmd == "theme" then
        local db = self:EnsureDB()
        if self.wowEngineNS and self.wowEngineNS.Theme and self.wowEngineNS.Theme.Toggle then
            pcall(self.wowEngineNS.Theme.Toggle, self.wowEngineNS.Theme)
        else
            db.settings.theme = (db.settings.theme == "wow") and "default" or "wow"
            self:RefreshAllThemes()
            self:Print("Theme set to: |cfff5a623" .. self:GetThemeSpec().label .. "|r")
        end
    elseif cmd == "status" then
        local db = self:EnsureDB()
        local hasFire, stacks, rem, inBag, hasBonusXP = self:ScanUnitBuffs("player")
        local hTop = self:GetSortedLeaders("Horde")[1]
        local aTop = self:GetSortedLeaders("Alliance")[1]
        self:Print(string.format(
            "v%s | Host: %s | Campfire: %s | InBag: %s | BonusXP: %s | Buff: %d/3 (%dm) | Horde #1: %s | Alliance #1: %s",
            tostring(self.VERSION),
            db.settings.hostEnabled and "ON" or "OFF",
            hasFire and "Yes" or "No",
            inBag and "Yes" or "No",
            hasBonusXP and "Yes" or "No",
            stacks,
            math.floor((rem or 0) / 60),
            (hTop and hTop.name) or "None",
            (aTop and aTop.name) or "None"
        ))
    else
        self:Print("Commands: |cfff5a623/snuggies|r (UI), |cfff5a623toggle / on / off|r, |cfff5a623ask|r (/s), |cfff5a623down|r (5m host), |cfff5a623status|r, |cfff5a623testphrase <msg>|r, |cfff5a623theme|r, |cfff5a623demo|r")
    end
end

SLASH_SNUGGIES1 = "/snuggies"
SLASH_SNUGGIES2 = "/snug"
SlashCmdList["SNUGGIES"] = function(msg)
    pcall(S.HandleSlash, S, msg)
end

function Snuggies_OnAddonCompartmentClick()
    pcall(S.ToggleMainUI, S)
end

-- ============================================================
-- Event Wiring
-- ============================================================

local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("CHAT_MSG_SAY")
evFrame:RegisterEvent("CHAT_MSG_YELL")
evFrame:RegisterEvent("CHAT_MSG_WHISPER")
evFrame:RegisterEvent("CHAT_MSG_ADDON")
evFrame:RegisterEvent("UNIT_AURA")
evFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
evFrame:RegisterEvent("BAG_UPDATE_COOLDOWN")
evFrame:RegisterEvent("GROUP_ROSTER_UPDATE")

evFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        S:EnsureDB()
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, S.PREFIX)
        end
        if type(NS) == "table" and NS.Theme then
            S:AttachWOWEngine(NS)
        end
        if S.db.settings.channelSync and type(JoinTemporaryChannel) == "function" then
            pcall(JoinTemporaryChannel, S.CHANNEL_NAME)
        end
        S._wasInGroup = (IsInGroup and IsInGroup()) and true or false
        S:GetSleepingBagItemSpell()
        S:EvaluatePlayerBuffs()
        -- Periodic 15s buff-duration check so 3/3 Well-Rested ticking below 60m (no Bonus XP) triggers reliably even without UNIT_AURA
        if C_Timer and C_Timer.NewTicker then
            if not S._evalTicker then
                S._evalTicker = C_Timer.NewTicker(15, function()
                    if not (InCombatLockdown and InCombatLockdown()) then
                        pcall(S.EvaluatePlayerBuffs, S)
                    end
                end)
            end
        elseif not S._evalOnUpdateWired then
            S._evalOnUpdateWired = true
            local elapsedAcc = 0
            evFrame:SetScript("OnUpdate", function(_, elapsed)
                elapsedAcc = elapsedAcc + (elapsed or 0)
                if elapsedAcc >= 15 then
                    elapsedAcc = 0
                    if not (InCombatLockdown and InCombatLockdown()) then
                        pcall(S.EvaluatePlayerBuffs, S)
                    end
                end
            end)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(5, function() S:BroadcastSelfStats() end)
        end
    elseif event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" or event == "CHAT_MSG_WHISPER" then
        local msg, sender = ...
        pcall(S.HandleChatMessage, S, event, msg, sender)
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, message, channel, sender = ...
        pcall(S.HandleAddonMessage, S, prefix, message, channel, sender)
    elseif event == "UNIT_AURA" then
        local unit = ...
        if unit == "player" then
            pcall(S.EvaluatePlayerBuffs, S)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit == "player" then
            local spellName = ""
            if C_Spell and C_Spell.GetSpellName and spellID then
                local ok, n = pcall(C_Spell.GetSpellName, spellID)
                if ok and type(n) == "string" then spellName = n end
            elseif type(GetSpellInfo) == "function" and spellID then
                local ok, n = pcall(GetSpellInfo, spellID)
                if ok and type(n) == "string" then spellName = n end
            end
            if S:IsSleepingBagCastSpell(spellID, spellName) then
                pcall(S.OnSleepingBagPlaced, S)
            end
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        pcall(S.CheckSleepingBagCooldown, S)
    elseif event == "GROUP_ROSTER_UPDATE" then
        local nowInGroup = (IsInGroup and IsInGroup()) and true or false
        -- Joining a party cleanly dismisses any open Ask/Refresh toast
        if nowInGroup and not S._wasInGroup then
            S:HideToastIfKind("refresh")
        end
        S._wasInGroup = nowInGroup
        -- Party hitting 5/5 (or entering raid / losing leader) cleanly dismisses Host Invite toast
        if not S:HasOpenPartySlot() then
            S:HideToastIfKind("host")
        elseif S.toastFrame and S.toastFrame.IsShown and S.toastFrame:IsShown() and S._toastKind == "host" then
            local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
            local partySize = (count == 0) and 1 or count
            S.toastFrame._baseTitle = "|cff00ff00Cozy Sleeping Bag Down! (" .. partySize .. "/5)|r"
            local suffix = (S.toastFrame._sayClicks and S.toastFrame._sayClicks > 0)
                and (" |cff10b981(Sent #" .. S.toastFrame._sayClicks .. ")|r") or ""
            if S.toastFrame.titleText then
                S.toastFrame.titleText:SetText(S.toastFrame._baseTitle .. suffix)
            end
        end
        if not (InCombatLockdown and InCombatLockdown()) then
            pcall(S.EvaluatePlayerBuffs, S)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(2, function() S:BroadcastSelfStats() end)
        end
    end
end)
