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

-- Universal zero-conflict Standalone <-> WOWEngine single-instance guard
-- Publishes _G.WOWEngineModules["Snuggies"] alongside backwards-compatible _G.SnuggiesLoaded / _G.Snuggies
_G.WOWEngineModules = _G.WOWEngineModules or {}
local isWOWEngineHost = (type(NS) == "table" and (NS.Brand == "IllusoryBias" or type(NS.RegisterSuiteModule) == "function"))
local existingSnuggiesMod = _G.WOWEngineModules["Snuggies"]
if (_G.SnuggiesLoaded and type(_G.Snuggies) == "table")
    or (type(existingSnuggiesMod) == "table" and type(existingSnuggiesMod.api) == "table")
then
    local liveAPI = (type(_G.Snuggies) == "table" and _G.Snuggies) or existingSnuggiesMod.api
    if type(NS) == "table" and type(liveAPI) == "table" then
        NS.Snuggies = liveAPI
        if liveAPI.AttachWOWEngine then
            pcall(liveAPI.AttachWOWEngine, liveAPI, NS)
        elseif type(existingSnuggiesMod) == "table" and type(existingSnuggiesMod.attachWOWEngine) == "function" then
            pcall(existingSnuggiesMod.attachWOWEngine, NS)
        end
    end
    return
end

_G.SnuggiesLoaded = true

-- Localized hot Lua stdlib & WoW API globals (FU-068 performance pass)
local pairs = pairs
local ipairs = ipairs
local type = type
local tostring = tostring
local tonumber = tonumber
local pcall = pcall
local select = select
local math_floor = math.floor
local math_ceil = math.ceil
local math_max = math.max
local math_min = math.min
local math_abs = math.abs
local math_random = math.random
local math_cos = math.cos
local math_sin = math.sin
local math_rad = math.rad
local math_deg = math.deg
local math_atan2 = math.atan2
local str_lower = string.lower
local str_upper = string.upper
local str_find = string.find
local str_gmatch = string.gmatch
local str_gsub = string.gsub
local str_format = string.format
local str_sub = string.sub
local tinsert = table.insert
local tsort = table.sort
local tconcat = table.concat
local wipe = wipe or function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end
local time = time
local GetTime = GetTime
local InCombatLockdown = InCombatLockdown

local function InCombat()
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

local S = {}
_G.Snuggies = S
if type(NS) == "table" then
    NS.Snuggies = S
end

S.VERSION = "1.1.2"
S.MAX_PLAYER_LEVEL = 60          -- Classic / WoW: Forever (1.60.1 / Interface 16001) level cap

-- WoW 12.0 (Interface 16001) Secret Value Guard (ERR-088 / ERR-101):
-- Prevents "attempt to compare a secret number value" on unit/aura/raid-target/cooldown APIs!
local function IsSecretValueSafe(val)
    if val == nil then return false end
    if type(issecretvalue) == "function" then
        local okS, isSec = pcall(issecretvalue, val)
        if okS and isSec then
            return true
        end
    end
    local weCompat = (type(NS) == "table" and NS.Compat) or (type(_G.WOWEngine) == "table" and _G.WOWEngine.Compat)
    if type(weCompat) == "table" and type(weCompat.IsSecret) == "function" then
        local okC, isSecC = pcall(weCompat.IsSecret, val)
        if okC and isSecC then
            return true
        end
    end
    return false
end

local function SafeUnwrapNumber(val, fallback)
    if val == nil or IsSecretValueSafe(val) then
        return fallback, true
    end
    local ok, num = pcall(function()
        local n = tonumber(val)
        if n and n == n then
            return n
        end
        return nil
    end)
    if not ok or num == nil then
        return fallback, true
    end
    return num, false
end

local function SafeUnwrapString(val, fallback)
    if val == nil or IsSecretValueSafe(val) then
        return fallback, true
    end
    local ok, str = pcall(function()
        if type(val) == "string" then
            return val
        end
        return nil
    end)
    if not ok or str == nil then
        return fallback, true
    end
    return str, false
end
S.PREFIX = "SNUGGIES"
S.CHANNEL_NAME = "SnuggiesNet"
S.BAG_DOWN_DURATION = 300        -- 5 minutes after placing Sleeping Bag
S.REDIRECT_COOLDOWN = 300        -- 5 minutes per player anti-spam cooldown
S.CLAIM_WINDOW = 10              -- 10s multi-host deduplication window
S.TOAST_COOLDOWN = 90            -- Minimum seconds between automatic refresh toasts
S.PVP_WARN_COOLDOWN = 180        -- Minimum seconds between duplicate PvP mismatch advisories
S.REFRESH_WARN_SECS = 3600       -- Outer 60m Raid Warning window when 3/3 buff has no Bonus XP
S.POPUP_WARN_SECS = 900          -- FU-089: Only show clickable Host/Ask popup in last 15 minutes (<= 15m)

-- Runtime state
S.bagDownUntil = 0
S.snoozeUntil = 0
S.lastToastAt = 0
S._lastPvPWarnAt = 0
S._lastPvPWarnSig = nil
S.lastStackCount = 0
S._lastBagExp = 0
S._stackBaselineInit = false
S._stackJokeSent = {}
S._stackJokeSentAt = {}
S._wrapUpJokeSent = false
S.turnoverNotified = false
S._lastBagPlacedAt = 0
S._lastBagCooldownStart = 0
S._cachedBagSpellID = nil
S._cachedBagSpellName = nil
S._wasInGroup = false
S._inSnuggiesParty = false
S.hostedCurrentGroup = false
S._lastAskClickedAt = 0
S._lastSnuggiesWhisperAt = 0
S._justLeftViaSnuggiesAt = 0
S._auraEvalPending = false
S._hostToastDismissed = false
S._fullNotifiedThisCamp = false
S._raidWarnMilestones = {}
S._lastBagHostState = nil
S._hostNudgeTimers = {}
S._hostNudgeGen = 0
S._refreshCampActive = false
S._refreshCampDone = false
S._refreshCampStartRem = 0
S._refreshCampTimers = {}
S._refreshCampGen = 0
S._genChCached = false
S._genChId = nil
S._genChName = nil
S._lastBagCdEvent = 0
S._hostDiamondApplied = false
S._wasInSleepingBag = false
S._wasHostingDiamond = false
S._diamondClearedOnBagExit = false
S._manualHostDiamondArmed = false
S._manualHostOverride = false
S._curHubLine = nil
S._curHubIsHost = nil
S._curHubUseHumor = nil
S._pendingPostCombatSayMode = nil
S._pendingClearDiamond = false
S._pendingClearReason = nil
S._inCapitalCity = false
S._capitalCityName = nil
S._pendingCapitalCityDisarm = false
S._pendingCapitalCityResume = false
S.playerMaxSeenLevel = 0
S._atMaxLevelSuppressed = false
S._pendingMaxLevelDisarm = false
S._pendingMaxLevelResume = false
S._bagExpiryTimer = nil
S._askShuffleBag = nil
S._askShuffleIdx = 0
S._lastAskIdx = 0
S._thankShuffleBag = nil
S._thankShuffleIdx = 0
S._lastThankIdx = 0
S._leaveShuffleBag = nil
S._leaveShuffleIdx = 0
S._lastLeaveIdx = 0
S._hostLeaveShuffleBag = nil
S._hostLeaveShuffleIdx = 0
S._lastHostLeaveIdx = 0
S._hostInviteShuffleBag = nil
S._hostInviteShuffleIdx = 0
S._lastHostInviteIdx = 0
S._rested1ShuffleBag = nil
S._rested1ShuffleIdx = 0
S._lastRested1Idx = 0
S._rested2ShuffleBag = nil
S._rested2ShuffleIdx = 0
S._lastRested2Idx = 0
S._rested3ShuffleBag = nil
S._rested3ShuffleIdx = 0
S._lastRested3Idx = 0
S._buffScanTip = nil
S._buffInfoCache = {}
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

-- FU-079 / FU-087: Shared 4,500-line WoW: Forever (1.60.1) Joke Bank loaded from SnuggiesJokes.lua
-- (8 pools: 500 Ask, 500 Thank, 500 Guest Leave, 500 Host Wrap-Up, 1,000 Host Invite, 500 Stack 1/3, 500 Stack 2/3, 500 Stack 3/3)
local CLASSIC_ASK_LINE = "Snuggies invite please!"
local CLASSIC_THANK_LINE = "Thanks for the snuggies invite!"
local CLASSIC_LEAVE_LINE = "Thanks for the snuggies, freeing up a spot -- stay cozy!"
local CLASSIC_HOST_LEAVE_LINE = "Camp host is fully toasted! Thanks for snuggling by my sleeping bag -- grab your 3/3 stacks and feel free to head out whenever you're cozy!"
local CLASSIC_HOST_INVITE_LINE = "Join me for some snuggies -- whisper me for an invite!"

local FALLBACK_ASK_LINES = { CLASSIC_ASK_LINE }
local FALLBACK_THANK_LINES = { CLASSIC_THANK_LINE }
local FALLBACK_LEAVE_LINES = { CLASSIC_LEAVE_LINE }
local FALLBACK_HOST_LEAVE_LINES = { CLASSIC_HOST_LEAVE_LINE }
local FALLBACK_HOST_INVITE_LINES = { CLASSIC_HOST_INVITE_LINE }
local FALLBACK_RESTED_1 = { "Stack 1/3! My toes just defrosted from Rank 1 Frostbolt to mildly chilly!" }
local FALLBACK_RESTED_2 = { "Stack 2/3! Two-thirds wrapped into an artisanal Azeroth XP burrito!" }
local FALLBACK_RESTED_3 = { "3/3 MAX COZY ACHIEVED! Supreme Blanket Burrito mode unlocked -- Azeroth isn't ready!" }

local function GetJokePool(poolKey, fallback)
    local bank = _G.SnuggiesJokes
    if type(bank) == "table" and type(bank[poolKey]) == "table" and #bank[poolKey] > 0 then
        return bank[poolKey]
    end
    return fallback
end

