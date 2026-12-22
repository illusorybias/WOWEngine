# Changelog

## 1.71.1 (2026-12-22 — Full Release: Specialty Guard Speed Bonuses Filter & Category Bar, Spreadsheets Hub / C++ Widget Colon Fix + Mirrored Snuggies v1.1.0.03 — FU-121, ERR-107, ERR-108)

- **NEW: Speed Bonuses Auto-Protection Filter & Category Filter Bar in Specialty Gear Guard (`FU-121` — `SpecialtyGearGuard.lua`, `SettingsPanel.lua`, `Core.lua`, `UI.lua`):**
  - **Independent `Speed Bonuses` Auto-Protection Toggle (`WOWEngineDB.specialtyProtectSpeedBonuses`, default `true`):** Exposed `[x] Speed Bonuses` directly in the `/he specialty` (`/he guard`) window toolbar, `[x] Include Movement, Swim & Mount Speed Bonus Gear` right below the Specialty Gear Guard master toggle in `Options -> AddOns -> WOWEngine -> Mail, Bag & Bank Logistics`, and `/he specialty speed [on|off]`. Turning Speed Bonuses OFF disables auto-tagging and sell/DE/auto-mail blocking on pure speed-bonus items (`source == "auto_speed"`) while keeping Profession-Skill gear (`Herb+2`, `Fish+5`, Fishing Poles, Enchanting Rods, Gathering Tools) and manual custom user tags 100% protected.
  - **Comprehensive WoW: Forever `1.60.1` Movement, Mount & Swim Speed Gear Detection (`category = "speed"`):** Automatically detects `Minor Speed` (`enchantID 911` -> `Speed+`), `Nifty Stopwatch` (`2820`), `Skull of Impending Doom` (`4984`), `Goblin Rocket Boots` (`7189`), `Gnomish Rocket Boots` (`10724`), `Swift Boots` (`7391`), `Runeblade of Baron Rivendare` (`13505`), `Mithril Spurs` (`enchantID 464` -> `Ride+`), `Riding Skill` (`enchantID 930` -> `Ride+`), `Carrot on a Stick` (`11122` -> `Ride+`), `Azure Silk Belt` (`7052` -> `Swim+`), `Hydrocane` (`9452` -> `Swim+`), and live equippable tooltip speed/mount/swim bonuses (including Horde `Defiler's` & Alliance `Highlander's` Arathi Basin boots and custom Forever boot speed enchants) — strictly gated to equippable `INVTYPE_*` gear (`0` false positives on `Swiftness Potion`, `Sweetpaw Jam`, lures, or weapon attack/casting speed).
  - **Live Category Filter Bar in `/he specialty`:** Added **`[All (N)]` | `[Professions (P)]` | `[Speed (S)]` | `[Custom (C)]`** filter pills inside `WOWEngineSpecialtyGuardFrame` / `WOWEngineSpecialtyManagerFrame` with `0` 2D overlaps across both `IllusoryBias` and `Standard WoW` themes.
- **Fixed `ERR-108` — `Spreadsheets & Graphic Matrices` Half-Built Window Crash & 12-Site C++ Widget Dot-vs-Colon Sweep (`UI.lua`, `GuildBankSorter.lua`, `SpecialtyGearGuard.lua`, `ProfessionMatrices.lua`, `agent/lua_validator.py`):**
  - **Root Cause & Fix:** `drillHdr.SetWordWrap(false)` inside `NS:OpenMatricesHub` (`UI.lua`) used `.` instead of `:`, throwing a C++ `bad self` error mid-construction before `f:RefreshCards()` and `NS.Theme:RegisterFrame` were attached — leaving `WOWEngineMatricesHubFrame` stuck as a half-built blank frame. Fixed all `12` dot-instead-of-colon C++ widget calls found across a full 7-repo audit (`UI.lua` `drillHdr:SetWordWrap`, `cTitle:SetMaxLines`, `cDesc:SetMaxLines`; `GuildBankSorter.lua` `titleFS`/`rightSub` `SetWordWrap`/`SetMaxLines`; `SpecialtyGearGuard.lua` `statusFS:SetWordWrap`; `ProfessionMatrices.lua` `4` `bar.fill:SetColorTexture` tiers) and added defensive `_fullyBuilt` + `NS:RecordError` construction hygiene in `NS:OpenMatricesHub`.
  - **Permanent CI Guardrail (`agent/lua_validator.py`):** Added `CPP_WIDGET_COLON_METHODS` (`90+` WoW C++ widget methods) and `DOT_WIDGET_METHOD_RE` so any future `.SetWordWrap(` / `.SetColorTexture(` / etc. dot call fails CI immediately with `P0 DOT-VS-COLON WIDGET CALL (ERR-108)`.
- **Fixed `ERR-107` — Mirrored `Snuggies v1.1.0.03` (`d5f3dac`) Byte-Identically (`Modules/WOWEngine_Snuggies/Snuggies.lua` — `30/30` 7-Repo SHA-256 Parity = `MATCH=True`):**
  - Eliminated `SetToplevel(true)` window-raise swallowing `/s` clicks on all 4 `UIParent` secure buttons (keeping overlays strictly in `"HIGH"` strata at `max(winLevel, slotLevel) + 30` with synchronous mouse-down/up re-elevation), synced `ActionButtonUseKeyDown` (`0` vs `1`) firing edge with eagerly pre-armed `macrotext` (`0` double-rotations), enforced `<= 255`-byte macro truncation & newline sanitization (`SanitizeChatLine`), stopped Capital City / Inn `IsResting()` from killing `/s` Ask & Refresh toasts (plus added `/snuggies say` / `/snug s` and mid-combat close cleanup), and fixed incoming `/s` (`CHAT_MSG_SAY`) polite auto-invite classification + `_manualHostOverride`.

## 1.71.0 (2026-12-21 — Full Milestone Release: Guild Bank Multi-Tab Profession Auto-Sorter, Searchable & Sortable Icon Picker & Specialty Profession-Buff Gear Sell/Disenchant Guard — FU-118, FU-119, FU-120)

- **NEW: Guild Bank Multi-Tab Profession Auto-Sorter (`FU-118` — `GuildBankSorter.lua`, `UI.lua`, `SettingsPanel.lua`):**
  - **Triple `Interface 16001` Guild Bank Detection & Docked Toolbar (`/he gbank`, `/he guildbank`, `/hordeship gbank`):** Hooks `PLAYER_INTERACTION_MANAGER_FRAME_SHOW`/`HIDE` (`GuildBanker` type `10`), `GUILDBANKFRAME_OPENED`/`CLOSED`, and `Blizzard_GuildBankUI` `GuildBankFrame` `OnShow`/`OnHide`. Attaches a crisp, non-overlapping dual-theme toolbar above `GuildBankFrame` (**`Tab Rules`**, **`Sort Tab`**, **`Sort All Tabs`**, **`Preview` / `Stop`**) plus a full `624 × 504` **`WOWEngineGuildBankConfigFrame`** (`UISpecialFrames`, `0` `Secure*` descendants).
  - **Per-Guild Multi-Tab Profession Rules & 1-Click `Auto-Detect Tab Names`:** Assign one or more authentic WoW: Forever `1.60.1` professions (`Mining`, `Blacksmithing`, `Engineering`, `Herbalism`, `Alchemy`, `Skinning`, `Leatherworking`, `Tailoring`, `Enchanting`, `Cooking`, `First Aid`, `Fishing`) and storage categories (`Recipes & Plans`, `Gems & Stones`, `Consumables`, `BoE Gear & Weapons`, `Bags & Containers`, `Quest / Rep Turn-Ins`, `General / Overflow`, or `Locked / Ignore Tab`) to each of Tabs `1–8`, with automatic multi-tab spillover and `Auto-Detect Tab Names`.
  - **Smart Forever `1.60.1` Gathering-vs-Crafting Splits:** Separate `Mining` and `Blacksmithing` tabs automatically route raw Ores, Stones & Smelted Bars (`Copper`..`Arcanite`, `Enchanted Thorium`, `Legionite Bar` `251290`, with configurable `Bars -> Mining [Default] / Blacksmithing` toggle) to `Mining` while fluxes, grinding/sharpening/weightstones, and BS `Plans:` route to `Blacksmithing` (falling back cleanly to `Blacksmithing` when no `Mining` tab exists). Separate `Herbalism` and `Alchemy` tabs route raw herbs (including Forever Hyjal herbs) to `Herbalism` while Potions, Elixirs, Flasks, Vials, Oils & Alchemy Oil Fish (`Oily Blackmouth`, `Firefin Snapper`, `Stonescale Eel`) stay in `Alchemy` (falling back to `Alchemy` when no `Herbalism` tab exists). Enforces Forever `1.60.1` `First Aid` routing for Healing Potions, Poultices, Tourniquets, Bandages & Manuals, `Engineering` `Parts`/`Explosives`/`Devices` (`subClassID 1/2/3`), `Enchanting` Wizard/Mana Oils & `Malleable Essence of Nature` (`274030`), `Skinning` vs `Leatherworking` cured hides/salts/kits, `Cooking` Smoothies/Teas/Feasts, and `PM.CAMP_RECIPES` Blueprints & Camp Kits.
  - **Server-Safe Throttled 4-Phase Execution Engine & Dry-Run Preview:** Enforces `GetGuildBankTabInfo` permissions (`isViewable`, `canDeposit`, `remainingWithdrawals == 0` cross-tab block vs `-1` unlimited), sequentially warms all active tabs (`QueryGuildBankTab`), consolidates partial stacks (`SplitGuildBankItem` / `PickupGuildBankItem`), routes items across tabs with a strictly monotonic anti-cycle invariant (`0` ping-pong), sorts all 98 slots deterministically with empty slots at the end, waits cleanly on `locked == true`, and halts immediately on `Stop`, bank close, or `InCombatLockdown()`.
- **NEW: Searchable & Sortable Icon Picker for Macros, Guild Bank Tabs, Personal/Warband Bank Tabs & Equipment Sets (`FU-119` — `IconPickerSearch.lua`, `IconSearchData.lua`, `agent/build_icon_search_data.py`):**
  - **8,063-Icon `fileDataID` Dictionary + Live Client Spell/Item Enrichment (`0.00 ms` Login Cost):** Lazily unpacks `8,063` verified `interface/icons/*.blp` `fileDataID` slugs on first popup open and enriches them with live player professions, `WOWEngine`'s Forever `1.60.1` recipe/item catalogs, and scanned Bag/GuildBank items so natural searches (`"blacksmith"`, `"alchemy"`, `"mining"`, `"enchanting"`, `"first aid"`, `"potion"`, `"herb"`, `"bag"`, `"sword"`, multi-word `"fire sword"`, or numeric ID `"136241"`) match instantly.
  - **Zero-Taint Dual-Theme Companion Docked Onto All Blizzard Icon Pickers (`/he icons`):** Automatically attaches beside `MacroPopupFrame`, `GuildBankPopupFrame`, `BankPanel.TabSettingsMenu` / `AccountBankPanel.TabSettingsMenu`, `GearManagerPopupFrame`, and any `IconSelectorPopupFrameTemplateMixin` popup. Features live search + `Clear`, **5 Sort Modes** (`Default`, `Name A-Z`, `Name Z-A`, `Prof & Category`, `Icon ID`), **6 Category Pills** (`All`, `Profs`, `Mats`, `Bags`, `Gear`, `Spells`), a fast `8 × 7` virtualized grid with rich hover tooltips, and native `SelectedIconButton` + `IconSelector` selection sync.
- **NEW: Specialty Profession-Buff Gear Tagger & Vendor Sell / Disenchant Prompt Guard (`FU-120` — `SpecialtyGearGuard.lua`, `MailRouter.lua`, `SettingsPanel.lua`, `UI.lua`):**
  - **Item-Instance Signature Auto-Detection (`item:itemID:enchantID:suffixID`):** Automatically tags gear carrying profession enchants or bonuses (`+2/+5 Herbalism` `844`/`906` -> `Herb+2`/`Herb+5`, `+2/+5 Fishing` `846`/`2603` -> `Fish+2`/`Fish+5`, `+2/+5 Mining` `843`/`909` -> `Mine+2`/`Mine+5`, `+5 Skinning` `865` -> `Skin+5`, `Riding` / `Mithril Spurs` `930`/`464` -> `Ride+`, tooltip profession bonuses, Fishing Poles, Enchanting Rods, Gathering Tools & iconic profession gear) without falsely flagging plain unenchanted copies of the same `itemID` or non-equippable consumables/lures.
  - **Custom User Specialty Tags (`Ctrl + Alt + Click` & `/he specialty` / `/he guard`):** Tag any item with preset pills (`Herb+2`, `Herb+5`, `Fish+2`, `Fish+5`, `Mine+5`, `Skin+5`, `Ride+`, `FR Set`, `Speed`) or any custom label, or click `Unprotect Item` to ignore auto-detection on a specific item. Renders a passive `EnableMouse(false)` top-right badge on bag slots plus a `GameTooltip` status line.
  - **Combat-Safe Vendor Sell, Disenchant (`13262`) & Auto-Mail Protection:** Out-of-combat `UIParent` confirmation overlays prompt before allowing Vendor Sell (`MerchantFrame` open) or Disenchant (`spellID 13262` spell-targeting active) — immediately hiding on `PLAYER_REGEN_DISABLED` (`0` secure container taint, `0` combat overlays). Includes a 3rd-party bag addon `MERCHANT_UPDATE` **Buyback Rescue** popup and automatic `MailRouter` (`StageNextBatch` & `StageBoEsOnly`) hold protection.

## 1.70.1.01 (2026-12-21 — P0 Hotfix: Fix `ADDON_ACTION_FORBIDDEN` on Dungeon Entry & `Interface 16001`-Safe Dead-Boss Corpse Detection — ERR-106)

- **Fixed `ERR-106` — Removed Forbidden `Interface 16001` Combat-Log Event Registration on Dungeon Entry (`DungeonBisTracker.lua`, `agent/lua_validator.py`):**
  - **Root Cause & Fix:** Zoning into **Blackrock Depths (BRD)** (or any tracked dungeon/raid) activated `DBT:SetInstanceEventsActive(true)`, which called `Frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")`. In WoW `12.0` (`Interface 16001` / WoW: Forever `1.60.1`), `COMBAT_LOG_EVENT_UNFILTERED` and `CombatLogGetCurrentEventInfo` are `BlizzardOnly` APIs that immediately dispatch C++ `ADDON_ACTION_FORBIDDEN` (`"WOWEngine has been blocked from an action only available to the Blizzard UI"`) even when wrapped in `pcall`. Completely removed `COMBAT_LOG_EVENT_UNFILTERED` and `CombatLogGetCurrentEventInfo` from `DungeonBisTracker.lua`.
  - **100% `Interface 16001`-Safe Dead-Boss Corpse Fallback (`DBT:InspectDeadBossUnits`):** Preserved official `"BOSS_KILL"` and `"ENCOUNTER_END"` encounter kill signals and added a zero-taint, out-of-combat dead-corpse inspector (`"target"`, `"mouseover"`, `"softinteract"`, strictly `pcall` + `IsSecret`-guarded via `SafeUnitBool`/`SafeUnitStr`) driven only by public `Interface 16001` events (`LOOT_OPENED`, `LOOT_CLOSED`, `PLAYER_REGEN_ENABLED`, `PLAYER_TARGET_CHANGED`, `UPDATE_MOUSEOVER_UNIT`) so Classic mini-bosses, BRD Ring of Law 6-boss arena spawns, and Scholomance mini-bosses still check off cleanly.
  - **Anti-Double-Count & Instance-Reset Hygiene:** Added dual anti-double-count guards (`self._seenCorpseGUIDs[guid]` + `run.clearedBosses[bossKey] == true` skip on corpse target/mouseover/re-loot) so re-targeting or re-looting an already-slain corpse never double-increments `attempts`, while `ResetInstances()` / `"has been reset"` clears `_seenCorpseGUIDs` and `_lastBossKillAt` so fresh runs increment `attempts` accurately.
  - **Permanent CI Guardrail (`agent/lua_validator.py`):** Added `FORBIDDEN_INTERFACE_16001_PATTERNS` so any `.lua` file referencing `COMBAT_LOG_EVENT_UNFILTERED`, `COMBAT_LOG_EVENT`, `CombatLogGetCurrentEventInfo`, or `C_CombatLog` fails CI validation with a P0 `INTERFACE 16001 FORBIDDEN API` error.

## 1.70.1 (2026-12-21 — Full Release: Compact Spreadsheets & Graphic Matrices Dive-Down, Non-Matrix Purge & Shared Single-Window View Switcher — FU-117)

- **NEW / Redesigned: Compact `Spreadsheets & Graphic Matrices` Window, Non-Matrix Purge & Shared Single-Window View Switcher (`FU-117` — `UI.lua`, `Core.lua`, `ProfessionMatrices.lua`, `VendorRecipeAlert.lua`, `BagRouter.lua`, `BankSorter.lua`, `PerformanceTracker.lua`, `DungeonBisTracker.lua`, `WaveTracker.lua`, `SettingsPanel.lua`, `StatCapsUI.lua`):**
  - **Purged All Non-Matrices From `Spreadsheets & Graphic Matrices` (`WOWEngineMatricesHubFrame`):** Removed standalone companion launchers (`Snuggies`, `ForeverPort`, `ForeverBarker`, `ForeverSense`, and `ForeverCrest`) from the Spreadsheets & Graphic Matrices window and added an automatic `_G.IllusoryBiasHub` backward-compatibility filter (`IsNonMatrixStandaloneCard`) so external/embedded companion registrations (`unless isSpreadsheetMatrix == true`) never pollute the window while preserving `29/29` 7-repo SHA-256 parity untouched and keeping all 5 modules 100% accessible in the Minimap Right-Click Quick Menu (`WOWEngineMinimapMenu`) and `SettingsPanel.lua`.
  - **Top-Level Category Dive-Down Inside One Compact Fixed `652 × 440` Window (`/he matrices`, `/he spreadsheets`):** Replaced the tall 20-row card tower with a compact fixed `652 × 440` window organized into **3 Top-Level Categories** across the **15 true Spreadsheets & Graphic Matrices** — **`Professions & Recipes (7)`**, **`Economy, Gold & Bags (4)`**, and **`Progression, BiS & Graphs (4)`** (remembered in `WOWEngineDB.matricesHubCategory`). Includes a 3-column Minimap-style **`All Overview`** fast directory (click any Category Dive Header to drill down in place or click any matrix button to launch in 1 click) and **`Category Drill-Down`** cards with `< All Categories` breadcrumb, zero scrolling, zero resizing, zero overlaps, and zero `"..."` button truncation. Updated Master Matrix description (`All 6 Sources` including Camp) and dynamic live `#PM.CAMP_RECIPES` count.
  - **Shared Screen Position & Unified `Spreadsheets v` In-Window Switcher Across All 15 Matrices:** Added `WOWEngineDB.sharedMatrixAnchor` (`NS:SyncSharedMatrixPosition` / `NS:ApplySharedMatrixPosition`) and attached **`Spreadsheets v`** (`NS:AttachMatrixSwitcherButton` + 2-level `WOWEngineMatrixSwitcherMenu` popover) across all 15 matrices (`Master`, `Vendor`, `Trainer & Quest`, `Reputation`, `Books`, `World Drops`, `Camp`, `BoE Resale`, `Mats Profit`, `Wealth Ledger`, `Bag Priority`, `Dungeon BiS`, `Wave Planner 2.0`, `Wave Gantt`, and `Performance Matrix`) plus full mutual exclusion (`NS:CloseOtherMatrices` / `NS.CloseOtherWOWEnginePanels`) so dragging any matrix persists one shared screen spot and swapping views reuses that exact window position in 1 click.

## 1.70.0.03 (2026-12-21 — P0 Hotfix: Profession Ownership Gate, Quest-vs-Learned Fix, Unlearned Bag Scroll Separation & Master Matrix 6-Source Math — ERR-105)

- **Fixed `ERR-105` — Authoritative Profession Ownership Gate, Stale Dropped-Profession Cache Guard, Quest-vs-Learned Separation & Master Matrix 6-Source Accuracy (`ProfessionMatrices.lua`, `VendorRecipeAlert.lua`, `Compat.lua`, `RosterScanner.lua`, `MailRouter.lua`, `MapPins.lua`):**
  - **Authoritative Profession Ownership Gate (`VRA:CharHasProfession` / `PM:CharHasProfession`):** Enforced a hard invariant across `VRA:GetCharRecipeStatus`, `PM:GetRecipeStatusForChar`, `IsConfirmedKnownOnActiveChar`, `MailRouter`, and all 7 recipe matrices (`Master`, `Trainer & Quest`, `Book`, `Reputation`, `World Drop`, `Vendor`, and `Camp`) so any character who does **not** currently have a profession trained (`rank <= 0`) can **NEVER** return `"known"` — even when `WOWEngineDB.learnedRecipesByChar`, `WOWEngineDB.recipeScanMeta`, `MastercraftDB`, or `DataStore_Crafts` retains stale recipes from a previously dropped profession. Hardened `Compat.lua` (`GetAltoholicCharacters`) and `RosterScanner.lua` (`ScanCurrentPlayer` / `ScanAltoholic`) so historical `DataStore_Crafts` entries never resurrect dropped primary professions.
  - **Removed Blanket `IsQuestCompleted -> "known"` Shortcut & Audited All Quest/Book Entries (`PM.QUEST_RECIPES` & `NS.PROFESSION_BOOK_RECIPES`):** Completing a random holiday gift quest (Feast of Winter Veil `6984`/`7045` `Smokywood Pastures Special Gift` `17726`, Lunar Festival `8876`/`8878`/`8879`/`8880`/`8881`) or scroll-reward quest (`rec.itemID ~= nil`) no longer falsely marks recipes as `[Learned]` before the scroll is actually learned (`[Gift Quest Done]` / `[Quest Done - Unlearned]` diagnostic shown for trained crafters instead). Verified all Forever `1.60.1` Horde & Alliance specialization `spellID`s (`9787`, `9788`, `20219`, `20222`, `10656`, `10658`, `10660`) & `questID` pairs (`5284`/`5302`, `5283`/`5301`, `3641`/`3643`, `5144`/`5146`, `5141`/`5145`, `5143`/`5148`), Artisan cap `unlockCap = 300` spells (`10846`, `18260`, `18248`, `13920`), Dire Maul `Enchanted Thorium` Vol. I–III plans (`12727`/`12726`/`12725`), `Philosopher's Stone` (`9303` BoP), `Wild Leather` (`8403–8408`), `Imperial Plate` (`12687–12715`), `Ornate Mithril` (`7983–7985`), and Forever custom Zephras/Azshara quests (`92553`, `93317`, `86812`), plus restricted `C.GetOwnedItemLocation` strictly to numeric recipe `itemID`s so crafted consumables/camp kits never collide by name.
  - **Separated Unlearned Bag/Bank Scrolls (`"owned"`) From `* Learned` (`"known"`):** Unlearned scrolls sitting in bags/bank no longer inflate `* Learned` counts or completion `%` bars; instead they surface at the top of `Missing` and `All` views badged **`[In Bag/Bank - Unlearned]`**. Fixed `VRA:ScanOwnedBagAndBankRecipes` (`IsRecipeItemName` forward reference + `"blueprint:"` prefix) and `MapPins.lua` (`GetMinimapZoneEntries` forward reference).
  - **Master Matrix 6-Source Math & Single-Character Trained Scope:** Included `Camp` across all 6 aggregated sources (`All 6 Sources` / `-> All 6` / `[Camp]` drill badge / `C:X/Y` roster breakdown), replaced `0% (0/0)` with clean muted `--` whenever `pTotal == 0`, and excluded untrained professions from single-character `ALL PROFESSIONS (TRAINED)` summary/footer totals while rendering untrained rows as clean muted `Not trained` / `--`.

## 1.70.0.02 (2026-12-20 — P0 Hotfix: Mirrored ForeverCrest v1.0.0.01 Active-By-Default After Quest Completion, Auto SoftTargetInteract CVar, Live Probe, Spatial Pin & Visual Spot Fallback — ERR-104)

- **Fixed `ERR-104` — Mirrored `ForeverCrest v1.0.0.01` Byte-Identically (`Modules/WOWEngine_ForeverCrest/ForeverCrestCore.lua`, `ForeverCrestUI.lua`) + Wired `/he crest <args>` Forwarding (`UI.lua`):**
  - Migrated `partyHelperMode` to default **`true`** (`schemaVersion 1 -> 2` across both `ForeverCrestDB` and `WOWEngineDB.foreverCrest`) so ForeverCrest activates inside Ruins of Lordaeron (`2999`) even on characters that already completed Alliance `95189` or Horde `95204`.
  - Added dungeon-scoped `SoftTargetInteract` CVar management (`autoSoftInteract`, default ON; backs up, sets `"3"` inside dungeon, restores on exit/uncheck/post-crash login, combat-deferred to `PLAYER_REGEN_ENABLED`).
  - Added strict `UIParent`/`WorldFrame` tooltip-owner guard (zero self-triggers on ForeverCrest UI), `TooltipDataProcessor.AllTypes` + `GameTooltipTextLeft1..4` scanning, dungeon-only `0.35s` `_dungeonTicker` live probe (including immediate probe on activation for `/reload`), delayed `0.8s`/`2.5s` `PLAYER_ENTERING_WORLD` + `ZONE_CHANGED`/`ZONE_CHANGED_INDOORS` detection (rejecting Arena/PvP), spatial `UnitPosition` Minimap pin with `rotateMinimap` + `0.20s` shown-only ticker & 6-field `SPOT` party relay, **`Found Shield Here! (Mark & Ping)`** HUD button (`276×282`), `ForeverCrestAlertBanner` Escape close (`UISpecialFrames`), `/fc status` (`/fc diag`), and `/he crest <args>` forwarding in `UI.lua`.
  - *Honest In-Game Limitation Note:* Because WoW may hide interactability and world tooltips on an already-completed one-time quest object, the manual **`Found Shield Here! (Mark & Ping)`** HUD button guarantees completed-quest party helpers can still mark, ping, and alert their party immediately when they spot the shield.

## 1.70.0.01 (2026-12-20 — Hotfix: Mirrored Snuggies v1.1.0.02 Combat-Safe UIParent Secure Overlays & SleepingBagTracker Secret-Value Guards — ERR-103)

- **Fixed `ERR-103` — Mirrored `Snuggies v1.1.0.02` (`ea5793fe`) Byte-Identically (`Modules/WOWEngine_Snuggies/Snuggies.lua`, `SleepingBagTracker.lua` — 7-Repo SHA-256 Parity = `MATCH=True`):**
  - Moved all 4 Snuggies `SecureActionButtonTemplate` buttons (`SnuggiesToastSecureBtn`, `SnuggiesHubHostToggleSecureBtn`, `SnuggiesHubBagDownSecureBtn`, `SnuggiesHubAskSecureBtn`) onto **`UIParent`** as state-driven overlays (`RegisterStateDriver` `[combat] hide; show`) so `SnuggiesMainFrame`, `SnuggiesToastFrame`, and `SnuggiesGuideFrame` have **ZERO** `Secure*` descendants and close/drag freely in combat!
  - Mirrored `SleepingBagTracker.lua` `SafePlayerLevel()` / `IsPlainNumber()` Interface `16001` secret-value guards across all `7` `UnitLevel` call sites.

## 1.70.0 (2026-12-20 — Full Feature Release: Dungeon BiS Boss & Attempts Tracker Popup + Snuggies v1.1.0.01 & ForeverBarker v1.5.0.01 Hotfixes — FU-116, ERR-101, ERR-102)

