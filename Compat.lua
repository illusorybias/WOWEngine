local addonName, NS = ...
NS.Compat = {}
local C = NS.Compat

function C.Trim(s)
    if type(s) ~= "string" then return "" end
    return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

-- Safe secret-value check (Midnight 12.x / WoW Forever 1.60.1)
function C.IsSecret(val)
    if issecretvalue then
        return issecretvalue(val)
    end
    return false
end

function C.SafeStr(val)
    if val == nil or C.IsSecret(val) then return nil end
    return tostring(val)
end

function C.IsAddOnLoaded(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, name)
        if ok and loaded then return true end
    elseif IsAddOnLoaded then
        local ok, loaded = pcall(IsAddOnLoaded, name)
        if ok and loaded then return true end
    end
    return false
end

-- Cross-client Item Info (WoW Forever 1.60.1 & Mainline 12.x; nil-safe with C_Item.GetItemInfoByID fallback)
function C.GetItemInfo(item)
    if not item then return nil end
    if type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" then
        local ok, a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q = pcall(C_Item.GetItemInfo, item)
        if ok and a ~= nil then
            return a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q
        end
    end
    local numID = tonumber(item) or (type(item) == "string" and tonumber(string.match(item, "item:(%d+)"))) or nil
    if numID and type(C_Item) == "table" and type(C_Item.GetItemInfoByID) == "function" then
        local ok, a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q = pcall(C_Item.GetItemInfoByID, numID)
        if ok and a ~= nil then
            return a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q
        end
    end
    if type(GetItemInfo) == "function" then
        local ok, a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q = pcall(GetItemInfo, item)
        if ok and a ~= nil then
            return a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q
        end
    end
    return nil
end

function C.GetItemInfoInstant(item)
    if not item then return nil end
    if type(C_Item) == "table" and type(C_Item.GetItemInfoInstant) == "function" then
        local ok, a, b, c, d, e, f, g = pcall(C_Item.GetItemInfoInstant, item)
        if ok and a ~= nil then
            return a, b, c, d, e, f, g
        end
    end
    if type(GetItemInfoInstant) == "function" then
        local ok, a, b, c, d, e, f, g = pcall(GetItemInfoInstant, item)
        if ok and a ~= nil then
            return a, b, c, d, e, f, g
        end
    end
    return nil
end

function C.RequestLoadItemDataByID(itemID)
    if itemID and C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    end
end

-- Cross-client Container API shim
function C.GetContainerNumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bag) or 0
    elseif GetContainerNumSlots then
        return GetContainerNumSlots(bag) or 0
    end
    return 0
end

function C.GetContainerItemLink(bag, slot)
    if C_Container and C_Container.GetContainerItemLink then
        return C_Container.GetContainerItemLink(bag, slot)
    elseif GetContainerItemLink then
        return GetContainerItemLink(bag, slot)
    end
    return nil
end

