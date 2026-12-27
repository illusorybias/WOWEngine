local addonName, NS = ...
NS.BagRouter = {}
local BR = NS.BagRouter
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

BR.isBankOpen = false
BR._bankInteractionActive = false
BR._bankFrameHooked = false

local function SafeIsFrameShown(f)
    if type(f) ~= "table" then return false end
    if type(f.IsForbidden) == "function" then
        local okF, forb = pcall(f.IsForbidden, f)
        if okF and forb then return false end
    end
    if type(f.IsShown) == "function" then
        local okS, shown = pcall(f.IsShown, f)
        return okS and shown == true
    end
    return false
end

local function IsPlayerAtBank()
    if BR.isBankOpen == true
        or BR._bankInteractionActive == true
        or SafeIsFrameShown(BankFrame)
        or SafeIsFrameShown(BankSlotsFrame)
        or (NS and NS.BankSorter and NS.BankSorter.isBankOpen == true) then
        return true
    end
    return false
end

-- FU-088: Multi-profession specialty bag eligibility map (WoW: Forever 1.60.1)
local SPECIALTY_PROF_MAP = {
    herb        = { "Herbalism", "Alchemy" },
    enchanting  = { "Enchanting" },
    mining      = { "Mining", "Blacksmithing", "Engineering" },
    leather     = { "Skinning", "Leatherworking" },
    engineering = { "Engineering" },
}

local function CharacterMatchesSpecialtyBag(charInfo, bagType)
    local reqList = SPECIALTY_PROF_MAP[bagType]
    if type(reqList) ~= "table" then return true end
    local profs = type(charInfo) == "table" and charInfo.professions or nil
    if type(profs) ~= "table" then return false end
    for _, reqProf in ipairs(reqList) do
        if profs[reqProf] ~= nil then
            return true
        end
    end
    return false
end

local bagTip = nil
local function GetBagTooltip()
    if not bagTip then
        bagTip = CreateFrame("GameTooltip", "WOWEngineBagScanTooltip", nil, "GameTooltipTemplate")
        bagTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return bagTip
end

-- Extract numeric slot count and optional bag-type hint (e.g. "16 Slot Reagent Bag", "12 Slot Quiver", "16 Slot Herb Bag")
local function DetectBagTypeFromText(txt)
    if type(txt) ~= "string" or txt == "" then return nil end
    local low = string.lower(txt)
    if string.find(low, "reagent", 1, true) then return "reagent" end
    if string.find(low, "quiver", 1, true) or string.find(low, "ammo", 1, true) or string.find(low, "bandolier", 1, true) then return "quiver" end
    if string.find(low, "soul", 1, true) then return "soul" end
    if string.find(low, "herb", 1, true) then return "herb" end
    if string.find(low, "enchant", 1, true) then return "enchanting" end
    if string.find(low, "engineer", 1, true) then return "engineering" end
    if string.find(low, "mining", 1, true) then return "mining" end
    if string.find(low, "skinning", 1, true) or string.find(low, "leatherworking", 1, true) or string.find(low, "leatherwork", 1, true)
        or string.find(low, "trapper", 1, true) or string.find(low, "many hides", 1, true) then
        return "leather"
    end
    return nil
end

local function ParseSlotCountFromTooltip(bag, slot, itemLink)
    local function scanLines(lines)
        local foundSlots, foundHint = nil, nil
        for _, line in ipairs(lines) do
            local t = (type(line) == "table") and line.leftText or line
            if type(t) == "string" and not C.IsSecret(t) then
                local num = string.match(t, "(%d+)%s+[Ss]lot")
                if num then
                    foundSlots = tonumber(num)
                    foundHint = DetectBagTypeFromText(t)
                    return foundSlots, foundHint
                end
            end
        end
        return nil, nil
    end

    if bag ~= nil and slot ~= nil and C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local tipData = C_TooltipInfo.GetBagItem(bag, slot)
        if tipData and tipData.lines then
            local s, h = scanLines(tipData.lines)
            if s then return s, h end
        end
    end

    if itemLink and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local tipData = C_TooltipInfo.GetHyperlink(itemLink)
        if tipData and tipData.lines then
            local s, h = scanLines(tipData.lines)
            if s then return s, h end
        end
    end

    local tip = GetBagTooltip()
    tip:ClearLines()
    if bag ~= nil and slot ~= nil then
        tip:SetBagItem(bag, slot)
    elseif itemLink then
        tip:SetHyperlink(itemLink)
    else
        return nil, nil
    end

    for i = 2, tip:NumLines() do
        local left = _G["WOWEngineBagScanTooltipTextLeft" .. i]
        if left then
            local text = left:GetText()
            if text and not C.IsSecret(text) then
                local num = string.match(text, "(%d+)%s+[Ss]lot")
                if num then
                    return tonumber(num), DetectBagTypeFromText(text)
                end
            end
        end
    end
    return nil, nil
end

-- Classify a bag item into { isBag, bagType, slots, name }
function BR:InspectBagItem(itemLink, itemID, bag, slot)
    if not itemLink then return nil end
    local itemName, _, _, _, _, itemType, itemSubType, _, itemEquipLoc, _, _, classID, subClassID = C.GetItemInfo(itemLink)
    if classID == nil or itemEquipLoc == nil or itemEquipLoc == "" then
        local _, instType, instSubType, instEquipLoc, _, instClassID, instSubClassID = C.GetItemInfoInstant(itemLink or itemID)
        itemType = itemType or instType
        itemSubType = itemSubType or instSubType
        if not itemEquipLoc or itemEquipLoc == "" then itemEquipLoc = instEquipLoc end
        if classID == nil then classID = instClassID end
        if subClassID == nil then subClassID = instSubClassID end
    end
    itemName = itemName or C.ExtractItemName(itemLink)
    if not itemName then return nil end

    local containerClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
    local quiverClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11
    local isContainer = (classID == containerClassID) or (itemEquipLoc == "INVTYPE_BAG") or (itemType == "Container") or (itemType == "Bag")
    local isQuiver = (classID == quiverClassID) or (itemEquipLoc == "INVTYPE_QUIVER") or (itemType == "Quiver")
    if not isContainer and not isQuiver then
        return nil
    end

    local slots, tipTypeHint = ParseSlotCountFromTooltip(bag, slot, itemLink)
    if not slots or slots <= 0 then
        return nil
    end

    local lowName = string.lower(itemName)
    local lowSub = string.lower(tostring(itemSubType or ""))
    local bagType = "regular"

    -- Check authoritative WoW item class / subclass FIRST so regular bags like
    -- "Blue Leather Bag", "Red Leather Bag", "Brown Leather Bag" (subClassID == 0)
    -- are never misclassified as Leatherworking specialty bags, while still detecting
    -- custom WoW: Forever 1.60.1 Reagent & Skinning/LW bags via tooltip/subtype/name.
    if isQuiver then
        bagType = "quiver"
    elseif classID == containerClassID and subClassID ~= nil then
        if subClassID == 1 then
            bagType = "soul"
        elseif subClassID == 2 then
            bagType = "herb"
        elseif subClassID == 3 then
            bagType = "enchanting"
        elseif subClassID == 4 then
            bagType = "engineering"
        elseif subClassID == 6 then
            bagType = "mining"
        elseif subClassID == 7 then
            bagType = "leather"
        elseif subClassID == 11 then
            bagType = "reagent"
        else
            -- Handle Forever 1.60.1 custom Reagent / Skinning / Specialty bags that use subClassID 0 or custom values
            bagType = tipTypeHint or DetectBagTypeFromText(lowSub) or DetectBagTypeFromText(lowName) or "regular"
        end
    else
        bagType = tipTypeHint or DetectBagTypeFromText(lowSub) or DetectBagTypeFromText(lowName) or "regular"
    end

    return {
        isBag = true,
        bagType = bagType,
        slots = slots,
        name = itemName,
        itemID = itemID,
    }
end

local function IsSpecialtyTradeBag(bagType)
    return SPECIALTY_PROF_MAP[bagType] ~= nil
end

-- Detect whether an equipped bag slot (or bag itemLink) is Soulbound / Bind on Pickup
local function InspectBagBinding(invSlot, itemLink)
    local isSoulbound = false
    local isBoP = false

    local function checkLine(txt)
        if type(txt) ~= "string" or txt == "" or C.IsSecret(txt) then return end
        local low = string.lower(txt)
        if string.find(low, "soulbound", 1, true)
            or string.find(low, "binds to blizzard account", 1, true)
            or string.find(low, "account bound", 1, true)
            or string.find(low, "warbound", 1, true) then
            isSoulbound = true
        end
        if string.find(low, "binds when picked up", 1, true) then
            isBoP = true
            isSoulbound = true
        end
    end

    if invSlot and C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local ok, tipData = pcall(C_TooltipInfo.GetInventoryItem, "player", invSlot)
        if ok and tipData and tipData.lines then
            for _, line in ipairs(tipData.lines) do
                checkLine(line.leftText)
            end
            return isSoulbound, isBoP
        end
    end

    if itemLink and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, tipData = pcall(C_TooltipInfo.GetHyperlink, itemLink)
        if ok and tipData and tipData.lines then
            for _, line in ipairs(tipData.lines) do
                checkLine(line.leftText)
            end
            if isSoulbound or isBoP then
                return isSoulbound, isBoP
            end
        end
    end

    local tip = GetBagTooltip()
    tip:ClearLines()
    local setOk = false
    if invSlot and tip.SetInventoryItem then
        local ok = pcall(tip.SetInventoryItem, tip, "player", invSlot)
        if ok then setOk = true end
    end
    if not setOk and itemLink and tip.SetHyperlink then
        pcall(tip.SetHyperlink, tip, itemLink)
    end
    for i = 2, math.min(tip:NumLines() or 0, 8) do
        local left = _G["WOWEngineBagScanTooltipTextLeft" .. i]
        if left and left.GetText then
            checkLine(left:GetText())
        end
    end
    return isSoulbound, isBoP
end

-- Compute standard 4-bag inventory total (Bags 1-4 ONLY, excluding Slot 5 Reagent Bag).
-- Always sums equippedBags[1..4] so both live scans and older SavedVariables stay accurate.
local function ComputeStandardInvBagSlots(info)
    if type(info) ~= "table" then return 0, 0 end
    local bags = info.equippedBags
    if type(bags) ~= "table" then
        return tonumber(info.totalBagSlots) or 0, tonumber(info.reagentBagSlots) or 0
    end
    local stdTotal = 0
    for i = 1, 4 do
        local s = bags[i]
        if type(s) == "table" then
            stdTotal = stdTotal + (tonumber(s.slots) or 0)
        end
    end
    local reagentSlots = (type(bags[5]) == "table" and tonumber(bags[5].slots)) or 0
    return stdTotal, reagentSlots
end

-- Scan currently equipped bags (slots 1..4, plus slot 5 if Reagent Bag slot exists) and save to roster
function BR:ScanCurrentPlayerBags()
    local roster = NS:GetActiveRoster()
    local name = C.GetPlayerName()
    if not name or not roster[name] then return end

    local entry = roster[name]
    local equipped = {}
    local totalRegular = 0
    local totalAll = 0

    local function resolveBagInvSlot(bagID)
        if C_Container and C_Container.ContainerIDToInventoryID then
            local ok, id = pcall(C_Container.ContainerIDToInventoryID, bagID)
            if ok and id then return id end
        elseif ContainerIDToInventoryID then
            local ok, id = pcall(ContainerIDToInventoryID, bagID)
            if ok and id then return id end
        end
        return nil
    end

    for bagID = 1, 4 do
        local numSlots = C.GetContainerNumSlots(bagID) or 0
        local invSlot = resolveBagInvSlot(bagID)
        local link = invSlot and GetInventoryItemLink and GetInventoryItemLink("player", invSlot) or nil
        local bType = "empty"
        local bagName = nil
        local itemID = nil
        local isSB, isBoP = false, false
        if numSlots > 0 then
            bType = "regular"
            if link then
                itemID = C.ExtractItemID(link)
                bagName = C.ExtractItemName(link)
                local info = BR:InspectBagItem(link, itemID, nil, nil)
                if info then
                    if info.bagType then bType = info.bagType end
                    if info.name then bagName = info.name end
                end
                isSB, isBoP = InspectBagBinding(invSlot, link)
            end
        end

        equipped[bagID] = {
            slots = numSlots,
            bagType = bType,
            name = bagName,
            itemID = itemID,
            isSoulbound = isSB,
            isBoP = isBoP,
        }
        totalAll = totalAll + numSlots
        if bType ~= "quiver" then
            totalRegular = totalRegular + numSlots
        end
    end

    -- Optional Reagent Bag slot (bag 5 on WoW Forever)
    local rSlots = C.GetContainerNumSlots(5) or 0
    local rInvSlot = resolveBagInvSlot(5)
    local rLink = rInvSlot and GetInventoryItemLink and GetInventoryItemLink("player", rInvSlot) or nil
    if rSlots > 0 then
        local rItemID = rLink and C.ExtractItemID(rLink) or nil
        local rName = rLink and C.ExtractItemName(rLink) or "Reagent Bag"
        local rSB, rBoP = InspectBagBinding(rInvSlot, rLink)
        equipped[5] = {
            slots = rSlots,
            bagType = "reagent",
            name = rName,
            itemID = rItemID,
            isSoulbound = rSB,
            isBoP = rBoP,
        }
    else
        equipped[5] = { slots = 0, bagType = "reagent", name = nil, isSoulbound = false, isBoP = false }
    end

    entry.equippedBags = equipped
    entry.totalBagSlots = totalAll -- Strictly Bags 1-4 (standard inventory capacity / 64)
    entry.regularBagSlots = totalRegular
    entry.reagentBagSlots = rSlots

    -- Sync cached bank bag data onto roster entry (or refresh live when at Bank)
    if IsPlayerAtBank() then
        pcall(BR.ScanCurrentPlayerBankBags, BR, true)
    else
        local cachedBank = BR:GetCachedBankData(name, entry)
        if type(cachedBank) == "table" then
            entry.bankBags = cachedBank
        end
    end
end

-- Normalize and validate a cached bank snapshot so Vault (48-slot 8x6 on Forever), B1..B8,
-- unlocked counts, and total capacity always reconcile 1:1 (and stale 0/0 or legacy shifted snapshots are sanitized).
local FOREVER_BANK_VAULT_SLOTS = (C and tonumber(C.FOREVER_BANK_VAULT_SLOTS)) or 48
local FOREVER_BANK_VAULT_ITEM_ID = (C and tonumber(C.FOREVER_BANK_VAULT_ITEM_ID)) or 242709

local function IsForeverVaultTabBag(entry)
    if type(entry) ~= "table" then return false end
    local sl = tonumber(entry.slots) or 0
    if sl >= FOREVER_BANK_VAULT_SLOTS then return true end
    local iid = tonumber(entry.itemID)
    if iid and iid == FOREVER_BANK_VAULT_ITEM_ID then return true end
    local nm = type(entry.name) == "string" and string.lower(entry.name) or ""
    if nm ~= "" and (string.find(nm, "character bank tab bag", 1, true) or string.find(nm, "(dnt)", 1, true)) then
        return true
    end
    return false
end

local function NormalizeBankData(bankData)
    if type(bankData) ~= "table" then return nil end

    local baseBankID, _, clientMaxBank = C.GetBankBagIDRange()
    local reagentBagID = (type(C.GetReagentBagContainerID) == "function" and C.GetReagentBagContainerID()) or nil
    local maxSlots = math.max(tonumber(bankData.maxBankSlots) or 8, tonumber(clientMaxBank) or 8)
    if maxSlots < 6 then maxSlots = 6 end
    if maxSlots > 8 then maxSlots = 8 end

    local rawBaseSlots = tonumber(bankData.baseBankSlots) or 0
    local baseSlots = rawBaseSlots
    local baseFree = tonumber(bankData.baseBankFree) or 0
    local rawBaseUsed = tonumber(bankData.baseBankUsed)
    local rawSlots = (type(bankData.slots) == "table") and bankData.slots or {}
    local purchased = tonumber(bankData.purchasedSlots) or 0
    if purchased < 0 then purchased = 0 end

    -- ERR-032 / v1.60.23-beta.2: Unconditionally sanitize any cached SavedVariables snapshot
    -- where the 48-slot Bank Vault or Slot 5 Reagent Bag leaked into B1 (regardless of bankSchemaRev or baseSlots),
    -- shifting B1..B8 left and auto-healing every cached alt immediately on /reload without needing a Bank visit.
    -- WoW: Forever 1.60.1 has NO equippable 48-slot bank bag (48 = default 8x6 Bank Vault).
    local schemaRev = tonumber(bankData.bankSchemaRev) or 0
    if type(rawSlots[1]) == "table" then
        local s1 = rawSlots[1]
        local s1Slots = tonumber(s1.slots) or 0
        local s1BagID = tonumber(s1.bagID)
        local isLeakedVault48 = IsForeverVaultTabBag(s1)
        local isLeakedReagent = (reagentBagID ~= nil and s1BagID ~= nil and s1BagID == reagentBagID)
        if isLeakedVault48 or isLeakedReagent then
            if isLeakedVault48 and (rawBaseSlots < FOREVER_BANK_VAULT_SLOTS or ((rawBaseUsed or 0) == 0 and (tonumber(s1.usedSlots) or 0) > 0)) then
                baseSlots = math.max(FOREVER_BANK_VAULT_SLOTS, s1Slots)
                local s1Free = tonumber(s1.freeSlots)
                if s1Free and s1Free >= 0 and s1Free <= baseSlots then
                    baseFree = s1Free
                    rawBaseUsed = math.max(0, baseSlots - baseFree)
                end
            end
            local shifted = {}
            for idx = 1, maxSlots - 1 do
                shifted[idx] = rawSlots[idx + 1]
            end
            rawSlots = shifted
            if purchased > 0 then
                purchased = math.max(0, purchased - 1)
            end
        end
    end

    -- Permanent WoW: Forever (1.60.1) lock: base Bank Vault (-1) is ALWAYS 48 slots (never Classic 24/28/32).
    if baseSlots > 0 and baseSlots < FOREVER_BANK_VAULT_SLOTS then
        local prevUsed = (rawBaseUsed and rawBaseUsed >= 0) and rawBaseUsed or math.max(0, baseSlots - math.max(0, baseFree))
        baseSlots = FOREVER_BANK_VAULT_SLOTS
        baseFree = math.max(0, baseSlots - math.min(baseSlots, prevUsed))
    end

    if baseFree < 0 then baseFree = 0 end
    if baseSlots > 0 and baseFree > baseSlots then baseFree = baseSlots end
    local baseUsed = math.max(0, baseSlots - baseFree)

    for idx = 1, maxSlots do
        local s = rawSlots[idx]
        if type(s) == "table" then
            local sl = tonumber(s.slots) or 0
            local bid = tonumber(s.bagID)
            local invalidBag = IsForeverVaultTabBag(s)
                or (bid ~= nil and (bid == baseBankID or (reagentBagID ~= nil and bid == reagentBagID)))
            if not invalidBag and (sl > 0 or s.purchased == true) then
                if idx > purchased then purchased = idx end
            end
        end
    end
    if purchased > maxSlots then purchased = maxSlots end

    local normSlots = {}
    local seenBagIDs = {}
    local bagTotal = 0
    local bagFree = 0
    local bagUsed = 0
    local equippedCount = 0

    for idx = 1, maxSlots do
        local s = rawSlots[idx]
        local isPurchased = (idx <= purchased)
        local bid = (type(s) == "table" and tonumber(s.bagID)) or nil
        local isDupOrInvalid = (type(s) == "table" and IsForeverVaultTabBag(s))
            or ((bid ~= nil) and (bid == baseBankID or (reagentBagID ~= nil and bid == reagentBagID) or seenBagIDs[bid] == true))
        if not isPurchased then
            normSlots[idx] = {
                slotIdx = idx,
                bagID = (not isDupOrInvalid) and bid or nil,
                purchased = false,
                slots = 0,
                freeSlots = 0,
                usedSlots = 0,
                bagType = "locked",
                name = nil,
                itemID = nil,
                isSoulbound = false,
                isBoP = false,
            }
        else
            local sl = (not isDupOrInvalid and type(s) == "table" and tonumber(s.slots)) or 0
            if sl < 0 then sl = 0 end
            local fr = (not isDupOrInvalid and type(s) == "table" and tonumber(s.freeSlots)) or 0
            if fr < 0 then fr = 0 end
            if sl > 0 and fr > sl then fr = sl end
            local us = math.max(0, sl - fr)
            local bType = (sl > 0) and ((type(s) == "table" and tostring(s.bagType or "regular")) or "regular") or "empty"
            if sl > 0 and (bType == "empty" or bType == "locked") then
                bType = "regular"
            end
            if sl > 0 then
                if bid ~= nil then seenBagIDs[bid] = true end
                equippedCount = equippedCount + 1
                bagTotal = bagTotal + sl
                bagFree = bagFree + fr
                bagUsed = bagUsed + us
            end
            normSlots[idx] = {
                slotIdx = idx,
                bagID = (not isDupOrInvalid) and bid or nil,
                purchased = true,
                slots = sl,
                freeSlots = fr,
                usedSlots = us,
                bagType = bType,
                name = (sl > 0 and type(s) == "table" and type(s.name) == "string" and s.name ~= "") and s.name or nil,
                itemID = (sl > 0 and type(s) == "table") and s.itemID or nil,
                isSoulbound = (sl > 0 and type(s) == "table" and s.isSoulbound == true) or false,
                isBoP = (sl > 0 and type(s) == "table" and s.isBoP == true) or false,
            }
        end
    end

    -- Reject corrupted all-zero snapshots (e.g. if scanned after BankFrame had already closed)
    if baseSlots <= 0 and bagTotal <= 0 then
        return nil
    end

    local totCap = baseSlots + bagTotal
    local totFree = baseFree + bagFree
    local totUsed = math.max(0, totCap - totFree)

    return {
        bankSchemaRev = math.max(schemaRev, 5),
        purchasedSlots = purchased,
        maxBankSlots = maxSlots,
        isFull = (purchased >= maxSlots) or (bankData.isFull == true),
        equippedCount = equippedCount,
        baseBankSlots = baseSlots,
        baseBankFree = baseFree,
        baseBankUsed = baseUsed,
        bagSlotsTotal = bagTotal,
        bagSlotsFree = bagFree,
        bagSlotsUsed = bagUsed,
        totalBankCapacity = totCap,
        totalBankFree = totFree,
        totalBankUsed = totUsed,
        slots = normSlots,
        scannedAt = tonumber(bankData.scannedAt) or 0,
    }
end

-- Retrieve cached bank bag snapshot from WOWEngineDB.bankBagsByRealm (or roster entry fallback)
function BR:GetCachedBankData(charName, rosterInfo)
    local db = (NS and type(NS.GetBankBagsDB) == "function") and NS:GetBankBagsDB() or nil
    local fromDB = nil
    if type(db) == "table" and type(charName) == "string" and charName ~= "" then
        if type(db[charName]) == "table" then
            fromDB = db[charName]
        else
            local low = string.lower(charName)
            for k, v in pairs(db) do
                if type(k) == "string" and string.lower(k) == low and type(v) == "table" then
                    fromDB = v
                    break
                end
            end
        end
    end
    local fromRoster = (type(rosterInfo) == "table" and type(rosterInfo.bankBags) == "table") and rosterInfo.bankBags or nil
    local normDB = NormalizeBankData(fromDB)
    local normRoster = NormalizeBankData(fromRoster)
    if normDB and normRoster then
        return ((normDB.scannedAt or 0) >= (normRoster.scannedAt or 0)) and normDB or normRoster
    end
    return normDB or normRoster
end

