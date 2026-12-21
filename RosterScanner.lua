local addonName, NS = ...
NS.Roster = {}
local R = NS.Roster
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

local PROF_TO_CATEGORIES = {
    ["Herbalism"] = { "Herb" },
    ["Alchemy"] = { "Herb" },
    ["Inscription"] = { "Herb" },
    ["Enchanting"] = { "Enchanting" },
    ["Mining"] = { "Ore" },
    ["Blacksmithing"] = { "Ore" },
    ["Engineering"] = { "Ore" },
    ["Jewelcrafting"] = { "Ore" },
    ["Leatherworking"] = { "Leather" },
    ["Skinning"] = { "Leather" },
    ["Tailoring"] = { "Cloth" },
    ["Cooking"] = { "Cooking" },
}

local function InferCategoriesFromVerifiedName(charName)
    local cats = {}
    if not charName then return cats end
    local n = string.lower(charName)

    if string.find(n, "herb") or string.find(n, "alch") or string.find(n, "insc") then
        table.insert(cats, "Herb")
    end
    if string.find(n, "ench") then
        table.insert(cats, "Enchanting")
    end
    if string.find(n, "min") or string.find(n, "eng") or string.find(n, "bs") or string.find(n, "smith") or string.find(n, "jc") or string.find(n, "jewel") then
        table.insert(cats, "Ore")
    end
    if string.find(n, "leath") or string.find(n, "skin") or string.find(n, "lw") then
        table.insert(cats, "Leather")
    end
    if string.find(n, "tail") or string.find(n, "cloth") then
        table.insert(cats, "Cloth")
    end
    if string.find(n, "cook") or string.find(n, "chef") then
        table.insert(cats, "Cooking")
    end
    if string.find(n, "bank") or string.find(n, "vault") or string.find(n, "mule") or string.find(n, "ah") then
        table.insert(cats, "BankAlt")
    end
    return cats
end

function R:GetCategoryTargets(catKey)
    local rules = NS:GetActiveRules()
    local val = rules[catKey]
    if type(val) == "table" then
        return val
    elseif type(val) == "string" and val ~= "" then
        rules[catKey] = { val }
        return rules[catKey]
    end
    return {}
end

function R:HasTargetInCategory(catKey, charName)
    local list = R:GetCategoryTargets(catKey)
    for _, existing in ipairs(list) do
        if C.IsSameCharacter(existing, charName) then
            return true
        end
    end
    return false
end

R.MAX_SHARED_PER_PROF = 10

function R:AddTargetToCategory(catKey, charName, isManual)
    local exact = R:FindVerifiedName(charName)
    if not exact then return false, "unverified" end

    local alreadyExists = R:HasTargetInCategory(catKey, exact)
    local rules = NS:GetActiveRules()
    local list = rules[catKey]
    if type(list) ~= "table" then
        list = {}
        rules[catKey] = list
    end
    if not alreadyExists then
        if #list >= (R.MAX_SHARED_PER_PROF or 10) then
            return false, "limit"
        end
        table.insert(list, exact)
    end
    if isManual then
        local manual = NS:GetManualFlags()
        manual[catKey] = true
    end
    return true, exact
end

function R:SetPrimaryTarget(catKey, charName)
    local exact = R:FindVerifiedName(charName)
    if not exact then return false, "unverified" end

    local rules = NS:GetActiveRules()
    local existing = R:GetCategoryTargets(catKey)
    local newList = { exact }
    for i = 2, #existing do
        if not C.IsSameCharacter(existing[i], exact) then
            table.insert(newList, existing[i])
        end
    end
    rules[catKey] = newList
    local manual = NS:GetManualFlags()
    manual[catKey] = true
    return true, exact
end

function R:RemoveTargetFromCategory(catKey, charName, isManual)
    local rules = NS:GetActiveRules()
    local list = rules[catKey]
    if type(list) ~= "table" then return false end

    local newList = {}
    local removed = false
    for _, existing in ipairs(list) do
        if C.IsSameCharacter(existing, charName) then
            removed = true
        else
            table.insert(newList, existing)
        end
    end

    if #newList > 0 then
        rules[catKey] = newList
    else
        rules[catKey] = nil
    end

    if isManual then
        local manual = NS:GetManualFlags()
        manual[catKey] = true
    end
    if removed and catKey == "BankAlt" then
        -- Keep BankAltLockboxes strictly synchronized with active BankAlt assignments (FU-086)
        R:RemoveTargetFromCategory("BankAltLockboxes", charName, false)
    end
    return removed
end

-- ============================================================
-- FU-086: ROGUE LOCKPICKING & BANK ALT LOCKBOX OVERRIDE HELPERS
-- ============================================================
function R:GetCharacterLockpickingSkill(charName)
    local exact = R:FindVerifiedName(charName) or charName
    local info = exact and NS:GetActiveRoster()[exact] or nil
    if exact and C.IsCurrentPlayer(exact) and type(C.GetPlayerLockpickingSkill) == "function" then
        local liveLP = tonumber(C.GetPlayerLockpickingSkill()) or 0
        if liveLP > 0 then
            return liveLP
        end
    end
    if type(info) == "table" then
        local cached = tonumber(info.lockpickingSkill) or 0
        if cached > 0 then return cached end
    end
    return 0
end

function R:IsBankAltLockboxesEnabled(charName)
    local exact = R:FindVerifiedName(charName) or charName
    if not exact then return false end
    return R:HasTargetInCategory("BankAlt", exact) and R:HasTargetInCategory("BankAltLockboxes", exact)
end

function R:SetBankAltLockboxes(charName, enabled)
    local exact = R:FindVerifiedName(charName)
    if not exact then return false, "unverified" end
    if enabled then
        -- Ensure character is registered as a BankAlt when enabling Bank Alt Lockboxes override
        if not R:HasTargetInCategory("BankAlt", exact) then
            R:AddTargetToCategory("BankAlt", exact, true)
        end
        return R:AddTargetToCategory("BankAltLockboxes", exact, true)
    else
        return R:RemoveTargetFromCategory("BankAltLockboxes", exact, true)
    end
end

function R:GetEligibleBankAltLockboxTargets()
    local rawEligible, isSelfRaw = R:GetEligibleTargetsForCategory("BankAltLockboxes")
    local eligible = {}
    local isSelf = false
    if isSelfRaw then
        local selfName = C.GetPlayerName()
        if selfName and R:HasTargetInCategory("BankAlt", selfName) then
            isSelf = true
        end
    end
    for _, targetName in ipairs(rawEligible or {}) do
        if R:HasTargetInCategory("BankAlt", targetName) then
            table.insert(eligible, targetName)
        end
    end
    return eligible, isSelf
end

function R:ClearCategory(catKey)
    local rules = NS:GetActiveRules()
    rules[catKey] = nil
    local manual = NS:GetManualFlags()
    manual[catKey] = true
end

-- Custom per-character item/keyword routing additions (supports itemID + clean item name/keyword)
function R:AddCustomRule(keyword, charName, itemID)
    local kw = C.ExtractItemName(keyword)
    if not kw or kw == "" then return false, "empty keyword" end
    local exact = R:FindVerifiedName(charName)
    if not exact then return false, "unverified character" end

    local custom = NS:GetCustomRules()
    local kwLow = string.lower(kw)
    for _, entry in ipairs(custom) do
        local existingKw = string.lower(C.ExtractItemName(entry.keyword) or "")
        if existingKw == kwLow and C.IsSameCharacter(entry.target, exact) then
            if itemID and not entry.itemID then
                entry.itemID = tonumber(itemID)
            end
            return true, exact, kw
        end
    end
    table.insert(custom, { keyword = kw, target = exact, itemID = tonumber(itemID) })
    return true, exact, kw
end

