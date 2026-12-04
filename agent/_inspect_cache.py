import json
from pathlib import Path

for rel in [
    "agent/reports/daily_drop_recipe_audit.json",
    "agent/cache/forever_audit_cache.json",
    "agent/cache/forever_drop_audit_cache.json",
]:
    p = Path(rel)
    if not p.exists():
        print(rel, "MISSING")
        continue
    data = json.loads(p.read_text(encoding="utf-8"))
    if isinstance(data, dict):
        print(f"=== {rel} === keys: {list(data.keys())}")
        if isinstance(data.get("audited_recipes"), list):
            print("  audited_recipes count:", len(data["audited_recipes"]))
            if data["audited_recipes"]:
                print("  audited_recipes[0] keys:", list(data["audited_recipes"][0].keys()))
        for bucket in ("wowhead_item", "wowdb_item", "forevertome_index", "wowhead_npc", "wowdb_npc"):
            val = data.get(bucket)
            if isinstance(val, dict):
                sample_k = next(iter(val), None)
                sample_v = val.get(sample_k) if sample_k is not None else None
                print(f"  {bucket}: dict len={len(val)} | sample key={sample_k} | sample type={type(sample_v).__name__}")
                if isinstance(sample_v, dict):
                    print(f"    sample keys: {list(sample_v.keys())}")
            elif isinstance(val, list):
                print(f"  {bucket}: list len={len(val)}")
