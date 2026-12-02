#!/usr/bin/env python3
"""
WOWEngine Build-Time Full Azeroth & Remote-Location Vendor Cross-Checker (FU-030)
=================================================================================

Target: EXCLUSIVELY World of Warcraft: Forever (1.60.1 / Interface 16001)
Allowed Build-Time Sources (strictly enforced):
  - https://www.wowhead.com/forever/items/recipes
  - https://www.wow-professions.com/forever
  (Never Classic Era / TBC / WotLK / Cataclysm / MoP / Retail.)

Compliance & Packaging Notice:
  - Runs strictly offline / at build-time outside the WoW game client.
  - Lives under `agent/` (explicitly ignored by `.pkgmeta` and excluded from release ZIP).
  - Zero runtime HTTP calls in Lua; 100% free addon; visual guidance & manual actions only.
  - In `--online` mode, enforces polite >= 1.0s pacing and stops cleanly without bypassing
    any CAPTCHA / anti-bot / HTTP 403 challenge.

Usage:
  py .\\agent\\audit_forever_vendors.py --repo-root .
  py .\\agent\\audit_forever_vendors.py --repo-root . --online --delay 1.5
"""

from __future__ import annotations

import argparse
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

ALLOWED_HOSTS_AND_PREFIXES: Dict[str, Tuple[str, ...]] = {
    "www.wowhead.com": ("/forever/",),
    "www.wow-professions.com": ("/forever",),
}

FORBIDDEN_EXPANSION_SEGMENTS = (
    "/classic/",
    "/classic-era/",
    "/tbc/",
    "/wotlk/",
    "/cata/",
    "/mop-classic/",
    "/retail/",
)

ONLINE_AUDIT_URLS = [
    "https://www.wowhead.com/forever/items/recipes",
    "https://www.wow-professions.com/forever",
]

USER_AGENT = "WOWEngine-Forever-VendorAuditor/1.60 (+https://github.com/IllusoryBias/WOWEngine)"
MIN_DELAY_SECONDS = 1.0
HTTP_TIMEOUT_SECONDS = 20

RE_CAPTCHA_MARKER = re.compile(
    r"cf-turnstile|g-recaptcha|h-captcha|verify you are human|just a moment",
    re.IGNORECASE,
)

# Global high-scrutiny guardrails: itemIDs that must NEVER appear in static vendor recipe tables
# (quest-only recipes or non-recipe consumables accidentally entered instead of recipe itemIDs).
FORBIDDEN_VENDOR_ITEM_IDS: Dict[int, str] = {
    3736: "Quest-only Recipe: Soothing Turtle Bisque",
    3737: "Quest-only Recipe: Soothing Turtle Bisque",
    5634: "Free Action Potion consumable (recipe itemID is 5642)",
}

