local addonName, NS = ...
NS.BankSorter = {}
local BS = NS.BankSorter
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

BS.isBankOpen = false
BS.ledgerFrame = nil
BS.ledgerFilterRealm = false
BS.ledgerFilterFaction = false
BS.ledgerSortBy = "gold"

local bankFrame = CreateFrame("Frame")
bankFrame:RegisterEvent("BANKFRAME_OPENED")
bankFrame:RegisterEvent("BANKFRAME_CLOSED")
bankFrame:RegisterEvent("PLAYER_LOGIN")
bankFrame:RegisterEvent("PLAYER_LOGOUT")
bankFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(bankFrame.RegisterEvent, bankFrame, "BAG_UPDATE_DELAYED")
pcall(bankFrame.RegisterEvent, bankFrame, "PLAYERBANKSLOTS_CHANGED")

local invScanPending = false
local invScanDeferredCombat = false
local function ScheduleInventorySnapshot(includeBank)
    if includeBank then
        BS._pendingIncludeBank = true
    end
    -- P0 loot-perf: never run full 5-bag SavedVariables dump during combat looting
    if not includeBank and InCombatLockdown and InCombatLockdown() then
        invScanDeferredCombat = true
        return
    end
    if invScanPending then return end
    invScanPending = true
    local delay = (includeBank or BS._pendingIncludeBank or BS.isBankOpen) and 0.25 or 1.50
    local function doScan()
        invScanPending = false
        local doBank = BS._pendingIncludeBank or BS.isBankOpen
        if not doBank and InCombatLockdown and InCombatLockdown() then
            invScanDeferredCombat = true
            return
        end
        BS._pendingIncludeBank = false
        invScanDeferredCombat = false
        pcall(BS.ScanCurrentPlayerInventory, BS, doBank)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, doScan)
    else
        doScan()
    end
end

bankFrame:SetScript("OnEvent", function(self, event)
    if event == "BANKFRAME_OPENED" then
        BS.isBankOpen = true
        ScheduleInventorySnapshot(true)
    elseif event == "BANKFRAME_CLOSED" then
        pcall(BS.ScanCurrentPlayerInventory, BS, true)
        BS.isBankOpen = false
    elseif event == "PLAYER_LOGOUT" then
        pcall(BS.ScanCurrentPlayerInventory, BS, BS.isBankOpen)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if invScanDeferredCombat then
            invScanDeferredCombat = false
            ScheduleInventorySnapshot(false)
        end
    elseif event == "PLAYERBANKSLOTS_CHANGED" then
        if BS.isBankOpen then
            ScheduleInventorySnapshot(true)
        end
    else
        ScheduleInventorySnapshot(false)
    end
end)

local function SafeIsForbiddenFrame(f)
    if type(f) ~= "table" then return true end
    if type(f.IsForbidden) == "function" then
        local ok, forb = pcall(f.IsForbidden, f)
        if ok and forb then return true end
    end
    return false
end

local function SafeIsFrameShown(f)
    if SafeIsForbiddenFrame(f) then return false end
    if type(f.IsShown) == "function" then
        local ok, shown = pcall(f.IsShown, f)
        return ok and shown == true
    end
    return false
end

-- ============================================================
-- FU-041: PER-CHARACTER BAG & BANK INVENTORY SNAPSHOT & AH BANK VALUATION
-- ============================================================
local function EnsureItemInventoryDB()
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.itemInventory) ~= "table" then WOWEngineDB.itemInventory = {} end
    local realm, faction = "Forever", "Horde"
    if NS and type(NS.GetContextKeys) == "function" then
        realm, faction = NS:GetContextKeys()
    end
    if type(WOWEngineDB.itemInventory[realm]) ~= "table" then WOWEngineDB.itemInventory[realm] = {} end
    if type(WOWEngineDB.itemInventory[realm][faction]) ~= "table" then WOWEngineDB.itemInventory[realm][faction] = {} end
    return WOWEngineDB.itemInventory[realm][faction], realm, faction
end

function BS:ScanCurrentPlayerInventory(includeBank)
    local pName = (C and type(C.GetPlayerName) == "function") and C.GetPlayerName() or nil
    if not pName or pName == "" then return end

    local invDB = EnsureItemInventoryDB()
    if type(invDB[pName]) ~= "table" then
        invDB[pName] = { bags = {}, bank = {}, updatedAt = 0 }
    end
    local charInv = invDB[pName]

    -- Scan backpack (0) + bags 1..NUM_BAG_SLOTS (plus optional Reagent Bag slot 5 if present)
    local maxBag = tonumber(NUM_BAG_SLOTS) or 4
    local bagsMap = {}
    local scannedBagIDs = {}
    for b = 0, maxBag do
        table.insert(scannedBagIDs, b)
    end
    -- Check dedicated Reagent Bag slot (Enum.BagIndex.ReagentBag = 5 on WoW Forever) without colliding with bank bags
    if Enum and Enum.BagIndex and tonumber(Enum.BagIndex.ReagentBag) and tonumber(Enum.BagIndex.ReagentBag) > maxBag then
        table.insert(scannedBagIDs, tonumber(Enum.BagIndex.ReagentBag))
    end

    for _, bagID in ipairs(scannedBagIDs) do
        local numSlots = C.GetContainerNumSlots(bagID) or 0
        for slot = 1, numSlots do
            local _, count, _, _, link, itemID = C.GetContainerItemDetails(bagID, slot)
            local idNum = tonumber(itemID) or (link and C.ExtractItemID(link)) or nil
            local qty = tonumber(count) or 1
            if idNum and idNum > 0 and qty > 0 then
                bagsMap[idNum] = (bagsMap[idNum] or 0) + qty
            end
        end
    end
    charInv.bags = bagsMap

    -- Scan bank container (-1, 48-slot Forever vault) + bank bags (B1-B8) when bank frame is open
    if includeBank and (BS.isBankOpen or SafeIsFrameShown(BankFrame)) then
        local bankMap = {}
        local baseBankID, firstBankBag, numBankBags = C.GetBankBagIDRange()
        local bankBags = { baseBankID }
        for slotIdx = 1, numBankBags do
            local bagID = (type(C.GetBankBagSlotInfo) == "function" and C.GetBankBagSlotInfo(slotIdx)) or (firstBankBag + slotIdx - 1)
            table.insert(bankBags, bagID)
        end
        for _, bagID in ipairs(bankBags) do
            local numSlots = C.GetContainerNumSlots(bagID) or 0
            for slot = 1, numSlots do
                local _, count, _, _, link, itemID = C.GetContainerItemDetails(bagID, slot)
                local idNum = tonumber(itemID) or (link and C.ExtractItemID(link)) or nil
                local qty = tonumber(count) or 1
                if idNum and idNum > 0 and qty > 0 then
                    bankMap[idNum] = (bankMap[idNum] or 0) + qty
                end
            end
        end
        charInv.bank = bankMap
        charInv.bankUpdatedAt = (type(time) == "function" and time()) or 0
    end

    charInv.updatedAt = (type(time) == "function" and time()) or 0
end

-- Aggregate owned item counts (bags + bank) across all characters on the current realm/faction
function BS:GetOwnedItemCountsAcrossRoster()
    local invDB = EnsureItemInventoryDB()
    local totalByItem = {}
    local bagsByItem = {}
    local bankByItem = {}
    local ownersByItem = {}
    local charCount = 0
    local bankCharCount = 0

    for charName, rec in pairs(invDB) do
        if type(rec) == "table" then
            charCount = charCount + 1
            local hasAnyBank = false
            if type(rec.bags) == "table" then
                for rawID, qty in pairs(rec.bags) do
                    local idNum = tonumber(rawID)
                    local n = tonumber(qty) or 0
                    if idNum and idNum > 0 and n > 0 then
                        bagsByItem[idNum] = (bagsByItem[idNum] or 0) + n
                        totalByItem[idNum] = (totalByItem[idNum] or 0) + n
                        ownersByItem[idNum] = ownersByItem[idNum] or {}
                        ownersByItem[idNum][charName] = (ownersByItem[idNum][charName] or 0) + n
                    end
                end
            end
            if type(rec.bank) == "table" then
                for rawID, qty in pairs(rec.bank) do
                    local idNum = tonumber(rawID)
                    local n = tonumber(qty) or 0
                    if idNum and idNum > 0 and n > 0 then
                        hasAnyBank = true
                        bankByItem[idNum] = (bankByItem[idNum] or 0) + n
                        totalByItem[idNum] = (totalByItem[idNum] or 0) + n
                        ownersByItem[idNum] = ownersByItem[idNum] or {}
                        ownersByItem[idNum][charName] = (ownersByItem[idNum][charName] or 0) + n
                    end
                end
            end
            if hasAnyBank then
                bankCharCount = bankCharCount + 1
            end
        end
    end

    return {
        totalByItem = totalByItem,
        bagsByItem = bagsByItem,
        bankByItem = bankByItem,
        ownersByItem = ownersByItem,
        charCount = charCount,
        bankCharCount = bankCharCount,
    }
