![WoW Forever 1.60.1](https://img.shields.io/badge/WoW%3A%20Forever-1.60.1%20%7C%20Interface%2016001-0A192F?style=for-the-badge&labelColor=F5A623)
![Blizzard TOS Compliant](https://img.shields.io/badge/Blizzard%20TOS-100%25%20Compliant-10B981?style=for-the-badge&labelColor=0A192F)
![Zero Automation](https://img.shields.io/badge/Gameplay-Manual%20Clicks%20%7C%20Zero%20Scripts-00AEFF?style=for-the-badge&labelColor=0A192F)
![Dual Visual Themes](https://img.shields.io/badge/Themes-IllusoryBias%20%26%20Standard%20WoW-F5A623?style=for-the-badge&labelColor=0A192F)
![CurseForge Downloads](https://img.shields.io/curseforge/dt/1834847?style=for-the-badge&logo=curseforge&color=F5A623&labelColor=0A192F)

# WOWEngine for World of Warcraft: Forever (IllusoryBias)

Unified Horde & Alliance World of Warcraft addon built **exclusively for World of Warcraft: Forever (`1.60.1` / `Interface 16001`)**, **100% Free Forever (MIT)**, and **100% Blizzard TOS-compliant** (visual guidance and manual clicks only; zero automated `SendMail()`, `BuyMerchantItem()`, or talent-spending calls, zero runtime HTTP, and strictly native slash commands).

- **CurseForge Listing:** [curseforge.com/wow/addons/wowengine](https://www.curseforge.com/wow/addons/wowengine) (`Project ID 1834847`, current Full Stable `v1.61.19.11`)
- **Standalone Campfire Companion:** [Snuggies on CurseForge](https://www.curseforge.com/wow/addons/snuggies) (`Project ID 1854001`, `v1.0.15.03` — zero-conflict `_G.WOWEngineModules["Snuggies"]` + `_G.SnuggiesLoaded` bridge, hardware-secure Host Purple Diamond `{rt3}` `/tm` macrotext, zero-lag `O(1)` loot fast-path & bundled `SleepingBagTracker.lua` w/ Secret-Path Breadcrumbs)
- **Standalone Wave Planner Companion:** [ForeverWaves on CurseForge](https://www.curseforge.com/wow/addons/foreverwaves) (`Project ID 1870035`, `v1.0.4` — zero-conflict `_G.WOWEngineModules["ForeverWaves"]` bridge & shared `IllusoryBiasHub`)
- **Standalone Inn & Portal Network Companion:** [ForeverPort on CurseForge](https://www.curseforge.com/wow/addons/foreverport) (`Project ID 1874018`, `v1.0.4.02` — embedded as `WOWEngine_ForeverPort` child sub-addon with Classic Mage **Portal Sellers**, `Scroll of Liminal Passage` `213548` Inn-to-Inn network, zero-overlap Group Finder tab + LFG embed, Host Beacon Pill & Top-100 Leaderboards)
- **Standalone Crafter Market Companion:** [ForeverBarker on CurseForge](https://www.curseforge.com/wow/addons/foreverbarker) (`Project ID 1874152`, `v1.1.0.03` — embedded as `WOWEngine_ForeverBarker` child sub-addon with live crafter/services directory, Lockpicking `1-300` & bag lockbox matching, searchable recipe books, stacked Group Finder tab + mutual-yield LFG embed, Barker Beacon Pill & Top-100 Crafter Leaderboards)
- **CurseForge Page Copy & Launch Kit:** [`CURSEFORGE_PAGE_COPY.md`](./CURSEFORGE_PAGE_COPY.md)

## Key Features
- **Smart Mail Sorter & Multi-Alt Routing (`/hordeship`, `/allianceship`, `/wowship`, `/he setup`):** Manual-only batch staging (up to 12 items per alt), self-mail/Soulbound/active-Quest protection, unbound tradeable turn-in safety (including Darkmoon Faire turn-ins), First Aid `< 80` Linen priority, Custom Additions (`/he custom`), Per-Character Exclusions (`/he exclusions`), Comprehension Scrolls (`/he scrolls`), and BoE Rep routing (`/he rep`). `v1.60.22-beta.2+` adds **Progressive Profession Cascade + Favorites** (`/he fav` / `/he unfav` / `/he favs`), **Raw `Cooking` (1–300)** routing, **Account-Wide Fishing Pole Tracking** (`/he poles`), and **4-Addon Companion Synergy** (`/he deps`).
- **Dual Visual Themes (`/he theme`):** Live switching (no `/reload`) between **IllusoryBias Navy & Gold** (`#0A192F` / `#F5A623`) and **Standard WoW In-Game** styling across all windows, matrices, HUD pills, and the embedded Snuggies hub.
- **Auction House Profit Matrices & Wealth Ledger (`/he resale`, `/he matsprofit`, `/hordebank`):** Auctionator-backed BoE Recipe Resale & Reagents/Mats Profit matrices (with `v1.60.22-beta.2+` per-hub isolation across Horde, Alliance, Booty Bay & Merchant + `/he ahdebug`) and standalone Account Wealth Ledger.
- **Merchant's Favor, 3D Vendor Alerts, Map Pins & Matrices Hub (`/he matrices`, `/he pins`, `/he trainer`):** Shared 14-NPC Horde/Alliance **Merchant's Favor** catalog, RareScanner-style **3D `PlayerModel`** unlearned vendor recipe alerts, World Map & Minimap vendor/trainer pins with Minimap-Range Auto-Analysis, and **907 synced Forever recipes** across Master Completionism, Vendor, Trainer/Quest, Reputation, Book, and World Drop matrices.
- **Bag Upgrade Priority Matrix, Sorter & Completed-Quest `DEL?` Badges (`/he bagmatrix`, `/he delcheck`):** 48-slot Bank Vault & B1–B8 slot mapping (`/he bankdebug`), `/hordeship bags` & `/hordeship bank` sorting, and bottom-left crimson **`DEL?`** badges for verified completed non-repeatable quest items.
- **BiS Gear, Stat Caps, Talent Advisor, Spec Guides & 60-Second Point Watchdog (`/he plan`, `/he talent`, `/he stats`, `/he fullbis`, `/he guide`, `/he nag`):** Dual-Spec Plan Builder, 9-class Forever `C_Traits` Talent Advisor & live tree audit, Character Frame Stat Caps & Full Bracket BiS (Lv 1–29, 30–44, 45–59, 60), In-Game Spec Reference Sheet, and 60-second Unspent Talent & Legacy Point Watchdog with 100+ WoW-themed roasts.
- **Live Performance Tracker & FPS-Style HUD (`/he perf`, `/he perf hud`, `/he perfgraph`):** Gold/hr by source (Auction, Loot, Quest, Trade), XP/hr, Quests/hr, and Active vs. AFK tracking with movable HUD counters and pure-Lua running graphs.
- **Wave Planner 2.0, Gantt Chart, Auto-HUD, Cross-Continent Sleeping Bag Tracker & Built-In `Snuggies v1.0.15.02` Bridge (`/he wave`, `/he gantt`, `/he waveplan`, `/he sleep`, `/he snuggies`):** Simplified 3-step Wave Plan Wizard (4 toggles + 5 presets reproducing the 18-char / 27-spec / 7-sub-spec Horde & Alliance supply-chain roster), Groups x Waves x Phases Dashboard (`W1–W5`, 19 auto-detected phases), pooled native **Gantt Chart**, auto-targeting Questie-docked HUD (`Leapfrog` / `Vertical` + `[Auto]`/`[Pin]`), modular Lv 14+ Cozy Sleeping Bag tracker with live **Cross-Continent Fastest-Route Boat/Zeppelin Transit Arrow** & **Auto-Advancing Secret-Path Breadcrumbs**, and zero-conflict bridges for standalone **`Snuggies`** & **`ForeverWaves`**.
- **In-Game Bug Reporter (`/he bug`, `/he bugreport`):** Copy-pasteable diagnostics paired with the automated GitHub Actions Error-Triage Agent.

## Companion Addons (Recommended Optional Dependencies)
- **[Altoholic (+ DataStore)](https://www.curseforge.com/wow/addons/altoholic)** — Offline alt bag/48-slot bank/fishing-pole tracking, played-time priority, wealth ledger, known-recipe checks, and profession sync.
- **[Mastercraft (Forever 1–300)](https://www.curseforge.com/wow/addons/mastercraft-forever)** — Crafting profitability/leveling guidance, queued reagent mail protection, and yellow/orange recipe checks for Progressive Cascade.
- **[Questie](https://www.curseforge.com/wow/addons/questie)** — Docked Wave Heading integration and Forever QuestieDB lookups for completed-quest `DEL?` badges.
- **[Auctionator](https://www.curseforge.com/wow/addons/auctionator)** — Auction-hold mail protection and live per-hub AH profitability checks.
- **[Snuggies](https://www.curseforge.com/wow/addons/snuggies)** *(Zero-Conflict Companion, Project `1854001`)* — Standalone Cozy Sleeping Bag & Campfire Invite Hub; automatically shares a single instance and live theme sync when installed alongside WOWEngine.

## Repository & GitHub Actions
- `WOWEngine.toc` — Single WoW: Forever manifest (`## Interface: 16001`).
- `.github/workflows/version-check.yml` — Runs 3x daily monitoring `wowf` (WoW: Forever) and opens an Issue if a new Interface version is released.
- `.github/workflows/release.yml` & `.pkgmeta` — Packages strictly for `WOWEngine.toc` (`16001`) with `enable-toc-creation: no` via BigWigs Packager on `v*` tags.
- `.github/workflows/lua-ci.yml` — Automated Lua syntax (`luac5.1 -p`) and Blizzard TOS validator on push/PR.
- `.github/workflows/wowengine-error-triage.yml` — Automated Issue triage agent (`agent/triage_agent.py` & `agent/lua_validator.py`).