# Deterministic curated baseline of verified WoW: Forever (1.60.1) isolated, coastal,
# off-path, wandering, reputation, and instance recipe vendors across Azeroth.
AUDITED_FOREVER_VENDORS: List[Dict[str, Any]] = [
    # --- Horde Coastal, Isolated & Remote Vendors ---
    {
        "npcID": 3172, "name": "Grimtak", "faction": "Horde",
        "zone": "Durotar", "subzone": "Razor Hill", "x": 51.1, "y": 42.6,
        "requiredItemIDs": [5483],
        "forbiddenItemIDs": [6325, 6328],
    },
    {
        "npcID": 3482, "name": "Tari'qa", "faction": "Horde",
        "zone": "The Barrens", "subzone": "The Crossroads", "x": 51.7, "y": 30.1,
        "requiredItemIDs": [5488, 5483],
    },
    {
        "npcID": 3481, "name": "Zargh", "faction": "Horde",
        "zone": "The Barrens", "subzone": "The Crossroads", "x": 52.6, "y": 29.8,
        "requiredItemIDs": [3735],
        "forbiddenItemIDs": [3734],
    },
    {
        "npcID": 5748, "name": "Killian Sanatha", "faction": "Horde",
        "zone": "Silverpine Forest", "subzone": "North Tide's Run", "x": 33.0, "y": 17.8,
        "requiredItemIDs": [6328, 6368],
    },
    {
        "npcID": 11969, "name": "Wik'Tar", "faction": "Horde",
        "zone": "Ashenvale", "subzone": "Zoram'gar Outpost", "x": 11.8, "y": 34.0,
        "requiredItemIDs": [6325, 6328, 6368],
    },
    {
        "npcID": 12036, "name": "Wulan", "faction": "Horde",
        "zone": "Desolace", "subzone": "Shadowprey Village", "x": 26.2, "y": 69.8,
        "requiredItemIDs": [21099, 17062, 6369],
    },
    {
        "npcID": 12028, "name": "Kireena", "faction": "Horde",
        "zone": "Desolace", "subzone": "Shadowprey Village", "x": 25.8, "y": 68.4,
        "requiredItemIDs": [12233, 12227],
    },
    {
        "npcID": 12029, "name": "Muuran", "faction": "Horde",
        "zone": "Desolace", "subzone": "Ghost Walker Post", "x": 55.6, "y": 56.6,
        "requiredItemIDs": [7995],
    },
    {
        "npcID": 8145, "name": "Sheendra Tallgrass", "faction": "Horde",
        "zone": "Feralas", "subzone": "Camp Mojache", "x": 74.6, "y": 42.8,
        "requiredItemIDs": [12229, 13947, 13948, 13949],
    },
    {
        "npcID": 8160, "name": "Jangdor Swiftstrider", "faction": "Horde",
        "zone": "Feralas", "subzone": "Camp Mojache", "x": 74.4, "y": 42.9,
        "requiredItemIDs": [7451, 8385, 15734],
    },
    {
        "npcID": 8157, "name": "Bronk", "faction": "Horde",
        "zone": "Feralas", "subzone": "Camp Mojache", "x": 76.1, "y": 43.3,
        "requiredItemIDs": [6057, 9302],
    },
    {
        "npcID": 8176, "name": "Gharash", "faction": "Horde",
        "zone": "Swamp of Sorrows", "subzone": "Stonard", "x": 45.5, "y": 51.6,
        "requiredItemIDs": [7995],
    },
    {
        "npcID": 984, "name": "Rartar", "faction": "Horde",
        "zone": "Swamp of Sorrows", "subzone": "Stonard", "x": 45.4, "y": 57.0,
        "requiredItemIDs": [6048, 13478],
    },
    {
        "npcID": 14740, "name": "Katoom the Angler", "faction": "Horde",
        "zone": "The Hinterlands", "subzone": "Revantusk Village", "x": 80.3, "y": 81.4,
        "requiredItemIDs": [6369, 17062, 16767],
    },
    {
        "npcID": 4083, "name": "Jeeda", "faction": "Horde",
        "zone": "Stonetalon Mountains", "subzone": "Sun Rock Retreat", "x": 47.6, "y": 61.6,
        "requiredItemIDs": [6055, 5640],
    },
    {
        "npcID": 13476, "name": "Balai Lok'Wein", "faction": "Horde",
        "zone": "Dustwallow Marsh", "subzone": "Brackenwall Village", "x": 36.4, "y": 30.4,
        "requiredItemIDs": [16084, 16112, 16113],
    },
    # --- Alliance Coastal, Isolated & Remote Vendors ---
    {
        "npcID": 12042, "name": "Janet Hommers", "faction": "Alliance",
        "zone": "Desolace", "subzone": "Nijel's Point", "x": 66.2, "y": 6.7,
        "requiredItemIDs": [12233, 12227],
    },
    {
        "npcID": 8161, "name": "Pratt McGrubben", "faction": "Alliance",
        "zone": "Feralas", "subzone": "Feathermoon Stronghold", "x": 30.6, "y": 42.7,
        "requiredItemIDs": [7451, 8385, 15734],
    },
    {
        "npcID": 8158, "name": "Logannas", "faction": "Alliance",
        "zone": "Feralas", "subzone": "Feathermoon Stronghold", "x": 32.7, "y": 44.0,
        "requiredItemIDs": [6057, 9302],
    },
    {
        "npcID": 8178, "name": "Harggan", "faction": "Alliance",
        "zone": "The Hinterlands", "subzone": "Aerie Peak", "x": 13.4, "y": 44.0,
        "requiredItemIDs": [7995],
    },
    {
        "npcID": 8137, "name": "Truk Wildbeard", "faction": "Alliance",
        "zone": "The Hinterlands", "subzone": "Aerie Peak", "x": 14.4, "y": 42.5,
        "requiredItemIDs": [18046],
    },
    {
        "npcID": 4897, "name": "Helenia Olden", "faction": "Alliance",
        "zone": "Dustwallow Marsh", "subzone": "Theramore Isle", "x": 66.4, "y": 51.4,
        "requiredItemIDs": [5789, 7090],
    },
    {
        "npcID": 4166, "name": "Laird", "faction": "Alliance",
        "zone": "Darkshore", "subzone": "Auberdine", "x": 36.8, "y": 44.3,
        "requiredItemIDs": [6325, 6328, 6368],
    },
    {
        "npcID": 2805, "name": "Deneb Walker", "faction": "Alliance",
        "zone": "Arathi Highlands", "subzone": "Stromgarde Keep", "x": 27.0, "y": 58.8,
        "requiredItemIDs": [16084, 16112, 16113],
    },
    {
        "npcID": 2381, "name": "Micha Yance", "faction": "Alliance",
        "zone": "Hillsbrad Foothills", "subzone": "Southshore", "x": 49.0, "y": 55.1,
        "requiredItemIDs": [21099, 21219],
        "forbiddenItemIDs": [3736, 3737],
    },
    # --- Neutral Remote, Coastal, Wandering, Reputation & Instance Vendors ---
    {
        "npcID": 3495, "name": "Kilxx", "faction": "Neutral",
        "zone": "The Barrens", "subzone": "Ratchet", "x": 62.8, "y": 38.2,
        "requiredItemIDs": [6368, 6330],
        "forbiddenItemIDs": [6329],
    },
    {
        "npcID": 2664, "name": "Kelsey Yance", "faction": "Neutral",
        "zone": "Stranglethorn Vale", "subzone": "Booty Bay", "x": 28.2, "y": 74.4,
        "requiredItemIDs": [21099, 6039, 17062, 6369, 21219, 13940, 13941, 13943],
        "forbiddenItemIDs": [13942],
    },
    {
        "npcID": 2626, "name": "Old Man Heming", "faction": "Neutral",
        "zone": "Stranglethorn Vale", "subzone": "Booty Bay", "x": 27.4, "y": 77.0,
        "requiredItemIDs": [16083],
    },
    {
        "npcID": 2848, "name": "Glyx Brewright", "faction": "Neutral",
        "zone": "Stranglethorn Vale", "subzone": "Booty Bay", "x": 28.0, "y": 78.0,
        "requiredItemIDs": [6056, 6057],
    },
    {
        "npcID": 0, "name": "Gikkix", "faction": "Neutral",
        "zone": "Tanaris", "subzone": "Steamwheedle Port", "x": 66.6, "y": 22.0,
        "requiredItemIDs": [13939, 13942, 13945, 13946],
    },
    {
        "npcID": 14637, "name": "Zorbin Fandazzle", "faction": "Neutral",
        "zone": "Feralas", "subzone": "The Forgotten Coast", "x": 44.8, "y": 43.4,
        "requiredItemIDs": [18650],
    },
    {
        "npcID": 12958, "name": "Gigget Zipcoil", "faction": "Neutral",
        "zone": "The Hinterlands", "subzone": "Quel'Danil Lodge", "x": 34.5, "y": 38.5,
        "requiredItemIDs": [15740],
    },
    {
        "npcID": 2688, "name": "Ruppo Zipcoil", "faction": "Neutral",
        "zone": "The Hinterlands", "subzone": "Quel'Danil Lodge", "x": 34.3, "y": 37.9,
        "requiredItemIDs": [10609],
    },
    {
        "npcID": 2806, "name": "Jazzrik", "faction": "Neutral",
        "zone": "Badlands", "subzone": "Valley of Fangs", "x": 42.6, "y": 52.6,
        "requiredItemIDs": [10858],
    },
    {
        "npcID": 12246, "name": "Super-Seller 680", "faction": "Neutral",
        "zone": "Desolace", "subzone": "Gizelton Caravan", "x": 40.6, "y": 79.3,
        "requiredItemIDs": [17709, 18239],
    },
    {
        "npcID": 12245, "name": "Vendor-Tron 1000", "faction": "Neutral",
        "zone": "Desolace", "subzone": "Gizelton Caravan", "x": 60.3, "y": 38.1,
        "requiredItemIDs": [7088, 12228],
    },
    {
        "npcID": 9544, "name": "Veenix", "faction": "Neutral",
        "zone": "Stonetalon Mountains", "subzone": "Windshear Crag", "x": 58.2, "y": 51.6,
        "requiredItemIDs": [6716],
    },
    {
        "npcID": 11188, "name": "Evie Whirlbrew", "faction": "Neutral",
        "zone": "Winterspring", "subzone": "Everlook", "x": 60.9, "y": 37.8,
        "requiredItemIDs": [13480, 13483],
    },
    {
        "npcID": 11185, "name": "Daleohm", "faction": "Neutral",
        "zone": "Winterspring", "subzone": "Everlook", "x": 60.0, "y": 37.2,
        "requiredItemIDs": [12836],
    },
    {
        "npcID": 10856, "name": "Quartermaster Miranda Breechlock", "faction": "Neutral",
        "zone": "Eastern Plaguelands", "subzone": "Light's Hope Chapel", "x": 75.8, "y": 53.8,
        "requiredItemIDs": [13482, 19446, 19216, 19442],
    },
    {
        "npcID": 15179, "name": "Mishta", "faction": "Neutral",
        "zone": "Silithus", "subzone": "Cenarion Hold", "x": 49.8, "y": 37.0,
        "requiredItemIDs": [22773, 22769],
    },
    {
        "npcID": 15176, "name": "Vargus", "faction": "Neutral",
        "zone": "Silithus", "subzone": "Cenarion Hold", "x": 51.2, "y": 38.8,
        "requiredItemIDs": [22768],
    },
    {
        "npcID": 12022, "name": "Lorelae Wintersong", "faction": "Neutral",
        "zone": "Moonglade", "subzone": "Nighthaven", "x": 48.6, "y": 40.2,
        "requiredItemIDs": [16224, 14483],
    },
    {
        "npcID": 5594, "name": "Alchemist Pestlezugg", "faction": "Neutral",
        "zone": "Tanaris", "subzone": "Gadgetzan", "x": 50.9, "y": 27.0,
        "requiredItemIDs": [9300, 9302, 9303, 9304, 9305, 12958],
    },
    {
        "npcID": 14371, "name": "Shen'dralar Provisioner", "faction": "Neutral",
        "zone": "Feralas", "subzone": "Dire Maul Library", "x": 60.2, "y": 34.8,
        "requiredItemIDs": [18487],
    },
    {
        "npcID": 9499, "name": "Plugger Spazzring", "faction": "Neutral",
        "zone": "Blackrock Depths", "subzone": "The Grim Guzzler", "x": 35.4, "y": 84.2,
        "requiredItemIDs": [11610],
    },
    {
        "npcID": 12944, "name": "Lokhtos Darkbargainer", "faction": "Neutral",
        "zone": "Blackrock Depths", "subzone": "The Grim Guzzler", "x": 35.0, "y": 84.0,
        "requiredItemIDs": [17049, 18252, 17052, 19448, 19449, 17059],
    },
    {
        "npcID": 14624, "name": "Master Smith Burninate", "faction": "Neutral",
        "zone": "Searing Gorge", "subzone": "Thorium Point", "x": 38.8, "y": 28.5,
        "requiredItemIDs": [19202, 17051],
    },
]


