local addonName, NS = ...
local C = NS.Compat

-- Zero-conflict ForeverWaves standalone bridge guard
if (addonName == "WOWEngine" or addonName == "WOWEngine_Waves") and type(_G.WOWEngineModules) == "table" then
    local fwMod = _G.WOWEngineModules["ForeverWaves"]
    if type(fwMod) == "table" and fwMod.loaded and type(fwMod.api) == "table" and fwMod.api.WaveGantt then
        NS.WaveGantt = fwMod.api.WaveGantt
        NS.ForeverWaves = fwMod.api
        return
    end
end

-- ============================================================
-- WOWEngine: Wave Project Plan & Gantt Chart (/he gantt)
-- Built exclusively for World of Warcraft: Forever (1.60.1)
-- Strictly HIGH strata, SetToplevel(true), dual-theme parity!
-- ============================================================

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local string, table, math = string, table, math

NS.WaveGantt = NS.WaveGantt or {}
local WG = NS.WaveGantt

local FRAME_W = 920
local FRAME_H = 560
local LEFT_COL_W = 216
local CHART_X = 228
local CHART_W = 674
local ROW_H = 26
local HEADER_Y = -88
local SCROLL_TOP = -126
local SCROLL_BOTTOM = 44

local CLASS_HEX = {
    WARRIOR = "c79c6e", PALADIN = "f58cba", HUNTER = "abd473", ROGUE = "fff569",
    PRIEST  = "ffffff", SHAMAN  = "0070de", MAGE   = "69ccf0", WARLOCK = "9482c9",
    DRUID   = "ff7d0a",
}

local function FitGanttBtn(btn, txt)
    if not btn then return end
    btn:SetText(txt)
    local fs = btn.GetFontString and btn:GetFontString()
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
        fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
        fs:SetJustifyH("CENTER")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
    end
end

-- Determine visual bar RGB based on completion / active milestone / rested state
local function PickBarColor(pct, isActiveCell, isRestedReady, isGroupRow)
    if pct >= 100 then
        -- Emerald: 100% Completed
        return 0.14, 0.78, 0.36, isGroupRow and 0.96 or 0.92
    elseif isActiveCell then
        -- Gold: Active Current Target
        return 0.96, 0.76, 0.16, 0.95
    elseif pct > 0 or isRestedReady then
        -- Blue: Rested Ready / Partial Progress
        return 0.22, 0.58, 0.96, 0.90
    else
        -- Slate: Queued / Locked
        return 0.22, 0.28, 0.38, 0.65
    end
end

