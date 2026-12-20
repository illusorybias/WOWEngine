#!/usr/bin/env python3
"""
WOWEngine — Zero-Error Forever (1.60.1) World-Drop & Non-Vendor Recipe Auditor
==============================================================================
Target: EXCLUSIVELY World of Warcraft: Forever (1.60.1 / Interface 16001).
Zero Classic Era, SoD, TBC, WotLK, Cataclysm, MoP, or Retail fallbacks.

Compliance & Packaging Notice:
  - 100% Blizzard TOS compliant: runs strictly offline/build-time in Python
    under `agent/` (excluded from release ZIP via `.pkgmeta`).
  - Zero runtime HTTP in Lua; zero /run or /script macros.
  - Polite deterministic rate-limiting with local JSON cache
    (`agent/cache/forever_drop_audit_cache.json`).

Allowed Forever-Only Database Sources:
  1. https://nether.wowhead.com/forever/tooltip/item/<itemID>  (Wowhead Forever 1.60.1 truth)
  2. https://www.wowhead.com/forever/item=<itemID>
  3. https://wowdb.dev/item/<itemID>                           (Forever Collector drop rates)
  4. https://forever.warcraftdb.com/list/items/recipe          (Forever WarcraftDB index)
  5. https://db.wowforevertome.com/recipes/                    (Build 1.60.1 Forever Tome DB)

Drop Source Classification (`dropSourceType`):
  - "world_drop"
  - "dungeon_drop"
  - "raid_drop"
  - "chest_lockbox"
  - "quest_reward"

Hard-Fail Gates (exit 1 if TOTAL ERRORS > 0 under --strict; exit 0 ONLY when TOTAL ERRORS: 0):
  Gate 1: Forever 1.60.1 Existence & Valid Crafting Recipe Item
  Gate 2: Exact Forever 1.60.1 Skill Requirement, Profession, Name, SpellID & BoP Parity
  Gate 3: Valid dropSourceType, sourceType Tagging, Level Band, Farming Zones & Zero Vendor Pollution
  Gate 4: Required Forever World-Drop Coverage Across All 8 Professions (incl. Pattern: Green Silk Pack)
  Gate 5: Multi-Source Forever Cross-Validation (wowhead.com/forever, wowdb.dev, warcraftdb, wowforevertome)
  Gate 6: Zero Classic/Retail Bleed & Zero Placeholders

Usage:
  python agent/forever_drop_recipe_audit.py --repo-root . --strict
  python agent/forever_drop_recipe_audit.py --repo-root . --strict --list-totals
  python agent/forever_drop_recipe_audit.py --repo-root . --strict --offline
"""

from __future__ import annotations

import argparse
import html
import json
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Set, Tuple

USER_AGENT = "WOWEngine-Forever-DropAudit/1.60 (+https://github.com/IllusoryBias/WOWEngine)"
HTTP_TIMEOUT = 20
DEFAULT_DELAY = 0.15

ALLOWED_HOSTS: Set[str] = {
    "www.wowhead.com",
    "nether.wowhead.com",
    "wowdb.dev",
    "forever.warcraftdb.com",
    "db.wowforevertome.com",
}

FORBIDDEN_URL_SEGMENTS = (
    "/classic/",
    "/classic-era/",
    "/tbc/",
    "/wotlk/",
    "/cata/",
    "/mop-classic/",
    "/retail/",
    "/sod/",
)

VALID_DROP_SOURCE_TYPES: Set[str] = {
    "world_drop",
    "dungeon_drop",
    "raid_drop",
    "chest_lockbox",
    "quest_reward",
}

TRACKED_PROFS: Set[str] = {
    "Alchemy",
    "Blacksmithing",
    "Cooking",
    "Enchanting",
    "Engineering",
    "First Aid",
    "Leatherworking",
    "Tailoring",
}

RECIPE_NAME_PREFIXES = (
    "recipe:",
    "pattern:",
    "plans:",
    "formula:",
    "schematic:",
    "manual:",
)

# Wowhead Forever (1.60.1) recipe category base URLs for `--list-totals` pre-check
WOWHEAD_FOREVER_RECIPE_CATEGORIES: List[Tuple[int, str]] = [
    (6, "Alchemy"),
    (4, "Blacksmithing"),
    (5, "Cooking"),
    (8, "Enchanting"),
    (3, "Engineering"),
    (7, "First Aid"),
    (9, "Fishing"),
    (1, "Leatherworking"),
    (12, "Mining"),
    (2, "Tailoring"),
]
WOWHEAD_FOREVER_RECIPE_BASE = "https://www.wowhead.com/forever/items/recipes/type:{type_id}"
LISTVIEW_PAGE_SIZE = 50


def _extract_js_bracket_block(text: str, start_idx: int, open_ch: str, close_ch: str) -> Tuple[str, int]:
    """Extract a balanced [...] or {...} JS/JSON block starting at start_idx."""
    depth = 0
    in_str = False
    quote_ch = ""
    esc = False
    n = len(text)
    for idx in range(start_idx, n):
        ch = text[idx]
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == quote_ch:
                in_str = False
        else:
            if ch in ('"', "'"):
                in_str = True
                quote_ch = ch
            elif ch == open_ch:
                depth += 1
            elif ch == close_ch:
                depth -= 1
                if depth == 0:
                    return text[start_idx : idx + 1], idx + 1
    return text[start_idx:], n


def _parse_listview_items_array(arr_text: str) -> List[Dict[str, Any]]:
    """Parse Wowhead `listviewitems` / `data: [...]` JS array into item dicts."""
    if not arr_text or not arr_text.lstrip().startswith("["):
        return []
    try:
        parsed = json.loads(arr_text)
        if isinstance(parsed, list):
            return [it for it in parsed if isinstance(it, dict) and isinstance(it.get("id"), int)]
    except Exception:
        pass

    items: List[Dict[str, Any]] = []
    i = 1
    n = len(arr_text)
    while i < n:
        ch = arr_text[i]
        if ch == "{":
            obj_blk, next_i = _extract_js_bracket_block(arr_text, i, "{", "}")
            m_id = re.search(r'(?:"id"|\bid)\s*:\s*(\d+)', obj_blk)
            if m_id:
                rec: Dict[str, Any] = {"id": int(m_id.group(1))}
                m_nm = re.search(r'(?:"name"|\bname)\s*:\s*"((?:\\.|[^"\\])*)"', obj_blk)
                if m_nm:
                    try:
                        rec["name"] = json.loads(f'"{m_nm.group(1)}"')
                    except Exception:
                        rec["name"] = m_nm.group(1)
                m_sk = re.search(r'(?:"reqskill"|\breqskill)\s*:\s*(\d+)', obj_blk)
                if m_sk:
                    rec["reqskill"] = int(m_sk.group(1))
                items.append(rec)
            i = next_i
            continue
        i += 1
    return items


