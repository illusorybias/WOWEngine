local addonName, NS = ...
NS.BankSorter = {}
local BS = NS.BankSorter
local C = NS.Compat

BS.isBankOpen = false
BS.ledgerFrame = nil
BS.ledgerFilterRealm = false
BS.ledgerFilterFaction = false
BS.ledgerSortBy = "gold"

local bankFrame = CreateFrame("Frame")
bankFrame:RegisterEvent("BANKFRAME_OPENED")
bankFrame:RegisterEvent("BANKFRAME_CLOSED")

bankFrame:SetScript("OnEvent", function(self, event)
    if event == "BANKFRAME_OPENED" then
        BS.isBankOpen = true
    elseif event == "BANKFRAME_CLOSED" then
        BS.isBankOpen = false
    end
end)

function BS:RunSort(mode)
    if BankFrame and BankFrame:IsShown() then
        BS.isBankOpen = true
    end
    if mode == "bank" then
        if not BS.isBankOpen then
            NS:Print("|cffff4444Open your bank frame first to sort bank containers.|r")
            return
        end
        if C.SortBankBags() then
            NS:Print("Sorted bank containers via Blizzard container API.")
        else
            NS:Print("Native bank sort unavailable; running stack consolidation.")
            BS:ConsolidateStacks(true)
        end
    else
        if C.SortBags() then
            NS:Print("Sorted backpack & bag containers via Blizzard container API.")
        else
            NS:Print("Native bag sort unavailable; running stack consolidation.")
            BS:ConsolidateStacks(false)
        end
    end
end

function BS:ConsolidateStacks(includeBank)
    local bags = {0, 1, 2, 3, 4}
    if includeBank and BS.isBankOpen then
        table.insert(bags, -1)
        for b = 5, 11 do table.insert(bags, b) end
    end

    local seen = {}
    local merges = 0
    for _, bag in ipairs(bags) do
        local slots = C.GetContainerNumSlots(bag)
        for slot = 1, slots do
            local _, count, locked, _, link = C.GetContainerItemDetails(bag, slot)
            if link and not locked and count then
                local _, _, _, _, _, _, _, maxStack = C.GetItemInfo(link)
                if maxStack and maxStack > 1 and count < maxStack then
                    if seen[link] then
                        local prev = seen[link]
                        C.PickupContainerItem(bag, slot)
                        C.PickupContainerItem(prev.bag, prev.slot)
                        if CursorHasItem and CursorHasItem() then ClearCursor() end
                        merges = merges + 1
                        seen[link] = nil
                    else
                        seen[link] = { bag = bag, slot = slot }
                    end
                end
            end
        end
    end
    NS:Print("Consolidated |cff00ff00" .. merges .. "|r partial item stacks.")
end

function BS:PrintGoldLedger()
    if NS and NS.UpdateGoldLedger then pcall(NS.UpdateGoldLedger, NS) end
    if NS and NS.Roster and NS.Roster.ScanAltoholic then
        pcall(NS.Roster.ScanAltoholic, NS.Roster)
    end
    NS:Print("=== IllusoryBias Cross-Character Wealth Ledger ===")
    local total = 0
    local ledger = (type(WOWEngineDB) == "table" and type(WOWEngineDB.goldLedger) == "table") and WOWEngineDB.goldLedger or {}
    for charKey, data in pairs(ledger) do
        if type(data) == "table" then
            local copper = tonumber(data.copper) or 0
            total = total + copper
            NS:Print(string.format("  |cffffd100%s|r (%s): %s", tostring(charKey), tostring(data.faction or "?"), C.FormatMoney(copper)))
        end
    end
    NS:Print("Total Account Wealth: " .. C.FormatMoney(total))
end

-- ============================================================
-- STANDALONE WEALTH LEDGER POP-UP WINDOW (BLIZZARD BLUE & GOLD)
-- ============================================================

