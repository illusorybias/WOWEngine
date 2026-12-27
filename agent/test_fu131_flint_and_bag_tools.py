#!/usr/bin/env python3
"""
WOWEngine v1.72.6 (FU-131) Comprehensive Flint and Tinder (CAMP) & Essential Permanent Bag-Tool
Tagging, Player Bag / Personal Bank / Guild Bank / Merchant Slot Visual Badge & 1px Border Rendering,
Vendor-Sell / Drag-Delete / Mail / GuildBankSorter Protection, Stackable-Consumable Exclusion,
C++ rawequal & Dual-Theme 2D Layout Verification Suite.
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
print("[PASS 0] lua_validator.py 0 errors on WOWEngine")

# Reuse the full WoW 16001 C++ rawequal harness from test_fu130_rep_turnin_tags.py
from test_fu130_rep_turnin_tags import WOW_HARNESS  # noqa: E402

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(WOW_HARNESS)

# Register FU-131 items + stackable consumable negative items into ITEMS
lua.execute("""
local extra = {
    -- FU-131 Positive Permanent Bag Tools (Classic + WoW: Forever 1.60.1)
    [4471]   = { name = "Flint and Tinder",           quality = 1, iLevel = 5,  reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Other",   maxStack = 1,  equipLoc = "",               classID = 7,  subClassID = 0,  bindType = 0, lines = { "Flint and Tinder" } },
    [5060]   = { name = "Thieves' Tools",             quality = 1, iLevel = 15, reqLevel = 15, itemType = "Miscellaneous", itemSubType = "Reagent", maxStack = 1,  equipLoc = "",               classID = 15, subClassID = 1,  bindType = 1, isBound = true, lines = { "Thieves' Tools", "Binds when picked up", "Unique" } },
    [260811] = { name = "Gnomish Army Knife",         quality = 2, iLevel = 50, reqLevel = 45, itemType = "Trade Goods",   itemSubType = "Parts",   maxStack = 1,  equipLoc = "",               classID = 7,  subClassID = 1,  bindType = 0, lines = { "Gnomish Army Knife", "It's got everything: a spanner, a wrench, a hammer... even a mining pick." } },
    [6218]   = { name = "Runed Copper Rod",           quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Miscellaneous", itemSubType = "Other",   maxStack = 1,  equipLoc = "",               classID = 15, subClassID = 0,  bindType = 1, isBound = true, lines = { "Runed Copper Rod", "Binds when picked up" } },
    [6339]   = { name = "Runed Silver Rod",           quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Miscellaneous", itemSubType = "Other",   maxStack = 1,  equipLoc = "",               classID = 15, subClassID = 0,  bindType = 1, isBound = true, lines = { "Runed Silver Rod", "Binds when picked up" } },
    [11130]  = { name = "Runed Golden Rod",           quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Miscellaneous", itemSubType = "Other",   maxStack = 1,  equipLoc = "",               classID = 15, subClassID = 0,  bindType = 1, isBound = true, lines = { "Runed Golden Rod", "Binds when picked up" } },
    [11145]  = { name = "Runed Truesilver Rod",       quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Miscellaneous", itemSubType = "Other",   maxStack = 1,  equipLoc = "",               classID = 15, subClassID = 0,  bindType = 1, isBound = true, lines = { "Runed Truesilver Rod", "Binds when picked up" } },
    [16207]  = { name = "Runed Arcanite Rod",         quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Miscellaneous", itemSubType = "Other",   maxStack = 1,  equipLoc = "",               classID = 15, subClassID = 0,  bindType = 1, isBound = true, lines = { "Runed Arcanite Rod", "Binds when picked up" } },
    [9149]   = { name = "Philosopher's Stone",        quality = 1, iLevel = 45, reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Other",   maxStack = 1,  equipLoc = "",               classID = 7,  subClassID = 0,  bindType = 1, isBound = true, lines = { "Philosopher's Stone", "Binds when picked up", "Required for Alchemical Transmutation." } },
    [13503]  = { name = "Alchemist's Stone",          quality = 4, iLevel = 50, reqLevel = 45, itemType = "Armor",         itemSubType = "Miscellaneous", maxStack = 1, equipLoc = "INVTYPE_TRINKET", classID = 4, subClassID = 0, bindType = 1, isBound = true, lines = { "Alchemist's Stone", "Binds when picked up", "Trinket", "Can be used for transmutations in place of a Philosopher's Stone." } },
    [6219]   = { name = "Arclight Spanner",           quality = 1, iLevel = 10, reqLevel = 0,  itemType = "Weapon",        itemSubType = "Maces",   maxStack = 1,  equipLoc = "INVTYPE_WEAPONMAINHAND", classID = 2, subClassID = 4, bindType = 0, lines = { "Arclight Spanner", "Main Hand" } },
    [10498]  = { name = "Gyromatic Micro-Adjustor",   quality = 1, iLevel = 35, reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Parts",   maxStack = 1,  equipLoc = "",               classID = 7,  subClassID = 1,  bindType = 0, lines = { "Gyromatic Micro-Adjustor" } },
    [5956]   = { name = "Blacksmith Hammer",          quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Weapon",        itemSubType = "Maces",   maxStack = 1,  equipLoc = "INVTYPE_WEAPONMAINHAND", classID = 2, subClassID = 4, bindType = 0, lines = { "Blacksmith Hammer", "Main Hand" } },
    [285280] = { name = "Mithril Blacksmith Hammer",  quality = 2, iLevel = 39, reqLevel = 34, itemType = "Weapon",        itemSubType = "Thrown",  maxStack = 1,  equipLoc = "INVTYPE_THROWN", classID = 2,  subClassID = 16, bindType = 1, isBound = true, lines = { "Mithril Blacksmith Hammer", "Thrown", "Serves as a Blacksmith Hammer." } },
    [285281] = { name = "Arcanite Blacksmith Hammer", quality = 3, iLevel = 54, reqLevel = 49, itemType = "Weapon",        itemSubType = "Thrown",  maxStack = 1,  equipLoc = "INVTYPE_THROWN", classID = 2,  subClassID = 16, bindType = 1, isBound = true, lines = { "Arcanite Blacksmith Hammer", "Thrown", "Serves as a Blacksmith Hammer." } },
    [2901]   = { name = "Mining Pick",                quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Weapon",        itemSubType = "Axes",    maxStack = 1,  equipLoc = "INVTYPE_WEAPONMAINHAND", classID = 2, subClassID = 0, bindType = 0, lines = { "Mining Pick", "Main Hand" } },
    [6206]   = { name = "Rock Chipper",               quality = 2, iLevel = 17, reqLevel = 12, itemType = "Weapon",        itemSubType = "Two-Handed Axes", maxStack = 1, equipLoc = "INVTYPE_2HWEAPON", classID = 2, subClassID = 1, bindType = 0, lines = { "Rock Chipper", "Two-Hand", "Serves as a Mining Pick" } },
    [259229] = { name = "Vindael's Spectral Pickaxe", quality = 2, iLevel = 1,  reqLevel = 0,  itemType = "Quest",         itemSubType = "Quest",   maxStack = 1,  equipLoc = "",               classID = 12, subClassID = 0,  bindType = 1, isBound = true, lines = { "Vindael's Spectral Pickaxe", "Quest Item", "Also serves as a regular mining pick!" } },
    [7005]   = { name = "Skinning Knife",             quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Weapon",        itemSubType = "Daggers", maxStack = 1,  equipLoc = "INVTYPE_WEAPONMAINHAND", classID = 2, subClassID = 15, bindType = 0, lines = { "Skinning Knife", "Main Hand" } },
    [269716] = { name = "Keen Skinning Knife",        quality = 2, iLevel = 18, reqLevel = 0,  itemType = "Weapon",        itemSubType = "Daggers", maxStack = 1,  equipLoc = "INVTYPE_WEAPONMAINHAND", classID = 2, subClassID = 15, bindType = 1, isBound = true, lines = { "Keen Skinning Knife", "Main Hand", "Equip: Increased Skinning +3." } },
    [6256]   = { name = "Fishing Pole",               quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Weapon",        itemSubType = "Fishing Poles", maxStack = 1, equipLoc = "INVTYPE_2HWEAPON", classID = 2, subClassID = 20, bindType = 0, lines = { "Fishing Pole", "Two-Hand" } },
    [6365]   = { name = "Strong Fishing Pole",        quality = 1, iLevel = 10, reqLevel = 5,  itemType = "Weapon",        itemSubType = "Fishing Poles", maxStack = 1, equipLoc = "INVTYPE_2HWEAPON", classID = 2, subClassID = 20, bindType = 0, lines = { "Strong Fishing Pole", "Two-Hand", "Equip: Increased Fishing +5." } },
    [19970]  = { name = "Arcanite Fishing Pole",      quality = 3, iLevel = 20, reqLevel = 0,  itemType = "Weapon",        itemSubType = "Fishing Poles", maxStack = 1, equipLoc = "INVTYPE_2HWEAPON", classID = 2, subClassID = 20, bindType = 1, isBound = true, lines = { "Arcanite Fishing Pole", "Two-Hand", "Equip: Increased Fishing +35." } },
    [7996]   = { name = "Worn Fishing Hat",           quality = 1, iLevel = 20, reqLevel = 15, itemType = "Armor",         itemSubType = "Cloth",   maxStack = 1,  equipLoc = "INVTYPE_HEAD",   classID = 4,  subClassID = 1,  bindType = 0, lines = { "Worn Fishing Hat", "Head", "Equip: Increased Fishing +5." } },
    [259846] = { name = "Wide-Brimmed Fishing Hat",   quality = 3, iLevel = 48, reqLevel = 0,  itemType = "Armor",         itemSubType = "Cloth",   maxStack = 1,  equipLoc = "INVTYPE_HEAD",   classID = 4,  subClassID = 1,  bindType = 1, isBound = true, lines = { "Wide-Brimmed Fishing Hat", "Head", "Use: Attach a lure to your equipped fishing pole, increasing Fishing by 25 for 10 min." } },

    -- FU-131 Negative Items: Stackable Consumable Wood, Flux, Vials, Thread, Lures & Non-Tool Cracked Hammer!
    [4470]   = { name = "Simple Wood",                quality = 1, iLevel = 5,  reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Other",   maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Simple Wood" } },
    [11291]  = { name = "Star Wood",                  quality = 1, iLevel = 40, reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Other",   maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Star Wood" } },
    [2880]   = { name = "Weak Flux",                  quality = 1, iLevel = 5,  reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Other",   maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Weak Flux" } },
    [3466]   = { name = "Strong Flux",                quality = 1, iLevel = 25, reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Other",   maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Strong Flux" } },
    [3371]   = { name = "Empty Vial",                 quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Other",   maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Empty Vial" } },
    [2320]   = { name = "Coarse Thread",              quality = 1, iLevel = 1,  reqLevel = 0,  itemType = "Trade Goods",   itemSubType = "Other",   maxStack = 20, equipLoc = "", classID = 7,  subClassID = 0, bindType = 0, lines = { "Coarse Thread" } },
    [6529]   = { name = "Shiny Bauble",               quality = 1, iLevel = 5,  reqLevel = 0,  itemType = "Consumable",    itemSubType = "Other",   maxStack = 20, equipLoc = "", classID = 0,  subClassID = 0, bindType = 0, lines = { "Shiny Bauble", "Use: When applied to your fishing pole, increases Fishing by 25 for 10 minutes." } },
    [6532]   = { name = "Bright Baubles",             quality = 1, iLevel = 30, reqLevel = 0,  itemType = "Consumable",    itemSubType = "Other",   maxStack = 20, equipLoc = "", classID = 0,  subClassID = 0, bindType = 0, lines = { "Bright Baubles", "Use: When applied to your fishing pole, increases Fishing by 75 for 10 minutes." } },
    [285279] = { name = "Cracked Blacksmith Hammer",  quality = 2, iLevel = 22, reqLevel = 17, itemType = "Weapon",        itemSubType = "Thrown",  maxStack = 1,  equipLoc = "INVTYPE_THROWN", classID = 2, subClassID = 16, bindType = 1, isBound = true, lines = { "Cracked Blacksmith Hammer", "Thrown", "Can't use it for smithing? Just throw it." } },
}
for k, v in pairs(extra) do
    ITEMS[k] = v
end
""")

ns_tbl = lua.table()
load_fn = lua.eval("load or loadstring")
for raw in (REPO_ROOT / "WOWEngine.toc").read_text(encoding="utf-8").splitlines():
    line = raw.strip()
    if not line or line.startswith("#") or not line.lower().endswith(".lua"):
        continue
    fp = REPO_ROOT / line
    check(fp.exists(), f"Missing WOWEngine Lua file: {fp}")
    chunk = load_fn(fp.read_text(encoding="utf-8"), f"@{fp.name}")
    chunk("WOWEngine", ns_tbl)

lua.execute("""
FireEvent("PLAYER_LOGIN")
FireEvent("PLAYER_ENTERING_WORLD")
""")
check(lua.eval("#FORBIDDEN_LOG") == 0, "0 forbidden events registered")


# ============================================================================
# 1. Flint and Tinder (4471 + Uncached Exact Name) End-to-End Verification:
#    Player Bags, 48-Slot Personal Bank, Bank Bags, 98-Slot Guild Bank, Merchant,
#    Rich Tooltip, Vendor-Sell Guard, Drag-Delete Guard, Mail Hold & Trash Immunity!
# ============================================================================
tag, src, sig, cat, detail = lua.eval("_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(4471, 0), 4471, nil)")
check(tag == "CAMP" and cat == "prof" and src == "auto", f"Flint and Tinder (4471) expected ('CAMP', 'auto', 'prof'), got ({tag}, {src}, {cat})")
check("Flint and Tinder" in str(detail) and "Basic Campfire" in str(detail), f"Flint and Tinder tooltip detail mismatch: {detail!r}")

# Uncached exact-name fallback (before client item cache warms)
u_tag, _, _, u_cat, u_det = lua.eval(
    '_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, "|cffffffff|Hitem:999471:0:0:0:0:0:0:0:60|h[Flint and Tinder]|h|r", 999471, nil)'
)
check(u_tag == "CAMP" and u_cat == "prof" and "Basic Campfire" in str(u_det), f"Uncached Flint and Tinder name fallback failed: ({u_tag}, {u_cat}, {u_det})")

# Render across Player Bag (ContainerFrame1), 48-Slot Personal Bank Vault (BankFrameItem1),
# 8th Personal Bank Bag (ContainerFrame14), 98-Slot Guild Bank (GuildBankFrame), and Merchant!
lua.execute("""
STATE.bags[0] = {
    numSlots = 16,
    [1] = { itemID = 4471, link = MakeLink(4471, 0), count = 1 },
    [2] = { itemID = 6218, link = MakeLink(6218, 0), count = 1, isBound = true },
    [3] = { itemID = 5060, link = MakeLink(5060, 0), count = 1, isBound = true },
}
STATE.bags[-1] = {
    numSlots = 48,
    [1] = { itemID = 4471, link = MakeLink(4471, 0), count = 1 },
}
STATE.bags[13] = {
    numSlots = 16,
    [1] = { itemID = 260811, link = MakeLink(260811, 0), count = 1 },
}
STATE.gbankTabs[1].slots = {
    [1] = { link = MakeLink(4471, 0), count = 1 },
}
BankFrame:Show()
ContainerFrame14:Show()
LoadBlizzardGuildBankUI()
GuildBankFrame:Show()
FireEvent("GUILDBANKFRAME_OPENED")
FlushTimers()
_G.WOWEngine.SpecialtyGearGuard:RefreshAllVisibleBags()
""")

for widget_expr, label in (
    ("ContainerFrame1Item1", "Player Bag Slot 1"),
    ("BankFrameItem1", "Personal Bank 48-Slot Vault Slot 1"),
    ("GuildBankColumn1Button1", "Guild Bank Tab 1 Slot 1"),
):
    shown = lua.eval(f"{widget_expr}._wowEngineSpecialtyBadge:IsShown()")
    btxt  = lua.eval(f"{widget_expr}._wowEngineSpecialtyBadge.txt:GetText()")
    edges = lua.eval(f"#({widget_expr}._wowEngineSpecialtyBadge.slotEdges or {{}})")
    check(shown is True and "CAMP" in btxt and "|cfff97316" in btxt and edges == 4,
          f"{label} Flint and Tinder CAMP badge/1px border mismatch: shown={shown}, txt={btxt!r}, edges={edges}")

check("TOOL" in lua.eval("ContainerFrame14Item1._wowEngineSpecialtyBadge.txt:GetText()"),
      "8th Personal Bank Bag (ContainerFrame14) Gnomish Army Knife must render TOOL badge")

# Player Bag & Guild Bank Tooltip Verification
lua.execute('GameTooltip:SetOwner(ContainerFrame1Item1, "ANCHOR_RIGHT"); GameTooltip:SetBagItem(0, 1)')
tip_flint = "\n".join(str(v) for v in lua.eval("GameTooltip._lines").values())
check("WOWEngine Specialty [CAMP]" in tip_flint and "Required for Basic Campfire & Cooking" in tip_flint,
      f"Flint and Tinder bag tooltip mismatch: {tip_flint!r}")

lua.execute('GameTooltip:SetOwner(GuildBankColumn1Button1, "ANCHOR_RIGHT"); GameTooltip:SetGuildBankItem(1, 1)')
tip_gb_flint = "\n".join(str(v) for v in lua.eval("GameTooltip._lines").values())
check("WOWEngine Specialty [CAMP]" in tip_gb_flint and "Required for Basic Campfire & Cooking" in tip_gb_flint,
      f"Flint and Tinder Guild Bank tooltip mismatch: {tip_gb_flint!r}")

# Accidental Right-Click Vendor Sale Blocked by WOWENGINE_CONFIRM_SPECIALTY_SELL!
lua.execute("""
POPUP_LOG = {}
STATE.merchantSlots = { [1] = { name = "Flint and Tinder", link = MakeLink(4471, 0) } }
MerchantFrame:Show()
FireEvent("MERCHANT_SHOW")
""")
check("CAMP" in lua.eval("MerchantItem1ItemButton._wowEngineSpecialtyBadge.txt:GetText()"),
      "Merchant slot selling Flint and Tinder must also display CAMP badge")
lua.execute('_G.WOWEngine.SpecialtyGearGuard.activeGuardsByBtn[ContainerFrame1Item1]:Click("RightButton")')
check(lua.eval("#POPUP_LOG") == 1 and lua.eval("POPUP_LOG[1].which") == "WOWENGINE_CONFIRM_SPECIALTY_SELL",
      "Right-clicking Flint and Tinder at vendor MUST block accidental sale with WOWENGINE_CONFIRM_SPECIALTY_SELL!")
check(lua.eval("POPUP_LOG[1].arg1") == "Flint and Tinder" and lua.eval("POPUP_LOG[1].arg2") == "CAMP",
      "Vendor sell confirmation popup must identify Flint and Tinder [CAMP]")
lua.execute('MerchantFrame:Hide(); FireEvent("MERCHANT_CLOSED")')

# Accidental Drag-Delete Blocked by WOWENGINE_CONFIRM_SPECIALTY_DELETE + ClearCursor!
lua.execute("""
POPUP_LOG = {}
STATE.cursorKind = "item"
STATE.cursorItemID = 4471
STATE.cursorLink = MakeLink(4471, 0)
FireEvent("DELETE_ITEM_CONFIRM", "Flint and Tinder")
""")
check(lua.eval("#POPUP_LOG") == 1 and lua.eval("POPUP_LOG[1].which") == "WOWENGINE_CONFIRM_SPECIALTY_DELETE",
      "Drag-deleting Flint and Tinder MUST trigger WOWENGINE_CONFIRM_SPECIALTY_DELETE!")
check(lua.eval("STATE.cursorKind == nil") is True, "ClearCursor() must return Flint and Tinder safely to bag")

# BagRouter, MailRouter & GuildBankSorter Protection Checks
check(lua.eval("(_G.WOWEngine.BagRouter:IsProtectedFromGreyJunkSale(0, 1, 4471, MakeLink(4471, 0)))") is True,
      "Flint and Tinder must be protected in BagRouter:IsProtectedFromGreyJunkSale")
check(lua.eval("(_G.WOWEngine.BagRouter:ClassifyCompletedQuestItem(0, 1, 4471, MakeLink(4471, 0)))") is None,
      "Flint and Tinder must NEVER receive a DEL? badge")
check(lua.eval("(_G.WOWEngine.MailRouter:IsAddonHoldProtected(4471, MakeLink(4471, 0), 0, 1))") is True,
      "Flint and Tinder must be protected from accidental alt-mail staging in MailRouter")
check(lua.eval("(_G.WOWEngine.GuildBankSorter:IsTrashOrSellItem(MakeLink(4471, 0), 4471, 0, 7))") is False,
      "Flint and Tinder must NEVER be classified as Guild Bank Trash/Sell")
print("[PASS 1] Flint and Tinder (4471 + uncached name) verified across Bags, Personal Bank, Guild Bank, Merchant, Sell/Delete/Mail/GBank guards!")


# ============================================================================
# 2. All Sibling Classic + WoW: Forever 1.60.1 Permanent Bag Tools Verified
# ============================================================================
bag_tool_cases = [
    (6218,   "EnchRod", "Runed Copper Rod"),
    (6339,   "EnchRod", "Runed Silver Rod"),
    (11130,  "EnchRod", "Runed Golden Rod"),
    (11145,  "EnchRod", "Runed Truesilver Rod"),
    (16207,  "EnchRod", "Runed Arcanite Rod"),
    (9149,   "Alch",    "Philosopher's Stone"),
    (13503,  "Alch",    "Alchemist's Stone"),
    (5060,   "TOOL",    "Thieves' Tools"),
    (260811, "TOOL",    "Gnomish Army Knife"),
    (6219,   "Eng",     "Arclight Spanner"),
    (10498,  "Eng",     "Gyromatic Micro-Adjustor"),
    (5956,   "BS",      "Blacksmith Hammer"),
    (285280, "BS",      "Mithril Blacksmith Hammer"),
    (285281, "BS",      "Arcanite Blacksmith Hammer"),
    (2901,   "Mine",    "Mining Pick"),
    (6206,   "Mine",    "Rock Chipper"),
    (259229, "Mine",    "Vindael's Spectral Pickaxe"),
    (7005,   "Skin",    "Skinning Knife"),
    (269716, "Skin+3",  "Keen Skinning Knife"),
    (6256,   "Fish",    "Fishing Pole"),
    (6365,   "Fish+5",  "Strong Fishing Pole"),
    (19970,  "Fish+35", "Arcanite Fishing Pole"),
    (7996,   "Fish+5",  "Worn Fishing Hat"),
    (259846, "Fish+25", "Wide-Brimmed Fishing Hat"),
]
for idx, (iid, exp_tag, nm) in enumerate(bag_tool_cases, start=1):
    t, _, _, c, d = lua.eval(f"_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({iid}, 0), {iid}, nil)")
    check(t == exp_tag and c == "prof" and len(str(t)) <= 8,
          f"Tool {iid} ({nm}): expected ({exp_tag}, 'prof'), got ({t}, {c})")
    check(nm in str(d), f"Tool {iid} ({nm}) tooltip detail missing tool name: {d!r}")
    # Also verify uncached exact-name fallback!
    fake_id = 980000 + idx
    tu, _, _, cu, _ = lua.eval(
        f'_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({fake_id}, 0, {nm!r}), {fake_id}, nil)'
    )
    check(tu == exp_tag and cu == "prof", f"Uncached tool name fallback failed for {nm!r}: got ({tu}, {cu})")
print(f"[PASS 2] All {len(bag_tool_cases)} Classic + Forever 1.60.1 permanent bag tools & poles verified (by ID + uncached name)")


# ============================================================================
# 3. Hard Negative Guard: Stackable Wood, Flux, Vials, Thread, Lures & Cracked Hammer Excluded!
# ============================================================================
negative_consumables = [
    4470,   # Simple Wood
    11291,  # Star Wood
    2880,   # Weak Flux
    3466,   # Strong Flux
    3371,   # Empty Vial
    2320,   # Coarse Thread
    6529,   # Shiny Bauble (stackable fishing lure)
    6532,   # Bright Baubles (stackable fishing lure)
    285279, # Cracked Blacksmith Hammer ("Can't use it for smithing? Just throw it.")
]
for nid in negative_consumables:
    ntag = lua.eval(f"(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink({nid}, 0), {nid}, nil))")
    check(ntag is None, f"NEGATIVE GUARD FAILED: Consumable/non-tool {nid} MUST NOT be tagged, got {ntag!r}!")
print(f"[PASS 3] All {len(negative_consumables)} stackable wood/flux/vial/thread/lure consumables & Cracked Hammer returned nil (0 spam!)")


# ============================================================================
# 4. /he specialty prof Toggle, Manager [Prof] Roster & Dual-Theme 0-Overlap Audit
# ============================================================================
lua.execute('_G.WOWEngine.SpecialtyGearGuard:ToggleManagerWindow()')
lua.execute('_G.WOWEngine.SpecialtyGearGuard:SetManagerCategoryFilter("prof")')
prof_rows = [str(r.name) for r in lua.eval("(_G.WOWEngine.SpecialtyGearGuard:GetManagerFilteredRows())").values()]
check("Flint and Tinder" in prof_rows and "Runed Copper Rod" in prof_rows and "Thieves' Tools" in prof_rows and "Gnomish Army Knife" in prof_rows,
      f"/he specialty [Prof] tab must list Flint and Tinder & bag tools, got {prof_rows}")

lua.execute('_G.WOWEngine.SpecialtyGearGuard:HandleSlash("prof off")')
check(lua.eval("(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(4471, 0), 4471, nil))") is None,
      "/he specialty prof off must disable Flint and Tinder auto-tag")
lua.execute('_G.WOWEngine.SpecialtyGearGuard:HandleSlash("prof on")')
check(lua.eval("(_G.WOWEngine.SpecialtyGearGuard:ResolveItemSpecialty(nil, nil, MakeLink(4471, 0), 4471, nil))") == "CAMP",
      "/he specialty prof on must re-enable Flint and Tinder CAMP tag")

for theme_mode in ("default", "wow"):
    lua.execute(f'_G.WOWEngine.Theme:SetMode("{theme_mode}"); _G.WOWEngine.SpecialtyGearGuard:RefreshManagerUI()')
    ov = list(lua.eval("ResolveFrameRects(_G.WOWEngineSpecialtyManagerFrame)").values())
    check(len(ov) == 0, f"2D Overlap in WOWEngineSpecialtyManagerFrame ({theme_mode}): {ov}")

print("[PASS 4] /he specialty prof toggle, [Prof] roster listing & dual-theme 0-overlap layout verified!")
print(f"\nALL {PASS_COUNT}/{PASS_COUNT} WOWENGINE v1.72.6 (FU-131) VERIFICATION GATES PASSED!")
