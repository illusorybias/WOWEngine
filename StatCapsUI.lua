local addonName, NS = ...
NS.StatCapsUI = {}
local SC = NS.StatCapsUI

SC.frame = nil
SC.charBtn = nil

-- Unified WoW: Forever (Patch 1.60.1.71139) Combat Cap Constants
local HIT_CAPS = {
    melee = { pvp = 5.0, dungeon = 6.0, raid = 9.0 },
    spell = { pvp = 3.0, dungeon = 5.0, raid = 16.0 },
}
local EXPERTISE_SOFT_CAP_PCT = 6.5
local DEFENSE_RAID_CRIT_IMMUNE = 440

local function SetSolidColor(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a)
    else
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        tex:SetVertexColor(r, g, b, a)
    end
end

local function ApplyThickFont(fs, size)
    if not fs or not fs.SetFont then return end
    local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    pcall(fs.SetFont, fs, fontPath, size or 12, "THICKOUTLINE")
    if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) end
    if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 0.9) end
end

local function GetLivePlayerStats()
    local meleeHit = 0
    if GetHitModifier then
        local ok, v = pcall(GetHitModifier)
        if ok and type(v) == "number" then meleeHit = v end
    end

    local rangedHit = meleeHit
    if GetRangedHitModifier then
        local ok, v = pcall(GetRangedHitModifier)
        if ok and type(v) == "number" then rangedHit = v end
    end

    local spellHit = 0
    if GetSpellHitModifier then
        local ok, v = pcall(GetSpellHitModifier)
        if ok and type(v) == "number" then spellHit = v end
    end

    local meleeCrit = 0
    if GetCritChance then
        local ok, v = pcall(GetCritChance)
        if ok and type(v) == "number" then meleeCrit = v end
    end

    local rangedCrit = meleeCrit
    if GetRangedCritChance then
        local ok, v = pcall(GetRangedCritChance)
        if ok and type(v) == "number" then rangedCrit = v end
    end

    local spellCrit = 0
    if GetSpellCritChance then
        for school = 2, 7 do
            local ok, v = pcall(GetSpellCritChance, school)
            if ok and type(v) == "number" and v > spellCrit then spellCrit = v end
        end
    end

    local spellPower = 0
    if GetSpellBonusDamage then
        for school = 2, 7 do
            local ok, v = pcall(GetSpellBonusDamage, school)
            if ok and type(v) == "number" and v > spellPower then spellPower = v end
        end
    end

    local healPower = 0
    if GetSpellBonusHealing then
        local ok, v = pcall(GetSpellBonusHealing)
        if ok and type(v) == "number" then healPower = v end
    end

    local baseDef, modDef = 0, 0
    if UnitDefense then
        local ok, b, m = pcall(UnitDefense, "player")
        if ok then baseDef, modDef = tonumber(b) or 0, tonumber(m) or 0 end
    end
    local totalDef = baseDef + modDef

    local apBase, apPos, apNeg = 0, 0, 0
    if UnitAttackPower then
        local ok, b, p, n = pcall(UnitAttackPower, "player")
        if ok then apBase, apPos, apNeg = tonumber(b) or 0, tonumber(p) or 0, tonumber(n) or 0 end
    end
    local totalAP = apBase + apPos + apNeg

    local rapBase, rapPos, rapNeg = 0, 0, 0
    if UnitRangedAttackPower then
        local ok, b, p, n = pcall(UnitRangedAttackPower, "player")
        if ok then rapBase, rapPos, rapNeg = tonumber(b) or 0, tonumber(p) or 0, tonumber(n) or 0 end
    end
    local totalRAP = rapBase + rapPos + rapNeg

    local expertisePct = nil
    if GetExpertisePercent then
        local ok, mhPct = pcall(GetExpertisePercent)
        if ok and type(mhPct) == "number" then
            expertisePct = mhPct
        end
    end
    if expertisePct == nil and GetExpertise then
        local ok, mhExp = pcall(GetExpertise)
        if ok and type(mhExp) == "number" then
            expertisePct = mhExp * 0.25
        end
    end

    return {
        meleeHit = meleeHit,
        rangedHit = rangedHit,
        spellHit = spellHit,
        meleeCrit = meleeCrit,
        rangedCrit = rangedCrit,
        spellCrit = spellCrit,
        spellPower = spellPower,
        healPower = healPower,
        defense = totalDef,
        ap = totalAP,
        rap = totalRAP,
        expertisePct = expertisePct,
    }