- **NEW: Dungeon BiS Boss & Attempts Tracker Popup (`FU-116` — `DungeonBisTracker.lua`, `StatCapsUI.lua`, `Core.lua`, `UI.lua`, `SettingsPanel.lua`):**
  - **Automatic Per-Boss BiS Popup on Dungeon/Raid Entry (`WOWEngineDungeonBisFrame`, `/he dungeon` / `/he dungeonbis` / `/he bispopup`):** Automatically pops when entering any Classic dungeon or WoW: Forever raid (`19` Classic dungeons + `Onyxia's Lair`, `Barrow Deeps`, `Hyjal Summit`, normalizing all multi-wing aliases like SM Armory/Cathedral/Library/Graveyard, Stratholme Undead/Live, UBRS/LBRS, Dire Maul N/E/W) that has uncollected PvE BiS drops for your active spec (always queries PvE tables even while StatCapsUI is in PvP mode; merges `45-59` + `60` at Lv 45+; splits multi-dungeon slash entries and maps generic/quest items to their verified boss!).
  - **Live Clear Checkmarks & Lifetime Attempts Counter:** Dynamically registers `BOSS_KILL`, `ENCOUNTER_END`, `COMBAT_LOG_EVENT_UNFILTERED`, `LOOT_OPENED`/`LOOT_CLOSED`, `CHAT_MSG_LOOT` (self-loot ONLY — ignores other players' loot!), `BAG_UPDATE_DELAYED`, and `PLAYER_EQUIPMENT_CHANGED` strictly while inside tracked instances (`0.00 ms` idle outside, 100% Interface `16001` secret-value shielded). Deduplicates triple-signal kills (`+1` attempt per boss per run), supports BRD Ring of Law 6-boss spawns (`MISSED (Grizzle)`), tracks Scholomance mini-bosses + Gandling end-boss, flips `MISSED` -> `GOT IT (#N)` on delayed group-roll wins, preserves run state across `/reload` & corpse runs (`30m` window) while resetting cleanly on `ResetInstances` / `"has been reset"`, and supports manual click toggle + Shift-Right/Left-Click attempt adjustment.
  - **Combat-Safe, Dual-Theme UI (`ZERO Secure*` Descendants):** `384px` wide (`250–430px` expanded / `384×32` minimized bar), closes via `X`, `Escape` (`UISpecialFrames`), and `/he dungeon` and drags freely even in combat, Blizzard `ReadyCheck` textures only (zero tofu glyphs), native hover tooltips + optional equipped gear comparison + Shift-click chat linking, `"Dungeon BiS"` button on Full Bracket BiS footer, Matrices Hub card (`order = 52`), Quick Menu entry, and 2 new checkboxes + launch button in `Options -> AddOns -> WOWEngine -> Talents, Stat Caps & Guides`.
- **Fixed `ERR-101` — Mirrored `Snuggies v1.1.0.01` Byte-Identically (`Modules/WOWEngine_Snuggies/Snuggies.lua`):**
  - Extended `IsSecretValueSafe()` with `NS.Compat.IsSecret` fallback and wrapped `C_Container.GetItemCooldown` / `GetItemCooldown`, `GetItemCount`, `UnitLevel`, and `GetNumGroupMembers` with `pcall` + `SafeUnwrapNumber` so no WoW `12.0` (`16001`) secret number can ever throw a comparison error.
- **Fixed `ERR-102` — Mirrored `ForeverBarker v1.5.0.01` Byte-Identically (`Modules/WOWEngine_ForeverBarker/ForeverBarkerData.lua`, `ForeverBarkerCore.lua`, `ForeverBarkerUI.lua`):**
  - Re-tuned `ForeverBarkerBookDrawer` to `10` rows (`30px` tall, `32px` pitch, `18px` clearance above `Prev/Next`), locked `name` + `mats` to strict single-line height with `TruncateSingleLine(..., 34)` & `SetClipsChildren(true)`, and centered/clamped the drawer (`+40px` X offset) so it never overlaps mats or clips off-screen.

## 1.69.0.01 (2026-12-20 — Hotfix: Mirrored ForeverPort v1.1.0.01 Combat-Safe Window Close & UIParent Secure Overlays — ERR-100)

- **Fixed `ERR-100` — Mirrored `ForeverPort v1.1.0.01` Byte-Identically (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `ForeverPortUI.lua` — 7-Repo SHA-256 Parity = `MATCH=True`):**
  - Replaced child `SecureActionButtonTemplate` buttons on `ForeverPortMainFrame`, `ForeverPortLFGEmbedPanel`, and `ForeverPortArrivalToast` with plain insecure slot buttons (`castScrollSlotBtn`, `castSlotBtn`, `targetSlotBtn`) and moved `ForeverPortCastScrollBtn`, `ForeverPortLFGCastScrollBtn`, and `ForeverPortToastTargetBtn` onto **`UIParent`** lazily out of combat with scale-aware `UIParent` anchoring (`AnchorOverlayToSlot`) and native `RegisterStateDriver(btn, "visibility", "[combat] hide; show")`.
  - Eliminated implicit parent protection across every ForeverPort window and Blizzard's `LFGParentFrame` so closing via `X`, `Escape` (`UISpecialFrames`, now including `ForeverPortArrivalToast`), `/fp`, LFG side tab, or dragging works cleanly in combat with zero `ADDON_ACTION_BLOCKED` errors.

## 1.69.0 (2026-12-20 — Full Feature Release: Mirrored ForeverBarker v1.5.0 Any-Zone Barking, Auto-City Turn-On, Auto-Pause/Resume & Status Pill — FU-115, ERR-099)

- **Mirrored `ForeverBarker v1.5.0` Byte-Identically (`Modules/WOWEngine_ForeverBarker/ForeverBarkerData.lua`, `ForeverBarkerCore.lua`, `ForeverBarkerUI.lua` — `30/30` 7-Repo SHA-256 Parity = `MATCH=True`, `FU-115`, `ERR-099`):**
  - **Fixed `ERR-099` (Barking Permanently Shutting Off Outside Cities on Combat or Instance Entry):** Replaced permanent `StopBarking()` calls with unified `FB:EvaluateZoneAndPauseState`, `FB:GetBarkingBlockReason`, and `FB:IsBarkingLive`. Barking now stays armed across any zone, pauses cleanly through Combat, Flight Paths (`PLAYER_CONTROL_LOST`/`UnitOnTaxi` + `1.5s` landing ticker & `PLAYER_CONTROL_GAINED` settle), and Instances (unlisting via `BO|1` on flight/instance), and auto-resumes with updated location the instant you exit combat, land, or step outside the instance. Removed city/rested-only gating on buyer chat leads and verified-buyer auto-accept while keeping all safety gates intact.
  - **Auto-Turn On in Cities & Hubs (`autoBarkInCity`, default ON, `/fb autobark`):** Automatically opens barking on entering any major city or WoW: Forever hub when recipes or Lockpicking are available, respecting manual close until leaving that city.
  - **ForeverPort-Style On-Screen Status Pill (`ForeverBarkerBeaconPill`):** `42px` tall, `264–368px` auto-fit width, single-line locked across all 5 states (**`LIVE`** green, **`PAUSED_COMBAT`** / **`PAUSED_FLIGHT`** / **`PAUSED_INSTANCE`** amber, **`STANDBY`** slate). Right-Click (or Shift+Click) toggles barking ON/OFF in ANY zone; Left-Click opens Market/Settings; Drag saves position.

## 1.68.0.01 (2026-12-20 — Hotfix: Mirrored ForeverBarker v1.4.0.01 Gear Upgrades Red/Above-Level Fix — ERR-098)

- **Fixed `ERR-098` — Mirrored `ForeverBarker v1.4.0.01` Byte-Identically (`Modules/WOWEngine_ForeverBarker/ForeverBarkerData.lua`, `ForeverBarkerCore.lua`, `ForeverBarkerUI.lua` — `30/30` 7-Repo SHA-256 Parity = `MATCH=True`):**
  - Fixed hidden tooltip `ClearLines()` owner wipe across `ScanItemTooltipInfo`, `ScanEquippedEnchantLines`, and `InspectBagSlotLock`, added native `C_TooltipInfo` + Left/Right `TextLeft`/`TextRight` red-text & profession/specialization requirement scanning (`FB:GetPlayerProfessionRanks`), restricted `EvaluateGearUpgrade` strictly to numeric crafted output itemIDs, added `C_Item.RequestLoadItemDataByID` + debounced `GET_ITEM_INFO_RECEIVED` Book Drawer refresh so uncached items never leak as `reqLevel = 0`, and enforced that **`Gear Upgrades`** NEVER displays red/unusable or above-level items regardless of the `My Level` checkbox.

## 1.68.0 (2026-12-20 — Full Feature Release: Mirrored ForeverBarker v1.4.0 Scanned Professions Overview, Drill-Down Craft Book & Starvation-Free Book Sync — FU-114, ERR-097)

- **Mirrored `ForeverBarker v1.4.0` Byte-Identically (`Modules/WOWEngine_ForeverBarker/ForeverBarkerData.lua`, `ForeverBarkerCore.lua`, `ForeverBarkerUI.lua` — `30/30` 7-Repo SHA-256 Parity = `MATCH=True`, `FU-114`, `ERR-097`):**
  - **Scanned Professions Overview -> Per-Profession Drill-Down:** **`View My Scanned Book`** (and Live Market `All`/`Cooldowns`/`Lockpicking` opens) now lands in a clean **Scanned Professions Overview** showing one card per scanned profession (icon, recipe count, ready CDs, sample recipes, **`Open Book >`**) plus learned-but-unscanned host reminders and Quick View buttons (**`All Combined`**, **`Gear Upgrades`**, **`BiS Enchants`**, **`BiS Food`**).
  - **Context-Aware Drill-Down, Dynamic Strip & Cross-Profession Search:** Buyers filtered to a profession in Live Market (e.g. `Enchants`) land directly in that profession's drill-down with a **`< Professions`** back button and a dynamic strip showing ONLY scanned professions with counts; Search always spans ALL scanned books and clears cleanly back to Overview; own-book rows feature a 1-click **`Link`** button.
  - **Fixed `ERR-097` (Starvation-Free Remote Book Sync):** Added backwards-compatible `BOOKPROFS` summary, `BOOKREQ|<query>|<profKey?>` single-profession fetch (up to `150` recipes), cross-profession search (up to `100`), and round-robin initial sync (up to `120` recipes across all scanned professions so no profession ever starves another!).

## 1.67.0 (2026-12-20 — Full Feature Release: Auto-Clear Recipe & Trainer Map Pins on Completion + MP:SetPin Bridge — FU-113, ERR-096)

- **Smart Map Pin Auto-Clear When 0 Recipes Remain to Buy or Learn (`FU-113` — `WaveTracker.lua`, `VendorRecipeAlert.lua`, `MapPins.lua`, `ProfessionMatrices.lua`):**
  - **Context-Aware Pin Tracking (`WT:PlaceMapPin`, `WT.activePlacedPin`):** Stores full NPC/recipe context (`kind`, `npcID`, `npcName`, `entryKey`, `recipeName`, `itemID`, `spellID`, `mapID`, `nx`/`ny`) across every Vendor Alert, Recipe Matrix, Trainer Nearby, World/Minimap Pin, and Profession Matrix pin button.
  - **Safe 3-Layer Auto-Clear (`WT:ClearPlacedMapPin`, `WT:DoesActivePinMatchNPC`):** Clears Blizzard's native `C_Map.ClearUserWaypoint()` **ONLY** if the active user waypoint still matches our placed pin (`same uiMapID` and `|dx|,|dy| <= 0.015` — NEVER deletes a waypoint the player manually placed elsewhere!), plus TomTom (`WT.lastTomTomUID`) and WOWEngine's WorldMap/Minimap waypoint overlay (`MP:ClearActiveWaypointPin()`), printing `"Cleared Map Pin: <NPC> (no recipes left to buy or learn)"`.
  - **Vendor Purchase & Learn Auto-Clear (`VendorRecipeAlert.lua`):** Added `VRA:CountRemainingRecipesToBuyOrLearnAtVendor()` (excluding learned, owned-in-bags/bank, and sold-out limited recipes) and `VRA:CheckAndClearCompletedVendorPin()`, triggered cleanly on `MERCHANT_SHOW`, debounced `MERCHANT_UPDATE` (`0.15s`), `BAG_UPDATE_DELAYED`, `NEW_RECIPE_LEARNED`, `LEARNED_SPELL_IN_TAB`, `CHAT_MSG_SYSTEM` (`"learned"`), and `TRADE_SKILL_SHOW`. Also prunes newly-purchased bag scrolls from active vendor alert cards immediately so buying the final recipe closes the card AND clears the pin on the spot!
  - **Trainer Completion Auto-Clear (`MapPins.lua`):** Added `MP:CheckAndClearCompletedTrainerPin()` wired into `ScanOpenTrainer` (`liveAvailCount == 0`), `SyncVisibleTrainerAlert` (`actionable == false`), and `ReevaluateActiveTrainerAlerts` (`NEW_RECIPE_LEARNED` / `LEARNED_SPELL_IN_TAB` / `SKILL_LINES_CHANGED` / `TRAINER_UPDATE`) — strictly matching the pinned trainer so completing a different NPC never clears an unrelated pin!
- **Fixed `ERR-096` (`MapPins.lua`, `ProfessionMatrices.lua` — Missing `MP:SetPin` Bridge):**
  - Added `MP:SetPin(zoneName, x, y, label, ctx)` forwarding cleanly to `WT:PlaceMapPin(mapID, x, y, zoneName, label, nil, ctx)` with `MP:SetActiveWaypointPin` fallback so **BagRouter** and **ProfessionMatrices BoE Vendor** pin buttons now place full 3-layer pins reliably with zero silent no-ops!

## 1.66.0 (2026-12-20 — Full Feature Release: ForeverBarker v1.3.0 Smart Craft Book, BiS Enchants/Food, Buyer-Only Chat Monitor & ProfessionMatrices ERR-095 Sync — FU-112, ERR-095)

- **Mirrored `ForeverBarker v1.3.0` Byte-Identically (`Modules/WOWEngine_ForeverBarker/ForeverBarkerData.lua`, `ForeverBarkerCore.lua`, `ForeverBarkerUI.lua` — `30/30` 7-Repo SHA-256 Parity = `MATCH=True`, `FU-112`):**
  - **Profession Icons & Alphabetical Sorting:** Added all 8 verified profession icons inline in the Live Market & Craft Book filter strip, fixed Live Market **`Professions & Lock/CDs`** column sorting to sort alphabetically by primary profession (`Data:GetPrimaryProfSortKey`), and upgraded **`ForeverBarkerBookDrawer`** (`560×500`, `11` rows, `0` overlaps) with `24×24` per-row icons, profession icon filter pills, and sortable columns (`Recipe / Item`, `Prof / Slot`, `Lvl`, `Fit / BiS`). Kept `BOOKCHUNK` (`profKey~name~mats`) 100% backwards-compatible via optional companion `BOOKMETA` packets.
  - **Native Tooltips, Gear Compare & `Gear Upgrades` Filter:** Hovering any Craft Book recipe displays native Blizzard tooltips (`SetHyperlink` / `SetItemByID` / `SetSpellByID`) + ForeverBarker crafter rate/mats/verdict footer and side-by-side **`Compare Gear`** (`GameTooltip_ShowCompareItem`), backed by class/level equip proficiency (`Lv 40` Mail/Plate unlock + red-text guard) and dual-slot/2H upgrade comparison (`+X% Upg`).
  - **Verified `1.60.1.71139` `BiS Enchants` (`102` Enchants Across All 10 Slots) & `BiS Food` (`118` Foods/Smoothies/Teas):** Full Forever `1.60.1` enchant catalog including Neck (slot 2) & Off-Hand (slot 17) enchants with equipped-gear enchant comparison (`BiS <Slot>`, `[OK] BiS On`, `Alt <Slot>`), plus `BiS Food` & **`My Level`** (`reqLevel <= UnitLevel`) filtering across all 118 buff foods, 6 Smoothies, 6 Teas, and Lv 55 raid feasts.
  - **While-Hosting Buyer-Only Trade/General Chat Monitor (`/fb chatleads`):** Strict 3-stage classifier (Stage A hard-rejects all WTS/LFW/seller/CD-ready/recipe-scroll/bare-price-list spam first; Stage B requires explicit buyer crafting/enchant/xmute/lockpick intent; Stage C verifies host recipe/lockbox skill & ready CD) with multi-host claim dedupe (`CL|<buyerKey>`), automatic party invite, crisp `<= 254B` whisper (`ForeverBarker has found a <Class> in <Location> that can do <link>! Cost: ...`), 1-click fallback toast if blocked, and passive trade gold verification + ratings.
- **Fixed `ERR-095` (`ProfessionMatrices.lua` Live `1.60.1.71139` DBC Verification):**
  - Updated spell `13858` from `Enchant Chest - Greater Health` to WoW: Forever `1.60.1`'s verified **`Enchant Chest - Superior Stamina`** (`+8 Stamina`).
  - Corrected `Recipe: Skywall Souffle` (`reqSkill = 25`, `spellID = 1270633`) and `Recipe: Pincer Bites` (`reqSkill = 35`, `spellID = 1270635`), and removed the unverified `Recipe: Riverglades Field Broth` placeholder.

## 1.65.0.04 (2026-12-20 — Hotfix: Mirrored ForeverBarker v1.2.0.02 Per-GUID Book Isolation, 16001 Async Scan & Craft Book UI Polish — ERR-094)

- **Fixed `ERR-094` — Mirrored `ForeverBarker v1.2.0.02` Byte-Identically (`Modules/WOWEngine_ForeverBarker/ForeverBarkerCore.lua`, `ForeverBarkerUI.lua` — `30/30` 7-Repo SHA-256 Parity = `MATCH=True`):**
  - **Strict Per-Character `UnitGUID("player")` Book Isolation:** Keyed scanned profession books per character (`db.charBooks[guid]`) and filtered against the active character's live learned professions so same-name alts never leak another alt's recipes (e.g., Leatherworking leaking onto an Enchanter + Tailor alt).
  - **Reliable `Interface 16001` Async Profession & Enchanting Scan:** Registered `TRADE_SKILL_DATA_SOURCE_CHANGED`, `TRADE_SKILL_LIST_UPDATE`, and `NEW_RECIPE_LEARNED`, prevented empty early ticks from throttling real scans, added `C_Timer.After(0.30)` async settle + `C_TradeSkillUI.GetChildProfessionInfo()` fallback, and added a 1-click **`Scan Open Book`** button + clear per-character empty-state tip.
  - **Zero-Overlap Craft Book Drawer & Button Padding:** Fixed 2-line Mats colliding over recipe names (`SetWordWrap(false)` + `SetMaxLines(1)` + full wrapped hover tooltip on every row, taller `412px` drawer / `28px` rows) and widened **`View My Scanned Book`** (`168px`), **`Flat Craft Fee`** (`106px`), and **`Toggle Your/My Mats`** (`156px`).

## 1.65.0.03 (2026-12-20 — Hotfix: Pixel-Locked Minimap Waypoint & Pin Projection via C_Minimap.GetViewRadius & 3D World Coordinates — ERR-093)

- **Fixed `ERR-093` (Minimap Waypoints & Pins Drifting / Misaligned Until Standing Directly on NPC — `MapPins.lua`):**
  - **Exact Live Client Zoom Radius (`C_Minimap.GetViewRadius()`):** Replaced the wrong hardcoded outdoor zoom table (`300/240/180/120/80/50` — indoor diameters mistakenly used as outdoor radii!) and unreliable `IsIndoors()` 2x scale jumps with native `Interface 16001` **`C_Minimap.GetViewRadius()`** (matching Blizzard & HereBeDragons `1:1` across all zoom levels and indoor/outdoor transitions, with verified `HereBeDragons` radius fallbacks `233.33/200/166.67/133.33/100/66.67` outdoor & `150/120/90/60/40/25` indoor + `minimapZoom` CVar detection).
  - **Eliminated `-8.6%` Projection Scale Shrinkage (`mapHalfW` / `mapHalfH`):** Removed the `-6px` subtraction from the projection divisor (`offX = (rx / viewRadiusYards) * (mmW * 0.5)`, `offY = (ry / viewRadiusYards) * (mmH * 0.5)`) and applied clean `0.90` rim clamping strictly to out-of-range active waypoints so interior pins stay `1:1` glued to terrain at every distance!
  - **Exact 3D World-Yard Projection (`UnitPosition` + `C_Map.GetWorldPosFromMapPos`):** Upgraded `MP:ComputeDistanceYards()` and `MP:RefreshMinimapWaypointPin()` to compute exact `(dxEast = pWest - tWest, dyNorth = tNorth - pNorth)` in continuous world yards (with zero-GC reusable vector + seamless cross-map city↔zone projection on the same continent instance, falling back cleanly to `C_Map.GetMapWorldSize`).
  - **Smooth `20 Hz` (`0.05s`) Update Cadence + Zoom/CVar Listeners:** Upgraded moving/rotating minimap pin refresh from `0.25s` to `0.05s` (retaining `O(1)` `0.00 ms` stationary fast-skip!) and registered `MINIMAP_UPDATE_ZOOM` & `CVAR_UPDATE` (`rotateMinimap`) for instant zero-lag pin locks.

## 1.65.0.02 (2026-12-20 — Hotfix: Live Seasonal Event Auto-Activation + Verified 1.60.1 Feast of Winter Veil & Lunar Festival Catalog — ERR-092)

- **Fixed `ERR-092` (Seasonal / Feast of Winter Veil Recipes Not Showing Up in Alerts, Map Pins & Matrices — `Core.lua`, `VendorRecipeAlert.lua`, `MapPins.lua`, `ProfessionMatrices.lua`, `SettingsPanel.lua`):**
  - **Smart Live Holiday Auto-Activation (`Core.lua` `NS:IsSeasonalEventActive` / `NS:IsSeasonalEventAllowed`):** Replaced the static-OFF `showEventRecipes` gate with live `C_DateAndTime` / `date("*t")` seasonal window detection so currently active WoW: Forever holidays (**Feast of Winter Veil Dec 15 – Jan 2**, **Lunar Festival Jan 18 – Feb 20**, etc.) **automatically** surface vendor alerts, map pins, and `[LIVE Event: ...]` badges in-season, while out-of-season holidays stay quietly hidden unless opted in via `Options -> AddOns -> WOWEngine -> Recipes & Vendors`!
  - **Complete Verified `1.60.1.71139` Feast of Winter Veil Vendor & Gift Catalog (`VendorRecipeAlert.lua` `CATALOG_REVISION = 26`, `ProfessionMatrices.lua`):**
    - Added all **5** live recipe-selling Smokywood Pastures capital vendors (Horde: **Penney Copperpinch** `13420` Orgrimmar `53.1, 66.0`, **Nardstrum Copperpinch** `13429` Undercity `68.1, 38.9`, **Seersa Copperpinch** `13432` Thunder Bluff `43.9, 59.1`; Alliance: **Wulmort Jinglepocket** `13433` Ironforge `33.4, 67.3`, **Khole Jinglepocket** `13435` Stormwind `62.2, 70.3`) selling verified `1.60.1` recipes (`Recipe: Gingerbread Cookie` `17200`, `Recipe: Egg Nog` `17201`, `Pattern: Green Winter Clothes` `34261` Horde BoP, `Pattern: Red Winter Clothes` `34319` Alliance BoP, `Pattern: Winter Boots` `34262` BoP; strictly excluding nonexistent TBC `Hot Apple Cider` `34413` and `Spice Bread` `37836`).
    - Added all **6** verified Feast of Winter Veil Special Gift (`17726`) recipes (`Plans: Edge of Winter` `17706`, `Recipe: Elixir of Frost Power` `17709`, `Schematic: Snowmaster 9000` `17720`, `Pattern: Gloves of the Greatfather` `17722`, `Pattern: Green Holiday Shirt` `17724`, `Formula: Enchant Weapon - Winter's Might` `17725`) with exact Horde (`6984`, Orgrimmar `53.2, 66.5`) & Alliance (`7045`, Ironforge `33.4, 67.3`) quest turn-in coordinates.
  - **Complete Verified `1.60.1.71139` Lunar Festival Catalog (`ProfessionMatrices.lua`):** Added all **28** verified Lunar Festival recipes (**16** Classic `21722..21738` + **12** custom WoW: Forever `1.60.1` Engineering rocket/cluster schematics `286076..286087`) on **Fariel Starsong** (`15909`, Moonglade `53.8, 35.3`), auto-hidden in December until Lunar Festival goes live!
  - **Strict Auditor Sync (`agent/forever_vendor_audit.py`, `agent/forever_drop_recipe_audit.py`):** Allowlisted verified `1.60.1.71139` Winter Veil backport spellIDs (`44950`, `44953`, `44958`), added `34261`/`34262`/`34319` and `286076..286087` to `SEASONAL_EVENT_ITEM_IDS`, and removed non-recipe Maraudon IDs `17707`/`17710`.

## 1.65.0.01 (2026-12-19 — P0 Hotfix: Fix ForeverBarker Interface 16001 CRAFT_SHOW Load Crash & Balanced Quick Menu — ERR-091)

- **Fixed P0 `ERR-091` (`WOWEngine_ForeverBarker` Failing to Load & Invisible in `WOWEngine v1.65.0` — `Modules/WOWEngine_ForeverBarker/ForeverBarkerCore.lua`, `ForeverBarkerUI.lua`, `UI.lua`):**
  - **Mirrored `ForeverBarker v1.2.0.01` Byte-Identically (`30/30` 7-Repo SHA-256 Parity = `MATCH=True`):** Wrapped all `evtFrame:RegisterEvent(...)` calls in `ForeverBarkerCore.lua` with `SafeRegisterEvent` (`pcall`) so the removed `CRAFT_SHOW` event on WoW `12.0` (`Interface 16001`) no longer throws `Attempt to register unknown event "CRAFT_SHOW"` at load time — restoring full initialization of `WOWEngineDB.foreverBarker`, `_G.ForeverBarker`, `NS.ForeverBarker`, `NS:RegisterSuiteModule("ForeverBarker", ...)`, `/fb`, `/he barker`, the Group Finder `ForeverBarker` side tab, `Options -> AddOns -> WOWEngine -> ForeverBarker Crafter Market`, Matrices Hub card, and Quick Menu section!
  - **Native `16001` `C_TradeSkillUI` Fallback:** Added `pcall`-shielded `C_TradeSkillUI` book-scanning fallback inside `FB:ScanTradeSkillBook()` covering all professions including Enchanting on `Interface 16001`, plus `pcall`-protected `lfgWatch:RegisterEvent(...)` in `ForeverBarkerUI.lua`.
  - **Balanced 2-Column `WOWEngine Quick Menu` (`UI.lua`):** Moved `ForeverSense (Trackers)` & `ForeverCrest (Lordaeron)` to the right column, cutting max Quick Menu height by `136px` (`669px -> 533px` left vs `510px` right) so `ForeverBarker Market` is always cleanly visible across all resolutions and UI scales.

## 1.65.0 (2026-12-17 — Full Feature Release: ForeverSense v1.1.0 Universal Multi-Tracker Auto-Discovery & Quick Icon Strip — FU-110)

- **Mirrored `ForeverSense v1.1.0` Universal Multi-Tracker Upgrade (`Modules/WOWEngine_ForeverSense/`, `SettingsPanel.lua`, `UI.lua` — `FU-110`):**
  - **Universal Exclusive Spell-Tracker Auto-Discovery:** Automatically discovers ALL mutually-exclusive `type == "spell"` tracking abilities on each character via live `C_Minimap.GetTrackingInfo(i)` + verified `1.60.1` spellbook fallback — **Find Minerals (`2580`)**, **Find Herbs (`2383`)**, **Hunter Track Beasts/Humanoids/Undead/Hidden/Elementals/Demons/Giants/Dragonkin**, **Undead Track Undead**, **Paladin Sense Undead (`5502`)**, **Warlock Sense Demons (`5500`)**, **Dwarf Find Treasure (`2481`)**, **Druid Cat Form Track Humanoids (`5225`, gracefully skipped when not in Cat Form!)**, and any custom WoW: Forever spell tracker while strictly ignoring town/service filters.
  - **Activates Automatically With `>= 2` Trackers (`0.00 ms` Dormant Otherwise):** Supports N-way per-character custom combos (e.g., *Beasts + Humanoids + Herbs* or *Minerals + Herbs + Beasts*) across BOTH Path A (`C_Minimap.SetTracking` Auto-Cycle with 9 safety pause gates + smart unselected-tracker yield) and Path B (`SecureActionButtonTemplate` `/cast` Pill + `Bindings.xml` Keybind).
  - **Compact Quick-Toggle Icon Strip Below Pill (`ForeverSenseIconStrip`):** Displays ONLY the trackers known by this character (up to 6 per row, wrapping cleanly for Hunters with 7–10+ trackers!), with 1-click live toggle (Cyan = active now, Gold = in cycle, Dimmed = excluded), `v`/`^` collapse chevron on the pill, `/fs strip`, dynamic per-character checkboxes in Settings, updated Quick Menu & 9th `+` Settings subcategory, and **30/30 7-repo SHA-256 byte-identical parity (`MATCH=True`)**!

## 1.64.0 (2026-12-17 — Full Feature Release: Bundled WOWEngine_ForeverCrest Crest of Lordaeron Detector — FU-109)

- **New Bundled Child Sub-Addon `WOWEngine_ForeverCrest` (`Modules/WOWEngine_ForeverCrest/` — `FU-109`):**
  - **5-Layer `100%` Blizzard TOS-Safe Detector Inside `Ruins of Lordaeron` (`instanceID = 2999`, `0.00 ms` Dormant Everywhere Else):** Detects the hidden **Crest of Lordaeron** (Alliance `itemID 268579` / `questID 95189`, Horde `itemID 275521` / `questID 95204`, icon `4504543`) via (1) `PLAYER_SOFT_INTERACT_CHANGED` auto-detect without mouseover + live `GameObject` ID capture, (2) long-range `TooltipDataProcessor`/`GameTooltip` mouseover sweep, (3) `CHAT_MSG_LOOT` party loot watcher, (4) `FCREST` instant party addon relay syncing spotted subzones & 5-spot checkmarks, and (5) passive `VIGNETTE`/`AREA_POI` fallback listeners.
  - **Audio Alert, Pulsing Minimap Shield Pin, 5-Spot HUD & `/fc test` Preview:** Fires configurable Master-channel alert sound (`SOUNDKIT.RAID_WARNING` `8959`), pulsing Shield (`4504543`) Minimap marker, draggable `HIGH`-strata Alert Banner with hardware-click **`Ping Minimap`** & **`Announce /p`** buttons, collapsible 5-Spot Ruins of Lordaeron Checklist HUD (*Entrance Tower, The Abandoned Tower, Spider Courtyard / King's Alley, The Baron's Crypt, Bjork's Room*) + Party Helper Mode (`/fc helper`), and `/fc test` full preview anywhere in Azeroth.
  - **Full 7-Addon Suite Integration:** Added 7th top-level packaged folder `WOWEngine_ForeverCrest` in `.pkgmeta`, 10th `+` subcategory under `Options -> AddOns -> WOWEngine -> ForeverCrest Detector`, `/he crest` & `/he shield` slash shortcuts + Quick Menu controls, **Step 5** clean `2×3` 6-button Tutorial Hub launcher grid (`ForeverCrest:ShowGuide(step)`), custom `128×128` round TGA emblem (`Media/ForeverCrest-Icon.tga`), and **7-repo byte-identical SHA-256 parity (`MATCH=True`)** with standalone **`ForeverCrest v1.0.0`**!

## 1.63.0 (2026-12-17 — Full Feature Release: Bundled WOWEngine_ForeverSense Dual Mining/Herbalism Swapper — FU-108)

- **New Bundled Child Sub-Addon `WOWEngine_ForeverSense` (`Modules/WOWEngine_ForeverSense/` — `FU-108`):**
  - **Automatic Dual-Gatherer Detection (`0.00 ms` Dormant Otherwise):** Uses 3-layer `16001`-safe detection (`GetSkillLineInfo`, `C_TradeSkillUI`, and `Find Minerals` `2580` / `Find Herbs` `2383` spell & minimap probes) so **ForeverSense** activates automatically **ONLY** on characters who have **BOTH Mining AND Herbalism** — staying completely dormant (`0` timers, hidden pill, zero Quick Menu clutter) on all other characters and waking live if you learn the second profession!
  - **Dual-Path Blizzard TOS-Compliant Swapper:** Path A (`C_Minimap.SetTracking` Smart Auto-Cycle every `2–10s`, default `3s`, wrapped with `16001` `issecretvalue` + `pcall` guards and **9 automatic safety pause gates**: Combat, Gathering/Casting, Looting, Flight Paths, Dead/Ghost, AFK, Instances, Rested Cities/Inns, and automatic yield to any other active `type == "spell"` tracker) + Path B (zero-taint `SecureActionButtonTemplate` draggable `HIGH`-strata Tracking Pill & native `Bindings.xml` keybind using pure `/cast`, zero `/run` or `/script`!).
  - **Full Suite Integration:** Added 6th top-level packaged folder `WOWEngine_ForeverSense` in `.pkgmeta`, 9th `+` subcategory under `Options -> AddOns -> WOWEngine -> ForeverSense Tracking Swapper`, dynamic dual-gatherer Quick Menu controls & `/he sense` shortcut, **Step 5** 5th 1-click tutorial launcher (`ForeverSense:ShowGuide(step)`), custom `128x128` round TGA emblem (`Media/ForeverSense-Icon.tga`), and **6-repo byte-identical SHA-256 parity (`MATCH=True`)** with standalone **`ForeverSense v1.0.0`**!

## 1.62.0 (2026-12-15 — Full Feature Release: ForeverPort On-Call Inn Runners DB & Unified Suite-Wide Interactive Tutorials — FU-106 & FU-107)

- **Unified 5-Step Core Tutorial Hub (`WOWEngineGuideFrame` — `UI.lua` — `FU-107`):**
  - Added a clean, draggable, dual-theme 5-step walkthrough (`HIGH` strata, `SetToplevel(true)`, `0` overlaps) accessible via **`? Guide`** in `WOWEngineMatricesHubFrame`, **`Tutorial Hub (? Guide)`** in the Quick Menu, and **`/he guide`** / **`/we guide`** / **`/he tutorial`** (with Spec Reference Sheets still 1-click away on Step 4 and directly via `/he ref` or `/he guide spec`!).
  - **Step 5 — Bundled Module Tutorials (1-Click Launchers):** Direct 1-click buttons launching `Snuggies:ShowGuide()`, `ForeverWaves:ShowGuide()`, `ForeverPort:ShowGuide()`, and `ForeverBarker:ShowGuide()` — with smart zero-spam auto-open guards so bundled sub-modules never spam login popups!
- **Mirrored `ForeverPort v1.1.0` Searchable Opt-In On-Call Inn Runners DB & 5-Step Guide (`Modules/WOWEngine_ForeverPort/` — `FU-106`):**
  - Added strict opt-in (default `OFF`, capped `250` entries w/ LRU & 7-day pruning) **On-Call Inn Runners** directory (`On-Call Runners` tab, LFG embed quick button, Quick Menu shortcut, `/fp oncall`), instant search & 3 quick filters (`Online`, `Free/Tip`, `4+ Stars`), faction-filtered **Target Inn Picker**, `60s` anti-spam hardware-click **`Message`** whispers, draggable **`ForeverPortOnCallToast`** (`On My Way!` | `Pin Inn` | `Decline`), and upgraded 5-step guide (`FP:ShowGuide`).
- **Mirrored All 4 Suite Module Tutorials (`21/21` 5-Repo SHA-256 Parity = `MATCH=True` — `FU-107`):**
  - **`Snuggies v1.1.0`** (`Modules/WOWEngine_Snuggies/Snuggies.lua` `9CE777DA...`): Simple 4-step Cozy Sleeping Bag & Campfire tutorial (`Snuggies:ShowGuide`, `/snuggies guide`).
  - **`ForeverWaves v1.1.0`** (`Modules/WOWEngine_Waves/WaveGanttUI.lua`): Simple 4-step Wave Planner & Gantt Chart tutorial (`ForeverWaves:ShowGuide`, `? Guide`, `/fw guide`).
  - **`ForeverBarker v1.2.0`** (`Modules/WOWEngine_ForeverBarker/`): Simple 4-step Crafter Market & `/fb bags` Match My Bags tutorial (`ForeverBarker:ShowGuide`, `? Guide`, `/fb guide`).

## 1.61.21.01 (2026-12-15 — Hotfix: Mirrored ForeverPort v1.0.4.03 Thunder Bluff & Capital Flight-Path Auto-Resume — ERR-090)

- **Hotfix `ERR-090` — Mirrored `ForeverPort v1.0.4.03` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `Modules/WOWEngine_ForeverPort/ForeverPortInns.lua`):**
  - Eliminated the `16001` (`12.0` engine) `PLAYER_CONTROL_GAINED` vs `UnitOnTaxi("player")` / `IsResting()` settle race that left hosting stuck in `PAUSED (On Flight Path)` after landing at Thunder Bluff (or any capital/inn flight pad) via bounded post-landing `C_Timer.After` settle checks (`0.25s`, `0.75s`, `1.5s`, `3.0s`) and a lightweight `1.5s` `pauseWatchTicker` active only while paused (`0.00 ms` idle CPU when active or stopped).
  - Added a `3.5s` touchdown settle grace (preventing `OUTSIDE_INN` pill flicker), `90s` outdoor-inn walk-out -> flight-path resume promotion (cleared on explicit manual Stop Hosting), complete Thunder Bluff (`Central Rise`, `Wind Rider Roost`, `High Rise`, `Middle Rise`) & 6-capital flight-pad subzone aliases, `mapID`-first `Pass 2` capital matching (`1456` TB), empty `GetRealZoneText()` -> `GetZoneText()` fallback, and `16001` `issecretvalue` + `pcall` shields.
  - Verified `21/21` 5-repo byte-identical SHA-256 parity (`ForeverPortCore.lua` `FC6DEA7D...`, `ForeverPortInns.lua` `DF5A1621...`) and `0` errors across all strict validators.

## 1.61.21 (2026-12-15 — Full Feature Release: 9-Class 1.60.1 Master Talent & PvP BiS Mega-Upgrade + Snuggies v1.0.15.04 ERR-088)

- **P0 Hotfix `ERR-088` — Mirrored `Snuggies v1.0.15.04` (`Modules/WOWEngine_Snuggies/Snuggies.lua`):**
  - Eliminated `attempt to compare a secret number value` crash on `GetRaidTargetIndex` and `ScanUnitBuffs` with safe secret-value guards; verified `21/21` 5-repo byte-identical SHA-256 parity (`Snuggies.lua` `DFA9DEE7...`).
- **9-Class `1.60.1.71139` `SPEC_HIT_TALENTS` & Hunter PvP Ranged Hit Overhaul (`ERR-089` — `TalentAdvisor.lua`, `StatCapsUI.lua`):**
  - Fixed all 6 inaccurate hit-talent classes: Warrior `Furious Precision` marked `conditional = true` (Off-Hand Hit only); Priest `Shadow Focus` fixed to `1%/rank` (`5%` max) + added `Holy Precision` (`6%/rank`); Mage `Precision` fixed to `2%/rank` (`6%` ALL spells) & purged dead `Elemental Precision` / `Arcane Focus`; Shaman purged removed `Nature's Guidance` & `Elemental Precision` (only `Maelstrom Weapon` remains); Druid purged nonexistent `Balance of Power`; Warlock `Suppression` marked `conditional = false` (applies to ALL spells).
  - Fixed `StatCapsUI.lua` `isRanged` so PvP Hunters (`role = "PvP"`) always read Ranged Hit & Ranged Crit instead of Melee Hit/Crit.
- **50/50 Live `1.60.1.71139` Legal Talent Builds & `GuideIndex.lua` / `GuideReferenceData.lua` Sync (`ERR-089`):**
  - Audited and validated all **50 builds** across all 9 classes against live `1.60.1.71139` tree data with **0 hard errors** (exact talent names, max ranks, 5-pt tier gates, and prerequisites):
    - **Warrior:** Added dedicated `arms_pvp` (`31/20/0` Imp. Charge 2/2 + Imp. Hamstring 3/3 + Piercing Howl + Imp. Execute 2/2); wired `H01`/`A18` & retitled `A20` to `Protection Raid Tank`.
    - **Paladin:** Fixed `pal_holy_pve` (`Reverence 2 -> Illumination 5` + `Light's Vigil`), added `pal_shock_pvp` (`21/0/30` Shockadin w/ `Holy Shock +20%` + `Repentance`) & `pal_holy_pvp` (`31/14/6` w/ `Imp. HoJ 3/3` + `Guardian's Favor 2/2`); wired `A01`/`A02`/`A03`/`A10`/`A19`.
    - **Rogue:** Added `assa_pve` (`31/20/0` Mutilate + `Precision 3/3`) & `assa_pvp` (`31/0/20` Mutilate + `Cold Blood` + `Dirty Deeds`), fixed `combat_lvl` & `rogue_pvp` (`Boot Knife 5/5`, `Lethality 2/2`, zero deleted `Murder`/`Deadliness`); wired `H07`.
    - **Mage:** Replaced impossible `0/0/51` `frost_lvl` with legal `12/5/34` Frost Raid, upgraded `mage_pvp` (`17/0/34` w/ `Imp. Counterspell 2/2` 4s Silence + `Precision 2/3`) & `arc_pve` (`31/17/3`), added `arc_pvp` (`31/0/20`), `fire_pve` (`15/33/3`), `fire_pvp` (`15/34/2`); wired `H16`/`A04`/`H17`/`A14`/`A24`.
    - **Priest:** Upgraded `priest_pvp` (`16/0/35` Soul Warding + `Imp. Mind Flay 2/2` + `Shadow Focus 3/5`), `shadow_lvl` (`14/0/37`), `holy_pve` (`20/31/0` `Prayer of Mending` + `Soul Warding`), added `disc_pve` (`31/20/0`) & `disc_pvp` (`26/25/0`); wired `H10`/`H11`/`H12`/`A15`/`A25`.
    - **Warlock:** Fixed `aff_44_7_lvl` (`Malevolence 3`), added `aff_raid` (`36/15/0` DS+Wrack) & `destro_pve` (`5/15/31`), upgraded `demo_pve` (`5/31/15` Pact+Ruin) & `destro_pvp` (`3/12/36` Molten Skin); wired `H18`/`A05`/`A06`/`H20`.
    - **Hunter:** Fixed `hunt_pvp` (`0/27/24` MM/Surv Heavy Burst, removed `Killer Instinct`) & `mm_pve` (`5/31/15` `Deadly Aspects 5/5`), added `surv_pve` (`0/20/31` Pet-Weave S-Tier Raid); wired `H05`/`H06`/`A13`/`A23`.
    - **Shaman:** Added true `ele_pvp` (`30/0/21` Ele/NS Burst w/ `Earthbound` + `Tidal Mastery 5/5`), fixed `ele_pve` (`Tidal Mastery 5/5`) & `resto_pve` (`Healing Way 3/3 -> Riptide`), replaced `Elemental Mastery` with `Lightning Mastery`; wired `H13`/`A17`.
    - **Druid:** Fixed `druid_pvp` (`0/20/31` Legal Hybrid FC w/ `Naturalist 5/5 -> NS`, `Bloom 1`, `Wild Growth 1`), `feral_lvl` (`Naturalist 5/5` = `+10%` physical dmg), `druid_resto_pve` (`Bloom` + `Wild Growth` + `Moon and Stars 2`), `bal_pve` (`Moon and Stars` Row 2 max 2), added `feral_pvp` (`0/30/21`) & `bal_pvp` (`30/0/21`); wired `A07`/`A08`/`A09`/`A12`.
  - Purged all non-Forever bleed spells (`Molten Armor`, `Fel Armor`, `Soulshatter`, `Cyclone`, `Aspect of the Viper`, `Dispersion`, `Elemental Mastery`) from `GuideReferenceData.lua`.
- **All 9 Classes' Recalculated 17-Slot PvP BiS & `48/48` PDF Rebuild (`StatCapsUI.lua`, `agent/build_forever_guides.py`, `agent/dist`):**
  - Replaced hardcoded Shaman Insignia with live class + faction-specific PvP Insignias (`18834..18864`), removed Wands from Shamans/Druids (using `Totem of Urgency` `279249` / `Idol of Brutality` `23198` / Paladin `Libram of Law`), removed melee Neck (`19534`) & Cloak (`20073`) from Casters/Healers, fixed `Crimson Felt Hat` (`18720 -> 18727`) & `Magician's Cord` (`11662 -> 272393`), purged all 404 Onyxia T2 Helms (`16914`/`16921`/`16929`), and added complete 9-class single-line tips in `CLASS_FOREVER_TIPS`.
  - Rebuilt and visually verified all `48/48` 2-page PDF guides and `WOWEngine_IllusoryBias_Forever_1.60.1_Guides.zip` with `0` audit errors.

## 1.61.20 (2026-12-15 — Full Feature Release: Recalculated Warlock PvP Meta 31/9/11 Molten Skin & 30/21/0 SM/Soul Link, 17-Slot PvP BiS & ERR-087)

- **Recalculated WoW: Forever `1.60.1` Warlock PvP Builds (`TalentAdvisor.lua`, `GuideIndex.lua`, `GuideReferenceData.lua`):**
  - **`Affliction PvP -- 31/9/11 Molten Skin + Wrack + Shadowburn` (`aff_pvp`, `H18`):** Replaced `Improved Shadow Bolt 5/5` in Destruction with **`Destructive Reach 2/2 + Bane 3/5 -> Molten Skin 5/5 (+25% Stamina) -> Shadowburn 1/1`** (`51/51`, 7-tier gates verified; `19.17 EHP/Stam` under Forever `15 HP/Stam >20` scaling).
  - **`Warlock PvP -- SL / Nightfall 30/21/0 (SM + Soul Link + Pandemic + CoEx)` (`lock_pvp`, `A05`/`A11`):** Upgraded from `21/30/0` to **`30/21/0`** (`Affliction 30` through `Shadow Mastery 5/5` + `Demonology 21` through `Soul Link 1/1`, `Fel Domination 1/1`, `Master Summoner 2/2`, `21.56 EHP/Stam`, `11,691 EHP` with `Demon Armor` + `Soul Link`), keeping `Destruction PvP (0/20/31)` (`destro_pvp`, `A06`) intact.
- **Hotfix `ERR-087` — Forever `1.60.1` Suppression `+1%` Hit/Rank & `View Full Tree` Header-vs-Grid Sync (`TalentAdvisor.lua`, `GuideReferenceData.lua`):**
  - Fixed `SPEC_HIT_TALENTS.WARLOCK` `Suppression` from `perRank = 2` to verified Forever `1.60.1` **`perRank = 1`** (`+1%` Affliction Spell Hit per rank; `3/5` = exact `3%` PvP Hit cap, `5/5` = `5%` Affliction Hit).
  - Fixed `OpenFullTreePreview` / `RefreshFullTreePreview` / `fullTreeBtn:OnClick` to pass active `(build, grp)` explicitly and compute `summary.allocation` + `summary.sourceTag` strictly from the exact `build.order` plotted in the 7x4 grid so the header and tree grid can never drift out of sync.
- **Recalculated 17-Slot Warlock Lv 60 PvP BiS & Forever Reference Guides (`StatCapsUI.lua`, `agent/build_forever_guides.py`, `agent/dist`):**
  - Added full verified 17-slot `WARLOCK` Lv 60 PvP BiS overrides in `BuildPvPBracketSlotMap` (zero invented itemIDs) highlighting `Minor Speed` boots, `Nemesis Skullcap` (`16929`), `Dark Advisor's Pendant` (`18691`), `Sapphiron Drape` (`17078`), `Don Rodrigo's Band` (`21563`), `Tidal Charm` (`1404`) / `Eye of the Beast` (`13968`), `Tome of Shadow Force` (`19309`), and updated `CLASS_FOREVER_TIPS.WARLOCK`.
  - Rebuilt and visually verified all `48/48` 2-page PDF guides (`H18`, `A05`, `A11` updated) and the `WOWEngine_IllusoryBias_Forever_1.60.1_Guides.zip` archive with `0` audit errors.

## 1.61.19.11 (2026-12-15 — P0 Hotfix: ERR-086 Clean Stat Caps Layout + Clipped Scroll & Verified Warlock PvP Specs 31/9/11, 21/30/0, 0/20/31)

- **P0 Hotfix `ERR-086` — Crisp, Zero-Overlap `WOWEngine Stat Caps` UI (`StatCapsUI.lua`):**
  - Removed the 6-paragraph global patch-notes dump that overflowed directly on top of the `Top 3 BiS` header, `Mode: PvP` / `Full BiS` / `Auto` buttons, and Row #1; kept the Stat Caps body focused strictly on the active character's class/spec (`Plan Focus`, `Weapon`, `Priority`, `Hit/Expertise/Defense Caps`, `Unified Crit & Power`, and at most 1 single-line class tip).
  - Wrapped the Stat Caps body inside a strictly clipped `UIPanelScrollFrameTemplate` (`SetClipsChildren(true)` on both `bodyBox` & `bodyScroll`) inside `486x540` geometry terminating `10px` strictly above `bisBox` (`STATCAPS_BBOX: widgets=22, overflows=0, overlaps=0, gap_body_to_bis=10px`).
- **Hotfix `ERR-086` — Verified WoW: Forever `1.60.1` Warlock PvP Specs (`TalentAdvisor.lua`, `GuideIndex.lua`, `GuideReferenceData.lua`):**
  - Added dedicated **`Affliction PvP (31/9/11)`** (`aff_pvp`, Wrack + Shadowburn + `Suppression 3/5 (+6%)`), updated **`Warlock PvP -- SL / Nightfall (21/30/0)`** (`lock_pvp`, moving 1 pt from `Master Demonologist 4/5 -> 3/5` into `Siphon Life 1/1`), and added dedicated **`Destruction Warlock (0/20/31)`** (`destro_pvp`, Ruin + Shadowburn + Conflagrate + Bane of Havoc + Incinerate + Demonic Sacrifice).
  - Wired `pvpBuildId` cleanly inside `GuideIndex.lua` so `H18` Affliction PvP (`31/9/11`), `A05`/`A11` Demonology/SL Nightfall PvP (`21/30/0`), and `A06` Destruction (`0/20/31`) never collide on duplicate `20/31/0` builds, updated `Curse of Agony` -> **`Bane of Agony`** across Warlock reference macros, and verified all **34/34** `51/51` builds pass `weekly_talent_meta_audit.py --strict` with `0` errors.

## 1.61.19.10 (2026-12-14 — P0 Hotfix: ERR-085 Restore Vendor Recipe Alerts on Low-Level & Unscanned Characters Regardless of Level, Skill, or Rep)

- **P0 Hotfix `ERR-085` — Active-Character Vendor Recipe Alerts Never Suppressed by `"unscanned"`, Level, Skill, or Rep (`VendorRecipeAlert.lua`, `MapPins.lua`):**
  - Fixed BOTH `VRA:CheckUnitVendor` and `MapPins:AnalyzeVendorEntry` silently dropping unlearned vendor recipes when `VRA:GetCharRecipeStatus` returned `"unscanned"` on brand-new / low-level characters who had learned a profession at skill `1` but had not yet opened their TradeSkill window (affecting 12/18 characters in roster!).
  - Verified live via `VRA:IsConfirmedKnownOnActiveChar` (spell API + live item tooltip + cap unlock books) and guaranteed ALL unlearned matching-profession vendor recipes fire immediately **regardless of character level, current profession skill, or reputation standing** (trainers stay strictly gated by level & skill; vendors always alert so players can buy scrolls early!).
  - Added direct `GetSkillLineInfo` fallback in `VRA` `GetPlayerAllProfessions()`, reset vendor proximity/cooldown caches immediately when learning a brand-new profession on `SKILL_LINES_CHANGED`, and propagated `subzone` / `isFavorHub` / `repFaction` metadata cleanly into `vendorInfo` across all alert triggers.

## 1.61.19.09 (2026-12-14 — P0 Hotfix: ERR-084 Fix Live-Scanned Trainer minSkill=0 Causing Journeyman Fishing Alert at Skill 1/75)

- **P0 Hotfix `ERR-084` — Canonical Tier `minSkill` & `reqLevel` Enforcement Across All Trainers (`MapPins.lua`):**
  - Fixed live-scanned uncataloged profession trainers (such as **`Uthan Stillwater`** in Mulgore) stamping `minSkill = 0` onto inferred `Journeyman` / `Expert` / `Artisan` tier entries in `MapPins:BuildEntries()`, which caused `Trainer Nearby` to falsely alert `Fishing Journeyman -- Trainable now! (Skill 1/75 -> cap 150)`.
  - Added canonical `GetRequiredSkillForTier(profName, tierName)` (`Journeyman = 50`, `Expert = 125`, `Artisan = 200` / `225` for secondary quests) enforced unconditionally inside both `BuildEntries()` and `AnalyzeTrainerEntry()`, suppressed Book/Quest secondary `Expert`/`Artisan` tiers on regular trainers, honored `liveTrainerVerifiedZero` for tier alerts, and replaced Unicode em-dashes with clean ASCII `--` in trainer tier notes.

## 1.61.19.08 (2026-12-14 — Hotfix: ERR-083 Fix Premature Cooking Skill-1 Trainer Alert & Auto-Granted Starter Recipe Guard)

- **Hotfix `ERR-083` — Eliminated Premature Skill-1 `Trainer Nearby` False Positives (`MapPins.lua`):**
  - Added verified WoW: Forever `1.60.1.71139` `AUTO_GRANTED_STARTER_RECIPES` / `AUTO_GRANTED_STARTER_SPELLS` guards (`Charred Wolf Meat`, `Herb Baked Egg`, `Roasted Boar Meat`, `Basic Campfire`, `Rough Sharpening Stone`, `Runed Copper Rod`, `Enchant Bracer - Minor Health`, `Rough Blasting Powder`, `Linen Bandage`, `Light Armor Kit`, `Bolt of Linen Cloth`) so auto-granted Apprentice starter recipes can NEVER falsely fire a `Trainer Nearby` alert at skill `1` before the first real trainable recipe (e.g. `Spiced Wolf Meat` at Cooking `10`).
  - Hardened `ScanOpenTrainer()` `liveAvailCount` to strictly require `playerSkill >= reqSkill` and non-learned Apprentice unlocks, and refreshed `ScanOpenTrainer()` immediately on `SKILL_LINES_CHANGED` / `NEW_RECIPE_LEARNED` / `LEARNED_SPELL_IN_TAB` while `TrainerFrame` is open so learning `Apprentice Cooking` never races with stale pre-training scans.

## 1.61.19.07 (2026-12-14 — Hotfix: ERR-082 Fishing Tier Level Gate, Shen'dar Village Trainers & Map Pinning, and Trainer Nearby Auto-Close)

- **Hotfix `ERR-082` — Accurate WoW: Forever `1.60.1.71139` Profession Tier Character-Level Gates (`WaveTracker.lua`, `MapPins.lua`):**
  - Split **`Fishing`** out of `"secondary"` into its own verified tier-gate group (`Apprentice Lv 5`, **`Journeyman Lv 10`**, `Expert Lv 20`, `Artisan Lv 35`) while keeping `Cooking` & `First Aid` at `1 / 1 / 1 / 35`, `Gathering` at `1 / 1 / 10 / 25`, and `Crafting` at `5 / 10 / 20 / 35` across `TIER_META_BY_GROUP`, `PROF_GATE_RULES`, `BuildTrainerPinList`, and `MapPins:GetRequiredLevelForTier` — `Journeyman Fishing` unlocks will NEVER fire prematurely before Level 10!
- **Hotfix `ERR-082` — Complete Verified Shen'dar Village (`Zephras Isle 2521`) & Riverglades (`2548`) Trainers + Dedicated WOWEngine Map & Minimap Waypoint Pin (`WaveTracker.lua`, `MapPins.lua`):**
  - Upgraded all 12 verified `Zephras Isle` (`2521`) trainers with exact `npcID`s, coordinates, and full tiers — including **`Fenn Fairweather` (`251992`, `45.0, 48.4`, Apprentice + Journeyman Fishing)**, `Zerril Softbreeze` (`251905`, App+Jrn Cooking), `Naleeia Tattermend` (`257018`, App+Jrn First Aid), `Taleen Shimmerthread` (`251991`, App+Jrn Tailoring), new **`Halassa Fernbreeze`** (`257021`, App+Jrn+Exp+Art Herbalism), `Messana Crestwind` (`257022`, Mining 1-300), `Mendalass Tattermend` (`257024`, Skinning 1-300), and fixed `Gorg` (`256655`, Riverglades `58.7, 44.7`) to `Horde`.
  - Updated `FindVerifiedTrainerForGate` to prefer a verified trainer in the player's **current zone** first (e.g. `Fenn Fairweather` right in Shen'dar Village instead of `Krix` in Riverglades).
  - Added dedicated **`MP:SetActiveWaypointPin`** rendering a high-visibility WorldMap + Minimap waypoint pin (with rim clamping & right-click clear) EVEN on custom Forever maps (`2521`/`2548`) or when regular pin toggles are OFF, verified `C_Map.HasUserWaypoint()`, auto-focused open `WorldMapFrame` onto the pinned map, and added clear `[Different Zone — Open World Map to <Zone>]` guidance for cross-zone pins.
