local addonName, NS = ...
NS.PlanBuilder = {}
local PB = NS.PlanBuilder
local C = NS.Compat

-- Hot-path Lua stdlib localization (FU-068 / OPT-5)
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

PB.frame = nil
PB.secondaryFrame = nil
PB.urlCopyFrame = nil

PB.PLAYSTYLE_OPTIONS = {
    { id = "Leveling", label = "Leveling",       desc = "Prioritizes leveling & solo efficiency specs (Lv 10-60 / Lv 5-55)." },
    { id = "Raid",     label = "PvE Raid",       desc = "Prioritizes Lv 60 endgame Raid DPS, Healer, and Tank specs & caps." },
    { id = "Tank",     label = "Tank / Dungeon", desc = "Prioritizes Tank / Prot / Bear Dungeon & Raid specs (440 Defense)." },
    { id = "PvP",      label = "PvP",            desc = "Prioritizes PvP survivability, burst builds, and PvP Hit caps (5%/3%)." },
    { id = "All",      label = "All",            desc = "Shows all class guides without playstyle filtering." },
}

PB.SPEC_FOCUS_OPTIONS = {
    { id = "PvE",    label = "PvE (Leveling / Solo)", desc = "Prioritizes leveling & solo efficiency builds and hit/crit milestones." },
    { id = "Raid",   label = "Raid (Endgame PvE)",    desc = "Prioritizes raid-capped DPS, Tank, and Healer talent builds & stat caps." },
    { id = "PvP",    label = "PvP (Arena / BGs)",     desc = "Prioritizes PvP survivability, burst builds, and PvP hit targets (5%/3%)." },
    { id = "Meta",   label = "Meta Website Spec",     desc = "Follows your chosen community meta spec guide source." },
    { id = "Custom", label = "Custom Spec",           desc = "Use your own custom spec name and optional source name / URL (no forced preset)." },
}

PB.SECONDARY_OPTIONS = {
    { id = "Active", label = "Configure Secondary Spec (Group 2)" },
    { id = "none",   label = "Not Using Secondary Spec" },
    { id = "ask",    label = "Ask on Dual Spec Unlock" },
}

PB.SOURCE_FILTER_OPTIONS = {
    { id = "ALL",                   label = "All Sources" },
    { id = "ILLUSORYBIAS PVE RAID", label = "Ms. Herman PvE" },
    { id = "ILLUSORYBIAS PVP",      label = "IllusoryBias PvP" },
    { id = "ARCHON.GG",             label = "Archon.gg" },
    { id = "MOBALYTICS.GG",         label = "Mobalytics.gg" },
    { id = "MAXROLL.GG",            label = "Maxroll.gg" },
    { id = "WOWHEAD.COM/FOREVER",   label = "Wowhead/Forever" },
    { id = "WOWFOREVERMETA.IO",     label = "ForeverMeta.io" },
    { id = "CUSTOM",                label = "Custom Spec" },
}

PB.META_SOURCES = {
    "ARCHON.GG",
    "MOBALYTICS.GG",
    "MAXROLL.GG",
    "WOWHEAD.COM/FOREVER",
    "WOWFOREVERMETA.IO",
    "ILLUSORYBIAS PVE RAID",
    "ILLUSORYBIAS PVP",
}

PB.META_SOURCE_URLS = {
    ["ARCHON.GG"]             = "https://www.archon.gg/forever",
    ["MOBALYTICS.GG"]         = "https://mobalytics.gg/wow",
    ["MAXROLL.GG"]            = "https://maxroll.gg/wow",
    ["WOWHEAD.COM/FOREVER"]   = "https://www.wowhead.com/forever/guides",
    ["WOWFOREVERMETA.IO"]     = "https://wowforevermeta.io/",
    ["ILLUSORYBIAS PVE RAID"] = nil,
    ["ILLUSORYBIAS PVP"]      = nil,
    ["Wowhead"]               = "https://www.wowhead.com/forever/guides",
    ["Icy Veins"]             = "https://www.icy-veins.com/wow-forever/",
    ["Archon.gg"]             = "https://www.archon.gg/forever",
    ["Murlok.io"]             = "https://murlok.io/",
    ["Mobalytics"]            = "https://mobalytics.gg/wow",
    ["Ms. Herman"]            = nil,
}