end

local function FormatHitTierStatus(label, capPct, effectiveHitPct, talentBonusPct)
    local gearTarget = math.max(0, capPct - (talentBonusPct or 0))
    local remain = math.max(0, capPct - (effectiveHitPct or 0))
    if remain <= 0.05 then
        return string.format("  %s (%.0f%%): |cff00ff00CAPPED|r |cffaaaaaa(Gear Target %.0f%%)|r", label, capPct, gearTarget)
    end
    return string.format("  %s (%.0f%%): |cffff9900Need %.1f%% Gear Hit|r |cffaaaaaa(Gear Target %.0f%%)|r",
        label, capPct, remain, gearTarget)
end

local function FitSpecButtonText(btn, padX)
    if not btn or not btn.GetFontString then return end
    local fs = btn:GetFontString()
    if not fs then return end
    padX = padX or 10
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", padX, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -padX, 0)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("MIDDLE")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end

    local btnW = (btn.GetWidth and btn:GetWidth()) or 0
    local maxW = (btnW > 0 and btnW or 344) - (padX * 2)
    if maxW <= 0 then return end

    local fontPath, _, fontFlags = fs:GetFont()
    fontPath = fontPath or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    for _, size in ipairs({ 12, 11, 10, 9 }) do
        pcall(fs.SetFont, fs, fontPath, size, fontFlags)
        local textW = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or (fs.GetStringWidth and fs:GetStringWidth()) or 0
        if textW <= maxW then
            break
        end
    end
end

