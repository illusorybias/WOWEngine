local addonName, NS = ...
NS.Compat = {}
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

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
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and type(n) == "number" then return n end
    elseif GetContainerNumSlots then
        local ok, n = pcall(GetContainerNumSlots, bag)
        if ok and type(n) == "number" then return n end
    end
    return 0
end

function C.GetContainerNumFreeSlots(bag)
    if C_Container and C_Container.GetContainerNumFreeSlots then
        local ok, free, bType = pcall(C_Container.GetContainerNumFreeSlots, bag)
        if ok and type(free) == "number" then return free, bType or 0 end
    elseif GetContainerNumFreeSlots then
        local ok, free, bType = pcall(GetContainerNumFreeSlots, bag)
        if ok and type(free) == "number" then return free, bType or 0 end
    end
    return 0, 0
end

function C.ContainerIDToInventoryID(bag)
    if C_Container and C_Container.ContainerIDToInventoryID then
        local ok, id = pcall(C_Container.ContainerIDToInventoryID, bag)
        if ok and id then return id end
    elseif ContainerIDToInventoryID then
        local ok, id = pcall(ContainerIDToInventoryID, bag)
        if ok and id then return id end
    end
    return nil
end

function C.GetNumBankSlots()
    if type(GetNumBankSlots) == "function" then
        local ok, numSlots, full = pcall(GetNumBankSlots)
        if ok then
            return tonumber(numSlots) or 0, (full == true or full == 1)
        end
    end
    return 0, false
end

local function IsForever16001Client()
    if type(GetBuildInfo) == "function" then
        local ok, _, _, _, toc = pcall(GetBuildInfo)
        if ok and tonumber(toc) and tonumber(toc) >= 16000 and tonumber(toc) < 17000 then
            return true
        end
    end
    if (tonumber(NUM_BANKBAGSLOTS) or 0) == 8 then
        return true
    end
    if type(CharacterReagentBag0Slot) == "table" then
        return true
    end
    return false
end

local function GetReagentBagContainerID()
    if Enum and Enum.BagIndex and tonumber(Enum.BagIndex.ReagentBag) then
        return tonumber(Enum.BagIndex.ReagentBag)
    end
    if tonumber(REAGENTBAG_CONTAINER) then
        return tonumber(REAGENTBAG_CONTAINER)
    end
    if type(CharacterReagentBag0Slot) == "table" then
        if type(CharacterReagentBag0Slot.GetBagID) == "function" then
            local ok, bid = pcall(CharacterReagentBag0Slot.GetBagID, CharacterReagentBag0Slot)
            if ok and tonumber(bid) and tonumber(bid) > 0 then
                return tonumber(bid)
            end
        end
        return (tonumber(NUM_BAG_SLOTS) or 4) + 1
    end
    local numBagSlots = tonumber(NUM_BAG_SLOTS) or 4
    local totalEquipped = tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or 0
    local numReagent = tonumber(NUM_REAGENTBAG_SLOTS) or 0
    if totalEquipped > numBagSlots or numReagent > 0 or IsForever16001Client() then
        return numBagSlots + 1
    end
    return nil
end

C.GetReagentBagContainerID = GetReagentBagContainerID

local function BuildPlayerBagInvSlotSet(reagentBagID)
    local set = {}
    for b = 1, 4 do
        local inv = C.ContainerIDToInventoryID(b)
        if tonumber(inv) then set[tonumber(inv)] = true end
    end
    if tonumber(reagentBagID) then
        local rInv = C.ContainerIDToInventoryID(tonumber(reagentBagID))
        if tonumber(rInv) then set[tonumber(rInv)] = true end
    end
    if type(CharacterReagentBag0Slot) == "table" and type(CharacterReagentBag0Slot.GetID) == "function" then
        local ok, rid = pcall(CharacterReagentBag0Slot.GetID, CharacterReagentBag0Slot)
        if ok and tonumber(rid) then set[tonumber(rid)] = true end
    end
    return set
end

local function ResolveVaultItemInvID(slotIdx)
    if type(BankButtonIDToInvSlotID) == "function" then
        local ok, id = pcall(BankButtonIDToInvSlotID, slotIdx)
        if ok and tonumber(id) then return tonumber(id) end
    end
    if C_Container and type(C_Container.BankButtonIDToInvSlotID) == "function" then
        local ok, id = pcall(C_Container.BankButtonIDToInvSlotID, slotIdx)
        if ok and tonumber(id) then return tonumber(id) end
    end
    return nil
end

local function ResolveBankSlotInvID(slotIdx, playerBagInvSet)
    local vaultItemInv = ResolveVaultItemInvID(slotIdx)
    local function isValidBankBagInv(id)
        local n = tonumber(id)
        if not n or n <= 0 then return false end
        if vaultItemInv and n == vaultItemInv then return false end
        if type(playerBagInvSet) == "table" and playerBagInvSet[n] then return false end
        return true
    end

    -- 1. Authoritative Blizzard BankSlotsFrame button (exact 1:1 UI parity when Bank UI exists)
    if type(BankSlotsFrame) == "table" then
        local btn = BankSlotsFrame["Bag" .. tostring(slotIdx)]
        if type(btn) == "table" and type(btn.GetInventorySlot) == "function" then
            local ok, id = pcall(btn.GetInventorySlot, btn)
            if ok and isValidBankBagInv(id) then return tonumber(id) end
        end
    end
    -- 2. Global BankButtonIDToInvSlotID(slotIdx, 1) (standard FrameXML signature)
    if type(BankButtonIDToInvSlotID) == "function" then
        local ok, id = pcall(BankButtonIDToInvSlotID, slotIdx, 1)
        if ok and isValidBankBagInv(id) then return tonumber(id) end
    end
    -- 3. C_Container.BankButtonIDToInvSlotID(slotIdx, 1)
    if C_Container and type(C_Container.BankButtonIDToInvSlotID) == "function" then
        local ok, id = pcall(C_Container.BankButtonIDToInvSlotID, slotIdx, 1)
        if ok and isValidBankBagInv(id) then return tonumber(id) end
    end
    return nil
end

-- WoW: Forever (1.60.1 / Interface 16001) permanent Bank Vault constant:
-- Standard base Bank Vault (-1) is ALWAYS 48 slots (8x6) on WoW: Forever (NEVER Classic 24/28/32).
-- On Forever 1.60.1, the 48-slot Bank Vault is backed by hidden item 242709 ("Character Bank Tab Bag (DNT)").
C.FOREVER_BANK_VAULT_SLOTS = 48
C.FOREVER_BANK_VAULT_ITEM_ID = 242709

-- Resolve Classic / WoW: Forever (1.60.1) bank container IDs safely:
-- Returns baseBankID (-1, 48-slot 8x6 Forever vault), firstBankBagID (6 when ReagentBag occupies 5; 5 otherwise), maxBankBagSlots (8 on WoW: Forever 1.60.1)
function C.GetBankBagIDRange()
    local baseBankID = (Enum and Enum.BagIndex and tonumber(Enum.BagIndex.Bank)) or tonumber(BANK_CONTAINER) or -1
    local numBagSlots = tonumber(NUM_BAG_SLOTS) or 4
    local reagentBagID = GetReagentBagContainerID()
    local playerBagInvSet = BuildPlayerBagInvSlotSet(reagentBagID)
    local firstBankBag = nil

    -- 1. Authoritative BankSlotsFrame.Bag1 button bagID (if exposed directly)
    if type(BankSlotsFrame) == "table" and type(BankSlotsFrame.Bag1) == "table" and type(BankSlotsFrame.Bag1.GetBagID) == "function" then
        local okB, btnBag = pcall(BankSlotsFrame.Bag1.GetBagID, BankSlotsFrame.Bag1)
        local nBag = okB and tonumber(btnBag) or nil
        if nBag and nBag > numBagSlots and nBag ~= baseBankID and nBag ~= reagentBagID then
            firstBankBag = nBag
        end
    end

    -- 2. Authoritative 1:1 match via BankSlotsFrame / BankButtonIDToInvSlotID(1, 1) <-> ContainerIDToInventoryID
    if not firstBankBag then
        local b1Inv = ResolveBankSlotInvID(1, playerBagInvSet)
        if b1Inv then
            for candBagID = 5, 18 do
                if candBagID ~= reagentBagID and candBagID ~= baseBankID then
                    local candInv = C.ContainerIDToInventoryID(candBagID)
                    if candInv and candInv == b1Inv and not playerBagInvSet[candInv] then
                        firstBankBag = candBagID
                        break
                    end
                end
            end
        end
    end

    -- 3. Enum.BagIndex.BankBag_1 (guarded against colliding with reagentBagID or baseBankID)
    if not firstBankBag and Enum and Enum.BagIndex and tonumber(Enum.BagIndex.BankBag_1) then
        local enumB1 = tonumber(Enum.BagIndex.BankBag_1)
        if enumB1 ~= baseBankID and (not reagentBagID or enumB1 ~= reagentBagID) then
            firstBankBag = enumB1
        end
    end

    -- 4. Fallback: skip past standard inventory bags + Reagent Bag slot (6 on WoW: Forever 1.60.1)
    if not firstBankBag then
        firstBankBag = numBagSlots + 1
        if reagentBagID and firstBankBag == reagentBagID then
            firstBankBag = firstBankBag + 1
        elseif (tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or 0) >= 5 or IsForever16001Client() then
            firstBankBag = 6
        end
    end

    -- WoW: Forever (1.60.1 / Interface 16001) supports 8 bank bag slots (B1-B8)
    local maxBankBagSlots = tonumber(NUM_BANKBAGSLOTS) or 8
    if (Enum and Enum.BagIndex and tonumber(Enum.BagIndex.BankBag_8))
        or (type(BankSlotsFrame) == "table" and BankSlotsFrame.Bag8 ~= nil) then
        if maxBankBagSlots < 8 then maxBankBagSlots = 8 end
    end
    if maxBankBagSlots < 6 then maxBankBagSlots = 6 end
    if maxBankBagSlots > 8 then maxBankBagSlots = 8 end
    return baseBankID, firstBankBag, maxBankBagSlots
end

-- Resolve exact container bagID and equipment invSlot for Bank Bag Slot `slotIdx` (1..8)
-- Uses BankSlotsFrame / BankButtonIDToInvSlotID(idx, 1) <-> ContainerIDToInventoryID 1:1 matching first
-- so Slot 5 Reagent Bag and Vault (-1) can NEVER shift B1..B8 columns on WoW: Forever 1.60.1 (Interface 16001).
function C.GetBankBagSlotInfo(slotIdx)
    local idx = tonumber(slotIdx) or 1
    local baseBankID = (Enum and Enum.BagIndex and tonumber(Enum.BagIndex.Bank)) or tonumber(BANK_CONTAINER) or -1
    local reagentBagID = GetReagentBagContainerID()
    local playerBagInvSet = BuildPlayerBagInvSlotSet(reagentBagID)
    local expectedInvSlot = ResolveBankSlotInvID(idx, playerBagInvSet)

    -- 1. Direct BankSlotsFrame.BagN:GetBagID() if available and valid
    if type(BankSlotsFrame) == "table" then
        local btn = BankSlotsFrame["Bag" .. tostring(idx)]
        if type(btn) == "table" and type(btn.GetBagID) == "function" then
            local okB, btnBag = pcall(btn.GetBagID, btn)
            local nBag = okB and tonumber(btnBag) or nil
            if nBag and nBag > 4 and nBag ~= baseBankID and nBag ~= reagentBagID then
                local bInv = expectedInvSlot or C.ContainerIDToInventoryID(nBag)
                if not bInv or not playerBagInvSet[bInv] then
                    return nBag, bInv
                end
            end
        end
    end

    -- 2. Exact Enum.BagIndex.BankBag_N verified against expectedInvSlot
    if Enum and Enum.BagIndex then
        local enumID = tonumber(Enum.BagIndex["BankBag_" .. tostring(idx)])
        if enumID and enumID ~= baseBankID and enumID ~= reagentBagID then
            local enumInv = C.ContainerIDToInventoryID(enumID)
            if (not enumInv or not playerBagInvSet[enumInv]) and ((not expectedInvSlot) or (enumInv == expectedInvSlot)) then
                return enumID, expectedInvSlot or enumInv
            end
        end
    end

    -- 3. 1:1 scan of container IDs 5..18 matching expectedInvSlot (excluding Reagent Bag & player bags)
    if expectedInvSlot then
        for candBagID = 5, 18 do
            if candBagID ~= reagentBagID and candBagID ~= baseBankID then
                local candInv = C.ContainerIDToInventoryID(candBagID)
                if candInv and candInv == expectedInvSlot and not playerBagInvSet[candInv] then
                    return candBagID, expectedInvSlot
                end
            end
        end
    end

    -- 4. Enum.BagIndex.BankBag_N fallback (guarded)
    if Enum and Enum.BagIndex then
        local enumID = tonumber(Enum.BagIndex["BankBag_" .. tostring(idx)])
        if enumID and enumID ~= baseBankID and enumID ~= reagentBagID then
            return enumID, expectedInvSlot or C.ContainerIDToInventoryID(enumID)
        end
    end

    -- 5. Deterministic offset fallback (firstBankBag + idx - 1, never overlapping reagentBagID)
    local _, firstBankBag = C.GetBankBagIDRange()
    local fallbackBagID = firstBankBag + idx - 1
    if reagentBagID and fallbackBagID == reagentBagID then
        fallbackBagID = fallbackBagID + 1
    end
    return fallbackBagID, expectedInvSlot or C.ContainerIDToInventoryID(fallbackBagID)
end

function C.IsQuestFlaggedCompleted(questID)
    local qid = tonumber(questID)
    if not qid or qid <= 0 then return false end
    if C_QuestLog and type(C_QuestLog.IsQuestFlaggedCompleted) == "function" then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
        if ok and done == true then return true end
    end
    if type(IsQuestFlaggedCompleted) == "function" then
        local ok, done = pcall(IsQuestFlaggedCompleted, qid)
        if ok and done == true then return true end
    end
    return false
end

