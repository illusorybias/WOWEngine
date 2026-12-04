import json
from pathlib import Path

db = json.loads(Path("agent/reports/forever_pure_recipes_db.json").read_text(encoding="utf-8"))
for rec in db.get("recipes", [])[:5]:
    print(rec["item_id"], rec["name"], "|", rec["profession"], "| sources:", rec["sources"], "| issues:", rec["location_issues"])
