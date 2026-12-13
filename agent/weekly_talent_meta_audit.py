#!/usr/bin/env python3
"""
WOWEngine Weekly Talent, GuideIndex & WavePlanner Meta Audit (WoW: Forever 1.60.1)
==================================================================================
Runs deterministically (zero runtime network dependency) in CI every Sunday 08:00 CST
and via workflow_dispatch to verify:
  - Gate 1: All TalentAdvisor.lua class builds sum to 51 points with valid tabs (1..3)
            and zero non-Forever expansion bleed.
  - Gate 2: All GuideIndex.lua entries reference valid TalentAdvisor buildIds, valid
            51-point X/Y/Z allocations, and zero stale Nov-25-Hotfix / Classic bleed.
  - Gate 3: WavePlannerEngine.lua preserves exact 18 Horde & 18 Alliance canonical slots
            (G1-G5 = 4/4/4/4/2), all 7 Forever crafting sub-spec spellIDs, 5 Waves x 19 Phases,
            and zero DIALOG frames.
"""

from __future__ import annotations

import argparse
import datetime as dt
import pathlib
import re
import sys


FOREVER_CLASSES = {
    "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
    "SHAMAN", "MAGE", "WARLOCK", "DRUID",
}

BLEED_PATTERNS = [
    re.compile(r"\b(?:Outland|Northrend|Cataclysm|Pandaria|Draenor|Shadowlands|Dragonflight)\b", re.I),
    re.compile(r"\b(?:Death\s+Knight|Demon\s+Hunter|Evoker|Monk)\b", re.I),
    re.compile(r"\b(?:TBC|WotLK|Season of Discovery)\b", re.I),
]

REQUIRED_SUBSPEC_SPELLS = [9788, 9787, 20219, 20222, 10658, 10660, 10656]


def strip_lua_comments(text: str) -> str:
    return re.sub(r"--[^\n]*", "", text)


def audit_talent_advisor(repo_root: pathlib.Path) -> tuple[list[str], dict]:
    errors: list[str] = []
    ta_path = repo_root / "TalentAdvisor.lua"
    txt = ta_path.read_text(encoding="utf-8")

    # Locate TA.BUILDS block
    m_start = re.search(r"TA\.BUILDS\s*=\s*\{", txt)
    if not m_start:
        return ["TalentAdvisor.lua: TA.BUILDS table not found"], {"builds": 0, "build_ids": set()}

    # Extract balanced TA.BUILDS table
    idx = m_start.end() - 1
    depth = 0
    end_idx = len(txt)
    for pos in range(idx, len(txt)):
        ch = txt[pos]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                end_idx = pos + 1
                break
    builds_block = txt[idx:end_idx]

    # Parse every build entry with id = "..." and order = { ... }
    build_ids: set[str] = set()
    build_count = 0
    for m_id in re.finditer(r'id\s*=\s*"([^"]+)"\s*,\s*label\s*=\s*"([^"]+)"', builds_block):
        bid = m_id.group(1)
        label = m_id.group(2)
        build_count += 1
        build_ids.add(bid)

        # Find matching order = { ... } after this id
        m_ord = re.search(r"order\s*=\s*\{", builds_block[m_id.end():])
        if not m_ord:
            errors.append(f"TalentAdvisor.lua: build '{bid}' missing order table")
            continue
        o_start = m_id.end() + m_ord.end() - 1
        d = 0
        o_end = len(builds_block)
        for p in range(o_start, len(builds_block)):
            if builds_block[p] == "{":
                d += 1
            elif builds_block[p] == "}":
                d -= 1
                if d == 0:
                    o_end = p + 1
                    break
        order_chunk = strip_lua_comments(builds_block[o_start:o_end])
        entries = re.findall(r"\{\s*(\d+)\s*,\s*\"([^\"]+)\"\s*,\s*(\d+)\s*\}", order_chunk)
        if not entries:
            errors.append(f"TalentAdvisor.lua: build '{bid}' has 0 parsed talent entries")
            continue

        total_pts = 0
        for tab_s, t_name, pts_s in entries:
            tab = int(tab_s)
            pts = int(pts_s)
            if tab not in (1, 2, 3):
                errors.append(f"TalentAdvisor.lua: build '{bid}' invalid tab {tab} on '{t_name}'")
            if pts <= 0 or pts > 5:
                errors.append(f"TalentAdvisor.lua: build '{bid}' invalid rank {pts} on '{t_name}'")
            total_pts += pts

        if total_pts != 51:
            errors.append(f"TalentAdvisor.lua: build '{bid}' ({label}) sums to {total_pts} pts (expected 51)")

        # Check label/mechanicNote snippet for expansion bleed
        meta_snippet = builds_block[m_id.start():o_start]
        for bp in BLEED_PATTERNS:
            hit = bp.search(meta_snippet)
            if hit:
                errors.append(f"TalentAdvisor.lua: build '{bid}' non-Forever bleed token '{hit.group(0)}'")

    return errors, {"builds": build_count, "build_ids": build_ids}


