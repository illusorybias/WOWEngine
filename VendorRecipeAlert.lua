local addonName, NS = ...
NS.VendorRecipeAlert = {}
local VRA = NS.VendorRecipeAlert
local C = NS.Compat

VRA.frame = nil
VRA.matrixFrame = nil
VRA.matrixCharPage = 1
VRA.matrixOnlyUnlearned = false
VRA.matrixOnlySighted = false
VRA.npcCooldowns = {}
VRA.mutedNPCs = {}
VRA.COOLDOWN_SECONDS = 120
VRA.currentVendor = nil

-- Curated Classic / WoW Forever Vendor Recipe Catalog keyed by NPC ID
-- Triggers on mouseover & target BEFORE opening the merchant window
-- (Live MERCHANT_SHOW scanning also catches ANY vendor & custom WoW Forever vendors automatically)
VRA.VENDOR_RECIPES = {
    -- First Aid Manuals
    [12941] = {
        name = "Deneb Walker", zone = "Arathi Highlands", x = 27.0, y = 58.8, faction = "Alliance",
        recipes = {
            { name = "Expert First Aid - Under Wraps", prof = "First Aid" },
            { name = "Manual: Heavy Silk Bandage",     prof = "First Aid" },
            { name = "Manual: Mageweave Bandage",      prof = "First Aid" },
        },
    },
    [12956] = {
        name = "Balai Lok'Wein", zone = "Dustwallow Marsh", x = 36.4, y = 30.4, faction = "Horde",
        recipes = {
            { name = "Expert First Aid - Under Wraps", prof = "First Aid" },
            { name = "Manual: Heavy Silk Bandage",     prof = "First Aid" },
            { name = "Manual: Mageweave Bandage",      prof = "First Aid" },
        },
    },
    -- Tailoring Vendors
    [3364] = {
        name = "Borya", zone = "Orgrimmar", x = 63.0, y = 51.2, faction = "Horde",
        recipes = {
            { name = "Pattern: Red Woolen Bag",     prof = "Tailoring" },
            { name = "Pattern: Heavy Woolen Cloak", prof = "Tailoring" },
            { name = "Pattern: Azure Silk Cloak",   prof = "Tailoring" },
        },
    },
    [1318] = {
        name = "Elynna", zone = "Darnassus", x = 64.4, y = 21.6, faction = "Alliance",
        recipes = {
            { name = "Pattern: Green Silk Armor",   prof = "Tailoring" },
            { name = "Pattern: Azure Silk Pants",   prof = "Tailoring" },
        },
    },
    [8681] = {
        name = "Outfitter Eric", zone = "Ironforge", x = 43.2, y = 29.2, faction = "Alliance",
        recipes = {
            { name = "Pattern: Tuxedo Shirt",       prof = "Tailoring" },
            { name = "Pattern: Tuxedo Pants",       prof = "Tailoring" },
            { name = "Pattern: Tuxedo Jacket",      prof = "Tailoring" },
        },
    },
    [11189] = {
        name = "Qia", zone = "Winterspring", x = 61.2, y = 37.2, faction = "Neutral",
        recipes = {
            { name = "Pattern: Runecloth Bag",      prof = "Tailoring" },
            { name = "Pattern: Runecloth Gloves",   prof = "Tailoring" },
        },
    },
    -- Alchemy Vendors
    [3346] = {
        name = "Kulwia", zone = "Stonetalon Mountains", x = 45.4, y = 59.4, faction = "Horde",
        recipes = {
            { name = "Recipe: Shadow Oil",          prof = "Alchemy" },
            { name = "Recipe: Great Rage Potion",   prof = "Alchemy" },
        },
    },
    [4610] = {
        name = "Algernon", zone = "Undercity", x = 51.6, y = 74.6, faction = "Horde",
        recipes = {
            { name = "Recipe: Elixir of Shadow Power", prof = "Alchemy" },
            { name = "Recipe: Shadow Protection Potion", prof = "Alchemy" },
        },
    },
    [5178] = {
        name = "Soolie Berryfizz", zone = "Ironforge", x = 66.6, y = 55.2, faction = "Alliance",
        recipes = {
            { name = "Recipe: Free Action Potion",  prof = "Alchemy" },
            { name = "Recipe: Rage Potion",         prof = "Alchemy" },
        },
    },
    [4229] = {
        name = "Dalria", zone = "Ashenvale", x = 35.0, y = 52.0, faction = "Alliance",
        recipes = {
            { name = "Recipe: Shadow Oil",          prof = "Alchemy" },
            { name = "Recipe: Great Rage Potion",   prof = "Alchemy" },
        },
    },
    -- Engineering Vendors
    [3413] = {
        name = "Sovik", zone = "Orgrimmar", x = 75.6, y = 25.2, faction = "Horde",
        recipes = {
            { name = "Schematic: Deadly Scope",     prof = "Engineering" },
            { name = "Schematic: Mithril Tube",     prof = "Engineering" },
        },
    },
    [5175] = {
        name = "Gearcutter Cogspinner", zone = "Ironforge", x = 67.8, y = 43.2, faction = "Alliance",
        recipes = {
            { name = "Schematic: Gnomish Universal Remote", prof = "Engineering" },
            { name = "Schematic: Bright-Eye Goggles",       prof = "Engineering" },
        },
    },
    [3537] = {
        name = "Zixil", zone = "Hillsbrad Foothills", x = 53.0, y = 56.0, faction = "Neutral",
        recipes = {
            { name = "Schematic: EZ-Thro Dynamite", prof = "Engineering" },
            { name = "Pattern: Shadowskin Gloves",  prof = "Leatherworking" },
        },
    },
    -- Enchanting Vendors
    [4228] = {
        name = "Mythrin'dir", zone = "Darnassus", x = 61.0, y = 17.6, faction = "Alliance",
        recipes = {
            { name = "Formula: Enchant Bracer - Lesser Strength", prof = "Enchanting" },
            { name = "Formula: Enchant Shield - Lesser Stamina",  prof = "Enchanting" },
        },
    },
    [12022] = {
        name = "Lorelae Wintersong", zone = "Moonglade", x = 48.6, y = 40.2, faction = "Neutral",
        recipes = {
            { name = "Formula: Enchant Cloak - Superior Defense", prof = "Enchanting" },
            { name = "Pattern: Felcloth Robe",                    prof = "Tailoring" },
        },
    },
    [15419] = {
        name = "Kania", zone = "Silithus", x = 52.0, y = 39.6, faction = "Neutral",
        recipes = {
            { name = "Formula: Enchant Chest - Major Mana",       prof = "Enchanting" },
        },
    },
    -- Leatherworking Vendors
    [3550] = {
        name = "George Candarte", zone = "Hillsbrad Foothills", x = 61.6, y = 19.2, faction = "Horde",
        recipes = {
            { name = "Pattern: Hillman's Belt",     prof = "Leatherworking" },
            { name = "Pattern: Dark Leather Shoulders", prof = "Leatherworking" },
        },
    },
    [2819] = {
        name = "Harklan Moongrove", zone = "Ashenvale", x = 50.8, y = 67.0, faction = "Alliance",
        recipes = {
            { name = "Pattern: Fine Leather Gloves",prof = "Leatherworking" },
            { name = "Pattern: Herbalist's Gloves", prof = "Leatherworking" },
        },
    },
    [12958] = {
        name = "Nergal", zone = "Un'Goro Crater", x = 43.2, y = 7.8, faction = "Neutral",
        recipes = {
            { name = "Pattern: Devilsaur Gauntlets",prof = "Leatherworking" },
            { name = "Pattern: Devilsaur Leggings", prof = "Leatherworking" },
        },
    },
    -- Blacksmithing Vendors
    [12943] = {
        name = "Jase Farlane", zone = "Eastern Plaguelands", x = 74.8, y = 51.8, faction = "Neutral",
        recipes = {
            { name = "Plans: Thorium Boots",        prof = "Blacksmithing" },
            { name = "Plans: Thorium Helm",         prof = "Blacksmithing" },
        },
    },
    [1685] = {
        name = "Xandar Goodbeard", zone = "Loch Modan", x = 82.6, y = 63.0, faction = "Alliance",
        recipes = {
            { name = "Plans: Iron Shield Spike",    prof = "Blacksmithing" },
            { name = "Plans: Solid Iron Maul",      prof = "Blacksmithing" },
        },
    },
    -- Cooking & Fishing Vendors
    [4617] = {
        name = "Ronald Burch", zone = "Undercity", x = 62.4, y = 43.2, faction = "Horde",
        recipes = {
            { name = "Recipe: Crispy Bat Wing",     prof = "Cooking" },
            { name = "Recipe: Lean Wolf Steak",     prof = "Cooking" },
        },
    },
    [3027] = {
        name = "Wulan", zone = "Desolace", x = 26.2, y = 69.8, faction = "Horde",
        recipes = {
            { name = "Recipe: Mithril Head Trout",  prof = "Cooking" },
            { name = "Recipe: Rockscale Cod",       prof = "Cooking" },
        },
    },
    [3029] = {
        name = "Naal Mistrunner", zone = "Thunder Bluff", x = 51.0, y = 52.2, faction = "Horde",
        recipes = {
            { name = "Recipe: Spiced Wolf Meat",    prof = "Cooking" },
            { name = "Recipe: Longjaw Mud Snapper", prof = "Cooking" },
        },
    },
    [2626] = {
        name = "Old Man Heming", zone = "Stranglethorn", x = 27.4, y = 77.0, faction = "Neutral",
        recipes = {
            { name = "Expert Fishing - The Bass and You", prof = "Fishing" },
        },
    },
}