-- Direct named BankSlotsFrame button fallback (zero UIParent tree walk) when GetNumBankSlots lags
local function ProbeNativeBankPurchasedSlots(maxBankSlots)
    local count = 0
    if type(BankSlotsFrame) == "table" and SafeIsFrameShown(BankSlotsFrame) then
        for i = 1, maxBankSlots do
            local btn = BankSlotsFrame["Bag" .. tostring(i)]
            if type(btn) == "table" then
                if btn.isPurchaseable == false then
                    if i > count then count = i end
                elseif btn.tooltipText and BANK_BAG and btn.tooltipText == BANK_BAG then
                    if i > count then count = i end
                end
            end
        end
    end
    return count
end

-- Scan live Bank Vault (-1, 48-slot 8x6 on Forever) and Bank Bag Slots (B1..B8 mapped 1:1 via C.GetBankBagSlotInfo)
-- Only runs while at the Bank and never overwrites cached SavedVariables with empty/closed-bank zeros.
function BR:ScanCurrentPlayerBankBags(forceAtBank)
    if not (forceAtBank or IsPlayerAtBank()) then return nil end

    local name = C.GetPlayerName()
    if not name or name == "" then return nil end

    local baseBankID, firstBankBag, defaultMaxBank = C.GetBankBagIDRange()
    local reagentBagID = (type(C.GetReagentBagContainerID) == "function" and C.GetReagentBagContainerID()) or nil
    local rawBaseSlots = C.GetContainerNumSlots(baseBankID) or 0
    local baseSlots = rawBaseSlots
    local baseFree = (baseSlots > 0) and (C.GetContainerNumFreeSlots(baseBankID) or 0) or 0
    -- Permanent WoW: Forever (1.60.1) lock: base Bank Vault (-1) is ALWAYS 48 slots (8x6), never Classic 24/28/32.
    if baseSlots > 0 and baseSlots < FOREVER_BANK_VAULT_SLOTS then
        local liveUsed = 0
        for s = 1, FOREVER_BANK_VAULT_SLOTS do
            if C.GetContainerItemID(baseBankID, s) or C.GetContainerItemLink(baseBankID, s) then
                liveUsed = liveUsed + 1
            end
        end
        baseSlots = FOREVER_BANK_VAULT_SLOTS
        baseFree = math.max(0, FOREVER_BANK_VAULT_SLOTS - liveUsed)
    end
    local baseUsed = math.max(0, baseSlots - baseFree)

    local purchasedSlots, isFull = C.GetNumBankSlots()
    local maxBankSlots = defaultMaxBank
    if isFull and purchasedSlots > 0 then
        maxBankSlots = purchasedSlots
    elseif purchasedSlots > maxBankSlots then
        maxBankSlots = purchasedSlots
    end
    if maxBankSlots < 6 then maxBankSlots = 6 end
    if maxBankSlots > 8 then maxBankSlots = 8 end

    local nativePurchased = ProbeNativeBankPurchasedSlots(maxBankSlots)
    local highestEquippedSlot = 0
    local probed = {}
    local seenBagIDs = {}
    local seenInvSlots = {}
    local anyBagData = false

    -- Probe 1..(maxBankSlots + 1) so if slot 1 is WoW: Forever's hidden 48-slot Character Bank Tab Bag (DNT) (item 242709, bagID 6),
    -- shifting left preserves all 8 real purchasable bank bag slots (B1..B8 -> bagIDs 7..14).
    local probeCount = maxBankSlots + 1
    for slotIdx = 1, probeCount do
        local bagID, invSlot = nil, nil
        if type(C.GetBankBagSlotInfo) == "function" then
            bagID, invSlot = C.GetBankBagSlotInfo(slotIdx)
        else
            bagID = firstBankBag + slotIdx - 1
            invSlot = C.ContainerIDToInventoryID(bagID)
        end

        local invalidOrDup = (bagID ~= nil and (bagID == baseBankID or bagID <= 4 or (reagentBagID ~= nil and bagID == reagentBagID) or seenBagIDs[bagID]))
            or (invSlot ~= nil and seenInvSlots[invSlot])

        local numSlots = 0
        local freeSlots = 0
        local link = nil
        local bType = "empty"
        local bagName = nil
        local itemID = nil
        local isSB, isBoP = false, false
        local isValidBagItem = false

        if not invalidOrDup then
            if bagID ~= nil then seenBagIDs[bagID] = true end
            if invSlot ~= nil then seenInvSlots[invSlot] = true end

            numSlots = (bagID and (C.GetContainerNumSlots(bagID) or 0)) or 0
            freeSlots = (numSlots > 0 and bagID) and (C.GetContainerNumFreeSlots(bagID) or 0) or 0
            if invSlot and type(GetInventoryItemLink) == "function" then
                local okL, l = pcall(GetInventoryItemLink, "player", invSlot)
                if okL and type(l) == "string" and l ~= "" then link = l end
            end

            if link then
                itemID = C.ExtractItemID(link)
                bagName = C.ExtractItemName(link)
                local info = BR:InspectBagItem(link, itemID, nil, nil)
                if info then
                    isValidBagItem = true
                    if info.bagType then bType = info.bagType end
                    if info.name then bagName = info.name end
                    local infoSlots = tonumber(info.slots) or 0
                    if infoSlots > 0 and (numSlots <= 0 or (numSlots >= FOREVER_BANK_VAULT_SLOTS and infoSlots < FOREVER_BANK_VAULT_SLOTS)) then
                        numSlots = infoSlots
                        if freeSlots > numSlots then freeSlots = numSlots end
                    end
                end
                isSB, isBoP = InspectBagBinding(invSlot, link)
            end

            if numSlots > 0 or link ~= nil then
                anyBagData = true
                if slotIdx <= maxBankSlots then
                    highestEquippedSlot = slotIdx
                end
                if bType == "empty" then bType = "regular" end
            end
        end

        probed[slotIdx] = {
            slotIdx = slotIdx,
            bagID = (not invalidOrDup) and bagID or nil,
            invSlot = (not invalidOrDup) and invSlot or nil,
            slots = numSlots,
            freeSlots = freeSlots,
            usedSlots = math.max(0, numSlots - freeSlots),
            bagType = bType,
            name = bagName,
            itemID = itemID,
            isSoulbound = isSB,
            isBoP = isBoP,
            isValidBagItem = isValidBagItem,
            hasEquip = (numSlots > 0 or link ~= nil),
        }
    end

    -- ERR-032 / ERR-056: On WoW: Forever 1.60.1, the 48-slot Bank Vault is backed by hidden item 242709
    -- ("Character Bank Tab Bag (DNT)") in bagID 6 (BankBag_1), while real equippable Bank Bags B1..B8 live in bagIDs 7..14.
    -- Always promote that hidden 48-slot Vault tab's live capacity/free count into Vault and shift B1..B8 left!
    if type(probed[1]) == "table" and IsForeverVaultTabBag(probed[1]) then
        baseSlots = math.max(FOREVER_BANK_VAULT_SLOTS, tonumber(probed[1].slots) or FOREVER_BANK_VAULT_SLOTS)
        baseFree = math.min(baseSlots, math.max(0, tonumber(probed[1].freeSlots) or 0))
        baseUsed = math.max(0, baseSlots - baseFree)
        local shifted = {}
        highestEquippedSlot = 0
        for idx = 1, maxBankSlots do
            local src = probed[idx + 1]
            if src then
                src.slotIdx = idx
                shifted[idx] = src
                if src.hasEquip and not IsForeverVaultTabBag(src) then highestEquippedSlot = idx end
            else
                shifted[idx] = {
                    slotIdx = idx, bagID = nil, invSlot = nil, slots = 0, freeSlots = 0, usedSlots = 0,
                    bagType = "empty", name = nil, itemID = nil, isSoulbound = false, isBoP = false,
                    isValidBagItem = false, hasEquip = false,
                }
            end
        end
        probed = shifted
    end

    -- Guard: if Bank is actually closed / not populated yet, never wipe cached SavedVariables
    if baseSlots <= 0 and not anyBagData then
        return nil
    end

    local effectivePurchased = math.max(purchasedSlots, nativePurchased, highestEquippedSlot)
    if effectivePurchased > maxBankSlots then effectivePurchased = maxBankSlots end

    local slotsTbl = {}
    local bagSlotsTotal = 0
    local bagSlotsFree = 0
    local bagSlotsUsed = 0
    local equippedCount = 0

    for slotIdx = 1, maxBankSlots do
        local p = probed[slotIdx]
        local isPurchased = (slotIdx <= effectivePurchased)
        if not isPurchased then
            slotsTbl[slotIdx] = {
                slotIdx = slotIdx,
                bagID = p.bagID,
                purchased = false,
                slots = 0,
                freeSlots = 0,
                usedSlots = 0,
                bagType = "locked",
                name = nil,
                itemID = nil,
                isSoulbound = false,
                isBoP = false,
            }
        else
            local sl = p.slots or 0
            -- Hard guard: WoW: Forever 1.60.1 has no >=48-slot equippable bank bag; never write hidden Vault tab into B1..B8.
            if IsForeverVaultTabBag(p) then
                sl = 0
            end
            local fr = (sl > 0) and math.min(sl, math.max(0, p.freeSlots or 0)) or 0
            local us = math.max(0, sl - fr)
            if sl > 0 then
                equippedCount = equippedCount + 1
                bagSlotsTotal = bagSlotsTotal + sl
                bagSlotsFree = bagSlotsFree + fr
                bagSlotsUsed = bagSlotsUsed + us
            end
            slotsTbl[slotIdx] = {
                slotIdx = slotIdx,
                bagID = p.bagID,
                purchased = true,
                slots = sl,
                freeSlots = fr,
                usedSlots = us,
                bagType = (sl > 0) and (p.bagType or "regular") or "empty",
                name = (sl > 0) and p.name or nil,
                itemID = (sl > 0) and p.itemID or nil,
                isSoulbound = (sl > 0) and (p.isSoulbound == true) or false,
                isBoP = (sl > 0) and (p.isBoP == true) or false,
            }
        end
    end

    local db = (NS and type(NS.GetBankBagsDB) == "function") and NS:GetBankBagsDB() or nil
    local prevTs = 0
    if type(db) == "table" then
        local lowName = string.lower(name)
        for k, v in pairs(db) do
            if type(k) == "string" and string.lower(k) == lowName then
                if type(v) == "table" and tonumber(v.scannedAt) and tonumber(v.scannedAt) > prevTs then
                    prevTs = tonumber(v.scannedAt)
                end
                if k ~= name then
                    db[k] = nil
                end
            end
        end
    end
    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or nil
    if type(roster) == "table" and type(roster[name]) == "table" and type(roster[name].bankBags) == "table" then
        local rTs = tonumber(roster[name].bankBags.scannedAt) or 0
        if rTs > prevTs then prevTs = rTs end
    end
    local nowTs = (type(time) == "function" and time()) or 0
    local nextTs = (nowTs > prevTs) and nowTs or (prevTs + 1)

    local snap = {
        bankSchemaRev = 5,
        purchasedSlots = effectivePurchased,
        maxBankSlots = maxBankSlots,
        isFull = (isFull == true) or (effectivePurchased >= maxBankSlots),
        equippedCount = equippedCount,
        baseBankSlots = baseSlots,
        baseBankFree = baseFree,
        baseBankUsed = baseUsed,
        bagSlotsTotal = bagSlotsTotal,
        bagSlotsFree = bagSlotsFree,
        bagSlotsUsed = bagSlotsUsed,
        totalBankCapacity = baseSlots + bagSlotsTotal,
        totalBankFree = baseFree + bagSlotsFree,
        totalBankUsed = math.max(0, (baseSlots + bagSlotsTotal) - (baseFree + bagSlotsFree)),
        slots = slotsTbl,
        scannedAt = nextTs,
    }

    if type(db) == "table" then
        db[name] = snap
    end
    if type(roster) == "table" and type(roster[name]) == "table" then
        roster[name].bankBags = snap
    end
    return snap
end

-- Check whether a candidate character can equip/upgrade from `bagInfo` in Inventory slots (1..4 + Reagent 5).
-- Returns: (canUpgrade, slotGain, targetSlotIndex, currentSlotSize)
function BR:EvaluateUpgradeForChar(charInfo, bagInfo, overrideBags)
    if not charInfo or not bagInfo or not bagInfo.slots then return false, 0, nil, 0 end
    local bags = overrideBags or charInfo.equippedBags
    -- Never assume unscanned characters have 4 empty slots! Require either live login scan or Altoholic/DataStore_Containers data.
    if type(bags) ~= "table" then
        return false, 0, nil, 0
    end

    local charClass = string.upper(charInfo.class or "")
    local isHunter = (charClass == "HUNTER")
    local newType = bagInfo.bagType
    local newSlots = bagInfo.slots

    -- 1. Quiver / Ammo Pouch: Hunters ONLY (upgrades smaller quiver or fills an empty slot if no quiver yet)
    if newType == "quiver" then
        if not isHunter then return false, 0, nil, 0 end
        local existingQuiverIdx = nil
        local emptyIdx = nil
        for i = 1, 4 do
            local s = bags[i] or { slots = 0, bagType = "empty" }
            if s.bagType == "quiver" then
                existingQuiverIdx = i
            elseif s.slots == 0 and not emptyIdx then
                emptyIdx = i
            end
        end
        if existingQuiverIdx then
            local cur = bags[existingQuiverIdx].slots or 0
            if newSlots > cur then
                return true, (newSlots - cur), existingQuiverIdx, cur
            end
            return false, 0, nil, 0
        elseif emptyIdx then
            return true, newSlots, emptyIdx, 0
        end
        return false, 0, nil, 0
    end

    -- 2. Soul Bag: Warlocks ONLY
    if newType == "soul" then
        if charClass ~= "WARLOCK" then return false, 0, nil, 0 end
    end

    -- 3. Specialty Trade Bags (Herb, Mining, Skinning/LW, Enchanting, Engineering): multi-profession aware (FU-088)
    if IsSpecialtyTradeBag(newType) then
        if not CharacterMatchesSpecialtyBag(charInfo, newType) then
            return false, 0, nil, 0
        end
    end

    -- 4. Reagent Bag (FU-088):
    --    - Every WoW: Forever 1.60.1 character has dedicated Reagent Bag Slot 5 (treat missing/nil bags[5] as 0/None!)
    --    - Upgrades Slot 5 strictly when newSlots > cur5 (never downgrades!)
    --    - Also checks specialty trade bags in slots 1..4 if strictly larger
    if newType == "reagent" then
        local bestGain = 0
        local bestIdx = nil
        local bestCur = 0
        local cur5 = (type(bags[5]) == "table" and tonumber(bags[5].slots)) or tonumber(charInfo.reagentBagSlots) or 0
        if newSlots > cur5 then
            bestGain = newSlots - cur5
            bestIdx = 5
            bestCur = cur5
        end
        -- Check specialty trade bags in slots 1..4 (ONLY supersede if strictly more capacity!)
        for i = 1, 4 do
            local s = bags[i] or { slots = 0, bagType = "empty" }
            if IsSpecialtyTradeBag(s.bagType) and newSlots > (s.slots or 0) then
                local cur = s.slots or 0
                local gain = newSlots - cur
                if gain > bestGain then
                    bestGain = gain
                    bestIdx = i
                    bestCur = cur
                end
            end
        end
        if bestIdx then
            return true, bestGain, bestIdx, bestCur
        end
        return false, 0, nil, 0
    end

    -- 5. Regular Bag (or Specialty Trade Bag for matching profession):
    --    - NEVER replace a Hunter's Quiver slot!
    --    - If Hunter has no quiver yet, reserve 1 empty slot for their quiver (so max 3 regular slots)
    local hunterHasQuiver = false
    if isHunter then
        for i = 1, 4 do
            if bags[i] and bags[i].bagType == "quiver" then
                hunterHasQuiver = true
                break
            end
        end
    end

    local emptyCount = 0
    for i = 1, 4 do
        local s = bags[i] or { slots = 0, bagType = "empty" }
        if (s.slots or 0) == 0 then emptyCount = emptyCount + 1 end
    end

    local bestGain = 0
    local bestIdx = nil
    local bestCur = 0
    for i = 1, 4 do
        local s = bags[i] or { slots = 0, bagType = "empty" }
        local curSlots = s.slots or 0
        local curType = s.bagType or "empty"

        -- Never replace a Hunter's Quiver with a regular bag
        if curType ~= "quiver" then
            -- If Hunter has no quiver equipped yet, keep at least 1 empty slot reserved for a quiver
            local skipReservedQuiverSlot = (isHunter and not hunterHasQuiver and curSlots == 0 and emptyCount <= 1)
            if not skipReservedQuiverSlot then
                -- Regular bag does not overwrite a larger/equal specialty bag; specialty bag can replace smaller regular/empty/same-specialty
                if newSlots > curSlots then
                    local gain = newSlots - curSlots
                    if gain > bestGain then
                        bestGain = gain
                        bestIdx = i
                        bestCur = curSlots
                    end
                end
            end
        end
    end

    if bestIdx then
        return true, bestGain, bestIdx, bestCur
    end
    return false, 0, nil, 0
end

-- Check whether a candidate character can equip/upgrade from `bagInfo` in purchased Bank Bag slots (B1..B8).
-- Uses bankSchemaRev = 4 normalized cached bank data; NEVER targets locked/unpurchased bank slots.
-- Quivers, Ammo Pouches, and Soul Bags remain strictly Inventory-only.
-- Returns: (canUpgrade, slotGain, targetBankSlotIdx, currentSlotSize)
function BR:EvaluateBankUpgradeForChar(charInfo, bagInfo, overrideBankSlots, charNameOverride)
    if not charInfo or not bagInfo or not bagInfo.slots then return false, 0, nil, 0 end
    local newType = bagInfo.bagType or "regular"
    local newSlots = tonumber(bagInfo.slots) or 0
    if newSlots <= 0 then return false, 0, nil, 0 end

    -- Keep Quivers / Ammo Pouches / Soul Bags strictly Inventory-only (never route into Bank slots)
    if newType == "quiver" or newType == "soul" then
        return false, 0, nil, 0
    end

    -- Specialty Trade Bags require a matching profession on the recipient (multi-profession aware, FU-088)
    local isSpecOrReagent = IsSpecialtyTradeBag(newType) or (newType == "reagent")
    if IsSpecialtyTradeBag(newType) then
        if not CharacterMatchesSpecialtyBag(charInfo, newType) then
            return false, 0, nil, 0
        end
    end

    local bankSlots = overrideBankSlots
    if type(bankSlots) ~= "table" then
        local bankData = BR:GetCachedBankData(charNameOverride or charInfo.name, charInfo)
        if type(bankData) ~= "table" or type(bankData.slots) ~= "table" then
            return false, 0, nil, 0
        end
        bankSlots = bankData.slots
    end

    local bestGain = 0
    local bestIdx = nil
    local bestCur = 0
    for i = 1, 8 do
        local s = bankSlots[i]
        -- Strictly purchased bank slots ONLY (never route into locked/unpurchased slots!)
        if type(s) == "table" and s.purchased == true then
            local curSlots = tonumber(s.slots) or 0
            local curType = s.bagType or ((curSlots > 0) and "regular" or "empty")
            if curSlots < FOREVER_BANK_VAULT_SLOTS and newSlots > curSlots then
                local compatible = false
                if isSpecOrReagent then
                    -- Specialty/profession/reagent bags only upgrade empty or strictly smaller matching-type bank slots
                    compatible = (curSlots == 0 or curType == newType)
                else
                    -- Standard bags upgrade empty purchased bank slots or strictly smaller standard bank bags
                    compatible = (curSlots == 0 or curType == "regular")
                end
                if compatible then
                    local gain = newSlots - curSlots
                    if gain > bestGain then
                        bestGain = gain
                        bestIdx = i
                        bestCur = curSlots
                    end
                end
            end
        end
    end

    if bestIdx then
        return true, bestGain, bestIdx, bestCur
    end
    return false, 0, nil, 0
end

-- Option B Strict Level-First Bag Upgrade Recipient Selector (Inventory 1..4/5 + Purchased Bank B1..B8):
--   On the SAME character: prefers Inventory upgrade before Purchased Bank upgrade.
--   Across eligible characters (including logged-in sender for self-upgrade protection):
--     1. Highest Level (Lv 60 Bank upgrade beats Lv 58 Inventory upgrade so replaced bags trickle down!)
--     2. Most Played Time
--     3. Highest Total Inventory Bag Space
--     4. Inventory upgrade before Bank upgrade (tiebreaker)
--     5. Largest Slot Gain (tiebreaker)
--     6. Self before equal-everything alt
--     7. Alphabetical name
local function CloneBagsTable(bags)
    local copy = {}
    for k, v in pairs(bags) do
        if type(v) == "table" then
            copy[k] = { slots = v.slots or 0, bagType = v.bagType or "empty" }
        end
    end
    return copy
end

local function CloneBankSlotsTable(slots)
    local copy = {}
    for k, v in pairs(slots) do
        if type(v) == "table" then
            copy[k] = {
                slotIdx = v.slotIdx or k,
                purchased = (v.purchased == true),
                slots = tonumber(v.slots) or 0,
                bagType = v.bagType or "empty",
            }
        end
    end
    return copy
end

local BAG_TYPE_LABEL_PREFIX = {
    quiver      = "Quiver",
    soul        = "Soul",
    herb        = "Herb",
    mining      = "Mining",
    leather     = "Skin/LW",
    enchanting  = "Ench",
    engineering = "Eng",
    reagent     = "Reagent",
}

local function FormatBagUpgradeLabel(targetKind, slotIdx, curSlots, newSlots, bagType)
    local hasCur = tonumber(curSlots) and tonumber(curSlots) > 0
    if targetKind == "bank" then
        local fromStr = hasCur and (tostring(curSlots) .. "s") or "Empty"
        local prefix = (bagType and bagType ~= "regular" and BAG_TYPE_LABEL_PREFIX[bagType]) and (BAG_TYPE_LABEL_PREFIX[bagType] .. " ") or ""
        return string.format("%sBank B%d: %s -> %ds", prefix, tonumber(slotIdx) or 1, fromStr, tonumber(newSlots) or 0)
    end
    if slotIdx == 5 then
        local fromStr = hasCur and (tostring(curSlots) .. "s") or "None"
        return string.format("Reagent: %s -> %ds", fromStr, tonumber(newSlots) or 0)
    end
    local fromStr = hasCur and (tostring(curSlots) .. "s") or "Empty"
    local prefix = (bagType and bagType ~= "regular" and BAG_TYPE_LABEL_PREFIX[bagType]) and (BAG_TYPE_LABEL_PREFIX[bagType] .. " ") or ""
    return string.format("%sBag %d: %s -> %ds", prefix, tonumber(slotIdx) or 1, fromStr, tonumber(newSlots) or 0)
end

