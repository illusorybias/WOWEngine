local addonName, NS = ...
-- ============================================================================
-- ForeverBarkerUI.lua — Lazy-Init Dual-Theme Crafter Marketplace, Stacked LFG
-- Side Tab & Native Embed, Full Book Drawer, Live Barker Pill & Hub Bridge
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Zero-Taint | Strictly HIGH strata | SetToplevel(true) | 0.00 ms Idle CPU
-- ============================================================================

local FB = (type(NS) == "table" and NS.ForeverBarker) or _G.ForeverBarker
if type(FB) ~= "table" or FB._uiLoaded then
    return
end
FB._uiLoaded = true

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local str_lower, str_find, str_format, str_gsub = string.lower, string.find, string.format, string.gsub
local math_floor, math_max, math_min, math_rad, math_cos, math_sin, math_deg, math_atan2 =
    math.floor, math.max, math.min, math.rad, math.cos, math.sin, math.deg, math.atan2
local tbl_insert, tbl_sort = table.insert, table.sort

local ICON_PATH = "Interface\\AddOns\\" .. (addonName or "ForeverBarker") .. "\\Media\\ForeverBarker-Icon"
local STAR_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:11:11|t"
local ROW_COUNT = 9
local BOOK_ROWS = 10
local LFG_ROWS = 6

local CLASS_COLORS = {
    MAGE = "3fc7eb", WARRIOR = "c69b6d", PALADIN = "f48cba", HUNTER = "aad372",
    ROGUE = "fff468", PRIEST = "ffffff", SHAMAN = "0070dd", WARLOCK = "8788ee", DRUID = "ff7c0a",
}

local rawSellersScratch = {}
local filtSellersScratch = {}

FB.uiState = {
    activeTab = "market",   -- "market" | "seller"
    profFilter = "ALL",     -- "ALL" | "ENCHANTING" | "ALCHEMY" | "BLACKSMITHING" | "TAILORING" | "LEATHERWORKING" | "ENGINEERING" | "COOKING" | "FREE" | "STAR4"
    searchText = "",
    scrollOffset = 0,
    bookTarget = nil,
    bookSearch = "",
    bookOffset = 0,
}