local RECIPE_PREFIXES = {
    "pattern:", "plans:", "schematic:", "formula:", "recipe:", "manual:",
    "design:", "technique:", "expert first aid", "expert fishing", "expert cookbook",
}

local KNOWN_PROFS_LOWER = {
    ["herbalism"] = "Herbalism",
    ["alchemy"] = "Alchemy",
    ["enchanting"] = "Enchanting",
    ["mining"] = "Mining",
    ["blacksmithing"] = "Blacksmithing",
    ["engineering"] = "Engineering",
    ["jewelcrafting"] = "Jewelcrafting",
    ["leatherworking"] = "Leatherworking",
    ["skinning"] = "Skinning",
    ["tailoring"] = "Tailoring",
    ["inscription"] = "Inscription",
    ["cooking"] = "Cooking",
    ["fishing"] = "Fishing",
    ["first aid"] = "First Aid",
}

local function ApplyAlertBackdrop(f)
    if not f then return end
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
    if bg.SetColorTexture then
        bg:SetColorTexture(0.04, 0.09, 0.19, 0.97)
    else
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.04, 0.09, 0.19, 0.97)
    end
end

local function NormalizeRecipeKey(name)
    if not name or C.IsSecret(name) then return nil, nil end
    local clean = string.lower(C.Trim(tostring(name)))
    if clean == "" then return nil, nil end
    local stripped = string.gsub(clean, "^[a-z]+:%s*", "")
    return clean, stripped
end

local function GetCharLearnedTable(charNameOverride)
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.learnedRecipesByChar = WOWEngineDB.learnedRecipesByChar or {}
    local cKey = C.CanonicalCharKey(charNameOverride or C.GetPlayerName() or "Player") or "player"
    WOWEngineDB.learnedRecipesByChar[cKey] = WOWEngineDB.learnedRecipesByChar[cKey] or {}
    return WOWEngineDB.learnedRecipesByChar[cKey], cKey
end

local function GetCharUnknownTable(charNameOverride)
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.unknownRecipesByChar = WOWEngineDB.unknownRecipesByChar or {}
    local cKey = C.CanonicalCharKey(charNameOverride or C.GetPlayerName() or "Player") or "player"
    WOWEngineDB.unknownRecipesByChar[cKey] = WOWEngineDB.unknownRecipesByChar[cKey] or {}
    return WOWEngineDB.unknownRecipesByChar[cKey], cKey
end

local function GetVendorSightingsDB()
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    WOWEngineDB.vendorRecipeSightings = WOWEngineDB.vendorRecipeSightings or {}
    return WOWEngineDB.vendorRecipeSightings
end

local function GetPlayerAllProfessions()
    local all = {}
    local prim = (C and C.GetPlayerProfessions) and C.GetPlayerProfessions() or {}
    local subs = (C and C.GetPlayerSubProfessions) and C.GetPlayerSubProfessions() or {}
    for k, v in pairs(prim) do all[k] = tonumber(v) or 1 end
    for k, v in pairs(subs) do all[k] = tonumber(v) or 1 end
    return all
end

local function GetCharacterAllProfessions(charInfo, charName)
    local all = {}
    if charName and C.IsCurrentPlayer(charName) then
        return GetPlayerAllProfessions()
    end
    if type(charInfo) == "table" then
        if type(charInfo.professions) == "table" then
            for k, v in pairs(charInfo.professions) do all[k] = tonumber(v) or 1 end
        end
        if type(charInfo.subProfessions) == "table" then
            for k, v in pairs(charInfo.subProfessions) do all[k] = tonumber(v) or 1 end
        end
    end
    if charName and NS and NS.Roster and type(NS.Roster.GetCharacterProfessionProfile) == "function" then
        local okP, prof = pcall(NS.Roster.GetCharacterProfessionProfile, NS.Roster, charName)
        if okP and type(prof) == "table" then
            if prof.p1 and type(prof.p1.name) == "string" and prof.p1.name ~= "" and prof.p1.name ~= "None" and not all[prof.p1.name] then
                all[prof.p1.name] = tonumber(prof.p1.skill) or 1
            end
            if prof.p2 and type(prof.p2.name) == "string" and prof.p2.name ~= "" and prof.p2.name ~= "None" and not all[prof.p2.name] then
                all[prof.p2.name] = tonumber(prof.p2.skill) or 1
            end
        end
    end
    return all
end

local function IsRecipeLearnedForChar(charName, recipeName)
    local fullKey, strippedKey = NormalizeRecipeKey(recipeName)
    if not fullKey then return false end
    local tbl = GetCharLearnedTable(charName)
    if tbl[fullKey] or (strippedKey and tbl[strippedKey]) then
        return true
    end
    if charName and C and type(C.IsAltoholicRecipeKnown) == "function" then
        local okA, known = pcall(C.IsAltoholicRecipeKnown, charName, recipeName)
        if okA and known == true then
            return true
        end
    end
    return false
end

local function IsRecipeLearned(recipeName)
    return IsRecipeLearnedForChar(C.GetPlayerName() or "Player", recipeName)
end

local function RecordLearnedRecipeName(recipeName, charNameOverride)
    local fullKey, strippedKey = NormalizeRecipeKey(recipeName)
    if not fullKey then return end
    local tbl = GetCharLearnedTable(charNameOverride)
    tbl[fullKey] = true
    if strippedKey and strippedKey ~= "" then
        tbl[strippedKey] = true
    end
    -- Clear from per-character unknown tag table once learned
    local unkTbl = GetCharUnknownTable(charNameOverride)
    unkTbl[fullKey] = nil
    if strippedKey and strippedKey ~= "" then
        unkTbl[strippedKey] = nil
    end
end

local function TagUnknownRecipeForChar(charNameOverride, rec, vendorInfo)
    if type(rec) ~= "table" or not rec.name then return end
    local fullKey = NormalizeRecipeKey(rec.name)
    if not fullKey then return end
    if IsRecipeLearnedForChar(charNameOverride or C.GetPlayerName() or "Player", rec.name) then
        return
    end
    local unkTbl = GetCharUnknownTable(charNameOverride)
    unkTbl[fullKey] = {
        name = tostring(rec.name),
        prof = rec.prof,
        reqSkill = tonumber(rec.reqSkill) or nil,
        zone = (type(vendorInfo) == "table" and vendorInfo.zone) or "Unknown Zone",
        vendorName = (type(vendorInfo) == "table" and vendorInfo.name) or "Vendor",
        npcID = (type(vendorInfo) == "table" and tonumber(vendorInfo.npcID)) or nil,
        x = (type(vendorInfo) == "table" and tonumber(vendorInfo.x)) or nil,
        y = (type(vendorInfo) == "table" and tonumber(vendorInfo.y)) or nil,
        taggedAt = (type(time) == "function") and time() or 0,
    }
end