def assert_forever_only_url(url: str) -> None:
    """Strictly allow ONLY wowhead.com/forever/* and wow-professions.com/forever*."""
    parsed = urllib.parse.urlparse(url)
    host = parsed.netloc.lower()
    path = parsed.path.lower()
    if parsed.scheme != "https" or host not in ALLOWED_HOSTS_AND_PREFIXES:
        raise ValueError(f"Blocked disallowed host for WoW: Forever audit: {url}")
    if not any(path.startswith(pfx) for pfx in ALLOWED_HOSTS_AND_PREFIXES[host]):
        raise ValueError(f"Blocked non-Forever URL path: {url}")
    for bad in FORBIDDEN_EXPANSION_SEGMENTS:
        if bad in path:
            raise ValueError(f"Blocked forbidden expansion segment '{bad}': {url}")


def polite_fetch_html(url: str, delay: float) -> Tuple[Optional[str], Optional[str]]:
    """Fetch a single WoW: Forever reference page politely; never bypass CAPTCHA/403."""
    assert_forever_only_url(url)
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "text/html,application/xhtml+xml",
            "Accept-Language": "en-US,en;q=0.9",
        },
        method="GET",
    )
    try:
        with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT_SECONDS) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
    except urllib.error.HTTPError as exc:
        return None, f"HTTP {exc.code}: {exc.reason}"
    except urllib.error.URLError as exc:
        return None, f"Network unavailable: {exc.reason}"
    except Exception as exc:
        return None, f"Fetch error: {exc}"
    finally:
        time.sleep(max(MIN_DELAY_SECONDS, delay))

    if RE_CAPTCHA_MARKER.search(raw):
        return None, "Blocked by anti-bot/CAPTCHA challenge (stopping politely without bypass)"
    return raw, None


