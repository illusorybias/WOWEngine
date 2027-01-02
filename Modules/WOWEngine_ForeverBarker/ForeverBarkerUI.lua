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
local raw_lower, raw_upper = string.lower, string.upper
local str_find, str_sub, str_match, str_gmatch, str_format, str_gsub, str_byte, str_char =
    string.find, string.sub, string.match, string.gmatch, string.format, string.gsub, string.byte, string.char
local math_floor, math_ceil, math_max, math_min, math_abs, math_rad, math_cos, math_sin, math_deg, math_atan2 =
    math.floor, math.ceil, math.max, math.min, math.abs, math.rad, math.cos, math.sin, math.deg, math.atan2

local ASCII_LOWER_MAP, ASCII_UPPER_MAP, UTF8_C3_LOWER_MAP, UTF8_C3_UPPER_MAP = {}, {}, {}, {}
for b = 65, 90 do
    local u, l = str_char(b), str_char(b + 32)
    ASCII_LOWER_MAP[u] = l
    ASCII_UPPER_MAP[l] = u
end
for b = 128, 158 do
    if b ~= 151 then
        local uSeq, lSeq = "\195" .. str_char(b), "\195" .. str_char(b + 32)
        UTF8_C3_LOWER_MAP[uSeq] = lSeq
        UTF8_C3_UPPER_MAP[lSeq] = uSeq
    end
end
local function str_lower(s)
    if type(s) ~= "string" then s = tostring(s or "") end
    if not str_find(s, "[\128-\255]") then return raw_lower(s) end
    s = str_gsub(s, "[A-Z]", ASCII_LOWER_MAP)
    return (str_gsub(s, "\195[\128-\158]", UTF8_C3_LOWER_MAP))
end
local function str_upper(s)
    if type(s) ~= "string" then s = tostring(s or "") end
    if not str_find(s, "[\128-\255]") then return raw_upper(s) end
    s = str_gsub(s, "[a-z]", ASCII_UPPER_MAP)
    return (str_gsub(s, "\195[\160-\190]", UTF8_C3_UPPER_MAP))
end
local tbl_insert, tbl_sort, tbl_concat = table.insert, table.sort, table.concat

local ICON_PATH = "Interface\\AddOns\\" .. (addonName or "ForeverBarker") .. "\\Media\\ForeverBarker-Icon"
local STAR_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:11:11|t"
local ROW_COUNT = 9
local BOOK_ROWS = 10
local LFG_ROWS = 5

local CLASS_COLORS = {
    MAGE = "3fc7eb", WARRIOR = "c69b6d", PALADIN = "f48cba", HUNTER = "aad372",
    ROGUE = "fff468", PRIEST = "ffffff", SHAMAN = "0070dd", WARLOCK = "8788ee", DRUID = "ff7c0a",
}

local rawSellersScratch = {}
local filtSellersScratch = {}

FB.uiState = {
    activeTab = "offers",     -- "offers" | "market" | "seller" | "glossary"
    offerRoleFilter = "ALL",  -- "ALL" | "SELLERS" | "BUYERS"
    offerCatFilter = "ALL",   -- "ALL" | "ENCHANTING" | "ALCHEMY" | "BLACKSMITHING" | "ENGINEERING" | "LEATHERWORKING" | "TAILORING" | "PORTALS_LOCKS" | "MATERIALS"
    offerSearchText = "",
    offerListOffset = 0,
    offerDetailOffset = 0,
    selectedOfferKey = nil,
    glossaryGroup = "ALL",
    glossarySearch = "",
    glossaryOffset = 0,
    profFilter = "ALL",       -- "ALL" | "ENCHANTING" | "LOCKPICKING" | "COOLDOWNS" | "ALCHEMY" | "BLACKSMITHING" | "TAILORING" | "LEATHERWORKING" | "ENGINEERING" | "COOKING"
    lockMinSkill = 0,         -- 0 | 70 | 125 | 175 | 225 | 250 | 300
    filterMyCity = false,
    filterFreeTips = false,
    filterStar4 = false,
    filterAutoAccept = false,
    matchedBoxName = nil,
    matchedBoxSkill = 0,
    matchedBoxCount = 0,
    searchText = "",
    scrollOffset = 0,
    bookTarget = nil,
    bookSearch = "",
    bookViewMode = "OVERVIEW",   -- "OVERVIEW" | "DRILLDOWN"
    bookOpenedMode = "OVERVIEW", -- "OVERVIEW" | "DRILLDOWN"
    bookProfFilter = "ALL",      -- "ALL" | "ENCHANTING" | "ALCHEMY" | "BLACKSMITHING" | "TAILORING" | "LEATHERWORKING" | "ENGINEERING" | "COOKING"
    bookSmartFilter = "ALL",     -- "ALL" | "UPGRADES" | "BIS_ENCHANTS" | "BIS_FOOD"
    bookOffset = 0,
}

-- ============================================================================
-- Dual Theme Helper (IllusoryBias Navy #0A192F & Gold #F5A623 vs
-- Mastercraft 2.5.5 Sculpted Bronze, 4-Corner Caps & Warm Obsidian #120E0A)
-- Verified 100% Native Interface 16001 Blizzard CASC Art | Zero Green Squares
-- ============================================================================

local str_sub, str_upper, str_match = string.sub, string.upper, string.match

function FB:EnsureWOWEngineThemeListener()
    if self._weThemeListenerHooked then return end
    local we = self.wowEngineNS
    if type(we) == "table" and type(we.Theme) == "table" and type(we.Theme.RegisterListener) == "function" then
        self._weThemeListenerHooked = true
        pcall(we.Theme.RegisterListener, we.Theme, "ForeverBarkerThemeSync", function()
            FB:RefreshAllThemeSurfaces()
        end)
    end
end

function FB:GetActiveTheme()
    self:EnsureWOWEngineThemeListener()
    if self.wowEngineNS then
        if type(self.wowEngineNS.Theme) == "table" and type(self.wowEngineNS.Theme.GetMode) == "function" then
            local okM, mode = pcall(self.wowEngineNS.Theme.GetMode, self.wowEngineNS.Theme)
            if okM and mode == "wow" then return "wow"
            elseif okM and mode == "default" then return "navy" end
        end
        if type(WOWEngineDB) == "table" then
            local rawTheme = WOWEngineDB.uiTheme
            if rawTheme == nil then rawTheme = WOWEngineDB.theme end
            if rawTheme ~= nil then
                local wt = str_lower(tostring(rawTheme))
                if str_find(wt, "wow", 1, true) or str_find(wt, "standard", 1, true) or str_find(wt, "questie", 1, true) or str_find(wt, "mastercraft", 1, true) then
                    return "wow"
                end
                return "navy"
            end
        end
    end
    return (self:GetSettings().theme == "wow") and "wow" or "navy"
end

function FB:ToggleActiveTheme(quiet)
    local nextTheme = (self:GetActiveTheme() == "wow") and "navy" or "wow"
    self:GetSettings().theme = nextTheme
    if self.wowEngineNS and type(self.wowEngineNS.Theme) == "table" and type(self.wowEngineNS.Theme.SetMode) == "function" then
        pcall(self.wowEngineNS.Theme.SetMode, self.wowEngineNS.Theme, (nextTheme == "wow") and "wow" or "default", false)
    end
    self:RefreshAllThemeSurfaces()
    if not quiet then
        self:Print("Theme: " .. (nextTheme == "navy" and "|cff00aeffIllusoryBias Navy & Gold|r" or "|cfff2c247Standard WoW (Mastercraft Sculpted Bronze)|r"))
    end
    return nextTheme
end

local function CreateThemedFrame(frameType, name, parent, extra)
    local tmpl = extra
    if BackdropTemplateMixin then
        tmpl = (tmpl and tmpl ~= "") and (tmpl .. ",BackdropTemplate") or "BackdropTemplate"
    end
    return CreateFrame(frameType, name, parent, tmpl)
end

local function LockSingleLine(fs)
    if not fs then return end
    if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
    if fs.SetNonSpaceWrap then pcall(fs.SetNonSpaceWrap, fs, false) end
    if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 1) end
end

local function FitButtonSingleLine(btn, text, padX)
    if not btn then return end
    local pad = tonumber(padX) or 6
    if text ~= nil and btn.SetText then
        btn:SetText(text)
    end
    local fs = (type(btn.GetFontString) == "function") and btn:GetFontString() or nil
    if fs then
        if fs.ClearAllPoints and fs.SetPoint then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", btn, "LEFT", pad, 0)
            fs:SetPoint("RIGHT", btn, "RIGHT", -pad, 0)
        end
        if fs.SetJustifyH then fs:SetJustifyH("CENTER") end
        if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
        if fs.SetNonSpaceWrap then pcall(fs.SetNonSpaceWrap, fs, false) end
        if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 1) end
    end
end

-- Mastercraft 2.5.5 3-Tier Button Skinning (Neutral Slate/Iron | Secondary Espresso/Bronze | Primary Crimson/Gold)
local function SetNativeBtnSlicesAlpha(btn, alphaVal)
    for _, k in ipairs({ "Left", "Middle", "Right" }) do
        local reg = btn[k]
        if type(reg) == "table" and reg.SetAlpha then pcall(reg.SetAlpha, reg, alphaVal) end
    end
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        if type(btn[g]) == "function" then
            local okT, tex = pcall(btn[g], btn)
            if okT and type(tex) == "table" and tex.SetAlpha then pcall(tex.SetAlpha, tex, alphaVal) end
        end
    end
end

function FB:StyleMastercraftButton(btn, roleOpt, isActiveOpt)
    if not btn or btn._skipMcButtonSkin then return btn end
    if roleOpt ~= nil then btn._mcRole = roleOpt end
    if isActiveOpt ~= nil then btn._mcActive = (isActiveOpt == true) end

    local theme = self:GetActiveTheme()
    if theme ~= "wow" then
        if btn._mcSkin then
            local sk = btn._mcSkin
            sk.left:Hide(); sk.mid:Hide(); sk.right:Hide()
        end
        if btn._mcSlicesHidden then
            SetNativeBtnSlicesAlpha(btn, 1)
            btn._mcSlicesHidden = false
        end
        return btn
    end

    -- Mastercraft 45-degree chamfered 3-slice UI-Panel-Button-Up (Verified Jimmy Art QA)
    if not btn._mcSkin and btn.CreateTexture then
        local sk = {}
        sk.left = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
        sk.left:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
        sk.left:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        sk.left:SetWidth(12)
        sk.left:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
        sk.left:SetTexCoord(0, 0.09375, 0, 0.6875)

        sk.right = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
        sk.right:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
        sk.right:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        sk.right:SetWidth(12)
        sk.right:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
        sk.right:SetTexCoord(0.53125, 0.625, 0, 0.6875)

        sk.mid = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
        sk.mid:SetPoint("TOPLEFT", sk.left, "TOPRIGHT", 0, 0)
        sk.mid:SetPoint("BOTTOMRIGHT", sk.right, "BOTTOMLEFT", 0, 0)
        sk.mid:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
        sk.mid:SetTexCoord(0.09375, 0.53125, 0, 0.6875)

        btn._mcSkin = sk
        if btn.HookScript and not btn._mcHoverHooked then
            btn._mcHoverHooked = true
            pcall(btn.HookScript, btn, "OnEnter", function(b)
                b._mcHover = true
                if FB:GetActiveTheme() == "wow" then FB:StyleMastercraftButton(b) end
            end)
            pcall(btn.HookScript, btn, "OnLeave", function(b)
                b._mcHover = false
                if FB:GetActiveTheme() == "wow" then FB:StyleMastercraftButton(b) end
            end)
        end
    end

    local sk = btn._mcSkin
    if not sk then return btn end
    SetNativeBtnSlicesAlpha(btn, 0)
    btn._mcSlicesHidden = true

    local enabled = (type(btn.IsEnabled) ~= "function") or btn:IsEnabled()
    local role = btn._mcRole or "secondary"
    local active = (btn._mcActive == true)
    local hov = (btn._mcHover == true) and enabled

    local desat = true
    local vr, vg, vb, va
    local txR, txG, txB

    if not enabled then
        -- Tier 1 Disabled: Matte forged iron + muted stone text
        desat = true
        vr, vg, vb, va = 0.55, 0.55, 0.58, 0.90
        txR, txG, txB = 0.47, 0.45, 0.42
    elseif role == "neutral" then
        -- Tier 1 Neutral (Back style): Matte forged iron #121212 + beveled steel rim
        desat = true
        vr, vg, vb, va = hov and 0.94 or 0.76, hov and 0.95 or 0.78, hov and 0.98 or 0.82, 1.0
        txR, txG, txB = hov and 0.949 or 0.682, hov and 0.918 or 0.659, hov and 0.847 or 0.631
    elseif role == "primary" or active then
        -- Tier 3 Primary (Got it style): Deep burgundy-crimson + sculpted bronze-gold rim
        desat = false
        vr, vg, vb, va = hov and 1.00 or 0.96, hov and 1.00 or 0.90, hov and 1.00 or 0.84, 1.0
        txR, txG, txB = hov and 0.980 or 0.961, hov and 0.945 or 0.824, hov and 0.863 or 0.420
    else
        -- Tier 2 Secondary (Next style): Warm obsidian #15100A + sculpted #D9A860 antique bronze-gold rim
        desat = true
        vr, vg, vb, va = hov and 1.00 or 0.98, hov and 0.88 or 0.78, hov and 0.56 or 0.44, 1.0
        txR, txG, txB = hov and 0.980 or 0.949, hov and 0.863 or 0.761, hov and 0.478 or 0.278
    end

    for _, sl in ipairs({ sk.left, sk.mid, sk.right }) do
        if sl.SetDesaturated then pcall(sl.SetDesaturated, sl, desat) end
        sl:SetVertexColor(vr, vg, vb, va)
        sl:Show()
    end

    local fs = (type(btn.GetFontString) == "function") and btn:GetFontString() or nil
    if fs and fs.SetTextColor then
        pcall(fs.SetTextColor, fs, txR, txG, txB, 1.0)
    end
    return btn
end

-- Recessed Double-Gold Input Pill (True 3-Slice Interface\Common\Common-Input-Border + #0E0B08 well)
function FB:StyleMastercraftInputBox(box, placeholderText)
    if not box then return box end
    if placeholderText and not box.placeholderFS and box.CreateFontString then
        local ph = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        ph:SetPoint("LEFT", box, "LEFT", 8, 0)
        ph:SetPoint("RIGHT", box, "RIGHT", -6, 0)
        ph:SetJustifyH("LEFT")
        LockSingleLine(ph)
        ph:SetText(placeholderText)
        ph:SetTextColor(0.631, 0.580, 0.514, 0.85)
        box.placeholderFS = ph
        local function syncPh()
            local txt = (box.GetText and box:GetText()) or ""
            local focused = (box.HasFocus and box:HasFocus()) or false
            if txt == "" and not focused then ph:Show() else ph:Hide() end
            if box._mcPill and FB:GetActiveTheme() == "wow" then
                local rc = focused and { 1.000, 0.860, 0.480 } or { 0.880, 0.710, 0.360 }
                box._mcPill.left:SetVertexColor(rc[1], rc[2], rc[3], 1.0)
                box._mcPill.mid:SetVertexColor(rc[1], rc[2], rc[3], 1.0)
                box._mcPill.right:SetVertexColor(rc[1], rc[2], rc[3], 1.0)
            end
        end
        if box.HookScript then
            pcall(box.HookScript, box, "OnTextChanged", syncPh)
            pcall(box.HookScript, box, "OnEditFocusGained", syncPh)
            pcall(box.HookScript, box, "OnEditFocusLost", syncPh)
        end
        syncPh()
    end

    if not box._mcPill and box.CreateTexture then
        local pill = {}
        pill.bg = box:CreateTexture(nil, "BACKGROUND", nil, 0)
        pill.bg:SetPoint("TOPLEFT", box, "TOPLEFT", -2, -1)
        pill.bg:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 1, 1)

        pill.left = box:CreateTexture(nil, "BORDER", nil, 3)
        pill.left:SetTexture("Interface\\Common\\Common-Input-Border")
        pill.left:SetWidth(8)
        pill.left:SetPoint("TOPLEFT", box, "TOPLEFT", -3, 1)
        pill.left:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", -3, -1)
        pill.left:SetTexCoord(0.0, 0.0625, 0.0, 0.625)

        pill.right = box:CreateTexture(nil, "BORDER", nil, 3)
        pill.right:SetTexture("Interface\\Common\\Common-Input-Border")
        pill.right:SetWidth(8)
        pill.right:SetPoint("TOPRIGHT", box, "TOPRIGHT", 2, 1)
        pill.right:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 2, -1)
        pill.right:SetTexCoord(0.9375, 1.0, 0.0, 0.625)

        pill.mid = box:CreateTexture(nil, "BORDER", nil, 3)
        pill.mid:SetTexture("Interface\\Common\\Common-Input-Border")
        pill.mid:SetPoint("TOPLEFT", pill.left, "TOPRIGHT", 0, 0)
        pill.mid:SetPoint("BOTTOMRIGHT", pill.right, "BOTTOMLEFT", 0, 0)
        pill.mid:SetTexCoord(0.0625, 0.9375, 0.0, 0.625)

        box._mcPill = pill
    end

    local pill = box._mcPill
    if not pill then return box end
    local isWow = (self:GetActiveTheme() == "wow")
    for _, k in ipairs({ "Left", "Middle", "Right" }) do
        if box[k] and box[k].SetAlpha then pcall(box[k].SetAlpha, box[k], isWow and 0 or 1) end
    end
    if isWow then
        local focused = (box.HasFocus and box:HasFocus()) or false
        local rc = focused and { 1.000, 0.860, 0.480 } or { 0.880, 0.710, 0.360 }
        pill.bg:SetColorTexture(0.055, 0.043, 0.031, 0.98); pill.bg:Show()
        pill.left:SetVertexColor(rc[1], rc[2], rc[3], 1.0); pill.left:Show()
        pill.mid:SetVertexColor(rc[1], rc[2], rc[3], 1.0); pill.mid:Show()
        pill.right:SetVertexColor(rc[1], rc[2], rc[3], 1.0); pill.right:Show()
        if box.SetTextColor then pcall(box.SetTextColor, box, 0.949, 0.918, 0.847, 1.0) end
    else
        pill.bg:Hide(); pill.left:Hide(); pill.mid:Hide(); pill.right:Hide()
        if box.SetTextColor then pcall(box.SetTextColor, box, 1.00, 1.00, 1.00, 1.0) end
    end
    return box
end

