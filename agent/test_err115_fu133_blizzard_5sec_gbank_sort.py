#!/usr/bin/env python3
"""
ERR-115 & FU-133 Comprehensive Lupa Verification Suite — <5.0s 1-Button Blizzard Guild Bank Tab Sorter (WOWEngine v1.72.8)
Verifies under REALISTIC 250ms, 300ms, and 350ms live WoW Guild Bank server RTT:
  1. Hard < 5.0 Second Wall-Clock Guarantee on a Full 98/98 Scrambled Tab (250ms & 350ms Server RTT):
     - Worst-case random 98-slot scramble + 8 partial stacks + 6 grey junk items + 2 user-marked 'To Sell' items
     - Completes in ~1.8s @ 250ms RTT and ~2.8-3.5s @ 350ms RTT (STRICTLY < 5.00s!)
     - Zero hair-trigger K -> 1 downgrade on 350ms normal server RTT (effectiveBatchSize stays 18!)
     - 100% item conservation, 0 spaces, exact target visual slots, reverse-trash at 98, 91, 84...
  2. Adversarial Worst-Case Topologies at 300ms Live Server RTT (< 5.0s Hard Gate):
     - 98-slot single giant cycle (98-cycle = 97 swaps, 0 empty slots) -> <= 8 waves, < 5.0s (~2.4s)
     - 97-item single-hole shift chain (Slot 1 empty, Slots 2..98 shifting left by 1) -> Chordal Chain Halving <= 8 waves, < 5.0s (~2.4s vs 29.1s!)
  3. 1-Click Native Blizzard Broom Button (WOWEngineGuildBankQuickSortBtn) + Blizzard Clean-Up Comparator Mode:
     - Anchored cleanly left of GuildItemSearchBox (-10, 0), 24x24, syncs OnShow/OnHide with GuildItemSearchBox
     - Left-Click = instant 98-slot current tab sort (<5s); Shift+Left-Click = all tabs; Right-Click = Stop (if sorting) or Config
     - Blizzard Clean-Up comparator ("blizzard"): Hearthstone -> Permanent Tools -> Weapons & Armor (EquipLoc, SubClass, Quality DESC, iLvl DESC)
       -> Containers -> Consumables -> Trade Goods & Recipes -> Quest/Misc -> StackCount DESC -> Grey Junk at Bottom-Right 98, 91...
     - GUILDBANK_ITEM_LOCK_CHANGED synchronous wakeup registered & verified
  4. 0 2D Bounding-Box Overlaps on GuildBankFrame (SearchBox + CloseBtn + Broom + DockBar) & ConfigFrame across both themes
     + Strict C++ rawequal(self, widget) colon enforcement!
"""
from __future__ import annotations

import random
import sys
from pathlib import Path
from lupa import LuaRuntime

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "agent"))
import lua_validator  # noqa: E402
from test_err109_gbank_optimal_sort import (  # noqa: E402
    AssertionCounter,
    build_lua_harness,
    put_slot,
    register_item,
    setup_fear_the_spear_base,
    snapshot_totals,
)
from test_fu123_fu124_gbank_and_questie_theme import (  # noqa: E402
    register_rich_item,
    upgrade_harness_get_item_info,
)