function R:RemoveCustomRuleByIndex(idx)
    local custom = NS:GetCustomRules()
    if idx and custom[idx] then
        table.remove(custom, idx)
        return true
    end
    return false
end

function R:FindCustomTargetsForItem(itemName, itemID)
    local cleanName = C.ExtractItemName(itemName)
    local lowName = cleanName and string.lower(cleanName) or nil
    local numID = tonumber(itemID)
    if not lowName and not numID then return {}, false, nil end

    local custom = NS:GetCustomRules()
    local eligible = {}
    local isSelfAssigned = false
    local seen = {}
    local matchedKeyword = nil

    for _, entry in ipairs(custom) do
        local matched = false
        if numID and entry.itemID and tonumber(entry.itemID) == numID then
            matched = true
        end
        if not matched and lowName then
            local kw = C.ExtractItemName(entry.keyword)
            if kw and kw ~= "" and string.find(lowName, string.lower(kw), 1, true) then
                matched = true
            end
        end

        if matched then
            matchedKeyword = matchedKeyword or entry.keyword
            local exact = R:FindVerifiedName(entry.target) or C.StripLocalRealm(entry.target)
            local rInfo = exact and NS:GetActiveRoster()[exact]
            if exact and not R:IsExcludedFromMail(rInfo) then
                if C.IsCurrentPlayer(exact) then
                    isSelfAssigned = true
                else
                    local k = C.CanonicalCharKey(exact)
                    if k and not seen[k] then
                        seen[k] = true
                        table.insert(eligible, exact)
                    end
                end
            end
        end
    end

    if isSelfAssigned and WOWEngineDB and WOWEngineDB.keepOwnCategoryMats then
        return {}, true, matchedKeyword
    end
    return eligible, isSelfAssigned, matchedKeyword
end

-- ============================================================
-- FU-047: PER-CHARACTER CUSTOM ITEM EXCLUSIONS
-- Items listed for a character are never staged or routed away from that character.
-- Persists in WOWEngineDB.customExclusionsByRealm[realm][faction][charName] across /reload.
-- ============================================================
local function ResolveExclusionCharKey(charName)
    local raw = charName
    if not raw or raw == "" then
        raw = C and C.GetPlayerName and C.GetPlayerName() or nil
    end
    if not raw or raw == "" then return nil end
    local exact = R:FindVerifiedName(raw) or (C and C.StripLocalRealm and C.StripLocalRealm(raw)) or tostring(raw)
    return exact
end

function R:GetCustomExclusionsForChar(charName)
    local exact = ResolveExclusionCharKey(charName)
    if not exact then return {} end
    local exclDB = NS and NS.GetCustomExclusions and NS:GetCustomExclusions() or {}
    if type(exclDB[exact]) == "table" then
        return exclDB[exact]
    end
    local exactLow = string.lower(exact)
    for k, list in pairs(exclDB) do
        if type(k) == "string" and string.lower(k) == exactLow and type(list) == "table" then
            if k ~= exact then
                exclDB[exact] = list
                exclDB[k] = nil
            end
            return exclDB[exact]
        end
    end
    return {}
end

function R:GetCustomExclusionCount(charName)
    local list = R:GetCustomExclusionsForChar(charName)
    return type(list) == "table" and #list or 0
end

function R:AddCustomExclusion(keyword, charName, itemID)
    local cleanKw = (C and C.ResolveCleanItemName and C.ResolveCleanItemName(keyword))
        or (C and C.ExtractItemName and C.ExtractItemName(keyword))
        or tostring(keyword or "")
    cleanKw = (C and C.Trim and C.Trim(cleanKw)) or cleanKw
    local numID = tonumber(itemID)
    if (not cleanKw or cleanKw == "") and numID then
        local fetched = C and C.GetItemInfo and C.GetItemInfo(numID) or nil
        cleanKw = (C and C.ExtractItemName and C.ExtractItemName(fetched)) or ("Item #" .. tostring(numID))
    end
    if not cleanKw or cleanKw == "" then return false, "empty keyword" end

    local exact = ResolveExclusionCharKey(charName)
    if not exact then return false, "unverified character" end

    local exclDB = NS:GetCustomExclusions()
    local list = R:GetCustomExclusionsForChar(exact)
    if exclDB[exact] ~= list then
        exclDB[exact] = list
    end

    local kwLow = string.lower(cleanKw)
    for _, entry in ipairs(list) do
        if type(entry) == "table" then
            local exKw = string.lower((C and C.ExtractItemName and C.ExtractItemName(entry.keyword)) or tostring(entry.keyword or ""))
            local sameID = numID and entry.itemID and tonumber(entry.itemID) == numID
            if exKw == kwLow or sameID then
                if numID and not entry.itemID then
                    entry.itemID = numID
                end
                return true, exact, entry.keyword or cleanKw
            end
        end
    end

    table.insert(list, { keyword = cleanKw, itemID = numID })
    return true, exact, cleanKw
end

function R:RemoveCustomExclusionByIndex(charName, idx)
    local exact = ResolveExclusionCharKey(charName)
    if not exact then return false end
    local exclDB = NS:GetCustomExclusions()
    local list = R:GetCustomExclusionsForChar(exact)
    if type(list) == "table" and idx and list[idx] then
        table.remove(list, idx)
        if #list == 0 then
            exclDB[exact] = nil
        else
            exclDB[exact] = list
        end
        return true
    end
    return false
end

function R:IsItemExcludedForChar(charName, itemName, itemID)
    local exact = ResolveExclusionCharKey(charName)
    if not exact then return false, nil end
    local list = R:GetCustomExclusionsForChar(exact)
    if type(list) ~= "table" or #list == 0 then return false, nil end

    local cleanName = (C and C.ExtractItemName and C.ExtractItemName(itemName)) or itemName
    local lowName = (type(cleanName) == "string" and cleanName ~= "") and string.lower(cleanName) or nil
    local numID = tonumber(itemID)
    if not lowName and not numID then return false, nil end

    for _, entry in ipairs(list) do
        if type(entry) == "table" then
            if numID and entry.itemID and tonumber(entry.itemID) == numID then
                return true, entry.keyword
            end
            if lowName then
                local kw = (C and C.ExtractItemName and C.ExtractItemName(entry.keyword)) or entry.keyword
                if type(kw) == "string" and kw ~= "" and string.find(lowName, string.lower(kw), 1, true) then
                    return true, entry.keyword
                end
            end
        end
    end
    return false, nil
end

-- ============================================================
-- FU-049: COMPREHENSION SCROLL MAIL ROUTING (CHOSEN MAGE OR BANK ALT)
-- Persists in WOWEngineDB.comprehensionRoutingByRealm[realm][faction] across /reload.
-- ============================================================
function R:GetVerifiedMages()
    local list = R:GetSortedVerifiedList()
    local mages = {}
    for _, info in ipairs(list) do
        if type(info) == "table" and info.name and not R:IsExcludedFromMail(info) then
            local cls = string.upper(tostring(info.class or ""))
            if cls == "MAGE" then
                table.insert(mages, info)
            end
        end
    end
    return mages
end

function R:GetComprehensionDefaultRoute()
    local cfg = (NS and type(NS.GetComprehensionConfig) == "function") and NS:GetComprehensionConfig() or {}
    local mode = cfg.defaultMode or "bankalt"
    if mode == "mage" then
        local chosen = cfg.defaultMage
        if chosen and chosen ~= "" then
            local exact = R:FindVerifiedName(chosen) or chosen
            local rInfo = NS:GetActiveRoster()[exact]
            if rInfo and not R:IsExcludedFromMail(rInfo) then
                return "mage", exact
            end
        end
        -- Auto-pick first verified Mage if user selected Mage mode without specifying one
        local mages = R:GetVerifiedMages()
        if #mages > 0 then
            return "mage", mages[1].name
        end
        return "mage", nil
    elseif mode == "bankalt" then
        local bankTargets = R:GetCategoryTargets("BankAlt")
        return "bankalt", (type(bankTargets) == "table" and bankTargets[1]) or nil
    end
    return "none", nil