local function ApplyBlueGoldBackdrop(f, alpha, opts)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        local regOpts = type(opts) == "table" and opts or { kind = "window" }
        if alpha ~= nil and regOpts.alpha == nil then regOpts.alpha = tonumber(alpha) end
        NS.Theme:RegisterFrame(f, regOpts)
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
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(box, { kind = "panel" })
        return
    end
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
    if p.primaryPlaystyle == nil then
        if p.specFocus == "PvP" then p.primaryPlaystyle = "PvP"
        elseif p.specFocus == "Raid" then p.primaryPlaystyle = "Raid"
        else p.primaryPlaystyle = "Leveling" end
    end
    if p.primarySourceFilter == nil then
        if p.specFocus == "Custom" then p.primarySourceFilter = "CUSTOM"
        elseif p.specFocus == "Meta" and p.metaSource then
            local gi = NS.GuideIndex
            p.primarySourceFilter = (gi and gi.ResolveSourceKey and gi:ResolveSourceKey(p.metaSource)) or "ALL"
        else p.primarySourceFilter = "ALL" end
    end
    if p.primaryShowAll == nil then p.primaryShowAll = false end
    if p.secondaryPlaystyle == nil then
        if p.secondaryMode == "PvP" then p.secondaryPlaystyle = "PvP"
        elseif p.secondaryMode == "Raid" then p.secondaryPlaystyle = "Raid"
        else p.secondaryPlaystyle = "Raid" end
    end
    if p.secondarySourceFilter == nil then
        if p.secondaryMode == "Custom" then p.secondarySourceFilter = "CUSTOM"
        elseif p.secondaryMode == "Meta" and p.secondaryMetaSource then
            local gi = NS.GuideIndex
            p.secondarySourceFilter = (gi and gi.ResolveSourceKey and gi:ResolveSourceKey(p.secondaryMetaSource)) or "ALL"
        else p.secondarySourceFilter = "ALL" end
    end
    if p.secondaryShowAll == nil then p.secondaryShowAll = false end
    if p.promptOnDualSpecUnlock == nil then p.promptOnDualSpecUnlock = (p.secondaryMode == "ask") end
    if p.secondaryConfigured == nil then p.secondaryConfigured = (p.secondaryMode ~= "ask") end
    if p.useBankAlt == nil then p.useBankAlt = true end
    if type(p.lastKnownSpecGroupsByChar) ~= "table" then p.lastKnownSpecGroupsByChar = {} end
    if type(p.dualSpecPromptedByChar) ~= "table" then p.dualSpecPromptedByChar = {} end
    return p
end

-- Returns (playstyle, sourceFilter, showAllOverride) for spec group 1 (Primary) or 2 (Secondary)
function PB:GetGroupFilterConfig(groupNum)
    local p = PB:GetPlan()
    local g = tonumber(groupNum) or PB:GetActiveSpecGroupSafe()
    if g == 2 then
        return tostring(p.secondaryPlaystyle or "Raid"), tostring(p.secondarySourceFilter or "ALL"), p.secondaryShowAll == true
    end
    return tostring(p.primaryPlaystyle or "Leveling"), tostring(p.primarySourceFilter or "ALL"), p.primaryShowAll == true
end

local function SyncLegacyFocusFields(p, grp)
    if type(p) ~= "table" then return end
    if grp == 2 then
        if p.secondaryMode ~= "none" and p.secondaryMode ~= "ask" then
            if p.secondarySourceFilter == "CUSTOM" then
                p.secondaryMode = "Custom"
            elseif p.secondarySourceFilter and p.secondarySourceFilter ~= "ALL"
                and p.secondarySourceFilter ~= "ILLUSORYBIAS PVE RAID"
                and p.secondarySourceFilter ~= "ILLUSORYBIAS PVP" then
                p.secondaryMode = "Meta"
                p.secondaryMetaSource = p.secondarySourceFilter
            elseif p.secondaryPlaystyle == "PvP" or p.secondarySourceFilter == "ILLUSORYBIAS PVP" then
                p.secondaryMode = "PvP"
            elseif p.secondaryPlaystyle == "Raid" or p.secondaryPlaystyle == "Tank" then
                p.secondaryMode = "Raid"
            else
                p.secondaryMode = "PvE"
            end
        end
    else
        if p.primarySourceFilter == "CUSTOM" then
            p.specFocus = "Custom"
        elseif p.primarySourceFilter and p.primarySourceFilter ~= "ALL"
            and p.primarySourceFilter ~= "ILLUSORYBIAS PVE RAID"
            and p.primarySourceFilter ~= "ILLUSORYBIAS PVP" then
            p.specFocus = "Meta"
            p.metaSource = p.primarySourceFilter
        elseif p.primaryPlaystyle == "PvP" or p.primarySourceFilter == "ILLUSORYBIAS PVP" then
            p.specFocus = "PvP"
        elseif p.primaryPlaystyle == "Raid" or p.primaryPlaystyle == "Tank" then
            p.specFocus = "Raid"
        else
            p.specFocus = "PvE"
        end
    end
