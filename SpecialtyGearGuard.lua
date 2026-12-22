local addonName, NS = ...
NS.SpecialtyGearGuard = NS.SpecialtyGearGuard or {}
local SGG = NS.SpecialtyGearGuard
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

-- ============================================================
-- FU-120 / FU-121: SPECIALTY PROFESSION & SPEED GEAR TAGGER & SELL / DISENCHANT GUARD
-- Exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- 100% Blizzard TOS & Interface 16001 Combat-Safe:
--   * Automatically detects profession-skill enchants & bonuses on gear
--     (e.g. Herb+2, Herb+5, Fish+2, Fish+5, Mine+2, Mine+5, Skin+5,
--     Fishing Poles, Enchanting Rods, Gathering Tools & Profession Helmets/Gloves)
--     PLUS optional Speed / Mount-Speed / Swim-Speed bonuses (FU-121: Minor Speed,
--     Mithril Spurs, Riding Skill, Nifty Stopwatch, Rocket Boots, Carrot on a Stick,
--     Azure Silk Belt, Runeblade of Baron Rivendare, AB Boots & equippable speed gear,
--     independently toggleable via WOWEngineDB.specialtyProtectSpeedBonuses)
--     keyed by exact item-instance signature (itemID:enchantID:suffixID) so
--     enchanted gear is protected while plain unenchanted copies are NOT!
--   * Custom User Tagging via Ctrl+Alt+Click or /he specialty (/he guard)
--     with preset pills + custom short labels + [Unprotect Item] + Category Filter Bar
--     ([All] | [Professions] | [Speed] | [Custom]).
--   * Passive corner badge on bag slots (EnableMouse(false), zero taint) +
--     GameTooltip status line.
--   * Prompts BEFORE allowing Vendor Sell (MerchantFrame open) or Disenchant
--     (spellID 13262 targeting active) via UIParent out-of-combat confirmation
--     overlays (auto-hidden immediately on PLAYER_REGEN_DISABLED!) + 3rd-party
--     bag addon Buyback Rescue prompt + MailRouter DisenchantBoE protection!
-- ============================================================

local DISENCHANT_SPELL_ID = 13262

-- Verified Classic / WoW: Forever 1.60.1 Profession Skill Enchantment IDs from item hyperlinks
local PROF_ENCHANT_ID_TAGS = {
    [844]  = "Herb+2",  -- Enchant Gloves - Herbalism (+2)
    [906]  = "Herb+5",  -- Enchant Gloves - Advanced Herbalism (+5)
    [843]  = "Mine+2",  -- Enchant Gloves - Mining (+2)
    [909]  = "Mine+5",  -- Enchant Gloves - Advanced Mining (+5)
    [846]  = "Fish+2",  -- Enchant Gloves - Fishing (+2)
    [2603] = "Fish+5",  -- Eternium Line (+5 Fishing)
    [865]  = "Skin+5",  -- Enchant Gloves - Skinning (+5)
}

-- Verified Classic / WoW: Forever 1.60.1 Movement & Mount Speed Enchantment IDs (FU-121: category = "speed")
local SPEED_ENCHANT_ID_TAGS = {
    [911]  = "Speed+",  -- Enchant Boots - Minor Speed
    [464]  = "Ride+",   -- Mithril Spurs (Boots)
    [930]  = "Ride+",   -- Enchant Gloves - Riding Skill
}

-- Verified Classic / WoW: Forever 1.60.1 Profession Tools, Rods & Iconic Profession Gear (category = "prof")
local KNOWN_PROF_GEAR_BY_ID = {
    -- Enchanting Rods
    [6218]  = "EnchRod", -- Runed Copper Rod
    [6339]  = "EnchRod", -- Runed Silver Rod
    [11130] = "EnchRod", -- Runed Golden Rod
    [11145] = "EnchRod", -- Runed Truesilver Rod
    [16207] = "EnchRod", -- Runed Arcanite Rod
    -- Gathering & Crafting Tools
    [2901]  = "Mine",    -- Mining Pick
    [7005]  = "Skin",    -- Skinning Knife
    [5956]  = "BS",      -- Blacksmith Hammer
    [6219]  = "Eng",     -- Arclight Spanner
    [10498] = "Eng",     -- Gyromatic Micro-Adjustor
    [9149]  = "Alch",    -- Philosopher's Stone
    -- Fishing Poles (Verified Forever 1.60.1)
    [6256]  = "Fish",    -- Fishing Pole
    [6365]  = "Fish+5",  -- Strong Fishing Pole
    [6366]  = "Fish+15", -- Darkwood Fishing Pole
    [6367]  = "Fish+20", -- Big Iron Fishing Pole
    [12225] = "Fish+3",  -- Blump Family Fishing Pole
    [19022] = "Fish+25", -- Nat Pagle's Extreme Angler FC-5000
    -- Iconic Profession-Buff Armor & Weapons
    [7349]  = "Herb+5",  -- Herbalist's Gloves
    [19727] = "Herb",    -- Bloodscythe
    [12709] = "Skin+5",  -- Pip's Skinner
    [12738] = "Skin+10", -- Finkle's Skinner
    [19901] = "Skin+10", -- Zulian Slicer
    [9375]  = "Mine+7",  -- Expert Goldminer's Helmet
    [10542] = "Mine+5",  -- Goblin Mining Helmet
    [19972] = "Fish+5",  -- Lucky Fishing Hat
    [19969] = "Fish+5",  -- Nat Pagle's Extreme Fishing Boots
}

-- Verified Classic / WoW: Forever 1.60.1 Movement, Mount & Swim Speed Equippable Gear (FU-121: category = "speed")
-- Strictly equippable gear/trinkets/weapons ONLY — never consumables like Swiftness Potion (2459)!
local KNOWN_SPEED_GEAR_BY_ID = {
    -- Foot / Run / Movement Speed Gear
    [2820]  = "Speed+",  -- Nifty Stopwatch (Trinket)
    [4984]  = "Speed+",  -- Skull of Impending Doom (Off-Hand)
    [7189]  = "Speed+",  -- Goblin Rocket Boots (Feet)
    [10724] = "Speed+",  -- Gnomish Rocket Boots (Feet)
    [7391]  = "Speed+",  -- Swift Boots (Feet)
    [13505] = "Speed+",  -- Runeblade of Baron Rivendare (2H Sword)
    -- Mount / Riding Speed Gear
    [11122] = "Ride+",   -- Carrot on a Stick (Trinket)
    -- Swim Speed & Underwater Gear
    [7052]  = "Swim+",   -- Azure Silk Belt (Waist)
    [9452]  = "Swim+",   -- Hydrocane (Staff)
}

-- Authentic WoW: Forever 1.60.1 12 Professions for Tooltip Bonus Scanning
local PROF_BONUS_PATTERNS = {
    { key = "herbalism",      tag = "Herb" },
    { key = "fishing",        tag = "Fish" },
    { key = "mining",         tag = "Mine" },
    { key = "skinning",       tag = "Skin" },
    { key = "blacksmithing",  tag = "BS" },
    { key = "alchemy",        tag = "Alch" },
    { key = "enchanting",     tag = "Ench" },
    { key = "engineering",    tag = "Eng" },
    { key = "tailoring",      tag = "Tailor" },
    { key = "leatherworking", tag = "LW" },
    { key = "cooking",        tag = "Cook" },
    { key = "first aid",      tag = "FA" },
}

SGG.PRESET_TAGS = {
    "Herb+2", "Herb+5", "Fish+2", "Fish+5", "Mine+5",
    "Skin+5", "Speed+", "Ride+", "Swim+", "FR Set",
}

SGG.isMerchantOpen = false
SGG._deCastArmed = false
SGG.unlockedSellKeys = {}
SGG.unlockedDisenchantKeys = {}
SGG.autoTagCache = {}
SGG.guardPool = {}
SGG.activeGuardsByBtn = {}
SGG.knownBuybackLinks = {}
SGG.managerFrame = nil
SGG.tagDialog = nil
SGG._hooksInstalled = false
SGG._refreshPending = false

local scanTip = nil
local function GetSpecialtyScanTooltip()
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "WOWEngineSpecialtyScanTooltip", nil, "GameTooltipTemplate")
        scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return scanTip
end

local function SafeIsForbiddenFrame(f)
    if type(f) ~= "table" then return true end
    if type(f.IsForbidden) == "function" then
        local ok, forb = pcall(f.IsForbidden, f)
        if ok and forb then return true end
    end
    return false
end

local function SafeIsShown(f)
    if SafeIsForbiddenFrame(f) then return false end
    if type(f.IsShown) == "function" then
        local ok, shown = pcall(f.IsShown, f)
        return ok and shown == true
    end
    return false
end

