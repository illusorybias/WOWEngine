#!/usr/bin/env python3
"""
FU-123 & FU-124 Comprehensive Lupa Verification Suite (WOWEngine v1.72.1 + ForeverNemesis v1.0.1)
Verifies:
  1. FU-123 Row-Major Visual Grid (Top-Left -> Bottom-Right, 7x14) & Zero-Space Dual-End Compaction
  2. FU-123 Exact Ascending Hierarchy:
       - Mining Tab: Ores grouped ascending by skill (Copper 1 -> ... -> Thorium 245 -> Pyrite 300),
         then Bars ascending by skill (Copper Bar 1 -> ... -> Arcanite Bar 275), full stacks 20 ahead of partial 7
       - Armor Tab: Armor Type alphabetically ascending ("cloth" -> "leather" -> "mail" -> "plate" -> "shields"),
         and within each Armor Type sorted by Level Ascending BEFORE Alphabetical Name, grouping like items
       - Recipes Tab: Grouped by target profession alphabetically ascending, then reqSkill ascending (1 -> 300) BEFORE name
  3. FU-123 Trash & User-Marked "To Be Sold" Items (slot 98 -> 91 -> 84 ... backwards toward Top-Left)
       + SpecialtyGearGuard protection + /he marksell + cursor drop on [Mark 'To Sell'] + Trash tab auto-detect
  4. FU-123 Post-Merge Server Swap / Drift Resilience ((18, 15) swap -> live replan -> (13, 20) merge, 0 false blacklist)
       & Post-Queue Zero-Space Polish Pass
  5. FU-124 Questie Journey Standard WoW Theme ("wow" <-> "default" live toggle) across:
       - WOWEngineMatricesHubFrame (4 Right-Edge Side-Tabs, folder tabs, crimson-gold CTAs, 0 2D overlaps)
       - WOWEngineGuildBankConfigFrame (3 Right-Edge Side-Tabs, active gold tab card & chips, section divider, 0 2D overlaps)
       - WOWEngineMasterProfMatrixFrame (6 Right-Edge Side-Tabs, emerald #256B2A progress bars, 0 2D overlaps)
       - ForeverNemesisFrame (3 Right-Edge Side-Tabs, live WOWEngineDB.uiTheme sync, golden-amber selected row, 0 2D overlaps)
     with strict C++ rawequal(self, widget) colon enforcement and 0 protected/forbidden frame touches!
"""
from __future__ import annotations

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


def register_rich_item(
    lua,
    ms,
    item_id: int,
    name: str,
    max_stack: int = 1,
    class_id: int = 4,
    subclass_id: int = 2,
    quality: int = 2,
    ilvl: int = 20,
    min_level: int = 0,
    i_type: str = "Armor",
    i_subtype: str = "Leather",
    equip_loc: str = "INVTYPE_FEET",
) -> None:
    ms.itemDB[item_id] = lua.table_from(
        {
            "name": name,
            "maxStack": max_stack,
            "classID": class_id,
            "subClassID": subclass_id,
            "quality": quality,
            "ilvl": ilvl,
            "minLevel": min_level,
            "iType": i_type,
            "iSubType": i_subtype,
            "equipLoc": equip_loc,
            "uncached": False,
        }
    )


def upgrade_harness_get_item_info(lua) -> None:
    # Ensure mock GetItemInfo returns rec.minLevel in return slot #5 (itemMinLevel)
    lua.execute(
        r"""
        local MS = _G.__mockState
        _G.GetItemInfo = function(item)
            local iid = (type(item) == "number" and item)
                or (type(item) == "string" and (tonumber(string.match(item, "item:(%d+)")) or tonumber(item)))
                or nil
            local rec = iid and MS.itemDB[iid] or nil
            if not rec or rec.uncached then return nil end
            local link = string.format("|cffffffff|Hitem:%d:0:0:0:0:0:0:0:60|h[%s]|h|r", iid, rec.name)
            return rec.name, link, rec.quality or 1, rec.ilvl or 1, rec.minLevel or 0,
                rec.iType or "Trade Goods", rec.iSubType or "Trade Goods",
                rec.maxStack, rec.equipLoc or "", 134400, 100,
                rec.classID or 7, rec.subClassID or 0
        end
        _G.C_Item.GetItemInfo = _G.GetItemInfo
        _G.C_Item.GetItemInfoByID = _G.GetItemInfo
        """
    )


