import json
import re
from pathlib import Path
from typing import Any

CACHE_MAP_KEYS = (
    "wowhead_item",
    "wowdb_item",
    "forevertome_index",
    "wowhead_npc",
    "wowdb_npc",
)

RECIPE_NAME_PREFIXES = (
    "pattern:",
    "recipe:",
    "schematic:",
    "plans:",
    "formula:",
    "manual:",
    "design:",
)


def _is_recipe_item_row(row: dict[str, Any]) -> bool:
    class_id = row.get("class_id")
    class_name = str(row.get("class_name") or "").strip().lower()
    subclass_name = str(row.get("subclass_name") or "").strip().lower()
    name = str(row.get("name") or row.get("recipe_name") or "").strip().lower()
    if class_id == 9 or class_name == "recipes" or "pattern" in subclass_name or "recipe" in subclass_name:
        return True
    if name.startswith(RECIPE_NAME_PREFIXES):
        return True
    if row.get("_cache_bucket") == "audited_recipes":
        return True
    return False


def _extract_from_cache_dict(data: dict[str, Any], origin: str, out: list[dict[str, Any]]) -> None:
    for map_key in CACHE_MAP_KEYS:
        container = data.get(map_key)
        if not isinstance(container, dict):
            continue
        for entry_key, entry_val in container.items():
            if isinstance(entry_val, dict):
                row = dict(entry_val)
                row.setdefault("_origin_file", origin)
                row.setdefault("_cache_bucket", map_key)
                row.setdefault("itemID", entry_key)
                out.append(row)
            elif isinstance(entry_val, list):
                for sub in entry_val:
                    if isinstance(sub, dict):
                        row = dict(sub)
                        row.setdefault("_origin_file", origin)
                        row.setdefault("_cache_bucket", map_key)
                        row.setdefault("itemID", entry_key)
                        out.append(row)


