local addonName, NS = ...
NS.BagRouter = {}
local BR = NS.BagRouter
local C = NS.Compat

local SPECIALTY_PROF_MAP = {
    herb        = "Herbalism",
    enchanting  = "Enchanting",
    mining      = "Mining",
    leather     = "Leatherworking",
    gem         = "Jewelcrafting",
    engineering = "Engineering",
    inscription = "Inscription",
}

local bagTip = nil
local function GetBagTooltip()
    if not bagTip then
        bagTip = CreateFrame("GameTooltip", "WOWEngineBagScanTooltip", nil, "GameTooltipTemplate")
        bagTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return bagTip
end

-- Extract numeric slot count (e.g. "10 Slot Bag", "12 Slot Quiver", "16 Slot Reagent Bag") from tooltip
local function ParseSlotCountFromTooltip(bag, slot, itemLink)
    if bag ~= nil and slot ~= nil and C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local tipData = C_TooltipInfo.GetBagItem(bag, slot)
        if tipData and tipData.lines then
            for _, line in ipairs(tipData.lines) do
                local t = line.leftText
                if t and not C.IsSecret(t) then
                    local num = string.match(t, "(%d+)%s+[Ss]lot")
                    if num then return tonumber(num) end
                end
            end
        end
    end

    if itemLink and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local tipData = C_TooltipInfo.GetHyperlink(itemLink)
        if tipData and tipData.lines then
            for _, line in ipairs(tipData.lines) do
                local t = line.leftText
                if t and not C.IsSecret(t) then
                    local num = string.match(t, "(%d+)%s+[Ss]lot")
                    if num then return tonumber(num) end
                end
            end
        end
    end

    local tip = GetBagTooltip()
    tip:ClearLines()
    if bag ~= nil and slot ~= nil then
        tip:SetBagItem(bag, slot)
    elseif itemLink then
        tip:SetHyperlink(itemLink)
    else
        return nil
    end

    for i = 2, tip:NumLines() do
        local left = _G["WOWEngineBagScanTooltipTextLeft" .. i]
        if left then
            local text = left:GetText()
            if text and not C.IsSecret(text) then
                local num = string.match(text, "(%d+)%s+[Ss]lot")
                if num then return tonumber(num) end
            end
        end
    end
    return nil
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
    local isQuiver = (classID == quiverClassID) or (itemType == "Quiver")
    if not isContainer and not isQuiver then
        return nil
    end

    local lowName = string.lower(itemName)
    local lowSub = string.lower(tostring(itemSubType or ""))
    local bagType = "regular"

    -- Check authoritative WoW item class / subclass FIRST so regular bags like
    -- "Blue Leather Bag", "Red Leather Bag", "Brown Leather Bag" (subClassID == 0)
    -- are never misclassified as Leatherworking specialty bags.
    if isQuiver then
        bagType = "quiver"
    elseif classID == containerClassID and subClassID ~= nil then
        if subClassID == 0 then
            bagType = "regular"
        elseif subClassID == 1 then
            bagType = "soul"
        elseif subClassID == 2 then
            bagType = "herb"
        elseif subClassID == 3 then
            bagType = "enchanting"
        elseif subClassID == 4 then
            bagType = "engineering"
        elseif subClassID == 5 then
            bagType = "gem"
        elseif subClassID == 6 then
            bagType = "mining"
        elseif subClassID == 7 then
            bagType = "leather"
        elseif subClassID == 8 then
            bagType = "inscription"
        elseif subClassID == 11 then
            bagType = "reagent"
        else
            bagType = "regular"
        end
    else
        -- Fallback only when subClassID is unavailable; avoid bare "leather" match
        if string.find(lowName, "quiver") or string.find(lowName, "ammo") or string.find(lowName, "bandolier") or string.find(lowSub, "quiver") or string.find(lowSub, "ammo") then
            bagType = "quiver"
        elseif string.find(lowName, "reagent") or string.find(lowSub, "reagent") then
            bagType = "reagent"
        elseif string.find(lowName, "herb") or string.find(lowSub, "herb") then
            bagType = "herb"
        elseif string.find(lowName, "enchant") or string.find(lowSub, "enchant") then
            bagType = "enchanting"
        elseif string.find(lowName, "engineer") or string.find(lowSub, "engineer") then
            bagType = "engineering"
        elseif string.find(lowName, "gem") or string.find(lowSub, "gem") then
            bagType = "gem"
        elseif string.find(lowName, "mining") or string.find(lowSub, "mining") then
            bagType = "mining"
        elseif string.find(lowSub, "leatherworking") or string.find(lowName, "leatherwork") or string.find(lowName, "trapper") or string.find(lowName, "many hides") then
            bagType = "leather"
        elseif string.find(lowName, "inscription") or string.find(lowSub, "inscription") then
            bagType = "inscription"
        elseif string.find(lowName, "soul") or string.find(lowSub, "soul") then
            bagType = "soul"
        end
    end

    local slots = ParseSlotCountFromTooltip(bag, slot, itemLink)
    if not slots or slots <= 0 then
        return nil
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

