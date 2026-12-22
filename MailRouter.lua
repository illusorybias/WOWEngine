local addonName, NS = ...
NS.MailRouter = {}
local MR = NS.MailRouter
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

MR.isMailboxOpen = false
MR.isSending = false
MR.stagedCount = 0
MR.currentRecipient = nil
MR.pendingRRAdvances = {}
MR.selectedAltCursor = 1
MR.greyOverrides = {}
MR.greyPromptFrame = nil
MR.greyPromptQueue = {}
MR.mcManualOverride = false
MR._mailSessionTouched = false
MR._releasingMailLocks = false
MR._mailFrameHooksInstalled = false
MR._pendingCursorCleanup = false

-- Canonical MC Auto-Hide state & persistence helpers (persisted in SavedVariables WOWEngineDB.suppressMastercraftMailPopup)
function MR:IsMastercraftAutoHideEnabled()
    if type(WOWEngineDB) == "table" and WOWEngineDB.suppressMastercraftMailPopup == false then
        return false
    end
    return true
end

function MR:SetMastercraftAutoHideEnabled(enabled)
    WOWEngineDB = WOWEngineDB or {}
    local nextVal = (enabled == true)
    WOWEngineDB.suppressMastercraftMailPopup = nextVal
    if nextVal then
        MR.mcManualOverride = false
    end
    if NS and type(NS.ApplyMastercraftSuppression) == "function" then
        pcall(NS.ApplyMastercraftSuppression, NS, nextVal)
    end
    return nextVal
end

function MR:ToggleMastercraftAutoHide()
    return MR:SetMastercraftAutoHideEnabled(not MR:IsMastercraftAutoHideEnabled())
end

function MR:IsMastercraftManualOverrideActive()
    return MR.mcManualOverride == true
end

function MR:SetMastercraftManualOverride(active)
    MR.mcManualOverride = (active == true)
end

function MR:SuppressMastercraftIfEnabled(scheduleDelayed)
    if not MR:IsMastercraftAutoHideEnabled() or MR:IsMastercraftManualOverrideActive() then
        return false
    end
    if NS and type(NS.SuppressMastercraftMailPopup) == "function" then
        local ok, res = pcall(NS.SuppressMastercraftMailPopup, NS, false, scheduleDelayed ~= false)
        return ok and res or false
    end
    return false
end

local function SafeIsFrameShown(fr)
    if type(fr) ~= "table" then return false end
    if type(fr.IsForbidden) == "function" then
        local okF, forb = pcall(fr.IsForbidden, fr)
        if okF and forb then return false end
    end
    if type(fr.IsShown) == "function" then
        local okS, shown = pcall(fr.IsShown, fr)
        return okS and shown == true
    end
    return false
end

local mailFrame = CreateFrame("Frame")
mailFrame:RegisterEvent("MAIL_SHOW")
mailFrame:RegisterEvent("MAIL_CLOSED")
mailFrame:RegisterEvent("MAIL_SEND_SUCCESS")
mailFrame:RegisterEvent("MAIL_FAILED")
mailFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
mailFrame:RegisterEvent("PLAYER_LOGOUT")
pcall(mailFrame.RegisterEvent, mailFrame, "UI_ERROR_MESSAGE")
pcall(mailFrame.RegisterEvent, mailFrame, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")

-- P1/ERR-055 Bugfix: Bulletproof cursor & bag-slot lock release helper
-- When deferredOnly is true (e.g. inside CURSOR_CHANGED), NEVER call ClearCursor()
-- synchronously mid-event so Blizzard's container lock state machine never desyncs.
function MR:SafeReleaseCursor(alsoDeferred, deferredOnly)
    if type(ClearCursor) ~= "function" then return end
    local function doClearIfHeld()
        if type(CursorHasItem) ~= "function" or CursorHasItem() then
            pcall(ClearCursor)
        end
        if type(CursorHasItem) ~= "function" or not CursorHasItem() then
            MR._pendingCursorCleanup = false
        end
    end

    if deferredOnly and C_Timer and C_Timer.After then
        MR._pendingCursorCleanup = true
        C_Timer.After(0, function()
            if MR._pendingCursorCleanup then
                doClearIfHeld()
            end
        end)
        C_Timer.After(0.05, function()
            if MR._pendingCursorCleanup then
                doClearIfHeld()
            end
        end)
        return
    end

    doClearIfHeld()
    if alsoDeferred and C_Timer and C_Timer.After then
        MR._pendingCursorCleanup = true
        C_Timer.After(0, function()
            if MR._pendingCursorCleanup then
                doClearIfHeld()
            end
        end)
        C_Timer.After(0.05, function()
            if MR._pendingCursorCleanup then
                doClearIfHeld()
            end
        end)
    end
end

-- P1: Resolve currently selected recipient alt in Mailbox UI (for Custom Additions pre-selection)
function MR:GetActiveSelectedRecipient()
    local raw = nil
    if MR.isMailboxOpen or SafeIsFrameShown(MailFrame) then
        if SendMailNameEditBox and type(SendMailNameEditBox.GetText) == "function" then
            local okT, txt = pcall(SendMailNameEditBox.GetText, SendMailNameEditBox)
            if okT and type(txt) == "string" and C.Trim(txt) ~= "" then
                raw = C.Trim(txt)
            end
        end
        if (not raw or raw == "") and type(MR.currentRecipient) == "string" and MR.currentRecipient ~= "" then
            raw = MR.currentRecipient
        end
    end
    if raw and NS and NS.Roster and type(NS.Roster.FindVerifiedName) == "function" then
        return NS.Roster:FindVerifiedName(raw) or raw
    end
    return raw
end

local scanTip = nil
local function GetScanTooltip()
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "WOWEngineScanTooltip", nil, "GameTooltipTemplate")
        scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    return scanTip
end