local function StripColorCodes(raw)
    if type(raw) ~= "string" then return "" end
    local s = string.gsub(raw, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    return s
end

local function FitSingleLineBtn(btn, label)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", 4, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
    end
end

-- ============================================================
-- SAVEDVARIABLES & NORMALIZED ITEM-INSTANCE SIGNATURE
-- ============================================================

local function EnsureSpecialtyDB()
    if NS and type(NS.EnsureDB) == "function" then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if WOWEngineDB.specialtyItemGuardEnabled == nil then
        WOWEngineDB.specialtyItemGuardEnabled = true
    end
    if WOWEngineDB.specialtyProtectSpeedBonuses == nil then
        WOWEngineDB.specialtyProtectSpeedBonuses = true
    end
    if type(WOWEngineDB.specialtyItemTags) ~= "table" then
        WOWEngineDB.specialtyItemTags = {}
    end
    if type(WOWEngineDB.specialtyItemIgnored) ~= "table" then
        WOWEngineDB.specialtyItemIgnored = {}
    end
    return WOWEngineDB
end

function SGG:IsEnabled()
    local db = EnsureSpecialtyDB()
    return db.specialtyItemGuardEnabled ~= false
end

function SGG:SetEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    db.specialtyItemGuardEnabled = (enabled ~= false)
    if not db.specialtyItemGuardEnabled then
        SGG:HideAllGuardOverlays()
    end
    SGG:RefreshAllVisibleBags()
    if SGG.managerFrame and SafeIsShown(SGG.managerFrame) then
        SGG:RefreshManagerUI()
    end
    if announce and NS and NS.Print then
        NS:Print("Specialty Profession-Buff Sell/DE Guard: " .. (db.specialtyItemGuardEnabled and "|cff00ff88ENABLED|r" or "|cffff9900DISABLED|r"))
    end
    return db.specialtyItemGuardEnabled
end

-- FU-121: Independent Speed Bonuses auto-protection toggle (Movement, Swim & Mount Speed gear)
function SGG:IsSpeedBonusesEnabled()
    local db = EnsureSpecialtyDB()
    return db.specialtyProtectSpeedBonuses ~= false
end

function SGG:SetSpeedBonusesEnabled(enabled, announce)
    local db = EnsureSpecialtyDB()
    db.specialtyProtectSpeedBonuses = (enabled ~= false)
    SGG:RefreshAllVisibleBags()
    if SGG.managerFrame and SafeIsShown(SGG.managerFrame) then
        SGG:RefreshManagerUI()
    end
    if announce and NS and NS.Print then
        NS:Print("Specialty Guard — Speed Bonuses Filter: " .. (db.specialtyProtectSpeedBonuses and "|cff00ff88INCLUDED (Speed+/Ride+/Swim+ Protected)|r" or "|cffff9900EXCLUDED (Speed-Only Auto-Tags Off)|r"))
    end
    return db.specialtyProtectSpeedBonuses
end

-- Extract normalized item signature "item:<itemID>:<enchantID>:<suffixID>"
-- Distinguishes enchanted gloves (e.g. item:727:846:0 -> Fish+2) from plain unenchanted copies (item:727:0:0)!
function SGG:ParseLinkParts(itemLink, fallbackItemID)
    local itemID = tonumber(fallbackItemID)
    local enchantID = 0
    local suffixID = 0
    if type(itemLink) == "string" and itemLink ~= "" and not (C and C.IsSecret and C.IsSecret(itemLink)) then
        local payload = string.match(itemLink, "|Hitem:([%-%d:]+)|h") or string.match(itemLink, "item:([%-%d:]+)")
        if payload then
            local parts = {}
            for p in string.gmatch(payload .. ":", "([^:]*):") do
                table.insert(parts, p)
                if #parts >= 8 then break end
            end
            if tonumber(parts[1]) then itemID = tonumber(parts[1]) end
            enchantID = tonumber(parts[2]) or 0
            suffixID = tonumber(parts[7]) or 0
        end
    end
    if not itemID or itemID <= 0 then
        return nil, 0, 0, nil
    end
    local sig = string.format("item:%d:%d:%d", itemID, enchantID, suffixID)
    return itemID, enchantID, suffixID, sig
end

function SGG:SetCustomTag(itemLink, itemID, rawTag, itemNameOpt)
    local db = EnsureSpecialtyDB()
    local numID, _, _, sig = SGG:ParseLinkParts(itemLink, itemID)
    if not sig then return false, nil end
    local clean = (C and C.Trim and C.Trim(tostring(rawTag or ""))) or tostring(rawTag or "")
    clean = string.sub(clean, 1, 14)
    if clean == "" then
        return SGG:ClearCustomTag(itemLink, numID, false)
    end
    db.specialtyItemIgnored[sig] = nil
    db.specialtyItemTags[sig] = {
        tag = clean,
        itemID = numID,
        name = itemNameOpt or (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink)) or ("Item #" .. tostring(numID)),
        link = (type(itemLink) == "string" and itemLink ~= "") and itemLink or nil,
        updatedAt = (type(time) == "function" and time()) or 0,
    }
    SGG.unlockedSellKeys[sig] = nil
    SGG.unlockedDisenchantKeys[sig] = nil
    SGG:RefreshAllVisibleBags()
    if SGG.managerFrame and SafeIsShown(SGG.managerFrame) then
        SGG:RefreshManagerUI()
    end
    return true, sig
end

-- Remove custom tag; if alsoIgnoreAuto == true, suppresses automatic detection for this item signature
function SGG:ClearCustomTag(itemLink, itemID, alsoIgnoreAuto)
    local db = EnsureSpecialtyDB()
    local _, _, _, sig = SGG:ParseLinkParts(itemLink, itemID)
    if not sig then return false, nil end
    db.specialtyItemTags[sig] = nil
    if alsoIgnoreAuto then
        db.specialtyItemIgnored[sig] = true
    else
        db.specialtyItemIgnored[sig] = nil
    end
    SGG.autoTagCache[sig] = nil
    SGG:RefreshAllVisibleBags()
    if SGG.managerFrame and SafeIsShown(SGG.managerFrame) then
        SGG:RefreshManagerUI()
    end
    return true, sig
end

-- ============================================================
-- 3-LAYER AUTOMATIC PROFESSION-BUFF & SPECIALTY DETECTOR
-- ============================================================

local function ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
    local out = {}
    local function collectFromTipData(tipData)
        if type(tipData) ~= "table" or type(tipData.lines) ~= "table" then return end
        for i, line in ipairs(tipData.lines) do
            if type(line) == "table" then
                if type(TooltipUtil) == "table" and type(TooltipUtil.SurfaceArgs) == "function" then
                    pcall(TooltipUtil.SurfaceArgs, line)
                end
                local lt = (type(line.leftText) == "string" and not (C and C.IsSecret and C.IsSecret(line.leftText))) and line.leftText or nil
                if (not lt or lt == "") and type(line.args) == "table" then
                    for _, arg in ipairs(line.args) do
                        if type(arg) == "table" and arg.field == "leftText" and type(arg.stringVal) == "string"
                            and not (C and C.IsSecret and C.IsSecret(arg.stringVal)) then
                            lt = arg.stringVal
                        end
                    end
                end
                if lt and lt ~= "" then
                    table.insert(out, { index = i, text = StripColorCodes(lt) })
                end
            end
        end
    end

    if type(C_TooltipInfo) == "table" then
        if bag ~= nil and slot ~= nil and type(C_TooltipInfo.GetBagItem) == "function" then
            local ok, td = pcall(C_TooltipInfo.GetBagItem, bag, slot)
            if ok then collectFromTipData(td) end
        elseif invSlot ~= nil and type(C_TooltipInfo.GetInventoryItem) == "function" then
            local ok, td = pcall(C_TooltipInfo.GetInventoryItem, "player", invSlot)
            if ok then collectFromTipData(td) end
        elseif type(itemLink) == "string" and itemLink ~= "" and type(C_TooltipInfo.GetHyperlink) == "function" then
            local ok, td = pcall(C_TooltipInfo.GetHyperlink, itemLink)
            if ok then collectFromTipData(td) end
        end
    end

    if #out == 0 then
        local tip = GetSpecialtyScanTooltip()
        if tip then
            if tip.SetOwner then pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE") end
            tip:ClearLines()
            local okSet = false
            if bag ~= nil and slot ~= nil and type(tip.SetBagItem) == "function" then
                okSet = pcall(tip.SetBagItem, tip, bag, slot)
            elseif invSlot ~= nil and type(tip.SetInventoryItem) == "function" then
                okSet = pcall(tip.SetInventoryItem, tip, "player", invSlot)
            elseif type(itemLink) == "string" and itemLink ~= "" and type(tip.SetHyperlink) == "function" then
                okSet = pcall(tip.SetHyperlink, tip, itemLink)
            end
            if okSet then
                local nLines = (tip.NumLines and tip:NumLines()) or 0
                for i = 1, nLines do
                    local fs = _G["WOWEngineSpecialtyScanTooltipTextLeft" .. i]
                    local lt = (fs and fs.GetText) and fs:GetText() or nil
                    if type(lt) == "string" and lt ~= "" and not (C and C.IsSecret and C.IsSecret(lt)) then
                        table.insert(out, { index = i, text = StripColorCodes(lt) })
                    end
                end
            end
        end
    end

    return out
end

local function ExtractProfessionBonusFromTooltipLines(lines)
    if type(lines) ~= "table" then return nil end
    for _, rec in ipairs(lines) do
        if (rec.index or 0) >= 2 and type(rec.text) == "string" and rec.text ~= "" then
            local low = string.lower((C and C.Trim and C.Trim(rec.text)) or rec.text)
            -- Never match "Requires Herbalism (150)" or "Requires Fishing (75)" requirement lines!
            local isRequirement = (string.sub(low, 1, 8) == "requires")
            if not isRequirement then
                for _, pat in ipairs(PROF_BONUS_PATTERNS) do
                    if string.find(low, pat.key, 1, true) then
                        -- Match "+5 Herbalism", "Herbalism +2", "Increased Fishing +5", "Increases Mining by 5", "Herbalism 5"
                        local n = string.match(low, "%+(%d+)%s+" .. pat.key)
                            or string.match(low, pat.key .. "%s*%+(%d+)")
                            or string.match(low, "increased%s+" .. pat.key .. "%s*%+?(%d+)")
                            or string.match(low, pat.key .. ".-by%s+(%d+)")
                        if n and tonumber(n) and tonumber(n) > 0 then
                            return pat.tag .. "+" .. tostring(tonumber(n))
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- FU-121: Live Equippable-Gear Speed Bonus Tooltip Scanner (strictly gated behind IsEquippableNonBagGear!)
local function ExtractSpeedBonusFromTooltipLines(lines)
    if type(lines) ~= "table" then return nil end
    for _, rec in ipairs(lines) do
        if (rec.index or 0) >= 2 and type(rec.text) == "string" and rec.text ~= "" then
            local low = string.lower((C and C.Trim and C.Trim(rec.text)) or rec.text)
            local isRequirement = (string.sub(low, 1, 8) == "requires")
            if not isRequirement then
                -- 1. Mount / Riding Speed
                if string.find(low, "mithril spurs", 1, true)
                    or string.find(low, "mount speed", 1, true)
                    or string.find(low, "riding skill", 1, true) then
                    return "Ride+"
                end
                -- 2. Swim Speed
                if string.find(low, "swim speed", 1, true)
                    or string.find(low, "swimming speed", 1, true) then
                    return "Swim+"
                end
                -- 3. Foot / Run / Movement Speed (strictly exclude weapon swing / haste / cast speed!)
                local isCombatHaste = string.find(low, "attack speed", 1, true)
                    or string.find(low, "casting speed", 1, true)
                    or string.find(low, "cast speed", 1, true)
                    or string.find(low, "ranged speed", 1, true)
                if not isCombatHaste then
                    if string.find(low, "minor speed", 1, true)
                        or string.find(low, "movement speed", 1, true)
                        or string.find(low, "running speed", 1, true)
                        or string.find(low, "run speed", 1, true)
                        or string.find(low, "increases speed", 1, true)
                        or string.find(low, "increase your speed", 1, true)
                        or string.find(low, "increases your speed", 1, true)
                        or string.find(low, "boar's speed", 1, true)
                        or string.find(low, "cat's swiftness", 1, true)
                        or string.find(low, "%f[%a]sprint%f[%A]")
                        or low == "speed"
                        or string.match(low, "^%+?%d+%%?%s+speed$") ~= nil
                        or string.match(low, "^speed%s*%+%d+%%?$") ~= nil then
                        return "Speed+"
                    end
                end
            end
        end
    end
    return nil
