import json
from pathlib import Path

ca = json.loads(Path("agent/cache/forever_audit_cache.json").read_text(encoding="utf-8"))
for k in ("wowhead_npc", "wowdb_npc"):
    d = ca.get(k)
    if isinstance(d, dict) and d:
        first_k = next(iter(d))
        print(f"=== {k}[{first_k}] ===")
        print(json.dumps(d[first_k], indent=2)[:800])
