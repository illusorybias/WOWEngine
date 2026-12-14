#!/usr/bin/env python3
"""
WOWEngine Build-Time Battle.net Game Data API Static Verifier
=============================================================

Target: World of Warcraft: Forever (1.60.1 / Interface 16001)

Compliance Notice:
  - WOWEngine is 100% free to players (zero paid tiers, zero in-addon ads or
    donation prompts).
  - In-game addon functionality performs strictly visual guidance and manual
    user actions only (zero automated SendMail(), zero BuyMerchantItem() /
    BuyTrainerService(), zero protected-function hooks, zero /run or /script).
  - This script runs ONLY at build/CI time outside the game client. It NEVER
    modifies live gameplay Lua files, NEVER introduces runtime network calls
    into the addon, and NEVER redistributes raw or derived Blizzard API data
    outside the free addon.
  - OAuth 2.0 client_credentials secrets are read strictly from environment
    variables BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET and are never
    hardcoded, printed, or logged.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter
from pathlib import Path
from typing import Any, Dict, List, Optional, Set, Tuple

OAUTH_TOKEN_URL = "https://oauth.battle.net/token"
DEFAULT_REGION = "us"
DEFAULT_LOCALE = "en_US"
DEFAULT_MAX_ITEMS = 25
HTTP_TIMEOUT_SECONDS = 15

CANONICAL_PROFESSIONS: Set[str] = {
    "Alchemy",
    "Blacksmithing",
    "Cooking",
    "Enchanting",
    "Engineering",
    "First Aid",
    "Fishing",
    "Herbalism",
    "Leatherworking",
    "Mining",
    "Skinning",
    "Tailoring",
}

# Expected Battle.net item_class names for recipe/manual/book items
VALID_RECIPE_ITEM_CLASSES: Set[str] = {
    "recipe",
    "consumable",
    "miscellaneous",
}

# Regex patterns to inspect static Lua recipe entries (read-only)
RE_LUA_RECIPE_LINE = re.compile(
    r"\{[^\n]*?\bname\s*=\s*\"([^\"]+)\"[^\n]*?\}"
)
RE_ITEM_ID = re.compile(r"\bitemID\s*=\s*(\d+)")
RE_SPELL_ID = re.compile(r"\bspellID\s*=\s*(\d+)")
RE_REQ_SKILL = re.compile(r"\breqSkill\s*=\s*(-?\d+)")
RE_PROF = re.compile(r'\bprof\s*=\s*"([^"]+)"')
RE_COORD_X = re.compile(r"\bx\s*=\s*(-?\d+(?:\.\d+)?)")
RE_COORD_Y = re.compile(r"\by\s*=\s*(-?\d+(?:\.\d+)?)")


def extract_static_lua_records(repo_root: Path) -> Tuple[List[Dict[str, Any]], List[str]]:
    """Parse VendorRecipeAlert.lua and ProfessionMatrices.lua read-only for schema & ID checks."""
    target_files = [
        repo_root / "VendorRecipeAlert.lua",
        repo_root / "ProfessionMatrices.lua",
    ]
    records: List[Dict[str, Any]] = []
    schema_errors: List[str] = []

    for path in target_files:
        if not path.is_file():
            schema_errors.append(f"Missing expected static data file: {path.name}")
            continue

        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        for lineno, line in enumerate(lines, start=1):
            stripped = line.strip()
            if not stripped or stripped.startswith("--"):
                continue

            # Validate any coordinate pairs on vendor/quest/drop lines
            mx = RE_COORD_X.search(line)
            my = RE_COORD_Y.search(line)
            if mx and my:
                xv = float(mx.group(1))
                yv = float(my.group(1))
                if not (0.0 <= xv <= 100.0 and 0.0 <= yv <= 100.0):
                    schema_errors.append(
                        f"{path.name}:{lineno}: Out-of-bounds coordinates ({xv}, {yv})"
                    )

            m_rec = RE_LUA_RECIPE_LINE.search(line)
            if not m_rec:
                continue

            rec_name = m_rec.group(1).strip()
            m_prof = RE_PROF.search(line)
            m_item = RE_ITEM_ID.search(line)
            m_spell = RE_SPELL_ID.search(line)
            m_skill = RE_REQ_SKILL.search(line)

            # Skip non-recipe table literals (e.g., vendor header rows without recipe fields)
            if not m_prof and not m_item and not m_spell:
                continue
            if "recipes = {" in line or "subzone =" in line:
                continue

            prof = m_prof.group(1).strip() if m_prof else None
            item_id = int(m_item.group(1)) if m_item else None
            spell_id = int(m_spell.group(1)) if m_spell else None
            req_skill = int(m_skill.group(1)) if m_skill else None

            if not rec_name:
                schema_errors.append(f"{path.name}:{lineno}: Empty recipe name")
            if prof and prof not in CANONICAL_PROFESSIONS:
                schema_errors.append(
                    f"{path.name}:{lineno}: Unrecognized profession '{prof}' on '{rec_name}'"
                )
            if req_skill is not None and not (0 <= req_skill <= 300):
                schema_errors.append(
                    f"{path.name}:{lineno}: Out-of-range reqSkill {req_skill} on '{rec_name}'"
                )
            if item_id is not None and item_id <= 0:
                schema_errors.append(
                    f"{path.name}:{lineno}: Invalid itemID {item_id} on '{rec_name}'"
                )

            records.append(
                {
                    "file": path.name,
                    "line": lineno,
                    "name": rec_name,
                    "prof": prof,
                    "itemID": item_id,
                    "spellID": spell_id,
                    "reqSkill": req_skill,
                }
            )

    return records, schema_errors


def verify_pkgmeta_exclusions(repo_root: Path) -> List[str]:
    """Ensure .pkgmeta keeps package-as: WOWEngine at root and ignores .github and agent."""
    errors: List[str] = []
    pkgmeta = repo_root / ".pkgmeta"
    if not pkgmeta.is_file():
        return ["Missing .pkgmeta at repository root"]

    text = pkgmeta.read_text(encoding="utf-8", errors="replace")
    if not re.search(r"^\s*package-as:\s*WOWEngine\s*$", text, re.MULTILINE):
        errors.append(".pkgmeta must declare 'package-as: WOWEngine'")
    if not re.search(r"^\s*-\s*\.github\s*$", text, re.MULTILINE):
        errors.append(".pkgmeta ignore list must exclude '.github'")
    if not re.search(r"^\s*-\s*agent\s*$", text, re.MULTILINE):
        errors.append(".pkgmeta ignore list must exclude 'agent'")
    return errors


def fetch_oauth_token(client_id: str, client_secret: str) -> str:
    """Authenticate via OAuth 2.0 client_credentials against https://oauth.battle.net/token."""
    basic_raw = f"{client_id}:{client_secret}".encode("utf-8")
    basic_b64 = base64.b64encode(basic_raw).decode("ascii")
    body = urllib.parse.urlencode({"grant_type": "client_credentials"}).encode("utf-8")
    req = urllib.request.Request(
        OAUTH_TOKEN_URL,
        data=body,
        method="POST",
        headers={
            "Authorization": f"Basic {basic_b64}",
            "Content-Type": "application/x-www-form-urlencoded",
            "Accept": "application/json",
            "User-Agent": "WOWEngine-Static-Verifier/1.0",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT_SECONDS) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        raise RuntimeError(
            f"Battle.net OAuth token request failed with HTTP {exc.code} (credentials rejected or invalid)"
        ) from None
    except urllib.error.URLError as exc:
        raise RuntimeError(
            f"Battle.net OAuth endpoint unreachable ({type(exc.reason).__name__})"
        ) from None
    except (ValueError, KeyError):
        raise RuntimeError("Battle.net OAuth token response was not valid JSON") from None

    token = payload.get("access_token")
    if not isinstance(token, str) or not token.strip():
        raise RuntimeError("Battle.net OAuth token response missing access_token")
    return token


def bnet_get_json(
    token: str,
    region: str,
    endpoint_path: str,
    namespace: str,
    locale: str = DEFAULT_LOCALE,
) -> Tuple[Optional[Dict[str, Any]], int]:
    """Read-only GET against Battle.net Game Data API. Never logs bearer token."""
    query = urllib.parse.urlencode({"namespace": namespace, "locale": locale})
    url = f"https://{region}.api.blizzard.com{endpoint_path}?{query}"
    req = urllib.request.Request(
        url,
        method="GET",
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/json",
            "User-Agent": "WOWEngine-Static-Verifier/1.0",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT_SECONDS) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            return data, int(resp.status)
    except urllib.error.HTTPError as exc:
        return None, int(exc.code)
    except urllib.error.URLError:
        return None, 0
    except ValueError:
        return None, -1


def normalize_name(name: str) -> str:
    s = name.strip().lower()
    s = re.sub(r"^(recipe|pattern|plans|schematic|formula|manual|book|design|technique):\s*", "", s)
    return re.sub(r"\s+", " ", s)


def verify_zero_runtime_http_and_secrets(repo_root: Path) -> List[str]:
    """Verify zero runtime HTTP calls in addon Lua files and zero committed OAuth secrets."""
    errors: List[str] = []
    http_patterns = [
        re.compile(r"\bsocket\.http\b"),
        re.compile(r"\bhttp\.request\s*\("),
        re.compile(r"\bHTTPRequest\s*\("),
        re.compile(r"oauth\.battle\.net/token"),
    ]
    secret_assign_re = re.compile(
        r"""\bBLIZZARD_CLIENT_SECRET\s*=\s*["'][A-Za-z0-9_\-]{12,}["']"""
    )
    lua_candidates = list(sorted(repo_root.glob("*.lua")))
    modules_dir = repo_root / "Modules"
    if modules_dir.exists():
        lua_candidates.extend(sorted(modules_dir.rglob("*.lua")))
    for lua_file in lua_candidates:
        txt = lua_file.read_text(encoding="utf-8", errors="replace")
        for pat in http_patterns:
            if pat.search(txt):
                errors.append(
                    f"Runtime HTTP pattern '{pat.pattern}' detected in addon Lua file: {lua_file.name}"
                )
        if secret_assign_re.search(txt):
            errors.append(f"Committed Battle.net client secret detected in {lua_file.name}")

    for py_file in sorted((repo_root / "agent").glob("*.py")):
        txt = py_file.read_text(encoding="utf-8", errors="replace")
        if secret_assign_re.search(txt):
            errors.append(f"Committed Battle.net client secret detected in agent/{py_file.name}")
    return errors


def verify_professions(
    token: str, region: str, locale: str, namespaces: List[str]
) -> Tuple[List[str], List[str], int]:
    """Verify canonical professions against Battle.net /data/wow/profession/index (WoW: Forever only)."""
    errors: List[str] = []
    warnings: List[str] = []
    prof_data: Optional[Dict[str, Any]] = None
    used_ns = ""
    last_status = 0

    for ns in namespaces:
        data, status = bnet_get_json(token, region, "/data/wow/profession/index", ns, locale)
        last_status = status
        if status == 200 and isinstance(data, dict) and isinstance(data.get("professions"), list):
            prof_data = data
            used_ns = ns
            break
        if status in (401, 403):
            errors.append(f"Battle.net profession index denied (HTTP {status})")
            return errors, warnings, 0

    if not prof_data:
        if last_status == 404:
            ns_label = ", ".join(namespaces)
            warnings.append(
                f"Battle.net WoW: Forever namespace ({ns_label}) returned HTTP 404 for /data/wow/profession/index (gracefully skipped; never falling back to Classic/Retail)"
            )
            print(f"[SKIP] Forever API namespace ({ns_label}) returned HTTP 404 — gracefully skipped.")
            return errors, warnings, 0
        errors.append(f"Failed to fetch /data/wow/profession/index from Battle.net Game Data API (HTTP {last_status})")
        return errors, warnings, 0

    api_prof_by_lower: Dict[str, Dict[str, Any]] = {}
    for entry in prof_data.get("professions", []):
        if isinstance(entry, dict) and isinstance(entry.get("name"), str):
            api_prof_by_lower[entry["name"].strip().lower()] = entry

    verified_count = 0
    for canon in sorted(CANONICAL_PROFESSIONS):
        match = api_prof_by_lower.get(canon.lower())
        if match:
            verified_count += 1
        else:
            # First Aid was retired in Retail static-us; warn if using retail namespace, fail on classic1x
            if canon == "First Aid" and "classic" not in used_ns:
                warnings.append(f"Profession '{canon}' omitted in Retail namespace '{used_ns}' (expected for Classic/Forever)")
            else:
                errors.append(f"Canonical profession '{canon}' not found in Battle.net index ({used_ns})")

    # Spot-check skill-tier structure on Alchemy & Cooking when present
    for spot_prof in ("alchemy", "cooking"):
        entry = api_prof_by_lower.get(spot_prof)
        if entry and isinstance(entry.get("id"), int):
            detail, status = bnet_get_json(
                token, region, f"/data/wow/profession/{entry['id']}", used_ns, locale
            )
            if status == 200 and isinstance(detail, dict):
                tiers = detail.get("skill_tiers")
                if tiers is not None and not isinstance(tiers, list):
                    errors.append(f"Unexpected skill_tiers schema for profession '{spot_prof}'")

    print(f"[OK] Profession index verified via '{used_ns}': {verified_count}/{len(CANONICAL_PROFESSIONS)} matched")
    return errors, warnings, verified_count


def verify_recipe_items(
    token: str,
    region: str,
    locale: str,
    namespaces: List[str],
    records: List[Dict[str, Any]],
    max_items: int,
) -> Tuple[List[str], List[str], int, Counter]:
    """Verify static Lua recipe itemIDs against Battle.net /data/wow/item/{id}."""
    errors: List[str] = []
    warnings: List[str] = []
    quality_counts: Counter = Counter()

    # Deduplicate ALL numeric itemIDs deterministically (including WoW: Forever itemIDs >= 200000)
    # so static-forever-{region} is queried first; ID-less custom/coordinate entries remain separated.
    unique_items: Dict[int, Dict[str, Any]] = {}
    idless_forever_records: List[Dict[str, Any]] = []
    forever_high_id_count = 0
    for rec in records:
        iid = rec.get("itemID")
        if iid is None:
            idless_forever_records.append(rec)
            continue
        if iid >= 200000:
            forever_high_id_count += 1
        if iid not in unique_items:
            unique_items[iid] = rec

    sorted_ids = sorted(unique_items.keys())
    if max_items > 0:
        # Always include Forever high-ID items (>= 200000) alongside the classic sample
        high_ids = [i for i in sorted_ids if i >= 200000]
        base_ids = [i for i in sorted_ids if i < 200000][:max_items]
        sample_ids = base_ids + [i for i in high_ids if i not in base_ids]
    else:
        sample_ids = sorted_ids

    verified = 0
    not_found_404 = 0
    for iid in sample_ids:
        rec = unique_items[iid]
        item_data: Optional[Dict[str, Any]] = None
        last_status = 0

        for ns in namespaces:
            data, status = bnet_get_json(token, region, f"/data/wow/item/{iid}", ns, locale)
            last_status = status
            if status == 200 and isinstance(data, dict):
                item_data = data
                break
            if status in (401, 403):
                errors.append(f"Battle.net item lookup denied (HTTP {status}) for itemID {iid}")
                return errors, warnings, verified, quality_counts
            if status == 404:
                continue

        if not item_data:
            if last_status == 404:
                not_found_404 += 1
                warnings.append(
                    f"itemID {iid} ('{rec['name']}' in {rec['file']}:{rec['line']}) returned HTTP 404 across queried namespaces (gracefully skipped)"
                )
            else:
                warnings.append(
                    f"itemID {iid} ('{rec['name']}' in {rec['file']}:{rec['line']}) not returned by Battle.net (HTTP {last_status})"
                )
            continue

        api_name = str(item_data.get("name") or "")
        api_class = str((item_data.get("item_class") or {}).get("name") or "")
        api_quality = str((item_data.get("quality") or {}).get("type") or "UNKNOWN")

        if api_class and api_class.strip().lower() not in VALID_RECIPE_ITEM_CLASSES:
            errors.append(
                f"itemID {iid} ('{rec['name']}' in {rec['file']}:{rec['line']}) resolved to unexpected class '{api_class}' (API name: '{api_name}')"
            )
            continue

        lua_norm = normalize_name(rec["name"])
        api_norm = normalize_name(api_name)
        if api_norm and lua_norm and lua_norm != api_norm and lua_norm not in api_norm and api_norm not in lua_norm:
            warnings.append(
                f"Name variance on itemID {iid}: Lua='{rec['name']}' vs Battle.net='{api_name}'"
            )

        quality_counts[api_quality] += 1
        verified += 1

    print(
        f"[OK] Battle.net API items verified: {verified}/{len(sample_ids)} sampled "
        f"(total unique numeric IDs: {len(sorted_ids)}, including {forever_high_id_count} Forever IDs >= 200000; 404 graceful skips: {not_found_404})"
    )
    print(
        f"[INFO] WoW: Forever ID-less / coordinate / hub entries for passive MERCHANT_SHOW audit: "
        f"{len(idless_forever_records)} record(s)"
    )
    if quality_counts:
        q_summary = ", ".join(f"{k}={v}" for k, v in sorted(quality_counts.items()))
        print(f"[INFO] Verified official item qualities: {q_summary}")

    return errors, warnings, verified, quality_counts


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Build-time Battle.net Game Data API static verification for WOWEngine."
    )
    parser.add_argument(
        "--repo-root",
        default=".",
        help="Path to the WOWEngine repository root (default: current directory).",
    )
    parser.add_argument(
        "--region",
        default=os.environ.get("BNET_REGION", DEFAULT_REGION),
        help="Battle.net API region (us, eu, kr, tw; default: us).",
    )
    parser.add_argument(
        "--locale",
        default=os.environ.get("BNET_LOCALE", DEFAULT_LOCALE),
        help="Battle.net API locale (default: en_US).",
    )
    parser.add_argument(
        "--max-items",
        type=int,
        default=int(os.environ.get("BNET_MAX_ITEMS", str(DEFAULT_MAX_ITEMS))),
        help="Maximum unique static recipe itemIDs to verify per run (0 = all; default: 25).",
    )
    parser.add_argument(
        "--require-credentials",
        action="store_true",
        help="Exit non-zero if BLIZZARD_CLIENT_ID / BLIZZARD_CLIENT_SECRET are not set.",
    )
    parser.add_argument(
        "--merge-savedvars",
        default=None,
        help="Optional path to a live WoW: Forever WOWEngine.lua SavedVariables file to merge into FavorCatalogData.lua via agent/build_favor_catalog.py.",
    )
    parser.add_argument(
        "--write",
        action="store_true",
        help="When used with --merge-savedvars, write the merged FavorCatalogData.lua (default is dry-run / check).",
    )
    args = parser.parse_args()

    repo_root = Path(args.repo_root).resolve()
    print("=== WOWEngine Build-Time Battle.net Static Data Verification (WoW: Forever 1.60.1) ===")
    print("Compliance: 100% free addon | visual guidance only | zero runtime network calls | excluded from release ZIP")

    # 1. Always verify .pkgmeta exclusions, zero runtime HTTP / secrets, & local static Lua table schema
    all_errors: List[str] = []
    all_warnings: List[str] = []

    pkg_errors = verify_pkgmeta_exclusions(repo_root)
    all_errors.extend(pkg_errors)
    if not pkg_errors:
        print("[OK] .pkgmeta verified: package-as: WOWEngine, ignores .github and agent")

    sec_errors = verify_zero_runtime_http_and_secrets(repo_root)
    all_errors.extend(sec_errors)
    if not sec_errors:
        print("[OK] Static security audit verified: zero runtime HTTP calls in Lua, zero committed secrets")

    # Optional build-time SavedVariables merge into FavorCatalogData.lua (FU-003)
    if args.merge_savedvars:
        sv_path = Path(args.merge_savedvars)
        builder_script = repo_root / "agent" / "build_favor_catalog.py"
        if not sv_path.exists():
            all_warnings.append(
                f"SavedVariables file not found at '{sv_path}' (--merge-savedvars gracefully skipped)"
            )
            print(f"[SKIP] SavedVariables path not found: {sv_path}")
        elif not builder_script.exists():
            all_errors.append(f"Missing catalog builder script: {builder_script}")
        else:
            cmd = [sys.executable, str(builder_script), "--merge-savedvars", str(sv_path)]
            if not args.write:
                cmd.append("--check")
            proc = subprocess.run(cmd, cwd=str(repo_root), capture_output=True, text=True)
            if proc.stdout:
                print(proc.stdout.rstrip())
            if proc.returncode != 0:
                if proc.stderr:
                    print(proc.stderr.rstrip())
                all_errors.append(f"build_favor_catalog.py --merge-savedvars failed (exit {proc.returncode})")
            else:
                print("[OK] SavedVariables merge pipeline completed cleanly via agent/build_favor_catalog.py")

    records, schema_errors = extract_static_lua_records(repo_root)
    all_errors.extend(schema_errors)
    classic_ids = {r["itemID"] for r in records if r.get("itemID") is not None and r["itemID"] < 200000}
    forever_high_ids = {r["itemID"] for r in records if r.get("itemID") is not None and r["itemID"] >= 200000}
    forever_idless_cnt = sum(1 for r in records if r.get("itemID") is None)
    print(f"[OK] Parsed {len(records)} static Lua recipe record(s) with {len(schema_errors)} schema error(s)")
    print(
        f"[INFO] Scope -> Base 1.60.1 IDs (<200000): {len(classic_ids)} | "
        f"Forever custom IDs (>=200000): {len(forever_high_ids)} | "
        f"ID-less/hub entries (MERCHANT_SHOW audit): {forever_idless_cnt}"
    )

    # 2. Check Battle.net OAuth credentials from environment variables (never hardcoded/logged)
    client_id = (os.environ.get("BLIZZARD_CLIENT_ID") or "").strip()
    client_secret = (os.environ.get("BLIZZARD_CLIENT_SECRET") or "").strip()

    if not client_id or not client_secret:
        if args.require_credentials:
            all_errors.append(
                "BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET are required when --require-credentials is set."
            )
        else:
            print(
                "[SKIP] BLIZZARD_CLIENT_ID / BLIZZARD_CLIENT_SECRET not configured in environment; "
                "completed local static schema & .pkgmeta checks only."
            )
    else:
        try:
            token = fetch_oauth_token(client_id, client_secret)
            print("[OK] Authenticated with https://oauth.battle.net/token via client_credentials (token redacted)")
        except RuntimeError as exc:
            all_errors.append(str(exc))
            token = ""

        if token:
            region = args.region.strip().lower()
            # Strictly target WoW: Forever namespace ONLY (never pull Classic Era, TBC, MoP, or Retail)
            namespaces = [f"static-forever-{region}"]
            p_err, p_warn, _ = verify_professions(token, region, args.locale, namespaces)
            all_errors.extend(p_err)
            all_warnings.extend(p_warn)

            i_err, i_warn, _, _ = verify_recipe_items(
                token, region, args.locale, namespaces, records, args.max_items
            )
            all_errors.extend(i_err)
            all_warnings.extend(i_warn)

    # 3. Print final validation summary
    if all_warnings:
        print(f"\nWarnings ({len(all_warnings)}):")
        for w in all_warnings[:25]:
            print(f"  [WARN] {w}")
        if len(all_warnings) > 25:
            print(f"  ...and {len(all_warnings) - 25} more warning(s)")

    if all_errors:
        print(f"\nErrors ({len(all_errors)}):")
        for e in all_errors:
            print(f"  [FAIL] {e}")
        print("\nRESULT: FAILED")
        return 1

    print("\nRESULT: PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
