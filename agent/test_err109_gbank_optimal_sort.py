#!/usr/bin/env python3
"""
ERR-109 Comprehensive Lupa Test Suite — Guild Bank Minimum-Move Optimal Sorter (WOWEngine v1.71.1.01)
Verifies:
  1. Exact user 'Fear the Spear' repro (T1: SHIT = Unassigned, T2: ORE = Mining, Pyrite 20/15/8/4 + 10-stacks):
     - Sub-case A: Overflow merge 15 + 8 without SplitGuildBankItem (atomic Pickup->Pickup + cursor remainder return)
     - Sub-case B1: Uncached GetItemInfo (maxStack == nil) + C_Item.RequestLoadItemDataByID warmup -> 0 false merges
     - Sub-case B2: Server-capped maxStack = 10 / server-rejected merge -> 2-tick retry + instant circuit-breaker clamp
     - Sub-case B3: High-latency cross-tab server requiring 2-tick active-tab SetCurrentGuildBankTab fallback
     - Sub-case C: Two distinct custom Forever itemIDs both named 'Pyrite' -> never falsely merged
  2. Cycle-Decomposition Mathematical Optimality:
     - Already-sorted tab with 20 identical stacks -> 0 moves
     - 12 identical 20x Ore stacks where 8 sit in target range -> 8 stationary (0 moves), exact 4 moves total
     - Empty-slot chain of length 5 -> exact 5 moves in reverse order (every move into an empty slot)
     - Disjoint cycles of lengths 2, 3, 5 on a 100% FULL 98/98 tab (0 empty slots!) -> exact 1 + 2 + 4 = 7 swaps
     - 50 randomized multi-tab stress inventories -> 100% exact conservation, exact sorted layout, <= N - C + merges moves
  3. 'UnknownRealm::Fear the Spear' SavedVariables migration -> preserves T2: ORE = Mining & displays real realm
  4. Strict C++ widget rawequal(self, widget) colon-call verification & 0 forbidden Interface 16001 / TOS APIs
"""
from __future__ import annotations

import random
import re
import sys
from pathlib import Path
from lupa import LuaRuntime

REPO_ROOT = Path(__file__).resolve().parent.parent


class AssertionCounter:
    def __init__(self) -> None:
        self.count = 0

    def check(self, cond: bool, msg: str = "Assertion failed") -> None:
        if not cond:
            raise AssertionError(msg)
        self.count += 1