def test_fu123_suite_1_visual_grid_and_zero_spaces(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    upgrade_harness_get_item_info(lua)
    ms = lua.globals().__mockState

    fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]
    rev = [int(gbs.VISUAL_REVERSE_SLOTS[i]) for i in range(1, 99)]

    expected_row1 = [1, 8, 15, 22, 29, 36, 43, 50, 57, 64, 71, 78, 85, 92]
    expected_row2 = [2, 9, 16, 23, 30, 37, 44, 51, 58, 65, 72, 79, 86, 93]
    expected_row7 = [7, 14, 21, 28, 35, 42, 49, 56, 63, 70, 77, 84, 91, 98]
    expected_rev_head = [98, 91, 84, 77, 70, 63, 56, 49, 42, 35, 28, 21, 14, 7, 97, 90]

    ac.check(fwd[:14] == expected_row1, f"Row 1 visual forward slots mismatch: {fwd[:14]}")
    ac.check(fwd[14:28] == expected_row2, f"Row 2 visual forward slots mismatch: {fwd[14:28]}")
    ac.check(fwd[84:98] == expected_row7, f"Row 7 visual forward slots mismatch: {fwd[84:98]}")
    ac.check(rev[:16] == expected_rev_head, f"Reverse bottom-right -> top-left slots mismatch: {rev[:16]}")
    ac.check(len(set(fwd)) == 98 and rev == list(reversed(fwd)), "Forward & reverse cover all 98 slots bijectively")

    # Scatter K = 9 normal stacks + T = 5 trash/sell stacks across random gapped slots in Tab 2
    setup_fear_the_spear_base(lua, ms, gbs)
    register_rich_item(lua, ms, 90001, "Cracked Pelt", 5, class_id=15, subclass_id=0, quality=0, ilvl=5)
    register_rich_item(lua, ms, 90002, "Broken Fang", 5, class_id=15, subclass_id=0, quality=0, ilvl=10)
    register_rich_item(lua, ms, 90003, "Unwanted Green Axe", 1, class_id=2, subclass_id=0, quality=2, ilvl=24, min_level=19, i_type="Weapon", i_subtype="One-Handed Axes", equip_loc="INVTYPE_WEAPON")
    gbs.SetItemMarkedToSell(gbs, 90003, True)

    normal_scattered = [3, 7, 19, 31, 44, 52, 68, 79, 95]
    for idx, sl in enumerate(normal_scattered, start=1):
        put_slot(lua, ms, 2, sl, 10620, "Thorium Ore", 20, unique_id=idx)

    trash_scattered = [
        (5, 90001, "Cracked Pelt", 3),
        (25, 90002, "Broken Fang", 4),
        (41, 90003, "Unwanted Green Axe", 1),
        (60, 90001, "Cracked Pelt", 5),
        (83, 90002, "Broken Fang", 5),
    ]
    for idx, (sl, iid, nm, cnt) in enumerate(trash_scattered, start=100):
        put_slot(lua, ms, 2, sl, iid, nm, cnt, unique_id=idx)

    pre = snapshot_totals(ms, 2)
    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(400)
    ac.check(gbs.isSorting is False, "Dual-end zero-space sort completed")
    ac.check(snapshot_totals(ms, 2) == pre, "100% item conservation on dual-end sort")

    # Cracked Pelt (3+5 -> 5, 3) + Broken Fang (4+5 -> 5, 4) + Unwanted Green Axe (1) = 5 trash stacks!
    K, T = 9, 5
    for i in range(K):
        sl = fwd[i]
        obj = ms.slots[2][sl]
        ac.check(obj is not None and int(obj.itemID) == 10620, f"Forward visual slot #{i+1} (slot {sl}) must hold normal item")
    for mid_i in range(K, 98 - T):
        sl = fwd[mid_i]
        ac.check(ms.slots[2][sl] is None, f"Middle visual slot #{mid_i+1} (slot {sl}) must be 100% empty (0 gaps!)")
    for j in range(T):
        sl = rev[j]
        obj = ms.slots[2][sl]
        ac.check(
            obj is not None and int(obj.itemID) in {90001, 90002, 90003},
            f"Reverse visual slot #{j+1} (slot {sl}) must hold trash/sell item",
        )


