local addonName, NS = ...
-- ============================================================================
-- ForeverNemesisUI.lua -- NPCScan-Style 3D Character Alert Card, Split-View
-- Kill Ledger & Hit List Dossier Window, Scanner Status Pill & 4-Step Guide
-- Built exclusively for World of Warcraft: Forever (1.60.1 / Interface 16001)
-- Strictly HIGH/MEDIUM strata | Zero Secure* Descendants | Dual Theme | 0 Overlaps
-- ============================================================================

local FN = (type(NS) == "table" and NS.ForeverNemesis) or _G.ForeverNemesis
if type(FN) ~= "table" or FN._uiLoaded then
    return
end
FN._uiLoaded = true

local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall
local time = time
local str_lower, str_upper, str_find, str_sub, str_gsub, str_match, str_format =
    string.lower, string.upper, string.find, string.sub, string.gsub, string.match, string.format
local math_floor, math_max, math_min, math_rad, math_cos, math_sin, math_deg, math_atan2 =
    math.floor, math.max, math.min, math.rad, math.cos, math.sin, math.deg, math.atan2
local tbl_insert, tbl_sort, tbl_concat = table.insert, table.sort, table.concat

local ICON_PATH = "Interface\\AddOns\\" .. (addonName or "ForeverNemesis") .. "\\Media\\ForeverNemesis-Icon"

local CLASS_ICON_TCOORDS = _G.CLASS_ICON_TCOORDS or {
    WARRIOR     = { 0.00, 0.25, 0.00, 0.25 },
    MAGE        = { 0.25, 0.50, 0.00, 0.25 },
    ROGUE       = { 0.50, 0.75, 0.00, 0.25 },
    DRUID       = { 0.75, 1.00, 0.00, 0.25 },
    HUNTER      = { 0.00, 0.25, 0.25, 0.50 },
    SHAMAN      = { 0.25, 0.50, 0.25, 0.50 },
    PRIEST      = { 0.50, 0.75, 0.25, 0.50 },
    WARLOCK     = { 0.75, 1.00, 0.25, 0.50 },
    PALADIN     = { 0.00, 0.25, 0.50, 0.75 },
    DEATHKNIGHT = { 0.25, 0.50, 0.50, 0.75 },
}

local SORT_MODES = {
    { id = "deaths",  label = "Sort: Most Deaths" },
    { id = "recent",  label = "Sort: Most Recent" },
    { id = "revenge", label = "Sort: Revenge Owed" },
    { id = "name",    label = "Sort: Name (A-Z)" },
    { id = "tracked", label = "Sort: Tracked First" },
}

-- ============================================================================
-- Combat & Special-Frame Helpers
-- ============================================================================

local function InCombat()
    if type(InCombatLockdown) == "function" then
        local ok, v = pcall(InCombatLockdown)
        return ok and v == true
    end
    return false
end

local function IsPlayerDeadNow()
    if type(UnitIsDeadOrGhost) == "function" then
        local ok, v = pcall(UnitIsDeadOrGhost, "player")
        if ok and not FN:IsSecret(v) and v == true then
            return true
        end
    end
    return false
end

local function RegisterSpecialFrame(globalName)
    if type(UISpecialFrames) ~= "table" or type(globalName) ~= "string" then return end
    for i = 1, #UISpecialFrames do
        if UISpecialFrames[i] == globalName then return end
    end
    tbl_insert(UISpecialFrames, globalName)
end

local function Trim(s)
    if type(s) ~= "string" then return "" end
    return str_gsub(str_gsub(s, "^%s+", ""), "%s+$", "")
end

local function FormatAgo(ts)
    local t = tonumber(ts)
    if not t or t <= 0 then return "Never" end
    local now = (type(time) == "function" and time()) or t
    local diff = math_max(0, now - t)
    if diff < 60 then return "Just now" end
    if diff < 3600 then return tostring(math_floor(diff / 60)) .. "m ago" end
    if diff < 86400 then return tostring(math_floor(diff / 3600)) .. "h ago" end
    return tostring(math_floor(diff / 86400)) .. "d ago"
end

local COMPACT_ZONE_MAP = {
    ["Warsong Gulch"]       = "WSG",
    ["Arathi Basin"]        = "AB",
    ["Alterac Valley"]      = "AV",
    ["Stranglethorn Vale"]  = "STV",
    ["Hillsbrad Foothills"] = "Hillsbrad",
    ["Blackrock Mountain"]  = "BRM",
    ["Eastern Plaguelands"] = "EPL",
    ["Western Plaguelands"] = "WPL",
}

local function FitButtonLabel(btn, text, padX)
    if not btn then return end
    local pad = tonumber(padX) or 8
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
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
        if fs.SetMaxLines then pcall(fs.SetMaxLines, fs, 1) end
    end
end

local function FormatLevelRaceClass(rec)
    if type(rec) ~= "table" then return "Unknown Character" end
    if FN.BackfillRecordClassAndRank then
        FN:BackfillRecordClassAndRank(rec)
    end
    local lvlTxt = "Lv ??"
    if type(rec.level) == "number" and rec.level > 0 then
        lvlTxt = "Lv " .. tostring(rec.level)
    elseif rec.isSkullLevel then
        lvlTxt = "Lv ?? (Skull)"
    end
    local race = (rec.raceLoc and rec.raceLoc ~= "") and rec.raceLoc or ""
    local cf = (rec.classFile and rec.classFile ~= "") and str_upper(tostring(rec.classFile)) or ""
    local clsPlain = (rec.classLoc and rec.classLoc ~= "") and rec.classLoc
        or ((cf ~= "" and FN.CLASS_LOCALIZED_NAMES and FN.CLASS_LOCALIZED_NAMES[cf]) or (cf ~= "" and cf or "Player"))
    local clsTxt = (cf ~= "") and FN:ColorizeName(clsPlain, cf) or clsPlain
    local sexTxt = (rec.sex == 2 and " (M)") or (rec.sex == 3 and " (F)") or ""
    if race ~= "" then
        return lvlTxt .. " " .. race .. " " .. clsTxt .. sexTxt
    end
    return lvlTxt .. " " .. clsTxt .. sexTxt
end

local function FormatAlertLocation(zoneRaw, subZoneRaw, x, y)
    local zone = Trim(tostring(zoneRaw or ""))
    if zone == "" then zone = "Nearby" end
    local sub = Trim(tostring(subZoneRaw or ""))
    if sub ~= "" and str_lower(sub) == str_lower(zone) then
        sub = ""
    elseif sub ~= "" then
        local zFirst = str_match(zone, "^(%S+)")
        if zFirst and #zFirst >= 4 and str_lower(str_sub(sub, 1, #zFirst + 1)) == (str_lower(zFirst) .. " ") then
            sub = Trim(str_sub(sub, #zFirst + 2))
        end
    end
    local coordPart = (type(x) == "number" and type(y) == "number") and str_format(" (%.1f, %.1f)", x, y) or ""
    local base = (sub ~= "") and (zone .. " • " .. sub) or zone
    local maxBaseLen = 46 - #coordPart
    if maxBaseLen < 16 then maxBaseLen = 16 end
    if #base > maxBaseLen then
        if sub ~= "" and #(zone .. " • ") < maxBaseLen - 3 then
            local rem = maxBaseLen - #(zone .. " • ") - 2
            if rem >= 4 then
                base = zone .. " • " .. str_sub(sub, 1, rem) .. ".."
            else
                base = zone
            end
        else
            base = str_sub(zone, 1, maxBaseLen - 2) .. ".."
        end
    end
    return base .. coordPart
end

local function FormatKillRowZoneKB(zoneRaw, kbSpell)
    local zone = Trim(tostring(zoneRaw or "Unknown"))
    local kb = Trim(tostring(kbSpell or ""))
    if kb == "" then
        return zone
    end
    local full = zone .. " • " .. kb
    if #full <= 23 then
        return full
    end
    local shortZone = COMPACT_ZONE_MAP[zone] or zone
    return shortZone .. " • " .. kb
end

-- ============================================================================
-- Dual Theme Helper (IllusoryBias Navy/Crimson/Gold vs Standard WoW)
-- ============================================================================

function FN:EnsureWOWEngineThemeListener()
    if self._weThemeListenerHooked then return end
    local we = self.wowEngineNS
    if type(we) == "table" and type(we.Theme) == "table" and type(we.Theme.RegisterListener) == "function" then
        self._weThemeListenerHooked = true
        pcall(we.Theme.RegisterListener, we.Theme, "ForeverNemesisThemeSync", function()
            FN:RefreshAllUI()
        end)
    end
end

function FN:GetActiveTheme()
    self:EnsureWOWEngineThemeListener()
    if self.wowEngineNS then
        if type(self.wowEngineNS.Theme) == "table" and type(self.wowEngineNS.Theme.GetMode) == "function" then
            local okM, mode = pcall(self.wowEngineNS.Theme.GetMode, self.wowEngineNS.Theme)
            if okM and mode == "wow" then
                return "wow"
            elseif okM and mode == "default" then
                return "navy"
            end
        end
        if type(WOWEngineDB) == "table" and (WOWEngineDB.uiTheme or WOWEngineDB.theme) then
            local wt = str_lower(tostring(WOWEngineDB.uiTheme or WOWEngineDB.theme))
            if str_find(wt, "wow", 1, true) or str_find(wt, "standard", 1, true) or str_find(wt, "questie", 1, true) then
                return "wow"
            end
            return "navy"
        end
    end
    local s = self:GetSettings()
    return (s.theme == "wow") and "wow" or "navy"
end

local function SetQuestieTexColor(tex, r, g, b, a)
    if not tex then return end
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a or 1.0)
    elseif tex.SetTexture then
        tex:SetTexture("Interface\\Buttons\\WHITE8x8")
        if tex.SetVertexColor then tex:SetVertexColor(r, g, b, a or 1.0) end
    end
end

local function SetButtonNativeSlicesAlpha(btn, alphaVal)
    for _, k in ipairs({ "Left", "Middle", "Right" }) do
        local reg = btn[k]
        if type(reg) == "table" and reg.SetAlpha then
            pcall(reg.SetAlpha, reg, alphaVal)
        end
    end
    for _, gName in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        local fn = btn[gName]
        if type(fn) == "function" then
            local okT, tex = pcall(fn, btn)
            if okT and type(tex) == "table" and tex.SetAlpha then
                pcall(tex.SetAlpha, tex, alphaVal)
            end
        end
    end
end

function FN:StyleButton(btn, roleOpt, isActiveOpt, ownerFrameOpt)
    if not btn or btn._isSecure or btn._skipThemeButtonSkin then return btn end
    if roleOpt ~= nil then
        btn._themeRole = tostring(roleOpt)
    elseif btn._themeRole == nil then
        btn._themeRole = "secondary"
    end
    if isActiveOpt ~= nil then
        btn._themeActive = (isActiveOpt == true)
    end
    if type(ownerFrameOpt) == "table" then
        ownerFrameOpt._fnThemedBtns = ownerFrameOpt._fnThemedBtns or {}
        ownerFrameOpt._fnThemedBtnSet = ownerFrameOpt._fnThemedBtnSet or {}
        if not ownerFrameOpt._fnThemedBtnSet[btn] then
            ownerFrameOpt._fnThemedBtnSet[btn] = true
            tbl_insert(ownerFrameOpt._fnThemedBtns, btn)
        end
    end

    local theme = self:GetActiveTheme()
    if theme ~= "wow" then
        if btn._fnQuestieSkin then
            local sk = btn._fnQuestieSkin
            sk.bg:Hide()
            sk.bTop:Hide()
            sk.bBot:Hide()
            sk.bLeft:Hide()
            sk.bRight:Hide()
            sk.topAccent:Hide()
        end
        if btn._fnSlicesSuppressed then
            SetButtonNativeSlicesAlpha(btn, 1)
            btn._fnSlicesSuppressed = false
        end
        return btn
    end

    if not btn._fnQuestieSkin and btn.CreateTexture then
        local sk = {}
        sk.bg = btn:CreateTexture(nil, "BACKGROUND")
        sk.bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
        sk.bg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)

        sk.bTop = btn:CreateTexture(nil, "BORDER")
        sk.bTop:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
        sk.bTop:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
        sk.bTop:SetHeight(1)

        sk.bBot = btn:CreateTexture(nil, "BORDER")
        sk.bBot:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        sk.bBot:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        sk.bBot:SetHeight(1)

        sk.bLeft = btn:CreateTexture(nil, "BORDER")
        sk.bLeft:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
        sk.bLeft:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        sk.bLeft:SetWidth(1)

        sk.bRight = btn:CreateTexture(nil, "BORDER")
        sk.bRight:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
        sk.bRight:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        sk.bRight:SetWidth(1)

        sk.topAccent = btn:CreateTexture(nil, "ARTWORK")
        sk.topAccent:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
        sk.topAccent:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
        sk.topAccent:SetHeight(2)
        sk.topAccent:Hide()

        btn._fnQuestieSkin = sk
        if btn.HookScript then
            btn:HookScript("OnEnter", function(selfB)
                selfB._fnHovered = true
                if FN:GetActiveTheme() == "wow" then
                    FN:StyleButton(selfB, selfB._themeRole, selfB._themeActive)
                end
            end)
            btn:HookScript("OnLeave", function(selfB)
                selfB._fnHovered = false
                if FN:GetActiveTheme() == "wow" then
                    FN:StyleButton(selfB, selfB._themeRole, selfB._themeActive)
                end
            end)
        end
    end

    local sk = btn._fnQuestieSkin
    if not sk then return btn end
    SetButtonNativeSlicesAlpha(btn, 0)
    btn._fnSlicesSuppressed = true

    local role = btn._themeRole or "secondary"
    local isActive = (btn._themeActive == true)
    local isHover = (btn._fnHovered == true)
    local bgR, bgG, bgB, bgA = 0.114, 0.090, 0.071, 0.97
    local bdR, bdG, bdB, bdA = 0.370, 0.290, 0.196, 0.96
    local openBot, topBar = false, false

    if role == "primary" then
        if isHover then bgR, bgG, bgB, bgA = 0.45, 0.11, 0.11, 0.99
        else bgR, bgG, bgB, bgA = 0.35, 0.085, 0.085, 0.98 end
        bdR, bdG, bdB, bdA = 0.55, 0.43, 0.26, 1.0
    elseif role == "tab" then
        if isActive then
            bgR, bgG, bgB, bgA = 0.149, 0.118, 0.082, 0.99
            bdR, bdG, bdB, bdA = 0.851, 0.690, 0.263, 1.0
            openBot, topBar = true, true
        else
            if isHover then bgR, bgG, bgB, bgA = 0.153, 0.118, 0.082, 0.98
            else bgR, bgG, bgB, bgA = 0.071, 0.055, 0.043, 0.95 end
            bdR, bdG, bdB, bdA = isHover and 0.56 or 0.278, isHover and 0.44 or 0.220, isHover and 0.26 or 0.145, 0.94
        end
    elseif role == "chip" or role == "card" then
        if isActive then
            bgR, bgG, bgB, bgA = 0.173, 0.145, 0.082, 0.98
            bdR, bdG, bdB, bdA = 0.902, 0.761, 0.271, 1.0
        else
            if isHover then bgR, bgG, bgB, bgA = 0.153, 0.118, 0.082, 0.98
            else bgR, bgG, bgB, bgA = 0.106, 0.082, 0.063, 0.96 end
            bdR, bdG, bdB, bdA = isHover and 0.56 or 0.31, isHover and 0.44 or 0.24, isHover and 0.26 or 0.16, 0.94
        end
    elseif isHover then
        bgR, bgG, bgB, bgA = 0.169, 0.133, 0.098, 0.99
        bdR, bdG, bdB, bdA = 0.56, 0.44, 0.26, 1.0
    end

    SetQuestieTexColor(sk.bg, bgR, bgG, bgB, bgA)
    SetQuestieTexColor(sk.bTop, bdR, bdG, bdB, bdA)
    SetQuestieTexColor(sk.bBot, bdR, bdG, bdB, bdA)
    SetQuestieTexColor(sk.bLeft, bdR, bdG, bdB, bdA)
    SetQuestieTexColor(sk.bRight, bdR, bdG, bdB, bdA)
    sk.bg:Show()
    sk.bTop:Show()
    if openBot then sk.bBot:Hide() else sk.bBot:Show() end
    sk.bLeft:Show()
    sk.bRight:Show()
    if topBar then
        SetQuestieTexColor(sk.topAccent, bdR, bdG, bdB, bdA)
        sk.topAccent:Show()
    else
        sk.topAccent:Hide()
    end
    return btn