end

local function IsEquippableNonBagGear(itemLink, numID)
    local _, _, _, _, _, itemType, itemSubType, _, itemEquipLoc, _, _, classID, subClassID = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    if C and type(C.GetItemInfo) == "function" then
        _, _, _, _, _, itemType, itemSubType, _, itemEquipLoc, _, _, classID, subClassID = C.GetItemInfo(itemLink or numID)
    end
    if classID == nil or not itemEquipLoc or itemEquipLoc == "" then
        if C and type(C.GetItemInfoInstant) == "function" then
            local _, instType, instSub, instEquip, _, instClass, instSubClass = C.GetItemInfoInstant(itemLink or numID)
            itemType = itemType or instType
            itemSubType = itemSubType or instSub
            if not itemEquipLoc or itemEquipLoc == "" then itemEquipLoc = instEquip end
            classID = classID or instClass
            subClassID = subClassID or instSubClass
        end
    end
    classID = tonumber(classID)
    subClassID = tonumber(subClassID)
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    if itemEquipLoc == "INVTYPE_BAG" or itemEquipLoc == "INVTYPE_QUIVER" or itemEquipLoc == "INVTYPE_AMMO" then
        return false, classID, subClassID, itemSubType
    end
    if classID == weaponClassID or classID == armorClassID then
        return true, classID, subClassID, itemSubType
    end
    if type(itemEquipLoc) == "string" and string.sub(itemEquipLoc, 1, 8) == "INVTYPE_"
        and itemEquipLoc ~= "INVTYPE_NON_EQUIP" and itemEquipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" then
        return true, classID, subClassID, itemSubType
    end
    return false, classID, subClassID, itemSubType
end

-- Returns: tagString (or nil), source ("custom" | "auto" | "auto_speed" | nil), sig, category ("custom" | "prof" | "speed" | nil)
function SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot)
    local db = EnsureSpecialtyDB()
    if (not itemLink or itemLink == "") and bag ~= nil and slot ~= nil and C and C.GetContainerItemLink then
        itemLink = C.GetContainerItemLink(bag, slot)
    end
    if (not itemLink or itemLink == "") and invSlot ~= nil and type(GetInventoryItemLink) == "function" then
        local okL, eqLink = pcall(GetInventoryItemLink, "player", invSlot)
        if okL and type(eqLink) == "string" then itemLink = eqLink end
    end
    local numID, enchantID, _, sig = SGG:ParseLinkParts(itemLink, itemID)
    if not sig or not numID then
        return nil, nil, nil, nil
    end

    -- 1. Custom User Tag always takes highest priority (unaffected by Speed Bonuses toggle!)
    local customRec = db.specialtyItemTags[sig]
    if type(customRec) == "table" and type(customRec.tag) == "string" and customRec.tag ~= "" then
        return customRec.tag, "custom", sig, "custom"
    elseif type(customRec) == "string" and customRec ~= "" then
        return customRec, "custom", sig, "custom"
    end

    -- 2. User explicit opt-out ([Unprotect Item])
    if db.specialtyItemIgnored[sig] == true then
        return nil, nil, sig, nil
    end

    -- 3A. O(1) Hyperlink Profession enchantID lookup (+2/+5 Herb, +2/+5 Fish, +2/+5 Mine, +5 Skin)
    if enchantID and enchantID > 0 and PROF_ENCHANT_ID_TAGS[enchantID] then
        return PROF_ENCHANT_ID_TAGS[enchantID], "auto", sig, "prof"
    end

    -- 3B. Known Profession Tools, Enchanting Rods, Fishing Poles & Iconic Profession Gear
    if KNOWN_PROF_GEAR_BY_ID[numID] then
        return KNOWN_PROF_GEAR_BY_ID[numID], "auto", sig, "prof"
    end

    local isEquipGear, classID, subClassID, itemSubType = IsEquippableNonBagGear(itemLink, numID)
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    if classID == weaponClassID and (subClassID == 20 or string.lower(tostring(itemSubType or "")) == "fishing poles") then
        local lines = ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
        local tipTag = ExtractProfessionBonusFromTooltipLines(lines)
        return tipTag or "Fish", "auto", sig, "prof"
    end

    local speedEnabled = (db.specialtyProtectSpeedBonuses ~= false)

    -- 3C. O(1) Speed Enchant & Known Speed Gear lookup (when Speed Bonuses filter is enabled)
    if speedEnabled then
        if enchantID and enchantID > 0 and SPEED_ENCHANT_ID_TAGS[enchantID] then
            return SPEED_ENCHANT_ID_TAGS[enchantID], "auto_speed", sig, "speed"
        end
        if KNOWN_SPEED_GEAR_BY_ID[numID] then
            return KNOWN_SPEED_GEAR_BY_ID[numID], "auto_speed", sig, "speed"
        end
    end

    -- 3D. Cached Tooltip Profession & Speed Line Scan (strictly on equippable Weapons/Armor — 0 false positives on potions/food/lures/recipes/mats!)
    if not isEquipGear then
        return nil, nil, sig, nil
    end

    local cached = SGG.autoTagCache[sig]
    if cached == nil then
        local lines = ReadItemTooltipTextLines(bag, slot, invSlot, itemLink)
        if #lines > 0 then
            cached = {
                profTag = ExtractProfessionBonusFromTooltipLines(lines) or false,
                speedTag = ExtractSpeedBonusFromTooltipLines(lines) or false,
            }
            SGG.autoTagCache[sig] = cached
        end
    end

    if type(cached) == "table" then
        if cached.profTag then
            return cached.profTag, "auto", sig, "prof"
        end
        if speedEnabled and cached.speedTag then
            return cached.speedTag, "auto_speed", sig, "speed"
        end
    end

    return nil, nil, sig, nil
end

-- Helper queried by MailRouter.lua and bag/merchant/disenchant guards
function SGG:IsItemProtected(bag, slot, itemLink, itemID, invSlot)
    if not SGG:IsEnabled() then return false, nil, nil, nil, nil end
    local tag, src, sig, cat = SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot)
    if tag and tag ~= "" then
        return true, tag, src, sig, cat
    end
    return false, nil, nil, sig, nil
end

-- ============================================================
-- STATIC POPUP CONFIRMATIONS (SELL, DISENCHANT & BUYBACK RESCUE)
-- ============================================================