local function StripColorCodes(rawText)
    if type(rawText) ~= "string" then return "" end
    local s = string.gsub(rawText, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    return s
end

local function IsUseEffectLine(cleanText)
    if type(cleanText) ~= "string" or cleanText == "" then return false end
    local low = string.lower(C.Trim(cleanText))
    local usePrefix = (ITEM_SPELL_TRIGGER_ONUSE and string.lower(ITEM_SPELL_TRIGGER_ONUSE)) or "use:"
    if string.sub(low, 1, #usePrefix) == usePrefix or string.sub(low, 1, 4) == "use:" then
        return true
    end
    return false
end

-- Cross-client nil-safe bag tooltip line reader (supports C_TooltipInfo + TooltipUtil.SurfaceArgs + GameTooltip fallback)
local function SafeReadBagTooltipLines(bag, slot)
    local out = {}
    if bag == nil or slot == nil then return out end

    if type(C_TooltipInfo) == "table" and type(C_TooltipInfo.GetBagItem) == "function" then
        local okT, tipData = pcall(C_TooltipInfo.GetBagItem, bag, slot)
        if okT and type(tipData) == "table" and type(tipData.lines) == "table" then
            for i, line in ipairs(tipData.lines) do
                if type(line) == "table" then
                    if type(TooltipUtil) == "table" and type(TooltipUtil.SurfaceArgs) == "function" then
                        pcall(TooltipUtil.SurfaceArgs, line)
                    end
                    local lt = (type(line.leftText) == "string" and not C.IsSecret(line.leftText)) and line.leftText or nil
                    local rt = (type(line.rightText) == "string" and not C.IsSecret(line.rightText)) and line.rightText or nil
                    if (not lt or lt == "") and type(line.args) == "table" then
                        for _, arg in ipairs(line.args) do
                            if type(arg) == "table" and arg.field == "leftText" and type(arg.stringVal) == "string" and not C.IsSecret(arg.stringVal) then
                                lt = arg.stringVal
                            elseif type(arg) == "table" and arg.field == "rightText" and type(arg.stringVal) == "string" and not C.IsSecret(arg.stringVal) then
                                rt = arg.stringVal
                            end
                        end
                    end
                    if lt or rt then
                        table.insert(out, { index = i, left = lt, right = rt })
                    end
                end
            end
        end
    end

    -- Fallback to hidden GameTooltip if C_TooltipInfo wasn't available or returned zero readable lines
    if #out == 0 then
        local tip = GetScanTooltip()
        if tip then
            if tip.SetOwner then pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE") end
            tip:ClearLines()
            local okSet = pcall(tip.SetBagItem, tip, bag, slot)
            if okSet then
                local numLines = (tip.NumLines and tip:NumLines()) or 0
                for i = 1, numLines do
                    local left = _G["WOWEngineScanTooltipTextLeft" .. i]
                    local right = _G["WOWEngineScanTooltipTextRight" .. i]
                    local lt = (left and left.GetText) and left:GetText() or nil
                    local rt = (right and right.GetText) and right:GetText() or nil
                    if lt and C.IsSecret(lt) then lt = nil end
                    if rt and C.IsSecret(rt) then rt = nil end
                    if (type(lt) == "string" and lt ~= "") or (type(rt) == "string" and rt ~= "") then
                        table.insert(out, { index = i, left = lt, right = rt })
                    end
                end
            end
        end
    end

    return out
end

-- Known tradeable/unbound Darkmoon Faire & quest turn-in items that Blizzard tags classID=12 ("Quest")
-- even though they are NOT soulbound and can be freely traded/mailed between alts (ERR-036).
local TRADEABLE_QUEST_TURNIN_IDS = {
    [5134]  = true, -- Small Furry Paw
    [5117]  = true, -- Vibrant Plume
    [4582]  = true, -- Soft Bushy Tail
    [11407] = true, -- Torn Bear Pelt
    [11404] = true, -- Evil Bat Eye
    [19933] = true, -- Glowing Scorpid Blood
}

function MR:IsSoulboundOrQuest(bag, slot, isBoundFlag, itemID)
    if isBoundFlag == true then
        return true
    end
    local numID = tonumber(itemID)
    local isKnownTradeableTurnIn = (numID and TRADEABLE_QUEST_TURNIN_IDS[numID]) and true or false

    -- Stop scanning at the "Use:" line so tradeable Rare/Epic recipes that teach a BoP/Soulbound
    -- crafted item are NEVER falsely flagged as Soulbound by their embedded crafted-item preview!
    local function lineIndicatesBound(rawText)
        if not rawText or C.IsSecret(rawText) then return false, false end
        local clean = StripColorCodes(tostring(rawText))
        if IsUseEffectLine(clean) then
            return false, true -- stop scanning embedded crafted-item tooltip below "Use:"
        end
        if clean == ITEM_SOULBOUND or clean == ITEM_CONJURED
            or string.find(clean, "Soulbound", 1, true)
            or string.find(clean, "Warbound", 1, true) then
            return true, false
        end
        -- Unbound tradeable quest/turn-in items (e.g. Small Furry Paw) carry "Quest Item" / classID 12
        -- while isBoundFlag == false; never falsely flag them as Soulbound!
        if not isKnownTradeableTurnIn and isBoundFlag ~= false and (clean == ITEM_BIND_QUEST or string.find(clean, "Quest Item", 1, true)) then
            return true, false
        end
        -- Only treat "Binds when picked up" as bound when the bag item isn't explicitly reported unbound
        if isBoundFlag ~= false and (clean == ITEM_BIND_ON_PICKUP or string.find(clean, "Binds when picked up", 1, true)) then
            return true, false
        end
        return false, false
    end

    local lines = SafeReadBagTooltipLines(bag, slot)
    for _, entry in ipairs(lines) do
        if (entry.index or 0) >= 2 then
            local isB, stopHere = lineIndicatesBound(entry.left)
            if isB then return true end
            if stopHere then break end
        end
    end
    return false
end

-- Check static VendorRecipeAlert / ProfessionMatrices catalogs for explicit bop = true recipe flags
-- Strictly ignores Trade Goods / materials (e.g. Wool Cloth, Herbs, Ore) so alt mail staging never treats them as BoP recipes.
local function IsCatalogBoPRecipe(itemID, itemLink)
    local numID = tonumber(itemID)
    if itemLink or numID then
        local _, instType, _, _, _, instClassID = C.GetItemInfoInstant(itemLink or numID)
        local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
        if tonumber(instClassID) == tradeGoodsClassID or instType == "Trade Goods" then
            return false
        end
    end
    local rawName = itemLink and C.ExtractItemName and C.ExtractItemName(itemLink) or nil
    local fullLow = rawName and string.lower(C.Trim(rawName)) or nil
    local stripped = fullLow and string.gsub(fullLow, "^[a-z]+:%s*", "") or nil
    local VRA = NS and NS.VendorRecipeAlert
    if type(VRA) == "table" then
        -- Match exact recipe name key FIRST (handles shared itemIDs where one variant is BoP and another is not)
        local keyMeta = (fullLow and type(VRA.RECIPE_META_BY_KEY) == "table" and VRA.RECIPE_META_BY_KEY[fullLow])
            or (stripped and type(VRA.RECIPE_META_BY_KEY) == "table" and VRA.RECIPE_META_BY_KEY[stripped])
            or nil
        if type(keyMeta) == "table" then
            if keyMeta.bop == true then return true end
            if keyMeta.bop == false then return false end
        end
        local idMeta = (numID and type(VRA.RECIPE_META_BY_ITEM_ID) == "table" and VRA.RECIPE_META_BY_ITEM_ID[numID]) or nil
        if type(idMeta) == "table" and idMeta.bop == true then
            return true
        end
    end
    local PM = NS and NS.ProfessionMatrices
    if type(PM) == "table" then
        for _, listKey in ipairs({ "DROP_RECIPES", "REPUTATION_RECIPES", "QUEST_RECIPES" }) do
            local tbl = PM[listKey]
            if type(tbl) == "table" then
                for _, entry in ipairs(tbl) do
                    if type(entry) == "table" and entry.bop == true then
                        if numID and tonumber(entry.itemID) == numID then
                            return true
                        end
                        if stripped and type(entry.name) == "string" then
                            local ek = string.gsub(string.lower(C.Trim(entry.name)), "^[a-z]+:%s*", "")
                            if ek == stripped then return true end
                        end
                    end
                end
            end
        end
    end
    return false
end

-- Hard protection (cannot ever be mailed): locked, utility tools, soulbound/quest, or known bop=true recipes
function MR:IsHardProtected(itemID, itemLink, bag, slot, isLocked, isBoundFlag)
    if isLocked then
        return true, "locked"
    end

    if itemID == 6948 or itemID == 2901 or itemID == 5956 or itemID == 7005 or itemID == 6218 then
        return true, "utility"
    end

    if MR:IsSoulboundOrQuest(bag, slot, isBoundFlag, itemID) then
        return true, "soulbound"
    end

    if IsCatalogBoPRecipe(itemID, itemLink) then
        return true, "soulbound"
    end

    local numID = tonumber(itemID)
    local isKnownTradeableTurnIn = (numID and TRADEABLE_QUEST_TURNIN_IDS[numID]) and true or false

    if itemLink or itemID then
        local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
        local _, _, _, _, _, itemType, _, _, _, _, _, classID, _, bindType = C.GetItemInfo(itemLink or itemID)
        if classID == nil then
            local _, instType, _, _, _, instClassID = C.GetItemInfoInstant(itemLink or itemID)
            itemType = itemType or instType
            classID = instClassID
        end
        classID = tonumber(classID)
        bindType = tonumber(bindType)
        -- Only treat Quest-class / bindType 4 items as soulbound when actually bound (not unbound tradeable turn-ins like Small Furry Paw)
        if not isKnownTradeableTurnIn and isBoundFlag ~= false and (bindType == 4 or classID == questClassID or itemType == "Quest") then
            return true, "soulbound"
        end
        -- Only trust static bindType == 1 (BoP) when container API did not explicitly report isBound == false
        if bindType == 1 and isBoundFlag ~= false then
            return true, "soulbound"
        end
    end

    return false, nil
end

-- Soft protection (addon holds): bypassed when user explicitly creates a Custom Addition for the item
function MR:IsAddonHoldProtected(itemID, itemLink, bag, slot)
    if NS and NS.SpecialtyGearGuard and type(NS.SpecialtyGearGuard.IsItemProtected) == "function" then
        local okS, prot = pcall(NS.SpecialtyGearGuard.IsItemProtected, NS.SpecialtyGearGuard, bag, slot, itemLink, itemID, nil)
        if okS and prot == true then
            return true, "specialty"
        end
    end

    if WOWEngineDB and WOWEngineDB.protectMastercraftQueue and C.IsMastercraftReserved(itemID) then
        return true, "mastercraft"
    end

    if WOWEngineDB and WOWEngineDB.protectAuctionatorPosted then
        if C and type(C.IsAuctionatorItemProtected) == "function" and C.IsAuctionatorItemProtected(itemID, itemLink) then
            return true, "auctionator"
        elseif _G.WOWEngine_AuctionatorExclude and _G.WOWEngine_AuctionatorExclude[itemID] then
            return true, "auctionator"
        end
    end

    return false, nil
end

-- FU-060: Raw Cooking / Food Crafting Material classifier (WoW: Forever 1.60.1)
-- Strictly excludes Alchemy oils fish (Oily Blackmouth, Firefin Snapper, Stonescale Eel) and cooked consumables.
local COOKING_EXACT_RAW_MATS = {
    ["stringy wolf meat"] = true, ["chunk of boar meat"] = true, ["crisp spider meat"] = true,
    ["small egg"] = true, ["slitherskin mackerel"] = true, ["raw slitherskin mackerel"] = true, ["raw brilliant smallfish"] = true,
    ["raw longjaw mud snapper"] = true, ["stringy vulture meat"] = true, ["scorpid stinger"] = true,
    ["kodo meat"] = true, ["coyote meat"] = true, ["boar ribs"] = true, ["meaty bat wing"] = true,
    ["crawler meat"] = true, ["murloc fin"] = true, ["strider meat"] = true, ["soft frenzy flesh"] = true,
    ["bear meat"] = true, ["clam meat"] = true, ["lean wolf flank"] = true, ["crab meat"] = true,
    ["crawler claw"] = true, ["murloc eye"] = true, ["goretusk liver"] = true, ["goretusk snout"] = true,
    ["condor meat"] = true, ["crocolisk meat"] = true, ["raw rainbow fin albacore"] = true,
    ["raw bristle whisker catfish"] = true, ["raw loch frenzy"] = true, ["tangy clam meat"] = true,
    ["gooey spider leg"] = true, ["red wolf meat"] = true, ["tough condor meat"] = true,
    ["raptor egg"] = true, ["raptor flesh"] = true, ["lean venison"] = true, ["turtle meat"] = true,
    ["big bear meat"] = true, ["lion meat"] = true, ["stag meat"] = true, ["mystery meat"] = true,
    ["tiger meat"] = true, ["heavy kodo meat"] = true, ["raw rockscale cod"] = true,
    ["raw mithril head trout"] = true, ["giant clam meat"] = true, ["tender crocolisk meat"] = true,
    ["tender wolf meat"] = true, ["white spider meat"] = true, ["raw summer bass"] = true,
    ["raw redgill"] = true, ["raw spotted yellowtail"] = true, ["raw sunscale salmon"] = true,
    ["raw nightfin snapper"] = true, ["raw glossy mightfish"] = true, ["zesty clam meat"] = true,
    ["giant egg"] = true, ["winter squid"] = true, ["raw winter squid"] = true, ["raw whitescale salmon"] = true,
    ["sandworm meat"] = true, ["chimaerok tenderloin"] = true, ["raw sagefish"] = true,
    ["raw greater sagefish"] = true, ["large raw mightfish"] = true, ["darkclaw lobster"] = true,
    ["deviate fish"] = true, ["runn tum tuber"] = true, ["buzzard wing"] = true,
    ["crag boar rib"] = true, ["boar intestines"] = true, ["tender crab meat"] = true,
    ["tender croc meat"] = true, ["thunder lizard tail"] = true, ["savory deviate delight"] = false,
    ["mild spices"] = true, ["hot spices"] = true, ["soothing spices"] = true,
    ["refreshing spring water"] = false, ["ice cold milk"] = false,
}

local function ClassifyCookingMaterialByName(itemName)
    if not itemName or C.IsSecret(itemName) then return nil end
    local n = string.lower(C.Trim(tostring(itemName)))
    if n == "" then return nil end
    local exact = COOKING_EXACT_RAW_MATS[n]
    if exact == true then return "Cooking" end
    if exact == false then return nil end
    -- Never hijack Alchemy oil fish or potions/elixirs
    if string.find(n, "oily blackmouth", 1, true) or string.find(n, "firefin snapper", 1, true)
        or string.find(n, "stonescale eel", 1, true) or string.find(n, "potion", 1, true)
        or string.find(n, "elixir", 1, true) or string.find(n, "flask", 1, true) then
        return nil
    end
    if string.sub(n, 1, 4) == "raw " then
        return "Cooking"
    end
    if string.find(n, " meat", 1, true) or string.find(n, " egg", 1, true)
        or string.find(n, " spices", 1, true) or string.find(n, " tenderloin", 1, true)
        or string.find(n, " venison", 1, true) or string.find(n, " flank", 1, true)
        or string.find(n, "goretusk ", 1, true) or string.find(n, "clam meat", 1, true)
        or string.find(n, "spider leg", 1, true) or string.find(n, "bat wing", 1, true)
        or string.find(n, "buzzard wing", 1, true) or string.find(n, "raptor flesh", 1, true)
        or string.find(n, "frenzy flesh", 1, true) or string.find(n, "lizard tail", 1, true)
        or string.find(n, "boar rib", 1, true) or string.find(n, "boar intestines", 1, true) then
        return "Cooking"
    end
    return nil
end

local function ClassifyTradeGoodByName(itemName)
    if not itemName or C.IsSecret(itemName) then return nil end
    local n = string.lower(itemName)

    if string.find(n, "peacebloom") or string.find(n, "silverleaf") or string.find(n, "earthroot")
        or string.find(n, "mageroyal") or string.find(n, "briarthorn") or string.find(n, "stranglekelp")
        or string.find(n, "bruiseweed") or string.find(n, "wild steelbloom") or string.find(n, "grave moss")
        or string.find(n, "kingsblood") or string.find(n, "liferoot") or string.find(n, "fadeleaf")
        or string.find(n, "goldthorn") or string.find(n, "khadgar") or string.find(n, "wintersbite")
        or string.find(n, "firebloom") or string.find(n, "lotus") or string.find(n, "arthas")
        or string.find(n, "sungrass") or string.find(n, "blindweed") or string.find(n, "ghost mushroom")
        or string.find(n, "gromsblood") or string.find(n, "sansam") or string.find(n, "dreamfoil")
        or string.find(n, "silversage") or string.find(n, "plaguebloom") or string.find(n, "icecap")
        or string.find(n, "swiftthistle") or string.find(n, "felweed") or string.find(n, "dreaming glory")
        or string.find(n, "ragveil") or string.find(n, "terocone") or string.find(n, "nightmare vine")
        or string.find(n, "mana thistle") or string.find(n, "herb") or string.find(n, "pigment") then
        return "Herb"
    end

    if string.find(n, "cloth") or string.find(n, "linen") or string.find(n, "wool")
        or string.find(n, "silk") or string.find(n, "mageweave") or string.find(n, "weave")
        or string.find(n, "bolt of ") or string.find(n, "thread") then
        return "Cloth"
    end

    if string.find(n, "dust") or string.find(n, "essence") or string.find(n, "shard")
        or string.find(n, "nexus crystal") or string.find(n, "void crystal") or string.find(n, "abyss crystal")
        or string.find(n, "maelstrom crystal") or string.find(n, "sha crystal") or string.find(n, "refulgent crystal")
        or string.find(n, "resonant crystal") or string.find(n, "vellum") or string.find(n, "pearl")
        or string.find(n, "righteous orb") then
        return "Enchanting"
    end

    if string.find(n, " ore") or string.find(n, " bar") or string.find(n, " stone")
        or string.find(n, "ingot") or string.find(n, "flux") or string.find(n, "coal")
        or string.find(n, "malachite") or string.find(n, "tigerseye") or string.find(n, "shadowgem")
        or string.find(n, "moss agate") or string.find(n, "moonstone") or string.find(n, "jade")
        or string.find(n, "citrine") or string.find(n, "aquamarine") or string.find(n, "star ruby")
        or string.find(n, "opal") or string.find(n, "sapphire") or string.find(n, "diamond")
        or string.find(n, "emerald") or string.find(n, "arcane crystal") then
        return "Ore"
    end

    if string.find(n, "leather") or string.find(n, " hide") or string.find(n, "scale")
        or string.find(n, "pelt") or string.find(n, "carapace") or string.find(n, "chitin") then
        return "Leather"
    end

    return nil
end

local function IsBankAltEnabled()
    if WOWEngineDB and type(WOWEngineDB.userPlan) == "table" and WOWEngineDB.userPlan.useBankAlt == false then
        return false
    end
    return true
end

local function IsBagOrContainerItem(classID, itemEquipLoc, itemType)
    local containerClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
    local quiverClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11
    if classID == containerClassID or classID == quiverClassID or itemEquipLoc == "INVTYPE_BAG" or itemEquipLoc == "INVTYPE_QUIVER" then
        return true
    end
    if itemType == "Container" or itemType == "Bag" or itemType == "Quiver" then
        return true
    end
    return false
end

local LINK_COLOR_QUALITY = {
    ["9d9d9d"] = 0, -- Poor (Grey)
    ["ffffff"] = 1, -- Common (White)
    ["1eff00"] = 2, -- Uncommon (Green)
    ["0070dd"] = 3, -- Rare (Blue)
    ["a335ee"] = 4, -- Epic (Purple)
    ["ff8000"] = 5, -- Legendary
}

local function InferQualityFromLink(itemLink)
    if type(itemLink) ~= "string" then return nil end
    local hex = string.match(itemLink, "|cff(%x%x%x%x%x%x)")
    if hex then
        return LINK_COLOR_QUALITY[string.lower(hex)]
    end
    return nil
end

function MR:IsMailEquippableDisenchantableBoEsEnabled()
    if WOWEngineDB and WOWEngineDB.mailEquippableDisenchantableBoEs == false then
        return false
    end
    return true
end

local function IsRedTooltipColor(r, g, b)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
        return false
    end
    return (r > 0.85 and g < 0.25 and b < 0.25)
end

-- Nil-safe check for whether a BoE armor/weapon in (bag, slot) can be equipped by the current character.
-- ONLY consulted when WOWEngineDB.mailEquippableDisenchantableBoEs == false.
function MR:IsBoEEquippableByCurrentPlayer(bag, slot, itemLink, itemID)
    local target = itemLink or itemID
    if not target then return false end

    -- 1. Verify item is an equippable type
    if C_Item and C_Item.IsEquippableItem then
        local ok, eq = pcall(C_Item.IsEquippableItem, target)
        if ok and eq == false then return false end
    elseif IsEquippableItem then
        local ok, eq = pcall(IsEquippableItem, target)
        if ok and eq == false then return false end
    end

    -- 2. Scan tooltip for red restriction lines (unlearned armor/weapon proficiency, wrong class, level req)
    if bag ~= nil and slot ~= nil then
        if C_TooltipInfo and C_TooltipInfo.GetBagItem then
            local okT, tipData = pcall(C_TooltipInfo.GetBagItem, bag, slot)
            if okT and tipData and tipData.lines then
                for i, line in ipairs(tipData.lines) do
                    if i >= 2 then
                        local lc = line.leftColor
                        local rc = line.rightColor
                        if lc and IsRedTooltipColor(lc.r, lc.g, lc.b) then
                            return false
                        end
                        if rc and IsRedTooltipColor(rc.r, rc.g, rc.b) then
                            return false
                        end
                    end
                end
            end
        else
            local tip = GetScanTooltip()
            tip:ClearLines()
            pcall(tip.SetBagItem, tip, bag, slot)
            for i = 2, tip:NumLines() do
                local left = _G["WOWEngineScanTooltipTextLeft" .. i]
                if left and left.GetTextColor then
                    local t = left:GetText()
                    if t and t ~= "" and not C.IsSecret(t) then
                        local r, g, b = left:GetTextColor()
                        if IsRedTooltipColor(r, g, b) then return false end
                    end
                end
                local right = _G["WOWEngineScanTooltipTextRight" .. i]
                if right and right.GetTextColor then
                    local t = right:GetText()
                    if t and t ~= "" and not C.IsSecret(t) then
                        local r, g, b = right:GetTextColor()
                        if IsRedTooltipColor(r, g, b) then return false end
                    end
                end
            end
        end
    end

    -- 3. Cross-client nil-safe usability check
    if C_Item and C_Item.IsUsableItem then
        local ok, usable = pcall(C_Item.IsUsableItem, target)
        if ok and usable == false then return false end
    elseif IsUsableItem then
        local ok, usable = pcall(IsUsableItem, target)
        if ok and usable == false then return false end
    end

    return true
end

function MR:ResolveCategoryForItem(itemLink, itemID, bagQuality, bag, slot)
    if not itemLink then return nil, nil end
    local itemName, _, quality, _, _, itemType, itemSubType, _, itemEquipLoc, _, _, classID, subClassID = C.GetItemInfo(itemLink)
    if classID == nil or itemEquipLoc == nil or itemEquipLoc == "" then
        local _, instType, instSubType, instEquipLoc, _, instClassID, instSubClassID = C.GetItemInfoInstant(itemLink or itemID)
        itemType = itemType or instType
        itemSubType = itemSubType or instSubType
        if not itemEquipLoc or itemEquipLoc == "" then itemEquipLoc = instEquipLoc end
        if classID == nil then classID = instClassID end
        if subClassID == nil then subClassID = instSubClassID end
    end
    classID = tonumber(classID)
    subClassID = tonumber(subClassID)
    quality = tonumber(quality) or tonumber(bagQuality) or InferQualityFromLink(itemLink)
    if not itemName then
        if itemID then C.RequestLoadItemDataByID(itemID) end
        itemName = C.ExtractItemName(itemLink)
        if not itemName then
            return nil, nil
        end
    end

    -- Check actual WoW Container / Bag / Quiver class and equip location FIRST —
    -- BEFORE any item-name keyword matching ("leather", "linen", "wool", "silk", etc.)
    -- so items like "Blue Leather Bag" are always classified as Bags/Containers.
    if IsBagOrContainerItem(classID, itemEquipLoc, itemType) then
        return "Bags", itemName
    end

    -- Check Recipe / Pattern / Schematic / Formula / Plans / Manual / Design BEFORE Armor/Weapon
    -- and BEFORE Trade Goods across ALL rarities (Common, Uncommon, Rare, Epic) so items like
    -- Rare Tailoring patterns or Learn-Later Leatherworking patterns are never misclassified or skipped.
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if classID == recipeClassID or itemType == "Recipe" or itemType == "Recipes"
        or (MR.IsRecipeItemName and MR:IsRecipeItemName(itemName)) then
        return "Recipe", itemName
    end

    -- FU-061: Check Fishing Poles BEFORE generic Weapon/DisenchantBoE so tradeable Uncommon/Rare
    -- fishing poles are routed as fishing pole upgrades/extras and NEVER sent to be disenchanted!
    if MR.IsFishingPoleItem and MR:IsFishingPoleItem(itemLink, itemID, itemName, classID, subClassID, itemSubType) then
        return "FishingPole", itemName
    end

    -- Check Armor & Weapons BEFORE trade-good name matching so BoE gear like
    -- "Rigid Leather Belt", "Linen Boots", "Jade Sword", or "Scale Bracers" is NEVER
    -- hijacked as Leather/Cloth/Ore.
    -- Applies to ALL disenchantable BoE items: Uncommon (2), Rare (3), and Epic (4)
    -- Armor/Weapons (excluding Shirts, Tabards, Bags/Quivers/Ammo Pouches).
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    local isArmorOrWeapon = (classID == weaponClassID or classID == armorClassID or itemType == "Armor" or itemType == "Weapon")
    if isArmorOrWeapon then
        if quality and (quality >= 2 and quality <= 4) then
            -- Exclude non-disenchantable equip slots (Shirts, Tabards, Bags, Ammo)
            if itemEquipLoc ~= "INVTYPE_BODY" and itemEquipLoc ~= "INVTYPE_TABARD"
                and itemEquipLoc ~= "INVTYPE_BAG" and itemEquipLoc ~= "INVTYPE_AMMO" then
                if not MR:IsMailEquippableDisenchantableBoEsEnabled()
                    and MR:IsBoEEquippableByCurrentPlayer(bag, slot, itemLink, itemID) then
                    return "__SKIP_EQUIPPABLE_BOE__", itemName
                end
                local deTargets = NS.Roster:GetCategoryTargets("DisenchantBoE")
                if type(deTargets) == "table" and #deTargets > 0 then
                    return "DisenchantBoE", itemName
                end
                if IsBankAltEnabled() then
                    return "BankAlt", itemName
                end
            end
        end
        return nil, itemName
    end

    -- Verified WoW: Forever 1.60.1 exact itemID trade-good routing overrides
    -- Includes edible raw cooking fish (e.g. Raw Winter Squid 13755, Deviate Fish 6522, Large Raw Mightfish 13893)
    -- that use classID=0 Consumable on 1.60.1; strictly excludes Alchemy oil fish (6358, 6359, 13422) & cooked foods.
    local exactTradeGoodIDs = {
        [274030] = "Enchanting", -- Malleable Essence of Nature (Dec 9 Forever raid DE trade good)
        -- Verified WoW: Forever 1.60.1 Raw Cooking Fish (1-300)
        [6291]   = "Cooking",    -- Raw Brilliant Smallfish (req 1)
        [6303]   = "Cooking",    -- Raw Slitherskin Mackerel (req 1)
        [6289]   = "Cooking",    -- Raw Longjaw Mud Snapper (req 50)
        [6317]   = "Cooking",    -- Raw Loch Frenzy (req 50)
        [6361]   = "Cooking",    -- Raw Rainbow Fin Albacore (req 50)
        [21071]  = "Cooking",    -- Raw Sagefish (req 80)
        [6522]   = "Cooking",    -- Deviate Fish (req 85, classID=0)
        [6308]   = "Cooking",    -- Raw Bristle Whisker Catfish (req 100)
        [6362]   = "Cooking",    -- Raw Rockscale Cod (req 175)
        [8365]   = "Cooking",    -- Raw Mithril Head Trout (req 175)
        [21153]  = "Cooking",    -- Raw Greater Sagefish (req 175)
        [4603]   = "Cooking",    -- Raw Spotted Yellowtail (req 225)
        [13758]  = "Cooking",    -- Raw Redgill (req 225)
        [13754]  = "Cooking",    -- Raw Glossy Mightfish (req 225)
        [13756]  = "Cooking",    -- Raw Summer Bass (req 240)
        [13755]  = "Cooking",    -- Raw Winter Squid (req 240, classID=0)
        [13759]  = "Cooking",    -- Raw Nightfin Snapper (req 250)
        [13760]  = "Cooking",    -- Raw Sunscale Salmon (req 250)
        [13889]  = "Cooking",    -- Raw Whitescale Salmon (req 275)
        [13888]  = "Cooking",    -- Darkclaw Lobster (req 275)
        [13893]  = "Cooking",    -- Large Raw Mightfish (req 275, classID=0)
    }
    if itemID and exactTradeGoodIDs[itemID] then
        return exactTradeGoodIDs[itemID], itemName
    end

    if classID == 7 then -- Tradeskill / Trade Goods
        if subClassID == 5 then return "Cloth", itemName end
        if subClassID == 12 then return "Enchanting", itemName end
        if subClassID == 9 or subClassID == 16 then return "Herb", itemName end
        if subClassID == 7 or subClassID == 1 or subClassID == 4 then return "Ore", itemName end
        if subClassID == 6 then return "Leather", itemName end
        if subClassID == 8 then return "Cooking", itemName end
    end

    local knownSubTypes = {
        ["Cloth"] = "Cloth",
        ["Enchanting"] = "Enchanting",
        ["Herb"] = "Herb",
        ["Inscription"] = "Herb",
        ["Metal & Stone"] = "Ore",
        ["Ore"] = "Ore",
        ["Parts"] = "Ore",
        ["Jewelcrafting"] = "Ore",
        ["Leather"] = "Leather",
        ["Cooking"] = "Cooking",
        ["Meat"] = "Cooking",
    }
    if itemSubType and knownSubTypes[itemSubType] then
        return knownSubTypes[itemSubType], itemName
    end

    local cat = ClassifyTradeGoodByName(itemName)
    if cat then return cat, itemName end

    -- FU-060: Raw Cooking / food crafting materials (strictly excludes Consumables classID=0 cooked foods/drinks/potions)
    local consumableClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
    if classID ~= consumableClassID then
        local cookCat = ClassifyCookingMaterialByName(itemName)
        if cookCat then return cookCat, itemName end
    end

    return nil, itemName
end

-- ============================================================
-- FU-049: COMPREHENSION SCROLL DETECTOR (WoW: Forever 1.60.1)
-- Strictly preserves bag/container classID/INVTYPE_BAG & material safeguards.
-- ============================================================
local STANDARD_STAT_SCROLLS = {
    ["scroll of agility"] = true,
    ["scroll of intellect"] = true,
    ["scroll of protection"] = true,
    ["scroll of spirit"] = true,
    ["scroll of stamina"] = true,
    ["scroll of strength"] = true,
}

local function IsStandardStatScrollName(lowName)
    if type(lowName) ~= "string" or lowName == "" then return false end
    for prefix in pairs(STANDARD_STAT_SCROLLS) do
        if string.sub(lowName, 1, #prefix) == prefix then
            return true
        end
    end
    return false
end

function MR:InspectComprehensionScroll(bag, slot, itemLink, itemID, itemName)
    if not itemLink and not itemID and not itemName then return nil end
    local name, _, _, _, _, itemType, _, _, itemEquipLoc, _, _, classID = C.GetItemInfo(itemLink or itemID)
    if classID == nil or not itemEquipLoc or itemEquipLoc == "" then
        local _, instType, _, instEquipLoc, _, instClassID = C.GetItemInfoInstant(itemLink or itemID)
        itemType = itemType or instType
        if not itemEquipLoc or itemEquipLoc == "" then itemEquipLoc = instEquipLoc end
        if classID == nil then classID = instClassID end
    end
    classID = tonumber(classID)
    local cleanName = itemName or name or (itemLink and C.ExtractItemName and C.ExtractItemName(itemLink)) or nil
    if type(cleanName) ~= "string" or cleanName == "" then return nil end

    -- Keep bag/container, weapon/armor, recipe, and trade-good safeguards 100% intact
    if IsBagOrContainerItem(classID, itemEquipLoc, itemType) then return nil end
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    local tradeGoodsClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if classID == weaponClassID or classID == armorClassID or classID == tradeGoodsClassID or classID == recipeClassID then
        return nil
    end

    local lowName = string.lower(C.Trim(cleanName))
    if IsStandardStatScrollName(lowName) then
        return nil
    end

    local isComp = false
    local reqSkill = nil

    -- 1. WoW: Forever undeciphered Mage Comprehension scrolls use "Scroll: <Name>" prefix or mention Comprehension
    if string.sub(lowName, 1, 7) == "scroll:" then
        isComp = true
    elseif string.find(lowName, "scroll", 1, true)
        and (string.find(lowName, "comprehension", 1, true)
            or string.find(lowName, "comprehend", 1, true)
            or string.find(lowName, "undeciphered", 1, true)
            or string.find(lowName, "decipher", 1, true)) then
        isComp = true
    end

    -- 2. Nil-safe tooltip check: detects Comprehension scrolls AND always extracts required Comprehension level
    if bag ~= nil and slot ~= nil
        and (isComp or string.find(lowName, "scroll", 1, true) or string.find(lowName, "parchment", 1, true) or string.find(lowName, "note", 1, true)) then
        local lines = SafeReadBagTooltipLines(bag, slot)
        for _, entry in ipairs(lines) do
            local lt = entry.left and StripColorCodes(entry.left) or nil
            if lt and lt ~= "" then
                local lLow = string.lower(lt)
                if string.find(lLow, "comprehension", 1, true)
                    or string.find(lLow, "comprehend scroll", 1, true)
                    or string.find(lLow, "decipher", 1, true) then
                    isComp = true
                    local reqNum = string.match(lLow, "comprehension%s*%((%d+)%)")
                        or string.match(lLow, "comprehension%s+(%d+)")
                    if reqNum then
                        reqSkill = tonumber(reqNum)
                        break
                    end
                end
            end
        end
    end

    if not isComp then return nil end
    return {
        name = cleanName,
        itemID = tonumber(itemID) or (itemLink and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil,
        reqSkill = reqSkill,
    }
end

-- ============================================================
-- FU-050: BOE REPUTATION GENERATOR DETECTOR (WoW: Forever 1.60.1)
-- Name & tooltip based (zero unconfirmed PTR IDs); strictly excludes BoP/bags/gear/core trade goods.
-- ============================================================
local BOE_REP_EXACT = {
    -- Argent Dawn
    ["core of elements"]        = { faction = "Argent Dawn",         shortTag = "AD" },
    ["crypt fiend parts"]       = { faction = "Argent Dawn",         shortTag = "AD" },
    ["bone fragments"]          = { faction = "Argent Dawn",         shortTag = "AD" },
    ["dark iron scraps"]        = { faction = "Argent Dawn",         shortTag = "AD" },
    ["savage frond"]            = { faction = "Argent Dawn",         shortTag = "AD" },
    -- Cenarion Circle
    ["encrypted twilight text"] = { faction = "Cenarion Circle",     shortTag = "CC" },
    ["abyssal crest"]           = { faction = "Cenarion Circle",     shortTag = "CC" },
    ["abyssal signet"]          = { faction = "Cenarion Circle",     shortTag = "CC" },
    ["abyssal scepter"]         = { faction = "Cenarion Circle",     shortTag = "CC" },
    ["twilight cultist cowl"]   = { faction = "Cenarion Circle",     shortTag = "CC" },
    ["twilight cultist mantle"] = { faction = "Cenarion Circle",     shortTag = "CC" },
    ["twilight cultist robe"]   = { faction = "Cenarion Circle",     shortTag = "CC" },
    -- Zandalar Tribe (ZG Bijous & Coins)
    ["red hakkari bijou"]       = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["blue hakkari bijou"]      = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["yellow hakkari bijou"]    = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["orange hakkari bijou"]    = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["green hakkari bijou"]     = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["purple hakkari bijou"]    = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["bronze hakkari bijou"]    = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["silver hakkari bijou"]    = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["gold hakkari bijou"]      = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["zulian coin"]             = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["razzashi coin"]           = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["hakkari coin"]            = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["sandfury coin"]           = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["skullsplitter coin"]      = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["bloodscalp coin"]         = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["gurubashi coin"]          = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["vilebranch coin"]         = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    ["witherbark coin"]         = { faction = "Zandalar Tribe",      shortTag = "ZG" },
    -- Thorium Brotherhood (pure rep items only; never hijacks core mining/leather/herb trade goods)
    ["dark iron residue"]       = { faction = "Thorium Brotherhood", shortTag = "TB" },
    ["incendosaur scale"]       = { faction = "Thorium Brotherhood", shortTag = "TB" },
    ["fiery core"]              = { faction = "Thorium Brotherhood", shortTag = "TB" },
    ["lava core"]               = { faction = "Thorium Brotherhood", shortTag = "TB" },
    ["blood of the mountain"]   = { faction = "Thorium Brotherhood", shortTag = "TB" },
    -- Timbermaw Hold (tradeable variants only; BoP versions are already blocked by IsHardProtected)
    ["blackmaw pouch"]          = { faction = "Timbermaw Hold",      shortTag = "TM" },
    ["deadwood headdress feather"] = { faction = "Timbermaw Hold",   shortTag = "TM" },
    ["winterfall spirit beads"] = { faction = "Timbermaw Hold",      shortTag = "TM" },
    -- Shen'dralar
    ["pristine black diamond"]  = { faction = "Shen'dralar",         shortTag = "SD" },
    ["libram of rapidity"]      = { faction = "Shen'dralar",         shortTag = "SD" },
    ["libram of focus"]         = { faction = "Shen'dralar",         shortTag = "SD" },
    ["libram of protection"]    = { faction = "Shen'dralar",         shortTag = "SD" },
    ["libram of rumination"]    = { faction = "Shen'dralar",         shortTag = "SD" },
    ["libram of constitution"]  = { faction = "Shen'dralar",         shortTag = "SD" },
    ["libram of tenacity"]      = { faction = "Shen'dralar",         shortTag = "SD" },
    ["libram of resilience"]    = { faction = "Shen'dralar",         shortTag = "SD" },
    ["libram of voracity"]      = { faction = "Shen'dralar",         shortTag = "SD" },
}

local REP_SHORT_BY_FACTION = {
    ["Argent Dawn"]          = "AD",
    ["Cenarion Circle"]      = "CC",
    ["Zandalar Tribe"]       = "ZG",
    ["Thorium Brotherhood"]  = "TB",
    ["Timbermaw Hold"]       = "TM",
    ["Shen'dralar"]          = "SD",
    ["WoW Forever Factions"] = "FOV",
}

local CORE_PROTECTED_CATS = {
    ["Herb"] = true,
    ["Cloth"] = true,
    ["Ore"] = true,
    ["Leather"] = true,
    ["Enchanting"] = true,
    ["Bags"] = true,
    ["Recipe"] = true,
}

function MR:InspectBoERepItem(bag, slot, itemLink, itemID, itemName, resolvedCat, charName)
    if not itemLink and not itemID and not itemName then return nil end
    local name, _, _, _, _, itemType, _, _, itemEquipLoc, _, _, classID = C.GetItemInfo(itemLink or itemID)
    if classID == nil or not itemEquipLoc or itemEquipLoc == "" then
        local _, instType, _, instEquipLoc, _, instClassID = C.GetItemInfoInstant(itemLink or itemID)
        itemType = itemType or instType
        if not itemEquipLoc or itemEquipLoc == "" then itemEquipLoc = instEquipLoc end
        if classID == nil then classID = instClassID end
    end
    classID = tonumber(classID)
    local cleanName = itemName or name or (itemLink and C.ExtractItemName and C.ExtractItemName(itemLink)) or nil
    if type(cleanName) ~= "string" or cleanName == "" then return nil end

    -- Strictly keep bag/container & recipe safeguards intact
    if IsBagOrContainerItem(classID, itemEquipLoc, itemType) then return nil end
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if classID == recipeClassID or resolvedCat == "Recipe" or resolvedCat == "Bags" then
        return nil
    end

    local lowName = string.lower(C.Trim(cleanName))
    local numID = tonumber(itemID) or (itemLink and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil

    -- 1. Per-character custom BoE Rep items configured by user (explicit opt-in)
    if NS and NS.Roster and type(NS.Roster.GetRepConfigForChar) == "function" then
        local cfg = NS.Roster:GetRepConfigForChar(charName or C.GetPlayerName())
        if type(cfg) == "table" and type(cfg.customItems) == "table" then
            for _, entry in ipairs(cfg.customItems) do
                if type(entry) == "table" then
                    local matched = (numID and entry.itemID and tonumber(entry.itemID) == numID)
                        or (type(entry.keyword) == "string" and entry.keyword ~= "" and string.find(lowName, string.lower(entry.keyword), 1, true))
                    if matched then
                        local fk = entry.faction or "WoW Forever Factions"
                        return { name = cleanName, itemID = numID, faction = fk, shortTag = REP_SHORT_BY_FACTION[fk] or "Rep" }
                    end
                end
            end
        end
    end

    -- 2. Built-in WoW: Forever 1.60.1 BoE Reputation Generator items
    local exact = BOE_REP_EXACT[lowName]
    if exact then
        return { name = cleanName, itemID = numID, faction = exact.faction, shortTag = exact.shortTag }
    end

    -- Never hijack core profession materials or standard armor/weapon BoEs in generic tooltip detection
    if resolvedCat and CORE_PROTECTED_CATS[resolvedCat] then return nil end
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    if classID == weaponClassID or classID == armorClassID then return nil end

    -- 3. Tooltip fallback for unbound WoW: Forever faction rep tokens (Favor / Nightclaw / Hyjal / etc.)
    if bag ~= nil and slot ~= nil then
        local lines = SafeReadBagTooltipLines(bag, slot)
        for _, entry in ipairs(lines) do
            local lt = entry.left and StripColorCodes(entry.left) or nil
            if lt and lt ~= "" then
                local lLow = string.lower(lt)
                if string.find(lLow, "reputation with", 1, true)
                    or string.find(lLow, "standing with", 1, true)
                    or string.find(lLow, "merchant's favor", 1, true)
                    or string.find(lLow, "nightclaw druids", 1, true)
                    or string.find(lLow, "guardians of hyjal", 1, true) then
                    return { name = cleanName, itemID = numID, faction = "WoW Forever Factions", shortTag = "FOV" }
                end
            end
        end
    end

    return nil
end

local function HasAttachmentInSlot(i)
    if HasSendMailItem then
        return HasSendMailItem(i)
    elseif GetSendMailItem then
        return GetSendMailItem(i) ~= nil
    end
    return false
end

local function ClearAllStagedMail()
    MR._mailSessionTouched = true
    MR:SafeReleaseCursor(false, false)
    -- Prefer Blizzard's ClearSendMail() which synchronously unlocks all staged bag slots
    if ClearSendMail then
        pcall(ClearSendMail)
    end
    local maxAttach = ATTACHMENTS_MAX_SEND or 12
    for i = 1, maxAttach do
        if HasAttachmentInSlot(i) then
            pcall(ClickSendMailItemButton, i, true)
        end
    end
    MR:SafeReleaseCursor(true, false)
end

-- ERR-055: Detach any already-staged outgoing SendMail slot matching a newly excluded item
function MR:DetachExcludedItemFromMail(itemID, itemName)
    if not (MR.isMailboxOpen or SafeIsFrameShown(MailFrame) or SafeIsFrameShown(SendMailFrame)) then
        MR:SafeReleaseCursor(true, true)
        return 0
    end

    local targetID = tonumber(itemID)
    local targetLow = (type(itemName) == "string" and itemName ~= "") and string.lower(C.Trim(itemName)) or nil
    local maxAttach = ATTACHMENTS_MAX_SEND or 12
    local detached = 0
    local remaining = 0
    local playerName = C.GetPlayerName and C.GetPlayerName() or nil

    for i = 1, maxAttach do
        if HasAttachmentInSlot(i) then
            local attName, attID = nil, nil
            if type(GetSendMailItem) == "function" then
                local okG, n, idOrTex = pcall(GetSendMailItem, i)
                if okG then
                    attName = (type(n) == "string") and n or nil
                    if type(idOrTex) == "number" then
                        attID = idOrTex
                    end
                end
            end
            if type(GetSendMailItemLink) == "function" then
                local okL, attLink = pcall(GetSendMailItemLink, i)
                if okL and attLink then
                    attID = attID or C.ExtractItemID(attLink)
                    attName = attName or C.ExtractItemName(attLink)
                end
            end

            local matched = false
            if targetID and attID and tonumber(attID) == targetID then
                matched = true
            elseif targetLow and attName and attName ~= "" then
                local attLow = string.lower(C.Trim(attName))
                if attLow == targetLow or string.find(attLow, targetLow, 1, true) then
                    matched = true
                end
            end
            if not matched and NS and NS.Roster and type(NS.Roster.IsItemExcludedForChar) == "function" then
                if NS.Roster:IsItemExcludedForChar(playerName, attName, attID) then
                    matched = true
                end
            end

            if matched then
                MR._mailSessionTouched = true
                pcall(ClickSendMailItemButton, i, true)
                detached = detached + 1
            else
                remaining = remaining + 1
            end
        end
    end

    if detached > 0 then
        if remaining == 0 then
            if ClearSendMail then
                pcall(ClearSendMail)
            end
            MR.stagedCount = 0
            MR.currentRecipient = nil
            MR.pendingRRAdvances = {}
        else
            MR.stagedCount = remaining
        end
        if SendMailFrame_CanSend then
            pcall(SendMailFrame_CanSend)
        end
        MR:SafeReleaseCursor(true, false)
        NS:Print(string.format("|cff00ff00Unlocked & detached %d newly excluded item(s)|r from Send Mail slots.", detached))
    else
        MR:SafeReleaseCursor(true, true)
    end
    return detached
end

-- ERR-055: Centralized mailbox-close / cancel lock release (guarantees zero orphaned bag/cursor locks)
function MR:ReleaseAllMailLocks(reason, opts)
    if MR._releasingMailLocks then return end
    MR._releasingMailLocks = true
    opts = opts or {}

    local hadStaged = (MR.stagedCount or 0) > 0
    local hadAttachments = false
    local maxAttach = ATTACHMENTS_MAX_SEND or 12
    for i = 1, maxAttach do
        if HasAttachmentInSlot(i) then
            hadAttachments = true
            break
        end
    end
    local shouldReleaseCursor = MR._mailSessionTouched or hadStaged or hadAttachments or (opts.forceCursorClear == true)

    if opts.markClosed then
        MR.isMailboxOpen = false
    end
    MR.isSending = false
    MR.stagedCount = 0
    MR.currentRecipient = nil
    MR.pendingRRAdvances = {}
    MR.greyPromptQueue = {}
    if MR.greyPromptFrame and SafeIsFrameShown(MR.greyPromptFrame) then
        pcall(MR.greyPromptFrame.Hide, MR.greyPromptFrame)
    end
    MR:SetMastercraftManualOverride(false)

    -- Synchronously detach every staged SendMail attachment so Blizzard unlocks all bag slots cleanly
    if opts.closeMailbox ~= false and (hadAttachments or hadStaged or MR._mailSessionTouched) then
        if ClearSendMail then
            pcall(ClearSendMail)
        end
        for i = 1, maxAttach do
            if HasAttachmentInSlot(i) then
                pcall(ClickSendMailItemButton, i, true)
            end
        end
    end

    if shouldReleaseCursor or (type(CursorHasItem) == "function" and CursorHasItem() and opts.closeMailbox ~= false) then
        MR:SafeReleaseCursor(true, false)
    end

    MR._mailSessionTouched = false
    MR._releasingMailLocks = false
end

function MR:EnsureMailFrameCloseHooks()
    if MR._mailFrameHooksInstalled then return end
    local hookedAny = false
    if MailFrame and type(MailFrame.HookScript) == "function" then
        pcall(MailFrame.HookScript, MailFrame, "OnHide", function()
            MR:ReleaseAllMailLocks("MailFrame:OnHide", { closeMailbox = true, markClosed = true })
        end)
        hookedAny = true
    end
    if SendMailFrame and type(SendMailFrame.HookScript) == "function" then
        pcall(SendMailFrame.HookScript, SendMailFrame, "OnHide", function()
            MR:ReleaseAllMailLocks("SendMailFrame:OnHide", { closeMailbox = true, markClosed = false })
        end)
        hookedAny = true
    end
    if hookedAny then
        MR._mailFrameHooksInstalled = true
    end
end

-- P1 Bugfix: Safely attach a single bag slot to SendMail without ever leaving an item stuck/locked on cursor or in bag
local function SafeAttachBagSlotToMail(bag, slot, emptySlot)
    if bag == nil or slot == nil or not emptySlot then return false end
    MR._mailSessionTouched = true
    MR:SafeReleaseCursor(false, false)
    local _, _, isLockedNow = C.GetContainerItemDetails(bag, slot)
    if isLockedNow then
        return false
    end
    local okPick = pcall(C.PickupContainerItem, bag, slot)
    if not okPick then
        MR:SafeReleaseCursor(true)
        return false
    end
    if type(CursorHasItem) == "function" and not CursorHasItem() then
        return false
    end
    local okClick = pcall(ClickSendMailItemButton, emptySlot)
    local attached = okClick and HasAttachmentInSlot(emptySlot)
    if (not attached) or (type(CursorHasItem) == "function" and CursorHasItem()) then
        MR:SafeReleaseCursor(true)
        if not attached then
            return false
        end
    end
    return true
end

local function FindFirstEmptyMailSlot(maxAttach)
    for i = 1, maxAttach do
        if not HasAttachmentInSlot(i) then
            return i
        end
    end
    return nil
end

-- ============================================================
-- SKILL-AWARE NEXT-IN-LINE MATERIAL ROUTER & RECIPE SORTER
-- (100% Blizzard TOS Compliant & Nil-Safe — WoW Forever 16001)
-- ============================================================

MR.RECIPE_UPCOMING_WINDOW = 50

local RECIPE_PREFIXES = {
    "pattern:", "plans:", "schematic:", "formula:", "recipe:", "manual:",
    "design:", "technique:", "book:", "tome:", "codex:", "guide:",
    "expert first aid", "expert fishing", "expert cookbook",
}

-- Dynamic WoW Enum.ItemRecipeSubclass -> canonical profession mapping (with Classic/Forever numeric fallback)
local RECIPE_SUBCLASS_TO_PROF = {
    [1]  = "Leatherworking",
    [2]  = "Tailoring",
    [3]  = "Engineering",
    [4]  = "Blacksmithing",
    [5]  = "Cooking",
    [6]  = "Alchemy",
    [7]  = "First Aid",
    [8]  = "Enchanting",
    [9]  = "Fishing",
    [10] = "Jewelcrafting",
    [11] = "Inscription",
}
if type(Enum) == "table" and type(Enum.ItemRecipeSubclass) == "table" then
    local rs = Enum.ItemRecipeSubclass
    if type(rs.Leatherworking) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Leatherworking] = "Leatherworking" end
    if type(rs.Tailoring) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Tailoring] = "Tailoring" end
    if type(rs.Engineering) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Engineering] = "Engineering" end
    if type(rs.Blacksmithing) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Blacksmithing] = "Blacksmithing" end
    if type(rs.Cooking) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Cooking] = "Cooking" end
    if type(rs.Alchemy) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Alchemy] = "Alchemy" end
    if type(rs.FirstAid) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.FirstAid] = "First Aid" end
    if type(rs.Enchanting) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Enchanting] = "Enchanting" end
    if type(rs.Fishing) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Fishing] = "Fishing" end
    if type(rs.Jewelcrafting) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Jewelcrafting] = "Jewelcrafting" end
    if type(rs.Inscription) == "number" then RECIPE_SUBCLASS_TO_PROF[rs.Inscription] = "Inscription" end