function BR:FindBestRecipientForBag(bagInfo, simState)
    if not bagInfo or not bagInfo.isBag then return nil, nil end

    local roster = NS:GetActiveRoster()
    local candidates = {}

    local simInv = nil
    local simBank = nil
    if type(simState) == "table" then
        simState._inv = simState._inv or {}
        simState._bank = simState._bank or {}
        simInv = simState._inv
        simBank = simState._bank
    end

    for exactName, info in pairs(roster) do
        if type(info) == "table" and info.verified then
            local isSelf = C.IsCurrentPlayer(exactName)
            local isOwn = isSelf or (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic")
            local isExcluded = (not isSelf) and NS.Roster:IsExcludedFromMail(info)
            if isOwn and not isExcluded then
                local curInvBags = (simInv and simInv[exactName]) or info.equippedBags
                local cachedBank = BR:GetCachedBankData(exactName, info)
                local curBankSlots = (simBank and simBank[exactName]) or (type(cachedBank) == "table" and cachedBank.slots or nil)

                local canUpgrade, gain, slotIdx, curSlots = false, 0, nil, 0
                local targetKind = nil

                -- On the same character, always prefer Inventory upgrade before Purchased Bank upgrade
                if type(curInvBags) == "table" then
                    local invCan, invGain, invSlot, invCur = BR:EvaluateUpgradeForChar(info, bagInfo, curInvBags)
                    if invCan then
                        canUpgrade, gain, slotIdx, curSlots = true, invGain, invSlot, invCur
                        targetKind = "inv"
                    end
                end
                if not canUpgrade and type(curBankSlots) == "table" then
                    local bankCan, bankGain, bankSlot, bankCur = BR:EvaluateBankUpgradeForChar(info, bagInfo, curBankSlots, exactName)
                    if bankCan then
                        canUpgrade, gain, slotIdx, curSlots = true, bankGain, bankSlot, bankCur
                        targetKind = "bank"
                    end
                end

                if canUpgrade then
                    local totSpace = 0
                    local reagentSlots = tonumber(info.reagentBagSlots) or 0
                    if type(curInvBags) == "table" then
                        for i = 1, 4 do
                            local s = curInvBags[i]
                            if type(s) == "table" then totSpace = totSpace + (tonumber(s.slots) or 0) end
                        end
                        if type(curInvBags[5]) == "table" then
                            reagentSlots = tonumber(curInvBags[5].slots) or 0
                        end
                    end
                    local charLevel = tonumber(info.level) or 0
                    if isSelf and type(UnitLevel) == "function" then
                        local liveLvl = tonumber(UnitLevel("player")) or 0
                        if liveLvl > charLevel then charLevel = liveLvl end
                    end
                    table.insert(candidates, {
                        name = exactName,
                        isSelf = isSelf,
                        level = charLevel,
                        played = tonumber(info.playedTime) or 0,
                        totalSpace = totSpace,
                        reagentSlots = reagentSlots,
                        isInv = (targetKind == "inv"),
                        targetKind = targetKind,
                        gain = gain,
                        slotIdx = slotIdx,
                        curSlots = curSlots,
                        targetLabel = FormatBagUpgradeLabel(targetKind, slotIdx, curSlots, bagInfo.slots, bagInfo.bagType),
                    })
                end
            end
        end
    end

    if #candidates == 0 then return nil, nil end

    local isReagentOrSpec = (bagInfo.bagType == "reagent") or IsSpecialtyTradeBag(bagInfo.bagType)
    table.sort(candidates, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        -- FU-088: For Reagent & Profession Specialty bags, factor Reagent Bag size (empty/smaller Reagent slot prioritized on equal level)
        if isReagentOrSpec and a.reagentSlots ~= b.reagentSlots then
            return a.reagentSlots < b.reagentSlots
        end
        if a.played ~= b.played then return a.played > b.played end
        if a.totalSpace ~= b.totalSpace then return a.totalSpace > b.totalSpace end
        if a.isInv ~= b.isInv then return a.isInv end
        if a.gain ~= b.gain then return a.gain > b.gain end
        if a.isSelf ~= b.isSelf then return a.isSelf end
        return string.lower(a.name) < string.lower(b.name)
    end)

    local winner = candidates[1]
    -- Record simulated Inventory OR Bank slot fill so multiple bags in the same pass distribute accurately
    -- (including keeping only as many bags as the sender can upgrade before routing remaining bags to alts!)
    if simState and winner and winner.slotIdx then
        if winner.targetKind == "inv" then
            local baseBags = simInv[winner.name] or (roster[winner.name] and roster[winner.name].equippedBags)
            if type(baseBags) == "table" then
                local updated = CloneBagsTable(baseBags)
                updated[winner.slotIdx] = { slots = bagInfo.slots, bagType = bagInfo.bagType }
                simInv[winner.name] = updated
            end
        elseif winner.targetKind == "bank" then
            local cachedBank = BR:GetCachedBankData(winner.name, roster[winner.name])
            local baseBank = simBank[winner.name] or (type(cachedBank) == "table" and cachedBank.slots or nil)
            if type(baseBank) == "table" then
                local updated = CloneBankSlotsTable(baseBank)
                updated[winner.slotIdx] = {
                    slotIdx = winner.slotIdx,
                    purchased = true,
                    slots = bagInfo.slots,
                    bagType = bagInfo.bagType or "regular",
                }
                simBank[winner.name] = updated
            end
        end
    end

    return winner.name, winner
end

function BR:PrintBagStatus()
    BR:ScanCurrentPlayerBags()
    local roster = NS:GetActiveRoster()
    local list = {}
    for _, info in pairs(roster) do
        if info and info.verified and ((info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic")) then
            table.insert(list, info)
        end
    end

    table.sort(list, function(a, b)
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        if la ~= lb then return la > lb end
        local pa, pb = tonumber(a.playedTime) or 0, tonumber(b.playedTime) or 0
        if pa ~= pb then return pa > pb end
        local sa = ComputeStandardInvBagSlots(a)
        local sb = ComputeStandardInvBagSlots(b)
        return sa > sb
    end)

    NS:Print("=== WOWEngine Bag Upgrade Priority (Level -> Played -> Total Space) ===")
    for idx, info in ipairs(list) do
        local slotsStr = "Not scanned yet (log in once)"
        if type(info.equippedBags) == "table" then
            local parts = {}
            for i = 1, 4 do
                local s = info.equippedBags[i] or { slots = 0, bagType = "empty" }
                if s.bagType == "quiver" then
                    table.insert(parts, "Q" .. tostring(s.slots))
                elseif s.slots == 0 then
                    table.insert(parts, "Empty")
                elseif s.bagType ~= "regular" then
                    table.insert(parts, tostring(s.slots) .. "(" .. string.sub(s.bagType, 1, 4) .. ")")
                else
                    table.insert(parts, tostring(s.slots))
                end
            end
            local stdTot, rSlots = ComputeStandardInvBagSlots(info)
            local rTag = (rSlots > 0) and (" + " .. tostring(rSlots) .. " Rgt") or ""
            slotsStr = table.concat(parts, " / ") .. string.format(" [Inv: %d/64%s]", stdTot, rTag)
        end
        local hrs = math.floor((tonumber(info.playedTime) or 0) / 3600)
        local bankData = BR:GetCachedBankData(info.name, info)
        local bankStr = "Bank: Visit Bank"
        if type(bankData) == "table" then
            bankStr = string.format("Bank: %d/%d slots (%d/%d free)",
                tonumber(bankData.purchasedSlots) or 0,
                tonumber(bankData.maxBankSlots) or 8,
                tonumber(bankData.totalBankFree) or 0,
                tonumber(bankData.totalBankCapacity) or 0)
        end
        NS:Print(string.format("  %d. |cffffd100%s|r (Lv%d, %dh) — %s | %s", idx, info.name, tonumber(info.level) or 0, hrs, slotsStr, bankStr))
    end
end

-- Pure-Lua Bank Container Diagnostic (/he bankdebug or /he bagdebug) for live verification (zero /run or /script)
function BR:RunBankDebug()
    local baseBankID, firstBankBag, maxBank = C.GetBankBagIDRange()
    local reagentBagID = (type(C.GetReagentBagContainerID) == "function" and C.GetReagentBagContainerID()) or nil
    local purchased, isFull = C.GetNumBankSlots()
    NS:Print("=== WOWEngine Bank Container Diagnostic (/he bagdebug) ===")
    NS:Print(string.format("AtBank=%s (isBankOpen=%s, BankFrame=%s, BankSlotsFrame=%s) | baseBankID=%s | reagentBagID=%s | firstBankBag=%s | maxBank=%s | GetNumBankSlots=%d (full=%s)",
        tostring(IsPlayerAtBank()), tostring(BR.isBankOpen), tostring(SafeIsFrameShown(BankFrame)), tostring(SafeIsFrameShown(BankSlotsFrame)),
        tostring(baseBankID), tostring(reagentBagID), tostring(firstBankBag), tostring(maxBank), tonumber(purchased) or 0, tostring(isFull)))
    NS:Print(string.format("Globals: BANK_CONTAINER=%s | NUM_BAG_SLOTS=%s | NUM_BANKBAGSLOTS=%s | NUM_TOTAL_EQUIPPED_BAG_SLOTS=%s",
        tostring(BANK_CONTAINER), tostring(NUM_BAG_SLOTS), tostring(NUM_BANKBAGSLOTS), tostring(NUM_TOTAL_EQUIPPED_BAG_SLOTS)))
    local baseSl = C.GetContainerNumSlots(baseBankID) or 0
    local baseFr = C.GetContainerNumFreeSlots(baseBankID) or 0
    NS:Print(string.format("  Vault [%d]: slots=%d free=%d", baseBankID, baseSl, baseFr))
    for b = 1, 14 do
        local sl = C.GetContainerNumSlots(b) or 0
        local fr = (sl > 0) and (C.GetContainerNumFreeSlots(b) or 0) or 0
        local inv = C.ContainerIDToInventoryID(b)
        local lnk = (inv and GetInventoryItemLink) and select(2, pcall(GetInventoryItemLink, "player", inv)) or nil
        if sl > 0 or lnk or b <= 6 then
            NS:Print(string.format("  BagID %2d: slots=%2d free=%2d inv=%s link=%s",
                b, sl, fr, tostring(inv or "-"), tostring(lnk or "nil")))
        end
    end
    for idx = 1, 8 do
        local bid, inv = C.GetBankBagSlotInfo(idx)
        local btnInv = nil
        if type(BankSlotsFrame) == "table" and type(BankSlotsFrame["Bag" .. idx]) == "table" and type(BankSlotsFrame["Bag" .. idx].GetInventorySlot) == "function" then
            local okI, v = pcall(BankSlotsFrame["Bag" .. idx].GetInventorySlot, BankSlotsFrame["Bag" .. idx])
            if okI then btnInv = v end
        end
        local apiInv = (type(BankButtonIDToInvSlotID) == "function") and select(2, pcall(BankButtonIDToInvSlotID, idx, 1)) or nil
        local apiLink = (apiInv and GetInventoryItemLink) and select(2, pcall(GetInventoryItemLink, "player", apiInv)) or nil
        NS:Print(string.format("  Slot B%d -> bagID=%s inv=%s (Btn=%s, BankBtnInv=%s) slots=%d link=%s",
            idx, tostring(bid), tostring(inv), tostring(btnInv), tostring(apiInv), bid and (C.GetContainerNumSlots(bid) or 0) or 0, tostring(apiLink or "nil")))
    end
    local pName = C.GetPlayerName and C.GetPlayerName() or nil
    local cached = pName and BR:GetCachedBankData(pName, nil) or nil
    if type(cached) == "table" then
        local parts = {}
        for i = 1, 8 do
            local s = cached.slots and cached.slots[i]
            if s and s.purchased then
                table.insert(parts, string.format("B%d:%ds(%s)", i, tonumber(s.slots) or 0, tostring(s.name or "Empty")))
            end
        end
        NS:Print(string.format("  Cached [%s]: rev=%s | Vault=%d/%d | %s",
            tostring(pName), tostring(cached.bankSchemaRev or "?"), tonumber(cached.baseBankFree) or 0, tonumber(cached.baseBankSlots) or 48,
            (#parts > 0) and table.concat(parts, ", ") or "No purchased B1-B8"))
    end
end

-- ============================================================
-- BAG UPGRADE PRIORITY MATRIX (PHASE TRACKER BAR-GRAPH STYLE)
-- ============================================================

BR.matrixFrame = nil

local BAG_CLASS_COLORS = {
    WARRIOR     = "ffc79c6e", PALADIN     = "fff58cba", HUNTER      = "ffabd473",
    ROGUE       = "fffff569", PRIEST      = "ffffffff", DEATHKNIGHT = "ffc41f3b",
    SHAMAN      = "ff0070de", MAGE        = "ff69ccf0", WARLOCK     = "ff9482c9",
    MONK        = "ff00ff96", DRUID       = "ffff7d0a", DEMONHUNTER = "ffa330c9",
    EVOKER      = "ff33937f",
}

local function GetBagMatrixClassHex(classToken)
    local tok = string.upper(tostring(classToken or ""))
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[tok] then
        local c = RAID_CLASS_COLORS[tok]
        if c.colorStr then return c.colorStr end
        return string.format("ff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
    end
    return BAG_CLASS_COLORS[tok] or "ffffd100"
end

local function ApplyBagMatrixBackdrop(f, opts)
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

local function FitBagBtnText(btn, label)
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

-- Single-source-of-truth column geometry for Bag Upgrade Priority Matrix (ERR-032)
-- Shared verbatim between colHeader and row sub-bars so Vault, B1..B8, Inv / 64, and Bank Cap align 1:1 with zero drift.
local BAG_MATRIX_FRAME_W = 1012
local BAG_MATRIX_CHILD_W = 960 -- 1012 - 14 (left) - 38 (right scrollbar gutter)
local BAG_MATRIX_CHAR_W  = 196
local BAG_MATRIX_INV_COLS = {
    { x = 210, w = 112, lbl = "Bag 1" },
    { x = 326, w = 112, lbl = "Bag 2" },
    { x = 442, w = 112, lbl = "Bag 3" },
    { x = 558, w = 112, lbl = "Bag 4" },
    { x = 674, w = 114, lbl = "Reagent" },
    { x = 794, w = 158, lbl = "Inv / 64" },
}
local BAG_MATRIX_BANK_COLS = {
    { x = 210, w = 66,  lbl = "Vault" },
    { x = 280, w = 61,  lbl = "B1" },
    { x = 344, w = 61,  lbl = "B2" },
    { x = 408, w = 61,  lbl = "B3" },
    { x = 472, w = 61,  lbl = "B4" },
    { x = 536, w = 61,  lbl = "B5" },
    { x = 600, w = 61,  lbl = "B6" },
    { x = 664, w = 61,  lbl = "B7" },
    { x = 728, w = 60,  lbl = "B8" },
    { x = 794, w = 158, lbl = "Bank Cap" },
}

local function CreateBagMiniBar(parent, width, height)
    local bar = CreateFrame("Button", nil, parent)
    bar:SetSize(width, height)
    -- NOTE: Do NOT call bar:SetClipsChildren(true) inside a ScrollFrame!
    -- In WoW's UI renderer, calling SetClipsChildren(true) on a descendant inside a ScrollFrame
    -- replaces (instead of intersecting) the ScrollFrame's scissor rect and causes bottom rows to
    -- escape behind the footer bar, while also clipping vertical glyph shadows/ascenders.

    local border = bar:CreateTexture(nil, "BACKGROUND", nil, 0)
    border:SetAllPoints(bar)
    if border.SetColorTexture then border:SetColorTexture(0.28, 0.45, 0.72, 0.45) end
    bar.border = border

    local bg = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -1, 1)
    if bg.SetColorTexture then bg:SetColorTexture(0.03, 0.07, 0.15, 0.94) end
    bar.bg = bg

    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    bar.fill = fill

    local txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("TOPLEFT", bar, "TOPLEFT", 5, -1)
    txt:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -5, 1)
    txt:SetJustifyH("CENTER")
    if txt.SetJustifyV then txt:SetJustifyV("MIDDLE") end
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    if txt.SetMaxLines then txt:SetMaxLines(1) end
    bar.txt = txt
    bar.fullW = math.max(8, (tonumber(width) or 60) - 2)
    bar.innerW = math.max(16, (tonumber(width) or 60) - 10)
    bar.defaultFontSize = ((tonumber(width) or 60) <= 68) and 9 or 10

    bar:SetScript("OnEnter", function(self)
        if not GameTooltip or type(self.tipLines) ~= "table" then return end
        local function addExtra(tt)
            for idx, line in ipairs(self.tipLines) do
                if idx == 1 then
                    tt:AddLine(line)
                else
                    tt:AddLine(line, 0.9, 0.9, 0.9, true)
                end
            end
        end
        if C and type(C.ShowBlizzardItemTooltip) == "function" and (self.tipItemLink or self.tipItemID) then
            C.ShowBlizzardItemTooltip(self, self.tipItemLink, self.tipItemID, "ANCHOR_RIGHT", addExtra)
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            addExtra(GameTooltip)
            GameTooltip:Show()
        end
    end)
    bar:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    return bar
end

local function StripColorCodesForWidth(s)
    if type(s) ~= "string" then return "" end
    local out = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    out = string.gsub(out, "|r", "")
    return out
end

local function FitMiniBarText(bar, text)
    if not bar or not bar.txt then return end
    local fs = bar.txt
    local maxW = bar.innerW or math.max(16, (bar.fullW or 60) - 8)
    local plainLen = #StripColorCodesForWidth(text or "")

    if not bar.baseFont and fs.GetFont then
        local okF, fPath, fSize, fFlags = pcall(fs.GetFont, fs)
        if okF and fPath then
            bar.baseFont = fPath
            bar.baseFontSize = tonumber(fSize) or 10
            bar.baseFontFlags = fFlags or ""
        end
    end

    local startSize = bar.defaultFontSize or bar.baseFontSize or 10
    if bar.baseFont and fs.SetFont then
        pcall(fs.SetFont, fs, bar.baseFont, startSize, bar.baseFontFlags or "")
    end

    -- Measure true unconstrained pixel width synchronously before applying LEFT/RIGHT/TOP/BOTTOM insets
    -- so font down-stepping works reliably even on newly created rows or scaled UIs (ERR-032).
    fs:ClearAllPoints()
    if fs.SetWidth then fs:SetWidth(0) end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
    fs:SetText(text or "")

    local function measureNaturalWidth(curFontSize)
        local measured = 0
        if fs.GetUnboundedStringWidth then
            local okU, uW = pcall(fs.GetUnboundedStringWidth, fs)
            if okU and type(uW) == "number" and uW > measured then
                measured = uW
            end
        end
        if fs.GetStringWidth then
            local okW, sW = pcall(fs.GetStringWidth, fs)
            if okW and type(sW) == "number" and sW > measured then
                measured = sW
            end
        end
        -- Fallback glyph-width estimate when frame is hidden / not yet laid out
        local estW = plainLen * (tonumber(curFontSize) or 10) * 0.58
        if measured <= 0 then
            return estW
        end
        -- Guard against WoW Classic/Forever slight width under-reporting under UI scale
        return math.max(measured * 1.05, estW * 0.92)
    end

    if bar.baseFont and fs.SetFont then
        local natW = measureNaturalWidth(startSize)
        if natW > maxW then
            local stepSizes = { 9.5, 9, 8.5, 8, 7.5, 7, 6.5 }
            for _, sz in ipairs(stepSizes) do
                if sz < startSize then
                    pcall(fs.SetFont, fs, bar.baseFont, sz, bar.baseFontFlags or "")
                    if measureNaturalWidth(sz) <= maxW then
                        break
                    end
                end
            end
        end
    end

    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", bar, "TOPLEFT", 5, -1)
    fs:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -5, 1)
    fs:SetJustifyH("CENTER")
    if fs.SetJustifyV then fs:SetJustifyV("MIDDLE") end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

local function UpdateBagSlotBar(bar, slotData, slotIdx, charName, isScanned)
    bar.tipItemID = nil
    bar.tipItemLink = nil
    local isReagentSlot = (slotIdx == 5)
    local slotLabel = isReagentSlot and "Reagent Bag (Slot 5)" or ("Bag Slot " .. tostring(slotIdx))
    if not isScanned then
        bar.fill:Hide()
        FitMiniBarText(bar, "|cff666666--|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — %s", tostring(charName or "?"), slotLabel),
            "Not scanned yet. Log into this character once or sync Altoholic/DataStore.",
        }
        return
    end
    local slots = (type(slotData) == "table" and tonumber(slotData.slots)) or 0
    local bType = (type(slotData) == "table" and tostring(slotData.bagType or (isReagentSlot and "reagent" or "empty"))) or (isReagentSlot and "reagent" or "empty")
    local isSB = (type(slotData) == "table" and slotData.isSoulbound == true) and true or false
    local isBoP = (type(slotData) == "table" and slotData.isBoP == true) and true or false
    local bagName = (type(slotData) == "table" and type(slotData.name) == "string" and slotData.name ~= "") and slotData.name or nil
    local targetSlots = 16

    if slots <= 0 then
        if isReagentSlot then
            bar.fill:Show()
            bar.fill:SetWidth(math.max(6, math.floor((bar.fullW or 78) * 0.14)))
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.16, 0.24, 0.34, 0.85) end
            FitMiniBarText(bar, "|cff8899aaNone|r")
            bar.tipLines = {
                string.format("|cff00aeff%s|r — %s", tostring(charName or "?"), slotLabel),
                "No reagent bag equipped in Slot 5.",
                "Equip a WoW: Forever Reagent Bag here to keep crafting mats out of regular bags.",
            }
        else
            bar.fill:Show()
            bar.fill:SetWidth(math.max(6, math.floor((bar.fullW or 80) * 0.14)))
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.76, 0.22, 0.16, 0.88) end
            FitMiniBarText(bar, "|cffff9966Empty|r")
            bar.tipLines = {
                string.format("|cff00aeff%s|r — %s", tostring(charName or "?"), slotLabel),
                "Empty slot (0/16 target). High priority for any bag upgrade!",
            }
        end
        return
    end

    local frac = math.max(0.16, math.min(1.0, slots / targetSlots))
    bar.fill:Show()
    bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 80) * frac)))

    local bindTag = isBoP and " |cffff6655[BoP]|r" or (isSB and " |cffffcc66[SB]|r" or "")
    if isReagentSlot or bType == "reagent" then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.10, 0.56, 0.66, 0.92) end
        FitMiniBarText(bar, string.format("|cffffffff%d Rgt|r%s", slots, bindTag))
    elseif bType == "quiver" then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.46, 0.30, 0.76, 0.90) end
        FitMiniBarText(bar, "|cffffffffQ" .. tostring(slots) .. "|r" .. bindTag)
    elseif bType ~= "regular" then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.56, 0.72, 0.90) end
        FitMiniBarText(bar, string.format("|cffffffff%d %s|r%s", slots, string.sub(bType, 1, 3), bindTag))
    elseif slots >= 16 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
        FitMiniBarText(bar, "|cffffffff" .. tostring(slots) .. " sl|r" .. bindTag)
    elseif slots >= 10 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
        FitMiniBarText(bar, "|cffffffff" .. tostring(slots) .. " sl|r" .. bindTag)
    else
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.48, 0.80, 0.90) end
        FitMiniBarText(bar, "|cffffffff" .. tostring(slots) .. " sl|r" .. bindTag)
    end

    local lines = {
        string.format("|cff00aeff%s|r — %s", tostring(charName or "?"), slotLabel),
        string.format("Equipped: |cffffd100%d-slot %s|r%s", slots, bType, bagName and (" (" .. bagName .. ")") or ""),
    }
    if isBoP then
        table.insert(lines, "|cffff6655Binding: Bind on Pickup (BoP) — cannot be mailed/traded.|r")
    elseif isSB then
        table.insert(lines, "|cffffcc66Binding: Soulbound — bound to this character (cannot mail if replaced).|r")
    else
        table.insert(lines, "|cff00ff88Binding: Not Soulbound (BoE/Tradeable).|r")
    end
    bar.tipItemID = (type(slotData) == "table" and tonumber(slotData.itemID)) or nil
    bar.tipItemLink = (type(slotData) == "table" and type(slotData.itemLink) == "string") and slotData.itemLink or nil
    bar.tipLines = lines
end