local function NextFromShuffleBag(owner, list, bagKey, idxKey, lastKey, fallback)
    local total = #list
    if total == 0 then return fallback end
    local bag = owner[bagKey]
    local idx = owner[idxKey] or 0
    if not bag or #bag ~= total or idx < 1 or idx > total then
        if not bag or #bag ~= total then
            bag = {}
            for i = 1, total do
                bag[i] = i
            end
            owner[bagKey] = bag
        end
        for i = total, 2, -1 do
            local j = math_random(1, i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        if total > 1 and bag[1] == owner[lastKey] then
            bag[1], bag[total] = bag[total], bag[1]
        end
        idx = 1
    end
    local picked = bag[idx]
    owner[idxKey] = idx + 1
    owner[lastKey] = picked
    return list[picked] or fallback
end

-- ============================================================
-- User-Selectable Chat Channel Routing (Party / General / Say)
-- Strictly Blizzard TOS & WoW: Forever (1.60.1) Hardware-Safe:
--   * PARTY: non-protected, auto-sends points/camp jokes with zero popups
--   * GENERAL & SAY: outdoors hardware-protected -> ALWAYS via 1-click SecureActionButtonTemplate
--   * Horde & Alliance 100% parity (dynamic General channel resolution via GetChannelList)
-- ============================================================

local function NormalizeChatChannel(val, defaultVal)
    if type(val) == "string" then
        local up = str_upper(val:gsub("^%s+", ""):gsub("%s+$", ""))
        if up == "PARTY" or up == "P" or up == "/P" or up == "GROUP" then
            return "PARTY"
        elseif up == "GENERAL" or up == "GEN" or up == "ZONE" or up == "1" or up == "/1" or up == "CHANNEL" then
            return "GENERAL"
        elseif up == "SAY" or up == "S" or up == "/S" then
            return "SAY"
        end
    end
    return defaultVal or "SAY"
end

-- Zero-table varargs scanner for GetChannelList() (eliminates closure + table churn)
local function FindGeneralInChannelList(generalPrefix, ...)
    local n = select("#", ...)
    local i = 1
    while i <= n do
        local chId, chName, third = select(i, ...)
        local step = 2
        local isDisabled = false
        if type(third) == "boolean" then
            isDisabled = third
            step = 3
        end
        if type(chId) == "number" and chId > 0 and type(chName) == "string" and chName ~= "" and (not isDisabled) then
            local low = str_lower(chName)
            if low == generalPrefix
                or low == "general"
                or str_sub(low, 1, #generalPrefix + 3) == (generalPrefix .. " - ")
                or str_sub(low, 1, 10) == "general - "
                or str_sub(low, 1, #generalPrefix + 1) == (generalPrefix .. " ")
                or str_sub(low, 1, 8) == "general "
            then
                return chId, chName
            end
        end
        i = i + step
    end
    return nil, nil
end

function S:InvalidateGeneralChannelCache()
    self._genChCached = false
    self._genChId = nil
    self._genChName = nil
end

function S:GetGeneralChannelInfo(forceRefresh)
    if (not forceRefresh) and self._genChCached then
        return self._genChId, self._genChName
    end
    local generalPrefix = str_lower(tostring(_G.GENERAL or "General"))
    local foundId, foundName = nil, nil
    if type(GetChannelList) == "function" then
        local ok, idVal, nameVal = pcall(function()
            return FindGeneralInChannelList(generalPrefix, GetChannelList())
        end)
        if ok and type(idVal) == "number" and idVal > 0 then
            foundId, foundName = idVal, nameVal
        end
    end

    if (not foundId) and type(GetChannelName) == "function" then
        local okGen, genId, genName = pcall(GetChannelName, _G.GENERAL or "General")
        if okGen and type(genId) == "number" and genId > 0 then
            foundId = genId
            foundName = (type(genName) == "string" and genName ~= "") and genName or "General"
        else
            for idx = 1, 10 do
                local okIdx, chId, chName = pcall(GetChannelName, idx)
                if okIdx and type(chId) == "number" and chId > 0 and type(chName) == "string" and chName ~= "" then
                    local low = str_lower(chName)
                    if low == generalPrefix
                        or low == "general"
                        or str_sub(low, 1, #generalPrefix + 3) == (generalPrefix .. " - ")
                        or str_sub(low, 1, 10) == "general - "
                    then
                        foundId, foundName = chId, chName
                        break
                    end
                end
            end
        end
    end
    self._genChCached = true
    self._genChId = foundId
    self._genChName = foundName
    return foundId, foundName
end

function S:GetPointsChatChannel()
    local db = self:EnsureDB()
    return NormalizeChatChannel(db.settings.pointsChatChannel, "PARTY")
end

function S:GetShoutChatChannel()
    local db = self:EnsureDB()
    return NormalizeChatChannel(db.settings.shoutChatChannel, "SAY")
end

function S:ResolveHardwareChatTarget(prefChannel, fallbackWhenNoGeneral)
    local pref = NormalizeChatChannel(prefChannel, "SAY")
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())

    if pref == "PARTY" then
        if inParty then
            return "/p", "/p", "PARTY", "Party (/p)", false, nil
        end
        return "/say", "/s", "SAY", "Say (/s - solo fallback)", true, nil
    end

    if pref == "GENERAL" then
        local chId, chName = self:GetGeneralChannelInfo()
        if chId and chId > 0 then
            local disp = str_format("General (/%d)", chId)
            if type(chName) == "string" and chName ~= "" then
                disp = str_format("/%d %s", chId, chName)
            end
            return "/" .. chId, "/" .. chId, "GENERAL", disp, false, chId
        end
        if fallbackWhenNoGeneral == "PARTY" and inParty then
            return "/p", "/p", "PARTY", "Party (/p - no General)", true, nil
        end
        return "/say", "/s", "SAY", "Say (/s - no General)", true, nil
    end

    return "/say", "/s", "SAY", "Say (/s)", false, nil
end

local function SanitizeChatLine(line, maxBytes)
    local clean = tostring(line or "")
    if str_find(clean, "[\r\n]") then
        clean = str_gsub(clean, "[\r\n]+", " ")
    end
    if str_find(clean, "%s%s") then
        clean = str_gsub(clean, "%s%s+", " ")
    end
    clean = (clean:gsub("^%s+", ""):gsub("%s+$", ""))
    local cap = tonumber(maxBytes)
    if cap then
        cap = math_max(1, math_floor(cap))
        if #clean > cap then
            if cap <= 3 then
                clean = str_sub(clean, 1, cap)
            else
                local limit = cap - 3
                local cut = str_sub(clean, 1, limit)
                local lastSpace = nil
                for idx = #cut, math_max(1, #cut - 24), -1 do
                    if str_sub(cut, idx, idx) == " " then
                        lastSpace = idx
                        break
                    end
                end
                if lastSpace and lastSpace > 8 then
                    cut = (str_sub(cut, 1, lastSpace - 1):gsub("%s+$", ""))
                else
                    cut = (cut:gsub("%s+$", ""))
                end
                clean = cut .. "..."
            end
        end
    end
    return clean
end

function S:SanitizeChatLine(line, maxBytes)
    return SanitizeChatLine(line, maxBytes)
end

function S:GetChatMacroForChannel(line, prefChannel, fallbackWhenNoGeneral, reservePrefixBytes)
    local slash, shortTag, resolvedMode, displayName, fellBack, chId = self:ResolveHardwareChatTarget(prefChannel, fallbackWhenNoGeneral)
    local reserve = math_max(0, math_floor(tonumber(reservePrefixBytes) or 0))
    local maxTotal = math_max(#slash + 2, 255 - reserve)
    local maxLineBytes = math_max(1, maxTotal - (#slash + 1))
    local cleanLine = SanitizeChatLine(line, maxLineBytes)
    return slash .. " " .. cleanLine, shortTag, resolvedMode, displayName, fellBack, chId
end

function S:RefreshHubSecureButton(force)
    local f = self.mainFrame
    if not (f and f.hubAskSlotBtn) then return end
    if InCombatLockdown and InCombatLockdown() then
        -- ERR-103: never touch the UIParent secure overlay in combat; flushed on PLAYER_REGEN_ENABLED
        self._pendingHubOverlaySync = true
        return
    end
    local slot = f.hubAskSlotBtn
    local hubLbl, hubMacro = self:GetHubSayButtonSpec(false)
    if force or slot._lastHubLbl ~= hubLbl or slot._lastHubMacro ~= hubMacro then
        slot._lastHubLbl = hubLbl
        slot._lastHubMacro = hubMacro
        slot:SetText(hubLbl)
        local ov = self.hubAskSecureBtn
        if ov then
            ov:SetText(hubLbl)
            ov:SetAttribute("macrotext", hubMacro)
            ov:SetAttribute("macrotext1", hubMacro)
        end
    end
end

function S:SetPointsChatChannel(mode, silent)
    local db = self:EnsureDB()
    local norm = NormalizeChatChannel(mode, nil)
    if not norm then
        if not silent then
            self:Print("Invalid channel. Choose |cfff5a623party|r, |cfff5a623general|r, or |cfff5a623say|r.")
        end
        return false
    end
    db.settings.pointsChatChannel = norm
    if not silent then
        if norm == "PARTY" then
            self:Print("Points & Stack Jokes channel set to: |cff00ff00Party (/p)|r (auto-sends in party with zero popups!).")
        elseif norm == "GENERAL" then
            local chId, chName = self:GetGeneralChannelInfo()
            local genNote = (chId and chId > 0)
                and str_format("|cff00ff00/%d (%s)|r", chId, tostring(chName or "General"))
                or "|cffffaa00not currently joined (will fall back to /s)|r"
            self:Print("Points & Stack Jokes channel set to: |cff00ff00General Zone|r (" .. genNote .. ") -- uses 1-click hardware-safe toasts outdoors per Blizzard TOS.")
        else
            self:Print("Points & Stack Jokes channel set to: |cff00ff00Say (/s)|r -- uses 1-click hardware-safe toasts outdoors per Blizzard TOS.")
        end
    end
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
    return true
end

function S:SetShoutChatChannel(mode, silent)
    local db = self:EnsureDB()
    local norm = NormalizeChatChannel(mode, nil)
    if not norm then
        if not silent then
            self:Print("Invalid channel. Choose |cfff5a623say|r, |cfff5a623general|r, or |cfff5a623party|r.")
        end
        return false
    end
    db.settings.shoutChatChannel = norm
    self:RefreshHubSecureButton(true)
    if not silent then
        if norm == "GENERAL" then
            local chId, chName = self:GetGeneralChannelInfo()
            local genNote = (chId and chId > 0)
                and str_format("|cff00ff00/%d (%s)|r", chId, tostring(chName or "General"))
                or "|cffffaa00not currently joined (will fall back to /s)|r"
            self:Print("Ask / Host / Thanks channel set to: |cff00ff00General Zone|r (" .. genNote .. ") -- 1-click hardware-safe buttons.")
        elseif norm == "PARTY" then
            self:Print("Ask / Host / Thanks channel set to: |cff00ff00Party (/p)|r (gracefully falls back to /s when solo).")
        else
            self:Print("Ask / Host / Thanks channel set to: |cff00ff00Say (/s)|r -- 1-click hardware-safe buttons.")
        end
    end
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
    return true
end

function S:NextHumorousAskLine()
    local pool = GetJokePool("CHEEKY_ASK_LINES", FALLBACK_ASK_LINES)
    return NextFromShuffleBag(self, pool, "_askShuffleBag", "_askShuffleIdx", "_lastAskIdx", CLASSIC_ASK_LINE)
end

function S:GetAskLine()
    local db = self:EnsureDB()
    if db.settings.useHumorousAskLines == false then
        return CLASSIC_ASK_LINE
    end
    return self:NextHumorousAskLine()
end

function S:GetAskMacroText()
    return self:GetChatMacroForChannel(self:GetAskLine(), self:GetShoutChatChannel(), "SAY")
end

function S:NextCheekyThankLine()
    local pool = GetJokePool("CHEEKY_THANK_LINES", FALLBACK_THANK_LINES)
    return NextFromShuffleBag(self, pool, "_thankShuffleBag", "_thankShuffleIdx", "_lastThankIdx", CLASSIC_THANK_LINE)
end

function S:GetBaseThankLine()
    local db = self:EnsureDB()
    if db.settings.useCheekyThankLines == false then
        return CLASSIC_THANK_LINE
    end
    return self:NextCheekyThankLine()
end

function S:IsCurrentGroupHost()
    if self.hostedCurrentGroup then
        return true
    end
    if time() <= (self.bagDownUntil or 0) then
        return true
    end
    if IsInGroup and IsInGroup() and UnitIsGroupLeader and UnitIsGroupLeader("player") then
        return true
    end
    return false
end

function S:NextCheekyLeaveLine()
    local pool = GetJokePool("CHEEKY_LEAVE_LINES", FALLBACK_LEAVE_LINES)
    return NextFromShuffleBag(self, pool, "_leaveShuffleBag", "_leaveShuffleIdx", "_lastLeaveIdx", CLASSIC_LEAVE_LINE)
end

function S:NextHostLeaveLine()
    local pool = GetJokePool("HOST_LEAVE_LINES", FALLBACK_HOST_LEAVE_LINES)
    return NextFromShuffleBag(self, pool, "_hostLeaveShuffleBag", "_hostLeaveShuffleIdx", "_lastHostLeaveIdx", CLASSIC_HOST_LEAVE_LINE)
end

function S:GetHostLeaveLine()
    return self:NextHostLeaveLine()
end

function S:GetHostLeaveMacroText(prefChannel)
    return self:GetChatMacroForChannel(self:GetHostLeaveLine(), prefChannel or self:GetShoutChatChannel(), "SAY", 40)
end

-- FU-087: 1,000 unique fun Host Invite shouts (Fisher-Yates non-repeating shuffle bag)
function S:NextHostInviteLine()
    local pool = GetJokePool("HOST_INVITE_LINES", FALLBACK_HOST_INVITE_LINES)
    return NextFromShuffleBag(self, pool, "_hostInviteShuffleBag", "_hostInviteShuffleIdx", "_lastHostInviteIdx", CLASSIC_HOST_INVITE_LINE)
end

function S:GetHostInviteLine()
    return self:NextHostInviteLine()
end

function S:GetHostInviteMacroText()
    local rawMacro, shortTag, resolvedMode, displayName, fellBack, chId =
        self:GetChatMacroForChannel(self:GetHostInviteLine(), self:GetShoutChatChannel(), "SAY", 40)
    local macroText = self:WithHostDiamondMacro(rawMacro)
    return macroText, shortTag, resolvedMode, displayName, fellBack, chId, rawMacro
end

function S:GetHubSayButtonSpec(advanceLine)
    local db = self:EnsureDB()
    local wantHost = (db.settings.hostEnabled == true) or (self:IsCurrentGroupHost() == true)
    local useHumor = (db.settings.useHumorousAskLines ~= false)
    if advanceLine
        or type(self._curHubLine) ~= "string"
        or self._curHubLine == ""
        or self._curHubIsHost ~= wantHost
        or self._curHubUseHumor ~= useHumor
    then
        self._curHubLine = wantHost and self:GetHostInviteLine() or self:GetAskLine()
        self._curHubIsHost = wantHost
        self._curHubUseHumor = useHumor
    end
    if wantHost then
        local rawMacro, shortTag = self:GetChatMacroForChannel(self._curHubLine, self:GetShoutChatChannel(), "SAY", 40)
        local macroText = self:WithHostDiamondMacro(rawMacro)
        return "Host (" .. shortTag .. ")", macroText, true
    end
    local macroText, shortTag = self:GetChatMacroForChannel(self._curHubLine, self:GetShoutChatChannel(), "SAY")
    return "Ask (" .. shortTag .. ")", macroText, false
end

function S:GetLeaveLine(asHost)
    local useHost = (asHost == true) or ((asHost ~= false) and self:IsCurrentGroupHost())
    if useHost then
        return self:NextHostLeaveLine()
    end
    return self:NextCheekyLeaveLine()
end

function S:GetLeaveMacroText(asHost, prefChannel)
    return self:GetChatMacroForChannel(self:GetLeaveLine(asHost), prefChannel or self:GetShoutChatChannel(), "SAY")
end

function S:NextRestedStackLine(tier)
    tier = tonumber(tier) or 1
    if tier <= 1 then
        local pool = GetJokePool("RESTED_POINT1_LINES", FALLBACK_RESTED_1)
        return NextFromShuffleBag(self, pool, "_rested1ShuffleBag", "_rested1ShuffleIdx", "_lastRested1Idx", FALLBACK_RESTED_1[1])
    elseif tier == 2 then
        local pool = GetJokePool("RESTED_POINT2_LINES", FALLBACK_RESTED_2)
        return NextFromShuffleBag(self, pool, "_rested2ShuffleBag", "_rested2ShuffleIdx", "_lastRested2Idx", FALLBACK_RESTED_2[1])
    end
    local pool = GetJokePool("RESTED_POINT3_LINES", FALLBACK_RESTED_3)
    return NextFromShuffleBag(self, pool, "_rested3ShuffleBag", "_rested3ShuffleIdx", "_lastRested3Idx", FALLBACK_RESTED_3[1])
end

function S:GetRestedStackMacroText(tier, prefChannel)
    return self:GetChatMacroForChannel(self:NextRestedStackLine(tier), prefChannel or self:GetPointsChatChannel(), "SAY")
end

function S:BuildSmartBuffSuffix(buffInfo)
    if type(buffInfo) ~= "table" then
        local _, _, _, _, _, info = self:ScanUnitBuffs("player")
        buffInfo = info
    end
    if type(buffInfo) ~= "table" then
        return ""
    end

    local detected = {}
    local missing = {}

    if buffInfo.hasCampfire then
        tinsert(detected, "Campfire")
    else
        tinsert(missing, "campfire")
    end

    if buffInfo.hasSleepingBag then
        if (buffInfo.bagStacks or 0) > 0 then
            tinsert(detected, str_format("Sleeping Bag (%d/3)", buffInfo.bagStacks))
        else
            tinsert(detected, "Sleeping Bag")
        end
    else
        tinsert(missing, "sleeping bag")
    end

    if buffInfo.hasTent then
        if (buffInfo.tentXPPercent or 0) > 0 then
            tinsert(detected, str_format("Tent (+%d%% XP)", buffInfo.tentXPPercent))
        else
            tinsert(detected, "Tent XP")
        end
    else
        tinsert(missing, "tent")
    end

    local openSlots = tonumber(buffInfo.openSlots) or 0
    local detStr = (#detected > 0) and tconcat(detected, " + ") or nil

    if #missing == 0 then
        return "Full cozy combo active (" .. (detStr or "Campfire + Sleeping Bag + Tent") .. ")!"
    end

    -- Prioritize asking naturally for "a tent" (exact requested prompt: "anyone got a tent?")
    local askPart
    if #missing == 1 then
        askPart = "anyone got a " .. missing[1] .. "?"
    elseif #missing == 2 then
        -- Put tent first if tent is missing so "anyone got a tent or ..." reads naturally
        if missing[2] == "tent" then
            askPart = "anyone got a tent or " .. missing[1] .. "?"
        else
            askPart = "anyone got a " .. missing[1] .. " or " .. missing[2] .. "?"
        end
    else
        askPart = "anyone got a tent, campfire, or sleeping bag?"
    end

    local slotTag = ""
    if openSlots > 0 then
        slotTag = str_format(" (%d open %s!)", openSlots, (openSlots == 1) and "slot" or "slots")
    end

    if detStr then
        return "Got " .. detStr .. " -- " .. askPart .. slotTag
    end
    -- Capitalize first char when no buffs detected yet
    return str_sub(askPart, 1, 1):upper() .. str_sub(askPart, 2) .. slotTag
end

function S:GetThankYouMessage(buffInfo)
    local db = self:EnsureDB()
    local base = SanitizeChatLine(self:GetBaseThankLine(), 245)
    if db.settings.smartBuffAskOnThanks == false then
        return base
    end
    local suffix = SanitizeChatLine(self:BuildSmartBuffSuffix(buffInfo))
    if suffix == "" then
        return base
    end
    local combined = base .. " " .. suffix
    if #combined <= 245 then
        return combined
    end
    -- Keep the smart buff ask intact if a long line would approach WoW's 255-byte chat limit
    local fallback = SanitizeChatLine(CLASSIC_THANK_LINE .. " " .. suffix, 245)
    return fallback
end

function S:GetThankYouMacroText(buffInfo)
    return self:GetChatMacroForChannel(self:GetThankYouMessage(buffInfo), self:GetShoutChatChannel(), "SAY")
end

function S:PerformLeaveParty()
    self._justLeftViaSnuggiesAt = time()
    self._inSnuggiesParty = false
    self.hostedCurrentGroup = false
    if C_PartyInfo and C_PartyInfo.LeaveParty then
        pcall(C_PartyInfo.LeaveParty)
    elseif type(LeaveParty) == "function" then
        pcall(LeaveParty)
    end
end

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
    if cfg.suppressAtMaxLevel == nil then cfg.suppressAtMaxLevel = true end
    if cfg.autoToggleHostByBag == nil then cfg.autoToggleHostByBag = true end
    if cfg.autoArmOnBagCast == nil then cfg.autoArmOnBagCast = true end
    if cfg.autoInviteAllRequests == nil then cfg.autoInviteAllRequests = true end
    if cfg.useHumorousAskLines == nil then cfg.useHumorousAskLines = true end
    if cfg.thankYouToast == nil then cfg.thankYouToast = true end
    if cfg.useCheekyThankLines == nil then cfg.useCheekyThankLines = true end
    if cfg.smartBuffAskOnThanks == nil then cfg.smartBuffAskOnThanks = true end
    if cfg.cheekyLeaveMessage == nil then cfg.cheekyLeaveMessage = true end
    if cfg.restedStackJokes == nil then cfg.restedStackJokes = true end
    if cfg.autoLeaveWhenRested == nil then cfg.autoLeaveWhenRested = true end
    if cfg.raidWarningAlerts == nil then cfg.raidWarningAlerts = true end
    if cfg.redirectDerivatives == nil then cfg.redirectDerivatives = true end
    if cfg.refreshToasts == nil then cfg.refreshToasts = true end
    if cfg.hostSayButtonToast == nil then cfg.hostSayButtonToast = true end
    if cfg.turnoverToast == nil then cfg.turnoverToast = true end
    if cfg.pvpMismatchWarning == nil then cfg.pvpMismatchWarning = true end
    if cfg.hostDiamondMarker == nil then
        cfg.hostDiamondMarker = (root.hostDiamondMarker ~= false)
    end
    root.hostDiamondMarker = (cfg.hostDiamondMarker ~= false)
    if cfg.channelSync == nil then cfg.channelSync = false end
    if root.separateMinimapIcon == nil then
        root.separateMinimapIcon = (cfg.separateMinimapIcon == true)
    end
    if root.guideSeen == nil then root.guideSeen = false end
    if root.hideAutoGuide == nil then root.hideAutoGuide = false end
    cfg.separateMinimapIcon = (root.separateMinimapIcon == true)
    if type(root.minimapAngle) ~= "number" then root.minimapAngle = 215 end
    if root.minimapHide == nil then root.minimapHide = false end
    cfg.pointsChatChannel = NormalizeChatChannel(cfg.pointsChatChannel, "PARTY")
    cfg.shoutChatChannel = NormalizeChatChannel(cfg.shoutChatChannel, "SAY")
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
        root.toastPos = { point = "TOP", x = 0, y = -245 }
    elseif not root.toastPosCustom
        and (root.toastPos.point == "TOP" or root.toastPos.point == nil)
        and (root.toastPos.x == 0 or root.toastPos.x == nil)
        and root.toastPos.y == -135
    then
        -- Migrate legacy default TOP, 0, -135 (which overlapped WOWEngine Sleeping Bag Tracker) to TOP, 0, -245
        root.toastPos.point = "TOP"
        root.toastPos.x = 0
        root.toastPos.y = -245
    end

    self.db = root
    return root
end

function S:GetDB()
    return self:EnsureDB()
end

-- ============================================================
-- Standalone Minimap Button (3-Tier _G.IllusoryBiasHub Governed)
-- Zero-CPU drag handler (OnUpdate attached ONLY while dragging!)
-- ============================================================

local function PositionSnuggiesMinimapBtn(btn, deg)
    if not btn or not Minimap then return end
    local rad = math_rad(tonumber(deg) or 215)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math_cos(rad) * 80, math_sin(rad) * 80)
end

local function SnuggiesMinimapBtn_OnDragUpdate(selfBtn)
    if not selfBtn._dragging or not Minimap then
        selfBtn:SetScript("OnUpdate", nil)
        return
    end
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not mx or not my or not cx or not cy or not scale or scale == 0 then return end
    local deg = math_deg(math_atan2((cy / scale) - my, (cx / scale) - mx))
    local db = S:EnsureDB()
    db.minimapAngle = deg
    PositionSnuggiesMinimapBtn(selfBtn, deg)
end

function S:EnsureStandaloneMinimapButton()
    if self.minimapButton then return self.minimapButton end
    if not Minimap then return nil end
    local btn = CreateFrame("Button", "SnuggiesMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local overlay = btn:CreateTexture(nil, "OVERLAY")
    overlay:SetSize(53, 53)
    overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    overlay:SetPoint("TOPLEFT")

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture("Interface\\AddOns\\Snuggies\\Media\\Snuggies-Icon")
    btn.icon = icon

    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function(selfBtn)
        selfBtn._dragging = true
        selfBtn:SetScript("OnUpdate", SnuggiesMinimapBtn_OnDragUpdate)
    end)
    btn:SetScript("OnDragStop", function(selfBtn)
        selfBtn._dragging = false
        selfBtn:SetScript("OnUpdate", nil)
    end)
    btn:SetScript("OnClick", function(_, mouseBtn)
        if IsShiftKeyDown and IsShiftKeyDown() then
            S:ToggleHostMode()
        elseif mouseBtn == "RightButton" then
            S:OpenSleepingBagQuestTracker("")
        else
            S:ToggleMainUI()
        end
    end)
    btn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        local db = S:EnsureDB()
        local inCity = S:IsInCapitalCity()
        local maxSup = S:IsMaxLevelSuppressed()
        local hostTip = inCity and "|cffff5555OFF (Capital City)|r"
            or (maxSup and "|cffaaaaaaOFF (Level 60 Max)|r" or (db.settings.hostEnabled and "|cff00ff00ON|r" or "|cffff5555OFF|r"))
        GameTooltip:SetOwner(selfBtn, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff00aeffSnuggies|r |cfff5a623v" .. tostring(S.VERSION) .. "|r")
        GameTooltip:AddLine("Host Mode: " .. hostTip, 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Left-Click: Snuggies Hub  |  Right-Click: Sleeping Bag Tracker", 0.75, 0.95, 0.8)
        GameTooltip:AddLine("Shift-Click: Toggle Host  |  Drag: Move Icon", 0.75, 0.85, 1.0)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    local db = self:EnsureDB()
    PositionSnuggiesMinimapBtn(btn, db.minimapAngle or 215)
    btn:Hide()
    self.minimapButton = btn
    return btn
end

function S:HideStandaloneMinimapButton()
    if self.minimapButton and self.minimapButton.Hide then
        self.minimapButton:Hide()
    end
end

function S:ShowStandaloneMinimapButton()
    local db = self:EnsureDB()
    if db.minimapHide then
        self:HideStandaloneMinimapButton()
        return
    end
    if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.ShouldAddonShowOwnMinimapButton) == "function" then
        if not _G.IllusoryBiasHub:ShouldAddonShowOwnMinimapButton("Snuggies") then
            self:HideStandaloneMinimapButton()
            return
        end
    end
    local btn = self:EnsureStandaloneMinimapButton()
    if btn then
        PositionSnuggiesMinimapBtn(btn, db.minimapAngle or 215)
        btn:Show()
    end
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

local BACKDROP_CACHE = {}

local function GetCachedBackdrop(spec, kind)
    local key = spec.id .. ":" .. (kind or "window")
    local bd = BACKDROP_CACHE[key]
    if not bd then
        local edgeSz = (kind == "panel") and 12 or spec.edgeSize
        local inset = (edgeSz >= 20) and 6 or 4
        bd = {
            bgFile = spec.bgFile,
            edgeFile = spec.edgeFile,
            tile = true,
            tileSize = (edgeSz >= 20) and 32 or 16,
            edgeSize = edgeSz,
            insets = { left = inset, right = inset, top = inset, bottom = inset },
        }
        BACKDROP_CACHE[key] = bd
    end
    return bd
end

function S:ApplyBackdrop(frame, kind, force)
    if not frame then return end
    local spec = self:GetThemeSpec()
    local kindKey = kind or "window"
    if (not force) and frame._snuggiesThemeId == spec.id and frame._snuggiesBackdropKind == kindKey then
        return
    end
    if type(frame.SetBackdrop) ~= "function" and type(Mixin) == "function" and type(BackdropTemplateMixin) == "table" then
        pcall(Mixin, frame, BackdropTemplateMixin)
    end
    if type(frame.SetBackdrop) ~= "function" then return end
    local bgCol = (kindKey == "panel") and spec.panelColor or spec.bgColor
    pcall(frame.SetBackdrop, frame, GetCachedBackdrop(spec, kindKey))
    if frame.SetBackdropColor then
        pcall(frame.SetBackdropColor, frame, bgCol[1], bgCol[2], bgCol[3], bgCol[4])
    end
    if frame.SetBackdropBorderColor then
        pcall(frame.SetBackdropBorderColor, frame, spec.borderColor[1], spec.borderColor[2], spec.borderColor[3], spec.borderColor[4])
    end
    frame._snuggiesThemeId = spec.id
    frame._snuggiesBackdropKind = kindKey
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
            tinsert(weNS.Theme.listeners, self._themeListener)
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
    if self.guideFrame then
        self:ApplyBackdrop(self.guideFrame, "window")
        local gSpec = self:GetThemeSpec()
        if self.guideFrame.headerBg then
            self.guideFrame.headerBg:SetColorTexture(gSpec.headerColor[1], gSpec.headerColor[2], gSpec.headerColor[3], gSpec.headerColor[4])
        end
        if self.guideFrame.contentPanel then
            self:ApplyBackdrop(self.guideFrame.contentPanel, "panel")
        end
        if self.guideFrame:IsShown() then
            self:RefreshGuideStep()
        end
    end
    local sbMod = _G.WOWEngineModules and _G.WOWEngineModules["SleepingBagTracker"]
    if type(sbMod) == "table" and type(sbMod.api) == "table" and type(sbMod.api.RefreshTheme) == "function" then
        pcall(sbMod.api.RefreshTheme, sbMod.api)
    end
end

-- ============================================================
-- Bundled Sleeping Bag Quest Tracker (ERR-060 Cross-Continent Arrow) Tie-In
-- ============================================================

function S:GetSleepingBagTrackerAPI()
    local mod = _G.WOWEngineModules and _G.WOWEngineModules["SleepingBagTracker"]
    if type(mod) == "table" and type(mod.api) == "table" then
        return mod.api
    end
    if self.wowEngineNS and type(self.wowEngineNS.SleepingBagTracker) == "table" then
        return self.wowEngineNS.SleepingBagTracker
    end
    return nil
end

function S:RefreshPlayerLevel(newLevel)
    local argLv = SafeUnwrapNumber(newLevel, 0) or 0
    local unitLv = 0
    if type(UnitLevel) == "function" then
        local okL, rawLv = pcall(UnitLevel, "player")
        if okL then
            unitLv = SafeUnwrapNumber(rawLv, 0) or 0
        end
    end
    local best = math_max(tonumber(self.playerMaxSeenLevel) or 0, argLv, unitLv)
    self.playerMaxSeenLevel = best
    return best
end

function S:GetPlayerLevel()
    return self:RefreshPlayerLevel(nil)
end

function S:IsPlayerAtMaxLevel()
    return self:GetPlayerLevel() >= (self.MAX_PLAYER_LEVEL or 60)
end

function S:IsMaxLevelSuppressed()
    local db = self:EnsureDB()
    if db.settings.suppressAtMaxLevel == false then
        return false
    end
    return self:IsPlayerAtMaxLevel()
end

function S:SyncSleepingBagTrackerMaxLevel(isSuppressed)
    local sb = self:GetSleepingBagTrackerAPI()
    if type(sb) ~= "table" then return end
    if (not sb._snuggiesMaxLevelHooked) and type(sb.EvaluateSleepingBagTracker) == "function" then
        local origEval = sb.EvaluateSleepingBagTracker
        sb._snuggiesMaxLevelHooked = true
        sb.EvaluateSleepingBagTracker = function(sbSelf, forceShow, levelOverride, includeLiveBank, forceAutoAdvance)
            if (not forceShow) and S:IsMaxLevelSuppressed() then
                if type(sbSelf.HideSleepingBagNavArrow) == "function" then
                    pcall(sbSelf.HideSleepingBagNavArrow, sbSelf, false)
                end
                if sbSelf.sleepingBagFrame and sbSelf.sleepingBagFrame.IsShown and sbSelf.sleepingBagFrame:IsShown() then
                    sbSelf.sleepingBagFrame:Hide()
                end
                return false, "max_level"
            end
            return origEval(sbSelf, forceShow, levelOverride, includeLiveBank, forceAutoAdvance)
        end
    end
    if isSuppressed then
        sb.sleepingBagSessionDismissed = true
        sb._snuggiesMaxLevelDismissed = true
        if type(sb.HideSleepingBagNavArrow) == "function" then
            pcall(sb.HideSleepingBagNavArrow, sb, false)
        end
        if sb.sleepingBagFrame and sb.sleepingBagFrame.IsShown and sb.sleepingBagFrame:IsShown() then
            sb.sleepingBagFrame:Hide()
        end
    elseif sb._snuggiesMaxLevelDismissed then
        sb._snuggiesMaxLevelDismissed = false
        sb.sleepingBagSessionDismissed = false
    end
end

function S:ShouldShowSleepingBagQuestCTA()
    if self:IsPlayerAtMaxLevel() or self:IsMaxLevelSuppressed() then
        return false
    end
    if self:HasSleepingBagInBags() then
        return false
    end
    local lv = self:GetPlayerLevel()
    if lv < 14 then
        return false
    end
    local sb = self:GetSleepingBagTrackerAPI()
    if not sb then
        return false
    end
    if type(sb.ShouldShowSleepingBagTracker) == "function" then
        local ok, _, reason = pcall(sb.ShouldShowSleepingBagTracker, sb)
        if ok and reason == "owned" then
            return false
        end
    end
    return true
end

function S:OpenSleepingBagQuestTracker(subCmd)
    local sb = self:GetSleepingBagTrackerAPI()
    if not sb then
        self:Print("Sleeping Bag Quest Tracker module is not loaded.")
        return
    end
    if type(sb.HandleSleepingBagSlash) == "function" then
        pcall(sb.HandleSleepingBagSlash, sb, subCmd or "")
    elseif type(sb.EvaluateSleepingBagTracker) == "function" then
        pcall(sb.EvaluateSleepingBagTracker, sb, true, nil, false, true)
    end
end

-- Auto-handoff from SleepingBagTracker when Cozy Sleeping Bag (211527) is looted/completed!
function S:OnSleepingBagQuestOwned()
    self:SyncAutoHostMode(true)
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

-- ============================================================
-- Blizzard State Guards (Capital Cities, Combat, LFG, Instance, Party, Auras)
-- FU-126: Authoritative Capital City Auto-Shutoff (Horde & Alliance Parity)
--   * Detects all 8 WoW: Forever (1.60.1 / Interface 16001) Capital Cities via uiMapID
--     (walking parentMapID up to 4 hops for micro-areas like Cleft of Shadow 86 -> 85)
--     AND exact normalized GetRealZoneText() / GetZoneText() lookup.
--   * NEVER substring-matches "city": Forever dungeons "City of Dalaran" (Lv 33-52) and
--     "The Drowned City" (Lv 40), plus non-capital world inns ("The Crossroads",
--     "Goldshire", "Booty Bay", "Gadgetzan", "Razor Hill", "Brill", etc.) stay ON!
-- ============================================================

local CAPITAL_CITY_MAP_IDS = {
    -- Horde Capital Cities
    [1454] = "Orgrimmar",
    [85]   = "Orgrimmar",
    [86]   = "Orgrimmar",       -- Cleft of Shadow micro-map
    [1456] = "Thunder Bluff",
    [88]   = "Thunder Bluff",
    [1458] = "Undercity",
    [90]   = "Undercity",
    [1954] = "Silvermoon City",
    [110]  = "Silvermoon City",
    -- Alliance Capital Cities
    [1453] = "Stormwind City",
    [84]   = "Stormwind City",
    [1455] = "Ironforge",
    [87]   = "Ironforge",
    [1457] = "Darnassus",
    [89]   = "Darnassus",
    [1947] = "The Exodar",
    [103]  = "The Exodar",
}

local CAPITAL_CITY_NAMES = {
    -- Horde Capital Cities
    ["orgrimmar"]       = "Orgrimmar",
    ["thunder bluff"]   = "Thunder Bluff",
    ["undercity"]       = "Undercity",
    ["silvermoon city"] = "Silvermoon City",
    -- Alliance Capital Cities
    ["stormwind city"]  = "Stormwind City",
    ["stormwind"]       = "Stormwind City",
    ["ironforge"]       = "Ironforge",
    ["darnassus"]       = "Darnassus",
    ["the exodar"]      = "The Exodar",
    ["exodar"]          = "The Exodar",
}

function S:IsInCapitalCity()
    if C_Map and type(C_Map.GetBestMapForUnit) == "function" then
        local okM, rawMapID = pcall(C_Map.GetBestMapForUnit, "player")
        local curID, isSec = SafeUnwrapNumber(okM and rawMapID or nil, nil)
        if (not isSec) and curID and curID > 0 then
            local directCity = CAPITAL_CITY_MAP_IDS[curID]
            if directCity then
                return true, directCity
            end
            if type(C_Map.GetMapInfo) == "function" then
                for _ = 1, 4 do
                    local okInfo, info = pcall(C_Map.GetMapInfo, curID)
                    if (not okInfo) or type(info) ~= "table" then
                        break
                    end
                    local rawMapName = SafeUnwrapString(info.name, nil)
                    if rawMapName and rawMapName ~= "" then
                        local normMapName = str_lower(Trim(rawMapName))
                        local byMapName = CAPITAL_CITY_NAMES[normMapName]
                        if byMapName then
                            return true, byMapName
                        end
                    end
                    local parentID, pSec = SafeUnwrapNumber(info.parentMapID, nil)
                    if pSec or (not parentID) or parentID <= 0 or parentID == curID then
                        break
                    end
                    local parentCity = CAPITAL_CITY_MAP_IDS[parentID]
                    if parentCity then
                        return true, parentCity
                    end
                    curID = parentID
                end
            end
        end
    end

    local rawZone = nil
    if type(GetRealZoneText) == "function" then
        local okRZ, rz = pcall(GetRealZoneText)
        local cleanRZ = SafeUnwrapString(okRZ and rz or nil, nil)
        if cleanRZ and Trim(cleanRZ) ~= "" then
            rawZone = cleanRZ
        end
    end
    if (not rawZone) and type(GetZoneText) == "function" then
        local okGZ, gz = pcall(GetZoneText)
        local cleanGZ = SafeUnwrapString(okGZ and gz or nil, nil)
        if cleanGZ and Trim(cleanGZ) ~= "" then
            rawZone = cleanGZ
        end
    end
    if rawZone then
        local normZone = str_lower(Trim(rawZone))
        local byZoneName = CAPITAL_CITY_NAMES[normZone]
        if byZoneName then
            return true, byZoneName
        end
    end

    return false, nil
end

function S:ClearSelfHostMark()
    -- ERR-065 Guardrail: Zero direct Lua SetRaidTarget() calls (protected / ADDON_ACTION_BLOCKED on Interface 16001).
    -- Clears Snuggies's self-diamond ownership & pending clear toast cleanly with zero city popups.
    self._hostDiamondApplied = false
    self._manualHostDiamondArmed = false
    self._wasHostingDiamond = false
    self._wasInSleepingBag = false
    self._diamondClearedOnBagExit = false
    self._pendingClearDiamond = false
    self._pendingClearReason = nil
end

function S:HideAndDisarmCapitalCityUI()
    if self.statusPill and self.statusPill.Hide then
        self.statusPill:Hide()
    end
    if self.miniBanner and self.miniBanner.Hide then
        self.miniBanner:Hide()
    end
    local tf = self.toastFrame
    if tf then
        tf._useSecurePrimary = false
        tf._securePrimaryLabel = nil
        tf._securePrimaryMacro = nil
        tf._rawHostMacro = nil
        tf._rawClearMacro = nil
        if tf.IsShown and tf:IsShown() then
            local tfProtected = false
            if type(tf.IsProtected) == "function" then
                local okP, prot = pcall(tf.IsProtected, tf)
                if okP and prot then tfProtected = true end
            end
            if tfProtected and InCombat() then
                self._pendingCapitalCityDisarm = true
            else
                tf:Hide()
            end
        end
    end
    if InCombat() then
        self._pendingCapitalCityDisarm = true
        self:SyncSecureActionOverlays(true)
    else
        self._pendingCapitalCityDisarm = false
        self:SyncSecureActionOverlays()
    end
end

function S:UpdateCapitalCityState()
    local inCity, cityName = self:IsInCapitalCity()
    local wasInCity = (self._inCapitalCity == true)
    if inCity then
        self._inCapitalCity = true
        self._capitalCityName = cityName
        self._pendingCapitalCityResume = false
        -- Turn Snuggies OFF automatically inside Capital Cities without destroying saved outdoor db.settings.hostEnabled
        self._manualHostOverride = false
        self.bagDownUntil = 0
        self.hostedCurrentGroup = false
        self._inSnuggiesParty = false
        self._pendingPostCombatSayMode = nil
        self._hostToastDismissed = false
        self._fullNotifiedThisCamp = false
        self._stackBaselineInit = false
        self._raidWarnMilestones = {}
        self._stackJokeSent = {}
        self._wrapUpJokeSent = false
        self._refreshCampDone = false
        self:CancelBagExpiryTimer()
        self:CancelHostNudgeTimers()
        self:CancelRefreshCampTimers()
        self:ClearSelfHostMark()
        self:HideAndDisarmCapitalCityUI()
        if self.mainFrame and self.mainFrame:IsShown() then
            self:RefreshMainUI()
        end
        return true, cityName
    end

    self._inCapitalCity = false
    self._capitalCityName = nil
    self._pendingCapitalCityDisarm = false
    if wasInCity or self._pendingCapitalCityResume then
        if self:IsMaxLevelSuppressed() then
            self._pendingCapitalCityResume = false
            self:UpdateMaxLevelState()
            return false, nil
        end
        if InCombat() then
            self._pendingCapitalCityResume = true
            if self.mainFrame and self.mainFrame:IsShown() then
                self:RefreshMainUI()
            end
        else
            self._pendingCapitalCityResume = false
            self._stackBaselineInit = false
            self._lastBagHostState = nil
            self:SyncAutoHostMode(false)
            self:EvaluatePlayerBuffs()
            self:SyncSecureActionOverlays()
            if self.mainFrame and self.mainFrame:IsShown() then
                self:RefreshMainUI()
            end
        end
    end
    return false, nil
end

function S:HideAndDisarmMaxLevelUI()
    if self.statusPill and self.statusPill.Hide then
        self.statusPill:Hide()
    end
    if self.miniBanner and self.miniBanner.Hide then
        self.miniBanner:Hide()
    end
    local tf = self.toastFrame
    if tf then
        tf._useSecurePrimary = false
        tf._securePrimaryLabel = nil
        tf._securePrimaryMacro = nil
        tf._rawHostMacro = nil
        tf._rawClearMacro = nil
        if tf.IsShown and tf:IsShown() then
            local tfProtected = false
            if type(tf.IsProtected) == "function" then
                local okP, prot = pcall(tf.IsProtected, tf)
                if okP and prot then tfProtected = true end
            end
            if tfProtected and InCombat() then
                self._pendingMaxLevelDisarm = true
            else
                tf:Hide()
            end
        end
    end
    self:SyncSleepingBagTrackerMaxLevel(true)
    if InCombat() then
        self._pendingMaxLevelDisarm = true
        self:SyncSecureActionOverlays(true)
    else
        self._pendingMaxLevelDisarm = false
        self:SyncSecureActionOverlays()
    end
end

function S:UpdateMaxLevelState()
    local suppressed = self:IsMaxLevelSuppressed()
    local wasSuppressed = (self._atMaxLevelSuppressed == true)
    if suppressed then
        self._atMaxLevelSuppressed = true
        self._pendingMaxLevelResume = false
        -- Suppress all automatic Snuggies prompts/hosting/timers at Level 60 without wiping saved settings
        self._manualHostOverride = false
        self.bagDownUntil = 0
        self.hostedCurrentGroup = false
        self._inSnuggiesParty = false
        self._pendingPostCombatSayMode = nil
        self._hostToastDismissed = false
        self._fullNotifiedThisCamp = false
        self._stackBaselineInit = false
        self._raidWarnMilestones = {}
        self._stackJokeSent = {}
        self._wrapUpJokeSent = false
        self._refreshCampDone = false
        self:CancelBagExpiryTimer()
        self:CancelHostNudgeTimers()
        self:CancelRefreshCampTimers()
        self:ClearSelfHostMark()
        self:HideAndDisarmMaxLevelUI()
        if self.mainFrame and self.mainFrame:IsShown() then
            self:RefreshMainUI()
        end
        return true
    end

    self._atMaxLevelSuppressed = false
    self._pendingMaxLevelDisarm = false
    self:SyncSleepingBagTrackerMaxLevel(false)
    if wasSuppressed or self._pendingMaxLevelResume then
        if self:IsInCapitalCity() then
            self._pendingMaxLevelResume = false
            self:UpdateCapitalCityState()
        elseif InCombat() then
            self._pendingMaxLevelResume = true
            if self.mainFrame and self.mainFrame:IsShown() then
                self:RefreshMainUI()
            end
        else
            self._pendingMaxLevelResume = false
            self._stackBaselineInit = false
            self._lastBagHostState = nil
            self:SyncAutoHostMode(false)
            self:EvaluatePlayerBuffs()
            self:SyncSecureActionOverlays()
            if self.mainFrame and self.mainFrame:IsShown() then
                self:RefreshMainUI()
            end
        end
    end
    return false
end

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
    if self:IsInCapitalCity() then
        return true, "Capital City"
    end
    if self:IsMaxLevelSuppressed() then
        return true, "Level 60 (Max Level)"
    end
    if UnitIsDeadOrGhost then
        local ok, dead = pcall(UnitIsDeadOrGhost, "player")
        if ok and dead then return true, "dead/ghost" end
    end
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
    local count = SafeUnwrapNumber((GetNumGroupMembers and select(2, pcall(GetNumGroupMembers))) or 0, 0)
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
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        return false
    end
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
    -- ERR-107: Respect explicit manual Toggle Host ON (e.g. hosting a Campfire / Tent camp while Sleeping Bag is on CD!)
    if self._manualHostOverride == true then
        return true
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

S.IsHostingActive = S.IsHostActive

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
        self._cachedBagSpellName = str_lower(sName)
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
    local low = str_lower(spellName or "")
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
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    local rawStart, rawDur, rawEn
    if C_Container and C_Container.GetItemCooldown then
        local ok, s, d, e = pcall(C_Container.GetItemCooldown, SLEEPING_BAG_ITEM_ID)
        if ok then rawStart, rawDur, rawEn = s, d, e end
    elseif type(GetItemCooldown) == "function" then
        local ok, s, d, e = pcall(GetItemCooldown, SLEEPING_BAG_ITEM_ID)
        if ok then rawStart, rawDur, rawEn = s, d, e end
    end
    local start, startSec = SafeUnwrapNumber(rawStart, 0)
    local duration, durSec = SafeUnwrapNumber(rawDur, 0)
    local enable, enSec = SafeUnwrapNumber(rawEn, 1)
    if startSec or durSec or start <= 0 or duration < 10 then
        return
    end
    if (not enSec) and rawEn ~= nil and enable == 0 then
        return
    end
    local now = SafeUnwrapNumber((GetTime and GetTime()) or 0, 0)
    -- Only trigger when the Cozy Sleeping Bag cooldown JUST started (within last 3 seconds)
    if math_abs(start - (self._lastBagCooldownStart or 0)) > 1 and (now - start) >= -0.5 and (now - start) <= 3 then
        self._lastBagCooldownStart = start
        self:OnSleepingBagPlaced()
    end
end

-- FU-083: Check if player owns Cozy Sleeping Bag (Item 211527) in bags and it is off cooldown
function S:IsSleepingBagReadyToHost()
    local count = 0
    if C_Item and C_Item.GetItemCount then
        local ok, c = pcall(C_Item.GetItemCount, SLEEPING_BAG_ITEM_ID, false)
        if ok then count = SafeUnwrapNumber(c, 0) end
    elseif type(GetItemCount) == "function" then
        local ok, c = pcall(GetItemCount, SLEEPING_BAG_ITEM_ID, false)
        if ok then count = SafeUnwrapNumber(c, 0) end
    end
    if count <= 0 then
        return false, false, 0
    end

    local rawStart, rawDur, rawEn
    if C_Container and C_Container.GetItemCooldown then
        local ok, s, d, e = pcall(C_Container.GetItemCooldown, SLEEPING_BAG_ITEM_ID)
        if ok then rawStart, rawDur, rawEn = s, d, e end
    elseif type(GetItemCooldown) == "function" then
        local ok, s, d, e = pcall(GetItemCooldown, SLEEPING_BAG_ITEM_ID)
        if ok then rawStart, rawDur, rawEn = s, d, e end
    end

    local start, startSec = SafeUnwrapNumber(rawStart, 0)
    local duration, durSec = SafeUnwrapNumber(rawDur, 0)
    local enable, enSec = SafeUnwrapNumber(rawEn, 1)
    local now = SafeUnwrapNumber((GetTime and GetTime()) or 0, 0)
    local cdRemaining = 0
    if (not startSec) and (not durSec) and start > 0 and duration > 1.5 then
        cdRemaining = math_max(0, (start + duration) - now)
    end
    if (not enSec) and rawEn ~= nil and enable == 0 then
        return false, true, cdRemaining
    end
    local isReady = (cdRemaining <= 0)
    return isReady, true, cdRemaining
end

-- FU-089: Native client-side Raid Warning banner + optional chime (100% TOS-safe, works in/out of combat)
function S:ShowRaidWarning(msg, playSound)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    if type(msg) ~= "string" or msg == "" then return end
    local db = self:EnsureDB()
    if db.settings.raidWarningAlerts == false then return end
    if type(RaidNotice_AddMessage) == "function" and RaidWarningFrame then
        local colorInfo = (ChatTypeInfo and ChatTypeInfo["RAID_WARNING"]) or { r = 1.0, g = 0.28, b = 0.0 }
        pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, colorInfo)
    end
    if playSound ~= false and type(PlaySound) == "function" then
        local soundID = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959
        pcall(PlaySound, soundID, "Master")
    end
end

-- FU-089: Auto-toggle Host Mode (whisper auto-invite) vs. Ask Mode from Cozy Sleeping Bag (211527) ownership & CD.
-- Critical Host Lock Guard: NEVER drops Host Mode while own bag is actively down (bagDownUntil), hosting current group,
-- or explicitly toggled ON by the user (_manualHostOverride)!
function S:SyncAutoHostMode(forceSync)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    local db = self:EnsureDB()
    if db.settings.autoToggleHostByBag == false then return end
    local isReady, hasBag, cdRem = self:IsSleepingBagReadyToHost()
    local hostLocked = (time() <= (self.bagDownUntil or 0))
        or (self.hostedCurrentGroup == true)
        or (self._manualHostOverride == true and db.settings.hostEnabled == true)
    local wantHost = isReady or hostLocked

    if (not forceSync) and self._lastBagHostState == wantHost then
        return
    end
    local prevState = self._lastBagHostState
    self._lastBagHostState = wantHost

    if db.settings.hostEnabled ~= wantHost then
        db.settings.hostEnabled = wantHost
        if prevState ~= nil or forceSync then
            if wantHost then
                self:Print("Auto-Mode: |cff00ff00HOSTING ON|r (Cozy Sleeping Bag ready -- whisper auto-invite active!)")
            elseif hasBag and cdRem > 0 then
                self:Print(str_format("Auto-Mode: |cfff5a623ASK MODE|r (Cozy Sleeping Bag on CD: %dm -- whisper auto-invite paused).", math_max(1, math_ceil(cdRem / 60))))
            else
                self:Print("Auto-Mode: |cfff5a623ASK MODE|r (no Cozy Sleeping Bag off cooldown -- whisper auto-invite paused).")
            end
        end
        if self.mainFrame and self.mainFrame:IsShown() then
            self:RefreshMainUI()
        end
    end
end

-- FU-084: Advisory-only Camp Party PvP Flag Mismatch & Manual PvP Toggle check (Horde & Alliance parity).
-- Strictly advisory: NEVER calls SetPVP() automatically!
function S:GetCampPvPMismatchInfo()
    local pvpDesired = false
    if type(GetPVPDesired) == "function" then
        local ok, val = pcall(GetPVPDesired)
        if ok and val then pvpDesired = true end
    end
    local playerPvP = false
    if type(UnitIsPVP) == "function" then
        local ok, val = pcall(UnitIsPVP, "player")
        if ok and val then playerPvP = true end
    end

    local mismatched = {}
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
    if inParty and type(UnitIsPVP) == "function" then
        for i = 1, 4 do
            local unit = "party" .. i
            if UnitExists and UnitExists(unit) then
                local connected = (not UnitIsConnected) or UnitIsConnected(unit)
                if connected then
                    local ok, memberPvP = pcall(UnitIsPVP, unit)
                    local mFlag = (ok and memberPvP) and true or false
                    if mFlag ~= playerPvP then
                        local mName = (UnitName and UnitName(unit)) or unit
                        tinsert(mismatched, StripRealm(mName))
                    end
                end
            end
        end
    end
    if #mismatched > 1 then
        tsort(mismatched)
    end
    local hasIssue = pvpDesired or (#mismatched > 0)
    return hasIssue, pvpDesired, playerPvP, mismatched
end

function S:CheckCampPvPMismatch(forcePrint)
    local db = self:EnsureDB()
    if (not forcePrint) and (self:IsInCapitalCity() or self:IsMaxLevelSuppressed()) then
        return false
    end
    if (not forcePrint) and db.settings.pvpMismatchWarning == false then
        return false
    end
    if (not forcePrint) and self:IsAutoPaused() then
        return false
    end

    local hasIssue, pvpDesired, playerPvP, mismatched = self:GetCampPvPMismatchInfo()
    if not hasIssue then
        if forcePrint then
            self:Print(str_format(
                "PvP Camp Check: |cff00ff00All Clear|r (Your Flag: %s | Manual Toggle: Disabled | Zero party mismatches).",
                playerPvP and "PvP" or "Non-PvP"
            ))
        end
        return false
    end

    local nowTs = time()
    local sig = (pvpDesired and "1" or "0") .. "|" .. (playerPvP and "1" or "0") .. "|" .. tconcat(mismatched, ",")
    if (not forcePrint) and self._lastPvPWarnSig == sig and (nowTs - (self._lastPvPWarnAt or 0)) < self.PVP_WARN_COOLDOWN then
        return true
    end
    self._lastPvPWarnSig = sig
    self._lastPvPWarnAt = nowTs

    if #mismatched > 0 then
        self:Print(str_format(
            "|cffff5555PvP flag mismatch|r with %s (You: %s | PvP Toggle: %s)! Set Player vs. Player back to |cff00ff00Disabled|r (the default setting -- even on PvP servers!) via portrait right-click or |cfff5a623/pvp|r so everyone can share the Cozy Sleeping Bag.",
            tconcat(mismatched, ", "),
            playerPvP and "Flagged" or "Unflagged",
            pvpDesired and "Enabled" or "Disabled"
        ))
    else
        self:Print(
            "|cffffaa00PvP flag mismatch risk!|r Your Player vs. Player toggle is manually |cffff5555Enabled|r -- set Player vs. Player back to |cff00ff00Disabled|r (the default setting -- even on PvP servers!) via portrait right-click or |cfff5a623/pvp|r so everyone can share the Cozy Sleeping Bag."
        )
    end
    return true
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
    local count = SafeUnwrapNumber((GetNumGroupMembers and select(2, pcall(GetNumGroupMembers))) or 0, 0)
    return count < 5
end

function S:GetAuraTooltipText(unit, index, auraInstanceID)
    if C_TooltipInfo and C_TooltipInfo.GetUnitBuffByAuraInstanceID and auraInstanceID then
        local ok, info = pcall(C_TooltipInfo.GetUnitBuffByAuraInstanceID, unit, auraInstanceID)
        if ok and type(info) == "table" and type(info.lines) == "table" then
            local parts = {}
            for li = 1, math_min(4, #info.lines) do
                local line = info.lines[li]
                if type(line) == "table" and type(line.leftText) == "string" and line.leftText ~= "" then
                    tinsert(parts, line.leftText)
                end
            end
            if #parts > 0 then
                return str_lower(tconcat(parts, " "))
            end
        end
    end

    if type(CreateFrame) ~= "function" or not WorldFrame then
        return ""
    end
    local tip = self._buffScanTip
    if not tip then
        local ok, created = pcall(CreateFrame, "GameTooltip", "SnuggiesBuffScanTip", nil, "GameTooltipTemplate")
        if ok and created then
            tip = created
            self._buffScanTip = tip
        else
            return ""
        end
    end
    pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE")
    pcall(tip.ClearLines, tip)
    local okSet = pcall(tip.SetUnitBuff, tip, unit, index)
    if not okSet then return "" end
    local parts = {}
    for li = 1, 4 do
        local fs = _G["SnuggiesBuffScanTipTextLeft" .. li]
        if fs and fs.GetText then
            local okTxt, txt = pcall(fs.GetText, fs)
            if okTxt and type(txt) == "string" and txt ~= "" then
                tinsert(parts, txt)
            end
        end
    end
    if #parts > 0 then
        return str_lower(tconcat(parts, " "))
    end
    return ""
end

local function ExtractPercentFromText(text)
    if type(text) ~= "string" or text == "" then return 0 end
    -- Prefer a percentage explicitly tied to XP / experience / rested wording
    local pct = text:match("(%d+)%%[^%.]-experience")
        or text:match("experience[^%.]-(%d+)%%")
        or text:match("(%d+)%%[^%.]-xp")
        or text:match("xp[^%.]-(%d+)%%")
        or text:match("(%d+)%%[^%.]-rested")
        or text:match("rested[^%.]-(%d+)%%")
        or text:match("(%d+)%%")
    return tonumber(pct) or 0
end

function S:ScanUnitBuffs(unit)
    local hasCampfire = false
    local hasTent = false
    local tentXPPercent = 0
    local tentName = nil
    local bagStacks = 0
    local bagRemaining = 0
    local bagExpiration = 0
    local hasBagBuff = false
    local inSleepingBag = false
    local hasBonusXP = false
    local now = (GetTime and GetTime()) or 0
    local getAuraByIdx = (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) or nil
    local unitBuffFn = (not getAuraByIdx and type(UnitBuff) == "function") and UnitBuff or nil

    local rawGroupCount = SafeUnwrapNumber((GetNumGroupMembers and select(2, pcall(GetNumGroupMembers))) or 0, 0)
    local isRaid = (IsInRaid and IsInRaid()) and true or false
    local partySize = (rawGroupCount == 0) and 1 or rawGroupCount
    local openSlots = isRaid and 0 or math_max(0, 5 - partySize)

    local info = self._buffInfoCache
    if type(info) ~= "table" then
        info = {}
        self._buffInfoCache = info
    end

    if not getAuraByIdx and not unitBuffFn then
        info.hasCampfire = false
        info.hasTent = false
        info.tentXPPercent = 0
        info.tentName = nil
        info.bagStacks = 0
        info.bagRemaining = 0
        info.bagExpiration = 0
        info.hasBagBuff = false
        info.inSleepingBag = false
        info.hasSleepingBag = false
        info.hasBonusXP = false
        info.partySize = partySize
        info.openSlots = openSlots
        return false, 0, 0, false, false, info
    end

    for i = 1, 40 do
        local name, applications, expirationTime, spellID, auraInstanceID, auraPoints
        if getAuraByIdx then
            local ok, aura = pcall(getAuraByIdx, unit, i, "HELPFUL")
            if not ok or not aura then break end
            name = SafeUnwrapString(aura.name, nil)
            applications = SafeUnwrapNumber(aura.applications, 0)
            expirationTime = SafeUnwrapNumber(aura.expirationTime, 0)
            spellID = SafeUnwrapNumber(aura.spellId, nil)
            auraInstanceID = SafeUnwrapNumber(aura.auraInstanceID, nil)
            auraPoints = aura.points
        else
            local ok, bName, _, bCount, _, _, bExp, _, _, _, bSpellID = pcall(unitBuffFn, unit, i)
            if not ok or not bName then break end
            name = SafeUnwrapString(bName, nil)
            applications = SafeUnwrapNumber(bCount, 0)
            expirationTime = SafeUnwrapNumber(bExp, 0)
            spellID = SafeUnwrapNumber(bSpellID, nil)
        end

        if type(name) == "string" then
            local low = str_lower(name)
            if str_find(low, "-", 1, true) or str_find(low, "_", 1, true) then
                low = str_gsub(low, "[%-_]+", " ")
            end
            local isBagBuffSpell = spellID and SLEEPING_BAG_BUFF_SPELL_IDS[spellID] or false
            local isBagTrackAura = spellID and SLEEPING_BAG_AURA_SPELL_IDS[spellID] or false

            if str_find(low, "cozy fire", 1, true) or str_find(low, "campfire", 1, true) or str_find(low, "camp fire", 1, true) then
                hasCampfire = true
            end

            -- Tent XP% detection via safe name + hidden scan-tooltip text (zero hardcoded unverified spell IDs)
            local nameLooksTent = str_find(low, "tent", 1, true)
                or str_find(low, "canopy", 1, true)
                or str_find(low, "sheltered", 1, true)
                or str_find(low, "shelter", 1, true)
            local nameLooksCozyOrXP = nameLooksTent
                or str_find(low, "camp", 1, true)
                or str_find(low, "rested", 1, true)
                or str_find(low, "experience", 1, true)
                or str_find(low, "xp", 1, true)
                or str_find(low, "cozy", 1, true)

            if nameLooksTent then
                hasTent = true
                tentName = tentName or name
                local pct = ExtractPercentFromText(low)
                if pct == 0 then
                    local tipText = self:GetAuraTooltipText(unit, i, auraInstanceID)
                    pct = ExtractPercentFromText(tipText)
                end
                if pct == 0 and type(auraPoints) == "table" then
                    for pi = 1, #auraPoints do
                        local pv = tonumber(auraPoints[pi])
                        if pv and pv > 0 and pv <= 500 then
                            pct = math_floor(pv + 0.5)
                            break
                        end
                    end
                end
                if pct > tentXPPercent then
                    tentXPPercent = pct
                end
            elseif nameLooksCozyOrXP and (not isBagBuffSpell) and (not isBagTrackAura) then
                local tipText = self:GetAuraTooltipText(unit, i, auraInstanceID)
                if tipText ~= "" and str_find(tipText, "tent", 1, true) then
                    hasTent = true
                    tentName = tentName or name
                    local pct = ExtractPercentFromText(tipText)
                    if pct > tentXPPercent then
                        tentXPPercent = pct
                    end
                end
            end

            if isBagTrackAura or str_find(low, "sleeping bag", 1, true) or str_find(low, "cozy sleeping", 1, true) then
                inSleepingBag = true
            end
            if str_find(low, "bonus experience", 1, true) or str_find(low, "bonus xp", 1, true) or str_find(low, "student fodder", 1, true) or str_find(low, "discoverer", 1, true) then
                hasBonusXP = true
            end
            if (not isBagTrackAura) and (isBagBuffSpell or str_find(low, "well rested", 1, true) or str_find(low, "sleeping bag", 1, true) or str_find(low, "cozy sleeping", 1, true)) then
                hasBagBuff = true
                local st = tonumber(applications) or 0
                if st < 1 then st = 1 end
                local exp = tonumber(expirationTime) or 0
                local rem = (exp > now) and (exp - now) or 0
                if st > bagStacks or (st == bagStacks and rem > bagRemaining) then
                    bagStacks = st
                    bagRemaining = rem
                    bagExpiration = exp
                end
            end
        end
    end

    local nearCamp = hasCampfire or hasTent
    info.hasCampfire = hasCampfire
    info.hasTent = hasTent
    info.tentXPPercent = tentXPPercent
    info.tentName = tentName
    info.bagStacks = bagStacks
    info.bagRemaining = bagRemaining
    info.bagExpiration = bagExpiration
    info.hasBagBuff = hasBagBuff
    info.inSleepingBag = inSleepingBag
    info.hasSleepingBag = (bagStacks > 0) or inSleepingBag
    info.hasBonusXP = hasBonusXP
    info.partySize = partySize
    info.openSlots = openSlots

    return nearCamp, bagStacks, bagRemaining, inSleepingBag, hasBonusXP, info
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

function S:BroadcastSelfStats(whisperTarget, forceManual)
    if self:IsInCapitalCity() then return end
    if (not forceManual) and self:IsMaxLevelSuppressed() then return end
    local db = self:EnsureDB()
    local playerKey, displayName, realm = GetPlayerKey()
    local faction = GetPlayerFaction()
    if faction ~= "Horde" and faction ~= "Alliance" then return end
    local entry = self:GetOrCreateLeaderEntry(faction, playerKey, displayName, realm)
    local payload = str_format(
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
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    local db = self:EnsureDB()
    local payload = "CLAIM|" .. str_lower(targetShort or "")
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
    if self:IsInCapitalCity() then return end
    if IsSecretValueSafe(prefix) or IsSecretValueSafe(message) or IsSecretValueSafe(sender) then return end
    if prefix ~= self.PREFIX or type(message) ~= "string" then return end
    local _, myName = GetPlayerKey()
    if StripRealm(sender or "") == myName then return end

    local kind, a, b, c, d, e, f, g = strsplit("|", message)
    if kind ~= "STAT" and self:IsMaxLevelSuppressed() then return end
    if kind == "STAT" then
        local faction = a
        local dispName = b
        local realm = c or "Forever"
        if (faction == "Horde" or faction == "Alliance") and dispName and dispName ~= "" then
            local key = dispName .. "-" .. realm
            local entry = self:GetOrCreateLeaderEntry(faction, key, dispName, realm)
            entry.hosted = math_max(tonumber(entry.hosted) or 0, tonumber(d) or 0)
            entry.invitesSent = math_max(tonumber(entry.invitesSent) or 0, tonumber(e) or 0)
            entry.redirects = math_max(tonumber(entry.redirects) or 0, tonumber(f) or 0)
            entry.buffRefreshes = math_max(tonumber(entry.buffRefreshes) or 0, tonumber(g) or 0)
            entry.lastSeen = time()
            if self.mainFrame and self.mainFrame:IsShown() then
                self:RefreshMainUI()
            end
        end
    elseif kind == "CLAIM" and a and a ~= "" then
        self.claimedRequests[str_lower(a)] = time() + self.CLAIM_WINDOW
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
                    "Invite " .. str_sub(targetShort, 1, 16),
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
                tinsert(list, {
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

    tsort(list, function(x, y)
        if x.score ~= y.score then return x.score > y.score end
        if x.hosted ~= y.hosted then return x.hosted > y.hosted end
        return tostring(x.name) < tostring(y.name)
    end)
    return list
end

-- ============================================================
-- ERR-103: UIParent-Parented Secure Action Overlays
-- Zero implicit parent protection -- SnuggiesToastFrame & SnuggiesMainFrame contain NO
-- SecureActionButtonTemplate descendants, so both windows open / close / drag freely IN COMBAT.
-- Each real click is received by a lazily-built UIParent-parented secure overlay that is
-- anchored exactly over a plain UIPanelButtonTemplate "slot" button, only out of combat,
-- and hidden by a "[combat] hide; show" visibility state driver (no Lua taint).
-- (Same pattern as ForeverPort ERR-100.)
-- ============================================================

local function RegisterSpecialFrame(name)
    if type(UISpecialFrames) ~= "table" then return end
    for i = 1, #UISpecialFrames do
        if UISpecialFrames[i] == name then return end
    end
    tinsert(UISpecialFrames, name)
end

local function SetOverlayStateDriver(btn, active)
    if not btn then return end
    if active then
        if not btn._hasStateDriver then
            if RegisterStateDriver then
                pcall(RegisterStateDriver, btn, "visibility", "[combat] hide; show")
            end
            btn._hasStateDriver = true
        end
    else
        -- ERR-107: Unconditionally unregister visibility state driver so a window closed during combat
        -- can never leave a "[combat] hide; show" driver alive to resurrect an orphan /s button on PLAYER_REGEN_ENABLED!
        if UnregisterStateDriver then
            pcall(UnregisterStateDriver, btn, "visibility")
        end
        btn._hasStateDriver = false
    end
end

local function QueryActionButtonUseKeyDown()
    if type(GetCVarBool) == "function" then
        local ok, val = pcall(GetCVarBool, "ActionButtonUseKeyDown")
        if ok and val ~= nil then
            return val and true or false
        end
    end
    if C_CVar and type(C_CVar.GetCVarBool) == "function" then
        local ok, val = pcall(C_CVar.GetCVarBool, "ActionButtonUseKeyDown")
        if ok and val ~= nil then
            return val and true or false
        end
    end
    if type(GetCVar) == "function" then
        local ok, raw = pcall(GetCVar, "ActionButtonUseKeyDown")
        if ok and raw ~= nil then
            return (tostring(raw) == "1" or tostring(raw) == "true")
        end
    end
    return false
end

local function ShouldFireOnEdge(btn, down)
    local fireDown
    if btn and btn.GetAttribute then
        local useKD = btn:GetAttribute("useOnKeyDown")
        if useKD ~= nil then
            fireDown = (useKD == true or useKD == 1) and true or false
        end
    end
    if fireDown == nil then
        fireDown = QueryActionButtonUseKeyDown()
    end
    return ((down and true or false) == fireDown)
end

local function CreateUIParentSecureButton(globalName, labelText)
    if InCombat() then return nil end
    local btn = CreateFrame("Button", globalName, UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    -- ERR-045 + ERR-107: Keep strictly in HIGH strata (NEVER DIALOG where StaticPopup1 lives!) with SetToplevel(true)
    btn:SetFrameStrata("HIGH")
    if btn.SetToplevel then btn:SetToplevel(true) end
    btn:RegisterForClicks("AnyDown", "AnyUp")
    btn:SetAttribute("useOnKeyDown", QueryActionButtonUseKeyDown())
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("type1", "macro")
    btn:SetAttribute("macrotext", "")
    btn:SetAttribute("macrotext1", "")
    if labelText then btn:SetText(labelText) end
    btn:Hide()
    return btn
end

local function StoreOverlaySig(btn, slot, win)
    local sg = btn._sig
    if not sg then
        sg = {}
        btn._sig = sg
    end
    sg[1] = slot.GetLeft and slot:GetLeft() or nil
    sg[2] = slot.GetBottom and slot:GetBottom() or nil
    sg[3] = slot.GetWidth and slot:GetWidth() or nil
    sg[4] = slot.GetHeight and slot:GetHeight() or nil
    sg[5] = (slot.GetEffectiveScale and slot:GetEffectiveScale()) or 1
    sg[6] = (slot.GetFrameLevel and slot:GetFrameLevel()) or 0
    sg[7] = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    sg[8] = (win and win.GetFrameLevel and win:GetFrameLevel()) or 0
end

local function OverlaySigChanged(btn, slot, win)
    local sg = btn._sig
    if not sg then return true end
    if sg[1] ~= (slot.GetLeft and slot:GetLeft() or nil) then return true end
    if sg[2] ~= (slot.GetBottom and slot:GetBottom() or nil) then return true end
    if sg[3] ~= (slot.GetWidth and slot:GetWidth() or nil) then return true end
    if sg[4] ~= (slot.GetHeight and slot:GetHeight() or nil) then return true end
    if sg[5] ~= ((slot.GetEffectiveScale and slot:GetEffectiveScale()) or 1) then return true end
    local slotLvl = (slot.GetFrameLevel and slot:GetFrameLevel()) or 0
    local winLvl = (win and win.GetFrameLevel and win:GetFrameLevel()) or 0
    if sg[6] ~= slotLvl then return true end
    if sg[7] ~= ((UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1) then return true end
    if sg[8] ~= winLvl then return true end
    local btnLvl = (btn.GetFrameLevel and btn:GetFrameLevel()) or 0
    if btnLvl < math_min(9000, math_max(winLvl, slotLvl) + 30) then return true end
    if btn.GetAttribute and btn:GetAttribute("useOnKeyDown") ~= QueryActionButtonUseKeyDown() then return true end
    return false
end

local function AnchorOverlayToSlot(btn, win, slot)
    if not btn or not win or not slot then return end
    local strata = (win.GetFrameStrata and win:GetFrameStrata()) or "HIGH"
    if strata == "DIALOG" or strata == "FULLSCREEN" or strata == "FULLSCREEN_DIALOG" or strata == "TOOLTIP" then
        strata = "HIGH"
    end
    btn:SetFrameStrata(strata)
    local winLvl = (win.GetFrameLevel and win:GetFrameLevel()) or 10
    local slotLvl = (slot.GetFrameLevel and slot:GetFrameLevel()) or 10
    btn:SetFrameLevel(math_min(9000, math_max(winLvl, slotLvl) + 30))
    if btn.SetAttribute then
        btn:SetAttribute("useOnKeyDown", QueryActionButtonUseKeyDown())
    end
    btn:ClearAllPoints()
    local left = slot.GetLeft and slot:GetLeft()
    local bottom = slot.GetBottom and slot:GetBottom()
    local w = slot.GetWidth and slot:GetWidth()
    local h = slot.GetHeight and slot:GetHeight()
    if type(left) == "number" and type(bottom) == "number" and type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
        local sSlot = (slot.GetEffectiveScale and slot:GetEffectiveScale()) or 1
        local sParent = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
        local ratio = (sParent > 0) and (sSlot / sParent) or 1
        btn:SetSize(w * ratio, h * ratio)
        btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * ratio, bottom * ratio)
    else
        btn:SetAllPoints(slot)
        if C_Timer and C_Timer.After and not btn._resyncScheduled then
            btn._resyncScheduled = true
            C_Timer.After(0, function()
                btn._resyncScheduled = nil
                S:SyncSecureActionOverlays()
            end)
        end
    end
    StoreOverlaySig(btn, slot, win)
end

-- Lightweight drift monitor (runs ONLY while an overlay is live, out of combat, 5 Hz):
-- re-anchors an overlay if its slot moved / rescaled / was re-leveled (e.g. toplevel raise or tracker docking).
local overlayLive = {}
local overlayMonitor = nil
local overlayElapsed = 0

local function OverlayMonitorOnUpdate(_, elapsed)
    overlayElapsed = overlayElapsed + (elapsed or 0)
    if overlayElapsed < 0.2 then return end
    overlayElapsed = 0
    if InCombat() then return end
    for i = 1, #overlayLive do
        local e = overlayLive[i]
        if e.btn:IsShown() and not e.win._dragging and OverlaySigChanged(e.btn, e.slot, e.win) then
            S:SyncSecureActionOverlays()
            return
        end
    end
end

local function UpdateOverlayMonitor()
    if #overlayLive > 0 then
        if not overlayMonitor then
            overlayMonitor = CreateFrame("Frame")
            S._overlayMonitor = overlayMonitor
        end
        overlayMonitor:SetScript("OnUpdate", OverlayMonitorOnUpdate)
    elseif overlayMonitor then
        overlayMonitor:SetScript("OnUpdate", nil)
    end
end

-- Keeps the toast's secure primary state (stored on the plain toast frame) and the visual slot in sync;
-- the UIParent secure overlay is only ever touched out of combat.
function S:ApplyToastSecureState(label, macro)
    local f = self.toastFrame
    if not f then return end
    if macro ~= nil then f._securePrimaryMacro = macro end
    if label ~= nil then
        f._securePrimaryLabel = label
        if f.primaryBtn then f.primaryBtn:SetText(label) end
    end
    local btn = self.toastSecureBtn
    if btn and not InCombat() then
        if label ~= nil then btn:SetText(label) end
        if macro ~= nil then
            btn:SetAttribute("macrotext", macro)
            btn:SetAttribute("macrotext1", macro)
        end
    end
end

function S:GetHubHostToggleMacroSpec()
    local curOn = (self:EnsureDB().settings.hostEnabled == true) or (time() <= (self.bagDownUntil or 0))
    if curOn then
        local m = self:GetClearDiamondMacro()
        return m, (m ~= ""), false
    elseif self:CanUseHostDiamondMacro() then
        local m = self:BuildPlayerDiamondMacro(3)
        return m, false, (m ~= "")
    end
    return "", false, false
end

function S:GetHubBagDownMacroSpec()
    local m = self:CanUseHostDiamondMacro() and self:BuildPlayerDiamondMacro(3) or ""
    return m, (m ~= "")
end

function S:EnsureToastSecureBtn()
    if self.toastSecureBtn then return self.toastSecureBtn end
    local btn = CreateUIParentSecureButton("SnuggiesToastSecureBtn")
    if not btn then return nil end

    -- SecureActionButtonTemplate for open-world /say (100% Blizzard hardware-event compliant, zero ADDON_ACTION_BLOCKED)
    -- ERR-107: Syncs useOnKeyDown with ActionButtonUseKeyDown CVar, eagerly pre-arms macrotext, refreshes idempotent
    -- /tm target prefixes before execution, and rotates to the next line strictly ONCE on the active firing edge!
    btn:HookScript("PreClick", function(b, _, down)
        if InCombatLockdown and InCombatLockdown() then return end
        b:SetAttribute("useOnKeyDown", QueryActionButtonUseKeyDown())
        if not ShouldFireOnEdge(b, down) then return end
        local f = S.toastFrame
        if not f then return end
        if f._hostBagClick then
            local m = S:WithHostDiamondMacro("/use item:" .. SLEEPING_BAG_ITEM_ID)
            b:SetAttribute("macrotext", m)
            b:SetAttribute("macrotext1", m)
        elseif f._rotateHostInvite then
            local rawM = f._rawHostMacro
            if type(rawM) == "string" and rawM ~= "" then
                local m = S:WithHostDiamondMacro(rawM)
                b:SetAttribute("macrotext", m)
                b:SetAttribute("macrotext1", m)
            end
        elseif f._clearDiamondClick then
            local m = S:GetClearDiamondMacro()
            b:SetAttribute("macrotext", m)
            b:SetAttribute("macrotext1", m)
        elseif f._clearDiamondPrefix then
            local rawM = f._rawClearMacro
            if type(rawM) == "string" and rawM ~= "" then
                local m = S:WithClearDiamondMacro(rawM)
                b:SetAttribute("macrotext", m)
                b:SetAttribute("macrotext1", m)
            end
        end
    end)
    btn:HookScript("PostClick", function(b, _, down)
        if not ShouldFireOnEdge(b, down) then return end
        local f = S.toastFrame
        if f and f.titleText then
            f._sayClicks = (f._sayClicks or 0) + 1
            local baseTitle = f._baseTitle or "|cfff5a623Snuggies Alert|r"
            f.titleText:SetText(baseTitle .. " |cff10b981(Sent #" .. f._sayClicks .. ")|r")
            if f._rotateAskLine then
                S._lastAskClickedAt = time()
                if not (InCombatLockdown and InCombatLockdown()) then
                    local nextMacro, shortTag = S:GetAskMacroText()
                    S:ApplyToastSecureState("Ask for Snuggies (" .. shortTag .. ")", nextMacro)
                end
            elseif f._rotateThankLine then
                if not (InCombatLockdown and InCombatLockdown()) then
                    local nextMacro, shortTag, resolvedMode = S:GetThankYouMacroText()
                    local lbl = (resolvedMode == "PARTY") and "Thanks in /p" or ((resolvedMode == "GENERAL") and ("Post Thanks (" .. shortTag .. ")") or "Say Thanks (/s)")
                    S:ApplyToastSecureState(lbl, nextMacro)
                end
            elseif f._rotateHostInvite then
                if not (InCombatLockdown and InCombatLockdown()) then
                    local rawMacro, shortTag = S:GetChatMacroForChannel(S:GetHostInviteLine(), S:GetShoutChatChannel(), "SAY", 40)
                    f._rawHostMacro = rawMacro
                    local nextMacro = S:WithHostDiamondMacro(rawMacro)
                    S:ApplyToastSecureState("Invite for Snuggies (" .. shortTag .. ")", nextMacro)
                end
            elseif f._rotateRestedTier then
                if not (InCombatLockdown and InCombatLockdown()) then
                    local nextLine = S:NextRestedStackLine(f._rotateRestedTier)
                    local nextMacro, shortTag, resolvedMode = S:GetChatMacroForChannel(nextLine, S:GetPointsChatChannel(), "SAY")
                    local tierNum = tonumber(f._rotateRestedTier) or 1
                    local lbl = (resolvedMode == "GENERAL")
                        and ("Post Stack " .. tierNum .. "/3 (" .. shortTag .. ")")
                        or ((resolvedMode == "PARTY") and ("Send Stack " .. tierNum .. "/3 (/p)") or ("Say Stack " .. tierNum .. "/3 (/s)"))
                    S:ApplyToastSecureState(lbl, nextMacro)
                    if f.bodyText then
                        f.bodyText:SetText('"' .. nextLine .. '"')
                    end
                end
            elseif f._hostBagClick then
                -- FU-083 / ERR-065: Defer parent Hide() & ArmBagDown out of synchronous SecureActionButton PostClick
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.1, function()
                        if f and f.IsShown and f:IsShown() and (S._toastKind == "refresh" or S._toastKind == "ask") then
                            f:Hide()
                        end
                        if not (InCombatLockdown and InCombatLockdown()) then
                            pcall(S.ArmBagDown, S, 5)
                        end
                    end)
                else
                    f:Hide()
                    pcall(S.ArmBagDown, S, 5)
                end
            elseif f._leaveAfterSay then
                S._justLeftViaSnuggiesAt = time()
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.05, function()
                        if f and f.IsShown and f:IsShown() then
                            f:Hide()
                        end
                        S:PerformLeaveParty()
                    end)
                else
                    f:Hide()
                    S:PerformLeaveParty()
                end
            elseif f._hideAfterSay then
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.05, function()
                        if f and f.IsShown and f:IsShown() then
                            f:Hide()
                        end
                    end)
                else
                    f:Hide()
                end
            end
        end
    end)
    self.toastSecureBtn = btn
    return btn
end

function S:EnsureHubHostToggleSecureBtn()
    if self.hubHostToggleSecureBtn then return self.hubHostToggleSecureBtn end
    -- ERR-068 + ERR-107: Hardware-secure Toggle Host button applies /target player + /tm 3 on ON, /tm 0 on OFF!
    local btn = CreateUIParentSecureButton("SnuggiesHubHostToggleSecureBtn", "Toggle Host")
    if not btn then return nil end
    local initM, initClr, initSet = self:GetHubHostToggleMacroSpec()
    btn._ranClearDiamond = initClr
    btn._ranSetDiamond = initSet
    btn:SetAttribute("macrotext", initM)
    btn:SetAttribute("macrotext1", initM)
    btn:HookScript("PreClick", function(b, _, down)
        if InCombatLockdown and InCombatLockdown() then return end
        b:SetAttribute("useOnKeyDown", QueryActionButtonUseKeyDown())
        if not ShouldFireOnEdge(b, down) then return end
        local m, willClear, willSet = S:GetHubHostToggleMacroSpec()
        b._ranClearDiamond = willClear
        b._ranSetDiamond = willSet
        b:SetAttribute("macrotext", m)
        b:SetAttribute("macrotext1", m)
    end)
    btn:HookScript("PostClick", function(b, _, down)
        if not ShouldFireOnEdge(b, down) then return end
        if b._ranClearDiamond then
            b._ranClearDiamond = false
            S._hostDiamondApplied = false
            S._clearedDiamondBySecureClick = true
        elseif b._ranSetDiamond then
            b._ranSetDiamond = false
            S._hostDiamondApplied = true
        end
        pcall(S.ToggleHostMode, S)
    end)
    self.hubHostToggleSecureBtn = btn
    return btn
end

function S:EnsureHubBagDownSecureBtn()
    if self.hubBagDownSecureBtn then return self.hubBagDownSecureBtn end
    -- ERR-068 + ERR-107: Hardware-secure Bag Down 5m button applies /target player + /tm 3 cleanly!
    local btn = CreateUIParentSecureButton("SnuggiesHubBagDownSecureBtn", "Bag Down 5m")
    if not btn then return nil end
    local initM, initSet = self:GetHubBagDownMacroSpec()
    btn._ranSetDiamond = initSet
    btn:SetAttribute("macrotext", initM)
    btn:SetAttribute("macrotext1", initM)
    btn:HookScript("PreClick", function(b, _, down)
        if InCombatLockdown and InCombatLockdown() then return end
        b:SetAttribute("useOnKeyDown", QueryActionButtonUseKeyDown())
        if not ShouldFireOnEdge(b, down) then return end
        local m, willSet = S:GetHubBagDownMacroSpec()
        b._ranSetDiamond = willSet
        b:SetAttribute("macrotext", m)
        b:SetAttribute("macrotext1", m)
    end)
    btn:HookScript("PostClick", function(b, _, down)
        if not ShouldFireOnEdge(b, down) then return end
        if b._ranSetDiamond then
            b._ranSetDiamond = false
            S._hostDiamondApplied = true
        end
        pcall(S.ArmBagDown, S, 5)
    end)
    self.hubBagDownSecureBtn = btn
    return btn
end

function S:EnsureHubAskSecureBtn()
    if self.hubAskSecureBtn then return self.hubAskSecureBtn end
    local initLbl, initMacro = self:GetHubSayButtonSpec(false)
    local btn = CreateUIParentSecureButton("SnuggiesHubAskSecureBtn", initLbl)
    if not btn then return nil end
    btn:SetAttribute("macrotext", initMacro)
    btn:SetAttribute("macrotext1", initMacro)
    btn:HookScript("PreClick", function(b, _, down)
        if InCombatLockdown and InCombatLockdown() then return end
        b:SetAttribute("useOnKeyDown", QueryActionButtonUseKeyDown())
        if not ShouldFireOnEdge(b, down) then return end
        -- Idempotent refresh (advanceLine = false) updates /tm target prefix without rotating the joke line!
        local curLbl, curMacro = S:GetHubSayButtonSpec(false)
        b:SetText(curLbl)
        b:SetAttribute("macrotext", curMacro)
        b:SetAttribute("macrotext1", curMacro)
    end)
    btn:HookScript("PostClick", function(b, _, down)
        if not ShouldFireOnEdge(b, down) then return end
        local _, _, wasHostBtn = S:GetHubSayButtonSpec(false)
        if not wasHostBtn then
            S._lastAskClickedAt = time()
        end
        if not (InCombatLockdown and InCombatLockdown()) then
            -- Rotate to the NEXT joke line strictly ONCE per click (advanceLine = true) and pre-arm immediately!
            local nextLbl, nextMacro = S:GetHubSayButtonSpec(true)
            b:SetText(nextLbl)
            b:SetAttribute("macrotext", nextMacro)
            b:SetAttribute("macrotext1", nextMacro)
            local mf = S.mainFrame
            local slot = mf and mf.hubAskSlotBtn
            if slot then
                slot:SetText(nextLbl)
                slot._lastHubLbl = nextLbl
                slot._lastHubMacro = nextMacro
            end
        end
    end)
    self.hubAskSecureBtn = btn
    return btn
end

-- Positions each UIParent secure overlay exactly over its plain slot button ONLY while the owning window is
-- shown, not being dragged, and we are OUT of combat. In combat only plain slot buttons are touched (the
-- visibility state driver hides every overlay with zero Lua taint); PLAYER_REGEN_ENABLED cleans up anything
-- left behind when a window was closed mid-combat.
function S:SyncSecureActionOverlays(forceCombat)
    local inCombat = (forceCombat == true) or InCombat()
    local inCity = self:IsInCapitalCity()
    local maxSuppressed = self:IsMaxLevelSuppressed()
    local tf, mf = self.toastFrame, self.mainFrame

    -- 1. Plain slot buttons (always safe in combat)
    if tf and tf.primaryBtn then
        if (inCombat or inCity or maxSuppressed) and tf._useSecurePrimary then
            tf.primaryBtn:Disable()
        else
            tf.primaryBtn:Enable()
        end
    end
    local askSlot = mf and mf.hubAskSlotBtn
    local specOk, specLbl, specMacro = false, nil, nil
    if askSlot then
        if inCity then
            askSlot:SetText("OFF (City)")
            askSlot:Disable()
        elseif maxSuppressed then
            askSlot:SetText("OFF (Lv 60)")
            askSlot:Disable()
        elseif inCombat then
            askSlot:SetText("Ask (Combat)")
            askSlot:Disable()
        else
            -- Idempotent GetHubSayButtonSpec(false): never rotates the shuffle bag on mere window/hover re-sync!
            specOk, specLbl, specMacro = pcall(self.GetHubSayButtonSpec, self, false)
            if specOk and type(specLbl) == "string" then
                askSlot:SetText(specLbl)
            end
            askSlot:Enable()
        end
    end
    if inCombat then return end
    self._pendingHubOverlaySync = false

    -- 2. UIParent secure overlays (out of combat only; strictly disarmed inside Capital Cities & at Level 60)
    for i = #overlayLive, 1, -1 do overlayLive[i] = nil end

    local function handle(key, ensureFn, win, slot, wanted, prep)
        local btn = self[key]
        if wanted and win and slot then
            btn = ensureFn(self)
            if btn then
                if prep then prep(btn) end
                AnchorOverlayToSlot(btn, win, slot)
                SetOverlayStateDriver(btn, true)
                btn:Show()
                overlayLive[#overlayLive + 1] = { btn = btn, win = win, slot = slot }
            end
        elseif btn then
            SetOverlayStateDriver(btn, false)
            btn:SetAttribute("macrotext", "")
            btn:SetAttribute("macrotext1", "")
            btn:ClearAllPoints()
            btn:Hide()
        end
    end

    local toastWanted = ((not inCity) and (not maxSuppressed) and tf and tf:IsShown() and tf._useSecurePrimary and not tf._dragging) and true or false
    handle("toastSecureBtn", self.EnsureToastSecureBtn, tf, tf and tf.primaryBtn, toastWanted, function(btn)
        btn:SetText(tf._securePrimaryLabel or "OK")
        local m = tf._securePrimaryMacro or ""
        btn:SetAttribute("macrotext", m)
        btn:SetAttribute("macrotext1", m)
    end)

    local hubWanted = ((not inCity) and (not maxSuppressed) and mf and mf:IsShown() and not mf._dragging) and true or false
    handle("hubHostToggleSecureBtn", self.EnsureHubHostToggleSecureBtn, mf, mf and mf.hubHostToggleSlotBtn, hubWanted, function(btn)
        local m, willClear, willSet = self:GetHubHostToggleMacroSpec()
        btn._ranClearDiamond = willClear
        btn._ranSetDiamond = willSet
        btn:SetAttribute("macrotext", m)
        btn:SetAttribute("macrotext1", m)
    end)
    handle("hubBagDownSecureBtn", self.EnsureHubBagDownSecureBtn, mf, mf and mf.hubBagDownSlotBtn, hubWanted, function(btn)
        local m, willSet = self:GetHubBagDownMacroSpec()
        btn._ranSetDiamond = willSet
        btn:SetAttribute("macrotext", m)
        btn:SetAttribute("macrotext1", m)
    end)
    handle("hubAskSecureBtn", self.EnsureHubAskSecureBtn, mf, askSlot, hubWanted, function(btn)
        if not (specOk and type(specLbl) == "string") then
            specOk, specLbl, specMacro = pcall(self.GetHubSayButtonSpec, self, false)
        end
        if specOk and type(specLbl) == "string" then
            btn:SetText(specLbl)
            btn:SetAttribute("macrotext", specMacro)
            btn:SetAttribute("macrotext1", specMacro)
            if askSlot then
                askSlot._lastHubLbl = specLbl
                askSlot._lastHubMacro = specMacro
            end
        end
    end)

    UpdateOverlayMonitor()
end

-- ============================================================
-- Humorous Toast Frame (Hardware-Click Compliant /s & Actions)
-- ============================================================

function S:PositionToastFrame(f)
    if not f or (InCombatLockdown and InCombatLockdown()) then return end
    local db = self:EnsureDB()
    f:ClearAllPoints()
    if not db.toastPosCustom then
        local sb = _G.WOWEngineSleepingBagFrame
            or (self.wowEngineNS and self.wowEngineNS.WaveTracker and self.wowEngineNS.WaveTracker.sleepingBagFrame)
        if sb and sb.IsShown and sb:IsShown() then
            local sbBottom = sb.GetBottom and sb:GetBottom()
            if sbBottom and sbBottom < 130 then
                f:SetPoint("BOTTOM", sb, "TOP", 0, 12)
            else
                f:SetPoint("TOP", sb, "BOTTOM", 0, -12)
            end
            return
        end
        f:SetPoint(db.toastPos.point or "TOP", UIParent, db.toastPos.point or "TOP", db.toastPos.x or 0, db.toastPos.y or -245)
        return
    end
    f:SetPoint(db.toastPos.point or "TOP", UIParent, db.toastPos.point or "TOP", db.toastPos.x or 0, db.toastPos.y or -245)
end

function S:EnsureToastFrame()
    if self.toastFrame then return self.toastFrame end
    local db = self:EnsureDB()
    local f = CreateFrame("Frame", "SnuggiesToastFrame", UIParent, "BackdropTemplate")
    f:SetSize(412, 112)
    -- P0 Res-Popup Safety (ERR-045) + Zero-Bleed Z-Order (ERR-050):
    -- Keep toast strictly in HIGH strata (above MEDIUM trackers, strictly BELOW Blizzard's DIALOG StaticPopup1)
    -- and let SetToplevel(true) manage non-overlapping frame-level bands across sibling HIGH windows.
    f:SetFrameStrata("HIGH")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame)
        selfFrame._dragging = true
        selfFrame:StartMoving()
        S:SyncSecureActionOverlays()
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        local p, _, _, x, y = selfFrame:GetPoint(1)
        db.toastPos.point = p or "TOP"
        db.toastPos.x = math_floor((x or 0) + 0.5)
        db.toastPos.y = math_floor((y or -245) + 0.5)
        db.toastPosCustom = true
        selfFrame._dragging = false
        S:SyncSecureActionOverlays()
    end)
    -- ERR-103 + ERR-107: unprotected window -> Show/Hide/drag always legal; synchronously re-elevate the UIParent
    -- secure overlay on window click (SetToplevel raise) and slot hover so zero /s clicks can ever be swallowed!
    f:HookScript("OnShow", function() S:SyncSecureActionOverlays() end)
    f:HookScript("OnHide", function(selfFrame)
        selfFrame._dragging = false
        S:SyncSecureActionOverlays()
    end)
    f:HookScript("OnMouseDown", function()
        if not InCombat() then S:SyncSecureActionOverlays() end
    end)
    f:HookScript("OnMouseUp", function()
        if not InCombat() then S:SyncSecureActionOverlays() end
    end)
    RegisterSpecialFrame("SnuggiesToastFrame")
    self:PositionToastFrame(f)

    self:ApplyBackdrop(f, "window")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -10)
    title:SetJustifyH("LEFT")
    title:SetText("|cfff5a623Snuggies Camp Alert|r")
    f.titleText = title

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function()
        -- Clicking X on a refresh/host prompt snoozes for 15 minutes so <= 60m checks don't immediately re-open it
        if S._toastKind == "host" then
            S._hostToastDismissed = true
            S:CancelHostNudgeTimers()
            S:SnoozeRefreshAlerts(15)
        elseif S._toastKind == "refresh" then
            S:SnoozeRefreshAlerts(15)
        end
        f:Hide()
    end)

    local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -28)
    body:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -28)
    body:SetHeight(38)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetWordWrap(true)
    f.bodyText = body

    local primaryBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    primaryBtn:SetSize(236, 24)
    primaryBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 12)
    primaryBtn:HookScript("OnEnter", function()
        if not InCombat() then S:SyncSecureActionOverlays() end
    end)
    f.primaryBtn = primaryBtn

    -- ERR-103: The open-world /say, host-invite and Purple Diamond macros run on a UIParent-parented secure
    -- overlay (S:EnsureToastSecureBtn) positioned exactly over this plain primaryBtn "slot". ZERO Secure* children here.

    local secondaryBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    secondaryBtn:SetSize(134, 24)
    secondaryBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
    f.secondaryBtn = secondaryBtn

    -- Dedicated 3rd button for 3-action prompts (e.g. [Host a Snuggie!] [Ask Instead (/s)] [Snooze 15m])
    local snoozeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    snoozeBtn:SetSize(114, 24)
    snoozeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
    snoozeBtn:SetText("Snooze 15m")
    snoozeBtn:SetScript("OnClick", function()
        if S._toastKind == "host" then
            S._hostToastDismissed = true
            S:CancelHostNudgeTimers()
        end
        S:SnoozeRefreshAlerts(15)
        f:Hide()
    end)
    snoozeBtn:Hide()
    f.snoozeBtn = snoozeBtn

    f:Hide()
    self.toastFrame = f
    return f
end

function S:SnoozeRefreshAlerts(mins)
    mins = tonumber(mins) or 15
    self.snoozeUntil = time() + (mins * 60)
    self:HideRefreshToast()
    self:Print("Snuggies refresh alerts snoozed for " .. mins .. " minutes.")
end

function S:HideToastIfKind(kind)
    if self.toastFrame and self.toastFrame.IsShown and self.toastFrame:IsShown() then
        if (not kind) or (self._toastKind == kind) then
            -- ERR-103: toast is an unprotected frame now -> Hide() is always legal (even in combat)
            self.toastFrame:Hide()
        end
    end
end

function S:HideRefreshToast()
    self:HideToastIfKind("refresh")
end

function S:ShowToast(titleText, bodyText, primaryLabel, primaryAction, secondaryLabel, secondaryFn, toastOpts)
    if self:IsInCapitalCity() then
        self:HideAndDisarmCapitalCityUI()
        return
    end
    if self:IsMaxLevelSuppressed() then
        self:HideAndDisarmMaxLevelUI()
        return
    end
    if InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost then
        local ok, dead = pcall(UnitIsDeadOrGhost, "player")
        if ok and dead then
            self:HideToastIfKind(nil)
            return
        end
    end
    local f = self:EnsureToastFrame()
    self:ApplyBackdrop(f, "window")
    f:SetFrameStrata("HIGH")
    self:PositionToastFrame(f)
    if f.Raise then f:Raise() end
    f._baseTitle = titleText or "|cfff5a623Snuggies Alert|r"
    f._sayClicks = 0
    local showSnooze = false
    if type(toastOpts) == "table" then
        f._rotateAskLine = toastOpts.rotateAskLine and true or false
        f._rotateThankLine = toastOpts.rotateThankLine and true or false
        f._rotateHostInvite = toastOpts.rotateHostInvite and true or false
        f._rotateRestedTier = toastOpts.rotateRestedTier or nil
        f._hostBagClick = toastOpts.hostBagClick and true or false
        f._clearDiamondClick = toastOpts.clearDiamondClick and true or false
        f._clearDiamondPrefix = toastOpts.clearDiamondPrefix and true or false
        f._leaveAfterSay = toastOpts.leaveAfterSay and true or false
        f._hideAfterSay = toastOpts.hideAfterSay and true or false
        showSnooze = toastOpts.showSnooze and true or false
    else
        f._rotateAskLine = toastOpts and true or false
        f._rotateThankLine = false
        f._rotateHostInvite = false
        f._rotateRestedTier = nil
        f._hostBagClick = false
        f._clearDiamondClick = false
        f._clearDiamondPrefix = false
        f._leaveAfterSay = false
        f._hideAfterSay = false
    end

    -- Crisp 3-button vs 2-button layout (zero overlap or text clipping)
    if showSnooze and f.snoozeBtn then
        f:SetSize(468, 112)
        f.primaryBtn:SetSize(162, 24)
        f.secondaryBtn:ClearAllPoints()
        f.secondaryBtn:SetSize(148, 24)
        f.secondaryBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 184, 12)
        f.snoozeBtn:ClearAllPoints()
        f.snoozeBtn:SetSize(114, 24)
        f.snoozeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
        f.snoozeBtn:SetText("Snooze 15m")
        f.snoozeBtn:Show()
    else
        f:SetSize(412, 112)
        f.primaryBtn:SetSize(236, 24)
        f.secondaryBtn:ClearAllPoints()
        f.secondaryBtn:SetSize(134, 24)
        f.secondaryBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
        if f.snoozeBtn then f.snoozeBtn:Hide() end
    end

    f.titleText:SetText(f._baseTitle)
    f.bodyText:SetText(bodyText or "")

    if type(primaryAction) == "string" and primaryAction ~= "" then
        -- ERR-103: plain primaryBtn is the visual slot; the UIParent secure overlay (S.toastSecureBtn) gets the real click.
        f._useSecurePrimary = true
        f._securePrimaryLabel = primaryLabel or "OK"
        f._securePrimaryMacro = primaryAction
        if f._rotateHostInvite then
            local rawHost = str_gsub(primaryAction, "^/target player\n/tm 3\n/targetlasttarget\n", "")
            rawHost = str_gsub(rawHost, "^/target player\n/tm 3\n/cleartarget\n", "")
            rawHost = str_gsub(rawHost, "^/tm 3\n", "")
            f._rawHostMacro = rawHost
            f._rawClearMacro = nil
        elseif f._clearDiamondPrefix then
            local rawClr = str_gsub(primaryAction, "^/target player\n/tm 0\n/targetlasttarget\n", "")
            rawClr = str_gsub(rawClr, "^/target player\n/tm 0\n/cleartarget\n", "")
            rawClr = str_gsub(rawClr, "^/tm 0\n", "")
            f._rawClearMacro = rawClr
            f._rawHostMacro = nil
        else
            f._rawHostMacro = nil
            f._rawClearMacro = nil
        end
        f.primaryBtn:SetText(f._securePrimaryLabel)
        f.primaryBtn:SetScript("OnClick", function() S:SyncSecureActionOverlays() end)
        f.primaryBtn:Show()
    else
        f._useSecurePrimary = false
        f._securePrimaryLabel = nil
        f._securePrimaryMacro = nil
        f._rawHostMacro = nil
        f._rawClearMacro = nil
        f.primaryBtn:SetText(primaryLabel or "OK")
        f.primaryBtn:SetScript("OnClick", function()
            f:Hide()
            if type(primaryAction) == "function" then
                pcall(primaryAction)
            end
        end)
        f.primaryBtn:Show()
    end

    f.secondaryBtn:SetText(secondaryLabel or "Snooze 15m")
    f.secondaryBtn:SetScript("OnClick", function()
        f:Hide()
        if type(secondaryFn) == "function" then
            pcall(secondaryFn)
        else
            S.snoozeUntil = time() + 900
            S:Print("Snuggies alerts snoozed for 15 minutes.")
        end
    end)

    f:Show()
    self:SyncSecureActionOverlays()
end

function S:ShowRefreshToast(forceDemo, remainingSecs, forceMode)
    local inCity, cityName = self:IsInCapitalCity()
    if inCity then
        self:HideAndDisarmCapitalCityUI()
        if forceDemo then
            self:Print("Snuggies automatically turns OFF inside Capital Cities (" .. tostring(cityName or "Capital City") .. "). Step outside the city to use Snuggies toasts!")
        end
        return
    end
    if self:IsMaxLevelSuppressed() then
        self:HideAndDisarmMaxLevelUI()
        if forceDemo then
            self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
        end
        return
    end
    local db = self:EnsureDB()
    if not forceDemo then
        if not db.settings.refreshToasts then return end
        if time() < (self.snoozeUntil or 0) then return end
        if (time() - (self.lastToastAt or 0)) < self.TOAST_COOLDOWN then return end
        if self:IsAutoPaused() then return end
        -- ERR-107 + FU-126: Capital Cities turn Snuggies OFF above; in non-capital world inns (Crossroads, Goldshire,
        -- Booty Bay, Gadgetzan, Razor Hill, Brill) IsResting() is true and refresh/ask toasts remain ON!
        if IsInGroup and IsInGroup() then
            self:HideRefreshToast()
            return
        end
        local _, stacksNow, remNow, inBagNow, hasBonusXPNow = self:ScanUnitBuffs("player")
        local warnSecsNow = (tonumber(db.settings.refreshWarnMins) or 60) * 60
        local alreadyFresh3 = (stacksNow >= 3) and (hasBonusXPNow or remNow <= 0 or remNow >= warnSecsNow)
        if inBagNow or alreadyFresh3 then
            self:HideRefreshToast()
            return
        end
    end
    self.lastToastAt = time()
    -- ERR-107: Give manual forceMode == "ask" (/snuggies ask & /snuggies say) its own _toastKind = "ask"
    -- so HideRefreshToast() NEVER kills a manual /s Ask toast!
    self._toastKind = (forceMode == "ask") and "ask" or "refresh"

    -- FU-083: Default refresh prompt to "Host a Snuggie!" when Cozy Sleeping Bag (211527) is owned & off cooldown!
    local isReady, hasBag, cdRemaining = self:IsSleepingBagReadyToHost()
    local useHostPrompt = (forceMode == "host") or ((forceMode ~= "ask") and isReady)
    local askMacro, askShortTag, _, askDispName, askFellBack = self:GetAskMacroText()

    if useHostPrompt then
        local hostLine = "Your Cozy Sleeping Bag is ready -- drop it and host a Snuggie! Auto-arms 5m Host Mode for nearby campers."
        if type(remainingSecs) == "number" and remainingSecs > 0 then
            local minsLeft = math_max(1, math_ceil(remainingSecs / 60))
            hostLine = str_format("Only %dm left on your 3/3 Well-Rested buff (no Bonus XP)! Your Cozy Sleeping Bag is ready -- Host a Snuggie!", minsLeft)
        end
        self:ShowToast(
            "|cff00ff00Host a Snuggie!|r",
            hostLine,
            "Host a Snuggie!",
            self:WithHostDiamondMacro("/use item:" .. SLEEPING_BAG_ITEM_ID),
            "Ask Instead (" .. askShortTag .. ")",
            function()
                S:ShowRefreshToast(true, remainingSecs, "ask")
            end,
            { hostBagClick = true, showSnooze = true }
        )
        return
    end

    local line = HUMOROUS_TOASTS[math_random(1, #HUMOROUS_TOASTS)]
    if type(remainingSecs) == "number" and remainingSecs > 0 then
        local minsLeft = math_max(1, math_ceil(remainingSecs / 60))
        line = str_format("Only %dm left on your 3/3 Well-Rested buff (no Bonus XP)! %s", minsLeft, line)
    end
    if hasBag and cdRemaining > 0 then
        local cdMins = math_max(1, math_ceil(cdRemaining / 60))
        line = line .. str_format(" (Bag CD: %dm)", cdMins)
    end
    local askTitle = askFellBack
        and ("|cfff5a623Snuggies Refresh Check!|r |cffffaa00(" .. askDispName .. ")|r")
        or "|cfff5a623Snuggies Refresh Check!|r"
    if (not hasBag) and self:ShouldShowSleepingBagQuestCTA() then
        line = line .. " (Need your Cozy Sleeping Bag? Click 'Get Bag Route' for fastest Boat/Zep arrow!)"
        self:ShowToast(
            askTitle,
            line,
            "Ask for Snuggies (" .. askShortTag .. ")",
            askMacro,
            "Get Bag Route",
            function()
                S:OpenSleepingBagQuestTracker("")
            end,
            { rotateAskLine = true, showSnooze = true }
        )
        return
    end
    self:ShowToast(
        askTitle,
        line,
        "Ask for Snuggies (" .. askShortTag .. ")",
        askMacro,
        "Snooze 15m",
        function()
            S:SnoozeRefreshAlerts(15)
        end,
        true
    )
end

function S:DismissHostToast(mins)
    self._hostToastDismissed = true
    self:CancelHostNudgeTimers()
    self:SnoozeRefreshAlerts(mins or 15)
    self:HideToastIfKind("host")
end

function S:CancelHostNudgeTimers()
    self._hostNudgeGen = (self._hostNudgeGen or 0) + 1
    if type(self._hostNudgeTimers) == "table" then
        for i = 1, #self._hostNudgeTimers do
            local t = self._hostNudgeTimers[i]
            if t and t.Cancel then
                pcall(t.Cancel, t)
            end
        end
    end
    self._hostNudgeTimers = {}
end

-- FU-089: Host Invite Nudge Cadence (30s / 90s / 150s) — zero outdoor timer /say!
-- Refreshes pre-loaded HOST_INVITE_LINES line, softly pulses the secure /s button, and shows a crisp Raid Warning cue.
function S:ScheduleHostInviteNudges()
    self:CancelHostNudgeTimers()
    local gen = self._hostNudgeGen
    local offsets = { 30, 90, 150 }
    for idx = 1, #offsets do
        local delay = offsets[idx]
        local function onNudge()
            if S._hostNudgeGen ~= gen then return end
            if time() > (S.bagDownUntil or 0) then return end
            if S._hostToastDismissed then return end
            if not S:HasPartyRoom() then
                S:CancelHostNudgeTimers()
                return
            end
            if S:IsAutoPaused() then return end
            if UnitIsDeadOrGhost then
                local okDead, isDead = pcall(UnitIsDeadOrGhost, "player")
                if okDead and isDead then
                    S:CancelHostNudgeTimers()
                    return
                end
            end
            local count = SafeUnwrapNumber((GetNumGroupMembers and select(2, pcall(GetNumGroupMembers))) or 0, 0)
            local partySize = (count == 0) and 1 or count
            if S.toastFrame and S.toastFrame.IsShown and S.toastFrame:IsShown() and S._toastKind == "host" then
                local nextMacro, shortTag, _, _, _, _, rawMacro = S:GetHostInviteMacroText()
                S.toastFrame._rawHostMacro = rawMacro
                S:ApplyToastSecureState("Invite for Snuggies (" .. shortTag .. ")", nextMacro)
                if S.toastFrame.titleText then
                    S.toastFrame._baseTitle = "|cff00ff00Cozy Sleeping Bag Down! (" .. partySize .. "/5)|r"
                    S.toastFrame.titleText:SetText(S.toastFrame._baseTitle .. " |cffffd100* Ready to Shout!|r")
                end
                local function SetPulse(on)
                    local tf = S.toastFrame
                    if not tf then return end
                    local targets = { tf.primaryBtn }
                    if S.toastSecureBtn and not (InCombatLockdown and InCombatLockdown()) then
                        targets[#targets + 1] = S.toastSecureBtn
                    end
                    for ti = 1, #targets do
                        local tb = targets[ti]
                        local fn = on and tb.LockHighlight or tb.UnlockHighlight
                        if fn then pcall(fn, tb) end
                    end
                end
                SetPulse(true)
                if C_Timer and C_Timer.After then
                    C_Timer.After(1.8, function() SetPulse(false) end)
                end
                S:ShowRaidWarning(str_format("Snuggies Camp (%d/5) -- click 'Invite for Snuggies (%s)' to shout a fresh invite!", partySize, shortTag), false)
            end
        end
        if C_Timer and C_Timer.NewTimer then
            tinsert(self._hostNudgeTimers, C_Timer.NewTimer(delay, onNudge))
        elseif C_Timer and C_Timer.After then
            C_Timer.After(delay, onNudge)
        end
    end
end

-- ERR-054: Keep Host Invite toast visible across 1/5 -> 2/5 -> 3/5 -> 4/5 joins with live count updates.
-- Auto-hide ONLY when party hits 5/5 full (or raid), player dies/ghosts (ERR-045), or user explicitly dismisses it.
function S:SyncHostInviteToast(customBody)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        self:CancelHostNudgeTimers()
        self:HideToastIfKind("host")
        return
    end
    if not (self.toastFrame and self.toastFrame.IsShown and self.toastFrame:IsShown() and self._toastKind == "host") then
        return
    end
    if UnitIsDeadOrGhost then
        local okDead, isDead = pcall(UnitIsDeadOrGhost, "player")
        if okDead and isDead then
            self:CancelHostNudgeTimers()
            self:HideToastIfKind(nil)
            return
        end
    end
    local isRaid = (IsInRaid and IsInRaid()) and true or false
    local count = SafeUnwrapNumber((GetNumGroupMembers and select(2, pcall(GetNumGroupMembers))) or 0, 0)
    local partySize = (count == 0) and 1 or count
    if isRaid or count >= 5 then
        self:CancelHostNudgeTimers()
        self:HideToastIfKind("host")
        if (not isRaid) and count >= 5 and not self._fullNotifiedThisCamp then
            self._fullNotifiedThisCamp = true
            self:Print("|cff00ff00Snuggies camp is full (5/5)!|r")
        end
        return
    end
    self._fullNotifiedThisCamp = false
    self.toastFrame._baseTitle = "|cff00ff00Cozy Sleeping Bag Down! (" .. partySize .. "/5)|r"
    local suffix = (self.toastFrame._sayClicks and self.toastFrame._sayClicks > 0)
        and (" |cff10b981(Sent #" .. self.toastFrame._sayClicks .. ")|r") or ""
    if self.toastFrame.titleText then
        self.toastFrame.titleText:SetText(self.toastFrame._baseTitle .. suffix)
    end
    if type(customBody) == "string" and customBody ~= "" and self.toastFrame.bodyText then
        self.toastFrame.bodyText:SetText(customBody)
    end
end

function S:ShowHostInviteToast(forceShow, customBody)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        self:HideAndDisarmMaxLevelUI()
        return
    end
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    if not self:HasPartyRoom() then
        self:SyncHostInviteToast()
        return
    end
    if not forceShow then
        if self._hostToastDismissed then return end
        if not db.settings.refreshToasts then return end
        if time() < (self.snoozeUntil or 0) then return end
        if (time() - (self.lastToastAt or 0)) < self.TOAST_COOLDOWN then return end
        if self:IsAutoPaused() then return end
        if self.toastFrame and self.toastFrame.IsShown and self.toastFrame:IsShown() and self._toastKind == "host" then
            self:SyncHostInviteToast(customBody)
            return
        end
    else
        -- Even when forced by placing a Cozy Sleeping Bag, respect combat/instance/LFG safety
        local paused = self:IsAutoPaused()
        if paused then return end
        self._hostToastDismissed = false
        self._fullNotifiedThisCamp = false
    end

    self.lastToastAt = time()
    self._toastKind = "host"
    self.hostedCurrentGroup = true
    local count = SafeUnwrapNumber((GetNumGroupMembers and select(2, pcall(GetNumGroupMembers))) or 0, 0)
    local partySize = (count == 0) and 1 or count
    local hostMacro, hostShortTag, _, hostDispName = self:GetHostInviteMacroText()
    local bodyMsg = customBody or (db.settings.hostEnabled
        and ("Your Cozy Sleeping Bag is down & Host Mode is ON! Click below to invite campers via " .. hostDispName .. ".")
        or ("Your Cozy Sleeping Bag is down! Click below to invite campers via " .. hostDispName .. ", or toggle Host Mode ON."))

    if db.settings.hostEnabled then
        self:ShowToast(
            "|cff00ff00Cozy Sleeping Bag Down! (" .. partySize .. "/5)|r",
            bodyMsg,
            "Invite for Snuggies (" .. hostShortTag .. ")",
            hostMacro,
            "Snooze 15m",
            function()
                S:DismissHostToast(15)
            end,
            { rotateHostInvite = true }
        )
    else
        self:ShowToast(
            "|cff00ff00Cozy Sleeping Bag Down! (" .. partySize .. "/5)|r",
            bodyMsg,
            "Invite for Snuggies (" .. hostShortTag .. ")",
            hostMacro,
            "Host Mode ON",
            function()
                S:ToggleHostMode(true)
                S:ShowHostInviteToast(true)
            end,
            { rotateHostInvite = true, showSnooze = true }
        )
    end
end

function S:OnSleepingBagPlaced()
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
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
    self.hostedCurrentGroup = true
    self._hostToastDismissed = false
    self._fullNotifiedThisCamp = false
    self._diamondClearedOnBagExit = false
    self:SyncAutoHostMode(false)
    self:ApplyHostDiamondMarker()
    if self:HasPartyRoom() then
        self:ShowHostInviteToast(true)
        self:ScheduleHostInviteNudges()
        if IsInGroup and IsInGroup() and UnitIsGroupLeader and not UnitIsGroupLeader("player") then
            self:Print("Cozy Sleeping Bag down! You're not party leader, so Snuggies will offer 1-click Suggest Invite for nearby campers.")
        end
    end
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    end
end

function S:ShowThankYouToast(forceDemo)
    local inCity, cityName = self:IsInCapitalCity()
    if inCity then
        self:HideAndDisarmCapitalCityUI()
        if forceDemo then
            self:Print("Snuggies automatically turns OFF inside Capital Cities (" .. tostring(cityName or "Capital City") .. ").")
        end
        return
    end
    if self:IsMaxLevelSuppressed() then
        self:HideAndDisarmMaxLevelUI()
        if forceDemo then
            self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
        end
        return
    end
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    if not forceDemo then
        if db.settings.thankYouToast == false then return end
        if self:IsAutoPaused() then return end
    end

    local _, _, _, _, _, buffInfo = self:ScanUnitBuffs("player")
    local thankMsg = self:GetThankYouMessage(buffInfo)
    local thankMacro, thankShortTag, thankMode, thankDispName = self:GetChatMacroForChannel(thankMsg, self:GetShoutChatChannel(), "SAY")
    local smartSummary = self:BuildSmartBuffSuffix(buffInfo)
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())

    local bodyLine
    if db.settings.smartBuffAskOnThanks ~= false and smartSummary ~= "" then
        bodyLine = smartSummary .. " Click below for 1 of 500 cheeky thank-you lines!"
    else
        bodyLine = "Welcome to the Snuggies camp! Click below to send a cheeky thank-you via " .. thankDispName .. "."
    end

    local primaryLbl = (thankMode == "PARTY")
        and "Thanks in /p"
        or ((thankMode == "GENERAL") and ("Post Thanks (" .. thankShortTag .. ")") or "Say Thanks (/s)")
    local offerPartySec = inParty and (thankMode ~= "PARTY")

    self._toastKind = "thanks"
    self:ShowToast(
        "|cff10b981Joined Snuggies Party!|r",
        bodyLine,
        primaryLbl,
        thankMacro,
        offerPartySec and "Thanks in /p" or "Dismiss",
        function()
            if offerPartySec and type(SendChatMessage) == "function" then
                pcall(SendChatMessage, thankMsg, "PARTY")
            end
        end,
        { rotateThankLine = true }
    )
end

function S:ShowLeavePartyToast(fromTurnover, forceHost)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        if self:IsMaxLevelSuppressed() then
            self:HideAndDisarmMaxLevelUI()
        end
        return
    end
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    local isHost = (forceHost == true) or ((forceHost ~= false) and self:IsCurrentGroupHost())
    local prefChannel = fromTurnover and self:GetPointsChatChannel() or self:GetShoutChatChannel()

    if isHost then
        local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
        local bagStillActive = time() <= (self.bagDownUntil or 0)
        local hostLine = self:GetHostLeaveLine()
        local hostMacro, hostShortTag, hostMode = self:GetChatMacroForChannel(hostLine, prefChannel, "SAY", 40)
        hostMacro = self:WithClearDiamondMacro(hostMacro)
        local offerPartySec = inParty and (hostMode ~= "PARTY")
        self._toastKind = "turnover"
        if db.settings.cheekyLeaveMessage ~= false then
            if bagStillActive then
                -- Preserve FU-084: do NOT auto-leave while the host's sleeping bag is still actively down!
                self:ShowToast(
                    "|cfff5a623Host Camp Wrap-Up!|r",
                    "Your sleeping bag is still active! Drop a fun host wrap-up joke so guests finish 3/3 stacks & leave when cozy.",
                    "Host Wrap-Up (" .. hostShortTag .. ")",
                    hostMacro,
                    offerPartySec and "Host Wrap-Up (/p)" or "Dismiss",
                    function()
                        if offerPartySec and type(SendChatMessage) == "function" then
                            pcall(SendChatMessage, hostLine, "PARTY")
                        end
                    end,
                    { hideAfterSay = true, clearDiamondPrefix = true }
                )
            else
                self:ShowToast(
                    "|cfff5a623Wrapping Up Snuggies Camp!|r",
                    "You hosted this camp! Let guests know you're wrapping up so they can finish 3/3 stacks & head out when cozy.",
                    "Wrap-Up & Leave (" .. hostShortTag .. ")",
                    hostMacro,
                    offerPartySec and "Host Wrap-Up (/p)" or "Stay Cozy",
                    function()
                        if offerPartySec and type(SendChatMessage) == "function" then
                            pcall(SendChatMessage, hostLine, "PARTY")
                        end
                    end,
                    { leaveAfterSay = true, clearDiamondPrefix = true }
                )
            end
        else
            self:ShowToast(
                "|cfff5a623Wrapping Up Snuggies Camp!|r",
                "Ready to wrap up hosting and leave party? Make sure your guests have finished their 3/3 Cozy stacks!",
                "Leave Party",
                function()
                    S:PerformLeaveParty()
                end,
                "Stay Cozy",
                function() end
            )
        end
        return
    end

    local guestMacro, guestShortTag, _, guestDispName = self:GetLeaveMacroText(false, prefChannel)
    local title = fromTurnover and "|cff10b9813/3 Snuggies Stacks Reached!|r" or "|cfff5a623Leaving Snuggies Party?|r"
    local body = fromTurnover
        and ("You're maximally cozy (3/3 stacks)! Wave a cheeky goodbye via " .. guestDispName .. " and free up a camp spot?")
        or ("Ready to roll out of the cuddle puddle? Click below to send a cheeky farewell via " .. guestDispName .. " and leave party!")

    self._toastKind = "turnover"
    if db.settings.cheekyLeaveMessage ~= false then
        self:ShowToast(
            title,
            body,
            "Wave Bye & Leave (" .. guestShortTag .. ")",
            guestMacro,
            "Stay Cozy",
            function() end,
            { leaveAfterSay = true }
        )
    else
        self:ShowToast(
            title,
            "You're maximally cozy (3/3 stacks)! Ready to free up a camp spot for the next adventurer?",
            "Leave Party",
            function()
                S:PerformLeaveParty()
            end,
            "Stay Cozy",
            function() end
        )
    end
end

function S:ShowFarewellToast(forceDemo, wasHost)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        if self:IsMaxLevelSuppressed() then
            self:HideAndDisarmMaxLevelUI()
            if forceDemo then
                self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
            end
        end
        return
    end
    if InCombatLockdown and InCombatLockdown() then return end
    local db = self:EnsureDB()
    if not forceDemo then
        if db.settings.cheekyLeaveMessage == false then return end
        if self:IsAutoPaused() then return end
    end
    local isHost = (wasHost == true) or ((wasHost ~= false) and self:IsCurrentGroupHost())
    self._toastKind = "farewell"
    if isHost then
        local hostMacro, hostShortTag, _, hostDispName = self:GetHostLeaveMacroText(self:GetShoutChatChannel())
        hostMacro = self:WithClearDiamondMacro(hostMacro)
        self:ShowToast(
            "|cfff5a623Host Camp Wrap-Up!|r",
            "Wrapped up hosting your Snuggies camp! Drop a fun host wrap-up joke via " .. hostDispName .. " telling campers to grab their stacks & head out.",
            "Host Wrap-Up (" .. hostShortTag .. ")",
            hostMacro,
            "Dismiss",
            function() end,
            { hideAfterSay = true, clearDiamondPrefix = true }
        )
    else
        local guestMacro, guestShortTag, _, guestDispName = self:GetLeaveMacroText(false, self:GetShoutChatChannel())
        self:ShowToast(
            "|cfff5a623Snuggies Farewell!|r",
            "Left the Snuggies camp! Click below to drop a cheeky goodbye via " .. guestDispName .. " (100% hardware-safe, zero taint).",
            "Say Goodbye (" .. guestShortTag .. ")",
            guestMacro,
            "Dismiss",
            function() end,
            { hideAfterSay = true }
        )
    end
end

-- FU-079 + User Channel Selector: 3-Tier Well-Rested / Cozy Stack Point Sayings (Point 1, Point 2, Final Point 3)
-- Outdoors: hardware-gated SecureActionButtonTemplate 1-click toast for General/Say (ZERO ADDON_ACTION_BLOCKED).
-- Inside instances (non-demo, Say mode): safe direct SendChatMessage(..., "SAY").
function S:ShowRestedStackJokeToast(tier, forceDemo)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        if self:IsMaxLevelSuppressed() then
            self:HideAndDisarmMaxLevelUI()
        end
        return
    end
    tier = tonumber(tier) or 1
    if tier < 1 then tier = 1 elseif tier > 3 then tier = 3 end
    local db = self:EnsureDB()
    if not forceDemo then
        if db.settings.restedStackJokes == false then return end
        if self:IsAutoPaused() then return end
    end
    if InCombatLockdown and InCombatLockdown() then return end

    local line = self:NextRestedStackLine(tier)
    local pointsMode = self:GetPointsChatChannel()
    local inInst = false
    if IsInInstance then
        local ok, res = pcall(IsInInstance)
        if ok and res then inInst = true end
    end
    if (not forceDemo) and inInst and pointsMode == "SAY" and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, line, "SAY")
        return
    end

    local macroText, shortTag, resolvedMode, _, fellBack = self:GetChatMacroForChannel(line, pointsMode, "SAY")
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
    -- Host-aware Stack 3/3 handling (preserves FU-084 bagDownUntil protection + never thanks guests for an invite!)
    local isHost = self:IsCurrentGroupHost()
    local isNonLeaderGuest = inParty and (not isHost)
    local title
    if tier == 1 then
        title = "|cfff5a623Cozy Stack 1/3 Gained!|r"
    elseif tier == 2 then
        title = "|cfff5a623Cozy Stack 2/3 Gained!|r"
    else
        title = isHost and "|cff10b981FINAL Stack 3/3 (Host)!|r" or "|cff10b981FINAL Cozy Stack 3/3!|r"
    end
    if fellBack then
        title = title .. " |cffffaa00(Fallback: " .. shortTag .. ")|r"
    end

    local primaryLbl = (resolvedMode == "GENERAL")
        and ("Post Stack " .. tier .. "/3 (" .. shortTag .. ")")
        or ((resolvedMode == "PARTY") and ("Send Stack " .. tier .. "/3 (/p)") or ("Say Stack " .. tier .. "/3 (/s)"))

    local secLabel = "Dismiss"
    local secFn = function() end
    if tier == 3 and isHost and inParty and (not forceDemo) then
        local hostWrapLine = self:GetHostLeaveLine()
        secLabel = "Host Wrap-Up (/p)"
        secFn = function()
            if type(SendChatMessage) == "function" then
                pcall(SendChatMessage, hostWrapLine, "PARTY")
            end
        end
    elseif tier == 3 and isNonLeaderGuest and db.settings.turnoverToast ~= false and (not forceDemo) then
        secLabel = "Leave Party"
        secFn = function()
            S:ShowLeavePartyToast(true, false)
        end
    elseif inParty and resolvedMode ~= "PARTY" then
        secLabel = "Send in /p"
        secFn = function()
            if type(SendChatMessage) == "function" then
                pcall(SendChatMessage, line, "PARTY")
            end
        end
    end

    self._toastKind = "rested" .. tier
    self:ShowToast(
        title,
        '"' .. line .. '"',
        primaryLbl,
        macroText,
        secLabel,
        secFn,
        { rotateRestedTier = tier }
    )
end

-- Hardware-safe 1-click toast for Refresh Camp 15s / 45s banter when user selects General or Say for Points
function S:ShowPointsBanterToast(line, titleText, tier)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    if type(line) ~= "string" or line == "" then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local pointsMode = self:GetPointsChatChannel()
    local macroText, shortTag, resolvedMode, _, fellBack = self:GetChatMacroForChannel(line, pointsMode, "SAY")
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
    local fullTitle = titleText or "|cfff5a623Snuggies Cozy Banter!|r"
    if fellBack then
        fullTitle = fullTitle .. " |cffffaa00(Fallback: " .. shortTag .. ")|r"
    end
    local primaryLbl = (resolvedMode == "GENERAL")
        and ("Post Banter (" .. shortTag .. ")")
        or ((resolvedMode == "PARTY") and "Send Banter (/p)" or "Say Banter (/s)")
    local offerPartySec = inParty and (resolvedMode ~= "PARTY")
    self._toastKind = "rested" .. tostring(tier or 1)
    self:ShowToast(
        fullTitle,
        '"' .. line .. '"',
        primaryLbl,
        macroText,
        offerPartySec and "Send in /p" or "Dismiss",
        function()
            if offerPartySec and type(SendChatMessage) == "function" then
                pcall(SendChatMessage, line, "PARTY")
            end
        end,
        { hideAfterSay = true }
    )
end

-- v1.0.3: Automatic Cozy Stack 1/2/3 & Post-Stack-3 Wrap-Up jokes directly in /p (NO popup window!)
-- Strictly 100% Blizzard TOS-safe: uses "PARTY" when grouped (non-hardware-protected in 1.60.1),
-- or clean local chat print when solo (NEVER calls unprotected open-world "SAY").
function S:SendAutoPartyOrLocalJoke(line, localTag)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    if type(line) ~= "string" or line == "" then return end
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
    if inParty and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, line, "PARTY")
    else
        self:Print("|cfff5a623[" .. tostring(localTag or "Snuggies") .. "]|r " .. line)
    end
end

-- FU-089: Cancel all pending Refresh Camp (0-60s) /p joke timers cleanly if player leaves bag/party early or dies
function S:CancelRefreshCampTimers()
    self._refreshCampGen = (self._refreshCampGen or 0) + 1
    self._refreshCampActive = false
    if type(self._refreshCampTimers) == "table" then
        for i = 1, #self._refreshCampTimers do
            local t = self._refreshCampTimers[i]
            if t and t.Cancel then
                pcall(t.Cancel, t)
            end
        end
    end
    self._refreshCampTimers = {}
end

-- FU-089: Automated Refresh Camp (0-60s) /party joke cadence at 15s and 45s (zero popups, cancels immediately on early exit)
function S:StartRefreshCampCadence(startRem)
    if self._refreshCampActive or self._refreshCampDone then return end
    if self:IsAutoPaused() then return end
    self:CancelRefreshCampTimers()
    self._refreshCampActive = true
    self._refreshCampStartRem = tonumber(startRem) or 0
    local gen = self._refreshCampGen
    local steps = {
        { delay = 15, tier = 1, tag = "Refresh 15s" },
        { delay = 45, tier = 2, tag = "Refresh 45s" },
    }
    for i = 1, #steps do
        local st = steps[i]
        local function fireStep()
            if S._refreshCampGen ~= gen or (not S._refreshCampActive) then return end
            if S:IsAutoPaused() then
                S:CancelRefreshCampTimers()
                return
            end
            local db = S:EnsureDB()
            if db.settings.restedStackJokes == false then return end
            local hasCampfire, stacks, _, inBag = S:ScanUnitBuffs("player")
            local isRestingNow = (IsResting and IsResting()) and true or false
            if not (inBag or hasCampfire or isRestingNow) or stacks < 3 then
                S:CancelRefreshCampTimers()
                return
            end
            local line = S:NextRestedStackLine(st.tier)
            if S:GetPointsChatChannel() == "PARTY" then
                S:SendAutoPartyOrLocalJoke(line, st.tag)
            else
                -- Strictly Blizzard TOS / hardware-event compliant: General & Say outdoors MUST fire via 1-click toast
                S:ShowPointsBanterToast(line, "|cfff5a623Snuggies " .. st.tag .. " Banter!|r", st.tier)
            end
        end
        if C_Timer and C_Timer.NewTimer then
            tinsert(self._refreshCampTimers, C_Timer.NewTimer(st.delay, fireStep))
        elseif C_Timer and C_Timer.After then
            C_Timer.After(st.delay, fireStep)
        end
    end
end

-- FU-089 Mode A: Zero-Popup Camp Completion Checkout (Full 3/3 or Refresh 60s)
-- Guests: auto /p farewell joke -> 1.75s delivery beat -> opt-in C_PartyInfo.LeaveParty() -> Raid Warning stand cue.
-- Hosts:  auto /p HOST_LEAVE_LINES wrap-up joke -> Raid Warning stand cue -> HARD FU-084 GUARD: NEVER auto-leaves party!
function S:OnCampComplete(mode)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    if self._wrapUpJokeSent then return end
    self._wrapUpJokeSent = true
    self.turnoverNotified = true
    self:CancelRefreshCampTimers()

    local db = self:EnsureDB()
    local isRefresh = (mode == "refresh")
    local wasHostAtComplete = self:IsCurrentGroupHost()
    local delayBeforeWrap = isRefresh and 0.15 or 2.0

    local function runCheckout()
        if S:IsAutoPaused() then return end
        local isHostNow = wasHostAtComplete or S:IsCurrentGroupHost()
        local pointsMode = S:GetPointsChatChannel()

        if isHostNow then
            -- HARD FU-084 GUARD: Hosts NEVER auto-leave their camp party!
            if db.settings.cheekyLeaveMessage ~= false then
                if pointsMode == "PARTY" then
                    S:SendAutoPartyOrLocalJoke(S:GetHostLeaveLine(), "Host Wrap-Up")
                else
                    -- Strictly hardware-safe 1-click General/Say wrap-up toast (never auto-leaves host)
                    S:ShowLeavePartyToast(true, true)
                end
            end
            local rwHost = isRefresh
                and "Buff Refreshed (Host)! Tap Space/W to stand -- keeping camp open for latecomers!"
                or "3/3 Well-Rested (Host)! Tap Space/W to stand -- keeping camp open for latecomers!"
            S:ShowRaidWarning(rwHost, true)
            return
        end

        local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())

        -- If user chose General or Say for Points messages: use 1-click hardware-safe farewell/leave toast (Blizzard TOS)
        if pointsMode ~= "PARTY" and db.settings.cheekyLeaveMessage ~= false then
            if inParty then
                S:ShowLeavePartyToast(true, false)
            else
                S:ShowFarewellToast(false, false)
            end
            local rwPrompt = isRefresh
                and "Buff Refreshed! Click toast to share farewell & leave, then tap Space/W to stand!"
                or "3/3 Well-Rested! Click toast to share farewell & leave, then tap Space/W to stand!"
            S:ShowRaidWarning(rwPrompt, true)
            return
        end

        -- Guest checkout (Party mode): send /p farewell joke first, then wait 1.75s before auto-LeaveParty() so party hears it!
        if db.settings.cheekyLeaveMessage ~= false then
            S:SendAutoPartyOrLocalJoke(S:NextCheekyLeaveLine(), "Camp Farewell")
        end

        if inParty and db.settings.autoLeaveWhenRested ~= false then
            local function finishGuestLeave()
                if S:IsAutoPaused() then return end
                local stillInParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
                -- Re-check Host guard right before leaving so a promoted leader or new bag owner is NEVER auto-left!
                if stillInParty and (not S:IsCurrentGroupHost()) then
                    S:PerformLeaveParty()
                    local rwLeft = isRefresh
                        and "Buff Refreshed! Left camp party -- tap Space/W to stand & roll!"
                        or "3/3 Well-Rested! Left camp party -- tap Space/W to stand & roll!"
                    S:ShowRaidWarning(rwLeft, true)
                end
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(1.75, finishGuestLeave)
            else
                finishGuestLeave()
            end
        else
            local rwStay = isRefresh
                and "Buff Refreshed! Tap Space/W to stand & roll!"
                or "3/3 Well-Rested! Tap Space/W to stand & roll!"
            S:ShowRaidWarning(rwStay, true)
        end
    end

    if C_Timer and C_Timer.After and delayBeforeWrap > 0 then
        C_Timer.After(delayBeforeWrap, runCheckout)
    else
        runCheckout()
    end
end

function S:OnRestedStackGained(newStacks)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    newStacks = tonumber(newStacks) or 0
    if newStacks < 1 or newStacks > 3 then return end
    local db = self:EnsureDB()
    if db.settings.restedStackJokes == false then return end
    if self:IsAutoPaused() then return end

    -- Strict deduplication: fire exactly 1 joke per stack increment per camp session
    self._stackJokeSent = self._stackJokeSent or {}
    self._stackJokeSentAt = self._stackJokeSentAt or {}
    local nowTs = time()
    if self._stackJokeSent[newStacks] and (nowTs - (self._stackJokeSentAt[newStacks] or 0)) < 120 then
        return
    end
    self._stackJokeSent[newStacks] = true
    self._stackJokeSentAt[newStacks] = nowTs

    local pointsMode = self:GetPointsChatChannel()
    if pointsMode == "PARTY" then
        local line = self:NextRestedStackLine(newStacks)
        self:SendAutoPartyOrLocalJoke(line, "Stack " .. newStacks .. "/3")

        -- FU-089 Mode A: After Stack 3/3 is gained, run zero-popup checkout (Host wrap-up + stay / Guest farewell + opt-in auto-leave + Raid Warning)
        if newStacks == 3 then
            self:OnCampComplete("full")
        end
        return
    end

    -- General or Say selected for Points: strictly 100% Blizzard TOS hardware-safe 1-click toast (never fires unattended General/Say!)
    self:ShowRestedStackJokeToast(newStacks, false)
    if newStacks == 3 then
        self.turnoverNotified = true
        self:CancelRefreshCampTimers()
        local modeLabel = (pointsMode == "GENERAL") and "General" or "/s"
        self:ShowRaidWarning("3/3 Well-Rested! Click the Snuggies toast to post in " .. modeLabel .. ", then tap Space/W to stand!", true)
    end
end

function S:SayThankYouForSnuggies()
    local inCity, cityName = self:IsInCapitalCity()
    if inCity then
        self:Print("Snuggies automatically turns OFF inside Capital Cities (" .. tostring(cityName or "Capital City") .. ").")
        return
    end
    if self:IsMaxLevelSuppressed() then
        self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
        return
    end
    local shoutMode = self:GetShoutChatChannel()
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
    if shoutMode == "PARTY" and inParty and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, self:GetThankYouMessage(), "PARTY")
        return
    end
    local inInst = false
    if IsInInstance then
        local ok, res = pcall(IsInInstance)
        if ok and res then inInst = true end
    end
    if inInst and shoutMode == "SAY" and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, self:GetThankYouMessage(), "SAY")
        return
    end
    self:ShowThankYouToast(true)
    local _, shortTag = self:ResolveHardwareChatTarget(shoutMode, "SAY")
    self:Print("Click the toast button to send your cheeky thank-you in |cff10b981" .. shortTag .. "|r (500 lines + live Campfire/Bag/Tent XP% buff ask!).")