local function HasDiamondMetalAtlases()
    if C_Texture and type(C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(C_Texture.GetAtlasInfo, "UI-Frame-DiamondMetal-CornerTopLeft")
        return ok and type(info) == "table"
    end
    return false
end

local function HasPerksSquareGoldAtlas()
    if C_Texture and type(C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(C_Texture.GetAtlasInfo, "perks-border-square-gold")
        return ok and type(info) == "table"
    end
    return false
end

-- Mastercraft 2.5.5 Sculpted 4-Corner DiamondMetal Antique-Bronze Rail + Stone Warmth + Top-Right [X] Corner Housing
function FB:ApplyMastercraftBorder(frame, closeBtnOpt)
    if not frame then return end
    local isWow = (self:GetActiveTheme() == "wow")

    if not frame._mcBorderOverlay and frame.CreateTexture then
        local ov = CreateThemedFrame("Frame", nil, frame)
        ov:SetPoint("TOPLEFT", frame, "TOPLEFT", -5, 5)
        ov:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 5, -5)
        if ov.EnableMouse then ov:EnableMouse(false) end
        if frame.GetFrameLevel and ov.SetFrameLevel then
            ov:SetFrameLevel((frame:GetFrameLevel() or 1) + 4)
        end

        if HasDiamondMetalAtlases() and ov.CreateTexture then
            -- Verified Interface 16001 NineSliceLayouts.Dialog 8-piece DiamondMetal sculpted rail & 4 carved corners
            local tl = ov:CreateTexture(nil, "OVERLAY", nil, 2)
            tl:SetAtlas("UI-Frame-DiamondMetal-CornerTopLeft"); tl:SetSize(32, 32); tl:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, 0)
            local tr = ov:CreateTexture(nil, "OVERLAY", nil, 2)
            tr:SetAtlas("UI-Frame-DiamondMetal-CornerTopRight"); tr:SetSize(32, 32); tr:SetPoint("TOPRIGHT", ov, "TOPRIGHT", 0, 0)
            local bl = ov:CreateTexture(nil, "OVERLAY", nil, 2)
            bl:SetAtlas("UI-Frame-DiamondMetal-CornerBottomLeft"); bl:SetSize(32, 32); bl:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 0, 0)
            local br = ov:CreateTexture(nil, "OVERLAY", nil, 2)
            br:SetAtlas("UI-Frame-DiamondMetal-CornerBottomRight"); br:SetSize(32, 32); br:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 0, 0)

            local te = ov:CreateTexture(nil, "BORDER", nil, 2)
            te:SetAtlas("_UI-Frame-DiamondMetal-EdgeTop", false); if te.SetHorizTile then te:SetHorizTile(true) end
            te:SetHeight(32); te:SetPoint("TOPLEFT", tl, "TOPRIGHT", 0, 0); te:SetPoint("TOPRIGHT", tr, "TOPLEFT", 0, 0)

            local be = ov:CreateTexture(nil, "BORDER", nil, 2)
            be:SetAtlas("_UI-Frame-DiamondMetal-EdgeBottom", false); if be.SetHorizTile then be:SetHorizTile(true) end
            be:SetHeight(32); be:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT", 0, 0); be:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT", 0, 0)

            local le = ov:CreateTexture(nil, "BORDER", nil, 2)
            le:SetAtlas("!UI-Frame-DiamondMetal-EdgeLeft", false); if le.SetVertTile then le:SetVertTile(true) end
            le:SetWidth(32); le:SetPoint("TOPLEFT", tl, "BOTTOMLEFT", 0, 0); le:SetPoint("BOTTOMLEFT", bl, "TOPLEFT", 0, 0)

            local re = ov:CreateTexture(nil, "BORDER", nil, 2)
            re:SetAtlas("!UI-Frame-DiamondMetal-EdgeRight", false); if re.SetVertTile then re:SetVertTile(true) end
            re:SetWidth(32); re:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT", 0, 0); re:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT", 0, 0)

            for _, piece in ipairs({ tl, tr, bl, br, te, be, le, re }) do
                piece:SetVertexColor(0.92, 0.72, 0.38, 1.0)
            end
        elseif ov.SetBackdrop then
            pcall(ov.SetBackdrop, ov, {
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
                tile = true, tileSize = 24, edgeSize = 24,
                insets = { left = 5, right = 5, top = 5, bottom = 5 },
            })
            pcall(ov.SetBackdropBorderColor, ov, 0.88, 0.70, 0.38, 1.0)
        end

        -- Subtle warm stone texture layer inside window (#120E0A obsidian + UI-Background-Rock @ 0.10 alpha)
        local rock = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        rock:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
        rock:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
        rock:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
        rock:SetVertexColor(0.550, 0.420, 0.280, 0.10)
        ov.rockTex = rock

        -- 1px inner bevel frame (#4F3D24)
        local bevel = CreateThemedFrame("Frame", nil, frame)
        bevel:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
        bevel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
        if bevel.EnableMouse then bevel:EnableMouse(false) end
        if bevel.SetBackdrop then
            pcall(bevel.SetBackdrop, bevel, {
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
            })
            pcall(bevel.SetBackdropBorderColor, bevel, 0.310, 0.239, 0.141, 0.78)
        end
        ov.innerBevel = bevel

        -- Sculpted Top-Right [X] Close-Button Chamfered Bronze-Gold Corner Housing (#2A0808 fill + perks-border-square-gold)
        local ch = CreateFrame("Frame", nil, ov)
        ch:SetSize(26, 26)
        ch:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
        if ch.EnableMouse then ch:EnableMouse(false) end
        local chFill = ch:CreateTexture(nil, "BACKGROUND", nil, 2)
        chFill:SetSize(22, 22)
        chFill:SetPoint("CENTER", ch, "CENTER", 0, 0)
        chFill:SetColorTexture(0.165, 0.031, 0.031, 0.96)
        local chRim = ch:CreateTexture(nil, "BORDER", nil, 3)
        chRim:SetAllPoints(ch)
        if HasPerksSquareGoldAtlas() and chRim.SetAtlas then
            chRim:SetAtlas("perks-border-square-gold")
            chRim:SetVertexColor(0.92, 0.74, 0.38, 1.0)
        else
            chRim:SetTexture("Interface\\FrameGeneral\\UI-Frame")
            chRim:SetTexCoord(0.6328125, 0.890625, 0.28125, 0.5390625)
            chRim:SetVertexColor(0.92, 0.74, 0.38, 1.0)
        end
        ov.closeHousing = ch

        frame._mcBorderOverlay = ov
    end

    if closeBtnOpt then
        frame._mcCloseBtn = closeBtnOpt
    end

    local ov = frame._mcBorderOverlay
    if not ov then return end
    if isWow then
        ov:Show()
        if ov.rockTex then ov.rockTex:Show() end
        if ov.innerBevel then ov.innerBevel:Show() end
        if ov.closeHousing then
            if frame._mcCloseBtn then
                ov.closeHousing:Show()
                if frame._mcCloseBtn.SetFrameLevel and ov.GetFrameLevel then
                    pcall(frame._mcCloseBtn.SetFrameLevel, frame._mcCloseBtn, (ov:GetFrameLevel() or 5) + 2)
                end
            else
                ov.closeHousing:Hide()
            end
        end
    else
        ov:Hide()
        if ov.rockTex then ov.rockTex:Hide() end
        if ov.innerBevel then ov.innerBevel:Hide() end
        if ov.closeHousing then ov.closeHousing:Hide() end
    end
end

function FB:SkinChildControlsForTheme(rootFrame, skipBtnOpt)
    if not rootFrame then return end
    local function walk(node, depth)
        if depth > 3 or type(node) ~= "table" then return end
        local kids = nil
        if type(node.GetChildren) == "function" then
            local okC, res = pcall(function() return { node:GetChildren() } end)
            if okC then kids = res end
        elseif type(node._children) == "table" then
            kids = node._children
        end
        if type(kids) ~= "table" then return end
        for _, ch in ipairs(kids) do
            if type(ch) == "table" and ch ~= skipBtnOpt then
                local oType = (type(ch.GetObjectType) == "function" and select(2, pcall(ch.GetObjectType, ch))) or ch._type
                local nm = (type(ch.GetName) == "function" and ch:GetName()) or ch._name or ""
                if oType == "Button" and not ch._skipMcButtonSkin and not str_find(tostring(nm), "Close", 1, true) then
                    if ch._mcRole or ch.Left or ch.Middle or ch.Right or (type(ch.GetText) == "function" and (ch:GetText() or "") ~= "") then
                        self:StyleMastercraftButton(ch)
                    end
                elseif oType == "EditBox" then
                    self:StyleMastercraftInputBox(ch)
                end
                walk(ch, depth + 1)
            end
        end
    end
    walk(rootFrame, 1)
end

function FB:ApplyThemeBackdrop(frame, kind, closeBtnOpt)
    if not frame or not frame.SetBackdrop then return end
    local theme = self:GetActiveTheme()
    pcall(function()
        if kind == "panel" then
            if theme == "wow" then
                frame:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    tile = false, tileSize = 0, edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                -- Warm recessed espresso sub-pane (#15100B / soft antique-bronze 1px hairline)
                frame:SetBackdropColor(0.082, 0.063, 0.043, 0.92)
                frame:SetBackdropBorderColor(0.42, 0.32, 0.19, 0.85)
            else
                frame:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 },
                })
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
                -- Mastercraft 2.5.5 deep warm obsidian-espresso (#120E0A); suppress inner UI-Tooltip-Border tube so sculpted DiamondMetal frame stands cleanly!
                frame:SetBackdropColor(0.071, 0.055, 0.039, 0.98)
                frame:SetBackdropBorderColor(0, 0, 0, 0)
            else
                frame:SetBackdropColor(0.04, 0.10, 0.19, 0.97)
                frame:SetBackdropBorderColor(0.96, 0.65, 0.14, 1.0)
            end
        end
    end)
    if kind ~= "panel" then
        self:ApplyMastercraftBorder(frame, closeBtnOpt)
    end
end

function FB:RefreshAllThemeSurfaces()
    self:RefreshMainUI()
    self:RefreshLFGEmbedPanel()
    self:RefreshBarkerBeaconPill()
    if self.bookDrawer and self.bookDrawer:IsShown() then
        self:ApplyThemeBackdrop(self.bookDrawer, "window")
        self:SkinChildControlsForTheme(self.bookDrawer)
        self:RefreshBookDrawer()
    end
    if self.RefreshStatsUI then self:RefreshStatsUI() end
    if self.guideFrame and self.guideFrame:IsShown() then
        self:SkinChildControlsForTheme(self.guideFrame)
        self:RefreshGuideStep()
    end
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
-- Draggable On-Screen Live Barker Status Pill (ForeverPort-Style, HIGH Strata)
-- ============================================================================

local function GetBeaconLineWidth(fs)
    if not fs then return 0 end
    if fs.GetUnboundedStringWidth then
        local ok, w = pcall(fs.GetUnboundedStringWidth, fs)
        if ok and tonumber(w) and tonumber(w) > 0 then return tonumber(w) end
    end
    if fs.GetStringWidth then
        local ok, w = pcall(fs.GetStringWidth, fs)
        if ok and tonumber(w) and tonumber(w) > 0 then return tonumber(w) end
    end
    return 0
end

local BEACON_STATE_TITLES = {
    LIVE            = "|cff4cff88OPEN FOR BUSINESS (LIVE)|r",
    PAUSED_COMBAT   = "|cfff5a623PAUSED -- In Combat (Auto-Resumes)|r",
    PAUSED_FLIGHT   = "|cfff5a623PAUSED -- On Flight Path (Auto-Resumes)|r",
    PAUSED_INSTANCE = "|cfff5a623PAUSED -- Inside Instance (Auto-Resumes)|r",
    STANDBY         = "|cff9bb3ccSTANDBY -- Ready to Bark in Any Zone|r",
}

function FB:EnsureBarkerBeaconPill()
    if self.barkerBeacon then return self.barkerBeacon end
    local f = CreateThemedFrame("Button", "ForeverBarkerBeaconPill", UIParent)
    f:SetSize(276, 42)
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
        if btn == "RightButton" or (IsShiftKeyDown and IsShiftKeyDown()) then
            FB:ToggleBarking()
        else
            FB:ToggleMainUI(FB.barkingActive and "market" or "seller")
        end
    end)
    f:SetScript("OnEnter", function(selfFrame)
        if not GameTooltip then return end
        local st = FB:GetBarkerBeaconState()
        local _, _, _, city = FB:GetPlayerLocation()
        local s = FB:GetSettings()
        local _, bookCount, lpSkill = FB:GetMyProfMaskAndBookCount()
        GameTooltip:SetOwner(selfFrame, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00aeffForeverBarker|r  " .. (BEACON_STATE_TITLES[st] or "|cff9bb3ccStatus|r"))
        GameTooltip:AddLine(str_format("Location: |cff00aeff%s|r  |  Catalog: |cfff5a623%d recipes|r%s",
            tostring(city), bookCount, (lpSkill > 0) and str_format(" + Lock %d/300", lpSkill) or ""), 0.85, 0.92, 1.0)
        GameTooltip:AddLine(str_format("Auto-Turn On in Cities: %s  |  Buyer Chat Monitor: %s",
            (s.autoBarkInCity ~= false) and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r",
            (s.monitorChatLeads ~= false) and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"), 0.85, 0.92, 1.0)
        GameTooltip:AddLine("Right-Click (or Shift+Click): Toggle Barking in ANY Zone", 0.7, 0.95, 0.75)
        GameTooltip:AddLine("Left-Click: Open Market / Settings  |  Drag: Move Pill", 0.75, 0.85, 0.95)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetSize(12, 12)
    f.dot:SetPoint("LEFT", 10, 0)
    f.dot:SetColorTexture(0.96, 0.65, 0.14, 1.0)

    f.line1 = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.line1:SetPoint("TOPLEFT", f.dot, "TOPRIGHT", 8, 5)
    f.line1:SetPoint("RIGHT", -10, 0)
    f.line1:SetJustifyH("LEFT")
    LockSingleLine(f.line1)

    f.line2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.line2:SetPoint("TOPLEFT", f.line1, "BOTTOMLEFT", 0, -2)
    f.line2:SetPoint("RIGHT", -10, 0)
    f.line2:SetJustifyH("LEFT")
    LockSingleLine(f.line2)

    f:Hide()
    self.barkerBeacon = f
    return f
end

function FB:RefreshBarkerBeaconPill()
    local state = self:GetBarkerBeaconState()
    if state == "OFF" then
        if self.barkerBeacon and self.barkerBeacon:IsShown() then self.barkerBeacon:Hide() end
        return
    end
    local f = self:EnsureBarkerBeaconPill()
    self:ApplyThemeBackdrop(f, "window")
    local _, bookCount, lpSkill = self:GetMyProfMaskAndBookCount()
    local _, _, _, city = self:GetPlayerLocation()
    local s = self:GetSettings()
    local p = self:GetDB().personal

    if state == "LIVE" then
        local feePlain = (s.feeMode == "TIPS" or (s.feeCopper or 0) <= 0) and "Tips" or self:FormatCopperPlain(s.feeCopper or 0)
        local rTxt = self:FormatRating(p.starSumCrafter, p.starCountCrafter)
        f.dot:SetColorTexture(0.12, 0.95, 0.55, 1.0)
        f.line1:SetText(str_format("|cff4cff88BARKING|r | |cff00aeff%s|r | |cfff5a623%s|r", tostring(city), tostring(feePlain)))
        if bookCount == 0 and lpSkill > 0 then
            f.line2:SetText(str_format("Lock %d/300 | Crafts: %d | %s", lpSkill, math_floor(tonumber(p.craftsCompleted) or 0), tostring(rTxt)))
        else
            f.line2:SetText(str_format("%d Recipes | Crafts: %d | %s", bookCount, math_floor(tonumber(p.craftsCompleted) or 0), tostring(rTxt)))
        end
    elseif state == "PAUSED_COMBAT" then
        f.dot:SetColorTexture(0.96, 0.65, 0.14, 1.0)
        f.line1:SetText(str_format("|cfff5a623PAUSED (In Combat)|r | |cff00aeff%s|r", tostring(city)))
        f.line2:SetText("|cff9bb3ccAuto-resumes when combat ends|r")
    elseif state == "PAUSED_FLIGHT" then
        f.dot:SetColorTexture(0.96, 0.58, 0.12, 1.0)
        f.line1:SetText("|cfff5a623PAUSED (On Flight Path)|r")
        f.line2:SetText("|cff9bb3ccAuto-resumes when landed|r")
    elseif state == "PAUSED_INSTANCE" then
        f.dot:SetColorTexture(0.96, 0.58, 0.12, 1.0)
        f.line1:SetText("|cfff5a623PAUSED (In Instance)|r")
        f.line2:SetText("|cff9bb3ccAuto-resumes when outside instance|r")
    else -- STANDBY
        local autoTag = (s.autoBarkInCity ~= false) and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"
        f.dot:SetColorTexture(0.45, 0.58, 0.72, 1.0)
        f.line1:SetText(str_format("|cff9bb3ccBARKER STANDBY|r | |cff00aeff%s|r", tostring(city)))
        f.line2:SetText("Right-Click: Bark Here | Auto-City: " .. autoTag)
    end

    local needW = math_max(GetBeaconLineWidth(f.line1), GetBeaconLineWidth(f.line2)) + 48
    local pillW = math_max(264, math_min(368, math_ceil(needW)))
    f:SetSize(pillW, 42)
    f:Show()
end

-- ============================================================================
-- 1-Click Fallback Toast for Trade/General Chat Leads (if auto-call blocked)
-- ============================================================================

function FB:EnsureLeadFallbackToast()
    if self.leadToast then return self.leadToast end
    local f = CreateThemedFrame("Frame", "ForeverBarkerLeadToast", UIParent)
    f:SetSize(380, 112)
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
    f.title:SetText("|cff00aeffForeverBarker|r |cff4cff88Buyer Lead Ready!|r")

    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.sub:SetPoint("TOPLEFT", 14, -36)
    f.sub:SetWidth(352)
    f.sub:SetJustifyH("LEFT")

    local goBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    goBtn:SetSize(188, 24)
    goBtn:SetPoint("BOTTOMLEFT", 14, 12)
    goBtn:SetText("|cff4cff88Invite & Whisper Buyer|r")
    goBtn:SetScript("OnClick", function()
        local p = f._lead
        if p and p.buyer then
            if C_PartyInfo and C_PartyInfo.InviteUnit then
                pcall(C_PartyInfo.InviteUnit, p.buyer)
            elseif InviteUnit then
                pcall(InviteUnit, p.buyer)
            end
            if SendChatMessage and p.whisper then
                pcall(SendChatMessage, p.whisper, "WHISPER", nil, p.buyer)
            end
        end
        f:Hide()
    end)

    local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    skipBtn:SetSize(88, 24)
    skipBtn:SetPoint("LEFT", goBtn, "RIGHT", 10, 0)
    skipBtn:SetText("Dismiss")
    skipBtn:SetScript("OnClick", function() f:Hide() end)

    f:Hide()
    self.leadToast = f
    return f
end

function FB:ShowLeadFallbackToast(payload)
    if type(payload) ~= "table" then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local f = self:EnsureLeadFallbackToast()
    f._lead = payload
    self:ApplyThemeBackdrop(f, "window")
    f.sub:SetText(str_format("Buyer: |cfff5a623%s|r  |  Needs: |cff00aeff[%s]|r\nClick below to invite & send ForeverBarker whisper.", tostring(payload.buyer or "Buyer"), tostring(payload.recipeName or "Craft")))
    f:Show()
    if f.Raise then f:Raise() end
end

-- ============================================================================
-- On-Demand Full Crafter Book Drawer (Icons, Native Tooltips, Compare & BiS)
-- ============================================================================

local function HideBookTooltips()
    if GameTooltip then pcall(GameTooltip.Hide, GameTooltip) end
    if ShoppingTooltip1 then pcall(ShoppingTooltip1.Hide, ShoppingTooltip1) end
    if ShoppingTooltip2 then pcall(ShoppingTooltip2.Hide, ShoppingTooltip2) end
end

function FB:ToggleBookSortColumn(colKey)
    local s = self:GetSettings()
    if s.bookSortKey == colKey then
        s.bookSortAsc = not (s.bookSortAsc == true)
    else
        s.bookSortKey = colKey
        s.bookSortAsc = (colKey == "NAME" or colKey == "PROF")
    end
    self.uiState.bookOffset = 0
    self:RefreshBookDrawer()
end

local CRAFTING_PROFS_SET = {
    ENCHANTING = true, ALCHEMY = true, BLACKSMITHING = true, TAILORING = true,
    LEATHERWORKING = true, ENGINEERING = true, COOKING = true,
}

local function InsertOrPrintRecipeLink(rec)
    local linkTxt = FB:ResolveRecipeLink(rec)
    if type(ChatEdit_GetActiveWindow) == "function" then
        local ok, editBox = pcall(ChatEdit_GetActiveWindow)
        if ok and editBox and editBox.Insert then
            pcall(editBox.Insert, editBox, linkTxt)
            return
        end
    end
    if type(ChatEdit_InsertLink) == "function" then
        local ok, inserted = pcall(ChatEdit_InsertLink, linkTxt)
        if ok and inserted then return end
    end
    FB:Print("Recipe Link: " .. tostring(linkTxt))
end

function FB:EnterBookDrilldown(profKey, smartFilter)
    local pk = (type(profKey) == "string" and profKey ~= "") and profKey or "ALL"
    self.uiState.bookViewMode = "DRILLDOWN"
    self.uiState.bookProfFilter = pk
    if smartFilter ~= nil then
        self.uiState.bookSmartFilter = smartFilter
    end
    self.uiState.bookOffset = 0

    -- On-demand remote single-profession fetch if not yet fully downloaded (ERR-097)
    if self.uiState.bookTarget and pk ~= "ALL" then
        local key = self:NormalizeKey(self.uiState.bookTarget)
        local book = self.remoteBooks[key]
        if book and (not book.isSelf) and not (book.fetchedProfs and book.fetchedProfs[pk]) then
            local totalExpected = (book.profCounts and tonumber(book.profCounts[pk])) or 0
            local curHave = 0
            for i = 1, #(book.recipes or {}) do
                if book.recipes[i].profKey == pk then curHave = curHave + 1 end
            end
            if totalExpected == 0 or curHave < totalExpected then
                self:RequestSellerBook(self.uiState.bookTarget, "", pk)
            end
        end
    end
    self:RefreshBookDrawer()
end

local function TruncateSingleLine(txt, maxChars)
    local s = tostring(txt or "")
    if #s <= maxChars then return s end
    return string.sub(s, 1, math_max(1, maxChars - 3)) .. "..."
end

function FB:EnsureBookDrawer()
    if self.bookDrawer then return self.bookDrawer end
    local f = CreateThemedFrame("Frame", "ForeverBarkerBookDrawer", UIParent)
    f:SetSize(560, 500)
    f:SetPoint("CENTER", UIParent, "CENTER", 40, 10)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    if f.SetClampRectInsets then pcall(f.SetClampRectInsets, f, 0, 0, 0, 0) end
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
    f:SetScript("OnDragStop", function(selfFrame) selfFrame:StopMovingOrSizing() end)
    f:SetScript("OnHide", HideBookTooltips)
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverBarkerBookDrawer") end
    self:ApplyThemeBackdrop(f, "window")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 12, -12)
    f.title:SetWidth(360)
    f.title:SetJustifyH("LEFT")

    f.specLbl = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.specLbl:SetPoint("TOPRIGHT", -34, -15)
    f.specLbl:SetWidth(140)
    f.specLbl:SetJustifyH("RIGHT")

    -- Row 1 (y=-36): Mode / Back button + Search (spans ALL professions) + My Level + Compare Gear
    local modeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    modeBtn:SetSize(98, 20)
    modeBtn:SetPoint("TOPLEFT", 12, -36)
    modeBtn:SetText("Professions")
    modeBtn:SetScript("OnClick", function()
        if FB.uiState.bookViewMode == "DRILLDOWN" or (FB.uiState.bookSearch or "") ~= "" then
            FB.uiState.bookViewMode = "OVERVIEW"
            FB.uiState.bookProfFilter = "ALL"
            FB.uiState.bookSmartFilter = "ALL"
            FB.uiState.bookSearch = ""
            FB.uiState.bookOffset = 0
            if f.searchBox then f.searchBox:SetText("") end
            FB:RefreshBookDrawer()
        end
    end)
    f.modeBtn = modeBtn

    local sBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    sBox:SetSize(176, 20)
    sBox:SetPoint("TOPLEFT", 118, -36)
    sBox:SetAutoFocus(false)
    sBox:SetScript("OnTextChanged", function(selfBox)
        if not f:IsShown() then return end
        local txt = selfBox:GetText() or ""
        if txt == FB.uiState.bookSearch then return end
        FB.uiState.bookSearch = txt
        FB.uiState.bookOffset = 0
        -- Clearing search returns to OVERVIEW when opened in OVERVIEW with no explicit prof/smart filter chosen
        if txt == "" and FB.uiState.bookOpenedMode == "OVERVIEW" and FB.uiState.bookProfFilter == "ALL" and FB.uiState.bookSmartFilter == "ALL" then
            FB.uiState.bookViewMode = "OVERVIEW"
        end
        FB:RefreshBookDrawer()
    end)
    sBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)
    f.searchBox = sBox

    local cbMyLvl = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cbMyLvl:SetSize(24, 24)
    cbMyLvl:SetPoint("TOPLEFT", 304, -34)
    local cbMyLvlTxt = cbMyLvl:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbMyLvlTxt:SetPoint("LEFT", cbMyLvl, "RIGHT", 2, 0)
    cbMyLvlTxt:SetText("My Level")
    cbMyLvl:SetScript("OnClick", function(selfCb)
        FB:GetSettings().bookMyLevelOnly = (selfCb:GetChecked() == true)
        FB.uiState.bookOffset = 0
        FB:RefreshBookDrawer()
    end)
    f.cbMyLevel = cbMyLvl

    local cbCmp = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cbCmp:SetSize(24, 24)
    cbCmp:SetPoint("TOPLEFT", 400, -34)
    local cbCmpTxt = cbCmp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cbCmpTxt:SetPoint("LEFT", cbCmp, "RIGHT", 2, 0)
    cbCmpTxt:SetText("Compare Gear")
    cbCmp:SetScript("OnClick", function(selfCb)
        FB:GetSettings().compareTooltips = (selfCb:GetChecked() == true)
    end)
    f.cbCompare = cbCmp

    -- ========================================================================
    -- LEVEL 1: SCANNED PROFESSIONS OVERVIEW CONTAINER (Cards + Quick Views)
    -- ========================================================================
    local ov = CreateFrame("Frame", nil, f)
    ov:SetAllPoints(f)
    f.overviewContainer = ov

    f.ovSub = ov:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.ovSub:SetPoint("TOPLEFT", 14, -66)
    f.ovSub:SetWidth(532)
    f.ovSub:SetJustifyH("LEFT")

    f.ovCards = {}
    for i = 1, 6 do
        local card = CreateThemedFrame("Button", nil, ov)
        card:SetSize(532, 50)
        card:SetPoint("TOPLEFT", 14, -88 - (i - 1) * 55)
        self:ApplyThemeBackdrop(card, "panel")
        local hl = card:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(card)
        hl:SetColorTexture(0, 0.68, 1.0, 0.12)

        card.icon = card:CreateTexture(nil, "ARTWORK")
        card.icon:SetSize(32, 32)
        card.icon:SetPoint("LEFT", 8, 0)
        card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        card.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        card.title:SetPoint("TOPLEFT", 48, -6)
        card.title:SetWidth(374)
        card.title:SetJustifyH("LEFT")
        if card.title.SetWordWrap then card.title:SetWordWrap(false) end

        card.sub = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        card.sub:SetPoint("TOPLEFT", 48, -26)
        card.sub:SetWidth(374)
        card.sub:SetJustifyH("LEFT")
        if card.sub.SetWordWrap then card.sub:SetWordWrap(false) end

        local openBtn = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
        openBtn:SetSize(96, 22)
        openBtn:SetPoint("RIGHT", -8, 0)
        openBtn:SetText("Open Book >")
        openBtn:SetScript("OnClick", function()
            if card._isUnscanned then
                local cnt, pName = FB:ScanTradeSkillBook()
                if (tonumber(cnt) or 0) <= 0 then cnt, pName = FB:ScanCraftBook() end
                if (tonumber(cnt) or 0) > 0 then
                    FB:Print(str_format("Scanned |cff4cff88%d|r %s recipe(s)!", tonumber(cnt), tostring(pName or "profession")))
                    FB:RequestSellerBook(FB:GetPlayerName(), "", nil)
                else
                    FB:Print("|cfff5a623Open your " .. tostring(card._profName or "Profession") .. " window once to scan its recipes!|r")
                end
            elseif card._profKey then
                FB:EnterBookDrilldown(card._profKey, "ALL")
            end
        end)
        card.openBtn = openBtn
        card:SetScript("OnClick", function() openBtn:Click() end)
        card:Hide()
        f.ovCards[i] = card
    end

    f.ovBtnAll = CreateFrame("Button", nil, ov, "UIPanelButtonTemplate")
    f.ovBtnAll:SetSize(136, 22)
    f.ovBtnAll:SetPoint("TOPLEFT", 14, -452)
    f.ovBtnAll:SetText("All Combined (0)")
    f.ovBtnAll:SetScript("OnClick", function() FB:EnterBookDrilldown("ALL", "ALL") end)

    f.ovBtnUpg = CreateFrame("Button", nil, ov, "UIPanelButtonTemplate")
    f.ovBtnUpg:SetSize(114, 22)
    f.ovBtnUpg:SetPoint("TOPLEFT", 158, -452)
    f.ovBtnUpg:SetText("Gear Upgrades")
    f.ovBtnUpg:SetScript("OnClick", function() FB:EnterBookDrilldown("ALL", "UPGRADES") end)

    f.ovBtnEnch = CreateFrame("Button", nil, ov, "UIPanelButtonTemplate")
    f.ovBtnEnch:SetSize(110, 22)
    f.ovBtnEnch:SetPoint("TOPLEFT", 280, -452)
    f.ovBtnEnch:SetText("BiS Enchants")
    f.ovBtnEnch:SetScript("OnClick", function() FB:EnterBookDrilldown("ENCHANTING", "BIS_ENCHANTS") end)

    f.ovBtnFood = CreateFrame("Button", nil, ov, "UIPanelButtonTemplate")
    f.ovBtnFood:SetSize(98, 22)
    f.ovBtnFood:SetPoint("TOPLEFT", 398, -452)
    f.ovBtnFood:SetText("BiS Food")
    f.ovBtnFood:SetScript("OnClick", function() FB:EnterBookDrilldown("COOKING", "BIS_FOOD") end)

    -- ========================================================================
    -- LEVEL 2: DRILL-DOWN RECIPE TABLE CONTAINER (Dynamic Strip + 11 Rows)
    -- ========================================================================
    local dr = CreateFrame("Frame", nil, f)
    dr:SetAllPoints(f)
    f.drillContainer = dr

    -- Row 2 (y=-62): Dynamic Profession Pill Pool (shows ONLY scanned professions + All!)
    f.dynProfBtns = {}
    for i = 1, 9 do
        local b = CreateFrame("Button", nil, dr, "UIPanelButtonTemplate")
        b:SetSize(64, 20)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 66, -62)
        b:SetScript("OnClick", function(selfBtn)
            if selfBtn._profKey then
                FB:EnterBookDrilldown(selfBtn._profKey, nil)
            end
        end)
        b:Hide()
        f.dynProfBtns[i] = b
    end

    -- Row 3 (y=-86): Smart Upgrade & BiS Filter Pills (auto-switch profession filter cleanly!)
    local smartPills = {
        { id = "ALL",          lbl = "All Items",     w = 74 },
        { id = "UPGRADES",     lbl = "Gear Upgrades", w = 108 },
        { id = "BIS_ENCHANTS", lbl = "BiS Enchants",  w = 100 },
        { id = "BIS_FOOD",     lbl = "BiS Food",      w = 82 },
    }
    f.bookSmartBtns = {}
    local bsx = 12
    for _, sp in ipairs(smartPills) do
        local b = CreateFrame("Button", nil, dr, "UIPanelButtonTemplate")
        b:SetSize(sp.w, 20)
        b:SetPoint("TOPLEFT", bsx, -86)
        b:SetText(sp.lbl)
        b:SetScript("OnClick", function()
            FB.uiState.bookSmartFilter = sp.id
            if sp.id == "BIS_ENCHANTS" then
                FB:EnterBookDrilldown("ENCHANTING", "BIS_ENCHANTS")
                return
            elseif sp.id == "BIS_FOOD" then
                FB:EnterBookDrilldown("COOKING", "BIS_FOOD")
                return
            elseif sp.id == "UPGRADES" and (FB.uiState.bookProfFilter == "ENCHANTING" or FB.uiState.bookProfFilter == "COOKING") then
                FB.uiState.bookProfFilter = "ALL"
            end
            FB.uiState.bookOffset = 0
            FB:RefreshBookDrawer()
        end)
        tbl_insert(f.bookSmartBtns, { id = sp.id, lbl = sp.lbl, btn = b })
        bsx = bsx + sp.w + 6
    end

    f.bookCountLbl = dr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.bookCountLbl:SetPoint("TOPRIGHT", -14, -90)
    f.bookCountLbl:SetWidth(140)
    f.bookCountLbl:SetJustifyH("RIGHT")

    -- Row 4 (y=-112): Clickable Sortable Column Headers
    f.bookSortHeaders = {}
    local bHdrs = {
        { key = "NAME", x = 14,  w = 244, label = "Recipe / Item" },
        { key = "PROF", x = 262, w = 88,  label = "Prof / Slot" },
        { key = "LVL",  x = 354, w = 36,  label = "Lvl" },
        { key = "FIT",  x = 394, w = 88,  label = "Fit / BiS" },
    }
    for _, hd in ipairs(bHdrs) do
        local hb = CreateFrame("Button", nil, dr)
        hb:SetSize(hd.w, 18)
        hb:SetPoint("TOPLEFT", hd.x, -112)
        local hl = hb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(hb)
        hl:SetColorTexture(1, 1, 1, 0.12)
        local fs = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 0, 0)
        fs:SetJustifyH("LEFT")
        fs:SetText("|cfff5a623" .. hd.label .. "|r")
        hb:SetScript("OnClick", function() FB:ToggleBookSortColumn(hd.key) end)
        tbl_insert(f.bookSortHeaders, { key = hd.key, label = hd.label, btn = hb, fs = fs })
    end
    local bActHdr = dr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    bActHdr:SetPoint("TOPLEFT", 492, -114)
    bActHdr:SetText("|cfff5a623Action|r")

    -- 10 Pooled Rows (y = -134..-452, 18px crisp clearance above pager at BOTTOMRIGHT y=10; ERR-102)
    f.rows = {}
    for i = 1, BOOK_ROWS do
        local r = CreateFrame("Frame", nil, dr)
        r:SetSize(532, 30)
        r:SetPoint("TOPLEFT", 14, -134 - (i - 1) * 32)
        r:EnableMouse(true)
        if r.SetClipsChildren then pcall(r.SetClipsChildren, r, true) end
        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(r)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.02)

        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(24, 24)
        r.icon:SetPoint("LEFT", 2, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("TOPLEFT", 30, -2)
        r.name:SetSize(216, 14)
        r.name:SetJustifyH("LEFT")
        LockSingleLine(r.name)

        r.mats = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.mats:SetPoint("BOTTOMLEFT", 30, 2)
        r.mats:SetSize(216, 12)
        r.mats:SetJustifyH("LEFT")
        LockSingleLine(r.mats)

        r.profSlot = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.profSlot:SetPoint("LEFT", 250, 0)
        r.profSlot:SetWidth(88)
        r.profSlot:SetJustifyH("LEFT")
        if r.profSlot.SetWordWrap then r.profSlot:SetWordWrap(false) end

        r.lvl = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.lvl:SetPoint("LEFT", 342, 0)
        r.lvl:SetWidth(36)
        r.lvl:SetJustifyH("LEFT")

        r.fit = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.fit:SetPoint("LEFT", 382, 0)
        r.fit:SetWidth(86)
        r.fit:SetJustifyH("LEFT")
        if r.fit.SetWordWrap then r.fit:SetWordWrap(false) end

        r:SetScript("OnEnter", function(selfRow)
            local rec = selfRow._recipe
            if not (rec and GameTooltip) then return end
            GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
            local showedNative = false
            if type(rec.lnk) == "string" and str_find(rec.lnk, "|H", 1, true) and GameTooltip.SetHyperlink then
                showedNative = pcall(GameTooltip.SetHyperlink, GameTooltip, rec.lnk)
            elseif tonumber(rec.id) and tonumber(rec.id) > 0 and GameTooltip.SetItemByID then
                showedNative = pcall(GameTooltip.SetItemByID, GameTooltip, tonumber(rec.id))
            elseif tonumber(rec.sp) and tonumber(rec.sp) > 0 and GameTooltip.SetSpellByID then
                showedNative = pcall(GameTooltip.SetSpellByID, GameTooltip, tonumber(rec.sp))
            end
            if not showedNative then
                GameTooltip:AddLine(tostring(rec.name or "Recipe"), 0, 0.68, 1)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cff00aeffForeverBarker Crafter Info|r")
            if rec.profKey then
                local pObj = FB.Data and FB.Data:GetProfessionByKey(rec.profKey)
                GameTooltip:AddLine("Profession: " .. tostring(pObj and pObj.name or rec.profKey), 0.96, 0.65, 0.14)
            end
            local mTxt = (rec.mats and rec.mats ~= "") and rec.mats or "Inspect in trade/whisper"
            GameTooltip:AddLine("Mats: " .. tostring(mTxt), 0.85, 0.90, 0.96, true)
            if FB.uiState.bookTarget then
                local seller = FB.liveSellers[FB:NormalizeKey(FB.uiState.bookTarget)]
                if seller then
                    local feeStr = FB:FormatFeePlain(seller.feeMode, seller.feeCopper)
                    local matsStr = (seller.matsMode == "MY_MATS") and "Host's Mats" or "Your Mats"
                    GameTooltip:AddLine("Crafter Rate: " .. feeStr .. " (" .. matsStr .. ")", 0.30, 1.0, 0.55)
                end
            end
            if selfRow._fit and selfRow._fit.verdict then
                GameTooltip:AddLine("Fit: " .. tostring(selfRow._fit.verdict), 1.0, 0.85, 0.25, true)
            end
            GameTooltip:Show()
            if selfRow._fit and selfRow._fit.kind == "GEAR" then
                local wantCmp = (FB:GetSettings().compareTooltips ~= false) or (IsShiftKeyDown and IsShiftKeyDown())
                if wantCmp and type(GameTooltip_ShowCompareItem) == "function" then
                    pcall(GameTooltip_ShowCompareItem, GameTooltip)
                end
            end
        end)
        r:SetScript("OnLeave", HideBookTooltips)

        local req = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        req:SetSize(58, 20)
        req:SetPoint("RIGHT", -2, 0)
        req:SetText("Request")
        req:SetScript("OnClick", function()
            if not r._recipe then return end
            if r._isOwnBook then
                InsertOrPrintRecipeLink(r._recipe)
            elseif FB.uiState.bookTarget then
                local seller = FB.liveSellers[FB:NormalizeKey(FB.uiState.bookTarget)]
                if seller then
                    FB:RequestCraft(seller, r._recipe.name, r._recipe.profKey)
                end
            end
        end)
        r.reqBtn = req
        r:Hide()
        f.rows[i] = r
    end

    f.nextBtn = CreateFrame("Button", nil, dr, "UIPanelButtonTemplate")
    f.nextBtn:SetSize(58, 20)
    f.nextBtn:SetPoint("BOTTOMRIGHT", -12, 10)
    f.nextBtn:SetText("Next >")
    f.nextBtn:SetScript("OnClick", function()
        FB.uiState.bookOffset = FB.uiState.bookOffset + BOOK_ROWS
        FB:RefreshBookDrawer()
    end)

    f.prevBtn = CreateFrame("Button", nil, dr, "UIPanelButtonTemplate")
    f.prevBtn:SetSize(58, 20)
    f.prevBtn:SetPoint("RIGHT", f.nextBtn, "LEFT", -6, 0)
    f.prevBtn:SetText("< Prev")
    f.prevBtn:SetScript("OnClick", function()
        FB.uiState.bookOffset = math_max(0, FB.uiState.bookOffset - BOOK_ROWS)
        FB:RefreshBookDrawer()
    end)

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.status:SetPoint("CENTER", 0, -14)
    f.status:SetWidth(460)
    f.status:SetJustifyH("CENTER")

    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d)
        if FB.uiState.bookViewMode == "DRILLDOWN" or (FB.uiState.bookSearch or "") ~= "" then
            FB.uiState.bookOffset = math_max(0, FB.uiState.bookOffset - d)
            FB:RefreshBookDrawer()
        end
    end)

    f:Hide()
    self.bookDrawer = f
    return f