local function UpdateBagTotalBar(bar, info, rankIdx)
    local charName = tostring(info and info.name or "?")
    local isScanned = (type(info) == "table" and type(info.equippedBags) == "table")
    if not isScanned then
        bar.fill:Hide()
        FitMiniBarText(bar, "|cff888888Unscanned|r")
        bar.tipLines = {
            string.format("#%d |cff00aeff%s|r", rankIdx, charName),
            "Equipped bags not scanned yet. Log in once or enable Altoholic/DataStore.",
        }
        return
    end
    local tot, reagentSlots = ComputeStandardInvBagSlots(info)
    local targetCap = 64
    local pct = math.floor(math.min(100, (tot / targetCap) * 100) + 0.5)
    local frac = math.max(0.10, math.min(1.0, tot / targetCap))
    bar.fill:Show()
    bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 106) * frac)))
    if pct >= 100 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
    elseif pct >= 60 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
    else
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.48, 0.80, 0.90) end
    end
    FitMiniBarText(bar, string.format("|cffffffff%d/%d (%d%%)|r", tot, targetCap, pct))

    local smallest = 99
    for i = 1, 4 do
        local s = info.equippedBags[i] or { slots = 0, bagType = "empty" }
        if s.bagType ~= "quiver" and (tonumber(s.slots) or 0) < smallest then
            smallest = tonumber(s.slots) or 0
        end
    end
    local nextNeed = (smallest < 99) and ("Smallest regular slot: " .. tostring(smallest) .. " (any " .. tostring(smallest + 2) .. "+ slot bag upgrades)") or "All regular slots filled"
    local tipLines = {
        string.format("Priority #%d — |cff00aeff%s|r", rankIdx, charName),
        string.format("Standard Bag Capacity (Bags 1-4): |cffffd100%d / %d|r (%d%% of 4x16 target)", tot, targetCap, pct),
    }
    if reagentSlots > 0 then
        table.insert(tipLines, string.format("Reagent Bag (Slot 5): |cff00ccdd%d slots|r (tracked separately, excluded from 64-slot cap)", reagentSlots))
    end
    table.insert(tipLines, nextNeed)
    table.insert(tipLines, "Routing Order: Level -> Played Time -> Total Space -> Largest Gain.")
    bar.tipLines = tipLines
end

local function ApplyMiniBarTheme(bar, spec)
    if type(bar) ~= "table" then return end
    local isWoW = (NS and NS.Theme and type(NS.Theme.GetMode) == "function" and NS.Theme:GetMode() == "wow")
    if bar.bg and bar.bg.SetColorTexture then
        if isWoW then
            bar.bg:SetColorTexture(0.08, 0.07, 0.05, 0.92)
        else
            bar.bg:SetColorTexture(0.03, 0.07, 0.15, 0.94)
        end
    end
    if bar.border and bar.border.SetColorTexture then
        if isWoW then
            bar.border:SetColorTexture(0.62, 0.50, 0.24, 0.55)
        else
            bar.border:SetColorTexture(0.28, 0.45, 0.72, 0.45)
        end
    end
end

local function UpdateBankBaseBar(bar, bankData, charName)
    if type(bankData) ~= "table" then
        bar.fill:Hide()
        FitMiniBarText(bar, "|cff666666--|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — Bank Vault (Container -1)", tostring(charName or "?")),
            "|cffaaaaaaVisit Bank to refresh bank vault & bank bag slots.|r",
        }
        return
    end
    local rawTotal = tonumber(bankData.baseBankSlots) or 0
    local total = (rawTotal > 0) and math.max(FOREVER_BANK_VAULT_SLOTS, rawTotal) or FOREVER_BANK_VAULT_SLOTS
    local free = math.min(total, math.max(0, tonumber(bankData.baseBankFree) or 0))
    local used = tonumber(bankData.baseBankUsed) or math.max(0, total - free)
    local usedFrac = (total > 0) and math.max(0.10, math.min(1.0, used / total)) or 0.10
    bar.fill:Show()
    bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 58) * usedFrac)))
    if free <= 2 and total > 0 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.76, 0.22, 0.16, 0.88) end
    elseif free <= 8 and total > 0 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
    else
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.16, 0.42, 0.72, 0.90) end
    end
    FitMiniBarText(bar, string.format("|cffffffff%d/%d|r", free, total))
    bar.tipLines = {
        string.format("|cff00aeff%s|r — Base Bank Vault (Container -1)", tostring(charName or "?")),
        string.format("Vault Capacity: |cffffd100%d slots|r  (|cff00ff88%d free|r / %d used)", total, free, used),
        "|cffaaaaaaCached from last Bank visit.|r",
    }
end

local BANK_SPECIAL_SHORT = {
    reagent     = "R",
    soul        = "S",
    herb        = "H",
    enchanting  = "E",
    engineering = "G",
    mining      = "M",
    leather     = "L",
    gem         = "J",
    inscription = "I",
}

local function UpdateBankSlotBar(bar, bankData, slotIdx, charName)
    bar.tipItemID = nil
    bar.tipItemLink = nil
    local slotLabel = "Bank Bag Slot " .. tostring(slotIdx)
    if type(bankData) ~= "table" then
        bar.fill:Hide()
        FitMiniBarText(bar, "|cff666666--|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — %s", tostring(charName or "?"), slotLabel),
            "|cffaaaaaaVisit Bank to refresh bank bag slots for this character.|r",
        }
        return
    end

    local maxSlots = tonumber(bankData.maxBankSlots) or 8
    if slotIdx > maxSlots then
        bar.fill:Hide()
        FitMiniBarText(bar, "|cff444444N/A|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — %s", tostring(charName or "?"), slotLabel),
            string.format("Not available on this client (Max %d bank bag slots).", maxSlots),
        }
        return
    end

    local sData = (type(bankData.slots) == "table") and bankData.slots[slotIdx] or nil
    local slots = (type(sData) == "table" and tonumber(sData.slots)) or 0
    local bType = (type(sData) == "table" and tostring(sData.bagType or "empty")) or "empty"
    local purchased = (slotIdx <= (tonumber(bankData.purchasedSlots) or 0))
        or (type(sData) == "table" and sData.purchased == true)
        or (slots > 0)

    -- Locked / unpurchased slots MUST render explicitly as "Lock" (never "0 sl" or "Empty")
    if not purchased or (bType == "locked" and slots <= 0) then
        bar.fill:Show()
        bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 48) * 0.14)))
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.22, 0.24, 0.30, 0.78) end
        FitMiniBarText(bar, "|cff778899Lock|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — %s", tostring(charName or "?"), slotLabel),
            "|cffff9966Status: Locked (Unpurchased)|r",
            "Visit a Banker to purchase additional bank bag slots.",
        }
        return
    end

    local free = (type(sData) == "table" and tonumber(sData.freeSlots)) or 0
    local used = (type(sData) == "table" and tonumber(sData.usedSlots)) or math.max(0, slots - free)
    local bagName = (type(sData) == "table" and type(sData.name) == "string" and sData.name ~= "") and sData.name or nil
    local isSB = (type(sData) == "table" and sData.isSoulbound == true)
    local isBoP = (type(sData) == "table" and sData.isBoP == true)

    -- Unlocked & unequipped slot renders explicitly as "Empty"
    if slots <= 0 then
        bar.fill:Show()
        bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 48) * 0.16)))
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.76, 0.22, 0.16, 0.88) end
        FitMiniBarText(bar, "|cffff9966Empty|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — %s", tostring(charName or "?"), slotLabel),
            "|cff00ff88Status: Unlocked (Empty)|r — 0 slots equipped.",
            "Place a spare bag in this bank slot to expand vault capacity.",
        }
        return
    end

    local targetSlots = 16
    local frac = math.max(0.18, math.min(1.0, slots / targetSlots))
    bar.fill:Show()
    bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 48) * frac)))

    local bindTag = isBoP and "|cffff6655[BoP]|r" or (isSB and "|cffffcc66[SB]|r" or "")
    local labelCore = nil
    if bType == "quiver" then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.46, 0.30, 0.76, 0.90) end
        labelCore = string.format("|cffffffffQ%d|r", slots)
    elseif bType == "reagent" then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.10, 0.56, 0.66, 0.92) end
        labelCore = string.format("|cffffffff%dR|r", slots)
    elseif bType ~= "regular" then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.56, 0.72, 0.90) end
        local code = BANK_SPECIAL_SHORT[bType] or string.upper(string.sub(bType, 1, 1))
        labelCore = string.format("|cffffffff%d%s|r", slots, code)
    else
        if slots >= 16 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
        elseif slots >= 10 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
        else
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.48, 0.80, 0.90) end
        end
        labelCore = string.format("|cffffffff%ds|r", slots)
    end
    local cellText = (bindTag ~= "") and (labelCore .. " " .. bindTag) or labelCore
    FitMiniBarText(bar, cellText)

    local lines = {
        string.format("|cff00aeff%s|r — %s (BagID %s)", tostring(charName or "?"), slotLabel, tostring((sData and sData.bagID) or "?")),
        string.format("Equipped: |cffffd100%d-slot %s|r%s", slots, bType, bagName and (" (" .. bagName .. ")") or ""),
        string.format("Space: |cff00ff88%d free|r / %d used (%d total)", free, used, slots),
    }
    if isBoP then
        table.insert(lines, "|cffff6655Binding: Bind on Pickup (BoP)|r")
    elseif isSB then
        table.insert(lines, "|cffffcc66Binding: Soulbound|r")
    else
        table.insert(lines, "|cff00ff88Binding: Not Soulbound (BoE/Tradeable)|r")
    end
    bar.tipItemID = (type(sData) == "table" and tonumber(sData.itemID)) or nil
    bar.tipItemLink = (type(sData) == "table" and type(sData.itemLink) == "string") and sData.itemLink or nil
    bar.tipLines = lines
end

local function UpdateBankTotalBar(bar, bankData, charName)
    if type(bankData) ~= "table" then
        bar.fill:Hide()
        FitMiniBarText(bar, "|cff888888Visit Bank|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — Bank Bag Capacity", tostring(charName or "?")),
            "|cffffd100No cached bank snapshot yet.|r",
            "Visit Bank to refresh purchased bank slots, equipped bank bags, and free/used capacity.",
        }
        return
    end
    local purchased = tonumber(bankData.purchasedSlots) or 0
    local maxSlots = tonumber(bankData.maxBankSlots) or 8
    local locked = math.max(0, maxSlots - purchased)
    local rawBaseSlots = tonumber(bankData.baseBankSlots) or 0
    local baseSlots = (rawBaseSlots > 0) and math.max(FOREVER_BANK_VAULT_SLOTS, rawBaseSlots) or FOREVER_BANK_VAULT_SLOTS
    local baseFree = math.min(baseSlots, math.max(0, tonumber(bankData.baseBankFree) or 0))
    local bagTotal = tonumber(bankData.bagSlotsTotal) or 0
    local bagFree = tonumber(bankData.bagSlotsFree) or 0
    local totCap = tonumber(bankData.totalBankCapacity) or (baseSlots + bagTotal)
    local totFree = tonumber(bankData.totalBankFree) or (baseFree + bagFree)
    local totUsed = tonumber(bankData.totalBankUsed) or math.max(0, totCap - totFree)

    local targetBankCap = math.max(baseSlots + (maxSlots * 16), 176)
    local frac = math.max(0.12, math.min(1.0, totCap / targetBankCap))
    bar.fill:Show()
    bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 134) * frac)))
    if purchased >= maxSlots and bagTotal >= (maxSlots * 14) then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
    elseif purchased >= math.ceil(maxSlots * 0.5) then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
    else
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.48, 0.80, 0.90) end
    end
    FitMiniBarText(bar, string.format("|cffffffff%d sl (%d/%d)|r", totCap, purchased, maxSlots))

    bar.tipLines = {
        string.format("|cff00aeff%s|r — Total Bank Capacity", tostring(charName or "?")),
        string.format("Bank Bag Slots: |cff00ff88%d purchased|r / |cff999999%d locked|r (Max %d)", purchased, locked, maxSlots),
        string.format("Base Vault (-1): |cffffd100%d slots|r (%d free) • Bank Bags: |cffffd100%d slots|r (%d free)", baseSlots, baseFree, bagTotal, bagFree),
        string.format("Combined Bank: |cffffd100%d total|r (|cff00ff88%d free|r / %d used)", totCap, totFree, totUsed),
        "Cached automatically on Bank open and bank bag/slot updates.",
    }
end