if type(StaticPopupDialogs) == "table" then
    StaticPopupDialogs["WOWENGINE_CONFIRM_SPECIALTY_SELL"] = {
        text = "|cffffb300[Specialty Gear Protected]|r\n\n|cffffd100%s|r  |cff10b981[%s]|r\n\nThis item has a |cff10b981Specialty / Profession Tag|r and is protected from accidental vendor sale.\n\nUnlock this item for this merchant visit so you can sell it manually?",
        button1 = "Unlock to Sell",
        button2 = _G.CANCEL or "Cancel",
        OnAccept = function(_, data)
            if type(data) == "table" and data.sig then
                SGG.unlockedSellKeys[data.sig] = true
                if NS and NS.Print then
                    NS:Print(string.format("|cffffd100Specialty Guard Unlocked:|r %s |cff10b981[%s]|r unlocked for this merchant visit — right-click again to sell manually.",
                        tostring(data.name or "Item"), tostring(data.tag or "Specialty")))
                end
                SGG:RefreshAllVisibleBags()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    StaticPopupDialogs["WOWENGINE_CONFIRM_SPECIALTY_DISENCHANT"] = {
        text = "|cffff4444[Specialty Gear — Disenchant Warning]|r\n\n|cffffd100%s|r  |cff10b981[%s]|r\n\nThis item has a |cff10b981Specialty / Profession Tag|r! Disenchanting will destroy it permanently.\n\nUnlock this item for this session so you can cast Disenchant on it manually?",
        button1 = "Unlock to Disenchant",
        button2 = "Keep Protected",
        OnAccept = function(_, data)
            if type(data) == "table" and data.sig then
                SGG.unlockedDisenchantKeys[data.sig] = true
                if NS and NS.Print then
                    NS:Print(string.format("|cffffd100Specialty Disenchant Unlocked:|r %s |cff10b981[%s]|r unlocked for this session — cast Disenchant and click it again.",
                        tostring(data.name or "Item"), tostring(data.tag or "Specialty")))
                end
                SGG:RefreshAllVisibleBags()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    StaticPopupDialogs["WOWENGINE_RESCUE_SOLD_SPECIALTY_ITEM"] = {
        text = "|cffff4444[Protected Specialty Gear Sold!]|r\n\n|cffffd100%s|r  |cff10b981[%s]|r\n\nwas just sold to this vendor! Click |cff00ff88Buy Back Now|r to recover it immediately.",
        button1 = "Buy Back Now",
        button2 = "Leave Sold",
        OnAccept = function(_, data)
            if type(data) == "table" and tonumber(data.buybackIndex) and type(BuybackItem) == "function" then
                pcall(BuybackItem, tonumber(data.buybackIndex))
                if NS and NS.Print then
                    NS:Print(string.format("|cff00ff88Bought back protected specialty item:|r %s |cff10b981[%s]|r!",
                        tostring(data.name or "Item"), tostring(data.tag or "Specialty")))
                end
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

-- ============================================================
-- PASSIVE BAG BADGES + COMBAT-SAFE UIPARENT CONFIRMATION OVERLAYS
-- ============================================================

function SGG:IsMerchantGuardActive()
    if not SGG:IsEnabled() then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    return SGG.isMerchantOpen or SafeIsShown(_G.MerchantFrame)
end

function SGG:IsDisenchantGuardActive()
    if not SGG:IsEnabled() then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if not SGG._deCastArmed then return false end
    if type(SpellIsTargeting) == "function" and not SpellIsTargeting() then
        return false
    end
    return true
end

function SGG:HideAllGuardOverlays()
    for btn, guard in pairs(SGG.activeGuardsByBtn) do
        if guard and guard.Hide then
            guard:Hide()
        end
        SGG.activeGuardsByBtn[btn] = nil
    end
    for _, guard in ipairs(SGG.guardPool) do
        if guard and guard.Hide then
            guard:Hide()
        end
    end
end

local function FormatTagColorHex(tag, src)
    local low = string.lower(tostring(tag or ""))
    if src == "custom" then return "|cff34d399" end
    if string.sub(low, 1, 4) == "herb" then return "|cff10b981" end
    if string.sub(low, 1, 4) == "fish" then return "|cff38bdf8" end
    if string.sub(low, 1, 4) == "mine" then return "|cfff59e0b" end
    if string.sub(low, 1, 4) == "skin" then return "|cfffb923c" end
    if string.sub(low, 1, 4) == "ench" then return "|cffc084fc" end
    if string.sub(low, 1, 4) == "ride" then return "|cfffacc15" end
    if string.sub(low, 1, 5) == "speed" then return "|cff22d3ee" end
    if string.sub(low, 1, 4) == "swim" then return "|cff60a5fa" end
    return "|cff10b981"
end

local function GetOrCreatePassiveSpecialtyBadge(itemBtn)
    if itemBtn._wowEngineSpecialtyBadge then
        return itemBtn._wowEngineSpecialtyBadge
    end
    local badge = CreateFrame("Frame", nil, itemBtn)
    badge:SetSize(34, 12)
    badge:SetPoint("TOPRIGHT", itemBtn, "TOPRIGHT", -1, -1)
    if badge.EnableMouse then badge:EnableMouse(false) end
    if badge.SetFrameLevel and itemBtn.GetFrameLevel then
        pcall(badge.SetFrameLevel, badge, (itemBtn:GetFrameLevel() or 10) + 9)
    end
    local bg = badge:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(badge)
    if bg.SetColorTexture then
        bg:SetColorTexture(0.03, 0.08, 0.14, 0.90)
    end
    local txt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetAllPoints(badge)
    txt:SetJustifyH("CENTER")
    txt:SetJustifyV("MIDDLE")
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    if txt.SetMaxLines then txt:SetMaxLines(1) end
    if txt.SetFont then
        local fp = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        pcall(txt.SetFont, txt, fp, 8, "OUTLINE")
    end
    badge.bg = bg
    badge.txt = txt
    badge:Hide()
    itemBtn._wowEngineSpecialtyBadge = badge
    return badge
end

local function AcquireUIParentGuardOverlay(itemBtn)
    local guard = SGG.activeGuardsByBtn[itemBtn]
    if not guard then
        for _, cand in ipairs(SGG.guardPool) do
            if not cand._inUse then
                guard = cand
                break
            end
        end
        if not guard then
            -- Strictly parented to UIParent (NEVER child of ContainerFrameItemButton -> ZERO secure container taint!)
            guard = CreateFrame("Button", nil, UIParent)
            guard:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local hl = guard:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(guard)
            if hl.SetColorTexture then
                hl:SetColorTexture(0.06, 0.85, 0.55, 0.24)
            end

            guard:SetScript("OnEnter", function(self)
                if not GameTooltip or not self._targetBtn then return end
                GameTooltip:SetOwner(self._targetBtn, "ANCHOR_RIGHT")
                if self._bagID ~= nil and self._slotID ~= nil and type(GameTooltip.SetBagItem) == "function" then
                    pcall(GameTooltip.SetBagItem, GameTooltip, self._bagID, self._slotID)
                elseif self._itemLink and type(GameTooltip.SetHyperlink) == "function" then
                    pcall(GameTooltip.SetHyperlink, GameTooltip, self._itemLink)
                end
                GameTooltip:Show()
            end)
            guard:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            guard:SetScript("OnClick", function(self)
                if InCombatLockdown and InCombatLockdown() then
                    self:Hide()
                    return
                end
                local link = self._itemLink
                -- Pass Ctrl+Alt+Click straight to the Tag Editor dialog!
                if IsControlKeyDown and IsControlKeyDown() and IsAltKeyDown and IsAltKeyDown() then
                    SGG:OpenTagDialog(link, self._itemID, self._itemName)
                    return
                end
                -- Pass Shift+Click straight to Chat Linking!
                if IsModifiedClick and IsModifiedClick("CHATLINK") and link and ChatEdit_InsertLink then
                    pcall(ChatEdit_InsertLink, link)
                    return
                end

                local data = {
                    sig = self._sig,
                    tag = self._tag,
                    name = self._itemName or "Specialty Gear",
                    link = link,
                    bag = self._bagID,
                    slot = self._slotID,
                }

                if SGG:IsDisenchantGuardActive() then
                    if type(StaticPopup_Show) == "function" then
                        StaticPopup_Show("WOWENGINE_CONFIRM_SPECIALTY_DISENCHANT", tostring(data.name), tostring(data.tag), data)
                    end
                    return
                end

                if SGG:IsMerchantGuardActive() then
                    if type(StaticPopup_Show) == "function" then
                        StaticPopup_Show("WOWENGINE_CONFIRM_SPECIALTY_SELL", tostring(data.name), tostring(data.tag), data)
                    end
                    return
                end

                self:Hide()
            end)

            table.insert(SGG.guardPool, guard)
        end
        guard._inUse = true
        SGG.activeGuardsByBtn[itemBtn] = guard
    end

    guard:ClearAllPoints()
    guard:SetAllPoints(itemBtn)
    if itemBtn.GetFrameStrata and guard.SetFrameStrata then
        local okS, st = pcall(itemBtn.GetFrameStrata, itemBtn)
        if okS and type(st) == "string" and st ~= "" then
            pcall(guard.SetFrameStrata, guard, st)
        end
    end
    if itemBtn.GetFrameLevel and guard.SetFrameLevel then
        local okL, lvl = pcall(itemBtn.GetFrameLevel, itemBtn)
        if okL and type(lvl) == "number" then
            pcall(guard.SetFrameLevel, guard, lvl + 15)
        end
    end
    return guard
end

local function ReleaseGuardForBtn(itemBtn)
    local g = SGG.activeGuardsByBtn[itemBtn]
    if g then
        g._inUse = false
        g._targetBtn = nil
        g:Hide()
        SGG.activeGuardsByBtn[itemBtn] = nil
    end
end

local function ResolveBagAndSlotFromButton(btn, fallbackBagID)
    if type(btn) ~= "table" then return nil, nil end
    if type(btn.GetBagID) == "function" and type(btn.GetID) == "function" then
        local okB, b = pcall(btn.GetBagID, btn)
        local okS, s = pcall(btn.GetID, btn)
        if okB and okS and type(b) == "number" and type(s) == "number" and s > 0 then
            return b, s
        end
    end
    local slotID = (type(btn.GetID) == "function") and select(2, pcall(btn.GetID, btn)) or nil
    if type(slotID) ~= "number" or slotID <= 0 then
        return nil, nil
    end
    if type(fallbackBagID) == "number" then
        return fallbackBagID, slotID
    end
    local parent = (type(btn.GetParent) == "function") and select(2, pcall(btn.GetParent, btn)) or nil
    if type(parent) == "table" and type(parent.GetID) == "function" then
        local okP, pb = pcall(parent.GetID, parent)
        if okP and type(pb) == "number" then
            return pb, slotID
        end
    end
    return nil, nil
end

function SGG:UpdateBagButtonSpecialty(itemBtn, fallbackBagID)
    if type(itemBtn) ~= "table" or SafeIsForbiddenFrame(itemBtn) or not SafeIsShown(itemBtn) then
        if type(itemBtn) == "table" then
            if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
            ReleaseGuardForBtn(itemBtn)
        end
        return
    end

    local bagID, slotID = ResolveBagAndSlotFromButton(itemBtn, fallbackBagID)
    if bagID == nil or slotID == nil or slotID <= 0 then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        ReleaseGuardForBtn(itemBtn)
        return
    end

    local link = C and C.GetContainerItemLink and C.GetContainerItemLink(bagID, slotID) or nil
    if not link then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        ReleaseGuardForBtn(itemBtn)
        return
    end

    local itemID = (C and C.GetContainerItemID and C.GetContainerItemID(bagID, slotID))
        or (C and C.ExtractItemID and C.ExtractItemID(link))
        or nil
    local tag, src, sig = SGG:ResolveItemSpecialty(bagID, slotID, link, itemID, nil)

    if not tag or tag == "" then
        if itemBtn._wowEngineSpecialtyBadge then itemBtn._wowEngineSpecialtyBadge:Hide() end
        ReleaseGuardForBtn(itemBtn)
        return
    end

    -- 1. Always render passive corner tag badge (Herb+2, Fish+5, etc.) when tagged
    local badge = GetOrCreatePassiveSpecialtyBadge(itemBtn)
    local shortDisp = string.sub(tag, 1, 7)
    local w = math.max(26, math.min(40, #shortDisp * 5 + 6))
    badge:SetWidth(w)
    badge.txt:SetText(FormatTagColorHex(tag, src) .. shortDisp .. "|r")
    if not SGG:IsEnabled() then
        badge:SetAlpha(0.55)
    else
        badge:SetAlpha(1.0)
    end
    badge:Show()

    -- 2. Click-intercept confirmation guard ONLY out of combat while Vendor OR Disenchant targeting is active!
    local deActive = SGG:IsDisenchantGuardActive()
    local merchActive = SGG:IsMerchantGuardActive()
    local isPlayerBag = (bagID >= 0 and bagID <= 5)

    local needGuard = false
    if isPlayerBag and SGG:IsEnabled() and not (InCombatLockdown and InCombatLockdown()) then
        if deActive and not SGG.unlockedDisenchantKeys[sig] then
            needGuard = true
        elseif merchActive and not SGG.unlockedSellKeys[sig] then
            needGuard = true
        end
    end

    if needGuard then
        local guard = AcquireUIParentGuardOverlay(itemBtn)
        guard._targetBtn = itemBtn
        guard._bagID = bagID
        guard._slotID = slotID
        guard._itemID = itemID
        guard._itemLink = link
        guard._itemName = (C and C.ExtractItemName and C.ExtractItemName(link)) or ("Item #" .. tostring(itemID or ""))
        guard._tag = tag
        guard._sig = sig
        guard:Show()
    else
        ReleaseGuardForBtn(itemBtn)
    end
end

local function RefreshContainerFrameSpecialty(cf, forcedBagID)
    if type(cf) ~= "table" or SafeIsForbiddenFrame(cf) or not SafeIsShown(cf) then return end
    local cfBagID = forcedBagID
    if cfBagID == nil and type(cf.GetID) == "function" and cf ~= _G.ContainerFrameCombinedBags then
        local ok, id = pcall(cf.GetID, cf)
        if ok and type(id) == "number" then cfBagID = id end
    end

    if type(cf.EnumerateValidItems) == "function" then
        local ok, iter, state, init = pcall(cf.EnumerateValidItems, cf)
        if ok and type(iter) == "function" then
            local any = false
            for _, btn in iter, state, init do
                if btn then
                    any = true
                    SGG:UpdateBagButtonSpecialty(btn, cfBagID)
                end
            end
            if any then return end
        end
    end

    if type(cf.Items) == "table" and #cf.Items > 0 then
        for _, btn in ipairs(cf.Items) do
            SGG:UpdateBagButtonSpecialty(btn, cfBagID)
        end
        return
    end

    local cfName = (type(cf.GetName) == "function") and cf:GetName() or nil
    if cfName then
        local size = tonumber(cf.size) or 36
        for i = 1, math.min(size, 36) do
            local btn = _G[cfName .. "Item" .. i]
            if btn then
                SGG:UpdateBagButtonSpecialty(btn, cfBagID)
            end
        end
    end
end

function SGG:RefreshAllVisibleBags()
    if InCombatLockdown and InCombatLockdown() then
        SGG:HideAllGuardOverlays()
    else
        -- Release any guards whose target buttons hid
        for btn in pairs(SGG.activeGuardsByBtn) do
            if not SafeIsShown(btn) then
                ReleaseGuardForBtn(btn)
            end
        end
    end

    for i = 1, 13 do
        local cf = _G["ContainerFrame" .. i]
        if cf and SafeIsShown(cf) then
            pcall(RefreshContainerFrameSpecialty, cf, nil)
        end
    end
    if _G.ContainerFrameCombinedBags and SafeIsShown(_G.ContainerFrameCombinedBags) then
        pcall(RefreshContainerFrameSpecialty, _G.ContainerFrameCombinedBags, nil)
    end
    if _G.BankFrame and SafeIsShown(_G.BankFrame) then
        local baseBankID = (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
        for slot = 1, 48 do
            local bBtn = _G["BankFrameItem" .. slot]
            if bBtn and SafeIsShown(bBtn) then
                pcall(SGG.UpdateBagButtonSpecialty, SGG, bBtn, baseBankID)
            end
        end
    end
end

function SGG:ScheduleRefresh()
    if SGG._refreshPending then return end
    SGG._refreshPending = true
    local function run()
        SGG._refreshPending = false
        SGG:RefreshAllVisibleBags()
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0.05, run)
    else
        run()
    end
end

-- ============================================================
-- 3RD-PARTY BAG ADDON BUYBACK RESCUE & TOOLTIP POST-CALL
-- ============================================================

function SGG:SnapshotBuybackList()
    local map = {}
    if type(GetNumBuybackItems) == "function" and type(GetBuybackItemLink) == "function" then
        local okN, n = pcall(GetNumBuybackItems)
        if okN and type(n) == "number" and n > 0 then
            for i = 1, n do
                local okL, link = pcall(GetBuybackItemLink, i)
                if okL and type(link) == "string" and link ~= "" then
                    map[i] = link
                end
            end
        end
    end
    SGG.knownBuybackLinks = map
end

function SGG:CheckBuybackForProtectedSale()
    if not SGG:IsEnabled() or not SGG:IsMerchantGuardActive() then return end
    if type(GetNumBuybackItems) ~= "function" or type(GetBuybackItemLink) ~= "function" then return end
    local okN, n = pcall(GetNumBuybackItems)
    if not okN or type(n) ~= "number" or n <= 0 then
        SGG.knownBuybackLinks = {}
        return
    end

    local prevLast = SGG.knownBuybackLinks[n]
    local okL, newestLink = pcall(GetBuybackItemLink, n)
    SGG:SnapshotBuybackList()
    if not okL or type(newestLink) ~= "string" or newestLink == "" or newestLink == prevLast then
        return
    end

    local tag, _, sig = SGG:ResolveItemSpecialty(nil, nil, newestLink, nil, nil)
    if tag and sig and not SGG.unlockedSellKeys[sig] then
        local nm = (C and C.ExtractItemName and C.ExtractItemName(newestLink)) or "Specialty Gear"
        if type(StaticPopup_Show) == "function" then
            StaticPopup_Show("WOWENGINE_RESCUE_SOLD_SPECIALTY_ITEM", tostring(nm), tostring(tag), {
                buybackIndex = n,
                name = nm,
                tag = tag,
                sig = sig,
            })
        end
    end
end

local function TooltipHasNeedle(tooltip, needle)
    if type(tooltip) ~= "table" or type(tooltip.NumLines) ~= "function" then return false end
    local tName = (type(tooltip.GetName) == "function") and tooltip:GetName() or nil
    if not tName then return false end
    local n = tooltip:NumLines() or 0
    for i = 1, n do
        local left = _G[tName .. "TextLeft" .. i]
        local txt = (left and left.GetText) and left:GetText() or nil
        if type(txt) == "string" and not (C and C.IsSecret and C.IsSecret(txt)) and string.find(txt, needle, 1, true) then
            return true
        end
    end
    return false
end

function SGG:AppendSpecialtyTooltipLine(tooltip, bag, slot, invSlot, itemLink, itemID)
    if type(tooltip) ~= "table" or type(tooltip.AddLine) ~= "function" then return end
    if TooltipHasNeedle(tooltip, "WOWEngine Specialty") then return end

    if not itemLink and type(tooltip.GetItem) == "function" then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok and type(link) == "string" then
            itemLink = link
        end
    end

    local tag, src = SGG:ResolveItemSpecialty(bag, slot, itemLink, itemID, invSlot)
    if not tag or tag == "" then return end

    local srcLabel = (src == "custom") and "Custom Tag" or ((src == "auto_speed") and "Auto Speed Bonus" or "Auto-Tagged")
    if SGG:IsEnabled() then
        tooltip:AddLine(
            string.format("|cff10b981WOWEngine Specialty [%s]|r |cffaaaaaa(%s — Prompts before Sell/Disenchant; Ctrl+Alt+Click to edit)|r",
                tostring(tag), srcLabel),
            0.2, 0.95, 0.65, true
        )
    else
        tooltip:AddLine(
            string.format("|cff888888WOWEngine Specialty [%s] (Sell/DE prompt disabled in /he specialty)|r", tostring(tag)),
            0.65, 0.65, 0.65, true
        )
    end
    if type(tooltip.Show) == "function" then
        pcall(tooltip.Show, tooltip)
    end
end

-- ============================================================
-- SPECIALTY TAG EDITOR DIALOG & /he specialty MANAGER WINDOW
-- ============================================================

function SGG:OpenTagDialog(itemLink, itemID, itemNameOpt)
    local numID, _, _, sig = SGG:ParseLinkParts(itemLink, itemID)
    if not sig then
        if NS and NS.Print then NS:Print("|cffff5555Could not read item signature to tag.|r") end
        return
    end

    if not SGG.tagDialog then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local d = CreateFrame("Frame", "WOWEngineSpecialtyTagDialog", UIParent, template)
        d:SetSize(412, 246)
        d:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        d:SetFrameStrata("FULLSCREEN_DIALOG")
        d:SetFrameLevel(160)
        d:SetToplevel(true)
        d:SetClampedToScreen(true)
        d:EnableMouse(true)
        d:SetMovable(true)
        d:RegisterForDrag("LeftButton")
        d:SetScript("OnDragStart", function(self) self:StartMoving() end)
        d:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

        if type(UISpecialFrames) == "table" then
            table.insert(UISpecialFrames, "WOWEngineSpecialtyTagDialog")
        end

        local hdrBg = d:CreateTexture(nil, "BACKGROUND", nil, 1)
        hdrBg:SetPoint("TOPLEFT", d, "TOPLEFT", 4, -4)
        hdrBg:SetPoint("TOPRIGHT", d, "TOPRIGHT", -4, -4)
        hdrBg:SetHeight(32)
        if hdrBg.SetColorTexture then hdrBg:SetColorTexture(0.06, 0.16, 0.34, 0.98) end

        local titleFS = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        titleFS:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -12)
        titleFS:SetPoint("RIGHT", d, "TOPRIGHT", -40, -12)
        titleFS:SetJustifyH("LEFT")
        titleFS:SetText("|cff00aeffWOWEngine|r Set Specialty Gear Tag")
        d.titleFS = titleFS

        local closeBtn = CreateFrame("Button", nil, d, "UIPanelCloseButton")
        closeBtn:SetSize(24, 24)
        closeBtn:SetPoint("TOPRIGHT", d, "TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() d:Hide() end)

        local itemFS = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        itemFS:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -44)
        itemFS:SetPoint("RIGHT", d, "RIGHT", -14, 0)
        itemFS:SetJustifyH("LEFT")
        if itemFS.SetWordWrap then itemFS:SetWordWrap(false) end
        if itemFS.SetMaxLines then itemFS:SetMaxLines(1) end
        d.itemFS = itemFS

        -- EditBox wrapper (y = -68, h = 26)
        local ebWrap = CreateFrame("Frame", nil, d, template)
        ebWrap:SetSize(384, 26)
        ebWrap:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -68)

        local eb = CreateFrame("EditBox", "WOWEngineSpecialtyTagEditBox", ebWrap)
        eb:SetPoint("TOPLEFT", ebWrap, "TOPLEFT", 8, -3)
        eb:SetPoint("BOTTOMRIGHT", ebWrap, "BOTTOMRIGHT", -8, 3)
        eb:SetAutoFocus(false)
        if eb.SetMaxLetters then eb:SetMaxLetters(14) end
        if eb.SetFontObject then
            eb:SetFontObject("ChatFontNormal")
        elseif eb.SetFont and STANDARD_TEXT_FONT then
            eb:SetFont(STANDARD_TEXT_FONT, 12, "")
        end
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); d:Hide() end)
        eb:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            if d.saveBtn and d.saveBtn:GetScript("OnClick") then
                d.saveBtn:GetScript("OnClick")(d.saveBtn)
            end
        end)
        d.editBox = eb

        -- 10 Quick Preset Tag Pills (2 rows x 5 cols: 5 x 73 + 4 x 5 = 385px; y = -102 and -128)
        d.presetBtns = {}
        for idx, pTag in ipairs(SGG.PRESET_TAGS) do
            local r = math.floor((idx - 1) / 5)
            local c = (idx - 1) % 5
            local pb = CreateFrame("Button", "WOWEngineSpecialtyPresetBtn" .. idx, d, "UIPanelButtonTemplate")
            pb:SetSize(73, 22)
            pb:SetPoint("TOPLEFT", d, "TOPLEFT", 14 + c * 78, -104 - r * 26)
            FitSingleLineBtn(pb, pTag)
            pb:SetScript("OnClick", function()
                eb:SetText(pTag)
            end)
            d.presetBtns[idx] = pb
        end

        -- Bottom Action Row (y = -196, h = 26; 124 + 6 + 124 + 6 + 124 = 384px)
        local saveBtn = CreateFrame("Button", "WOWEngineSpecialtySaveTagBtn", d, "UIPanelButtonTemplate")
        saveBtn:SetSize(124, 26)
        saveBtn:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -196)
        FitSingleLineBtn(saveBtn, "Save Tag")
        saveBtn:SetScript("OnClick", function()
            local txt = (C and C.Trim and C.Trim(eb:GetText() or "")) or ""
            if txt == "" then
                SGG:ClearCustomTag(d._itemLink, d._itemID, false)
            else
                SGG:SetCustomTag(d._itemLink, d._itemID, txt, d._itemName)
                if NS and NS.Print then
                    NS:Print(string.format("Tagged |cffffd100%s|r as |cff10b981[%s]|r (protected from Vendor Sell & Disenchant).",
                        tostring(d._itemName or "Item"), txt))
                end
            end
            d:Hide()
        end)
        d.saveBtn = saveBtn

        local unprotectBtn = CreateFrame("Button", "WOWEngineSpecialtyUnprotectBtn", d, "UIPanelButtonTemplate")
        unprotectBtn:SetSize(124, 26)
        unprotectBtn:SetPoint("LEFT", saveBtn, "RIGHT", 6, 0)
        FitSingleLineBtn(unprotectBtn, "Unprotect Item")
        unprotectBtn:SetScript("OnClick", function()
            SGG:ClearCustomTag(d._itemLink, d._itemID, true)
            if NS and NS.Print then
                NS:Print(string.format("Removed specialty protection for |cffffd100%s|r.", tostring(d._itemName or "Item")))
            end
            d:Hide()
        end)
        d.unprotectBtn = unprotectBtn

        local cancelBtn = CreateFrame("Button", "WOWEngineSpecialtyCancelBtn", d, "UIPanelButtonTemplate")
        cancelBtn:SetSize(124, 26)
        cancelBtn:SetPoint("LEFT", unprotectBtn, "RIGHT", 6, 0)
        FitSingleLineBtn(cancelBtn, "Cancel")
        cancelBtn:SetScript("OnClick", function() d:Hide() end)

        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(d, {
                kind = "window",
                headerBg = hdrBg,
                headerHeight = 32,
                closeBtn = closeBtn,
                titleFS = titleFS,
                subPanels = { ebWrap },
            })
        end

        SGG.tagDialog = d
    end

    local d = SGG.tagDialog
    local nm = itemNameOpt or (itemLink and C and C.ExtractItemName and C.ExtractItemName(itemLink)) or ("Item #" .. tostring(numID))
    local curTag = SGG:ResolveItemSpecialty(nil, nil, itemLink, numID, nil)
    d._itemLink = itemLink
    d._itemID = numID
    d._itemName = nm
    d.itemFS:SetText("Item: " .. tostring(itemLink or ("|cffffd100" .. nm .. "|r")))
    d.editBox:SetText(curTag or "Herb+2")
    d:Show()
    if d.Raise then pcall(d.Raise, d) end