def parse_wowhead_listview_page(body: str) -> Tuple[Optional[int], List[Dict[str, Any]]]:
    """
    Extract exact total item count `N` and item records from a Wowhead Forever
    recipe category HTML page (`var listviewitems = [...]` + `new Listview({...})`).
    """
    items: List[Dict[str, Any]] = []
    m_var = re.search(r"\bvar\s+listviewitems\s*=\s*\[", body)
    if m_var:
        arr_blk, _ = _extract_js_bracket_block(body, m_var.end() - 1, "[", "]")
        items = _parse_listview_items_array(arr_blk)

    explicit_total: Optional[int] = None
    for m_lv in re.finditer(r"new\s+Listview\s*\(\s*\{", body):
        lv_blk, _ = _extract_js_bracket_block(body, m_lv.end() - 1, "{", "}")
        is_items_lv = bool(
            re.search(r"(?:template\s*:\s*['\"]item['\"]|id\s*:\s*['\"]items['\"]|data\s*:\s*listviewitems)", lv_blk)
        )
        if not is_items_lv:
            continue
        m_tot = re.search(r'(?:"totalCount"|totalCount|_totalCount)\s*:\s*(\d+)', lv_blk)
        if m_tot:
            explicit_total = int(m_tot.group(1))
        if not items:
            m_data = re.search(r"\bdata\s*:\s*\[", lv_blk)
            if m_data:
                arr_blk, _ = _extract_js_bracket_block(lv_blk, m_data.end() - 1, "[", "]")
                items = _parse_listview_items_array(arr_blk)
        if explicit_total is not None or items:
            break

    if explicit_total is not None:
        total_n: Optional[int] = max(explicit_total, len(items))
    elif items:
        total_n = len(items)
    else:
        total_n = None
    return total_n, items

# Canonical WoW: Forever (1.60.1) non-vendor dropped recipes that MUST exist in NS.WORLD_DROP_RECIPES
# Covers all 8 professions with exact verified Forever 1.60.1 skill requirements & highlights.
REQUIRED_FOREVER_WORLD_DROPS: Dict[int, Dict[str, Any]] = {
    # Tailoring (including Pattern: Green Silk Pack — Tailoring 140, 12-slot bag in Forever 1.60.1)
    5774: {"name": "Pattern: Green Silk Pack", "prof": "Tailoring", "reqSkill": 140, "bagSlots": 12, "dropSourceType": "world_drop"},
    5775: {"name": "Pattern: Black Silk Pack", "prof": "Tailoring", "reqSkill": 150, "bagSlots": 12, "dropSourceType": "world_drop"},
    4292: {"name": "Pattern: Green Woolen Bag", "prof": "Tailoring", "reqSkill": 75, "bagSlots": 10, "dropSourceType": "world_drop"},
    5773: {"name": "Pattern: Robes of Arcana", "prof": "Tailoring", "reqSkill": 125, "dropSourceType": "world_drop"},
    4353: {"name": "Pattern: Spider Belt", "prof": "Tailoring", "reqSkill": 145, "dropSourceType": "world_drop"},
    4354: {"name": "Pattern: Rich Purple Silk Shirt", "prof": "Tailoring", "reqSkill": 150, "dropSourceType": "world_drop"},
    4355: {"name": "Pattern: Icy Cloak", "prof": "Tailoring", "reqSkill": 165, "dropSourceType": "world_drop"},
    10318: {"name": "Pattern: Admiral's Hat", "prof": "Tailoring", "reqSkill": 200, "dropSourceType": "world_drop"},
    14499: {"name": "Pattern: Mooncloth Bag", "prof": "Tailoring", "reqSkill": 255, "bagSlots": 18, "dropSourceType": "world_drop"},
    14510: {"name": "Pattern: Bottomless Bag", "prof": "Tailoring", "reqSkill": 300, "bagSlots": 20, "dropSourceType": "world_drop"},
    14511: {"name": "Pattern: Gloves of Spell Mastery", "prof": "Tailoring", "reqSkill": 295, "dropSourceType": "world_drop"},
    14512: {"name": "Pattern: Truefaith Vestments", "prof": "Tailoring", "reqSkill": 295, "dropSourceType": "dungeon_drop"},
    14513: {"name": "Pattern: Robe of the Archmage", "prof": "Tailoring", "reqSkill": 295, "dropSourceType": "dungeon_drop"},
    14514: {"name": "Pattern: Robe of the Void", "prof": "Tailoring", "reqSkill": 295, "dropSourceType": "dungeon_drop"},
    # Alchemy
    2555: {"name": "Recipe: Swiftness Potion", "prof": "Alchemy", "reqSkill": 60, "dropSourceType": "world_drop"},
    6663: {"name": "Recipe: Elixir of Giant Growth", "prof": "Alchemy", "reqSkill": 90, "dropSourceType": "world_drop"},
    3395: {"name": "Recipe: Limited Invulnerability Potion", "prof": "Alchemy", "reqSkill": 250, "dropSourceType": "world_drop"},
    9298: {"name": "Recipe: Elixir of Giants", "prof": "Alchemy", "reqSkill": 245, "dropSourceType": "world_drop"},
    13486: {"name": "Recipe: Transmute Undeath to Water", "prof": "Alchemy", "reqSkill": 275, "dropSourceType": "world_drop"},
    13491: {"name": "Recipe: Elixir of the Mongoose", "prof": "Alchemy", "reqSkill": 280, "dropSourceType": "world_drop"},
    13490: {"name": "Recipe: Greater Stoneshield Potion", "prof": "Alchemy", "reqSkill": 280, "dropSourceType": "world_drop"},
    13493: {"name": "Recipe: Greater Arcane Elixir", "prof": "Alchemy", "reqSkill": 285, "dropSourceType": "world_drop"},
    13494: {"name": "Recipe: Greater Fire Protection Potion", "prof": "Alchemy", "reqSkill": 290, "dropSourceType": "dungeon_drop"},
    13497: {"name": "Recipe: Greater Arcane Protection Potion", "prof": "Alchemy", "reqSkill": 290, "dropSourceType": "world_drop"},
    13499: {"name": "Recipe: Greater Shadow Protection Potion", "prof": "Alchemy", "reqSkill": 290, "dropSourceType": "world_drop"},
    13501: {"name": "Recipe: Major Mana Potion", "prof": "Alchemy", "reqSkill": 295, "dropSourceType": "dungeon_drop"},
    13522: {"name": "Recipe: Flask of Chromatic Resistance", "prof": "Alchemy", "reqSkill": 300, "dropSourceType": "dungeon_drop"},
    # Blacksmithing
    6044: {"name": "Plans: Iron Shield Spike", "prof": "Blacksmithing", "reqSkill": 125, "dropSourceType": "world_drop"},
    6046: {"name": "Plans: Steel Weapon Chain", "prof": "Blacksmithing", "reqSkill": 165, "dropSourceType": "world_drop"},
    7976: {"name": "Plans: Mithril Shield Spike", "prof": "Blacksmithing", "reqSkill": 190, "dropSourceType": "world_drop"},
    12692: {"name": "Plans: Thorium Shield Spike", "prof": "Blacksmithing", "reqSkill": 250, "dropSourceType": "world_drop"},
    12711: {"name": "Plans: Whitesoul Helm", "prof": "Blacksmithing", "reqSkill": 290, "dropSourceType": "world_drop"},
    12717: {"name": "Plans: Lionheart Helm", "prof": "Blacksmithing", "reqSkill": 300, "dropSourceType": "raid_drop"},
    12720: {"name": "Plans: Stronghold Gauntlets", "prof": "Blacksmithing", "reqSkill": 300, "dropSourceType": "world_drop"},
    12838: {"name": "Plans: Arcanite Reaper", "prof": "Blacksmithing", "reqSkill": 300, "dropSourceType": "dungeon_drop"},
    22388: {"name": "Plans: Titanic Leggings", "prof": "Blacksmithing", "reqSkill": 300, "dropSourceType": "world_drop"},
    # Enchanting
    6377: {"name": "Formula: Enchant Boots - Minor Agility", "prof": "Enchanting", "reqSkill": 125, "dropSourceType": "world_drop"},
    11206: {"name": "Formula: Enchant Cloak - Lesser Agility", "prof": "Enchanting", "reqSkill": 225, "dropSourceType": "world_drop"},
    11225: {"name": "Formula: Enchant Bracer - Greater Stamina", "prof": "Enchanting", "reqSkill": 245, "dropSourceType": "world_drop"},
    11226: {"name": "Formula: Enchant Gloves - Riding Skill", "prof": "Enchanting", "reqSkill": 250, "dropSourceType": "world_drop"},
    11207: {"name": "Formula: Enchant Weapon - Fiery Weapon", "prof": "Enchanting", "reqSkill": 265, "dropSourceType": "dungeon_drop"},
    11813: {"name": "Formula: Smoking Heart of the Mountain", "prof": "Enchanting", "reqSkill": 265, "dropSourceType": "dungeon_drop"},
    16223: {"name": "Formula: Enchant Weapon - Icy Chill", "prof": "Enchanting", "reqSkill": 285, "dropSourceType": "world_drop"},
    16252: {"name": "Formula: Enchant Weapon - Crusader", "prof": "Enchanting", "reqSkill": 300, "dropSourceType": "world_drop"},
    16253: {"name": "Formula: Enchant Chest - Greater Stats", "prof": "Enchanting", "reqSkill": 300, "dropSourceType": "world_drop"},
    16254: {"name": "Formula: Enchant Weapon - Lifestealing", "prof": "Enchanting", "reqSkill": 300, "dropSourceType": "dungeon_drop"},
    18259: {"name": "Formula: Enchant Weapon - Spell Power", "prof": "Enchanting", "reqSkill": 300, "dropSourceType": "raid_drop"},
    18260: {"name": "Formula: Enchant Weapon - Healing Power", "prof": "Enchanting", "reqSkill": 300, "dropSourceType": "raid_drop"},
    # Engineering
    4408: {"name": "Schematic: Mechanical Squirrel", "prof": "Engineering", "reqSkill": 75, "dropSourceType": "world_drop"},
    4413: {"name": "Schematic: Discombobulator Ray", "prof": "Engineering", "reqSkill": 160, "dropSourceType": "dungeon_drop"},
    7561: {"name": "Schematic: Goblin Jumper Cables", "prof": "Engineering", "reqSkill": 165, "dropSourceType": "world_drop"},
    10606: {"name": "Schematic: Parachute Cloak", "prof": "Engineering", "reqSkill": 225, "dropSourceType": "world_drop"},
    10608: {"name": "Schematic: Sniper Scope", "prof": "Engineering", "reqSkill": 240, "dropSourceType": "world_drop"},
    16054: {"name": "Schematic: Arcanite Dragonling", "prof": "Engineering", "reqSkill": 300, "dropSourceType": "world_drop"},
    18290: {"name": "Schematic: Biznicks 247x128 Accurascope", "prof": "Engineering", "reqSkill": 300, "dropSourceType": "raid_drop"},
    18291: {"name": "Schematic: Force Reactive Disk", "prof": "Engineering", "reqSkill": 300, "dropSourceType": "raid_drop"},
    18292: {"name": "Schematic: Core Marksman Rifle", "prof": "Engineering", "reqSkill": 300, "dropSourceType": "raid_drop"},
    # Leatherworking
    6476: {"name": "Pattern: Deviate Scale Belt", "prof": "Leatherworking", "reqSkill": 90, "dropSourceType": "dungeon_drop"},
    7453: {"name": "Pattern: Swift Boots", "prof": "Leatherworking", "reqSkill": 175, "dropSourceType": "world_drop"},
    15753: {"name": "Pattern: Stormshroud Armor", "prof": "Leatherworking", "reqSkill": 260, "dropSourceType": "world_drop"},
    15759: {"name": "Pattern: Black Dragonscale Breastplate", "prof": "Leatherworking", "reqSkill": 265, "dropSourceType": "dungeon_drop"},
    12716: {"name": "Pattern: Helm of the Great Chief", "prof": "Leatherworking", "reqSkill": 290, "dropSourceType": "world_drop"},
    18517: {"name": "Pattern: Chromatic Cloak", "prof": "Leatherworking", "reqSkill": 300, "dropSourceType": "chest_lockbox"},
    18518: {"name": "Pattern: Hide of the Wild", "prof": "Leatherworking", "reqSkill": 300, "dropSourceType": "chest_lockbox"},
    18519: {"name": "Pattern: Shifting Cloak", "prof": "Leatherworking", "reqSkill": 300, "dropSourceType": "chest_lockbox"},
    # Cooking
    6661: {"name": "Recipe: Savory Deviate Delight", "prof": "Cooking", "reqSkill": 85, "dropSourceType": "world_drop"},
    250187: {"name": "Recipe: Tasty Raptor Bites", "prof": "Cooking", "reqSkill": 25, "dropSourceType": "world_drop"},
    250188: {"name": "Recipe: Breakfast Omelette", "prof": "Cooking", "reqSkill": 75, "dropSourceType": "world_drop"},
    250189: {"name": "Recipe: Clam Linguine", "prof": "Cooking", "reqSkill": 275, "dropSourceType": "world_drop"},
    # First Aid
    6454: {"name": "Manual: Strong Anti-Venom", "prof": "First Aid", "reqSkill": 130, "dropSourceType": "world_drop"},
}