local function BuildCellTooltip(cellBtn)
    if not GameTooltip then return end
    local data = cellBtn and cellBtn.tipData
    if not data then return end
    GameTooltip:SetOwner(cellBtn, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()

    if data.kind == "group" then
        local g = data.group
        local wMeta = data.waveMeta
        GameTooltip:AddLine(string.format("%s  —  %s (%s)",
            tostring(g.name), tostring(wMeta.short), tostring(wMeta.label)), 1, 0.85, 0.25)
        GameTooltip:AddLine(string.format("Role: %s  |  Wave Roll-Up: %d%% (%d/%d Alts Ready)",
            tostring(g.role), tonumber(g.wavePct[wMeta.id]) or 0,
            tonumber(g.waveReady[wMeta.id]) or 0, #g.chars), 0.78, 0.86, 1.0)
        GameTooltip:AddLine(" ")

        local WP = NS.WavePlanner
        local wPhases = (WP and WP.PHASES_BY_WAVE and WP.PHASES_BY_WAVE[wMeta.id]) or {}
        for _, ph in ipairs(wPhases) do
            local pPct = tonumber(g.phasePct[ph.id]) or 0
            local col = (pPct >= 100) and "|cff33ff66[DONE]|r" or string.format("|cffffd100[%d%%]|r", pPct)
            GameTooltip:AddDoubleLine(ph.id .. " " .. ph.short, col, 0.92, 0.95, 1.0, 1, 1, 1)
        end

        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Group Roster Breakdown:", 1, 0.85, 0.25)
        for _, cEval in ipairs(g.chars) do
            local hex = CLASS_HEX[cEval.slot.class] or "ffffff"
            local cPct = tonumber(cEval.wavePct[wMeta.id]) or 0
            local rTag = (cEval.isCreated and ("Lv " .. tostring(cEval.level))) or "Uncreated"
            local statusStr = (cPct >= 100) and "|cff33ff66100%|r"
                or string.format("|cffffaa33%d%%|r", cPct)
            GameTooltip:AddDoubleLine(
                string.format("|cff%s%s|r (%s)", hex, tostring(cEval.name), rTag),
                statusStr, 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff88ccffClick to open this Group & Wave in the Wave Dashboard.|r", 0.55, 0.80, 1.0)
    elseif data.kind == "char_wave" then
        local cEval = data.cEval
        local wMeta = data.waveMeta
        local hex = CLASS_HEX[cEval.slot.class] or "ffffff"
        GameTooltip:AddLine(string.format("|cff%s%s|r  —  %s (%s)",
            hex, tostring(cEval.name), tostring(wMeta.short), tostring(wMeta.label)), 1, 1, 1)
        GameTooltip:AddLine(string.format("Target: %s %s (%s)  |  %s + %s%s",
            tostring(cEval.slot.race), tostring(cEval.slot.class), tostring(cEval.slot.primarySpec),
            tostring(cEval.slot.p1), tostring(cEval.slot.p2),
            (cEval.slot.subSpec and cEval.slot.subSpec ~= "") and (" [" .. tostring(cEval.slot.subSpec) .. "]") or ""),
            0.78, 0.86, 1.0)
        if cEval.isCreated then
            GameTooltip:AddLine(string.format("Live Status: Level %d  |  Rested: %d%%  |  Wave %d: %d%%",
                tonumber(cEval.level) or 1, tonumber(cEval.restedPct) or 0,
                tonumber(wMeta.id) or 1, tonumber(cEval.wavePct[wMeta.id]) or 0), 0.72, 0.95, 0.78)
        else
            GameTooltip:AddLine("Status: Not yet created on this realm/faction.", 1.0, 0.55, 0.35)
        end
        GameTooltip:AddLine(" ")

        local WP = NS.WavePlanner
        local wPhases = (WP and WP.PHASES_BY_WAVE and WP.PHASES_BY_WAVE[wMeta.id]) or {}
        for _, ph in ipairs(wPhases) do
            local pr = cEval.phaseResults and cEval.phaseResults[ph.id]
            if pr and pr.done then
                GameTooltip:AddLine(string.format("|cff33ff66[OK]|r %s %s — %s",
                    ph.id, ph.name, tostring(pr.status or "Done")), 0.4, 1.0, 0.5)
            else
                local missTxt = (pr and pr.missing and #pr.missing > 0) and table.concat(pr.missing, "; ") or "Pending"
                GameTooltip:AddLine(string.format("|cffff9933[%d%%]|r %s %s — %s",
                    tonumber(pr and pr.pct) or 0, ph.id, ph.name, missTxt), 1.0, 0.72, 0.32, true)
            end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff88ccffClick to jump directly to this Group & Wave in /he wave.|r", 0.55, 0.80, 1.0)
    elseif data.kind == "char_phase" then
        local cEval = data.cEval
        local ph = data.phase
        local pr = cEval.phaseResults and cEval.phaseResults[ph.id]
        local hex = CLASS_HEX[cEval.slot.class] or "ffffff"
        GameTooltip:AddLine(string.format("|cff%s%s|r  —  %s: %s",
            hex, tostring(cEval.name), tostring(ph.id), tostring(ph.name)), 1, 1, 1)
        GameTooltip:AddLine(string.format("Gate Target: %s  |  Status: %d%% (%s)",
            tostring(ph.short), tonumber(pr and pr.pct) or 0, tostring(pr and pr.status or "Pending")), 0.78, 0.86, 1.0)
        if pr and type(pr.completed) == "table" and #pr.completed > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Completed:", 0.25, 0.95, 0.45)
            for _, line in ipairs(pr.completed) do
                GameTooltip:AddLine("  + " .. tostring(line), 0.35, 1.0, 0.55, true)
            end
        end
        if pr and type(pr.missing) == "table" and #pr.missing > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Still Needed:", 1.0, 0.65, 0.25)
            for _, line in ipairs(pr.missing) do
                GameTooltip:AddLine("  - " .. tostring(line), 1.0, 0.78, 0.42, true)
            end
        end
        if ph.auto == "manual" then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cff88ccffClick to toggle manual completion for this phase.|r", 0.55, 0.80, 1.0)
        else
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cff88ccffClick to open in Wave Dashboard (/he wave).|r", 0.55, 0.80, 1.0)
        end
    end

    GameTooltip:Show()
end

local function CreateRowPoolEntry(parent, idx)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(FRAME_W - 36, ROW_H)

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints(row)
    row.bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    row.bg:SetVertexColor(0.04, 0.09, 0.18, 0.70)

    row.sep = row:CreateTexture(nil, "BORDER")
    row.sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    row.sep:SetHeight(1)
    row.sep:SetTexture("Interface\\Buttons\\WHITE8x8")
    row.sep:SetVertexColor(0.22, 0.36, 0.58, 0.35)

    -- Sticky left Y-Axis label button (click to expand/collapse group or focus char)
    row.leftBtn = CreateFrame("Button", nil, row)
    row.leftBtn:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -1)
    row.leftBtn:SetSize(LEFT_COL_W, ROW_H - 2)
    row.leftBtn:RegisterForClicks("LeftButtonUp")

    row.leftText = row.leftBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.leftText:SetPoint("LEFT", row.leftBtn, "LEFT", 6, 0)
    row.leftText:SetPoint("RIGHT", row.leftBtn, "RIGHT", -4, 0)
    row.leftText:SetJustifyH("LEFT")
    if row.leftText.SetWordWrap then row.leftText:SetWordWrap(false) end
    if row.leftText.SetMaxLines then row.leftText:SetMaxLines(1) end

    -- Pool of up to 6 interactive timeline segment buttons per row
    -- (5 Waves in All-Waves mode OR up to 6 Phases in Active-Wave-Only mode)
    row.cells = {}
    for cIdx = 1, 6 do
        local cell = CreateFrame("Button", nil, row)
        cell:RegisterForClicks("LeftButtonUp")

        cell.track = cell:CreateTexture(nil, "BACKGROUND")
        cell.track:SetAllPoints(cell)
        cell.track:SetTexture("Interface\\Buttons\\WHITE8x8")
        cell.track:SetVertexColor(0.06, 0.12, 0.22, 0.92)

        cell.fill = cell:CreateTexture(nil, "ARTWORK")
        cell.fill:SetPoint("TOPLEFT", cell, "TOPLEFT", 1, -1)
        cell.fill:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", 1, 1)
        cell.fill:SetTexture("Interface\\Buttons\\WHITE8x8")
        cell.fill:SetVertexColor(0.14, 0.78, 0.36, 0.92)

        cell.border = cell:CreateTexture(nil, "BORDER")
        cell.border:SetAllPoints(cell)
        cell.border:SetTexture("Interface\\Buttons\\WHITE8x8")
        cell.border:SetVertexColor(0.32, 0.52, 0.80, 0.30)

        -- Sub-phase tick dividers (up to 5 tiny internal ticks inside each Wave bar)
        cell.ticks = {}
        for t = 1, 5 do
            local tk = cell:CreateTexture(nil, "OVERLAY")
            tk:SetTexture("Interface\\Buttons\\WHITE8x8")
            tk:SetVertexColor(0.02, 0.05, 0.10, 0.55)
            tk:SetWidth(1)
            tk:Hide()
            cell.ticks[t] = tk
        end

        cell.label = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cell.label:SetPoint("CENTER", cell, "CENTER", 0, 0)
        cell.label:SetJustifyH("CENTER")
        if cell.label.SetWordWrap then cell.label:SetWordWrap(false) end
        if cell.label.SetMaxLines then cell.label:SetMaxLines(1) end

        cell:SetScript("OnEnter", function(self)
            if self.border then self.border:SetVertexColor(0.98, 0.82, 0.24, 0.85) end
            BuildCellTooltip(self)
        end)
        cell:SetScript("OnLeave", function(self)
            if self.border then self.border:SetVertexColor(0.32, 0.52, 0.80, 0.30) end
            if GameTooltip then GameTooltip:Hide() end
        end)
        cell:SetScript("OnClick", function(self)
            local d = self.tipData
            if not d then return end
            if d.kind == "char_phase" and d.phase and d.phase.auto == "manual" and d.cEval and d.cEval.isCreated then
                if NS.WavePlanner and NS.WavePlanner.ToggleManualPhaseCheck then
                    NS.WavePlanner:ToggleManualPhaseCheck(d.cEval.key, d.phase.id)
                    WG:Refresh()
                    if NS.WaveTracker then
                        if NS.WaveTracker.RefreshUI then NS.WaveTracker:RefreshUI() end
                        if NS.WaveTracker.RefreshQuestieDock then NS.WaveTracker:RefreshQuestieDock(false) end
                    end
                    return
                end
            end
            -- Jump directly to that Group & Wave inside /he wave Dashboard
            if NS.WaveTracker and NS.WaveTracker.ShowUI then
                if d.groupIndex then NS.WaveTracker.activeGroupFilter = d.groupIndex end
                if d.waveId then NS.WaveTracker.activeWaveFilter = d.waveId end
                NS.WaveTracker:ShowUI("groups")
            end
        end)

        cell:Hide()
        row.cells[cIdx] = cell
    end

    row:Hide()
    return row
end

function WG:EnsureFrame()
    if WG.frame then return WG.frame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "WOWEngineWaveGanttFrame", UIParent, template)
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 14)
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
        local exists = false
        for _, n in ipairs(UISpecialFrames) do
            if n == "WOWEngineWaveGanttFrame" then exists = true; break end
        end
        if not exists then table.insert(UISpecialFrames, "WOWEngineWaveGanttFrame") end
    end

    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(48)
    if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -10)
    title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    title:SetText("|cffffd100WOWEngine|r |cff88ccff— Wave Project Plan & Gantt Chart (WoW: Forever 1.60.1)|r")
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 16, -32)
    sub:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
    sub:SetJustifyH("LEFT")
    if sub.SetWordWrap then sub:SetWordWrap(false) end
    sub:SetText("|cffb0d0ffLoading live 5-Wave x 19-Phase progression timeline...|r")
    f.sub = sub

    -- Toolbar (y = -58)
    local expandBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    expandBtn:SetSize(96, 22)
    expandBtn:SetPoint("TOPLEFT", 14, -58)
    FitGanttBtn(expandBtn, "Expand All")
    expandBtn:SetScript("OnClick", function()
        local db = NS.WavePlanner and NS.WavePlanner:GetPlanDB()
        if db then
            db.ganttExpandState = db.ganttExpandState or {}
            for _, g in ipairs(db.groups or {}) do db.ganttExpandState[g.index] = true end
        end
        WG:Refresh()
    end)

    local collapseBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    collapseBtn:SetSize(102, 22)
    collapseBtn:SetPoint("LEFT", expandBtn, "RIGHT", 6, 0)
    FitGanttBtn(collapseBtn, "Collapse All")
    collapseBtn:SetScript("OnClick", function()
        local db = NS.WavePlanner and NS.WavePlanner:GetPlanDB()
        if db then
            db.ganttExpandState = db.ganttExpandState or {}
            for _, g in ipairs(db.groups or {}) do db.ganttExpandState[g.index] = false end
        end
        WG:Refresh()
    end)

    local activeWaveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    activeWaveBtn:SetSize(152, 22)
    activeWaveBtn:SetPoint("LEFT", collapseBtn, "RIGHT", 8, 0)
    FitGanttBtn(activeWaveBtn, "View: All 5 Waves")
    activeWaveBtn:SetScript("OnClick", function()
        local db = NS.WavePlanner and NS.WavePlanner:GetPlanDB()
        if db then
            db.ganttActiveWaveOnly = not (db.ganttActiveWaveOnly == true)
        end
        WG:Refresh()
    end)
    f.activeWaveBtn = activeWaveBtn

    local modeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    modeBtn:SetSize(156, 22)
    modeBtn:SetPoint("LEFT", activeWaveBtn, "RIGHT", 8, 0)
    FitGanttBtn(modeBtn, "Mode: Leapfrog")
    modeBtn:SetScript("OnClick", function()
        local db = NS.WavePlanner and NS.WavePlanner:GetPlanDB()
        if db and db.planConfig then
            db.planConfig.scheduleMode = (db.planConfig.scheduleMode == "vertical") and "leapfrog" or "vertical"
        end
        WG:Refresh()
        if NS.WaveTracker then
            if NS.WaveTracker.RefreshUI then NS.WaveTracker:RefreshUI() end
            if NS.WaveTracker.RefreshQuestieDock then NS.WaveTracker:RefreshQuestieDock(false) end
        end
    end)
    f.modeBtn = modeBtn

    local dashBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    dashBtn:SetSize(124, 22)
    dashBtn:SetPoint("TOPRIGHT", -14, -58)
    FitGanttBtn(dashBtn, "Wave Dashboard")
    dashBtn:SetScript("OnClick", function()
        if NS.WaveTracker and NS.WaveTracker.ShowUI then
            NS.WaveTracker:ShowUI("groups")
        end
    end)

    local wizBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    wizBtn:SetSize(108, 22)
    wizBtn:SetPoint("RIGHT", dashBtn, "LEFT", -6, 0)
    FitGanttBtn(wizBtn, "Plan Wizard")
    wizBtn:SetScript("OnClick", function()
        if NS.WavePlanner and NS.WavePlanner.OpenPlanWizard then
            NS.WavePlanner:OpenPlanWizard()
        end
    end)

    local guideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    guideBtn:SetSize(80, 22)
    guideBtn:SetPoint("RIGHT", wizBtn, "LEFT", -6, 0)
    FitGanttBtn(guideBtn, "|cfff5a623? Guide|r")
    guideBtn:SetScript("OnClick", function()
        WG:ShowGuide(1, true)
    end)

    -- Column Header Bar (y = -88, height 34)
    local colBar = CreateFrame("Frame", nil, f, template)
    colBar:SetPoint("TOPLEFT", 14, HEADER_Y)
    colBar:SetPoint("TOPRIGHT", -14, HEADER_Y)
    colBar:SetHeight(34)
    if colBar.SetBackdrop then
        pcall(function()
            colBar:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            colBar:SetBackdropColor(0.05, 0.13, 0.27, 0.96)
            colBar:SetBackdropBorderColor(0.45, 0.72, 0.98, 0.60)
        end)
    end
    f.colBar = colBar

    local leftHdr = colBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    leftHdr:SetPoint("LEFT", colBar, "LEFT", 8, 0)
    leftHdr:SetWidth(LEFT_COL_W - 10)
    leftHdr:SetJustifyH("LEFT")
    leftHdr:SetText("|cffffd100Groups & Squad Roster (Click to Expand)|r")

    -- Pooled column header labels (up to 6 columns)
    f.colHeaders = {}
    for cIdx = 1, 6 do
        local ch = CreateFrame("Frame", nil, colBar)
        ch.bg = ch:CreateTexture(nil, "BACKGROUND")
        ch.bg:SetAllPoints(ch)
        ch.bg:SetTexture("Interface\\Buttons\\WHITE8x8")
        ch.bg:SetVertexColor(0.08, 0.18, 0.34, 0.65)

        ch.top = ch:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ch.top:SetPoint("TOP", ch, "TOP", 0, -3)
        ch.top:SetPoint("LEFT", ch, "LEFT", 2, 0)
        ch.top:SetPoint("RIGHT", ch, "RIGHT", -2, 0)
        ch.top:SetJustifyH("CENTER")
        if ch.top.SetWordWrap then ch.top:SetWordWrap(false) end

        ch.bot = ch:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        ch.bot:SetPoint("BOTTOM", ch, "BOTTOM", 0, 3)
        ch.bot:SetPoint("LEFT", ch, "LEFT", 2, 0)
        ch.bot:SetPoint("RIGHT", ch, "RIGHT", -2, 0)
        ch.bot:SetJustifyH("CENTER")
        if ch.bot.SetWordWrap then ch.bot:SetWordWrap(false) end

        ch:Hide()
        f.colHeaders[cIdx] = ch
    end

    -- ScrollFrame for pooled Gantt rows
    local scroll = CreateFrame("ScrollFrame", "WOWEngineWaveGanttScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, SCROLL_TOP)
    scroll:SetPoint("BOTTOMRIGHT", -34, SCROLL_BOTTOM)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(FRAME_W - 48, 360)
    scroll:SetScrollChild(content)
    f.scroll = scroll
    f.content = content

    -- Vertical Active Milestone Marker Line overlay
    local activeLine = content:CreateTexture(nil, "OVERLAY")
    activeLine:SetTexture("Interface\\Buttons\\WHITE8x8")
    activeLine:SetVertexColor(1.0, 0.84, 0.20, 0.85)
    activeLine:SetWidth(2)
    activeLine:Hide()
    f.activeLine = activeLine

    f.rowPool = {}

    -- Footer Legend + Supply Chain Line
    local footBg = f:CreateTexture(nil, "ARTWORK")
    footBg:SetPoint("BOTTOMLEFT", 4, 4)
    footBg:SetPoint("BOTTOMRIGHT", -4, 4)
    footBg:SetHeight(36)
    if footBg.SetColorTexture then footBg:SetColorTexture(0.05, 0.12, 0.25, 0.94) end

    local legendFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    legendFS:SetPoint("BOTTOMLEFT", 14, 22)
    legendFS:SetPoint("BOTTOMRIGHT", -14, 22)
    legendFS:SetJustifyH("LEFT")
    if legendFS.SetWordWrap then legendFS:SetWordWrap(false) end
    legendFS:SetText("|cff33ff66[Emerald]|r 100% Done    |cffffd100[Gold]|r Active Target    |cff4499ff[Blue]|r Rested / In Progress    |cff778899[Slate]|r Queued    |cffffd100[Vertical Gold Line]|r Active Milestone")

    local chainFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    chainFS:SetPoint("BOTTOMLEFT", 14, 8)
    chainFS:SetPoint("BOTTOMRIGHT", -14, 8)
    chainFS:SetJustifyH("LEFT")
    if chainFS.SetWordWrap then chainFS:SetWordWrap(false) end
    chainFS:SetText("|cff88ccffSupply-Chain Flow:|r |cffffd100G1 Fuel|r (Bags/Mats/Ench) -> |cffffd100G2 Anvil|r (BS/Eng) -> |cffffd100G3 Loom|r (Tail/LW) -> |cffffd100G4 Foundry|r (Crafts/Alch) -> |cffffd100G5 Sanctum|r (Dual-Spec Flex)")

    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, {
            kind = "window",
            closeBtn = closeBtn,
            titleFS = title,
            headerBg = headerBg,
            subPanels = { colBar },
        })
    end

    f:Hide()
    WG.frame = f
    return f