end

local KNOWN_PROFS_LOWER = {
    ["herbalism"]      = "Herbalism",
    ["alchemy"]        = "Alchemy",
    ["enchanting"]     = "Enchanting",
    ["mining"]         = "Mining",
    ["blacksmithing"]  = "Blacksmithing",
    ["engineering"]    = "Engineering",
    ["jewelcrafting"]  = "Jewelcrafting",
    ["leatherworking"] = "Leatherworking",
    ["skinning"]       = "Skinning",
    ["tailoring"]      = "Tailoring",
    ["inscription"]    = "Inscription",
    ["cooking"]        = "Cooking",
    ["fishing"]        = "Fishing",
    ["first aid"]      = "First Aid",
}

local PROF_TO_MAIL_CAT = {
    Tailoring      = "Cloth",
    Leatherworking = "Leather",
    Skinning       = "Leather",
    Alchemy        = "Herb",
    Herbalism      = "Herb",
    Inscription    = "Herb",
    Blacksmithing  = "Ore",
    Engineering    = "Ore",
    Jewelcrafting  = "Ore",
    Mining         = "Ore",
    Enchanting     = "Enchanting",
    Cooking        = "Cooking",
}

local CATEGORY_CRAFT_PROFS = {
    Cloth      = { "Tailoring" },
    Herb       = { "Alchemy", "Inscription" },
    Ore        = { "Blacksmithing", "Engineering", "Jewelcrafting", "Mining" },
    Leather    = { "Leatherworking" },
    Enchanting = { "Enchanting" },
    Cooking    = { "Cooking" },
}

-- WoW: Forever (Lv 1-60 / 1-300) material brackets: { minSkill, maxSkill, profs = { { prof, minSkill, maxSkill, isSub, linenFAPriority } } }
local function MakeSingleProfTier(profList, minSk, maxSk)
    local out = {}
    for _, p in ipairs(profList) do
        table.insert(out, { prof = p, minSkill = minSk, maxSkill = maxSk, isSub = false })
    end
    return { minSkill = minSk, maxSkill = maxSk, profs = out }
end

local TIER_CLOTH_LINEN     = { minSkill = 1,   maxSkill = 100, profs = { { prof = "First Aid", minSkill = 0,   maxSkill = 80,  isSub = true, linenFAPriority = true }, { prof = "Tailoring", minSkill = 1,   maxSkill = 100, isSub = false } } }
local TIER_CLOTH_WOOL      = { minSkill = 75,  maxSkill = 150, profs = { { prof = "Tailoring", minSkill = 75,  maxSkill = 150, isSub = false }, { prof = "First Aid", minSkill = 75,  maxSkill = 150, isSub = true } } }
local TIER_CLOTH_SILK      = { minSkill = 125, maxSkill = 225, profs = { { prof = "Tailoring", minSkill = 125, maxSkill = 215, isSub = false }, { prof = "First Aid", minSkill = 150, maxSkill = 225, isSub = true } } }
local TIER_CLOTH_MAGEWEAVE = { minSkill = 200, maxSkill = 275, profs = { { prof = "Tailoring", minSkill = 200, maxSkill = 275, isSub = false }, { prof = "First Aid", minSkill = 225, maxSkill = 260, isSub = true } } }
local TIER_CLOTH_RUNECLOTH = { minSkill = 250, maxSkill = 300, profs = { { prof = "Tailoring", minSkill = 250, maxSkill = 300, isSub = false }, { prof = "First Aid", minSkill = 260, maxSkill = 300, isSub = true } } }
local TIER_CLOTH_FELCLOTH  = MakeSingleProfTier({ "Tailoring" }, 265, 300)
local TIER_CLOTH_MOONCLOTH = MakeSingleProfTier({ "Tailoring" }, 250, 300)

local TIER_BOLT_LINEN      = MakeSingleProfTier({ "Tailoring" }, 1,   100)
local TIER_BOLT_WOOL       = MakeSingleProfTier({ "Tailoring" }, 75,  150)
local TIER_BOLT_SILK       = MakeSingleProfTier({ "Tailoring" }, 125, 215)
local TIER_BOLT_MAGEWEAVE  = MakeSingleProfTier({ "Tailoring" }, 200, 275)
local TIER_BOLT_RUNECLOTH  = MakeSingleProfTier({ "Tailoring" }, 250, 300)

local TIER_LEATHER_SCRAPS  = MakeSingleProfTier({ "Leatherworking" }, 1,   55)
local TIER_LEATHER_LIGHT   = MakeSingleProfTier({ "Leatherworking" }, 1,   115)
local TIER_LEATHER_MEDIUM  = MakeSingleProfTier({ "Leatherworking" }, 85,  175)
local TIER_LEATHER_HEAVY   = MakeSingleProfTier({ "Leatherworking" }, 150, 230)
local TIER_LEATHER_THICK   = MakeSingleProfTier({ "Leatherworking" }, 200, 280)
local TIER_LEATHER_RUGGED  = MakeSingleProfTier({ "Leatherworking" }, 250, 300)
local TIER_LEATHER_ENDGAME = MakeSingleProfTier({ "Leatherworking" }, 275, 300)

local ORE_CRAFT_PROFS      = { "Blacksmithing", "Engineering", "Jewelcrafting", "Mining" }
local BAR_CRAFT_PROFS      = { "Blacksmithing", "Engineering", "Jewelcrafting" }
local TIER_STONE_ROUGH     = MakeSingleProfTier(BAR_CRAFT_PROFS, 1,   65)
local TIER_ORE_COPPER      = MakeSingleProfTier(ORE_CRAFT_PROFS, 1,   100)
local TIER_BAR_COPPER      = MakeSingleProfTier(BAR_CRAFT_PROFS, 1,   100)
local TIER_STONE_COARSE    = MakeSingleProfTier(BAR_CRAFT_PROFS, 65,  125)
local TIER_ORE_TIN         = MakeSingleProfTier(ORE_CRAFT_PROFS, 65,  155)
local TIER_BAR_BRONZE      = MakeSingleProfTier(BAR_CRAFT_PROFS, 65,  155)
local TIER_ORE_SILVER      = MakeSingleProfTier(ORE_CRAFT_PROFS, 75,  175)
local TIER_BAR_SILVER      = MakeSingleProfTier(BAR_CRAFT_PROFS, 75,  175)
local TIER_STONE_HEAVY     = MakeSingleProfTier(BAR_CRAFT_PROFS, 125, 185)
local TIER_ORE_IRON        = MakeSingleProfTier(ORE_CRAFT_PROFS, 125, 205)
local TIER_BAR_IRON        = MakeSingleProfTier(BAR_CRAFT_PROFS, 125, 205)
local TIER_ORE_GOLD        = MakeSingleProfTier(ORE_CRAFT_PROFS, 155, 225)
local TIER_BAR_GOLD        = MakeSingleProfTier(BAR_CRAFT_PROFS, 155, 225)
local TIER_STONE_SOLID     = MakeSingleProfTier(BAR_CRAFT_PROFS, 175, 250)
local TIER_ORE_MITHRIL     = MakeSingleProfTier(ORE_CRAFT_PROFS, 175, 265)
local TIER_BAR_MITHRIL     = MakeSingleProfTier(BAR_CRAFT_PROFS, 175, 265)
local TIER_ORE_TRUESILVER  = MakeSingleProfTier(ORE_CRAFT_PROFS, 230, 285)
local TIER_BAR_TRUESILVER  = MakeSingleProfTier(BAR_CRAFT_PROFS, 230, 285)
local TIER_STONE_DENSE     = MakeSingleProfTier(BAR_CRAFT_PROFS, 250, 300)
local TIER_ORE_THORIUM     = MakeSingleProfTier(ORE_CRAFT_PROFS, 245, 300)
local TIER_BAR_THORIUM     = MakeSingleProfTier(BAR_CRAFT_PROFS, 245, 300)
local TIER_ORE_ENDGAME     = MakeSingleProfTier(ORE_CRAFT_PROFS, 275, 300)
local TIER_BAR_ENDGAME     = MakeSingleProfTier(BAR_CRAFT_PROFS, 275, 300)

local HERB_CRAFT_PROFS     = { "Alchemy", "Inscription" }
local TIER_HERB_T1         = MakeSingleProfTier(HERB_CRAFT_PROFS, 1,   85)
local TIER_HERB_T2         = MakeSingleProfTier(HERB_CRAFT_PROFS, 15,  105)
local TIER_HERB_T3         = MakeSingleProfTier(HERB_CRAFT_PROFS, 50,  135)
local TIER_HERB_T4         = MakeSingleProfTier(HERB_CRAFT_PROFS, 85,  165)
local TIER_HERB_T5         = MakeSingleProfTier(HERB_CRAFT_PROFS, 115, 200)
local TIER_HERB_T6         = MakeSingleProfTier(HERB_CRAFT_PROFS, 150, 230)
local TIER_HERB_T7         = MakeSingleProfTier(HERB_CRAFT_PROFS, 185, 260)
local TIER_HERB_T8         = MakeSingleProfTier(HERB_CRAFT_PROFS, 210, 285)
local TIER_HERB_T9         = MakeSingleProfTier(HERB_CRAFT_PROFS, 245, 300)

local TIER_ENCH_T1         = MakeSingleProfTier({ "Enchanting" }, 1,   125)
local TIER_ENCH_T1B        = MakeSingleProfTier({ "Enchanting" }, 70,  150)
local TIER_ENCH_T2         = MakeSingleProfTier({ "Enchanting" }, 100, 185)
local TIER_ENCH_T2B        = MakeSingleProfTier({ "Enchanting" }, 135, 200)
local TIER_ENCH_T3         = MakeSingleProfTier({ "Enchanting" }, 150, 235)
local TIER_ENCH_T3B        = MakeSingleProfTier({ "Enchanting" }, 175, 250)
local TIER_ENCH_T4         = MakeSingleProfTier({ "Enchanting" }, 200, 280)
local TIER_ENCH_T4B        = MakeSingleProfTier({ "Enchanting" }, 225, 290)
local TIER_ENCH_T5         = MakeSingleProfTier({ "Enchanting" }, 250, 300)

-- FU-060 / ERR-058: WoW: Forever 1.60.1 (1-300) Cooking / Food Crafting Material Brackets
local TIER_COOK_T1         = MakeSingleProfTier({ "Cooking" }, 1,   85)
local TIER_COOK_T2         = MakeSingleProfTier({ "Cooking" }, 50,  155)
local TIER_COOK_T3         = MakeSingleProfTier({ "Cooking" }, 130, 225)
local TIER_COOK_175        = MakeSingleProfTier({ "Cooking" }, 175, 240)
local TIER_COOK_T4         = MakeSingleProfTier({ "Cooking" }, 225, 285)
local TIER_COOK_T5         = MakeSingleProfTier({ "Cooking" }, 275, 300)

local REAGENT_TIER_BY_ID = {
    -- Raw Cloth & Bolts
    [2589]  = TIER_CLOTH_LINEN,     [2592]  = TIER_CLOTH_WOOL,      [4306]  = TIER_CLOTH_SILK,
    [4338]  = TIER_CLOTH_MAGEWEAVE, [14047] = TIER_CLOTH_RUNECLOTH, [14256] = TIER_CLOTH_FELCLOTH,
    [14342] = TIER_CLOTH_MOONCLOTH,
    [2996]  = TIER_BOLT_LINEN,      [2997]  = TIER_BOLT_WOOL,       [4305]  = TIER_BOLT_SILK,
    [4339]  = TIER_BOLT_MAGEWEAVE,  [14048] = TIER_BOLT_RUNECLOTH,
    -- Leather / Hides
    [2934]  = TIER_LEATHER_SCRAPS,  [2318]  = TIER_LEATHER_LIGHT,   [783]   = TIER_LEATHER_LIGHT,
    [2319]  = TIER_LEATHER_MEDIUM,  [4232]  = TIER_LEATHER_MEDIUM,  [4234]  = TIER_LEATHER_HEAVY,
    [4235]  = TIER_LEATHER_HEAVY,   [4304]  = TIER_LEATHER_THICK,   [8169]  = TIER_LEATHER_THICK,
    [8170]  = TIER_LEATHER_RUGGED,  [8171]  = TIER_LEATHER_RUGGED,  [15417] = TIER_LEATHER_ENDGAME,
    [17012] = TIER_LEATHER_ENDGAME, [15416] = TIER_LEATHER_ENDGAME,
    -- Ore / Stone / Bars
    [2835]  = TIER_STONE_ROUGH,     [2770]  = TIER_ORE_COPPER,      [2840]  = TIER_BAR_COPPER,
    [2836]  = TIER_STONE_COARSE,    [2771]  = TIER_ORE_TIN,         [2841]  = TIER_BAR_BRONZE,
    [2775]  = TIER_ORE_SILVER,      [2842]  = TIER_BAR_SILVER,      [2838]  = TIER_STONE_HEAVY,
    [2772]  = TIER_ORE_IRON,        [3575]  = TIER_BAR_IRON,        [2776]  = TIER_ORE_GOLD,
    [3577]  = TIER_BAR_GOLD,        [7912]  = TIER_STONE_SOLID,     [3858]  = TIER_ORE_MITHRIL,
    [3860]  = TIER_BAR_MITHRIL,     [7911]  = TIER_ORE_TRUESILVER,  [6037]  = TIER_BAR_TRUESILVER,
    [12365] = TIER_STONE_DENSE,     [10620] = TIER_ORE_THORIUM,     [12359] = TIER_BAR_THORIUM,
    [11370] = TIER_ORE_ENDGAME,     [11371] = TIER_BAR_ENDGAME,     [12360] = TIER_BAR_ENDGAME,
    -- Herbs
    [2447]  = TIER_HERB_T1,  [765]   = TIER_HERB_T1,  [2449]  = TIER_HERB_T2,
    [785]   = TIER_HERB_T3,  [2450]  = TIER_HERB_T3,  [2452]  = TIER_HERB_T3,
    [2453]  = TIER_HERB_T4,  [3820]  = TIER_HERB_T4,  [3355]  = TIER_HERB_T5,
    [3369]  = TIER_HERB_T5,  [3356]  = TIER_HERB_T5,  [3357]  = TIER_HERB_T6,
    [3818]  = TIER_HERB_T6,  [3821]  = TIER_HERB_T6,  [3358]  = TIER_HERB_T7,
    [3819]  = TIER_HERB_T7,  [4625]  = TIER_HERB_T7,  [8831]  = TIER_HERB_T8,
    [8836]  = TIER_HERB_T8,  [8838]  = TIER_HERB_T8,  [8839]  = TIER_HERB_T8,
    [8845]  = TIER_HERB_T8,  [8846]  = TIER_HERB_T9,  [13464] = TIER_HERB_T9,
    [13463] = TIER_HERB_T9,  [13465] = TIER_HERB_T9,  [13466] = TIER_HERB_T9,
    [13467] = TIER_HERB_T9,  [13468] = TIER_HERB_T9,
    -- Enchanting
    [10940] = TIER_ENCH_T1,  [10938] = TIER_ENCH_T1,  [10939] = TIER_ENCH_T1B,
    [11083] = TIER_ENCH_T2,  [10998] = TIER_ENCH_T2,  [11082] = TIER_ENCH_T2B,
    [11137] = TIER_ENCH_T3,  [11134] = TIER_ENCH_T3,  [11135] = TIER_ENCH_T3B,
    [11176] = TIER_ENCH_T4,  [11174] = TIER_ENCH_T4,  [11175] = TIER_ENCH_T4B,
    [16204] = TIER_ENCH_T5,  [16202] = TIER_ENCH_T5,  [16203] = TIER_ENCH_T5,
    [14344] = TIER_ENCH_T5,  [20725] = TIER_ENCH_T5,
    [274030] = TIER_ENCH_T5, -- Malleable Essence of Nature (WoW: Forever 1.60.1 raid DE)
    -- FU-060 / ERR-058: Verified WoW: Forever 1.60.1 Raw Cooking Fish (1-300)
    [6291]  = TIER_COOK_T1,  [6303]  = TIER_COOK_T1,
    [6289]  = TIER_COOK_T2,  [6317]  = TIER_COOK_T2,  [6361]  = TIER_COOK_T2,
    [21071] = TIER_COOK_T2,  [6522]  = TIER_COOK_T2,  [6308]  = TIER_COOK_T2,
    [6362]  = TIER_COOK_175, [8365]  = TIER_COOK_175, [21153] = TIER_COOK_175,
    [4603]  = TIER_COOK_T4,  [13758] = TIER_COOK_T4,  [13754] = TIER_COOK_T4,
    [13756] = TIER_COOK_T4,  [13755] = TIER_COOK_T4,  [13759] = TIER_COOK_T4,  [13760] = TIER_COOK_T4,
    [13889] = TIER_COOK_T5,  [13888] = TIER_COOK_T5,  [13893] = TIER_COOK_T5,
}

local REAGENT_TIER_BY_NAME = {
    ["linen cloth"] = TIER_CLOTH_LINEN, ["wool cloth"] = TIER_CLOTH_WOOL, ["silk cloth"] = TIER_CLOTH_SILK,
    ["mageweave cloth"] = TIER_CLOTH_MAGEWEAVE, ["runecloth"] = TIER_CLOTH_RUNECLOTH,
    ["felcloth"] = TIER_CLOTH_FELCLOTH, ["mooncloth"] = TIER_CLOTH_MOONCLOTH,
    ["bolt of linen cloth"] = TIER_BOLT_LINEN, ["bolt of woolen cloth"] = TIER_BOLT_WOOL,
    ["bolt of silk cloth"] = TIER_BOLT_SILK, ["bolt of mageweave"] = TIER_BOLT_MAGEWEAVE,
    ["bolt of runecloth"] = TIER_BOLT_RUNECLOTH,
    ["ruined leather scraps"] = TIER_LEATHER_SCRAPS, ["light leather"] = TIER_LEATHER_LIGHT, ["light hide"] = TIER_LEATHER_LIGHT,
    ["medium leather"] = TIER_LEATHER_MEDIUM, ["medium hide"] = TIER_LEATHER_MEDIUM,
    ["heavy leather"] = TIER_LEATHER_HEAVY, ["heavy hide"] = TIER_LEATHER_HEAVY,
    ["thick leather"] = TIER_LEATHER_THICK, ["thick hide"] = TIER_LEATHER_THICK,
    ["rugged leather"] = TIER_LEATHER_RUGGED, ["rugged hide"] = TIER_LEATHER_RUGGED,
    ["devilsaur leather"] = TIER_LEATHER_ENDGAME, ["core leather"] = TIER_LEATHER_ENDGAME,
    ["rough stone"] = TIER_STONE_ROUGH, ["copper ore"] = TIER_ORE_COPPER, ["copper bar"] = TIER_BAR_COPPER,
    ["coarse stone"] = TIER_STONE_COARSE, ["tin ore"] = TIER_ORE_TIN, ["bronze bar"] = TIER_BAR_BRONZE,
    ["silver ore"] = TIER_ORE_SILVER, ["silver bar"] = TIER_BAR_SILVER, ["heavy stone"] = TIER_STONE_HEAVY,
    ["iron ore"] = TIER_ORE_IRON, ["iron bar"] = TIER_BAR_IRON, ["gold ore"] = TIER_ORE_GOLD, ["gold bar"] = TIER_BAR_GOLD,
    ["solid stone"] = TIER_STONE_SOLID, ["mithril ore"] = TIER_ORE_MITHRIL, ["mithril bar"] = TIER_BAR_MITHRIL,
    ["truesilver ore"] = TIER_ORE_TRUESILVER, ["truesilver bar"] = TIER_BAR_TRUESILVER,
    ["dense stone"] = TIER_STONE_DENSE, ["thorium ore"] = TIER_ORE_THORIUM, ["thorium bar"] = TIER_BAR_THORIUM,
    ["dark iron ore"] = TIER_ORE_ENDGAME, ["dark iron bar"] = TIER_BAR_ENDGAME, ["arcanite bar"] = TIER_BAR_ENDGAME,
    ["peacebloom"] = TIER_HERB_T1, ["silverleaf"] = TIER_HERB_T1, ["earthroot"] = TIER_HERB_T2,
    ["mageroyal"] = TIER_HERB_T3, ["briarthorn"] = TIER_HERB_T3, ["swiftthistle"] = TIER_HERB_T3,
    ["bruiseweed"] = TIER_HERB_T4, ["stranglekelp"] = TIER_HERB_T4, ["wild steelbloom"] = TIER_HERB_T5,
    ["grave moss"] = TIER_HERB_T5, ["kingsblood"] = TIER_HERB_T5, ["liferoot"] = TIER_HERB_T6,
    ["fadeleaf"] = TIER_HERB_T6, ["goldthorn"] = TIER_HERB_T6, ["khadgar's whisker"] = TIER_HERB_T7,
    ["wintersbite"] = TIER_HERB_T7, ["firebloom"] = TIER_HERB_T7, ["purple lotus"] = TIER_HERB_T8,
    ["arthas' tears"] = TIER_HERB_T8, ["sungrass"] = TIER_HERB_T8, ["blindweed"] = TIER_HERB_T8,
    ["ghost mushroom"] = TIER_HERB_T8, ["gromsblood"] = TIER_HERB_T9, ["golden sansam"] = TIER_HERB_T9,
    ["dreamfoil"] = TIER_HERB_T9, ["mountain silversage"] = TIER_HERB_T9, ["plaguebloom"] = TIER_HERB_T9,
    ["icecap"] = TIER_HERB_T9, ["black lotus"] = TIER_HERB_T9,
    ["strange dust"] = TIER_ENCH_T1, ["lesser magic essence"] = TIER_ENCH_T1, ["greater magic essence"] = TIER_ENCH_T1B,
    ["soul dust"] = TIER_ENCH_T2, ["lesser astral essence"] = TIER_ENCH_T2, ["greater astral essence"] = TIER_ENCH_T2B,
    ["vision dust"] = TIER_ENCH_T3, ["lesser mystic essence"] = TIER_ENCH_T3, ["greater mystic essence"] = TIER_ENCH_T3B,
    ["dream dust"] = TIER_ENCH_T4, ["lesser nether essence"] = TIER_ENCH_T4, ["greater nether essence"] = TIER_ENCH_T4B,
    ["illusion dust"] = TIER_ENCH_T5, ["lesser eternal essence"] = TIER_ENCH_T5, ["greater eternal essence"] = TIER_ENCH_T5,
    ["large brilliant shard"] = TIER_ENCH_T5, ["nexus crystal"] = TIER_ENCH_T5,
    ["malleable essence of nature"] = TIER_ENCH_T5,
    -- FU-060 / ERR-058: Cooking / Food Crafting Materials (WoW: Forever 1.60.1 1-300 brackets)
    ["stringy wolf meat"] = TIER_COOK_T1, ["chunk of boar meat"] = TIER_COOK_T1, ["crisp spider meat"] = TIER_COOK_T1,
    ["small egg"] = TIER_COOK_T1, ["slitherskin mackerel"] = TIER_COOK_T1, ["raw slitherskin mackerel"] = TIER_COOK_T1,
    ["raw brilliant smallfish"] = TIER_COOK_T1, ["stringy vulture meat"] = TIER_COOK_T1, ["scorpid stinger"] = TIER_COOK_T1,
    ["kodo meat"] = TIER_COOK_T1, ["coyote meat"] = TIER_COOK_T1, ["boar ribs"] = TIER_COOK_T1,
    ["meaty bat wing"] = TIER_COOK_T1, ["crawler meat"] = TIER_COOK_T1, ["murloc fin"] = TIER_COOK_T1,
    ["strider meat"] = TIER_COOK_T1, ["soft frenzy flesh"] = TIER_COOK_T1, ["bear meat"] = TIER_COOK_T1,
    ["clam meat"] = TIER_COOK_T1, ["crag boar rib"] = TIER_COOK_T1, ["boar intestines"] = TIER_COOK_T1,
    ["mild spices"] = TIER_COOK_T1,
    ["lean wolf flank"] = TIER_COOK_T2, ["crab meat"] = TIER_COOK_T2, ["crawler claw"] = TIER_COOK_T2,
    ["murloc eye"] = TIER_COOK_T2, ["goretusk liver"] = TIER_COOK_T2, ["goretusk snout"] = TIER_COOK_T2,
    ["condor meat"] = TIER_COOK_T2, ["crocolisk meat"] = TIER_COOK_T2, ["raw longjaw mud snapper"] = TIER_COOK_T2,
    ["raw rainbow fin albacore"] = TIER_COOK_T2, ["raw bristle whisker catfish"] = TIER_COOK_T2,
    ["raw loch frenzy"] = TIER_COOK_T2, ["raw sagefish"] = TIER_COOK_T2, ["tangy clam meat"] = TIER_COOK_T2,
    ["gooey spider leg"] = TIER_COOK_T2, ["red wolf meat"] = TIER_COOK_T2, ["tough condor meat"] = TIER_COOK_T2,
    ["raptor egg"] = TIER_COOK_T2, ["raptor flesh"] = TIER_COOK_T2, ["lean venison"] = TIER_COOK_T2,
    ["turtle meat"] = TIER_COOK_T2, ["big bear meat"] = TIER_COOK_T2, ["lion meat"] = TIER_COOK_T2,
    ["stag meat"] = TIER_COOK_T2, ["mystery meat"] = TIER_COOK_T2, ["tiger meat"] = TIER_COOK_T2,
    ["heavy kodo meat"] = TIER_COOK_T2, ["deviate fish"] = TIER_COOK_T2, ["buzzard wing"] = TIER_COOK_T2,
    ["thunder lizard tail"] = TIER_COOK_T2, ["hot spices"] = TIER_COOK_T2,
    ["giant clam meat"] = TIER_COOK_T3, ["tender crocolisk meat"] = TIER_COOK_T3, ["white spider meat"] = TIER_COOK_T3,
    ["zesty clam meat"] = TIER_COOK_T3, ["giant egg"] = TIER_COOK_T3, ["soothing spices"] = TIER_COOK_T3,
    ["raw rockscale cod"] = TIER_COOK_175, ["raw mithril head trout"] = TIER_COOK_175, ["raw greater sagefish"] = TIER_COOK_175,
    ["tender wolf meat"] = TIER_COOK_T4, ["raw spotted yellowtail"] = TIER_COOK_T4, ["raw redgill"] = TIER_COOK_T4,
    ["raw glossy mightfish"] = TIER_COOK_T4, ["raw summer bass"] = TIER_COOK_T4, ["winter squid"] = TIER_COOK_T4,
    ["raw winter squid"] = TIER_COOK_T4, ["raw nightfin snapper"] = TIER_COOK_T4, ["raw sunscale salmon"] = TIER_COOK_T4,
    ["runn tum tuber"] = TIER_COOK_T4,
    ["sandworm meat"] = TIER_COOK_T5, ["chimaerok tenderloin"] = TIER_COOK_T5, ["raw whitescale salmon"] = TIER_COOK_T5,
    ["large raw mightfish"] = TIER_COOK_T5, ["darkclaw lobster"] = TIER_COOK_T5,
}