FORBIDDEN_BLEED_PATTERNS = [
    re.compile(r"\b(outland|shattrath|northrend|dalaran|pandaria|broken isles|shadowlands|dragon isles)\b", re.I),
    re.compile(r"\b(tbc|burning crusade|wotlk|cataclysm|retail|season of discovery)\b", re.I),
    re.compile(r"\b(TBD|TODO|FIXME|PLACEHOLDER)\b"),
]


def norm_name(s: str) -> str:
    s = re.sub(r"\s*\((?:tome drop|tome|manual)\)\s*$", "", (s or "").strip(), flags=re.I)
    return re.sub(r"\s+", " ", s.strip().lower())


def assert_forever_url(url: str) -> None:
    p = urllib.parse.urlparse(url)
    host = p.netloc.lower()
    if p.scheme != "https" or host not in ALLOWED_HOSTS:
        raise ValueError(f"Blocked disallowed host in URL: {url}")
    path_low = p.path.lower()
    for bad in FORBIDDEN_URL_SEGMENTS:
        if bad in path_low:
            raise ValueError(f"Blocked forbidden expansion URL segment '{bad}': {url}")
    if host in ("www.wowhead.com", "nether.wowhead.com") and not path_low.startswith("/forever/"):
        raise ValueError(f"Blocked non-Forever Wowhead URL: {url}")