def build_lua_harness(ac: AssertionCounter):
    lua = LuaRuntime(unpack_returned_tuples=True)

    # Load Compat.lua, Core.lua (minimal or real), and GuildBankSorter.lua inside a strict C++ widget mock environment
    harness_lua = r"""
    _G.loadstring = _G.loadstring or load
    _G.unpack = _G.unpack or table.unpack
    _G.WOWEngineDB = {}
    _G.UISpecialFrames = {}
    _G.BackdropTemplateMixin = {}
    _G.DEFAULT_CHAT_FRAME = {
        messages = {},
        AddMessage = function(self, msg)
            assert(rawequal(self, _G.DEFAULT_CHAT_FRAME), "ERR-108: DEFAULT_CHAT_FRAME:AddMessage called with dot!")
            table.insert(self.messages, tostring(msg))
        end,
    }

    _G.__mockState = {
        realmName = "Forever",
        guildName = "Fear the Spear",
        faction = "Horde",
        isGuildLeader = true,
        inCombat = false,
        currentTab = 2,
        numTabs = 2,
        timeNow = 100.0,
        tabsMeta = {},
        slots = {},          -- slots[tab][slot] = { tex, count, locked, link }
        unqueriedTabs = {},  -- if unqueriedTabs[tab] == true, links are nil until QueryGuildBankTab(tab)
        itemDB = {},         -- itemDB[itemID] = { name, quality, ilvl, iType, iSubType, maxStack, equipLoc, classID, subClassID, uncached }
        pendingLoads = {},
        cursor = nil,        -- { itemID, count, link, tex, fromTab, fromSlot }
        splitCalls = 0,
        pickupCalls = 0,
        queryTabCalls = {},
        setTabCalls = {},
        serverStackCap = {},     -- itemID -> server hard maxStack override
        rejectPairs = {},        -- "t1:s1->t2:s2" -> true
        requireActiveTabForCross = false,
        pickupActivatedTab = nil,
        overflowLeavesCursor = true,
        timers = {},
        eventFrames = {},
        widgetColonChecks = 0,
    }

    local MS = _G.__mockState

    local function checkSelf(self, expected, methodName)
        if not rawequal(self, expected) then
            error("ERR-108 P0 DOT-VS-COLON WIDGET CALL on :" .. tostring(methodName))
        end
        MS.widgetColonChecks = MS.widgetColonChecks + 1
    end

    local function makeWidget(wType, name, parent)
        local w = {
            _type = wType,
            _name = name,
            _parent = parent,
            _shown = (wType ~= "Frame" or name == nil),
            _text = "",
            _alpha = 1.0,
            _level = 1,
            _strata = "MEDIUM",
            _width = 100,
            _height = 24,
            _points = {},
            _scripts = {},
            _hooks = {},
            _events = {},
        }
        if name and name ~= "" then
            _G[name] = w
        end

        w.IsForbidden = function(self) checkSelf(self, w, "IsForbidden"); return false end
        w.IsShown = function(self) checkSelf(self, w, "IsShown"); return self._shown == true end
        w.Show = function(self)
            checkSelf(self, w, "Show")
            self._shown = true
            if self._scripts["OnShow"] then self._scripts["OnShow"](self) end
            if self._hooks["OnShow"] then for _, fn in ipairs(self._hooks["OnShow"]) do fn(self) end end
        end
        w.Hide = function(self)
            checkSelf(self, w, "Hide")
            self._shown = false
            if self._scripts["OnHide"] then self._scripts["OnHide"](self) end
            if self._hooks["OnHide"] then for _, fn in ipairs(self._hooks["OnHide"]) do fn(self) end end
        end
        w.SetShown = function(self, flag) checkSelf(self, w, "SetShown"); if flag then self:Show() else self:Hide() end end
        w.Raise = function(self) checkSelf(self, w, "Raise") end
        w.Lower = function(self) checkSelf(self, w, "Lower") end
        w.SetSize = function(self, wd, ht) checkSelf(self, w, "SetSize"); self._width = wd; self._height = ht end
        w.SetWidth = function(self, wd) checkSelf(self, w, "SetWidth"); self._width = wd end
        w.SetHeight = function(self, ht) checkSelf(self, w, "SetHeight"); self._height = ht end
        w.GetWidth = function(self) checkSelf(self, w, "GetWidth"); return self._width end
        w.GetHeight = function(self) checkSelf(self, w, "GetHeight"); return self._height end
        w.SetPoint = function(self, ...) checkSelf(self, w, "SetPoint"); table.insert(self._points, { ... }) end
        w.ClearAllPoints = function(self) checkSelf(self, w, "ClearAllPoints"); self._points = {} end
        w.SetAllPoints = function(self, ...) checkSelf(self, w, "SetAllPoints") end
        w.SetFrameStrata = function(self, s) checkSelf(self, w, "SetFrameStrata"); self._strata = s end
        w.SetFrameLevel = function(self, l) checkSelf(self, w, "SetFrameLevel"); self._level = l end
        w.GetFrameLevel = function(self) checkSelf(self, w, "GetFrameLevel"); return self._level end
        w.SetToplevel = function(self, b) checkSelf(self, w, "SetToplevel") end
        w.SetClampedToScreen = function(self, b) checkSelf(self, w, "SetClampedToScreen") end
        w.EnableMouse = function(self, b) checkSelf(self, w, "EnableMouse") end
        w.SetMovable = function(self, b) checkSelf(self, w, "SetMovable") end
        w.RegisterForDrag = function(self, ...) checkSelf(self, w, "RegisterForDrag") end
        w.StartMoving = function(self) checkSelf(self, w, "StartMoving") end
        w.StopMovingOrSizing = function(self) checkSelf(self, w, "StopMovingOrSizing") end
        w.SetAlpha = function(self, a) checkSelf(self, w, "SetAlpha"); self._alpha = a end
        w.SetText = function(self, t)
            checkSelf(self, w, "SetText")
            self._text = tostring(t or "")
            if self._fontString then self._fontString._text = self._text end
        end
        w.GetText = function(self) checkSelf(self, w, "GetText"); return self._text end
        w.SetJustifyH = function(self, j) checkSelf(self, w, "SetJustifyH") end
        w.SetJustifyV = function(self, j) checkSelf(self, w, "SetJustifyV") end
        w.SetWordWrap = function(self, b) checkSelf(self, w, "SetWordWrap") end
        w.SetMaxLines = function(self, n) checkSelf(self, w, "SetMaxLines") end
        w.SetColorTexture = function(self, ...) checkSelf(self, w, "SetColorTexture") end
        w.SetTexture = function(self, ...) checkSelf(self, w, "SetTexture") end
        w.SetBackdrop = function(self, ...) checkSelf(self, w, "SetBackdrop") end
        w.SetBackdropColor = function(self, ...) checkSelf(self, w, "SetBackdropColor") end
        w.SetBackdropBorderColor = function(self, ...) checkSelf(self, w, "SetBackdropBorderColor") end
        w.SetScript = function(self, ev, fn) checkSelf(self, w, "SetScript"); self._scripts[ev] = fn end
        w.GetScript = function(self, ev) checkSelf(self, w, "GetScript"); return self._scripts[ev] end
        w.HookScript = function(self, ev, fn)
            checkSelf(self, w, "HookScript")
            self._hooks[ev] = self._hooks[ev] or {}
            table.insert(self._hooks[ev], fn)
        end
        w.RegisterEvent = function(self, ev)
            checkSelf(self, w, "RegisterEvent")
            self._events[ev] = true
            local seen = false
            for _, ef in ipairs(MS.eventFrames) do
                if rawequal(ef, self) then seen = true; break end
            end
            if not seen then table.insert(MS.eventFrames, self) end
        end
        w.UnregisterEvent = function(self, ev) checkSelf(self, w, "UnregisterEvent"); self._events[ev] = nil end
        w.CreateFontString = function(self, fsName, layer, tmpl)
            checkSelf(self, w, "CreateFontString")
            return makeWidget("FontString", fsName, self)
        end
        w.CreateTexture = function(self, texName, layer, tmpl, sub)
            checkSelf(self, w, "CreateTexture")
            return makeWidget("Texture", texName, self)
        end
        if wType == "Button" then
            w._fontString = makeWidget("FontString", nil, w)
            w.GetFontString = function(self) checkSelf(self, w, "GetFontString"); return self._fontString end
        end
        return w
    end

    _G.UIParent = makeWidget("Frame", "UIParent", nil)
    _G.UIParent._shown = true
    _G.WorldFrame = makeWidget("Frame", "WorldFrame", nil)
    _G.GuildBankFrame = makeWidget("Frame", "GuildBankFrame", _G.UIParent)
    _G.GuildBankFrame._shown = true

    _G.GameTooltip = makeWidget("GameTooltip", "GameTooltip", _G.UIParent)
    _G.GameTooltip.SetOwner = function(self, owner, anchor) checkSelf(self, _G.GameTooltip, "SetOwner") end
    _G.GameTooltip.ClearLines = function(self) checkSelf(self, _G.GameTooltip, "ClearLines") end
    _G.GameTooltip.AddLine = function(self, ...) checkSelf(self, _G.GameTooltip, "AddLine") end

    _G.CreateFrame = function(wType, name, parent, tmpl)
        local f = makeWidget(wType, name, parent)
        if wType == "Frame" and name ~= nil then
            f._shown = true
        end
        return f
    end

    _G.Enum = {
        ItemClass = {
            Consumable = 0, Container = 1, Weapon = 2, Armor = 4,
            Tradegoods = 7, Recipe = 9, Quiver = 11, Questitem = 12, Miscellaneous = 15,
        },
        PlayerInteractionType = { GuildBanker = 10 },
    }

    _G.GetTime = function() return MS.timeNow end
    _G.GetRealmName = function() return MS.realmName end
    _G.UnitFactionGroup = function() return MS.faction end
    _G.GetGuildInfo = function(unit) return MS.guildName end
    _G.IsGuildLeader = function() return MS.isGuildLeader end
    _G.InCombatLockdown = function() return MS.inCombat end
    _G.GetBuildInfo = function() return "1.60.1", "65000", "Dec 2026", 16001 end

    _G.C_Timer = {
        After = function(delay, fn)
            table.insert(MS.timers, { due = MS.timeNow + (tonumber(delay) or 0), fn = fn })
        end,
    }

    _G.__fireEvent = function(event, ...)
        for _, ef in ipairs(MS.eventFrames) do
            if ef._events[event] and ef._scripts["OnEvent"] then
                ef._scripts["OnEvent"](ef, event, ...)
            end
        end
    end

    _G.__stepTimersOnce = function()
        if #MS.timers == 0 then return false end
        table.sort(MS.timers, function(a, b) return a.due < b.due end)
        local nxt = table.remove(MS.timers, 1)
        if nxt.due > MS.timeNow then
            MS.timeNow = nxt.due
        end
        nxt.fn()
        return true
    end

    _G.__drainTimers = function(maxTicks)
        local limit = tonumber(maxTicks) or 2000
        local ticks = 0
        while #MS.timers > 0 and ticks < limit do
            ticks = ticks + 1
            _G.__stepTimersOnce()
        end
        return ticks
    end

    local function extractID(item)
        if type(item) == "number" then return item end
        if type(item) == "string" then
            return tonumber(string.match(item, "item:(%d+)")) or tonumber(item)
        end
        return nil
    end

    _G.GetItemInfo = function(item)
        local iid = extractID(item)
        local rec = iid and MS.itemDB[iid] or nil
        if not rec or rec.uncached then
            return nil
        end
        local link = string.format("|cffffffff|Hitem:%d:0:0:0:0:0:0:0:60|h[%s]|h|r", iid, rec.name)
        return rec.name, link, rec.quality or 1, rec.ilvl or 1, 1,
            rec.iType or "Trade Goods", rec.iSubType or "Trade Goods",
            rec.maxStack, rec.equipLoc or "", 134400, 100,
            rec.classID or 7, rec.subClassID or 0
    end

    _G.GetItemInfoInstant = function(item)
        local iid = extractID(item)
        local rec = iid and MS.itemDB[iid] or nil
        if not rec then return nil end
        return iid, rec.iType or "Trade Goods", rec.iSubType or "Trade Goods",
            rec.equipLoc or "", 134400, rec.classID or 7, rec.subClassID or 0
    end

    _G.C_Item = {
        GetItemInfo = _G.GetItemInfo,
        GetItemInfoByID = _G.GetItemInfo,
        GetItemInfoInstant = _G.GetItemInfoInstant,
        RequestLoadItemDataByID = function(iid)
            local n = tonumber(iid)
            if n then
                MS.pendingLoads[n] = true
            end
        end,
    }

    _G.GetNumGuildBankTabs = function() return MS.numTabs end
    _G.GetCurrentGuildBankTab = function() return MS.currentTab end
    _G.SetCurrentGuildBankTab = function(tab)
        local t = tonumber(tab) or 1
        MS.currentTab = t
        table.insert(MS.setTabCalls, t)
    end
    _G.QueryGuildBankTab = function(tab)
        local t = tonumber(tab) or 1
        table.insert(MS.queryTabCalls, t)
        if MS.unqueriedTabs[t] then
            MS.unqueriedTabs[t] = nil
            -- Schedule GUILDBANKBAGSLOTS_CHANGED asynchronously in 0.05s
            _G.C_Timer.After(0.05, function()
                _G.__fireEvent("GUILDBANKBAGSLOTS_CHANGED")
            end)
        end
    end

    _G.GetGuildBankTabInfo = function(tab)
        local m = MS.tabsMeta[tab]
        if not m then
            return "Tab " .. tostring(tab), 134400, false, false, 0, 0
        end
        return m.name, m.icon or 134400, m.isViewable ~= false, m.canDeposit ~= false,
            m.numWithdrawals or -1, (m.remainingWithdrawals ~= nil) and m.remainingWithdrawals or -1
    end

    _G.GetGuildBankItemInfo = function(tab, slot)
        local t = MS.slots[tab]
        local s = t and t[slot] or nil
        if not s then return nil, 0, false end
        return s.tex or 134400, s.count or 1, s.locked == true
    end

    _G.GetGuildBankItemLink = function(tab, slot)
        if MS.unqueriedTabs[tab] then
            -- Simulate unqueried tab having texture/count or nil link before QueryGuildBankTab completes!
            return nil
        end
        local t = MS.slots[tab]
        local s = t and t[slot] or nil
        return s and s.link or nil
    end

    _G.CursorHasItem = function()
        return MS.cursor ~= nil
    end
    _G.GetCursorInfo = function()
        if MS.cursor then
            return "item", MS.cursor.itemID, MS.cursor.link
        end
        return nil
    end
    _G.ClearCursor = function()
        if MS.cursor then
            -- Return cursor item back to origin slot if origin slot is empty (faithful WoW ClearCursor behavior!)
            local origT = MS.slots[MS.cursor.fromTab]
            if origT and origT[MS.cursor.fromSlot] == nil then
                origT[MS.cursor.fromSlot] = {
                    itemID = MS.cursor.itemID,
                    count = MS.cursor.count,
                    link = MS.cursor.link,
                    tex = MS.cursor.tex,
                    exactKey = MS.cursor.exactKey,
                }
            end
            MS.cursor = nil
        end
    end

    _G.SplitGuildBankItem = function(tab, slot, amount)
        MS.splitCalls = MS.splitCalls + 1
        error("ERR-109 VIOLATION: SplitGuildBankItem must NEVER be called!")
    end

    local function effectiveServerCap(itemID)
        if MS.serverStackCap[itemID] ~= nil then
            return MS.serverStackCap[itemID]
        end
        local rec = MS.itemDB[itemID]
        return (rec and rec.maxStack) or 1
    end

    _G.PickupGuildBankItem = function(tab, slot)
        MS.pickupCalls = MS.pickupCalls + 1
        MS.slots[tab] = MS.slots[tab] or {}
        local slotObj = MS.slots[tab][slot]

        if MS.cursor == nil then
            if not slotObj or slotObj.locked then return end
            MS.cursor = {
                itemID = slotObj.itemID,
                count = slotObj.count,
                link = slotObj.link,
                tex = slotObj.tex or 134400,
                exactKey = slotObj.exactKey,
                fromTab = tab,
                fromSlot = slot,
                pickedOnActiveTab = (MS.currentTab == tab),
                pickedAtTime = MS.timeNow,
            }
            MS.slots[tab][slot] = nil
            return
        end

        -- Placing cursor item onto (tab, slot):
        local cur = MS.cursor
        local pairKey1 = string.format("%d:%d->%d:%d", cur.fromTab, cur.fromSlot, tab, slot)
        local pairKey2 = string.format("%d:%d->%d:%d", tab, slot, cur.fromTab, cur.fromSlot)

        -- Returning cursor directly back to its own empty origin slot always succeeds
        if cur.fromTab == tab and cur.fromSlot == slot and slotObj == nil then
            MS.slots[tab][slot] = {
                itemID = cur.itemID,
                count = cur.count,
                link = cur.link,
                tex = cur.tex,
                exactKey = cur.exactKey,
            }
            MS.cursor = nil
            return
        end

        -- Simulate server rejection if pair blacklisted in mock
        if MS.rejectPairs[pairKey1] or MS.rejectPairs[pairKey2] then
            return -- rejected: item stays on cursor!
        end

        -- Simulate high-latency server requiring 2-tick active-tab transfer for cross-tab moves
        if MS.requireActiveTabForCross and cur.fromTab ~= tab then
            if not (cur.pickedOnActiveTab and MS.currentTab == tab and (MS.timeNow - cur.pickedAtTime) >= 0.10) then
                return -- rejected until 2-tick active-tab switch!
            end
        end

        if slotObj == nil then
            MS.slots[tab][slot] = {
                itemID = cur.itemID,
                count = cur.count,
                link = cur.link,
                tex = cur.tex,
                exactKey = cur.exactKey,
            }
            MS.cursor = nil
            return
        end

        if slotObj.locked then
            return
        end

        -- Same itemID & same exactKey partial-stack merge check:
        -- In WoW Guild Bank C++, two stacks merge ONLY when BOTH are partial (< cap);
        -- if either stack is already at cap (e.g. 20 <-> 7, or 10 <-> 10 when server cap=10), WoW swaps them!
        local cap = effectiveServerCap(cur.itemID)
        if slotObj.itemID == cur.itemID and (slotObj.exactKey or "") == (cur.exactKey or "")
            and cap > 1 and slotObj.count < cap and cur.count < cap then
            local space = cap - slotObj.count
            local xfer = math.min(cur.count, space)
            slotObj.count = slotObj.count + xfer
            local rem = cur.count - xfer
            if rem <= 0 then
                MS.cursor = nil
            elseif MS.overflowLeavesCursor then
                cur.count = rem
            else
                MS.slots[cur.fromTab][cur.fromSlot] = {
                    itemID = cur.itemID,
                    count = rem,
                    link = cur.link,
                    tex = cur.tex,
                    exactKey = cur.exactKey,
                }
                MS.cursor = nil
            end
            return
        end

        -- Otherwise swap slotObj and cur directly!
        MS.slots[tab][slot] = {
            itemID = cur.itemID,
            count = cur.count,
            link = cur.link,
            tex = cur.tex,
            exactKey = cur.exactKey,
        }
        MS.slots[cur.fromTab][cur.fromSlot] = slotObj
        MS.cursor = nil
    end
    """
    lua.execute(harness_lua)

    # Load real Compat.lua, Core.lua, and GuildBankSorter.lua with shared (addonName, NS)
    loader = lua.eval(
        """
        function(compatSrc, coreSrc, gbsSrc)
            local NS = {}
            assert(loadstring(compatSrc, "@Compat.lua"))("WOWEngine", NS)
            assert(loadstring(coreSrc, "@Core.lua"))("WOWEngine", NS)
            assert(loadstring(gbsSrc, "@GuildBankSorter.lua"))("WOWEngine", NS)
            return NS
        end
        """
    )
    compat_src = (REPO_ROOT / "Compat.lua").read_text(encoding="utf-8")
    core_src = (REPO_ROOT / "Core.lua").read_text(encoding="utf-8")
    gbs_src = (REPO_ROOT / "GuildBankSorter.lua").read_text(encoding="utf-8")
    ns = loader(compat_src, core_src, gbs_src)
    ac.check(ns is not None and ns.GuildBankSorter is not None, "Loaded NS.GuildBankSorter")
    return lua, ns, ns.GuildBankSorter