function BR:OpenBagPriorityMatrix()
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("bag")
    end
    pcall(BR.ScanCurrentPlayerBags, BR)
    if NS and NS.Roster and NS.Roster.ScanAll then
        pcall(NS.Roster.ScanAll, NS.Roster, true)
    end

    if not BR.matrixFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineBagPriorityMatrixFrame", UIParent, template)
        f:SetSize(BAG_MATRIX_FRAME_W, 568)
        f:SetPoint("CENTER", UIParent, "CENTER", 12, 12)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBagMatrixBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineBagPriorityMatrixFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local sourcesBtn = CreateFrame("Button", "WOWEngineBagSourcesBtn", f, "UIPanelButtonTemplate")
        sourcesBtn:SetSize(112, 22)
        sourcesBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
        FitBagBtnText(sourcesBtn, "Bag Sources")
        sourcesBtn:SetScript("OnClick", function()
            BR:OpenBagSourcesPopup()
        end)
        sourcesBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:SetText("|cff00aeffWoW: Forever Bag Sources|r", 1, 1, 1)
            GameTooltip:AddLine("View free quest/rare/drop bags, cheapest vendor bags, and reagent bags.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        sourcesBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

        -- FU-088: Matrix Sort Mode Selector (Priority | Reagent Size | Inv Space | Bank Cap)
        BR.matrixSortMode = BR.matrixSortMode or "priority"
        local SORT_MODES = {
            { key = "priority", label = "Sort: Priority" },
            { key = "reagent",  label = "Sort: Reagent Size" },
            { key = "inv",      label = "Sort: Inv Space" },
            { key = "bank",     label = "Sort: Bank Cap" },
        }
        local function GetSortBtnLabel(modeKey)
            for _, m in ipairs(SORT_MODES) do
                if m.key == modeKey then return m.label end
            end
            return "Sort: Priority"
        end
        local sortBtn = CreateFrame("Button", "WOWEngineBagSortBtn", f, "UIPanelButtonTemplate")
        sortBtn:SetSize(134, 22)
        sortBtn:SetPoint("RIGHT", sourcesBtn, "LEFT", -6, 0)
        FitBagBtnText(sortBtn, GetSortBtnLabel(BR.matrixSortMode))
        sortBtn:SetScript("OnClick", function()
            local nextIdx = 1
            for i, m in ipairs(SORT_MODES) do
                if m.key == BR.matrixSortMode then
                    nextIdx = (i % #SORT_MODES) + 1
                    break
                end
            end
            BR.matrixSortMode = SORT_MODES[nextIdx].key
            FitBagBtnText(sortBtn, SORT_MODES[nextIdx].label)
            BR:RefreshBagPriorityMatrix()
        end)
        sortBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:SetText("|cff00aeffBag Matrix Sort Order|r", 1, 1, 1)
            GameTooltip:AddLine("Click to cycle: |cffffd100Priority (Level)|r -> |cff00ff88Reagent Size|r (smallest first) -> |cff69ccf0Inv Space|r -> |cfff5a623Bank Cap|r.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        sortBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.sortBtn = sortBtn

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetPoint("RIGHT", sortBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Bag Upgrade Priority Matrix|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", sortBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        f.subtitle = subtitle

        -- Dual-Row Column Header Bar (Inventory Bags top row + Bank Bags bottom row)
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -56)
        colHeader:SetPoint("TOPRIGHT", -38, -56)
        colHeader:SetHeight(44)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        f.chBg = chBg
        local initSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
        local initStrip = (initSpec and initSpec.stripBgColor) or { 0.05, 0.14, 0.30, 0.96 }
        if chBg.SetColorTexture then chBg:SetColorTexture(initStrip[1], initStrip[2], initStrip[3], initStrip[4]) end

        local chMidLine = colHeader:CreateTexture(nil, "ARTWORK")
        chMidLine:SetPoint("LEFT", colHeader, "LEFT", 4, 0)
        chMidLine:SetPoint("RIGHT", colHeader, "RIGHT", -4, 0)
        chMidLine:SetHeight(1)
        if chMidLine.SetColorTexture then chMidLine:SetColorTexture(0.95, 0.78, 0.18, 0.25) end
        f.chMidLine = chMidLine

        local hChar = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hChar:SetPoint("TOPLEFT", colHeader, "TOPLEFT", 8, -4)
        hChar:SetSize(BAG_MATRIX_CHAR_W, 16)
        hChar:SetJustifyH("LEFT")
        if hChar.SetWordWrap then hChar:SetWordWrap(false) end
        if hChar.SetMaxLines then hChar:SetMaxLines(1) end
        hChar:SetText("|cffffd100Priority / Character / Lv|r")

        local hBankSub = colHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hBankSub:SetPoint("BOTTOMLEFT", colHeader, "BOTTOMLEFT", 8, 4)
        hBankSub:SetSize(BAG_MATRIX_CHAR_W, 16)
        hBankSub:SetJustifyH("LEFT")
        if hBankSub.SetWordWrap then hBankSub:SetWordWrap(false) end
        if hBankSub.SetMaxLines then hBankSub:SetMaxLines(1) end
        hBankSub:SetText("|cff88ccffBank Vault & Bank Bag Slots|r")

        for _, sc in ipairs(BAG_MATRIX_INV_COLS) do
            local h = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("TOPLEFT", colHeader, "TOPLEFT", sc.x, -4)
            h:SetSize(sc.w, 16)
            h:SetJustifyH("CENTER")
            if h.SetWordWrap then h:SetWordWrap(false) end
            if h.SetMaxLines then h:SetMaxLines(1) end
            h:SetText("|cff00aeff" .. sc.lbl .. "|r")
        end

        for _, bc in ipairs(BAG_MATRIX_BANK_COLS) do
            local h = colHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            h:SetPoint("BOTTOMLEFT", colHeader, "BOTTOMLEFT", bc.x, 4)
            h:SetSize(bc.w, 16)
            h:SetJustifyH("CENTER")
            if h.SetWordWrap then h:SetWordWrap(false) end
            if h.SetMaxLines then h:SetMaxLines(1) end
            h:SetText("|cfff5a623" .. bc.lbl .. "|r")
        end

        local scroll = CreateFrame("ScrollFrame", "WOWEngineBagPriorityScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 54)
        if scroll.SetClipsChildren then scroll:SetClipsChildren(true) end
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(BAG_MATRIX_CHILD_W, 410)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Opaque themed footer bar above ScrollFrame level so scrolled rows can never bleed behind buttons
        local footerBar = CreateFrame("Frame", nil, f)
        local initInset = (initSpec and initSpec.window and tonumber(initSpec.window.headerInset)) or 4
        footerBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", initInset, initInset)
        footerBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -initInset, initInset)
        footerBar:SetHeight(46 - initInset)
        footerBar:SetFrameLevel((scroll:GetFrameLevel() or 10) + 2)
        f.footerBar = footerBar

        local footBg = footerBar:CreateTexture(nil, "BACKGROUND")
        footBg:SetAllPoints(footerBar)
        local initUnderlay = (initSpec and initSpec.window and initSpec.window.underlayColor) or { 0.039, 0.098, 0.184, 0.99 }
        if footBg.SetColorTexture then footBg:SetColorTexture(initUnderlay[1], initUnderlay[2], initUnderlay[3], 1.0) end
        f.footBg = footBg

        local footLine = footerBar:CreateTexture(nil, "ARTWORK")
        footLine:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 10, 0)
        footLine:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", -10, 0)
        footLine:SetHeight(1)
        local initBorder = (initSpec and initSpec.panel and initSpec.panel.borderColor)
            or (initSpec and initSpec.window and initSpec.window.borderColor)
            or { 0.95, 0.78, 0.18, 0.45 }
        if footLine.SetColorTexture then footLine:SetColorTexture(initBorder[1], initBorder[2], initBorder[3], 0.45) end
        f.footLine = footLine

        -- Footer Controls (16px clear margin below ScrollFrame bottom at y=54)
        local scanBtn = CreateFrame("Button", nil, footerBar, "UIPanelButtonTemplate")
        scanBtn:SetSize(120, 24)
        scanBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
        FitBagBtnText(scanBtn, "Scan & Refresh")
        scanBtn:SetScript("OnClick", function()
            if NS and NS.Roster and NS.Roster.ScanAll then pcall(NS.Roster.ScanAll, NS.Roster, true) end
            pcall(BR.ScanCurrentPlayerBags, BR)
            -- Perform a live bank scan when at the Bank so removed/swapped B1-B8 bags update immediately
            local pName = (C and C.GetPlayerName and C.GetPlayerName()) or "Current Character"
            if IsPlayerAtBank() then
                local okBank, snapOrErr = pcall(BR.ScanCurrentPlayerBankBags, BR, true)
                if not okBank and NS and type(NS.Print) == "function" then
                    NS:Print("|cffff4444Bank scan error:|r " .. tostring(snapOrErr))
                elseif okBank and type(snapOrErr) == "table" and NS and type(NS.Print) == "function" then
                    local parts = {}
                    for i = 1, 8 do
                        local s = snapOrErr.slots and snapOrErr.slots[i]
                        if s and s.purchased then
                            table.insert(parts, string.format("B%d: %ds%s", i, tonumber(s.slots) or 0, s.name and (" (" .. s.name .. ")") or ""))
                        end
                    end
                    NS:Print(string.format("|cff00ff88Refreshed %s|r — Bank %d/%d slots: %s",
                        tostring(pName), tonumber(snapOrErr.purchasedSlots) or 0, tonumber(snapOrErr.maxBankSlots) or 8,
                        (#parts > 0) and table.concat(parts, ", ") or "Vault only"))
                end
            elseif NS and type(NS.Print) == "function" then
                NS:Print(string.format("|cff00aeffRefreshed inventory bags for %s.|r |cffffd100Open your Bank at a Banker|r to live-refresh B1-B8 bank bags.", tostring(pName)))
            end
            BR:RefreshBagPriorityMatrix()
        end)

        local chatBtn = CreateFrame("Button", nil, footerBar, "UIPanelButtonTemplate")
        chatBtn:SetSize(102, 24)
        chatBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
        FitBagBtnText(chatBtn, "Print to Chat")
        chatBtn:SetScript("OnClick", function() BR:PrintBagStatus() end)

        local hubBtn = CreateFrame("Button", nil, footerBar, "UIPanelButtonTemplate")
        hubBtn:SetSize(110, 24)
        hubBtn:SetPoint("LEFT", chatBtn, "RIGHT", 6, 0)
        FitBagBtnText(hubBtn, "Spreadsheets v")
        hubBtn:SetScript("OnClick", function(self)
            if NS and type(NS.ToggleMatrixSwitcherMenu) == "function" then
                NS:ToggleMatrixSwitcherMenu(self, "bag_priority")
            elseif NS and NS.OpenMatricesHub then
                NS:OpenMatricesHub()
            end
        end)

        local closeFoot = CreateFrame("Button", nil, footerBar, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
        FitBagBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local footSummary = footerBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footSummary:SetPoint("LEFT", hubBtn, "RIGHT", 10, 0)
        footSummary:SetPoint("RIGHT", closeFoot, "LEFT", -10, 0)
        footSummary:SetJustifyH("CENTER")
        if footSummary.SetWordWrap then footSummary:SetWordWrap(false) end
        f.footSummary = footSummary

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = subtitle,
                onThemeChanged = function(frame, _, spec)
                    if type(spec) ~= "table" then return end
                    local sc = spec.stripBgColor or { 0.05, 0.14, 0.30, 0.96 }
                    if frame.chBg and frame.chBg.SetColorTexture then
                        frame.chBg:SetColorTexture(sc[1], sc[2], sc[3], sc[4])
                    end
                    local lineC = (spec.panel and spec.panel.borderColor)
                        or (spec.window and spec.window.borderColor)
                        or { 0.95, 0.78, 0.18, 0.45 }
                    if frame.chMidLine and frame.chMidLine.SetColorTexture then
                        frame.chMidLine:SetColorTexture(lineC[1], lineC[2], lineC[3], 0.32)
                    end
                    if frame.footerBar then
                        local ins = (spec.window and tonumber(spec.window.headerInset)) or 4
                        frame.footerBar:ClearAllPoints()
                        frame.footerBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", ins, ins)
                        frame.footerBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -ins, ins)
                        frame.footerBar:SetHeight(math.max(34, 46 - ins))
                    end
                    if frame.footBg and frame.footBg.SetColorTexture then
                        local uc = (spec.window and spec.window.underlayColor) or { 0.039, 0.098, 0.184, 0.99 }
                        frame.footBg:SetColorTexture(uc[1], uc[2], uc[3], 1.0)
                    end
                    if frame.footLine and frame.footLine.SetColorTexture then
                        frame.footLine:SetColorTexture(lineC[1], lineC[2], lineC[3], 0.45)
                    end
                    local evenC = spec.rowEvenColor or { 0.04, 0.10, 0.21, 0.58 }
                    local oddC = spec.rowOddColor or { 0.04, 0.10, 0.21, 0.32 }
                    if type(frame.rows) == "table" then
                        for idx, r in ipairs(frame.rows) do
                            if r and r.bg and r.bg.SetColorTexture then
                                local c = (idx % 2 == 0) and evenC or oddC
                                r.bg:SetColorTexture(c[1], c[2], c[3], c[4])
                            end
                            if type(r.slotBars) == "table" then
                                for _, sb in ipairs(r.slotBars) do ApplyMiniBarTheme(sb, spec) end
                            end
                            if r.totBar then ApplyMiniBarTheme(r.totBar, spec) end
                            if r.bankBaseBar then ApplyMiniBarTheme(r.bankBaseBar, spec) end
                            if type(r.bankSlotBars) == "table" then
                                for _, bb in ipairs(r.bankSlotBars) do ApplyMiniBarTheme(bb, spec) end
                            end
                            if r.bankTotBar then ApplyMiniBarTheme(r.bankTotBar, spec) end
                        end
                    end
                end,
            })
        end

        if NS and type(NS.AttachMatrixSwitcherButton) == "function" then
            NS:AttachMatrixSwitcherButton(f, "bag_priority", {
                closeBtn = closeBtn, titleFS = title, subFS = subtitle, existingHubBtns = { hubBtn },
            })
        end

        BR.matrixFrame = f
    end

    if NS and type(NS.ApplySharedMatrixPosition) == "function" then
        NS:ApplySharedMatrixPosition(BR.matrixFrame)
    end
    -- Show frame BEFORE Refresh so FontString width measurements in FitMiniBarText run on a visible layout (ERR-032)
    BR.matrixFrame:Show()
    BR.matrixFrame:Raise()
    BR:RefreshBagPriorityMatrix()
end

function BR:ToggleBagPriorityMatrix()
    if BR.matrixFrame and BR.matrixFrame.IsShown and BR.matrixFrame:IsShown() then
        BR.matrixFrame:Hide()
    else
        BR:OpenBagPriorityMatrix()
    end
end

function BR:RefreshBagPriorityMatrix()
    local f = BR.matrixFrame
    if not f or not f.scrollChild then return end
    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}
    local list = {}
    for _, info in pairs(roster) do
        if type(info) == "table" and info.verified and ((info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic") or C.IsCurrentPlayer(info.name)) then
            table.insert(list, info)
        end
    end

    local sortMode = BR.matrixSortMode or "priority"
    table.sort(list, function(a, b)
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        local pa, pb = tonumber(a.playedTime) or 0, tonumber(b.playedTime) or 0
        local sa, ra = ComputeStandardInvBagSlots(a)
        local sb, rb = ComputeStandardInvBagSlots(b)
        if sortMode == "reagent" then
            if ra ~= rb then return ra < rb end
            if la ~= lb then return la > lb end
            if sa ~= sb then return sa < sb end
        elseif sortMode == "inv" then
            if sa ~= sb then return sa < sb end
            if ra ~= rb then return ra < rb end
            if la ~= lb then return la > lb end
        elseif sortMode == "bank" then
            local ba = BR:GetCachedBankData(a.name, a)
            local bb = BR:GetCachedBankData(b.name, b)
            local bca = (type(ba) == "table" and tonumber(ba.totalBankCapacity)) or 0
            local bcb = (type(bb) == "table" and tonumber(bb.totalBankCapacity)) or 0
            if bca ~= bcb then return bca < bcb end
            if la ~= lb then return la > lb end
        else
            if la ~= lb then return la > lb end
            if pa ~= pb then return pa > pb end
            if (sa + ra) ~= (sb + rb) then return (sa + ra) > (sb + rb) end
        end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)

    local child = f.scrollChild
    local curY = 2
    local scannedCount = 0
    local upgradeNeededCount = 0
    local bankScannedCount = 0
    local curThemeSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil

    for idx, info in ipairs(list) do
        local isScanned = (type(info.equippedBags) == "table")
        if isScanned then
            scannedCount = scannedCount + 1
            local stdTot, rgtTot = ComputeStandardInvBagSlots(info)
            if stdTot < 64 or rgtTot < 16 then
                upgradeNeededCount = upgradeNeededCount + 1
            end
        end
        local bankData = BR:GetCachedBankData(info.name, info)
        if type(bankData) == "table" then
            bankScannedCount = bankScannedCount + 1
        end

        local row = f.rows[idx]
        if not row then
            row = CreateFrame("Frame", nil, child)
            row:SetHeight(66)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg

            local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            nameTxt:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -7)
            nameTxt:SetWidth(BAG_MATRIX_CHAR_W)
            nameTxt:SetJustifyH("LEFT")
            if nameTxt.SetWordWrap then nameTxt:SetWordWrap(false) end
            if nameTxt.SetMaxLines then nameTxt:SetMaxLines(1) end
            row.nameTxt = nameTxt

            local metaTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            metaTxt:SetPoint("TOPLEFT", nameTxt, "BOTTOMLEFT", 0, -4)
            metaTxt:SetWidth(BAG_MATRIX_CHAR_W)
            metaTxt:SetJustifyH("LEFT")
            if metaTxt.SetWordWrap then metaTxt:SetWordWrap(false) end
            if metaTxt.SetMaxLines then metaTxt:SetMaxLines(1) end
            row.metaTxt = metaTxt

            local bankMetaTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            bankMetaTxt:SetPoint("TOPLEFT", metaTxt, "BOTTOMLEFT", 0, -4)
            bankMetaTxt:SetWidth(BAG_MATRIX_CHAR_W)
            bankMetaTxt:SetJustifyH("LEFT")
            if bankMetaTxt.SetWordWrap then bankMetaTxt:SetWordWrap(false) end
            if bankMetaTxt.SetMaxLines then bankMetaTxt:SetMaxLines(1) end
            row.bankMetaTxt = bankMetaTxt

            -- Line 1 (Inventory Bags 1..4 + Reagent + Inv Total — 1:1 with BAG_MATRIX_INV_COLS)
            row.slotBars = {}
            for sIdx = 1, 5 do
                local col = BAG_MATRIX_INV_COLS[sIdx]
                local sb = CreateBagMiniBar(row, col.w, 22)
                sb:SetPoint("TOPLEFT", row, "TOPLEFT", col.x, -7)
                row.slotBars[sIdx] = sb
            end

            local invTotCol = BAG_MATRIX_INV_COLS[6]
            local totBar = CreateBagMiniBar(row, invTotCol.w, 22)
            totBar:SetPoint("TOPLEFT", row, "TOPLEFT", invTotCol.x, -7)
            row.totBar = totBar

            -- Line 2 (Bank Vault -1 [48-slot Forever 8x6] + Bank Bag Slots B1..B8 + Bank Total Capacity — 1:1 with BAG_MATRIX_BANK_COLS)
            local vaultCol = BAG_MATRIX_BANK_COLS[1]
            local bankBaseBar = CreateBagMiniBar(row, vaultCol.w, 22)
            bankBaseBar:SetPoint("TOPLEFT", row, "TOPLEFT", vaultCol.x, -36)
            row.bankBaseBar = bankBaseBar

            row.bankSlotBars = {}
            for bIdx = 1, 8 do
                local col = BAG_MATRIX_BANK_COLS[bIdx + 1]
                local bb = CreateBagMiniBar(row, col.w, 22)
                bb:SetPoint("TOPLEFT", row, "TOPLEFT", col.x, -36)
                row.bankSlotBars[bIdx] = bb
            end

            local bankTotCol = BAG_MATRIX_BANK_COLS[10]
            local bankTotBar = CreateBagMiniBar(row, bankTotCol.w, 22)
            bankTotBar:SetPoint("TOPLEFT", row, "TOPLEFT", bankTotCol.x, -36)
            row.bankTotBar = bankTotBar

            f.rows[idx] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if row.bg and row.bg.SetColorTexture then
            local evenC = (curThemeSpec and curThemeSpec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.58 }
            local oddC = (curThemeSpec and curThemeSpec.rowOddColor) or { 0.04, 0.10, 0.21, 0.32 }
            local c = (idx % 2 == 0) and evenC or oddC
            row.bg:SetColorTexture(c[1], c[2], c[3], c[4])
        end

        local cHex = GetBagMatrixClassHex(info.class)
        local selfTag = C.IsCurrentPlayer(info.name) and " |cff00aeff(You)|r" or ""
        row.nameTxt:SetText(string.format("|cffffd100#%d|r |c%s%s|r%s", idx, cHex, tostring(info.name or "?"), selfTag))

        local hrs = math.floor((tonumber(info.playedTime) or 0) / 3600)
        local playedStr = (hrs > 0) and (hrs .. "h played") or "Lv priority"
        row.metaTxt:SetText(string.format("|cffaaaaaaLv%d • %s|r", tonumber(info.level) or 0, playedStr))

        if row.bankMetaTxt then
            if type(bankData) == "table" then
                row.bankMetaTxt:SetText(string.format("|cfff5a623Bank:|r |cff00ff88%d/%d|r slots • |cffffffff%d/%d|r free",
                    tonumber(bankData.purchasedSlots) or 0,
                    tonumber(bankData.maxBankSlots) or 8,
                    tonumber(bankData.totalBankFree) or 0,
                    tonumber(bankData.totalBankCapacity) or 0))
            else
                row.bankMetaTxt:SetText("|cff778899Bank: Visit Bank to refresh|r")
            end
        end

        for sIdx = 1, 5 do
            local sData = isScanned and info.equippedBags[sIdx] or nil
            ApplyMiniBarTheme(row.slotBars[sIdx], curThemeSpec)
            UpdateBagSlotBar(row.slotBars[sIdx], sData, sIdx, info.name, isScanned)
        end
        ApplyMiniBarTheme(row.totBar, curThemeSpec)
        UpdateBagTotalBar(row.totBar, info, idx)

        ApplyMiniBarTheme(row.bankBaseBar, curThemeSpec)
        UpdateBankBaseBar(row.bankBaseBar, bankData, info.name)
        for bIdx = 1, 8 do
            ApplyMiniBarTheme(row.bankSlotBars[bIdx], curThemeSpec)
            UpdateBankSlotBar(row.bankSlotBars[bIdx], bankData, bIdx, info.name)
        end
        ApplyMiniBarTheme(row.bankTotBar, curThemeSpec)
        UpdateBankTotalBar(row.bankTotBar, bankData, info.name)

        row:Show()
        curY = curY + 68
    end

    for i = #list + 1, #f.rows do
        f.rows[i]:Hide()
    end

    child:SetHeight(math.max(410, curY + 10))
    if f.scroll then
        if f.scroll.UpdateScrollChildRect then
            pcall(f.scroll.UpdateScrollChildRect, f.scroll)
        end
        if f.scroll.GetVerticalScroll and f.scroll.GetVerticalScrollRange and f.scroll.SetVerticalScroll then
            local okC, curS = pcall(f.scroll.GetVerticalScroll, f.scroll)
            local okR, maxS = pcall(f.scroll.GetVerticalScrollRange, f.scroll)
            if okC and okR and type(curS) == "number" and type(maxS) == "number" and curS > maxS then
                pcall(f.scroll.SetVerticalScroll, f.scroll, math.max(0, maxS))
            end
        end
    end

    local realm, faction = NS:GetContextKeys()
    f.subtitle:SetText(string.format("%s (%s) — Inventory Bags (1-4 + Reagent) & Forever 48-Slot Bank Vault + Bank Bags (B1-B8).", tostring(realm), tostring(faction)))
    f.footSummary:SetText(string.format("|cff00aeff%d Alts|r (%d inv • %d bank) • |cffffd100%d need upgrades|r", #list, scannedCount, bankScannedCount, upgradeNeededCount))
end

-- ============================================================
-- FU-023: VERIFIED WoW: FOREVER (1.60.1) BAG SOURCES POP-UP
-- ============================================================
local FOREVER_BAG_SOURCES = {
    -- Free Quests
    { name = "Kodo Hide Bag",           slots = 6,  cat = "QUEST",  faction = "Horde",    cost = "Free (Quest)", zone = "Mulgore",              x = 47.0, y = 57.0, source = "Quest: Swoop Hunting (Bloodhoof Village)", bop = false, note = "Fast early Lv 5-10 Horde starter bag." },
    { name = "Old Blanchy's Feed Pouch",slots = 8,  cat = "QUEST",  faction = "Alliance", cost = "Free (Quest)", zone = "Westfall",             x = 60.0, y = 19.4, source = "Quest: Poor Old Blanchy (Verna Furlbrow)", bop = false, note = "Easy Lv 10-14 Alliance quest reward." },
    { name = "Deviate Hide Pack",       slots = 10, cat = "QUEST",  faction = "Both",     cost = "Free (Quest)", zone = "The Barrens",          x = 46.0, y = 36.4, source = "Quest: Deviate Eradication (Wailing Caverns)", bop = false, note = "Guaranteed 10-slot bag from WC dungeon quest." },
    { name = "Darkmoon Storage Box",    slots = 14, cat = "QUEST",  faction = "Both",     cost = "50 DMF Tickets",zone = "Mulgore",             x = 37.2, y = 37.6, source = "Darkmoon Faire Prize Turn-In (Mulgore / Elwynn)", bop = true,  note = "Free 14-slot BoP bag via Darkmoon Faire tickets." },
    -- Rare Spawns & Drops
    { name = "Gnoll Hide Sack",         slots = 8,  cat = "DROP",   faction = "Both",     cost = "Free (Drop)",  zone = "Elwynn Forest",        x = 27.0, y = 86.7, source = "Hogger & Low-Level Gnoll Drops", bop = false, note = "Reliable early 8-slot drop around Lv 10-15." },
    { name = "Journeyman's Backpack",   slots = 14, cat = "DROP",   faction = "Both",     cost = "Free (Drop)",  zone = "Stranglethorn Vale",   x = 35.0, y = 30.0, source = "World Drop & Rare Spawns (Lv 35-55)", bop = false, note = "BoE 14-slot drop — mail to lowest-bag alt." },
    { name = "Traveler's Backpack",     slots = 16, cat = "DROP",   faction = "Both",     cost = "Free (Drop)",  zone = "Eastern Plaguelands",  x = 51.0, y = 44.0, source = "High-Level Rare Spawns & Lv 45-60 Drops", bop = false, note = "BoE 16-slot drop — hits 4x16 target cap." },
    { name = "Panther Hide Sack",       slots = 18, cat = "DROP",   faction = "Both",     cost = "Free (Boss)",  zone = "Stranglethorn Vale",   x = 53.9, y = 17.6, source = "High Priestess Arlokk (Zul'Gurub)", bop = true,  note = "18-slot BoP raid drop." },
    { name = "Onyxia Hide Backpack",    slots = 18, cat = "DROP",   faction = "Both",     cost = "Free (Boss)",  zone = "Dustwallow Marsh",     x = 52.6, y = 76.4, source = "Onyxia (Guaranteed Drop — Onyxia's Lair)", bop = true, note = "Guaranteed 18-slot BoP bag on Onyxia kill." },
    -- Cheapest Worthwhile Vendor Bags
    { name = "Small Brown Pouch",       slots = 6,  cat = "VENDOR", faction = "Both",     cost = "5s (Vendor)",  zone = "Orgrimmar",            x = 53.0, y = 69.2, source = "Capital & Starting Zone Bag Vendors (SW / Org)", bop = false, note = "Cheapest 6-slot filler for brand-new alts." },
    { name = "Brown Leather Satchel",   slots = 8,  cat = "VENDOR", faction = "Both",     cost = "25s (Vendor)", zone = "Stormwind City",       x = 56.2, y = 64.4, source = "Capital Bag Vendors (SW Trade / Org Valley)", bop = false, note = "Best cheap vendor upgrade before Tailoring." },
    { name = "Heavy Brown Bag",         slots = 10, cat = "VENDOR", faction = "Both",     cost = "2g (Vendor)",  zone = "Orgrimmar",            x = 53.0, y = 69.2, source = "Capital Bag Vendors (Skip 10g 12-slot vendor!)", bop = false, note = "Last worthwhile vendor bag — use Tailor craft for 12+." },
    -- Crafted & Reagent / Specialty Bags (WoW: Forever 1.60.1 Verified)
    { name = "Green Silk Pack",         slots = 12, cat = "REAGENT",faction = "Both",     cost = "Tailoring 140",zone = "Stranglethorn Vale",   x = 38.0, y = 42.0, source = "World Drop Pattern: Green Silk Pack (Lvl 27-39 Mobs — STV, Desolace, Arathi / Iron & Strong Iron Lockboxes & Chests)", bop = false, note = "Forever 1.60.1: 12-slot bag at Tailoring 140 (5x Bolt of Silk Cloth, 3x Heavy Leather)." },
    { name = "Mageweave Bag",           slots = 12, cat = "REAGENT",faction = "Both",     cost = "Tailoring 210",zone = "Orgrimmar",            x = 63.2, y = 50.6, source = "Crafted (4x Bolt of Mageweave + 2x Heavy Silken)", bop = false, note = "Way cheaper than 10g vendor Huge Brown Sack." },
    { name = "Runecloth Bag",           slots = 14, cat = "REAGENT",faction = "Both",     cost = "Tailoring 260",zone = "Winterspring",         x = 61.2, y = 38.6, source = "Crafted (Pattern: Qia in Everlook — BoE)", bop = false, note = "Best gold-per-slot regular bag for alt armies." },
    { name = "Mooncloth Bag",           slots = 18, cat = "REAGENT",faction = "Both",     cost = "Tailoring 255",zone = "Eastern Plaguelands",  x = 52.0, y = 50.0, source = "World Drop Pattern: Mooncloth Bag (Lvl 54-60 Mobs — EPL, WPL, Winterspring, Silithus)", bop = false, note = "Forever 1.60.1: 18-slot BoE crafted bag (Tailoring 255)." },
    { name = "Bottomless Bag",          slots = 20, cat = "REAGENT",faction = "Both",     cost = "Tailoring 300",zone = "Silithus",             x = 52.0, y = 48.0, source = "World Drop Pattern: Bottomless Bag (Lvl 58-60 Elites — Silithus, EPL, Winterspring)", bop = false, note = "Forever 1.60.1: 20-slot pinnacle crafted bag (Tailoring 300)." },
    { name = "Enchanted Mageweave Pouch",slots = 16,cat = "REAGENT",faction = "Both",     cost = "Tailoring 225",zone = "Orgrimmar",            x = 63.2, y = 50.6, source = "Specialty Enchanting Bag (Crafted)", bop = false, note = "Holds Enchanting dusts/essences/shards cleanly." },
    { name = "Cenarion Herb Bag",       slots = 20, cat = "REAGENT",faction = "Both",     cost = "Tailoring 275",zone = "Silithus",             x = 51.8, y = 39.4, source = "Specialty Herbalism Bag (Cenarion Circle)", bop = false, note = "20-slot dedicated herb bag for gatherers." },
    { name = "Reagent Bag (Slot 5)",    slots = 16, cat = "REAGENT",faction = "Both",     cost = "Craft / Vendor",zone = "Orgrimmar",           x = 53.0, y = 69.2, source = "WoW: Forever Dedicated 5th Reagent Slot", bop = false, note = "Equip in Slot 5 so crafting reagents stay separate." },
}

local BAG_SOURCE_CAT_COLORS = {
    QUEST   = "|cff00ff88[Free Quest]|r",
    DROP    = "|cffa335ee[Rare / Drop]|r",
    VENDOR  = "|cffffd100[Cheap Vendor]|r",
    REAGENT = "|cff00ccff[Craft / Rgt]|r",
}

function BR:RefreshBagSourcesPopup()
    local f = BR.sourcesFrame
    if not f or not f.scrollChild then return end
    local activeCat = f.activeCat or "ALL"
    local _, playerFaction = NS:GetContextKeys()

    local list = {}
    for _, src in ipairs(FOREVER_BAG_SOURCES) do
        local catOk = (activeCat == "ALL") or (src.cat == activeCat)
        local facOk = (src.faction == "Both") or (not playerFaction) or (src.faction == playerFaction)
        if catOk and facOk then
            table.insert(list, src)
        end
    end

    local child = f.scrollChild
    local curY = 2
    for idx, src in ipairs(list) do
        local row = f.rows[idx]
        if not row then
            row = CreateFrame("Button", nil, child)
            row:SetHeight(40)
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg

            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(row)
            if hl.SetColorTexture then hl:SetColorTexture(0.18, 0.42, 0.72, 0.28) end

            local topFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            topFS:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
            topFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -112, -4)
            topFS:SetJustifyH("LEFT")
            if topFS.SetWordWrap then topFS:SetWordWrap(false) end
            if topFS.SetMaxLines then topFS:SetMaxLines(1) end
            row.topFS = topFS

            local costFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            costFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -4)
            costFS:SetWidth(100)
            costFS:SetJustifyH("RIGHT")
            if costFS.SetWordWrap then costFS:SetWordWrap(false) end
            row.costFS = costFS

            local botFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            botFS:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 5)
            botFS:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 5)
            botFS:SetJustifyH("LEFT")
            if botFS.SetWordWrap then botFS:SetWordWrap(false) end
            if botFS.SetMaxLines then botFS:SetMaxLines(1) end
            row.botFS = botFS

            row:SetScript("OnClick", function(self)
                local d = self._data
                if not d then return end
                if NS and NS.MapPins and type(NS.MapPins.SetPin) == "function" and d.zone and d.x and d.y then
                    NS.MapPins:SetPin(d.zone, d.x, d.y, d.name .. " (" .. tostring(d.slots) .. "-slot)")
                    NS:Print(string.format("|cff00ff88Map Pin Set:|r %s — %s (%.1f, %.1f)", d.name, d.zone, d.x, d.y))
                else
                    NS:Print(string.format("%s (%d-slot) — %s (%s)", d.name, d.slots, d.source, d.zone))
                end
            end)
            row:SetScript("OnEnter", function(self)
                local d = self._data
                if not d then return end
                C.ShowBlizzardItemTooltip(self, d.itemLink, d.itemID, "ANCHOR_RIGHT", function(tt, hasBlizz)
                    if not hasBlizz then
                        tt:SetText(string.format("|cffffd100%s|r (%d-slot)", d.name, d.slots), 1, 1, 1)
                    end
                    tt:AddLine("Source: " .. tostring(d.source), 0.9, 0.9, 0.9, true)
                    tt:AddLine("Cost: " .. tostring(d.cost) .. " • Zone: " .. tostring(d.zone), 0.6, 0.85, 1, true)
                    if d.bop then
                        tt:AddLine("Binding: Bind on Pickup (BoP / Soulbound)", 1, 0.45, 0.4, true)
                    else
                        tt:AddLine("Binding: Bind on Equip / Tradeable to Alts", 0.3, 1, 0.5, true)
                    end
                    if d.note then
                        tt:AddLine(d.note, 0.85, 0.85, 0.75, true)
                    end
                    tt:AddLine("Click to place a Map Pin for this source.", 0.4, 0.9, 1, true)
                end)
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)

            f.rows[idx] = row
        end

        row._data = src
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if row.bg and row.bg.SetColorTexture then
            local spec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
            local evenC = (spec and spec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.58 }
            local oddC = (spec and spec.rowOddColor) or { 0.04, 0.10, 0.21, 0.32 }
            local c = (idx % 2 == 0) and evenC or oddC
            row.bg:SetColorTexture(c[1], c[2], c[3], c[4])
        end

        local catTag = BAG_SOURCE_CAT_COLORS[src.cat] or ""
        local bopTag = src.bop and " |cffff6655[BoP]|r" or " |cff00ff88[BoE]|r"
        row.topFS:SetText(string.format("%s |cffffffff%d-slot|r |cffffd100%s|r%s", catTag, src.slots, src.name, bopTag))
        row.costFS:SetText("|cffdddddd" .. tostring(src.cost) .. "|r")
        row.botFS:SetText(string.format("|cffaaaaaa%s — %s (%s)|r", tostring(src.source), tostring(src.zone), tostring(src.note or "")))
        row:Show()
        curY = curY + 42
    end

    for i = #list + 1, #f.rows do
        f.rows[i]:Hide()
    end

    child:SetHeight(math.max(300, curY + 10))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end
    if f.countFS then
        f.countFS:SetText(string.format("|cff00aeff%d verified WoW: Forever (1.60.1) sources|r — Click any row to place a Map Pin.", #list))
    end
end

function BR:OpenBagSourcesPopup()
    if not BR.sourcesFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineBagSourcesFrame", UIParent, template)
        f:SetSize(640, 460)
        f:SetPoint("CENTER", UIParent, "CENTER", 36, -12)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBagMatrixBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineBagSourcesFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(42)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -9)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100WoW: Forever Bag Sources|r")

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        if sub.SetWordWrap then sub:SetWordWrap(false) end
        sub:SetText("Verified 1.60.1 free quest/drop bags, cheapest vendor bags & reagent/specialty bags.")

        f.activeCat = "ALL"
        local filterDefs = {
            { key = "ALL",     lbl = "All",          w = 54 },
            { key = "QUEST",   lbl = "Free Quests",  w = 96 },
            { key = "DROP",    lbl = "Rare / Drops", w = 100 },
            { key = "VENDOR",  lbl = "Cheap Vendor", w = 104 },
            { key = "REAGENT", lbl = "Craft / Rgt",  w = 96 },
        }
        local fx = 14
        for _, fd in ipairs(filterDefs) do
            local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            btn:SetSize(fd.w, 22)
            btn:SetPoint("TOPLEFT", f, "TOPLEFT", fx, -52)
            FitBagBtnText(btn, fd.lbl)
            btn:SetScript("OnClick", function()
                f.activeCat = fd.key
                BR:RefreshBagSourcesPopup()
            end)
            fx = fx + fd.w + 6
        end

        local scroll = CreateFrame("ScrollFrame", "WOWEngineBagSourcesScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -80)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -36, 40)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(584, 320)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        local countFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        countFS:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
        countFS:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -104, 14)
        countFS:SetJustifyH("LEFT")
        if countFS.SetWordWrap then countFS:SetWordWrap(false) end
        f.countFS = countFS

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(80, 22)
        closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)
        FitBagBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 42,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = sub,
                onThemeChanged = function(frame, _, spec)
                    if type(spec) ~= "table" then return end
                    local evenC = spec.rowEvenColor or { 0.04, 0.10, 0.21, 0.58 }
                    local oddC = spec.rowOddColor or { 0.04, 0.10, 0.21, 0.32 }
                    if type(frame.rows) == "table" then
                        for idx, r in ipairs(frame.rows) do
                            if r and r.bg and r.bg.SetColorTexture then
                                local c = (idx % 2 == 0) and evenC or oddC
                                r.bg:SetColorTexture(c[1], c[2], c[3], c[4])
                            end
                        end
                    end
                end,
            })
        end

        BR.sourcesFrame = f
    end

    BR:RefreshBagSourcesPopup()
    BR.sourcesFrame:Show()
    BR.sourcesFrame:Raise()
