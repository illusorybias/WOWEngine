#!/usr/bin/env python3
"""
FU-125 Comprehensive Dynamic Multi-Spawn Rare Vendor Pinning & Live Active Waypoint Snap Suite
Verifies Mount Hyjal Rare Vendor `Pexmit` (npcID = 266901, mapID = 198):
  1. Pre-sighting fallback defaults cleanly to (46.9, 80.7) ("Dae'gun") with `multiSpawn = true`
     and `locationNote = "Multiple Mount Hyjal spawn points — pin updates dynamically where found"`.
  2. Path A: User pins Pexmit at (46.9, 80.7), rides into Mount Hyjal ("Nordrassil Glade"), and
     `VIGNETTE_MINIMAP_UPDATED` fires with `C_VignetteInfo.GetVignettePosition` at (0.624, 0.348) ->
     `MapPins` entry (`x/y/nx/ny/subzone/dynamicSpawn`), `VendorRecipeAlert`, `Master Profession Matrix`,
     `Vendor Matrix`, `BoE Resale Matrix`, `WT.activePlacedPin`, Blizzard `C_Map` User Waypoint, AND
     `MP.activeWaypoint` ALL dynamically snap to (62.4, 34.8) with ZERO duplicate subzone rows!
  3. Path B: `NAME_PLATE_UNIT_ADDED` / `UPDATE_MOUSEOVER_UNIT` / `PLAYER_TARGET_CHANGED` / `GOSSIP_SHOW` /
     `MERCHANT_SHOW` at (58.2, 41.6) ("Ashen Crater") -> dynamically snaps all pins, matrices & active
     waypoints to (58.2, 41.6) and persists into `WOWEngineDB.vendorRecipeSightings["266901"]`!
  4. Path C: Fresh `/reload` runtime restores (58.2, 41.6) ("Ashen Crater", `dynamicSpawn = true`,
     `defaultX = 46.9, defaultY = 80.7`) from `WOWEngineDB.vendorRecipeSightings`!
  5. Path D: FU-113/FU-115 compatibility — buying/learning all remaining matching recipes at the dynamic
     spawn point cleanly auto-clears `WT.activePlacedPin`, `MP.activeWaypoint` & `C_Map` User Waypoint!
"""
from __future__ import annotations

import sys
from pathlib import Path
from lupa import LuaRuntime

REPO_ROOT = Path(r"c:\Users\gerdt\Github\WOWEngine")
sys.path.insert(0, str(REPO_ROOT / "agent"))
import lua_validator  # noqa: E402

PASS_COUNT = 0


def check(cond: bool, msg: str) -> None:
    global PASS_COUNT
    if not cond:
        raise AssertionError(f"ASSERTION FAILED: {msg}")
    PASS_COUNT += 1


errs = lua_validator.validate_repo(REPO_ROOT)
check(len(errs) == 0, f"lua_validator failed on WOWEngine: {errs}")
print("[FU-125] Static lua_validator.py 0 errors")