end

function SGG:CollectGearRosterForManager()
    local rows = {}
    local seenSig = {}

    local function consider(link, itemID, locLabel, bag, slot, invSlot)
        if not link and not itemID then return end
        local numID, _, _, sig = SGG:ParseLinkParts(link, itemID)
        if not sig or seenSig[sig] then return end
        local tag, src, _, cat = SGG:ResolveItemSpecialty(bag, slot, link, numID, invSlot)
        local isEquip = IsEquippableNonBagGear(link, numID)
        if not tag and not isEquip then return end
        seenSig[sig] = true
        local nm = (link and C and C.ExtractItemName and C.ExtractItemName(link)) or ("Item #" .. tostring(numID))
        table.insert(rows, {
            sig = sig,
            itemID = numID,
            link = link,
            name = nm,
            tag = tag,
            source = src,
            category = cat,
            loc = locLabel,
        })
    end

    -- 1. Equipped slots (1..18)
    if type(GetInventoryItemLink) == "function" then
        for inv = 1, 18 do
            local okL, eqLink = pcall(GetInventoryItemLink, "player", inv)
            if okL and type(eqLink) == "string" and eqLink ~= "" then
                consider(eqLink, nil, "Equipped", nil, nil, inv)
            end
        end
    end

    -- 2. Player bags (0..5)
    if C and type(C.GetContainerNumSlots) == "function" and type(C.GetContainerItemLink) == "function" then
        for bag = 0, 5 do
            local nSlots = C.GetContainerNumSlots(bag) or 0
            for slot = 1, nSlots do
                local link = C.GetContainerItemLink(bag, slot)
                if link then
                    consider(link, nil, string.format("Bag %d:%d", bag, slot), bag, slot, nil)
                end
            end
        end
    end

    -- 3. Saved custom tags not currently in bags/equipped
    local db = EnsureSpecialtyDB()
    for sig, rec in pairs(db.specialtyItemTags) do
        if not seenSig[sig] and type(rec) == "table" and type(rec.tag) == "string" and rec.tag ~= "" then
            seenSig[sig] = true
            table.insert(rows, {
                sig = sig,
                itemID = rec.itemID,
                link = rec.link,
                name = rec.name or sig,
                tag = rec.tag,
                source = "custom",
                category = "custom",
                loc = "Saved Rule",
            })
        end
    end

    table.sort(rows, function(a, b)
        local ap = (a.tag ~= nil) and 0 or 1
        local bp = (b.tag ~= nil) and 0 or 1
        if ap ~= bp then return ap < bp end
        return string.lower(tostring(a.name)) < string.lower(tostring(b.name))
    end)

    return rows