end

function FB:OpenBookDrawer(sellerName, initialProfKey)
    local f = self:EnsureBookDrawer()
    self.uiState.bookTarget = sellerName
    self.uiState.bookSearch = ""
    self.uiState.bookSmartFilter = "ALL"
    self.uiState.bookOffset = 0
    if f.searchBox then f.searchBox:SetText("") end

    local isSelf = (self:NormalizeKey(sellerName) == str_lower(self:GetPlayerName() or ""))
    local wantProf = nil
    if type(initialProfKey) == "string" and CRAFTING_PROFS_SET[initialProfKey] then
        wantProf = initialProfKey
    elseif (not isSelf) and initialProfKey ~= "OVERVIEW" and CRAFTING_PROFS_SET[self.uiState.profFilter] then
        wantProf = self.uiState.profFilter
    end

    if wantProf then
        self.uiState.bookViewMode = "DRILLDOWN"
        self.uiState.bookOpenedMode = "DRILLDOWN"
        self.uiState.bookProfFilter = wantProf
    else
        self.uiState.bookViewMode = "OVERVIEW"
        self.uiState.bookOpenedMode = "OVERVIEW"
        self.uiState.bookProfFilter = "ALL"
    end

    f:Show()
    if f.Raise then f:Raise() end
    self:RequestSellerBook(sellerName, "", wantProf)
    self:RefreshBookDrawer()
end