-- Scan currently equipped bags (slots 1..4, plus slot 5 if Reagent Bag slot exists) and save to roster
function BR:ScanCurrentPlayerBags()
    local roster = NS:GetActiveRoster()
    local name = C.GetPlayerName()
    if not name or not roster[name] then return end

    local entry = roster[name]
    local equipped = {}
    local totalRegular = 0
    local totalAll = 0

    for bagID = 1, 4 do
        local numSlots = C.GetContainerNumSlots(bagID) or 0
        local invSlot = nil
        if C_Container and C_Container.ContainerIDToInventoryID then
            local ok, id = pcall(C_Container.ContainerIDToInventoryID, bagID)
            if ok then invSlot = id end
        elseif ContainerIDToInventoryID then
            local ok, id = pcall(ContainerIDToInventoryID, bagID)
            if ok then invSlot = id end
        end

        local link = invSlot and GetInventoryItemLink and GetInventoryItemLink("player", invSlot) or nil
        local bType = "empty"
        if numSlots > 0 then
            bType = "regular"
            if link then
                local info = BR:InspectBagItem(link, C.ExtractItemID(link), nil, nil)
                if info and info.bagType then
                    bType = info.bagType
                end
            end
        end

        equipped[bagID] = { slots = numSlots, bagType = bType }
        totalAll = totalAll + numSlots
        if bType ~= "quiver" then
            totalRegular = totalRegular + numSlots
        end
    end

    -- Optional Reagent Bag slot (bag 5 on WoW Forever / Retail)
    local rSlots = C.GetContainerNumSlots(5) or 0
    if rSlots > 0 then
        equipped[5] = { slots = rSlots, bagType = "reagent" }
        totalAll = totalAll + rSlots
    end

    entry.equippedBags = equipped
    entry.totalBagSlots = totalAll
    entry.regularBagSlots = totalRegular
end

-- Check whether a candidate character can equip/upgrade from `bagInfo`.
-- Returns: (canUpgrade, slotGain, targetSlotIndex)
function BR:EvaluateUpgradeForChar(charInfo, bagInfo, overrideBags)
    if not charInfo or not bagInfo or not bagInfo.slots then return false, 0, nil end
    local bags = overrideBags or charInfo.equippedBags
    -- Never assume unscanned characters have 4 empty slots! Require either live login scan or Altoholic/DataStore_Containers data.
    if type(bags) ~= "table" then
        return false, 0, nil
    end

    local charClass = string.upper(charInfo.class or "")
    local isHunter = (charClass == "HUNTER")
    local newType = bagInfo.bagType
    local newSlots = bagInfo.slots

    -- 1. Quiver / Ammo Pouch: Hunters ONLY (upgrades smaller quiver or fills an empty slot if no quiver yet)
    if newType == "quiver" then
        if not isHunter then return false, 0, nil end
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
                return true, (newSlots - cur), existingQuiverIdx
            end
            return false, 0, nil
        elseif emptyIdx then
            return true, newSlots, emptyIdx
        end
        return false, 0, nil
    end

    -- 2. Soul Bag: Warlocks ONLY
    if newType == "soul" then
        if charClass ~= "WARLOCK" then return false, 0, nil end
    end

    -- 3. Specialty Trade Bags (Herb, Enchanting, Mining, etc.): only characters with that matching profession
    if IsSpecialtyTradeBag(newType) then
        local reqProf = SPECIALTY_PROF_MAP[newType]
        local hasProf = charInfo.professions and charInfo.professions[reqProf] ~= nil
        if not hasProf then return false, 0, nil end
    end

    -- 4. Reagent Bag:
    --    - Can upgrade bag 5 (dedicated Reagent Bag slot) if strictly larger
    --    - Can supersede a specific specialty trade bag ONLY if strictly MORE capacity (e.g. 10-slot Reagent > 8-slot Herb)
    if newType == "reagent" then
        local bestGain = 0
        local bestIdx = nil
        -- Check dedicated reagent slot 5 if present
        if bags[5] then
            local cur5 = bags[5].slots or 0
            if newSlots > cur5 then
                bestGain = newSlots - cur5
                bestIdx = 5
            end
        end
        -- Check specialty trade bags in slots 1..4 (ONLY supersede if strictly more capacity!)
        for i = 1, 4 do
            local s = bags[i] or { slots = 0, bagType = "empty" }
            if IsSpecialtyTradeBag(s.bagType) and newSlots > (s.slots or 0) then
                local gain = newSlots - (s.slots or 0)
                if gain > bestGain then
                    bestGain = gain
                    bestIdx = i
                end
            end
        end
        if bestIdx then
            return true, bestGain, bestIdx
        end
        return false, 0, nil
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
                    end
                end
            end
        end
    end

    if bestIdx then
        return true, bestGain, bestIdx
    end
    return false, 0, nil