end

function S:LeaveSnuggiesPartyWithFarewell()
    local inCity, cityName = self:IsInCapitalCity()
    if inCity then
        self:Print("Snuggies automatically turns OFF inside Capital Cities (" .. tostring(cityName or "Capital City") .. ").")
        return
    end
    if self:IsMaxLevelSuppressed() then
        if IsInGroup and IsInGroup() then
            self:PerformLeaveParty()
        else
            self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
        end
        return
    end
    local db = self:EnsureDB()
    local _, shortTag = self:ResolveHardwareChatTarget(self:GetShoutChatChannel(), "SAY")
    if IsInGroup and IsInGroup() then
        if db.settings.cheekyLeaveMessage == false then
            self:PerformLeaveParty()
            return
        end
        self:ShowLeavePartyToast(false)
        self:Print("Click the toast button to send your cheeky farewell in |cfff5a623" .. shortTag .. "|r and leave cleanly!")
    else
        self:ShowFarewellToast(true)
        self:Print("Previewing cheeky Snuggies farewell toast (click the toast button to test in |cfff5a623" .. shortTag .. "|r).")
    end
end

-- Open-world Blizzard API blocks addon SendChatMessage(..., "SAY"/"CHANNEL") outside instances;
-- route /snuggies ask & /snuggies say safely to the 1-click SecureActionButtonTemplate toast when outdoors.
function S:SayLookingForSnuggies()
    local inCity, cityName = self:IsInCapitalCity()
    if inCity then
        self:Print("Snuggies automatically turns OFF inside Capital Cities (" .. tostring(cityName or "Capital City") .. "). Step outside the city to ask for Snuggies!")
        return
    end
    if self:IsMaxLevelSuppressed() then
        self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
        return
    end
    self._lastAskClickedAt = time()
    local shoutMode = self:GetShoutChatChannel()
    local inParty = (IsInGroup and IsInGroup()) and not (IsInRaid and IsInRaid())
    if shoutMode == "PARTY" and inParty and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, self:GetAskLine(), "PARTY")
        return
    end
    local inInst = false
    if IsInInstance then
        local ok, res = pcall(IsInInstance)
        if ok and res then inInst = true end
    end
    if inInst and shoutMode == "SAY" and type(SendChatMessage) == "function" then
        pcall(SendChatMessage, self:GetAskLine(), "SAY")
        return
    end
    if InCombat() then
        self._pendingPostCombatSayMode = "ask"
        self:Print("In combat -- your 1-click Snuggies Ask toast will pop automatically the instant combat ends!")
        return
    end
    self:ShowRefreshToast(true, nil, "ask")
    local _, shortTag = self:ResolveHardwareChatTarget(shoutMode, "SAY")
    self:Print("Click |cfff5a623'Ask for Snuggies (" .. shortTag .. ")'|r on the toast (rotates 500 WoW: Forever lines; change channel via |cff00ff00/snuggies channel|r).")
