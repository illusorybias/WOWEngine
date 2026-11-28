local addonName, NS = ...
NS.GuideReferenceUI = {}
local GR = NS.GuideReferenceUI

GR.frame = nil
GR.selectedMacroIdx = 1

local function SetSolidColor(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a)
    else
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        tex:SetVertexColor(r, g, b, a)
    end
end

local function FormatCapSummary(caps)
    if type(caps) ~= "table" then return "Standard Class Caps" end
    local parts = {}
    if caps.defense and caps.defense > 0 then
        table.insert(parts, "Defense: |cffffd100" .. tostring(caps.defense) .. "|r")
    end
    if caps.meleeHit and caps.meleeHit > 0 then
        table.insert(parts, "Melee/Ranged Hit: |cffffd100" .. tostring(caps.meleeHit) .. "%|r")
    end
    if caps.spellHit and caps.spellHit > 0 then
        table.insert(parts, "Spell Hit: |cffffd100" .. tostring(caps.spellHit) .. "%|r")
    end
    if caps.critTarget and caps.critTarget > 0 then
        table.insert(parts, "Crit Target: |cffffd100" .. tostring(caps.critTarget) .. "%|r")
    end
    if #parts == 0 then return "Standard Class Caps" end
    return table.concat(parts, "   |   ")
end

local function BuildOrderSummaryLines(build)
    if not build or type(build.order) ~= "table" or #build.order == 0 then
        return "Open your Talent Tree (N) to view live step-by-step picks."
    end
    local byTab = { [1] = {}, [2] = {}, [3] = {} }
    local tabTotals = { [1] = 0, [2] = 0, [3] = 0 }
    local seenRanks = {}

    for _, step in ipairs(build.order) do
        local tabIdx = tonumber(step[1]) or 1
        local name = tostring(step[2] or "?")
        local rank = tonumber(step[3]) or 1
        if byTab[tabIdx] then
            local key = tabIdx .. ":" .. string.lower(name)
            local prev = seenRanks[key] or 0
            local delta = math.max(0, rank - prev)
            seenRanks[key] = prev + delta
            tabTotals[tabIdx] = tabTotals[tabIdx] + delta
            table.insert(byTab[tabIdx], string.format("%s (%d)", name, rank))
        end
    end

    local out = {}
    table.insert(out, string.format("|cffffd100Point Split:|r |cff00ff00%d / %d / %d|r", tabTotals[1], tabTotals[2], tabTotals[3]))
    for t = 1, 3 do
        if #byTab[t] > 0 then
            table.insert(out, string.format("  |cff00aeffTree %d (%d pts):|r %s", t, tabTotals[t], table.concat(byTab[t], " -> ")))
        end
    end
    return table.concat(out, "\n")
end