end

local function FitPBButtonText(btn, label, padX)
    if type(btn) ~= "table" or not btn.SetText then return end
    local txt = tostring(label or "")
    btn:SetText(txt)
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
    local bw = (btn.GetWidth and tonumber(btn:GetWidth())) or 120
    local maxW = math.max(30, bw - (padX * 2))
    local fontPath, _, fontFlags = fs:GetFont()
    fontPath = fontPath or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local fits = false
    for _, sz in ipairs({ 10, 9, 8 }) do
        pcall(fs.SetFont, fs, fontPath, sz, fontFlags)
        local tw = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
            or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
        if tw <= maxW then fits = true; break end
    end
    if not fits and string.len(txt) > 8 then
        local cut = txt
        while string.len(cut) > 8 do
            cut = string.sub(cut, 1, string.len(cut) - 2)
            btn:SetText(cut .. "...")
            local tw = (fs.GetUnboundedStringWidth and tonumber(fs:GetUnboundedStringWidth()))
                or (fs.GetStringWidth and tonumber(fs:GetStringWidth())) or 0
            if tw <= maxW then break end
        end
    end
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
    local p = PB:GetPlan()
    local g = tonumber(groupNum) or PB:GetActiveSpecGroupSafe()
    local focus, metaSrc, grpTag = PB:GetPlanForGroup(g)
    local ps, sf = PB:GetGroupFilterConfig(g)
    local core
    if focus == "Custom" or sf == "CUSTOM" then
        local cName, cSrc = PB:GetCustomSpecConfig(g)
        local psTag = (ps and ps ~= "All") and (" [" .. tostring(ps) .. "]") or ""
        core = (cSrc and cSrc ~= "" and cSrc ~= "Custom")
            and ("Custom" .. psTag .. ": " .. cName .. " (" .. cSrc .. ")")
            or ("Custom" .. psTag .. ": " .. cName)
    elseif sf and sf ~= "ALL" then
        core = tostring(ps or focus or "Leveling") .. " • " .. tostring(sf)
    elseif focus == "Meta" then
        core = tostring(ps or "Meta") .. " • " .. tostring(metaSrc or "Wowhead")
    else
        core = tostring(ps or focus or "Leveling") .. " (All Sources)"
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
    local ps = p.secondaryPlaystyle or "Raid"
    local sf = p.secondarySourceFilter or "ALL"
    if p.secondaryMode == "Custom" or sf == "CUSTOM" then
        local cName = PB:GetCustomSpecConfig(2)
        return "Custom [" .. tostring(ps) .. "] (" .. tostring(cName) .. ")"
    end
    if sf ~= "ALL" then
        return tostring(ps) .. " • " .. tostring(sf)
    end
    if p.secondaryMode == "Meta" then
        return tostring(ps) .. " • " .. tostring(p.secondaryMetaSource or "Wowhead")
    end
    return tostring(ps) .. " (All Sources)"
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
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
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
    --    (preserveIfMatching=true keeps any manually cycled filtered spec intact)
    SyncLegacyFocusFields(p, 1)
    if p.secondaryMode ~= "none" and p.secondaryMode ~= "ask" then
        SyncLegacyFocusFields(p, 2)
    end
    if NS.TalentAdvisor and NS.TalentAdvisor.ApplyPlanFocus then
        pcall(function() NS.TalentAdvisor:ApplyPlanFocus(p.specFocus, p.metaSource, 1, true) end)
        if p.secondaryMode == "PvE" or p.secondaryMode == "Raid" or p.secondaryMode == "PvP" or p.secondaryMode == "Meta" or p.secondaryMode == "Custom" then
            pcall(function() NS.TalentAdvisor:ApplyPlanFocus(p.secondaryMode, p.secondaryMetaSource, 2, true) end)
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