end

-- Compute total AH-priced bank item value & estimated profit respecting < 24h (86400s) scan freshness (FU-041)
function BS:ComputeBankValuation(hubKeyOpt)
    local inv = BS:GetOwnedItemCountsAcrossRoster()
    local maxAge = (C and C.AH_SCAN_MAX_AGE_SECONDS) or 86400
    local totalUnits = 0
    local uniqueItems = 0
    local freshPricedItems = 0
    local staleOrUnpricedItems = 0
    local totalAHCopper = 0
    local totalVendorCopper = 0
    local totalEstProfitCopper = 0
    local hasAnyStale = false

    for idNum, qty in pairs(inv.bankByItem) do
        if qty and qty > 0 then
            uniqueItems = uniqueItems + 1
            totalUnits = totalUnits + qty

            local sellPrice = 0
            local itemName, itemLink = nil, nil
            if C and type(C.GetItemInfo) == "function" then
                local iName, iLink, _, _, _, _, _, _, _, _, sp = C.GetItemInfo(idNum)
                itemName = (type(iName) == "string" and iName ~= "" and not C.IsSecret(iName)) and iName or nil
                itemLink = (type(iLink) == "string" and iLink ~= "" and not C.IsSecret(iLink)) and iLink or nil
                sellPrice = tonumber(sp) or 0
            end
            local vendorFloor = sellPrice * qty

            local ahData = (C and type(C.GetAuctionHouseItemData) == "function")
                and C.GetAuctionHouseItemData(idNum, itemLink, maxAge, hubKeyOpt or "ALL", itemName)
                or nil
            if type(ahData) == "table" and ahData.isFresh and type(ahData.price) == "number" and ahData.price > 0 then
                freshPricedItems = freshPricedItems + 1
                local grossAH = ahData.price * qty
                local netAH = math.floor(grossAH * 0.95)
                totalAHCopper = totalAHCopper + grossAH
                totalVendorCopper = totalVendorCopper + vendorFloor
                totalEstProfitCopper = totalEstProfitCopper + (netAH - vendorFloor)
            else
                staleOrUnpricedItems = staleOrUnpricedItems + 1
                if type(ahData) == "table" and ahData.isStale then
                    hasAnyStale = true
                end
            end
        end
    end

    return {
        bankCharCount = inv.bankCharCount,
        uniqueItems = uniqueItems,
        totalUnits = totalUnits,
        freshPricedItems = freshPricedItems,
        staleOrUnpricedItems = staleOrUnpricedItems,
        totalAHCopper = totalAHCopper,
        totalVendorCopper = totalVendorCopper,
        totalEstProfitCopper = totalEstProfitCopper,
        hasAnyFresh = (freshPricedItems > 0),
        hasAnyStale = hasAnyStale,
    }
end

-- ============================================================
-- FU-044: TOTAL MAX PROFIT MATRIX BY CHARACTER (Account Wealth Ledger)
-- Categories as rows, Roster Characters as columns, plus All Characters roll-up & Total row.
-- Strictly enforces per-hub isolation and < 24h (86400s) scan freshness.
-- ============================================================
local MAX_PROFIT_STALE_PROMPT = "Plz refresh Auctionator/Auctioneer (<24h) for live prices"
local MAX_PROFIT_HUB_ORDER = { "ALL", "booty_bay", "merchant", "horde", "alliance" }
local MAX_PROFIT_HUB_LABELS = {
    ALL       = "All Hubs",
    booty_bay = "Booty Bay AH",
    merchant  = "Merchant AH",
    horde     = "Horde AH",
    alliance  = "Alliance AH",
}

local MAX_PROFIT_CATEGORIES = {
    { key = "herbs",   label = "Herbs & Alchemy Mats" },
    { key = "mining",  label = "Ores, Bars & Stone" },
    { key = "leather", label = "Leather & Skins" },
    { key = "cloth",   label = "Cloth & Tailoring" },
    { key = "enchant", label = "Enchanting & Elementals" },
    { key = "cooking", label = "Cooking & Fishing Mats" },
    { key = "crafts",  label = "Craftable Goods (Owned)" },
    { key = "other",   label = "Other Bank & Bag Items" },
}

local function BuildCatalogCategoryIndex()
    local idx = {}
    local pm = NS and NS.ProfessionMatrices
    if type(pm) == "table" and type(pm.FOREVER_MATS_ECONOMY_CATALOG) == "table" then
        for _, entry in ipairs(pm.FOREVER_MATS_ECONOMY_CATALOG) do
            if type(entry) == "table" then
                local mid = tonumber(entry.matID or entry.itemID)
                if mid and mid > 0 then
                    local ep = tostring(entry.econProf or entry.prof or "")
                    if entry.kind == "CRAFT" then
                        idx[mid] = "crafts"
                    elseif ep == "Herbalism" or ep == "Alchemy" then
                        idx[mid] = "herbs"
                    elseif ep == "Mining" or ep == "Blacksmithing" or ep == "Engineering" then
                        idx[mid] = "mining"
                    elseif ep == "Skinning" or ep == "Leatherworking" then
                        idx[mid] = "leather"
                    elseif ep == "Tailoring" then
                        idx[mid] = "cloth"
                    elseif ep == "Enchanting" then
                        idx[mid] = "enchant"
                    elseif ep == "Cooking" or ep == "Fishing" then
                        idx[mid] = "cooking"
                    else
                        idx[mid] = "other"
                    end
                end
            end
        end
    end
    return idx
end

local function ClassifyItemProfitCategory(idNum, itemName, itemSubType, catIndex)
    if idNum and type(catIndex) == "table" and catIndex[idNum] then
        return catIndex[idNum]
    end
    local sub = string.lower(tostring(itemSubType or ""))
    local nm = string.lower(tostring(itemName or ""))
    if string.find(sub, "herb", 1, true) or string.find(nm, "lotus", 1, true) or string.find(nm, "bloom", 1, true) or string.find(nm, "foil", 1, true) then
        return "herbs"
    elseif string.find(sub, "metal", 1, true) or string.find(sub, "stone", 1, true) or string.find(nm, " ore", 1, true) or string.find(nm, " bar", 1, true) then
        return "mining"
    elseif string.find(sub, "leather", 1, true) or string.find(nm, "leather", 1, true) or string.find(nm, "hide", 1, true) then
        return "leather"
    elseif string.find(sub, "cloth", 1, true) or string.find(nm, "cloth", 1, true) then
        return "cloth"
    elseif string.find(sub, "enchant", 1, true) or string.find(sub, "elemental", 1, true) or string.find(nm, "essence of ", 1, true) or string.find(nm, " shard", 1, true) or string.find(nm, " dust", 1, true) then
        return "enchant"
    elseif string.find(sub, "cooking", 1, true) or string.find(nm, "fish", 1, true) or string.find(nm, "egg", 1, true) or string.find(nm, "meat", 1, true) then
        return "cooking"
    elseif string.find(sub, "potion", 1, true) or string.find(sub, "elixir", 1, true) or string.find(sub, "flask", 1, true) or string.find(sub, "bandage", 1, true) then
        return "crafts"
    end
    return "other"
end