end

local MANAGER_VISIBLE_ROWS = 9

local MANAGER_FILTER_CATEGORIES = {
    { key = "all",    label = "All",         btnName = "WOWEngineSpecialtyCatAllBtn",    width = 131 },
    { key = "prof",   label = "Professions", btnName = "WOWEngineSpecialtyCatProfBtn",   width = 134 },
    { key = "speed",  label = "Speed",       btnName = "WOWEngineSpecialtyCatSpeedBtn",  width = 131 },
    { key = "custom", label = "Custom",      btnName = "WOWEngineSpecialtyCatCustomBtn", width = 134 },
}

function SGG:GetManagerFilteredRows()
    local f = SGG:CreateManagerWindow()
    local allRows = SGG:CollectGearRosterForManager()
    local counts = { all = 0, prof = 0, speed = 0, custom = 0, untagged = 0 }
    for _, r in ipairs(allRows) do
        if r.tag ~= nil and r.tag ~= "" then
            if r.category == "speed" then
                counts.speed = counts.speed + 1
            elseif r.category == "custom" then
                counts.custom = counts.custom + 1
            else
                counts.prof = counts.prof + 1
            end
            counts.all = counts.all + 1
        else
            counts.untagged = counts.untagged + 1
        end
    end

    local activeCat = f.activeCategory or "all"
    local filtered = {}
    for _, r in ipairs(allRows) do
        local isTagged = (r.tag ~= nil and r.tag ~= "")
        if activeCat == "prof" then
            if isTagged and r.category == "prof" then table.insert(filtered, r) end
        elseif activeCat == "speed" then
            if isTagged and r.category == "speed" then table.insert(filtered, r) end
        elseif activeCat == "custom" then
            if isTagged and r.category == "custom" then table.insert(filtered, r) end
        else
            if isTagged or f.showUntagged then
                table.insert(filtered, r)
            end
        end
    end
    return filtered, counts, allRows
end

function SGG:SetManagerCategoryFilter(catKey)
    local f = SGG:CreateManagerWindow()
    local valid = (catKey == "all" or catKey == "prof" or catKey == "speed" or catKey == "custom") and catKey or "all"
    f.activeCategory = valid
    f.rowOffset = 0
    SGG:RefreshManagerUI()
    return valid
end