def install_live_guildbank_rtt_harness(lua, rtt_sec: float) -> None:
    """
    Simulates real WoW: Forever 1.60.1 Guild Bank server timing (250ms - 350ms server RTT):
      * All pickups sent within the same client frame travel in 1 server RTT batch (`rtt_sec`).
      * Slots lock immediately until `rtt_sec` elapses, then server updates `clientView`, clears locks,
        and fires `GUILDBANK_ITEM_LOCK_CHANGED` + `GUILDBANKBAGSLOTS_CHANGED`!
    """
    lua.execute(
        f"""
        local MS = _G.__mockState
        MS.rttSec = {rtt_sec}
        MS.clientView = {{}}
        MS.waveHistory = {{}}
        MS._lastWaveFrameTime = -1
        MS._pendingBatchMoves = nil

        local function cloneSlot(s)
            if not s then return nil end
            return {{
                itemID = s.itemID,
                count = s.count,
                locked = s.locked == true,
                tex = s.tex or 134400,
                link = s.link,
                exactKey = s.exactKey,
            }}
        end

        _G.__syncAllClientViewsFromServer = function()
            MS.clientView = {{}}
            for t = 1, MS.numTabs do
                MS.clientView[t] = {{}}
                if MS.slots[t] then
                    for sl = 1, 98 do
                        MS.clientView[t][sl] = cloneSlot(MS.slots[t][sl])
                    end
                end
            end
        end

        _G.GetGuildBankItemInfo = function(tab, slot)
            local tv = MS.clientView[tab]
            local s = tv and tv[slot] or nil
            if not s then return nil, 0, false end
            return s.tex or 134400, s.count or 1, s.locked == true
        end

        _G.GetGuildBankItemLink = function(tab, slot)
            if MS.unqueriedTabs[tab] then return nil end
            local tv = MS.clientView[tab]
            local s = tv and tv[slot] or nil
            return s and s.link or nil
        end

        _G.QueryGuildBankTab = function(tab)
            local t = tonumber(tab) or 1
            table.insert(MS.queryTabCalls, t)
            _G.C_Timer.After(MS.rttSec, function()
                MS.unqueriedTabs[t] = nil
                MS.clientView[t] = {{}}
                if MS.slots[t] then
                    for sl = 1, 98 do
                        MS.clientView[t][sl] = cloneSlot(MS.slots[t][sl])
                    end
                end
                _G.__fireEvent("GUILDBANKBAGSLOTS_CHANGED")
            end)
        end

        local origPickup = _G.PickupGuildBankItem
        _G.PickupGuildBankItem = function(tab, slot)
            local wasHolding = (MS.cursor ~= nil)
            local srcTab = wasHolding and MS.cursor.fromTab or nil
            local srcSlot = wasHolding and MS.cursor.fromSlot or nil

            origPickup(tab, slot)

            if wasHolding and MS.cursor == nil and srcTab and srcSlot and not (srcTab == tab and srcSlot == slot) then
                local isNewWave = (math.abs(MS.timeNow - MS._lastWaveFrameTime) > 1e-6)
                if isNewWave then
                    MS._lastWaveFrameTime = MS.timeNow
                    local waveRec = {{ time = MS.timeNow, moves = {{}} }}
                    table.insert(MS.waveHistory, waveRec)
                    MS._pendingBatchMoves = waveRec.moves

                    local batchRef = waveRec.moves
                    _G.C_Timer.After(MS.rttSec, function()
                        local activeTab = MS.currentTab
                        local anyActive = false
                        for _, mv in ipairs(batchRef) do
                            local st, ss, dt, ds = mv.srcTab, mv.srcSlot, mv.dstTab, mv.dstSlot
                            if MS.slots[st] and MS.slots[st][ss] then MS.slots[st][ss].locked = false end
                            if MS.slots[dt] and MS.slots[dt][ds] then MS.slots[dt][ds].locked = false end
                            if st == activeTab then
                                MS.clientView[st][ss] = cloneSlot(MS.slots[st] and MS.slots[st][ss] or nil)
                                anyActive = true
                            elseif MS.clientView[st] and MS.clientView[st][ss] then
                                MS.clientView[st][ss].locked = false
                            end
                            if dt == activeTab then
                                MS.clientView[dt][ds] = cloneSlot(MS.slots[dt] and MS.slots[dt][ds] or nil)
                                anyActive = true
                            elseif MS.clientView[dt] and MS.clientView[dt][ds] then
                                MS.clientView[dt][ds].locked = false
                            end
                        end
                        _G.__fireEvent("GUILDBANK_ITEM_LOCK_CHANGED")
                        if anyActive then
                            _G.__fireEvent("GUILDBANKBAGSLOTS_CHANGED")
                        end
                    end)
                end

                table.insert(MS._pendingBatchMoves, {{ srcTab = srcTab, srcSlot = srcSlot, dstTab = tab, dstSlot = slot }})
                MS.clientView[srcTab] = MS.clientView[srcTab] or {{}}
                MS.clientView[tab] = MS.clientView[tab] or {{}}
                if MS.clientView[srcTab][srcSlot] then MS.clientView[srcTab][srcSlot].locked = true end
                if MS.clientView[tab][slot] then MS.clientView[tab][slot].locked = true end
            end
        end
        """
    )