-- Returns: icon, count, isLocked, quality, hyperlink, itemID, isBound
function C.GetContainerItemDetails(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then
            return info.iconFileID, info.stackCount, info.isLocked, info.quality, info.hyperlink, info.itemID, info.isBound
        end
        return nil
    elseif GetContainerItemInfo then
        local icon, count, locked, quality, _, _, link, _, _, itemID = GetContainerItemInfo(bag, slot)
        return icon, count, locked, quality, link, itemID, nil
    end
    return nil
end

function C.PickupContainerItem(bag, slot)
    if C_Container and C_Container.PickupContainerItem then
        return C_Container.PickupContainerItem(bag, slot)
    elseif PickupContainerItem then
        return PickupContainerItem(bag, slot)
    end
end

function C.SortBags()
    if C_Container and C_Container.SortBags then
        C_Container.SortBags()
        return true
    elseif SortBags then
        SortBags()
        return true
    end
    return false
end

function C.SortBankBags()
    if C_Container and C_Container.SortBankBags then
        C_Container.SortBankBags()
        return true
    elseif SortBankBags then
        SortBankBags()
        return true
    end
    return false
end

function C.FormatMoney(copper)
    copper = tonumber(copper) or 0
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(copper)
    elseif GetCoinTextureString then
        return GetCoinTextureString(copper)
    end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    return string.format("|cffffd100%dg|r |cffc0c0c0%ds|r |cffeda55f%dc|r", g, s, c)
end

-- Preserve single space for WoW Forever two-name characters and hyphens for cross-realm
function C.NormalizeRecipient(rawName)
    if not rawName or C.IsSecret(rawName) then return nil end
    local trimmed = C.Trim(tostring(rawName))
    if trimmed == "" then return nil end
    trimmed = string.gsub(trimmed, "%s+", " ")
    return trimmed
end

function C.StripLocalRealm(fullName)
    local clean = C.NormalizeRecipient(fullName)
    if not clean then return nil end
    local realm = C.SafeStr(GetRealmName())
    if not realm or realm == "" then return clean end

    local namePart, realmPart = string.match(clean, "^(.-)%-([^%-]+)$")
    if namePart and realmPart then
        local normCur = string.lower(string.gsub(realm, "[%s%-']", ""))
        local normPart = string.lower(string.gsub(realmPart, "[%s%-']", ""))
        if normCur == normPart then
            return C.NormalizeRecipient(namePart)
        end
    end
    return clean
end

-- Canonical comparison key for character names (handles local realm suffix, spacing, and case)
function C.CanonicalCharKey(name)
    local stripped = C.StripLocalRealm(name)
    if not stripped then return nil end
    return string.lower(stripped)
end

function C.IsSameCharacter(nameA, nameB)
    local kA = C.CanonicalCharKey(nameA)
    local kB = C.CanonicalCharKey(nameB)
    if not kA or not kB then return false end
    return kA == kB
end

function C.GetRawPlayerName()
    local name = C.SafeStr(UnitName("player"))
    return C.StripLocalRealm(name)
end

-- Returns the canonical full name of the logged-in character (resolves WoW Forever "Hide Second Name")
function C.GetPlayerName()
    if NS and NS.resolvedPlayerFullName and NS.resolvedPlayerFullName ~= "" then
        return NS.resolvedPlayerFullName
    end
    return C.GetRawPlayerName()
end

-- Performance caches for high-frequency matrix / recipe lookups (beta.32)
local _selfKeyCache = nil
local _selfKeyGuid = nil
local _selfKeyResolved = nil
local _selfKeyStamp = 0

local _dsCharKeyCache = {}
local _dsCharKeyStamp = 0
local _dsRecipeIndexCache = {}
local _mcRecipeIndexCache = {}
local _liveBagIndexCache = nil
local _liveBagIndexStamp = 0
local _profCapsCache = nil
local _profCapsStamp = 0

local function SafeNowPerf()
    if type(GetTime) == "function" then
        local ok, t = pcall(GetTime)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

function C.InvalidateLiveBagIndex()
    _liveBagIndexCache = nil
    _liveBagIndexStamp = 0
end

function C.InvalidateRecipeLookupCaches()
    _dsCharKeyCache = {}
    _dsCharKeyStamp = 0
    _dsRecipeIndexCache = {}
    _mcRecipeIndexCache = {}
    _profCapsCache = nil
    _profCapsStamp = 0
    _liveBagIndexCache = nil
    _liveBagIndexStamp = 0
end

local function GetSelfCanonicalKeySet()
    local now = SafeNowPerf()
    local pGuid = nil
    if UnitGUID then
        local okG, g = pcall(UnitGUID, "player")
        if okG and g and not C.IsSecret(g) then pGuid = g end
    end
    local resolved = NS and NS.resolvedPlayerFullName or nil
    if _selfKeyCache and _selfKeyGuid == pGuid and _selfKeyResolved == resolved and (now - _selfKeyStamp) < 10.0 then
        return _selfKeyCache
    end
    local set = {}
    local function addName(n)
        local k = n and C.CanonicalCharKey(n) or nil
        if k then set[k] = true end
    end
    addName(resolved)
    addName(C.GetRawPlayerName())
    if UnitFullName then
        local ok, fn, fr = pcall(UnitFullName, "player")
        if ok and fn and not C.IsSecret(fn) then
            addName(fn)
            if fr and not C.IsSecret(fr) and fr ~= "" then
                addName(fn .. "-" .. fr)
            end
        end
    end
    if pGuid and NS and NS.GetActiveRoster then
        local roster = NS:GetActiveRoster()
        if type(roster) == "table" then
            for exactName, info in pairs(roster) do
                if info and info.guid == pGuid then
                    addName(exactName)
                end
            end
        end
    end
    _selfKeyCache = set
    _selfKeyGuid = pGuid
    _selfKeyResolved = resolved
    _selfKeyStamp = now
    return set
end

-- Strict self-mail guard: matches both resolved full two-part name AND short "Hide Second Name" display name
function C.IsCurrentPlayer(candidateName)
    if not candidateName then return false end
    local key = C.CanonicalCharKey(candidateName)
    if not key then return false end
    local set = GetSelfCanonicalKeySet()
    return set[key] == true
end

local KNOWN_PRIMARY_PROFS = {
    "Herbalism", "Alchemy", "Enchanting", "Mining", "Blacksmithing",
    "Engineering", "Jewelcrafting", "Leatherworking", "Skinning",
    "Tailoring", "Inscription",
}

local KNOWN_SUB_PROFS = {
    "Cooking", "Fishing", "First Aid",
}

local function MatchCanonicalProf(rawName, list)
    if not rawName or C.IsSecret(rawName) then return nil end
    local low = string.lower(tostring(rawName))
    for _, canonical in ipairs(list) do
        if low == string.lower(canonical) or string.find(low, string.lower(canonical), 1, true) then
            return canonical
        end
    end
    return nil
end

local function PlayerKnowsAnySpell(spellIDs)
    for _, sid in ipairs(spellIDs) do
        if IsPlayerSpell then
            local ok, known = pcall(IsPlayerSpell, sid)
            if ok and known then return true end
        end
        if IsSpellKnown then
            local ok, known = pcall(IsSpellKnown, sid)
            if ok and known then return true end
        end
    end
    return false
end

local PRIMARY_PROF_SPELLS = {
    Herbalism      = { 2366, 2368, 3570, 11993, 28695, 2383 },
    Alchemy        = { 2259, 3101, 3464, 11611, 28596 },
    Enchanting     = { 7411, 7412, 7413, 13920, 28029, 13262 },
    Mining         = { 2575, 2576, 3564, 10248, 29354, 2656, 2580 },
    Blacksmithing  = { 2018, 3100, 3538, 9785, 29844 },
    Engineering    = { 4036, 4037, 4038, 12656, 30350 },
    Jewelcrafting  = { 25229, 25230, 28894, 28895, 28897, 31252 },
    Leatherworking = { 2108, 3104, 3811, 10662, 32549 },
    Skinning       = { 8613, 8617, 8618, 10768, 32678 },
    Tailoring      = { 3908, 3909, 3910, 12180, 26790 },
    Inscription    = { 45357, 45358, 45359, 45360, 45361, 51005 },
}

local SUB_PROF_SPELLS = {
    Cooking       = { 2550, 3102, 3413, 18260, 33359 },
    Fishing       = { 7620, 7731, 7732, 18248, 33095 },
    ["First Aid"] = { 3273, 3274, 7924, 10846, 27028 },
}

-- Scan current character's learned primary professions across Retail/Forever/MoP/TBC/Classic
function C.GetPlayerProfessions()
    local profs = {}

    -- Method 1: Modern GetProfessions() (use explicit array + numeric loop so nil slot 1 never skips slot 2)
    if GetProfessions and GetProfessionInfo then
        local okG, p1, p2 = pcall(GetProfessions)
        if okG then
            local slots = { [1] = p1, [2] = p2 }
            for i = 1, 2 do
                local idx = slots[i]
                if idx then
                    local ok, name, _, rank = pcall(GetProfessionInfo, idx)
                    if ok and name and not C.IsSecret(name) then
                        local canon = MatchCanonicalProf(name, KNOWN_PRIMARY_PROFS) or name
                        profs[canon] = tonumber(rank) or 1
                    end
                end
            end
        end
    end

    -- Method 2: Classic / WoW Forever Skill Lines (handles expansion prefixes & partial matches)
    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local ok, skillName, isHeader, _, skillRank = pcall(GetSkillLineInfo, i)
                if ok and not isHeader and skillName and not C.IsSecret(skillName) then
                    local canon = MatchCanonicalProf(skillName, KNOWN_PRIMARY_PROFS)
                    if canon then
                        profs[canon] = tonumber(skillRank) or profs[canon] or 1
                    end
                end
            end
        end
    end

    -- Method 3: Spellbook fallback (detects professions even if Classic Skill header is collapsed or uncached)
    for profName, spellList in pairs(PRIMARY_PROF_SPELLS) do
        if not profs[profName] and PlayerKnowsAnySpell(spellList) then
            profs[profName] = 1
        end
    end

    return profs
end

function C.RequestGuildScan()
    if not IsInGuild or not IsInGuild() then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then
        pcall(GuildRoster)
    end
end

function C.GetGuildMemberNames()
    local members = {}
    if not IsInGuild or not IsInGuild() then return members end
    local total = 0
    if GetNumGuildMembers then
        local ok, n = pcall(GetNumGuildMembers)
        if ok and n then total = n end
    end
    for i = 1, total do
        local ok, fullName, _, _, level, classDisplay, _, _, _, _, _, classFile = pcall(GetGuildRosterInfo, i)
        if ok and fullName and not C.IsSecret(fullName) then
            local clean = C.StripLocalRealm(fullName)
            if clean then
                table.insert(members, {
                    name = clean,
                    level = level or 0,
                    class = classFile or classDisplay or "UNKNOWN",
                })
            end
        end
    end
    return members
end

function C.GetFriendNames()
    local friends = {}
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local ok, num = pcall(C_FriendList.GetNumFriends)
        if ok and num then
            for i = 1, num do
                local okInfo, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
                if okInfo and info and info.name and not C.IsSecret(info.name) then
                    local clean = C.StripLocalRealm(info.name)
                    if clean then
                        table.insert(friends, {
                            name = clean,
                            level = info.level or 0,
                            class = info.className or "UNKNOWN",
                        })
                    end
                end
            end
        end
    elseif GetNumFriends and GetFriendInfo then
        local ok, num = pcall(GetNumFriends)
        if ok and num then
            for i = 1, num do
                local okInfo, name, level, className = pcall(GetFriendInfo, i)
                if okInfo and name and not C.IsSecret(name) then
                    local clean = C.StripLocalRealm(name)
                    if clean then
                        table.insert(friends, {
                            name = clean,
                            level = level or 0,
                            class = className or "UNKNOWN",
                        })
                    end
                end
            end
        end
    end
    return friends
end

-- ============================================================
-- EXTERNAL ADDON BRIDGES: ALTOHOLIC/DATASTORE, MASTERCRAFT, AUCTIONATOR
-- ============================================================

function C.IsAltoholicAvailable()
    return (_G.DataStore ~= nil) or (_G.Altoholic ~= nil) or C.IsAddOnLoaded("Altoholic") or C.IsAddOnLoaded("DataStore")
end

function C.IsMastercraftAvailable()
    return (_G.Mastercraft ~= nil) or (_G.MasterCraft ~= nil) or (_G.MastercraftDB ~= nil) or C.IsAddOnLoaded("Mastercraft")
end

C.AH_SCAN_MAX_AGE_SECONDS = 86400 -- 24 hours

function C.IsAuctionatorAvailable()
    return (_G.Auctionator ~= nil) or (_G.AUCTIONATOR_PRICE_DATABASE ~= nil) or C.IsAddOnLoaded("Auctionator")
end

function C.IsAuctioneerAvailable()
    return (_G.AucAdvanced ~= nil)
        or (_G.AucAdvancedData ~= nil)
        or C.IsAddOnLoaded("Auc-Advanced")
        or C.IsAddOnLoaded("Auctioneer")
end

function C.IsAuctionHouseAddonAvailable()
    return C.IsAuctionatorAvailable() or C.IsAuctioneerAvailable()
end

local function SafeUnixNow()
    if type(time) == "function" then
        local ok, t = pcall(time)
        if ok and type(t) == "number" and t > 0 then
            return t
        end
    end
    return 0
end

local function GetAuctionatorRealmScanTimestamp()
    local bestTs = nil
    local function consider(val)
        local n = tonumber(val)
        if n and n > 1000000000 and ((not bestTs) or n > bestTs) then
            bestTs = n
        end
    end

    local Auc = _G.Auctionator
    if type(Auc) == "table" then
        if type(Auc.SavedState) == "table" then
            consider(Auc.SavedState.TimeOfLastReplicateScan)
            consider(Auc.SavedState.TimeOfLastGetAllScan)
            consider(Auc.SavedState.TimeOfLastBrowseScan)
            consider(Auc.SavedState.LastFullScanTime)
        end
        if type(Auc.State) == "table" then
            consider(Auc.State.LastFullScanTime)
            consider(Auc.State.TimeOfLastReplicateScan)
        end
    end
    consider(_G.AUCTIONATOR_LAST_SCAN_TIME)
    if type(_G.AUCTIONATOR_SAVEDVARS) == "table" then
        consider(_G.AUCTIONATOR_SAVEDVARS.lastScanTime)
        consider(_G.AUCTIONATOR_SAVEDVARS.TimeOfLastReplicateScan)
    end
    return bestTs
end

local function GetAuctioneerRealmScanTimestamp()
    local bestTs = nil
    local function consider(val)
        local n = tonumber(val)
        if n and n > 1000000000 and ((not bestTs) or n > bestTs) then
            bestTs = n
        end
    end

    local AA = _G.AucAdvanced
    if type(AA) == "table" then
        if type(AA.Scan) == "table" then
            if type(AA.Scan.GetScanStats) == "function" then
                local ok, stats = pcall(AA.Scan.GetScanStats)
                if ok and type(stats) == "table" then
                    consider(stats.endTime)
                    consider(stats.startTime)
                    consider(stats.time)
                end
            end
            if type(AA.Scan.GetImageInfo) == "function" then
                local ok, info = pcall(AA.Scan.GetImageInfo)
                if ok and type(info) == "table" then
                    consider(info.time)
                    consider(info.imageTime)
                end
            end
        end
    end

    local aaData = _G.AucAdvancedData
    if type(aaData) == "table" then
        local serverKey = (type(AA) == "table" and type(AA.Resources) == "table" and AA.Resources.ServerKeyCurrent) or nil
        if type(aaData.Scans) == "table" then
            if serverKey and type(aaData.Scans[serverKey]) == "table" then
                local sc = aaData.Scans[serverKey]
                consider(sc.time)
                consider(sc.lastScan)
                consider(sc.image and sc.image.time)
            end
            if not bestTs then
                for _, sc in pairs(aaData.Scans) do
                    if type(sc) == "table" then
                        consider(sc.time)
                        consider(sc.lastScan)
                        consider(sc.image and sc.image.time)
                    end
                end
            end
        end
        if type(aaData.UtilScanStats) == "table" then
            if serverKey and type(aaData.UtilScanStats[serverKey]) == "table" then
                consider(aaData.UtilScanStats[serverKey].lastScan)
                consider(aaData.UtilScanStats[serverKey].time)
            end
        end
    end

    return bestTs
end

-- Summarize active realm/faction scan freshness across Auctionator & Auctioneer
function C.GetAuctionHouseScanFreshnessSummary(maxAgeSec)
    local limit = tonumber(maxAgeSec) or C.AH_SCAN_MAX_AGE_SECONDS
    local now = SafeUnixNow()
    local hasAuc = C.IsAuctionatorAvailable()
    local hasAeer = C.IsAuctioneerAvailable()
    local aucTs = hasAuc and GetAuctionatorRealmScanTimestamp() or nil
    local aeerTs = hasAeer and GetAuctioneerRealmScanTimestamp() or nil

    local bestTs = nil
    local source = nil
    if aucTs and ((not aeerTs) or aucTs >= aeerTs) then
        bestTs = aucTs
        source = "Auctionator"
    elseif aeerTs then
        bestTs = aeerTs
        source = "Auctioneer"
    end

    local ageSec = (bestTs and now > 0) and math.max(0, now - bestTs) or nil
    local isFresh = (ageSec ~= nil and ageSec < limit) and true or false
    local isStale = (ageSec ~= nil and ageSec >= limit) and true or false

    local addonLabel = "Auctionator/Auctioneer"
    if hasAuc and not hasAeer then
        addonLabel = "Auctionator"
    elseif hasAeer and not hasAuc then
        addonLabel = "Auctioneer"
    end

    return {
        addonLoaded = (hasAuc or hasAeer) and true or false,
        hasAuctionator = hasAuc and true or false,
        hasAuctioneer = hasAeer and true or false,
        addonLabel = addonLabel,
        source = source,
        lastScanAgeSec = ageSec,
        isFresh = isFresh,
        isStale = isStale,
    }
end

local function QueryAuctionatorRecord(idNum, itemLink, now)
    local price = nil
    local listedCount = nil
    local ageSeconds = nil
    local ageDays = nil

    local Auc = _G.Auctionator
    local idKey = tostring(idNum)

    -- 1. Official Auctionator v1 read-only API (price + age in days)
    if type(Auc) == "table" and type(Auc.API) == "table" and type(Auc.API.v1) == "table" then
        local api = Auc.API.v1
        if type(api.GetAuctionPriceByItemID) == "function" then
            local ok, p = pcall(api.GetAuctionPriceByItemID, "WOWEngine", idNum)
            if ok and type(p) == "number" and p > 0 then
                price = p
            end
        end
        if (not price) and type(itemLink) == "string" and type(api.GetAuctionPriceByItemLink) == "function" then
            local ok, p = pcall(api.GetAuctionPriceByItemLink, "WOWEngine", itemLink)
            if ok and type(p) == "number" and p > 0 then
                price = p
            end
        end
        if type(api.GetAuctionAgeByItemID) == "function" then
            local ok, d = pcall(api.GetAuctionAgeByItemID, "WOWEngine", idNum)
            if ok and type(d) == "number" and d >= 0 then
                ageDays = d
            end
        end
        if (ageDays == nil) and type(itemLink) == "string" and type(api.GetAuctionAgeByItemLink) == "function" then
            local ok, d = pcall(api.GetAuctionAgeByItemLink, "WOWEngine", itemLink)
            if ok and type(d) == "number" and d >= 0 then
                ageDays = d
            end
        end
    end

    local scanDay0 = (type(Auc) == "table" and type(Auc.Constants) == "table" and tonumber(Auc.Constants.SCAN_DAY_0)) or 1577836800
    local curScanDay = (now > scanDay0) and math.floor((now - scanDay0) / 86400) or nil

    local function inspectPriceRec(rec)
        if type(rec) ~= "table" then return end
        if (not price) and tonumber(rec.m) and tonumber(rec.m) > 0 then
            price = tonumber(rec.m)
        end
        if tonumber(rec.t) and tonumber(rec.t) > 1000000000 and now > 0 then
            local recAge = math.max(0, now - tonumber(rec.t))
            if ageSeconds == nil or recAge < ageSeconds then
                ageSeconds = recAge
            end
        end
        local bestDay = -1
        if type(rec.a) == "table" then
            for dayK, cnt in pairs(rec.a) do
                local dn = tonumber(dayK)
                if dn and dn >= bestDay then
                    bestDay = dn
                    if tonumber(cnt) then
                        listedCount = tonumber(cnt)
                    end
                end
            end
        elseif tonumber(rec.l) then
            listedCount = tonumber(rec.l)
        end
        if bestDay < 0 and type(rec.h) == "table" then
            for dayK in pairs(rec.h) do
                local dn = tonumber(dayK)
                if dn and dn > bestDay then
                    bestDay = dn
                end
            end
        end
        if ageDays == nil and curScanDay ~= nil and bestDay >= 0 then
            ageDays = math.max(0, curScanDay - bestDay)
        end
    end

    -- 2. Auctionator in-memory Database helper
    if type(Auc) == "table" and type(Auc.Database) == "table" then
        local adb = Auc.Database
        if (not price) and type(adb.GetPrice) == "function" then
            local ok, p = pcall(adb.GetPrice, adb, idKey)
            if ok and type(p) == "number" and p > 0 then
                price = p
            end
        end
        if ageDays == nil and type(adb.GetPriceAge) == "function" then
            local ok, d = pcall(adb.GetPriceAge, adb, idKey)
            if ok and type(d) == "number" and d >= 0 then
                ageDays = d
            end
        end
        if type(adb.db) == "table" then
            inspectPriceRec(adb.db[idKey] or adb.db[idNum])
        end
    end

    -- 3. SavedVariables fallback: AUCTIONATOR_PRICE_DATABASE[realm][itemID]
    local rawDB = _G.AUCTIONATOR_PRICE_DATABASE
    if type(rawDB) == "table" and ((not price) or (listedCount == nil) or (ageSeconds == nil and ageDays == nil)) then
        local realmName = (type(GetRealmName) == "function") and GetRealmName() or nil
        local faction = (type(UnitFactionGroup) == "function") and UnitFactionGroup("player") or nil
        local candidateKeys = {}
        if realmName and faction then
            table.insert(candidateKeys, realmName .. " " .. faction)
            table.insert(candidateKeys, realmName .. "_" .. faction)
            table.insert(candidateKeys, realmName .. "-" .. faction)
        end
        if realmName then
            table.insert(candidateKeys, realmName)
        end

        local matchedKey = false
        for _, rk in ipairs(candidateKeys) do
            if type(rawDB[rk]) == "table" then
                local rec = rawDB[rk][idKey] or rawDB[rk][idNum]
                if type(rec) == "table" then
                    inspectPriceRec(rec)
                    matchedKey = true
                end
            end
        end
        if not matchedKey and not price then
            for k, bucket in pairs(rawDB) do
                if k ~= "__dbversion" and type(bucket) == "table" then
                    local rec = bucket[idKey] or bucket[idNum]
                    if type(rec) == "table" then
                        inspectPriceRec(rec)
                        if price then break end
                    end
                end
            end
        end
    end

    -- Derive exact ageSeconds cleanly from item timestamp, realm last-scan timestamp, or Auctionator ageDays
    local realmScanTs = GetAuctionatorRealmScanTimestamp()
    if ageSeconds == nil then
        if ageDays ~= nil then
            if ageDays == 0 then
                if realmScanTs and now > 0 then
                    ageSeconds = math.max(0, now - realmScanTs)
                else
                    ageSeconds = 0
                end
            else
                ageSeconds = ageDays * 86400
            end
        elseif price and realmScanTs and now > 0 then
            ageSeconds = math.max(0, now - realmScanTs)
        end
    end

    return price, listedCount, ageSeconds
end

local function QueryAuctioneerRecord(idNum, itemLink, now)
    local AA = _G.AucAdvanced
    if type(AA) ~= "table" then
        return nil, nil, nil
    end

    local queryRef = (type(itemLink) == "string" and itemLink ~= "") and itemLink or ("item:" .. tostring(idNum))
    local price = nil
    local listedCount = nil

    -- 1. AucAdvanced.API.GetMarketValue(itemLink)
    if type(AA.API) == "table" and type(AA.API.GetMarketValue) == "function" then
        local ok, mv, seen = pcall(AA.API.GetMarketValue, queryRef)
        if ok and type(mv) == "number" and mv > 0 then
            price = math.floor(mv + 0.5)
            if type(seen) == "number" and seen >= 0 then
                listedCount = math.floor(seen + 0.5)
            end
        end
    end

    -- 2. Auc-Stat-Simple fallback
    if (not price) and type(AA.Modules) == "table" and type(AA.Modules.Stat) == "table" then
        local statSimple = AA.Modules.Stat.Simple
        if type(statSimple) == "table" and type(statSimple.GetPrice) == "function" then
            local ok, avg, _, _, _, _, seen = pcall(statSimple.GetPrice, queryRef)
            if ok and type(avg) == "number" and avg > 0 then
                price = math.floor(avg + 0.5)
                if listedCount == nil and type(seen) == "number" and seen >= 0 then
                    listedCount = math.floor(seen + 0.5)
                end
            end
        end
        -- 3. Auc-Stat-Histogram fallback
        local statHist = AA.Modules.Stat.Histogram
        if (not price) and type(statHist) == "table" and type(statHist.GetPrice) == "function" then
            local ok, med, _, _, _, seen = pcall(statHist.GetPrice, queryRef)
            if ok and type(med) == "number" and med > 0 then
                price = math.floor(med + 0.5)
                if listedCount == nil and type(seen) == "number" and seen >= 0 then
                    listedCount = math.floor(seen + 0.5)
                end
            end
        end
    end

    if not price then
        return nil, nil, nil
    end

    local scanTs = GetAuctioneerRealmScanTimestamp()
    local ageSeconds = (scanTs and now > 0) and math.max(0, now - scanTs) or nil
    return price, listedCount, ageSeconds
end

-- Unified read-only Auctionator + Auctioneer lookup with 24-hour (86400s) freshness enforcement (FU-022)
-- Never returns stale (>= maxAgeSec) prices in .price; sets .isStale = true and .status = "STALE" instead.
function C.GetAuctionHouseItemData(itemID, itemLink, maxAgeSec)
    local limit = tonumber(maxAgeSec) or C.AH_SCAN_MAX_AGE_SECONDS
    local idNum = tonumber(itemID)
    if (not idNum or idNum <= 0) and type(itemLink) == "string" then
        idNum = C.ExtractItemID(itemLink)
    end
    if not idNum or idNum <= 0 then
        return {
            price = nil,
            rawPrice = nil,
            listedCount = nil,
            ageSeconds = nil,
            isFresh = false,
            isStale = false,
            source = nil,
            status = "NO_DATA",
        }
    end

    local now = SafeUnixNow()
    local aucPrice, aucListed, aucAge = nil, nil, nil
    if C.IsAuctionatorAvailable() then
        aucPrice, aucListed, aucAge = QueryAuctionatorRecord(idNum, itemLink, now)
    end

    local aeerPrice, aeerListed, aeerAge = nil, nil, nil
    if C.IsAuctioneerAvailable() then
        aeerPrice, aeerListed, aeerAge = QueryAuctioneerRecord(idNum, itemLink, now)
    end

    local aucFresh = (type(aucPrice) == "number" and aucPrice > 0 and type(aucAge) == "number" and aucAge < limit)
    local aeerFresh = (type(aeerPrice) == "number" and aeerPrice > 0 and type(aeerAge) == "number" and aeerAge < limit)

    -- Prefer freshest valid (< 24h) source across Auctionator and Auctioneer
    if aucFresh and aeerFresh then
        if aeerAge < aucAge then
            return {
                price = aeerPrice, rawPrice = aeerPrice, listedCount = aeerListed,
                ageSeconds = aeerAge, isFresh = true, isStale = false,
                source = "Auctioneer", status = "FRESH",
            }
        end
        return {
            price = aucPrice, rawPrice = aucPrice, listedCount = aucListed,
            ageSeconds = aucAge, isFresh = true, isStale = false,
            source = "Auctionator", status = "FRESH",
        }
    elseif aucFresh then
        return {
            price = aucPrice, rawPrice = aucPrice, listedCount = aucListed,
            ageSeconds = aucAge, isFresh = true, isStale = false,
            source = "Auctionator", status = "FRESH",
        }
    elseif aeerFresh then
        return {
            price = aeerPrice, rawPrice = aeerPrice, listedCount = aeerListed,
            ageSeconds = aeerAge, isFresh = true, isStale = false,
            source = "Auctioneer", status = "FRESH",
        }
    end

    -- Price exists in local DB, but timestamp is missing or >= 24 hours old -> strictly mark STALE and suppress price
    if (type(aucPrice) == "number" and aucPrice > 0) or (type(aeerPrice) == "number" and aeerPrice > 0) then
        local staleSrc = (type(aucPrice) == "number" and aucPrice > 0) and "Auctionator" or "Auctioneer"
        local staleAge = (staleSrc == "Auctionator") and aucAge or aeerAge
        return {
            price = nil,
            rawPrice = nil,
            listedCount = nil,
            ageSeconds = staleAge,
            isFresh = false,
            isStale = true,
            source = staleSrc,
            status = "STALE",
        }
    end

    return {
        price = nil,
        rawPrice = nil,
        listedCount = nil,
        ageSeconds = nil,
        isFresh = false,
        isStale = false,
        source = nil,
        status = "NO_DATA",
    }
end

-- Read-only local Auctionator/Auctioneer price lookup (backwards-compatible wrapper for FU-019 / FU-022)
-- Returns: (priceCopper or nil, listedCount or nil, hasFreshScan boolean, ageSeconds or nil, isStale boolean, source or nil)
function C.GetAuctionatorItemPrice(itemID, itemLink, maxAgeSec)
    local d = C.GetAuctionHouseItemData(itemID, itemLink, maxAgeSec)
    if type(d) == "table" and d.isFresh and type(d.price) == "number" and d.price > 0 then
        return d.price, d.listedCount, true, d.ageSeconds, false, d.source
    end
    return nil, nil, false, (type(d) == "table" and d.ageSeconds or nil), (type(d) == "table" and d.isStale or false), (type(d) == "table" and d.source or nil)
end


local function ClassifyAltoBagType(link, bagObj)
    if type(bagObj) == "table" and bagObj.bagtype ~= nil then
        local bt = tonumber(bagObj.bagtype) or 0
        if bt == 0 then return "regular" end
        if bt == 1 or bt == 2 then return "quiver" end
        if bt == 4 then return "soul" end
        if bt == 8 then return "leather" end
        if bt == 16 then return "inscription" end
        if bt == 32 then return "herb" end
        if bt == 64 then return "enchanting" end
        if bt == 128 then return "engineering" end
        if bt == 512 then return "gem" end
        if bt == 1024 then return "mining" end
        if bt == 2048 then return "reagent" end
    end
    if link and type(link) == "string" then
        local containerClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
        local quiverClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11
        local _, _, _, _, _, classID, subClassID = C.GetItemInfoInstant(link)
        if classID == quiverClassID then return "quiver" end
        if classID == containerClassID and subClassID ~= nil then
            if subClassID == 0 then return "regular" end
            if subClassID == 1 then return "soul" end
            if subClassID == 2 then return "herb" end
            if subClassID == 3 then return "enchanting" end
            if subClassID == 4 then return "engineering" end
            if subClassID == 5 then return "gem" end
            if subClassID == 6 then return "mining" end
            if subClassID == 7 then return "leather" end
            if subClassID == 8 then return "inscription" end
            if subClassID == 11 then return "reagent" end
            return "regular"
        end
        local low = string.lower(link)
        if string.find(low, "quiver") or string.find(low, "ammo") or string.find(low, "bandolier") then return "quiver" end
        if string.find(low, "reagent") then return "reagent" end
        if string.find(low, "herb") then return "herb" end
        if string.find(low, "enchant") then return "enchanting" end
        if string.find(low, "engineer") then return "engineering" end
        if string.find(low, "gem") then return "gem" end
        if string.find(low, "mining") then return "mining" end
        if string.find(low, "leatherwork") or string.find(low, "trapper") or string.find(low, "many hides") then return "leather" end
        if string.find(low, "inscription") then return "inscription" end
        if string.find(low, "soul") then return "soul" end
    end
    return "regular"
end

function C.GetAltoholicEquippedBags(charKey)
    local DS = _G.DataStore
    if not DS or not charKey then return nil, 0, 0 end

    local equipped = {}
    local foundAnyData = false
    local totalAll = 0
    local totalRegular = 0

    for bagID = 1, 5 do
        local slots = nil
        local link = nil
        local bagObj = nil

        if DS.GetContainer then
            local okB, b = pcall(DS.GetContainer, DS, charKey, "Bag" .. bagID)
            if okB and type(b) == "table" then
                bagObj = b
                slots = tonumber(b.size) or tonumber(b.Size)
                link = b.link or b.Link
            end
        end
        if slots == nil and DS.GetContainerSize then
            local okS, s = pcall(DS.GetContainerSize, DS, charKey, bagID)
            if okS and type(s) == "number" then
                slots = s
            end
        end

        if slots ~= nil then
            foundAnyData = true
            local bType = "empty"
            if slots > 0 then
                bType = (bagID == 5) and "reagent" or ClassifyAltoBagType(link, bagObj)
            end
            if bagID <= 4 or slots > 0 then
                equipped[bagID] = { slots = slots, bagType = bType }
                totalAll = totalAll + slots
                if bType ~= "quiver" and bagID <= 4 then
                    totalRegular = totalRegular + slots
                end
            end
        elseif bagID <= 4 then
            equipped[bagID] = { slots = 0, bagType = "empty" }
        end
    end

    if not foundAnyData then
        return nil, 0, 0
    end
    return equipped, totalAll, totalRegular
end

function C.GetAltoholicCharacters(targetRealm, targetFaction)
    local results = {}
    local DS = _G.DataStore
    if not DS then return results end

    local realm = targetRealm or C.SafeStr(GetRealmName())
    local faction = targetFaction or C.SafeStr(UnitFactionGroup("player"))
    if not realm then return results end

    local okChars, chars = pcall(function()
        if DS.GetCharacters then
            return DS:GetCharacters(realm)
        end
        return nil
    end)

    if okChars and type(chars) == "table" then
        for charName, charKey in pairs(chars) do
            local cleanName = C.StripLocalRealm(charName)
            if cleanName then
                local charFaction = nil
                if DS.GetCharacterFaction then
                    local okF, f = pcall(DS.GetCharacterFaction, DS, charKey)
                    if okF then charFaction = f end
                end

                if (not charFaction) or (not faction) or (string.lower(tostring(charFaction)) == string.lower(tostring(faction))) then
                    local level = 0
                    if DS.GetCharacterLevel then
                        local okL, lv = pcall(DS.GetCharacterLevel, DS, charKey)
                        if okL and type(lv) == "number" then level = lv end
                    end

                    local classFile = "UNKNOWN"
                    if DS.GetCharacterClass then
                        local okC, locClass, engClass = pcall(DS.GetCharacterClass, DS, charKey)
                        if okC then classFile = engClass or locClass or "UNKNOWN" end
                    end

                    local copper = nil
                    if DS.GetMoney then
                        local okM, m = pcall(DS.GetMoney, DS, charKey)
                        if okM and type(m) == "number" then copper = m end
                    end

                    local profs = {}
                    local subProfs = {}
                    if DS.GetProfession1 then
                        local okP1, rank1, _, name1 = pcall(DS.GetProfession1, DS, charKey)
                        if okP1 and name1 and type(name1) == "string" and name1 ~= "" then
                            local canon1 = MatchCanonicalProf(name1, KNOWN_PRIMARY_PROFS) or name1
                            profs[canon1] = math.max(tonumber(profs[canon1]) or 0, tonumber(rank1) or 1)
                        end
                    end
                    if DS.GetProfession2 then
                        local okP2, rank2, _, name2 = pcall(DS.GetProfession2, DS, charKey)
                        if okP2 and name2 and type(name2) == "string" and name2 ~= "" then
                            local canon2 = MatchCanonicalProf(name2, KNOWN_PRIMARY_PROFS) or name2
                            profs[canon2] = math.max(tonumber(profs[canon2]) or 0, tonumber(rank2) or 1)
                        end
                    end
                    if DS.GetFirstAid then
                        local okFA, rankFA = pcall(DS.GetFirstAid, DS, charKey)
                        if okFA and tonumber(rankFA) and tonumber(rankFA) > 0 then
                            subProfs["First Aid"] = tonumber(rankFA)
                        end
                    end
                    if DS.GetCooking then
                        local okCK, rankCK = pcall(DS.GetCooking, DS, charKey)
                        if okCK and tonumber(rankCK) and tonumber(rankCK) > 0 then
                            subProfs["Cooking"] = tonumber(rankCK)
                        end
                    end
                    if DS.GetFishing then
                        local okFS, rankFS = pcall(DS.GetFishing, DS, charKey)
                        if okFS and tonumber(rankFS) and tonumber(rankFS) > 0 then
                            subProfs["Fishing"] = tonumber(rankFS)
                        end
                    end
                    if DS.GetProfessions then
                        local okP, pTbl = pcall(DS.GetProfessions, DS, charKey)
                        if okP and type(pTbl) == "table" then
                            for pName, pData in pairs(pTbl) do
                                if type(pName) == "string" and pName ~= "" then
                                    local r = (type(pData) == "table" and (pData.Rank or pData.rank)) or tonumber(pData) or 1
                                    local subCanon = MatchCanonicalProf(pName, KNOWN_SUB_PROFS)
                                    if subCanon then
                                        subProfs[subCanon] = math.max(tonumber(subProfs[subCanon]) or 0, tonumber(r) or 1)
                                    elseif next(profs) == nil or not profs[pName] then
                                        local primCanon = MatchCanonicalProf(pName, KNOWN_PRIMARY_PROFS)
                                        if primCanon then
                                            profs[primCanon] = tonumber(r) or 1
                                        elseif next(profs) == nil then
                                            profs[pName] = tonumber(r) or 1
                                        end
                                    end
                                end
                            end
                        end
                    end

                    local playedTime = nil
                    if DS.GetPlayTime then
                        local okPT, pt = pcall(DS.GetPlayTime, DS, charKey)
                        if okPT and type(pt) == "number" then playedTime = pt end
                    end

                    local eqBags, totBags, regBags = C.GetAltoholicEquippedBags(charKey)

                    table.insert(results, {
                        name = cleanName,
                        level = level,
                        class = classFile,
                        faction = charFaction or faction,
                        copper = copper,
                        playedTime = playedTime,
                        equippedBags = eqBags,
                        totalBagSlots = totBags,
                        regularBagSlots = regBags,
                        professions = profs,
                        subProfessions = subProfs,
                    })
                end
            end
        end
    end

    return results
end

-- Pre-indexed DataStore character key resolution (O(1) per realm/char)
local function ResolveDataStoreCharKey(DS, realm, charName)
    if type(DS) ~= "table" or not realm or type(DS.GetCharacters) ~= "function" then return nil end
    local now = SafeNowPerf()
    if (now - _dsCharKeyStamp) > 30.0 then
        _dsCharKeyCache = {}
        _dsCharKeyStamp = now
    end
    local wantKey = C.CanonicalCharKey(charName)
    if not wantKey then return nil end
    local rMap = _dsCharKeyCache[realm]
    if not rMap then
        rMap = {}
        local okChars, chars = pcall(DS.GetCharacters, DS, realm)
        if okChars and type(chars) == "table" then
            for cName, cKey in pairs(chars) do
                local clean = C.StripLocalRealm(cName)
                local ck = clean and C.CanonicalCharKey(clean) or nil
                if ck then rMap[ck] = cKey end
            end
        end
        _dsCharKeyCache[realm] = rMap
    end
    if rMap[wantKey] then return rMap[wantKey] end
    if C.IsCurrentPlayer and C.IsCurrentPlayer(charName) and C.GetRawPlayerName then
        local rawSelfKey = C.CanonicalCharKey(C.GetRawPlayerName())
        if rawSelfKey and rMap[rawSelfKey] then return rMap[rawSelfKey] end
    end
    return nil
end

-- Build flat O(1) hash index for a character's DataStore_Crafts learned recipes (TTL 20s)
local function GetDataStoreRecipeIndex(DS, charKey)
    local now = SafeNowPerf()
    local cached = _dsRecipeIndexCache[charKey]
    if cached and (now - cached.stamp) < 20.0 then
        return cached
    end
    local idx = {
        stamp = now,
        bySpell = {},
        byName = {},
        profHasData = {},
        profObjects = {},
        hasAny = false,
    }
    local function recordEntry(spellID, rawName)
        local sid = tonumber(spellID)
        if sid and sid > 0 then
            idx.bySpell[sid] = true
        end
        local sName = (type(rawName) == "string" and rawName ~= "") and rawName or nil
        if sName then
            local low = string.lower(C.Trim(sName))
            if low ~= "" then
                idx.byName[low] = true
                local stripped = string.gsub(low, "^[a-z]+:%s*", "")
                if stripped ~= "" then idx.byName[stripped] = true end
            end
        end
    end

    local function indexProfObj(pName, pObj)
        if type(pObj) ~= "table" then return end
        local lowP = (type(pName) == "string" and pName ~= "") and string.lower(C.Trim(pName)) or nil
        if lowP then idx.profObjects[lowP] = pObj end
        local foundInProf = false

        if type(DS.GetNumCraftLines) == "function" and type(DS.GetCraftLineInfo) == "function" then
            local okN, num = pcall(DS.GetNumCraftLines, DS, pObj)
            if okN and type(num) == "number" and num > 0 then
                foundInProf = true
                for i = 1, num do
                    local okL, isHeader, _, craftSpellID = pcall(DS.GetCraftLineInfo, DS, pObj, i)
                    if okL and not isHeader and craftSpellID then
                        recordEntry(craftSpellID, nil)
                    end
                end
            end
        end

        if type(DS.IterateRecipes) == "function" then
            local iterCount = 0
            local okIt = pcall(DS.IterateRecipes, DS, pObj, 0, 0, function(recipeID, rName)
                iterCount = iterCount + 1
                recordEntry(recipeID, rName)
            end)
            if okIt and iterCount > 0 then
                foundInProf = true
            end
        end

        for _, subKey in ipairs({ "Crafts", "Recipes", "Learned", "crafts", "recipes" }) do
            local tbl = pObj[subKey]
            if type(tbl) == "table" and next(tbl) ~= nil then
                foundInProf = true
                for k, v in pairs(tbl) do
                    local nk = tonumber(k)
                    if nk and nk > 0 then idx.bySpell[nk] = true end
                    local nv = tonumber(v)
                    if nv and nv > 0 then idx.bySpell[nv] = true end
                    if type(v) == "string" then
                        local sid = tonumber(string.match(v, "(%d+)"))
                        recordEntry(sid, v)
                    elseif type(v) == "table" then
                        recordEntry(v.spellID or v.recipeID or v.id, v.name or v.recipeName)
                    end
                end
            end
        end

        if foundInProf then
            idx.hasAny = true
            if lowP then idx.profHasData[lowP] = true end
        end
    end

    if type(DS.GetProfessions) == "function" then
        local okP, profs = pcall(DS.GetProfessions, DS, charKey)
        if okP and type(profs) == "table" then
            for pName, pObj in pairs(profs) do
                indexProfObj(pName, pObj)
            end
        end
    end
    _dsRecipeIndexCache[charKey] = idx
    return idx
end

-- Nil-safe Altoholic / DataStore_Crafts recipe-known query for cross-character recipe routing & matrix accuracy.
-- Returns: (isKnownBoolOrNil, hasVerifiedDataBool)
function C.IsAltoholicRecipeKnown(charName, recipeName, targetRealm, spellID, profNameOpt)
    if not charName or (not recipeName and not spellID) then return nil, false end
    if recipeName and C.IsSecret(recipeName) then recipeName = nil end
    local DS = _G.DataStore
    if type(DS) ~= "table" then return nil, false end
    local realm = targetRealm or C.SafeStr(GetRealmName and GetRealmName() or nil)
    local charKey = ResolveDataStoreCharKey(DS, realm, charName)
    if not charKey then return nil, false end

    local idx = GetDataStoreRecipeIndex(DS, charKey)
    local wantSpell = tonumber(spellID)
    local cleanRec = recipeName and string.lower(C.Trim(tostring(recipeName))) or nil
    local strippedRec = cleanRec and string.gsub(cleanRec, "^[a-z]+:%s*", "") or nil
    local wantProfLow = (type(profNameOpt) == "string" and profNameOpt ~= "") and string.lower(C.Trim(profNameOpt)) or nil

    -- 1. O(1) pre-indexed spellID & normalized name match
    if wantSpell and idx.bySpell[wantSpell] then
        return true, true
    end
    if cleanRec and (idx.byName[cleanRec] or (strippedRec and idx.byName[strippedRec])) then
        return true, true
    end

    -- 2. Direct DataStore_Crafts IsCraftKnown O(1) check if available (only on matching profession or all profObjects)
    if wantSpell and type(DS.IsCraftKnown) == "function" then
        if wantProfLow and idx.profObjects[wantProfLow] then
            local okIK, isKnown = pcall(DS.IsCraftKnown, DS, idx.profObjects[wantProfLow], wantSpell)
            if okIK and isKnown == true then
                idx.bySpell[wantSpell] = true
                return true, true
            end
        else
            for _, pObj in pairs(idx.profObjects) do
                local okIK, isKnown = pcall(DS.IsCraftKnown, DS, pObj, wantSpell)
                if okIK and isKnown == true then
                    idx.bySpell[wantSpell] = true
                    return true, true
                end
            end
        end
    end

    -- 3. Determine whether verified craft data exists for the requested profession
    local hasCraftData = false
    if not wantProfLow then
        hasCraftData = idx.hasAny
    elseif idx.profHasData[wantProfLow] then
        hasCraftData = true
    else
        for lowP in pairs(idx.profHasData) do
            if string.find(lowP, wantProfLow, 1, true) ~= nil then
                hasCraftData = true
                break
            end
        end
    end
    if hasCraftData then
        return false, true
    end
    return nil, false
end

-- Build flat O(1) hash index for a character's Mastercraft known recipes (TTL 20s)
local function GetMastercraftRecipeIndex(charName)
    local wantKey = charName and C.CanonicalCharKey(charName) or nil
    if not wantKey then return nil end
    local now = SafeNowPerf()
    local cached = _mcRecipeIndexCache[wantKey]
    if cached and (now - cached.stamp) < 20.0 then
        return cached
    end
    local MC = _G.Mastercraft or _G.MasterCraft
    local db = _G.MastercraftDB or _G.MasterCraftDB
    local idx = {
        stamp = now,
        bySpell = {},
        byItem = {},
        byName = {},
        hasAny = false,
    }
    local function indexTable(tbl, requireExplicitKnownFlag)
        if type(tbl) ~= "table" then return end
        for k, entry in pairs(tbl) do
            idx.hasAny = true
            local nk = tonumber(k)
            if not requireExplicitKnownFlag and nk and nk > 0 then
                if entry == true or (type(entry) == "table" and entry.known ~= false and entry.learned ~= false) then
                    idx.bySpell[nk] = true
                end
            end
            if type(entry) == "table" then
                local isKnownEntry = (not requireExplicitKnownFlag)
                    and (entry.known ~= false and entry.learned ~= false and entry.isKnown ~= false)
                    or (entry.known == true or entry.learned == true or entry.isKnown == true)
                if isKnownEntry then
                    local eSpell = tonumber(entry.spellID or entry.recipeID or entry.id)
                    local eItem = tonumber(entry.recipeItemID or entry.itemID)
                    if eSpell and eSpell > 0 then idx.bySpell[eSpell] = true end
                    if eItem and eItem > 0 then idx.byItem[eItem] = true end
                    local rName = entry.name or entry.recipeName
                    if type(rName) == "string" and rName ~= "" then
                        local low = string.lower(C.Trim(rName))
                        if low ~= "" then
                            idx.byName[low] = true
                            local stripped = string.gsub(low, "^[a-z]+:%s*", "")
                            if stripped ~= "" then idx.byName[stripped] = true end
                        end
                    end
                end
            elseif not requireExplicitKnownFlag and type(entry) == "string" and entry ~= "" then
                local low = string.lower(C.Trim(entry))
                if low ~= "" then
                    idx.byName[low] = true
                    local stripped = string.gsub(low, "^[a-z]+:%s*", "")
                    if stripped ~= "" then idx.byName[stripped] = true end
                end
            end
        end
    end

    if type(db) == "table" and type(db.char) == "table" then
        for ck, cdata in pairs(db.char) do
            if type(ck) == "string" and C.CanonicalCharKey(ck) == wantKey and type(cdata) == "table" then
                indexTable(cdata.learnedRecipes, false)
                indexTable(cdata.knownRecipes, false)
                indexTable(cdata.recipes, true)
                indexTable(cdata.crafts, true)
            end
        end
    end
    if C.IsCurrentPlayer and C.IsCurrentPlayer(charName) and type(MC) == "table" then
        indexTable(MC.learnedRecipes, false)
        indexTable(MC.knownRecipes, false)
        indexTable(MC.recipes, true)
    end
    _mcRecipeIndexCache[wantKey] = idx
    return idx
end

-- Nil-safe Mastercraft recipe-known query (checks verified spellID / itemID / name across pre-indexed Mastercraft cache).
-- Returns: (isKnownBoolOrNil, hasVerifiedDataBool)
function C.IsMastercraftRecipeKnown(charName, spellID, itemID, recipeName)
    local MC = _G.Mastercraft or _G.MasterCraft
    local db = _G.MastercraftDB or _G.MasterCraftDB
    if type(MC) ~= "table" and type(db) ~= "table" then return nil, false end

    local wantSpell = tonumber(spellID)
    local wantItem = tonumber(itemID)
    local cleanRec = (recipeName and not C.IsSecret(recipeName)) and string.lower(C.Trim(tostring(recipeName))) or nil
    local strippedRec = cleanRec and string.gsub(cleanRec, "^[a-z]+:%s*", "") or nil

    -- Only pass verified spellID to MC:IsRecipeKnown (never pass itemID which can collide with spellIDs)
    if type(MC) == "table" and type(MC.IsRecipeKnown) == "function" and wantSpell and wantSpell > 0 then
        local okK, res = pcall(MC.IsRecipeKnown, MC, wantSpell, charName)
        if okK and type(res) == "boolean" then
            return res, true
        end
    end

    local idx = GetMastercraftRecipeIndex(charName)
    if not idx then return nil, false end
    if wantSpell and idx.bySpell[wantSpell] then return true, true end
    if wantItem and idx.byItem[wantItem] then return true, true end
    if cleanRec and (idx.byName[cleanRec] or (strippedRec and idx.byName[strippedRec])) then
        return true, true
    end
    if idx.hasAny then
        return false, true
    end
    return nil, false
end

-- Pre-indexed live bag snapshot for active character (eliminates 50,000+ container API calls per matrix open!)
function C.GetLiveBagIndex()
    local now = SafeNowPerf()
    if _liveBagIndexCache and (now - _liveBagIndexStamp) < 1.5 then
        return _liveBagIndexCache
    end
    local byID = {}
    local byName = {}
    if C.GetMaxBagIndex and C.GetContainerNumSlots then
        local maxBags = C.GetMaxBagIndex()
        for bag = 0, maxBags do
            local slots = C.GetContainerNumSlots(bag)
            for slot = 1, slots do
                local _, count, _, _, link, slotItemID = C.GetContainerItemDetails(bag, slot)
                if not link then link = C.GetContainerItemLink(bag, slot) end
                if link or slotItemID then
                    local cnt = tonumber(count) or 1
                    local sid = tonumber(slotItemID) or (link and C.ExtractItemID(link))
                    if sid and sid > 0 then
                        byID[sid] = (byID[sid] or 0) + cnt
                    end
                    local sName = link and C.ExtractItemName(link)
                    if type(sName) == "string" and sName ~= "" then
                        local low = string.lower(C.Trim(sName))
                        if low ~= "" then
                            byName[low] = (byName[low] or 0) + cnt
                        end
                    end
                end
            end
        end
    end
    _liveBagIndexCache = { byID = byID, byName = byName }
    _liveBagIndexStamp = now
    return _liveBagIndexCache
end

-- Nil-safe Bag & Bank ownership check for an itemID / recipe name across live WoW APIs,
-- SavedVariables (ownedRecipesByChar), Altoholic/DataStore_Containers, and optional Mastercraft data.
-- Returns: (inBagsCount, inBankCount, locationLabel)
function C.GetOwnedItemLocation(charName, itemID, recipeName, targetRealm)
    local numID = tonumber(itemID)
    local cleanName = (recipeName and not C.IsSecret(recipeName)) and string.lower(C.Trim(tostring(recipeName))) or nil
    if not numID and not cleanName then return 0, 0, nil end

    local targetName = charName or (C.GetPlayerName and C.GetPlayerName()) or "Player"
    local isSelf = C.IsCurrentPlayer and C.IsCurrentPlayer(targetName) or false
    local inBags, inBank = 0, 0

    -- 1. Live WoW API counts for the active logged-in character (exact bag + bank even away from bank!)
    if isSelf and numID and numID > 0 then
        local bagCnt, totalCnt = nil, nil
        if C_Item and type(C_Item.GetItemCount) == "function" then
            local okB, bc = pcall(C_Item.GetItemCount, numID, false)
            local okT, tc = pcall(C_Item.GetItemCount, numID, true)
            if okB and type(bc) == "number" then bagCnt = bc end
            if okT and type(tc) == "number" then totalCnt = tc end
        elseif type(GetItemCount) == "function" then
            local okB, bc = pcall(GetItemCount, numID, false)
            local okT, tc = pcall(GetItemCount, numID, true)
            if okB and type(bc) == "number" then bagCnt = bc end
            if okT and type(tc) == "number" then totalCnt = tc end
        end
        if bagCnt and bagCnt > inBags then inBags = bagCnt end
        if totalCnt and bagCnt and (totalCnt - bagCnt) > inBank then
            inBank = totalCnt - bagCnt
        end
    end

    -- 2. Pre-indexed O(1) live bag lookup for active character (replaces per-recipe 100-slot container loop!)
    if isSelf and inBags == 0 then
        local bagIdx = C.GetLiveBagIndex()
        if numID and bagIdx.byID[numID] and bagIdx.byID[numID] > 0 then
            inBags = bagIdx.byID[numID]
        elseif cleanName and bagIdx.byName[cleanName] and bagIdx.byName[cleanName] > 0 then
            inBags = bagIdx.byName[cleanName]
        end
    end

    -- 3. SavedVariables per-character snapshot (persisted on BAG_UPDATE_DELAYED / BANKFRAME_OPENED)
    local cKey = C.CanonicalCharKey and C.CanonicalCharKey(targetName) or nil
    if cKey and type(WOWEngineDB) == "table" and type(WOWEngineDB.ownedRecipesByChar) == "table" then
        local charOwned = WOWEngineDB.ownedRecipesByChar[cKey]
        if type(charOwned) == "table" then
            local rec = (numID and charOwned["item:" .. tostring(numID)])
                or (cleanName and charOwned[cleanName]) or nil
            if type(rec) == "table" then
                if not isSelf then
                    inBags = math.max(inBags, tonumber(rec.bags) or 0)
                end
                inBank = math.max(inBank, tonumber(rec.bank) or 0)
            end
        end
    end

    -- 4. Optional Altoholic / DataStore_Containers bridge (offline alts & bank — O(1) pre-indexed charKey)
    if numID and numID > 0 and _G.DataStore and type(_G.DataStore) == "table" then
        local DS = _G.DataStore
        local realm = targetRealm or C.SafeStr(GetRealmName and GetRealmName() or nil)
        local charKey = ResolveDataStoreCharKey(DS, realm, targetName)
        if charKey and type(DS.GetContainerItemCount) == "function" then
            local okC, dsBags, dsBank = pcall(DS.GetContainerItemCount, DS, charKey, numID)
            if okC then
                if not isSelf and type(dsBags) == "number" and dsBags > inBags then
                    inBags = dsBags
                end
                if type(dsBank) == "number" and dsBank > inBank then
                    inBank = dsBank
                end
            end
        end
    end

    local loc = nil
    if inBags > 0 and inBank > 0 then
        loc = "Bag & Bank"
    elseif inBags > 0 then
        loc = "Bag"
    elseif inBank > 0 then
        loc = "Bank"
    end
    return inBags, inBank, loc
end

function C.IsMastercraftReserved(itemID)
    if not itemID then return false end
    local MC = _G.Mastercraft or _G.MasterCraft
    if MC then
        if type(MC.IsReagentReserved) == "function" then
            local ok, res = pcall(MC.IsReagentReserved, MC, itemID)
            if ok and res then return true end
        end
        if type(MC.IsItemInQueue) == "function" then
            local ok, res = pcall(MC.IsItemInQueue, MC, itemID)
            if ok and res then return true end
        end
        if type(MC.reservedReagents) == "table" and MC.reservedReagents[itemID] then
            return true
        end
        if type(MC.shoppingList) == "table" and MC.shoppingList[itemID] then
            return true
        end
    end

    local db = _G.MastercraftDB or _G.MasterCraftDB
    if type(db) == "table" then
        if type(db.reservedReagents) == "table" and db.reservedReagents[itemID] then
            return true
        end
        if type(db.shoppingList) == "table" and db.shoppingList[itemID] then
            return true
        end
        if type(db.queue) == "table" then
            for _, entry in pairs(db.queue) do
                if type(entry) == "table" then
                    if entry.itemID == itemID then return true end
                    if type(entry.reagents) == "table" and entry.reagents[itemID] then
                        return true
                    end
                end
            end
        end
    end

    return false
end

local function RecipeUsesReagent(recipe, targetItemID)
    if type(recipe) ~= "table" or not targetItemID then return false end
    local numID = tonumber(targetItemID)
    local lists = { recipe.reagents, recipe.materials, recipe.ingredients }
    for _, tbl in ipairs(lists) do
        if type(tbl) == "table" then
            if tbl[numID] or tbl[tostring(numID)] then
                return true
            end
            for k, v in pairs(tbl) do
                if tonumber(k) == numID then return true end
                if type(v) == "table" then
                    if tonumber(v.itemID or v.id or v.reagentID) == numID then
                        return true
                    end
                elseif tonumber(v) == numID and type(k) == "number" then
                    return true
                end
            end
        end
    end
    return false
end

local function CollectMastercraftRecipes(charName)
    local recipes = {}
    local MC = _G.Mastercraft or _G.MasterCraft
    local db = _G.MastercraftDB or _G.MasterCraftDB
    local charKey = charName and C.CanonicalCharKey(charName) or nil

    local function ingestRecipeTable(tbl)
        if type(tbl) ~= "table" then return end
        for k, entry in pairs(tbl) do
            if type(entry) == "table" then
                local profit = tonumber(entry.profit or entry.expectedProfit or entry.netProfit or entry.profitCopper)
                if profit ~= nil or entry.reagents or entry.materials or entry.difficulty or entry.color then
                    table.insert(recipes, {
                        name = entry.name or entry.recipeName or tostring(k),
                        profit = profit or 0,
                        difficulty = entry.difficulty or entry.color or entry.skillType,
                        reagents = entry.reagents or entry.materials or entry.ingredients,
                    })
                end
            end
        end
    end

    if MC then
        if type(MC.GetTopProfitRecipes) == "function" then
            local ok, list = pcall(MC.GetTopProfitRecipes, MC, charName, 3)
            if ok and type(list) == "table" then ingestRecipeTable(list) end
        elseif type(MC.GetProfitableRecipes) == "function" then
            local ok, list = pcall(MC.GetProfitableRecipes, MC, charName)
            if ok and type(list) == "table" then ingestRecipeTable(list) end
        end
        if #recipes == 0 then
            ingestRecipeTable(MC.recipes or MC.recipeCache or MC.profitTable)
        end
    end

    if #recipes == 0 and type(db) == "table" then
        if type(db.char) == "table" and charKey then
            for ck, cdata in pairs(db.char) do
                if type(ck) == "string" and C.CanonicalCharKey(ck) == charKey and type(cdata) == "table" then
                    ingestRecipeTable(cdata.recipes or cdata.profitTable or cdata.crafts)
                end
            end
        end
        if #recipes == 0 then
            ingestRecipeTable(db.recipes or db.profitTable or db.crafts)
        end
    end

    return recipes
end

-- Returns (isTop3Profit, recipeName, profitRank) when Mastercraft ranks a recipe using itemID in Top 3 for profit
function C.GetMastercraftTopProfitReagentInfo(itemID, charName)
    if not itemID then return false, nil, nil end
    local numID = tonumber(itemID)
    local MC = _G.Mastercraft or _G.MasterCraft
    local db = _G.MastercraftDB or _G.MasterCraftDB

    if MC and type(MC.IsTopProfitReagent) == "function" then
        local ok, res, rName, rank = pcall(MC.IsTopProfitReagent, MC, numID, charName, 3)
        if ok and res then
            return true, rName, tonumber(rank) or 1
        end
    end

    if MC and type(MC.topProfitReagents) == "table" and MC.topProfitReagents[numID] then
        local info = MC.topProfitReagents[numID]
        if type(info) == "table" then
            return true, info.recipeName or info.name, tonumber(info.rank) or 1
        end
        return true, nil, 1
    end
    if type(db) == "table" and type(db.topProfitReagents) == "table" and db.topProfitReagents[numID] then
        local info = db.topProfitReagents[numID]
        if type(info) == "table" then
            return true, info.recipeName or info.name, tonumber(info.rank) or 1
        end
        return true, nil, 1
    end

    local recipes = CollectMastercraftRecipes(charName)
    if #recipes == 0 then return false, nil, nil end

    table.sort(recipes, function(a, b)
        return (tonumber(a.profit) or 0) > (tonumber(b.profit) or 0)
    end)

    local limit = math.min(3, #recipes)
    for rank = 1, limit do
        local r = recipes[rank]
        if r and (tonumber(r.profit) or 0) > 0 and RecipeUsesReagent(r, numID) then
            return true, r.name, rank
        end
    end
    return false, nil, nil
end

-- Checks Mastercraft cached recipe difficulty for itemID on charName.
-- Returns: true (all matching recipes are grey/trivial), false (at least one gives skill-ups), or nil (no data)
function C.IsMastercraftReagentGrey(itemID, charName)
    if not itemID then return nil end
    local numID = tonumber(itemID)
    local recipes = CollectMastercraftRecipes(charName)
    if #recipes == 0 then return nil end

    local sawMatch = false
    for _, r in ipairs(recipes) do
        if RecipeUsesReagent(r, numID) then
            sawMatch = true
            local diff = string.lower(tostring(r.difficulty or ""))
            if diff ~= "" and diff ~= "trivial" and diff ~= "grey" and diff ~= "gray" and diff ~= "0" then
                return false
            end
        end
    end
    if sawMatch then
        return true
    end
    return nil
end


-- Extract clean plain item name from a WoW hyperlink, bracketed text, or plain string
function C.ExtractItemName(raw)
    if not raw or C.IsSecret(raw) then return nil end
    local s = tostring(raw)
    -- If it is a WoW hyperlink |c...|Hitem:...|h[Cerulean Dye]|h|r, grab the bracketed name
    local bracketed = string.match(s, "%[(.-)%]")
    if bracketed and bracketed ~= "" then
        s = bracketed
    end
    -- Strip any remaining WoW color/escape codes
    s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    s = string.gsub(s, "|H.-|h", "")
    s = string.gsub(s, "|h", "")
    s = C.Trim(s)
    if s == "" then return nil end
    return s
end

function C.ExtractItemID(link)
    if not link or C.IsSecret(link) then return nil end
    return tonumber(string.match(tostring(link), "item:(%d+)"))
end


-- Return highest equipped bag index (includes Reagent Bag = 5 on WoW Forever 1.60.1 / Mainline 12.x)
function C.GetMaxBagIndex()
    local maxBag = NUM_BAG_SLOTS or 4
    if NUM_TOTAL_EQUIPPED_BAG_SLOTS and NUM_TOTAL_EQUIPPED_BAG_SLOTS > maxBag then
        maxBag = NUM_TOTAL_EQUIPPED_BAG_SLOTS
    end
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag and Enum.BagIndex.ReagentBag > maxBag then
        maxBag = Enum.BagIndex.ReagentBag
    end
    -- Also check if bag 5 has slots even if constants aren't exposed
    if maxBag < 5 and C.GetContainerNumSlots(5) > 0 then
        maxBag = 5
    end
    return maxBag
end


-- Scan current character's learned secondary/sub-professions (Cooking, Fishing, First Aid)
function C.GetPlayerSubProfessions()
    local subs = {}

    if GetProfessions and GetProfessionInfo then
        local okG, _, _, arch, fish, cook, fa = pcall(GetProfessions)
        if okG then
            local slots = { [1] = fish, [2] = cook, [3] = fa, [4] = arch }
            for i = 1, 4 do
                local idx = slots[i]
                if idx then
                    local ok, name, _, rank = pcall(GetProfessionInfo, idx)
                    if ok and name and not C.IsSecret(name) then
                        local canon = MatchCanonicalProf(name, KNOWN_SUB_PROFS)
                        if canon then
                            subs[canon] = tonumber(rank) or 1
                        end
                    end
                end
            end
        end
    end

    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local ok, skillName, isHeader, _, skillRank = pcall(GetSkillLineInfo, i)
                if ok and not isHeader and skillName and not C.IsSecret(skillName) then
                    local canon = MatchCanonicalProf(skillName, KNOWN_SUB_PROFS)
                    if canon then
                        subs[canon] = tonumber(skillRank) or subs[canon] or 1
                    end
                end
            end
        end
    end

    for subName, spellList in pairs(SUB_PROF_SPELLS) do
        if not subs[subName] and PlayerKnowsAnySpell(spellList) then
            subs[subName] = 1
        end
    end

    return subs
end

-- Scan current character's profession ranks AND trained skill caps (rank, maxRank) across primary & secondary profs.
-- Cached (1.0s TTL, invalidated via C.InvalidateRecipeLookupCaches) so matrix refreshes never re-scan skill lines 500x.
function C.GetPlayerProfessionCaps()
    local now = SafeNowPerf()
    if _profCapsCache and (now - _profCapsStamp) < 1.0 then
        return _profCapsCache
    end
    local caps = {}
    local function recordCap(rawName, rank, maxRank, list)
        local canon = MatchCanonicalProf(rawName, list)
        if not canon then return end
        local r = tonumber(rank) or 1
        local mr = tonumber(maxRank) or 0
        if mr < r then
            if r <= 75 then mr = 75
            elseif r <= 150 then mr = 150
            elseif r <= 225 then mr = 225
            else mr = 300 end
        end
        local cur = caps[canon]
        if not cur or r > cur.rank or mr > cur.maxRank then
            caps[canon] = { rank = math.max(r, cur and cur.rank or 0), maxRank = math.max(mr, cur and cur.maxRank or 0) }
        end
    end

    if GetProfessions and GetProfessionInfo then
        local okG, p1, p2, arch, fish, cook, fa = pcall(GetProfessions)
        if okG then
            for _, idx in ipairs({ p1, p2 }) do
                if idx then
                    local ok, name, _, rank, maxRank = pcall(GetProfessionInfo, idx)
                    if ok and name and not C.IsSecret(name) then
                        recordCap(name, rank, maxRank, KNOWN_PRIMARY_PROFS)
                    end
                end
            end
            for _, idx in ipairs({ fish, cook, fa, arch }) do
                if idx then
                    local ok, name, _, rank, maxRank = pcall(GetProfessionInfo, idx)
                    if ok and name and not C.IsSecret(name) then
                        recordCap(name, rank, maxRank, KNOWN_SUB_PROFS)
                    end
                end
            end
        end
    end

    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local ok, skillName, isHeader, _, skillRank, _, _, skillMaxRank = pcall(GetSkillLineInfo, i)
                if ok and not isHeader and skillName and not C.IsSecret(skillName) then
                    recordCap(skillName, skillRank, skillMaxRank, KNOWN_PRIMARY_PROFS)
                    recordCap(skillName, skillRank, skillMaxRank, KNOWN_SUB_PROFS)
                end
            end
        end
    end

    -- Fallback: ensure any profession detected via spellbook has at least an Apprentice (75) cap recorded
    local allPrim = C.GetPlayerProfessions()
    for pName, r in pairs(allPrim) do
        if not caps[pName] then
            local rn = tonumber(r) or 1
            local mr = (rn >= 225 and 300) or (rn >= 150 and 225) or (rn >= 75 and 150) or 75
            caps[pName] = { rank = rn, maxRank = mr }
        end
    end
    local allSub = C.GetPlayerSubProfessions()
    for sName, r in pairs(allSub) do
        if not caps[sName] then
            local rn = tonumber(r) or 1
            local mr = (rn >= 225 and 300) or (rn >= 150 and 225) or (rn >= 75 and 150) or 75
            caps[sName] = { rank = rn, maxRank = mr }
        end
    end

    _profCapsCache = caps
    _profCapsStamp = now
    return caps
end