BASE_HARNESS = r"""
_G = _G or {}
unpack = unpack or table.unpack
loadstring = loadstring or load

WOWEngineDB = WOWEngineDB or {}
WOWEngineModules = {}
UISpecialFrames = {}
StaticPopupDialogs = {}
SlashCmdList = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
CANCEL, OKAY, YES, NO, CLOSE = "Cancel", "Okay", "Yes", "No", "Close"
ATTACHMENTS_MAX_SEND = 12
UNKNOWNOBJECT = "Unknown"
BackdropTemplateMixin = {}
MapCanvasDataProviderMixin = {}

Enum = {
    ItemClass = {
        Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4,
        Tradegoods = 7, Recipe = 9, Quiver = 11, Questitem = 12, Miscellaneous = 15,
    },
    PlayerInteractionType = { Banker = 8, GuildBanker = 10 },
    TooltipDataType = { Item = 0, Unit = 2, Object = 5 },
    BagIndex = { Bank = -1, ReagentBag = 5 },
}

ALL_FRAMES = {}
CHAT_LOG = {}

STATE = {
    nowMono = 1000.0,
    nowWall = 1766400000,
    inCombat = false,
    faction = "Horde",
    playerName = "Illusorybias",
    realmName = "WoW Forever",
    zone = "Mount Hyjal",
    subZone = "Dae'gun",
    mapID = 198,
    px = 0.469,
    py = 0.807,
    units = {},
    vignettes = {},
    userWaypoint = nil,
    superTracked = false,
    merchantItems = {},
    learnedSpells = {},
}

function issecretvalue(v) return type(v) == "table" and v.__secret == true end
function time() return STATE.nowWall end
function GetTime() return STATE.nowMono end
function date(fmt)
    if fmt == "*t" then return { year = 2026, month = 12, day = 22, hour = 12, min = 0, sec = 0 } end
    return "2026-12-22"
end
function debugprofilestop() return STATE.nowMono * 1000 end
function GetBuildInfo() return "1.60.1", "71139", "Dec 22 2026", 16001 end
function GetRealmName() return STATE.realmName end
function GetNormalizedRealmName() return "WoWForever" end
function GetGuildInfo() return "IllusoryBias Guild", "Officer", 1 end
function IsInGuild() return true end
function IsGuildLeader() return false end

local function GetUnit(u)
    if u == "player" or u == nil then
        return {
            exists = true, isPlayer = true, name = STATE.playerName,
            guid = "Player-16001-00000001", faction = STATE.faction,
            classLoc = "Mage", classFile = "MAGE", level = 60, dead = false, enemy = false,
        }
    end
    return STATE.units[u]
end

function UnitExists(u) local d = GetUnit(u); return d ~= nil and d.exists ~= false end
function UnitIsPlayer(u) local d = GetUnit(u); return d ~= nil and d.isPlayer == true end
function UnitIsUnit(a, b)
    local da, db = GetUnit(a), GetUnit(b)
    return da ~= nil and db ~= nil and da.guid ~= nil and da.guid == db.guid
end
function UnitName(u) local d = GetUnit(u); if not d then return nil end; return d.name, d.realm end
function UnitFullName(u) return UnitName(u) end
function UnitGUID(u) local d = GetUnit(u); return d and d.guid or nil end
function UnitFactionGroup(u)
    local d = GetUnit(u)
    local f = (d and d.faction) or STATE.faction
    return f, f
end
function UnitClass(u)
    local d = GetUnit(u)
    return (d and d.classLoc) or "Mage", (d and d.classFile) or "MAGE", 8
end
function UnitRace() return "Troll", "Troll" end
function UnitSex() return 2 end
function UnitLevel(u) local d = GetUnit(u); return (d and d.level) or 60 end
function UnitIsEnemy(a, b)
    local db = GetUnit(b)
    return db ~= nil and db.enemy == true
end
function UnitCanAttack(a, b) return UnitIsEnemy(a, b) end
function UnitIsDead(u) local d = GetUnit(u); return d ~= nil and d.dead == true end
function UnitIsDeadOrGhost(u) return UnitIsDead(u) end
function UnitAffectingCombat() return STATE.inCombat == true end
function UnitOnTaxi() return false end
function UnitXP() return 0 end
function UnitXPMax() return 100000 end
function GetXPExhaustion() return 0 end
function GetMoney() return 5000000 end
function GetZoneText() return STATE.zone end
function GetRealZoneText() return STATE.zone end
function GetSubZoneText() return STATE.subZone end
function GetMinimapZoneText() return STATE.subZone end
function IsInInstance() return false, "none" end
function GetInstanceInfo() return STATE.zone, "none", 0, "", 5, 0, false, 1, 0 end
function IsInGroup() return false end
function IsInRaid() return false end
function GetNumGroupMembers() return 0 end
function InCombatLockdown() return STATE.inCombat == true end
function SpellIsTargeting() return false end
function IsResting() return false end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function IsModifiedClick() return false end
function GetCursorPosition() return 500, 500 end
function PlaySound() end
function PlaySoundFile() end
function GetCVarBool() return true end
function GetCVar() return "1" end
function SetCVar() end
function IsSpellKnown(sid) return STATE.learnedSpells[tonumber(sid) or -1] == true end
function IsPlayerSpell(sid) return IsSpellKnown(sid) end

-- Player knows First Aid (300) so Pexmit's Manual: Major Healing Potion (itemID 255729, spellID 1244436) is actionable!
function GetNumSkillLines() return 1 end
function GetSkillLineInfo(i)
    if i == 1 then return "First Aid", false, false, 300, 0, 0, 300 end
    return nil
end
function GetProfessions() return nil, nil, nil, nil, nil end
function GetNumQuestLogEntries() return 0, 0 end
function GetItemInfo(id)
    if tonumber(id) == 255729 then
        return "Manual: Major Healing Potion", "|cffffffff|Hitem:255729::::::::60:::::::|h[Manual: Major Healing Potion]|h|r", 1, 60, 0, "Recipe", "First Aid", 1, "", 133741, 80000, 9, 7, 0
    end
    return nil
end
function GetItemInfoInstant(id)
    if tonumber(id) == 255729 or (type(id) == "string" and string.find(id, "255729", 1, true)) then
        return 255729, "Recipe", "First Aid", "", 133741, 9, 7
    end
    return nil
end
function GetInventoryItemLink() return nil end
function GetInventoryItemID() return nil end
function GetMerchantNumItems() return #(STATE.merchantItems or {}) end
function GetMerchantItemInfo(i)
    local it = STATE.merchantItems and STATE.merchantItems[i]
    if not it then return nil end
    return it.name, it.icon or 133741, it.price or 80000, it.stack or 1, it.numAvail or -1, true, false
end
function GetMerchantItemLink(i)
    local it = STATE.merchantItems and STATE.merchantItems[i]
    return it and it.link or nil
end

C_CVar = { GetCVar = GetCVar, GetCVarBool = GetCVarBool, SetCVar = SetCVar }
C_Container = {
    GetContainerNumSlots = function() return 0 end,
    GetContainerItemInfo = function() return nil end,
    GetContainerItemLink = function() return nil end,
    GetContainerItemID = function() return nil end,
    GetItemCooldown = function() return 0, 0, 1 end,
}
C_Item = {
    GetItemCount = function() return 0 end,
    GetItemInfo = GetItemInfo,
    GetItemInfoInstant = GetItemInfoInstant,
    RequestLoadItemDataByID = function() end,
}
C_Spell = {
    IsSpellDataCached = function() return true end,
}
C_Map = {
    GetBestMapForUnit = function() return STATE.mapID end,
    GetPlayerMapPosition = function()
        return {
            x = STATE.px,
            y = STATE.py,
            GetXY = function(self) return self.x, self.y end,
        }
    end,
    GetMapInfo = function(mID)
        if tonumber(mID) == 198 then return { name = "Mount Hyjal", mapID = 198, mapType = 3 } end
        if tonumber(mID) == 1454 then return { name = "Orgrimmar", mapID = 1454, mapType = 3 } end
        return { name = STATE.zone, mapID = tonumber(mID) or 198, mapType = 3 }
    end,
    CanSetUserWaypointOnMap = function() return true end,
    ClearUserWaypoint = function() STATE.userWaypoint = nil; STATE.superTracked = false end,
    SetUserWaypoint = function(pt) STATE.userWaypoint = pt end,
    HasUserWaypoint = function() return STATE.userWaypoint ~= nil end,
    GetUserWaypoint = function() return STATE.userWaypoint end,
}
UiMapPoint = {
    CreateFromCoordinates = function(mID, nx, ny)
        return {
            uiMapID = tonumber(mID),
            position = {
                x = tonumber(nx),
                y = tonumber(ny),
                GetXY = function(self) return self.x, self.y end,
            },
        }
    end,
}
C_SuperTrack = {
    SetSuperTrackedUserWaypoint = function(v) STATE.superTracked = (v == true) end,
}
C_VignetteInfo = {
    GetVignettes = function()
        local out = {}
        for k in pairs(STATE.vignettes) do table.insert(out, k) end
        return out
    end,
    GetVignetteInfo = function(vGUID)
        return STATE.vignettes[vGUID]
    end,
    GetVignettePosition = function(vGUID, uiMapID)
        local v = STATE.vignettes[vGUID]
        if not v or (v.mapID and tonumber(v.mapID) ~= tonumber(uiMapID)) then return nil end
        return {
            x = v.vx,
            y = v.vy,
            GetXY = function(self) return self.x, self.y end,
        }
    end,
}
C_QuestLog = {
    IsQuestFlaggedCompleted = function() return false end,
    GetNumQuestLogEntries = function() return 0, 0 end,
}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function() return true end,
}
C_Timer = {
    After = function(sec, fn) end,
    NewTicker = function(sec, fn) return { Cancel = function() end } end,
}
C_Traits = {}
C_TooltipInfo = {
    GetBagItem = function() return nil end,
    GetInventoryItem = function() return nil end,
    GetHyperlink = function() return { lines = {} } end,
    GetMerchantItem = function() return { lines = {} } end,
}
TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPostCall = function() end }
Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { ID = name } end,
    RegisterCanvasLayoutSubcategory = function(cat, panel, name) return { ID = name } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function() end,
}
function hooksecurefunc() end

local function NewWidget(frameType, name, parent, template)
    local w = {
        _type = frameType, _name = name, _parent = parent, _shown = true,
        _width = 100, _height = 24, _alpha = 1.0, _strata = "MEDIUM", _level = 10,
        _points = {}, _scripts = {}, _events = {}, _attrs = {}, _children = {}, _regions = {},
        _text = "", _enabled = true, _checked = false,
    }
    if parent and type(parent._children) == "table" then table.insert(parent._children, w) end
    function w:IsForbidden() return false end
    function w:GetName() return self._name end
    function w:GetObjectType() return self._type end
    function w:GetParent() return self._parent end
    function w:SetParent(p) self._parent = p end
    function w:GetChildren() return unpack(self._children) end
    function w:GetRegions() return unpack(self._regions) end
    function w:IsShown() return self._shown == true end
    function w:IsVisible() return self._shown == true end
    function w:Show() self._shown = true; if self._scripts["OnShow"] then self._scripts["OnShow"](self) end end
    function w:Hide() self._shown = false; if self._scripts["OnHide"] then self._scripts["OnHide"](self) end end
    function w:SetShown(v) if v then self:Show() else self:Hide() end end
    function w:SetSize(a, b) self._width = tonumber(a) or self._width; self._height = tonumber(b) or self._height end
    function w:SetWidth(a) self._width = tonumber(a) or self._width end
    function w:SetHeight(b) self._height = tonumber(b) or self._height end
    function w:GetWidth() return self._width end
    function w:GetHeight() return self._height end
    function w:GetSize() return self._width, self._height end
    function w:SetAlpha(a) self._alpha = tonumber(a) or 1 end
    function w:GetAlpha() return self._alpha end
    function w:SetScale() end
    function w:GetScale() return 1.0 end
    function w:GetEffectiveScale() return 1.0 end
    function w:SetFrameStrata(s) self._strata = s end
    function w:GetFrameStrata() return self._strata end
    function w:SetFrameLevel(l) self._level = tonumber(l) or self._level end
    function w:GetFrameLevel() return self._level end
    function w:SetToplevel() end
    function w:Raise() end
    function w:Lower() end
    function w:SetClampedToScreen() end
    function w:SetMovable() end
    function w:EnableMouse() end
    function w:EnableMouseWheel() end
    function w:RegisterForDrag() end
    function w:RegisterForClicks() end
    function w:StartMoving() end
    function w:StopMovingOrSizing() end
    function w:SetClipsChildren() end
    function w:SetHitRectInsets() end
    function w:SetScrollChild(c) self._scrollChild = c end
    function w:GetScrollChild() return self._scrollChild end
    function w:SetVerticalScroll() end
    function w:GetVerticalScroll() return 0 end
    function w:UpdateScrollChildRect() end
    function w:SetBackdrop(b) self._backdrop = b end
    function w:SetBackdropColor() end
    function w:SetBackdropBorderColor() end
    function w:SetAttribute(k, v) self._attrs[k] = v end
    function w:GetAttribute(k) return self._attrs[k] end
    function w:SetID(id) self._id = id end
    function w:GetID() return self._id or 0 end
    function w:ClearAllPoints() self._points = {} end
    function w:SetPoint(point, relTo, relPoint, x, y)
        table.insert(self._points, { point = point, relTo = relTo, relPoint = relPoint, x = x, y = y })
    end
    function w:SetAllPoints() end
    function w:GetNumPoints() return #self._points end
    function w:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end
    function w:GetCenter() return 800, 450 end
    function w:GetLeft() return 620 end
    function w:GetRight() return 980 end
    function w:GetTop() return 600 end
    function w:GetBottom() return 300 end
    function w:SetScript(ev, fn) self._scripts[ev] = fn end
    function w:GetScript(ev) return self._scripts[ev] end
    function w:HookScript(ev, fn)
        local prev = self._scripts[ev]
        if prev then self._scripts[ev] = function(...) prev(...); fn(...) end else self._scripts[ev] = fn end
    end
    function w:RegisterEvent(ev) self._events[ev] = true end
    function w:RegisterUnitEvent(ev) self._events[ev] = true end
    function w:UnregisterEvent(ev) self._events[ev] = nil end
    function w:UnregisterAllEvents() self._events = {} end
    function w:SetText(t) self._text = tostring(t or ""); if self._fs then self._fs._text = self._text end end
    function w:SetFormattedText(fmt, ...) self:SetText(string.format(fmt, ...)) end
    function w:GetText() return self._text or "" end
    function w:GetStringWidth() return #(self._text or "") * 6.5 end
    function w:GetStringHeight() return 14 end
    function w:SetTextColor() end
    function w:SetFont() end
    function w:GetFont() return STANDARD_TEXT_FONT, 12, "" end
    function w:SetFontObject() end
    function w:SetJustifyH() end
    function w:SetJustifyV() end
    function w:SetWordWrap() end
    function w:SetNonSpaceWrap() end
    function w:SetMaxLines() end
    function w:SetMaxLetters() end
    function w:SetAutoFocus() end
    function w:SetNumeric() end
    function w:SetMultiLine() end
    function w:HighlightText() end
    function w:SetCursorPosition() end
    function w:SetTextInsets() end
    function w:ClearFocus() end
    function w:HasFocus() return false end
    function w:SetEnabled(v) self._enabled = (v ~= false) end
    function w:Enable() self._enabled = true end
    function w:Disable() self._enabled = false end
    function w:IsEnabled() return self._enabled ~= false end
    function w:SetChecked(v) self._checked = (v == true or v == 1) end
    function w:GetChecked() return self._checked == true end
    function w:Click(btn) if self._scripts["OnClick"] then self._scripts["OnClick"](self, btn or "LeftButton") end end
    function w:SetTexture(t) self._texture = t end
    function w:GetTexture() return self._texture end
    function w:SetColorTexture() end
    function w:SetVertexColor() end
    function w:SetTexCoord() end
    function w:SetBlendMode() end
    function w:SetDesaturated() end
    function w:SetRotation() end
    function w:SetNormalTexture() end
    function w:SetPushedTexture() end
    function w:SetHighlightTexture() end
    function w:SetDisabledTexture() end
    function w:SetNormalFontObject() end
    function w:SetHighlightFontObject() end
    function w:SetDisabledFontObject() end

    if frameType == "PlayerModel" then
        function w:ClearModel() end
        function w:SetUnit() return true end
        function w:SetCreature() return true end
        function w:SetDisplayInfo() return true end
        function w:SetPortraitZoom() end
        function w:SetFacing() end
        function w:SetCamDistanceScale() end
        function w:SetPosition() end
    end
    if frameType == "GameTooltip" then
        w._lines = {}
        function w:SetOwner() self._lines = {} end
        function w:GetOwner() return nil end
        function w:ClearLines() self._lines = {} end
        function w:AddLine(txt) table.insert(self._lines, tostring(txt or "")) end
        function w:AddDoubleLine(a, b) table.insert(self._lines, tostring(a or "") .. " | " .. tostring(b or "")) end
        function w:NumLines() return #self._lines end
        function w:SetHyperlink() end
        function w:SetBagItem() end
        function w:SetInventoryItem() end
    end

    function w:CreateTexture(rName)
        local tex = NewWidget("Texture", rName, self)
        table.insert(self._regions, tex)
        if rName then _G[rName] = tex end
        return tex
    end
    function w:CreateFontString(rName)
        local fs = NewWidget("FontString", rName, self)
        table.insert(self._regions, fs)
        if rName then _G[rName] = fs end
        return fs
    end
    function w:GetFontString()
        if not self._fs then self._fs = self:CreateFontString(nil) end
        return self._fs
    end

    for k, fn in pairs(w) do
        if type(k) == "string" and string.sub(k, 1, 1) ~= "_" and type(fn) == "function" then
            local origFn = fn
            w[k] = function(selfArg, ...)
                assert(rawequal(selfArg, w),
                    string.format("Dot '.' used instead of colon ':' on C++ widget method %s:%s(...)!", tostring(w._name or w._type), k))
                return origFn(selfArg, ...)
            end
        end
    end

    if name then _G[name] = w end
    table.insert(ALL_FRAMES, w)
    return w
end

UIParent = NewWidget("Frame", "UIParent", nil); UIParent:SetSize(1600, 900)
WorldFrame = NewWidget("Frame", "WorldFrame", nil)
Minimap = NewWidget("Frame", "Minimap", UIParent); Minimap:SetSize(140, 140)
WorldMapFrame = NewWidget("Frame", "WorldMapFrame", UIParent); WorldMapFrame:SetSize(1000, 700); WorldMapFrame:Hide()
WorldMapFrame._canvas = NewWidget("Frame", "WorldMapCanvas", WorldMapFrame); WorldMapFrame._canvas:SetSize(1000, 667)
function WorldMapFrame:GetCanvas() return self._canvas end
function WorldMapFrame:GetMapID() return STATE.mapID end
function WorldMapFrame:SetMapID(m) STATE.mapID = m end
function WorldMapFrame:GetCanvasScale() return 1.0 end
GameTooltip = NewWidget("GameTooltip", "GameTooltip", UIParent)
ItemRefTooltip = NewWidget("GameTooltip", "ItemRefTooltip", UIParent)
MailFrame = NewWidget("Frame", "MailFrame", UIParent); MailFrame:Hide()
BankFrame = NewWidget("Frame", "BankFrame", UIParent); BankFrame:Hide()
MerchantFrame = NewWidget("Frame", "MerchantFrame", UIParent); MerchantFrame:Hide()
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(CHAT_LOG, msg) end }

function CreateFrame(frameType, name, parent, template)
    return NewWidget(frameType, name, parent or UIParent, template)
end
function RegisterStateDriver() end
function UnregisterStateDriver() end

function FireEvent(ev, ...)
    for _, f in ipairs(ALL_FRAMES) do
        if f._events and f._events[ev] and type(f._scripts["OnEvent"]) == "function" then
            f._scripts["OnEvent"](f, ev, ...)
        end
    end
end
"""