-- Legacy ceiling lookup retained for backward compatibility with IsReagentGreyForTarget
local REAGENT_GREY_SKILL_BY_ID = {}
local REAGENT_GREY_SKILL_BY_NAME = {}
for idKey, tierObj in pairs(REAGENT_TIER_BY_ID) do
    if type(tierObj) == "table" and tierObj.maxSkill then
        REAGENT_GREY_SKILL_BY_ID[idKey] = tierObj.maxSkill
    end
end
for nKey, tierObj in pairs(REAGENT_TIER_BY_NAME) do
    if type(tierObj) == "table" and tierObj.maxSkill then
        REAGENT_GREY_SKILL_BY_NAME[nKey] = tierObj.maxSkill
    end
end

local BOLT_OF_CLOTH_IDS = {
    [2996]  = true, -- Bolt of Linen Cloth
    [2997]  = true, -- Bolt of Woolen Cloth
    [4305]  = true, -- Bolt of Silk Cloth
    [4339]  = true, -- Bolt of Mageweave
    [14048] = true, -- Bolt of Runecloth
    [21840] = true, -- Bolt of Netherweave
    [21842] = true, -- Bolt of Imbued Netherweave
    [21844] = true, -- Bolt of Soulcloth
}

-- Bolts of cloth are strictly Tailoring / crafting intermediates and must NEVER be treated as raw cloth for First Aid
function MR:IsBoltOfClothItem(itemID, itemName)
    if itemID and BOLT_OF_CLOTH_IDS[tonumber(itemID)] then
        return true
    end
    if itemName and not C.IsSecret(itemName) then
        local low = string.lower(C.Trim(itemName))
        if string.find(low, "bolt of ", 1, true) then
            return true
        end
    end
    return false
end

function MR:IsLinenClothItem(itemID, itemName)
    if MR:IsBoltOfClothItem(itemID, itemName) then
        return false
    end
    if tonumber(itemID) == 2589 then return true end
    if itemName and not C.IsSecret(itemName) then
        return string.lower(C.Trim(itemName)) == "linen cloth"
    end
    return false
end

function MR:GetMaterialTierSpec(itemID, itemName, cat)
    local numID = tonumber(itemID)
    if numID and REAGENT_TIER_BY_ID[numID] then
        return REAGENT_TIER_BY_ID[numID]
    end
    if itemName and not C.IsSecret(itemName) then
        local low = string.lower(C.Trim(tostring(itemName)))
        if REAGENT_TIER_BY_NAME[low] then
            return REAGENT_TIER_BY_NAME[low]
        end
    end
    if cat and CATEGORY_CRAFT_PROFS[cat] then
        return MakeSingleProfTier(CATEGORY_CRAFT_PROFS[cat], 1, 300)
    end
    return nil
end

local function ExtractNumericSkill(val)
    if type(val) == "number" then return val end
    if type(val) == "table" then
        return tonumber(val.rank or val.Rank or val.skill or val.level) or 1
    end
    return tonumber(val) or 1
end

local function MatchProfKeyInTable(tbl, wantLow)
    if type(tbl) ~= "table" or not wantLow or wantLow == "" then return nil end
    for k, v in pairs(tbl) do
        if type(k) == "string" then
            local kLow = string.lower(C.Trim(k))
            if kLow == wantLow or string.find(kLow, wantLow, 1, true) then
                return ExtractNumericSkill(v)
            end
        end
    end
    return nil
end

-- Nil-safe profession skill lookup across live player APIs, RosterScanner, Altoholic/DataStore, and planned profiles
-- Returns: skillRank (number|nil), isLearned (bool), isPlanned (bool)
function MR:GetCharacterProfessionSkill(charName, profName)
    if not charName or not profName then return nil, false, false end
    local wantLow = string.lower(C.Trim(tostring(profName)))

    if C.IsCurrentPlayer(charName) then
        local VRA = NS and NS.VendorRecipeAlert
        if VRA and type(VRA.CharHasProfession) == "function" then
            local hasP, rk, isAuth = VRA:CharHasProfession(charName, profName)
            if isAuth then
                if hasP and (tonumber(rk) or 0) > 0 then
                    return tonumber(rk), true, false
                elseif wantLow == "first aid" then
                    return 0, true, false
                end
                -- Live API is authoritative that current player does NOT have profName trained; check planned only
                if NS and NS.Roster and type(NS.Roster.GetCharacterProfessionProfile) == "function" then
                    local okProf, prof = pcall(NS.Roster.GetCharacterProfessionProfile, NS.Roster, charName)
                    if okProf and type(prof) == "table" then
                        for _, slot in ipairs({ prof.p1, prof.p2 }) do
                            if slot and type(slot.name) == "string" and slot.learned ~= true then
                                local sLow = string.lower(C.Trim(slot.name))
                                if sLow == wantLow or string.find(sLow, wantLow, 1, true) then
                                    return 0, false, true
                                end
                            end
                        end
                    end
                end
                return nil, false, false
            end
        end
        if C.GetPlayerProfessions then
            local okP, pTbl = pcall(C.GetPlayerProfessions)
            if okP and type(pTbl) == "table" then
                local r = MatchProfKeyInTable(pTbl, wantLow)
                if r ~= nil then return r, true, false end
            end
        end
        if C.GetPlayerSubProfessions then
            local okS, sTbl = pcall(C.GetPlayerSubProfessions)
            if okS and type(sTbl) == "table" then
                local r = MatchProfKeyInTable(sTbl, wantLow)
                if r ~= nil then return r, true, false end
            end
        end
    end

    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}
    local exact = (NS and NS.Roster and NS.Roster.FindVerifiedName) and NS.Roster:FindVerifiedName(charName) or charName
    local info = type(roster) == "table" and roster[exact] or nil

    if type(info) == "table" then
        local rPrim = MatchProfKeyInTable(info.professions, wantLow)
        if rPrim ~= nil then return rPrim, true, false end
        local rSub = MatchProfKeyInTable(info.subProfessions, wantLow)
        if rSub ~= nil then return rSub, true, false end
        -- Special case: First Aid defaults to 0 (< 80) on own scanned characters without First Aid yet
        if wantLow == "first aid" and (info.source == "login" or type(info.subProfessions) == "table") then
            return 0, true, false
        end
    end

    if NS and NS.Roster and type(NS.Roster.GetCharacterProfessionProfile) == "function" then
        local okProf, prof = pcall(NS.Roster.GetCharacterProfessionProfile, NS.Roster, exact)
        if okProf and type(prof) == "table" then
            if prof.p1 and type(prof.p1.name) == "string" then
                local p1Low = string.lower(C.Trim(prof.p1.name))
                if p1Low == wantLow or string.find(p1Low, wantLow, 1, true) then
                    return tonumber(prof.p1.skill) or 0, (tonumber(prof.p1.skill) or 0) > 0, true
                end
            end
            if prof.p2 and type(prof.p2.name) == "string" then
                local p2Low = string.lower(C.Trim(prof.p2.name))
                if p2Low == wantLow or string.find(p2Low, wantLow, 1, true) then
                    return tonumber(prof.p2.skill) or 0, (tonumber(prof.p2.skill) or 0) > 0, true
                end
            end
        end
    end

    return nil, false, false
end

-- Resolve Wave progression priority (active wave first, then Wave 1 -> Wave 2 -> Wave 3 -> Wave 4)
function MR:GetCharacterWavePriority(charName)
    local ws = (NS and type(NS.GetWaveState) == "function") and NS:GetWaveState() or nil
    local activeWave = (type(ws) == "table" and tonumber(ws.currentWave)) or 1
    local cKey = C.CanonicalCharKey(charName or "") or ""
    local assignedWave = (type(ws) == "table" and type(ws.waveAssignments) == "table" and tonumber(ws.waveAssignments[cKey])) or 1
    local notActiveWave = (assignedWave == activeWave) and 0 or 1
    return notActiveWave, assignedWave
end

-- ============================================================
-- FU-059 / FU-060: USER FAVORITED RECIPE/MATERIAL TAGS & PROGRESSIVE CASCADE
-- ============================================================
function MR:SetFavoriteRecipeMaterial(charName, keyword, itemID, isFav)
    local target = charName or (C and C.GetPlayerName and C.GetPlayerName()) or nil
    local cKey = target and C.CanonicalCharKey(target) or nil
    if not cKey then return false, "no character" end
    local cleanKw = (C and C.ResolveCleanItemName and C.ResolveCleanItemName(keyword, itemID))
        or (C and C.ExtractItemName and C.ExtractItemName(keyword))
        or tostring(keyword or "")
    cleanKw = (C and C.Trim and C.Trim(cleanKw)) or cleanKw
    local numID = tonumber(itemID) or (keyword and C.ExtractItemID and C.ExtractItemID(keyword)) or nil
    if cleanKw == "" and not numID then return false, "empty item" end

    local favDB = NS:GetFavoriteRecipesDB()
    favDB[cKey] = type(favDB[cKey]) == "table" and favDB[cKey] or {}
    local list = favDB[cKey]
    local kwLow = string.lower(cleanKw)

    if isFav == false then
        local removed = false
        for i = #list, 1, -1 do
            local e = list[i]
            if type(e) == "table" then
                local eLow = string.lower(tostring(e.keyword or ""))
                if (numID and e.itemID and tonumber(e.itemID) == numID) or (kwLow ~= "" and eLow == kwLow) then
                    table.remove(list, i)
                    removed = true
                end
            end
        end
        if #list == 0 then favDB[cKey] = nil end
        return removed, cleanKw
    else
        for _, e in ipairs(list) do
            if type(e) == "table" then
                local eLow = string.lower(tostring(e.keyword or ""))
                if (numID and e.itemID and tonumber(e.itemID) == numID) or (kwLow ~= "" and eLow == kwLow) then
                    if numID and not e.itemID then e.itemID = numID end
                    return true, e.keyword or cleanKw
                end
            end
        end
        table.insert(list, { keyword = cleanKw, itemID = numID })
        return true, cleanKw
    end
end