function C.IsQuestActive(questID)
    local qid = tonumber(questID)
    if not qid or qid <= 0 then return false end
    if C_QuestLog and type(C_QuestLog.IsOnQuest) == "function" then
        local ok, onQ = pcall(C_QuestLog.IsOnQuest, qid)
        if ok and onQ == true then return true end
    end
    if type(GetQuestLogIndexByID) == "function" then
        local ok, idx = pcall(GetQuestLogIndexByID, qid)
        if ok and tonumber(idx) and tonumber(idx) > 0 then return true end
    end
    if C_QuestLog and type(C_QuestLog.GetLogIndexForQuestID) == "function" then
        local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, qid)
        if ok and tonumber(idx) and tonumber(idx) > 0 then return true end
    end
    local numEntries = 0
    if type(GetNumQuestLogEntries) == "function" then
        local ok, n = pcall(GetNumQuestLogEntries)
        if ok and type(n) == "number" then numEntries = n end
    elseif C_QuestLog and type(C_QuestLog.GetNumQuestLogEntries) == "function" then
        local ok, n = pcall(C_QuestLog.GetNumQuestLogEntries)
        if ok and type(n) == "number" then numEntries = n end
    end
    for i = 1, numEntries do
        local isHeader, entryQid = false, nil
        if type(GetQuestLogTitle) == "function" then
            local ok, _, _, _, header, _, _, _, foundID = pcall(GetQuestLogTitle, i)
            if ok then
                isHeader = header and true or false
                entryQid = tonumber(foundID)
            end
        elseif C_QuestLog and type(C_QuestLog.GetInfo) == "function" then
            local ok, info = pcall(C_QuestLog.GetInfo, i)
            if ok and type(info) == "table" then
                isHeader = info.isHeader and true or false
                entryQid = tonumber(info.questID)
            end
        end
        if not isHeader and entryQid == qid then
            return true
        end
    end
    return false
end

function C.GetItemCountSafe(itemID, includeBank)
    local id = tonumber(itemID)
    if not id or id <= 0 then return 0 end
    if C_Item and type(C_Item.GetItemCount) == "function" then
        local ok, cnt = pcall(C_Item.GetItemCount, id, includeBank and true or false)
        if ok and type(cnt) == "number" then return cnt end
    end
    if type(GetItemCount) == "function" then
        local ok, cnt = pcall(GetItemCount, id, includeBank and true or false)
        if ok and type(cnt) == "number" then return cnt end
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

function C.GetContainerItemID(bag, slot)
    if C_Container and type(C_Container.GetContainerItemID) == "function" then
        local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
        if ok and id then return id end
    elseif type(GetContainerItemID) == "function" then
        local ok, id = pcall(GetContainerItemID, bag, slot)
        if ok and id then return id end
    end
    if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" and info.itemID then
            return info.itemID
        end
    end
    local link = C.GetContainerItemLink(bag, slot)
    if link and type(C.ExtractItemID) == "function" then
        return C.ExtractItemID(link)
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
    "Cooking", "Fishing", "First Aid", "Comprehension", "Lockpicking", "Poisons",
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
    return (_G.Mastercraft ~= nil) or (_G.MasterCraft ~= nil) or (_G.MastercraftForever ~= nil)
        or (_G.MastercraftDB ~= nil) or (_G.MasterCraftDB ~= nil) or (_G.MastercraftForeverDB ~= nil)
        or C.IsAddOnLoaded("Mastercraft") or C.IsAddOnLoaded("MastercraftForever")
end