-- ============================================================================
-- Dual Theme Helper (IllusoryBias Navy #0A192F & Gold #F5A623 vs Standard WoW)
-- ============================================================================

function FB:GetActiveTheme()
    if self.wowEngineNS and type(WOWEngineDB) == "table" and WOWEngineDB.theme then
        local wt = str_lower(tostring(WOWEngineDB.theme))
        if str_find(wt, "wow", 1, true) or str_find(wt, "standard", 1, true) then return "wow" end
    end
    return (self:GetSettings().theme == "wow") and "wow" or "navy"
end

function FB:ApplyThemeBackdrop(frame, kind)
    if not frame or not frame.SetBackdrop then return end
    local theme = self:GetActiveTheme()
    pcall(function()
        if kind == "panel" then
            frame:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 10,
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            if theme == "wow" then
                frame:SetBackdropColor(0.06, 0.06, 0.08, 0.85)
                frame:SetBackdropBorderColor(0.55, 0.55, 0.60, 0.90)
            else
                frame:SetBackdropColor(0.06, 0.14, 0.26, 0.88)
                frame:SetBackdropBorderColor(0.18, 0.44, 0.68, 0.90)
            end
        else
            frame:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            if theme == "wow" then
                frame:SetBackdropColor(0.08, 0.08, 0.10, 0.95)
                frame:SetBackdropBorderColor(0.72, 0.62, 0.36, 1.0)
            else
                frame:SetBackdropColor(0.04, 0.10, 0.19, 0.97)
                frame:SetBackdropBorderColor(0.96, 0.65, 0.14, 1.0)
            end
        end
    end)
end

local function CreateThemedFrame(frameType, name, parent, extra)
    local tmpl = extra
    if BackdropTemplateMixin then
        tmpl = (tmpl and tmpl ~= "") and (tmpl .. ",BackdropTemplate") or "BackdropTemplate"
    end
    return CreateFrame(frameType, name, parent, tmpl)
end

local function ColorName(name, classFile)
    return "|cff" .. (CLASS_COLORS[classFile] or "ffffff") .. tostring(name or "Crafter") .. "|r"
end

-- ============================================================================
-- Post-Craft Two-Way Uber 1-5 ★ Rating Toast (HIGH Strata, Death-Safe)
-- ============================================================================

function FB:EnsureRatingToast()
    if self.ratingToast then return self.ratingToast end
    local f = CreateThemedFrame("Frame", "ForeverBarkerRatingToast", UIParent)
    f:SetSize(376, 126)
    f:SetPoint("TOP", UIParent, "TOP", 0, -210)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    self:ApplyThemeBackdrop(f, "window")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetText("|cff00aeffForeverBarker|r |cfff5a623Craft Complete!|r")

    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.sub:SetPoint("TOPLEFT", 14, -34)
    f.sub:SetPoint("RIGHT", -16, 0)
    f.sub:SetJustifyH("LEFT")

    f.badge = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.badge:SetPoint("TOPLEFT", 14, -52)

    local rateLbl = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rateLbl:SetPoint("BOTTOMLEFT", 14, 34)
    rateLbl:SetText("|cfff5a623Rate this craft experience (1-5 Stars):|r")

    f.starBtns = {}
    for i = 1, 5 do
        local sb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        sb:SetSize(64, 22)
        sb:SetPoint("BOTTOMLEFT", 14 + (i - 1) * 70, 10)
        sb:SetText(tostring(i) .. " " .. STAR_ICON)
        sb._stars = i
        sb:SetScript("OnClick", function(selfBtn)
            if f._ord and f._ord.nonce and FB:SubmitRating(f._ord.nonce, selfBtn._stars) then
                f:Hide()
            end
        end)
        f.starBtns[i] = sb
    end

    f:Hide()
    self.ratingToast = f
    return f
end

function FB:ShowRatingToast(ord)
    if type(ord) ~= "table" then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local f = self:EnsureRatingToast()
    f._ord = ord
    self:ApplyThemeBackdrop(f, "window")
    local peer = ord.isCrafterSide and ord.customerName or ord.crafterName
    f.sub:SetText(str_format("%s: |cfff5a623%s|r  |  Craft: |cff00aeff%s|r", ord.isCrafterSide and "Customer" or "Crafter", tostring(peer), tostring(ord.recipeName or "Craft")))
    if ord.tradeVerified then
        f.badge:SetText("|cff4cff885|r" .. STAR_ICON .. " |cff4cff88Trade Verified (OK)|r  (" .. self:FormatCopper(ord.tradeGoldCopper or 0) .. ")")
    else
        f.badge:SetText("Rate your " .. (ord.isCrafterSide and "customer" or "crafter") .. " below!")
    end
    for i = 1, 5 do
        local sb = f.starBtns[i]
        sb:SetEnabled(not ord.ratedByMe)
        sb:SetText((i == 5 and ord.tradeVerified) and ("|cff4cff885|r" .. STAR_ICON .. " |cff4cff88OK|r") or (tostring(i) .. " " .. STAR_ICON))
    end
    f:Show()
    if f.Raise then f:Raise() end
end

-- ============================================================================
-- Draggable On-Screen Live Barker Status Pill (HIGH Strata, 0.00 ms Idle)
-- ============================================================================

function FB:EnsureBarkerBeaconPill()
    if self.barkerBeacon then return self.barkerBeacon end
    local f = CreateThemedFrame("Button", "ForeverBarkerBeaconPill", UIParent)
    f:SetSize(256, 40)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    self:ApplyThemeBackdrop(f, "window")

    local bp = self:GetSettings().beaconPos
    f:ClearAllPoints()
    f:SetPoint(bp.point or "TOP", UIParent, bp.point or "TOP", bp.x or 0, bp.y or -142)

    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        local pt, _, _, x, y = selfFrame:GetPoint(1)
        local s = FB:GetSettings()
        s.beaconPos.point = pt or "TOP"
        s.beaconPos.x = math_floor((x or 0) + 0.5)
        s.beaconPos.y = math_floor((y or -142) + 0.5)
    end)
    f:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then
            FB:StopBarking(false)
        else
            FB:ToggleMainUI("market")
        end
    end)
    f:SetScript("OnEnter", function(selfFrame)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfFrame, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00aeffForeverBarker|r |cfff5a623Open for Business|r")
        GameTooltip:AddLine("Left-Click: Open Marketplace  |  Right-Click: Close Shop  |  Drag: Move", 0.7, 0.95, 0.75)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetSize(12, 12)
    f.dot:SetPoint("LEFT", 10, 0)
    f.dot:SetColorTexture(0.96, 0.65, 0.14, 1.0)

    f.line1 = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.line1:SetPoint("TOPLEFT", f.dot, "TOPRIGHT", 8, 5)
    f.line1:SetPoint("RIGHT", -8, 0)
    f.line1:SetJustifyH("LEFT")

    f.line2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.line2:SetPoint("TOPLEFT", f.line1, "BOTTOMLEFT", 0, -2)
    f.line2:SetPoint("RIGHT", -8, 0)
    f.line2:SetJustifyH("LEFT")

    f:Hide()
    self.barkerBeacon = f
    return f
end

function FB:RefreshBarkerBeaconPill()
    if (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or (not self.barkingActive) or (self:GetSettings().showBarkerBeacon == false) then
        if self.barkerBeacon and self.barkerBeacon:IsShown() then self.barkerBeacon:Hide() end
        return
    end
    local f = self:EnsureBarkerBeaconPill()
    self:ApplyThemeBackdrop(f, "window")
    local _, bookCount = self:GetMyProfMaskAndBookCount()
    local _, _, _, city = self:GetPlayerLocation()
    local s = self:GetSettings()
    local feePlain = (s.feeMode == "TIPS" or (s.feeCopper or 0) <= 0) and "Tips" or self:FormatCopperPlain(s.feeCopper or 0)
    local p = self:GetDB().personal
    local rTxt = self:FormatRating(p.starSumCrafter, p.starCountCrafter)
    f.dot:SetColorTexture(0.12, 0.95, 0.55, 1.0)
    f.line1:SetText(str_format("|cff4cff88BARKING|r | |cff00aeff%s|r | |cfff5a623%s|r", tostring(city), tostring(feePlain)))
    f.line2:SetText(str_format("%d Recipes | Crafts: %d | %s", bookCount, math_floor(tonumber(p.craftsCompleted) or 0), tostring(rTxt)))
    f:Show()
end

-- ============================================================================
-- On-Demand Full Crafter Book Drawer (Zero Broadcast Spam!)
-- ============================================================================

function FB:EnsureBookDrawer()
    if self.bookDrawer then return self.bookDrawer end
    local f = CreateThemedFrame("Frame", "ForeverBarkerBookDrawer", UIParent)
    f:SetSize(440, 390)
    f:SetPoint("CENTER", UIParent, "CENTER", 220, 10)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverBarkerBookDrawer") end
    self:ApplyThemeBackdrop(f, "window")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 12, -12)

    local sBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    sBox:SetSize(220, 20)
    sBox:SetPoint("TOPLEFT", 16, -38)
    sBox:SetAutoFocus(false)
    sBox:SetScript("OnTextChanged", function(selfBox)
        if not f:IsShown() then return end
        local txt = selfBox:GetText() or ""
        if txt == FB.uiState.bookSearch then return end
        FB.uiState.bookSearch = txt
        FB.uiState.bookOffset = 0
        FB:RefreshBookDrawer()
    end)
    sBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)

    f.rows = {}
    for i = 1, BOOK_ROWS do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(412, 26)
        r:SetPoint("TOPLEFT", 14, -68 - (i - 1) * 28)
        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(r)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.02)

        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("TOPLEFT", 4, -2)
        r.name:SetWidth(330)
        r.name:SetJustifyH("LEFT")

        r.mats = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.mats:SetPoint("BOTTOMLEFT", 4, 2)
        r.mats:SetWidth(330)
        r.mats:SetJustifyH("LEFT")

        local req = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        req:SetSize(64, 20)
        req:SetPoint("RIGHT", -4, 0)
        req:SetText("Request")
        req:SetScript("OnClick", function()
            if r._recipe and FB.uiState.bookTarget then
                local seller = FB.liveSellers[str_lower(FB.uiState.bookTarget)]
                if seller then
                    FB:RequestCraft(seller, r._recipe.name, r._recipe.profKey)
                end
            end
        end)
        r.reqBtn = req
        r:Hide()
        f.rows[i] = r
    end

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.status:SetPoint("CENTER", 0, 0)

    f.nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.nextBtn:SetSize(56, 20)
    f.nextBtn:SetPoint("BOTTOMRIGHT", -12, 10)
    f.nextBtn:SetText("Next >")
    f.nextBtn:SetScript("OnClick", function()
        FB.uiState.bookOffset = FB.uiState.bookOffset + BOOK_ROWS
        FB:RefreshBookDrawer()
    end)

    f.prevBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.prevBtn:SetSize(56, 20)
    f.prevBtn:SetPoint("RIGHT", f.nextBtn, "LEFT", -6, 0)
    f.prevBtn:SetText("< Prev")
    f.prevBtn:SetScript("OnClick", function()
        FB.uiState.bookOffset = math_max(0, FB.uiState.bookOffset - BOOK_ROWS)
        FB:RefreshBookDrawer()
    end)

    f:Hide()
    self.bookDrawer = f
    return f
end

function FB:OpenBookDrawer(sellerName)
    local f = self:EnsureBookDrawer()
    self.uiState.bookTarget = sellerName
    self.uiState.bookSearch = ""
    self.uiState.bookOffset = 0
    f:Show()
    if f.Raise then f:Raise() end
    self:RequestSellerBook(sellerName, "")
    self:RefreshBookDrawer()
end

function FB:RefreshBookDrawer()
    local f = self.bookDrawer
    if not f or not f:IsShown() or not self.uiState.bookTarget then return end
    self:ApplyThemeBackdrop(f, "window")
    local target = self.uiState.bookTarget
    f.title:SetText("|cff00aeff" .. tostring(target) .. "|r |cfff5a623Craft Book|r")
    local book = self.remoteBooks[str_lower(target)]
    if not book or book.loading then
        for i = 1, BOOK_ROWS do f.rows[i]:Hide() end
        f.status:SetText("Querying " .. tostring(target) .. "'s profession book...")
        f.status:Show()
        return
    end

    local q = str_lower(str_gsub(tostring(self.uiState.bookSearch or ""), "^%s+", ""))
    local matches = {}
    for i = 1, #book.recipes do
        local rec = book.recipes[i]
        if q == "" or str_find(str_lower(tostring(rec.name or "")), q, 1, true) then
            tbl_insert(matches, rec)
        end
    end

    local total = #matches
    local maxOff = math_max(0, total - BOOK_ROWS)
    if self.uiState.bookOffset > maxOff then self.uiState.bookOffset = maxOff end
    local off = self.uiState.bookOffset

    for i = 1, BOOK_ROWS do
        local row = f.rows[i]
        local rec = matches[off + i]
        if rec then
            row._recipe = rec
            row.name:SetText("|cff00aeff" .. tostring(rec.name) .. "|r")
            row.mats:SetText((rec.mats and rec.mats ~= "") and ("Mats: " .. tostring(rec.mats)) or "Inspect in trade/whisper")
            row:Show()
        else
            row._recipe = nil
            row:Hide()
        end
    end
    if total == 0 then
        f.status:SetText("No recipes matched (crafter should open their Profession/Enchanting window once to scan!).")
        f.status:Show()
    else
        f.status:Hide()
    end
    f.prevBtn:SetEnabled(off > 0)
    f.nextBtn:SetEnabled(off < maxOff)
