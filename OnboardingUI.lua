local addonName, NS = ...
NS.Onboarding = {}
local OB = NS.Onboarding
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068 / OPT-5)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

OB.currentStep = 1
OB.totalSteps = 6
OB.frame = nil
OB.customFrame = nil
OB.customAltIndex = 1
OB.step2CharIndex = 1
OB.step3CharIndex = 1
OB.sharedFrame = nil
OB.sharedProfName = nil
OB.sharedCatKey = nil
OB.sharedPoolIndex = 1
OB.stepPanels = {}

local cbCounter = 0

local function ApplyBlizzardBlueBackdrop(f, bgAlpha, opts)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        local regOpts = type(opts) == "table" and opts or { kind = "window" }
        if bgAlpha ~= nil and regOpts.alpha == nil then regOpts.alpha = tonumber(bgAlpha) end
        NS.Theme:RegisterFrame(f, regOpts)
        return
    end
    local alpha = bgAlpha or 0.96
    if f.SetBackdrop then
        local ok = pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.04, 0.09, 0.19, alpha)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
        if ok then return end
    end

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.04, 0.09, 0.19, alpha)

    local edges = {
        { "TOPLEFT", "TOPRIGHT", 2, nil },
        { "BOTTOMLEFT", "BOTTOMRIGHT", 2, nil },
        { "TOPLEFT", "BOTTOMLEFT", nil, 2 },
        { "TOPRIGHT", "BOTTOMRIGHT", nil, 2 },
    }
    for _, e in ipairs(edges) do
        local line = f:CreateTexture(nil, "BORDER")
        line:SetPoint(e[1], f, e[1], 0, 0)
        line:SetPoint(e[2], f, e[2], 0, 0)
        if e[3] then line:SetHeight(e[3]) end
        if e[4] then line:SetWidth(e[4]) end
        line:SetColorTexture(0.95, 0.78, 0.18, 1.0)
    end
end

local function CreateActionButton(parent, width, height, text, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, height)
    b:SetText(text)
    b:SetScript("OnClick", function()
        local ok, err = pcall(onClick)
        if not ok then
            if NS.RecordError then NS:RecordError("OnboardingButton:" .. tostring(text or "?"), err) end
            NS:Print("|cffff4444Onboarding UI error:|r " .. tostring(err) .. " (Type |cffffd100/he bug|r to copy report)")
        end
    end)
    return b
end

local function CreateCheckbox(parent, label, getVal, setVal, tooltipText)
    cbCounter = cbCounter + 1
    local cbName = "WOWEngineOnboardCB" .. cbCounter
    local cb = CreateFrame("CheckButton", cbName, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)

    local builtInText = _G[cbName .. "Text"] or cb.Text
    if builtInText and builtInText.SetText then
        builtInText:SetText("")
    end

    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetText(label)
    cb.labelText = txt

    if tooltipText then
        cb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(label, 1.0, 0.85, 0.1)
            GameTooltip:AddLine(tooltipText, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    end

    cb:SetScript("OnClick", function(self)
        local ok, err = pcall(function()
            setVal(self:GetChecked() and true or false)
            OB:RefreshCurrentStep()
        end)
        if not ok then
            if NS.RecordError then NS:RecordError("OnboardingCheckbox", err) end
            NS:Print("|cffff4444Checkbox error:|r " .. tostring(err) .. " (Type |cffffd100/he bug|r to copy report)")
        end
    end)
    cb.Refresh = function(self)
        self:SetChecked(getVal() and true or false)
    end
    return cb
end

-- Simple 1-click cycle for the primary alt on a category row (just like v1.3.5!)
function OB:CyclePrimaryForCategory(catKey)
    NS.Roster:ScanAll(true)
    local list = NS.Roster:GetSortedVerifiedList()
    if #list == 0 then
        NS:Print("|cffff9900No verified characters scanned yet.|r Click Scan Characters in Step 1 first.")
        return
    end

    local targets = NS.Roster:GetCategoryTargets(catKey)
    local current = targets[1]
    local nextIndex = 1
    if current then
        for i, info in ipairs(list) do
            if C.IsSameCharacter(info.name, current) then
                if i < #list then
                    nextIndex = i + 1
                else
                    NS.Roster:ClearCategory(catKey)
                    OB:RefreshCurrentStep()
                    return
                end
                break
            end
        end
    end
    NS.Roster:SetPrimaryTarget(catKey, list[nextIndex].name)
    OB:RefreshCurrentStep()
end

-- Optional "+Alt" button on a category row: adds the next unassigned verified alt to that same mat
function OB:AddExtraAltToCategory(catKey)
    NS.Roster:ScanAll(true)
    local list = NS.Roster:GetSortedVerifiedList()
    if #list < 2 then
        NS:Print("|cffff9900Need at least 2 verified characters|r to assign a second alt to [" .. catKey .. "].")
        return
    end

    for _, info in ipairs(list) do
        if not NS.Roster:HasTargetInCategory(catKey, info.name) then
            NS.Roster:AddTargetToCategory(catKey, info.name, true)
            NS:Print("Added extra alt |cff00ff00" .. info.name .. "|r to [" .. catKey .. "].")
            OB:RefreshCurrentStep()
            return
        end
    end
    NS:Print("All verified characters are already assigned to [" .. catKey .. "]. Click Clear to reset.")
end

-- ==========================================
-- OPTIONAL POPUP: CUSTOM ADDITIONS PER CHARACTER (WITH CLICK-ITEM QUICK-FILL)
-- ==========================================
OB.customPage = 1
OB.pendingCustomItemID = nil
OB.exclFrame = nil
OB.exclAltIndex = 1
OB.exclPage = 1
OB.pendingExclItemID = nil
OB.compFrame = nil
OB.compMageIndex = 1
OB.compRuleMode = "mage"
OB.compPage = 1
OB.pendingCompItemID = nil
OB.repFrame = nil
OB.repCharIndex = 1
OB.repTargetAltIndex = 1
OB.pendingRepItemID = nil
OB.itemHooksInstalled = false

function OB:HideOtherStep4Popups(keepFrame)
    for _, f in ipairs({ OB.customFrame, OB.exclFrame, OB.compFrame, OB.repFrame }) do
        if f and f ~= keepFrame and f:IsShown() then
            f:Hide()
        end
    end
end

-- ERR-055: Always defer ClearCursor() to the next frame when invoked from CURSOR_CHANGED /
-- OnReceiveDrag / OnMouseUp so Blizzard's PickupContainerItem lock state machine settles cleanly
-- and never leaves bag slots permanently locked (isLocked = true).
local function SafeClearCursorDeferred(deferOnly)
    if type(ClearCursor) ~= "function" then return end
    if NS and NS.MailRouter then
        NS.MailRouter._mailSessionTouched = true
        NS.MailRouter._pendingCursorCleanup = true
    end
    local function doClearIfHeld()
        if OB._clearingCursorLock then return end
        if type(CursorHasItem) == "function" and not CursorHasItem() then
            if NS and NS.MailRouter then NS.MailRouter._pendingCursorCleanup = false end
            return
        end
        OB._clearingCursorLock = true
        pcall(ClearCursor)
        OB._clearingCursorLock = false
        if NS and NS.MailRouter and (type(CursorHasItem) ~= "function" or not CursorHasItem()) then
            NS.MailRouter._pendingCursorCleanup = false
        end
    end

    if C_Timer and C_Timer.After then
        if not deferOnly then
            doClearIfHeld()
        end
        C_Timer.After(0, doClearIfHeld)
        C_Timer.After(0.05, doClearIfHeld)
    else
        doClearIfHeld()
    end
end

function OB:PopulateCustomFromItem(itemLink, itemID, clearCursorAfter)
    local targetFrame = nil
    local mode = nil
    if OB.repFrame and OB.repFrame:IsShown() then
        targetFrame = OB.repFrame
        mode = "rep"
    elseif OB.compFrame and OB.compFrame:IsShown() then
        targetFrame = OB.compFrame
        mode = "comp"
    elseif OB.exclFrame and OB.exclFrame:IsShown() then
        targetFrame = OB.exclFrame
        mode = "excl"
    elseif OB.customFrame and OB.customFrame:IsShown() then
        targetFrame = OB.customFrame
        mode = "custom"
    end
    if not targetFrame or not targetFrame.editBox then
        if clearCursorAfter then SafeClearCursorDeferred(true) end
        return false
    end

    local name = nil
    if itemLink then
        name = C.ExtractItemName(itemLink)
        itemID = itemID or C.ExtractItemID(itemLink)
    end
    if (not name or name == "") and itemID then
        local fetched = C.GetItemInfo(itemID)
        name = C.ExtractItemName(fetched)
    end
    if not name or name == "" then
        if clearCursorAfter then SafeClearCursorDeferred(true) end
        return false
    end

    targetFrame.editBox:SetText(name)
    targetFrame.editBox:HighlightText(0, 0)
    if mode == "excl" then
        OB.pendingExclItemID = tonumber(itemID)
        if targetFrame.statusHint then
            targetFrame.statusHint:SetText("|cff00ff00Captured:|r |cffffd100" .. name .. "|r — click |cfff5a623+ Exclude|r (or press Enter) to save for this character.")
        end
    elseif mode == "comp" then
        OB.pendingCompItemID = tonumber(itemID)
        if targetFrame.statusHint then
            targetFrame.statusHint:SetText("|cff00ff00Captured:|r |cffffd100" .. name .. "|r — click |cff00aeff+ Save Rule|r (or press Enter) to tag for Mage or Bank Alt.")
        end
    elseif mode == "rep" then
        OB.pendingRepItemID = tonumber(itemID)
        if targetFrame.statusHint then
            targetFrame.statusHint:SetText("|cff00ff00Captured:|r |cffffd100" .. name .. "|r — click |cff00aeff+ Add Rep Item|r (or press Enter) to save.")
        end
    else
        OB.pendingCustomItemID = tonumber(itemID)
        if targetFrame.statusHint then
            targetFrame.statusHint:SetText("|cff00ff00Captured:|r |cffffd100" .. name .. "|r — click |cff00aeff+ Add|r (or press Enter) to save.")
        end
    end
    if clearCursorAfter then
        SafeClearCursorDeferred(true)
    end
    return true
end

local function IsAnyCustomItemPopupShown()
    return (OB.customFrame and OB.customFrame:IsShown())
        or (OB.exclFrame and OB.exclFrame:IsShown())
        or (OB.compFrame and OB.compFrame:IsShown())
        or (OB.repFrame and OB.repFrame:IsShown())
end

function OB:InstallItemClickHooks()
    if OB.itemHooksInstalled then return end
    OB.itemHooksInstalled = true

    -- 1. Left-Clicking an item in bags/bank (triggers CURSOR_CHANGED while Custom Additions or Custom Exclusions is open)
    local cursorWatch = CreateFrame("Frame")
    cursorWatch:RegisterEvent("CURSOR_CHANGED")
    cursorWatch:SetScript("OnEvent", function()
        if OB._clearingCursorLock then return end
        if not IsAnyCustomItemPopupShown() then return end
        if not GetCursorInfo then return end
        local infoType, itemID, itemLink = GetCursorInfo()
        if infoType == "item" then
            OB:PopulateCustomFromItem(itemLink, itemID, true)
        end
    end)

    -- 2. Shift-Clicking an item in bags/bank/chat/professions/Auctionator/Mastercraft
    if ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", function(link)
            if not IsAnyCustomItemPopupShown() then return end
            -- Only capture if the user isn't actively typing in chat
            if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return end
            if link and string.find(tostring(link), "Hitem:") then
                OB:PopulateCustomFromItem(link, nil, false)
            end
        end)
    end

    if HandleModifiedItemClick then
        hooksecurefunc("HandleModifiedItemClick", function(link)
            if not IsAnyCustomItemPopupShown() then return end
            if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return end
            if link and string.find(tostring(link), "Hitem:") then
                OB:PopulateCustomFromItem(link, nil, false)
            end
        end)
    end
end