-- FU-058: Nil-safe read-only Auctionator hold protection check for Mail Sorter
function C.IsAuctionatorItemProtected(itemID, itemLink)
    local numID = tonumber(itemID) or (itemLink and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil
    if not numID then return false end
    if type(_G.WOWEngine_AuctionatorExclude) == "table" and (_G.WOWEngine_AuctionatorExclude[numID] or _G.WOWEngine_AuctionatorExclude[tostring(numID)]) then
        return true
    end
    -- Optional read-only check of Auctionator's active selling-favourites / posted holds if exposed
    local Auc = _G.Auctionator
    if type(Auc) == "table" then
        if type(Auc.Selling) == "table" and type(Auc.Selling.IsFavourite) == "function" then
            local okF, isFav = pcall(Auc.Selling.IsFavourite, { itemID = numID, itemLink = itemLink })
            if okF and isFav == true then
                return true
            end
        end
    end
    local cfg = _G.AUCTIONATOR_CONFIG
    if type(cfg) == "table" and type(cfg.selling_favourites_keys_2) == "table" then
        local fk = cfg.selling_favourites_keys_2
        if fk[tostring(numID)] or fk["g:" .. tostring(numID)] or fk[numID] then
            return true
        end
    end
    return false
end

C.AH_SCAN_MAX_AGE_SECONDS = 86400 -- 24 hours

-- FU-039: Separate AH Hub Buckets for WoW: Forever (1.60.1)
C.AH_HUB_KEYS = { "booty_bay", "merchant", "horde", "alliance" }
C.AH_HUB_ORDER = { "ALL", "booty_bay", "merchant", "horde", "alliance" }
C.AH_HUB_LABELS = {
    ALL       = "All Hubs",
    booty_bay = "Booty Bay AH",
    merchant  = "Merchant AH",
    horde     = "Horde AH",
    alliance  = "Alliance AH",
}
C.AH_HUB_SHORT = {
    ALL       = "All Hubs",
    booty_bay = "BB AH",
    merchant  = "Merch AH",
    horde     = "Horde AH",
    alliance  = "Ally AH",
}

local function SafeLowerString(val)
    if type(val) ~= "string" then return "" end
    if C.IsSecret(val) then return "" end
    return string.lower(val)
end

local function SafeRealmKey()
    if type(GetRealmName) == "function" then
        local ok, r = pcall(GetRealmName)
        if ok and type(r) == "string" and r ~= "" and not C.IsSecret(r) then
            return r
        end
    end
    return "Forever"
end

-- Persist 4 completely isolated AH hub scan buckets in SavedVariables (one hub never overwrites another)
function C.EnsureAHHubDB()
    if type(WOWEngineDB) ~= "table" then WOWEngineDB = {} end
    if type(WOWEngineDB.ahHubScans) ~= "table" then WOWEngineDB.ahHubScans = {} end
    local realm = SafeRealmKey()
    if type(WOWEngineDB.ahHubScans[realm]) ~= "table" then
        WOWEngineDB.ahHubScans[realm] = {}
    end
    local rdb = WOWEngineDB.ahHubScans[realm]
    for _, hk in ipairs(C.AH_HUB_KEYS) do
        if type(rdb[hk]) ~= "table" then
            rdb[hk] = { lastScanTs = nil, source = nil, items = {} }
        end
        if type(rdb[hk].items) ~= "table" then
            rdb[hk].items = {}
        end
    end
    return rdb, realm
end

-- Auto-detect the active AH hub from current NPC, subzone, zone, or faction (read-only, nil-safe)
-- Returns: (hubKey, isExactAHZoneMatch)
function C.DetectCurrentAHHub()
    local npcName = ""
    if type(UnitName) == "function" then
        local okN, n = pcall(UnitName, "npc")
        if okN and type(n) == "string" and not C.IsSecret(n) and n ~= "" then
            npcName = string.lower(n)
        else
            local okT, t = pcall(UnitName, "target")
            if okT and type(t) == "string" and not C.IsSecret(t) and t ~= "" then
                npcName = string.lower(t)
            end
        end
    end
    local subZone = (type(GetSubZoneText) == "function") and SafeLowerString(select(2, pcall(GetSubZoneText))) or ""
    local miniZone = (type(GetMinimapZoneText) == "function") and SafeLowerString(select(2, pcall(GetMinimapZoneText))) or ""
    local realZone = (type(GetRealZoneText) == "function") and SafeLowerString(select(2, pcall(GetRealZoneText))) or ""
    local zoneText = (type(GetZoneText) == "function") and SafeLowerString(select(2, pcall(GetZoneText))) or ""
    local blob = table.concat({ npcName, subZone, miniZone, realZone, zoneText }, " ")

    -- 1. Merchant AH (WoW: Forever Merchant's Favor / Merchant Hub / Zephras / Blackwater Merchant Exchange)
    if (string.find(blob, "merchant", 1, true) and (
            string.find(blob, "auction", 1, true)
            or string.find(blob, "favor", 1, true)
            or string.find(blob, "hub", 1, true)
            or string.find(blob, "cove", 1, true)
            or string.find(blob, "bazaar", 1, true)
            or string.find(blob, "exchange", 1, true)
            or string.find(blob, "market", 1, true)
            or string.find(blob, "guild", 1, true)
            or string.find(blob, "quarter", 1, true)
        ))
        or string.find(blob, "merchant ah", 1, true)
        or string.find(blob, "zephras", 1, true) then
        return "merchant", true
    end

    -- 2. Booty Bay AH / Goblin Neutral Auction Houses (Booty Bay, Gadgetzan, Everlook)
    if string.find(blob, "booty bay", 1, true)
        or string.find(blob, "gadgetzan", 1, true)
        or string.find(blob, "everlook", 1, true)
        or string.find(blob, "o'reely", 1, true)
        or string.find(blob, "kresky", 1, true)
        or string.find(blob, "beardo", 1, true)
        or string.find(blob, "silva'las", 1, true)
        or string.find(blob, "wabang", 1, true)
        or string.find(blob, "neutral auction", 1, true) then
        return "booty_bay", true
    end

    -- 3. Horde Capital AH
    if string.find(blob, "orgrimmar", 1, true)
        or string.find(blob, "undercity", 1, true)
        or string.find(blob, "thunder bluff", 1, true) then
        return "horde", true
    end

    -- 4. Alliance Capital AH
    if string.find(blob, "stormwind", 1, true)
        or string.find(blob, "ironforge", 1, true)
        or string.find(blob, "darnassus", 1, true) then
        return "alliance", true
    end

    -- 5. Fallback to active player's faction
    local fac = (type(UnitFactionGroup) == "function") and SafeLowerString(select(2, pcall(UnitFactionGroup, "player"))) or ""
    if fac == "alliance" then
        return "alliance", false
    end
    return "horde", false
end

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
            consider(Auc.SavedState.TimeOfLastScan)
            consider(Auc.SavedState.LastFullScanTime)
        end
        if type(Auc.State) == "table" then
            consider(Auc.State.LastFullScanTime)
            consider(Auc.State.TimeOfLastReplicateScan)
            consider(Auc.State.TimeOfLastGetAllScan)
            consider(Auc.State.TimeOfLastBrowseScan)
            consider(Auc.State.TimeOfLastScan)
        end
    end
    consider(_G.AUCTIONATOR_LAST_SCAN_TIME)
    if type(_G.AUCTIONATOR_SAVEDVARS) == "table" then
        consider(_G.AUCTIONATOR_SAVEDVARS.lastScanTime)
        consider(_G.AUCTIONATOR_SAVEDVARS.TimeOfLastReplicateScan)
        consider(_G.AUCTIONATOR_SAVEDVARS.TimeOfLastGetAllScan)
        consider(_G.AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan)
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

local function MatchBucketKeyToHub(bucketKey, hubKey, isLiveHub)
    if type(bucketKey) ~= "string" then return false end
    local low = string.lower(bucketKey)
    local hasExplicitHub = (string.find(low, "merchant", 1, true) ~= nil)
        or (string.find(low, "neutral", 1, true) ~= nil)
        or (string.find(low, "booty", 1, true) ~= nil)
        or (string.find(low, "goblin", 1, true) ~= nil)
        or (string.find(low, "horde", 1, true) ~= nil)
        or (string.find(low, "alliance", 1, true) ~= nil)
    -- ERR-026: Single-realm Auctionator buckets without a faction/hub suffix belong to the active live hub
    if not hasExplicitHub then
        return (isLiveHub == true)
    end
    if hubKey == "merchant" then
        return string.find(low, "merchant", 1, true) ~= nil
    elseif hubKey == "booty_bay" then
        return (string.find(low, "neutral", 1, true) ~= nil)
            or (string.find(low, "booty", 1, true) ~= nil)
            or (string.find(low, "goblin", 1, true) ~= nil)
    elseif hubKey == "horde" then
        return (string.find(low, "horde", 1, true) ~= nil)
            and (string.find(low, "merchant", 1, true) == nil)
            and (string.find(low, "neutral", 1, true) == nil)
    elseif hubKey == "alliance" then
        return (string.find(low, "alliance", 1, true) ~= nil)
            and (string.find(low, "merchant", 1, true) == nil)
            and (string.find(low, "neutral", 1, true) == nil)
    end
    return false
end

local function NormalizeRealmToken(s)
    if type(s) ~= "string" then return "" end
    return string.lower(string.gsub(s, "[%s%-']", ""))
end

local function IsAuctionFrameCurrentlyOpen()
    local function shown(f)
        if type(f) ~= "table" then return false end
        if type(f.IsForbidden) == "function" then
            local okF, forb = pcall(f.IsForbidden, f)
            if okF and forb then return false end
        end
        if type(f.IsShown) == "function" then
            local okS, vis = pcall(f.IsShown, f)
            return okS and vis == true
        end
        return false
    end
    return shown(_G.AuctionFrame) or shown(_G.AuctionHouseFrame)
end

-- Strict per-hub ownership check for global/single-realm Auctionator & Auctioneer live APIs (ERR-023 / ERR-026).
-- Prevents scanning Booty Bay AH and flying to Orgrimmar from contaminating Horde AH (or vice versa).
local function IsHubLiveSource(hubKey, nowOpt, rdbOpt)
    if not hubKey or hubKey == "ALL" then return false end
    local now = tonumber(nowOpt) or SafeUnixNow()
    local rdb = (type(rdbOpt) == "table") and rdbOpt or C.EnsureAHHubDB()

    -- 1. If the AH UI is open right now, live APIs belong strictly to the opened hub
    if IsAuctionFrameCurrentlyOpen() then
        local openHub = C._lastOpenedAHHub
        if not openHub then
            openHub = C.DetectCurrentAHHub()
            C._lastOpenedAHHub = openHub
        end
        return openHub == hubKey
    end

    -- 2. If we recorded which hub the last live AH scan occurred at (<24h), honor it strictly
    local lastHub = (type(rdb) == "table") and rdb._lastLiveScanHub or nil
    local lastTs = (type(rdb) == "table") and tonumber(rdb._lastLiveScanTs) or nil
    if lastHub and C.AH_HUB_LABELS[lastHub] then
        if (not lastTs) or (now > 0 and (now - lastTs) < C.AH_SCAN_MAX_AGE_SECONDS) then
            return lastHub == hubKey
        end
    end

    -- 3. Otherwise, ONLY match when standing in an exact recognized AH zone (never a fallback faction guess!)
    local detHub, isExact = C.DetectCurrentAHHub()
    if isExact and detHub == hubKey then
        return true
    end
    return false
end

-- ERR-026: Per-bucket normalized key index, suffixed itemID index & max-scan-day cache (cleared on scan complete / Refresh)
local _aucBucketMetaCache = {}
local _aucBucketMetaCacheTime = 0

function C.PruneExpiredAHHubEntries(maxAgeSec)
    local limit = tonumber(maxAgeSec) or C.AH_SCAN_MAX_AGE_SECONDS
    local now = SafeUnixNow()
    if now <= 0 then return 0 end
    local rdb = C.EnsureAHHubDB()
    local pruned = 0
    for _, hk in ipairs(C.AH_HUB_KEYS) do
        local b = rdb[hk]
        if type(b) == "table" and type(b.items) == "table" then
            for ik, rec in pairs(b.items) do
                local ts = (type(rec) == "table") and tonumber(rec.ts) or nil
                if (not ts) or (now - ts) >= limit then
                    b.items[ik] = nil
                    pruned = pruned + 1
                end
            end
        end
    end
    return pruned
end

function C.InvalidateAuctionHouseCaches(pruneExpired)
    _aucBucketMetaCache = {}
    _aucBucketMetaCacheTime = 0
    if pruneExpired then
        pcall(C.PruneExpiredAHHubEntries, C.AH_SCAN_MAX_AGE_SECONDS)
    end
end

local function GetRecordMaxDay(rec)
    if type(rec) ~= "table" then return -1 end
    local best = -1
    for _, sub in ipairs({ rec.a, rec.h, rec.l }) do
        if type(sub) == "table" then
            for dk in pairs(sub) do
                local dn = tonumber(dk)
                if dn and dn > best then best = dn end
            end
        end
    end
    return best
end

local function GetAuctionatorBucketMeta(bucket)
    if type(bucket) ~= "table" then return nil end
    local now = (type(GetTime) == "function" and GetTime()) or 0
    if (now - _aucBucketMetaCacheTime) > 15 then
        _aucBucketMetaCache = {}
        _aucBucketMetaCacheTime = now
    end
    local cached = _aucBucketMetaCache[bucket]
    if cached then return cached end

    local lowerIndex = {}
    local idPrefixIndex = {}
    local idPrefixDay = {}
    local maxDay = -1
    for k, rec in pairs(bucket) do
        if type(rec) == "table" then
            local recDay = GetRecordMaxDay(rec)
            if recDay > maxDay then maxDay = recDay end
            if type(k) == "string" then
                local lk = string.lower(k)
                if not lowerIndex[lk] then
                    lowerIndex[lk] = rec
                end
                -- Index suffixed Auctionator Classic/Forever item keys ("4306:0", "g:4306:0", "gr:4306:...", "i:4306:...")
                local baseNumStr = string.match(lk, "^(%d+):")
                    or string.match(lk, "^[gi]r?:(%d+):")
                    or string.match(lk, "^[gi]r?:(%d+)$")
                local baseNum = baseNumStr and tonumber(baseNumStr) or nil
                if baseNum and baseNum > 0 then
                    local prevDay = idPrefixDay[baseNum] or -2
                    if (not idPrefixIndex[baseNum]) or (recDay > prevDay) then
                        idPrefixIndex[baseNum] = rec
                        idPrefixDay[baseNum] = recDay
                    end
                end
            end
        end
    end
    local meta = { lowerIndex = lowerIndex, idPrefixIndex = idPrefixIndex, maxDay = maxDay }
    _aucBucketMetaCache[bucket] = meta
    return meta
end

local function LookupRecordInAuctionatorBucket(bucket, idNum, idKey, itemLink, itemName, itemNameLow)
    if type(bucket) ~= "table" then return nil end
    -- Fast O(1) lookups across numeric/string itemID, Auctionator Classic prefixes, link, and exact name
    local rec = bucket[idKey] or bucket[idNum]
        or bucket["g:" .. idKey] or bucket["gr:" .. idKey] or bucket["i:" .. idKey]
        or bucket[idKey .. ":0"]
    if type(rec) == "table" then return rec end
    local meta = GetAuctionatorBucketMeta(bucket)
    if meta and meta.idPrefixIndex and idNum and meta.idPrefixIndex[idNum] then
        return meta.idPrefixIndex[idNum]
    end
    if type(itemLink) == "string" and itemLink ~= "" then
        rec = bucket[itemLink]
        if type(rec) == "table" then return rec end
    end
    if type(itemName) == "string" and itemName ~= "" then
        rec = bucket[itemName]
        if type(rec) == "table" then return rec end
    end
    if type(itemNameLow) == "string" and itemNameLow ~= "" then
        rec = bucket[itemNameLow]
        if type(rec) == "table" then return rec end
        if meta and meta.lowerIndex then
            rec = meta.lowerIndex[itemNameLow]
            if type(rec) == "table" then return rec end
        end
    end
    return nil
end

-- Summarize scan freshness for a specific AH hub (or across all 4 hubs when hubKeyOpt == "ALL")
function C.GetAuctionHouseScanFreshnessSummary(maxAgeSec, hubKeyOpt)
    local limit = tonumber(maxAgeSec) or C.AH_SCAN_MAX_AGE_SECONDS
    local hubKey = (hubKeyOpt and C.AH_HUB_LABELS[hubKeyOpt]) and hubKeyOpt or "ALL"
    local now = SafeUnixNow()
    local hasAuc = C.IsAuctionatorAvailable()
    local hasAeer = C.IsAuctioneerAvailable()
    local rdb = C.EnsureAHHubDB()

    local function evalHub(hk)
        local b = rdb[hk]
        local ts = (type(b) == "table" and tonumber(b.lastScanTs)) or nil
        local src = (type(b) == "table" and b.source) or nil
        -- Check live Auctionator/Auctioneer global scan timestamp strictly for the hub owning live scan data;
        -- also adopt it if it is NEWER than a previously stale persisted bucket.lastScanTs (ERR-026)
        if IsHubLiveSource(hk, now, rdb) then
            local aucTs = hasAuc and GetAuctionatorRealmScanTimestamp() or nil
            local aeerTs = hasAeer and GetAuctioneerRealmScanTimestamp() or nil
            if aucTs and ((not ts) or aucTs > ts) and ((not aeerTs) or aucTs >= aeerTs) then
                ts = aucTs
                src = "Auctionator"
            elseif aeerTs and ((not ts) or aeerTs > ts) then
                ts = aeerTs
                src = "Auctioneer"
            end
        end
        local age = (ts and now > 0) and math.max(0, now - ts) or nil
        return {
            hubKey = hk,
            hubLabel = C.AH_HUB_LABELS[hk] or hk,
            lastScanTs = ts,
            lastScanAgeSec = age,
            source = src,
            isFresh = (age ~= nil and age < limit) and true or false,
            isStale = (age ~= nil and age >= limit) and true or false,
        }
    end

    local perHub = {}
    for _, hk in ipairs(C.AH_HUB_KEYS) do
        perHub[hk] = evalHub(hk)
    end

    local bestAge = nil
    local bestSource = nil
    local bestHub = (hubKey ~= "ALL") and hubKey or nil
    local isFresh = false
    local isStale = false

    if hubKey ~= "ALL" then
        local h = perHub[hubKey]
        bestAge = h.lastScanAgeSec
        bestSource = h.source
        isFresh = h.isFresh
        isStale = h.isStale
    else
        for _, hk in ipairs(C.AH_HUB_KEYS) do
            local h = perHub[hk]
            if h.isFresh then
                isFresh = true
                if bestAge == nil or (h.lastScanAgeSec and h.lastScanAgeSec < bestAge) then
                    bestAge = h.lastScanAgeSec
                    bestSource = h.source
                    bestHub = hk
                end
            elseif h.isStale then
                isStale = true
                if (not isFresh) and (bestAge == nil or (h.lastScanAgeSec and h.lastScanAgeSec < bestAge)) then
                    bestAge = h.lastScanAgeSec
                    bestSource = h.source
                    bestHub = hk
                end
            end
        end
    end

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
        hubKey = hubKey,
        hubLabel = C.AH_HUB_LABELS[hubKey] or "All Hubs",
        bestHubKey = bestHub,
        bestHubLabel = bestHub and (C.AH_HUB_LABELS[bestHub] or bestHub) or nil,
        source = bestSource,
        lastScanAgeSec = bestAge,
        isFresh = isFresh,
        isStale = (not isFresh) and isStale or false,
        perHub = perHub,
    }
end

-- Query Auctionator strictly scoped to a hubKey (or active hub if nil) so hubs never cross-contaminate
-- ERR-026 / ERR-023: Normalizes lookups across itemID, suffixed keys, itemLink, and itemName; prevents UTC-midnight & old-Replicate false-stale bugs
local function QueryAuctionatorRecordForHub(idNum, itemLink, now, hubKey, itemNameOpt, hubLastScanTs, rdbOpt)
    local price = nil
    local listedCount = nil
    local ageSeconds = nil
    local ageDays = nil

    local Auc = _G.Auctionator
    local idKey = tostring(idNum)
    local isLiveHub = (not hubKey) or IsHubLiveSource(hubKey, now, rdbOpt)

    -- Resolve itemName and itemLink when available via WoW item cache
    local resolvedName = (type(itemNameOpt) == "string" and itemNameOpt ~= "") and itemNameOpt or nil
    local resolvedLink = (type(itemLink) == "string" and itemLink ~= "") and itemLink or nil
    if (not resolvedName or not resolvedLink) and type(C.GetItemInfo) == "function" then
        local okI, iName, iLink = pcall(C.GetItemInfo, idNum)
        if okI then
            if not resolvedName and type(iName) == "string" and iName ~= "" and not C.IsSecret(iName) then
                resolvedName = iName
            end
            if not resolvedLink and type(iLink) == "string" and iLink ~= "" and not C.IsSecret(iLink) then
                resolvedLink = iLink
            end
        end
    end
    if not resolvedName and resolvedLink then
        resolvedName = C.ExtractItemName(resolvedLink)
    end
    local resolvedNameLow = resolvedName and string.lower(C.Trim(resolvedName)) or nil

    -- 1. Live Auctionator v1 API applies strictly to the active hub the player is at
    if isLiveHub and type(Auc) == "table" and type(Auc.API) == "table" and type(Auc.API.v1) == "table" then
        local api = Auc.API.v1
        if type(api.GetAuctionPriceByItemID) == "function" then
            local ok, p = pcall(api.GetAuctionPriceByItemID, "WOWEngine", idNum)
            if ok and type(p) == "number" and p > 0 then
                price = p
            end
        end
        if (not price) and resolvedLink and type(api.GetAuctionPriceByItemLink) == "function" then
            local ok, p = pcall(api.GetAuctionPriceByItemLink, "WOWEngine", resolvedLink)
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
        if (ageDays == nil) and resolvedLink and type(api.GetAuctionAgeByItemLink) == "function" then
            local ok, d = pcall(api.GetAuctionAgeByItemLink, "WOWEngine", resolvedLink)
            if ok and type(d) == "number" and d >= 0 then
                ageDays = d
            end
        end
    end

    local scanDay0 = (type(Auc) == "table" and type(Auc.Constants) == "table" and tonumber(Auc.Constants.SCAN_DAY_0)) or 1577836800
    local curScanDay = (now > scanDay0) and math.floor((now - scanDay0) / 86400) or nil
    local bestObservedDay = -1
    local bucketMaxDay = -1

    local function inspectPriceRec(rec, parentBucket)
        if type(rec) ~= "table" then return end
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
        if type(rec.h) == "table" then
            for dayK in pairs(rec.h) do
                local dn = tonumber(dayK)
                if dn and dn > bestDay then
                    bestDay = dn
                end
            end
        end
        if type(rec.l) == "table" then
            for dayK in pairs(rec.l) do
                local dn = tonumber(dayK)
                if dn and dn > bestDay then
                    bestDay = dn
                end
            end
        end
        if bestDay > bestObservedDay then
            bestObservedDay = bestDay
        end

        if not price then
            local mVal = tonumber(rec.m) or tonumber(rec.mr)
            if mVal and mVal > 0 then
                price = mVal
            elseif bestDay >= 0 then
                local lDayVal = (type(rec.l) == "table") and tonumber(rec.l[tostring(bestDay)] or rec.l[bestDay]) or nil
                local hDayVal = (type(rec.h) == "table") and tonumber(rec.h[tostring(bestDay)] or rec.h[bestDay]) or nil
                if lDayVal and lDayVal > 0 then
                    price = lDayVal
                elseif hDayVal and hDayVal > 0 then
                    price = hDayVal
                end
            end
        end

        if tonumber(rec.t) and tonumber(rec.t) > 1000000000 and now > 0 then
            local recAge = math.max(0, now - tonumber(rec.t))
            if ageSeconds == nil or recAge < ageSeconds then
                ageSeconds = recAge
            end
        end

        if type(parentBucket) == "table" then
            local meta = GetAuctionatorBucketMeta(parentBucket)
            if meta and meta.maxDay and meta.maxDay > bucketMaxDay then
                bucketMaxDay = meta.maxDay
            end
        end

        if ageDays == nil and bestDay >= 0 then
            if bucketMaxDay >= 0 and bestDay == bucketMaxDay then
                -- Item was seen on the latest scan day stored in this Auctionator DB (immune to SCAN_DAY_0 timezone drift)
                ageDays = 0
            elseif curScanDay ~= nil then
                ageDays = math.max(0, curScanDay - bestDay)
            end
        end
    end

    -- 2. Auctionator in-memory Database helper (active hub only)
    if isLiveHub and type(Auc) == "table" and type(Auc.Database) == "table" then
        local adb = Auc.Database
        local candidateKeys = { idKey, "g:" .. idKey, "gr:" .. idKey }
        if resolvedName then table.insert(candidateKeys, resolvedName) end
        if resolvedNameLow and resolvedNameLow ~= resolvedName then table.insert(candidateKeys, resolvedNameLow) end
        for _, ck in ipairs(candidateKeys) do
            if (not price) and type(adb.GetPrice) == "function" then
                local ok, p = pcall(adb.GetPrice, adb, ck)
                if ok and type(p) == "number" and p > 0 then
                    price = p
                end
            end
            if ageDays == nil and type(adb.GetPriceAge) == "function" then
                local ok, d = pcall(adb.GetPriceAge, adb, ck)
                if ok and type(d) == "number" and d >= 0 then
                    ageDays = d
                end
            end
        end
        if type(adb.db) == "table" then
            local rec = LookupRecordInAuctionatorBucket(adb.db, idNum, idKey, resolvedLink, resolvedName, resolvedNameLow)
            if type(rec) == "table" then
                inspectPriceRec(rec, adb.db)
            end
        end
    end

    -- 3. SavedVariables fallback: AUCTIONATOR_PRICE_DATABASE[realmBucket][key] filtered by hubKey
    -- Also inspect when ageDays > 0 and bestObservedDay < 0 so UTC-midnight day-boundary drift is resolved cleanly (ERR-026)
    local rawDB = _G.AUCTIONATOR_PRICE_DATABASE
    if type(rawDB) == "table" and ((not price) or (listedCount == nil) or (ageSeconds == nil and ageDays == nil) or (ageDays ~= nil and ageDays > 0 and bestObservedDay < 0)) then
        local realmRaw = SafeRealmKey()
        local realmName = SafeLowerString(realmRaw)
        local realmCompact = NormalizeRealmToken(realmRaw)
        local normRealmRaw = (type(GetNormalizedRealmName) == "function") and select(2, pcall(GetNormalizedRealmName)) or nil
        local normRealmCompact = (type(normRealmRaw) == "string") and NormalizeRealmToken(normRealmRaw) or ""
        for k, bucket in pairs(rawDB) do
            if k ~= "__dbversion" and type(bucket) == "table" and type(k) == "string" then
                local kLow = string.lower(k)
                local kCompact = NormalizeRealmToken(k)
                local realmOk = (realmName == "")
                    or (string.find(kLow, realmName, 1, true) ~= nil)
                    or (realmCompact ~= "" and string.find(kCompact, realmCompact, 1, true) ~= nil)
                    or (normRealmCompact ~= "" and string.find(kCompact, normRealmCompact, 1, true) ~= nil)
                local hubOk = (not hubKey) or MatchBucketKeyToHub(k, hubKey, isLiveHub)
                if realmOk and hubOk then
                    local rec = LookupRecordInAuctionatorBucket(bucket, idNum, idKey, resolvedLink, resolvedName, resolvedNameLow)
                    if type(rec) == "table" then
                        inspectPriceRec(rec, bucket)
                    end
                end
            end
        end
    end

    -- Derive exact ageSeconds cleanly without UTC-midnight false-stale OR old-Replicate clobbering of fresh incremental scans (ERR-026)
    local aucScanTs = isLiveHub and GetAuctionatorRealmScanTimestamp() or nil
    local hubTsNum = (isLiveHub and tonumber(hubLastScanTs) and tonumber(hubLastScanTs) > 1000000000) and tonumber(hubLastScanTs) or nil
    local realmScanTs = aucScanTs
    if hubTsNum and ((not realmScanTs) or hubTsNum > realmScanTs) then
        realmScanTs = hubTsNum
    end
    local scanIsRecent = (realmScanTs and now > 0 and (now - realmScanTs) < C.AH_SCAN_MAX_AGE_SECONDS) and true or false
    local scanDayFromTs = (realmScanTs and realmScanTs > scanDay0) and math.floor((realmScanTs - scanDay0) / 86400) or nil

    -- If item was observed on/after the scan day of a fresh (<24h) realm scan (including across UTC midnight), treat as fresh
    if scanIsRecent then
        if bestObservedDay >= 0 and ((bucketMaxDay >= 0 and bestObservedDay == bucketMaxDay) or (scanDayFromTs ~= nil and bestObservedDay >= scanDayFromTs)) then
            ageDays = 0
        elseif ageDays == 1 and curScanDay ~= nil and scanDayFromTs ~= nil and scanDayFromTs == (curScanDay - 1) then
            -- Fresh <24h scan occurred on previous UTC day before midnight; ageDays == 1 is from that exact <24h scan
            ageDays = 0
        end
    end

    if ageSeconds == nil then
        if ageDays ~= nil then
            if ageDays == 0 then
                -- CRITICAL (ERR-026): Never let an OLD (>=24h) TimeOfLastReplicateScan clobber a fresh ageDays == 0 incremental/browse scan!
                if scanIsRecent and realmScanTs and now > 0 then
                    ageSeconds = math.max(0, now - realmScanTs)
                elseif curScanDay ~= nil and now > scanDay0 then
                    local sinceDayStart = math.max(0, now - (scanDay0 + curScanDay * 86400))
                    ageSeconds = math.min(C.AH_SCAN_MAX_AGE_SECONDS - 60, sinceDayStart)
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

local function QueryAuctioneerRecordForHub(idNum, itemLink, now, hubKey, itemNameOpt, hubLastScanTs, rdbOpt)
    -- Auctioneer API reflects the live scanned hub; never cross-assign to non-owning hubs
    if hubKey and not IsHubLiveSource(hubKey, now, rdbOpt) then
        return nil, nil, nil
    end
    local AA = _G.AucAdvanced
    if type(AA) ~= "table" then
        return nil, nil, nil
    end

    -- ERR-026: Normalize Auctioneer queries across full itemLink, item:<id>, numeric id, and itemName
    local queryRefs = {}
    if type(itemLink) == "string" and itemLink ~= "" then
        table.insert(queryRefs, itemLink)
    elseif type(C.GetItemInfo) == "function" then
        local okI, iName, iLink = pcall(C.GetItemInfo, idNum)
        if okI and type(iLink) == "string" and iLink ~= "" and not C.IsSecret(iLink) then
            table.insert(queryRefs, iLink)
        end
        if (not itemNameOpt) and okI and type(iName) == "string" and iName ~= "" and not C.IsSecret(iName) then
            itemNameOpt = iName
        end
    end
    table.insert(queryRefs, "item:" .. tostring(idNum))
    table.insert(queryRefs, idNum)
    if type(itemNameOpt) == "string" and itemNameOpt ~= "" then
        table.insert(queryRefs, itemNameOpt)
    end

    local price = nil
    local listedCount = nil

    for _, queryRef in ipairs(queryRefs) do
        if price then break end
        if type(AA.API) == "table" and type(AA.API.GetMarketValue) == "function" then
            local ok, mv, seen = pcall(AA.API.GetMarketValue, queryRef)
            if ok and type(mv) == "number" and mv > 0 then
                price = math.floor(mv + 0.5)
                if type(seen) == "number" and seen >= 0 then
                    listedCount = math.floor(seen + 0.5)
                end
            end
        end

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
    end

    if not price then
        return nil, nil, nil
    end

    local scanTs = GetAuctioneerRealmScanTimestamp()
    if (not scanTs) and tonumber(hubLastScanTs) and tonumber(hubLastScanTs) > 1000000000 then
        scanTs = tonumber(hubLastScanTs)
    end
    local ageSeconds = (scanTs and now > 0) and math.max(0, now - scanTs) or nil
    return price, listedCount, ageSeconds
end

local function EvaluateSingleHubItemData(idNum, itemLink, limit, now, hubKey, rdb, itemNameOpt)
    local idKey = tostring(idNum)
    local bestFresh = nil
    local staleFound = false
    local staleSource = nil
    local staleAge = nil

    local function consider(p, listed, age, src)
        if type(p) ~= "number" or p <= 0 then return end
        if type(age) == "number" and age >= 0 and age < limit then
            if (not bestFresh) or (age < bestFresh.ageSeconds) then
                bestFresh = {
                    price = p,
                    rawPrice = p,
                    listedCount = listed,
                    ageSeconds = age,
                    isFresh = true,
                    isStale = false,
                    source = src,
                    hubKey = hubKey,
                    hubLabel = C.AH_HUB_LABELS[hubKey] or hubKey,
                    hubShort = C.AH_HUB_SHORT[hubKey] or hubKey,
                    status = "FRESH",
                }
            end
        else
            staleFound = true
            if staleSource == nil then
                staleSource = src
                staleAge = age
            end
        end
    end

    -- 1. WOWEngine per-hub persisted SavedVariables bucket (strictly isolated per hub)
    local hubBucket = (type(rdb) == "table") and rdb[hubKey] or nil
    local hubLastTs = (type(hubBucket) == "table") and tonumber(hubBucket.lastScanTs) or nil
    if type(hubBucket) == "table" and type(hubBucket.items) == "table" then
        local saved = hubBucket.items[idKey]
        if (not saved) and type(itemNameOpt) == "string" and itemNameOpt ~= "" then
            saved = hubBucket.items["name:" .. string.lower(C.Trim(itemNameOpt))]
        end
        if type(saved) == "table" and tonumber(saved.price) and tonumber(saved.price) > 0 then
            local ts = tonumber(saved.ts)
            local age = (ts and now > 0) and math.max(0, now - ts) or nil
            consider(tonumber(saved.price), tonumber(saved.listedCount), age, tostring(saved.source or "AH Scan"))
        end
    end

    -- 2. Auctionator scoped strictly to hubKey
    if C.IsAuctionatorAvailable() then
        local ap, al, aa = QueryAuctionatorRecordForHub(idNum, itemLink, now, hubKey, itemNameOpt, hubLastTs, rdb)
        consider(ap, al, aa, "Auctionator")
    end

    -- 3. Auctioneer scoped strictly to hubKey
    if C.IsAuctioneerAvailable() then
        local ep, el, ea = QueryAuctioneerRecordForHub(idNum, itemLink, now, hubKey, itemNameOpt, hubLastTs, rdb)
        consider(ep, el, ea, "Auctioneer")
    end

    if bestFresh then
        return bestFresh
    end

    -- Never return stale prices; mark STALE if old price data or old hub scan exists
    if (not staleFound) and hubLastTs and now > 0 and (now - hubLastTs) >= limit then
        staleFound = true
        staleAge = now - hubLastTs
        staleSource = hubBucket.source or "AH Scan"
    end

    return {
        price = nil,
        rawPrice = nil,
        listedCount = nil,
        ageSeconds = staleAge,
        isFresh = false,
        isStale = staleFound,
        source = staleSource,
        hubKey = hubKey,
        hubLabel = C.AH_HUB_LABELS[hubKey] or hubKey,
        hubShort = C.AH_HUB_SHORT[hubKey] or hubKey,
        status = staleFound and "STALE" or "NO_DATA",
    }
end

-- Unified hub-aware read-only Auctionator + Auctioneer + SavedVariables lookup with 24h (86400s) freshness enforcement (FU-022 / FU-039 / ERR-026)
-- hubKeyOpt: "ALL" (default), "booty_bay", "merchant", "horde", or "alliance"
function C.GetAuctionHouseItemData(itemID, itemLink, maxAgeSec, hubKeyOpt, itemNameOpt)
    local limit = tonumber(maxAgeSec) or C.AH_SCAN_MAX_AGE_SECONDS
    local hubKey = (hubKeyOpt and C.AH_HUB_LABELS[hubKeyOpt]) and hubKeyOpt or "ALL"
    local idNum = tonumber(itemID)
    if (not idNum or idNum <= 0) and type(itemLink) == "string" then
        idNum = C.ExtractItemID(itemLink)
    end
    local cleanName = (type(itemNameOpt) == "string" and itemNameOpt ~= "") and itemNameOpt or nil
    if (not cleanName) and type(itemLink) == "string" then
        cleanName = C.ExtractItemName(itemLink)
    end
    if not idNum or idNum <= 0 then
        return {
            price = nil, rawPrice = nil, listedCount = nil, ageSeconds = nil,
            isFresh = false, isStale = false, source = nil,
            hubKey = hubKey, hubLabel = C.AH_HUB_LABELS[hubKey] or "All Hubs",
            hubShort = C.AH_HUB_SHORT[hubKey] or "All Hubs", status = "NO_DATA",
        }
    end

    local now = SafeUnixNow()
    local rdb = C.EnsureAHHubDB()

    if hubKey ~= "ALL" then
        return EvaluateSingleHubItemData(idNum, itemLink, limit, now, hubKey, rdb, cleanName)
    end

    -- Evaluate all 4 hubs independently; pick freshest valid (< 24h) hub and attach per-hub breakdown
    local bestFresh = nil
    local anyStale = false
    local staleSrc, staleAge, staleHub = nil, nil, nil
    local hubBreakdown = {}

    for _, hk in ipairs(C.AH_HUB_KEYS) do
        local hd = EvaluateSingleHubItemData(idNum, itemLink, limit, now, hk, rdb, cleanName)
        hubBreakdown[hk] = hd
        if hd.isFresh and type(hd.price) == "number" and hd.price > 0 then
            if (not bestFresh) or ((hd.ageSeconds or 999999) < (bestFresh.ageSeconds or 999999)) then
                bestFresh = hd
            end
        elseif hd.isStale then
            anyStale = true
            if staleSrc == nil then
                staleSrc = hd.source
                staleAge = hd.ageSeconds
                staleHub = hk
            end
        end
    end

    if bestFresh then
        bestFresh.hubBreakdown = hubBreakdown
        return bestFresh
    end

    return {
        price = nil, rawPrice = nil, listedCount = nil, ageSeconds = staleAge,
        isFresh = false, isStale = anyStale, source = staleSrc,
        hubKey = staleHub or "ALL",
        hubLabel = (staleHub and C.AH_HUB_LABELS[staleHub]) or "All Hubs",
        hubShort = (staleHub and C.AH_HUB_SHORT[staleHub]) or "All Hubs",
        hubBreakdown = hubBreakdown,
        status = anyStale and "STALE" or "NO_DATA",
    }
end

-- Passive read-only capture of visible AH list rows & fresh Auctionator/Auctioneer prices strictly into the owning hub bucket (FU-039 / ERR-023 / ERR-026)
function C.CaptureActiveAHHubSnapshot(hubKeyOpt, targetItems)
    C.InvalidateAuctionHouseCaches(true)
    local now = SafeUnixNow()
    if now <= 0 then return 0 end
    local rdb = C.EnsureAHHubDB()

    -- Strict per-hub attribution (ERR-023): never pollute a fallback faction bucket when away from an AH
    local hubKey = nil
    if hubKeyOpt and C.AH_HUB_LABELS[hubKeyOpt] and hubKeyOpt ~= "ALL" then
        hubKey = hubKeyOpt
    elseif IsAuctionFrameCurrentlyOpen() then
        hubKey = C._lastOpenedAHHub or C.DetectCurrentAHHub()
    else
        local detHub, isExact = C.DetectCurrentAHHub()
        if isExact and detHub then
            hubKey = detHub
        elseif type(rdb._lastLiveScanHub) == "string" and C.AH_HUB_LABELS[rdb._lastLiveScanHub] then
            hubKey = rdb._lastLiveScanHub
        end
    end
    if not hubKey or not C.AH_HUB_LABELS[hubKey] or hubKey == "ALL" then
        return 0
    end

    local bucket = rdb[hubKey]
    if type(bucket) ~= "table" then return 0 end

    local captured = 0

    -- 1. Read-only snapshot of currently visible Blizzard AH list page (if AuctionFrame is open)
    if IsAuctionFrameCurrentlyOpen() and type(GetNumAuctionItems) == "function" and type(GetAuctionItemInfo) == "function" and type(GetAuctionItemLink) == "function" then
        local okN, numBatch = pcall(GetNumAuctionItems, "list")
        if okN and type(numBatch) == "number" and numBatch > 0 then
            local pageMin = {}
            local pageCounts = {}
            local pageNames = {}
            for i = 1, math.min(numBatch, 200) do
                local okI, itemName, _, count, _, _, _, _, _, _, buyoutPrice = pcall(GetAuctionItemInfo, "list", i)
                local okL, link = pcall(GetAuctionItemLink, "list", i)
                if okI and okL and type(link) == "string" and type(buyoutPrice) == "number" and buyoutPrice > 0 then
                    local iid = C.ExtractItemID(link)
                    local stack = (type(count) == "number" and count > 0) and count or 1
                    local unitBuyout = math.floor((buyoutPrice / stack) + 0.5)
                    if iid and iid > 0 and unitBuyout > 0 then
                        local prev = pageMin[iid]
                        if (not prev) or unitBuyout < prev then
                            pageMin[iid] = unitBuyout
                            pageCounts[iid] = 1
                        elseif unitBuyout == prev then
                            pageCounts[iid] = (pageCounts[iid] or 0) + 1
                        end
                        if type(itemName) == "string" and itemName ~= "" and not C.IsSecret(itemName) then
                            pageNames[iid] = itemName
                        end
                    end
                end
            end
            for iid, unitP in pairs(pageMin) do
                local rec = {
                    price = unitP,
                    listedCount = pageCounts[iid] or 1,
                    ts = now,
                    source = "AH Scan",
                }
                bucket.items[tostring(iid)] = rec
                if pageNames[iid] then
                    bucket.items["name:" .. string.lower(C.Trim(pageNames[iid]))] = rec
                end
                captured = captured + 1
            end
            if captured > 0 then
                bucket.lastScanTs = now
                bucket.source = "AH Scan"
                rdb._lastLiveScanHub = hubKey
                rdb._lastLiveScanTs = now
            end
        end
    end

    -- 2. Sync fresh (< 24h) Auctionator/Auctioneer items strictly for the owning hub into this hub's isolated bucket
    -- ERR-026 / ERR-023: Preserves true item timestamps (never artificially resets an 18h scan to 0s ago)
    local hasAuc = C.IsAuctionatorAvailable()
    local hasAeer = C.IsAuctioneerAvailable()
    if (hasAuc or hasAeer) and type(targetItems) == "table" and IsHubLiveSource(hubKey, now, rdb) then
        local synced = 0
        local maxSyncedTs = 0
        local chosenLatestSrc = nil
        local hubLastTs = tonumber(bucket.lastScanTs)
        for _, entry in ipairs(targetItems) do
            local idNum = (type(entry) == "table") and tonumber(entry.itemID or entry.matID) or tonumber(entry)
            local itemName = (type(entry) == "table") and (entry.name or entry.label) or nil
            local itemLink = (type(entry) == "table") and entry.itemLink or nil
            if idNum and idNum > 0 then
                local ap, al, aa = nil, nil, nil
                if hasAuc then
                    ap, al, aa = QueryAuctionatorRecordForHub(idNum, itemLink, now, hubKey, itemName, hubLastTs, rdb)
                end
                local ep, el, ea = nil, nil, nil
                if hasAeer then
                    ep, el, ea = QueryAuctioneerRecordForHub(idNum, itemLink, now, hubKey, itemName, hubLastTs, rdb)
                end
                local chosenP, chosenL, chosenAge, chosenSrc = nil, nil, nil, nil
                if type(ap) == "number" and ap > 0 and type(aa) == "number" and aa >= 0 and aa < C.AH_SCAN_MAX_AGE_SECONDS then
                    chosenP, chosenL, chosenAge, chosenSrc = ap, al, aa, "Auctionator"
                end
                if type(ep) == "number" and ep > 0 and type(ea) == "number" and ea >= 0 and ea < C.AH_SCAN_MAX_AGE_SECONDS then
                    if (not chosenP) or (ea < (chosenAge or 999999)) then
                        chosenP, chosenL, chosenAge, chosenSrc = ep, el, ea, "Auctioneer"
                    end
                end
                if chosenP then
                    local recTs = math.min(now, math.max(1, now - (chosenAge or 0)))
                    local savedRec = {
                        price = chosenP,
                        listedCount = chosenL,
                        ts = recTs,
                        source = chosenSrc,
                    }
                    bucket.items[tostring(idNum)] = savedRec
                    if type(itemName) == "string" and itemName ~= "" then
                        bucket.items["name:" .. string.lower(C.Trim(itemName))] = savedRec
                    end
                    if recTs > maxSyncedTs then
                        maxSyncedTs = recTs
                        chosenLatestSrc = chosenSrc
                    end
                    synced = synced + 1
                end
            end
        end
        if synced > 0 then
            local finalTs = (maxSyncedTs > 0) and maxSyncedTs or now
            if (not tonumber(bucket.lastScanTs)) or finalTs > tonumber(bucket.lastScanTs) then
                bucket.lastScanTs = finalTs
            end
            bucket.source = chosenLatestSrc or (hasAuc and "Auctionator" or "Auctioneer")
            if IsAuctionFrameCurrentlyOpen() or (not rdb._lastLiveScanHub) or (rdb._lastLiveScanHub == hubKey) then
                rdb._lastLiveScanHub = hubKey
                rdb._lastLiveScanTs = bucket.lastScanTs
            end
            captured = captured + synced
        end
    end

    return captured
end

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

-- Refresh open economy/resale matrices after a scan or capture (visual guidance only; debounced for zero hot-event overhead)
local ahNotifyPending = false
local function NotifyEconomyMatricesOfAHUpdate()
    C.InvalidateAuctionHouseCaches()
    if ahNotifyPending then return end
    ahNotifyPending = true
    local function doNotify()
        ahNotifyPending = false
        if NS and NS.ProfessionMatrices then
            local pm = NS.ProfessionMatrices
            if SafeIsFrameShown(pm.boeResaleFrame) and type(pm.RefreshBoEResaleMatrix) == "function" then
                pcall(pm.RefreshBoEResaleMatrix, pm)
            end
            if SafeIsFrameShown(pm.matsProfitFrame) and type(pm.RefreshMatsProfitMatrix) == "function" then
                pcall(pm.RefreshMatsProfitMatrix, pm)
            end
        end
        if NS and NS.BankSorter then
            local bs = NS.BankSorter
            if SafeIsFrameShown(bs.ledgerFrame) and bs.ledgerView == "profit" and type(bs.RefreshGoldLedgerWindow) == "function" then
                pcall(bs.RefreshGoldLedgerWindow, bs)
            end
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.25, doNotify)
    else
        doNotify()
    end