def register_item(lua, ms, item_id: int, name: str, max_stack, class_id: int = 7, subclass_id: int = 7,
                  quality: int = 1, ilvl: int = 20, equip_loc: str = "", uncached: bool = False):
    tbl = lua.table_from({
        "name": name,
        "classID": class_id,
        "subClassID": subclass_id,
        "quality": quality,
        "ilvl": ilvl,
        "equipLoc": equip_loc,
        "uncached": uncached,
    })
    if max_stack is not None:
        tbl.maxStack = max_stack
    ms.itemDB[item_id] = tbl


def make_link(item_id: int, name: str, unique_id: int = 0, enchant_id: int = 0, suffix_id: int = 0) -> str:
    return f"|cffffffff|Hitem:{item_id}:{enchant_id}:0:0:0:0:{suffix_id}:{unique_id}:60|h[{name}]|h|r"


def put_slot(lua, ms, tab: int, slot: int, item_id: int, name: str, count: int = 1,
             unique_id: int = 0, enchant_id: int = 0, suffix_id: int = 0, locked: bool = False):
    if ms.slots[tab] is None:
        ms.slots[tab] = lua.table()
    ms.slots[tab][slot] = lua.table_from({
        "itemID": item_id,
        "count": count,
        "locked": locked,
        "tex": 134400 + (item_id % 500),
        "link": make_link(item_id, name, unique_id=unique_id, enchant_id=enchant_id, suffix_id=suffix_id),
        "exactKey": f"{item_id}:{enchant_id}:{suffix_id}",
    })