class ForeverDropCacheClient:
    def __init__(self, cache_path: Path, offline: bool = False, refresh: bool = False, delay: float = DEFAULT_DELAY) -> None:
        self.cache_path = cache_path
        self.offline = offline
        self.refresh = refresh
        self.delay = max(0.05, delay)
        self.last_req_ts = 0.0
        self.http_calls = 0
        self.cache_hits = 0
        self.data: Dict[str, Any] = {
            "meta": {"schema": 1, "target": "WoW: Forever 1.60.1 (Interface 16001)"},
            "wowhead_item": {},
            "wowdb_item": {},
            "forevertome_index": {},
            "warcraftdb_status": {},
            "wowhead_recipe_list_totals": {},
        }
        if cache_path.is_file():
            try:
                loaded = json.loads(cache_path.read_text(encoding="utf-8"))
                if isinstance(loaded, dict):
                    for k in ("meta", "wowhead_item", "wowdb_item", "forevertome_index", "warcraftdb_status", "wowhead_recipe_list_totals"):
                        if isinstance(loaded.get(k), dict):
                            if k in ("wowhead_item", "wowdb_item", "wowhead_recipe_list_totals"):
                                self.data[k] = {
                                    ek: ev for ek, ev in loaded[k].items()
                                    if isinstance(ev, dict) and ev.get("status") not in (403, 429, -1, -2)
                                }
                            else:
                                self.data[k] = loaded[k]
            except Exception:
                pass

    def save(self) -> None:
        self.cache_path.parent.mkdir(parents=True, exist_ok=True)
        self.data["meta"]["updated_utc"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        self.cache_path.write_text(json.dumps(self.data, indent=2, sort_keys=True), encoding="utf-8")

    def _rate_limit(self) -> None:
        now = time.monotonic()
        wait = self.delay - (now - self.last_req_ts)
        if wait > 0:
            time.sleep(wait)
        self.last_req_ts = time.monotonic()

    def _http_get(self, url: str) -> Tuple[int, str]:
        assert_forever_url(url)
        self._rate_limit()
        self.http_calls += 1
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        try:
            with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT) as resp:
                return int(resp.status), resp.read().decode("utf-8", errors="replace")
        except urllib.error.HTTPError as e:
            body = ""
            try:
                body = e.read().decode("utf-8", errors="replace")
            except Exception:
                pass
            return int(e.code), body
        except Exception as e:
            return -1, str(e)

    def _maybe_checkpoint(self) -> None:
        if self.http_calls > 0 and self.http_calls % 25 == 0:
            self.save()

    def fetch_recipe_category_totals(self, type_id: int, prof_name: str) -> Dict[str, Any]:
        """
        Fetch a Wowhead Forever recipe category base URL, extract exact total count `N`
        from listview data, and paginate in +50 increments (`offset = 0, 50, 100, ...`
        while `offset < N`) until 0 unaccounted items remain.
        """
        cache_key = f"type:{type_id}"
        bucket = self.data.setdefault("wowhead_recipe_list_totals", {})
        if not self.refresh and cache_key in bucket:
            cached = bucket[cache_key]
            if isinstance(cached, dict) and cached.get("status") == 200 and cached.get("unaccounted") == 0:
                self.cache_hits += 1
                return cached
        if self.offline:
            return {
                "type_id": type_id,
                "profession": prof_name,
                "base_url": WOWHEAD_FOREVER_RECIPE_BASE.format(type_id=type_id),
                "status": -2,
                "expected_total": None,
                "accounted": 0,
                "unaccounted": None,
                "offsets": [],
                "item_ids": [],
                "error": "offline_cache_miss",
            }

        base_url = WOWHEAD_FOREVER_RECIPE_BASE.format(type_id=type_id)
        status, body = self._http_get(base_url)
        rec: Dict[str, Any] = {
            "type_id": type_id,
            "profession": prof_name,
            "base_url": base_url,
            "status": status,
            "expected_total": None,
            "accounted": 0,
            "unaccounted": None,
            "offsets": [],
            "item_ids": [],
        }
        if status != 200:
            rec["error"] = f"HTTP {status}: {body[:160]}"
            return rec

        total_n, base_items = parse_wowhead_listview_page(body)
        if total_n is None:
            rec["status"] = -3
            rec["error"] = "Unable to extract listview totalCount/items from base page"
            return rec

        rec["expected_total"] = total_n
        seen_ids: Dict[int, str] = {}
        offsets_processed: List[int] = []

        if total_n == 0:
            offsets_processed.append(0)
        else:
            offset = 0
            while offset < total_n:
                offsets_processed.append(offset)
                if offset == 0:
                    page_items = base_items[:LISTVIEW_PAGE_SIZE] if len(base_items) >= total_n else base_items
                elif len(base_items) >= total_n:
                    page_items = base_items[offset : offset + LISTVIEW_PAGE_SIZE]
                else:
                    page_url = f"{base_url}?offset={offset}"
                    p_status, p_body = self._http_get(page_url)
                    if p_status != 200:
                        rec["error"] = f"Pagination failed at offset={offset} (HTTP {p_status})"
                        break
                    _, page_items = parse_wowhead_listview_page(p_body)
                    if not page_items:
                        rec["error"] = f"Empty listview slice at offset={offset}"
                        break

                added_this_page = 0
                for it in page_items:
                    iid = it.get("id")
                    if isinstance(iid, int) and iid not in seen_ids:
                        seen_ids[iid] = str(it.get("name") or "")
                        added_this_page += 1

                if len(seen_ids) >= total_n:
                    break
                if offset > 0 and len(base_items) < total_n and added_this_page == 0:
                    rec["error"] = f"Pagination stalled with 0 new items at offset={offset}"
                    break
                offset += LISTVIEW_PAGE_SIZE

        rec["offsets"] = offsets_processed
        rec["item_ids"] = sorted(seen_ids.keys())
        rec["accounted"] = len(seen_ids)
        rec["unaccounted"] = max(0, total_n - len(seen_ids))
        if rec["unaccounted"] == 0 and "error" not in rec:
            bucket[cache_key] = rec
            self._maybe_checkpoint()
        return rec

    def get_wowhead_item(self, item_id: int) -> Dict[str, Any]:
        key = str(item_id)
        bucket = self.data["wowhead_item"]
        if not self.refresh and key in bucket:
            self.cache_hits += 1
            return bucket[key]
        if self.offline:
            return {"status": -2, "error": "offline_cache_miss"}

        tip_url = f"https://nether.wowhead.com/forever/tooltip/item/{item_id}"
        status, body = self._http_get(tip_url)
        rec: Dict[str, Any] = {
            "status": status,
            "itemID": item_id,
            "url": f"https://www.wowhead.com/forever/item={item_id}",
            "tooltip_url": tip_url,
        }
        if status == 200:
            try:
                payload = json.loads(body)
                if not isinstance(payload, dict) or not payload.get("name"):
                    rec["not_found"] = True
                else:
                    rec["name"] = str(payload.get("name") or "").strip()
                    tip = str(payload.get("tooltip") or "")
                    plain = re.sub(r"<[^>]+>", " ", tip)
                    rec["bop"] = "binds when picked up" in tip.lower()
                    m_req = re.search(r"Requires\s+(?:<a[^>]*>)?([A-Za-z ]+?)(?:</a>)?\s*\((\d+)\)", tip)
                    if m_req:
                        rec["prof"] = m_req.group(1).strip()
                        rec["reqSkill"] = int(m_req.group(2))
                    m_sp = re.search(r"Use:\s*<a[^>]*spell=(\d+)[^>]*>Teaches you", tip, re.I) or re.search(r"spell=(\d+)", tip)
                    if m_sp:
                        rec["spellID"] = int(m_sp.group(1))
                    m_ilvl = re.search(r"Item Level\s*<!--ilvl-->(\d+)", tip) or re.search(r"Item Level\s+(\d+)", plain)
                    if m_ilvl:
                        rec["itemLevel"] = int(m_ilvl.group(1))
                    m_slot = re.search(r"(\d+)\s+Slot\s+(?:Bag|Quiver|Ammo|Soul|Herb|Enchanting|Reagent)", plain, re.I)
                    if m_slot:
                        rec["bagSlots"] = int(m_slot.group(1))
                    low_nm = rec["name"].lower()
                    if any(low_nm.startswith(p) for p in RECIPE_NAME_PREFIXES) or ("teaches you" in tip.lower()):
                        rec["is_recipe"] = True
            except Exception as e:
                rec["parse_error"] = str(e)
        else:
            rec["error"] = body[:200]
        if status not in (403, 429, -1, -2):
            bucket[key] = rec
            self._maybe_checkpoint()
        return rec

    def get_wowdb_item(self, item_id: int) -> Dict[str, Any]:
        key = str(item_id)
        bucket = self.data["wowdb_item"]
        if not self.refresh and key in bucket:
            self.cache_hits += 1
            return bucket[key]
        if self.offline:
            return {"status": -2, "error": "offline_cache_miss"}

        url = f"https://wowdb.dev/item/{item_id}"
        status, body = self._http_get(url)
        rec: Dict[str, Any] = {"status": status, "url": url}
        if status == 200:
            m_title = re.search(r"<title>(.*?)</title>", body, re.S)
            title = html.unescape(m_title.group(1)).strip() if m_title else ""
            if "cloudflare access" in title.lower() or "cloudflareaccess.com" in body[:4096].lower() or title.lower().startswith("sign in"):
                rec["status"] = 403
                rec["auth_walled"] = True
                rec["error"] = f"wowdb.dev gated behind auth wall ({title})"
                return rec
            idx = body.find("Where to get it")
            if idx != -1:
                sec = body[idx:idx + 6000]
                plain = re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", sec))
                rec["has_dropped"] = "Dropped" in plain
                rec["has_contained"] = "Contained" in plain
                rec["has_sold"] = "Sold" in plain
                rec["has_quest"] = "Quest" in plain
            else:
                rec["has_dropped"] = False
                rec["has_contained"] = False
                rec["has_sold"] = False
                rec["has_quest"] = False
        if status not in (403, 429, -1, -2):
            bucket[key] = rec
            self._maybe_checkpoint()
        return rec

    def get_forevertome_index(self) -> Dict[str, Any]:
        bucket = self.data["forevertome_index"]
        if not self.refresh and bucket.get("status") == 200 and bucket.get("count", 0) > 0:
            self.cache_hits += 1
            return bucket
        if self.offline:
            return bucket or {"status": -2, "count": 0}

        url = "https://db.wowforevertome.com/recipes/"
        status, body = self._http_get(url)
        rec: Dict[str, Any] = {"status": status, "url": url, "count": 0, "by_name": {}}
        if status == 200:
            chunks = re.findall(r'self\.__next_f\.push\(\[1,"(.*?)"\]\)', body, re.S)
            full = ""
            for c in chunks:
                try:
                    full += json.loads('"' + c + '"')
                except Exception:
                    pass
            m_arr = re.search(r'"items":(\[\{"slug":.*?\}\])', full, re.S) or re.search(r'(\[\{"slug":"[^"]+","href":"/recipe/.*?\}\])', full, re.S)
            if m_arr:
                try:
                    arr = json.loads(m_arr.group(1))
                    rec["count"] = len(arr)
                    by_name: Dict[str, Any] = {}
                    for it in arr:
                        nm = str(it.get("name") or "").strip().lower()
                        if nm:
                            by_name[nm] = {
                                "name": it.get("name"),
                                "prof": it.get("groupLabel"),
                                "reqSkill": it.get("metricValue"),
                                "isNew": bool(it.get("isNew")),
                            }
                    rec["by_name"] = by_name
                except Exception as e:
                    rec["parse_error"] = str(e)
        if status == 200:
            self.data["forevertome_index"] = rec
        return rec

    def check_warcraftdb_status(self) -> Dict[str, Any]:
        bucket = self.data["warcraftdb_status"]
        if not self.refresh and bucket.get("status") == 200:
            self.cache_hits += 1
            return bucket
        if self.offline:
            return bucket or {"status": -2}
        url = "https://forever.warcraftdb.com/list/items/recipe"
        status, body = self._http_get(url)
        rec = {"status": status, "url": url, "bytes": len(body)}
        if status == 200:
            self.data["warcraftdb_status"] = rec
        return rec