function FB:RefreshBookDrawer()
    local f = self.bookDrawer
    if not f or not f:IsShown() or not self.uiState.bookTarget then return end
    self:ApplyThemeBackdrop(f, "window")
    local s = self:GetSettings()
    local target = self.uiState.bookTarget
    local key = self:NormalizeKey(target)
    local isOwnBook = (key == str_lower(self:GetPlayerName() or ""))
    local sellerRec = self.liveSellers[key]
    local dispName = sellerRec and self:GetDisplayName(sellerRec) or self:GetDisplayName(target)

    local specCtx = self.Data and self.Data:GetPlayerSpecContext() or { classFile = "WARRIOR", level = 60, archetype = "melee_str" }
    if f.cbMyLevel then f.cbMyLevel:SetChecked(s.bookMyLevelOnly ~= false) end
    if f.cbCompare then f.cbCompare:SetChecked(s.compareTooltips ~= false) end
    if f.specLbl then
        f.specLbl:SetText(str_format("Lv %d %s", specCtx.level or 60, tostring(specCtx.archetype or "")))
    end

    local book = self.remoteBooks[key]
    if not book or book.loading then
        f.title:SetText("|cff00aeff" .. tostring(dispName) .. "|r |cfff5a623Craft Book|r")
        f.overviewContainer:Hide()
        f.drillContainer:Hide()
        f.status:SetText("Querying " .. tostring(dispName) .. "'s profession book...")
        f.status:Show()
        return
    end

    -- Build canonical scanned professions summary from book.profCounts + recipes
    local profList = {}
    local profCounts = type(book.profCounts) == "table" and book.profCounts or {}
    local sampleByProf = {}
    local totalAllRecipes = 0
    for i = 1, #(book.recipes or {}) do
        local rec = book.recipes[i]
        local pk = rec.profKey
        if pk then
            sampleByProf[pk] = sampleByProf[pk] or {}
            if #sampleByProf[pk] < 3 then
                tbl_insert(sampleByProf[pk], tostring(rec.name or ""))
            end
        end
    end
    if self.Data and self.Data.PROFESSIONS then
        for i = 1, #self.Data.PROFESSIONS do
            local p = self.Data.PROFESSIONS[i]
            if p.key ~= "LOCKPICKING" then
                local cnt = tonumber(profCounts[p.key])
                if cnt == nil then
                    cnt = 0
                    for r = 1, #(book.recipes or {}) do
                        if book.recipes[r].profKey == p.key then cnt = cnt + 1 end
                    end
                end
                if cnt > 0 then
                    totalAllRecipes = totalAllRecipes + cnt
                    tbl_insert(profList, { prof = p, count = cnt, unscanned = false })
                end
            end
        end
    end

    local q = str_lower(str_gsub(tostring(self.uiState.bookSearch or ""), "^%s+", ""))
    local isSearching = (q ~= "")
    local showOverview = (self.uiState.bookViewMode == "OVERVIEW") and (not isSearching)

    if f.modeBtn then
        if showOverview then
            f.modeBtn:SetText(str_format("Professions (%d)", #profList))
            f.modeBtn:SetEnabled(false)
        else
            f.modeBtn:SetText("< Professions")
            f.modeBtn:SetEnabled(true)
        end
    end

    -- ========================================================================
    -- RENDER LEVEL 1: SCANNED PROFESSIONS OVERVIEW
    -- ========================================================================
    if showOverview then
        f.title:SetText("|cff00aeff" .. tostring(dispName) .. "|r |cfff5a623Scanned Professions|r")
        f.drillContainer:Hide()
        f.overviewContainer:Show()

        local cardsData = {}
        for i = 1, #profList do tbl_insert(cardsData, profList[i]) end
        if isOwnBook and type(book.unscannedProfs) == "table" then
            for i = 1, #book.unscannedProfs do
                local pObj = self.Data and self.Data:GetProfessionByKey(book.unscannedProfs[i])
                if pObj then
                    tbl_insert(cardsData, { prof = pObj, count = 0, unscanned = true })
                end
            end
        end

        local cdMask = isOwnBook and self:GetReadyCooldownsMask() or (sellerRec and tonumber(sellerRec.cdMask) or 0)
        for i = 1, 6 do
            local card = f.ovCards[i]
            local cdItem = cardsData[i]
            if cdItem then
                local p = cdItem.prof
                self:ApplyThemeBackdrop(card, "panel")
                card._profKey = p.key
                card._profName = p.name
                card._isUnscanned = (cdItem.unscanned == true)
                card.icon:SetTexture(p.icon or "Interface\\Icons\\INV_Misc_Note_01")
                if cdItem.unscanned then
                    card.title:SetText("|cff" .. p.hex .. p.name .. "|r  |cffff9900(0 Scanned)|r")
                    card.sub:SetText("|cffffd100Open the " .. p.name .. " window once to scan its recipes!|r")
                    card.openBtn:SetText("Scan Now")
                else
                    local cdTags = {}
                    if cdMask > 0 and self.Data and self.Data.COOLDOWNS then
                        for cIdx = 1, #self.Data.COOLDOWNS do
                            local cdObj = self.Data.COOLDOWNS[cIdx]
                            if cdObj.prof == p.key and (math_floor(cdMask / cdObj.bit) % 2 == 1) then
                                tbl_insert(cdTags, str_gsub(cdObj.name, "^Transmute: ", "") .. " CD")
                            end
                        end
                    end
                    local cdSuffix = (#cdTags > 0) and ("  |cff4cff88[" .. tbl_concat(cdTags, ", ") .. "]|r") or ""
                    card.title:SetText(str_format("|cff%s%s|r  |cfff5a623(%d Scanned Recipes)|r%s", p.hex, p.name, cdItem.count, cdSuffix))
                    local samples = sampleByProf[p.key]
                    if type(samples) == "table" and #samples > 0 then
                        card.sub:SetText("Sample: " .. tbl_concat(samples, ", "))
                    else
                        card.sub:SetText("Click Open Book > to browse all " .. tostring(cdItem.count) .. " " .. p.name .. " recipes.")
                    end
                    card.openBtn:SetText("Open Book >")
                end
                card:Show()
            else
                card._profKey = nil
                card:Hide()
            end
        end

        f.ovBtnAll:SetText(str_format("All Combined (%d)", totalAllRecipes))
        f.ovBtnAll:SetEnabled(totalAllRecipes > 0)
        f.ovBtnUpg:SetEnabled(totalAllRecipes > 0)
        f.ovBtnEnch:SetEnabled((tonumber(profCounts["ENCHANTING"]) or 0) > 0)
        f.ovBtnFood:SetEnabled((tonumber(profCounts["COOKING"]) or 0) > 0)

        if #cardsData == 0 then
            f.ovSub:SetText("")
            if isOwnBook then
                f.status:SetText("No recipes scanned on THIS character yet.\nOpen your Enchanting / Tailoring / Craft window (or click Scan Open Book) to scan!")
            else
                f.status:SetText("No recipes scanned on " .. tostring(dispName) .. " yet.")
            end
            f.status:Show()
        else
            f.ovSub:SetText("|cff8aa2bcClick a profession below to drill down, or type in Search above to search ALL scanned books:|r")
            f.status:Hide()
        end
        return
    end

    -- ========================================================================
    -- RENDER LEVEL 2: DRILL-DOWN RECIPE TABLE (OR CROSS-PROFESSION SEARCH)
    -- ========================================================================
    f.overviewContainer:Hide()
    f.drillContainer:Show()

    local pf = self.uiState.bookProfFilter or "ALL"
    local sf = self.uiState.bookSmartFilter or "ALL"
    if isSearching then
        f.title:SetText("|cff00aeff" .. tostring(dispName) .. "|r |cfff5a623Search All Books|r")
    elseif pf ~= "ALL" and self.Data and self.Data:GetProfessionByKey(pf) then
        local pObj = self.Data:GetProfessionByKey(pf)
        f.title:SetText("|cff00aeff" .. tostring(dispName) .. "|r - |cff" .. pObj.hex .. pObj.name .. "|r")
    else
        f.title:SetText("|cff00aeff" .. tostring(dispName) .. "|r |cfff5a623All Scanned Books|r")
    end

    -- Dynamic Profession Strip: ONLY scanned professions + "All (N)"!
    local stripDefs = {}
    tbl_insert(stripDefs, { id = "ALL", lbl = str_format("All (%d)", totalAllRecipes), ic = "", w = 64 })
    for i = 1, #profList do
        local p = profList[i].prof
        local cnt = profList[i].count
        local icStr = p.icon and ("|T" .. p.icon .. ":12:12:0:0:64:64:4:60:4:60|t ") or ""
        local lbl = str_format("%s (%d)", p.short, cnt)
        local w = math_max(64, math_min(94, 34 + #lbl * 6))
        tbl_insert(stripDefs, { id = p.key, lbl = lbl, ic = icStr, w = w })
    end
    local dx = 12
    for i = 1, #f.dynProfBtns do
        local btn = f.dynProfBtns[i]
        local def = stripDefs[i]
        if def and (dx + def.w) <= 548 then
            btn._profKey = def.id
            btn:SetSize(def.w, 20)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", dx, -62)
            local active = (not isSearching) and (pf == def.id)
            btn:SetText(def.ic .. (active and ("|cff00aeff" .. def.lbl .. "|r") or def.lbl))
            btn:Show()
            dx = dx + def.w + 4
        else
            btn._profKey = nil
            btn:Hide()
        end
    end

    if f.bookSmartBtns then
        for _, sb in ipairs(f.bookSmartBtns) do
            local active = (sf == sb.id)
            sb.btn:SetText(active and ("|cff4cff88" .. sb.lbl .. "|r") or sb.lbl)
        end
    end
    if f.bookSortHeaders then
        local bKey = s.bookSortKey or "FIT"
        local arrow = (s.bookSortAsc == true) and " [^]" or " [v]"
        for _, h in ipairs(f.bookSortHeaders) do
            if h.key == bKey then
                h.fs:SetText("|cff00aeff" .. h.label .. arrow .. "|r")
            else
                h.fs:SetText("|cfff5a623" .. h.label .. "|r")
            end
        end
    end

    local myLvlOnly = (s.bookMyLevelOnly ~= false)
    local entries = {}
    for i = 1, #(book.recipes or {}) do
        local rec = book.recipes[i]
        local pass = true
        -- Search ALWAYS spans ALL scanned professions!
        if (not isSearching) and pf ~= "ALL" and rec.profKey ~= pf then
            pass = false
        end
        if pass and isSearching and not str_find(str_lower(tostring(rec.name or "")), q, 1, true) then
            pass = false
        end
        if pass then
            local fit = self:EvaluateRecipeFit(rec, specCtx)
            if sf == "UPGRADES" then
                -- ERR-098: Gear Upgrades MUST NEVER show red/unusable, pending, or above-level items (even if My Level is unchecked!)
                pass = (fit.kind == "GEAR" and fit.usableNow == true and fit.detail and fit.detail.isUpgrade == true and fit.detail.canEquip == true)
            elseif sf == "BIS_ENCHANTS" then
                pass = (fit.kind == "ENCHANT" and fit.sortTier > 0)
            elseif sf == "BIS_FOOD" then
                pass = (fit.kind == "FOOD")
            end
            if pass and myLvlOnly and (fit.reqLevel or 0) > (specCtx.level or 60) then
                pass = false
            end
            if pass then
                tbl_insert(entries, { rec = rec, fit = fit })
            end
        end
    end

    local sortKey = s.bookSortKey or "FIT"
    local asc = (s.bookSortAsc == true)
    tbl_sort(entries, function(a, b)
        local cmp = 0
        if sortKey == "NAME" then
            local na, nb = str_lower(tostring(a.rec.name or "")), str_lower(tostring(b.rec.name or ""))
            if na ~= nb then cmp = (na < nb) and -1 or 1 end
        elseif sortKey == "PROF" then
            local pa = str_lower(tostring(a.rec.profKey or "") .. "|" .. tostring(a.fit.slotLabel or ""))
            local pb = str_lower(tostring(b.rec.profKey or "") .. "|" .. tostring(b.fit.slotLabel or ""))
            if pa ~= pb then cmp = (pa < pb) and -1 or 1 end
        elseif sortKey == "LVL" then
            local la, lb = tonumber(a.fit.reqLevel) or 0, tonumber(b.fit.reqLevel) or 0
            if la ~= lb then cmp = (la < lb) and -1 or 1 end
        else
            local ta, tb = tonumber(a.fit.sortTier) or 0, tonumber(b.fit.sortTier) or 0
            if ta ~= tb then
                cmp = (ta < tb) and -1 or 1
            else
                local sa, sb = tonumber(a.fit.score) or 0, tonumber(b.fit.score) or 0
                if sa ~= sb then cmp = (sa < sb) and -1 or 1 end
            end
        end
        if cmp ~= 0 then
            return asc and (cmp < 0) or (cmp > 0)
        end
        return str_lower(tostring(a.rec.name or "")) < str_lower(tostring(b.rec.name or ""))
    end)

    local total = #entries
    local maxOff = math_max(0, total - BOOK_ROWS)
    if self.uiState.bookOffset > maxOff then self.uiState.bookOffset = maxOff end
    local off = self.uiState.bookOffset

    for i = 1, BOOK_ROWS do
        local row = f.rows[i]
        local item = entries[off + i]
        if item then
            local rec, fit = item.rec, item.fit
            row._recipe = rec
            row._fit = fit
            row._isOwnBook = isOwnBook
            row.icon:SetTexture(self:ResolveRecipeIcon(rec))
            row.name:SetText("|cff00aeff" .. TruncateSingleLine(rec.name, 34) .. "|r")
            row.mats:SetText((rec.mats and rec.mats ~= "") and ("Mats: " .. TruncateSingleLine(rec.mats, 34)) or "Inspect in trade/whisper")
            local pObj = self.Data and self.Data:GetProfessionByKey(rec.profKey)
            local pHex = (pObj and pObj.hex) or "cccccc"
            row.profSlot:SetText("|cff" .. pHex .. tostring(fit.slotLabel or (pObj and pObj.short) or "") .. "|r")
            if fit.reqLevel and fit.reqLevel > 0 then
                if fit.reqLevel > (specCtx.level or 60) then
                    row.lvl:SetText("|cffff6b6b" .. tostring(fit.reqLevel) .. "|r")
                else
                    row.lvl:SetText(tostring(fit.reqLevel))
                end
            else
                row.lvl:SetText("--")
            end
            row.fit:SetText(fit.badge or "")
            row.reqBtn:SetText(isOwnBook and "Link" or "Request")
            row:Show()
        else
            row._recipe = nil
            row._fit = nil
            row._isOwnBook = false
            row:Hide()
        end
    end

    if f.bookCountLbl then
        f.bookCountLbl:SetText(str_format("Showing %d-%d of %d", total > 0 and (off + 1) or 0, math_min(total, off + BOOK_ROWS), total))
    end
    if total == 0 then
        if #(book.recipes or {}) == 0 and isOwnBook then
            f.status:SetText("No recipes scanned on THIS character yet.\nOpen your Enchanting / Tailoring / Craft window (or click Scan Open Book) to scan!")
        elseif #(book.recipes or {}) > 0 then
            f.status:SetText("No recipes matched the active filter.\nTry clicking < Professions, clearing Search, or unchecking My Level.")
        else
            f.status:SetText("No recipes matched (crafter should open their Profession/Enchanting window once to scan!).")
        end
        f.status:Show()
    else
        f.status:Hide()
    end
    f.prevBtn:SetEnabled(off > 0)
    f.nextBtn:SetEnabled(off < maxOff)
end

-- ============================================================================
-- Multi-Facet Filtering & Clickable Sorting (Shared: Full Window & LFG Embed)
-- ============================================================================

local function FormatSellerServiceSummary(s)
    local profTxt = FB.Data and FB.Data:FormatProfMask(s.profMask) or "Crafter"
    local lp = tonumber(s.lockpickSkill) or 0
    local lpTag = ""
    if lp > 0 then
        lpTag = s.lockpickDoors and str_format(" |cfffff468[Lock %d - Doors]|r", lp) or str_format(" |cfffff468[Lock %d]|r", lp)
    end
    local cdTxt = FB.Data and FB.Data:FormatCooldownMask(s.cdMask) or ""
    if cdTxt ~= "" then
        return profTxt .. lpTag .. " |cffffd100[" .. cdTxt .. "]|r"
    elseif lpTag ~= "" and (s.bookCount or 0) <= 0 then
        return profTxt .. lpTag
    end
    return profTxt .. lpTag .. str_format(" |cff8aa2bc(%d)|r", s.bookCount or 0)
end

local function SortSellersList(list, sortKey, sortAsc)
    local key = sortKey or "RATING"
    local asc = (sortAsc == true)
    tbl_sort(list, function(a, b)
        local cmp = 0
        if key == "CRAFTER" then
            local na, nb = str_lower(FB:GetDisplayName(a)), str_lower(FB:GetDisplayName(b))
            if na ~= nb then cmp = (na < nb) and -1 or 1 end
        elseif key == "PROF" then
            local pa = (FB.Data and FB.Data.GetPrimaryProfSortKey) and FB.Data:GetPrimaryProfSortKey(a.profMask, a.lockpickSkill) or "zzz"
            local pb = (FB.Data and FB.Data.GetPrimaryProfSortKey) and FB.Data:GetPrimaryProfSortKey(b.profMask, b.lockpickSkill) or "zzz"
            if pa ~= pb then cmp = (pa < pb) and -1 or 1 end
        elseif key == "CITY" then
            local ca, cb = str_lower(tostring(a.city or "")), str_lower(tostring(b.city or ""))
            if ca ~= cb then cmp = (ca < cb) and -1 or 1 end
        elseif key == "FEE" then
            local fa = (a.feeMode == "TIPS") and 0 or (a.feeCopper or 0)
            local fb = (b.feeMode == "TIPS") and 0 or (b.feeCopper or 0)
            if fa ~= fb then cmp = (fa < fb) and -1 or 1 end
        else
            local ra = (a.starCount and a.starCount > 0) and (a.starSum / a.starCount) or 0
            local rb = (b.starCount and b.starCount > 0) and (b.starSum / b.starCount) or 0
            if ra ~= rb then
                cmp = (ra < rb) and -1 or 1
            elseif (a.starCount or 0) ~= (b.starCount or 0) then
                cmp = ((a.starCount or 0) < (b.starCount or 0)) and -1 or 1
            end
        end
        if cmp ~= 0 then
            return asc and (cmp < 0) or (cmp > 0)
        end
        return str_lower(FB:GetDisplayName(a)) < str_lower(FB:GetDisplayName(b))
    end)
end

function FB:ToggleSortColumn(colKey)
    local s = self:GetSettings()
    if s.sortKey == colKey then
        s.sortAsc = not (s.sortAsc == true)
    else
        s.sortKey = colKey
        s.sortAsc = (colKey ~= "RATING")
    end
    self.uiState.scrollOffset = 0
    self:RefreshSortHeaderLabels()
    self:RefreshMarketRows()
    self:RefreshLFGEmbedPanel()
end

function FB:RefreshSortHeaderLabels()
    local s = self:GetSettings()
    local curKey = s.sortKey or "RATING"
    local arrow = (s.sortAsc == true) and " [^]" or " [v]"
    if self.mainFrame and self.mainFrame.sortHeaders then
        for _, h in ipairs(self.mainFrame.sortHeaders) do
            if h.key == curKey then
                h.fs:SetText("|cff00aeff" .. h.label .. arrow .. "|r")
            else
                h.fs:SetText("|cfff5a623" .. h.label .. "|r")
            end
        end
    end
    if self.lfgEmbedPanel and self.lfgEmbedPanel.sortBtns then
        for _, sb in ipairs(self.lfgEmbedPanel.sortBtns) do
            if sb.key == curKey then
                sb.btn:SetText("|cff00aeff" .. sb.label .. ((s.sortAsc == true) and "^" or "v") .. "|r")
            else
                sb.btn:SetText(sb.label)
            end
        end
    end
end

function FB:MatchMyBagsLockboxes(quiet)
    local res = self:ScanBagsForLockboxes()
    self.uiState.matchedBoxCount = res.count or 0
    self.uiState.matchedBoxName = res.topBox
    self.uiState.matchedBoxSkill = res.maxSkill or 0
    if (res.count or 0) > 0 then
        self.uiState.profFilter = "LOCKPICKING"
        self.uiState.lockMinSkill = (self.Data and self.Data.GetTierForSkill) and self.Data:GetTierForSkill(res.maxSkill) or (res.maxSkill or 0)
        self.uiState.scrollOffset = 0
        if not quiet then
            self:Print(str_format(
                "Found |cfffff468%d locked box(es)|r in bags (highest: |cff00aeff%s|r, needs |cff4cff88%d+ Lockpicking|r). Filtered to qualified Rogues!",
                res.count, tostring(res.topBox or "Lockbox"), res.maxSkill or 0
            ))
        end
    else
        if not quiet then
            self:Print("No locked lockboxes or locked chests found in your bags right now.")
        end
    end
    self:RefreshMarketRows()
    self:RefreshLFGEmbedPanel()
    return res
end

local function BuildFilteredSellers()
    FB:GetLiveSellersSnapshot(rawSellersScratch)
    for i = #filtSellersScratch, 1, -1 do filtSellersScratch[i] = nil end
    local ui = FB.uiState
    local pf = ui.profFilter
    local minLP = tonumber(ui.lockMinSkill) or 0
    local q = str_lower(str_gsub(tostring(ui.searchText or ""), "^%s+", ""))
    local myCityLow = ""
    if ui.filterMyCity then
        local _, _, _, myCity = FB:GetPlayerLocation()
        myCityLow = str_lower(tostring(myCity or ""))
    end

    -- Check if user typed a numeric lockbox skill threshold or known lockbox name into search
    local qNum = tonumber(q)
    local qBoxSkill = nil
    if q ~= "" and FB.Data and FB.Data.MatchLockboxByName then
        qBoxSkill = FB.Data:MatchLockboxByName(q)
    end

    for i = 1, #rawSellersScratch do
        local s = rawSellersScratch[i]
        local pass = true

        -- Facet 1: Service Category
        if pf == "COOLDOWNS" then
            pass = (tonumber(s.cdMask) or 0) > 0
        elseif pf == "LOCKPICKING" then
            local hasLP = ((tonumber(s.lockpickSkill) or 0) > 0) or (FB.Data and FB.Data:MaskHasProf(s.profMask, "LOCKPICKING"))
            pass = hasLP
            if pass and minLP > 0 then
                pass = (tonumber(s.lockpickSkill) or 0) >= minLP
            end
        elseif pf ~= "ALL" and FB.Data and FB.Data.MaskHasProf then
            pass = FB.Data:MaskHasProf(s.profMask, pf)
        end

        -- Facet 2: Stackable Composable Filter Toggles
        if pass and ui.filterMyCity and myCityLow ~= "" then
            pass = (str_lower(tostring(s.city or "")) == myCityLow)
        end
        if pass and ui.filterFreeTips then
            pass = (s.feeMode == "TIPS" or (s.feeCopper or 0) <= 0)
        end
        if pass and ui.filterStar4 then
            local avg = (s.starCount and s.starCount > 0) and (s.starSum / s.starCount) or 0
            pass = (avg >= 4.0)
        end
        if pass and ui.filterAutoAccept then
            pass = (s.autoAccept == true)
        end

        -- Facet 3: Smart Search (Recipe/Enchant/Cooldown/Lockbox/Skill/Crafter/City)
        if pass and q ~= "" then
            local profTxt = FB.Data and FB.Data:FormatProfMaskPlain(s.profMask) or ""
            local cdTxt = FB.Data and FB.Data:FormatCooldownMask(s.cdMask) or ""
            local lpVal = tonumber(s.lockpickSkill) or 0
            local lpTxt = lpVal > 0 and ("lockpicking lock " .. tostring(lpVal) .. (s.lockpickDoors and " doors dungeon brd scholo strat dm sm" or "")) or ""
            local blob = str_lower(FB:GetDisplayName(s) .. " " .. tostring(s.name or "") .. " " .. tostring(s.city or "") .. " " .. tostring(s.subLabel or "") .. " " .. profTxt .. " " .. cdTxt .. " " .. lpTxt)
            local hit = str_find(blob, q, 1, true) ~= nil
            if (not hit) and qNum and qNum >= 1 and qNum <= 300 and lpVal >= qNum then
                hit = true
            end
            if (not hit) and qBoxSkill and lpVal >= qBoxSkill then
                hit = true
            end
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

    local cfg = FB:GetSettings()
    SortSellersList(filtSellersScratch, cfg.sortKey, cfg.sortAsc)
    return filtSellersScratch
end

local function BuildRequestPayloadForSeller(s)
    local ui = FB.uiState
    if ui.profFilter == "LOCKPICKING" or (ui.matchedBoxName and (tonumber(s.lockpickSkill) or 0) > 0) then
        if ui.matchedBoxName and ui.matchedBoxName ~= "" then
            return str_format("Unlock %s (%d Lockpicking)", tostring(ui.matchedBoxName), tonumber(ui.matchedBoxSkill) or 0), "LOCKPICKING"
        elseif (ui.lockMinSkill or 0) > 0 then
            return str_format("Lockpicking (%d+ Skill)", ui.lockMinSkill), "LOCKPICKING"
        end
        return "Lockpicking Service", "LOCKPICKING"
    end
    local q = ui.searchText ~= "" and ui.searchText or "Craft Service"
    local pKey = (ui.profFilter ~= "ALL" and ui.profFilter ~= "COOLDOWNS") and ui.profFilter or "ENCHANTING"
    return q, pKey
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

function FB:RefreshFilterButtonStates()
    local f = self.mainFrame
    if not f then return end
    local ui = self.uiState
    if f.catBtns then
        for _, cb in ipairs(f.catBtns) do
            cb.btn:SetText((ui.profFilter == cb.id) and ("|cff00aeff" .. cb.lbl .. "|r") or cb.lbl)
        end
    end
    if f.facetBtns then
        f.facetBtns.city:SetText(ui.filterMyCity and "|cff4cff88My City Only|r" or "My City Only")
        f.facetBtns.free:SetText(ui.filterFreeTips and "|cff4cff88Free/Tips|r" or "Free/Tips")
        f.facetBtns.star4:SetText(ui.filterStar4 and "|cff4cff884+ Stars|r" or "4+ Stars")
        f.facetBtns.auto:SetText(ui.filterAutoAccept and "|cff4cff88Auto-Accept|r" or "Auto-Accept")
    end
    if f.lockTierBtns then
        local showTiers = (ui.profFilter == "LOCKPICKING")
        for _, tb in ipairs(f.lockTierBtns) do
            if showTiers then
                tb.btn:SetText((ui.lockMinSkill == tb.val) and ("|cfffff468" .. tb.lbl .. "|r") or tb.lbl)
                tb.btn:Show()
            else
                tb.btn:Hide()
            end
        end
    end
    if f.bagMatchLbl then
        if (ui.matchedBoxCount or 0) > 0 and ui.matchedBoxName then
            f.bagMatchLbl:SetText(str_format("|cfffff468Bags:|r %dx |cff00aeff%s|r (Needs |cff4cff88%d+|r)", ui.matchedBoxCount, tostring(ui.matchedBoxName), ui.matchedBoxSkill or 0))
        else
            f.bagMatchLbl:SetText("|cff8aa2bcClick Match My Bags to auto-match locked boxes|r")
        end
    end
end

function FB:RefreshMarketRows()
    local f = self.mainFrame
    if not f or not f:IsShown() or self.uiState.activeTab ~= "market" then return end

    self:RefreshFilterButtonStates()
    self:RefreshSortHeaderLabels()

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
            row.crafterText:SetText(ColorName(self:GetDisplayName(s), s.classFile) .. autoTag)
            row.profText:SetText(FormatSellerServiceSummary(s))
            row.cityText:SetText("|cff00aeff" .. tostring(s.city or "City") .. "|r")
            local matsTag = (s.matsMode == "MY_MATS") and " |cff4cff88(Mats)|r" or ""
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
        f.emptyText:SetText("No matching crafters or lockpickers barking online right now.\nListening on hidden channel |cff00aeff" .. tostring(self:GetFactionChannelName()) .. "|r.\nTip: Toggle filters above or open your Profession window & click |cff4cff88Open for Business|r!")
        f.emptyText:Show()
    else
        f.emptyText:Hide()
    end
    f.scrollLabel:SetText(str_format("Showing %d-%d of %d live seller(s)", total > 0 and (off + 1) or 0, math_min(total, off + ROW_COUNT), total))
    f.prevBtn:SetEnabled(off > 0)
    f.nextBtn:SetEnabled(off < maxOff)
end

function FB:RefreshSellerPanel()
    local f = self.mainFrame
    if not f or not f.sellerCtrl then return end
    local c = f.sellerCtrl
    local s = self:GetSettings()
    c.barkBtn:SetText(self.barkingActive and "|cffff6b6bClose Shop (Stop Barking)|r" or "|cff4cff88Open for Business (Start Barking)|r")
    local profMask, bookCount, lpSkill = self:GetMyProfMaskAndBookCount()
    local cdMask = self:GetReadyCooldownsMask()
    local cdTxt = self.Data and self.Data:FormatCooldownMask(cdMask) or ""
    local lpTxt = (lpSkill and lpSkill > 0) and str_format("  |  Lockpicking: |cfffff468%d/300|r", lpSkill) or ""
    c.scanInfo:SetText(str_format(
        "Scanned Books: |cff00aeff%d recipes|r (%s)  |  Ready CDs: |cffffd100%s|r%s",
        bookCount,
        self.Data and self.Data:FormatProfMaskPlain(profMask) or "Open a profession window to scan",
        cdTxt ~= "" and cdTxt or "None ready",
        lpTxt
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
    if c.cbShowSecondName then c.cbShowSecondName:SetChecked(s.showSecondName == true) end
    if c.cbLockpickDoors then c.cbLockpickDoors:SetChecked(s.lockpickDoors == true) end
    if c.cbMonitorChatLeads then c.cbMonitorChatLeads:SetChecked(s.monitorChatLeads ~= false) end
    if c.cbAutoBarkCity then c.cbAutoBarkCity:SetChecked(s.autoBarkInCity ~= false) end
    local ms = tonumber(s.minBuyerRating) or 0
    c.minStarBtn:SetText(ms > 0 and str_format("Min Buyer Rating: %.1f+ Stars", ms) or "Min Buyer Rating: Any")
    c.themeBtn:SetText(self:GetActiveTheme() == "navy" and "Theme: IllusoryBias Navy & Gold" or "Theme: Standard WoW (Mastercraft Bronze)")
    if c.ignoreStatus then
        local ignCount = 0
        for _ in pairs(self:GetDB().privateIgnore) do ignCount = ignCount + 1 end
        c.ignoreStatus:SetText(str_format("Local Private Ignore List: |cfff5a623%d|r player(s)  |cff8aa2bc(Strictly local -- NEVER broadcast)|r", ignCount))
    end
    if c.notifyModeSettingBtn then
        local nm = s.notifyMode or "silent"
        local nLbl = (nm == "auto_once" and "Notify: 1x Opt-Out (60s)")
            or (nm == "manual" and "Notify: Manual Click")
            or "Notify: Silent (TOS Safe)"
        FitButtonSingleLine(c.notifyModeSettingBtn, nLbl, 8)
    end
    if c.optOutStatus then
        local blkCount = 0
        for _ in pairs(self:GetDB().blockedPlayers or {}) do blkCount = blkCount + 1 end
        local notCount = 0
        for _ in pairs(self:GetDB().notifiedPlayers or {}) do notCount = notCount + 1 end
        c.optOutStatus:SetText(str_format("Opt-Out Blocklist: |cffff6b6b%d|r  |  1-Time Notified Ledger: |cff4cff88%d|r  |  Peer App Users: |cff00aeffBehind-the-Scenes FBARK Mesh|r", blkCount, notCount))
    end
end

local OFFER_LIST_ROWS = 8
local OFFER_DETAIL_ROWS = 8
local GLOSSARY_ROWS = 10

local function FormatSecondsAgo(wallTs)
    local t = tonumber(wallTs) or 0
    local now = (type(time) == "function" and time()) or t
    local diff = math_max(0, now - t)
    if diff < 60 then return tostring(diff) .. "s ago" end
    if diff < 3600 then return tostring(math_floor(diff / 60)) .. "m ago" end
    return tostring(math_floor(diff / 3600)) .. "h ago"
end

function FB:CycleNotifyMode()
    local s = self:GetSettings()
    local cur = s.notifyMode or "silent"
    if cur == "silent" then s.notifyMode = "manual"
    elseif cur == "manual" then s.notifyMode = "auto_once"
    else s.notifyMode = "silent" end
    self:RefreshMainUI()
    return s.notifyMode
end

function FB:RefreshOffersPanel()
    local f = self.mainFrame
    if not f or not f.offersCtrl or not f.offersPanel:IsShown() then return end
    local c = f.offersCtrl
    local s = self:GetSettings()
    local ui = self.uiState
    local isWow = (self:GetActiveTheme() == "wow")

    self:ApplyThemeBackdrop(c.leftPane, "panel")
    self:ApplyThemeBackdrop(c.rightPane, "panel")

    local scanOn = (s.chatScannerEnabled ~= false)
    FitButtonSingleLine(c.scanToggleBtn, scanOn and "Scanner: ON" or "Scanner: OFF", 6)
    self:StyleMastercraftButton(c.scanToggleBtn, scanOn and "primary" or "neutral", scanOn)

    for _, rb in ipairs(c.roleBtns) do
        local act = (ui.offerRoleFilter == rb.id)
        local txt = act and ((isWow and "|cfff5d26b" or "|cff00aeff") .. rb.lbl .. "|r") or rb.lbl
        FitButtonSingleLine(rb.btn, txt, 6)
        self:StyleMastercraftButton(rb.btn, act and "primary" or "secondary", act)
    end

    for _, cb in ipairs(c.catBtns) do
        local act = (ui.offerCatFilter == cb.id)
        local txt = act and ((isWow and "|cfff5d26b" or "|cff00aeff") .. cb.lbl .. "|r") or cb.lbl
        FitButtonSingleLine(cb.btn, txt, 4)
        self:StyleMastercraftButton(cb.btn, act and "primary" or "secondary", act)
    end

    local nm = s.notifyMode or "silent"
    local nLbl = (nm == "auto_once" and "Notify: 1x Opt-Out (60s)")
        or (nm == "manual" and "Notify: Manual Click")
        or "Notify: Silent (TOS Safe)"
    FitButtonSingleLine(c.notifyModeBtn, nLbl, 6)
    self:StyleMastercraftButton(c.notifyModeBtn, (nm == "silent") and "secondary" or "primary", nm ~= "silent")

    local echoHidden = (s.hideProtocolWhispers ~= false)
    FitButtonSingleLine(c.hideEchoBtn, echoHidden and "Hide Echoes: ON" or "Hide Echoes: OFF", 6)
    self:StyleMastercraftButton(c.hideEchoBtn, "secondary", echoHidden)

    local chCfg = s.scanChannels or {}
    for _, chB in ipairs(c.chanBtns) do
        local on = (chCfg[chB.key] == true)
        local txt = on and ("|cff4cff88" .. chB.lbl .. "|r") or ("|cff888888" .. chB.lbl .. "|r")
        FitButtonSingleLine(chB.btn, txt, 4)
        self:StyleMastercraftButton(chB.btn, on and "secondary" or "neutral", false)
    end

    local list = self:GetFilteredChatListings(ui.offerRoleFilter, ui.offerCatFilter, ui.offerSearchText)
    local total = #list
    local maxOff = math_max(0, total - OFFER_LIST_ROWS)
    if ui.offerListOffset > maxOff then ui.offerListOffset = maxOff end
    if ui.offerListOffset < 0 then ui.offerListOffset = 0 end
    local off = ui.offerListOffset

    -- Auto-select most recent visible player if current selection disappeared
    local selectedEntry = nil
    if ui.selectedOfferKey then
        for i = 1, total do
            if list[i].canonKey == ui.selectedOfferKey then
                selectedEntry = list[i]
                break
            end
        end
    end
    if not selectedEntry and total > 0 then
        selectedEntry = list[1]
        ui.selectedOfferKey = selectedEntry.canonKey
        ui.offerDetailOffset = 0
    end

    for i = 1, OFFER_LIST_ROWS do
        local row = c.leftRows[i]
        local entry = list[off + i]
        if entry then
            row._entry = entry
            local isSel = (selectedEntry and entry.canonKey == selectedEntry.canonKey)
            if isWow then
                if isSel then
                    row.bg:SetColorTexture(0.24, 0.175, 0.08, 0.88)
                    row.hairTop:SetColorTexture(0.88, 0.70, 0.30, 0.85)
                else
                    row.bg:SetColorTexture(0.14, 0.105, 0.07, (i % 2 == 0) and 0.68 or 0.46)
                    row.hairTop:SetColorTexture(0.43, 0.32, 0.17, 0.28)
                end
            else
                row.bg:SetColorTexture(isSel and 0.12 or 1, isSel and 0.28 or 1, isSel and 0.48 or 1, isSel and 0.88 or ((i % 2 == 0) and 0.06 or 0.03))
                row.hairTop:SetColorTexture(0.22, 0.44, 0.72, isSel and 0.85 or 0.22)
            end

            local hasOff = #(entry.offerings or {}) > 0 or (entry.bookLink ~= nil)
            local hasWtb = #(entry.wtb or {}) > 0
            local roleBadge
            if hasOff and hasWtb then
                local pShort = (entry.primaryProf and self.Data and self.Data:GetProfessionByKey(entry.primaryProf) and self.Data:GetProfessionByKey(entry.primaryProf).short) or "Offer"
                roleBadge = "|cfff2c247[" .. pShort .. "|r+|cff38bdf8WTB]|r"
            elseif hasWtb then
                roleBadge = "|cff38bdf8[BUYER: WTB]|r"
            else
                local pName = (entry.primaryProf and self.Data and self.Data:GetProfessionByKey(entry.primaryProf) and self.Data:GetProfessionByKey(entry.primaryProf).name)
                    or entry.bookProfName or "Seller"
                roleBadge = "|cff4cff88[" .. pName .. "]|r"
            end
            local bookTag = entry.bookLink and " |cffffd000[Book]|r" or ""
            local confTag = (entry.status == "confirmed") and " |cff4cff88[OK]|r" or ""
            local nameCol = isWow and "|cfffff5e6" or "|cffffffff"
            row.line1:SetText(nameCol .. tostring(entry.displayName or entry.wireName) .. "|r " .. roleBadge .. bookTag .. confTag)

            local counts = {}
            if #(entry.offerings or {}) > 0 then tbl_insert(counts, tostring(#entry.offerings) .. " offer" .. (#entry.offerings == 1 and "" or "s")) end
            if #(entry.wtb or {}) > 0 then tbl_insert(counts, tostring(#entry.wtb) .. " WTB") end
            local cntStr = (#counts > 0) and tbl_concat(counts, " · ") or "Book"
            local subCol = isWow and "|cffaea18f" or "|cff9bb3cc"
            row.line2:SetText(subCol .. tostring(entry.location or "Trade") .. " · " .. cntStr .. " · " .. FormatSecondsAgo(entry.lastUpdated) .. "|r")
            self:StyleMastercraftButton(row.wBtn, "secondary", false)
            row:Show()
        else
            row._entry = nil
            row:Hide()
        end
    end

    c.leftCountLbl:SetText(str_format("%d-%d of %d", total > 0 and (off + 1) or 0, math_min(total, off + OFFER_LIST_ROWS), total))
    c.leftPrevBtn:SetEnabled(off > 0); self:StyleMastercraftButton(c.leftPrevBtn, off > 0 and "secondary" or "neutral", false)
    c.leftNextBtn:SetEnabled(off < maxOff); self:StyleMastercraftButton(c.leftNextBtn, off < maxOff and "secondary" or "neutral", false)

    if total == 0 then
        c.leftEmptyLbl:SetText(scanOn
            and "Listening silently to Trade / World / Yell...\nClick |cfff2c247Sample|r (or |cff00aeff/barker scan test|r) to preview live!"
            or "Chat Scanner is currently PAUSED.\nClick |cfff2c247Scanner: OFF|r above to resume.")
        c.leftEmptyLbl:Show()
    else
        c.leftEmptyLbl:Hide()
    end

    -- Populate Right Selected Player Detail Pane
    if not selectedEntry then
        c.detailTitle:SetText(isWow and "|cfffff5e6Select a Crafter, Seller, or Buyer|r" or "|cfff5a623Select a Crafter, Seller, or Buyer|r")
        c.detailSub:SetText("|cffaea18fClick Sample (/barker scan test) to preview Shadøw Night & Milkyy Man!|r")
        c.openBookBtn:SetEnabled(false); FitButtonSingleLine(c.openBookBtn, "No Linked Book", 6); self:StyleMastercraftButton(c.openBookBtn, "neutral", false)
        c.whisperSelBtn:SetEnabled(false); self:StyleMastercraftButton(c.whisperSelBtn, "neutral", false)
        c.notifySelBtn:SetEnabled(false); FitButtonSingleLine(c.notifySelBtn, "Notify", 6); self:StyleMastercraftButton(c.notifySelBtn, "neutral", false)
        c.blockSelBtn:SetEnabled(false); self:StyleMastercraftButton(c.blockSelBtn, "neutral", false)
        for i = 1, OFFER_DETAIL_ROWS do c.detailRows[i]:Hide() end
        c.rawBarkFS:SetText("")
        c.detailCountLbl:SetText("0 items")
        c.detailPrevBtn:SetEnabled(false); self:StyleMastercraftButton(c.detailPrevBtn, "neutral", false)
        c.detailNextBtn:SetEnabled(false); self:StyleMastercraftButton(c.detailNextBtn, "neutral", false)
        return
    end

    c._selectedEntry = selectedEntry
    local pObj = selectedEntry.primaryProf and self.Data and self.Data:GetProfessionByKey(selectedEntry.primaryProf) or nil
    local profHeader = (pObj and pObj.name) or selectedEntry.bookProfName
        or ((#(selectedEntry.wtb or {}) > 0 and #(selectedEntry.offerings or {}) == 0) and "Buyer (WTB)" or "Seller & Buyer")
    local hdrCol = isWow and "|cfffff5e6" or "|cffffffff"
    local goldCol = isWow and "|cfff2c247" or "|cfff5a623"
    c.detailTitle:SetText(hdrCol .. tostring(selectedEntry.displayName or selectedEntry.wireName) .. "|r  —  " .. goldCol .. tostring(profHeader) .. "|r")

    local statusTxt = (selectedEntry.status == "confirmed" and "|cff4cff88Confirmed [OK]|r")
        or (selectedEntry.hasApp and "|cff00aeffForeverBarker User|r")
        or (self:GetDB().notifiedPlayers[selectedEntry.canonKey] and "|cfff2c247Notified (1x)|r")
        or "Listed Silently"
    local polTxt = selectedEntry.generalPolicy and ("  ·  Terms: " .. goldCol .. selectedEntry.generalPolicy .. "|r") or ""
    c.detailSub:SetText("|cffaea18fLoc:|r |cff00aeff" .. tostring(selectedEntry.location or "Unknown") .. "|r  ·  |cffaea18fCh:|r " .. tostring(selectedEntry.lastChannel or "Trade") .. "  ·  " .. statusTxt .. polTxt)

    if selectedEntry.bookLink and selectedEntry.bookLinkPayload then
        local bName = selectedEntry.bookProfName or (pObj and pObj.name) or "Recipe"
        c.openBookBtn:SetEnabled(true)
        FitButtonSingleLine(c.openBookBtn, "Open [" .. tostring(bName) .. "] Book", 6)
        self:StyleMastercraftButton(c.openBookBtn, "primary", true)
    else
        c.openBookBtn:SetEnabled(false)
        FitButtonSingleLine(c.openBookBtn, "No Recipe Book Link", 6)
        self:StyleMastercraftButton(c.openBookBtn, "neutral", false)
    end

    c.whisperSelBtn:SetEnabled(true); self:StyleMastercraftButton(c.whisperSelBtn, "secondary", false)
    c.blockSelBtn:SetEnabled(true); self:StyleMastercraftButton(c.blockSelBtn, "secondary", false)

    local canNotify = self:CanSendDiscreetNotifyNow(selectedEntry.canonKey, true)
    if selectedEntry.status == "confirmed" then
        c.notifySelBtn:SetEnabled(false); FitButtonSingleLine(c.notifySelBtn, "Confirmed [OK]", 6); self:StyleMastercraftButton(c.notifySelBtn, "neutral", false)
    elseif selectedEntry.hasApp or self.knownAppUsers[selectedEntry.canonKey] then
        c.notifySelBtn:SetEnabled(false); FitButtonSingleLine(c.notifySelBtn, "Has App", 6); self:StyleMastercraftButton(c.notifySelBtn, "neutral", false)
    elseif self:GetDB().notifiedPlayers[selectedEntry.canonKey] then
        c.notifySelBtn:SetEnabled(false); FitButtonSingleLine(c.notifySelBtn, "Notified (1x)", 6); self:StyleMastercraftButton(c.notifySelBtn, "neutral", false)
    else
        c.notifySelBtn:SetEnabled(canNotify == true); FitButtonSingleLine(c.notifySelBtn, "Notify Opt-Out", 6); self:StyleMastercraftButton(c.notifySelBtn, canNotify and "secondary" or "neutral", false)
    end

    -- Build combined detail lines: [Book Row] -> Seller Offerings -> Buyer WTB Items
    local detailItems = {}
    if selectedEntry.bookLink and selectedEntry.bookLinkPayload then
        local bName = selectedEntry.bookProfName or (pObj and pObj.name) or "Profession"
        tbl_insert(detailItems, {
            rowKind = "BOOK",
            text = "|cffffd000[Book]|r Open their |cffffd000[" .. tostring(bName) .. "]|r Recipe Book |cffaea18f(Click to Open)|r",
        })
    end
    for i = 1, #(selectedEntry.offerings or {}) do
        local o = selectedEntry.offerings[i]
        local bullet = (o.kind == "REAGENT_SUPPLY") and "|cff4cff88[Mats]|r " or (goldCol .. "•|r ")
        local txtCol = isWow and "|cfffff5e6" or "|cffffffff"
        tbl_insert(detailItems, {
            rowKind = "OFFER",
            item = o,
            text = bullet .. txtCol .. tostring(o.displayLine or o.name) .. "|r",
        })
    end
    for i = 1, #(selectedEntry.wtb or {}) do
        local w = selectedEntry.wtb[i]
        local haveCnt = self:GetPlayerBagItemCount(w.itemID, w.itemName)
        local haveBadge = (haveCnt > 0) and ("  |cff4cff88[You Have: " .. tostring(haveCnt) .. "]|r") or ""
        local txtCol = isWow and "|cfffff5e6" or "|cffffffff"
        tbl_insert(detailItems, {
            rowKind = "WTB",
            item = w,
            text = "|cff38bdf8[WTB]|r " .. txtCol .. tostring(w.displayLine or w.itemName) .. "|r" .. haveBadge,
        })
    end

    local dTotal = #detailItems
    local dMaxOff = math_max(0, dTotal - OFFER_DETAIL_ROWS)
    if ui.offerDetailOffset > dMaxOff then ui.offerDetailOffset = dMaxOff end
    if ui.offerDetailOffset < 0 then ui.offerDetailOffset = 0 end
    local dOff = ui.offerDetailOffset

    for i = 1, OFFER_DETAIL_ROWS do
        local dr = c.detailRows[i]
        local dItem = detailItems[dOff + i]
        if dItem then
            dr._detail = dItem
            dr._entry = selectedEntry
            if isWow then
                dr.bg:SetColorTexture(0.14, 0.105, 0.07, (i % 2 == 0) and 0.65 or 0.42)
                dr.lineBot:SetColorTexture(0.43, 0.32, 0.17, 0.24)
            else
                dr.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.055 or 0.025)
                dr.lineBot:SetColorTexture(0.22, 0.44, 0.72, 0.20)
            end
            dr.fs:SetText(dItem.text)
            dr:Show()
        else
            dr._detail = nil
            dr._entry = nil
            dr:Hide()
        end
    end

    local rawLines = {}
    if selectedEntry.rawOfferBark then tbl_insert(rawLines, "Offer: " .. selectedEntry.rawOfferBark) end
    if selectedEntry.rawWtbBark then tbl_insert(rawLines, "WTB: " .. selectedEntry.rawWtbBark) end
    local rawJoined = tbl_concat(rawLines, "  ||  ")
    if #rawJoined > 165 then rawJoined = str_sub(rawJoined, 1, 162) .. "..." end
    c.rawBarkFS:SetText("|cffaea18fRaw Bark:|r " .. rawJoined)

    c.detailCountLbl:SetText(str_format("Items %d-%d of %d (Click row to pre-fill whisper)", dTotal > 0 and (dOff + 1) or 0, math_min(dTotal, dOff + OFFER_DETAIL_ROWS), dTotal))
    c.detailPrevBtn:SetEnabled(dOff > 0); self:StyleMastercraftButton(c.detailPrevBtn, dOff > 0 and "secondary" or "neutral", false)
    c.detailNextBtn:SetEnabled(dOff < dMaxOff); self:StyleMastercraftButton(c.detailNextBtn, dOff < dMaxOff and "secondary" or "neutral", false)
end

function FB:RefreshGlossaryPanel()
    local f = self.mainFrame
    if not f or not f.glossaryCtrl or not f.glossaryPanel:IsShown() then return end
    local g = f.glossaryCtrl
    local ui = self.uiState
    local isWow = (self:GetActiveTheme() == "wow")

    for _, gb in ipairs(g.groupBtns) do
        local act = (ui.glossaryGroup == gb.id)
        local txt = act and ((isWow and "|cfff5d26b" or "|cff00aeff") .. gb.lbl .. "|r") or gb.lbl
        FitButtonSingleLine(gb.btn, txt, 4)
        self:StyleMastercraftButton(gb.btn, act and "primary" or "secondary", act)
    end

    local rows, totalAliases = {}, 0
    if self.Data and self.Data.GetGlossaryEntries then
        rows, totalAliases = self.Data:GetGlossaryEntries(ui.glossarySearch, ui.glossaryGroup, self:GetDB().customAliases)
    end
    g.statsLbl:SetText(str_format("|cfff2c247%d|r Mapped Aliases", totalAliases))

    local total = #rows
    local maxOff = math_max(0, total - GLOSSARY_ROWS)
    if ui.glossaryOffset > maxOff then ui.glossaryOffset = maxOff end
    if ui.glossaryOffset < 0 then ui.glossaryOffset = 0 end
    local off = ui.glossaryOffset

    for i = 1, GLOSSARY_ROWS do
        local r = g.rows[i]
        local item = rows[off + i]
        if item then
            if isWow then
                r.bg:SetColorTexture(0.14, 0.105, 0.07, (i % 2 == 0) and 0.65 or 0.42)
            else
                r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.055 or 0.025)
            end
            local shortTxt = tostring(item.shorthand or "")
            if #shortTxt > 34 then shortTxt = str_sub(shortTxt, 1, 31) .. "..." end
            r.colShort:SetText("|cfff2c247" .. shortTxt .. "|r")
            r.colCanon:SetText((isWow and "|cfffff5e6" or "|cff00aeff") .. tostring(item.canonical or "") .. "|r")
            local meanTxt = tostring(item.meaning or "")
            if #meanTxt > 58 then meanTxt = str_sub(meanTxt, 1, 55) .. "..." end
            r.colMean:SetText("|cffaea18f" .. meanTxt .. "|r")
            r:Show()
        else
            r:Hide()
        end
    end

    g.pageLbl:SetText(str_format("Showing %d-%d of %d terms", total > 0 and (off + 1) or 0, math_min(total, off + GLOSSARY_ROWS), total))
    g.prevBtn:SetEnabled(off > 0); self:StyleMastercraftButton(g.prevBtn, off > 0 and "secondary" or "neutral", false)
    g.nextBtn:SetEnabled(off < maxOff); self:StyleMastercraftButton(g.nextBtn, off < maxOff and "secondary" or "neutral", false)
end

function FB:RefreshMainUI()
    local f = self.mainFrame
    if not f or not f:IsShown() then return end
    self:ApplyThemeBackdrop(f, "window", f.closeBtn)
    self:ApplyThemeBackdrop(f.offersPanel, "panel")
    self:ApplyThemeBackdrop(f.mktPanel, "panel")
    self:ApplyThemeBackdrop(f.sellerPanel, "panel")
    self:ApplyThemeBackdrop(f.glossaryPanel, "panel")

    local _, bookCount = self:GetMyProfMaskAndBookCount()
    local _, _, _, city = self:GetPlayerLocation()
    local shopLabel = "|cff9bb3ccClosed|r"
    if self.barkingActive then
        local blocked, reason = self:GetBarkingBlockReason()
        if blocked then
            local pTag = (reason == "PAUSED_COMBAT" and "Combat")
                or (reason == "PAUSED_FLIGHT" and "Flight")
                or (reason == "PAUSED_INSTANCE" and "Instance")
                or "Paused"
            shopLabel = "|cfff5a623PAUSED (" .. pTag .. ")|r"
        else
            shopLabel = "|cff4cff88OPEN FOR BUSINESS|r"
        end
    end
    local selfNote = ""
    if self.selfLastChatBarkStatus and type(self.selfLastChatBarkStatus.summary) == "string" and self.selfLastChatBarkStatus.summary ~= "" then
        selfNote = "  |  |cff4cff88Your Bark Synced (" .. self.selfLastChatBarkStatus.summary .. ")|r"
    end
    f.statusBar:SetText(str_format(
        "Location: |cff00aeff%s|r  |  Live Chat Listings: |cfff2c247%d|r  |  Scanned Recipes: |cfff5a623%d|r  |  Shop: %s%s",
        tostring(city), #(self.chatListingOrder or {}), bookCount, shopLabel, selfNote
    ))

    local tab = self.uiState.activeTab or "offers"
    if f.topTabs then
        for _, tb in ipairs(f.topTabs) do
            local isAct = (tb.id == tab)
            self:StyleMastercraftButton(tb.btn, isAct and "primary" or "secondary", isAct)
        end
    end

    f.offersPanel:SetShown(tab == "offers")
    f.mktPanel:SetShown(tab == "market")
    f.sellerPanel:SetShown(tab == "seller")
    f.glossaryPanel:SetShown(tab == "glossary")

    if tab == "offers" then
        self:RefreshOffersPanel()
    elseif tab == "seller" then
        self:RefreshSellerPanel()
    elseif tab == "glossary" then
        self:RefreshGlossaryPanel()
    else
        self:RefreshMarketRows()
    end

    self:SkinChildControlsForTheme(f, f.closeBtn)
end

function FB:EnsureMainFrame()
    if self.mainFrame then return self.mainFrame end
    local f = CreateThemedFrame("Frame", "ForeverBarkerMainFrame", UIParent)
    f:SetSize(828, 596)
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
    title:SetText("|cff00aeffForeverBarker|r |cfff2c247Live Chat Offer Processor & Crafter Market|r |cffaea18f(v" .. self.VERSION .. ")|r")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -3, -3)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    f.statusBar = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.statusBar:SetPoint("TOPLEFT", 14, -40)
    LockSingleLine(f.statusBar)

    -- Top Navigation Tab Strip (strictly non-overlapping across 828px!)
    local tabOffers = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabOffers:SetSize(136, 24)
    tabOffers:SetPoint("TOPLEFT", 14, -58)
    FitButtonSingleLine(tabOffers, "Live Offers (Chat)", 6)
    tabOffers:SetScript("OnClick", function() FB.uiState.activeTab = "offers"; FB:RefreshMainUI() end)

    local tabMkt = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabMkt:SetSize(132, 24)
    tabMkt:SetPoint("LEFT", tabOffers, "RIGHT", 6, 0)
    FitButtonSingleLine(tabMkt, "Crafter Beacons", 6)
    tabMkt:SetScript("OnClick", function() FB.uiState.activeTab = "market"; FB:RefreshMainUI() end)

    local tabSel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabSel:SetSize(136, 24)
    tabSel:SetPoint("LEFT", tabMkt, "RIGHT", 6, 0)
    FitButtonSingleLine(tabSel, "Barker & Settings", 6)
    tabSel:SetScript("OnClick", function() FB.uiState.activeTab = "seller"; FB:RefreshMainUI() end)

    local tabTerms = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabTerms:SetSize(126, 24)
    tabTerms:SetPoint("LEFT", tabSel, "RIGHT", 6, 0)
    FitButtonSingleLine(tabTerms, "Terms Glossary", 6)
    tabTerms:SetScript("OnClick", function() FB.uiState.activeTab = "glossary"; FB:RefreshMainUI() end)

    local tabStats = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabStats:SetSize(128, 24)
    tabStats:SetPoint("LEFT", tabTerms, "RIGHT", 6, 0)
    FitButtonSingleLine(tabStats, "Top-100 & Graphs", 6)
    tabStats:SetScript("OnClick", function() if FB.ToggleStatsUI then FB:ToggleStatsUI() end end)

    local tabGuide = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tabGuide:SetSize(96, 24)
    tabGuide:SetPoint("TOPRIGHT", -14, -58)
    FitButtonSingleLine(tabGuide, "? Guide", 6)
    tabGuide:SetScript("OnClick", function() FB:ShowGuide(1) end)

    f.topTabs = {
        { id = "offers",   btn = tabOffers },
        { id = "market",   btn = tabMkt },
        { id = "seller",   btn = tabSel },
        { id = "glossary", btn = tabTerms },
    }

    -- ========================================================================
    -- PANEL 0 (FU-135): Live Chat Crafter, Seller & Buyer (WTB) Offer Processor
    -- ========================================================================
    local offersPanel = CreateThemedFrame("Frame", nil, f)
    offersPanel:SetPoint("TOPLEFT", 12, -88)
    offersPanel:SetPoint("BOTTOMRIGHT", -12, 12)
    f.offersPanel = offersPanel

    local oc = {}
    f.offersCtrl = oc

    -- Row 1: Scanner Toggle + Role Filter (All | Crafters & Sellers | Buyers WTB) + Search + Sample + Clear
    oc.scanToggleBtn = CreateFrame("Button", nil, offersPanel, "UIPanelButtonTemplate")
    oc.scanToggleBtn:SetSize(108, 22)
    oc.scanToggleBtn:SetPoint("TOPLEFT", 10, -8)
    oc.scanToggleBtn:SetScript("OnClick", function()
        local s = FB:GetSettings()
        s.chatScannerEnabled = (s.chatScannerEnabled == false)
        FB:RefreshOffersPanel()
    end)

    local roleDefs = {
        { id = "ALL",     lbl = "All",                x = 124, w = 44 },
        { id = "SELLERS", lbl = "Crafters & Sellers", x = 172, w = 124 },
        { id = "BUYERS",  lbl = "Buyers (WTB)",       x = 300, w = 102 },
    }
    oc.roleBtns = {}
    for _, rd in ipairs(roleDefs) do
        local rb = CreateFrame("Button", nil, offersPanel, "UIPanelButtonTemplate")
        rb:SetSize(rd.w, 22)
        rb:SetPoint("TOPLEFT", rd.x, -8)
        FitButtonSingleLine(rb, rd.lbl, 6)
        rb:SetScript("OnClick", function()
            FB.uiState.offerRoleFilter = rd.id
            FB.uiState.offerListOffset = 0
            FB:RefreshOffersPanel()
        end)
        tbl_insert(oc.roleBtns, { id = rd.id, lbl = rd.lbl, btn = rb })
    end

    local offerSearchBox = CreateFrame("EditBox", nil, offersPanel, "InputBoxTemplate")
    offerSearchBox:SetSize(232, 20)
    offerSearchBox:SetPoint("TOPLEFT", 414, -9)
    offerSearchBox:SetAutoFocus(false)
    self:StyleMastercraftInputBox(offerSearchBox, "Search player, enchant, WTB...")
    offerSearchBox:SetScript("OnTextChanged", function(selfBox)
        if not FB.mainFrame or not FB.mainFrame:IsShown() then return end
        local txt = selfBox:GetText() or ""
        if txt == FB.uiState.offerSearchText then return end
        FB.uiState.offerSearchText = txt
        FB.uiState.offerListOffset = 0
        FB:RefreshOffersPanel()
    end)
    offerSearchBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)
    oc.offerSearchBox = offerSearchBox

    local sampleBtn = CreateFrame("Button", nil, offersPanel, "UIPanelButtonTemplate")
    sampleBtn:SetSize(72, 22)
    sampleBtn:SetPoint("TOPLEFT", 656, -8)
    FitButtonSingleLine(sampleBtn, "Sample", 6)
    sampleBtn:SetScript("OnClick", function()
        FB:InjectSampleChatOffers()
        FB:RefreshMainUI()
    end)
    sampleBtn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        GameTooltip:AddLine("Load Realistic Live-Chat Preview (/barker scan test)")
        GameTooltip:AddLine("Silently previews Shadøw Night's Enchanting bark + book, Milkyy Man's Enchanting + WTB 3x Nexus Crystal, and Location parsing (0 network traffic).", 0.88, 0.90, 0.95, true)
        GameTooltip:Show()
    end)
    sampleBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    oc.sampleBtn = sampleBtn

    local clearBtn = CreateFrame("Button", nil, offersPanel, "UIPanelButtonTemplate")
    clearBtn:SetSize(60, 22)
    clearBtn:SetPoint("TOPLEFT", 734, -8)
    FitButtonSingleLine(clearBtn, "Clear", 6)
    clearBtn:SetScript("OnClick", function()
        FB:ClearAllChatListings()
    end)
    oc.clearBtn = clearBtn

    -- Row 2: 9 Category / Profession Filter Pills
    local offerCatDefs = {
        { id = "ALL",            lbl = "All",               w = 40 },
        { id = "ENCHANTING",     lbl = "Enchanting",        w = 78 },
        { id = "ALCHEMY",        lbl = "Alchemy",           w = 68 },
        { id = "BLACKSMITHING",  lbl = "Blacksmithing",     w = 96 },
        { id = "ENGINEERING",    lbl = "Engineering",       w = 86 },
        { id = "LEATHERWORKING", lbl = "Leatherwork",       w = 90 },
        { id = "TAILORING",      lbl = "Tailoring",         w = 70 },
        { id = "PORTALS_LOCKS",  lbl = "Portals/Locks",     w = 96 },
        { id = "MATERIALS",      lbl = "Materials / Items", w = 124 },
    }
    oc.catBtns = {}
    local ocx = 10
    for _, cd in ipairs(offerCatDefs) do
        local b = CreateFrame("Button", nil, offersPanel, "UIPanelButtonTemplate")
        b:SetSize(cd.w, 20)
        b:SetPoint("TOPLEFT", ocx, -34)
        FitButtonSingleLine(b, cd.lbl, 4)
        b:SetScript("OnClick", function()
            FB.uiState.offerCatFilter = cd.id
            FB.uiState.offerListOffset = 0
            FB:RefreshOffersPanel()
        end)
        tbl_insert(oc.catBtns, { id = cd.id, lbl = cd.lbl, btn = b })
        ocx = ocx + cd.w + 4
    end

    -- Row 3: Discreet Behind-the-Scenes Notification Mode + Echo Hider + Channel Toggles
    oc.notifyModeBtn = CreateFrame("Button", nil, offersPanel, "UIPanelButtonTemplate")
    oc.notifyModeBtn:SetSize(232, 20)
    oc.notifyModeBtn:SetPoint("TOPLEFT", 10, -58)
    oc.notifyModeBtn:SetScript("OnClick", function() FB:CycleNotifyMode() end)
    oc.notifyModeBtn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        GameTooltip:AddLine("Discreet Behind-the-Scenes Notification Mode (100% TOS Safe)")
        GameTooltip:AddLine("• Silent (Default): 0 automatic whispers; all sync runs invisibly via FBARK addon packets.\n• Manual Click: Only sends when you click [Notify Opt-Out] on a listing.\n• 1x Opt-Out (60s): Hardware-piggybacked, peer-deduped (CLAIM/EXISTS), once per player, never in combat/instances, never to existing listings or app users!", 0.90, 0.88, 0.82, true)
        GameTooltip:Show()
    end)
    oc.notifyModeBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    oc.hideEchoBtn = CreateFrame("Button", nil, offersPanel, "UIPanelButtonTemplate")
    oc.hideEchoBtn:SetSize(136, 20)
    oc.hideEchoBtn:SetPoint("TOPLEFT", 248, -58)
    oc.hideEchoBtn:SetScript("OnClick", function()
        local s = FB:GetSettings()
        s.hideProtocolWhispers = (s.hideProtocolWhispers == false)
        FB:RefreshOffersPanel()
    end)
    oc.hideEchoBtn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        GameTooltip:AddLine("Discreet Whisper Echo Filter (DBM/WIM Style)")
        GameTooltip:AddLine("Suppresses outgoing [ForeverBarker] listing notices and exact single-word YES/NO/BLOCK control replies from cluttering your chat box while letting 100% of normal conversation whispers pass through.", 0.90, 0.88, 0.82, true)
        GameTooltip:Show()
    end)
    oc.hideEchoBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    local chanDefs = {
        { key = "trade",   lbl = "Trade",   w = 56 },
        { key = "world",   lbl = "World",   w = 56 },
        { key = "general", lbl = "General", w = 64 },
        { key = "yell",    lbl = "Yell",    w = 50 },
        { key = "say",     lbl = "Say",     w = 46 },
        { key = "guild",   lbl = "Guild",   w = 54 },
    }
    oc.chanBtns = {}
    local chx = 396
    for _, chd in ipairs(chanDefs) do
        local b = CreateFrame("Button", nil, offersPanel, "UIPanelButtonTemplate")
        b:SetSize(chd.w, 20)
        b:SetPoint("TOPLEFT", chx, -58)
        b:SetScript("OnClick", function()
            local sc = FB:GetSettings().scanChannels
            sc[chd.key] = not (sc[chd.key] == true)
            FB:RefreshOffersPanel()
        end)
        tbl_insert(oc.chanBtns, { key = chd.key, lbl = chd.lbl, btn = b })
        chx = chx + chd.w + 4
    end

    -- Split View Left: Deduplicated Player List (316 x 402)
    local leftPane = CreateThemedFrame("Frame", nil, offersPanel)
    leftPane:SetSize(316, 402)
    leftPane:SetPoint("TOPLEFT", 10, -84)
    leftPane:EnableMouseWheel(true)
    leftPane:SetScript("OnMouseWheel", function(_, d)
        FB.uiState.offerListOffset = FB.uiState.offerListOffset - d
        FB:RefreshOffersPanel()
    end)
    oc.leftPane = leftPane

    local leftHdr = leftPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    leftHdr:SetPoint("TOPLEFT", 8, -6)
    leftHdr:SetText("|cfff2c247Crafters, Sellers & Buyers (Most Recent)|r")

    oc.leftRows = {}
    for i = 1, OFFER_LIST_ROWS do
        local row = CreateFrame("Frame", nil, leftPane)
        row:SetSize(300, 40)
        row:SetPoint("TOPLEFT", 8, -24 - (i - 1) * 43)

        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(row)
        row.bg = bg

        local hairTop = row:CreateTexture(nil, "BORDER")
        hairTop:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        hairTop:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
        hairTop:SetHeight(1)
        row.hairTop = hairTop

        -- Non-overlapping select area (x = 0..262) + disjoint [W] whisper button (x = 266..298)
        local selBtn = CreateFrame("Button", nil, row)
        selBtn._skipMcButtonSkin = true
        selBtn:SetSize(262, 40)
        selBtn:SetPoint("TOPLEFT", 0, 0)
        local hl = selBtn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(selBtn)
        hl:SetColorTexture(1, 0.85, 0.45, 0.10)
        selBtn:SetScript("OnClick", function()
            if row._entry then
                FB.uiState.selectedOfferKey = row._entry.canonKey
                FB.uiState.offerDetailOffset = 0
                FB:RefreshOffersPanel()
            end
        end)
        row.selBtn = selBtn

        row.line1 = selBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.line1:SetPoint("TOPLEFT", 6, -4)
        row.line1:SetPoint("RIGHT", -4, 0)
        row.line1:SetJustifyH("LEFT")
        LockSingleLine(row.line1)

        row.line2 = selBtn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.line2:SetPoint("BOTTOMLEFT", 6, 4)
        row.line2:SetPoint("RIGHT", -4, 0)
        row.line2:SetJustifyH("LEFT")
        LockSingleLine(row.line2)

        local wBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        wBtn:SetSize(32, 22)
        wBtn:SetPoint("TOPRIGHT", -2, -9)
        FitButtonSingleLine(wBtn, "W", 2)
        wBtn:SetScript("OnClick", function()
            if row._entry then FB:PrefillOfferWhisper(row._entry, nil, false) end
        end)
        row.wBtn = wBtn

        row:Hide()
        oc.leftRows[i] = row
    end

    oc.leftEmptyLbl = leftPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    oc.leftEmptyLbl:SetPoint("CENTER", 0, 0)
    oc.leftEmptyLbl:SetWidth(284)
    oc.leftEmptyLbl:SetJustifyH("CENTER")

    oc.leftCountLbl = leftPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    oc.leftCountLbl:SetPoint("BOTTOMLEFT", 8, 8)

    oc.leftNextBtn = CreateFrame("Button", nil, leftPane, "UIPanelButtonTemplate")
    oc.leftNextBtn:SetSize(54, 18)
    oc.leftNextBtn:SetPoint("BOTTOMRIGHT", -8, 6)
    FitButtonSingleLine(oc.leftNextBtn, "Next >", 4)
    oc.leftNextBtn:SetScript("OnClick", function()
        FB.uiState.offerListOffset = FB.uiState.offerListOffset + OFFER_LIST_ROWS
        FB:RefreshOffersPanel()
    end)

    oc.leftPrevBtn = CreateFrame("Button", nil, leftPane, "UIPanelButtonTemplate")
    oc.leftPrevBtn:SetSize(54, 18)
    oc.leftPrevBtn:SetPoint("RIGHT", oc.leftNextBtn, "LEFT", -4, 0)
    FitButtonSingleLine(oc.leftPrevBtn, "< Prev", 4)
    oc.leftPrevBtn:SetScript("OnClick", function()
        FB.uiState.offerListOffset = FB.uiState.offerListOffset - OFFER_LIST_ROWS
        FB:RefreshOffersPanel()
    end)

    -- Split View Right: Selected Player Detail Pane (460 x 402)
    local rightPane = CreateThemedFrame("Frame", nil, offersPanel)
    rightPane:SetSize(460, 402)
    rightPane:SetPoint("TOPLEFT", 334, -84)
    rightPane:EnableMouseWheel(true)
    rightPane:SetScript("OnMouseWheel", function(_, d)
        FB.uiState.offerDetailOffset = FB.uiState.offerDetailOffset - d
        FB:RefreshOffersPanel()
    end)
    oc.rightPane = rightPane

    oc.detailTitle = rightPane:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    oc.detailTitle:SetPoint("TOPLEFT", 10, -8)
    oc.detailTitle:SetPoint("RIGHT", -10, 0)
    oc.detailTitle:SetJustifyH("LEFT")
    LockSingleLine(oc.detailTitle)

    oc.detailSub = rightPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    oc.detailSub:SetPoint("TOPLEFT", 10, -26)
    oc.detailSub:SetPoint("RIGHT", -10, 0)
    oc.detailSub:SetJustifyH("LEFT")
    LockSingleLine(oc.detailSub)

    oc.openBookBtn = CreateFrame("Button", nil, rightPane, "UIPanelButtonTemplate")
    oc.openBookBtn:SetSize(166, 22)
    oc.openBookBtn:SetPoint("TOPLEFT", 10, -46)
    oc.openBookBtn:SetScript("OnClick", function()
        if oc._selectedEntry then FB:OpenLinkedTradeBook(oc._selectedEntry) end
    end)

    oc.whisperSelBtn = CreateFrame("Button", nil, rightPane, "UIPanelButtonTemplate")
    oc.whisperSelBtn:SetSize(82, 22)
    oc.whisperSelBtn:SetPoint("TOPLEFT", 182, -46)
    FitButtonSingleLine(oc.whisperSelBtn, "Whisper", 6)
    oc.whisperSelBtn:SetScript("OnClick", function()
        if oc._selectedEntry then FB:PrefillOfferWhisper(oc._selectedEntry, nil, false) end
    end)

    oc.notifySelBtn = CreateFrame("Button", nil, rightPane, "UIPanelButtonTemplate")
    oc.notifySelBtn:SetSize(104, 22)
    oc.notifySelBtn:SetPoint("TOPLEFT", 270, -46)
    oc.notifySelBtn:SetScript("OnClick", function()
        if oc._selectedEntry then
            FB:SendListingNotificationNow(oc._selectedEntry.canonKey, true)
            FB:RefreshOffersPanel()
        end
    end)

    oc.blockSelBtn = CreateFrame("Button", nil, rightPane, "UIPanelButtonTemplate")
    oc.blockSelBtn:SetSize(68, 22)
    oc.blockSelBtn:SetPoint("TOPLEFT", 380, -46)
    FitButtonSingleLine(oc.blockSelBtn, "Opt-Out", 6)
    oc.blockSelBtn:SetScript("OnClick", function()
        if oc._selectedEntry then
            local k = oc._selectedEntry.canonKey
            FB:GetDB().blockedPlayers[k] = time()
            FB:RemoveChatListingByKey(k, false)
        end
    end)

    oc.detailRows = {}
    for i = 1, OFFER_DETAIL_ROWS do
        local dr = CreateFrame("Button", nil, rightPane)
        dr._skipMcButtonSkin = true
        dr:SetSize(440, 29)
        dr:SetPoint("TOPLEFT", 10, -74 - (i - 1) * 32)

        local bg = dr:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(dr)
        dr.bg = bg

        local lineBot = dr:CreateTexture(nil, "BORDER")
        lineBot:SetPoint("BOTTOMLEFT", dr, "BOTTOMLEFT", 0, 0)
        lineBot:SetPoint("BOTTOMRIGHT", dr, "BOTTOMRIGHT", 0, 0)
        lineBot:SetHeight(1)
        dr.lineBot = lineBot

        local hl = dr:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(dr)
        hl:SetColorTexture(1, 0.85, 0.45, 0.12)

        dr.fs = dr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        dr.fs:SetPoint("LEFT", 8, 0)
        dr.fs:SetPoint("RIGHT", -8, 0)
        dr.fs:SetJustifyH("LEFT")
        LockSingleLine(dr.fs)

        dr:SetScript("OnClick", function(selfRow)
            local d = selfRow._detail
            local ent = selfRow._entry
            if not d or not ent then return end
            if d.rowKind == "BOOK" then
                FB:OpenLinkedTradeBook(ent)
            elseif d.rowKind == "WTB" then
                FB:PrefillOfferWhisper(ent, d.item, true)
            else
                FB:PrefillOfferWhisper(ent, d.item, false)
            end
        end)
        dr:SetScript("OnEnter", function(selfRow)
            if not GameTooltip or not selfRow._detail then return end
            local d = selfRow._detail
            local it = d.item
            GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
            if d.rowKind == "BOOK" and selfRow._entry then
                GameTooltip:AddLine("|cffffd000Linked Profession Recipe Book|r")
                GameTooltip:AddLine("Click to open " .. tostring(selfRow._entry.displayName) .. "'s live " .. tostring(selfRow._entry.bookProfName or "Profession") .. " window right in WoW!", 0.90, 0.88, 0.82, true)
            elseif it then
                local shownNative = false
                if it.itemLink and GameTooltip.SetHyperlink then
                    shownNative = pcall(GameTooltip.SetHyperlink, GameTooltip, it.itemLink)
                elseif it.itemID and GameTooltip.SetItemByID then
                    shownNative = pcall(GameTooltip.SetItemByID, GameTooltip, it.itemID)
                elseif it.spellID and GameTooltip.SetSpellByID then
                    shownNative = pcall(GameTooltip.SetSpellByID, GameTooltip, it.spellID)
                end
                if not shownNative then
                    GameTooltip:AddLine("|cfff2c247" .. tostring(it.displayLine or it.name) .. "|r")
                end
                GameTooltip:AddLine("Click to pre-fill whisper in chat box (100% TOS-safe; press Enter to send).", 0.65, 0.92, 0.72, true)
            end
            GameTooltip:Show()
        end)
        dr:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        dr:Hide()
        oc.detailRows[i] = dr
    end

    oc.rawBarkFS = rightPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    oc.rawBarkFS:SetPoint("TOPLEFT", 10, -334)
    oc.rawBarkFS:SetWidth(440)
    oc.rawBarkFS:SetHeight(34)
    oc.rawBarkFS:SetJustifyH("LEFT")
    oc.rawBarkFS:SetJustifyV("TOP")

    oc.detailCountLbl = rightPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    oc.detailCountLbl:SetPoint("BOTTOMLEFT", 10, 8)

    oc.detailNextBtn = CreateFrame("Button", nil, rightPane, "UIPanelButtonTemplate")
    oc.detailNextBtn:SetSize(54, 18)
    oc.detailNextBtn:SetPoint("BOTTOMRIGHT", -8, 6)
    FitButtonSingleLine(oc.detailNextBtn, "Next >", 4)
    oc.detailNextBtn:SetScript("OnClick", function()
        FB.uiState.offerDetailOffset = FB.uiState.offerDetailOffset + OFFER_DETAIL_ROWS
        FB:RefreshOffersPanel()
    end)

    oc.detailPrevBtn = CreateFrame("Button", nil, rightPane, "UIPanelButtonTemplate")
    oc.detailPrevBtn:SetSize(54, 18)
    oc.detailPrevBtn:SetPoint("RIGHT", oc.detailNextBtn, "LEFT", -4, 0)
    FitButtonSingleLine(oc.detailPrevBtn, "< Prev", 4)
    oc.detailPrevBtn:SetScript("OnClick", function()
        FB.uiState.offerDetailOffset = FB.uiState.offerDetailOffset - OFFER_DETAIL_ROWS
        FB:RefreshOffersPanel()
    end)

    -- ========================================================================
    -- PANEL 3 (FU-135): Common Terms & Meanings Directory (LEXICON Glossary)
    -- ========================================================================
    local glossaryPanel = CreateThemedFrame("Frame", nil, f)
    glossaryPanel:SetPoint("TOPLEFT", 12, -88)
    glossaryPanel:SetPoint("BOTTOMRIGHT", -12, 12)
    glossaryPanel:Hide()
    f.glossaryPanel = glossaryPanel

    local gc = {}
    f.glossaryCtrl = gc

    local termSearchBox = CreateFrame("EditBox", nil, glossaryPanel, "InputBoxTemplate")
    termSearchBox:SetSize(220, 20)
    termSearchBox:SetPoint("TOPLEFT", 10, -9)
    termSearchBox:SetAutoFocus(false)
    self:StyleMastercraftInputBox(termSearchBox, "Search shorthand or meaning...")
    termSearchBox:SetScript("OnTextChanged", function(selfBox)
        if not FB.mainFrame or not FB.mainFrame:IsShown() then return end
        FB.uiState.glossarySearch = selfBox:GetText() or ""
        FB.uiState.glossaryOffset = 0
        FB:RefreshGlossaryPanel()
    end)
    termSearchBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)
    gc.termSearchBox = termSearchBox

    local grpDefs = {
        { id = "ALL",                     lbl = "All",         w = 42 },
        { id = "PROFESSIONS",             lbl = "Profs",       w = 66 },
        { id = "ENCHANTS_AND_CRAFTS",     lbl = "Enchants",    w = 78 },
        { id = "MATERIALS_AND_ITEMS",     lbl = "Materials",   w = 78 },
        { id = "STATS_AND_SLOTS",         lbl = "Stats/Slots", w = 86 },
        { id = "TRADE_TERMS_AND_PRICING", lbl = "Terms",       w = 64 },
        { id = "LOCATIONS",               lbl = "Zones",       w = 60 },
        { id = "CUSTOM",                  lbl = "Custom",      w = 64 },
    }
    gc.groupBtns = {}
    local gbx = 240
    for _, gd in ipairs(grpDefs) do
        local b = CreateFrame("Button", nil, glossaryPanel, "UIPanelButtonTemplate")
        b:SetSize(gd.w, 20)
        b:SetPoint("TOPLEFT", gbx, -8)
        FitButtonSingleLine(b, gd.lbl, 4)
        b:SetScript("OnClick", function()
            FB.uiState.glossaryGroup = gd.id
            FB.uiState.glossaryOffset = 0
            FB:RefreshGlossaryPanel()
        end)
        tbl_insert(gc.groupBtns, { id = gd.id, lbl = gd.lbl, btn = b })
        gbx = gbx + gd.w + 4
    end

    -- Custom User Alias Bar (/barker alias <shorthand> = <Canonical Meaning>)
    local aliasKeyBox = CreateFrame("EditBox", nil, glossaryPanel, "InputBoxTemplate")
    aliasKeyBox:SetSize(150, 20)
    aliasKeyBox:SetPoint("TOPLEFT", 10, -36)
    aliasKeyBox:SetAutoFocus(false)
    self:StyleMastercraftInputBox(aliasKeyBox, "Shorthand (e.g. sader)...")
    aliasKeyBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)

    local aliasValBox = CreateFrame("EditBox", nil, glossaryPanel, "InputBoxTemplate")
    aliasValBox:SetSize(240, 20)
    aliasValBox:SetPoint("TOPLEFT", 172, -36)
    aliasValBox:SetAutoFocus(false)
    self:StyleMastercraftInputBox(aliasValBox, "Canonical meaning (e.g. Crusader)...")
    aliasValBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)

    local saveAliasBtn = CreateFrame("Button", nil, glossaryPanel, "UIPanelButtonTemplate")
    saveAliasBtn:SetSize(96, 22)
    saveAliasBtn:SetPoint("TOPLEFT", 422, -35)
    FitButtonSingleLine(saveAliasBtn, "Save Alias", 6)
    saveAliasBtn:SetScript("OnClick", function()
        local k = aliasKeyBox:GetText() or ""
        local v = aliasValBox:GetText() or ""
        if k ~= "" and v ~= "" then
            FB:SetCustomTermAlias(k, v)
            aliasKeyBox:SetText(""); aliasValBox:SetText("")
            aliasKeyBox:ClearFocus(); aliasValBox:ClearFocus()
            FB:RefreshGlossaryPanel()
        end
    end)

    local delAliasBtn = CreateFrame("Button", nil, glossaryPanel, "UIPanelButtonTemplate")
    delAliasBtn:SetSize(86, 22)
    delAliasBtn:SetPoint("TOPLEFT", 524, -35)
    FitButtonSingleLine(delAliasBtn, "Remove", 6)
    delAliasBtn:SetScript("OnClick", function()
        local k = aliasKeyBox:GetText() or ""
        if k ~= "" then
            FB:SetCustomTermAlias(k, "")
            aliasKeyBox:SetText(""); aliasValBox:SetText("")
            aliasKeyBox:ClearFocus(); aliasValBox:ClearFocus()
            FB:RefreshGlossaryPanel()
        end
    end)

    gc.statsLbl = glossaryPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    gc.statsLbl:SetPoint("TOPLEFT", 620, -40)

    local gHdr1 = glossaryPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    gHdr1:SetPoint("TOPLEFT", 14, -66); gHdr1:SetText("|cfff2c247Shorthand / Aliases|r")
    local gHdr2 = glossaryPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    gHdr2:SetPoint("TOPLEFT", 244, -66); gHdr2:SetText("|cfff2c247Canonical Term|r")
    local gHdr3 = glossaryPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    gHdr3:SetPoint("TOPLEFT", 434, -66); gHdr3:SetText("|cfff2c247Verified WoW: Forever 1.60.1 Meaning|r")

    gc.rows = {}
    for i = 1, GLOSSARY_ROWS do
        local gr = CreateFrame("Frame", nil, glossaryPanel)
        gr:SetSize(784, 33)
        gr:SetPoint("TOPLEFT", 10, -88 - (i - 1) * 36)
        local bg = gr:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(gr)
        gr.bg = bg

        gr.colShort = gr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        gr.colShort:SetPoint("LEFT", 6, 0); gr.colShort:SetWidth(220); gr.colShort:SetJustifyH("LEFT")
        LockSingleLine(gr.colShort)

        gr.colCanon = gr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        gr.colCanon:SetPoint("LEFT", 234, 0); gr.colCanon:SetWidth(182); gr.colCanon:SetJustifyH("LEFT")
        LockSingleLine(gr.colCanon)

        gr.colMean = gr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        gr.colMean:SetPoint("LEFT", 424, 0); gr.colMean:SetWidth(352); gr.colMean:SetJustifyH("LEFT")
        LockSingleLine(gr.colMean)

        gr:Hide()
        gc.rows[i] = gr
    end

    glossaryPanel:EnableMouseWheel(true)
    glossaryPanel:SetScript("OnMouseWheel", function(_, d)
        FB.uiState.glossaryOffset = FB.uiState.glossaryOffset - d
        FB:RefreshGlossaryPanel()
    end)

    gc.pageLbl = glossaryPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    gc.pageLbl:SetPoint("BOTTOMLEFT", 10, 8)

    gc.nextBtn = CreateFrame("Button", nil, glossaryPanel, "UIPanelButtonTemplate")
    gc.nextBtn:SetSize(56, 20)
    gc.nextBtn:SetPoint("BOTTOMRIGHT", -10, 6)
    FitButtonSingleLine(gc.nextBtn, "Next >", 4)
    gc.nextBtn:SetScript("OnClick", function()
        FB.uiState.glossaryOffset = FB.uiState.glossaryOffset + GLOSSARY_ROWS
        FB:RefreshGlossaryPanel()
    end)

    gc.prevBtn = CreateFrame("Button", nil, glossaryPanel, "UIPanelButtonTemplate")
    gc.prevBtn:SetSize(56, 20)
    gc.prevBtn:SetPoint("RIGHT", gc.nextBtn, "LEFT", -6, 0)
    FitButtonSingleLine(gc.prevBtn, "< Prev", 4)
    gc.prevBtn:SetScript("OnClick", function()
        FB.uiState.glossaryOffset = FB.uiState.glossaryOffset - GLOSSARY_ROWS
        FB:RefreshGlossaryPanel()
    end)

    -- PANEL 1: Live Crafter Beacons Marketplace (zero bounding-box collisions!)
    local mktPanel = CreateThemedFrame("Frame", nil, f)
    mktPanel:SetPoint("TOPLEFT", 12, -88)
    mktPanel:SetPoint("BOTTOMRIGHT", -12, 12)
    mktPanel:Hide()
    f.mktPanel = mktPanel

    -- Row 1: Search Box + 1-Click Match My Bags (Lockbox Auto-Scanner)
    local sLbl = mktPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sLbl:SetPoint("TOPLEFT", 10, -12)
    sLbl:SetText("Search:")

    local sBox = CreateFrame("EditBox", nil, mktPanel, "InputBoxTemplate")
    sBox:SetSize(168, 20)
    sBox:SetPoint("TOPLEFT", 62, -9)
    sBox:SetAutoFocus(false)
    self:StyleMastercraftInputBox(sBox, "Search crafter or recipe...")
    sBox:SetScript("OnTextChanged", function(selfBox)
        if not FB.mainFrame or not FB.mainFrame:IsShown() then return end
        local txt = selfBox:GetText() or ""
        if txt == FB.uiState.searchText then return end
        FB.uiState.searchText = txt
        FB.uiState.scrollOffset = 0
        FB:RefreshMarketRows()
    end)
    sBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)

    local matchBagsBtn = CreateFrame("Button", nil, mktPanel, "UIPanelButtonTemplate")
    matchBagsBtn:SetSize(112, 22)
    matchBagsBtn:SetPoint("TOPLEFT", 240, -8)
    matchBagsBtn:SetText("Match My Bags")
    matchBagsBtn:SetScript("OnClick", function()
        FB:MatchMyBagsLockboxes(false)
    end)
    matchBagsBtn:SetScript("OnEnter", function(selfBtn)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
        GameTooltip:AddLine("1-Click Bag Lockbox Scanner (Zero Loot Lag)")
        GameTooltip:AddLine("Scans your bags strictly on click for locked lockboxes & chests, selects Lockpicking + exact minimum skill tier, and pre-fills your request whisper!", 0.85, 0.92, 1.0, true)
        GameTooltip:Show()
    end)
    matchBagsBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    f.bagMatchLbl = mktPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.bagMatchLbl:SetPoint("TOPLEFT", 362, -12)
    f.bagMatchLbl:SetWidth(308)
    f.bagMatchLbl:SetJustifyH("LEFT")

    -- Row 2: 10 Service Category Pills (All | Enchants | Lockpicking | Cooldowns | Professions)
    local pills = {
        { id = "ALL",            lbl = "All",         w = 34 },
        { id = "ENCHANTING",     lbl = "Enchants",    w = 62 },
        { id = "LOCKPICKING",    lbl = "Lockpicking", w = 78 },
        { id = "COOLDOWNS",      lbl = "Cooldowns",   w = 72 },
        { id = "ALCHEMY",        lbl = "Alchemy",     w = 58 },
        { id = "BLACKSMITHING",  lbl = "Smithing",    w = 60 },
        { id = "TAILORING",      lbl = "Tailoring",   w = 60 },
        { id = "LEATHERWORKING", lbl = "LW",          w = 34 },
        { id = "ENGINEERING",    lbl = "Eng",         w = 38 },
        { id = "COOKING",        lbl = "Cooking",     w = 56 },
    }
    f.catBtns = {}
    local px = 10
    for _, pl in ipairs(pills) do
        local b = CreateFrame("Button", nil, mktPanel, "UIPanelButtonTemplate")
        b:SetSize(pl.w, 20)
        b:SetPoint("TOPLEFT", px, -36)
        b:SetText(pl.lbl)
        b:SetScript("OnClick", function()
            FB.uiState.profFilter = pl.id
            FB.uiState.scrollOffset = 0
            FB:RefreshMarketRows()
            FB:RefreshLFGEmbedPanel()
        end)
        tbl_insert(f.catBtns, { id = pl.id, lbl = pl.lbl, btn = b })
        px = px + pl.w + 5
    end

    -- Row 3 Left: Stackable Composable Filter Toggles (combine cleanly with ANY Service Category!)
    f.facetBtns = {}
    local function mkFacet(x, w, lbl, onClick)
        local b = CreateFrame("Button", nil, mktPanel, "UIPanelButtonTemplate")
        b:SetSize(w, 20)
        b:SetPoint("TOPLEFT", x, -62)
        b:SetText(lbl)
        b:SetScript("OnClick", function()
            onClick()
            FB.uiState.scrollOffset = 0
            FB:RefreshMarketRows()
            FB:RefreshLFGEmbedPanel()
        end)
        return b
    end
    f.facetBtns.city = mkFacet(10,  86, "My City Only", function() FB.uiState.filterMyCity = not FB.uiState.filterMyCity end)
    f.facetBtns.free = mkFacet(102, 66, "Free/Tips",    function() FB.uiState.filterFreeTips = not FB.uiState.filterFreeTips end)
    f.facetBtns.star4 = mkFacet(174, 62, "4+ Stars",    function() FB.uiState.filterStar4 = not FB.uiState.filterStar4 end)
    f.facetBtns.auto = mkFacet(242, 80, "Auto-Accept",  function() FB.uiState.filterAutoAccept = not FB.uiState.filterAutoAccept end)

    -- Row 3 Right: Lockpicking Skill Tier Sub-Filter (shown cleanly when Lockpicking is selected!)
    local lockTiers = {
        { val = 0,   lbl = "Any",  w = 36 },
        { val = 70,  lbl = "70+",  w = 36 },
        { val = 125, lbl = "125+", w = 42 },
        { val = 175, lbl = "175+", w = 42 },
        { val = 225, lbl = "225+", w = 42 },
        { val = 250, lbl = "250+", w = 42 },
        { val = 300, lbl = "300",  w = 36 },
    }
    f.lockTierBtns = {}
    local lx = 336
    for _, lt in ipairs(lockTiers) do
        local tb = CreateFrame("Button", nil, mktPanel, "UIPanelButtonTemplate")
        tb:SetSize(lt.w, 20)
        tb:SetPoint("TOPLEFT", lx, -62)
        tb:SetText(lt.lbl)
        tb:SetScript("OnClick", function()
            FB.uiState.lockMinSkill = lt.val
            FB.uiState.scrollOffset = 0
            FB:RefreshMarketRows()
            FB:RefreshLFGEmbedPanel()
        end)
        tb:Hide()
        tbl_insert(f.lockTierBtns, { val = lt.val, lbl = lt.lbl, btn = tb })
        lx = lx + lt.w + 3
    end

    -- Row 4: Clickable Sortable Column Headers (ASC <-> DESC with crisp ASCII [^]/[v])
    f.sortHeaders = {}
    local hdrDefs = {
        { key = "CRAFTER", x = 10,  w = 114, label = "Crafter" },
        { key = "PROF",    x = 128, w = 178, label = "Professions & Lock/CDs" },
        { key = "CITY",    x = 310, w = 84,  label = "City" },
        { key = "FEE",     x = 398, w = 82,  label = "Rate" },
        { key = "RATING",  x = 484, w = 72,  label = "Rating" },
    }
    for _, hd in ipairs(hdrDefs) do
        local hb = CreateFrame("Button", nil, mktPanel)
        hb:SetSize(hd.w, 18)
        hb:SetPoint("TOPLEFT", hd.x, -90)
        local hl = hb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(hb)
        hl:SetColorTexture(1, 1, 1, 0.12)
        local fs = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 0, 0)
        fs:SetJustifyH("LEFT")
        fs:SetText("|cfff5a623" .. hd.label .. "|r")
        hb:SetScript("OnClick", function()
            FB:ToggleSortColumn(hd.key)
        end)
        tbl_insert(f.sortHeaders, { key = hd.key, label = hd.label, btn = hb, fs = fs })
    end
    local actHdr = mktPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    actHdr:SetPoint("TOPLEFT", 562, -92)
    actHdr:SetText("|cfff5a623Actions|r")

    -- Pooled 9 Seller Rows (strictly inside y=114..407, zero overlap with pager at y=432!)
    f.mktRows = {}
    for i = 1, ROW_COUNT do
        local row = CreateFrame("Frame", nil, mktPanel)
        row:SetSize(660, 29)
        row:SetPoint("TOPLEFT", 10, -114 - (i - 1) * 33)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(row)
        bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0.02)

        row.crafterText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.crafterText:SetPoint("LEFT", 2, 0)
        row.crafterText:SetWidth(114)
        row.crafterText:SetJustifyH("LEFT")

        row.profText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.profText:SetPoint("LEFT", 118, 0)
        row.profText:SetWidth(178)
        row.profText:SetJustifyH("LEFT")

        row.cityText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.cityText:SetPoint("LEFT", 300, 0)
        row.cityText:SetWidth(84)
        row.cityText:SetJustifyH("LEFT")

        row.feeText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.feeText:SetPoint("LEFT", 388, 0)
        row.feeText:SetWidth(82)
        row.feeText:SetJustifyH("LEFT")

        row.rateText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.rateText:SetPoint("LEFT", 474, 0)
        row.rateText:SetWidth(68)
        row.rateText:SetJustifyH("LEFT")

        local invBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        invBtn:SetSize(46, 20)
        invBtn:SetPoint("RIGHT", -2, 0)
        invBtn:SetText("Invite")
        invBtn:SetScript("OnClick", function()
            if row._seller then
                local recLabel, profKey = BuildRequestPayloadForSeller(row._seller)
                FB:RequestCraft(row._seller, recLabel, profKey)
            end
        end)
        row.invBtn = invBtn

        local bookBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        bookBtn:SetSize(42, 20)
        bookBtn:SetPoint("RIGHT", invBtn, "LEFT", -3, 0)
        bookBtn:SetText("Book")
        bookBtn:SetScript("OnClick", function()
            if row._seller then FB:OpenBookDrawer(row._seller.wireName or row._seller.fullName or row._seller.name) end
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
    myBookBtn:SetSize(168, 24)
    myBookBtn:SetPoint("LEFT", c.barkBtn, "RIGHT", 10, 0)
    myBookBtn:SetText("View My Scanned Book")
    myBookBtn:SetScript("OnClick", function() FB:OpenBookDrawer(FB:GetPlayerName(), "OVERVIEW") end)

    local scanNowBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    scanNowBtn:SetSize(124, 24)
    scanNowBtn:SetPoint("LEFT", myBookBtn, "RIGHT", 8, 0)
    scanNowBtn:SetText("Scan Open Book")
    scanNowBtn:SetScript("OnClick", function()
        local cnt, pName = FB:ScanTradeSkillBook()
        if (tonumber(cnt) or 0) <= 0 then
            cnt, pName = FB:ScanCraftBook()
        end
        if (tonumber(cnt) or 0) > 0 then
            FB:Print(str_format("Scanned |cff4cff88%d|r %s recipe(s) for this character!", tonumber(cnt), tostring(pName or "profession")))
            if FB.bookDrawer and FB.bookDrawer:IsShown() then
                FB:OpenBookDrawer(FB:GetPlayerName(), "OVERVIEW")
            end
        else
            FB:Print("|cfff5a623Open your Enchanting / Tailoring / Profession window first, then click Scan Open Book!|r")
        end
        FB:RefreshMainUI()
    end)

    c.scanInfo = sellerPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.scanInfo:SetPoint("TOPLEFT", 14, -46)

    local btnTips = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    btnTips:SetSize(96, 22)
    btnTips:SetPoint("TOPLEFT", 12, -68)
    btnTips:SetText("Free / Tips")
    btnTips:SetScript("OnClick", function()
        local s = FB:GetSettings()
        s.feeMode = "TIPS"; s.feeCopper = 0
        if FB.barkingActive then FB:SendBarkerBeacon() end
        FB:RefreshMainUI()
    end)

    local btnFlat = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    btnFlat:SetSize(106, 22)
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
    btnMats:SetSize(156, 22)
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

    c.cbAutoAccept = CreateCheckbox(sellerPanel, 10, -122, "Auto-Accept Verified Buyer Invites While Barking (15s nonce, any zone)", function(v)
        FB:GetSettings().autoAcceptInCity = v
        if FB.barkingActive then FB:SendBarkerBeacon() end
    end)
    c.cbAllowNew = CreateCheckbox(sellerPanel, 10, -148, "Allow New Buyers (0 Stars) When Min-Star Filter Is Active", function(v)
        FB:GetSettings().allowNewBuyers = v
    end)
    c.cbLFGTab = CreateCheckbox(sellerPanel, 10, -174, "Group Finder Side Tab & Native Embed", function(v)
        FB:GetSettings().showGroupFinderTab = v
        FB:RefreshGroupFinderTab()
    end)
    c.cbSeparate = CreateCheckbox(sellerPanel, 370, -174, "Keep Separate Minimap Icon", function(v)
        local db = FB:GetDB()
        db.settings.separateMinimapIcon = v; db.separateMinimapIcon = v
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        end
    end)
    c.cbBeacon = CreateCheckbox(sellerPanel, 10, -200, "Show On-Screen Live Barker Status Pill", function(v)
        FB:GetSettings().showBarkerBeacon = v
        FB:RefreshBarkerBeaconPill()
    end)
    c.cbShowSecondName = CreateCheckbox(sellerPanel, 370, -200, "Show Full / 2nd Name (when allowed)", function(v)
        FB:GetSettings().showSecondName = v
        if FB.barkingActive then FB:SendBarkerBeacon() end
        FB:RefreshMainUI()
        FB:RefreshLFGEmbedPanel()
    end)
    c.cbLockpickDoors = CreateCheckbox(sellerPanel, 10, -226, "Rogue: Offer Dungeon Doors (SM 175 / BRD 280 / Scholo 280 / Strat & DM 300)", function(v)
        FB:GetSettings().lockpickDoors = v
        if FB.barkingActive then FB:SendBarkerBeacon() end
        FB:RefreshMainUI()
    end)
    c.cbMonitorChatLeads = CreateCheckbox(sellerPanel, 10, -252, "Monitor Trade/General While Hosting & Auto-Invite Buyers (Ignores Sellers)", function(v)
        FB:GetSettings().monitorChatLeads = v
        FB:RefreshSellerPanel()
    end)
    c.cbAutoBarkCity = CreateCheckbox(sellerPanel, 10, -278, "Auto-Turn On When Entering Cities & Hubs (Stays On in Any Zone)", function(v)
        FB:GetSettings().autoBarkInCity = v
        if v and FB:IsInMajorCity() then
            FB._manualClosedCity = nil
            FB:EvaluateZoneAndPauseState("SETTING_ENABLED")
        end
        FB:RefreshSellerPanel()
        FB:RefreshBarkerBeaconPill()
    end)

    c.minStarBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    c.minStarBtn:SetSize(210, 24)
    c.minStarBtn:SetPoint("TOPLEFT", 12, -312)
    c.minStarBtn:SetScript("OnClick", function()
        local s = FB:GetSettings()
        local cur = tonumber(s.minBuyerRating) or 0
        s.minBuyerRating = (cur < 3.5) and 3.5 or ((cur < 4.0) and 4.0 or ((cur < 4.5) and 4.5 or 0))
        FB:RefreshSellerPanel()
    end)

    c.themeBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    c.themeBtn:SetSize(256, 24)
    c.themeBtn:SetPoint("LEFT", c.minStarBtn, "RIGHT", 12, 0)
    c.themeBtn:SetScript("OnClick", function()
        FB:ToggleActiveTheme(false)
    end)

    -- Local Private Ignore Manager (strict TOPLEFT layout, >= 10px clearance!)
    local ignBox = CreateFrame("EditBox", nil, sellerPanel, "InputBoxTemplate")
    ignBox:SetSize(160, 20)
    ignBox:SetPoint("TOPLEFT", 16, -348)
    ignBox:SetAutoFocus(false)
    self:StyleMastercraftInputBox(ignBox, "Player name...")
    ignBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)

    local addIgnBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    addIgnBtn:SetSize(92, 22)
    addIgnBtn:SetPoint("LEFT", ignBox, "RIGHT", 10, 0)
    addIgnBtn:SetText("Add Ignore")
    addIgnBtn:SetScript("OnClick", function()
        FB:AddPrivateIgnore(ignBox:GetText())
        ignBox:SetText(""); ignBox:ClearFocus()
        FB:RefreshSellerPanel()
    end)

    local remIgnBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    remIgnBtn:SetSize(92, 22)
    remIgnBtn:SetPoint("LEFT", addIgnBtn, "RIGHT", 10, 0)
    remIgnBtn:SetText("Remove")
    remIgnBtn:SetScript("OnClick", function()
        FB:RemovePrivateIgnore(ignBox:GetText())
        ignBox:SetText(""); ignBox:ClearFocus()
        FB:RefreshSellerPanel()
    end)

    c.ignoreStatus = sellerPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.ignoreStatus:SetPoint("TOPLEFT", 14, -378)

    -- FU-135: Discreet Opt-Out Blocklist & Notification Mode Controls (y = -408, >= 30px clearance!)
    c.notifyModeSettingBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    c.notifyModeSettingBtn:SetSize(244, 24)
    c.notifyModeSettingBtn:SetPoint("TOPLEFT", 12, -408)
    c.notifyModeSettingBtn:SetScript("OnClick", function() FB:CycleNotifyMode() end)

    c.clearBlockedBtn = CreateFrame("Button", nil, sellerPanel, "UIPanelButtonTemplate")
    c.clearBlockedBtn:SetSize(188, 24)
    c.clearBlockedBtn:SetPoint("LEFT", c.notifyModeSettingBtn, "RIGHT", 12, 0)
    FitButtonSingleLine(c.clearBlockedBtn, "Clear Opt-Out Blocklist", 8)
    c.clearBlockedBtn:SetScript("OnClick", function()
        local blk = FB:GetDB().blockedPlayers
        for k in pairs(blk) do blk[k] = nil end
        FB:RefreshSellerPanel()
    end)

    c.optOutStatus = sellerPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.optOutStatus:SetPoint("TOPLEFT", 14, -440)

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
    self:MaybeShowFirstOpenGuide()
