# WOWEngine — World of Warcraft: Forever (1.60.1 / Interface 16001) Guide & Audit Report

- **Roster Source**: `illusorybias` Personal Roster (`00_IllusoryBias_Core_27/`, `01_IllusoryBias_PvP/`, `02_IllusoryBias_PvE_Raid/`)
- **Target Client**: World of Warcraft: Forever (`1.60.1` / Interface `16001`) — `wowhead.com/forever/database` & live 1.60.1 data only
- **Generated (UTC)**: `2026-12-02T08:21:07Z`
- **Guides Built & Verified**: **47 / 47** (`len(reader.pages) == 2`, portrait `612 x 792 pt`)
- **51-Point 7-Tier Talent Math Audit (`0/5/10/15/20/25/30`)**: **32 / 32** `TalentAdvisor.lua` builds & **47 / 47** roster allocations passed
- **Macros Audited**: **141** native Blizzard slash-command macros (`0` `/run`, `0` `/script`, `0` dynamic execution)
- **Audit Violations**: **0**

## Palette & Visual Verification
- Navy Background: `#0A192F` | Alternating Rows: `#0F2342` / `#102A4A` | Gold Accents: `#F5A623`
- Picked Spec/Integration Cards: `#064E3B` fill / `#10B981` border
- Capstone & Audit Callouts: `#FEF3C7` fill / `#78350F` text & border

## Raid Tier & Unconfirmed Drop Transparency
- **Confirmed Live 1.60.1**: Onyxia's Lair (Tier 2 Helms, Onyxia Tooth Pendant, Vis'kag, Quel'Serrar, Ring of Binding, Sapphiron Drape, Shard of the Scale).
- **Flagged Unconfirmed 1.60.1 Drops**: Barrow Deeps and Hyjal Summit boss-specific item tables are explicitly flagged `[UNCONFIRMED 1.60.1 DROP TABLE]` rather than inventing IDs or stats.
- **Upcoming Raid Tiers**: Marked `[UPCOMING / UNRELEASED IN 1.60.1]` with zero Classic Era/TBC/WotLK/Cataclysm/MoP/Retail imports.