end

-- ERR-107: Ergonomic /snuggies s & /snuggies say (/snug s, /snug say) handler:
--   * /snuggies say (or /snug s): sends directly in /s inside instances, or pops the 1-click /s Host Invite toast
--     (when hosting) or 1-click /s Ask toast (when seeking) outdoors!
--   * /snuggies say channel | on: sets Ask/Host/Thanks shout channel to Say (/s) with clear feedback.
function S:TriggerQuickSayCommand(subArg)
    local arg = str_lower(Trim(subArg or ""))
    if arg == "channel" or arg == "on" or arg == "shouts" or arg == "shout" then
        self:SetShoutChatChannel("SAY", false)
        return
    elseif arg == "all" or arg == "both" then
        self:SetPointsChatChannel("SAY", true)
        self:SetShoutChatChannel("SAY", true)
        self:Print("All Snuggies channels set to |cff00ff00Say (/s)|r -- 1-click hardware-safe buttons outdoors per Blizzard TOS.")
        return
    elseif arg == "points" or arg == "stacks" then
        self:SetPointsChatChannel("SAY", false)
        return
    elseif arg == "thanks" or arg == "thank" or arg == "ty" then
        self:SayThankYouForSnuggies()
        return
    elseif arg == "leave" or arg == "bye" then
        self:LeaveSnuggiesPartyWithFarewell()
        return
    end

    local inCity, cityName = self:IsInCapitalCity()
    if inCity then
        self:Print("Snuggies automatically turns OFF inside Capital Cities (" .. tostring(cityName or "Capital City") .. "). Step outside the city to ask or host Snuggies!")
        return
    end
    if self:IsMaxLevelSuppressed() then
        self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
        return
    end

    local db = self:EnsureDB()
    local forceHost = (arg == "host" or arg == "invite")
    local forceAsk = (arg == "ask" or arg == "lf")
    local isHosting = (not forceAsk) and (forceHost or db.settings.hostEnabled == true or self:IsCurrentGroupHost())

    local inInst = false
    if IsInInstance then
        local ok, res = pcall(IsInInstance)
        if ok and res then inInst = true end
    end
    if inInst and type(SendChatMessage) == "function" then
        local line = isHosting and self:GetHostInviteLine() or self:GetAskLine()
        pcall(SendChatMessage, SanitizeChatLine(line, 250), "SAY")
        return
    end

    if InCombat() then
        self._pendingPostCombatSayMode = isHosting and "host" or "ask"
        self:Print("In combat -- your 1-click Snuggies /s toast will pop automatically the instant combat ends!")
        return
    end

    if isHosting and self:HasPartyRoom() then
        self:ShowHostInviteToast(true)
        local _, shortTag = self:ResolveHardwareChatTarget(self:GetShoutChatChannel(), "SAY")
        self:Print("Click |cff00ff00'Invite for Snuggies (" .. shortTag .. ")'|r on the toast to post your Host shout!")
        return
    end

    self._lastAskClickedAt = time()
    self:ShowRefreshToast(true, nil, "ask")
    local _, shortTag = self:ResolveHardwareChatTarget(self:GetShoutChatChannel(), "SAY")
    self:Print("Click |cfff5a623'Ask for Snuggies (" .. shortTag .. ")'|r on the toast (rotates 500 WoW: Forever lines; change channel via |cff00ff00/snuggies channel|r).")