-- Compute per-character & All-Characters max profit breakdown by category, strictly enforcing < 24h & hub isolation (FU-044)
function BS:ComputeMaxProfitMatrixByChar(hubKeyOpt)
    BS:ScanCurrentPlayerInventory(BS.isBankOpen == true)
    local curRealm, curFaction = NS:GetContextKeys()
    local activeHub = (hubKeyOpt and MAX_PROFIT_HUB_LABELS[hubKeyOpt]) and hubKeyOpt or (BS.ledgerHubFilter or "ALL")
    local maxAge = (C and C.AH_SCAN_MAX_AGE_SECONDS) or 86400
    local invDB = EnsureItemInventoryDB()
    local catIndex = BuildCatalogCategoryIndex()

    local ledger = (type(WOWEngineDB) == "table" and type(WOWEngineDB.goldLedger) == "table") and WOWEngineDB.goldLedger or {}
    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}

    -- Collect union of tracked characters on active realm/faction
    local charMap = {}
    local function ensureChar(rawName, classHint, goldCopper)
        if type(rawName) ~= "string" or rawName == "" then return nil end
        local cName = string.match(rawName, "^(.-)%s+%-%s+") or rawName
        cName = (C and C.Trim and C.Trim(cName)) or cName
        if cName == "" then return nil end
        if not charMap[cName] then
            charMap[cName] = {
                name = cName,
                class = classHint or "UNKNOWN",
                goldCopper = tonumber(goldCopper) or 0,
                items = {},
                byCat = {},
                totalProfit = 0,
                totalAHValue = 0,
                freshItems = 0,
                staleItems = 0,
                hasInventory = false,
            }
            for _, cat in ipairs(MAX_PROFIT_CATEGORIES) do
                charMap[cName].byCat[cat.key] = 0
            end
        else
            if classHint and classHint ~= "UNKNOWN" and charMap[cName].class == "UNKNOWN" then
                charMap[cName].class = classHint
            end
            if tonumber(goldCopper) and tonumber(goldCopper) > (charMap[cName].goldCopper or 0) then
                charMap[cName].goldCopper = tonumber(goldCopper)
            end
        end
        return charMap[cName]
    end

    -- 1. Seed from inventory snapshots (bags + bank)
    for cName, rec in pairs(invDB) do
        if type(rec) == "table" then
            local ch = ensureChar(cName, nil, 0)
            if ch then
                for _, srcTbl in ipairs({ rec.bags, rec.bank }) do
                    if type(srcTbl) == "table" then
                        for rawID, qty in pairs(srcTbl) do
                            local idNum = tonumber(rawID)
                            local n = tonumber(qty) or 0
                            if idNum and idNum > 0 and n > 0 then
                                ch.items[idNum] = (ch.items[idNum] or 0) + n
                                ch.hasInventory = true
                            end
                        end
                    end
                end
            end
        end
    end

    -- 2. Enrich with roster & goldLedger class/gold metadata (current realm & faction)
    for cName, rInfo in pairs(roster) do
        if type(rInfo) == "table" then
            ensureChar(rInfo.shortName or cName, rInfo.class, rInfo.goldCopper or rInfo.gold)
        end
    end
    for charKey, data in pairs(ledger) do
        if type(data) == "table" then
            local cName, cRealm = string.match(tostring(charKey), "^(.-)%s+%-%s+(.+)$")
            cName = cName or tostring(charKey)
            cRealm = cRealm or tostring(curRealm or "")
            local cFaction = tostring(data.faction or "Neutral")
            if string.lower(cRealm) == string.lower(tostring(curRealm or ""))
                and string.lower(cFaction) == string.lower(tostring(curFaction or "")) then
                ensureChar(cName, data.class, data.copper)
            end
        end
    end

    -- Ensure current player always appears
    local curPlayer = (C and C.GetPlayerName and C.GetPlayerName()) or "Player"
    local curClass = (type(UnitClass) == "function") and select(2, pcall(UnitClass, "player")) or nil
    ensureChar(curPlayer, curClass, (type(GetMoney) == "function" and GetMoney()) or 0)

    -- Cache item info + AH price lookups per unique itemID across all characters
    local itemEvalCache = {}
    local function evalItem(idNum)
        if itemEvalCache[idNum] ~= nil then return itemEvalCache[idNum] end
        local itemName, itemLink, itemSubType, sellPrice = nil, nil, nil, 0
        if C and type(C.GetItemInfo) == "function" then
            local iName, iLink, _, _, _, _, iSub, _, _, _, sp = C.GetItemInfo(idNum)
            if type(iName) == "string" and iName ~= "" and not C.IsSecret(iName) then itemName = iName end
            if type(iLink) == "string" and iLink ~= "" and not C.IsSecret(iLink) then itemLink = iLink end
            if type(iSub) == "string" and not C.IsSecret(iSub) then itemSubType = iSub end
            sellPrice = tonumber(sp) or 0
        end
        local catKey = ClassifyItemProfitCategory(idNum, itemName, itemSubType, catIndex)
        local ahData = (C and type(C.GetAuctionHouseItemData) == "function")
            and C.GetAuctionHouseItemData(idNum, itemLink, maxAge, activeHub, itemName)
            or nil
        local isFresh = (type(ahData) == "table" and ahData.isFresh == true and type(ahData.price) == "number" and ahData.price > 0) and true or false
        local isStale = (type(ahData) == "table" and ahData.isStale == true) and true or false
        local unitAH = isFresh and ahData.price or 0
        local unitNetProfit = isFresh and math.max(0, math.floor(unitAH * 0.95) - sellPrice) or 0
        local res = {
            id = idNum,
            name = itemName or ("Item #" .. tostring(idNum)),
            catKey = catKey,
            isFresh = isFresh,
            isStale = isStale,
            unitAH = unitAH,
            unitNetProfit = unitNetProfit,
            ageSeconds = type(ahData) == "table" and ahData.ageSeconds or nil,
            source = type(ahData) == "table" and ahData.source or nil,
        }
        itemEvalCache[idNum] = res
        return res
    end

    local catTotals = {}
    local catTopItems = {}
    for _, cat in ipairs(MAX_PROFIT_CATEGORIES) do
        catTotals[cat.key] = 0
        catTopItems[cat.key] = {}
    end

    local totalFreshItems = 0
    local totalStaleItems = 0
    local grandTotalProfit = 0
    local grandTotalAHValue = 0
    local freshestAge = nil
    local activeSource = nil

    for _, ch in pairs(charMap) do
        for idNum, qty in pairs(ch.items) do
            local ev = evalItem(idNum)
            if ev.isFresh then
                local profC = ev.unitNetProfit * qty
                local valC = ev.unitAH * qty
                ch.byCat[ev.catKey] = (ch.byCat[ev.catKey] or 0) + profC
                ch.totalProfit = ch.totalProfit + profC
                ch.totalAHValue = ch.totalAHValue + valC
                ch.freshItems = ch.freshItems + 1

                catTotals[ev.catKey] = (catTotals[ev.catKey] or 0) + profC
                grandTotalProfit = grandTotalProfit + profC
                grandTotalAHValue = grandTotalAHValue + valC
                totalFreshItems = totalFreshItems + 1
                if type(ev.ageSeconds) == "number" and ((not freshestAge) or ev.ageSeconds < freshestAge) then
                    freshestAge = ev.ageSeconds
                end
                if ev.source and not activeSource then activeSource = ev.source end

                local topBucket = catTopItems[ev.catKey]
                if topBucket then
                    topBucket[idNum] = topBucket[idNum] or { name = ev.name, profit = 0, qty = 0 }
                    topBucket[idNum].profit = topBucket[idNum].profit + profC
                    topBucket[idNum].qty = topBucket[idNum].qty + qty
                end
            else
                ch.staleItems = ch.staleItems + 1
                if ev.isStale then totalStaleItems = totalStaleItems + 1 end
            end
        end
    end

    local chars = {}
    for _, ch in pairs(charMap) do
        table.insert(chars, ch)
    end
    table.sort(chars, function(a, b)
        if a.totalProfit ~= b.totalProfit then return a.totalProfit > b.totalProfit end
        if a.goldCopper ~= b.goldCopper then return a.goldCopper > b.goldCopper end
        return string.lower(a.name) < string.lower(b.name)
    end)

    local rows = {}
    for _, cat in ipairs(MAX_PROFIT_CATEGORIES) do
        local topList = {}
        for _, ti in pairs(catTopItems[cat.key] or {}) do
            table.insert(topList, ti)
        end
        table.sort(topList, function(a, b) return a.profit > b.profit end)
        table.insert(rows, {
            key = cat.key,
            label = cat.label,
            allCharsProfit = catTotals[cat.key] or 0,
            topItems = topList,
            isTotal = false,
        })
    end
    table.insert(rows, {
        key = "__total__",
        label = "TOTAL MAX PROFIT",
        allCharsProfit = grandTotalProfit,
        topItems = {},
        isTotal = true,
    })

    local summary = (C and type(C.GetAuctionHouseScanFreshnessSummary) == "function")
        and C.GetAuctionHouseScanFreshnessSummary(maxAge, activeHub)
        or { isFresh = false, isStale = false, hubLabel = MAX_PROFIT_HUB_LABELS[activeHub] or "All Hubs" }

    return {
        hubKey = activeHub,
        hubLabel = MAX_PROFIT_HUB_LABELS[activeHub] or "All Hubs",
        chars = chars,
        rows = rows,
        grandTotalProfit = grandTotalProfit,
        grandTotalAHValue = grandTotalAHValue,
        totalFreshItems = totalFreshItems,
        totalStaleItems = totalStaleItems,
        hasAnyFresh = (totalFreshItems > 0) or (summary.isFresh == true),
        hasAnyStale = (totalStaleItems > 0) or (summary.isStale == true),
        freshestAge = freshestAge or summary.lastScanAgeSec,
        source = activeSource or summary.source or "Auctionator/Auctioneer",
    }
