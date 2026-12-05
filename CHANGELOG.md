# 1.60.20 (Full Release)

- Target: World of Warcraft: Forever (1.60.1 / Interface 16001) exclusively.
- Pure Forever Recipe Sync: Tracks 907 unique WoW: Forever 1.60.1 recipes across professions with 0 duplicate recipe IDs, 2 non-Forever rows rejected, 180 zone-verified recipes, 0 unverified zones, and 0 bad coordinate formats (`ForeverSyncedRecipes.lua` wired into `WOWEngine.toc`).
- Verification & TOS Guardrails: Keeps unverified zones, coordinates, IDs, stat caps, and BiS entries set to `nil` until verified; maintains zero runtime HTTP calls in Lua and zero `/run` or `/script` macros.
- UI & Companion Guides: Preserves Standard WoW and IllusoryBias Navy & Gold theme support alongside the 48 two-page class/spec PDF guides (`WOWEngine_IllusoryBias_Forever_1.60.1_Guides.zip`).
