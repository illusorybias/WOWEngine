local addonName, NS = ...
-- ============================================================================
-- ForeverBarkerStatsUI.lua — Lazy-Init Top-100 Crafter Stats & Pure-Lua Graphs
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Pooled 20-Row Leaderboards + 12-Bar Horizontal Graphs | 0 Alloc Refresh
-- Strictly HIGH strata | SetToplevel(true) | 0.00 ms Idle CPU | MIT License
-- ============================================================================

local FB = (type(NS) == "table" and NS.ForeverBarker) or _G.ForeverBarker
if type(FB) ~= "table" or FB._statsUILoaded then
    return
end
FB._statsUILoaded = true

local pairs, ipairs, type, tostring, tonumber = pairs, ipairs, type, tostring, tonumber
local str_format = string.format
local math_max, math_min, math_floor = math.max, math.min, math.floor
local tbl_sort, tbl_insert = table.sort, table.insert

local ICON_PATH = "Interface\\AddOns\\" .. (addonName or "ForeverBarker") .. "\\Media\\ForeverBarker-Icon"
local POOL_ROWS = 20
local POOL_BARS = 12
local BAR_MAX_W = 360

local CLASS_HEX = {
    MAGE = "3fc7eb", WARRIOR = "c69b6d", PALADIN = "f48cba", HUNTER = "aad372",
    ROGUE = "fff468", PRIEST = "ffffff", SHAMAN = "0070dd", WARLOCK = "8788ee", DRUID = "ff7c0a",
}

local entryPool = {}
local sortedScratch = {}
local scratchCount = 0

local function AcquireEntry(idx)
    local e = entryPool[idx]
    if not e then e = {}; entryPool[idx] = e end
    return e
end

local function ResetScratch()
    for i = scratchCount, 1, -1 do sortedScratch[i] = nil end
    scratchCount = 0
end