local LEDGER_CLASS_COLORS = {
    WARRIOR     = "ffc79c6e", PALADIN     = "fff58cba", HUNTER      = "ffabd473",
    ROGUE       = "fffff569", PRIEST      = "ffffffff", DEATHKNIGHT = "ffc41f3b",
    SHAMAN      = "ff0070de", MAGE        = "ff69ccf0", WARLOCK     = "ff9482c9",
    MONK        = "ff00ff96", DRUID       = "ffff7d0a", DEMONHUNTER = "ffa330c9",
    EVOKER      = "ff33937f",
}

local function GetLedgerClassHex(classToken)
    local tok = string.upper(tostring(classToken or ""))
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[tok] then
        local c = RAID_CLASS_COLORS[tok]
        if c.colorStr then return c.colorStr end
        return string.format("ff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
    end
    return LEDGER_CLASS_COLORS[tok] or "ffffd100"
end

local function ApplyLedgerBackdrop(f, opts)
    if not f then return end
    if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
        NS.Theme:RegisterFrame(f, opts or { kind = "window" })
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
            f:SetBackdropColor(0.04, 0.09, 0.19, 0.97)
            f:SetBackdropBorderColor(0.95, 0.78, 0.18, 1.0)
        end)
        if ok then return end
    end
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if bg.SetColorTexture then bg:SetColorTexture(0.04, 0.09, 0.19, 0.97) end
end

local function FitLedgerBtnText(btn, label)
    if type(btn) ~= "table" or not btn.SetText then return end
    btn:SetText(tostring(label or ""))
    local fs = btn.GetFontString and btn:GetFontString() or nil
    if not fs then return end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", btn, "LEFT", 6, 0)
    fs:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    fs:SetJustifyH("CENTER")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end

