#!/usr/bin/env python3
"""
WOWEngine — Ms. Herman's Zero-Error Forever Vendor & Recipe Auditor
===================================================================
Target: EXCLUSIVELY World of Warcraft: Forever (1.60.1 / Interface 16001).
Zero Classic Era, SoD, TBC, WotLK, Cataclysm, MoP, or Retail fallbacks.

Compliance & Packaging Notice:
  - 100% Blizzard TOS compliant: runs strictly offline/build-time in Python
    under `agent/` (excluded from release ZIP via `.pkgmeta`).
  - Zero runtime HTTP in Lua; zero /run or /script macros.
  - Polite deterministic rate-limiting with local JSON cache
    (`agent/cache/forever_audit_cache.json`).

Authority Hierarchy:
  1. Highest Authority (optional `--merge-savedvars <path-to-WOWEngine.lua>`):
     Live in-game `WOWEngineDB.VendorAuditLog` MERCHANT_SHOW captures.
  2. Primary Database Authority:
     - https://www.wowhead.com/forever/database
     - https://www.wowhead.com/forever/items/recipes
     - https://nether.wowhead.com/forever/tooltip/npc/<npcID>
     - https://www.wowhead.com/forever/item=<itemID>&xml
  3. Cross-Validation Points (never Classic fallbacks):
     - https://wowdb.dev/npc/<npcID>
     - https://forever.warcraftdb.com/list/items/recipe
     - https://forever.warcraftdb.com/list/items

Hard-Fail Gates (exit 1 if TOTAL ERRORS > 0; exit 0 ONLY when TOTAL ERRORS: 0):
  Gate 1: Forever Existence (numeric npcID + Wowhead Forever + wowdb.dev / live log)
  Gate 2: Active Vendor Role (active vendor selling >= 1 crafting recipe)
  Gate 3: Zone, Subzone & Coords (<= 3.5 map units + indoor locationNote)
  Gate 4: Recipe Metadata & Faction Parity (itemID, spellID, reqSkill, prof, bop, Favor parity)
  Gate 5: Guaranteed vs. Limited-Supply Split (limitedSupply flag + default-off opt-in)
  Gate 6: Zero Classic Bleed & Zero Placeholders

Usage:
  python agent/forever_vendor_audit.py --repo-root . --strict
  python agent/forever_vendor_audit.py --repo-root . --strict --list-totals
  python agent/forever_vendor_audit.py --repo-root . --strict --merge-savedvars path/to/WOWEngine.lua
"""

from __future__ import annotations

import argparse
import html
import json
import math
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Set, Tuple

USER_AGENT = "WOWEngine-Forever-Audit/1.60 (+https://github.com/IllusoryBias/WOWEngine)"
HTTP_TIMEOUT = 20
DEFAULT_DELAY = 0.20
COORD_TOLERANCE = 3.5