end

local function CollectTrackedAHItems()
    if NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.GetAllTrackedEconomyItems) == "function" then
        local okI, list = pcall(NS.ProfessionMatrices.GetAllTrackedEconomyItems, NS.ProfessionMatrices)
        if okI and type(list) == "table" then return list end
    end
    if NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.GetBoEResaleItemIDs) == "function" then
        local okI, list = pcall(NS.ProfessionMatrices.GetBoEResaleItemIDs, NS.ProfessionMatrices)
        if okI and type(list) == "table" then return list end
    end
    return nil
end

-- Passive read-only AH hub capture listener (never automates any AH action; records visible scans per hub)
local ahHubEvFrame = CreateFrame("Frame")
pcall(ahHubEvFrame.RegisterEvent, ahHubEvFrame, "PLAYER_LOGIN")
pcall(ahHubEvFrame.RegisterEvent, ahHubEvFrame, "ADDON_LOADED")
pcall(ahHubEvFrame.RegisterEvent, ahHubEvFrame, "AUCTION_HOUSE_SHOW")
pcall(ahHubEvFrame.RegisterEvent, ahHubEvFrame, "AUCTION_HOUSE_CLOSED")
pcall(ahHubEvFrame.RegisterEvent, ahHubEvFrame, "AUCTION_ITEM_LIST_UPDATE")
local lastPassiveAHCapture = 0
local aucBusRegistered = false
local aucPostScanPending = false

