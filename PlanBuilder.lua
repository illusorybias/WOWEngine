local addonName, NS = ...
NS.PlanBuilder = {}
local PB = NS.PlanBuilder
local C = NS.Compat

PB.frame = nil
PB.secondaryFrame = nil
PB.urlCopyFrame = nil

PB.SPEC_FOCUS_OPTIONS = {
    { id = "PvE",    label = "PvE (Leveling / Solo)", desc = "Prioritizes leveling & solo efficiency builds and hit/crit milestones." },
    { id = "Raid",   label = "Raid (Endgame PvE)",    desc = "Prioritizes raid-capped DPS, Tank, and Healer talent builds & stat caps." },
    { id = "PvP",    label = "PvP (Arena / BGs)",     desc = "Prioritizes PvP survivability, burst builds, and PvP hit targets (5%/3%)." },
    { id = "Meta",   label = "Meta Website Spec",     desc = "Follows your chosen community meta spec guide source." },
    { id = "Custom", label = "Custom Spec",           desc = "Use your own custom spec name and optional source name / URL (no forced preset)." },
}

PB.SECONDARY_OPTIONS = {
    { id = "PvE",    label = "PvE (Leveling / Solo)" },
    { id = "Raid",   label = "Raid (Endgame PvE)" },
    { id = "PvP",    label = "PvP (Arena / BGs)" },
    { id = "Meta",   label = "Meta Website Spec" },
    { id = "Custom", label = "Custom Spec" },
    { id = "none",   label = "Not Using Secondary Spec" },
    { id = "ask",    label = "Ask Me When I Unlock Secondary Spec" },
}

PB.META_SOURCES = {
    "Wowhead",
    "Icy Veins",
    "Archon.gg",
    "Murlok.io",
    "Mobalytics",
    "Ms. Herman",
}

PB.META_SOURCE_URLS = {
    ["Wowhead"]    = "https://www.wowhead.com/classic/guides",
    ["Icy Veins"]  = "https://www.icy-veins.com/wow-classic/",
    ["Archon.gg"]  = "https://www.archon.gg/classic-era",
    ["Murlok.io"]  = "https://murlok.io/",
    ["Mobalytics"] = "https://mobalytics.gg/wow",
    ["Ms. Herman"] = nil,
}

local function ApplyBlueGoldBackdrop(f, alpha)
    if not f then return end
    if f.SetBackdrop then
        local ok = pcall(function()
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            f:SetBackdropColor(0.04, 0.09, 0.19, alpha or 0.97)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
        if ok then return end
    end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then
        bg:SetColorTexture(0.04, 0.09, 0.19, alpha or 0.97)
    else
        bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        bg:SetVertexColor(0.04, 0.09, 0.19, alpha or 0.97)
    end
end

local function ApplySubBoxBackdrop(box)
    if not box then return end
    if box.SetBackdrop then
        pcall(function()
            box:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            box:SetBackdropColor(0.05, 0.13, 0.27, 0.92)
            box:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.75)
        end)
    end
end

-- Nil-safe helpers for Dual Spec / Spec Groups (WoW Forever 16001)
function PB:GetNumSpecGroupsSafe()
    if C_SpecializationInfo and C_SpecializationInfo.GetNumSpecGroups then
        local ok, n = pcall(C_SpecializationInfo.GetNumSpecGroups)
        if ok and type(n) == "number" and n > 0 then return n end
    end
    if GetNumSpecGroups then
        local ok, n = pcall(GetNumSpecGroups)
        if ok and type(n) == "number" and n > 0 then return n end
    end
    if GetNumTalentGroups then
        local ok, n = pcall(GetNumTalentGroups)
        if ok and type(n) == "number" and n > 0 then return n end
    end
    return 1
end

function PB:GetActiveSpecGroupSafe()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local ok, g = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if ok and type(g) == "number" and g >= 1 then return g end
    end
    if GetActiveSpecGroup then
        local ok, g = pcall(GetActiveSpecGroup)
        if ok and type(g) == "number" and g >= 1 then return g end
    end
    if GetActiveTalentGroup then
        local ok, g = pcall(GetActiveTalentGroup)
        if ok and type(g) == "number" and g >= 1 then return g end
    end
    return 1
end

function PB:GetPlan()
    if NS and NS.EnsureDB then NS:EnsureDB() end
    WOWEngineDB = WOWEngineDB or {}
    if type(WOWEngineDB.userPlan) ~= "table" then
        WOWEngineDB.userPlan = {
            completed = false,
            specFocus = "PvE",
            metaSource = "Wowhead",
            customSpecName = "",
            customSourceName = "",
            customSourceUrl = "",
            secondaryMode = "ask",
            secondaryMetaSource = "Wowhead",
            secondaryCustomSpecName = "",
            secondaryCustomSourceName = "",
            secondaryCustomSourceUrl = "",
            promptOnDualSpecUnlock = true,
            secondaryConfigured = false,
            useBankAlt = true,
            lastKnownSpecGroupsByChar = {},
            dualSpecPromptedByChar = {},
        }
    end
    local p = WOWEngineDB.userPlan
    if not p.specFocus then p.specFocus = "PvE" end
    if not p.metaSource then p.metaSource = "Wowhead" end
    if p.customSpecName == nil then p.customSpecName = "" end
    if p.customSourceName == nil then p.customSourceName = "" end
    if p.customSourceUrl == nil then p.customSourceUrl = "" end
    if not p.secondaryMode then p.secondaryMode = "ask" end
    if not p.secondaryMetaSource then p.secondaryMetaSource = "Wowhead" end
    if p.secondaryCustomSpecName == nil then p.secondaryCustomSpecName = "" end
    if p.secondaryCustomSourceName == nil then p.secondaryCustomSourceName = "" end
    if p.secondaryCustomSourceUrl == nil then p.secondaryCustomSourceUrl = "" end
    if p.levelBracket == nil then p.levelBracket = "auto" end
    if p.promptOnDualSpecUnlock == nil then p.promptOnDualSpecUnlock = (p.secondaryMode == "ask") end
    if p.secondaryConfigured == nil then p.secondaryConfigured = (p.secondaryMode ~= "ask") end
    if p.useBankAlt == nil then p.useBankAlt = true end
    if type(p.lastKnownSpecGroupsByChar) ~= "table" then p.lastKnownSpecGroupsByChar = {} end
    if type(p.dualSpecPromptedByChar) ~= "table" then p.dualSpecPromptedByChar = {} end
    return p
