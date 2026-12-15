# WOWEngine — World of Warcraft: Forever (1.60.1 / Interface 16001) Guide & Audit Report

- **Roster Source**: `illusorybias` Personal Roster (`00_IllusoryBias_Core_27/`, `01_IllusoryBias_PvP/`, `02_IllusoryBias_PvE_Raid/`, `03_Professions_and_Vendors/`)
- **Target Client**: World of Warcraft: Forever (`1.60.1` / Interface `16001`) — live Dec 1–14, 2026 `wowhead.com/forever/database` data only
- **Generated (UTC)**: `2026-12-15T06:46:38Z`
- **Guides Built & Verified**: **48 / 48** (`len(reader.pages) == 2`, portrait `612 x 792 pt`, zero page-3 overflow)
- **51-Point 7-Tier Talent Math Audit (`0/5/10/15/20/25/30`)**: **50 / 50** `TalentAdvisor.lua` builds & **47 / 47** roster allocations passed
- **Macros Audited**: **141** native Blizzard slash-command macros (`0` `/run`, `0` `/script`, `0` dynamic execution)
- **Audit Violations**: **0**

## Palette & Visual Verification
- Navy Background: `#0A192F` | Alternating Rows: `#0F2342` / `#102A4A` | Gold Accents: `#F5A623`
- Picked Spec/Integration Cards: `#064E3B` fill / `#10B981` border
- Capstone & Audit Callouts: `#FEF3C7` fill / `#78350F` text & border

## Dec 1–14, 2026 Live 1.60.1 Global & 9-Class Master Recalculation (v1.61.21)
- **Global Stat Footer & Hit Math (All 48 PDFs)**: 15 HP/Stamina (>20), +25% consumables, Dec 14 Barrow Deeps (10m) & Hyjal Summit (20m) loot rework, Don Julio + Don Rodrigo Unique-Equipped together. Fixed all 6 `SPEC_HIT_TALENTS` discrepancies (`Paladin Precision 1%/5`, `Mage Arcane Focus 1%/3`, `Mage Elemental Precision 1%/3`, `Shaman Nature's Guidance 1%/3`, `Druid Balance of Power 1%/3`, `Priest Shadow Focus 1%/3`, `Warlock Suppression 1%/5`).
- **TBC/Stale Bleed & 404 Onyxia Helm Purge**: Purged `Molten Armor`, `Fel Armor`, `Soulshatter`, `Cyclone`, `Aspect of the Viper`, and `Elemental Mastery` (replaced with `Lightning Mastery`) across all Lua tables & PDFs, enforced permanently in `FORBIDDEN_OUTDATED_NOTES`. Purged 404 Onyxia T2 Helms (`16914`/`16921`/`16929`), keeping only verified Onyxia drops + `Rank 12-14 PvP` / `Crafted T1 @ Aisarra (264797)`.
- **Warrior / Paladin / Rogue**: Fixed `war_pvp` (`31/20/0` MS PvP), `pal_pvp` (`0/22/29` Reckoning+Repentance & `31/20/0` Holy Shock +20% Arena), and `rog_pvp` (`21/3/27` Cold Blood + Hemo + Prep); added dedicated `pvpBuildId` wiring for `H01`–`H03`, `A01`, `A03`, `A04`, `H07`–`H09`.
- **Hunter / Shaman / Druid**: Fixed `hun_pvp` (`0/21/30` Scatter+Wyvern+Counterattack), `sha_ele` & `sha_pvp` (`30/0/21` NS+Lightning Mastery, purging deleted `Elemental Mastery`), `sha_enh` (`0/31/20` Stormstrike+NS), and `dru_feral_pvp` (`14/32/5` Flag/World PvP) + `dru_resto_pvp` (`0/11/40` / `8/11/32` NS+Swiftmend); fixed `A10` Balance Druid `pvpBuildId` and removed Wand/Bow bleed from Shaman/Druid templates.
- **Mage / Priest / Warlock**: Fixed `mag_pvp` (`17/0/34` Shatter + Imp. CS, legal `51/51`), `pri_shadow_pvp` (`18/0/33` Silence + Blackout + Martyrdom, `Shadow Focus 3/3 = 3%`), `pri_disc_pvp` (`31/20/0` PI+Divine Spirit), `aff_pvp` (`31/9/11` Molten Skin + Wrack + Shadowburn), and `lock_pvp` (`30/21/0` SM + Soul Link + Pandemic + CoEx).
- **Professions & Vendor Sheet (`P01`)**: Pincer Bites & Skywall Souffle (Mild Spices, 1 Small Egg), SAF-T Tabs & SAF-T Copper Bomb (Linen Cloth), Naal Mistrunner (`51.0, 52.5`), Shankys (`70.0, 29.8`), and Tunkk (`74.9, 34.6`, `limitedSupply = true`).