def parse_toc_lua_files(toc_path: Path) -> list[Path]:
    out = []
    for raw in toc_path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or not line.lower().endswith(".lua"):
            continue
        out.append(toc_path.parent / line)
    return out


def boot_wowengine_runtime(saved_sightings_lua: str = "") -> LuaRuntime:
    rt = LuaRuntime(unpack_returned_tuples=True)
    rt.execute(BASE_HARNESS)
    if saved_sightings_lua:
        rt.execute(saved_sightings_lua)
    load_fn = rt.eval("load or loadstring")
    we_ns = rt.table()
    for lf in parse_toc_lua_files(REPO_ROOT / "WOWEngine.toc"):
        load_fn(lf.read_text(encoding="utf-8"), f"@{lf.name}")("WOWEngine", we_ns)
    rt.execute('FireEvent("ADDON_LOADED", "WOWEngine"); FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD")')
    rt.execute("WOWEngine.MapPins:Init(); WOWEngine.MapPins:RebuildAndRefreshAll()")
    return rt


lua = boot_wowengine_runtime()

# ============================================================================
# 1. Pre-Sighting Default Verification for Pexmit (266901) in Mount Hyjal (198)
# ============================================================================
pex_cat = lua.eval("WOWEngine.VendorRecipeAlert.VENDOR_RECIPES[266901]")
check(pex_cat is not None and pex_cat.name == "Pexmit", "Pexmit (266901) must exist in VRA.VENDOR_RECIPES")
check(bool(pex_cat.multiSpawn) is True, "Pexmit must be marked multiSpawn = true")
check("Multiple Mount Hyjal spawn points" in str(pex_cat.locationNote or ""),
      f"Pexmit must carry multi-spawn locationNote, got: {pex_cat.locationNote}")