end

-- ============================================================================
-- Filtering & Sorting Helper (Shared Between Full Window & Native LFG Embed)
-- ============================================================================

local function BuildFilteredSellers()
    FB:GetLiveSellersSnapshot(rawSellersScratch)
    for i = #filtSellersScratch, 1, -1 do filtSellersScratch[i] = nil end
    local pf = FB.uiState.profFilter
    local q = str_lower(str_gsub(tostring(FB.uiState.searchText or ""), "^%s+", ""))

    for i = 1, #rawSellersScratch do
        local s = rawSellersScratch[i]
        local pass = true
        if pf == "FREE" then
            pass = (s.feeMode == "TIPS" or (s.feeCopper or 0) <= 0)
        elseif pf == "STAR4" then
            local avg = (s.starCount and s.starCount > 0) and (s.starSum / s.starCount) or 0
            pass = (avg >= 4.0)
        elseif pf ~= "ALL" and FB.Data and FB.Data.MaskHasProf then
            pass = FB.Data:MaskHasProf(s.profMask, pf)
        end

        if pass and q ~= "" then
            local profTxt = FB.Data and FB.Data:FormatProfMaskPlain(s.profMask) or ""
            local cdTxt = FB.Data and FB.Data:FormatCooldownMask(s.cdMask) or ""
            local blob = str_lower(tostring(s.name or "") .. " " .. tostring(s.city or "") .. " " .. tostring(s.subLabel or "") .. " " .. profTxt .. " " .. cdTxt)
            local hit = str_find(blob, q, 1, true) ~= nil
            -- Also check cached remote book recipes if already loaded!
            if not hit then
                local book = FB.remoteBooks[str_lower(s.name or "")]
                if book and type(book.recipes) == "table" then
                    for r = 1, #book.recipes do
                        if str_find(str_lower(tostring(book.recipes[r].name or "")), q, 1, true) then
                            hit = true
                            break
                        end
                    end
                end
            end
            if not hit then pass = false end
        end
        if pass then tbl_insert(filtSellersScratch, s) end
    end

    tbl_sort(filtSellersScratch, function(a, b)
        local ra = (a.starCount and a.starCount > 0) and (a.starSum / a.starCount) or 0
        local rb = (b.starCount and b.starCount > 0) and (b.starSum / b.starCount) or 0
        if ra ~= rb then return ra > rb end
        return (a.bookCount or 0) > (b.bookCount or 0)
    end)
    return filtSellersScratch
end

-- ============================================================================
-- Main Marketplace Window (/fb /foreverbarker)
-- ============================================================================

local function CreateCheckbox(parent, x, y, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    txt:SetText(label)
    cb:SetScript("OnClick", function(selfCb) onClick(selfCb:GetChecked() == true) end)
    return cb
end

function FB:RefreshMarketRows()
    local f = self.mainFrame
    if not f or not f:IsShown() or self.uiState.activeTab ~= "market" then return end

    local list = BuildFilteredSellers()
    local total = #list
    local maxOff = math_max(0, total - ROW_COUNT)
    if self.uiState.scrollOffset > maxOff then self.uiState.scrollOffset = maxOff end
    if self.uiState.scrollOffset < 0 then self.uiState.scrollOffset = 0 end
    local off = self.uiState.scrollOffset

    for i = 1, ROW_COUNT do
        local row = f.mktRows[i]
        local s = list[off + i]
        if s then
            row._seller = s
            local autoTag = s.autoAccept and " |cff4cff88[Auto]|r" or ""
            row.crafterText:SetText(ColorName(s.name, s.classFile) .. autoTag)
            local profTxt = self.Data and self.Data:FormatProfMask(s.profMask) or "Crafter"
            local cdTxt = self.Data and self.Data:FormatCooldownMask(s.cdMask) or ""
            if cdTxt ~= "" then
                row.profText:SetText(profTxt .. " |cffffd100[" .. cdTxt .. "]|r")
            else
                row.profText:SetText(profTxt .. str_format(" |cff8aa2bc(%d)|r", s.bookCount or 0))
            end
            row.cityText:SetText("|cff00aeff" .. tostring(s.city or "City") .. "|r")
            local matsTag = (s.matsMode == "MY_MATS") and " |cff4cff88(Mats Avail)|r" or ""
            row.feeText:SetText(self:FormatFeeLabel(s.feeMode, s.feeCopper) .. matsTag)
            local rTxt = self:FormatRating(s.starSum, s.starCount)
            row.rateText:SetText(rTxt)
            row.invBtn:SetEnabled(not s.isSelf)
            row.invBtn:SetText(s.isSelf and "You" or "Invite")
            row:Show()
        else
            row._seller = nil
            row:Hide()
        end
    end

    if total == 0 then
        f.emptyText:SetText("No matching crafters barking online right now.\nListening on hidden channel |cff00aeff" .. tostring(self:GetFactionChannelName()) .. "|r.\nOpen your Profession/Enchanting window once to auto-scan your recipes, then click |cff4cff88Open for Business|r!")
        f.emptyText:Show()
    else
        f.emptyText:Hide()
    end
    f.scrollLabel:SetText(str_format("Showing %d-%d of %d live crafter(s)", total > 0 and (off + 1) or 0, math_min(total, off + ROW_COUNT), total))
    f.prevBtn:SetEnabled(off > 0)
    f.nextBtn:SetEnabled(off < maxOff)
end

function FB:RefreshSellerPanel()
    local f = self.mainFrame
    if not f or not f.sellerCtrl then return end
    local c = f.sellerCtrl
    local s = self:GetSettings()
    c.barkBtn:SetText(self.barkingActive and "|cffff6b6bClose Shop (Stop Barking)|r" or "|cff4cff88Open for Business (Start Barking)|r")
    local profMask, bookCount = self:GetMyProfMaskAndBookCount()
    local cdMask = self:GetReadyCooldownsMask()
    local cdTxt = self.Data and self.Data:FormatCooldownMask(cdMask) or ""
    c.scanInfo:SetText(str_format(
        "Scanned Books: |cff00aeff%d recipes|r (%s)  |  Ready CDs: |cffffd100%s|r",
        bookCount,
        self.Data and self.Data:FormatProfMaskPlain(profMask) or "Open a profession window to scan",
        cdTxt ~= "" and cdTxt or "None ready"
    ))
    c.rateStatus:SetText("Rate: " .. self:FormatFeeLabel(s.feeMode, s.feeCopper) .. "  |  Mats: " .. (s.matsMode == "MY_MATS" and "|cff4cff88My Mats Available|r" or "|cff9bb3ccYour Mats|r"))
    local g = math_floor((s.feeCopper or 0) / 10000)
    local sv = math_floor(((s.feeCopper or 0) % 10000) / 100)
    if not c.goldEdit:HasFocus() then c.goldEdit:SetText(tostring(g)) end
    if not c.silverEdit:HasFocus() then c.silverEdit:SetText(tostring(sv)) end

    c.cbAutoAccept:SetChecked(s.autoAcceptInCity == true)
    c.cbAllowNew:SetChecked(s.allowNewBuyers == true)
    c.cbLFGTab:SetChecked(s.showGroupFinderTab == true)
    c.cbBeacon:SetChecked(s.showBarkerBeacon ~= false)
    c.cbSeparate:SetChecked(s.separateMinimapIcon == true)
    local ms = tonumber(s.minBuyerRating) or 0
    c.minStarBtn:SetText(ms > 0 and str_format("Min Buyer Rating: %.1f+ Stars", ms) or "Min Buyer Rating: Any")
    c.themeBtn:SetText(self:GetActiveTheme() == "navy" and "Theme: IllusoryBias Navy & Gold" or "Theme: Standard WoW")
end

function FB:RefreshMainUI()
    local f = self.mainFrame
    if not f or not f:IsShown() then return end
    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.mktPanel, "panel")
    self:ApplyThemeBackdrop(f.sellerPanel, "panel")

    local _, bookCount = self:GetMyProfMaskAndBookCount()
    local _, _, _, city = self:GetPlayerLocation()
    f.statusBar:SetText(str_format(
        "Location: |cff00aeff%s|r  |  Your Scanned Recipes: |cfff5a623%d|r  |  Shop: %s",
        tostring(city), bookCount, self.barkingActive and "|cff4cff88OPEN FOR BUSINESS|r" or "|cff9bb3ccClosed|r"
    ))
    if self.uiState.activeTab == "seller" then
        f.mktPanel:Hide()
        f.sellerPanel:Show()
        self:RefreshSellerPanel()
    else
        f.sellerPanel:Hide()
        f.mktPanel:Show()
        self:RefreshMarketRows()
    end