end

-- ============================================================
-- Chat Matching (FU-061 + FU-068 + FU-069 O(1) Dictionary &
-- Thesaurus Token Classifier), Host Auto-Invite & Deduplication
-- ============================================================

local function MakeWordSet(list)
    local t = {}
    for i = 1, #list do
        t[list[i]] = true
    end
    return t
end

-- Pre-compiled O(1) False-Positive Exclusion Dictionaries (Host, Trade/LFG, Post-Buff Exits)
local HOST_EXCLUSION_WORD_SET = MakeWordSet({
    "hosting",
})

local HOST_EXCLUSION_BIGRAM_SET = MakeWordSet({
    "join me",
    "bag down",
    "putting bag",
    "dropping bag",
    "giving snuggies",
    "whisper for",
    "pst for",
    "whisper me",
    "pst me",
    "inviting for",
})

local HOST_EXCLUSION_TRIGRAM_SET = MakeWordSet({
    "ask for snuggies",
    "bag is down",
    "dropped a bag",
    "dropped my bag",
    "put bag down",
    "putting down bag",
    "dropping a bag",
    "drop my bag",
    "i have bag",
    "have a bag", -- only excluded when preceded by i/we via 4-gram check below? Kept strictly i/we below!
})
HOST_EXCLUSION_TRIGRAM_SET["have a bag"] = nil -- allow seeker asks like "anyone have a bag?"

local HOST_EXCLUSION_PHRASE_FALLBACK = {
    "i have a bag",
    "we have a bag",
    "putting down a bag",
}

local HARD_TRADE_LFG_WORD_SET = MakeWordSet({
    "wtb", "wts", "wtt", "selling", "buying", "lfm",
})

local DUNGEON_LFG_WORD_SET = MakeWordSet({
    "rfc", "wc", "dm", "vc", "sfk", "bfd", "gnomer", "sm",
    "rfk", "rfd", "ulda", "zf", "mara", "brd", "lbrs", "ubrs",
    "strat", "scholo", "mc", "ony", "bwl", "zg", "aq20", "aq40", "naxx",
})

local TRADE_LFG_BIGRAM_SET = MakeWordSet({
    "lf tank", "lf heal", "lf healer", "lf heals", "lf dps",
    "need tank", "need heal", "need healer", "need dps",
})

local HARD_EXIT_WORD_SET = MakeWordSet({
    "leaving", "nvm",
})

local HARD_EXIT_BIGRAM_SET = MakeWordSet({
    "already got", "already have",
    "no thanks", "no ty", "all set", "good now",
    "freeing up", "making room", "rotating out", "stepping out", "scooting out", "all buffed", "yielding my",
})

local HARD_EXIT_TRIGRAM_SET = MakeWordSet({
    "have 3 3", "got 3 3",
})

local SEEKER_3OF3_ASK_WORD_SET = MakeWordSet({
    "inv", "invite", "invites", "join", "seeking", "lf", "lfg",
})

local DONE_3OF3_WORD_SET = MakeWordSet({
    "already", "got", "have", "achieved", "unlocked", "reached", "max", "done", "finished", "complete",
})

local SOFT_POLITE_WORD_SET = MakeWordSet({
    "thanks", "thx", "ty", "tyvm",
})

local SOFT_POLITE_BIGRAM_SET = MakeWordSet({
    "thank you",
})

local GRATITUDE_FOR_BIGRAM_SET = MakeWordSet({
    "thanks for", "thx for", "ty for", "tyvm for",
})

local GRATITUDE_FOR_TRIGRAM_SET = MakeWordSet({
    "thank you for",
})

local FULL_QUESTION_ASK_WORD_SET = MakeWordSet({
    "room", "spot", "spots", "slot", "slots", "space",
    "inv", "invite", "invites", "join", "pls", "plz", "please",
})

-- Pre-compiled O(1) Tier 1 Dictionary & Thesaurus (Direct Snuggies / Cuddle / Sleep Synonyms)
local TIER1_WORD_SET = MakeWordSet({
    "snuggies", "snuggie", "snuggy", "snuggs", "snug", "snugs",
    "snuggle", "snuggles", "snuggling", "snuggled", "snuggly",
    "cuddle", "cuddles", "cuddling", "cuddled", "cuddly",
    "hug", "hugs", "hugging",
    "spoon", "spooning", "spoons",
    "nuzzle", "nuzzling", "nestle", "nestling",
    "bedroll", "bedrolls", "blanket", "blankets", "blankie", "blankies",
    "quilt", "quilts", "pillow", "pillows",
    "sleepingbag", "slumber", "slumberparty", "sleepover",
    "naptime", "snooze", "snoozing", "doze", "dozing", "siesta",
    "zzzz", "zzz",
    "pajamas", "pjs", "onesie", "cocoon", "burrito",
    "hibernate", "hibernating", "tuck", "tucked",
    "smores", "marshmallow", "marshmallows", "cocoa", "coziness",
})

local TIER1_BIGRAM_SET = MakeWordSet({
    "nap time", "slumber party", "cuddle puddle", "snuggle time",
})

-- O(1) Collapsed-repeat Tier 1 stems (catches "cuuuddlesss", "snugggiesss", "snugggle", "zzzzzz")
local TIER1_DEDUP_WORD_SET = MakeWordSet({
    "snugies", "snugie", "snugy", "snugs", "snug",
    "snugle", "snugles", "snugling", "snugled", "snugly",
    "cudle", "cudles", "cudling", "cudled", "cudly",
    "spon", "spons", "sponing", "nuzle", "nuzling",
    "blankie", "blankies", "pilow", "pilows",
    "snoze", "snozing", "z", "zz", "pajamas", "burito",
})

local EXACT_SNUGGIES_WORD_SET = MakeWordSet({
    "snuggies", "snuggie", "snuggy", "snuggs", "snug", "snugs",
})

local EXACT_SNUGGIES_DEDUP_SET = MakeWordSet({
    "snugies", "snugie", "snugy", "snugs", "snug",
})

-- Pre-compiled O(1) Tier 2 Dictionary & Thesaurus (Camp / Bag / Tent / Rested / Warmth Topics)
local TIER2_WORD_SET = MakeWordSet({
    "sleepingbag", "cozy", "coziest", "comfy", "toasty", "warm", "warmth", "roasty",
    "campfire", "campfires", "bonfire", "firepit", "tent", "canopy", "camp", "camping",
    "bunk", "cot", "hammock", "mattress", "nap", "napping", "sleep", "sleeping", "sleepy",
    "rest", "rested", "wellrested", "buff", "stack", "stacks", "refresh",
    "frostbite", "frostbolts", "freezing", "chilly", "shivering", "shivers", "candle",
})

local TIER2_BIGRAM_SET = MakeWordSet({
    "sleeping bag", "sleep bag", "cozy bag", "cozy fire",
    "bag buff", "bag inv", "bag invite", "bag group", "bag party", "bag refresh",
    "camp buff", "camp inv", "camp invite", "camp fire",
    "tent buff", "tent inv", "tent invite",
    "xp buff", "exp buff", "bonus xp", "xp bonus", "sleeping bag",
    "well rested", "rested buff", "rested xp", "rested exp",
    "buff inv", "buff invite", "buff group", "buff party", "buff refresh",
    "sleeping buff",
})

-- Pre-compiled O(1) Request / Join / Invite Intent Dictionary
local REQUEST_INTENT_WORD_SET = MakeWordSet({
    "inv", "invite", "invites", "inviting", "join", "group", "grp", "party", "pt",
    "lf", "lfg", "need", "needs", "needing", "want", "wants",
    "share", "sharing", "room", "spot", "spots", "slot", "slots", "space",
    "pls", "plz", "please", "beg", "begging", "spare", "lend", "borrow",
    "adopt", "rescue", "save", "warm", "thaw", "defrost", "comfort", "heal",
    "hook", "squeeze", "hop", "pop", "tag", "crash", "hide", "charge", "throw",
    "anyone", "anybody", "any", "where", "who", "trade", "translate", "translates",
    "seeking", "apply", "refresh", "mind",
})

local REQUEST_INTENT_BIGRAM_SET = MakeWordSet({
    "can i", "could i", "may i", "got room", "have room", "got a", "have a",
    "is there", "who has", "looking for", "hop in", "get in", "pop in",
    "tag along", "buff me", "open spot", "any room", "any spot",
    "let me", "prescribe me", "warm me", "thaw me",
})

local REQUEST_INTENT_TRIGRAM_SET = MakeWordSet({
    "hook me up", "let me in", "let me hide", "can i join", "can i share",
})

local CASUAL_COMMENT_WORD_SET = MakeWordSet({
    "nice", "cool", "awesome", "neat", "love", "pretty", "sick",
})

local WHISPER_SHORT_WORD_SET = MakeWordSet({
    "inv", "invite", "bag", "buff", "cuddle", "cuddles", "snug", "snuggie", "snuggies", "snuggy",
    "snuggle", "tent", "camp", "rested", "cozy", "xp", "refresh", "join", "spot", "room", "me",
})

-- Single-pass zero-table-allocation O(1) token classifier
function S:ClassifySnuggiesChat(msg, event)
    if type(msg) ~= "string" or msg == "" then
        return "IGNORE", "none", "empty"
    end
    local rawLow = str_lower(Trim(msg))
    if rawLow == "" then
        return "IGNORE", "none", "empty"
    end
    local hasThreeOfThree = (str_find(rawLow, "3/3", 1, true) ~= nil)

    local hasQuestion = (str_find(rawLow, "?", 1, true) ~= nil)
    local norm = Trim(str_gsub(str_gsub(rawLow, "[%p]+", " "), "%s+", " "))
    if norm == "" then
        return "IGNORE", "none", "empty"
    end

    -- Check the 3 rare 4-word host exclusion phrases once
    local padded = " " .. norm .. " "
    for i = 1, #HOST_EXCLUSION_PHRASE_FALLBACK do
        local ph = HOST_EXCLUSION_PHRASE_FALLBACK[i]
        if str_find(padded, " " .. ph .. " ", 1, true) then
            return "IGNORE", "excluded", "host(" .. ph .. ")"
        end
    end

    local wordCount = 0
    local prevTok = nil
    local prev2Tok = nil
    local exactSnuggies = false
    local hasSleepingBagTopic = false
    local tier1Reason = nil
    local tier2Topic = nil
    local intentReason = hasQuestion and "?" or nil
    local nonThanksIntentReason = hasQuestion and "?" or nil
    local hasRoomOrJoinAsk = false
    local hasSoftPolite = nil
    local hasGratitudeFor = nil
    local hasFullWord = false
    local hasFreeSnuggies = false
    local hasSeeker3of3Ask = false
    local hasDone3of3Word = false
    local dungeonWord = nil
    local hasCasual = false
    local whisperWord = nil

    for tok in str_gmatch(norm, "%S+") do
        wordCount = wordCount + 1
        local bigram = prevTok and (prevTok .. " " .. tok) or nil
        local trigram = (prev2Tok and bigram) and (prev2Tok .. " " .. bigram) or nil

        -- 1. Hard O(1) False-positive exclusion checks (host ads, WTS/WTB/LFM, hard exits abort immediately)
        if HOST_EXCLUSION_WORD_SET[tok] then
            return "IGNORE", "excluded", "host(" .. tok .. ")"
        end
        if bigram and HOST_EXCLUSION_BIGRAM_SET[bigram] then
            return "IGNORE", "excluded", "host(" .. bigram .. ")"
        end
        if trigram and HOST_EXCLUSION_TRIGRAM_SET[trigram] then
            return "IGNORE", "excluded", "host(" .. trigram .. ")"
        end
        if HARD_TRADE_LFG_WORD_SET[tok] then
            return "IGNORE", "excluded", "lfg/trade(" .. tok .. ")"
        end
        if bigram and TRADE_LFG_BIGRAM_SET[bigram] then
            return "IGNORE", "excluded", "lfg(" .. bigram .. ")"
        end
        if HARD_EXIT_WORD_SET[tok] then
            return "IGNORE", "excluded", "exit(" .. tok .. ")"
        end
        if bigram and HARD_EXIT_BIGRAM_SET[bigram] then
            return "IGNORE", "excluded", "exit(" .. bigram .. ")"
        end
        if trigram and HARD_EXIT_TRIGRAM_SET[trigram] then
            return "IGNORE", "excluded", "exit(" .. trigram .. ")"
        end

        -- Track soft context exclusions (evaluated after scanning all tokens so polite /s requests aren't dropped!)
        if (not dungeonWord) and DUNGEON_LFG_WORD_SET[tok] then
            dungeonWord = tok
        end
        if tok == "full" then
            hasFullWord = true
        end
        if bigram == "free snuggies" then
            hasFreeSnuggies = true
        end
        if SEEKER_3OF3_ASK_WORD_SET[tok] or (bigram and (bigram == "can i" or bigram == "could i" or bigram == "may i")) then
            hasSeeker3of3Ask = true
        end
        if DONE_3OF3_WORD_SET[tok] then
            hasDone3of3Word = true
        end
        if (not hasSoftPolite) then
            if SOFT_POLITE_WORD_SET[tok] then
                hasSoftPolite = tok
            elseif bigram and SOFT_POLITE_BIGRAM_SET[bigram] then
                hasSoftPolite = bigram
            end
        end
        if (not hasGratitudeFor) then
            if bigram and GRATITUDE_FOR_BIGRAM_SET[bigram] then
                hasGratitudeFor = bigram
            elseif trigram and GRATITUDE_FOR_TRIGRAM_SET[trigram] then
                hasGratitudeFor = trigram
            end
        end
        if (not hasRoomOrJoinAsk) and FULL_QUESTION_ASK_WORD_SET[tok] then
            hasRoomOrJoinAsk = true
        end

        -- 2. O(1) Exact snuggies word & Tier 1 dictionary/thesaurus checks
        if not exactSnuggies then
            if EXACT_SNUGGIES_WORD_SET[tok] then
                exactSnuggies = true
            end
        end
        if tok == "sleepingbag" or (bigram and (bigram == "sleeping bag" or bigram == "sleep bag" or bigram == "cozy bag")) then
            hasSleepingBagTopic = true
        end
        if not tier1Reason then
            if TIER1_WORD_SET[tok] then
                tier1Reason = "tier1:" .. tok
            elseif bigram and TIER1_BIGRAM_SET[bigram] then
                tier1Reason = "tier1:" .. bigram
            elseif #tok >= 4 then
                local dtok = str_gsub(tok, "(%a)%1+", "%1")
                if EXACT_SNUGGIES_DEDUP_SET[dtok] then
                    exactSnuggies = true
                    tier1Reason = "tier1:" .. dtok
                elseif TIER1_DEDUP_WORD_SET[dtok] then
                    tier1Reason = "tier1:" .. dtok
                elseif str_find(dtok, "snugie", 1, true) or str_find(dtok, "snugy", 1, true) then
                    exactSnuggies = true
                    tier1Reason = "tier1:" .. dtok
                elseif str_find(dtok, "snugl", 1, true) or str_find(dtok, "cudl", 1, true) then
                    tier1Reason = "tier1:" .. dtok
                end
            end
        end

        -- 3. O(1) Tier 2 topic & request-intent dictionary checks
        if not tier2Topic then
            if bigram and TIER2_BIGRAM_SET[bigram] then
                tier2Topic = bigram
            elseif TIER2_WORD_SET[tok] then
                tier2Topic = tok
            end
        end
        if not intentReason then
            if trigram and REQUEST_INTENT_TRIGRAM_SET[trigram] then
                intentReason = trigram
            elseif bigram and REQUEST_INTENT_BIGRAM_SET[bigram] then
                intentReason = bigram
            elseif REQUEST_INTENT_WORD_SET[tok] then
                intentReason = tok
            end
        end
        if not nonThanksIntentReason then
            if trigram and REQUEST_INTENT_TRIGRAM_SET[trigram] then
                nonThanksIntentReason = trigram
            elseif bigram and REQUEST_INTENT_BIGRAM_SET[bigram] then
                nonThanksIntentReason = bigram
            elseif REQUEST_INTENT_WORD_SET[tok] and tok ~= "inviting" then
                nonThanksIntentReason = tok
            end
        end

        if (not hasCasual) and CASUAL_COMMENT_WORD_SET[tok] then
            hasCasual = true
        end
        if (not whisperWord) and WHISPER_SHORT_WORD_SET[tok] then
            whisperWord = tok
        end

        prev2Tok = prevTok
        prevTok = tok
    end

    -- Evaluate context-sensitive soft exclusions AFTER scanning the full message:
    -- 0) "3/3" excludes stack-3 celebrations & "got 3/3" exits, while allowing seekers explicitly asking for an
    --    invite to earn 3/3 ("seeking warm bedroll and 3/3 Well-Rested stacks -- snuggies invite?" -> INVITE!)
    if hasThreeOfThree and ((not hasSeeker3of3Ask) or hasDone3of3Word) then
        return "IGNORE", "excluded", "exit(3/3)"
    end
    -- 0b) "free snuggies" excludes host ads ("free snuggies here!"), while allowing seeker questions/pleas
    --     ("Is this the line for free snuggies? Invite please!" -> INVITE!)
    if hasFreeSnuggies and not (hasQuestion and hasSeeker3of3Ask) then
        return "IGNORE", "excluded", "host(free snuggies)"
    end
    -- 1) Polite words ("ty", "thx", "thanks", "thank you") exclude ONLY when thanking ("thanks for ...") or when
    --    there is NO request/join intent ("thanks for the snuggies!" -> IGNORE; "inv for snuggies pls ty!" -> INVITE!)
    if hasGratitudeFor then
        return "IGNORE", "excluded", "exit(" .. hasGratitudeFor .. ")"
    end
    if hasSoftPolite and (not nonThanksIntentReason) then
        return "IGNORE", "excluded", "exit(" .. hasSoftPolite .. ")"
    end
    -- 2) "full" excludes ONLY when not paired with a question or room/spot/invite request
    --    ("camp is full" -> IGNORE; "are you full or room for snuggies?" -> INVITE!)
    if hasFullWord and not (hasQuestion or hasRoomOrJoinAsk) then
        return "IGNORE", "excluded", "exit(full)"
    end
    -- 3) Dungeon abbreviations ("brd", "sm", "dm", "wc", etc.) do NOT block a message that explicitly asks for
    --    Snuggies or a Sleeping Bag ("snuggies inv before brd?" -> INVITE; "lf group for brd" -> IGNORE!)
    if dungeonWord and not ((exactSnuggies or hasSleepingBagTopic) and intentReason) then
        return "IGNORE", "excluded", "lfg/trade(" .. dungeonWord .. ")"
    end

    local db = self:EnsureDB()
    local inviteAll = (db.settings.autoInviteAllRequests ~= false)

    local function resolveAction(tier, reason)
        if inviteAll or exactSnuggies then
            return "INVITE", tier, reason
        end
        if db.settings.redirectDerivatives then
            return "REDIRECT", tier, reason .. " (strict-snuggies redirect)"
        end
        return "IGNORE", tier, reason .. " (strict-snuggies ignored)"
    end

    if tier1Reason then
        return resolveAction("tier1", tier1Reason)
    end

    if tier2Topic then
        if intentReason then
            return resolveAction("tier2", "tier2:" .. tier2Topic .. "+" .. intentReason)
        end
        if wordCount <= 5 and not hasCasual then
            return resolveAction("tier2", "tier2:" .. tier2Topic .. "+short")
        end
    end

    if event == "CHAT_MSG_WHISPER" and wordCount <= 4 and whisperWord then
        return resolveAction("whisper", "whisper:" .. whisperWord)
    end

    return "IGNORE", "none", "no-match"
end

function S:InvitePlayerForSnuggies(senderFull, senderShort, manualClick)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    -- FU-080 Hard Guard: NEVER call InviteUnit when in a party and NOT the party leader
    if IsInGroup and IsInGroup() and UnitIsGroupLeader and not UnitIsGroupLeader("player") then
        self:SuggestInviteToLeader(senderFull, senderShort, false)
        return
    end
    if not manualClick and not self:IsHostActive() then return end
    if manualClick then
        if self:IsAutoPaused() or not self:HasOpenPartySlot() then return end
    end
    local claimExp = self.claimedRequests[str_lower(senderShort)] or 0
    if not manualClick and time() < claimExp then
        return
    end

    self.claimedRequests[str_lower(senderShort)] = time() + self.CLAIM_WINDOW
    self.recentInvited[str_lower(senderShort)] = time()
    self.hostedCurrentGroup = true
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

    -- 3. Optional 1-click shout button so host can post cleanly via hardware click in their selected channel
    -- ERR-054: Never clobber or hide an already-open Host Invite toast; keep live (X/5) count updated until dismissed or 5/5 full!
    local db = self:EnsureDB()
    local _, _, _, hostDispName = self:ResolveHardwareChatTarget(self:GetShoutChatChannel(), "SAY")
    local inviteBody = "Invited " .. senderShort .. " & whispered welcome! Keep clicking below to invite more campers via " .. hostDispName .. "."
    if self.toastFrame and self.toastFrame.IsShown and self.toastFrame:IsShown() and self._toastKind == "host" then
        self:SyncHostInviteToast(inviteBody)
    elseif db.settings.hostSayButtonToast and self:HasPartyRoom() then
        self:ShowHostInviteToast(true, inviteBody)
    end
end