check(abs(float(pex_cat.x) - 46.9) < 0.05 and abs(float(pex_cat.y) - 80.7) < 0.05 and pex_cat.subzone == "Dae'gun",
      "Pre-sighting catalog fallback must remain (46.9, 80.7) Dae'gun")

ex, ey, esub, emap, edyn, _ = lua.eval("WOWEngine.VendorRecipeAlert:GetEffectiveVendorCoords(266901)")
check(abs(float(ex) - 46.9) < 0.05 and abs(float(ey) - 80.7) < 0.05 and esub == "Dae'gun" and bool(edyn) is False,
      f"Pre-sighting GetEffectiveVendorCoords must return (46.9, 80.7, 'Dae\\'gun', dyn=False), got {(ex, ey, esub, emap, edyn)}")

mp_pex = lua.eval("WOWEngine.MapPins.entriesByNpcID[266901]")
check(mp_pex is not None and abs(float(mp_pex.x) - 46.9) < 0.05 and abs(float(mp_pex.y) - 80.7) < 0.05,
      "Pre-sighting MapPins entry for Pexmit must start at (46.9, 80.7)")
print("[PASS 1] Pre-sighting Pexmit (266901) fallback at (46.9, 80.7) Dae'gun with multiSpawn metadata verified")

# ============================================================================
# 2. User Pins Pexmit From Matrix (46.9, 80.7) -> Rides to Nordrassil Glade ->
#    Path A: Minimap Rare Vignette (`VIGNETTE_MINIMAP_UPDATED`) at (62.4, 34.8)!
# ============================================================================
lua.execute(r"""
-- Pin Pexmit from ProfessionMatrices / WaveTracker at initial pre-sighting (46.9, 80.7)
local byProf = WOWEngine.ProfessionMatrices:BuildMasterCatalogByProfession("ALL")
local pexRec, pexBookRec, questRec = nil, nil, nil
for _, r in ipairs(byProf["First Aid"].recipes) do
    if tonumber(r.itemID) == 255729 then
        if r.sourceType == "vendor" then pexRec = r
        elseif r.sourceType == "book" then pexBookRec = r
        elseif r.sourceType == "quest" then questRec = r
        end
    end
end
assert(pexRec ~= nil, "Manual: Major Healing Potion (255729) vendor row must be in Master First Aid catalog")
assert(tonumber(pexRec.npcID) == 266901, "Master Matrix vendor recipe must carry npcID = 266901")
assert(pexBookRec ~= nil and tonumber(pexBookRec.npcID) == 266901, "Master Matrix book row for Pexmit must also carry npcID = 266901")
assert(questRec ~= nil and questRec.npc == "Ortak Lomgok", "Horde quest 96622 row must coexist cleanly on Horde")

WOWEngine.WaveTracker:LocateAndPinTarget({
    npc = pexRec.npc,
    npcID = pexRec.npcID,
    entryKey = pexRec.entryKey,
    zone = pexRec.zone,
    subzone = pexRec.subzone,
    x = pexRec.x,
    y = pexRec.y,
    mapID = pexRec.mapID,
    sourceType = "Vendor",
    recipeName = pexRec.name,
    itemID = pexRec.itemID,
})
""")