end

function FN:RefreshThemedButtons(ownerFrame)
    if type(ownerFrame) ~= "table" or type(ownerFrame._fnThemedBtns) ~= "table" then return end
    for _, btn in ipairs(ownerFrame._fnThemedBtns) do
        self:StyleButton(btn, btn._themeRole, btn._themeActive)
    end
end

function FN:ApplyThemeBackdrop(frame, kind)
    if not frame or not frame.SetBackdrop then return end
    local theme = self:GetActiveTheme()
    pcall(function()
        if kind == "alert" then
            frame:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            })
            if theme == "wow" then
                frame:SetBackdropColor(0.102, 0.067, 0.055, 0.98)
                frame:SetBackdropBorderColor(0.72, 0.54, 0.27, 1.0)
            else
                frame:SetBackdropColor(0.05, 0.09, 0.18, 0.97)
                frame:SetBackdropBorderColor(0.94, 0.24, 0.28, 1.0)
            end
        elseif kind == "panel" then
            if theme == "wow" then
                frame:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    tile = false, tileSize = 0, edgeSize = 1,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                frame:SetBackdropColor(0.063, 0.051, 0.039, 0.97)
                frame:SetBackdropBorderColor(0.350, 0.280, 0.185, 0.95)
            else
                frame:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 10,
                    insets = { left = 2, right = 2, top = 2, bottom = 2 },
                })
                frame:SetBackdropColor(0.06, 0.13, 0.24, 0.90)
                frame:SetBackdropBorderColor(0.18, 0.42, 0.66, 0.90)
            end
        elseif kind == "pill" then
            frame:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 10,
                insets = { left = 2, right = 2, top = 2, bottom = 2 },
            })
            local on = self:IsScannerEnabled()
            if theme == "wow" then
                frame:SetBackdropColor(0.086, 0.071, 0.055, 0.96)
                frame:SetBackdropBorderColor(on and 0.85 or 0.40, on and 0.69 or 0.32, on and 0.26 or 0.21, 1.0)
            else
                frame:SetBackdropColor(0.04, 0.10, 0.19, 0.95)
                frame:SetBackdropBorderColor(on and 0.96 or 0.32, on and 0.65 or 0.40, on and 0.14 or 0.52, 1.0)
            end
        else
            frame:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = true, tileSize = 16, edgeSize = 14,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            })
            if theme == "wow" then
                frame:SetBackdropColor(0.086, 0.071, 0.055, 0.98)
                frame:SetBackdropBorderColor(0.580, 0.460, 0.290, 1.0)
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

local function UpdateEditBoxPlaceholder(eb)
    if not eb or not eb.placeholderFS then return end
    local txt = (type(eb.GetText) == "function" and eb:GetText()) or ""
    local focused = (type(eb.HasFocus) == "function" and eb:HasFocus() == true) or (eb._hasFocus == true)
    if txt ~= "" or focused or (eb._placeholderText or "") == "" then
        eb.placeholderFS:Hide()
    else
        if FN:GetActiveTheme() == "wow" then
            eb.placeholderFS:SetTextColor(0.64, 0.56, 0.44, 0.85)
        else
            eb.placeholderFS:SetTextColor(0.55, 0.65, 0.78, 0.85)
        end
        eb.placeholderFS:Show()
    end
end

local function SetEditBoxValue(eb, txt)
    if not eb then return end
    if eb.SetText then eb:SetText(txt or "") end
    UpdateEditBoxPlaceholder(eb)
end

local function CreateStyledEditBox(parent, width, height, placeholderText)
    local eb = CreateThemedFrame("EditBox", nil, parent)
    eb:SetSize(width, height)
    eb:SetAutoFocus(false)
    if eb.SetFontObject then eb:SetFontObject("ChatFontNormal") end
    if eb.SetTextInsets then eb:SetTextInsets(6, 6, 2, 2) end
    if eb.SetMaxLetters then eb:SetMaxLetters(64) end
    FN:ApplyThemeBackdrop(eb, "panel")
    eb._placeholderText = tostring(placeholderText or "")

    local ph = eb:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ph:SetPoint("LEFT", eb, "LEFT", 7, 0)
    ph:SetPoint("RIGHT", eb, "RIGHT", -6, 0)
    ph:SetHeight(14)
    ph:SetJustifyH("LEFT")
    if ph.SetWordWrap then ph:SetWordWrap(false) end
    ph:SetText(eb._placeholderText)
    eb.placeholderFS = ph

    eb:SetScript("OnEscapePressed", function(selfEb) selfEb:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function(selfEb)
        selfEb._hasFocus = true
        UpdateEditBoxPlaceholder(selfEb)
    end)
    eb:SetScript("OnEditFocusLost", function(selfEb)
        selfEb._hasFocus = false
        UpdateEditBoxPlaceholder(selfEb)
    end)
    eb:SetScript("OnTextChanged", function(selfEb)
        UpdateEditBoxPlaceholder(selfEb)
    end)
    eb:SetScript("OnShow", function(selfEb)
        UpdateEditBoxPlaceholder(selfEb)
    end)
    UpdateEditBoxPlaceholder(eb)
    return eb
end

-- ============================================================================
-- 3D PlayerModel Helper (Mouse-Drag Rotation + Class Crest Fallback)
-- ============================================================================

local function AttachModelRotation(model)
    if not model then return end
    model._facing = 0.22
    model:EnableMouse(true)
    model:SetScript("OnMouseDown", function(selfM, btn)
        if btn == "LeftButton" and type(GetCursorPosition) == "function" then
            local cx = GetCursorPosition()
            selfM._dragX = cx
            selfM:SetScript("OnUpdate", function(m)
                if type(GetCursorPosition) ~= "function" then return end
                local nx = GetCursorPosition()
                if nx and m._dragX then
                    local dx = (nx - m._dragX) * 0.015
                    m._dragX = nx
                    m._facing = (m._facing or 0) + dx
                    if m.SetFacing then pcall(m.SetFacing, m, m._facing) end
                end
            end)
        end
    end)
    model:SetScript("OnMouseUp", function(selfM)
        selfM._dragX = nil
        selfM:SetScript("OnUpdate", nil)
    end)
    model:SetScript("OnHide", function(selfM)
        selfM._dragX = nil
        selfM:SetScript("OnUpdate", nil)
    end)
end

local function Update3DViewport(box, rec, unitToken, preserveExisting3D)
    if not box then return false end
    local recKey = (type(rec) == "table" and rec.key) or nil
    local applied3D = false
    if unitToken and type(unitToken) == "string" and unitToken ~= "" and type(UnitExists) == "function" then
        local okEx, ex = pcall(UnitExists, unitToken)
        if okEx and not FN:IsSecret(ex) and ex == true and box.model then
            if preserveExisting3D and box.model:IsShown() and box._activeModelKey ~= nil
                and box._activeModelKey == recKey and box._activeModelUnit == unitToken
            then
                applied3D = true
            else
                if box.model.ClearModel then pcall(box.model.ClearModel, box.model) end
                local okSet = false
                if box.model.SetUnit then
                    okSet = pcall(box.model.SetUnit, box.model, unitToken)
                end
                if okSet then
                    if box.model.SetPortraitZoom then pcall(box.model.SetPortraitZoom, box.model, 0) end
                    box.model._facing = 0.22
                    if box.model.SetFacing then pcall(box.model.SetFacing, box.model, 0.22) end
                    box.model:Show()
                    box._activeModelKey = recKey
                    box._activeModelUnit = unitToken
                    applied3D = true
                end
            end
        end
    end

    if applied3D then
        if box.fallbackIcon then box.fallbackIcon:Hide() end
        if box.fallbackText then box.fallbackText:Hide() end
    else
        box._activeModelKey = nil
        box._activeModelUnit = nil
        if box.model then box.model:Hide() end
        local cf = rec and rec.classFile and str_upper(tostring(rec.classFile)) or nil
        local tc = cf and CLASS_ICON_TCOORDS[cf] or nil
        if box.fallbackIcon then
            if tc then
                box.fallbackIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                box.fallbackIcon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
            else
                box.fallbackIcon:SetTexture(ICON_PATH)
                box.fallbackIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            box.fallbackIcon:Show()
        end
        if box.fallbackText then
            box.fallbackText:SetText("Target in-game\nfor live 3D gear")
            box.fallbackText:Show()
        end
    end
    return applied3D
end

-- ============================================================================
-- Out-of-Combat UIParent SecureActionButtonTemplate Overlay (/targetexact)
-- Preserves all 5 Snuggies v1.1.0.03 (ERR-107) & ERR-045 guarantees:
--   1. Parented strictly to UIParent (0 Secure* children in AlertFrame!)
--   2. HIGH strata + SetToplevel(true) + FrameLevel = max(win, slot) + 30
--   3. "[combat] hide; show" state driver, unconditionally unregistered on hide
--   4. ActionButtonUseKeyDown 0/1 AnyDown/AnyUp sync + eager pre-armed macrotext
--   5. Mid-combat close queues clean Hide() on PLAYER_REGEN_ENABLED
-- ============================================================================

local function QueryActionButtonUseKeyDown()
    if type(GetCVarBool) == "function" then
        local ok, val = pcall(GetCVarBool, "ActionButtonUseKeyDown")
        if ok and val ~= nil then return val and true or false end
    end
    if C_CVar and type(C_CVar.GetCVarBool) == "function" then
        local ok, val = pcall(C_CVar.GetCVarBool, "ActionButtonUseKeyDown")
        if ok and val ~= nil then return val and true or false end
    end
    if type(GetCVar) == "function" then
        local ok, raw = pcall(GetCVar, "ActionButtonUseKeyDown")
        if ok and raw ~= nil then
            return (tostring(raw) == "1" or tostring(raw) == "true")
        end
    end
    return false
end

local function SetSecureStateDriver(btn, active)
    if not btn then return end
    if active then
        if not btn._hasStateDriver then
            if type(RegisterStateDriver) == "function" then
                pcall(RegisterStateDriver, btn, "visibility", "[combat] hide; show")
            end
            btn._hasStateDriver = true
        end
    else
        if type(UnregisterStateDriver) == "function" then
            pcall(UnregisterStateDriver, btn, "visibility")
        end
        btn._hasStateDriver = false
    end
end

function FN:DisarmTargetSecureOverlay()
    local btn = self.targetSecureBtn
    if not btn then return end
    SetSecureStateDriver(btn, false)
    if InCombat() then
        self._pendingHideSecureOverlay = true
    else
        self._pendingHideSecureOverlay = false
        btn:SetAttribute("macrotext", "")
        btn:SetAttribute("macrotext1", "")
        btn:ClearAllPoints()
        btn:Hide()
    end
end