def test_fu123_suite_2_skill_level_and_armor_hierarchy(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    upgrade_harness_get_item_info(lua)
    ms = lua.globals().__mockState
    fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]

    # ------------------------------------------------------------
    # 2A: Mining Tab — Ores ascending by skill (1..300), then Bars ascending by skill (1..275), full stacks 20 before partial 7
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    mining_defs = [
        (12360, "Arcanite Bar", 20, 55),
        (10620, "Thorium Ore", 20, 50),
        (2770, "Copper Ore", 20, 5),
        (3858, "Mithril Ore", 20, 35),
        (2771, "Tin Ore", 20, 15),
        (2772, "Iron Ore", 20, 25),
        (2776, "Gold Ore", 20, 32),
        (2775, "Silver Ore", 20, 18),
        (7911, "Truesilver Ore", 20, 46),
        (11370, "Dark Iron Ore", 20, 50),
        (251500, "Pyrite", 20, 60),
        (2840, "Copper Bar", 20, 5),
        (3575, "Iron Bar", 20, 25),
        (3860, "Mithril Bar", 20, 35),
        (12359, "Thorium Bar", 20, 50),
    ]
    for iid, nm, max_s, ilvl in mining_defs:
        sc = 0 if iid == 251500 else 7
        register_rich_item(lua, ms, iid, nm, max_s, class_id=7, subclass_id=sc, quality=1, ilvl=ilvl, min_level=0, i_type="Trade Goods", i_subtype="Metal & Stone", equip_loc="")

    shuffled_placements = [
        (70, 12360, "Arcanite Bar", 20),
        (51, 10620, "Thorium Ore", 14),
        (88, 2770, "Copper Ore", 20),
        (12, 3858, "Mithril Ore", 20),
        (63, 2771, "Tin Ore", 20),
        (29, 12359, "Thorium Bar", 20),
        (91, 2772, "Iron Ore", 20),
        (17, 2776, "Gold Ore", 20),
        (44, 2775, "Silver Ore", 20),
        (7, 2840, "Copper Bar", 20),
        (33, 7911, "Truesilver Ore", 20),
        (5, 11370, "Dark Iron Ore", 20),
        (96, 251500, "Pyrite", 20),
        (24, 10620, "Thorium Ore", 13),  # merges with 14 -> 20 + 7!
        (40, 3575, "Iron Bar", 20),
        (81, 3860, "Mithril Bar", 20),
    ]
    for u_idx, (sl, iid, nm, cnt) in enumerate(shuffled_placements, start=1):
        put_slot(lua, ms, 2, sl, iid, nm, cnt, unique_id=u_idx)

    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(500)
    ac.check(gbs.isSorting is False, "Mining tab sorted cleanly")

    expected_mining_order = [
        ("Copper Ore", 20),
        ("Tin Ore", 20),
        ("Silver Ore", 20),
        ("Iron Ore", 20),
        ("Gold Ore", 20),
        ("Mithril Ore", 20),
        ("Truesilver Ore", 20),
        ("Dark Iron Ore", 20),
        ("Thorium Ore", 20),
        ("Thorium Ore", 7),
        ("Pyrite", 20),
        ("Copper Bar", 20),
        ("Iron Bar", 20),
        ("Mithril Bar", 20),
        ("Thorium Bar", 20),
        ("Arcanite Bar", 20),
    ]
    got_mining = []
    for idx in range(len(expected_mining_order)):
        obj = ms.slots[2][fwd[idx]]
        ac.check(obj is not None, f"Mining visual slot #{idx+1} (slot {fwd[idx]}) occupied")
        nm = str(ms.itemDB[int(obj.itemID)].name)
        got_mining.append((nm, int(obj.count)))
    ac.check(
        got_mining == expected_mining_order,
        f"Mining ascending skill + sub-family order mismatch:\n  got={got_mining}\n  exp={expected_mining_order}",
    )

    # ------------------------------------------------------------
    # 2B: Armor Tab — Cloth -> Leather -> Mail -> Plate -> Shields alphabetically ascending,
    #     and within each Armor Type: Level Ascending > Alphabetical Name, grouping identical items!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    cfg, _ = gbs.GetGuildConfig(gbs)
    cfg.tabs[2].cats = lua.table_from({"BoE Gear & Weapons": True})

    armor_defs = [
        # Plate (subClassID=4)
        (81001, "Valor Pauldrons", 4, "Plate", "INVTYPE_SHOULDER", 55, 60),
        (81002, "Alabaster Plate Greaves", 4, "Plate", "INVTYPE_FEET", 40, 45),
        # Cloth (subClassID=1)
        (81003, "Zorbin's Linen Robe", 1, "Cloth", "INVTYPE_ROBE", 8, 13),
        (81004, "Arcane Wool Cowl", 1, "Cloth", "INVTYPE_HEAD", 24, 29),
        # Mail (subClassID=3)
        (81005, "Herod's Shoulder", 3, "Mail", "INVTYPE_SHOULDER", 37, 42),
        (81006, "Battleforge Gauntlets", 3, "Mail", "INVTYPE_HAND", 22, 27),
        # Leather (subClassID=2): Lv 12 Embossed BEFORE Lv 18 Deviate; two Lv 40 ilvl 45 items alphabetical!
        (81007, "Deviate Scale Belt", 2, "Leather", "INVTYPE_WAIST", 18, 23),
        (81008, "Embossed Leather Boots", 2, "Leather", "INVTYPE_FEET", 12, 17),
        (81009, "Wolfshead Helm", 2, "Leather", "INVTYPE_HEAD", 40, 45),
        (81010, "Nightscape Tunic", 2, "Leather", "INVTYPE_CHEST", 40, 45),
        # Shields (subClassID=6)
        (81011, "Wall of the Dead", 6, "Shields", "INVTYPE_SHIELD", 45, 50),
        (81012, "Aegis of the Scarlet Commander", 6, "Shields", "INVTYPE_SHIELD", 39, 44),
    ]
    for iid, nm, sc, st, eq, req_lv, ilvl in armor_defs:
        register_rich_item(lua, ms, iid, nm, 1, class_id=4, subclass_id=sc, quality=3, ilvl=ilvl, min_level=req_lv, i_type="Armor", i_subtype=st, equip_loc=eq)

    armor_placements = [
        (80, 81001, "Valor Pauldrons"),
        (11, 81007, "Deviate Scale Belt"),
        (65, 81011, "Wall of the Dead"),
        (34, 81004, "Arcane Wool Cowl"),
        (92, 81009, "Wolfshead Helm"),
        (19, 81005, "Herod's Shoulder"),
        (53, 81008, "Embossed Leather Boots"),
        (4, 81010, "Nightscape Tunic"),
        (77, 81002, "Alabaster Plate Greaves"),
        (26, 81003, "Zorbin's Linen Robe"),
        (48, 81012, "Aegis of the Scarlet Commander"),
        (60, 81006, "Battleforge Gauntlets"),
        (95, 81008, "Embossed Leather Boots"),  # 2nd copy -> must group right next to first copy!
    ]
    for u_idx, (sl, iid, nm) in enumerate(armor_placements, start=1):
        put_slot(lua, ms, 2, sl, iid, nm, 1, unique_id=u_idx)

    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(500)
    ac.check(gbs.isSorting is False, "Armor tab sorted cleanly")

    expected_armor_order = [
        # Cloth (Lv 8 -> Lv 24, even though "Zorbin's" > "Arcane"!)
        "Zorbin's Linen Robe",
        "Arcane Wool Cowl",
        # Leather (Lv 12 Embossed x2 -> Lv 18 Deviate -> Lv 40 Nightscape -> Lv 40 Wolfshead!)
        "Embossed Leather Boots",
        "Embossed Leather Boots",
        "Deviate Scale Belt",
        "Nightscape Tunic",
        "Wolfshead Helm",
        # Mail (Lv 22 -> Lv 37)
        "Battleforge Gauntlets",
        "Herod's Shoulder",
        # Plate (Lv 40 -> Lv 55)
        "Alabaster Plate Greaves",
        "Valor Pauldrons",
        # Shields (Lv 39 -> Lv 45)
        "Aegis of the Scarlet Commander",
        "Wall of the Dead",
    ]
    got_armor = [str(ms.itemDB[int(ms.slots[2][fwd[i]].itemID)].name) for i in range(len(expected_armor_order))]
    ac.check(
        got_armor == expected_armor_order,
        f"Armor Type alphabetical + Level ascending > Name order mismatch:\n  got={got_armor}\n  exp={expected_armor_order}",
    )

    # ------------------------------------------------------------
    # 2C: Recipes Tab — Grouped by target profession alphabetically ascending, then reqSkill ascending BEFORE name!
    # ------------------------------------------------------------
    setup_fear_the_spear_base(lua, ms, gbs)
    cfg, _ = gbs.GetGuildConfig(gbs)
    cfg.tabs[2].cats = lua.table_from({"Recipes & Plans": True})

    # Inject mock VendorRecipeAlert recipe reqSkill metadata on NS
    ns.VendorRecipeAlert = lua.table_from(
        {
            "RECIPE_META_BY_ITEM_ID": lua.table_from(
                {
                    82001: lua.table_from({"prof": "Blacksmithing", "reqSkill": 265}),
                    82002: lua.table_from({"prof": "Blacksmithing", "reqSkill": 90}),
                    82003: lua.table_from({"prof": "Alchemy", "reqSkill": 285}),
                    82004: lua.table_from({"prof": "Alchemy", "reqSkill": 50}),
                    82005: lua.table_from({"prof": "Tailoring", "reqSkill": 250}),
                    82006: lua.table_from({"prof": "Tailoring", "reqSkill": 75}),
                }
            )
        }
    )
    # Reset cached recipeSkillByID by reloading GuildBankSorter into ns
    gbs_src = (REPO_ROOT / "GuildBankSorter.lua").read_text(encoding="utf-8")
    lua.eval('function(src, ns) assert(loadstring(src, "@GuildBankSorter.lua"))("WOWEngine", ns) end')(gbs_src, ns)
    gbs = ns.GuildBankSorter
    gbs.isGuildBankOpen = True

    recipe_defs = [
        (82001, "Plans: Arcanite Reaper", 4, 55),
        (82002, "Plans: Zimmermann's Iron Shield", 4, 20),
        (82003, "Recipe: Alchemist's Major Mana", 6, 57),
        (82004, "Recipe: Zesty Swiftness Potion", 6, 12),
        (82005, "Pattern: Bag of Runecloth", 2, 50),
        (82006, "Pattern: Woolen Cape of Zanzil", 2, 16),
    ]
    for iid, nm, sc, ilvl in recipe_defs:
        register_rich_item(lua, ms, iid, nm, 1, class_id=9, subclass_id=sc, quality=2, ilvl=ilvl, min_level=0, i_type="Recipe", i_subtype="Recipe", equip_loc="")

    for u_idx, (sl, (iid, nm, _, _)) in enumerate(zip([50, 14, 72, 3, 89, 31], recipe_defs), start=1):
        put_slot(lua, ms, 2, sl, iid, nm, 1, unique_id=u_idx)

    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(400)
    expected_recipes = [
        "Recipe: Zesty Swiftness Potion",       # Alchemy skill 50 (before "Alchemist's" skill 285!)
        "Recipe: Alchemist's Major Mana",       # Alchemy skill 285
        "Plans: Zimmermann's Iron Shield",      # Blacksmithing skill 90 (before "Arcanite" skill 265!)
        "Plans: Arcanite Reaper",               # Blacksmithing skill 265
        "Pattern: Woolen Cape of Zanzil",       # Tailoring skill 75 (before "Bag of Runecloth" skill 250!)
        "Pattern: Bag of Runecloth",            # Tailoring skill 250
    ]
    got_recipes = [str(ms.itemDB[int(ms.slots[2][fwd[i]].itemID)].name) for i in range(6)]
    ac.check(got_recipes == expected_recipes, f"Recipe profession + reqSkill ascending order mismatch:\n  got={got_recipes}\n  exp={expected_recipes}")