end

function FB:EnsureMainFrame()
    if self.mainFrame then return self.mainFrame end
    local f = CreateThemedFrame("Frame", "ForeverBarkerMainFrame", UIParent)
    f:SetSize(704, 484)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverBarkerMainFrame") end

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", 12, -10)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("|cff00aeffForeverBarker|r |cfff5a623Crafter & Enchanter Marketplace|r |cff8aa2bc(v" .. self.VERSION .. ")|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    f.statusBar = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.statusBar:SetPoint("TOPLEFT", 14, -40)

    local tabMkt = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabMkt:SetSize(148, 24)
    tabMkt:SetPoint("TOPLEFT", 14, -58)
    tabMkt:SetText("Live Crafter Market")
    tabMkt:SetScript("OnClick", function() FB.uiState.activeTab = "market"; FB:RefreshMainUI() end)

    local tabSel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabSel:SetSize(148, 24)
    tabSel:SetPoint("LEFT", tabMkt, "RIGHT", 8, 0)
    tabSel:SetText("Barker & Settings")
    tabSel:SetScript("OnClick", function() FB.uiState.activeTab = "seller"; FB:RefreshMainUI() end)

    local tabStats = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabStats:SetSize(148, 24)
    tabStats:SetPoint("LEFT", tabSel, "RIGHT", 8, 0)
    tabStats:SetText("Top-100 & Graphs")
    tabStats:SetScript("OnClick", function() if FB.ToggleStatsUI then FB:ToggleStatsUI() end end)

    -- PANEL 1: Live Marketplace
    local mktPanel = CreateThemedFrame("Frame", nil, f)
    mktPanel:SetPoint("TOPLEFT", 12, -88)
    mktPanel:SetPoint("BOTTOMRIGHT", -12, 12)
    f.mktPanel = mktPanel

    local sLbl = mktPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sLbl:SetPoint("TOPLEFT", 10, -12)
    sLbl:SetText("Search:")

    local sBox = CreateFrame("EditBox", nil, mktPanel, "InputBoxTemplate")
    sBox:SetSize(134, 20)
    sBox:SetPoint("LEFT", sLbl, "RIGHT", 6, 0)
    sBox:SetAutoFocus(false)
    sBox:SetScript("OnTextChanged", function(selfBox)
        if not FB.mainFrame or not FB.mainFrame:IsShown() then return end
        local txt = selfBox:GetText() or ""
        if txt == FB.uiState.searchText then return end
        FB.uiState.searchText = txt
        FB.uiState.scrollOffset = 0
        FB:RefreshMarketRows()
    end)
    sBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)

    local pills = {
        { id = "ALL",            lbl = "All",   w = 32 },
        { id = "ENCHANTING",     lbl = "Ench",  w = 40 },
        { id = "ALCHEMY",        lbl = "Alch",  w = 40 },
        { id = "BLACKSMITHING",  lbl = "BS",    w = 30 },
        { id = "TAILORING",      lbl = "Tail",  w = 36 },
        { id = "LEATHERWORKING", lbl = "LW",    w = 32 },
        { id = "ENGINEERING",    lbl = "Eng",   w = 36 },
        { id = "COOKING",        lbl = "Cook",  w = 40 },
        { id = "FREE",           lbl = "Tips",  w = 38 },
        { id = "STAR4",          lbl = "4+",    w = 36 },
    }
    local px = 196
    for _, pl in ipairs(pills) do
        local b = CreateFrame("Button", nil, mktPanel, "UIPanelButtonTemplate")
        b:SetSize(pl.w, 20)
        b:SetPoint("TOPLEFT", px, -8)
        b:SetText(pl.lbl)
        b:SetScript("OnClick", function()
            FB.uiState.profFilter = pl.id
            FB.uiState.scrollOffset = 0
            FB:RefreshMarketRows()
        end)
        px = px + pl.w + 3
    end

    local function addH(x, t)
        local fs = mktPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", x, -36)
        fs:SetText("|cfff5a623" .. t .. "|r")
    end
    addH(10, "Crafter")
    addH(128, "Professions & Ready CDs")
    addH(304, "City")
    addH(392, "Rate")
    addH(478, "Rating")
    addH(556, "Actions")

    f.mktRows = {}
    for i = 1, ROW_COUNT do
        local row = CreateFrame("Frame", nil, mktPanel)
        row:SetSize(660, 28)
        row:SetPoint("TOPLEFT", 10, -54 - (i - 1) * 30)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(row)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.02)

        row.crafterText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.crafterText:SetPoint("LEFT", 2, 0)
        row.crafterText:SetWidth(114)
        row.crafterText:SetJustifyH("LEFT")

        row.profText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.profText:SetPoint("LEFT", 118, 0)
        row.profText:SetWidth(174)
        row.profText:SetJustifyH("LEFT")

        row.cityText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.cityText:SetPoint("LEFT", 294, 0)
        row.cityText:SetWidth(86)
        row.cityText:SetJustifyH("LEFT")

        row.feeText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.feeText:SetPoint("LEFT", 382, 0)
        row.feeText:SetWidth(84)
        row.feeText:SetJustifyH("LEFT")

        row.rateText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.rateText:SetPoint("LEFT", 468, 0)
        row.rateText:SetWidth(70)
        row.rateText:SetJustifyH("LEFT")

        local invBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        invBtn:SetSize(46, 20)
        invBtn:SetPoint("RIGHT", -2, 0)
        invBtn:SetText("Invite")
        invBtn:SetScript("OnClick", function()
            if row._seller then
                FB:RequestCraft(row._seller, FB.uiState.searchText ~= "" and FB.uiState.searchText or "Craft Service")
            end
        end)
        row.invBtn = invBtn

        local bookBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        bookBtn:SetSize(42, 20)
        bookBtn:SetPoint("RIGHT", invBtn, "LEFT", -3, 0)
        bookBtn:SetText("Book")
        bookBtn:SetScript("OnClick", function()
            if row._seller then FB:OpenBookDrawer(row._seller.name) end
        end)

        local pinBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        pinBtn:SetSize(34, 20)
        pinBtn:SetPoint("RIGHT", bookBtn, "LEFT", -3, 0)
        pinBtn:SetText("Pin")
        pinBtn:SetScript("OnClick", function()
            if row._seller then FB:PinCrafter(row._seller) end
        end)

        row:Hide()
        f.mktRows[i] = row
    end

    f.emptyText = mktPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.emptyText:SetPoint("CENTER", 0, -4)
    f.emptyText:SetWidth(540)
    f.emptyText:SetJustifyH("CENTER")

    mktPanel:EnableMouseWheel(true)
    mktPanel:SetScript("OnMouseWheel", function(_, d) FB.uiState.scrollOffset = FB.uiState.scrollOffset - d; FB:RefreshMarketRows() end)

    f.scrollLabel = mktPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.scrollLabel:SetPoint("BOTTOMLEFT", 10, 8)

    f.nextBtn = CreateFrame("Button", nil, mktPanel, "UIPanelButtonTemplate")
    f.nextBtn:SetSize(56, 20)
    f.nextBtn:SetPoint("BOTTOMRIGHT", -10, 6)
    f.nextBtn:SetText("Next >")
    f.nextBtn:SetScript("OnClick", function() FB.uiState.scrollOffset = FB.uiState.scrollOffset + ROW_COUNT; FB:RefreshMarketRows() end)

    f.prevBtn = CreateFrame("Button", nil, mktPanel, "UIPanelButtonTemplate")
    f.prevBtn:SetSize(56, 20)
    f.prevBtn:SetPoint("RIGHT", f.nextBtn, "LEFT", -6, 0)
    f.prevBtn:SetText("< Prev")
    f.prevBtn:SetScript("OnClick", function() FB.uiState.scrollOffset = FB.uiState.scrollOffset - ROW_COUNT; FB:RefreshMarketRows() end)

    -- PANEL 2: Barker & Settings
    local sellerPanel = CreateThemedFrame("Frame", nil, f)
    sellerPanel:SetPoint("TOPLEFT", 12, -88)
    sellerPanel:SetPoint("BOTTOMRIGHT", -12, 12)
    sellerPanel:Hide()
    f.sellerPanel = sellerPanel

    local c = {}
    f.sellerCtrl = c

    c.barkBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    c.barkBtn:SetSize(250, 26)
    c.barkBtn:SetPoint("TOPLEFT", 12, -12)
    c.barkBtn:SetScript("OnClick", function() FB:ToggleBarking(); FB:RefreshMainUI() end)

    local myBookBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    myBookBtn:SetSize(140, 24)
    myBookBtn:SetPoint("LEFT", c.barkBtn, "RIGHT", 12, 0)
    myBookBtn:SetText("View My Scanned Book")
    myBookBtn:SetScript("OnClick", function() FB:OpenBookDrawer(FB:GetPlayerName()) end)

    c.scanInfo = sellerPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.scanInfo:SetPoint("TOPLEFT", 14, -46)

    local btnTips = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    btnTips:SetSize(112, 22)
    btnTips:SetPoint("TOPLEFT", 12, -68)
    btnTips:SetText("Free / Tips")
    btnTips:SetScript("OnClick", function()
        local s = FB:GetSettings()
        s.feeMode = "TIPS"; s.feeCopper = 0
        if FB.barkingActive then FB:SendBarkerBeacon() end
        FB:RefreshMainUI()
    end)

    local btnFlat = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    btnFlat:SetSize(96, 22)
    btnFlat:SetPoint("LEFT", btnTips, "RIGHT", 6, 0)
    btnFlat:SetText("Flat Craft Fee")
    btnFlat:SetScript("OnClick", function()
        local s = FB:GetSettings()
        s.feeMode = "FLAT"
        if (s.feeCopper or 0) <= 0 then s.feeCopper = 10000 end
        if FB.barkingActive then FB:SendBarkerBeacon() end
        FB:RefreshMainUI()
    end)

    local btnMats = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    btnMats:SetSize(124, 22)
    btnMats:SetPoint("LEFT", btnFlat, "RIGHT", 6, 0)
    btnMats:SetText("Toggle Your/My Mats")
    btnMats:SetScript("OnClick", function()
        local s = FB:GetSettings()
        s.matsMode = (s.matsMode == "MY_MATS") and "YOUR_MATS" or "MY_MATS"
        if FB.barkingActive then FB:SendBarkerBeacon() end
        FB:RefreshMainUI()
    end)

    c.goldEdit = CreateFrame("EditBox", nil, sellerPanel, "InputBoxTemplate")
    c.goldEdit:SetSize(40, 20)
    c.goldEdit:SetPoint("LEFT", btnMats, "RIGHT", 14, 0)
    c.goldEdit:SetNumeric(true); c.goldEdit:SetMaxLetters(4); c.goldEdit:SetAutoFocus(false)

    local gL = sellerPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    gL:SetPoint("LEFT", c.goldEdit, "RIGHT", 3, 0); gL:SetText("|cffffd100g|r")

    c.silverEdit = CreateFrame("EditBox", nil, sellerPanel, "InputBoxTemplate")
    c.silverEdit:SetSize(32, 20)
    c.silverEdit:SetPoint("LEFT", gL, "RIGHT", 8, 0)
    c.silverEdit:SetNumeric(true); c.silverEdit:SetMaxLetters(2); c.silverEdit:SetAutoFocus(false)

    local sL = sellerPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sL:SetPoint("LEFT", c.silverEdit, "RIGHT", 3, 0); sL:SetText("|cffc7c7cfs|r")

    local applyBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    applyBtn:SetSize(74, 22)
    applyBtn:SetPoint("LEFT", sL, "RIGHT", 8, 0)
    applyBtn:SetText("Apply")
    applyBtn:SetScript("OnClick", function()
        local s = FB:GetSettings()
        local g = math_max(0, math_floor(tonumber(c.goldEdit:GetText()) or 0))
        local sv = math_min(99, math_max(0, math_floor(tonumber(c.silverEdit:GetText()) or 0)))
        s.feeCopper = g * 10000 + sv * 100
        s.feeMode = (s.feeCopper > 0) and "FLAT" or "TIPS"
        c.goldEdit:ClearFocus(); c.silverEdit:ClearFocus()
        if FB.barkingActive then FB:SendBarkerBeacon() end
        FB:RefreshMainUI()
    end)

    c.rateStatus = sellerPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.rateStatus:SetPoint("TOPLEFT", 14, -98)

    c.cbAutoAccept = CreateCheckbox(sellerPanel, 10, -122, "Auto-Accept Verified Buyer Invites in City/Inn ONLY (15s nonce)", function(v)
        FB:GetSettings().autoAcceptInCity = v
        if FB.barkingActive then FB:SendBarkerBeacon() end
    end)
    c.cbAllowNew = CreateCheckbox(sellerPanel, 10, -148, "Allow New Buyers (0 Stars) When Min-Star Filter Is Active", function(v)
        FB:GetSettings().allowNewBuyers = v
    end)
    c.cbLFGTab = CreateCheckbox(sellerPanel, 10, -174, "Show Stacked Group Finder Side Tab & Native Embed", function(v)
        FB:GetSettings().showGroupFinderTab = v
        FB:RefreshGroupFinderTab()
    end)
    c.cbBeacon = CreateCheckbox(sellerPanel, 10, -200, "Show On-Screen Live Barker Status Pill", function(v)
        FB:GetSettings().showBarkerBeacon = v
        FB:RefreshBarkerBeaconPill()
    end)
    c.cbSeparate = CreateCheckbox(sellerPanel, 370, -200, "Keep Separate Minimap Icon", function(v)
        local db = FB:GetDB()
        db.settings.separateMinimapIcon = v; db.separateMinimapIcon = v
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
    end)

    c.minStarBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    c.minStarBtn:SetSize(210, 24)
    c.minStarBtn:SetPoint("TOPLEFT", 12, -234)
    c.minStarBtn:SetScript("OnClick", function()
        local s = FB:GetSettings()
        local cur = tonumber(s.minBuyerRating) or 0
        s.minBuyerRating = (cur < 3.5) and 3.5 or ((cur < 4.0) and 4.0 or ((cur < 4.5) and 4.5 or 0))
        FB:RefreshSellerPanel()
    end)

    c.themeBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    c.themeBtn:SetSize(230, 24)
    c.themeBtn:SetPoint("LEFT", c.minStarBtn, "RIGHT", 12, 0)
    c.themeBtn:SetScript("OnClick", function()
        local s = FB:GetSettings()
        s.theme = (s.theme == "wow") and "navy" or "wow"
        FB:RefreshMainUI()
        FB:RefreshLFGEmbedPanel()
        FB:RefreshBarkerBeaconPill()
        if FB.RefreshStatsUI then FB:RefreshStatsUI() end
    end)

    f:Hide()
    self.mainFrame = f
    return f