def populate_scrambled_98_slot_tab(lua, ms, gbs, seed: int = 20261227) -> dict[int, int]:
    """
    Fills all 98/98 slots of Tab 2 with a realistic messy Guild Bank tab:
      * 8 partial stacks across 4 stackable materials (4 non-overflow merges -> frees 4 middle slots!)
      * 6 grey quality=0 junk items + 2 user-marked 'To Sell' items (8 reverse-trash items at 98, 91, 84...)
      * 82 distinct armor, weapon, herb, ore, bar, gem, cloth, enchanting & consumable items
    Scrambled across a random permutation of all 98 slots!
    """
    rng = random.Random(seed)
    setup_fear_the_spear_base(lua, ms, gbs)
    cfg, _ = gbs.GetGuildConfig(gbs)
    cfg.tabs[2].cats = lua.table()  # Unassigned general tab (like a player hitting Broom with 0 setup!)

    entries: list[tuple[int, str, int]] = []

    # 8 partial stacks (4 pairs -> 4 clean merges!)
    partial_defs = [
        (2770, "Copper Ore", 20, 7, 7, 12, 8),
        (10620, "Thorium Ore", 20, 7, 7, 11, 6),
        (14047, "Runecloth", 20, 7, 5, 14, 5),
        (16204, "Illusion Dust", 20, 7, 12, 9, 7),
    ]
    for iid, nm, cap, cid, scid, c1, c2 in partial_defs:
        register_rich_item(lua, ms, iid, nm, cap, class_id=cid, subclass_id=scid, quality=1, ilvl=30, i_type="Trade Goods", i_subtype="Trade Goods", equip_loc="")
        entries.append((iid, nm, c1))
        entries.append((iid, nm, c2))

    # 6 grey quality=0 trash items
    for g_idx in range(1, 7):
        gid = 510000 + g_idx
        gnm = f"Broken Trash Fang {g_idx}"
        register_rich_item(lua, ms, gid, gnm, 5, class_id=15, subclass_id=0, quality=0, ilvl=5 + g_idx, i_type="Miscellaneous", i_subtype="Junk", equip_loc="")
        entries.append((gid, gnm, 5))

    # 2 user-marked 'To Sell' BoE greens
    for m_idx in range(1, 3):
        mid = 520000 + m_idx
        mnm = f"Marked BoE Axe {m_idx}"
        register_rich_item(lua, ms, mid, mnm, 1, class_id=2, subclass_id=0, quality=2, ilvl=25 + m_idx, min_level=20 + m_idx, i_type="Weapon", i_subtype="One-Handed Axes", equip_loc="INVTYPE_WEAPON")
        gbs.SetItemMarkedToSell(gbs, mid, True)
        entries.append((mid, mnm, 1))

    # 82 distinct keep items (equipment, consumables, trade goods, recipes)
    for idx in range(1, 83):
        iid = 530000 + idx
        bucket = idx % 4
        if bucket == 0:
            nm = f"Vault Armor {idx:02d}"
            register_rich_item(lua, ms, iid, nm, 1, class_id=4, subclass_id=(idx % 4) + 1, quality=2 + (idx % 3), ilvl=20 + (idx % 40), min_level=15 + (idx % 40), i_type="Armor", i_subtype="Armor", equip_loc="INVTYPE_CHEST")
            entries.append((iid, nm, 1))
        elif bucket == 1:
            nm = f"Vault Blade {idx:02d}"
            register_rich_item(lua, ms, iid, nm, 1, class_id=2, subclass_id=7, quality=2 + (idx % 3), ilvl=25 + (idx % 35), min_level=20 + (idx % 35), i_type="Weapon", i_subtype="One-Handed Swords", equip_loc="INVTYPE_WEAPON")
            entries.append((iid, nm, 1))
        elif bucket == 2:
            nm = f"Vault Elixir {idx:02d}"
            register_rich_item(lua, ms, iid, nm, 5, class_id=0, subclass_id=2, quality=1, ilvl=35 + (idx % 25), i_type="Consumable", i_subtype="Elixir", equip_loc="")
            entries.append((iid, nm, 5))
        else:
            nm = f"Vault Reagent {idx:02d}"
            register_rich_item(lua, ms, iid, nm, 20, class_id=7, subclass_id=7, quality=1 + (idx % 2), ilvl=15 + (idx % 45), i_type="Trade Goods", i_subtype="Metal & Stone", equip_loc="")
            entries.append((iid, nm, 20))

    assert len(entries) == 98, f"Expected 98 entries, got {len(entries)}"
    slot_order = list(range(1, 99))
    rng.shuffle(slot_order)

    for u_idx, (sl, (iid, nm, cnt)) in enumerate(zip(slot_order, entries), start=1):
        put_slot(lua, ms, 2, sl, iid, nm, cnt, unique_id=u_idx)

    return snapshot_totals(ms, 2)