end

-- ============================================================================
-- FU-107: Simple 4-Step Interactive ForeverBarker Walkthrough (HIGH Strata)
-- ============================================================================

local FB_GUIDE_STEPS = {
    {
        title = "Live City Crafter & Lockpicking Directory",
        heading = "|cfff5a6231. Find Crafters, Enchanters & Lockpickers Live|r",
        body = "ForeverBarker connects city crafters, enchanters, cooldown holders, and Rogue lockpickers with zero Trade chat spam:\n\n"
            .. "|cff00aeff- Live Directory:|r Browse online sellers across 10 service categories including Enchants, Lockpicking (1-300), and verified Forever cooldowns.\n"
            .. "|cff4cff88- Native LFG Side Tab:|r Access ForeverBarker directly inside Blizzard's Looking For Group frame stacked cleanly below ForeverPort!",
    },
    {
        title = "Smart Craft Book: Tooltips, Upgrades & BiS Filters",
        heading = "|cff4cff882. Native Tooltips, Gear Compare, BiS Enchants & Food|r",
        body = "Click |cfff5a623Book|r on any crafter to inspect recipes with icons, native game tooltips & gear comparison:\n\n"
            .. "|cfff5a623- Smart Filters:|r Filter by |cff4cff88Gear Upgrades|r (class-proficiency & slot checked), |cffffd100BiS Enchants|r (all 10 Forever slots), or |cff00aeffBiS Food|r with level-appropriate My Level filtering.\n"
            .. "|cff00aeff- 1-Click Match My Bags (/fb bags):|r Scans bags strictly on click (0ms loot lag!) to match qualified Rogues for locked boxes.",
    },
    {
        title = "Any-Zone Barking, Auto-City Pill & Buyer Chat Monitor",
        heading = "|cff00aeff3. Bark in Any Zone + Auto-City Status Pill|r",
        body = "Earn tips crafting, enchanting, selling ready CDs, or picking boxes anywhere in Azeroth:\n\n"
            .. "|cfff5a6231. Smart Status Pill (/fb bark):|r Automatically turns ON when entering cities/hubs (/fb autobark), stays ON across any open-world zone, and pauses/auto-resumes cleanly through combat, flight paths & instances! Right-Click the pill anytime to toggle.\n"
            .. "|cff4cff882. Buyer-Only Trade/General Monitor (/fb chatleads):|r While live, watches Trade/General for buyers asking for crafts you can make (hard-ignoring WTS/LFW/seller ads!) and auto-invites + whispers them your class, location, recipe link & rate.",
    },
    {
        title = "Verified Trade Gold, Ratings & Quick Commands",
        heading = "|cfff5a6234. Verified Trades, 1-5 Star Ratings & Commands|r",
        body = "Completed crafts passively verify traded gold within a 5-minute window and unlock mutual two-way |cfff5a6231-5 Star|r ratings + bounded Top-100 leaderboards & graphs.\n\n"
            .. "|cfff5a623Core Slash Commands:|r\n"
            .. "|cff00aeff/fb|r (Market)  |  |cff00aeff/fb bark|r (Toggle Shop)  |  |cff00aeff/fb autobark|r (Auto-City)\n"
            .. "|cff00aeff/fb bags|r (Lockboxes)  |  |cff00aeff/fb chatleads|r  |  |cff00aeff/fb stats|r  |  |cff00aeff/fb guide|r",
    },
}