function SGG:CreateManagerWindow()
    if SGG.managerFrame then return SGG.managerFrame end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineSpecialtyManagerFrame", UIParent, template)
    _G.WOWEngineSpecialtyGuardFrame = f
    f:SetSize(580, 480)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(115)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "WOWEngineSpecialtyManagerFrame")
    end

    local hdrBg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    hdrBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    hdrBg:SetHeight(36)
    if hdrBg.SetColorTexture then hdrBg:SetColorTexture(0.06, 0.16, 0.34, 0.98) end

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    titleFS:SetPoint("RIGHT", f, "TOPRIGHT", -44, -14)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetText("|cff00aeffWOWEngine|r Specialty Gear Tag & Sell/DE Guard")
    f.titleFS = titleFS

    local closeBtn = CreateFrame("Button", "WOWEngineSpecialtyMgrCloseBtn", f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- Toolbar Row 1: Master Guard Toggle + [x] Speed Bonuses + Untagged Toggle + Re-Lock (y = -52, h = 24; x = 16..564)
    local toggleGuardBtn = CreateFrame("Button", "WOWEngineSpecialtyToggleBtn", f, "UIPanelButtonTemplate")
    toggleGuardBtn:SetSize(182, 24)
    toggleGuardBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -52)
    toggleGuardBtn:SetScript("OnClick", function()
        SGG:SetEnabled(not SGG:IsEnabled(), true)
    end)
    f.toggleGuardBtn = toggleGuardBtn

    local speedCB = CreateFrame("CheckButton", "WOWEngineSpecialtySpeedCB", f, "UICheckButtonTemplate")
    speedCB:SetSize(22, 22)
    speedCB:SetPoint("TOPLEFT", f, "TOPLEFT", 206, -53)
    local builtInTxt = _G["WOWEngineSpecialtySpeedCBText"] or speedCB.Text
    if builtInTxt and builtInTxt.SetText then builtInTxt:SetText("") end
    local speedLbl = speedCB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    speedLbl:SetPoint("LEFT", speedCB, "RIGHT", 4, 0)
    speedLbl:SetText("Speed Bonuses")
    if speedLbl.SetWordWrap then speedLbl:SetWordWrap(false) end
    if speedLbl.SetMaxLines then speedLbl:SetMaxLines(1) end
    if speedCB.SetHitRectInsets then
        pcall(speedCB.SetHitRectInsets, speedCB, 0, -94, 0, 0)
    end
    speedCB:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Include Speed Bonuses", 1.0, 0.85, 0.1)
        GameTooltip:AddLine("Automatically protects Movement Speed (Minor Speed, Nifty Stopwatch, Rocket Boots, Runeblade, AB Boots), Mount Speed (Mithril Spurs, Riding Skill, Carrot on a Stick) & Swim Speed (Azure Silk Belt, Hydrocane) gear from Vendor Sell, Disenchant & BoE Auto-Mail.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    speedCB:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    speedCB:SetScript("OnClick", function(self)
        SGG:SetSpeedBonusesEnabled(self:GetChecked() and true or false, true)
    end)
    f.speedBonusesCB = speedCB
    f.speedBonusesLbl = speedLbl

    local filterBtn = CreateFrame("Button", "WOWEngineSpecialtyFilterBtn", f, "UIPanelButtonTemplate")
    filterBtn:SetSize(116, 24)
    filterBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 330, -52)
    f.showUntagged = false
    filterBtn:SetScript("OnClick", function()
        f.showUntagged = not f.showUntagged
        if f.showUntagged then
            f.activeCategory = "all"
        end
        f.rowOffset = 0
        SGG:RefreshManagerUI()
    end)
    f.filterBtn = filterBtn

    local resetUnlocksBtn = CreateFrame("Button", "WOWEngineSpecialtyRelockBtn", f, "UIPanelButtonTemplate")
    resetUnlocksBtn:SetSize(112, 24)
    resetUnlocksBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 452, -52)
    FitSingleLineBtn(resetUnlocksBtn, "Re-Lock Session")
    resetUnlocksBtn:SetScript("OnClick", function()
        SGG.unlockedSellKeys = {}
        SGG.unlockedDisenchantKeys = {}
        SGG:RefreshAllVisibleBags()
        if NS and NS.Print then NS:Print("|cff00ff88Re-locked all session-unlocked specialty gear items.|r") end
    end)

    -- Category Filter Bar Row 2: [All] | [Professions] | [Speed] | [Custom] (y = -82, h = 22; 131 + 6 + 134 + 6 + 131 + 6 + 134 = 548px)
    f.activeCategory = "all"
    f.categoryBtns = {}
    local catX = 16
    for idx, cDef in ipairs(MANAGER_FILTER_CATEGORIES) do
        local cb = CreateFrame("Button", cDef.btnName, f, "UIPanelButtonTemplate")
        cb:SetSize(cDef.width, 22)
        cb:SetPoint("TOPLEFT", f, "TOPLEFT", catX, -82)
        cb._catKey = cDef.key
        cb._baseLabel = cDef.label
        cb:SetScript("OnClick", function()
            SGG:SetManagerCategoryFilter(cDef.key)
        end)
        f.categoryBtns[idx] = cb
        f.categoryBtns[cDef.key] = cb
        catX = catX + cDef.width + 6
    end

    -- List Panel (x = 16, y = -112, w = 548, h = 320)
    local listPanel = CreateFrame("Frame", "WOWEngineSpecialtyListPanel", f, template)
    listPanel:SetSize(548, 320)
    listPanel:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -112)
    listPanel:EnableMouseWheel(true)
    f.rowOffset = 0
    listPanel:SetScript("OnMouseWheel", function(_, delta)
        f.rowOffset = math.max(0, (f.rowOffset or 0) - (delta > 0 and 2 or -2))
        SGG:RefreshManagerUI()
    end)
    f.listPanel = listPanel

    f.rows = {}
    for i = 1, MANAGER_VISIBLE_ROWS do
        local row = CreateFrame("Frame", nil, listPanel)
        row:SetSize(528, 30)
        row:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 10, -10 - (i - 1) * 33)

        local nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameFS:SetPoint("LEFT", row, "LEFT", 4, 0)
        nameFS:SetWidth(242)
        nameFS:SetJustifyH("LEFT")
        if nameFS.SetWordWrap then nameFS:SetWordWrap(false) end
        if nameFS.SetMaxLines then nameFS:SetMaxLines(1) end
        row.nameFS = nameFS

        local statusFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusFS:SetPoint("LEFT", nameFS, "RIGHT", 6, 0)
        statusFS:SetWidth(132)
        statusFS:SetJustifyH("LEFT")
        if statusFS.SetWordWrap then statusFS:SetWordWrap(false) end
        if statusFS.SetMaxLines then statusFS:SetMaxLines(1) end
        row.statusFS = statusFS

        local editBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        editBtn:SetSize(74, 22)
        editBtn:SetPoint("LEFT", statusFS, "RIGHT", 6, 0)
        row.editBtn = editBtn

        local clearBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        clearBtn:SetSize(56, 22)
        clearBtn:SetPoint("LEFT", editBtn, "RIGHT", 4, 0)
        FitSingleLineBtn(clearBtn, "Clear")
        row.clearBtn = clearBtn

        f.rows[i] = row
    end

    -- Footer Navigation & Hint (y = -442, h = 22)
    local prevBtn = CreateFrame("Button", "WOWEngineSpecialtyPrevBtn", f, "UIPanelButtonTemplate")
    prevBtn:SetSize(64, 22)
    prevBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -442)
    FitSingleLineBtn(prevBtn, "< Prev")
    prevBtn:SetScript("OnClick", function()
        f.rowOffset = math.max(0, (f.rowOffset or 0) - MANAGER_VISIBLE_ROWS)
        SGG:RefreshManagerUI()
    end)
    f.prevBtn = prevBtn

    local nextBtn = CreateFrame("Button", "WOWEngineSpecialtyNextBtn", f, "UIPanelButtonTemplate")
    nextBtn:SetSize(64, 22)
    nextBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -442)
    FitSingleLineBtn(nextBtn, "Next >")
    nextBtn:SetScript("OnClick", function()
        f.rowOffset = (f.rowOffset or 0) + MANAGER_VISIBLE_ROWS
        SGG:RefreshManagerUI()
    end)
    f.nextBtn = nextBtn

    local hintFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hintFS:SetPoint("LEFT", prevBtn, "RIGHT", 8, 0)
    hintFS:SetPoint("RIGHT", nextBtn, "LEFT", -8, 0)
    hintFS:SetJustifyH("CENTER")
    if hintFS.SetWordWrap then hintFS:SetWordWrap(false) end
    if hintFS.SetMaxLines then hintFS:SetMaxLines(1) end
    hintFS:SetText("|cffbbbbbbCtrl+Alt+Click any item in your bags to set or edit its Specialty Tag!|r")
    f.hintFS = hintFS

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = hdrBg,
            headerHeight = 36,
            closeBtn = closeBtn,
            titleFS = titleFS,
            subPanels = { listPanel },
        })
    end

    f:SetScript("OnShow", function()
        SGG:RefreshManagerUI()
    end)

    SGG.managerFrame = f
    SGG.guardFrame = f
    return f
end