local function RecordVendorSighting(vendorInfo, recipesList, sourceTag)
    if type(vendorInfo) ~= "table" then return end
    local db = GetVendorSightingsDB()
    local npcKey = vendorInfo.npcID and tostring(vendorInfo.npcID)
        or (string.lower(tostring(vendorInfo.name or "vendor")) .. "::" .. string.lower(tostring(vendorInfo.zone or "zone")))
    local entry = type(db[npcKey]) == "table" and db[npcKey] or { recipes = {} }
    entry.npcID = tonumber(vendorInfo.npcID) or entry.npcID
    entry.name = vendorInfo.name or entry.name or "Vendor"
    entry.zone = vendorInfo.zone or entry.zone or "Unknown Zone"
    entry.faction = vendorInfo.faction or entry.faction or "Neutral"
    entry.mapID = vendorInfo.mapID or entry.mapID
    entry.x = tonumber(vendorInfo.x) or entry.x
    entry.y = tonumber(vendorInfo.y) or entry.y
    entry.lastSeen = (type(time) == "function") and time() or 0
    entry.source = sourceTag or entry.source or "proximity"
    entry.recipes = type(entry.recipes) == "table" and entry.recipes or {}

    if type(recipesList) == "table" then
        for _, rec in ipairs(recipesList) do
            if type(rec) == "table" and rec.name then
                local rKey = NormalizeRecipeKey(rec.name)
                if rKey then
                    local existing = entry.recipes[rKey]
                    entry.recipes[rKey] = {
                        name = tostring(rec.name),
                        prof = rec.prof or (type(existing) == "table" and existing.prof) or nil,
                        reqSkill = tonumber(rec.reqSkill) or (type(existing) == "table" and tonumber(existing.reqSkill)) or nil,
                    }
                end
            end
        end
    end
    db[npcKey] = entry
end

-- Build lowercase vendor-name fallback index from curated catalog
VRA.VENDOR_BY_NAME = {}
for npcID, vData in pairs(VRA.VENDOR_RECIPES) do
    if type(vData) == "table" and type(vData.name) == "string" and vData.name ~= "" then
        VRA.VENDOR_BY_NAME[string.lower(vData.name)] = { npcID = npcID, data = vData }
    end
end

-- Scan currently open TradeSkill / Craft window to persist learned recipes per character
function VRA:ScanOpenTradeSkill()
    -- 1. Modern C_TradeSkillUI (Retail / Mainline 12.x / WoW Forever)
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo then
        local okIds, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
        if okIds and type(ids) == "table" and #ids > 0 then
            for _, rid in ipairs(ids) do
                local okInfo, info = pcall(C_TradeSkillUI.GetRecipeInfo, rid)
                if okInfo and type(info) == "table" and info.learned and info.name then
                    RecordLearnedRecipeName(info.name)
                end
            end
        end
    end

    -- 2. Classic TradeSkill API
    if GetNumTradeSkills and GetTradeSkillInfo then
        local okN, num = pcall(GetNumTradeSkills)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okI, skillName, skillType = pcall(GetTradeSkillInfo, i)
                if okI and skillName and skillType ~= "header" and skillType ~= "subheader" then
                    RecordLearnedRecipeName(skillName)
                end
            end
        end
    end

    -- 3. Classic Craft API (Enchanting, etc.)
    if GetNumCrafts and GetCraftInfo then
        local okN, num = pcall(GetNumCrafts)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okI, craftName, _, craftType = pcall(GetCraftInfo, i)
                if okI and craftName and craftType ~= "header" then
                    RecordLearnedRecipeName(craftName)
                end
            end
        end
    end
end

local function ExtractNPCID(unit)
    if not unit or not UnitExists or not UnitExists(unit) then return nil end
    if UnitIsPlayer and UnitIsPlayer(unit) then return nil end
    if UnitIsDead and UnitIsDead(unit) then return nil end
    if not UnitGUID then return nil end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or not guid or C.IsSecret(guid) or type(guid) ~= "string" then
        return nil
    end
    local npcID = string.match(guid, "Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")
        or string.match(guid, "Vehicle%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    return tonumber(npcID)
end

local function IsRecipeItemName(name)
    if not name or C.IsSecret(name) then return false end
    local low = string.lower(C.Trim(tostring(name)))
    for _, prefix in ipairs(RECIPE_PREFIXES) do
        if string.sub(low, 1, #prefix) == prefix then
            return true
        end
    end
    return false
end

local scanTip = nil
local function GetVendorScanTooltip()
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "WOWEngineVendorRecipeScanTip", nil, "GameTooltipTemplate")
        scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return scanTip
end

-- Inspect merchant slot tooltip for "Already known" and "Requires <Profession> (<Skill>)"
local function InspectMerchantSlotTooltip(slotIdx)
    local alreadyKnown = false
    local reqProf = nil
    local reqSkill = nil
    local knownConst = ITEM_SPELL_KNOWN and string.lower(ITEM_SPELL_KNOWN) or "already known"

    local function checkLine(rawText)
        if not rawText or C.IsSecret(rawText) then return end
        local low = string.lower(tostring(rawText))
        if string.find(low, knownConst, 1, true) or string.find(low, "already known", 1, true) then
            alreadyKnown = true
        end
        if not reqProf and string.find(low, "requires ", 1, true) then
            for pLow, pCanon in pairs(KNOWN_PROFS_LOWER) do
                local sPos = string.find(low, "requires " .. pLow, 1, true)
                if sPos then
                    reqProf = pCanon
                    local afterProf = string.sub(low, sPos + #("requires " .. pLow))
                    local parsedNum = tonumber(string.match(afterProf, "%((%d+)%)") or string.match(afterProf, "%s+(%d+)"))
                    if parsedNum then reqSkill = parsedNum end
                    break
                end
            end
        end
    end

    if C_TooltipInfo and C_TooltipInfo.GetMerchantItem then
        local ok, tipData = pcall(C_TooltipInfo.GetMerchantItem, slotIdx)
        if ok and type(tipData) == "table" and type(tipData.lines) == "table" then
            for _, line in ipairs(tipData.lines) do
                checkLine(line.leftText)
                checkLine(line.rightText)
            end
            return alreadyKnown, reqProf, reqSkill
        end
    end

    local tip = GetVendorScanTooltip()
    tip:ClearLines()
    local okSet = pcall(tip.SetMerchantItem, tip, slotIdx)
    if okSet then
        for i = 2, tip:NumLines() do
            local left = _G["WOWEngineVendorRecipeScanTipTextLeft" .. i]
            if left then checkLine(left:GetText()) end
            local right = _G["WOWEngineVendorRecipeScanTipTextRight" .. i]
            if right then checkLine(right:GetText()) end
        end
    end
    return alreadyKnown, reqProf, reqSkill
end

local function PlaySubtleAlertSound()
    if not PlaySound then return end
    local soundID = (SOUNDKIT and (SOUNDKIT.TELL_MESSAGE or SOUNDKIT.MAP_PING or SOUNDKIT.IG_QUEST_LIST_COMPLETE or SOUNDKIT.READY_CHECK)) or 3081
    pcall(PlaySound, soundID, "Master")
end

local function GetCurrentZoneAndCoords()
    local zoneName = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Current Zone"
    local mapID, px, py = nil, nil, nil
    if C_Map and C_Map.GetBestMapForUnit then
        local okM, mid = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and mid then
            mapID = mid
            if C_Map.GetMapInfo then
                local okI, info = pcall(C_Map.GetMapInfo, mid)
                if okI and type(info) == "table" and info.name then
                    zoneName = info.name
                end
            end
            if C_Map.GetPlayerMapPosition then
                local okP, pos = pcall(C_Map.GetPlayerMapPosition, mid, "player")
                if okP and pos and pos.GetXY then
                    local x, y = pos:GetXY()
                    if x and y then px, py = x * 100, y * 100 end
                end
            end
        end
    end
    return mapID, px, py, zoneName
end

-- RareScanner-style Blizzard blue-and-gold alert frame (visual guidance only; zero automated purchasing)
function VRA:EnsureAlertFrame()
    if VRA.frame then return VRA.frame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineVendorRecipeAlertFrame", UIParent, template)
    f:SetSize(432, 176)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 145)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(150)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    ApplyAlertBackdrop(f)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEngineVendorRecipeAlertFrame")
    end

    -- Top Banner Bar
    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(32)
    if headerBg.SetColorTexture then
        headerBg:SetColorTexture(0.06, 0.17, 0.36, 0.96)
    else
        headerBg:SetTexture("Interface\\Buttons\\WHITE8x8")
        headerBg:SetVertexColor(0.06, 0.17, 0.36, 0.96)
    end

    -- Recipe Scroll Icon Marker
    local icon = f:CreateTexture(nil, "OVERLAY")
    icon:SetSize(22, 22)
    icon:SetPoint("TOPLEFT", 10, -9)
    icon:SetTexture("Interface\\Icons\\INV_Scroll_03")
    f.icon = icon

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 6, 4)
    title:SetPoint("RIGHT", f, "RIGHT", -32, 0)
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -1)
    sub:SetPoint("RIGHT", f, "RIGHT", -32, 0)
    sub:SetJustifyH("LEFT")
    if sub.SetWordWrap then sub:SetWordWrap(false) end
    f.sub = sub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- Left Column: 3D PlayerModel Portrait Container
    local modelBox = CreateFrame("Frame", nil, f, template)
    modelBox:SetSize(96, 124)
    modelBox:SetPoint("TOPLEFT", 10, -42)
    if modelBox.SetBackdrop then
        pcall(function()
            modelBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            modelBox:SetBackdropColor(0.02, 0.05, 0.12, 0.92)
            modelBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.85)
        end)
    end

    local fallbackIcon = modelBox:CreateTexture(nil, "ARTWORK")
    fallbackIcon:SetSize(56, 56)
    fallbackIcon:SetPoint("CENTER", modelBox, "CENTER", 0, 0)
    fallbackIcon:SetTexture("Interface\\Icons\\INV_Scroll_03")
    f.fallbackIcon = fallbackIcon

    local okM, model = pcall(CreateFrame, "PlayerModel", "WOWEngineVendorAlertModel", modelBox)
    if okM and model then
        model:SetPoint("TOPLEFT", 2, -2)
        model:SetPoint("BOTTOMRIGHT", -2, 2)
        f.model = model
    end

    -- Right Column: Scrollable Unlearned Recipes List
    local scroll = CreateFrame("ScrollFrame", "WOWEngineVendorAlertScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", modelBox, "TOPRIGHT", 10, -2)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 38)

    local listChild = CreateFrame("Frame", nil, scroll)
    listChild:SetSize(256, 120)
    scroll:SetScrollChild(listChild)

    local listTxt = listChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    listTxt:SetPoint("TOPLEFT", 2, -2)
    listTxt:SetWidth(250)
    listTxt:SetJustifyH("LEFT")
    f.listChild = listChild
    f.listTxt = listTxt
    f.scroll = scroll

    -- Bottom Action Buttons: "Pin Vendor" + "Recipe Matrix" + "Mute NPC" (non-overlapping inside 432px width)
    local pinBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    pinBtn:SetSize(98, 22)
    pinBtn:SetPoint("BOTTOMLEFT", modelBox, "BOTTOMRIGHT", 10, 0)
    pinBtn:SetText("Pin Vendor")
    pinBtn:SetScript("OnClick", function()
        local v = VRA.currentVendor
        if not v then return end
        local pinTitle = string.format("%s (Unlearned Recipes)", v.name or "Vendor")
        if NS.WaveTracker and NS.WaveTracker.PlaceMapPin then
            NS.WaveTracker:PlaceMapPin(v.mapID, v.x, v.y, v.zone, pinTitle, "|cffffd100" .. (v.name or "Vendor") .. "|r (Recipe Vendor)")
        else
            NS:Print(string.format("|cffffd100Recipe Vendor:|r %s (%s, %.1f, %.1f)",
                v.name or "Vendor", v.zone or "Current Zone", v.x or 0, v.y or 0))
        end
    end)
    f.pinBtn = pinBtn

    local matrixBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    matrixBtn:SetSize(106, 22)
    matrixBtn:SetPoint("LEFT", pinBtn, "RIGHT", 6, 0)
    matrixBtn:SetText("Recipe Matrix")
    matrixBtn:SetScript("OnClick", function()
        if VRA.OpenRecipeMatrix then
            VRA:OpenRecipeMatrix()
        end
    end)
    f.matrixBtn = matrixBtn

    local muteBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    muteBtn:SetSize(84, 22)
    muteBtn:SetPoint("LEFT", matrixBtn, "RIGHT", 6, 0)
    muteBtn:SetText("Mute NPC")
    muteBtn:SetScript("OnClick", function()
        if VRA.currentVendor and VRA.currentVendor.npcID then
            VRA.mutedNPCs[VRA.currentVendor.npcID] = true
            NS:Print("Muted recipe alerts for |cffffd100" .. tostring(VRA.currentVendor.name or "vendor") .. "|r for this session.")
        end
        f:Hide()
    end)
    f.muteBtn = muteBtn

    f:Hide()
    VRA.frame = f
    return f