end

function WG:Refresh()
    local f = WG.frame
    if not f or not f:IsShown() then return end
    local WP = NS.WavePlanner
    if not WP or type(WP.ComputePlanSnapshot) ~= "function" then return end

    local snap = WP:ComputePlanSnapshot()
    local target = WP:ResolveAutoHudTarget(snap)
    local db = snap.db
    local expandMap = (db and db.ganttExpandState) or {}
    local activeWaveOnly = (db and db.ganttActiveWaveOnly == true)
    local activeWaveId = (target and target.wave) or 1
    local activeGroupIdx = (target and target.group and target.group.index) or 1
    local activePhaseId = (target and target.phase and target.phase.id) or "P1.1"
    local mode = (snap.scheduleMode == "vertical") and "vertical" or "leapfrog"

    FitGanttBtn(f.activeWaveBtn, activeWaveOnly and ("View: W" .. tostring(activeWaveId) .. " Phases") or "View: All 5 Waves")
    FitGanttBtn(f.modeBtn, (mode == "vertical") and "Mode: Vertical Sprint" or "Mode: Leapfrog (Rested)")

    local totalChars = snap.totalChars or 0
    local readyCnt = (snap.rosterWaveReady and snap.rosterWaveReady[activeWaveId]) or 0
    local tgtGroupName = (target and target.group and target.group.name) or "G1"
    f.sub:SetText(string.format("|cffffd100Active Focus:|r %s — W%d %s  |  |cff88ccffRoster W%d Ready:|r %d/%d  |  |cffaaaaaaHover any bar for exact completed vs. missing checklist|r",
        tostring(tgtGroupName), tonumber(activeWaveId) or 1, tostring(activePhaseId),
        tonumber(activeWaveId) or 1, readyCnt, totalChars))

    -- Build column definitions (either 5 Macro Waves or Active Wave's atomic Phases)
    local cols = {}
    if activeWaveOnly then
        local wPhases = (WP.PHASES_BY_WAVE and WP.PHASES_BY_WAVE[activeWaveId]) or {}
        for _, ph in ipairs(wPhases) do
            table.insert(cols, {
                kind = "phase",
                phase = ph,
                waveId = activeWaveId,
                topText = "|cffffd100" .. tostring(ph.id) .. "|r",
                botText = tostring(ph.short),
                isActive = (ph.id == activePhaseId),
            })
        end
    else
        for wIdx = 1, 5 do
            local wm = WP.WAVES[wIdx]
            table.insert(cols, {
                kind = "wave",
                waveMeta = wm,
                waveId = wIdx,
                topText = string.format("|cffffd100%s|r (%s)", tostring(wm.short), tostring(wm.levelRange)),
                botText = string.format("%s (%d/%d)", tostring(wm.profCap),
                    tonumber(snap.rosterWaveReady[wIdx]) or 0, totalChars),
                isActive = (wIdx == activeWaveId),
            })
        end
    end

    local numCols = #cols
    if numCols < 1 then numCols = 1 end
    local usableW = (FRAME_W - 48) - LEFT_COL_W - 14
    local gap = 4
    local colW = math.floor((usableW - gap * (numCols - 1)) / numCols)

    -- Layout column headers & track active column X for the vertical milestone line
    local activeColCenterX = nil
    for cIdx = 1, 6 do
        local ch = f.colHeaders[cIdx]
        local col = cols[cIdx]
        if col then
            local xOff = LEFT_COL_W + 8 + (cIdx - 1) * (colW + gap)
            ch:ClearAllPoints()
            ch:SetPoint("TOPLEFT", f.colBar, "TOPLEFT", xOff, -2)
            ch:SetSize(colW, 30)
            ch.top:SetText(col.topText)
            ch.bot:SetText(col.botText)
            if col.isActive then
                ch.bg:SetVertexColor(0.28, 0.24, 0.06, 0.90)
                activeColCenterX = xOff + math.floor(colW / 2)
            else
                ch.bg:SetVertexColor(0.08, 0.18, 0.34, 0.65)
            end
            ch:Show()
        else
            ch:Hide()
        end
    end

    -- Build flat visible row list (Group headers + expanded character rows)
    local flatRows = {}
    for _, gObj in ipairs(snap.groups or {}) do
        local isExp = (expandMap[gObj.index] == true)
        table.insert(flatRows, { kind = "group", group = gObj, expanded = isExp })
        if isExp then
            for _, cEval in ipairs(gObj.chars or {}) do
                table.insert(flatRows, { kind = "char", group = gObj, cEval = cEval })
            end
        end
    end

    local contentH = math.max(360, (#flatRows * (ROW_H + 2)) + 16)
    f.content:SetSize(FRAME_W - 48, contentH)

    -- Render pooled rows
    for idx, rData in ipairs(flatRows) do
        local row = f.rowPool[idx]
        if not row then
            row = CreateRowPoolEntry(f.content, idx)
            f.rowPool[idx] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -4 - (idx - 1) * (ROW_H + 2))
        row:SetWidth(FRAME_W - 48)

        if rData.kind == "group" then
            local g = rData.group
            local arrow = rData.expanded and "v" or ">"
            local isFocusG = (g.index == activeGroupIdx)
            row.bg:SetVertexColor(isFocusG and 0.10 or 0.06, isFocusG and 0.19 or 0.13, isFocusG and 0.35 or 0.25, 0.94)
            row.leftText:SetText(string.format("%s |cffffd100%s|r |cff88ccff[%d%%]|r",
                arrow, tostring(g.name), tonumber(g.overallPct) or 0))
            row.leftBtn:SetScript("OnClick", function()
                if db then
                    db.ganttExpandState = db.ganttExpandState or {}
                    db.ganttExpandState[g.index] = not (db.ganttExpandState[g.index] == true)
                end
                WG:Refresh()
            end)

            for cIdx = 1, 6 do
                local cell = row.cells[cIdx]
                local col = cols[cIdx]
                if col then
                    local xOff = LEFT_COL_W + 8 + (cIdx - 1) * (colW + gap)
                    cell:ClearAllPoints()
                    cell:SetPoint("TOPLEFT", row, "TOPLEFT", xOff, -3)
                    cell:SetSize(colW, ROW_H - 6)

                    local pct = 0
                    local isAct = false
                    local labelTxt = "0%"
                    if col.kind == "wave" then
                        pct = tonumber(g.wavePct[col.waveId]) or 0
                        isAct = (g.index == activeGroupIdx and col.waveId == activeWaveId)
                        labelTxt = string.format("%d%% (%d/%d)", pct, tonumber(g.waveReady[col.waveId]) or 0, #g.chars)
                        cell.tipData = {
                            kind = "group",
                            group = g,
                            groupIndex = g.index,
                            waveId = col.waveId,
                            waveMeta = col.waveMeta,
                        }
                        -- Render internal phase ticks inside macro wave bar
                        local nPh = #(WP.PHASES_BY_WAVE[col.waveId] or {})
                        for t = 1, 5 do
                            local tk = cell.ticks[t]
                            if t < nPh then
                                local tx = math.floor((colW * t) / nPh)
                                tk:ClearAllPoints()
                                tk:SetPoint("TOPLEFT", cell, "TOPLEFT", tx, -1)
                                tk:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", tx, 1)
                                tk:Show()
                            else
                                tk:Hide()
                            end
                        end
                    else
                        pct = tonumber(g.phasePct[col.phase.id]) or 0
                        isAct = (g.index == activeGroupIdx and col.phase.id == activePhaseId)
                        labelTxt = string.format("%d%%", pct)
                        cell.tipData = {
                            kind = "group",
                            group = g,
                            groupIndex = g.index,
                            waveId = col.waveId,
                            waveMeta = WP.WAVES[col.waveId] or WP.WAVES[1],
                        }
                        for t = 1, 5 do cell.ticks[t]:Hide() end
                    end

                    local r, gr, b, a = PickBarColor(pct, isAct, false, true)
                    cell.fill:SetVertexColor(r, gr, b, a)
                    local fillW = math.max(2, math.floor(((colW - 2) * math.min(100, math.max(0, pct))) / 100))
                    cell.fill:SetWidth(pct > 0 and fillW or 0)
                    cell.fill:SetShown(pct > 0)
                    cell.label:SetText(labelTxt)
                    cell:Show()
                else
                    cell:Hide()
                end
            end
        else
            -- Expanded character row
            local cEval = rData.cEval
            local g = rData.group
            local hex = CLASS_HEX[cEval.slot.class] or "ffffff"
            local lvTxt = cEval.isCreated and ("Lv" .. tostring(cEval.level)) or "New"
            local shortName = tostring(cEval.name):gsub("^Illusorybias%s+", "")
            local liveTag = cEval.isLive and "|cff00ff00*|r" or ""
            row.bg:SetVertexColor(cEval.isLive and 0.08 or 0.03, cEval.isLive and 0.16 or 0.07, cEval.isLive and 0.28 or 0.14, 0.85)
            row.leftText:SetText(string.format("   %s|cff%s%s|r |cffaaaaaa(%s)|r", liveTag, hex, shortName, lvTxt))
            row.leftBtn:SetScript("OnClick", function()
                if NS.WaveTracker and NS.WaveTracker.ShowUI then
                    NS.WaveTracker.activeGroupFilter = g.index
                    NS.WaveTracker.activeWaveFilter = cEval.firstIncompleteWave or activeWaveId
                    NS.WaveTracker:ShowUI("groups")
                end
            end)

            local isRested = (tonumber(cEval.restedPct) or 0) >= 80
            for cIdx = 1, 6 do
                local cell = row.cells[cIdx]
                local col = cols[cIdx]
                if col then
                    local xOff = LEFT_COL_W + 8 + (cIdx - 1) * (colW + gap)
                    cell:ClearAllPoints()
                    cell:SetPoint("TOPLEFT", row, "TOPLEFT", xOff, -4)
                    cell:SetSize(colW, ROW_H - 8)

                    local pct = 0
                    local isAct = false
                    local labelTxt = "0%"
                    if col.kind == "wave" then
                        pct = tonumber(cEval.wavePct[col.waveId]) or 0
                        isAct = (g.index == activeGroupIdx and col.waveId == activeWaveId and pct < 100)
                        labelTxt = (pct >= 100) and "DONE" or (tostring(pct) .. "%")
                        cell.tipData = {
                            kind = "char_wave",
                            cEval = cEval,
                            groupIndex = g.index,
                            waveId = col.waveId,
                            waveMeta = col.waveMeta,
                        }
                        local nPh = #(WP.PHASES_BY_WAVE[col.waveId] or {})
                        for t = 1, 5 do
                            local tk = cell.ticks[t]
                            if t < nPh then
                                local tx = math.floor((colW * t) / nPh)
                                tk:ClearAllPoints()
                                tk:SetPoint("TOPLEFT", cell, "TOPLEFT", tx, -1)
                                tk:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", tx, 1)
                                tk:Show()
                            else
                                tk:Hide()
                            end
                        end
                    else
                        local pr = cEval.phaseResults and cEval.phaseResults[col.phase.id]
                        pct = tonumber(pr and pr.pct) or 0
                        isAct = (g.index == activeGroupIdx and col.phase.id == activePhaseId and not (pr and pr.done))
                        labelTxt = (pr and pr.done) and "OK" or (tostring(pct) .. "%")
                        cell.tipData = {
                            kind = "char_phase",
                            cEval = cEval,
                            groupIndex = g.index,
                            waveId = col.waveId,
                            phase = col.phase,
                        }
                        for t = 1, 5 do cell.ticks[t]:Hide() end
                    end

                    local r, gr, b, a = PickBarColor(pct, isAct, isRested and pct < 100, false)
                    cell.fill:SetVertexColor(r, gr, b, a)
                    local fillW = math.max(2, math.floor(((colW - 2) * math.min(100, math.max(0, pct))) / 100))
                    cell.fill:SetWidth(pct > 0 and fillW or 0)
                    cell.fill:SetShown(pct > 0)
                    cell.label:SetText(labelTxt)
                    cell:Show()
                else
                    cell:Hide()
                end
            end
        end

        row:Show()
    end

    -- Hide unused pooled rows
    for idx = #flatRows + 1, #f.rowPool do
        f.rowPool[idx]:Hide()
    end

    -- Position vertical Active Milestone Line across all visible rows
    if activeColCenterX and #flatRows > 0 then
        f.activeLine:ClearAllPoints()
        f.activeLine:SetPoint("TOPLEFT", f.content, "TOPLEFT", activeColCenterX, -2)
        f.activeLine:SetHeight((#flatRows * (ROW_H + 2)) + 4)
        f.activeLine:Show()
    else
        f.activeLine:Hide()
    end
end

function WG:Open()
    local f = WG:EnsureFrame()
    f:Show()
    if f.Raise then pcall(function() f:Raise() end) end
    WG:Refresh()
end

function WG:Toggle()
    local f = WG:EnsureFrame()
    if f:IsShown() then
        f:Hide()
    else
        WG:Open()
    end
end

-- ============================================================================
-- FU-107: Simple 4-Step Interactive ForeverWaves Walkthrough (HIGH Strata)
-- ============================================================================

local GUIDE_STEPS = {
    {
        title = "Pick Your Roster Goal (3-Step Plan Wizard)",
        heading = "|cfff5a6231. Pick Your Roster Goal in 10 Seconds|r",
        body = "ForeverWaves plans your multi-alt WoW: Forever roster automatically:\n\n"
            .. "|cff00aeff- 5 Built-In Presets:|r Start with IllusoryBias 18 Full Completionist, Fast 4-Char Fuel Core, 8-Char Profession Core, 9-Char All Classes, or Custom.\n"
            .. "|cff4cff88- 4 Simple Toggles:|r Check All 9 Classes, All 4 Faction Races, Every Spec (No Respec), or Every Profession & all 7 Crafting Sub-Specs.\n\n"
            .. "Open the wizard anytime with |cfff5a623/waveplan|r or the |cff00aeffPlan Wizard|r button.",
    },
    {
        title = "Groups x Waves x Phases Dashboard",
        heading = "|cff4cff882. Groups of 4 Across 5 Waves & 19 Phases|r",
        body = "Your alts are organized into supply-chain Groups of 4 (G1 Fuel -> G5 Sanctum):\n\n"
            .. "|cff00aeff- Auto-Detected Progress:|r Character levels, rested XP, professions, sub-specs, and Mage Comprehension update live as you play.\n"
            .. "|cfff5a623- Click Any Phase Pill:|r Toggle manual overrides on any milestone, or click a Group header to fold/expand cleanly.\n\n"
            .. "Toggle the Dashboard anytime with |cfff5a623/waves|r or |cfff5a623/fw|r.",
    },
    {
        title = "Native In-Game Gantt Chart & Leapfrog Mode",
        heading = "|cff00aeff3. Visual Gantt Timeline & Rested Rotation|r",
        body = "Open |cfff5a623/gantt|r to view your whole roster timeline at a glance:\n\n"
            .. "|cff4cff88- Color-Coded Bars:|r Emerald = Done, Gold = Current Active Target, Blue = Rested Ready / In Progress, Slate = Queued.\n"
            .. "|cfff5a623- Leapfrog vs Vertical:|r Switch between horizontal rested-XP rotation across groups or vertical sprint pushing in 1 click.\n\n"
            .. "Hover any bar for missing requirements or click a bar to jump straight to that Group!",
    },
    {
        title = "Auto-Targeting HUD & Quick Commands",
        heading = "|cfff5a6234. Auto-Targeting HUD & Ready to Level!|r",
        body = "Your compact Questie-docked HUD always highlights the lowest incomplete |cff00aeffGroup -> Wave -> Phase|r (click |cff4cff88Auto|r / |cfff5a623Pin|r to lock your current alt's group).\n\n"
            .. "|cfff5a623Core Slash Commands:|r\n"
            .. "|cff00aeff/waves|r or |cff00aeff/fw|r (Dashboard)  |  |cff00aeff/gantt|r (Gantt Chart)\n"
            .. "|cff00aeff/waveplan|r (Plan Wizard)  |  |cff00aeff/fw hud|r  |  |cff00aeff/fw theme|r  |  |cff00aeff/fw guide|r",
    },
}

local function GetGuideSeenDB()
    if NS.WavePlanner and type(NS.WavePlanner.GetPlanDB) == "function" then
        return NS.WavePlanner:GetPlanDB()
    end
    if type(NS.EnsureDB) == "function" then
        return NS:EnsureDB()
    end
    return nil
end

local function CloseWavesGuide(f, saveCheck)
    if not f then return end
    if saveCheck and f.cbDontShow and f.cbDontShow:GetChecked() == true then
        local db = GetGuideSeenDB()
        if type(db) == "table" then db.waveGuideSeen = true end
    end
    f:Hide()
end

function WG:EnsureGuideFrame()
    if WG.guideFrame then return WG.guideFrame end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local f = CreateFrame("Frame", "ForeverWavesGuideFrame", UIParent, template)
    f:SetSize(520, 368)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 22)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)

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
        local exists = false
        for _, n in ipairs(UISpecialFrames) do
            if n == "ForeverWavesGuideFrame" then exists = true; break end
        end
        if not exists then table.insert(UISpecialFrames, "ForeverWavesGuideFrame") end
    end

    local headerBg = f:CreateTexture(nil, "ARTWORK")
    headerBg:SetPoint("TOPLEFT", 4, -4)
    headerBg:SetPoint("TOPRIGHT", -4, -4)
    headerBg:SetHeight(44)
    if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -10)
    title:SetWidth(452)
    title:SetJustifyH("LEFT")
    title:SetText("|cfff5a623ForeverWaves|r |cff88ccffQuick-Start Guide|r")

    local stepSub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepSub:SetPoint("TOPLEFT", 14, -30)
    stepSub:SetWidth(452)
    stepSub:SetJustifyH("LEFT")
    f.stepSub = stepSub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() CloseWavesGuide(f, true) end)

    -- 4 Progress Pips across 14..506 (4 x 116px, 10px gaps)
    f.pips = {}
    for i = 1, 4 do
        local pip = f:CreateTexture(nil, "ARTWORK")
        pip:SetSize(116, 6)
        pip:SetPoint("TOPLEFT", 14 + (i - 1) * 126, -54)
        if pip.SetColorTexture then pip:SetColorTexture(0.18, 0.32, 0.48, 0.65) end
        f.pips[i] = pip
    end

    -- Content Panel (492 x 220 at y = -68..-288)
    local panel = CreateFrame("Frame", nil, f, template)
    panel:SetPoint("TOPLEFT", 14, -68)
    panel:SetPoint("BOTTOMRIGHT", -14, 80)
    if panel.SetBackdrop then
        pcall(function()
            panel:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 10,
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            panel:SetBackdropColor(0.06, 0.14, 0.26, 0.88)
            panel:SetBackdropBorderColor(0.18, 0.44, 0.68, 0.90)
        end)
    end
    f.panel = panel

    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 14, -12)
    heading:SetWidth(464)
    heading:SetJustifyH("LEFT")
    f.heading = heading

    local body = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 14, -40)
    body:SetWidth(464)
    body:SetHeight(136)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    f.body = body

    -- Step 4 Quick Action Buttons (y = -184, h = 24 inside 220px panel!)
    local btnWiz = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnWiz:SetSize(156, 24)
    btnWiz:SetPoint("TOPLEFT", 14, -184)
    FitGanttBtn(btnWiz, "|cff4cff88Open Plan Wizard|r")
    btnWiz:SetScript("OnClick", function()
        CloseWavesGuide(f, true)
        if NS.WavePlanner and NS.WavePlanner.OpenPlanWizard then
            NS.WavePlanner:OpenPlanWizard()
        end
    end)
    f.btnWiz = btnWiz

    local btnGantt = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnGantt:SetSize(156, 24)
    btnGantt:SetPoint("TOPLEFT", 180, -184)
    FitGanttBtn(btnGantt, "|cff00aeffOpen Gantt Chart|r")
    btnGantt:SetScript("OnClick", function()
        CloseWavesGuide(f, true)
        WG:Open()
    end)
    f.btnGantt = btnGantt

    -- Footer Row A: Don't show automatically + Step Counter
    local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 12, -296)
    local cbTxt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbTxt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    cbTxt:SetText("Don't show automatically again")
    cb:SetScript("OnClick", function(selfCb)
        local db = GetGuideSeenDB()
        if type(db) == "table" then db.waveGuideSeen = (selfCb:GetChecked() == true) end
    end)
    f.cbDontShow = cb

    local counter = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    counter:SetPoint("TOPRIGHT", -16, -301)
    counter:SetWidth(96)
    counter:SetJustifyH("RIGHT")
    f.counter = counter

    -- Footer Row B: Skip | < Back | Next > / Finish
    local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    skipBtn:SetSize(80, 24)
    skipBtn:SetPoint("TOPLEFT", 14, -330)
    FitGanttBtn(skipBtn, "Skip")
    skipBtn:SetScript("OnClick", function() CloseWavesGuide(f, true) end)

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(92, 24)
    backBtn:SetPoint("TOPLEFT", 308, -330)
    FitGanttBtn(backBtn, "< Back")
    backBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur > 1 then
            f._step = cur - 1
            WG:RefreshGuideStep()
        end
    end)
    f.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(96, 24)
    nextBtn:SetPoint("TOPLEFT", 410, -330)
    FitGanttBtn(nextBtn, "Next >")
    nextBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur < #GUIDE_STEPS then
            f._step = cur + 1
            WG:RefreshGuideStep()
        else
            CloseWavesGuide(f, true)
        end
    end)
    f.nextBtn = nextBtn

    if NS.Theme and NS.Theme.RegisterFrame then
        NS.Theme:RegisterFrame(f, { kind = "window", closeBtn = closeBtn, titleFS = title, headerBg = headerBg })
    end

    f._step = 1
    f:Hide()
    WG.guideFrame = f
    return f