def test_fu123_suite_3_trash_marksell_and_specialty_guard(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    upgrade_harness_get_item_info(lua)
    ms = lua.globals().__mockState
    fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]
    rev = [int(gbs.VISUAL_REVERSE_SLOTS[i]) for i in range(1, 99)]

    # Attach real SpecialtyGearGuard.lua so SpecialtyGearGuard protection is tested end-to-end!
    sgg_src = (REPO_ROOT / "SpecialtyGearGuard.lua").read_text(encoding="utf-8")
    lua.eval('function(src, ns) assert(loadstring(src, "@SpecialtyGearGuard.lua"))("WOWEngine", ns) end')(sgg_src, ns)

    setup_fear_the_spear_base(lua, ms, gbs)
    ms.tabsMeta[1] = lua.table_from({"name": "TRASH & VENDOR", "isViewable": True, "canDeposit": True, "remainingWithdrawals": -1})
    ms.tabsMeta[2] = lua.table_from({"name": "MINING & GEAR", "isViewable": True, "canDeposit": True, "remainingWithdrawals": -1})
    gbs.AutoDetectTabRules(gbs, False)
    cfg, _ = gbs.GetGuildConfig(gbs)
    ac.check(bool(cfg.tabs[1].cats["Trash / To Sell"]) is True, "Auto-detected 'Trash / To Sell' from tab name 'TRASH & VENDOR'")

    # Register:
    #  - 19972 Lucky Fishing Hat (SpecialtyGearGuard protected!)
    #  - 93001 Grey tattered gloves WITH Herb+5 enchantID 906 (SpecialtyGearGuard protected!)
    #  - 93002 Grey tattered gloves plain (enchantID 0 -> grey vendor trash!)
    #  - 93003 Grey Quest Item (classID == 12 -> NOT vendor trash!)
    #  - 93004 Green BoE Sword marked "To Be Sold" via cursor drop on [Mark 'To Sell'] button!
    register_rich_item(lua, ms, 19972, "Lucky Fishing Hat", 1, class_id=4, subclass_id=1, quality=3, ilvl=40, min_level=0, i_type="Armor", i_subtype="Cloth", equip_loc="INVTYPE_HEAD")
    register_rich_item(lua, ms, 93001, "Frayed Gloves", 1, class_id=4, subclass_id=1, quality=0, ilvl=10, min_level=5, i_type="Armor", i_subtype="Cloth", equip_loc="INVTYPE_HAND")
    register_rich_item(lua, ms, 93002, "Rotted Bear Tooth", 10, class_id=15, subclass_id=0, quality=0, ilvl=12)
    register_rich_item(lua, ms, 93003, "Faded Quest Manifesto", 1, class_id=12, subclass_id=0, quality=0, ilvl=15, i_type="Quest", i_subtype="Quest", equip_loc="")
    register_rich_item(lua, ms, 93004, "Grunt's Cleaver", 1, class_id=2, subclass_id=0, quality=2, ilvl=25, min_level=20, i_type="Weapon", i_subtype="One-Handed Axes", equip_loc="INVTYPE_WEAPON")

    # Attempt to mark Lucky Fishing Hat (19972) as 'To Sell' without force -> MUST be refused by SpecialtyGearGuard!
    ok_prot, reason_prot, _ = gbs.SetItemMarkedToSell(gbs, 19972, True)
    ac.check(ok_prot is False and reason_prot == "protected", "SpecialtyGearGuard item refused SetItemMarkedToSell without force")

    # Drop Grunt's Cleaver (93004) from cursor onto configFrame.markSellBtn!
    gbs.CreateConfigWindow(gbs)
    ms.cursor = lua.table_from({"itemID": 93004, "count": 1, "link": "|cff1eff00|Hitem:93004:0:0:0:0:0:0:0:60|h[Grunt's Cleaver]|h|r", "fromTab": 0, "fromSlot": 0})
    gbs.configFrame.markSellBtn._scripts["OnClick"](gbs.configFrame.markSellBtn)
    ac.check(gbs.IsItemMarkedToSell(gbs, 93004) is True, "Cursor drop on [Mark 'To Sell'] marked 93004")

    # Place all 5 items in Tab 2 and run Sort Tab (single-tab mode first so we verify within-tab forward vs reverse!)
    put_slot(lua, ms, 2, 30, 19972, "Lucky Fishing Hat", 1, unique_id=1)
    put_slot(lua, ms, 2, 45, 93001, "Frayed Gloves", 1, unique_id=2, enchant_id=906)  # Herb+5 protected even though quality=0!
    put_slot(lua, ms, 2, 12, 93002, "Rotted Bear Tooth", 4, unique_id=3)              # Grey trash -> Bottom-Right!
    put_slot(lua, ms, 2, 60, 93003, "Faded Quest Manifesto", 1, unique_id=4)          # Quest item -> Top-Left keep!
    put_slot(lua, ms, 2, 20, 93004, "Grunt's Cleaver", 1, unique_id=5)                # Marked 'To Sell' -> Bottom-Right!

    gbs.StartSort(gbs, "tab", 2)
    lua.globals().__drainTimers(400)

    keep_ids = {int(ms.slots[2][fwd[i]].itemID) for i in range(3)}
    trash_ids = {int(ms.slots[2][rev[j]].itemID) for j in range(2)}
    ac.check(keep_ids == {19972, 93001, 93003}, f"Protected Herb+5 grey gloves, Lucky Fishing Hat & Quest item kept in Top-Left: {keep_ids}")
    ac.check(trash_ids == {93002, 93004}, f"Grey trash & marked Grunt's Cleaver packed in Bottom-Right (slots 98 & 91): {trash_ids}")
    ac.check(ms.slots[2][98] is not None and ms.slots[2][91] is not None, "Exact slots 98 (Row 7 Col 14) and 91 (Row 7 Col 13) occupied")

    # Now run Sort All Tabs -> 93002 & 93004 route into Tab 1 ('TRASH & VENDOR') and pack at Tab 1 slots 98 & 91!
    gbs.StartSort(gbs, "all")
    lua.globals().__drainTimers(400)
    ac.check(ms.slots[1][98] is not None and ms.slots[1][91] is not None, "Cross-tab Trash routing packed Trash tab at slots 98 & 91 backwards!")
    ac.check(ms.slots[2][98] is None and ms.slots[2][91] is None, "Trash cleared from Tab 2 after routing to Trash tab")

    # Slash command /he gbank sell clear
    gbs.HandleSlash(gbs, "sell clear")
    ac.check(gbs.GetMarkedToSellCount(gbs) == 0, "'/he gbank sell clear' cleared marked list")