function MR:HandleFavoriteSlash(action, rawArg)
    local playerName = C.GetPlayerName and C.GetPlayerName() or "Current"
    local cKey = C.CanonicalCharKey(playerName)
    local arg = C.Trim(rawArg or "")
    if action == "list" or arg == "" then
        local favDB = NS:GetFavoriteRecipesDB()
        local list = (cKey and type(favDB[cKey]) == "table") and favDB[cKey] or {}
        NS:Print(string.format("=== Favorited Recipe Materials for %s (%d) ===", tostring(playerName), #list))
        if #list == 0 then
            NS:Print("  None tagged yet. Use |cffffd100/he fav <Item Name or Shift-Click Link>|r to keep materials for favorited recipes even when green/grey.")
            return
        end
        for idx, e in ipairs(list) do
            NS:Print(string.format("  #%d |cffffd100%s|r%s", idx, tostring(e.keyword or "?"), e.itemID and (" (ID " .. tostring(e.itemID) .. ")") or ""))
        end
        return
    end
    local itemID = C.ExtractItemID(arg)
    if action == "remove" then
        local ok, nm = MR:SetFavoriteRecipeMaterial(playerName, arg, itemID, false)
        if ok then
            NS:Print("Removed favorite recipe material |cffff9900" .. tostring(nm) .. "|r for " .. tostring(playerName) .. ".")
        else
            NS:Print("Favorite material '|cffffd100" .. tostring(nm or arg) .. "|r' was not found for " .. tostring(playerName) .. ".")
        end
    else
        local ok, nm = MR:SetFavoriteRecipeMaterial(playerName, arg, itemID, true)
        if ok then
            NS:Print("Tagged |cff00ff00" .. tostring(nm) .. "|r as a |cffffd100Favorite|r recipe material for " .. tostring(playerName) .. " (kept in Mail Sorter cascade).")
        end
    end
end

-- Evaluate a single character's need for a material tier (FU-059 / FU-060):
-- Honors Favorited Recipes (always needTier=1) and Yellow/Orange recipe availability from live TradeSkill + Mastercraft.
-- Once an alt has NO yellow or orange recipe remaining (only green/grey) and it is not favorited -> needTier=4 (passed -> cascades!).
-- needTier: 1 = active (favorite OR yellow/orange recipe OR in_bracket), 2 = upcoming (approaching minSkill),
--           3 = planned_or_unranked (configured or planned, no skill yet), 4 = past_bracket (no yellow/orange remaining / maxed), 5 = no_use
function MR:EvaluateCharacterMaterialNeed(charName, itemID, itemName, cat, tierSpec, isConfigured)
    if not charName then return nil end
    local isBolt = MR:IsBoltOfClothItem(itemID, itemName)
    if isBolt and not MR:CanCharacterUseBolts(charName, itemID) then
        return nil
    end

    local profEntries = (type(tierSpec) == "table" and type(tierSpec.profs) == "table") and tierSpec.profs or nil
    if not profEntries or #profEntries == 0 then
        if isConfigured then
            return { needTier = 3, subPriority = 2, skill = 0, gap = 0, prof = cat or "Craft", maxSkill = 300, isSub = false }
        end
        return nil
    end

    local best = nil
    for _, pe in ipairs(profEntries) do
        if not (isBolt and pe.isSub) then
            local skill, isLearned, isPlanned = MR:GetCharacterProfessionSkill(charName, pe.prof)
            if isLearned or isPlanned then
                local sk = tonumber(skill) or 0
                local minSk = tonumber(pe.minSkill) or 1
                local maxSk = tonumber(pe.maxSkill) or 300
                local needTier, subPrio, gap
                local isFavMat = false
                local passedNoYO = false

                -- FU-059 / FU-060: Check live TradeSkill + Mastercraft + User Favorites state
                local rState = (C and type(C.GetCharacterReagentRecipeState) == "function")
                    and C.GetCharacterReagentRecipeState(charName, itemID, itemName, pe.prof) or nil
                if type(rState) == "table" and rState.isFavorite == true then
                    isFavMat = true
                    needTier = 1
                    subPrio = 0
                    gap = 0
                elseif pe.linenFAPriority and sk < maxSk then
                    needTier = 1
                    subPrio = 0
                    gap = 0
                elseif isPlanned and not isLearned and sk == 0 then
                    needTier = 3
                    subPrio = pe.isSub and 3 or 2
                    gap = minSk
                elseif type(rState) == "table" and rState.hasYellowOrOrange == true then
                    -- Confirmed yellow or orange recipe remaining for this material!
                    needTier = 1
                    subPrio = pe.isSub and 2 or 1
                    gap = 0
                elseif type(rState) == "table" and rState.hasYellowOrOrange == false and isLearned and sk >= minSk then
                    -- FU-059 / FU-060: Alt has passed recipes and has NO yellow or orange recipe remaining (and not favorited) -> cascade!
                    needTier = 4
                    subPrio = pe.isSub and 3 or 1
                    gap = math.max(0, sk - minSk)
                    passedNoYO = true
                elseif sk >= minSk and sk < maxSk then
                    needTier = 1
                    subPrio = pe.isSub and 2 or 1
                    gap = 0
                elseif sk > 0 and sk < minSk then
                    -- Sub-professions like First Aid only claim upcoming cloth within 35 skill points
                    if pe.isSub and (minSk - sk) > 35 then
                        needTier = 5
                        subPrio = 9
                        gap = minSk - sk
                    else
                        needTier = 2
                        subPrio = pe.isSub and 2 or 1
                        gap = minSk - sk
                    end
                elseif sk >= maxSk then
                    needTier = 4
                    subPrio = pe.isSub and 3 or 1
                    gap = sk - maxSk
                    passedNoYO = true
                else
                    needTier = 3
                    subPrio = pe.isSub and 3 or 2
                    gap = minSk
                end

                if needTier <= 4 then
                    local better = false
                    if not best then
                        better = true
                    elseif needTier < best.needTier then
                        better = true
                    elseif needTier == best.needTier and subPrio < best.subPriority then
                        better = true
                    elseif needTier == best.needTier and subPrio == best.subPriority then
                        if needTier == 1 and sk > best.skill then better = true end
                        if needTier == 2 and gap < best.gap then better = true end
                    end
                    if better then
                        best = {
                            needTier = needTier,
                            subPriority = subPrio,
                            skill = sk,
                            gap = gap,
                            prof = pe.prof,
                            minSkill = minSk,
                            maxSkill = maxSk,
                            isSub = pe.isSub and true or false,
                            linenFAPriority = pe.linenFAPriority and true or false,
                            isFavorite = isFavMat,
                            passedNoYellowOrange = passedNoYO,
                        }
                    end
                end
            end
        end
    end

    if not best and isConfigured then
        -- Configured character has no matching learned profession -> low-priority fallback only if nobody else needs it
        best = { needTier = 3, subPriority = 4, skill = 0, gap = 999, prof = cat or "Route", minSkill = 1, maxSkill = 300, isSub = false }
    end
    return best
end

-- Resolve next-in-line skill-aware recipients for a profession material across configured rules + verified own roster.
-- FU-059 / FU-060 Progressive Cascade:
--   1. Active alt (favorited recipe OR yellow/orange recipe / in-bracket) -> Upcoming alt -> Planned alt
--   2. Once all alts in line have passed (no yellow/orange remaining & not favorited) -> designated Bank Alt
--   3. If no Bank Alt is allocated (or current character IS the Bank Alt) -> keep on current character!
-- Returns: orderedTargets (table), keepForSelf (bool), topNeedTier (number|nil), routeLabelOverride (string|nil), isBankCascade (bool)
function MR:ResolveNextInLineMaterialTargets(itemID, itemName, cat)
    if not cat then return {}, false, nil, nil, false end
    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}
    local configured = (NS and NS.Roster and NS.Roster.GetCategoryTargets) and NS.Roster:GetCategoryTargets(cat) or {}
    local tierSpec = MR:GetMaterialTierSpec(itemID, itemName, cat)
    local isBolt = MR:IsBoltOfClothItem(itemID, itemName)
    local keepOwn = not (WOWEngineDB and WOWEngineDB.keepOwnCategoryMats == false)

    local configOrder = {}
    local candidateList = {}
    local seen = {}

    local function consider(rawName, cfgIdx)
        local exact = (NS and NS.Roster and NS.Roster.FindVerifiedName) and NS.Roster:FindVerifiedName(rawName) or rawName
        if not exact then return end
        local info = roster[exact]
        if info and NS and NS.Roster and NS.Roster.IsExcludedFromMail and NS.Roster:IsExcludedFromMail(info) then
            return
        end
        local k = C.CanonicalCharKey(exact)
        if not k or seen[k] then return end
        seen[k] = true
        if cfgIdx then configOrder[k] = cfgIdx end
        table.insert(candidateList, { name = exact, key = k, info = info, cfgIdx = cfgIdx or 999 })
    end

    -- 1. Configured targets in user priority order
    for idx, rawTarget in ipairs(configured) do
        consider(rawTarget, idx)
    end

    -- 2. Verified own alts (including live player + Altoholic/DataStore alts) with matching learned professions
    if type(roster) == "table" then
        for exactName, info in pairs(roster) do
            if type(info) == "table" and info.verified and not (NS.Roster and NS.Roster:IsExcludedFromMail(info)) then
                local isOwn = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic") or C.IsCurrentPlayer(exactName)
                if isOwn then
                    consider(exactName, nil)
                end
            end
        end
    end

    -- Always ensure current logged-in player is evaluated for genuine skill-tier / favorite need
    local selfName = C.GetPlayerName and C.GetPlayerName() or nil
    if selfName then consider(selfName, nil) end

    local selfEval = nil
    local activeAltEvals = {}
    local passedAltEvals = {}

    for _, cand in ipairs(candidateList) do
        local isCfg = (cand.cfgIdx < 999)
        local ev = MR:EvaluateCharacterMaterialNeed(cand.name, itemID, itemName, cat, tierSpec, isCfg)
        if ev then
            local notActiveW, waveNum = MR:GetCharacterWavePriority(cand.name)
            ev.name = cand.name
            ev.cfgIdx = cand.cfgIdx
            ev.level = tonumber(cand.info and cand.info.level) or 0
            ev.notActiveWave = notActiveW
            ev.waveNum = waveNum
            if C.IsCurrentPlayer(cand.name) then
                selfEval = ev
            else
                -- Only include active-need alts (tier 1 favorited/yellow-orange, tier 2 upcoming, tier 3 configured/planned)
                -- Alts at tier 4 (passed — no yellow/orange remaining & not favorited) cascade onward to Bank Alt!
                if ev.needTier <= 2 or (isCfg and ev.needTier == 3) then
                    table.insert(activeAltEvals, ev)
                elseif ev.needTier == 4 then
                    table.insert(passedAltEvals, ev)
                end
            end
        end
    end

    local function compareEvals(a, b)
        if a.needTier ~= b.needTier then return a.needTier < b.needTier end
        if a.subPriority ~= b.subPriority then return a.subPriority < b.subPriority end
        if a.notActiveWave ~= b.notActiveWave then return a.notActiveWave < b.notActiveWave end
        if a.waveNum ~= b.waveNum then return a.waveNum < b.waveNum end
        if a.needTier == 1 then
            -- Favorited recipe first, then alt furthest along within the active bracket so they finish and graduate cleanly
            if (a.isFavorite and 0 or 1) ~= (b.isFavorite and 0 or 1) then
                return a.isFavorite == true
            end
            if a.skill ~= b.skill then return a.skill > b.skill end
        elseif a.needTier == 2 then
            -- Route upcoming mats to the alt closest to unlocking this material bracket next
            if a.gap ~= b.gap then return a.gap < b.gap end
        end
        if a.cfgIdx ~= b.cfgIdx then return a.cfgIdx < b.cfgIdx end
        if a.level ~= b.level then return a.level > b.level end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end

    table.sort(activeAltEvals, compareEvals)

    local bestAltTier = (#activeAltEvals > 0) and activeAltEvals[1].needTier or nil

    -- Self retention rule:
    -- Keep on self if current character has a favorited recipe or active yellow/orange recipe (tier 1),
    -- OR is upcoming (tier 2) when no other alt is actively tier 1,
    -- OR is configured (tier 3) when no other alt is tier 1/2.
    -- If current character has passed (tier 4 — no yellow/orange left & not favorited), cascade to next alt -> Bank Alt!
    if keepOwn and selfEval then
        if selfEval.isFavorite or selfEval.needTier == 1 then
            return {}, true, 1, (selfEval.isSub and "FirstAid" or nil), false
        elseif selfEval.needTier == 2 and (not bestAltTier or bestAltTier >= 2) then
            return {}, true, 2, nil, false
        elseif selfEval.needTier == 3 and (not bestAltTier or bestAltTier >= 3) and selfEval.cfgIdx < 999 then
            return {}, true, 3, nil, false
        end
    end

    if #activeAltEvals > 0 then
        local topTier = activeAltEvals[1].needTier
        local filteredNames = {}
        local routeOverride = nil
        for _, ev in ipairs(activeAltEvals) do
            if ev.needTier == topTier then
                table.insert(filteredNames, ev.name)
                if not routeOverride and not isBolt and ev.isSub and ev.prof == "First Aid" then
                    routeOverride = "FirstAid"
                end
            end
        end
        return filteredNames, false, topTier, routeOverride, false
    end

    -- FU-059 / FU-060 Progressive Cascade Fallback:
    -- No alt in line needs this material (all alts passed yellow/orange & not favorited, or no other alt has the profession)
    -- -> Route to designated Bank Alt; if no Bank Alt is allocated (or current character IS Bank Alt), keep on character!
    if IsBankAltEnabled() and NS and NS.Roster and type(NS.Roster.GetEligibleTargetsForCategory) == "function" then
        local bankEligible, isSelfBank = NS.Roster:GetEligibleTargetsForCategory("BankAlt")
        if isSelfBank and #bankEligible == 0 then
            return {}, true, 4, nil, false
        end
        if type(bankEligible) == "table" and #bankEligible > 0 then
            return { bankEligible[1] }, false, 4, (tostring(cat) .. "->Bank"), true
        end
    end

    -- No Bank Alt allocated -> keep on the current character cleanly
    return {}, true, 4, nil, false
end

-- ============================================================
-- FU-061: ACCOUNT-WIDE FISHING POLE TRACKER & TRADEABLE UPGRADE ROUTER
-- Tracks equipped & bagged fishing poles in SavedVariables across all characters,
-- flags characters needing a fishing pole, and routes tradeable (non-BoP) extras/upgrades
-- while strictly blocking BoP poles and NEVER sending away the sender's own best pole.
-- ============================================================
local FOREVER_FISHING_POLES = {
    ["fishing pole"]                      = { bonus = 0,  reqSkill = 0,   reqLevel = 1,  bop = false },
    ["blump family fishing pole"]         = { bonus = 3,  reqSkill = 1,   reqLevel = 1,  bop = true  },
    ["strong fishing pole"]               = { bonus = 5,  reqSkill = 10,  reqLevel = 5,  bop = false },
    ["darkwood fishing pole"]             = { bonus = 15, reqSkill = 50,  reqLevel = 15, bop = false },
    ["big iron fishing pole"]             = { bonus = 20, reqSkill = 100, reqLevel = 25, bop = false },
    ["nat pagle's extreme angler fc-5000"]= { bonus = 20, reqSkill = 100, reqLevel = 1,  bop = true  },
    ["arcanite fishing pole"]             = { bonus = 35, reqSkill = 300, reqLevel = 1,  bop = true  },
}

local FISHING_POLE_SUBCLASS = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20

function MR:IsFishingPoleItem(itemLink, itemID, itemName, classIDOpt, subClassIDOpt, itemSubTypeOpt)
    local classID, subClassID, itemSubType = classIDOpt, subClassIDOpt, itemSubTypeOpt
    if (classID == nil or subClassID == nil or not itemSubType) and (itemLink or itemID) then
        local _, _, instSubType, _, _, instClassID, instSubClassID = C.GetItemInfoInstant(itemLink or itemID)
        classID = classID or instClassID
        subClassID = subClassID or instSubClassID
        itemSubType = itemSubType or instSubType
    end
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    if tonumber(classID) == weaponClassID and tonumber(subClassID) == FISHING_POLE_SUBCLASS then
        return true
    end
    if type(itemSubType) == "string" then
        local sLow = string.lower(C.Trim(itemSubType))
        if sLow == "fishing poles" or sLow == "fishing pole" then
            return true
        end
    end
    local nm = itemName or (itemLink and C.ExtractItemName and C.ExtractItemName(itemLink)) or nil
    if type(nm) == "string" and nm ~= "" then
        local low = string.lower(C.Trim(nm))
        if FOREVER_FISHING_POLES[low] then
            return true
        end
        if string.find(low, "fishing pole", 1, true) and not MR:IsRecipeItemName(nm) then
            return true
        end
    end
    return false
end

local function SafeReadInvTooltipLines(invSlot)
    local out = {}
    if not invSlot then return out end
    if type(C_TooltipInfo) == "table" and type(C_TooltipInfo.GetInventoryItem) == "function" then
        local okT, tipData = pcall(C_TooltipInfo.GetInventoryItem, "player", invSlot)
        if okT and type(tipData) == "table" and type(tipData.lines) == "table" then
            for i, line in ipairs(tipData.lines) do
                if type(line) == "table" then
                    if type(TooltipUtil) == "table" and type(TooltipUtil.SurfaceArgs) == "function" then
                        pcall(TooltipUtil.SurfaceArgs, line)
                    end
                    local lt = (type(line.leftText) == "string" and not C.IsSecret(line.leftText)) and line.leftText or nil
                    if lt then table.insert(out, { index = i, left = lt }) end
                end
            end
        end
    end
    if #out == 0 then
        local tip = GetScanTooltip()
        if tip then
            if tip.SetOwner then pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE") end
            tip:ClearLines()
            local okSet = pcall(tip.SetInventoryItem, tip, "player", invSlot)
            if okSet then
                local numLines = (tip.NumLines and tip:NumLines()) or 0
                for i = 1, numLines do
                    local left = _G["WOWEngineScanTooltipTextLeft" .. i]
                    local lt = (left and left.GetText) and left:GetText() or nil
                    if lt and not C.IsSecret(lt) and lt ~= "" then
                        table.insert(out, { index = i, left = lt })
                    end
                end
            end
        end
    end
    return out
end

function MR:InspectFishingPoleItem(bag, slot, itemLink, itemID, isBoundFlag, invSlotOpt)
    if not itemLink and not itemID then return nil end
    local itemName, _, quality, _, minLevel, itemType, itemSubType, _, _, _, _, classID, subClassID, bindType = C.GetItemInfo(itemLink or itemID)
    if classID == nil or subClassID == nil or not itemSubType then
        local _, instType, instSubType, _, _, instClassID, instSubClassID = C.GetItemInfoInstant(itemLink or itemID)
        itemType = itemType or instType
        itemSubType = itemSubType or instSubType
        classID = classID or instClassID
        subClassID = subClassID or instSubClassID
    end
    itemName = itemName or (itemLink and C.ExtractItemName and C.ExtractItemName(itemLink)) or nil
    if not MR:IsFishingPoleItem(itemLink, itemID, itemName, classID, subClassID, itemSubType) then
        return nil
    end

    local lowName = itemName and string.lower(C.Trim(itemName)) or ""
    local known = FOREVER_FISHING_POLES[lowName]
    local bonus = (known and known.bonus) or 0
    local reqSkill = (known and known.reqSkill) or 0
    local reqLevel = tonumber(minLevel) or (known and known.reqLevel) or 1
    local isBoP = (known and known.bop == true) or (tonumber(bindType) == 1)
    local isBound = (isBoundFlag == true) or isBoP

    local tipLines = nil
    if invSlotOpt ~= nil then
        tipLines = SafeReadInvTooltipLines(invSlotOpt)
    elseif bag ~= nil and slot ~= nil then
        tipLines = SafeReadBagTooltipLines(bag, slot)
    end
    if type(tipLines) == "table" then
        for _, entry in ipairs(tipLines) do
            local clean = entry.left and StripColorCodes(entry.left) or ""
            local low = string.lower(clean)
            if string.find(low, "binds when picked up", 1, true) then
                isBoP = true
                isBound = true
            elseif string.find(low, "soulbound", 1, true) or string.find(low, "warbound", 1, true) then
                isBound = true
            end
            local bMatch = string.match(low, "increased fishing %+(%d+)") or string.match(low, "fishing %+(%d+)")
            if bMatch and tonumber(bMatch) then
                bonus = math.max(bonus, tonumber(bMatch))
            end
            local rsMatch = string.match(low, "requires fishing %((%d+)%)")
            if rsMatch and tonumber(rsMatch) then
                reqSkill = tonumber(rsMatch)
            end
            local rlMatch = string.match(low, "requires level (%d+)")
            if rlMatch and tonumber(rlMatch) then
                reqLevel = math.max(reqLevel, tonumber(rlMatch))
            end
        end
    end

    local tradeable = (not isBoP) and (not isBound)
    return {
        itemID = tonumber(itemID) or (itemLink and C.ExtractItemID and C.ExtractItemID(itemLink)) or nil,
        itemLink = itemLink,
        name = itemName or "Fishing Pole",
        quality = tonumber(quality) or InferQualityFromLink(itemLink) or 1,
        bonus = tonumber(bonus) or 0,
        reqSkill = tonumber(reqSkill) or 0,
        reqLevel = tonumber(reqLevel) or 1,
        isBoP = isBoP and true or false,
        isBound = isBound and true or false,
        tradeable = tradeable and true or false,
        bag = bag,
        slot = slot,
    }
end

function MR:ScanCurrentPlayerFishingPoles()
    if not (NS and type(NS.GetFishingPolesDB) == "function") then return nil end
    local playerName = C.GetPlayerName and C.GetPlayerName() or nil
    if not playerName then return nil end
    local exact = (NS.Roster and NS.Roster.FindVerifiedName) and NS.Roster:FindVerifiedName(playerName) or playerName

    local equippedPole = nil
    if type(GetInventoryItemLink) == "function" then
        local okL, eqLink = pcall(GetInventoryItemLink, "player", 16)
        if okL and type(eqLink) == "string" and eqLink ~= "" then
            local eqID = C.ExtractItemID(eqLink)
            local pInfo = MR:InspectFishingPoleItem(nil, nil, eqLink, eqID, true, 16)
            if pInfo then
                equippedPole = {
                    itemID = pInfo.itemID,
                    name = pInfo.name,
                    bonus = pInfo.bonus,
                    reqSkill = pInfo.reqSkill,
                    reqLevel = pInfo.reqLevel,
                    isBoP = pInfo.isBoP,
                    isBound = true,
                }
            end
        end
    end

    local baggedPoles = {}
    local maxBags = C.GetMaxBagIndex()
    local weaponClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    for bag = 0, maxBags do
        local numSlots = C.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local _, _, _, _, link, itemID, isBound = C.GetContainerItemDetails(bag, slot)
            if not link then link = C.GetContainerItemLink(bag, slot) end
            if link then
                itemID = itemID or C.ExtractItemID(link)
                -- P0 perf: O(1) weapon-class pre-filter skips 95%+ of non-weapon bag items before full inspection/tooltips
                local _, _, _, _, _, instClassID = C.GetItemInfoInstant(itemID or link)
                if tonumber(instClassID) == nil or tonumber(instClassID) == weaponClassID then
                    local pInfo = MR:InspectFishingPoleItem(bag, slot, link, itemID, isBound, nil)
                    if pInfo then
                        table.insert(baggedPoles, {
                            itemID = pInfo.itemID,
                            name = pInfo.name,
                            bonus = pInfo.bonus,
                            reqSkill = pInfo.reqSkill,
                            reqLevel = pInfo.reqLevel,
                            isBoP = pInfo.isBoP,
                            isBound = pInfo.isBound,
                            tradeable = pInfo.tradeable,
                            bag = bag,
                            slot = slot,
                        })
                    end
                end
            end
        end
    end

    local bestBonus = nil
    local bestName = nil
    local bestBagKey = nil
    if equippedPole then
        bestBonus = equippedPole.bonus
        bestName = equippedPole.name
    end
    for _, bp in ipairs(baggedPoles) do
        if bestBonus == nil or bp.bonus > bestBonus or (bp.bonus == bestBonus and not equippedPole and not bestBagKey) then
            bestBonus = bp.bonus
            bestName = bp.name
            bestBagKey = tostring(bp.bag) .. ":" .. tostring(bp.slot)
        end
    end
    -- If equipped pole is already equal or better than every bagged pole, no bagged slot needs to be reserved as "best"
    if equippedPole and bestBonus ~= nil and equippedPole.bonus >= bestBonus then
        bestBagKey = nil
    end

    local fishSkill = select(1, MR:GetCharacterProfessionSkill(exact, "Fishing")) or 0
    local pLevel = (type(UnitLevel) == "function" and tonumber(UnitLevel("player"))) or 1
    local hasPole = (equippedPole ~= nil) or (#baggedPoles > 0)

    local rec = {
        name = exact,
        equipped = equippedPole,
        bagged = baggedPoles,
        bestBonus = bestBonus,
        bestName = bestName,
        bestBagKey = bestBagKey,
        hasPole = hasPole,
        needsPole = not hasPole,
        fishingSkill = tonumber(fishSkill) or 0,
        level = pLevel,
        updatedAt = time(),
    }
    local fpDB = NS:GetFishingPolesDB()
    fpDB[exact] = rec
    return rec
end

function MR:GetSenderProtectedPoleSlot()
    local rec = MR:ScanCurrentPlayerFishingPoles()
    if type(rec) ~= "table" then return nil end
    return rec.bestBagKey
end

function MR:GetCharacterFishingPoleRecord(charName)
    if not charName then return nil end
    local exact = (NS.Roster and NS.Roster.FindVerifiedName) and NS.Roster:FindVerifiedName(charName) or charName
    local fpDB = (NS and type(NS.GetFishingPolesDB) == "function") and NS:GetFishingPolesDB() or {}
    if type(fpDB[exact]) == "table" then
        return fpDB[exact]
    end
    local exactLow = string.lower(tostring(exact))
    for k, v in pairs(fpDB) do
        if type(k) == "string" and string.lower(k) == exactLow and type(v) == "table" then
            return v
        end
    end
    return nil
end

function MR:GetCharacterFishingPoleSummary(charName)
    local rec = MR:GetCharacterFishingPoleRecord(charName)
    if type(rec) == "table" then
        if rec.hasPole then
            local bStr = (tonumber(rec.bestBonus) and tonumber(rec.bestBonus) > 0) and (" (+" .. tostring(rec.bestBonus) .. ")") or ""
            return "|cff00ccffPole:|r |cff00ff00" .. tostring(rec.bestName or "Owned") .. bStr .. "|r"
        else
            return "|cff00ccffPole:|r |cffff5555Needs Pole|r"
        end
    end
    return "|cff00ccffPole:|r |cffaaaaaaNot Scanned|r"
end

-- FU-061: Route tradeable (non-BoP) extra or upgrade fishing poles to alts needing a pole or an upgrade.
-- Strictly blocks BoP/bound poles; caller guards sender's own best pole via GetSenderProtectedPoleSlot().
function MR:FindBestFishingPoleRecipient(poleInfo, simPoleState)
    if type(poleInfo) ~= "table" then return nil, nil end
    if poleInfo.isBoP or poleInfo.isBound or not poleInfo.tradeable then
        return nil, "bop_blocked"
    end

    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}
    local poleBonus = tonumber(poleInfo.bonus) or 0
    local reqSkill = tonumber(poleInfo.reqSkill) or 0
    local reqLevel = tonumber(poleInfo.reqLevel) or 1

    local needAnyCands = {}
    local upgradeCands = {}

    for exactName, info in pairs(roster) do
        if type(info) == "table" and info.verified and not C.IsCurrentPlayer(exactName)
            and not (NS.Roster and NS.Roster:IsExcludedFromMail(info)) then
            local isOwn = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic")
            if isOwn then
                local cKey = C.CanonicalCharKey(exactName)
                local fpRec = MR:GetCharacterFishingPoleRecord(exactName)
                local simBonus = (type(simPoleState) == "table" and cKey) and simPoleState[cKey] or nil
                local hasPole = (simBonus ~= nil) or (type(fpRec) == "table" and fpRec.hasPole == true)
                local curBest = (simBonus ~= nil) and simBonus or (type(fpRec) == "table" and tonumber(fpRec.bestBonus)) or nil

                local altLevel = tonumber(info.level) or (type(fpRec) == "table" and tonumber(fpRec.level)) or 1
                local altFish = select(1, MR:GetCharacterProfessionSkill(exactName, "Fishing"))
                if altFish == nil and type(fpRec) == "table" then altFish = tonumber(fpRec.fishingSkill) end
                altFish = tonumber(altFish) or 0
                local canUseNow = (altLevel >= reqLevel) and (altFish >= reqSkill)
                local notActiveW, waveNum = MR:GetCharacterWavePriority(exactName)

                if not hasPole then
                    table.insert(needAnyCands, {
                        name = exactName,
                        key = cKey,
                        canUseNow = canUseNow and 0 or 1,
                        hasFishing = (altFish > 0) and 0 or 1,
                        notActiveWave = notActiveW,
                        waveNum = waveNum,
                        level = altLevel,
                    })
                elseif curBest ~= nil and poleBonus > curBest then
                    table.insert(upgradeCands, {
                        name = exactName,
                        key = cKey,
                        canUseNow = canUseNow and 0 or 1,
                        delta = poleBonus - curBest,
                        notActiveWave = notActiveW,
                        waveNum = waveNum,
                        level = altLevel,
                    })
                end
            end
        end
    end

    table.sort(needAnyCands, function(a, b)
        if a.canUseNow ~= b.canUseNow then return a.canUseNow < b.canUseNow end
        if a.hasFishing ~= b.hasFishing then return a.hasFishing < b.hasFishing end
        if a.notActiveWave ~= b.notActiveWave then return a.notActiveWave < b.notActiveWave end
        if a.waveNum ~= b.waveNum then return a.waveNum < b.waveNum end
        if a.level ~= b.level then return a.level > b.level end
        return string.lower(a.name) < string.lower(b.name)
    end)

    if #needAnyCands > 0 then
        local pick = needAnyCands[1]
        if type(simPoleState) == "table" and pick.key then
            simPoleState[pick.key] = poleBonus
        end
        return pick.name, "FishingPole(Need)"
    end

    table.sort(upgradeCands, function(a, b)
        if a.canUseNow ~= b.canUseNow then return a.canUseNow < b.canUseNow end
        if a.delta ~= b.delta then return a.delta > b.delta end
        if a.notActiveWave ~= b.notActiveWave then return a.notActiveWave < b.notActiveWave end
        if a.waveNum ~= b.waveNum then return a.waveNum < b.waveNum end
        if a.level ~= b.level then return a.level > b.level end
        return string.lower(a.name) < string.lower(b.name)
    end)

    if #upgradeCands > 0 then
        local pick = upgradeCands[1]
        if type(simPoleState) == "table" and pick.key then
            simPoleState[pick.key] = poleBonus
        end
        return pick.name, "FishingPole(Upgrade)"
    end

    -- All own alts already have an equal-or-better fishing pole -> BankAlt if allocated, else keep on self
    if IsBankAltEnabled() and NS and NS.Roster and type(NS.Roster.GetEligibleTargetsForCategory) == "function" then
        local bankEligible = NS.Roster:GetEligibleTargetsForCategory("BankAlt")
        if type(bankEligible) == "table" and #bankEligible > 0 then
            return bankEligible[1], "FishingPole(Extra->Bank)"
        end
    end
    return nil, nil
end

function MR:PrintFishingPoleStatus()
    MR:ScanCurrentPlayerFishingPoles()
    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}
    local rows = {}
    for exactName, info in pairs(roster) do
        if type(info) == "table" and info.verified then
            local isOwn = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic") or C.IsCurrentPlayer(exactName)
            if isOwn then
                local rec = MR:GetCharacterFishingPoleRecord(exactName)
                table.insert(rows, { name = exactName, level = tonumber(info.level) or 0, rec = rec })
            end
        end
    end
    table.sort(rows, function(a, b) return string.lower(a.name) < string.lower(b.name) end)
    NS:Print(string.format("=== WOWEngine Fishing Pole Tracker (%d own character(s)) ===", #rows))
    local missingCnt = 0
    for _, r in ipairs(rows) do
        local selfTag = C.IsCurrentPlayer(r.name) and " |cff00aeff(You)|r" or ""
        if type(r.rec) ~= "table" then
            missingCnt = missingCnt + 1
            NS:Print(string.format("  |cffffd100%s|r%s [Lv%d]: |cffff9900[NEEDS SCAN / NO POLE RECORDED]|r", r.name, selfTag, r.level))
        elseif not r.rec.hasPole then
            missingCnt = missingCnt + 1
            NS:Print(string.format("  |cffffd100%s|r%s [Lv%d]: |cffff5555[NEEDS FISHING POLE]|r (Fishing %d)", r.name, selfTag, r.level, tonumber(r.rec.fishingSkill) or 0))
        else
            local loc = r.rec.equipped and "Equipped" or "In Bag"
            local bagCnt = type(r.rec.bagged) == "table" and #r.rec.bagged or 0
            local extraStr = (r.rec.equipped and bagCnt > 0) and (" + " .. tostring(bagCnt) .. " in bag") or ((bagCnt > 1) and (" (" .. tostring(bagCnt) .. " total in bags)") or "")
            NS:Print(string.format("  |cff00ff00%s|r%s [Lv%d]: %s (+%d) [%s%s] (Fishing %d)",
                r.name, selfTag, r.level, tostring(r.rec.bestName or "Fishing Pole"), tonumber(r.rec.bestBonus) or 0, loc, extraStr, tonumber(r.rec.fishingSkill) or 0))
        end
    end
    if missingCnt > 0 then
        NS:Print(string.format("|cffffb300%d character(s) flagged as needing a fishing pole.|r Tradeable extra/upgrade poles auto-stage at the mailbox (BoP & your own best pole are strictly protected).", missingCnt))
    else
        NS:Print("|cff00ff88All tracked characters have a fishing pole!|r")
    end
end

local fpScanFrame = CreateFrame("Frame")
local fpScanPending = false
local fpScanDeferredCombat = false
pcall(fpScanFrame.RegisterEvent, fpScanFrame, "PLAYER_LOGIN")
pcall(fpScanFrame.RegisterEvent, fpScanFrame, "PLAYER_ENTERING_WORLD")
pcall(fpScanFrame.RegisterEvent, fpScanFrame, "PLAYER_EQUIPMENT_CHANGED")
pcall(fpScanFrame.RegisterEvent, fpScanFrame, "BAG_UPDATE_DELAYED")
pcall(fpScanFrame.RegisterEvent, fpScanFrame, "PLAYER_REGEN_ENABLED")
fpScanFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if not fpScanDeferredCombat then return end
        fpScanDeferredCombat = false
    elseif event == "BAG_UPDATE_DELAYED" and InCombatLockdown and InCombatLockdown() then
        fpScanDeferredCombat = true
        return
    end
    if fpScanPending then return end
    fpScanPending = true
    local function doScan()
        fpScanPending = false
        if InCombatLockdown and InCombatLockdown() then
            fpScanDeferredCombat = true
            return
        end
        pcall(MR.ScanCurrentPlayerFishingPoles, MR)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(2.0, doScan)
    else
        doScan()
    end
end)

-- ============================================================
-- RECIPE DETECTION & LEARNABLE / UPCOMING-LEARNABLE SORTER
-- ============================================================

function MR:IsRecipeItemName(name)
    if not name or C.IsSecret(name) then return false end
    local low = string.lower(C.Trim(tostring(name)))
    for _, prefix in ipairs(RECIPE_PREFIXES) do
        if string.sub(low, 1, #prefix) == prefix then
            return true
        end
    end
    return false
end

local function NormalizeRecipeNameKeys(name)
    if not name or C.IsSecret(name) then return nil, nil end
    local clean = string.lower(C.Trim(tostring(name)))
    if clean == "" then return nil, nil end
    local stripped = string.gsub(clean, "^[a-z]+:%s*", "")
    return clean, stripped
end

local function InferProfFromRecipeMeta(itemSubType, itemName, classID, subClassID, itemID, strippedKey)
    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9

    -- 0. WoW: Forever 1.60.1 rule: Healing Potion recipes/manuals belong to First Aid (never fall back to Alchemy)
    if type(itemName) == "string" and string.find(string.lower(itemName), "healing potion", 1, true) then
        return "First Aid", nil
    end

    -- 1. Check authoritative VendorRecipeAlert catalog metadata first (covers Rare/custom WoW Forever recipes)
    local VRA = NS and NS.VendorRecipeAlert
    if type(VRA) == "table" then
        local meta = (tonumber(itemID) and type(VRA.RECIPE_META_BY_ITEM_ID) == "table" and VRA.RECIPE_META_BY_ITEM_ID[tonumber(itemID)])
            or (strippedKey and type(VRA.RECIPE_META_BY_KEY) == "table" and VRA.RECIPE_META_BY_KEY[strippedKey])
            or nil
        if type(meta) == "table" and type(meta.prof) == "string" and meta.prof ~= "" then
            local canon = KNOWN_PROFS_LOWER[string.lower(C.Trim(meta.prof))]
            if canon then return canon, tonumber(meta.reqSkill) end
        end
    end

    -- 1b. Check ProfessionMatrices catalogs (covers Reputation / Drop / Quest / Trainer recipes)
    local PM = NS and NS.ProfessionMatrices
    if type(PM) == "table" then
        local numID = tonumber(itemID)
        for _, listKey in ipairs({ "REPUTATION_RECIPES", "DROP_RECIPES", "QUEST_RECIPES", "TRAINER_RECIPES" }) do
            local tbl = PM[listKey]
            if type(tbl) == "table" then
                for _, entry in ipairs(tbl) do
                    if type(entry) == "table" and entry.prof then
                        local matchID = (numID and tonumber(entry.itemID) == numID)
                        local eKey = (type(entry.name) == "string") and string.gsub(string.lower(C.Trim(entry.name)), "^[a-z]+:%s*", "") or nil
                        local matchKey = (strippedKey and eKey and eKey == strippedKey)
                        if matchID or matchKey then
                            local canon = KNOWN_PROFS_LOWER[string.lower(C.Trim(tostring(entry.prof)))]
                            local repTag = entry.repFaction and (tostring(entry.repFaction) .. " - " .. tostring(entry.repStanding or "Neutral")) or nil
                            if canon then return canon, tonumber(entry.reqSkill), repTag end
                        end
                    end
                end
            end
        end
    end

    -- 2. Check WoW Recipe subClassID directly (works synchronously via GetItemInfoInstant across all rarities)
    if tonumber(classID) == recipeClassID and tonumber(subClassID) and RECIPE_SUBCLASS_TO_PROF[tonumber(subClassID)] then
        return RECIPE_SUBCLASS_TO_PROF[tonumber(subClassID)], nil
    end

    -- 3. Check itemSubType string (exact or substring match for non-standard subtypes)
    if type(itemSubType) == "string" and itemSubType ~= "" then
        local lowSub = string.lower(C.Trim(itemSubType))
        local canon = KNOWN_PROFS_LOWER[lowSub]
        if canon then return canon, nil end
        for pLow, pCanon in pairs(KNOWN_PROFS_LOWER) do
            if string.find(lowSub, pLow, 1, true) then
                return pCanon, nil
            end
        end
    end

    -- 4. Name-prefix & material-keyword fallback (including Rare Tailoring & Learn-Later Leatherworking patterns)
    if type(itemName) == "string" and itemName ~= "" then
        local low = string.lower(C.Trim(itemName))
        if string.sub(low, 1, 6) == "plans:" then return "Blacksmithing", nil end
        if string.sub(low, 1, 10) == "schematic:" then return "Engineering", nil end
        if string.sub(low, 1, 8) == "formula:" then return "Enchanting", nil end
        if string.sub(low, 1, 7) == "manual:" or string.find(low, "first aid", 1, true)
            or string.find(low, "bandage", 1, true) or string.find(low, "healing potion", 1, true) then
            return "First Aid", nil
        end
        if string.sub(low, 1, 7) == "design:" then return "Jewelcrafting", nil end
        if string.sub(low, 1, 10) == "technique:" then return "Inscription", nil end
        if string.find(low, "fishing", 1, true) then return "Fishing", nil end
        if string.find(low, "cookbook", 1, true) then return "Cooking", nil end
        if string.sub(low, 1, 8) == "pattern:" then
            if string.find(low, "leather", 1, true) or string.find(low, "hide", 1, true) or string.find(low, "scale", 1, true)
                or string.find(low, "armor kit", 1, true) or string.find(low, "devilsaur", 1, true) or string.find(low, "scorpid", 1, true)
                or string.find(low, "turtle", 1, true) or string.find(low, "quiver", 1, true) or string.find(low, "ammo", 1, true)
                or string.find(low, "chimaeric", 1, true) or string.find(low, "chimeric", 1, true) or string.find(low, "frostsaber", 1, true)
                or string.find(low, "wicked", 1, true) or string.find(low, "raptor", 1, true) or string.find(low, "murloc", 1, true)
                or string.find(low, "wolf", 1, true) or string.find(low, "kodo", 1, true) or string.find(low, "barbaric", 1, true)
                or string.find(low, "hillman", 1, true) or string.find(low, "nightscape", 1, true) or string.find(low, "shadowskin", 1, true)
                or string.find(low, "feathered", 1, true) or string.find(low, "dusky", 1, true) or string.find(low, "stormshroud", 1, true)
                or string.find(low, "volcanic", 1, true) or string.find(low, "warbear", 1, true) or string.find(low, "ironfeather", 1, true)
                or string.find(low, "living ", 1, true) or string.find(low, "runic ", 1, true) or string.find(low, "wildfeather", 1, true)
                or string.find(low, "corehound", 1, true) or string.find(low, "onyxia", 1, true) or string.find(low, "chromatic", 1, true)
                or string.find(low, "voodoo", 1, true) or string.find(low, "shifting cloak", 1, true) or string.find(low, "swift boots", 1, true) then
                return "Leatherworking", nil
            end
            if string.find(low, "cloth", 1, true) or string.find(low, "silk", 1, true) or string.find(low, "linen", 1, true)
                or string.find(low, "wool", 1, true) or string.find(low, "mageweave", 1, true) or string.find(low, "runecloth", 1, true)
                or string.find(low, "felcloth", 1, true) or string.find(low, "mooncloth", 1, true) or string.find(low, "robe", 1, true)
                or string.find(low, "shirt", 1, true) or string.find(low, "bag", 1, true) or string.find(low, "dress", 1, true)
                or string.find(low, "sash", 1, true) or string.find(low, "cowl", 1, true) or string.find(low, "slippers", 1, true)
                or string.find(low, "vestments", 1, true) or string.find(low, "mantle", 1, true) or string.find(low, "shadoweave", 1, true)
                or string.find(low, "dreamweave", 1, true) or string.find(low, "cindercloth", 1, true) or string.find(low, "frostweave", 1, true)
                or string.find(low, "archmage", 1, true) or string.find(low, "truefaith", 1, true) or string.find(low, "wizardweave", 1, true)
                or string.find(low, "brightcloth", 1, true) or string.find(low, "winter night", 1, true) or string.find(low, "glacial", 1, true)
                or string.find(low, "azure", 1, true) or string.find(low, "adept", 1, true) or string.find(low, "star belt", 1, true)
                or string.find(low, "tuxedo", 1, true) or string.find(low, "admiral", 1, true) or string.find(low, "enchanter", 1, true)
                or string.find(low, "crimson", 1, true) or string.find(low, "wedding", 1, true) or string.find(low, "bottomless", 1, true)
                or string.find(low, "flarecore", 1, true) or string.find(low, "bloodvine", 1, true) or string.find(low, "argent", 1, true) then
                return "Tailoring", nil
            end
        end
        if string.sub(low, 1, 7) == "recipe:" then
            -- WoW: Forever 1.60.1: Healing Potions (Minor through Major) belong to First Aid, not Alchemy
            if string.find(low, "healing potion", 1, true) then
                return "First Aid", nil
            end
            if string.find(low, "potion", 1, true) or string.find(low, "elixir", 1, true) or string.find(low, "flask", 1, true)
                or string.find(low, "transmute", 1, true) or string.find(low, "oil", 1, true) or string.find(low, "philosopher", 1, true)
                or string.find(low, "gift of arthas", 1, true) or string.find(low, "alchemist", 1, true) then
                return "Alchemy", nil
            end
            return "Cooking", nil
        end
    end
    return nil, nil
end

-- Inspect a bag slot for recipe/pattern/schematic/formula/plan/manual/design metadata across ALL rarities (100% nil-safe)
function MR:InspectRecipeItem(bag, slot, itemLink, itemID, bagQuality)
    if not itemLink and not itemID then return nil end
    local itemName, _, quality, _, _, itemType, itemSubType, _, itemEquipLoc, _, _, classID, subClassID = C.GetItemInfo(itemLink or itemID)
    if classID == nil or subClassID == nil or not itemType or not itemSubType then
        local _, instType, instSubType, instEquipLoc, _, instClassID, instSubClassID = C.GetItemInfoInstant(itemLink or itemID)
        itemType = itemType or instType
        itemSubType = itemSubType or instSubType
        if not itemEquipLoc or itemEquipLoc == "" then itemEquipLoc = instEquipLoc end
        if classID == nil then classID = instClassID end
        if subClassID == nil then subClassID = instSubClassID end
    end
    classID = tonumber(classID)
    subClassID = tonumber(subClassID)
    quality = tonumber(quality) or tonumber(bagQuality) or InferQualityFromLink(itemLink)
    itemName = itemName or C.ExtractItemName(itemLink)
    if not itemName and itemID then
        C.RequestLoadItemDataByID(itemID)
    end

    -- Guard: never misclassify actual Bags/Containers as recipes
    if IsBagOrContainerItem(classID, itemEquipLoc, itemType) then
        return nil
    end

    local recipeClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
    if classID ~= recipeClassID and itemType ~= "Recipe" and itemType ~= "Recipes" and not MR:IsRecipeItemName(itemName) then
        return nil
    end

    local reqProf = nil
    local reqSkill = nil
    local repGate = nil
    local alreadyKnownBySelf = false
    local knownConst = ITEM_SPELL_KNOWN and string.lower(ITEM_SPELL_KNOWN) or "already known"

    local function parseTooltipLine(rawText)
        if not rawText or C.IsSecret(rawText) then return false end
        local clean = StripColorCodes(tostring(rawText))
        local low = string.lower(clean)
        if IsUseEffectLine(clean) then
            return true -- stop before embedded crafted-item lines
        end
        if string.find(low, knownConst, 1, true) or string.find(low, "already known", 1, true) then
            alreadyKnownBySelf = true
        end
        -- Match "Requires Tailoring (250)", "Requires: Leatherworking (180)", OR direct "Leatherworking (180)"
        local hasRequires = (string.find(low, "requires", 1, true) ~= nil)
        local matchedProf = false
        for pLow, pCanon in pairs(KNOWN_PROFS_LOWER) do
            local sPos = string.find(low, pLow, 1, true)
            if sPos then
                local afterProf = string.sub(low, sPos + #pLow)
                local parsedNum = tonumber(string.match(afterProf, "%((%d+)%)") or string.match(afterProf, "%s+(%d+)"))
                if hasRequires or parsedNum then
                    reqProf = pCanon
                    if parsedNum then reqSkill = parsedNum end
                    matchedProf = true
                    break
                end
            end
        end
        -- Capture faction/reputation gate tag cleanly (never drops or blocks profession evaluation)
        if not matchedProf and hasRequires then
            local repMatch = string.match(clean, "[Rr]equires:?%s*(.+%-%s*[A-Za-z]+)%s*$")
            if repMatch and (string.find(low, "friendly", 1, true) or string.find(low, "honored", 1, true)
                or string.find(low, "revered", 1, true) or string.find(low, "exalted", 1, true)) then
                repGate = C.Trim(repMatch)
            end
        end
        return false
    end

    if bag ~= nil and slot ~= nil then
        local tipLines = SafeReadBagTooltipLines(bag, slot)
        for _, entry in ipairs(tipLines) do
            if (entry.index or 0) >= 2 then
                local stopL = parseTooltipLine(entry.left)
                local stopR = parseTooltipLine(entry.right)
                if stopL or stopR then break end
            end
        end
    end

    local fullKey, strippedKey = NormalizeRecipeNameKeys(itemName)
    local inferredProf, inferredSkill, inferredRep = InferProfFromRecipeMeta(itemSubType, itemName, classID, subClassID, itemID, strippedKey)
    reqProf = reqProf or inferredProf
    reqSkill = tonumber(reqSkill) or tonumber(inferredSkill) or 1
    repGate = repGate or inferredRep
    if not repGate and NS and type(NS.VendorRecipeAlert) == "table" then
        local VRA = NS.VendorRecipeAlert
        local vMeta = (tonumber(itemID) and type(VRA.RECIPE_META_BY_ITEM_ID) == "table" and VRA.RECIPE_META_BY_ITEM_ID[tonumber(itemID)])
            or (strippedKey and type(VRA.RECIPE_META_BY_KEY) == "table" and VRA.RECIPE_META_BY_KEY[strippedKey]) or nil
        if type(vMeta) == "table" and type(vMeta.repNote) == "string" and vMeta.repNote ~= "" and vMeta.repNote ~= "Limited Supply" then
            repGate = vMeta.repNote
        end
    end
    if not reqProf and itemID then
        C.RequestLoadItemDataByID(itemID)
    end

    return {
        itemID = tonumber(itemID),
        itemLink = itemLink,
        name = itemName or "Recipe",
        quality = quality,
        classID = classID,
        subClassID = subClassID,
        reqProf = reqProf,
        reqSkill = reqSkill,
        repGate = repGate,
        alreadyKnownBySelf = alreadyKnownBySelf,
        fullKey = fullKey,
        strippedKey = strippedKey,
        bag = bag,
        slot = slot,
    }
end

function MR:IsRecipeKnownByChar(charName, recipeInfo)
    if not charName or type(recipeInfo) ~= "table" then return false end
    -- ERR-105: Never treat stale dropped-profession caches as "known" when character does not have reqProf trained
    if recipeInfo.reqProf and NS and type(NS.VendorRecipeAlert) == "table" and type(NS.VendorRecipeAlert.CharHasProfession) == "function" then
        local hasP = NS.VendorRecipeAlert:CharHasProfession(charName, recipeInfo.reqProf)
        if hasP == false then
            return false
        end
    end
    if C.IsCurrentPlayer(charName) and recipeInfo.alreadyKnownBySelf then
        return true
    end
    local cKey = C.CanonicalCharKey(charName)
    if cKey and type(WOWEngineDB) == "table" and type(WOWEngineDB.learnedRecipesByChar) == "table" then
        local charTbl = WOWEngineDB.learnedRecipesByChar[cKey]
        if type(charTbl) == "table" then
            if (recipeInfo.fullKey and charTbl[recipeInfo.fullKey])
                or (recipeInfo.strippedKey and charTbl[recipeInfo.strippedKey]) then
                return true
            end
        end
    end
    if NS and type(NS.VendorRecipeAlert) == "table" and type(NS.VendorRecipeAlert.GetCharRecipeStatus) == "function" then
        local okV, vState = pcall(NS.VendorRecipeAlert.GetCharRecipeStatus, NS.VendorRecipeAlert, charName, {
            name = recipeInfo.name,
            itemID = recipeInfo.itemID,
            prof = recipeInfo.reqProf,
            key = recipeInfo.strippedKey,
        })
        if okV and vState == "known" then
            return true
        end
    end
    if C.IsAltoholicRecipeKnown then
        local okA, known = pcall(C.IsAltoholicRecipeKnown, charName, recipeInfo.name, nil, nil, recipeInfo.reqProf)
        if okA and known == true then return true end
    end
    return false
end

-- Check whether a character has two confirmed primary professions that exclude targetProf
local function HasTwoOtherPrimaryProfs(charInfo, targetProf)
    if type(charInfo) ~= "table" or type(charInfo.professions) ~= "table" or not targetProf then
        return false
    end
    local targetLow = string.lower(tostring(targetProf))
    if targetLow == "cooking" or targetLow == "first aid" or targetLow == "fishing" then
        return false
    end
    local otherCount = 0
    for pName in pairs(charInfo.professions) do
        if type(pName) == "string" then
            local pLow = string.lower(C.Trim(pName))
            if pLow == targetLow or string.find(pLow, targetLow, 1, true) then
                return false
            elseif not string.find(pLow, "cooking", 1, true)
                and not string.find(pLow, "first aid", 1, true)
                and not string.find(pLow, "fishing", 1, true) then
                otherCount = otherCount + 1
            end
        end
    end
    return otherCount >= 2
end

-- Find the best character for a recipe across ALL rarities (Common/Uncommon/Rare/Epic) and skill levels,
-- including "Learn Later" recipes whose required skill exceeds the character's current skill.
-- Returns: recipientName (string|nil), status ("learnable"|"upcoming"|"future"|"planned"|"surplus"|"self_learnable"|"self_upcoming"|"self_future"|"none"), routeLabel, sortPriority, meta
function MR:FindBestRecipeRecipient(recipeInfo, simQueuedRecipes)
    if type(recipeInfo) ~= "table" then
        return nil, "none", "Recipe", 6, nil
    end

    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}
    local reqProf = recipeInfo.reqProf
    local reqSkill = tonumber(recipeInfo.reqSkill) or 1
    local upcomingWin = tonumber(MR.RECIPE_UPCOMING_WINDOW) or 50
    local keepOwn = not (WOWEngineDB and WOWEngineDB.keepOwnCategoryMats == false)
    local recKey = recipeInfo.strippedKey or recipeInfo.fullKey or (recipeInfo.itemID and ("item:" .. tostring(recipeInfo.itemID))) or nil

    local candidateList = {}
    local seen = {}
    local function addCand(rawName, cfgIdx)
        local exact = (NS and NS.Roster and NS.Roster.FindVerifiedName) and NS.Roster:FindVerifiedName(rawName) or rawName
        if not exact then return end
        local info = type(roster) == "table" and roster[exact] or nil
        if info and NS and NS.Roster and NS.Roster.IsExcludedFromMail and NS.Roster:IsExcludedFromMail(info) then
            return
        end
        local k = C.CanonicalCharKey(exact)
        if not k or seen[k] then return end
        seen[k] = true
        table.insert(candidateList, { name = exact, key = k, info = info, cfgIdx = cfgIdx or 999 })
    end

    if reqProf and PROF_TO_MAIL_CAT[reqProf] and NS and NS.Roster and NS.Roster.GetCategoryTargets then
        local okT, targets = pcall(NS.Roster.GetCategoryTargets, NS.Roster, PROF_TO_MAIL_CAT[reqProf])
        if okT and type(targets) == "table" then
            for idx, rawT in ipairs(targets) do
                addCand(rawT, idx)
            end
        end
    end
    if type(roster) == "table" then
        for exactName, info in pairs(roster) do
            if type(info) == "table" and info.verified and not (NS.Roster and NS.Roster:IsExcludedFromMail(info)) then
                local isOwn = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic") or C.IsCurrentPlayer(exactName)
                if isOwn then addCand(exactName, nil) end
            end
        end
    end
    local selfName = C.GetPlayerName and C.GetPlayerName() or nil
    if selfName then addCand(selfName, nil) end

    local selfCand = nil
    local altCands = {}

    if reqProf then
        for _, c in ipairs(candidateList) do
            local skill, isLearned, isPlanned = MR:GetCharacterProfessionSkill(c.name, reqProf)
            local sk = tonumber(skill) or 0
            local actuallyTrained = isLearned and (sk >= 1)
            local isConfiguredRoute = (c.cfgIdx < 999) and not HasTwoOtherPrimaryProfs(c.info, reqProf)
            if (actuallyTrained or isPlanned or isConfiguredRoute) and not MR:IsRecipeKnownByChar(c.name, recipeInfo) then
                local statusRank, statusName, gap
                if actuallyTrained and sk >= reqSkill then
                    statusRank = 1
                    statusName = "learnable"
                    gap = 0
                elseif actuallyTrained and sk > 0 and (reqSkill - sk) <= upcomingWin then
                    statusRank = 2
                    statusName = "upcoming"
                    gap = reqSkill - sk
                elseif actuallyTrained then
                    -- Learn Later: character has this profession trained, even if skill is below reqSkill (e.g. LW 50 -> pattern 180)
                    statusRank = 3
                    statusName = "future"
                    gap = math.max(0, reqSkill - sk)
                else
                    -- Learn Later (Planned / Configured crafter alt)
                    statusRank = 4
                    statusName = "planned"
                    gap = reqSkill
                end

                local notActiveW, waveNum = MR:GetCharacterWavePriority(c.name)
                local rec = {
                    name = c.name,
                    key = c.key,
                    skill = sk,
                    reqSkill = reqSkill,
                    statusRank = statusRank,
                    statusName = statusName,
                    gap = gap,
                    notActiveWave = notActiveW,
                    waveNum = waveNum,
                    cfgIdx = c.cfgIdx,
                    level = tonumber(c.info and c.info.level) or 0,
                }
                if C.IsCurrentPlayer(c.name) then
                    -- Keep on self only if self doesn't already have a spare copy stashed in Bank
                    local selfInBank = 0
                    if C and type(C.GetOwnedItemLocation) == "function" then
                        local okO, _, inBk = pcall(C.GetOwnedItemLocation, c.name, recipeInfo.itemID, recipeInfo.name)
                        if okO and type(inBk) == "number" then selfInBank = inBk end
                    end
                    if selfInBank == 0 then
                        selfCand = rec
                    end
                else
                    -- Skip mailing a duplicate recipe to an alt who already owns it in Bag/Bank or already has one queued this pass!
                    local altOwnedLoc = nil
                    if C and type(C.GetOwnedItemLocation) == "function" then
                        local okO, _, _, loc = pcall(C.GetOwnedItemLocation, c.name, recipeInfo.itemID, recipeInfo.name)
                        if okO then altOwnedLoc = loc end
                    end
                    local alreadyQueued = (type(simQueuedRecipes) == "table" and c.key and recKey
                        and type(simQueuedRecipes[c.key]) == "table" and simQueuedRecipes[c.key][recKey] == true)
                    if not altOwnedLoc and not alreadyQueued then
                        table.insert(altCands, rec)
                    end
                end
            end
        end
    end

    table.sort(altCands, function(a, b)
        if a.statusRank ~= b.statusRank then return a.statusRank < b.statusRank end
        if a.notActiveWave ~= b.notActiveWave then return a.notActiveWave < b.notActiveWave end
        if a.waveNum ~= b.waveNum then return a.waveNum < b.waveNum end
        if a.statusRank == 1 then
            -- Among characters who can learn it now, prefer the lower-skill leveling crafter (more skill-up value)
            if a.skill ~= b.skill then return a.skill < b.skill end
        else
            -- Among upcoming/learn-later characters, prefer the one closest to unlocking reqSkill
            if a.gap ~= b.gap then return a.gap < b.gap end
        end
        if a.cfgIdx ~= b.cfgIdx then return a.cfgIdx < b.cfgIdx end
        if a.level ~= b.level then return a.level > b.level end
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)

    local bestAlt = altCands[1]

    -- Keep on self if current character can learn it now, soon, or later (when no alt can learn it sooner)
    if keepOwn and selfCand then
        if selfCand.statusRank == 1 then
            return nil, "self_learnable", "Recipe(Now)", 1, selfCand
        elseif selfCand.statusRank == 2 and (not bestAlt or bestAlt.statusRank >= 2) then
            return nil, "self_upcoming", "Recipe(Soon)", 2, selfCand
        elseif selfCand.statusRank == 3 and (not bestAlt or bestAlt.statusRank >= 3) then
            return nil, "self_future", "Recipe(Later)", 3, selfCand
        end
    end

    if bestAlt then
        if type(simQueuedRecipes) == "table" and bestAlt.key and recKey then
            simQueuedRecipes[bestAlt.key] = simQueuedRecipes[bestAlt.key] or {}
            simQueuedRecipes[bestAlt.key][recKey] = true
        end
        if bestAlt.statusRank == 1 then
            return bestAlt.name, "learnable", "Recipe(Now)", 1, bestAlt
        elseif bestAlt.statusRank == 2 then
            return bestAlt.name, "upcoming", "Recipe(Soon)", 2, bestAlt
        elseif bestAlt.statusRank == 3 then
            return bestAlt.name, "future", "Recipe(Later)", 3, bestAlt
        else
            return bestAlt.name, "planned", "Recipe(Later)", 3, bestAlt
        end
    end

    -- Nobody on roster needs this recipe (all crafters already know or own it) -> BankAlt surplus fallback
    if IsBankAltEnabled() and NS and NS.Roster and NS.Roster.GetEligibleTargetsForCategory then
        local okB, bankTargets = pcall(NS.Roster.GetEligibleTargetsForCategory, NS.Roster, "BankAlt")
        if okB and type(bankTargets) == "table" and #bankTargets > 0 then
            return bankTargets[1], "surplus", "Recipe(Surplus)", 7, nil
        end
    end

    return nil, "none", "Recipe", 7, nil
end

-- Visual diagnostic command (/he recipes): lists bag recipes sorted by Learnable Now / Upcoming-Learnable
function MR:PrintRecipeSortSummary()
    if NS and NS.Roster and NS.Roster.ScanAll then
        pcall(NS.Roster.ScanAll, NS.Roster, true)
    end
    local maxBags = C.GetMaxBagIndex()
    local found = {}
    local simQueued = {}

    for bag = 0, maxBags do
        local numSlots = C.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local _, _, isLocked, bagQuality, link, itemID, isBound = C.GetContainerItemDetails(bag, slot)
            if not link then link = C.GetContainerItemLink(bag, slot) end
            if link then
                itemID = itemID or C.ExtractItemID(link)
                local rec = MR:InspectRecipeItem(bag, slot, link, itemID, bagQuality)
                if rec then
                    local bound = MR:IsHardProtected(itemID, link, bag, slot, isLocked, isBound)
                    local dest, status, _, sortPrio, meta = MR:FindBestRecipeRecipient(rec, simQueued)
                    table.insert(found, {
                        rec = rec,
                        bound = bound,
                        dest = dest,
                        status = status,
                        sortPrio = sortPrio or 7,
                        meta = meta,
                    })
                end
            end
        end
    end

    NS:Print(string.format("=== WOWEngine Recipe Sorter (%d recipe(s) in bags 0..%d) ===", #found, maxBags))
    if #found == 0 then
        NS:Print("  No recipe/pattern/schematic/formula/plan/manual/design items found in your bags.")
        return
    end

    table.sort(found, function(a, b)
        if a.sortPrio ~= b.sortPrio then return a.sortPrio < b.sortPrio end
        return string.lower(a.rec.name or "") < string.lower(b.rec.name or "")
    end)

    for _, row in ipairs(found) do
        local r = row.rec
        local reqStr = r.reqProf and (r.reqProf .. " " .. tostring(r.reqSkill or 1)) or "Unknown Prof"
        local repStr = (type(r.repGate) == "string" and r.repGate ~= "") and (" |cfff5a623[Rep: " .. r.repGate .. "]|r") or ""
        local qualTag = (r.quality == 4 and "|cffa335ee[Epic]|r ")
            or (r.quality == 3 and "|cff0070dd[Rare]|r ")
            or (r.quality == 2 and "|cff1eff00[Uncommon]|r ") or ""
        local tag, destStr
        if row.status == "self_learnable" then
            tag = "|cff00ff00[LEARN NOW - YOU]|r"
            destStr = string.format("Already owned in Bag — learnable now! (have %s / requires %d)",
                tostring(row.meta and row.meta.skill or "?"), tonumber(r.reqSkill) or 1)
        elseif row.status == "self_upcoming" then
            tag = "|cff33dddd[OWNED IN BAG - UPCOMING]|r"
            destStr = string.format("Already owned in Bag — requires Skill %d (have %s, +%s away)",
                tonumber(r.reqSkill) or 1, tostring(row.meta and row.meta.skill or "?"), tostring(row.meta and row.meta.gap or "?"))
        elseif row.status == "self_future" then
            tag = "|cff88bbff[OWNED IN BAG - LEARN LATER]|r"
            destStr = string.format("Keep for self — requires Skill %d (have %s, +%s away)",
                tonumber(r.reqSkill) or 1, tostring(row.meta and row.meta.skill or 0), tostring(row.meta and row.meta.gap or "?"))
        elseif row.bound then
            tag = "|cffaaaaaa[SOULBOUND]|r"
            destStr = r.alreadyKnownBySelf and "Already known" or ("Soulbound — requires Skill " .. tostring(tonumber(r.reqSkill) or 1))
        elseif row.status == "learnable" then
            tag = "|cff00ff00[LEARN NOW]|r"
            destStr = string.format("-> |cff00aeff%s|r (have %s / requires %d)",
                tostring(row.dest), tostring(row.meta and row.meta.skill or "?"), tonumber(r.reqSkill) or 1)
        elseif row.status == "upcoming" then
            tag = "|cffffd100[UPCOMING]|r"
            destStr = string.format("-> |cff00aeff%s|r (requires Skill %d — alt has %s, +%s away)",
                tostring(row.dest), tonumber(r.reqSkill) or 1, tostring(row.meta and row.meta.skill or "?"), tostring(row.meta and row.meta.gap or "?"))
        elseif row.status == "future" or row.status == "planned" then
            tag = "|cff88bbff[LEARN LATER]|r"
            destStr = string.format("-> |cff00aeff%s|r (requires Skill %d — alt has %s, +%s away)",
                tostring(row.dest), tonumber(r.reqSkill) or 1, tostring(row.meta and row.meta.skill or 0), tostring(row.meta and row.meta.gap or "?"))
        elseif row.status == "surplus" then
            tag = "|cffaaaaaa[SURPLUS]|r"
            destStr = "-> |cffffd100" .. tostring(row.dest) .. "|r (BankAlt — all eligible crafters know or own it)"
        else
            tag = "|cffaaaaaa[KNOWN/OWNED]|r"
            destStr = "No eligible recipient (already known or owned in Bag/Bank)"
        end
        NS:Print(string.format("  %s %s%s (%s)%s %s", tag, qualTag, tostring(r.name), reqStr, repStr, destStr))
    end
end

-- Check whether targetName is a Tailor (learned or planned) or has a known recipe requiring this bolt
function MR:CanCharacterUseBolts(targetName, itemID)
    if not targetName then return false end
    local roster = NS:GetActiveRoster()
    local exact = NS.Roster:FindVerifiedName(targetName) or targetName
    local info = roster and roster[exact]
    if info and type(info.professions) == "table" then
        for pName in pairs(info.professions) do
            if type(pName) == "string" and string.find(string.lower(pName), "tailor", 1, true) then
                return true
            end
        end
    end
    if NS.Roster and NS.Roster.GetCharacterProfessionProfile then
        local prof = NS.Roster:GetCharacterProfessionProfile(exact)
        if prof then
            if (prof.p1 and prof.p1.name and string.find(string.lower(prof.p1.name), "tailor", 1, true))
                or (prof.p2 and prof.p2.name and string.find(string.lower(prof.p2.name), "tailor", 1, true)) then
                return true
            end
        end
    end
    if itemID and C.GetMastercraftTopProfitReagentInfo then
        local usesInMC = C.GetMastercraftTopProfitReagentInfo(itemID, exact)
        if usesInMC then return true end
    end
    return false
end

function MR:FilterBoltOfClothTargets(candidates, itemID)
    local out = {}
    local seen = {}
    local isSelfTailor = false

    for _, name in ipairs(candidates or {}) do
        if MR:CanCharacterUseBolts(name, itemID) then
            if C.IsCurrentPlayer(name) then
                isSelfTailor = true
            else
                local k = C.CanonicalCharKey(name)
                if k and not seen[k] then
                    seen[k] = true
                    table.insert(out, name)
                end
            end
        end
    end

    -- Fallback: if no configured Cloth recipient was a Tailor, check verified own roster for Tailors
    if #out == 0 then
        local roster = NS:GetActiveRoster()
        for exactName, info in pairs(roster) do
            if info and info.verified and not NS.Roster:IsExcludedFromMail(info) then
                local isOwn = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic")
                if isOwn and MR:CanCharacterUseBolts(exactName, itemID) then
                    if C.IsCurrentPlayer(exactName) then
                        isSelfTailor = true
                    else
                        local k = C.CanonicalCharKey(exactName)
                        if k and not seen[k] then
                            seen[k] = true
                            table.insert(out, exactName)
                        end
                    end
                end
            end
        end
        table.sort(out, function(a, b) return string.lower(a) < string.lower(b) end)
    end

    if isSelfTailor and WOWEngineDB and WOWEngineDB.keepOwnCategoryMats then
        return {}, true
    end
    return out, isSelfTailor
end

function MR:GetFirstAidSkill(charInfo)
    if type(charInfo) ~= "table" then return nil end
    if type(charInfo.subProfessions) == "table" then
        for k, v in pairs(charInfo.subProfessions) do
            if type(k) == "string" and string.find(string.lower(k), "first aid", 1, true) then
                return tonumber(v) or 0
            end
        end
    end
    if type(charInfo.professions) == "table" then
        for k, v in pairs(charInfo.professions) do
            if type(k) == "string" and string.find(string.lower(k), "first aid", 1, true) then
                return tonumber(v) or 0
            end
        end
    end
    -- Own logged-in character whose subProfessions were scanned without First Aid -> skill 0 (< 80)
    if charInfo.source == "login" or type(charInfo.subProfessions) == "table" then
        return 0
    end
    return nil
end

-- Returns priority recipients needing Linen Cloth for First Aid (skill < 80).
-- Characters at 80+ First Aid are automatically excluded from First Aid Linen priority.
function MR:GetFirstAidLinenPriorityTargets()
    local roster = NS:GetActiveRoster()
    local candidates = {}
    local isSelfNeedsFA = false

    for exactName, info in pairs(roster) do
        if info and info.verified and not NS.Roster:IsExcludedFromMail(info) then
            local isOwn = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic")
            if isOwn then
                local faSkill = MR:GetFirstAidSkill(info)
                if faSkill ~= nil and faSkill < 80 then
                    if C.IsCurrentPlayer(exactName) then
                        isSelfNeedsFA = true
                    else
                        table.insert(candidates, {
                            name = exactName,
                            faSkill = faSkill,
                            level = tonumber(info.level) or 0,
                        })
                    end
                end
            end
        end
    end

    -- Prioritize characters already training First Aid (1..79) closest to 80, then by level
    table.sort(candidates, function(a, b)
        local aStarted = a.faSkill > 0 and 1 or 0
        local bStarted = b.faSkill > 0 and 1 or 0
        if aStarted ~= bStarted then return aStarted > bStarted end
        if a.faSkill ~= b.faSkill then return a.faSkill > b.faSkill end
        if a.level ~= b.level then return a.level > b.level end
        return string.lower(a.name) < string.lower(b.name)
    end)

    local eligible = {}
    for _, c in ipairs(candidates) do
        table.insert(eligible, c.name)
    end
    if isSelfNeedsFA and WOWEngineDB and WOWEngineDB.keepOwnCategoryMats then
        return {}, true
    end
    return eligible, isSelfNeedsFA
end

-- Checks whether a trade-good reagent's recipes have turned grey/green (no yellow/orange skill-up value and not favorited) for targetName
function MR:IsReagentGreyForTarget(itemID, itemName, cat, targetName)
    if not targetName or not cat then return false, nil, nil end
    if cat == "Bags" or cat == "BankAlt" or cat == "BankAltLockboxes" or cat == "Lockboxes" or cat == "DisenchantBoE" or cat == "Recipe" or cat == "FishingPole" then return false, nil, nil end

    -- FU-059 / FU-060: Favorited recipes or confirmed yellow/orange recipes are NEVER skipped as grey
    local rState = (C and type(C.GetCharacterReagentRecipeState) == "function")
        and C.GetCharacterReagentRecipeState(targetName, itemID, itemName, nil) or nil
    if type(rState) == "table" then
        if rState.isFavorite == true or rState.hasYellowOrOrange == true then
            return false, nil, nil
        end
    end

    -- 1. Check Mastercraft's live recipe difficulty cache if available
    local mcGrey = C.IsMastercraftReagentGrey and C.IsMastercraftReagentGrey(itemID, targetName)
    if mcGrey == false then
        -- Double-check yellow/orange vs green only (FU-059)
        if type(rState) == "table" and rState.hasYellowOrOrange == false then
            return true, cat, nil
        end
        return false, nil, nil
    end

    local roster = NS:GetActiveRoster()
    local exact = NS.Roster:FindVerifiedName(targetName) or targetName
    local info = roster and roster[exact]

    -- Special case: raw cloth (never Bolts of Cloth!) is not grey if target still needs First Aid for that cloth tier
    if cat == "Cloth" and not MR:IsBoltOfClothItem(itemID, itemName) and info then
        local faSkill = MR:GetFirstAidSkill(info)
        local tierSpec = MR:GetMaterialTierSpec(itemID, itemName, cat)
        if faSkill ~= nil and type(tierSpec) == "table" and type(tierSpec.profs) == "table" then
            for _, pe in ipairs(tierSpec.profs) do
                if pe.prof == "First Aid" and faSkill >= (tonumber(pe.minSkill) or 0) and faSkill < (tonumber(pe.maxSkill) or 80) then
                    return false, "First Aid", faSkill
                end
            end
        end
    end

    if mcGrey == true then
        return true, cat, nil
    end

    -- 2. Check per-profession skill-up ceiling from REAGENT_TIER_BY_ID / REAGENT_TIER_BY_NAME
    local tierSpec = MR:GetMaterialTierSpec(itemID, itemName, cat)
    local isBolt = MR:IsBoltOfClothItem(itemID, itemName)
    if type(tierSpec) == "table" and type(tierSpec.profs) == "table" then
        local sawProf = false
        local allGrey = true
        local lowestSkill = nil
        local matchedProf = nil
        for _, pe in ipairs(tierSpec.profs) do
            if not (isBolt and pe.isSub) then
                local r, isLearned = MR:GetCharacterProfessionSkill(exact, pe.prof)
                if isLearned and tonumber(r) and tonumber(r) > 0 then
                    local sk = tonumber(r)
                    local maxSk = tonumber(pe.maxSkill) or 300
                    sawProf = true
                    if lowestSkill == nil or sk < lowestSkill then
                        lowestSkill = sk
                        matchedProf = pe.prof
                    end
                    if sk < maxSk then
                        allGrey = false
                    end
                end
            end
        end
        if sawProf then
            return allGrey, matchedProf, lowestSkill
        end
    end

    local greyAt = (itemID and REAGENT_GREY_SKILL_BY_ID[tonumber(itemID)])
        or (itemName and REAGENT_GREY_SKILL_BY_NAME[string.lower(C.Trim(itemName))])
    if not greyAt or not info or type(info.professions) ~= "table" then
        return false, nil, nil
    end

    local profNames = CATEGORY_CRAFT_PROFS[cat]
    if not profNames then return false, nil, nil end

    local sawProf = false
    local lowestRelevantSkill = nil
    local matchedProf = nil
    for _, pName in ipairs(profNames) do
        local r = tonumber(info.professions[pName])
        if r and r > 0 then
            sawProf = true
            if lowestRelevantSkill == nil or r < lowestRelevantSkill then
                lowestRelevantSkill = r
                matchedProf = pName
            end
        end
    end

    if sawProf and lowestRelevantSkill and lowestRelevantSkill >= greyAt then
        return true, matchedProf, lowestRelevantSkill
    end
    return false, matchedProf, lowestRelevantSkill
end

local function MakeGreyOverrideKey(itemID, itemName, targetName)
    local itemPart = itemID and tostring(itemID) or string.lower(tostring(itemName or "?"))
    local charPart = C.CanonicalCharKey(targetName) or string.lower(tostring(targetName or "?"))
    return itemPart .. "::" .. charPart
end

function MR:ShowNextGreyOverridePopup()
    if not MR.greyPromptQueue or #MR.greyPromptQueue == 0 then return end
    local entry = table.remove(MR.greyPromptQueue, 1)
    if not entry then return end
    MR:ShowGreyOverridePopup(entry)
end

-- Clean Blizzard blue-and-gold popup dialog for grey-recipe reagent overrides (visual routing only; never calls SendMail)
function MR:ShowGreyOverridePopup(entry)
    if not entry then return end
    if not MR.greyPromptFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineGreyOverrideFrame", UIParent, template)
        f:SetSize(430, 195)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 50)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)

        if f.SetBackdrop then
            pcall(function()
                f:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 14,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                f:SetBackdropColor(0.04, 0.09, 0.19, 0.98)
                f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineGreyOverrideFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(34)
        headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.95)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -11)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Grey-Recipe Reagent Override|r")

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, { kind = "window", headerBg = headerBg, headerHeight = 34, closeBtn = closeBtn, titleFS = title })
        end
        closeBtn:SetScript("OnClick", function()
            f:Hide()
            MR:ShowNextGreyOverridePopup()
        end)

        local itemTxt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        itemTxt:SetPoint("TOPLEFT", 16, -48)
        itemTxt:SetWidth(398)
        itemTxt:SetJustifyH("LEFT")
        f.itemTxt = itemTxt

        local bodyTxt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        bodyTxt:SetPoint("TOPLEFT", itemTxt, "BOTTOMLEFT", 0, -8)
        bodyTxt:SetWidth(398)
        bodyTxt:SetJustifyH("LEFT")
        f.bodyTxt = bodyTxt

        local overrideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        overrideBtn:SetSize(148, 24)
        overrideBtn:SetPoint("BOTTOMLEFT", 16, 14)
        overrideBtn:SetText("Override & Send")
        overrideBtn:SetScript("OnClick", function()
            local cur = f.currentEntry
            f:Hide()
            if cur and cur.overrideKey then
                MR.greyOverrides[cur.overrideKey] = "send"
                NS:Print(string.format("Override approved: marked |cffffd100%s|r to stage for |cff00ff00%s|r (click Send manually).",
                    tostring(cur.itemName or "item"), tostring(cur.target or "alt")))
                if #MR.greyPromptQueue > 0 then
                    MR:ShowNextGreyOverridePopup()
                elseif MR.isMailboxOpen or (MailFrame and MailFrame:IsShown()) then
                    pcall(function() MR:StageNextBatch(cur.forcedTarget) end)
                end
            end
        end)
        f.overrideBtn = overrideBtn

        local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        skipBtn:SetSize(104, 24)
        skipBtn:SetPoint("BOTTOMRIGHT", -16, 14)
        skipBtn:SetText("Skip")
        skipBtn:SetScript("OnClick", function()
            local cur = f.currentEntry
            f:Hide()
            if cur and cur.overrideKey then
                MR.greyOverrides[cur.overrideKey] = "skip"
                NS:Print(string.format("Skipped grey-recipe reagent |cffffd100%s|r for |cffaaaaaa%s|r.",
                    tostring(cur.itemName or "item"), tostring(cur.target or "alt")))
            end
            MR:ShowNextGreyOverridePopup()
        end)
        f.skipBtn = skipBtn

        MR.greyPromptFrame = f
    end

    local f = MR.greyPromptFrame
    f.currentEntry = entry
    local profMeta = entry.profName and (entry.skillRank and (entry.profName .. " " .. tostring(entry.skillRank)) or entry.profName) or "Crafting"
    f.itemTxt:SetText(string.format("|cffffd100%s|r  ->  |cff00ff00%s|r (%s)",
        tostring(entry.itemName or "Reagent"), tostring(entry.target or "Alt"), profMeta))

    if entry.isTop3 then
        local craftNote = entry.recipeName and ("\n|cff00aeffTop #" .. tostring(entry.profitRank or 1) .. " Craft:|r " .. tostring(entry.recipeName)) or ""
        f.bodyTxt:SetText("Recipe is grey for skill-ups, but Mastercraft ranks this in the Top 3 for profit. Override and mark to send anyway?" .. craftNote)
    else
        f.bodyTxt:SetText("Recipe is grey for skill-ups for this character and is not in Mastercraft's Top 3 for profit. Override and mark to send anyway?")
    end

    f:Show()
    f:Raise()
end

-- ============================================================
-- FU-086: LOCKED LOCKBOX & JUNKBOX ROUTER (WoW: Forever 1.60.1)
-- Priority A: BankAlt with Lockboxes override enabled (explicit user opt-in)
-- Priority B: Highest-level same-faction Rogue with Lockpicking skill (self-keep guarded)
-- Priority C: Clean fallback (BankAlt if enabled, else keep on self)
-- ============================================================
local FOREVER_LOCKBOX_REQ_SKILL = {
    -- Standard Lockboxes (WoW: Forever 1.60.1)
    [4632]  = 1,   -- Ornate Bronze Lockbox
    [4633]  = 25,  -- Heavy Bronze Lockbox
    [4634]  = 70,  -- Iron Lockbox
    [4636]  = 125, -- Strong Iron Lockbox
    [4637]  = 175, -- Steel Lockbox
    [4638]  = 225, -- Reinforced Steel Lockbox
    [5758]  = 225, -- Mithril Lockbox
    [5759]  = 225, -- Thorium Lockbox
    [5760]  = 225, -- Eternium Lockbox
    -- Rogue Pickpocket Junkboxes (tradeable)
    [16882] = 1,   -- Battered Junkbox
    [16883] = 75,  -- Worn Junkbox
    [16884] = 175, -- Sturdy Junkbox
    [16885] = 250, -- Heavy Junkbox
    -- Locked Chests (tradeable)
    [6354]  = 1,   -- Small Locked Chest
    [6355]  = 70,  -- Sturdy Locked Chest
    [13875] = 175, -- Ironbound Locked Chest
    [13918] = 250, -- Reinforced Locked Chest
}

function MR:InspectLockboxItem(bag, slot, itemLink, itemID, itemName, isBound)
    if isBound then return nil end
    local idNum = tonumber(itemID)
    local cleanName = itemName or (itemLink and C.ExtractItemName and C.ExtractItemName(itemLink)) or ""
    local lowName = string.lower(tostring(cleanName))

    -- Fast pre-filter: only spend tooltip scan on known lockbox/junkbox IDs or container/box/chest names
    local knownReq = idNum and FOREVER_LOCKBOX_REQ_SKILL[idNum] or nil
    local nameHint = (string.find(lowName, "lockbox", 1, true) ~= nil)
        or (string.find(lowName, "junkbox", 1, true) ~= nil)
        or (string.find(lowName, "locked chest", 1, true) ~= nil)
        or (string.find(lowName, "strongbox", 1, true) ~= nil)
    if not knownReq and not nameHint then
        return nil
    end

    -- Scan live bag tooltip to strictly distinguish Locked vs already-Unlocked (same itemID!) and catch custom Forever lockboxes
    local tipLines = SafeReadBagTooltipLines(bag, slot)
    local tooltipLocked = false
    local tipReqSkill = nil
    if #tipLines > 0 then
        for _, line in ipairs(tipLines) do
            local parts = { line.left, line.right }
            for _, raw in ipairs(parts) do
                if type(raw) == "string" and raw ~= "" then
                    local clean = string.lower(C.Trim(StripColorCodes(raw)))
                    if clean == "unlocked" or string.find(clean, "unlocked", 1, true) then
                        -- Already unlocked lockbox/junkbox: NEVER mail out
                        return nil
                    end
                    if clean == "soulbound" or string.find(clean, "binds when picked up", 1, true) then
                        return nil
                    end
                    if clean == "locked" then
                        tooltipLocked = true
                    end
                    local reqNum = string.match(clean, "requires%s+lockpicking%s*%((%d+)%)")
                        or string.match(clean, "lockpicking%s*%((%d+)%)")
                    if reqNum then
                        tooltipLocked = true
                        local n = tonumber(reqNum)
                        if n and n > 0 then tipReqSkill = n end
                    end
                end
            end
        end
        if not tooltipLocked then
            return nil
        end
    else
        -- Tooltip API unavailable: rely strictly on verified IDs or lockbox/junkbox name match
        if not knownReq and not (string.find(lowName, "lockbox", 1, true) or string.find(lowName, "junkbox", 1, true)) then
            return nil
        end
    end

    return {
        itemID = idNum,
        name = cleanName,
        reqSkill = tipReqSkill or knownReq or 0,
    }
end

function MR:FindBestLockboxRecipient(lockboxInfo)
    if type(lockboxInfo) ~= "table" then
        return nil, "none", nil, 0
    end

    -- Priority A: Bank Alt Lockboxes override (explicit user opt-in on a same-faction BankAlt)
    if NS and NS.Roster and type(NS.Roster.GetEligibleBankAltLockboxTargets) == "function" then
        local bankTargets, isSelfBank = NS.Roster:GetEligibleBankAltLockboxTargets()
        if isSelfBank then
            return nil, "self_bankalt", "Lockboxes (Bank Alt)", 0
        elseif type(bankTargets) == "table" and #bankTargets > 0 then
            return bankTargets[1], "bankalt", "Lockboxes (Bank Alt)", 0
        end
    end

    -- Priority B (Default): Highest-level verified same-faction Rogue with Lockpicking skill
    local roster = (NS and type(NS.GetActiveRoster) == "function") and NS:GetActiveRoster() or {}
    local reqSkill = tonumber(lockboxInfo.reqSkill) or 0
    local candidates = {}
    local unscannedRogues = 0

    for exactName, info in pairs(roster) do
        if type(info) == "table" and info.verified and string.upper(tostring(info.class or "")) == "ROGUE" then
            local isSelf = C.IsCurrentPlayer(exactName)
            local isOwn = isSelf or (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic")
            local isExcluded = (not isSelf) and NS.Roster:IsExcludedFromMail(info)
            if isOwn and not isExcluded then
                local lpSkill = (NS.Roster and type(NS.Roster.GetCharacterLockpickingSkill) == "function")
                    and (tonumber(NS.Roster:GetCharacterLockpickingSkill(exactName)) or 0)
                    or (tonumber(info.lockpickingSkill) or 0)
                if lpSkill > 0 then
                    local lvl = tonumber(info.level) or 0
                    if isSelf and type(UnitLevel) == "function" then
                        local liveLvl = tonumber(UnitLevel("player")) or 0
                        if liveLvl > lvl then lvl = liveLvl end
                    end
                    table.insert(candidates, {
                        name = exactName,
                        isSelf = isSelf,
                        level = lvl,
                        lpSkill = lpSkill,
                        played = tonumber(info.playedTime) or 0,
                        meetsReq = (reqSkill <= 0) or (lpSkill >= reqSkill),
                    })
                else
                    unscannedRogues = unscannedRogues + 1
                end
            end
        end
    end

    if #candidates > 0 then
        table.sort(candidates, function(a, b)
            if a.meetsReq ~= b.meetsReq then return a.meetsReq end
            if a.level ~= b.level then return a.level > b.level end
            if a.lpSkill ~= b.lpSkill then return a.lpSkill > b.lpSkill end
            if a.played ~= b.played then return a.played > b.played end
            if a.isSelf ~= b.isSelf then return a.isSelf end
            return string.lower(a.name) < string.lower(b.name)
        end)
        local winner = candidates[1]
        if winner.isSelf then
            return nil, "self_rogue", "Lockboxes (Rogue Lockpicking)", 0
        end
        return winner.name, "rogue", "Lockboxes (Rogue Lockpicking)", 0
    end

    -- Priority C: No Bank Alt override and no Lockpicking Rogue found
    return nil, "none", nil, unscannedRogues
end

function MR:BuildShipmentPlan(forcedTarget)
    local maxBags = C.GetMaxBagIndex()
    local mode = (WOWEngineDB and WOWEngineDB.multiAltMode) or "roundrobin"
    local rrCursors = NS:GetRRCursors()
    local localOffset = {}
    local simBagState = {}
    local simQueuedRecipes = {}
    local simPoleState = {}
    local senderProtectedPoleSlot = MR:GetSenderProtectedPoleSlot()

    local byRecipient = {}
    local recipientOrder = {}

    local stats = {
        totalScanned = 0,
        skippedBound = 0,
        skippedMC = 0,
        skippedGrey = 0,
        skippedExcluded = 0,
        keptForSelf = 0,
        keptSelfBagNotes = {},
        unscannedRogueLockboxes = 0,
        customMatched = 0,
        missingCats = {},
        greyPrompts = {},
    }
    local queuedPromptKeys = {}

    local function queueGreyPrompt(overrideKey, itemID, cleanName, targetName, profName, skillRank, isTop3, recipeName, profitRank, forced)
        if not queuedPromptKeys[overrideKey] then
            queuedPromptKeys[overrideKey] = true
            table.insert(stats.greyPrompts, {
                overrideKey = overrideKey,
                itemID = itemID,
                itemName = cleanName,
                target = targetName,
                profName = profName,
                skillRank = skillRank,
                isTop3 = isTop3 and true or false,
                recipeName = recipeName,
                profitRank = profitRank,
                forcedTarget = forced,
            })
        end
    end

    local function filterGreyTargets(candidates, itemID, cleanName, cat, forced)
        local allowed = {}
        local hadGreySkip = false
        for _, targetName in ipairs(candidates) do
            local isGrey, profName, skillRank = MR:IsReagentGreyForTarget(itemID, cleanName, cat, targetName)
            if not isGrey then
                table.insert(allowed, targetName)
            else
                local oKey = MakeGreyOverrideKey(itemID, cleanName, targetName)
                local decision = MR.greyOverrides[oKey]
                if decision == "send" then
                    table.insert(allowed, targetName)
                elseif decision == "skip" then
                    hadGreySkip = true
                else
                    hadGreySkip = true
                    local isTop3, recipeName, profitRank = C.GetMastercraftTopProfitReagentInfo(itemID, targetName)
                    if isTop3 or forced then
                        queueGreyPrompt(oKey, itemID, cleanName, targetName, profName, skillRank, isTop3, recipeName, profitRank, forced)
                    end
                end
            end
        end
        return allowed, hadGreySkip
    end

    for bag = 0, maxBags do
        local numSlots = C.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            local _, _, isLocked, bagQuality, link, itemID, isBound = C.GetContainerItemDetails(bag, slot)
            if not link then
                link = C.GetContainerItemLink(bag, slot)
            end
            if link then
                stats.totalScanned = stats.totalScanned + 1
                itemID = itemID or C.ExtractItemID(link)
                local hardProtected = MR:IsHardProtected(itemID, link, bag, slot, isLocked, isBound)
                if hardProtected then
                    stats.skippedBound = stats.skippedBound + 1
                else
                    local dest = nil
                    local cat, itemName = MR:ResolveCategoryForItem(link, itemID, bagQuality, bag, slot)
                    local cleanName = itemName or C.ExtractItemName(link)
                    local routeLabel = cat
                    local sortPriority = 6

                    -- FU-047: Per-character Custom Exclusions always keep matching items on this character
                    local playerName = C.GetPlayerName()
                    local isCharExcluded = NS.Roster and type(NS.Roster.IsItemExcludedForChar) == "function"
                        and NS.Roster:IsItemExcludedForChar(playerName, cleanName, itemID)

                    if isCharExcluded then
                        stats.skippedExcluded = (stats.skippedExcluded or 0) + 1
                        stats.keptForSelf = stats.keptForSelf + 1
                    elseif cat == "__SKIP_EQUIPPABLE_BOE__" then
                        -- User disabled "Include Equippable Disenchantable BoEs in Mailer": keep equippable BoE in bags
                        stats.keptForSelf = stats.keptForSelf + 1
                    elseif forcedTarget then
                        local addonHeld = MR:IsAddonHoldProtected(itemID, link)
                        if addonHeld then
                            stats.skippedMC = stats.skippedMC + 1
                        else
                            local allowedForced, hadGrey = filterGreyTargets({ forcedTarget }, itemID, cleanName, cat, forcedTarget)
                            if #allowedForced > 0 then
                                dest = allowedForced[1]
                                routeLabel = cat or "Direct"
                            elseif hadGrey then
                                stats.skippedGrey = stats.skippedGrey + 1
                            end
                        end
                    else
                        -- Priority 1: User's explicit Custom Additions (runs BEFORE Mastercraft/Auctionator holds!)
                        local customEligible, customSelf = NS.Roster:FindCustomTargetsForItem(cleanName, itemID)
                        if #customEligible > 0 or customSelf then
                            routeLabel = "Custom"
                            sortPriority = 5
                            stats.customMatched = stats.customMatched + 1
                            if #customEligible == 0 and customSelf then
                                stats.keptForSelf = stats.keptForSelf + 1
                            elseif #customEligible == 1 or mode == "priority" then
                                dest = customEligible[1]
                            else
                                local baseIdx = tonumber(rrCursors["Custom"]) or 1
                                local off = localOffset["Custom"] or 0
                                local pickIdx = ((baseIdx - 1 + off) % #customEligible) + 1
                                dest = customEligible[pickIdx]
                                localOffset["Custom"] = off + 1
                            end
                        else
                            -- Priority 1.15: FU-049 Comprehension Scroll Routing (chosen Mage or BankAlt)
                            local compInfo = MR:InspectComprehensionScroll(bag, slot, link, itemID, cleanName)
                            if compInfo then
                                local addonHeld = MR:IsAddonHoldProtected(itemID, link)
                                if addonHeld then
                                    stats.skippedMC = stats.skippedMC + 1
                                else
                                    local compDest, compSelf, compLabel = NS.Roster:ResolveComprehensionTarget(cleanName, itemID, compInfo.reqSkill)
                                    routeLabel = compLabel or "Comprehension"
                                    sortPriority = 4
                                    if compSelf then
                                        stats.keptForSelf = stats.keptForSelf + 1
                                    elseif compDest then
                                        dest = compDest
                                    end
                                end
                            else
                            -- Priority 1.2: FU-050 Per-Character BoE Reputation Generator Routing
                            local repInfo = MR:InspectBoERepItem(bag, slot, link, itemID, cleanName, cat, playerName)
                            if repInfo then
                                local addonHeld = MR:IsAddonHoldProtected(itemID, link)
                                if addonHeld then
                                    stats.skippedMC = stats.skippedMC + 1
                                else
                                    local repDest, repSelf, repLabel = NS.Roster:ResolveRepBoETarget(playerName, repInfo.faction)
                                    routeLabel = repLabel or ("Rep(" .. tostring(repInfo.shortTag or "BoE") .. ")")
                                    sortPriority = 4
                                    if repSelf then
                                        stats.keptForSelf = stats.keptForSelf + 1
                                    elseif repDest then
                                        dest = repDest
                                    end
                                end
                            else
                            -- Priority 1.25: Recipe / Pattern / Schematic / Formula / Plan / Manual / Design Sorting
                            -- Evaluates all rarities (including Rare/Epic) & "Learn Later" skill thresholds.
                            -- Note: Recipes are not crafting reagents, so Mastercraft's reagent queue must never block them!
                            local recipeInfo = (cat == "Recipe") and MR:InspectRecipeItem(bag, slot, link, itemID, bagQuality) or nil
                            if recipeInfo then
                                local auctionHeld = (WOWEngineDB and WOWEngineDB.protectAuctionatorPosted
                                    and C and type(C.IsAuctionatorItemProtected) == "function"
                                    and C.IsAuctionatorItemProtected(itemID, link)) and true or false
                                if auctionHeld then
                                    stats.skippedMC = stats.skippedMC + 1
                                else
                                    local recDest, recStatus, recLabel, recPrio = MR:FindBestRecipeRecipient(recipeInfo, simQueuedRecipes)
                                    routeLabel = recLabel or "Recipe"
                                    sortPriority = recPrio or 2
                                    if recStatus == "self_learnable" or recStatus == "self_upcoming" or recStatus == "self_future" then
                                        stats.keptForSelf = stats.keptForSelf + 1
                                    elseif recDest then
                                        dest = recDest
                                    end
                                end
                            else
                            -- Priority 1.35: FU-061 Tradeable Fishing Pole Upgrade/Extra Routing
                            -- Strictly blocks BoP/bound poles and NEVER routes away the sender's own best pole.
                            local poleInfo = (cat == "FishingPole") and MR:InspectFishingPoleItem(bag, slot, link, itemID, isBound, nil) or nil
                            if poleInfo then
                                local slotKey = tostring(bag) .. ":" .. tostring(slot)
                                if poleInfo.isBoP or poleInfo.isBound or not poleInfo.tradeable then
                                    stats.skippedBound = stats.skippedBound + 1
                                elseif senderProtectedPoleSlot and slotKey == senderProtectedPoleSlot then
                                    stats.keptForSelf = stats.keptForSelf + 1
                                else
                                    local addonHeld = MR:IsAddonHoldProtected(itemID, link)
                                    if addonHeld then
                                        stats.skippedMC = stats.skippedMC + 1
                                    else
                                        local poleDest, poleLabel = MR:FindBestFishingPoleRecipient(poleInfo, simPoleState)
                                        if poleDest then
                                            dest = poleDest
                                            routeLabel = poleLabel or "FishingPole"
                                            sortPriority = 4
                                        else
                                            stats.keptForSelf = stats.keptForSelf + 1
                                        end
                                    end
                                end
                            else
                            -- Priority 1.4: FU-086 Locked Lockbox & Junkbox Routing
                            -- Priority A: BankAlt with Lockboxes override | Priority B: Highest-level Lockpicking Rogue | Priority C: Clean fallback
                            local lockboxInfo = MR:InspectLockboxItem(bag, slot, link, itemID, cleanName, isBound)
                            if lockboxInfo then
                                local addonHeld = MR:IsAddonHoldProtected(itemID, link)
                                if addonHeld then
                                    stats.skippedMC = stats.skippedMC + 1
                                else
                                    local lbDest, lbStatus, lbLabel, unscannedRogues = MR:FindBestLockboxRecipient(lockboxInfo)
                                    sortPriority = 4
                                    if lbStatus == "self_bankalt" or lbStatus == "self_rogue" then
                                        routeLabel = lbLabel or "Lockboxes"
                                        stats.keptForSelf = stats.keptForSelf + 1
                                    elseif lbDest then
                                        dest = lbDest
                                        routeLabel = lbLabel or "Lockboxes"
                                    else
                                        if (tonumber(unscannedRogues) or 0) > 0 then
                                            stats.unscannedRogueLockboxes = (stats.unscannedRogueLockboxes or 0) + 1
                                        end
                                        -- Priority C clean fallback: BankAlt if enabled, else keep on self
                                        if IsBankAltEnabled() and NS and NS.Roster and type(NS.Roster.GetEligibleTargetsForCategory) == "function" then
                                            local bankEligible, isSelfBank = NS.Roster:GetEligibleTargetsForCategory("BankAlt")
                                            if type(bankEligible) == "table" and #bankEligible > 0 then
                                                dest = bankEligible[1]
                                                routeLabel = "Lockboxes (Bank Alt)"
                                            elseif isSelfBank then
                                                stats.keptForSelf = stats.keptForSelf + 1
                                            end
                                        else
                                            stats.keptForSelf = stats.keptForSelf + 1
                                        end
                                    end
                                end
                            else
                            -- Priority 1.5: Bag / Container Routing (runs BEFORE standard trade-good categories;
                            -- handles non-soulbound Standard, Reagent, Quiver/Ammo, Soul & Profession Specialty bags)
                            local bagInfo = (not isBound) and NS.BagRouter and NS.BagRouter:InspectBagItem(link, itemID, bag, slot) or nil
                            if (not isBound) and (cat == "Bags" or bagInfo) then
                                routeLabel = "Bags"
                                sortPriority = 5
                                local addonHeld = MR:IsAddonHoldProtected(itemID, link)
                                if addonHeld then
                                    stats.skippedMC = stats.skippedMC + 1
                                else
                                    local bagDest, bagMeta = bagInfo and NS.BagRouter:FindBestRecipientForBag(bagInfo, simBagState) or nil
                                    if bagMeta and bagMeta.isSelf then
                                        -- Option B self-upgrade guard: logged-in sender outranks eligible alts and needs this Inventory/Bank bag upgrade
                                        stats.keptForSelf = stats.keptForSelf + 1
                                        if bagMeta.targetLabel then
                                            table.insert(stats.keptSelfBagNotes, tostring(cleanName or "Bag") .. " (" .. bagMeta.targetLabel .. ")")
                                        end
                                    elseif bagDest then
                                        dest = bagDest
                                        if bagMeta and bagMeta.targetLabel then
                                            routeLabel = "Bags (" .. bagMeta.targetLabel .. ")"
                                        end
                                    else
                                        local bagEligible, bagSelf = NS.Roster:GetEligibleTargetsForCategory("Bags")
                                        if #bagEligible == 0 and not bagSelf and IsBankAltEnabled() then
                                            bagEligible, bagSelf = NS.Roster:GetEligibleTargetsForCategory("BankAlt")
                                        end
                                        if #bagEligible == 0 then
                                            if bagSelf then
                                                stats.keptForSelf = stats.keptForSelf + 1
                                            end
                                        elseif #bagEligible == 1 or mode == "priority" then
                                            dest = bagEligible[1]
                                        else
                                            local baseIdx = tonumber(rrCursors["Bags"]) or 1
                                            local off = localOffset["Bags"] or 0
                                            local pickIdx = ((baseIdx - 1 + off) % #bagEligible) + 1
                                            dest = bagEligible[pickIdx]
                                            localOffset["Bags"] = off + 1
                                        end
                                    end
                                end
                            else
                            -- Priority 2: Skill-Tier & Progressive Profession Material Cascade (FU-059 & FU-060)
                            -- (Honors exclusions, additions, favorited recipes, and yellow/orange skill-up status;
                            --  progressively cascades to next alt in line -> Bank Alt -> keep on character!)
                            local addonHeld = MR:IsAddonHoldProtected(itemID, link)
                            if addonHeld then
                                stats.skippedMC = stats.skippedMC + 1
                            elseif cat then
                                local isProfMatCat = (CATEGORY_CRAFT_PROFS[cat] ~= nil)
                                local eligible, isSelfAssigned, topNeedTier, smartRouteOverride, isBankCascade
                                if isProfMatCat then
                                    eligible, isSelfAssigned, topNeedTier, smartRouteOverride, isBankCascade = MR:ResolveNextInLineMaterialTargets(itemID, cleanName, cat)
                                    sortPriority = (topNeedTier == 1) and 4 or ((topNeedTier == 2) and 5 or 6)
                                else
                                    eligible, isSelfAssigned = NS.Roster:GetEligibleTargetsForCategory(cat)
                                    sortPriority = 6
                                end

                                -- Filter out characters whose recipes for this reagent have no yellow/orange left
                                -- (skipped for BankAlt cascade targets so surplus passed mats reach the Bank Alt cleanly!)
                                local hadGreySkip = false
                                if #eligible > 0 and isProfMatCat and not isBankCascade then
                                    eligible, hadGreySkip = filterGreyTargets(eligible, itemID, cleanName, cat, nil)
                                    -- If every remaining alt in this tier was filtered as grey/green (non-favorite),
                                    -- cascade to designated Bank Alt (or keep on character if no Bank Alt is allocated)!
                                    if #eligible == 0 and hadGreySkip then
                                        if IsBankAltEnabled() and NS and NS.Roster and type(NS.Roster.GetEligibleTargetsForCategory) == "function" then
                                            local bankEligible, isSelfBank = NS.Roster:GetEligibleTargetsForCategory("BankAlt")
                                            if type(bankEligible) == "table" and #bankEligible > 0 then
                                                eligible = { bankEligible[1] }
                                                smartRouteOverride = tostring(cat) .. "->Bank"
                                                isBankCascade = true
                                                hadGreySkip = false
                                            elseif isSelfBank then
                                                isSelfAssigned = true
                                                hadGreySkip = false
                                            end
                                        else
                                            isSelfAssigned = true
                                            hadGreySkip = false
                                        end
                                    end
                                end

                                if #eligible == 0 then
                                    if hadGreySkip then
                                        stats.skippedGrey = stats.skippedGrey + 1
                                    elseif isSelfAssigned then
                                        stats.keptForSelf = stats.keptForSelf + 1
                                    else
                                        stats.missingCats[cat] = true
                                    end
                                elseif #eligible == 1 or mode == "priority" or (isProfMatCat and (topNeedTier == 1 or topNeedTier == 2 or isBankCascade)) then
                                    -- Next-in-line skill-aware / cascade routing picks the highest-priority character needing this tier
                                    dest = eligible[1]
                                    if smartRouteOverride then
                                        routeLabel = smartRouteOverride
                                    end
                                else
                                    local rrKey = smartRouteOverride or cat
                                    local baseIdx = tonumber(rrCursors[rrKey]) or 1
                                    local off = localOffset[rrKey] or 0
                                    local pickIdx = ((baseIdx - 1 + off) % #eligible) + 1
                                    dest = eligible[pickIdx]
                                    localOffset[rrKey] = off + 1
                                    if smartRouteOverride then
                                        routeLabel = smartRouteOverride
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
                    end

                    -- Final absolute self-mail guard
                    if dest and not C.IsCurrentPlayer(dest) then
                        local rKey = C.CanonicalCharKey(dest)
                        if rKey then
                            if not byRecipient[rKey] then
                                byRecipient[rKey] = {
                                    name = dest,
                                    items = {},
                                    catCounts = {},
                                    rrCats = {},
                                }
                                table.insert(recipientOrder, rKey)
                            end
                            local bucket = byRecipient[rKey]
                            table.insert(bucket.items, {
                                bag = bag,
                                slot = slot,
                                cat = routeLabel or "Item",
                                name = cleanName,
                                sortPriority = sortPriority or 6,
                            })
                            bucket.catCounts[routeLabel or "Item"] = (bucket.catCounts[routeLabel or "Item"] or 0) + 1
                            if mode == "roundrobin" and routeLabel and routeLabel ~= "Direct" then
                                bucket.rrCats[routeLabel] = true
                            end
                        end
                    elseif dest and C.IsCurrentPlayer(dest) then
                        stats.keptForSelf = stats.keptForSelf + 1
                    end
                end
            end
        end
    end

    -- Sort items inside each recipient's shipment so Learnable Now & Upcoming recipes
    -- and In-Bracket profession materials always stage first (up to 12 mail slots per click)
    for _, bucket in pairs(byRecipient) do
        if type(bucket.items) == "table" and #bucket.items > 1 then
            table.sort(bucket.items, function(a, b)
                local pa = tonumber(a.sortPriority) or 6
                local pb = tonumber(b.sortPriority) or 6
                if pa ~= pb then return pa < pb end
                local na = string.lower(tostring(a.name or ""))
                local nb = string.lower(tostring(b.name or ""))
                if na ~= nb then return na < nb end
                if a.bag ~= b.bag then return (a.bag or 0) < (b.bag or 0) end
                return (a.slot or 0) < (b.slot or 0)
            end)
        end
    end

    table.sort(recipientOrder, function(a, b)
        return string.lower(byRecipient[a].name) < string.lower(byRecipient[b].name)
    end)

    return byRecipient, recipientOrder, stats
end

-- Diagnostic helper: shows exactly which bag items match each Custom Addition rule
function MR:DiagnoseCustomMatches()
    local custom = NS:GetCustomRules()
    NS:Print("=== Custom Additions Bag Match Test (Bags 0.." .. tostring(C.GetMaxBagIndex()) .. ") ===")
    if #custom == 0 then
        NS:Print("  No custom additions configured yet. Click an item in your bags inside Custom Additions and click + Add.")
        return
    end

    local maxBags = C.GetMaxBagIndex()
    for idx, entry in ipairs(custom) do
        local kw = C.ExtractItemName(entry.keyword) or "?"
        local target = entry.target or "?"
        local isSelf = C.IsCurrentPlayer(target)
        local hits = 0
        local blockedReason = nil

        for bag = 0, maxBags do
            local numSlots = C.GetContainerNumSlots(bag)
            for slot = 1, numSlots do
                local _, _, isLocked, _, link, itemID, isBound = C.GetContainerItemDetails(bag, slot)
                if not link then link = C.GetContainerItemLink(bag, slot) end
                if link then
                    itemID = itemID or C.ExtractItemID(link)
                    local cleanName = C.ExtractItemName(link)
                    local matched = false
                    if itemID and entry.itemID and tonumber(entry.itemID) == tonumber(itemID) then
                        matched = true
                    elseif cleanName and string.find(string.lower(cleanName), string.lower(kw), 1, true) then
                        matched = true
                    end
                    if matched then
                        local hardProt, reason = MR:IsHardProtected(itemID, link, bag, slot, isLocked, isBound)
                        if hardProt then
                            blockedReason = reason
                        else
                            hits = hits + 1
                        end
                    end
                end
            end
        end

        if isSelf then
            NS:Print(string.format("  #%d '|cffffd100%s|r' -> |cff00aeff%s (You)|r: %d in bags (kept on self — switch to another alt to mail here)", idx, kw, target, hits))
        elseif hits > 0 then
            NS:Print(string.format("  #%d '|cffffd100%s|r' -> |cff00ff00%s|r: |cff00ff00READY (%d stack(s) in bags)|r", idx, kw, target, hits))
        elseif blockedReason then
            NS:Print(string.format("  #%d '|cffffd100%s|r' -> |cffff9900%s|r: found in bags but blocked (%s)", idx, kw, target, blockedReason))
        else
            NS:Print(string.format("  #%d '|cffffd100%s|r' -> |cffaaaaaa%s|r: 0 matching items currently in bags 0..%d", idx, kw, target, maxBags))
        end
    end
end

-- FU-047 Diagnostic helper: shows which current bag items are protected by per-character Custom Exclusions
function MR:DiagnoseCustomExclusions(charName)
    local targetChar = charName or C.GetPlayerName()
    local excl = NS.Roster and NS.Roster.GetCustomExclusionsForChar and NS.Roster:GetCustomExclusionsForChar(targetChar) or {}
    local maxBags = C.GetMaxBagIndex()
    NS:Print(string.format("=== Custom Exclusions Bag Test for %s (Bags 0..%d) ===", tostring(targetChar or "Current"), maxBags))
    if #excl == 0 then
        NS:Print("  No custom exclusions configured for this character yet.")
        return
    end
    for idx, entry in ipairs(excl) do
        local kw = C.ExtractItemName(entry.keyword) or tostring(entry.keyword or "?")
        local hits = 0
        for bag = 0, maxBags do
            local numSlots = C.GetContainerNumSlots(bag)
            for slot = 1, numSlots do
                local _, _, _, _, link, itemID = C.GetContainerItemDetails(bag, slot)
                if not link then link = C.GetContainerItemLink(bag, slot) end
                if link then
                    itemID = itemID or C.ExtractItemID(link)
                    local cleanName = C.ExtractItemName(link)
                    if (itemID and entry.itemID and tonumber(entry.itemID) == tonumber(itemID))
                        or (cleanName and string.find(string.lower(cleanName), string.lower(kw), 1, true)) then
                        hits = hits + 1
                    end
                end
            end
        end
        if hits > 0 then
            NS:Print(string.format("  #%d '|cffffd100%s|r': |cff00ff00PROTECTED (%d stack(s) kept on %s)|r", idx, kw, hits, tostring(targetChar or "char")))
        else
            NS:Print(string.format("  #%d '|cffffd100%s|r': |cffaaaaaa0 matching stacks currently in bags 0..%d|r", idx, kw, maxBags))
        end
    end
end

-- 1-click staging for ONLY AH / Disenchantable BoEs to your opted-in Enchanter (or BankAlt fallback)
function MR:StageBoEsOnly()
    if SafeIsFrameShown(MailFrame) then
        MR.isMailboxOpen = true
    end
    if not MR.isMailboxOpen then
        NS:Print("|cffff4444Open a mailbox first before staging AH / Disenchantable BoEs.|r")
        return 0
    end
    if MR.isSending then
        NS:Print("|cffffd100Waiting for MAIL_SEND_SUCCESS before staging next batch...|r")
        return 0
    end

    NS.Roster:ScanAll(true)
    local eligible, isSelf = NS.Roster:GetEligibleTargetsForCategory("DisenchantBoE")
    local catUsed = "DisenchantBoE"
    if #eligible == 0 and not isSelf and IsBankAltEnabled() then
        eligible, isSelf = NS.Roster:GetEligibleTargetsForCategory("BankAlt")
        catUsed = "BankAlt"
    end

    if #eligible == 0 then
        if isSelf then
            NS:Print("You are currently logged into the designated AH / Disenchantable BoE recipient (self-mail blocked).")
        else
            NS:Print("|cffff9900No Enchanter or BankAlt assigned for BoEs.|r Open |cffffd100/he setup|r -> Step 4 and check 'Enchanter: Send all AH / Disenchantable BoEs here'.")
        end
        return 0
    end

    local targetRecipient = eligible[1]
    if C.IsCurrentPlayer(targetRecipient) then
        NS:Print("|cffff4444Blocked:|r Refused self-mail to " .. tostring(targetRecipient) .. ".")
        return 0
    end

    if SendMailFrame and not SendMailFrame:IsShown() then
        if MailFrameTab_OnClick and MailFrameTab2 then
            pcall(MailFrameTab_OnClick, MailFrameTab2, 2)
        elseif MailFrameTab2 then
            pcall(function() MailFrameTab2:Click() end)
        end
    end

    ClearAllStagedMail()

    local maxBags = C.GetMaxBagIndex()
    local maxAttach = ATTACHMENTS_MAX_SEND or 12
    local staged = 0

    for bag = 0, maxBags do
        local numSlots = C.GetContainerNumSlots(bag)
        for slot = 1, numSlots do
            if staged >= maxAttach then break end
            local _, _, isLocked, bagQuality, link, itemID, isBound = C.GetContainerItemDetails(bag, slot)
            if not link then link = C.GetContainerItemLink(bag, slot) end
            if link then
                itemID = itemID or C.ExtractItemID(link)
                local hardProt = MR:IsHardProtected(itemID, link, bag, slot, isLocked, isBound)
                local addonHeld = MR:IsAddonHoldProtected(itemID, link, bag, slot)
                local cleanName = C.ExtractItemName(link)
                local isCharExcluded = NS.Roster and type(NS.Roster.IsItemExcludedForChar) == "function"
                    and NS.Roster:IsItemExcludedForChar(C.GetPlayerName(), cleanName, itemID)
                if not hardProt and not addonHeld and not isCharExcluded then
                    local cat = MR:ResolveCategoryForItem(link, itemID, bagQuality, bag, slot)
                    if cat == "DisenchantBoE" or cat == "BankAlt" then
                        local emptySlot = FindFirstEmptyMailSlot(maxAttach)
                        if not emptySlot then break end
                        if SafeAttachBagSlotToMail(bag, slot, emptySlot) then
                            staged = staged + 1
                        end
                    end
                end
            end
        end
        if staged >= maxAttach then break end
    end

    if staged > 0 then
        MR.currentRecipient = targetRecipient
        MR.stagedCount = staged
        if SendMailNameEditBox then
            SendMailNameEditBox:SetText(targetRecipient)
            if SendMailNameEditBox.SetCursorPosition then
                pcall(SendMailNameEditBox.SetCursorPosition, SendMailNameEditBox, 0)
            end
        end
        if SendMailSubjectEditBox then
            SendMailSubjectEditBox:SetText("WOWEngine: AH/DE BoEs (" .. staged .. ")")
        end
        if SendMailFrame_CanSend then
            pcall(SendMailFrame_CanSend)
        end
        if SendMailNameEditBox and SendMailNameEditBox.SetCursorPosition then
            pcall(SendMailNameEditBox.SetCursorPosition, SendMailNameEditBox, 0)
        end
        NS:Print(string.format("Staged |cff00ff00%d|r AH / Disenchantable BoE(s) [%s] for |cffffd100%s|r. Click |cff00aeffSend|r.", staged, catUsed, targetRecipient))
    else
        NS:Print("No tradeable AH / Disenchantable BoEs found in bags 0.." .. tostring(maxBags) .. ".")
    end
    MR:SafeReleaseCursor(true)
    MR:SuppressMastercraftIfEnabled(true)

    return staged
end

function MR:CycleTarget(delta)
    MR.selectedAltCursor = (MR.selectedAltCursor or 1) + (delta or 1)
    return MR:StageNextBatch(nil)
end

function MR:CyclePrevTarget()
    return MR:CycleTarget(-1)
end

function MR:CycleNextTarget()
    return MR:CycleTarget(1)
end

function MR:StageNextBatch(explicitRecipient)
    if SafeIsFrameShown(MailFrame) then
        MR.isMailboxOpen = true
    end

    if not MR.isMailboxOpen then
        NS:Print("|cffff4444Open a mailbox first before staging a shipment.|r")
        return 0
    end
    if MR.isSending then
        NS:Print("|cffffd100Waiting for MAIL_SEND_SUCCESS before staging next batch...|r")
        return 0
    end

    NS.Roster:ScanAll(true)

    local playerName = C.GetPlayerName() or "Current Character"
    local forcedTarget = nil

    if explicitRecipient and C.Trim(explicitRecipient) ~= "" then
        local raw = C.Trim(explicitRecipient)
        local bypass = false
        if string.sub(raw, 1, 1) == "!" then
            bypass = true
            raw = C.Trim(string.sub(raw, 2))
        end

        if C.IsCurrentPlayer(raw) then
            NS:Print("|cffff4444Blocked:|r A character cannot mail items to themselves (" .. playerName .. ").")
            return 0
        end

        local verifiedExact = NS.Roster:FindVerifiedName(raw)
        if verifiedExact then
            forcedTarget = verifiedExact
        elseif bypass then
            forcedTarget = C.NormalizeRecipient(raw)
            NS:Print("|cffff9900Unverified override:|r forcing recipient '" .. tostring(forcedTarget) .. "'.")
        else
            NS:Print("|cffff4444Blocked send:|r '" .. raw .. "' was not found in your verified characters.")
            NS:Print("Open |cffffd100/he setup|r to scan Altoholic/Guild/Friends and verify exact alt names.")
            return 0
        end

        if C.IsCurrentPlayer(forcedTarget) then
            NS:Print("|cffff4444Blocked:|r A character cannot mail items to themselves (" .. playerName .. ").")
            return 0
        end
    end

    -- Switch cleanly to Send Mail tab (Tab 2)
    if SendMailFrame and not SendMailFrame:IsShown() then
        if MailFrameTab_OnClick and MailFrameTab2 then
            pcall(MailFrameTab_OnClick, MailFrameTab2, 2)
        elseif MailFrameTab2 then
            pcall(function() MailFrameTab2:Click() end)
        end
    end

    -- Synchronously clear and unlock any previously staged attachments BEFORE scanning bags
    ClearAllStagedMail()

    local byRecipient, recipientOrder, stats = MR:BuildShipmentPlan(forcedTarget)

    -- Queue any pending grey-recipe Mastercraft Top-3 profit override popups (visual prompt only; no automated SendMail)
    if stats.greyPrompts and #stats.greyPrompts > 0 then
        MR.greyPromptQueue = {}
        for _, gp in ipairs(stats.greyPrompts) do
            table.insert(MR.greyPromptQueue, gp)
        end
        if not (MR.greyPromptFrame and MR.greyPromptFrame:IsShown()) then
            MR:ShowNextGreyOverridePopup()
        end
    end

    if #recipientOrder == 0 then
        MR.currentRecipient = nil
        MR.stagedCount = 0
        MR.pendingRRAdvances = {}

        local missingList = {}
        for k in pairs(stats.missingCats) do table.insert(missingList, k) end
        table.sort(missingList)

        if stats.greyPrompts and #stats.greyPrompts > 0 then
            NS:Print("|cffffd100Grey-recipe reagent override dialog opened.|r Choose |cff00ff00Override & Send|r or |cffaaaaaaSkip|r.")
        elseif stats.skippedGrey and stats.skippedGrey > 0 then
            NS:Print(string.format("Skipped |cffffd100%d|r grey-recipe reagent(s) with no skill-up value.", stats.skippedGrey))
        elseif #missingList > 0 then
            NS:Print("|cffff9900No recipient alt assigned for:|r " .. table.concat(missingList, ", ") .. ". Open |cffffd100/he setup|r -> Step 4 to assign alts.")
        elseif stats.keptForSelf > 0 then
            local selfBagDetail = (stats.keptSelfBagNotes and #stats.keptSelfBagNotes > 0)
                and (" — self bag upgrade(s): " .. table.concat(stats.keptSelfBagNotes, ", "))
                or ""
            NS:Print(string.format("Nothing to mail out: kept |cff00aeff%d|r item(s) belonging to |cffffd100%s|r%s.", stats.keptForSelf, playerName, selfBagDetail))
        else
            NS:Print(string.format(
                "Scanned %d bag items across bags 0..%d (0 staged: %d soulbound/protected, %d held by Mastercraft). Run |cffffd100/he testcustom|r to inspect custom rules.",
                stats.totalScanned, C.GetMaxBagIndex(), stats.skippedBound, stats.skippedMC
            ))
        end
        MR:SuppressMastercraftIfEnabled(true)
        return 0
    end

    if MR.selectedAltCursor > #recipientOrder then
        MR.selectedAltCursor = 1
    elseif MR.selectedAltCursor < 1 then
        MR.selectedAltCursor = #recipientOrder
    end
    local pickedKey = recipientOrder[MR.selectedAltCursor]
    local bucket = byRecipient[pickedKey]
    local targetRecipient = bucket.name

    if C.IsCurrentPlayer(targetRecipient) then
        NS:Print("|cffff4444Blocked:|r Refused self-mail to " .. playerName .. ".")
        return 0
    end

    local maxAttach = ATTACHMENTS_MAX_SEND or 12
    local staged = 0
    local stagedByCat = {}
    for _, entry in ipairs(bucket.items) do
        if staged >= maxAttach then break end
        local emptySlot = FindFirstEmptyMailSlot(maxAttach)
        if not emptySlot then break end

        if SafeAttachBagSlotToMail(entry.bag, entry.slot, emptySlot) then
            staged = staged + 1
            stagedByCat[entry.cat] = (stagedByCat[entry.cat] or 0) + 1
        end
    end

    if staged > 0 then
        MR.currentRecipient = targetRecipient
        MR.stagedCount = staged
        MR.pendingRRAdvances = bucket.rrCats or {}

        local breakdown = {}
        local catNames = {}
        for cName, cnt in pairs(stagedByCat) do
            table.insert(breakdown, cName .. ": " .. cnt)
            table.insert(catNames, cName)
        end
        table.sort(breakdown)
        table.sort(catNames)

        if SendMailNameEditBox then
            SendMailNameEditBox:SetText(targetRecipient)
            if SendMailNameEditBox.SetCursorPosition then
                pcall(SendMailNameEditBox.SetCursorPosition, SendMailNameEditBox, 0)
            end
        end
        if SendMailSubjectEditBox then
            SendMailSubjectEditBox:SetText("WOWEngine: " .. table.concat(catNames, "+") .. " (" .. staged .. ")")
        end
        if SendMailFrame_CanSend then
            pcall(SendMailFrame_CanSend)
        end
        if SendMailNameEditBox and SendMailNameEditBox.SetCursorPosition then
            pcall(SendMailNameEditBox.SetCursorPosition, SendMailNameEditBox, 0)
        end

        local extraNotes = {}
        if stats.keptForSelf > 0 then
            local selfNote = stats.keptForSelf .. " kept for self"
            if stats.keptSelfBagNotes and #stats.keptSelfBagNotes > 0 then
                selfNote = selfNote .. " (" .. table.concat(stats.keptSelfBagNotes, ", ") .. ")"
            end
            table.insert(extraNotes, selfNote)
        end
        if stats.skippedMC > 0 then
            table.insert(extraNotes, stats.skippedMC .. " held for Mastercraft")
        end
        if (stats.unscannedRogueLockboxes or 0) > 0 then
            table.insert(extraNotes, "tip: log into Rogue once to scan Lockpicking skill")
        end
        if #recipientOrder > 1 then
            local others = {}
            for idx, rk in ipairs(recipientOrder) do
                if idx ~= MR.selectedAltCursor then
                    table.insert(others, byRecipient[rk].name .. " (" .. #byRecipient[rk].items .. ")")
                end
            end
            table.insert(extraNotes, "waiting: " .. table.concat(others, ", "))
        end
        local noteStr = (#extraNotes > 0) and (" [" .. table.concat(extraNotes, " | ") .. "]") or ""

        NS:Print(string.format(
            "Staged |cff00ff00%d|r items (%s) for verified alt |cffffd100%s|r (%d/%d)%s. Click |cff00aeffSend|r.",
            staged, table.concat(breakdown, ", "), targetRecipient, MR.selectedAltCursor, #recipientOrder, noteStr
        ))
    else
        MR.currentRecipient = nil
        MR.stagedCount = 0
        MR.pendingRRAdvances = {}
        NS:Print("|cffff9900Could not attach items to mail slots.|r Make sure items are unlocked and tradeable.")
    end

    MR:SafeReleaseCursor(true)
    MR:SuppressMastercraftIfEnabled(true)

    return staged
end

mailFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "PLAYER_ENTERING_WORLD" then
        MR:EnsureMailFrameCloseHooks()
    elseif event == "MAIL_SHOW" then
        MR:EnsureMailFrameCloseHooks()
        MR.isMailboxOpen = true
        MR.isSending = false
        MR._mailSessionTouched = false
        MR.selectedAltCursor = 1
        MR:SetMastercraftManualOverride(false)
        if MR._pendingCursorCleanup then
            MR:SafeReleaseCursor(false, false)
        end
        pcall(MR.ScanCurrentPlayerFishingPoles, MR)
    elseif event == "MAIL_CLOSED" then
        MR:ReleaseAllMailLocks("MAIL_CLOSED", { closeMailbox = true, markClosed = true, forceCursorClear = true })
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        local mailType = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo
        if (mailType and arg1 == mailType) or (MR.isMailboxOpen and not SafeIsFrameShown(MailFrame)) then
            MR:ReleaseAllMailLocks("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", { closeMailbox = true, markClosed = true, forceCursorClear = true })
        end
    elseif event == "PLAYER_LOGOUT" then
        MR:ReleaseAllMailLocks("PLAYER_LOGOUT", { closeMailbox = true, markClosed = true })
    elseif event == "MAIL_SEND_SUCCESS" then
        MR.isSending = false
        if MR.pendingRRAdvances then
            local rrCursors = NS:GetRRCursors()
            for catKey in pairs(MR.pendingRRAdvances) do
                rrCursors[catKey] = (tonumber(rrCursors[catKey]) or 1) + 1
            end
            MR.pendingRRAdvances = {}
        end
        MR:SafeReleaseCursor(true, false)
        NS:Print("|cff00ff00Batch delivered|r to " .. (MR.currentRecipient or "recipient") .. ". Click Stage Shipment for the next batch.")
        MR.stagedCount = 0
    elseif event == "MAIL_FAILED" then
        MR.isSending = false
        MR:SafeReleaseCursor(true, false)
        NS:Print("|cffff4444Mail send failed.|r Open |cffffd100/he setup|r to verify exact recipient spelling.")
    elseif event == "UI_ERROR_MESSAGE" then
        if MR.isMailboxOpen or SafeIsFrameShown(MailFrame) then
            MR:SafeReleaseCursor(true, true)
        end
    end
end)

if SendMail then
    hooksecurefunc("SendMail", function()
        if MR.stagedCount > 0 then
            MR.isSending = true
        end
    end)
end