end

-- Pick the highest-priority recipient for a bag upgrade:
--   1. Highest Level
--   2. Most Played Time
--   3. Highest Total Bag Space (completes near-full sets first: 1 empty beats 2 empty; 1x6+3x8 beats 4x6; default-only is lowest)
--   4. Largest Slot Gain (tiebreaker)
local function CloneBagsTable(bags)
    local copy = {}
    for k, v in pairs(bags) do
        if type(v) == "table" then
            copy[k] = { slots = v.slots or 0, bagType = v.bagType or "empty" }
        end
    end
    return copy
end

function BR:FindBestRecipientForBag(bagInfo, simState)
    if not bagInfo or not bagInfo.isBag then return nil, nil end

    local roster = NS:GetActiveRoster()
    local candidates = {}

    for exactName, info in pairs(roster) do
        if info and info.verified and not C.IsCurrentPlayer(exactName) and not NS.Roster:IsExcludedFromMail(info) then
            local isOwn = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic")
            if isOwn and type(info.equippedBags) == "table" then
                local simBags = (simState and simState[exactName]) or info.equippedBags
                local canUpgrade, gain, slotIdx = BR:EvaluateUpgradeForChar(info, bagInfo, simBags)
                if canUpgrade then
                    local totSpace = 0
                    for _, s in pairs(simBags) do
                        if type(s) == "table" then totSpace = totSpace + (tonumber(s.slots) or 0) end
                    end
                    table.insert(candidates, {
                        name = exactName,
                        level = tonumber(info.level) or 0,
                        played = tonumber(info.playedTime) or 0,
                        totalSpace = totSpace,
                        gain = gain,
                        slotIdx = slotIdx,
                    })
                end
            end
        end
    end

    if #candidates == 0 then return nil, nil end

    table.sort(candidates, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        if a.played ~= b.played then return a.played > b.played end
        if a.totalSpace ~= b.totalSpace then return a.totalSpace > b.totalSpace end
        if a.gain ~= b.gain then return a.gain > b.gain end
        return string.lower(a.name) < string.lower(b.name)
    end)

    local winner = candidates[1]
    -- Record simulated slot fill so multiple bags in the same inventory distribute accurately across alts
    if simState and winner and winner.slotIdx then
        local baseBags = simState[winner.name] or roster[winner.name].equippedBags
        local updated = CloneBagsTable(baseBags)
        updated[winner.slotIdx] = { slots = bagInfo.slots, bagType = bagInfo.bagType }
        simState[winner.name] = updated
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
        return (tonumber(a.totalBagSlots) or 0) > (tonumber(b.totalBagSlots) or 0)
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
            slotsStr = table.concat(parts, " / ") .. " [Total: " .. tostring(info.totalBagSlots or 0) .. "]"
        end
        local hrs = math.floor((tonumber(info.playedTime) or 0) / 3600)
        NS:Print(string.format("  %d. |cffffd100%s|r (Lv%d, %dh) — %s", idx, info.name, tonumber(info.level) or 0, hrs, slotsStr))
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