local function CloseBarkerGuide(f, saveCheck)
    if not f then return end
    if saveCheck and f.cbDontShow and f.cbDontShow:GetChecked() == true then
        FB:GetSettings().guideSeen = true
    end
    f:Hide()
end

function FB:EnsureGuideFrame()
    if self.guideFrame then return self.guideFrame end
    local f = CreateThemedFrame("Frame", "ForeverBarkerGuideFrame", UIParent)
    f:SetSize(520, 368)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 22)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)
    if UISpecialFrames then tbl_insert(UISpecialFrames, "ForeverBarkerGuideFrame") end

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", 14, -12)
    icon:SetTexture(ICON_PATH)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 48, -12)
    title:SetWidth(420)
    title:SetJustifyH("LEFT")
    title:SetText("|cff00aeffForeverBarker|r |cfff5a623Quick-Start Guide|r")

    local stepSub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stepSub:SetPoint("TOPLEFT", 48, -32)
    stepSub:SetWidth(420)
    stepSub:SetJustifyH("LEFT")
    f.stepSub = stepSub

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(26, 26)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() CloseBarkerGuide(f, true) end)

    f.pips = {}
    for i = 1, 4 do
        local pip = f:CreateTexture(nil, "ARTWORK")
        pip:SetSize(116, 6)
        pip:SetPoint("TOPLEFT", 14 + (i - 1) * 126, -54)
        pip:SetColorTexture(0.18, 0.32, 0.48, 0.65)
        f.pips[i] = pip
    end

    local panel = CreateThemedFrame("Frame", nil, f)
    panel:SetPoint("TOPLEFT", 14, -68)
    panel:SetPoint("BOTTOMRIGHT", -14, 80)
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

    local btnSeller = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnSeller:SetSize(164, 24)
    btnSeller:SetPoint("TOPLEFT", 14, -184)
    btnSeller:SetText("|cff4cff88Open Barker Settings|r")
    btnSeller:SetScript("OnClick", function()
        CloseBarkerGuide(f, true)
        FB:ToggleMainUI("seller")
    end)
    f.btnSeller = btnSeller

    local btnBags = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    btnBags:SetSize(148, 24)
    btnBags:SetPoint("TOPLEFT", 188, -184)
    btnBags:SetText("|cff00aeffMatch My Bags|r")
    btnBags:SetScript("OnClick", function()
        CloseBarkerGuide(f, true)
        FB:ToggleMainUI("market")
        FB:MatchMyBagsLockboxes(false)
    end)
    f.btnBags = btnBags

    local cb = CreateCheckbox(f, 12, -296, "Don't show automatically again", function(v)
        FB:GetSettings().guideSeen = (v == true)
    end)
    f.cbDontShow = cb

    local counter = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    counter:SetPoint("TOPRIGHT", -16, -301)
    counter:SetWidth(96)
    counter:SetJustifyH("RIGHT")
    f.counter = counter

    local skipBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    skipBtn:SetSize(80, 24)
    skipBtn:SetPoint("TOPLEFT", 14, -330)
    skipBtn:SetText("Skip")
    skipBtn:SetScript("OnClick", function() CloseBarkerGuide(f, true) end)

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(92, 24)
    backBtn:SetPoint("TOPLEFT", 308, -330)
    backBtn:SetText("< Back")
    backBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur > 1 then f._step = cur - 1; FB:RefreshGuideStep() end
    end)
    f.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    nextBtn:SetSize(96, 24)
    nextBtn:SetPoint("TOPLEFT", 410, -330)
    nextBtn:SetText("Next >")
    nextBtn:SetScript("OnClick", function()
        local cur = tonumber(f._step) or 1
        if cur < #FB_GUIDE_STEPS then f._step = cur + 1; FB:RefreshGuideStep() else CloseBarkerGuide(f, true) end
    end)
    f.nextBtn = nextBtn

    f._step = 1
    f:Hide()
    self.guideFrame = f
    return f