function SC:BuildFrame()
    if SC.frame then return SC.frame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineStatCapsFrame", UIParent, template)
    f:SetSize(436, 410)
    f:SetPoint("CENTER", UIParent, "CENTER", 250, 16)
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(130)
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
            f:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "WOWEngineStatCapsFrame")
    end

    -- Official Blizzard Blue & Gold Header Strip
    local hdrBg = f:CreateTexture(nil, "ARTWORK")
    hdrBg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    hdrBg:SetHeight(34)
    SetSolidColor(hdrBg, 0.06, 0.16, 0.34, 0.96)
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, { kind = "window", headerBg = hdrBg, headerHeight = 34 })
    end

    local hdrLine = f:CreateTexture(nil, "OVERLAY")
    hdrLine:SetPoint("TOPLEFT", hdrBg, "BOTTOMLEFT", 0, 0)
    hdrLine:SetPoint("TOPRIGHT", hdrBg, "BOTTOMRIGHT", 0, 0)
    hdrLine:SetHeight(1)
    SetSolidColor(hdrLine, 0.95, 0.78, 0.18, 0.85)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local sourceBadge = nil
    if NS.PlanBuilder and NS.PlanBuilder.CreateSourceBadge then
        sourceBadge = NS.PlanBuilder:CreateSourceBadge(f, true)
        sourceBadge:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    end
    f.sourceBadge = sourceBadge

    -- Explicit left & right padding so title NEVER collides with source badge or close button
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    ApplyThickFont(title, 13)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    if sourceBadge then
        title:SetPoint("RIGHT", sourceBadge, "LEFT", -8, 0)
    else
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    end
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    title:SetText("|cff00aeffWOWEngine|r |cffffd100Stat Caps|r")
    f.title = title

    local specPrevBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specPrevBtn:SetSize(24, 24)
    specPrevBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -44)
    specPrevBtn:SetText("<")
    specPrevBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(-1)
        end
    end)
    f.specPrevBtn = specPrevBtn

    local specNextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specNextBtn:SetSize(24, 24)
    specNextBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -44)
    specNextBtn:SetText(">")
    specNextBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(1)
        end
    end)
    f.specNextBtn = specNextBtn

    local specBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specBtn:SetHeight(24)
    specBtn:SetPoint("LEFT", specPrevBtn, "RIGHT", 4, 0)
    specBtn:SetPoint("RIGHT", specNextBtn, "LEFT", -4, 0)
    specBtn:SetText("")
    FitSpecButtonText(specBtn, 10)
    specBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(1)
        end
    end)
    f.specBtn = specBtn

    -- Master Guide Index Ribbon (THICKOUTLINE overlay with explicit left/right padding)
    local guideStrip = CreateFrame("Frame", nil, f, template)
    guideStrip:SetPoint("TOPLEFT", specPrevBtn, "BOTTOMLEFT", 0, -6)
    guideStrip:SetPoint("TOPRIGHT", specNextBtn, "BOTTOMRIGHT", 0, -6)
    guideStrip:SetHeight(20)
    if guideStrip.SetBackdrop then
        pcall(function()
            guideStrip:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            guideStrip:SetBackdropColor(0.03, 0.08, 0.18, 0.96)
            guideStrip:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.75)
        end)
    end
    local guideTxt = guideStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ApplyThickFont(guideTxt, 9)
    guideTxt:SetPoint("LEFT", guideStrip, "LEFT", 8, 0)
    guideTxt:SetPoint("RIGHT", guideStrip, "RIGHT", -8, 0)
    guideTxt:SetJustifyH("LEFT")
    if guideTxt.SetWordWrap then guideTxt:SetWordWrap(false) end
    f.guideTxt = guideTxt
    f.guideStrip = guideStrip

    -- Framed Body Container with explicit left/right/top/bottom padding above footer action buttons
    local bodyBox = CreateFrame("Frame", nil, f, template)
    bodyBox:SetPoint("TOPLEFT", guideStrip, "BOTTOMLEFT", 0, -6)
    bodyBox:SetPoint("TOPRIGHT", guideStrip, "BOTTOMRIGHT", 0, -6)
    bodyBox:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 42)
    bodyBox:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 42)
    if bodyBox.SetBackdrop then
        pcall(function()
            bodyBox:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            bodyBox:SetBackdropColor(0.03, 0.07, 0.16, 0.92)
            bodyBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.50)
        end)
    end
    f.bodyBox = bodyBox

    local body = bodyBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", bodyBox, "TOPLEFT", 10, -8)
    body:SetPoint("TOPRIGHT", bodyBox, "TOPRIGHT", -10, -8)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    if body.SetWordWrap then body:SetWordWrap(true) end
    if body.SetSpacing then body:SetSpacing(2) end
    f.body = body

    -- Footer Action Buttons (spaced cleanly with zero overlap)
    local planFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    planFoot:SetSize(102, 22)
    planFoot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 11)
    planFoot:SetText("Plan Builder")
    planFoot:SetScript("OnClick", function()
        if NS.PlanBuilder and NS.PlanBuilder.Show then NS.PlanBuilder:Show() end
    end)

    local guideFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    guideFoot:SetSize(92, 22)
    guideFoot:SetPoint("LEFT", planFoot, "RIGHT", 8, 0)
    guideFoot:SetText("Spec Guide")
    guideFoot:SetScript("OnClick", function()
        if NS.GuideReferenceUI and NS.GuideReferenceUI.Toggle then
            pcall(function() NS.GuideReferenceUI:Toggle() end)
        end
    end)

    local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFoot:SetSize(80, 22)
    closeFoot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 11)
    closeFoot:SetText("Close")
    closeFoot:SetScript("OnClick", function() f:Hide() end)

    SC.frame = f
    return f
end