end

function BS:RunSort(mode)
    if BankFrame and BankFrame:IsShown() then
        BS.isBankOpen = true
    end
    if mode == "bank" then
        if not BS.isBankOpen then
            NS:Print("|cffff4444Open your bank frame first to sort bank containers.|r")
            return
        end
        if C.SortBankBags() then
            NS:Print("Sorted bank containers via Blizzard container API.")
        else
            NS:Print("Native bank sort unavailable; running stack consolidation.")
            BS:ConsolidateStacks(true)
        end
    else
        if C.SortBags() then
            NS:Print("Sorted backpack & bag containers via Blizzard container API.")
        else
            NS:Print("Native bag sort unavailable; running stack consolidation.")
            BS:ConsolidateStacks(false)
        end
    end
end

function BS:ConsolidateStacks(includeBank)
    local bags = {0, 1, 2, 3, 4}
    if includeBank and BS.isBankOpen then
        table.insert(bags, -1)
        for b = 5, 11 do table.insert(bags, b) end
    end

    local seen = {}
    local merges = 0
    for _, bag in ipairs(bags) do
        local slots = C.GetContainerNumSlots(bag)
        for slot = 1, slots do
            local _, count, locked, _, link = C.GetContainerItemDetails(bag, slot)
            if link and not locked and count then
                local _, _, _, _, _, _, _, maxStack = C.GetItemInfo(link)
                if maxStack and maxStack > 1 and count < maxStack then
                    if seen[link] then
                        local prev = seen[link]
                        C.PickupContainerItem(bag, slot)
                        C.PickupContainerItem(prev.bag, prev.slot)
                        if CursorHasItem and CursorHasItem() then ClearCursor() end
                        merges = merges + 1
                        seen[link] = nil
                    else
                        seen[link] = { bag = bag, slot = slot }
                    end
                end
            end
        end
    end
    NS:Print("Consolidated |cff00ff00" .. merges .. "|r partial item stacks.")
end

function BS:PrintGoldLedger()
    if NS and NS.UpdateGoldLedger then pcall(NS.UpdateGoldLedger, NS) end
    if NS and NS.Roster and NS.Roster.ScanAltoholic then
        pcall(NS.Roster.ScanAltoholic, NS.Roster)
    end
    NS:Print("=== IllusoryBias Cross-Character Wealth Ledger ===")
    local total = 0
    local ledger = (type(WOWEngineDB) == "table" and type(WOWEngineDB.goldLedger) == "table") and WOWEngineDB.goldLedger or {}
    for charKey, data in pairs(ledger) do
        if type(data) == "table" then
            local copper = tonumber(data.copper) or 0
            total = total + copper
            NS:Print(string.format("  |cffffd100%s|r (%s): %s", tostring(charKey), tostring(data.faction or "?"), C.FormatMoney(copper)))
        end
    end
    NS:Print("Total Account Wealth: " .. C.FormatMoney(total))
end

-- ============================================================
-- STANDALONE WEALTH LEDGER POP-UP WINDOW (BLIZZARD BLUE & GOLD)
-- ============================================================

local LEDGER_CLASS_COLORS = {
    WARRIOR     = "ffc79c6e", PALADIN     = "fff58cba", HUNTER      = "ffabd473",
    ROGUE       = "fffff569", PRIEST      = "ffffffff", DEATHKNIGHT = "ffc41f3b",
    SHAMAN      = "ff0070de", MAGE        = "ff69ccf0", WARLOCK     = "ff9482c9",
    MONK        = "ff00ff96", DRUID       = "ffff7d0a", DEMONHUNTER = "ffa330c9",
    EVOKER      = "ff33937f",
}

local function GetLedgerClassHex(classToken)
    local tok = string.upper(tostring(classToken or ""))
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[tok] then
        local c = RAID_CLASS_COLORS[tok]
        if c.colorStr then return c.colorStr end
        return string.format("ff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
    end
    return LEDGER_CLASS_COLORS[tok] or "ffffd100"
end

local function ApplyLedgerBackdrop(f, opts)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, opts or { kind = "window" })
        return
    end
    if f.SetBackdrop then
        local ok = pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
        if ok then return end
    end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then bg:SetColorTexture(0.04, 0.09, 0.19, 0.97) end
end

local function FitLedgerBtnText(btn, label)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    fs:SetJustifyH("CENTER")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

BS.ledgerView = BS.ledgerView or "gold" -- "gold" or "profit"
BS.ledgerHubFilter = BS.ledgerHubFilter or nil
BS.ledgerHubManual = BS.ledgerHubManual or false
BS.ledgerCharPage = BS.ledgerCharPage or 1

local function FormatProfitCompact(copper)
    local n = math.floor(tonumber(copper) or 0)
    if n <= 0 then return "|cff666666--|r" end
    local g = math.floor(n / 10000)
    local s = math.floor((n % 10000) / 100)
    local c = n % 100
    if g >= 100 then
        return string.format("|cff00ff88%dg|r", g)
    elseif g > 0 then
        return string.format("|cff00ff88%dg %ds|r", g, s)
    elseif s > 0 then
        return string.format("|cff00ff88%ds %dc|r", s, c)
    end
    return string.format("|cff00ff88%dc|r", c)
end

local function FormatLedgerAgeCompact(ageSec)
    local s = tonumber(ageSec)
    if not s or s < 0 then return nil end
    if s < 60 then return "<1m ago" end
    if s < 3600 then return string.format("%dm ago", math.floor(s / 60)) end
    if s < 86400 then return string.format("%dh ago", math.floor(s / 3600)) end
    return string.format("%dd ago", math.floor(s / 86400))
end