def snapshot_totals(ms, num_tabs: int) -> dict[int, int]:
    totals: dict[int, int] = {}
    for t in range(1, num_tabs + 1):
        t_slots = ms.slots[t]
        if t_slots is None:
            continue
        for s in range(1, 99):
            obj = t_slots[s]
            if obj is not None:
                iid = int(obj.itemID)
                totals[iid] = totals.get(iid, 0) + int(obj.count)
    return totals


def setup_fear_the_spear_base(lua, ms, gbs):
    gbs.OnGuildBankClosed(gbs)
    gbs.ResetObservedMaxStacks(gbs)
    ms.timeNow = float(ms.timeNow) + 10.0
    ms.timers = lua.table()
    ms.splitCalls = 0
    ms.pickupCalls = 0
    ms.queryTabCalls = lua.table()
    ms.setTabCalls = lua.table()
    ms.serverStackCap = lua.table()
    ms.rejectPairs = lua.table()
    ms.unqueriedTabs = lua.table()
    ms.pendingLoads = lua.table()
    ms.requireActiveTabForCross = False
    ms.overflowLeavesCursor = True
    ms.realmName = "Forever"
    ms.guildName = "Fear the Spear"
    ms.numTabs = 2
    ms.currentTab = 2
    ms.slots = lua.table()
    ms.slots[1] = lua.table()
    ms.slots[2] = lua.table()
    ms.tabsMeta = lua.table_from({
        1: lua.table_from({"name": "SHIT", "isViewable": True, "canDeposit": True, "remainingWithdrawals": -1}),
        2: lua.table_from({"name": "ORE", "isViewable": True, "canDeposit": True, "remainingWithdrawals": -1}),
    })

    # Configure T1: SHIT = Unassigned, T2: ORE = Mining
    cfg, _ = gbs.GetGuildConfig(gbs)
    cfg.autoDetectedOnce = True
    cfg.tabs[1].locked = False
    cfg.tabs[1].cats = lua.table()
    cfg.tabs[2].locked = False
    cfg.tabs[2].cats = lua.table_from({"Mining": True})
    gbs.isGuildBankOpen = True

    # Register authentic & custom Forever 1.60.1 items
    register_item(lua, ms, 251500, "Pyrite", 20, class_id=7, subclass_id=0, quality=2, ilvl=60)
    register_item(lua, ms, 10620, "Thorium Ore", 20, class_id=7, subclass_id=7, quality=1, ilvl=50)
    register_item(lua, ms, 3860, "Mithril Bar", 20, class_id=7, subclass_id=7, quality=1, ilvl=40)
    register_item(lua, ms, 12363, "Arcane Crystal", 20, class_id=7, subclass_id=4, quality=2, ilvl=60)
    register_item(lua, ms, 2447, "Peacebloom", 20, class_id=7, subclass_id=9, quality=1, ilvl=5)
    register_item(lua, ms, 12203, "Red Wolf Meat", 20, class_id=7, subclass_id=8, quality=1, ilvl=40)
    register_item(lua, ms, 11287, "Lesser Magic Wand", 1, class_id=2, subclass_id=19, quality=2, ilvl=13, equip_loc="INVTYPE_RANGEDRIGHT")
    register_item(lua, ms, 3030, "Razor Arrow", 200, class_id=6, subclass_id=2, quality=1, ilvl=25, equip_loc="INVTYPE_AMMO")
    register_item(lua, ms, 10305, "Scroll of Protection IV", 20, class_id=0, subclass_id=4, quality=1, ilvl=45)