end

function WG:RefreshGuideStep()
    local f = WG.guideFrame
    if not f then return end
    local step = math.max(1, math.min(#GUIDE_STEPS, tonumber(f._step) or 1))
    f._step = step
    local info = GUIDE_STEPS[step]
    f.stepSub:SetText(string.format("Step %d of %d -- %s", step, #GUIDE_STEPS, tostring(info.title)))
    f.counter:SetText(string.format("|cfff5a623Step %d of %d|r", step, #GUIDE_STEPS))
    f.heading:SetText(info.heading)
    f.body:SetText(info.body)
    for i = 1, #GUIDE_STEPS do
        if f.pips[i] and f.pips[i].SetColorTexture then
            if i <= step then
                f.pips[i]:SetColorTexture(0.96, 0.65, 0.14, 0.95)
            else
                f.pips[i]:SetColorTexture(0.18, 0.32, 0.48, 0.55)
            end
        end
    end
    f.btnWiz:SetShown(step == #GUIDE_STEPS)
    f.btnGantt:SetShown(step == #GUIDE_STEPS)
    f.backBtn:SetEnabled(step > 1)
    FitGanttBtn(f.nextBtn, (step < #GUIDE_STEPS) and "Next >" or "Finish")
end

function WG:ShowGuide(stepNum, isManual)
    if (not isManual) and InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local f = WG:EnsureGuideFrame()
    f._step = math.max(1, math.min(#GUIDE_STEPS, tonumber(stepNum) or 1))
    f.cbDontShow:SetChecked(true)
    WG:RefreshGuideStep()
    f:Show()
    if f.Raise then pcall(function() f:Raise() end) end
end

function WG:MaybeShowFirstOpenGuide()
    if NS.attachedToWOWEngine or addonName == "WOWEngine" or addonName == "WOWEngine_Waves" then return end
    if WG._guideAutoShownThisSession then return end
    local db = GetGuideSeenDB()
    if type(db) == "table" and db.waveGuideSeen == true then return end
    WG._guideAutoShownThisSession = true
    WG:ShowGuide(1, false)
end

if type(NS) == "table" and not NS.ShowGuide then
    function NS:ShowGuide(stepNum)
        WG:ShowGuide(stepNum or 1, true)
    end
end

if NS and NS.RegisterModule then
    NS:RegisterModule("WaveGantt", WG)
end