def load_raw_records(repo_root: Path) -> list[dict[str, Any]]:
    candidate_paths = [
        repo_root / "agent" / "reports" / "daily_drop_recipe_audit.json",
        repo_root / "agent" / "cache" / "forever_audit_cache.json",
        repo_root / "agent" / "cache" / "forever_drop_audit_cache.json",
    ]
    records: list[dict[str, Any]] = []
    for path in candidate_paths:
        if not path.exists():
            continue
        data = json.loads(path.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            if isinstance(data.get("audited_recipes"), list):
                for entry in data["audited_recipes"]:
                    if isinstance(entry, dict):
                        row = dict(entry)
                        row.setdefault("_origin_file", str(path))
                        row.setdefault("_cache_bucket", "audited_recipes")
                        records.append(row)
            _extract_from_cache_dict(data, str(path), records)
    return [r for r in records if _is_recipe_item_row(r)]

from dataclasses import dataclass, field
from datetime import datetime, timezone
import argparse

PROFESSION_TARGETS: dict[str, dict[str, int]] = {
    "Alchemy": {"type_id": 6, "base": 138, "buffer": 50},
    "Blacksmithing": {"type_id": 4, "base": 354, "buffer": 50},
    "Cooking": {"type_id": 5, "base": 117, "buffer": 50},
    "Enchanting": {"type_id": 8, "base": 166, "buffer": 50},
    "Engineering": {"type_id": 3, "base": 171, "buffer": 50},
    "First Aid": {"type_id": 7, "base": 17, "buffer": 50},
    "Fishing": {"type_id": 9, "base": 3, "buffer": 50},
    "Leatherworking": {"type_id": 1, "base": 434, "buffer": 50},
    "Mining": {"type_id": 12, "base": 0, "buffer": 50},
    "Tailoring": {"type_id": 2, "base": 335, "buffer": 50},
}

PURE_FOREVER_LOCATIONS: set[str] = {
    "Ashenvale",
    "Dun Morogh",
    "Duskwood",
    "Stonetalon Mountains",
    "Wetlands",
    "Tirisfal Glades",
    "The Hinterlands",
    "Un'Goro Crater",
    "Desolace",
    "Swamp of Sorrows",
    "Blasted Lands",
    "Dustwallow Marsh",
    "Silithus",
    "Deadwind Pass",
    "The Barrens",
    "Durotar",
    "Orgrimmar",
    "Thunder Bluff",
    "Undercity",
    "Ironforge",
    "Stormwind City",
    "Darnassus",
    "Redridge Mountains",
    "Westfall",
    "Elwynn Forest",
    "Silverpine Forest",
    "Hillsbrad Foothills",
    "Arathi Highlands",
    "Stranglethorn Vale",
    "Badlands",
    "Searing Gorge",
    "Burning Steppes",
    "Tanaris",
    "Feralas",
    "Azshara",
    "Felwood",
    "Winterspring",
    "Western Plaguelands",
    "Eastern Plaguelands",
    "Dire Maul",
    "Blackrock Spire",
    "Blackrock Depths",
    "Molten Core",
    "Blackwing Lair",
    "Timbermaw Hold",
    "Blackmaw Hold",
    "Shadowgale Forest",
    "Zephras Isle",
    "Merchant's Favor Hub",
    "World Drop",
    "Dungeon Drop",
    "Raid Drop",
    "Quest Reward",
}

BANNED_VERSION_MARKERS = (
    "classic era",
    "vanilla",
    "season of discovery",
    "sod",
    "tbc",
    "burning crusade",
    "wrath",
    "cataclysm",
    "mists of pandaria",
    "mop",
    "retail",
    "1.15",
    "2.5",
    "3.4",
    "4.4",
    "5.5",
    "11.",
    "12.",
)


@dataclass
class SourceEntry:
    source_type: str
    name: str
    zone: str = ""
    coords: str = ""
    faction: str = ""
    sell_price_copper: int | None = None
    game_version: str = "WoW: Forever 1.60.1"


@dataclass
class RecipeRecord:
    item_id: int
    name: str
    profession: str
    type_id: int
    sources: list[SourceEntry] = field(default_factory=list)
    location_issues: list[str] = field(default_factory=list)


def normalize_profession(raw: str) -> str | None:
    cleaned = raw.strip().lower()
    aliases = {
        "alchemy": "Alchemy",
        "alchemy recipes": "Alchemy",
        "blacksmith": "Blacksmithing",
        "blacksmithing": "Blacksmithing",
        "blacksmithing plans": "Blacksmithing",
        "cooking": "Cooking",
        "cooking recipes": "Cooking",
        "enchanting": "Enchanting",
        "enchanting formulas": "Enchanting",
        "engineering": "Engineering",
        "engineering schematics": "Engineering",
        "first aid": "First Aid",
        "first aid manuals": "First Aid",
        "fishing": "Fishing",
        "fishing books": "Fishing",
        "leatherworking": "Leatherworking",
        "leatherworking patterns": "Leatherworking",
        "letherworking": "Leatherworking",
        "mining": "Mining",
        "tailoring": "Tailoring",
        "tailoring patterns": "Tailoring",
    }
    return aliases.get(cleaned)


def is_pure_forever(text: str) -> bool:
    lowered = text.lower()
    return not any(marker in lowered for marker in BANNED_VERSION_MARKERS)


def build_slice_offsets(profession: str) -> list[int]:
    spec = PROFESSION_TARGETS[profession]
    target = int(spec["base"]) + int(spec["buffer"])
    return list(range(0, target, 50))


def parse_coords(coords: str) -> bool:
    if not coords.strip():
        return True
    return bool(re.fullmatch(r"\d{1,2}(?:\.\d)?,\s*\d{1,2}(?:\.\d)?", coords.strip()))


def _load_wowhead_npc_index(repo_root: Path) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    by_id: dict[str, dict[str, Any]] = {}
    by_name: dict[str, dict[str, Any]] = {}
    cache_path = repo_root / "agent" / "cache" / "forever_audit_cache.json"
    if not cache_path.exists():
        return by_id, by_name
    data = json.loads(cache_path.read_text(encoding="utf-8"))
    npc_map = data.get("wowhead_npc") if isinstance(data, dict) else None
    if not isinstance(npc_map, dict):
        return by_id, by_name
    for npc_id, info in npc_map.items():
        if not isinstance(info, dict):
            continue
        zone_name = str(info.get("zone_name") or "").strip()
        raw_coords = info.get("coords")
        coord_str = ""
        if isinstance(raw_coords, list) and raw_coords and isinstance(raw_coords[0], (list, tuple)) and len(raw_coords[0]) >= 2:
            coord_str = f"{raw_coords[0][0]}, {raw_coords[0][1]}"
        entry = {"zone": zone_name, "coords": coord_str, "name": str(info.get("name") or "").strip()}
        by_id[str(npc_id).strip()] = entry
        if entry["name"]:
            by_name[entry["name"].lower()] = entry
    return by_id, by_name


def cross_check_locations(record: RecipeRecord) -> None:
    issues: list[str] = []
    if not record.sources:
        issues.append("missing_source")
        record.location_issues = sorted(set(issues))
        return

    verified_zone_count = 0
    for src in record.sources:
        ver_blob = f"{src.game_version} {src.name} {src.zone}"
        if not is_pure_forever(ver_blob):
            issues.append(f"non_forever_marker:{src.name or src.zone}")
        z = src.zone.strip()
        if z:
            if z in PURE_FOREVER_LOCATIONS:
                verified_zone_count += 1
            else:
                issues.append(f"unverified_forever_zone:{z}")
        if not parse_coords(src.coords):
            issues.append(f"bad_coords:{src.coords}")

    if verified_zone_count == 0 and not any(i.startswith("unverified_forever_zone:") for i in issues):
        issues.append(f"missing_verified_zone:{record.profession}")

    record.location_issues = sorted(set(issues))



def sync_database(repo_root: Path) -> dict[str, Any]:
    raw_records = load_raw_records(repo_root)
    npc_by_id, npc_by_name = _load_wowhead_npc_index(repo_root)
    by_item_id: dict[int, RecipeRecord] = {}
    rejected_non_forever = 0

    for row in raw_records:
        raw_version = str(row.get("version") or row.get("gameVersion") or row.get("client") or "WoW: Forever 1.60.1")
        row_blob = f"{raw_version} {row.get('name', '')} {row.get('zone', '')} {row.get('sourceType', '')}"
        if not is_pure_forever(row_blob):
            rejected_non_forever += 1
            continue

        prof = normalize_profession(str(row.get("prof") or row.get("profession") or row.get("subclass_name") or ""))
        if not prof:
            continue

        item_id_raw = row.get("itemID") or row.get("item_id") or row.get("itemId") or row.get("id")
        try:
            item_id = int(item_id_raw)
        except (TypeError, ValueError):
            continue

        name = str(row.get("name") or row.get("recipe_name") or f"Recipe #{item_id}").strip()
        type_id = int(PROFESSION_TARGETS[prof]["type_id"])

        record = by_item_id.get(item_id)
        if record is None:
            record = RecipeRecord(
                item_id=item_id,
                name=name,
                profession=prof,
                type_id=type_id,
            )
            by_item_id[item_id] = record

        vendor_ref = str(row.get("vendor") or row.get("npc") or row.get("npcID") or row.get("vendorID") or "").strip()
        npc_hit = npc_by_id.get(vendor_ref) or npc_by_name.get(vendor_ref.lower())
        resolved_zone = str(row.get("zone") or row.get("location") or row.get("farmingZones") or "").strip()
        resolved_coords = str(row.get("coords") or row.get("xy") or "").strip()
        if npc_hit:
            if not resolved_zone and npc_hit.get("zone"):
                resolved_zone = npc_hit["zone"]
            if not resolved_coords and npc_hit.get("coords"):
                resolved_coords = npc_hit["coords"]

        source = SourceEntry(
            source_type=str(row.get("sourceType") or row.get("source_type") or row.get("source") or "vendor").strip().lower(),
            name=str(row.get("vendor") or row.get("npc") or row.get("drop_from") or row.get("quest") or name).strip(),
            zone=resolved_zone,
            coords=resolved_coords,
            faction=str(row.get("faction") or "").strip(),
            sell_price_copper=row.get("sell_price_copper"),
            game_version="WoW: Forever 1.60.1",
        )

        existing_keys = {
            (s.source_type, s.name.lower(), s.zone.lower(), s.coords) for s in record.sources
        }
        src_key = (source.source_type, source.name.lower(), source.zone.lower(), source.coords)
        if src_key not in existing_keys:
            record.sources.append(source)

    per_profession_counts: dict[str, int] = {p: 0 for p in PROFESSION_TARGETS}
    location_flagged_count = 0
    serialized_recipes: list[dict[str, Any]] = []

    for item_id in sorted(by_item_id):
        rec = by_item_id[item_id]
        cross_check_locations(rec)
        per_profession_counts[rec.profession] += 1
        if rec.location_issues:
            location_flagged_count += 1
        serialized_recipes.append(
            {
                "item_id": rec.item_id,
                "name": rec.name,
                "profession": rec.profession,
                "type_id": rec.type_id,
                "game_version": "WoW: Forever 1.60.1",
                "sources": [
                    {
                        "source_type": s.source_type,
                        "name": s.name,
                        "zone": s.zone,
                        "coords": s.coords,
                        "faction": s.faction,
                        "sell_price_copper": s.sell_price_copper,
                        "game_version": s.game_version,
                    }
                    for s in rec.sources
                ],
                "location_issues": rec.location_issues,
            }
        )

    pagination_plan = {
        prof: {
            "type_id": spec["type_id"],
            "base": spec["base"],
            "buffer": spec["buffer"],
            "buffered_target": spec["base"] + spec["buffer"],
            "tracked_unique_recipes": per_profession_counts[prof],
            "slice_offsets": build_slice_offsets(prof),
        }
        for prof, spec in PROFESSION_TARGETS.items()
    }

    report = {
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "game_version": "WoW: Forever 1.60.1",
        "interface": 16001,
        "unique_recipe_count": len(serialized_recipes),
        "duplicate_recipe_ids": 0,
        "rejected_non_forever_rows": rejected_non_forever,
        "location_flagged_recipes": location_flagged_count,
        "total_listview_base": sum(s["base"] for s in PROFESSION_TARGETS.values()),
        "total_buffered_target": sum(s["base"] + s["buffer"] for s in PROFESSION_TARGETS.values()),
        "per_profession_unique_counts": per_profession_counts,
        "pagination_plan": pagination_plan,
        "recipes": serialized_recipes,
    }

    out_dir = repo_root / "agent" / "reports"
    out_dir.mkdir(parents=True, exist_ok=True)
    db_path = out_dir / "forever_pure_recipes_db.json"
    summary_path = out_dir / "daily_forever_location_audit.md"

    db_path.write_text(json.dumps(report, indent=2), encoding="utf-8")

    lines = [
        "# Pure WoW: Forever Daily Recipe & Location Audit",
        "",
        "- **Game Version:** WoW: Forever 1.60.1 (Interface 16001)",
        f"- **Unique Recipes Tracked:** {report['unique_recipe_count']}",
        f"- **Duplicate Recipe IDs:** {report['duplicate_recipe_ids']}",
        f"- **Rejected Non-Forever Rows:** {report['rejected_non_forever_rows']}",
        f"- **Recipes With Location Issues:** {report['location_flagged_recipes']}",
        f"- **Listview Base / Buffered Target (+50/prof):** {report['total_listview_base']} / {report['total_buffered_target']}",
        "",
        "## Per-Profession Coverage & +50 Buffered Targets",
        "",
        "| Profession | type_id | Base | +50 Target | Tracked Unique | Slices |",
        "|---|---:|---:|---:|---:|---|",
    ]
    for prof, info in pagination_plan.items():
        slices_str = ", ".join(str(x) for x in info["slice_offsets"])
        lines.append(
            f"| {prof} | type:{info['type_id']} | {info['base']} | {info['buffered_target']} | "
            f"{info['tracked_unique_recipes']} | {slices_str} |"
        )

    flagged = [r for r in serialized_recipes if r["location_issues"]]
    lines.extend(["", "## Location Cross-Check Flags", ""])
    if not flagged:
        lines.append("- No location issues detected.")
    else:
        for r in flagged:
            lines.append(f"- **{r['name']}** (`item_id: {r['item_id']}`, {r['profession']}): {', '.join(r['location_issues'])}")

    summary_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description="Pure WoW: Forever daily recipe and location audit.")
    parser.add_argument("--repo-root", default=".", help="Repository root path")
    parser.add_argument("--strict", action="store_true", help="Fail if any location issues or non-Forever leaks exist")
    args = parser.parse_args()

    report = sync_database(Path(args.repo_root).resolve())
    print(f"PURE FOREVER UNIQUE RECIPES: {report['unique_recipe_count']}")
    print(f"REJECTED NON-FOREVER ROWS: {report['rejected_non_forever_rows']}")
    print(f"LOCATION FLAGGED RECIPES: {report['location_flagged_recipes']}")

    if args.strict and (report["rejected_non_forever_rows"] > 0 or report["location_flagged_recipes"] > 0):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