local function TryHookAuctionatorScanBus()
    if aucBusRegistered then return end
    local Auc = _G.Auctionator
    if type(Auc) == "table" and type(Auc.EventBus) == "table" and type(Auc.EventBus.Register) == "function" then
        local evList = {}
        local seenEv = {}
        local function pushEv(ev)
            if ev ~= nil and not seenEv[ev] then
                seenEv[ev] = true
                table.insert(evList, ev)
            end
        end
        if type(Auc.FullScan) == "table" and type(Auc.FullScan.Events) == "table" then
            pushEv(Auc.FullScan.Events.ScanComplete)
            pushEv(Auc.FullScan.Events.ScanEnd)
        end
        if type(Auc.IncrementalScan) == "table" and type(Auc.IncrementalScan.Events) == "table" then
            pushEv(Auc.IncrementalScan.Events.ScanComplete)
            pushEv(Auc.IncrementalScan.Events.PricesProcessed)
        end
        if type(Auc.Shopping) == "table" and type(Auc.Shopping.Events) == "table" then
            pushEv(Auc.Shopping.Events.SearchComplete)
            pushEv(Auc.Shopping.Events.ListSearchEnded)
        end
        if type(Auc.Database) == "table" and type(Auc.Database.Events) == "table" then
            pushEv(Auc.Database.Events.Update)
        end
        if #evList > 0 then
            local listener = {
                ReceiveEvent = function()
                    local hubKey = C._lastOpenedAHHub or C.DetectCurrentAHHub()
                    local rdb = C.EnsureAHHubDB()
                    local nowTs = SafeUnixNow()
                    if hubKey and C.AH_HUB_LABELS[hubKey] and hubKey ~= "ALL" and nowTs > 0 then
                        rdb._lastLiveScanHub = hubKey
                        rdb._lastLiveScanTs = nowTs
                    end
                    C.InvalidateAuctionHouseCaches(true)
                    if not aucPostScanPending then
                        aucPostScanPending = true
                        local function finishScanSync()
                            aucPostScanPending = false
                            pcall(C.CaptureActiveAHHubSnapshot, hubKey, CollectTrackedAHItems())
                            pcall(NotifyEconomyMatricesOfAHUpdate)
                        end
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0.35, finishScanSync)
                        else
                            finishScanSync()
                        end
                    end
                end,
            }
            local okReg = pcall(Auc.EventBus.Register, Auc.EventBus, listener, evList)
            if okReg then
                aucBusRegistered = true
            end
        end
    end
end

ahHubEvFrame:SetScript("OnEvent", function(_, event, arg1)
    local now = SafeUnixNow()
    if event == "PLAYER_LOGIN" or (event == "ADDON_LOADED" and (arg1 == "Auctionator" or arg1 == "WOWEngine")) then
        TryHookAuctionatorScanBus()
        return
    end
    TryHookAuctionatorScanBus()
    if event == "AUCTION_HOUSE_SHOW" then
        local hubKey = C.DetectCurrentAHHub()
        C._lastOpenedAHHub = hubKey
        local rdb = C.EnsureAHHubDB()
        if hubKey and C.AH_HUB_LABELS[hubKey] and hubKey ~= "ALL" and now > 0 then
            rdb._lastLiveScanHub = hubKey
            rdb._lastLiveScanTs = now
        end
        pcall(C.CaptureActiveAHHubSnapshot, hubKey, nil)
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        -- Skip mid-full-scan bulk dumps (>500 items on list) to guarantee zero hot-event overhead;
        -- Auctionator ScanComplete & AUCTION_HOUSE_CLOSED perform the clean post-scan snapshot capture.
        local isBulkDump = false
        if type(GetNumAuctionItems) == "function" then
            local okN, numBatch = pcall(GetNumAuctionItems, "list")
            if okN and type(numBatch) == "number" and numBatch > 500 then
                isBulkDump = true
            end
        end
        if (not isBulkDump) and (now - lastPassiveAHCapture) >= 2 then
            lastPassiveAHCapture = now
            local hubKey = C._lastOpenedAHHub or C.DetectCurrentAHHub()
            pcall(C.CaptureActiveAHHubSnapshot, hubKey, nil)
            pcall(NotifyEconomyMatricesOfAHUpdate)
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        local hubKey = C._lastOpenedAHHub or C.DetectCurrentAHHub()
        pcall(C.CaptureActiveAHHubSnapshot, hubKey, CollectTrackedAHItems())
        pcall(NotifyEconomyMatricesOfAHUpdate)
    end
end)