function SC:Refresh()
    if not SC.frame or not SC.frame:IsShown() then return end
    local ta = NS.TalentAdvisor
    local build = (ta and ta.GetSelectedBuild) and ta:GetSelectedBuild() or nil
    local stats = GetLivePlayerStats()
    if not build then return end

    SC.frame.specBtn:SetText(tostring(build.label or "Spec") .. " (Click to Switch)")
    FitSpecButtonText(SC.frame.specBtn, 10)

    local activeGrp = (ta and ta.GetActiveSpecGroup) and ta:GetActiveSpecGroup() or 1
    if SC.frame.sourceBadge and NS.PlanBuilder and NS.PlanBuilder.GetSourceInfo then
        SC.frame.sourceBadge:SetSource(NS.PlanBuilder:GetSourceInfo(activeGrp, build))
    end

    local summary = (ta and ta.GetActiveGuideSummary) and ta:GetActiveGuideSummary(build) or nil
    if SC.frame.guideTxt then
        if summary then
            local slotPart = (summary.slot and summary.slot ~= "") and (" |cff00ff00[" .. tostring(summary.slot) .. "]|r") or ""
            SC.frame.guideTxt:SetText(string.format("%s[%s]|r |cffffd100%s|r |cff88ccff[%s]|r%s",
                summary.sourceColor or "|cff00aeff", tostring(summary.sourceLabel or "WOWENGINE"),
                tostring(summary.allocation or "51/51"),
                tostring(summary.bracketLabel or "Lv 10-60"), slotPart))
        else
            SC.frame.guideTxt:SetText("|cff00aeff[WOWENGINE]|r |cffffd10051/51|r |cff88ccff[Lv 10-60]|r")
        end
    end

    local caps = build.caps or {}
    local planLabel = (NS.PlanBuilder and NS.PlanBuilder.GetPlanDisplayLabel) and NS.PlanBuilder:GetPlanDisplayLabel() or "PvE"
    local roleStr = tostring(build.role or "DPS")
    local roleLow = string.lower(roleStr)
    local isTank = (caps.defense and caps.defense > 0) or (string.find(roleLow, "tank", 1, true) ~= nil)
    local isRanged = (string.find(roleLow, "ranged", 1, true) ~= nil)
    local isMelee = isTank or (string.find(roleLow, "melee", 1, true) ~= nil) or (string.find(roleLow, "feral", 1, true) ~= nil)
    local isCaster = (caps.spellHit and caps.spellHit > 0) or (string.find(roleLow, "caster", 1, true) ~= nil)
    local isHealer = (string.find(roleLow, "healer", 1, true) ~= nil)
    local usesPhysicalHit = (caps.meleeHit and caps.meleeHit > 0) or isMelee or isRanged
    local usesSpellHit = isCaster or (not usesPhysicalHit and not isHealer)

    local talHit = (ta and ta.GetLiveTalentHitBonus) and ta:GetLiveTalentHitBonus(build) or {
        meleeTotal = 0, meleeConditional = 0, spellTotal = 0, spellConditional = 0, sources = {}, fromLive = false,
    }

    local lines = {
        "|cff00aeffPlan Focus:|r |cffffd100" .. planLabel .. "|r   |   |cffffd100Role:|r " .. roleStr,
        "|cffffd100Weapon:|r " .. tostring(build.weapon or "Class Standard"),
        "|cffffd100Priority:|r " .. tostring(build.priority or "Hit Cap > Crit > Primary Stat"),
        "",
    }

    -- Section 1: Unified Hit Caps (PvP Lv 60 / Dungeon Lv 62 / Raid Boss Lv 63) + Remaining Gear Hit Needed
    if usesPhysicalHit then
        local livePhysHit = isRanged and stats.rangedHit or stats.meleeHit
        local effPhysHit = livePhysHit + (talHit.meleeConditional or 0)
        local pClass = nil
        if UnitClass then
            local okC, _, ct = pcall(UnitClass, "player")
            if okC and type(ct) == "string" then pClass = ct end
        end
        local physLabel = isRanged and "Ranged Hit" or ((pClass == "PALADIN") and "Melee / Judgement Hit" or "Melee Hit")
        local talNote = ""
        if (talHit.meleeTotal or 0) > 0 then
            talNote = string.format(" |cff00ff88(+%d%% Talents%s)|r",
                talHit.meleeTotal, talHit.fromLive and "" or " planned")
        end
        table.insert(lines, string.format("|cff00aeff%s Caps (WoW: Forever 1.60.1):|r Live |cffffd100%.1f%%|r%s",
            physLabel, effPhysHit, talNote))
        table.insert(lines, FormatHitTierStatus("PvP Lv 60", HIT_CAPS.melee.pvp, effPhysHit, talHit.meleeTotal))
        table.insert(lines, FormatHitTierStatus("Dungeon Lv 62", HIT_CAPS.melee.dungeon, effPhysHit, talHit.meleeTotal))
        table.insert(lines, FormatHitTierStatus("Raid Boss Lv 63", HIT_CAPS.melee.raid, effPhysHit, talHit.meleeTotal))
    end

    if usesSpellHit then
        local effSpellHit = stats.spellHit + (talHit.spellConditional or 0)
        local talNote = ""
        if (talHit.spellTotal or 0) > 0 then
            talNote = string.format(" |cff00ff88(+%d%% Talents%s)|r",
                talHit.spellTotal, talHit.fromLive and "" or " planned")
        end
        table.insert(lines, string.format("|cff00aeffSpell Hit Caps (WoW: Forever 1.60.1):|r Live |cffffd100%.1f%%|r%s",
            effSpellHit, talNote))
        table.insert(lines, FormatHitTierStatus("PvP Lv 60", HIT_CAPS.spell.pvp, effSpellHit, talHit.spellTotal))
        table.insert(lines, FormatHitTierStatus("Dungeon Lv 62", HIT_CAPS.spell.dungeon, effSpellHit, talHit.spellTotal))
        table.insert(lines, FormatHitTierStatus("Raid Boss Lv 63", HIT_CAPS.spell.raid, effSpellHit, talHit.spellTotal))
    end

    if type(talHit.sources) == "table" and #talHit.sources > 0 then
        table.insert(lines, "  |cff88ccffSpec Hit Talents:|r " .. table.concat(talHit.sources, ", "))
    end

    -- Section 2: Expertise 6.5% Soft Cap & Defense 440 Raid Boss Crit-Immunity Cap
    if isMelee or isTank then
        table.insert(lines, "")
        table.insert(lines, "|cff00aeffMelee & Tank Combat Caps:|r")
        if stats.expertisePct ~= nil then
            local okExp = stats.expertisePct >= EXPERTISE_SOFT_CAP_PCT
            local remExp = math.max(0, EXPERTISE_SOFT_CAP_PCT - stats.expertisePct)
            table.insert(lines, string.format("  Expertise Soft Cap: %s%.2f%% / %.1f%% (%s)|r",
                okExp and "|cff00ff00" or "|cffff9900", stats.expertisePct, EXPERTISE_SOFT_CAP_PCT,
                okExp and "CAPPED" or string.format("Need %.2f%%", remExp)))
        else
            table.insert(lines, "  Expertise Soft Cap: |cffffd1006.5%|r |cffaaaaaa(26 Expertise — 0% Boss Dodge from behind)|r")
        end
    end

    if isTank then
        local defTarget = DEFENSE_RAID_CRIT_IMMUNE
        local okDef = stats.defense >= defTarget
        local remDef = math.max(0, defTarget - stats.defense)
        table.insert(lines, string.format("  Defense (Lv 63 Raid Crit-Immune): %s%d / %d (%s)|r",
            okDef and "|cff00ff00" or "|cffff9900", stats.defense, defTarget,
            okDef and "CAPPED" or string.format("Need +%d Def", remDef)))
    end

    -- Section 3: Unified Crit Rules & Live Throughput
    table.insert(lines, "")
    table.insert(lines, "|cff00aeffUnified Crit & Power:|r")
    local liveCrit = isRanged and stats.rangedCrit or (usesSpellHit and not usesPhysicalHit and stats.spellCrit or stats.meleeCrit)
    local critTarget = tonumber(caps.critTarget) or 0
    if critTarget > 0 then
        local okC = liveCrit >= critTarget
        table.insert(lines, string.format("  Crit Target: %s%.1f%% / %d%%|r |cffaaaaaa(PvE/PvP Scaling Milestone)|r",
            okC and "|cff00ff00" or "|cffffd100", liveCrit, critTarget))
    else
        table.insert(lines, string.format("  Live Crit: |cffffd100%.1f%%|r", liveCrit))
    end
    if usesSpellHit and not usesPhysicalHit then
        table.insert(lines, "  |cffaaaaaaSpell Crit: 150% base dmg (200% w/ Ruin/Ice Shards/Vengeance)|r")
    else
        table.insert(lines, "  |cffaaaaaaMelee/Ranged Crit: 200% base; Boss Hit/Exp lifts white crit cap|r")
    end
    table.insert(lines, string.format("  AP: |cffffd100%d|r  |  RAP: |cffffd100%d|r  |  SP: |cffffd100%d|r  |  Heal: |cffffd100%d|r",
        stats.ap, stats.rap, stats.spellPower, stats.healPower))

    SC.frame.body:SetText(table.concat(lines, "\n"))

    -- Dynamic height sizing so text NEVER clips or collides with footer action buttons
    local bodyH = (SC.frame.body.GetStringHeight and SC.frame.body:GetStringHeight()) or (#lines * 14)
    if type(bodyH) ~= "number" or bodyH <= 0 then
        bodyH = #lines * 14
    end
    local targetHeight = math.max(345, math.min(560, math.ceil(bodyH) + 158))
    SC.frame:SetHeight(targetHeight)
end

function SC:Toggle()
    local f = SC:BuildFrame()
    if f:IsShown() then
        f:Hide()
    else
        if _G.CharacterFrame and _G.CharacterFrame:IsShown() then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", _G.CharacterFrame, "TOPRIGHT", 6, -12)
        end
        f:Show()
        f:Raise()
        SC:Refresh()
    end
end

local function AnchorCharacterStatCapsDock(dock)
    local cf = _G.CharacterFrame
    if not dock or not cf then return end
    dock:ClearAllPoints()
    -- Dock cleanly above the top-right title edge of CharacterFrame (matching the Talent Tree bar style)
    -- so it never overlaps Blizzard's Equipment Manager / Titles tabs, collapse arrow, or close button.
    if cf.TitleContainer then
        dock:SetPoint("BOTTOMRIGHT", cf.TitleContainer, "TOPRIGHT", -6, 4)
    else
        dock:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", -28, 2)
    end
    dock:SetFrameStrata("HIGH")
    local cfLevel = (cf.GetFrameLevel and cf:GetFrameLevel()) or 1
    dock:SetFrameLevel(math.max(cfLevel + 10, 50))
end

function SC:AttachCharacterButton()
    local cf = _G.CharacterFrame
    if not cf then return end

    if not SC.charDock then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local dock = CreateFrame("Frame", "WOWEngineCharStatCapsDock", cf, template)
        dock:SetSize(96, 26)
        if dock.SetBackdrop then
            pcall(function()
                dock:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 },
                })
                dock:SetBackdropColor(0.04, 0.09, 0.19, 0.96)
                dock:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
            end)
        end

        local btn = CreateFrame("Button", "WOWEngineCharStatCapsBtn", dock, "UIPanelButtonTemplate")
        btn:SetSize(86, 20)
        btn:SetPoint("CENTER", dock, "CENTER", 0, 0)
        btn:SetText("Stat Caps")
        btn:SetScript("OnClick", function() SC:Toggle() end)

        cf:HookScript("OnShow", function()
            pcall(function() AnchorCharacterStatCapsDock(dock) end)
        end)

        SC.charDock = dock
        SC.charBtn = btn
    end

    AnchorCharacterStatCapsDock(SC.charDock)
end

local scEvents = CreateFrame("Frame")
scEvents:RegisterEvent("PLAYER_LOGIN")
scEvents:RegisterEvent("UNIT_STATS")
scEvents:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
pcall(scEvents.RegisterEvent, scEvents, "PLAYER_TALENT_UPDATE")
pcall(scEvents.RegisterEvent, scEvents, "TRAIT_CONFIG_UPDATED")
scEvents:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        pcall(function() SC:AttachCharacterButton() end)
    else
        pcall(function() SC:Refresh() end)
    end
end)