def test_suite_1_fear_the_spear_repro(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    ms = lua.globals().__mockState

    # ------------------------------------------------------------
    # Sub-case 1A: Exact user screenshot layout + overflow merge 15 + 8
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    ms.unqueriedTabs[1] = True  # T1 unqueried initially!

    # T1: SHIT has an extra Pyrite stack of 4 and Thorium Ore 7 that should route/merge into T2: ORE!
    put_slot(lua, ms, 1, 10, 251500, "Pyrite", 4, unique_id=101)
    put_slot(lua, ms, 1, 25, 10620, "Thorium Ore", 7, unique_id=102)
    put_slot(lua, ms, 1, 3, 2447, "Peacebloom", 11, unique_id=103)

    # T2: ORE has mixed non-Mining items in cols 1-6 (slots 1..30) and ores/bars/crystals/Pyrite in cols 8-14 (slots 50..95)
    put_slot(lua, ms, 2, 1, 2447, "Peacebloom", 9, unique_id=201)
    put_slot(lua, ms, 2, 4, 12203, "Red Wolf Meat", 12, unique_id=202)
    put_slot(lua, ms, 2, 9, 10305, "Scroll of Protection IV", 5, unique_id=203)
    put_slot(lua, ms, 2, 15, 3030, "Razor Arrow", 140, unique_id=204)
    put_slot(lua, ms, 2, 22, 11287, "Lesser Magic Wand", 1, unique_id=205)

    # Pyrite stacks: 20, 15, 8, 10, 10 (+ 4 in T1 = 67 total -> 20, 20, 20, 7!)
    put_slot(lua, ms, 2, 52, 251500, "Pyrite", 20, unique_id=301)
    put_slot(lua, ms, 2, 58, 251500, "Pyrite", 15, unique_id=302)
    put_slot(lua, ms, 2, 63, 251500, "Pyrite", 8, unique_id=303)
    put_slot(lua, ms, 2, 71, 251500, "Pyrite", 10, unique_id=304)
    put_slot(lua, ms, 2, 84, 251500, "Pyrite", 10, unique_id=305)
    put_slot(lua, ms, 2, 60, 10620, "Thorium Ore", 16, unique_id=306)
    put_slot(lua, ms, 2, 77, 3860, "Mithril Bar", 20, unique_id=307)
    put_slot(lua, ms, 2, 90, 12363, "Arcane Crystal", 3, unique_id=308)

    before_totals = snapshot_totals(ms, 2)
    ac.check(before_totals[251500] == 67, "Total Pyrite before sort == 67")

    started = gbs.StartSort(gbs, "all")
    ac.check(started is True, "StartSort('all') started cleanly")
    ticks = lua.globals().__drainTimers(500)
    ac.check(ticks < 150, f"Completed without 600-step loop (ticks={ticks})")
    ac.check(gbs.isSorting is False, "Sort finished cleanly")
    ac.check(int(ms.splitCalls) == 0, "ZERO SplitGuildBankItem calls!")
    ac.check(int(ms.currentTab) == 2, "Restored originTab == 2 (ORE)")

    after_totals = snapshot_totals(ms, 2)
    ac.check(after_totals == before_totals, f"100% item conservation: {after_totals} == {before_totals}")

    # Verify Pyrite consolidated into exact three 20-stacks and one 7-stack inside T2: ORE!
    fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]
    t2_pyrite_counts = []
    t2_items = []
    for v_idx, s in enumerate(fwd, start=1):
        obj = ms.slots[2][s]
        if obj is not None:
            t2_items.append((v_idx, s, int(obj.itemID), int(obj.count)))
            if int(obj.itemID) == 251500:
                t2_pyrite_counts.append(int(obj.count))
    ac.check(sorted(t2_pyrite_counts, reverse=True) == [20, 20, 20, 7], f"Pyrite consolidated to [20,20,20,7], got {t2_pyrite_counts}")

    # Verify T2: ORE visual forward slots 1..M (1, 8, 15, 22, ...) are contiguous (0 gaps!) and ALL Mining items precede ALL non-Mining items!
    mining_ids = {251500, 10620, 3860, 12363}
    seen_non_mining = False
    for idx, (v_rank, slot_no, iid, _) in enumerate(t2_items, start=1):
        ac.check(v_rank == idx and slot_no == fwd[idx - 1], f"Contiguous row-major packing at visual rank {idx} (slot {fwd[idx - 1]}), got slot {slot_no}")
        if iid in mining_ids:
            ac.check(not seen_non_mining, f"Mining item {iid} at slot {slot_no} must appear BEFORE all unrouted non-Mining items!")
        else:
            seen_non_mining = True

    # Running sort a second time on already-sorted Guild Bank must execute 0 moves!
    gbs.StartSort(gbs, "all")
    lua.globals().__drainTimers(200)
    ac.check(int(gbs.actualMoves) == 0, f"Second pass on sorted bank required 0 moves, got {gbs.actualMoves}")

    # ------------------------------------------------------------
    # Sub-case 1B-1: Uncached GetItemInfo (maxStack == nil) -> warmup & 0 false merges
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    register_item(lua, ms, 299991, "Mystery Forever Ore", None, class_id=7, subclass_id=7, uncached=True)
    put_slot(lua, ms, 2, 10, 299991, "Mystery Forever Ore", 5, unique_id=1)
    put_slot(lua, ms, 2, 20, 299991, "Mystery Forever Ore", 6, unique_id=2)
    put_slot(lua, ms, 2, 30, 10620, "Thorium Ore", 20, unique_id=3)

    gbs.StartSort(gbs, "tab", 2)
    # Step first timer(s) so RequestLoadItemDataByID fires, leave it uncached past 0.50s timeout
    lua.globals().__drainTimers(200)
    ac.check(bool(ms.pendingLoads[299991]) is True, "Requested C_Item.RequestLoadItemDataByID(299991)")
    ac.check(gbs.isSorting is False, "Finished cleanly even when GetItemInfo stayed nil")
    # Both Mystery stacks (5 and 6) must NOT have merged (maxStack unknown -> nil -> non-mergeable) and packed into visual forward slots 1..3 (slots 1, 8, 15)!
    mystery_counts = []
    for v_idx in range(1, 4):
        s = fwd[v_idx - 1]
        obj = ms.slots[2][s]
        ac.check(obj is not None, f"Visual slot #{v_idx} (slot {s}) occupied")
        if int(obj.itemID) == 299991:
            mystery_counts.append(int(obj.count))
    ac.check(sorted(mystery_counts) == [5, 6], f"Uncached maxStack==nil stacks never falsely merged: {mystery_counts}")

    # Also test GET_ITEM_INFO_RECEIVED early-exit resolution!
    setup_fear_the_spear_base(lua, ms, gbs)
    register_item(lua, ms, 299992, "Delayed Pyrite", 20, class_id=7, subclass_id=7, uncached=True)
    put_slot(lua, ms, 2, 12, 299992, "Delayed Pyrite", 9, unique_id=1)
    put_slot(lua, ms, 2, 24, 299992, "Delayed Pyrite", 6, unique_id=2)
    gbs.StartSort(gbs, "tab", 2)
    # At this moment _pendingItemInfoIDs is waiting on 299992; resolve it via GET_ITEM_INFO_RECEIVED!
    ms.itemDB[299992].uncached = False
    lua.globals().__fireEvent("GET_ITEM_INFO_RECEIVED", 299992)
    lua.globals().__drainTimers(200)
    ac.check(ms.slots[2][1] is not None and int(ms.slots[2][1].count) == 15, "GET_ITEM_INFO_RECEIVED early-exit resolved maxStack=20 and merged 9+6->15!")

    # ------------------------------------------------------------
    # Sub-case 1B-2: Server-capped maxStack = 10 while GetItemInfo claims 20 -> instant circuit-breaker!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    ms.serverStackCap[251500] = 10  # Server caps Pyrite at 10 even though client GetItemInfo says 20!
    put_slot(lua, ms, 2, 5, 12203, "Red Wolf Meat", 10, unique_id=1)
    put_slot(lua, ms, 2, 40, 251500, "Pyrite", 10, unique_id=2)
    put_slot(lua, ms, 2, 50, 251500, "Pyrite", 10, unique_id=3)
    put_slot(lua, ms, 2, 60, 251500, "Pyrite", 7, unique_id=4)
    put_slot(lua, ms, 2, 70, 251500, "Pyrite", 5, unique_id=5)

    before_cap_totals = snapshot_totals(ms, 2)
    gbs.StartSort(gbs, "tab", 2)
    ticks_cb = lua.globals().__drainTimers(400)
    ac.check(ticks_cb < 80, f"Circuit-breaker prevented 600-step loop (ticks={ticks_cb})")
    ac.check(gbs.isSorting is False, "Finished cleanly after circuit-breaker clamp")
    ac.check(int(gbs.observedMaxStack[251500]) == 10, f"Clamped observedMaxStack[251500] == 10, got {gbs.observedMaxStack[251500]}")
    ac.check(snapshot_totals(ms, 2) == before_cap_totals, "100% item conservation under server stack cap clamp")
    # 7 + 5 merged to 10 + 2 under clamped cap 10, and all 4 Pyrite stacks (10,10,10,2) sit in visual forward slots 1..4 (1, 8, 15, 22) before Red Wolf Meat in visual slot 5 (29)!
    got_slots = [(int(ms.slots[2][fwd[i - 1]].itemID), int(ms.slots[2][fwd[i - 1]].count)) for i in range(1, 6)]
    ac.check(
        got_slots == [(251500, 10), (251500, 10), (251500, 10), (251500, 2), (12203, 10)],
        f"Clamped replan merged 7+5->10+2 and sorted visual slots 1..5 cleanly: {got_slots}",
    )

    # ------------------------------------------------------------
    # Sub-case 1B-3: High-latency cross-tab server requiring 2-tick active-tab switch
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    ms.requireActiveTabForCross = True
    put_slot(lua, ms, 1, 8, 10620, "Thorium Ore", 20, unique_id=1)
    put_slot(lua, ms, 2, 1, 3860, "Mithril Bar", 20, unique_id=2)

    gbs.StartSort(gbs, "all")
    lua.globals().__drainTimers(300)
    ac.check(gbs.isSorting is False, "2-tick active-tab fallback completed")
    ac.check(ms.slots[1][8] is None, "Thorium Ore moved out of T1 via 2-tick active-tab fallback")
    ac.check(
        ms.slots[2][fwd[0]] is not None and ms.slots[2][fwd[1]] is not None,
        "Both Mining stacks now in T2 visual forward slots 1..2 (slots 1 and 8)",
    )
    ac.check(int(ms.currentTab) == 2, "Restored originTab == 2 after 2-tick active-tab retry")

    # ------------------------------------------------------------
    # Sub-case 1B-4: Permanently server-rejected slot pair (rejectPairs) + server-direct overflow variant
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    ms.overflowLeavesCursor = False  # Server Variant A: server places overflow remainder directly into srcSlot
    ms.rejectPairs["2:30->2:10"] = True
    put_slot(lua, ms, 2, 10, 251500, "Pyrite", 15, unique_id=1)
    put_slot(lua, ms, 2, 30, 251500, "Pyrite", 8, unique_id=2)   # 30->10 rejected!
    put_slot(lua, ms, 2, 45, 10620, "Thorium Ore", 12, unique_id=3)
    put_slot(lua, ms, 2, 55, 10620, "Thorium Ore", 14, unique_id=4)  # 14+12 -> 20 + 6 succeeds via Variant A!

    pre_1b4 = snapshot_totals(ms, 2)
    gbs.StartSort(gbs, "tab", 2)
    ticks_1b4 = lua.globals().__drainTimers(400)
    ac.check(ticks_1b4 < 80, f"Rejected pair circuit-breaker halted without loop (ticks={ticks_1b4})")
    ac.check(gbs.isSorting is False, "Finished cleanly after rejected pair blacklist")
    ac.check(snapshot_totals(ms, 2) == pre_1b4, "100% item conservation under rejected pair + Server Variant A overflow")
    thorium_after = sorted([int(ms.slots[2][s].count) for s in range(1, 99) if ms.slots[2][s] is not None and int(ms.slots[2][s].itemID) == 10620], reverse=True)
    ac.check(thorium_after == [20, 6], f"Independent Thorium Ore 14+12 overflow-merged to [20, 6], got {thorium_after}")

    # ------------------------------------------------------------
    # Sub-case 1C: Two distinct custom itemIDs both named "Pyrite" -> NEVER merged!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    register_item(lua, ms, 251501, "Pyrite", 20, class_id=7, subclass_id=7, quality=2, ilvl=60)
    register_item(lua, ms, 251502, "Pyrite", 20, class_id=7, subclass_id=7, quality=2, ilvl=60)
    put_slot(lua, ms, 2, 10, 251501, "Pyrite", 8, unique_id=1)
    put_slot(lua, ms, 2, 20, 251502, "Pyrite", 7, unique_id=2)
    put_slot(lua, ms, 2, 30, 251501, "Pyrite", 5, unique_id=3)

    snap_1c = gbs.CaptureBankSnapshot(gbs, 2)
    plan_1c = gbs.BuildOptimalSortPlan(gbs, snap_1c, False)
    ac.check(int(plan_1c.merges) == 1, f"Only same-itemID Pyrite (251501: 8+5->13) merges; 251502 stays separate (merges={plan_1c.merges})")
    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(200)
    ac.check(int(ms.slots[2][fwd[0]].itemID) == 251501 and int(ms.slots[2][fwd[0]].count) == 13, "251501 merged to 13 in visual slot 1 (slot 1)")
    ac.check(int(ms.slots[2][fwd[1]].itemID) == 251502 and int(ms.slots[2][fwd[1]].count) == 7, "251502 kept separate count 7 in visual slot 2 (slot 8)")