end

function PB:GetCustomSpecConfig(groupNum)
    local p = PB:GetPlan()
    local g = tonumber(groupNum) or PB:GetActiveSpecGroupSafe()
    if g == 2 and p.secondaryMode == "Custom" then
        local name = C.Trim(p.secondaryCustomSpecName or "")
        local srcName = C.Trim(p.secondaryCustomSourceName or "")
        local srcUrl = C.Trim(p.secondaryCustomSourceUrl or "")
        return (name ~= "" and name or "Custom Spec"), (srcName ~= "" and srcName or "Custom"), (srcUrl ~= "" and srcUrl or nil)
    end
    local name = C.Trim(p.customSpecName or "")
    local srcName = C.Trim(p.customSourceName or "")
    local srcUrl = C.Trim(p.customSourceUrl or "")
    return (name ~= "" and name or "Custom Spec"), (srcName ~= "" and srcName or "Custom"), (srcUrl ~= "" and srcUrl or nil)
end

function PB:GetPlanForGroup(groupNum)
    local p = PB:GetPlan()
    local g = tonumber(groupNum) or PB:GetActiveSpecGroupSafe()
    if g == 2 then
        if p.secondaryMode == "PvE" or p.secondaryMode == "Raid" or p.secondaryMode == "PvP" or p.secondaryMode == "Meta" or p.secondaryMode == "Custom" then
            return p.secondaryMode, p.secondaryMetaSource or "Wowhead", "Secondary"
        end
        return p.specFocus, p.metaSource or "Wowhead", "Secondary (Fallback)"
    end
    return p.specFocus, p.metaSource or "Wowhead", "Primary"
end

-- Returns { name = <origin label>, url = <string|nil>, isCustom = <bool> } for the active/requested spec group
function PB:GetSourceInfo(groupNum, build)
    local g = tonumber(groupNum) or PB:GetActiveSpecGroupSafe()
    if type(build) == "table" and build.isCustom then
        local _, srcName, srcUrl = PB:GetCustomSpecConfig(g)
        local finalName = (build.sourceName and build.sourceName ~= "") and build.sourceName or srcName
        local finalUrl = (build.sourceUrl and build.sourceUrl ~= "") and build.sourceUrl or srcUrl
        return { name = finalName or "Custom", url = finalUrl, isCustom = true }
    end

    local gi = NS.GuideIndex or (_G.WOWEngine and _G.WOWEngine.GuideIndex)

    -- If the active rotated build is explicitly bound to a GuideIndex entry (guideId / sourceTag),
    -- honor its exact source tag and URL first so cycling third-party / Ms. Herman specs always updates the badge.
    if type(build) == "table" and (build.guideId or build.sourceTag) then
        local rawTag = tostring(build.sourceTag or build.sourceName or "WOWEngine")
        local url = (type(build.sourceUrl) == "string" and build.sourceUrl ~= "") and build.sourceUrl or nil
        if (not url) and type(gi) == "table" and type(gi.GetSourceInfo) == "function" then
            local okI, sInfo = pcall(gi.GetSourceInfo, gi, rawTag)
            if okI and type(sInfo) == "table" and type(sInfo.url) == "string" and sInfo.url ~= "" then
                url = sInfo.url
            end
        end
        return { name = rawTag, url = url, isCustom = false }
    end

    local focus, metaSrc = PB:GetPlanForGroup(g)
    if focus == "Custom" then
        local _, srcName, srcUrl = PB:GetCustomSpecConfig(g)
        return { name = srcName or "Custom", url = srcUrl, isCustom = true }
    elseif focus == "Meta" then
        local mName = tostring(metaSrc or "Wowhead")
        local mUrl = PB.META_SOURCE_URLS[mName]
        if (not mUrl or mUrl == "") and type(gi) == "table" and type(gi.GetSourceInfo) == "function" then
            local okI, info = pcall(gi.GetSourceInfo, gi, mName)
            if okI and type(info) == "table" and type(info.url) == "string" and info.url ~= "" then
                mUrl = info.url
            end
        end
        return { name = mName, url = mUrl, isCustom = false }
    end

    if type(build) == "table" and build.sourceName and build.sourceName ~= "" then
        return { name = build.sourceName, url = build.sourceUrl, isCustom = false }
    end

    if type(gi) == "table" and type(gi.ResolveActiveGuide) == "function" then
        local classToken = nil
        if UnitClass then
            local okC, _, ct = pcall(UnitClass, "player")
            if okC and type(ct) == "string" and ct ~= "" then classToken = ct end
        end
        local okR, rec = pcall(gi.ResolveActiveGuide, gi, classToken, build, g)
        if okR and type(rec) == "table" and rec.sourceKey then
            local okI, sInfo = pcall(gi.GetSourceInfo, gi, rec.sourceKey)
            local lbl = (okI and type(sInfo) == "table" and sInfo.label)
                or (gi.GetSourceLabel and gi:GetSourceLabel(rec.sourceKey))
                or "WOWEngine"
            local url = (rec.url and rec.url ~= "") and rec.url
                or ((okI and type(sInfo) == "table") and sInfo.url or nil)
            return { name = lbl, url = url, isCustom = false }
        end
    end

    return { name = "WOWEngine", url = nil, isCustom = false }
end

function PB:GetPlanDisplayLabel(groupNum)
    local g = tonumber(groupNum) or PB:GetActiveSpecGroupSafe()
    local focus, metaSrc, grpTag = PB:GetPlanForGroup(g)
    local core
    if focus == "Meta" then
        core = "Meta Spec (" .. tostring(metaSrc or "Wowhead") .. ")"
    elseif focus == "Custom" then
        local cName, cSrc = PB:GetCustomSpecConfig(g)
        core = (cSrc and cSrc ~= "" and cSrc ~= "Custom")
            and ("Custom: " .. cName .. " (" .. cSrc .. ")")
            or ("Custom: " .. cName)
    else
        core = tostring(focus or "PvE")
    end
    local numGroups = PB:GetNumSpecGroupsSafe()
    if numGroups >= 2 then
        return grpTag .. ": " .. core
    end
    return core