function OB:OpenCustomAdditionsPopup(targetCharName)
    OB:InstallItemClickHooks()

    if not OB.customFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local cf = CreateFrame("Frame", "WOWEngineCustomAdditionsFrame", UIParent, template)
        cf:SetScript("OnHide", function() SafeClearCursorDeferred() end)
        cf:SetSize(455, 365)
        cf:SetPoint("CENTER", UIParent, "CENTER", 45, 10)
        cf:SetFrameStrata("HIGH")
        cf:SetToplevel(true)
        cf:SetClampedToScreen(true)
        cf:SetMovable(true)
        cf:EnableMouse(true)
        cf:RegisterForDrag("LeftButton")
        cf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        cf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlizzardBlueBackdrop(cf, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineCustomAdditionsFrame")
        end

        local title = cf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("|cff00aeffCustom Character Additions|r |cffffd100(Quick Add)|r")

        local closeBtn = CreateFrame("Button", nil, cf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() cf:Hide() end)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(cf, { kind = "window", closeBtn = closeBtn, titleFS = title })
        end

        local desc = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        desc:SetWidth(420)
        desc:SetJustifyH("LEFT")
        desc:SetText("Pick a character, then |cff00ff00click (or Shift-Click) any item in your bags|r to auto-fill its name — or type any keyword (e.g. Cerulean Dye, Potion, Fish) and click + Add.")

        local altLbl = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        altLbl:SetPoint("TOPLEFT", 14, -76)
        altLbl:SetText("Character:")

        local function StepCustomAlt(delta)
            local list = NS.Roster:GetSortedVerifiedList()
            if #list == 0 then return end
            OB.customAltIndex = ((OB.customAltIndex - 1 + (delta or 1)) % #list) + 1
            OB:RefreshCustomPopup()
        end

        local altPrevBtn = CreateActionButton(cf, 22, 22, "<", function() StepCustomAlt(-1) end)
        altPrevBtn:SetPoint("LEFT", altLbl, "RIGHT", 10, 0)
        cf.altPrevBtn = altPrevBtn

        local altBtn = CreateActionButton(cf, 245, 22, "Select Character", function() StepCustomAlt(1) end)
        altBtn:SetPoint("LEFT", altPrevBtn, "RIGHT", 3, 0)
        cf.altBtn = altBtn

        local altNextBtn = CreateActionButton(cf, 22, 22, ">", function() StepCustomAlt(1) end)
        altNextBtn:SetPoint("LEFT", altBtn, "RIGHT", 3, 0)
        cf.altNextBtn = altNextBtn

        local kwLbl = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        kwLbl:SetPoint("TOPLEFT", 14, -108)
        kwLbl:SetText("Item / Keyword:")

        local editBox = CreateFrame("EditBox", "WOWEngineCustomKeywordBox", cf, "InputBoxTemplate")
        editBox:SetSize(205, 22)
        editBox:SetPoint("LEFT", kwLbl, "RIGHT", 12, 0)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        editBox:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                OB.pendingCustomItemID = nil
            end
        end)

        -- Allow dropping or clicking an item directly onto the input box too
        local function HandleBoxDrop()
            if GetCursorInfo then
                local infoType, itemID, itemLink = GetCursorInfo()
                if infoType == "item" then
                    OB:PopulateCustomFromItem(itemLink, itemID, true)
                end
            end
        end
        editBox:SetScript("OnReceiveDrag", HandleBoxDrop)
        editBox:HookScript("OnMouseUp", HandleBoxDrop)
        cf.editBox = editBox

        local function DoAddCustomRule()
            local list = NS.Roster:GetSortedVerifiedList()
            if #list == 0 then
                NS:Print("|cffff9900Scan characters in Step 1 first.|r")
                return
            end
            if OB.customAltIndex > #list or OB.customAltIndex < 1 then OB.customAltIndex = 1 end
            local target = list[OB.customAltIndex].name
            local rawKw = cf.editBox:GetText() or ""
            local cleanKw = C.ExtractItemName(rawKw)
            if not cleanKw or cleanKw == "" then
                NS:Print("|cffff9900Click an item in your bags or type a keyword first|r (e.g. Cerulean Dye).")
                return
            end
            local ok, res, savedKw = NS.Roster:AddCustomRule(cleanKw, target, OB.pendingCustomItemID)
            if ok then
                cf.editBox:SetText("")
                cf.editBox:ClearFocus()
                OB.pendingCustomItemID = nil
                SafeClearCursorDeferred(true)
                if cf.statusHint then
                    if C.IsCurrentPlayer(res) then
                        cf.statusHint:SetText("|cff00aeffSaved for (You):|r '" .. tostring(savedKw) .. "' — other alts will mail this here.")
                    else
                        cf.statusHint:SetText("|cff00ff00Saved:|r '" .. tostring(savedKw) .. "' -> |cffffd100" .. tostring(res) .. "|r (ready to stage at mailbox)")
                    end
                end
                NS:Print("Added custom route: '" .. tostring(savedKw) .. "' -> |cff00ff00" .. tostring(res) .. "|r")
                OB:RefreshCustomPopup()
                OB:RefreshCurrentStep()
            end
        end

        editBox:SetScript("OnEnterPressed", function()
            DoAddCustomRule()
        end)

        local addBtn = CreateActionButton(cf, 68, 22, "+ Add", DoAddCustomRule)
        addBtn:SetPoint("LEFT", editBox, "RIGHT", 8, 0)

        local statusHint = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusHint:SetPoint("TOPLEFT", 14, -134)
        statusHint:SetWidth(425)
        statusHint:SetJustifyH("LEFT")
        statusHint:SetText("|cffaaaaaaTip: Open your bags and left-click any item to fill the box automatically.|r")
        cf.statusHint = statusHint

        local listHeader = cf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        listHeader:SetPoint("TOPLEFT", 14, -156)
        listHeader:SetText("Active Custom Additions:")

        cf.entryRows = {}
        for i = 1, 7 do
            local rowY = -178 - (i - 1) * 22
            local rowTxt = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rowTxt:SetPoint("TOPLEFT", 16, rowY - 3)
            rowTxt:SetWidth(355)
            rowTxt:SetJustifyH("LEFT")

            local delBtn = CreateActionButton(cf, 54, 18, "Remove", function()
                local realIdx = ((OB.customPage - 1) * 7) + i
                NS.Roster:RemoveCustomRuleByIndex(realIdx)
                OB:RefreshCustomPopup()
                OB:RefreshCurrentStep()
            end)
            delBtn:SetPoint("TOPRIGHT", -14, rowY)

            cf.entryRows[i] = { txt = rowTxt, delBtn = delBtn }
        end

        local prevPageBtn = CreateActionButton(cf, 60, 22, "< Prev", function()
            if OB.customPage > 1 then
                OB.customPage = OB.customPage - 1
                OB:RefreshCustomPopup()
            end
        end)
        prevPageBtn:SetPoint("BOTTOMLEFT", 14, 10)
        cf.prevPageBtn = prevPageBtn

        local nextPageBtn = CreateActionButton(cf, 60, 22, "Next >", function()
            local totalPages = math.max(1, math.ceil(#NS:GetCustomRules() / 7))
            if OB.customPage < totalPages then
                OB.customPage = OB.customPage + 1
                OB:RefreshCustomPopup()
            end
        end)
        nextPageBtn:SetPoint("LEFT", prevPageBtn, "RIGHT", 6, 0)
        cf.nextPageBtn = nextPageBtn

        local pageTxt = cf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        pageTxt:SetPoint("LEFT", nextPageBtn, "RIGHT", 10, 0)
        cf.pageTxt = pageTxt

        local doneBtn = CreateActionButton(cf, 72, 24, "Done", function()
            cf:Hide()
        end)
        doneBtn:SetPoint("BOTTOMRIGHT", -14, 10)

        local testBagsBtn = CreateActionButton(cf, 86, 24, "Test Bags", function()
            NS.MailRouter:DiagnoseCustomMatches()
        end)
        testBagsBtn:SetPoint("RIGHT", doneBtn, "LEFT", -6, 0)

        OB.customFrame = cf
    end

    -- P1: Pre-select explicitly requested character, Mailbox selected recipient, or Step 4 selected character!
    local list = NS.Roster:GetSortedVerifiedList()
    if #list > 0 then
        local wantName = targetCharName
        if (not wantName or wantName == "") and NS.MailRouter and type(NS.MailRouter.GetActiveSelectedRecipient) == "function" then
            wantName = NS.MailRouter:GetActiveSelectedRecipient()
        end
        if (not wantName or wantName == "") and OB.frame and OB.frame:IsShown() and OB.currentStep == 4 then
            local s4 = list[OB.step3CharIndex]
            if s4 and s4.name then wantName = s4.name end
        end
        local matchedIdx = nil
        if wantName and wantName ~= "" then
            for i, info in ipairs(list) do
                if C.IsSameCharacter(info.name, wantName) then
                    matchedIdx = i
                    break
                end
            end
        end
        if matchedIdx then
            OB.customAltIndex = matchedIdx
        else
            local curEntry = list[OB.customAltIndex]
            if (not curEntry) or C.IsCurrentPlayer(curEntry.name) then
                for i, info in ipairs(list) do
                    if not C.IsCurrentPlayer(info.name) then
                        OB.customAltIndex = i
                        break
                    end
                end
            end
        end
    end

    OB:HideOtherStep4Popups(OB.customFrame)

    OB:RefreshCustomPopup()
    OB.customFrame:Show()
    OB.customFrame:Raise()
end

function OB:RefreshCustomPopup()
    local cf = OB.customFrame
    if not cf then return end

    local list = NS.Roster:GetSortedVerifiedList()
    if #list > 0 then
        if OB.customAltIndex < 1 or OB.customAltIndex > #list then
            OB.customAltIndex = 1
        end
        local name = list[OB.customAltIndex].name
        local tag = C.IsCurrentPlayer(name) and " (You)" or ""
        cf.altBtn:SetText("|cff00ff00" .. name .. "|r" .. tag)
    else
        cf.altBtn:SetText("|cffaaaaaaNo characters scanned|r")
    end

    local custom = NS:GetCustomRules()
    local perPage = 7
    local totalPages = math.max(1, math.ceil(#custom / perPage))
    if OB.customPage > totalPages then OB.customPage = totalPages end
    if OB.customPage < 1 then OB.customPage = 1 end

    for i = 1, perPage do
        local row = cf.entryRows[i]
        local realIdx = ((OB.customPage - 1) * perPage) + i
        local entry = custom[realIdx]
        if entry then
            row.txt:SetText(string.format("%d. '|cffffd100%s|r' -> |cff00ff00%s|r", realIdx, entry.keyword or "?", entry.target or "?"))
            row.txt:Show()
            row.delBtn:Show()
        else
            if i == 1 and #custom == 0 then
                row.txt:SetText("|cff888888No custom additions yet. Click an item in your bags or type above.|r")
                row.txt:Show()
            else
                row.txt:Hide()
            end
            row.delBtn:Hide()
        end
    end

    if cf.prevPageBtn then
        if OB.customPage > 1 then cf.prevPageBtn:Enable() else cf.prevPageBtn:Disable() end
    end
    if cf.nextPageBtn then
        if OB.customPage < totalPages then cf.nextPageBtn:Enable() else cf.nextPageBtn:Disable() end
    end
    if cf.pageTxt then
        cf.pageTxt:SetText(string.format("Page %d/%d (%d total)", OB.customPage, totalPages, #custom))
    end
end

-- ==========================================
-- FU-047 POPUP: PER-CHARACTER CUSTOM ITEM EXCLUSIONS (WITH CLICK/SHIFT-CLICK/DRAG-DROP)
-- ==========================================
function OB:OpenCustomExclusionsPopup(charNameOpt)
    OB:InstallItemClickHooks()

    if not OB.exclFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local ef = CreateFrame("Frame", "WOWEngineCustomExclusionsFrame", UIParent, template)
        ef:SetScript("OnHide", function() SafeClearCursorDeferred(true) end)
        ef:SetSize(465, 375)
        ef:SetPoint("CENTER", UIParent, "CENTER", 45, 10)
        ef:SetFrameStrata("HIGH")
        ef:SetToplevel(true)
        ef:SetClampedToScreen(true)
        ef:SetMovable(true)
        ef:EnableMouse(true)
        ef:RegisterForDrag("LeftButton")
        ef:SetScript("OnDragStart", function(self) self:StartMoving() end)
        ef:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlizzardBlueBackdrop(ef, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineCustomExclusionsFrame")
        end

        local title = ef:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("|cff00aeffCustom Character Exclusions|r |cfff5a623(Keep on Char)|r")

        local closeBtn = CreateFrame("Button", nil, ef, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() ef:Hide() end)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(ef, { kind = "window", closeBtn = closeBtn, titleFS = title })
        end

        local desc = ef:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        desc:SetWidth(430)
        desc:SetJustifyH("LEFT")
        desc:SetText("Items added here will |cffffd100NEVER|r be staged or mailed away from the selected character. Click, Shift-Click, drag an item onto the box, or type a keyword.")

        local altLbl = ef:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        altLbl:SetPoint("TOPLEFT", 14, -78)
        altLbl:SetText("Character:")

        local function StepExclAlt(delta)
            local list = NS.Roster:GetSortedVerifiedList()
            if #list == 0 then return end
            OB.exclAltIndex = ((OB.exclAltIndex - 1 + (delta or 1)) % #list) + 1
            OB.exclPage = 1
            OB:RefreshCustomExclusionsPopup()
        end

        local altPrevBtn = CreateActionButton(ef, 22, 22, "<", function() StepExclAlt(-1) end)
        altPrevBtn:SetPoint("LEFT", altLbl, "RIGHT", 10, 0)
        ef.altPrevBtn = altPrevBtn

        local altBtn = CreateActionButton(ef, 255, 22, "Select Character", function() StepExclAlt(1) end)
        altBtn:SetPoint("LEFT", altPrevBtn, "RIGHT", 3, 0)
        ef.altBtn = altBtn

        local altNextBtn = CreateActionButton(ef, 22, 22, ">", function() StepExclAlt(1) end)
        altNextBtn:SetPoint("LEFT", altBtn, "RIGHT", 3, 0)
        ef.altNextBtn = altNextBtn

        local kwLbl = ef:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        kwLbl:SetPoint("TOPLEFT", 14, -110)
        kwLbl:SetText("Exclude Item:")

        local editBox = CreateFrame("EditBox", "WOWEngineCustomExclusionBox", ef, "InputBoxTemplate")
        editBox:SetSize(210, 22)
        editBox:SetPoint("LEFT", kwLbl, "RIGHT", 12, 0)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        editBox:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                OB.pendingExclItemID = nil
            end
        end)

        local function HandleExclDrop()
            if GetCursorInfo then
                local infoType, itemID, itemLink = GetCursorInfo()
                if infoType == "item" then
                    OB:PopulateCustomFromItem(itemLink, itemID, true)
                end
            end
        end
        editBox:SetScript("OnReceiveDrag", HandleExclDrop)
        editBox:HookScript("OnMouseUp", HandleExclDrop)
        ef.editBox = editBox

        local function DoAddExclusion()
            local list = NS.Roster:GetSortedVerifiedList()
            local target = nil
            if #list > 0 then
                if OB.exclAltIndex > #list or OB.exclAltIndex < 1 then OB.exclAltIndex = 1 end
                target = list[OB.exclAltIndex] and list[OB.exclAltIndex].name or nil
            end
            target = target or (C and C.GetPlayerName and C.GetPlayerName())
            if not target or target == "" then
                NS:Print("|cffff9900Scan characters in Step 1 first.|r")
                return
            end
            local rawKw = ef.editBox:GetText() or ""
            local cleanKw = (C and C.ResolveCleanItemName and C.ResolveCleanItemName(rawKw)) or C.ExtractItemName(rawKw)
            if not cleanKw or cleanKw == "" then
                NS:Print("|cffff9900Click/drag an item from your bags or type a keyword first|r (e.g. Healing Potion).")
                return
            end
            local exclItemID = OB.pendingExclItemID
            local ok, resChar, savedKw = NS.Roster:AddCustomExclusion(cleanKw, target, exclItemID)
            if ok then
                ef.editBox:SetText("")
                ef.editBox:ClearFocus()
                OB.pendingExclItemID = nil
                SafeClearCursorDeferred(true)
                if NS and NS.MailRouter and type(NS.MailRouter.DetachExcludedItemFromMail) == "function"
                    and C and type(C.IsCurrentPlayer) == "function" and C.IsCurrentPlayer(resChar) then
                    NS.MailRouter:DetachExcludedItemFromMail(exclItemID, savedKw)
                end
                if ef.statusHint then
                    ef.statusHint:SetText("|cff00ff00Excluded for " .. tostring(resChar) .. ":|r '" .. tostring(savedKw) .. "' (persisted across /reload)")
                end
                NS:Print("Added custom exclusion for |cffffd100" .. tostring(resChar) .. "|r: '|cff00ff00" .. tostring(savedKw) .. "|r'")
                OB:RefreshCustomExclusionsPopup()
                OB:RefreshCurrentStep()
            end
        end

        editBox:SetScript("OnEnterPressed", function()
            DoAddExclusion()
        end)

        local addBtn = CreateActionButton(ef, 78, 22, "+ Exclude", DoAddExclusion)
        addBtn:SetPoint("LEFT", editBox, "RIGHT", 8, 0)

        local statusHint = ef:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusHint:SetPoint("TOPLEFT", 14, -136)
        statusHint:SetWidth(435)
        statusHint:SetJustifyH("LEFT")
        statusHint:SetText("|cffaaaaaaTip: Open your bags and click, Shift-Click, or drag any item to exclude it for this character.|r")
        ef.statusHint = statusHint

        local listHeader = ef:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        listHeader:SetPoint("TOPLEFT", 14, -160)
        listHeader:SetText("Excluded Items for Selected Character:")
        ef.listHeader = listHeader

        ef.entryRows = {}
        for i = 1, 7 do
            local rowY = -182 - (i - 1) * 22
            local rowTxt = ef:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rowTxt:SetPoint("TOPLEFT", 16, rowY - 3)
            rowTxt:SetWidth(365)
            rowTxt:SetJustifyH("LEFT")

            local delBtn = CreateActionButton(ef, 58, 18, "Remove", function()
                local list = NS.Roster:GetSortedVerifiedList()
                local target = (list[OB.exclAltIndex] and list[OB.exclAltIndex].name) or (C and C.GetPlayerName and C.GetPlayerName())
                local realIdx = ((OB.exclPage - 1) * 7) + i
                if target then
                    NS.Roster:RemoveCustomExclusionByIndex(target, realIdx)
                end
                OB:RefreshCustomExclusionsPopup()
                OB:RefreshCurrentStep()
            end)
            delBtn:SetPoint("TOPRIGHT", -14, rowY)

            ef.entryRows[i] = { txt = rowTxt, delBtn = delBtn }
        end

        local prevPageBtn = CreateActionButton(ef, 60, 22, "< Prev", function()
            if OB.exclPage > 1 then
                OB.exclPage = OB.exclPage - 1
                OB:RefreshCustomExclusionsPopup()
            end
        end)
        prevPageBtn:SetPoint("BOTTOMLEFT", 14, 10)
        ef.prevPageBtn = prevPageBtn

        local nextPageBtn = CreateActionButton(ef, 60, 22, "Next >", function()
            local list = NS.Roster:GetSortedVerifiedList()
            local target = (list[OB.exclAltIndex] and list[OB.exclAltIndex].name) or (C and C.GetPlayerName and C.GetPlayerName())
            local excl = NS.Roster:GetCustomExclusionsForChar(target)
            local totalPages = math.max(1, math.ceil(#excl / 7))
            if OB.exclPage < totalPages then
                OB.exclPage = OB.exclPage + 1
                OB:RefreshCustomExclusionsPopup()
            end
        end)
        nextPageBtn:SetPoint("LEFT", prevPageBtn, "RIGHT", 6, 0)
        ef.nextPageBtn = nextPageBtn

        local pageTxt = ef:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        pageTxt:SetPoint("LEFT", nextPageBtn, "RIGHT", 10, 0)
        ef.pageTxt = pageTxt

        local doneBtn = CreateActionButton(ef, 72, 24, "Done", function()
            ef:Hide()
        end)
        doneBtn:SetPoint("BOTTOMRIGHT", -14, 10)

        local testBagsBtn = CreateActionButton(ef, 86, 24, "Test Bags", function()
            local list = NS.Roster:GetSortedVerifiedList()
            local target = (list[OB.exclAltIndex] and list[OB.exclAltIndex].name) or (C and C.GetPlayerName and C.GetPlayerName())
            if NS.MailRouter and NS.MailRouter.DiagnoseCustomExclusions then
                NS.MailRouter:DiagnoseCustomExclusions(target)
            end
        end)
        testBagsBtn:SetPoint("RIGHT", doneBtn, "LEFT", -6, 0)

        OB.exclFrame = ef
    end

    -- Sync character selector to requested charName or Step 4's currently selected character
    local list = NS.Roster:GetSortedVerifiedList()
    if #list > 0 then
        local desired = charNameOpt
        if (not desired or desired == "") and list[OB.step3CharIndex] then
            desired = list[OB.step3CharIndex].name
        end
        local matchedIdx = nil
        if desired and desired ~= "" then
            for i, info in ipairs(list) do
                if C.IsSameCharacter(info.name, desired) then
                    matchedIdx = i
                    break
                end
            end
        end
        if matchedIdx then
            OB.exclAltIndex = matchedIdx
        elseif OB.exclAltIndex < 1 or OB.exclAltIndex > #list then
            OB.exclAltIndex = 1
        end
    end
    OB.exclPage = 1

    OB:HideOtherStep4Popups(OB.exclFrame)

    OB:RefreshCustomExclusionsPopup()
    OB.exclFrame:Show()
    OB.exclFrame:Raise()
end

function OB:RefreshCustomExclusionsPopup()
    local ef = OB.exclFrame
    if not ef then return end

    local list = NS.Roster:GetSortedVerifiedList()
    local targetName = nil
    if #list > 0 then
        if OB.exclAltIndex < 1 or OB.exclAltIndex > #list then
            OB.exclAltIndex = 1
        end
        targetName = list[OB.exclAltIndex].name
        local tag = C.IsCurrentPlayer(targetName) and " (You)" or ""
        ef.altBtn:SetText("|cff00ff00" .. targetName .. "|r" .. tag)
    else
        targetName = C and C.GetPlayerName and C.GetPlayerName() or nil
        ef.altBtn:SetText(targetName and ("|cff00ff00" .. targetName .. "|r (You)") or "|cffaaaaaaNo characters scanned|r")
    end

    if ef.listHeader then
        ef.listHeader:SetText("Excluded Items for |cffffd100" .. tostring(targetName or "Character") .. "|r:")
    end

    local excl = NS.Roster:GetCustomExclusionsForChar(targetName)
    local perPage = 7
    local totalPages = math.max(1, math.ceil(#excl / perPage))
    if OB.exclPage > totalPages then OB.exclPage = totalPages end
    if OB.exclPage < 1 then OB.exclPage = 1 end

    for i = 1, perPage do
        local row = ef.entryRows[i]
        local realIdx = ((OB.exclPage - 1) * perPage) + i
        local entry = excl[realIdx]
        if entry then
            local idTag = entry.itemID and (" |cff888888(#" .. tostring(entry.itemID) .. ")|r") or ""
            row.txt:SetText(string.format("%d. '|cffffd100%s|r'%s — |cfff5a623Keep on %s|r",
                realIdx, tostring(entry.keyword or "?"), idTag, tostring(targetName or "Char")))
            row.txt:Show()
            row.delBtn:Show()
        else
            if i == 1 and #excl == 0 then
                row.txt:SetText("|cff888888No excluded items for this character yet. Click an item or type above.|r")
                row.txt:Show()
            else
                row.txt:Hide()
            end
            row.delBtn:Hide()
        end
    end

    if ef.prevPageBtn then
        if OB.exclPage > 1 then ef.prevPageBtn:Enable() else ef.prevPageBtn:Disable() end
    end
    if ef.nextPageBtn then
        if OB.exclPage < totalPages then ef.nextPageBtn:Enable() else ef.nextPageBtn:Disable() end
    end
    if ef.pageTxt then
        ef.pageTxt:SetText(string.format("Page %d/%d (%d total)", OB.exclPage, totalPages, #excl))
    end
end

-- ==========================================
-- FU-049 POPUP: COMPREHENSION SCROLL MAIL ROUTING (CHOSEN MAGE OR BANK ALT)
-- ==========================================
function OB:OpenComprehensionPopup()
    OB:InstallItemClickHooks()

    if not OB.compFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local cf = CreateFrame("Frame", "WOWEngineComprehensionFrame", UIParent, template)
        cf:SetSize(514, 438)
        cf:SetScript("OnHide", function() SafeClearCursorDeferred() end)
        cf:SetPoint("CENTER", UIParent, "CENTER", 45, 10)
        cf:SetFrameStrata("HIGH")
        cf:SetToplevel(true)
        cf:SetClampedToScreen(true)
        cf:SetMovable(true)
        cf:EnableMouse(true)
        cf:RegisterForDrag("LeftButton")
        cf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        cf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlizzardBlueBackdrop(cf, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineComprehensionFrame")
        end

        local title = cf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("|cff00aeffComprehension Scrolls|r |cfff5a623(Mage / Bank Alt)|r")

        local closeBtn = CreateFrame("Button", nil, cf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() cf:Hide() end)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(cf, { kind = "window", closeBtn = closeBtn, titleFS = title })
        end

        local desc = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        desc:SetWidth(454)
        desc:SetJustifyH("LEFT")
        desc:SetText("Route undeciphered WoW: Forever Comprehension scrolls (|cffffd100Scroll: ...|r) to a chosen |cff69ccf0Mage|r to decipher or to your |cfff5a623Bank Alt|r. Persists across /reload.")

        -- Default Route Mode Row
        local defLbl = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        defLbl:SetPoint("TOPLEFT", 14, -76)
        defLbl:SetText("Default Route:")

        local defModeBtn = CreateActionButton(cf, 146, 22, "Mode: Bank Alt", function()
            local cfg = NS:GetComprehensionConfig()
            local cur = cfg.defaultMode or "bankalt"
            local nextMode = (cur == "mage" and "bankalt") or (cur == "bankalt" and "none") or "mage"
            local mages = NS.Roster:GetVerifiedMages()
            local pickMage = cfg.defaultMage or (#mages > 0 and mages[1].name or nil)
            NS.Roster:SetComprehensionDefaultRoute(nextMode, pickMage)
            OB:RefreshComprehensionPopup()
            OB:RefreshCurrentStep()
        end)
        defModeBtn:SetPoint("LEFT", defLbl, "RIGHT", 8, 0)
        cf.defModeBtn = defModeBtn

        local function StepCompMage(delta)
            local mages = NS.Roster:GetVerifiedMages()
            if #mages == 0 then return end
            OB.compMageIndex = ((OB.compMageIndex - 1 + (delta or 1)) % #mages) + 1
            local chosen = mages[OB.compMageIndex] and mages[OB.compMageIndex].name
            local cfg = NS:GetComprehensionConfig()
            if chosen then
                cfg.defaultMage = chosen
            end
            OB:RefreshComprehensionPopup()
            OB:RefreshCurrentStep()
        end

        local magePrevBtn = CreateActionButton(cf, 22, 22, "<", function() StepCompMage(-1) end)
        magePrevBtn:SetPoint("LEFT", defModeBtn, "RIGHT", 8, 0)
        cf.magePrevBtn = magePrevBtn

        local mageBtn = CreateActionButton(cf, 168, 22, "Select Mage", function() StepCompMage(1) end)
        mageBtn:SetPoint("LEFT", magePrevBtn, "RIGHT", 3, 0)
        cf.mageBtn = mageBtn

        local mageNextBtn = CreateActionButton(cf, 22, 22, ">", function() StepCompMage(1) end)
        mageNextBtn:SetPoint("LEFT", mageBtn, "RIGHT", 3, 0)
        cf.mageNextBtn = mageNextBtn

        -- P1: Scroll Rule by Comprehension Level Row (y = -108)
        local lvlLbl = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        lvlLbl:SetPoint("TOPLEFT", 14, -108)
        lvlLbl:SetText("Comp Level:")

        local lvlModeBtn = CreateActionButton(cf, 146, 22, "Level Rule: Off", function()
            local curMode, curMax, curOver = NS.Roster:GetComprehensionLevelRule()
            local nextMode = (curMode == "off" and "auto") or (curMode == "auto" and "threshold") or "off"
            NS.Roster:SetComprehensionLevelRule(nextMode, curMax, curOver)
            OB:RefreshComprehensionPopup()
            OB:RefreshCurrentStep()
        end)
        lvlModeBtn:SetPoint("LEFT", lvlLbl, "RIGHT", 8, 0)
        cf.lvlModeBtn = lvlModeBtn

        local lvlDecBtn = CreateActionButton(cf, 22, 22, "-", function()
            local curMode, curMax, curOver = NS.Roster:GetComprehensionLevelRule()
            NS.Roster:SetComprehensionLevelRule(curMode, math.max(25, (curMax or 150) - 25), curOver)
            OB:RefreshComprehensionPopup()
            OB:RefreshCurrentStep()
        end)
        lvlDecBtn:SetPoint("LEFT", lvlModeBtn, "RIGHT", 6, 0)
        cf.lvlDecBtn = lvlDecBtn

        local lvlValBtn = CreateActionButton(cf, 68, 22, "<= 150", function()
            local curMode, curMax, curOver = NS.Roster:GetComprehensionLevelRule()
            local nextVal = ((curMax or 150) >= 300) and 50 or ((curMax or 150) + 25)
            NS.Roster:SetComprehensionLevelRule("threshold", nextVal, curOver)
            OB:RefreshComprehensionPopup()
            OB:RefreshCurrentStep()
        end)
        lvlValBtn:SetPoint("LEFT", lvlDecBtn, "RIGHT", 2, 0)
        cf.lvlValBtn = lvlValBtn

        local lvlIncBtn = CreateActionButton(cf, 22, 22, "+", function()
            local curMode, curMax, curOver = NS.Roster:GetComprehensionLevelRule()
            NS.Roster:SetComprehensionLevelRule(curMode, math.min(300, (curMax or 150) + 25), curOver)
            OB:RefreshComprehensionPopup()
            OB:RefreshCurrentStep()
        end)
        lvlIncBtn:SetPoint("LEFT", lvlValBtn, "RIGHT", 2, 0)
        cf.lvlIncBtn = lvlIncBtn

        local overflowBtn = CreateActionButton(cf, 126, 22, "High: Bank Alt", function()
            local curMode, curMax, curOver = NS.Roster:GetComprehensionLevelRule()
            local nextOver = (curOver == "bankalt") and "keep" or "bankalt"
            NS.Roster:SetComprehensionLevelRule(curMode, curMax, nextOver)
            OB:RefreshComprehensionPopup()
            OB:RefreshCurrentStep()
        end)
        overflowBtn:SetPoint("LEFT", lvlIncBtn, "RIGHT", 6, 0)
        cf.overflowBtn = overflowBtn

        -- Per-Scroll Override Row
        local ovLbl = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        ovLbl:SetPoint("TOPLEFT", 14, -140)
        ovLbl:SetText("Scroll Rule:")

        local editBox = CreateFrame("EditBox", "WOWEngineComprehensionScrollBox", cf, "InputBoxTemplate")
        editBox:SetSize(172, 22)
        editBox:SetPoint("LEFT", ovLbl, "RIGHT", 8, 0)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        editBox:SetScript("OnTextChanged", function(self, userInput)
            if userInput then OB.pendingCompItemID = nil end
        end)
        local function HandleCompDrop()
            if GetCursorInfo then
                local infoType, itemID, itemLink = GetCursorInfo()
                if infoType == "item" then
                    OB:PopulateCustomFromItem(itemLink, itemID, true)
                end
            end
        end
        editBox:SetScript("OnReceiveDrag", HandleCompDrop)
        editBox:HookScript("OnMouseUp", HandleCompDrop)
        cf.editBox = editBox

        local ruleModeBtn = CreateActionButton(cf, 92, 22, "-> Mage", function()
            OB.compRuleMode = (OB.compRuleMode == "mage") and "bankalt" or "mage"
            OB:RefreshComprehensionPopup()
        end)
        ruleModeBtn:SetPoint("LEFT", editBox, "RIGHT", 6, 0)
        cf.ruleModeBtn = ruleModeBtn

        local function DoSaveScrollRule()
            local raw = cf.editBox:GetText() or ""
            local clean = (C and C.ResolveCleanItemName and C.ResolveCleanItemName(raw)) or C.ExtractItemName(raw)
            if not clean or clean == "" then
                NS:Print("|cffff9900Click/drag a Comprehension scroll or type a scroll name first|r (e.g. Scroll: KWYJIBO).")
                return
            end
            local mages = NS.Roster:GetVerifiedMages()
            local mageTarget = (mages[OB.compMageIndex] and mages[OB.compMageIndex].name) or NS:GetComprehensionConfig().defaultMage
            local ok, res, savedLabel, savedMode, savedTarget = NS.Roster:SetComprehensionScrollRule(clean, OB.compRuleMode, mageTarget, OB.pendingCompItemID)
            if ok then
                cf.editBox:SetText("")
                cf.editBox:ClearFocus()
                OB.pendingCompItemID = nil
                SafeClearCursorDeferred(true)
                if cf.statusHint then
                    local destTxt = (savedMode == "mage") and ("|cff69ccf0Mage: " .. tostring(savedTarget) .. "|r") or "|cfff5a623Bank Alt|r"
                    cf.statusHint:SetText("|cff00ff00Saved:|r '" .. tostring(savedLabel) .. "' -> " .. destTxt)
                end
                OB:RefreshComprehensionPopup()
                OB:RefreshCurrentStep()
            else
                NS:Print("|cffff9900Could not save scroll rule:|r " .. tostring(res))
            end
        end

        editBox:SetScript("OnEnterPressed", DoSaveScrollRule)

        local saveRuleBtn = CreateActionButton(cf, 84, 22, "+ Save Rule", DoSaveScrollRule)
        saveRuleBtn:SetPoint("LEFT", ruleModeBtn, "RIGHT", 6, 0)

        local statusHint = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusHint:SetPoint("TOPLEFT", 14, -168)
        statusHint:SetWidth(476)
        statusHint:SetJustifyH("LEFT")
        statusHint:SetText("|cffaaaaaaTip: Set Comp Level to Auto (Mage >= Req) or Max <= Skill, or click/drag a scroll for a per-scroll rule.|r")
        cf.statusHint = statusHint

        local listHeader = cf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        listHeader:SetPoint("TOPLEFT", 14, -194)
        listHeader:SetText("Per-Scroll Overrides (overrides Default & Level Rule):")

        cf.entryRows = {}
        for i = 1, 7 do
            local rowY = -216 - (i - 1) * 24
            local rowTxt = cf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            rowTxt:SetPoint("TOPLEFT", 16, rowY - 3)
            rowTxt:SetWidth(382)
            rowTxt:SetJustifyH("LEFT")

            local delBtn = CreateActionButton(cf, 58, 18, "Remove", function()
                local rules = NS.Roster:GetComprehensionScrollOverrides()
                local realIdx = ((OB.compPage - 1) * 7) + i
                local entry = rules[realIdx]
                if entry and entry.key then
                    NS.Roster:RemoveComprehensionScrollRule(entry.key)
                    OB:RefreshComprehensionPopup()
                    OB:RefreshCurrentStep()
                end
            end)
            delBtn:SetPoint("TOPRIGHT", -14, rowY)

            cf.entryRows[i] = { txt = rowTxt, delBtn = delBtn }
        end

        local prevPageBtn = CreateActionButton(cf, 60, 22, "< Prev", function()
            if OB.compPage > 1 then
                OB.compPage = OB.compPage - 1
                OB:RefreshComprehensionPopup()
            end
        end)
        prevPageBtn:SetPoint("BOTTOMLEFT", 14, 10)
        cf.prevPageBtn = prevPageBtn

        local nextPageBtn = CreateActionButton(cf, 60, 22, "Next >", function()
            local rules = NS.Roster:GetComprehensionScrollOverrides()
            local totalPages = math.max(1, math.ceil(#rules / 7))
            if OB.compPage < totalPages then
                OB.compPage = OB.compPage + 1
                OB:RefreshComprehensionPopup()
            end
        end)
        nextPageBtn:SetPoint("LEFT", prevPageBtn, "RIGHT", 6, 0)
        cf.nextPageBtn = nextPageBtn

        local pageTxt = cf:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        pageTxt:SetPoint("LEFT", nextPageBtn, "RIGHT", 10, 0)
        cf.pageTxt = pageTxt

        local doneBtn = CreateActionButton(cf, 72, 24, "Done", function() cf:Hide() end)
        doneBtn:SetPoint("BOTTOMRIGHT", -14, 10)

        OB.compFrame = cf
    end

    -- Align Mage index to saved defaultMage
    local mages = NS.Roster:GetVerifiedMages()
    local cfg = NS:GetComprehensionConfig()
    if #mages > 0 then
        local foundIdx = nil
        if cfg.defaultMage then
            for i, m in ipairs(mages) do
                if C.IsSameCharacter(m.name, cfg.defaultMage) then foundIdx = i break end
            end
        end
        OB.compMageIndex = foundIdx or 1
    else
        OB.compRuleMode = "bankalt"
    end

    OB:HideOtherStep4Popups(OB.compFrame)
    OB:RefreshComprehensionPopup()
    OB.compFrame:Show()
    OB.compFrame:Raise()
end

function OB:RefreshComprehensionPopup()
    local cf = OB.compFrame
    if not cf then return end

    local cfg = NS:GetComprehensionConfig()
    local defMode, defTarget = NS.Roster:GetComprehensionDefaultRoute()
    if defMode == "mage" then
        cf.defModeBtn:SetText("|cff69ccf0Mode: Chosen Mage|r")
    elseif defMode == "bankalt" then
        cf.defModeBtn:SetText("|cfff5a623Mode: Bank Alt|r")
    else
        cf.defModeBtn:SetText("|cffaaaaaaMode: Off|r")
    end

    local mages = NS.Roster:GetVerifiedMages()
    if #mages > 0 then
        if OB.compMageIndex < 1 or OB.compMageIndex > #mages then OB.compMageIndex = 1 end
        local mName = mages[OB.compMageIndex].name
        local mComp = (NS.Roster.GetCharacterComprehensionSkill) and NS.Roster:GetCharacterComprehensionSkill(mName) or 0
        local compTag = (mComp > 0) and (" (" .. tostring(mComp) .. ")") or ""
        local tag = C.IsCurrentPlayer(mName) and " (You)" or ""
        cf.mageBtn:SetText("|cff69ccf0" .. mName .. "|r" .. compTag .. tag)
        cf.magePrevBtn:Enable()
        cf.mageNextBtn:Enable()
    else
        cf.mageBtn:SetText("|cff888888No Verified Mage|r")
        cf.magePrevBtn:Disable()
        cf.mageNextBtn:Disable()
    end

    if cf.lvlModeBtn and NS.Roster and NS.Roster.GetComprehensionLevelRule then
        local lvlMode, maxSkill, overflowMode = NS.Roster:GetComprehensionLevelRule()
        if lvlMode == "auto" then
            cf.lvlModeBtn:SetText("|cff00ff00Level: Auto (Mage>=Req)|r")
        elseif lvlMode == "threshold" then
            cf.lvlModeBtn:SetText("|cff69ccf0Level: Max Req <= X|r")
        else
            cf.lvlModeBtn:SetText("|cffaaaaaaLevel Rule: Off|r")
        end
        if cf.lvlValBtn then
            cf.lvlValBtn:SetText("<= " .. tostring(maxSkill or 150))
            if lvlMode == "threshold" then cf.lvlValBtn:Enable() else cf.lvlValBtn:Disable() end
        end
        if cf.lvlDecBtn then
            if lvlMode == "threshold" then cf.lvlDecBtn:Enable() else cf.lvlDecBtn:Disable() end
        end
        if cf.lvlIncBtn then
            if lvlMode == "threshold" then cf.lvlIncBtn:Enable() else cf.lvlIncBtn:Disable() end
        end
        if cf.overflowBtn then
            cf.overflowBtn:SetText((overflowMode == "keep") and "|cffffd100High: Keep Self|r" or "|cfff5a623High: Bank Alt|r")
            if lvlMode ~= "off" then cf.overflowBtn:Enable() else cf.overflowBtn:Disable() end
        end
    end

    if OB.compRuleMode == "mage" then
        cf.ruleModeBtn:SetText("|cff69ccf0-> Mage|r")
    else
        cf.ruleModeBtn:SetText("|cfff5a623-> Bank Alt|r")
    end

    local rules = NS.Roster:GetComprehensionScrollOverrides()
    local perPage = 7
    local totalPages = math.max(1, math.ceil(#rules / perPage))
    if OB.compPage > totalPages then OB.compPage = totalPages end
    if OB.compPage < 1 then OB.compPage = 1 end

    for i = 1, perPage do
        local row = cf.entryRows[i]
        local realIdx = ((OB.compPage - 1) * perPage) + i
        local entry = rules[realIdx]
        if entry then
            local destStr = (entry.mode == "mage")
                and ("|cff69ccf0Mage: " .. tostring(entry.target or "?") .. "|r")
                or "|cfff5a623Bank Alt|r"
            row.txt:SetText(string.format("%d. '|cffffd100%s|r' -> %s", realIdx, tostring(entry.label or entry.key or "?"), destStr))
            row.txt:Show()
            row.delBtn:Show()
        else
            if i == 1 and #rules == 0 then
                local fallbackTxt = (defMode == "mage" and defTarget) and ("Mage: " .. defTarget)
                    or (defMode == "bankalt" and ("Bank Alt" .. (defTarget and (" (" .. defTarget .. ")") or "")))
                    or "Off"
                row.txt:SetText("|cff888888No per-scroll overrides yet. All Comprehension scrolls use Default (" .. tostring(fallbackTxt) .. ").|r")
                row.txt:Show()
            else
                row.txt:Hide()
            end
            row.delBtn:Hide()
        end
    end

    if cf.prevPageBtn then
        if OB.compPage > 1 then cf.prevPageBtn:Enable() else cf.prevPageBtn:Disable() end
    end
    if cf.nextPageBtn then
        if OB.compPage < totalPages then cf.nextPageBtn:Enable() else cf.nextPageBtn:Disable() end
    end
    if cf.pageTxt then
        cf.pageTxt:SetText(string.format("Page %d/%d (%d override%s)", OB.compPage, totalPages, #rules, #rules == 1 and "" or "s"))
    end
end

-- ==========================================
-- FU-050 POPUP: PER-CHARACTER REPUTATION CONFIG (BOE REP GENERATOR ROUTING)
-- ==========================================
function OB:OpenRepConfigPopup(charNameOpt)
    OB:InstallItemClickHooks()

    if not OB.repFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local rf = CreateFrame("Frame", "WOWEngineRepConfigFrame", UIParent, template)
        rf:SetScript("OnHide", function() SafeClearCursorDeferred(true) end)
        rf:SetSize(526, 448)
        rf:SetPoint("CENTER", UIParent, "CENTER", 45, 10)
        rf:SetFrameStrata("HIGH")
        rf:SetToplevel(true)
        rf:SetClampedToScreen(true)
        rf:SetMovable(true)
        rf:EnableMouse(true)
        rf:RegisterForDrag("LeftButton")
        rf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        rf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlizzardBlueBackdrop(rf, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineRepConfigFrame")
        end

        local title = rf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("|cff00aeffCharacter Reputation Routing|r |cfff5a623(BoE Rep Items)|r")

        local closeBtn = CreateFrame("Button", nil, rf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() rf:Hide() end)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(rf, { kind = "window", closeBtn = closeBtn, titleFS = title })
        end

        local desc = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        desc:SetWidth(494)
        desc:SetJustifyH("LEFT")
        desc:SetText("Configure per character where Bind on Equip (BoE) reputation turn-in items route (Active Char, Chosen Alt, or Bank Alt). Persists across /reload.")

        local function GetSelectedRepChar()
            local list = NS.Roster:GetSortedVerifiedList()
            if #list > 0 then
                if OB.repCharIndex < 1 or OB.repCharIndex > #list then OB.repCharIndex = 1 end
                return list[OB.repCharIndex] and list[OB.repCharIndex].name
            end
            return C and C.GetPlayerName and C.GetPlayerName() or "Player"
        end

        local function GetSelectedRepTargetAlt()
            local list = NS.Roster:GetSortedVerifiedList()
            if #list > 0 then
                if OB.repTargetAltIndex < 1 or OB.repTargetAltIndex > #list then OB.repTargetAltIndex = 1 end
                return list[OB.repTargetAltIndex] and list[OB.repTargetAltIndex].name
            end
            return nil
        end

        -- Row 1: Active Character Selector + Enabled Toggle
        local chLbl = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        chLbl:SetPoint("TOPLEFT", 14, -74)
        chLbl:SetText("Character:")

        local function StepRepChar(delta)
            local list = NS.Roster:GetSortedVerifiedList()
            if #list == 0 then return end
            OB.repCharIndex = ((OB.repCharIndex - 1 + (delta or 1)) % #list) + 1
            OB:RefreshRepConfigPopup()
        end

        local chPrev = CreateActionButton(rf, 22, 22, "<", function() StepRepChar(-1) end)
        chPrev:SetPoint("LEFT", chLbl, "RIGHT", 8, 0)
        local chBtn = CreateActionButton(rf, 196, 22, "Select Character", function() StepRepChar(1) end)
        chBtn:SetPoint("LEFT", chPrev, "RIGHT", 3, 0)
        rf.chBtn = chBtn
        local chNext = CreateActionButton(rf, 22, 22, ">", function() StepRepChar(1) end)
        chNext:SetPoint("LEFT", chBtn, "RIGHT", 3, 0)

        local enableBtn = CreateActionButton(rf, 148, 22, "Routing: Enabled", function()
            local charName = GetSelectedRepChar()
            local cfg = NS.Roster:GetRepConfigForChar(charName)
            cfg.enabled = not (cfg.enabled ~= false)
            OB:RefreshRepConfigPopup()
            OB:RefreshCurrentStep()
        end)
        enableBtn:SetPoint("LEFT", chNext, "RIGHT", 10, 0)
        rf.enableBtn = enableBtn

        -- Row 2: Default BoE Rep Destination + Chosen Alt Selector
        local defLbl = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        defLbl:SetPoint("TOPLEFT", 14, -104)
        defLbl:SetText("Default BoE Rep:")

        local defModeBtn = CreateActionButton(rf, 134, 22, "Keep on Char", function()
            local charName = GetSelectedRepChar()
            local cfg = NS.Roster:GetRepConfigForChar(charName)
            local cur = cfg.defaultMode or "self"
            local nextMode = (cur == "self" and "alt") or (cur == "alt" and "bankalt") or "self"
            local altTarget = GetSelectedRepTargetAlt()
            NS.Roster:SetRepDefaultForChar(charName, nextMode, altTarget)
            OB:RefreshRepConfigPopup()
            OB:RefreshCurrentStep()
        end)
        defModeBtn:SetPoint("LEFT", defLbl, "RIGHT", 8, 0)
        rf.defModeBtn = defModeBtn

        local function StepRepTargetAlt(delta)
            local list = NS.Roster:GetSortedVerifiedList()
            if #list == 0 then return end
            OB.repTargetAltIndex = ((OB.repTargetAltIndex - 1 + (delta or 1)) % #list) + 1
            local charName = GetSelectedRepChar()
            local altName = GetSelectedRepTargetAlt()
            local cfg = NS.Roster:GetRepConfigForChar(charName)
            if cfg.defaultMode == "alt" and altName then
                cfg.defaultTarget = altName
            end
            OB:RefreshRepConfigPopup()
            OB:RefreshCurrentStep()
        end

        local altPrev = CreateActionButton(rf, 22, 22, "<", function() StepRepTargetAlt(-1) end)
        altPrev:SetPoint("LEFT", defModeBtn, "RIGHT", 8, 0)
        rf.altPrev = altPrev
        local altBtn = CreateActionButton(rf, 162, 22, "Chosen Alt", function() StepRepTargetAlt(1) end)
        altBtn:SetPoint("LEFT", altPrev, "RIGHT", 3, 0)
        rf.altBtn = altBtn
        local altNext = CreateActionButton(rf, 22, 22, ">", function() StepRepTargetAlt(1) end)
        altNext:SetPoint("LEFT", altBtn, "RIGHT", 3, 0)
        rf.altNext = altNext

        -- Section Header: Per-Faction Overrides
        local facHeader = rf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        facHeader:SetPoint("TOPLEFT", 14, -134)
        facHeader:SetText("Per-Faction BoE Rep Overrides (Click button to cycle destination):")

        rf.factionRows = {}
        local factions = NS.Roster.REP_FACTIONS or {}
        for i, fac in ipairs(factions) do
            local rowY = -156 - (i - 1) * 24
            local lbl = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("TOPLEFT", 16, rowY - 4)
            lbl:SetWidth(318)
            lbl:SetJustifyH("LEFT")
            lbl:SetText("|cffffd100" .. tostring(fac.key) .. "|r |cffaaaaaa(" .. tostring(fac.shortTag) .. ")|r")

            local routeBtn = CreateActionButton(rf, 166, 20, "Use Default", function()
                local charName = GetSelectedRepChar()
                local cfg = NS.Roster:GetRepConfigForChar(charName)
                local ov = cfg.byFaction and cfg.byFaction[fac.key]
                local curMode = ov and ov.mode or "default"
                local altName = GetSelectedRepTargetAlt()
                local nextMode
                if curMode == "default" then
                    nextMode = "self"
                elseif curMode == "self" then
                    nextMode = "alt"
                elseif curMode == "alt" then
                    nextMode = "bankalt"
                else
                    nextMode = "default"
                end
                NS.Roster:SetRepFactionOverrideForChar(charName, fac.key, nextMode, altName)
                OB:RefreshRepConfigPopup()
                OB:RefreshCurrentStep()
            end)
            routeBtn:SetPoint("TOPRIGHT", -14, rowY)

            rf.factionRows[i] = { key = fac.key, lbl = lbl, btn = routeBtn }
        end

        -- Bottom Custom BoE Rep Item Quick-Add
        local custLbl = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        custLbl:SetPoint("TOPLEFT", 14, -334)
        custLbl:SetText("Add Custom BoE Rep Item:")

        local editBox = CreateFrame("EditBox", "WOWEngineRepCustomItemBox", rf, "InputBoxTemplate")
        editBox:SetSize(188, 22)
        editBox:SetPoint("LEFT", custLbl, "RIGHT", 8, 0)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        editBox:SetScript("OnTextChanged", function(self, userInput)
            if userInput then OB.pendingRepItemID = nil end
        end)
        local function HandleRepDrop()
            if GetCursorInfo then
                local infoType, itemID, itemLink = GetCursorInfo()
                if infoType == "item" then
                    OB:PopulateCustomFromItem(itemLink, itemID, true)
                end
            end
        end
        editBox:SetScript("OnReceiveDrag", HandleRepDrop)
        editBox:HookScript("OnMouseUp", HandleRepDrop)
        rf.editBox = editBox

        local function DoAddRepItem()
            local charName = GetSelectedRepChar()
            local raw = rf.editBox:GetText() or ""
            local clean = (C and C.ResolveCleanItemName and C.ResolveCleanItemName(raw)) or C.ExtractItemName(raw)
            if not clean or clean == "" then
                NS:Print("|cffff9900Click/drag a BoE rep item or type a keyword first.|r")
                return
            end
            local ok, resChar, savedKw = NS.Roster:AddRepCustomItemForChar(charName, clean, "WoW Forever Factions", OB.pendingRepItemID)
            if ok then
                rf.editBox:SetText("")
                rf.editBox:ClearFocus()
                OB.pendingRepItemID = nil
                SafeClearCursorDeferred(true)
                if rf.statusHint then
                    rf.statusHint:SetText("|cff00ff00Added BoE Rep Item for " .. tostring(resChar) .. ":|r '" .. tostring(savedKw) .. "'")
                end
                OB:RefreshRepConfigPopup()
                OB:RefreshCurrentStep()
            end
        end
        editBox:SetScript("OnEnterPressed", DoAddRepItem)

        local addRepBtn = CreateActionButton(rf, 108, 22, "+ Add Rep Item", DoAddRepItem)
        addRepBtn:SetPoint("LEFT", editBox, "RIGHT", 8, 0)

        local statusHint = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusHint:SetPoint("TOPLEFT", 14, -364)
        statusHint:SetWidth(494)
        statusHint:SetJustifyH("LEFT")
        statusHint:SetText("|cffaaaaaaTip: Click, Shift-Click, or drag any BoE reputation token from bags to add it.|r")
        rf.statusHint = statusHint

        local customListTxt = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        customListTxt:SetPoint("TOPLEFT", 14, -384)
        customListTxt:SetWidth(355)
        customListTxt:SetJustifyH("LEFT")
        rf.customListTxt = customListTxt

        local clearLastBtn = CreateActionButton(rf, 92, 20, "Remove Last", function()
            local charName = GetSelectedRepChar()
            local cfg = NS.Roster:GetRepConfigForChar(charName)
            if cfg.customItems and #cfg.customItems > 0 then
                NS.Roster:RemoveRepCustomItemByIndex(charName, #cfg.customItems)
                OB:RefreshRepConfigPopup()
                OB:RefreshCurrentStep()
            end
        end)
        clearLastBtn:SetPoint("BOTTOMLEFT", 14, 12)
        rf.clearLastBtn = clearLastBtn

        local doneBtn = CreateActionButton(rf, 76, 24, "Done", function() rf:Hide() end)
        doneBtn:SetPoint("BOTTOMRIGHT", -14, 10)

        OB.repFrame = rf
    end

    -- Sync character selector to requested charName or Step 4 active character
    local list = NS.Roster:GetSortedVerifiedList()
    if #list > 0 then
        local desired = charNameOpt
        if (not desired or desired == "") and list[OB.step3CharIndex] then
            desired = list[OB.step3CharIndex].name
        end
        local matchedIdx = nil
        if desired and desired ~= "" then
            for i, info in ipairs(list) do
                if C.IsSameCharacter(info.name, desired) then matchedIdx = i break end
            end
        end
        OB.repCharIndex = matchedIdx or 1

        -- Sync target alt selector to this char's saved defaultTarget (if set)
        local charName = list[OB.repCharIndex].name
        local cfg = NS.Roster:GetRepConfigForChar(charName)
        if cfg.defaultTarget then
            for i, info in ipairs(list) do
                if C.IsSameCharacter(info.name, cfg.defaultTarget) then OB.repTargetAltIndex = i break end
            end
        elseif OB.repTargetAltIndex < 1 or OB.repTargetAltIndex > #list then
            OB.repTargetAltIndex = 1
        end
    end

    OB:HideOtherStep4Popups(OB.repFrame)
    OB:RefreshRepConfigPopup()
    OB.repFrame:Show()
    OB.repFrame:Raise()
end

function OB:RefreshRepConfigPopup()
    local rf = OB.repFrame
    if not rf then return end

    local list = NS.Roster:GetSortedVerifiedList()
    local charName = nil
    if #list > 0 then
        if OB.repCharIndex < 1 or OB.repCharIndex > #list then OB.repCharIndex = 1 end
        charName = list[OB.repCharIndex].name
        local tag = C.IsCurrentPlayer(charName) and " (You)" or ""
        rf.chBtn:SetText("|cff00ff00" .. charName .. "|r" .. tag)

        if OB.repTargetAltIndex < 1 or OB.repTargetAltIndex > #list then OB.repTargetAltIndex = 1 end
        local altName = list[OB.repTargetAltIndex].name
        local altTag = C.IsCurrentPlayer(altName) and " (You)" or ""
        rf.altBtn:SetText("|cff00aeff" .. altName .. "|r" .. altTag)
    else
        charName = C and C.GetPlayerName and C.GetPlayerName() or "Player"
        rf.chBtn:SetText("|cff00ff00" .. charName .. "|r (You)")
        rf.altBtn:SetText("|cff888888No Alts|r")
    end

    local cfg = NS.Roster:GetRepConfigForChar(charName)
    if cfg.enabled ~= false then
        rf.enableBtn:SetText("|cff00ff00Routing: Enabled|r")
    else
        rf.enableBtn:SetText("|cffff9900Routing: Disabled|r")
    end

    if cfg.defaultMode == "bankalt" then
        rf.defModeBtn:SetText("|cfff5a623Send to Bank Alt|r")
    elseif cfg.defaultMode == "alt" then
        rf.defModeBtn:SetText("|cff00aeffSend to Chosen Alt|r")
    else
        rf.defModeBtn:SetText("|cff00ff00Keep on Char|r")
    end

    for _, row in ipairs(rf.factionRows or {}) do
        local ov = cfg.byFaction and cfg.byFaction[row.key]
        if not ov then
            row.btn:SetText("|cffaaaaaaUse Default|r")
        elseif ov.mode == "self" then
            row.btn:SetText("|cff00ff00Keep on Char|r")
        elseif ov.mode == "bankalt" then
            row.btn:SetText("|cfff5a623Bank Alt|r")
        elseif ov.mode == "alt" then
            row.btn:SetText("|cff00aeff-> " .. tostring(ov.target or "Alt") .. "|r")
        end
    end

    local ci = cfg.customItems or {}
    if rf.customListTxt then
        if #ci == 0 then
            rf.customListTxt:SetText("|cff888888Custom BoE Rep Items: None (built-in Forever BoE rep items active)|r")
        else
            local names = {}
            for i = 1, math.min(4, #ci) do table.insert(names, tostring(ci[i].keyword or "?")) end
            local more = (#ci > 4) and (" (+" .. tostring(#ci - 4) .. ")") or ""
            rf.customListTxt:SetText("|cffffd100Custom Items (" .. tostring(#ci) .. "):|r " .. table.concat(names, ", ") .. more)
        end
    end
    if rf.clearLastBtn then
        if #ci > 0 then rf.clearLastBtn:Enable() else rf.clearLastBtn:Disable() end
    end
end


-- ==========================================
-- POPUP: SHARED PROFESSION CHARACTERS & PRIORITY (MAX 10 PER PROFESSION)
-- ==========================================
function OB:OpenSharedPriorityPopup(profName, catKey)
    if not catKey then return end
    OB.sharedProfName = profName or catKey
    OB.sharedCatKey = catKey
    OB.sharedPoolIndex = 1

    if not OB.sharedFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local sf = CreateFrame("Frame", "WOWEngineSharedPriorityFrame", UIParent, template)
        sf:SetSize(485, 420)
        sf:SetPoint("CENTER", UIParent, "CENTER", 55, 10)
        sf:SetFrameStrata("HIGH")
        sf:SetToplevel(true)
        sf:SetClampedToScreen(true)
        sf:SetMovable(true)
        sf:EnableMouse(true)
        sf:RegisterForDrag("LeftButton")
        sf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        sf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlizzardBlueBackdrop(sf, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineSharedPriorityFrame")
        end

        local headerBg = sf:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(42)
        headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.95)

        local title = sf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -10)
        sf.title = title

        local subtitle = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sf.subtitle = subtitle

        local closeBtn = CreateFrame("Button", nil, sf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() sf:Hide() end)
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(sf, { kind = "window", headerBg = headerBg, headerHeight = 42, closeBtn = closeBtn, titleFS = title, bodyFS = subtitle })
        end

        local hint = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", 14, -52)
        hint:SetWidth(455)
        hint:SetJustifyH("LEFT")
        hint:SetText("Up to |cffffd10010 characters|r per profession receive mats in priority order (#1 highest). Use Up/Dn to sort visually, or swap characters from the pool below.")

        -- 10 Priority Slots (#1 .. #10)
        sf.rows = {}
        for i = 1, 10 do
            local rowY = -86 - (i - 1) * 24

            local rankTxt = sf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            rankTxt:SetPoint("TOPLEFT", 14, rowY - 4)
            rankTxt:SetWidth(26)
            rankTxt:SetJustifyH("LEFT")
            rankTxt:SetText("#" .. i)

            local nameTxt = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nameTxt:SetPoint("LEFT", rankTxt, "RIGHT", 4, 0)
            nameTxt:SetWidth(275)
            nameTxt:SetJustifyH("LEFT")

            local upBtn = CreateActionButton(sf, 36, 20, "Up", function()
                if NS.Roster:MoveCategoryTarget(OB.sharedCatKey, i, -1) then
                    OB:RefreshSharedPriorityPopup()
                    OB:RefreshCurrentStep()
                end
            end)
            upBtn:SetPoint("TOPRIGHT", -114, rowY)

            local dnBtn = CreateActionButton(sf, 36, 20, "Dn", function()
                if NS.Roster:MoveCategoryTarget(OB.sharedCatKey, i, 1) then
                    OB:RefreshSharedPriorityPopup()
                    OB:RefreshCurrentStep()
                end
            end)
            dnBtn:SetPoint("LEFT", upBtn, "RIGHT", 4, 0)

            local remBtn = CreateActionButton(sf, 56, 20, "Remove", function()
                local active = NS.Roster:GetCategoryTargets(OB.sharedCatKey)
                if active[i] then
                    NS.Roster:RemoveTargetFromCategory(OB.sharedCatKey, active[i], true)
                    OB:RefreshSharedPriorityPopup()
                    OB:RefreshCurrentStep()
                end
            end)
            remBtn:SetPoint("LEFT", dnBtn, "RIGHT", 4, 0)

            sf.rows[i] = { rankTxt = rankTxt, nameTxt = nameTxt, upBtn = upBtn, dnBtn = dnBtn, remBtn = remBtn }
        end

        -- Divider line above Add/Swap Pool
        local div = sf:CreateTexture(nil, "ARTWORK")
        div:SetPoint("TOPLEFT", 14, -332)
        div:SetPoint("TOPRIGHT", -14, -332)
        div:SetHeight(1)
        div:SetColorTexture(0.95, 0.78, 0.18, 0.5)

        local poolLbl = sf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        poolLbl:SetPoint("TOPLEFT", 14, -340)
        sf.poolLbl = poolLbl

        local function StepSharedPool(delta)
            local _, pool = NS.Roster:GetSharedPoolForProfession(OB.sharedProfName, OB.sharedCatKey)
            if #pool == 0 then return end
            OB.sharedPoolIndex = ((OB.sharedPoolIndex - 1 + (delta or 1)) % #pool) + 1
            OB:RefreshSharedPriorityPopup()
        end

        local poolPrevBtn = CreateActionButton(sf, 22, 22, "<", function() StepSharedPool(-1) end)
        poolPrevBtn:SetPoint("TOPLEFT", 14, -358)
        sf.poolPrevBtn = poolPrevBtn

        local poolCycleBtn = CreateActionButton(sf, 212, 22, "Select Character to Add", function() StepSharedPool(1) end)
        poolCycleBtn:SetPoint("LEFT", poolPrevBtn, "RIGHT", 3, 0)
        sf.poolCycleBtn = poolCycleBtn

        local poolNextBtn = CreateActionButton(sf, 22, 22, ">", function() StepSharedPool(1) end)
        poolNextBtn:SetPoint("LEFT", poolCycleBtn, "RIGHT", 3, 0)
        sf.poolNextBtn = poolNextBtn

        local poolAddBtn = CreateActionButton(sf, 108, 22, "+ Add to Top 10", function()
            local active, pool = NS.Roster:GetSharedPoolForProfession(OB.sharedProfName, OB.sharedCatKey)
            if #active >= (NS.Roster.MAX_SHARED_PER_PROF or 10) then
                NS:Print("|cffff9900Limit reached (10/10):|r Remove a character above before adding another to " .. tostring(OB.sharedProfName) .. ".")
                return
            end
            if #pool == 0 then return end
            if OB.sharedPoolIndex > #pool or OB.sharedPoolIndex < 1 then OB.sharedPoolIndex = 1 end
            local pick = pool[OB.sharedPoolIndex]
            if pick then
                local ok, res = NS.Roster:AddTargetToCategory(OB.sharedCatKey, pick.name, true)
                if ok then
                    NS:Print("Added |cff00ff00" .. tostring(res) .. "|r to " .. tostring(OB.sharedProfName) .. " priority list.")
                    OB:RefreshSharedPriorityPopup()
                    OB:RefreshCurrentStep()
                end
            end
        end)
        poolAddBtn:SetPoint("LEFT", poolNextBtn, "RIGHT", 6, 0)
        sf.poolAddBtn = poolAddBtn

        -- Bottom Utility Row: Auto-Sort + Done
        local sortSkillBtn = CreateActionButton(sf, 110, 22, "Sort by Skill", function()
            NS.Roster:SortCategoryTargets(OB.sharedCatKey, OB.sharedProfName, "skill")
            OB:RefreshSharedPriorityPopup()
            OB:RefreshCurrentStep()
        end)
        sortSkillBtn:SetPoint("BOTTOMLEFT", 14, 12)

        local sortLvlBtn = CreateActionButton(sf, 110, 22, "Sort by Level", function()
            NS.Roster:SortCategoryTargets(OB.sharedCatKey, OB.sharedProfName, "level")
            OB:RefreshSharedPriorityPopup()
            OB:RefreshCurrentStep()
        end)
        sortLvlBtn:SetPoint("LEFT", sortSkillBtn, "RIGHT", 6, 0)

        local doneBtn = CreateActionButton(sf, 84, 22, "Done", function()
            sf:Hide()
        end)
        doneBtn:SetPoint("BOTTOMRIGHT", -14, 12)

        OB.sharedFrame = sf
    end

    OB:RefreshSharedPriorityPopup()
    OB.sharedFrame:Show()
    OB.sharedFrame:Raise()
end

function OB:RefreshSharedPriorityPopup()
    local sf = OB.sharedFrame
    if not sf or not OB.sharedCatKey then return end

    local active, pool = NS.Roster:GetSharedPoolForProfession(OB.sharedProfName, OB.sharedCatKey)
    local roster = NS:GetActiveRoster()
    local maxSlots = NS.Roster.MAX_SHARED_PER_PROF or 10

    sf.title:SetText(string.format("|cff00aeffShared %s|r |cffffd100Priority (%d/%d)|r",
        tostring(OB.sharedProfName), #active, maxSlots))
    sf.subtitle:SetText(string.format("Category: %s  |  Active: %d/%d  |  Waiting in Pool: %d",
        tostring(OB.sharedCatKey), #active, maxSlots, #pool))

    for i = 1, 10 do
        local row = sf.rows[i]
        local charName = active[i]
        if charName then
            local info = roster[charName] or {}
            local lv = tonumber(info.level) or 0
            local sk = (info.professions and OB.sharedProfName and tonumber(info.professions[OB.sharedProfName])) or nil
            local skStr = sk and (" | Skill " .. sk) or ""
            local selfTag = C.IsCurrentPlayer(charName) and " |cff00aeff(You)|r" or ""
            row.rankTxt:SetText("|cffffd100#" .. i .. "|r")
            row.nameTxt:SetText(string.format("|cff00ff00%s|r%s  |cffaaaaaa[Lv%d%s]|r", charName, selfTag, lv, skStr))
            row.rankTxt:Show()
            row.nameTxt:Show()
            row.upBtn:Show()
            row.dnBtn:Show()
            row.remBtn:Show()
            if i == 1 then row.upBtn:Disable() else row.upBtn:Enable() end
            if i == #active then row.dnBtn:Disable() else row.dnBtn:Enable() end
        else
            row.rankTxt:SetText("|cff666666#" .. i .. "|r")
            row.nameTxt:SetText("|cff666666(Open Priority Slot)|r")
            row.rankTxt:Show()
            row.nameTxt:Show()
            row.upBtn:Hide()
            row.dnBtn:Hide()
            row.remBtn:Hide()
        end
    end

    if #pool > 0 then
        if OB.sharedPoolIndex < 1 or OB.sharedPoolIndex > #pool then
            OB.sharedPoolIndex = 1
        end
        local pick = pool[OB.sharedPoolIndex]
        sf.poolLbl:SetText(string.format("|cffffd100Additional Shared Characters (%d available to swap into Top 10):|r", #pool))
        sf.poolCycleBtn:SetText(string.format("[%d/%d] %s (Lv%d)", OB.sharedPoolIndex, #pool, pick.name, tonumber(pick.level) or 0))
        sf.poolCycleBtn:Enable()
        if #active >= maxSlots then
            sf.poolAddBtn:SetText("Full (10/10)")
            sf.poolAddBtn:Disable()
        else
            sf.poolAddBtn:SetText("+ Add to Top 10")
            sf.poolAddBtn:Enable()
        end
    else
        sf.poolLbl:SetText("|cff888888All detected characters for this profession are shown above.|r")
        sf.poolCycleBtn:SetText("|cff888888No extra characters in pool|r")
        sf.poolCycleBtn:Disable()
        sf.poolAddBtn:SetText("+ Add to Top 10")
        sf.poolAddBtn:Disable()
    end
end

function OB:BuildFrame()
    if OB.frame then return OB.frame end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineOnboardingFrame", UIParent, template)
    f:SetSize(616, 540)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 26)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    ApplyBlizzardBlueBackdrop(f, 0.96)

    if UISpecialFrames then
        local found = false
        for _, n in ipairs(UISpecialFrames) do
            if n == "WOWEngineOnboardingFrame" then found = true break end
        end
        if not found then
            table.insert(UISpecialFrames, "WOWEngineOnboardingFrame")
        end
    end

    -- Header Bar
    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(46)
    headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.95)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local themeBtn = nil
    if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
        themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 22, minWidth = 122 })
        if themeBtn then
            themeBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
        end
    end

    local titleRightAnchor = themeBtn or closeBtn
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetPoint("RIGHT", titleRightAnchor, "LEFT", -8, 0)
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    title:SetText("|cff00aeffWOWEngine|r |cffffd100Setup & Onboarding Wizard|r")

    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    subtitle:SetPoint("RIGHT", titleRightAnchor, "LEFT", -8, 0)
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
        })
    end

    -- Step Indicator Tabs (Clickable 1..6: evenly fitted inside 616px frame with 16px margins — zero right-edge clipping)
    local function FitStepTabLabel(btn, maxTextW)
        if type(btn) ~= "table" or not btn.GetFontString then return end
        local fs = btn:GetFontString()
        if not fs then return end
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", 4, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -4, 0)
        fs:SetJustifyH("CENTER")
        fs:SetJustifyV("MIDDLE")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
        local fontPath, _, fontFlags = fs:GetFont()
        fontPath = fontPath or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        for _, sz in ipairs({ 10, 9, 8 }) do
            pcall(fs.SetFont, fs, fontPath, sz, fontFlags)
            local tw = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
                or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
            if tw <= (maxTextW or 86) then break end
        end
    end

    f.stepTabs = {}
    local tabNames = { "1. Scan Alts", "2. Plan Builder", "3. Bank & Brand", "4. Mail Routes", "5. Addons", "6. Test & Finish" }
    local tabW, tabGap = 94, 4
    for i = 1, OB.totalSteps do
        local tab = CreateActionButton(f, tabW, 22, tabNames[i], function()
            OB:SetStep(i)
        end)
        tab:SetPoint("TOPLEFT", 16 + (i - 1) * (tabW + tabGap), -56)
        FitStepTabLabel(tab, tabW - 8)
        f.stepTabs[i] = tab
    end

    -- Content Container
    local content = CreateFrame("Frame", nil, f, template)
    content:SetPoint("TOPLEFT", 14, -86)
    content:SetPoint("BOTTOMRIGHT", -14, 48)
    ApplyBlizzardBlueBackdrop(content, 0.88)
    f.content = content

    -- ==========================================
    -- STEP 1: SCAN VERIFIED CHARACTERS
    -- ==========================================
    local p1 = CreateFrame("Frame", nil, content)
    p1:SetAllPoints()
    OB.stepPanels[1] = p1

    local p1Title = p1:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p1Title:SetPoint("TOPLEFT", 14, -12)
    p1Title:SetText("|cffffd100Step 1: Verify Real Character Names Before Mailing|r")

    local p1Desc = p1:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p1Desc:SetPoint("TOPLEFT", p1Title, "BOTTOMLEFT", 0, -6)
    p1Desc:SetWidth(475)
    p1Desc:SetJustifyH("LEFT")
    p1Desc:SetText("WOWEngine never guesses alt names. Click Scan Now to collect exact server names and professions from this character, Guild, Friends, and Altoholic/DataStore.")

    local p1ScanBtn = CreateActionButton(p1, 180, 26, "Scan Verified Characters", function()
        NS.Roster:ScanAll(false)
        OB:RefreshCurrentStep()
    end)
    p1ScanBtn:SetPoint("TOPLEFT", p1Desc, "BOTTOMLEFT", 0, -10)

    local p1LogBtn = CreateActionButton(p1, 165, 26, "Print Full Roster to Chat", function()
        NS.Roster:PrintRoster()
    end)
    p1LogBtn:SetPoint("LEFT", p1ScanBtn, "RIGHT", 10, 0)

    local p1Summary = p1:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p1Summary:SetPoint("TOPLEFT", p1ScanBtn, "BOTTOMLEFT", 0, -12)
    p1Summary:SetWidth(475)
    p1Summary:SetJustifyH("LEFT")
    p1.summary = p1Summary

    local p1List = p1:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p1List:SetPoint("TOPLEFT", p1Summary, "BOTTOMLEFT", 0, -8)
    p1List:SetWidth(475)
    p1List:SetJustifyH("LEFT")
    p1.rosterList = p1List

    -- ==========================================
    -- STEP 3: BANK ALT & INTEGRATED ILLUSORYBIAS BRANDING
    -- ==========================================
    local p2 = CreateFrame("Frame", nil, content)
    p2:SetAllPoints()
    OB.stepPanels[3] = p2

    local p2Title = p2:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p2Title:SetPoint("TOPLEFT", 14, -12)
    p2Title:SetText("|cffffd100Step 3: Register Bank Alt & IllusoryBias Naming Profile|r")

    local p2Desc = p2:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p2Desc:SetPoint("TOPLEFT", p2Title, "BOTTOMLEFT", 0, -6)
    p2Desc:SetWidth(475)
    p2Desc:SetJustifyH("LEFT")
    p2Desc:SetText("WOWEngine for World of Warcraft: Forever — unified Horde & Alliance addon with integrated IllusoryBias tools. Register your bank alt and preview your derivative naming below.")

    local function StepStep2Char(delta)
        local list = NS.Roster:GetSortedVerifiedList()
        if #list == 0 then return end
        OB.step2CharIndex = ((OB.step2CharIndex - 1 + (delta or 1)) % #list) + 1
        OB:RefreshCurrentStep()
    end

    local p2CharPrev = CreateActionButton(p2, 24, 24, "<", function() StepStep2Char(-1) end)
    p2CharPrev:SetPoint("TOPLEFT", p2Desc, "BOTTOMLEFT", 0, -12)
    p2.charPrevBtn = p2CharPrev

    local p2CharBtn = CreateActionButton(p2, 226, 24, "Select Character", function() StepStep2Char(1) end)
    p2CharBtn:SetPoint("LEFT", p2CharPrev, "RIGHT", 3, 0)
    p2.charBtn = p2CharBtn

    local p2CharNext = CreateActionButton(p2, 24, 24, ">", function() StepStep2Char(1) end)
    p2CharNext:SetPoint("LEFT", p2CharBtn, "RIGHT", 3, 0)
    p2.charNextBtn = p2CharNext

    local p2BankBtn = CreateActionButton(p2, 188, 24, "Set Selected as BankAlt", function()
        NS.Roster:ScanCurrentPlayer()
        local list = NS.Roster:GetSortedVerifiedList()
        local picked = (list and list[OB.step2CharIndex] and list[OB.step2CharIndex].name) or C.GetPlayerName()
        if picked then
            if NS.Roster:HasTargetInCategory("BankAlt", picked) then
                NS.Roster:RemoveTargetFromCategory("BankAlt", picked, true)
                NS:Print("Removed BankAlt: |cffff9900" .. picked .. "|r.")
            else
                NS.Roster:AddTargetToCategory("BankAlt", picked, true)
                NS:Print("Verified BankAlt added: |cff00ff00" .. picked .. "|r (never self-mails).")
            end
            OB:RefreshCurrentStep()
        end
    end)
    p2BankBtn:SetPoint("LEFT", p2CharNext, "RIGHT", 8, 0)
    p2.bankBtn = p2BankBtn

    -- FU-086: Optional BankAlt Lockboxes toggle (default OFF so highest-level Lockpicking Rogue receives lockboxes)
    local p2CbLockboxes = CreateCheckbox(p2, "|cfff5a623BankAlt:|r Send Lockboxes here (overrides Rogue Lockpicking)",
        function()
            local list = NS.Roster:GetSortedVerifiedList()
            local picked = list and list[OB.step2CharIndex]
            return picked and NS.Roster:IsBankAltLockboxesEnabled(picked.name) or false
        end,
        function(v)
            local list = NS.Roster:GetSortedVerifiedList()
            local picked = list and list[OB.step2CharIndex]
            if not picked then return end
            if not NS.Roster:HasTargetInCategory("BankAlt", picked.name) then
                NS:Print("|cffff9900Assign " .. picked.name .. " as a BankAlt first|r to enable Bank Alt Lockbox routing.")
                OB:RefreshCurrentStep()
                return
            end
            NS.Roster:SetBankAltLockboxes(picked.name, v)
            if v then
                NS:Print("Locked Lockboxes will now route to BankAlt |cff00ff00" .. picked.name .. "|r (overriding Rogue Lockpicking).")
            else
                NS:Print("Removed Lockboxes override from |cffff9900" .. picked.name .. "|r (Lockboxes default to highest-level Lockpicking Rogue).")
            end
            OB:RefreshCurrentStep()
        end,
        "When checked on a BankAlt, locked Lockboxes & Junkboxes route to this BankAlt instead of your highest-level Rogue with Lockpicking skill.")
    p2CbLockboxes:SetPoint("TOPLEFT", p2CharPrev, "BOTTOMLEFT", 0, -10)
    p2.cbBankLockboxes = p2CbLockboxes

    local p2Info = p2:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p2Info:SetPoint("TOPLEFT", p2CbLockboxes, "BOTTOMLEFT", 0, -10)
    p2Info:SetWidth(475)
    p2Info:SetJustifyH("LEFT")
    p2Info:SetText("Loading profile...")
    p2.info = p2Info

    local p2NameBtn = CreateActionButton(p2, 245, 24, "Preview Derivative Alt Name", function()
        local list = NS.Roster:GetSortedVerifiedList()
        local picked = list and list[OB.step2CharIndex]
        local classToken = (picked and picked.class) or select(2, UnitClass("player"))
        local profs = (picked and picked.professions) or C.GetPlayerProfessions()
        local plist = {}
        for p in pairs(profs) do table.insert(plist, p) end
        local suggestion = NS:SuggestDerivativeName(classToken, plist[1], plist[2])
        NS:Print("IllusoryBias Derivative Name Preview: |cffffd100" .. suggestion .. "|r")
        p2.preview:SetText("Suggested Derivative Name: |cffffd100" .. suggestion .. "|r")
    end)
    p2NameBtn:SetPoint("TOPLEFT", p2, "TOPLEFT", 14, -214)

    local p2Preview = p2:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p2Preview:SetPoint("TOPLEFT", p2NameBtn, "BOTTOMLEFT", 0, -8)
    p2Preview:SetWidth(475)
    p2Preview:SetJustifyH("LEFT")
    p2.preview = p2Preview

    -- ==========================================
    -- STEP 4: CHARACTER-FIRST DYNAMIC PROFESSION & MAIL SETUP
    -- ==========================================
    local p3 = CreateFrame("Frame", nil, content)
    p3:SetAllPoints()
    OB.stepPanels[4] = p3

    local p3Title = p3:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p3Title:SetPoint("TOPLEFT", 14, -10)
    p3Title:SetText("|cffffd100Step 4: Character Profession Profile & Dynamic Mail Routing|r")

    -- Character Selector Bar with "<" [Character Name] ">" buttons
    local function StepStep3Char(delta)
        local list = NS.Roster:GetSortedVerifiedList()
        if #list > 0 then
            OB.step3CharIndex = ((OB.step3CharIndex - 1 + (delta or 1)) % #list) + 1
            OB:RefreshCurrentStep()
        end
    end

    local cPrevBtn = CreateActionButton(p3, 26, 24, "<", function() StepStep3Char(-1) end)
    cPrevBtn:SetPoint("TOPLEFT", 14, -34)
    p3.cPrevBtn = cPrevBtn

    local cNextBtn = CreateActionButton(p3, 26, 24, ">", function() StepStep3Char(1) end)
    cNextBtn:SetPoint("TOPRIGHT", -14, -34)
    p3.cNextBtn = cNextBtn

    local charBtn = CreateActionButton(p3, 412, 24, "Select Character", function() StepStep3Char(1) end)
    charBtn:ClearAllPoints()
    charBtn:SetPoint("LEFT", cPrevBtn, "RIGHT", 4, 0)
    charBtn:SetPoint("RIGHT", cNextBtn, "LEFT", -4, 0)
    local charFS = charBtn:GetFontString()
    if charFS then
        charFS:ClearAllPoints()
        charFS:SetPoint("LEFT", charBtn, "LEFT", 8, 0)
        charFS:SetPoint("RIGHT", charBtn, "RIGHT", -8, 0)
        charFS:SetJustifyH("CENTER")
        if charFS.SetWordWrap then charFS:SetWordWrap(false) end
    end
    p3.charBtn = charBtn
    p3.charBanner = charBtn

    -- Dynamic Phase Status Line
    local phaseTxt = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    phaseTxt:SetPoint("TOPLEFT", 14, -62)
    phaseTxt:SetWidth(478)
    phaseTxt:SetJustifyH("LEFT")
    p3.phaseTxt = phaseTxt

    -- Primary Profession 1 Row
    local p1Lbl = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p1Lbl:SetPoint("TOPLEFT", 14, -88)
    p1Lbl:SetWidth(102)
    p1Lbl:SetJustifyH("LEFT")
    p1Lbl:SetText("Primary Prof 1:")

    local p1Btn = CreateActionButton(p3, 215, 22, "No Profession (Click to Plan)", function()
        local list = NS.Roster:GetSortedVerifiedList()
        if #list == 0 then return end
        local info = list[OB.step3CharIndex]
        if not info then return end
        local prof = NS.Roster:GetCharacterProfessionProfile(info.name)
        if prof.p1 and prof.p1.learned then
            NS:Print(info.name .. " already learned |cff00ff00" .. prof.p1.name .. "|r (auto-detected).")
        else
            NS.Roster:CyclePlannedProfession(info.name, 1)
            OB:RefreshCurrentStep()
        end
    end)
    p1Btn:SetPoint("LEFT", p1Lbl, "RIGHT", 4, 0)
    p3.p1Btn = p1Btn

    local p1ShareBtn = CreateActionButton(p3, 156, 22, "Shared / Set Priority", function()
        if p3.p1SharedProf and p3.p1SharedCat then
            OB:OpenSharedPriorityPopup(p3.p1SharedProf, p3.p1SharedCat)
        end
    end)
    p1ShareBtn:SetPoint("LEFT", p1Btn, "RIGHT", 8, 0)
    p1ShareBtn:Hide()
    p3.p1ShareBtn = p1ShareBtn

    local p1Share = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p1Share:SetPoint("LEFT", p1Btn, "RIGHT", 8, 0)
    p1Share:SetWidth(156)
    p1Share:SetJustifyH("LEFT")
    p3.p1Share = p1Share

    -- Primary Profession 2 Row
    local p2Lbl = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p2Lbl:SetPoint("TOPLEFT", 14, -118)
    p2Lbl:SetWidth(102)
    p2Lbl:SetJustifyH("LEFT")
    p2Lbl:SetText("Primary Prof 2:")

    local p2Btn = CreateActionButton(p3, 215, 22, "No Profession (Click to Plan)", function()
        local list = NS.Roster:GetSortedVerifiedList()
        if #list == 0 then return end
        local info = list[OB.step3CharIndex]
        if not info then return end
        local prof = NS.Roster:GetCharacterProfessionProfile(info.name)
        if prof.p2 and prof.p2.learned then
            NS:Print(info.name .. " already learned |cff00ff00" .. prof.p2.name .. "|r (auto-detected).")
        else
            NS.Roster:CyclePlannedProfession(info.name, 2)
            OB:RefreshCurrentStep()
        end
    end)
    p2Btn:SetPoint("LEFT", p2Lbl, "RIGHT", 4, 0)
    p3.p2Btn = p2Btn

    local p2ShareBtn = CreateActionButton(p3, 156, 22, "Shared / Set Priority", function()
        if p3.p2SharedProf and p3.p2SharedCat then
            OB:OpenSharedPriorityPopup(p3.p2SharedProf, p3.p2SharedCat)
        end
    end)
    p2ShareBtn:SetPoint("LEFT", p2Btn, "RIGHT", 8, 0)
    p2ShareBtn:Hide()
    p3.p2ShareBtn = p2ShareBtn

    local p2Share = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p2Share:SetPoint("LEFT", p2Btn, "RIGHT", 8, 0)
    p2Share:SetWidth(156)
    p2Share:SetJustifyH("LEFT")
    p3.p2Share = p2Share

    -- Sub-Professions Display
    local subTxt = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subTxt:SetPoint("TOPLEFT", 14, -148)
    subTxt:SetWidth(478)
    subTxt:SetJustifyH("LEFT")
    p3.subTxt = subTxt

    -- Bank / AH Vault Toggle for Selected Character
    local cbBank = CreateCheckbox(p3, "Assign this character as a Bank / BoE Vault recipient",
        function()
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            return info and NS.Roster:HasTargetInCategory("BankAlt", info.name) or false
        end,
        function(v)
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            if not info then return end
            if v then
                NS.Roster:AddTargetToCategory("BankAlt", info.name, true)
            else
                NS.Roster:RemoveTargetFromCategory("BankAlt", info.name, true)
            end
            OB:RefreshCurrentStep()
        end)
    cbBank:SetPoint("TOPLEFT", 14, -164)
    p3.cbBank = cbBank

    -- FU-086: BankAlt Lockboxes Override Toggle (enabled only when BankAlt is assigned)
    local cbBankLockboxes = CreateCheckbox(p3, "|cfff5a623BankAlt:|r Send Lockboxes here (overrides Rogue Lockpicking)",
        function()
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            return info and NS.Roster:IsBankAltLockboxesEnabled(info.name) or false
        end,
        function(v)
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            if not info then return end
            if not NS.Roster:HasTargetInCategory("BankAlt", info.name) then
                OB:RefreshCurrentStep()
                return
            end
            NS.Roster:SetBankAltLockboxes(info.name, v)
            if v then
                NS:Print("Locked Lockboxes will now route to BankAlt |cff00ff00" .. info.name .. "|r.")
            else
                NS:Print("Removed Lockboxes override from |cffff9900" .. info.name .. "|r (defaults to highest-level Lockpicking Rogue).")
            end
            OB:RefreshCurrentStep()
        end,
        "Default OFF: locked Lockboxes & Junkboxes go to your highest-level Rogue with Lockpicking skill. Check ON to send them to this BankAlt instead.")
    cbBankLockboxes:SetPoint("TOPLEFT", 32, -184)
    p3.cbBankLockboxes = cbBankLockboxes

    -- Enchanter Option: Send all Auction House / Disenchantable BoEs to this character
    local cbDisenchantBoE = CreateCheckbox(p3, "|cffffd100Enchanter:|r Send all AH / Disenchantable BoEs here",
        function()
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            return info and NS.Roster:HasTargetInCategory("DisenchantBoE", info.name) or false
        end,
        function(v)
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            if not info then return end
            if v then
                NS.Roster:AddTargetToCategory("DisenchantBoE", info.name, true)
                NS:Print("All AH / Disenchantable BoEs will now route to |cff00ff00" .. info.name .. "|r.")
            else
                NS.Roster:RemoveTargetFromCategory("DisenchantBoE", info.name, true)
                NS:Print("Removed |cffff9900" .. info.name .. "|r from AH / Disenchantable BoE routing.")
            end
        end)
    cbDisenchantBoE:SetPoint("TOPLEFT", 14, -206)
    p3.cbDisenchantBoE = cbDisenchantBoE

    -- Exclude / Include Character from Wave Leveling Sync (keeps them available for Mail)
    local cbExcludeWave = CreateCheckbox(p3, "Exclude this character from Wave Leveling Sync (keep for Mail only)",
        function()
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            if not info then return false end
            return not NS.Roster:IsIncludedInWave(info)
        end,
        function(excluded)
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            if not info then return end
            NS.Roster:SetWaveExcluded(info.name, excluded)
            if NS.WaveTracker then
                if NS.WaveTracker.RefreshUI then NS.WaveTracker:RefreshUI() end
                if NS.WaveTracker.RefreshQuestieDock then NS.WaveTracker:RefreshQuestieDock() end
            end
        end)
    cbExcludeWave:SetPoint("TOPLEFT", 14, -228)
    p3.cbExcludeWave = cbExcludeWave

    -- Exclude Character from Mail Routing completely
    local cbExcludeMail = CreateCheckbox(p3, "Exclude this character from Mail Routing (never send mail here)",
        function()
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            return info and NS.Roster:IsExcludedFromMail(info) or false
        end,
        function(excluded)
            local list = NS.Roster:GetSortedVerifiedList()
            local info = list[OB.step3CharIndex]
            if not info then return end
            NS.Roster:SetMailExcluded(info.name, excluded)
            if excluded then
                NS:Print("Excluded |cffff9900" .. info.name .. "|r from all Mail Routing.")
            else
                NS:Print("Re-enabled |cff00ff00" .. info.name .. "|r for Mail Routing.")
            end
        end)
    cbExcludeMail:SetPoint("TOPLEFT", 14, -250)
    p3.cbExcludeMail = cbExcludeMail

    -- Mastercraft Guidance & Shared Alts Summary Box
    local mcTxt = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mcTxt:SetPoint("TOPLEFT", 14, -274)
    mcTxt:SetWidth(560)
    mcTxt:SetJustifyH("LEFT")
    p3.mcTxt = mcTxt

    -- FU-049 & FU-050: Comprehension Scroll Routing + Per-Character Reputation BoE Config Row (y=66..88, zero overlap)
    local p3RepBtn = CreateActionButton(p3, 146, 22, "Rep: Keep...", function()
        local list = NS.Roster:GetSortedVerifiedList()
        local info = list[OB.step3CharIndex]
        OB:OpenRepConfigPopup(info and info.name or nil)
    end)
    p3RepBtn:SetPoint("BOTTOMRIGHT", -14, 66)
    p3.repBtn = p3RepBtn

    local p3CompBtn = CreateActionButton(p3, 142, 22, "Scrolls: BankAlt...", function()
        OB:OpenComprehensionPopup()
    end)
    p3CompBtn:SetPoint("RIGHT", p3RepBtn, "LEFT", -6, 0)
    p3.compBtn = p3CompBtn

    local p3RepScrollSummary = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p3RepScrollSummary:SetPoint("LEFT", p3, "BOTTOMLEFT", 14, 77)
    p3RepScrollSummary:SetPoint("RIGHT", p3CompBtn, "LEFT", -8, 0)
    p3RepScrollSummary:SetJustifyH("LEFT")
    if p3RepScrollSummary.SetWordWrap then p3RepScrollSummary:SetWordWrap(false) end
    if p3RepScrollSummary.SetMaxLines then p3RepScrollSummary:SetMaxLines(1) end
    p3RepScrollSummary:SetText("|cff69ccf0Scrolls & BoE Rep:|r |cff888888Configure routing|r")
    p3.repScrollSummaryTxt = p3RepScrollSummary

    -- FU-047: Per-Character Custom Exclusions Section (inline summary + editor button, zero overlap)
    local p3ExclBtn = CreateActionButton(p3, 175, 22, "Custom Exclusions (0)...", function()
        local list = NS.Roster:GetSortedVerifiedList()
        local info = list[OB.step3CharIndex]
        OB:OpenCustomExclusionsPopup(info and info.name or nil)
    end)
    p3ExclBtn:SetPoint("BOTTOMRIGHT", -14, 38)
    p3.exclBtn = p3ExclBtn

    local p3ExclSummary = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p3ExclSummary:SetPoint("LEFT", p3, "BOTTOMLEFT", 14, 49)
    p3ExclSummary:SetPoint("RIGHT", p3ExclBtn, "LEFT", -10, 0)
    p3ExclSummary:SetJustifyH("LEFT")
    if p3ExclSummary.SetWordWrap then p3ExclSummary:SetWordWrap(false) end
    if p3ExclSummary.SetMaxLines then p3ExclSummary:SetMaxLines(1) end
    p3ExclSummary:SetText("|cfff5a623Custom Exclusions:|r |cff888888None for this character|r")
    p3.exclSummaryTxt = p3ExclSummary

    -- Bottom Action Buttons
    local p3McBtn = CreateActionButton(p3, 175, 22, "Mastercraft: Leveling Use", function()
        if WOWEngineDB.mastercraftPriority == "leveling" then
            WOWEngineDB.mastercraftPriority = "profit"
        else
            WOWEngineDB.mastercraftPriority = "leveling"
        end
        OB:RefreshCurrentStep()
    end)
    p3McBtn:SetPoint("BOTTOMLEFT", 14, 10)
    p3.mcBtn = p3McBtn

    local p3TrainBtn = CreateActionButton(p3, 105, 22, "Trainer Coords", function()
        if NS.WaveTracker and NS.WaveTracker.PrintTrainerLookup then
            NS.WaveTracker:PrintTrainerLookup("")
        end
    end)
    p3TrainBtn:SetPoint("LEFT", p3McBtn, "RIGHT", 6, 0)

    local p3CustomBtn = CreateActionButton(p3, 175, 22, "Custom Additions (0)...", function()
        local list = NS.Roster:GetSortedVerifiedList()
        local info = list[OB.step3CharIndex]
        OB:OpenCustomAdditionsPopup(info and info.name or nil)
    end)
    p3CustomBtn:SetPoint("BOTTOMRIGHT", -14, 10)
    p3.customBtn = p3CustomBtn

    -- ==========================================
    -- STEP 5: ALTOHOLIC, MASTERCRAFT & SAFEGUARDS
    -- ==========================================
    local p4 = CreateFrame("Frame", nil, content)
    p4:SetAllPoints()
    OB.stepPanels[5] = p4

    local p4Title = p4:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p4Title:SetPoint("TOPLEFT", 14, -12)
    p4Title:SetText("|cffffd100Step 5: Companion Addons & Blizzard TOS Safeguards|r")

    local p4Status = p4:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p4Status:SetPoint("TOPLEFT", p4Title, "BOTTOMLEFT", 0, -6)
    p4Status:SetWidth(480)
    p4Status:SetJustifyH("LEFT")
    p4.statusText = p4Status

    local cbAlto = CreateCheckbox(p4, "Sync alts, professions, bags & gold from Altoholic / DataStore",
        function() return WOWEngineDB and WOWEngineDB.syncAltoholic end,
        function(v)
            NS:EnsureDB()
            WOWEngineDB.syncAltoholic = v
            if v then NS.Roster:ScanAll(true) end
        end)
    cbAlto:SetPoint("TOPLEFT", 14, -196)
    p4.cbAlto = cbAlto

    local cbMC = CreateCheckbox(p4, "Protect reagents queued in Mastercraft from being mailed",
        function() return WOWEngineDB and WOWEngineDB.protectMastercraftQueue end,
        function(v) NS:EnsureDB(); WOWEngineDB.protectMastercraftQueue = v end)
    cbMC:SetPoint("TOPLEFT", cbAlto, "BOTTOMLEFT", 0, -2)
    p4.cbMC = cbMC

    local cbAuc = CreateCheckbox(p4, "Protect items flagged by Auctionator holds",
        function() return WOWEngineDB and WOWEngineDB.protectAuctionatorPosted end,
        function(v) NS:EnsureDB(); WOWEngineDB.protectAuctionatorPosted = v end)
    cbAuc:SetPoint("TOPLEFT", cbMC, "BOTTOMLEFT", 0, -2)
    p4.cbAuc = cbAuc

    local cbKeepOwn = CreateCheckbox(p4, "Keep mats on this character if it is assigned to that category",
        function() return WOWEngineDB and WOWEngineDB.keepOwnCategoryMats end,
        function(v) NS:EnsureDB(); WOWEngineDB.keepOwnCategoryMats = v end)
    cbKeepOwn:SetPoint("TOPLEFT", cbAuc, "BOTTOMLEFT", 0, -2)
    p4.cbKeepOwn = cbKeepOwn

    local cbMailEqBoE = CreateCheckbox(p4, "Include Equippable Disenchantable BoEs in Mailer",
        function() return not (WOWEngineDB and WOWEngineDB.mailEquippableDisenchantableBoEs == false) end,
        function(v) NS:EnsureDB(); WOWEngineDB.mailEquippableDisenchantableBoEs = v end,
        "When enabled, all disenchantable BoE gear (Uncommon, Rare, and Epic armor/weapons) is routed to your Enchanter/Bank Alt even if your current character can equip it. When disabled, BoEs equippable by the current character are skipped.")
    cbMailEqBoE:SetPoint("TOPLEFT", cbKeepOwn, "BOTTOMLEFT", 0, -2)
    p4.cbMailEqBoE = cbMailEqBoE

    local p4SyncBtn = CreateActionButton(p4, 195, 24, "Sync Altoholic & Re-Check", function()
        local added = NS.Roster:ScanAltoholic()
        NS.Roster:AutoMapVerifiedRoutes(false)
        NS:Print("Altoholic/DataStore sync complete (" .. tostring(added) .. " new alts imported).")
        OB:RefreshCurrentStep()
    end)
    p4SyncBtn:SetPoint("TOPLEFT", cbMailEqBoE, "BOTTOMLEFT", 0, -8)

    local p4ModeBtn = CreateActionButton(p4, 215, 24, "Multi-Alt: Round-Robin", function()
        if WOWEngineDB.multiAltMode == "roundrobin" then
            WOWEngineDB.multiAltMode = "priority"
        else
            WOWEngineDB.multiAltMode = "roundrobin"
        end
        OB:RefreshCurrentStep()
    end)
    p4ModeBtn:SetPoint("LEFT", p4SyncBtn, "RIGHT", 10, 0)
    p4.modeBtn = p4ModeBtn

    local p4LinksBtn = CreateActionButton(p4, 215, 22, "Copy CurseForge Links (/he deps)", function()
        if NS.OpenCompanionDependenciesWindow then
            NS:OpenCompanionDependenciesWindow()
        end
    end)
    p4LinksBtn:SetPoint("TOPLEFT", p4SyncBtn, "BOTTOMLEFT", 0, -6)
    p4.linksBtn = p4LinksBtn

    -- ==========================================
    -- STEP 2: PLAN BUILDER (SPEC, SOURCE & LEVEL BRACKET)
    -- ==========================================
    local pPlan = CreateFrame("Frame", nil, content)
    pPlan:SetAllPoints()
    OB.stepPanels[2] = pPlan

    local pPlanTitle = pPlan:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pPlanTitle:SetPoint("TOPLEFT", 14, -10)
    pPlanTitle:SetText("|cffffd100Step 2: Plan Builder — Spec, Guide Source & Level Bracket|r")

    local function SyncAllSpecUIs()
        if NS.TalentAdvisor and NS.TalentAdvisor.UpdateTalentHighlight then
            pcall(function() NS.TalentAdvisor:UpdateTalentHighlight() end)
        end
        if NS.TalentAdvisor and NS.TalentAdvisor.fullTreeFrame and NS.TalentAdvisor.fullTreeFrame:IsShown() then
            pcall(function() NS.TalentAdvisor:RefreshFullTreePreview() end)
        end
        if NS.GuideReferenceUI and NS.GuideReferenceUI.frame and NS.GuideReferenceUI.frame:IsShown() then
            pcall(function() NS.GuideReferenceUI:Refresh() end)
        end
        if NS.StatCapsUI and NS.StatCapsUI.Refresh then
            pcall(function() NS.StatCapsUI:Refresh() end)
        end
        if NS.PlanBuilder and NS.PlanBuilder.frame and NS.PlanBuilder.frame:IsShown() then
            pcall(function() NS.PlanBuilder:Refresh() end)
        end
    end

    local function SelectPlanSourceOption(srcKey)
        NS:EnsureDB()
        local plan = (NS.PlanBuilder and NS.PlanBuilder.GetPlan) and NS.PlanBuilder:GetPlan() or WOWEngineDB.userPlan
        local grp = (NS.TalentAdvisor and NS.TalentAdvisor.GetActiveSpecGroup) and NS.TalentAdvisor:GetActiveSpecGroup() or 1
        local focus, metaSrc = "PvE", nil
        if srcKey == "CUSTOM" then
            focus = "Custom"
        elseif srcKey == "ILLUSORYBIAS PVP" then
            focus = "PvP"
        elseif srcKey == "ILLUSORYBIAS PVE RAID" then
            focus = "PvE"
        else
            focus = "Meta"
            metaSrc = srcKey
        end
        if type(plan) == "table" then
            plan.completed = true
            if grp == 2 then
                plan.secondaryMode = focus
                plan.secondarySourceFilter = srcKey
                plan.secondaryShowAll = false
                if srcKey == "ILLUSORYBIAS PVP" then plan.secondaryPlaystyle = "PvP" end
                if metaSrc then plan.secondaryMetaSource = metaSrc end
                plan.secondaryConfigured = true
            else
                plan.specFocus = focus
                plan.primarySourceFilter = srcKey
                plan.primaryShowAll = false
                if srcKey == "ILLUSORYBIAS PVP" then plan.primaryPlaystyle = "PvP" end
                if metaSrc then plan.metaSource = metaSrc end
            end
        end
        if NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
            pcall(function() NS.TalentAdvisor:ApplyPlanFocus(focus, metaSrc, grp) end)
        end
        SyncAllSpecUIs()
        OB:RefreshCurrentStep()
    end

    -- Row 1: Spec Selector (< [Spec X/N • SOURCE — Label] >)
    local planPrevBtn = CreateActionButton(pPlan, 24, 24, "<", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(-1)
        end
        OB:RefreshCurrentStep()
    end)
    planPrevBtn:SetPoint("TOPLEFT", 14, -32)
    pPlan.prevBtn = planPrevBtn

    local planNextBtn = CreateActionButton(pPlan, 24, 24, ">", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(1)
        end
        OB:RefreshCurrentStep()
    end)
    planNextBtn:SetPoint("TOPRIGHT", -14, -32)
    pPlan.nextBtn = planNextBtn

    local planSpecBtn = CreateActionButton(pPlan, 470, 24, "Select Spec", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(1)
        end
        OB:RefreshCurrentStep()
    end)
    planSpecBtn:ClearAllPoints()
    planSpecBtn:SetPoint("LEFT", planPrevBtn, "RIGHT", 3, 0)
    planSpecBtn:SetPoint("RIGHT", planNextBtn, "LEFT", -3, 0)
    local psFS = planSpecBtn:GetFontString()
    if psFS then
        psFS:ClearAllPoints()
        psFS:SetPoint("LEFT", planSpecBtn, "LEFT", 8, 0)
        psFS:SetPoint("RIGHT", planSpecBtn, "RIGHT", -8, 0)
        psFS:SetJustifyH("CENTER")
        if psFS.SetWordWrap then psFS:SetWordWrap(false) end
        if psFS.SetMaxLines then psFS:SetMaxLines(1) end
    end
    pPlan.specBtn = planSpecBtn

    -- Row 2: Guide Source Quick Selector (Ms. Herman / IllusoryBias PvE & PvP, Third-Party Meta, Custom)
    local srcLbl = pPlan:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    srcLbl:SetPoint("TOPLEFT", 14, -62)
    srcLbl:SetText("|cffffd100Guide Source (Ms. Herman / IllusoryBias, Third-Party Meta, or Custom):|r")

    local WIZ_SOURCES = {
        { key = "ILLUSORYBIAS PVE RAID", label = "IB PvE / Raid" },
        { key = "ILLUSORYBIAS PVP",      label = "IB PvP" },
        { key = "MAXROLL.GG",            label = "Maxroll.gg" },
        { key = "WOWFOREVERMETA.IO",     label = "ForeverMeta.io" },
        { key = "MOBALYTICS.GG",         label = "Mobalytics.gg" },
        { key = "ARCHON.GG",             label = "Archon.gg" },
        { key = "WOWHEAD.COM/FOREVER",   label = "Wowhead" },
        { key = "CUSTOM",                label = "Custom Spec" },
    }
    pPlan.srcBtns = {}
    for idx, src in ipairs(WIZ_SOURCES) do
        local row = (idx <= 4) and 0 or 1
        local col = ((idx - 1) % 4)
        local sb = CreateActionButton(pPlan, 135, 22, src.label, function()
            SelectPlanSourceOption(src.key)
        end)
        sb:SetPoint("TOPLEFT", 14 + col * 141, -78 - row * 26)
        pPlan.srcBtns[idx] = { btn = sb, key = src.key, label = src.label }
    end

    -- Row 3: Level Bracket Selector (Auto / Lv 10-60 Standard / Lv 5-55 Legacy Talented +5)
    local brkLbl = pPlan:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    brkLbl:SetPoint("TOPLEFT", 14, -136)
    brkLbl:SetText("|cffffd100Level Bracket:|r")

    local BRACKET_OPTS = {
        { id = "auto",  label = "Auto Detect",       w = 112 },
        { id = "10-60", label = "Lv 10-60 (Std)",    w = 148 },
        { id = "5-55",  label = "Lv 5-55 (Legacy +5)", w = 160 },
    }
    pPlan.bracketBtns = {}
    local prevBrk = nil
    for idx, bo in ipairs(BRACKET_OPTS) do
        local bb = CreateActionButton(pPlan, bo.w, 22, bo.label, function()
            NS:EnsureDB()
            local plan = (NS.PlanBuilder and NS.PlanBuilder.GetPlan) and NS.PlanBuilder:GetPlan() or WOWEngineDB.userPlan
            if type(plan) == "table" then
                plan.levelBracket = bo.id
            end
            SyncAllSpecUIs()
            OB:RefreshCurrentStep()
        end)
        if not prevBrk then
            bb:SetPoint("LEFT", brkLbl, "RIGHT", 8, 0)
        else
            bb:SetPoint("LEFT", prevBrk, "RIGHT", 6, 0)
        end
        prevBrk = bb
        pPlan.bracketBtns[idx] = { btn = bb, id = bo.id, label = bo.label }
    end

    -- Optional Compact Custom Spec Inputs Box (shown only when Custom Spec is selected)
    local wizCustomBox = CreateFrame("Frame", nil, pPlan, template)
    wizCustomBox:SetPoint("TOPLEFT", 14, -162)
    wizCustomBox:SetPoint("TOPRIGHT", -14, -162)
    wizCustomBox:SetHeight(62)
    ApplyBlizzardBlueBackdrop(wizCustomBox, 0.92)

    local wcLbl1 = wizCustomBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    wcLbl1:SetPoint("TOPLEFT", 8, -9)
    wcLbl1:SetText("|cffffd100Spec:|r")
    local wcName = CreateFrame("EditBox", "WOWEngineWizCustomNameEB", wizCustomBox, "InputBoxTemplate")
    wcName:SetSize(190, 20)
    wcName:SetPoint("LEFT", wcLbl1, "RIGHT", 8, 0)
    wcName:SetAutoFocus(false)

    local wcLbl2 = wizCustomBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    wcLbl2:SetPoint("LEFT", wcName, "RIGHT", 10, 0)
    wcLbl2:SetText("|cffffd100Source:|r")
    local wcSrc = CreateFrame("EditBox", "WOWEngineWizCustomSrcEB", wizCustomBox, "InputBoxTemplate")
    wcSrc:SetSize(196, 20)
    wcSrc:SetPoint("LEFT", wcLbl2, "RIGHT", 8, 0)
    wcSrc:SetAutoFocus(false)

    local wcLbl3 = wizCustomBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    wcLbl3:SetPoint("TOPLEFT", 8, -36)
    wcLbl3:SetText("|cffffd100URL (Optional):|r")
    local wcUrl = CreateFrame("EditBox", "WOWEngineWizCustomUrlEB", wizCustomBox, "InputBoxTemplate")
    wcUrl:SetSize(392, 20)
    wcUrl:SetPoint("LEFT", wcLbl3, "RIGHT", 8, 0)
    wcUrl:SetAutoFocus(false)

    local function SaveWizardCustomSpec(applyNow)
        NS:EnsureDB()
        local plan = (NS.PlanBuilder and NS.PlanBuilder.GetPlan) and NS.PlanBuilder:GetPlan() or WOWEngineDB.userPlan
        local grp = (NS.TalentAdvisor and NS.TalentAdvisor.GetActiveSpecGroup) and NS.TalentAdvisor:GetActiveSpecGroup() or 1
        if type(plan) == "table" then
            if grp == 2 then
                plan.secondaryCustomSpecName = C.Trim(wcName:GetText() or "")
                plan.secondaryCustomSourceName = C.Trim(wcSrc:GetText() or "")
                plan.secondaryCustomSourceUrl = C.Trim(wcUrl:GetText() or "")
            else
                plan.customSpecName = C.Trim(wcName:GetText() or "")
                plan.customSourceName = C.Trim(wcSrc:GetText() or "")
                plan.customSourceUrl = C.Trim(wcUrl:GetText() or "")
            end
        end
        if applyNow then
            SyncAllSpecUIs()
            OB:RefreshCurrentStep()
        end
    end
    for _, eb in ipairs({ wcName, wcSrc, wcUrl }) do
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        eb:SetScript("OnEnterPressed", function(self) self:ClearFocus(); SaveWizardCustomSpec(true) end)
        eb:SetScript("OnEditFocusLost", function() SaveWizardCustomSpec(true) end)
    end
    wizCustomBox.ebName = wcName
    wizCustomBox.ebSrc = wcSrc
    wizCustomBox.ebUrl = wcUrl
    wizCustomBox:Hide()
    pPlan.customBox = wizCustomBox

    -- Live Bound GuideIndex & Companion PDF Card
    local guideCard = CreateFrame("Frame", nil, pPlan, template)
    guideCard:SetPoint("TOPLEFT", 14, -162)
    guideCard:SetPoint("TOPRIGHT", -14, -162)
    guideCard:SetPoint("BOTTOMLEFT", 14, 40)
    guideCard:SetPoint("BOTTOMRIGHT", -14, 40)
    ApplyBlizzardBlueBackdrop(guideCard, 0.90)
    pPlan.guideCard = guideCard

    local guideCardTxt = guideCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    guideCardTxt:SetPoint("TOPLEFT", guideCard, "TOPLEFT", 10, -8)
    guideCardTxt:SetPoint("BOTTOMRIGHT", guideCard, "BOTTOMRIGHT", -10, 8)
    guideCardTxt:SetJustifyH("LEFT")
    guideCardTxt:SetJustifyV("TOP")
    if guideCardTxt.SetWordWrap then guideCardTxt:SetWordWrap(true) end
    pPlan.guideCardTxt = guideCardTxt

    -- Bottom Quick Action Buttons inside Step 4 (well clear of outer wizard < Back / Next > footer)
    local pPlanTreeBtn = CreateActionButton(pPlan, 114, 22, "View Full Tree", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.OpenFullTreePreview then
            NS.TalentAdvisor:OpenFullTreePreview()
        end
    end)
    pPlanTreeBtn:SetPoint("BOTTOMLEFT", 14, 10)

    local pPlanGuideBtn = CreateActionButton(pPlan, 94, 22, "Spec Guide", function()
        if NS.GuideReferenceUI and NS.GuideReferenceUI.Show then
            NS.GuideReferenceUI:Show()
        end
    end)
    pPlanGuideBtn:SetPoint("LEFT", pPlanTreeBtn, "RIGHT", 6, 0)

    local pPlanAdvBtn = CreateActionButton(pPlan, 134, 22, "Full Plan Builder...", function()
        if NS.PlanBuilder and NS.PlanBuilder.Show then
            NS.PlanBuilder:Show()
        end
    end)
    pPlanAdvBtn:SetPoint("LEFT", pPlanGuideBtn, "RIGHT", 6, 0)

    local pPlanUrlBtn = CreateActionButton(pPlan, 118, 22, "Copy Source URL", function()
        local grp = (NS.TalentAdvisor and NS.TalentAdvisor.GetActiveSpecGroup) and NS.TalentAdvisor:GetActiveSpecGroup() or 1
        local b = (NS.TalentAdvisor and NS.TalentAdvisor.GetSelectedBuild) and NS.TalentAdvisor:GetSelectedBuild(grp) or nil
        if NS.PlanBuilder and NS.PlanBuilder.GetSourceInfo and NS.PlanBuilder.ShowSourceUrlPopup then
            local info = NS.PlanBuilder:GetSourceInfo(grp, b)
            NS.PlanBuilder:ShowSourceUrlPopup(info and info.name or "Source", info and info.url or "")
        end
    end)
    pPlanUrlBtn:SetPoint("BOTTOMRIGHT", -14, 10)
    pPlan.urlBtn = pPlanUrlBtn

    -- ==========================================
    -- STEP 6: LIVE TEST & FINISH
    -- ==========================================
    local p5 = CreateFrame("Frame", nil, content)
    p5:SetAllPoints()
    OB.stepPanels[6] = p5

    local p5Title = p5:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p5Title:SetPoint("TOPLEFT", 14, -12)
    p5Title:SetText("|cffffd100Step 6: Run Live Verification Tests & Finish Setup|r")

    local p5Desc = p5:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p5Desc:SetPoint("TOPLEFT", p5Title, "BOTTOMLEFT", 0, -6)
    p5Desc:SetWidth(475)
    p5Desc:SetJustifyH("LEFT")
    p5Desc:SetText("Stand at a Mailbox or Bank and click below to test bundled shipments (e.g. Cloth + Enchanting together), self-mail blocking, and sorting. Each batch requires 1 click on Send.")

    local bStage = CreateActionButton(p5, 222, 26, "1. Stage Mailbox Shipment", function()
        NS.MailRouter:StageNextBatch(nil)
    end)
    bStage:SetPoint("TOPLEFT", p5Desc, "BOTTOMLEFT", 0, -14)

    local bPrevAlt = CreateActionButton(p5, 24, 26, "<", function()
        if NS.MailRouter.CyclePrevTarget then
            NS.MailRouter:CyclePrevTarget()
        else
            NS.MailRouter:CycleNextTarget()
        end
    end)
    bPrevAlt:SetPoint("LEFT", bStage, "RIGHT", 14, 0)

    local bNextAlt = CreateActionButton(p5, 168, 26, "2. Switch Waiting Alt", function()
        NS.MailRouter:CycleNextTarget()
    end)
    bNextAlt:SetPoint("LEFT", bPrevAlt, "RIGHT", 3, 0)

    local bNextAltR = CreateActionButton(p5, 24, 26, ">", function()
        NS.MailRouter:CycleNextTarget()
    end)
    bNextAltR:SetPoint("LEFT", bNextAlt, "RIGHT", 3, 0)

    local bBags = CreateActionButton(p5, 222, 26, "3. Sort Bags (/hordeship bags)", function()
        NS.BankSorter:RunSort("bags")
    end)
    bBags:SetPoint("TOPLEFT", bStage, "BOTTOMLEFT", 0, -10)

    local bBank = CreateActionButton(p5, 222, 26, "4. Sort Bank (/hordeship bank)", function()
        NS.BankSorter:RunSort("bank")
    end)
    bBank:SetPoint("LEFT", bBags, "RIGHT", 14, 0)

    local bLedger = CreateActionButton(p5, 222, 26, "5. Wealth Ledger (/hordebank)", function()
        if NS.BankSorter and NS.BankSorter.ShowGoldLedgerWindow then
            NS.BankSorter:ShowGoldLedgerWindow()
        elseif NS.BankSorter and NS.BankSorter.PrintGoldLedger then
            NS.BankSorter:PrintGoldLedger()
        end
    end)
    bLedger:SetPoint("TOPLEFT", bBags, "BOTTOMLEFT", 0, -10)

    local bDiag = CreateActionButton(p5, 222, 26, "6. Copy Bug Report (/he bug)", function()
        if NS.BugReporter and NS.BugReporter.Show then
            local ok, err = pcall(function() NS.BugReporter:Show() end)
            if not ok then
                if NS.RecordError then NS:RecordError("CopyBugReport", err) end
                NS:Print("|cffff4444Bug Reporter error:|r " .. tostring(err))
            end
        else
            NS:Print("|cffff9900BugReporter module not loaded.|r Type |cffffd100/he diag|r to print diagnostics.")
        end
    end)
    bDiag:SetPoint("LEFT", bLedger, "RIGHT", 14, 0)

    local p5Ready = p5:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p5Ready:SetPoint("TOPLEFT", bLedger, "BOTTOMLEFT", 0, -14)
    p5Ready:SetWidth(475)
    p5Ready:SetJustifyH("LEFT")
    p5.readyText = p5Ready

    -- ==========================================
    -- FOOTER NAVIGATION BAR
    -- ==========================================
    local prevBtn = CreateActionButton(f, 92, 26, "< Back", function()
        if OB.currentStep > 1 then
            OB:SetStep(OB.currentStep - 1)
        end
    end)
    prevBtn:SetPoint("BOTTOMLEFT", 14, 14)
    f.prevBtn = prevBtn

    local nextBtn = CreateActionButton(f, 130, 26, "Next >", function()
        if OB.currentStep < OB.totalSteps then
            OB:SetStep(OB.currentStep + 1)
        else
            WOWEngineDB.onboardingCompleted = true
            NS:Print("|cff00ff00Onboarding completed!|r Re-open anytime via |cffffd100/he setup|r or the Minimap button.")
            f:Hide()
        end
    end)
    nextBtn:SetPoint("BOTTOMRIGHT", -14, 14)
    f.nextBtn = nextBtn

    local footerNote = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footerNote:SetPoint("BOTTOM", 0, 21)
    footerNote:SetText("IllusoryBias | Blizzard TOS Compliant | /he setup")

    OB.frame = f
    return f
end

function OB:RefreshCurrentStep()
    if not OB.frame then return end
    local realm, faction = NS:GetContextKeys()
    local player = C.GetPlayerName() or "Player"
    local verTag = (NS and type(NS.FormatVersionTag) == "function") and NS:FormatVersionTag() or tostring(NS.Version or "dev")
    OB.frame.subtitle:SetText(string.format("%s | %s (%s - %s) | Step %d of %d",
        verTag, player, realm, faction, OB.currentStep, OB.totalSteps))

    for i = 1, OB.totalSteps do
        local tab = OB.frame.stepTabs[i]
        if i == OB.currentStep then
            tab:Disable()
            OB.stepPanels[i]:Show()
        else
            tab:Enable()
            OB.stepPanels[i]:Hide()
        end
    end

    if OB.currentStep > 1 then
        OB.frame.prevBtn:Enable()
    else
        OB.frame.prevBtn:Disable()
    end

    if OB.currentStep == OB.totalSteps then
        OB.frame.nextBtn:SetText("Finish Setup")
    else
        OB.frame.nextBtn:SetText("Next >")
    end

    if OB.currentStep == 1 then
        local p1 = OB.stepPanels[1]
        local list = NS.Roster:GetSortedVerifiedList()
        local altoStr = C.IsAltoholicAvailable() and "|cff00ff00Detected|r" or "|cffff9900Not Installed|r"
        p1.summary:SetText(string.format("Verified Characters on %s (%s): |cff00ff00%d|r  |  Altoholic/DataStore: %s",
            realm, faction, #list, altoStr))
        local lines = {}
        for idx, info in ipairs(list) do
            if idx <= 9 then
                local profs = {}
                if info.professions then
                    for pn in pairs(info.professions) do table.insert(profs, pn) end
                end
                local ps = (#profs > 0) and (" [" .. table.concat(profs, ", ") .. "]") or ""
                local selfTag = C.IsCurrentPlayer(info.name) and " |cff00aeff(You)|r" or ""
                table.insert(lines, string.format("- |cffffd100%s|r%s (Lv%d %s, via %s)%s",
                    info.name, selfTag, info.level or 0, info.class or "?", info.source or "scan", ps))
            end
        end
        if #list > 9 then
            table.insert(lines, string.format("...and %d more (click Print Full Roster to Chat).", #list - 9))
        end
        if #lines == 0 then
            table.insert(lines, "Click 'Scan Verified Characters' above to begin.")
        end
        p1.rosterList:SetText(table.concat(lines, "\n"))

    elseif OB.currentStep == 3 then
        local p2 = OB.stepPanels[3]
        local list = NS.Roster:GetSortedVerifiedList()
        local selIsBank = false
        if #list == 0 then
            if p2.charBtn then p2.charBtn:SetText("|cffff9900No characters — run Step 1 Scan|r") end
            if p2.bankBtn then p2.bankBtn:SetText("Set Current as BankAlt") end
        else
            if OB.step2CharIndex < 1 or OB.step2CharIndex > #list then
                OB.step2CharIndex = 1
            end
            local picked = list[OB.step2CharIndex]
            local selfTag = C.IsCurrentPlayer(picked.name) and " (You)" or ""
            if p2.charBtn then
                p2.charBtn:SetText(string.format("[%d/%d] %s%s", OB.step2CharIndex, #list, picked.name, selfTag))
            end
            selIsBank = NS.Roster:HasTargetInCategory("BankAlt", picked.name)
            if p2.bankBtn then
                if selIsBank then
                    p2.bankBtn:SetText("Remove BankAlt Role")
                else
                    p2.bankBtn:SetText("Set Selected as BankAlt")
                end
            end
        end
        if p2.cbBankLockboxes then
            p2.cbBankLockboxes:Refresh()
            if selIsBank then
                p2.cbBankLockboxes:Enable()
                p2.cbBankLockboxes:SetAlpha(1.0)
                if p2.cbBankLockboxes.labelText then p2.cbBankLockboxes.labelText:SetAlpha(1.0) end
            else
                p2.cbBankLockboxes:Disable()
                p2.cbBankLockboxes:SetAlpha(0.45)
                if p2.cbBankLockboxes.labelText then p2.cbBankLockboxes.labelText:SetAlpha(0.55) end
            end
        end
        local bankList = NS.Roster:GetCategoryTargets("BankAlt")
        local bankStr = (#bankList > 0) and table.concat(bankList, ", ") or "|cffff9900Not set yet|r"
        local lbBankList = NS.Roster:GetCategoryTargets("BankAltLockboxes")
        local lbStr = (#lbBankList > 0) and ("|cff00ff00" .. table.concat(lbBankList, ", ") .. "|r") or "|cffaaaaaaOff (default: Highest-level Lockpicking Rogue)|r"
        local fp = NS:GetFactionProfile()
        local activeMod = fp.suiteName .. " (" .. fp.plan .. ")"
        p2.info:SetText(string.format(
            "Registered BankAlt(s): |cff00ff00%s|r\nLockboxes BankAlt Override: %s\nFaction Module: |cff00aeff%s|r\nBrand Handle: |cffffd100%s|r (Integrated across Core + Faction Modules)",
            bankStr, lbStr, activeMod, WOWEngineDB.brandHandle or "Illusorybias"
        ))

    elseif OB.currentStep == 4 then
        local p3 = OB.stepPanels[4]
        local list = NS.Roster:GetSortedVerifiedList()
        if #list == 0 then
            p3.charBanner:SetText("|cffff9900No verified characters — run Step 1 Scan|r")
            p3.phaseTxt:SetText("Click Step 1 -> Scan Verified Characters first.")
            p3.p1Btn:SetText("Unscanned")
            p3.p2Btn:SetText("Unscanned")
            p3.p1Share:SetText("")
            p3.p2Share:SetText("")
            p3.p1ShareBtn:Hide()
            p3.p2ShareBtn:Hide()
            p3.subTxt:SetText("")
            p3.mcTxt:SetText("")
        else
            if OB.step3CharIndex < 1 or OB.step3CharIndex > #list then
                OB.step3CharIndex = 1
            end
            local info = list[OB.step3CharIndex]
            local prof = NS.Roster:GetCharacterProfessionProfile(info.name)
            local selfTag = C.IsCurrentPlayer(info.name) and " |cff00aeff(You)|r" or ""
            p3.charBanner:SetText(string.format("[%d/%d] |cff00ff00%s|r%s (Lv%d %s)",
                OB.step3CharIndex, #list, info.name, selfTag, prof.level, prof.class))

            if prof.phase == 1 then
                p3.phaseTxt:SetText("|cffff9900Phase 1 (New / Unlearned):|r No professions detected yet. Click Primary Prof 1 or 2 to pick what you plan to learn.")
            elseif prof.phase == 2 then
                p3.phaseTxt:SetText("|cff00ff00Phase 2 (Learned & Auto-Mapped):|r Professions detected and mapped to mail routing automatically.")
            else
                p3.phaseTxt:SetText("|cff00aeffPhase 3 (Mastercraft Guided):|r Learned professions synced with Mastercraft for leveling use & profitability.")
            end

            local function applyProfSlot(slotData, mainBtn, shareBtn, shareLbl, slotNum)
                if not slotData then
                    mainBtn:SetText("|cffaaaaaaNone Detected (Click to Plan)|r")
                    shareBtn:Hide()
                    shareLbl:SetText("")
                    shareLbl:Show()
                    if slotNum == 1 then p3.p1SharedProf, p3.p1SharedCat = nil, nil else p3.p2SharedProf, p3.p2SharedCat = nil, nil end
                    return
                end

                if slotData.learned then
                    mainBtn:SetText(string.format("|cff00ff00%s|r |cffffd100(%d)|r", slotData.name, slotData.rank))
                else
                    mainBtn:SetText(string.format("|cffff9900Planned: %s|r", slotData.name))
                end

                local cats = NS.Roster:GetCategoriesForProfession(slotData.name)
                local primaryCat = cats[1]
                local active, pool = {}, {}
                if primaryCat then
                    active, pool = NS.Roster:GetSharedPoolForProfession(slotData.name, primaryCat)
                end
                local totalShared = #active + #pool

                if slotNum == 1 then
                    p3.p1SharedProf, p3.p1SharedCat = slotData.name, primaryCat
                else
                    p3.p2SharedProf, p3.p2SharedCat = slotData.name, primaryCat
                end

                if primaryCat and totalShared > 1 then
                    -- Shared profession: show ONLY the button to view shared characters & set priority
                    shareLbl:Hide()
                    shareBtn:SetText(string.format("Shared (%d) - Priority", totalShared))
                    shareBtn:Show()
                else
                    shareBtn:Hide()
                    shareLbl:SetText("|cff888888Primary owner|r")
                    shareLbl:Show()
                end
            end

            applyProfSlot(prof.p1, p3.p1Btn, p3.p1ShareBtn, p3.p1Share, 1)
            applyProfSlot(prof.p2, p3.p2Btn, p3.p2ShareBtn, p3.p2Share, 2)

            local subParts = {}
            for _, sName in ipairs({ "Cooking", "Fishing", "First Aid" }) do
                local r = prof.subs and prof.subs[sName]
                if r then
                    table.insert(subParts, "|cff00ff00" .. sName .. " (" .. tostring(r) .. ")|r")
                else
                    table.insert(subParts, "|cff888888" .. sName .. " (Not Learned)|r")
                end
            end
            if string.upper(tostring(info.class or "")) == "ROGUE" and NS.Roster and type(NS.Roster.GetCharacterLockpickingSkill) == "function" then
                local lp = NS.Roster:GetCharacterLockpickingSkill(info.name)
                if lp > 0 then
                    table.insert(subParts, "|cfffff569Lockpicking (" .. tostring(lp) .. ")|r")
                else
                    table.insert(subParts, "|cff888888Lockpicking (Log in to scan)|r")
                end
            end
            if NS.MailRouter and type(NS.MailRouter.GetCharacterFishingPoleSummary) == "function" then
                local poleSummary = NS.MailRouter:GetCharacterFishingPoleSummary(info.name)
                if poleSummary then
                    table.insert(subParts, poleSummary)
                end
            end
            p3.subTxt:SetText("Sub-Professions: " .. table.concat(subParts, "  |  "))
            p3.cbBank:Refresh()
            if p3.cbBankLockboxes then
                local isBankChar = NS.Roster:HasTargetInCategory("BankAlt", info.name)
                p3.cbBankLockboxes:Refresh()
                if isBankChar then
                    p3.cbBankLockboxes:Enable()
                    p3.cbBankLockboxes:SetAlpha(1.0)
                    if p3.cbBankLockboxes.labelText then p3.cbBankLockboxes.labelText:SetAlpha(1.0) end
                else
                    p3.cbBankLockboxes:Disable()
                    p3.cbBankLockboxes:SetAlpha(0.45)
                    if p3.cbBankLockboxes.labelText then p3.cbBankLockboxes.labelText:SetAlpha(0.55) end
                end
            end
            p3.cbDisenchantBoE:Refresh()
            p3.cbExcludeWave:Refresh()
            p3.cbExcludeMail:Refresh()

            local mcAvail = C.IsMastercraftAvailable()
            local mcMode = (WOWEngineDB.mastercraftPriority == "profit") and "Profitability (AH Value)" or "Leveling Use (Skill-Up)"
            p3.mcBtn:SetText("Mastercraft: " .. ((WOWEngineDB.mastercraftPriority == "profit") and "Profitability" or "Leveling Use"))
            p3.mcTxt:SetText(string.format(
                "|cff00aeffMastercraft Bridge:|r %s  |  Focus: |cffffd100%s|r\nTip: Once learned, mats route automatically to this character. Use Custom Additions for extra items (e.g. Dyes, Potions).",
                mcAvail and "|cff00ff00Connected|r" or "|cffaaaaaaInstall Mastercraft for 1-300 profit guidance|r",
                mcMode
            ))
        end

        local customCount = #NS:GetCustomRules()
        p3.customBtn:SetText(string.format("Custom Additions (%d)...", customCount))

        -- FU-047: Refresh per-character Custom Exclusions count & inline preview
        local selChar = (list and list[OB.step3CharIndex] and list[OB.step3CharIndex].name) or (C and C.GetPlayerName and C.GetPlayerName())
        local charExcl = (NS.Roster and NS.Roster.GetCustomExclusionsForChar) and NS.Roster:GetCustomExclusionsForChar(selChar) or {}
        if p3.exclBtn then
            p3.exclBtn:SetText(string.format("Custom Exclusions (%d)...", #charExcl))
        end
        if p3.exclSummaryTxt then
            if #charExcl == 0 then
                p3.exclSummaryTxt:SetText(string.format("|cfff5a623Exclusions (%s):|r |cff888888None (items route normally)|r", tostring(selChar or "Char")))
            else
                local preview = {}
                for i = 1, math.min(3, #charExcl) do
                    table.insert(preview, tostring(charExcl[i].keyword or "?"))
                end
                local extra = (#charExcl > 3) and (" (+" .. tostring(#charExcl - 3) .. ")") or ""
                p3.exclSummaryTxt:SetText(string.format("|cfff5a623Exclusions (%s):|r |cffffffff%s%s|r",
                    tostring(selChar or "Char"), table.concat(preview, ", "), extra))
            end
        end

        -- FU-049 & FU-050: Refresh Comprehension Scroll & Per-Character Rep BoE routing buttons/summary
        local compMode, compTarget = "bankalt", nil
        if NS.Roster and type(NS.Roster.GetComprehensionDefaultRoute) == "function" then
            compMode, compTarget = NS.Roster:GetComprehensionDefaultRoute()
        end
        local compOv = (NS.Roster and NS.Roster.GetComprehensionScrollOverrides) and NS.Roster:GetComprehensionScrollOverrides() or {}
        local compShort = (compMode == "mage" and (compTarget or "Mage")) or (compMode == "bankalt" and "BankAlt") or "Off"
        if p3.compBtn then
            p3.compBtn:SetText(string.format("Scrolls (%d)...", #compOv))
        end
        local repSummary = (NS.Roster and NS.Roster.GetRepSummaryLabel) and NS.Roster:GetRepSummaryLabel(selChar) or "Keep"
        if p3.repBtn then
            p3.repBtn:SetText("Rep: " .. tostring(repSummary))
        end
        if p3.repScrollSummaryTxt then
            p3.repScrollSummaryTxt:SetText(string.format("|cff69ccf0Scrolls:|r %s  |  |cfff5a623Rep (%s):|r %s",
                tostring(compShort), tostring(selChar or "Char"), tostring(repSummary)))
        end

    elseif OB.currentStep == 5 then
        local p4 = OB.stepPanels[5]
        local hasAlto, hasMC, hasQst, hasAuc, missingList = NS:GetCompanionAddonStatus()
        local alto = hasAlto and "|cff00ff00Connected|r" or "|cffff5555Missing|r"
        local mc = hasMC and "|cff00ff00Connected|r" or "|cffff5555Missing|r"
        local qst = hasQst and "|cff00ff00Connected|r" or "|cffff5555Missing|r"
        local auc = hasAuc and "|cff00ff00Connected|r" or "|cffff5555Missing|r"
        local warnHdr = (#missingList > 0)
            and ("|cffff9900Warning: Missing " .. tostring(#missingList) .. "/4 companion addons! Click 'Copy CurseForge Links' below.|r\n")
            or "|cff00ff88All 4/4 recommended companion addons are connected!|r\n"
        p4.statusText:SetText(string.format(
            "%s" ..
            "Altoholic: %s  |  Mastercraft: %s  |  Questie: %s  |  Auctionator: %s\n\n" ..
            "|cffff9900What will not work well without them:|r\n" ..
            "- |cffffd100Without Altoholic:|r Offline alt bag/fishing-pole routing, played-time priority & automatic roster/profession sync are limited.\n" ..
            "- |cffffd100Without Mastercraft:|r Queued reagent holds, favorite/profit ranking & cross-alt yellow/orange recipe checks fall back to skill brackets.\n" ..
            "- |cffffd100Without Questie:|r Docked Wave Heading on the Questie Quest List falls back to Blizzard's default tracker or standalone HUD.\n" ..
            "- |cffffd100Without Auctionator:|r Auction hold protection (preventing AH-flagged items from being mailed) & live AH price/profitability checks are disabled.",
            warnHdr, alto, mc, qst, auc
        ))
        p4.cbAlto:Refresh()
        p4.cbMC:Refresh()
        p4.cbAuc:Refresh()
        p4.cbKeepOwn:Refresh()
        if p4.cbMailEqBoE then p4.cbMailEqBoE:Refresh() end
        if WOWEngineDB.multiAltMode == "roundrobin" then
            p4.modeBtn:SetText("Multi-Alt: Round-Robin (Split)")
        else
            p4.modeBtn:SetText("Multi-Alt: Priority (Alt #1)")
        end

    elseif OB.currentStep == 2 then
        local pPlan = OB.stepPanels[2]
        local ta = NS.TalentAdvisor
        local grp = (ta and ta.GetActiveSpecGroup) and ta:GetActiveSpecGroup() or 1
        local build = (ta and ta.GetSelectedBuild) and ta:GetSelectedBuild(grp) or nil
        local summary = (ta and ta.GetActiveGuideSummary) and ta:GetActiveGuideSummary(build, grp) or nil
        local plan = (NS.PlanBuilder and NS.PlanBuilder.GetPlan) and NS.PlanBuilder:GetPlan() or (WOWEngineDB and WOWEngineDB.userPlan) or {}

        local activeSrcTag = (summary and (summary.sourceTag or summary.sourceLabel))
            or (type(build) == "table" and (build.sourceTag or build.sourceName))
            or "WOWENGINE"
        local isCustom = (type(build) == "table" and build.isCustom) or false
        local rotTxt = (summary and summary.rotationIndex and summary.rotationTotal)
            and string.format("Spec %d/%d • %s", summary.rotationIndex, summary.rotationTotal, tostring(activeSrcTag))
            or tostring(activeSrcTag)
        local specLbl = (type(build) == "table" and build.label) or "Select Spec"
        pPlan.specBtn:SetText(string.format("%s — %s", rotTxt, specLbl))

        -- Highlight matching source button
        for _, item in ipairs(pPlan.srcBtns or {}) do
            local isSel = (isCustom and item.key == "CUSTOM") or ((not isCustom) and (string.upper(tostring(activeSrcTag)) == item.key))
            item.btn:SetText((isSel and "|cff00ff00[X]|r " or "") .. item.label)
        end

        -- Highlight active Level Bracket preference
        local curBrk = (type(plan) == "table" and plan.levelBracket) or "auto"
        for _, item in ipairs(pPlan.bracketBtns or {}) do
            local isSel = (curBrk == item.id)
            item.btn:SetText((isSel and "|cff00ff00[X]|r " or "") .. item.label)
        end

        -- Toggle Custom Spec input box & cleanly adjust Guide Card top anchor (zero overlap)
        pPlan.guideCard:ClearAllPoints()
        pPlan.guideCard:SetPoint("BOTTOMLEFT", pPlan, "BOTTOMLEFT", 14, 40)
        pPlan.guideCard:SetPoint("BOTTOMRIGHT", pPlan, "BOTTOMRIGHT", -14, 40)
        if isCustom then
            pPlan.customBox:Show()
            pPlan.guideCard:SetPoint("TOPLEFT", pPlan, "TOPLEFT", 14, -230)
            pPlan.guideCard:SetPoint("TOPRIGHT", pPlan, "TOPRIGHT", -14, -230)
            local cName = (grp == 2) and (plan.secondaryCustomSpecName or "") or (plan.customSpecName or "")
            local cSrc = (grp == 2) and (plan.secondaryCustomSourceName or "") or (plan.customSourceName or "")
            local cUrl = (grp == 2) and (plan.secondaryCustomSourceUrl or "") or (plan.customSourceUrl or "")
            if not pPlan.customBox.ebName:HasFocus() then pPlan.customBox.ebName:SetText(cName) end
            if not pPlan.customBox.ebSrc:HasFocus() then pPlan.customBox.ebSrc:SetText(cSrc) end
            if not pPlan.customBox.ebUrl:HasFocus() then pPlan.customBox.ebUrl:SetText(cUrl) end
        else
            pPlan.customBox:Hide()
            pPlan.guideCard:SetPoint("TOPLEFT", pPlan, "TOPLEFT", 14, -162)
            pPlan.guideCard:SetPoint("TOPRIGHT", pPlan, "TOPRIGHT", -14, -162)
        end

        local slotPart = (summary and summary.slot and summary.slot ~= "") and ("  |  Slot: |cff00ff00" .. tostring(summary.slot) .. "|r") or ""
        local pdfTxt = (summary and (summary.pdfFile or summary.pdf)) or "(None)"
        local urlTxt = (summary and summary.url and summary.url ~= "") and summary.url or "(Local / No external URL)"
        local noteTxt = (summary and summary.notes and summary.notes ~= "") and ("\n|cff88ff88Notes:|r " .. tostring(summary.notes)) or ""
        pPlan.guideCardTxt:SetText(string.format(
            "|cff00aeffTracked Guide Binding (Group %d — Saved Automatically):|r\n" ..
            "  |cffffd100Source Tag:|r %s[%s]|r   |   |cffffd100Role:|r %s%s\n" ..
            "  |cffffd100Point Split:|r |cff00ff00%s|r   |   |cffffd100Level Bracket:|r |cff88ccff%s|r\n" ..
            "  |cffffd100Companion PDF:|r |cffd8e4f5%s|r\n" ..
            "  |cffffd100Source URL:|r |cff4dc3ff%s|r%s",
            grp,
            tostring((summary and summary.sourceColor) or "|cff00aeff"), tostring(activeSrcTag),
            tostring((type(build) == "table" and build.role) or "DPS"), slotPart,
            tostring((summary and summary.allocation) or "51/51"),
            tostring((summary and summary.bracketLabel) or "Lv 10-60"),
            tostring(pdfTxt), tostring(urlTxt), noteTxt
        ))

    elseif OB.currentStep == 6 then
        local p5 = OB.stepPanels[6]
        local rules = NS:GetActiveRules()
        local mappedCats = 0
        for _, cat in ipairs(NS.CATEGORIES) do
            local t = rules[cat.key]
            if type(t) == "table" and #t > 0 then
                mappedCats = mappedCats + 1
            end
        end
        local customCount = #NS:GetCustomRules()
        local ta = NS.TalentAdvisor
        local b = (ta and ta.GetSelectedBuild) and ta:GetSelectedBuild() or nil
        local sum = (ta and ta.GetActiveGuideSummary) and ta:GetActiveGuideSummary(b) or nil
        local specLine = (b and sum)
            and string.format("\nActive Plan: |cffffd100%s|r  |cff00aeff[%s]|r  |cff88ccff[%s]|r",
                tostring(b.label or "Spec"), tostring(sum.sourceTag or "WOWENGINE"), tostring(sum.bracketLabel or "Lv 10-60"))
            or ""
        p5.readyText:SetText(string.format(
            "Status: |cff00ff00%d|r verified alts | |cff00ff00%d|r categories mapped | |cff00ff00%d|r custom additions.%s\nClick |cffffd100Finish Setup|r once your mailbox test sends cleanly.",
            NS.Roster:GetVerifiedCount(), mappedCats, customCount, specLine
        ))
    end
end

function OB:SetStep(stepNum)
    OB.currentStep = math.max(1, math.min(OB.totalSteps, stepNum or 1))
    OB:RefreshCurrentStep()
end

function OB:Show(stepNum)
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("onboarding")
    end
    local f = OB:BuildFrame()
    if stepNum then
        OB.currentStep = stepNum
    end
    NS.Roster:ScanAll(true)
    -- Default Step 3/4 character selectors: when opening Step 4 from Mailbox, pre-select the Mailbox recipient!
    local list = NS.Roster:GetSortedVerifiedList()
    local mailRecip = (OB.currentStep == 4 and NS.MailRouter and type(NS.MailRouter.GetActiveSelectedRecipient) == "function")
        and NS.MailRouter:GetActiveSelectedRecipient() or nil
    local matchedMail = false
    for i, info in ipairs(list) do
        if C.IsCurrentPlayer(info.name) then
            OB.step2CharIndex = i
            if not matchedMail then
                OB.step3CharIndex = i
            end
        end
        if mailRecip and C.IsSameCharacter(info.name, mailRecip) then
            OB.step3CharIndex = i
            matchedMail = true
        end
    end
    OB:RefreshCurrentStep()
    f:Show()
    f:Raise()
end

function OB:Toggle()
    local f = OB:BuildFrame()
    if f:IsShown() then
        f:Hide()
    else
        OB:Show(OB.currentStep)
    end
end

function OB:RefreshIfShown()
    if OB.frame and OB.frame:IsShown() then
        OB:RefreshCurrentStep()
    end
end