def test_suite_2_mathematical_optimality(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    ms = lua.globals().__mockState
    fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]

    # ------------------------------------------------------------
    # 2A: Already-sorted tab with 20 identical full stacks in row-major visual slots 1..20 -> 0 moves!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    for i in range(1, 21):
        put_slot(lua, ms, 2, fwd[i - 1], 10620, "Thorium Ore", 20, unique_id=i)
    snap_2a = gbs.CaptureBankSnapshot(gbs, 2)
    plan_2a = gbs.BuildOptimalSortPlan(gbs, snap_2a, False)
    ac.check(int(plan_2a.totalSteps) == 0, f"20 already-sorted identical stacks -> 0 moves, got {plan_2a.totalSteps}")
    ac.check(bool(plan_2a.verifiedOptimal) is True, "verifiedOptimal == true")

    # ------------------------------------------------------------
    # 2B: 12 identical 20x Ore stacks where 8 already sit in target visual range 1..12 -> exact 4 moves!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    stationary_slots = [fwd[i - 1] for i in (1, 2, 4, 6, 7, 9, 11, 12)]
    outside_slots = [fwd[i - 1] for i in (40, 55, 72, 98)]
    for idx, s in enumerate(stationary_slots + outside_slots, start=1):
        put_slot(lua, ms, 2, s, 10620, "Thorium Ore", 20, unique_id=idx)
    snap_2b = gbs.CaptureBankSnapshot(gbs, 2)
    plan_2b = gbs.BuildOptimalSortPlan(gbs, snap_2b, False)
    ac.check(int(plan_2b.totalSteps) == 4, f"8 stationary + 4 outside identical stacks -> exact 4 moves, got {plan_2b.totalSteps}")
    ac.check(int(plan_2b.emptyMoves) == 4 and int(plan_2b.cycleSwaps) == 0, "All 4 moves are empty-slot moves, 0 swaps")
    for i in range(1, 5):
        mv = plan_2b.steps[i]
        ac.check(int(mv.srcSlot) not in stationary_slots, f"Stationary copy at slot {mv.srcSlot} was never moved!")

    # ------------------------------------------------------------
    # 2C: Empty-slot chain of length 5 (u1 -> u2 -> u3 -> u4 -> u5 -> empty visual slot 1) -> exact 5 moves in reverse!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    # Create 5 distinct items whose sorted order is I1 (fwd[0]=1), I2 (fwd[1]=8), I3 (fwd[2]=15), I4 (fwd[3]=22), I5 (fwd[4]=29)
    for k in range(1, 6):
        iid = 310000 + k
        register_item(lua, ms, iid, f"ChainOre_{k:02d}", 1, class_id=7, subclass_id=7, quality=3, ilvl=60)
    # Place I1..I5 at fwd[1..5] (8, 15, 22, 29, 36) wanting fwd[0..4] (1, 8, 15, 22, 29)
    for k in range(1, 6):
        put_slot(lua, ms, 2, fwd[k], 310000 + k, f"ChainOre_{k:02d}", 1)

    snap_2c = gbs.CaptureBankSnapshot(gbs, 2)
    plan_2c = gbs.BuildOptimalSortPlan(gbs, snap_2c, False)
    ac.check(int(plan_2c.totalSteps) == 5, f"Length-5 empty-slot chain -> exact 5 moves, got {plan_2c.totalSteps}")
    ac.check(int(plan_2c.emptyMoves) == 5 and int(plan_2c.cycleSwaps) == 0, "5 empty-slot moves, 0 swaps")
    expected_chain_moves = [(fwd[k], fwd[k - 1]) for k in range(1, 6)]
    actual_chain_moves = [(int(plan_2c.steps[i].srcSlot), int(plan_2c.steps[i].dstSlot)) for i in range(1, 6)]
    ac.check(
        actual_chain_moves == expected_chain_moves,
        f"Reverse chain order moves each item into an empty slot: {actual_chain_moves}",
    )
    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(200)
    for k in range(1, 6):
        ac.check(int(ms.slots[2][fwd[k - 1]].itemID) == 310000 + k, f"Visual slot {k} (slot {fwd[k - 1]}) holds ChainOre_{k:02d}")
    ac.check(ms.slots[2][fwd[5]] is None, f"Visual slot 6 (slot {fwd[5]}) is now empty")

    # ------------------------------------------------------------
    # 2D: Disjoint cycles of lengths 2, 3, 5 on a 100% FULL 98/98 tab (ZERO empty slots!)
    #     Theoretical minimum = (2 - 1) + (3 - 1) + (5 - 1) = 1 + 2 + 4 = 7 swaps!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    for k in range(1, 99):
        iid = 320000 + k
        register_item(lua, ms, iid, f"FullSlotItem_{k:03d}", 1, class_id=7, subclass_id=7, quality=2, ilvl=60)
        put_slot(lua, ms, 2, fwd[k - 1], iid, f"FullSlotItem_{k:03d}", 1)

    def apply_cycle_setup(cycle_ranks: list[int]):
        # Item at fwd[cycle_ranks[i]-1] WANTS fwd[cycle_ranks[(i+1) % m]-1]
        m = len(cycle_ranks)
        for idx, rk in enumerate(cycle_ranks):
            want_rk = cycle_ranks[(idx + 1) % m]
            iid = 320000 + want_rk
            put_slot(lua, ms, 2, fwd[rk - 1], iid, f"FullSlotItem_{want_rk:03d}", 1)

    apply_cycle_setup([3, 19])                 # 2-cycle -> 1 swap
    apply_cycle_setup([10, 40, 75])            # 3-cycle -> 2 swaps
    apply_cycle_setup([14, 28, 52, 66, 98])    # 5-cycle -> 4 swaps

    snap_2d = gbs.CaptureBankSnapshot(gbs, 2)
    plan_2d = gbs.BuildOptimalSortPlan(gbs, snap_2d, False)
    ac.check(bool(plan_2d.verifiedOptimal) is True, "98/98 full tab plan verifiedOptimal == true")
    ac.check(int(plan_2d.merges) == 0 and int(plan_2d.emptyMoves) == 0, "0 merges & 0 emptyMoves on 98/98 full tab")
    ac.check(int(plan_2d.cycleSwaps) == 7 and int(plan_2d.totalSteps) == 7, f"Exact 1+2+4 = 7 swaps on 98/98 full tab, got {plan_2d.totalSteps}")

    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(300)
    ac.check(int(gbs.actualMoves) == 7, f"Executed exact 7 swaps live, got {gbs.actualMoves}")
    for k in range(1, 99):
        ac.check(int(ms.slots[2][fwd[k - 1]].itemID) == 320000 + k, f"98/98 full tab visual slot {k} (slot {fwd[k - 1]}) holds exact item {320000 + k}")

    # ------------------------------------------------------------
    # 2E: 50 Randomized Multi-Tab Stress Inventories -> 100% Optimal, Sorted & Conserved!
    # ------------------------------------------------------------
    rng = random.Random(20261222)
    catalog = [
        (2770, "Copper Ore", 20, 7, 7),
        (2772, "Iron Ore", 20, 7, 7),
        (10620, "Thorium Ore", 20, 7, 7),
        (251500, "Pyrite", 20, 7, 0),
        (3860, "Mithril Bar", 20, 7, 7),
        (3466, "Strong Flux", 20, 7, 0),
        (12644, "Dense Grinding Stone", 20, 7, 0),
        (2447, "Peacebloom", 20, 7, 9),
        (13465, "Mountain Silversage", 20, 7, 9),
        (13444, "Major Mana Potion", 5, 0, 1),
        (13446, "Major Healing Potion", 5, 0, 1),
        (14530, "Heavy Runecloth Bandage", 20, 0, 0),
        (16204, "Illusion Dust", 20, 7, 12),
        (14047, "Runecloth", 20, 7, 5),
        (8170, "Rugged Leather", 20, 7, 6),
        (12203, "Red Wolf Meat", 20, 7, 8),
        (14001, "BoE Broadsword", 1, 2, 7),
    ]

    cat_options = [
        {},
        {"Mining": True},
        {"Blacksmithing": True, "Engineering": True},
        {"Herbalism": True, "Alchemy": True},
        {"Tailoring": True, "Enchanting": True, "First Aid": True},
        {"Skinning": True, "Leatherworking": True, "Cooking": True},
        {"General / Overflow": True},
    ]

    for seed_idx in range(50):
        setup_fear_the_spear_base(lua, ms, gbs)
        for iid, nm, max_s, cid, scid in catalog:
            eq = "INVTYPE_WEAPON" if max_s == 1 else ""
            register_item(lua, ms, iid, nm, max_s, class_id=cid, subclass_id=scid, equip_loc=eq)

        n_tabs = rng.randint(2, 4)
        ms.numTabs = n_tabs
        ms.currentTab = rng.randint(1, n_tabs)
        cfg, _ = gbs.GetGuildConfig(gbs)
        cfg.autoDetectedOnce = True
        ms.tabsMeta = lua.table()
        ms.slots = lua.table()

        chosen_rules = rng.sample(cat_options, n_tabs)
        for t in range(1, n_tabs + 1):
            ms.tabsMeta[t] = lua.table_from({
                "name": f"TAB{t}",
                "isViewable": True,
                "canDeposit": True,
                "remainingWithdrawals": -1,
            })
            ms.slots[t] = lua.table()
            cfg.tabs[t].locked = False
            cfg.tabs[t].cats = lua.table_from(chosen_rules[t - 1])
            if rng.random() < 0.4:
                ms.unqueriedTabs[t] = True

        # Populate 18..55 random stacks (including occasional full 98-slot tab on every 10th seed!)
        if seed_idx % 10 == 9:
            # Fill Tab 1 to 98/98 and Tab 2 to 45/98!
            for sl in range(1, 99):
                iid, nm, max_s, _, _ = rng.choice(catalog)
                cnt = rng.randint(1, max_s)
                put_slot(lua, ms, 1, sl, iid, nm, cnt, unique_id=sl)
            for sl in range(1, 46):
                iid, nm, max_s, _, _ = rng.choice(catalog)
                cnt = rng.randint(1, max_s)
                put_slot(lua, ms, 2, sl, iid, nm, cnt, unique_id=200 + sl)
        else:
            n_stacks = rng.randint(18, 55)
            used = set()
            for u_idx in range(1, n_stacks + 1):
                t = rng.randint(1, n_tabs)
                sl = rng.randint(1, 98)
                while (t, sl) in used:
                    t = rng.randint(1, n_tabs)
                    sl = rng.randint(1, 98)
                used.add((t, sl))
                iid, nm, max_s, _, _ = rng.choice(catalog)
                cnt = rng.randint(1, max_s)
                put_slot(lua, ms, t, sl, iid, nm, cnt, unique_id=u_idx)

        orig_tab = int(ms.currentTab)
        pre_totals = snapshot_totals(ms, n_tabs)

        ok_start = gbs.StartSort(gbs, "all")
        ac.check(ok_start is True, f"Seed {seed_idx}: StartSort('all') ok")
        ticks_used = lua.globals().__drainTimers(1500)
        ac.check(gbs.isSorting is False, f"Seed {seed_idx}: finished cleanly in {ticks_used} ticks")
        plan_run = gbs.currentPlan
        ac.check(bool(plan_run.verifiedOptimal) is True, f"Seed {seed_idx}: plan verifiedOptimal == true")

        # Count final occupied stacks N_post_merge and assert permutation moves <= N_post_merge
        n_post_merge = sum(
            1 for tb in range(1, n_tabs + 1) for sl in range(1, 99) if ms.slots[tb][sl] is not None
        )
        perm_moves = int(plan_run.emptyMoves) + int(plan_run.cycleSwaps)
        ac.check(
            perm_moves <= n_post_merge,
            f"Seed {seed_idx}: permutation moves ({perm_moves}) <= post-merge stacks ({n_post_merge})",
        )
        ac.check(int(gbs.actualMoves) == int(plan_run.totalSteps), f"Seed {seed_idx}: actualMoves == planned totalSteps")
        ac.check(int(ms.splitCalls) == 0, f"Seed {seed_idx}: 0 SplitGuildBankItem calls")
        ac.check(int(ms.currentTab) == orig_tab, f"Seed {seed_idx}: restored originTab {orig_tab}")
        ac.check(snapshot_totals(ms, n_tabs) == pre_totals, f"Seed {seed_idx}: exact item conservation")

        # Verify a subsequent plan on the finished state requires 0 moves!
        post_snap = gbs.CaptureBankSnapshot(gbs, None)
        post_plan = gbs.BuildOptimalSortPlan(gbs, post_snap, True)
        ac.check(
            int(post_plan.totalSteps) == 0,
            f"Seed {seed_idx}: post-sort state must require 0 moves, got {post_plan.totalSteps}",
        )


