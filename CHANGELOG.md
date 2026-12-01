### v1.60.12-beta.19
- Fixed Hillsbrad Foothills (`62.3, 19.0`) vendor Christoph Jeffcoat to list `Recipe: Shadow Protection Potion` (`BoP`) and `Pattern: Thick Murloc Armor` (`BoP`) and removed `Recipe: Hot Lion Chops` and quest-reward `Recipe: Soothing Turtle Bisque` (`ERR-010`).
- Prevented alt mail staging (such as sending Wool to an alt) from triggering the unlearned-BoP-recipe purchase confirmation dialog.
- Added `Mute Forever`, `This Session`, and `30 Mins` mute durations with automatic expiry and a `Re-Enable` / `Keep Muted` popup with the exact unmute settings path (`FU-026`).
- Hardened `MC Auto-Hide: ON` across mailbox open and `Stage Shipment` (`FU-015`).
- Added a build-time WoW: Forever recipe scraper under `agent/` scoped to `wowhead.com/forever` (excluded from release ZIP; zero runtime Lua network calls).