## Raid Tier & Unconfirmed Drop Transparency
- **Confirmed Live 1.60.1**: Onyxia's Lair (`Onyxia Tooth Pendant (18404)`, `Vis'kag (17075)`, `Deathbringer (17068)`, `Quel'Serrar (18348)`, `Mature Black Dragon Sinew (18705)`, `Ring of Binding (18813)`, `Sapphiron Drape (17078)`, `Shard of the Scale (17064)`). Classic T2 Helms are NOT listed (404 on `wowhead.com/forever`); use `Rank 12-13 PvP` or `Crafted T1 @ Aisarra (264797)`.
- **Flagged Unconfirmed 1.60.1 Drops**: Barrow Deeps and Hyjal Summit boss-specific item tables are explicitly flagged `[UNCONFIRMED 1.60.1 DROP TABLE]` rather than inventing IDs or stats.
- **Upcoming Raid Tiers**: Marked `[UPCOMING / UNRELEASED IN 1.60.1]` with zero Classic Era/TBC/WotLK/Cataclysm/MoP/Retail imports.

## Roster Guide Index (All 48 Verified 2-Page Portrait PDFs)
| Slot | Class & Spec | Alloc | Role | Archetype | Pages | Macros | PDF File |
|---|---|---|---|---|---:|---:|---|
| `H01` | Warrior — Arms | `31/20/0` | Melee DPS | `MELEE_2H` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H01_Warrior_Arms_Forever_1.60.1.pdf` |
| `H02` | Warrior — Fury | `17/34/0` | Melee DPS | `MELEE_DW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H02_Warrior_Fury_Forever_1.60.1.pdf` |
| `H03` | Warrior — Protection | `11/5/35` | Tank | `TANK_PLATE` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H03_Warrior_Protection_Forever_1.60.1.pdf` |
| `A01` | Paladin — Holy | `31/20/0` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A01_Paladin_Holy_Forever_1.60.1.pdf` |
| `A02` | Paladin — Protection | `0/39/12` | Tank | `TANK_PLATE` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A02_Paladin_Protection_Forever_1.60.1.pdf` |
| `A03` | Paladin — Retribution | `12/8/31` | Melee DPS | `MELEE_2H` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A03_Paladin_Retribution_Forever_1.60.1.pdf` |
| `H04` | Hunter — Beast Mastery | `31/20/0` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H04_Hunter_BeastMastery_Forever_1.60.1.pdf` |
| `H05` | Hunter — Marksmanship | `5/31/15` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H05_Hunter_Marksmanship_Forever_1.60.1.pdf` |
| `H06` | Hunter — Survival | `0/20/31` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H06_Hunter_Survival_Forever_1.60.1.pdf` |
| `H07` | Rogue — Assassination | `31/20/0` | Melee DPS | `MELEE_DW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H07_Rogue_Assassination_Forever_1.60.1.pdf` |
| `H08` | Rogue — Combat | `16/35/0` | Melee DPS | `MELEE_DW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H08_Rogue_Combat_Forever_1.60.1.pdf` |
| `H09` | Rogue — Subtlety | `21/0/30` | PvP | `MELEE_DW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H09_Rogue_Subtlety_Forever_1.60.1.pdf` |
| `H10` | Priest — Discipline | `31/20/0` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H10_Priest_Discipline_Forever_1.60.1.pdf` |
| `H11` | Priest — Holy | `20/31/0` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H11_Priest_Holy_Forever_1.60.1.pdf` |
| `H12` | Priest — Shadow | `14/0/37` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H12_Priest_Shadow_Forever_1.60.1.pdf` |
| `H13` | Shaman — Elemental | `31/0/20` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H13_Shaman_Elemental_Forever_1.60.1.pdf` |
| `H14` | Shaman — Enhancement | `0/39/12` | Melee DPS | `MELEE_2H` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H14_Shaman_Enhancement_Forever_1.60.1.pdf` |
| `H15` | Shaman — Restoration | `0/5/46` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H15_Shaman_Restoration_Forever_1.60.1.pdf` |
| `H16` | Mage — Arcane | `31/17/3` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H16_Mage_Arcane_Forever_1.60.1.pdf` |
| `A04` | Mage — Fire | `15/33/3` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A04_Mage_Fire_Forever_1.60.1.pdf` |
| `H17` | Mage — Frost | `12/5/34` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H17_Mage_Frost_Forever_1.60.1.pdf` |
| `H18` | Warlock — Affliction | `36/15/0` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H18_Warlock_Affliction_Forever_1.60.1.pdf` |
| `A05` | Warlock — Demonology | `5/31/15` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A05_Warlock_Demonology_Forever_1.60.1.pdf` |
| `A06` | Warlock — Destruction | `5/15/31` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A06_Warlock_Destruction_Forever_1.60.1.pdf` |
| `A07` | Druid — Balance | `31/0/20` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A07_Druid_Balance_Forever_1.60.1.pdf` |
| `A08` | Druid — Feral | `0/39/12` | Feral DPS / Tank | `FERAL` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A08_Druid_Feral_Forever_1.60.1.pdf` |
| `A09` | Druid — Restoration | `11/0/40` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A09_Druid_Restoration_Forever_1.60.1.pdf` |
| `A10` | Paladin — Shockadin Burst PvP | `21/0/30` | PvP | `MELEE_2H` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A10_Paladin_ReckoningRet_PvP_Forever_1.60.1.pdf` |
| `A11` | Warlock — SL Nightfall PvP | `30/21/0` | PvP | `CASTER_SHADOW_PVP` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A11_Warlock_SLNightfall_PvP_Forever_1.60.1.pdf` |
| `A12` | Druid — Hybrid Flag Carrier | `0/20/31` | PvP | `FERAL` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A12_Druid_FlagCarrier_PvP_Forever_1.60.1.pdf` |
| `A13` | Hunter — MM Survival Scatter | `0/27/24` | PvP | `RANGED_HUNTER` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A13_Hunter_MMSurvival_PvP_Forever_1.60.1.pdf` |
| `A14` | Mage — Frost Shatter PvP | `17/0/34` | PvP | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A14_Mage_FrostShatter_PvP_Forever_1.60.1.pdf` |
| `A15` | Priest — Shadow Silence PvP | `16/0/35` | PvP | `CASTER_SHADOW` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A15_Priest_ShadowSilence_PvP_Forever_1.60.1.pdf` |
| `A16` | Rogue — Hemo Prep PvP | `21/0/30` | PvP | `MELEE_DW` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A16_Rogue_HemoPrep_PvP_Forever_1.60.1.pdf` |
| `A17` | Shaman — Ele NS Burst PvP | `30/0/21` | PvP | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A17_Shaman_EleNSBurst_PvP_Forever_1.60.1.pdf` |
| `A18` | Warrior — Arms Mortal Strike PvP | `31/20/0` | PvP | `MELEE_2H` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A18_Warrior_ArmsMS_PvP_Forever_1.60.1.pdf` |
| `A19` | Paladin — Holy Shock Arena PvP | `31/14/6` | PvP | `HEALER` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A19_Paladin_HolyArena_PvP_Forever_1.60.1.pdf` |
| `A20` | Warrior — Protection Raid Tank | `11/5/35` | Tank | `TANK_PLATE` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A20_Warrior_FuryProt_Raid_Forever_1.60.1.pdf` |
| `A21` | Paladin — Prot AoE Tank Raid | `0/39/12` | Tank | `TANK_PLATE` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A21_Paladin_ProtAoE_Raid_Forever_1.60.1.pdf` |
| `A22` | Druid — Feral Bear Tank Raid | `0/39/12` | Tank | `FERAL` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A22_Druid_BearTank_Raid_Forever_1.60.1.pdf` |
| `A23` | Hunter — MM Trueshot Raid | `5/31/15` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A23_Hunter_MMTrueshot_Raid_Forever_1.60.1.pdf` |
| `A24` | Mage — Arcane Fire Raid | `31/17/3` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A24_Mage_ArcaneFire_Raid_Forever_1.60.1.pdf` |
| `A25` | Priest — Holy PoM Raid | `20/31/0` | Healer | `HEALER` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A25_Priest_HolyDisc_Raid_Forever_1.60.1.pdf` |
| `A26` | Rogue — Combat Swords Raid | `16/35/0` | Melee DPS | `MELEE_DW` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A26_Rogue_CombatSwords_Raid_Forever_1.60.1.pdf` |
| `H19` | Shaman — Resto Chain Heal Raid | `0/5/46` | Healer | `HEALER` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/H19_Shaman_RestoChain_Raid_Forever_1.60.1.pdf` |
| `H20` | Warlock — Demo Pact Solo Raid | `5/31/15` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/H20_Warlock_DemoPact_Raid_Forever_1.60.1.pdf` |
| `H21` | Hunter — BM Wave Leveling | `31/20/0` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/H21_Hunter_BMLeveling_PvE_Forever_1.60.1.pdf` |
| `P01` | Professions — Professions & Vendors (Dec 1-14, 2026) | `N/A` | Reference | `PROFESSIONS_VENDORS` | 2 (Portrait) | 0 | `03_Professions_and_Vendors/P01_Professions_and_Vendors_Forever_1.60.1.pdf` |