end

-- ============================================================
-- FU-038: BAG BiS VISUAL TAG & TOOLTIP CUE (Read-Only, Manual Vendor Only)
-- ============================================================
local function IsWoWThemeActive()
    return (NS and NS.Theme and type(NS.Theme.GetMode) == "function" and NS.Theme:GetMode() == "wow") and true or false
end

local function ApplyBiSBadgeVisual(badge, activeMode)
    if not badge then return end
    local wowTheme = IsWoWThemeActive()
    local isPvP = (activeMode == "PVP")
    if badge.bg and badge.bg.SetColorTexture then
        if wowTheme then
            if isPvP then
                badge.bg:SetColorTexture(0.28, 0.06, 0.06, 0.94)
            else
                badge.bg:SetColorTexture(0.10, 0.08, 0.04, 0.94)
            end
        else
            if isPvP then
                badge.bg:SetColorTexture(0.26, 0.07, 0.14, 0.94)
            else
                badge.bg:SetColorTexture(0.04, 0.10, 0.19, 0.94) -- #0A192F
            end
        end
    end
    if badge.border and badge.border.SetColorTexture then
        if isPvP then
            badge.border:SetColorTexture(0.98, 0.42, 0.34, 0.96)
        elseif wowTheme then
            badge.border:SetColorTexture(0.95, 0.78, 0.18, 0.96)
        else
            badge.border:SetColorTexture(0.96, 0.65, 0.14, 0.96) -- #F5A623
        end
    end
    if badge.txt then
        badge.txt:SetText(isPvP and "|cffffcc55BiS|r" or "|cfff5a623BiS|r")
    end
end

local function GetOrCreateBagBiSBadge(btn)
    if not btn then return nil end
    if btn._wowEngineBiSBadge then
        return btn._wowEngineBiSBadge
    end
    local badge = CreateFrame("Frame", nil, btn)
    badge:SetSize(26, 12)
    badge:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    badge:SetFrameLevel((btn.GetFrameLevel and btn:GetFrameLevel() or 10) + 6)
    if badge.EnableMouse then badge:EnableMouse(false) end

    local border = badge:CreateTexture(nil, "BORDER")
    border:SetAllPoints(badge)
    badge.border = border

    local bg = badge:CreateTexture(nil, "ARTWORK")
    bg:SetPoint("TOPLEFT", badge, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", -1, 1)
    badge.bg = bg

    local txt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", badge, "CENTER", 0, 0)
    if txt.SetFont then
        local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        pcall(txt.SetFont, txt, fontPath, 9, "THICKOUTLINE")
    end
    badge.txt = txt
    badge:Hide()
    btn._wowEngineBiSBadge = badge
    return badge
end

local function ResolveBagButtonItem(btn, fallbackBagID)
    if not btn then return nil, nil end
    local bagID = fallbackBagID
    local slotID = nil
    if type(btn.GetSlotAndBagID) == "function" then
        local ok, s, b = pcall(btn.GetSlotAndBagID, btn)
        if ok then
            if type(s) == "number" then slotID = s end
            if bagID == nil and type(b) == "number" then bagID = b end
        end
    end
    if bagID == nil then
        if type(btn.GetBagID) == "function" then
            local ok, b = pcall(btn.GetBagID, btn)
            if ok and type(b) == "number" then bagID = b end
        end
        if bagID == nil and type(btn.bagID) == "number" then
            bagID = btn.bagID
        end
        if bagID == nil and type(btn.GetParent) == "function" then
            local p = btn:GetParent()
            if p and type(p.GetID) == "function" then
                local ok, b = pcall(p.GetID, p)
                if ok and type(b) == "number" then bagID = b end
            end
        end
    end
    if slotID == nil and type(btn.GetID) == "function" then
        local ok, s = pcall(btn.GetID, btn)
        if ok and type(s) == "number" then slotID = s end
    end
    return bagID, slotID
end

-- ============================================================
-- FU-058: Completed Quest Item Safe-to-Delete Bag & Bank Tag
-- Strictly visual guidance & manual deletion only (100% Blizzard TOS).
-- Zero false positives: only tags items whose quest(s) are authoritatively
-- verified completed and NOT active or repeatable.
-- ============================================================

local NEVER_DELETE_QUEST_ITEM_IDS = {
    [5134]  = true, -- Small Furry Paw (tradeable DMF turn-in)
    [5117]  = true, -- Vibrant Plume (tradeable DMF turn-in)
    [4582]  = true, -- Soft Bushy Tail (tradeable DMF turn-in)
    [11407] = true, -- Torn Bear Pelt (tradeable DMF turn-in)
    [11404] = true, -- Evil Bat Eye (tradeable DMF turn-in)
    [19933] = true, -- Glowing Scorpid Blood (tradeable DMF turn-in)
    [211527] = true, -- Cozy Sleeping Bag
    [6948]  = true, -- Hearthstone
}

-- Useful soulbound consumable/reward items tied to quests (NEVER flag crimson DEL?; show cyan INFO instead)
local QUEST_CONSUMABLE_INFO_IDS = {
    [211528] = "Soulbound Consumable Reward (Cozy Sleeping Bag chain) — Restores HP/Mana & grants Rested XP. Keep to use or destroy manually if unwanted.", -- Student Fodder
}

-- Quest flag bit constants (cmangos / QuestieDB standard)
local QFLAG_DAILY   = 4096
local QFLAG_WEEKLY  = 32768
local QFLAG_MONTHLY = 65536

local activeQuestCache = { ids = {}, objTexts = {}, builtAt = 0 }

-- 64-bit-safe (IEEE 754 double up to 2^53) bit check for Forever Skyborne race masks & quest flags
local function HasMaskBit(mask, bitVal)
    mask = tonumber(mask)
    bitVal = tonumber(bitVal)
    if not mask or not bitVal or mask <= 0 or bitVal <= 0 then return false end
    return (math.floor(mask / bitVal) % 2) == 1
end

local function SafeIsQuestCompleted(questID)
    questID = tonumber(questID)
    if not questID or questID <= 0 then return false end
    if C_QuestLog and type(C_QuestLog.IsQuestFlaggedCompleted) == "function" then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, questID)
        if ok and done == true then return true end
    end
    if type(IsQuestFlaggedCompleted) == "function" then
        local ok, done = pcall(IsQuestFlaggedCompleted, questID)
        if ok and done == true then return true end
    end
    return false
end

-- Resolve live Questie / LibQuestieDB read-only bridges on WoW: Forever 1.60.1 (cached across slot loops, FU-068)
-- Supports QuestieLoader:ImportModule("QuestieDB"), LibQuestieDB / ItemDB / QuestDB, and legacy _G.QuestieDB.
local cachedQuestieBridge = nil
local lastQuestieProbeAt = 0

local function ResolveQuestieBridge(forceProbe)
    local now = (GetTime and GetTime()) or 0
    if not forceProbe and cachedQuestieBridge then
        if cachedQuestieBridge.source ~= "none" or (now - lastQuestieProbeAt) < 5.0 then
            return cachedQuestieBridge.qdb, cachedQuestieBridge.qplayer, cachedQuestieBridge.itemDB,
                cachedQuestieBridge.questDB, cachedQuestieBridge.lib, cachedQuestieBridge.source
        end
    end
    lastQuestieProbeAt = now

    local qdb = nil
    local qplayer = nil
    local source = "none"

    if type(_G.QuestieLoader) == "table" then
        local mods = _G.QuestieLoader._modules
        if type(mods) == "table" then
            if type(mods["QuestieDB"]) == "table" then
                qdb = mods["QuestieDB"]
                source = "QuestieLoader"
            end
            if type(mods["QuestiePlayer"]) == "table" then
                qplayer = mods["QuestiePlayer"]
            end
        elseif type(_G.QuestieLoader.ImportModule) == "function" and C.IsAddOnLoaded("Questie") then
            local ok, mod = pcall(_G.QuestieLoader.ImportModule, _G.QuestieLoader, "QuestieDB")
            if ok and type(mod) == "table" and (type(mod.QueryItemSingle) == "function" or type(mod.GetItem) == "function") then
                qdb = mod
                source = "QuestieLoader"
            end
            local okP, modP = pcall(_G.QuestieLoader.ImportModule, _G.QuestieLoader, "QuestiePlayer")
            if okP and type(modP) == "table" then
                qplayer = modP
            end
        end
    end

    if not qdb and type(_G.QuestieDB) == "table" then
        qdb = _G.QuestieDB
        source = "GlobalQuestieDB"
    end

    local lib = (type(_G.LibQuestieDB) == "table") and _G.LibQuestieDB or nil
    local itemDB = (lib and type(lib.Item) == "table" and lib.Item) or (type(_G.ItemDB) == "table" and _G.ItemDB) or nil
    local questDB = (lib and type(lib.Quest) == "table" and lib.Quest) or (type(_G.QuestDB) == "table" and _G.QuestDB) or nil

    if source == "none" and (itemDB or questDB) then
        source = lib and "LibQuestieDB" or "ItemDB/QuestDB"
    elseif source ~= "none" and (itemDB or questDB) then
        source = source .. "+LibQuestieDB"
    end

    cachedQuestieBridge = {
        qdb = qdb,
        qplayer = qplayer,
        itemDB = itemDB,
        questDB = questDB,
        lib = lib,
        source = source,
    }
    return qdb, qplayer, itemDB, questDB, lib, source
end

local function QueryQuestieItemField(itemID, field, qdb, itemDB)
    if qdb and type(qdb.QueryItemSingle) == "function" then
        local ok, val = pcall(qdb.QueryItemSingle, itemID, field)
        if ok and val ~= nil then return val end
    end
    if itemDB then
        if type(itemDB.Get) == "function" then
            local ok, val = pcall(itemDB.Get, itemID, field)
            if ok and val ~= nil then return val end
        end
        if type(itemDB[field]) == "function" then
            local ok, val = pcall(itemDB[field], itemID)
            if ok and val ~= nil then return val end
        end
    end
    if qdb and type(qdb.GetItem) == "function" then
        local ok, item = pcall(qdb.GetItem, qdb, itemID)
        if ok and type(item) == "table" and item[field] ~= nil then
            return item[field]
        end
    end
    return nil
end

local function QueryQuestieQuestField(questID, field, qdb, questDB)
    if qdb and type(qdb.QueryQuestSingle) == "function" then
        local ok, val = pcall(qdb.QueryQuestSingle, questID, field)
        if ok and val ~= nil then return val end
    end
    if questDB then
        if type(questDB.Get) == "function" then
            local ok, val = pcall(questDB.Get, questID, field)
            if ok and val ~= nil then return val end
        end
        if type(questDB[field]) == "function" then
            local ok, val = pcall(questDB[field], questID)
            if ok and val ~= nil then return val end
        end
    end
    return nil
end

local function IsQuestRepeatableOrPeriodic(questID, qdb, questDB)
    if qdb then
        if type(qdb.IsRepeatable) == "function" then
            local ok, res = pcall(qdb.IsRepeatable, questID)
            if ok and res == true then return true end
        end
        if type(qdb.IsDailyQuest) == "function" then
            local ok, res = pcall(qdb.IsDailyQuest, questID)
            if ok and res == true then return true end
        end
        if type(qdb.IsWeeklyQuest) == "function" then
            local ok, res = pcall(qdb.IsWeeklyQuest, questID)
            if ok and res == true then return true end
        end
        if type(qdb.IsMonthlyQuest) == "function" then
            local ok, res = pcall(qdb.IsMonthlyQuest, questID)
            if ok and res == true then return true end
        end
    end

    local sFlags = QueryQuestieQuestField(questID, "specialFlags", qdb, questDB)
    if type(sFlags) == "number" and HasMaskBit(sFlags, 1) then
        return true
    end

    local qFlags = QueryQuestieQuestField(questID, "questFlags", qdb, questDB)
    if type(qFlags) == "number" then
        if HasMaskBit(qFlags, QFLAG_DAILY) or HasMaskBit(qFlags, QFLAG_WEEKLY) or HasMaskBit(qFlags, QFLAG_MONTHLY) then
            return true
        end
    end

    return false
end

local function IsQuestApplicableToPlayer(questID, qdb, qplayer, questDB, lib)
    local reqRaces = QueryQuestieQuestField(questID, "requiredRaces", qdb, questDB)
    if type(reqRaces) == "number" and reqRaces > 0 then
        if qplayer and type(qplayer.HasRequiredRace) == "function" then
            local ok, allowed = pcall(qplayer.HasRequiredRace, reqRaces)
            if ok and allowed == false then
                return false
            end
        elseif lib and lib.Enum and type(lib.Enum.factionRaceMasks) == "table" and type(UnitFactionGroup) == "function" then
            local faction = UnitFactionGroup("player")
            local myMask = faction and tonumber(lib.Enum.factionRaceMasks[faction]) or nil
            local oppFaction = (faction == "Horde") and "Alliance" or ((faction == "Alliance") and "Horde" or nil)
            local oppMask = oppFaction and tonumber(lib.Enum.factionRaceMasks[oppFaction]) or nil
            -- If quest mask equals opposite faction mask exactly, or has zero overlap on low 32-bit standard races
            if myMask and oppMask then
                if reqRaces == oppMask then
                    return false
                end
                if bit and type(bit.band) == "function" and reqRaces < 4294967296 then
                    if bit.band(reqRaces, bit.band(myMask, 0x7FFFFFFF)) == 0 and bit.band(reqRaces, bit.band(oppMask, 0x7FFFFFFF)) ~= 0 then
                        return false
                    end
                end
            end
        end
    end

    local reqClasses = QueryQuestieQuestField(questID, "requiredClasses", qdb, questDB)
    if type(reqClasses) == "number" and reqClasses > 0 then
        if qplayer and type(qplayer.HasRequiredClass) == "function" then
            local ok, allowed = pcall(qplayer.HasRequiredClass, reqClasses)
            if ok and allowed == false then
                return false
            end
        elseif type(UnitClass) == "function" then
            local _, _, classID = UnitClass("player")
            classID = tonumber(classID)
            if classID and classID >= 1 and classID <= 20 then
                local classBit = 2 ^ (classID - 1)
                if not HasMaskBit(reqClasses, classBit) then
                    return false
                end
            end
        end
    end

    return true
end

local function AreQuestsMutuallyExclusive(qA, qB, qdb, questDB)
    local exA = QueryQuestieQuestField(qA, "exclusiveTo", qdb, questDB)
    if type(exA) == "table" then
        for _, v in ipairs(exA) do
            if tonumber(v) == qB then return true end
        end
    end
    local exB = QueryQuestieQuestField(qB, "exclusiveTo", qdb, questDB)
    if type(exB) == "table" then
        for _, v in ipairs(exB) do
            if tonumber(v) == qA then return true end
        end
    end
    return false
end

local function RefreshActiveQuestCache(force)
    local now = (GetTime and GetTime()) or 0
    if not force and not activeQuestCache.dirty and (now - (activeQuestCache.builtAt or 0)) < 2.0 then
        return activeQuestCache
    end
    activeQuestCache.dirty = false
    local ids = {}
    local objTexts = {}
    local numEntries = 0
    if type(GetNumQuestLogEntries) == "function" then
        local ok, n = pcall(GetNumQuestLogEntries)
        if ok and type(n) == "number" then numEntries = n end
    elseif C_QuestLog and type(C_QuestLog.GetNumQuestLogEntries) == "function" then
        local ok, n = pcall(C_QuestLog.GetNumQuestLogEntries)
        if ok and type(n) == "number" then numEntries = n end
    end

    for idx = 1, numEntries do
        local isHeader, qid = false, nil
        if type(GetQuestLogTitle) == "function" then
            local ok, _, _, _, header, _, _, _, questID = pcall(GetQuestLogTitle, idx)
            if ok then
                isHeader = header and true or false
                qid = tonumber(questID)
            end
        elseif C_QuestLog and type(C_QuestLog.GetInfo) == "function" then
            local ok, info = pcall(C_QuestLog.GetInfo, idx)
            if ok and type(info) == "table" then
                isHeader = info.isHeader and true or false
                qid = tonumber(info.questID)
            end
        end

        if not isHeader and qid and qid > 0 then
            ids[qid] = true
            if C_QuestLog and type(C_QuestLog.GetQuestObjectives) == "function" then
                local okO, objs = pcall(C_QuestLog.GetQuestObjectives, qid)
                if okO and type(objs) == "table" then
                    for _, o in ipairs(objs) do
                        if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then
                            table.insert(objTexts, string.lower(o.text))
                        end
                    end
                end
            elseif type(GetNumQuestLeaderBoards) == "function" and type(GetQuestLogLeaderBoard) == "function" then
                local okN, nObj = pcall(GetNumQuestLeaderBoards, idx)
                if okN and type(nObj) == "number" then
                    for j = 1, nObj do
                        local okL, txt = pcall(GetQuestLogLeaderBoard, j, idx)
                        if okL and type(txt) == "string" and txt ~= "" then
                            table.insert(objTexts, string.lower(txt))
                        end
                    end
                end
            end
        end
    end

    activeQuestCache.ids = ids
    activeQuestCache.objTexts = objTexts
    activeQuestCache.builtAt = now
    return activeQuestCache
end

local function SafeGetContainerQuestInfo(bagID, slotID)
    if C_Container and type(C_Container.GetContainerItemQuestInfo) == "function" then
        local ok, a, b, c = pcall(C_Container.GetContainerItemQuestInfo, bagID, slotID)
        if ok then
            if type(a) == "table" then
                local qid = tonumber(a.questID) or tonumber(a.questId)
                return a.isQuestItem and true or false, qid, a.isActive and true or false
            end
            return a and true or false, tonumber(b), c and true or false
        end
    end
    if type(GetContainerItemQuestInfo) == "function" then
        local ok, a, b, c = pcall(GetContainerItemQuestInfo, bagID, slotID)
        if ok then
            if type(a) == "table" then
                local qid = tonumber(a.questID) or tonumber(a.questId)
                return a.isQuestItem and true or false, qid, a.isActive and true or false
            end
            return a and true or false, tonumber(b), c and true or false
        end
    end
    return false, nil, false
end

local function IsItemNameInActiveObjectives(itemName, cache)
    if type(itemName) ~= "string" or itemName == "" then return false end
    local low = string.lower(itemName)
    for _, txt in ipairs(cache.objTexts or {}) do
        if string.find(txt, low, 1, true) then
            return true
        end
    end
    return false
end

-- Bounded item-metadata cache for O(1) non-quest fast-reject in bag/bank overlay loops (FU-068)
local questMetaCache = {}
local questMetaCacheSize = 0
local QUEST_META_CACHE_MAX = 2000
local NON_QUEST_SKIP_CLASSES = {
    [0] = true,  -- Consumable
    [1] = true,  -- Container / Bag
    [2] = true,  -- Weapon
    [4] = true,  -- Armor
    [6] = true,  -- Projectile
    [7] = true,  -- Trade Goods
    [9] = true,  -- Recipe
    [11] = true, -- Quiver
    [13] = true, -- Key
    [16] = true, -- Glyph
}

local function SafeGetItemSpellName(itemLink, itemID)
    if type(GetItemSpell) == "function" then
        local ok, spName, spID = pcall(GetItemSpell, itemLink or itemID)
        if ok and (type(spName) == "string" and spName ~= "" or tonumber(spID)) then
            return spName or ("Spell #" .. tostring(spID))
        end
    end
    if C_Item and type(C_Item.GetItemSpell) == "function" then
        local ok, spName, spID = pcall(C_Item.GetItemSpell, itemLink or itemID)
        if ok and (type(spName) == "string" and spName ~= "" or tonumber(spID)) then
            return spName or ("Spell #" .. tostring(spID))
        end
    end
    return nil
end

-- Smart Post-Quest Item Triage:
-- Returns (triageMode, doneQID, reason, infoNote) where triageMode is:
--   "DEL"    -> Soulbound/Quest-bound leftover with no Use: effect (safe to delete manually)
--   "AH_DEL" -> Non-soulbound / tradeable leftover quest item (e.g. Sunscale Feather — sell on AH or destroy)
--   "INFO"   -> Useful soulbound consumable/Use: reward (e.g. Student Fodder — keep to use, never crimson DEL?)
--   nil      -> Not flagged (active quest, incomplete, repeatable, equipable, or normal item)
function BR:IsProtectedFromGreyJunkSale(bagID, slotID, itemID, itemLink)
    local numID = tonumber(itemID) or (itemLink and C and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil
    if numID and NEVER_DELETE_QUEST_ITEM_IDS[numID] then
        return true, "protected_list"
    end
    if NS and NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsItemProtected) == "function" then
        local okS, isProt, tag = pcall(NS.SpecialtyGearGuard.IsItemProtected, NS.SpecialtyGearGuard, bagID, slotID, itemLink, numID, nil)
        if okS and isProt == true then
            return true, tag or "specialty_protected"
        end
    end
    return false, nil