-- FU-080: Non-Leader Suggest Invite to Group Leader (never calls unauthorized InviteUnit!)
function S:SuggestInviteToLeader(targetFull, targetShort, whisperOnly)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    if not (IsInGroup and IsInGroup()) then
        self:Print("You are not currently in a party -- join a camp party first or invite directly.")
        return
    end
    targetShort = (targetShort and targetShort ~= "") and targetShort or StripRealm(targetFull or "")
    if targetShort == "" then return end

    local payload = "SUGGEST|" .. tostring(targetFull or targetShort) .. "|" .. tostring(targetShort)
    self:SendAddonMsg(payload, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")

    local leaderFull, leaderShort = self:GetPartyLeaderName()
    local leaderLabel = (leaderShort and leaderShort ~= "") and leaderShort or "Lead"
    local msg = str_format(
        "Hey %s, %s is looking for a cozy Snuggies invite -- mind tossing them an invite?",
        leaderLabel,
        tostring(targetShort)
    )

    if type(SendChatMessage) == "function" then
        if whisperOnly and leaderFull and leaderFull ~= "" then
            pcall(SendChatMessage, msg, "WHISPER", nil, leaderFull)
            self:Print("Whispered leader |cfff5a623" .. leaderLabel .. "|r asking to invite |cff00ff00" .. tostring(targetShort) .. "|r for Snuggies!")
            return
        end
        pcall(SendChatMessage, msg, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    end
    self:Print("Asked leader |cfff5a623" .. leaderLabel .. "|r in /p to invite |cff00ff00" .. tostring(targetShort) .. "|r for Snuggies!")
end

function S:HandleChatMessage(event, msg, sender)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then return end
    -- ERR-107: Interface 16001 secret-string shield so protected encounter/aura chat values never throw!
    if IsSecretValueSafe(msg) or IsSecretValueSafe(sender) then return end
    msg = SafeUnwrapString(msg, nil)
    sender = SafeUnwrapString(sender, nil)
    if type(msg) ~= "string" or msg == "" or type(sender) ~= "string" or sender == "" then return end

    -- Track incoming Snuggies host welcome whispers (even when player isn't hosting) so joining pops the Thank-You toast
    if event == "CHAT_MSG_WHISPER" then
        local lowMsg = str_lower(msg)
        if str_find(lowMsg, "snuggies", 1, true) or str_find(lowMsg, "sleeping bag", 1, true) or str_find(lowMsg, "cuddle", 1, true) then
            self._lastSnuggiesWhisperAt = time()
        end
    end

    -- FU-068 O(1) Early-Exit: skip all text processing & allocations if neither Host Mode nor Group Suggest is active
    local hostActive = self:IsHostActive()
    local canSuggest = (not hostActive) and (IsInGroup and IsInGroup()) and self:HasPartyRoom() and not self:IsAutoPaused()
    if (not hostActive) and (not canSuggest) then return end

    local _, myName = GetPlayerKey()
    local senderShort = StripRealm(sender)
    if str_lower(senderShort) == str_lower(myName or "") then return end
    if UnitInParty and UnitInParty(senderShort) then return end

    local lowSender = str_lower(senderShort)
    local action, tier, reason = self:ClassifySnuggiesChat(msg, event)
    if action == "IGNORE" then return end

    -- If Host Mode is ON and active, handle full auto-invite & optional strict redirect
    if hostActive then
        if action == "INVITE" then
            -- Avoid re-inviting the same player within 20 seconds
            if (time() - (self.recentInvited[lowSender] or 0)) < 20 then return end
            local jitter = 0.25 + (math_random() * 0.85)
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

            if db.settings.hostSayButtonToast and not (self.toastFrame and self.toastFrame.IsShown and self.toastFrame:IsShown() and self._toastKind == "host") then
                local redirMacro, redirShortTag, _, redirDispName = self:GetChatMacroForChannel("Ask for snuggies if you want an invite!", self:GetShoutChatChannel(), "SAY")
                self._toastKind = "redirect"
                self:ShowToast(
                    "|cfff5a623Sleeping Bag Request Spotted|r",
                    senderShort .. " asked for a camp/bag invite without saying 'snuggies'! Whisper sent -- click below to reply via " .. redirDispName .. " too.",
                    "Post Nudge (" .. redirShortTag .. ")",
                    redirMacro,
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
                "Invite " .. str_sub(senderShort, 1, 16),
                function()
                    S:InvitePlayerForSnuggies(sender, senderShort, true)
                end,
                "Dismiss",
                function() end
            )
        else
            local _, leaderShort = self:GetPartyLeaderName()
            local leaderDisp = (leaderShort and leaderShort ~= "") and leaderShort or "your party leader"
            self._toastKind = "suggest"
            self:ShowToast(
                "|cfff5a623Ask Leader to Invite|r",
                senderShort .. " is looking for a cozy Snuggies invite! Ask " .. leaderDisp .. " in /p (or /w) to invite them?",
                "Ask Leader to Invite " .. str_sub(senderShort, 1, 12),
                function()
                    S:SuggestInviteToLeader(sender, senderShort, false)
                end,
                "Whisper Leader",
                function()
                    S:SuggestInviteToLeader(sender, senderShort, true)
                end
            )
        end
    end
end

-- ============================================================
-- Host Purple Diamond ({rt3} = Raid Target 3) Hardware-Secure Macro Helper
-- ERR-065 + ERR-068:
--   * ZERO direct Lua SetRaidTarget() calls (blocked on WoW: Forever 16001)!
--   * Blizzard's /tm command parses tonumber(msg) directly (does NOT accept [@player]),
--     so we build 100% native macrotext:
--       /target player -> /tm 3 -> /targetlasttarget (or /cleartarget if no target)
--   * Works BOTH solo (not IsInGroup()) AND in a 5-man party as leader/assistant.
--   * PreClick checks GetRaidTargetIndex("player") out of combat so /tm 3 NEVER
--     toggles an existing Purple Diamond OFF, and /tm 0 ONLY runs when marked 3!
-- ============================================================

local function SafeGetRaidTargetIndex(unit)
    if type(GetRaidTargetIndex) ~= "function" then
        return nil, false
    end
    local okIdx, raw = pcall(GetRaidTargetIndex, unit or "player")
    if not okIdx then
        return nil, true
    end
    if raw == nil then
        return nil, false
    end
    if IsSecretValueSafe(raw) then
        return nil, true
    end
    -- Double-shield: compare/convert strictly inside pcall so even if issecretvalue
    -- is absent or Blizzard marks the value secret, it can MATHEMATICALLY NEVER throw!
    local okNum, num = pcall(function()
        if raw == 0 then return 0 end
        for i = 1, 8 do
            if raw == i then return i end
        end
        local n = tonumber(raw)
        if n and n == n then
            return math_floor(n)
        end
        return nil
    end)
    if not okNum then
        return nil, true
    end
    return num, false
end

local function GetPlayerRaidMarkSafe()
    local num, isSecret = SafeGetRaidTargetIndex("player")
    return num, isSecret
end

local function IsPlayerMarkedDiamond()
    local mark, isSecret = GetPlayerRaidMarkSafe()
    if isSecret then
        return (S._hostDiamondApplied == true), true
    end
    return (mark == 3), false
end

local function CanPlayerManageDiamondMark()
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    if IsInRaid and IsInRaid() then
        return false
    end
    if IsInGroup and IsInGroup() then
        local isLead = (UnitIsGroupLeader and UnitIsGroupLeader("player")) and true or false
        local isAssist = (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) and true or false
        if not (isLead or isAssist) then
            return false
        end
    end
    if UnitIsDeadOrGhost then
        local okDead, isDead = pcall(UnitIsDeadOrGhost, "player")
        if okDead and isDead then
            return false
        end
    end
    return true
end

function S:BuildPlayerDiamondMacro(iconIdx)
    local idx = math_floor(tonumber(iconIdx) or 0)
    local hasTarget = (UnitExists and UnitExists("target")) and true or false
    local targetIsSelf = hasTarget and (UnitIsUnit and UnitIsUnit("target", "player")) and true or false
    if targetIsSelf then
        return "/tm " .. tostring(idx)
    elseif hasTarget then
        return "/target player\n/tm " .. tostring(idx) .. "\n/targetlasttarget"
    end
    return "/target player\n/tm " .. tostring(idx) .. "\n/cleartarget"
end

function S:CanUseHostDiamondMacro()
    local db = self:EnsureDB()
    if db.hostDiamondMarker == false or db.settings.hostDiamondMarker == false then
        return false
    end
    if not CanPlayerManageDiamondMark() then
        return false
    end
    local marked3 = IsPlayerMarkedDiamond()
    return not marked3
end

function S:CanClearHostDiamondMacro()
    if not CanPlayerManageDiamondMark() then
        return false
    end
    local marked3 = IsPlayerMarkedDiamond()
    return marked3 == true
end

function S:GetClearDiamondMacro()
    if not self:CanClearHostDiamondMacro() then
        return ""
    end
    return self:BuildPlayerDiamondMacro(0)
end

local function CombineDiamondAndBaseMacro(diamondMacro, baseMacro)
    local raw = tostring(baseMacro or "")
    local cleanBase = Trim(str_gsub(raw, "[\r\n]+", " "))
    if cleanBase == "" then
        return diamondMacro
    end
    local prefix = diamondMacro .. "\n"
    local prefixed = prefix .. cleanBase
    if #prefixed <= 255 then
        return prefixed
    end
    local budget = 255 - #prefix
    local slash, chatBody = cleanBase:match("^(/%S+)%s+(.+)$")
    if slash and chatBody and budget > (#slash + 4) then
        local trimmedBody = SanitizeChatLine(chatBody, budget - (#slash + 1))
        return prefix .. slash .. " " .. trimmedBody
    end
    if budget >= 4 then
        return prefix .. str_sub(cleanBase, 1, budget)
    end
    return str_sub(cleanBase, 1, 255)
end

function S:WithHostDiamondMacro(baseMacro)
    local m = Trim(str_gsub(tostring(baseMacro or ""), "[\r\n]+", " "))
    if m == "" then
        return ""
    end
    if not self:CanUseHostDiamondMacro() then
        return (#m <= 255) and m or str_sub(m, 1, 255)
    end
    return CombineDiamondAndBaseMacro(self:BuildPlayerDiamondMacro(3), m)
end

function S:WithClearDiamondMacro(baseMacro)
    local m = Trim(str_gsub(tostring(baseMacro or ""), "[\r\n]+", " "))
    if m == "" then
        return ""
    end
    if not self:CanClearHostDiamondMacro() then
        return (#m <= 255) and m or str_sub(m, 1, 255)
    end
    return CombineDiamondAndBaseMacro(self:BuildPlayerDiamondMacro(0), m)
end

function S:ShowClearDiamondToast(reasonText)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        self._pendingClearDiamond = false
        self._pendingClearReason = nil
        return false
    end
    if not IsPlayerMarkedDiamond() then
        self._pendingClearDiamond = false
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        self._pendingClearDiamond = true
        self._pendingClearReason = reasonText
        return false
    end
    if not self:CanClearHostDiamondMacro() then return false end
    self._pendingClearDiamond = false
    self._pendingClearReason = nil
    self._toastKind = "cleardiamond"
    local body = (type(reasonText) == "string" and reasonText ~= "")
        and (reasonText .. " Click below to drop your Purple Diamond marker safely.")
        or "Done hosting Snuggies! Click below to drop your Purple Diamond marker safely."
    self:ShowToast(
        "|cffc084fcDone Hosting -- Clear Purple Diamond|r",
        body,
        "Clear Purple Diamond (/tm 0)",
        self:GetClearDiamondMacro(),
        "Keep Marker",
        function()
            S._hostDiamondApplied = false
            S._pendingClearDiamond = false
        end,
        { hideAfterSay = true, clearDiamondClick = true }
    )
    return true
end

function S:OfferClearDiamondIfMarked(reasonText, delaySecs)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        self._pendingClearDiamond = false
        self._pendingClearReason = nil
        return false
    end
    local d = tonumber(delaySecs) or 0
    if d > 0 and C_Timer and C_Timer.After then
        C_Timer.After(d, function()
            if (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) and IsPlayerMarkedDiamond() then
                S:ShowClearDiamondToast(reasonText)
            end
        end)
        return true
    end
    if IsPlayerMarkedDiamond() then
        return self:ShowClearDiamondToast(reasonText)
    end
    return false
end

function S:CancelBagExpiryTimer()
    if self._bagExpiryTimer and self._bagExpiryTimer.Cancel then
        pcall(self._bagExpiryTimer.Cancel, self._bagExpiryTimer)
    end
    self._bagExpiryTimer = nil
end

function S:ScheduleBagExpiryCheck(mins)
    self:CancelBagExpiryTimer()
    local secs = (tonumber(mins) or 5) * 60 + 1
    local function onExpire()
        S._bagExpiryTimer = nil
        if S:IsInCapitalCity() or S:IsMaxLevelSuppressed() then return end
        if time() <= (S.bagDownUntil or 0) then return end
        S:SyncAutoHostMode(false)
        local _, _, _, inBagNow = S:ScanUnitBuffs("player")
        if not inBagNow then
            S:SyncHostDiamondMarker(false, false)
            if IsPlayerMarkedDiamond() then
                S:OfferClearDiamondIfMarked("Your 5-minute Snuggies camp session finished.")
            end
        end
    end
    if C_Timer and C_Timer.NewTimer then
        self._bagExpiryTimer = C_Timer.NewTimer(secs, onExpire)
    elseif C_Timer and C_Timer.After then
        C_Timer.After(secs, onExpire)
    end
end

function S:RefreshLiveSecureDiamondMacros()
    if InCombatLockdown and InCombatLockdown() then return end
    self:RefreshHubSecureButton(false)
    if self.hubHostToggleSecureBtn and self.hubHostToggleSecureBtn:IsShown() then
        local m, willClear, willSet = self:GetHubHostToggleMacroSpec()
        self.hubHostToggleSecureBtn._ranClearDiamond = willClear
        self.hubHostToggleSecureBtn._ranSetDiamond = willSet
        self.hubHostToggleSecureBtn:SetAttribute("macrotext", m)
        self.hubHostToggleSecureBtn:SetAttribute("macrotext1", m)
    end
    if self.hubBagDownSecureBtn and self.hubBagDownSecureBtn:IsShown() then
        local m, willSet = self:GetHubBagDownMacroSpec()
        self.hubBagDownSecureBtn._ranSetDiamond = willSet
        self.hubBagDownSecureBtn:SetAttribute("macrotext", m)
        self.hubBagDownSecureBtn:SetAttribute("macrotext1", m)
    end
    local tf = self.toastFrame
    if tf and tf.IsShown and tf:IsShown() and tf._useSecurePrimary then
        if tf._hostBagClick then
            self:ApplyToastSecureState(nil, self:WithHostDiamondMacro("/use item:" .. SLEEPING_BAG_ITEM_ID))
        elseif tf._rotateHostInvite then
            local rawM = tf._rawHostMacro
            if type(rawM) == "string" and rawM ~= "" then
                self:ApplyToastSecureState(nil, self:WithHostDiamondMacro(rawM))
            else
                local nextMacro, shortTag, _, _, _, _, rawMacro = self:GetHostInviteMacroText()
                tf._rawHostMacro = rawMacro
                self:ApplyToastSecureState("Invite for Snuggies (" .. shortTag .. ")", nextMacro)
            end
        elseif tf._clearDiamondClick then
            self:ApplyToastSecureState(nil, self:GetClearDiamondMacro())
        elseif tf._clearDiamondPrefix then
            local rawM = tf._rawClearMacro
            if type(rawM) == "string" and rawM ~= "" then
                self:ApplyToastSecureState(nil, self:WithClearDiamondMacro(rawM))
            end
        end
    end
end

function S:ApplyHostDiamondMarker()
    -- ERR-065 + ERR-068 + ERR-107: Zero direct Lua SetRaidTarget() calls! Refresh all live secure Host/Toast buttons so
    -- Blizzard's native /target player + /tm 3 (or /tm 0) is always pre-armed safely before any hardware click.
    local db = self:EnsureDB()
    local markNow, isSecret = GetPlayerRaidMarkSafe()
    if (not isSecret) and markNow == 3 then
        self._hostDiamondApplied = true
    end
    if not (InCombatLockdown and InCombatLockdown()) then
        self:RefreshLiveSecureDiamondMacros()
    end
    if db.hostDiamondMarker == false or db.settings.hostDiamondMarker == false then
        return false
    end
    return true
end

function S:ClearHostDiamondMarker(force, offerToast, reasonText)
    local hadMark = IsPlayerMarkedDiamond()
    if (not force) and (not self._hostDiamondApplied) and (not hadMark) then
        return false
    end
    -- ERR-065 + ERR-068 + ERR-075 + ERR-088: Never call direct Lua SetRaidTarget("player", 0);
    -- offer 1-click native /target player + /tm 0 toast whenever done hosting while marked 3!
    if offerToast and hadMark then
        return self:ShowClearDiamondToast(reasonText)
    end
    self._hostDiamondApplied = false
    return false
end

function S:SyncHostDiamondMarker(inBag, forceClear)
    if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
        self:ClearSelfHostMark()
        return
    end
    local db = self:EnsureDB()
    local enabled = (db.hostDiamondMarker ~= false) and (db.settings.hostDiamondMarker ~= false)
    local nowTs = time()
    local isHosting = (db.settings.hostEnabled == true)
        or (nowTs <= (self.bagDownUntil or 0))
        or (self.hostedCurrentGroup == true)
    local inBagNow = (inBag == true)
    local wasInBag = (self._wasInSleepingBag == true)
    local wasHosting = (self._wasHostingDiamond == true)
    local marked3 = IsPlayerMarkedDiamond()

    if marked3 and isHosting then
        self._hostDiamondApplied = true
    end

    if UnitIsDeadOrGhost then
        local okDead, isDead = pcall(UnitIsDeadOrGhost, "player")
        if okDead and isDead then
            self._wasInSleepingBag = false
            self._wasHostingDiamond = false
            self._manualHostDiamondArmed = false
            self:ClearHostDiamondMarker(false, false)
            return
        end
    end

    -- ERR-075: Done hosting (hosting transitioned true -> false, or disabled, or forceClear) while still wearing Purple Diamond -> offer 1-click clear!
    if forceClear or (not enabled) or (not isHosting) or (IsInRaid and IsInRaid()) then
        self._wasInSleepingBag = inBagNow
        self._wasHostingDiamond = false
        self._manualHostDiamondArmed = false
        local shouldOffer = marked3 and (not (IsInRaid and IsInRaid())) and (wasHosting or wasInBag or self._hostDiamondApplied or forceClear)
        self:ClearHostDiamondMarker(forceClear, shouldOffer, "Done hosting Snuggies!")
        return
    end

    self._wasHostingDiamond = true

    -- Transition: Left Cozy Sleeping Bag (inBag: true -> false) -> offer 1-click secure /tm 0 clear if marked!
    if wasInBag and (not inBagNow) then
        self._wasInSleepingBag = false
        self._diamondClearedOnBagExit = true
        self._manualHostDiamondArmed = false
        self:ClearHostDiamondMarker(false, true, "You stepped out of your Cozy Sleeping Bag.")
        return
    end

    -- Transition: Entered / re-entered Cozy Sleeping Bag (inBag == true) while hosting -> arm secure /tm macro!
    if inBagNow then
        self._wasInSleepingBag = true
        self._diamondClearedOnBagExit = false
        self:ApplyHostDiamondMarker()
        return
    end

    self._wasInSleepingBag = false
    local bagActive = (nowTs <= (self.bagDownUntil or 0))
    if (bagActive or self._manualHostDiamondArmed) and (not self._diamondClearedOnBagExit) then
        self:ApplyHostDiamondMarker()
    elseif self._hostDiamondApplied or marked3 then
        -- Bag timer expired while still marked 3 & outside sleeping bag -> offer 1-click clear!
        if (not bagActive) and (not self._manualHostDiamondArmed) then
            self:ClearHostDiamondMarker(false, true, "Your Snuggies hosting session ended.")
        end
    end
end

-- ============================================================
-- Campfire, Buff Refresh & 3/3 Stack Turnover Monitoring
-- ============================================================

function S:EvaluatePlayerBuffs()
    -- FU-126: Full automatic shutoff inside all 8 Horde & Alliance Capital Cities
    if self:IsInCapitalCity() then
        self:UpdateCapitalCityState()
        return
    end
    -- v1.1.2: Full automatic prompt suppression at Level 60 (Max Level)
    if self:IsMaxLevelSuppressed() then
        self:UpdateMaxLevelState()
        return
    end
    -- P0 Res-Popup Safety: auto-hide any Snuggies toast while dead or ghost
    if UnitIsDeadOrGhost then
        local okDead, isDead = pcall(UnitIsDeadOrGhost, "player")
        if okDead and isDead then
            self:CancelHostNudgeTimers()
            self:CancelRefreshCampTimers()
            self:ClearHostDiamondMarker(false)
            self:HideToastIfKind(nil)
            return
        end
    end

    -- FU-089: Keep Host vs. Ask mode automatically synced with Cozy Sleeping Bag (211527) cooldown & active camp lock
    self:SyncAutoHostMode(false)

    local db = self:EnsureDB()
    local hasCampfire, stacks, rem, inBag, hasBonusXP, buffInfo = self:ScanUnitBuffs("player")
    self:SyncHostDiamondMarker(inBag, false)
    local hasBagBuff = (buffInfo and buffInfo.hasBagBuff) and true or false
    local bagExp = (buffInfo and buffInfo.bagExpiration) or 0
    local isRestingNow = (IsResting and IsResting()) and true or false
    local isActivelyRestingAtCamp = inBag or hasCampfire or isRestingNow
    local inAnyGroup = (IsInGroup and IsInGroup()) and true or false
    local warnSecs = (tonumber(db.settings.refreshWarnMins) or 60) * 60
    local popupSecs = self.POPUP_WARN_SECS or 900

    -- Bug #2 fix: Strictly gate Cozy Stack Point celebrations (0->1, 1->2, 2->3) on:
    --   (1) Verified present Cozy/Sleeping Bag buff on "player" (hasBagBuff and stacks 1..3),
    --   (2) Active resting / camp condition (inBag, hasCampfire, or IsResting()),
    --   (3) Strict single-step increment (prevStacks + 1) — never bogus 0->3 after reload/zoning/aura flicker,
    --   (4) Real refresh duration (fresh >= warnSecs OR expirationTime genuinely jumped forward > 30s — NEVER when timer is low!).
    local prevStacks = self.lastStackCount or 0
    local prevExp = self._lastBagExp or 0
    local gainedStack = false
    local refreshedAtMax = false
    if not self._stackBaselineInit then
        self._stackBaselineInit = true
        self.lastStackCount = stacks
        self._lastBagExp = bagExp
    else
        local isStrictIncrement = hasBagBuff and (stacks >= 1 and stacks <= 3) and (stacks == (prevStacks + 1))
        local durationLooksFresh = (rem <= 0) or (rem >= warnSecs) or (bagExp > (prevExp + 30))
        if isStrictIncrement and isActivelyRestingAtCamp and durationLooksFresh then
            self:RecordStat("refresh", 1)
            gainedStack = true
        elseif hasBagBuff and stacks >= 3 and prevStacks >= 3 and isActivelyRestingAtCamp
            and (bagExp > (prevExp + 30)) and (rem >= 6960)
        then
            -- FU-089: Genuine 3/3 -> 3/3 refresh completion (duration jumped to >= 116m while resting at camp!)
            refreshedAtMax = true
        end
        self.lastStackCount = stacks
        self._lastBagExp = bagExp
    end

    -- No refresh needed if:
    --   (1) 3/3 stacks AND Bonus XP buff is active, OR
    --   (2) 3/3 stacks AND >= 60 minutes (warnSecs) remaining (or permanent/0 duration).
    -- If Bonus XP buff is NOT present and 3-stack buff has < 60 minutes left:
    --   FU-089: 60m -> 16m fires Raid Warning milestones (60m / 45m / 30m); clickable Host/Ask popup ONLY at <= 15m!
    local needsRefreshByDuration = (stacks >= 3) and (not hasBonusXP) and (rem > 0 and rem < warnSecs)
    local isFullyCovered = (stacks >= 3) and (not needsRefreshByDuration)

    -- Reset Raid Warning milestone tracker once buff is covered or stacks reset
    if isFullyCovered or stacks < 3 then
        self._raidWarnMilestones = {}
    end

    -- ERR-107: Dismiss passive refresh toast once grouped, inside a bag, gaining stacks, or fully 3/3 covered
    -- (NEVER dismiss just because IsResting() is true in Capital Cities / Inns!). Also dismiss manual "ask" toast
    -- once inside a bag, gaining stacks, or fully covered!
    if inAnyGroup or inBag or gainedStack or isFullyCovered then
        self:HideRefreshToast()
        if inBag or gainedStack or isFullyCovered then
            self:HideToastIfKind("ask")
        end
    end

    -- ERR-054: Keep Host Invite toast visible across 1/5..4/5 joins & sync live count; auto-hide ONLY on 5/5 full (or raid/death)
    self:SyncHostInviteToast()

    -- Reset per-camp stack joke dedupe when Cozy stacks drop to 0
    if stacks == 0 then
        self._stackJokeSent = {}
        self._wrapUpJokeSent = false
        self._refreshCampDone = false
        self:CancelRefreshCampTimers()
    elseif stacks < 3 then
        self._wrapUpJokeSent = false
        self._refreshCampDone = false
        self:CancelRefreshCampTimers()
    end

    -- FU-089: Automated Refresh Camp (0-60s) detection & early-exit cancellation
    local inCampParty = inAnyGroup and (not (IsInRaid and IsInRaid()))
    if hasBagBuff and stacks >= 3 and (inBag or (inCampParty and hasCampfire)) and (rem > 0 and rem < 6900) then
        if not self._refreshCampActive and not self._refreshCampDone then
            self._wrapUpJokeSent = false
            self:StartRefreshCampCadence(rem)
        end
    elseif self._refreshCampActive and (not inBag) and (not isActivelyRestingAtCamp) then
        self:CancelRefreshCampTimers()
    elseif (not inBag) and (not isActivelyRestingAtCamp) and (rem > 0 and rem < 6900) then
        self._refreshCampDone = false
    end

    -- FU-089: Handle verified Refresh Camp (0-60s) completion -> Mode A zero-popup checkout!
    if (refreshedAtMax or (self._refreshCampActive and rem >= 6960 and rem > ((self._refreshCampStartRem or 0) + 60)))
        and (not self._refreshCampDone) and (not self:IsAutoPaused())
    then
        self._refreshCampDone = true
        self:RecordStat("refresh", 1)
        self:HideRefreshToast()
        if inCampParty then
            self._inSnuggiesParty = true
        end
        self:OnCampComplete("refresh")
        return
    end

    -- Fire 3-Tier Cozy Stack Point Saying ONLY on verified real resting+buff stack transitions (NEVER when timer is low!)
    -- v1.0.3: Fires automatically into /p (or local chat when solo) with ZERO popup window!
    if gainedStack and hasBagBuff and isActivelyRestingAtCamp and (not needsRefreshByDuration)
        and stacks >= 1 and stacks <= 3 and db.settings.restedStackJokes ~= false and not self:IsAutoPaused()
    then
        if stacks == 3 then
            self:HideRefreshToast()
            self.turnoverNotified = true
            if inAnyGroup and not (IsInRaid and IsInRaid()) then
                self._inSnuggiesParty = true
            end
        end
        self:OnRestedStackGained(stacks)
        if stacks == 3 then
            return
        end
    end

    if isFullyCovered then
        self:HideRefreshToast()
        -- v1.0.3: Stack 3/3 + Wrap-Up jokes fire automatically in /p with NO farewell/leave popup window!
        if inAnyGroup and (self._inSnuggiesParty or inBag or hasCampfire or self:IsCurrentGroupHost()) then
            self:CheckCampPvPMismatch(false)
        end
        return
    else
        self.turnoverNotified = false
    end

    -- In a group: NEVER pop an "Ask for Snuggies" invite-request toast (player is already invited/grouped!)
    local inParty = inAnyGroup and not (IsInRaid and IsInRaid())
    if inParty then
        self:HideRefreshToast()
        if inBag or hasCampfire then
            self._inSnuggiesParty = true
            if UnitIsGroupLeader and UnitIsGroupLeader("player") then
                self.hostedCurrentGroup = true
            end
            self:CheckCampPvPMismatch(false)
            if UnitIsGroupLeader and UnitIsGroupLeader("player") and self:HasPartyRoom() and not self:IsAutoPaused()
                and not self._hostToastDismissed
                and not (self.toastFrame and self.toastFrame.IsShown and self.toastFrame:IsShown() and self._toastKind == "host")
            then
                self:ShowHostInviteToast(false)
            end
        elseif self._inSnuggiesParty or self:IsCurrentGroupHost() then
            self:CheckCampPvPMismatch(false)
        end
        return
    end
    if inAnyGroup or inBag then
        return
    end

    -- FU-089: Expiring 3/3 Well-Rested buff (< 60m, no Bonus XP):
    --   60m -> 16m: Native Raid Warning at 60m / 45m / 30m milestones (ZERO popup spam!)
    --   <= 15m:     Clickable [Host] / [Ask] / [Snooze 15m] toast!
    if needsRefreshByDuration and time() > (self.bagDownUntil or 0) then
        if rem > popupSecs then
            self:HideRefreshToast()
            if db.settings.refreshToasts ~= false and (time() >= (self.snoozeUntil or 0)) and (not self:IsAutoPaused()) then
                local minsLeft = math_max(1, math_ceil(rem / 60))
                local bucket = nil
                if minsLeft <= 30 then
                    bucket = 30
                elseif minsLeft <= 45 then
                    bucket = 45
                elseif minsLeft <= 60 then
                    bucket = 60
                end
                if bucket and not self._raidWarnMilestones[bucket] then
                    -- Mark this milestone and any higher missed milestones so only the current bucket fires once
                    if bucket <= 60 then self._raidWarnMilestones[60] = true end
                    if bucket <= 45 then self._raidWarnMilestones[45] = true end
                    if bucket <= 30 then self._raidWarnMilestones[30] = true end
                    local isReady, hasBag, cdRem = self:IsSleepingBagReadyToHost()
                    local rwMsg
                    if isReady then
                        rwMsg = str_format("Snuggies: %dm left on 3/3 Well-Rested -- Cozy Sleeping Bag READY to Host!", minsLeft)
                    elseif hasBag and cdRem > 0 then
                        rwMsg = str_format("Snuggies: %dm left on 3/3 Well-Rested -- Ask Mode (Bag CD: %dm)", minsLeft, math_max(1, math_ceil(cdRem / 60)))
                    else
                        rwMsg = str_format("Snuggies: %dm left on 3/3 Well-Rested -- Ask Mode (find a Snuggies camp soon!)", minsLeft)
                    end
                    self:ShowRaidWarning(rwMsg, true)
                    self:Print("|cfff5a623" .. rwMsg .. "|r")
                end
            end
        else
            self:ShowRefreshToast(false, rem)
        end
        return
    end

    -- Solo / not yet in a bag group: campfire/tent detected + missing or partial (< 3) stacks
    if hasCampfire and (stacks < 3) and time() > (self.bagDownUntil or 0) then
        self:ShowRefreshToast(false)
    end
end

function S:ArmBagDown(mins)
    local inCity, cityName = self:IsInCapitalCity()
    if inCity then
        self:UpdateCapitalCityState()
        self:Print("Snuggies automatically turns OFF inside Capital Cities (" .. tostring(cityName or "Capital City") .. "). Step outside the city to host a Snuggies camp!")
        return
    end
    if self:IsMaxLevelSuppressed() then
        self:UpdateMaxLevelState()
        self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to host.")
        return
    end
    mins = tonumber(mins) or 5
    local db = self:EnsureDB()
    db.settings.hostEnabled = true
    self.bagDownUntil = time() + (mins * 60)
    self._lastBagPlacedAt = time()
    self.hostedCurrentGroup = true
    self._lastBagHostState = true
    self._hostToastDismissed = false
    self._fullNotifiedThisCamp = false
    self._diamondClearedOnBagExit = false
    self._wasHostingDiamond = true
    self:ScheduleBagExpiryCheck(mins)
    self:ApplyHostDiamondMarker()
    self:Print("|cff00ff00Snuggies Host Mode ARMED|r for " .. mins .. " minutes! Responding to nearby snuggies requests.")
    self:CheckCampPvPMismatch(false)
    if self:HasPartyRoom() then
        self:ShowHostInviteToast(true)
        self:ScheduleHostInviteNudges()
        if IsInGroup and IsInGroup() and UnitIsGroupLeader and not UnitIsGroupLeader("player") then
            self:Print("You're in a group as a non-leader -- Snuggies will offer 1-click Suggest Invite when nearby players ask for snuggies.")
        end
    end
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    elseif not InCombat() then
        self:SyncSecureActionOverlays()
    end
end

function S:ToggleHostMode(explicitState)
    local db = self:EnsureDB()
    local inCity, cityName = self:IsInCapitalCity()
    if inCity then
        if explicitState == false then
            db.settings.hostEnabled = false
        end
        self:UpdateCapitalCityState()
        self:Print(
            "Snuggies automatically turns OFF inside Capital Cities (" ..
            tostring(cityName or "Capital City") ..
            "). Outdoor Host preference: " ..
            (db.settings.hostEnabled and "|cff00ff00ON|r" or "|cffff5555OFF|r") .. "."
        )
        return
    end
    if self:IsMaxLevelSuppressed() then
        if explicitState == false then
            db.settings.hostEnabled = false
        end
        self:UpdateMaxLevelState()
        self:Print("Snuggies prompts & hosting are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
        return
    end
    if explicitState == true then
        db.settings.hostEnabled = true
    elseif explicitState == false then
        db.settings.hostEnabled = false
        self.bagDownUntil = 0
        self.hostedCurrentGroup = false
    else
        db.settings.hostEnabled = not db.settings.hostEnabled
        if not db.settings.hostEnabled then
            self.bagDownUntil = 0
            self.hostedCurrentGroup = false
        end
    end

    local status = db.settings.hostEnabled and "|cff00ff00ON|r" or "|cffff5555OFF|r"
    if db.settings.hostEnabled then
        self._manualHostOverride = true
        self._lastBagHostState = true
        self._diamondClearedOnBagExit = false
        self._manualHostDiamondArmed = true
        self._wasHostingDiamond = true
        self:ApplyHostDiamondMarker()
    else
        self._manualHostOverride = false
        self._lastBagHostState = false
        self._manualHostDiamondArmed = false
        self._wasHostingDiamond = false
        self:CancelBagExpiryTimer()
        self:CancelHostNudgeTimers()
        self:HideToastIfKind("host")
        if self._clearedDiamondBySecureClick then
            self._clearedDiamondBySecureClick = false
            self._hostDiamondApplied = false
        end
        -- ERR-075 + ERR-088: Defer 0.35s so if clicked via secure Hub button (which already ran /tm 0), no redundant toast pops;
        -- if toggled OFF via /snug host or Quick Menu while still marked 3, immediately pop 1-click Clear Diamond toast!
        self:OfferClearDiamondIfMarked("Snuggies Host Mode turned OFF.", 0.35)
    end
    self:Print("Snuggies Auto-Invite Host Mode: " .. status)
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainUI()
    elseif not InCombat() then
        self:SyncSecureActionOverlays()
    end
end

-- ============================================================
-- Main UI: Horde & Alliance Leaderboard + Pure-Lua Stats Graph
-- ============================================================

function S:CreateMainFrame()
    if self.mainFrame then return self.mainFrame end
    local db = self:EnsureDB()

    local f = CreateFrame("Frame", "SnuggiesMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(640, 608)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame)
        selfFrame._dragging = true
        selfFrame:StartMoving()
        S:SyncSecureActionOverlays()
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        selfFrame._dragging = false
        S:SyncSecureActionOverlays()
    end)
    self:ApplyBackdrop(f, "window")

    -- Header Bar
    local hbg = f:CreateTexture(nil, "ARTWORK")
    hbg:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -6)
    hbg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    hbg:SetHeight(44)
    f.headerBg = hbg

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -14)
    title:SetWidth(312)
    title:SetJustifyH("LEFT")
    title:SetText("Snuggies -- Campfire & Cozy Hub")
    f.titleText = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -34)
    sub:SetText("100% Free & Blizzard TOS-Compliant | v" .. self.VERSION)
    f.subText = sub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- 4-Step Interactive Tutorial Guide button (FU-107, zero overlap with closeBtn or questTrackerBtn!)
    local guideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    guideBtn:SetSize(74, 24)
    guideBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    guideBtn:SetText("|cfff5a623? Guide|r")
    guideBtn:SetScript("OnClick", function()
        S:ShowGuide(1)
    end)
    guideBtn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        GameTooltip:AddLine("|cff00aeffSnuggies|r |cfff5a6234-Step Quick Start Guide|r")
        GameTooltip:AddLine("Open the simple interactive tutorial covering Hosting, Purple Diamond markers, Auto-Invites & Tent calls (/snuggies guide).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    guideBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    f.guideBtn = guideBtn

    -- Seamless Lv14+ Cozy Sleeping Bag Quest Tracker CTA (auto-hides once Item 211527 is looted!)
    local questTrackerBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    questTrackerBtn:SetSize(172, 24)
    questTrackerBtn:SetPoint("RIGHT", guideBtn, "LEFT", -6, 0)
    questTrackerBtn:SetText("Get Sleeping Bag!")
    questTrackerBtn:SetScript("OnClick", function()
        S:OpenSleepingBagQuestTracker("")
    end)
    questTrackerBtn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        GameTooltip:AddLine("|cfff5a623Get Your Cozy Sleeping Bag! (Lv14+)|r")
        GameTooltip:AddLine("Opens the 6-step Cozy Sleeping Bag Quest Tracker with live cross-continent fastest Boat/Zeppelin arrow. Auto-retires and switches to Host Mode once you loot Item 211527!", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    questTrackerBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    questTrackerBtn:Hide()
    f.questTrackerBtn = questTrackerBtn

    -- Status Strip
    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -56)
    statusText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -56)
    statusText:SetJustifyH("LEFT")
    f.statusText = statusText

    -- Quick Action Buttons Row
    local btnDefs = {
        { label = "Toggle Host",  w = 90, secureHostToggle = true },
        { label = "Bag Down 5m",  w = 90, secureBagDown = true },
        { label = "Ask (/s)",     w = 80, secureAsk = true },
        { label = "Thanks",       w = 74, fn = function() S:ShowThankYouToast(true) end },
        { label = "Test Toast",   w = 78, fn = function() S:ShowRefreshToast(true) end },
        { label = "Sync Peers",   w = 78, fn = function()
            S:BroadcastSelfStats(nil, true)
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
        { label = "Theme",        w = 68, fn = function()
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
        -- ERR-103: every Hub quick button is a PLAIN UIPanelButtonTemplate "slot" (zero Secure* descendants).
        -- The real hardware-secure click is received by a UIParent overlay placed exactly over the slot (out of combat).
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        if bd.secureHostToggle then
            -- In-combat fallback only (no Purple Diamond macro): plain Lua host toggle
            b:SetScript("OnClick", function() pcall(S.ToggleHostMode, S) end)
            b:HookScript("OnEnter", function() if not InCombat() then S:SyncSecureActionOverlays() end end)
            f.hubHostToggleSlotBtn = b
        elseif bd.secureBagDown then
            -- In-combat fallback only: arm 5m Bag Down without the Purple Diamond macro
            b:SetScript("OnClick", function() pcall(S.ArmBagDown, S, 5) end)
            b:HookScript("OnEnter", function() if not InCombat() then S:SyncSecureActionOverlays() end end)
            f.hubBagDownSlotBtn = b
        elseif bd.secureAsk then
            b:SetScript("OnClick", function() S:SyncSecureActionOverlays() end)
            b:HookScript("OnEnter", function() if not InCombat() then S:SyncSecureActionOverlays() end end)
            f.hubAskSlotBtn = b
        else
            b:SetScript("OnClick", bd.fn)
        end
        b:SetSize(bd.w, 22)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", bx, -74)
        if not bd.secureAsk then
            b:SetText(bd.label)
        else
            local initLbl = S:GetHubSayButtonSpec()
            b:SetText(initLbl)
        end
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
        hrLbl:SetText(str_format("%02dh", (bIdx - 1) * 2))

        graphPanel.bars[bIdx] = { track = track, fill = fill, val = valLbl, hr = hrLbl, maxH = barMaxH - 4 }
    end

    -- Settings & Macros Panel
    local setPanel = CreateFrame("Frame", nil, contentBg)
    setPanel:SetAllPoints(contentBg)
    f.setPanel = setPanel

    -- User-Selectable Chat Channel Controls (Party / General Zone / Say)
    local function AttachChannelTooltip(btn, titleTxt, descTxt)
        btn:SetScript("OnEnter", function(selfBtn)
            if GameTooltip and GameTooltip.SetOwner then
                GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
                GameTooltip:SetText(titleTxt, 1.0, 0.82, 0.0)
                GameTooltip:AddLine(descTxt, 0.9, 0.9, 0.9, true)
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip and GameTooltip.Hide then
                GameTooltip:Hide()
            end
        end)
    end

    local ptsLbl = setPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ptsLbl:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 14, -12)
    ptsLbl:SetWidth(134)
    ptsLbl:SetJustifyH("LEFT")
    ptsLbl:SetText("Points & Stack Jokes:")

    local shoutLbl = setPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    shoutLbl:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 14, -36)
    shoutLbl:SetWidth(134)
    shoutLbl:SetJustifyH("LEFT")
    shoutLbl:SetText("Ask / Host / Thanks:")

    local chanChoices = {
        {
            mode = "PARTY",
            baseLabel = "Party (/p)",
            x = 150,
            w = 84,
            ptsTip = "Auto-sends Cozy Stack 1/2/3, Refresh (15s/45s), and Wrap-Up/Farewell jokes directly to Party chat with zero popups (local chat when solo). 100% Blizzard TOS-safe.",
            shoutTip = "Routes Ask, Host Invite, Thank-You, and Farewell buttons to Party (/p) when grouped. Gracefully falls back to /say when solo.",
        },
        {
            mode = "GENERAL",
            baseLabel = "General",
            x = 238,
            w = 96,
            ptsTip = "Routes Cozy Stack 1/2/3, Refresh, and Wrap-Up/Farewell jokes to your zone's General channel (auto-detected via GetChannelList). Outdoors, pops a 1-click hardware-safe button per Blizzard TOS (falls back to /s if not in General).",
            shoutTip = "Routes Ask, Host Invite, Thank-You, and Farewell 1-click buttons to your zone's General channel (auto-detected via GetChannelList; falls back to /s if not in General).",
        },
        {
            mode = "SAY",
            baseLabel = "Say (/s)",
            x = 338,
            w = 74,
            ptsTip = "Routes Cozy Stack 1/2/3, Refresh, and Wrap-Up/Farewell jokes to /say. Outdoors, pops a 1-click hardware-safe toast button per Blizzard TOS (zero automated open-world /say).",
            shoutTip = "Default: Routes Ask, Host Invite, Thank-You, and Farewell 1-click buttons to local /say for nearby campers.",
        },
    }

    setPanel.pointsChannelBtns = {}
    setPanel.shoutChannelBtns = {}
    for _, cc in ipairs(chanChoices) do
        local pb = CreateFrame("Button", nil, setPanel, "UIPanelButtonTemplate")
        pb:SetSize(cc.w, 20)
        pb:SetPoint("TOPLEFT", setPanel, "TOPLEFT", cc.x, -8)
        pb:SetText(cc.baseLabel)
        pb:SetScript("OnClick", function()
            S:SetPointsChatChannel(cc.mode, false)
        end)
        AttachChannelTooltip(pb, "Points Channel: " .. cc.baseLabel, cc.ptsTip)
        setPanel.pointsChannelBtns[cc.mode] = pb

        local sb = CreateFrame("Button", nil, setPanel, "UIPanelButtonTemplate")
        sb:SetSize(cc.w, 20)
        sb:SetPoint("TOPLEFT", setPanel, "TOPLEFT", cc.x, -32)
        sb:SetText(cc.baseLabel)
        sb:SetScript("OnClick", function()
            S:SetShoutChatChannel(cc.mode, false)
        end)
        AttachChannelTooltip(sb, "Shouts Channel: " .. cc.baseLabel, cc.shoutTip)
        setPanel.shoutChannelBtns[cc.mode] = sb
    end

    local ptsStatus = setPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ptsStatus:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 418, -12)
    ptsStatus:SetPoint("TOPRIGHT", setPanel, "TOPRIGHT", -12, -12)
    ptsStatus:SetJustifyH("LEFT")
    setPanel.pointsStatusText = ptsStatus

    local shoutStatus = setPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    shoutStatus:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 418, -36)
    shoutStatus:SetPoint("TOPRIGHT", setPanel, "TOPRIGHT", -12, -36)
    shoutStatus:SetJustifyH("LEFT")
    setPanel.shoutStatusText = shoutStatus

    local tosNote = setPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tosNote:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 14, -56)
    tosNote:SetPoint("TOPRIGHT", setPanel, "TOPRIGHT", -14, -56)
    tosNote:SetJustifyH("LEFT")
    tosNote:SetText("Blizzard TOS: Party (/p) points auto-send; General & Say use 1-click hardware-safe buttons outdoors.")

    local cbDefs = {
        { key = "suppressAtMaxLevel",    label = "Disable All Prompts at Level 60 (Max Level) -- suppresses all auto toasts, sounds & reminders" },
        { key = "hostEnabled",           label = "Enable Auto-Invite Host Mode (responds when party < 5, out of combat, not in LFG)" },
        { key = "autoToggleHostByBag",   label = "Auto-toggle Host vs. Ask Mode from Cozy Sleeping Bag CD (keeps active camps locked ON)" },
        { key = "autoArmOnBagCast",      label = "Auto-arm 5-minute Host Mode when you place a Cozy Sleeping Bag" },
        { key = "autoInviteAllRequests", label = "Auto-invite ALL cuddle, sleeping bag, tent & rested buff requests (uncheck for strict 'snuggies')" },
        { key = "useHumorousAskLines",   label = "Rotate 500 WoW: Forever humorous ask lines (uncheck for classic 'Snuggies invite please!')" },
        { key = "thankYouToast",         label = "Show 1-click cheeky Thank-You toast (500 non-repeating lines) on joining a Snuggies party" },
        { key = "smartBuffAskOnThanks",  label = "Include detected buffs (Campfire/Bag/Tent XP%) & ask for missing buffs ('anyone got a tent?')" },
        { key = "restedStackJokes",      label = "Cozy Stack 1/2/3 & Refresh (15s/45s) jokes (uses Points Channel: auto /p or 1-click Gen/Say)" },
        { key = "cheekyLeaveMessage",    label = "Post-Stack-3 / Refresh Host Wrap-Up & Guest farewell jokes (uses Points Channel)" },
        { key = "autoLeaveWhenRested",   label = "Mode A: Auto-leave party for Guests after final farewell (Hosts NEVER auto-leave!)" },
        { key = "raidWarningAlerts",     label = "Raid Warning alerts for 60m/45m/30m buff warnings, Host invite nudges & stand cues" },
        { key = "redirectDerivatives",   label = "When strict 'snuggies' mode is ON, whisper playful redirect to non-'snuggies' asks (5m CD)" },
        { key = "refreshToasts",         label = "Alert on expiring 3/3 buff (Raid Warning 60m-16m, clickable Host/Ask popup in last 15m)" },
        { key = "hostSayButtonToast",    label = "Show 1-click Host Invite shout toast after sending an invite/whisper" },
        { key = "pvpMismatchWarning",    label = "Warn when party PvP flags mismatch or PvP toggle is manually Enabled (advisory only)" },
        { key = "hostDiamondMarker",     label = "Mark Host with Purple Diamond ({rt3}) while hosting; auto-clear on leaving sleeping bag" },
        { key = "separateMinimapIcon",   label = "Keep Separate Minimap Icon (opt-out of IllusoryBias Suite / WOWEngine consolidation)" },
        { key = "channelSync",           label = "Join optional 'SnuggiesNet' channel for realm-wide leaderboard sync" },
    }
    setPanel.checks = {}
    for idx, cd in ipairs(cbDefs) do
        local cb = CreateFrame("CheckButton", nil, setPanel, "UICheckButtonTemplate")
        cb:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 14, -68 - ((idx - 1) * 16))
        cb:SetSize(20, 20)
        cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cb.text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        cb.text:SetText(cd.label)
        cb:SetScript("OnClick", function(selfBtn)
            local checked = selfBtn:GetChecked() and true or false
            db.settings[cd.key] = checked
            if cd.key == "suppressAtMaxLevel" then
                S:UpdateMaxLevelState()
                S:Print("Disable All Prompts at Level 60 (Max Level): " .. (checked and "|cff00ff00ON|r" or "|cffff5555OFF|r"))
                S:RefreshMainUI()
                return
            end
            if cd.key == "hostEnabled" then
                if S:IsInCapitalCity() then
                    S._manualHostOverride = false
                    S:UpdateCapitalCityState()
                    S:Print("Saved outdoor Host Mode preference (" .. (checked and "|cff00ff00ON|r" or "|cffff5555OFF|r") .. "). Snuggies remains OFF (Capital City) while in town.")
                elseif S:IsMaxLevelSuppressed() then
                    S._manualHostOverride = false
                    S:UpdateMaxLevelState()
                    S:Print("Saved Host Mode preference (" .. (checked and "|cff00ff00ON|r" or "|cffff5555OFF|r") .. "). Snuggies remains OFF at Level 60 while 'Disable All Prompts at Level 60' is checked.")
                else
                    S._manualHostOverride = checked
                    S._lastBagHostState = checked
                    if not checked then
                        S.bagDownUntil = 0
                        S.hostedCurrentGroup = false
                        S._manualHostDiamondArmed = false
                        S:CancelBagExpiryTimer()
                        S:CancelHostNudgeTimers()
                        S:HideToastIfKind("host")
                    else
                        S._manualHostDiamondArmed = true
                        S._diamondClearedOnBagExit = false
                        S:ApplyHostDiamondMarker()
                    end
                end
            end
            if cd.key == "useHumorousAskLines" then
                S:RefreshHubSecureButton(true)
            end
            if cd.key == "autoToggleHostByBag" and checked then
                S:SyncAutoHostMode(true)
            end
            if cd.key == "hostDiamondMarker" then
                db.hostDiamondMarker = checked
                if checked then
                    local _, _, _, inBagNow = S:ScanUnitBuffs("player")
                    if inBagNow or time() <= (S.bagDownUntil or 0) or S._manualHostDiamondArmed then
                        S._diamondClearedOnBagExit = false
                        S:ApplyHostDiamondMarker()
                    end
                else
                    S:ClearHostDiamondMarker(false)
                end
            end
            if cd.key == "separateMinimapIcon" then
                db.separateMinimapIcon = checked
                if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
                    pcall(_G.IllusoryBiasHub.RefreshMinimapButtons, _G.IllusoryBiasHub)
                elseif checked then
                    S:ShowStandaloneMinimapButton()
                end
            end
            if cd.key == "channelSync" and checked and type(JoinTemporaryChannel) == "function" then
                pcall(JoinTemporaryChannel, S.CHANNEL_NAME)
            end
            S:RefreshMainUI()
        end)
        setPanel.checks[cd.key] = cb
    end

    local macroBox = setPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    macroBox:SetPoint("TOPLEFT", setPanel, "TOPLEFT", 18, -382)
    macroBox:SetPoint("TOPRIGHT", setPanel, "TOPRIGHT", -18, -382)
    macroBox:SetJustifyH("LEFT")
    macroBox:SetText(
        "|cfff5a623100% Blizzard TOS-Compliant Native Macros (Zero /run or /script):|r\n" ..
        "|cff00ff00Chat Channels:|r  /snuggies channel [party|general|say]   |   /snuggies channel [points|shouts] <mode>\n" ..
        "|cff00ff00Toggle / Thanks / Leave:|r  /snuggies toggle   |   /snuggies thanks   |   /snuggies leave   |   /snuggies autoleave\n" ..
        "|cff00ff00Test 4,500 Jokes & Bag:|r  /snuggies joke [1|2|3|ask|thanks|leave|hostleave|hostinvite]   |   /snuggies buffs"
    )

    -- ERR-103 + ERR-107: Hub has ZERO secure descendants -> opens / closes / drags in combat; Escape closes it.
    -- Hook OnMouseDown & OnMouseUp so clicking anywhere on SnuggiesMainFrame (SetToplevel raise) immediately
    -- re-elevates the UIParent secure overlays above the raised window!
    f:HookScript("OnShow", function() S:SyncSecureActionOverlays() end)
    f:HookScript("OnHide", function(selfFrame)
        selfFrame._dragging = false
        S:SyncSecureActionOverlays()
    end)
    f:HookScript("OnMouseDown", function()
        if not InCombat() then S:SyncSecureActionOverlays() end
    end)
    f:HookScript("OnMouseUp", function()
        if not InCombat() then S:SyncSecureActionOverlays() end
    end)
    RegisterSpecialFrame("SnuggiesMainFrame")
    f:Hide()
    self.mainFrame = f
    self:RefreshAllThemes()
    return f
end

function S:RefreshMainUI(force)
    if (not force) and (not (self.mainFrame and self.mainFrame:IsShown())) then
        return
    end
    local f = self:CreateMainFrame()
    local db = self:EnsureDB()
    local spec = self:GetThemeSpec()

    -- Update top status strip
    local _, stacks, rem, _, _, buffInfo = self:ScanUnitBuffs("player")
    local inCapitalCity = self:IsInCapitalCity()
    local maxSuppressed = self:IsMaxLevelSuppressed()
    local paused, pauseReason = self:IsAutoPaused()
    local hostStr
    if inCapitalCity then
        hostStr = "|cffff5555OFF (Capital City)|r"
    elseif maxSuppressed then
        hostStr = "|cffaaaaaaOFF (Level 60 Max)|r"
    elseif db.settings.hostEnabled then
        if paused then
            hostStr = "|cffffaa00PAUSED (" .. tostring(pauseReason) .. ")|r"
        elseif time() <= (self.bagDownUntil or 0) then
            hostStr = "|cff00ff00HOSTING (Bag Down " .. math_max(1, math_ceil((self.bagDownUntil - time()) / 60)) .. "m)|r"
        elseif self:HasSleepingBagInBags() then
            hostStr = "|cff00ff00READY (Bag Owned)|r"
        elseif self._manualHostOverride then
            hostStr = "|cff00ff00HOSTING (Manual ON)|r"
        else
            hostStr = "|cffffaa00ON (Need Sleeping Bag or /snuggies down)|r"
        end
    else
        hostStr = "|cffff5555OFF|r"
    end
    local fireStr = (buffInfo and buffInfo.hasCampfire) and "|cff00ff00Yes|r" or "|cffaaaaaaNo|r"
    local tentStr
    if buffInfo and buffInfo.hasTent then
        tentStr = (buffInfo.tentXPPercent and buffInfo.tentXPPercent > 0)
            and str_format("|cff00ff00+%d%% XP|r", buffInfo.tentXPPercent)
            or "|cff00ff00Active|r"
    else
        tentStr = "|cffaaaaaaNone|r"
    end
    local buffStr = (stacks > 0) and str_format("|cff10b981%d/3 (%dm)|r", stacks, math_floor((rem or 0) / 60)) or "|cffff5555None|r"
    local pvpSuffix = ""
    if (not inCapitalCity) and (not maxSuppressed) then
        local pvpHasIssue = self:GetCampPvPMismatchInfo()
        if pvpHasIssue then
            pvpSuffix = "  |  |cffff5555PvP: Check (/pvp)|r"
        end
    end
    f.statusText:SetText("Host: " .. hostStr .. "  |  Fire: " .. fireStr .. "  |  Tent: " .. tentStr .. "  |  Bag: " .. buffStr .. pvpSuffix)

    self:RefreshHubSecureButton(false)
    if f.questTrackerBtn then
        if self:ShouldShowSleepingBagQuestCTA() then
            f.questTrackerBtn:Show()
        else
            f.questTrackerBtn:Hide()
        end
    end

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
                row.text:SetText(str_format(
                    "%s%-2d|r  %-22s  %-17s  %-26s  %4d     %4d     %4d",
                    (i == 1) and "|cfff5a623" or "|cffffffff",
                    i,
                    str_sub(item.name, 1, 22),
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

        f.graphPanel.kpiText:SetText(str_format(
            "Hosted: %s%d|r  |  Invites: %s%d|r  |  Redirects: %s%d|r  |  Refreshes: %s%d|r  |  Horde #1: |cffff4444%s|r  |  Alliance #1: |cff4499ff%s|r",
            spec.accentHex, t.hosted or 0,
            spec.accentHex, t.invitesSent or 0,
            spec.accentHex, t.redirects or 0,
            spec.accentHex, t.buffRefreshes or 0,
            topHorde, topAlly
        ))

        local hordeFrac = (totalSum > 0) and (hordeSum / totalSum) or 0.5
        local barW = math_max(8, math_min(564, math_floor(572 * hordeFrac)))
        f.graphPanel.facHordeBar:SetWidth(barW)
        f.graphPanel.facPctText:SetText(str_format("Horde %d (%.0f%%)  vs  Alliance %d (%.0f%%)", hordeSum, hordeFrac * 100, allySum, (1 - hordeFrac) * 100))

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
            local h = (v > 0) and math_max(6, math_floor((v / maxVal) * bar.maxH)) or 3
            bar.fill:SetHeight(h)
            bar.val:SetText(tostring(v))
        end
    elseif self.activeTab == "Settings" then
        f.setPanel:Show()
        for key, cb in pairs(f.setPanel.checks) do
            cb:SetChecked(db.settings[key] and true or false)
        end

        local ptsMode = self:GetPointsChatChannel()
        local shoutMode = self:GetShoutChatChannel()
        local genId = self:GetGeneralChannelInfo()
        local genLabel = (genId and genId > 0) and ("General (/" .. genId .. ")") or "General"

        local function StyleChanBtn(btn, isSelected, label)
            if not btn then return end
            if isSelected then
                btn:SetText("|cff00ff00* " .. label .. "|r")
                if btn.LockHighlight then pcall(btn.LockHighlight, btn) end
            else
                btn:SetText(label)
                if btn.UnlockHighlight then pcall(btn.UnlockHighlight, btn) end
            end
        end

        if f.setPanel.pointsChannelBtns then
            StyleChanBtn(f.setPanel.pointsChannelBtns.PARTY, ptsMode == "PARTY", "Party (/p)")
            StyleChanBtn(f.setPanel.pointsChannelBtns.GENERAL, ptsMode == "GENERAL", genLabel)
            StyleChanBtn(f.setPanel.pointsChannelBtns.SAY, ptsMode == "SAY", "Say (/s)")
        end
        if f.setPanel.shoutChannelBtns then
            StyleChanBtn(f.setPanel.shoutChannelBtns.PARTY, shoutMode == "PARTY", "Party (/p)")
            StyleChanBtn(f.setPanel.shoutChannelBtns.GENERAL, shoutMode == "GENERAL", genLabel)
            StyleChanBtn(f.setPanel.shoutChannelBtns.SAY, shoutMode == "SAY", "Say (/s)")
        end
        if f.setPanel.pointsStatusText then
            if ptsMode == "PARTY" then
                f.setPanel.pointsStatusText:SetText("|cff00ff00Auto in /p (no popup)|r")
            elseif ptsMode == "GENERAL" then
                if genId and genId > 0 then
                    f.setPanel.pointsStatusText:SetText("|cff00ff001-click /" .. genId .. " General|r")
                else
                    f.setPanel.pointsStatusText:SetText("|cffffaa00No General -> 1-click /s|r")
                end
            else
                f.setPanel.pointsStatusText:SetText("|cff00ff001-click /s toast|r")
            end
        end
        if f.setPanel.shoutStatusText then
            if shoutMode == "PARTY" then
                f.setPanel.shoutStatusText:SetText("|cff00ff00Party (/s when solo)|r")
            elseif shoutMode == "GENERAL" then
                if genId and genId > 0 then
                    f.setPanel.shoutStatusText:SetText("|cff00ff001-click /" .. genId .. " General|r")
                else
                    f.setPanel.shoutStatusText:SetText("|cffffaa00No General -> 1-click /s|r")
                end
            else
                f.setPanel.shoutStatusText:SetText("|cff00ff001-click /s buttons|r")
            end
        end
    end
    if not InCombat() then
        self:SyncSecureActionOverlays()
    end
end

function S:ToggleMainUI()
    local f = self:CreateMainFrame()
    if f:IsShown() then
        f:Hide()
    else
        self:RefreshMainUI(true)
        f:Show()
        if f.Raise then f:Raise() end
        if not InCombat() then
            self:SyncSecureActionOverlays()
        end
        self:MaybeShowFirstOpenGuide()
    end
end

-- ============================================================
-- Simple 4-Step Interactive Walkthrough Tutorial (FU-107)
-- 500x365 | Dual-Theme (Standard WoW + Modern Dark) | Zero Overlap
-- ============================================================

local GUIDE_STEP_TITLES = {
    "Welcome to Snuggies",
    "Hosting a Cozy Spot",
    "Joining, Auto-Invites & Tent Calls",
    "Quick Commands & Tips",
}

local function CloseGuideFrame(f, markSeen)
    if not f then return end
    local db = S:EnsureDB()
    if markSeen then
        db.guideSeen = true
    end
    if f.cbHideAuto then
        db.hideAutoGuide = (f.cbHideAuto:GetChecked() == true)
    end
    f:Hide()
end

function S:CreateGuideFrame()
    if self.guideFrame then return self.guideFrame end

    local f = CreateFrame("Frame", "SnuggiesGuideFrame", UIParent, "BackdropTemplate")
    f:SetSize(500, 365)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("HIGH")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    if UISpecialFrames then
        tinsert(UISpecialFrames, "SnuggiesGuideFrame")
    end
    self:ApplyBackdrop(f, "window")

    -- Header Bar (6..50, h = 44)
    local hbg = f:CreateTexture(nil, "ARTWORK")
    hbg:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -6)
    hbg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    hbg:SetHeight(44)
    local spec = self:GetThemeSpec()
    hbg:SetColorTexture(spec.headerColor[1], spec.headerColor[2], spec.headerColor[3], spec.headerColor[4])
    f.headerBg = hbg

    local icon = f:CreateTexture(nil, "OVERLAY")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -14)
    icon:SetTexture("Interface\\AddOns\\" .. (addonName or "Snuggies") .. "\\Media\\Snuggies-Icon")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 48, -12)
    title:SetWidth(404)
    title:SetJustifyH("LEFT")
    title:SetText("|cff00aeffSnuggies|r |cfff5a623Quick Start Guide|r")
    f.titleText = title

    local stepSub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepSub:SetPoint("TOPLEFT", f, "TOPLEFT", 48, -32)
    stepSub:SetWidth(404)
    stepSub:SetJustifyH("LEFT")
    f.stepSub = stepSub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function()
        CloseGuideFrame(f, true)
    end)

    -- 4-Segment Progress Bar (4 x 112px, 8px gaps across 14..486)
    f.stepPips = {}
    for i = 1, 4 do
        local pip = f:CreateTexture(nil, "ARTWORK")
        pip:SetSize(112, 6)
        pip:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + (i - 1) * 120, -58)
        pip:SetColorTexture(0.18, 0.32, 0.48, 0.65)
        f.stepPips[i] = pip
    end

    -- Inner Content Panel (472 x 215, y = -72..-287)
    local contentPanel = CreateFrame("Frame", nil, f, "BackdropTemplate")
    contentPanel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -72)
    contentPanel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 78)
    self:ApplyBackdrop(contentPanel, "panel")
    f.contentPanel = contentPanel

    local stepHeading = contentPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    stepHeading:SetPoint("TOPLEFT", contentPanel, "TOPLEFT", 14, -12)
    stepHeading:SetWidth(444)
    stepHeading:SetJustifyH("LEFT")
    f.stepHeading = stepHeading

    local stepBody = contentPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepBody:SetPoint("TOPLEFT", contentPanel, "TOPLEFT", 14, -40)
    stepBody:SetWidth(444)
    stepBody:SetHeight(132)
    stepBody:SetJustifyH("LEFT")
    stepBody:SetJustifyV("TOP")
    f.stepBody = stepBody

    local stepTip = contentPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepTip:SetPoint("TOPLEFT", contentPanel, "TOPLEFT", 14, -180)
    stepTip:SetWidth(444)
    stepTip:SetHeight(24)
    stepTip:SetJustifyH("LEFT")
    stepTip:SetJustifyV("TOP")
    f.stepTip = stepTip

    -- Footer Row A: Don't show automatically + Step X of 4
    local cbHideAuto = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cbHideAuto:SetSize(24, 24)
    cbHideAuto:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -295)
    local cbLbl = cbHideAuto:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbLbl:SetPoint("LEFT", cbHideAuto, "RIGHT", 4, 0)
    cbLbl:SetText("Don't show automatically")
    cbHideAuto:SetScript("OnClick", function(selfCb)
        local db = S:EnsureDB()
        db.hideAutoGuide = (selfCb:GetChecked() == true)
        if db.hideAutoGuide then db.guideSeen = true end
    end)
    f.cbHideAuto = cbHideAuto

    local stepCounter = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepCounter:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -300)
    stepCounter:SetWidth(100)
    stepCounter:SetJustifyH("RIGHT")
    f.stepCounter = stepCounter

    -- Footer Row B: Switch Theme | < Back | Next > / Done
    local themeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    themeBtn:SetSize(118, 24)
    themeBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -327)
    themeBtn:SetText("Switch Theme")
    themeBtn:SetScript("OnClick", function()
        local db = S:EnsureDB()
        if S.wowEngineNS and S.wowEngineNS.Theme and S.wowEngineNS.Theme.Toggle then
            pcall(S.wowEngineNS.Theme.Toggle, S.wowEngineNS.Theme)
        else
            db.settings.theme = (db.settings.theme == "wow") and "default" or "wow"
            S:RefreshAllThemes()
        end
    end)
    f.themeBtn = themeBtn

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(92, 24)
    backBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 286, -327)
    backBtn:SetText("< Back")
    backBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur > 1 then
            f._step = cur - 1
            S:RefreshGuideStep()
        end
    end)
    f.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(98, 24)
    nextBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 388, -327)
    nextBtn:SetText("Next >")
    nextBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur < 4 then
            f._step = cur + 1
            S:RefreshGuideStep()
        else
            CloseGuideFrame(f, true)
        end
    end)
    f.nextBtn = nextBtn

    f._step = 1
    f:Hide()
    self.guideFrame = f
    return f