check(abs(float(lua.eval("WOWEngine.MapPins.activeWaypoint.x")) - 46.9) < 0.05
      and abs(float(lua.eval("WOWEngine.MapPins.activeWaypoint.y")) - 80.7) < 0.05,
      "Initial pinned waypoint must start at default (46.9, 80.7)")

# Ride into Nordrassil Glade; Pexmit's Rare Star Vignette pops on minimap at (0.624, 0.348)!
lua.execute(r"""
STATE.subZone = "Nordrassil Glade"
STATE.px = 0.601
STATE.py = 0.362
STATE.vignettes["Vignette-0-16001-198-777"] = {
    vignetteGUID = "Vignette-0-16001-198-777",
    objectGUID = "Creature-0-16001-1-99-266901-0000ABCD",
    name = "Pexmit",
    mapID = 198,
    vx = 0.624,
    vy = 0.348,
}
FireEvent("VIGNETTE_MINIMAP_UPDATED", "Vignette-0-16001-198-777", true)
""")

# Verify MapPins entry, MP.activeWaypoint, WT.activePlacedPin, C_Map.GetUserWaypoint, Vendor Matrix, Master Matrix & BoE Resale Matrix!
mp_pex_a = lua.eval("WOWEngine.MapPins.entriesByNpcID[266901]")
check(abs(float(mp_pex_a.x) - 62.4) < 0.05 and abs(float(mp_pex_a.y) - 34.8) < 0.05,
      f"Path A: MapPins entry must snap to vignette (62.4, 34.8), got ({mp_pex_a.x}, {mp_pex_a.y})")