- **Hotfix `ERR-082` — `Trainer Nearby` Live Shrink & Instant Auto-Close After Training Last Recipe (`MapPins.lua`):**
  - Added `MP:SyncVisibleTrainerAlert` & `MP:ReevaluateActiveTrainerAlerts`, registered `TRAINER_CLOSED` & `LEARNED_SPELL_IN_TAB`, handled `GetNumTrainerServices() == 0` when Blizzard's `"Available Only"` filter hides learned recipes, and prevented static `PM.TRAINER_RECIPES` from re-injecting recipes already marked `"used"`/`"unavailable"` at an open trainer — so `Trainer Nearby` shrinks live as you train and auto-closes the instant `0` trainable recipes remain!

## 1.61.19.06 (2026-12-14 — P0 Hotfix: ERR-081 Mirrored ForeverPort v1.0.4.02 & ForeverBarker v1.1.0.03 Passive Trade Gold Verification)

- **P0 Hotfix `ERR-081` — Mirrored `ForeverPort v1.0.4.02` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`) & `ForeverBarker v1.1.0.03` (`Modules/WOWEngine_ForeverBarker/ForeverBarkerCore.lua`):**
  - Eliminated the `TRADE_CLOSED` zero-wipe race by locking `playerCopper` / `targetCopper` snapshots on `TRADE_ACCEPT_UPDATE(1, 1)` (supporting `1`/`true`) and immediately flagging `tradeState.closed = true` on `TRADE_CLOSED` so post-close zero resets never wipe captured copper before `UI_INFO_MESSAGE("Trade complete.")` fires.
  - Registered `TRADE_PLAYER_ITEM_CHANGED` & `TRADE_TARGET_ITEM_CHANGED`, resolved full space-separated partner names via `UnitFullName("NPC")` / `UnitName("NPC")` / `TradeFrameRecipientNameText` / `target`, checked both `arg2` & `arg1` on `UI_INFO_MESSAGE`, and added a guarded `0.35s` `TRADE_CLOSED` fallback commit preventing double-counting.
  - Added a **300-second `recentInteractions` post-arrival / post-order matching window** + manual-accept host/crafter recovery + live directory matching so BOTH buyer/traveler (`goldSpentCopper` + `topSpenders`) and host/crafter (`goldEarnedCopper` + `topEarners`) stats record verified gold trades immediately, and tightened `ForeverPort`'s `autoThankLeave` strictly to `FREE` / `AFK-FREE` rides so `TIP`/`FIXED` trades never auto-leave prematurely.
  - Verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.19.06`**, **`ForeverPort v1.0.4.02`**, **`ForeverBarker v1.1.0.03`**, **`Snuggies v1.0.15.03`**, and **`ForeverWaves v1.0.4`**.