function FN:SyncTargetSecureOverlay()
    local af = self.alertFrame
    if not af or not af:IsShown() or not af.targetSlotBtn then
        self:DisarmTargetSecureOverlay()
        return
    end

    local slot = af.targetSlotBtn
    local targetName = Trim(tostring(af._targetExactName or ""))
    if targetName == "" then
        FitButtonLabel(slot, "Target Nemesis")
        slot:Disable()
        self:DisarmTargetSecureOverlay()
        return
    end

    local firstWord = str_match(targetName, "^(%S+)") or targetName
    local displayTarget = (#targetName <= 16) and targetName or firstWord
    local shortLabel = (#displayTarget > 16) and (str_sub(displayTarget, 1, 15) .. "..") or displayTarget
    if InCombat() then
        FitButtonLabel(slot, "Target (In Combat)")
        slot:Disable()
        return
    end

    FitButtonLabel(slot, "Target " .. shortLabel)
    slot:Enable()

    if not self.targetSecureBtn then
        local sec = CreateFrame("Button", "ForeverNemesisTargetSecureBtn", UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
        sec:SetFrameStrata("HIGH")
        if sec.SetToplevel then sec:SetToplevel(true) end
        sec:RegisterForClicks("AnyDown", "AnyUp")
        sec:SetAttribute("type", "macro")
        sec:SetAttribute("type1", "macro")
        sec:SetScript("PostClick", function()
            if FN.alertFrame and FN.alertFrame:IsShown() and FN.currentAlertKey then
                local lu = FN:FindLiveUnitForKey(FN.currentAlertKey)
                if lu then
                    FN:PullUnitStats(lu, "Target Click")
                end
            end
        end)
        sec:Hide()
        self.targetSecureBtn = sec
    end

    local btn = self.targetSecureBtn
    local cleanMacroTarget = str_gsub(targetName, "[\r\n]", "")
    local macro = "/targetexact " .. cleanMacroTarget
    if #macro > 250 then macro = str_sub(macro, 1, 250) end

    btn:SetAttribute("useOnKeyDown", QueryActionButtonUseKeyDown())
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("type1", "macro")
    btn:SetAttribute("macrotext", macro)
    btn:SetAttribute("macrotext1", macro)
    FitButtonLabel(btn, "|cfff5a623Target " .. shortLabel .. "|r")

    local winLvl = (af.GetFrameLevel and af:GetFrameLevel()) or 10
    local slotLvl = (slot.GetFrameLevel and slot:GetFrameLevel()) or (winLvl + 1)
    btn:SetFrameStrata("HIGH")
    btn:SetFrameLevel(math_min(9000, math_max(winLvl, slotLvl) + 30))
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", slot, "TOPLEFT", 0, 0)
    btn:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 0, 0)
    btn:SetSize(slot:GetWidth(), slot:GetHeight())
    SetSecureStateDriver(btn, true)
    btn:Show()
end

-- ============================================================================
-- Window 1: NPCScan-Style 3D Character & Pulled Stats Alert Card (488 x 244)
-- ============================================================================

function FN:EnsureAlertFrame()
    if self.alertFrame then return self.alertFrame end

    local f = CreateThemedFrame("Frame", "ForeverNemesisAlertFrame", UIParent)
    f:SetSize(488, 244)
    local pos = self:GetSettings().alertPos
    f:SetPoint(pos.point or "TOP", UIParent, pos.point or "TOP", pos.x or 0, pos.y or -132)
    f:SetFrameStrata("HIGH")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    self:ApplyThemeBackdrop(f, "alert")
    RegisterSpecialFrame("ForeverNemesisAlertFrame")

    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF)
        selfF:StopMovingOrSizing()
        local pt, _, _, x, y = selfF:GetPoint(1)
        if type(pt) == "string" and type(x) == "number" and type(y) == "number" then
            FN:GetSettings().alertPos = { point = pt, x = math_floor(x + 0.5), y = math_floor(y + 0.5) }
        end
        if not InCombat() then FN:SyncTargetSecureOverlay() end
    end)
    f:SetScript("OnMouseDown", function()
        if not InCombat() then FN:SyncTargetSecureOverlay() end
    end)
    f:SetScript("OnMouseUp", function()
        if not InCombat() then FN:SyncTargetSecureOverlay() end
    end)
    f:Hide()
    f:SetScript("OnHide", function()
        FN.currentAlertKey = nil
        FN.currentAlertUnit = nil
        FN:DisarmTargetSecureOverlay()
    end)

    -- Crimson/Gold Pulse Glow Overlay (0.00 ms native AnimationGroup!)
    local glow = f:CreateTexture(nil, "BACKGROUND")
    glow:SetPoint("TOPLEFT", 3, -3)
    glow:SetPoint("BOTTOMRIGHT", -3, 3)
    if glow.SetColorTexture then glow:SetColorTexture(0.75, 0.12, 0.16, 0.22) end
    if glow.CreateAnimationGroup then
        local ag = glow:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a1 = ag:CreateAnimation("Alpha")
        a1:SetFromAlpha(0.15)
        a1:SetToAlpha(0.75)
        a1:SetDuration(0.55)
        f.pulseAnim = ag
    end
    f.glow = glow

    local hdrBg = f:CreateTexture(nil, "ARTWORK")
    hdrBg:SetPoint("TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", -4, -4)
    hdrBg:SetHeight(24)
    if hdrBg.SetColorTexture then hdrBg:SetColorTexture(0.36, 0.06, 0.10, 0.92) end
    f.hdrBg = hdrBg

    local hdrTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdrTitle:SetPoint("TOPLEFT", 12, -8)
    hdrTitle:SetWidth(436)
    hdrTitle:SetHeight(16)
    hdrTitle:SetJustifyH("LEFT")
    hdrTitle:SetText("|cffff4d4dNEMESIS DETECTED|r |cfff5a623-- 3D AUTO-SCANNER|r")
    f.hdrTitle = hdrTitle

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    -- Left 3D Character Model Box (118 x 156 at x=12..130, y=-34..-190)
    local modelBox = CreateThemedFrame("Frame", nil, f)
    modelBox:SetSize(118, 156)
    modelBox:SetPoint("TOPLEFT", 12, -34)
    self:ApplyThemeBackdrop(modelBox, "panel")

    local model = CreateFrame("PlayerModel", nil, modelBox)
    model:SetPoint("TOPLEFT", 3, -3)
    model:SetPoint("BOTTOMRIGHT", -3, 3)
    AttachModelRotation(model)
    modelBox.model = model

    local fbIcon = modelBox:CreateTexture(nil, "ARTWORK")
    fbIcon:SetSize(44, 44)
    fbIcon:SetPoint("TOP", modelBox, "TOP", 0, -30)
    modelBox.fallbackIcon = fbIcon

    local fbTxt = modelBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fbTxt:SetPoint("BOTTOM", modelBox, "BOTTOM", 0, 14)
    fbTxt:SetWidth(106)
    fbTxt:SetHeight(28)
    fbTxt:SetJustifyH("CENTER")
    modelBox.fallbackText = fbTxt
    f.modelBox = modelBox

    -- Right Pulled Stats Stack (x=140..476, width=336, 8 non-overlapping rows)
    local function MakeAlertLine(yOff, fontObj, h)
        local fs = f:CreateFontString(nil, "OVERLAY", fontObj or "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 140, yOff)
        fs:SetWidth(336)
        fs:SetHeight(h or 14)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        return fs
    end

    f.nameFS   = MakeAlertLine(-34,  "GameFontNormalLarge", 16)
    f.guildFS  = MakeAlertLine(-53,  "GameFontHighlightSmall", 14)
    f.metaFS   = MakeAlertLine(-70,  "GameFontHighlightSmall", 14)
    f.statFS   = MakeAlertLine(-87,  "GameFontHighlightSmall", 14)
    f.rivalFS  = MakeAlertLine(-104, "GameFontHighlightSmall", 14)
    f.kbNoteFS = MakeAlertLine(-121, "GameFontHighlightSmall", 14)
    f.locFS    = MakeAlertLine(-138, "GameFontHighlightSmall", 14)
    f.hintFS   = MakeAlertLine(-155, "GameFontDisableSmall", 14)

    -- Bottom Action Row (y=-204, h=26: [Target] 216px | [Pin Spot] 124px | [Dismiss] 108px)
    local targetSlotBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    targetSlotBtn:SetSize(216, 26)
    targetSlotBtn:SetPoint("TOPLEFT", 12, -204)
    FitButtonLabel(targetSlotBtn, "Target Nemesis")
    targetSlotBtn:SetScript("OnEnter", function()
        if not InCombat() then FN:SyncTargetSecureOverlay() end
    end)
    targetSlotBtn:SetScript("OnClick", function()
        if InCombat() then
            FN:Print("Cannot arm /targetexact mid-combat; click Target as soon as combat drops.")
        end
    end)
    self:StyleButton(targetSlotBtn, "primary", false, f)
    f.targetSlotBtn = targetSlotBtn

    local pinBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    pinBtn:SetSize(124, 26)
    pinBtn:SetPoint("TOPLEFT", 236, -204)
    FitButtonLabel(pinBtn, "Pin Spot")
    pinBtn:SetScript("OnClick", function()
        local r = f._currentRec
        if r then
            FN:PinLocation(r.lastZone, r.lastMapID, r.lastX, r.lastY, r.name)
        end
    end)
    self:StyleButton(pinBtn, "secondary", false, f)
    f.pinBtn = pinBtn

    local dismissBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    dismissBtn:SetSize(108, 26)
    dismissBtn:SetPoint("TOPLEFT", 368, -204)
    FitButtonLabel(dismissBtn, "Dismiss")
    dismissBtn:SetScript("OnClick", function() f:Hide() end)
    self:StyleButton(dismissBtn, "secondary", false, f)
    f.dismissBtn = dismissBtn

    self.alertFrame = f
    return f
end

function FN:PopulateAlertCard(rec, unitToken, sourceLabel, isUpdateOnly)
    if type(rec) ~= "table" then return end
    if IsPlayerDeadNow() then return end
    if self.BackfillRecordClassAndRank then
        self:BackfillRecordClassAndRank(rec)
    end

    local f = self:EnsureAlertFrame()
    self:ApplyThemeBackdrop(f, "alert")
    self:ApplyThemeBackdrop(f.modelBox, "panel")
    self:RefreshThemedButtons(f)
    f._currentRec = rec
    f._targetExactName = rec.name or ""

    f.nameFS:SetText(self:ColorizeName(rec.fullName or rec.name, rec.classFile))
    if rec.guildName and rec.guildName ~= "" then
        local gRank = (rec.guildRankName and rec.guildRankName ~= "") and (" (" .. tostring(rec.guildRankName) .. ")") or ""
        f.guildFS:SetText("|cff9bb3cc<" .. tostring(rec.guildName) .. ">" .. gRank .. "|r")
    else
        local facLbl = (rec.faction and rec.faction ~= "") and (tostring(rec.faction) .. " Player") or "No Guild Recorded"
        f.guildFS:SetText("|cff7f93aa" .. facLbl .. "|r")
    end

    local dispRank = (self.GetDisplayRank and self:GetDisplayRank(rec)) or (rec.pvpRankName or "")
    local rankPart = (dispRank ~= "" and dispRank ~= "Unranked") and (" • |cfff5a623" .. dispRank .. "|r") or ""
    f.metaFS:SetText(FormatLevelRaceClass(rec) .. rankPart)

    local hpTxt = "-- HP"
    if type(rec.curHP) == "number" and type(rec.maxHP) == "number" and rec.maxHP > 100 then
        hpTxt = self:FormatNumber(rec.curHP) .. "/" .. self:FormatNumber(rec.maxHP) .. " HP"
    elseif type(rec.maxHP) == "number" and rec.maxHP > 100 then
        hpTxt = self:FormatNumber(rec.maxHP) .. " Max HP"
    end
    local rngTxt = (rec.rangeBand and rec.rangeBand ~= "") and (" • " .. rec.rangeBand) or ""
    f.statFS:SetText("|cff4cff88" .. hpTxt .. "|r" .. rngTxt .. " • |cff00aeff" .. tostring(sourceLabel or "Scanner") .. "|r")

    f.rivalFS:SetText(str_format(
        "Killed You: |cffff4d4d%dx|r   |   Revenge: |cff4cff88%dx|r",
        tonumber(rec.deathsTo) or 0,
        tonumber(rec.revengeKills) or 0
    ))

    if rec.note and rec.note ~= "" then
        f.kbNoteFS:SetText("|cfff5a623Note:|r " .. tostring(rec.note))
    elseif rec.lastKillingSpell and rec.lastKillingSpell ~= "" then
        local amt = (tonumber(rec.lastKillingAmount) or 0) > 0 and (" (" .. self:FormatNumber(rec.lastKillingAmount) .. ")") or ""
        f.kbNoteFS:SetText("|cffff8080Last KB:|r " .. tostring(rec.lastKillingSpell) .. amt)
    else
        f.kbNoteFS:SetText("|cff9bb3ccTracked Hit List Target|r")
    end

    f.locFS:SetText("|cffd7e3f4" .. FormatAlertLocation(rec.lastZone, rec.lastSubZone, rec.lastX, rec.lastY) .. "|r")

    local has3D = Update3DViewport(f.modelBox, rec, unitToken, isUpdateOnly == true)
    f.hintFS:SetText(str_format(
        "Sightings: %dx • %s",
        tonumber(rec.sightings) or 1,
        has3D and "Drag 3D model to rotate" or "Click Target to load 3D model"
    ))

    local s = self:GetSettings()
    if f.glow then
        if s.flashAlertBorder ~= false then
            f.glow:Show()
            if f.pulseAnim and f.pulseAnim.Play then pcall(f.pulseAnim.Play, f.pulseAnim) end
        else
            if f.pulseAnim and f.pulseAnim.Stop then pcall(f.pulseAnim.Stop, f.pulseAnim) end
            f.glow:Hide()
        end
    end

    if not isUpdateOnly then
        if s.playSound ~= false and type(PlaySound) == "function" then
            pcall(PlaySound, tonumber(s.soundID) or 8959, "Master")
        end
        if RaidNotice_AddMessage and RaidWarningFrame then
            pcall(RaidNotice_AddMessage, RaidWarningFrame,
                "NEMESIS SPOTTED: " .. tostring(rec.name) .. " (" .. tostring(sourceLabel or "Scanner") .. ")",
                { r = 1.0, g = 0.28, b = 0.28 })
        end
    end

    self.currentAlertKey = rec.key
    self.currentAlertUnit = unitToken
    f:Show()
    self:SyncTargetSecureOverlay()
end

-- ============================================================================
-- Window 2: Compact Draggable On-Screen Scanner Status Pill (176 x 26)
-- ============================================================================

function FN:EnsurePillFrame()
    if self.pillFrame then return self.pillFrame end

    local p = CreateThemedFrame("Button", "ForeverNemesisPillFrame", UIParent)
    p:SetSize(176, 26)
    local pos = self:GetSettings().pillPos
    p:SetPoint(pos.point or "TOP", UIParent, pos.point or "TOP", pos.x or 180, pos.y or -36)
    p:SetFrameStrata("MEDIUM")
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:SetMovable(true)
    p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    p:RegisterForDrag("LeftButton")

    local ic = p:CreateTexture(nil, "ARTWORK")
    ic:SetSize(16, 16)
    ic:SetPoint("LEFT", p, "LEFT", 7, 0)
    ic:SetTexture(ICON_PATH)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    p.icon = ic

    local lbl = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", p, "LEFT", 27, 0)
    lbl:SetWidth(142)
    lbl:SetHeight(16)
    lbl:SetJustifyH("LEFT")
    if lbl.SetWordWrap then lbl:SetWordWrap(false) end
    p.label = lbl

    p:SetScript("OnDragStart", function(selfP) selfP:StartMoving() end)
    p:SetScript("OnDragStop", function(selfP)
        selfP:StopMovingOrSizing()
        local pt, _, _, x, y = selfP:GetPoint(1)
        if type(pt) == "string" and type(x) == "number" and type(y) == "number" then
            FN:GetSettings().pillPos = { point = pt, x = math_floor(x + 0.5), y = math_floor(y + 0.5) }
        end
    end)
    p:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            FN:ToggleMainUI()
        else
            FN:ToggleScanner(false)
        end
    end)
    p:SetScript("OnEnter", function(selfP)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfP, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("|cff00aeffForeverNemesis|r |cfff5a623Auto-Scanner Pill|r")
        GameTooltip:AddLine("Left-Click: Toggle 6-Layer Scanner ON / OFF", 0.85, 0.92, 1.0)
        GameTooltip:AddLine("Right-Click: Open Kill Ledger & Hit List (/nemesis)", 0.85, 0.92, 1.0)
        GameTooltip:AddLine("Drag: Reposition Status Pill", 0.72, 0.80, 0.90)
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    self.pillFrame = p
    self:RefreshPillFrame()
    return p
end

function FN:RefreshPillFrame()
    local s = self:GetSettings()
    if s.showStatusPill == false then
        if self.pillFrame then self.pillFrame:Hide() end
        return
    end
    local p = self:EnsurePillFrame()
    self:ApplyThemeBackdrop(p, "pill")
    if self:IsScannerEnabled() then
        p.label:SetText("|cff4cff88Nemesis Scan: ON|r |cfff5a623(" .. tostring(self.activeWatchCount) .. ")|r")
    else
        p.label:SetText("|cff9bb3ccNemesis Scan: OFF|r")
    end
    p:Show()
end

-- ============================================================================
-- Window 3: Main Command Window + 3D Character Dossier (704 x 484)
-- Global names: ForeverNemesisFrame (and aliased ForeverNemesisMainFrame)
-- ============================================================================

local function CreateCheckRow(parent, x, y, textLabel, onToggle)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 28, y - 5)
    fs:SetWidth(416)
    fs:SetHeight(14)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    fs:SetText(textLabel)
    cb:SetScript("OnClick", function(selfCb)
        onToggle(selfCb:GetChecked() == true)
    end)
    return cb, fs
end