check(abs(float(mp_pex_a.nx) - 0.624) < 0.001 and abs(float(mp_pex_a.ny) - 0.348) < 0.001,
      f"Path A: MapPins normalized nx/ny must also update to (0.624, 0.348), got ({mp_pex_a.nx}, {mp_pex_a.ny})")
check(mp_pex_a.subzone == "Nordrassil Glade" and bool(mp_pex_a.dynamicSpawn) is True,
      f"Path A: MapPins subzone/dynamicSpawn mismatch: {mp_pex_a.subzone} / {mp_pex_a.dynamicSpawn}")

wp_a = lua.eval("WOWEngine.MapPins.activeWaypoint")
wt_pin_a = lua.eval("WOWEngine.WaveTracker.activePlacedPin")
uwp_x = float(lua.eval("STATE.userWaypoint.position.x"))
uwp_y = float(lua.eval("STATE.userWaypoint.position.y"))
check(abs(float(wp_a.x) - 62.4) < 0.05 and abs(float(wp_a.y) - 34.8) < 0.05 and bool(wp_a.dynamicSnapped) is True,
      f"Path A: MP.activeWaypoint MUST dynamically snap to (62.4, 34.8), got ({wp_a.x}, {wp_a.y})")
check(abs(float(wt_pin_a.x) - 62.4) < 0.05 and abs(float(wt_pin_a.y) - 34.8) < 0.05,
      f"Path A: WT.activePlacedPin MUST dynamically snap to (62.4, 34.8), got ({wt_pin_a.x}, {wt_pin_a.y})")
check(abs(uwp_x - 0.624) < 0.001 and abs(uwp_y - 0.348) < 0.001,
      f"Path A: Blizzard C_Map.SetUserWaypoint MUST snap to (0.624, 0.348), got ({uwp_x}, {uwp_y})")

# Verify Master Matrix, Vendor Matrix (0 duplicate Pexmit buckets!) & BoE Resale Matrix all show (62.4, 34.8) Nordrassil Glade!
pex_zone_buckets = int(lua.eval(r"""
(function()
    local zones = WOWEngine.VendorRecipeAlert:BuildZoneRecipeData(false)
    local cnt = 0
    for _, z in ipairs(zones) do
        if z.vendors and z.vendors["Pexmit"] then
            cnt = cnt + 1
            assert(math.abs(z.vendors["Pexmit"].x - 62.4) < 0.05 and math.abs(z.vendors["Pexmit"].y - 34.8) < 0.05,
                "Vendor Matrix Pexmit coords did not update to 62.4, 34.8!")
        end
    end
    return cnt
end)()
"""))
check(pex_zone_buckets == 1, f"Vendor Matrix must have strictly 1 Pexmit bucket (0 duplicate old-subzone rows!), got {pex_zone_buckets}")

master_coords = lua.eval(r"""
(function()
    local byProf = WOWEngine.ProfessionMatrices:BuildMasterCatalogByProfession("ALL")
    local vRow, bRow, qRow = nil, nil, nil
    for _, r in ipairs(byProf["First Aid"].recipes) do
        if tonumber(r.itemID) == 255729 then
            if r.sourceType == "vendor" then vRow = r
            elseif r.sourceType == "book" then bRow = r
            elseif r.sourceType == "quest" then qRow = r
            end
        end
    end
    assert(bRow ~= nil and math.abs(bRow.x - 62.4) < 0.05 and math.abs(bRow.y - 34.8) < 0.05 and bRow.subzone == "Nordrassil Glade",
        "Book row for Pexmit did not update dynamically to (62.4, 34.8) Nordrassil Glade!")
    assert(qRow ~= nil and math.abs(qRow.x - 12.9) < 0.05 and math.abs(qRow.y - 52.9) < 0.05,
        "Horde quest row (Ortak Lomgok) must stay at fixed quest giver coords (12.9, 52.9)!")
    return vRow and { x = vRow.x, y = vRow.y, subzone = vRow.subzone, note = vRow.note } or nil
end)()
""")
check(master_coords is not None and abs(float(master_coords.x) - 62.4) < 0.05 and abs(float(master_coords.y) - 34.8) < 0.05
      and master_coords.subzone == "Nordrassil Glade" and "[Found Live]" in str(master_coords.note or ""),
      f"Path A: Master Profession Matrix must reflect (62.4, 34.8) Nordrassil Glade [Found Live], got {dict(master_coords)}")