function BS:ShowGoldLedgerWindow(viewOpt)
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("ledger")
    end
    if viewOpt == "profit" or viewOpt == "maxprofit" then
        BS.ledgerView = "profit"
    elseif viewOpt == "gold" then
        BS.ledgerView = "gold"
    end
    if C and type(C.DetectCurrentAHHub) == "function" then
        local detHub, isExact = C.DetectCurrentAHHub()
        if not BS.ledgerHubManual then
            if isExact and detHub then
                BS.ledgerHubFilter = detHub
            elseif not BS.ledgerHubFilter then
                BS.ledgerHubFilter = "ALL"
            end
        end
    elseif not BS.ledgerHubFilter then
        BS.ledgerHubFilter = "ALL"
    end

    if NS and NS.UpdateGoldLedger then pcall(NS.UpdateGoldLedger, NS) end
    if NS and NS.Roster and NS.Roster.ScanAltoholic then
        pcall(NS.Roster.ScanAltoholic, NS.Roster)
    end
    if BS.ledgerView == "profit" and C and type(C.CaptureActiveAHHubSnapshot) == "function"
        and NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.GetAllTrackedEconomyItems) == "function" then
        local detHub = (C.DetectCurrentAHHub) and C.DetectCurrentAHHub() or nil
        pcall(C.CaptureActiveAHHubSnapshot, detHub, NS.ProfessionMatrices:GetAllTrackedEconomyItems())
    end

    if not BS.ledgerFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineWealthLedgerFrame", UIParent, template)
        f:SetSize(780, 520)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyLedgerBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineWealthLedgerFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Account Wealth Ledger|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        f.subtitle = subtitle

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = subtitle,
                onThemeChanged = function(frame)
                    if SafeIsFrameShown(frame) and type(BS.RefreshGoldLedgerWindow) == "function" then
                        pcall(BS.RefreshGoldLedgerWindow, BS)
                    end
                end,
            })
        end

        -- Top View Switcher + Filter Row (y = -56, zero overlap inside 780px width)
        local goldTabBtn = CreateFrame("Button", "WOWEngineLedgerGoldTabBtn", f, "UIPanelButtonTemplate")
        goldTabBtn:SetSize(108, 22)
        goldTabBtn:SetPoint("TOPLEFT", 14, -56)
        goldTabBtn:SetScript("OnClick", function()
            BS.ledgerView = "gold"
            BS:RefreshGoldLedgerWindow()
        end)
        f.goldTabBtn = goldTabBtn

        local profitTabBtn = CreateFrame("Button", "WOWEngineLedgerMaxProfitTabBtn", f, "UIPanelButtonTemplate")
        profitTabBtn:SetSize(144, 22)
        profitTabBtn:SetPoint("LEFT", goldTabBtn, "RIGHT", 6, 0)
        profitTabBtn:SetScript("OnClick", function()
            BS.ledgerView = "profit"
            if C and type(C.InvalidateAuctionHouseCaches) == "function" then C.InvalidateAuctionHouseCaches() end
            if C and type(C.CaptureActiveAHHubSnapshot) == "function"
                and NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.GetAllTrackedEconomyItems) == "function" then
                local detHub = (C.DetectCurrentAHHub) and C.DetectCurrentAHHub() or nil
                pcall(C.CaptureActiveAHHubSnapshot, detHub, NS.ProfessionMatrices:GetAllTrackedEconomyItems())
            end
            BS:RefreshGoldLedgerWindow()
        end)
        f.profitTabBtn = profitTabBtn

        -- Gold View Filters (x = 282..766)
        local realmBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        realmBtn:SetSize(154, 22)
        realmBtn:SetPoint("LEFT", profitTabBtn, "RIGHT", 10, 0)
        realmBtn:SetScript("OnClick", function()
            BS.ledgerFilterRealm = not BS.ledgerFilterRealm
            BS:RefreshGoldLedgerWindow()
        end)
        f.realmBtn = realmBtn

        local factionBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        factionBtn:SetSize(144, 22)
        factionBtn:SetPoint("LEFT", realmBtn, "RIGHT", 6, 0)
        factionBtn:SetScript("OnClick", function()
            BS.ledgerFilterFaction = not BS.ledgerFilterFaction
            BS:RefreshGoldLedgerWindow()
        end)
        f.factionBtn = factionBtn

        local sortBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        sortBtn:SetSize(116, 22)
        sortBtn:SetPoint("TOPRIGHT", -14, -56)
        sortBtn:SetScript("OnClick", function()
            BS.ledgerSortBy = (BS.ledgerSortBy == "gold") and "name" or "gold"
            BS:RefreshGoldLedgerWindow()
        end)
        f.sortBtn = sortBtn

        -- Max Profit View Controls (x = 282..766: Hub selector + Alt pagination)
        local hubBtn = CreateFrame("Button", "WOWEngineLedgerHubBtn", f, "UIPanelButtonTemplate")
        hubBtn:SetSize(150, 22)
        hubBtn:SetPoint("LEFT", profitTabBtn, "RIGHT", 10, 0)
        hubBtn:SetScript("OnClick", function()
            local cur = BS.ledgerHubFilter or "ALL"
            local idx = 1
            for i, hk in ipairs(MAX_PROFIT_HUB_ORDER) do
                if hk == cur then idx = i; break end
            end
            BS.ledgerHubFilter = MAX_PROFIT_HUB_ORDER[(idx % #MAX_PROFIT_HUB_ORDER) + 1]
            BS.ledgerHubManual = true
            BS:RefreshGoldLedgerWindow()
        end)
        f.hubBtn = hubBtn

        local nextAltBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        nextAltBtn:SetSize(58, 22)
        nextAltBtn:SetPoint("TOPRIGHT", -14, -56)
        FitLedgerBtnText(nextAltBtn, "Alts >")
        nextAltBtn:SetScript("OnClick", function()
            BS.ledgerCharPage = (BS.ledgerCharPage or 1) + 1
            BS:RefreshGoldLedgerWindow()
        end)
        f.nextAltBtn = nextAltBtn

        local pageLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pageLbl:SetPoint("RIGHT", nextAltBtn, "LEFT", -4, 0)
        pageLbl:SetWidth(72)
        pageLbl:SetJustifyH("CENTER")
        f.pageLbl = pageLbl

        local prevAltBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        prevAltBtn:SetSize(58, 22)
        prevAltBtn:SetPoint("RIGHT", pageLbl, "LEFT", -4, 0)
        FitLedgerBtnText(prevAltBtn, "< Alts")
        prevAltBtn:SetScript("OnClick", function()
            BS.ledgerCharPage = math.max(1, (BS.ledgerCharPage or 1) - 1)
            BS:RefreshGoldLedgerWindow()
        end)
        f.prevAltBtn = prevAltBtn

        local initSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
        local initStrip = (initSpec and initSpec.stripBgColor) or { 0.05, 0.14, 0.30, 0.96 }

        -- === GOLD VIEW CONTAINER ===
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -84)
        colHeader:SetPoint("TOPRIGHT", -38, -84)
        colHeader:SetHeight(24)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        f.chBg = chBg
        if chBg.SetColorTexture then chBg:SetColorTexture(initStrip[1], initStrip[2], initStrip[3], initStrip[4]) end
        f.colHeader = colHeader

        local hChar = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hChar:SetPoint("LEFT", colHeader, "LEFT", 8, 0)
        hChar:SetWidth(366)
        hChar:SetJustifyH("LEFT")
        hChar:SetText("|cffffd100Character (Realm / Faction)|r")

        local hShare = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hShare:SetPoint("LEFT", colHeader, "LEFT", 382, 0)
        hShare:SetWidth(164)
        hShare:SetJustifyH("CENTER")
        hShare:SetText("|cff00aeffWealth Share|r")

        local hGold = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hGold:SetPoint("LEFT", colHeader, "LEFT", 554, 0)
        hGold:SetWidth(166)
        hGold:SetJustifyH("RIGHT")
        hGold:SetText("|cffffd100Balance|r")

        local scroll = CreateFrame("ScrollFrame", "WOWEngineWealthLedgerScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 88)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(728, 280)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- === FU-044: TOTAL MAX PROFIT MATRIX VIEW CONTAINER ===
        local profitBanner = CreateFrame("Frame", nil, f)
        profitBanner:SetPoint("TOPLEFT", 14, -84)
        profitBanner:SetPoint("TOPRIGHT", -14, -84)
        profitBanner:SetHeight(22)
        local pbBg = profitBanner:CreateTexture(nil, "BACKGROUND")
        pbBg:SetAllPoints(profitBanner)
        if pbBg.SetColorTexture then pbBg:SetColorTexture(0.18, 0.14, 0.05, 0.92) end
        f.profitBannerBg = pbBg
        local pbTxt = profitBanner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pbTxt:SetPoint("LEFT", profitBanner, "LEFT", 8, 0)
        pbTxt:SetPoint("RIGHT", profitBanner, "RIGHT", -8, 0)
        pbTxt:SetJustifyH("LEFT")
        if pbTxt.SetWordWrap then pbTxt:SetWordWrap(false) end
        if pbTxt.SetMaxLines then pbTxt:SetMaxLines(1) end
        f.profitBannerTxt = pbTxt
        f.profitBanner = profitBanner

        local pColHeader = CreateFrame("Frame", nil, f)
        pColHeader:SetPoint("TOPLEFT", 14, -110)
        pColHeader:SetPoint("TOPRIGHT", -38, -110)
        pColHeader:SetHeight(26)
        local pChBg = pColHeader:CreateTexture(nil, "BACKGROUND")
        pChBg:SetAllPoints(pColHeader)
        if pChBg.SetColorTexture then pChBg:SetColorTexture(initStrip[1], initStrip[2], initStrip[3], initStrip[4]) end
        f.pChBg = pChBg
        f.pColHeader = pColHeader

        local phCat = pColHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        phCat:SetPoint("LEFT", pColHeader, "LEFT", 6, 0)
        phCat:SetWidth(176)
        phCat:SetJustifyH("LEFT")
        phCat:SetText("|cffffd100Profit Category|r")

        f.pCharHeaders = {}
        local pCharColsX = { 186, 294, 402, 510 }
        for c = 1, 4 do
            local hc = pColHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            hc:SetPoint("LEFT", pColHeader, "LEFT", pCharColsX[c], 0)
            hc:SetWidth(104)
            hc:SetJustifyH("RIGHT")
            if hc.SetWordWrap then hc:SetWordWrap(false) end
            if hc.SetMaxLines then hc:SetMaxLines(1) end
            f.pCharHeaders[c] = hc
        end

        local phAll = pColHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        phAll:SetPoint("LEFT", pColHeader, "LEFT", 618, 0)
        phAll:SetWidth(106)
        phAll:SetJustifyH("RIGHT")
        phAll:SetText("|cff00ff88All Characters|r")

        local pScroll = CreateFrame("ScrollFrame", "WOWEngineWealthProfitScroll", f, "UIPanelScrollFrameTemplate")
        pScroll:SetPoint("TOPLEFT", pColHeader, "BOTTOMLEFT", 0, -4)
        pScroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 88)
        f.pScroll = pScroll

        local pChild = CreateFrame("Frame", nil, pScroll)
        pChild:SetSize(728, 290)
        pScroll:SetScrollChild(pChild)
        f.pScrollChild = pChild
        f.pRows = {}

        -- Total Wealth / Total Max Profit Summary Banner
        local totBox = CreateFrame("Frame", nil, f, template)
        totBox:SetPoint("BOTTOMLEFT", 14, 44)
        totBox:SetPoint("BOTTOMRIGHT", -14, 44)
        totBox:SetHeight(36)
        if totBox.SetBackdrop then
            pcall(function()
                totBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                totBox:SetBackdropColor(0.03, 0.08, 0.16, 0.94)
                totBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.75)
            end)
        end

        local totTxt = totBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        totTxt:SetPoint("LEFT", totBox, "LEFT", 10, 0)
        totTxt:SetPoint("RIGHT", totBox, "RIGHT", -10, 0)
        totTxt:SetJustifyH("LEFT")
        if totTxt.SetWordWrap then totTxt:SetWordWrap(false) end
        f.totTxt = totTxt

        -- Footer Action Buttons (780px frame: 14..476 left cluster, 544..766 right cluster -> +68px clean air, zero overlap)
        local refBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        refBtn:SetSize(74, 24)
        refBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitLedgerBtnText(refBtn, "Refresh")
        refBtn:SetScript("OnClick", function()
            if NS and NS.UpdateGoldLedger then pcall(NS.UpdateGoldLedger, NS) end
            if NS and NS.Roster and NS.Roster.ScanAltoholic then pcall(NS.Roster.ScanAltoholic, NS.Roster) end
            if C and type(C.InvalidateAuctionHouseCaches) == "function" then C.InvalidateAuctionHouseCaches(true) end
            if C and type(C.CaptureActiveAHHubSnapshot) == "function"
                and NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.GetAllTrackedEconomyItems) == "function" then
                pcall(C.CaptureActiveAHHubSnapshot, nil, NS.ProfessionMatrices:GetAllTrackedEconomyItems())
            end
            BS:RefreshGoldLedgerWindow()
        end)

        local chatBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        chatBtn:SetSize(92, 24)
        chatBtn:SetPoint("LEFT", refBtn, "RIGHT", 6, 0)
        FitLedgerBtnText(chatBtn, "Print to Chat")
        chatBtn:SetScript("OnClick", function() BS:PrintGoldLedger() end)

        local hubBtnFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubBtnFoot:SetSize(108, 24)
        hubBtnFoot:SetPoint("LEFT", chatBtn, "RIGHT", 6, 0)
        FitLedgerBtnText(hubBtnFoot, "Spreadsheets v")
        hubBtnFoot:SetScript("OnClick", function(self)
            if NS and type(NS.ToggleMatrixSwitcherMenu) == "function" then
                NS:ToggleMatrixSwitcherMenu(self, "wealth_ledger")
            elseif NS and NS.OpenMatricesHub then
                NS:OpenMatricesHub()
            end
        end)

        local boeResaleBtn = CreateFrame("Button", "WOWEngineLedgerBoEResaleBtn", f, "UIPanelButtonTemplate")
        boeResaleBtn:SetSize(86, 24)
        boeResaleBtn:SetPoint("LEFT", hubBtnFoot, "RIGHT", 6, 0)
        FitLedgerBtnText(boeResaleBtn, "BoE Resale")
        boeResaleBtn:SetScript("OnClick", function()
            f:Hide()
            if NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenBoEResaleMatrix) == "function" then
                local ok, err = pcall(NS.ProfessionMatrices.OpenBoEResaleMatrix, NS.ProfessionMatrices)
                if not ok then
                    if NS.RecordError then NS:RecordError("LedgerBoEResale", err) end
                    NS:Print("|cffff4444BoE Resale open error:|r " .. tostring(err))
                end
            else
                NS:Print("|cffff9900BoE Recipe Resale Matrix module is not loaded.|r")
            end
        end)
        boeResaleBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("|cff00aeffBoE Recipe Resale Matrix|r", 1, 1, 1)
            GameTooltip:AddLine("Open Auctionator/Auctioneer-backed BoE vendor recipe resale profits, 3D vendor preview & click-to-pin.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        boeResaleBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.boeResaleBtn = boeResaleBtn

        local matsFootBtn = CreateFrame("Button", "WOWEngineLedgerMatsProfitBtn", f, "UIPanelButtonTemplate")
        matsFootBtn:SetSize(90, 24)
        matsFootBtn:SetPoint("LEFT", boeResaleBtn, "RIGHT", 6, 0)
        FitLedgerBtnText(matsFootBtn, "Mats & Bank")
        matsFootBtn:SetScript("OnClick", function()
            f:Hide()
            if NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenMatsProfitMatrix) == "function" then
                pcall(NS.ProfessionMatrices.OpenMatsProfitMatrix, NS.ProfessionMatrices)
            end
        end)
        f.matsFootBtn = matsFootBtn

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(68, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitLedgerBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            local themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 148 })
            if themeBtn then
                themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        f.totBox = totBox
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = subtitle,
                subPanels = { totBox },
                onThemeChanged = function(frame, _, spec)
                    if type(spec) ~= "table" then return end
                    local sc = spec.stripBgColor or { 0.05, 0.14, 0.30, 0.96 }
                    if frame.chBg and frame.chBg.SetColorTexture then
                        frame.chBg:SetColorTexture(sc[1], sc[2], sc[3], sc[4])
                    end
                    if frame.pChBg and frame.pChBg.SetColorTexture then
                        frame.pChBg:SetColorTexture(sc[1], sc[2], sc[3], sc[4])
                    end
                    if frame:IsShown() then
                        BS:RefreshGoldLedgerWindow()
                    end
                end,
            })
        end

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "wealth_ledger", {
                closeBtn = closeBtn, titleFS = title, subFS = subtitle, existingHubBtns = { hubBtnFoot },
            })
        end

        BS.ledgerFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(BS.ledgerFrame)
    end
    BS:RefreshGoldLedgerWindow()
    BS.ledgerFrame:Show()
    BS.ledgerFrame:Raise()