end

function PB:GetSecondaryDisplayLabel()
    local p = PB:GetPlan()
    if p.secondaryMode == "none" then return "Not Using Secondary Spec" end
    if p.secondaryMode == "ask" then return "Ask on Dual Spec Unlock" end
    if p.secondaryMode == "Meta" then return "Meta Spec (" .. tostring(p.secondaryMetaSource or "Wowhead") .. ")" end
    if p.secondaryMode == "Custom" then
        local cName = PB:GetCustomSpecConfig(2)
        return "Custom (" .. tostring(cName) .. ")"
    end
    return tostring(p.secondaryMode or "Ask on Dual Spec Unlock")
end

function PB:ShouldUseBankAlt()
    local p = PB:GetPlan()
    return p.useBankAlt ~= false
end

-- ============================================================
-- CLICKABLE SOURCE URL COPY DIALOG (100% TOS COMPLIANT)
-- ============================================================

function PB:ShowSourceUrlPopup(sourceName, sourceUrl)
    local url = C.Trim(tostring(sourceUrl or ""))
    if url == "" then
        NS:Print("|cffffd100Spec Source (" .. tostring(sourceName or "Custom") .. "):|r Local build — no external URL configured. Set an optional URL in |cffffd100/he plan|r.")
        return
    end

    if not PB.urlCopyFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineSourceUrlCopyFrame", UIParent, template)
        f:SetSize(468, 150)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
        f:SetFrameStrata("DIALOG")
        f:SetFrameLevel(185)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineSourceUrlCopyFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(34)
        if headerBg.SetColorTexture then
            headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96)
        else
            headerBg:SetTexture("Interface\\Buttons\\WHITE8x8")
            headerBg:SetVertexColor(0.06, 0.16, 0.34, 0.96)
        end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 14, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Copy Spec Source URL|r")

        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", 14, -46)
        hint:SetPoint("TOPRIGHT", -14, -46)
        hint:SetJustifyH("LEFT")
        f.hint = hint

        local editBox = CreateFrame("EditBox", "WOWEngineSourceUrlEditBox", f, "InputBoxTemplate")
        editBox:SetSize(432, 24)
        editBox:SetPoint("TOPLEFT", 18, -72)
        editBox:SetAutoFocus(false)
        editBox:SetScript("OnEscapePressed", function() f:Hide() end)
        editBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        editBox:SetScript("OnEditFocusGained", function(self)
            pcall(function() self:HighlightText() end)
        end)
        f.editBox = editBox

        local selectBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        selectBtn:SetSize(150, 24)
        selectBtn:SetPoint("BOTTOMLEFT", 14, 14)
        selectBtn:SetText("Select All (Ctrl+C)")
        selectBtn:SetScript("OnClick", function()
            pcall(function()
                f.editBox:SetFocus()
                f.editBox:HighlightText()
            end)
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(84, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 14)
        closeFoot:SetText("Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        PB.urlCopyFrame = f
    end

    local f = PB.urlCopyFrame
    f.hint:SetText(string.format("|cffffd100Source:|r |cff00ff00%s|r  —  Press |cffffd100Ctrl+C|r to copy URL:", tostring(sourceName or "Source")))
    pcall(function() f.editBox:SetText(url) end)
    f:Show()
    f:Raise()
    pcall(function()
        f.editBox:SetFocus()
        f.editBox:HighlightText()
    end)
end

-- Reusable Blizzard blue-and-gold Top-Right Source Tag badge (safe padding, never overlaps close/action buttons)
function PB:CreateSourceBadge(parent, compact)
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local badge = CreateFrame("Button", nil, parent, template)
    badge:SetHeight(compact and 18 or 22)
    badge:SetWidth(compact and 138 or 162)

    if badge.SetBackdrop then
        pcall(function()
            badge:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            badge:SetBackdropColor(0.03, 0.08, 0.18, 0.94)
            badge:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.85)
        end)
    end

    local txt = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", badge, "LEFT", 7, 0)
    txt:SetPoint("RIGHT", badge, "RIGHT", -7, 0)
    txt:SetJustifyH("CENTER")
    if txt.SetWordWrap then txt:SetWordWrap(false) end
    if txt.SetMaxLines then txt:SetMaxLines(1) end
    badge.txt = txt
    badge.compact = compact and true or false

    badge:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        local srcName = tostring(self.sourceName or "Custom")
        GameTooltip:AddLine("Spec Source: " .. srcName, 1.0, 0.85, 0.1)
        if self.sourceUrl and self.sourceUrl ~= "" then
            GameTooltip:AddLine(self.sourceUrl, 0.35, 0.78, 1.0, true)
            GameTooltip:AddLine("Click to open copy dialog (Ctrl+C).", 0.2, 1.0, 0.4)
        else
            GameTooltip:AddLine("Local / no external URL configured.", 0.75, 0.75, 0.75)
            GameTooltip:AddLine("Add an optional source URL in /he plan.", 0.65, 0.65, 0.65)
        end
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    badge:SetScript("OnClick", function(self)
        pcall(function()
            PB:ShowSourceUrlPopup(self.sourceName, self.sourceUrl)
        end)
    end)

    function badge:SetSource(srcInfo)
        local name = (srcInfo and srcInfo.name and srcInfo.name ~= "") and tostring(srcInfo.name) or "Custom"
        local url = (srcInfo and srcInfo.url and srcInfo.url ~= "") and tostring(srcInfo.url) or nil
        self.sourceName = name
        self.sourceUrl = url

        local displayName = name
        if string.len(displayName) > 16 then
            displayName = string.sub(displayName, 1, 15) .. ".."
        end

        if url then
            self.txt:SetText(self.compact
                and ("|cff4dc3ff" .. displayName .. "|r |cffffd100[URL]|r")
                or ("Source: |cff4dc3ff" .. displayName .. "|r |cffffd100[Copy]|r"))
            if self.SetBackdropBorderColor then
                pcall(self.SetBackdropBorderColor, self, 0.95, 0.78, 0.18, 0.95)
            end
        else
            self.txt:SetText(self.compact
                and ("|cffffd100" .. displayName .. "|r |cff888888(Local)|r")
                or ("Source: |cffffd100" .. displayName .. "|r |cff888888(Local)|r"))
            if self.SetBackdropBorderColor then
                pcall(self.SetBackdropBorderColor, self, 0.40, 0.58, 0.80, 0.70)
            end
        end

        local strW = (self.txt.GetStringWidth and self.txt:GetStringWidth()) or 110
        local minW = self.compact and 104 or 124
        local maxW = self.compact and 156 or 196
        self:SetWidth(math.max(minW, math.min(maxW, math.ceil(strW) + 18)))
    end

    return badge
end

-- Automatically sync Talent Advisor (Primary Group 1 & Secondary Group 2), Guide Reference, and Stat Caps
function PB:ApplyPlan(silent)
    local p = PB:GetPlan()
    p.promptOnDualSpecUnlock = (p.secondaryMode == "ask")
    p.secondaryConfigured = (p.secondaryMode ~= "ask")

    -- 1. Sync Primary Spec (group 1) AND Secondary Spec (group 2) into Talent Advisor immediately
    if NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
        pcall(function() NS.TalentAdvisor:ApplyPlanFocus(p.specFocus, p.metaSource, 1) end)
        if p.secondaryMode == "PvE" or p.secondaryMode == "Raid" or p.secondaryMode == "PvP" or p.secondaryMode == "Meta" or p.secondaryMode == "Custom" then
            pcall(function() NS.TalentAdvisor:ApplyPlanFocus(p.secondaryMode, p.secondaryMetaSource, 2) end)
        end
    end

    -- 2. Sync Guide Reference & Stat Caps windows
    if NS.GuideReferenceUI and NS.GuideReferenceUI.frame and NS.GuideReferenceUI.frame:IsShown() then
        pcall(function() NS.GuideReferenceUI:Refresh() end)
    end
    if NS.StatCapsUI and NS.StatCapsUI.Refresh then
        pcall(function() NS.StatCapsUI:Refresh() end)
    end

    if not silent then
        local routeTxt = (p.useBankAlt == false)
            and "|cff00ff00Direct Between Crafters (No Bank Alt)|r"
            or  "|cff00ff00Dedicated Bank Alt Enabled|r"
        NS:Print(string.format("|cff00aeffPlan Applied:|r Primary = |cffffd100%s|r | Secondary = |cffffd100%s|r | Mail = %s",
            PB:GetPlanDisplayLabel(1), PB:GetSecondaryDisplayLabel(), routeTxt))
    end

    if NS.Onboarding and NS.Onboarding.RefreshIfShown then
        pcall(function() NS.Onboarding:RefreshIfShown() end)
    end
    if NS.WaveTracker and NS.WaveTracker.RefreshUI then
        pcall(function() NS.WaveTracker:RefreshUI() end)
    end
end

local function StyleSelectButton(btn, isSelected, label)
    if not btn then return end
    if isSelected then
        btn:SetText("|cff00ff00[X]|r " .. label)
    else
        btn:SetText("|cffaaaaaa[ ]|r " .. label)
    end
end

local function BuildCustomInputPanel(parent, prefix, anchorY, onChanged)
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local box = CreateFrame("Frame", nil, parent, template)
    box:SetPoint("TOPLEFT", 16, anchorY)
    box:SetPoint("TOPRIGHT", -16, anchorY)
    box:SetHeight(64)
    ApplySubBoxBackdrop(box)

    local lbl1 = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl1:SetPoint("TOPLEFT", 8, -9)
    lbl1:SetText("|cffffd100Spec Name:|r")

    local ebName = CreateFrame("EditBox", prefix .. "SpecNameEB", box, "InputBoxTemplate")
    ebName:SetSize(166, 20)
    ebName:SetPoint("LEFT", lbl1, "RIGHT", 8, 0)
    ebName:SetAutoFocus(false)

    local lbl2 = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl2:SetPoint("LEFT", ebName, "RIGHT", 12, 0)
    lbl2:SetText("|cffffd100Source:|r")

    local ebSrc = CreateFrame("EditBox", prefix .. "SourceNameEB", box, "InputBoxTemplate")
    ebSrc:SetSize(168, 20)
    ebSrc:SetPoint("LEFT", lbl2, "RIGHT", 8, 0)
    ebSrc:SetAutoFocus(false)

    local lbl3 = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl3:SetPoint("TOPLEFT", 8, -37)
    lbl3:SetText("|cffffd100URL (Optional):|r")

    local ebUrl = CreateFrame("EditBox", prefix .. "SourceUrlEB", box, "InputBoxTemplate")
    ebUrl:SetSize(392, 20)
    ebUrl:SetPoint("LEFT", lbl3, "RIGHT", 10, 0)
    ebUrl:SetAutoFocus(false)

    local function wireEdit(eb)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        eb:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            onChanged(ebName:GetText(), ebSrc:GetText(), ebUrl:GetText(), true)
        end)
        eb:SetScript("OnEditFocusLost", function()
            onChanged(ebName:GetText(), ebSrc:GetText(), ebUrl:GetText(), true)
        end)
        eb:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                onChanged(ebName:GetText(), ebSrc:GetText(), ebUrl:GetText(), false)
            end
        end)
    end
    wireEdit(ebName)
    wireEdit(ebSrc)
    wireEdit(ebUrl)

    box.ebName = ebName
    box.ebSrc = ebSrc
    box.ebUrl = ebUrl
    box:Hide()
    return box