function GR:UpdateMacroBox(macros)
    local f = GR.frame
    if not f then return end
    macros = (type(macros) == "table" and #macros > 0) and macros or { { title = "Start Attack", body = "/startattack" } }
    if GR.selectedMacroIdx < 1 or GR.selectedMacroIdx > #macros then
        GR.selectedMacroIdx = 1
    end

    for i = 1, 3 do
        local btn = f.macroBtns[i]
        local m = macros[i]
        if m then
            btn:SetText((i == GR.selectedMacroIdx and "|cff00ff00[x]|r " or "") .. "Macro " .. tostring(i))
            btn:Show()
        else
            btn:Hide()
        end
    end

    local cur = macros[GR.selectedMacroIdx] or macros[1]
    f.macroTitle:SetText("|cffffd100Selected Macro:|r |cff00ff00" .. tostring(cur.title or "Macro") .. "|r  |cffaaaaaa(100% TOS-compliant native slash commands — Ctrl+C to copy)|r")
    pcall(function() f.macroEdit:SetText(tostring(cur.body or "")) end)
end

function GR:Refresh(buildOverride)
    local f = GR.frame
    if not f then return end

    local _, classToken = UnitClass and UnitClass("player") or nil, "WARRIOR"
    local build = buildOverride
    if not build and NS.TalentAdvisor and NS.TalentAdvisor.GetSelectedBuild then
        local ok, b = pcall(function() return NS.TalentAdvisor:GetSelectedBuild() end)
        if ok and b then build = b end
    end

    local guide = nil
    if NS.GuideReferenceData and NS.GuideReferenceData.GetSpecGuide then
        local ok, g, resolvedB = pcall(function() return NS.GuideReferenceData:GetSpecGuide(classToken, build) end)
        if ok then
            guide = g
            build = resolvedB or build
        end
    end
    guide = guide or {
        summary = "Select a spec to view its WoW Forever reference guide.",
        tierNotes = "",
        statNotes = "",
        gearNotes = "",
        macros = {},
    }

    local activeGrp = (NS.TalentAdvisor and NS.TalentAdvisor.GetActiveSpecGroup) and NS.TalentAdvisor:GetActiveSpecGroup() or 1
    local grpLabel = (activeGrp == 2) and "Secondary Spec (Group 2)" or "Primary Spec (Group 1)"
    local planLabel = (NS.PlanBuilder and NS.PlanBuilder.GetPlanDisplayLabel) and NS.PlanBuilder:GetPlanDisplayLabel(activeGrp) or "PvE"
    local specLabel = (build and build.label) or "Class Pre-Load"
    local roleLabel = (build and build.role) or "DPS"

    f.title:SetText("|cff00aeffWOWEngine|r |cffffd100In-Game Guide & Reference|r")
    f.sub:SetText(string.format("%s  |  Active Focus: |cff00ff00%s|r  |  WoW Forever (16001)", grpLabel, planLabel))
    f.specBtn:SetText(specLabel .. " (" .. roleLabel .. ")")
    if f.sourceBadge and NS.PlanBuilder and NS.PlanBuilder.GetSourceInfo then
        f.sourceBadge:SetSource(NS.PlanBuilder:GetSourceInfo(activeGrp, build))
    end

    local gi = NS.GuideIndex
    local idxRec = (gi and gi.ResolveActiveGuide) and gi:ResolveActiveGuide(classToken, build, activeGrp) or nil
    local idxLine = ""
    if idxRec then
        local srcLbl = (gi and gi.GetSourceLabel) and gi:GetSourceLabel(idxRec.sourceKey) or tostring(idxRec.sourceLabel or "CUSTOM")
        local slotStr = (idxRec.slot and idxRec.slot ~= "") and ("  |  Slot: |cff00ff00" .. tostring(idxRec.slot) .. "|r") or ""
        idxLine = string.format("|cff00aeffMaster Guide Index (Patch %s — %d Guides):|r |cffffd100[%s]|r  %s%s\n|cffaaaaaaPDF:|r %s",
            tostring(idxRec.patch or "1.60.1.71139"), tonumber(gi and gi.TOTAL_GUIDES) or 209,
            srcLbl, tostring(idxRec.allocation or "51/51"), slotStr, tostring(idxRec.pdf or ""))
    end

    local sections = {
        idxLine,
        idxLine ~= "" and "" or nil,
        "|cffffd1001. ROLE & SPEC SUMMARY|r",
        tostring(guide.summary or ""),
        "",
        "|cffffd1002. 51-POINT TIER BREAKDOWN & LEVELING ORDER|r",
        tostring(guide.tierNotes or ""),
        BuildOrderSummaryLines(build),
        "",
        "|cffffd1003. STAT PRIORITIES & CAPS|r",
        "|cff00aeffPriority:|r " .. tostring((build and build.priority) or "Class Standard"),
        "|cff00aeffTargets:|r " .. FormatCapSummary(build and build.caps),
        tostring(guide.statNotes or ""),
        "",
        "|cffffd1004. WEAPON & GEAR SETUP|r",
        "|cff00aeffLoadout:|r " .. tostring((build and build.weapon) or "Class Standard"),
        tostring(guide.gearNotes or ""),
    }

    local cleanSections = {}
    for i = 1, 17 do
        if sections[i] ~= nil then
            table.insert(cleanSections, sections[i])
        end
    end
    local fullText = table.concat(cleanSections, "\n")
    f.bodyText:SetText(fullText)
    local h = (f.bodyText.GetStringHeight and f.bodyText:GetStringHeight()) or 320
    f.scrollChild:SetHeight(math.max(260, math.ceil(h) + 24))
    pcall(function()
        if f.scrollFrame and f.scrollFrame.UpdateScrollChildRect then
            f.scrollFrame:UpdateScrollChildRect()
        end
    end)

    f.currentMacros = guide.macros or {}
    GR:UpdateMacroBox(f.currentMacros)
end

function GR:BuildFrame()
    if GR.frame then return GR.frame end

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineGuideReferenceFrame", UIParent, template)
    f:SetSize(596, 512)
    -- Safely centered on UIParent so it never overlaps Blizzard Talent/Character tabs or bottom action bars
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(155)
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
    else
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        SetSolidColor(bg, 0.04, 0.09, 0.19, 0.98)
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEngineGuideReferenceFrame")
    end

    -- Official Blizzard Blue-and-Gold Header Banner
    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(46)
    SetSolidColor(headerBg, 0.06, 0.16, 0.34, 0.96)

    local goldRail = f:CreateTexture(nil, "OVERLAY")
    goldRail:SetPoint("TOPLEFT", headerBg, "BOTTOMLEFT", 0, 0)
    goldRail:SetPoint("TOPRIGHT", headerBg, "BOTTOMRIGHT", 0, 0)
    goldRail:SetHeight(1)
    SetSolidColor(goldRail, 0.95, 0.78, 0.18, 0.85)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local sourceBadge = nil
    if NS.PlanBuilder and NS.PlanBuilder.CreateSourceBadge then
        sourceBadge = NS.PlanBuilder:CreateSourceBadge(f, false)
        sourceBadge:SetPoint("RIGHT", closeBtn, "LEFT", -8, -1)
    end
    f.sourceBadge = sourceBadge

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -10)
    if sourceBadge then
        title:SetPoint("RIGHT", sourceBadge, "LEFT", -10, 0)
    else
        title:SetPoint("RIGHT", closeBtn, "LEFT", -10, 0)
    end
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    if sourceBadge then
        sub:SetPoint("RIGHT", sourceBadge, "LEFT", -10, 0)
    else
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -10, 0)
    end
    sub:SetJustifyH("LEFT")
    if sub.SetWordWrap then sub:SetWordWrap(false) end
    f.sub = sub

    -- Spec Selector & Quick Links Row
    local prevBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    prevBtn:SetSize(24, 22)
    prevBtn:SetPoint("TOPLEFT", 14, -58)
    prevBtn:SetText("<")
    prevBtn:SetScript("OnClick", function()
        GR.selectedMacroIdx = 1
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            pcall(function() NS.TalentAdvisor:CycleBuild(-1) end)
        end
        GR:Refresh()
    end)

    local specBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specBtn:SetSize(316, 22)
    specBtn:SetPoint("LEFT", prevBtn, "RIGHT", 2, 0)
    specBtn:SetScript("OnClick", function()
        GR.selectedMacroIdx = 1
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            pcall(function() NS.TalentAdvisor:CycleBuild(1) end)
        end
        GR:Refresh()
    end)
    f.specBtn = specBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(24, 22)
    nextBtn:SetPoint("LEFT", specBtn, "RIGHT", 2, 0)
    nextBtn:SetText(">")
    nextBtn:SetScript("OnClick", function()
        GR.selectedMacroIdx = 1
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            pcall(function() NS.TalentAdvisor:CycleBuild(1) end)
        end
        GR:Refresh()
    end)

    local fullTreeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    fullTreeBtn:SetSize(96, 22)
    fullTreeBtn:SetPoint("LEFT", nextBtn, "RIGHT", 8, 0)
    fullTreeBtn:SetText("View Full Tree")
    fullTreeBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.OpenFullTreePreview then
            pcall(function() NS.TalentAdvisor:OpenFullTreePreview() end)
        end
    end)

    local capsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    capsBtn:SetSize(84, 22)
    capsBtn:SetPoint("LEFT", fullTreeBtn, "RIGHT", 6, 0)
    capsBtn:SetText("Stat Caps")
    capsBtn:SetScript("OnClick", function()
        if NS.StatCapsUI and NS.StatCapsUI.Toggle then
            pcall(function() NS.StatCapsUI:Toggle() end)
        end
    end)

    -- Scrollable Reference Panel (Sections 1-4)
    local contentBox = CreateFrame("Frame", nil, f, template)
    contentBox:SetPoint("TOPLEFT", 14, -88)
    contentBox:SetPoint("TOPRIGHT", -14, -88)
    contentBox:SetHeight(258)
    if contentBox.SetBackdrop then
        pcall(function()
            contentBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            contentBox:SetBackdropColor(0.02, 0.06, 0.13, 0.94)
            contentBox:SetBackdropBorderColor(0.35, 0.65, 0.95, 0.65)
        end)
    end

    local scrollFrame = CreateFrame("ScrollFrame", "WOWEngineGuideRefScroll", contentBox, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 10, -8)
    scrollFrame:SetPoint("BOTTOMRIGHT", -30, 8)
    f.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(520, 320)
    scrollFrame:SetScrollChild(scrollChild)
    f.scrollChild = scrollChild

    local bodyText = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bodyText:SetPoint("TOPLEFT", 0, 0)
    bodyText:SetWidth(516)
    bodyText:SetJustifyH("LEFT")
    bodyText:SetJustifyV("TOP")
    f.bodyText = bodyText

    -- Section 5: Copyable Native Slash-Command Macros Panel
    local macroBox = CreateFrame("Frame", nil, f, template)
    macroBox:SetPoint("TOPLEFT", contentBox, "BOTTOMLEFT", 0, -8)
    macroBox:SetPoint("TOPRIGHT", contentBox, "BOTTOMRIGHT", 0, -8)
    macroBox:SetHeight(112)
    if macroBox.SetBackdrop then
        pcall(function()
            macroBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            macroBox:SetBackdropColor(0.03, 0.08, 0.16, 0.96)
            macroBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.75)
        end)
    end

    local macroHdr = macroBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    macroHdr:SetPoint("TOPLEFT", 10, -7)
    macroHdr:SetText("|cffffd1005. COPYABLE NATIVE MACROS (Slash Commands Only — Zero /run or /script)|r")

    f.macroBtns = {}
    for i = 1, 3 do
        local mb = CreateFrame("Button", nil, macroBox, "UIPanelButtonTemplate")
        mb:SetSize(84, 20)
        mb:SetPoint("TOPRIGHT", -10 - (3 - i) * 88, -4)
        mb:SetText("Macro " .. tostring(i))
        mb:SetScript("OnClick", function()
            GR.selectedMacroIdx = i
            GR:UpdateMacroBox(f.currentMacros)
        end)
        f.macroBtns[i] = mb
    end

    local macroTitle = macroBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    macroTitle:SetPoint("TOPLEFT", 10, -26)
    macroTitle:SetPoint("RIGHT", macroBox, "RIGHT", -10, 0)
    macroTitle:SetJustifyH("LEFT")
    f.macroTitle = macroTitle

    local macroEdit = CreateFrame("EditBox", "WOWEngineGuideMacroEditBox", macroBox)
    macroEdit:SetMultiLine(true)
    macroEdit:SetFontObject("ChatFontNormal")
    macroEdit:SetPoint("TOPLEFT", 10, -44)
    macroEdit:SetPoint("BOTTOMRIGHT", -10, 6)
    macroEdit:SetAutoFocus(false)
    macroEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    macroEdit:SetScript("OnEditFocusGained", function(self)
        pcall(function() self:HighlightText() end)
    end)
    f.macroEdit = macroEdit

    -- Footer Bar
    local copyMacroBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    copyMacroBtn:SetSize(156, 24)
    copyMacroBtn:SetPoint("BOTTOMLEFT", 14, 12)
    copyMacroBtn:SetText("Select Macro (Ctrl+C)")
    copyMacroBtn:SetScript("OnClick", function()
        pcall(function()
            f.macroEdit:SetFocus()
            f.macroEdit:HighlightText()
        end)
    end)

    local planBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    planBtn:SetSize(116, 24)
    planBtn:SetPoint("LEFT", copyMacroBtn, "RIGHT", 8, 0)
    planBtn:SetText("Plan Builder")
    planBtn:SetScript("OnClick", function()
        if NS.PlanBuilder and NS.PlanBuilder.Show then
            pcall(function() NS.PlanBuilder:Show() end)
        end
    end)

    local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFoot:SetSize(84, 24)
    closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
    closeFoot:SetText("Close")
    closeFoot:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    GR.frame = f
    return f
end

function GR:Show(buildOverride)
    local f = GR:BuildFrame()
    GR.selectedMacroIdx = 1
    GR:Refresh(buildOverride)
    f:Show()
    f:Raise()
end

function GR:Toggle(buildOverride)
    local f = GR:BuildFrame()
    if f:IsShown() then
        f:Hide()
    else
        GR:Show(buildOverride)
    end
end

-- Nil-safe event listener: keeps Guide Reference synced on spec swaps or reloads with zero errors
local grEvents = CreateFrame("Frame")
pcall(grEvents.RegisterEvent, grEvents, "PLAYER_ENTERING_WORLD")
pcall(grEvents.RegisterEvent, grEvents, "ACTIVE_TALENT_GROUP_CHANGED")
pcall(grEvents.RegisterEvent, grEvents, "PLAYER_TALENT_UPDATE")
pcall(grEvents.RegisterEvent, grEvents, "TRAIT_CONFIG_UPDATED")
grEvents:SetScript("OnEvent", function()
    if GR.frame and GR.frame:IsShown() then
        pcall(function() GR:Refresh() end)
    end
end)
