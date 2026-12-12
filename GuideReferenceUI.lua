local addonName, NS = ...
NS.GuideReferenceUI = {}
local GR = NS.GuideReferenceUI

-- Hot-path Lua stdlib localization (FU-068 / OPT-5)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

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

local function GetPlayerClassTokenSafe()
    if UnitClass then
        local ok, _, cTok = pcall(UnitClass, "player")
        if ok and type(cTok) == "string" and cTok ~= "" then
            return cTok
        end
    end
    return "WARRIOR"
end

-- Nil-safe single-line button text fitter (prevents overlap against < / > buttons)
local function FitButtonTextSafe(btn, rawText, padX)
    if type(btn) ~= "table" or not btn.SetText then return end
    local label = tostring(rawText or "")
    btn:SetText(label)
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end

    padX = padX or 8
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", padX, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -padX, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end

    local btnW = (btn.GetWidth and tonumber(btn:GetWidth())) or 300
    local maxW = math.max(40, btnW - (padX * 2))
    local fontPath, _, fontFlags = fs:GetFont()
    fontPath = fontPath or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local fits = false
    for _, size in ipairs({ 11, 10, 9 }) do
        pcall(fs.SetFont, fs, fontPath, size, fontFlags)
        local textW = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
            or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
        if textW <= maxW then
            fits = true
            break
        end
    end
    if not fits and string.len(label) > 6 then
        local trimmed = label
        while string.len(trimmed) > 6 do
            trimmed = string.sub(trimmed, 1, string.len(trimmed) - 2)
            btn:SetText(trimmed .. "...")
            local textW = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
                or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
            if textW <= maxW then break end
        end
    end
end

-- Nil-safe single-line FontString fitter (prevents header/label collisions against right-side buttons)
local function FitFontStringToWidth(fs, text, maxW, sizes)
    if not fs or not fs.SetText then return end
    fs:SetText(tostring(text or ""))
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
    if type(maxW) ~= "number" or maxW <= 40 then return end
    local fontPath, _, fontFlags = fs:GetFont()
    fontPath = fontPath or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    for _, sz in ipairs(sizes or { 11, 10, 9 }) do
        pcall(fs.SetFont, fs, fontPath, sz, fontFlags)
        local w = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
            or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
        if w <= maxW then
            return
        end
    end
end

-- Aligned with WoW: Forever (1.60.1) unified rules:
-- Melee/Ranged/Judgement Hit: 5.0% PvP / 6.0% Dungeon / 9.0% Raid Boss | Expertise: 6.5% Soft Cap | Defense: 440 Raid Crit-Immunity
local function FormatCapSummary(build)
    local caps = type(build) == "table" and build.caps or nil
    if type(caps) ~= "table" then return "Standard WoW: Forever 1.60.1 Caps" end
    local roleLow = string.lower(tostring((type(build) == "table" and build.role) or ""))
    local isTank = (caps.defense and caps.defense > 0) or (string.find(roleLow, "tank", 1, true) ~= nil)
    local isMelee = isTank or (string.find(roleLow, "melee", 1, true) ~= nil) or (string.find(roleLow, "feral", 1, true) ~= nil)
    local isRanged = (string.find(roleLow, "ranged", 1, true) ~= nil)
    local parts = {}

    if isTank then
        table.insert(parts, "Defense: |cffffd100440|r (Lv 63 Raid Crit-Immune)")
    end
    if (caps.meleeHit and caps.meleeHit > 0) or isMelee or isRanged then
        local hitLbl = isRanged and "Ranged Hit" or "Melee/Judgement Hit"
        table.insert(parts, hitLbl .. ": |cffffd1005% PvP / 6% Dung / 9% Raid|r")
    end
    if isMelee or isTank then
        table.insert(parts, "Expertise: |cffffd1006.5%|r Soft Cap")
    end
    if caps.spellHit and caps.spellHit > 0 then
        table.insert(parts, "Spell Hit: |cffffd1003% PvP / 5% Dung / 16% Raid|r")
    end
    if caps.critTarget and caps.critTarget > 0 then
        table.insert(parts, "Crit Target: |cffffd100" .. tostring(caps.critTarget) .. "%|r")
    end
    if #parts == 0 then return "Standard WoW: Forever 1.60.1 Caps" end
    return table.concat(parts, "   |   ")
end