local function RefreshFilteredSpecGroupSection(sec, grp, p)
    local isSec = (grp == 2)
    local ps = isSec and (p.secondaryPlaystyle or "Raid") or (p.primaryPlaystyle or "Leveling")
    local sf = isSec and (p.secondarySourceFilter or "ALL") or (p.primarySourceFilter or "ALL")
    local showAll = isSec and (p.secondaryShowAll == true) or (p.primaryShowAll == true)
    local isCustom = (sf == "CUSTOM") or (isSec and p.secondaryMode == "Custom") or ((not isSec) and p.specFocus == "Custom")

    for _, item in ipairs(sec.psBtns or {}) do
        local sel = (ps == item.data.id)
        FitPBButtonText(item.btn, (sel and "|cff00ff00[X]|r " or "") .. item.data.label, 4)
    end

    if sec.srcBtns then
        for _, item in ipairs(sec.srcBtns) do
            local sel = (isCustom and item.data.id == "CUSTOM") or ((not isCustom) and (sf == item.data.id))
            FitPBButtonText(item.btn, (sel and "|cff00ff00[X]|r " or "") .. item.data.label, 4)
        end
    end

    if sec.showAllBtn then
        FitPBButtonText(sec.showAllBtn, showAll and "|cff00ff00Show All: ON|r" or "Show All: OFF", 4)
    end

    local ta = NS.TalentAdvisor
    if isCustom then
        if sec.specRow then sec.specRow:Hide() end
        if sec.filterStatus then sec.filterStatus:Hide() end
        if sec.customBox then
            sec.customBox:Show()
            local cName = isSec and (p.secondaryCustomSpecName or "") or (p.customSpecName or "")
            local cSrc = isSec and (p.secondaryCustomSourceName or "") or (p.customSourceName or "")
            local cUrl = isSec and (p.secondaryCustomSourceUrl or "") or (p.customSourceUrl or "")
            if not sec.customBox.ebName:HasFocus() then sec.customBox.ebName:SetText(cName) end
            if not sec.customBox.ebSrc:HasFocus() then sec.customBox.ebSrc:SetText(cSrc) end
            if not sec.customBox.ebUrl:HasFocus() then sec.customBox.ebUrl:SetText(cUrl) end
        end
    else
        if sec.customBox then sec.customBox:Hide() end
        if sec.specRow then sec.specRow:Show() end
        if sec.filterStatus then sec.filterStatus:Show() end
        local list, exactCnt, fb = {}, 0, nil
        if ta and type(ta.GetFilteredBuildsForGroup) == "function" then
            list, exactCnt, fb = ta:GetFilteredBuildsForGroup(grp, ps, sf, showAll)
        end
        local curBuild = (ta and ta.GetSelectedBuild) and ta:GetSelectedBuild(grp) or list[1]
        local curIdx = 1
        local inList = false
        for i, b in ipairs(list) do
            if type(curBuild) == "table" and b.id == curBuild.id then
                curIdx = i
                inList = true
                break
            end
        end
        if not inList and #list > 0 then
            curBuild = list[1]
            curIdx = 1
        end
        local bLabel = (type(curBuild) == "table" and curBuild.label) or "No Specs Found"
        local bSrc = (type(curBuild) == "table" and (curBuild.sourceTag or curBuild.sourceName)) or "WOWENGINE"
        if sec.specBtn then
            FitPBButtonText(sec.specBtn, string.format("[%d/%d • %s] %s", curIdx, math.max(1, #list), tostring(bSrc), tostring(bLabel)), 6)
        end
        if sec.filterStatus then
            local pdfShort = (type(curBuild) == "table" and curBuild.pdfFile and curBuild.pdfFile ~= "")
                and (string.match(curBuild.pdfFile, "([^/\\]+)$") or curBuild.pdfFile) or ""
            local pdfNote = (pdfShort ~= "") and ("  |cffaaaaaa[" .. pdfShort .. "]|r") or ""
            if fb and fb ~= "none" and not showAll then
                sec.filterStatus:SetText(string.format("|cffff99000 exact matches for %s + %s|r — showing %d safe fallback specs%s",
                    tostring(ps), tostring(sf), #list, pdfNote))
            else
                sec.filterStatus:SetText(string.format("|cff00ff00%d matching spec(s)|r for |cffffd100%s|r / |cff00aeff%s|r%s",
                    #list, tostring(ps), showAll and "ALL" or tostring(sf), pdfNote))
            end
        end
    end
end

local function ApplyFilterAndBindFirstMatch(grp, p)
    SyncLegacyFocusFields(p, grp)
    local ta = NS.TalentAdvisor
    if not ta then return end
    local isSec = (grp == 2)
    local sf = isSec and (p.secondarySourceFilter or "ALL") or (p.primarySourceFilter or "ALL")
    if sf == "CUSTOM" then
        if ta.SelectSpecificBuild and ta.BuildCustomSpecObject then
            ta:SelectSpecificBuild(ta:BuildCustomSpecObject(grp), grp, true)
        end
        return
    end
    if type(ta.GetFilteredBuildsForGroup) == "function" and type(ta.SelectSpecificBuild) == "function" then
        local ps = isSec and (p.secondaryPlaystyle or "Raid") or (p.primaryPlaystyle or "Leveling")
        local showAll = isSec and (p.secondaryShowAll == true) or (p.primaryShowAll == true)
        local list = ta:GetFilteredBuildsForGroup(grp, ps, sf, showAll)
        if type(list) == "table" and #list > 0 then
            ta:SelectSpecificBuild(list[1], grp, true)
        end
    end
end

function PB:Refresh()
    local f = PB.frame
    if not f then return end
    local p = PB:GetPlan()

    -- Step A: Primary Spec (Group 1)
    RefreshFilteredSpecGroupSection(f.primSec, 1, p)

    -- Step B: Secondary Spec (Group 2)
    local secActive = (p.secondaryMode ~= "none" and p.secondaryMode ~= "ask")
    for _, item in ipairs(f.secModeBtns or {}) do
        local isSel = (item.data.id == "Active" and secActive) or (p.secondaryMode == item.data.id)
        FitPBButtonText(item.btn, (isSel and "|cff00ff00[X]|r " or "") .. item.data.label, 4)
    end
    if secActive then
        f.secBody:Show()
        RefreshFilteredSpecGroupSection(f.secSec, 2, p)
    else
        f.secBody:Hide()
    end

    -- Step C: Bank Alt
    FitPBButtonText(f.bankYesBtn, (p.useBankAlt == true and "|cff00ff00[X]|r " or "|cffaaaaaa[ ]|r ") .. "Dedicated Bank Alt", 6)
    FitPBButtonText(f.bankNoBtn,  (p.useBankAlt == false and "|cff00ff00[X]|r " or "|cffaaaaaa[ ]|r ") .. "Direct Crafter-to-Crafter (No Bank Alt)", 6)

    local bankSummary = (p.useBankAlt == false)
        and "|cff00ff00Direct Crafter-to-Crafter|r"
        or  "|cffffd100Dedicated Bank Alt|r"
    f.summaryTxt:SetText(string.format(
        "|cffffd100Active Plan:|r Primary = |cff00ff00%s|r  |  Secondary = |cff00aeff%s|r  |  Mail = %s",
        PB:GetPlanDisplayLabel(1),
        PB:GetSecondaryDisplayLabel(),
        bankSummary
    ))
end

local function BuildFilteredGroupControls(parent, grp, topY, prefix, onRefresh)
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local sec = {}
    local isSec = (grp == 2)

    -- Row 1: Playstyle filter buttons (5 options across 580px: 111px each + 6px gap)
    sec.psBtns = {}
    for i, opt in ipairs(PB.PLAYSTYLE_OPTIONS) do
        local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetSize(111, 22)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 117, topY)
        b:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            if isSec then
                plan.secondaryPlaystyle = opt.id
                plan.secondaryShowAll = false
            else
                plan.primaryPlaystyle = opt.id
                plan.primaryShowAll = false
            end
            ApplyFilterAndBindFirstMatch(grp, plan)
            onRefresh()
        end)
        sec.psBtns[i] = { btn = b, data = opt }
    end

    -- Row 2 & 3: Source Filter buttons (9 options: 5 on row 1, 4 on row 2 + Show All toggle)
    sec.srcBtns = {}
    for i, opt in ipairs(PB.SOURCE_FILTER_OPTIONS) do
        local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        if i <= 5 then
            b:SetSize(111, 20)
            b:SetPoint("TOPLEFT", 16 + (i - 1) * 117, topY - 26)
        else
            b:SetSize(111, 20)
            b:SetPoint("TOPLEFT", 16 + (i - 6) * 117, topY - 49)
        end
        b:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            if isSec then
                plan.secondarySourceFilter = opt.id
                plan.secondaryShowAll = false
            else
                plan.primarySourceFilter = opt.id
                plan.primaryShowAll = false
            end
            ApplyFilterAndBindFirstMatch(grp, plan)
            onRefresh()
        end)
        sec.srcBtns[i] = { btn = b, data = opt }
    end

    local showAllBtn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    showAllBtn:SetSize(111, 20)
    showAllBtn:SetPoint("TOPLEFT", 16 + 4 * 117, topY - 49)
    showAllBtn:SetScript("OnClick", function()
        local plan = PB:GetPlan()
        if isSec then
            plan.secondaryShowAll = not (plan.secondaryShowAll == true)
        else
            plan.primaryShowAll = not (plan.primaryShowAll == true)
        end
        onRefresh()
    end)
    sec.showAllBtn = showAllBtn

    -- Row 4: Filtered Candidate Spec Selector (< [Spec X/N • SOURCE] Label >) + Filter Status Line
    local specRow = CreateFrame("Frame", nil, parent)
    specRow:SetPoint("TOPLEFT", 16, topY - 74)
    specRow:SetPoint("TOPRIGHT", -16, topY - 74)
    specRow:SetHeight(24)

    local spPrev = CreateFrame("Button", nil, specRow, "UIPanelButtonTemplate")
    spPrev:SetSize(24, 22)
    spPrev:SetPoint("LEFT", specRow, "LEFT", 0, 0)
    spPrev:SetText("<")
    spPrev:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(-1, grp)
        end
        onRefresh()
    end)

    local spNext = CreateFrame("Button", nil, specRow, "UIPanelButtonTemplate")
    spNext:SetSize(24, 22)
    spNext:SetPoint("RIGHT", specRow, "RIGHT", 0, 0)
    spNext:SetText(">")
    spNext:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(1, grp)
        end
        onRefresh()
    end)

    local spBtn = CreateFrame("Button", nil, specRow, "UIPanelButtonTemplate")
    spBtn:SetHeight(22)
    spBtn:SetPoint("LEFT", spPrev, "RIGHT", 4, 0)
    spBtn:SetPoint("RIGHT", spNext, "LEFT", -4, 0)
    spBtn:SetScript("OnClick", function()
        if NS.TalentAdvisor and NS.TalentAdvisor.CycleBuild then
            NS.TalentAdvisor:CycleBuild(1, grp)
        end
        onRefresh()
    end)
    sec.specRow = specRow
    sec.specBtn = spBtn

    -- Inline Custom Spec input panel (shown cleanly in place of specRow when Custom is active)
    sec.customBox = BuildCustomInputPanel(parent, prefix, topY - 74, function(cName, cSrc, cUrl, applyNow)
        local plan = PB:GetPlan()
        if isSec then
            plan.secondaryCustomSpecName = C.Trim(cName or "")
            plan.secondaryCustomSourceName = C.Trim(cSrc or "")
            plan.secondaryCustomSourceUrl = C.Trim(cUrl or "")
        else
            plan.customSpecName = C.Trim(cName or "")
            plan.customSourceName = C.Trim(cSrc or "")
            plan.customSourceUrl = C.Trim(cUrl or "")
        end
        if applyNow then
            ApplyFilterAndBindFirstMatch(grp, plan)
            onRefresh()
        end
    end)

    local filterStatus = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    filterStatus:SetPoint("TOPLEFT", 16, topY - 102)
    filterStatus:SetPoint("TOPRIGHT", -16, topY - 102)
    filterStatus:SetJustifyH("LEFT")
    if filterStatus.SetWordWrap then filterStatus:SetWordWrap(false) end
    if filterStatus.SetMaxLines then filterStatus:SetMaxLines(1) end
    sec.filterStatus = filterStatus

    return sec
end

function PB:Show()
    PB:GetPlan()
    if not PB.frame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEnginePlanBuilderFrame", UIParent, template)
        f:SetSize(612, 650)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 12)
        f:SetFrameStrata("HIGH")
        f:SetToplevel(true)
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

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Playstyle & Spec Plan Builder|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        subtitle:SetText("Choose Primary & Secondary Playstyle to filter Meta Website, Ms. Herman, IllusoryBias & Custom specs (|cffffd100/he plan|r).")

        -- STEP A: PRIMARY SPEC (GROUP 1)
        local stepALbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        stepALbl:SetPoint("TOPLEFT", 16, -54)
        stepALbl:SetText("|cffffd100Step A — Primary Spec (Group 1) Playstyle, Source Filter & Spec:|r")
        f.primSec = BuildFilteredGroupControls(f, 1, -74, "WOWEnginePrimCustom", function() PB:Refresh() end)

        -- STEP B: SECONDARY SPEC (GROUP 2 — DUAL SPEC)
        local stepBLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        stepBLbl:SetPoint("TOPLEFT", 16, -222)
        stepBLbl:SetText("|cffffd100Step B — Secondary Spec (Dual Spec / Group 2):|r")

        f.secModeBtns = {}
        local secWidths = { 216, 178, 174 }
        local secX = 16
        for i, opt in ipairs(PB.SECONDARY_OPTIONS) do
            local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            b:SetSize(secWidths[i], 22)
            b:SetPoint("TOPLEFT", secX, -242)
            secX = secX + secWidths[i] + 6
            b:SetScript("OnClick", function()
                local plan = PB:GetPlan()
                if opt.id == "Active" then
                    if plan.secondaryMode == "none" or plan.secondaryMode == "ask" then
                        plan.secondaryMode = "Raid"
                    end
                    plan.promptOnDualSpecUnlock = false
                    plan.secondaryConfigured = true
                    ApplyFilterAndBindFirstMatch(2, plan)
                else
                    plan.secondaryMode = opt.id
                    plan.promptOnDualSpecUnlock = (opt.id == "ask")
                    plan.secondaryConfigured = (opt.id ~= "ask")
                end
                PB:Refresh()
            end)
            f.secModeBtns[i] = { btn = b, data = opt }
        end

        local secBody = CreateFrame("Frame", nil, f)
        secBody:SetPoint("TOPLEFT", 0, -270)
        secBody:SetPoint("TOPRIGHT", 0, -270)
        secBody:SetHeight(148)
        f.secSec = BuildFilteredGroupControls(secBody, 2, 0, "WOWEngineSecCustom", function() PB:Refresh() end)
        f.secBody = secBody

        -- STEP C: BANK ALT CHOICE
        local stepCLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        stepCLbl:SetPoint("TOPLEFT", 16, -424)
        stepCLbl:SetText("|cffffd100Step C — Bank Alt Choice (Mail & Shipping Strategy):|r")

        local bankYesBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bankYesBtn:SetSize(286, 22)
        bankYesBtn:SetPoint("TOPLEFT", 16, -444)
        bankYesBtn:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            plan.useBankAlt = true
            PB:Refresh()
        end)
        f.bankYesBtn = bankYesBtn

        local bankNoBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        bankNoBtn:SetSize(286, 22)
        bankNoBtn:SetPoint("LEFT", bankYesBtn, "RIGHT", 8, 0)
        bankNoBtn:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            plan.useBankAlt = false
            PB:Refresh()
        end)
        f.bankNoBtn = bankNoBtn

        -- Live Plan Summary Box
        local summaryBox = CreateFrame("Frame", nil, f, template)
        summaryBox:SetPoint("TOPLEFT", 16, -476)
        summaryBox:SetPoint("TOPRIGHT", -16, -476)
        summaryBox:SetHeight(44)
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
        summaryTxt:SetPoint("BOTTOMRIGHT", -10, 6)
        summaryTxt:SetJustifyH("LEFT")
        if summaryTxt.SetWordWrap then summaryTxt:SetWordWrap(true) end
        f.summaryTxt = summaryTxt

        -- Footer Buttons (spaced cleanly inside 612px width)
        local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        saveBtn:SetSize(118, 26)
        saveBtn:SetPoint("BOTTOMLEFT", 16, 14)
        saveBtn:SetText("Save & Apply")
        saveBtn:SetScript("OnClick", function()
            local plan = PB:GetPlan()
            plan.completed = true
            PB:ApplyPlan()
            f:Hide()
        end)

        local treeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        treeBtn:SetSize(108, 26)
        treeBtn:SetPoint("LEFT", saveBtn, "RIGHT", 6, 0)
        treeBtn:SetText("View Full Tree")
        treeBtn:SetScript("OnClick", function()
            PB:ApplyPlan(true)
            if NS.TalentAdvisor and NS.TalentAdvisor.OpenFullTreePreview then
                pcall(function() NS.TalentAdvisor:OpenFullTreePreview() end)
            end
        end)

        local guideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        guideBtn:SetSize(92, 26)
        guideBtn:SetPoint("LEFT", treeBtn, "RIGHT", 6, 0)
        guideBtn:SetText("Spec Guide")
        guideBtn:SetScript("OnClick", function()
            PB:ApplyPlan(true)
            if NS.GuideReferenceUI and NS.GuideReferenceUI.Show then
                pcall(function() NS.GuideReferenceUI:Show() end)
            end
        end)

        local setupBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        setupBtn:SetSize(110, 26)
        setupBtn:SetPoint("LEFT", guideBtn, "RIGHT", 6, 0)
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
        closeFoot:SetSize(74, 26)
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

    local secActive = (p.secondaryMode ~= "none" and p.secondaryMode ~= "ask")
    for _, item in ipairs(sf.secModeBtns or {}) do
        local isSel = (item.data.id == "Active" and secActive) or (p.secondaryMode == item.data.id)
        FitPBButtonText(item.btn, (isSel and "|cff00ff00[X]|r " or "") .. item.data.label, 4)
    end
    if secActive then
        sf.secBody:Show()
        RefreshFilteredSpecGroupSection(sf.secSec, 2, p)
    else
        sf.secBody:Hide()
    end

    sf.statusTxt:SetText("|cffffd100Selected Secondary Spec:|r |cff00ff00" .. PB:GetSecondaryDisplayLabel() .. "|r")