local function CreateBagMiniBar(parent, width, height)
    local bar = CreateFrame("Button", nil, parent)
    bar:SetSize(width, height)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    if bg.SetColorTexture then bg:SetColorTexture(0.03, 0.07, 0.15, 0.94) end
    bar.bg = bg

    local border = bar:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    if border.SetColorTexture then border:SetColorTexture(0.28, 0.45, 0.72, 0.45) end

    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    bar.fill = fill

    local txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", bar, "LEFT", 3, 0)
    txt:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
    txt:SetJustifyH("CENTER")
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    if txt.SetMaxLines then txt:SetMaxLines(1) end
    bar.txt = txt
    bar.fullW = width - 2

    bar:SetScript("OnEnter", function(self)
        if not GameTooltip or type(self.tipLines) ~= "table" then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        for idx, line in ipairs(self.tipLines) do
            if idx == 1 then
                GameTooltip:AddLine(line)
            else
                GameTooltip:AddLine(line, 0.9, 0.9, 0.9, true)
            end
        end
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    return bar
end

local function UpdateBagSlotBar(bar, slotData, slotIdx, charName, isScanned)
    if not isScanned then
        bar.fill:Hide()
        bar.txt:SetText("|cff666666--|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — Bag %d", tostring(charName or "?"), slotIdx),
            "Not scanned yet. Log into this character once or sync Altoholic/DataStore.",
        }
        return
    end
    local slots = (type(slotData) == "table" and tonumber(slotData.slots)) or 0
    local bType = (type(slotData) == "table" and tostring(slotData.bagType or "empty")) or "empty"
    local targetSlots = 16

    if slots <= 0 then
        bar.fill:Show()
        bar.fill:SetWidth(math.max(6, math.floor((bar.fullW or 80) * 0.14)))
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.76, 0.22, 0.16, 0.88) end
        bar.txt:SetText("|cffff9966Empty|r")
        bar.tipLines = {
            string.format("|cff00aeff%s|r — Bag Slot %d", tostring(charName or "?"), slotIdx),
            "Empty slot (0/16 target). High priority for any bag upgrade!",
        }
        return
    end

    local frac = math.max(0.16, math.min(1.0, slots / targetSlots))
    bar.fill:Show()
    bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 80) * frac)))

    if bType == "quiver" then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.46, 0.30, 0.76, 0.90) end
        bar.txt:SetText("|cffffffffQ" .. tostring(slots) .. "|r")
    elseif bType ~= "regular" then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.56, 0.72, 0.90) end
        bar.txt:SetText(string.format("|cffffffff%d %s|r", slots, string.sub(bType, 1, 3)))
    elseif slots >= 16 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
        bar.txt:SetText("|cffffffff" .. tostring(slots) .. " sl|r")
    elseif slots >= 10 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
        bar.txt:SetText("|cffffffff" .. tostring(slots) .. " sl|r")
    else
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.48, 0.80, 0.90) end
        bar.txt:SetText("|cffffffff" .. tostring(slots) .. " sl|r")
    end

    bar.tipLines = {
        string.format("|cff00aeff%s|r — Bag Slot %d", tostring(charName or "?"), slotIdx),
        string.format("Equipped: |cffffd100%d-slot %s|r (Target: 16+ slots)", slots, bType),
    }
end