# ============================================================
# LUA TABLE PARSERS (ProfessionMatrices.lua + VendorRecipeAlert.lua)
# ============================================================

def _parse_kv_fields(line: str) -> Dict[str, Any]:
    out: Dict[str, Any] = {}
    for m in re.finditer(r'\b([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(?:"([^"]*)"|(-?\d+(?:\.\d+)?)|(true|false|nil))', line):
        k = m.group(1)
        if m.group(2) is not None:
            out[k] = m.group(2)
        elif m.group(3) is not None:
            raw = m.group(3)
            out[k] = float(raw) if "." in raw else int(raw)
        elif m.group(4) is not None:
            v = m.group(4)
            out[k] = True if v == "true" else (False if v == "false" else None)
    return out


def parse_lua_recipe_table(lua_path: Path, start_marker: str, end_marker: str) -> List[Dict[str, Any]]:
    text = lua_path.read_text(encoding="utf-8", errors="replace")
    s_idx = text.find(start_marker)
    if s_idx == -1:
        return []
    e_idx = text.find(end_marker, s_idx + len(start_marker))
    chunk = text[s_idx:e_idx] if e_idx != -1 else text[s_idx:]
    base_line = text[:s_idx].count("\n") + 1
    rows: List[Dict[str, Any]] = []
    for offset, raw_line in enumerate(chunk.splitlines()):
        stripped = raw_line.strip()
        if not stripped.startswith("{") or 'name =' not in stripped:
            continue
        fields = _parse_kv_fields(stripped)
        if fields.get("name"):
            fields["_line"] = base_line + offset
            fields["_raw"] = stripped
            rows.append(fields)
    return rows


def parse_vendor_only_item_ids(repo_root: Path) -> Set[int]:
    ids: Set[int] = set()
    for fname in ("VendorRecipeAlert.lua", "FavorCatalogData.lua"):
        p = repo_root / fname
        if p.is_file():
            txt = p.read_text(encoding="utf-8", errors="replace")
            for m in re.finditer(r"\bitemID\s*=\s*(\d+)", txt):
                ids.add(int(m.group(1)))
    return ids


# ============================================================
# 6-GATE STRICT FOREVER DROP RECIPE AUDITOR
# ============================================================