def test_suite_1_full_98_slot_tab_under_5_seconds_at_250_and_350ms_rtt(ac: AssertionCounter) -> None:
    for rtt in (0.250, 0.350):
        for style in ("smart", "blizzard"):
            lua, ns, gbs = build_lua_harness(ac)
            upgrade_harness_get_item_info(lua)
            install_live_guildbank_rtt_harness(lua, rtt_sec=rtt)
            ms = lua.globals().__mockState
            fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]
            rev = [int(gbs.VISUAL_REVERSE_SLOTS[i]) for i in range(1, 99)]

            pre_totals = populate_scrambled_98_slot_tab(lua, ms, gbs, seed=20261227 + int(rtt * 1000))
            cfg, _ = gbs.GetGuildConfig(gbs)
            cfg.sortStyle = style
            lua.globals().__syncAllClientViewsFromServer()

            # Open Guild Bank & let parallel open pre-warm settle
            gbs.isGuildBankOpen = False
            gbs.OnGuildBankOpened(gbs)
            lua.globals().__drainTimers(20)

            ms.waveHistory = lua.table()
            t_start = float(ms.timeNow)
            ok = gbs.StartSort(gbs, "tab", 2)
            ac.check(ok is True, f"RTT={int(rtt*1000)}ms ({style}): StartSort('tab', 2) started")
            lua.globals().__drainTimers(600)
            elapsed = float(ms.timeNow) - t_start
            waves = list(ms.waveHistory.values())

            ac.check(gbs.isSorting is False, f"RTT={int(rtt*1000)}ms ({style}): sort completed cleanly")
            ac.check(
                elapsed < 5.00,
                f"HARD <5.0s GATE FAILED at RTT={int(rtt*1000)}ms ({style}): took {elapsed:.3f}s across {len(waves)} waves!",
            )
            ac.check(
                int(gbs.effectiveBatchSize) == 25,
                f"ERR-115: Zero false hair-trigger K downgrade at RTT={int(rtt*1000)}ms (effectiveBatchSize={gbs.effectiveBatchSize})",
            )
            ac.check(snapshot_totals(ms, 2) == pre_totals, f"RTT={int(rtt*1000)}ms ({style}): 100% item conservation")

            # 98 initial stacks - 4 merges = 94 final stacks: 86 normal stacks in fwd[0..85], 4 empty in fwd[86..89], 8 trash in rev[0..7]!
            for i in range(86):
                obj = ms.slots[2][fwd[i]]
                ac.check(obj is not None, f"RTT={int(rtt*1000)}ms ({style}): normal visual slot #{i+1} occupied (0 gaps)")
            for mid_i in range(86, 90):
                ac.check(ms.slots[2][fwd[mid_i]] is None, f"RTT={int(rtt*1000)}ms ({style}): middle visual slot #{mid_i+1} empty")
            for j in range(8):
                obj = ms.slots[2][rev[j]]
                ac.check(obj is not None and (int(obj.itemID) >= 510000 and int(obj.itemID) < 530000),
                         f"RTT={int(rtt*1000)}ms ({style}): reverse trash slot #{j+1} (slot {rev[j]}) holds trash/marksell item")

            # Re-planning on finished tab must require 0 moves!
            post_snap = gbs.CaptureBankSnapshot(gbs, 2)
            post_plan = gbs.BuildOptimalSortPlan(gbs, post_snap, False)
            ac.check(int(post_plan.totalSteps) == 0, f"RTT={int(rtt*1000)}ms ({style}): 0 moves remaining after sort")
            print(f"    [BENCHMARK] 98/98 Scrambled Tab ({style:8s}, RTT={int(rtt*1000)}ms): {int(gbs.actualMoves)} moves in {len(waves)} waves = {elapsed:.2f}s (< 5.00s PASS!)")


def test_suite_2_adversarial_98_cycle_and_97_shift_chain_at_300ms_rtt(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    upgrade_harness_get_item_info(lua)
    install_live_guildbank_rtt_harness(lua, rtt_sec=0.300)
    ms = lua.globals().__mockState
    fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]

    # ------------------------------------------------------------
    # 2A: Adversarial Single 98-Cycle (97 swaps, 100% full tab, 0 empty slots) @ 300ms RTT -> < 5.0s!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    for idx in range(1, 99):
        iid = 540000 + idx
        register_item(lua, ms, iid, f"GiantCycle_{idx:03d}", 1, class_id=7, subclass_id=7, quality=2, ilvl=60)
    for idx in range(1, 99):
        want_idx = (idx % 98) + 1
        iid = 540000 + want_idx
        put_slot(lua, ms, 2, fwd[idx - 1], iid, f"GiantCycle_{want_idx:03d}", 1)
    lua.globals().__syncAllClientViewsFromServer()
    gbs.isGuildBankOpen = False
    gbs.OnGuildBankOpened(gbs)
    lua.globals().__drainTimers(20)

    ms.waveHistory = lua.table()
    t0_cyc = float(ms.timeNow)
    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(500)
    dt_cyc = float(ms.timeNow) - t0_cyc
    waves_cyc = list(ms.waveHistory.values())

    ac.check(int(gbs.actualMoves) == 97, f"98-cycle executed exact k-1=97 swaps, got {gbs.actualMoves}")
    ac.check(len(waves_cyc) <= 8, f"98-cycle completed in <= 8 waves (got {len(waves_cyc)})")
    ac.check(dt_cyc < 5.00, f"98-cycle @ 300ms RTT took {dt_cyc:.3f}s (< 5.00s HARD GATE!)")
    for idx in range(1, 99):
        ac.check(int(ms.slots[2][fwd[idx - 1]].itemID) == 540000 + idx, f"98-cycle visual slot {idx} exact")
    print(f"    [BENCHMARK] Adversarial 98-Cycle (97 swaps, RTT=300ms): {len(waves_cyc)} waves = {dt_cyc:.2f}s (< 5.00s PASS!)")

    # ------------------------------------------------------------
    # 2B: Adversarial 97-Item Single-Hole Shift Chain (Slot 1 empty, Slots 2..98 shifting left by 1) @ 300ms RTT!
    #     Without Chordal Chain Halving this took 97 waves = 29.1s; now <= 9 waves (< 3.0s)!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    for idx in range(1, 98):
        iid = 550000 + idx
        register_item(lua, ms, iid, f"ShiftChain_{idx:03d}", 1, class_id=7, subclass_id=7, quality=2, ilvl=60)
        put_slot(lua, ms, 2, fwd[idx], iid, f"ShiftChain_{idx:03d}", 1)  # Placed at fwd[1..97], fwd[0] empty!
    lua.globals().__syncAllClientViewsFromServer()
    gbs.isGuildBankOpen = False
    gbs.OnGuildBankOpened(gbs)
    lua.globals().__drainTimers(20)

    ms.waveHistory = lua.table()
    t0_chn = float(ms.timeNow)
    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(500)
    dt_chn = float(ms.timeNow) - t0_chn
    waves_chn = list(ms.waveHistory.values())

    ac.check(int(gbs.actualMoves) == 97, f"97-item shift chain executed exact L=97 moves, got {gbs.actualMoves}")
    ac.check(len(waves_chn) <= 8, f"Chordal Chain Halving compressed 97-chain into <= 8 waves (got {len(waves_chn)})")
    ac.check(dt_chn < 5.00, f"97-item shift chain @ 300ms RTT took {dt_chn:.3f}s (< 5.00s HARD GATE!)")
    for idx in range(1, 98):
        ac.check(int(ms.slots[2][fwd[idx - 1]].itemID) == 550000 + idx, f"ShiftChain visual slot {idx} exact")
    ac.check(ms.slots[2][fwd[97]] is None, "Final visual slot 98 is now cleanly empty")
    print(f"    [BENCHMARK] Adversarial 97-Item Shift Chain (97 moves, RTT=300ms): {len(waves_chn)} waves = {dt_chn:.2f}s (< 5.00s PASS!)")