local function UpdateBagTotalBar(bar, info, rankIdx)
    local charName = tostring(info and info.name or "?")
    local isScanned = (type(info) == "table" and type(info.equippedBags) == "table")
    if not isScanned then
        bar.fill:Hide()
        bar.txt:SetText("|cff888888Unscanned|r")
        bar.tipLines = {
            string.format("#%d |cff00aeff%s|r", rankIdx, charName),
            "Equipped bags not scanned yet. Log in once or enable Altoholic/DataStore.",
        }
        return
    end
    local tot = tonumber(info.totalBagSlots) or 0
    local targetCap = 64
    local pct = math.floor(math.min(100, (tot / targetCap) * 100) + 0.5)
    local frac = math.max(0.10, math.min(1.0, tot / targetCap))
    bar.fill:Show()
    bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 94) * frac)))
    if pct >= 100 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
    elseif pct >= 60 then
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
    else
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.48, 0.80, 0.90) end
    end
    bar.txt:SetText(string.format("|cffffffff%d/%d (%d%%)|r", tot, targetCap, pct))

    local smallest = 99
    for i = 1, 4 do
        local s = info.equippedBags[i] or { slots = 0, bagType = "empty" }
        if s.bagType ~= "quiver" and (tonumber(s.slots) or 0) < smallest then
            smallest = tonumber(s.slots) or 0
        end
    end
    local nextNeed = (smallest < 99) and ("Smallest regular slot: " .. tostring(smallest) .. " (any " .. tostring(smallest + 2) .. "+ slot bag upgrades)") or "All regular slots filled"
    bar.tipLines = {
        string.format("Priority #%d — |cff00aeff%s|r", rankIdx, charName),
        string.format("Total Bag Capacity: |cffffd100%d / %d|r (%d%% of 4x16 target)", tot, targetCap, pct),
        nextNeed,
        "Routing Order: Level -> Played Time -> Total Space -> Largest Gain.",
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
        f:SetSize(736, 520)
        f:SetPoint("CENTER", UIParent, "CENTER", 12, 12)
        f:SetFrameStrata("DIALOG")
        f:SetFrameLevel(126)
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

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Bag Upgrade Priority Matrix|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        f.subtitle = subtitle

        -- Column Header Bar (matches WaveTracker Phase Matrix style)
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -56)
        colHeader:SetPoint("TOPRIGHT", -38, -56)
        colHeader:SetHeight(26)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        f.chBg = chBg
        local initSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
        local initStrip = (initSpec and initSpec.stripBgColor) or { 0.05, 0.14, 0.30, 0.96 }
        if chBg.SetColorTexture then chBg:SetColorTexture(initStrip[1], initStrip[2], initStrip[3], initStrip[4]) end

        local hChar = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hChar:SetPoint("LEFT", colHeader, "LEFT", 8, 0)
        hChar:SetWidth(210)
        hChar:SetJustifyH("LEFT")
        hChar:SetText("|cffffd100Priority / Character / Lv|r")

        local slotCols = {
            { x = 226, w = 82, lbl = "Bag 1" },
            { x = 314, w = 82, lbl = "Bag 2" },
            { x = 402, w = 82, lbl = "Bag 3" },
            { x = 490, w = 82, lbl = "Bag 4" },
            { x = 580, w = 96, lbl = "Total / 64" },
        }
        for _, sc in ipairs(slotCols) do
            local h = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            h:SetPoint("LEFT", colHeader, "LEFT", sc.x, 0)
            h:SetWidth(sc.w)
            h:SetJustifyH("CENTER")
            h:SetText("|cff00aeff" .. sc.lbl .. "|r")
        end

        local scroll = CreateFrame("ScrollFrame", "WOWEngineBagPriorityScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 46)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(684, 380)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Footer Controls (explicit padding, zero overlap)
        local scanBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        scanBtn:SetSize(124, 24)
        scanBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitBagBtnText(scanBtn, "Scan & Refresh")
        scanBtn:SetScript("OnClick", function()
            pcall(BR.ScanCurrentPlayerBags, BR)
            if NS and NS.Roster and NS.Roster.ScanAll then pcall(NS.Roster.ScanAll, NS.Roster, true) end
            BR:RefreshBagPriorityMatrix()
        end)

        local chatBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        chatBtn:SetSize(106, 24)
        chatBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
        FitBagBtnText(chatBtn, "Print to Chat")
        chatBtn:SetScript("OnClick", function() BR:PrintBagStatus() end)

        local hubBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubBtn:SetSize(106, 24)
        hubBtn:SetPoint("LEFT", chatBtn, "RIGHT", 6, 0)
        FitBagBtnText(hubBtn, "Matrices Hub")
        hubBtn:SetScript("OnClick", function()
            if NS and NS.OpenMatricesHub then NS:OpenMatricesHub() end
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitBagBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local footSummary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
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

        BR.matrixFrame = f
    end

    BR:RefreshBagPriorityMatrix()
    BR.matrixFrame:Show()
    BR.matrixFrame:Raise()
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

    table.sort(list, function(a, b)
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        if la ~= lb then return la > lb end
        local pa, pb = tonumber(a.playedTime) or 0, tonumber(b.playedTime) or 0
        if pa ~= pb then return pa > pb end
        local sa, sb = tonumber(a.totalBagSlots) or 0, tonumber(b.totalBagSlots) or 0
        if sa ~= sb then return sa > sb end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)

    local child = f.scrollChild
    local curY = 2
    local scannedCount = 0
    local upgradeNeededCount = 0

    for idx, info in ipairs(list) do
        local isScanned = (type(info.equippedBags) == "table")
        if isScanned then
            scannedCount = scannedCount + 1
            if (tonumber(info.totalBagSlots) or 0) < 64 then
                upgradeNeededCount = upgradeNeededCount + 1
            end
        end

        local row = f.rows[idx]
        if not row then
            row = CreateFrame("Frame", nil, child)
            row:SetHeight(36)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg

            local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            nameTxt:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
            nameTxt:SetWidth(210)
            nameTxt:SetJustifyH("LEFT")
            if nameTxt.SetWordWrap then nameTxt:SetWordWrap(false) end
            if nameTxt.SetMaxLines then nameTxt:SetMaxLines(1) end
            row.nameTxt = nameTxt

            local metaTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            metaTxt:SetPoint("TOPLEFT", nameTxt, "BOTTOMLEFT", 0, -2)
            metaTxt:SetWidth(210)
            metaTxt:SetJustifyH("LEFT")
            if metaTxt.SetWordWrap then metaTxt:SetWordWrap(false) end
            if metaTxt.SetMaxLines then metaTxt:SetMaxLines(1) end
            row.metaTxt = metaTxt

            row.slotBars = {}
            local xPos = { 226, 314, 402, 490 }
            for sIdx = 1, 4 do
                local sb = CreateBagMiniBar(row, 82, 20)
                sb:SetPoint("LEFT", row, "LEFT", xPos[sIdx], 0)
                row.slotBars[sIdx] = sb
            end

            local totBar = CreateBagMiniBar(row, 96, 20)
            totBar:SetPoint("LEFT", row, "LEFT", 580, 0)
            row.totBar = totBar

            f.rows[idx] = row
        end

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

        local cHex = GetBagMatrixClassHex(info.class)
        local selfTag = C.IsCurrentPlayer(info.name) and " |cff00aeff(You)|r" or ""
        row.nameTxt:SetText(string.format("|cffffd100#%d|r |c%s%s|r%s", idx, cHex, tostring(info.name or "?"), selfTag))

        local hrs = math.floor((tonumber(info.playedTime) or 0) / 3600)
        local playedStr = (hrs > 0) and (hrs .. "h played") or "Lv priority"
        row.metaTxt:SetText(string.format("|cffaaaaaaLv%d • %s|r", tonumber(info.level) or 0, playedStr))

        for sIdx = 1, 4 do
            local sData = isScanned and info.equippedBags[sIdx] or nil
            UpdateBagSlotBar(row.slotBars[sIdx], sData, sIdx, info.name, isScanned)
        end
        UpdateBagTotalBar(row.totBar, info, idx)

        row:Show()
        curY = curY + 38
    end

    for i = #list + 1, #f.rows do
        f.rows[i]:Hide()
    end

    child:SetHeight(math.max(360, curY + 10))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    local realm, faction = NS:GetContextKeys()
    f.subtitle:SetText(string.format("%s (%s) — Ranked by Level -> Played Time -> Total Space (Target: 4x16 = 64 slots).", tostring(realm), tostring(faction)))
    f.footSummary:SetText(string.format("|cff00aeff%d Alts|r (%d scanned) • |cffffd100%d need upgrades|r", #list, scannedCount, upgradeNeededCount))
end

-- Event listener: keep equipped bags & played time updated automatically
local bagEvents = CreateFrame("Frame")
bagEvents:RegisterEvent("PLAYER_LOGIN")
bagEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
bagEvents:RegisterEvent("BAG_UPDATE_DELAYED")
bagEvents:RegisterEvent("MAIL_SHOW")
bagEvents:RegisterEvent("TIME_PLAYED_MSG")
bagEvents:SetScript("OnEvent", function(self, event, totalPlayed)
    if event == "TIME_PLAYED_MSG" then
        local roster = NS:GetActiveRoster()
        local name = C.GetPlayerName()
        if name and roster[name] and tonumber(totalPlayed) then
            roster[name].playedTime = tonumber(totalPlayed)
        end
    else
        pcall(function() BR:ScanCurrentPlayerBags() end)
    end
end)