end

function FB:ToggleMainUI(tab)
    local f = self:EnsureMainFrame()
    if tab then self.uiState.activeTab = tab end
    if f:IsShown() and not tab then f:Hide(); return end
    f:Show()
    if f.Raise then f:Raise() end
    self:RefreshMainUI()
end

-- ============================================================================
-- Zero-Overlap Stacked LFG Side Tab (BELOW ForeverPort!) + Direct Native Embed
-- Shared _G.IllusoryBiasLFGSideTabs ordered layout (immune to load order!)
-- ============================================================================

local function RegisterAndLayoutLFGSideTab(id, order, parent, tab)
    _G.IllusoryBiasLFGSideTabs = _G.IllusoryBiasLFGSideTabs or {}
    _G.IllusoryBiasLFGSideTabs[id] = { id = id, order = order, parent = parent, tab = tab }

    _G.IllusoryBiasLayoutLFGSideTabs = function(lfgParent)
        local p = lfgParent or _G.LFGParentFrame
        if not p or (InCombatLockdown and InCombatLockdown()) then return end
        local reg = _G.IllusoryBiasLFGSideTabs
        if type(reg) ~= "table" then return end

        local ownSet = {}
        local ordered = {}
        for _, rec in pairs(reg) do
            if type(rec) == "table" and rec.tab then
                ownSet[rec.tab] = true
                if rec.tab.IsShown and rec.tab:IsShown() then
                    tbl_insert(ordered, rec)
                end
            end
        end
        tbl_sort(ordered, function(a, b)
            if (a.order or 50) ~= (b.order or 50) then
                return (a.order or 50) < (b.order or 50)
            end
            return tostring(a.id or "") < tostring(b.id or "")
        end)

        local lowest = nil
        local lowestBottom = nil
        local pRight = p.GetRight and p:GetRight() or nil
        local function consider(c)
            if type(c) ~= "table" or ownSet[c] then return end
            if not (c.IsShown and c:IsShown()) then return end
            local b = c.GetBottom and c:GetBottom() or nil
            local l = c.GetLeft and c:GetLeft() or nil
            if not b then return end
            if pRight and l and l < (pRight - 40) then return end
            if lowestBottom == nil or b < lowestBottom then
                lowestBottom = b
                lowest = c
            end
        end

        local nativeCandidates = {
            _G.LFGParentFrameTab1, _G.LFGParentFrameTab2, _G.LFGParentFrameTab3,
            p.Tab1, p.Tab2, p.Tab3, p.BrowseTab, p.CreateTab,
            _G.LFGBrowseFrameTab, _G.LFGListingFrameTab,
        }
        for i = 1, #nativeCandidates do consider(nativeCandidates[i]) end
        if p.GetChildren then
            local kids = { p:GetChildren() }
            for i = 1, #kids do
                local k = kids[i]
                if not ownSet[k] and k.IsShown and k:IsShown() then
                    local w = k.GetWidth and k:GetWidth() or 999
                    local h = k.GetHeight and k:GetHeight() or 999
                    if w >= 24 and w <= 62 and h >= 24 and h <= 64 then
                        consider(k)
                    end
                end
            end
        end

        local prevAnchor = lowest
        for i = 1, #ordered do
            local t = ordered[i].tab
            t:ClearAllPoints()
            if prevAnchor then
                t:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, -6)
            else
                t:SetPoint("TOPLEFT", p, "TOPRIGHT", -2, -162 - ((i - 1) * 42))
            end
            prevAnchor = t
        end
    end

    _G.IllusoryBiasLayoutLFGSideTabs(parent)
