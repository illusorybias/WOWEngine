# WOWEngine for World of Warcraft: Forever (IllusoryBias)

Unified Horde & Alliance World of Warcraft addon built **exclusively for World of Warcraft: Forever (`wowf` / Interface 16001)**, 100% Blizzard TOS-compliant (visual guidance and manual clicks only; zero automated `SendMail()`, `BuyMerchantItem()`, or talent-spending calls).

## Key Features
- **Playstyle & Dual-Spec Plan Builder (`/he plan`, `/he plan secondary`)**: Configure Primary Spec, Secondary Spec (with auto-prompt on Dual Spec unlock), and Bank Alt / direct crafter mail strategy.
- **WoW Forever Talent Advisor & Full 3-Panel Tree Preview (`/he talent`, `/he talent audit`)**: Calibrated for all 9 WoW Forever classes (Interface 16001 `C_Traits`), with live tier/prerequisite validation, gold `NEXT` highlight, movable Blizzard-art 3-panel pop-out preview, and copyable live tree audit.
- **Blizzard TOS-Compliant Mail & Bag Routing (`/hordeship`, `/hordeship boe`, `/he setup`)**: Bundles reagents by alt, supports First Aid `< 80` Linen priority, grey-recipe Mastercraft profit override popups, configurable equippable BoE routing (`Include Equippable Disenchantable BoEs in Mailer`), smart bag upgrade routing, and strict self-mail / Soulbound / Quest exclusions.
- **Wave Leveling Sync, Trainer Coordinates & Vendor Recipe Alerts (`/he wave`, `/he trainer`)**: Questie-docked Wave Heading, WoW Forever trainer skill ranges & city-filtered map pins, and RareScanner-style unlearned vendor recipe alerts.
- **Unspent Point Watchdog & Stat Caps (`/he nag`, `/he stats`)**: 2-minute unspent Talent/Skill & Legacy Point Raid-Warning banner with 100 WoW-themed roasts, plus live Character Frame Stat Caps dock.
- **In-Game Bug Reporter (`/he bug`, `/he bugreport`)**: Copy-pasteable diagnostics paired with the automated GitHub Actions Error-Triage Agent.

## Companion Addons (Recommended)
- **Altoholic (+ DataStore)** — Offline alt bag upgrade routing, played-time priority, gold ledger, and profession sync.
- **Mastercraft** — Crafting profitability / leveling guidance and queued reagent mail protection.
- **Questie** — Docked Wave Heading integration.
- **Auctionator** — Auction hold protection and live AH profitability checks.

## Repository & GitHub Actions
- `WOWEngine.toc` — Single WoW Forever manifest (`## Interface: 16001`).
- `.github/workflows/version-check.yml` — Runs 3x daily monitoring `wowf` (WoW Forever) and opens an Issue if a new Interface version is released.
- `.github/workflows/release.yml` & `.pkgmeta` — Packages strictly for `WOWEngine.toc` (`16001`) with `enable-toc-creation: no` via BigWigs Packager on `v*` tags.
- `.github/workflows/lua-ci.yml` — Automated Lua syntax (`luac5.1 -p`) and Blizzard TOS validator on push/PR.
- `.github/workflows/wowengine-error-triage.yml` — Automated Issue triage agent (`agent/triage_agent.py` & `agent/lua_validator.py`).