function BS:ShowGoldLedgerWindow()
    if NS and type(NS.CloseOtherMatrices) == "function" then
        NS:CloseOtherMatrices("ledger")
    end
    if NS and NS.UpdateGoldLedger then pcall(NS.UpdateGoldLedger, NS) end
    if NS and NS.Roster and NS.Roster.ScanAltoholic then
        pcall(NS.Roster.ScanAltoholic, NS.Roster)
    end

    if not BS.ledgerFrame then
        local template = BackdropTemplateMixin and "BackdropTemplate" or nil
        local f = CreateFrame("Frame", "WOWEngineWealthLedgerFrame", UIParent, template)
        f:SetSize(672, 462)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
        f:SetFrameStrata("DIALOG")
        f:SetFrameLevel(128)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
        ApplyLedgerBackdrop(f)

        if UISpecialFrames then
            table.insert(UISpecialFrames, "WOWEngineWealthLedgerFrame")
        end

        local headerBg = f:CreateTexture(nil, "ARTWORK")
        headerBg:SetPoint("TOPLEFT", 4, -4)
        headerBg:SetPoint("TOPRIGHT", -4, -4)
        headerBg:SetHeight(46)
        if headerBg.SetColorTexture then headerBg:SetColorTexture(0.06, 0.16, 0.34, 0.96) end

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() f:Hide() end)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -10)
        title:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        title:SetJustifyH("LEFT")
        if title.SetWordWrap then title:SetWordWrap(false) end
        title:SetText("|cff00aeffWOWEngine|r |cffffd100Account Wealth Ledger|r")

        local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        subtitle:SetPoint("RIGHT", closeBtn, "LEFT", -8, 0)
        subtitle:SetJustifyH("LEFT")
        if subtitle.SetWordWrap then subtitle:SetWordWrap(false) end
        f.subtitle = subtitle

        -- Top Filter & Sort Row (y = -56, zero overlap inside 560px)
        local realmBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        realmBtn:SetSize(160, 22)
        realmBtn:SetPoint("TOPLEFT", 14, -56)
        realmBtn:SetScript("OnClick", function()
            BS.ledgerFilterRealm = not BS.ledgerFilterRealm
            BS:RefreshGoldLedgerWindow()
        end)
        f.realmBtn = realmBtn

        local factionBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        factionBtn:SetSize(148, 22)
        factionBtn:SetPoint("LEFT", realmBtn, "RIGHT", 6, 0)
        factionBtn:SetScript("OnClick", function()
            BS.ledgerFilterFaction = not BS.ledgerFilterFaction
            BS:RefreshGoldLedgerWindow()
        end)
        f.factionBtn = factionBtn

        local sortBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        sortBtn:SetSize(124, 22)
        sortBtn:SetPoint("TOPRIGHT", -14, -56)
        sortBtn:SetScript("OnClick", function()
            BS.ledgerSortBy = (BS.ledgerSortBy == "gold") and "name" or "gold"
            BS:RefreshGoldLedgerWindow()
        end)
        f.sortBtn = sortBtn

        -- Column Header Bar
        local colHeader = CreateFrame("Frame", nil, f)
        colHeader:SetPoint("TOPLEFT", 14, -84)
        colHeader:SetPoint("TOPRIGHT", -38, -84)
        colHeader:SetHeight(24)
        local chBg = colHeader:CreateTexture(nil, "BACKGROUND")
        chBg:SetAllPoints(colHeader)
        f.chBg = chBg
        local initSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
        local initStrip = (initSpec and initSpec.stripBgColor) or { 0.05, 0.14, 0.30, 0.96 }
        if chBg.SetColorTexture then chBg:SetColorTexture(initStrip[1], initStrip[2], initStrip[3], initStrip[4]) end

        local hChar = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hChar:SetPoint("LEFT", colHeader, "LEFT", 8, 0)
        hChar:SetWidth(296)
        hChar:SetJustifyH("LEFT")
        hChar:SetText("|cffffd100Character (Realm / Faction)|r")

        local hShare = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hShare:SetPoint("LEFT", colHeader, "LEFT", 312, 0)
        hShare:SetWidth(142)
        hShare:SetJustifyH("CENTER")
        hShare:SetText("|cff00aeffWealth Share|r")

        local hGold = colHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hGold:SetPoint("LEFT", colHeader, "LEFT", 462, 0)
        hGold:SetWidth(148)
        hGold:SetJustifyH("RIGHT")
        hGold:SetText("|cffffd100Balance|r")

        local scroll = CreateFrame("ScrollFrame", "WOWEngineWealthLedgerScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", colHeader, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -38, 88)
        f.scroll = scroll

        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(620, 250)
        scroll:SetScrollChild(child)
        f.scrollChild = child
        f.rows = {}

        -- Total Wealth Summary Banner
        local totBox = CreateFrame("Frame", nil, f, template)
        totBox:SetPoint("BOTTOMLEFT", 14, 44)
        totBox:SetPoint("BOTTOMRIGHT", -14, 44)
        totBox:SetHeight(36)
        if totBox.SetBackdrop then
            pcall(function()
                totBox:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                totBox:SetBackdropColor(0.03, 0.08, 0.16, 0.94)
                totBox:SetBackdropBorderColor(0.95, 0.78, 0.18, 0.75)
            end)
        end

        local totTxt = totBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        totTxt:SetPoint("LEFT", totBox, "LEFT", 10, 0)
        totTxt:SetPoint("RIGHT", totBox, "RIGHT", -10, 0)
        totTxt:SetJustifyH("LEFT")
        if totTxt.SetWordWrap then totTxt:SetWordWrap(false) end
        f.totTxt = totTxt

        -- Footer Action Buttons (672px frame: 14..392 left cluster, 422..658 right cluster -> +30px clean air, zero overlap)
        local refBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        refBtn:SetSize(74, 24)
        refBtn:SetPoint("BOTTOMLEFT", 14, 12)
        FitLedgerBtnText(refBtn, "Refresh")
        refBtn:SetScript("OnClick", function()
            if NS and NS.UpdateGoldLedger then pcall(NS.UpdateGoldLedger, NS) end
            if NS and NS.Roster and NS.Roster.ScanAltoholic then pcall(NS.Roster.ScanAltoholic, NS.Roster) end
            BS:RefreshGoldLedgerWindow()
        end)

        local chatBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        chatBtn:SetSize(96, 24)
        chatBtn:SetPoint("LEFT", refBtn, "RIGHT", 6, 0)
        FitLedgerBtnText(chatBtn, "Print to Chat")
        chatBtn:SetScript("OnClick", function() BS:PrintGoldLedger() end)

        local hubBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        hubBtn:SetSize(98, 24)
        hubBtn:SetPoint("LEFT", chatBtn, "RIGHT", 6, 0)
        FitLedgerBtnText(hubBtn, "Matrices Hub")
        hubBtn:SetScript("OnClick", function()
            if NS and NS.OpenMatricesHub then NS:OpenMatricesHub() end
        end)

        local boeResaleBtn = CreateFrame("Button", "WOWEngineLedgerBoEResaleBtn", f, "UIPanelButtonTemplate")
        boeResaleBtn:SetSize(92, 24)
        boeResaleBtn:SetPoint("LEFT", hubBtn, "RIGHT", 6, 0)
        FitLedgerBtnText(boeResaleBtn, "BoE Resale")
        boeResaleBtn:SetScript("OnClick", function()
            f:Hide()
            if NS and NS.ProfessionMatrices and type(NS.ProfessionMatrices.OpenBoEResaleMatrix) == "function" then
                local ok, err = pcall(NS.ProfessionMatrices.OpenBoEResaleMatrix, NS.ProfessionMatrices)
                if not ok then
                    if NS.RecordError then NS:RecordError("LedgerBoEResale", err) end
                    NS:Print("|cffff4444BoE Resale open error:|r " .. tostring(err))
                end
            else
                NS:Print("|cffff9900BoE Recipe Resale Matrix module is not loaded.|r")
            end
        end)
        boeResaleBtn:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("|cff00aeffBoE Recipe Resale Matrix|r", 1, 1, 1)
            GameTooltip:AddLine("Open Auctionator-backed BoE vendor recipe resale profits, last listed counts & click-to-pin waypoints.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        boeResaleBtn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
        f.boeResaleBtn = boeResaleBtn

        local closeFoot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        closeFoot:SetSize(68, 24)
        closeFoot:SetPoint("BOTTOMRIGHT", -14, 12)
        FitLedgerBtnText(closeFoot, "Close")
        closeFoot:SetScript("OnClick", function() f:Hide() end)

        if NS and NS.Theme and type(NS.Theme.CreateThemeToggleButton) == "function" then
            local themeBtn = NS.Theme:CreateThemeToggleButton(f, { height = 24, minWidth = 148 })
            if themeBtn then
                themeBtn:SetPoint("RIGHT", closeFoot, "LEFT", -6, 0)
            end
        end

        f.totBox = totBox
        if NS and NS.Theme and type(NS.Theme.RegisterFrame) == "function" then
            NS.Theme:RegisterFrame(f, {
                kind = "window",
                headerBg = headerBg,
                headerHeight = 46,
                closeBtn = closeBtn,
                titleFS = title,
                bodyFS = subtitle,
                subPanels = { totBox },
                onThemeChanged = function(frame, _, spec)
                    if type(spec) ~= "table" then return end
                    local sc = spec.stripBgColor or { 0.05, 0.14, 0.30, 0.96 }
                    if frame.chBg and frame.chBg.SetColorTexture then
                        frame.chBg:SetColorTexture(sc[1], sc[2], sc[3], sc[4])
                    end
                    local evenC = spec.rowEvenColor or { 0.04, 0.10, 0.21, 0.58 }
                    local oddC = spec.rowOddColor or { 0.04, 0.10, 0.21, 0.32 }
                    local barC = spec.barTrackColor or { 0.03, 0.07, 0.15, 0.94 }
                    if type(frame.rows) == "table" then
                        for idx, r in ipairs(frame.rows) do
                            if r and r.bg and r.bg.SetColorTexture then
                                local c = (idx % 2 == 0) and evenC or oddC
                                r.bg:SetColorTexture(c[1], c[2], c[3], c[4])
                            end
                            if r and r.barBg and r.barBg.SetColorTexture then
                                r.barBg:SetColorTexture(barC[1], barC[2], barC[3], barC[4])
                            end
                        end
                    end
                end,
            })
        end

        BS.ledgerFrame = f
    end

    BS:RefreshGoldLedgerWindow()
    BS.ledgerFrame:Show()
    BS.ledgerFrame:Raise()
end

function BS:ToggleGoldLedgerWindow()
    if BS.ledgerFrame and BS.ledgerFrame.IsShown and BS.ledgerFrame:IsShown() then
        BS.ledgerFrame:Hide()
    else
        BS:ShowGoldLedgerWindow()
    end
end

function BS:RefreshGoldLedgerWindow()
    local f = BS.ledgerFrame
    if not f or not f.scrollChild then return end

    local curRealm, curFaction = NS:GetContextKeys()
    FitLedgerBtnText(f.realmBtn, BS.ledgerFilterRealm and ("|cff00ff00Realm: " .. tostring(curRealm) .. "|r") or "Realm: All Realms")
    FitLedgerBtnText(f.factionBtn, BS.ledgerFilterFaction and ("|cff00ff00Faction: " .. tostring(curFaction) .. "|r") or "Faction: All")
    FitLedgerBtnText(f.sortBtn, (BS.ledgerSortBy == "gold") and "Sort: Gold" or "Sort: Name")

    local ledger = (type(WOWEngineDB) == "table" and type(WOWEngineDB.goldLedger) == "table") and WOWEngineDB.goldLedger or {}
    local entries = {}
    local totalCopper = 0

    for charKey, data in pairs(ledger) do
        if type(data) == "table" then
            local cName, cRealm = string.match(tostring(charKey), "^(.-)%s+%-%s+(.+)$")
            cName = cName or tostring(charKey)
            cRealm = cRealm or tostring(curRealm or "")
            local cFaction = tostring(data.faction or "Neutral")
            local passRealm = (not BS.ledgerFilterRealm) or (string.lower(cRealm) == string.lower(tostring(curRealm or "")))
            local passFaction = (not BS.ledgerFilterFaction) or (string.lower(cFaction) == string.lower(tostring(curFaction or "")))
            if passRealm and passFaction then
                local copper = tonumber(data.copper) or 0
                totalCopper = totalCopper + copper
                table.insert(entries, {
                    key = tostring(charKey),
                    name = cName,
                    realm = cRealm,
                    faction = cFaction,
                    class = data.class or "UNKNOWN",
                    copper = copper,
                })
            end
        end
    end

    table.sort(entries, function(a, b)
        if BS.ledgerSortBy == "name" then
            return string.lower(a.name) < string.lower(b.name)
        end
        if a.copper ~= b.copper then return a.copper > b.copper end
        return string.lower(a.name) < string.lower(b.name)
    end)

    local child = f.scrollChild
    local curY = 2

    for idx, entry in ipairs(entries) do
        local row = f.rows[idx]
        if not row then
            row = CreateFrame("Frame", nil, child)
            row:SetHeight(28)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(row)
            row.bg = bg

            local nameTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            nameTxt:SetPoint("LEFT", row, "LEFT", 8, 0)
            nameTxt:SetWidth(296)
            nameTxt:SetJustifyH("LEFT")
            if nameTxt.SetWordWrap then nameTxt:SetWordWrap(false) end
            if nameTxt.SetMaxLines then nameTxt:SetMaxLines(1) end
            row.nameTxt = nameTxt

            local bar = CreateFrame("Frame", nil, row)
            bar:SetSize(142, 16)
            bar:SetPoint("LEFT", row, "LEFT", 312, 0)
            local bBg = bar:CreateTexture(nil, "BACKGROUND")
            bBg:SetAllPoints(bar)
            row.barBg = bBg
            local barSpec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
            local bc = (barSpec and barSpec.barTrackColor) or { 0.03, 0.07, 0.15, 0.94 }
            if bBg.SetColorTexture then bBg:SetColorTexture(bc[1], bc[2], bc[3], bc[4]) end
            local bFill = bar:CreateTexture(nil, "ARTWORK")
            bFill:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
            bFill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 1)
            bFill:SetWidth(1)
            local bTxt = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            bTxt:SetPoint("CENTER", bar, "CENTER", 0, 0)
            row.barFill = bFill
            row.barTxt = bTxt

            local goldTxt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            goldTxt:SetPoint("LEFT", row, "LEFT", 462, 0)
            goldTxt:SetWidth(148)
            goldTxt:SetJustifyH("RIGHT")
            if goldTxt.SetWordWrap then goldTxt:SetWordWrap(false) end
            row.goldTxt = goldTxt

            f.rows[idx] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -curY)
        row:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -curY)
        if row.bg and row.bg.SetColorTexture then
            local spec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
            local evenC = (spec and spec.rowEvenColor) or { 0.04, 0.10, 0.21, 0.58 }
            local oddC = (spec and spec.rowOddColor) or { 0.04, 0.10, 0.21, 0.32 }
            local rc = (idx % 2 == 0) and evenC or oddC
            row.bg:SetColorTexture(rc[1], rc[2], rc[3], rc[4])
        end
        if row.barBg and row.barBg.SetColorTexture then
            local spec = (NS and NS.Theme and NS.Theme.GetCurrent) and NS.Theme:GetCurrent() or nil
            local bc = (spec and spec.barTrackColor) or { 0.03, 0.07, 0.15, 0.94 }
            row.barBg:SetColorTexture(bc[1], bc[2], bc[3], bc[4])
        end

        local cHex = GetLedgerClassHex(entry.class)
        local facTag = (entry.faction == "Horde" and "|cffff5555H|r") or (entry.faction == "Alliance" and "|cff4dc3ffA|r") or "|cffaaaaaaN|r"
        row.nameTxt:SetText(string.format("|c%s%s|r |cff888888(%s • %s)|r", cHex, entry.name, facTag, entry.realm))

        local pct = (totalCopper > 0) and math.floor(((entry.copper / totalCopper) * 100) + 0.5) or 0
        if entry.copper > 0 and totalCopper > 0 then
            row.barFill:Show()
            row.barFill:SetWidth(math.max(3, math.floor(140 * math.min(1, entry.copper / totalCopper))))
            if row.barFill.SetColorTexture then
                if pct >= 40 then
                    row.barFill:SetColorTexture(0.85, 0.68, 0.14, 0.92)
                else
                    row.barFill:SetColorTexture(0.14, 0.50, 0.82, 0.88)
                end
            end
            row.barTxt:SetText("|cffffffff" .. tostring(pct) .. "%|r")
        else
            row.barFill:Hide()
            row.barTxt:SetText("|cff6666660%|r")
        end

        row.goldTxt:SetText(C.FormatMoney(entry.copper))
        row:Show()
        curY = curY + 30
    end

    for i = #entries + 1, #f.rows do
        f.rows[i]:Hide()
    end

    child:SetHeight(math.max(240, curY + 8))
    if f.scroll and f.scroll.UpdateScrollChildRect then
        pcall(f.scroll.UpdateScrollChildRect, f.scroll)
    end

    f.subtitle:SetText(string.format("Cross-Character Gold Balances (%d character(s) shown) — /hordebank or /he ledger", #entries))
    f.totTxt:SetText(string.format("|cffffd100Total Wealth (%d chars):|r  %s", #entries, C.FormatMoney(totalCopper)))
end