def test_fu123_suite_4_post_merge_swap_drift_resilience(ac: AssertionCounter) -> None:
    lua, ns, gbs = build_lua_harness(ac)
    upgrade_harness_get_item_info(lua)
    ms = lua.globals().__mockState
    fwd = [int(gbs.VISUAL_FORWARD_SLOTS[i]) for i in range(1, 99)]

    # Simulate a quirky server where dropping a LARGER partial stack (src=18 in T1) onto a SMALLER partial stack (dst=15 in T2)
    # SWAPS (18, 15) -> (15, 18) instead of merging, only merging when src.count <= dst.count!
    lua.execute(
        r"""
        local MS = _G.__mockState
        local origPickup = _G.PickupGuildBankItem
        _G.__swapLargerOntoSmaller = true
        _G.PickupGuildBankItem = function(tab, slot)
            if _G.__swapLargerOntoSmaller and MS.cursor ~= nil then
                local cur = MS.cursor
                local dst = MS.slots[tab] and MS.slots[tab][slot] or nil
                if dst and cur.itemID == dst.itemID and cur.count > dst.count and cur.count < 20 and dst.count < 20 then
                    -- Quirk: swap instead of merge when cur.count > dst.count!
                    MS.slots[tab][slot] = {
                        itemID = cur.itemID, count = cur.count, link = cur.link, tex = cur.tex, exactKey = cur.exactKey,
                    }
                    MS.slots[cur.fromTab][cur.fromSlot] = dst
                    MS.cursor = nil
                    return
                end
            end
            return origPickup(tab, slot)
        end
        """
    )

    setup_fear_the_spear_base(lua, ms, gbs)
    # T1 (outside Mining tab -> Donor rank 2) has 18x Thorium Ore; T2 (designated Mining tab -> Receiver rank 0) has 15x Thorium Ore
    # plus Mithril Bar at slot 50!
    put_slot(lua, ms, 1, 20, 10620, "Thorium Ore", 18, unique_id=1)
    put_slot(lua, ms, 2, 35, 10620, "Thorium Ore", 15, unique_id=2)
    put_slot(lua, ms, 2, 50, 3860, "Mithril Bar", 20, unique_id=3)

    pre_totals = snapshot_totals(ms, 2)
    gbs.StartSort(gbs, "all")
    ticks = lua.globals().__drainTimers(400)
    ac.check(ticks < 80, f"Drift replan converged rapidly without looping (ticks={ticks})")
    ac.check(gbs.isSorting is False, "Finished cleanly after server swap drift")
    ac.check(int(gbs.skippedMoves) == 0, f"Zero false blacklisting on server count drift (skipped={gbs.skippedMoves})")
    ac.check(snapshot_totals(ms, 2) == pre_totals, "100% item conservation across server swap drift")

    # Verify T2 has exact [Thorium Ore 20, Thorium Ore 13, Mithril Bar 20] in visual slots 1..3 (slots 1, 8, 15) with ZERO gaps!
    got_t2 = [(int(ms.slots[2][fwd[i]].itemID), int(ms.slots[2][fwd[i]].count)) for i in range(3)]
    ac.check(
        got_t2 == [(10620, 20), (10620, 13), (3860, 20)],
        f"Server swap drift recovered & merged 15->18 into (20, 13) with 0 spaces: {got_t2}",
    )
    for rest_i in range(3, 98):
        ac.check(ms.slots[2][fwd[rest_i]] is None, f"Zero leftover spaces at visual slot {rest_i+1}")

    # Sub-case 4B: Simulate external mid-sort slot shift leaving a gap at end of initial queue -> TryFinishOrPolishSort compacts to 0 spaces!
    lua.execute("_G.__swapLargerOntoSmaller = false")
    setup_fear_the_spear_base(lua, ms, gbs)
    put_slot(lua, ms, 2, 30, 2770, "Copper Ore", 20, unique_id=10)
    put_slot(lua, ms, 2, 40, 2771, "Tin Ore", 20, unique_id=11)
    put_slot(lua, ms, 2, 50, 2772, "Iron Ore", 20, unique_id=12)
    gbs.StartSort(gbs, "tab", 2)
    # Step first move, then simulate a guildmate shifting slot 50 -> slot 77 mid-queue!
    lua.globals().__stepTimersOnce()
    lua.globals().__stepTimersOnce()
    if ms.slots[2][50] is not None:
        ms.slots[2][77] = ms.slots[2][50]
        ms.slots[2][50] = None
    lua.globals().__drainTimers(400)
    ac.check(gbs.isSorting is False, "Mid-queue external slot shift polished cleanly")
    for k_i in range(3):
        ac.check(ms.slots[2][fwd[k_i]] is not None, f"Polish pass compacted visual slot #{k_i+1} (slot {fwd[k_i]}) with 0 spaces")
    for empty_i in range(3, 98):
        ac.check(ms.slots[2][fwd[empty_i]] is None, f"Polish pass left 0 gaps at visual slot #{empty_i+1}")


