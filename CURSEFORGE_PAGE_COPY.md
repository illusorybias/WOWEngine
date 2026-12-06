# WOWEngine — CurseForge Page Refresh & Release Copy Kit

- **Addon:** **WOWEngine** by **IllusoryBias**
- **CurseForge Listing:** `https://www.curseforge.com/wow/addons/wowengine` (Project ID `1834847`)
- **GitHub Repository:** `https://github.com/IllusoryBias/WOWEngine`
- **Target Game:** **World of Warcraft: Forever (`1.60.1` / `Interface 16001`)** *(strictly locked to WoW: Forever `Interface 16001`)*
- **Verified Versions Grounded in Repo:**
  - **Current Stable:** `v1.60.21` *(Full Release — Embedded `Snuggies v1.0.0`, Completed-Quest `DEL?` Badges, Tradeable Turn-In Fix, Lv 14+ Cozy Sleeping Bag Quest Tracker)*
  - **Current Beta:** `v1.60.22-beta.2` *(Adds 4-Addon Companion Synergy `/he deps`, Progressive Profession Cascade + Favorites `/he fav`, First-Class Raw Cooking 1–300 Routing, Account-Wide Fishing Pole Tracking `/he poles`, 48-Slot Bank Vault / B1–B8 Precision Mapping `/he bankdebug`, and Per-Hub Isolated AH Profit Scans `/he ahdebug`)*
- **Companion Addon:** **Snuggies** — `https://www.curseforge.com/wow/addons/snuggies` (Project ID `1854001`, zero-conflict single-instance bridge)
- **Compliance Lock:** 100% Free Forever (MIT), zero paywalls/ads/donation popups, zero automated `SendMail()` / `BuyMerchantItem()` / talent-spending, zero runtime HTTP, strictly native slash commands.

---

## 1. CurseForge Short Summary (`<= 225` Characters)