function FN:EnsureMainFrame()
    if self.mainFrame then return self.mainFrame end

    local f = CreateThemedFrame("Frame", "ForeverNemesisFrame", UIParent)
    _G.ForeverNemesisMainFrame = f
    f:SetSize(776, 484)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 18)
    f:SetFrameStrata("HIGH")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfF) selfF:StartMoving() end)
    f:SetScript("OnDragStop", function(selfF) selfF:StopMovingOrSizing() end)
    self:ApplyThemeBackdrop(f, "window")
    RegisterSpecialFrame("ForeverNemesisFrame")

    f._activeTab = 1
    f._sortIdx = 1
    f._killPage = 1
    f._watchPage = 1
    f._searchQuery = ""

    -- Header Bar (y=-4..-52)
    local hdrBg = f:CreateTexture(nil, "ARTWORK")
    hdrBg:SetPoint("TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", -4, -4)
    hdrBg:SetHeight(48)
    if hdrBg.SetColorTexture then hdrBg:SetColorTexture(0.06, 0.15, 0.30, 0.94) end
    f.hdrBg = hdrBg

    local hdrDivider = f:CreateTexture(nil, "OVERLAY")
    hdrDivider:SetPoint("BOTTOMLEFT", hdrBg, "BOTTOMLEFT", 0, 0)
    hdrDivider:SetPoint("BOTTOMRIGHT", hdrBg, "BOTTOMRIGHT", 0, 0)
    hdrDivider:SetHeight(1)
    if hdrDivider.SetColorTexture then hdrDivider:SetColorTexture(0.22, 0.44, 0.72, 0.85) end
    f.hdrDivider = hdrDivider

    local hdrIcon = f:CreateTexture(nil, "OVERLAY")
    hdrIcon:SetSize(26, 26)
    hdrIcon:SetPoint("TOPLEFT", 12, -13)
    hdrIcon:SetTexture(ICON_PATH)
    hdrIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local titleFS = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleFS:SetPoint("TOPLEFT", 44, -10)
    titleFS:SetWidth(296)
    titleFS:SetHeight(18)
    titleFS:SetJustifyH("LEFT")
    titleFS:SetText("|cff00aeffForeverNemesis|r |cfff5a623v" .. self.VERSION .. "|r")
    f.titleFS = titleFS

    local subFS = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subFS:SetPoint("TOPLEFT", 44, -30)
    subFS:SetWidth(296)
    subFS:SetHeight(14)
    subFS:SetJustifyH("LEFT")
    subFS:SetText("PvP Kill Ledger & 3D Character Auto-Scanner")
    f.subFS = subFS

    -- Header Action Buttons (x=348..734, generous width + 6px gaps)
    local scanToggleBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    scanToggleBtn:SetSize(116, 24)
    scanToggleBtn:SetPoint("TOPLEFT", 348, -14)
    FitButtonLabel(scanToggleBtn, "|cff4cff88Scanner: ON|r")
    scanToggleBtn:SetScript("OnClick", function() FN:ToggleScanner(false) end)
    self:StyleButton(scanToggleBtn, "chip", self:IsScannerEnabled(), f)
    f.scanToggleBtn = scanToggleBtn

    local addTargetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    addTargetBtn:SetSize(114, 24)
    addTargetBtn:SetPoint("TOPLEFT", 470, -14)
    FitButtonLabel(addTargetBtn, "+ Add Target")
    addTargetBtn:SetScript("OnClick", function() FN:AddCurrentTargetToWatchlist() end)
    self:StyleButton(addTargetBtn, "primary", false, f)
    f.addTargetBtn = addTargetBtn

    local guideBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    guideBtn:SetSize(74, 24)
    guideBtn:SetPoint("TOPLEFT", 590, -14)
    FitButtonLabel(guideBtn, "? Guide")
    guideBtn:SetScript("OnClick", function() FN:ShowGuide(1, true) end)
    self:StyleButton(guideBtn, "secondary", false, f)
    f.guideBtn = guideBtn

    local themeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    themeBtn:SetSize(64, 24)
    themeBtn:SetPoint("TOPLEFT", 670, -14)
    FitButtonLabel(themeBtn, "Theme")
    themeBtn:SetScript("OnClick", function()
        if FN.wowEngineNS and FN.wowEngineNS.Theme and type(FN.wowEngineNS.Theme.Toggle) == "function" then
            FN.wowEngineNS.Theme:Toggle(true)
        else
            local s = FN:GetSettings()
            s.theme = (s.theme == "wow") and "navy" or "wow"
        end
        FN:RefreshAllUI()
    end)
    self:StyleButton(themeBtn, "secondary", false, f)
    f.themeBtn = themeBtn

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -4, -6)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    f.closeBtn = closeBtn

    -- Top Folder Tab Buttons (y=-58, h=24)
    local tab1Btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tab1Btn:SetSize(156, 24)
    tab1Btn:SetPoint("TOPLEFT", 14, -58)
    FitButtonLabel(tab1Btn, "Kill Ledger (0)")
    tab1Btn:SetScript("OnClick", function() f._activeTab = 1; FN:RefreshMainFrame() end)
    self:StyleButton(tab1Btn, "tab", true, f)
    f.tab1Btn = tab1Btn

    local tab2Btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tab2Btn:SetSize(180, 24)
    tab2Btn:SetPoint("TOPLEFT", 176, -58)
    FitButtonLabel(tab2Btn, "Tracked Hit List (0)")
    tab2Btn:SetScript("OnClick", function() f._activeTab = 2; FN:RefreshMainFrame() end)
    self:StyleButton(tab2Btn, "tab", false, f)
    f.tab2Btn = tab2Btn

    local tab3Btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    tab3Btn:SetSize(146, 24)
    tab3Btn:SetPoint("TOPLEFT", 362, -58)
    FitButtonLabel(tab3Btn, "Settings & Audio")
    tab3Btn:SetScript("OnClick", function() f._activeTab = 3; FN:RefreshMainFrame() end)
    self:StyleButton(tab3Btn, "tab", false, f)
    f.tab3Btn = tab3Btn

    -- FU-124: Questie Right-Edge Vertical Icon Book-Tabs (36x36 protruding flush at TOPRIGHT -1, -46 - (i-1)*42; 0 2D overlaps!)
    local sideTabDefs = {
        { id = 1, label = "Kill Ledger",      desc = "All enemy players who killed you, last KB spell & Revenge score.", icon = "Interface\\Icons\\Ability_DualWield" },
        { id = 2, label = "Tracked Hit List", desc = "6-Layer NPCScan Character Auto-Scanner watchlist & manual add.",  icon = "Interface\\Icons\\Ability_Hunter_SniperShot" },
        { id = 3, label = "Settings & Audio", desc = "Scanner toggles, NPCScan alert sounds, cooldown & minimap options.", icon = "Interface\\Icons\\INV_Gizmo_02" },
    }
    f.sideTabs = {}
    local function StyleNemesisSideTab(stb, isActive, isHover)
        local isWow = (FN:GetActiveTheme() == "wow")
        if isWow then
            if isActive then
                SetQuestieTexColor(stb.outerBorder, 0.949, 0.780, 0.220, 1.0)
                SetQuestieTexColor(stb.housingBg, 0.145, 0.114, 0.078, 0.99)
            else
                SetQuestieTexColor(stb.outerBorder, 0.369, 0.294, 0.196, 0.96)
                if isHover then SetQuestieTexColor(stb.housingBg, 0.145, 0.114, 0.078, 0.99)
                else SetQuestieTexColor(stb.housingBg, 0.094, 0.075, 0.055, 0.98) end
            end
        else
            if isActive then
                SetQuestieTexColor(stb.outerBorder, 0.961, 0.651, 0.137, 1.0)
                SetQuestieTexColor(stb.housingBg, 0.075, 0.185, 0.350, 0.99)
            else
                SetQuestieTexColor(stb.outerBorder, 0.24, 0.44, 0.70, 0.96)
                if isHover then SetQuestieTexColor(stb.housingBg, 0.075, 0.185, 0.350, 0.99)
                else SetQuestieTexColor(stb.housingBg, 0.039, 0.098, 0.184, 0.98) end
            end
        end
        local showGlow = isActive or isHover
        local gAlpha = isActive and 1.0 or 0.45
        for _, gTex in ipairs(stb.glowEdges) do
            if showGlow then
                SetQuestieTexColor(gTex, 0.949, 0.780, 0.220, gAlpha)
                gTex:Show()
            else
                gTex:Hide()
            end
        end
        if stb.icon and stb.icon.SetAlpha then
            stb.icon:SetAlpha((isActive or isHover) and 1.0 or 0.68)
        end
    end

    for idx, sDef in ipairs(sideTabDefs) do
        local stb = CreateFrame("Button", "ForeverNemesisSideTab" .. tostring(idx), f)
        stb._skipThemeButtonSkin = true
        stb._sideTabId = sDef.id
        stb:SetSize(36, 36)
        stb:SetPoint("TOPLEFT", f, "TOPRIGHT", -1, -46 - (idx - 1) * 42)

        local outerBorder = stb:CreateTexture(nil, "BACKGROUND")
        outerBorder:SetAllPoints(stb)
        stb.outerBorder = outerBorder

        local housingBg = stb:CreateTexture(nil, "BORDER")
        housingBg:SetPoint("TOPLEFT", stb, "TOPLEFT", 1, -1)
        housingBg:SetPoint("BOTTOMRIGHT", stb, "BOTTOMRIGHT", -1, 1)
        stb.housingBg = housingBg

        local gTop = stb:CreateTexture(nil, "ARTWORK")
        gTop:SetPoint("TOPLEFT", stb, "TOPLEFT", 2, -2)
        gTop:SetPoint("TOPRIGHT", stb, "TOPRIGHT", -2, -2)
        gTop:SetHeight(2)
        local gBot = stb:CreateTexture(nil, "ARTWORK")
        gBot:SetPoint("BOTTOMLEFT", stb, "BOTTOMLEFT", 2, 2)
        gBot:SetPoint("BOTTOMRIGHT", stb, "BOTTOMRIGHT", -2, 2)
        gBot:SetHeight(2)
        local gLeft = stb:CreateTexture(nil, "ARTWORK")
        gLeft:SetPoint("TOPLEFT", stb, "TOPLEFT", 2, -2)
        gLeft:SetPoint("BOTTOMLEFT", stb, "BOTTOMLEFT", 2, 2)
        gLeft:SetWidth(2)
        local gRight = stb:CreateTexture(nil, "ARTWORK")
        gRight:SetPoint("TOPRIGHT", stb, "TOPRIGHT", -2, -2)
        gRight:SetPoint("BOTTOMRIGHT", stb, "BOTTOMRIGHT", -2, 2)
        gRight:SetWidth(2)
        stb.glowEdges = { gTop, gBot, gLeft, gRight }

        local ic = stb:CreateTexture(nil, "OVERLAY")
        ic:SetSize(22, 22)
        ic:SetPoint("CENTER", stb, "CENTER", 0, 0)
        ic:SetTexture(sDef.icon)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        stb.icon = ic

        stb:SetScript("OnClick", function()
            f._activeTab = sDef.id
            FN:RefreshMainFrame()
        end)
        stb:SetScript("OnEnter", function(selfStb)
            selfStb._hovered = true
            StyleNemesisSideTab(selfStb, f._activeTab == sDef.id, true)
            if GameTooltip then
                GameTooltip:SetOwner(selfStb, "ANCHOR_RIGHT")
                if GameTooltip.ClearLines then GameTooltip:ClearLines() end
                GameTooltip:AddLine("|cfff2c738" .. sDef.label .. "|r")
                GameTooltip:AddLine(sDef.desc, 0.90, 0.93, 0.98, true)
                GameTooltip:Show()
            end
        end)
        stb:SetScript("OnLeave", function(selfStb)
            selfStb._hovered = false
            StyleNemesisSideTab(selfStb, f._activeTab == sDef.id, false)
            if GameTooltip then GameTooltip:Hide() end
        end)

        f.sideTabs[idx] = stb
    end

    function f:RefreshSideTabs(activeTabOpt)
        local act = tonumber(activeTabOpt) or self._activeTab or 1
        for _, stb in ipairs(self.sideTabs or {}) do
            StyleNemesisSideTab(stb, stb._sideTabId == act, stb._hovered == true)
        end
    end

    -- Left Main Content Pane (470 x 382 at TOPLEFT 14, -88)
    local leftPane = CreateThemedFrame("Frame", nil, f)
    leftPane:SetSize(470, 382)
    leftPane:SetPoint("TOPLEFT", 14, -88)
    self:ApplyThemeBackdrop(leftPane, "panel")
    f.leftPane = leftPane

    -- ========================================================================
    -- TAB 1 PANE: Kill Ledger (All Players Who Killed You / Revenge Kills)
    -- ========================================================================
    local t1 = CreateFrame("Frame", nil, leftPane)
    t1:SetAllPoints(leftPane)
    f.tab1Pane = t1

    local sLbl = t1:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sLbl:SetPoint("TOPLEFT", 8, -12)
    sLbl:SetWidth(46)
    sLbl:SetHeight(14)
    sLbl:SetJustifyH("LEFT")
    sLbl:SetText("Search:")

    local searchBox = CreateStyledEditBox(t1, 164, 22, "Filter name, guild...")
    searchBox:SetPoint("TOPLEFT", 56, -8)
    searchBox:HookScript("OnTextChanged", function(selfEb)
        f._searchQuery = str_lower(Trim(selfEb:GetText() or ""))
        f._killPage = 1
        FN:RefreshMainFrame()
    end)
    searchBox:SetScript("OnEnterPressed", function(selfEb) selfEb:ClearFocus() end)
    t1.searchBox = searchBox

    local sortBtn = CreateFrame("Button", nil, t1, "UIPanelButtonTemplate")
    sortBtn:SetSize(160, 22)
    sortBtn:SetPoint("TOPLEFT", 226, -8)
    FitButtonLabel(sortBtn, SORT_MODES[1].label)
    sortBtn:SetScript("OnClick", function()
        f._sortIdx = (f._sortIdx % #SORT_MODES) + 1
        f._killPage = 1
        FN:RefreshMainFrame()
    end)
    self:StyleButton(sortBtn, "secondary", false, f)
    t1.sortBtn = sortBtn

    local kPrevBtn = CreateFrame("Button", nil, t1, "UIPanelButtonTemplate")
    kPrevBtn:SetSize(24, 22)
    kPrevBtn:SetPoint("TOPLEFT", 392, -8)
    FitButtonLabel(kPrevBtn, "<", 4)
    kPrevBtn:SetScript("OnClick", function()
        if f._killPage > 1 then f._killPage = f._killPage - 1; FN:RefreshMainFrame() end
    end)
    self:StyleButton(kPrevBtn, "secondary", false, f)
    t1.prevBtn = kPrevBtn

    local kPageLbl = t1:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    kPageLbl:SetPoint("TOPLEFT", 417, -12)
    kPageLbl:SetWidth(20)
    kPageLbl:SetHeight(14)
    kPageLbl:SetJustifyH("CENTER")
    t1.pageLbl = kPageLbl

    local kNextBtn = CreateFrame("Button", nil, t1, "UIPanelButtonTemplate")
    kNextBtn:SetSize(24, 22)
    kNextBtn:SetPoint("TOPLEFT", 438, -8)
    FitButtonLabel(kNextBtn, ">", 4)
    kNextBtn:SetScript("OnClick", function()
        f._killPage = f._killPage + 1
        FN:RefreshMainFrame()
    end)
    self:StyleButton(kNextBtn, "secondary", false, f)
    t1.nextBtn = kNextBtn

    -- Column Headers (y=-36)
    local function MakeColHdr(parent, x, y, w, txt)
        local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetWidth(w)
        fs:SetHeight(14)
        fs:SetJustifyH("LEFT")
        fs:SetText("|cfff5a623" .. txt .. "|r")
        return fs
    end
    MakeColHdr(t1, 10,  -36, 38,  "Scan")
    MakeColHdr(t1, 54,  -36, 146, "Player / Class")
    MakeColHdr(t1, 204, -36, 46,  "Killed")
    MakeColHdr(t1, 254, -36, 50,  "Revenge")
    MakeColHdr(t1, 308, -36, 152, "Zone / Last KB")

    t1.rows = {}
    for i = 1, 10 do
        local rf = CreateFrame("Frame", nil, t1)
        rf:SetSize(454, 28)
        rf:SetPoint("TOPLEFT", 8, -55 - (i - 1) * 30)

        local bg = rf:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(rf)
        if bg.SetColorTexture then bg:SetColorTexture(0.08, 0.16, 0.28, (i % 2 == 0) and 0.45 or 0.25) end
        rf.bg = bg

        local huntBtn = CreateFrame("Button", nil, rf, "UIPanelButtonTemplate")
        huntBtn:SetSize(38, 22)
        huntBtn:SetPoint("TOPLEFT", 2, -3)
        FitButtonLabel(huntBtn, "+", 4)
        huntBtn:SetScript("OnClick", function()
            if rf._key then FN:ToggleWatchTarget(rf._key) end
        end)
        self:StyleButton(huntBtn, "chip", false, f)
        rf.huntBtn = huntBtn

        local selBtn = CreateFrame("Button", nil, rf)
        selBtn:SetSize(408, 24)
        selBtn:SetPoint("TOPLEFT", 44, -2)
        selBtn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        selBtn:SetScript("OnClick", function()
            if rf._key then
                FN.selectedDossierKey = rf._key
                FN:RefreshMainFrame()
            end
        end)
        rf.selBtn = selBtn

        local nmFS = selBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nmFS:SetPoint("TOPLEFT", 2, -5)
        nmFS:SetWidth(146)
        nmFS:SetHeight(14)
        nmFS:SetJustifyH("LEFT")
        if nmFS.SetWordWrap then nmFS:SetWordWrap(false) end
        rf.nameFS = nmFS

        local dthFS = selBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        dthFS:SetPoint("TOPLEFT", 152, -5)
        dthFS:SetWidth(46)
        dthFS:SetHeight(14)
        dthFS:SetJustifyH("LEFT")
        rf.deathsFS = dthFS

        local revFS = selBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        revFS:SetPoint("TOPLEFT", 202, -5)
        revFS:SetWidth(50)
        revFS:SetHeight(14)
        revFS:SetJustifyH("LEFT")
        rf.revFS = revFS

        local znFS = selBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        znFS:SetPoint("TOPLEFT", 256, -5)
        znFS:SetWidth(150)
        znFS:SetHeight(14)
        znFS:SetJustifyH("LEFT")
        if znFS.SetWordWrap then znFS:SetWordWrap(false) end
        rf.zoneFS = znFS

        t1.rows[i] = rf
    end

    local t1Foot = t1:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    t1Foot:SetPoint("TOPLEFT", 10, -359)
    t1Foot:SetWidth(450)
    t1Foot:SetHeight(14)
    t1Foot:SetJustifyH("LEFT")
    if t1Foot.SetWordWrap then t1Foot:SetWordWrap(false) end
    t1.footerFS = t1Foot

    -- ========================================================================
    -- TAB 2 PANE: Tracked Hit List (Manual NPCScan Character Auto-Scanner)
    -- ========================================================================
    local t2 = CreateFrame("Frame", nil, leftPane)
    t2:SetAllPoints(leftPane)
    f.tab2Pane = t2

    local addNameBox = CreateStyledEditBox(t2, 156, 22, "Player name...")
    addNameBox:SetPoint("TOPLEFT", 8, -8)
    t2.addNameBox = addNameBox

    local addNoteBox = CreateStyledEditBox(t2, 162, 22, "Optional note...")
    addNoteBox:SetPoint("TOPLEFT", 170, -8)
    t2.addNoteBox = addNoteBox

    local function SubmitManualAdd()
        local nm = Trim(addNameBox:GetText() or "")
        local nt = Trim(addNoteBox:GetText() or "")
        if nm == "" then
            FN:Print("Type a character name in the first box (or click + Target).")
            return
        end
        if FN:AddToWatchlist(nm, nt, false) then
            SetEditBoxValue(addNameBox, "")
            SetEditBoxValue(addNoteBox, "")
            addNameBox:ClearFocus()
            addNoteBox:ClearFocus()
            UpdateEditBoxPlaceholder(addNameBox)
            UpdateEditBoxPlaceholder(addNoteBox)
        end
    end

    addNameBox:SetScript("OnEnterPressed", SubmitManualAdd)
    addNoteBox:SetScript("OnEnterPressed", SubmitManualAdd)

    local addSubmitBtn = CreateFrame("Button", nil, t2, "UIPanelButtonTemplate")
    addSubmitBtn:SetSize(124, 22)
    addSubmitBtn:SetPoint("TOPLEFT", 338, -8)
    FitButtonLabel(addSubmitBtn, "+ Add Nemesis")
    addSubmitBtn:SetScript("OnClick", SubmitManualAdd)
    self:StyleButton(addSubmitBtn, "primary", false, f)
    t2.addSubmitBtn = addSubmitBtn

    local wHintFS = t2:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    wHintFS:SetPoint("TOPLEFT", 10, -37)
    wHintFS:SetWidth(276)
    wHintFS:SetHeight(14)
    wHintFS:SetJustifyH("LEFT")
    wHintFS:SetText("Enter Name & Note above, or target in-game:")

    local wTgtBtn = CreateFrame("Button", nil, t2, "UIPanelButtonTemplate")
    wTgtBtn:SetSize(90, 20)
    wTgtBtn:SetPoint("TOPLEFT", 292, -34)
    FitButtonLabel(wTgtBtn, "+ Target")
    wTgtBtn:SetScript("OnClick", function()
        local nt = Trim(addNoteBox:GetText() or "")
        FN:AddCurrentTargetToWatchlist(nt ~= "" and nt or nil)
    end)
    self:StyleButton(wTgtBtn, "secondary", false, f)
    t2.wTgtBtn = wTgtBtn

    local wPrevBtn = CreateFrame("Button", nil, t2, "UIPanelButtonTemplate")
    wPrevBtn:SetSize(24, 20)
    wPrevBtn:SetPoint("TOPLEFT", 388, -34)
    FitButtonLabel(wPrevBtn, "<", 4)
    wPrevBtn:SetScript("OnClick", function()
        if f._watchPage > 1 then f._watchPage = f._watchPage - 1; FN:RefreshMainFrame() end
    end)
    self:StyleButton(wPrevBtn, "secondary", false, f)
    t2.prevBtn = wPrevBtn

    local wPageLbl = t2:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    wPageLbl:SetPoint("TOPLEFT", 413, -37)
    wPageLbl:SetWidth(24)
    wPageLbl:SetHeight(14)
    wPageLbl:SetJustifyH("CENTER")
    t2.pageLbl = wPageLbl

    local wNextBtn = CreateFrame("Button", nil, t2, "UIPanelButtonTemplate")
    wNextBtn:SetSize(24, 20)
    wNextBtn:SetPoint("TOPLEFT", 438, -34)
    FitButtonLabel(wNextBtn, ">", 4)
    wNextBtn:SetScript("OnClick", function()
        f._watchPage = f._watchPage + 1
        FN:RefreshMainFrame()
    end)
    self:StyleButton(wNextBtn, "secondary", false, f)
    t2.nextBtn = wNextBtn

    MakeColHdr(t2, 10,  -58, 36,  "On")
    MakeColHdr(t2, 52,  -58, 148, "Tracked Character")
    MakeColHdr(t2, 204, -58, 38,  "Seen")
    MakeColHdr(t2, 246, -58, 156, "Last Sighting / Note")
    MakeColHdr(t2, 406, -58, 54,  "Test/Del")

    t2.rows = {}
    for i = 1, 9 do
        local rf = CreateFrame("Frame", nil, t2)
        rf:SetSize(454, 28)
        rf:SetPoint("TOPLEFT", 8, -76 - (i - 1) * 31)

        local bg = rf:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(rf)
        if bg.SetColorTexture then bg:SetColorTexture(0.08, 0.16, 0.28, (i % 2 == 0) and 0.45 or 0.25) end
        rf.bg = bg

        local enBtn = CreateFrame("Button", nil, rf, "UIPanelButtonTemplate")
        enBtn:SetSize(36, 22)
        enBtn:SetPoint("TOPLEFT", 2, -3)
        FitButtonLabel(enBtn, "ON", 4)
        enBtn:SetScript("OnClick", function()
            if rf._key then
                local db = FN:GetDB()
                local cur = db.watchlist[rf._key]
                FN:SetWatchEnabled(rf._key, not (cur and cur.enabled ~= false))
            end
        end)
        self:StyleButton(enBtn, "chip", false, f)
        rf.enBtn = enBtn

        local selBtn = CreateFrame("Button", nil, rf)
        selBtn:SetSize(354, 24)
        selBtn:SetPoint("TOPLEFT", 42, -2)
        selBtn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        selBtn:SetScript("OnClick", function()
            if rf._key then
                FN.selectedDossierKey = rf._key
                FN:RefreshMainFrame()
            end
        end)
        rf.selBtn = selBtn

        local nmFS = selBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nmFS:SetPoint("TOPLEFT", 2, -5)
        nmFS:SetWidth(148)
        nmFS:SetHeight(14)
        nmFS:SetJustifyH("LEFT")
        if nmFS.SetWordWrap then nmFS:SetWordWrap(false) end
        rf.nameFS = nmFS

        local snFS = selBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        snFS:SetPoint("TOPLEFT", 154, -5)
        snFS:SetWidth(38)
        snFS:SetHeight(14)
        snFS:SetJustifyH("LEFT")
        rf.seenFS = snFS

        local ntFS = selBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        ntFS:SetPoint("TOPLEFT", 196, -5)
        ntFS:SetWidth(156)
        ntFS:SetHeight(14)
        ntFS:SetJustifyH("LEFT")
        if ntFS.SetWordWrap then ntFS:SetWordWrap(false) end
        rf.noteFS = ntFS

        local testRowBtn = CreateFrame("Button", nil, rf, "UIPanelButtonTemplate")
        testRowBtn:SetSize(24, 22)
        testRowBtn:SetPoint("TOPLEFT", 400, -3)
        FitButtonLabel(testRowBtn, "!", 4)
        testRowBtn:SetScript("OnClick", function()
            if rf._key then FN:TriggerTestPreview(rf._key) end
        end)
        self:StyleButton(testRowBtn, "secondary", false, f)
        rf.testRowBtn = testRowBtn

        local delRowBtn = CreateFrame("Button", nil, rf, "UIPanelButtonTemplate")
        delRowBtn:SetSize(24, 22)
        delRowBtn:SetPoint("TOPLEFT", 428, -3)
        FitButtonLabel(delRowBtn, "X", 4)
        delRowBtn:SetScript("OnClick", function()
            if rf._key then FN:RemoveFromWatchlist(rf._key, false) end
        end)
        self:StyleButton(delRowBtn, "secondary", false, f)
        rf.delRowBtn = delRowBtn

        t2.rows[i] = rf
    end

    local t2Foot = t2:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    t2Foot:SetPoint("TOPLEFT", 10, -359)
    t2Foot:SetWidth(450)
    t2Foot:SetHeight(14)
    t2Foot:SetJustifyH("LEFT")
    if t2Foot.SetWordWrap then t2Foot:SetWordWrap(false) end
    t2.footerFS = t2Foot

    -- ========================================================================
    -- TAB 3 PANE: Scanner, Audio & Minimap Settings
    -- ========================================================================
    local t3 = CreateFrame("Frame", nil, leftPane)
    t3:SetAllPoints(leftPane)
    f.tab3Pane = t3

    t3.cbScanner = CreateCheckRow(t3, 12, -10, "Enable 6-Layer NPCScan Auto-Scanner (0.00 ms when OFF)", function(v)
        FN:SetScannerEnabled(v, false)
    end)
    t3.cbSoftCone = CreateCheckRow(t3, 12, -38, "Enable 45-yd Forward Cone Radar (WoW Soft-Target Enemy)", function(v)
        FN:SetSoftEnemyConeEnabled(v, false)
    end)
    t3.cbPill = CreateCheckRow(t3, 12, -66, "Show Compact On-Screen Scanner Status Pill", function(v)
        FN:GetSettings().showStatusPill = v
        FN:RefreshPillFrame()
    end)
    t3.cbSound = CreateCheckRow(t3, 12, -94, "Play Loud NPCScan Sound Alert on Nemesis Sighting", function(v)
        FN:GetSettings().playSound = v
    end)
    t3.cbFlash = CreateCheckRow(t3, 12, -122, "Pulse Crimson Alert Glow & Raid-Warning Banner", function(v)
        FN:GetSettings().flashAlertBorder = v
    end)
    t3.cbAutoWatch = CreateCheckRow(t3, 12, -150, "Auto-Add Players Who Kill Me to Auto-Scanner", function(v)
        FN:GetSettings().autoWatchOnKill = v
    end)
    t3.cbPartySync = CreateCheckRow(t3, 12, -178, "Share & Receive Nemesis Sightings With Party Members", function(v)
        FN:GetSettings().partyAlertSync = v
    end)
    t3.cbSepMini = CreateCheckRow(t3, 12, -206, "Keep Separate ForeverNemesis Minimap Button", function(v)
        local db = FN:GetDB()
        db.settings.separateMinimapIcon = v
        db.separateMinimapIcon = v
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        else
            FN:UpdateStandaloneMinimapVisibility()
        end
    end)

    local soundBtn = CreateFrame("Button", nil, t3, "UIPanelButtonTemplate")
    soundBtn:SetSize(218, 24)
    soundBtn:SetPoint("TOPLEFT", 12, -240)
    FitButtonLabel(soundBtn, "Sound: Raid Warning")
    soundBtn:SetScript("OnClick", function()
        local s = FN:GetSettings()
        local idx = 1
        for i, p in ipairs(FN.SOUND_PRESETS) do
            if p.id == s.soundID then idx = i; break end
        end
        local nxt = FN.SOUND_PRESETS[(idx % #FN.SOUND_PRESETS) + 1]
        s.soundID = nxt.id
        if type(PlaySound) == "function" then pcall(PlaySound, s.soundID, "Master") end
        FN:RefreshMainFrame()
    end)
    self:StyleButton(soundBtn, "secondary", false, f)
    t3.soundBtn = soundBtn

    local cdBtn = CreateFrame("Button", nil, t3, "UIPanelButtonTemplate")
    cdBtn:SetSize(218, 24)
    cdBtn:SetPoint("TOPLEFT", 240, -240)
    FitButtonLabel(cdBtn, "Alert Cooldown: 45s")
    cdBtn:SetScript("OnClick", function()
        local s = FN:GetSettings()
        local idx = 1
        for i, v in ipairs(FN.COOLDOWN_PRESETS) do
            if v == s.alertCooldownSecs then idx = i; break end
        end
        s.alertCooldownSecs = FN.COOLDOWN_PRESETS[(idx % #FN.COOLDOWN_PRESETS) + 1]
        FN:RefreshMainFrame()
    end)
    self:StyleButton(cdBtn, "secondary", false, f)
    t3.cdBtn = cdBtn

    local testAlertBtn = CreateFrame("Button", nil, t3, "UIPanelButtonTemplate")
    testAlertBtn:SetSize(218, 26)
    testAlertBtn:SetPoint("TOPLEFT", 12, -270)
    FitButtonLabel(testAlertBtn, "|cff4cff88Test 3D Nemesis Alert|r")
    testAlertBtn:SetScript("OnClick", function() FN:TriggerTestPreview() end)
    self:StyleButton(testAlertBtn, "primary", false, f)
    t3.testAlertBtn = testAlertBtn

    local resetPosBtn = CreateFrame("Button", nil, t3, "UIPanelButtonTemplate")
    resetPosBtn:SetSize(218, 26)
    resetPosBtn:SetPoint("TOPLEFT", 240, -270)
    FitButtonLabel(resetPosBtn, "Reset Alert & Pill Pos")
    resetPosBtn:SetScript("OnClick", function() FN:ResetPositions() end)
    self:StyleButton(resetPosBtn, "secondary", false, f)
    t3.resetPosBtn = resetPosBtn

    local diagFS = t3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    diagFS:SetPoint("TOPLEFT", 12, -304)
    diagFS:SetWidth(446)
    diagFS:SetHeight(14)
    diagFS:SetJustifyH("LEFT")
    if diagFS.SetWordWrap then diagFS:SetWordWrap(false) end
    t3.diagFS = diagFS

    local tosFS = t3:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    tosFS:SetPoint("TOPLEFT", 12, -324)
    tosFS:SetWidth(446)
    tosFS:SetHeight(48)
    tosFS:SetJustifyH("LEFT")
    tosFS:SetJustifyV("TOP")
    tosFS:SetText("100% Interface 16001 & Blizzard TOS Compliant: Uses Blizzard Death Recap, Nameplates, Teammate/BG Radar, Mouseover, Target, Soft-Enemy & Emotes (zero restricted combat-log calls). Supports /nemesis (/fn) and /vengeance (/fv).")
    t3.tosFS = tosFS

    -- ========================================================================
    -- RIGHT PANE: 3D Character Dossier & Complete Pulled Stats (272 x 382)
    -- ========================================================================
    local dp = CreateThemedFrame("Frame", nil, f)
    dp:SetSize(272, 382)
    dp:SetPoint("TOPLEFT", 490, -88)
    self:ApplyThemeBackdrop(dp, "panel")
    f.dossierPane = dp

    local dNameFS = dp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    dNameFS:SetPoint("TOPLEFT", 10, -8)
    dNameFS:SetWidth(252)
    dNameFS:SetHeight(16)
    dNameFS:SetJustifyH("LEFT")
    if dNameFS.SetWordWrap then dNameFS:SetWordWrap(false) end
    dp.nameFS = dNameFS

    local dGuildFS = dp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dGuildFS:SetPoint("TOPLEFT", 10, -25)
    dGuildFS:SetWidth(252)
    dGuildFS:SetHeight(14)
    dGuildFS:SetJustifyH("LEFT")
    if dGuildFS.SetWordWrap then dGuildFS:SetWordWrap(false) end
    dp.guildFS = dGuildFS

    local dModelBox = CreateThemedFrame("Frame", nil, dp)
    dModelBox:SetSize(252, 128)
    dModelBox:SetPoint("TOPLEFT", 10, -42)
    self:ApplyThemeBackdrop(dModelBox, "panel")

    local dModel = CreateFrame("PlayerModel", nil, dModelBox)
    dModel:SetPoint("TOPLEFT", 3, -3)
    dModel:SetPoint("BOTTOMRIGHT", -3, 3)
    AttachModelRotation(dModel)
    dModelBox.model = dModel

    local dFbIcon = dModelBox:CreateTexture(nil, "ARTWORK")
    dFbIcon:SetSize(44, 44)
    dFbIcon:SetPoint("TOP", dModelBox, "TOP", 0, -24)
    dModelBox.fallbackIcon = dFbIcon

    local dFbTxt = dModelBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dFbTxt:SetPoint("BOTTOM", dModelBox, "BOTTOM", 0, 12)
    dFbTxt:SetWidth(232)
    dFbTxt:SetHeight(28)
    dFbTxt:SetJustifyH("CENTER")
    dModelBox.fallbackText = dFbTxt
    dp.modelBox = dModelBox

    local function MakeDossierLine(yOff)
        local fs = dp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 10, yOff)
        fs:SetWidth(252)
        fs:SetHeight(14)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        return fs
    end

    dp.line1 = MakeDossierLine(-176)
    dp.line2 = MakeDossierLine(-192)
    dp.line3 = MakeDossierLine(-208)
    dp.line4 = MakeDossierLine(-224)
    dp.line5 = MakeDossierLine(-240)
    dp.line6 = MakeDossierLine(-256)
    dp.line7 = MakeDossierLine(-272)

    local dNoteBox = CreateStyledEditBox(dp, 188, 22, "Add note for player...")
    dNoteBox:SetPoint("TOPLEFT", 10, -294)
    dp.noteBox = dNoteBox

    local dSaveNoteBtn = CreateFrame("Button", nil, dp, "UIPanelButtonTemplate")
    dSaveNoteBtn:SetSize(60, 22)
    dSaveNoteBtn:SetPoint("TOPLEFT", 202, -294)
    FitButtonLabel(dSaveNoteBtn, "Save")
    dSaveNoteBtn:SetScript("OnClick", function()
        if FN.selectedDossierKey then
            FN:SetNote(FN.selectedDossierKey, dNoteBox:GetText() or "")
            dNoteBox:ClearFocus()
            UpdateEditBoxPlaceholder(dNoteBox)
            FN:Print("Saved note for selected Nemesis.")
        end
    end)
    dNoteBox:SetScript("OnEnterPressed", function() dSaveNoteBtn:Click() end)
    self:StyleButton(dSaveNoteBtn, "secondary", false, f)
    dp.saveNoteBtn = dSaveNoteBtn

    local dTrackBtn = CreateFrame("Button", nil, dp, "UIPanelButtonTemplate")
    dTrackBtn:SetSize(142, 22)
    dTrackBtn:SetPoint("TOPLEFT", 10, -322)
    FitButtonLabel(dTrackBtn, "Track Target: OFF")
    dTrackBtn:SetScript("OnClick", function()
        if FN.selectedDossierKey then FN:ToggleWatchTarget(FN.selectedDossierKey) end
    end)
    self:StyleButton(dTrackBtn, "chip", false, f)
    dp.trackBtn = dTrackBtn

    local dPinBtn = CreateFrame("Button", nil, dp, "UIPanelButtonTemplate")
    dPinBtn:SetSize(106, 22)
    dPinBtn:SetPoint("TOPLEFT", 156, -322)
    FitButtonLabel(dPinBtn, "Pin Spot")
    dPinBtn:SetScript("OnClick", function()
        if FN.selectedDossierKey then
            local dos = FN:GetUnifiedDossier(FN.selectedDossierKey)
            if dos then FN:PinLocation(dos.lastZone, dos.lastMapID, dos.lastX, dos.lastY, dos.name) end
        end
    end)
    self:StyleButton(dPinBtn, "secondary", false, f)
    dp.pinBtn = dPinBtn

    local dAlertBtn = CreateFrame("Button", nil, dp, "UIPanelButtonTemplate")
    dAlertBtn:SetSize(252, 22)
    dAlertBtn:SetPoint("TOPLEFT", 10, -348)
    FitButtonLabel(dAlertBtn, "Preview 3D Alert Popup")
    dAlertBtn:SetScript("OnClick", function()
        FN:TriggerTestPreview(FN.selectedDossierKey)
    end)
    self:StyleButton(dAlertBtn, "primary", false, f)
    dp.alertBtn = dAlertBtn

    f:Hide()
    self.mainFrame = f
    return f
end

function FN:RefreshDossierPane()
    local f = self.mainFrame
    if not f or not f.dossierPane then return end
    local dp = f.dossierPane
    self:ApplyThemeBackdrop(dp, "panel")
    self:ApplyThemeBackdrop(dp.modelBox, "panel")
    self:ApplyThemeBackdrop(dp.noteBox, "panel")

    local dos = self.selectedDossierKey and self:GetUnifiedDossier(self.selectedDossierKey) or nil
    if not dos then
        dp.nameFS:SetText("|cfff5a623Nemesis 3D Dossier|r")
        dp.guildFS:SetText("|cff9bb3ccSelect any player row on the left|r")
        Update3DViewport(dp.modelBox, nil, nil)
        dp.line1:SetText("Tracks every enemy player who kills you")
        dp.line2:SetText("and auto-scans characters on your Hit List.")
        dp.line3:SetText("Pulled Stats: Level, Class, Race, Gender")
        dp.line4:SetText("Guild, PvP Honor Rank, Max HP & Power")
        dp.line5:SetText("Last Killing-Blow Ability & Known Spells")
        dp.line6:SetText("Sighting Zone, Map Coordinates & Notes")
        dp.line7:SetText("Click [Preview 3D Alert Popup] to test!")
        SetEditBoxValue(dp.noteBox, "")
        dp.noteBox:Disable()
        dp.saveNoteBtn:Disable()
        FitButtonLabel(dp.trackBtn, "Track Target: OFF")
        dp.trackBtn:Disable()
        dp.pinBtn:Disable()
        FitButtonLabel(dp.alertBtn, "Test 3D Alert (Self)")
        return
    end

    dp.nameFS:SetText(self:ColorizeName(dos.fullName or dos.name, dos.classFile))
    if dos.guildName and dos.guildName ~= "" then
        local gRank = (dos.guildRankName and dos.guildRankName ~= "") and (" (" .. dos.guildRankName .. ")") or ""
        dp.guildFS:SetText("|cff9bb3cc<" .. dos.guildName .. ">" .. gRank .. "|r")
    else
        dp.guildFS:SetText("|cff7f93aaNo Guild Recorded|r")
    end

    local liveUnit = self:FindLiveUnitForKey(dos.key)
    Update3DViewport(dp.modelBox, dos, liveUnit, true)

    dp.line1:SetText(FormatLevelRaceClass(dos))
    local fac = (dos.faction and dos.faction ~= "") and dos.faction or "Unknown"
    local rnk = (self.GetDisplayRank and self:GetDisplayRank(dos)) or ((dos.pvpRankName and dos.pvpRankName ~= "") and dos.pvpRankName or "Unranked")
    dp.line2:SetText("Faction: |cfff5a623" .. fac .. "|r • Rank: |cfff5a623" .. rnk .. "|r")

    local hpStr = (type(dos.maxHP) == "number" and dos.maxHP > 100) and (self:FormatNumber(dos.maxHP) .. " HP") or "-- HP"
    local pwStr = (type(dos.maxPower) == "number" and dos.maxPower > 0)
        and (" • " .. self:FormatNumber(dos.maxPower) .. " " .. tostring(dos.powerName or "Pwr"))
        or ""
    dp.line3:SetText("Stats: |cff4cff88" .. hpStr .. pwStr .. "|r")

    dp.line4:SetText(str_format("Killed You: |cffff4d4d%dx|r  |  Revenge: |cff4cff88%dx|r",
        tonumber(dos.deathsTo) or 0, tonumber(dos.revengeKills) or 0))

    if dos.lastKillingSpell and dos.lastKillingSpell ~= "" then
        local amt = (tonumber(dos.lastKillingAmount) or 0) > 0 and (" (" .. self:FormatNumber(dos.lastKillingAmount) .. ")") or ""
        dp.line5:SetText("Last KB: |cffff8080" .. tostring(dos.lastKillingSpell) .. amt .. "|r")
    else
        dp.line5:SetText("Last KB: |cff8aa2bcNone Recorded|r")
    end

    if type(dos.knownSpellsUsed) == "table" and #dos.knownSpellsUsed > 0 then
        dp.line6:SetText("Spells: |cffd7e3f4" .. tbl_concat(dos.knownSpellsUsed, ", ") .. "|r")
    else
        dp.line6:SetText("Sightings: |cff00aeff" .. tostring(dos.sightings or 0) .. "x|r")
    end

    local coord = (dos.lastX and dos.lastY) and str_format(" (%.1f, %.1f)", dos.lastX, dos.lastY) or ""
    dp.line7:SetText("Zone: |cffd7e3f4" .. tostring(dos.lastZone or "Unknown") .. coord .. "|r")

    dp.noteBox:Enable()
    if not dp.noteBox:HasFocus() then
        SetEditBoxValue(dp.noteBox, dos.note or "")
    end
    dp.saveNoteBtn:Enable()
    dp.trackBtn:Enable()
    FitButtonLabel(dp.trackBtn, dos.watchEnabled and "|cff4cff88Track Target: ON|r" or "|cff9bb3ccTrack Target: OFF|r")
    self:StyleButton(dp.trackBtn, "chip", dos.watchEnabled == true, f)
    dp.pinBtn:SetEnabled(dos.lastMapID ~= nil and dos.lastX ~= nil)
    FitButtonLabel(dp.alertBtn, "Preview 3D Alert Popup")
end

function FN:RefreshMainFrame()
    local f = self.mainFrame
    if not f then return end

    self:ApplyThemeBackdrop(f, "window")
    self:ApplyThemeBackdrop(f.leftPane, "panel")
    local theme = self:GetActiveTheme()
    if f.hdrBg and f.hdrBg.SetColorTexture then
        if theme == "wow" then
            f.hdrBg:SetColorTexture(0.125, 0.098, 0.071, 0.99)
        else
            f.hdrBg:SetColorTexture(0.06, 0.15, 0.30, 0.94)
        end
    end
    if f.hdrDivider and f.hdrDivider.SetColorTexture then
        if theme == "wow" then
            f.hdrDivider:SetColorTexture(0.43, 0.34, 0.21, 0.95)
        else
            f.hdrDivider:SetColorTexture(0.22, 0.44, 0.72, 0.85)
        end
    end

    local db = self:GetDB()
    local s = db.settings

    local scanOn = self:IsScannerEnabled()
    if scanOn then
        FitButtonLabel(f.scanToggleBtn, "|cff4cff88Scanner: ON|r")
    else
        FitButtonLabel(f.scanToggleBtn, "|cff9bb3ccScanner: OFF|r")
    end
    self:StyleButton(f.scanToggleBtn, "chip", scanOn, f)

    -- Collect Kill Ledger (STRICTLY deathsTo > 0 or revengeKills > 0!) & Watchlist arrays
    local killList = {}
    local kTotalCount, totalDeaths, totalRevenge = 0, 0, 0
    for k, rec in pairs(db.killers) do
        if self:IsEligibleKillLedgerRecord(rec) then
            kTotalCount = kTotalCount + 1
            local d = tonumber(rec.deathsTo) or 0
            totalDeaths = totalDeaths + d
            totalRevenge = totalRevenge + (tonumber(rec.revengeKills) or 0)
            local dos = self:GetUnifiedDossier(k)
            if dos then
                local q = f._searchQuery or ""
                local match = (q == "")
                    or (str_find(str_lower(dos.name or ""), q, 1, true) ~= nil)
                    or (str_find(str_lower(dos.guildName or ""), q, 1, true) ~= nil)
                    or (str_find(str_lower(dos.lastZone or ""), q, 1, true) ~= nil)
                    or (str_find(str_lower(dos.classLoc or dos.classFile or ""), q, 1, true) ~= nil)
                if match then
                    tbl_insert(killList, dos)
                end
            end
        end
    end

    local watchList = {}
    for k, rec in pairs(db.watchlist) do
        if type(rec) == "table" then
            local dos = self:GetUnifiedDossier(k)
            if dos then tbl_insert(watchList, dos) end
        end
    end

    local sortMode = (SORT_MODES[f._sortIdx] and SORT_MODES[f._sortIdx].id) or "deaths"
    tbl_sort(killList, function(a, b)
        if sortMode == "recent" then
            local ta, tb = tonumber(a.lastKilledMeAt) or 0, tonumber(b.lastKilledMeAt) or 0
            if ta ~= tb then return ta > tb end
        elseif sortMode == "revenge" then
            local oa = (tonumber(a.deathsTo) or 0) - (tonumber(a.revengeKills) or 0)
            local ob = (tonumber(b.deathsTo) or 0) - (tonumber(b.revengeKills) or 0)
            if oa ~= ob then return oa > ob end
        elseif sortMode == "name" then
            return str_lower(a.name or "") < str_lower(b.name or "")
        elseif sortMode == "tracked" then
            if a.watchEnabled ~= b.watchEnabled then return a.watchEnabled == true end
        end
        local da, dbN = tonumber(a.deathsTo) or 0, tonumber(b.deathsTo) or 0
        if da ~= dbN then return da > dbN end
        return str_lower(a.name or "") < str_lower(b.name or "")
    end)

    tbl_sort(watchList, function(a, b)
        if a.watchEnabled ~= b.watchEnabled then return a.watchEnabled == true end
        local sa, sb = tonumber(a.lastSeenAt) or 0, tonumber(b.lastSeenAt) or 0
        if sa ~= sb then return sa > sb end
        return str_lower(a.name or "") < str_lower(b.name or "")
    end)

    if self.selectedDossierKey and not self:GetUnifiedDossier(self.selectedDossierKey) then
        self.selectedDossierKey = nil
    end
    if not self.selectedDossierKey then
        if killList[1] then self.selectedDossierKey = killList[1].key
        elseif watchList[1] then self.selectedDossierKey = watchList[1].key end
    end

    local wTotalCount = 0
    for _ in pairs(db.watchlist) do wTotalCount = wTotalCount + 1 end

    FitButtonLabel(f.tab1Btn, (f._activeTab == 1 and "|cfff5a623" or "") .. "Kill Ledger (" .. tostring(kTotalCount) .. ")" .. (f._activeTab == 1 and "|r" or ""))
    FitButtonLabel(f.tab2Btn, (f._activeTab == 2 and "|cfff5a623" or "") .. "Tracked Hit List (" .. tostring(wTotalCount) .. ")" .. (f._activeTab == 2 and "|r" or ""))
    FitButtonLabel(f.tab3Btn, (f._activeTab == 3 and "|cfff5a623" or "") .. "Settings & Audio" .. (f._activeTab == 3 and "|r" or ""))

    self:StyleButton(f.tab1Btn, "tab", f._activeTab == 1, f)
    self:StyleButton(f.tab2Btn, "tab", f._activeTab == 2, f)
    self:StyleButton(f.tab3Btn, "tab", f._activeTab == 3, f)
    if f.RefreshSideTabs then
        f:RefreshSideTabs(f._activeTab)
    end

    f.tab1Pane:SetShown(f._activeTab == 1)
    f.tab2Pane:SetShown(f._activeTab == 2)
    f.tab3Pane:SetShown(f._activeTab == 3)

    -- Populate Tab 1
    local t1 = f.tab1Pane
    self:ApplyThemeBackdrop(t1.searchBox, "panel")
    UpdateEditBoxPlaceholder(t1.searchBox)
    FitButtonLabel(t1.sortBtn, SORT_MODES[f._sortIdx].label)
    local kMaxPage = math_max(1, math_floor((#killList + 9) / 10))
    if f._killPage > kMaxPage then f._killPage = kMaxPage end
    t1.pageLbl:SetText(tostring(f._killPage) .. "/" .. tostring(kMaxPage))
    t1.prevBtn:SetEnabled(f._killPage > 1)
    t1.nextBtn:SetEnabled(f._killPage < kMaxPage)

    local kOffset = (f._killPage - 1) * 10
    for i = 1, 10 do
        local row = t1.rows[i]
        local entry = killList[kOffset + i]
        if entry then
            row._key = entry.key
            local isSel = (self.selectedDossierKey == entry.key)
            if row.bg and row.bg.SetColorTexture then
                if theme == "wow" then
                    if isSel then row.bg:SetColorTexture(0.29, 0.22, 0.09, 0.90)
                    elseif i % 2 == 0 then row.bg:SetColorTexture(0.075, 0.060, 0.046, 0.94)
                    else row.bg:SetColorTexture(0.098, 0.078, 0.060, 0.94) end
                else
                    if isSel then row.bg:SetColorTexture(0.12, 0.28, 0.52, 0.78)
                    else row.bg:SetColorTexture(0.08, 0.16, 0.28, (i % 2 == 0) and 0.45 or 0.25) end
                end
            end
            FitButtonLabel(row.huntBtn, entry.watchEnabled and "|cff4cff88ON|r" or "+", 4)
            self:StyleButton(row.huntBtn, "chip", entry.watchEnabled == true, f)
            local lvlPart = (type(entry.level) == "number" and entry.level > 0) and (" L" .. tostring(entry.level))
                or (entry.isSkullLevel and " ??" or "")
            row.nameFS:SetText(self:ColorizeName(entry.name, entry.classFile) .. "|cff9bb3cc" .. lvlPart .. "|r")
            row.deathsFS:SetText("|cffff4d4d" .. tostring(entry.deathsTo or 0) .. "x|r")
            row.revFS:SetText("|cff4cff88" .. tostring(entry.revengeKills or 0) .. "x|r")
            row.zoneFS:SetText(FormatKillRowZoneKB(entry.lastZone or FormatAgo(entry.lastKilledMeAt), entry.lastKillingSpell))
            row:Show()
        else
            row._key = nil
            row:Hide()
        end
    end
    local showNameplateWarn = scanOn and (self.activeWatchCount > 0)
        and (type(self.AreEnemyNameplatesEnabled) == "function" and not self:AreEnemyNameplatesEnabled())
    local npWarnText = "|cffffb84dTip: Press 'V' (Enemy Nameplates ON) for automatic 40-yd hands-free 3D scanning!|r"

    if showNameplateWarn then
        t1.footerFS:SetText(npWarnText)
    else
        t1.footerFS:SetText(str_format(
            "PvP Deaths: %d  |  Revenge: %d  |  Click [+] to Track or row for Dossier",
            totalDeaths, totalRevenge
        ))
    end

    -- Populate Tab 2
    local t2 = f.tab2Pane
    self:ApplyThemeBackdrop(t2.addNameBox, "panel")
    self:ApplyThemeBackdrop(t2.addNoteBox, "panel")
    UpdateEditBoxPlaceholder(t2.addNameBox)
    UpdateEditBoxPlaceholder(t2.addNoteBox)
    local wMaxPage = math_max(1, math_floor((#watchList + 8) / 9))
    if f._watchPage > wMaxPage then f._watchPage = wMaxPage end
    t2.pageLbl:SetText(tostring(f._watchPage) .. "/" .. tostring(wMaxPage))
    t2.prevBtn:SetEnabled(f._watchPage > 1)
    t2.nextBtn:SetEnabled(f._watchPage < wMaxPage)

    local wOffset = (f._watchPage - 1) * 9
    for i = 1, 9 do
        local row = t2.rows[i]
        local entry = watchList[wOffset + i]
        if entry then
            row._key = entry.key
            local isSel = (self.selectedDossierKey == entry.key)
            if row.bg and row.bg.SetColorTexture then
                if theme == "wow" then
                    if isSel then row.bg:SetColorTexture(0.29, 0.22, 0.09, 0.90)
                    elseif i % 2 == 0 then row.bg:SetColorTexture(0.075, 0.060, 0.046, 0.94)
                    else row.bg:SetColorTexture(0.098, 0.078, 0.060, 0.94) end
                else
                    if isSel then row.bg:SetColorTexture(0.12, 0.28, 0.52, 0.78)
                    else row.bg:SetColorTexture(0.08, 0.16, 0.28, (i % 2 == 0) and 0.45 or 0.25) end
                end
            end
            FitButtonLabel(row.enBtn, entry.watchEnabled and "|cff4cff88ON|r" or "|cff9bb3cc--|r", 4)
            self:StyleButton(row.enBtn, "chip", entry.watchEnabled == true, f)
            local clsTag = ""
            if entry.classLoc and entry.classLoc ~= "" and #(entry.name or "") <= 14 then
                clsTag = " |cff9bb3cc" .. entry.classLoc .. "|r"
            end
            row.nameFS:SetText(self:ColorizeName(entry.name, entry.classFile) .. clsTag)
            row.seenFS:SetText("|cff00aeff" .. tostring(entry.sightings or 0) .. "x|r")
            local noteOrZone = (entry.note and entry.note ~= "") and entry.note
                or ((entry.lastZone and entry.lastZone ~= "") and (entry.lastZone .. " (" .. FormatAgo(entry.lastSeenAt) .. ")") or "Awaiting sighting")
            row.noteFS:SetText(noteOrZone)
            row:Show()
        else
            row._key = nil
            row:Hide()
        end
    end
    if showNameplateWarn then
        t2.footerFS:SetText(npWarnText)
    else
        t2.footerFS:SetText(str_format(
            "Active Targets: %d  |  Scanner: %s  |  Click [!] to preview Alert",
            self.activeWatchCount,
            scanOn and "ON (Hands-Free)" or "OFF (0.00 ms)"
        ))
    end

    -- Populate Tab 3
    local t3 = f.tab3Pane
    t3.cbScanner:SetChecked(s.scannerEnabled ~= false)
    if t3.cbSoftCone then
        t3.cbSoftCone:SetChecked(s.enableSoftEnemyCone == true)
    end
    t3.cbPill:SetChecked(s.showStatusPill ~= false)
    t3.cbSound:SetChecked(s.playSound ~= false)
    t3.cbFlash:SetChecked(s.flashAlertBorder ~= false)
    t3.cbAutoWatch:SetChecked(s.autoWatchOnKill == true)
    t3.cbPartySync:SetChecked(s.partyAlertSync ~= false)
    t3.cbSepMini:SetChecked(s.separateMinimapIcon == true)

    if t3.diagFS then
        if showNameplateWarn then
            t3.diagFS:SetText(npWarnText)
        elseif scanOn then
            t3.diagFS:SetText("|cff4cff88Radar Status: Enemy Nameplates (V) ON"
                .. (s.enableSoftEnemyCone and " + 45-yd Forward Cone ON" or "")
                .. " • 0.45s Multi-Token Sweep|r")
        else
            t3.diagFS:SetText("|cff9bb3ccRadar Status: Auto-Scanner OFF (0.00 ms dormant)|r")
        end
    end

    local soundLabel = "Raid Warning"
    for _, p in ipairs(self.SOUND_PRESETS) do
        if p.id == s.soundID then soundLabel = p.label; break end
    end
    FitButtonLabel(t3.soundBtn, "Sound: " .. soundLabel)
    FitButtonLabel(t3.cdBtn, "Alert Cooldown: " .. tostring(s.alertCooldownSecs) .. "s")

    self:RefreshDossierPane()
    self:RefreshThemedButtons(f)
end

function FN:ToggleMainUI(tabNum)
    local f = self:EnsureMainFrame()
    if tabNum and (tabNum == 1 or tabNum == 2 or tabNum == 3) then
        f._activeTab = tabNum
        self:RefreshMainFrame()
        f:Show()
        return
    end
    if f:IsShown() then
        f:Hide()
    else
        self:RefreshMainFrame()
        f:Show()
    end
end

function FN:ToggleSettingsFrame()
    self:ToggleMainUI()
end

function FN:ResetPositions()
    local s = self:GetSettings()
    s.pillPos = { point = "TOP", x = 180, y = -36 }
    s.alertPos = { point = "TOP", x = 0, y = -132 }
    if self.pillFrame then
        self.pillFrame:ClearAllPoints()
        self.pillFrame:SetPoint("TOP", UIParent, "TOP", 180, -36)
    end
    if self.alertFrame then
        self.alertFrame:ClearAllPoints()
        self.alertFrame:SetPoint("TOP", UIParent, "TOP", 0, -132)
        if not InCombat() then self:SyncTargetSecureOverlay() end
    end
    self:Print("Reset Scanner Pill & 3D Alert Popup positions.")
end

-- ============================================================================
-- Window 4: 4-Step Interactive Guide (ForeverNemesisGuideFrame, 500 x 324)
-- ============================================================================

local GUIDE_STEPS = {
    {
        sub = "Step 1 of 4 -- Automatic PvP Kill Ledger & Revenge Counter",
        heading = "Tracks Every Player Who Kills You (Zero Restricted Hooks)",
        body = "• Whenever an enemy player kills you in World PvP or Battlegrounds, ForeverNemesis reads Blizzard's authoritative Death Recap + 12s Hostile Engagement intelligence.\n\n• Automatically records how many times they killed you, their Killing-Blow Ability & Damage, Zone + Map (x, y) coordinates, and all pullable character stats.\n\n• Slaying them back automatically increments your Revenge Kills tally!",
    },
    {
        sub = "Step 2 of 4 -- Manual Hit List & Scanner ON / OFF Toggle",
        heading = "Curate Your Tracked Hit List Like NPCScan",
        body = "• Add any character manually in the Tracked Hit List tab, click [+ Add Target] while targeting a player, click [+] on any Kill Ledger row, or run /nemesis add <Name>.\n\n• Toggle the 6-Layer Auto-Scanner ON or OFF in 1 click from the movable on-screen Status Pill, header button, or /nemesis on|off.\n\n• When turned OFF, the scanner unregisters world chat/soft-enemy hooks (0.00 ms idle).",
    },
    {
        sub = "Step 3 of 4 -- Hands-Free 3D Character Radar & Pulled Stats",
        heading = "Nameplates (V), Teammate/BG Radar, 3D Model & /targetexact",
        body = "• Hands-Free Scanning: Keep Enemy Nameplates ON ('V') or enable the opt-in 45-yd Forward Cone Radar in Settings! ForeverNemesis sweeps Nameplates, Teammate/Enemy *target tokens, BG Objectives/Scoreboards, Mouseover & Emotes.\n\n• Pops a crimson/gold NPCScan-style card with a rotatable 3D Character Model, Level/Skull, Race, Class, Guild, PvP Rank, HP & Rivalry score.\n\n• Click [Target <Name>] out of combat to /targetexact instantly, or [Pin Spot] to drop a map waypoint!",
    },
    {
        sub = "Step 4 of 4 -- Both Slash Families (/nemesis & /vengeance)",
        heading = "Quick Commands & Dual Visual Themes",
        body = "• Both command families work identically: /nemesis (/fn) AND /vengeance (/vengance, /fv)!\n• /nemesis add <Name>  |  /nemesis on|off|toggle  |  /nemesis test  |  /nemesis pill\n• Click [Theme] anytime to switch between IllusoryBias Navy/Gold and Standard WoW.",
    },
}

function FN:EnsureGuideFrame()
    if self.guideFrame then return self.guideFrame end

    local g = CreateThemedFrame("Frame", "ForeverNemesisGuideFrame", UIParent)
    g:SetSize(500, 324)
    g:SetPoint("CENTER", UIParent, "CENTER", 0, 26)
    g:SetFrameStrata("HIGH")
    if g.SetToplevel then g:SetToplevel(true) end
    g:SetClampedToScreen(true)
    g:EnableMouse(true)
    g:SetMovable(true)
    g:RegisterForDrag("LeftButton")
    g:SetScript("OnDragStart", function(selfG) selfG:StartMoving() end)
    g:SetScript("OnDragStop", function(selfG) selfG:StopMovingOrSizing() end)
    self:ApplyThemeBackdrop(g, "window")
    RegisterSpecialFrame("ForeverNemesisGuideFrame")

    local hdrBg = g:CreateTexture(nil, "ARTWORK")
    hdrBg:SetPoint("TOPLEFT", 4, -4)
    hdrBg:SetPoint("TOPRIGHT", -4, -4)
    hdrBg:SetHeight(44)
    if hdrBg.SetColorTexture then hdrBg:SetColorTexture(0.06, 0.16, 0.34, 0.95) end
    g.hdrBg = hdrBg

    local title = g:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -9)
    title:SetWidth(440)
    title:SetHeight(18)
    title:SetJustifyH("LEFT")
    title:SetText("|cff00aeffForeverNemesis|r |cfff5a623Interactive 4-Step Guide|r")

    local sub = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 14, -29)
    sub:SetWidth(440)
    sub:SetHeight(14)
    sub:SetJustifyH("LEFT")
    g.subFS = sub

    local closeBtn = CreateFrame("Button", nil, g, "UIPanelCloseButton")
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function()
        FN:GetSettings().guideSeen = true
        g:Hide()
    end)

    g.pips = {}
    for i = 1, 4 do
        local pip = g:CreateTexture(nil, "ARTWORK")
        pip:SetSize(112, 5)
        pip:SetPoint("TOPLEFT", 14 + (i - 1) * 120, -54)
        if pip.SetColorTexture then pip:SetColorTexture(0.18, 0.32, 0.48, 0.70) end
        g.pips[i] = pip
    end

    local panel = CreateThemedFrame("Frame", nil, g)
    panel:SetSize(472, 206)
    panel:SetPoint("TOPLEFT", 14, -66)
    self:ApplyThemeBackdrop(panel, "panel")
    g.panel = panel

    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", 12, -10)
    heading:SetWidth(448)
    heading:SetHeight(18)
    heading:SetJustifyH("LEFT")
    g.headingFS = heading

    local body = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", 12, -34)
    body:SetWidth(448)
    body:SetHeight(130)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    g.bodyFS = body

    local openMainBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openMainBtn:SetSize(180, 24)
    openMainBtn:SetPoint("TOPLEFT", 12, -172)
    FitButtonLabel(openMainBtn, "Open Nemesis Ledger")
    openMainBtn:SetScript("OnClick", function()
        FN:GetSettings().guideSeen = true
        g:Hide()
        FN:ToggleMainUI(1)
    end)
    self:StyleButton(openMainBtn, "primary", false, g)
    g.openMainBtn = openMainBtn

    local testBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    testBtn:SetSize(208, 24)
    testBtn:SetPoint("TOPLEFT", 200, -172)
    FitButtonLabel(testBtn, "|cff4cff88Test 3D Alert (/fn test)|r")
    testBtn:SetScript("OnClick", function() FN:TriggerTestPreview() end)
    self:StyleButton(testBtn, "primary", false, g)
    g.testBtn = testBtn

    local skipBtn = CreateFrame("Button", nil, g, "UIPanelButtonTemplate")
    skipBtn:SetSize(80, 24)
    skipBtn:SetPoint("TOPLEFT", 14, -284)
    FitButtonLabel(skipBtn, "Close")
    skipBtn:SetScript("OnClick", function()
        FN:GetSettings().guideSeen = true
        g:Hide()
    end)
    self:StyleButton(skipBtn, "secondary", false, g)

    local stepLbl = g:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepLbl:SetPoint("TOPLEFT", 190, -289)
    stepLbl:SetWidth(90)
    stepLbl:SetHeight(14)
    stepLbl:SetJustifyH("CENTER")
    g.stepLbl = stepLbl

    local backBtn = CreateFrame("Button", nil, g, "UIPanelButtonTemplate")
    backBtn:SetSize(92, 24)
    backBtn:SetPoint("TOPLEFT", 292, -284)
    FitButtonLabel(backBtn, "< Back")
    backBtn:SetScript("OnClick", function()
        if (g._step or 1) > 1 then
            g._step = g._step - 1
            FN:RefreshGuideStep()
        end
    end)
    self:StyleButton(backBtn, "secondary", false, g)
    g.backBtn = backBtn

    local nextBtn = CreateFrame("Button", nil, g, "UIPanelButtonTemplate")
    nextBtn:SetSize(96, 24)
    nextBtn:SetPoint("TOPLEFT", 390, -284)
    FitButtonLabel(nextBtn, "Next >")
    nextBtn:SetScript("OnClick", function()
        if (g._step or 1) < #GUIDE_STEPS then
            g._step = (g._step or 1) + 1
            FN:RefreshGuideStep()
        else
            FN:GetSettings().guideSeen = true
            g:Hide()
        end
    end)
    self:StyleButton(nextBtn, "secondary", false, g)
    g.nextBtn = nextBtn

    g:Hide()
    self.guideFrame = g
    return g
end

function FN:RefreshGuideStep()
    local g = self:EnsureGuideFrame()
    self:ApplyThemeBackdrop(g, "window")
    self:ApplyThemeBackdrop(g.panel, "panel")
    if g.hdrBg and g.hdrBg.SetColorTexture then
        if self:GetActiveTheme() == "wow" then
            g.hdrBg:SetColorTexture(0.125, 0.098, 0.071, 0.99)
        else
            g.hdrBg:SetColorTexture(0.06, 0.16, 0.34, 0.95)
        end
    end
    self:RefreshThemedButtons(g)
    local step = math_max(1, math_min(#GUIDE_STEPS, tonumber(g._step) or 1))
    g._step = step
    local def = GUIDE_STEPS[step]
    g.subFS:SetText(def.sub)
    g.headingFS:SetText("|cfff5a623" .. def.heading .. "|r")
    g.bodyFS:SetText(def.body)
    g.stepLbl:SetText("Step " .. tostring(step) .. " / " .. tostring(#GUIDE_STEPS))
    g.backBtn:SetEnabled(step > 1)
    FitButtonLabel(g.nextBtn, step < #GUIDE_STEPS and "Next >" or "Finish")
    for i = 1, 4 do
        if g.pips[i] and g.pips[i].SetColorTexture then
            if i <= step then
                g.pips[i]:SetColorTexture(0.96, 0.65, 0.14, 0.95)
            else
                g.pips[i]:SetColorTexture(0.18, 0.32, 0.48, 0.55)
            end
        end
    end
end

function FN:ShowGuide(stepNum)
    if IsPlayerDeadNow() then return end
    local g = self:EnsureGuideFrame()
    g._step = tonumber(stepNum) or 1
    self:RefreshGuideStep()
    g:Show()
end

function FN:RefreshAllUI()
    self:RefreshPillFrame()
    if self.mainFrame and self.mainFrame:IsShown() then
        self:RefreshMainFrame()
    end
    if self.alertFrame and self.alertFrame:IsShown() then
        self:ApplyThemeBackdrop(self.alertFrame, "alert")
        self:ApplyThemeBackdrop(self.alertFrame.modelBox, "panel")
        self:RefreshThemedButtons(self.alertFrame)
        if not InCombat() then self:SyncTargetSecureOverlay() end
    end
    if self.guideFrame and self.guideFrame:IsShown() then
        self:RefreshGuideStep()
    end
end

-- ============================================================================
-- Standalone Minimap Button & Blizzard Options Panel (3-Tier IllusoryBiasHub)
-- ============================================================================

local function PosMinimap(btn, deg)
    if not btn or not Minimap then return end
    local rad = math_rad(tonumber(deg) or 142)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math_cos(rad) * 80, math_sin(rad) * 80)
end

function FN:EnsureStandaloneMinimapButton()
    if self.minimapBtn then return self.minimapBtn end
    if not Minimap then return nil end

    local btn = CreateFrame("Button", "ForeverNemesisMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local overlay = btn:CreateTexture(nil, "OVERLAY")
    overlay:SetSize(53, 53)
    overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    overlay:SetPoint("TOPLEFT")

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture(ICON_PATH)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function(selfB)
        selfB:SetScript("OnUpdate", function(b)
            if not Minimap or type(GetCursorPosition) ~= "function" then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if not mx or not my or not cx or not cy or not scale or scale == 0 then return end
            local deg = math_deg(math_atan2((cy / scale) - my, (cx / scale) - mx))
            local db = FN:GetDB()
            db.settings.minimapAngle = deg
            db.minimapAngle = deg
            PosMinimap(b, deg)
        end)
    end)
    btn:SetScript("OnDragStop", function(selfB) selfB:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            FN:ToggleScanner(false)
        else
            FN:ToggleMainUI()
        end
    end)
    btn:SetScript("OnEnter", function(selfB)
        if not GameTooltip then return end
        GameTooltip:SetOwner(selfB, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff00aeffForeverNemesis|r |cfff5a623PvP Kill Ledger & Auto-Scanner|r")
        GameTooltip:AddLine("Left-Click: Open Kill Ledger & Hit List (/nemesis)", 0.85, 0.92, 1.0)
        GameTooltip:AddLine("Right-Click: Toggle 6-Layer Auto-Scanner ON / OFF", 0.85, 0.92, 1.0)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    self.minimapBtn = btn
    return btn
end

function FN:ShowStandaloneMinimapButton()
    if self.IS_WOWENGINE_HOST then self:HideStandaloneMinimapButton(); return end
    if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.ShouldAddonShowOwnMinimapButton) == "function" then
        if not _G.IllusoryBiasHub:ShouldAddonShowOwnMinimapButton("ForeverNemesis") then
            self:HideStandaloneMinimapButton()
            return
        end
    end
    local btn = self:EnsureStandaloneMinimapButton()
    if btn then
        PosMinimap(btn, self:GetSettings().minimapAngle or 142)
        btn:Show()
    end
end

function FN:HideStandaloneMinimapButton()
    if self.minimapBtn then self.minimapBtn:Hide() end
end

function FN:UpdateStandaloneMinimapVisibility()
    if self.IS_WOWENGINE_HOST then
        self:HideStandaloneMinimapButton()
    else
        self:ShowStandaloneMinimapButton()
    end
end

if (not FN.IS_WOWENGINE_HOST) and Settings and type(Settings.RegisterCanvasLayoutCategory) == "function" then
    local optPanel = CreateFrame("Frame", "ForeverNemesisBlizzOptPanel", UIParent)
    local h = optPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    h:SetPoint("TOPLEFT", 16, -16)
    h:SetText("|cff00aeffForeverNemesis|r |cfff5a623v" .. FN.VERSION .. " -- PvP Kill Ledger & 3D Character Scanner|r")
    local d = optPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    d:SetPoint("TOPLEFT", 16, -42)
    d:SetWidth(540)
    d:SetJustifyH("LEFT")
    d:SetText("Tracks every player who has killed you (plus Revenge Kills) and auto-scans characters on your Hit List with a rotatable 3D PlayerModel & live pulled character stats.")
    local b1 = CreateFrame("Button", nil, optPanel, "UIPanelButtonTemplate")
    b1:SetSize(166, 24)
    b1:SetPoint("TOPLEFT", 16, -84)
    FitButtonLabel(b1, "Open Nemesis (/fn)")
    b1:SetScript("OnClick", function() FN:ToggleMainUI() end)
    local b2 = CreateFrame("Button", nil, optPanel, "UIPanelButtonTemplate")
    b2:SetSize(176, 24)
    b2:SetPoint("TOPLEFT", 192, -84)
    FitButtonLabel(b2, "|cff4cff88Test Alert (/fn test)|r")
    b2:SetScript("OnClick", function() FN:TriggerTestPreview() end)
    local b3 = CreateFrame("Button", nil, optPanel, "UIPanelButtonTemplate")
    b3:SetSize(140, 24)
    b3:SetPoint("TOPLEFT", 378, -84)
    FitButtonLabel(b3, "|cfff5a6234-Step Guide|r")
    b3:SetScript("OnClick", function() FN:ShowGuide(1) end)
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, optPanel, "ForeverNemesis")
    if ok and cat and Settings.RegisterAddOnCategory then
        pcall(Settings.RegisterAddOnCategory, cat)
    end
end

-- ============================================================================
-- UI Event Subscription, Addon Compartment, Both Slash Families & Hub
-- ============================================================================

FN:RegisterUIListener("ForeverNemesisMainUI", function(kind, payload)
    if kind == "LOGIN_READY" then
        FN:RefreshPillFrame()
        FN:UpdateStandaloneMinimapVisibility()
    elseif kind == "NEMESIS_DETECTED" then
        if type(payload) == "table" and payload.rec then
            FN:PopulateAlertCard(payload.rec, payload.unit, payload.source, false)
        end
        if FN.mainFrame and FN.mainFrame:IsShown() then
            FN:RefreshMainFrame()
        end
    elseif kind == "LIVE_UNIT_UPGRADE" then
        if FN.alertFrame and FN.alertFrame:IsShown() and type(payload) == "table" and payload.rec then
            FN:PopulateAlertCard(payload.rec, payload.unit, payload.source, true)
        end
        if FN.mainFrame and FN.mainFrame:IsShown() then
            FN:RefreshDossierPane()
        end
    elseif kind == "DOSSIER_UNIT_REFRESH" then
        if FN.mainFrame and FN.mainFrame:IsShown() then
            FN:RefreshDossierPane()
        end
    elseif kind == "PLAYER_DEAD" then
        if FN.alertFrame and FN.alertFrame:IsShown() then FN.alertFrame:Hide() end
        if FN.guideFrame and FN.guideFrame:IsShown() then FN.guideFrame:Hide() end
    elseif kind == "COMBAT_LOCKDOWN_START" then
        if FN.alertFrame and FN.alertFrame:IsShown() and FN.alertFrame.targetSlotBtn then
            FitButtonLabel(FN.alertFrame.targetSlotBtn, "Target (In Combat)")
            FN.alertFrame.targetSlotBtn:Disable()
        end
    elseif kind == "COMBAT_LOCKDOWN_END" then
        if FN._pendingHideSecureOverlay and FN.targetSecureBtn then
            FN._pendingHideSecureOverlay = false
            SetSecureStateDriver(FN.targetSecureBtn, false)
            FN.targetSecureBtn:SetAttribute("macrotext", "")
            FN.targetSecureBtn:SetAttribute("macrotext1", "")
            FN.targetSecureBtn:ClearAllPoints()
            FN.targetSecureBtn:Hide()
        end
        if FN.alertFrame and FN.alertFrame:IsShown() then
            FN:SyncTargetSecureOverlay()
        end
    else
        FN:RefreshAllUI()
    end
end)

function ForeverNemesis_OnAddonCompartmentClick(_, mouseBtn)
    if mouseBtn == "RightButton" then FN:ToggleScanner(false) else FN:ToggleMainUI() end
end
_G.ForeverNemesis_OnAddonCompartmentClick = ForeverNemesis_OnAddonCompartmentClick

local function ParseSlashAddArgs(rest)
    local qName, qNote = str_match(rest, '^"([^"]+)"%s*(.-)$')
    if not qName then
        qName, qNote = str_match(rest, "^'([^']+)'%s*(.-)$")
    end
    if qName and Trim(qName) ~= "" then
        qNote = Trim(str_gsub(qNote or "", "^[%-%|:]+%s*", ""))
        return Trim(qName), qNote
    end
    local sepName, sepNote = str_match(rest, "^(.-)%s+[%-%|:]%s+(.-)$")
    if sepName and Trim(sepName) ~= "" then
        return Trim(sepName), Trim(sepNote or "")
    end

    local words = {}
    for w in string.gmatch(rest, "%S+") do
        words[#words + 1] = w
    end
    if #words == 0 then return "", "" end
    if #words == 1 then return words[1], "" end

    local db = FN:GetDB()
    local twoWordKey = str_lower(words[1] .. " " .. words[2])
    local oneWordKey = str_lower(words[1])
    local function IsExactKnown(k)
        return (db.watchlist[k] ~= nil) or (db.killers[k] ~= nil)
            or (FN.intelCache[k] ~= nil) or (FN.recentHostiles[k] ~= nil)
    end
    if IsExactKnown(twoWordKey) then
        return words[1] .. " " .. words[2], tbl_concat(words, " ", 3)
    end
    if IsExactKnown(oneWordKey) then
        return words[1], tbl_concat(words, " ", 2)
    end
    if #words == 2 then
        -- WoW: Forever 1.60.1 two-part character name ("Sarrid Backwood")
        return words[1] .. " " .. words[2], ""
    end
    return words[1], tbl_concat(words, " ", 2)
end
function FN:HandleSlashCommand(rawMsg)
    local trimmed = Trim(tostring(rawMsg or ""))
    local cmd, rest = str_match(trimmed, "^(%S+)%s*(.-)$")
    cmd = str_lower(cmd or "")
    rest = Trim(rest or "")

    if cmd == "" then
        self:ToggleMainUI()
    elseif cmd == "kills" or cmd == "ledger" then
        self:ToggleMainUI(1)
    elseif cmd == "list" or cmd == "hitlist" or cmd == "watch" or cmd == "scan" then
        self:ToggleMainUI(2)
    elseif cmd == "settings" or cmd == "config" or cmd == "options" then
        self:ToggleMainUI(3)
    elseif cmd == "on" or cmd == "enable" then
        self:SetScannerEnabled(true, false)
    elseif cmd == "off" or cmd == "disable" then
        self:SetScannerEnabled(false, false)
    elseif cmd == "toggle" then
        self:ToggleScanner(false)
    elseif cmd == "add" or cmd == "track" or cmd == "hunt" then
        if rest == "" or str_lower(rest) == "target" then
            self:AddCurrentTargetToWatchlist()
        else
            local nm, nt = ParseSlashAddArgs(rest)
            self:AddToWatchlist(nm, nt, false)
        end
    elseif cmd == "remove" or cmd == "del" or cmd == "delete" or cmd == "untrack" then
        if rest == "" then
            self:Print("Usage: |cfff5a623/nemesis remove <CharacterName>|r")
        else
            self:RemoveFromWatchlist(rest, false)
        end
    elseif cmd == "pill" then
        local s = self:GetSettings()
        s.showStatusPill = not (s.showStatusPill ~= false)
        self:RefreshPillFrame()
        self:Print("Scanner Status Pill: " .. (s.showStatusPill and "|cff4cff88SHOWN|r" or "|cff9bb3ccHIDDEN|r"))
    elseif cmd == "cone" or cmd == "softenemy" then
        local cur = (self:GetSettings().enableSoftEnemyCone == true)
        if rest == "on" or rest == "enable" or rest == "1" then
            self:SetSoftEnemyConeEnabled(true, false)
        elseif rest == "off" or rest == "disable" or rest == "0" then
            self:SetSoftEnemyConeEnabled(false, false)
        else
            self:SetSoftEnemyConeEnabled(not cur, false)
        end
    elseif cmd == "test" or cmd == "preview" then
        self:TriggerTestPreview(rest ~= "" and rest or nil)
    elseif cmd == "status" or cmd == "diag" then
        self:PrintStatus()
    elseif cmd == "guide" or cmd == "tutorial" or cmd == "walkthrough" or cmd == "help" then
        self:ShowGuide(1)
    elseif cmd == "theme" then
        local s = self:GetSettings()
        s.theme = (s.theme == "wow") and "navy" or "wow"
        self:RefreshAllUI()
        self:Print("Theme: " .. (s.theme == "navy" and "|cff00aeffIllusoryBias Navy & Gold|r" or "|cfff5a623Standard WoW|r"))
    elseif cmd == "reset" then
        self:ResetPositions()
    elseif cmd == "separate" or cmd == "minimap" then
        local db = self:GetDB()
        local nv = not (db.settings.separateMinimapIcon == true)
        db.settings.separateMinimapIcon = nv
        db.separateMinimapIcon = nv
        if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
            _G.IllusoryBiasHub:RefreshMinimapButtons()
        else
            self:UpdateStandaloneMinimapVisibility()
        end
        self:Print("Keep Separate Minimap Icon: " .. (nv and "|cff4cff88ON|r" or "|cff9bb3ccOFF|r"))
    else
        self:Print("Commands (|cfff5a623/nemesis|r, |cfff5a623/fn|r, |cfff5a623/vengeance|r, |cfff5a623/vengance|r, |cfff5a623/fv|r): "
            .. "|cfff5a623add <Name>|r, |cfff5a623remove <Name>|r, |cfff5a623on|off|toggle|r, |cfff5a623test|r, |cfff5a623pill|r, |cfff5a623status|r, |cfff5a623guide|r, |cfff5a623theme|r.")
    end
end

-- Both Slash Command Families: /nemesis (/fn) AND /vengeance (/vengance, /fv)
SLASH_FOREVERNEMESIS1 = "/nemesis"
SLASH_FOREVERNEMESIS2 = "/fn"
SLASH_FOREVERNEMESIS3 = "/forevernemesis"
SLASH_FOREVERNEMESIS4 = "/vengeance"
SLASH_FOREVERNEMESIS5 = "/vengance"
SLASH_FOREVERNEMESIS6 = "/fv"
SLASH_FOREVERNEMESIS7 = "/forevervengeance"
SLASH_FOREVERNEMESIS8 = "/forevervengance"
SlashCmdList["FOREVERNEMESIS"] = function(msg)
    FN:HandleSlashCommand(msg)
end

-- FU-117 Hygiene: Register ONLY in 3-tier Minimap Hub (NEVER as a Spreadsheet Matrix card!)
if (not FN.IS_WOWENGINE_HOST) and type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RegisterAddon) == "function" then
    _G.IllusoryBiasHub:RegisterAddon("ForeverNemesis", {
        title = "ForeverNemesis (PvP)",
        icon = ICON_PATH,
        order = 50,
        isLoaded = function() return true end,
        onOpen = function() FN:ToggleMainUI() end,
        menuActions = {
            { label = "Nemesis Ledger & Hit List", fn = function() FN:ToggleMainUI() end },
            { label = "Toggle Auto-Scanner ON/OFF", fn = function() FN:ToggleScanner(false) end },
            { label = "Test 3D Nemesis Alert", fn = function() FN:TriggerTestPreview() end },
            { label = "ForeverNemesis Guide", fn = function() FN:ShowGuide(1) end },
        },
        getMinimapDB = function() return FN:GetDB() end,
        showOwnButton = function() FN:ShowStandaloneMinimapButton() end,
        hideOwnButton = function() FN:HideStandaloneMinimapButton() end,
        isSeparateOptOut = function()
            local db = FN:GetDB()
            return type(db) == "table" and db.separateMinimapIcon == true
        end,
        setSeparateOptOut = function(v)
            local db = FN:GetDB()
            if type(db) == "table" then
                db.separateMinimapIcon = v and true or false
                if type(db.settings) == "table" then
                    db.settings.separateMinimapIcon = db.separateMinimapIcon
                end
            end
            if type(_G.IllusoryBiasHub) == "table" and type(_G.IllusoryBiasHub.RefreshMinimapButtons) == "function" then
                _G.IllusoryBiasHub:RefreshMinimapButtons()
            else
                FN:UpdateStandaloneMinimapVisibility()
            end
            FN:RefreshAllUI()
        end,
    })
end