end

function FB:RefreshGuideStep()
    local f = self.guideFrame
    if not f then return end
    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.panel, "panel")
    local step = math_max(1, math_min(#FB_GUIDE_STEPS, tonumber(f._step) or 1))
    f._step = step
    local info = FB_GUIDE_STEPS[step]
    f.stepSub:SetText(str_format("Step %d of %d -- %s", step, #FB_GUIDE_STEPS, tostring(info.title)))
    f.counter:SetText(str_format("|cfff5a623Step %d of %d|r", step, #FB_GUIDE_STEPS))
    f.heading:SetText(info.heading)
    f.body:SetText(info.body)
    for i = 1, #FB_GUIDE_STEPS do
        if i <= step then
            f.pips[i]:SetColorTexture(0.96, 0.65, 0.14, 0.95)
        else
            f.pips[i]:SetColorTexture(0.18, 0.32, 0.48, 0.55)
        end
    end
    f.btnSeller:SetShown(step == #FB_GUIDE_STEPS)
    f.btnBags:SetShown(step == #FB_GUIDE_STEPS)
    f.backBtn:SetEnabled(step > 1)
    f.nextBtn:SetText((step < #FB_GUIDE_STEPS) and "Next >" or "Finish")
end

function FB:ShowGuide(stepNum, isManual)
    if (isManual == false) and InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local f = self:EnsureGuideFrame()
    f._step = math_max(1, math_min(#FB_GUIDE_STEPS, tonumber(stepNum) or 1))
    f.cbDontShow:SetChecked(true)
    self:RefreshGuideStep()
    f:Show()
    if f.Raise then f:Raise() end
end

function FB:MaybeShowFirstOpenGuide()
    if self.IS_WOWENGINE_HOST or self.wowEngineNS then return end
    if self._guideAutoShownThisSession then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    if self:GetSettings().guideSeen == true then return end
    self._guideAutoShownThisSession = true
    self:ShowGuide(1, false)
end

-- ============================================================================
-- Zero-Overlap Stacked LFG Side Tab (BELOW ForeverPort!) + Direct Native Embed
-- Shared _G.IllusoryBiasLFGSideTabs ordered layout (immune to load order!)
-- ============================================================================

local function SetNativeLFGTabVisualState(tab, active)
    if not tab then return end
    if tab.SetBackdropBorderColor then
        if active then
            tab:SetBackdropBorderColor(1.00, 0.84, 0.08, 1.00)
        else
            tab:SetBackdropBorderColor(0.64, 0.58, 0.46, 1.00)
        end
    end
    if tab.activeBorder then
        if active then tab.activeBorder:Show() else tab.activeBorder:Hide() end
    end
    if tab.activeGlow then
        if active then tab.activeGlow:Show() else tab.activeGlow:Hide() end
    end
end

local function ApplyNativeLFGTabArt(tab, iconPath)
    tab:SetSize(46, 48)
    tab:SetFrameStrata("HIGH")
    tab:SetToplevel(true)
    if tab.SetBackdrop then
        pcall(tab.SetBackdrop, tab, {
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        pcall(tab.SetBackdropColor, tab, 0.07, 0.08, 0.10, 0.96)
        pcall(tab.SetBackdropBorderColor, tab, 0.64, 0.58, 0.46, 1.00)
    end

    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetSize(34, 34)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(iconPath)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tab.iconTex = icon

    local hl = tab:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 4, -4)
    hl:SetPoint("BOTTOMRIGHT", -4, 4)
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetBlendMode("ADD")

    -- Crisp golden-yellow selected tab border matching Blizzard's selected LFG side tab!
    local activeBorder = CreateFrame("Frame", nil, tab, BackdropTemplateMixin and "BackdropTemplate" or nil)
    activeBorder:SetPoint("TOPLEFT", 1, -1)
    activeBorder:SetPoint("BOTTOMRIGHT", -1, 1)
    if activeBorder.SetBackdrop then
        pcall(activeBorder.SetBackdrop, activeBorder, {
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14,
        })
        pcall(activeBorder.SetBackdropBorderColor, activeBorder, 1.00, 0.86, 0.12, 1.00)
    end
    activeBorder:Hide()
    tab.activeBorder = activeBorder

    local glow = tab:CreateTexture(nil, "OVERLAY")
    glow:SetPoint("TOPLEFT", 3, -3)
    glow:SetPoint("BOTTOMRIGHT", -3, 3)
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetTexCoord(0.18, 0.82, 0.18, 0.82)
    glow:SetVertexColor(1.00, 0.84, 0.12, 0.92)
    glow:SetBlendMode("ADD")
    glow:Hide()
    tab.activeGlow = glow
end

local function RegisterAndLayoutLFGSideTab(id, order, parent, tab, hideFn)
    _G.IllusoryBiasLFGSideTabs = _G.IllusoryBiasLFGSideTabs or {}
    _G.IllusoryBiasLFGSideTabs[id] = { id = id, order = order, parent = parent, tab = tab, hideFn = hideFn }

    -- Rev 2: Dynamically clones Blizzard's exact native right-edge LFG side tab size, gap & seamless click switching!
    if (_G.IllusoryBiasLFGSideTabsRev or 0) <= 2 then
        _G.IllusoryBiasLFGSideTabsRev = 2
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

            local seenNative = {}
            local nativeList = {}
            local pRight = p.GetRight and p:GetRight() or nil
            local function consider(c)
                if type(c) ~= "table" or ownSet[c] or seenNative[c] then return end
                if not (c.IsShown and c:IsShown()) then return end
                local b = c.GetBottom and c:GetBottom() or nil
                local top = c.GetTop and c:GetTop() or nil
                local l = c.GetLeft and c:GetLeft() or nil
                local w = c.GetWidth and c:GetWidth() or 0
                local h = c.GetHeight and c:GetHeight() or 0
                if not b or not top then return end
                if w < 26 or w > 72 or h < 26 or h > 72 then return end
                if pRight and l and l < (pRight - 44) then return end
                seenNative[c] = true
                tbl_insert(nativeList, { frame = c, top = top, bottom = b, w = w, h = h })
            end

            local nativeCandidates = {
                _G.LFGParentFrameTab1, _G.LFGParentFrameTab2, _G.LFGParentFrameTab3, _G.LFGParentFrameTab4,
                p.Tab1, p.Tab2, p.Tab3, p.Tab4, p.BrowseTab, p.CreateTab,
                _G.LFGBrowseFrameTab, _G.LFGListingFrameTab,
            }
            for i = 1, #nativeCandidates do consider(nativeCandidates[i]) end
            if p.GetChildren then
                local kids = { p:GetChildren() }
                for i = 1, #kids do consider(kids[i]) end
            end

            tbl_sort(nativeList, function(a, b) return a.top > b.top end)

            for i = 1, #nativeList do
                local nf = nativeList[i].frame
                if nf and (not nf._ibLfgClickHooked) and nf.HookScript then
                    nf._ibLfgClickHooked = true
                    pcall(nf.HookScript, nf, "OnClick", function()
                        local all = _G.IllusoryBiasLFGSideTabs
                        if type(all) ~= "table" then return end
                        for _, rec in pairs(all) do
                            if type(rec) == "table" and type(rec.hideFn) == "function" then
                                pcall(rec.hideFn)
                            end
                        end
                    end)
                end
            end

            local lowest = nil
            local tabW, tabH, gap = 46, 48, 5
            if #nativeList > 0 then
                local last = nativeList[#nativeList]
                lowest = last.frame
                tabW = math_max(38, math_min(58, math_floor((last.w or 46) + 0.5)))
                tabH = math_max(38, math_min(58, math_floor((last.h or 48) + 0.5)))
                if #nativeList >= 2 then
                    local prev = nativeList[#nativeList - 1]
                    local measuredGap = math_floor((prev.bottom - last.top) + 0.5)
                    if measuredGap >= 1 and measuredGap <= 12 then
                        gap = measuredGap
                    end
                end
            end

            local iconSz = math_max(26, math_floor(math_min(tabW, tabH) * 0.72))
            local prevAnchor = lowest
            for i = 1, #ordered do
                local t = ordered[i].tab
                t:SetSize(tabW, tabH)
                if t.iconTex then
                    t.iconTex:SetSize(iconSz, iconSz)
                end
                t:ClearAllPoints()
                if prevAnchor then
                    t:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, -gap)
                else
                    t:SetPoint("TOPLEFT", p, "TOPRIGHT", -2, -210 - ((i - 1) * (tabH + gap)))
                end
                prevAnchor = t
            end
        end
    end

    _G.IllusoryBiasLayoutLFGSideTabs(parent)
end

local function PositionBarkerLFGSideTab(parent, tab)
    if not parent or not tab then return end
    RegisterAndLayoutLFGSideTab("ForeverBarker", 2, parent, tab, function()
        FB:HideLFGEmbedPanel()
    end)
end

function FB:HideLFGEmbedPanel()
    if self.lfgEmbedPanel and self.lfgEmbedPanel:IsShown() then self.lfgEmbedPanel:Hide() end
    SetNativeLFGTabVisualState(self.lfgSideTab, false)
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
    sBox:SetSize(112, 18); sBox:SetPoint("TOPLEFT", 12, -60); sBox:SetAutoFocus(false)
    sBox:SetScript("OnTextChanged", function(selfBox)
        if not p:IsShown() then return end
        local txt = selfBox:GetText() or ""
        if txt == FB.uiState.searchText then return end
        FB.uiState.searchText = txt; FB.uiState.scrollOffset = 0
        FB:RefreshLFGEmbedPanel()
    end)
    sBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)

    local btnBags = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    btnBags:SetSize(46, 18); btnBags:SetPoint("LEFT", sBox, "RIGHT", 4, 0); btnBags:SetText("Bags")
    btnBags:SetScript("OnClick", function() FB:MatchMyBagsLockboxes(false) end)

    -- Compact Synced Quick Filter Strip inside LFG Embed
    local lfgPills = {
        { id = "ALL",         lbl = "All",  w = 26 },
        { id = "ENCHANTING",  lbl = "Ench", w = 36 },
        { id = "LOCKPICKING", lbl = "Lock", w = 36 },
        { id = "COOLDOWNS",   lbl = "CDs",  w = 32 },
    }
    p.lfgCatBtns = {}
    local qx = 178
    for _, lp in ipairs(lfgPills) do
        local qb = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        qb:SetSize(lp.w, 18); qb:SetPoint("TOPLEFT", qx, -59); qb:SetText(lp.lbl)
        qb:SetScript("OnClick", function()
            FB.uiState.profFilter = lp.id; FB.uiState.scrollOffset = 0
            FB:RefreshLFGEmbedPanel(); FB:RefreshMarketRows()
        end)
        tbl_insert(p.lfgCatBtns, { id = lp.id, lbl = lp.lbl, btn = qb })
        qx = qx + lp.w + 2
    end

    -- Compact Clickable Sort Bar + City/Free Toggles inside LFG Embed
    p.sortBtns = {}
    local lfgSorts = {
        { key = "CRAFTER", label = "Name", w = 48 },
        { key = "PROF",    label = "Prof", w = 44 },
        { key = "CITY",    label = "City", w = 44 },
        { key = "FEE",     label = "Fee",  w = 40 },
        { key = "RATING",  label = "Rate", w = 46 },
    }
    local sx = 8
    for _, sd in ipairs(lfgSorts) do
        local sb = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        sb:SetSize(sd.w, 16); sb:SetPoint("TOPLEFT", sx, -82); sb:SetText(sd.label)
        sb:SetScript("OnClick", function() FB:ToggleSortColumn(sd.key) end)
        tbl_insert(p.sortBtns, { key = sd.key, label = sd.label, btn = sb })
        sx = sx + sd.w + 2
    end
    p.lfgCityBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    p.lfgCityBtn:SetSize(44, 16); p.lfgCityBtn:SetPoint("TOPLEFT", sx + 2, -82); p.lfgCityBtn:SetText("MyCity")
    p.lfgCityBtn:SetScript("OnClick", function()
        FB.uiState.filterMyCity = not FB.uiState.filterMyCity
        FB.uiState.scrollOffset = 0
        FB:RefreshLFGEmbedPanel(); FB:RefreshMarketRows()
    end)

    p.rows = {}
    for i = 1, LFG_ROWS do
        local r = CreateFrame("Frame", nil, p)
        r:SetPoint("TOPLEFT", 8, -104 - (i - 1) * 38)
        r:SetPoint("TOPRIGHT", -8, -104 - (i - 1) * 38)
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
        inv:SetScript("OnClick", function()
            if r._seller then
                local recLabel, profKey = BuildRequestPayloadForSeller(r._seller)
                FB:RequestCraft(r._seller, recLabel, profKey)
            end
        end)
        r.invBtn = inv

        local bk = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        bk:SetSize(42, 20); bk:SetPoint("RIGHT", inv, "LEFT", -3, 0); bk:SetText("Book")
        bk:SetScript("OnClick", function() if r._seller then FB:OpenBookDrawer(r._seller.wireName or r._seller.fullName or r._seller.name) end end)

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
    if p.lfgCatBtns then
        for _, cb in ipairs(p.lfgCatBtns) do
            cb.btn:SetText((self.uiState.profFilter == cb.id) and ("|cff00aeff" .. cb.lbl .. "|r") or cb.lbl)
        end
    end
    if p.lfgCityBtn then
        p.lfgCityBtn:SetText(self.uiState.filterMyCity and "|cff4cff88MyCity|r" or "MyCity")
    end
    self:RefreshSortHeaderLabels()
    local list = BuildFilteredSellers()
    for i = 1, LFG_ROWS do
        local row = p.rows[i]
        local s = list[i]
        if s then
            row._seller = s
            local rTxt = self:FormatRating(s.starSum, s.starCount)
            row.line1:SetText(ColorName(self:GetDisplayName(s), s.classFile) .. " | |cff00aeff" .. tostring(s.city) .. "|r | " .. rTxt)
            row.line2:SetText(FormatSellerServiceSummary(s) .. " | " .. self:FormatFeeLabel(s.feeMode, s.feeCopper))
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
    SetNativeLFGTabVisualState(self.lfgSideTab, true)
    self:RefreshLFGEmbedPanel()
end

function FB:RefreshGroupFinderTab()
    if InCombatLockdown and InCombatLockdown() then return end
    local parent = _G.LFGParentFrame
    if not parent then return end

    local showTab = self:GetSettings().showGroupFinderTab == true
    if not self.lfgSideTab then
        local tab = CreateThemedFrame("Button", "ForeverBarkerGroupFinderTab", parent)
        ApplyNativeLFGTabArt(tab, ICON_PATH)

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
    elseif kind == "BOOK_RECEIVED" or kind == "BOOK_LOADING" or kind == "ITEM_INFO_UPDATED" then
        FB:RefreshBookDrawer()
    elseif kind == "CHAT_LEAD_FALLBACK" then
        FB:ShowLeadFallbackToast(payload)
    elseif kind == "PLAYER_DEAD" then
        if FB.ratingToast and FB.ratingToast:IsShown() then FB.ratingToast:Hide() end
        if FB.leadToast and FB.leadToast:IsShown() then FB.leadToast:Hide() end
        if FB.barkerBeacon and FB.barkerBeacon:IsShown() then FB.barkerBeacon:Hide() end
        if FB.guideFrame and FB.guideFrame:IsShown() then FB.guideFrame:Hide() end
    else
        FB:RefreshMainUI(); FB:RefreshLFGEmbedPanel(); FB:RefreshBarkerBeaconPill()
    end
end)

local lfgWatch = CreateFrame("Frame")
pcall(lfgWatch.RegisterEvent, lfgWatch, "ADDON_LOADED")
pcall(lfgWatch.RegisterEvent, lfgWatch, "PLAYER_LOGIN")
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
SLASH_FOREVERBARKER3 = "/barker"
SlashCmdList["FOREVERBARKER"] = function(msg)
    local rawTrim = str_gsub(str_gsub(tostring(msg or ""), "^%s+", ""), "%s+$", "")
    local cmd = str_lower(rawTrim)
    if cmd == "" then
        FB:ToggleMainUI("offers")
    elseif cmd == "offers" or cmd == "chat" or cmd == "scanner" or cmd == "scan" then
        FB:ToggleMainUI("offers")
    elseif cmd == "scan test" or cmd == "test" or cmd == "sample" then
        local n = FB:InjectSampleChatOffers()
        FB.uiState.activeTab = "offers"
        local f = FB:EnsureMainFrame()
        f:Show(); if f.Raise then f:Raise() end
        FB:RefreshMainUI()
        FB:Print(str_format("Loaded |cfff2c247%d|r realistic sample chat profiles (Shadøw Night, Milkyy Man Seller + WTB, Arcanum in Org) silently!", n))
    elseif cmd == "scan on" then
        FB:GetSettings().chatScannerEnabled = true
        FB:RefreshMainUI()
        FB:Print("Live Chat Offer & WTB Scanner: |cff4cff88ON (Discreet Behind-the-Scenes)|r")
    elseif cmd == "scan off" then
        FB:GetSettings().chatScannerEnabled = false
        FB:RefreshMainUI()
        FB:Print("Live Chat Offer & WTB Scanner: |cff9bb3ccPAUSED (0.00 ms)|r")
    elseif cmd == "scan clear" or cmd == "clear" then
        FB:ClearAllChatListings()
        FB:Print("Cleared live chat listings.")
    elseif cmd == "market" or cmd == "beacons" or cmd == "crafters" then
        FB:ToggleMainUI("market")
    elseif cmd == "terms" or cmd == "glossary" or cmd == "lexicon" or str_sub(cmd, 1, 6) == "terms " then
        local q = (str_sub(cmd, 1, 6) == "terms ") and str_gsub(str_sub(rawTrim, 7), "^%s+", "") or ""
        FB.uiState.glossarySearch = q
        FB.uiState.glossaryOffset = 0
        FB.uiState.activeTab = "glossary"
        local f = FB:EnsureMainFrame()
        f:Show(); if f.Raise then f:Raise() end
        if f.glossaryCtrl and f.glossaryCtrl.termSearchBox then
            f.glossaryCtrl.termSearchBox:SetText(q)
        end
        FB:RefreshMainUI()
    elseif str_sub(cmd, 1, 6) == "alias " then
        local body = str_sub(rawTrim, 7)
        local lhs, rhs = str_match(body, "^(.-)=(.*)$")
        if lhs and rhs then
            local ok, mode = FB:SetCustomTermAlias(lhs, rhs)
            if ok and mode == "added" then
                FB:Print("Saved custom term alias: |cfff2c247" .. str_gsub(lhs, "%s+$", "") .. "|r -> |cff4cff88" .. str_gsub(rhs, "^%s+", "") .. "|r")
            elseif ok then
                FB:Print("Removed custom term alias: |cfff2c247" .. str_gsub(lhs, "%s+$", "") .. "|r")
            end
        else
            FB:Print("Usage: |cfff2c247/barker alias <shorthand> = <Canonical Meaning>|r (use `= remove` to delete)")
        end
    elseif cmd == "notify" or str_sub(cmd, 1, 7) == "notify " then
        local sub = str_sub(cmd, 8)
        local s = FB:GetSettings()
        if sub == "silent" or sub == "off" then s.notifyMode = "silent"
        elseif sub == "manual" then s.notifyMode = "manual"
        elseif sub == "auto" or sub == "once" then s.notifyMode = "auto_once"
        else FB:CycleNotifyMode() end
        FB:RefreshMainUI()
        FB:Print("Notification Mode: |cfff2c247" .. tostring(s.notifyMode) .. "|r")
    elseif cmd == "echoes" or cmd == "filter" then
        local s = FB:GetSettings()
        s.hideProtocolWhispers = (s.hideProtocolWhispers == false)
        FB:RefreshMainUI()
        FB:Print("Hide Protocol Whisper Echoes: " .. (s.hideProtocolWhispers and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "guide" or cmd == "tutorial" or cmd == "walkthrough" or cmd == "help" then
        FB:ShowGuide(1, true)
    elseif cmd == "stats" or cmd == "top" or cmd == "graphs" then
        if FB.ToggleStatsUI then FB:ToggleStatsUI() else FB:ToggleMainUI() end
    elseif cmd == "bark" or cmd == "open" or cmd == "shop" then
        FB:ToggleBarking()
    elseif cmd == "lock" or cmd == "lockpick" or cmd == "lockpicking" then
        FB.uiState.profFilter = "LOCKPICKING"
        FB:ToggleMainUI("market")
    elseif cmd == "bags" or cmd == "match" then
        FB:ToggleMainUI("market")
        FB:MatchMyBagsLockboxes(false)
    elseif cmd == "fullname" or cmd == "2ndname" then
        local s = FB:GetSettings()
        s.showSecondName = not (s.showSecondName == true)
        if FB.barkingActive then FB:SendBarkerBeacon() end
        FB:RefreshMainUI(); FB:RefreshLFGEmbedPanel()
        FB:Print("Show Full / 2nd Name: " .. (s.showSecondName and "|cff4cff88ON|r" or "|cff9bb3ccOFF (Single Name Only)|r"))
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
    elseif cmd == "chatleads" or cmd == "leads" or cmd == "monitor" then
        local s = FB:GetSettings()
        s.monitorChatLeads = (s.monitorChatLeads == false)
        FB:RefreshMainUI()
        FB:Print("While-Hosting Buyer-Only Trade/General Chat Monitor: " .. (s.monitorChatLeads and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "autobark" or cmd == "autocity" then
        local s = FB:GetSettings()
        s.autoBarkInCity = (s.autoBarkInCity == false)
        if s.autoBarkInCity and FB:IsInMajorCity() then
            FB._manualClosedCity = nil
            FB:EvaluateZoneAndPauseState("SLASH_AUTOBARK")
        end
        FB:RefreshMainUI(); FB:RefreshBarkerBeaconPill()
        FB:Print("Auto-Turn On When Entering Cities & Hubs: " .. (s.autoBarkInCity and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    elseif cmd == "theme" then
        FB:ToggleActiveTheme(false)
    else
        FB:Print("Commands: |cfff2c247/barker|r or |cfff2c247/fb|r (Live Chat Offers), |cfff2c247/barker scan test|r (Sample Preview), |cfff2c247/barker terms [query]|r (260+ Terms Glossary), |cfff2c247/barker alias <short> = <Meaning>|r, |cfff2c247/barker market|r, |cfff2c247/barker bark|r, |cfff2c247/barker bags|r, |cfff2c247/barker stats|r, |cfff2c247/barker theme|r.")
    end
end

if type(_G.IllusoryBiasHub) == "table" then
    if (not FB.IS_WOWENGINE_HOST) and type(_G.IllusoryBiasHub.RegisterAddon) == "function" then
        _G.IllusoryBiasHub:RegisterAddon("ForeverBarker", {
            title = "ForeverBarker Crafter Market",
            icon = ICON_PATH,
            order = 35,
            isLoaded = function() return true end,
            onOpen = function() FB:ToggleMainUI("offers") end,
            menuActions = {
                { label = "ForeverBarker Live Chat Offers", fn = function() FB:ToggleMainUI("offers") end },
                { label = "ForeverBarker Crafter Beacons", fn = function() FB:ToggleMainUI("market") end },
                { label = "ForeverBarker Terms Glossary", fn = function() FB:ToggleMainUI("glossary") end },
                { label = "ForeverBarker Guide", fn = function() FB:ShowGuide(1, true) end },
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