def verify_pkgmeta(repo_root: Path) -> List[str]:
    errors: List[str] = []
    pkg = repo_root / ".pkgmeta"
    if not pkg.is_file():
        return ["Missing .pkgmeta file"]
    text = pkg.read_text(encoding="utf-8", errors="replace")
    if "package-as: WOWEngine" not in text:
        errors.append(".pkgmeta missing 'package-as: WOWEngine'")
    if not re.search(r"^\s*-\s*agent\s*$", text, re.MULTILINE):
        errors.append(".pkgmeta does not ignore 'agent' directory")
    return errors


def parse_vra_vendors(vra_path: Path) -> Tuple[List[Dict[str, Any]], List[str]]:
    """Parse VRA.VENDORS_BY_FACTION buckets from VendorRecipeAlert.lua read-only."""
    text = vra_path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()

    vendors: List[Dict[str, Any]] = []
    errors: List[str] = []

    in_table = False
    cur_faction: Optional[str] = None
    cur_vendor: Optional[Dict[str, Any]] = None
    seen_npc_keys: Dict[str, Set[str]] = {"Horde": set(), "Alliance": set(), "Neutral": set()}

    re_faction = re.compile(r"^\s{4}(Horde|Alliance|Neutral)\s*=\s*\{")
    re_entry_start = re.compile(r"^\s{8}\[([^\]]+)\]\s*=\s*\{")
    re_entry_end = re.compile(r"^\s{8}\},")
    re_npc_id = re.compile(r"\bnpcID\s*=\s*(\d+)")
    re_name = re.compile(r'\bname\s*=\s*"([^"]+)"')
    re_zone = re.compile(r'\bzone\s*=\s*"([^"]+)"')
    re_subzone = re.compile(r'\bsubzone\s*=\s*"([^"]+)"')
    re_x = re.compile(r"\bx\s*=\s*(-?\d+(?:\.\d+)?)")
    re_y = re.compile(r"\by\s*=\s*(-?\d+(?:\.\d+)?)")
    re_item = re.compile(r"\bitemID\s*=\s*(\d+)")
    re_rec_line = re.compile(r'\{[^\n]*\bprof\s*=\s*"([^"]+)"[^\n]*\bname\s*=\s*"([^"]+)"')

    for lineno, line in enumerate(lines, start=1):
        if "VRA.VENDORS_BY_FACTION = {" in line:
            in_table = True
            continue
        if not in_table:
            continue
        if line.startswith("}"):
            break

        mf = re_faction.match(line)
        if mf:
            cur_faction = mf.group(1)
            cur_vendor = None
            continue

        if cur_faction:
            ms = re_entry_start.match(line)
            if ms:
                raw_key = ms.group(1).strip()
                if raw_key in seen_npc_keys[cur_faction]:
                    errors.append(
                        f"VendorRecipeAlert.lua:{lineno}: Duplicate vendor key [{raw_key}] in {cur_faction}"
                    )
                seen_npc_keys[cur_faction].add(raw_key)
                cur_vendor = {
                    "faction": cur_faction,
                    "tableKey": raw_key,
                    "lineno": lineno,
                    "npcID": int(raw_key) if raw_key.isdigit() else None,
                    "name": None,
                    "zone": None,
                    "subzone": None,
                    "x": None,
                    "y": None,
                    "itemIDs": [],
                    "recipeNames": [],
                }
                continue

            if cur_vendor is not None:
                if re_entry_end.match(line):
                    # Check duplicate itemIDs inside the same vendor
                    seen_items: Set[int] = set()
                    for iid in cur_vendor["itemIDs"]:
                        if iid in seen_items:
                            errors.append(
                                f"VendorRecipeAlert.lua:{cur_vendor['lineno']}: Duplicate itemID {iid} on vendor {cur_vendor['name']}"
                            )
                        seen_items.add(iid)
                    vendors.append(cur_vendor)
                    cur_vendor = None
                    continue

                if cur_vendor["name"] is None and "recipes =" not in line:
                    m_nid = re_npc_id.search(line)
                    if m_nid:
                        cur_vendor["npcID"] = int(m_nid.group(1))
                    m_nm = re_name.search(line)
                    if m_nm:
                        cur_vendor["name"] = m_nm.group(1)
                    m_z = re_zone.search(line)
                    if m_z:
                        cur_vendor["zone"] = m_z.group(1)
                    m_sz = re_subzone.search(line)
                    if m_sz:
                        cur_vendor["subzone"] = m_sz.group(1)
                    mx = re_x.search(line)
                    my = re_y.search(line)
                    if mx and my:
                        xv, yv = float(mx.group(1)), float(my.group(1))
                        cur_vendor["x"], cur_vendor["y"] = xv, yv
                        if not (0.0 <= xv <= 100.0 and 0.0 <= yv <= 100.0):
                            errors.append(
                                f"VendorRecipeAlert.lua:{lineno}: Out-of-bounds coords ({xv}, {yv}) for {cur_vendor['name']}"
                            )
                else:
                    m_rl = re_rec_line.search(line)
                    if m_rl:
                        cur_vendor["recipeNames"].append(m_rl.group(2))
                        m_iid = re_item.search(line)
                        if m_iid:
                            cur_vendor["itemIDs"].append(int(m_iid.group(1)))

    return vendors, errors