end

function PB:Refresh()
    local f = PB.frame
    if not f then return end
    local p = PB:GetPlan()

    -- Step A: Primary Spec
    local activeDesc = ""
    for _, item in ipairs(f.focusBtns) do
        local isSel = (p.specFocus == item.data.id)
        StyleSelectButton(item.btn, isSel, item.data.label)
        if isSel then activeDesc = item.data.desc end
    end
    f.focusDesc:SetText("|cff00aeffPrimary Focus:|r " .. activeDesc)

    if p.specFocus == "Meta" then
        f.metaBox:Show()
        f.customBox:Hide()
        for _, item in ipairs(f.metaBtns) do
            StyleSelectButton(item.btn, p.metaSource == item.source, item.source)
        end
    elseif p.specFocus == "Custom" then
        f.metaBox:Hide()
        f.customBox:Show()
        if not f.customBox.ebName:HasFocus() then f.customBox.ebName:SetText(p.customSpecName or "") end
        if not f.customBox.ebSrc:HasFocus() then f.customBox.ebSrc:SetText(p.customSourceName or "") end
        if not f.customBox.ebUrl:HasFocus() then f.customBox.ebUrl:SetText(p.customSourceUrl or "") end
    else
        f.metaBox:Hide()
        f.customBox:Hide()
    end

    -- Step B: Secondary Spec
    for _, item in ipairs(f.secBtns) do
        StyleSelectButton(item.btn, p.secondaryMode == item.data.id, item.data.label)
    end

    if p.secondaryMode == "Meta" then
        f.secMetaBox:Show()
        f.secCustomBox:Hide()
        for _, item in ipairs(f.secMetaBtns) do
            StyleSelectButton(item.btn, p.secondaryMetaSource == item.source, item.source)
        end
    elseif p.secondaryMode == "Custom" then
        f.secMetaBox:Hide()
        f.secCustomBox:Show()
        if not f.secCustomBox.ebName:HasFocus() then f.secCustomBox.ebName:SetText(p.secondaryCustomSpecName or "") end
        if not f.secCustomBox.ebSrc:HasFocus() then f.secCustomBox.ebSrc:SetText(p.secondaryCustomSourceName or "") end
        if not f.secCustomBox.ebUrl:HasFocus() then f.secCustomBox.ebUrl:SetText(p.secondaryCustomSourceUrl or "") end
    else
        f.secMetaBox:Hide()
        f.secCustomBox:Hide()
    end

    -- Step C: Bank Alt
    StyleSelectButton(f.bankYesBtn, p.useBankAlt == true, "Yes — Use a Dedicated Bank Alt")
    StyleSelectButton(f.bankNoBtn,  p.useBankAlt == false, "No — No Bank Alt (Route Directly Between Crafters)")

    local bankSummary = (p.useBankAlt == false)
        and "|cff00ff00Direct Crafter-to-Crafter|r"
        or  "|cffffd100Dedicated Bank Alt|r"

    local primSummary
    if p.specFocus == "Meta" then
        primSummary = "Meta (" .. tostring(p.metaSource) .. ")"
    elseif p.specFocus == "Custom" then
        local cName = PB:GetCustomSpecConfig(1)
        primSummary = "Custom (" .. tostring(cName) .. ")"
    else
        primSummary = tostring(p.specFocus)
    end

    f.summaryTxt:SetText(string.format(
        "|cffffd100Active Plan:|r Primary = |cff00ff00%s|r  |  Secondary = |cff00aeff%s|r  |  Mail = %s",
        primSummary,
        PB:GetSecondaryDisplayLabel(),
        bankSummary
    ))