## 1.61.19.05 (2026-12-14 — Hotfix: ERR-080 Fix Horde Aza'bek Showing Alliance Reputation Faction & VendorRecipeAlert Button Overlap)

- **Hotfix `ERR-080` — Strict Faction-Scoped Reputation Resolution on Merchant's Favor & Mirror Vendors (`VendorRecipeAlert.lua`):**
  - Stamped explicit `repFaction = "Durotar Supply and Logistics"` on all 7 Horde Merchant's Favor vendors (including `Aza'bek` `248198`, The Barrens `49.6, 29.4`) and `repFaction = "Azeroth Commerce Authority"` on all 7 Alliance Merchant's Favor vendors, and always stamped `copy.repFaction` in `BuildFactionFavorRecipes`.
  - Built faction-scoped static metadata lookup tables (`VRA.RECIPE_META_BY_FACTION_ITEM_ID`, `VRA.RECIPE_META_BY_FACTION_KEY`) plus `ResolveEffectivePlayerSide` and `NormalizeFactionRepForSide` inside `VRA:ResolveRecipeReputationRequirement` so Horde vendors/characters can NEVER inherit Alliance's `Azeroth Commerce Authority` (nor Alliance inherit `Durotar Supply and Logistics`) even when live `MERCHANT_SHOW` sightings fall back to shared catalog IDs.
- **Hotfix `ERR-080` — Zero-Overlap Clipped `WOWEngineVendorRecipeAlertFrame` Layout (`VendorRecipeAlert.lua`):**
  - Expanded the Unlearned Recipes alert popup to **`512x222`**, wrapped the scrollable recipe list inside a dual-themed, strictly clipped `listBox` + `scroll` container (`SetClipsChildren(true)`) terminating `10px` strictly above the bottom button bar (`Pin Vendor`, `Recipe Matrix`, `Mute...`), reset vertical scroll to top when switching alerts, and shortened reputation badges (`[<icon> <Faction> - <Standing> (have <Current>)]`, native Blizzard ReadyCheck check/X textures, zero tofu boxes) — verified `overlaps=0, overflows=0`.

## 1.61.19.04 (2026-12-14 — P0 Hotfix: ERR-079 Fix Master Profession Completionism Matrix 0/0 Rollup Crash & UnknownRealm Header)

- **P0 Hotfix `ERR-079` — Fixed `BuildMasterCatalogByProfession` Nil-Call Crash & Matrix Filter Crashes (`ProfessionMatrices.lua`):**
  - Removed 3 corrupted duplicate `PM.CAMP_RECIPES` blocks that had been inserted above `local function addRec` inside `BuildMasterCatalogByProfession` (causing `attempt to call global 'addRec' (a nil value)` swallowed by `pcall`, which returned an empty `{}` catalog and made every profession row display `0 tracked (V:0 T:0 Q:0 D:0 B:0)` / `0% (0/0)`!) and inside the Trainer & Quest Matrix and Reputation Matrix `Profession` filter `OnClick` handlers.
  - Fixed undefined `fac` -> `playerFaction` in the real `#7` Camp merge block and added first-class `C:%d` (Camp) source counts across `byProf[p].counts`, `Across Roster` overview rows, tooltips, and per-character drill breakdowns.
  - Made `Across Roster` progress bar labels reflect the active filter cleanly (`Show: All` -> `%d%% (%d/%d)`, `Show: Missing` -> `%d miss (%d%%)`, `Show: Learned` -> `%d learned (%d%%)`) while ALWAYS preserving real source-filtered catalog denominators.
- **Fixed `UnknownRealm` Display Across All 8 Matrix Subtitles (`Core.lua`, `ProfessionMatrices.lua`):**
  - Enhanced `NS:GetContextKeys()` with `GetNormalizedRealmName()` / `GetCVar("realmName")` fallbacks (preserving SavedVariables key compatibility) and added `NS:GetDisplayRealmName(realm)` mapping empty/`UnknownRealm` megarealm strings cleanly to **`WoW: Forever`** across all 8 Profession Matrices subtitles.

## 1.61.19.03 (2026-12-14 — Hotfix: ERR-078 Dedicated Camp Features & Blueprints Matrix Window)

- **Hotfix `ERR-078` — Dedicated Camp Features & Blueprints Matrix (`ProfessionMatrices.lua`, `UI.lua`):**
  - Built a dedicated, unmistakable **`WOWEngineCampMatrixFrame`** (`WOWEngine -- Camp Features & Blueprints Matrix (41 Forever 1.60.1)`) so clicking **`Open Camp`** in Matrices Hub or running **`/he camp`** opens directly into the dedicated Camp Features & Blueprints Matrix instead of the Master Profession Completionist Matrix (also redirected legacy `OpenMasterMatrix("camp")` calls to `OpenCampMatrix()` cleanly!).
  - Displays all **41 verified WoW: Forever `1.60.1` Camp Features & Dungeon Blueprints** (`PM.CAMP_RECIPES`) with **Tier** (`All | T1 Trainer | T2 Dungeon | T3 Endgame`), **Status** (`All | Missing | Learned`), **Character** (`All Roster` + per-character cycle), **Profession** (`All (12) | Learned Profs` + individual professions), and live **Search** filters, per-character hover breakdown, verified zone/coords with 1-click **Pin** (Map Pin + TomTom), mutual-exclusion registration in `NS:CloseOtherMatrices`, and dual-theme support.

## 1.61.19.02 (2026-12-14 — Hotfix: ERR-077 Mirrored ForeverPort v1.0.4.01 Host Beacon Pill Single-Line Lock & Auto-Fit Width)

- **Hotfix `ERR-077` — Mirrored `ForeverPort v1.0.4.01` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `ForeverPortUI.lua`):**
  - Locked `ForeverPortHostBeaconPill` `line1` & `line2` to strict single-line rendering (`SetWordWrap(false)`, `SetMaxLines(1)`), expanded pill height to `42px`, added dynamic auto-fit width (`264px`–`360px`) + `PAUSED_FLYING` / `PAUSED_DEAD` states so long Inn names and transit messages never wrap onto a 3rd line or clip the bottom border.
  - Verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.19.02`**, **`ForeverPort v1.0.4.01`**, **`Snuggies v1.0.15.03`**, **`ForeverBarker v1.1.0.02`**, and **`ForeverWaves v1.0.4`**.

## 1.61.19.01 (2026-12-14 — Hotfix: ERR-076 Barbecued Buzzard Wing Trainer-Specific on Slagg, Alliance Narj Deepslice Parity & Soothing Turtle Bisque SpellID Fix)

- **Hotfix `ERR-076` — Trainer-Specific Cooking Recipe Support & `Barbecued Buzzard Wing` (`ProfessionMatrices.lua`, `WaveTracker.lua`, `MapPins.lua`, `VendorRecipeAlert.lua`):**
  - Added **`Barbecued Buzzard Wing`** (`spellID = 4094`, `itemID = 4609`, Cooking `175`, Expert) as a first-class **Horde trainer-specific Cooking recipe** bound strictly to **Slagg (`npcID = 2818`, Hammerfall, Arathi Highlands `74.0, 33.8`)** across `PM.TRAINER_RECIPES`, **Trainer & Quest Matrix** (`Trainer (Specific)`), **Master Profession Completionist Matrix**, `WT.FOREVER_ZONE_TRAINERS`, and `MapPins` (strictly scoped so `Barbecued Buzzard Wing` pins/alerts ONLY at Slagg and Slagg never alerts generic Cooking tiers or recipes).
  - Added **100% Alliance Arathi Highlands parity** in `VendorRecipeAlert.lua`: **`Narj Deepslice` (`npcID = 2814`, Refuge Pointe `45.6, 47.4`)** selling `Recipe: Barbecued Buzzard Wing` (`itemID = 4609`, `spellID = 4094`, Cooking `175`, BoP).
  - Fixed critical **`spellID` collision** on **`Recipe: Soothing Turtle Bisque`** (`itemID = 3737`, Alliance & Horde entries in `ProfessionMatrices.lua`): corrected `spellID = 4094` -> **`3400`** so `Soothing Turtle Bisque` and `Barbecued Buzzard Wing` (`4094`) never falsely mark each other as learned.

## 1.61.19 (2026-12-14 — Full Feature Release: ForeverPort v1.0.4 Interactive 4-Step First-Time Host & Portal Seller Walkthrough)

- **Upgraded Embedded `WOWEngine_ForeverPort` to `ForeverPort v1.0.4` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `ForeverPortUI.lua`):**
  - Added interactive **4-Step First-Time Host & Portal Seller Walkthrough** (`ForeverPortWalkthroughFrame`, `HIGH` strata, `SetToplevel(true)`, auto-opens once on first `ForeverPort` or `LFG` embed open outside combat/death): **Step 1** Welcome & Interactive Role Quick-Pick (`Friend of Mage` / `Arcane Host`), **Step 2** How to Host an Official Inn with live current-Inn readiness, **Step 3** How to Sell Mage City Portals with live detected Capital Portals & `Rune of Portals` (`17032`) bag count, and **Step 4** Safety, AFK Goodwill Stats & 1-click `Open Host & Settings` / context-aware `Start Hosting Now` / `Finish`.
  - Added **`? Guide`** primary tab button, **`How to Host / Sell Guide`** button in `Host & Settings`, **`/fp guide`** / **`/fp walkthrough`** commands, and `ForeverPort Host Guide` in `IllusoryBiasHub` quick menu (`overlaps=0, overflows=0` across `119` audited widgets in all 7 panels).
  - Verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.19`**, **`ForeverPort v1.0.4`**, **`Snuggies v1.0.15.03`**, **`ForeverBarker v1.1.0.02`**, and **`ForeverWaves v1.0.4`**.

## 1.61.18 (2026-12-14 — Full Feature Release: ForeverPort v1.0.3 Toggleable Inn / Capital Host Prompt Toast)

- **Upgraded Embedded `WOWEngine_ForeverPort` to `ForeverPort v1.0.3` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `ForeverPortUI.lua`):**
  - Added toggleable **Inn / Capital Host Prompt Toast** (`settings.promptHostOnInnEnter = true`, checkbox in `Host & Settings`, `/fp prompt`): entering an Official Inn or Capital City while grounded, resting, out of combat, and not hosting shows a themed `ForeverPortHostPromptToast` (`HIGH` strata, `SetToplevel(true)`) with **`Host Now`**, **`Not Now`** (15m per-inn debounce), and **`Turn Off`** — strictly respecting `IsBlockedInTransit()` and auto-hiding when leaving, starting hosting, boarding a flight path, or dying.
  - Expanded `ForeverPortMainFrame` (`548px` -> `574px`, `overlaps=0, overflows=0` across `100` audited widgets) and verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.18`**, **`ForeverPort v1.0.3`**, **`Snuggies v1.0.15.03`**, **`ForeverBarker v1.1.0.02`**, and **`ForeverWaves v1.0.4`**.

## 1.61.17.04 (2026-12-14 — Hotfix: ERR-075 Mirrored Snuggies v1.0.15.03 Host Purple Diamond Drop-Off)

- **Hotfix `ERR-075` — Mirrored `Snuggies v1.0.15.03` (`Modules/WOWEngine_Snuggies/Snuggies.lua`):**
  - Fixed Host Purple Diamond (`{rt3}`) staying stuck after hosting finishes across `SyncHostDiamondMarker()`, `ToggleHostMode()`, party disband, and 5-minute `ArmBagDown` expiry; added `WithClearDiamondMacro()` on Host Wrap-Up / Farewell secure buttons plus live `GetRaidTargetIndex("player") == 3` detection, combat-safe `PLAYER_REGEN_ENABLED` deferral, and automatic dismissal on `RAID_TARGET_UPDATE` (`0` direct `SetRaidTarget()` calls, 100% Blizzard TOS & `ERR-065` safe).
  - Verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.17.04`**, **`Snuggies v1.0.15.03`**, **`ForeverPort v1.0.2.03`**, **`ForeverBarker v1.1.0.02`**, and **`ForeverWaves v1.0.4`**.

## 1.61.17.03 (2026-12-14 — Hotfix: ERR-074 Enforce 2-Primary-Profession Cap Guard on Trainer Nearby Alerts)

- **Hotfix `ERR-074` — Strict 2-Primary-Profession Cap Guard on `Trainer Nearby` & `TRAINER_SHOW` Scans (`MapPins.lua`):**
  - Fixed false-positive `Trainer Nearby` alerts suggesting unlearnable `Apprentice <PrimaryProfession>` training (e.g., `Apprentice Blacksmith` at Gur'dok in Riverglades) when a character already has `2/2` Primary Professions learned.
  - Hardened `GetPlayerPrimaryCountSafe()` and `GetPlayerAllProfessionsSafe()` across `C.GetPlayerProfessions()`, `GetProfessions()`, and `GetSkillLineInfo()` strictly counting only the 9 Primary Professions (`Alchemy`, `Blacksmithing`, `Enchanting`, `Engineering`, `Herbalism`, `Leatherworking`, `Mining`, `Skinning`, `Tailoring` — never counting Secondary Professions `Cooking`, `First Aid`, or `Fishing` toward the 2-primary cap).
  - Added `InferProfessionFromServiceName()` and `IsApprenticeProfServiceName()` across BOTH `MP:ScanOpenTrainer()` and `MP:AnalyzeTrainerEntry()` so Apprentice unlocks & skills for unlearned Primary Professions are suppressed whenever `primaryCount >= 2` (both on live visits and existing cached trainer scans), while continuing to alert cleanly for known-profession tiers/recipes, Secondary Professions, and Class/Weapon/Riding trainers.

## 1.61.17.02 (2026-12-14 — Emergency Hotfix: ERR-073 Preserve Full Space-Separated WoW: Forever wireName on Whispers/Invites)

- **Emergency P0 Hotfix `ERR-073` — Mirrored `ForeverPort v1.0.2.03` & `ForeverBarker v1.1.0.02` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `Modules/WOWEngine_ForeverBarker/ForeverBarkerCore.lua`, `ForeverBarkerUI.lua`):**
  - Fixed `No player named '<FirstWord>' is currently playing.` on two-word WoW: Forever character names by updating `ParseNameParts()` / `NormalizeName()` to strip ONLY `-Realm` while preserving full space-separated character names (`wireName`, e.g. `"Blood Moon"`) across `SendChatMessage`, `SendAddonMessage`, `InviteUnit`, `/targetexact`, `RequestPort`, `RequestPortal`, `RequestCraft`, `BOOKREQ`/`BOOKCHUNK`, handshakes, trades, and ratings.
  - Keyed remote directory entries by `wireName:lower()` with a compact `UnitGUID("player")` tag for collision-free self-echo deduplication while cleanly separating visual display (`GetDisplayName`) from network routing (`wireName`).
  - Verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.17.02`**, **`ForeverPort v1.0.2.03`**, **`ForeverBarker v1.1.0.02`**, **`Snuggies v1.0.15.02`**, and **`ForeverWaves v1.0.4`**.

## 1.61.17.01 (2026-12-14 — Hotfix: ERR-072 Flight-Path Hosting Pause & Native Blizzard LFG Side Tabs)

- **Hotfix `ERR-072` — Mirrored `ForeverPort v1.0.2.02` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `ForeverPortUI.lua`):**
  - Added strict `IsBlockedInTransit()` guard (`UnitOnTaxi`, `IsFlying`, `UnitIsDeadOrGhost`) wired to `PLAYER_CONTROL_LOST` / `PLAYER_CONTROL_GAINED` so boarding a flight path immediately pauses Hosting (`PAUSED (On Flight Path)`, offline beacon, Auto-Accept disabled) and flying over an Official Inn can NEVER trigger Hosting until grounded and resting inside an Inn.
- **Native Blizzard LFG Side Tab Parity (`rev = 2`) — Mirrored `ForeverPort v1.0.2.02` & `ForeverBarker v1.1.0.01` (`Modules/WOWEngine_ForeverPort/`, `Modules/WOWEngine_ForeverBarker/`):**
  - Upgraded shared `_G.IllusoryBiasLFGSideTabs` (`rev = 2`) to clone Blizzard's exact native right-edge LFG side-tab dimensions, dark beveled frame art, scaled `0.72x` cropped icons, `ButtonHilight-Square` hover highlights, bright golden-yellow active glow, and zero-taint `HookScript("OnClick")` seamless switching across all native LFG tabs (`overlaps = 0`).
  - Verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.17.01`**, **`ForeverPort v1.0.2.02`**, **`ForeverBarker v1.1.0.01`**, **`Snuggies v1.0.15.02`**, and **`ForeverWaves v1.0.4`**.

## 1.61.17 (2026-12-14 — Full Feature Release: ForeverBarker v1.1.0 Lockpicking & Multi-Facet Filters + ForeverPort v1.0.2.01 ERR-071 Layout Fix)

- **Upgraded Embedded `WOWEngine_ForeverBarker` to `ForeverBarker v1.1.0` (`Modules/WOWEngine_ForeverBarker/`):**
  - **First-Class Lockpicking (`1-300` Live Skill + Lockbox Tiers + Dungeon Doors):** Passively reads Rogue Lockpicking skill, broadcasts `lpSkill`, `lockpickDoors`, and `boxesPicked`, adds `Lockpicking` service pill + Lockbox Skill Tier Sub-Filter (`Any | 70+ | 125+ | 175+ | 225+ | 250+ | 300`), and adds **1-Click `Match My Bags`** (`/fb bags`, zero loot lag!) to scan locked lockboxes/chests and pre-fill whisper requests with exact box name & skill requirement.
  - **Stackable Multi-Facet Buyer Filters & Analytics:** 10 Service Categories (`All | Enchants | Lockpicking | Cooldowns | Alchemy | Smithing | Tailoring | LW | Eng | Cooking`), composable toggles (`My City Only`, `Free/Tips`, `4+ Stars`, `Auto-Accept`), clickable ASC/DESC sortable headers (`[^]`/`[v]`), canonical single-name dedupe + `Show Full / 2nd Name` (`/fb fullname`), Local Private Ignore manager, and **`Top Lockpickers`** Top-100 analytics tab.
- **Upgraded Embedded `WOWEngine_ForeverPort` to `ForeverPort v1.0.2.01` (`ERR-071`, `Modules/WOWEngine_ForeverPort/`):**
  - Fixed `ERR-071` widget overlap in `Host & Settings` (expanded `ForeverPortMainFrame` `498px` -> `548px` with clean `TOPLEFT` anchoring for Local Private Ignore controls).
  - Verified mathematically via 2D bounding-box audit across all ForeverPort & ForeverBarker panels (`0` overlapping widgets / `0` overflows) and **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.17`**, **`ForeverBarker v1.1.0`**, **`ForeverPort v1.0.2.01`**, **`Snuggies v1.0.15.02`**, and **`ForeverWaves v1.0.4`**.

## 1.61.16 (2026-12-14 — Full Feature Release: ForeverPort v1.0.2 AFK-Free Hosting, Live AFK Tracking & Wild Goodwill Stats)

- **Upgraded Embedded `WOWEngine_ForeverPort` to `ForeverPort v1.0.2` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `ForeverPortUI.lua`, `ForeverPortStatsUI.lua`)**:
  - **AFK-Free Hosting & Live AFK Tracking:** Automatically tracks live host AFK state so players looking for a Scroll of Liminal Passage or City Portal can instantly see active, responsive hosts and filter out AFK hosts across both the Full ForeverPort Directory and the Group Finder LFG Embed panel.
  - **Wild Goodwill Stats & Top-100 Leaderboards:** Expanded `ForeverPortStatsUI.lua` with goodwill/free-port community metrics alongside live peer-synced Top-100 Portal & Inn Host leaderboards.
  - Verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.16`**, **`ForeverPort v1.0.2`**, **`Snuggies v1.0.15.02`**, **`ForeverWaves v1.0.4`**, and **`ForeverBarker v1.0.0`**.
- **Packaging Hygiene (`.pkgmeta`)**:
  - Added `docs` / `docs/*` to `.pkgmeta` `ignore:` so non-addon planning documentation never enters CurseForge release ZIPs.

## 1.61.15.04 (2026-12-14 — Hotfix: ERR-070 Mirrored ForeverPort v1.0.1.02 Sortable Headers & Single/Full Name Dedupe)

- **Hotfix `ERR-070` — Mirrored `ForeverPort v1.0.1.02` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `ForeverPortUI.lua`)**:
  - Added clickable **ASC/DESC sortable column headers** in both the Full ForeverPort Directory window and the Group Finder LFG Embed panel.
  - Fixed canonical single-name vs. two-word/full-name character deduplication (`ERR-070`) and added the **`Show Full / 2nd Name`** display preference (`/fp fullname`).
  - Verified **21/21 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.15.04`**, **`ForeverPort v1.0.1.02`**, **`Snuggies v1.0.15.02`**, **`ForeverWaves v1.0.4`**, and **`ForeverBarker v1.0.0`**.

## 1.61.15.03 (2026-12-14 — Hotfix: ERR-069 Color-Coded Reputation Badges with Native Check/X Icons & Verified 1.60.1 Standings)

- **Hotfix `ERR-069` — Color-Coded Reputation Standing Badges Across Vendor Alerts, Recipe Matrix & Map Pins (`VendorRecipeAlert.lua`, `MapPins.lua`)**:
  - Added live player reputation evaluation (`VRA:GetPlayerFactionStanding`, `VRA:ResolveRecipeReputationRequirement`, `VRA:FormatRecipeReputationBadge`) using safe WoW: Forever `16001` `C_Reputation` / Classic `GetFactionInfo` APIs with automatic `UPDATE_FACTION` refresh and lightweight per-character caching for alt lookups in the Vendor Recipe Matrix.
  - Rendered clear color-coded reputation badges using native Blizzard ReadyCheck icons (zero Unicode tofu boxes!): **Green + Checkmark** (`|TInterface\RaidFrame\ReadyCheck-Ready:13:13|t`) when standing is met, **Red + X** (`|TInterface\RaidFrame\ReadyCheck-NotReady:13:13|t`) when not met — now displayed on the **3D Unlearned Recipes Alert Popup** (e.g., `Aza'bek` -> `Recipe: Wicked Smoothie` -> `Requires Durotar Supply and Logistics - Honored`), **Vendor Recipe Matrix tooltips**, and **World Map / Minimap vendor pin tooltips**.
  - Strictly skips non-reputation descriptive notes (`Limited Supply`, `Caravan Vendor`, `Rare Spawn`, `Instance Vendor`) so only real reputation gates display check/X badges; upgraded live `InspectMerchantSlotTooltip` to capture BOTH faction name and standing directly from `"Requires <Faction> - <Standing>"` lines on visit.
- **Verified WoW: Forever `1.60.1.71139` Reputation Standings Audit (`VendorRecipeAlert.lua`)**:
  - Propagated structured `repFaction` across all 14 Merchant's Favor Hub vendors (7 Horde `Durotar Supply and Logistics` + 7 Alliance `Azeroth Commerce Authority`, covering all `312/312` Favor recipes).
  - Wired all **48 verified `Vayn Moongaze` (`254151`, `Nightclaw Druids`, `factionID = 2758`)** standings (`32` `Friendly` + `16` `Honored`) and corrected **5 verified standing discrepancies** (`Lokhtos Darkbargainer` `17049` Honored, `17052` Revered, `17059` Honored; `Miranda Breechlock` `19446` Honored; `Mishta` `22773` Honored) while keeping unverified `Aisarra Nightmeadow` standings strictly `nil` for dynamic tooltip capture.

## 1.61.15.02 (2026-12-14 — Hotfix: ERR-068 Snuggies v1.0.15.02 Host Purple Diamond /tm Syntax & Secure Host Buttons)

- **Hotfix `ERR-068` — Mirrored `Snuggies v1.0.15.02` (`Modules/WOWEngine_Snuggies/Snuggies.lua`)**:
  - Fixed Host Purple Diamond (`{rt3}`) `/tm` macro syntax (eliminated unsupported `/tm [@player]` conditional syntax; `0` direct `SetRaidTarget()` calls so `ERR-065` stays 100% clean) and hardened Secure Host action buttons so hosts cleanly mark and clear their overhead Purple Diamond without Blizzard UI errors.
  - Verified **19/19 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.15.02`**, **`Snuggies v1.0.15.02`**, **`ForeverWaves v1.0.4`**, **`ForeverPort v1.0.1.01`**, and **`ForeverBarker v1.0.0`** (`CF 1874152`).

## 1.61.15.01 (2026-12-14 — Hotfix: ERR-067 ForeverPort v1.0.1.01 & ForeverBarker UI Polish, Font Glyphs, Self-Dedupe & Stacked LFG Tab)

- **Hotfix `ERR-067` — Mirrored `ForeverPort v1.0.1.01` & `ForeverBarker v1.0.0` (`Modules/WOWEngine_ForeverPort/`, `Modules/WOWEngine_ForeverBarker/`)**:
  - Replaced missing Unicode `★` glyphs (which rendered as tofu boxes in WoW's default font) with clean native WoW texture/ASCII star formatting across both ForeverPort and ForeverBarker UIs & Top-100 stats panels (`0` non-ASCII tofu code lines).
  - Fixed Row 4 checkbox overlap inside the Host & Settings panel.
  - Fixed self-duplicate character listings (`Name-Realm` vs `Name` key normalization) so the player never appears twice in their own live directory.
  - Fixed alphabetical load-order race so `ForeverBarker`'s Group Finder side-tab ALWAYS stacks cleanly below `ForeverPort`'s side-tab regardless of addon load order.
  - Verified **19/19 5-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.15.01`**, **`ForeverPort v1.0.1.01`**, **`ForeverBarker v1.0.0`**, **`Snuggies v1.0.15.01`**, and **`ForeverWaves v1.0.4`**.

## 1.61.15 (2026-12-14 — Classic Mage Portal Sellers in ForeverPort v1.0.1, New WOWEngine_ForeverBarker Crafter Market Sub-Addon & 5-Folder ZIP)