end

local function PositionBarkerLFGSideTab(parent, tab)
    if not parent or not tab then return end
    RegisterAndLayoutLFGSideTab("ForeverBarker", 2, parent, tab)
end

function FB:HideLFGEmbedPanel()
    if self.lfgEmbedPanel and self.lfgEmbedPanel:IsShown() then self.lfgEmbedPanel:Hide() end
    if self.lfgSideTab and self.lfgSideTab.activeGlow then self.lfgSideTab.activeGlow:Hide() end
end

function FB:EnsureLFGEmbedPanel()
    if self.lfgEmbedPanel then return self.lfgEmbedPanel end
    local parent = _G.LFGParentFrame
    if not parent then return nil end

    local anchor = (_G.LFGListingFrame and _G.LFGListingFrame.Inset)
        or (_G.LFGBrowseFrame and _G.LFGBrowseFrame.Inset)
        or parent.Inset
    local p = CreateThemedFrame("Frame", "ForeverBarkerLFGEmbedPanel", parent)
    p:SetFrameStrata("HIGH")
    p:SetFrameLevel(((anchor and anchor.GetFrameLevel and anchor:GetFrameLevel()) or 10) + 42)
    p:EnableMouse(true)
    p:ClearAllPoints()
    if anchor then
        p:SetPoint("TOPLEFT", anchor, "TOPLEFT", 2, -6)
        p:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -1, 3)
    else
        p:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, -64)
        p:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -10, 32)
    end
    self:ApplyThemeBackdrop(p, "window")

    local ic = p:CreateTexture(nil, "ARTWORK")
    ic:SetSize(20, 20); ic:SetPoint("TOPLEFT", 8, -8); ic:SetTexture(ICON_PATH)

    local hdr = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetPoint("LEFT", ic, "RIGHT", 6, 0)
    hdr:SetText("|cff00aeffForeverBarker|r |cfff5a623Crafter Market|r")

    local closeBtn = CreateFrame("Button", nil, p, "UIPanelCloseButton")
    closeBtn:SetSize(22, 22); closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() FB:HideLFGEmbedPanel() end)

    local btnBark = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    btnBark:SetSize(102, 20); btnBark:SetPoint("TOPLEFT", 8, -34)
    btnBark:SetScript("OnClick", function() FB:ToggleBarking(); FB:RefreshLFGEmbedPanel() end)
    p.btnBark = btnBark

    local btnStats = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    btnStats:SetSize(76, 20); btnStats:SetPoint("LEFT", btnBark, "RIGHT", 4, 0)
    btnStats:SetText("Top-100")
    btnStats:SetScript("OnClick", function() if FB.ToggleStatsUI then FB:ToggleStatsUI() end end)

    local btnFull = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    btnFull:SetSize(84, 20); btnFull:SetPoint("LEFT", btnStats, "RIGHT", 4, 0)
    btnFull:SetText("Full Market")
    btnFull:SetScript("OnClick", function() FB:HideLFGEmbedPanel(); FB:ToggleMainUI("market") end)

    local sBox = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    sBox:SetSize(140, 18); sBox:SetPoint("TOPLEFT", 12, -60); sBox:SetAutoFocus(false)
    sBox:SetScript("OnTextChanged", function(selfBox)
        if not p:IsShown() then return end
        local txt = selfBox:GetText() or ""
        if txt == FB.uiState.searchText then return end
        FB.uiState.searchText = txt; FB.uiState.scrollOffset = 0
        FB:RefreshLFGEmbedPanel()
    end)
    sBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)

    p.rows = {}
    for i = 1, LFG_ROWS do
        local r = CreateFrame("Frame", nil, p)
        r:SetPoint("TOPLEFT", 8, -86 - (i - 1) * 38)
        r:SetPoint("TOPRIGHT", -8, -86 - (i - 1) * 38)
        r:SetHeight(35)
        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(r)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.06 or 0.025)

        r.line1 = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.line1:SetPoint("TOPLEFT", 4, -2); r.line1:SetPoint("RIGHT", -96, 0); r.line1:SetJustifyH("LEFT")

        r.line2 = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.line2:SetPoint("BOTTOMLEFT", 4, 2); r.line2:SetPoint("RIGHT", -96, 0); r.line2:SetJustifyH("LEFT")

        local inv = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        inv:SetSize(44, 20); inv:SetPoint("RIGHT", -2, 0); inv:SetText("Inv")
        inv:SetScript("OnClick", function() if r._seller then FB:RequestCraft(r._seller) end end)
        r.invBtn = inv

        local bk = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        bk:SetSize(42, 20); bk:SetPoint("RIGHT", inv, "LEFT", -3, 0); bk:SetText("Book")
        bk:SetScript("OnClick", function() if r._seller then FB:OpenBookDrawer(r._seller.name) end end)

        r:Hide()
        p.rows[i] = r
    end

    p.emptyLbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.emptyLbl:SetPoint("CENTER", 0, -10); p.emptyLbl:SetWidth(270); p.emptyLbl:SetJustifyH("CENTER")

    p:Hide()
    self.lfgEmbedPanel = p
    _G.ForeverBarkerLFGEmbedPanel = p
    return p