function SGG:RefreshManagerUI()
    local f = SGG:CreateManagerWindow()
    if SGG:IsEnabled() then
        FitSingleLineBtn(f.toggleGuardBtn, "|cff00ff88Guard: ON (Prompt Sell/DE)|r")
    else
        FitSingleLineBtn(f.toggleGuardBtn, "|cffff9900Guard: OFF (Disabled)|r")
    end
    if f.speedBonusesCB then
        f.speedBonusesCB:SetChecked(SGG:IsSpeedBonusesEnabled())
    end
    if f.showUntagged then
        FitSingleLineBtn(f.filterBtn, "|cff00ff88Untagged: ON|r")
    else
        FitSingleLineBtn(f.filterBtn, "Untagged: OFF")
    end

    local filtered, counts = SGG:GetManagerFilteredRows()
    local activeCat = f.activeCategory or "all"
    for _, cDef in ipairs(MANAGER_FILTER_CATEGORIES) do
        local cb = f.categoryBtns and f.categoryBtns[cDef.key]
        if cb then
            local n = counts[cDef.key] or 0
            if cDef.key == "all" and f.showUntagged then
                n = (counts.all or 0) + (counts.untagged or 0)
            end
            local rawTxt = string.format("%s (%d)", cDef.label, n)
            if activeCat == cDef.key then
                FitSingleLineBtn(cb, "|cffffd100" .. rawTxt .. "|r")
            else
                FitSingleLineBtn(cb, "|cffcccccc" .. rawTxt .. "|r")
            end
        end
    end

    local maxOff = math.max(0, #filtered - MANAGER_VISIBLE_ROWS)
    if (f.rowOffset or 0) > maxOff then f.rowOffset = maxOff end
    if (f.rowOffset or 0) < 0 then f.rowOffset = 0 end

    for i = 1, MANAGER_VISIBLE_ROWS do
        local rowUI = f.rows[i]
        local rec = filtered[(f.rowOffset or 0) + i]
        if rec then
            rowUI.nameFS:SetText(string.format("%s |cff888888(%s)|r", tostring(rec.link or ("|cffffd100" .. tostring(rec.name) .. "|r")), tostring(rec.loc)))
            if rec.tag and rec.tag ~= "" then
                local srcShort = (rec.source == "custom") and "Custom" or ((rec.source == "auto_speed") and "Speed" or "Auto")
                rowUI.statusFS:SetText(string.format("%s[%s]|r |cffaaaaaa(%s)|r", FormatTagColorHex(rec.tag, rec.source), tostring(rec.tag), srcShort))
                FitSingleLineBtn(rowUI.editBtn, "Edit Tag")
                rowUI.clearBtn:Show()
            else
                rowUI.statusFS:SetText("|cff777777Untagged|r")
                FitSingleLineBtn(rowUI.editBtn, "+ Tag")
                rowUI.clearBtn:Hide()
            end
            rowUI.editBtn:SetScript("OnClick", function()
                SGG:OpenTagDialog(rec.link, rec.itemID, rec.name)
            end)
            rowUI.clearBtn:SetScript("OnClick", function()
                SGG:ClearCustomTag(rec.link, rec.itemID, rec.source ~= "custom")
            end)
            rowUI:Show()
        else
            rowUI:Hide()
        end
    end

    f.prevBtn:SetEnabled((f.rowOffset or 0) > 0)
    f.nextBtn:SetEnabled((f.rowOffset or 0) < maxOff)
end

function SGG:ToggleManagerWindow()
    local f = SGG:CreateManagerWindow()
    if SafeIsShown(f) then
        f:Hide()
    else
        SGG:RefreshManagerUI()
        f:Show()
        if f.Raise then pcall(f.Raise, f) end
    end
end

function SGG:HandleSlash(rawArgs)
    local arg = string.lower((C and C.Trim and C.Trim(rawArgs or "")) or tostring(rawArgs or ""))
    if arg == "on" or arg == "enable" then
        SGG:SetEnabled(true, true)
    elseif arg == "off" or arg == "disable" then
        SGG:SetEnabled(false, true)
    elseif arg == "speed" then
        SGG:SetSpeedBonusesEnabled(not SGG:IsSpeedBonusesEnabled(), true)
    elseif arg == "speed on" or arg == "speed enable" then
        SGG:SetSpeedBonusesEnabled(true, true)
    elseif arg == "speed off" or arg == "speed disable" then
        SGG:SetSpeedBonusesEnabled(false, true)
    elseif arg == "relock" or arg == "reset" then
        SGG.unlockedSellKeys = {}
        SGG.unlockedDisenchantKeys = {}
        SGG:RefreshAllVisibleBags()
        NS:Print("|cff00ff88Re-locked all session-unlocked specialty gear items.|r")
    else
        SGG:ToggleManagerWindow()
    end
end

-- ============================================================
-- HOOKS & EVENT WIRING
-- ============================================================

function SGG:InstallHooks()
    if SGG._hooksInstalled then return end
    SGG._hooksInstalled = true

    if type(hooksecurefunc) == "function" then
        -- Out-of-combat Ctrl+Alt+Click modified item link shortcut to tag any bag or equipped item
        if type(_G.HandleModifiedItemClick) == "function" then
            pcall(hooksecurefunc, "HandleModifiedItemClick", function(link)
                if type(link) == "string" and link ~= ""
                    and not (InCombatLockdown and InCombatLockdown())
                    and IsControlKeyDown and IsControlKeyDown()
                    and IsAltKeyDown and IsAltKeyDown() then
                    SGG:OpenTagDialog(link, nil, nil)
                end
            end)
        end

        if type(_G.ContainerFrame_Update) == "function" then
            pcall(hooksecurefunc, "ContainerFrame_Update", function()
                SGG:ScheduleRefresh()
            end)
        end
        for _, fnName in ipairs({ "OpenBag", "ToggleBag", "ToggleAllBags", "OpenAllBags" }) do
            if type(_G[fnName]) == "function" then
                pcall(hooksecurefunc, fnName, function()
                    SGG:ScheduleRefresh()
                end)
            end
        end
        for i = 1, 13 do
            local cf = _G["ContainerFrame" .. i]
            if cf then
                if type(cf.HookScript) == "function" then
                    pcall(cf.HookScript, cf, "OnShow", function() SGG:ScheduleRefresh() end)
                    pcall(cf.HookScript, cf, "OnHide", function() SGG:ScheduleRefresh() end)
                end
                if type(cf.UpdateItems) == "function" then
                    pcall(hooksecurefunc, cf, "UpdateItems", function() SGG:ScheduleRefresh() end)
                end
            end
        end
        if _G.ContainerFrameCombinedBags then
            if type(_G.ContainerFrameCombinedBags.HookScript) == "function" then
                pcall(_G.ContainerFrameCombinedBags.HookScript, _G.ContainerFrameCombinedBags, "OnShow", function() SGG:ScheduleRefresh() end)
                pcall(_G.ContainerFrameCombinedBags.HookScript, _G.ContainerFrameCombinedBags, "OnHide", function() SGG:ScheduleRefresh() end)
            end
            if type(_G.ContainerFrameCombinedBags.UpdateItems) == "function" then
                pcall(hooksecurefunc, _G.ContainerFrameCombinedBags, "UpdateItems", function() SGG:ScheduleRefresh() end)
            end
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetBagItem) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetBagItem", function(tt, bag, slot)
                if tt == _G.GameTooltip then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, bag, slot, nil, nil, nil)
                end
            end)
        end
        if _G.GameTooltip and type(_G.GameTooltip.SetInventoryItem) == "function" then
            pcall(hooksecurefunc, _G.GameTooltip, "SetInventoryItem", function(tt, unit, invSlot)
                if tt == _G.GameTooltip and unit == "player" then
                    pcall(SGG.AppendSpecialtyTooltipLine, SGG, tt, nil, nil, invSlot, nil, nil)
                end
            end)
        end
    end

    if _G.TooltipDataProcessor and type(_G.TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        pcall(_G.TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip == _G.GameTooltip or tooltip == _G.ItemRefTooltip then
                local id = (type(data) == "table") and tonumber(data.id) or nil
                local link = (type(data) == "table" and type(data.hyperlink) == "string") and data.hyperlink or nil
                pcall(SGG.AppendSpecialtyTooltipLine, SGG, tooltip, nil, nil, nil, link, id)
            end
        end)
    end
end

local sggEventFrame = CreateFrame("Frame")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_LOGIN")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_ENTERING_WORLD")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "BAG_UPDATE_DELAYED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "MERCHANT_SHOW")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "MERCHANT_CLOSED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "MERCHANT_UPDATE")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_SENT")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_SUCCEEDED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_FAILED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_INTERRUPTED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "UNIT_SPELLCAST_STOP")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "CURRENT_SPELL_CAST_CHANGED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "CURSOR_CHANGED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "LOOT_CLOSED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_REGEN_DISABLED")
pcall(sggEventFrame.RegisterEvent, sggEventFrame, "PLAYER_REGEN_ENABLED")

sggEventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4)
    if event == "PLAYER_REGEN_DISABLED" then
        -- P0 Combat Safety: Immediately hide all UIParent guard buttons on entering combat!
        SGG._deCastArmed = false
        SGG:HideAllGuardOverlays()
        return
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        EnsureSpecialtyDB()
        SGG:InstallHooks()
        SGG:ScheduleRefresh()
    elseif event == "MERCHANT_SHOW" then
        SGG.isMerchantOpen = true
        SGG.unlockedSellKeys = {}
        SGG:SnapshotBuybackList()
        SGG:RefreshAllVisibleBags()
    elseif event == "MERCHANT_CLOSED" then
        SGG.isMerchantOpen = false
        SGG.unlockedSellKeys = {}
        SGG.knownBuybackLinks = {}
        if not SGG:IsDisenchantGuardActive() then
            SGG:HideAllGuardOverlays()
        end
        SGG:ScheduleRefresh()
    elseif event == "MERCHANT_UPDATE" then
        SGG:CheckBuybackForProtectedSale()
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- UNIT_SPELLCAST_SENT(unit, target, castGUID, spellID) on modern Interface 16001
        if arg1 == "player" then
            local sid = tonumber(arg4) or tonumber(arg3)
            local sName = (type(arg2) == "string" and not (C and C.IsSecret and C.IsSecret(arg2))) and arg2 or nil
            if sid == DISENCHANT_SPELL_ID or (sName and string.lower(sName) == "disenchant") then
                SGG._deCastArmed = true
                SGG:RefreshAllVisibleBags()
            end
        end
    elseif event == "CURRENT_SPELL_CAST_CHANGED" or event == "CURSOR_CHANGED" then
        if SGG._deCastArmed then
            if type(SpellIsTargeting) == "function" and not SpellIsTargeting() then
                SGG._deCastArmed = false
                if not SGG:IsMerchantGuardActive() then
                    SGG:HideAllGuardOverlays()
                end
            end
            SGG:RefreshAllVisibleBags()
        end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED"
        or event == "UNIT_SPELLCAST_STOP" or event == "LOOT_CLOSED" then
        if event == "LOOT_CLOSED" or arg1 == "player" then
            if type(SpellIsTargeting) ~= "function" or not SpellIsTargeting() then
                if SGG._deCastArmed then
                    SGG._deCastArmed = false
                    if not SGG:IsMerchantGuardActive() then
                        SGG:HideAllGuardOverlays()
                    end
                    SGG:ScheduleRefresh()
                end
            end
        end
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_REGEN_ENABLED" then
        SGG:ScheduleRefresh()
    end
end)