def audit_guide_index(repo_root: pathlib.Path, valid_build_ids: set[str]) -> tuple[list[str], dict]:
    errors: list[str] = []
    gi_path = repo_root / "GuideIndex.lua"
    txt = gi_path.read_text(encoding="utf-8")

    if "Nov 25 Hotfix" in txt:
        errors.append("GuideIndex.lua: stale 'Nov 25 Hotfix' label still present")

    # Parse entries containing class + buildId
    entries = re.findall(r"\{[^{}]*class\s*=\s*\"([A-Z]+)\"[^{}]*buildId\s*=\s*\"([^\"]+)\"[^{}]*\}", txt)
    alloc_checks = 0
    for cls, bid in entries:
        if cls == "GENERAL" and bid.startswith("general_"):
            continue
        if cls not in FOREVER_CLASSES:
            errors.append(f"GuideIndex.lua: non-Forever class '{cls}' on buildId '{bid}'")
        if valid_build_ids and bid not in valid_build_ids:
            errors.append(f"GuideIndex.lua: unknown buildId '{bid}' not found in TalentAdvisor.lua")

    for m_alloc in re.finditer(r'(?:pveAlloc|pvpAlloc|alloc)\s*=\s*"(\d+)/(\d+)/(\d+)"', txt):
        alloc_checks += 1
        s = int(m_alloc.group(1)) + int(m_alloc.group(2)) + int(m_alloc.group(3))
        if s != 51:
            errors.append(f"GuideIndex.lua: allocation '{m_alloc.group(0)}' sums to {s} (expected 51)")

    for bp in BLEED_PATTERNS:
        for hit in bp.finditer(txt):
            errors.append(f"GuideIndex.lua: non-Forever bleed token '{hit.group(0)}'")

    return errors, {"guide_entries": len(entries), "alloc_checks": alloc_checks}


def audit_wave_planner(repo_root: pathlib.Path) -> tuple[list[str], dict]:
    errors: list[str] = []
    wp_path = repo_root / "Modules" / "WOWEngine_Waves" / "WavePlannerEngine.lua"
    if not wp_path.exists():
        wp_path = repo_root / "WavePlannerEngine.lua"
    txt = wp_path.read_text(encoding="utf-8")

    slots = re.findall(r'slot\s*=\s*(\d+),\s*defaultGroup\s*=\s*(\d+),\s*class\s*=\s*"([A-Z]+)"', txt)
    if len(slots) != 18:
        errors.append(f"WavePlannerEngine.lua: expected 18 canonical slots, found {len(slots)}")

    g_counts: dict[int, int] = {}
    for _, g_s, cls in slots:
        g = int(g_s)
        g_counts[g] = g_counts.get(g, 0) + 1
        if cls not in FOREVER_CLASSES:
            errors.append(f"WavePlannerEngine.lua: non-Forever class '{cls}' in CANONICAL_18")

    expected_groups = [4, 4, 4, 4, 2]
    actual_groups = [g_counts.get(i, 0) for i in range(1, 6)]
    if actual_groups != expected_groups:
        errors.append(f"WavePlannerEngine.lua: group sizes {actual_groups} != expected {expected_groups}")

    for sp in REQUIRED_SUBSPEC_SPELLS:
        if f"spellID = {sp}" not in txt:
            errors.append(f"WavePlannerEngine.lua: missing Forever crafting sub-spec spellID {sp}")

    phases = re.findall(r'\{\s*id\s*=\s*"(P\d\.\d)",\s*wave\s*=\s*(\d)', txt)
    if len(phases) != 19:
        errors.append(f"WavePlannerEngine.lua: expected 19 atomic phases, found {len(phases)}")

    if 'SetFrameStrata("DIALOG")' in txt or "FULLSCREEN_DIALOG" in txt:
        errors.append("WavePlannerEngine.lua: forbidden DIALOG/FULLSCREEN_DIALOG strata found")

    return errors, {"slots": len(slots), "groups": actual_groups, "phases": len(phases)}