end

function R:SetComprehensionDefaultRoute(mode, mageName)
    local cfg = NS:GetComprehensionConfig()
    if mode ~= "mage" and mode ~= "bankalt" and mode ~= "none" then
        mode = "bankalt"
    end
    cfg.defaultMode = mode
    if mode == "mage" then
        if mageName and mageName ~= "" then
            cfg.defaultMage = R:FindVerifiedName(mageName) or C.StripLocalRealm(mageName)
        end
    elseif mode == "bankalt" then
        cfg.defaultMage = cfg.defaultMage -- preserve last chosen Mage for quick switch-back
    end
    return cfg.defaultMode, cfg.defaultMage
end

function R:GetComprehensionScrollOverrides()
    local cfg = (NS and type(NS.GetComprehensionConfig) == "function") and NS:GetComprehensionConfig() or {}
    local out = {}
    if type(cfg.perScroll) == "table" then
        for k, rec in pairs(cfg.perScroll) do
            if type(rec) == "table" then
                table.insert(out, {
                    key = k,
                    label = rec.label or k,
                    mode = rec.mode or "bankalt",
                    target = rec.target,
                    itemID = rec.itemID,
                })
            end
        end
    end
    table.sort(out, function(a, b)
        return string.lower(tostring(a.label or "")) < string.lower(tostring(b.label or ""))
    end)
    return out
end