boe_coords = lua.eval(r"""
(function()
    local list = WOWEngine.ProfessionMatrices:BuildBoEResaleCatalog("ALL")
    for _, r in ipairs(list) do
        if tonumber(r.itemID) == 255729 then
            return { x = r.x, y = r.y, subzone = r.subzone, note = r.note }
        end
    end
    return nil
end)()
""")
check(boe_coords is not None and abs(float(boe_coords.x) - 62.4) < 0.05 and abs(float(boe_coords.y) - 34.8) < 0.05
      and "[Found Live]" in str(boe_coords.note or ""),
      f"Path A: BoE Resale Matrix must reflect (62.4, 34.8) [Found Live], got {boe_coords and dict(boe_coords)}")
print("[PASS 2] Path A: Rare Vignette (VIGNETTE_MINIMAP_UPDATED) snapped MapPins, 3 Matrices & Active Waypoints to (62.4, 34.8)!")

# ============================================================================
# 3. Path B: Later Respawn Spotted via NAME_PLATE_UNIT_ADDED / MOUSEOVER /
#    TARGET / MERCHANT_SHOW at (58.2, 41.6) in "Ashen Crater"!
# ============================================================================
lua.execute(r"""
STATE.nowWall = STATE.nowWall + 7200
STATE.subZone = "Ashen Crater"
STATE.px = 0.582
STATE.py = 0.416
STATE.units.nameplate1 = {
    exists = true, isPlayer = false, name = "Pexmit",
    guid = "Creature-0-16001-1-99-266901-0000FFEE",
    faction = "Neutral", level = 60, enemy = false, dead = false,
}
FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")

STATE.units.mouseover = STATE.units.nameplate1
FireEvent("UPDATE_MOUSEOVER_UNIT")

STATE.units.target = STATE.units.nameplate1
FireEvent("PLAYER_TARGET_CHANGED")

-- Open MerchantFrame at (58.2, 41.6) selling Manual: Major Healing Potion (255729)
STATE.units.npc = STATE.units.nameplate1
STATE.merchantItems = {
    {
        name = "Manual: Major Healing Potion",
        link = "|cffffffff|Hitem:255729::::::::60:::::::|h[Manual: Major Healing Potion]|h|r",
        price = 80000,
        stack = 1,
        numAvail = -1,
    },
}
MerchantFrame:Show()
FireEvent("MERCHANT_SHOW")
""")

mp_pex_b = lua.eval("WOWEngine.MapPins.entriesByNpcID[266901]")
wp_b = lua.eval("WOWEngine.MapPins.activeWaypoint")
saved_pex = lua.eval('WOWEngineDB.vendorRecipeSightings["266901"]')
check(abs(float(mp_pex_b.x) - 58.2) < 0.05 and abs(float(mp_pex_b.y) - 41.6) < 0.05 and mp_pex_b.subzone == "Ashen Crater",
      f"Path B: MapPins entry must snap to (58.2, 41.6) Ashen Crater, got ({mp_pex_b.x}, {mp_pex_b.y}, {mp_pex_b.subzone})")
check(abs(float(wp_b.x) - 58.2) < 0.05 and abs(float(wp_b.y) - 41.6) < 0.05,
      f"Path B: MP.activeWaypoint must snap to (58.2, 41.6), got ({wp_b.x}, {wp_b.y})")
check(saved_pex is not None and abs(float(saved_pex.x) - 58.2) < 0.05 and abs(float(saved_pex.y) - 41.6) < 0.05
      and saved_pex.subzone == "Ashen Crater" and bool(saved_pex.dynamicSpawn) is True,
      "Path B: WOWEngineDB.vendorRecipeSightings['266901'] must persist (58.2, 41.6) Ashen Crater!")
print("[PASS 3] Path B: Nameplate/Mouseover/Target/Merchant sightings snapped all pins & waypoints to (58.2, 41.6) Ashen Crater!")

# ============================================================================
# 4. Path C: Persistence Across `/reload` + Path D: FU-115 Auto-Clear Pin When 0 Recipes Remain!
# ============================================================================
lua_reload = boot_wowengine_runtime(r"""
WOWEngineDB = {
    vendorCatalogRev = WOWEngine and WOWEngine.VendorRecipeAlert and WOWEngine.VendorRecipeAlert.CATALOG_REVISION or nil,
    vendorRecipeSightings = {
        ["266901"] = {
            npcID = 266901,
            name = "Pexmit",
            zone = "Mount Hyjal",
            subzone = "Ashen Crater",
            faction = "Neutral",
            mapID = 198,
            x = 58.2,
            y = 41.6,
            dynamicSpawn = true,
            source = "merchant",
            lastSeen = 1766407200,
            recipes = {
                ["manual: major healing potion"] = {
                    name = "Manual: Major Healing Potion",
                    itemID = 255729,
                    spellID = 1244436,
                    prof = "First Aid",
                    reqSkill = 275,
                    bop = false,
                    currency = "8g",
                },
            },
        },
    },
}
""")

mp_reload = lua_reload.eval("WOWEngine.MapPins.entriesByNpcID[266901]")
check(mp_reload is not None and abs(float(mp_reload.x) - 58.2) < 0.05 and abs(float(mp_reload.y) - 41.6) < 0.05,
      f"Path C (/reload): MapPins entry must restore dynamic (58.2, 41.6), got ({mp_reload and mp_reload.x}, {mp_reload and mp_reload.y})")
check(mp_reload.subzone == "Ashen Crater" and bool(mp_reload.dynamicSpawn) is True,
      f"Path C (/reload): MapPins must restore subzone='Ashen Crater' & dynamicSpawn=true, got {mp_reload.subzone}/{mp_reload.dynamicSpawn}")
check(abs(float(mp_reload.defaultX) - 46.9) < 0.05 and abs(float(mp_reload.defaultY) - 80.7) < 0.05,
      "Path C (/reload): MapPins must retain defaultX=46.9, defaultY=80.7 fallback reference")