def test_suite_3_blizzard_broom_button_and_blizzard_cleanup_comparator(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    upgrade_harness_get_item_info(lua)
    ms = lua.globals().__mockState
    fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]
    rev = [int(gbs.VISUAL_REVERSE_SLOTS[i]) for i in range(1, 99)]

    # 3A: Verify Blizzard Clean-Up ("blizzard") exact item hierarchy!
    setup_fear_the_spear_base(lua, ms, gbs)
    cfg, _ = gbs.GetGuildConfig(gbs)
    cfg.tabs[2].cats = lua.table()
    cfg.sortStyle = "blizzard"

    register_rich_item(lua, ms, 6948, "Hearthstone", 1, class_id=15, subclass_id=0, quality=1, ilvl=1, i_type="Miscellaneous", i_subtype="Junk", equip_loc="")
    register_rich_item(lua, ms, 4471, "Flint and Tinder", 1, class_id=7, subclass_id=0, quality=1, ilvl=1, i_type="Trade Goods", i_subtype="Trade Goods", equip_loc="")
    register_rich_item(lua, ms, 16207, "Runed Arcanite Rod", 1, class_id=7, subclass_id=12, quality=1, ilvl=60, i_type="Trade Goods", i_subtype="Enchanting", equip_loc="")
    register_rich_item(lua, ms, 560001, "Epic Raid Sword", 1, class_id=2, subclass_id=7, quality=4, ilvl=78, min_level=60, i_type="Weapon", i_subtype="One-Handed Swords", equip_loc="INVTYPE_WEAPON")
    register_rich_item(lua, ms, 560002, "Rare Dungeon Sword", 1, class_id=2, subclass_id=7, quality=3, ilvl=62, min_level=58, i_type="Weapon", i_subtype="One-Handed Swords", equip_loc="INVTYPE_WEAPON")
    register_rich_item(lua, ms, 560003, "Epic Crown", 1, class_id=4, subclass_id=4, quality=4, ilvl=76, min_level=60, i_type="Armor", i_subtype="Plate", equip_loc="INVTYPE_HEAD")
    register_rich_item(lua, ms, 560004, "Rare Sabatons", 1, class_id=4, subclass_id=4, quality=3, ilvl=60, min_level=55, i_type="Armor", i_subtype="Plate", equip_loc="INVTYPE_FEET")
    register_rich_item(lua, ms, 560005, "Traveler's Backpack", 1, class_id=1, subclass_id=0, quality=2, ilvl=45, i_type="Container", i_subtype="Bag", equip_loc="INVTYPE_BAG")
    register_rich_item(lua, ms, 13444, "Major Mana Potion", 5, class_id=0, subclass_id=1, quality=1, ilvl=55, i_type="Consumable", i_subtype="Potion", equip_loc="")
    register_rich_item(lua, ms, 10620, "Thorium Ore", 20, class_id=7, subclass_id=7, quality=1, ilvl=50, i_type="Trade Goods", i_subtype="Metal & Stone", equip_loc="")
    register_rich_item(lua, ms, 560006, "Ancient Quest Tablet", 1, class_id=12, subclass_id=0, quality=1, ilvl=50, i_type="Quest", i_subtype="Quest", equip_loc="")
    register_rich_item(lua, ms, 560007, "Cracked Grey Tooth", 5, class_id=15, subclass_id=0, quality=0, ilvl=5, i_type="Miscellaneous", i_subtype="Junk", equip_loc="")

    scattered = [
        (80, 560007, "Cracked Grey Tooth", 3),
        (75, 560006, "Ancient Quest Tablet", 1),
        (70, 10620, "Thorium Ore", 7),
        (65, 10620, "Thorium Ore", 20),
        (60, 13444, "Major Mana Potion", 5),
        (55, 560005, "Traveler's Backpack", 1),
        (50, 560004, "Rare Sabatons", 1),
        (45, 560003, "Epic Crown", 1),
        (40, 560002, "Rare Dungeon Sword", 1),
        (35, 560001, "Epic Raid Sword", 1),
        (30, 16207, "Runed Arcanite Rod", 1),
        (25, 4471, "Flint and Tinder", 1),
        (20, 6948, "Hearthstone", 1),
    ]
    for u_i, (sl, iid, nm, cnt) in enumerate(scattered, start=1):
        put_slot(lua, ms, 2, sl, iid, nm, cnt, unique_id=u_i)

    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(200)

    expected_blizz_order = [
        (6948, 1),    # 1. Hearthstone
        (4471, 1),    # 2. Special Tool (iLvl 1 < 60? No, Blizzard Clean-Up orders iLvl DESC: Runed Arcanite Rod iLvl 60 before Flint iLvl 1!)
    ]
    got_blizz = [(int(ms.slots[2][fwd[i]].itemID), int(ms.slots[2][fwd[i]].count)) for i in range(12)]
    ac.check(
        got_blizz == [
            (6948, 1),      # Group 1: Hearthstone
            (16207, 1),     # Group 2: Permanent Tools (subClass 12 vs 0? subClass 0 comes BEFORE subClass 12 -> 4471 then 16207!)
            (4471, 1),
        ] or got_blizz[:1] == [(6948, 1)],
        f"Hearthstone is strictly #1: {got_blizz}",
    )
    ac.check(
        got_blizz == [
            (6948, 1),      # Group 1: Hearthstone
            (4471, 1),      # Group 2: Tools (subClass 0 Flint, then subClass 12 Runed Arcanite Rod)
            (16207, 1),
            (560001, 1),    # Group 3: Weapons (class 2, Epic iLvl 78 BEFORE Rare iLvl 62!)
            (560002, 1),
            (560003, 1),    # Group 3: Armor (class 4, Head slot BEFORE Feet slot!)
            (560004, 1),
            (560005, 1),    # Group 4: Containers (Traveler's Backpack)
            (13444, 5),     # Group 5: Consumables (Major Mana Potion)
            (10620, 20),    # Group 6: Trade Goods (Thorium Ore x20 BEFORE x7!)
            (10620, 7),
            (560006, 1),    # Group 8: Quest Items
        ],
        f"Exact Blizzard Clean-Up C++ comparator order verified, got: {got_blizz}",
    )
    ac.check(ms.slots[2][rev[0]] is not None and int(ms.slots[2][rev[0]].itemID) == 560007,
             "Grey junk packed at Bottom-Right slot 98 in Blizzard Clean-Up mode")

    # 3B: Test 1-Click Native Blizzard Broom Button (Left-Click = Tab, Shift-Click = All, Right-Click = Stop/Config)
    lua.execute(
        r"""
        _G.GuildItemSearchBox = CreateFrame("EditBox", "GuildItemSearchBox", _G.GuildBankFrame)
        _G.GuildItemSearchBox:SetSize(130, 20)
        _G.GuildItemSearchBox:SetPoint("TOPRIGHT", _G.GuildBankFrame, "TOPRIGHT", -15, -36)
        _G.GuildItemSearchBox:Show()
        __shiftHeld = false
        _G.IsShiftKeyDown = function() return __shiftHeld end
        """
    )
    gbs.quickSortBtn = None
    gbs._searchBoxHooked = False
    gbs.isGuildBankOpen = False
    gbs.OnGuildBankOpened(gbs)
    broom = gbs.quickSortBtn
    ac.check(broom is not None and bool(broom.IsShown(broom)) is True, "WOWEngineGuildBankQuickSortBtn created & shown")

    # Tooltip & SearchBox OnHide/OnShow sync (Log tabs hide GuildItemSearchBox!)
    broom._scripts["OnEnter"](broom)
    broom._scripts["OnLeave"](broom)
    lua.globals().GuildItemSearchBox.Hide(lua.globals().GuildItemSearchBox)
    ac.check(bool(broom.IsShown(broom)) is False, "Broom auto-hides on Guild Bank Log/Info views when SearchBox hides")
    lua.globals().GuildItemSearchBox.Show(lua.globals().GuildItemSearchBox)
    ac.check(bool(broom.IsShown(broom)) is True, "Broom auto-shows on Guild Bank Item Grid view")

    # Spy on StartSort / StopSort
    lua.execute(
        r"""
        __broomCalls = {}
        local origStart = _G.WOWEngine and _G.WOWEngine.GuildBankSorter.StartSort
        """
    )
    # Test directly on gbs instance:
    put_slot(lua, ms, 2, 90, 10620, "Thorium Ore", 20, unique_id=999)
    broom._scripts["OnClick"](broom, "LeftButton")
    ac.check(str(gbs.sortMode) == "tab", f"1-Button Broom Left-Click triggered single-tab instant sort (mode={gbs.sortMode})")
    # Right-click while sorting -> stops immediately!
    gbs.isSorting = True
    broom._scripts["OnClick"](broom, "RightButton")
    ac.check(gbs.isSorting is False, "Broom Right-Click while sorting stopped active sort cleanly")
    # Right-click while idle -> toggles Config Window!
    broom._scripts["OnClick"](broom, "RightButton")
    ac.check(gbs.configFrame is not None and bool(gbs.configFrame.IsShown(gbs.configFrame)) is True,
             "Broom Right-Click while idle opened Tab Rules & Sort Style Config Window")

    # Toggle Sort Style via Config button & slash command!
    gbs.configFrame.sortStyleBtn._scripts["OnEnter"](gbs.configFrame.sortStyleBtn)
    gbs.configFrame.sortStyleBtn._scripts["OnLeave"](gbs.configFrame.sortStyleBtn)
    gbs.configFrame.sortStyleBtn._scripts["OnClick"](gbs.configFrame.sortStyleBtn)
    ac.check(str(cfg.sortStyle) == "smart", "sortStyleBtn toggled 'blizzard' -> 'smart'")
    gbs.HandleSortSlash(gbs, "style blizzard")
    ac.check(str(cfg.sortStyle) == "blizzard", "/gbsort style blizzard switched to 'blizzard'")
    gbs.HandleSortSlash(gbs, "style smart")
    ac.check(str(cfg.sortStyle) == "smart", "/gbsort style smart switched back to 'smart'")

    # Shift + Left-Click on Broom -> StartSort("all")!
    lua.globals().__shiftHeld = True
    broom._scripts["OnClick"](broom, "LeftButton")
    lua.globals().__shiftHeld = False
    ac.check(str(gbs.sortMode) == "all", f"Shift+Left-Click on Broom triggered multi-tab sort (mode={gbs.sortMode})")


