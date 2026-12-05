# Changelog

## 1.60.21-beta.2 (Beta Release — Snuggies Toast /s Fix, ERR-034)

- Fixed `ADDON_ACTION_BLOCKED` on the embedded Snuggies toast `"Ask for Snuggies (/s)"`, host `/s` shout buttons, and Main Hub `Ask (/s)` button by upgrading open-world `/say` controls to `SecureActionButtonTemplate` with pure native `/say` `macrotext` and `InCombatLockdown()` guards (byte-identical with standalone `Snuggies v1.0.0-beta.2`).

## 1.60.21-beta.1 (Beta Release)

- Target: World of Warcraft: Forever (`1.60.1` / `Interface 16001`) exclusively.
- Embedded Snuggies Module (`Snuggies.lua`): Added zero-conflict `_G.SnuggiesLoaded` Campfire & Cozy Sleeping Bag invite manager, humorous refresh toasts with 1-click `"Ask for Snuggies (/s)"` hardware-event button, auto-invite host mode with multi-host jitter & 5-minute derivative redirect cooldown, 3/3 stack turnover toast, and peer-synced Horde & Alliance Leaderboards + pure-Lua 12-bucket stats graph.
- Seamless WOWEngine Integration: Added `/he snuggies` slash alias, `Snuggies Hub` minimap quick link, `OptionalDeps: Snuggies` single-instance sharing, and live dual-theme synchronization (IllusoryBias Navy & Gold + Standard WoW) with `BackdropTemplateMixin` & safe `RAID`/`PARTY`/`GUILD`/`SnuggiesNet` peer-sync guards.
- 100% Blizzard TOS Compliant: Zero `/run`, zero `/script`, zero runtime HTTP calls in Lua, and strictly native slash macros (`/snuggies toggle`, `/snuggies ask`, `/snuggies down`, `/snuggies`, `/snuggies status`).

## 1.60.20 (Full Release)

- Target: World of Warcraft: Forever (`1.60.1` / `Interface 16001`) exclusively.
- Pure Forever Recipe Sync: Tracks 907 unique WoW: Forever 1.60.1 recipes across professions with 0 duplicate recipe IDs, 2 non-Forever rows rejected, 180 zone-verified recipes, 0 unverified zones, and 0 bad coordinate formats (`ForeverSyncedRecipes.lua` wired into `WOWEngine.toc`).
- Verification & TOS Guardrails: Keeps unverified zones, coordinates, IDs, stat caps, and BiS entries set to `nil` until verified; maintains zero runtime HTTP calls in Lua and zero `/run` or `/script` macros.
- UI & Companion Guides: Preserves Standard WoW and IllusoryBias Navy & Gold theme support alongside the 48 two-page class/spec PDF guides (`WOWEngine_IllusoryBias_Forever_1.60.1_Guides.zip`).