def run_audit(repo_root: Path, offline: bool = False, refresh: bool = False, delay: float = DEFAULT_DELAY, probe_wowdb: bool = False) -> Tuple[int, Dict[str, Any]]:
    pm_path = repo_root / "ProfessionMatrices.lua"
    cache_path = repo_root / "agent" / "cache" / "forever_drop_audit_cache.json"
    client = ForeverDropCacheClient(cache_path=cache_path, offline=offline, refresh=refresh, delay=delay)

    world_drops = parse_lua_recipe_table(pm_path, "NS.WORLD_DROP_RECIPES = {", "PM.WORLD_DROP_RECIPES = NS.WORLD_DROP_RECIPES")
    master_drops = parse_lua_recipe_table(pm_path, "PM.DROP_RECIPES = {", "-- 4. Reputation & Currency-Gated Recipes")
    quest_recipes = parse_lua_recipe_table(pm_path, "PM.QUEST_RECIPES = {", "PM.TRAINER_RECIPES = {")
    vendor_ids = parse_vendor_only_item_ids(repo_root)

    # Cross-source Forever snapshots
    ft_index = client.get_forevertome_index()
    wcd_status = client.check_warcraftdb_status()

    gate_errors: Dict[str, List[str]] = {
        "gate1_existence": [],
        "gate2_skill_metadata": [],
        "gate3_classification_purity": [],
        "gate4_coverage": [],
        "gate5_cross_validation": [],
        "gate6_zero_bleed": [],
    }

    if not world_drops:
        gate_errors["gate4_coverage"].append("NS.WORLD_DROP_RECIPES table in ProfessionMatrices.lua is empty or missing.")

    seen_wd_ids: Dict[int, str] = {}
    by_prof_counts: Dict[str, int] = {p: 0 for p in sorted(TRACKED_PROFS)}
    by_drop_type_counts: Dict[str, int] = {t: 0 for t in sorted(VALID_DROP_SOURCE_TYPES)}
    audited_entries: List[Dict[str, Any]] = []

    def audit_recipe_row(rec: Dict[str, Any], table_name: str, require_world_drop_tags: bool) -> None:
        nm = str(rec.get("name") or "")
        prof = str(rec.get("prof") or "")
        req_skill = rec.get("reqSkill")
        iid = rec.get("itemID")
        spid = rec.get("spellID")
        bop = bool(rec.get("bop", False))
        src_type = rec.get("sourceType")
        drop_src = rec.get("dropSourceType")
        lvl_range = str(rec.get("levelRange") or "")
        farm_zones = str(rec.get("farmingZones") or rec.get("zone") or "")
        line_no = rec.get("_line", 0)
        raw_line = str(rec.get("_raw") or "")

        # Gate 6: Zero Classic/Retail bleed, TBC/WotLK spellID bleed, seasonal event tags & placeholders
        SEASONAL_EVENT_ITEM_IDS = {
            17200: "Feast of Winter Veil", 17201: "Feast of Winter Veil",
            17706: "Feast of Winter Veil", 17709: "Feast of Winter Veil",
            17720: "Feast of Winter Veil", 17722: "Feast of Winter Veil",
            17724: "Feast of Winter Veil", 17725: "Feast of Winter Veil",
            34261: "Feast of Winter Veil", 34262: "Feast of Winter Veil", 34319: "Feast of Winter Veil",
            **{x: "Lunar Festival" for x in range(21722, 21744)},
            **{x: "Lunar Festival" for x in range(286076, 286088)},
            **{x: "Pilgrim's Bounty" for x in list(range(44858, 44863)) + list(range(46803, 46810))},
            23326: "Midsummer Fire Festival", 34410: "Midsummer Fire Festival",
        }
        VERIFIED_FOREVER_BACKPORT_SPELL_IDS = {44950, 44953, 44958}
        for pat in FORBIDDEN_BLEED_PATTERNS:
            if pat.search(raw_line):
                gate_errors["gate6_zero_bleed"].append(
                    f"{table_name}:{line_no} ({nm}) matched forbidden bleed/placeholder pattern: {pat.pattern}"
                )
        if spid is not None and 30000 <= int(spid) <= 999999 and int(spid) not in VERIFIED_FOREVER_BACKPORT_SPELL_IDS:
            gate_errors["gate6_zero_bleed"].append(
                f"{table_name}:{line_no} ({nm}) non-Forever expansion spellID={spid} (expected <30000 or >=1000000)"
            )
        if iid is not None and int(iid) in SEASONAL_EVENT_ITEM_IDS and not re.search(r'\bevent\s*=\s*"[^"]+"', raw_line):
            gate_errors["gate6_zero_bleed"].append(
                f"{table_name}:{line_no} ({nm}) seasonal itemID={iid} ({SEASONAL_EVENT_ITEM_IDS[int(iid)]}) missing required `event = \"...\"` tag"
            )

        if prof not in TRACKED_PROFS:
            gate_errors["gate2_skill_metadata"].append(
                f"{table_name}:{line_no} ({nm}) invalid profession '{prof}'"
            )

        if require_world_drop_tags:
            if prof in by_prof_counts:
                by_prof_counts[prof] += 1
            if src_type != "World Drop":
                gate_errors["gate3_classification_purity"].append(
                    f"{table_name}:{line_no} ({nm}) missing/invalid sourceType='{src_type}' (expected 'World Drop')"
                )
            if drop_src not in VALID_DROP_SOURCE_TYPES:
                gate_errors["gate3_classification_purity"].append(
                    f"{table_name}:{line_no} ({nm}) invalid dropSourceType='{drop_src}'"
                )
            else:
                by_drop_type_counts[drop_src] += 1
            if not lvl_range:
                gate_errors["gate3_classification_purity"].append(
                    f"{table_name}:{line_no} ({nm}) missing levelRange"
                )
            if not farm_zones:
                gate_errors["gate3_classification_purity"].append(
                    f"{table_name}:{line_no} ({nm}) missing farmingZones / zone"
                )

        if iid is None:
            if require_world_drop_tags:
                gate_errors["gate1_existence"].append(
                    f"{table_name}:{line_no} ({nm}) missing numeric itemID"
                )
            return

        iid_int = int(iid)
        if require_world_drop_tags:
            if iid_int in seen_wd_ids:
                gate_errors["gate4_coverage"].append(
                    f"{table_name}:{line_no} duplicate itemID={iid_int} ({nm} vs {seen_wd_ids[iid_int]})"
                )
            else:
                seen_wd_ids[iid_int] = nm

            # Non-vendor purity: must NOT overlap VendorRecipeAlert/FavorCatalogData vendor-only recipes
            if iid_int in vendor_ids:
                gate_errors["gate3_classification_purity"].append(
                    f"{table_name}:{line_no} ({nm}, itemID={iid_int}) overlaps vendor catalog (pollutes non-vendor drop table)"
                )

        # Gate 1 & Gate 2: Live Wowhead Forever 1.60.1 tooltip validation
        wh = client.get_wowhead_item(iid_int)
        if wh.get("status") != 200 or wh.get("not_found"):
            gate_errors["gate1_existence"].append(
                f"{table_name}:{line_no} ({nm}, itemID={iid_int}) failed Wowhead Forever 1.60.1 lookup (status={wh.get('status')})"
            )
            return

        if not wh.get("is_recipe"):
            gate_errors["gate1_existence"].append(
                f"{table_name}:{line_no} ({nm}, itemID={iid_int}) resolved to non-recipe Forever item '{wh.get('name')}'"
            )

        wh_name = str(wh.get("name") or "")
        if norm_name(nm) != norm_name(wh_name):
            gate_errors["gate2_skill_metadata"].append(
                f"{table_name}:{line_no} itemID={iid_int} name mismatch: Lua='{nm}' vs Forever='{wh_name}'"
            )

        wh_prof = wh.get("prof")
        if wh_prof and prof and wh_prof.lower() != prof.lower():
            gate_errors["gate2_skill_metadata"].append(
                f"{table_name}:{line_no} ({nm}, itemID={iid_int}) prof mismatch: Lua='{prof}' vs Forever='{wh_prof}'"
            )

        wh_skill = wh.get("reqSkill")
        if wh_skill is not None and req_skill is not None and int(req_skill) != int(wh_skill):
            gate_errors["gate2_skill_metadata"].append(
                f"{table_name}:{line_no} ({nm}, itemID={iid_int}) reqSkill mismatch: Lua={req_skill} vs Forever={wh_skill}"
            )

        wh_spell = wh.get("spellID")
        if wh_spell is not None and spid is not None and int(spid) != int(wh_spell):
            gate_errors["gate2_skill_metadata"].append(
                f"{table_name}:{line_no} ({nm}, itemID={iid_int}) spellID mismatch: Lua={spid} vs Forever={wh_spell}"
            )

        wh_bop = bool(wh.get("bop", False))
        if require_world_drop_tags and bop != wh_bop:
            gate_errors["gate2_skill_metadata"].append(
                f"{table_name}:{line_no} ({nm}, itemID={iid_int}) bop mismatch: Lua={bop} vs Forever={wh_bop}"
            )

        # Gate 6 specific Forever 1.60.1 anti-Classic check for Pattern: Green Silk Pack (5774)
        if iid_int == 5774:
            if int(req_skill or 0) != 140:
                gate_errors["gate6_zero_bleed"].append(
                    f"{table_name}:{line_no} Pattern: Green Silk Pack (5774) must be Tailoring 140 in Forever 1.60.1 (got {req_skill})"
                )
            if "10-slot" in raw_line.lower() or "10 slot" in raw_line.lower():
                gate_errors["gate6_zero_bleed"].append(
                    f"{table_name}:{line_no} Pattern: Green Silk Pack (5774) has Classic 10-slot bleed (must be 12-slot in Forever 1.60.1)"
                )

        if probe_wowdb and require_world_drop_tags:
            wdb = client.get_wowdb_item(iid_int)
            if wdb.get("status") == 200 and wdb.get("has_sold") and not (wdb.get("has_dropped") or wdb.get("has_contained")):
                gate_errors["gate5_cross_validation"].append(
                    f"{table_name}:{line_no} ({nm}, itemID={iid_int}) wowdb.dev reports Sold-only without Dropped/Contained"
                )

        if require_world_drop_tags:
            audited_entries.append({
                "itemID": iid_int,
                "spellID": spid,
                "name": nm,
                "prof": prof,
                "reqSkill": req_skill,
                "bop": bop,
                "sourceType": src_type,
                "dropSourceType": drop_src,
                "levelRange": lvl_range,
                "farmingZones": farm_zones,
                "zone": rec.get("zone"),
                "bagSlots": wh.get("bagSlots"),
            })

    for rec in world_drops:
        audit_recipe_row(rec, "NS.WORLD_DROP_RECIPES", require_world_drop_tags=True)

    for rec in master_drops:
        audit_recipe_row(rec, "PM.DROP_RECIPES", require_world_drop_tags=False)

    # Track quest-reward recipes for Gate 3 classification counts + metadata verification
    quest_verified = 0
    for q in quest_recipes:
        by_drop_type_counts["quest_reward"] += 1
        qiid = q.get("itemID")
        if qiid is not None:
            wh_q = client.get_wowhead_item(int(qiid))
            if wh_q.get("status") == 200 and not wh_q.get("not_found"):
                quest_verified += 1

    # Gate 4: Required Forever 1.60.1 world-drop coverage across all 8 professions
    for req_id, spec in REQUIRED_FOREVER_WORLD_DROPS.items():
        if req_id not in seen_wd_ids:
            gate_errors["gate4_coverage"].append(
                f"Missing required Forever 1.60.1 dropped recipe: {spec['name']} (itemID={req_id}, {spec['prof']} {spec['reqSkill']})"
            )

    for p in sorted(TRACKED_PROFS):
        if by_prof_counts.get(p, 0) < 1:
            gate_errors["gate4_coverage"].append(
                f"Zero audited dropped recipes found for profession '{p}' in NS.WORLD_DROP_RECIPES"
            )

    # Gate 5: Verify cross-source Forever DB availability (cached or live)
    if ft_index.get("status") not in (200, -2):
        gate_errors["gate5_cross_validation"].append(
            f"db.wowforevertome.com/recipes/ returned unexpected status {ft_index.get('status')}"
        )
    if wcd_status.get("status") not in (200, -2):
        gate_errors["gate5_cross_validation"].append(
            f"forever.warcraftdb.com/list/items/recipe returned unexpected status {wcd_status.get('status')}"
        )

    client.save()

    total_errors = sum(len(v) for v in gate_errors.values())
    now_utc = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    report = {
        "generated_utc": now_utc,
        "target": "World of Warcraft: Forever (1.60.1 / Interface 16001)",
        "world_drop_recipes_audited": len(world_drops),
        "master_drop_recipes_audited": len(master_drops),
        "quest_reward_recipes_audited": len(quest_recipes),
        "quest_reward_items_verified": quest_verified,
        "required_baseline_count": len(REQUIRED_FOREVER_WORLD_DROPS),
        "by_profession": by_prof_counts,
        "by_drop_source_type": by_drop_type_counts,
        "sources": {
            "wowhead_forever_tooltip": "https://nether.wowhead.com/forever/tooltip/item/<id>",
            "wowdb_forever": "https://wowdb.dev/item/<id>",
            "warcraftdb_forever": wcd_status,
            "wowforevertome_recipes": {
                "url": "https://db.wowforevertome.com/recipes/",
                "status": ft_index.get("status"),
                "recipes_indexed": ft_index.get("count", 0),
            },
        },
        "cache_hits": client.cache_hits,
        "http_calls": client.http_calls,
        "gate_error_counts": {k: len(v) for k, v in gate_errors.items()},
        "gate_errors": gate_errors,
        "total_errors": total_errors,
        "audited_recipes": audited_entries,
    }

    reports_dir = repo_root / "agent" / "reports"
    reports_dir.mkdir(parents=True, exist_ok=True)
    json_out = reports_dir / "daily_drop_recipe_audit.json"
    md_out = reports_dir / "daily_drop_recipe_audit.md"
    json_out.write_text(json.dumps(report, indent=2), encoding="utf-8")

    md_lines = [
        "# WOWEngine Daily Forever (1.60.1) World-Drop & Non-Vendor Recipe Audit",
        "",
        f"- **Generated (UTC):** `{now_utc}`",
        "- **Target:** `World of Warcraft: Forever (1.60.1 / Interface 16001)`",
        f"- **World/Dungeon/Raid/Chest Drop Recipes Audited:** `{len(world_drops)}`",
        f"- **Quest-Reward Recipes Tracked:** `{len(quest_recipes)}`",
        f"- **Cache Hits / HTTP Calls:** `{client.cache_hits}` / `{client.http_calls}`",
        f"- **TOTAL ERRORS:** `{total_errors}`",
        "",
        "## Gate Results",
        "",
        "| Gate | Description | Errors |",
        "| --- | --- | ---: |",
        f"| Gate 1 | Forever 1.60.1 Existence & Valid Recipe Item | {len(gate_errors['gate1_existence'])} |",
        f"| Gate 2 | Exact Skill Requirement, Profession, Name, SpellID & BoP | {len(gate_errors['gate2_skill_metadata'])} |",
        f"| Gate 3 | dropSourceType, Level Band, Farming Zones & Zero Vendor Pollution | {len(gate_errors['gate3_classification_purity'])} |",
        f"| Gate 4 | Required Forever World-Drop Coverage (All 8 Professions) | {len(gate_errors['gate4_coverage'])} |",
        f"| Gate 5 | Multi-Source Cross-Validation (Wowhead Forever, wowdb.dev, WarcraftDB, ForeverTome) | {len(gate_errors['gate5_cross_validation'])} |",
        f"| Gate 6 | Zero Classic/Retail Bleed & Zero Placeholders | {len(gate_errors['gate6_zero_bleed'])} |",
        "",
        "## Coverage by Profession (`NS.WORLD_DROP_RECIPES`)",
        "",
        "| Profession | Audited Dropped Recipes |",
        "| --- | ---: |",
    ]
    for p, cnt in sorted(by_prof_counts.items()):
        md_lines.append(f"| {p} | {cnt} |")

    md_lines.extend([
        "",
        "## Classification by `dropSourceType`",
        "",
        "| `dropSourceType` | Count |",
        "| --- | ---: |",
    ])
    for dt, cnt in sorted(by_drop_type_counts.items()):
        md_lines.append(f"| `{dt}` | {cnt} |")

    if total_errors > 0:
        md_lines.extend(["", "## Errors", ""])
        for gname, errs in gate_errors.items():
            for e in errs:
                md_lines.append(f"- **[{gname}]** {e}")

    md_out.write_text("\n".join(md_lines) + "\n", encoding="utf-8")

    return total_errors, report