def main() -> int:
    parser = argparse.ArgumentParser(description="WOWEngine Weekly Talent & Meta Audit (Forever 1.60.1)")
    parser.add_argument("--repo-root", default=".", help="Path to WOWEngine repo root")
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if any audit gate fails")
    args = parser.parse_args()

    repo_root = pathlib.Path(args.repo_root).resolve()
    e1, m1 = audit_talent_advisor(repo_root)
    e2, m2 = audit_guide_index(repo_root, m1.get("build_ids", set()))
    e3, m3 = audit_wave_planner(repo_root)
    all_errors = e1 + e2 + e3

    now_utc = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    report_dir = repo_root / "agent" / "reports"
    report_dir.mkdir(parents=True, exist_ok=True)
    report_path = report_dir / "weekly-talent-meta-audit.md"

    lines = [
        "# WOWEngine Weekly Talent, GuideIndex & WavePlanner Audit (WoW: Forever 1.60.1)",
        "",
        f"- **Run Timestamp:** {now_utc}",
        f"- **Target Client:** World of Warcraft: Forever (`1.60.1` / `Interface 16001`)",
        f"- **Total Errors:** `{len(all_errors)}`",
        "",
        "## Gate Summary",
        "",
        "| Gate | Checked | Errors | Status |",
        "| :--- | :--- | ---: | :--- |",
        f"| Gate 1 — `TalentAdvisor.lua` Builds (`51/51` pts, Forever-only) | {m1['builds']} builds | {len(e1)} | {'PASS' if not e1 else 'FAIL'} |",
        f"| Gate 2 — `GuideIndex.lua` Spec & Build Integrity | {m2['guide_entries']} entries / {m2['alloc_checks']} allocs | {len(e2)} | {'PASS' if not e2 else 'FAIL'} |",
        f"| Gate 3 — `WavePlannerEngine.lua` Canonical 18 & 5x19 Matrix | {m3['slots']} slots {m3['groups']}, {m3['phases']} phases | {len(e3)} | {'PASS' if not e3 else 'FAIL'} |",
        "",
    ]
    if all_errors:
        lines.append("## Errors")
        lines.append("")
        for err in all_errors:
            lines.append(f"- {err}")
        lines.append("")

    report_path.write_text("\n".join(lines), encoding="utf-8")

    print("=" * 64)
    print("WOWEngine Weekly Talent, GuideIndex & WavePlanner Audit (1.60.1)")
    print("=" * 64)
    print(f"Gate 1 (TalentAdvisor 51/51 Builds): {m1['builds']} builds | {len(e1)} errors")
    print(f"Gate 2 (GuideIndex Build Integrity): {m2['guide_entries']} entries / {m2['alloc_checks']} allocs | {len(e2)} errors")
    print(f"Gate 3 (WavePlanner 18 / 5x19):      {m3['slots']} slots {m3['groups']} / {m3['phases']} phases | {len(e3)} errors")
    print("-" * 64)
    print(f"TOTAL ERRORS: {len(all_errors)}")
    print(f"Report: {report_path}")
    for err in all_errors:
        print(f"  [ERR] {err}")

    if args.strict and all_errors:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