ALLOWED_HOSTS: Set[str] = {
    "www.wowhead.com",
    "nether.wowhead.com",
    "wowdb.dev",
    "forever.warcraftdb.com",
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

# Wowhead Forever numeric map.zone ID -> canonical WoW: Forever zone name
WOWHEAD_ZONE_ID_TO_NAME: Dict[int, str] = {
    1: "Dun Morogh",
    3: "Badlands",
    4: "Blasted Lands",
    8: "Swamp of Sorrows",
    10: "Duskwood",
    11: "Wetlands",
    12: "Elwynn Forest",
    14: "Durotar",
    15: "Dustwallow Marsh",
    16: "Azshara",
    17: "The Barrens",
    28: "Western Plaguelands",
    33: "Stranglethorn Vale",
    36: "Alterac Mountains",
    38: "Loch Modan",
    40: "Westfall",
    41: "Deadwind Pass",
    44: "Redridge Mountains",
    45: "Arathi Highlands",
    46: "Burning Steppes",
    47: "The Hinterlands",
    51: "Searing Gorge",
    85: "Tirisfal Glades",
    130: "Silverpine Forest",
    139: "Eastern Plaguelands",
    141: "Teldrassil",
    148: "Darkshore",
    215: "Mulgore",
    267: "Hillsbrad Foothills",
    331: "Ashenvale",
    357: "Feralas",
    361: "Felwood",
    400: "Thousand Needles",
    405: "Desolace",
    406: "Stonetalon Mountains",
    440: "Tanaris",
    490: "Un'Goro Crater",
    493: "Moonglade",
    618: "Winterspring",
    1377: "Silithus",
    1497: "Undercity",
    1519: "Stormwind",
    1537: "Ironforge",
    1584: "Blackrock Depths",
    1637: "Orgrimmar",
    1638: "Thunder Bluff",
    1657: "Darnassus",
    2557: "Dire Maul",
    16593: "Zephras Isle",
    16601: "Riverglades",
}

ZONE_ALIASES: Dict[str, str] = {
    "stormwind city": "stormwind",
    "stranglethorn": "stranglethorn vale",
    "hinterlands": "the hinterlands",
    "stonetalon": "stonetalon mountains",
    "barrens": "the barrens",
    "northern barrens": "the barrens",
    "dire maul": "feralas",  # Shen'dralar Provisioner is in Dire Maul West (Feralas)
}

# Paired Horde <-> Alliance Merchant's Favor profession vendors (must maintain 100% recipe parity)
FAVOR_CAMP_PAIRS: List[Tuple[str, str, str]] = [
    ("Alchemy", "Apothecary Durelle", "Nina Surefire"),
    ("Blacksmithing", "Gor'mak", "Stondry Darkhammer"),
    ("Enchanting", "Beneris", "Alynsia"),
    ("Engineering", "Fizzlefuse", "Fritz Fizzle"),
    ("Leatherworking", "Pawani", "Daniel Stitchsong"),
    ("Tailoring", "Jim'bek", "Mivin Shadowweave"),
    ("Cooking", "Aza'bek", "Kalsey Sanden"),
]

# NPCs known to stand indoors / in caves / multi-floor structures / instances -> require non-empty locationNote
INDOOR_REQUIRED_NPCS: Set[int] = {
    2819,   # Tunkk (Inside the house with a hole in the roof, Hammerfall)
    3522,   # Constance Brisboise (Cold Hearth Manor / Brill)
    9499,   # Plugger Spazzring (The Grim Guzzler, Blackrock Depths)
    12944,  # Lokhtos Darkbargainer (The Grim Guzzler, Blackrock Depths)
    14371,  # Shen'dralar Provisioner (Dire Maul West Library)
    254151, # Vayn Moongaze (Nightclaw Cavern, Zephras Isle)
}

# Subtitles that explicitly indicate a non-recipe-vendor NPC role
NON_VENDOR_SUBTITLES: Set[str] = {
    "adventurer",
    "inventory intake",
    "skinning trainer",
    "herbalism trainer",
    "mining trainer",
    "alchemy trainer",
    "blacksmithing trainer",
    "enchanting trainer",
    "engineering trainer",
    "leatherworking trainer",
    "tailoring trainer",
    "cooking trainer",
    "fishing trainer",
    "first aid trainer",
}

# Known explicitly forbidden / purged non-recipe-vendor NPC IDs
PURGED_NON_VENDOR_IDS: Dict[int, str] = {
    263664: "Raan Wildwind is a quest giver (Adventurer), not a recipe vendor",
    256386: "Dokimi is a supply-crate turn-in NPC (Inventory Intake), not a recipe vendor",
    3010: "Mani Winterhoof sells only Alchemy vials (0 recipes)",
    12027: "Tukk is a Shadowprey Village General Goods vendor (0 recipes)",
    7089: "Mooranta is a Thunder Bluff Skinning Trainer (0 recipes)",
    3090: "Gerald Crawley is a Poison/Rogue supplier (0 crafting recipes)",
    256384: "Gishah is a reputation quartermaster / supply hub NPC without crafting recipes",
    3572: "Zizzek sells only fishing/trade goods (0 crafting recipes)",
}

# Vendors whose cataloged recipe stock in Forever 1.60.1 is limited-supply / camped BoE
LIMITED_SUPPLY_REQUIRED_NPCS: Set[int] = {
    2819,   # Tunkk — Pattern: Raptor Hide Harness (limited supply BoE)
}

CANONICAL_FOREVER_PROFS: Set[str] = {
    "Alchemy",
    "Blacksmithing",
    "Cooking",
    "Enchanting",
    "Engineering",
    "First Aid",
    "Fishing",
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
    "expert first aid",
    "expert fishing",
    "expert cookbook",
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

    # Fallback parser for JS object literals with unquoted keys (e.g. {id:5774,name:"..."})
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


def norm_zone(z: str) -> str:
    s = re.sub(r"\s+", " ", (z or "").strip().lower())
    return ZONE_ALIASES.get(s, s)


def norm_name(s: str) -> str:
    return re.sub(r"\s+", " ", (s or "").strip().lower())


def norm_recipe_key(name: str) -> str:
    s = norm_name(name)
    s = re.sub(r"^(recipe|pattern|plans|formula|schematic|manual)\s*:\s*", "", s)
    return s.strip()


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


# ============================================================
# LOCAL DETERMINISTIC CACHE & RATE-LIMITED HTTP CLIENT
# ============================================================

class ForeverCacheClient:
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
            "wowhead_npc": {},
            "wowhead_item": {},
            "wowdb_npc": {},
            "warcraftdb_status": {},
            "wowhead_recipe_list_totals": {},
        }
        if cache_path.is_file():
            try:
                loaded = json.loads(cache_path.read_text(encoding="utf-8"))
                if isinstance(loaded, dict):
                    for k in ("meta", "wowhead_npc", "wowhead_item", "wowdb_npc", "warcraftdb_status", "wowhead_recipe_list_totals"):
                        if isinstance(loaded.get(k), dict):
                            if k in ("wowhead_npc", "wowhead_item", "wowdb_npc", "wowhead_recipe_list_totals"):
                                # Never keep transient rate-limit / network errors (403, 429, -1) in cache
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

        # Step through +50 increments: offset = 0, 50, 100, ... while offset < N
        if total_n == 0:
            offsets_processed.append(0)
        else:
            offset = 0
            while offset < total_n:
                offsets_processed.append(offset)
                if offset == 0:
                    page_items = base_items[:LISTVIEW_PAGE_SIZE] if len(base_items) >= total_n else base_items
                elif len(base_items) >= total_n:
                    # Base listview payload already delivered all N entries; account in +50 slices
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

    def get_wowhead_npc(self, npc_id: int) -> Dict[str, Any]:
        key = str(npc_id)
        bucket = self.data["wowhead_npc"]
        if not self.refresh and key in bucket:
            self.cache_hits += 1
            return bucket[key]
        if self.offline:
            return {"status": -2, "error": "offline_cache_miss"}

        url = f"https://nether.wowhead.com/forever/tooltip/npc/{npc_id}"
        status, body = self._http_get(url)
        rec: Dict[str, Any] = {"status": status, "url": url}
        if status == 200:
            try:
                payload = json.loads(body)
                rec["name"] = payload.get("name")
                tooltip = payload.get("tooltip") or ""
                # Extract subtitle (second <tr><td>...</td></tr> if not Level ...)
                cells = re.findall(r"<td>(.*?)</td>", tooltip, re.S)
                clean_cells = [html.unescape(re.sub(r"<[^>]+>", "", c)).strip() for c in cells]
                rec["tooltip_lines"] = clean_cells
                subtitle = ""
                if len(clean_cells) >= 2 and not clean_cells[1].startswith("Level "):
                    subtitle = clean_cells[1]
                rec["subtitle"] = subtitle
                map_obj = payload.get("map") if isinstance(payload.get("map"), dict) else {}
                zone_id = map_obj.get("zone")
                rec["zone_id"] = zone_id
                rec["zone_name"] = WOWHEAD_ZONE_ID_TO_NAME.get(zone_id) if isinstance(zone_id, int) else None
                coords_raw = map_obj.get("coords") if isinstance(map_obj.get("coords"), dict) else {}
                all_coords: List[List[float]] = []
                floors: List[str] = []
                for fl, pts in coords_raw.items():
                    floors.append(str(fl))
                    if isinstance(pts, list):
                        for pt in pts:
                            if isinstance(pt, list) and len(pt) >= 2:
                                all_coords.append([float(pt[0]), float(pt[1])])
                rec["coords"] = all_coords
                rec["floors"] = floors
            except Exception as e:
                rec["parse_error"] = str(e)
        else:
            rec["error"] = body[:200]
        bucket[key] = rec
        self._maybe_checkpoint()
        return rec

    def get_wowdb_npc(self, npc_id: int) -> Dict[str, Any]:
        key = str(npc_id)
        bucket = self.data["wowdb_npc"]
        if not self.refresh and key in bucket:
            self.cache_hits += 1
            return bucket[key]
        if self.offline:
            return {"status": -2, "error": "offline_cache_miss"}

        url = f"https://wowdb.dev/npc/{npc_id}"
        status, body = self._http_get(url)
        rec: Dict[str, Any] = {"status": status, "url": url}
        if status == 200:
            m_title = re.search(r"<title>(.*?)</title>", body, re.S)
            title = html.unescape(m_title.group(1)).strip() if m_title else ""
            low_title = title.lower()
            low_body_head = body[:4096].lower()
            # Detect Cloudflare Access / third-party login wall (never misparse sign-in title as an NPC name or pollute cache)
            if "cloudflare access" in low_title or "cloudflareaccess.com" in low_body_head or low_title.startswith("sign in"):
                rec["status"] = 403
                rec["auth_walled"] = True
                rec["error"] = f"wowdb.dev gated behind auth wall ({title})"
                return rec
            rec["name"] = re.sub(r"\s*·\s*wowdb\s*$", "", title).strip()
            m_desc = re.search(r'<meta name="description" content="([^"]*)"', body)
            rec["description"] = html.unescape(m_desc.group(1)).strip() if m_desc else ""
            # Check if Sells table exists and extract item IDs & names
            sells_idx = body.find(">Sells<")
            sells_items: List[Dict[str, Any]] = []
            if sells_idx != -1:
                sells_chunk = body[sells_idx:]
                # Stop at next major section heading if any
                next_h2 = sells_chunk.find("<h2", 10)
                if next_h2 != -1:
                    sells_chunk = sells_chunk[:next_h2]
                seen_ids: Set[int] = set()
                for m_it in re.finditer(r'href="/item/(\d+)(?:/[^"]*)?"[^>]*>(.*?)</a>', sells_chunk, re.S):
                    iid = int(m_it.group(1))
                    iname = html.unescape(re.sub(r"<[^>]+>", "", m_it.group(2))).strip()
                    if iid not in seen_ids and iname:
                        seen_ids.add(iid)
                        sells_items.append({"itemID": iid, "name": iname})
            rec["has_sells_table"] = sells_idx != -1
            rec["sells"] = sells_items
            rec["sells_recipe_count"] = sum(
                1 for it in sells_items
                if any(it["name"].lower().startswith(p) for p in RECIPE_NAME_PREFIXES)
            )
            # Seen-in zones
            m_seen = re.search(r"Seen in</dt><dd[^>]*>(.*?)</dd>", body, re.S)
            if m_seen:
                rec["seen_in"] = html.unescape(re.sub(r"<[^>]+>", " ", m_seen.group(1))).strip()
        else:
            rec["error"] = body[:200]
        bucket[key] = rec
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

        # Primary: Wowhead Forever tooltip JSON API (reliable, zero CloudFront WAF rate-limit)
        tip_url = f"https://nether.wowhead.com/forever/tooltip/item/{item_id}"
        status, body = self._http_get(tip_url)
        rec: Dict[str, Any] = {"status": status, "url": f"https://www.wowhead.com/forever/item={item_id}&xml", "tooltip_url": tip_url}
        if status == 200:
            try:
                payload = json.loads(body)
                if not isinstance(payload, dict) or not payload.get("name"):
                    rec["not_found"] = True
                else:
                    rec["name"] = str(payload.get("name") or "").strip()
                    tip = str(payload.get("tooltip") or "")
                    rec["bop"] = "binds when picked up" in tip.lower()
                    m_req = re.search(r"Requires\s+(?:<a[^>]*>)?([A-Za-z ]+?)(?:</a>)?\s*\((\d+)\)", tip)
                    if m_req:
                        rec["prof"] = m_req.group(1).strip()
                        rec["reqSkill"] = int(m_req.group(2))
                    m_sp = re.search(r"Use:\s*<a[^>]*spell=(\d+)[^>]*>Teaches you", tip, re.I)
                    if not m_sp:
                        m_sp = re.search(r"spell=(\d+)", tip)
                    if m_sp:
                        rec["spellID"] = int(m_sp.group(1))
                    m_rep = re.search(r"Requires\s+([A-Za-z' ]+?)\s*-\s*(Neutral|Friendly|Honored|Revered|Exalted)", tip)
                    if m_rep:
                        rec["rep_faction"] = m_rep.group(1).strip()
                        rec["standing"] = m_rep.group(2).strip()
                    # Infer class_id = 9 if recipe/book tooltip teaches a spell or matches recipe prefixes
                    low_nm = rec["name"].lower()
                    if any(low_nm.startswith(p) for p in RECIPE_NAME_PREFIXES) or ("teaches you" in tip.lower()):
                        rec["class_id"] = 9
                        rec["class_name"] = "Recipes"
                    else:
                        rec["class_id"] = 0
                        rec["class_name"] = "Other"
            except Exception as e:
                rec["parse_error"] = str(e)
        elif status == 404:
            rec["not_found"] = True
        else:
            # Fallback to Wowhead Forever XML endpoint
            xml_url = f"https://www.wowhead.com/forever/item={item_id}&xml"
            status2, body2 = self._http_get(xml_url)
            rec["status"] = status2
            if status2 == 200 and "<item " in body2:
                try:
                    root = ET.fromstring(body2)
                    item_el = root.find("item")
                    if item_el is None:
                        rec["not_found"] = True
                    else:
                        rec["name"] = (item_el.findtext("name") or "").strip()
                        cls_el = item_el.find("class")
                        sub_el = item_el.find("subclass")
                        rec["class_id"] = int(cls_el.attrib["id"]) if cls_el is not None and "id" in cls_el.attrib else None
                        rec["class_name"] = (cls_el.text or "").strip() if cls_el is not None else ""
                        rec["subclass_name"] = (sub_el.text or "").strip() if sub_el is not None else ""
                        tip = item_el.findtext("htmlTooltip") or ""
                        rec["bop"] = "binds when picked up" in tip.lower()
                        m_req = re.search(r"Requires\s+(?:<a[^>]*>)?([A-Za-z ]+?)(?:</a>)?\s*\((\d+)\)", tip)
                        if m_req:
                            rec["prof"] = m_req.group(1).strip()
                            rec["reqSkill"] = int(m_req.group(2))
                        m_sp = re.search(r"Use:\s*<a[^>]*spell=(\d+)[^>]*>Teaches you", tip, re.I)
                        if not m_sp:
                            m_sp = re.search(r"spell=(\d+)", tip)
                        if m_sp:
                            rec["spellID"] = int(m_sp.group(1))
                        m_rep = re.search(r"Requires\s+([A-Za-z' ]+?)\s*-\s*(Neutral|Friendly|Honored|Revered|Exalted)", tip)
                        if m_rep:
                            rec["rep_faction"] = m_rep.group(1).strip()
                            rec["standing"] = m_rep.group(2).strip()
                except Exception as e:
                    rec["parse_error"] = str(e)
            else:
                rec["not_found"] = True
                rec["error"] = body2[:200]
        if rec.get("status") not in (403, 429, -1, -2):
            bucket[key] = rec
            self._maybe_checkpoint()
        return rec

    def check_warcraftdb_endpoints(self) -> Dict[str, Any]:
        bucket = self.data["warcraftdb_status"]
        urls = [
            "https://forever.warcraftdb.com/list/items/recipe",
            "https://forever.warcraftdb.com/list/items",
        ]
        for u in urls:
            if not self.refresh and u in bucket:
                self.cache_hits += 1
                continue
            if self.offline:
                continue
            st, body = self._http_get(u)
            m_t = re.search(r"<title>(.*?)</title>", body, re.S)
            bucket[u] = {
                "status": st,
                "title": html.unescape(m_t.group(1)).strip() if m_t else "",
                "bytes": len(body),
            }
        return bucket


# ============================================================
# LUA PARSERS (FavorCatalogData.lua, VendorRecipeAlert.lua, SavedVars)
# ============================================================

def _strip_lua_comment(line: str) -> str:
    in_str = False
    quote_ch = ""
    i = 0
    while i < len(line):
        ch = line[i]
        if in_str:
            if ch == "\\" and i + 1 < len(line):
                i += 2
                continue
            if ch == quote_ch:
                in_str = False
        else:
            if ch in ('"', "'"):
                in_str = True
                quote_ch = ch
            elif ch == "-" and i + 1 < len(line) and line[i + 1] == "-":
                return line[:i]
        i += 1
    return line


def _extract_brace_block(text: str, start_brace_idx: int) -> Tuple[str, int]:
    depth = 0
    in_str = False
    quote_ch = ""
    i = start_brace_idx
    n = len(text)
    while i < n:
        ch = text[i]
        if in_str:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == quote_ch:
                in_str = False
        else:
            if ch in ('"', "'"):
                in_str = True
                quote_ch = ch
            elif ch == "-" and i + 1 < n and text[i + 1] == "-":
                nl = text.find("\n", i)
                if nl == -1:
                    break
                i = nl + 1
                continue
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    return text[start_brace_idx : i + 1], i + 1
        i += 1
    return text[start_brace_idx:], n


def _parse_kv_fields(snippet: str) -> Dict[str, Any]:
    """Parse flat key = value pairs from a Lua table literal (without nested tables)."""
    out: Dict[str, Any] = {}
    # String values
    for m in re.finditer(r'\b([A-Za-z_]\w*)\s*=\s*"((?:[^"\\]|\\.)*)"', snippet):
        out[m.group(1)] = m.group(2).replace('\\"', '"')
    # Numeric values
    for m in re.finditer(r"\b([A-Za-z_]\w*)\s*=\s*(-?\d+(?:\.\d+)?)\b", snippet):
        k = m.group(1)
        if k not in out:
            v = m.group(2)
            out[k] = float(v) if "." in v else int(v)
    # Boolean / nil values
    for m in re.finditer(r"\b([A-Za-z_]\w*)\s*=\s*(true|false|nil)\b", snippet):
        k = m.group(1)
        if k not in out:
            v = m.group(2)
            out[k] = True if v == "true" else (False if v == "false" else None)
    return out


def parse_favor_catalog(repo_root: Path) -> Tuple[Dict[str, Optional[int]], Dict[str, List[Dict[str, Any]]]]:
    path = repo_root / "FavorCatalogData.lua"
    if not path.is_file():
        return {}, {}
    text = path.read_text(encoding="utf-8", errors="replace")

    favor_ids: Dict[str, Optional[int]] = {}
    m_ids = re.search(r"NS\.FAVOR_VENDOR_NPC_IDS\s*=\s*\{", text)
    if m_ids:
        blk, _ = _extract_brace_block(text, m_ids.end() - 1)
        for line in blk.splitlines():
            clean = _strip_lua_comment(line)
            m = re.search(r"\b([a-z0-9_]+)\s*=\s*(\d+|nil)\b", clean)
            if m:
                favor_ids[m.group(1)] = None if m.group(2) == "nil" else int(m.group(2))

    favor_recipes: Dict[str, List[Dict[str, Any]]] = {}
    m_rec = re.search(r"NS\.FAVOR_RECIPES_BY_PROF\s*=\s*\{", text)
    if m_rec:
        blk, _ = _extract_brace_block(text, m_rec.end() - 1)
        for m_prof in re.finditer(r"\b([A-Za-z]+)\s*=\s*\{", blk):
            prof_name = m_prof.group(1)
            p_blk, _ = _extract_brace_block(blk, m_prof.end() - 1)
            recs: List[Dict[str, Any]] = []
            for line in p_blk.splitlines():
                clean = _strip_lua_comment(line).strip()
                if clean.startswith("{") and "name" in clean:
                    recs.append(_parse_kv_fields(clean))
            favor_recipes[prof_name] = recs

    return favor_ids, favor_recipes


def parse_vendor_catalog(
    repo_root: Path,
    favor_ids: Dict[str, Optional[int]],
    favor_recipes: Dict[str, List[Dict[str, Any]]],
) -> List[Dict[str, Any]]:
    path = repo_root / "VendorRecipeAlert.lua"
    text = path.read_text(encoding="utf-8", errors="replace")
    m_start = re.search(r"VRA\.VENDORS_BY_FACTION\s*=\s*\{", text)
    if not m_start:
        raise RuntimeError("Could not locate VRA.VENDORS_BY_FACTION in VendorRecipeAlert.lua")

    root_block, _ = _extract_brace_block(text, m_start.end() - 1)
    root_line_offset = text[: m_start.end() - 1].count("\n")

    vendors: List[Dict[str, Any]] = []
    for fac_name in ("Horde", "Alliance", "Neutral"):
        m_fac = re.search(rf"\b{fac_name}\s*=\s*\{{", root_block)
        if not m_fac:
            continue
        fac_block, _ = _extract_brace_block(root_block, m_fac.end() - 1)
        fac_line_offset = root_line_offset + root_block[: m_fac.end() - 1].count("\n")

        # Scan top-level entries inside faction block: [key] = { ... }
        i = 1
        n = len(fac_block)
        while i < n:
            # Skip comments
            if fac_block[i : i + 2] == "--":
                nl = fac_block.find("\n", i)
                i = n if nl == -1 else nl + 1
                continue
            if fac_block[i] == "[":
                # Find matching ] = {
                m_key = re.match(r"\[([^\]]+)\]\s*=\s*\{", fac_block[i:])
                if m_key:
                    raw_key = m_key.group(1).strip()
                    brace_pos = i + m_key.end() - 1
                    entry_block, next_i = _extract_brace_block(fac_block, brace_pos)
                    entry_line = fac_line_offset + fac_block[:i].count("\n") + 1

                    # Separate header fields from recipes = ...
                    m_rec_call = re.search(
                        r'recipes\s*=\s*BuildFactionFavorRecipes\s*\(\s*"([^"]+)"\s*,\s*"([^"]+)"\s*\)',
                        entry_block,
                    )
                    m_rec_tbl = re.search(r"\brecipes\s*=\s*\{", entry_block)

                    header_part = entry_block
                    recipes: List[Dict[str, Any]] = []
                    favor_prof_ref: Optional[str] = None
                    favor_rep_name: Optional[str] = None

                    if m_rec_call:
                        favor_prof_ref = m_rec_call.group(1)
                        favor_rep_name = m_rec_call.group(2)
                        header_part = entry_block[: m_rec_call.start()] + entry_block[m_rec_call.end() :]
                        for r in favor_recipes.get(favor_prof_ref, []):
                            rc = dict(r)
                            if rc.get("standing"):
                                rc["repNote"] = f"{favor_rep_name} - {rc['standing']}"
                            elif rc.get("currency"):
                                rc["repNote"] = favor_rep_name
                            recipes.append(rc)
                    elif m_rec_tbl:
                        r_blk, r_end = _extract_brace_block(entry_block, m_rec_tbl.end() - 1)
                        header_part = entry_block[: m_rec_tbl.start()] + entry_block[r_end:]
                        for rline in r_blk.splitlines():
                            clean = _strip_lua_comment(rline).strip()
                            if clean.startswith("{") and "name" in clean:
                                recipes.append(_parse_kv_fields(clean))

                    fields = _parse_kv_fields(header_part)

                    # Resolve ResolveFavorNpcID("slug", fallback)
                    m_rf = re.search(r'npcID\s*=\s*ResolveFavorNpcID\s*\(\s*"([^"]+)"\s*,\s*(\d+|nil)\s*\)', header_part)
                    if m_rf:
                        slug = m_rf.group(1)
                        fb = None if m_rf.group(2) == "nil" else int(m_rf.group(2))
                        live_id = favor_ids.get(slug)
                        fields["npcID"] = live_id if live_id is not None else fb
                        fields["_favor_slug"] = slug

                    vendors.append({
                        "faction": fac_name,
                        "key": raw_key,
                        "line": entry_line,
                        "npcID": fields.get("npcID"),
                        "name": fields.get("name", ""),
                        "zone": fields.get("zone", ""),
                        "subzone": fields.get("subzone", ""),
                        "x": fields.get("x"),
                        "y": fields.get("y"),
                        "prof": fields.get("prof", ""),
                        "currency": fields.get("currency"),
                        "repNote": fields.get("repNote"),
                        "note": fields.get("note"),
                        "locationNote": fields.get("locationNote"),
                        "limitedSupply": bool(fields.get("limitedSupply", False)),
                        "isFavorHub": bool(fields.get("isFavorHub", False)),
                        "favorProf": favor_prof_ref,
                        "recipes": recipes,
                    })
                    i = next_i
                    continue
            i += 1
    return vendors


def parse_savedvars_audit_log(sv_path: Optional[Path]) -> Dict[int, Dict[str, Any]]:
    """Parse optional WOWEngineDB.VendorAuditLog from a live SavedVariables/WOWEngine.lua file."""
    if not sv_path or not sv_path.is_file():
        return {}
    text = sv_path.read_text(encoding="utf-8", errors="replace")
    m = re.search(r'\["VendorAuditLog"\]\s*=\s*\{', text)
    if not m:
        return {}
    blk, _ = _extract_brace_block(text, m.end() - 1)
    entries: Dict[int, Dict[str, Any]] = {}
    i = 1
    n = len(blk)
    while i < n:
        m_k = re.match(r"\[(\d+|\"[^\"]+\")\]\s*=\s*\{", blk[i:])
        if m_k:
            sub_blk, next_i = _extract_brace_block(blk, i + m_k.end() - 1)
            rec = _parse_kv_fields(sub_blk.replace('["', "").replace('"]', ""))
            nid = rec.get("npcID")
            if isinstance(nid, int):
                entries[nid] = rec
            i = next_i
            continue
        i += 1
    return entries


# ============================================================
# 6 HARD-FAIL GATES AUDIT ENGINE
# ============================================================

def run_audit(
    repo_root: Path,
    client: ForeverCacheClient,
    savedvars_log: Dict[int, Dict[str, Any]],
) -> Dict[str, Any]:
    favor_ids, favor_recipes = parse_favor_catalog(repo_root)
    vendors = parse_vendor_catalog(repo_root, favor_ids, favor_recipes)

    # Touch cross-validation endpoints once (cached)
    warcraftdb_status = client.check_warcraftdb_endpoints()

    gates: Dict[str, List[Dict[str, Any]]] = {
        "gate1_existence": [],
        "gate2_vendor_role": [],
        "gate3_zone_coords": [],
        "gate4_metadata_parity": [],
        "gate5_limited_supply": [],
        "gate6_bleed_placeholders": [],
    }

    def err(gate: str, code: str, entity: str, message: str, file_ref: str = "VendorRecipeAlert.lua", line: Optional[int] = None) -> None:
        gates[gate].append({
            "code": code,
            "entity": entity,
            "file": file_ref,
            "line": line,
            "message": message,
        })

    # ------------------------------------------------------------
    # GATE 6: Zero Classic Bleed, Seasonal Event Tags & Zero Placeholders (file-wide)
    # ------------------------------------------------------------
    SEASONAL_EVENT_ITEM_IDS: Dict[int, str] = {
        # Feast of Winter Veil (Dec 15 - Jan 2; 1.60.1.71139 verified)
        17200: "Feast of Winter Veil",
        17201: "Feast of Winter Veil",
        17706: "Feast of Winter Veil",
        17709: "Feast of Winter Veil",
        17720: "Feast of Winter Veil",
        17722: "Feast of Winter Veil",
        17724: "Feast of Winter Veil",
        17725: "Feast of Winter Veil",
        34261: "Feast of Winter Veil",
        34262: "Feast of Winter Veil",
        34319: "Feast of Winter Veil",
        # Lunar Festival (Jan - Feb; 16 Classic + 12 verified Forever custom 286076..286087)
        **{iid: "Lunar Festival" for iid in range(21722, 21744)},
        **{iid: "Lunar Festival" for iid in range(286076, 286088)},
        # Pilgrim's Bounty (Nov)
        **{iid: "Pilgrim's Bounty" for iid in list(range(44858, 44863)) + list(range(46803, 46810))},
        # Midsummer Fire Festival (Jun - Jul)
        23326: "Midsummer Fire Festival",
        34410: "Midsummer Fire Festival",
    }
    # Verified WoW: Forever 1.60.1.71139 live backported Winter Veil recipe spellIDs (34261/34262/34319)
    VERIFIED_FOREVER_BACKPORT_SPELL_IDS = {44950, 44953, 44958}
    scan_files = [
        "VendorRecipeAlert.lua",
        "FavorCatalogData.lua",
        "MapPins.lua",
        "WaveTracker.lua",
        "ForeverSyncedRecipes.lua",
    ]
    bleed_patterns = [
        ("CLASSIC_BLEED_PROF", re.compile(r"\b(jewelcrafting|inscription)\b", re.I), "Non-Forever profession reference"),
        ("CLASSIC_BLEED_PREFIX", re.compile(r'"(design|technique):"', re.I), "Non-Forever recipe prefix"),
        ("CLASSIC_COMMENT_BLEED", re.compile(r"Classic\s*/|/\s*Classic|\+\s*Classic\s+fallbacks", re.I), "Classic fallback/header bleed string"),
        ("FABRICATED_NPC", re.compile(r"Riverglades Supply Quartermaster", re.I), "Fabricated placeholder NPC name"),
    ]
    for fname in scan_files:
        fpath = repo_root / fname
        if not fpath.is_file():
            continue
        for lineno, line in enumerate(fpath.read_text(encoding="utf-8", errors="replace").splitlines(), start=1):
            for code, pat, desc in bleed_patterns:
                if pat.search(line):
                    err("gate6_bleed_placeholders", code, f"{fname}:{lineno}", f"{desc}: `{line.strip()[:120]}`", fname, lineno)
            if fname == "VendorRecipeAlert.lua" and re.search(r"\bx\s*=\s*50\.0\s*,\s*y\s*=\s*50\.0\b", line):
                err("gate6_bleed_placeholders", "PLACEHOLDER_COORDS", f"{fname}:{lineno}", f"Placeholder 50.0, 50.0 coordinates: `{line.strip()[:120]}`", fname, lineno)
            if fname in ("VendorRecipeAlert.lua", "ForeverSyncedRecipes.lua") and not line.lstrip().startswith("--"):
                # Permanent TBC/WotLK/Retail spellID bleed guard (1.x < 30000; Forever custom >= 1000000)
                for m_sp in re.finditer(r"\bspellID\s*=\s*(\d+)", line):
                    sid = int(m_sp.group(1))
                    if 30000 <= sid <= 999999 and sid not in VERIFIED_FOREVER_BACKPORT_SPELL_IDS:
                        err("gate6_bleed_placeholders", "TBC_WOTLK_SPELL_BLEED", f"{fname}:{lineno}", f"Non-Forever expansion spellID={sid} in `{line.strip()[:120]}`", fname, lineno)
                # Permanent seasonal/holiday recipe tagging guard (must carry event = "<Event Name>")
                for m_id in re.finditer(r"\b(?:itemID|id)\s*=\s*(\d+)", line):
                    iid = int(m_id.group(1))
                    if iid in SEASONAL_EVENT_ITEM_IDS and not re.search(r'\bevent\s*=\s*"[^"]+"', line):
                        err("gate6_bleed_placeholders", "UNTAGGED_EVENT_RECIPE", f"{fname}:{lineno}", f"Seasonal recipe itemID={iid} ({SEASONAL_EVENT_ITEM_IDS[iid]}) missing required `event = \"...\"` tag", fname, lineno)

    # Check WaveTracker.FOREVER_HUB_PINS doesn't leak purged non-vendor NPCs (Raan Wildwind / Nina Lightbrew)
    wt_path = repo_root / "WaveTracker.lua"
    if wt_path.is_file():
        wt_text = wt_path.read_text(encoding="utf-8", errors="replace")
        m_hubs = re.search(r"WT\.FOREVER_HUB_PINS\s*=\s*\{", wt_text)
        if m_hubs:
            h_blk, _ = _extract_brace_block(wt_text, m_hubs.end() - 1)
            h_off = wt_text[: m_hubs.end() - 1].count("\n")
            for idx, hline in enumerate(h_blk.splitlines(), start=1):
                if "Raan Wildwind" in hline:
                    err("gate2_vendor_role", "PURGED_HUB_NPC", "WaveTracker.lua", "Purged quest-only NPC 'Raan Wildwind' referenced in WT.FOREVER_HUB_PINS", "WaveTracker.lua", h_off + idx)
                if "Nina Lightbrew" in hline:
                    err("gate1_existence", "WRONG_FAVOR_NPC_NAME", "WaveTracker.lua", "Misnamed Favor NPC 'Nina Lightbrew' (canonical Forever NPC is 'Nina Surefire')", "WaveTracker.lua", h_off + idx)

    # ------------------------------------------------------------
    # GATE 5 UI/Toggle Verification (showLimitedSupplyVendors default OFF)
    # ------------------------------------------------------------
    core_text = (repo_root / "Core.lua").read_text(encoding="utf-8", errors="replace")
    vra_text = (repo_root / "VendorRecipeAlert.lua").read_text(encoding="utf-8", errors="replace")
    mp_text = (repo_root / "MapPins.lua").read_text(encoding="utf-8", errors="replace")
    if "showLimitedSupplyVendors" not in core_text:
        err("gate5_limited_supply", "MISSING_DB_DEFAULT", "Core.lua", "Missing default `WOWEngineDB.showLimitedSupplyVendors = false` in Core.lua", "Core.lua")
    if "showLimitedSupplyVendors" not in vra_text or "limitedSupply" not in vra_text:
        err("gate5_limited_supply", "MISSING_VRA_FILTER", "VendorRecipeAlert.lua", "VendorRecipeAlert.lua must filter `limitedSupply = true` vendors unless `WOWEngineDB.showLimitedSupplyVendors == true`", "VendorRecipeAlert.lua")
    if "showLimitedSupplyVendors" not in mp_text or "limitedSupply" not in mp_text:
        err("gate5_limited_supply", "MISSING_MAPPINS_FILTER", "MapPins.lua", "MapPins.lua must exclude `limitedSupply = true` vendors from default locator/range alerts unless opted in", "MapPins.lua")
    if "locationNote" not in mp_text:
        err("gate3_zone_coords", "MISSING_LOCATION_NOTE_TOOLTIP", "MapPins.lua", "MapPins.lua pin tooltips must display `locationNote` for indoor/multi-floor vendors", "MapPins.lua")
    if "lastZeroStock" not in vra_text:
        err("gate2_vendor_role", "MISSING_ZERO_STOCK_LOGGER", "VendorRecipeAlert.lua", "MERCHANT_SHOW audit logger must record `lastZeroStock = time()` when a cataloged vendor shows 0 recipes", "VendorRecipeAlert.lua")

    # ------------------------------------------------------------
    # PER-VENDOR & PER-RECIPE AUDIT (GATES 1–6)
    # ------------------------------------------------------------
    unique_item_ids: Set[int] = set()
    recipe_meta_tracker: Dict[int, List[Tuple[str, Dict[str, Any]]]] = {}
    vendor_by_name_lower: Dict[str, Dict[str, Any]] = {}
    seen_vendor_ids: Dict[int, str] = {}

    for v in vendors:
        vname = str(v["name"] or v["key"])
        nid = v["npcID"]
        vline = v["line"]
        vendor_by_name_lower[norm_name(vname)] = v

        # Gate 6: Unresolved npcID = nil
        if not isinstance(nid, int) or nid <= 0:
            err("gate6_bleed_placeholders", "UNRESOLVED_NPC_ID", vname, f"Vendor `{vname}` has unresolved `npcID = nil` (key `{v['key']}`)", "VendorRecipeAlert.lua", vline)
            err("gate1_existence", "MISSING_NPC_ID", vname, f"Cannot verify `{vname}` against Forever databases without numeric npcID", "VendorRecipeAlert.lua", vline)
            continue

        if nid in seen_vendor_ids:
            err("gate1_existence", "DUPLICATE_NPC_ID", vname, f"Duplicate npcID {nid} shared by `{seen_vendor_ids[nid]}` and `{vname}`", "VendorRecipeAlert.lua", vline)
        else:
            seen_vendor_ids[nid] = vname

        # Gate 6: Empty recipes = {}
        if len(v["recipes"]) == 0:
            err("gate6_bleed_placeholders", "EMPTY_RECIPES", vname, f"Vendor `{vname}` (npcID {nid}) has empty `recipes = {{}}`", "VendorRecipeAlert.lua", vline)
            err("gate2_vendor_role", "ZERO_CATALOG_RECIPES", vname, f"Vendor `{vname}` (npcID {nid}) sells 0 cataloged recipes", "VendorRecipeAlert.lua", vline)

        # Gate 2: Purged known non-vendors
        if nid in PURGED_NON_VENDOR_IDS:
            err("gate2_vendor_role", "NON_RECIPE_NPC", vname, f"npcID {nid} (`{vname}`): {PURGED_NON_VENDOR_IDS[nid]}", "VendorRecipeAlert.lua", vline)

        # Live SavedVars override (Highest Authority)
        live = savedvars_log.get(nid)

        # Gate 1: Wowhead Forever + wowdb.dev lookup
        wh = client.get_wowhead_npc(nid)
        wdb = client.get_wowdb_npc(nid)

        wh_ok = (
            wh.get("status") == 200
            and bool(wh.get("name"))
            and norm_name(str(wh.get("name", ""))) == norm_name(vname)
        )
        if wh.get("status") != 200 or not wh.get("name"):
            err("gate1_existence", "WH_NPC_404", vname, f"npcID {nid} (`{vname}`) failed Wowhead Forever lookup (HTTP {wh.get('status')})", "VendorRecipeAlert.lua", vline)
        else:
            wh_name = str(wh.get("name", ""))
            if norm_name(wh_name) != norm_name(vname):
                err("gate1_existence", "NPC_NAME_MISMATCH", vname, f"npcID {nid} is `{wh_name}` on Wowhead Forever, not `{vname}`", "VendorRecipeAlert.lua", vline)

        wdb_auth_walled = bool(wdb.get("auth_walled"))
        wdb_ok = (not wdb_auth_walled and wdb.get("status") == 200 and bool(wdb.get("name")))
        if not wdb_ok and not live:
            if not (wdb_auth_walled and wh_ok):
                err("gate1_existence", "WOWDB_NPC_FAIL", vname, f"npcID {nid} (`{vname}`) failed wowdb.dev cross-validation (HTTP {wdb.get('status')}) with no live VendorAuditLog", "VendorRecipeAlert.lua", vline)
        elif wdb_ok and norm_name(str(wdb.get("name", ""))) != norm_name(vname):
            err("gate1_existence", "WOWDB_NAME_MISMATCH", vname, f"npcID {nid} is `{wdb.get('name')}` on wowdb.dev, not `{vname}`", "VendorRecipeAlert.lua", vline)

        # Gate 2: Active Vendor Role check via Wowhead subtitle + wowdb.dev Sells table + live log
        wh_sub = norm_name(str(wh.get("subtitle") or ""))
        if wh_sub in NON_VENDOR_SUBTITLES:
            err("gate2_vendor_role", "NON_VENDOR_SUBTITLE", vname, f"npcID {nid} (`{vname}`) has non-vendor Forever role `<{wh.get('subtitle')}>`", "VendorRecipeAlert.lua", vline)

        if wdb_ok and wdb.get("has_sells_table") and wdb.get("sells_recipe_count", 0) == 0 and not v["limitedSupply"] and not live:
            sample_sold = [it["name"] for it in wdb.get("sells", [])[:5]]
            err(
                "gate2_vendor_role",
                "WOWDB_ZERO_RECIPES",
                vname,
                f"npcID {nid} (`{vname}`) has a live Forever 1.60.1 Sells table on wowdb.dev with 0 recipes (sells: {sample_sold})",
                "VendorRecipeAlert.lua",
                vline,
            )

        if live and live.get("lastZeroStock") and not v["limitedSupply"]:
            err("gate2_vendor_role", "LIVE_ZERO_STOCK", vname, f"npcID {nid} (`{vname}`) logged `lastZeroStock` in live VendorAuditLog without `limitedSupply = true`", "VendorRecipeAlert.lua", vline)

        # Gate 3: Zone, Subzone & Coords (<= 3.5 map units) + Indoor locationNote
        if live and isinstance(live.get("zone"), str) and live.get("zone"):
            ref_zone = live["zone"]
            ref_coords = [[float(live["x"]), float(live["y"])]] if live.get("x") is not None and live.get("y") is not None else []
        else:
            ref_zone = wh.get("zone_name")
            ref_coords = wh.get("coords") or []

        if ref_zone and norm_zone(ref_zone) != norm_zone(v["zone"]):
            err(
                "gate3_zone_coords",
                "ZONE_MISMATCH",
                vname,
                f"npcID {nid} (`{vname}`) zone is `{v['zone']}`, but Forever database reports `{ref_zone}`",
                "VendorRecipeAlert.lua",
                vline,
            )

        if v["x"] is None or v["y"] is None:
            err("gate3_zone_coords", "MISSING_COORDS", vname, f"npcID {nid} (`{vname}`) is missing (x, y) coordinates", "VendorRecipeAlert.lua", vline)
        elif ref_coords:
            vx, vy = float(v["x"]), float(v["y"])
            min_dist = min(math.hypot(vx - cx, vy - cy) for cx, cy in ref_coords)
            if min_dist > COORD_TOLERANCE:
                nearest = min(ref_coords, key=lambda pt: math.hypot(vx - pt[0], vy - pt[1]))
                err(
                    "gate3_zone_coords",
                    "COORDS_DRIFT",
                    vname,
                    f"npcID {nid} (`{vname}`) coords ({vx:.1f}, {vy:.1f}) drift {min_dist:.1f} units (> {COORD_TOLERANCE}) from verified Forever ({nearest[0]:.1f}, {nearest[1]:.1f})",
                    "VendorRecipeAlert.lua",
                    vline,
                )

        # Indoor / multi-floor locationNote check
        floors = wh.get("floors") or []
        is_multi_floor = any(f not in ("0", "") for f in floors)
        if (nid in INDOOR_REQUIRED_NPCS or is_multi_floor) and not (v.get("locationNote") or "").strip():
            err(
                "gate3_zone_coords",
                "MISSING_LOCATION_NOTE",
                vname,
                f"Indoor/multi-floor vendor `{vname}` (npcID {nid}) requires a non-empty `locationNote` for pin tooltips",
                "VendorRecipeAlert.lua",
                vline,
            )

        # Gate 5: Limited-supply vendor flag
        if nid in LIMITED_SUPPLY_REQUIRED_NPCS and not v["limitedSupply"]:
            err(
                "gate5_limited_supply",
                "MISSING_LIMITED_SUPPLY_FLAG",
                vname,
                f"Limited-supply BoE recipe vendor `{vname}` (npcID {nid}) must set `limitedSupply = true`",
                "VendorRecipeAlert.lua",
                vline,
            )

        # Per-recipe checks (Gate 4 & Gate 6)
        wdb_sell_ids = {int(it["itemID"]) for it in (wdb.get("sells") or []) if "itemID" in it}
        for rec in v["recipes"]:
            rname = str(rec.get("name") or "")
            iid = rec.get("itemID")

            # Gate 6: stray " BoP" baked into recipe name
            if re.search(r"\s+BoP$", rname):
                err("gate6_bleed_placeholders", "STRAY_BOP_SUFFIX", f"{vname} :: {rname}", f"Recipe name `{rname}` has stray ` BoP` suffix", "FavorCatalogData.lua" if v["isFavorHub"] else "VendorRecipeAlert.lua", vline)

            # Gate 6: stale "Limited Supply" repNote on permanent-BoP stock
            rep_note = str(rec.get("repNote") or "")
            if "limited supply" in rep_note.lower() and rec.get("bop") is True:
                err("gate6_bleed_placeholders", "STALE_LIMITED_ON_BOP", f"{vname} :: {rname}", f"Permanent-BoP recipe `{rname}` carries stale `repNote = \"{rep_note}\"`", "VendorRecipeAlert.lua", vline)

            if not isinstance(iid, int) or iid <= 0:
                err("gate4_metadata_parity", "MISSING_RECIPE_ITEM_ID", f"{vname} :: {rname}", f"Recipe `{rname}` on `{vname}` is missing numeric `itemID`", "FavorCatalogData.lua" if v["isFavorHub"] else "VendorRecipeAlert.lua", vline)
                continue

            unique_item_ids.add(iid)
            recipe_meta_tracker.setdefault(iid, []).append((vname, rec))

            # Verify item on Wowhead Forever XML
            it = client.get_wowhead_item(iid)
            if it.get("status") != 200 or it.get("not_found") or not it.get("name"):
                err("gate1_existence", "WH_ITEM_404", f"{vname} :: {rname}", f"Recipe itemID {iid} (`{rname}`) failed Wowhead Forever XML lookup (HTTP {it.get('status')})", "VendorRecipeAlert.lua", vline)
                continue

            # Verify name matches Wowhead Forever
            if norm_name(it["name"]) != norm_name(re.sub(r"\s+BoP$", "", rname)):
                err("gate4_metadata_parity", "ITEM_NAME_MISMATCH", f"{vname} :: {rname}", f"itemID {iid} is `{it['name']}` on Wowhead Forever, catalog lists `{rname}`", "VendorRecipeAlert.lua", vline)

            # Verify item is a Recipe or Skill Book (class 9 = Recipes, or known Expert book class 0/15)
            is_book = bool(rec.get("isBook"))
            if it.get("class_id") != 9 and not is_book:
                err("gate4_metadata_parity", "NOT_A_RECIPE_ITEM", f"{vname} :: {rname}", f"itemID {iid} (`{it['name']}`) is class `{it.get('class_name')}`, not a Recipe", "VendorRecipeAlert.lua", vline)

            # Verify profession
            wh_prof = it.get("prof")
            cat_prof = rec.get("prof")
            if wh_prof and cat_prof and norm_name(wh_prof) != norm_name(cat_prof):
                err("gate4_metadata_parity", "PROF_MISMATCH", f"{vname} :: {rname}", f"itemID {iid} (`{rname}`) prof is `{cat_prof}`, Forever XML reports `{wh_prof}`", "VendorRecipeAlert.lua", vline)

            # Verify reqSkill
            wh_skill = it.get("reqSkill")
            cat_skill = rec.get("reqSkill")
            if isinstance(wh_skill, int) and isinstance(cat_skill, int) and wh_skill != cat_skill:
                err("gate4_metadata_parity", "REQ_SKILL_MISMATCH", f"{vname} :: {rname}", f"itemID {iid} (`{rname}`) reqSkill is `{cat_skill}`, Forever XML reports `{wh_skill}`", "VendorRecipeAlert.lua", vline)

            # Verify spellID when present
            wh_spell = it.get("spellID")
            cat_spell = rec.get("spellID")
            if isinstance(wh_spell, int) and isinstance(cat_spell, int) and wh_spell != cat_spell:
                err("gate4_metadata_parity", "SPELL_ID_MISMATCH", f"{vname} :: {rname}", f"itemID {iid} (`{rname}`) spellID is `{cat_spell}`, Forever XML reports `{wh_spell}`", "VendorRecipeAlert.lua", vline)

            # Verify BoP flag when explicitly set or when item IS BoP on Forever
            wh_bop = bool(it.get("bop", False))
            cat_bop = bool(rec.get("bop", False))
            if wh_bop != cat_bop:
                err("gate4_metadata_parity", "BOP_MISMATCH", f"{vname} :: {rname}", f"itemID {iid} (`{rname}`) bop is `{cat_bop}`, Forever XML reports `{wh_bop}`", "VendorRecipeAlert.lua", vline)

            # Cross-validate non-limited-supply vendor stock against wowdb.dev when wowdb has a non-empty recipe table
            if (
                wdb_ok
                and wdb.get("sells_recipe_count", 0) > 0
                and not v["limitedSupply"]
                and "limited supply" not in rep_note.lower()
                and iid not in wdb_sell_ids
                and not live
            ):
                err(
                    "gate2_vendor_role",
                    "RECIPE_NOT_SOLD_BY_VENDOR",
                    f"{vname} :: {rname}",
                    f"itemID {iid} (`{rname}`) is not in `{vname}` (npcID {nid}) live Forever 1.60.1 wowdb.dev Sells table",
                    "VendorRecipeAlert.lua",
                    vline,
                )

    # ------------------------------------------------------------
    # GATE 4: Cross-Vendor Duplicate Recipe Metadata Parity
    # ------------------------------------------------------------
    for iid, occurrences in sorted(recipe_meta_tracker.items()):
        if len(occurrences) < 2:
            continue
        sigs: Dict[Tuple[Any, ...], List[str]] = {}
        for vname, rec in occurrences:
            sig = (
                rec.get("spellID"),
                rec.get("reqSkill"),
                norm_name(str(rec.get("prof") or "")),
                bool(rec.get("bop", False)),
            )
            sigs.setdefault(sig, []).append(vname)
        if len(sigs) > 1:
            detail = "; ".join(f"{vs} => spellID={k[0]}, reqSkill={k[1]}, prof={k[2]}, bop={k[3]}" for k, vs in sigs.items())
            err("gate4_metadata_parity", "DUPLICATE_RECIPE_DRIFT", f"itemID:{iid}", f"Inconsistent metadata for duplicate itemID {iid} across vendors: {detail}")

    # ------------------------------------------------------------
    # GATE 4: Horde <-> Alliance Merchant's Favor Camp Parity
    # ------------------------------------------------------------
    for prof_name, horde_npc, alli_npc in FAVOR_CAMP_PAIRS:
        hv = vendor_by_name_lower.get(norm_name(horde_npc))
        av = vendor_by_name_lower.get(norm_name(alli_npc))
        if not hv:
            err("gate4_metadata_parity", "MISSING_FAVOR_HORDE", horde_npc, f"Missing Horde Merchant's Favor {prof_name} vendor `{horde_npc}`")
            continue
        if not av:
            err("gate4_metadata_parity", "MISSING_FAVOR_ALLIANCE", alli_npc, f"Missing Alliance Merchant's Favor {prof_name} vendor `{alli_npc}`")
            continue
        h_sig = sorted(
            (
                int(r.get("itemID") or 0),
                norm_name(str(r.get("name") or "")),
                int(r.get("reqSkill") or 0),
                str(r.get("prof") or ""),
                bool(r.get("bop", False)),
                str(r.get("standing") or ""),
                str(r.get("currency") or ""),
            )
            for r in hv["recipes"]
        )
        a_sig = sorted(
            (
                int(r.get("itemID") or 0),
                norm_name(str(r.get("name") or "")),
                int(r.get("reqSkill") or 0),
                str(r.get("prof") or ""),
                bool(r.get("bop", False)),
                str(r.get("standing") or ""),
                str(r.get("currency") or ""),
            )
            for r in av["recipes"]
        )
        if h_sig != a_sig:
            err("gate4_metadata_parity", "FAVOR_FACTION_PARITY_DRIFT", f"{horde_npc} <-> {alli_npc}", f"Horde/Alliance Favor {prof_name} recipe lists differ ({len(h_sig)} vs {len(a_sig)})")

    total_errors = sum(len(v) for v in gates.values())
    return {
        "generated_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "target": "World of Warcraft: Forever (1.60.1 / Interface 16001)",
        "vendors_audited": len(vendors),
        "unique_recipes_audited": len(unique_item_ids),
        "http_calls": client.http_calls,
        "cache_hits": client.cache_hits,
        "warcraftdb_status": warcraftdb_status,
        "gate_counts": {k: len(v) for k, v in gates.items()},
        "total_errors": total_errors,
        "gates": gates,
    }


def write_reports(repo_root: Path, report: Dict[str, Any]) -> Tuple[Path, Path]:
    reports_dir = repo_root / "agent" / "reports"
    reports_dir.mkdir(parents=True, exist_ok=True)
    json_path = reports_dir / "daily_vendor_audit.json"
    md_path = reports_dir / "daily_vendor_audit.md"

    json_path.write_text(json.dumps(report, indent=2, sort_keys=False), encoding="utf-8")

    gate_titles = [
        ("gate1_existence", "Gate 1 — Forever Existence"),
        ("gate2_vendor_role", "Gate 2 — Active Vendor Role"),
        ("gate3_zone_coords", "Gate 3 — Zone, Subzone & Coords"),
        ("gate4_metadata_parity", "Gate 4 — Recipe Metadata & Faction Parity"),
        ("gate5_limited_supply", "Gate 5 — Guaranteed vs. Limited-Supply Split"),
        ("gate6_bleed_placeholders", "Gate 6 — Zero Classic Bleed & Zero Placeholders"),
    ]

    lines: List[str] = [
        "# WOWEngine Daily Forever (1.60.1) Vendor & Recipe Audit Report",
        "",
        f"- **Generated (UTC):** `{report['generated_utc']}`",
        f"- **Target:** {report['target']}",
        f"- **Vendors Audited:** `{report['vendors_audited']}`",
        f"- **Unique Recipe ItemIDs Audited:** `{report['unique_recipes_audited']}`",
        f"- **Cache Hits / Live HTTP Calls:** `{report['cache_hits']}` / `{report['http_calls']}`",
        f"- **TOTAL ERRORS:** `{report['total_errors']}`",
        "",
        "## Per-Gate Summary",
        "",
        "| Gate | Errors | Status |",
        "| --- | ---: | --- |",
    ]
    for gkey, gtitle in gate_titles:
        cnt = report["gate_counts"][gkey]
        st = "PASS" if cnt == 0 else "FAIL"
        lines.append(f"| {gtitle} | {cnt} | {st} |")

    for gkey, gtitle in gate_titles:
        items = report["gates"][gkey]
        lines.append("")
        lines.append(f"## {gtitle} ({len(items)} errors)")
        lines.append("")
        if not items:
            lines.append("_No errors detected._")
        else:
            for item in items:
                loc = f"{item['file']}:{item['line']}" if item.get("line") else item["file"]
                lines.append(f"- **[{item['code']}]** `{item['entity']}` ({loc}): {item['message']}")

    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return md_path, json_path


def run_list_totals_precheck(client: ForeverCacheClient) -> Dict[str, Any]:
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
    parser = argparse.ArgumentParser(description="WOWEngine Zero-Error Forever (1.60.1) Vendor & Recipe Auditor")
    parser.add_argument("--repo-root", default=".", help="Repository root directory")
    parser.add_argument("--strict", action="store_true", help="Exit with code 1 if TOTAL ERRORS > 0")
    parser.add_argument("--merge-savedvars", default=None, help="Optional path to live SavedVariables/WOWEngine.lua")
    parser.add_argument("--cache-path", default="agent/cache/forever_audit_cache.json", help="Local JSON cache path")
    parser.add_argument("--offline", action="store_true", help="Use local cache only without making HTTP calls")
    parser.add_argument("--refresh-cache", action="store_true", help="Force re-fetch of cached HTTP entries")
    parser.add_argument("--delay", type=float, default=DEFAULT_DELAY, help="Polite delay in seconds between live HTTP requests")
    parser.add_argument(
        "--list-totals",
        action="store_true",
        help="Pre-check all 10 Wowhead Forever recipe category URLs, print expected count N per profession, and paginate in +50 increments until 0 unaccounted items remain",
    )
    args = parser.parse_args()

    repo_root = Path(args.repo_root).resolve()
    cache_path = Path(args.cache_path)
    if not cache_path.is_absolute():
        cache_path = repo_root / cache_path

    sv_path = Path(args.merge_savedvars).resolve() if args.merge_savedvars else None
    savedvars_log = parse_savedvars_audit_log(sv_path)

    client = ForeverCacheClient(cache_path, offline=args.offline, refresh=args.refresh_cache, delay=args.delay)
    list_totals_result: Optional[Dict[str, Any]] = None
    try:
        if args.list_totals:
            list_totals_result = run_list_totals_precheck(client)
        report = run_audit(repo_root, client, savedvars_log)
        if list_totals_result is not None:
            report["list_totals"] = list_totals_result
    finally:
        client.save()
    md_path, json_path = write_reports(repo_root, report)

    print("============================================================")
    print("WOWEngine Zero-Error Forever (1.60.1) Vendor & Recipe Audit")
    print("============================================================")
    print(f"Vendors Audited:        {report['vendors_audited']}")
    print(f"Unique Recipes Audited: {report['unique_recipes_audited']}")
    print(f"Cache Hits / HTTP:      {report['cache_hits']} / {report['http_calls']}")
    print("------------------------------------------------------------")
    print(f"Gate 1 (Forever Existence):        {report['gate_counts']['gate1_existence']}")
    print(f"Gate 2 (Active Vendor Role):       {report['gate_counts']['gate2_vendor_role']}")
    print(f"Gate 3 (Zone, Subzone & Coords):   {report['gate_counts']['gate3_zone_coords']}")
    print(f"Gate 4 (Recipe Metadata & Parity): {report['gate_counts']['gate4_metadata_parity']}")
    print(f"Gate 5 (Limited-Supply Split):     {report['gate_counts']['gate5_limited_supply']}")
    print(f"Gate 6 (Zero Bleed & Placeholders):{report['gate_counts']['gate6_bleed_placeholders']}")
    print("------------------------------------------------------------")
    print(f"TOTAL ERRORS: {report['total_errors']}")
    print(f"Reports: {md_path} | {json_path}")

    if args.strict:
        if report["total_errors"] > 0:
            return 1
        if list_totals_result is not None and (list_totals_result["total_unaccounted"] > 0 or list_totals_result["failures"]):
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