function R:SetComprehensionScrollRule(scrollName, mode, targetName, itemID)
    local clean = (C and C.ResolveCleanItemName and C.ResolveCleanItemName(scrollName))
        or (C and C.ExtractItemName and C.ExtractItemName(scrollName))
        or tostring(scrollName or "")
    clean = (C and C.Trim and C.Trim(clean)) or clean
    local numID = tonumber(itemID)
    if (not clean or clean == "") and numID then
        local fetched = C and C.GetItemInfo and C.GetItemInfo(numID) or nil
        clean = (C and C.ExtractItemName and C.ExtractItemName(fetched)) or ("Scroll #" .. tostring(numID))
    end
    if not clean or clean == "" then return false, "empty scroll name" end

    if mode ~= "mage" and mode ~= "bankalt" and mode ~= "none" then
        mode = "bankalt"
    end
    local exactTarget = nil
    if mode == "mage" then
        if targetName and targetName ~= "" then
            exactTarget = R:FindVerifiedName(targetName) or C.StripLocalRealm(targetName)
        else
            local mages = R:GetVerifiedMages()
            exactTarget = (#mages > 0) and mages[1].name or nil
        end
        if not exactTarget then
            return false, "no verified mage selected"
        end
    end

    local cfg = NS:GetComprehensionConfig()
    cfg.perScroll = type(cfg.perScroll) == "table" and cfg.perScroll or {}
    local key = string.lower(clean)
    cfg.perScroll[key] = {
        label = clean,
        mode = mode,
        target = exactTarget,
        itemID = numID,
    }
    return true, key, clean, mode, exactTarget
end

function R:RemoveComprehensionScrollRule(key)
    local cfg = NS:GetComprehensionConfig()
    if type(cfg.perScroll) == "table" and key and cfg.perScroll[key] then
        cfg.perScroll[key] = nil
        return true
    end
    return false
end

function R:GetCharacterComprehensionSkill(charName)
    if not charName then return 0 end
    local exact = R:FindVerifiedName(charName) or charName
    local info = NS:GetActiveRoster()[exact]
    if C.IsCurrentPlayer(exact) and C.GetPlayerSubProfessions then
        local okS, subs = pcall(C.GetPlayerSubProfessions)
        if okS and type(subs) == "table" and tonumber(subs["Comprehension"]) then
            return tonumber(subs["Comprehension"]) or 0
        end
    end
    if type(info) == "table" then
        if type(info.subProfessions) == "table" then
            for k, v in pairs(info.subProfessions) do
                if type(k) == "string" and string.find(string.lower(k), "comprehension", 1, true) then
                    return tonumber(v) or 0
                end
            end
        end
        if type(info.professions) == "table" then
            for k, v in pairs(info.professions) do
                if type(k) == "string" and string.find(string.lower(k), "comprehension", 1, true) then
                    return tonumber(v) or 0
                end
            end
        end
    end
    return 0
end

function R:GetComprehensionLevelRule()
    local cfg = (NS and type(NS.GetComprehensionConfig) == "function") and NS:GetComprehensionConfig() or {}
    local mode = cfg.levelRuleMode or "off"
    if mode ~= "off" and mode ~= "auto" and mode ~= "threshold" then mode = "off" end
    local maxSkill = tonumber(cfg.maxCompSkill) or 150
    local overflow = (cfg.overflowMode == "keep") and "keep" or "bankalt"
    return mode, maxSkill, overflow
end

function R:SetComprehensionLevelRule(mode, maxSkill, overflowMode)
    local cfg = NS:GetComprehensionConfig()
    if mode == "off" or mode == "auto" or mode == "threshold" then
        cfg.levelRuleMode = mode
    end
    if tonumber(maxSkill) then
        local clamped = math.max(25, math.min(300, math.floor(tonumber(maxSkill))))
        cfg.maxCompSkill = clamped
    end
    if overflowMode == "bankalt" or overflowMode == "keep" then
        cfg.overflowMode = overflowMode
    end
    return R:GetComprehensionLevelRule()
end

function R:ResolveComprehensionTarget(itemName, itemID, reqSkillOpt)
    local cfg = (NS and type(NS.GetComprehensionConfig) == "function") and NS:GetComprehensionConfig() or {}
    local cleanName = (C and C.ExtractItemName and C.ExtractItemName(itemName)) or tostring(itemName or "")
    local lowName = string.lower(cleanName)
    local numID = tonumber(itemID)
    local reqSkill = tonumber(reqSkillOpt)

    local matchedRule = nil
    if type(cfg.perScroll) == "table" then
        -- 1. Exact itemID or exact lowercase name match first
        if lowName ~= "" and type(cfg.perScroll[lowName]) == "table" then
            matchedRule = cfg.perScroll[lowName]
        end
        if not matchedRule then
            for k, rec in pairs(cfg.perScroll) do
                if type(rec) == "table" then
                    if numID and rec.itemID and tonumber(rec.itemID) == numID then
                        matchedRule = rec
                        break
                    end
                    local rk = string.lower(tostring(rec.label or k or ""))
                    if rk ~= "" and lowName ~= "" and string.find(lowName, rk, 1, true) then
                        matchedRule = rec
                        break
                    end
                end
            end
        end
    end

    local mode, targetName
    if matchedRule then
        mode = matchedRule.mode or "bankalt"
        targetName = matchedRule.target
    else
        mode, targetName = R:GetComprehensionDefaultRoute()
    end

    -- Comprehension Level / Skill Rule (applies when enabled and scroll specifies a Comprehension level)
    local lvlMode, maxSkillThresh, overflowMode = R:GetComprehensionLevelRule()
    if not matchedRule and lvlMode ~= "off" and reqSkill and reqSkill > 0 then
        local mages = R:GetVerifiedMages()
        if lvlMode == "auto" then
            -- Route to the best verified Mage whose Comprehension skill meets reqSkill (preferring defaultMage if eligible)
            local bestMage = nil
            local bestSkill = nil
            for _, mInfo in ipairs(mages) do
                local mName = mInfo.name
                local mComp = R:GetCharacterComprehensionSkill(mName)
                if mComp >= reqSkill then
                    local isDefault = targetName and C.IsSameCharacter(mName, targetName)
                    if not bestMage or isDefault or (bestSkill and mComp < bestSkill) then
                        bestMage = mName
                        bestSkill = mComp
                        if isDefault then break end
                    end
                end
            end
            if bestMage then
                if C.IsCurrentPlayer(bestMage) then
                    return nil, true, "Comprehension(Lv" .. tostring(reqSkill) .. ")"
                end
                return bestMage, false, "Comprehension(Lv" .. tostring(reqSkill) .. ")"
            else
                -- No Mage meets reqSkill yet -> route to BankAlt or Keep per overflowMode
                if overflowMode == "keep" then
                    return nil, true, "Comprehension(Hold)"
                end
                local eligible, isSelf = R:GetEligibleTargetsForCategory("BankAlt")
                if isSelf and #eligible == 0 then
                    return nil, true, "Comprehension(BankAlt)"
                end
                if #eligible > 0 then
                    return eligible[1], false, "Comprehension(BankAlt)"
                end
                return nil, true, "Comprehension(Hold)"
            end
        elseif lvlMode == "threshold" then
            -- Scrolls at or below maxSkillThresh route to chosen Mage; higher scrolls overflow to BankAlt / Keep
            if reqSkill <= maxSkillThresh then
                mode = "mage"
            else
                if overflowMode == "keep" then
                    return nil, true, "Comprehension(Hold)"
                end
                mode = "bankalt"
            end
        end
    end

    if mode == "none" then
        return nil, false, nil
    end

    if mode == "mage" then
        local exact = targetName and (R:FindVerifiedName(targetName) or targetName) or nil
        if not exact then
            local mages = R:GetVerifiedMages()
            exact = (#mages > 0) and mages[1].name or nil
        end
        if not exact then return nil, false, nil end
        local rInfo = NS:GetActiveRoster()[exact]
        if rInfo and R:IsExcludedFromMail(rInfo) then return nil, false, nil end
        if C.IsCurrentPlayer(exact) then
            return nil, true, "Comprehension(Mage)"
        end
        return exact, false, "Comprehension(Mage)"
    elseif mode == "bankalt" then
        local eligible, isSelf = R:GetEligibleTargetsForCategory("BankAlt")
        if isSelf and #eligible == 0 then
            return nil, true, "Comprehension(BankAlt)"
        end
        if #eligible > 0 then
            return eligible[1], false, "Comprehension(BankAlt)"
        end
    end

    return nil, false, nil
end

-- ============================================================
-- FU-050: PER-CHARACTER REPUTATION CONFIGURATION & BOE REP GENERATOR ROUTING
-- Persists in WOWEngineDB.repRoutingByRealm[realm][faction][charName] across /reload.
-- ============================================================
R.REP_FACTIONS = {
    { key = "Argent Dawn",         shortTag = "AD",  label = "Argent Dawn (Cores / Bone / Crypt / Scraps / Fronds)" },
    { key = "Cenarion Circle",     shortTag = "CC",  label = "Cenarion Circle (Encrypted Twilight Text / Abyssal)" },
    { key = "Zandalar Tribe",      shortTag = "ZG",  label = "Zandalar Tribe (Hakkari Bijous & ZG Coins)" },
    { key = "Thorium Brotherhood", shortTag = "TB",  label = "Thorium Brotherhood (Dark Iron Residue / Scales / Cores)" },
    { key = "Timbermaw Hold",      shortTag = "TM",  label = "Timbermaw Hold (Tradeable Pouches / Rep Tokens)" },
    { key = "Shen'dralar",         shortTag = "SD",  label = "Shen'dralar (Librams & Pristine Black Diamond)" },
    { key = "WoW Forever Factions",shortTag = "FOV", label = "WoW Forever Factions (Favor / Hyjal / Nightclaw BoE Tokens)" },
}

function R:GetRepConfigForChar(charName)
    local exact = ResolveExclusionCharKey(charName) or "Player"
    local repDB = (NS and type(NS.GetRepRoutingDB) == "function") and NS:GetRepRoutingDB() or {}
    if type(repDB[exact]) ~= "table" then
        local exactLow = string.lower(exact)
        for k, v in pairs(repDB) do
            if type(k) == "string" and string.lower(k) == exactLow and type(v) == "table" then
                repDB[exact] = v
                if k ~= exact then repDB[k] = nil end
                break
            end
        end
    end
    if type(repDB[exact]) ~= "table" then
        repDB[exact] = {
            enabled = true,
            defaultMode = "self",   -- "self" (keep on active char) | "alt" (chosen alt) | "bankalt" (Bank Alt)
            defaultTarget = nil,
            byFaction = {},
            customItems = {},
        }
    end
    local cfg = repDB[exact]
    if cfg.enabled == nil then cfg.enabled = true end
    if cfg.defaultMode ~= "self" and cfg.defaultMode ~= "alt" and cfg.defaultMode ~= "bankalt" then
        cfg.defaultMode = "self"
    end
    if type(cfg.byFaction) ~= "table" then cfg.byFaction = {} end
    if type(cfg.customItems) ~= "table" then cfg.customItems = {} end
    return cfg, exact
end

function R:SetRepDefaultForChar(charName, mode, targetName)
    local cfg, exact = R:GetRepConfigForChar(charName)
    if mode ~= "self" and mode ~= "alt" and mode ~= "bankalt" then
        mode = "self"
    end
    cfg.defaultMode = mode
    if mode == "alt" and targetName and targetName ~= "" then
        cfg.defaultTarget = R:FindVerifiedName(targetName) or C.StripLocalRealm(targetName)
    end
    return cfg, exact
end

function R:SetRepFactionOverrideForChar(charName, factionKey, mode, targetName)
    local cfg, exact = R:GetRepConfigForChar(charName)
    if not factionKey or factionKey == "" then return cfg, exact end
    if mode == "default" or mode == nil then
        cfg.byFaction[factionKey] = nil
    else
        if mode ~= "self" and mode ~= "alt" and mode ~= "bankalt" then
            mode = "self"
        end
        local exactTarget = nil
        if mode == "alt" and targetName and targetName ~= "" then
            exactTarget = R:FindVerifiedName(targetName) or C.StripLocalRealm(targetName)
        end
        cfg.byFaction[factionKey] = { mode = mode, target = exactTarget }
    end
    return cfg, exact
end

function R:AddRepCustomItemForChar(charName, keyword, factionKey, itemID)
    local clean = (C and C.ResolveCleanItemName and C.ResolveCleanItemName(keyword))
        or (C and C.ExtractItemName and C.ExtractItemName(keyword))
        or tostring(keyword or "")
    clean = (C and C.Trim and C.Trim(clean)) or clean
    local numID = tonumber(itemID)
    if (not clean or clean == "") and numID then
        local fetched = C and C.GetItemInfo and C.GetItemInfo(numID) or nil
        clean = (C and C.ExtractItemName and C.ExtractItemName(fetched)) or ("Item #" .. tostring(numID))
    end
    if not clean or clean == "" then return false, "empty keyword" end

    local cfg, exact = R:GetRepConfigForChar(charName)
    local fKey = (type(factionKey) == "string" and factionKey ~= "") and factionKey or "WoW Forever Factions"
    local low = string.lower(clean)
    for _, entry in ipairs(cfg.customItems) do
        if type(entry) == "table" then
            local ek = string.lower(tostring(entry.keyword or ""))
            if ek == low or (numID and entry.itemID and tonumber(entry.itemID) == numID) then
                entry.faction = fKey
                if numID and not entry.itemID then entry.itemID = numID end
                return true, exact, entry.keyword or clean
            end
        end
    end
    table.insert(cfg.customItems, { keyword = clean, itemID = numID, faction = fKey })
    return true, exact, clean
end

function R:RemoveRepCustomItemByIndex(charName, idx)
    local cfg = R:GetRepConfigForChar(charName)
    if idx and cfg.customItems[idx] then
        table.remove(cfg.customItems, idx)
        return true
    end
    return false
end

function R:GetRepSummaryLabel(charName)
    local cfg = R:GetRepConfigForChar(charName)
    if cfg.enabled == false then
        return "Off"
    end
    local ovCount = 0
    for _ in pairs(cfg.byFaction or {}) do ovCount = ovCount + 1 end
    local base
    if cfg.defaultMode == "bankalt" then
        base = "BankAlt"
    elseif cfg.defaultMode == "alt" and cfg.defaultTarget then
        base = tostring(cfg.defaultTarget)
    else
        base = "Keep"
    end
    if ovCount > 0 then
        return string.format("%s (+%d)", base, ovCount)
    end
    return base
end

function R:ResolveRepBoETarget(charName, factionKey)
    local cfg = R:GetRepConfigForChar(charName)
    if cfg.enabled == false then
        return nil, false, nil
    end

    local ov = (factionKey and type(cfg.byFaction) == "table") and cfg.byFaction[factionKey] or nil
    local mode = (type(ov) == "table" and ov.mode) or cfg.defaultMode or "self"
    local target = (type(ov) == "table" and ov.target) or cfg.defaultTarget

    if mode == "self" then
        return nil, true, "Rep(Self)"
    elseif mode == "alt" then
        local exact = target and (R:FindVerifiedName(target) or target) or nil
        if not exact then return nil, false, nil end
        local rInfo = NS:GetActiveRoster()[exact]
        if rInfo and R:IsExcludedFromMail(rInfo) then return nil, false, nil end
        if C.IsCurrentPlayer(exact) then
            return nil, true, "Rep(Self)"
        end
        return exact, false, "Rep"
    elseif mode == "bankalt" then
        local eligible, isSelf = R:GetEligibleTargetsForCategory("BankAlt")
        if isSelf and #eligible == 0 then
            return nil, true, "Rep(BankAlt)"
        end
        if #eligible > 0 then
            return eligible[1], false, "Rep(BankAlt)"
        end
    end
    return nil, false, nil
end

-- Resolve full two-name character when WoW Forever "Hide Second Name" is enabled, and purge duplicate short-name entry
function R:ResolvePlayerFullName(rawName, playerClass, playerLevel, playerGuid)
    if not rawName then return nil end
    local roster = NS:GetActiveRoster()

    -- 1. If rawName already has a space (full two-part name), use it directly
    if string.find(rawName, " ", 1, true) then
        NS.resolvedPlayerFullName = rawName
        return rawName
    end

    -- 2. Check existing roster for exact GUID match with a full two-part name
    if playerGuid then
        for exactName, info in pairs(roster) do
            if info and info.guid == playerGuid and string.find(exactName, " ", 1, true) then
                NS.resolvedPlayerFullName = exactName
                return exactName
            end
        end
    end

    -- 3. Check existing roster for "<rawName> <surname>" matching same class (and closest level)
    local prefixLow = string.lower(rawName) .. " "
    local bestName = nil
    local bestScore = -1

    for exactName, info in pairs(roster) do
        if exactName and string.sub(string.lower(exactName), 1, #prefixLow) == prefixLow then
            local score = 10
            if playerClass and info.class and string.upper(info.class) == string.upper(playerClass) then
                score = score + 50
            end
            if playerLevel and info.level and math.abs((tonumber(info.level) or 0) - playerLevel) <= 2 then
                score = score + 25
            end
            if score > bestScore then
                bestScore = score
                bestName = exactName
            end
        end
    end

    if bestName and bestScore >= 60 then
        NS.resolvedPlayerFullName = bestName
        return bestName
    end

    -- 4. Also check Altoholic/DataStore directly if roster hasn't imported yet
    if C.IsAltoholicAvailable() then
        local realm, faction = NS:GetContextKeys()
        for _, ch in ipairs(C.GetAltoholicCharacters(realm, faction)) do
            if ch.name and string.sub(string.lower(ch.name), 1, #prefixLow) == prefixLow then
                if (not playerClass) or (not ch.class) or string.upper(ch.class) == string.upper(playerClass) then
                    NS.resolvedPlayerFullName = ch.name
                    return ch.name
                end
            end
        end
    end

    return rawName
end

-- Merge & remove any stale short-name duplicate (e.g. "Illusorybias") once full name ("Illusorybias druidherbalc") is known
function R:MergeShortNameDuplicate(shortName, fullName)
    if not shortName or not fullName or C.IsSameCharacter(shortName, fullName) then return end
    local roster = NS:GetActiveRoster()
    local shortEntry = roster[shortName]
    if shortEntry then
        local fullEntry = roster[fullName] or {}
        if shortEntry.excludeFromWave ~= nil and fullEntry.excludeFromWave == nil then
            fullEntry.excludeFromWave = shortEntry.excludeFromWave
        end
        if shortEntry.excludeFromMail ~= nil and fullEntry.excludeFromMail == nil then
            fullEntry.excludeFromMail = shortEntry.excludeFromMail
        end
        roster[fullName] = fullEntry
        roster[shortName] = nil
    end

    -- Migrate any mail routing rules pointing to shortName over to fullName
    local rules = NS:GetActiveRules()
    for catKey, list in pairs(rules) do
        if type(list) == "table" then
            local replaced = false
            local newList = {}
            local seen = {}
            for _, n in ipairs(list) do
                local target = C.IsSameCharacter(n, shortName) and fullName or n
                if C.IsSameCharacter(n, shortName) then replaced = true end
                local k = C.CanonicalCharKey(target)
                if k and not seen[k] then
                    seen[k] = true
                    table.insert(newList, target)
                end
            end
            if replaced then
                rules[catKey] = newList
            end
        end
    end
end

function R:ScanCurrentPlayer()
    local roster = NS:GetActiveRoster()
    local rawName = C.GetRawPlayerName()
    if not rawName then return nil end

    local pLevel = UnitLevel("player") or 1
    local pClass = select(2, UnitClass("player")) or "UNKNOWN"
    local pGuid = nil
    if UnitGUID then
        local okG, g = pcall(UnitGUID, "player")
        if okG and g and not C.IsSecret(g) then pGuid = g end
    end

    local resolvedName = R:ResolvePlayerFullName(rawName, pClass, pLevel, pGuid)
    if resolvedName and resolvedName ~= rawName then
        R:MergeShortNameDuplicate(rawName, resolvedName)
    end

    local name = resolvedName or rawName
    local existing = roster[name] or {}
    local profs = C.GetPlayerProfessions()
    local subs = C.GetPlayerSubProfessions()
    local liveSkillsReady = (next(profs) ~= nil) or (next(subs) ~= nil)
    if not liveSkillsReady and type(GetNumSkillLines) == "function" then
        local okSL, numSL = pcall(GetNumSkillLines)
        if okSL and (tonumber(numSL) or 0) > 0 then
            liveSkillsReady = true
        end
    end
    existing.name = name
    existing.shortName = (rawName ~= name) and rawName or existing.shortName
    existing.guid = pGuid or existing.guid
    existing.level = pLevel
    existing.class = pClass
    existing.source = "login"
    existing.verified = true
    existing.isOwnAlt = true
    existing.lastSeen = time()
    -- ERR-105: Authoritatively replace professions when live skills are loaded so dropped professions clear cleanly
    if liveSkillsReady then
        existing.professions = profs
        existing.subProfessions = subs
        existing.professionsScanned = true
    else
        existing.professions = existing.professions or {}
        existing.subProfessions = existing.subProfessions or {}
    end
    -- FU-086: Scan and persist Rogue Lockpicking skill rank (0 if non-Rogue or unlearned)
    local lpSkill = (type(C.GetPlayerLockpickingSkill) == "function") and (tonumber(C.GetPlayerLockpickingSkill()) or 0) or 0
    if string.upper(tostring(pClass or "")) == "ROGUE" then
        if lpSkill > 0 then
            existing.lockpickingSkill = lpSkill
        elseif existing.lockpickingSkill == nil then
            existing.lockpickingSkill = 0
        end
    else
        existing.lockpickingSkill = 0
    end
    -- FU-090: Wave Planner 2.0 live telemetry (race, capital hearth bind, rested XP, Dual Spec, sub-specs, Sleeping Bag)
    if type(UnitRace) == "function" then
        local okR, raceLoc = pcall(UnitRace, "player")
        if okR and type(raceLoc) == "string" and raceLoc ~= "" then
            existing.race = raceLoc
        end
    end
    if type(GetBindLocation) == "function" then
        local okB, bindLoc = pcall(GetBindLocation)
        if okB and type(bindLoc) == "string" and bindLoc ~= "" then
            existing.bindLocation = bindLoc
        end
    end
    if type(GetXPExhaustion) == "function" and type(UnitXPMax) == "function" then
        local ex = tonumber(GetXPExhaustion()) or 0
        local mx = tonumber(UnitXPMax("player")) or 1
        existing.restedPct = (mx > 0) and math.min(150, math.floor((ex / mx) * 100 + 0.5)) or 0
    end
    if type(GetNumSpecGroups) == "function" then
        local okS, nSpec = pcall(GetNumSpecGroups)
        if okS and tonumber(nSpec) then
            existing.numSpecGroups = tonumber(nSpec)
        end
    end
    if NS.WavePlanner and type(NS.WavePlanner.ScanCurrentPlayerSubSpecs) == "function" then
        local okSub, subMap = pcall(NS.WavePlanner.ScanCurrentPlayerSubSpecs, NS.WavePlanner)
        if okSub and type(subMap) == "table" and next(subMap) ~= nil then
            existing.subSpecs = subMap
        end
    end
    if (C and type(C.IsQuestFlaggedCompleted) == "function" and C.IsQuestFlaggedCompleted(79976))
        or (C and type(C.GetItemCount) == "function" and (tonumber(C.GetItemCount(211527, true)) or 0) > 0) then
        existing.hasSleepingBag = true
    end
    roster[name] = existing
    if NS.MailRouter and type(NS.MailRouter.ScanCurrentPlayerFishingPoles) == "function" then
        pcall(NS.MailRouter.ScanCurrentPlayerFishingPoles, NS.MailRouter)
    end
    if NS.WavePlanner and type(NS.WavePlanner.SyncCurrentPlayerTelemetry) == "function" then
        pcall(NS.WavePlanner.SyncCurrentPlayerTelemetry, NS.WavePlanner)
    end
    return existing
end

function R:ScanAltoholic()
    if not (WOWEngineDB and WOWEngineDB.syncAltoholic) then return 0 end
    if not C.IsAltoholicAvailable() then return 0 end

    local realm, faction = NS:GetContextKeys()
    local roster = NS:GetActiveRoster()
    local dsChars = C.GetAltoholicCharacters(realm, faction)
    local imported = 0

    for _, ch in ipairs(dsChars) do
        local name = ch.name
        if name then
            local entry = roster[name]
            if not entry then
                roster[name] = {
                    name = name,
                    level = ch.level or 0,
                    class = ch.class or "UNKNOWN",
                    source = "altoholic",
                    verified = true,
                    lastSeen = time(),
                    playedTime = ch.playedTime or 0,
                    equippedBags = ch.equippedBags,
                    totalBagSlots = ch.totalBagSlots or 0,
                    regularBagSlots = ch.regularBagSlots or 0,
                    professions = ch.professions or {},
                    subProfessions = ch.subProfessions or {},
                }
                imported = imported + 1
            else
                entry.verified = true
                if ch.level and ch.level > (entry.level or 0) then entry.level = ch.level end
                if ch.class and ch.class ~= "UNKNOWN" then entry.class = ch.class end
                if ch.playedTime and ch.playedTime > (entry.playedTime or 0) then entry.playedTime = ch.playedTime end
                if ch.equippedBags and type(entry.equippedBags) ~= "table" then
                    entry.equippedBags = ch.equippedBags
                    entry.totalBagSlots = ch.totalBagSlots or 0
                    entry.regularBagSlots = ch.regularBagSlots or 0
                end
                -- ERR-105: Never overwrite or union-merge stale DataStore professions onto the currently logged-in character,
                -- and for offline alts replace authoritatively rather than accumulating >2 primary professions after a drop.
                if not C.IsCurrentPlayer(name) then
                    if ch.professions and next(ch.professions) ~= nil then
                        if entry.source ~= "login" or type(entry.professions) ~= "table" or next(entry.professions) == nil then
                            entry.professions = ch.professions
                        end
                    end
                    if ch.subProfessions and next(ch.subProfessions) ~= nil then
                        if entry.source ~= "login" or type(entry.subProfessions) ~= "table" or next(entry.subProfessions) == nil then
                            entry.subProfessions = ch.subProfessions
                        else
                            for sName, sRank in pairs(ch.subProfessions) do
                                if entry.subProfessions[sName] and (tonumber(sRank) or 0) > (tonumber(entry.subProfessions[sName]) or 0) then
                                    entry.subProfessions[sName] = sRank
                                end
                            end
                        end
                    end
                end
                if entry.source ~= "login" then
                    entry.source = "altoholic"
                end
                entry.lastSeen = time()
            end

            if ch.copper ~= nil then
                local ledgerKey = name .. " - " .. realm
                if not WOWEngineDB.goldLedger[ledgerKey] then
                    WOWEngineDB.goldLedger[ledgerKey] = {
                        copper = ch.copper,
                        faction = ch.faction or faction,
                        class = ch.class or "UNKNOWN",
                        updated = time(),
                    }
                end
            end
        end
    end

    return imported
end

function R:ScanGuildAndFriends()
    local roster = NS:GetActiveRoster()
    local added = 0

    C.RequestGuildScan()
    for _, m in ipairs(C.GetGuildMemberNames()) do
        local name = m.name
        if name then
            local entry = roster[name]
            if not entry then
                roster[name] = {
                    name = name,
                    level = m.level,
                    class = m.class,
                    source = "guild",
                    verified = true,
                    lastSeen = time(),
                    professions = {},
                }
                added = added + 1
            else
                entry.verified = true
                entry.level = (m.level and m.level > 0) and m.level or entry.level
                entry.lastSeen = time()
            end
        end
    end

    for _, fr in ipairs(C.GetFriendNames()) do
        local name = fr.name
        if name then
            local entry = roster[name]
            if not entry then
                roster[name] = {
                    name = name,
                    level = fr.level,
                    class = fr.class,
                    source = "friend",
                    verified = true,
                    lastSeen = time(),
                    professions = {},
                }
                added = added + 1
            else
                entry.verified = true
                entry.lastSeen = time()
            end
        end
    end

    return added
end

function R:AutoMapVerifiedRoutes(forceRebuild)
    local rules = NS:GetActiveRules()
    local manual = NS:GetManualFlags()

    if forceRebuild then
        for _, cat in ipairs(NS.CATEGORIES) do
            rules[cat.key] = nil
            manual[cat.key] = nil
        end
    else
        for cat, list in pairs(rules) do
            local cleaned = {}
            local seen = {}
            for _, target in ipairs(NS:NormalizeRuleList(list)) do
                local exact = R:FindVerifiedName(target)
                if exact and not seen[string.lower(exact)] then
                    seen[string.lower(exact)] = true
                    table.insert(cleaned, exact)
                end
            end
            rules[cat] = (#cleaned > 0) and cleaned or nil
        end
    end

    local sorted = R:GetSortedVerifiedList()
    for _, info in ipairs(sorted) do
        if not R:IsExcludedFromMail(info) then
        local exactName = info.name
        local matchedCats = {}

        if info.professions then
            for profName in pairs(info.professions) do
                local cats = PROF_TO_CATEGORIES[profName]
                if cats then
                    for _, catKey in ipairs(cats) do
                        matchedCats[catKey] = true
                    end
                end
            end
        end

        -- FU-060: Auto-map own alts with learned Cooking into the first-class Cooking cascade
        local isOwnAlt = (info.isOwnAlt == true) or (info.source == "login") or (info.source == "altoholic") or C.IsCurrentPlayer(exactName)
        if isOwnAlt and type(info.subProfessions) == "table" then
            for subName, subRank in pairs(info.subProfessions) do
                if type(subName) == "string" and string.find(string.lower(subName), "cooking", 1, true) and (tonumber(subRank) or 0) > 0 then
                    matchedCats["Cooking"] = true
                end
            end
        end

        for _, catKey in ipairs(InferCategoriesFromVerifiedName(exactName)) do
            matchedCats[catKey] = true
        end

        for catKey in pairs(matchedCats) do
            if forceRebuild or not manual[catKey] then
                R:AddTargetToCategory(catKey, exactName, false)
            end
        end
        end
    end
end

function R:FindVerifiedName(queryName)
    local key = C.CanonicalCharKey(queryName)
    if not key then return nil end
    local roster = NS:GetActiveRoster()

    for exactName, info in pairs(roster) do
        if info.verified and C.CanonicalCharKey(exactName) == key then
            return exactName
        end
    end
    return nil
end

function R:GetSortedVerifiedList()
    local roster = NS:GetActiveRoster()
    local list = {}
    for _, info in pairs(roster) do
        if info.verified then
            table.insert(list, info)
        end
    end
    table.sort(list, function(a, b)
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)
    return list
end

function R:IsIncludedInWave(info)
    if not info or not info.verified then return false end
    if info.excludeFromWave == true then return false end
    if info.includeInWave == true then return true end
    local ws = NS:GetWaveState()
    local allowAlto = (ws and ws.includeAltoholicInWave) and true or false
    local isMine = (info.isOwnAlt == true) or (info.source == "login") or C.IsCurrentPlayer(info.name)
    return isMine or (allowAlto and info.source == "altoholic")
end

function R:SetWaveExcluded(charName, excluded)
    local exact = R:FindVerifiedName(charName)
    if not exact then return false, nil end
    local roster = NS:GetActiveRoster()
    local info = roster[exact]
    if not info then return false, nil end
    if excluded then
        info.excludeFromWave = true
        info.includeInWave = false
    else
        info.excludeFromWave = false
        info.includeInWave = true
    end
    return true, exact
end


function R:IsExcludedFromMail(info)
    if not info then return false end
    return info.excludeFromMail == true
end

function R:SetMailExcluded(charName, excluded)
    local exact = R:FindVerifiedName(charName)
    if not exact then return false, nil end
    local roster = NS:GetActiveRoster()
    local info = roster[exact]
    if not info then return false, nil end
    info.excludeFromMail = excluded and true or false

    -- If excluded from mail, remove from all active mail categories immediately
    if info.excludeFromMail then
        for _, cat in ipairs(NS.CATEGORIES) do
            R:RemoveTargetFromCategory(cat.key, exact, true)
        end
    end
    return true, exact
end

-- Returns ONLY characters included in Wave Leveling Sync (respects per-character Exclude/Include boxes)
function R:GetOwnLevelingRoster()
    local roster = NS:GetActiveRoster()
    local list = {}

    for _, info in pairs(roster) do
        if R:IsIncludedInWave(info) then
            table.insert(list, info)
        end
    end

    table.sort(list, function(a, b)
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)
    return list
end

function R:GetEligibleTargetsForCategory(category)
    if not category then return {}, false end
    local configured = R:GetCategoryTargets(category)
    local eligible = {}
    local isSelfAssigned = false
    local seen = {}

    local roster = NS:GetActiveRoster()
    for _, rawTarget in ipairs(configured) do
        local exact = R:FindVerifiedName(rawTarget)
        if exact and not R:IsExcludedFromMail(roster[exact]) then
            if C.IsCurrentPlayer(exact) then
                isSelfAssigned = true
            else
                local k = C.CanonicalCharKey(exact)
                if k and not seen[k] then
                    seen[k] = true
                    table.insert(eligible, exact)
                end
            end
        end
    end

    if isSelfAssigned and WOWEngineDB and WOWEngineDB.keepOwnCategoryMats then
        return {}, true
    end

    return eligible, isSelfAssigned
end

function R:GetVerifiedCount()
    local roster = NS:GetActiveRoster()
    local count = 0
    for _, info in pairs(roster) do
        if info.verified then count = count + 1 end
    end
    return count
end

function R:ScanAll(silent)
    R:ScanAltoholic()
    R:ScanGuildAndFriends()
    R:ScanCurrentPlayer()
    R:AutoMapVerifiedRoutes(false)
    if not silent then
        R:PrintRoster()
    end
    if NS.Onboarding and NS.Onboarding.RefreshIfShown then
        NS.Onboarding:RefreshIfShown()
    end
end

function R:PrintRoster()
    local realm, faction = NS:GetContextKeys()
    local list = R:GetSortedVerifiedList()
    local rules = NS:GetActiveRules()
    local custom = NS:GetCustomRules()

    NS:Print(string.format("=== Verified Characters (%s - %s) [%d found] ===", realm, faction, #list))
    for _, info in ipairs(list) do
        local profList = {}
        if info.professions then
            for p, rank in pairs(info.professions) do
                table.insert(profList, p .. " (" .. tostring(rank) .. ")")
            end
        end
        local profStr = (#profList > 0) and (" | Profs: " .. table.concat(profList, ", ")) or ""
        local selfTag = C.IsCurrentPlayer(info.name) and " |cff00aeff(You)|r" or ""
        NS:Print(string.format("  |cff00ff00%s|r%s [Lv%d %s | via %s]%s",
            info.name, selfTag, info.level or 0, info.class or "?", info.source or "scan", profStr))
    end

    NS:Print("=== Active Mail Routes (Mode: " .. tostring(WOWEngineDB.multiAltMode or "roundrobin") .. ") ===")
    local anyRule = false
    for _, cat in ipairs(NS.CATEGORIES) do
        local targets = rules[cat.key]
        if type(targets) == "table" and #targets > 0 then
            anyRule = true
            NS:Print(string.format("  [%s] -> |cffffd100%s|r", cat.key, table.concat(targets, ", ")))
        end
    end
    if #custom > 0 then
        anyRule = true
        NS:Print("=== Custom Character Additions ===")
        for i, entry in ipairs(custom) do
            NS:Print(string.format("  #%d '%s' -> |cff00ff00%s|r", i, entry.keyword or "?", entry.target or "?"))
        end
    end
    if not anyRule then
        NS:Print("  |cffff9900No routes mapped yet.|r Open |cffffd100/he setup|r -> Step 4.")
    end
end

local scanEvents = CreateFrame("Frame")
scanEvents:RegisterEvent("GUILD_ROSTER_UPDATE")
scanEvents:RegisterEvent("FRIENDLIST_UPDATE")
scanEvents:RegisterEvent("SKILL_LINES_CHANGED")
scanEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
scanEvents:RegisterEvent("TRADE_SKILL_SHOW")
scanEvents:RegisterEvent("MAIL_SHOW")

-- Debounced coalescing for bursty roster/skill events (FU-068)
local guildFriendsPending = false
local playerSkillPending = false
local function ScheduleGuildFriendsScan()
    if guildFriendsPending then return end
    guildFriendsPending = true
    local function doScan()
        guildFriendsPending = false
        R:ScanGuildAndFriends()
        R:AutoMapVerifiedRoutes(false)
        if NS.Onboarding and NS.Onboarding.RefreshIfShown then
            NS.Onboarding:RefreshIfShown()
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.40, doScan)
    else
        doScan()
    end
end

local function SchedulePlayerSkillScan()
    if playerSkillPending then return end
    playerSkillPending = true
    local function doScan()
        playerSkillPending = false
        R:ScanCurrentPlayer()
        R:AutoMapVerifiedRoutes(false)
        if NS.Onboarding and NS.Onboarding.RefreshIfShown then
            NS.Onboarding:RefreshIfShown()
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.30, doScan)
    else
        doScan()
    end
end

-- OPT-3: Shared 0.30s debounced player scan entrypoint for WaveTracker / external modules
function R:ScheduleScanCurrentPlayer()
    SchedulePlayerSkillScan()
end

scanEvents:SetScript("OnEvent", function(self, event)
    if event == "MAIL_SHOW" then
        R:ScanAll(true)
    elseif event == "GUILD_ROSTER_UPDATE" or event == "FRIENDLIST_UPDATE" then
        ScheduleGuildFriendsScan()
    elseif event == "SKILL_LINES_CHANGED" or event == "PLAYER_ENTERING_WORLD" or event == "TRADE_SKILL_SHOW" then
        SchedulePlayerSkillScan()
    end
end)


-- Ordered list of primary professions for planning new characters
R.PRIMARY_PROF_LIST = {
    "None",
    "Herbalism",
    "Alchemy",
    "Enchanting",
    "Mining",
    "Blacksmithing",
    "Engineering",
    "Jewelcrafting",
    "Leatherworking",
    "Skinning",
    "Tailoring",
    "Inscription",
}

function R:GetCategoriesForProfession(profName)
    if not profName or profName == "None" then return {} end
    return PROF_TO_CATEGORIES[profName] or {}
end

-- Returns all OTHER verified characters who share a given mail category (no hidden "+1 more")
function R:GetSharedAltsForCategory(catKey, excludeCharName)
    local targets = R:GetCategoryTargets(catKey)
    local others = {}
    for _, name in ipairs(targets) do
        if not excludeCharName or not C.IsSameCharacter(name, excludeCharName) then
            table.insert(others, name)
        end
    end
    return others
end

-- Returns dynamic profession profile for a character:
-- phase 1 = No learned profs yet (Planned), phase 2 = Learned & Auto-Mapped, phase 3 = Learned + Mastercraft Active
function R:GetCharacterProfessionProfile(charName)
    local roster = NS:GetActiveRoster()
    local exact = R:FindVerifiedName(charName) or charName
    local info = (exact and roster[exact]) or {}
    local plans = NS:GetCharPlans()
    local cKey = C.CanonicalCharKey(exact) or string.lower(exact or "unknown")
    local plan = plans[cKey] or {}

    local learnedList = {}
    if info.professions then
        for pName, rank in pairs(info.professions) do
            table.insert(learnedList, { name = pName, rank = tonumber(rank) or 1, learned = true })
        end
        table.sort(learnedList, function(a, b) return a.name < b.name end)
    end

    local p1 = learnedList[1] or (plan.p1 and plan.p1 ~= "None" and { name = plan.p1, rank = 0, learned = false } or nil)
    local p2 = learnedList[2] or (plan.p2 and plan.p2 ~= "None" and { name = plan.p2, rank = 0, learned = false } or nil)

    local learnedCount = #learnedList
    local phase = 1
    if learnedCount > 0 then
        phase = C.IsMastercraftAvailable() and 3 or 2
    end

    local subs = info.subProfessions or {}
    local isBank = R:HasTargetInCategory("BankAlt", exact)

    return {
        name = exact,
        level = tonumber(info.level) or 0,
        class = info.class or "UNKNOWN",
        source = info.source or "scan",
        phase = phase,
        learnedCount = learnedCount,
        p1 = p1,
        p2 = p2,
        subs = subs,
        isBankAlt = isBank,
    }
end

-- Cycle or set planned primary profession (slot 1 or 2) for a character that hasn't learned it yet
function R:CyclePlannedProfession(charName, slotNum)
    local exact = R:FindVerifiedName(charName)
    if not exact then return nil end
    local plans = NS:GetCharPlans()
    local cKey = C.CanonicalCharKey(exact)
    plans[cKey] = plans[cKey] or {}
    local field = (slotNum == 1) and "p1" or "p2"
    local cur = plans[cKey][field] or "None"

    local nextIdx = 1
    for i, pName in ipairs(R.PRIMARY_PROF_LIST) do
        if pName == cur then
            nextIdx = (i % #R.PRIMARY_PROF_LIST) + 1
            break
        end
    end
    local chosen = R.PRIMARY_PROF_LIST[nextIdx]
    plans[cKey][field] = (chosen ~= "None") and chosen or nil

    -- Auto-map material categories if user picks a planned profession
    if chosen ~= "None" then
        for _, catKey in ipairs(R:GetCategoriesForProfession(chosen)) do
            R:AddTargetToCategory(catKey, exact, true)
        end
    end
    return chosen
end


-- Move a character up (-1) or down (+1) in the active priority list for a category
function R:MoveCategoryTarget(catKey, index, delta)
    local rules = NS:GetActiveRules()
    local list = rules[catKey]
    if type(list) ~= "table" then return false end
    local newIndex = index + delta
    if index < 1 or index > #list or newIndex < 1 or newIndex > #list then
        return false
    end
    local tmp = list[index]
    list[index] = list[newIndex]
    list[newIndex] = tmp
    local manual = NS:GetManualFlags()
    manual[catKey] = true
    return true
end

-- Sort active priority list by profession skill rank (highest first) or character level (highest first)
function R:SortCategoryTargets(catKey, profName, sortBy)
    local rules = NS:GetActiveRules()
    local list = rules[catKey]
    if type(list) ~= "table" or #list < 2 then return false end
    local roster = NS:GetActiveRoster()

    table.sort(list, function(a, b)
        local ia = roster[a] or {}
        local ib = roster[b] or {}
        if sortBy == "skill" and profName then
            local sa = (ia.professions and tonumber(ia.professions[profName])) or 0
            local sb = (ib.professions and tonumber(ib.professions[profName])) or 0
            if sa ~= sb then return sa > sb end
        end
        local la = tonumber(ia.level) or 0
        local lb = tonumber(ib.level) or 0
        if la ~= lb then return la > lb end
        return string.lower(a or "") < string.lower(b or "")
    end)

    local manual = NS:GetManualFlags()
    manual[catKey] = true
    return true
end

-- Return all verified characters sharing a profession/category (active top 10 + overflow pool if >10)
function R:GetSharedPoolForProfession(profName, catKey)
    local active = R:GetCategoryTargets(catKey)
    local activeMap = {}
    for _, name in ipairs(active) do
        local k = C.CanonicalCharKey(name)
        if k then activeMap[k] = true end
    end

    local pool = {}
    local plans = NS:GetCharPlans()
    local sorted = R:GetSortedVerifiedList()

    for _, info in ipairs(sorted) do
        local k = C.CanonicalCharKey(info.name)
        if k and not activeMap[k] and not R:IsExcludedFromMail(info) then
            local matchesProf = false
            if profName and info.professions and info.professions[profName] then
                matchesProf = true
            end
            if not matchesProf and profName and plans[k] then
                if plans[k].p1 == profName or plans[k].p2 == profName then
                    matchesProf = true
                end
            end
            if not matchesProf and catKey then
                for _, inferred in ipairs(InferCategoriesFromVerifiedName(info.name)) do
                    if inferred == catKey then
                        matchesProf = true
                        break
                    end
                end
            end
            if matchesProf then
                table.insert(pool, info)
            end
        end
    end

    return active, pool
end