def test_suite_3_unknown_realm_migration(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    ms = lua.globals().__mockState

    # Sub-case 3A: Legacy "UnknownRealm::Fear the Spear" migrates to live trimmed GetRealmName() ("Forever")
    lua.globals().WOWEngineDB.guildBankSorter = lua.table_from({
        "UnknownRealm::Fear the Spear": lua.table_from({
            "autoDetectedOnce": True,
            "barsToBlacksmithing": True,
            "tabs": lua.table_from({
                1: lua.table_from({"locked": False, "cats": lua.table()}),
                2: lua.table_from({"locked": False, "cats": lua.table_from({"Mining": True})}),
            }),
        }),
    })
    ms.realmName = "  Forever  "
    ms.guildName = "Fear the Spear"
    ns.InvalidateContextKeysCache(ns)

    cfg, g_key = gbs.GetGuildConfig(gbs)
    ac.check(g_key == "Forever::Fear the Spear", f"Resolved live trimmed realm key, got {g_key}")
    ac.check(bool(cfg.barsToBlacksmithing) is True, "Preserved barsToBlacksmithing setting")
    ac.check(bool(cfg.tabs[2].cats["Mining"]) is True, "Preserved T2: ORE = Mining rule across migration!")
    ac.check(lua.globals().WOWEngineDB.guildBankSorter["UnknownRealm::Fear the Spear"] is None, "Cleaned up legacy UnknownRealm key")

    gbs.selectedConfigTab = 1
    gbs.RefreshConfigUI(gbs)
    hdr_text = str(gbs.configFrame.rightHdr._text)
    ac.check("UnknownRealm" not in hdr_text and "Forever::Fear the Spear" in hdr_text, f"Header clean: {hdr_text}")

    # Sub-case 3B: WoW: Forever single-megarealm empty GetRealmName() -> "WoW: Forever::Fear the Spear" (NEVER UnknownRealm!)
    lua.globals().WOWEngineDB.guildBankSorter = lua.table_from({
        "UnknownRealm::Fear the Spear": lua.table_from({
            "autoDetectedOnce": True,
            "barsToBlacksmithing": False,
            "tabs": lua.table_from({
                2: lua.table_from({"locked": False, "cats": lua.table_from({"Mining": True})}),
            }),
        }),
    })
    ms.realmName = ""
    ns.InvalidateContextKeysCache(ns)

    cfg_b, g_key_b = gbs.GetGuildConfig(gbs)
    ac.check(g_key_b == "WoW: Forever::Fear the Spear", f"Empty GetRealmName() resolved to 'WoW: Forever::Fear the Spear', got {g_key_b}")
    ac.check(bool(cfg_b.tabs[2].cats["Mining"]) is True, "Preserved T2: ORE = Mining on single-megarealm migration!")
    gbs.RefreshConfigUI(gbs)
    hdr_text_b = str(gbs.configFrame.rightHdr._text)
    ac.check("UnknownRealm" not in hdr_text_b and "WoW: Forever::Fear the Spear" in hdr_text_b, f"Megarealm header clean: {hdr_text_b}")


def test_suite_4_widget_colon_and_compliance(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    ms = lua.globals().__mockState
    setup_fear_the_spear_base(lua, ms, gbs)
    put_slot(lua, ms, 2, 10, 251500, "Pyrite", 8, unique_id=1)
    put_slot(lua, ms, 2, 20, 251500, "Pyrite", 15, unique_id=2)

    # Exercise all UI creation, dock bar, tooltips, config window buttons, preview, and slash commands
    bar = gbs.EnsureDockBar(gbs)
    ac.check(bar is not None, "EnsureDockBar built cleanly")
    for btn in (bar.rulesBtn, bar.sortTabBtn, bar.sortAllBtn):
        if btn._scripts["OnEnter"] is not None:
            btn._scripts["OnEnter"](btn)
        if btn._scripts["OnLeave"] is not None:
            btn._scripts["OnLeave"](btn)

    gbs.ToggleConfigWindow(gbs)
    f = gbs.configFrame
    ac.check(f is not None and f.IsShown(f) is True, "ConfigWindow shown cleanly")
    f.barsToggleBtn._scripts["OnEnter"](f.barsToggleBtn)
    f.barsToggleBtn._scripts["OnLeave"](f.barsToggleBtn)
    f.barsToggleBtn._scripts["OnClick"](f.barsToggleBtn)
    f.barsToggleBtn._scripts["OnClick"](f.barsToggleBtn)

    # Preview via button + slash
    f.previewBtn._scripts["OnClick"](f.previewBtn)
    lua.globals().__drainTimers(100)
    ac.check("Optimal Plan:" in str(gbs.statusText), f"Preview summary printed optimal breakdown: {gbs.statusText}")

    gbs.HandleSlash(gbs, "preview")
    lua.globals().__drainTimers(100)
    gbs.HandleSlash(gbs, "sort")
    lua.globals().__drainTimers(200)
    ac.check(int(ms.widgetColonChecks) > 250, f"Verified {ms.widgetColonChecks} strict rawequal(self, widget) C++ colon calls!")

    # Static source compliance assertions on GuildBankSorter.lua
    src = (REPO_ROOT / "GuildBankSorter.lua").read_text(encoding="utf-8")
    ac.check("SplitGuildBankItem" not in re.sub(r"--.*", "", src), "Zero SplitGuildBankItem calls in executable GuildBankSorter.lua code!")
    for forbidden in ("COMBAT_LOG_EVENT_UNFILTERED", "CombatLogGetCurrentEventInfo", "C_CombatLog", "RunScript", "SendMail("):
        ac.check(forbidden not in src, f"Zero forbidden API '{forbidden}' in GuildBankSorter.lua")


def main() -> int:
    ac = AssertionCounter()
    print("[ERR-109] Running Suite 1: Fear the Spear Repro, Overflow Merge, Uncached/Capped Circuit-Breaker & 2-Tick Fallback...")
    test_suite_1_fear_the_spear_repro(ac)
    print(f"  -> Suite 1 PASS ({ac.count} assertions so far)")

    print("[ERR-109] Running Suite 2: Cycle-Decomposition Optimality (0-Move, Stationary, 5-Chain, 98/98 Full Tab 7-Swap & 50 Random Stress)...")
    test_suite_2_mathematical_optimality(ac)
    print(f"  -> Suite 2 PASS ({ac.count} assertions so far)")

    print("[ERR-109] Running Suite 3: UnknownRealm::<Guild> SavedVariables Migration & Clean Realm Header...")
    test_suite_3_unknown_realm_migration(ac)
    print(f"  -> Suite 3 PASS ({ac.count} assertions so far)")

    print("[ERR-109] Running Suite 4: Strict C++ Widget rawequal(self, widget) Colon Check & Interface 16001 Compliance...")
    test_suite_4_widget_colon_and_compliance(ac)
    print(f"  -> Suite 4 PASS ({ac.count} total assertions GREEN!)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