local function SortDesc(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return tostring(a.name or "") < tostring(b.name or "")
end

local function Bayes(s, k)
    local ss, kk = tonumber(s) or 0, tonumber(k) or 0
    if kk <= 0 then return 0 end
    return ((ss + 11.4) / (kk + 3)) * 1000 + math_min(kk, 500) * 0.1
end

local function CreateThemedFrame(frameType, name, parent)
    local tmpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    return CreateFrame(frameType, name, parent, tmpl)
end

FB.statsState = {
    tab = "overview",    -- "overview" | "crafters" | "lockpickers" | "customers" | "rated" | "gold" | "graphs"
    goldSub = "earners", -- "earners" | "spenders"
    graphSub = "prof",   -- "prof" | "city" | "recipe"
    scrollOffset = 0,
}

local function PopulateTable(tab, goldSub)
    ResetScratch()
    local lb = FB:GetDB().leaderboards
    if tab == "crafters" then
        for name, r in pairs(lb.topCrafters) do
            if type(r) == "table" then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name; e.score = tonumber(r.n) or 0; e.classFile = r.c or "MAGE"
                e.starSum = tonumber(r.s) or 0; e.starCount = tonumber(r.k) or 0; e.gold = 0
                sortedScratch[scratchCount] = e
            end
        end
    elseif tab == "lockpickers" then
        for name, r in pairs(lb.topLockpickers) do
            if type(r) == "table" and (tonumber(r.n) or 0) > 0 then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name
                e.score = tonumber(r.n) or 0
                e.lpSkill = tonumber(r.lp) or 0
                e.gold = tonumber(r.g) or 0
                e.classFile = r.c or "ROGUE"
                e.starSum = 0; e.starCount = 0
                sortedScratch[scratchCount] = e
            end
        end
    elseif tab == "customers" then
        for name, r in pairs(lb.topCustomers) do
            if type(r) == "table" then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name; e.score = tonumber(r.n) or 0; e.classFile = r.c or "WARRIOR"
                e.starSum = tonumber(r.s) or 0; e.starCount = tonumber(r.k) or 0; e.gold = 0
                sortedScratch[scratchCount] = e
            end
        end
    elseif tab == "rated" then
        for name, r in pairs(lb.topRatedCrafters) do
            if type(r) == "table" and (tonumber(r.k) or 0) > 0 then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name; e.score = Bayes(r.s, r.k); e.classFile = r.c or "MAGE"
                e.starSum = tonumber(r.s) or 0; e.starCount = tonumber(r.k) or 0; e.gold = 0
                sortedScratch[scratchCount] = e
            end
        end
    elseif tab == "gold" then
        local src = (goldSub == "spenders") and lb.topSpenders or lb.topEarners
        for name, r in pairs(src) do
            if type(r) == "table" and (tonumber(r.g) or 0) > 0 then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name; e.score = tonumber(r.g) or 0; e.gold = tonumber(r.g) or 0
                e.rides = tonumber(r.n) or 0; e.classFile = r.c or "MAGE"
                sortedScratch[scratchCount] = e
            end
        end
    end
    if scratchCount > 1 then tbl_sort(sortedScratch, SortDesc) end
end

local function PopulateGraphs(graphSub)
    ResetScratch()
    local agg = FB:GetDB().aggregates
    local src = (graphSub == "city") and agg.byCity or ((graphSub == "recipe") and agg.byRecipe or agg.byProf)
    local total = 0
    for k, v in pairs(src) do
        local num = tonumber(v) or 0
        if num > 0 then
            total = total + num
            scratchCount = scratchCount + 1
            local e = AcquireEntry(scratchCount)
            if graphSub == "prof" and FB.Data and FB.Data.GetProfessionByKey then
                local pd = FB.Data:GetProfessionByKey(k)
                e.name = pd and pd.name or tostring(k)
                e.rawKey = k
            else
                e.name = tostring(k)
                e.rawKey = k
            end
            e.score = num
            sortedScratch[scratchCount] = e
        end
    end
    if scratchCount > 1 then tbl_sort(sortedScratch, SortDesc) end
    return total
end

function FB:RefreshStatsUI()
    local f = self.statsFrame
    if not f or not f:IsShown() then return end
    self:ApplyThemeBackdrop(f, "window", f.closeBtn)
    self:ApplyThemeBackdrop(f.contentPanel, "panel")
    if self.SkinChildControlsForTheme then
        self:SkinChildControlsForTheme(f, f.closeBtn)
    end

    local st = self.statsState
    local db = self:GetDB()
    local p = db.personal
    f.ovGroup:Hide(); f.tblGroup:Hide(); f.gGroup:Hide()
    f.sub1:Hide(); f.sub2:Hide(); f.sub3:Hide()

    if st.tab == "overview" then
        f.ovGroup:Show()
        local crRate = self:FormatRating(p.starSumCrafter, p.starCountCrafter)
        local cuRate = self:FormatRating(p.starSumCustomer, p.starCountCustomer)
        f.ovCards[1].val:SetText("|cff00aeff" .. tostring(p.craftsCompleted or 0) .. "|r")
        f.ovCards[2].val:SetText("|cff4cff88" .. tostring(p.ordersPlaced or 0) .. "|r")
        f.ovCards[3].val:SetText(self:FormatCopper(p.goldEarnedCopper or 0))
        f.ovCards[4].val:SetText(self:FormatCopper(p.goldSpentCopper or 0))
        f.ovCards[5].val:SetText(crRate)
        f.ovCards[6].val:SetText(cuRate)
        local _, bookCnt, lpSkill = self:GetMyProfMaskAndBookCount()
        f.ovSummary:SetText(str_format(
            "Lockpicking: |cfffff468%d boxes picked|r | Tips: %s | Skill: |cfffff468%d/300|r\nScanned Recipes: |cfff5a623%d|r  |  Storage Engine: |cff4cff88Bounded Top-100 (<= 55 KB hard cap, zero raw logs)|r",
            math_floor(tonumber(p.boxesPicked) or 0),
            self:FormatCopper(p.lockpickGoldCopper or 0),
            math_floor(tonumber(lpSkill) or 0),
            bookCnt
        ))
        return
    end

    if st.tab == "graphs" then
        f.gGroup:Show()
        f.sub1:SetText("By Profession"); f.sub2:SetText("By City"); f.sub3:SetText("Most Requested")
        f.sub1:Show(); f.sub2:Show(); f.sub3:Show()
        local totalVal = PopulateGraphs(st.graphSub)
        local maxVal = (scratchCount > 0 and sortedScratch[1].score) or 1
        for i = 1, POOL_BARS do
            local bar = f.graphBars[i]
            local e = (i <= scratchCount) and sortedScratch[i] or nil
            if e then
                local pct = totalVal > 0 and ((e.score / totalVal) * 100) or 0
                bar.label:SetText(str_format("%d. %s", i, tostring(e.name)))
                bar.fill:SetWidth(math_max(6, math_floor((e.score / maxVal) * BAR_MAX_W)))
                if st.graphSub == "prof" then
                    if e.rawKey == "LOCKPICKING" then
                        bar.fill:SetColorTexture(1.00, 0.96, 0.41, 0.92)
                    else
                        bar.fill:SetColorTexture(0.75, 0.52, 0.99, 0.90)
                    end
                elseif st.graphSub == "city" then
                    bar.fill:SetColorTexture(0.00, 0.68, 1.00, 0.90)
                else
                    bar.fill:SetColorTexture(0.96, 0.65, 0.14, 0.90)
                end
                bar.val:SetText(str_format("%d (%.0f%%)", e.score, pct))
                bar:Show()
            else
                bar:Hide()
            end
        end
        if scratchCount == 0 then f.graphEmpty:Show() else f.graphEmpty:Hide() end
        return
    end

    f.tblGroup:Show()
    if st.tab == "gold" then
        f.sub1:SetText("Top Earners"); f.sub2:SetText("Top Spenders")
        f.sub1:Show(); f.sub2:Show()
    end
    PopulateTable(st.tab, st.goldSub)

    local maxOff = math_max(0, scratchCount - POOL_ROWS)
    if st.scrollOffset > maxOff then st.scrollOffset = maxOff end
    if st.scrollOffset < 0 then st.scrollOffset = 0 end
    local off = st.scrollOffset

    if st.tab == "gold" then
        f.col3Hdr:SetText("|cfff5a623Orders|r")
        f.col4Hdr:SetText("|cfff5a623Verified Gold|r")
    elseif st.tab == "lockpickers" then
        f.col3Hdr:SetText("|cfff5a623Boxes Picked & Skill|r")
        f.col4Hdr:SetText("|cfff5a623Lockpick Tips|r")
    else
        f.col3Hdr:SetText("|cfff5a623Crafts|r")
        f.col4Hdr:SetText("|cfff5a623Rating|r")
    end

    for i = 1, POOL_ROWS do
        local row = f.tblRows[i]
        local idx = off + i
        local e = (idx <= scratchCount) and sortedScratch[idx] or nil
        if e then
            row.rank:SetText("|cfff5a623#" .. tostring(idx) .. "|r")
            row.name:SetText("|cff" .. (CLASS_HEX[e.classFile] or "ffffff") .. tostring(e.name) .. "|r")
            if st.tab == "gold" then
                row.col3:SetText(tostring(e.rides or 0) .. " crafts")
                row.col4:SetText(self:FormatCopper(e.gold or 0))
            elseif st.tab == "lockpickers" then
                local skTxt = (e.lpSkill and e.lpSkill > 0) and str_format(" |cff8aa2bc(Lock %d)|r", e.lpSkill) or ""
                row.col3:SetText("|cfffff468" .. tostring(e.score) .. " boxes|r" .. skTxt)
                row.col4:SetText(self:FormatCopper(e.gold or 0))
            elseif st.tab == "rated" then
                row.col3:SetText(tostring(e.starCount or 0) .. " reviews")
                row.col4:SetText(self:FormatRating(e.starSum, e.starCount))
            else
                row.col3:SetText(tostring(e.score))
                row.col4:SetText(self:FormatRating(e.starSum, e.starCount))
            end
            row:Show()
        else
            row:Hide()
        end
    end
    if scratchCount == 0 then f.tblEmpty:Show() else f.tblEmpty:Hide() end
    f.tblPager:SetText(str_format("Showing %d-%d of %d (Top-100 cap)", scratchCount > 0 and (off + 1) or 0, math_min(scratchCount, off + POOL_ROWS), scratchCount))
    f.tblPrev:SetEnabled(off > 0)
    f.tblNext:SetEnabled(off < maxOff)
end

function FB:EnsureStatsFrame()
    if self.statsFrame then return self.statsFrame end
    local f = CreateThemedFrame("Frame", "ForeverBarkerStatsFrame", UIParent)
    f:SetSize(672, 480)
    f:SetPoint("CENTER", UIParent, "CENTER", 30, -10)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverBarkerStatsFrame") end

    local ic = f:CreateTexture(nil, "ARTWORK")
    ic:SetSize(24, 24); ic:SetPoint("TOPLEFT", 12, -10); ic:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", ic, "RIGHT", 8, 0)
    title:SetText("|cff00aeffForeverBarker|r |cfff5a623Top-100 Crafters & Pure-Lua Graphs|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26); closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    local tabs = {
        { id = "overview",    lbl = "Overview",    w = 76 },
        { id = "crafters",    lbl = "Crafters",    w = 78 },
        { id = "lockpickers", lbl = "Lockpickers", w = 96 },
        { id = "customers",   lbl = "Customers",   w = 88 },
        { id = "rated",       lbl = "Top Rated",   w = 84 },
        { id = "gold",        lbl = "Gold",        w = 72 },
        { id = "graphs",      lbl = "Bar Graphs",  w = 90 },
    }
    local tx = 14
    for _, t in ipairs(tabs) do
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(t.w, 22); b:SetPoint("TOPLEFT", tx, -42); b:SetText(t.lbl)
        b:SetScript("OnClick", function() FB.statsState.tab = t.id; FB.statsState.scrollOffset = 0; FB:RefreshStatsUI() end)
        tx = tx + t.w + 4
    end

    f.sub1 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.sub1:SetSize(134, 20); f.sub1:SetPoint("TOPLEFT", 14, -70)
    f.sub1:SetScript("OnClick", function()
        if FB.statsState.tab == "gold" then FB.statsState.goldSub = "earners"
        elseif FB.statsState.tab == "graphs" then FB.statsState.graphSub = "prof" end
        FB.statsState.scrollOffset = 0; FB:RefreshStatsUI()
    end)

    f.sub2 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.sub2:SetSize(134, 20); f.sub2:SetPoint("LEFT", f.sub1, "RIGHT", 8, 0)
    f.sub2:SetScript("OnClick", function()
        if FB.statsState.tab == "gold" then FB.statsState.goldSub = "spenders"
        elseif FB.statsState.tab == "graphs" then FB.statsState.graphSub = "city" end
        FB.statsState.scrollOffset = 0; FB:RefreshStatsUI()
    end)

    f.sub3 = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.sub3:SetSize(134, 20); f.sub3:SetPoint("LEFT", f.sub2, "RIGHT", 8, 0)
    f.sub3:SetScript("OnClick", function() FB.statsState.graphSub = "recipe"; FB:RefreshStatsUI() end)

    local content = CreateThemedFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", 12, -96); content:SetPoint("BOTTOMRIGHT", -12, 12)
    f.contentPanel = content

    local ovGroup = CreateFrame("Frame", nil, content); ovGroup:SetAllPoints(content); f.ovGroup = ovGroup
    local meta = { "Crafts Completed", "Orders Placed", "Gold Earned", "Gold Spent", "Your Crafter Rating", "Your Buyer Rating" }
    f.ovCards = {}
    for i = 1, 6 do
        local col = (i - 1) % 3; local row = math_floor((i - 1) / 3)
        local card = CreateThemedFrame("Frame", nil, ovGroup)
        card:SetSize(196, 86); card:SetPoint("TOPLEFT", 18 + col * 208, -22 - row * 102)
        self:ApplyThemeBackdrop(card, "panel")
        local l = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        l:SetPoint("TOP", 0, -14); l:SetText("|cfff5a623" .. meta[i] .. "|r")
        card.val = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        card.val:SetPoint("CENTER", 0, -8)
        f.ovCards[i] = card
    end
    f.ovSummary = ovGroup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.ovSummary:SetPoint("BOTTOMLEFT", 18, 28); f.ovSummary:SetPoint("BOTTOMRIGHT", -18, 28); f.ovSummary:SetJustifyH("CENTER")

    local tblGroup = CreateFrame("Frame", nil, content); tblGroup:SetAllPoints(content); f.tblGroup = tblGroup
    local function mkH(x, t)
        local fs = tblGroup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", x, -10); fs:SetText("|cfff5a623" .. t .. "|r"); return fs
    end
    mkH(12, "Rank"); mkH(72, "Player"); f.col3Hdr = mkH(310, "Crafts"); f.col4Hdr = mkH(480, "Rating")

    f.tblRows = {}
    for i = 1, POOL_ROWS do
        local r = CreateFrame("Frame", nil, tblGroup)
        r:SetSize(624, 15); r:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 15)
        local bg = r:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(r); bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.015)
        r.rank = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.rank:SetPoint("LEFT", 4, 0); r.rank:SetWidth(52); r.rank:SetJustifyH("LEFT")
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.name:SetPoint("LEFT", 62, 0); r.name:SetWidth(230); r.name:SetJustifyH("LEFT")
        r.col3 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.col3:SetPoint("LEFT", 300, 0); r.col3:SetWidth(160); r.col3:SetJustifyH("LEFT")
        r.col4 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.col4:SetPoint("LEFT", 470, 0); r.col4:SetWidth(148); r.col4:SetJustifyH("LEFT")
        r:Hide(); f.tblRows[i] = r
    end
    f.tblEmpty = tblGroup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.tblEmpty:SetPoint("CENTER", 0, 0); f.tblEmpty:SetText("No completed ForeverBarker crafts recorded in this category yet.")
    tblGroup:EnableMouseWheel(true)
    tblGroup:SetScript("OnMouseWheel", function(_, d) FB.statsState.scrollOffset = FB.statsState.scrollOffset - (d * 3); FB:RefreshStatsUI() end)
    f.tblPager = tblGroup:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.tblPager:SetPoint("BOTTOMLEFT", 12, 8)
    f.tblNext = CreateFrame("Button", nil, tblGroup, "UIPanelButtonTemplate"); f.tblNext:SetSize(64, 20); f.tblNext:SetPoint("BOTTOMRIGHT", -10, 5); f.tblNext:SetText("Next >")
    f.tblNext:SetScript("OnClick", function() FB.statsState.scrollOffset = FB.statsState.scrollOffset + POOL_ROWS; FB:RefreshStatsUI() end)
    f.tblPrev = CreateFrame("Button", nil, tblGroup, "UIPanelButtonTemplate"); f.tblPrev:SetSize(64, 20); f.tblPrev:SetPoint("RIGHT", f.tblNext, "LEFT", -6, 0); f.tblPrev:SetText("< Prev")
    f.tblPrev:SetScript("OnClick", function() FB.statsState.scrollOffset = FB.statsState.scrollOffset - POOL_ROWS; FB:RefreshStatsUI() end)

    local gGroup = CreateFrame("Frame", nil, content); gGroup:SetAllPoints(content); f.gGroup = gGroup
    f.graphBars = {}
    for i = 1, POOL_BARS do
        local b = CreateFrame("Frame", nil, gGroup); b:SetSize(624, 24); b:SetPoint("TOPLEFT", 12, -16 - (i - 1) * 28)
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.label:SetPoint("LEFT", 0, 0); b.label:SetWidth(166); b.label:SetJustifyH("LEFT")
        local tr = b:CreateTexture(nil, "BACKGROUND"); tr:SetPoint("LEFT", 172, 0); tr:SetSize(BAR_MAX_W, 16); tr:SetColorTexture(1, 1, 1, 0.08)
        b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetPoint("LEFT", tr, "LEFT", 0, 0); b.fill:SetSize(10, 16)
        b.val = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); b.val:SetPoint("LEFT", tr, "RIGHT", 10, 0); b.val:SetWidth(76); b.val:SetJustifyH("LEFT")
        b:Hide(); f.graphBars[i] = b
    end
    f.graphEmpty = gGroup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.graphEmpty:SetPoint("CENTER", 0, 0); f.graphEmpty:SetText("No graph data recorded yet -- complete crafts via ForeverBarker to light up the charts!")

    f:Hide()
    self.statsFrame = f
    return f
end

function FB:ToggleStatsUI()
    local f = self:EnsureStatsFrame()
    if f:IsShown() then f:Hide(); return end
    f:Show()
    if f.Raise then f:Raise() end
    self:RefreshStatsUI()
end

FB:RegisterUIListener("ForeverBarkerStatsUI", function(kind)
    if kind == "STATS_UPDATED" or kind == "THEME_UPDATED" or kind == "RATING_SUBMITTED" or kind == "RATING_RECEIVED" then
        FB:RefreshStatsUI()
    end
end)