end

function BS:ToggleGoldLedgerWindow(viewOpt)
    if BS.ledgerFrame and BS.ledgerFrame.IsShown and BS.ledgerFrame:IsShown() and not viewOpt then
        BS.ledgerFrame:Hide()
    else
        BS:ShowGoldLedgerWindow(viewOpt)
    end
end

local function RenderMaxProfitMatrixView(f)
    if C and type(C.InvalidateAuctionHouseCaches) == "function" then
        C.InvalidateAuctionHouseCaches(true)
    end
    local activeHub = (BS.ledgerHubFilter and MAX_PROFIT_HUB_LABELS[BS.ledgerHubFilter]) and BS.ledgerHubFilter or "ALL"
    local data = BS:ComputeMaxProfitMatrixByChar(activeHub)
    local chars = data.chars or {}
    local perPage = 4
    local totalPages = math.max(1, math.ceil(#chars / perPage))
    local page = math.max(1, math.min(totalPages, tonumber(BS.ledgerCharPage) or 1))
    BS.ledgerCharPage = page

    FitLedgerBtnText(f.hubBtn, "Hub: " .. tostring(data.hubLabel))
    if f.pageLbl then f.pageLbl:SetText(string.format("Page %d/%d", page, totalPages)) end
    if f.prevAltBtn then f.prevAltBtn:SetEnabled(page > 1) end
    if f.nextAltBtn then f.nextAltBtn:SetEnabled(page < totalPages) end

    local startIdx = (page - 1) * perPage + 1
    local pageChars = {}
    for c = 1, perPage do
        local ch = chars[startIdx + c - 1]
        pageChars[c] = ch
        local hdr = f.pCharHeaders and f.pCharHeaders[c]
        if hdr then
            if ch then
                local hex = GetLedgerClassHex(ch.class)
                hdr:SetText(string.format("|c%s%s|r", hex, tostring(ch.name)))
            else
                hdr:SetText("")
            end
        end
    end

    -- Freshness Banner (< 24h strict guard)
    if f.profitBannerTxt then
        if data.hasAnyFresh then
            local ageStr = FormatLedgerAgeCompact(data.freshestAge) or "<24h"
            f.profitBannerTxt:SetText(string.format(
                "|cff00ff88[%s] Fresh (<24h):|r %d priced item stacks via |cff88ccff%s|r (%s)  •  Hover any row for top profitable items.",
                tostring(data.hubLabel), data.totalFreshItems, tostring(data.source), ageStr
            ))
            if f.profitBannerBg and f.profitBannerBg.SetColorTexture then
                f.profitBannerBg:SetColorTexture(0.05, 0.18, 0.12, 0.92)
            end
        else
            f.profitBannerTxt:SetText(string.format(
                "|cffff6655[%s]|r %s",
                tostring(data.hubLabel), MAX_PROFIT_STALE_PROMPT
            ))
            if f.profitBannerBg and f.profitBannerBg.SetColorTexture then
                f.profitBannerBg:SetColorTexture(0.28, 0.08, 0.08, 0.92)
            end
        end
    end

    local child = f.pScrollChild
    local spec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
    local evenC = (spec and spec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.58 }
    local oddC = (spec and spec.rowOddColor) or { 0.04, 0.10, 0.21, 0.32 }
    local pCharColsX = { 186, 294, 402, 510 }
    local curY = 2

    for idx, rData in ipairs(data.rows or {}) do
        local row = f.pRows[idx]
        if not row then
            row = CreateFrame("Button", nil, child)
            row:SetHeight(28)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg

            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(row)
            if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.45, 0.85, 0.24) end

            local catTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            catTxt:SetPoint("LEFT", row, "LEFT", 6, 0)
            catTxt:SetWidth(176)
            catTxt:SetJustifyH("LEFT")
            if catTxt.SetWordWrap then catTxt:SetWordWrap(false) end
            if catTxt.SetMaxLines then catTxt:SetMaxLines(1) end
            row.catTxt = catTxt

            row.charCells = {}
            for c = 1, 4 do
                local cc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                cc:SetPoint("LEFT", row, "LEFT", pCharColsX[c], 0)
                cc:SetWidth(104)
                cc:SetJustifyH("RIGHT")
                if cc.SetWordWrap then cc:SetWordWrap(false) end
                if cc.SetMaxLines then cc:SetMaxLines(1) end
                row.charCells[c] = cc
            end

            local allCell = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            allCell:SetPoint("LEFT", row, "LEFT", 618, 0)
            allCell:SetWidth(106)
            allCell:SetJustifyH("RIGHT")
            if allCell.SetWordWrap then allCell:SetWordWrap(false) end
            if allCell.SetMaxLines then allCell:SetMaxLines(1) end
            row.allCell = allCell

            local staleSpan = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            staleSpan:SetPoint("LEFT", row, "LEFT", 186, 0)
            staleSpan:SetWidth(538)
            staleSpan:SetJustifyH("RIGHT")
            if staleSpan.SetWordWrap then staleSpan:SetWordWrap(false) end
            if staleSpan.SetMaxLines then staleSpan:SetMaxLines(1) end
            staleSpan:Hide()
            row.staleSpan = staleSpan

            row:SetScript("OnEnter", function(self)
                local d = self._rData
                local meta = self._matrixMeta
                if not d or not meta or not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("|cffffd100" .. tostring(d.label) .. "|r |cff88ccff(" .. tostring(meta.hubLabel) .. ")|r", 1, 1, 1)
                if not meta.hasAnyFresh then
                    GameTooltip:AddLine("|cffff7755" .. MAX_PROFIT_STALE_PROMPT .. "|r", 1, 0.55, 0.35, true)
                else
                    GameTooltip:AddLine("All Characters Roll-Up: " .. FormatProfitCompact(d.allCharsProfit), 1, 1, 1, true)
                    if type(meta.chars) == "table" and #meta.chars > 0 then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("|cff00aeffPer-Character Breakdown:|r", 0.5, 0.85, 1)
                        local shownC = 0
                        for _, ch in ipairs(meta.chars) do
                            local val = d.isTotal and ch.totalProfit or (ch.byCat and ch.byCat[d.key] or 0)
                            if val > 0 and shownC < 8 then
                                shownC = shownC + 1
                                local hex = GetLedgerClassHex(ch.class)
                                GameTooltip:AddLine(string.format("  |c%s%s|r: %s", hex, tostring(ch.name), FormatProfitCompact(val)), 0.9, 0.95, 1)
                            end
                        end
                        if shownC == 0 then
                            GameTooltip:AddLine("  |cff888888No fresh AH-priced items in this category.|r", 0.7, 0.7, 0.7)
                        end
                    end
                    if type(d.topItems) == "table" and #d.topItems > 0 then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("|cffffd100Top Items (Bags + Bank):|r", 1, 0.85, 0.2)
                        for i = 1, math.min(5, #d.topItems) do
                            local ti = d.topItems[i]
                            GameTooltip:AddLine(string.format("  %s x%d — %s", tostring(ti.name), tonumber(ti.qty) or 0, FormatProfitCompact(ti.profit)), 0.9, 0.95, 1)
                        end
                    end
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            f.pRows[idx] = row
        end

        row._rData = rData
        row._matrixMeta = data
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if row.bg and row.bg.SetColorTexture then
            if rData.isTotal then
                row.bg:SetColorTexture(0.10, 0.22, 0.36, 0.92)
            else
                local rc = (idx % 2 == 0) and evenC or oddC
                row.bg:SetColorTexture(rc[1], rc[2], rc[3], rc[4])
            end
        end

        row.catTxt:SetText(rData.isTotal and ("|cffffd100" .. tostring(rData.label) .. "|r") or ("|cffffffff" .. tostring(rData.label) .. "|r"))

        if data.hasAnyFresh then
            row.staleSpan:Hide()
            for c = 1, 4 do
                local cell = row.charCells[c]
                local ch = pageChars[c]
                cell:Show()
                if ch then
                    local val = rData.isTotal and ch.totalProfit or (ch.byCat and ch.byCat[rData.key] or 0)
                    cell:SetText(FormatProfitCompact(val))
                else
                    cell:SetText("")
                end
            end
            row.allCell:Show()
            row.allCell:SetText(rData.isTotal
                and ("|cffffd100" .. FormatProfitCompact(rData.allCharsProfit) .. "|r")
                or FormatProfitCompact(rData.allCharsProfit))
        else
            for c = 1, 4 do row.charCells[c]:Hide() end
            row.allCell:Hide()
            row.staleSpan:SetText((rData.isTotal and "|cffff6655" or "|cffffaa44") .. MAX_PROFIT_STALE_PROMPT .. "|r")
            row.staleSpan:Show()
        end

        row:Show()
        curY = curY + 30
    end

    for i = #(data.rows or {}) + 1, #f.pRows do
        f.pRows[i]:Hide()
    end

    child:SetHeight(math.max(260, curY + 8))
    if f.pScroll and f.pScroll.UpdateScrollChildRect then
        pcall(f.pScroll.UpdateScrollChildRect, f.pScroll)
    end

    f.subtitle:SetText(string.format("Total Max Profit Matrix by Character (%d char(s) • %s) — Bags + Bank (<24h AH)", #chars, tostring(data.hubLabel)))
    if data.hasAnyFresh then
        f.totTxt:SetText(string.format("|cffffd100Total Max Profit (All %d Chars • %s):|r  %s   |cff88ccff(Gross AH: %s)|r",
            #chars, tostring(data.hubLabel), C.FormatMoney(data.grandTotalProfit), C.FormatMoney(data.grandTotalAHValue)))
    else
        f.totTxt:SetText(string.format("|cffff7755Total Max Profit (%s):|r  %s", tostring(data.hubLabel), MAX_PROFIT_STALE_PROMPT))
    end
end

function BS:RefreshGoldLedgerWindow()
    local f = BS.ledgerFrame
    if not f or not f.scrollChild then return end

    local isProfit = (BS.ledgerView == "profit")
    FitLedgerBtnText(f.goldTabBtn, isProfit and "Gold Balances" or "|cff00ff88Gold Balances|r")
    FitLedgerBtnText(f.profitTabBtn, isProfit and "|cff00ff88Total Max Profit|r" or "Total Max Profit")

    -- Toggle visibility cleanly between Gold Balances view and Total Max Profit Matrix view
    local function setVis(obj, show)
        if obj and obj.Show and obj.Hide then
            if show then obj:Show() else obj:Hide() end
        end
    end
    setVis(f.realmBtn, not isProfit)
    setVis(f.factionBtn, not isProfit)
    setVis(f.sortBtn, not isProfit)
    setVis(f.colHeader, not isProfit)
    setVis(f.scroll, not isProfit)

    setVis(f.hubBtn, isProfit)
    setVis(f.prevAltBtn, isProfit)
    setVis(f.pageLbl, isProfit)
    setVis(f.nextAltBtn, isProfit)
    setVis(f.profitBanner, isProfit)
    setVis(f.pColHeader, isProfit)
    setVis(f.pScroll, isProfit)

    if isProfit then
        RenderMaxProfitMatrixView(f)
        return
    end

    local curRealm, curFaction = NS:GetContextKeys()
    FitLedgerBtnText(f.realmBtn, BS.ledgerFilterRealm and ("|cff00ff00Realm: " .. tostring(curRealm) .. "|r") or "Realm: All Realms")
    FitLedgerBtnText(f.factionBtn, BS.ledgerFilterFaction and ("|cff00ff00Faction: " .. tostring(curFaction) .. "|r") or "Faction: All")
    FitLedgerBtnText(f.sortBtn, (BS.ledgerSortBy == "gold") and "Sort: Gold" or "Sort: Name")

    local ledger = (type(WOWEngineDB) == "table" and type(WOWEngineDB.goldLedger) == "table") and WOWEngineDB.goldLedger or {}
    local entries = {}
    local totalCopper = 0

    for charKey, data in pairs(ledger) do
        if type(data) == "table" then
            local cName, cRealm = string.match(tostring(charKey), "^(.-)%s+%-%s+(.+)$")
            cName = cName or tostring(charKey)
            cRealm = cRealm or tostring(curRealm or "")
            local cFaction = tostring(data.faction or "Neutral")
            local passRealm = (not BS.ledgerFilterRealm) or (string.lower(cRealm) == string.lower(tostring(curRealm or "")))
            local passFaction = (not BS.ledgerFilterFaction) or (string.lower(cFaction) == string.lower(tostring(curFaction or "")))
            if passRealm and passFaction then
                local copper = tonumber(data.copper) or 0
                totalCopper = totalCopper + copper
                table.insert(entries, {
                    key = tostring(charKey),
                    name = cName,
                    realm = cRealm,
                    faction = cFaction,
                    class = data.class or "UNKNOWN",
                    copper = copper,
                })
            end
        end
    end

    table.sort(entries, function(a, b)
        if BS.ledgerSortBy == "name" then
            return string.lower(a.name) < string.lower(b.name)
        end
        if a.copper ~= b.copper then return a.copper > b.copper end
        return string.lower(a.name) < string.lower(b.name)
    end)

    local child = f.scrollChild
    local curY = 2

    for idx, entry in ipairs(entries) do
        local row = f.rows[idx]
        if not row then
            row = CreateFrame("Frame", nil, child)
            row:SetHeight(28)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg

            local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nameTxt:SetPoint("LEFT", row, "LEFT", 8, 0)
            nameTxt:SetWidth(366)
            nameTxt:SetJustifyH("LEFT")
            if nameTxt.SetWordWrap then nameTxt:SetWordWrap(false) end
            if nameTxt.SetMaxLines then nameTxt:SetMaxLines(1) end
            row.nameTxt = nameTxt

            local bar = CreateFrame("Frame", nil, row)
            bar:SetSize(164, 16)
            bar:SetPoint("LEFT", row, "LEFT", 382, 0)
            local bBg = bar:CreateTexture(nil, "BACKGROUND")
            bBg:SetAllPoints(bar)
            row.barBg = bBg
            local barSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
            local bc = (barSpec and barSpec.barTrackColor) or { 0.03, 0.07, 0.15, 0.94 }
            if bBg.SetColorTexture then bBg:SetColorTexture(bc[1], bc[2], bc[3], bc[4]) end
            local bFill = bar:CreateTexture(nil, "ARTWORK")
            bFill:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
            bFill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 1)
            bFill:SetWidth(1)
            local bTxt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            bTxt:SetPoint("CENTER", bar, "CENTER", 0, 0)
            row.barFill = bFill
            row.barTxt = bTxt

            local goldTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            goldTxt:SetPoint("LEFT", row, "LEFT", 554, 0)
            goldTxt:SetWidth(166)
            goldTxt:SetJustifyH("RIGHT")
            if goldTxt.SetWordWrap then goldTxt:SetWordWrap(false) end
            row.goldTxt = goldTxt

            f.rows[idx] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if row.bg and row.bg.SetColorTexture then
            local spec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
            local evenC = (spec and spec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.58 }
            local oddC = (spec and spec.rowOddColor) or { 0.04, 0.10, 0.21, 0.32 }
            local rc = (idx % 2 == 0) and evenC or oddC
            row.bg:SetColorTexture(rc[1], rc[2], rc[3], rc[4])
        end
        if row.barBg and row.barBg.SetColorTexture then
            local spec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
            local bc = (spec and spec.barTrackColor) or { 0.03, 0.07, 0.15, 0.94 }
            row.barBg:SetColorTexture(bc[1], bc[2], bc[3], bc[4])
        end

        local cHex = GetLedgerClassHex(entry.class)
        local facTag = (entry.faction == "Horde" and "|cffff5555H|r") or (entry.faction == "Alliance" and "|cff4dc3ffA|r") or "|cffaaaaaaN|r"
        row.nameTxt:SetText(string.format("|c%s%s|r |cff888888(%s • %s)|r", cHex, entry.name, facTag, entry.realm))

        local pct = (totalCopper > 0) and math.floor(((entry.copper / totalCopper) * 100) + 0.5) or 0
        if entry.copper > 0 and totalCopper > 0 then
            row.barFill:Show()
            row.barFill:SetWidth(math.max(3, math.floor(162 * math.min(1, entry.copper / totalCopper))))
            if row.barFill.SetColorTexture then
                if pct >= 40 then
                    row.barFill:SetColorTexture(0.85, 0.68, 0.14, 0.92)
                else
                    row.barFill:SetColorTexture(0.14, 0.50, 0.82, 0.88)
                end
            end
            row.barTxt:SetText("|cffffffff" .. tostring(pct) .. "%|r")
        else
            row.barFill:Hide()
            row.barTxt:SetText("|cff6666660%|r")
        end

        row.goldTxt:SetText(C.FormatMoney(entry.copper))
        row:Show()
        curY = curY + 30
    end

    for i = #entries + 1, #f.rows do
        f.rows[i]:Hide()
    end

    child:SetHeight(math.max(240, curY + 8))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    f.subtitle:SetText(string.format("Cross-Character Gold Balances (%d character(s) shown) — /hordebank or /he ledger", #entries))
    f.totTxt:SetText(string.format("|cffffd100Total Wealth (%d chars):|r  %s", #entries, C.FormatMoney(totalCopper)))
end