end

function PB:ShowSecondaryWizard()
    PB:GetPlan()
    if not PB.secondaryFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local sf = CreateFrame("Frame", "WOWEngineSecondarySpecFrame", UIParent, template)
        sf:SetSize(612, 344)
        sf:SetPoint("CENTER", UIParent, "CENTER", 0, 35)
        sf:SetFrameStrata("HIGH")
        sf:SetToplevel(true)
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

        local closeBtn = CreateFrame("Button", nil, sf, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() sf:Hide() end)

        local title = sf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Secondary Spec Setup Wizard|r")

        local sub = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        sub:SetJustifyH("LEFT")
        sub:SetText("Dual Spec detected! Filter Secondary Spec (Group 2) by playstyle & source:")

        sf.secModeBtns = {}
        local secWidths = { 216, 178, 174 }
        local secX = 16
        for i, opt in ipairs(PB.SECONDARY_OPTIONS) do
            local b = CreateFrame("Button", nil, sf, "UIPanelButtonTemplate")
            b:SetSize(secWidths[i], 22)
            b:SetPoint("TOPLEFT", secX, -58)
            secX = secX + secWidths[i] + 6
            b:SetScript("OnClick", function()
                local plan = PB:GetPlan()
                if opt.id == "Active" then
                    if plan.secondaryMode == "none" or plan.secondaryMode == "ask" then
                        plan.secondaryMode = "Raid"
                    end
                    plan.promptOnDualSpecUnlock = false
                    plan.secondaryConfigured = true
                    ApplyFilterAndBindFirstMatch(2, plan)
                else
                    plan.secondaryMode = opt.id
                    plan.promptOnDualSpecUnlock = (opt.id == "ask")
                    plan.secondaryConfigured = (opt.id ~= "ask")
                end
                PB:RefreshSecondaryWizard()
            end)
            sf.secModeBtns[i] = { btn = b, data = opt }
        end

        local secBody = CreateFrame("Frame", nil, sf)
        secBody:SetPoint("TOPLEFT", 0, -88)
        secBody:SetPoint("TOPRIGHT", 0, -88)
        secBody:SetHeight(148)
        sf.secSec = BuildFilteredGroupControls(secBody, 2, 0, "WOWEngineWizSecCustom", function() PB:RefreshSecondaryWizard() end)
        sf.secBody = secBody

        local statusTxt = sf:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusTxt:SetPoint("TOPLEFT", 16, -246)
        statusTxt:SetPoint("TOPRIGHT", -16, -246)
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