# Path D: Pin Pexmit at dynamic (58.2, 41.6), then learn spellID 1244436 (Major Healing Potion) -> pin auto-clears (FU-115)!
lua_reload.execute(r"""
WOWEngine.WaveTracker:PlaceMapPin(198, 58.2, 41.6, "Mount Hyjal", "Pexmit (Unlearned Recipes)", nil, {
    kind = "vendor",
    npcID = 266901,
    npcName = "Pexmit",
    entryKey = "vendor:266901",
})
assert(WOWEngine.MapPins.activeWaypoint ~= nil and STATE.userWaypoint ~= nil, "Pin must be active before learning last recipe")
STATE.learnedSpells[1244436] = true
FireEvent("NEW_RECIPE_LEARNED", 1244436)
WOWEngine.VendorRecipeAlert:CheckAndClearCompletedVendorPin()
""")
check(lua_reload.eval("WOWEngine.MapPins.activeWaypoint") is None
      and lua_reload.eval("WOWEngine.WaveTracker.activePlacedPin") is None
      and lua_reload.eval("STATE.userWaypoint") is None,
      "Path D (FU-115): Learning last needed recipe on dynamically-pinned Pexmit MUST auto-clear all 3 pin layers!")
print("[PASS 4] Path C (/reload persistence) & Path D (FU-115 0-remaining-recipes pin auto-clear) verified!")

# ============================================================================
# 5. Path E: Horde + Alliance Parity & GOSSIP_SHOW / PLAYER_SOFT_INTERACT_CHANGED / UNIT_NAME_UPDATE!
# ============================================================================
lua_ally = boot_wowengine_runtime('STATE.faction = "Alliance"; STATE.px = 0.394; STATE.py = 0.672; STATE.subZone = "Shrine of Aviana"')
lua_ally.execute(r"""
-- Verify Alliance sees Neutral Pexmit (266901) in Vendor, Book, Master & BoE Matrices, and excludes Horde quest 96622
local byProf = WOWEngine.ProfessionMatrices:BuildMasterCatalogByProfession("ALL")
local vRow, bRow, qRow = nil, nil, nil
for _, r in ipairs(byProf["First Aid"].recipes) do
    if tonumber(r.itemID) == 255729 then
        if r.sourceType == "vendor" then vRow = r
        elseif r.sourceType == "book" then bRow = r
        elseif r.sourceType == "quest" then qRow = r
        end
    end
end
assert(vRow ~= nil and tonumber(vRow.npcID) == 266901, "Alliance must see Pexmit vendor row")
assert(bRow ~= nil and tonumber(bRow.npcID) == 266901, "Alliance must see Pexmit book row")
assert(qRow == nil, "Alliance must NOT see Horde-only quest 96622 (Ortak Lomgok)")

-- Pin Pexmit from Book Matrix row at pre-sighting (46.9, 80.7), then spot him via PLAYER_SOFT_INTERACT_CHANGED + GOSSIP_SHOW at (39.4, 67.2)
WOWEngine.WaveTracker:LocateAndPinTarget({
    npc = bRow.npc,
    npcID = bRow.npcID,
    entryKey = bRow.entryKey,
    zone = bRow.zone,
    subzone = bRow.subzone,
    x = bRow.x,
    y = bRow.y,
    mapID = bRow.mapID,
    sourceType = "Book",
    recipeName = bRow.name,
    itemID = bRow.itemID,
})
assert(math.abs(WOWEngine.MapPins.activeWaypoint.x - 46.9) < 0.05, "Alliance initial waypoint must start at 46.9")

STATE.units.softinteract = {
    exists = true, isPlayer = false, name = "Pexmit",
    guid = "Creature-0-16001-1-88-266901-00001234",
    faction = "Neutral", level = 60, enemy = false, dead = false,
}
FireEvent("PLAYER_SOFT_INTERACT_CHANGED")

STATE.units.npc = STATE.units.softinteract
FireEvent("GOSSIP_SHOW")
""")

mp_ally = lua_ally.eval("WOWEngine.MapPins.entriesByNpcID[266901]")
wp_ally = lua_ally.eval("WOWEngine.MapPins.activeWaypoint")
bk_ally = lua_ally.eval(r"""
(function()
    local books = WOWEngine.ProfessionMatrices:BuildBookRecipeCatalog()
    for _, b in ipairs(books) do
        if tonumber(b.itemID) == 255729 then
            return { x = b.x, y = b.y, subzone = b.subzone, note = b.note }
        end
    end
    return nil
end)()
""")
check(abs(float(mp_ally.x) - 39.4) < 0.05 and abs(float(mp_ally.y) - 67.2) < 0.05 and mp_ally.subzone == "Shrine of Aviana",
      f"Alliance MapPins entry must snap to (39.4, 67.2) Shrine of Aviana, got ({mp_ally.x}, {mp_ally.y}, {mp_ally.subzone})")
check(abs(float(wp_ally.x) - 39.4) < 0.05 and abs(float(wp_ally.y) - 67.2) < 0.05,
      f"Alliance activeWaypoint must snap to (39.4, 67.2), got ({wp_ally.x}, {wp_ally.y})")
check(bk_ally is not None and abs(float(bk_ally.x) - 39.4) < 0.05 and abs(float(bk_ally.y) - 67.2) < 0.05
      and bk_ally.subzone == "Shrine of Aviana" and "[Found Live]" in str(bk_ally.note or ""),
      f"Alliance Book Matrix must snap to (39.4, 67.2) Shrine of Aviana [Found Live], got {bk_ally and dict(bk_ally)}")
print("[PASS 5] Horde + Alliance Parity, Book Matrix Dynamic Sync, PLAYER_SOFT_INTERACT_CHANGED & GOSSIP_SHOW verified!")

print(f"\nALL {PASS_COUNT}/{PASS_COUNT} FU-125 DYNAMIC MULTI-SPAWN PINNING ASSERTIONS PASSED 100% GREEN!")
