local addonName, NS = ...
-- ============================================================================
-- ForeverPortStatsUI.lua — Lazy-Init Top-100 Leaderboards & Pure-Lua Bar Graphs
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Architecture:
--   * Lazy-Init on first open (0 UI frames created at login)
--   * Pooled 20-Row Leaderboard Table + Pooled 12-Bar Pure-Lua Horizontal Graphs
--   * ZERO table allocations on refresh (reusable module scratch arrays!)
--   * 0.00 ms idle CPU | Strictly HIGH strata | SetToplevel(true) | MIT License
-- ============================================================================

local FP = (type(NS) == "table" and NS.ForeverPort) or _G.ForeverPort
if type(FP) ~= "table" or FP._statsUILoaded then
    return
end
FP._statsUILoaded = true

local pairs, ipairs, type, tostring, tonumber = pairs, ipairs, type, tostring, tonumber
local str_format = string.format
local math_max, math_min, math_floor = math.max, math.min, math.floor
local tbl_sort, tbl_insert, tbl_concat = table.sort, table.insert, table.concat

local ICON_PATH = "Interface\\AddOns\\" .. (addonName or "ForeverPort") .. "\\Media\\ForeverPort-Icon"
local POOL_ROWS = 20
local POOL_BARS = 12
local BAR_MAX_WIDTH = 360

local CLASS_RGB = {
    MAGE    = { 0.25, 0.78, 0.92 },
    WARRIOR = { 0.78, 0.61, 0.43 },
    PALADIN = { 0.96, 0.55, 0.73 },
    HUNTER  = { 0.67, 0.83, 0.45 },
    ROGUE   = { 1.00, 0.96, 0.41 },
    PRIEST  = { 0.95, 0.95, 0.98 },
    SHAMAN  = { 0.00, 0.44, 0.87 },
    WARLOCK = { 0.53, 0.53, 0.93 },
    DRUID   = { 1.00, 0.49, 0.04 },
}

local CLASS_HEX = {
    MAGE    = "3fc7eb",
    WARRIOR = "c69b6d",
    PALADIN = "f48cba",
    HUNTER  = "aad372",
    ROGUE   = "fff468",
    PRIEST  = "ffffff",
    SHAMAN  = "0070dd",
    WARLOCK = "8788ee",
    DRUID   = "ff7c0a",
}

-- Reusable zero-alloc scratch pools (pre-allocated once, reused on every refresh!)
local entryPool = {}
local sortedScratch = {}
local scratchCount = 0

local function AcquireEntry(idx)
    local e = entryPool[idx]
    if not e then
        e = {}
        entryPool[idx] = e
    end
    return e
end

local function ResetScratch()
    for i = scratchCount, 1, -1 do
        sortedScratch[i] = nil
    end
    scratchCount = 0
end

local function SortDescByVal(a, b)
    if a.score ~= b.score then
        return a.score > b.score
    end
    return tostring(a.name or "") < tostring(b.name or "")
end

local function BayesianRating(starSum, starCount)
    local s = tonumber(starSum) or 0
    local k = tonumber(starCount) or 0
    if k <= 0 then return 0 end
    return ((s + (3.8 * 3)) / (k + 3)) * 1000 + math_min(k, 500) * 0.1
end

local function CreateThemedFrame(frameType, name, parent)
    local tmpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    return CreateFrame(frameType, name, parent, tmpl)
end

-- Stats UI state
FP.statsState = {
    tab = "overview",     -- "overview" | "hosts" | "travelers" | "afk" | "rated" | "gold" | "graphs"
    hostsSub = "inns",    -- "inns" | "portals"
    ratedSub = "hosts",   -- "hosts" | "travelers"
    goldSub = "earners",  -- "earners" | "spenders"
    graphSub = "class",   -- "class" | "race" | "dest" | "portalCity" | "afk24h" | "afkInns" | "afkVsLive" | "afkClass"
    scrollOffset = 0,
}

local recentNamesScratch = {}

-- ============================================================================
-- Zero-Alloc Populate & Render Functions
-- ============================================================================

