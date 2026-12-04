## 1.60.20 (Full Release)
- Pure WoW: Forever 1.60.1 (Interface 16001) sync with 907 unique recipes, 0 duplicates, 2 non-Forever rows rejected, 180 zone-verified, 0 unverified zones, and 0 bad coordinate strings (unverified fields remain nil).
- Preserves Standard WoW and IllusoryBias Navy & Gold themes, zero runtime HTTP calls in Lua, and zero /run or /script macros.

# Changelog

## v1.60.19 (WoW: Forever 1.60.1 / Interface 16001)

- **Bag Matrix Scroll & Bank Slot Bounds**: Clipped the Bag Upgrade Priority Matrix scroll container cleanly above the bottom action bar so bottom rows never bleed into the footer, and adjusted bank bag (`B1`–`B8`) and `Bank Cap` cell text bounds so labels fit inside their bars without clipping.
- **Forever 48-Slot Bank & Live Scan Sync**: Aligned bank vault and bag slot tracking to WoW: Forever's 48-slot main bank grid and `B1`–`B8` bank bag slots, and updated `Scan & Refresh` while at the bank to immediately reflect removed bags and update `SavedVariables`.
- **Full World & Dungeon Drop Recipe Audit**: Added `agent/forever_drop_recipe_audit.py` alongside `agent/forever_vendor_audit.py` (`0` errors across 132 vendors / 527 vendor recipes and 180 drop recipes / 49 quest recipes), including `Pattern: Green Silk Pack` (Tailoring 140) and `Vendors` / `World Drops` / `All` Recipe Matrix filtering.
- **Cached Inventory/Bank View & Legacy Points Toast**: Refreshed equipped inventory bags (`Inv / 64` excluding Reagent bag) without requiring the bank to open, rendered cached `SavedVariables` bank data when away from a banker, and fixed the 1-minute unspent Legacy Points toast reminder plus `/we legacytest`.