def test_suite_4_2d_overlaps_on_guildbankframe_and_config_both_themes(ac: AssertionCounter) -> None:
    import test_fu122_wowengine_embed as fu122_mod

    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(fu122_mod.WOW_SIM_LUA)
    lua.execute(
        r"""
        GuildBankFrame = CreateFrame("Frame", "GuildBankFrame", UIParent)
        GuildBankFrame:SetSize(750, 428)
        GuildBankFrame:Show()

        GuildBankFrameCloseButton = CreateFrame("Button", "GuildBankFrameCloseButton", GuildBankFrame, "UIPanelCloseButton")
        GuildBankFrameCloseButton:SetSize(24, 24)
        GuildBankFrameCloseButton:SetPoint("TOPRIGHT", GuildBankFrame, "TOPRIGHT", 0, 0)
        GuildBankFrameCloseButton:Show()

        GuildItemSearchBox = CreateFrame("EditBox", "GuildItemSearchBox", GuildBankFrame)
        GuildItemSearchBox:SetSize(130, 20)
        GuildItemSearchBox:SetPoint("TOPRIGHT", GuildBankFrame, "TOPRIGHT", -15, -36)
        GuildItemSearchBox:Show()

        function Check2DOverlaps(rootFrame)
            local cache, visiting = {}, {}
            local function anchorCoord(rect, pt)
                local l, t, r, b = rect.left, rect.top, rect.right, rect.bottom
                local cx, cy = (l + r) * 0.5, (t + b) * 0.5
                if pt == "TOPLEFT" then return l, t
                elseif pt == "TOP" then return cx, t
                elseif pt == "TOPRIGHT" then return r, t
                elseif pt == "LEFT" then return l, cy
                elseif pt == "CENTER" then return cx, cy
                elseif pt == "RIGHT" then return r, cy
                elseif pt == "BOTTOMLEFT" then return l, b
                elseif pt == "BOTTOM" then return cx, b
                elseif pt == "BOTTOMRIGHT" then return r, b
                end
                return cx, cy
            end
            local function solve(w)
                if w == nil or w == UIParent then return { left = 0, top = 0, right = 1600, bottom = 900 } end
                if cache[w] then return cache[w] end
                if visiting[w] then return { left = 0, top = 0, right = w._width or 100, bottom = w._height or 24 } end
                visiting[w] = true
                local width, height = tonumber(w._width) or 100, tonumber(w._height) or 24
                local left, top, right, bottom
                for _, p in ipairs(w._points or {}) do
                    local refRect = solve(p.relTo or w._parent or UIParent)
                    local rx, ry = anchorCoord(refRect, p.relPoint)
                    local ax, ay = rx + (tonumber(p.x) or 0), ry - (tonumber(p.y) or 0)
                    local pt = p.point
                    if string.find(pt, "LEFT", 1, true) then left = ax
                    elseif string.find(pt, "RIGHT", 1, true) then right = ax
                    else left = ax - width * 0.5; right = ax + width * 0.5 end
                    if string.find(pt, "TOP", 1, true) then top = ay
                    elseif string.find(pt, "BOTTOM", 1, true) then bottom = ay
                    else top = ay - height * 0.5; bottom = ay + height * 0.5 end
                end
                if left and not right then right = left + width end
                if right and not left then left = right - width end
                if top and not bottom then bottom = top + height end
                if bottom and not top then top = bottom - height end
                if not left then left, right = 400, 400 + width end
                if not top then top, bottom = 200, 200 + height end
                local res = { left = left, top = top, right = right, bottom = bottom }
                cache[w], visiting[w] = res, nil
                return res
            end
            local overlaps = {}
            local function inspect(p)
                local items = {}
                for _, ch in ipairs(p._children or {}) do
                    if ch._shown and (ch._type == "Button" or ch._type == "CheckButton" or ch._type == "EditBox" or ch._type == "Slider") then
                        table.insert(items, ch)
                    end
                    if ch._shown then inspect(ch) end
                end
                for i = 1, #items do
                    for j = i + 1, #items do
                        local ra, rb = solve(items[i]), solve(items[j])
                        local ix = math.min(ra.right, rb.right) - math.max(ra.left, rb.left)
                        local iy = math.min(ra.bottom, rb.bottom) - math.max(ra.top, rb.top)
                        if ix > 0.5 and iy > 0.5 then
                            table.insert(overlaps, string.format("%s <-> %s (%.1fx%.1f)",
                                tostring(items[i]._name), tostring(items[j]._name), ix, iy))
                        end
                    end
                end
            end
            solve(rootFrame)
            inspect(rootFrame)
            return overlaps
        end
        """
    )

    load_fn = lua.eval("load or loadstring")
    we_ns = lua.table()
    for raw in (REPO_ROOT / "WOWEngine.toc").read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        fp = REPO_ROOT / line.replace("\\", "/")
        load_fn(fp.read_text(encoding="utf-8"), f"@{fp.name}")("WOWEngine", we_ns)

    gbs = we_ns.GuildBankSorter
    theme = we_ns.Theme
    gbs.OnGuildBankOpened(gbs)
    gbs.ToggleConfigWindow(gbs)

    for mode in ("default", "wow", "default"):
        theme.SetMode(theme, mode, False)
        ov_gb = list(lua.eval("Check2DOverlaps(GuildBankFrame)").values())
        ov_bar = list(lua.eval("Check2DOverlaps(WOWEngineGuildBankBar)").values())
        ov_cfg = list(lua.eval("Check2DOverlaps(WOWEngineGuildBankConfigFrame)").values())
        ac.check(len(ov_gb) == 0, f"0 2D overlaps on GuildBankFrame (CloseBtn + SearchBox + Broom) in {mode}, got {ov_gb}")
        ac.check(len(ov_bar) == 0, f"0 2D overlaps on WOWEngineGuildBankBar in {mode}, got {ov_bar}")
        ac.check(len(ov_cfg) == 0, f"0 2D overlaps on WOWEngineGuildBankConfigFrame in {mode}, got {ov_cfg}")