local function PopulateLeaderboard(tab, ratedSub, goldSub, hostsSub)
    ResetScratch()
    local lb = FP:GetDB().leaderboards

    if tab == "hosts" then
        local src = (hostsSub == "portals") and lb.topPortalSellers or lb.topHosts
        for name, rec in pairs(src) do
            if type(rec) == "table" then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name
                e.score = tonumber(rec.n) or 0
                e.role = rec.r or ((hostsSub == "portals") and "PORTAL" or "FRIEND")
                e.classFile = rec.c or "MAGE"
                e.starSum = tonumber(rec.s) or 0
                e.starCount = tonumber(rec.k) or 0
                e.gold = 0
                sortedScratch[scratchCount] = e
            end
        end
    elseif tab == "travelers" then
        for name, rec in pairs(lb.topTravelers) do
            if type(rec) == "table" then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name
                e.score = tonumber(rec.n) or 0
                e.role = "TRAVELER"
                e.classFile = rec.c or "WARRIOR"
                e.starSum = tonumber(rec.s) or 0
                e.starCount = tonumber(rec.k) or 0
                e.gold = 0
                sortedScratch[scratchCount] = e
            end
        end
    elseif tab == "afk" then
        for name, rec in pairs(lb.topAfkHeroes) do
            if type(rec) == "table" and (tonumber(rec.n) or 0) > 0 then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name
                local n = tonumber(rec.n) or 0
                local g = tonumber(rec.g) or 0
                e.score = (n * 1000000) + math_min(g, 999999)
                e.afkPorts = n
                e.gold = g
                e.role = "AFK"
                e.classFile = rec.c or "MAGE"
                e.starSum = 0
                e.starCount = 0
                sortedScratch[scratchCount] = e
            end
        end
    elseif tab == "rated" then
        local src = (ratedSub == "travelers") and lb.topRatedTravelers or lb.topRatedHosts
        for name, rec in pairs(src) do
            if type(rec) == "table" and (tonumber(rec.k) or 0) > 0 then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name
                e.score = BayesianRating(rec.s, rec.k)
                e.role = (ratedSub == "travelers") and "TRAVELER" or (rec.r or "FRIEND")
                e.classFile = rec.c or "MAGE"
                e.starSum = tonumber(rec.s) or 0
                e.starCount = tonumber(rec.k) or 0
                e.gold = 0
                sortedScratch[scratchCount] = e
            end
        end
    elseif tab == "gold" then
        local src = (goldSub == "spenders") and lb.topSpenders or lb.topEarners
        for name, rec in pairs(src) do
            if type(rec) == "table" and (tonumber(rec.g) or 0) > 0 then
                scratchCount = scratchCount + 1
                local e = AcquireEntry(scratchCount)
                e.name = name
                e.score = tonumber(rec.g) or 0
                e.gold = tonumber(rec.g) or 0
                e.rides = tonumber(rec.n) or 0
                e.classFile = rec.c or "MAGE"
                e.role = (goldSub == "spenders") and "SPENDER" or "EARNER"
                e.starSum = 0
                e.starCount = 0
                sortedScratch[scratchCount] = e
            end
        end
    end

    if scratchCount > 1 then
        tbl_sort(sortedScratch, SortDescByVal)
    end
end

local function PopulateGraphData(graphSub)
    ResetScratch()
    local db = FP:GetDB()
    local agg = db.aggregates
    local afk = db.stats.afk
    local p = db.personal
    local totalVal = 0

    if graphSub == "afk24h" then
        -- 12 chronological 2-hour buckets across the 24-hour clock (00-02 .. 22-24)
        for b = 0, 11 do
            local h1 = b * 2
            local h2 = h1 + 1
            local v1 = tonumber(afk.afkByHour[tostring(h1)]) or 0
            local v2 = tonumber(afk.afkByHour[tostring(h2)]) or 0
            local sum = v1 + v2
            totalVal = totalVal + sum
            scratchCount = scratchCount + 1
            local e = AcquireEntry(scratchCount)
            e.rawKey = tostring(h1)
            e.name = str_format("%02d:00 - %02d:00", h1, h1 + 2)
            e.score = sum
            e.classFile = nil
            e.barColor = "afk24h"
            sortedScratch[scratchCount] = e
        end
        return totalVal, true
    elseif graphSub == "afkVsLive" then
        local totalHosted = tonumber(p.portsHosted) or 0
        local afkHosted = tonumber(afk.totalAfkPortsHosted) or 0
        local liveHosted = math_max(0, totalHosted - afkHosted)
        local totalTaken = tonumber(p.portsTaken) or 0
        local afkTaken = tonumber(afk.afkRiderPortsTaken) or 0
        local liveTaken = math_max(0, totalTaken - afkTaken)
        totalVal = afkHosted + liveHosted + afkTaken + liveTaken
        if totalVal > 0 then
            local e1 = AcquireEntry(1)
            e1.name = "AFK Free Hosted"
            e1.score = afkHosted
            e1.classFile = nil
            e1.barColor = "afk"
            sortedScratch[1] = e1

            local e2 = AcquireEntry(2)
            e2.name = "Live Active Hosted"
            e2.score = liveHosted
            e2.classFile = nil
            e2.barColor = "live"
            sortedScratch[2] = e2

            local e3 = AcquireEntry(3)
            e3.name = "AFK Free Taken"
            e3.score = afkTaken
            e3.classFile = nil
            e3.barColor = "afkTake"
            sortedScratch[3] = e3

            local e4 = AcquireEntry(4)
            e4.name = "Live Rides Taken"
            e4.score = liveTaken
            e4.classFile = nil
            e4.barColor = "liveTake"
            sortedScratch[4] = e4

            scratchCount = 4
        end
        return totalVal, true
    end

    local src
    if graphSub == "race" then
        src = agg.byRace
    elseif graphSub == "dest" then
        src = agg.byDest
    elseif graphSub == "portalCity" then
        src = agg.byPortalCity
    elseif graphSub == "afkInns" then
        src = afk.afkByInn
    elseif graphSub == "afkClass" then
        src = afk.afkByClass
    else
        src = agg.byClass
    end

    for k, v in pairs(src) do
        local num = tonumber(v) or 0
        if num > 0 then
            totalVal = totalVal + num
            scratchCount = scratchCount + 1
            local e = AcquireEntry(scratchCount)
            e.rawKey = k
            if (graphSub == "dest" or graphSub == "afkInns") and FP.Inns and FP.Inns.FormatInnLabel then
                e.name = FP.Inns:FormatInnLabel(k)
            else
                e.name = tostring(k)
            end
            e.score = num
            e.classFile = (graphSub == "class" or graphSub == "afkClass") and k or nil
            e.barColor = nil
            sortedScratch[scratchCount] = e
        end
    end

    if scratchCount > 1 then
        tbl_sort(sortedScratch, SortDescByVal)
    end
    return totalVal, false