local function BuildOrderSummaryLines(build)
    if type(build) ~= "table" or type(build.order) ~= "table" or #build.order == 0 then
        local allocTxt = (type(build) == "table" and build.allocation) or "51/51"
        return "|cffffd100Point Split:|r |cff00ff00" .. tostring(allocTxt) .. "|r  |cffaaaaaa(Follow the companion PDF / Spec Guide breakdown)|r"
    end
    local byTab = { [1] = {}, [2] = {}, [3] = {} }
    local tabTotals = { [1] = 0, [2] = 0, [3] = 0 }
    local seenRanks = {}

    for _, step in ipairs(build.order) do
        if type(step) == "table" then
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

    -- Anchor visible macro buttons cleanly right-to-left (Button 1 = Rotation, Buttons 2-4 = Utility Macros)
    local prevBtn = nil
    local leftmostBtn = nil
    local visCount = math.min(4, #macros)
    for i = 4, 1, -1 do
        local btn = f.macroBtns[i]
        if btn then
            if i <= visCount then
                btn:ClearAllPoints()
                if not prevBtn then
                    btn:SetPoint("TOPRIGHT", f.macroBox, "TOPRIGHT", -10, -5)
                else
                    btn:SetPoint("RIGHT", prevBtn, "LEFT", -4, 0)
                end
                local baseLbl = (i == 1) and "Rotation" or ("Macro " .. tostring(i))
                btn:SetText((i == GR.selectedMacroIdx and "|cff00ff00[x]|r " or "") .. baseLbl)
                btn:Show()
                prevBtn = btn
                leftmostBtn = btn
            else
                btn:Hide()
            end
        end
    end

    if f.macroHdr and f.macroBox then
        f.macroHdr:ClearAllPoints()
        f.macroHdr:SetPoint("TOPLEFT", f.macroBox, "TOPLEFT", 10, -8)
        if leftmostBtn then
            f.macroHdr:SetPoint("RIGHT", leftmostBtn, "LEFT", -10, 0)
        else
            f.macroHdr:SetPoint("RIGHT", f.macroBox, "RIGHT", -10, 0)
        end
        local boxW = (f.macroBox.GetWidth and tonumber(f.macroBox:GetWidth())) or 568
        local btnClusterW = (visCount * 68) + (math.max(0, visCount - 1) * 4) + 28
        local hdrAvailW = math.max(120, boxW - btnClusterW)
        FitFontStringToWidth(f.macroHdr, "|cffffd1006. NATIVE ROTATION & UTILITY MACROS (Slash Only)|r", hdrAvailW, { 10, 9, 8 })
    end

    local cur = macros[GR.selectedMacroIdx] or macros[1]
    f.macroTitle:SetText("|cffffd100Selected Macro:|r |cff00ff00" .. tostring(cur.title or "Macro") .. "|r  |cffaaaaaa(100% TOS-compliant native slash commands — Ctrl+C to copy)|r")
    pcall(function() f.macroEdit:SetText(tostring(cur.body or "")) end)
end

function GR:Refresh(buildOverride)
    local f = GR.frame
    if not f then return end

    local classToken = GetPlayerClassTokenSafe()
    local ta = NS.TalentAdvisor
    local activeGrp = (ta and ta.GetActiveSpecGroup) and ta:GetActiveSpecGroup() or 1

    local build = buildOverride
    if not build and ta and ta.GetSelectedBuild then
        local ok, b = pcall(function() return ta:GetSelectedBuild(activeGrp) end)
        if ok and type(b) == "table" then build = b end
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

    -- Resolve the bound Master Guide Index summary strictly from the currently selected spec entry
    local summary = nil
    if ta and type(ta.GetActiveGuideSummary) == "function" then
        local okS, s = pcall(ta.GetActiveGuideSummary, ta, build, activeGrp)
        if okS and type(s) == "table" then
            summary = s
        end
    end

    local gi = NS.GuideIndex or (_G.WOWEngine and _G.WOWEngine.GuideIndex)
    if not summary and type(gi) == "table" and type(gi.ResolveActiveGuide) == "function" then
        local okR, rec = pcall(gi.ResolveActiveGuide, gi, classToken, build, activeGrp)
        if okR and type(rec) == "table" then
            local srcLbl = (gi.GetSourceLabel and gi:GetSourceLabel(rec.sourceTag or rec.sourceKey)) or tostring(rec.sourceTag or "CUSTOM")
            summary = {
                sourceKey = rec.sourceKey or srcLbl,
                sourceTag = srcLbl,
                sourceLabel = srcLbl,
                allocation = rec.allocation or "51/51",
                bracketLabel = "Lv 10-60",
                slot = rec.slot,
                pdf = rec.pdfFile or rec.pdf or "",
                pdfFile = rec.pdfFile or rec.pdf or "",
                patch = rec.patch or gi.PATCH or "1.60.1.71139",
                notes = rec.notes,
                updated = rec.updated,
                url = rec.url,
            }
        end
    end

    local grpLabel = (activeGrp == 2) and "Group 2" or "Group 1"
    local specLabel = (type(build) == "table" and build.label) or "Class Pre-Load"
    local roleLabel = (type(build) == "table" and build.role) or "DPS"
    local activeSrcTag = (summary and (summary.sourceTag or summary.sourceLabel))
        or (type(build) == "table" and (build.sourceTag or build.sourceName))
        or "WOWENGINE"

    f.title:SetText("|cff00aeffWOWEngine|r |cffffd100In-Game Guide & Reference|r")
    if f.sourceBadge and NS.PlanBuilder and NS.PlanBuilder.GetSourceInfo then
        local srcInfo = NS.PlanBuilder:GetSourceInfo(activeGrp, build)
        if type(srcInfo) == "table" and summary and summary.sourceTag and not (build and build.isCustom) then
            srcInfo.name = summary.sourceTag
            if (not srcInfo.url or srcInfo.url == "") and summary.url then
                srcInfo.url = summary.url
            end
        end
        f.sourceBadge:SetSource(srcInfo)
    end

    local rotText = (summary and summary.rotationIndex and summary.rotationTotal)
        and string.format("Spec %d/%d • %s", summary.rotationIndex, summary.rotationTotal, tostring(activeSrcTag))
        or tostring(activeSrcTag)
    local subText = string.format("%s  |  |cff00ff00%s|r  |  WoW Forever (16001)", grpLabel, rotText)
    local badgeW = (f.sourceBadge and f.sourceBadge.GetWidth and tonumber(f.sourceBadge:GetWidth())) or 168
    local subMaxW = math.max(180, ((f.GetWidth and tonumber(f:GetWidth())) or 596) - badgeW - 64)
    FitFontStringToWidth(f.sub, subText, subMaxW, { 11, 10, 9 })

    local btnLabel = string.format("%s — %s (%s)", rotText, specLabel, roleLabel)
    FitButtonTextSafe(f.specBtn, btnLabel, 8)

    local idxLine = ""
    if summary then
        local slotStr = (summary.slot and summary.slot ~= "") and ("  |  Slot: |cff00ff00" .. tostring(summary.slot) .. "|r") or ""
        local bracketStr = "  |  |cff88ccff[" .. tostring(summary.bracketLabel or "Lv 10-60") .. "]|r"
        local updStr = (summary.updated and summary.updated ~= "") and ("  |cffaaaaaa(" .. tostring(summary.updated) .. ")|r") or ""
        local noteLine = (summary.notes and summary.notes ~= "") and ("\n|cff88ff88Note:|r " .. tostring(summary.notes)) or ""
        idxLine = string.format("|cff00aeffMaster Guide Index (Patch %s — %d Guides):|r |cffffd100[%s]|r  %s%s%s%s\n|cffaaaaaaPDF:|r %s%s",
            tostring(summary.patch or "1.60.1.71139"), tonumber(gi and gi.TOTAL_GUIDES) or 209,
            tostring(activeSrcTag), tostring(summary.allocation or "51/51"), bracketStr, slotStr, updStr,
            tostring(summary.pdfFile or summary.pdf or ""), noteLine)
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
        "|cffffd1003. STAT PRIORITIES & CAPS (WoW: Forever 1.60.1)|r",
        "|cff00aeffPriority:|r " .. tostring((type(build) == "table" and build.priority) or "Class Standard"),
        "|cff00aeffTargets:|r " .. FormatCapSummary(build),
        tostring(guide.statNotes or ""),
        "",
        "|cffffd1004. WEAPON & GEAR SETUP|r",
        "|cff00aeffLoadout:|r " .. tostring((type(build) == "table" and build.weapon) or "Class Standard"),
        tostring(guide.gearNotes or ""),
        "",
        "|cffffd1005. PRIORITY ROTATION & OPENER (Native Slash Commands Only)|r",
        tostring(guide.rotation or "Follow core class opener and cooldown priority."),
    }

    local cleanSections = {}
    for i = 1, 20 do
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
    f:SetSize(596, 516)
    -- Safely centered on UIParent so it never overlaps Blizzard Talent/Character tabs or bottom action bars
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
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
        title:SetPoint("RIGHT", sourceBadge, "LEFT", -12, 0)
    else
        title:SetPoint("RIGHT", closeBtn, "LEFT", -12, 0)
    end
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    if title.SetMaxLines then title:SetMaxLines(1) end
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            headerBg = headerBg,
            headerHeight = 46,
            closeBtn = closeBtn,
            titleFS = title,
            bodyFS = sub,
        })
    end
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    if sourceBadge then
        sub:SetPoint("RIGHT", sourceBadge, "LEFT", -12, 0)
    else
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -12, 0)
    end
    sub:SetJustifyH("LEFT")
    if sub.SetWordWrap then sub:SetWordWrap(false) end
    if sub.SetMaxLines then sub:SetMaxLines(1) end
    f.sub = sub

    -- Spec Selector & Quick Links Row (anchored explicitly so buttons never collide)
    local capsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    capsBtn:SetSize(84, 22)
    capsBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -58)
    capsBtn:SetText("Stat Caps")
    capsBtn:SetScript("OnClick", function()
        if NS.StatCapsUI and NS.StatCapsUI.Toggle then
            pcall(function() NS.StatCapsUI:Toggle() end)
        end
    end)

    local fullTreeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    fullTreeBtn:SetSize(96, 22)
    fullTreeBtn:SetPoint("RIGHT", capsBtn, "LEFT", -6, 0)
    fullTreeBtn:SetText("View Full Tree")
    fullTreeBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.OpenFullTreePreview then
            pcall(function() NS.TalentAdvisor:OpenFullTreePreview() end)
        end
    end)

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

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(24, 22)
    nextBtn:SetPoint("RIGHT", fullTreeBtn, "LEFT", -8, 0)
    nextBtn:SetText(">")
    nextBtn:SetScript("OnClick", function()
        GR.selectedMacroIdx = 1
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            pcall(function() NS.TalentAdvisor:CycleBuild(1) end)
        end
        GR:Refresh()
    end)

    local specBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specBtn:SetHeight(22)
    specBtn:SetPoint("LEFT", prevBtn, "RIGHT", 3, 0)
    specBtn:SetPoint("RIGHT", nextBtn, "LEFT", -3, 0)
    specBtn:SetScript("OnClick", function()
        GR.selectedMacroIdx = 1
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            pcall(function() NS.TalentAdvisor:CycleBuild(1) end)
        end
        GR:Refresh()
    end)
    f.specBtn = specBtn

    -- Scrollable Reference Panel (Sections 1-4)
    local contentBox = CreateFrame("Frame", nil, f, template)
    contentBox:SetPoint("TOPLEFT", 14, -88)
    contentBox:SetPoint("TOPRIGHT", -14, -88)
    contentBox:SetHeight(260)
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

    -- Section 5: Copyable Native Slash-Command Macros Panel (header strictly bounded left of Macro 1-3 buttons)
    local macroBox = CreateFrame("Frame", nil, f, template)
    macroBox:SetPoint("TOPLEFT", contentBox, "BOTTOMLEFT", 0, -8)
    macroBox:SetPoint("TOPRIGHT", contentBox, "BOTTOMRIGHT", 0, -8)
    macroBox:SetHeight(114)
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
    f.macroBox = macroBox

    f.macroBtns = {}
    for i = 1, 4 do
        local mb = CreateFrame("Button", nil, macroBox, "UIPanelButtonTemplate")
        mb:SetSize((i == 1) and 72 or 64, 20)
        mb:SetText((i == 1) and "Rotation" or ("Macro " .. tostring(i)))
        mb:SetScript("OnClick", function()
            GR.selectedMacroIdx = i
            GR:UpdateMacroBox(f.currentMacros)
        end)
        f.macroBtns[i] = mb
    end

    local macroHdr = macroBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    macroHdr:SetPoint("TOPLEFT", macroBox, "TOPLEFT", 10, -8)
    macroHdr:SetPoint("RIGHT", f.macroBtns[1], "LEFT", -10, 0)
    macroHdr:SetJustifyH("LEFT")
    if macroHdr.SetWordWrap then macroHdr:SetWordWrap(false) end
    if macroHdr.SetMaxLines then macroHdr:SetMaxLines(1) end
    macroHdr:SetText("|cffffd1006. NATIVE ROTATION & UTILITY MACROS (Slash Only)|r")
    f.macroHdr = macroHdr

    local macroTitle = macroBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    macroTitle:SetPoint("TOPLEFT", 10, -28)
    macroTitle:SetPoint("RIGHT", macroBox, "RIGHT", -10, 0)
    macroTitle:SetJustifyH("LEFT")
    if macroTitle.SetWordWrap then macroTitle:SetWordWrap(false) end
    if macroTitle.SetMaxLines then macroTitle:SetMaxLines(1) end
    f.macroTitle = macroTitle

    local macroEdit = CreateFrame("EditBox", "WOWEngineGuideMacroEditBox", macroBox)
    macroEdit:SetMultiLine(true)
    macroEdit:SetFontObject("ChatFontNormal")
    macroEdit:SetPoint("TOPLEFT", 10, -46)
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
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("guide")
    end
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