end

function VRA:ShowAlert(vendorData, unlearnedList, unit)
    if not vendorData or not unlearnedList or #unlearnedList == 0 then return end
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then return end

    local f = VRA:EnsureAlertFrame()
    VRA.currentVendor = vendorData

    f.title:SetText("|cff00aeffUnlearned Recipes:|r |cffffd100" .. tostring(vendorData.name or "Vendor") .. "|r")
    local locStr = vendorData.zone or "Current Zone"
    if vendorData.x and vendorData.y then
        locStr = string.format("%s (%.1f, %.1f)", locStr, vendorData.x, vendorData.y)
    end
    f.sub:SetText(string.format("|cff00ff00%d unlearned|r  —  %s", #unlearnedList, locStr))

    -- Render 3D PlayerModel (nil-safe across WoW Forever 16001, Classic, and Retail)
    local modelRendered = false
    if f.model then
        pcall(function()
            if f.model.ClearModel then f.model:ClearModel() end
            if unit and UnitExists and UnitExists(unit) and f.model.SetUnit then
                f.model:SetUnit(unit)
                modelRendered = true
            elseif vendorData.npcID and f.model.SetCreature then
                f.model:SetCreature(vendorData.npcID)
                modelRendered = true
            end
            if modelRendered then
                if f.model.SetPortraitZoom then f.model:SetPortraitZoom(0.6) end
                if f.model.SetFacing then f.model:SetFacing(0.35) end
            end
        end)
    end
    if f.fallbackIcon then
        if modelRendered then f.fallbackIcon:Hide() else f.fallbackIcon:Show() end
    end

    local lines = {}
    for _, rec in ipairs(unlearnedList) do
        local profTag = rec.prof and (" |cff00aeff[" .. rec.prof .. "]|r") or ""
        table.insert(lines, "|cffffd100•|r " .. tostring(rec.name) .. profTag)
    end
    f.listTxt:SetText(table.concat(lines, "\n"))
    local textH = (f.listTxt.GetStringHeight and f.listTxt:GetStringHeight()) or (#lines * 14)
    f.listChild:SetHeight(math.max(96, math.ceil(textH) + 10))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    PlaySubtleAlertSound()
    f:Show()
    f:Raise()
end

-- Resolve vendor catalog/sighting entry by NPC ID or lowercase unit name (nil-safe)
local function ResolveVendorEntryForUnit(unit)
    if not unit or not UnitExists then return nil, nil, nil end
    local okEx, exists = pcall(UnitExists, unit)
    if not okEx or not exists then return nil, nil, nil end
    if UnitIsPlayer then
        local okPl, isPl = pcall(UnitIsPlayer, unit)
        if okPl and isPl then return nil, nil, nil end
    end
    if UnitIsDead then
        local okD, isD = pcall(UnitIsDead, unit)
        if okD and isD then return nil, nil, nil end
    end

    local npcID = ExtractNPCID(unit)
    local unitName = nil
    if UnitName then
        local okN, rawName = pcall(UnitName, unit)
        if okN and rawName and not C.IsSecret(rawName) then
            unitName = C.SafeStr(rawName)
        end
    end

    local entry = nil
    local matchedID = npcID
    if npcID and VRA.VENDOR_RECIPES[npcID] then
        entry = VRA.VENDOR_RECIPES[npcID]
    end
    if not entry and npcID then
        local db = GetVendorSightingsDB()
        local sighted = db[tostring(npcID)]
        if type(sighted) == "table" and type(sighted.recipes) == "table" then
            entry = sighted
        end
    end
    if not entry and unitName and unitName ~= "" then
        local lowName = string.lower(unitName)
        local byName = VRA.VENDOR_BY_NAME and VRA.VENDOR_BY_NAME[lowName]
        if type(byName) == "table" then
            entry = byName.data
            matchedID = matchedID or byName.npcID
        else
            local db = GetVendorSightingsDB()
            for _, sData in pairs(db) do
                if type(sData) == "table" and type(sData.name) == "string" and string.lower(sData.name) == lowName then
                    entry = sData
                    matchedID = matchedID or tonumber(sData.npcID)
                    break
                end
            end
        end
    end
    return entry, matchedID, unitName
end

local function NormalizeEntryRecipesList(entry)
    local list = {}
    if type(entry) ~= "table" or type(entry.recipes) ~= "table" then return list end
    if #entry.recipes > 0 then
        for _, rec in ipairs(entry.recipes) do
            if type(rec) == "table" and rec.name then
                table.insert(list, rec)
            end
        end
    else
        for _, rec in pairs(entry.recipes) do
            if type(rec) == "table" and rec.name then
                table.insert(list, rec)
            end
        end
    end
    return list
end

-- Scan nameplate, mouseover, or target NPC against curated vendor catalog + prior sightings (no trade window required)
function VRA:CheckUnitVendor(unit, sourceTag)
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then return end
    local catalogEntry, npcID, unitName = ResolveVendorEntryForUnit(unit)
    if not catalogEntry then return end

    local recipesList = NormalizeEntryRecipesList(catalogEntry)
    if #recipesList == 0 then return end

    -- Respect faction filter (neutral vendors alert everyone)
    local _, playerFaction = NS:GetContextKeys()
    if catalogEntry.faction and catalogEntry.faction ~= "Neutral" and playerFaction and catalogEntry.faction ~= playerFaction then
        return
    end

    local liveMapID, liveX, liveY, liveZone = GetCurrentZoneAndCoords()
    local vendorInfo = {
        npcID = npcID,
        name = unitName or catalogEntry.name or "Vendor",
        zone = liveZone or catalogEntry.zone or "Unknown Zone",
        faction = catalogEntry.faction or playerFaction or "Neutral",
        mapID = liveMapID,
        x = liveX or catalogEntry.x,
        y = liveY or catalogEntry.y,
    }

    -- Always persist proximity sighting & tag all unknown recipes for the active character
    RecordVendorSighting(vendorInfo, recipesList, sourceTag or "proximity")

    local playerName = C.GetPlayerName() or "Player"
    local playerProfs = GetPlayerAllProfessions()
    local unlearned = {}
    for _, rec in ipairs(recipesList) do
        local hasProf = (not rec.prof) or (playerProfs[rec.prof] ~= nil)
        if hasProf and not IsRecipeLearnedForChar(playerName, rec.name) then
            TagUnknownRecipeForChar(playerName, rec, vendorInfo)
            table.insert(unlearned, rec)
        end
    end

    if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
        pcall(function() VRA:RefreshRecipeMatrix() end)
    end

    if #unlearned == 0 then return end
    if npcID and VRA.mutedNPCs[npcID] then return end

    -- Per-NPC cooldown to avoid nameplate/hover/target spam
    local now = (type(time) == "function") and time() or 0
    local cdKey = npcID or string.lower(tostring(vendorInfo.name))
    local lastSeen = VRA.npcCooldowns[cdKey] or 0
    if (now - lastSeen) < VRA.COOLDOWN_SECONDS then return end

    VRA.npcCooldowns[cdKey] = now
    VRA:ShowAlert(vendorInfo, unlearned, unit)
end

-- Scan all currently visible nameplates in proximity (nil-safe; visual guidance only)
function VRA:ScanActiveNameplates()
    if not (C_NamePlate and type(C_NamePlate.GetNamePlates) == "function") then return 0 end
    local okN, plates = pcall(C_NamePlate.GetNamePlates)
    if not okN or type(plates) ~= "table" then return 0 end
    local scanned = 0
    for _, plate in ipairs(plates) do
        local u = (type(plate) == "table") and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)) or nil
        if type(u) == "string" and u ~= "" then
            scanned = scanned + 1
            pcall(VRA.CheckUnitVendor, VRA, u, "proximity")
        end
    end
    return scanned
end

-- Live scan of open merchant inventory on MERCHANT_SHOW (detects ANY vendor recipe via tooltip "Already known")
function VRA:ScanOpenMerchant()
    if WOWEngineDB and WOWEngineDB.vendorRecipeAlertEnabled == false then return end
    if not GetMerchantNumItems then return end

    local okNum, numItems = pcall(GetMerchantNumItems)
    if not okNum or type(numItems) ~= "number" or numItems <= 0 then return end

    local unit = (UnitExists and UnitExists("npc")) and "npc" or "target"
    local npcID = ExtractNPCID(unit)

    local playerName = C.GetPlayerName() or "Player"
    local _, playerFaction = NS:GetContextKeys()
    local playerProfs = GetPlayerAllProfessions()
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    local allVendorRecipes = {}
    local unlearned = {}
    local seenNames = {}

    for i = 1, numItems do
        local itemName = nil
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
            local okM, info = pcall(C_MerchantFrame.GetItemInfo, i)
            if okM and type(info) == "table" then itemName = info.name end
        elseif GetMerchantItemInfo then
            local okM, n = pcall(GetMerchantItemInfo, i)
            if okM then itemName = n end
        end

        local link = GetMerchantItemLink and select(2, pcall(GetMerchantItemLink, i)) or nil
        if not itemName and link then
            itemName = C.ExtractItemName(link)
        end

        if itemName and not C.IsSecret(itemName) then
            local isRecipe = IsRecipeItemName(itemName)
            if not isRecipe and link then
                local _, instType, _, _, _, classID = C.GetItemInfoInstant(link)
                if classID == recipeClassID or instType == "Recipe" then
                    isRecipe = true
                end
            end

            if isRecipe then
                local alreadyKnown, reqProf, reqSkill = InspectMerchantSlotTooltip(i)
                local recObj = { name = itemName, prof = reqProf, reqSkill = reqSkill }
                table.insert(allVendorRecipes, recObj)
                if alreadyKnown then
                    RecordLearnedRecipeName(itemName, playerName)
                elseif not IsRecipeLearnedForChar(playerName, itemName) then
                    local matchesProf = (not reqProf) or (playerProfs[reqProf] ~= nil)
                    if matchesProf and not seenNames[itemName] then
                        seenNames[itemName] = true
                        table.insert(unlearned, recObj)
                    end
                end
            end
        end
    end

    local liveMapID, liveX, liveY, liveZone = GetCurrentZoneAndCoords()
    local vendorName = (UnitName and UnitExists and UnitExists(unit) and C.SafeStr(UnitName(unit)))
        or (npcID and VRA.VENDOR_RECIPES[npcID] and VRA.VENDOR_RECIPES[npcID].name)
        or "Merchant"

    local vendorInfo = {
        npcID = npcID,
        name = vendorName,
        zone = liveZone,
        faction = (npcID and VRA.VENDOR_RECIPES[npcID] and VRA.VENDOR_RECIPES[npcID].faction) or playerFaction or "Neutral",
        mapID = liveMapID,
        x = liveX,
        y = liveY,
    }

    if #allVendorRecipes > 0 then
        RecordVendorSighting(vendorInfo, allVendorRecipes, "merchant")
        for _, rec in ipairs(unlearned) do
            TagUnknownRecipeForChar(playerName, rec, vendorInfo)
        end
        if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
            pcall(function() VRA:RefreshRecipeMatrix() end)
        end
    end

    if #unlearned == 0 then return end
    if npcID and VRA.mutedNPCs[npcID] then return end

    local now = (type(time) == "function") and time() or 0
    if npcID then VRA.npcCooldowns[npcID] = now end

    VRA:ShowAlert(vendorInfo, unlearned, unit)
end

-- ============================================================
-- ZONE-BY-CHARACTER UNLEARNED RECIPE MATRIX (PHASE BAR-GRAPH STYLE)
-- ============================================================

local MATRIX_CLASS_COLORS = {
    WARRIOR     = "ffc79c6e", PALADIN     = "fff58cba", HUNTER      = "ffabd473",
    ROGUE       = "fffff569", PRIEST      = "ffffffff", DEATHKNIGHT = "ffc41f3b",
    SHAMAN      = "ff0070de", MAGE        = "ff69ccf0", WARLOCK     = "ff9482c9",
    MONK        = "ff00ff96", DRUID       = "ffff7d0a", DEMONHUNTER = "ffa330c9",
    EVOKER      = "ff33937f",
}

local function GetMatrixClassHex(classToken)
    local tok = string.upper(tostring(classToken or ""))
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[tok] then
        local c = RAID_CLASS_COLORS[tok]
        if c.colorStr then return c.colorStr end
        return string.format("ff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
    end
    return MATRIX_CLASS_COLORS[tok] or "ffffd100"
end

local function FitMatrixButtonText(btn, label, padX)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    padX = padX or 6
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", padX, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -padX, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

local function CreateRecipeMatrixBar(parent, width, height)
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
    bar.border = border

    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    bar.fill = fill

    local txt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", bar, "LEFT", 4, 0)
    txt:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    txt:SetJustifyH("CENTER")
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    if txt.SetMaxLines then txt:SetMaxLines(1) end
    bar.txt = txt
    bar.fullW = width - 2

    bar:SetScript("OnEnter", function(self)
        if not GameTooltip or type(self.cellData) ~= "table" then return end
        local d = self.cellData
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(string.format("|cff00aeff%s|r — |cffffd100%s|r", tostring(d.charName or "?"), tostring(d.zoneName or "?")))
        if d.total == 0 then
            GameTooltip:AddLine("No matching profession recipes in this zone.", 0.7, 0.7, 0.7)
        else
            GameTooltip:AddLine(string.format("Learned: |cff00ff00%d/%d|r  |  Unlearned: |cffffd100%d|r", d.known, d.total, d.unlearned), 1, 1, 1)
            if type(d.unlearnedList) == "table" and #d.unlearnedList > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Unlearned Recipes:", 1.0, 0.82, 0.1)
                for i = 1, math.min(12, #d.unlearnedList) do
                    local item = d.unlearnedList[i]
                    local srcTag = item.sighted and "|cff00ff00[Sighted]|r " or "|cffaaaaaa[Catalog]|r "
                    local locStr = item.vendorName and (" (" .. item.vendorName .. (item.x and item.y and string.format(" %.1f,%.1f", item.x, item.y) or "") .. ")") or ""
                    GameTooltip:AddLine(string.format("  %s%s |cff00aeff[%s]|r%s", srcTag, tostring(item.name), tostring(item.prof or "Recipe"), locStr), 1, 0.95, 0.75)
                end
                if #d.unlearnedList > 12 then
                    GameTooltip:AddLine(string.format("  ...and %d more", #d.unlearnedList - 12), 0.7, 0.7, 0.7)
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Click to pin vendor on map (visual guidance).", 0.25, 0.95, 0.45)
            else
                GameTooltip:AddLine("All matching recipes in this zone are learned!", 0.2, 1.0, 0.35)
            end
        end
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    bar:SetScript("OnClick", function(self)
        local d = self.cellData
        if type(d) == "table" and type(d.pinVendor) == "table" then
            local v = d.pinVendor
            if NS.WaveTracker and NS.WaveTracker.PlaceMapPin then
                NS.WaveTracker:PlaceMapPin(v.mapID, v.x, v.y, v.zone or d.zoneName,
                    tostring(v.name or "Vendor") .. " (Unlearned Recipes)",
                    "|cffffd100" .. tostring(v.name or "Vendor") .. "|r")
            end
        end
    end)
    return bar
end

local function UpdateRecipeMatrixBar(bar, cellData)
    bar.cellData = cellData
    if type(cellData) ~= "table" or (tonumber(cellData.total) or 0) <= 0 then
        bar.fill:Hide()
        bar.txt:SetText("|cff666666--|r")
        return
    end
    local total = tonumber(cellData.total) or 1
    local unlearned = tonumber(cellData.unlearned) or 0
    local known = math.max(0, total - unlearned)
    local pct = math.floor(((known / total) * 100) + 0.5)
    bar.fill:Show()

    if unlearned == 0 then
        bar.fill:SetWidth(bar.fullW)
        if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.12, 0.68, 0.24, 0.92) end
        bar.txt:SetText("|cffffffff0 left|r")
    else
        local barFrac = math.max(0.18, math.min(1.0, unlearned / math.max(1, total)))
        bar.fill:SetWidth(math.max(4, math.floor((bar.fullW or 100) * barFrac)))
        if unlearned <= 2 then
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.82, 0.62, 0.12, 0.90) end
        else
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(0.14, 0.48, 0.80, 0.90) end
        end
        bar.txt:SetText(string.format("|cffffffff%d unk (%d%%)|r", unlearned, pct))
    end
end

-- Aggregate all zone recipe records from curated catalog + proximity/merchant sightings + per-char tagged unknowns
function VRA:BuildZoneRecipeData(onlySighted)
    local _, playerFaction = NS:GetContextKeys()
    local zonesMap = {}

    local function ensureZone(zName)
        local cleanZ = (type(zName) == "string" and zName ~= "") and zName or "Unknown Zone"
        if not zonesMap[cleanZ] then
            zonesMap[cleanZ] = {
                zone = cleanZ,
                vendors = {},
                recipes = {},
                recipeOrder = {},
                hasSighted = false,
            }
        end
        return zonesMap[cleanZ]
    end

    local function ingestVendor(vData, npcID, isSighted)
        if type(vData) ~= "table" then return end
        if vData.faction and vData.faction ~= "Neutral" and playerFaction and vData.faction ~= playerFaction then
            return
        end
        local recs = NormalizeEntryRecipesList(vData)
        if #recs == 0 then return end
        local zObj = ensureZone(vData.zone)
        if isSighted then zObj.hasSighted = true end
        local vName = tostring(vData.name or "Vendor")
        zObj.vendors[vName] = {
            npcID = tonumber(npcID) or tonumber(vData.npcID),
            name = vName,
            zone = zObj.zone,
            mapID = vData.mapID,
            x = tonumber(vData.x),
            y = tonumber(vData.y),
            sighted = isSighted and true or false,
        }
        for _, rec in ipairs(recs) do
            local rKey = NormalizeRecipeKey(rec.name)
            if rKey then
                local existing = zObj.recipes[rKey]
                if not existing then
                    zObj.recipes[rKey] = {
                        key = rKey,
                        name = tostring(rec.name),
                        prof = rec.prof,
                        reqSkill = tonumber(rec.reqSkill),
                        vendorName = vName,
                        npcID = tonumber(npcID) or tonumber(vData.npcID),
                        mapID = vData.mapID,
                        x = tonumber(vData.x),
                        y = tonumber(vData.y),
                        sighted = isSighted and true or false,
                    }
                    table.insert(zObj.recipeOrder, rKey)
                else
                    if isSighted then existing.sighted = true end
                    if rec.prof and not existing.prof then existing.prof = rec.prof end
                    if rec.reqSkill and not existing.reqSkill then existing.reqSkill = tonumber(rec.reqSkill) end
                end
            end
        end
    end

    if not onlySighted then
        for npcID, vData in pairs(VRA.VENDOR_RECIPES) do
            ingestVendor(vData, npcID, false)
        end
    end

    local sightings = GetVendorSightingsDB()
    for npcKey, sData in pairs(sightings) do
        ingestVendor(sData, tonumber(npcKey), true)
    end

    -- Also merge any explicitly tagged per-character unknown recipes (in case a sighting came from another realm/session)
    if type(WOWEngineDB) == "table" and type(WOWEngineDB.unknownRecipesByChar) == "table" then
        for _, charUnk in pairs(WOWEngineDB.unknownRecipesByChar) do
            if type(charUnk) == "table" then
                for _, rec in pairs(charUnk) do
                    if type(rec) == "table" and rec.name then
                        ingestVendor({
                            npcID = rec.npcID,
                            name = rec.vendorName or "Sighted Vendor",
                            zone = rec.zone or "Unknown Zone",
                            faction = "Neutral",
                            x = rec.x,
                            y = rec.y,
                            recipes = { rec },
                        }, rec.npcID, true)
                    end
                end
            end
        end
    end

    local zoneList = {}
    for _, zObj in pairs(zonesMap) do
        if #zObj.recipeOrder > 0 then
            table.sort(zObj.recipeOrder)
            local vCount = 0
            local firstVendor = nil
            for _, v in pairs(zObj.vendors) do
                vCount = vCount + 1
                if not firstVendor or (v.sighted and not firstVendor.sighted) then
                    firstVendor = v
                end
            end
            zObj.vendorCount = vCount
            zObj.primaryVendor = firstVendor
            table.insert(zoneList, zObj)
        end
    end

    local _, _, _, liveZone = GetCurrentZoneAndCoords()
    table.sort(zoneList, function(a, b)
        local aCur = (liveZone and a.zone == liveZone) and 0 or 1
        local bCur = (liveZone and b.zone == liveZone) and 0 or 1
        if aCur ~= bCur then return aCur < bCur end
        if a.hasSighted ~= b.hasSighted then return a.hasSighted and not b.hasSighted end
        return string.lower(a.zone) < string.lower(b.zone)
    end)

    return zoneList
end

local function GetMatrixCharactersList()
    local list = {}
    local seen = {}
    if NS and NS.Roster and type(NS.Roster.GetOwnLevelingRoster) == "function" then
        local ok, res = pcall(NS.Roster.GetOwnLevelingRoster, NS.Roster)
        if ok and type(res) == "table" then
            for _, info in ipairs(res) do
                if type(info) == "table" and info.name then
                    local k = C.CanonicalCharKey(info.name)
                    if k and not seen[k] then
                        seen[k] = true
                        table.insert(list, info)
                    end
                end
            end
        end
    end
    local selfName = C.GetPlayerName and C.GetPlayerName() or nil
    if selfName then
        local sk = C.CanonicalCharKey(selfName)
        if sk and not seen[sk] then
            local engClass = "UNKNOWN"
            if type(UnitClass) == "function" then
                local okC, _, ct = pcall(UnitClass, "player")
                if okC and type(ct) == "string" and ct ~= "" then engClass = ct end
            end
            local pLv = 1
            if type(UnitLevel) == "function" then
                local okL, lv = pcall(UnitLevel, "player")
                if okL and type(lv) == "number" and lv >= 1 then pLv = lv end
            end
            table.insert(list, 1, {
                name = selfName,
                level = pLv,
                class = engClass,
                professions = GetPlayerAllProfessions(),
            })
        end
    end
    table.sort(list, function(a, b)
        local aSelf = C.IsCurrentPlayer(a.name) and 0 or 1
        local bSelf = C.IsCurrentPlayer(b.name) and 0 or 1
        if aSelf ~= bSelf then return aSelf < bSelf end
        local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
        if la ~= lb then return la > lb end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)
    return list
end

function VRA:OpenRecipeMatrix()
    if NS and NS.Roster and NS.Roster.ScanAll then
        pcall(NS.Roster.ScanAll, NS.Roster, true)
    end
    VRA:ScanActiveNameplates()

    if not VRA.matrixFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineRecipeMatrixFrame", UIParent, template)
        f:SetSize(736, 540)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("DIALOG")
        f:SetFrameLevel(125)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyAlertBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineRecipeMatrixFrame")
        end

        -- Header Bar (official Blizzard blue-and-gold)
        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then
            headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96)
        end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Zone-by-Character Unlearned Recipe Matrix|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        f.subtitle = subtitle

        -- Top Filter & Character Pagination Row (y = -56, explicit left/right bounds)
        local filterUnkBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        filterUnkBtn:SetSize(142, 22)
        filterUnkBtn:SetPoint("TOPLEFT", 14, -56)
        filterUnkBtn:SetScript("OnClick", function()
            VRA.matrixOnlyUnlearned = not VRA.matrixOnlyUnlearned
            VRA:RefreshRecipeMatrix()
        end)
        f.filterUnkBtn = filterUnkBtn

        local filterSrcBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        filterSrcBtn:SetSize(166, 22)
        filterSrcBtn:SetPoint("LEFT", filterUnkBtn, "RIGHT", 6, 0)
        filterSrcBtn:SetScript("OnClick", function()
            VRA.matrixOnlySighted = not VRA.matrixOnlySighted
            VRA:RefreshRecipeMatrix()
        end)
        f.filterSrcBtn = filterSrcBtn

        local nextAltBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        nextAltBtn:SetSize(60, 22)
        nextAltBtn:SetPoint("TOPRIGHT", -14, -56)
        FitMatrixButtonText(nextAltBtn, "Alts >", 4)
        nextAltBtn:SetScript("OnClick", function()
            VRA.matrixCharPage = (VRA.matrixCharPage or 1) + 1
            VRA:RefreshRecipeMatrix()
        end)
        f.nextAltBtn = nextAltBtn

        local pageLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pageLbl:SetPoint("RIGHT", nextAltBtn, "LEFT", -6, 0)
        pageLbl:SetWidth(78)
        pageLbl:SetJustifyH("CENTER")
        f.pageLbl = pageLbl

        local prevAltBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        prevAltBtn:SetSize(60, 22)
        prevAltBtn:SetPoint("RIGHT", pageLbl, "LEFT", -6, 0)
        FitMatrixButtonText(prevAltBtn, "< Alts", 4)
        prevAltBtn:SetScript("OnClick", function()
            VRA.matrixCharPage = math.max(1, (VRA.matrixCharPage or 1) - 1)
            VRA:RefreshRecipeMatrix()
        end)
        f.prevAltBtn = prevAltBtn

        -- Column Header Bar (matches WaveTracker Phase Matrix style)
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -84)
        colHeader:SetPoint("TOPRIGHT", -38, -84)
        colHeader:SetHeight(32)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        if chBg.SetColorTexture then chBg:SetColorTexture(0.05, 0.14, 0.30, 0.96) end
        f.colHeader = colHeader

        local hZone = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hZone:SetPoint("LEFT", colHeader, "LEFT", 8, 0)
        hZone:SetWidth(216)
        hZone:SetJustifyH("LEFT")
        hZone:SetText("|cffffd100Zone / Sighted Vendors|r")

        f.charHeaders = {}
        for col = 1, 4 do
            local colX = 232 + (col - 1) * 112
            local cTop = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            cTop:SetPoint("TOPLEFT", colHeader, "TOPLEFT", colX, -3)
            cTop:SetWidth(104)
            cTop:SetJustifyH("CENTER")
            if cTop.SetWordWrap then cTop:SetWordWrap(false) end

            local cSub = colHeader:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            cSub:SetPoint("TOPLEFT", colHeader, "TOPLEFT", colX, -17)
            cSub:SetWidth(104)
            cSub:SetJustifyH("CENTER")
            if cSub.SetWordWrap then cSub:SetWordWrap(false) end

            f.charHeaders[col] = { top = cTop, sub = cSub }
        end

        -- Scrollable Matrix Body
        local scroll = CreateFrame("ScrollFrame", "WOWEngineRecipeMatrixScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 46)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(684, 380)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.zoneRows = {}

        -- Footer Controls (explicit spacing, zero clipping)
        local scanBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        scanBtn:SetSize(152, 24)
        scanBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitMatrixButtonText(scanBtn, "Scan Nearby / Refresh", 6)
        scanBtn:SetScript("OnClick", function()
            if NS and NS.Roster and NS.Roster.ScanAll then pcall(NS.Roster.ScanAll, NS.Roster, true) end
            VRA:ScanOpenTradeSkill()
            local n = VRA:ScanActiveNameplates()
            VRA:RefreshRecipeMatrix()
            NS:Print(string.format("Recipe Matrix refreshed (%d nearby nameplate(s) checked).", tonumber(n) or 0))
        end)

        local bagRecBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bagRecBtn:SetSize(134, 24)
        bagRecBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
        FitMatrixButtonText(bagRecBtn, "Bag Recipe Sorter", 6)
        bagRecBtn:SetScript("OnClick", function()
            if NS.MailRouter and NS.MailRouter.PrintRecipeSortSummary then
                NS.MailRouter:PrintRecipeSortSummary()
            end
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitMatrixButtonText(closeFoot, "Close", 6)
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        local footSummary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        footSummary:SetPoint("LEFT", bagRecBtn, "RIGHT", 10, 0)
        footSummary:SetPoint("RIGHT", closeFoot, "LEFT", -10, 0)
        footSummary:SetJustifyH("CENTER")
        if footSummary.SetWordWrap then footSummary:SetWordWrap(false) end
        f.footSummary = footSummary

        VRA.matrixFrame = f
    end

    VRA:RefreshRecipeMatrix()
    VRA.matrixFrame:Show()
    VRA.matrixFrame:Raise()
end

function VRA:ToggleRecipeMatrix()
    if VRA.matrixFrame and VRA.matrixFrame.IsShown and VRA.matrixFrame:IsShown() then
        VRA.matrixFrame:Hide()
    else
        VRA:OpenRecipeMatrix()
    end
end

function VRA:RefreshRecipeMatrix()
    local f = VRA.matrixFrame
    if not f or not f.scrollChild then return end

    local chars = GetMatrixCharactersList()
    local perPage = 4
    local totalPages = math.max(1, math.ceil(#chars / perPage))
    if (VRA.matrixCharPage or 1) > totalPages then VRA.matrixCharPage = totalPages end
    if (VRA.matrixCharPage or 1) < 1 then VRA.matrixCharPage = 1 end

    FitMatrixButtonText(f.filterUnkBtn, VRA.matrixOnlyUnlearned and "|cff00ff00Filter: Unlearned Only|r" or "Filter: All Zones", 6)
    FitMatrixButtonText(f.filterSrcBtn, VRA.matrixOnlySighted and "|cff00ff00Source: Sighted Only|r" or "Source: Catalog + Sighted", 6)
    f.pageLbl:SetText(string.format("Alts %d/%d", VRA.matrixCharPage, totalPages))
    if VRA.matrixCharPage > 1 then f.prevAltBtn:Enable() else f.prevAltBtn:Disable() end
    if VRA.matrixCharPage < totalPages then f.nextAltBtn:Enable() else f.nextAltBtn:Disable() end

    -- Populate visible 4 character column headers
    local pageChars = {}
    local startIdx = ((VRA.matrixCharPage - 1) * perPage) + 1
    for col = 1, perPage do
        local ch = chars[startIdx + col - 1]
        local hdr = f.charHeaders[col]
        if ch then
            local profs = GetCharacterAllProfessions(ch, ch.name)
            local pShort = {}
            for pName in pairs(profs) do
                table.insert(pShort, string.sub(tostring(pName), 1, 4))
            end
            table.sort(pShort)
            local displayName = tostring(ch.name or "?")
            if string.len(displayName) > 13 then displayName = string.sub(displayName, 1, 12) .. ".." end
            local cHex = GetMatrixClassHex(ch.class)
            hdr.top:SetText(string.format("|c%s%s|r", cHex, displayName))
            hdr.sub:SetText((#pShort > 0) and table.concat(pShort, "/") or "No Profs")
            pageChars[col] = { info = ch, profs = profs }
        else
            hdr.top:SetText("")
            hdr.sub:SetText("")
            pageChars[col] = nil
        end
    end

    local zones = VRA:BuildZoneRecipeData(VRA.matrixOnlySighted)
    local child = f.scrollChild
    local rowUsed = 0
    local curY = 2
    local totalUnlearnedVisible = 0
    local sightedZoneCount = 0

    for _, zObj in ipairs(zones) do
        if zObj.hasSighted then sightedZoneCount = sightedZoneCount + 1 end
        local cells = {}
        local rowUnlearnedSum = 0

        for col = 1, perPage do
            local pc = pageChars[col]
            if pc then
                local chName = pc.info.name
                local profs = pc.profs
                local totalMatch, unlearnedCnt = 0, 0
                local unlearnedList = {}
                local pinVendor = zObj.primaryVendor

                for _, rKey in ipairs(zObj.recipeOrder) do
                    local rec = zObj.recipes[rKey]
                    if rec then
                        local hasProf = (not rec.prof) or (profs[rec.prof] ~= nil)
                        if hasProf then
                            totalMatch = totalMatch + 1
                            if not IsRecipeLearnedForChar(chName, rec.name) then
                                unlearnedCnt = unlearnedCnt + 1
                                table.insert(unlearnedList, rec)
                                if not pinVendor or rec.sighted then
                                    pinVendor = { name = rec.vendorName, zone = zObj.zone, mapID = rec.mapID, x = rec.x, y = rec.y }
                                end
                            end
                        end
                    end
                end
                rowUnlearnedSum = rowUnlearnedSum + unlearnedCnt
                cells[col] = {
                    charName = chName,
                    zoneName = zObj.zone,
                    total = totalMatch,
                    unlearned = unlearnedCnt,
                    known = math.max(0, totalMatch - unlearnedCnt),
                    unlearnedList = unlearnedList,
                    pinVendor = pinVendor,
                }
            else
                cells[col] = nil
            end
        end

        if (not VRA.matrixOnlyUnlearned) or rowUnlearnedSum > 0 then
            totalUnlearnedVisible = totalUnlearnedVisible + rowUnlearnedSum
            rowUsed = rowUsed + 1
            local row = f.zoneRows[rowUsed]
            if not row then
                row = CreateFrame("Frame", nil, child)
                row:SetHeight(36)

                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints(row)
                row.bg = bg

                local zTxt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                zTxt:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
                zTxt:SetWidth(216)
                zTxt:SetJustifyH("LEFT")
                if zTxt.SetWordWrap then zTxt:SetWordWrap(false) end
                if zTxt.SetMaxLines then zTxt:SetMaxLines(1) end
                row.zTxt = zTxt

                local vTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                vTxt:SetPoint("TOPLEFT", zTxt, "BOTTOMLEFT", 0, -2)
                vTxt:SetWidth(216)
                vTxt:SetJustifyH("LEFT")
                if vTxt.SetWordWrap then vTxt:SetWordWrap(false) end
                if vTxt.SetMaxLines then vTxt:SetMaxLines(1) end
                row.vTxt = vTxt

                row.bars = {}
                for col = 1, 4 do
                    local pb = CreateRecipeMatrixBar(row, 104, 20)
                    pb:SetPoint("LEFT", row, "LEFT", 232 + (col - 1) * 112, 0)
                    row.bars[col] = pb
                end

                f.zoneRows[rowUsed] = row
            end

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
            row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
            if row.bg and row.bg.SetColorTexture then
                row.bg:SetColorTexture(0.04, 0.10, 0.21, (rowUsed % 2 == 0) and 0.58 or 0.32)
            end

            local sightBadge = zObj.hasSighted and " |cff00ff00[Sighted]|r" or ""
            row.zTxt:SetText("|cffffd100" .. tostring(zObj.zone) .. "|r" .. sightBadge)
            row.vTxt:SetText(string.format("|cffaaaaaa%d vendor(s) • %d recipe(s)|r", zObj.vendorCount or 0, #zObj.recipeOrder))

            for col = 1, 4 do
                if pageChars[col] then
                    row.bars[col]:Show()
                    UpdateRecipeMatrixBar(row.bars[col], cells[col])
                else
                    row.bars[col]:Hide()
                end
            end

            row:Show()
            curY = curY + 38
        end
    end

    for i = rowUsed + 1, #f.zoneRows do
        f.zoneRows[i]:Hide()
    end

    child:SetHeight(math.max(360, curY + 10))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    local realm, faction = NS:GetContextKeys()
    f.subtitle:SetText(string.format("%s (%s) — Hover any bar for recipe list & vendor coords; click bar to pin vendor.", tostring(realm), tostring(faction)))
    f.footSummary:SetText(string.format("|cff00aeff%d Zones|r (%d Sighted) • |cffffd100%d Unlearned|r on page", rowUsed, sightedZoneCount, totalUnlearnedVisible))
end

local vraEvents = CreateFrame("Frame")
pcall(vraEvents.RegisterEvent, vraEvents, "NAME_PLATE_UNIT_ADDED")
pcall(vraEvents.RegisterEvent, vraEvents, "UPDATE_MOUSEOVER_UNIT")
pcall(vraEvents.RegisterEvent, vraEvents, "PLAYER_TARGET_CHANGED")
pcall(vraEvents.RegisterEvent, vraEvents, "MERCHANT_SHOW")
pcall(vraEvents.RegisterEvent, vraEvents, "TRADE_SKILL_SHOW")
pcall(vraEvents.RegisterEvent, vraEvents, "TRADE_SKILL_DATA_SOURCE_READY")
pcall(vraEvents.RegisterEvent, vraEvents, "CRAFT_SHOW")
pcall(vraEvents.RegisterEvent, vraEvents, "NEW_RECIPE_LEARNED")
pcall(vraEvents.RegisterEvent, vraEvents, "PLAYER_ENTERING_WORLD")
vraEvents:SetScript("OnEvent", function(self, event, arg1)
    local ok, err = pcall(function()
        if event == "NAME_PLATE_UNIT_ADDED" then
            if type(arg1) == "string" and arg1 ~= "" then
                VRA:CheckUnitVendor(arg1, "proximity")
            end
        elseif event == "UPDATE_MOUSEOVER_UNIT" then
            VRA:CheckUnitVendor("mouseover", "mouseover")
        elseif event == "PLAYER_TARGET_CHANGED" then
            VRA:CheckUnitVendor("target", "target")
        elseif event == "MERCHANT_SHOW" then
            VRA:ScanOpenMerchant()
        elseif event == "PLAYER_ENTERING_WORLD" then
            if C_Timer and C_Timer.After then
                C_Timer.After(2.0, function()
                    pcall(VRA.ScanActiveNameplates, VRA)
                end)
            else
                VRA:ScanActiveNameplates()
            end
        else
            VRA:ScanOpenTradeSkill()
            if VRA.matrixFrame and VRA.matrixFrame:IsShown() then
                VRA:RefreshRecipeMatrix()
            end
        end
    end)
    if not ok and NS and NS.RecordError then
        NS:RecordError("VendorRecipeAlert:" .. tostring(event), err)
    end
end)
