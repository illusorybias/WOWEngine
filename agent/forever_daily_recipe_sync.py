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