end

function S:RefreshGuideStep()
    local f = self.guideFrame
    if not f then return end

    self:ApplyBackdrop(f, "window")
    self:ApplyBackdrop(f.contentPanel, "panel")
    local spec = self:GetThemeSpec()
    if f.headerBg then
        f.headerBg:SetColorTexture(spec.headerColor[1], spec.headerColor[2], spec.headerColor[3], spec.headerColor[4])
    end

    local step = math_max(1, math_min(4, tonumber(f._step) or 1))
    f._step = step
    local db = self:EnsureDB()

    f.stepSub:SetText(str_format("Step %d of 4 -- %s", step, tostring(GUIDE_STEP_TITLES[step] or "")))
    f.stepCounter:SetText(str_format("|cfff5a623Step %d of 4|r", step))

    for i = 1, 4 do
        if i <= step then
            f.stepPips[i]:SetColorTexture(0.96, 0.65, 0.14, 0.95)
        else
            f.stepPips[i]:SetColorTexture(0.18, 0.32, 0.48, 0.55)
        end
    end

    if step == 1 then
        f.stepHeading:SetText("|cfff5a6231. Welcome to Snuggies|r")
        f.stepBody:SetText(
            "Snuggies automatically tracks your Cozy Sleeping Bag + Campfire/Tent Well-Rested XP buff stacks (0 to 3), refresh timers, and nearby Horde & Alliance peers.\n\n"
            .. "- Raid Warnings alert you cleanly at 60m, 45m, and 30m (zero popup spam!).\n"
            .. "- In the final 15 minutes, a 1-click toast lets you Host or Ask for a fresh Snuggie.\n"
            .. "- Don't own Cozy Sleeping Bag (Item 211527) yet? Click Get Sleeping Bag! in the Hub for the 6-step route arrow!"
        )
        local _, stacks, rem, _, _, bInfo = self:ScanUnitBuffs("player")
        local remMins = math_floor((rem or 0) / 60)
        f.stepTip:SetText(str_format("Live Status: Buff |cff00aeff%d/3|r (%dm) | Campfire: %s | Tent: %s",
            stacks or 0, remMins, (bInfo and bInfo.hasCampfire) and "|cff00ff00Yes|r" or "No", (bInfo and bInfo.hasTent) and "|cff00ff00Yes|r" or "No"))
    elseif step == 2 then
        f.stepHeading:SetText("|cff4cff882. Hosting a Cozy Spot|r")
        f.stepBody:SetText(
            "Own a Cozy Sleeping Bag? Click Toggle Host (or Host a Snuggie!) to drop your bag, place the Purple Diamond ({rt3}) marker over your head, and shout your spot.\n\n"
            .. "- Auto-Invite welcomes nearby players who whisper or ask for Snuggies.\n"
            .. "- Your Host Invite toast stays open from 1/5 to 4/5 with live party count updates.\n"
            .. "- When you finish hosting or step out of your bag, Snuggies clears {rt3} cleanly via hardware-safe /tm 0."
        )
        local ready, hasBag = self:IsSleepingBagReadyToHost()
        local bagState = ready and "|cff00ff00Sleeping Bag Ready!|r" or (hasBag and "|cfff5a623Bag Owned (On Cooldown)|r" or "|cff9bb3ccBag Not Owned Yet|r")
        local inCityGuide = self:IsInCapitalCity()
        local hostGuideStr = inCityGuide and "|cffff5555OFF (Capital City)|r"
            or (self:IsMaxLevelSuppressed() and "|cffaaaaaaOFF (Level 60 Max)|r" or (db.settings.hostEnabled and "|cff00ff00ON|r" or "OFF"))
        f.stepTip:SetText("Host Status: " .. hostGuideStr .. "  |  " .. bagState)
    elseif step == 3 then
        f.stepHeading:SetText("|cff00aeff3. Joining, Auto-Invites & Tent Calls|r")
        f.stepBody:SetText(
            "Need a quick buff refresh? Join listed hosts with 1 click and enjoy 4,500 unique WoW: Forever jokes along the way:\n\n"
            .. "- Send 1-click Blizzard TOS-safe thank-you /say lines that list active buffs and ask for missing Tents.\n"
            .. "- Stack 1/3, 2/3, and 3/3 jokes auto-post in /party with zero popups.\n"
            .. "- Once fully rested, Guests wave bye cleanly in /p and auto-leave party!"
        )
        f.stepTip:SetText(str_format("Active Channels: Points=|cfff5a623%s|r  |  Shouts=|cfff5a623%s|r  |  Auto-Leave(Guest): %s",
            self:GetPointsChatChannel(), self:GetShoutChatChannel(), (db.settings.autoLeaveWhenRested ~= false) and "|cff00ff00ON|r" or "OFF"))
    else
        f.stepHeading:SetText("|cfff5a6234. Quick Commands & Tips|r")
        f.stepBody:SetText(
            "Essential slash commands (also works with /snug):\n\n"
            .. "|cff00aeff/snuggies|r  -- Open the Leaderboard, Stats Graph & Settings Hub\n"
            .. "|cff00aeff/snuggies host|r  -- Toggle Host Mode ON/OFF\n"
            .. "|cff00aeff/snuggies guide|r  -- Re-open this 4-step walkthrough anytime\n"
            .. "|cff00aeff/snuggies demo|r  -- Preview a live refresh toast\n\n"
            .. "Use Switch Theme below anytime to flip between Standard WoW and Modern Dark!"
        )
        f.stepTip:SetText("Current Theme: |cfff5a623" .. tostring(spec.label or "Modern Dark") .. "|r  |  100% Free & Blizzard TOS-Safe")
    end

    if step <= 1 then
        f.backBtn:Disable()
    else
        f.backBtn:Enable()
    end
    f.nextBtn:SetText((step < 4) and "Next >" or "Done")
end

function S:ShowGuide(step)
    if UnitIsDeadOrGhost then
        local okDead, isDead = pcall(UnitIsDeadOrGhost, "player")
        if okDead and isDead then return end
    end
    local db = self:EnsureDB()
    local f = self:CreateGuideFrame()
    f._step = math_max(1, math_min(4, tonumber(step) or 1))
    f.cbHideAuto:SetChecked(db.hideAutoGuide == true)
    self:RefreshGuideStep()
    f:Show()
    if f.Raise then f:Raise() end
end

function S:ShowTutorial(step)
    self:ShowGuide(step)
end

function S:MaybeShowFirstOpenGuide()
    if self._guideAutoShownThisSession then return end
    -- Smart First-Open Guard: only auto-open once on first explicit Hub open when standalone (zero login spam, zero WOWEngine multi-popup, zero Lv60 nag!)
    if isWOWEngineHost or self.wowEngineNS then return end
    if self:IsMaxLevelSuppressed() then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost then
        local okDead, isDead = pcall(UnitIsDeadOrGhost, "player")
        if okDead and isDead then return end
    end
    local db = self:EnsureDB()
    if db.guideSeen == true or db.hideAutoGuide == true then return end
    self._guideAutoShownThisSession = true
    self:ShowGuide(1)
end

-- ============================================================
-- Slash Commands & Addon Compartment Handler
-- ============================================================