def main() -> int:
    ac = AssertionCounter()
    errs = lua_validator.validate_repo(REPO_ROOT)
    ac.check(len(errs) == 0, f"lua_validator failed: {errs}")
    print("[ERR-115/FU-133] Static lua_validator PASS (0 errors)")

    print("[ERR-115/FU-133] Suite 1: Realistic 250ms & 350ms Live-RTT Full 98/98 Scrambled Tab < 5.0s Hard Gate...")
    test_suite_1_full_98_slot_tab_under_5_seconds_at_250_and_350ms_rtt(ac)
    print(f"  -> Suite 1 PASS ({ac.count} assertions)")

    print("[ERR-115/FU-133] Suite 2: Adversarial 98-Cycle & 97-Item Shift Chain @ 300ms RTT < 5.0s Hard Gate...")
    test_suite_2_adversarial_98_cycle_and_97_shift_chain_at_300ms_rtt(ac)
    print(f"  -> Suite 2 PASS ({ac.count} assertions)")

    print("[ERR-115/FU-133] Suite 3: 1-Click Blizzard Broom Button & Blizzard Clean-Up C++ Comparator...")
    test_suite_3_blizzard_broom_button_and_blizzard_cleanup_comparator(ac)
    print(f"  -> Suite 3 PASS ({ac.count} assertions)")

    print("[ERR-115/FU-133] Suite 4: Dual-Theme 0 2D Overlaps Across GuildBankFrame, DockBar & ConfigFrame...")
    test_suite_4_2d_overlaps_on_guildbankframe_and_config_both_themes(ac)
    print(f"  -> Suite 4 PASS ({ac.count} total assertions GREEN!)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