-- Pure-Lua AH diagnostic helper (/he ahdebug) for ERR-023 & ERR-026 live verification (zero /run or /script)
function C.RunAHDebug()
    C.InvalidateAuctionHouseCaches(true)
    local now = SafeUnixNow()
    local rdb, realm = C.EnsureAHHubDB()
    local detHub, isExact = C.DetectCurrentAHHub()
    local aucTs = GetAuctionatorRealmScanTimestamp()
    local aeerTs = GetAuctioneerRealmScanTimestamp()
    local out = function(msg)
        if NS and type(NS.Print) == "function" then NS:Print(msg) else DEFAULT_CHAT_FRAME:AddMessage(msg) end
    end
    out("=== WOWEngine AH Diagnostic (ERR-023 / ERR-026) ===")
    out(string.format("Realm: |cffffd100%s|r | DetectHub: |cff00aeff%s|r (exact=%s) | AHOpen: %s | LastLiveHub: |cff00ff88%s|r",
        tostring(realm), tostring(detHub), tostring(isExact), tostring(IsAuctionFrameCurrentlyOpen()), tostring(rdb._lastLiveScanHub or "nil")))
    out(string.format("Auctionator: %s (busHooked=%s, scanAge=%s) | Auctioneer: %s (scanAge=%s)",
        tostring(C.IsAuctionatorAvailable()), tostring(aucBusRegistered),
        aucTs and (tostring(math.max(0, now - aucTs)) .. "s") or "nil",
        tostring(C.IsAuctioneerAvailable()),
        aeerTs and (tostring(math.max(0, now - aeerTs)) .. "s") or "nil"))
    for _, hk in ipairs(C.AH_HUB_KEYS) do
        local b = rdb[hk]
        local cnt = 0
        if type(b) == "table" and type(b.items) == "table" then
            for ik in pairs(b.items) do
                if tonumber(ik) then cnt = cnt + 1 end
            end
        end
        local bAge = (type(b) == "table" and tonumber(b.lastScanTs) and now > 0) and (tostring(math.max(0, now - tonumber(b.lastScanTs))) .. "s") or "none"
        out(string.format("  Hub %-10s: liveOwner=%s | items=%d | lastScanAge=%s | src=%s",
            hk, tostring(IsHubLiveSource(hk, now, rdb)), cnt, bAge, tostring(type(b) == "table" and b.source or "-")))
    end
    local rawDB = _G.AUCTIONATOR_PRICE_DATABASE
    if type(rawDB) == "table" then
        local keys = {}
        for k, v in pairs(rawDB) do
            if k ~= "__dbversion" and type(v) == "table" then
                table.insert(keys, tostring(k))
            end
        end
        out("AUCTIONATOR_PRICE_DATABASE buckets: " .. ((#keys > 0) and table.concat(keys, ", ") or "(none)"))
    end
    local samples = {
        { id = 4306,  name = "Silk Cloth" },
        { id = 2592,  name = "Wool Cloth" },
        { id = 16072, name = "Expert Cookbook" },
        { id = 16084, name = "Expert First Aid - Under Wraps" },
    }
    for _, s in ipairs(samples) do
        local d = C.GetAuctionHouseItemData(s.id, nil, C.AH_SCAN_MAX_AGE_SECONDS, "ALL", s.name)
        out(string.format("  Sample %s (%d): status=%s | price=%s | age=%ss | hub=%s | src=%s",
            s.name, s.id, tostring(d.status), tostring(d.price or "nil"),
            tostring(d.ageSeconds or "nil"), tostring(d.hubKey or "-"), tostring(d.source or "-")))
    end
end

-- Read-only local Auctionator/Auctioneer price lookup (backwards-compatible wrapper for FU-019 / FU-022 / FU-039 / ERR-026)
-- Returns: (priceCopper or nil, listedCount or nil, hasFreshScan boolean, ageSeconds or nil, isStale boolean, source or nil, hubKey or nil)
function C.GetAuctionatorItemPrice(itemID, itemLink, maxAgeSec, hubKeyOpt, itemNameOpt)
    local d = C.GetAuctionHouseItemData(itemID, itemLink, maxAgeSec, hubKeyOpt, itemNameOpt)
    if type(d) == "table" and d.isFresh and type(d.price) == "number" and d.price > 0 then
        return d.price, d.listedCount, true, d.ageSeconds, false, d.source, d.hubKey
    end
    return nil, nil, false,
        (type(d) == "table" and d.ageSeconds or nil),
        (type(d) == "table" and d.isStale or false),
        (type(d) == "table" and d.source or nil),
        (type(d) == "table" and d.hubKey or nil)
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
                if bagID <= 4 then
                    totalAll = totalAll + slots
                    if bType ~= "quiver" then
                        totalRegular = totalRegular + slots
                    end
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
                    local hasExplicitPrimarySlots = false
                    if DS.GetProfession1 then
                        local okP1, rank1, _, name1 = pcall(DS.GetProfession1, DS, charKey)
                        if okP1 then
                            hasExplicitPrimarySlots = true
                            if name1 and type(name1) == "string" and name1 ~= "" then
                                local canon1 = MatchCanonicalProf(name1, KNOWN_PRIMARY_PROFS) or name1
                                profs[canon1] = math.max(tonumber(profs[canon1]) or 0, tonumber(rank1) or 1)
                            end
                        end
                    end
                    if DS.GetProfession2 then
                        local okP2, rank2, _, name2 = pcall(DS.GetProfession2, DS, charKey)
                        if okP2 then
                            hasExplicitPrimarySlots = true
                            if name2 and type(name2) == "string" and name2 ~= "" then
                                local canon2 = MatchCanonicalProf(name2, KNOWN_PRIMARY_PROFS) or name2
                                profs[canon2] = math.max(tonumber(profs[canon2]) or 0, tonumber(rank2) or 1)
                            end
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
                    -- ERR-105: Only use DS.GetProfessions (DataStore_Crafts historical tables) as a primary-prof fallback
                    -- when DS.GetProfession1/GetProfession2 were unavailable, so dropped professions never resurrect!
                    if DS.GetProfessions then
                        local okP, pTbl = pcall(DS.GetProfessions, DS, charKey)
                        if okP and type(pTbl) == "table" then
                            for pName, pData in pairs(pTbl) do
                                if type(pName) == "string" and pName ~= "" then
                                    local r = (type(pData) == "table" and (pData.Rank or pData.rank)) or tonumber(pData) or 1
                                    local subCanon = MatchCanonicalProf(pName, KNOWN_SUB_PROFS)
                                    if subCanon then
                                        if not hasExplicitPrimarySlots or subProfs[subCanon] then
                                            subProfs[subCanon] = math.max(tonumber(subProfs[subCanon]) or 0, tonumber(r) or 1)
                                        end
                                    elseif not hasExplicitPrimarySlots and (next(profs) == nil or not profs[pName]) then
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

-- ERR-058: Classify both legacy string difficulty ("optimal"/"medium"/"easy"/"trivial") and
-- WoW: Forever 1.60.1 / C_TradeSkillUI Enum.TradeskillRelativeDifficulty integers (Optimal=0, Medium=1, Easy=2, Trivial=3).
-- Returns: (isYellowOrOrange: bool|nil, isGreen: bool)
local function ClassifyTradeSkillDifficulty(rawDiff, fallbackDiff)
    local raw = (rawDiff ~= nil) and rawDiff or fallbackDiff
    if raw == nil then return nil, false end
    if type(raw) == "number" then
        local e = Enum and Enum.TradeskillRelativeDifficulty
        local optVal  = (e and tonumber(e.Optimal)) or 0
        local medVal  = (e and tonumber(e.Medium))  or 1
        local easyVal = (e and tonumber(e.Easy))    or 2
        local trivVal = (e and tonumber(e.Trivial)) or 3
        if raw == optVal or raw == medVal then return true, false end
        if raw == easyVal then return false, true end
        if raw == trivVal then return false, false end
        return nil, false
    end
    local d = string.lower(C.Trim(tostring(raw)))
    if d == "optimal" or d == "orange" or d == "medium" or d == "yellow" then
        return true, false
    end
    if d == "easy" or d == "green" then
        return false, true
    end
    if d == "trivial" or d == "grey" or d == "gray" then
        return false, false
    end
    local asNum = tonumber(d)
    if asNum ~= nil then
        return ClassifyTradeSkillDifficulty(asNum, nil)
    end
    return nil, false
end

local function IsDifficultyYellowOrOrange(rawDiff)
    local isYO = ClassifyTradeSkillDifficulty(rawDiff, nil)
    return isYO
end

local function LookupMastercraftFavSet(MC, db, charKey)
    local favs = {}
    local function ingestFav(tbl)
        if type(tbl) ~= "table" then return end
        for k, v in pairs(tbl) do
            if v == true or type(v) == "number" or type(v) == "string" then
                if type(k) == "number" then favs[k] = true end
                if type(k) == "string" then favs[string.lower(C.Trim(k))] = true end
                if type(v) == "number" then favs[v] = true end
                if type(v) == "string" then favs[string.lower(C.Trim(v))] = true end
            end
        end
    end
    if type(MC) == "table" then
        ingestFav(MC.favorites or MC.favourites or MC.pinnedRecipes or MC.starredRecipes)
    end
    if type(db) == "table" then
        ingestFav(db.favorites or db.favourites or db.pinnedRecipes or db.starredRecipes)
        if type(db.char) == "table" and charKey then
            for ck, cdata in pairs(db.char) do
                if type(ck) == "string" and C.CanonicalCharKey(ck) == charKey and type(cdata) == "table" then
                    ingestFav(cdata.favorites or cdata.favourites or cdata.pinnedRecipes or cdata.starredRecipes)
                end
            end
        end
    end
    return favs
end

local function CollectMastercraftRecipes(charName)
    local recipes = {}
    local MC = _G.Mastercraft or _G.MasterCraft or _G.MastercraftForever
    local db = _G.MastercraftDB or _G.MasterCraftDB or _G.MastercraftForeverDB
    local charKey = charName and C.CanonicalCharKey(charName) or nil
    local favSet = LookupMastercraftFavSet(MC, db, charKey)

    local function ingestRecipeTable(tbl)
        if type(tbl) ~= "table" then return end
        for k, entry in pairs(tbl) do
            if type(entry) == "table" then
                local profit = tonumber(entry.profit or entry.expectedProfit or entry.netProfit or entry.profitCopper)
                if profit ~= nil or entry.reagents or entry.materials or entry.ingredients or entry.difficulty or entry.color or entry.skillType then
                    local rName = entry.name or entry.recipeName or tostring(k)
                    local rNameLow = (type(rName) == "string") and string.lower(C.Trim(rName)) or nil
                    local rSpellID = tonumber(entry.spellID or entry.recipeID or (type(k) == "number" and k or nil))
                    local isFav = (entry.favorite == true or entry.isFavorite == true or entry.starred == true or entry.pinned == true)
                        or (rSpellID and favSet[rSpellID] == true)
                        or (rNameLow and favSet[rNameLow] == true)
                        or false
                    table.insert(recipes, {
                        name = rName,
                        spellID = rSpellID,
                        prof = entry.prof or entry.profession or entry.tradeSkill,
                        profit = profit or 0,
                        difficulty = entry.difficulty or entry.color or entry.skillType,
                        isFavorite = isFav,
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
    local MC = _G.Mastercraft or _G.MasterCraft or _G.MastercraftForever
    local db = _G.MastercraftDB or _G.MasterCraftDB or _G.MastercraftForeverDB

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

-- FU-058 / FU-059 / FU-060: Detailed Mastercraft reagent recipe state
-- Returns table { hasAny = bool, hasYellowOrOrange = bool|nil, isFavorite = bool, recipeName = str|nil } or nil
function C.GetMastercraftReagentRecipeState(itemID, charName, profNameOpt)
    local numID = tonumber(itemID)
    if not numID then return nil end
    local recipes = CollectMastercraftRecipes(charName)
    if #recipes == 0 then return nil end

    local wantProf = profNameOpt and string.lower(C.Trim(tostring(profNameOpt))) or nil
    local sawAny = false
    local hasYO = false
    local sawDiff = false
    local isFav = false
    local bestName = nil

    for _, r in ipairs(recipes) do
        local profMatch = true
        if wantProf and type(r.prof) == "string" and r.prof ~= "" then
            local rp = string.lower(C.Trim(r.prof))
            if rp ~= wantProf and not string.find(rp, wantProf, 1, true) then
                profMatch = false
            end
        end
        if profMatch and RecipeUsesReagent(r, numID) then
            sawAny = true
            bestName = bestName or r.name
            if r.isFavorite then
                isFav = true
                bestName = r.name or bestName
            end
            local yo = IsDifficultyYellowOrOrange(r.difficulty)
            if yo ~= nil then
                sawDiff = true
                if yo == true then
                    hasYO = true
                    bestName = r.name or bestName
                end
            end
        end
    end

    if not sawAny then return nil end
    return {
        hasAny = true,
        hasYellowOrOrange = sawDiff and hasYO or nil,
        isFavorite = isFav,
        recipeName = bestName,
        source = "Mastercraft",
    }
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

-- FU-059 / FU-060: Read-only TradeSkill reagent yellow/orange & favorite scanner (cached per character + profession)
local function CanonicalTradeSkillProfName(rawProf)
    if type(rawProf) ~= "string" or rawProf == "" then return nil end
    local low = string.lower(C.Trim(rawProf))
    if string.find(low, "cooking", 1, true) then return "Cooking" end
    if string.find(low, "tailoring", 1, true) then return "Tailoring" end
    if string.find(low, "leatherworking", 1, true) then return "Leatherworking" end
    if string.find(low, "blacksmithing", 1, true) then return "Blacksmithing" end
    if string.find(low, "engineering", 1, true) then return "Engineering" end
    if string.find(low, "alchemy", 1, true) then return "Alchemy" end
    if string.find(low, "enchanting", 1, true) then return "Enchanting" end
    if string.find(low, "first aid", 1, true) then return "First Aid" end
    if string.find(low, "mining", 1, true) or string.find(low, "smelting", 1, true) then return "Mining" end
    return C.Trim(rawProf)
end

function C.ScanCurrentTradeSkillReagents()
    if not (NS and type(NS.GetTradeSkillReagentStateDB) == "function") then return false end
    local playerName = C.GetPlayerName and C.GetPlayerName() or nil
    local cKey = playerName and C.CanonicalCharKey(playerName) or nil
    if not cKey then return false end

    local profName = nil
    local scannedCount = 0
    local sawDifficultyCount = 0
    local byItemID = {}
    local byName = {}

    local function recordReagent(itemID, itemName, isYO, isGreen, isFav, recipeName)
        local numID = tonumber(itemID)
        local cleanName = (itemName and C.ExtractItemName and C.ExtractItemName(itemName)) or itemName
        local nLow = (type(cleanName) == "string" and cleanName ~= "") and string.lower(C.Trim(cleanName)) or nil
        if numID then
            local rec = byItemID[numID] or { hasYellowOrOrange = false, hasGreen = false, isFavorite = false }
            if isYO then rec.hasYellowOrOrange = true; rec.recipeName = rec.recipeName or recipeName end
            if isGreen then rec.hasGreen = true end
            if isFav then rec.isFavorite = true; rec.favRecipeName = rec.favRecipeName or recipeName end
            byItemID[numID] = rec
        end
        if nLow then
            local rec = byName[nLow] or { hasYellowOrOrange = false, hasGreen = false, isFavorite = false }
            if isYO then rec.hasYellowOrOrange = true; rec.recipeName = rec.recipeName or recipeName end
            if isGreen then rec.hasGreen = true end
            if isFav then rec.isFavorite = true; rec.favRecipeName = rec.favRecipeName or recipeName end
            byName[nLow] = rec
        end
    end

    if type(GetTradeSkillLine) == "function" and type(GetNumTradeSkills) == "function" and type(GetTradeSkillInfo) == "function" then
        local okL, lineName = pcall(GetTradeSkillLine)
        if okL and type(lineName) == "string" and lineName ~= "" and lineName ~= "UNKNOWN" then
            profName = CanonicalTradeSkillProfName(lineName)
            local okN, numSkills = pcall(GetNumTradeSkills)
            numSkills = (okN and tonumber(numSkills)) or 0
            for i = 1, numSkills do
                local okI, skillName, skillType = pcall(GetTradeSkillInfo, i)
                if okI and type(skillName) == "string" and skillName ~= "" and skillType ~= "header" and skillType ~= "subheader" then
                    scannedCount = scannedCount + 1
                    local isYO, isGreen = ClassifyTradeSkillDifficulty(skillType, nil)
                    if isYO ~= nil then
                        sawDifficultyCount = sawDifficultyCount + 1
                    end
                    local isFav = false
                    if type(GetTradeSkillNumReagents) == "function" then
                        local okR, numReag = pcall(GetTradeSkillNumReagents, i)
                        numReag = (okR and tonumber(numReag)) or 0
                        for rIdx = 1, numReag do
                            local rLink = (type(GetTradeSkillReagentItemLink) == "function") and select(2, pcall(GetTradeSkillReagentItemLink, i, rIdx)) or nil
                            local rName = (type(GetTradeSkillReagentInfo) == "function") and select(2, pcall(GetTradeSkillReagentInfo, i, rIdx)) or nil
                            local rID = rLink and C.ExtractItemID(rLink) or nil
                            if rID or rName then
                                recordReagent(rID, rName, isYO, isGreen, isFav, skillName)
                            end
                        end
                    end
                end
            end
        end
    end

    if scannedCount == 0 and type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.GetAllRecipeIDs) == "function" then
        local okP, baseInfo = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if okP and type(baseInfo) == "table" and type(baseInfo.professionName) == "string" then
            profName = CanonicalTradeSkillProfName(baseInfo.professionName)
        end
        local okIDs, recipeIDs = pcall(C_TradeSkillUI.GetAllRecipeIDs)
        if okIDs and type(recipeIDs) == "table" then
            for _, rID in ipairs(recipeIDs) do
                local okRI, rInfo = pcall(C_TradeSkillUI.GetRecipeInfo, rID)
                if okRI and type(rInfo) == "table" and rInfo.learned then
                    scannedCount = scannedCount + 1
                    local isYO, isGreen = ClassifyTradeSkillDifficulty(rInfo.relativeDifficulty, rInfo.difficulty)
                    if isYO ~= nil then
                        sawDifficultyCount = sawDifficultyCount + 1
                    end
                    local isFav = (rInfo.favorite == true)
                    if not isFav and type(C_TradeSkillUI.IsRecipeFavorite) == "function" then
                        local okF, fav = pcall(C_TradeSkillUI.IsRecipeFavorite, rID)
                        if okF and fav == true then isFav = true end
                    end
                    if type(C_TradeSkillUI.GetRecipeSchematic) == "function" then
                        local okS, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, rID, false)
                        if okS and type(schem) == "table" and type(schem.reagentSlotSchematics) == "table" then
                            for _, slot in ipairs(schem.reagentSlotSchematics) do
                                if type(slot) == "table" and type(slot.reagents) == "table" then
                                    for _, rg in ipairs(slot.reagents) do
                                        if type(rg) == "table" and rg.itemID then
                                            local rName = C.GetItemInfo(rg.itemID)
                                            recordReagent(rg.itemID, rName, isYO, isGreen, isFav, rInfo.name)
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if not profName or scannedCount == 0 or sawDifficultyCount == 0 then
        return false
    end

    local db = NS:GetTradeSkillReagentStateDB()
    db[cKey] = type(db[cKey]) == "table" and db[cKey] or {}
    db[cKey][profName] = {
        schemaRev = 2,
        hasValidDifficulty = true,
        prof = profName,
        byItemID = byItemID,
        byName = byName,
        scannedCount = scannedCount,
        sawDifficultyCount = sawDifficultyCount,
        updatedAt = time(),
    }
    return true
end

-- Unified per-character yellow/orange & favorite recipe query for a material (FU-059 / FU-060)
-- Returns: { hasYellowOrOrange = bool|nil, isFavorite = bool, hasCachedProfScan = bool, recipeName = str|nil, source = str|nil }
function C.GetCharacterReagentRecipeState(charName, itemID, itemName, profNameOpt)
    local out = {
        hasYellowOrOrange = nil,
        isFavorite = false,
        hasCachedProfScan = false,
        recipeName = nil,
        source = nil,
    }
    if not charName then return out end
    local cKey = C.CanonicalCharKey(charName)
    local numID = tonumber(itemID)
    local cleanName = (itemName and C.ExtractItemName and C.ExtractItemName(itemName)) or itemName
    local nLow = (type(cleanName) == "string" and cleanName ~= "") and string.lower(C.Trim(cleanName)) or nil

    -- 1. User's explicit WOWEngine favorited recipes/materials for this character
    if cKey and NS and type(NS.GetFavoriteRecipesDB) == "function" then
        local favDB = NS:GetFavoriteRecipesDB()
        local charFavs = type(favDB) == "table" and favDB[cKey] or nil
        if type(charFavs) == "table" then
            for _, entry in ipairs(charFavs) do
                if type(entry) == "table" then
                    local matched = (numID and entry.itemID and tonumber(entry.itemID) == numID)
                        or (nLow and type(entry.keyword) == "string" and entry.keyword ~= "" and string.find(nLow, string.lower(entry.keyword), 1, true))
                    if matched then
                        out.isFavorite = true
                        out.recipeName = entry.keyword or cleanName
                        out.source = "Favorite"
                        break
                    end
                end
            end
        end
    end

    -- 2. Cached live TradeSkill scan for this character + profession
    if cKey and NS and type(NS.GetTradeSkillReagentStateDB) == "function" then
        local tsDB = NS:GetTradeSkillReagentStateDB()
        local charTS = type(tsDB) == "table" and tsDB[cKey] or nil
        if type(charTS) == "table" then
            local checkProfs = {}
            if profNameOpt and type(charTS[profNameOpt]) == "table" then
                table.insert(checkProfs, charTS[profNameOpt])
            elseif not profNameOpt then
                for _, pData in pairs(charTS) do
                    if type(pData) == "table" then table.insert(checkProfs, pData) end
                end
            end
            for _, pData in ipairs(checkProfs) do
                -- ERR-058 auto-heal: ignore pre-v1.60.33 schemaRev < 2 caches where C_TradeSkillUI
                -- integer relativeDifficulty (0/1/2/3) was misread as string -> all-false hasYellowOrOrange.
                if (tonumber(pData.schemaRev) or 0) >= 2 and pData.hasValidDifficulty ~= false then
                    out.hasCachedProfScan = true
                    local rec = (numID and type(pData.byItemID) == "table" and pData.byItemID[numID])
                        or (nLow and type(pData.byName) == "table" and pData.byName[nLow])
                        or nil
                    if type(rec) == "table" then
                        if rec.isFavorite then
                            out.isFavorite = true
                            out.recipeName = out.recipeName or rec.favRecipeName
                        end
                        if rec.hasYellowOrOrange then
                            out.hasYellowOrOrange = true
                            out.recipeName = out.recipeName or rec.recipeName
                            out.source = out.source or "TradeSkill"
                        elseif out.hasYellowOrOrange == nil then
                            out.hasYellowOrOrange = false
                            out.source = out.source or "TradeSkill"
                        end
                    elseif out.hasYellowOrOrange == nil then
                        -- We have a valid schemaRev=2 scan of this profession and no recipe uses this reagent (or all passed)
                        out.hasYellowOrOrange = false
                        out.source = out.source or "TradeSkill"
                    end
                end
            end
        end
    end

    -- 3. Mastercraft synergy (yellow/orange difficulty & favorites)
    if numID then
        local mcState = C.GetMastercraftReagentRecipeState(numID, charName, profNameOpt)
        if type(mcState) == "table" then
            if mcState.isFavorite then
                out.isFavorite = true
                out.recipeName = out.recipeName or mcState.recipeName
                out.source = out.source or "Mastercraft"
            end
            if mcState.hasYellowOrOrange == true then
                out.hasYellowOrOrange = true
                out.recipeName = out.recipeName or mcState.recipeName
                out.source = "Mastercraft"
            elseif mcState.hasYellowOrOrange == false and out.hasYellowOrOrange == nil then
                out.hasYellowOrOrange = false
                out.source = "Mastercraft"
            end
        end
    end

    return out
end

local tsReagentScanFrame = CreateFrame("Frame")
local tsScanPending = false
pcall(tsReagentScanFrame.RegisterEvent, tsReagentScanFrame, "TRADE_SKILL_SHOW")
pcall(tsReagentScanFrame.RegisterEvent, tsReagentScanFrame, "TRADE_SKILL_UPDATE")
pcall(tsReagentScanFrame.RegisterEvent, tsReagentScanFrame, "CRAFT_SHOW")
tsReagentScanFrame:SetScript("OnEvent", function()
    if tsScanPending then return end
    tsScanPending = true
    local function doScan()
        tsScanPending = false
        pcall(C.ScanCurrentTradeSkillReagents)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.25, doScan)
    else
        doScan()
    end
end)


-- Bounded memoization caches for ExtractItemName & ExtractItemID (FU-068)
local extractNameCache = {}
local extractNameCacheSize = 0
local extractIDCache = {}
local extractIDCacheSize = 0
local EXTRACT_CACHE_MAX = 2000

-- Extract clean plain item name from a WoW hyperlink, bracketed text, or plain string
function C.ExtractItemName(raw)
    if not raw or C.IsSecret(raw) then return nil end
    if type(raw) == "string" then
        local hit = extractNameCache[raw]
        if hit ~= nil then
            return hit ~= false and hit or nil
        end
    end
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
    local res = (s ~= "") and s or nil
    if type(raw) == "string" then
        if extractNameCacheSize >= EXTRACT_CACHE_MAX then
            extractNameCache = {}
            extractNameCacheSize = 0
        end
        extractNameCache[raw] = res or false
        extractNameCacheSize = extractNameCacheSize + 1
    end
    return res
end

function C.ExtractItemID(link)
    if not link or C.IsSecret(link) then return nil end
    if type(link) == "string" then
        local hit = extractIDCache[link]
        if hit ~= nil then
            return hit ~= false and hit or nil
        end
        local id = tonumber(string.match(link, "item:(%d+)"))
        if extractIDCacheSize >= EXTRACT_CACHE_MAX then
            extractIDCache = {}
            extractIDCacheSize = 0
        end
        extractIDCache[link] = id or false
        extractIDCacheSize = extractIDCacheSize + 1
        return id
    end
    return tonumber(string.match(tostring(link), "item:(%d+)"))
end

-- FU-042: Safely resolve a clean display item name from an item link, itemID, or raw text (nil-safe + pcall)
function C.ResolveCleanItemName(itemLink, itemID)
    local clean = nil
    if itemLink ~= nil and not C.IsSecret(itemLink) then
        local okE, extracted = pcall(C.ExtractItemName, itemLink)
        if okE and type(extracted) == "string" and extracted ~= "" then
            clean = extracted
        end
    end
    if not clean then
        local queryRef = tonumber(itemID)
        if (not queryRef or queryRef <= 0) and itemLink ~= nil and not C.IsSecret(itemLink) then
            queryRef = C.ExtractItemID(itemLink) or itemLink
        end
        if queryRef ~= nil and type(C.GetItemInfo) == "function" then
            local okI, infoName = pcall(C.GetItemInfo, queryRef)
            if okI and type(infoName) == "string" and infoName ~= "" and not C.IsSecret(infoName) then
                local okC, trimmed = pcall(C.ExtractItemName, infoName)
                if okC and type(trimmed) == "string" and trimmed ~= "" then
                    clean = trimmed
                else
                    clean = C.Trim(infoName)
                end
            end
        end
    end
    if type(clean) == "string" and clean ~= "" then
        return clean
    end
    return nil
end

-- FU-042: Shared Shift+Left-Click (while focused) & Drag-and-Drop item-to-search-box attachment
-- Strictly visual guidance & manual actions only; zero protected hooks; leaves normal Shift+Click untouched outside active WOWEngine search boxes.
local _matrixSearchBoxes = {}
local _matrixSearchHooksInstalled = false
local _lastFocusedSearchBox = nil
local _lastSearchFocusLostAt = 0
local _lastAppliedSearchLink = nil
local _lastAppliedSearchAt = 0

local function ApplyItemNameToSearchBox(eb, cleanName)
    if type(eb) ~= "table" or type(cleanName) ~= "string" or cleanName == "" then return false end
    local prevText = ""
    if eb.GetText then
        local okG, cur = pcall(eb.GetText, eb)
        if okG and type(cur) == "string" then prevText = cur end
    end
    local hasOnTextChanged = (eb.GetScript and eb:GetScript("OnTextChanged") ~= nil) and true or false
    if eb.SetText then
        pcall(eb.SetText, eb, cleanName)
    end
    if eb.SetCursorPosition then
        pcall(eb.SetCursorPosition, eb, #cleanName)
    end
    if eb.HighlightText then
        pcall(eb.HighlightText, eb, 0, 0)
    end
    local cb = eb._wowEngineSearchOnApply
    if type(cb) == "function" and (not hasOnTextChanged or prevText == cleanName) then
        pcall(cb, eb, cleanName)
    end
    return true
end

local function FindActiveMatrixSearchBox()
    local now = (type(GetTime) == "function" and GetTime()) or 0
    for _, eb in ipairs(_matrixSearchBoxes) do
        if type(eb) == "table" and eb.IsVisible and eb.HasFocus then
            local okV, vis = pcall(eb.IsVisible, eb)
            local okF, foc = pcall(eb.HasFocus, eb)
            if okV and vis and okF and foc then
                return eb
            end
        end
    end
    -- Short grace window (0.20s) for WoW frames where Shift+Left-Click on an item slot blurs the EditBox first
    if type(_lastFocusedSearchBox) == "table" and _lastFocusedSearchBox.IsVisible and (now - _lastSearchFocusLostAt) <= 0.20 then
        local otherFocus = (type(GetCurrentKeyBoardFocus) == "function") and GetCurrentKeyBoardFocus() or nil
        if not otherFocus or otherFocus == _lastFocusedSearchBox then
            local okV, vis = pcall(_lastFocusedSearchBox.IsVisible, _lastFocusedSearchBox)
            if okV and vis then
                return _lastFocusedSearchBox
            end
        end
    end
    return nil
end

local function HandleMatrixSearchShiftClick(rawLink)
    if rawLink == nil or C.IsSecret(rawLink) then return end
    -- Never interfere when the player is actively typing in a WoW chat edit box
    if type(ChatEdit_GetActiveWindow) == "function" then
        local okW, activeChat = pcall(ChatEdit_GetActiveWindow)
        if okW and activeChat then return end
    end
    -- Strictly require Shift key (leaves Ctrl+Click DressUp / Alt+Click / plain clicks completely untouched)
    if type(IsShiftKeyDown) == "function" then
        local okS, shiftDown = pcall(IsShiftKeyDown)
        if okS and not shiftDown then return end
    end
    local targetBox = FindActiveMatrixSearchBox()
    if not targetBox then return end

    local linkStr = tostring(rawLink)
    local now = (type(GetTime) == "function" and GetTime()) or 0
    if _lastAppliedSearchLink == linkStr and (now - _lastAppliedSearchAt) < 0.08 then
        return
    end

    local cleanName = C.ResolveCleanItemName(rawLink, nil)
    if not cleanName then return end

    _lastAppliedSearchLink = linkStr
    _lastAppliedSearchAt = now
    ApplyItemNameToSearchBox(targetBox, cleanName)
end

local function EnsureMatrixSearchHooksInstalled()
    if _matrixSearchHooksInstalled then return end
    _matrixSearchHooksInstalled = true

    if type(hooksecurefunc) == "function" then
        if type(ChatEdit_InsertLink) == "function" then
            pcall(hooksecurefunc, "ChatEdit_InsertLink", function(link)
                pcall(HandleMatrixSearchShiftClick, link)
            end)
        end
        if type(HandleModifiedItemClick) == "function" then
            pcall(hooksecurefunc, "HandleModifiedItemClick", function(link)
                pcall(HandleMatrixSearchShiftClick, link)
            end)
        end
    end
end

function C.AttachSearchBoxItemInput(editBox, onApplyFn, tooltipTextOpt)
    if type(editBox) ~= "table" then return end
    EnsureMatrixSearchHooksInstalled()

    if type(onApplyFn) == "function" then
        editBox._wowEngineSearchOnApply = onApplyFn
    end

    if editBox._wowEngineSearchItemInputAttached then return end
    editBox._wowEngineSearchItemInputAttached = true
    table.insert(_matrixSearchBoxes, editBox)

    if editBox.HookScript then
        pcall(editBox.HookScript, editBox, "OnEditFocusGained", function(self)
            _lastFocusedSearchBox = self
        end)
        pcall(editBox.HookScript, editBox, "OnEditFocusLost", function(self)
            if _lastFocusedSearchBox == self then
                _lastSearchFocusLostAt = (type(GetTime) == "function" and GetTime()) or 0
            end
        end)
    end

    local function HandleCursorDrop(self)
        if type(GetCursorInfo) ~= "function" then return end
        local okC, infoType, arg1, arg2 = pcall(GetCursorInfo)
        if not okC or infoType ~= "item" then return end
        local cleanName = C.ResolveCleanItemName(arg2, arg1)
        if not cleanName then return end
        if type(ClearCursor) == "function" then
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function()
                    if type(CursorHasItem) ~= "function" or CursorHasItem() then
                        pcall(ClearCursor)
                    end
                end)
            else
                pcall(ClearCursor)
            end
        end
        ApplyItemNameToSearchBox(self, cleanName)
    end

    if editBox.SetScript and editBox.HookScript then
        if editBox.GetScript and editBox:GetScript("OnReceiveDrag") then
            pcall(editBox.HookScript, editBox, "OnReceiveDrag", HandleCursorDrop)
        else
            pcall(editBox.SetScript, editBox, "OnReceiveDrag", HandleCursorDrop)
        end
        pcall(editBox.HookScript, editBox, "OnMouseUp", HandleCursorDrop)
        pcall(editBox.HookScript, editBox, "OnEnter", function(self)
            if not GameTooltip then return end
            pcall(function()
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText("|cffffd100Search Filter|r", 1, 0.85, 0.2)
                GameTooltip:AddLine(tooltipTextOpt or "Type to filter, |cff00ff88Shift+Left-Click|r an item while focused, or |cff00ff88Drag & Drop|r an item here.", 0.88, 0.94, 1, true)
                GameTooltip:Show()
            end)
        end)
        pcall(editBox.HookScript, editBox, "OnLeave", function()
            if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end
        end)
    end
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


-- Helper: detect Mage "Comprehend Scroll" in spellbook even when Skills header is collapsed (ERR-061)
local function PlayerKnowsComprehensionSpell()
    if type(GetSpellInfo) == "function" then
        local okS, sName = pcall(GetSpellInfo, "Comprehend Scroll")
        if okS and type(sName) == "string" and sName ~= "" then
            return true
        end
    end
    if type(GetNumSpellTabs) == "function" and type(GetSpellTabInfo) == "function" and type(GetSpellBookItemName) == "function" then
        local okT, numTabs = pcall(GetNumSpellTabs)
        if okT and tonumber(numTabs) then
            for tab = 1, math.min(2, tonumber(numTabs)) do
                local okI, _, _, offset, numSlots = pcall(GetSpellTabInfo, tab)
                if okI and tonumber(offset) and tonumber(numSlots) then
                    for slot = offset + 1, offset + numSlots do
                        local okN, spName = pcall(GetSpellBookItemName, slot, BOOKTYPE_SPELL or "spell")
                        if okN and type(spName) == "string" and not C.IsSecret(spName) then
                            local low = string.lower(spName)
                            if string.find(low, "comprehend", 1, true) or string.find(low, "comprehension", 1, true) then
                                return true
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

-- Scan current character's learned secondary/sub-professions (Cooking, Fishing, First Aid, Comprehension, Lockpicking, Poisons)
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
                        local r = tonumber(skillRank) or 1
                        if (not subs[canon]) or r > subs[canon] then
                            subs[canon] = r
                        end
                    end
                end
            end
        end
    end

    -- Layer 3 (ERR-061): C_TradeSkillUI catches secondary/class skills (e.g. Mage Comprehension) even if Skills tab headers are collapsed!
    if C_TradeSkillUI and type(C_TradeSkillUI.GetAllProfessionTradeSkillLines) == "function"
        and type(C_TradeSkillUI.GetProfessionInfoBySkillLineID) == "function" then
        local okL, lineIDs = pcall(C_TradeSkillUI.GetAllProfessionTradeSkillLines)
        if okL and type(lineIDs) == "table" then
            for _, lineID in ipairs(lineIDs) do
                local okP, pInfo = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, lineID)
                if okP and type(pInfo) == "table" then
                    local rawName = pInfo.professionName or pInfo.parentProfessionName
                    local canon = MatchCanonicalProf(rawName, KNOWN_SUB_PROFS)
                    local rank = tonumber(pInfo.skillLevel) or 0
                    local maxR = tonumber(pInfo.maxSkillLevel) or 0
                    if canon and (rank > 0 or maxR > 0) then
                        local r = (rank > 0) and rank or 1
                        if (not subs[canon]) or r > subs[canon] then
                            subs[canon] = r
                        end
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

    -- Layer 4 (ERR-061): Spellbook fallback for Mage Comprehension ("Comprehend Scroll") & Rogue Lockpicking (1804)
    if not subs["Comprehension"] and PlayerKnowsComprehensionSpell() then
        subs["Comprehension"] = 1
    end
    if not subs["Lockpicking"] and PlayerKnowsAnySpell({ 1804 }) then
        subs["Lockpicking"] = 1
    end

    return subs
end

-- FU-086: Scan current character's Rogue Lockpicking skill rank (WoW: Forever 1.60.1).
-- Returns integer skill rank (0 if non-Rogue or Lockpicking not learned).
function C.GetPlayerLockpickingSkill()
    local classToken = nil
    if type(UnitClass) == "function" then
        local okC, _, ct = pcall(UnitClass, "player")
        if okC and type(ct) == "string" then
            classToken = string.upper(ct)
        end
    end
    if classToken and classToken ~= "ROGUE" then
        return 0
    end

    local best = 0
    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local ok, skillName, isHeader, _, skillRank = pcall(GetSkillLineInfo, i)
                if ok and not isHeader and type(skillName) == "string" and not C.IsSecret(skillName) then
                    if string.find(string.lower(skillName), "lockpicking", 1, true) then
                        local r = tonumber(skillRank) or 0
                        if r > best then best = r end
                    end
                end
            end
        end
    end

    -- Spellbook fallback (Pick Lock spellID 1804) if Skill header is collapsed
    if best <= 0 and classToken == "ROGUE" and PlayerKnowsAnySpell({ 1804 }) then
        best = 1
    end
    return best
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

-- Universal native Blizzard GameTooltip helper for ALL WOWEngine matrices, rows, icons & slots.
-- Safely displays Blizzard's native item tooltip via SetHyperlink / SetItemByID when a verified itemLink or itemID
-- is available, then invokes optional extraLinesFn(GameTooltip, hasBlizzardItem) to append WOWEngine context lines.
function C.ShowBlizzardItemTooltip(owner, itemLink, itemID, anchorFrameOrSide, extraLinesFn)
    if not GameTooltip or not owner then return false end
    local anchorSide = "ANCHOR_RIGHT"
    if type(anchorFrameOrSide) == "string" and anchorFrameOrSide ~= "" then
        anchorSide = anchorFrameOrSide
    elseif type(anchorFrameOrSide) == "table" and anchorFrameOrSide.GetCenter then
        local okC, cx = pcall(anchorFrameOrSide.GetCenter, anchorFrameOrSide)
        local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
        if okC and type(cx) == "number" and cx > (uiW * 0.55) then
            anchorSide = "ANCHOR_LEFT"
        end
    elseif owner.GetCenter then
        local okC, cx = pcall(owner.GetCenter, owner)
        local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
        if okC and type(cx) == "number" and cx > (uiW * 0.62) then
            anchorSide = "ANCHOR_LEFT"
        end
    end

    GameTooltip:SetOwner(owner, anchorSide)
    GameTooltip:ClearLines()

    local loadedBlizz = false
    if type(itemLink) == "string" and string.find(itemLink, "Hitem:", 1, true) then
        if type(GameTooltip.SetHyperlink) == "function" then
            local okH = pcall(GameTooltip.SetHyperlink, GameTooltip, itemLink)
            if okH and GameTooltip.NumLines and (GameTooltip:NumLines() or 0) > 0 then
                loadedBlizz = true
            end
        end
    end
    local numID = tonumber(itemID)
    if not loadedBlizz and numID and numID > 0 then
        if type(GameTooltip.SetItemByID) == "function" then
            local okI = pcall(GameTooltip.SetItemByID, GameTooltip, numID)
            if okI and GameTooltip.NumLines and (GameTooltip:NumLines() or 0) > 0 then
                loadedBlizz = true
            end
        elseif type(GameTooltip.SetHyperlink) == "function" then
            local okH = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(numID))
            if okH and GameTooltip.NumLines and (GameTooltip:NumLines() or 0) > 0 then
                loadedBlizz = true
            end
        end
    end

    if type(extraLinesFn) == "function" then
        if loadedBlizz then
            GameTooltip:AddLine(" ")
        end
        pcall(extraLinesFn, GameTooltip, loadedBlizz)
    end

    GameTooltip:Show()
    return loadedBlizz
end
