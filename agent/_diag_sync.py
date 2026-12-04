import sys
from pathlib import Path

sys.path.insert(0, "agent")
import forever_daily_recipe_sync as m

print("has sync_database:", hasattr(m, "sync_database"))
print("has main:", hasattr(m, "main"))
if hasattr(m, "load_raw_records"):
    raw = m.load_raw_records(Path("."))
    print("raw recipe rows:", len(raw))
    if raw:
        print("sample keys:", list(raw[0].keys()))
        print("sample row:", raw[0])