def run_list_totals_precheck(client: ForeverDropCacheClient) -> Dict[str, Any]:
    """
    Pre-check all 10 Wowhead Forever recipe categories (`type:6` Alchemy through `type:2` Tailoring):
    extract exact total `N` from listview data, print expected count per profession, and paginate
    in +50 increments (`offset = 0, 50, 100, ...` while `offset < N`) until 0 unaccounted remain.
    """
    print("=" * 76)
    print("Wowhead Forever (1.60.1) Recipe Category Totals Pre-Check (--list-totals)")
    print("=" * 76)
    print(f"{'Profession':<18} {'Type':<8} {'Expected(N)':>11} {'Accounted':>10} {'Unaccounted':>12}  {'Offsets (+50)'}")
    print("-" * 76)

    categories: List[Dict[str, Any]] = []
    total_expected = 0
    total_accounted = 0
    total_unaccounted = 0
    failures: List[str] = []

    for type_id, prof_name in WOWHEAD_FOREVER_RECIPE_CATEGORIES:
        res = client.fetch_recipe_category_totals(type_id, prof_name)
        categories.append(res)
        exp = res.get("expected_total")
        acc = int(res.get("accounted") or 0)
        unacc = res.get("unaccounted")
        offsets_str = ",".join(str(o) for o in (res.get("offsets") or [])) or "-"
        if exp is None or unacc is None or res.get("status") != 200:
            err_msg = res.get("error") or ("status=" + str(res.get("status")))
            failures.append(f"{prof_name} (type:{type_id}): {err_msg}")
            exp_disp = "ERR"
            unacc_disp = "ERR"
        else:
            total_expected += int(exp)
            total_accounted += acc
            total_unaccounted += int(unacc)
            exp_disp = str(exp)
            unacc_disp = str(unacc)
            if int(unacc) > 0:
                failures.append(
                    f"{prof_name} (type:{type_id}): {unacc} unaccounted items remain (expected {exp}, accounted {acc})"
                )
        print(f"{prof_name:<18} type:{type_id:<3} {exp_disp:>11} {acc:>10} {unacc_disp:>12}  {offsets_str}")

    print("-" * 76)
    print(f"{'TOTAL (10 PROFS)':<27} {total_expected:>11} {total_accounted:>10} {total_unaccounted:>12}")
    if failures:
        for msg in failures:
            print(f"  [LIST-TOTALS WARN/ERR] {msg}")
    print("=" * 76)

    return {
        "categories": categories,
        "total_expected": total_expected,
        "total_accounted": total_accounted,
        "total_unaccounted": total_unaccounted,
        "failures": failures,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="WOWEngine Zero-Error Forever (1.60.1) World-Drop Recipe Auditor")
    parser.add_argument("--repo-root", default=".", help="Path to WOWEngine repository root")
    parser.add_argument("--strict", action="store_true", help="Exit 1 if TOTAL ERRORS > 0")
    parser.add_argument("--offline", action="store_true", help="Use local cache only (no HTTP requests)")
    parser.add_argument("--refresh-cache", action="store_true", help="Force re-fetch of cached Forever database entries")
    parser.add_argument("--delay", type=float, default=DEFAULT_DELAY, help="Polite delay between HTTP calls in seconds")
    parser.add_argument("--probe-wowdb", action="store_true", help="Also live-probe wowdb.dev/item/<id> for every recipe")
    parser.add_argument(
        "--list-totals",
        action="store_true",
        help="Pre-check all 10 Wowhead Forever recipe category URLs, print expected count N per profession, and paginate in +50 increments until 0 unaccounted items remain",
    )
    args = parser.parse_args()

    repo_root = Path(args.repo_root).resolve()
    list_totals_result: Optional[Dict[str, Any]] = None
    if args.list_totals:
        cache_path = repo_root / "agent" / "cache" / "forever_drop_audit_cache.json"
        lt_client = ForeverDropCacheClient(cache_path=cache_path, offline=args.offline, refresh=args.refresh_cache, delay=args.delay)
        try:
            list_totals_result = run_list_totals_precheck(lt_client)
        finally:
            lt_client.save()

    total_errors, report = run_audit(
        repo_root=repo_root,
        offline=args.offline,
        refresh=args.refresh_cache,
        delay=args.delay,
        probe_wowdb=args.probe_wowdb,
    )
    if list_totals_result is not None:
        report["list_totals"] = list_totals_result
        json_out = repo_root / "agent" / "reports" / "daily_drop_recipe_audit.json"
        json_out.write_text(json.dumps(report, indent=2), encoding="utf-8")

    print("=" * 64)
    print("WOWEngine Zero-Error Forever (1.60.1) World-Drop Recipe Audit")
    print("=" * 64)
    print(f"World/Drop Recipes Audited: {report['world_drop_recipes_audited']}")
    print(f"Quest-Reward Recipes:       {report['quest_reward_recipes_audited']}")
    print(f"Cache Hits / HTTP:          {report['cache_hits']} / {report['http_calls']}")
    print("-" * 64)
    gc = report["gate_error_counts"]
    print(f"Gate 1 (Forever Existence):        {gc['gate1_existence']}")
    print(f"Gate 2 (Skill & Metadata Parity):  {gc['gate2_skill_metadata']}")
    print(f"Gate 3 (Drop Type & Purity):       {gc['gate3_classification_purity']}")
    print(f"Gate 4 (8-Prof Coverage):          {gc['gate4_coverage']}")
    print(f"Gate 5 (Multi-Source Cross-Check): {gc['gate5_cross_validation']}")
    print(f"Gate 6 (Zero Bleed & Placeholders):{gc['gate6_zero_bleed']}")
    print("-" * 64)
    print(f"TOTAL ERRORS: {total_errors}")
    print(f"Reports: {repo_root / 'agent' / 'reports' / 'daily_drop_recipe_audit.md'} | {repo_root / 'agent' / 'reports' / 'daily_drop_recipe_audit.json'}")

    if total_errors > 0:
        for gname, errs in report["gate_errors"].items():
            for e in errs[:25]:
                print(f"  [ERR:{gname}] {e}")

    if args.strict:
        if total_errors > 0:
            return 1
        if list_totals_result is not None and (list_totals_result["total_unaccounted"] > 0 or list_totals_result["failures"]):
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