## Roster Guide Index (All 47 Verified 2-Page Portrait PDFs)
| Slot | Class & Spec | Alloc | Role | Archetype | Pages | Macros | PDF File |
|---|---|---|---|---|---:|---:|---|
| `H01` | Warrior — Arms | `31/20/0` | Melee DPS | `MELEE_2H` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H01_Warrior_Arms_Forever_1.60.1.pdf` |
| `H02` | Warrior — Fury | `17/34/0` | Melee DPS | `MELEE_DW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H02_Warrior_Fury_Forever_1.60.1.pdf` |
| `H03` | Warrior — Protection | `11/5/35` | Tank | `TANK_PLATE` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H03_Warrior_Protection_Forever_1.60.1.pdf` |
| `A01` | Paladin — Holy | `31/20/0` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A01_Paladin_Holy_Forever_1.60.1.pdf` |
| `A02` | Paladin — Protection | `0/39/12` | Tank | `TANK_PLATE` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A02_Paladin_Protection_Forever_1.60.1.pdf` |
| `A03` | Paladin — Retribution | `12/8/31` | Melee DPS | `MELEE_2H` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A03_Paladin_Retribution_Forever_1.60.1.pdf` |
| `H04` | Hunter — Beast Mastery | `31/20/0` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H04_Hunter_BeastMastery_Forever_1.60.1.pdf` |
| `H05` | Hunter — Marksmanship | `2/31/18` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H05_Hunter_Marksmanship_Forever_1.60.1.pdf` |
| `H06` | Hunter — Survival | `0/20/31` | PvP | `RANGED_HUNTER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H06_Hunter_Survival_Forever_1.60.1.pdf` |
| `H07` | Rogue — Assassination | `31/20/0` | Melee DPS | `MELEE_DW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H07_Rogue_Assassination_Forever_1.60.1.pdf` |
| `H08` | Rogue — Combat | `16/35/0` | Melee DPS | `MELEE_DW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H08_Rogue_Combat_Forever_1.60.1.pdf` |
| `H09` | Rogue — Subtlety | `21/0/30` | PvP | `MELEE_DW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H09_Rogue_Subtlety_Forever_1.60.1.pdf` |
| `H10` | Priest — Discipline | `31/20/0` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H10_Priest_Discipline_Forever_1.60.1.pdf` |
| `H11` | Priest — Holy | `21/30/0` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H11_Priest_Holy_Forever_1.60.1.pdf` |
| `H12` | Priest — Shadow | `13/0/38` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H12_Priest_Shadow_Forever_1.60.1.pdf` |
| `H13` | Shaman — Elemental | `31/0/20` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H13_Shaman_Elemental_Forever_1.60.1.pdf` |
| `H14` | Shaman — Enhancement | `0/39/12` | Melee DPS | `MELEE_2H` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H14_Shaman_Enhancement_Forever_1.60.1.pdf` |
| `H15` | Shaman — Restoration | `0/5/46` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H15_Shaman_Restoration_Forever_1.60.1.pdf` |
| `H16` | Mage — Arcane | `31/20/0` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H16_Mage_Arcane_Forever_1.60.1.pdf` |
| `A04` | Mage — Fire | `20/31/0` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A04_Mage_Fire_Forever_1.60.1.pdf` |
| `H17` | Mage — Frost | `0/0/51` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H17_Mage_Frost_Forever_1.60.1.pdf` |
| `H18` | Warlock — Affliction | `40/11/0` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/H18_Warlock_Affliction_Forever_1.60.1.pdf` |
| `A05` | Warlock — Demonology | `9/31/11` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A05_Warlock_Demonology_Forever_1.60.1.pdf` |
| `A06` | Warlock — Destruction | `0/20/31` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A06_Warlock_Destruction_Forever_1.60.1.pdf` |
| `A07` | Druid — Balance | `31/0/20` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A07_Druid_Balance_Forever_1.60.1.pdf` |
| `A08` | Druid — Feral | `0/39/12` | Feral DPS / Tank | `FERAL` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A08_Druid_Feral_Forever_1.60.1.pdf` |
| `A09` | Druid — Restoration | `11/0/40` | Healer | `HEALER` | 2 (Portrait) | 3 | `00_IllusoryBias_Core_27/A09_Druid_Restoration_Forever_1.60.1.pdf` |
| `A10` | Paladin — Reckoning Ret PvP | `0/25/26` | PvP | `MELEE_2H` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A10_Paladin_ReckoningRet_PvP_Forever_1.60.1.pdf` |
| `A11` | Warlock — SL Nightfall PvP | `20/31/0` | PvP | `CASTER_SHADOW` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A11_Warlock_SLNightfall_PvP_Forever_1.60.1.pdf` |
| `A12` | Druid — Hybrid Flag Carrier | `0/22/29` | PvP | `FERAL` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A12_Druid_FlagCarrier_PvP_Forever_1.60.1.pdf` |
| `A13` | Hunter — MM Survival Scatter | `0/21/30` | PvP | `RANGED_HUNTER` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A13_Hunter_MMSurvival_PvP_Forever_1.60.1.pdf` |
| `A14` | Mage — Frost Shatter PvP | `11/0/40` | PvP | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A14_Mage_FrostShatter_PvP_Forever_1.60.1.pdf` |
| `A15` | Priest — Shadow Silence PvP | `15/0/36` | PvP | `CASTER_SHADOW` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A15_Priest_ShadowSilence_PvP_Forever_1.60.1.pdf` |
| `A16` | Rogue — Hemo Prep PvP | `21/0/30` | PvP | `MELEE_DW` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A16_Rogue_HemoPrep_PvP_Forever_1.60.1.pdf` |
| `A17` | Shaman — Ele NS Burst PvP | `31/0/20` | PvP | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A17_Shaman_EleNSBurst_PvP_Forever_1.60.1.pdf` |
| `A18` | Warrior — Arms Mortal Strike PvP | `31/20/0` | PvP | `MELEE_2H` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A18_Warrior_ArmsMS_PvP_Forever_1.60.1.pdf` |
| `A19` | Paladin — Holy Shock Arena PvP | `31/20/0` | PvP | `HEALER` | 2 (Portrait) | 3 | `01_IllusoryBias_PvP/A19_Paladin_HolyArena_PvP_Forever_1.60.1.pdf` |
| `A20` | Warrior — Fury Prot OT Raid | `11/5/35` | Tank | `TANK_PLATE` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A20_Warrior_FuryProt_Raid_Forever_1.60.1.pdf` |
| `A21` | Paladin — Prot AoE Tank Raid | `0/39/12` | Tank | `TANK_PLATE` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A21_Paladin_ProtAoE_Raid_Forever_1.60.1.pdf` |
| `A22` | Druid — Feral Bear Tank Raid | `0/39/12` | Tank | `FERAL` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A22_Druid_BearTank_Raid_Forever_1.60.1.pdf` |
| `A23` | Hunter — MM Trueshot Raid | `2/31/18` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A23_Hunter_MMTrueshot_Raid_Forever_1.60.1.pdf` |
| `A24` | Mage — Arcane Fire Raid | `31/20/0` | Caster DPS | `CASTER_ELE_ARC` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A24_Mage_ArcaneFire_Raid_Forever_1.60.1.pdf` |
| `A25` | Priest — Holy Disc Penance Raid | `21/30/0` | Healer | `HEALER` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A25_Priest_HolyDisc_Raid_Forever_1.60.1.pdf` |
| `A26` | Rogue — Combat Swords Raid | `16/35/0` | Melee DPS | `MELEE_DW` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/A26_Rogue_CombatSwords_Raid_Forever_1.60.1.pdf` |
| `H19` | Shaman — Resto Chain Heal Raid | `0/5/46` | Healer | `HEALER` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/H19_Shaman_RestoChain_Raid_Forever_1.60.1.pdf` |
| `H20` | Warlock — Demo Pact Solo Raid | `9/31/11` | Caster DPS | `CASTER_SHADOW` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/H20_Warlock_DemoPact_Raid_Forever_1.60.1.pdf` |
| `H21` | Hunter — BM Wave Leveling | `31/20/0` | Ranged DPS | `RANGED_HUNTER` | 2 (Portrait) | 3 | `02_IllusoryBias_PvE_Raid/H21_Hunter_BMLeveling_PvE_Forever_1.60.1.pdf` |