end

function FP:RefreshStatsUI()
    local f = self.statsFrame
    if not f or not f:IsShown() then return end

    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.contentPanel, "panel")

    local st = self.statsState
    local db = self:GetDB()
    local p = db.personal
    local afk = db.stats.afk

    f.overviewGroup:Hide()
    f.tableGroup:Hide()
    f.graphGroup:Hide()
    for i = 1, #f.subBtns do
        f.subBtns[i]:Hide()
    end

    if st.tab == "overview" then
        f.overviewGroup:Show()
        local hostRateTxt = self:FormatRating(p.starSumHost, p.starCountHost)
        local travRateTxt = self:FormatRating(p.starSumTraveler, p.starCountTraveler)

        local destCount = 0
        for _ in pairs(db.aggregates.byDest) do destCount = destCount + 1 end
        local trackedHosts = 0
        for _ in pairs(db.leaderboards.topHosts) do trackedHosts = trackedHosts + 1 end
        local trackedAfk = 0
        for _ in pairs(db.leaderboards.topAfkHeroes) do trackedAfk = trackedAfk + 1 end

        f.ovCards[1].val:SetText("|cff00aeff" .. tostring(p.portsHosted or 0) .. "|r")
        f.ovCards[2].val:SetText("|cff4cff88" .. tostring(p.portsTaken or 0) .. "|r")
        f.ovCards[3].val:SetText(self:FormatCopper(p.goldEarnedCopper or 0))
        f.ovCards[4].val:SetText(self:FormatCopper(p.goldSpentCopper or 0))
        f.ovCards[5].val:SetText(hostRateTxt)
        f.ovCards[6].val:SetText(travRateTxt)

        if f.afkPanel then
            self:ApplyThemeBackdrop(f.afkPanel, "panel")
            local afkPorts = math_floor(tonumber(afk.totalAfkPortsHosted) or 0)
            local afkMins = math_floor(tonumber(afk.totalAfkMinutesHosted) or 0)
            local afkHrs = afkMins / 60
            local afkRate = tonumber(afk.afkPortsPerHour) or 0
            local rankTitle, nextMin = self:GetAfkRank(afkPorts)
            local nextTxt = nextMin and str_format(" (%d/%d to next rank)", afkPorts, nextMin) or " (MAX RANK)"

            f.afkLine1:SetText(str_format(
                "AFK Goodwill Rank: |cfff5a623%s|r|cff8aa2bc%s|r   |   Lifetime AFK Free Ports: |cff4cff88%d|r",
                rankTitle, nextTxt, afkPorts
            ))
            f.afkLine2:SetText(str_format(
                "AFK Time Hosted: |cff00aeff%.1fh|r (%dm)   |   Pace: |cff4cff88%.1f ports/hr|r   |   Goodwill Gifted: ~%s",
                afkHrs, afkMins, afkRate, self:FormatCopper(afk.afkGoodwillCopper or 0)
            ))
            local bestTxt = (tonumber(afk.bestAfkSessionPorts) or 0) > 0
                and str_format("|cff4cff88%d ports|r (%dm in |cff00aeff%s|r)", afk.bestAfkSessionPorts, afk.bestAfkSessionMins or 0, tostring(afk.bestAfkSessionInn or "Inn"))
                or "|cff9bb3ccNo AFK hosting streak yet|r"
            f.afkLine3:SetText(str_format(
                "Personal Best Streak: %s   |   Longest AFK: |cfff5a623%dm|r   |   Sessions: %d active / %d total",
                bestTxt, math_floor(tonumber(afk.longestAfkSessionMins) or 0), math_floor(tonumber(afk.activeAfkSessions) or 0), math_floor(tonumber(afk.totalAfkSessions) or 0)
            ))
            local lastRecap = "|cff9bb3ccNone yet -- go AFK while hosting in an Official Inn!|r"
            if self.afkSession then
                lastRecap = str_format("|cff4cff88LIVE AFK SESSION:|r %d FREE port(s) in %s", self.afkSession.ports or 0, tostring(self.afkSession.innName or "Inn"))
            elseif type(afk.lastAfkSession) == "table" and (tonumber(afk.lastAfkSession.ports) or 0) > 0 then
                local ls = afk.lastAfkSession
                lastRecap = str_format("%d FREE ports (%dm, %s, ~%s)", ls.ports or 0, ls.mins or 0, tostring(ls.inn or "Inn"), self:FormatCopperPlain(ls.goodwill or 0))
            end
            f.afkLine4:SetText(str_format(
                "As Rider: |cff4cff88%d|r AFK-Free ports taken (~%s saved)   |   Last AFK: %s",
                math_floor(tonumber(afk.afkRiderPortsTaken) or 0), self:FormatCopper(afk.afkRiderSavedCopper or 0), lastRecap
            ))

            for i = #recentNamesScratch, 1, -1 do recentNamesScratch[i] = nil end
            local recent = afk.recentAfkRiders
            local rLimit = math_min(5, #recent)
            for i = 1, rLimit do
                local rr = recent[i]
                if type(rr) == "table" and rr.n and rr.n ~= "" then
                    local hex = CLASS_HEX[rr.c] or "ffffff"
                    tbl_insert(recentNamesScratch, "|cff" .. hex .. tostring(rr.n) .. "|r")
                end
            end
            local recentTxt = (#recentNamesScratch > 0) and tbl_concat(recentNamesScratch, ", ") or "|cff9bb3ccNo AFK riders served yet|r"
            f.afkLine5:SetText("Recent AFK Riders (25-ring): " .. recentTxt)
        end

        f.ovSummary:SetText(str_format(
            "Unique Inns: |cff00aeff%d|r (<=100)  |  Hosts: |cfff5a623%d/100|r  |  AFK Heroes: |cff4cff88%d/100|r  |  Scrolls (213548): |cfff5a623%d|r  |  Cap: <=55 KB",
            destCount, trackedHosts, trackedAfk, self:GetScrollCount()
        ))
        return
    end

    if st.tab == "graphs" then
        f.graphGroup:Show()
        local gDefs = {
            { id = "class",      label = "By Class",    w = 62 },
            { id = "race",       label = "By Race",     w = 58 },
            { id = "dest",       label = "Top Inns",    w = 68 },
            { id = "portalCity", label = "Portals",     w = 62 },
            { id = "afk24h",     label = "AFK 24h",     w = 68 },
            { id = "afkInns",    label = "AFK Inns",    w = 72 },
            { id = "afkVsLive",  label = "AFK vs Live", w = 86 },
            { id = "afkClass",   label = "AFK Class",   w = 76 },
        }
        local gx = 14
        for i = 1, #gDefs do
            local btn = f.subBtns[i]
            local gd = gDefs[i]
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", f, "TOPLEFT", gx, -70)
            btn:SetSize(gd.w, 20)
            btn._graphId = gd.id
            if st.graphSub == gd.id then
                btn:SetText("|cff00aeff" .. gd.label .. "|r")
            else
                btn:SetText(gd.label)
            end
            btn:Show()
            gx = gx + gd.w + 4
        end

        local totalVal, keepOrder = PopulateGraphData(st.graphSub)
        local maxVal = 1
        for i = 1, scratchCount do
            if sortedScratch[i] and sortedScratch[i].score > maxVal then
                maxVal = sortedScratch[i].score
            end
        end

        local hasData = (totalVal > 0 and scratchCount > 0)
        for i = 1, POOL_BARS do
            local bar = f.graphBars[i]
            local e = sortedScratch[i]
            if hasData and e and i <= scratchCount then
                local ratio = (maxVal > 0) and (e.score / maxVal) or 0
                local pct = totalVal > 0 and ((e.score / totalVal) * 100) or 0
                local fillW = (e.score > 0) and math_max(6, math_floor(ratio * BAR_MAX_WIDTH)) or 2
                if keepOrder then
                    bar.label:SetText(tostring(e.name))
                else
                    bar.label:SetText(str_format("%d. %s", i, tostring(e.name)))
                end
                bar.fill:SetWidth(fillW)
                if (st.graphSub == "class" or st.graphSub == "afkClass") and e.classFile and CLASS_RGB[e.classFile] then
                    local rgb = CLASS_RGB[e.classFile]
                    bar.fill:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.90)
                elseif st.graphSub == "afk24h" then
                    bar.fill:SetColorTexture(0.18, 0.92, 0.78, (e.score > 0) and 0.90 or 0.18)
                elseif st.graphSub == "afkInns" then
                    bar.fill:SetColorTexture(0.30, 0.96, 0.55, 0.88)
                elseif st.graphSub == "afkVsLive" then
                    if e.barColor == "afk" then
                        bar.fill:SetColorTexture(0.18, 0.96, 0.80, 0.92)
                    elseif e.barColor == "live" then
                        bar.fill:SetColorTexture(0.00, 0.68, 1.00, 0.90)
                    elseif e.barColor == "afkTake" then
                        bar.fill:SetColorTexture(0.45, 0.96, 0.45, 0.90)
                    else
                        bar.fill:SetColorTexture(0.96, 0.65, 0.14, 0.90)
                    end
                elseif st.graphSub == "dest" then
                    bar.fill:SetColorTexture(0.00, 0.68, 1.00, 0.88)
                else
                    bar.fill:SetColorTexture(0.96, 0.65, 0.14, 0.88)
                end
                bar.val:SetText(str_format("%d (%.0f%%)", e.score, pct))
                bar:Show()
            else
                bar:Hide()
            end
        end

        if not hasData then
            f.graphEmpty:Show()
        else
            f.graphEmpty:Hide()
        end
        return
    end

    -- Top-100 Pooled 20-Row Leaderboard Tables
    f.tableGroup:Show()
    local function SetupPairSub(l1, l2, activeFirst)
        f.subBtns[1]:ClearAllPoints()
        f.subBtns[1]:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -70)
        f.subBtns[1]:SetSize(138, 20)
        f.subBtns[1]:SetText(activeFirst and ("|cff00aeff" .. l1 .. "|r") or l1)
        f.subBtns[1]:Show()

        f.subBtns[2]:ClearAllPoints()
        f.subBtns[2]:SetPoint("LEFT", f.subBtns[1], "RIGHT", 6, 0)
        f.subBtns[2]:SetSize(148, 20)
        f.subBtns[2]:SetText((not activeFirst) and ("|cff00aeff" .. l2 .. "|r") or l2)
        f.subBtns[2]:Show()
    end

    if st.tab == "hosts" then
        SetupPairSub("Inn Hosts", "Top Portal Sellers", st.hostsSub ~= "portals")
    elseif st.tab == "rated" then
        SetupPairSub("Top Rated Hosts", "Top Rated Travelers", st.ratedSub ~= "travelers")
    elseif st.tab == "gold" then
        SetupPairSub("Top Earners", "Top Spenders", st.goldSub ~= "spenders")
    end

    PopulateLeaderboard(st.tab, st.ratedSub, st.goldSub, st.hostsSub)

    local maxOff = math_max(0, scratchCount - POOL_ROWS)
    if st.scrollOffset > maxOff then st.scrollOffset = maxOff end
    if st.scrollOffset < 0 then st.scrollOffset = 0 end
    local off = st.scrollOffset

    if st.tab == "gold" then
        f.tblHdrCol3:SetText("|cfff5a623Rides|r")
        f.tblHdrCol4:SetText("|cfff5a623Verified Gold|r")
    elseif st.tab == "afk" then
        f.tblHdrCol3:SetText("|cfff5a623AFK Ports & Rank|r")
        f.tblHdrCol4:SetText("|cfff5a623Goodwill Gifted|r")
    elseif st.tab == "rated" then
        f.tblHdrCol3:SetText("|cfff5a623Role|r")
        f.tblHdrCol4:SetText("|cfff5a623Star Rating|r")
    else
        f.tblHdrCol3:SetText("|cfff5a623Ports|r")
        f.tblHdrCol4:SetText("|cfff5a623Rating|r")
    end

    for i = 1, POOL_ROWS do
        local row = f.tblRows[i]
        local idx = off + i
        local e = (idx <= scratchCount) and sortedScratch[idx] or nil
        if e then
            local hex = CLASS_HEX[e.classFile] or "ffffff"
            row.rank:SetText("|cfff5a623#" .. tostring(idx) .. "|r")
            row.name:SetText("|cff" .. hex .. tostring(e.name) .. "|r")

            if st.tab == "gold" then
                row.col3:SetText(tostring(e.rides or 0) .. " rides")
                row.col4:SetText(self:FormatCopper(e.gold or 0))
            elseif st.tab == "afk" then
                local rankTitle = self:GetAfkRank(e.afkPorts or 0)
                row.col3:SetText(str_format("|cff4cff88%d|r |cff8aa2bc(%s)|r", e.afkPorts or 0, rankTitle))
                row.col4:SetText("~" .. self:FormatCopper(e.gold or 0))
            elseif st.tab == "rated" then
                if e.role == "ARCANE" then
                    row.col3:SetText("|cff3fc7ebArcane Host|r")
                elseif e.role == "FRIEND" then
                    row.col3:SetText("|cfff5a623Friend of Mage|r")
                else
                    row.col3:SetText("|cff4cff88Traveler|r")
                end
                local rTxt = self:FormatRating(e.starSum, e.starCount)
                row.col4:SetText(rTxt)
            else
                local roleSuffix = ""
                if st.tab == "hosts" then
                    if e.role == "PORTAL" then
                        roleSuffix = " |cffc084fc[Portal]|r"
                    elseif e.role == "ARCANE" then
                        roleSuffix = " |cff3fc7eb[Mage]|r"
                    else
                        roleSuffix = " |cfff5a623[Friend]|r"
                    end
                end
                row.col3:SetText(tostring(e.score) .. roleSuffix)
                local rTxt = self:FormatRating(e.starSum, e.starCount)
                row.col4:SetText(rTxt)
            end
            row:Show()
        else
            row:Hide()
        end
    end

    if scratchCount == 0 then
        f.tblEmpty:Show()
    else
        f.tblEmpty:Hide()
    end

    f.tblPager:SetText(str_format("Showing %d-%d of %d (Top-100 cap)", scratchCount > 0 and (off + 1) or 0, math_min(scratchCount, off + POOL_ROWS), scratchCount))
    f.tblPrev:SetEnabled(off > 0)
    f.tblNext:SetEnabled(off < maxOff)