function S:HandleSlash(msg)
    local raw = Trim(msg or "")
    local cmd = str_lower(raw)
    if cmd == "" or cmd == "ui" or cmd == "show" or cmd == "leaderboard" or cmd == "graph" then
        if cmd == "graph" then self.activeTab = "Graph" end
        self:ToggleMainUI()
    elseif cmd == "guide" or cmd == "tutorial" or cmd:sub(1, 6) == "guide " or cmd:sub(1, 9) == "tutorial " then
        local stepNum = tonumber(Trim(raw:gsub("^%S+%s*", ""))) or 1
        self:ShowGuide(stepNum)
    elseif cmd == "toggle" or cmd == "host" then
        self:ToggleHostMode()
    elseif cmd == "on" or cmd == "enable" then
        self:ToggleHostMode(true)
    elseif cmd == "off" or cmd == "disable" then
        self:ToggleHostMode(false)
    elseif cmd == "ask" or cmd == "lf" then
        self:SayLookingForSnuggies()
    elseif cmd == "s" or cmd == "say" or cmd:sub(1, 2) == "s " or cmd:sub(1, 4) == "say " then
        local saySub = ""
        if cmd:sub(1, 2) == "s " or cmd:sub(1, 4) == "say " then
            saySub = Trim(raw:gsub("^%S+%s*", ""))
        end
        self:TriggerQuickSayCommand(saySub)
    elseif cmd == "thanks" or cmd == "thank" or cmd == "ty" or cmd == "demothanks" then
        self:SayThankYouForSnuggies()
    elseif cmd == "leave" or cmd == "bye" or cmd == "farewell" or cmd == "demoleave" then
        self:LeaveSnuggiesPartyWithFarewell()
    elseif cmd == "joke" or cmd:sub(1, 5) == "joke " then
        local arg = str_lower(Trim(raw:gsub("^%S+%s*", "")))
        if arg == "1" or arg == "p1" or arg == "point1" then
            self:ShowRestedStackJokeToast(1, true)
        elseif arg == "2" or arg == "p2" or arg == "point2" then
            self:ShowRestedStackJokeToast(2, true)
        elseif arg == "3" or arg == "p3" or arg == "point3" or arg == "final" then
            self:ShowRestedStackJokeToast(3, true)
        elseif arg == "thanks" or arg == "thank" or arg == "ty" then
            self:ShowThankYouToast(true)
        elseif arg == "leave" or arg == "bye" then
            self:ShowFarewellToast(true, false)
        elseif arg == "hostleave" or arg == "host" or arg == "wrapup" then
            self:ShowFarewellToast(true, true)
        elseif arg == "hostinvite" or arg == "hostinv" or arg == "invite" then
            if self:IsInCapitalCity() or self:IsMaxLevelSuppressed() then
                if self:IsMaxLevelSuppressed() then
                    self:HideAndDisarmMaxLevelUI()
                    self:Print("Snuggies prompts are disabled at Level 60 (Max Level). Uncheck 'Disable All Prompts at Level 60 (Max Level)' in /snuggies Settings to re-enable.")
                end
                return
            end
            local sampleLine = self:GetHostInviteLine()
            local sampleMacro, sampleShortTag = self:GetChatMacroForChannel(sampleLine, self:GetShoutChatChannel(), "SAY", 40)
            sampleMacro = self:WithHostDiamondMacro(sampleMacro)
            self._toastKind = "host"
            self:ShowToast(
                "|cff00ff00Host Invite Preview (1 of 1,000)|r",
                '"' .. sampleLine .. '"',
                "Invite for Snuggies (" .. sampleShortTag .. ")",
                sampleMacro,
                "Dismiss",
                function() end,
                { rotateHostInvite = true }
            )
            self:Print("Host Invite Preview (1 of 1,000, " .. sampleShortTag .. "): |cff00ff00" .. sampleLine .. "|r")
        elseif arg == "ask" then
            self:ShowRefreshToast(true, nil, "ask")
        else
            local bank = _G.SnuggiesJokes or {}
            local cAsk = (type(bank.CHEEKY_ASK_LINES) == "table") and #bank.CHEEKY_ASK_LINES or 0
            local cThk = (type(bank.CHEEKY_THANK_LINES) == "table") and #bank.CHEEKY_THANK_LINES or 0
            local cLve = (type(bank.CHEEKY_LEAVE_LINES) == "table") and #bank.CHEEKY_LEAVE_LINES or 0
            local cHostLve = (type(bank.HOST_LEAVE_LINES) == "table") and #bank.HOST_LEAVE_LINES or 0
            local cHostInv = (type(bank.HOST_INVITE_LINES) == "table") and #bank.HOST_INVITE_LINES or 0
            local cR1 = (type(bank.RESTED_POINT1_LINES) == "table") and #bank.RESTED_POINT1_LINES or 0
            local cR2 = (type(bank.RESTED_POINT2_LINES) == "table") and #bank.RESTED_POINT2_LINES or 0
            local cR3 = (type(bank.RESTED_POINT3_LINES) == "table") and #bank.RESTED_POINT3_LINES or 0
            self:Print(str_format(
                "Joke Bank Loaded (%d total): Ask=%d | Thanks=%d | Leave=%d | HostLeave=%d | HostInvite=%d | Stack1=%d | Stack2=%d | Stack3=%d. Usage: |cfff5a623/snuggies joke [1|2|3|ask|thanks|leave|hostleave|hostinvite]|r",
                cAsk + cThk + cLve + cHostLve + cHostInv + cR1 + cR2 + cR3, cAsk, cThk, cLve, cHostLve, cHostInv, cR1, cR2, cR3
            ))
        end
    elseif cmd == "suggest" or cmd:sub(1, 8) == "suggest " then
        local targetName = Trim(raw:gsub("^%S+%s*", ""))
        if targetName == "" then
            self:Print("Usage: |cfff5a623/snuggies suggest <PlayerName>|r (asks your party leader in /p to invite them for Snuggies!)")
            return
        end
        if IsInGroup and IsInGroup() and UnitIsGroupLeader and UnitIsGroupLeader("player") then
            self:InvitePlayerForSnuggies(targetName, StripRealm(targetName), true)
        else
            self:SuggestInviteToLeader(targetName, StripRealm(targetName), false)
        end
    elseif cmd == "buffs" or cmd == "tent" then
        local _, stacks, rem, inBag, hasBonusXP, buffInfo = self:ScanUnitBuffs("player")
        local tentLabel = "No"
        if buffInfo and buffInfo.hasTent then
            tentLabel = (buffInfo.tentXPPercent and buffInfo.tentXPPercent > 0)
                and str_format("Yes (+%d%% XP)", buffInfo.tentXPPercent)
                or "Yes (Active)"
        end
        self:Print(str_format(
            "Cozy Buffs | Campfire: %s | Tent: %s | Sleeping Bag: %d/3 (%dm, InBag=%s) | BonusXP: %s | Open Slots: %d",
            (buffInfo and buffInfo.hasCampfire) and "Yes" or "No",
            tentLabel,
            stacks,
            math_floor((rem or 0) / 60),
            inBag and "Yes" or "No",
            hasBonusXP and "Yes" or "No",
            (buffInfo and buffInfo.openSlots) or 0
        ))
        self:Print("Smart Thank Preview: |cff10b981" .. self:GetThankYouMessage(buffInfo) .. "|r")
    elseif cmd == "down" or cmd == "bag" then
        self:ArmBagDown(5)
    elseif cmd == "demo" or cmd == "toast" then
        self:ShowRefreshToast(true)
    elseif cmd == "demo host" or cmd == "toast host" then
        self:ShowRefreshToast(true, nil, "host")
    elseif cmd == "demo ask" or cmd == "toast ask" then
        self:ShowRefreshToast(true, nil, "ask")
    elseif cmd:sub(1, 10) == "testphrase" or cmd:sub(1, 5) == "test " or cmd == "test" then
        local sample = Trim(raw:gsub("^%S+%s*", ""))
        if sample == "" then
            self:Print("Usage: |cfff5a623/snuggies testphrase <chat message>|r (e.g., |cff00ff00/snuggies testphrase can i get a cuddle inv?|r)")
            return
        end
        local sayAct, sayTier, sayReason = self:ClassifySnuggiesChat(sample, "CHAT_MSG_SAY")
        local whAct, whTier, whReason = self:ClassifySnuggiesChat(sample, "CHAT_MSG_WHISPER")
        local actCol = (sayAct == "INVITE") and "|cff00ff00" or ((sayAct == "REDIRECT") and "|cffffd100" or "|cffaaaaaa")
        local out = str_format(
            "Phrase Test \"%s\" -> /s: %s%s|r (%s / %s)",
            sample, actCol, sayAct, tostring(sayTier), tostring(sayReason)
        )
        if whAct ~= sayAct then
            local whCol = (whAct == "INVITE") and "|cff00ff00" or ((whAct == "REDIRECT") and "|cffffd100" or "|cffaaaaaa")
            out = out .. str_format(" | /w: %s%s|r (%s / %s)", whCol, whAct, tostring(whTier), tostring(whReason))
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
    elseif cmd == "pvp" then
        self:CheckCampPvPMismatch(true)
    elseif cmd == "autoleave" then
        local db = self:EnsureDB()
        db.settings.autoLeaveWhenRested = not (db.settings.autoLeaveWhenRested ~= false)
        self:Print("Mode A Guest Auto-Leave when Well-Rested: " .. (db.settings.autoLeaveWhenRested and "|cff00ff00ON|r (Hosts NEVER auto-leave!)" or "|cffff5555OFF|r"))
        if self.mainFrame and self.mainFrame:IsShown() then self:RefreshMainUI() end
    elseif cmd == "automode" then
        local db = self:EnsureDB()
        db.settings.autoToggleHostByBag = not (db.settings.autoToggleHostByBag ~= false)
        self:Print("Auto Host/Ask Mode from Cozy Sleeping Bag CD: " .. (db.settings.autoToggleHostByBag and "|cff00ff00ON|r" or "|cffff5555OFF|r"))
        if db.settings.autoToggleHostByBag then self:SyncAutoHostMode(true) end
        if self.mainFrame and self.mainFrame:IsShown() then self:RefreshMainUI() end
    elseif cmd == "channel" or cmd == "chat" or cmd:sub(1, 8) == "channel " or cmd:sub(1, 5) == "chat " then
        local rest = Trim(raw:gsub("^%S+%s*", ""))
        if rest == "" then
            local genId, genName = self:GetGeneralChannelInfo()
            local genInfo = (genId and genId > 0)
                and str_format("|cff00ff00/%d (%s)|r", genId, tostring(genName or "General"))
                or "|cffffaa00Not joined (fallback: /s)|r"
            self:Print(str_format(
                "Chat Channels | Points/Stacks: |cff00ff00%s|r | Ask/Host/Thanks: |cff00ff00%s|r | Zone General: %s",
                self:GetPointsChatChannel(),
                self:GetShoutChatChannel(),
                genInfo
            ))
            self:Print("Usage: |cfff5a623/snuggies channel [party|general|say]|r (sets both) or |cfff5a623/snuggies channel [points|shouts] [party|general|say]|r")
            return
        end
        local parts = {}
        for tok in str_gmatch(str_lower(rest), "%S+") do
            tinsert(parts, tok)
        end
        if #parts == 1 then
            local mode = NormalizeChatChannel(parts[1], nil)
            if not mode then
                self:Print("Unknown channel '" .. tostring(parts[1]) .. "'. Choose |cfff5a623party|r, |cfff5a623general|r, or |cfff5a623say|r.")
                return
            end
            self:SetPointsChatChannel(mode, true)
            self:SetShoutChatChannel(mode, true)
            if mode == "PARTY" then
                self:Print("All Snuggies channels set to |cff00ff00Party (/p)|r (points auto-send in /p; solo shouts gracefully fall back to /s).")
            elseif mode == "GENERAL" then
                local chId, chName = self:GetGeneralChannelInfo()
                local genNote = (chId and chId > 0)
                    and str_format("/%d %s", chId, tostring(chName or "General"))
                    or "not currently joined -> /s fallback"
                self:Print("All Snuggies channels set to |cff00ff00General Zone|r (" .. genNote .. ") -- 1-click hardware-safe buttons outdoors per Blizzard TOS.")
            else
                self:Print("All Snuggies channels set to |cff00ff00Say (/s)|r -- 1-click hardware-safe buttons outdoors per Blizzard TOS.")
            end
        else
            local scope = parts[1]
            local mode = parts[2]
            if scope == "points" or scope == "point" or scope == "stacks" or scope == "stack" or scope == "jokes" or scope == "joke" then
                self:SetPointsChatChannel(mode, false)
            elseif scope == "shouts" or scope == "shout" or scope == "ask" or scope == "host" or scope == "public" or scope == "thanks" then
                self:SetShoutChatChannel(mode, false)
            else
                self:Print("Usage: |cfff5a623/snuggies channel [party|general|say]|r or |cfff5a623/snuggies channel [points|shouts] [party|general|say]|r")
            end
        end
    elseif cmd == "quest" or cmd:sub(1, 6) == "quest " or cmd == "sleepbag" or cmd:sub(1, 9) == "sleepbag " or cmd == "route" then
        local subArg = ""
        if cmd:sub(1, 6) == "quest " or cmd:sub(1, 9) == "sleepbag " then
            subArg = Trim(raw:gsub("^%S+%s*", ""))
        end
        self:OpenSleepingBagQuestTracker(subArg)
    elseif cmd == "minimap" then
        local db = self:EnsureDB()
        local nextVal = not (db.separateMinimapIcon == true)
        db.separateMinimapIcon = nextVal
        db.settings.separateMinimapIcon = nextVal
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            pcall(_G.IllusoryBiasHub.RefreshMinimapButtons, _G.IllusoryBiasHub)
        elseif nextVal then
            self:ShowStandaloneMinimapButton()
        end
        self:Print("Keep Separate Snuggies Minimap Icon: " .. (nextVal and "|cff00ff00ON|r" or "|cfff5a623OFF (consolidated)|r"))
        if self.mainFrame and self.mainFrame:IsShown() then self:RefreshMainUI() end
    elseif cmd == "raidwarn" then
        local db = self:EnsureDB()
        db.settings.raidWarningAlerts = not (db.settings.raidWarningAlerts ~= false)
        self:Print("Raid Warning Alerts (60m/45m/30m, Host nudges & stand cues): " .. (db.settings.raidWarningAlerts and "|cff00ff00ON|r" or "|cffff5555OFF|r"))
        if db.settings.raidWarningAlerts then
            self:ShowRaidWarning("Snuggies Raid Warning Alerts ENABLED!", true)
        end
        if self.mainFrame and self.mainFrame:IsShown() then self:RefreshMainUI() end
    elseif cmd == "maxlevel" or cmd == "lv60" or cmd == "level60" then
        local db = self:EnsureDB()
        db.settings.suppressAtMaxLevel = not (db.settings.suppressAtMaxLevel ~= false)
        self:UpdateMaxLevelState()
        self:Print("Disable All Prompts at Level 60 (Max Level): " .. (db.settings.suppressAtMaxLevel and "|cff00ff00ON|r" or "|cffff5555OFF|r"))
        if self.mainFrame and self.mainFrame:IsShown() then self:RefreshMainUI() end
    elseif cmd == "status" then
        local db = self:EnsureDB()
        local _, stacks, rem, inBag, hasBonusXP, buffInfo = self:ScanUnitBuffs("player")
        local hTop = self:GetSortedLeaders("Horde")[1]
        local aTop = self:GetSortedLeaders("Alliance")[1]
        local tentStr = "No"
        if buffInfo and buffInfo.hasTent then
            tentStr = (buffInfo.tentXPPercent and buffInfo.tentXPPercent > 0)
                and str_format("Yes (+%d%% XP)", buffInfo.tentXPPercent)
                or "Yes"
        end
        local inCityStatus = self:IsInCapitalCity()
        local hostStatusLabel = inCityStatus and "OFF (Capital City)"
            or (self:IsMaxLevelSuppressed() and "OFF (Level 60 Max)" or (db.settings.hostEnabled and "ON" or "OFF"))
        self:Print(str_format(
            "v%s | Host: %s (AutoMode: %s) | Chat: Points=%s Shouts=%s | AutoLeave(Guest): %s | RaidWarn: %s | Campfire: %s | Tent: %s | InBag: %s | BonusXP: %s | Buff: %d/3 (%dm) | Horde #1: %s | Alliance #1: %s",
            tostring(self.VERSION),
            hostStatusLabel,
            (db.settings.autoToggleHostByBag ~= false) and "ON" or "OFF",
            self:GetPointsChatChannel(),
            self:GetShoutChatChannel(),
            (db.settings.autoLeaveWhenRested ~= false) and "ON" or "OFF",
            (db.settings.raidWarningAlerts ~= false) and "ON" or "OFF",
            (buffInfo and buffInfo.hasCampfire) and "Yes" or "No",
            tentStr,
            inBag and "Yes" or "No",
            hasBonusXP and "Yes" or "No",
            stacks,
            math_floor((rem or 0) / 60),
            (hTop and hTop.name) or "None",
            (aTop and aTop.name) or "None"
        ))
    else
        self:Print("Commands: |cfff5a623/snuggies|r (UI), |cfff5a623guide|r (4-Step Tutorial), |cfff5a623say|r/|cfff5a623s|r (1-click /s Ask or Host shout), |cfff5a623host|r (Toggle Host), |cfff5a623quest|r (or |cfff5a623/sleepbag|r), |cfff5a623channel [points|shouts] [party|general|say]|r, |cfff5a623toggle/on/off|r, |cfff5a623autoleave|r, |cfff5a623automode|r, |cfff5a623raidwarn|r, |cfff5a623ask|r, |cfff5a623thanks|r, |cfff5a623leave|r, |cfff5a623joke [1|2|3|ask|thanks|leave|hostleave|hostinvite]|r, |cfff5a623suggest <name>|r, |cfff5a623buffs|r, |cfff5a623pvp|r, |cfff5a623down|r, |cfff5a623status|r, |cfff5a623testphrase <msg>|r, |cfff5a623theme|r, |cfff5a623demo|r")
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
evFrame:RegisterEvent("PLAYER_LOGOUT")
evFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
evFrame:RegisterEvent("PLAYER_LEVEL_UP")
evFrame:RegisterEvent("PLAYER_DEAD")
evFrame:RegisterEvent("PLAYER_UNGHOST")
evFrame:RegisterEvent("PLAYER_ALIVE")
evFrame:RegisterEvent("PLAYER_UPDATE_RESTING")
evFrame:RegisterEvent("CHAT_MSG_SAY")
evFrame:RegisterEvent("CHAT_MSG_YELL")
evFrame:RegisterEvent("CHAT_MSG_WHISPER")
evFrame:RegisterEvent("CHAT_MSG_ADDON")
if type(evFrame.RegisterUnitEvent) == "function" then
    -- P1 C++ Engine-Level Unit Filtering: zero Lua dispatch for non-player auras/casts in 40-man raids & cities!
    evFrame:RegisterUnitEvent("UNIT_AURA", "player")
    evFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
else
    evFrame:RegisterEvent("UNIT_AURA")
    evFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
end
evFrame:RegisterEvent("BAG_UPDATE_COOLDOWN")
evFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
evFrame:RegisterEvent("CHANNEL_UI_UPDATE")
evFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
evFrame:RegisterEvent("ZONE_CHANGED")
evFrame:RegisterEvent("ZONE_CHANGED_INDOORS")
evFrame:RegisterEvent("RAID_TARGET_UPDATE")
evFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
evFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
evFrame:RegisterEvent("PLAYER_REGEN_DISABLED")

-- Dedicated C++-filtered UNIT_FACTION listeners (RegisterUnitEvent supports up to 2 unit tokens per frame in WoW 1.60.1)
local function OnPartyUnitFaction(_, _, unit)
    if S:IsInCapitalCity() or S:IsMaxLevelSuppressed() then return end
    if (S._inSnuggiesParty or time() <= (S.bagDownUntil or 0)) and not (InCombatLockdown and InCombatLockdown()) then
        pcall(S.CheckCampPvPMismatch, S, false)
    end
    if S.mainFrame and S.mainFrame:IsShown() then
        pcall(S.RefreshMainUI, S)
    end
end
if type(evFrame.RegisterUnitEvent) == "function" then
    local facUnits = { { "player", "party1" }, { "party2", "party3" }, { "party4" } }
    for fi = 1, #facUnits do
        local ff = CreateFrame("Frame")
        ff:RegisterUnitEvent("UNIT_FACTION", facUnits[fi][1], facUnits[fi][2])
        ff:SetScript("OnEvent", OnPartyUnitFaction)
    end
else
    evFrame:RegisterEvent("UNIT_FACTION")
end

evFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        S.playerMaxSeenLevel = 0
        S:EnsureDB()
        S:RefreshPlayerLevel(nil)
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
        S:UpdateCapitalCityState()
        S:UpdateMaxLevelState()
        if (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) then
            S:SyncAutoHostMode(false)
            S:EvaluatePlayerBuffs()
        end
        -- Periodic 15s buff-duration check so 3/3 Well-Rested ticking below 60m (no Bonus XP) triggers reliably even without UNIT_AURA
        if C_Timer and C_Timer.NewTicker then
            if not S._evalTicker then
                S._evalTicker = C_Timer.NewTicker(15, function()
                    if (not (InCombatLockdown and InCombatLockdown())) and (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) then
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
                    if (not (InCombatLockdown and InCombatLockdown())) and (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) then
                        pcall(S.EvaluatePlayerBuffs, S)
                    end
                end
            end)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(5, function()
                if (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) then
                    S:BroadcastSelfStats()
                end
            end)
        end
    elseif event == "PLAYER_LEVEL_UP" then
        -- Classic / Forever 1.60.1 timing guard: UnitLevel("player") can still return 59 on the frame PLAYER_LEVEL_UP(60) fires!
        local newLevel = ...
        S:RefreshPlayerLevel(newLevel)
        S:UpdateMaxLevelState()
        if (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) and not (InCombatLockdown and InCombatLockdown()) then
            pcall(S.EvaluatePlayerBuffs, S)
        end
        if S.mainFrame and S.mainFrame:IsShown() then
            pcall(S.RefreshMainUI, S)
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
            if S:IsInCapitalCity() or S:IsMaxLevelSuppressed() then return end
            -- FU-068: Debounce player UNIT_AURA bursts (0.25s) to eliminate redundant buff scans
            if not S._auraEvalPending then
                S._auraEvalPending = true
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.25, function()
                        S._auraEvalPending = false
                        if (not (InCombatLockdown and InCombatLockdown())) and (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) then
                            pcall(S.EvaluatePlayerBuffs, S)
                        end
                    end)
                else
                    S._auraEvalPending = false
                    pcall(S.EvaluatePlayerBuffs, S)
                end
            end
        end
    elseif event == "UNIT_FACTION" then
        if S:IsInCapitalCity() or S:IsMaxLevelSuppressed() then return end
        local unit = ...
        if unit == "player" or (type(unit) == "string" and str_sub(unit, 1, 5) == "party") then
            if (S._inSnuggiesParty or time() <= (S.bagDownUntil or 0)) and not (InCombatLockdown and InCombatLockdown()) then
                pcall(S.CheckCampPvPMismatch, S, false)
            end
            if S.mainFrame and S.mainFrame:IsShown() then
                pcall(S.RefreshMainUI, S)
            end
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if S:IsInCapitalCity() or S:IsMaxLevelSuppressed() then return end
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
    elseif event == "PLAYER_LOGOUT" then
        S:ClearHostDiamondMarker(false)
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Reset stack baseline & invalidate General channel cache on zoning/reload
        S._stackBaselineInit = false
        S:InvalidateGeneralChannelCache()
        S:RefreshPlayerLevel(nil)
        S:ClearHostDiamondMarker(false)
        S:UpdateCapitalCityState()
        S:UpdateMaxLevelState()
        if UnitIsDeadOrGhost then
            local okDead, isDead = pcall(UnitIsDeadOrGhost, "player")
            if okDead and isDead then
                S:HideToastIfKind(nil)
            end
        end
    elseif event == "PLAYER_DEAD" then
        -- P0 Res-Popup Safety: immediately hide any Snuggies toast on death so StaticPopup1 is never obscured
        S:CancelHostNudgeTimers()
        S:CancelRefreshCampTimers()
        S:ClearHostDiamondMarker(false)
        S:HideToastIfKind(nil)
        if S.guideFrame and S.guideFrame:IsShown() then
            S.guideFrame:Hide()
        end
        S._stackBaselineInit = false
    elseif event == "PLAYER_UNGHOST" or event == "PLAYER_ALIVE" then
        S._stackBaselineInit = false
    elseif event == "PLAYER_UPDATE_RESTING" then
        -- FU-126: Capital Cities (Orgrimmar, Stormwind, Ironforge, Thunder Bluff, Undercity, Darnassus, Silvermoon, Exodar)
        -- turn Snuggies OFF automatically; non-capital world inns (Crossroads, Goldshire, Booty Bay, etc.) preserve ERR-107!
        if S:UpdateCapitalCityState() or S:UpdateMaxLevelState() then
            return
        end
        local _, _, _, inBagNow = S:ScanUnitBuffs("player")
        if inBagNow then
            S:HideRefreshToast()
            S:HideToastIfKind("ask")
        end
    elseif event == "RAID_TARGET_UPDATE" or event == "PLAYER_TARGET_CHANGED" then
        if event == "RAID_TARGET_UPDATE" then
            local markNow, isSecret = GetPlayerRaidMarkSafe()
            if (not isSecret) and markNow ~= 3 then
                S._hostDiamondApplied = false
                S._pendingClearDiamond = false
                S:HideToastIfKind("cleardiamond")
            end
        end
        if not (InCombatLockdown and InCombatLockdown()) then
            if (S.toastFrame and S.toastFrame.IsShown and S.toastFrame:IsShown()) or (S.mainFrame and S.mainFrame:IsShown()) then
                pcall(S.RefreshLiveSecureDiamondMacros, S)
            end
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        pcall(S.SyncSecureActionOverlays, S, true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if S._pendingCapitalCityDisarm or S._pendingCapitalCityResume or S:IsInCapitalCity() then
            pcall(S.UpdateCapitalCityState, S)
        end
        if S._pendingMaxLevelDisarm or S._pendingMaxLevelResume or S:IsMaxLevelSuppressed() then
            pcall(S.UpdateMaxLevelState, S)
        end
        pcall(S.SyncSecureActionOverlays, S)
        if C_Timer and C_Timer.After then
            -- ERR-107: Next-tick guard ensures even if Blizzard's SecureStateDriverManager evaluated "[combat] hide; show"
            -- after our PLAYER_REGEN_ENABLED handler, any overlay whose parent closed mid-combat stays unregistered & hidden!
            C_Timer.After(0, function()
                if not InCombat() then
                    pcall(S.SyncSecureActionOverlays, S)
                end
            end)
        end
        if S._pendingHubOverlaySync then
            S._pendingHubOverlaySync = false
            pcall(S.RefreshHubSecureButton, S, true)
        end
        if S._pendingPostCombatSayMode then
            local deferredMode = S._pendingPostCombatSayMode
            S._pendingPostCombatSayMode = nil
            if (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) then
                if deferredMode == "host" and S:HasPartyRoom() then
                    pcall(S.ShowHostInviteToast, S, true)
                else
                    pcall(S.ShowRefreshToast, S, true, nil, "ask")
                end
            end
        end
        if S._pendingClearDiamond then
            S._pendingClearDiamond = false
            if (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed()) and IsPlayerMarkedDiamond() then
                S:ShowClearDiamondToast(S._pendingClearReason)
            end
        end
    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        S:UpdateCapitalCityState()
        S:UpdateMaxLevelState()
    elseif event == "CHANNEL_UI_UPDATE" or event == "ZONE_CHANGED_NEW_AREA" then
        if event == "ZONE_CHANGED_NEW_AREA" then
            S:UpdateCapitalCityState()
            S:UpdateMaxLevelState()
        end
        S:InvalidateGeneralChannelCache()
        if not (InCombatLockdown and InCombatLockdown()) then
            pcall(S.RefreshHubSecureButton, S, false)
            if S.mainFrame and S.mainFrame:IsShown() and S.activeTab == "Settings" then
                pcall(S.RefreshMainUI, S)
            end
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        -- P2 Combat GCD Gate & FU-126 Capital City / Lv60 Shutoff: skip mid-combat GCD bursts, cities, Lv60 & throttle to 0.5s
        if (InCombatLockdown and InCombatLockdown()) or S:IsInCapitalCity() or S:IsMaxLevelSuppressed() then return end
        local nowCd = (GetTime and GetTime()) or 0
        if (nowCd - (S._lastBagCdEvent or 0)) < 0.5 then return end
        S._lastBagCdEvent = nowCd
        pcall(S.CheckSleepingBagCooldown, S)
        pcall(S.SyncAutoHostMode, S, false)
    elseif event == "GROUP_ROSTER_UPDATE" then
        local nowInGroup = (IsInGroup and IsInGroup()) and true or false
        if S:IsInCapitalCity() then
            S._wasInGroup = nowInGroup
            S:UpdateCapitalCityState()
            return
        end
        if S:IsMaxLevelSuppressed() then
            S._wasInGroup = nowInGroup
            S:UpdateMaxLevelState()
            return
        end
        local isRaid = (IsInRaid and IsInRaid()) and true or false
        -- Bug #1 fix: Always immediately dismiss any open Ask/Refresh invite toast while in a group
        if nowInGroup then
            S:HideRefreshToast()
        end
        -- Joining a party offers cheeky Thank-You + Smart Buff-Ask toast (Guests ONLY — never a Host!)
        if nowInGroup and not S._wasInGroup then
            S:HideRefreshToast()
            S:HideToastIfKind("ask")
            if not isRaid and not S:IsAutoPaused() then
                local nearCamp, _, _, inBag = S:ScanUnitBuffs("player")
                local nowTs = time()
                local recentAsk = (nowTs - (S._lastAskClickedAt or 0)) <= 180
                local recentWhisper = (nowTs - (S._lastSnuggiesWhisperAt or 0)) <= 120
                local isHost = S:IsCurrentGroupHost()
                if isHost then
                    S._inSnuggiesParty = true
                    S.hostedCurrentGroup = true
                elseif recentAsk or recentWhisper or nearCamp or inBag then
                    S._inSnuggiesParty = true
                    S:RecordStat("joined", 1)
                    if S:EnsureDB().settings.thankYouToast ~= false then
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0.35, function()
                                if (not S:IsInCapitalCity()) and (not S:IsMaxLevelSuppressed())
                                    and IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid())
                                    and not S:IsCurrentGroupHost() and not (InCombatLockdown and InCombatLockdown())
                                then
                                    pcall(S.ShowThankYouToast, S, false)
                                end
                            end)
                        else
                            pcall(S.ShowThankYouToast, S, false)
                        end
                    end
                end
            end
        elseif S._wasInGroup and not nowInGroup then
            -- v1.0.3 / FU-089: Left party -> cancel refresh camp timers, dismiss party-bound toasts & reset camp flags cleanly
            S:CancelRefreshCampTimers()
            S:HideToastIfKind("thanks")
            S:HideToastIfKind("turnover")
            S:HideToastIfKind("farewell")
            local wasHostGroup = (S.hostedCurrentGroup == true)
            S._inSnuggiesParty = false
            S.hostedCurrentGroup = false
            S._stackJokeSent = {}
            S._wrapUpJokeSent = false
            S._refreshCampDone = false
            local _, _, _, stillInBag = S:ScanUnitBuffs("player")
            if not stillInBag then
                S:ClearHostDiamondMarker(false, wasHostGroup or IsPlayerMarkedDiamond(), "Your Snuggies camp party finished.")
            end
            pcall(S.SyncAutoHostMode, S, false)
        end
        S._wasInGroup = nowInGroup
        -- Re-check Host Purple Diamond marker on party formation / leader transition (Classic/Forever SetRaidTarget timing!)
        local _, _, _, inBagRoster = S:ScanUnitBuffs("player")
        S:SyncHostDiamondMarker(inBagRoster, false)
        -- ERR-054: Keep Host Invite toast open across 1/5 -> 2/5 -> 3/5 -> 4/5 joins with live count updates;
        -- auto-hide ONLY when party hits 5/5 full (or raid), player dies/ghosts (ERR-045), or user dismisses it!
        S:SyncHostInviteToast()
        if not (InCombatLockdown and InCombatLockdown()) then
            pcall(S.EvaluatePlayerBuffs, S)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(2, function() S:BroadcastSelfStats() end)
        end
    end
end)

-- Register Snuggies in universal _G.WOWEngineModules Suite Registry (backwards-compatible with _G.SnuggiesLoaded)
local snuggiesDescriptor = {
    id = "Snuggies",
    title = "Snuggies",
    version = S.VERSION,
    standalone = not isWOWEngineHost,
    owner = isWOWEngineHost and "WOWEngine" or (addonName or "Snuggies"),
    slash = "/snuggies",
    api = S,
    attachWOWEngine = function(weNS)
        S:AttachWOWEngine(weNS)
    end,
}

if isWOWEngineHost and type(NS) == "table" and type(NS.RegisterSuiteModule) == "function" then
    NS:RegisterSuiteModule("Snuggies", snuggiesDescriptor)
else
    _G.WOWEngineModules["Snuggies"] = snuggiesDescriptor
end

-- Unified 3-Tier _G.IllusoryBiasHub Minimap & Matrix Registration (hub.rev = 1)
if type(_G.IllusoryBiasHub) == "table" then
    if (not isWOWEngineHost) and type(_G.IllusoryBiasHub.RegisterAddon) == "function" then
        _G.IllusoryBiasHub:RegisterAddon("Snuggies", {
            title = "Snuggies & Sleeping Bag",
            icon = "Interface\\AddOns\\Snuggies\\Media\\Snuggies-Icon",
            order = 20,
            isLoaded = function() return true end,
            onOpen = function() S:ToggleMainUI() end,
            menuActions = {
                { label = "Snuggies Hub", fn = function() S:ToggleMainUI() end },
                { label = "Snuggies Quick Guide", fn = function() S:ShowGuide(1) end },
                { label = "Sleeping Bag (Lv14+)", fn = function()
                    local sb = _G.WOWEngineModules and _G.WOWEngineModules["SleepingBagTracker"] and _G.WOWEngineModules["SleepingBagTracker"].api
                    if sb and sb.ToggleUI then
                        sb:ToggleUI()
                    else
                        S:OpenSleepingBagQuestTracker("")
                    end
                end },
            },
            getMinimapDB = function() return S:GetDB() end,
            showOwnButton = function() S:ShowStandaloneMinimapButton() end,
            hideOwnButton = function() S:HideStandaloneMinimapButton() end,
            isSeparateOptOut = function()
                local db = S:GetDB()
                return type(db) == "table" and db.separateMinimapIcon == true
            end,
            setSeparateOptOut = function(v)
                local db = S:GetDB()
                if type(db) == "table" then
                    db.separateMinimapIcon = v and true or false
                    if type(db.settings) == "table" then
                        db.settings.separateMinimapIcon = db.separateMinimapIcon
                    end
                end
                if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
                    _G.IllusoryBiasHub:RefreshMinimapButtons()
                end
                if S.mainFrame and S.mainFrame:IsShown() then
                    S:RefreshMainUI()
                end
            end,
        })
    end
    if type(_G.IllusoryBiasHub.RegisterMatrixCard) == "function" then
        _G.IllusoryBiasHub:RegisterMatrixCard("snuggies_leaderboard", {
            moduleId = "snuggies",
            order = 85,
            title = "Snuggies Camp Leaderboards & Stats",
            desc = "Horde & Alliance campfire host leaderboard, buff refreshes & Sleeping Bag tracker.",
            btn = "Open Snuggies",
            isAvailable = function() return true end,
            fn = function() S:ToggleMainUI() end,
        })
    end
end