- **New 5th Prefixed Child Sub-Addon `WOWEngine_ForeverBarker` (`Modules/WOWEngine_ForeverBarker/`, `.pkgmeta`, `WOWEngine.toc`)**:
  - Packaged cleanly via BigWigsMods `.pkgmeta` `move-folders:` into **5 zero-collision top-level folders** (`WOWEngine`, `WOWEngine_ForeverBarker`, `WOWEngine_ForeverPort`, `WOWEngine_Snuggies`, `WOWEngine_Waves`) with `## Group: WOWEngine`, `## Category: Professions`, custom `128×128` 32-bit RGBA `Media/ForeverBarker-Icon.tga`, thin metatable `Bridge.lua`, and automatic zero-conflict yielding whenever standalone **`ForeverBarker`** is installed.
  - Mirrored **`ForeverBarker v1.0.0`** byte-for-byte (`ForeverBarkerData.lua`, `ForeverBarkerCore.lua`, `ForeverBarkerUI.lua`, `ForeverBarkerStatsUI.lua`, `Media/ForeverBarker-Icon.tga`): live Crafter & Profession Services directory, searchable recipe books, stacked Group Finder side-tab strictly below ForeverPort with mutual-yield LFG embed, draggable Barker Beacon Pill, 5-star ratings, and Top-100 Crafter Leaderboards.
- **Upgraded Embedded `WOWEngine_ForeverPort` to `ForeverPort v1.0.1` (`Modules/WOWEngine_ForeverPort/`)**:
  - Mirrored **`ForeverPort v1.0.1`** (`ForeverPortCore.lua`, `ForeverPortUI.lua`, `ForeverPortStatsUI.lua`) adding **Classic Mage Portal Sellers** (faction-specific City Portals, hardware-secure cast buttons, portal-specific rates & Top-100 Portal Seller stats).
- **8th Native `+` Expandable Settings Subcategory, Module-Aware Quick Menu & Dynamic Matrices Hub (`SettingsPanel.lua`, `UI.lua`)**:
  - Added **`ForeverBarker Crafter Market`** under **Options -> AddOns -> `+ WOWEngine`** showing live Standalone vs. Embedded vs. Disabled status + live Barker Beacon status + quick launch buttons (**Open Crafter Market**, **Top-100 Crafters**, **Toggle Barker Mode**).
  - Wired dynamic **`ForeverBarker Market`** section into the 2-column Quick Menu, **`ForeverBarker Crafter & Services Market`** card (`order = 89`) into **Matrices Hub**, and **`/he barker`** (`/he barker stats`, `/he barker bark`) slash commands — verified **19/19 5-repo SHA-256 parity (`MATCH=True`)**!

## 1.61.14.02 (2026-12-14 — Hotfix: ERR-066 Quick Menu Recursion Fix, Zero-Overlap LFG Embed & On-Screen Host Beacon Pill)

- **P0 Hotfix `ERR-066` — Mirrored `ForeverPort v1.0.0.01` (`Modules/WOWEngine_ForeverPort/ForeverPortCore.lua`, `ForeverPortUI.lua`)**:
  - Eliminated `[WOWEngine] Quick Menu error: error in error handling` C-stack overflow caused by mutual recursion between `FP:UpdateCurrentInn()` and `FP:StartHosting()` when `autoHostInInn` was enabled inside an official Inn (added `_updatingInn`, `_startingHost`, `skipAutoHost`, and `_notifyDepth` re-entrancy guards).
  - Upgraded the Group Finder integration with dynamic zero-overlap side-tab placement strictly below Blizzard's bottom-most native LFG tab (`y = -162` fallback) AND direct zero-taint in-frame `ForeverPortLFGEmbedPanel` anchored cleanly inside `LFGListingFrame.Inset` / `LFGBrowseFrame.Inset`.
  - Added the draggable On-Screen Live Host Status Beacon Pill (`ForeverPortHostBeaconPill`, `HIGH` strata, persisted `beaconPos`, Green/Cyan active vs Amber paused indicator, Left-Click Network / Right-Click Stop Hosting, Settings checkbox + `/fp beacon`).
  - Verified **13/13 cross-repo SHA-256 parity (`MATCH=True`)** across **`WOWEngine v1.61.14.02`**, **`ForeverPort v1.0.0.01`** (`CF 1874018`), **`Snuggies v1.0.15.01`**, and **`ForeverWaves v1.0.4`**.

## 1.61.14.01 (2026-12-14 — Hotfix: ERR-065 Eliminated WOWEngine_Snuggies ADDON_ACTION_BLOCKED on Host Placement)

- **P0 Hotfix `ERR-065` — Mirrored `Snuggies v1.0.15.01` (`Modules/WOWEngine_Snuggies/Snuggies.lua`)**:
  - Eliminated ALL direct addon Lua `SetRaidTarget()` calls (`0` hits) that triggered Blizzard's `ADDON_ACTION_BLOCKED` popup on WoW: Forever (`Interface 16001` / 12.0 engine) when placing a Cozy Sleeping Bag as Host.
  - Migrated Host Purple Diamond (`{rt3}`) to native hardware-secure `/tm [@player] 3` macrotext inside `SecureActionButtonTemplate` (gated on party leader/assist, out of combat, and not already marked) plus a 1-click hardware-secure `Clear Diamond (/tm 0)` cue on bag exit and deferred parent toast `Hide()` out of synchronous `PostClick` callbacks.
  - Verified **13/13 cross-repo SHA-256 parity (`MATCH=True`)** with **`Snuggies v1.0.15.01`**, **`ForeverWaves v1.0.4`**, and **`ForeverPort v1.0.0`**.

## 1.61.14 (2026-12-13 — Embedded WOWEngine_ForeverPort Inn Network Sub-Addon, 7th + Settings Subcategory & 4-Repo SHA-256 Parity)

- **New Prefixed Child Sub-Addon `WOWEngine_ForeverPort` (`Modules/WOWEngine_ForeverPort/`, `.pkgmeta`, `WOWEngine.toc`)**:
  - Packaged cleanly via BigWigsMods `.pkgmeta` `move-folders:` into **4 zero-collision top-level folders** (`WOWEngine`, `WOWEngine_Snuggies`, `WOWEngine_Waves`, `WOWEngine_ForeverPort`) with `## Group: WOWEngine`, `## Category: Map & Minimap`, custom `128×128` 32-bit RGBA `Media/ForeverPort-Icon.tga`, thin metatable `Bridge.lua`, and automatic zero-conflict yielding whenever standalone **`ForeverPort`** is installed.
  - Mirrored **`ForeverPort v1.0.0`** byte-for-byte (`ForeverPortInns.lua`, `ForeverPortCore.lua`, `ForeverPortUI.lua`, `ForeverPortStatsUI.lua`, `Media/ForeverPort-Icon.tga`, and `IllusoryBiasHub.lua` — 100% SHA-256 identical across all 4 repos!): live Inn/City `Scroll of Liminal Passage` (`213548`) Mage Network, Group Finder side-tab, hidden faction addon channel, verified nonce handshake, 1-click hardware `SecureActionButtonTemplate` scroll cast, 5-star ratings, and Peer-Synced Top-100 Leaderboards.
- **7th Native `+` Expandable Settings Subcategory & Module-Aware Quick Menu / Matrices Hub (`SettingsPanel.lua`, `UI.lua`)**:
  - Added **`ForeverPort Inn Network`** under **Options -> AddOns -> `+ WOWEngine`** showing live Standalone vs. Embedded (`WOWEngine_ForeverPort`) vs. Disabled status, live Host Beacon indicator, and quick launch buttons (**Open Mage Network**, **Top-100 Stats**, **Toggle Inn Host**).
  - Wired dynamic `ForeverPort Inn Network` section into the 2-column Quick Menu (`Mage Inn Network`, `ForeverPort Top-100 Stats`, `Toggle Inn Host Mode`), `ForeverPort Inn Network & Top-100 Stats` card into **Matrices Hub**, and **`/he port`** (`/he port stats`, `/he port host`) slash commands — all auto-hiding cleanly if `WOWEngine_ForeverPort` is unchecked in the AddOn List.

## 1.61.13 (2026-12-13 — P0 Mob/Container Loot-Lag Scrub, 41 Verified Forever Camp Features & Snuggies v1.0.15 Parity)

- **P0 Performance Scrub — Eliminated Mob & Container Loot Lag Spikes (`Core.lua`, `VendorRecipeAlert.lua`, `MapPins.lua`, `PerformanceTracker.lua`, `BankSorter.lua`, `BagRouter.lua`, `MailRouter.lua`, `SleepingBagTracker.lua`)**:
  - **`VendorRecipeAlert.lua`:** Stopped the `1,142+` `C_Item.GetItemCount` bank-count loop from firing on every ordinary mob/container loot (`BAG_UPDATE_DELAYED`) — now runs ONLY on bank open or initial login seed, bumped bag recipe scan trailing debounce (`0.60s` -> `1.25s`), and added a lightweight owned-recipe fingerprint so `MapPins` is refreshed ONLY when owned recipes actually change.
  - **`MapPins.lua`:** Removed unconditional `MP.analysisCache = {}` + full 136-vendor World/Minimap pin rebuild on every `BAG_UPDATE_DELAYED` loot event, added `InCombatLockdown()` deferral (`PLAYER_REGEN_ENABLED` flush), and bumped trailing debounce (`0.35s` -> `0.60s`).
  - **`Core.lua`:** Decoupled `PLAYER_MONEY` from `PLAYER_ENTERING_WORLD` so looting copper no longer synchronously runs `Mutes:PruneExpired()` or `WaveTracker:OnLogin()`, coalescing gold-ledger sync on a `0.50s` trailing timer.
  - **`PerformanceTracker.lua`:** Added per-session item metadata cache + `60s`-TTL Auctionator price cache on `CHAT_MSG_LOOT` and coalesced HUD/Matrix repaints (`0.50s` trailing timer) so auto-looting 6 items from a mob or chest repaints at most ONCE.
  - **`BankSorter.lua`, `BagRouter.lua` & `MailRouter.lua`:** Added `InCombatLockdown()` deferral (`PLAYER_REGEN_ENABLED` flush) to background bag snapshots & bag scans, increased non-bank trailing debounces (`BankSorter` `1.50s`, `BagRouter` `1.00s` / BiS overlay `0.50s`, `MailRouter` fishing poles `2.00s`), and preserved synchronous flushes at bank close/logout.
  - **Embedded `Snuggies v1.0.15` (`SleepingBagTracker.lua`):** Mirrored Towelie's `O(1)` `GetItemCount(211527)` loot fast-path + combat deferral + owned/disabled early-exit (`7/7` cross-repo SHA-256 parity `MATCH=True`).
- **41 Verified WoW: Forever `1.60.1` Camp Features & Dungeon Blueprints (`ProfessionMatrices.lua`, `MapPins.lua`, `UI.lua`)**:
  - Added **`PM.CAMP_RECIPES`** covering all **12 professions** (including Fishing, Herbalism, Mining & Skinning): 13 Tier 1 Trainer/Starter Camp Features (with H/A `Faction Banner` parity) + 2 passive camp actions + 14 Tier 2 & Campfire Upgrade Dungeon Blueprints + 12 Tier 3 Endgame Workstation Dungeon Blueprints (also filled `Blueprint: Plague Doctor's Laboratory` `273118` verified `spellID = 1263001`, keeping custom Forever dungeon entrances `nil` until sighted).
  - Added a dedicated **`Camp`** column & filter inside **Master Profession Completionism Matrix** (reusing **`All | Missing | Learned`** + **`Char: All Roster / <Character>`** filters), a **`WoW: Forever Camp Features & Blueprints (41)`** card in **Matrices Hub**, `/he camp` slash command, and a toggleable **`Show Camp Features & Unlocks`** campfire pin category in **`MapPins.lua`** with 1-click TomTom waypoints.

## 1.61.12 (2026-12-13 — Embedded Snuggies v1.0.14 Host Purple Diamond Auto-Marker)

- **Embedded `Snuggies v1.0.14` Host Purple Diamond `{rt3}` Auto-Marker (`Modules/WOWEngine_Snuggies/Snuggies.lua`)**:
  - Mirrored **`Snuggies v1.0.14`** byte-for-byte (`7/7` cross-repo SHA-256 parity across `WOWEngine`, `Snuggies v1.0.14`, and `ForeverWaves v1.0.4`).
  - Automatically places the **Purple Diamond (`{rt3}`)** raid target marker on the host's head while hosting a Cozy Sleeping Bag camp so arriving players can spot the host instantly.
  - Automatically clears the Purple Diamond marker upon leaving the sleeping bag, ending host mode, or leaving the group, paired with a **"Mark Host with Purple Diamond"** setting toggle.

## 1.61.11 (2026-12-13 — Shared IllusoryBiasHub 3-Tier Minimap Hub, Compact 2-Column Quick Menu, Dynamic Matrices Hub, Master Matrix Learned/Char Filters & Draught of Water Walking)

- **Shared 3-Tier Minimap Governance (`IllusoryBiasHub.lua` rev 1 — `WOWEngine.toc`, `UI.lua`, `SettingsPanel.lua`)**:
  - Bundled byte-identical, version-elected **`IllusoryBiasHub.lua`** across **WOWEngine v1.61.11**, **ForeverWaves v1.0.4**, and **Snuggies v1.0.13** (deferred strictly to `PLAYER_LOGIN` so alphabetical load order never races):
    - 1 standalone addon -> own branded round `.tga` minimap icon.
    - 2+ standalone addons without `WOWEngine` -> auto-combines into ONE shared IllusoryBias Suite minimap button (+ 1-click **"Split into Separate Minimap Icons"** toggle).
    - `WOWEngine` installed -> **`WOWEngine`'s round emblem (`Media/IB-CFR-ROUND.tga`)** automatically overrides & absorbs all standalone minimap buttons (+ opt-out **"Allow Separate Standalone Minimap Icons"** toggle in **Options -> AddOns -> WOWEngine**).
- **Compact 2-Column Module-Aware Quick Menu & Dynamic Reflowing `Matrices Hub` (`UI.lua`)**:
  - Replaced the `208 × 782 px` 31-button skyscraper with a compact **2-column grouped Quick Menu (`404 px` wide, strictly `HIGH` strata)** rebuilt dynamically on `OnShow`, removing all 12 duplicate sub-matrix buttons (1 prominent `Matrices Hub` entry!) and hiding disabled/uninstalled modules automatically.
  - Upgraded **Matrices Hub** to reflow & auto-size dynamically on `OnShow` from active module availability + `_G.IllusoryBiasHub:RegisterMatrixCard` (including **`Snuggies Camp Leaderboards & Stats`** when Snuggies is enabled and cleanly hiding Wave Planner/Gantt cards when `WOWEngine_Waves` is unchecked).
- **Master Profession Completionism Matrix — `All | Missing | Learned` + Character Filter (`ProfessionMatrices.lua`)**:
  - Added dedicated **`All` | `Missing` | `Learned`** status buttons and a **`Char: All Roster / <Character>`** dropdown selector working in BOTH By-Profession and Across-Roster views, showing `[Learned]`, `[Owned]`, and `[Missing]` badges plus per-character `Learned by:` / `Needed by:` attribution in rows and tooltips.
- **Added Verified WoW: Forever `1.60.1` `Recipe: Draught of Water Walking` (`ProfessionMatrices.lua`, `ForeverSyncedRecipes.lua`)**:
  - Registered **`Recipe: Draught of Water Walking`** (`itemID = 288206`, `spellID = 11447`, Alchemy `180`, BoE, Rare Fishing catch in Mount Hyjal `56.4, 42.8` / Auction House, Horde & Alliance Neutral).
- **Embedded `Snuggies v1.0.13` & `ForeverWaves v1.0.4` 6/6 Byte-Identical Parity**:
  - Mirrored **`Snuggies v1.0.13`** (`Snuggies.lua`, `SnuggiesJokes.lua`, `SleepingBagTracker.lua` with `SB:ToggleUI()`) and **`IllusoryBiasHub.lua`** byte-for-byte across all 3 repos (`6/6 MATCH=True`).

## 1.61.10 (2026-12-13 — ERR-064 Spice Bread Fix, First-Class Event-Driven Recipe Badges & Permanent Seasonal Guardrails)

- **Removed Non-Forever `Spice Bread` & Fixed `Elixir of Frost Power` (`ERR-064` — `ProfessionMatrices.lua`, `VendorRecipeAlert.lua`, `ForeverSyncedRecipes.lua`)**:
  - Removed TBC-era `Spice Bread` (`spellID 37836`, not in WoW: Forever `1.60.1`) from `PM.TRAINER_RECIPES` and replaced it with verified Apprentice Cooking `1` recipe **`Charred Wolf Meat`** (`spellID 2538`).
  - Removed erroneous **`Recipe: Elixir of Frost Power`** (`itemID 17709`) from `Super-Seller 680` (`npcID 12246`, Desolace) in `VendorRecipeAlert.lua` (bumping `VRA.CATALOG_REVISION = 25` to auto-purge stale sightings), updated `ForeverSyncedRecipes.lua` `[17709]` to `sourceType = "event"`, and updated `ProfessionMatrices.lua` with Horde (`Orgrimmar 52.6, 77.2`) + Alliance (`Ironforge 33.4, 67.2`) Smokywood Pastures parity tagged `event = "Feast of Winter Veil"`.
  - Tagged **`Recipe: Dirge's Kickin' Chimaerok Chops`** (`21025`) with `event = "AQ Scepter Chain (Brood of Nozdormu)"` phase-gated world-event badge.
- **First-Class Event-Driven Recipe Badges & Default-OFF Opt-In Alert Toggle (`VendorRecipeAlert.lua`, `ProfessionMatrices.lua`, `MapPins.lua`, `SettingsPanel.lua`)**:
  - Added crisp **`[Event: <Event Name>]`** badges and **`Only available during <Event Name>`** tooltip/footer lines across Vendor Recipe Alerts, Map Pin tooltips, Trainer/Quest Matrix, and Master Matrix drill-downs.
  - Added **`"Include Holiday / Event-Only Recipes in Alerts"`** (`WOWEngineDB.showEventRecipes`, default **`false`**) inside **Options -> AddOns -> WOWEngine -> Recipes, Vendors & Map Pins** so seasonal/holiday-only recipes never spam proximity alerts out-of-season while remaining clearly badged in Matrices Hub.