end

function BR:ClassifyCompletedQuestItem(bagID, slotID, itemID, itemLink)
    itemID = tonumber(itemID)
    if not itemID or itemID <= 0 then return nil, nil, "invalid_item", nil end
    if NEVER_DELETE_QUEST_ITEM_IDS[itemID] then return nil, nil, "protected_list", nil end
    if NS and NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsItemProtected) == "function" then
        local okS, isProt = pcall(NS.SpecialtyGearGuard.IsItemProtected, NS.SpecialtyGearGuard, bagID, slotID, itemLink, itemID, nil)
        if okS and isProt == true then
            return nil, nil, "specialty_protected", nil
        end
    end

    -- Known useful quest consumable rewards (e.g. Student Fodder 211528) always get cyan INFO, never DEL?
    if QUEST_CONSUMABLE_INFO_IDS[itemID] then
        return "INFO", nil, "quest_consumable_reward", QUEST_CONSUMABLE_INFO_IDS[itemID]
    end

    local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
    local meta = questMetaCache[itemID]
    if not meta then
        local _, instType, _, instEquipLoc, _, instClassID = C.GetItemInfoInstant(itemLink or itemID)
        instClassID = tonumber(instClassID)
        local isEquip = (type(instEquipLoc) == "string" and instEquipLoc ~= "" and instEquipLoc ~= "INVTYPE_NON_EQUIP" and instEquipLoc ~= "INVTYPE_NON_EQUIP_IGNORE")
        meta = {
            instType = instType,
            instClassID = instClassID,
            isEquipable = isEquip,
            isQuestClass = (instClassID == questClassID) or (instType == "Quest"),
            bindType = nil,
            sellPrice = nil,
            useSpell = nil,
            bindResolved = false,
        }
        if questMetaCacheSize >= QUEST_META_CACHE_MAX then
            questMetaCache = {}
            questMetaCacheSize = 0
        end
        questMetaCache[itemID] = meta
        questMetaCacheSize = questMetaCacheSize + 1
    end

    -- Never flag equipable gear, bags, or worn quest items (O(1) fast-reject before container/QuestieDB calls)
    if meta.isEquipable then
        return nil, nil, "equipable", nil
    end

    local instClassID = meta.instClassID
    local isQuestClass = meta.isQuestClass

    -- O(1) fast-reject for non-quest standard classes (Consumables, Weapons, Armor, Trade Goods, Recipes, Bags, Keys)
    if not isQuestClass and instClassID and NON_QUEST_SKIP_CLASSES[instClassID] then
        return nil, nil, "not_quest_item", nil
    end

    if not meta.bindResolved then
        local _, _, _, _, _, _, _, _, _, _, fetchedSell, _, _, fetchedBind = C.GetItemInfo(itemLink or itemID)
        if fetchedBind ~= nil then
            meta.bindType = tonumber(fetchedBind)
            meta.sellPrice = tonumber(fetchedSell) or 0
            meta.useSpell = SafeGetItemSpellName(itemLink, itemID) or false
            meta.bindResolved = true
        end
    end
    local bindType = meta.bindType
    local sellPrice = tonumber(meta.sellPrice) or 0
    local useSpell = (meta.useSpell ~= false) and meta.useSpell or nil

    local isQuestItem, containerQuestID, isActive = false, nil, false
    local isBound = nil
    if bagID ~= nil and slotID ~= nil then
        isQuestItem, containerQuestID, isActive = SafeGetContainerQuestInfo(bagID, slotID)
        if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
            local okInfo, info = pcall(C_Container.GetContainerItemInfo, bagID, slotID)
            if okInfo and type(info) == "table" then
                isBound = info.isBound
            end
        elseif type(C.GetContainerItemDetails) == "function" then
            local _, _, _, _, _, _, detBound = C.GetContainerItemDetails(bagID, slotID)
            if detBound ~= nil then isBound = detBound end
        end
    end

    local qdb, qplayer, itemDB, questDB, lib = ResolveQuestieBridge()
    local hasQuestie = (qdb ~= nil) or (itemDB ~= nil) or (questDB ~= nil)
    local startQuestID = hasQuestie and tonumber(QueryQuestieItemField(itemID, "startQuest", qdb, itemDB)) or nil
    if startQuestID and startQuestID <= 0 then startQuestID = nil end

    -- Must be a Quest-class item, flagged by container API, bindType 4 (LE_ITEM_BIND_QUEST),
    -- OR a non-equipable quest-starter item (startQuest > 0 in QuestieDB).
    local isQuestCandidate = isQuestClass or isQuestItem or (containerQuestID and containerQuestID > 0) or (bindType == 4)
    if not isQuestCandidate then
        local nonUsableClass = (instClassID == nil) or (instClassID == 15) or (instClassID == 12) -- Miscellaneous or Quest
        if startQuestID and nonUsableClass then
            isQuestCandidate = true
        else
            return nil, nil, "not_quest_item", nil
        end
    end

    if isActive then
        return nil, nil, "container_active", nil
    end

    -- Determine whether item is soulbound/quest-bound vs tradeable on AH (e.g. Sunscale Feather 5165: bindType=0, isBound=false)
    local isEffectivelyBound = (isBound == true) or (bindType == 4) or (bindType == 1)
    local isTradeable = (not isEffectivelyBound) and (isBound == false or bindType == 0)

    local cache = RefreshActiveQuestCache(false)
    local itemName = itemLink and C.ExtractItemName(itemLink) or nil
    if itemName and IsItemNameInActiveObjectives(itemName, cache) then
        return nil, nil, "active_objective_match", nil
    end

    -- Collect all authoritative quest IDs linked to this item
    local qids = {}
    local seen = {}
    local function addQ(q)
        q = tonumber(q)
        if q and q > 0 and not seen[q] then
            seen[q] = true
            table.insert(qids, q)
        end
    end

    if containerQuestID and containerQuestID > 0 then
        addQ(containerQuestID)
    end
    if startQuestID then
        addQ(startQuestID)
    end
    if hasQuestie and (isQuestClass or isQuestItem or bindType == 4 or containerQuestID) then
        local relQ = QueryQuestieItemField(itemID, "relatedQuests", qdb, itemDB)
        if type(relQ) == "table" then
            for _, rq in ipairs(relQ) do
                addQ(rq)
            end
        end
    end

    if #qids == 0 then
        return nil, nil, hasQuestie and "no_linked_quests" or "no_questie_db", nil
    end

    -- Safety Pass 1: Block immediately if ANY linked quest is active in the player's quest log
    for _, q in ipairs(qids) do
        if cache.ids[q] then
            return nil, nil, "active_quest:" .. tostring(q), nil
        end
    end

    -- Safety Pass 2: Filter to quests applicable to this character's faction/race/class
    local applicableQids = {}
    for _, q in ipairs(qids) do
        if (containerQuestID and q == containerQuestID) or IsQuestApplicableToPlayer(q, qdb, qplayer, questDB, lib) then
            table.insert(applicableQids, q)
        end
    end
    if #applicableQids == 0 then
        return nil, nil, "no_applicable_quests", nil
    end

    -- Safety Pass 3: Block if ANY applicable quest is repeatable, daily, weekly, or monthly
    local completedQids = {}
    local uncompletedQids = {}
    for _, q in ipairs(applicableQids) do
        if hasQuestie and IsQuestRepeatableOrPeriodic(q, qdb, questDB) then
            return nil, nil, "repeatable_quest:" .. tostring(q), nil
        end
        if SafeIsQuestCompleted(q) then
            table.insert(completedQids, q)
        else
            table.insert(uncompletedQids, q)
        end
    end

    if #completedQids == 0 then
        return nil, nil, "not_completed:" .. tostring(applicableQids[1]), nil
    end

    -- Safety Pass 4: Every remaining uncompleted applicable quest must be mutually exclusive with a completed quest
    for _, uq in ipairs(uncompletedQids) do
        local excluded = false
        if hasQuestie then
            for _, cq in ipairs(completedQids) do
                if AreQuestsMutuallyExclusive(uq, cq, qdb, questDB) then
                    excluded = true
                    break
                end
            end
        end
        if not excluded then
            return nil, nil, "other_quest_incomplete:" .. tostring(uq), nil
        end
    end

    -- Triage Outcome:
    -- 1. Usable / Consumable Use: spell (not a simple quest-starter scroll) -> cyan INFO (never crimson DEL?)
    if useSpell and (not startQuestID) then
        local note = string.format("Completed Quest Item with Use effect (%s) — Keep to use or destroy manually if unwanted.", tostring(useSpell))
        return "INFO", completedQids[1], "usable_quest_item:" .. tostring(completedQids[1]), note
    end

    -- 2. Non-soulbound / AH-tradeable leftover quest item (e.g. Sunscale Feather 5165) -> gold/amber AH/DEL
    if isTradeable then
        local note = (sellPrice <= 0)
            and "Quest complete — cannot vendor, but tradeable on Auction House or safe to destroy manually."
            or "Quest complete — tradeable on Auction House, vendorable, or safe to destroy manually."
        return "AH_DEL", completedQids[1], "tradeable_completed_quest:" .. tostring(completedQids[1]), note
    end

    -- 3. Pure Soulbound / Quest-bound leftover -> crimson DEL?
    return "DEL", completedQids[1], "completed_quest:" .. tostring(completedQids[1]), "Quest complete — Soulbound leftover safe to destroy manually."
end

-- Backwards-compatible helper: returns true ONLY for pure soulbound trash ("DEL")
function BR:IsCompletedQuestItemSafeToDelete(bagID, slotID, itemID, itemLink)
    local mode, doneQID, reason = self:ClassifyCompletedQuestItem(bagID, slotID, itemID, itemLink)
    return (mode == "DEL"), doneQID, reason
end