end

function FB:RefreshLFGEmbedPanel()
    local p = self.lfgEmbedPanel
    if not p or not p:IsShown() then return end
    self:ApplyThemeBackdrop(p, "window")
    p.btnBark:SetText(self.barkingActive and "|cffff6b6bClose Shop|r" or "|cff4cff88Open Shop|r")
    local list = BuildFilteredSellers()
    for i = 1, LFG_ROWS do
        local row = p.rows[i]
        local s = list[i]
        if s then
            row._seller = s
            local rTxt = self:FormatRating(s.starSum, s.starCount)
            row.line1:SetText(ColorName(s.name, s.classFile) .. " | |cff00aeff" .. tostring(s.city) .. "|r | " .. rTxt)
            local profTxt = self.Data and self.Data:FormatProfMask(s.profMask) or "Crafter"
            row.line2:SetText(profTxt .. " | " .. self:FormatFeeLabel(s.feeMode, s.feeCopper))
            row.invBtn:SetEnabled(not s.isSelf)
            row:Show()
        else
            row._seller = nil
            row:Hide()
        end
    end
    if #list == 0 then
        p.emptyLbl:SetText("No crafters barking online yet.\nOpen your Profession window & click |cff4cff88Open Shop|r!")
        p.emptyLbl:Show()
    else
        p.emptyLbl:Hide()
    end
end

function FB:ToggleLFGEmbeddedView()
    if InCombatLockdown and InCombatLockdown() then self:ToggleMainUI("market"); return end
    local parent = _G.LFGParentFrame
    if not parent or not parent:IsShown() then self:ToggleMainUI("market"); return end
    local p = self:EnsureLFGEmbedPanel()
    if not p then self:ToggleMainUI("market"); return end
    if p:IsShown() then self:HideLFGEmbedPanel(); return end
    -- Cleanly hide ForeverPort's LFG embed if open (zero overlap!)
    if type(_G.ForeverPort) == "table" and type(_G.ForeverPort.HideLFGEmbedPanel) == "function" then
        pcall(_G.ForeverPort.HideLFGEmbedPanel, _G.ForeverPort)
    end
    p:Show()
    if p.Raise then p:Raise() end
    if self.lfgSideTab and self.lfgSideTab.activeGlow then self.lfgSideTab.activeGlow:Show() end
    self:RefreshLFGEmbedPanel()
end

function FB:RefreshGroupFinderTab()
    if InCombatLockdown and InCombatLockdown() then return end
    local parent = _G.LFGParentFrame
    if not parent then return end

    local showTab = self:GetSettings().showGroupFinderTab == true
    if not self.lfgSideTab then
        local tab = CreateThemedFrame("Button", "ForeverBarkerGroupFinderTab", parent)
        tab:SetSize(36, 36)
        tab:SetFrameStrata("HIGH")
        tab:SetToplevel(true)
        self:ApplyThemeBackdrop(tab, "panel")

        local tex = tab:CreateTexture(nil, "ARTWORK")
        tex:SetSize(24, 24); tex:SetPoint("CENTER", 0, 0); tex:SetTexture(ICON_PATH)

        local glow = tab:CreateTexture(nil, "OVERLAY")
        glow:SetAllPoints(tab); glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        glow:SetBlendMode("ADD"); glow:Hide()
        tab.activeGlow = glow

        tab:SetScript("OnClick", function() FB:ToggleLFGEmbeddedView() end)
        tab:SetScript("OnEnter", function(selfTab)
            if not GameTooltip then return end
            GameTooltip:SetOwner(selfTab, "ANCHOR_RIGHT")
            GameTooltip:AddLine("|cff00aeffForeverBarker|r |cfff5a623Crafter Marketplace|r")
            GameTooltip:AddLine("Click to browse Enchanters, Master Crafters & Ready Cooldowns inside Looking For Group!", 0.85, 0.92, 1.0, true)
            GameTooltip:Show()
        end)
        tab:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        if parent.HookScript then
            parent:HookScript("OnShow", function()
                if not (InCombatLockdown and InCombatLockdown()) and FB:GetSettings().showGroupFinderTab then
                    PositionBarkerLFGSideTab(parent, tab)
                    tab:Show()
                    if C_Timer and C_Timer.After then
                        C_Timer.After(0.05, function()
                            if parent:IsShown() and FB:GetSettings().showGroupFinderTab then
                                PositionBarkerLFGSideTab(parent, tab)
                            end
                        end)
                    end
                end
            end)
            parent:HookScript("OnHide", function() FB:HideLFGEmbedPanel() end)
        end
        local nativeTabs = { _G.LFGParentFrameTab1, _G.LFGParentFrameTab2, parent.Tab1, parent.Tab2, _G.LFGBrowseFrame, _G.LFGListingFrame }
        for i = 1, #nativeTabs do
            local nt = nativeTabs[i]
            if type(nt) == "table" and nt.HookScript then
                pcall(nt.HookScript, nt, "OnClick", function() FB:HideLFGEmbedPanel() end)
                pcall(nt.HookScript, nt, "OnShow", function() FB:HideLFGEmbedPanel() end)
            end
        end
        self.lfgSideTab = tab
        _G.ForeverBarkerLFGSideTab = tab
    end

    if showTab then self.lfgSideTab:Show() else self.lfgSideTab:Hide(); self:HideLFGEmbedPanel() end
    PositionBarkerLFGSideTab(parent, self.lfgSideTab)
end

-- ============================================================================
-- Standalone Minimap Button (3-Tier IllusoryBiasHub Governed, Zero-CPU Drag)
-- ============================================================================

local function PosMinimap(btn, deg)
    if not btn or not Minimap then return end
    local rad = math_rad(tonumber(deg) or 155)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math_cos(rad) * 80, math_sin(rad) * 80)
end