- **Permanent Seasonal/Event & Expansion-Bleed Auditor Guardrails (`agent/forever_vendor_audit.py`, `agent/forever_drop_recipe_audit.py`)**:
  - Added permanent Gate 6 validation enforcing `event = "..."` on all known holiday/seasonal recipe IDs (Feast of Winter Veil, Lunar Festival, Pilgrim's Bounty, Midsummer Fire Festival) and hard-banning TBC/WotLK/Retail `spellID`s (`30000..999999`) across vendor, quest, trainer, and drop tables.
- **Version & Parity Alignment (`WOWEngine.toc`, `Modules/*/WOWEngine_*.toc`, `Core.lua`, `README.md`)**:
  - Bumped to **`1.61.10`** preserving byte-identical 5/5 parity with **`Snuggies v1.0.12`** and **`ForeverWaves v1.0.3`**.

## 1.61.9 (2026-12-13 — Modular AddOn List Tree, Expandable + Settings Subcategories, Custom TGA Icons & Snuggies v1.0.12 / ForeverWaves v1.0.3 Parity)

- **Modular AddOn List Child Sub-Addons (`Modules/WOWEngine_Snuggies/`, `Modules/WOWEngine_Waves/`, `.pkgmeta`, `Core.lua`)**:
  - Split embedded **Snuggies & Sleeping Bag** (`WOWEngine_Snuggies`) and **ForeverWaves Planner** (`WOWEngine_Waves`) into independent, prefixed child sub-addons packaged cleanly via BigWigsMods `.pkgmeta` `move-folders:` — allowing players to toggle each module independently in the WoW: Forever (`16001`) AddOn List with **zero CurseForge folder collision** against standalone `Snuggies` (`1854001`) or `ForeverWaves` (`1870035`).
  - Added thin `Bridge.lua` metatable bridges into `_G.WOWEngineNS` so all 5 shared Lua files stay **100% SHA-256 byte-identical** across `WOWEngine v1.61.9`, `Snuggies v1.0.12`, and `ForeverWaves v1.0.3`, auto-yielding seamlessly whenever standalone versions are installed and handling unchecked/disabled modules with zero Lua errors.
  - Added native `## Group: WOWEngine` and `## Category: Professions` / `Quests` directives across all `.toc` files.
- **Fixed Missing AddOn List Icons (`Media/IB-CFR-ROUND.tga`, `Modules/*/Media/*.tga`)**:
  - Generated crisp uncompressed 32-bit RGBA `.tga` round emblems for **`WOWEngine`** (`128x128` `Media/IB-CFR-ROUND.tga`), **`WOWEngine_Snuggies`** (`Media/Snuggies-Icon.tga`), and **`WOWEngine_Waves`** (`Media/ForeverWaves-Icon.tga`) so all AddOn List rows display clean icons instead of blank squares.
- **Native `+` Expandable Subcategories in Options -> AddOns (`SettingsPanel.lua`)**:
  - Upgraded `SettingsPanel.lua` with 6 native `Settings.RegisterCanvasLayoutSubcategory` (`+` expandable) module panels (with Classic `InterfaceOptions_AddCategory` fallback): **`Snuggies & Sleeping Bag`** (with live Standalone/Embedded/Disabled status), **`ForeverWaves Planner`** (with live Standalone/Embedded/Disabled status), **`Recipes, Vendors & Map Pins`**, **`Mail, Bag & Bank Logistics`**, **`Talents, Stat Caps & Guides`**, and **`Performance & Bug Reporter`**.
- **Embedded `Snuggies v1.0.12` & `ForeverWaves v1.0.3` Parity & CI Updates (`agent/lua_validator.py`, `agent/bnet_api_verify.py`, `agent/weekly_talent_meta_audit.py`)**:
  - Mirrored **`Snuggies v1.0.12`** (3/3 Lua files) and **`ForeverWaves v1.0.3`** (2/2 Lua files) byte-for-byte (`5/5 MATCH=True`) and updated all CI validators to cover root + `Modules/WOWEngine_*/*.lua`.

## 1.61.8 (2026-12-13 — ERR-063 Zephras Isle & Riverglades Trainer/Vendor Alerts, uiMapID 2521/2548 & Forever Trainer API Fix)

- **Fixed Zephras Isle (`uiMapID 2521`) & Riverglades (`uiMapID 2548`) Proximity Alerts & Map Pins (`ERR-063` — `MapPins.lua`, `WaveTracker.lua`, `VendorRecipeAlert.lua`)**:
  - Wired verified WoW: Forever (`1.60.1`) custom-zone `uiMapID`s **`2521` (`Zephras Isle` + all 26 verified subzones including `Shen'dar Village` & `Nightclaw Cavern`)** and **`2548` (`Riverglades`)** across `MapPins.lua`, `WaveTracker.lua`, and `VendorRecipeAlert.lua` (replacing `nil` mapIDs that blocked range scans, World/Minimap pins, and waypoints).
  - Added automatic live custom-zone `uiMapID` learning (`WOWEngineDB.learnedZoneMapIDs`) and `uiMapID` canonicalization on `MERCHANT_SHOW` so future WoW: Forever zones auto-resolve cleanly without subzone fragmentation.
- **Registered Verified Forever Custom-Zone Neutral Profession Trainers (`WaveTracker.lua`, `MapPins.lua`)**:
  - Added **`WT.FOREVER_ZONE_TRAINERS`** (separate from capital progression gates) covering all **10 Neutral Shen'dar Village (`Zephras Isle`, `2521`) Apprentice Trainers** (`Nyassa Swiftdraught`, `Aedi Thriceforged`, `Nasalanna Windsinger`, `Indari Sunseam`, `Taleen Shimmerthread`, `Zerril Softbreeze`, `Naleeia Tattermend`, `Fenn Fairweather`, `Messana Crestwind`, `Mendalass Tattermend`) and **4 live-verified Neutral Riverglades (`2548`) Trainers** (`Grungle` `255891`, `Krix` `260558`, `Gorg` `256655`, `Melbin Powderfuse` `260562`).
  - `MapPins.lua` now also auto-loads live-scanned uncataloged profession trainers from `WOWEngineDB.trainerCatalogByRealm` (strictly filtered to tracked professions, excluding class trainers).
- **Fixed WoW: Forever `GetTrainerServiceInfo` Swapped Return Order & Added Trainable-Recipe Alerts (`MapPins.lua`)**:
  - Fixed `MP:ScanOpenTrainer()` and `MP:AnalyzeTrainerEntry()` to handle WoW: Forever `1.60.1`'s `(name, status, iconFileDataID)` return order (normalizing cached SavedVariables rows automatically so `"available"` / `"used"` services are never discarded as icon IDs).
  - Upgraded `MP:AnalyzeTrainerEntry()` and the `Trainer Nearby` banner/tooltips to check verified `ProfessionMatrices.TRAINER_RECIPES` against the player's current profession skill and trainer cap, alerting whenever unlearned trainable recipes are ready to learn nearby and clearing immediately on `SKILL_LINES_CHANGED` / `NEW_RECIPE_LEARNED`.
- **Version & Parity Alignment (`WOWEngine.toc`, `Core.lua`, `README.md`)**:
  - Bumped to **`1.61.8`** preserving byte-identical 5/5 parity with **`Snuggies v1.0.11`** and **`ForeverWaves v1.0.2`**.

## 1.61.7 (2026-12-12 — ERR-062 Yonada / Pattern: Azure Silk Cloak Vendor Fix & Limited Stock Popup Badge)

- **Corrected `Pattern: Azure Silk Cloak` & `Yonada` Vendor Catalog (`ERR-062` — `VendorRecipeAlert.lua`)**:
  - Removed erroneous `Pattern: Azure Silk Cloak` (`itemID 7089`) from **Yonada** (`npcID 5944`, Camp Taurajo, The Barrens `45.0, 59.2`) and replaced it with her verified WoW: Forever (`1.60.1`) Tailoring patterns: **Pattern: Blue Overalls** (`6274`) and **Pattern: Red Woolen Bag** (`5772`).
  - Added both verified Horde & Alliance vendors for **Pattern: Azure Silk Cloak** (`7089`, Tailoring `140`, BoP, Limited Stock): **Jun'ha** (`npcID 6574`, Arathi Highlands — Hammerfall `72.7, 36.5` [Horde]) and **Brienna Starglow** (`npcID 6576`, Feralas — Thalanaar `89.0, 46.0` [Alliance]).
  - Bumped `VRA.CATALOG_REVISION` to `24` to auto-purge stale `Yonada` / `7089` sightings on `/reload`.
- **Per-Recipe `[Limited Stock]` Badge on Small Vendor Alert Popup & Recipe Matrix (`VendorRecipeAlert.lua`)**:
  - Added per-recipe `limitedStock = true` support across verified limited-stock patterns/plans/formulas (`7089`, `6274`, `5772`, `11039`, `7613`, `12164`, `3868`, `6068`), displaying a crisp amber **`[Limited Stock]`** badge and `"Limited Stock (may be bought out)"` note right on the small Vendor Recipe Alert popup and Recipe Matrix tooltips/rows (distinct from vendor-level `limitedSupply`).
- **Version & Parity Alignment (`WOWEngine.toc`, `Core.lua`, `README.md`)**:
  - Bumped to **`1.61.7`** preserving byte-identical 5/5 parity with **`Snuggies v1.0.11`** and **`ForeverWaves v1.0.2`**.

## 1.61.6 (2026-12-12 — Embedded Snuggies v1.0.11 Parity & FU-095 Mutually-Exclusive Arrow / Main Window UX)

- **Embedded `Snuggies v1.0.11` Full Stable (100% Byte-Identical 3-File Parity — `FU-095`)**:
  - Mirrored `Snuggies.lua`, `SnuggiesJokes.lua`, and `SleepingBagTracker.lua` byte-for-byte from **`Snuggies v1.0.11`**.
  - Added **Mutually-Exclusive Arrow ↔ Main Window UX (`FU-095`)** in `SleepingBagTracker.lua` so opening the compact Sleeping Bag Nav Arrow hides the main tracker window cleanly, closing/toggling returns cleanly without screen clutter, and `ERR-045` death hide + bag-owned auto-retire guards remain enforced.
- **Version & Parity Alignment (`WOWEngine.toc`, `Core.lua`, `README.md`)**:
  - Bumped to **`1.61.6`** preserving byte-identical 5/5 parity with **`Snuggies v1.0.11`** and **`ForeverWaves v1.0.2`**.

## 1.61.5 (2026-12-12 — Embedded Snuggies v1.0.10 Parity & FU-094 Auto-Advancing Secret-Path Breadcrumbs)

- **Embedded `Snuggies v1.0.10` Full Stable (100% Byte-Identical 3-File Parity — `FU-094`)**:
  - Mirrored `Snuggies.lua`, `SnuggiesJokes.lua`, and `SleepingBagTracker.lua` byte-for-byte from **`Snuggies v1.0.10`**.
  - Added **Auto-Advancing Secret-Path Breadcrumbs (`FU-094`)** to `SleepingBagTracker.lua` for tricky Cozy Sleeping Bag steps: **Sun Rock Retreat hidden trail** (`50.9, 52.3 -> 40.8, 52.6`), **Stonewrought Dam top walkway** (`46.1, 13.6 -> 49.4, 12.9`), and **Hillsbrad Broken Cart climb over Thoradin's Wall** (`87.3, 49.6 -> Arathi Highlands 22.5, 24.1`), with seamless live directional arrow & TomTom/native waypoint auto-handoff on approach.
- **Version & Parity Alignment (`WOWEngine.toc`, `Core.lua`, `README.md`)**:
  - Bumped to **`1.61.5`** preserving byte-identical 5/5 parity with **`Snuggies v1.0.10`** and **`ForeverWaves v1.0.2`**.

## 1.61.4 (2026-12-12 — ERR-061 Mage Comprehension Detection & P1.4 Clarity Fix)

- **Fixed Mage `Comprehension` Skill Detection Across Collapsed Skill Headers (`ERR-061` — `Compat.lua`, `WavePlannerEngine.lua`)**:
  - Upgraded `C.GetPlayerSubProfessions()` in `Compat.lua` to include `"Lockpicking"` and `"Poisons"` alongside `"Comprehension"` and added two new fallback layers: **`C_TradeSkillUI.GetAllProfessionTradeSkillLines()`** (reads exact Comprehension skill rank even when the Skills tab header is collapsed!) and a live **`"Comprehend Scroll"` spellbook scan** (plus Rogue `Pick Lock` `1804` fallback).
  - Updated `WavePlannerEngine.lua` `P1.4` (`secProfs`) to check saved/live Comprehension rank + `"Comprehend Scroll"` spellbook fallback immediately on `/reload`, and clarified wording from `"Learn Mage Comprehension (Lv 6)"` to **`"Train Comprehension (Mage Char Lv 6+)"`** (`P1.4` label: `"Learn All 3 Secondary Profs (FA, Cook, Fish + Mage Comp)"`) so Character Level 6 is never confused with Comprehension skill rank 6.
- **Version & Parity Alignment (`WOWEngine.toc`, `Core.lua`, `README.md`)**:
  - Bumped to **`1.61.4`** preserving byte-identical parity with **`ForeverWaves v1.0.2`** and **`Snuggies v1.0.9`**.

## 1.61.3 (2026-12-12 — Full Performance Optimization Sweep, Dec 3-12 Forever Meta + 16 Phase C Recipes & Snuggies v1.0.9 Parity)

- **16 Newly Verified WoW: Forever (`1.60.1`) Phase C Raid & Crafted Tier 1 Recipes (`ProfessionMatrices.lua`, `VendorRecipeAlert.lua`)**:
  - Added **Formula: Totem of Urgency** (`itemID 279298`, Enchanting `300`, BoP, The Barrow Deeps 10m raid drop) to both `PM.DROP_RECIPES` and `NS.WORLD_DROP_RECIPES`.
  - Expanded **Aisarra Nightmeadow** (`npcID 264797`, Mount Hyjal — Summit Camp `71.0, 51.2`) from `24/72` to **`39/72`** individually verified Guardians of Hyjal Crafted Tier 1 recipes (`+7` Blacksmithing Justice/Glory plans `273976`/`273977`/`273979`/`273980`/`273981`/`274015`/`274016`, `+7` Leatherworking Wildstalker/Grimstitch patterns `273968`–`273971`/`273996`–`273998`, `+1` Tailoring `Pattern: Manaflare Gloves` `273973`).
- **Dec 3–12 WoW: Forever Hotfix & Raid Meta Sync (`StatCapsUI.lua`, `TalentAdvisor.lua`, `GuideIndex.lua`)**:
  - Added Dec 10–11 hotfix notes to `StatCapsUI.lua` (Barrow Deeps melee `-25%`, Explosive Trap → Entrapment, Ice Barrier / PW:S / Drain Life buffs, DM Tribute clears on death, World Buffs hit all 6 capitals).
  - Updated **Subtlety Rogue (`rogue_pvp`)** and **Survival Hunter (`hunt_pvp`)** in `TalentAdvisor.lua` & `GuideIndex.lua` with Dec 12 S-Tier Phase 1 Raid DPS & hotfix callouts, and refreshed Druid Balance/Restoration guide tags to `Dec 2026`.
- **Full Performance & GC Optimization Sweep (`OPT-1` through `OPT-7`)**:
  - **OPT-1 (`MapPins.lua`):** Added dynamic `MP:UpdateMinimapLoopState()` that detaches `OnUpdate` (`nil`) whenever minimap pins and range analysis are disabled (`0.00 ms/frame` idle CPU).
  - **OPT-3 (`RosterScanner.lua`, `WaveTracker.lua`):** Added shared `0.30s` debounced `Roster:ScheduleScanCurrentPlayer()` eliminating duplicate synchronous skill/crafting event scans.
  - **OPT-4 (`WaveTracker.lua`, `WavePlannerEngine.lua`):** Moved pooled phase-pill and wizard-row `OnClick`/`OnEnter`/`OnLeave` scripts to one-time creation bindings (`0` closures allocated per refresh).
  - **OPT-5 & OPT-6 (`TalentAdvisor.lua`, `StatCapsUI.lua`, `OnboardingUI.lua`, `PointNagBanner.lua`, `PlanBuilder.lua`, `ThemeManager.lua`, `GuideReferenceUI.lua`):** Added top-of-file stdlib localizations across all 7 modules and eliminated `PointNagBanner`'s 5-second wrapper closure allocation.
  - **OPT-7 (`WaveTracker.lua`):** Delegated legacy `WT:OpenWaveWizard()` cleanly to Wave Planner 2.0's simplified 3-step `/he waveplan` wizard.
- **Embedded `Snuggies v1.0.9` Parity & Automated Weekly Meta CI**:
  - Mirrored `Snuggies.lua`, `SnuggiesJokes.lua`, and `SleepingBagTracker.lua` byte-for-byte from `Snuggies v1.0.9` (100% SHA-256 parity).
  - Added `.gitignore` hygiene (`wowengine_shots/`, `agent/reports/`) and automated Sunday weekly CI (`agent/weekly_talent_meta_audit.py` + `.github/workflows/weekly-talent-meta-audit.yml`).

## 1.61.2 (2026-12-12 — Embedded Snuggies v1.0.8 Parity & Zero-Conflict ForeverWaves Bridge)

- **Embedded `Snuggies v1.0.8` Full Stable (100% Byte-Identical 3-File Parity)**:
  - Mirrored `Snuggies.lua`, `SnuggiesJokes.lua`, and standalone-hardened `SleepingBagTracker.lua` byte-for-byte from `Snuggies v1.0.8` (including `_G.WOWEngineModules["Snuggies"]` universal module registry + `_G.SnuggiesLoaded` compatibility and `ERR-060` / `FU-091` Cross-Continent Fastest-Route Sleeping Bag Transit Router).
- **Zero-Conflict Standalone `ForeverWaves` Host Bridge (`WOWEngine.toc`, `WavePlannerEngine.lua`, `WaveGanttUI.lua`, `WaveTracker.lua`)**:
  - Added `ForeverWaves` to `## OptionalDeps:` in `WOWEngine.toc` alongside `Snuggies`.
  - Wired single-instance `_G.WOWEngineModules["ForeverWaves"]` guards into `WavePlannerEngine.lua`, `WaveGanttUI.lua`, and `WaveTracker.lua` so `/he wave`, `/he gantt`, `/he waveplan`, the Questie HUD, and Matrices Hub/Minimap buttons seamlessly yield to standalone `ForeverWaves` when installed (zero duplicate frames or HUDs) while keeping `WOWEngine`'s Profession Gate Notifications (`FU-078`) active.
- **Version Alignment (`WOWEngine.toc`, `Core.lua`, `README.md`)**:
  - Bumped addon version to **`1.61.2`** (`## Interface: 16001`).

## 1.61.1 (2026-12-12 — ERR-060 / FU-091 Cross-Continent Sleeping Bag Transit Arrow & Modular Extraction)

- **Cross-Continent Fastest-Route Transit Router (`ERR-060` / `FU-091` — `SleepingBagTracker.lua`)**:
  - Fixed the Cozy Sleeping Bag directional arrow freezing straight up whenever the active quest step is on the opposite continent (Kalimdor ↔ Eastern Kingdoms).
  - Implemented `ResolveCrossContinentLeg()` using verified WoW: Forever (`1.60.1`) faction-legal transit routes: Horde Zeppelins (**Orgrimmar West Platform ↔ Undercity**, **Orgrimmar East Platform ↔ Grom'gol**), Neutral Boat (**Ratchet ↔ Booty Bay**), Alliance Boats (**Menethil Harbor North Pier ↔ Auberdine**, **Menethil Harbor South Pier ↔ Theramore Isle**), plus the **Teldrassil / Darnassus → Rut'theran Village** island connector.
  - Evaluates exact world-yard travel distance `dist(player -> originDock) + dist(destDock -> finalQuestTarget)` (with per-session coordinate caching) and keeps the built-in directional arrow live and rotating toward the fastest boarding dock/tower with clear instructions (e.g., `Take Boat: Ratchet -> Booty Bay (~410 yds) -> then Westfall` or `Take Zep (West): Orgrimmar -> Undercity -> then Loch Modan`).
  - Updated **Pin / Track** (`TomTom` + native map waypoint) to pin the active boarding dock/tower when cross-continent and automatically flip both the arrow and active waypoint straight to the final quest objective on `ZONE_CHANGED_NEW_AREA` / `PLAYER_ENTERING_WORLD` arrival, with safe `GetPlayerFacing() == nil` guards inside instances.
- **Universal `_G.WOWEngineModules` Registry & Standalone-Ready `SleepingBagTracker.lua` (`Core.lua`, `WaveTracker.lua`, `WOWEngine.toc`)**:
  - Added `_G.WOWEngineModules` and `NS:RegisterSuiteModule()` in `Core.lua` to establish a unified zero-conflict standalone ↔ WOWEngine bridge contract alongside `_G.SnuggiesLoaded`.
  - Extracted the Lv 14+ Cozy Sleeping Bag Quest Tracker (`1,354` lines) out of `WaveTracker.lua` into modular, standalone-ready **`SleepingBagTracker.lua`** with single-instance ownership detection, full backwards-compatible `/he sleep` & `WaveTracker` wrappers, `HIGH` strata + `SetToplevel(true)` (`0` `DIALOG` frames), and dual IllusoryBias / Standard WoW themes.
- **Version & Parity Alignment (`WOWEngine.toc`, `Core.lua`, `README.md`)**:
  - Bumped addon version to **`1.61.1`** (`## Interface: 16001`) while preserving byte-identical embedded **`Snuggies v1.0.7`** parity.

## 1.61.0 (2026-12-12 — Wave Planner 2.0: Optimizer, Groups x Waves x Phases, Gantt Chart & Auto-HUD)

- **Wave Planner 2.0 Engine & Simplified 3-Step Plan Builder Wizard (`FU-090` — `WavePlannerEngine.lua`, `Core.lua`, `RosterScanner.lua`, `PlanBuilder.lua`)**:
  - Built a deterministic **WoW: Forever (`1.60.1`) Roster Optimizer** supporting 4 simple toggles (*All 9 Classes*, *All 4 Faction Races*, *Every Spec — No Respec*, *Every Profession & 7 Crafting Sub-Specs*) and 5 built-in presets (*IllusoryBias 18 Full Completionist*, *Fast 4-Char Fuel Core*, *8-Char Profession & Sub-Spec Core*, *9-Char All Classes*, *Custom*) with full **Horde & Alliance 1:1 parity** (`G1 Fuel -> G2 Anvil -> G3 Loom -> G4 Foundry -> G5 Sanctum`).
  - Added live **Forever Crafting Sub-Spec Scanner** (`IsSpellKnown` for all 7 quest-locked sub-specs: Armorsmith `9788`, Weaponsmith `9787`, Gnomish Eng `20219`, Goblin Eng `20222`, Elemental LW `10658`, Tribal LW `10660`, Dragonscale LW `10656`), plus `race`, `bindLocation`, `restedPct`, `numSpecGroups`, and `hasSleepingBag` telemetry in `RosterScanner.lua`.
  - Added **Zero-Loss `schemaRev = 2` SavedVariables Migration** (`WOWEngineDB.wavePlannerByRealm[realm][faction]`) merging legacy `charPlansByRealm` + `waveByRealm` + live `roster` and auto-matching all existing alts 1:1 on login/reload without touching legacy tables.
  - Added simplified 3-step **`/he waveplan` Wizard** (`HIGH` strata, `SetToplevel(true)`, full dual-theme registration).
  - Cleaned up stale faction/URL metadata in `Core.lua`, `PlanBuilder.lua`, and `WaveTracker.lua` (`ZONE_MAP_IDS`) to strictly WoW: Forever `1.60.1`.
- **Upgraded Groups x Waves x Phases Dashboard & Auto-Targeting Compact HUD (`WaveTracker.lua`)**:
  - Upgraded **`/he wave`** (`760 x 585`) with the new default **Groups & Waves** tab featuring Group selector pills (`All`, `G1–G5`), Wave selector pills (`Auto`, `W1–W5`), expandable 4-character Group cards showing live Class color, Race, Target Spec, Target Professions & Sub-Spec, Rested %, clickable auto-detected **5 Waves x 19 Phases** pills (`P1.1–P5.3`) with hover tooltips, and automatic **Group Roll-Up** progress bars (preserving `Checklist` and `Phase Matrix` tabs).
  - Upgraded the **Questie-Docked Compact HUD (`WOWEngineQuestieHeading`)** to auto-target the lowest incomplete `Group -> Wave -> Phase` (supporting `Leapfrog` horizontal rested rotation or `Vertical` sprint, plus `[Auto]`/`[Pin]` toggle, next-step delta line, Group Roll-Up bar, Roster W# ready count, and `[Wave]` `[Gantt]` `[Plan]` quick buttons).
  - Wired debounced (`0.25s`) live refresh hooks on `TRADE_SKILL_UPDATE`, `SPELLS_CHANGED`, `PLAYER_UPDATE_RESTING`, and `UPDATE_EXHAUSTION`.
- **Brand-New In-Game Wave Project Plan & Gantt Chart (`/he gantt` — `WaveGanttUI.lua`, `UI.lua`)**:
  - Built a native **`920 x 560`** pooled-row **Gantt Chart** (`HIGH` strata, `SetToplevel(true)`, full dual-theme parity) with sticky collapsible Group/Character Y-axis rows, 5-Wave / Active-Wave-Phases X-axis timeline bars (Emerald = Done, Gold = Active Target, Blue = Rested/Partial, Slate = Queued), a vertical gold **Active Milestone Marker Line**, supply-chain flow footer, click-to-jump dashboard links, and rich hover tooltips listing exact completed vs. missing phase steps.
  - Added `/he gantt` and `/he waveplan` slash commands, Matrices Hub cards, and Minimap menu shortcuts in `UI.lua`.
- **Version & Parity Alignment (`WOWEngine.toc`, `Core.lua`, `README.md`)**:
  - Bumped addon version to **`1.61.0`** (`## Interface: 16001`) while preserving byte-identical embedded **`Snuggies v1.0.7`** parity.

## 1.60.34 (2026-12-12 — ERR-059 Live Bank-Swap Auto-Refresh & `/he bagdebug` Diagnostic)

- **Hardened Live Bank Bag Swap Detection & Refresh Feedback (`ERR-059` — `BagRouter.lua`, `UI.lua`)**:
  - Wired `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` / `HIDE` (`Enum.PlayerInteractionType.Banker`), `BankFrame:OnShow` / `OnHide` hooks, `UNIT_INVENTORY_CHANGED` (`"player"`), and `ITEM_UNLOCKED` (debounced while at Bank) so swapping bags directly inside Bank Bag Slots `B1..B8` updates the Bag Upgrade Priority Matrix immediately without reopening the bank.
  - Updated **Scan & Refresh** in `/he bagmatrix` to print a clear live status summary of refreshed `B1..B8` bank bags when at the Bank — or explicitly remind the player to open their Bank at a Banker when clicked away from the Bank.
  - Added `/he bagdebug` alias alongside `/he bankdebug` and expanded the diagnostic output to show `BankButtonIDToInvSlotID(1..8, 1)` live item links and the current character's cached `bankSchemaRev` / `B1..B8` snapshot.
- **Version Alignment (`Core.lua`, `WOWEngine.toc`, `README.md`)**:
  - Updated `NS.FALLBACK_VERSION` / `NS.PACKAGER_VERSION`, `WOWEngine.toc`, and `README.md` cleanly to `1.60.34` (preserving byte-identical `Snuggies v1.0.7` parity).

## 1.60.33 (2026-12-11 — ERR-058 Raw Rockscale Cod & TradeSkill Difficulty Mail Routing Fix)

- **Fixed `Raw Rockscale Cod` & All TradeSkill Yellow/Orange Reagent Detection (`ERR-058` — `Compat.lua`, `MailRouter.lua`)**:
  - Fixed `C.ScanCurrentTradeSkillReagents()` and `IsDifficultyYellowOrOrange()` in `Compat.lua` to read WoW: Forever `1.60.1`'s `C_TradeSkillUI` `rInfo.relativeDifficulty` / `Enum.TradeskillRelativeDifficulty` integers (`Optimal = 0`, `Medium = 1`, `Easy = 2`, `Trivial = 3`) in addition to string difficulty values; previously all 552 cached TradeSkill reagents were saved as `hasYellowOrOrange = false`, causing MailRouter to treat `Raw Rockscale Cod` (`6362`) and other active reagents as passed/grey for leveling alts (such as a `Cooking 180` Mage).
  - Added `schemaRev = 2` auto-heal in `C.GetCharacterReagentRecipeState()` so pre-`v1.60.33` all-false caches are immediately ignored on `/reload` and cleanly rebuilt on next profession open.
- **Exact WoW: Forever `1.60.1` Raw Cooking Fish (`1–300`) ItemIDs & Skill Brackets (`MailRouter.lua`)**:
  - Added all 21 verified raw cooking fish `itemID`s directly into `exactTradeGoodIDs` and `REAGENT_TIER_BY_ID` (including `classID = 0` edible raw fish `Raw Winter Squid` `13755`, `Deviate Fish` `6522`, and `Large Raw Mightfish` `13893`, while strictly excluding Alchemy oil fish `6358`/`6359`/`13422` and cooked foods).
  - Added dedicated `TIER_COOK_175` (`175–240`) for `Raw Rockscale Cod` (`6362`), `Raw Mithril Head Trout` (`8365`), and `Raw Greater Sagefish` (`21153`), and aligned `Raw Sagefish` (`80`), `Raw Spotted Yellowtail`/`Raw Redgill` (`225`), `Raw Sunscale Salmon`/`Raw Nightfin Snapper` (`250`), and `Raw Whitescale Salmon` (`275`) to their exact WoW: Forever `1.60.1` skill tiers.
- **Version Alignment (`Core.lua`, `WOWEngine.toc`, `README.md`)**:
  - Updated `NS.FALLBACK_VERSION` / `NS.PACKAGER_VERSION`, `WOWEngine.toc`, and `README.md` cleanly to `1.60.33` (preserving byte-identical `Snuggies v1.0.7` parity).

## 1.60.32 (2026-12-11 — ERR-057 Wunna Darkmane Live Coordinate Fix)

- **Corrected Wunna Darkmane Vendor Coordinates (`ERR-057` — `VendorRecipeAlert.lua`)**:
  - Updated **Wunna Darkmane** (`npcID 3081`, Mulgore — Bloodhoof Village, *Recipe: Roasted Kodo Meat*) from `46.1, 58.2` to verified live WoW: Forever `1.60.1` coordinates **`45.6, 61.7`** across tooltips, map pins, vendor alerts, and TomTom waypoints.
- **Version Alignment (`Core.lua`, `WOWEngine.toc`, `README.md`)**:
  - Updated `NS.FALLBACK_VERSION` / `NS.PACKAGER_VERSION`, `WOWEngine.toc`, and `README.md` cleanly to `1.60.32` (preserving byte-identical `Snuggies v1.0.7` parity).

## 1.60.31 (2026-12-11 — ERR-056 Live Bank Bag Scan & Forever Vault Tab Fix)

- **Fixed Stale Bank Bag Matrix & Silent `ScanCurrentPlayerBankBags` Failure (`ERR-056` — `Compat.lua`, `BagRouter.lua`)**:
  - Added the missing `C.GetContainerItemID(bag, slot)` helper in `Compat.lua` (`BagRouter.lua` had been calling `C.GetContainerItemID` inside `pcall`, causing live bank scans on `BANKFRAME_OPENED`, `PLAYERBANKBAGSLOTS_CHANGED`, and **Scan & Refresh** to fail silently and freeze on stale cached bags).
  - Fixed WoW: Forever `1.60.1` hidden 48-slot Vault container handling (`itemID 242709`, *"Character Bank Tab Bag (DNT)"* in `bagID 6`): `ScanCurrentPlayerBankBags()` and `NormalizeBankData()` (`bankSchemaRev = 5`) now unconditionally promote `242709` into Vault (`48` slots with live free/used counts) and probe `1..(maxBankSlots + 1)` (`bagID 6..14`) so all 8 real equippable Bank Bags (`B1..B8`) map 1:1 and update immediately on bank swaps or **Scan & Refresh**.
- **Version Alignment (`Core.lua`, `WOWEngine.toc`, `README.md`)**:
  - Updated `NS.FALLBACK_VERSION` / `NS.PACKAGER_VERSION`, `WOWEngine.toc`, and `README.md` cleanly to `1.60.31` (preserving byte-identical `Snuggies v1.0.7` parity).

## 1.60.30 (2026-12-11 — Embedded Snuggies v1.0.7 Selectable Chat Channels Full Stable Sync)

- **Embedded `Snuggies v1.0.7` Full Stable (100% Byte-Identical Parity)**:
  - **User-Selectable Chat Channels (`Party` / `General` / `Say`):** Independently configure where **Points & Stack Jokes** post (default: `Party` `/p`) and where **Ask / Host / Thanks / Farewell Shouts** post (default: `Say` `/s`), with dynamic `GetChannelList()` General zone channel resolution and graceful `/s` fallback when no General channel is joined.
  - **Settings UI & Slash Controls:** Added interactive chat-channel selector buttons with tooltips inside the Snuggies Settings panel plus `/snuggies channel` slash commands.
  - **100% Blizzard TOS (`1.60.1`) Hardware-Event Compliance:** Zero unattended outdoor `General`/`Say` calls — all public chat actions strictly require manual hardware-event interaction.
- **Version Alignment (`Core.lua`, `WOWEngine.toc`, `README.md`)**:
  - Updated `NS.FALLBACK_VERSION` / `NS.PACKAGER_VERSION`, `WOWEngine.toc`, and `README.md` cleanly to `1.60.30` (`Snuggies v1.0.7`).

## 1.60.29 (2026-12-10 — ERR-055 Custom Exclusions & Mailbox-Close Item Lock Fix)

- **Fixed Permanent Bag Item Lock When Adding Exclusions (`ERR-055` — `OnboardingUI.lua`, `MailRouter.lua`, `Compat.lua`)**:
  - Fixed `CURSOR_CHANGED` / `OnReceiveDrag` / `OnMouseUp` item-capture handlers calling `ClearCursor()` synchronously mid-pickup, which could desync WoW's container lock state (`isLocked = true`) until restarting the client. Cursor release now defers cleanly to the next frame (`C_Timer.After(0)` + `0.05s` guard with re-entrancy protection) across all 4 custom-item popups (`Custom Additions`, `Custom Exclusions`, `Comprehension Scrolls`, `Reputation Routing`) and matrix search boxes.
  - Added `MR:DetachExcludedItemFromMail(itemID, itemName)` so adding an already-staged item to Custom Exclusions immediately detaches and unlocks it from any open `SendMail` attachment slot (`1..12`), and added missing `OnHide` cursor cleanup to `WOWEngineCustomExclusionsFrame` and `WOWEngineRepConfigFrame`.
- **Guaranteed Mailbox-Close Lock Release (`ERR-055` — `MailRouter.lua`, `UI.lua`)**:
  - Added centralized `MR:ReleaseAllMailLocks()` wired to `MAIL_CLOSED`, `PLAYER_INTERACTION_MANAGER_FRAME_HIDE` (`MailInfo`), `MailFrame:OnHide`, `SendMailFrame:OnHide`, and `PLAYER_LOGOUT` to synchronously call `ClearSendMail()`, detach any remaining `ATTACHMENTS_MAX_SEND` slots, cancel pending grey-override prompts, and safely release any stuck cursor item.
- **Version Alignment (`Core.lua`, `WOWEngine.toc`, `README.md`)**:
  - Updated `NS.FALLBACK_VERSION` / `NS.PACKAGER_VERSION`, `WOWEngine.toc`, and `README.md` cleanly to `1.60.29` (preserving byte-identical `Snuggies v1.0.6` parity).

## 1.60.28 (2026-12-10 — Embedded Snuggies v1.0.6 Mode A Full Stable Sync)

- **Embedded `Snuggies v1.0.6` Full Stable (100% Byte-Identical Parity — `FU-089` Mode A)**:
  - **Clean Raid Warning Cadence (`60m -> 16m`) & Focused Popup (`<= 15m`):** Uses lightweight center-screen Raid Warnings from `60m` down to `16m` remaining, reserving the clickable Host/Ask campfire prompt strictly for `<= 15m` remaining (with automatic Host/Ask mode detection from Cozy Sleeping Bag `itemID 211527` cooldown and a Host lock guard).
  - **Timed Host Invite & Automated `/p` Campfire Banter:** Adds a `30s / 90s / 150s` Host invite pulse with Raid Warning nudges plus automated `15s / 45s` Refresh and `60s / 120s / 180s` Full `/p` camp banter lines.
  - **Mode A Zero-Popup Guest Auto-Leave (Default ON, Hard `FU-084` Host Guard):** Automatically leaves camp party for guests after full rest stacks with zero blocking popups while strictly protecting camp Hosts (`FU-084` guard).
- **Version Alignment (`Core.lua`, `WOWEngine.toc`, `README.md`)**:
  - Updated `NS.FALLBACK_VERSION` / `NS.PACKAGER_VERSION`, `WOWEngine.toc`, and `README.md` cleanly to `1.60.28` (`Snuggies v1.0.6`).

## 1.60.27 (2026-12-10 — WoW: Forever Phase 1 Raid & Crafted Tier 1 Live Recipe Sync)

- **39 Individually Verified WoW: Forever `1.60.1` Raid, Rare Vendor & Crafted Tier 1 Recipes (`FU-035` Phase B — Zero Unverified IDs)**:
  - **Rare Hyjal Vendor Pexmit (`npcID 266901`, Mount Hyjal — Dae'gun `46.9, 80.7`, `VendorRecipeAlert.lua`):** Expanded to all 6 individually verified recipes (`251468` *Plans: Bold Dirk*, `264233` *Schematic: Dimensional Transporter: Mt. Hyjal*, `255729` *Manual: Major Healing Potion*, `252877` *Pattern: Tooled Leather Armor*, `252933` *Pattern: Supple Scorpid Vest*, and `254124` *Pattern: Runecloth Cuffs*).
  - **Guardians of Hyjal Crafted Tier 1 Vendor Aisarra Nightmeadow (`npcID 264797`, Mount Hyjal — Summit Camp `71.0, 51.2`, `VendorRecipeAlert.lua` & `ProfessionMatrices.lua`):** Added all 24 individually verified Neutral Crafted Tier 1 recipes (4 Blacksmithing Glory/Justice, 11 Leatherworking Grovekeeper/Spiritcaller, and 9 Tailoring Manaflare/Conviction/Demonheart) with strict `nil` on unverified `spellID`s and zero duplicates across matrices.
  - **9 Verified Phase 1 Raid Drops (`ProfessionMatrices.lua` — `PM.DROP_RECIPES` & `NS.WORLD_DROP_RECIPES`):** Added all 4 BoP Natural Flask recipes (`274277` *Accuracy*, `274278` *Aggression*, `274279` *Precision*, `274280` *Swiftness* with verified Forever `spellID`s `1293559`–`1293562`) plus 5 verified Barrow Deeps / Hyjal Summit crafting drops (`279308` *Plans: Ironwood Blade*, `279311` *Plans: Evergreen Shield*, `279322` *Schematic: Hyper Deluxe Sniper Rifle Mk XVII*, `279301` *Pattern: Elderwild Waistcord*, and `279319` *Pattern: Cloak of Earth and Sky*).
- **Raid Quartermaster & Dec 8–9 Hotfix Notes (`StatCapsUI.lua`)**:
  - Added **Nelanna Keeneye** (Winterspring — Ruins of Kel'Theril `52.8, 40.4`, The Watchers — Barrow Deeps progressive Signet Rings up to ilvl 68, *Brooch of the Wardens* final-3-boss unlock, *Gray Warden Saber* Exalted mount), updated **Rhylin Stonethorn** (`255151`) & **Aisarra Nightmeadow** (`264797`) Crafted T1 notes, and added the Dec 8–9 Merchant's Favor hotfix (**Dokimi** [H] / **Marcy Baker** [A] *"You're Hired!"* `+3,000` rep/`+25` Favor, *"Special Deliveries"* retroactive `+4,000` rep/`+30` Favor, and buffed one-time writ completions).
- **Version Alignment (`Core.lua`, `WOWEngine.toc`, `README.md`)**:
  - Updated `NS.FALLBACK_VERSION` / `NS.PACKAGER_VERSION`, `WOWEngine.toc`, and `README.md` cleanly to `1.60.27`.

## 1.60.26 (2026-12-09)

- **Embedded `Snuggies v1.0.5` Full Stable (100% Byte-Identical Parity — `ERR-054`)**:
  - Fixed the Host Invite toast prematurely hiding at `2/5` on the initial `0 -> 2` party-formation tick; the toast now stays open and updates `1/5 -> 2/5 -> 3/5 -> 4/5` live until the camp party hits `5/5` full, is explicitly dismissed via `X` / `[Snooze 15m]`, or yields on death (`ERR-045`).

## 1.60.25 (2026-12-09)

- **Smart Locked Lockbox & Junkbox Routing (`FU-086` — `Compat.lua`, `RosterScanner.lua`, `OnboardingUI.lua`, `MailRouter.lua`)**:
  - Detects all 17 verified WoW: Forever `1.60.1` tradeable Lockboxes, Rogue Pickpocket Junkboxes, and Locked Chests plus live bag-tooltip scanning (`"Locked"` / `"Requires Lockpicking (N)"`) so custom Forever lockboxes work automatically while already-`"Unlocked"` or Soulbound boxes are never mailed out.
  - Scans and persists Rogue `lockpickingSkill` (`GetNumSkillLines` / `GetSkillLineInfo` with `Pick Lock` `1804` fallback), displayed cleanly in `/he setup` Step 4.
  - Added an explicit **`BankAlt: Send Lockboxes here`** override toggle (default `OFF`, auto-synced with BankAlt role assignment) in BOTH `/he setup` Step 3 and Step 4.
  - Priority A / B / C cascade routes locked boxes to opted-in Bank Alts first (`Lockboxes (Bank Alt)`), otherwise defaults to the **highest-level same-faction Rogue with Lockpicking skill** (preferring Rogues meeting the box's required skill, `Level DESC -> Lockpicking DESC -> Played DESC -> Name ASC`, with sender self-keep protection and `Lockboxes (Rogue Lockpicking)` labels).
- **Reagent, Multi-Profession Specialty, Quiver/Ammo & Soul Bag Priority Routing (`FU-088` — `BagRouter.lua`, `MailRouter.lua`)**:
  - Fixed empty/nil Reagent Bag Slot `5` skipping alts who don't own a Reagent Bag yet; upgraded `BR:InspectBagItem` to classify custom WoW: Forever `1.60.1` Reagent & Skinning/LW bags via tooltip/subtype/name even when `subClassID == 0` (protecting regular Leather Bags), added `INVTYPE_QUIVER` support in both `BagRouter.lua` and `MailRouter.lua`, and enforced an explicit `not isBound` guard on Priority 1.5.
  - Expanded multi-profession specialty bag matching across Inventory (`1..4`) and Purchased Bank (`B1..B8`): **Herb** (`Herbalism`/`Alchemy`), **Mining** (`Mining`/`Blacksmithing`/`Engineering`), **Skinning/LW** (`Skinning`/`Leatherworking`), **Enchanting**, **Engineering**, **Quivers/Ammo Pouches** (Hunter Inventory-only), and **Soul Bags** (Warlock Inventory-only).
  - Factored dedicated Reagent Bag (`Slot 5`) size into MailRouter tie-breaking and upgrade labels (`Reagent: None -> 16s`, `Herb Bag 2: 10s -> 16s`, `Quiver Bag 4: 10s -> 14s`), and added a 4-mode **`Sort`** button in `/he bags` (**Priority**, **Reagent Size**, **Inv Space**, **Bank Cap**) with Reagent slot upgrade tracking.
- **Embedded `Snuggies v1.0.4` Full Stable (100% Byte-Identical Parity)**:
  - Includes `FU-087` (`1,000` unique fun **Host Invite `/s`** campfire shouts / `4,500` total unique WoW: Forever jokes with Fisher-Yates shuffle bag and `/snuggies joke hostinvite`).
- **Build-Time CI Hardening (`agent/forever_vendor_audit.py`, `agent/forever_drop_recipe_audit.py`)**:
  - Resolved Dec 9 scheduled audit run `48395811002` Gate 1 false failure (`WOWDB_NAME_MISMATCH: Sign in ・ Cloudflare Access` on `Pexmit` `266901`) by cleanly detecting Cloudflare Access login walls on `wowdb.dev` without poisoning the cache and falling back cleanly to authoritative Wowhead Forever `HTTP 200` verification.

## 1.60.25-beta.3 (2026-12-09)

- **Reagent, Profession Specialty, Quiver/Ammo & Soul Bag Priority Routing (`FU-088` — `BagRouter.lua`, `MailRouter.lua`)**:
  - **Empty Reagent Slot `5` Fix & Forever Bag Classifier:** Fixed a bug where alts with an empty/nil Reagent Bag Slot `5` were skipped by Reagent Bag upgrades; upgraded `BR:InspectBagItem` to detect custom WoW: Forever `1.60.1` Reagent Bags and Skinning/Leatherworking bags via tooltip/subtype/name even when `subClassID == 0` (while protecting regular Leather Bags), added `INVTYPE_QUIVER` support in both `BagRouter.lua` and `MailRouter.lua`, and added an explicit `not isBound` guard on Priority 1.5 so Soulbound bags are never staged.
  - **Multi-Profession Specialty Bag Matching:** Expanded specialty bag eligibility across Inventory (`1..4`) and Purchased Bank (`B1..B8`) to match **Herb Bags** -> Herbalism/Alchemy, **Mining Bags** -> Mining/Blacksmithing/Engineering, **Skinning/LW Bags** -> Skinning/Leatherworking, **Enchanting Bags** -> Enchanting, **Engineering Bags** -> Engineering, **Quivers/Ammo Pouches** -> Hunter Inventory-only, and **Soul Bags** -> Warlock Inventory-only.
  - **Reagent Bag Size Awareness & `/he bags` Sort Modes:** Factored dedicated Reagent Bag (`Slot 5`) size into MailRouter tie-breaking (prioritizing empty/smaller Reagent slots on equal level, with explicit `Reagent: None -> 16s` / `Herb Bag 2: 10s -> 16s` / `Quiver Bag 4: 10s -> 14s` labels) and added a 4-mode **`Sort`** button in the `/he bags` Bag Upgrade Priority Matrix (**Priority**, **Reagent Size**, **Inv Space**, **Bank Cap**) with Reagent slot upgrade tracking.

## 1.60.25-beta.2 (2026-12-09)

- **Embedded `Snuggies v1.0.4-beta.1` Byte-Identical Sync (`FU-087` — `Snuggies.lua`, `SnuggiesJokes.lua`)**:
  - Added `1,000` unique fun **Host Invite `/s`** campfire shout lines (`HOST_INVITE_LINES`, bringing `SnuggiesJokes.lua` to `4,500` total unique WoW: Forever jokes) with a no-repeat Fisher-Yates shuffle bag and `/snuggies joke hostinvite` preview command.

## 1.60.25-beta.1 (2026-12-09)

- **Smart Locked Lockbox & Junkbox Routing (`FU-086` — `Compat.lua`, `RosterScanner.lua`, `OnboardingUI.lua`, `MailRouter.lua`)**:
  - **Locked-Only Detection:** Detects all 17 verified WoW: Forever `1.60.1` tradeable Lockboxes, Rogue Pickpocket Junkboxes, and Locked Chests plus live bag-tooltip scanning (`"Locked"` / `"Requires Lockpicking (N)"`) so custom Forever lockboxes are caught automatically while already-`"Unlocked"` or Soulbound boxes are never mailed out.
  - **Rogue Lockpicking Skill Scanning:** Scans and persists Rogue `lockpickingSkill` via `GetNumSkillLines()` / `GetSkillLineInfo()` (with `Pick Lock` spell `1804` fallback) on login and `SKILL_LINES_CHANGED`, displayed cleanly alongside sub-professions in `/he setup` Step 4.
  - **Bank Alt `Lockboxes` Override Toggle:** Added a dedicated **`BankAlt: Send Lockboxes here`** checkbox (default `OFF`, auto-synced with BankAlt role assignment) in BOTH `/he setup` Step 3 (BankAlt Setup) and Step 4 (Character Profile).
  - **Priority A / B / C MailRouter Cascade:** Routes locked boxes to opted-in Bank Alts first (`Lockboxes (Bank Alt)`), otherwise defaults to the **highest-level same-faction Rogue with Lockpicking skill** (preferring Rogues who meet the box's required skill, then `Level DESC -> Lockpicking DESC -> Played DESC -> Name ASC`, with sender self-keep protection and `Lockboxes (Rogue Lockpicking)` labels), falling back gracefully when no Lockpicking Rogue or opted-in Bank Alt exists.

## 1.60.24 (2026-12-09 — WoW: Forever Raid Launch)

- **Verified Dec 9 WoW: Forever `1.60.1` Raid Launch Routing & Notes (`MailRouter.lua`, `StatCapsUI.lua`)**:
  - Registered **`Malleable Essence of Nature`** (`itemID 274030`, Epic ilvl 60 raid disenchant trade good) directly in `MailRouter.lua` Enchanting classification (`exactTradeGoodIDs`) and `TIER_ENCH_T5` profession-cascade tables (`REAGENT_TIER_BY_ID` / `REAGENT_TIER_BY_NAME`) so raid-disenchanted essences route cleanly to your Enchanter.
  - Updated `StatCapsUI.lua` with verified Dec 9 Forever `1.60.1` IDs (**`Malleable Essence of Nature`** `274030`, **`Rousing Seed Pod`** `274379` at **Rhylin Stonethorn** `255151` `70.6, 51.2` Revered `10g`, **Aisarra Nightmeadow** `264797` `71.0, 51.2`) and Dec 8 Forever hotfix notes (Hunter Pet Hit scaling from Ranged Hit + `+25%` Pet HP/Mend Pet, Holy Shock `+20%`, Shadow Weaving `3%`, buffed Merchant's Favor writs `175/225/300` rep). Zero unverified/guessed recipe IDs included.
- **Embedded `Snuggies v1.0.3` Full Stable (100% Byte-Identical Parity)**:
  - Automated Stack 1–3 and post-Stack-3 Host Wrap-Up / Guest Leave `/party` jokes with zero interrupting popups, plus restored `[Snooze 15m]` and working `X` close on the `<= 60m` rest-buff toast.

## 1.60.23 (2026-12-07)

- **Pre-Dec-9 WoW: Forever Raid Readiness (`FU-035`)**:
  - Unified 4 endgame reputation recipe entries (`22773` *Pattern: Sylvan Crown* `28481`, `17049` *Plans: Fiery Chain Girdle* `270`/`20872`, `18252` *Pattern: Core Armor Kit* `300`/`22727`, and `19216` *Pattern: Argent Boots* `255`/`23664`) across `ProfessionMatrices.lua` and `VendorRecipeAlert.lua` to verified WoW: Forever `1.60.1` XML truth (`0` Gate 4 metadata parity errors).
  - Synced the 6th raid drop (`18292` *Schematic: Core Marksman Rifle*, `spellID 22795`) into `PM.DROP_RECIPES` for full `6/6` parity with `NS.WORLD_DROP_RECIPES`.
  - Added verified Dec 9 Forever raid launch & Guardians of Hyjal notes (`Barrow Deeps` 10m, `Hyjal Summit` 20m, `Onyxia's Lair` 40m *Drakefire Amulet*, and `Artisan's Tier` 1->2 *Rousing Seed Pod* at Rhylin Stonethorn `70.6, 51.2` / Crafted T1 at Aisarra Nightmeadow `71.0, 51.2`) to `StatCapsUI.lua` (strictly zero unverified IDs), and resolved the Gate 6 header comment in `WaveTracker.lua`.
- **Bag Matrix Green `48s [SB]` Anti-Leak & `bankSchemaRev = 4` Auto-Heal (`BagRouter.lua`)**:
  - Removed the legacy `schemaRev < 2` and `baseSlots < 48` gates in `NormalizeBankData` (`bankSchemaRev = 4`) so every cached alt with a leaked `>= 48`-slot Bank Vault entry in `B1` auto-heals immediately on `/reload` without needing a bank visit.
  - Preserved `rawBaseSlots` prior to the permanent `48`-slot Vault clamp in `ScanCurrentPlayerBankBags`, resolved real bag slot counts via `InspectBagItem`, and hard-guarded all `B1..B8` slots against `>= 48`-slot leaks.
- **Strict Level-First Inventory + Purchased Bank (`B1..B8`) Bag Routing & Sender Self-Guard (`BagRouter.lua`, `MailRouter.lua`)**:
  - Added `BR:EvaluateBankUpgradeForChar` using `bankSchemaRev = 4` sanitized cached bank data (strictly `purchased == true` slots only; standard bags upgrade empty/smaller standard bank bags; specialty/reagent bags upgrade empty/smaller matching-type bank slots for eligible characters; Quivers & Soul Bags stay Inventory-only).
  - Upgraded `BR:FindBestRecipientForBag` to Option B strict Level-First across BOTH Inventory (`1..4`/`5`) and Purchased Bank (`B1..B8`) (`Level DESC -> Played DESC -> Total Inv Space DESC -> Inventory before Bank -> Slot Gain DESC -> Self -> Name ASC`, preferring Inventory over Bank on the same character) so higher-level characters upgrade first and replaced bags trickle down to lower-level alts.
  - Added MailRouter Priority 1.5 sender self-upgrade protection with multi-bag Inventory + Bank `simState` tracking and explicit upgrade target labels (`Bag X: 12s -> 16s` / `Bank BX: Empty -> 16s`).
- **Unified Zero-Bleed Window Z-Order Overhaul & `ERR-045` Legacy Point Fix (`ERR-050`, `ERR-045`)**:
  - Enabled native WoW `SetToplevel(true)` across all `61` window/toast/menu sites (`0` remaining `DIALOG` windows across all modules), added centralized `UIParent`-guarded `SetToplevel(true)` + `OnShow` raise + close-button strata sync (`fLvl + 2`) in `ThemeManager.lua`, and lowered `BagRouter.lua` `footerBar` offset (`+15` -> `+2`) so back-window `X` buttons never bleed over front windows and Blizzard's `DIALOG` `StaticPopup1` Resurrection & Release Spirit dialogs stay 100% unobstructed.
  - Permanently locked `WOWEngineLegacyPointToast` (`PointNagBanner.lua`) to `HIGH` strata with `SetToplevel(true)` in both frame creation and `OnShow`.
- **Embedded `Snuggies v1.0.2` Full Stable (100% Byte-Identical Parity)**:
  - Includes `FU-084` advisory Camp Party PvP Flag Mismatch Warning + non-leader `bagDownUntil` party-leave guard, `ERR-050` zero-bleed `SetToplevel(true)` polish, and `ERR-051` persistent host-session tracking (`S.hostedCurrentGroup`) with `500` unique **Host Wrap-Up** farewell jokes (`3,500` total unique WoW: Forever jokes in `SnuggiesJokes.lua`).
- **Pipeline & Changelog Hygiene (`FU-010`, `ERR-033`)**:
  - Updated `agent/export_code_snapshot.ps1` to sync `WOWEngine_Live_Codebase.txt` cleanly into the V2 Drive snapshot folder (`04 - Code Snapshots & Chunks`) and cleaned `CHANGELOG.md` formatting (`0` markdownlint errors).

## 1.60.23-beta.5 (2026-12-07)

- **Embedded `Snuggies v1.0.2-beta.3` Byte-Identical Sync (`Snuggies.lua`, `SnuggiesJokes.lua`)**:
  - Added persistent host-session tracking (`S.hostedCurrentGroup`) and `500` unique **Host Wrap-Up** farewell jokes (`HOST_LEAVE_LINES`, bringing `SnuggiesJokes.lua` to `3,500` total unique WoW: Forever jokes) so camp hosts always send a proper wrap-up line to guests instead of thanking them for an invite.

## 1.60.23-beta.4 (2026-12-07)

- **Unified Zero-Bleed Window Z-Order Overhaul (`ERR-050`)**:
  - Enabled native WoW `SetToplevel(true)` across all 54 WOWEngine windows, matrices, config panels, auto-toasts, Sleeping Bag frames, and transient dropdown menus (plus centralized `UIParent`-guarded `SetToplevel(true)` + `OnShow` raise in `ThemeManager.lua`) so clicking or opening any window atomically brings its entire body, header, scrollframe, and `X` close button cleanly to the front with zero back-window `X` bleed-through.
  - Eliminated all cramped `1`–`2`-level hardcoded `SetFrameLevel(...)` collisions across `18` Lua modules, moved all `38` interactive windows cleanly from `DIALOG` -> `HIGH` (keeping Blizzard's `DIALOG` `StaticPopup1` Resurrection & Release Spirit dialogs 100% unobstructed), synced close-button strata and tightened `ThemeManager.lua` close-button offset (`fLvl + 4` -> `fLvl + 2`), and lowered `BagRouter.lua` `footerBar` offset (`+15` -> `+2`).
- **`ERR-045` Legacy Point Toast Regression Fix (`PointNagBanner.lua`)**:
  - Permanently locked `WOWEngineLegacyPointToast` to `HIGH` strata with `SetToplevel(true)` in both frame creation and `OnShow` (removing the lingering `OnShow` reset back to `DIALOG` / `FrameLevel 185`).
- **Embedded `Snuggies v1.0.2-beta.2` Byte-Identical Sync (`ERR-050`)**:
  - Includes matching `SetToplevel(true)` and zero-bleed Z-order polish on Snuggies frames.

## 1.60.23-beta.3 (2026-12-07)

- **Strict Level-First Inventory + Purchased Bank (`B1..B8`) Bag Upgrade Routing & Sender Self-Guard (`BagRouter.lua`, `MailRouter.lua`)**:
  - **Purchased Bank Bag (`B1..B8`) Evaluation:** Added `BR:EvaluateBankUpgradeForChar` using `bankSchemaRev = 4` sanitized cached bank data (strictly targeting `purchased == true` slots only — never locked slots). Standard bags upgrade empty or smaller standard bank bags; specialty/profession/reagent bags upgrade only empty or smaller matching-type bank slots for eligible characters; Quivers, Ammo Pouches, and Soul Bags remain strictly Inventory-only.
  - **Strict Level-First Priority (Option B):** `BR:FindBestRecipientForBag` now evaluates BOTH Inventory (`1..4`/`5`) and Purchased Bank (`B1..B8`) across all verified same-faction own characters, sorting strictly by `Level DESC -> Played DESC -> Total Inv Space DESC -> Inventory before Bank -> Slot Gain DESC -> Self -> Name ASC` (and preferring Inventory over Bank on the same character) so higher-level characters upgrade first and replaced bags trickle down cleanly to lower-level alts.
  - **Sender Self-Upgrade Guard & Clear Slot Labels:** MailRouter Priority 1.5 now protects bags that the currently logged-in character outranks all alts to upgrade (with multi-bag Inventory + Bank `simState` tracking so excess bags still route to alts), and displays explicit upgrade targets (`Bag X: 12s -> 16s` / `Bank BX: Empty -> 16s`) in staging summaries and chat notes.

## 1.60.23-beta.2 (2026-12-07)

- **Bag Matrix Green `48s [SB]` Bank Bag Anti-Leak Fix (`BagRouter.lua`, `bankSchemaRev = 4`)**:
  - **Auto-Heal Every Cached Alt on `/reload` (`NormalizeBankData`):** Bumped `bankSchemaRev = 4` and removed the `schemaRev < 2` and `baseSlots < 48` gates so any leaked `>= 48`-slot Bank Vault entry in `B1` (or any invalid `>= 48`-slot entry across `B1..B8`, since WoW: Forever `1.60.1` has no 48-slot equippable bank bag) is unconditionally stripped/shifted out immediately on `/reload` without requiring a bank visit.
  - **Live Bank Scan Clamp-Ordering Fix (`ScanCurrentPlayerBankBags`):** Captured `rawBaseSlots` prior to the permanent `48`-slot Vault clamp so the live `B1` Vault-leak safeguard is never bypassed, resolved real bag slot counts via `InspectBagItem` if a container reports `>= 48`, and added a hard `B1..B8` slot sanitization guard.

## 1.60.23-beta.1 (2026-12-07)

- **Pre-Dec-9 WoW: Forever Raid Readiness (`FU-035`)**:
  - Unified 4 endgame reputation recipe entries (`22773` *Pattern: Sylvan Crown* `28481`, `17049` *Plans: Fiery Chain Girdle* `270`/`20872`, `18252` *Pattern: Core Armor Kit* `300`/`22727`, and `19216` *Pattern: Argent Boots* `255`/`23664`) across `ProfessionMatrices.lua` and `VendorRecipeAlert.lua` to verified WoW: Forever `1.60.1` XML truth (`0` Gate 4 metadata parity errors).
  - Synced the 6th raid drop (`18292` *Schematic: Core Marksman Rifle*, `spellID 22795`) into `PM.DROP_RECIPES` for full `6/6` parity with `NS.WORLD_DROP_RECIPES`.
  - Added verified Dec 9 Forever raid launch & Guardians of Hyjal notes (`Barrow Deeps` 10m, `Hyjal Summit` 20m, `Onyxia's Lair` 40m *Drakefire Amulet*, and `Artisan's Tier` 1->2 *Rousing Seed Pod* at Rhylin Stonethorn `70.6, 51.2` / Crafted T1 at Aisarra Nightmeadow `71.0, 51.2`) to `StatCapsUI.lua` (strictly zero unverified IDs).
  - Fixed the Gate 6 header comment in `WaveTracker.lua` (`0` Gate 6 Classic-bleed errors).
- **Embedded `Snuggies v1.0.2-beta.1` Byte-Identical Sync (`FU-084`)**:
  - Added advisory Camp Party PvP Flag Mismatch Warning (default-Disabled guidance + `/snuggies pvp` toggle) and non-leader `bagDownUntil` party-leave guard.
- **Pipeline & Changelog Hygiene (`FU-010`, `ERR-033`)**:
  - Updated `agent/export_code_snapshot.ps1` to refresh `WOWEngine_Live_Codebase.txt` cleanly inside the V2 Drive snapshot folder (`04 - Code Snapshots & Chunks`) and resolved remaining `CHANGELOG.md` markdownlint & formatting inconsistencies.

## 1.60.22 (Full Stable Release — WoW: Forever 1.60.1 Milestone: 4-Addon Synergy, Permanent 48-Slot Bank Vault, P0 Perf & Res Protection, Profession Gates, First Aid Rebuild, Smart Quest Triage & Snuggies v1.0.1)

- **Mail Sorter Upgrades & 4-Addon Companion Synergy**:
  - **4-Addon Companion Status (`/he deps`):** Full integration & non-intrusive missing-companion guidance (with copyable CurseForge links) for **Altoholic**, **Mastercraft**, **Questie**, and **Auctionator**, plus `TomTom` optional dependency support.
  - **Progressive Profession Cascade & Favorites (`/he fav`, `/he unfav`, `/he favs`):** Materials cascade smoothly down your alt roster once an alt has no yellow/orange crafts left, while preserving favorited items and raw **Cooking (1–300)** mats.
  - **Account-Wide Fishing Poles (`/he poles`):** Tracks equipped and bagged fishing poles across alts, flags missing poles, and routes tradeable extra/upgrade poles cleanly (blocking BoP poles and protecting the sender's best pole).
  - **Mailbox Polish & Comprehension Rules:** Eliminated occasional stuck/locked bag items during mailbox staging, auto-preselected the active Mailbox recipient in Custom Additions, and added per-character **Comprehension Scroll** level routing rules (100% manual staging, zero automated `SendMail()`).
- **Permanent 48-Slot Bank Vault & Bag Matrix Precision**:
  - Permanently locked WoW: Forever's **48-slot (8×6) Bank Vault** (`C.FOREVER_BANK_VAULT_SLOTS = 48`, `bankSchemaRev = 3`) across live bank scans, SavedVariables normalization, and matrix bars so legacy Classic 28/32 counts can never leak back in, with 1:1 aligned B1–B8 columns and `/he bankdebug`.
- **Smart Post-Quest Item Triage (`/he delcheck`)**:
  - 3-tier bag overlay & dual-theme Decision Summary Popup: crimson **`DEL?`** (soulbound completed-quest junk), gold/amber **`AH/DEL`** (tradeable leftover quest items like *Sunscale Feather* that cannot vendor but sell on AH), and cyan **`INFO`** (useful soulbound consumables/Use: rewards like *Student Fodder* — never flagged crimson `DEL?`).
- **Complete WoW: Forever `1.60.1` First Aid Rebuild & Profession Matrices**:
  - Rebuilt First Aid Trainers, Quests, Vendors, Reputation, Drops, and Economy reagents against live WoW: Forever `1.60.1` data (removed phantom Healing Potion vendor manuals, added Forever First Aid spellIDs, quests, rare Hyjal vendor **Pexmit**, 9 Forever drops, Argent Dawn *Formula: Powerful Anti-Venom* at Miranda Breechlock `81.5, 59.2`, and updated First Aid *Major Healing Potion* craft reagents).
  - Added per-hub isolated AH scans (`<24h` freshness guards, `/he ahdebug`), Reputation Matrix standing filters (`All` / `Available Now` / `Not Yet Avail`), and universal native Blizzard item tooltips across matrices.
- **Event-Driven Profession Gate Unlock Alerts & Sleeping Bag Navigation**:
  - **Profession Gate Alerts (`/he profgates`):** Zero-CPU event-driven alerts for authentic WoW: Forever Crafting, Gathering, and Secondary gates — clearly distinguishing **Buy Book from** / **Complete Quest at** / **Visit Trainer** and pinning verified Horde & Alliance Book Vendors and Quest NPCs (**Wulan**, **Shandrina**, **Dirge Quikcleave**, **Balai Lok'Wein**, **Deneb Walker**, **Dr. Gregory Victor**, **Dr. Gustaf VanHowzen**, **Old Man Heming**, **Nat Pagle**).
  - **Sleeping Bag Tracker (Lv14+):** Added TomTom waypoint integration plus a draggable dual-theme cross-zone rotating fallback directional arrow (`/he sleep arrow`, zero CPU when hidden or once owned) and widened zero-truncation tracker & arrow frames.
- **P0 Performance Optimization & Resurrection Popup Protection**:
  - Eliminated frame hitches and garbage-collection spikes across 13 core modules with throttled timers, debounced scans, and cached lookups.
  - Lowered all 6 auto-banners strictly from `DIALOG` -> `HIGH` strata and added a zero-taint death/res `StaticPopup` yield guardian in `Core.lua` so Blizzard's Release Spirit and Resurrection popups are never covered or blocked.
- **Embedded `Snuggies v1.0.1` Full Stable (Byte-Identical Parity)**:
  - Includes `SnuggiesJokes.lua` (3,000 unique WoW: Forever jokes across 500/pool + 500 per Cozy Stack 1/2/3 via `/snuggies joke 1|2|3`), Non-Leader Suggest Invite (`/snuggies suggest`), smart resting/group-join toast auto-hide, strict Final Cozy Stack resting+buff gate, and `HIGH`-strata dead/ghost auto-hide.

## 1.60.22-beta.7 (Beta Release — P0 Res Popup Protection, Sleeping Bag Arrow, Book/Quest Prof Gates, Smart Quest Triage & Snuggies v1.0.1-beta.4)

- **P0 Resurrection / Release Spirit Popup Protection (`ERR-045`)**: Lowered all 6 auto-banners/toasts (`WOWEnginePointNagBanner`, `WOWEngineLegacyPointToast`, `WOWEngineWaveGatePrompt`, `WOWEngineTrainerRangeAlert`, `WOWEngineMutedReEnablePrompt`, `WOWEngineVendorRecipeAlertFrame`) strictly from `DIALOG` -> `HIGH` strata and added a zero-taint death/res `StaticPopup` yield guardian in `Core.lua` (`PLAYER_DEAD`, `RESURRECT_REQUEST`, `CORPSE_IN_RANGE`, and critical `StaticPopup_Show` hook) so Blizzard's Release Spirit & Resurrection popups can never be covered or blocked.
- **Sleeping Bag Tracker Cross-Zone Rotating Arrow & Zero Truncation (`ERR-046`)**: Upgraded `WOWEngineSleepingBagArrowFrame` in `WaveTracker.lua` with true cross-zone same-continent world-coordinate bearing (`C_Map.GetWorldPosFromMapPos` + `UnitPosition` fallback + guaranteed `OnUpdate` attach, still zero CPU when hidden) and widened both the arrow widget (`306x90`) and tracker window (`482x208`, `72px` step pills, word-wrapped headers/locations/tips) so zero text truncates across Steps 1–6.
- **Verified WoW: Forever `1.60.1` Book Vendor & Quest NPC Profession Gates (`ERR-047`)**: Updated `WT.TRAINER_PINS`, `PROF_GATE_RULES`, `WOWEngineProfGateToastFrame`, and `ProfessionMatrices.lua` for BOTH Horde & Alliance so Expert Cooking (**Wulan** Desolace `26.2, 69.7` / **Shandrina** Ashenvale `49.5, 67.1`), Artisan Cooking (**Dirge Quikcleave** Tanaris `52.6, 28.1`), Expert First Aid (**Balai Lok'Wein** Dustwallow `36.4, 30.4` / **Deneb Walker** Arathi `27.0, 58.8`), Artisan First Aid (**Dr. Gregory Victor** Hammerfall `73.4, 36.8` / **Dr. Gustaf VanHowzen** Theramore `67.8, 49.0`), Expert Fishing (**Old Man Heming** Booty Bay `27.4, 77.0`), and Artisan Fishing (**Nat Pagle** Dustwallow `58.6, 60.1`) display explicit **Buy Book from / Complete Quest at** prompts and pin the exact Book Vendor or Quest NPC directly.
- **3-Tier Post-Quest Item Triage & `/he delcheck` Popup (`FU-082`)**: Upgraded `BagRouter.lua` (`ClassifyCompletedQuestItem`) into 3 clean badges — crimson **`DEL?`** (soulbound junk), gold/amber **`AH/DEL`** (tradeable completed-quest leftovers like *Sunscale Feather* that cannot vendor but sell on AH), and cyan **`INFO`** (soulbound consumable/Use: rewards like *Student Fodder* — never flagged crimson `DEL?`) — plus a scrollable dual-theme `/he delcheck` Decision Summary Popup with native Blizzard tooltips.
- **Embedded `Snuggies v1.0.1-beta.4` Byte-Identical Sync (`ERR-045`, `ERR-048`, `ERR-049`)**: Auto-hides the refresh toast on group join/resting (`ERR-048`), enforces a strict resting + buff + stack-increment gate on Final Cozy Stack announcements (`ERR-049`), and lowers toast strata to `HIGH` with dead/ghost auto-hide (`ERR-045`).

## 1.60.22-beta.6 (Beta Release — Complete WoW: Forever 1.60.1 First Aid Recipe Rebuild)

- **Complete WoW: Forever (`1.60.1`) First Aid Recipe Audit & Rebuild (`ProfessionMatrices.lua`, `VendorRecipeAlert.lua`)**:
  - **Removed 5 Phantom Vendor Manuals:** Eliminated the fabricated itemless `"Manual: * Healing Potion"` vendor entries (including the 2 bogus Arnok entries spotted in live QA plus Balai Lok'Wein, Dr. Gregory Victor, and Evie Whirlbrew entries) that inflated First Aid Vendors/Books and polluted BoE Resale.
  - **Verified First Aid Trainers (`PM.TRAINER_RECIPES`):** Updated `Minor` (`1244431`), `Lesser` (`1244432`), and `Healing Potion` (`1244433`) to WoW: Forever First Aid `spellID`s; removed non-trainer `Greater`/`Superior`/`Major Healing Potion`; added `Anti-Venom`, `Simple Poultice`, `Woolen Tourniquet`, `Heavy Mageweave Bandage`, and `Heavy Runecloth Bandage`; prevented Expert trainer recipes from binding to book vendors (`Balai Lok'Wein` / `Deneb Walker`).
  - **Verified First Aid Quests (`PM.QUEST_RECIPES`):** Fixed `Triage` (`6624` Alliance / `6622` Horde) to unlock Artisan First Aid (`spellID = 10846`, cap `300`) and added `First Aid Kit` (`Camping 101: First Aid`), `Manual: Powerful Poultice` (`Transmuted Tincture`), and `Manual: Major Healing Potion` (Horde quest `96622` `A Rest Without Pain`).
  - **Verified Vendors, Reputation & Books:** Renamed mislabeled `itemID 19442` to `Formula: Powerful Anti-Venom` (added to Argent Dawn Honored in `PM.REPUTATION_RECIPES`, fixed `npcID = 11536` `Quartermaster Miranda Breechlock`, normalized EPL Light's Hope Chapel coords to `81.5, 59.2`), aligned `Expert First Aid - Under Wraps` (`16084`) `spellID = 19903`, and added Neutral rare vendor **Pexmit** (`npcID = 266901`, Mount Hyjal — Dae'gun `46.9, 80.7`) for `Manual: Major Healing Potion` (`255729`).
  - **Verified Forever First Aid Drops (`NS.WORLD_DROP_RECIPES`):** Added all 9 verified WoW: Forever First Aid world & dungeon drops (`Clever Poultice`, `Greater/Superior Healing Potion`, `Leather/Surgical Tourniquet`, `Superior Poultice`, `Potent Anti-Venom`, `Blueprint: Toxin Study`, `Blueprint: Plague Doctor's Laboratory`) with strict `nil` on unverified `spellID`s.
  - **Economy Reagents:** Updated First Aid `Major Healing Potion` craft reagents to Forever's `Crystal Vial` (`8925`) x1 + `Soothing Spices` (`3713`) x3 + `Golden Sansam` (`13464`) x1.

## 1.60.22-beta.5 (Beta Release — FU-078 Profession Gate Trainer Unlock Alerts + Snuggies v1.0.1-beta.3: 3,000-Line SnuggiesJokes.lua & Non-Leader Suggest Invite)

- **Event-Driven Profession Gate Trainer Unlock Notifications (`FU-078`)**:
  - Purely event-driven, zero-`OnUpdate`, combat-safe (`InCombatLockdown()` bailout + `PLAYER_REGEN_ENABLED` flush) detector listening to `SKILL_LINES_CHANGED`, `PLAYER_LEVEL_UP`, and `PLAYER_ENTERING_WORLD` (`WaveTracker.lua`).
  - Authentic WoW: Forever (`1.60.1`) skill & character-level gates for Primary Crafting, Primary Gathering, and Secondary (`Cooking`, `Fishing`, `First Aid`) tiers — including `+15` racial bonus cap safety — with zero false positives and verified faction trainer lookup (`WT.TRAINER_PINS`).
  - Draggable dual-theme toast (`WOWEngineProfGateToastFrame`) with collision avoidance against `WOWEngineSleepingBagFrame` and `SnuggiesToastFrame`, multi-ready `< 1/N >` paging, **Open Trainers / Pin** (Map Pin + TomTom + Trainer Selector / Shift-click Recipe Matrix), session **Snooze** (auto-unsnoozes on login/level-up/skill-up), and persistent per-character per-tier **Dismiss Tier**.
  - Added `/he profgates` (`test|reset|on|off`), `/he trainers gates` shortcut (`UI.lua`), and **"Profession Gate Trainer Alerts"** toggle in Settings (`SettingsPanel.lua`).
- **Embedded `Snuggies v1.0.1-beta.3` Byte-Identical Sync (`FU-079` & `FU-080`)**:
  - **`FU-079` (`SnuggiesJokes.lua`):** Added 3,000 unique WoW: Forever jokes & quips (500 per pool + 500 per Cozy Sleeping Bag Stack 1 / 2 / 3 via `/snuggies joke 1|2|3`), loaded right before `Snuggies.lua` in `WOWEngine.toc`.
  - **`FU-080` (Non-Leader Suggest Invite):** Party members who are not group leader can now suggest inviting nearby camp/sleeping-bag requesters straight to the group leader (plus `/snuggies suggest`).

## 1.60.22-beta.4 (Beta Release — Live QA Performance, Mailbox, Comprehension, Rep Filter, Tooltips, Sleeping Bag Arrow & Snuggies v1.0.1-beta.2)

- **P0 Lag & GC Performance Optimization Pass (`ERR-042`)**: Eliminated remaining frame-hitch and garbage-collection hotspots across `Core.lua`, `MapPins.lua`, `VendorRecipeAlert.lua`, `BagRouter.lua`, `MailRouter.lua`, and `PerformanceTracker.lua` with throttled `OnUpdate` / debounced bag & mail scans, cached lookups, and zero per-tick table allocations.
- **Mailbox Stuck/Locked Bag Item Fix (`ERR-043`)**: Hardened `MailRouter.lua` (`SafeReleaseCursor`, `SafeAttachBagSlotToMail`, `UI_ERROR_MESSAGE` cleanup) and `OnboardingUI.lua` (`SafeClearCursorDeferred` & `OnHide` cleanup) so cursor and bag locks are always cleanly released after drag/drop, staging errors, or panel close (strictly zero automated `SendMail()`).
- **Mailbox Custom Additions Pre-Select (`FU-070`)**: Opening Custom Additions from the Mailbox / Mail Sorter now automatically pre-selects the currently active Mailbox recipient (`MR:GetActiveSelectedRecipient()`, `OB:OpenCustomAdditionsPopup(targetCharName)`).
- **Comprehension Scroll Level Routing Rule (`FU-071`)**: Added `Comprehension` skill tracking in `Compat.lua`, tooltip required-skill parsing in `MailRouter.lua`, Comprehension-level recipient resolution in `RosterScanner.lua`, and a `Comp Level` configuration row in `OnboardingUI.lua`.
- **Reputation Matrix Standing Filter (`FU-072`)**: Added `All` / `Available Now` / `Not Yet Avail` standing filter controls (`PM.repStandingFilter`) in `ProfessionMatrices.lua`.
- **Universal Native Blizzard Tooltips (`FU-073`)**: Added shared `C.ShowBlizzardItemTooltip` helper in `Compat.lua` and wired native Blizzard `GameTooltip` previews across `ProfessionMatrices.lua`, `StatCapsUI.lua`, and `BagRouter.lua`.
- **Sleeping Bag Tracker TomTom + Zero-CPU Fallback Directional Arrow (`FU-077`)**: Added `TomTom:RemoveWaypoint`/`AddWaypoint` integration (plus `TomTom` in `WOWEngine.toc` `## OptionalDeps:`) and a draggable dual-theme built-in directional arrow (`WOWEngineSleepingBagArrowFrame`, **Arrow** footer toggle, `/he sleep arrow`) with `0.10s` throttle, nil/NaN-safe indoor & cross-zone handling, and zero CPU when hidden or once the character owns Cozy Sleeping Bag (`WaveTracker.lua`).
- **Embedded `Snuggies v1.0.1-beta.2` Byte-Identical Sync**: Synced latest `Snuggies.lua` (`SHA-256` identical to standalone `Snuggies`) featuring 100 cheeky thank-you lines, Tent XP% smart buff asks, 30 party-leave lines, and the `SnuggiesToastFrame` overlap fix.
- **Packaging Guardrails**: Updated `.pkgmeta` `ignore:` to exclude `branding/*`, `wowengine_shots/*`, `CURSEFORGE_PAGE_COPY.md`, and `extract_shots.py` from the CurseForge addon ZIP.

## 1.60.22-beta.3 (Beta Release — Full Performance Pass + Snuggies 100 WoW-Humor Asks & O(1) Dictionary Matcher)

- **Full Performance & GC Optimization Pass (`FU-068` — 12 Core Lua Files + `Snuggies.lua`)**:
  - `MapPins.lua`: Added per-zone cached entry filtering (`GetMinimapZoneEntries`), O(1) stationary fast-skip (`_lastMinimapState`), `0.35s` debounced `SchedulePinRefresh`, hidden-WorldMap skip, and zero-closure event handling.
  - `BagRouter.lua`: Cached Questie/LibQuestieDB bridge (`cachedQuestieBridge`), added bounded `questMetaCache` + O(1) fast-reject for equipable & non-quest item classes, visible container/bank frame early-exits, lazy `QUEST_LOG_UPDATE` dirty-flagging, and `0.25s` debounced bag scans.
  - `PerformanceTracker.lua`: Reused HUD pill buffer and cached theme/accent/text/layout signatures to eliminate redundant 2-second HUD re-layouts and theme re-applies.
  - `VendorRecipeAlert.lua`, `Core.lua`, `Compat.lua`, `WaveTracker.lua`, `RosterScanner.lua`, `MailRouter.lua`, `BankSorter.lua`, `ProfessionMatrices.lua`, `UI.lua`: Eliminated per-event closure allocations, debounced `MERCHANT_UPDATE`/`QUEST_LOG_UPDATE`/`GUILD_ROSTER_UPDATE`/`SKILL_LINES_CHANGED`, cached realm/faction context keys, memoized `ExtractItemName`/`ExtractItemID`, and localized hot Lua stdlib functions across all 13 modules.
- **Embedded `Snuggies v1.0.1-beta.1` Byte-Identical Sync (`FU-069`)**: Added 100 unique WoW: Forever (`1.60.1`) humorous `/say` ask lines with non-repeating Fisher-Yates shuffle rotation on click (persistent toast + settings toggle) and an O(1) dictionary/thesaurus Host Mode request processor (verified `150/150` test cases).

## 1.60.22-beta.2 (Beta Release — ERR-041 CurseForge Packager .pkgmeta Unblock)

- **CurseForge Packager `.pkgmeta` Unblock (`ERR-041`)**: Removed the `optional-dependencies:` block from `.pkgmeta` (restoring the verified `v1.60.21` packager config) to eliminate CurseForge Upload API HTTP 400 (`errorCode 1018`) relation slug failures while keeping `## OptionalDeps:` in `WOWEngine.toc` and in-game `/he deps` guidance intact.

## 1.60.22-beta.1 (Beta Release — Phase 1 Bug Fixes, Mail Sorter 4-Addon Synergy & .pkgmeta Fix)

- **CurseForge Packager `.pkgmeta` & `/he deps` Slug Fix (`ERR-041`)**: Fixed invalid Mastercraft optional-dependency slug in `.pkgmeta` and `Core.lua` (`/he deps` copyable URL) (`mastercraft-forever-profession-leveling-guide-1-300` -> `mastercraft-forever`) so `BigWigsMods/packager` publishes cleanly to CurseForge (`1834847`).
- **Phase 1 Bug Fixes & Mail Sorter 4-Addon Synergy (Phase 1 Sprint)**: Includes the `ERR-032` 48-slot Bank Vault / B1–B8 slot mapping fix & `/he bankdebug`, `ERR-023` / `ERR-026` AH cache invalidation & per-hub scan isolation (`/he ahdebug`), Mail Sorter 4-addon companion synergy (`Altoholic`, `Mastercraft`, `Questie`, `Auctionator`, `/he deps`), progressive profession material cascade & recipe/material favorites (`/he fav`, `/he unfav`, `/he favs`), first-class raw `Cooking` crafting material tiers (1–300), account-wide Fishing Pole tracking & tradeable upgrade/extra routing (`/he poles`), and byte-identical embedded **`Snuggies v1.0.0`**.

## 1.60.21-beta.12 (Beta Release — Phase 1 Bug Fixes + Mail Sorter Synergy, Progressive Cascade, Cooking & Fishing Poles)

- **Bag Upgrade Priority Matrix & 48-Slot Bank Vault Fix (`ERR-032`)**: Fixed 48-slot Bank Vault vs B1–B8 slot mapping in `BagRouter.lua`, `Compat.lua`, and `BankSorter.lua` with a `bankSchemaRev` legacy shift sanitizer, single-source-of-truth 1:1 header/row alignment, 158px Bank Cap/Inv bars with scale-safe `FitMiniBarText` down-stepping, and `/he bankdebug`.
- **AH Matrix Cache Invalidation & Per-Hub Isolation (`ERR-026` / `ERR-023`)**: Hardened `Compat.lua` and `ProfessionMatrices.lua` with `C.InvalidateAuctionHouseCaches(true)` + expired pruning, UTC-midnight & old-Replicate `ageDays=0` false-stale fix, suffixed Auctionator key + normalized realm matching, expanded Auctionator EventBus hooks, `VRA.VENDOR_RECIPES` fallback, strict per-hub live-scan attribution (`booty_bay`, `merchant`, `horde`, `alliance`) with `<24h` (`86400s`) freshness guards, and `/he ahdebug`.
- **4-Addon Companion Synergy & Dependency Warnings (`FU-058` / V41 `FU-064`)**: Added Mastercraft (`MastercraftForever`) and Auctionator hold synergy (`C.IsAuctionatorItemProtected`), non-intrusive missing-companion warning banner on `WOWEngineMailActionBar`, dual-theme `/he deps` popup with performance/accuracy impact notes and copyable CurseForge links (`Altoholic`, `Mastercraft`, `Questie`, `Auctionator`), updated `## OptionalDeps:` in `WOWEngine.toc`, and added verified CurseForge `optional-dependencies:` slugs in `.pkgmeta`.
- **Progressive Profession Material Cascade & Cooking First-Class Support (`FU-059`, `FU-060` / V41 `FU-065`, `FU-066`)**: Added read-only TradeSkill & Mastercraft yellow/orange recipe difficulty tracking, favorited recipe/material tags (`/he fav`, `/he unfav`, `/he favs`), and first-class `Cooking` / food crafting material tiers (1–300, strictly excluding cooked consumables and Alchemy oil fish). Materials progressively cascade once an alt has no yellow/orange recipe left (and not favorited) to the next alt in line -> designated Bank Alt (`<Cat>->Bank`) -> keep on character if no Bank Alt is allocated (100% manual staging, zero automated `SendMail()`).
- **Account-Wide Fishing Pole Tracking & Tradeable Upgrade/Extra Routing (`FU-061` / V41 `FU-067`)**: Tracked equipped (slot 16) and bagged fishing poles per character in `WOWEngineDB.fishingPolesByRealm`, surfaced missing-pole flags in Onboarding Step 4 and `/he poles`, and routed tradeable (non-BoP) extra/upgrade poles ahead of `DisenchantBoE` weapon checks while strictly blocking BoP/bound poles and protecting the sender's own best fishing pole.
- **Embedded Snuggies `v1.0.0` Parity**: Synced byte-identical `Snuggies.lua` (`S.VERSION = "1.0.0"`).

## 1.60.21-beta.11 (Beta Release — Snuggies v1.0.0-beta.8 Parity: FU-062 Keep Toast Open Across /say Clicks)

- **Snuggies Keep Toast Open & Smart Auto-Dismiss (`FU-062`)**: Synced byte-identical `Snuggies v1.0.0-beta.8` (`Snuggies.lua`) removing the 50ms `PostClick` auto-hide on `SnuggiesToastSecureBtn` so the toast stays open across repeated `/say` clicks with subtle `(Sent #1)` / `(Sent #2)` feedback, plus smart `GROUP_ROSTER_UPDATE` auto-dismiss when covered / in-bag / joined party / party hits 5/5 and live `(N/5)` count on Host Invite toasts.

## 1.60.21-beta.10 (Beta Release — Sleeping Bag Tracker Lv14+ Activation Threshold)

- **Sleeping Bag Tracker Lv14+ Threshold**: Lowered `WT.SLEEPING_BAG_MIN_LEVEL` from `20` to `14` in `WaveTracker.lua` (matching the verified WoW: Forever 1.60.1 Cozy Sleeping Bag quest chain unlock level) and updated Sleeping Bag Tracker labels across `WaveTracker.lua`, `UI.lua` (`/he sleep [on|off|pin|status|debug]` and minimap menu), and `SettingsPanel.lua` (preserving existing per-character SavedVariables preferences and Wave 1 Lv20 gates).

## 1.60.21-beta.9 (Beta Release — ERR-040 Sleeping Bag Tracker Live Quest-Log & Auto-Advance Fix)

- **Sleeping Bag Tracker Active Quest-Log & Transitive Step Completion (`ERR-040`)**: Added `C.IsQuestActive(questID)` in `Compat.lua` (`C_QuestLog.IsOnQuest`, `GetQuestLogIndexByID`, `GetLogIndexForQuestID`, and quest-log loop fallback) and updated `SyncSleepingBagProgress` in `WaveTracker.lua` so Steps 1–5 immediately mark complete live when accepted in the quest log, turned in, or transitively superseded by a later step (while keeping active-only progress live so abandoning a quest reverts cleanly), and Step 6 (`79976`) completes only on turn-in or Cozy Sleeping Bag (`211527`) ownership with an explicit `[IN LOG]` turn-in cue.
- **Missing Quest Events, Turn-In Race & Sticky Browse Fixes**: Registered `QUEST_ACCEPTED`, `QUEST_REMOVED`, and `QUEST_WATCH_UPDATE` (checking both `(arg2)` and `(arg1)` plus active scan), added `OnSleepingBagQuestTurnedIn()` to immediately stamp completed steps + run `0.5s`/`1.5s` verification checks without being swallowed by debounced `QUEST_LOG_UPDATE`, and cleared sticky `sleepingBagManualBrowse` whenever `doneCount > prevDone`.
- **Verified WoW: Forever 1.60.1 Coordinates & `/he sleep debug`**: Updated Barrens (`46.4, 73.9`), Westfall (`37.4, 50.7` + `Nailed Plank`), Stonetalon (`40.8, 52.6` / `39.6, 49.8`), Loch Modan (`Carved Figurine`, `49.4, 12.9`), and Arathi (`Messenger Bag` `22.5, 24.1` -> `Hastily Rolled-Up Satchel` `22.5, 24.2`), and added `/he sleep debug` (pure Lua diagnostic).

## 1.60.21-beta.8 (Beta Release — FU-058 Completed Quest DEL? Badge & QuestieDB Forever Bridge Fix)

- **Completed Quest Item `DEL?` Badge & QuestieDB Bridge Fix (`FU-058`)**: Fixed `BagRouter.lua` so WoW: Forever 1.60.1 (`Interface 16001`) resolves `QuestieDB` via `QuestieLoader:ImportModule("QuestieDB")` and `LibQuestieDB` / `ItemDB` / `QuestDB` (instead of dead `_G.QuestieDB`), handles table & tuple `GetContainerItemQuestInfo` returns, treats `bindType == 4` (`LE_ITEM_BIND_QUEST`) quest items safely while still blocking unbound tradeable turn-ins (`bindType == 0`, e.g., Small Furry Paw `5134`) and equipable items, filters opposite-faction/class variants via `QuestiePlayer` / 64-bit-safe Skyborne masks, blocks repeatable/daily/weekly/monthly quests, and respects `exclusiveTo` mutual-exclusion pairs.
- **Bag/Bank Overlay & Tooltip Reliability**: Added `EnumerateValidItems()` / `itemButtonPool` support, `ContainerFrame1..13` + `ContainerFrameCombinedBags` + `BankFrame` `OnShow`/`UpdateItems`/`ToggleAllBags` hooks, raised `DEL?` badge frame level (`+12`) and `OVERLAY` sublevel (`7`), and added `GameTooltip:SetBagItem` / `SetInventoryItem` hooks alongside `TooltipDataProcessor`.
- **In-Game Diagnostic Command**: Added `/he delcheck` (alias `/he questdel`, 100% pure Lua, zero `/run`/`/script`) to inspect all quest-linked bag/bank items, print active Questie bridge & completion state, and force-refresh `DEL?` overlays.

## 1.60.21-beta.7 (Beta Release — Snuggies v1.0.0-beta.7 Parity: FU-061 Natural-Language Request Classifier)

- **Snuggies Natural-Language Request Classifier (`FU-061`)**: Synced byte-identical `Snuggies v1.0.0-beta.7` (`Snuggies.lua`) adding a robust request classifier for `cuddle`, `snuggle`, `spoon`, `sleeping bag`, and `tent`/`camp`/`xp`/`well-rested` buff asks with dungeon/trade/host false-positive guards, case-insensitive self-check, `autoInviteAllRequests` default auto-invite toggle (with optional strict `"snuggies"`-only redirect mode), and `/snuggies testphrase <msg>` diagnostic command.

## 1.60.21-beta.6 (Beta Release — Snuggies v1.0.0-beta.6 Parity: ERR-034/037, ERR-038, ERR-039)

- **Outdoor `/say` SecureActionButton Click Fix (`ERR-034` / `ERR-037`)**: Upgraded `SnuggiesToastSecureBtn` to `HookScript("PostClick", ...)` with a 50ms deferred hide alongside `useOnKeyDown = false` and `RegisterForClicks("AnyDown", "AnyUp")` so outdoor `/say` fires cleanly on click.
- **No-Bonus-XP Refresh Timer & Toast Reliability (`ERR-038`)**: Added a 15-second periodic `EvaluatePlayerBuffs()` ticker, separated Forever `Well-Rested` (`429959`) from its tracking aura (`429960`), and removed `hasCampfire` and `Host Mode OFF` gates on `needsRefreshByDuration` so `< 60m` remaining on 3/3 stacks with no Bonus XP buff reliably pops the refresh toast with exact minutes left.
- **Cozy Sleeping Bag Placement Host Invite Toast (`ERR-039`)**: Added `Unroll Bag` (`429961` / `429958`), dynamic `GetItemSpell(211527)`, and `BAG_UPDATE_COOLDOWN` detection plus `OnSleepingBagPlaced()` / `ShowHostInviteToast()` so placing a Cozy Sleeping Bag immediately opens the Host Invite toast for solo hosts (`1/5`) and non-full party leaders (`< 5/5`), even with a tent or 3/3 buff present.

## 1.60.21-beta.5 (Beta Release — Snuggies Toast /say KeyDown Fix, ERR-037)

- Fixed silent no-op when clicking the Snuggies toast `/s` button or Main Hub `Ask (/s)` button while Blizzard's `ActionButtonUseKeyDown` CVar is enabled (`ERR-037`): set `RegisterForClicks("AnyDown", "AnyUp")`, explicit `useOnKeyDown = false`, `type1`/`macrotext1` attributes, and release-only `PostClick` hide so `/say` fires reliably on every click without hiding prematurely.

## 1.60.21-beta.4 (Beta Release — Snuggies 60-Min No-Bonus-XP Refresh Rule)

- **Snuggies Refresh Threshold Refined**: Updated `Snuggies.lua` (`settingsRev = 2`, default `refreshWarnMins = 60`) so the humorous refresh toast stays completely silent when you have 3/3 `Well-Rested` stacks **and** a Bonus XP buff active (or `>= 60m` remaining), and pops cleanly when the Bonus XP buff is **not** present and your 3-stack buff has **under 60 minutes** remaining (or whenever stacks `< 3`).

## 1.60.21-beta.3 (Beta Release — Snuggies 3-Stack & Group Suggest + Safe-Delete Quest Tag + Small Furry Paw Fix)

- **Snuggies 3/3 Buff Suppression (`ERR-035`)**: Fixed hyphenated `"Well-Rested"` aura matching + Sleeping Bag spell ID detection so the refresh toast never pops when you already have 3/3 stacks and bonus XP buff active (and auto-hides any stale refresh toast).
- **Snuggies Group + In-Bag Invite / Suggest Mode (`FU-059`)**: When in a party and in a Cozy Sleeping Bag with open spots, switches the toast from `"Ask for Snuggies (/s)"` to the Host Invite toast for Party Leaders and enables 1-click **Suggest Invite to Leader** (`SUGGEST` addon-comm + party/whisper relay) for non-leaders when nearby campers ask for Snuggies.
- **Completed Quest Item Safe-to-Delete Bag & Bank Tag (`FU-058`)**: Added high-contrast bottom-left crimson **`DEL?`** slot badges on both Bags and 48-slot Bank Vault + tooltip cue (`WOWEngine: Completed Quest Item — Safe to Delete`) strictly for authoritatively verified completed non-repeatable quest items (100% visual guidance & manual deletion only).
- **Small Furry Paw & Tradeable Turn-In Fix (`ERR-036`)**: Fixed `MailRouter.lua` so unbound tradeable quest/Darkmoon Faire turn-in items (including **Small Furry Paw** `5134`, Vibrant Plume, Soft Bushy Tail, Torn Bear Pelt, Evil Bat Eye, Glowing Scorpid Blood) are no longer falsely flagged as `[SOULBOUND]`.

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