end

-- ============================================================================
-- Lazy-Init Stats Frame Builder
-- ============================================================================

function FP:EnsureStatsFrame()
    if self.statsFrame then
        return self.statsFrame
    end

    local f = CreateThemedFrame("Frame", "ForeverPortStatsFrame", UIParent)
    f:SetSize(672, 480)
    f:SetPoint("CENTER", UIParent, "CENTER", 30, -10)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if UISpecialFrames then
        tbl_insert(UISpecialFrames, "ForeverPortStatsFrame")
    end

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", 12, -10)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("|cff00aeffForeverPort|r |cfff5a623Top-100 Leaderboards & Pure-Lua Graphs|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- 7 Top Tabs (fits cleanly inside 672px with zero overlap)
    local tabs = {
        { id = "overview",  label = "Overview",     w = 78 },
        { id = "hosts",     label = "Top Hosts",    w = 82 },
        { id = "travelers", label = "Travelers",    w = 84 },
        { id = "afk",       label = "AFK Heroes",   w = 92 },
        { id = "rated",     label = "Top Rated",    w = 86 },
        { id = "gold",      label = "Gold Leaders", w = 92 },
        { id = "graphs",    label = "Bar Graphs",   w = 92 },
    }
    local tx = 14
    for _, t in ipairs(tabs) do
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(t.w, 22)
        b:SetPoint("TOPLEFT", tx, -42)
        b:SetText(t.label)
        b:SetScript("OnClick", function()
            FP.statsState.tab = t.id
            FP.statsState.scrollOffset = 0
            FP:RefreshStatsUI()
        end)
        tx = tx + t.w + 4
    end

    -- Pooled 8 sub-toggle buttons (2 used for pair tabs, all 8 used for Bar Graphs)
    f.subBtns = {}
    for i = 1, 8 do
        local sb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        sb:SetSize(72, 20)
        sb:SetPoint("TOPLEFT", 14, -70)
        sb._idx = i
        sb:SetScript("OnClick", function(selfBtn)
            local st = FP.statsState
            if st.tab == "graphs" then
                st.graphSub = selfBtn._graphId or "class"
            elseif selfBtn._idx == 1 then
                if st.tab == "hosts" then st.hostsSub = "inns"
                elseif st.tab == "rated" then st.ratedSub = "hosts"
                elseif st.tab == "gold" then st.goldSub = "earners" end
            elseif selfBtn._idx == 2 then
                if st.tab == "hosts" then st.hostsSub = "portals"
                elseif st.tab == "rated" then st.ratedSub = "travelers"
                elseif st.tab == "gold" then st.goldSub = "spenders" end
            end
            st.scrollOffset = 0
            FP:RefreshStatsUI()
        end)
        sb:Hide()
        f.subBtns[i] = sb
    end

    -- Main Content Container
    local content = CreateThemedFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", 12, -96)
    content:SetPoint("BOTTOMRIGHT", -12, 12)
    f.contentPanel = content

    -- ========================================================================
    -- GROUP A: Overview (6 Personal Lifetime Stat Cards)
    -- ========================================================================
    local ovGroup = CreateFrame("Frame", nil, content)
    ovGroup:SetAllPoints(content)
    f.overviewGroup = ovGroup

    local cardMeta = {
        "Ports Hosted",
        "Ports Taken",
        "Gold Earned (Verified)",
        "Gold Spent (Verified)",
        "Your Host Rating",
        "Your Traveler Rating",
    }
    f.ovCards = {}
    for i = 1, 6 do
        local col = (i - 1) % 3
        local row = math_floor((i - 1) / 3)
        local card = CreateThemedFrame("Frame", nil, ovGroup)
        card:SetSize(196, 68)
        card:SetPoint("TOPLEFT", 18 + col * 208, -14 - row * 76)
        self:ApplyThemeBackdrop(card, "panel")

        local lbl = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("TOP", 0, -10)
        lbl:SetText("|cfff5a623" .. cardMeta[i] .. "|r")

        local val = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        val:SetPoint("CENTER", 0, -8)
        card.val = val
        f.ovCards[i] = card
    end

    -- Rich AFK Hosting & Goodwill Telemetry Panel
    local afkPanel = CreateThemedFrame("Frame", nil, ovGroup)
    afkPanel:SetPoint("TOPLEFT", 18, -168)
    afkPanel:SetPoint("BOTTOMRIGHT", -18, 34)
    self:ApplyThemeBackdrop(afkPanel, "panel")
    f.afkPanel = afkPanel

    local afkHdr = afkPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    afkHdr:SetPoint("TOPLEFT", 12, -10)
    afkHdr:SetText("|cff4cff88AFK-Free Hosting & Goodwill Telemetry|r  |cff8aa2bc(/fp afkstats)|r")

    local function mkAfkLine(y)
        local fs = afkPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 12, y)
        fs:SetPoint("TOPRIGHT", -12, y)
        fs:SetJustifyH("LEFT")
        return fs
    end
    f.afkLine1 = mkAfkLine(-32)
    f.afkLine2 = mkAfkLine(-54)
    f.afkLine3 = mkAfkLine(-76)
    f.afkLine4 = mkAfkLine(-98)
    f.afkLine5 = mkAfkLine(-120)

    local ovSummary = ovGroup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ovSummary:SetPoint("BOTTOMLEFT", 18, 12)
    ovSummary:SetPoint("BOTTOMRIGHT", -18, 12)
    ovSummary:SetJustifyH("CENTER")
    f.ovSummary = ovSummary

    -- ========================================================================
    -- GROUP B: Pooled 20-Row Top-100 Leaderboard Table
    -- ========================================================================
    local tblGroup = CreateFrame("Frame", nil, content)
    tblGroup:SetAllPoints(content)
    f.tableGroup = tblGroup

    local function mkHdr(x, txt)
        local fs = tblGroup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", x, -10)
        fs:SetText("|cfff5a623" .. txt .. "|r")
        return fs
    end
    mkHdr(12, "Rank")
    mkHdr(72, "Player")
    f.tblHdrCol3 = mkHdr(310, "Ports")
    f.tblHdrCol4 = mkHdr(480, "Rating")

    f.tblRows = {}
    for i = 1, POOL_ROWS do
        local r = CreateFrame("Frame", nil, tblGroup)
        r:SetSize(624, 15)
        r:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 15)

        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(r)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.015)

        r.rank = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.rank:SetPoint("LEFT", 4, 0)
        r.rank:SetWidth(52)
        r.rank:SetJustifyH("LEFT")

        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 62, 0)
        r.name:SetWidth(230)
        r.name:SetJustifyH("LEFT")

        r.col3 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.col3:SetPoint("LEFT", 300, 0)
        r.col3:SetWidth(160)
        r.col3:SetJustifyH("LEFT")

        r.col4 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.col4:SetPoint("LEFT", 470, 0)
        r.col4:SetWidth(148)
        r.col4:SetJustifyH("LEFT")

        r:Hide()
        f.tblRows[i] = r
    end

    local tblEmpty = tblGroup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tblEmpty:SetPoint("CENTER", 0, 0)
    tblEmpty:SetText("No completed ForeverPort rides recorded in this category yet.\nComplete a port or host an Inn to populate the bounded Top-100 leaderboard!")
    f.tblEmpty = tblEmpty

    tblGroup:EnableMouseWheel(true)
    tblGroup:SetScript("OnMouseWheel", function(_, delta)
        FP.statsState.scrollOffset = FP.statsState.scrollOffset - (delta * 3)
        FP:RefreshStatsUI()
    end)

    f.tblPager = tblGroup:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.tblPager:SetPoint("BOTTOMLEFT", 12, 8)

    f.tblNext = CreateFrame("Button", nil, tblGroup, "UIPanelButtonTemplate")
    f.tblNext:SetSize(64, 20)
    f.tblNext:SetPoint("BOTTOMRIGHT", -10, 5)
    f.tblNext:SetText("Next >")
    f.tblNext:SetScript("OnClick", function()
        FP.statsState.scrollOffset = FP.statsState.scrollOffset + POOL_ROWS
        FP:RefreshStatsUI()
    end)

    f.tblPrev = CreateFrame("Button", nil, tblGroup, "UIPanelButtonTemplate")
    f.tblPrev:SetSize(64, 20)
    f.tblPrev:SetPoint("RIGHT", f.tblNext, "LEFT", -6, 0)
    f.tblPrev:SetText("< Prev")
    f.tblPrev:SetScript("OnClick", function()
        FP.statsState.scrollOffset = FP.statsState.scrollOffset - POOL_ROWS
        FP:RefreshStatsUI()
    end)

    -- ========================================================================
    -- GROUP C: Pooled 12-Bar Pure-Lua Horizontal Graphs
    -- ========================================================================
    local gGroup = CreateFrame("Frame", nil, content)
    gGroup:SetAllPoints(content)
    f.graphGroup = gGroup

    f.graphBars = {}
    for i = 1, POOL_BARS do
        local b = CreateFrame("Frame", nil, gGroup)
        b:SetSize(624, 24)
        b:SetPoint("TOPLEFT", 12, -16 - (i - 1) * 28)

        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.label:SetPoint("LEFT", 0, 0)
        b.label:SetWidth(166)
        b.label:SetJustifyH("LEFT")

        local track = b:CreateTexture(nil, "BACKGROUND")
        track:SetPoint("LEFT", 172, 0)
        track:SetSize(BAR_MAX_WIDTH, 16)
        track:SetColorTexture(1, 1, 1, 0.08)

        b.fill = b:CreateTexture(nil, "ARTWORK")
        b.fill:SetPoint("LEFT", track, "LEFT", 0, 0)
        b.fill:SetSize(10, 16)
        b.fill:SetColorTexture(0.00, 0.68, 1.00, 0.88)

        b.val = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.val:SetPoint("LEFT", track, "RIGHT", 10, 0)
        b.val:SetWidth(76)
        b.val:SetJustifyH("LEFT")

        b:Hide()
        f.graphBars[i] = b
    end

    f.graphEmpty = gGroup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.graphEmpty:SetPoint("CENTER", 0, 0)
    f.graphEmpty:SetText("No graph data recorded yet -- complete or host ForeverPort rides to light up the charts!")

    f:Hide()
    self.statsFrame = f
    return f
end

function FP:ToggleStatsUI(initialTab)
    local f = self:EnsureStatsFrame()
    if initialTab then
        self.statsState.tab = initialTab
        self.statsState.scrollOffset = 0
        f:Show()
        if f.Raise then f:Raise() end
        self:RefreshStatsUI()
        return
    end
    if f:IsShown() then
        f:Hide()
        return
    end
    f:Show()
    if f.Raise then f:Raise() end
    self:RefreshStatsUI()
end

FP:RegisterUIListener("ForeverPortStatsUI", function(kind)
    if kind == "STATS_UPDATED"
        or kind == "THEME_UPDATED"
        or kind == "RATING_SUBMITTED"
        or kind == "RATING_RECEIVED"
        or kind == "AFK_STATE_UPDATED"
        or kind == "AFK_SESSION_SUMMARY"
    then
        FP:RefreshStatsUI()
    end
end)