end

function PB:Show()
    PB:GetPlan()
    if not PB.frame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEnginePlanBuilderFrame", UIParent, template)
        f:SetSize(564, 628)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 12)
        f:SetFrameStrata("DIALOG")
        f:SetFrameLevel(145)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(f, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEnginePlanBuilderFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(44)
        if headerBg.SetColorTexture then
            headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96)
        else
            headerBg:SetTexture("Interface\\Buttons\\WHITE8x8")
            headerBg:SetVertexColor(0.06, 0.16, 0.34, 0.96)
        end

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Playstyle & Roster Plan Builder|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetText("Built for World of Warcraft: Forever — configure Primary Spec, Secondary Spec & Mail Strategy (|cffffd100/he plan|r).")

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        -- ==========================================
        -- STEP A: PRIMARY SPEC FOCUS (GROUP 1)
        -- ==========================================
        local stepALbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        stepALbl:SetPoint("TOPLEFT", 16, -56)
        stepALbl:SetText("|cffffd100Step A — Primary Spec Focus (Spec Group 1):|r")

        -- 5 options laid out cleanly on 2 rows: Row 1 (PvE, Raid, PvP), Row 2 (Meta Website Spec, Custom Spec)
        f.focusBtns = {}
        for i, opt in ipairs(PB.SPEC_FOCUS_OPTIONS) do
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            if i <= 3 then
                b:SetSize(172, 22)
                b:SetPoint("TOPLEFT", 16 + (i - 1) * 180, -76)
            else
                b:SetSize(262, 22)
                b:SetPoint("TOPLEFT", 16 + (i - 4) * 270, -102)
            end
            b:SetScript("OnClick", function()
                local plan = PB:GetPlan()
                plan.specFocus = opt.id
                if NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                    pcall(function() NS.TalentAdvisor:ApplyPlanFocus(plan.specFocus, plan.metaSource, 1) end)
                end
                PB:Refresh()
            end)
            f.focusBtns[i] = { btn = b, data = opt }
        end

        local focusDesc = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        focusDesc:SetPoint("TOPLEFT", 16, -129)
        focusDesc:SetWidth(532)
        focusDesc:SetJustifyH("LEFT")
        f.focusDesc = focusDesc

        local metaBox = CreateFrame("Frame", nil, f, template)
        metaBox:SetPoint("TOPLEFT", 16, -148)
        metaBox:SetPoint("TOPRIGHT", -16, -148)
        metaBox:SetHeight(64)
        ApplySubBoxBackdrop(metaBox)

        local metaLbl = metaBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        metaLbl:SetPoint("TOPLEFT", 8, -6)
        metaLbl:SetText("|cffffd100Primary Meta Website / Creator Spec Source:|r")

        f.metaBtns = {}
        for idx, src in ipairs(PB.META_SOURCES) do
            local mb = CreateFrame("Button", nil, metaBox, "UIPanelButtonTemplate")
            mb:SetSize(82, 22)
            mb:SetPoint("TOPLEFT", 8 + (idx - 1) * 86, -28)
            mb:SetScript("OnClick", function()
                local plan = PB:GetPlan()
                plan.metaSource = src
                if NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                    pcall(function() NS.TalentAdvisor:ApplyPlanFocus(plan.specFocus, plan.metaSource, 1) end)
                end
                PB:Refresh()
            end)
            f.metaBtns[idx] = { btn = mb, source = src }
        end
        f.metaBox = metaBox

        f.customBox = BuildCustomInputPanel(f, "WOWEnginePrimCustom", -148, function(cName, cSrc, cUrl, applyNow)
            local plan = PB:GetPlan()
            plan.customSpecName = C.Trim(cName or "")
            plan.customSourceName = C.Trim(cSrc or "")
            plan.customSourceUrl = C.Trim(cUrl or "")
            if applyNow and NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                pcall(function() NS.TalentAdvisor:ApplyPlanFocus("Custom", nil, 1) end)
            end
        end)

        -- ==========================================
        -- STEP B: SECONDARY SPEC FOCUS (GROUP 2)
        -- ==========================================
        local stepBLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        stepBLbl:SetPoint("TOPLEFT", 16, -222)
        stepBLbl:SetText("|cffffd100Step B — Secondary Spec Focus (Dual Spec / Group 2):|r")

        -- 7 options on 3 rows: Row 1 (PvE, Raid, PvP), Row 2 (Meta, Custom), Row 3 (none, ask)
        f.secBtns = {}
        for i, opt in ipairs(PB.SECONDARY_OPTIONS) do
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            if i <= 3 then
                b:SetSize(172, 22)
                b:SetPoint("TOPLEFT", 16 + (i - 1) * 180, -242)
            elseif i <= 5 then
                b:SetSize(262, 22)
                b:SetPoint("TOPLEFT", 16 + (i - 4) * 270, -268)
            else
                b:SetSize(262, 22)
                b:SetPoint("TOPLEFT", 16 + (i - 6) * 270, -294)
            end
            b:SetScript("OnClick", function()
                local plan = PB:GetPlan()
                plan.secondaryMode = opt.id
                plan.promptOnDualSpecUnlock = (opt.id == "ask")
                plan.secondaryConfigured = (opt.id ~= "ask")
                if (opt.id == "PvE" or opt.id == "Raid" or opt.id == "PvP" or opt.id == "Meta" or opt.id == "Custom")
                    and NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                    pcall(function() NS.TalentAdvisor:ApplyPlanFocus(opt.id, plan.secondaryMetaSource, 2) end)
                end
                PB:Refresh()
            end)
            f.secBtns[i] = { btn = b, data = opt }
        end

        local secMetaBox = CreateFrame("Frame", nil, f, template)
        secMetaBox:SetPoint("TOPLEFT", 16, -324)
        secMetaBox:SetPoint("TOPRIGHT", -16, -324)
        secMetaBox:SetHeight(64)
        ApplySubBoxBackdrop(secMetaBox)

        local secMetaLbl = secMetaBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        secMetaLbl:SetPoint("TOPLEFT", 8, -6)
        secMetaLbl:SetText("|cffffd100Secondary Meta Website / Creator Spec Source:|r")

        f.secMetaBtns = {}
        for idx, src in ipairs(PB.META_SOURCES) do
            local mb = CreateFrame("Button", nil, secMetaBox, "UIPanelButtonTemplate")
            mb:SetSize(82, 22)
            mb:SetPoint("TOPLEFT", 8 + (idx - 1) * 86, -28)
            mb:SetScript("OnClick", function()
                local plan = PB:GetPlan()
                plan.secondaryMetaSource = src
                if NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                    pcall(function() NS.TalentAdvisor:ApplyPlanFocus(plan.secondaryMode, plan.secondaryMetaSource, 2) end)
                end
                PB:Refresh()
            end)
            f.secMetaBtns[idx] = { btn = mb, source = src }
        end
        f.secMetaBox = secMetaBox

        f.secCustomBox = BuildCustomInputPanel(f, "WOWEngineSecCustom", -324, function(cName, cSrc, cUrl, applyNow)
            local plan = PB:GetPlan()
            plan.secondaryCustomSpecName = C.Trim(cName or "")
            plan.secondaryCustomSourceName = C.Trim(cSrc or "")
            plan.secondaryCustomSourceUrl = C.Trim(cUrl or "")
            if applyNow and NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                pcall(function() NS.TalentAdvisor:ApplyPlanFocus("Custom", nil, 2) end)
            end
        end)

        -- ==========================================
        -- STEP C: BANK ALT CHOICE
        -- ==========================================
        local stepCLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        stepCLbl:SetPoint("TOPLEFT", 16, -398)
        stepCLbl:SetText("|cffffd100Step C — Bank Alt Choice (Mail & Shipping Strategy):|r")

        local bankYesBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bankYesBtn:SetSize(532, 22)
        bankYesBtn:SetPoint("TOPLEFT", 16, -418)
        bankYesBtn:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            plan.useBankAlt = true
            PB:Refresh()
        end)
        f.bankYesBtn = bankYesBtn

        local bankNoBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bankNoBtn:SetSize(532, 22)
        bankNoBtn:SetPoint("TOPLEFT", 16, -444)
        bankNoBtn:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            plan.useBankAlt = false
            PB:Refresh()
        end)
        f.bankNoBtn = bankNoBtn

        -- Live Plan Summary Box
        local summaryBox = CreateFrame("Frame", nil, f, template)
        summaryBox:SetPoint("TOPLEFT", 16, -478)
        summaryBox:SetPoint("TOPRIGHT", -16, -478)
        summaryBox:SetHeight(42)
        if summaryBox.SetBackdrop then
            pcall(function()
                summaryBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                summaryBox:SetBackdropColor(0.03, 0.08, 0.16, 0.92)
                summaryBox:SetBackdropBorderColor(0.35, 0.65, 0.95, 0.65)
            end)
        end

        local summaryTxt = summaryBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        summaryTxt:SetPoint("TOPLEFT", 10, -8)
        summaryTxt:SetPoint("RIGHT", summaryBox, "RIGHT", -10, 0)
        summaryTxt:SetJustifyH("LEFT")
        f.summaryTxt = summaryTxt

        -- Footer Buttons
        local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        saveBtn:SetSize(116, 26)
        saveBtn:SetPoint("BOTTOMLEFT", 16, 14)
        saveBtn:SetText("Save & Apply")
        saveBtn:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            plan.completed = true
            PB:ApplyPlan()
            f:Hide()
        end)

        local treeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        treeBtn:SetSize(100, 26)
        treeBtn:SetPoint("LEFT", saveBtn, "RIGHT", 5, 0)
        treeBtn:SetText("View Full Tree")
        treeBtn:SetScript("OnClick", function()
            PB:ApplyPlan(true)
            if NS.TalentAdvisor and NS.TalentAdvisor.OpenFullTreePreview then
                pcall(function() NS.TalentAdvisor:OpenFullTreePreview() end)
            end
        end)

        local guideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        guideBtn:SetSize(84, 26)
        guideBtn:SetPoint("LEFT", treeBtn, "RIGHT", 5, 0)
        guideBtn:SetText("Spec Guide")
        guideBtn:SetScript("OnClick", function()
            PB:ApplyPlan(true)
            if NS.GuideReferenceUI and NS.GuideReferenceUI.Show then
                pcall(function() NS.GuideReferenceUI:Show() end)
            end
        end)

        local setupBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        setupBtn:SetSize(106, 26)
        setupBtn:SetPoint("LEFT", guideBtn, "RIGHT", 5, 0)
        setupBtn:SetText("Setup Wizard")
        setupBtn:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            plan.completed = true
            PB:ApplyPlan()
            f:Hide()
            if NS.Onboarding and NS.Onboarding.Show then
                pcall(function() NS.Onboarding:Show(1) end)
            end
        end)

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(66, 26)
        closeFoot:SetPoint("BOTTOMRIGHT", -16, 14)
        closeFoot:SetText("Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        PB.frame = f
    end

    PB:Refresh()
    PB.frame:Show()
    PB.frame:Raise()
end

-- ============================================================
-- STREAMLINED SECONDARY-SPEC-ONLY WIZARD (/he plan secondary)
-- ============================================================

function PB:RefreshSecondaryWizard()
    local sf = PB.secondaryFrame
    if not sf then return end
    local p = PB:GetPlan()

    for _, item in ipairs(sf.secBtns) do
        StyleSelectButton(item.btn, p.secondaryMode == item.data.id, item.data.label)
    end

    if p.secondaryMode == "Meta" then
        sf.secMetaBox:Show()
        sf.secCustomBox:Hide()
        for _, item in ipairs(sf.secMetaBtns) do
            StyleSelectButton(item.btn, p.secondaryMetaSource == item.source, item.source)
        end
    elseif p.secondaryMode == "Custom" then
        sf.secMetaBox:Hide()
        sf.secCustomBox:Show()
        if not sf.secCustomBox.ebName:HasFocus() then sf.secCustomBox.ebName:SetText(p.secondaryCustomSpecName or "") end
        if not sf.secCustomBox.ebSrc:HasFocus() then sf.secCustomBox.ebSrc:SetText(p.secondaryCustomSourceName or "") end
        if not sf.secCustomBox.ebUrl:HasFocus() then sf.secCustomBox.ebUrl:SetText(p.secondaryCustomSourceUrl or "") end
    else
        sf.secMetaBox:Hide()
        sf.secCustomBox:Hide()
    end

    sf.statusTxt:SetText("|cffffd100Selected Secondary Spec:|r |cff00ff00" .. PB:GetSecondaryDisplayLabel() .. "|r")
end

function PB:ShowSecondaryWizard()
    PB:GetPlan()
    if not PB.secondaryFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local sf = CreateFrame("Frame", "WOWEngineSecondarySpecFrame", UIParent, template)
        sf:SetSize(564, 342)
        sf:SetPoint("CENTER", UIParent, "CENTER", 0, 35)
        sf:SetFrameStrata("DIALOG")
        sf:SetFrameLevel(155)
        sf:SetClampedToScreen(true)
        sf:SetMovable(true)
        sf:EnableMouse(true)
        sf:RegisterForDrag("LeftButton")
        sf:SetScript("OnDragStart", function(self) self:StartMoving() end)
        sf:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyBlueGoldBackdrop(sf, 0.98)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineSecondarySpecFrame")
        end

        local headerBg = sf:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(44)
        if headerBg.SetColorTexture then
            headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96)
        else
            headerBg:SetTexture("Interface\\Buttons\\WHITE8x8")
            headerBg:SetVertexColor(0.06, 0.16, 0.34, 0.96)
        end

        local title = sf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Secondary Spec Setup Wizard|r")

        local sub = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetText("Dual Spec detected! Choose your Secondary Spec (Group 2) focus below:")

        local closeBtn = CreateFrame("Button", nil, sf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() sf:Hide() end)

        sf.secBtns = {}
        for i, opt in ipairs(PB.SECONDARY_OPTIONS) do
            local b = CreateFrame("Button", nil, sf, "UIPanelButtonTemplate")
            if i <= 3 then
                b:SetSize(172, 24)
                b:SetPoint("TOPLEFT", 16 + (i - 1) * 180, -60)
            elseif i <= 5 then
                b:SetSize(262, 24)
                b:SetPoint("TOPLEFT", 16 + (i - 4) * 270, -88)
            else
                b:SetSize(262, 24)
                b:SetPoint("TOPLEFT", 16 + (i - 6) * 270, -116)
            end
            b:SetScript("OnClick", function()
                local plan = PB:GetPlan()
                plan.secondaryMode = opt.id
                plan.promptOnDualSpecUnlock = (opt.id == "ask")
                plan.secondaryConfigured = (opt.id ~= "ask")
                if (opt.id == "PvE" or opt.id == "Raid" or opt.id == "PvP" or opt.id == "Meta" or opt.id == "Custom")
                    and NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                    pcall(function() NS.TalentAdvisor:ApplyPlanFocus(opt.id, plan.secondaryMetaSource, 2) end)
                end
                PB:RefreshSecondaryWizard()
            end)
            sf.secBtns[i] = { btn = b, data = opt }
        end

        local secMetaBox = CreateFrame("Frame", nil, sf, template)
        secMetaBox:SetPoint("TOPLEFT", 16, -150)
        secMetaBox:SetPoint("TOPRIGHT", -16, -150)
        secMetaBox:SetHeight(64)
        ApplySubBoxBackdrop(secMetaBox)

        local secMetaLbl = secMetaBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        secMetaLbl:SetPoint("TOPLEFT", 8, -6)
        secMetaLbl:SetText("|cffffd100Select Meta Website / Creator Spec Source:|r")

        sf.secMetaBtns = {}
        for idx, src in ipairs(PB.META_SOURCES) do
            local mb = CreateFrame("Button", nil, secMetaBox, "UIPanelButtonTemplate")
            mb:SetSize(82, 22)
            mb:SetPoint("TOPLEFT", 8 + (idx - 1) * 86, -28)
            mb:SetScript("OnClick", function()
                local plan = PB:GetPlan()
                plan.secondaryMetaSource = src
                if NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                    pcall(function() NS.TalentAdvisor:ApplyPlanFocus(plan.secondaryMode, plan.secondaryMetaSource, 2) end)
                end
                PB:RefreshSecondaryWizard()
            end)
            sf.secMetaBtns[idx] = { btn = mb, source = src }
        end
        sf.secMetaBox = secMetaBox

        sf.secCustomBox = BuildCustomInputPanel(sf, "WOWEngineWizSecCustom", -150, function(cName, cSrc, cUrl, applyNow)
            local plan = PB:GetPlan()
            plan.secondaryCustomSpecName = C.Trim(cName or "")
            plan.secondaryCustomSourceName = C.Trim(cSrc or "")
            plan.secondaryCustomSourceUrl = C.Trim(cUrl or "")
            if applyNow and NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
                pcall(function() NS.TalentAdvisor:ApplyPlanFocus("Custom", nil, 2) end)
            end
        end)

        local statusTxt = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusTxt:SetPoint("TOPLEFT", 16, -228)
        statusTxt:SetWidth(532)
        statusTxt:SetJustifyH("LEFT")
        sf.statusTxt = statusTxt

        local saveBtn = CreateFrame("Button", nil, sf, "UIPanelButtonTemplate")
        saveBtn:SetSize(164, 26)
        saveBtn:SetPoint("BOTTOMLEFT", 16, 14)
        saveBtn:SetText("Save Secondary Spec")
        saveBtn:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            local cKey = C.CanonicalCharKey(C.GetPlayerName() or "Player") or "player"
            plan.dualSpecPromptedByChar[cKey] = true
            PB:ApplyPlan()
            sf:Hide()
        end)

        local treeBtn = CreateFrame("Button", nil, sf, "UIPanelButtonTemplate")
        treeBtn:SetSize(124, 26)
        treeBtn:SetPoint("LEFT", saveBtn, "RIGHT", 8, 0)
        treeBtn:SetText("View Full Tree")
        treeBtn:SetScript("OnClick", function()
            PB:ApplyPlan(true)
            if NS.TalentAdvisor and NS.TalentAdvisor.OpenFullTreePreview then
                pcall(function() NS.TalentAdvisor:OpenFullTreePreview(nil, 2) end)
            end
        end)

        local closeFoot = CreateFrame("Button", nil, sf, "UIPanelButtonTemplate")
        closeFoot:SetSize(80, 26)
        closeFoot:SetPoint("BOTTOMRIGHT", -16, 14)
        closeFoot:SetText("Close")
        closeFoot:SetScript("OnClick", function() sf:Hide() end)

        PB.secondaryFrame = sf
    end

    PB:RefreshSecondaryWizard()
    PB.secondaryFrame:Show()
    PB.secondaryFrame:Raise()