function FB:EnsureStandaloneMinimapButton()
    if self.minimapBtn then return self.minimapBtn end
    if not Minimap then return nil end
    local btn = CreateFrame("Button", "ForeverBarkerMinimapButton", Minimap)
    btn:SetSize(32, 32); btn:SetFrameStrata("MEDIUM"); btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local ov = btn:CreateTexture(nil, "OVERLAY")
    ov:SetSize(53, 53); ov:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); ov:SetPoint("TOPLEFT")

    local ic = btn:CreateTexture(nil, "BACKGROUND")
    ic:SetSize(20, 20); ic:SetPoint("CENTER", 0, 1); ic:SetTexture(ICON_PATH); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function(selfBtn)
        selfBtn:SetScript("OnUpdate", function(b)
            if not Minimap then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local sc = Minimap:GetEffectiveScale()
            if not mx or not my or not cx or not cy or not sc or sc == 0 then return end
            local deg = math_deg(math_atan2((cy / sc) - my, (cx / sc) - mx))
            local db = FB:GetDB()
            db.settings.minimapAngle = deg; db.minimapAngle = deg
            PosMinimap(b, deg)
        end)
    end)
    btn:SetScript("OnDragStop", function(selfBtn) selfBtn:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnClick", function(_, b)
        if b == "RightButton" and FB.ToggleStatsUI then FB:ToggleStatsUI() else FB:ToggleMainUI() end
    end)
    btn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff00aeffForeverBarker|r |cfff5a623Crafter Marketplace|r")
        GameTooltip:AddLine("Left-Click: Marketplace  |  Right-Click: Top-100 & Graphs  |  Drag: Move", 0.85, 0.92, 1.0)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    self.minimapBtn = btn
    return btn
end

function FB:ShowStandaloneMinimapButton()
    if self.IS_WOWENGINE_HOST then self:HideStandaloneMinimapButton(); return end
    if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.ShouldAddonShowOwnMinimapButton) == "function" then
        if not _G.IllusoryBiasHub:ShouldAddonShowOwnMinimapButton("ForeverBarker") then
            self:HideStandaloneMinimapButton(); return
        end
    end
    local btn = self:EnsureStandaloneMinimapButton()
    if btn then PosMinimap(btn, self:GetSettings().minimapAngle or 155); btn:Show() end
end

function FB:HideStandaloneMinimapButton()
    if self.minimapBtn and self.minimapBtn.Hide then self.minimapBtn:Hide() end
end

-- ============================================================================
-- UI Listeners, Compartment, Slash Commands (/fb, /foreverbarker) & Hub Bridge
-- ============================================================================

FB:RegisterUIListener("ForeverBarkerMainUI", function(kind, payload)
    if kind == "ORDER_COMPLETED" then
        FB:ShowRatingToast(payload)
        FB:RefreshMainUI(); FB:RefreshLFGEmbedPanel(); FB:RefreshBarkerBeaconPill()
    elseif kind == "BOOK_RECEIVED" or kind == "BOOK_LOADING" then
        FB:RefreshBookDrawer()
    elseif kind == "PLAYER_DEAD" then
        if FB.ratingToast and FB.ratingToast:IsShown() then FB.ratingToast:Hide() end
        if FB.barkerBeacon and FB.barkerBeacon:IsShown() then FB.barkerBeacon:Hide() end
    else
        FB:RefreshMainUI(); FB:RefreshLFGEmbedPanel(); FB:RefreshBarkerBeaconPill()
    end
end)

local lfgWatch = CreateFrame("Frame")
lfgWatch:RegisterEvent("ADDON_LOADED")
lfgWatch:RegisterEvent("PLAYER_LOGIN")
lfgWatch:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" or arg1 == "Blizzard_GroupFinder_VanillaStyle" then
        FB:RefreshGroupFinderTab()
        FB:RefreshBarkerBeaconPill()
    end
end)

function ForeverBarker_OnAddonCompartmentClick(_, btn)
    if btn == "RightButton" and FB.ToggleStatsUI then FB:ToggleStatsUI() else FB:ToggleMainUI() end
end
_G.ForeverBarker_OnAddonCompartmentClick = ForeverBarker_OnAddonCompartmentClick

SLASH_FOREVERBARKER1 = "/fb"
SLASH_FOREVERBARKER2 = "/foreverbarker"
SlashCmdList["FOREVERBARKER"] = function(msg)
    local cmd = str_lower(str_gsub(tostring(msg or ""), "^%s+", ""))
    cmd = str_gsub(cmd, "%s+$", "")
    if cmd == "" then
        FB:ToggleMainUI("market")
    elseif cmd == "stats" or cmd == "top" or cmd == "graphs" then
        if FB.ToggleStatsUI then FB:ToggleStatsUI() else FB:ToggleMainUI() end
    elseif cmd == "bark" or cmd == "open" or cmd == "shop" then
        FB:ToggleBarking()
    elseif cmd == "beacon" then
        local s = FB:GetSettings()
        s.showBarkerBeacon = (s.showBarkerBeacon == false)
        FB:RefreshBarkerBeaconPill(); FB:RefreshMainUI()
        FB:Print("On-Screen Barker Beacon Pill: " .. (s.showBarkerBeacon and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "separate" or cmd == "minimap" then
        local db = FB:GetDB()
        local nv = not (db.settings.separateMinimapIcon == true)
        db.settings.separateMinimapIcon = nv; db.separateMinimapIcon = nv
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
        FB:Print("Keep Separate Minimap Icon: " .. (nv and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "theme" then
        local s = FB:GetSettings()
        s.theme = (s.theme == "wow") and "navy" or "wow"
        FB:RefreshMainUI(); FB:RefreshLFGEmbedPanel(); FB:RefreshBarkerBeaconPill()
        if FB.RefreshStatsUI then FB:RefreshStatsUI() end
    else
        FB:Print("Commands: |cfff5a623/fb|r (Market), |cfff5a623/fb bark|r (Open/Close Shop), |cfff5a623/fb stats|r (Top-100 & Graphs), |cfff5a623/fb beacon|r, |cfff5a623/fb theme|r, |cfff5a623/fb separate|r.")
    end
end

if type(_G.IllusoryBiasHub) == "table" then
    if (not FB.IS_WOWENGINE_HOST) and type(_G.IllusoryBiasHub.RegisterAddon) == "function" then
        _G.IllusoryBiasHub:RegisterAddon("ForeverBarker", {
            title = "ForeverBarker Crafter Market",
            icon = ICON_PATH,
            order = 35,
            isLoaded = function() return true end,
            onOpen = function() FB:ToggleMainUI("market") end,
            menuActions = {
                { label = "ForeverBarker Market", fn = function() FB:ToggleMainUI("market") end },
                { label = "ForeverBarker Top-100 Stats", fn = function() if FB.ToggleStatsUI then FB:ToggleStatsUI() else FB:ToggleMainUI() end end },
                { label = "Toggle Open for Business", fn = function() FB:ToggleBarking() end },
            },
            getMinimapDB = function() return FB:GetDB() end,
            showOwnButton = function() FB:ShowStandaloneMinimapButton() end,
            hideOwnButton = function() FB:HideStandaloneMinimapButton() end,
            isSeparateOptOut = function() local db = FB:GetDB(); return type(db) == "table" and db.separateMinimapIcon == true end,
            setSeparateOptOut = function(v)
                local db = FB:GetDB()
                if type(db) == "table" then
                    db.separateMinimapIcon = v and true or false
                    if type(db.settings) == "table" then db.settings.separateMinimapIcon = db.separateMinimapIcon end
                end
                if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
                    _G.IllusoryBiasHub:RefreshMinimapButtons()
                end
                FB:RefreshMainUI()
            end,
        })
    end
    if type(_G.IllusoryBiasHub.RegisterMatrixCard) == "function" then
        _G.IllusoryBiasHub:RegisterMatrixCard("foreverbarker_market", {
            moduleId = "foreverbarker",
            order = 89,
            title = "ForeverBarker Crafter Market & Top-100 Stats",
            desc = "Live Enchanters, Master Crafters, verified Forever cooldowns, Pin Crafter & 1-5 Star ratings.",
            btn = "Open ForeverBarker",
            isAvailable = function() return true end,
            fn = function() FB:ToggleMainUI("market") end,
        })
    end
end