function BR:ShowQuestTriagePopup(entries)
    entries = type(entries) == "table" and entries or {}
    if not BR.questTriageFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineQuestTriageFrame", UIParent, template)
        f:SetSize(492, 336)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineQuestTriageFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(26)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -2, -2)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -9)
        title:SetText("|cff00aeffWOWEngine|r |cfff5a623Completed Quest Item Triage (/he delcheck)|r")

        ApplyBagMatrixBackdrop(f)

        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", 12, -36)
        sub:SetPoint("TOPRIGHT", -12, -36)
        sub:SetJustifyH("LEFT")
        sub:SetText("|cffff6666DEL?|r = Soulbound junk  •  |cffffc833AH/DEL|r = Tradeable on AH (no vendor)  •  |cff55d6ffINFO|r = Consumable/Use reward")
        f.sub = sub

        local scroll = CreateFrame("ScrollFrame", "WOWEngineQuestTriageScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -56)
        scroll:SetPoint("BOTTOMRIGHT", -32, 42)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(442, 240)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        local emptyFS = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        emptyFS:SetPoint("TOPLEFT", 6, -12)
        emptyFS:SetWidth(430)
        emptyFS:SetJustifyH("LEFT")
        emptyFS:SetText("|cff00ff88No leftover completed-quest items or quest consumables flagged in your bags!|r")
        f.emptyFS = emptyFS

        local refreshBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        refreshBtn:SetSize(110, 22)
        refreshBtn:SetPoint("BOTTOMLEFT", 12, 12)
        refreshBtn:SetText("Re-Scan Bags")
        refreshBtn:SetScript("OnClick", function()
            BR:RunCompletedQuestDelCheck(false)
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 22)
        closeFoot:SetPoint("BOTTOMRIGHT", -12, 12)
        closeFoot:SetText("Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local footNote = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footNote:SetPoint("LEFT", refreshBtn, "RIGHT", 8, 0)
        footNote:SetPoint("RIGHT", closeFoot, "LEFT", -8, 0)
        footNote:SetJustifyH("CENTER")
        footNote:SetText("|cffaaaaaaHover any row for Blizzard tooltip • 100% manual action|r")

        BR.questTriageFrame = f
    end

    local f = BR.questTriageFrame
    for _, r in ipairs(f.rows) do r:Hide() end

    if #entries == 0 then
        f.emptyFS:Show()
        f.scrollChild:SetHeight(60)
    else
        f.emptyFS:Hide()
        local rowH = 42
        for idx, e in ipairs(entries) do
            local row = f.rows[idx]
            if not row then
                row = CreateFrame("Button", nil, f.scrollChild)
                row:SetSize(440, rowH - 2)
                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                row.bg = bg

                local badgeFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                badgeFS:SetPoint("TOPLEFT", 6, -5)
                badgeFS:SetWidth(54)
                badgeFS:SetJustifyH("LEFT")
                row.badgeFS = badgeFS

                local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                nameFS:SetPoint("TOPLEFT", 62, -5)
                nameFS:SetPoint("TOPRIGHT", -6, -5)
                nameFS:SetJustifyH("LEFT")
                row.nameFS = nameFS

                local noteFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                noteFS:SetPoint("TOPLEFT", 62, -20)
                noteFS:SetPoint("TOPRIGHT", -6, -20)
                noteFS:SetJustifyH("LEFT")
                row.noteFS = noteFS

                row:SetScript("OnEnter", function(self)
                    if C and type(C.ShowBlizzardItemTooltip) == "function" then
                        C.ShowBlizzardItemTooltip(self, self._itemLink or self._itemID, "ANCHOR_RIGHT")
                    end
                end)
                row:SetScript("OnLeave", function()
                    if GameTooltip then GameTooltip:Hide() end
                end)
                f.rows[idx] = row
            end
            row:SetPoint("TOPLEFT", f.scrollChild, "TOPLEFT", 0, -((idx - 1) * rowH))
            row._itemID = e.itemID
            row._itemLink = e.link
            if row.bg and row.bg.SetColorTexture then
                if idx % 2 == 0 then
                    row.bg:SetColorTexture(0.08, 0.14, 0.25, 0.55)
                else
                    row.bg:SetColorTexture(0.05, 0.10, 0.19, 0.55)
                end
            end
            local tagTxt = (e.mode == "DEL" and "|cffff6666[DEL?]|r")
                or (e.mode == "AH_DEL" and "|cffffc833[AH/DEL]|r")
                or "|cff55d6ff[INFO]|r"
            row.badgeFS:SetText(tagTxt)
            local qPart = e.doneQID and (" |cffaaaaaa(Q#" .. tostring(e.doneQID) .. ")|r") or ""
            row.nameFS:SetText(tostring(e.link or ("Item #" .. tostring(e.itemID))) .. qPart)
            row.noteFS:SetText("|cffcccccc" .. tostring(e.infoNote or "") .. "|r")
            row:Show()
        end
        f.scrollChild:SetHeight(math.max(220, #entries * rowH + 8))
    end

    f:Show()
    f:Raise()
end

function BR:RunCompletedQuestDelCheck(chatOnly)
    RefreshActiveQuestCache(true)
    local qdb, qplayer, itemDB, questDB, _, bridgeSource = ResolveQuestieBridge()
    local bagsToScan = { 0, 1, 2, 3, 4 }
    local reagentBagID = (Enum and Enum.BagIndex and tonumber(Enum.BagIndex.ReagentBag)) or tonumber(REAGENTBAG_CONTAINER)
    if reagentBagID and reagentBagID > 4 then
        table.insert(bagsToScan, reagentBagID)
    end
    if BankFrame and BankFrame.IsShown and BankFrame:IsShown() then
        local baseBankID, firstBankBag, maxBank = C.GetBankBagIDRange()
        table.insert(bagsToScan, baseBankID)
        for b = firstBankBag, (firstBankBag + (maxBank or 8) - 1) do
            table.insert(bagsToScan, b)
        end
    end

    local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
    local inspected = 0
    local delCount, ahCount, infoCount = 0, 0, 0
    local triageEntries = {}

    NS:Print("=== WOWEngine Smart Post-Quest Item Triage (/he delcheck) ===")
    NS:Print("Questie Bridge: |cff00aeff" .. tostring(bridgeSource) .. "|r | QPlayer: " .. tostring(qplayer ~= nil) .. " | Bank Open: " .. tostring(BankFrame and BankFrame.IsShown and BankFrame:IsShown() or false))

    for _, bagID in ipairs(bagsToScan) do
        local numSlots = C.GetContainerNumSlots(bagID)
        for slotID = 1, numSlots do
            local link = C.GetContainerItemLink(bagID, slotID)
            if link then
                local itemID = C.GetContainerItemID(bagID, slotID) or C.ExtractItemID(link)
                if itemID then
                    local _, instType, _, _, _, instClassID = C.GetItemInfoInstant(link)
                    local isQClass = (tonumber(instClassID) == questClassID) or (instType == "Quest")
                    local isQItem, cQID = SafeGetContainerQuestInfo(bagID, slotID)
                    local _, _, _, _, _, _, _, _, _, _, _, _, _, bindType = C.GetItemInfo(link)
                    local qStart = (qdb or itemDB) and tonumber(QueryQuestieItemField(itemID, "startQuest", qdb, itemDB)) or nil
                    local qRel = (qdb or itemDB) and QueryQuestieItemField(itemID, "relatedQuests", qdb, itemDB) or nil
                    local isKnownInfo = (QUEST_CONSUMABLE_INFO_IDS[itemID] ~= nil)

                    if isKnownInfo or isQClass or isQItem or (cQID and cQID > 0) or tonumber(bindType) == 4 or (qStart and qStart > 0) then
                        inspected = inspected + 1
                        local mode, doneQID, reason, infoNote = self:ClassifyCompletedQuestItem(bagID, slotID, itemID, link)
                        local isBound = nil
                        if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
                            local okI, info = pcall(C_Container.GetContainerItemInfo, bagID, slotID)
                            if okI and type(info) == "table" then isBound = info.isBound end
                        end
                        local qList = {}
                        if qStart and qStart > 0 then table.insert(qList, "start:" .. tostring(qStart)) end
                        if type(qRel) == "table" then
                            for _, rq in ipairs(qRel) do
                                table.insert(qList, tostring(rq) .. (SafeIsQuestCompleted(rq) and "(done)" or ""))
                            end
                        end
                        local statusTxt
                        if mode == "DEL" then
                            delCount = delCount + 1
                            statusTxt = "|cffff5555DEL? (Q#" .. tostring(doneQID) .. ")|r"
                            table.insert(triageEntries, { mode = mode, itemID = itemID, link = link, doneQID = doneQID, infoNote = infoNote })
                        elseif mode == "AH_DEL" then
                            ahCount = ahCount + 1
                            statusTxt = "|cffffc833AH/DEL (Q#" .. tostring(doneQID) .. " — Tradeable)|r"
                            table.insert(triageEntries, { mode = mode, itemID = itemID, link = link, doneQID = doneQID, infoNote = infoNote })
                        elseif mode == "INFO" then
                            infoCount = infoCount + 1
                            statusTxt = "|cff55d6ffINFO (Consumable / Use Reward)|r"
                            table.insert(triageEntries, { mode = mode, itemID = itemID, link = link, doneQID = doneQID, infoNote = infoNote })
                        else
                            statusTxt = "|cffaaaaaaSKIP (" .. tostring(reason) .. ")|r"
                        end
                        NS:Print(string.format("  [%d:%d] %s (id:%d) cQID=%s qDB=[%s] bound=%s bind=%s -> %s",
                            bagID, slotID, link, itemID,
                            tostring(cQID or "-"),
                            (#qList > 0) and table.concat(qList, ",") or "-",
                            tostring(isBound), tostring(bindType), statusTxt))
                    end
                end
            end
        end
    end

    pcall(self.RefreshBagBiSOverlays, self)
    NS:Print(string.format("Summary: |cffff5555%d DEL?|r | |cffffc833%d AH/DEL|r | |cff55d6ff%d INFO|r (out of %d quest-linked item(s)). Overlays refreshed.",
        delCount, ahCount, infoCount, inspected))
    if not chatOnly then
        pcall(self.ShowQuestTriagePopup, self, triageEntries)
    end
end

local function ApplyQuestDelBadgeMode(badge, mode)
    if not badge then return end
    if mode == "AH_DEL" then
        badge:SetSize(36, 12)
        if badge.border and badge.border.SetColorTexture then badge.border:SetColorTexture(1.0, 0.78, 0.20, 0.98) end
        if badge.bg and badge.bg.SetColorTexture then badge.bg:SetColorTexture(0.26, 0.17, 0.02, 0.94) end
        if badge.txt then badge.txt:SetText("|cffffc833AH/DEL|r") end
    elseif mode == "INFO" then
        badge:SetSize(28, 12)
        if badge.border and badge.border.SetColorTexture then badge.border:SetColorTexture(0.32, 0.84, 1.0, 0.96) end
        if badge.bg and badge.bg.SetColorTexture then badge.bg:SetColorTexture(0.04, 0.16, 0.28, 0.94) end
        if badge.txt then badge.txt:SetText("|cff55d6ffINFO|r") end
    else
        badge:SetSize(28, 12)
        if badge.border and badge.border.SetColorTexture then badge.border:SetColorTexture(0.95, 0.26, 0.26, 0.95) end
        if badge.bg and badge.bg.SetColorTexture then badge.bg:SetColorTexture(0.24, 0.04, 0.04, 0.92) end
        if badge.txt then badge.txt:SetText("|cffff6666DEL?|r") end
    end
end

local function GetOrCreateQuestDelBadge(btn)
    if not btn then return nil end
    if btn._wowEngineQuestDelBadge then
        return btn._wowEngineQuestDelBadge
    end
    local badge = CreateFrame("Frame", nil, btn)
    badge:SetSize(28, 12)
    badge:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 1)
    badge:SetFrameLevel((btn.GetFrameLevel and btn:GetFrameLevel() or 10) + 12)
    if badge.EnableMouse then badge:EnableMouse(false) end

    local border = badge:CreateTexture(nil, "BORDER")
    if border.SetDrawLayer then border:SetDrawLayer("BORDER", 2) end
    border:SetAllPoints(badge)
    if border.SetColorTexture then border:SetColorTexture(0.95, 0.28, 0.28, 0.98) end
    badge.border = border

    local bg = badge:CreateTexture(nil, "ARTWORK")
    if bg.SetDrawLayer then bg:SetDrawLayer("ARTWORK", 2) end
    bg:SetPoint("TOPLEFT", badge, "TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", -1, 1)
    if bg.SetColorTexture then bg:SetColorTexture(0.28, 0.04, 0.04, 0.96) end
    badge.bg = bg

    local txt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if txt.SetDrawLayer then txt:SetDrawLayer("OVERLAY", 7) end
    txt:SetPoint("CENTER", badge, "CENTER", 0, 0)
    if txt.SetFont then
        local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        pcall(txt.SetFont, txt, fontPath, 8, "THICKOUTLINE")
    end
    txt:SetText("|cffff6666DEL?|r")
    badge.txt = txt
    badge:Hide()
    btn._wowEngineQuestDelBadge = badge
    return badge
end

function BR:UpdateBagButtonBiSOverlay(btn, fallbackBagID)
    if not btn then return end
    local bagID, slotID = ResolveBagButtonItem(btn, fallbackBagID)
    if bagID == nil or slotID == nil or slotID <= 0 then
        if btn._wowEngineBiSBadge then btn._wowEngineBiSBadge:Hide() end
        if btn._wowEngineQuestDelBadge then btn._wowEngineQuestDelBadge:Hide() end
        return
    end
    local link = C.GetContainerItemLink(bagID, slotID)
    if not link then
        if btn._wowEngineBiSBadge then btn._wowEngineBiSBadge:Hide() end
        if btn._wowEngineQuestDelBadge then btn._wowEngineQuestDelBadge:Hide() end
        return
    end
    local itemID = C.GetContainerItemID(bagID, slotID) or C.ExtractItemID(link)
    local itemName = C.ExtractItemName(link)

    -- 1. BiS overlay badge (top-left)
    local sc = NS and NS.StatCapsUI
    if sc and type(sc.GetActiveBisMatch) == "function" then
        local match, _, _, _, activeMode = sc:GetActiveBisMatch(itemID, itemName)
        if match then
            local badge = GetOrCreateBagBiSBadge(btn)
            if badge then
                badge:SetFrameLevel((btn.GetFrameLevel and btn:GetFrameLevel() or 10) + 10)
                ApplyBiSBadgeVisual(badge, activeMode)
                badge:Show()
            end
        elseif btn._wowEngineBiSBadge then
            btn._wowEngineBiSBadge:Hide()
        end
    elseif btn._wowEngineBiSBadge then
        btn._wowEngineBiSBadge:Hide()
    end

    -- 2. Smart Post-Quest Item Triage badge (bottom-left: DEL? / AH/DEL / INFO)
    local triageMode = self:ClassifyCompletedQuestItem(bagID, slotID, itemID, link)
    if triageMode then
        local delBadge = GetOrCreateQuestDelBadge(btn)
        if delBadge then
            delBadge:SetFrameLevel((btn.GetFrameLevel and btn:GetFrameLevel() or 10) + 12)
            ApplyQuestDelBadgeMode(delBadge, triageMode)
            delBadge:Show()
        end
    elseif btn._wowEngineQuestDelBadge then
        btn._wowEngineQuestDelBadge:Hide()
    end
end

local function RefreshContainerFrameBiS(cf, forcedBagID)
    if not cf or not (cf.IsShown and cf:IsShown()) then return end
    local cfBagID = forcedBagID
    if cfBagID == nil and type(cf.GetID) == "function" and cf ~= _G["ContainerFrameCombinedBags"] then
        local ok, id = pcall(cf.GetID, cf)
        if ok and type(id) == "number" then cfBagID = id end
    end

    if type(cf.EnumerateValidItems) == "function" then
        local ok, iter, state, init = pcall(cf.EnumerateValidItems, cf)
        if ok and type(iter) == "function" then
            local any = false
            for _, btn in iter, state, init do
                if btn and (not btn.IsShown or btn:IsShown()) then
                    any = true
                    pcall(BR.UpdateBagButtonBiSOverlay, BR, btn, cfBagID)
                end
            end
            if any then return end
        end
    end

    if type(cf.Items) == "table" and #cf.Items > 0 then
        for _, btn in ipairs(cf.Items) do
            if btn and (not btn.IsShown or btn:IsShown()) then
                pcall(BR.UpdateBagButtonBiSOverlay, BR, btn, cfBagID)
            end
        end
        return
    end

    if type(cf.itemButtonPool) == "table" and type(cf.itemButtonPool.EnumerateActive) == "function" then
        local ok, iter, state, init = pcall(cf.itemButtonPool.EnumerateActive, cf.itemButtonPool)
        if ok and type(iter) == "function" then
            local any = false
            for btn in iter, state, init do
                if btn and (not btn.IsShown or btn:IsShown()) then
                    any = true
                    pcall(BR.UpdateBagButtonBiSOverlay, BR, btn, cfBagID)
                end
            end
            if any then return end
        end
    end

    local cfName = (type(cf.GetName) == "function") and cf:GetName() or nil
    if not cfName then return end
    local size = tonumber(cf.size) or 36
    for i = 1, math.min(size, 36) do
        local btn = _G[cfName .. "Item" .. i]
        if btn and (not btn.IsShown or btn:IsShown()) then
            pcall(BR.UpdateBagButtonBiSOverlay, BR, btn, cfBagID)
        end
    end
end

local function HasAnyVisibleContainerOrBankFrame()
    local combined = _G["ContainerFrameCombinedBags"]
    if combined and combined.IsShown and combined:IsShown() then return true end
    if BankFrame and BankFrame.IsShown and BankFrame:IsShown() then return true end
    if BankPanel and BankPanel.IsShown and BankPanel:IsShown() then return true end
    local maxCF = math.max(16, tonumber(_G.NUM_CONTAINER_FRAMES) or 16)
    for i = 1, maxCF do
        local cf = _G["ContainerFrame" .. i]
        if cf and cf.IsShown and cf:IsShown() then return true end
    end
    return false
end

function BR:RefreshBagBiSOverlays()
    if not HasAnyVisibleContainerOrBankFrame() then
        return
    end
    local maxCF = math.max(16, tonumber(_G.NUM_CONTAINER_FRAMES) or 16)
    for i = 1, maxCF do
        local cf = _G["ContainerFrame" .. i]
        if cf and cf.IsShown and cf:IsShown() then
            pcall(RefreshContainerFrameBiS, cf, nil)
        end
    end
    local combined = _G["ContainerFrameCombinedBags"]
    if combined and combined.IsShown and combined:IsShown() then
        pcall(RefreshContainerFrameBiS, combined, nil)
    end
    -- Also tag completed quest items & BiS inside WoW: Forever 48-slot Bank Vault when open
    if BankFrame and BankFrame.IsShown and BankFrame:IsShown() then
        local baseBankID = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
        for slot = 1, 48 do
            local bBtn = _G["BankFrameItem" .. slot]
            if bBtn and (not bBtn.IsShown or bBtn:IsShown()) then
                pcall(BR.UpdateBagButtonBiSOverlay, BR, bBtn, baseBankID)
            end
        end
    end
    if BankPanel and BankPanel.IsShown and BankPanel:IsShown() and type(BankPanel.EnumerateValidItems) == "function" then
        pcall(RefreshContainerFrameBiS, BankPanel, nil)
    end
end

local bisOverlayPending = false
local bisOverlayDeferredCombat = false
function BR:ScheduleBagBiSOverlayRefresh()
    if InCombatLockdown and InCombatLockdown() then
        bisOverlayDeferredCombat = true
        return
    end
    if bisOverlayPending then return end
    bisOverlayPending = true
    local function runOverlayRefresh()
        bisOverlayPending = false
        if InCombatLockdown and InCombatLockdown() then
            bisOverlayDeferredCombat = true
            return
        end
        bisOverlayDeferredCombat = false
        pcall(BR.RefreshBagBiSOverlays, BR)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.50, runOverlayRefresh)
    else
        runOverlayRefresh()
    end
end

local function TooltipAlreadyHasLine(tooltip, needle)
    if not tooltip or not tooltip.NumLines then return false end
    local tName = (type(tooltip.GetName) == "function") and tooltip:GetName() or nil
    if not tName then return false end
    local num = tooltip:NumLines() or 0
    for i = 1, num do
        local left = _G[tName .. "TextLeft" .. i]
        if left and left.GetText then
            local txt = left:GetText()
            if type(txt) == "string" and not C.IsSecret(txt) and string.find(txt, needle, 1, true) then
                return true
            end
        end
    end
    return false
end

local function AppendBiSTooltipCue(tooltip, forcedItemID, forcedItemName, forcedBag, forcedSlot, forcedLink)
    if not tooltip or type(tooltip.AddLine) ~= "function" then return end

    local itemID = tonumber(forcedItemID)
    local itemName = forcedItemName
    local itemLink = forcedLink
    if forcedBag ~= nil and forcedSlot ~= nil and not itemLink then
        itemLink = C.GetContainerItemLink(forcedBag, forcedSlot)
        if not itemID then
            itemID = C.GetContainerItemID(forcedBag, forcedSlot) or (itemLink and C.ExtractItemID(itemLink))
        end
    end
    if type(tooltip.GetItem) == "function" then
        local ok, name, link = pcall(tooltip.GetItem, tooltip)
        if ok then
            if not itemLink and type(link) == "string" then itemLink = link end
            if not itemName and type(name) == "string" and name ~= "" then
                itemName = name
            end
            if not itemID and type(link) == "string" then
                itemID = C.ExtractItemID(link)
            end
        end
    end
    if not itemID and type(itemLink) == "string" then
        itemID = C.ExtractItemID(itemLink)
    end

    -- 1. Completed Quest Item Safe-to-Delete Tooltip Cue (FU-058)
    if itemID and not TooltipAlreadyHasLine(tooltip, "WOWEngine: Completed Quest Item") then
        local oBag, oSlot = forcedBag, forcedSlot
        if oBag == nil or oSlot == nil then
            local owner = (type(tooltip.GetOwner) == "function") and tooltip:GetOwner() or nil
            if owner then
                local oName = (type(owner.GetName) == "function") and owner:GetName() or nil
                if type(oName) == "string" and string.find(oName, "^BankFrameItem%d+$") then
                    oBag = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
                    oSlot = (type(owner.GetID) == "function") and owner:GetID() or nil
                else
                    oBag, oSlot = ResolveBagButtonItem(owner, nil)
                end
            end
        end
        local triageMode, doneQID, _, infoNote = BR:ClassifyCompletedQuestItem(oBag, oSlot, itemID, itemLink)
        if triageMode == "DEL" then
            local qSuffix = doneQID and (" (Quest #" .. tostring(doneQID) .. ")") or ""
            tooltip:AddLine(
                "|cffff5555WOWEngine: Completed Quest Item — Safe to Delete|r |cffaaaaaa" .. qSuffix .. " (Manual deletion only)|r",
                1.0, 0.35, 0.35, true
            )
            if type(tooltip.Show) == "function" then
                pcall(tooltip.Show, tooltip)
            end
        elseif triageMode == "AH_DEL" then
            local qSuffix = doneQID and (" (Quest #" .. tostring(doneQID) .. ")") or ""
            tooltip:AddLine(
                "|cffffc833WOWEngine: Completed Quest Item — AH / Safe to Delete|r |cffaaaaaa" .. qSuffix .. "|r",
                1.0, 0.78, 0.20, true
            )
            if infoNote then
                tooltip:AddLine("|cffdddddd" .. tostring(infoNote) .. "|r", 0.9, 0.9, 0.9, true)
            end
            if type(tooltip.Show) == "function" then
                pcall(tooltip.Show, tooltip)
            end
        elseif triageMode == "INFO" then
            tooltip:AddLine(
                "|cff55d6ffWOWEngine: Completed Quest Item — Consumable / Use Reward|r",
                0.35, 0.85, 1.0, true
            )
            if infoNote then
                tooltip:AddLine("|cffdddddd" .. tostring(infoNote) .. "|r", 0.9, 0.9, 0.9, true)
            end
            if type(tooltip.Show) == "function" then
                pcall(tooltip.Show, tooltip)
            end
        end
    end

    -- 2. BiS Tooltip Cue (FU-038)
    local sc = NS and NS.StatCapsUI
    if not sc or type(sc.GetActiveBisMatch) ~= "function" then return end
    if TooltipAlreadyHasLine(tooltip, "WOWEngine: BiS for") then return end
    if not itemID and not itemName then return end

    local match, specLabel, modeLabel, bracketLabel = sc:GetActiveBisMatch(itemID, itemName)
    if not match then return end

    local slotTxt = tostring(match.slot or "Gear")
    tooltip:AddLine(
        string.format("|cff00aeffWOWEngine: BiS for %s / %s|r |cffaaaaaa(%s • %s)|r",
            tostring(specLabel or "Active Spec"),
            tostring(modeLabel or "PvE"),
            slotTxt,
            tostring(bracketLabel or "Current")),
        0.96, 0.78, 0.20, true
    )
    if MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() then
        tooltip:AddLine("|cffff6655Keep — Active BiS gear (manual vendor action only)|r", 1, 0.4, 0.33, true)
    end
    if type(tooltip.Show) == "function" then
        pcall(tooltip.Show, tooltip)
    end
end

local bisHooksInstalled = false
function BR:InstallBagBiSHooks()
    if bisHooksInstalled then return end
    bisHooksInstalled = true

    if type(hooksecurefunc) == "function" then
        if type(ContainerFrame_Update) == "function" then
            pcall(hooksecurefunc, "ContainerFrame_Update", function(frame)
                if frame and frame.IsShown and frame:IsShown() then
                    BR:ScheduleBagBiSOverlayRefresh()
                end
            end)
        end
        if type(ContainerFrame_OnShow) == "function" then
            pcall(hooksecurefunc, "ContainerFrame_OnShow", function()
                BR:ScheduleBagBiSOverlayRefresh()
            end)
        end
        for _, fnName in ipairs({ "OpenBag", "ToggleBag", "ToggleAllBags", "OpenAllBags" }) do
            if type(_G[fnName]) == "function" then
                pcall(hooksecurefunc, fnName, function()
                    BR:ScheduleBagBiSOverlayRefresh()
                end)
            end
        end
        if type(ContainerFrameItemButton_UpdateItemContextOverlay) == "function" then
            pcall(hooksecurefunc, "ContainerFrameItemButton_UpdateItemContextOverlay", function(btn)
                if btn and (not btn.IsShown or btn:IsShown()) then
                    pcall(BR.UpdateBagButtonBiSOverlay, BR, btn, nil)
                end
            end)
        end
        local maxCF = math.max(16, tonumber(_G.NUM_CONTAINER_FRAMES) or 16)
        for i = 1, maxCF do
            local cf = _G["ContainerFrame" .. i]
            if cf then
                if type(cf.HookScript) == "function" then
                    pcall(cf.HookScript, cf, "OnShow", function()
                        BR:ScheduleBagBiSOverlayRefresh()
                    end)
                end
                if type(cf.UpdateItems) == "function" then
                    pcall(hooksecurefunc, cf, "UpdateItems", function()
                        BR:ScheduleBagBiSOverlayRefresh()
                    end)
                end
            end
        end
        if ContainerFrameCombinedBags then
            if type(ContainerFrameCombinedBags.HookScript) == "function" then
                pcall(ContainerFrameCombinedBags.HookScript, ContainerFrameCombinedBags, "OnShow", function()
                    BR:ScheduleBagBiSOverlayRefresh()
                end)
            end
            if type(ContainerFrameCombinedBags.UpdateItems) == "function" then
                pcall(hooksecurefunc, ContainerFrameCombinedBags, "UpdateItems", function()
                    BR:ScheduleBagBiSOverlayRefresh()
                end)
            end
        end
        if BankFrame and type(BankFrame.HookScript) == "function" then
            pcall(BankFrame.HookScript, BankFrame, "OnShow", function()
                BR:ScheduleBagBiSOverlayRefresh()
            end)
        end
        if type(BankFrameItemButton_Update) == "function" then
            pcall(hooksecurefunc, "BankFrameItemButton_Update", function(btn)
                if btn and (not btn.IsShown or btn:IsShown()) then
                    local baseBankID = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
                    pcall(BR.UpdateBagButtonBiSOverlay, BR, btn, baseBankID)
                end
            end)
        end
        if GameTooltip and type(GameTooltip.SetBagItem) == "function" then
            pcall(hooksecurefunc, GameTooltip, "SetBagItem", function(tt, bag, slot)
                if tt == GameTooltip and bag ~= nil and slot ~= nil then
                    pcall(AppendBiSTooltipCue, tt, nil, nil, bag, slot, nil)
                end
            end)
        end
        if GameTooltip and type(GameTooltip.SetInventoryItem) == "function" then
            pcall(hooksecurefunc, GameTooltip, "SetInventoryItem", function(tt, unit, invSlot)
                if tt == GameTooltip and unit == "player" then
                    pcall(AppendBiSTooltipCue, tt, nil, nil, nil, nil, nil)
                end
            end)
        end
    end

    if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function" and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip == GameTooltip or tooltip == ItemRefTooltip then
                local id = (type(data) == "table") and tonumber(data.id) or nil
                local link = (type(data) == "table" and type(data.hyperlink) == "string") and data.hyperlink or nil
                pcall(AppendBiSTooltipCue, tooltip, id, nil, nil, nil, link)
            end
        end)
    else
        if GameTooltip and type(GameTooltip.HookScript) == "function" then
            pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(self)
                pcall(AppendBiSTooltipCue, self, nil, nil, nil, nil, nil)
            end)
        end
        if ItemRefTooltip and type(ItemRefTooltip.HookScript) == "function" then
            pcall(ItemRefTooltip.HookScript, ItemRefTooltip, "OnTooltipSetItem", function(self)
                pcall(AppendBiSTooltipCue, self, nil, nil, nil, nil, nil)
            end)
        end
    end
end

-- Event listener: keep equipped bags, bank bag slots, BiS overlays & played time updated automatically
local bagEvents = CreateFrame("Frame")
bagEvents:RegisterEvent("PLAYER_LOGIN")
bagEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
bagEvents:RegisterEvent("BAG_UPDATE")
bagEvents:RegisterEvent("BAG_UPDATE_DELAYED")
bagEvents:RegisterEvent("MAIL_SHOW")
bagEvents:RegisterEvent("TIME_PLAYED_MSG")
pcall(bagEvents.RegisterEvent, bagEvents, "BANKFRAME_OPENED")
pcall(bagEvents.RegisterEvent, bagEvents, "BANKFRAME_CLOSED")
pcall(bagEvents.RegisterEvent, bagEvents, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
pcall(bagEvents.RegisterEvent, bagEvents, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
pcall(bagEvents.RegisterEvent, bagEvents, "PLAYERBANKBAGSLOTS_CHANGED")
pcall(bagEvents.RegisterEvent, bagEvents, "PLAYERBANKSLOTS_CHANGED")
pcall(bagEvents.RegisterEvent, bagEvents, "UNIT_INVENTORY_CHANGED")
pcall(bagEvents.RegisterEvent, bagEvents, "ITEM_UNLOCKED")
pcall(bagEvents.RegisterEvent, bagEvents, "QUEST_LOG_UPDATE")
pcall(bagEvents.RegisterEvent, bagEvents, "QUEST_TURNED_IN")
pcall(bagEvents.RegisterEvent, bagEvents, "PLAYER_REGEN_ENABLED")

local function EnsureBankFrameShowHook()
    if BR._bankFrameHooked then return end
    if BankFrame and type(BankFrame.HookScript) == "function" then
        BR._bankFrameHooked = true
        pcall(BankFrame.HookScript, BankFrame, "OnShow", function()
            BR.isBankOpen = true
            pcall(BR.ScanCurrentPlayerBankBags, BR, true)
            if BR.matrixFrame and BR.matrixFrame.IsShown and BR.matrixFrame:IsShown() then
                pcall(BR.RefreshBagPriorityMatrix, BR)
            end
        end)
        pcall(BankFrame.HookScript, BankFrame, "OnHide", function()
            BR.isBankOpen = false
        end)
    end
end

local bankBagScanPending = false
local function ScheduleBankBagRefresh()
    if bankBagScanPending then return end
    bankBagScanPending = true
    local function doBankScan()
        bankBagScanPending = false
        if IsPlayerAtBank() then
            pcall(BR.ScanCurrentPlayerBankBags, BR, true)
            if BR.matrixFrame and BR.matrixFrame.IsShown and BR.matrixFrame:IsShown() then
                pcall(BR.RefreshBagPriorityMatrix, BR)
            end
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.25, doBankScan)
    else
        doBankScan()
    end
end

local bagScanPending = false
local bagScanDeferredCombat = false
local function ScheduleCurrentBagScan()
    if InCombatLockdown and InCombatLockdown() then
        bagScanDeferredCombat = true
        return
    end
    if bagScanPending then return end
    bagScanPending = true
    local function doBagScan()
        bagScanPending = false
        if InCombatLockdown and InCombatLockdown() then
            bagScanDeferredCombat = true
            return
        end
        bagScanDeferredCombat = false
        pcall(BR.ScanCurrentPlayerBags, BR)
        if BR.matrixFrame and BR.matrixFrame.IsShown and BR.matrixFrame:IsShown() then
            pcall(BR.RefreshBagPriorityMatrix, BR)
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(1.00, doBagScan)
    else
        doBagScan()
    end
end

bagEvents:SetScript("OnEvent", function(self, event, arg1)
    if event == "TIME_PLAYED_MSG" then
        local roster = NS:GetActiveRoster()
        local name = C.GetPlayerName()
        if name and roster[name] and tonumber(arg1) then
            roster[name].playedTime = tonumber(arg1)
        end
    elseif event == "BANKFRAME_OPENED" then
        EnsureBankFrameShowHook()
        BR.isBankOpen = true
        BR._bankInteractionActive = true
        pcall(BR.ScanCurrentPlayerBankBags, BR, true)
        if BR.matrixFrame and BR.matrixFrame.IsShown and BR.matrixFrame:IsShown() then
            pcall(BR.RefreshBagPriorityMatrix, BR)
        end
        pcall(BR.ScheduleBagBiSOverlayRefresh, BR)
        -- Follow-up refresh after server finishes populating bank bag containers & purchased slot count
        ScheduleBankBagRefresh()
    elseif event == "BANKFRAME_CLOSED" then
        -- Never re-scan after BANKFRAME_CLOSED: bank containers return 0 once closed and would wipe cache
        BR.isBankOpen = false
        BR._bankInteractionActive = false
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        local bankerType = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
        if bankerType and arg1 == bankerType then
            EnsureBankFrameShowHook()
            BR.isBankOpen = true
            BR._bankInteractionActive = true
            pcall(BR.ScanCurrentPlayerBankBags, BR, true)
            if BR.matrixFrame and BR.matrixFrame.IsShown and BR.matrixFrame:IsShown() then
                pcall(BR.RefreshBagPriorityMatrix, BR)
            end
            ScheduleBankBagRefresh()
        end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        local bankerType = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
        if bankerType and arg1 == bankerType then
            BR.isBankOpen = false
            BR._bankInteractionActive = false
        end
    elseif event == "PLAYERBANKBAGSLOTS_CHANGED" or event == "PLAYERBANKSLOTS_CHANGED" then
        if IsPlayerAtBank() then
            ScheduleBankBagRefresh()
            pcall(BR.ScheduleBagBiSOverlayRefresh, BR)
        end
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if (arg1 == nil or arg1 == "player") and IsPlayerAtBank() then
            ScheduleBankBagRefresh()
        end
    elseif event == "ITEM_UNLOCKED" then
        if IsPlayerAtBank() then
            ScheduleBankBagRefresh()
        end
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_TURNED_IN" then
        -- Lazy dirty-flag instead of synchronously rebuilding quest log 15x per burst (FU-068)
        activeQuestCache.dirty = true
        if HasAnyVisibleContainerOrBankFrame() then
            pcall(BR.ScheduleBagBiSOverlayRefresh, BR)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if bagScanDeferredCombat then
            bagScanDeferredCombat = false
            ScheduleCurrentBagScan()
        end
        if bisOverlayDeferredCombat and HasAnyVisibleContainerOrBankFrame() then
            bisOverlayDeferredCombat = false
            pcall(BR.ScheduleBagBiSOverlayRefresh, BR)
        end
    elseif event == "BAG_UPDATE" then
        -- P0 perf: BAG_UPDATE fires 4-20x per loot/move; only handle bank-bag range here,
        -- and let BAG_UPDATE_DELAYED drive debounced BiS/DEL? bag overlay refreshes!
        if IsPlayerAtBank() then
            local bagID = tonumber(arg1)
            local baseBankID, firstBankBag, maxBank = C.GetBankBagIDRange()
            if bagID == baseBankID or (bagID and bagID >= firstBankBag and bagID <= (firstBankBag + maxBank)) then
                ScheduleBankBagRefresh()
            end
        end
    else
        if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
            EnsureBankFrameShowHook()
            pcall(BR.InstallBagBiSHooks, BR)
            activeQuestCache.dirty = true
            if C_Timer and C_Timer.After then
                C_Timer.After(1.5, function()
                    if HasAnyVisibleContainerOrBankFrame() then
                        pcall(BR.RefreshBagBiSOverlays, BR)
                    end
                end)
            end
        end
        ScheduleCurrentBagScan()
        if event == "BAG_UPDATE_DELAYED" and IsPlayerAtBank() then
            ScheduleBankBagRefresh()
        end
        if HasAnyVisibleContainerOrBankFrame() then
            pcall(BR.ScheduleBagBiSOverlayRefresh, BR)
        end
    end
end)