end

function PB:Toggle()
    if PB.frame and PB.frame:IsShown() then
        PB.frame:Hide()
    else
        PB:Show()
    end
end

-- Monitor Dual Spec unlock transition (1 -> 2 spec groups) on WoW Forever 16001
function PB:CheckDualSpecUnlock()
    local p = PB:GetPlan()
    local cKey = C.CanonicalCharKey(C.GetPlayerName() or "Player") or "player"
    local numGroups = PB:GetNumSpecGroupsSafe()
    local prevGroups = tonumber(p.lastKnownSpecGroupsByChar[cKey])

    if prevGroups == nil then
        p.lastKnownSpecGroupsByChar[cKey] = numGroups
        return
    end

    if prevGroups < 2 and numGroups >= 2 then
        p.lastKnownSpecGroupsByChar[cKey] = numGroups
        if p.promptOnDualSpecUnlock and (not p.secondaryConfigured) and (not p.dualSpecPromptedByChar[cKey]) then
            p.dualSpecPromptedByChar[cKey] = true
            NS:Print("|cff00ff00Dual Spec unlocked!|r Opening the |cffffd100Secondary Spec Setup Wizard|r...")
            PB:ShowSecondaryWizard()
        end
    else
        p.lastKnownSpecGroupsByChar[cKey] = numGroups
    end
end

local pbEvents = CreateFrame("Frame")
pcall(pbEvents.RegisterEvent, pbEvents, "PLAYER_ENTERING_WORLD")
pcall(pbEvents.RegisterEvent, pbEvents, "PLAYER_TALENT_UPDATE")
pcall(pbEvents.RegisterEvent, pbEvents, "ACTIVE_TALENT_GROUP_CHANGED")
pbEvents:SetScript("OnEvent", function(_, event)
    pcall(function()
        PB:CheckDualSpecUnlock()
        if event == "ACTIVE_TALENT_GROUP_CHANGED" then
            if NS.TalentAdvisor and NS.TalentAdvisor.UpdateTalentHighlight then
                NS.TalentAdvisor:UpdateTalentHighlight()
            end
            if NS.GuideReferenceUI and NS.GuideReferenceUI.frame and NS.GuideReferenceUI.frame:IsShown() then
                NS.GuideReferenceUI:Refresh()
            end
            if NS.StatCapsUI and NS.StatCapsUI.Refresh then
                NS.StatCapsUI:Refresh()
            end
        end
    end)
end)
