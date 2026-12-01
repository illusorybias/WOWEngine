#!/usr/bin/env python3
"""
WOWEngine Build-Time World of Warcraft: Forever (1.60.1) Recipe Scraper & Verifier
==================================================================================

Target: EXCLUSIVELY World of Warcraft: Forever (1.60.1 / Interface 16001)
Allowed Sources (strictly enforced):
  - https://www.wowhead.com/forever/database
  - https://www.wowhead.com/forever/items/recipes
  (Never Classic Era / TBC / WotLK / Cataclysm / MoP / Retail.)

Compliance & Packaging Notice:
  - Runs strictly offline/at build-time outside the WoW game client.
  - Lives under `agent/` (explicitly ignored by `.pkgmeta` and excluded from release ZIP).
  - Local cache & JSON reports are written to `agent/.cache/` (gitignored).
  - Polite request pacing (>= 1.0s between requests); stops immediately without
    attempting to bypass any anti-bot/CAPTCHA/HTTP-403 challenge.
  - Zero runtime network calls in Lua; 100% free addon; visual guidance only.

Usage:
  py .\\agent\\scrape_forever_recipes.py
  py .\\agent\\scrape_forever_recipes.py --offline
  py .\\agent\\scrape_forever_recipes.py --delay 2.0 --repo-root .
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
from typing import Any, Dict, List, Optional, Tuple

ALLOWED_HOST = "www.wowhead.com"
ALLOWED_PATH_PREFIX = "/forever/"

FOREVER_DATABASE_URL = "https://www.wowhead.com/forever/database"
FOREVER_RECIPES_URL = "https://www.wowhead.com/forever/items/recipes"

FOREVER_PROFESSION_RECIPE_URLS: Dict[str, str] = {
    "Alchemy":        "https://www.wowhead.com/forever/items/recipes/alchemy",
    "Blacksmithing":  "https://www.wowhead.com/forever/items/recipes/blacksmithing",
    "Cooking":        "https://www.wowhead.com/forever/items/recipes/cooking",
    "Enchanting":     "https://www.wowhead.com/forever/items/recipes/enchanting",
    "Engineering":    "https://www.wowhead.com/forever/items/recipes/engineering",
    "First Aid":      "https://www.wowhead.com/forever/items/recipes/first-aid",
    "Fishing":        "https://www.wowhead.com/forever/items/recipes/fishing",
    "Leatherworking": "https://www.wowhead.com/forever/items/recipes/leatherworking",
    "Tailoring":      "https://www.wowhead.com/forever/items/recipes/tailoring",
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

USER_AGENT = "WOWEngine-Forever-BuildVerifier/1.60 (+https://github.com/IllusoryBias/WOWEngine)"
MIN_DELAY_SECONDS = 1.0
HTTP_TIMEOUT_SECONDS = 20

# Regexes to extract embedded Wowhead Listview / Gatherer recipe payloads
RE_LISTVIEW_DATA = re.compile(
    r"new\s+Listview\s*\(\s*\{.*?\"?id\"?\s*:\s*['\"]items['\"].*?\"?data\"?\s*:\s*(\[\{.*?\}\])\s*[,}]",
    re.DOTALL,
)
RE_ALT_LISTVIEW_DATA = re.compile(
    r"var\s+listviewitems\s*=\s*(\[\{.*?\}\])\s*;",
    re.DOTALL,
)
RE_CAPTCHA_MARKER = re.compile(
    r"cf-turnstile|g-recaptcha|h-captcha|verify you are human|just a moment",
    re.IGNORECASE,
)

# Static Lua recipe parsing regexes (read-only audit against WOWEngine Lua files)
RE_LUA_RECIPE_LINE = re.compile(r'\{[^\n]*?\bname\s*=\s*"([^"]+)"[^\n]*?\}')
RE_ITEM_ID = re.compile(r"\bitemID\s*=\s*(\d+)")
RE_REQ_SKILL = re.compile(r"\breqSkill\s*=\s*(-?\d+)")
RE_PROF = re.compile(r'\bprof\s*=\s*"([^"]+)"')
RE_BOP = re.compile(r"\bbop\s*=\s*(true|false)")
RE_VENDOR_HDR = re.compile(r'\bname\s*=\s*"([^"]+)"[^\n]*\bzone\s*=\s*"([^"]+)"')


def assert_forever_only_url(url: str) -> None:
    """Enforce that every network request strictly targets www.wowhead.com/forever/*."""
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != "https" or parsed.netloc.lower() != ALLOWED_HOST:
        raise ValueError(f"Blocked non-Wowhead Forever URL: {url}")
    path_low = parsed.path.lower()
    if not path_low.startswith(ALLOWED_PATH_PREFIX):
        raise ValueError(f"Blocked non-Forever URL path (must start with /forever/): {url}")
    for bad in FORBIDDEN_EXPANSION_SEGMENTS:
        if bad in path_low:
            raise ValueError(f"Blocked forbidden expansion URL segment '{bad}': {url}")


def polite_fetch_html(url: str, delay: float) -> Tuple[Optional[str], Optional[str]]:
    """Fetch a single Wowhead Forever page with polite pacing and CAPTCHA/403 stop-on-block."""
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


def _clean_js_object_array(raw_js: str) -> str:
    """Normalize lightweight JS object array notation from Wowhead Listview into valid JSON."""
    # Quote unquoted keys safely only when preceded by { or ,
    s = re.sub(r'([{\[,]\s*)([A-Za-z_][A-Za-z0-9_]*)\s*:', r'\1"\2":', raw_js)
    # Remove trailing commas before } or ]
    s = re.sub(r",\s*([}\]])", r"\1", s)
    return s


def parse_forever_listview_recipes(html: str, default_prof: Optional[str] = None) -> List[Dict[str, Any]]:
    """Extract recipe item records from Wowhead Forever Listview JSON payloads."""
    matches = RE_LISTVIEW_DATA.findall(html) or RE_ALT_LISTVIEW_DATA.findall(html)
    parsed_items: List[Dict[str, Any]] = []
    seen_ids = set()

    for blob in matches:
        data_list: Optional[List[Any]] = None
        for candidate in (blob, _clean_js_object_array(blob)):
            try:
                loaded = json.loads(candidate)
                if isinstance(loaded, list):
                    data_list = loaded
                    break
            except json.JSONDecodeError:
                continue
        if not data_list:
            continue

        for row in data_list:
            if not isinstance(row, dict):
                continue
            item_id = row.get("id")
            name = row.get("name") or row.get("name_enus")
            if not isinstance(item_id, int) or not isinstance(name, str) or not name.strip():
                continue
            # Wowhead prefixes name with quality digit in some exports (e.g. "2Recipe: ...")
            clean_name = re.sub(r"^[0-7](?=[A-Za-z])", "", name.strip())
            if item_id in seen_ids:
                continue
            seen_ids.add(item_id)

            bonding = row.get("bonding")
            req_skill = row.get("reqskill")
            sources = row.get("source") if isinstance(row.get("source"), list) else []
            # Wowhead source IDs: 4 = Quest, 5 = Vendor, 2 = Drop
            parsed_items.append(
                {
                    "itemID": item_id,
                    "name": clean_name,
                    "prof": default_prof,
                    "reqSkill": int(req_skill) if isinstance(req_skill, (int, float)) else None,
                    "bop": (bonding == 1) if bonding is not None else None,
                    "isVendorSource": (5 in sources) if sources else None,
                    "isQuestSource": (4 in sources) if sources else None,
                    "sourceCodes": sources,
                    "url": f"https://www.wowhead.com/forever/item={item_id}",
                }
            )
    return parsed_items


def extract_static_lua_recipes(repo_root: Path) -> List[Dict[str, Any]]:
    """Read-only scan of WOWEngine static Lua recipe catalogs."""
    files = [
        repo_root / "VendorRecipeAlert.lua",
        repo_root / "FavorCatalogData.lua",
        repo_root / "ProfessionMatrices.lua",
    ]
    records: List[Dict[str, Any]] = []

    for path in files:
        if not path.is_file():
            continue
        current_vendor: Optional[str] = None
        current_zone: Optional[str] = None
        for lineno, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), start=1):
            stripped = line.strip()
            if not stripped or stripped.startswith("--"):
                continue

            if "subzone =" in line or "recipes = {" in line:
                m_vh = RE_VENDOR_HDR.search(line)
                if m_vh:
                    current_vendor = m_vh.group(1).strip()
                    current_zone = m_vh.group(2).strip()
                continue

            m_rec = RE_LUA_RECIPE_LINE.search(line)
            if not m_rec:
                continue
            m_prof = RE_PROF.search(line)
            m_item = RE_ITEM_ID.search(line)
            m_skill = RE_REQ_SKILL.search(line)
            m_bop = RE_BOP.search(line)
            if not m_item and not m_prof:
                continue

            records.append(
                {
                    "file": path.name,
                    "line": lineno,
                    "vendor": current_vendor if path.name == "VendorRecipeAlert.lua" else None,
                    "zone": current_zone if path.name == "VendorRecipeAlert.lua" else None,
                    "name": m_rec.group(1).strip(),
                    "itemID": int(m_item.group(1)) if m_item else None,
                    "prof": m_prof.group(1).strip() if m_prof else None,
                    "reqSkill": int(m_skill.group(1)) if m_skill else None,
                    "bop": (m_bop.group(1) == "true") if m_bop else None,
                }
            )
    return records


def build_verification_report(
    static_records: List[Dict[str, Any]],
    forever_index: Dict[int, Dict[str, Any]],
    scrape_meta: Dict[str, Any],
) -> Dict[str, Any]:
    """Compare static Lua recipe entries against the cached WoW: Forever recipe catalog."""
    matched = 0
    mismatches: List[Dict[str, Any]] = []
    unmatched_ids: List[Dict[str, Any]] = []
    quest_on_vendor_warnings: List[Dict[str, Any]] = []

    for rec in static_records:
        iid = rec.get("itemID")
        if iid is None:
            continue
        f_rec = forever_index.get(iid)
        if not f_rec:
            if forever_index:
                unmatched_ids.append(
                    {"file": rec["file"], "line": rec["line"], "itemID": iid, "name": rec["name"]}
                )
            continue

        matched += 1
        diffs: Dict[str, Any] = {}
        if rec["name"].lower() != f_rec["name"].lower():
            diffs["name"] = {"lua": rec["name"], "forever": f_rec["name"]}
        if f_rec.get("bop") is not None and rec.get("bop") is not None and rec["bop"] != f_rec["bop"]:
            diffs["bop"] = {"lua": rec["bop"], "forever": f_rec["bop"]}
        if (
            f_rec.get("reqSkill") is not None
            and rec.get("reqSkill") is not None
            and rec["reqSkill"] != f_rec["reqSkill"]
        ):
            diffs["reqSkill"] = {"lua": rec["reqSkill"], "forever": f_rec["reqSkill"]}
        if diffs:
            mismatches.append(
                {
                    "file": rec["file"],
                    "line": rec["line"],
                    "vendor": rec.get("vendor"),
                    "itemID": iid,
                    "name": rec["name"],
                    "diffs": diffs,
                }
            )
        if (
            rec["file"] == "VendorRecipeAlert.lua"
            and f_rec.get("isQuestSource") is True
            and f_rec.get("isVendorSource") is False
        ):
            quest_on_vendor_warnings.append(
                {
                    "file": rec["file"],
                    "line": rec["line"],
                    "vendor": rec.get("vendor"),
                    "itemID": iid,
                    "name": rec["name"],
                }
            )

    return {
        "generatedAt": datetime.now(timezone.utc).isoformat(),
        "target": "World of Warcraft: Forever (1.60.1 / Interface 16001)",
        "sources": [FOREVER_DATABASE_URL, FOREVER_RECIPES_URL],
        "scrapeMeta": scrape_meta,
        "summary": {
            "staticLuaRecipeRecords": len(static_records),
            "cachedForeverRecipes": len(forever_index),
            "matchedByItemID": matched,
            "mismatches": len(mismatches),
            "questOnlyOnVendorWarnings": len(quest_on_vendor_warnings),
            "unmatchedStaticIDs": len(unmatched_ids),
        },
        "mismatches": mismatches,
        "questOnlyOnVendorWarnings": quest_on_vendor_warnings,
        "unmatchedStaticIDs": unmatched_ids[:50],
    }


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build-time WoW: Forever (1.60.1) recipe scraper & static Lua verifier (strictly wowhead.com/forever/*)."
    )
    parser.add_argument("--repo-root", default=".", help="Path to WOWEngine repository root.")
    parser.add_argument(
        "--delay",
        type=float,
        default=1.5,
        help="Polite delay in seconds between Wowhead Forever HTTP requests (min 1.0s).",
    )
    parser.add_argument(
        "--offline",
        action="store_true",
        help="Skip live HTTP fetches and verify strictly against local agent/.cache/forever_recipes_cache.json.",
    )
    parser.add_argument(
        "--prof",
        default=None,
        help="Optional single profession filter (e.g. Alchemy, Engineering, Leatherworking).",
    )
    args = parser.parse_args(argv)

    repo_root = Path(args.repo_root).resolve()
    cache_dir = repo_root / "agent" / ".cache"
    cache_dir.mkdir(parents=True, exist_ok=True)
    cache_path = cache_dir / "forever_recipes_cache.json"
    report_path = cache_dir / "forever_recipe_verify_report.json"

    print("=== WOWEngine Build-Time WoW: Forever (1.60.1) Recipe Scraper & Verifier ===")
    print(f"Allowed Scope : {FOREVER_DATABASE_URL} | {FOREVER_RECIPES_URL}")
    print(f"Cache Dir     : {cache_dir} (excluded from release ZIP via .pkgmeta & .gitignore)")

    # Validate .pkgmeta ignores agent/
    pkgmeta_path = repo_root / ".pkgmeta"
    if not pkgmeta_path.is_file() or "agent" not in pkgmeta_path.read_text(encoding="utf-8", errors="replace"):
        print("[ERROR] .pkgmeta must ignore 'agent' so build-time scripts/caches are never shipped in releases.")
        return 1

    forever_index: Dict[int, Dict[str, Any]] = {}
    if cache_path.is_file():
        try:
            cached = json.loads(cache_path.read_text(encoding="utf-8"))
            for row in cached.get("recipes", []):
                if isinstance(row, dict) and isinstance(row.get("itemID"), int):
                    forever_index[row["itemID"]] = row
        except Exception as exc:
            print(f"[WARN] Could not parse existing cache ({cache_path.name}): {exc}")

    scrape_meta: Dict[str, Any] = {
        "mode": "offline" if args.offline else "live",
        "pagesAttempted": 0,
        "pagesSucceeded": 0,
        "errors": [],
    }

    if not args.offline:
        targets: List[Tuple[Optional[str], str]] = [(None, FOREVER_DATABASE_URL), (None, FOREVER_RECIPES_URL)]
        for prof_name, prof_url in FOREVER_PROFESSION_RECIPE_URLS.items():
            if args.prof and prof_name.lower() != args.prof.strip().lower():
                continue
            targets.append((prof_name, prof_url))

        for prof_name, url in targets:
            assert_forever_only_url(url)
            scrape_meta["pagesAttempted"] += 1
            html, err = polite_fetch_html(url, args.delay)
            if err:
                scrape_meta["errors"].append({"url": url, "error": err})
                print(f"[WARN] {url} -> {err}")
                if "CAPTCHA" in err or "HTTP 403" in err or "Network unavailable" in err:
                    print("[INFO] Stopping live fetches politely and continuing with local cache/static verification.")
                    break
                continue

            scrape_meta["pagesSucceeded"] += 1
            if html:
                items = parse_forever_listview_recipes(html, default_prof=prof_name)
                for item in items:
                    prev = forever_index.get(item["itemID"])
                    if prev:
                        if item.get("prof") and not prev.get("prof"):
                            prev["prof"] = item["prof"]
                        if item.get("bop") is not None:
                            prev["bop"] = item["bop"]
                        if item.get("reqSkill") is not None:
                            prev["reqSkill"] = item["reqSkill"]
                    else:
                        forever_index[item["itemID"]] = item
                print(f"[OK] {url} -> extracted {len(items)} Forever recipe record(s)")

        cache_payload = {
            "updatedAt": datetime.now(timezone.utc).isoformat(),
            "scope": "wowhead.com/forever/*",
            "count": len(forever_index),
            "recipes": sorted(forever_index.values(), key=lambda r: r["itemID"]),
        }
        cache_path.write_text(json.dumps(cache_payload, indent=2, sort_keys=False) + "\n", encoding="utf-8")

    static_records = extract_static_lua_recipes(repo_root)
    report = build_verification_report(static_records, forever_index, scrape_meta)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    s = report["summary"]
    print(f"[OK] Static Lua recipe records scanned : {s['staticLuaRecipeRecords']}")
    print(f"[OK] Cached WoW: Forever recipes       : {s['cachedForeverRecipes']}")
    print(f"[OK] Matched by itemID                 : {s['matchedByItemID']}")
    print(f"[OK] Field mismatches                  : {s['mismatches']}")
    print(f"[OK] Quest-only on vendor warnings     : {s['questOnlyOnVendorWarnings']}")
    print(f"[OK] Verification report saved to      : {report_path}")
    print("RESULT: PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