> **Paste directly into the CurseForge Project Summary field** for Project `1834847`.
> **Verified Length:** `205` characters *(strictly under the `225`-character target and CurseForge's `250`-character limit)*.

```text
All-in-one WoW: Forever (1.60.1) suite: TOS-safe Smart Mail & Bag routing, AH profit matrices, Merchant's Favor & 3D vendor alerts, BiS/talent advisor, live dual themes & Snuggies campfire hub — 100% free.
```

---

## 2. Ready-to-Paste CurseForge Full Project Description

> **Paste directly into the CurseForge Project Description** for `https://www.curseforge.com/wow/addons/wowengine`.

```markdown
![WoW Forever 1.60.1](https://img.shields.io/badge/WoW%3A%20Forever-1.60.1%20%7C%20Interface%2016001-0A192F?style=for-the-badge&labelColor=F5A623)
![Blizzard TOS Compliant](https://img.shields.io/badge/Blizzard%20TOS-100%25%20Compliant-10B981?style=for-the-badge&labelColor=0A192F)
![Zero Automation](https://img.shields.io/badge/Gameplay-Manual%20Clicks%20%7C%20Zero%20Scripts-00AEFF?style=for-the-badge&labelColor=0A192F)
![Dual Visual Themes](https://img.shields.io/badge/Themes-IllusoryBias%20%26%20Standard%20WoW-F5A623?style=for-the-badge&labelColor=0A192F)
![CurseForge Downloads](https://img.shields.io/curseforge/dt/1834847?style=for-the-badge&logo=curseforge&color=F5A623&labelColor=0A192F)

# WOWEngine — The All-in-One World of Warcraft: Forever Toolkit

**WOWEngine** is a unified, **100% free**, Blizzard TOS-compliant Horde & Alliance command suite built **exclusively for World of Warcraft: Forever (`1.60.1` / `Interface 16001`)** by **IllusoryBias**.

Managing an alt army in **WoW: Forever** shouldn't mean bouncing between ten spreadsheets, accidentally mailing Soulbound items, missing Forever-exclusive **Merchant's Favor** recipes, or losing track of which alt needs a bag upgrade or fishing pole. **WOWEngine** brings Smart Mail staging, Bag & 48-slot Bank Vault matrices, per-hub Auction House profit trackers, 3D Vendor Recipe alerts, BiS & Talent guidance, live Gold/XP HUD counters, and the built-in **Snuggies** campfire hub into one cohesive, zero-bloat addon.

---

## Why WOWEngine?

- **Purpose-Built for WoW: Forever (`1.60.1` / `Interface 16001`):** Calibrated specifically for Forever's 9 classes, `C_Traits` talent trees, **Merchant's Favor** vendors, **Cozy Sleeping Bag** loop, and **907 synced Forever profession recipes**.
- **Unified Horde & Alliance Support:** One install works across both factions with realm/faction-scoped rosters, shared Merchant's Favor vendor parity, and faction-aware slash aliases (`/he`, `/we`, `/wowengine`, `/hordeship`, `/allianceship`, `/wowship`).
- **100% Manual & Blizzard TOS-Compliant:** Visual guidance and manual staging only — **zero** automated `SendMail()`, **zero** automated vendor purchases, **zero** automated talent spending, and **zero** runtime HTTP calls.
- **100% Free Forever:** No paywalls, no premium tiers, no in-addon ads, and no donation nags.

---

## Flagship Features

### Smart Mail Sorter & Multi-Alt Routing (100% Manual Staging)
- **1-Click Batch Staging (`/hordeship` / `/wowship`):** Bundles up to 12 items per destination alt and stages them cleanly in the Send Mail pane — **you** always click Send manually.
- **Smart Safety Guards:** Automatically blocks self-mail, Soulbound items, and active Quest items while respecting unbound tradeable turn-ins (including Darkmoon Faire turn-ins like *Small Furry Paw*) and configurable equippable disenchantable BoE routing.
- **Deep Customization:** Per-character **Custom Additions** (`/he custom`), **Custom Exclusions** (`/he exclusions`), First Aid `< 80` Linen priority, **Comprehension Scroll** routing (`/he scrolls`), and **BoE Reputation Generator** routing (`/he rep`).
- **New in `v1.60.22-beta.2` (Upcoming `v1.60.22` Stable):**
  - **Progressive Profession Cascade & Favorites (`/he fav`, `/he unfav`, `/he favs`):** Automatically cascades crafting mats once an alt has no yellow/orange recipes left (unless favorited) -> next eligible alt -> designated Bank Alt -> keep on character.
  - **First-Class Raw `Cooking` (1–300) Routing:** Dedicated raw cooking ingredient tiers while strictly excluding cooked consumables and Alchemy oil fish.
  - **Account-Wide Fishing Pole Tracking (`/he poles`):** Tracks equipped and bagged fishing poles across alts and routes tradeable upgrade/extra poles ahead of BoE disenchant checks while protecting your sender's own best pole.
  - **4-Addon Companion Synergy (`/he deps`):** Integrates Mastercraft queued-reagent protection and Auctionator auction-hold protection, with a clean missing-companion banner on the mail bar and a copyable CurseForge link dialog.

### Dual Visual Themes (Live Switch — Zero `/reload`)
Switch the look of every WOWEngine window, matrix, popup, HUD pill, and embedded Snuggies panel on the fly with **`/he theme`** (or **`/wowengine theme`**):
- **IllusoryBias Navy & Gold (`default`):** High-contrast Blizzard Navy (`#0A192F`) panels with crisp Blizzard Gold (`#F5A623`) borders and solid anti-bleed-through backing.
- **Standard WoW In-Game (`wow`):** Authentic Blizzard stone, parchment, and bronze dialog styling that blends seamlessly into the native UI.

### Auction House Profit Matrices & Account Wealth Ledger
- **BoE Recipe Resale Matrix (`/he resale`):** Auctionator-backed profitability estimates, listed counts, and click-to-pin vendor lookup.
- **Reagents & Raw Mats Profit Matrix (`/he matsprofit`):** Per-profession raw material profitability, Bank Valuation, and Top Easy-Farm Roster.
- **Per-Hub Scan Isolation (`v1.60.22-beta.2`):** Strict per-hub live-scan attribution (**Horde**, **Alliance**, **Booty Bay**, **Merchant**) with `<24h` freshness guards, automatic cache invalidation, and `/he ahdebug` diagnostics.
- **Account Wealth Ledger (`/hordebank` / `/he ledger`):** Standalone cross-character gold and valuation window.

### Forever-Only Merchant's Favor, 3D Vendor Alerts & World Map Pins
- **Shared Merchant's Favor Catalog:** Tracks all 14 verified Forever **Merchant's Favor** vendors across Horde (*Durotar Supply and Logistics*, The Barrens) and Alliance (*Azeroth Commerce Authority*, Redridge Mountains) with zero faction drift.
- **RareScanner-Style 3D Vendor Recipe Alert:** Pops a live **3D `PlayerModel`** vendor inspector when you approach NPCs carrying unlearned recipes or books for your character or alts.
- **World Map & Minimap Vendor/Trainer Pins (`/he pins`):** Interactive pins with **Minimap-Range Auto-Analysis**, city-filtered trainer lookups (`/he trainer`), and one-click pin controls.
- **Complete Profession Matrices Hub (`/he matrices`):** Launch **Master Profession Completionism** (`/he mastermatrix`), **Unlearned Vendor Recipes** (`/he recipematrix`), **Trainer & Quest Recipes** (`/he tqmatrix`), **Reputation Recipes** (`/he repmatrix`), **Profession Books & Manuals** (`/he books`), and **World Drop Recipes** (`/he drops`) — backed by **907 verified WoW: Forever recipes**.

### Bag Upgrade Priority Matrix, Sorter & Completed-Quest `DEL?` Badges
- **Bag Upgrade Priority Matrix (`/he bagmatrix` / `/he bagsources`):** See every character's equipped bags and **48-slot Bank Vault / B1–B8** slots at a glance (with `v1.60.22-beta.2` precision slot mapping and `/he bankdebug`) plus verified bag sources.
- **Clean Bag & Bank Sorting:** Run `/hordeship bags` or `/hordeship bank` anytime.
- **Safe-to-Delete Completed Quest `DEL?` Badges (`/he delcheck`):** High-contrast bottom-left crimson **`DEL?`** badges on Bags and Bank + tooltip cues strictly for authoritatively verified, completed, non-repeatable quest items (visual guidance only — you choose whether to delete).

### BiS Gear, Stat Caps, Talent Advisor, Leveling Guides & Point Watchdog
- **Playstyle & Dual-Spec Plan Builder (`/he plan`, `/he plan secondary`):** Configure Primary and Secondary specs alongside your Bank Alt and crafter mail strategy.
- **WoW: Forever Talent Advisor (`/he talent`, `/he talent audit`):** Calibrated for all 9 Forever classes (`Interface 16001` `C_Traits`) with tier/prerequisite validation, gold `NEXT` highlights, 3-panel preview, and copyable live tree audits.
- **Stat Caps & Bracket BiS Helper (`/he stats`, `/he fullbis`):** Live Character Frame Stat Caps dock with Top-3 Easiest BiS plus a Full Bracket BiS pop-out covering **Lv 1–29**, **30–44**, **45–59**, and **Lv 60**.
- **In-Game Spec Guide & Reference Sheet (`/he guide`):** Quick-reference stats, gear priorities, and native macros for your spec — paired with Ms. Herman's 2-page WoW: Forever class/spec guide archive.
- **60-Second Unspent Point Watchdog (`/he nag`):** Friendly 1-minute reminder banner for unspent Talent and Forever Legacy Points featuring 100+ WoW-themed roasts (with snooze & mute controls).
- **Wave Leveling Sync & Lv 14+ Cozy Sleeping Bag Tracker (`/he wave`, `/he dock`, `/he sleep`):** Questie-docked Wave Heading plus live step-by-step navigation for the Lv 14+ **Cozy Sleeping Bag** quest chain (auto-hides once owned).

### Live Performance Tracker & FPS-Style HUD
- **Performance Matrix & Running Graph (`/he perf`, `/he perfgraph`):** Track **Gold/hr** broken down by source (Auction, Loot, Quest, Trade), **XP/hr**, **Quests/hr**, and **Active vs. AFK time** across Hour, Day, Week, Month, MTD, YTD, and All-Time windows.
- **Movable FPS-Style HUD Counters (`/he perf hud`):** Crisp, low-footprint live pills you can drag, lock, and configure.

### Built-In `Snuggies` Campfire Hub (Zero-Conflict Companion Bridge)
- **Embedded `Snuggies v1.0.0` (`/he snuggies` or `/snuggies`):** Includes persistent hardware-safe 1-click **`Ask for Snuggies (/s)`** refresh toasts, smart natural-language campfire Host Auto-Invite, Group + In-Bag `(N/5)` controls, and peer-synced **Horde vs. Alliance Leaderboards** with a 12-bucket Peak Camp Hours graph.
- **Zero-Conflict Standalone Parity:** Prefer running standalone [**Snuggies**](https://www.curseforge.com/wow/addons/snuggies) (`Project ID 1854001`) alongside WOWEngine? Both share a single `_G.SnuggiesLoaded` instance and live dual-theme toggle automatically with **zero conflicts**!

---

## Slash Command Quick Reference

*(Main hub aliases: `/he`, `/we`, `/wowengine`, `/hordeengine`, `/allianceengine` | Mail aliases: `/hordeship`, `/allianceship`, `/wowship` | Ledger aliases: `/hordebank`, `/alliancebank`, `/wowbank`)*

| Command | What It Opens / Does |
| :--- | :--- |
| `/he` or `/he setup` | Open the 6-step Onboarding & Mail Routing Setup Wizard |
| `/he help` | Print the complete in-game command reference |
| `/he theme` `[default\|wow]` | Toggle **IllusoryBias Navy & Gold** vs. **Standard WoW** theme live (no `/reload`) |
| `/hordeship` `[AltName\|next\|boe]` | Stage up to 12 items for an alt (or BoEs only) in Send Mail — manual Send only |
| `/hordeship bags` \| `/hordeship bank` | Sort character bags or bank containers |
| `/he custom` \| `/he exclusions` | Edit Custom Mail Additions or Per-Character Item Exclusions |
| `/he fav <item>` \| `/he unfav` \| `/he favs` | Tag or list favorited materials kept in Progressive Cascade *(v1.60.22-beta.2+)* |
| `/he poles` | Show account-wide Fishing Pole tracker & missing-pole alerts *(v1.60.22-beta.2+)* |
| `/he deps` | Open 4-Addon Companion Status & copyable CurseForge links *(v1.60.22-beta.2+)* |
| `/he matrices` | Open the **Matrices Hub** (Master Prof, Vendor, Trainer/Quest, Rep, Bags, Waves, Wealth) |
| `/he resale` \| `/he matsprofit` | Open **BoE Recipe Resale Matrix** or **Reagents & Raw Mats Profit Matrix** |
| `/hordebank` *(or `/he ledger`)* | Open the standalone **Account Wealth Ledger** window |
| `/he bagmatrix` \| `/he bagsources` | Open **Bag Upgrade Priority Matrix** or verified Bag Sources pop-up |
| `/he delcheck` | Inspect completed-quest items & refresh crimson **`DEL?`** bag/bank badges |
| `/he pins` `[world\|minimap\|on\|off\|status]` | Open World Map & Minimap Vendor/Trainer Pins controller |
| `/he plan` \| `/he plan secondary` | Open Playstyle & Dual-Spec Plan Builder |
| `/he talent` \| `/he talent audit` | Show next recommended talent or run live 9-class tree audit |
| `/he stats` \| `/he fullbis` | Toggle Character Frame **Stat Caps** or **Full Bracket BiS** pop-out |
| `/he guide` | Toggle In-Game Spec Guide & Reference Sheet |
| `/he perf` \| `/he perf hud` \| `/he perfgraph` | Open Performance Matrix, FPS-style HUD Counters, or Running Graph Popup |
| `/he wave` \| `/he dock` \| `/he sleep` | Open Wave Leveling Sync, toggle Questie Dock, or open Lv 14+ Sleeping Bag Tracker |
| `/he nag` `[test\|on\|off]` | Manage the 60-second Unspent Talent & Legacy Point Watchdog banner |
| `/he snuggies` *(or `/snuggies`)* | Open the built-in **Snuggies** Campfire Invite & Horde/Alliance Leaderboard Hub |
| `/he bugreport` | Open copy-pasteable diagnostics for GitHub Issue reporting |

---

## 4 Recommended Companion Addons (Optional Dependencies)

WOWEngine runs cleanly standalone, and unlocks maximum cross-alt automation, AH pricing, and quest-dock synergy when paired with these **4 free CurseForge companions** (check status anytime in-game with `/he deps` in `v1.60.22-beta.2+`):

| Companion Addon | CurseForge Link | What It Unlocks Inside WOWEngine |
| :--- | :--- | :--- |
| **Altoholic (+ DataStore)** | [CurseForge -> Altoholic](https://www.curseforge.com/wow/addons/altoholic) | Offline alt bag/48-slot bank/fishing-pole tracking, played-time priority, account-wide known-recipe checks, wealth ledger, and automatic roster/profession sync. |
| **Mastercraft (Forever 1–300)** | [CurseForge -> Mastercraft](https://www.curseforge.com/wow/addons/mastercraft-forever) | Queued reagent mail protection, crafting profitability/leveling ranking, and cross-alt yellow/orange recipe difficulty checks for Progressive Cascade. |
| **Questie** | [CurseForge -> Questie](https://www.curseforge.com/wow/addons/questie) | Docked Wave Leveling Heading directly on your quest tracker plus authoritative Forever QuestieDB lookups for completed-quest **`DEL?`** badges. |
| **Auctionator** | [CurseForge -> Auctionator](https://www.curseforge.com/wow/addons/auctionator) | Auction-hold mail protection plus live per-hub pricing inside the **BoE Recipe Resale Matrix** (`/he resale`) and **Reagents/Mats Profit Matrix** (`/he matsprofit`). |

> **Looking for just the Cozy Sleeping Bag & Campfire Invite Hub?** Check out our standalone companion addon [**Snuggies**](https://www.curseforge.com/wow/addons/snuggies) (`CurseForge Project 1854001`). Already have both installed? They auto-detect each other via `_G.SnuggiesLoaded` with **zero conflicts** and live shared theme sync!

---

## Install & Quick Start (3 Steps)

1. **Install via CurseForge App (WoW: Forever `1.60.1`):** Search **WOWEngine** (`1834847`), install it, and optionally add the 4 recommended companions (**Altoholic**, **Mastercraft**, **Questie**, **Auctionator**) for full cross-alt and AH matrix synergy.
2. **Run the 6-Step Setup Wizard:** Log into your character and type **`/he setup`** (or click the **WOWEngine** minimap icon) to scan your roster, set your Bank Alt & mail routes, and pick your preferred theme (**IllusoryBias Navy & Gold** or **Standard WoW**).
3. **Explore Your Command Center:** Open **`/he matrices`** for all profession, bag, and AH profit tools, stage your first alt shipment manually at any mailbox with **`/hordeship`**, and type **`/he help`** whenever you want the full command list.

---

## FAQ & Blizzard TOS Safety Promise

- **Is WOWEngine allowed under Blizzard's Terms of Service?**
  **Yes — 100%.** WOWEngine never calls `SendMail()`, never buys vendor items automatically, never spends talent points automatically, never makes external network/HTTP calls from Lua, and relies solely on native slash commands and manual player clicks. Open-world campfire `/say` buttons in the embedded Snuggies module use hardware-gated `SecureActionButtonTemplate` clicks with combat-lockdown protection.
- **Does WOWEngine work on other WoW flavors?**
  No — WOWEngine is **purpose-built exclusively for World of Warcraft: Forever (`1.60.1` / `Interface 16001`)** so all recipe catalogs, Merchant's Favor vendors, talent trees, and quest coordinates stay 100% accurate without flavor bloat.
- **Is there a paywall, premium tier, or in-addon ad?**
  Never. WOWEngine is **100% Free Forever** under the MIT License.
- **Found a bug or missing Forever vendor/recipe?**
  Type **`/he bugreport`** in-game for a clean copy-pasteable diagnostic report and open an issue on GitHub!

---

**Source Code & Issue Tracker:** [github.com/IllusoryBias/WOWEngine](https://github.com/IllusoryBias/WOWEngine) • **Standalone Campfire Companion:** [Snuggies on CurseForge](https://www.curseforge.com/wow/addons/snuggies)
Built with care for the **World of Warcraft: Forever (`1.60.1`)** community by **IllusoryBias**.
```

---

## 3. CurseForge Author UI Checklist & Branding Assets Audit

### A. Project Settings (`https://authors.curseforge.com` -> Project `1834847`)
- **Project URL:** `https://www.curseforge.com/wow/addons/wowengine` (`Project ID: 1834847`)
- **Short Summary:** Paste the `205`-character Summary from **Section 1**.
- **Full Description:** Paste the Markdown block from **Section 2**.
- **Game Version Lock:** `World of Warcraft: Forever — 1.60.1` (`Interface 16001` only).
- **Recommended Categories:**
  - **Primary Category:** `Bags & Inventory` *(or `Miscellaneous` / `Professions` depending on preferred CurseForge browse placement — `Bags & Inventory` + `Professions` + `Auction & Economy` + `Map & Minimap` + `Quests & Leveling` maximizes organic WoW: Forever discovery)*
  - **Additional Categories:** `Professions`, `Auction & Economy`, `Mail`, `Map & Minimap`, `Quests & Leveling`
- **Source / Issues / License Links:**
  - Source: `https://github.com/IllusoryBias/WOWEngine`
  - Issues: `https://github.com/IllusoryBias/WOWEngine/issues`
  - License: `MIT`

### B. Optional Dependency Relations (Add Manually in CurseForge Author UI)
> **Why Author UI instead of `.pkgmeta`?** Per `ERR-041` (`v1.60.22-beta.2`), `.pkgmeta` intentionally omits `optional-dependencies:` so `BigWigsMods/packager` never hits CurseForge Upload API HTTP 400 (`errorCode 1018`) slug rejections. Click-add these **4 Optional Dependencies** (plus the `Snuggies` cross-link) directly in the CurseForge Author UI under **Relations**:

| Relation Type | Addon Name | Verified CurseForge URL |
| :--- | :--- | :--- |
| **Optional Dependency** | **Altoholic** | `https://www.curseforge.com/wow/addons/altoholic` |
| **Optional Dependency** | **Mastercraft (Forever 1–300)** | `https://www.curseforge.com/wow/addons/mastercraft-forever` |
| **Optional Dependency** | **Questie** | `https://www.curseforge.com/wow/addons/questie` |
| **Optional Dependency** | **Auctionator** | `https://www.curseforge.com/wow/addons/auctionator` |
| **Optional Dependency** *(Cross-Link)* | **Snuggies** *(ID `1854001`)* | `https://www.curseforge.com/wow/addons/snuggies` |

### C. Branding Assets & Screenshot Gallery Audit (`C:\Users\gerdt\Github\WOWEngine`)

| Asset Slot | Current Repo Status | Exact Path / Finding | Action Needed |
| :--- | :--- | :--- | :--- |
| **CurseForge Avatar / Icon (1:1)** | **EXISTS (Ready)** | `C:\Users\gerdt\Github\WOWEngine\.github\Media\IB-CFR-ROUND.jpeg` (`1024x1024` RGB JPEG, `178,837` bytes) | Usable as-is for CurseForge Avatar. *(Optional: ask **Jimmy** for a crisp `400x400` PNG export matching `Snuggies`'s icon spec.)* |
| **Alternate Square Logo** | **FORMAT WARNING** | `C:\Users\gerdt\Github\WOWEngine\.github\Media\wowengine-logo.jpeg` (`1024x1024`, `185,776` bytes) | **Heads-up:** File header is **RIFF/WEBP** saved with a `.jpeg` extension! Convert to true `.png`/`.jpg` before uploading anywhere so CurseForge doesn't reject it. |
| **Hero Banner / Gallery #1 (`1376x768`, 16:9)** | **MISSING** | No wide CurseForge Hero Banner exists in `WOWEngine` yet (unlike `Snuggies\branding\snuggies_curseforge_banner.png`, `1376x768`). | **Recommended:** Pull **Jimmy (`jimmy`)** to generate a matching **IllusoryBias Navy & Gold (`#0A192F` / `#F5A623`)** `1376x768` WOWEngine CurseForge Hero Banner (`branding/wowengine_curseforge_banner.png`). |
| **In-Game Gallery Captures (`1920x1080`)** | **EMPTY (`wowengine_shots/`)** | `C:\Users\gerdt\Github\WOWEngine\wowengine_shots\` currently has `0` screenshots. | Queue the 4 paired `SHOT` captures below with **Mr. Mackey (`mr-mackey`)** once capture freeze lifts. |

### D. Recommended CurseForge Gallery Shot Brief (Sync with Mr. Mackey)
| Shot Slot | Target Frame (`1920x1080`, Clean UI) | Gallery Caption | Alt Text |
| :--- | :--- | :--- | :--- |
| **Gallery #1** | **Hero Banner (`1376x768`)** *(Jimmy)* | *WOWEngine — All-in-One WoW: Forever (1.60.1) Toolkit* | `WOWEngine CurseForge hero banner in IllusoryBias Navy and Gold highlighting Smart Mail, Profit Matrices, Merchant's Favor, BiS/Talent Advisor, and Snuggies Bridge for WoW: Forever 1.60.1.` |
| **Gallery #2** | **Dual Theme Comparison** (`/he matrices` + `/he theme`) side-by-side: **IllusoryBias Navy & Gold** vs. **Standard WoW In-Game** | *Live Dual Themes — IllusoryBias Navy & Gold or Standard WoW (Zero /reload)* | `Side-by-side WoW: Forever 1.60.1 screenshots of the WOWEngine Matrices Hub in IllusoryBias Navy and Gold and Standard WoW In-Game themes.` |
| **Gallery #3** | **Smart Mail Action Bar + `/he deps` Companion Dialog + Bag Upgrade Priority Matrix** (`/he bagmatrix`) | *TOS-Safe Manual Mail Staging, 4-Addon Synergy & 48-Slot Bank Vault Matrix* | `WoW: Forever 1.60.1 screenshot showing the WOWEngine manual Mail Action Bar, 4-Addon Companion dialog, and Bag Upgrade Priority Matrix with 48-slot Bank Vault columns.` |
| **Gallery #4** | **3D `PlayerModel` Unlearned Vendor Recipe Alert + World Map Pins** (`/he pins`) | *Forever Merchant's Favor, 3D Vendor Alerts & Interactive Map Pins* | `WoW: Forever 1.60.1 screenshot of the RareScanner-style 3D Vendor Recipe Alert window alongside World Map vendor and trainer pins.` |
| **Gallery #5** | **Performance Tracker Running Graph (`/he perfgraph`) + Movable FPS-Style HUD Pills (`/he perf hud`)** | *Live Gold/hr, XP/hr & Active Time HUD + Pure-Lua Running Graph* | `WoW: Forever 1.60.1 screenshot showing WOWEngine movable Gold/hr and XP/hr HUD counters with the Running Graph Popup.` |

### E. Packaging Note for Kenny / Stan (`.pkgmeta`)
- Before tagging the next release (`v1.60.22`), add `CURSEFORGE_PAGE_COPY.md`, `CHANGELOG.md`, `extract_shots.py`, `wowengine_shots`, `wowengine_shots/*`, `branding`, and `branding/*` to `.pkgmeta` `ignore:` so CurseForge ZIP releases stay lean and code-only (matching `Snuggies/.pkgmeta`).

---

## 4. Ready-to-Post Discord & `r/wowforever` Release Refresh Copy

### A. Discord Full Announcement (`#addon-releases` / `#announcements`)

```markdown
🚀 **WOWENGINE CURSEFORGE PAGE REFRESHED + `v1.60.21` STABLE & `v1.60.22-beta.2` FOR WOW: FOREVER (`1.60.1`)!** ⚙️

We just gave the **[WOWEngine CurseForge Page](https://www.curseforge.com/wow/addons/wowengine)** a complete top-to-bottom refresh so new and returning **WoW: Forever (`1.60.1` / `Interface 16001`)** players can see everything packed into the suite at a glance!

**WOWEngine** by **IllusoryBias** is **100% free**, unified for Horde & Alliance, and **100% Blizzard TOS-compliant** (visual guidance & manual clicks only — zero automated `SendMail()`, zero runtime HTTP).

### ✨ What's Live in Stable (`v1.60.21`)
- 🎨 **Live Dual Themes (`/he theme`):** Swap instantly between **IllusoryBias Navy & Gold** (`#0A192F` / `#F5A623`) and **Standard WoW In-Game** styling with zero `/reload`.
- 🏕️ **Built-In `Snuggies v1.0.0` Bridge (`/he snuggies`):** Persistent 1-click **`Ask for Snuggies (/s)`** refresh toasts, smart natural-language campfire Host Auto-Invite, and peer-synced **Horde vs. Alliance Leaderboards** — zero-conflict if you also run standalone **[Snuggies](https://www.curseforge.com/wow/addons/snuggies)**!
- 🗑️ **Completed-Quest `DEL?` Badges (`/he delcheck`):** High-contrast crimson **`DEL?`** markers on Bags & Bank for verified completed non-repeatable quest items, plus unbound Darkmoon Faire turn-in protection.
- 🛏️ **Lv 14+ Cozy Sleeping Bag Quest Tracker (`/he sleep`):** Live quest-log sync, verified Forever coordinates, and auto-hide once owned.
- 🗺️ **Merchant's Favor, 3D Vendor Alerts & Matrices Hub (`/he matrices`, `/he pins`):** 907 synced Forever recipes, shared Horde/Alliance Merchant's Favor catalog, 3D vendor model popups, AH Profit Matrices, Stat Caps/Bracket BiS (`/he stats`, `/he fullbis`), 9-class Talent Advisor (`/he talent`), and FPS-style Gold/XP HUD (`/he perf hud`).

### 🧪 Opt-In Beta Highlights (`v1.60.22-beta.2`)
- 🔗 **4-Addon Companion Synergy (`/he deps`):** Mastercraft queued-reagent & Auctionator auction-hold protection + clean missing-companion banner with copyable CurseForge links (`Altoholic`, `Mastercraft`, `Questie`, `Auctionator`).
- 📦 **Progressive Profession Cascade + Favorites (`/he fav`, `/he unfav`, `/he favs`):** Auto-cascades mats once an alt finishes yellow/orange recipes -> next alt -> Bank Alt.
- 🍳 **First-Class Raw `Cooking` (1–300) Routing** & 🎣 **Account-Wide Fishing Pole Tracking (`/he poles`)**.
- 🏦 **48-Slot Bank Vault / B1–B8 Precision Bag Matrix (`/he bankdebug`)** & **Per-Hub Isolated AH Profit Scans (`/he ahdebug`)**.

👉 **Download / Update on CurseForge:** https://www.curseforge.com/wow/addons/wowengine
🏕️ **Standalone Campfire Companion (`Snuggies`):** https://www.curseforge.com/wow/addons/snuggies
💬 *Found a bug or have a Forever vendor/recipe tip? Run `/he bugreport` in-game or drop feedback below!*
```

### B. Compact Discord Drop (General / Addon Showcase Channels)

```markdown
⚙️ **WOWEngine (`v1.60.21` Stable + `v1.60.22-beta.2`) — Refreshed CurseForge Page for WoW: Forever (`1.60.1`)!**
100% free, Blizzard TOS-compliant Horde & Alliance toolkit by **IllusoryBias**:
• Manual-only **Smart Mail Sorter** + **Bag Upgrade Priority Matrix** (48-slot Bank Vault) + completed-quest **`DEL?`** badges
• **Merchant's Favor** catalog, **3D Vendor Recipe Alerts**, **World Map Pins**, **AH Profit Matrices** & **907 synced Forever recipes**
• **9-Class Talent Advisor**, **Bracket BiS / Stat Caps**, **FPS-style Gold/XP HUD**, and **live Dual Themes** (`/he theme`)
• Built-in **`Snuggies v1.0.0`** campfire hub (zero-conflict with standalone **Snuggies**)
• Beta `v1.60.22-beta.2` adds 4-addon `/he deps` synergy, Progressive Profession Cascade (`/he fav`), raw Cooking 1–300 routing & `/he poles` Fishing Pole tracking!

Check out the refreshed page 👉 https://www.curseforge.com/wow/addons/wowengine
```

### C. `r/wowforever` Community Showcase Post

> **Posting Notes:** Attach **2–4 screenshots** (Dual Theme comparison, Smart Mail + `/he deps`, 3D Vendor Alert + Map Pins, Performance Graph) once captured, and select the appropriate `r/wowforever` flair (e.g., `Addon` / `Resource`). Verify subreddit self-promotion guidelines before posting.

#### Title Options (Pick 1)
1. **Recommended:** `I refreshed the WOWEngine CurseForge page for WoW: Forever (1.60.1) — 100% free, TOS-safe Smart Mail, Merchant's Favor & 3D Vendor Alerts, AH Profit Matrices, BiS/Talents, and Snuggies Bridge`
2. **Alt-Army Angle:** `Running an alt army in WoW: Forever (1.60.1)? WOWEngine v1.60.21 (+ v1.60.22-beta.2) handles manual mail staging, 48-slot Bank Vault bag matrices, Fishing Poles, and Merchant's Favor tracking`

#### Post Body (Copy-Paste Markdown)

```markdown
If you've been juggling an alt army in **World of Warcraft: Forever (`1.60.1` / `Interface 16001`)**, you probably know the exact pain points that pile up fast:

- Trying to remember which alt still needs cloth/herbs/raw cooking mats—or accidentally mailing a Soulbound item or forgetting a Bank Vault bag upgrade.
- Walking right past a Forever **Merchant's Favor** vendor or limited-recipe NPC without realizing one of your alts still needs that recipe.
- Guessing whether a BoE recipe or raw material stack is actually worth flipping on your faction's AH vs. Booty Bay.
- Keeping track of completed quest items clogging your bags, unspent Talent/Legacy points, and Cozy Sleeping Bag stacks.

I just refreshed the CurseForge listing for **[WOWEngine](https://www.curseforge.com/wow/addons/wowengine)** (`v1.60.21` Stable, with `v1.60.22-beta.2` available for beta testers) so everything in the suite is documented cleanly in one place.

**CurseForge:** https://www.curseforge.com/wow/addons/wowengine  
**GitHub (MIT / Open Source):** https://github.com/IllusoryBias/WOWEngine

---

### What's Inside (`v1.60.21` Stable)

* **Manual-Only Smart Mail Staging (`/hordeship`):** Bundles up to 12 items per alt, blocks self-mail/Soulbound/active Quest items, protects unbound Darkmoon Faire turn-ins (*Small Furry Paw*, etc.), and supports Custom Additions (`/he custom`), Per-Character Exclusions (`/he exclusions`), Comprehension Scrolls (`/he scrolls`), and BoE Rep items (`/he rep`). **Zero automated `SendMail()`**—you always click Send.
* **Forever Merchant's Favor, 3D Vendor Alerts & Map Pins (`/he pins`, `/he matrices`):** Tracks all 14 Horde & Alliance Merchant's Favor NPCs, pops a RareScanner-style **3D vendor portrait alert** near unlearned recipes, and ships **907 synced Forever recipes** across Master Completionism, Vendor, Trainer/Quest, Reputation, Books, and World Drop matrices.
* **Auction House Profit Matrices & Wealth Ledger (`/he resale`, `/he matsprofit`, `/hordebank`):** Auctionator-backed BoE Recipe Resale estimates, Reagents/Mats Profit & Bank Valuation, and cross-character gold tracking.
* **Bag Upgrade Priority Matrix & Safe-Delete `DEL?` Badges (`/he bagmatrix`, `/he delcheck`):** Shows equipped bags + 48-slot Bank Vault across alts and flags authoritatively verified, completed non-repeatable quest items with a crimson **`DEL?`** badge (manual delete only).
* **Talents, Bracket BiS, Stat Caps, Performance HUD & Dual Themes:** 9-class Forever Talent Advisor (`/he talent`), Character Frame Stat Caps & Lv 1–29 / 30–44 / 45–59 / 60 BiS (`/he stats`, `/he fullbis`), 60-second Unspent Talent & Legacy Point Watchdog (`/he nag`), Lv 14+ Cozy Sleeping Bag Quest Tracker (`/he sleep`), live FPS-style Gold/XP HUD (`/he perf hud`), and instant **IllusoryBias Navy & Gold** vs. **Standard WoW** theme switching (`/he theme`).
* **Built-In `Snuggies v1.0.0` Bridge (`/he snuggies`):** Includes the full Cozy Sleeping Bag refresh toast, smart campfire Host Auto-Invite, and Horde vs. Alliance Leaderboard—and runs zero-conflict if you already installed standalone [**Snuggies**](https://www.curseforge.com/wow/addons/snuggies).

### Testing `v1.60.22-beta.2`? Here's What's New
* **4-Addon Companion Synergy (`/he deps`):** Mastercraft queued-reagent & Auctionator auction-hold mail protection + copyable CurseForge links for **Altoholic**, **Mastercraft**, **Questie**, and **Auctionator**.
* **Progressive Profession Material Cascade (`/he fav` / `/he unfav` / `/he favs`):** Cascades mats automatically once an alt has no yellow/orange recipes left -> next alt -> Bank Alt.
* **Raw `Cooking` (1–300) Routing** & **Account-Wide Fishing Pole Tracking (`/he poles`)** (routes tradeable upgrade/extra poles ahead of BoE disenchant checks while protecting your own best pole).
* **48-Slot Bank Vault / B1–B8 Precision Slot Mapping (`/he bankdebug`)** & **Per-Hub Isolated AH Profit Scans (`/he ahdebug`)**.

---

### 100% Free & Blizzard TOS-Compliant
* Free forever (MIT)—no paywalls, no ads, no donation popups.
* Visual guidance & manual staging only—zero automated mailing, vendor buying, or talent spending.
* Zero external network/HTTP calls from Lua and strictly native slash commands.

Type **`/he setup`** to walk through the 6-step wizard, or **`/he bugreport`** if you spot a missing Forever vendor or edge case. Feedback and feature ideas are always welcome!
```