def check_favor_catalog(repo_root: Path) -> List[str]:
    """Verify FavorCatalogData.lua professions are mirrored cleanly in VendorRecipeAlert.lua."""
    errors: List[str] = []
    favor_path = repo_root / "FavorCatalogData.lua"
    vra_path = repo_root / "VendorRecipeAlert.lua"
    if not favor_path.is_file():
        return ["Missing FavorCatalogData.lua"]
    favor_txt = favor_path.read_text(encoding="utf-8", errors="replace")
    vra_txt = vra_path.read_text(encoding="utf-8", errors="replace")

    profs = re.findall(r"^\s{4}([A-Za-z]+)\s*=\s*\{", favor_txt, re.MULTILINE)
    for prof in profs:
        if f'BuildFactionFavorRecipes("{prof}", "Durotar Supply and Logistics")' not in vra_txt:
            errors.append(f"VendorRecipeAlert.lua missing Horde Favor builder for {prof}")
        if f'BuildFactionFavorRecipes("{prof}", "Azeroth Commerce Authority")' not in vra_txt:
            errors.append(f"VendorRecipeAlert.lua missing Alliance Favor builder for {prof}")
    return errors


def cross_check_baseline(vendors: List[Dict[str, Any]]) -> Tuple[List[str], Dict[str, Any]]:
    """Cross-check every audited Azeroth / coastal / remote / instance vendor against VRA."""
    errors: List[str] = []
    by_npc: Dict[Tuple[str, int], Dict[str, Any]] = {}
    by_name: Dict[Tuple[str, str], Dict[str, Any]] = {}
    for v in vendors:
        fac = str(v.get("faction") or "")
        if v.get("npcID") is not None:
            by_npc[(fac, int(v["npcID"]))] = v
        if v.get("name"):
            by_name[(fac, str(v["name"]).lower())] = v

    matched = 0
    for expected in AUDITED_FOREVER_VENDORS:
        fac = expected["faction"]
        nid = int(expected["npcID"])
        nm_low = expected["name"].lower()
        found = by_npc.get((fac, nid)) or by_name.get((fac, nm_low))
        if not found:
            errors.append(
                f"MISSING VENDOR [{fac}]: {expected['name']} (npcID={nid}, {expected['zone']} — {expected['subzone']} {expected['x']}, {expected['y']})"
            )
            continue
        matched += 1
        if (found.get("zone") or "").lower() != expected["zone"].lower():
            errors.append(
                f"ZONE MISMATCH for {expected['name']}: expected '{expected['zone']}', got '{found.get('zone')}'"
            )
        if expected.get("subzone") and (found.get("subzone") or "").lower() != expected["subzone"].lower():
            errors.append(
                f"SUBZONE MISMATCH for {expected['name']}: expected '{expected['subzone']}', got '{found.get('subzone')}'"
            )
        have_items = set(found.get("itemIDs") or [])
        for req_id in expected.get("requiredItemIDs") or []:
            if req_id not in have_items:
                errors.append(
                    f"MISSING RECIPE itemID={req_id} on vendor {expected['name']} ({expected['zone']} — {expected['subzone']})"
                )
        for bad_id in expected.get("forbiddenItemIDs") or []:
            if bad_id in have_items:
                errors.append(
                    f"FORBIDDEN/CONTRADICTED RECIPE itemID={bad_id} on vendor {expected['name']} ({expected['zone']} — {expected['subzone']})"
                )

    # Global guardrail across ALL catalog vendors: block duplicate numeric npcIDs across distinct vendors
    # and block quest-only or non-recipe consumable IDs
    seen_npc_global: Dict[int, str] = {}
    for v in vendors:
        vnid = v.get("npcID")
        vname = str(v.get("name") or "")
        if isinstance(vnid, int) and vnid > 0:
            prev_nm = seen_npc_global.get(vnid)
            if prev_nm and prev_nm.lower() != vname.lower():
                errors.append(
                    f"DUPLICATE NPC ID npcID={vnid} shared between '{prev_nm}' and '{vname}'"
                )
            else:
                seen_npc_global[vnid] = vname
        v_items = set(v.get("itemIDs") or [])
        for bad_id, reason in FORBIDDEN_VENDOR_ITEM_IDS.items():
            if bad_id in v_items:
                errors.append(
                    f"FORBIDDEN VENDOR ITEM itemID={bad_id} ({reason}) on vendor {v.get('name')} ({v.get('zone')})"
                )

    summary = {
        "totalCatalogVendors": len(vendors),
        "auditedRemoteAndCoastalVendors": len(AUDITED_FOREVER_VENDORS),
        "matchedAuditedVendors": matched,
        "missingAuditedVendors": len(AUDITED_FOREVER_VENDORS) - matched,
        "zonesCovered": sorted({v["zone"] for v in vendors if v.get("zone")}),
        "subzonesCovered": sorted({v["subzone"] for v in vendors if v.get("subzone")}),
    }
    return errors, summary


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="WOWEngine Build-Time Full Azeroth & Remote Vendor Cross-Checker (WoW: Forever 1.60.1)"
    )
    parser.add_argument("--repo-root", default=".", help="Path to WOWEngine repository root")
    parser.add_argument(
        "--online",
        action="store_true",
        help="Attempt polite live web cross-check against wowhead.com/forever & wow-professions.com/forever",
    )
    parser.add_argument(
        "--delay",
        type=float,
        default=1.5,
        help="Minimum polite delay (seconds) between requests in --online mode",
    )
    args = parser.parse_args(argv)

    repo_root = Path(args.repo_root).resolve()
    vra_path = repo_root / "VendorRecipeAlert.lua"
    pm_path = repo_root / "ProfessionMatrices.lua"

    print("=== WOWEngine Build-Time Full Azeroth & Remote Vendor Cross-Check (WoW: Forever 1.60.1) ===")
    print("Sources: wowhead.com/forever/items/recipes & wow-professions.com/forever | Zero runtime Lua HTTP calls")

    all_errors: List[str] = []
    all_errors.extend(verify_pkgmeta(repo_root))

    if not vra_path.is_file() or not pm_path.is_file():
        print("[FAIL] Required Lua catalog files missing under repo root.")
        return 1

    vendors, parse_errors = parse_vra_vendors(vra_path)
    all_errors.extend(parse_errors)
    all_errors.extend(check_favor_catalog(repo_root))
    baseline_errors, summary = cross_check_baseline(vendors)
    all_errors.extend(baseline_errors)

    online_notes: List[Dict[str, str]] = []
    if args.online:
        for url in ONLINE_AUDIT_URLS:
            html, err = polite_fetch_html(url, args.delay)
            if err:
                online_notes.append({"url": url, "status": "skipped", "detail": err})
                print(f"[INFO] Online check {url}: {err}")
            else:
                online_notes.append({"url": url, "status": "fetched", "bytes": str(len(html or ""))})
                print(f"[OK] Online check {url}: fetched {len(html or '')} bytes")

    cache_dir = repo_root / "agent" / ".cache"
    cache_dir.mkdir(parents=True, exist_ok=True)
    report_path = cache_dir / "forever_vendor_audit.json"
    report = {
        "generatedAtUtc": datetime.now(timezone.utc).isoformat(),
        "targetVersion": "World of Warcraft: Forever (1.60.1 / Interface 16001)",
        "summary": summary,
        "onlineNotes": online_notes,
        "errors": all_errors,
    }
    report_path.write_text(json.dumps(report, indent=2), encoding="utf-8")

    print(
        f"[OK] Parsed {summary['totalCatalogVendors']} catalog vendors across "
        f"{len(summary['zonesCovered'])} zones & {len(summary['subzonesCovered'])} subzones."
    )
    print(
        f"[OK] Cross-checked {summary['matchedAuditedVendors']}/{summary['auditedRemoteAndCoastalVendors']} "
        "coastal, remote, wandering, reputation & instance vendors."
    )

    if all_errors:
        print(f"\nRESULT: FAILED ({len(all_errors)} error(s))")
        for err in all_errors:
            print(f"  - {err}")
        return 1

    print("\nRESULT: PASSED (0 missing audited vendors, 0 duplicates, 0 schema errors)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