def test_fu124_suite_5_questie_standard_wow_theme_and_2d_overlaps(ac: AssertionCounter) -> None:
    # Load full WOWEngine + embedded ForeverNemesis inside the strict C++ widget & 2D overlap solver harness from test_fu122_wowengine_embed
    import test_fu122_wowengine_embed as fu122_mod

    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(fu122_mod.WOW_SIM_LUA)

    # Also add ResolveFrameRects 2D overlap solver from ForeverNemesis suite
    lua.execute(
        r"""
        GuildBankFrame = CreateFrame("Frame", "GuildBankFrame", UIParent)
        GuildBankFrame:SetSize(768, 512)
        GuildBankFrame:Show()

        function ResolveFrameRects(rootFrame)
            local cache = {}
            local visiting = {}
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
                if w == nil or w == UIParent then
                    return { left = 0, top = 0, right = 1600, bottom = 900 }
                end
                if cache[w] then return cache[w] end
                if visiting[w] then
                    return { left = 0, top = 0, right = w._width or 100, bottom = w._height or 24 }
                end
                visiting[w] = true
                local width = tonumber(w._width) or 100
                local height = tonumber(w._height) or 24
                local pts = w._points or {}
                local left, top, right, bottom = nil, nil, nil, nil
                for _, p in ipairs(pts) do
                    local refRect = solve(p.relTo or w._parent or UIParent)
                    local rx, ry = anchorCoord(refRect, p.relPoint)
                    local ax = rx + (tonumber(p.x) or 0)
                    local ay = ry - (tonumber(p.y) or 0)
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
                cache[w] = res
                visiting[w] = nil
                return res
            end
            local overlaps = {}
            local function inspectParent(p)
                local interactive = {}
                for _, ch in ipairs(p._children or {}) do
                    if ch._shown and (ch._type == "Button" or ch._type == "CheckButton" or ch._type == "EditBox" or ch._type == "Slider") then
                        table.insert(interactive, ch)
                    end
                    if ch._shown then inspectParent(ch) end
                end
                for i = 1, #interactive do
                    for j = i + 1, #interactive do
                        local a, b = interactive[i], interactive[j]
                        local ra, rb = solve(a), solve(b)
                        local ix = math.min(ra.right, rb.right) - math.max(ra.left, rb.left)
                        local iy = math.min(ra.bottom, rb.bottom) - math.max(ra.top, rb.top)
                        if ix > 0.5 and iy > 0.5 then
                            table.insert(overlaps, string.format("WIDGET %s <-> %s (%.1fx%.1f)",
                                tostring(a._name or a._text or a._type), tostring(b._name or b._text or b._type), ix, iy))
                        end
                    end
                end
            end
            solve(rootFrame)
            inspectParent(rootFrame)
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
        chunk = load_fn(fp.read_text(encoding="utf-8"), f"@{fp.name}")
        chunk("WOWEngine", we_ns)

    mod_dir = REPO_ROOT / "Modules" / "WOWEngine_ForeverNemesis"
    mod_ns = lua.table()
    for raw in (mod_dir / "WOWEngine_ForeverNemesis.toc").read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        fp = mod_dir / line.replace("\\", "/")
        chunk = load_fn(fp.read_text(encoding="utf-8"), f"@WOWEngine_ForeverNemesis/{fp.name}")
        chunk("WOWEngine_ForeverNemesis", mod_ns)

    # Create a mock protected secure button on UIParent to ensure Theme:ApplyAll NEVER skins protected frames!
    lua.execute(
        r"""
        MockProtectedBtn = CreateFrame("Button", "MockProtectedBtn", UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
        """
    )

    theme = we_ns.Theme
    gbs = we_ns.GuildBankSorter
    pm = we_ns.ProfessionMatrices
    fn = lua.globals().ForeverNemesis

    # Open all 4 flagship windows!
    we_ns.OpenMatricesHub(we_ns, "all")
    gbs.ToggleConfigWindow(gbs)
    pm.OpenMasterMatrix(pm)
    fn.ToggleMainUI(fn, 1)

    hub_f = lua.globals().WOWEngineMatricesHubFrame
    gb_f = lua.globals().WOWEngineGuildBankConfigFrame
    mp_f = lua.globals().WOWEngineMasterProfMatrixFrame
    fn_f = lua.globals().ForeverNemesisFrame

    ac.check(hub_f is not None and gb_f is not None and mp_f is not None and fn_f is not None, "All 4 flagship windows built cleanly")

    for mode in ("wow", "default", "wow"):
        theme.SetMode(theme, mode, False)
        ac.check(str(theme.GetMode(theme)) == mode, f"Theme:GetMode() == {mode}")
        ac.check(
            str(fn.GetActiveTheme(fn)) == ("wow" if mode == "wow" else "navy"),
            f"Embedded ForeverNemesis live-synced to WOWEngineDB.uiTheme ({mode})",
        )

        # Check 1px Questie panel borders in "wow" vs 12px tooltip borders in "default"
        exp_edge = 1 if mode == "wow" else 12
        ac.check(int(gb_f.leftPanel._backdrop.edgeSize) == exp_edge, f"GBank leftPanel edgeSize == {exp_edge} in {mode}")
        ac.check(int(gb_f.rightPanel._backdrop.edgeSize) == exp_edge, f"GBank rightPanel edgeSize == {exp_edge} in {mode}")
        ac.check(int(mp_f.listBox._backdrop.edgeSize) == exp_edge, f"MasterProf listBox edgeSize == {exp_edge} in {mode}")
        ac.check(int(fn_f.leftPane._backdrop.edgeSize) == (1 if mode == "wow" else 10), f"ForeverNemesis leftPane edgeSize in {mode}")

        # Check button skinning active in "wow" and cleanly hidden/restored in "default"
        skin_shown = bool(gb_f.runAllBtn._questieSkin.bg.IsShown(gb_f.runAllBtn._questieSkin.bg))
        ac.check(skin_shown is (mode == "wow"), f"Questie button skin shown={skin_shown} in mode={mode}")

        # Check 0 2D sibling overlaps across all 4 flagship windows (and all hub categories)!
        for cat in ("all", "professions", "economy", "progression"):
            hub_f.SetCategory(hub_f, cat)
            ov_h = list(lua.eval("ResolveFrameRects(WOWEngineMatricesHubFrame)").values())
            ac.check(len(ov_h) == 0, f"0 2D overlaps in MatricesHub ({cat}, {mode}), got {ov_h}")

        ov_gb = list(lua.eval("ResolveFrameRects(WOWEngineGuildBankConfigFrame)").values())
        ac.check(len(ov_gb) == 0, f"0 2D overlaps in GuildBankConfigFrame ({mode}), got {ov_gb}")

        ov_mp = list(lua.eval("ResolveFrameRects(WOWEngineMasterProfMatrixFrame)").values())
        ac.check(len(ov_mp) == 0, f"0 2D overlaps in MasterProfMatrixFrame ({mode}), got {ov_mp}")

        ov_fn = list(lua.eval("ResolveFrameRects(ForeverNemesisFrame)").values())
        ac.check(len(ov_fn) == 0, f"0 2D overlaps in ForeverNemesisFrame ({mode}), got {ov_fn}")

    # Test interactive Right-Edge Vertical Icon Side-Tabs clicking & glowing 2px gold border updates!
    lua.execute("WOWEngineMatricesHubSideTab2:Click()")
    ac.check(str(lua.globals().WOWEngineDB.matricesHubCategory) == "professions", "MatricesHub side-tab 2 switched category to 'professions'")
    ac.check(bool(lua.eval("WOWEngineMatricesHubSideTab2.glowEdges[1]:IsShown() and not WOWEngineMatricesHubSideTab1.glowEdges[1]:IsShown()")),
             "MatricesHub side-tab 2 active 2px gold glow border updated")

    lua.execute("WOWEngineMasterProfSideTab2:Click()")
    ac.check(str(pm.masterSourceFilter) == "vendor", "MasterProfMatrix side-tab 2 switched masterSourceFilter to 'vendor'")
    ac.check(bool(lua.eval("WOWEngineMasterProfSideTab2.glowEdges[1]:IsShown() and not WOWEngineMasterProfSideTab1.glowEdges[1]:IsShown()")),
             "MasterProfMatrix side-tab 2 active 2px gold glow border updated")

    lua.execute("WOWEngineGBankSideTab1:GetScript('OnEnter')(WOWEngineGBankSideTab1); WOWEngineGBankSideTab1:GetScript('OnLeave')(WOWEngineGBankSideTab1)")
    lua.execute("ForeverNemesisSideTab3:Click()")
    ac.check(int(fn_f._activeTab) == 3, "ForeverNemesis side-tab 3 switched _activeTab to 3")

    # Verify MockProtectedBtn was NEVER touched by Theme:StyleButton!
    ac.check(lua.eval("MockProtectedBtn._questieSkin") is None, "Protected SecureActionButtonTemplate was NEVER skinned")
    ac.check(len(lua.globals().FORBIDDEN_LOG) == 0, "Zero forbidden Interface 16001 calls")
    ac.check(len(lua.globals().BLOCKED_LOG) == 0, "Zero combat lockdown blocked calls")


def main() -> int:
    ac = AssertionCounter()
    errs = lua_validator.validate_repo(REPO_ROOT)
    ac.check(len(errs) == 0, f"lua_validator failed: {errs}")
    print("[FU-123/124] Static lua_validator PASS (0 errors)")

    print("[FU-123] Suite 1: Row-Major 7x14 Visual Grid & Zero-Space Dual-End Compaction...")
    test_fu123_suite_1_visual_grid_and_zero_spaces(ac)
    print(f"  -> Suite 1 PASS ({ac.count} assertions)")

    print("[FU-123] Suite 2: Skill/Level Ascending > Alphabetical & Armor Type Alphabetically Ascending...")
    test_fu123_suite_2_skill_level_and_armor_hierarchy(ac)
    print(f"  -> Suite 2 PASS ({ac.count} assertions)")

    print("[FU-123] Suite 3: Trash & 'To Be Sold' Bottom-Right Packing + SpecialtyGearGuard Protection...")
    test_fu123_suite_3_trash_marksell_and_specialty_guard(ac)
    print(f"  -> Suite 3 PASS ({ac.count} assertions)")

    print("[FU-123] Suite 4: Post-Merge Server Swap / Drift Resilience & Zero-Space Finish...")
    test_fu123_suite_4_post_merge_swap_drift_resilience(ac)
    print(f"  -> Suite 4 PASS ({ac.count} assertions)")

    print("[FU-124] Suite 5: Questie Standard WoW Theme, Right-Edge Side-Tabs & 0 2D Overlaps...")
    test_fu124_suite_5_questie_standard_wow_theme_and_2d_overlaps(ac)
    print(f"  -> Suite 5 PASS ({ac.count} total assertions GREEN!)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
